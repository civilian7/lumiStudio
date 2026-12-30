/**
 * lumipgsql.cpp - Core implementation: lifecycle, query, bind, transaction
 *
 * Key difference from MySQL: libpq returns entire result sets at once via PQexec.
 * LumiPgsql_Prepare executes immediately, LumiPgsql_Step iterates rows via cursor.
 */
#include "lumipgsql.h"
#include "lumipgsql_internal.h"
#include <cstring>
#include <cstdlib>
#include <cstdio>
#include <cctype>

/* ---- PostgreSQL OID constants (from pg_type.h) ---- */
#define PG_BOOL_OID        16
#define PG_BYTEA_OID       17
#define PG_INT8_OID        20
#define PG_INT2_OID        21
#define PG_INT4_OID        23
#define PG_TEXT_OID        25
#define PG_OID_OID         26
#define PG_FLOAT4_OID     700
#define PG_FLOAT8_OID     701
#define PG_NUMERIC_OID   1700
#define PG_VARCHAR_OID   1043
#define PG_DATE_OID      1082
#define PG_TIME_OID      1083
#define PG_TIMESTAMP_OID 1114
#define PG_TIMESTAMPTZ_OID 1184
#define PG_JSON_OID       114
#define PG_JSONB_OID     3802
#define PG_UUID_OID      2950
#define PG_SERIAL_OID      23  /* SERIAL is just int4 with sequence */

/* ---- Helper: connect via PQconnectdbParams ----
 * 키/값 배열 전달이라 password/경로의 공백·역슬래시 이스케이프가 불필요하다
 * (기존 snprintf conninfo 는 그런 값에서 깨질 수 있었음).
 * ASslMode 가 비면 'prefer'. ASslRootCert 가 있으면 verify-ca/verify-full 용
 * CA 인증서 경로로 전달. */
static PGconn* ConnectOne(const char* AHost, int APort,
    const char* AUser, const char* APass, const char* ADB,
    const char* ASslMode, const char* ASslRootCert,
    const char* AOptions, const char* AApplicationName, PgDB* AOwner)
{
    char LPort[16];
    snprintf(LPort, sizeof(LPort), "%d", APort);

    const char* LKeys[14];
    const char* LVals[14];
    int LN = 0;
    LKeys[LN] = "host";            LVals[LN++] = AHost;
    LKeys[LN] = "port";            LVals[LN++] = LPort;
    LKeys[LN] = "user";            LVals[LN++] = AUser;
    LKeys[LN] = "password";        LVals[LN++] = APass;
    LKeys[LN] = "dbname";          LVals[LN++] = ADB;
    LKeys[LN] = "client_encoding"; LVals[LN++] = "UTF8";
    LKeys[LN] = "connect_timeout"; LVals[LN++] = "10";
    LKeys[LN] = "sslmode";
    LVals[LN++] = (ASslMode && *ASslMode) ? ASslMode : "prefer";
    if (ASslRootCert && *ASslRootCert)
    {
        LKeys[LN] = "sslrootcert"; LVals[LN++] = ASslRootCert;
    }
    /* options — libpq 가 startup 패킷에 실어 보내 backend 시작 시 적용.
       PgBouncer transaction 모드에서도 매 backend 마다 자동 재적용 → 영구.
       예: '-c search_path="app",public' */
    if (AOptions && *AOptions)
    {
        LKeys[LN] = "options"; LVals[LN++] = AOptions;
    }
    /* who this is, for the server's monitor (pg_stat_activity) and log */
    if (AApplicationName && *AApplicationName)
    {
        LKeys[LN] = "application_name"; LVals[LN++] = AApplicationName;
    }
    LKeys[LN] = nullptr;           LVals[LN] = nullptr;

    PGconn* LConn = PQconnectdbParams(LKeys, LVals, 0);
    if (!LConn)
    {
        SetError(AOwner, LumiPgsql_NOMEM, "PQconnectdbParams returned NULL");
        return nullptr;
    }

    if (PQstatus(LConn) != CONNECTION_OK)
    {
        SetErrorFromConn(AOwner, LConn);
        PQfinish(LConn);
        return nullptr;
    }

    return LConn;
}

/* ---- Helper: map PostgreSQL OID to SCPG type ---- */
static int OidToColType(int AOid)
{
    switch (AOid)
    {
    case PG_INT2_OID:
    case PG_INT4_OID:
    case PG_INT8_OID:
    case PG_OID_OID:
    case PG_BOOL_OID:
        return LumiPgsql_INTEGER;
    case PG_FLOAT4_OID:
    case PG_FLOAT8_OID:
    case PG_NUMERIC_OID:
        return LumiPgsql_FLOAT;
    case PG_BYTEA_OID:
        return LumiPgsql_BLOB;
    case PG_DATE_OID:
        return LumiPgsql_DATE;
    case PG_TIMESTAMP_OID:
    case PG_TIMESTAMPTZ_OID:
    case PG_TIME_OID:
        return LumiPgsql_DATETIME;
    default:
        return LumiPgsql_TEXT;
    }
}

/* ---- NoticeReceiver: 서버 NOTICE/WARNING/RAISE NOTICE 메시지를 ring buffer 에 누적
 * libpq 가 별도 콜백 스레드에서 호출할 수 있으므로 단순 push (mutex 없음 — Drain 시
 * Delphi 측이 폴링하며 데이터 손실 가능성은 미미하지만, 다중 connection 한쪽에서만
 * 호출되는 흐름으로 충돌 회피). */
static void NoticeReceiver(void* AArg, const PGresult* ARes)
{
    auto* LDB = static_cast<PgDB*>(AArg);
    if (!LDB || !ARes) return;

    /* libpq(C) 콜백 경계를 넘어 C++ 예외가 전파되면 UB — 콜백 전체를 no-throw 로 보장한다.
       (Utf8ToWide/std::wstring/vector 연산은 bad_alloc 등을 던질 수 있다.) */
    try
    {
        const char* LSeverity = PQresultErrorField(ARes, PG_DIAG_SEVERITY);
        const char* LSqlState = PQresultErrorField(ARes, PG_DIAG_SQLSTATE);
        const char* LMessage  = PQresultErrorField(ARes, PG_DIAG_MESSAGE_PRIMARY);

        std::wstring LLine;
        LLine += LSeverity ? Utf8ToWide(LSeverity) : L"NOTICE";
        LLine += L"\t";
        LLine += LSqlState ? Utf8ToWide(LSqlState) : L"";
        LLine += L"\t";
        LLine += LMessage ? Utf8ToWide(LMessage) : L"";

        std::lock_guard<std::mutex> LLock(LDB->noticesMutex);
        LDB->notices.push_back(LLine);
        if (LDB->notices.size() > LumiPgsql_NOTICE_BUF_SIZE)
            LDB->notices.erase(LDB->notices.begin(),
                LDB->notices.begin() + (LDB->notices.size() - LumiPgsql_NOTICE_BUF_SIZE));
    }
    catch (...)
    {
        /* NOTICE 누적 실패(예: bad_alloc)는 조용히 무시 — 진단 메시지 손실은 치명적이지 않고,
           예외를 libpq 로 던지는 것보다 안전하다. */
    }
}

/* ---- Helper: map OID to DeclType string ---- */
static std::wstring OidToDeclType(int AOid)
{
    switch (AOid)
    {
    case PG_BOOL_OID:       return L"BOOLEAN";
    case PG_BYTEA_OID:      return L"BYTEA";
    case PG_INT2_OID:       return L"SMALLINT";
    case PG_INT4_OID:       return L"INTEGER";
    case PG_INT8_OID:       return L"BIGINT";
    case PG_FLOAT4_OID:     return L"REAL";
    case PG_FLOAT8_OID:     return L"DOUBLE PRECISION";
    case PG_NUMERIC_OID:    return L"NUMERIC";
    case PG_TEXT_OID:        return L"TEXT";
    case PG_VARCHAR_OID:    return L"VARCHAR";
    case PG_DATE_OID:       return L"DATE";
    case PG_TIME_OID:       return L"TIME";
    case PG_TIMESTAMP_OID:  return L"TIMESTAMP";
    case PG_TIMESTAMPTZ_OID:return L"TIMESTAMPTZ";
    case PG_JSON_OID:       return L"JSON";
    case PG_JSONB_OID:      return L"JSONB";
    case PG_UUID_OID:       return L"UUID";
    default:                return L"TEXT";
    }
}

/* ---- Lifecycle ---- */

int __stdcall LumiPgsql_Open(const wchar_t* AURI, HPgDB* AOutDB)
{
    if (!AOutDB) return LumiPgsql_MISUSE;
    *AOutDB = nullptr;

    if (!AURI || !*AURI) return LumiPgsql_MISUSE;

    /* Parse URI: postgresql://user:password@host:port/database?sslmode=require */
    URIParams LP;
    LP.port = 0;
    if (!ParseURI(AURI, LP))
        return LumiPgsql_MISUSE;

    if (LP.port <= 0) LP.port = 5432;

    /* SSL — URI 의 sslmode= 우선, 없으면 legacy ssl=0/1 매핑, 둘 다 없으면
       빈 문자열(ConnectOne 이 'prefer' 로 폴백). sslrootcert 는 verify-* 용. */
    std::string LSslMode;
    std::string LSslRootCert;
    std::string LOptions;
    if (LP.options.count("sslmode"))
        LSslMode = LP.options["sslmode"];
    else if (LP.options.count("ssl"))
        LSslMode = (LP.options["ssl"] == "1") ? "require" : "prefer";
    if (LP.options.count("sslrootcert"))
        LSslRootCert = LP.options["sslrootcert"];

    /* Supabase/멀티 스키마: URI 의 schema=<name> 을 libpq options 으로 변환.
       PgBouncer transaction 모드 friendly — backend 마다 startup 시 적용.
       schema 식별자에 " 가 있으면 escape 후 큰따옴표로 감싼다. */
    if (LP.options.count("schema") && !LP.options["schema"].empty())
    {
        std::string LSchema = LP.options["schema"];
        std::string LQuoted;
        LQuoted.reserve(LSchema.size() + 2);
        LQuoted += '"';
        for (char C : LSchema)
        {
            if (C == '"') LQuoted += '"';   /* 이중 따옴표로 escape */
            LQuoted += C;
        }
        LQuoted += '"';
        LOptions = "-c search_path=" + LQuoted + ",public";
    }
    /* options 가 명시적으로 URI 에 들어왔으면 우선 사용 (libpq 호환). */
    if (LP.options.count("options") && !LP.options["options"].empty())
        LOptions = LP.options["options"];

    auto* LDB = new PgDB();
    LDB->host = Utf8ToWide(LP.host.c_str());
    LDB->port = LP.port;
    LDB->user = Utf8ToWide(LP.user.c_str());
    LDB->database = Utf8ToWide(LP.database.c_str());
    LDB->lastErrorCode = 0;
    LDB->lastAffectedRows = 0;

    /* Primary connection (metadata) */
    LDB->primary = ConnectOne(LP.host.c_str(), LP.port,
        LP.user.c_str(), LP.password.c_str(), LP.database.c_str(),
        LSslMode.c_str(), LSslRootCert.c_str(), LOptions.c_str(), LP.options["application_name"].c_str(), LDB);
    if (!LDB->primary)
    {
        int LCode = LDB->lastErrorCode;
        *AOutDB = static_cast<HPgDB>(LDB);
        return LCode ? LCode : LumiPgsql_ERROR;
    }

    /* Worker connection (queries).
       주의: 기본은 primary 를 함께 쓴다(서버 연결 1개). 연결 풀은 항목마다 이 핸들을 하나씩 들고 있어,
       둘씩 열면 풀 최대치의 두 배가 서버 max_connections 를 먼저 다 쓴다(부하 시험).
       URI 의 dual=1 이면 따로 연다 — 긴 쿼리를 도는 동안 같은 핸들로 메타데이터를 조회하는 도구용. */
    bool LDual = LP.options.count("dual") && LP.options["dual"] == "1";
    if (LDual)
    {
        LDB->worker = ConnectOne(LP.host.c_str(), LP.port,
            LP.user.c_str(), LP.password.c_str(), LP.database.c_str(),
            LSslMode.c_str(), LSslRootCert.c_str(), LOptions.c_str(), LP.options["application_name"].c_str(), LDB);
        if (!LDB->worker)
        {
            int LCode = LDB->lastErrorCode;
            PQfinish(LDB->primary);
            LDB->primary = nullptr;
            *AOutDB = static_cast<HPgDB>(LDB);
            return LCode ? LCode : LumiPgsql_ERROR;
        }
    }
    else
    {
        LDB->worker = LDB->primary;
    }

    /* NoticeReceiver 등록 — 연결마다 한 번. */
    PQsetNoticeReceiver(LDB->primary, NoticeReceiver, LDB);
    if (LDB->worker != LDB->primary)
        PQsetNoticeReceiver(LDB->worker, NoticeReceiver, LDB);

    /* Cache server version — PG 10 부터 번호는 major*10000 + minor (가운데 두 자리는 비어 있다).
       옛 방식(major.minor.patch)으로 풀면 16.2 가 16.0.2 로 보인다. */
    int LVer = PQserverVersion(LDB->primary);
    if (LVer > 0)
    {
        wchar_t LBuf[32];
        if (LVer >= 100000)
            swprintf_s(LBuf, L"%d.%d", LVer / 10000, LVer % 10000);
        else
            swprintf_s(LBuf, L"%d.%d.%d", LVer / 10000, (LVer / 100) % 100, LVer % 100);
        LDB->serverVersion = LBuf;
    }

    *AOutDB = static_cast<HPgDB>(LDB);
    return LumiPgsql_OK;
}

int __stdcall LumiPgsql_Close(HPgDB ADB)
{
    if (!ADB) return LumiPgsql_MISUSE;
    auto* LDB = static_cast<PgDB*>(ADB);

    /* 주의: 기본(단일 연결)은 worker 와 primary 가 같은 연결이다 — 두 번 닫지 않는다. */
    if (LDB->worker && LDB->worker != LDB->primary) PQfinish(LDB->worker);
    if (LDB->primary) PQfinish(LDB->primary);
    delete LDB;
    return LumiPgsql_OK;
}

const wchar_t* __stdcall LumiPgsql_GetErrorMessage(HPgDB ADB)
{
    if (!ADB) return L"";
    return static_cast<PgDB*>(ADB)->lastError.c_str();
}

int __stdcall LumiPgsql_GetErrorCode(HPgDB ADB)
{
    if (!ADB) return 0;
    return static_cast<PgDB*>(ADB)->lastErrorCode;
}

/* 마지막 에러의 SQLSTATE (5자 ASCII, 예: "23505"). 결과 기반 에러가 아니면 빈 문자열. */
const wchar_t* __stdcall LumiPgsql_GetSqlState(HPgDB ADB)
{
    if (!ADB) return L"";
    return static_cast<PgDB*>(ADB)->lastSqlState.c_str();
}

int __stdcall LumiPgsql_Ping(HPgDB ADB)
{
    if (!ADB) return LumiPgsql_MISUSE;
    auto* LDB = static_cast<PgDB*>(ADB);

    if (LDB->broken)
    {
        SetBrokenError(LDB);
        return LumiPgsql_ERROR;
    }

    if (PQstatus(LDB->primary) != CONNECTION_OK)
    {
        /* Try to reset */
        PQreset(LDB->primary);
        if (PQstatus(LDB->primary) != CONNECTION_OK)
        {
            SetErrorFromConn(LDB, LDB->primary);
            return LumiPgsql_ERROR;
        }
    }
    return LumiPgsql_OK;
}

/* 명령 하나의 답을 기다리는 최대 시간(ms). 0 = 제한 없음(기본). 그 시간 동안 서버에서 아무것도 오지 않으면
   그 호출은 오류로 끝나고 연결은 broken 이 된다 — 이후의 호출은 서버에 가지 않고 바로 오류로 끝난다. */
int __stdcall LumiPgsql_SetCommandTimeout(HPgDB ADB, int ATimeoutMs)
{
    if (!ADB) return LumiPgsql_MISUSE;
    static_cast<PgDB*>(ADB)->commandTimeoutMs = (ATimeoutMs > 0) ? ATimeoutMs : 0;
    return LumiPgsql_OK;
}

/* 1 = 답이 없어 버린 연결(닫는 것 말고는 쓸 수 없다). */
int __stdcall LumiPgsql_IsBroken(HPgDB ADB)
{
    if (!ADB) return 0;
    return static_cast<PgDB*>(ADB)->broken ? 1 : 0;
}

const wchar_t* __stdcall LumiPgsql_ServerVersion(HPgDB ADB)
{
    if (!ADB) return L"";
    return static_cast<PgDB*>(ADB)->serverVersion.c_str();
}

/* ---- Query Execution (simple, on worker) ---- */

/* SQL 의 $N 플레이스홀더 최댓값(=파라미터 개수)을 센다. 0 이면 무파라미터.
   문자열 리터럴/달러쿼팅 내부의 $N 은 드물어 무시(보간 폴백이 존재). */
static int CountPgParams(const std::string& ASQL)
{
    int LMax = 0;
    for (size_t I = 0; I + 1 < ASQL.size(); ++I)
    {
        if (ASQL[I] == '$' && isdigit(static_cast<unsigned char>(ASQL[I + 1])))
        {
            int LN = 0;
            size_t J = I + 1;
            while (J < ASQL.size() && isdigit(static_cast<unsigned char>(ASQL[J])))
            {
                LN = LN * 10 + (ASQL[J] - '0');
                ++J;
            }
            if (LN > LMax) LMax = LN;
            I = J - 1;
        }
    }
    return LMax;
}

/* The row count of the statement that has ended. INSERT .. RETURNING and the like answer rows and tell it with their end; of a
   SELECT it is how many rows it gave. */
static void NoteRowCount(PgDB* ADB, PGresult* ARes)
{
    const char* LRowStr = PQcmdTuples(ARes);
    ADB->lastAffectedRows = LRowStr && *LRowStr ? _atoi64(LRowStr) : 0;
}

int __stdcall LumiPgsql_Execute(HPgDB ADB, const wchar_t* ASQL)
{
    if (!ADB || !ASQL) return LumiPgsql_MISUSE;
    auto* LDB = static_cast<PgDB*>(ADB);
    auto LSQL = WideToUtf8(ASQL);

    /* one that fails has changed nothing, whatever the one before did */
    LDB->lastAffectedRows = 0;
    PGresult* LRes = PgExec(LDB, LDB->worker, LSQL.c_str());
    if (!LRes)
    {
        SetErrorFromConn(LDB, LDB->worker);
        return LumiPgsql_ERROR;
    }

    ExecStatusType LStatus = PQresultStatus(LRes);
    if (LStatus != PGRES_COMMAND_OK && LStatus != PGRES_TUPLES_OK)
    {
        SetErrorFromResult(LDB, LRes);
        PQclear(LRes);
        return LumiPgsql_ERROR;
    }

    /* Store affected rows */
    NoteRowCount(LDB, LRes);

    PQclear(LRes);
    LDB->lastErrorCode = 0;
    LDB->lastError.clear();

    return LumiPgsql_OK;
}

int64_t __stdcall LumiPgsql_AffectedRows(HPgDB ADB)
{
    if (!ADB) return 0;
    return static_cast<PgDB*>(ADB)->lastAffectedRows;
}

int64_t __stdcall LumiPgsql_LastInsertId(HPgDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<PgDB*>(ADB);
    PGconn* LConn = LDB->worker;
    if (LDB->broken) return 0;

    /* lastval() 은 시퀀스를 쓴 적 없는 세션에서 오류다. 트랜잭션 중이면 savepoint 로 감싸 바깥
       트랜잭션이 깨지지 않게 하고, 깨졌거나 다른 문장이 실행 중이면 묻지 않는다. */
    PGTransactionStatusType LTs = PQtransactionStatus(LConn);
    if (LTs != PQTRANS_IDLE && LTs != PQTRANS_INTRANS) return 0;
    if (LTs == PQTRANS_INTRANS)
    {
        PGresult* LSp = PgExec(LDB, LConn, "SAVEPOINT _lumi_lastval");
        bool LHaveSp = LSp && PQresultStatus(LSp) == PGRES_COMMAND_OK;
        PQclear(LSp);
        if (!LHaveSp) return 0;
    }

    int64_t LId = 0;
    PGresult* LRes = PgExec(LDB, LConn, "SELECT lastval()");
    bool LOk = LRes && PQresultStatus(LRes) == PGRES_TUPLES_OK &&
               PQntuples(LRes) == 1 && !PQgetisnull(LRes, 0, 0);
    if (LOk) LId = _atoi64(PQgetvalue(LRes, 0, 0));
    PQclear(LRes);

    if (LTs == PQTRANS_INTRANS)
    {
        if (!LOk) PQclear(PgExec(LDB, LConn, "ROLLBACK TO SAVEPOINT _lumi_lastval"));
        PQclear(PgExec(LDB, LConn, "RELEASE SAVEPOINT _lumi_lastval"));
    }
    return LId;
}

/* ---- Prepared Statement ---- */

static void FreeStmtBuffers(PgStmt* AStmt)
{
    delete[] AStmt->colNames;     AStmt->colNames = nullptr;
    delete[] AStmt->colDeclTypes; AStmt->colDeclTypes = nullptr;
    delete[] AStmt->colTypeOids;  AStmt->colTypeOids = nullptr;
    delete[] AStmt->rowTexts;     AStmt->rowTexts = nullptr;

    if (AStmt->rowBlobs)
    {
        for (int i = 0; i < AStmt->colCount; i++)
        {
            if (AStmt->rowBlobs[i])
                PQfreemem(AStmt->rowBlobs[i]);
        }
        delete[] AStmt->rowBlobs;
        AStmt->rowBlobs = nullptr;
    }
    delete[] AStmt->rowBlobSizes; AStmt->rowBlobSizes = nullptr;
}

/* The scale of numeric(p,s), from the type modifier ((p << 16 | s) + 4; since PostgreSQL 15 the scale has 11 bits and a
   sign). False for a numeric without one, for anything else, and for an expression: what it is written to is not known. */
static bool NumericScale(PGresult* ARes, int ACol, int& AScale)
{
    const Oid LNumeric = 1700;
    int LModifier = PQfmod(ARes, ACol);
    if (PQftype(ARes, ACol) != LNumeric || PQftable(ARes, ACol) == InvalidOid || LModifier < 4)
        return false;
    AScale = (((LModifier - 4) & 0x7FF) ^ 1024) - 1024;
    return true;
}

/* The digits of numeric(p,s), of an expression too: cast(x as numeric(10,2)) has no more. 0 for one without p. */
static int NumericPrecision(PGresult* ARes, int ACol)
{
    const Oid LNumeric = 1700;
    int LModifier = PQfmod(ARes, ACol);
    if (PQftype(ARes, ACol) != LNumeric || LModifier < 4)
        return 0;
    return ((LModifier - 4) >> 16) & 0xFFFF;
}

static void CacheColumnMetadata(PgStmt* ASt, PGresult* ARes)
{
    ASt->colCount = PQnfields(ARes);
    ASt->colNames = new std::wstring[ASt->colCount];
    ASt->colDeclTypes = new std::wstring[ASt->colCount];
    ASt->colTypeOids = new int[ASt->colCount];
    ASt->colDecimals.assign(ASt->colCount, -1);
    ASt->colRounded.assign(ASt->colCount, 0);
    ASt->colPrecision.assign(ASt->colCount, 0);
    ASt->rowTexts = new std::wstring[ASt->colCount];
    ASt->rowBlobSizes = new int[ASt->colCount];
    ASt->rowBlobs = new char*[ASt->colCount];

    for (int i = 0; i < ASt->colCount; i++)
    {
        const char* LName = PQfname(ARes, i);
        ASt->colNames[i] = LName ? Utf8ToWide(LName) : L"";

        int LOid = PQftype(ARes, i);
        ASt->colTypeOids[i] = LOid;
        ASt->colDeclTypes[i] = OidToDeclType(LOid);
        int LScale = 0;
        ASt->colPrecision[i] = NumericPrecision(ARes, i);
        if (NumericScale(ARes, i, LScale))
        {
            ASt->colDecimals[i] = LScale > 0 ? LScale : 0;
            ASt->colRounded[i] = LScale < 0 ? -LScale : 0;
        }

        ASt->rowBlobs[i] = nullptr;
        ASt->rowBlobSizes[i] = 0;
    }
}

/* Consume all remaining PQgetResult until NULL. False: a later statement of the same text failed, or the answer did not
   come to its end; the error is set. */
static bool ConsumeResults(PgDB* ADB, PGconn* AConn)
{
    bool LAllRight = true;
    while (PGresult* LRes = PgGetResult(ADB, AConn))
    {
        if (PQresultStatus(LRes) == PGRES_FATAL_ERROR)
        {
            SetErrorFromResult(ADB, LRes);
            LAllRight = false;
        }
        PQclear(LRes);
    }
    if (ADB->broken)
    {
        SetBrokenError(ADB);
        return false;
    }
    return LAllRight;
}

int __stdcall LumiPgsql_Prepare(HPgDB ADB, const wchar_t* ASQL, HPgStmt* AOutStmt)
{
    if (!ADB || !ASQL || !AOutStmt) return LumiPgsql_MISUSE;
    *AOutStmt = nullptr;

    auto* LDB = static_cast<PgDB*>(ADB);
    auto LSQL = WideToUtf8(ASQL);

    LDB->lastAffectedRows = 0;

    /* $N 파라미터가 있으면 즉시 실행하지 않고 deferred 모드로 둔다 — Bind* 로 값을 모은 뒤
       첫 Step 에서 PQsendQueryParams 로 실행. (무파라미터 경로는 아래 기존 스트리밍 그대로) */
    int LNParams = CountPgParams(LSQL);
    if (LNParams > 0)
    {
        auto* LDeferred = new PgStmt();
        LDeferred->db = LDB;
        LDeferred->deferred = true;
        LDeferred->executed = false;
        LDeferred->sqlUtf8 = LSQL;
        LDeferred->paramCount = LNParams;
        LDeferred->paramVals.resize(LNParams);
        LDeferred->paramLens.assign(LNParams, 0);
        LDeferred->paramFmts.assign(LNParams, 0);
        LDeferred->paramTypes.assign(LNParams, 0);
        LDeferred->paramNull.assign(LNParams, 1);  /* 미바인딩 파라미터는 NULL 로 처리 */
        *AOutStmt = static_cast<HPgStmt>(LDeferred);
        return LumiPgsql_OK;
    }

    /* Send query asynchronously + enable single-row mode for streaming */
    if (!PgSendQuery(LDB, LDB->worker, LSQL.c_str()))
    {
        SetErrorFromConn(LDB, LDB->worker);
        return LumiPgsql_ERROR;
    }

    if (!PQsetSingleRowMode(LDB->worker))
    {
        /* Fallback: consume and report error */
        ConsumeResults(LDB, LDB->worker);
        SetError(LDB, LumiPgsql_ERROR, "PQsetSingleRowMode failed");
        return LumiPgsql_ERROR;
    }

    /* Get first result to determine query type and column metadata */
    PGresult* LFirst = PgGetResult(LDB, LDB->worker);
    if (!LFirst)
    {
        SetErrorFromConn(LDB, LDB->worker);
        return LumiPgsql_ERROR;
    }

    ExecStatusType LStatus = PQresultStatus(LFirst);

    auto* LSt = new PgStmt();
    LSt->db = LDB;
    bool LAllRight = true;

    if (LStatus == PGRES_SINGLE_TUPLE)
    {
        /* SELECT with rows — first row available */
        CacheColumnMetadata(LSt, LFirst);
        LSt->pendingResult = LFirst;  /* Buffer for first Step call */
    }
    else if (LStatus == PGRES_TUPLES_OK)
    {
        /* SELECT with no rows (empty result set) — has column metadata */
        CacheColumnMetadata(LSt, LFirst);
        LSt->done = true;
        NoteRowCount(LDB, LFirst);
        PQclear(LFirst);
        LAllRight = ConsumeResults(LDB, LDB->worker);
    }
    else if (LStatus == PGRES_COMMAND_OK)
    {
        /* Non-SELECT (INSERT/UPDATE/DELETE) */
        LSt->colCount = 0;
        LSt->done = true;

        NoteRowCount(LDB, LFirst);

        PQclear(LFirst);
        LAllRight = ConsumeResults(LDB, LDB->worker);
    }
    else
    {
        /* Error */
        SetErrorFromResult(LDB, LFirst);
        PQclear(LFirst);
        ConsumeResults(LDB, LDB->worker);
        delete LSt;
        return LumiPgsql_ERROR;
    }

    /* "insert ...; select 1/0": the first statement went well, the text did not */
    if (!LAllRight)
    {
        FreeStmtBuffers(LSt);
        delete LSt;
        return LumiPgsql_ERROR;
    }

    *AOutStmt = static_cast<HPgStmt>(LSt);
    return LumiPgsql_OK;
}

/* Extract row data from a single-row PGresult into the text/blob cache */
static void ExtractRow(PgStmt* ASt, PGresult* ARes)
{
    for (int i = 0; i < ASt->colCount; i++)
    {
        /* Free previous blob if any */
        if (ASt->rowBlobs && ASt->rowBlobs[i])
        {
            PQfreemem(ASt->rowBlobs[i]);
            ASt->rowBlobs[i] = nullptr;
            ASt->rowBlobSizes[i] = 0;
        }

        if (PQgetisnull(ARes, 0, i))
        {
            ASt->rowTexts[i].clear();
        }
        else if (ASt->colTypeOids[i] == PG_BYTEA_OID)
        {
            /* Binary data — unescape from hex format */
            const char* LVal = PQgetvalue(ARes, 0, i);
            size_t LBlobLen = 0;
            unsigned char* LBlob = PQunescapeBytea((const unsigned char*)LVal, &LBlobLen);
            if (LBlob)
            {
                ASt->rowBlobs[i] = (char*)LBlob;
                ASt->rowBlobSizes[i] = (int)LBlobLen;
            }
            ASt->rowTexts[i].clear();
        }
        else
        {
            const char* LVal = PQgetvalue(ARes, 0, i);
            int LLen = PQgetlength(ARes, 0, i);
            ASt->rowTexts[i] = Utf8ToWide(LVal, LLen);
        }
    }
}

int __stdcall LumiPgsql_Step(HPgStmt AStmt)
{
    if (!AStmt) return LumiPgsql_MISUSE;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    LSt->rowFetched = false;

    /* deferred 파라미터 쿼리 — 첫 Step 에서 바인딩된 값으로 실행 */
    if (LSt->deferred && !LSt->executed)
    {
        LSt->executed = true;
        LSt->db->lastAffectedRows = 0;

        std::vector<const char*> LVals(LSt->paramCount);
        std::vector<int> LLens(LSt->paramCount);
        std::vector<int> LFmts(LSt->paramCount);
        for (int I = 0; I < LSt->paramCount; ++I)
        {
            if (LSt->paramNull[I])
            {
                LVals[I] = nullptr;
                LLens[I] = 0;
                LFmts[I] = 0;
            }
            else
            {
                LVals[I] = LSt->paramVals[I].data();
                LLens[I] = LSt->paramLens[I];
                LFmts[I] = LSt->paramFmts[I];
            }
        }

        if (!PgSendQueryParams(LSt->db, LSt->db->worker, LSt->sqlUtf8.c_str(), LSt->paramCount,
                LSt->paramTypes.data(), LVals.data(), LLens.data(), LFmts.data()))
        {
            SetErrorFromConn(LSt->db, LSt->db->worker);
            LSt->done = true;
            return LumiPgsql_ERROR;
        }
        /* single-row 모드 활성화. 실패는 명령 순서 위반 시에만 발생하며, 그 경우 libpq 는
           스트리밍 대신 전체 결과를 한 번에 버퍼링(PGRES_TUPLES_OK)한다 — 이미 쿼리를 전송한
           뒤라 Prepare 경로처럼 중단하지 않고 진행한다. 반환값을 무시해도 안전하지만, 실패 시
           대량 결과가 단일 result 로 들어와 첫 행만 metadata 로 소비될 수 있음에 유의. */
        PQsetSingleRowMode(LSt->db->worker);

        PGresult* LFirst = PgGetResult(LSt->db, LSt->db->worker);
        if (!LFirst)
        {
            SetErrorFromConn(LSt->db, LSt->db->worker);
            LSt->done = true;
            return LumiPgsql_ERROR;
        }

        ExecStatusType LStatus = PQresultStatus(LFirst);
        if (LStatus == PGRES_SINGLE_TUPLE)
        {
            CacheColumnMetadata(LSt, LFirst);
            LSt->pendingResult = LFirst;
        }
        else if (LStatus == PGRES_TUPLES_OK)
        {
            CacheColumnMetadata(LSt, LFirst);
            LSt->done = true;
            NoteRowCount(LSt->db, LFirst);
            PQclear(LFirst);
            if (!ConsumeResults(LSt->db, LSt->db->worker)) return LumiPgsql_ERROR;
        }
        else if (LStatus == PGRES_COMMAND_OK)
        {
            LSt->colCount = 0;
            LSt->done = true;
            NoteRowCount(LSt->db, LFirst);
            PQclear(LFirst);
            if (!ConsumeResults(LSt->db, LSt->db->worker)) return LumiPgsql_ERROR;
        }
        else
        {
            SetErrorFromResult(LSt->db, LFirst);
            PQclear(LFirst);
            ConsumeResults(LSt->db, LSt->db->worker);
            LSt->done = true;
            return LumiPgsql_ERROR;
        }
    }

    if (LSt->colCount == 0 || LSt->done)
        return LumiPgsql_DONE;

    /* Free previous currentResult */
    if (LSt->currentResult)
    {
        PQclear(LSt->currentResult);
        LSt->currentResult = nullptr;
    }

    /* Use buffered first row or fetch next */
    PGresult* LRow;
    if (LSt->pendingResult)
    {
        LRow = LSt->pendingResult;
        LSt->pendingResult = nullptr;
    }
    else
    {
        LRow = PgGetResult(LSt->db, LSt->db->worker);
    }

    if (!LRow)
    {
        LSt->done = true;
        /* 답이 없어 버린 연결 — 행이 끝난 것이 아니다. */
        if (LSt->db->broken)
        {
            SetBrokenError(LSt->db);
            return LumiPgsql_ERROR;
        }
        return LumiPgsql_DONE;
    }

    ExecStatusType LStatus = PQresultStatus(LRow);
    if (LStatus == PGRES_SINGLE_TUPLE)
    {
        LSt->currentResult = LRow;
        ExtractRow(LSt, LRow);
        LSt->rowFetched = true;
        return LumiPgsql_ROW;
    }

    /* Check for mid-stream error */
    if (LStatus == PGRES_FATAL_ERROR)
    {
        SetErrorFromResult(LSt->db, LRow);
        PQclear(LRow);
        ConsumeResults(LSt->db, LSt->db->worker);
        LSt->done = true;
        return LumiPgsql_ERROR;
    }

    /* PGRES_TUPLES_OK = end of rows; consume final NULL result */
    NoteRowCount(LSt->db, LRow);
    PQclear(LRow);
    LSt->done = true;
    return ConsumeResults(LSt->db, LSt->db->worker) ? LumiPgsql_DONE : LumiPgsql_ERROR;
}

int __stdcall LumiPgsql_Finalize(HPgStmt AStmt)
{
    if (!AStmt) return LumiPgsql_MISUSE;
    auto* LSt = static_cast<PgStmt*>(AStmt);

    if (LSt->currentResult) PQclear(LSt->currentResult);
    if (LSt->pendingResult) PQclear(LSt->pendingResult);

    /* Consume any remaining results to clear the connection pipeline.
       미실행 deferred stmt 는 worker 에 보낸 쿼리가 없으므로 건너뛴다. */
    if (!LSt->done && !(LSt->deferred && !LSt->executed))
        ConsumeResults(LSt->db, LSt->db->worker);

    FreeStmtBuffers(LSt);
    delete LSt;
    return LumiPgsql_OK;
}

int __stdcall LumiPgsql_Reset(HPgStmt AStmt)
{
    if (!AStmt) return LumiPgsql_MISUSE;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    LSt->rowFetched = false;

    /* deferred(파라미터) stmt 는 원본 SQL 을 보관하므로 재실행으로 커서를 되감을 수 있다.
       다음 Step 이 현재 파라미터로 다시 execute 하도록 상태만 되돌린다 — caller 가 Reset 후
       Bind* 로 값을 바꿀 수 있어 여기서 재실행하지 않는다(MySQL 판과 동일 이유).
       무파라미터 stmt 는 SQL 을 보관하지 않아 재실행 불가 — rowFetched 리셋만 수행. */
    if (LSt->deferred)
    {
        /* 이전 실행이 남긴 버퍼/파이프라인을 먼저 정리한다. */
        if (LSt->currentResult)
        {
            PQclear(LSt->currentResult);
            LSt->currentResult = nullptr;
        }
        if (LSt->pendingResult)
        {
            PQclear(LSt->pendingResult);
            LSt->pendingResult = nullptr;
        }

        /* 미소비 결과가 남아 있으면 drain — 재실행 전 worker 연결을 idle 로 되돌린다. */
        if (LSt->executed && !LSt->done && LSt->db)
            ConsumeResults(LSt->db, LSt->db->worker);

        /* 이전 실행이 캐시한 컬럼 메타/행 버퍼 해제 — 재실행 시 CacheColumnMetadata 가
           new[] 로 다시 할당하므로, 먼저 비우지 않으면 이전 버퍼가 누수된다.
           (FreeStmtBuffers 는 colCount 로 rowBlobs 를 순회하므로 리셋 전에 호출.) */
        FreeStmtBuffers(LSt);
        LSt->colCount = 0;

        LSt->executed = false;
        LSt->done = false;
    }
    return LumiPgsql_OK;
}

/* ---- Column Info ---- */

int __stdcall LumiPgsql_ColumnCount(HPgStmt AStmt)
{
    if (!AStmt) return 0;
    return static_cast<PgStmt*>(AStmt)->colCount;
}

const wchar_t* __stdcall LumiPgsql_ColumnName(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount) return L"";
    return LSt->colNames[ACol].c_str();
}

int __stdcall LumiPgsql_ColumnType(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return LumiPgsql_NULL;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return LumiPgsql_NULL;
    if (!LSt->currentResult || PQgetisnull(LSt->currentResult, 0, ACol)) return LumiPgsql_NULL;
    return OidToColType(LSt->colTypeOids[ACol]);
}

const wchar_t* __stdcall LumiPgsql_ColumnDeclType(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount) return L"";
    return LSt->colDeclTypes[ACol].c_str();
}

int __stdcall LumiPgsql_ColumnDecimals(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return -1;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount || ACol >= (int)LSt->colDecimals.size()) return -1;
    return LSt->colDecimals[ACol];
}

int __stdcall LumiPgsql_ColumnRoundedDigits(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount || ACol >= (int)LSt->colRounded.size()) return 0;
    return LSt->colRounded[ACol];
}

int __stdcall LumiPgsql_ColumnPrecision(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount || ACol >= (int)LSt->colPrecision.size()) return 0;
    return LSt->colPrecision[ACol];
}

int64_t __stdcall LumiPgsql_ColumnInt64(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0;
    if (!LSt->currentResult || PQgetisnull(LSt->currentResult, 0, ACol)) return 0;
    return _wtoi64(LSt->rowTexts[ACol].c_str());
}

double __stdcall LumiPgsql_ColumnDouble(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return 0.0;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0.0;
    if (!LSt->currentResult || PQgetisnull(LSt->currentResult, 0, ACol)) return 0.0;
    return _wtof(LSt->rowTexts[ACol].c_str());
}

const wchar_t* __stdcall LumiPgsql_ColumnText(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return nullptr;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return nullptr;
    if (!LSt->currentResult || PQgetisnull(LSt->currentResult, 0, ACol)) return nullptr;
    return LSt->rowTexts[ACol].c_str();
}

const void* __stdcall LumiPgsql_ColumnBlob(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return nullptr;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return nullptr;
    if (!LSt->currentResult || PQgetisnull(LSt->currentResult, 0, ACol)) return nullptr;
    return LSt->rowBlobs[ACol];
}

int __stdcall LumiPgsql_ColumnBytes(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0;
    if (!LSt->currentResult || PQgetisnull(LSt->currentResult, 0, ACol)) return 0;
    return LSt->rowBlobSizes[ACol];
}

int __stdcall LumiPgsql_ColumnIsNull(HPgStmt AStmt, int ACol)
{
    if (!AStmt) return 1;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 1;
    if (!LSt->currentResult) return 1;
    return PQgetisnull(LSt->currentResult, 0, ACol) ? 1 : 0;
}

/* ---- Parameter Binding ---- */

int __stdcall LumiPgsql_BindParamCount(HPgStmt AStmt)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    /* 파라미터는 deferred 경로에서만 존재한다. 무파라미터(no-$N) stmt 는 0.
       (currentResult 는 행/명령 결과라 PQnparams 가 의미 없는 0 을 반환했었음) */
    return LSt->deferred ? LSt->paramCount : 0;
}

/* deferred stmt 의 1-based 파라미터 슬롯에 텍스트 값을 저장. 범위 밖이면 무시. */
static int BindPgText(PgStmt* ASt, int AIdx, const std::string& AVal)
{
    if (!ASt->deferred || AIdx < 1 || AIdx > ASt->paramCount) return LumiPgsql_OK;
    int LK = AIdx - 1;
    ASt->paramVals[LK] = AVal;
    ASt->paramLens[LK] = 0;
    ASt->paramFmts[LK] = 0;   /* text */
    ASt->paramTypes[LK] = 0;
    ASt->paramNull[LK] = 0;
    return LumiPgsql_OK;
}

int __stdcall LumiPgsql_BindInt64(HPgStmt AStmt, int AIdx, int64_t AValue)
{
    if (!AStmt) return LumiPgsql_MISUSE;
    char LBuf[32];
    _i64toa_s(AValue, LBuf, sizeof(LBuf), 10);
    return BindPgText(static_cast<PgStmt*>(AStmt), AIdx, LBuf);
}

int __stdcall LumiPgsql_BindDouble(HPgStmt AStmt, int AIdx, double AValue)
{
    if (!AStmt) return LumiPgsql_MISUSE;
    char LBuf[64];
    snprintf(LBuf, sizeof(LBuf), "%.17g", AValue);
    return BindPgText(static_cast<PgStmt*>(AStmt), AIdx, LBuf);
}

/* AText: 십진수('.' 구분자). 타입을 numeric 으로 알린다 — 알리지 않으면 $1 + 1 의 $1 을 integer 로 정하고
   1234.5678 을 거절하며, $1 / 2 는 값이 5 일 때 정수 나눗셈이 된다. */
int __stdcall LumiPgsql_BindNumeric(HPgStmt AStmt, int AIdx, const wchar_t* AText)
{
    constexpr unsigned int NUMERIC_OID = 1700;
    if (!AStmt || !AText) return LumiPgsql_MISUSE;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    int LRC = BindPgText(LSt, AIdx, WideToUtf8(AText));
    if (LSt->deferred && AIdx >= 1 && AIdx <= LSt->paramCount)
        LSt->paramTypes[AIdx - 1] = NUMERIC_OID;
    return LRC;
}

/* 서버가 문장의 파라미터를 어떤 타입으로 보는지 묻는다 — 준비만 하고 실행하지 않는다.
   ATypes: 우리가 정해 알리는 타입(0 = 서버가 추론), AOutTypes: 답. 둘 다 ACount 칸.
   OK = 답을 받음, ERROR = 서버가 문장을 거절(오류 글과 SQLSTATE), MISUSE = 물을 수 없는 상태(실패한 트랜잭션, 끊긴 연결).
   트랜잭션 안에서는 거절이 트랜잭션을 깨므로 SAVEPOINT 로 감싼다. */
int __stdcall LumiPgsql_DescribeParams(HPgDB ADB, const wchar_t* ASQL, const int* ATypes, int ACount, int* AOutTypes)
{
    if (!ADB || !ASQL || !ATypes || !AOutTypes || ACount < 1) return LumiPgsql_MISUSE;
    auto* LDB = static_cast<PgDB*>(ADB);
    PGconn* LConn = LDB->worker;
    if (LDB->broken) return LumiPgsql_MISUSE;

    PGTransactionStatusType LTransaction = PQtransactionStatus(LConn);
    if (LTransaction != PQTRANS_IDLE && LTransaction != PQTRANS_INTRANS) return LumiPgsql_MISUSE;

    try
    {
        std::string LSQL = WideToUtf8(ASQL);
        int LCount = CountPgParams(LSQL);
        if (LCount > ACount) return LumiPgsql_MISUSE;
        std::vector<unsigned int> LTypes(ATypes, ATypes + LCount);
        for (int I = 0; I < ACount; ++I) AOutTypes[I] = 0;

        if (LTransaction == PQTRANS_INTRANS)
        {
            PGresult* LSp = PgExec(LDB, LConn, "SAVEPOINT _lumi_params");
            bool LSaved = LSp && PQresultStatus(LSp) == PGRES_COMMAND_OK;
            PQclear(LSp);
            if (!LSaved) return LumiPgsql_MISUSE;
        }

        bool LOk = false;
        PGresult* LRes = PgPrepareUnnamed(LDB, LConn, LSQL.c_str(), LCount, LTypes.data());
        if (LRes && PQresultStatus(LRes) == PGRES_COMMAND_OK)
        {
            PQclear(LRes);
            LRes = PgDescribeUnnamed(LDB, LConn);
            if (LRes && PQresultStatus(LRes) == PGRES_COMMAND_OK)
            {
                LOk = true;
                for (int I = 0; I < LCount && I < PQnparams(LRes); ++I)
                    AOutTypes[I] = (int)PQparamtype(LRes, I);
            }
        }
        if (!LOk && LRes) SetErrorFromResult(LDB, LRes);
        bool LAnswered = LRes != nullptr;
        PQclear(LRes);

        if (LTransaction == PQTRANS_INTRANS && !LDB->broken)
        {
            if (!LOk) PQclear(PgExec(LDB, LConn, "ROLLBACK TO SAVEPOINT _lumi_params"));
            PQclear(PgExec(LDB, LConn, "RELEASE SAVEPOINT _lumi_params"));
        }
        return LOk ? LumiPgsql_OK : (LAnswered ? LumiPgsql_ERROR : LumiPgsql_MISUSE);
    }
    catch (...) { return LumiPgsql_MISUSE; }
}

int __stdcall LumiPgsql_BindText(HPgStmt AStmt, int AIdx, const wchar_t* AValue)
{
    if (!AStmt) return LumiPgsql_MISUSE;
    return BindPgText(static_cast<PgStmt*>(AStmt), AIdx, AValue ? WideToUtf8(AValue) : std::string());
}

int __stdcall LumiPgsql_BindBlob(HPgStmt AStmt, int AIdx, const void* AData, int ASize)
{
    if (!AStmt) return LumiPgsql_MISUSE;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (!LSt->deferred || AIdx < 1 || AIdx > LSt->paramCount) return LumiPgsql_OK;
    int LK = AIdx - 1;
    if (AData && ASize > 0)
        LSt->paramVals[LK].assign(static_cast<const char*>(AData), ASize);
    else
        LSt->paramVals[LK].clear();
    LSt->paramLens[LK] = ASize;
    LSt->paramFmts[LK] = 1;   /* binary */
    LSt->paramTypes[LK] = 0;
    LSt->paramNull[LK] = 0;
    return LumiPgsql_OK;
}

int __stdcall LumiPgsql_BindNull(HPgStmt AStmt, int AIdx)
{
    if (!AStmt) return LumiPgsql_MISUSE;
    auto* LSt = static_cast<PgStmt*>(AStmt);
    if (!LSt->deferred || AIdx < 1 || AIdx > LSt->paramCount) return LumiPgsql_OK;
    LSt->paramNull[AIdx - 1] = 1;
    LSt->paramTypes[AIdx - 1] = 0;
    return LumiPgsql_OK;
}

/* ---- Transaction ---- */

int __stdcall LumiPgsql_Begin(HPgDB ADB)
{
    if (!ADB) return LumiPgsql_MISUSE;
    return LumiPgsql_Execute(ADB, L"BEGIN");
}

int __stdcall LumiPgsql_Commit(HPgDB ADB)
{
    if (!ADB) return LumiPgsql_MISUSE;
    return LumiPgsql_Execute(ADB, L"COMMIT");
}

int __stdcall LumiPgsql_Rollback(HPgDB ADB)
{
    if (!ADB) return LumiPgsql_MISUSE;
    return LumiPgsql_Execute(ADB, L"ROLLBACK");
}

int __stdcall LumiPgsql_IsAutoCommit(HPgDB ADB)
{
    int LStatus = LumiPgsql_TransactionStatus(ADB);
    return (LStatus == PQTRANS_INTRANS || LStatus == PQTRANS_INERROR) ? 0 : 1;
}

/* What the server said with its last answer, however the transaction was begun: no round trip.
   0 none, 1 a statement is still running, 2 open, 3 failed (a COMMIT would roll back), 4 unknown (no connection). */
int __stdcall LumiPgsql_TransactionStatus(HPgDB ADB)
{
    if (!ADB) return PQTRANS_UNKNOWN;
    auto* LDB = static_cast<PgDB*>(ADB);
    if (LDB->broken) return PQTRANS_UNKNOWN;
    return PQtransactionStatus(LDB->worker);
}

/* ---- Interrupt ---- */

int __stdcall LumiPgsql_Cancel(HPgDB ADB)
{
    if (!ADB) return LumiPgsql_MISUSE;
    auto* LDB = static_cast<PgDB*>(ADB);

    /* 주의: PQcancel 은 서버에 새로 접속해서 취소를 청한다 — 답하지 않는 서버에서는 그 접속이 오래 걸린다. */
    if (LDB->broken) return LumiPgsql_ERROR;

    PGcancel* LCancel = PQgetCancel(LDB->worker);
    if (!LCancel)
    {
        SetError(LDB, LumiPgsql_ERROR, "PQgetCancel returned NULL");
        return LumiPgsql_ERROR;
    }

    char LErrBuf[256];
    int LRC = PQcancel(LCancel, LErrBuf, sizeof(LErrBuf));
    PQfreeCancel(LCancel);

    if (!LRC)
    {
        SetError(LDB, LumiPgsql_ERROR, LErrBuf);
        return LumiPgsql_ERROR;
    }

    return LumiPgsql_OK;
}

/* ---- Server-side notices ---- */

int __stdcall LumiPgsql_GetNoticeCount(HPgDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<PgDB*>(ADB);
    std::lock_guard<std::mutex> LLock(LDB->noticesMutex);
    return static_cast<int>(LDB->notices.size());
}

/* 반환값 규약 (호출자 Connection.pas DrainServerMessages 와 정합):
 *   > 0 : ABuf 에 기록한 wchar 개수(널 제외). 호출자는 이 길이만큼 SetString 한다.
 *   = 0 : 누적된 NOTICE 없음.
 *   < 0 : 버퍼가 부족(또는 ABuf=nil)해 아무것도 기록하지 못함. 누적은 비우지 않으므로
 *         호출자가 더 큰 버퍼로 재호출할 수 있다. 절댓값은 필요한 길이(널 포함)다.
 *         호출자의 `> 0` 성공 판정과 명확히 구분되어 미기록 버퍼 오독을 방지한다.
 * 부분 기록은 하지 않는다 — 성공 시에만 버퍼를 채우고 누적을 비운다. */
int __stdcall LumiPgsql_DrainNotices(HPgDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<PgDB*>(ADB);
    std::lock_guard<std::mutex> LLock(LDB->noticesMutex);
    if (LDB->notices.empty()) { if (ABuf && ABufLen > 0) ABuf[0] = 0; return 0; }

    /* 모든 누적 라인을 '\n' 으로 join. ABuf 가 nil 또는 부족하면 누적은 비우지 않음. */
    std::wstring LJoined;
    for (size_t i = 0; i < LDB->notices.size(); ++i)
    {
        if (i > 0) LJoined += L"\n";
        LJoined += LDB->notices[i];
    }

    int LLen = static_cast<int>(LJoined.size());
    /* 버퍼 없음/부족 — 부분 기록하지 않으므로 음수(재호출 신호)로 반환한다. 절댓값은
       널 포함 필요 길이. 누적은 보존해 호출자가 더 큰 버퍼로 재시도할 수 있게 한다. */
    if (!ABuf || ABufLen < LLen + 1)
        return -(LLen + 1);

    wcsncpy_s(ABuf, ABufLen, LJoined.c_str(), _TRUNCATE);
    LDB->notices.clear();
    return LLen;   /* 기록한 wchar 개수(널 제외) — 호출자가 SetString 길이로 사용 */
}

/* ---- Bulk COPY FROM STDIN ---- */

int __stdcall LumiPgsql_CopyBegin(HPgDB ADB, const wchar_t* ASQL)
{
    if (!ADB || !ASQL) return LumiPgsql_MISUSE;
    auto* LDB = static_cast<PgDB*>(ADB);

    /* worker connection 사용 — 메타 connection 은 free 상태 유지. */
    PGconn* LConn = LDB->worker;
    if (!LConn) LConn = LDB->primary;
    if (!LConn) return LumiPgsql_MISUSE;

    std::string LSql = WideToUtf8(ASQL);
    PGresult* LRes = PgExec(LDB, LConn, LSql.c_str());
    if (!LRes) return LumiPgsql_NOMEM;

    ExecStatusType LStatus = PQresultStatus(LRes);
    if (LStatus != PGRES_COPY_IN)
    {
        SetErrorFromResult(LDB, LRes);
        PQclear(LRes);
        return LumiPgsql_ERROR;
    }
    PQclear(LRes);
    return LumiPgsql_OK;
}

int __stdcall LumiPgsql_CopyData(HPgDB ADB, const char* AData, int ALen)
{
    if (!ADB || !AData || ALen <= 0) return LumiPgsql_MISUSE;
    auto* LDB = static_cast<PgDB*>(ADB);
    PGconn* LConn = LDB->worker;
    if (!LConn) LConn = LDB->primary;
    if (!LConn) return LumiPgsql_MISUSE;

    int LRC = PgPutCopyData(LDB, LConn, AData, ALen);
    if (LRC == -1)
    {
        SetErrorFromConn(LDB, LConn);
        return LumiPgsql_ERROR;
    }
    if (LRC == 0)
        return LumiPgsql_BUSY;  /* 비-blocking 모드에서만 발생 — 호출자가 재시도 */
    return LumiPgsql_OK;
}

int __stdcall LumiPgsql_CopyEnd(HPgDB ADB, const wchar_t* AErrorMsg)
{
    if (!ADB) return LumiPgsql_MISUSE;
    auto* LDB = static_cast<PgDB*>(ADB);
    PGconn* LConn = LDB->worker;
    if (!LConn) LConn = LDB->primary;
    if (!LConn) return LumiPgsql_MISUSE;

    /* AErrorMsg 가 nil 이 아니면 클라이언트 측 오류로 종료 (서버가 ROLLBACK). */
    std::string LErrUtf8;
    const char* LErrPtr = nullptr;
    if (AErrorMsg && *AErrorMsg)
    {
        LErrUtf8 = WideToUtf8(AErrorMsg);
        LErrPtr = LErrUtf8.c_str();
    }

    int LRC = PgPutCopyEnd(LDB, LConn, LErrPtr);
    if (LRC == -1)
    {
        SetErrorFromConn(LDB, LConn);
        return LumiPgsql_ERROR;
    }

    /* 결과 수거 — 보통 PGRES_COMMAND_OK / PGRES_FATAL_ERROR. */
    PGresult* LRes = PgGetResult(LDB, LConn);
    while (LRes != nullptr)
    {
        ExecStatusType LStatus = PQresultStatus(LRes);
        if ((LStatus != PGRES_COMMAND_OK) && (LStatus != PGRES_TUPLES_OK))
        {
            SetErrorFromResult(LDB, LRes);
            PQclear(LRes);
            /* 추가 결과 drain */
            while (PGresult* LMore = PgGetResult(LDB, LConn)) PQclear(LMore);
            return LumiPgsql_ERROR;
        }
        PQclear(LRes);
        LRes = PgGetResult(LDB, LConn);
    }
    return LumiPgsql_OK;
}
