/**
 * lumioracle.cpp - Core implementation: lifecycle, query, bind, transaction, cancel
 *
 * OCI UTF-16 mode: all string I/O uses wchar_t* with OCI_UTF16ID.
 * Dual connection: primary (metadata) + worker (user queries).
 */
#include "lumioracle.h"
#include "lumioracle_internal.h"
#include <cstdlib>
#include <cstring>
#include <cwchar>

/* ---- Helper: create OCI handles for one connection ---- */
/* A name Oracle keeps in so many bytes, cut between two characters. A longer one is an error (ORA-24960). */
static std::wstring CutName(std::string AName, size_t AMaxBytes)
{
    if (AName.size() > AMaxBytes)
    {
        size_t LEnd = AMaxBytes;
        while (LEnd > 0 && (static_cast<unsigned char>(AName[LEnd]) & 0xC0) == 0x80)
            LEnd--;
        AName.resize(LEnd);
    }
    return Utf8ToWide(AName.c_str());
}

static bool ConnectOne(OracleDB* ADB, const wchar_t* AConnStr,
    const wchar_t* AUser, const wchar_t* APass, int AFlags,
    OCIError** AOutErr, OCIServer** AOutSrv,
    OCISvcCtx** AOutSvc, OCISession** AOutSes)
{
    sword LRC;

    /* Allocate error handle */
    LRC = OCIHandleAlloc(ADB->env, (void**)AOutErr, OCI_HTYPE_ERROR, 0, nullptr);
    if (LRC != OCI_SUCCESS)
    {
        SetError(ADB, LumiOracle_NOMEM, L"OCIHandleAlloc(error) failed");
        return false;
    }

    /* Allocate server handle */
    LRC = OCIHandleAlloc(ADB->env, (void**)AOutSrv, OCI_HTYPE_SERVER, 0, nullptr);
    if (LRC != OCI_SUCCESS)
    {
        SetError(ADB, LumiOracle_NOMEM, L"OCIHandleAlloc(server) failed");
        return false;
    }

    /* Attach to server using Easy Connect string (UTF-16) */
    ub4 LConnLen = (ub4)wcslen(AConnStr);
    LRC = OCIServerAttach(*AOutSrv, *AOutErr,
        (const OraText*)AConnStr, LConnLen * sizeof(wchar_t), OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(ADB, *AOutErr);
        return false;
    }

    /* Allocate service context */
    LRC = OCIHandleAlloc(ADB->env, (void**)AOutSvc, OCI_HTYPE_SVCCTX, 0, nullptr);
    if (LRC != OCI_SUCCESS)
    {
        SetError(ADB, LumiOracle_NOMEM, L"OCIHandleAlloc(svcctx) failed");
        return false;
    }

    /* Set server on service context */
    OCIAttrSet(*AOutSvc, OCI_HTYPE_SVCCTX, *AOutSrv, 0, OCI_ATTR_SERVER, *AOutErr);

    /* Allocate session handle */
    LRC = OCIHandleAlloc(ADB->env, (void**)AOutSes, OCI_HTYPE_SESSION, 0, nullptr);
    if (LRC != OCI_SUCCESS)
    {
        SetError(ADB, LumiOracle_NOMEM, L"OCIHandleAlloc(session) failed");
        return false;
    }

    /* Set username (UTF-16, byte length) */
    ub4 LUserLen = (ub4)(wcslen(AUser) * sizeof(wchar_t));
    OCIAttrSet(*AOutSes, OCI_HTYPE_SESSION, (void*)AUser, LUserLen,
        OCI_ATTR_USERNAME, *AOutErr);

    /* Set password (UTF-16, byte length) */
    ub4 LPassLen = (ub4)(wcslen(APass) * sizeof(wchar_t));
    OCIAttrSet(*AOutSes, OCI_HTYPE_SESSION, (void*)APass, LPassLen,
        OCI_ATTR_PASSWORD, *AOutErr);

    /* who this is, for the server's monitor (V$SESSION.MODULE) */
    if (!ADB->moduleName.empty())
        OCIAttrSet(*AOutSes, OCI_HTYPE_SESSION, (void*)ADB->moduleName.c_str(),
            (ub4)(ADB->moduleName.size() * sizeof(wchar_t)), OCI_ATTR_MODULE, *AOutErr);

    /* Begin session */
    ub4 LCredt = OCI_CRED_RDBMS;
    ub4 LMode = OCI_DEFAULT;
    if (AFlags & LumiOracle_FLAG_SYSDBA)
        LMode = OCI_SYSDBA;

    LRC = OCISessionBegin(*AOutSvc, *AOutErr, *AOutSes, LCredt, LMode);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(ADB, *AOutErr);
        return false;
    }

    /* Set session on service context */
    OCIAttrSet(*AOutSvc, OCI_HTYPE_SVCCTX, *AOutSes, 0, OCI_ATTR_SESSION, *AOutErr);

    return true;
}

/* ---- Helper: disconnect one connection ---- */
static void DisconnectOne(OracleDB* ADB,
    OCIError* AErr, OCIServer* ASrv, OCISvcCtx* ASvc, OCISession* ASes)
{
    /* 주의: 답이 없어 버린 연결은 세션을 끝낸다고 서버에 알리지 않는다 — 그 왕복이 또 답을 기다린다. */
    if (ASes && ASvc && AErr && !ADB->broken)
        OCISessionEnd(ASvc, AErr, ASes, OCI_DEFAULT);
    if (ASrv && AErr)
        OCIServerDetach(ASrv, AErr, OCI_DEFAULT);
    if (ASes) OCIHandleFree(ASes, OCI_HTYPE_SESSION);
    if (ASvc) OCIHandleFree(ASvc, OCI_HTYPE_SVCCTX);
    if (ASrv) OCIHandleFree(ASrv, OCI_HTYPE_SERVER);
    if (AErr) OCIHandleFree(AErr, OCI_HTYPE_ERROR);
}

/* ---- Helper: get server version string ---- */
static std::wstring GetServerVersion(OracleDB* ADB)
{
    wchar_t LBuf[512];
    memset(LBuf, 0, sizeof(LBuf));
    ub4 LVer = 0;
    sword LRC = OCIServerVersion(ADB->svcPrimary, ADB->errPrimary,
        (OraText*)LBuf, (ub4)sizeof(LBuf), OCI_HTYPE_SVCCTX);
    if (LRC == OCI_SUCCESS || LRC == OCI_SUCCESS_WITH_INFO)
        return std::wstring(LBuf);
    return L"";
}

/* ---- Helper: extract major version ---- */
static int ExtractMajorVersion(const std::wstring& AVersion)
{
    /* "Oracle Database 23c ... Version 23.0.0.0.0" — find first digit */
    for (size_t i = 0; i < AVersion.size(); i++)
    {
        if (AVersion[i] >= L'0' && AVersion[i] <= L'9')
        {
            int LVal = 0;
            while (i < AVersion.size() && AVersion[i] >= L'0' && AVersion[i] <= L'9')
            {
                LVal = LVal * 10 + (AVersion[i] - L'0');
                i++;
            }
            return LVal;
        }
    }
    return 0;
}

/* ---- Helper: simple query on a connection, returns text result ---- */
static bool SimpleExec(OracleDB* ADB, OCISvcCtx* ASvc, OCIError* AErr,
    const wchar_t* ASQL)
{
    OCIStmt* LStmt = nullptr;
    sword LRC = OCIHandleAlloc(ADB->env, (void**)&LStmt, OCI_HTYPE_STMT, 0, nullptr);
    if (LRC != OCI_SUCCESS) return false;

    ub4 LSQLLen = (ub4)wcslen(ASQL);
    LRC = OCIStmtPrepare(LStmt, AErr, (const OraText*)ASQL,
        LSQLLen * sizeof(wchar_t), OCI_NTV_SYNTAX, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return false;
    }

    LRC = OCIStmtExecute(ASvc, LStmt, AErr, 1, 0, nullptr, nullptr, OCI_DEFAULT);
    bool LOk = (LRC == OCI_SUCCESS || LRC == OCI_SUCCESS_WITH_INFO);

    OCIHandleFree(LStmt, OCI_HTYPE_STMT);
    return LOk;
}

/* ================================================================ */
/*                         Lifecycle                                 */
/* ================================================================ */

/* ---- Helper: a failed open ----
 * The handle goes back to the caller with the error in it (ORA-01017, ORA-12541 ...): the caller reads the
 * message and closes the handle. Before, the handle was deleted here and the error with it, so the caller could
 * say no more than "failed to connect" (and named the address it had, password included). The OCI handles are
 * released here; LumiOracle_Close then only frees the object. */
static int FailOpen(OracleDB* ADB, HOracleDB* AOutDB)
{
    int LCode = ADB->lastErrorCode;

    /* a worker of its own (dual=1), possibly half made, then the primary (DisconnectOne takes nil) */
    if (ADB->errWorker != ADB->errPrimary)
        DisconnectOne(ADB, ADB->errWorker, ADB->srvWorker, ADB->svcWorker, ADB->sesWorker);
    DisconnectOne(ADB, ADB->errPrimary, ADB->srvPrimary, ADB->svcPrimary, ADB->sesPrimary);
    ADB->errWorker = nullptr;
    ADB->srvWorker = nullptr;
    ADB->svcWorker = nullptr;
    ADB->sesWorker = nullptr;
    ADB->errPrimary = nullptr;
    ADB->srvPrimary = nullptr;
    ADB->svcPrimary = nullptr;
    ADB->sesPrimary = nullptr;

    if (ADB->env)
    {
        OCIHandleFree(ADB->env, OCI_HTYPE_ENV);
        ADB->env = nullptr;
    }

    *AOutDB = static_cast<HOracleDB>(ADB);
    return LCode ? LCode : LumiOracle_ERROR;
}

int __stdcall LumiOracle_Open(const wchar_t* AURI, HOracleDB* AOutDB)
{
    if (!AOutDB) return LumiOracle_MISUSE;
    *AOutDB = nullptr;

    if (!AURI || !*AURI) return LumiOracle_MISUSE;

    /* Parse URI: oracle://user:password@host:port/service_name?sysdba=1 */
    URIParams LP;
    LP.port = 0;
    if (!ParseURI(AURI, LP))
        return LumiOracle_MISUSE;

    if (LP.port <= 0) LP.port = 1521;

    int LFlags = 0;
    if (LP.options.count("sysdba") && LP.options["sysdba"] == "1")
        LFlags |= LumiOracle_FLAG_SYSDBA;

    /* Build Easy Connect string: host:port/service_name */
    auto LConnUtf8 = LP.host + ":" + std::to_string(LP.port) + "/" + LP.database;
    auto LConnW = Utf8ToWide(LConnUtf8.c_str());
    auto LUserW = Utf8ToWide(LP.user.c_str());
    auto LPassW = Utf8ToWide(LP.password.c_str());

    /* NOTE: never memset — OracleDB contains std::wstring/SRWLOCK members that are
       already value-initialized by NSDMI via `new OracleDB()`. A memset would
       corrupt those non-trivial members (UB). */
    auto* LDB = new OracleDB();
    LDB->connectString = LConnW;
    LDB->user = LUserW;
    LDB->moduleName = CutName(LP.options["application_name"], 48);
    LDB->database = Utf8ToWide(LP.database.c_str());

    /* Create OCI environment with UTF-16 */
    sword LRC = OCIEnvNlsCreate(&LDB->env, OCI_THREADED | OCI_OBJECT,
        nullptr, nullptr, nullptr, nullptr, 0, nullptr,
        OCI_UTF16ID, OCI_UTF16ID);
    if (LRC != OCI_SUCCESS || !LDB->env)
    {
        SetError(LDB, LumiOracle_ERROR, L"OCIEnvNlsCreate failed");
        LDB->env = nullptr;
        return FailOpen(LDB, AOutDB);
    }

    /* Primary connection (metadata, UI thread) */
    if (!ConnectOne(LDB, LConnW.c_str(), LUserW.c_str(), LPassW.c_str(), LFlags,
        &LDB->errPrimary, &LDB->srvPrimary, &LDB->svcPrimary, &LDB->sesPrimary))
    {
        /* 부분 할당된 primary 핸들을 정리하고, 오류를 든 핸들을 돌려준다(호출자가 글을 읽고 닫는다). */
        return FailOpen(LDB, AOutDB);
    }

    /* Worker connection (queries, background thread).
       주의: 기본은 primary 를 함께 쓴다(서버 세션 1개). 연결 풀은 항목마다 이 핸들을 하나씩 들고 있어,
       둘씩 열면 풀 최대치의 두 배가 서버 세션 한도를 먼저 다 쓴다(부하 시험).
       URI 의 dual=1 이면 따로 연다 — 긴 쿼리를 도는 동안 같은 핸들로 메타데이터를 조회하는 도구용. */
    if (LP.options.count("dual") && LP.options["dual"] == "1")
    {
        if (!ConnectOne(LDB, LConnW.c_str(), LUserW.c_str(), LPassW.c_str(), LFlags,
            &LDB->errWorker, &LDB->srvWorker, &LDB->svcWorker, &LDB->sesWorker))
        {
            /* worker 부분 할당분 + 정상 primary 를 역순 정리하고, 오류를 든 핸들을 돌려준다. */
            return FailOpen(LDB, AOutDB);
        }
    }
    else
    {
        LDB->errWorker = LDB->errPrimary;
        LDB->srvWorker = LDB->srvPrimary;
        LDB->svcWorker = LDB->svcPrimary;
        LDB->sesWorker = LDB->sesPrimary;
    }

    /* Dedicated error handle for LumiOracle_Cancel (OCIBreak/OCIReset from the UI
       thread must NOT share errWorker, which the worker uses concurrently). */
    OCIHandleAlloc(LDB->env, (void**)&LDB->errCancel, OCI_HTYPE_ERROR, 0, nullptr);

    /* Cache server version */
    LDB->serverVersion = GetServerVersion(LDB);
    LDB->majorVersion = ExtractMajorVersion(LDB->serverVersion);

    /* Set DATE format for consistent output */
    SimpleExec(LDB, LDB->svcPrimary, LDB->errPrimary,
        L"ALTER SESSION SET NLS_DATE_FORMAT = 'YYYY-MM-DD HH24:MI:SS'");
    SimpleExec(LDB, LDB->svcPrimary, LDB->errPrimary,
        L"ALTER SESSION SET NLS_TIMESTAMP_FORMAT = 'YYYY-MM-DD HH24:MI:SS.FF'");
    /* Without this a TIMESTAMP WITH TIME ZONE (systimestamp, current_timestamp)
       came as an empty text. It is given as the local time of the value, in the
       same form as a TIMESTAMP: the caller reads both as a date and time. */
    SimpleExec(LDB, LDB->svcPrimary, LDB->errPrimary,
        L"ALTER SESSION SET NLS_TIMESTAMP_TZ_FORMAT = 'YYYY-MM-DD HH24:MI:SS.FF'");
    if (LDB->svcWorker != LDB->svcPrimary)
    {
        SimpleExec(LDB, LDB->svcWorker, LDB->errWorker,
            L"ALTER SESSION SET NLS_TIMESTAMP_TZ_FORMAT = 'YYYY-MM-DD HH24:MI:SS.FF'");
        SimpleExec(LDB, LDB->svcWorker, LDB->errWorker,
            L"ALTER SESSION SET NLS_DATE_FORMAT = 'YYYY-MM-DD HH24:MI:SS'");
        SimpleExec(LDB, LDB->svcWorker, LDB->errWorker,
            L"ALTER SESSION SET NLS_TIMESTAMP_FORMAT = 'YYYY-MM-DD HH24:MI:SS.FF'");
    }

    *AOutDB = static_cast<HOracleDB>(LDB);
    return LumiOracle_OK;
}

int __stdcall LumiOracle_Close(HOracleDB ADB)
{
    if (!ADB) return LumiOracle_MISUSE;
    auto* LDB = static_cast<OracleDB*>(ADB);

    /* 주의: 기본(단일 연결)은 worker 핸들이 primary 와 같다 — 두 번 끊지 않는다. */
    if (LDB->svcWorker != LDB->svcPrimary)
        DisconnectOne(LDB, LDB->errWorker, LDB->srvWorker,
            LDB->svcWorker, LDB->sesWorker);
    DisconnectOne(LDB, LDB->errPrimary, LDB->srvPrimary,
        LDB->svcPrimary, LDB->sesPrimary);

    if (LDB->errCancel) OCIHandleFree(LDB->errCancel, OCI_HTYPE_ERROR);
    if (LDB->env) OCIHandleFree(LDB->env, OCI_HTYPE_ENV);
    delete LDB;
    return LumiOracle_OK;
}

const wchar_t* __stdcall LumiOracle_GetErrorMessage(HOracleDB ADB)
{
    if (!ADB) return L"";
    auto* LDB = static_cast<OracleDB*>(ADB);
    /* 락 하에서 lastError 를 고정 버퍼로 복사해 반환한다. 이렇게 하면 이후
       동시 SetError 가 lastError(std::wstring) 를 재할당해도 반환 포인터가
       무효화되지 않는다. */
    AcquireSRWLockExclusive(&LDB->stateLock);
    size_t LLen = LDB->lastError.size();
    const size_t LMax = (sizeof(LDB->lastErrorBuf) / sizeof(wchar_t)) - 1;
    if (LLen > LMax)
        LLen = LMax;
    if (LLen > 0)
        memcpy(LDB->lastErrorBuf, LDB->lastError.c_str(), LLen * sizeof(wchar_t));
    LDB->lastErrorBuf[LLen] = 0;
    ReleaseSRWLockExclusive(&LDB->stateLock);
    return LDB->lastErrorBuf;
}

int __stdcall LumiOracle_GetErrorCode(HOracleDB ADB)
{
    if (!ADB) return 0;
    return static_cast<OracleDB*>(ADB)->lastErrorCode;
}

int __stdcall LumiOracle_Ping(HOracleDB ADB)
{
    if (!ADB) return LumiOracle_MISUSE;
    auto* LDB = static_cast<OracleDB*>(ADB);
    if (LDB->broken) return LumiOracle_ERROR;
    sword LRC = OCIPing(LDB->svcPrimary, LDB->errPrimary, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS)
    {
        SetErrorFromOCI(LDB, LDB->errPrimary);
        return LumiOracle_ERROR;
    }
    return LumiOracle_OK;
}

/* 명령 하나의 답을 기다리는 최대 시간(ms). 0 = 제한 없음(기본). 서버와의 왕복 하나가 그 시간을 넘기면
   그 호출은 ORA-03156 으로 끝나고 연결은 broken 이 된다.
   주의: OCI_ATTR_CALL_TIMEOUT 은 Oracle 클라이언트 18c 부터 있다 — 그보다 옛 클라이언트에서는 이 함수가
   오류를 돌려주고(ORA-24315) 제한은 걸리지 않는다. */
int __stdcall LumiOracle_SetCommandTimeout(HOracleDB ADB, int ATimeoutMs)
{
    if (!ADB) return LumiOracle_MISUSE;
    auto* LDB = static_cast<OracleDB*>(ADB);
    ub4 LTimeout = (ATimeoutMs > 0) ? static_cast<ub4>(ATimeoutMs) : 0;

    sword LRC = OCIAttrSet(LDB->svcPrimary, OCI_HTYPE_SVCCTX, &LTimeout, 0,
        OCI_ATTR_CALL_TIMEOUT, LDB->errPrimary);
    if (LRC != OCI_SUCCESS)
    {
        SetErrorFromOCI(LDB, LDB->errPrimary);
        return LumiOracle_ERROR;
    }

    if (LDB->svcWorker != LDB->svcPrimary)
    {
        LRC = OCIAttrSet(LDB->svcWorker, OCI_HTYPE_SVCCTX, &LTimeout, 0,
            OCI_ATTR_CALL_TIMEOUT, LDB->errWorker);
        if (LRC != OCI_SUCCESS)
        {
            SetErrorFromOCI(LDB, LDB->errWorker);
            return LumiOracle_ERROR;
        }
    }

    LDB->commandTimeoutMs = static_cast<int>(LTimeout);
    return LumiOracle_OK;
}

/* 세션을 쓰는 사람의 이름(V$SESSION.CLIENT_IDENTIFIER). 빈 글이면 지운다. 서버에 따로 가지 않고 다음 호출에 실려 간다. */
int __stdcall LumiOracle_SetClientName(HOracleDB ADB, const wchar_t* AName)
{
    if (!ADB) return LumiOracle_MISUSE;
    auto* LDB = static_cast<OracleDB*>(ADB);
    std::wstring LName = CutName(WideToUtf8(AName ? AName : L""), 64);

    sword LRC = OCIAttrSet(LDB->sesPrimary, OCI_HTYPE_SESSION, (void*)LName.c_str(),
        (ub4)(LName.size() * sizeof(wchar_t)), OCI_ATTR_CLIENT_IDENTIFIER, LDB->errPrimary);
    if (LRC != OCI_SUCCESS)
    {
        SetErrorFromOCI(LDB, LDB->errPrimary);
        return LumiOracle_ERROR;
    }

    if (LDB->sesWorker != LDB->sesPrimary)
    {
        LRC = OCIAttrSet(LDB->sesWorker, OCI_HTYPE_SESSION, (void*)LName.c_str(),
            (ub4)(LName.size() * sizeof(wchar_t)), OCI_ATTR_CLIENT_IDENTIFIER, LDB->errWorker);
        if (LRC != OCI_SUCCESS)
        {
            SetErrorFromOCI(LDB, LDB->errWorker);
            return LumiOracle_ERROR;
        }
    }
    return LumiOracle_OK;
}

/* 1 = 답이 없어 버린 연결(닫는 것 말고는 쓸 수 없다). */
int __stdcall LumiOracle_IsBroken(HOracleDB ADB)
{
    if (!ADB) return 0;
    return static_cast<OracleDB*>(ADB)->broken ? 1 : 0;
}

const wchar_t* __stdcall LumiOracle_ServerVersion(HOracleDB ADB)
{
    if (!ADB) return L"";
    return static_cast<OracleDB*>(ADB)->serverVersion.c_str();
}

/* ================================================================ */
/*                     Query Execution (simple)                      */
/* ================================================================ */

static int EnsureExecuted(OracleStmt* ASt);

/* LumiOracle_Cancel was called since the statement was executed: the rows OCI has read ahead are not given out either. */
static bool IsInterrupted(OracleStmt* ASt)
{
    if (ASt->interrupts == ASt->db->interrupts)
        return false;
    SetError(ASt->db, 1013, L"ORA-01013: user requested cancel of current operation");
    return true;
}

/* Whether OCI makes a text (or the LOB) of a column of this type. A named type (object, collection, SYS.ANYDATA, XMLTYPE), a
   REF, a nested cursor and a BFILE fail with ORA-00932 when the row is fetched. */
static bool CanBeFetched(ub2 AOCIType)
{
    switch (AOCIType)
    {
    case SQLT_CHR:
    case SQLT_NUM:
    case SQLT_INT:
    case SQLT_FLT:
    case SQLT_STR:
    case SQLT_LNG:
    case SQLT_VCS:
    case SQLT_RID:
    case SQLT_DAT:
    case SQLT_BFLOAT:
    case SQLT_BDOUBLE:
    case SQLT_BIN:
    case SQLT_LBI:
    case SQLT_AFC:
    case SQLT_AVC:
    case SQLT_IBFLOAT:
    case SQLT_IBDOUBLE:
    case SQLT_RDD:
    case SQLT_CLOB:
    case SQLT_BLOB:
    case SQLT_DATE:
    case SQLT_TIME:
    case SQLT_TIME_TZ:
    case SQLT_TIMESTAMP:
    case SQLT_TIMESTAMP_TZ:
    case SQLT_TIMESTAMP_LTZ:
    case SQLT_INTERVAL_YM:
    case SQLT_INTERVAL_DS:
        return true;
    default:
        return false;
    }
}

/* A SELECT that LumiOracle_Execute has been given: an error of a row (a division by zero) comes with the row only, so the
   rows are fetched to the end and dropped. Nobody wants them, so a column that cannot be fetched is no error here: the
   rows are left alone then. (OCI does not say that a fetch works with some of the columns undefined.) */
static int ReadSelect(OracleDB* ADB, const wchar_t* ASQL)
{
    HOracleStmt LHandle = nullptr;
    int LResult = LumiOracle_Prepare(ADB, ASQL, &LHandle);
    if (LResult != LumiOracle_OK) return LResult;

    auto* LSt = static_cast<OracleStmt*>(LHandle);
    /* does nothing when the statement has run; one with a parameter fails here, as nothing is bound */
    LResult = EnsureExecuted(LSt);
    bool LFetches = true;
    for (int I = 0; I < LSt->colCount; ++I)
        LFetches = LFetches && CanBeFetched(LSt->defines[I].ociType);
    while (LFetches && LResult == LumiOracle_OK)
    {
        if (IsInterrupted(LSt))
        {
            LResult = LumiOracle_ERROR;
            break;
        }
        for (int I = 0; I < LSt->colCount; ++I)
            LSt->defines[I].longValue.used = 0;
        sword LRC = FetchRow(LSt->stmt, ADB->errWorker, LSt->ahead);
        if (LRC == OCI_NO_DATA) break;
        if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
        {
            SetErrorFromOCI(ADB, ADB->errWorker);
            LResult = LumiOracle_ERROR;
        }
    }
    LumiOracle_Finalize(LHandle);
    if (LResult != LumiOracle_OK) return LResult;

    AcquireSRWLockExclusive(&ADB->stateLock);
    ADB->lastAffectedRows = 0;
    ADB->lastErrorCode = 0;
    ADB->lastError.clear();
    ReleaseSRWLockExclusive(&ADB->stateLock);
    return LumiOracle_OK;
}

int __stdcall LumiOracle_Execute(HOracleDB ADB, const wchar_t* ASQL)
{
    if (!ADB || !ASQL) return LumiOracle_MISUSE;
    auto* LDB = static_cast<OracleDB*>(ADB);

    OCIStmt* LStmt = nullptr;
    sword LRC = OCIHandleAlloc(LDB->env, (void**)&LStmt, OCI_HTYPE_STMT, 0, nullptr);
    if (LRC != OCI_SUCCESS)
    {
        SetError(LDB, LumiOracle_NOMEM, L"OCIHandleAlloc(stmt) failed");
        return LumiOracle_NOMEM;
    }

    ub4 LSQLLen = (ub4)wcslen(ASQL);
    LRC = OCIStmtPrepare(LStmt, LDB->errWorker, (const OraText*)ASQL,
        LSQLLen * sizeof(wchar_t), OCI_NTV_SYNTAX, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LDB, LDB->errWorker);
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return LumiOracle_ERROR;
    }

    /* Determine statement type */
    ub2 LStmtType = 0;
    OCIAttrGet(LStmt, OCI_HTYPE_STMT, &LStmtType, nullptr,
        OCI_ATTR_STMT_TYPE, LDB->errWorker);

    if (LStmtType == OCI_STMT_SELECT)
    {
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return ReadSelect(LDB, ASQL);
    }

    ub4 LExecMode = LDB->autoCommit ? OCI_COMMIT_ON_SUCCESS : OCI_DEFAULT;
    LRC = OCIStmtExecute(LDB->svcWorker, LStmt, LDB->errWorker,
        1, 0, nullptr, nullptr, LExecMode);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LDB, LDB->errWorker);
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return LumiOracle_ERROR;
    }

    /* Get affected rows */
    ub4 LRowCount = 0;
    OCIAttrGet(LStmt, OCI_HTYPE_STMT, &LRowCount, nullptr,
        OCI_ATTR_ROW_COUNT, LDB->errWorker);

    AcquireSRWLockExclusive(&LDB->stateLock);
    LDB->lastAffectedRows = (int64_t)LRowCount;
    LDB->lastErrorCode = 0;
    LDB->lastError.clear();
    ReleaseSRWLockExclusive(&LDB->stateLock);

    OCIHandleFree(LStmt, OCI_HTYPE_STMT);
    return LumiOracle_OK;
}

int64_t __stdcall LumiOracle_AffectedRows(HOracleDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<OracleDB*>(ADB);
    AcquireSRWLockShared(&LDB->stateLock);
    int64_t LRows = LDB->lastAffectedRows;
    ReleaseSRWLockShared(&LDB->stateLock);
    return LRows;
}

/* ================================================================ */
/*                      Prepared Statement                           */
/* ================================================================ */

/* The TIMESTAMP descriptors of the bound parameters (LumiOracle_BindTimestamp). */
static void FreeBindDescriptors(OracleStmt* AStmt)
{
    for (auto& LBind : AStmt->binds)
    {
        if (LBind.tsVal)
        {
            OCIDescriptorFree(LBind.tsVal, OCI_DTYPE_TIMESTAMP);
            LBind.tsVal = nullptr;
        }
    }
}

static void FreeStmtBuffers(OracleStmt* AStmt)
{
    FreeBindDescriptors(AStmt);
    if (AStmt->defines)
    {
        for (int i = 0; i < AStmt->colCount; i++)
        {
            if (AStmt->defines[i].isLob && AStmt->defines[i].lobLocator)
                OCIDescriptorFree(AStmt->defines[i].lobLocator, OCI_DTYPE_LOB);
            else
                delete[] AStmt->defines[i].buffer;
        }
        delete[] AStmt->defines;
        AStmt->defines = nullptr;
    }
    delete[] AStmt->colNames;    AStmt->colNames = nullptr;
    delete[] AStmt->colDeclTypes; AStmt->colDeclTypes = nullptr;
    delete[] AStmt->rowTexts;    AStmt->rowTexts = nullptr;
}

/* The text OCI made of a number has the session's decimal character (NLS_NUMERIC_CHARACTERS): under ',.' it
   is "1234,56". The caller reads numbers with a point. A conversion without a format writes no group
   separators, so whatever is no digit, sign or letter (E, Nan, Inf) is the decimal character. */
static void NormalizeNumberText(wchar_t* AText)
{
    for (; *AText; ++AText)
    {
        wchar_t LChar = *AText;
        bool LPlain = (LChar >= L'0' && LChar <= L'9') || (LChar >= L'a' && LChar <= L'z') ||
            (LChar >= L'A' && LChar <= L'Z') || LChar == L'-' || LChar == L'+' || LChar == L' ' || LChar == L'~';
        if (!LPlain)
            *AText = L'.';
    }
}

static bool IsNumberType(ub2 AOCIType)
{
    switch (AOCIType)
    {
    case SQLT_INT:
    case SQLT_NUM:
    case SQLT_FLT:
    case SQLT_BFLOAT:
    case SQLT_BDOUBLE:
    case SQLT_IBFLOAT:
    case SQLT_IBDOUBLE:
        return true;
    default:
        return false;
    }
}

/* Map OCI data type to SCORA column type constant */
static int MapOCIType(ub2 AOCIType)
{
    switch (AOCIType)
    {
    case SQLT_INT:
    case SQLT_NUM:
        return LumiOracle_INTEGER;
    case SQLT_FLT:
    case SQLT_BFLOAT:
    case SQLT_BDOUBLE:
    case SQLT_IBFLOAT:
    case SQLT_IBDOUBLE:
        return LumiOracle_FLOAT;
    case SQLT_DAT:
    case SQLT_DATE:
        return LumiOracle_DATE;
    case SQLT_TIMESTAMP:
    case SQLT_TIMESTAMP_TZ:
    case SQLT_TIMESTAMP_LTZ:
        return LumiOracle_DATETIME;
    case SQLT_BLOB:
    case SQLT_BIN:
    case SQLT_LBI:
        return LumiOracle_BLOB;
    case SQLT_CLOB:
        return LumiOracle_CLOB;
    default:
        return LumiOracle_TEXT;
    }
}

/* Map OCI type to declaration type string */
/* The scale is signed: FLOAT comes as -127, number(5,-2) as -2 (an integer of
   up to 7 digits). Taken as unsigned they read as huge scales, and every NUMBER
   fell to the caller's text type. A NUMBER without a precision (count(*), sum,
   an expression) says nothing about its digits and stays "NUMBER". */
static std::wstring MapDeclType(ub2 AOCIType, int AScale, int APrecision)
{
    switch (AOCIType)
    {
    case SQLT_NUM:
        if (AScale == -127)
            return L"FLOAT";
        if (APrecision > 0 && AScale <= 0)
            return L"NUMBER(" + std::to_wstring(APrecision - AScale) + L")";
        if (APrecision > 0 && AScale > 0)
            return L"NUMBER(" + std::to_wstring(APrecision) + L"," + std::to_wstring(AScale) + L")";
        return L"NUMBER";
    case SQLT_INT: return L"INTEGER";
    case SQLT_FLT:
    case SQLT_BFLOAT:
    case SQLT_IBFLOAT: return L"BINARY_FLOAT";
    case SQLT_BDOUBLE:
    case SQLT_IBDOUBLE: return L"BINARY_DOUBLE";
    case SQLT_CHR: return L"VARCHAR2";
    case SQLT_AFC: return L"CHAR";
    /* Oracle's DATE carries a time of day: the caller's "DATE" is a day only. */
    case SQLT_DAT:
    case SQLT_DATE: return L"DATETIME";
    case SQLT_TIMESTAMP: return L"TIMESTAMP";
    case SQLT_TIMESTAMP_TZ: return L"TIMESTAMP WITH TIME ZONE";
    case SQLT_TIMESTAMP_LTZ: return L"TIMESTAMP WITH LOCAL TIME ZONE";
    case SQLT_BLOB: return L"BLOB";
    case SQLT_CLOB: return L"CLOB";
    case SQLT_BIN:
    case SQLT_LBI: return L"RAW";
    case SQLT_LNG: return L"LONG";
    case SQLT_RDD: return L"ROWID";
    default: return L"VARCHAR2";
    }
}

/* Describe the SELECT column list and set up defines. Called once, from
   EnsureExecuted, AFTER the deferred OCIStmtExecute(iters=0) so the row
   description is available. */
static int SetupSelectDefines(OracleStmt* ASt)
{
    auto* LDB = ASt->db;
    OCIStmt* LStmt = ASt->stmt;

    /* Get column count */
    ub4 LColCount = 0;
    OCIAttrGet(LStmt, OCI_HTYPE_STMT, &LColCount, nullptr,
        OCI_ATTR_PARAM_COUNT, LDB->errWorker);
    ASt->colCount = (int)LColCount;

    if (ASt->colCount <= 0)
        return LumiOracle_OK;

    ASt->colNames = new std::wstring[ASt->colCount];
    ASt->colDeclTypes = new std::wstring[ASt->colCount];
    ASt->colRounded.assign(ASt->colCount, 0);
    ASt->colPrecision.assign(ASt->colCount, 0);
    ASt->rowTexts = new std::wstring[ASt->colCount];
    /* NOTE: new OraColDef[n] value-initializes each element via NSDMI — never
       memset (the struct contains std::vector). */
    ASt->defines = new OraColDef[ASt->colCount];

    for (int i = 0; i < ASt->colCount; i++)
    {
        /* Get column parameter descriptor */
        OCIParam* LParam = nullptr;
        OCIParamGet(LStmt, OCI_HTYPE_STMT, LDB->errWorker,
            (void**)&LParam, (ub4)(i + 1));

        /* Column name (UTF-16) */
        wchar_t* LNamePtr = nullptr;
        ub4 LNameLen = 0;
        OCIAttrGet(LParam, OCI_DTYPE_PARAM, &LNamePtr, &LNameLen,
            OCI_ATTR_NAME, LDB->errWorker);
        /* LNameLen is in bytes for UTF-16 env */
        if (LNamePtr && LNameLen > 0)
            ASt->colNames[i].assign(LNamePtr, LNameLen / sizeof(wchar_t));

        /* Data type */
        ub2 LOCIType = 0;
        OCIAttrGet(LParam, OCI_DTYPE_PARAM, &LOCIType, nullptr,
            OCI_ATTR_DATA_TYPE, LDB->errWorker);

        /* Precision and scale */
        /* implicit describe: the precision is an sb2, the scale an sb1 */
        sb2 LPrecision = 0;
        sb1 LScale = 0;
        OCIAttrGet(LParam, OCI_DTYPE_PARAM, &LPrecision, nullptr,
            OCI_ATTR_PRECISION, LDB->errWorker);
        OCIAttrGet(LParam, OCI_DTYPE_PARAM, &LScale, nullptr,
            OCI_ATTR_SCALE, LDB->errWorker);

        /* Charset form — distinguishes NCLOB (SQLCS_NCHAR) from CLOB. */
        ub1 LCsForm = SQLCS_IMPLICIT;
        OCIAttrGet(LParam, OCI_DTYPE_PARAM, &LCsForm, nullptr,
            OCI_ATTR_CHARSET_FORM, LDB->errWorker);

        ASt->defines[i].ociType = LOCIType;
        ASt->defines[i].csForm = LCsForm;
        ASt->colDeclTypes[i] = MapDeclType(LOCIType, (int)LScale, (int)LPrecision);
        /* a scale of -127 is a FLOAT, whose precision counts bits */
        if (LOCIType == SQLT_NUM && LPrecision > 0 && LScale != -127)
            ASt->colPrecision[i] = (int)LPrecision;
        if (LOCIType == SQLT_NUM && LPrecision > 0 && LScale < 0 && LScale != -127)
            ASt->colRounded[i] = -(int)LScale;
        if (LOCIType == SQLT_CLOB && LCsForm == SQLCS_NCHAR)
            ASt->colDeclTypes[i] = L"NCLOB";

        if (LOCIType == SQLT_BLOB || LOCIType == SQLT_CLOB)
        {
            /* LOB: define via a locator. Actual bytes are read on demand
               (LumiOracle_ColumnBlob → lobCache, or LumiOracle_ReadLob). */
            ASt->defines[i].isLob = true;
            OCIDescriptorAlloc(LDB->env,
                (void**)&ASt->defines[i].lobLocator, OCI_DTYPE_LOB, 0, nullptr);

            OCIDefineByPos(LStmt, &ASt->defines[i].define,
                LDB->errWorker, (ub4)(i + 1),
                &ASt->defines[i].lobLocator, (sb4)sizeof(OCILobLocator*),
                (LOCIType == SQLT_BLOB) ? SQLT_BLOB : SQLT_CLOB,
                &ASt->defines[i].indicator, nullptr, nullptr, OCI_DEFAULT);
        }
        else if (LOCIType == SQLT_LNG || LOCIType == SQLT_LBI)
        {
            /* LONG / LONG RAW: up to 2 GB, so in pieces. A buffer of a fixed size cut them without an error. */
            ASt->defines[i].isLong = true;
            ASt->defines[i].isBinary = LOCIType == SQLT_LBI;
            sword LRC = DefineLong(LStmt, LDB->errWorker, (ub4)(i + 1), LOCIType == SQLT_LBI,
                ASt->defines[i].longValue, &ASt->defines[i].define);
            if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
            {
                SetErrorFromOCI(LDB, LDB->errWorker);
                OCIDescriptorFree(LParam, OCI_DTYPE_PARAM);
                return LumiOracle_ERROR;
            }
        }
        else if (LOCIType == SQLT_BIN)
        {
            /* RAW: fetch as raw bytes (NOT text). This is also the
               shape DBMS_LOB.SUBSTR(blob,...) returns, so LumiOracle_ColumnBlob can
               hand the bytes straight to the caller. */
            ASt->defines[i].isBinary = true;
            int LBufChars = ORA_COL_BUF_SIZE;
            ASt->defines[i].buffer = new wchar_t[LBufChars];
            ASt->defines[i].bufSize = LBufChars * (int)sizeof(wchar_t);

            OCIDefineByPos(LStmt, &ASt->defines[i].define,
                LDB->errWorker, (ub4)(i + 1),
                ASt->defines[i].buffer, (sb4)ASt->defines[i].bufSize,
                SQLT_BIN, &ASt->defines[i].indicator,
                &ASt->defines[i].retLen, &ASt->defines[i].retCode,
                OCI_DEFAULT);
        }
        else
        {
            /* Non-LOB scalar: fetch as string (UTF-16) */
            int LBufChars = ORA_COL_BUF_SIZE;
            ASt->defines[i].buffer = new wchar_t[LBufChars];
            ASt->defines[i].bufSize = LBufChars * (int)sizeof(wchar_t);

            OCIDefineByPos(LStmt, &ASt->defines[i].define,
                LDB->errWorker, (ub4)(i + 1),
                ASt->defines[i].buffer, (sb4)ASt->defines[i].bufSize,
                SQLT_STR, &ASt->defines[i].indicator,
                &ASt->defines[i].retLen, &ASt->defines[i].retCode,
                OCI_DEFAULT);
        }

        OCIDescriptorFree(LParam, OCI_DTYPE_PARAM);
    }

    return LumiOracle_OK;
}

/* Deferred execute: run the real OCIStmtExecute exactly once, AFTER all binds
   are registered. This is the fix for parameterized SQL (ORA-01008): the old
   code executed at Prepare time, before Bind*, so bind buffers were absent.
   For SELECT: iters=0 (describe) then set up defines. For DML: iters=1, capture
   affected rows, commit if autocommit. Idempotent — the cached result is reused
   on later calls. */
static int EnsureExecuted(OracleStmt* ASt)
{
    if (ASt->executed)
        return ASt->execError ? LumiOracle_ERROR : LumiOracle_OK;

    ASt->executed = true;  /* 한 번만 시도 — 실패해도 재실행하지 않는다. */

    auto* LDB = ASt->db;
    OCIStmt* LStmt = ASt->stmt;

    /* a query changes nothing, and neither does what fails: not the count of the statement before */
    AcquireSRWLockExclusive(&LDB->stateLock);
    LDB->lastAffectedRows = 0;
    ReleaseSRWLockExclusive(&LDB->stateLock);

    ASt->interrupts = LDB->interrupts;
    if (ASt->stmtType == OCI_STMT_SELECT)
        LimitRowsAhead(LStmt, LDB->errWorker);

    ub4 LIters = (ASt->stmtType == OCI_STMT_SELECT) ? 0 : 1;
    ub4 LExecMode = OCI_DEFAULT;
    if (ASt->stmtType != OCI_STMT_SELECT && LDB->autoCommit)
        LExecMode = OCI_COMMIT_ON_SUCCESS;

    sword LRC = OCIStmtExecute(LDB->svcWorker, LStmt, LDB->errWorker,
        LIters, 0, nullptr, nullptr, LExecMode);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LDB, LDB->errWorker);
        ASt->execError = true;
        return LumiOracle_ERROR;
    }

    if (ASt->stmtType != OCI_STMT_SELECT)
    {
        ub4 LRowCount = 0;
        OCIAttrGet(LStmt, OCI_HTYPE_STMT, &LRowCount, nullptr,
            OCI_ATTR_ROW_COUNT, LDB->errWorker);
        AcquireSRWLockExclusive(&LDB->stateLock);
        LDB->lastAffectedRows = (int64_t)LRowCount;
        ReleaseSRWLockExclusive(&LDB->stateLock);
        /* the numbers of the OUT parameters (1=int64 2=double) */
        for (auto& LOut : ASt->outs)
        {
            if (LOut.type != 3 && LOut.indicator != -1)
                NormalizeNumberText(LOut.textBuf.data());
        }
        return LumiOracle_OK;
    }

    int LSetup = SetupSelectDefines(ASt);
    if (LSetup != LumiOracle_OK)
        ASt->execError = true;
    return LSetup;
}

int __stdcall LumiOracle_Prepare(HOracleDB ADB, const wchar_t* ASQL, HOracleStmt* AOutStmt)
{
    if (!ADB || !ASQL || !AOutStmt) return LumiOracle_MISUSE;
    *AOutStmt = nullptr;

    auto* LDB = static_cast<OracleDB*>(ADB);

    /* Allocate statement handle */
    OCIStmt* LStmt = nullptr;
    sword LRC = OCIHandleAlloc(LDB->env, (void**)&LStmt, OCI_HTYPE_STMT, 0, nullptr);
    if (LRC != OCI_SUCCESS)
    {
        SetError(LDB, LumiOracle_NOMEM, L"OCIHandleAlloc(stmt) failed");
        return LumiOracle_NOMEM;
    }

    /* Prepare (UTF-16: length in bytes) */
    ub4 LSQLLen = (ub4)wcslen(ASQL);
    LRC = OCIStmtPrepare(LStmt, LDB->errWorker, (const OraText*)ASQL,
        LSQLLen * sizeof(wchar_t), OCI_NTV_SYNTAX, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LDB, LDB->errWorker);
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return LumiOracle_ERROR;
    }

    /* NOTE: never memset — OracleStmt contains std::wstring pointers and a
       std::vector, already value-initialized by NSDMI via `new OracleStmt()`. */
    auto* LSt = new OracleStmt();
    LSt->stmt = LStmt;
    LSt->db = LDB;

    /* Get statement type */
    OCIAttrGet(LStmt, OCI_HTYPE_STMT, &LSt->stmtType, nullptr,
        OCI_ATTR_STMT_TYPE, LDB->errWorker);

    /* Get bind parameter count */
    ub4 LBindCount = 0;
    OCIAttrGet(LStmt, OCI_HTYPE_STMT, &LBindCount, nullptr,
        OCI_ATTR_BIND_COUNT, LDB->errWorker);
    LSt->bindCount = (int)LBindCount;

    if (LSt->bindCount > 0)
    {
        /* Parameterized: defer the execute until Bind* has registered its
           buffers (first ColumnCount/Step via EnsureExecuted). Executing now —
           as the old code did — bound nothing, so parameter markers raised
           ORA-01008. Pre-size the bind vector to the exact count so later Bind*
           calls do NOT reallocate it; a reallocation would move each BindParam
           and invalidate the textVal.c_str()/blobVal.data()/&indicator pointers
           already handed to OCIBindByPos (which OCI reads only at execute). */
        LSt->binds.resize(LSt->bindCount);

        /* OUT 슬롯도 동일한 상한(bindCount = 전체 placeholder 수)으로 미리 예약.
           OUT 슬롯 수는 IN+OUT 합계인 bindCount 를 절대 넘지 않으므로, 이후
           RegisterOutBind 의 emplace_back 이 이 용량을 넘어 재할당되는 일은
           없다 — 재할당이 일어나면 각 OutParam 의 인라인 스칼라 멤버
           (indicator/retLen) 주소가 이동해, 이미 OCIBindByPos 에 넘긴 포인터가
           dangling 되어 실행 시 힙 손상을 일으킨다. */
        LSt->outs.reserve(LSt->bindCount);
    }
    else
    {
        /* No binds: execute immediately so column metadata is available right
           after Prepare AND so a failing statement is reported by LumiOracle_Prepare
           itself — the Delphi ROWID-injection fallback keys off that. */
        int LEx = EnsureExecuted(LSt);
        if (LEx != LumiOracle_OK)
        {
            /* EnsureExecuted already set the error. Nothing was allocated on the
               failure path (defines/colNames stay null), so a plain delete is
               safe. */
            OCIHandleFree(LStmt, OCI_HTYPE_STMT);
            delete LSt;
            return LumiOracle_ERROR;
        }
    }

    *AOutStmt = static_cast<HOracleStmt>(LSt);
    return LumiOracle_OK;
}

/* The whole text of a CLOB/NCLOB column of the fetched row (UTF-16). False with
   the error set when it cannot be read: a part of a text is not handed out. */
static bool ReadClobText(OraColDef& ADef, OracleDB* ADB, std::wstring& AText)
{
    AText.clear();
    if (!ADef.lobLocator)
        return true;

    /* in characters (UTF-16 code units for a varying width character set) */
    oraub8 LChars = 0;
    sword LRC = OCILobGetLength2(ADB->svcWorker, ADB->errWorker, ADef.lobLocator, &LChars);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(ADB, ADB->errWorker);
        return false;
    }
    if (LChars == 0)
        return true;
    if (LChars > 0x3FFFFFFF)
    {
        SetError(ADB, LumiOracle_ERROR, L"The CLOB is too long to read as one text");
        return false;
    }

    AText.resize((size_t)LChars);
    oraub8 LByteAmt = 0;
    oraub8 LCharAmt = LChars;
    LRC = OCILobRead2(ADB->svcWorker, ADB->errWorker, ADef.lobLocator,
        &LByteAmt, &LCharAmt, 1,
        &AText[0], (oraub8)LChars * sizeof(wchar_t),
        OCI_ONE_PIECE, nullptr, nullptr, (ub2)OCI_UTF16ID, ADef.csForm);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(ADB, ADB->errWorker);
        AText.clear();
        return false;
    }

    AText.resize((size_t)LCharAmt);
    return true;
}

int __stdcall LumiOracle_Step(HOracleStmt AStmt)
{
    if (!AStmt) return LumiOracle_MISUSE;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    LSt->rowFetched = false;

    /* Run the deferred execute (after any Bind*) on first Step. */
    int LEx = EnsureExecuted(LSt);
    if (LEx != LumiOracle_OK)
        return LEx;

    if (LSt->stmtType != OCI_STMT_SELECT || LSt->colCount == 0)
        return LumiOracle_DONE;

    if (IsInterrupted(LSt))
        return LumiOracle_ERROR;

    for (int i = 0; i < LSt->colCount; i++)
        LSt->defines[i].longValue.used = 0;

    sword LRC = FetchRow(LSt->stmt, LSt->db->errWorker, LSt->ahead);

    if (LRC == OCI_SUCCESS || LRC == OCI_SUCCESS_WITH_INFO)
    {
        /* Convert fetched data to wstring cache */
        for (int i = 0; i < LSt->colCount; i++)
        {
            /* Reset this row's LOB cache resolution — LumiOracle_ColumnBlob re-reads. */
            LSt->defines[i].lobRead = false;
            LSt->defines[i].lobBytes = -1;
            if (LSt->defines[i].isLong)
                LSt->defines[i].indicator = LSt->defines[i].longValue.indicator;

            if (LSt->defines[i].indicator == -1)
            {
                /* NULL */
                LSt->rowTexts[i].clear();
            }
            else if (LSt->defines[i].isLob)
            {
                /* BLOB: placeholder text; bytes read via LumiOracle_ColumnBlob/ReadLob.
                   CLOB/NCLOB: the text itself, all of it. A placeholder here was
                   taken for the value and written back over the real one. */
                if (LSt->defines[i].ociType == SQLT_BLOB)
                    LSt->rowTexts[i] = L"(BLOB)";
                else if (!ReadClobText(LSt->defines[i], LSt->db, LSt->rowTexts[i]))
                    return LumiOracle_ERROR;
            }
            else if (LSt->defines[i].isLong)
            {
                auto& LDef = LSt->defines[i];
                if (LDef.isBinary)
                {
                    LDef.lobCache.clear();
                    LDef.longValue.AppendTo(LDef.lobCache);
                    LDef.lobBytes = (int)LDef.lobCache.size();
                    LDef.lobRead = true;
                    LSt->rowTexts[i] = L"(RAW)";
                }
                else
                    LSt->rowTexts[i] = LDef.longValue.Text();
            }
            else if (LSt->defines[i].isBinary)
            {
                /* RAW bytes: placeholder text; bytes via LumiOracle_ColumnBlob. */
                LSt->rowTexts[i] = L"(RAW)";
            }
            else
            {
                /* String buffer (UTF-16, null-terminated by SQLT_STR) */
                if (IsNumberType(LSt->defines[i].ociType))
                    NormalizeNumberText(LSt->defines[i].buffer);
                LSt->rowTexts[i] = LSt->defines[i].buffer;
            }
        }
        LSt->rowFetched = true;
        return LumiOracle_ROW;
    }

    if (LRC == OCI_NO_DATA)
        return LumiOracle_DONE;

    SetErrorFromOCI(LSt->db, LSt->db->errWorker);
    return LumiOracle_ERROR;
}

int __stdcall LumiOracle_Finalize(HOracleStmt AStmt)
{
    if (!AStmt) return LumiOracle_MISUSE;
    auto* LSt = static_cast<OracleStmt*>(AStmt);

    if (LSt->stmt)
        OCIHandleFree(LSt->stmt, OCI_HTYPE_STMT);

    FreeStmtBuffers(LSt);
    delete LSt;
    return LumiOracle_OK;
}

int __stdcall LumiOracle_Reset(HOracleStmt AStmt)
{
    if (!AStmt) return LumiOracle_MISUSE;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    LSt->rowFetched = false;
    FreeBindDescriptors(LSt);
    /* Emptied, not cleared: OCI keeps pointers into these, and a vector that
       grows one bind at a time moves the earlier ones away from under it. */
    LSt->binds.assign((size_t)LSt->bindCount, OracleStmt::BindParam());
    LSt->outs.clear();   /* OUT 슬롯도 초기화 */
    /* OCI does not have a direct "reset" — finalize + re-prepare is standard.
       For simplicity, we just clear local state. */
    return LumiOracle_OK;
}

/* ================================================================ */
/*                         Column Info                               */
/* ================================================================ */

int __stdcall LumiOracle_ColumnCount(HOracleStmt AStmt)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    /* Consumers read ColumnCount right after Prepare (before Step). Trigger the
       deferred execute/describe here — binds, if any, were already registered. */
    EnsureExecuted(LSt);
    return LSt->colCount;
}

const wchar_t* __stdcall LumiOracle_ColumnName(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    EnsureExecuted(LSt);
    if (ACol < 0 || ACol >= LSt->colCount) return L"";
    return LSt->colNames[ACol].c_str();
}

int __stdcall LumiOracle_ColumnType(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return LumiOracle_NULL;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return LumiOracle_NULL;
    if (LSt->defines[ACol].indicator == -1) return LumiOracle_NULL;
    return MapOCIType(LSt->defines[ACol].ociType);
}

const wchar_t* __stdcall LumiOracle_ColumnDeclType(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    EnsureExecuted(LSt);
    if (ACol < 0 || ACol >= LSt->colCount) return L"";
    return LSt->colDeclTypes[ACol].c_str();
}

int __stdcall LumiOracle_ColumnRoundedDigits(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    EnsureExecuted(LSt);
    if (ACol < 0 || ACol >= LSt->colCount || ACol >= (int)LSt->colRounded.size()) return 0;
    return LSt->colRounded[ACol];
}

int __stdcall LumiOracle_ColumnPrecision(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    EnsureExecuted(LSt);
    if (ACol < 0 || ACol >= LSt->colCount || ACol >= (int)LSt->colPrecision.size()) return 0;
    return LSt->colPrecision[ACol];
}

int64_t __stdcall LumiOracle_ColumnInt64(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0;
    if (LSt->defines[ACol].indicator == -1) return 0;
    return _wtoi64(LSt->rowTexts[ACol].c_str());
}

double __stdcall LumiOracle_ColumnDouble(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return 0.0;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0.0;
    if (LSt->defines[ACol].indicator == -1) return 0.0;
    return _wtof(LSt->rowTexts[ACol].c_str());
}

const wchar_t* __stdcall LumiOracle_ColumnText(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return nullptr;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return nullptr;
    if (LSt->defines[ACol].indicator == -1) return nullptr;
    return LSt->rowTexts[ACol].c_str();
}

/* The length of a BLOB of the fetched row in bytes; -1 with the error set when the server does not say it. */
static int BlobLength(OraColDef& ADef, OracleDB* ADB)
{
    if (ADef.lobBytes >= 0)
        return ADef.lobBytes;

    oraub8 LLength = 0;
    sword LRC = OCILobGetLength2(ADB->svcWorker, ADB->errWorker, ADef.lobLocator, &LLength);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(ADB, ADB->errWorker);
        return -1;
    }
    if (LLength > 0x7FFFFFFF)
    {
        SetError(ADB, LumiOracle_ERROR, L"The BLOB is too long to read as one value");
        return -1;
    }
    ADef.lobBytes = (int)LLength;
    return ADef.lobBytes;
}

/* Reads a BLOB of the fetched row whole into lobCache, once. lobBytes is then the number of bytes there. */
static bool ReadBlob(OraColDef& ADef, OracleDB* ADB)
{
    if (ADef.lobRead)
        return true;

    int LLength = BlobLength(ADef, ADB);
    if (LLength < 0)
        return false;

    ADef.lobCache.resize((size_t)LLength);
    if (LLength > 0)
    {
        oraub8 LByteAmt = (oraub8)LLength;
        oraub8 LCharAmt = 0;
        sword LRC = OCILobRead2(ADB->svcWorker, ADB->errWorker, ADef.lobLocator,
            &LByteAmt, &LCharAmt, 1, ADef.lobCache.data(), (oraub8)LLength,
            OCI_ONE_PIECE, nullptr, nullptr, 0, SQLCS_IMPLICIT);
        if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
        {
            SetErrorFromOCI(ADB, ADB->errWorker);
            return false;
        }
        ADef.lobCache.resize((size_t)LByteAmt);
        ADef.lobBytes = (int)LByteAmt;
    }
    ADef.lobRead = true;
    return true;
}

/* The bytes of a value, LumiOracle_ColumnBytes of them. Null for NULL, for no bytes, and with the error set
   when a BLOB cannot be read. The caller asks ColumnBytes first when it may not want them all. */
const void* __stdcall LumiOracle_ColumnBlob(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return nullptr;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return nullptr;
    auto& LDef = LSt->defines[ACol];
    if (LDef.indicator == -1) return nullptr;

    if (LDef.ociType == SQLT_BLOB)
    {
        if (!LDef.lobLocator || !ReadBlob(LDef, LSt->db))
            return nullptr;
        return LDef.lobCache.empty() ? nullptr : LDef.lobCache.data();
    }
    if (LDef.ociType == SQLT_LBI)
        return LDef.lobCache.empty() ? nullptr : LDef.lobCache.data();
    if (LDef.isBinary)
        return LDef.buffer;

    /* a text (CLOB, NCLOB and LONG too) was read with the row */
    return LSt->rowTexts[ACol].empty() ? nullptr : LSt->rowTexts[ACol].data();
}

/* The number of bytes LumiOracle_ColumnBlob gives; -1 with the error set when a BLOB's length cannot be read. */
int __stdcall LumiOracle_ColumnBytes(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0;
    auto& LDef = LSt->defines[ACol];
    if (LDef.indicator == -1) return 0;

    if (LDef.ociType == SQLT_BLOB)
        return LDef.lobLocator ? BlobLength(LDef, LSt->db) : 0;
    if (LDef.ociType == SQLT_LBI)
        return LDef.lobBytes;
    if (LDef.isBinary)
        return (int)LDef.retLen;
    return (int)(LSt->rowTexts[ACol].size() * sizeof(wchar_t));
}

/* The number of bytes of a BLOB (above 2 GB too), RAW or LONG RAW; -1 with the error set. */
int64_t __stdcall LumiOracle_ColumnLength(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return -1;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return -1;
    auto& LDef = LSt->defines[ACol];
    if (LDef.indicator == -1) return 0;

    if (LDef.ociType != SQLT_BLOB)
    {
        if (LDef.isBinary || LDef.ociType == SQLT_LBI)
            return LumiOracle_ColumnBytes(AStmt, ACol);
        SetError(LSt->db, LumiOracle_ERROR, L"The column is not binary");
        return -1;
    }

    oraub8 LLength = 0;
    sword LRC = OCILobGetLength2(LSt->db->svcWorker, LSt->db->errWorker, LDef.lobLocator, &LLength);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LSt->db, LSt->db->errWorker);
        return -1;
    }
    return (int64_t)LLength;
}

/* Up to ASize bytes of a BLOB, RAW or LONG RAW from AOffset (from 0). Of a BLOB only these are read, in one call. The
   offset of a CLOB counts characters, and its text is here with the row: not for this function. */
int __stdcall LumiOracle_ReadPart(HOracleStmt AStmt, int ACol, int64_t AOffset, void* ABuf, int ASize, int* AReceived)
{
    if (!AStmt || !ABuf || ASize <= 0 || AOffset < 0 || !AReceived) return LumiOracle_MISUSE;
    *AReceived = 0;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return LumiOracle_MISUSE;
    auto& LDef = LSt->defines[ACol];
    if (LDef.indicator == -1) return LumiOracle_OK;

    if (LDef.ociType != SQLT_BLOB)
    {
        int64_t LLength = LumiOracle_ColumnLength(AStmt, ACol);
        if (LLength < 0)
            return LumiOracle_ERROR;
        int64_t LCount = LLength - AOffset;
        if (LCount > ASize)
            LCount = ASize;
        if (LCount > 0)
        {
            memcpy(ABuf, (const char*)LumiOracle_ColumnBlob(AStmt, ACol) + AOffset, (size_t)LCount);
            *AReceived = (int)LCount;
        }
        return LumiOracle_OK;
    }

    oraub8 LByteAmt = (oraub8)ASize;
    oraub8 LCharAmt = 0;
    sword LRC = OCILobRead2(LSt->db->svcWorker, LSt->db->errWorker, LDef.lobLocator,
        &LByteAmt, &LCharAmt, (oraub8)AOffset + 1, ABuf, (oraub8)ASize,
        OCI_ONE_PIECE, nullptr, nullptr, 0, SQLCS_IMPLICIT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LSt->db, LSt->db->errWorker);
        return LumiOracle_ERROR;
    }
    *AReceived = (int)LByteAmt;
    return LumiOracle_OK;
}

int __stdcall LumiOracle_ColumnIsNull(HOracleStmt AStmt, int ACol)
{
    if (!AStmt) return 1;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 1;
    return (LSt->defines[ACol].indicator == -1) ? 1 : 0;
}

/* ================================================================ */
/*                      Parameter Binding                            */
/* ================================================================ */

int __stdcall LumiOracle_BindParamCount(HOracleStmt AStmt)
{
    if (!AStmt) return 0;
    return static_cast<OracleStmt*>(AStmt)->bindCount;
}

static int DoBindByPos(OracleStmt* LSt, int AIdx, ub2 AType,
    void* AData, sb4 ASize, sb2* AIndicator)
{
    OCIBind* LBind = nullptr;
    sword LRC = OCIBindByPos(LSt->stmt, &LBind, LSt->db->errWorker,
        (ub4)AIdx, AData, ASize, AType, AIndicator,
        nullptr, nullptr, 0, nullptr, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LSt->db, LSt->db->errWorker);
        return LumiOracle_ERROR;
    }
    return LumiOracle_OK;
}

int __stdcall LumiOracle_BindInt64(HOracleStmt AStmt, int AIdx, int64_t AValue)
{
    if (!AStmt || AIdx < 1) return LumiOracle_MISUSE;
    auto* LSt = static_cast<OracleStmt*>(AStmt);

    /* Ensure binds vector is large enough */
    if ((int)LSt->binds.size() < AIdx)
        LSt->binds.resize(AIdx);

    auto& LBind = LSt->binds[AIdx - 1];
    LBind.type = 1;
    LBind.intVal = AValue;

    /* Bind as text for simplicity (OCI converts automatically) */
    wchar_t LBuf[32];
    swprintf_s(LBuf, L"%lld", AValue);
    LBind.textVal = LBuf;

    /* indicator MUST live in LBind (survives to the deferred execute), not the stack. */
    LBind.indicator = 0;
    return DoBindByPos(LSt, AIdx, SQLT_STR,
        (void*)LBind.textVal.c_str(),
        (sb4)((LBind.textVal.size() + 1) * sizeof(wchar_t)), &LBind.indicator);
}

int __stdcall LumiOracle_BindDouble(HOracleStmt AStmt, int AIdx, double AValue)
{
    if (!AStmt || AIdx < 1) return LumiOracle_MISUSE;
    auto* LSt = static_cast<OracleStmt*>(AStmt);

    if ((int)LSt->binds.size() < AIdx)
        LSt->binds.resize(AIdx);

    auto& LBind = LSt->binds[AIdx - 1];
    LBind.type = 2;
    LBind.dblVal = AValue;

    wchar_t LBuf[64];
    swprintf_s(LBuf, L"%.17g", AValue);
    LBind.textVal = LBuf;

    LBind.indicator = 0;
    return DoBindByPos(LSt, AIdx, SQLT_STR,
        (void*)LBind.textVal.c_str(),
        (sb4)((LBind.textVal.size() + 1) * sizeof(wchar_t)), &LBind.indicator);
}

/* A number in Oracle's own form (SQLT_NUM: the exponent and the base 100 digits, 1 to 21 bytes). As a text it
   went through the session's NLS_NUMERIC_CHARACTERS: under ',.' the server refused 1234.56 (ORA-01722). */
int __stdcall LumiOracle_BindNumber(HOracleStmt AStmt, int AIdx, const void* AData, int ASize)
{
    /* ASize 0 = NUMBER 타입의 NULL */
    if (!AStmt || AIdx < 1 || ASize < 0 || ASize > 21 || (!AData && ASize > 0)) return LumiOracle_MISUSE;
    auto* LSt = static_cast<OracleStmt*>(AStmt);

    if ((int)LSt->binds.size() < AIdx)
        LSt->binds.resize(AIdx);

    auto& LBind = LSt->binds[AIdx - 1];
    LBind.type = 6;
    if (ASize > 0)
        LBind.blobVal.assign((const char*)AData, (const char*)AData + ASize);
    else
        LBind.blobVal.assign(1, (char)0x80);
    LBind.indicator = ASize > 0 ? 0 : -1;
    return DoBindByPos(LSt, AIdx, SQLT_NUM, (void*)LBind.blobVal.data(), (sb4)LBind.blobVal.size(), &LBind.indicator);
}

int __stdcall LumiOracle_BindText(HOracleStmt AStmt, int AIdx, const wchar_t* AValue)
{
    if (!AStmt || AIdx < 1) return LumiOracle_MISUSE;
    auto* LSt = static_cast<OracleStmt*>(AStmt);

    if ((int)LSt->binds.size() < AIdx)
        LSt->binds.resize(AIdx);

    auto& LBind = LSt->binds[AIdx - 1];
    LBind.type = 3;
    LBind.textVal = AValue ? AValue : L"";

    LBind.indicator = (AValue == nullptr) ? -1 : 0;
    return DoBindByPos(LSt, AIdx, SQLT_STR,
        (void*)LBind.textVal.c_str(),
        (sb4)((LBind.textVal.size() + 1) * sizeof(wchar_t)), &LBind.indicator);
}

/* A date and time, bound as a TIMESTAMP. As a text it went through the session's
   formats: with milliseconds a DATE column refused it (ORA-01830), and a
   TIMESTAMP WITH TIME ZONE column had no format at all (ORA-01843). The server
   converts a TIMESTAMP to either. */
int __stdcall LumiOracle_BindTimestamp(HOracleStmt AStmt, int AIdx,
    int AYear, int AMonth, int ADay, int AHour, int AMinute, int ASecond, int AMilliSecond)
{
    if (!AStmt || AIdx < 1) return LumiOracle_MISUSE;
    auto* LSt = static_cast<OracleStmt*>(AStmt);
    auto* LDB = LSt->db;

    if ((int)LSt->binds.size() < AIdx)
        LSt->binds.resize(AIdx);

    auto& LBind = LSt->binds[AIdx - 1];
    LBind.type = 5;
    LBind.indicator = 0;

    /* Whole seconds go as a DATE (the 7 byte form): compared with a DATE column
       it leaves the column as it is, so its index is used. A TIMESTAMP bind
       would make the server convert the column instead. */
    if (AMilliSecond == 0)
    {
        LBind.blobVal.resize(7);
        auto* LDate = (unsigned char*)LBind.blobVal.data();
        LDate[0] = (unsigned char)(AYear / 100 + 100);
        LDate[1] = (unsigned char)(AYear % 100 + 100);
        LDate[2] = (unsigned char)AMonth;
        LDate[3] = (unsigned char)ADay;
        LDate[4] = (unsigned char)(AHour + 1);
        LDate[5] = (unsigned char)(AMinute + 1);
        LDate[6] = (unsigned char)(ASecond + 1);
        return DoBindByPos(LSt, AIdx, SQLT_DAT, LDate, 7, &LBind.indicator);
    }

    if (!LBind.tsVal)
    {
        if (OCIDescriptorAlloc(LDB->env, (void**)&LBind.tsVal, OCI_DTYPE_TIMESTAMP, 0, nullptr) != OCI_SUCCESS)
        {
            LBind.tsVal = nullptr;
            SetError(LDB, LumiOracle_ERROR, L"OCIDescriptorAlloc(TIMESTAMP) failed");
            return LumiOracle_ERROR;
        }
    }

    sword LRC = OCIDateTimeConstruct(LDB->env, LDB->errWorker, LBind.tsVal,
        (sb2)AYear, (ub1)AMonth, (ub1)ADay, (ub1)AHour, (ub1)AMinute, (ub1)ASecond,
        (ub4)AMilliSecond * 1000000u, nullptr, 0);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LDB, LDB->errWorker);
        return LumiOracle_ERROR;
    }

    return DoBindByPos(LSt, AIdx, SQLT_TIMESTAMP,
        (void*)&LBind.tsVal, (sb4)sizeof(OCIDateTime*), &LBind.indicator);
}

int __stdcall LumiOracle_BindBlob(HOracleStmt AStmt, int AIdx,
    const void* AData, int ASize)
{
    if (!AStmt || AIdx < 1) return LumiOracle_MISUSE;
    auto* LSt = static_cast<OracleStmt*>(AStmt);

    if ((int)LSt->binds.size() < AIdx)
        LSt->binds.resize(AIdx);

    auto& LBind = LSt->binds[AIdx - 1];
    LBind.type = 4;
    if (AData && ASize > 0)
    {
        LBind.blobVal.resize(ASize);
        memcpy(LBind.blobVal.data(), AData, ASize);
    }
    else
    {
        LBind.blobVal.clear();
    }

    LBind.indicator = (!AData || ASize <= 0) ? -1 : 0;
    return DoBindByPos(LSt, AIdx, SQLT_BIN,
        (void*)LBind.blobVal.data(), (sb4)(ASize > 0 ? ASize : 0), &LBind.indicator);
}

int __stdcall LumiOracle_BindNull(HOracleStmt AStmt, int AIdx)
{
    if (!AStmt || AIdx < 1) return LumiOracle_MISUSE;
    auto* LSt = static_cast<OracleStmt*>(AStmt);

    if ((int)LSt->binds.size() < AIdx)
        LSt->binds.resize(AIdx);

    auto& LBind = LSt->binds[AIdx - 1];
    LBind.type = 0;
    LBind.textVal = L"";

    LBind.indicator = -1;
    return DoBindByPos(LSt, AIdx, SQLT_STR,
        (void*)LBind.textVal.c_str(), sizeof(wchar_t), &LBind.indicator);
}

/* ================================================================ */
/*         OUT Parameter Binding (RETURNING / PL-SQL OUT)            */
/* ================================================================ */

/* OUT 슬롯을 등록하고 지속 버퍼를 OCIBindByPos 로 바인드한다.
   AType: 1=int64 2=double 3=text. AWChars: 버퍼 wchar 수(int/double 은 64 고정). */
static int RegisterOutBind(OracleStmt* AStmt, int AIdx, int AType, int AWChars)
{
    if (!AStmt || !AStmt->stmt || AIdx < 1)
        return LumiOracle_MISUSE;

    AStmt->outs.emplace_back();
    auto& LOut = AStmt->outs.back();
    LOut.pos = AIdx;
    LOut.type = AType;
    /* NULL until the server writes a value: a returning ... into that touched no row leaves it so */
    LOut.indicator = -1;
    LOut.textBuf.assign((size_t)AWChars, L'\0');

    OCIBind* LBind = nullptr;
    sword LRC = OCIBindByPos(AStmt->stmt, &LBind, AStmt->db->errWorker, (ub4)AIdx,
        LOut.textBuf.data(), (sb4)(AWChars * (int)sizeof(wchar_t)),
        SQLT_STR, &LOut.indicator, &LOut.retLen, nullptr, 0, nullptr, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(AStmt->db, AStmt->db->errWorker);
        return LumiOracle_ERROR;
    }
    return LumiOracle_OK;
}

int __stdcall LumiOracle_BindOutInt64(HOracleStmt AStmt, int AIdx)
{
    if (!AStmt) return LumiOracle_MISUSE;
    return RegisterOutBind(static_cast<OracleStmt*>(AStmt), AIdx, 1, 64);
}

int __stdcall LumiOracle_BindOutDouble(HOracleStmt AStmt, int AIdx)
{
    if (!AStmt) return LumiOracle_MISUSE;
    return RegisterOutBind(static_cast<OracleStmt*>(AStmt), AIdx, 2, 64);
}

int __stdcall LumiOracle_BindOutText(HOracleStmt AStmt, int AIdx, int ABufChars)
{
    if (!AStmt || ABufChars < 1) return LumiOracle_MISUSE;
    return RegisterOutBind(static_cast<OracleStmt*>(AStmt), AIdx, 3, ABufChars);
}

/* AIdx(1-based)에 해당하는 OUT 슬롯을 찾는다. */
static OracleStmt::OutParam* FindOut(OracleStmt* AStmt, int AIdx)
{
    if (!AStmt)
        return nullptr;
    for (auto& LOut : AStmt->outs)
    {
        if (LOut.pos == AIdx)
            return &LOut;
    }
    return nullptr;
}

int __stdcall LumiOracle_GetOutIsNull(HOracleStmt AStmt, int AIdx)
{
    if (!AStmt) return 1;
    auto* LOut = FindOut(static_cast<OracleStmt*>(AStmt), AIdx);
    if (!LOut)
        return 1;
    return (LOut->indicator == -1) ? 1 : 0;
}

int64_t __stdcall LumiOracle_GetOutInt64(HOracleStmt AStmt, int AIdx)
{
    if (!AStmt) return 0;
    auto* LOut = FindOut(static_cast<OracleStmt*>(AStmt), AIdx);
    if (!LOut || LOut->indicator == -1)
        return 0;
    return _wtoi64(LOut->textBuf.data());
}

double __stdcall LumiOracle_GetOutDouble(HOracleStmt AStmt, int AIdx)
{
    if (!AStmt) return 0.0;
    auto* LOut = FindOut(static_cast<OracleStmt*>(AStmt), AIdx);
    if (!LOut || LOut->indicator == -1)
        return 0.0;
    return _wtof(LOut->textBuf.data());
}

const wchar_t* __stdcall LumiOracle_GetOutText(HOracleStmt AStmt, int AIdx)
{
    if (!AStmt) return L"";
    auto* LOut = FindOut(static_cast<OracleStmt*>(AStmt), AIdx);
    if (!LOut || LOut->indicator == -1)
        return L"";
    return LOut->textBuf.data();
}

/* ================================================================ */
/*                         Transaction                               */
/* ================================================================ */

int __stdcall LumiOracle_Begin(HOracleDB ADB)
{
    if (!ADB) return LumiOracle_MISUSE;
    auto* LDB = static_cast<OracleDB*>(ADB);
    /* Oracle transactions are implicit; turning off autocommit is enough */
    LDB->autoCommit = false;
    return LumiOracle_OK;
}

int __stdcall LumiOracle_Commit(HOracleDB ADB)
{
    if (!ADB) return LumiOracle_MISUSE;
    auto* LDB = static_cast<OracleDB*>(ADB);
    /* 답이 없어 버린 연결 — 서버에 가지 않는다(마지막 오류는 그대로 둔다). */
    if (LDB->broken) return LumiOracle_ERROR;
    sword LRC = OCITransCommit(LDB->svcWorker, LDB->errWorker, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LDB, LDB->errWorker);
        return LumiOracle_ERROR;
    }
    LDB->autoCommit = true;
    return LumiOracle_OK;
}

int __stdcall LumiOracle_Rollback(HOracleDB ADB)
{
    if (!ADB) return LumiOracle_MISUSE;
    auto* LDB = static_cast<OracleDB*>(ADB);
    /* 답이 없어 버린 연결 — 서버에 가지 않는다(마지막 오류는 그대로 둔다). */
    if (LDB->broken) return LumiOracle_ERROR;
    sword LRC = OCITransRollback(LDB->svcWorker, LDB->errWorker, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LDB, LDB->errWorker);
        return LumiOracle_ERROR;
    }
    LDB->autoCommit = true;
    return LumiOracle_OK;
}

int __stdcall LumiOracle_IsAutoCommit(HOracleDB ADB)
{
    if (!ADB) return 1;
    return static_cast<OracleDB*>(ADB)->autoCommit ? 1 : 0;
}

/* ================================================================ */
/*                          Interrupt                                */
/* ================================================================ */

int __stdcall LumiOracle_Cancel(HOracleDB ADB)
{
    if (!ADB) return LumiOracle_MISUSE;
    auto* LDB = static_cast<OracleDB*>(ADB);

    /* Use the dedicated errCancel handle: OCIBreak/OCIReset run on the UI thread
       and must NOT share errWorker, which the worker thread is using concurrently
       for the in-flight statement. Fall back to errWorker only if errCancel could
       not be allocated. */
    OCIError* LErr = LDB->errCancel ? LDB->errCancel : LDB->errWorker;

    if (LDB->broken) return LumiOracle_ERROR;

    InterlockedIncrement(&LDB->interrupts);

    /* OCIBreak is thread-safe: can be called from UI thread to cancel worker */
    sword LRC = OCIBreak(LDB->svcWorker, LErr);
    if (LRC != OCI_SUCCESS)
    {
        SetErrorFromOCI(LDB, LErr);
        return LumiOracle_ERROR;
    }

    /* Reset the interrupted connection to clear the broken protocol state. */
    OCIReset(LDB->svcWorker, LErr);
    return LumiOracle_OK;
}

/* ================================================================ */
/*              LOB / PL-SQL / DBMS_OUTPUT (delegate)                */
/* ================================================================ */

int __stdcall LumiOracle_ReadLob(HOracleStmt AStmt, int ACol,
    void* ABuf, int ABufSize, int* AOutLen)
{
    return LobRead(static_cast<OracleStmt*>(AStmt), ACol, ABuf, ABufSize, AOutLen);
}

int __stdcall LumiOracle_ExecuteBlock(HOracleDB ADB, const wchar_t* ASQL)
{
    return ExecBlock(static_cast<OracleDB*>(ADB), ASQL);
}

int __stdcall LumiOracle_ReadDbmsOutput(HOracleDB ADB, wchar_t* ABuf, int ABufLen)
{
    return ReadDbmsOutput(static_cast<OracleDB*>(ADB), ABuf, ABufLen);
}

/* ================================================================ */
/*                  Metadata (JSON) — delegate                       */
/* ================================================================ */

int __stdcall LumiOracle_GetTables(HOracleDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetTables(static_cast<OracleDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetViews(HOracleDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetViews(static_cast<OracleDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetColumns(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetColumns(static_cast<OracleDB*>(ADB), ATable), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetIndexes(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetIndexes(static_cast<OracleDB*>(ADB), ATable), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetForeignKeys(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetForeignKeys(static_cast<OracleDB*>(ADB), ATable), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetTriggers(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetTriggers(static_cast<OracleDB*>(ADB), ATable), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetSequences(HOracleDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetSequences(static_cast<OracleDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetProcedures(HOracleDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetProcedures(static_cast<OracleDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetFunctions(HOracleDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetFunctions(static_cast<OracleDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetPackages(HOracleDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetPackages(static_cast<OracleDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetMaterializedViews(HOracleDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetMaterializedViews(static_cast<OracleDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetDBLinks(HOracleDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetDBLinks(static_cast<OracleDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetDBInfo(HOracleDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetDBInfo(static_cast<OracleDB*>(ADB)), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetTableSQL(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetTableSQL(static_cast<OracleDB*>(ADB), ATable), ABuf, ABufLen);
}

int __stdcall LumiOracle_GetTableInfo(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    return CopyToBuffer(MetaGetTableInfo(static_cast<OracleDB*>(ADB), ATable), ABuf, ABufLen);
}
