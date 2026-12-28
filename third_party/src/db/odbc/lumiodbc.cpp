/**
 * lumiodbc.cpp - Core implementation: lifecycle, query, bind, transaction
 */
#include "lumiodbc.h"
#include "lumiodbc_internal.h"
#include <cmath>
#include <cstring>
#include <mutex>
#include <memory>
#include <functional>

static const int COL_BUF_SIZE = 65536;

/* Cancel ↔ Finalize 직렬화용 전역 락. OdbcDB::activeStmt 를 한 스레드가 SQLCancel
   로 읽는 사이 다른 스레드가 Finalize 로 stmt 를 free/clear 하면 UAF 가 되므로
   activeStmt 설정/클리어/사용을 이 락으로 감싼다. (헤더 구조체 변경 없이 전역으로
   직렬화 — Cancel/Finalize 는 드물어 경합 무시 가능) */
static std::mutex g_activeStmtMutex;

/* ---- Helper: check SQL return code ---- */
static bool SqlOk(SQLRETURN ARC)
{
    return (ARC == SQL_SUCCESS || ARC == SQL_SUCCESS_WITH_INFO);
}

/* exec(SQLExecute/SQLExecDirect) 성공 판정 — SQL_NO_DATA(=100) 는 검색 UPDATE/DELETE
   가 0 행에 영향을 준 정상 결과이므로 성공으로 취급(affected=0). SqlOk 는 fetch 등
   다른 경로에서 SQL_NO_DATA 를 종료로 다루므로 exec 전용 헬퍼를 따로 둔다. */
static bool SqlExecOk(SQLRETURN ARC)
{
    return SqlOk(ARC) || ARC == SQL_NO_DATA;
}

/* ---- Lifecycle ---- */

int __stdcall LumiOdbc_Open(const wchar_t* AURI, HOdbcDB* AOutDB)
{
    if (!AOutDB) return LumiOdbc_MISUSE;
    *AOutDB = nullptr;

    if (!AURI || !*AURI) return LumiOdbc_MISUSE;

    /* Parse URI: odbc://user:password@host:port/database?driver=ODBC+Driver+18+for+SQL+Server */
    URIParams LP;
    LP.port = 0;
    if (!ParseURI(AURI, LP))
        return LumiOdbc_MISUSE;

    if (LP.port <= 0) LP.port = 1433;

    auto* LDB = new OdbcDB();
    LDB->host = Utf8ToWide(LP.host.c_str());
    LDB->port = LP.port;
    LDB->user = Utf8ToWide(LP.user.c_str());
    LDB->database = Utf8ToWide(LP.database.c_str());
    LDB->lastErrorCode = 0;
    LDB->lastAffectedRows = 0;
    LDB->hEnv = SQL_NULL_HENV;
    LDB->hDbc = SQL_NULL_HDBC;
    LDB->activeStmt = SQL_NULL_HSTMT;

    SQLRETURN LRC;

    /* Allocate environment */
    LRC = SQLAllocHandle(SQL_HANDLE_ENV, SQL_NULL_HANDLE, &LDB->hEnv);
    if (!SqlOk(LRC))
    {
        SetError(LDB, LumiOdbc_ERROR, L"SQLAllocHandle(ENV) failed");
        *AOutDB = static_cast<HOdbcDB>(LDB);  /* 에러 시에도 반환 — 호출자가 Close로 해제 */
        return LumiOdbc_ERROR;
    }

    /* ODBC 3.0 */
    SQLSetEnvAttr(LDB->hEnv, SQL_ATTR_ODBC_VERSION, (SQLPOINTER)SQL_OV_ODBC3, 0);

    /* Allocate connection */
    LRC = SQLAllocHandle(SQL_HANDLE_DBC, LDB->hEnv, &LDB->hDbc);
    if (!SqlOk(LRC))
    {
        SetOdbcError(LDB, SQL_HANDLE_ENV, LDB->hEnv);
        *AOutDB = static_cast<HOdbcDB>(LDB);
        return LumiOdbc_ERROR;
    }

    /* Set connection timeout */
    SQLSetConnectAttr(LDB->hDbc, SQL_ATTR_CONNECTION_TIMEOUT, (SQLPOINTER)10, 0);
    SQLSetConnectAttr(LDB->hDbc, SQL_ATTR_LOGIN_TIMEOUT, (SQLPOINTER)10, 0);

    /* Build ODBC connection string */
    SqlServerDriver LDriver = SQLSERVER_NONE;
    auto LConnStr = BuildOdbcConnStr(LP, LDriver);

    /* Connect */
    LRC = SQLDriverConnectW(LDB->hDbc, NULL,
        (SQLWCHAR*)LConnStr.c_str(), SQL_NTS,
        NULL, 0, NULL, SQL_DRIVER_NOPROMPT);
    if (!SqlOk(LRC))
    {
        SetOdbcError(LDB, SQL_HANDLE_DBC, LDB->hDbc);
        std::wstring LAdvice = EncryptionAdvice(LP, LDriver, LDB->lastErrorCode, LDB->lastError);
        if (!LAdvice.empty())
        {
            /* the driver ends some of its messages with a line break */
            while (!LDB->lastError.empty() && iswspace(LDB->lastError.back()))
                LDB->lastError.pop_back();
            LDB->lastError += LAdvice;
        }
        *AOutDB = static_cast<HOdbcDB>(LDB);
        return LumiOdbc_ERROR;
    }

    /* AutoCommit ON by default */
    SQLSetConnectAttr(LDB->hDbc, SQL_ATTR_AUTOCOMMIT,
        (SQLPOINTER)SQL_AUTOCOMMIT_ON, 0);

    /* Cache server version */
    SQLWCHAR LVerBuf[256];
    SQLSMALLINT LVerLen = 0;
    if (SqlOk(SQLGetInfoW(LDB->hDbc, SQL_DBMS_VER, LVerBuf, sizeof(LVerBuf), &LVerLen)))
        LDB->serverVersion = std::wstring(LVerBuf, LVerLen / sizeof(SQLWCHAR));

    SQLWCHAR LDbmsBuf[256];
    SQLSMALLINT LDbmsLen = 0;
    if (SqlOk(SQLGetInfoW(LDB->hDbc, SQL_DBMS_NAME, LDbmsBuf, sizeof(LDbmsBuf), &LDbmsLen)))
        LDB->dbmsName = std::wstring(LDbmsBuf, LDbmsLen / sizeof(SQLWCHAR));
    LDB->isSqlServer = LDB->dbmsName == L"Microsoft SQL Server";

    /* Cache driver name */
    SQLWCHAR LDrvBuf[256];
    SQLSMALLINT LDrvLen = 0;
    if (SqlOk(SQLGetInfoW(LDB->hDbc, SQL_DRIVER_NAME, LDrvBuf, sizeof(LDrvBuf), &LDrvLen)))
        LDB->driverName = std::wstring(LDrvBuf, LDrvLen / sizeof(SQLWCHAR));

    *AOutDB = static_cast<HOdbcDB>(LDB);
    return LumiOdbc_OK;
}

int __stdcall LumiOdbc_Close(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);

    /* 버려진 호출이 아직 이 연결을 쓰고 있다 — 해제하지 않는다(그 호출이 돌아오면 일꾼이 연결을 끊는다). */
    if (LDB->abandoned) return LumiOdbc_OK;

    if (LDB->commandTimeoutMs > 0 || LDB->broken)
    {
        /* 끊는 것도 서버를 기다릴 수 있다 — 제한 시간 안에서(망가진 연결은 길어야 5초) 하고, 넘기면 버린다. */
        bool LWasBroken = LDB->broken;
        LDB->broken = false;
        int64_t LIgnored = 0;
        if (!RunGuarded(LDB, [LDB]() -> int64_t { DisconnectHandles(LDB); return 0; }, LIgnored, LWasBroken ? 5000 : 0))
            return LumiOdbc_OK;
    }
    else
    {
        DisconnectHandles(LDB);
    }

    FreeCallGuard(LDB);
    delete LDB;
    return LumiOdbc_OK;
}

const wchar_t* __stdcall LumiOdbc_GetErrorMessage(HOdbcDB ADB)
{
    if (!ADB) return L"";
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (LDB->abandoned) return LDB->brokenError.c_str();
    return LDB->lastError.c_str();
}

int __stdcall LumiOdbc_GetErrorCode(HOdbcDB ADB)
{
    if (!ADB) return 0;
    if (static_cast<OdbcDB*>(ADB)->abandoned) return -1;
    return static_cast<OdbcDB*>(ADB)->lastErrorCode;
}

/* 마지막 에러의 SQLSTATE (5자 ASCII, 예: "23000"). 진단 레코드가 없으면 빈 문자열. */
const wchar_t* __stdcall LumiOdbc_GetSqlState(HOdbcDB ADB)
{
    if (!ADB) return L"";
    if (static_cast<OdbcDB*>(ADB)->abandoned) return L"HYT00";
    return static_cast<OdbcDB*>(ADB)->lastSqlState.c_str();
}

static int PingImpl(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);

    /* Execute a lightweight query to check connectivity */
    SQLHSTMT LStmt;
    SQLRETURN LRC = AllocStmt(LDB, &LStmt);
    if (!SqlOk(LRC))
    {
        SetOdbcError(LDB, SQL_HANDLE_DBC, LDB->hDbc);
        return LumiOdbc_ERROR;
    }

    LRC = Settle(LDB, LStmt, SQLExecDirectW(LStmt, (SQLWCHAR*)L"SELECT 1", SQL_NTS));
    if (!SqlOk(LRC))
    {
        /* 진단 레코드는 STMT 에 붙으므로 free 전에 조회해야 실제 오류가 보존된다. */
        SetOdbcError(LDB, SQL_HANDLE_STMT, LStmt);
        SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
        return LumiOdbc_ERROR;
    }

    SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
    return LumiOdbc_OK;
}

const wchar_t* __stdcall LumiOdbc_ServerVersion(HOdbcDB ADB)
{
    if (!ADB) return L"";
    return static_cast<OdbcDB*>(ADB)->serverVersion.c_str();
}

/* ---- Query Execution (simple, no result set) ---- */

/* Before each row that is read: whether to go on. The driver is not asked to cancel, which it does badly while rows come:
   the old one leaves the cancel to the next statement. The rows are left with the statement, when it is closed. */
static bool ReadingStops(OdbcDB* ADB, ULONGLONG AStartedAt)
{
    if (ADB->stopAsked.exchange(false))
    {
        SetError(ADB, LumiOdbc_ERROR, L"The statement was cancelled while its rows were read");
        ADB->lastSqlState = L"HY008";
        return true;
    }
    if (AStartedAt != 0 && ADB->commandTimeoutMs > 0 &&
        GetTickCount64() - AStartedAt > static_cast<ULONGLONG>(ADB->commandTimeoutMs))
    {
        SetError(ADB, LumiOdbc_ERROR, L"Query timeout expired while the rows were read");
        ADB->lastSqlState = L"HYT00";
        return true;
    }
    return false;
}

/* Reads what is left of a statement's results. A batch or a procedure answers statement by statement, and an error of a
   later one is seen only here; without this it would be lost, and the rest of the batch cancelled with the handle.
   The rows are fetched, though nobody asks for their values: an error in the middle of them (a division by zero, a
   conversion) is told by SQLFetch only, and SQLMoreResults passes it over in silence. The rows travel either way.
   ARowsLeft: the result that is open now has rows that have not been fetched.
   AStartedAt: since when the command timeout counts. The driver's own ends with the first answer; the rows may take
   much longer than that.
   SQL Server only: a driver of another DBMS may not know SQLMoreResults. */
static int ReadToEnd(OdbcDB* ADB, SQLHSTMT AStmt, bool ARowsLeft, ULONGLONG AStartedAt)
{
    if (!ADB->isSqlServer) return LumiOdbc_OK;
    ADB->activePhase = PHASE_READS;
    for (;;)
    {
        SQLRETURN LRC = SQL_NO_DATA;
        if (ARowsLeft)
            do
            {
                if (ReadingStops(ADB, AStartedAt)) return LumiOdbc_ERROR;
                LRC = Settle(ADB, AStmt, SQLFetch(AStmt));
            }
            while (SqlOk(LRC));
        if (LRC == SQL_NO_DATA)
        {
            LRC = Settle(ADB, AStmt, SQLMoreResults(AStmt));
            if (LRC == SQL_NO_DATA)
            {
                ADB->activePhase = PHASE_IDLE;
                return LumiOdbc_OK;
            }
        }
        if (!SqlOk(LRC))
        {
            SetOdbcError(ADB, SQL_HANDLE_STMT, AStmt);
            CollectInfoMessages(ADB, SQL_HANDLE_STMT, AStmt);
            return LumiOdbc_ERROR;
        }
        CollectInfoMessages(ADB, SQL_HANDLE_STMT, AStmt);
        SQLSMALLINT LColumns = 0;
        SQLNumResultCols(AStmt, &LColumns);
        ARowsLeft = LColumns > 0;
    }
}

static const wchar_t* const RESTORE_ISOLATION = L"SET TRANSACTION ISOLATION LEVEL READ COMMITTED";

/* AWord in capitals, wherever it stands in the text. */
static bool MentionsWord(const std::wstring& AText, const wchar_t* AWord)
{
    size_t LLength = wcslen(AWord);
    for (size_t I = 0; I + LLength <= AText.size(); ++I)
        if ((AText[I] & ~0x20) == AWord[0] && _wcsnicmp(AText.c_str() + I, AWord, LLength) == 0)
            return true;
    return false;
}

/* What a text of the program may leave behind in the session. A SET inside a procedure or a dynamic statement ends with
   it, so the isolation level changes only by a text that says so. A word in a literal or a comment counts too: that costs
   a request when the connection goes through a pool, no more. */
static void NoteSessionText(OdbcDB* ADB, const wchar_t* ASQL)
{
    if (!ADB->isSqlServer) return;
    std::wstring LText(ASQL);
    if (!ADB->textTransaction)
        ADB->textTransaction = (MentionsWord(LText, L"BEGIN") && MentionsWord(LText, L"TRAN")) ||
            MentionsWord(LText, L"IMPLICIT_TRANSACTIONS") || MentionsWord(LText, L"ANSI_DEFAULTS");
    if (LText == RESTORE_ISOLATION)
        ADB->isolationChanged = false;
    else if (!ADB->isolationChanged)
        ADB->isolationChanged = MentionsWord(LText, L"ISOLATION");
}

/* The count of a statement that has run. For a statement without a count (TRUNCATE, SET, a comment, a hidden count) SQL
   Server's drivers tell 0 when it was prepared and -1 when it was sent as a text: it is 0 for both. */
static void NoteRowCount(OdbcDB* ADB, SQLHSTMT AStmt, bool AHasColumns)
{
    SQLLEN LRows = 0;
    SQLRowCount(AStmt, &LRows);
    if (LRows < 0 && ADB->isSqlServer && !AHasColumns) LRows = 0;
    ADB->lastAffectedRows = LRows;
}

/* Tells Cancel which statement runs; gives back the one before. */
static SQLHSTMT SetActiveStmt(OdbcDB* ADB, SQLHSTMT AStmt)
{
    std::lock_guard<std::mutex> LLock(g_activeStmtMutex);
    SQLHSTMT LBefore = ADB->activeStmt;
    ADB->activeStmt = AStmt;
    ADB->activePhase = PHASE_IDLE;
    ADB->stopAsked = false;
    return LBefore;
}

/* ACancellable: false for the statements of a transaction itself. A COMMIT that is cancelled would leave open whether it
   has saved. */
static int ExecuteImpl(HOdbcDB ADB, const wchar_t* ASQL, bool ACancellable = true)
{
    if (!ADB || !ASQL) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);

    SQLHSTMT LStmt;
    SQLRETURN LRC = AllocStmt(LDB, &LStmt);
    if (!SqlOk(LRC))
    {
        SetOdbcError(LDB, SQL_HANDLE_DBC, LDB->hDbc);
        return LumiOdbc_ERROR;
    }

    SQLHSTMT LBefore = ACancellable ? SetActiveStmt(LDB, LStmt) : SQL_NULL_HSTMT;
    ULONGLONG LStartedAt = GetTickCount64();
    LDB->activePhase = PHASE_RUNS;
    LRC = Settle(LDB, LStmt, SQLExecDirectW(LStmt, (SQLWCHAR*)ASQL, SQL_NTS));
    if (!SqlExecOk(LRC))   /* SQL_NO_DATA(0행 UPDATE/DELETE)는 성공으로 취급 */
    {
        SetOdbcError(LDB, SQL_HANDLE_STMT, LStmt);
        CollectInfoMessages(LDB, SQL_HANDLE_STMT, LStmt);
        if (ACancellable) SetActiveStmt(LDB, LBefore);
        SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
        return LumiOdbc_ERROR;
    }

    /* SQL_SUCCESS_WITH_INFO 또는 PRINT 가 있는 경우 정보 메시지 채집. */
    CollectInfoMessages(LDB, SQL_HANDLE_STMT, LStmt);

    /* Get affected rows */
    SQLSMALLINT LColumns = 0;
    SQLNumResultCols(LStmt, &LColumns);
    NoteRowCount(LDB, LStmt, LColumns > 0);

    int LRest = ReadToEnd(LDB, LStmt, LColumns > 0, LStartedAt);
    if (ACancellable) SetActiveStmt(LDB, LBefore);
    SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
    if (LRest != LumiOdbc_OK) return LRest;

    LDB->lastErrorCode = 0;
    LDB->lastError.clear();
    return LumiOdbc_OK;
}

int64_t __stdcall LumiOdbc_AffectedRows(HOdbcDB ADB)
{
    if (!ADB) return 0;
    return static_cast<OdbcDB*>(ADB)->lastAffectedRows;
}

static int64_t LastInsertIdImpl(HOdbcDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<OdbcDB*>(ADB);

    /* MSSQL: SELECT @@IDENTITY (세션 마지막 identity) */
    SQLHSTMT LStmt;
    if (!SqlOk(AllocStmt(LDB, &LStmt)))
        return 0;

    int64_t LResult = 0;
    /* SCOPE_IDENTITY() 는 "현재 스코프"의 identity 를 돌려주는데, 이 SELECT 는 직전
       INSERT 와 다른 스코프(별도 배치)라 항상 NULL 이 된다. 세션 전체의 마지막
       identity 를 주는 @@IDENTITY 를 사용한다. */
    if (SqlOk(Settle(LDB, LStmt, SQLExecDirectW(LStmt, (SQLWCHAR*)L"SELECT @@IDENTITY", SQL_NTS))))
    {
        if (SQL_SUCCEEDED(SQLFetch(LStmt)))
        {
            SQLWCHAR LBuf[64];
            SQLLEN LInd = 0;
            if (SqlOk(SQLGetData(LStmt, 1, SQL_C_WCHAR, LBuf, sizeof(LBuf), &LInd)))
            {
                if (LInd != SQL_NULL_DATA)
                    LResult = _wtoi64(LBuf);
            }
        }
    }

    SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
    return LResult;
}

/* ---- Prepared Statement ---- */

static void FreeStmtBuffers(OdbcStmt* AStmt)
{
    delete[] AStmt->colNames;    AStmt->colNames = nullptr;
    delete[] AStmt->colDeclTypes;AStmt->colDeclTypes = nullptr;
    delete[] AStmt->colSqlTypes; AStmt->colSqlTypes = nullptr;
    delete[] AStmt->rowTexts;    AStmt->rowTexts = nullptr;
    delete[] AStmt->rowBins;     AStmt->rowBins = nullptr;
    delete[] AStmt->indicators;  AStmt->indicators = nullptr;
}

static std::wstring MapSqlTypeName(SQLSMALLINT AType)
{
    switch (AType)
    {
    case SQL_CHAR:          return L"CHAR";
    case SQL_VARCHAR:       return L"VARCHAR";
    case SQL_LONGVARCHAR:   return L"TEXT";
    case SQL_WCHAR:         return L"NCHAR";
    case SQL_WVARCHAR:      return L"NVARCHAR";
    case SQL_WLONGVARCHAR:  return L"NTEXT";
    case SQL_TINYINT:       return L"TINYINT";
    case SQL_SMALLINT:      return L"SMALLINT";
    case SQL_INTEGER:       return L"INT";
    case SQL_BIGINT:        return L"BIGINT";
    case SQL_REAL:          return L"REAL";
    case SQL_FLOAT:         return L"FLOAT";
    case SQL_DOUBLE:        return L"FLOAT";
    case SQL_DECIMAL:       return L"DECIMAL";
    case SQL_NUMERIC:       return L"NUMERIC";
    case SQL_BIT:           return L"BIT";
    case SQL_BINARY:        return L"BINARY";
    case SQL_VARBINARY:     return L"VARBINARY";
    case SQL_LONGVARBINARY: return L"IMAGE";
    case SQL_TYPE_DATE:     return L"DATE";
    case SQL_TYPE_TIME:     return L"TIME";
    case SQL_TYPE_TIMESTAMP:return L"DATETIME";
    case SQL_GUID:          return L"UNIQUEIDENTIFIER";
    default:                return L"TEXT";
    }
}

static int MapSqlTypeToCategory(SQLSMALLINT AType)
{
    switch (AType)
    {
    case SQL_TINYINT:
    case SQL_SMALLINT:
    case SQL_INTEGER:
    case SQL_BIGINT:
    case SQL_BIT:
        return LumiOdbc_INTEGER;
    case SQL_REAL:
    case SQL_FLOAT:
    case SQL_DOUBLE:
    case SQL_DECIMAL:
    case SQL_NUMERIC:
        return LumiOdbc_FLOAT;
    case SQL_BINARY:
    case SQL_VARBINARY:
    case SQL_LONGVARBINARY:
        return LumiOdbc_BLOB;
    case SQL_TYPE_DATE:
        return LumiOdbc_DATE;
    case SQL_TYPE_TIME:
    case SQL_TYPE_TIMESTAMP:
        return LumiOdbc_DATETIME;
    default:
        return LumiOdbc_TEXT;
    }
}

/* SQLExecute 후 결과 컬럼 메타데이터를 구성한다(SELECT 면 colCount>0, 아니면 0).
   execute 직후 호출해야 SQLNumResultCols/SQLDescribeCol 이 유효하다. */
/* 결과 열의 이름과 타입. 실행 전(준비만 된 문)에도 부른다 — 파라미터가 있는 SELECT 는 실행이 첫 Step 으로
   미뤄지는데, 부르는 쪽은 Prepare 바로 뒤에 열 수를 묻는다(없으면 필드 0개인 결과가 된다). 실행 뒤 다시 부르면
   앞의 것을 버리고 새로 채운다. */
static void DescribeOdbcColumns(OdbcStmt* LSt)
{
    FreeStmtBuffers(LSt);
    LSt->colCount = 0;
    LSt->colsCached = false;

    SQLSMALLINT LNumCols = 0;
    if (!SqlOk(SQLNumResultCols(LSt->hStmt, &LNumCols)))
        LNumCols = 0;
    LSt->colCount = LNumCols;

    if (LNumCols > 0)
    {
        LSt->colNames = new std::wstring[LNumCols];
        LSt->colDeclTypes = new std::wstring[LNumCols];
        LSt->colSqlTypes = new SQLSMALLINT[LNumCols];
        LSt->colDecimals.assign(LNumCols, -1);
        LSt->colRounded.assign(LNumCols, 0);
        LSt->colPrecision.assign(LNumCols, 0);
        LSt->rowTexts = new std::wstring[LNumCols];
        LSt->rowBins = new std::string[LNumCols];
        LSt->indicators = new SQLLEN[LNumCols];

        for (SQLSMALLINT i = 0; i < LNumCols; i++)
        {
            SQLWCHAR LName[256];
            SQLSMALLINT LNameLen = 0;
            SQLSMALLINT LDataType = 0;
            SQLULEN LColSize = 0;
            SQLSMALLINT LDecDigits = 0;
            SQLSMALLINT LNullable = 0;

            SQLDescribeColW(LSt->hStmt, (SQLUSMALLINT)(i + 1), LName, 256,
                &LNameLen, &LDataType, &LColSize, &LDecDigits, &LNullable);

            LSt->colNames[i] = std::wstring(LName, LNameLen);
            /* 이름 없는 열(count(*), max(id)): 서버는 빈 이름을 준다 — 필드는 이름이 있어야 하고 서로 달라야 한다 */
            if (LSt->colNames[i].empty())
                LSt->colNames[i] = L"col" + std::to_wstring(i);
            LSt->colDeclTypes[i] = MapSqlTypeName(LDataType);
            LSt->colSqlTypes[i] = LDataType;
            if (LDataType == SQL_DECIMAL || LDataType == SQL_NUMERIC)
            {
                /* the column size of a decimal is its number of digits */
                LSt->colPrecision[i] = LColSize <= 1000 ? (int)LColSize : 0;

                /* an expression is read-only: what it is written to is not known */
                SQLLEN LUpdatable = SQL_ATTR_READWRITE_UNKNOWN;
                SQLColAttributeW(LSt->hStmt, (SQLUSMALLINT)(i + 1), SQL_DESC_UPDATABLE, nullptr, 0, nullptr, &LUpdatable);
                if (LUpdatable != SQL_ATTR_READONLY)
                {
                    LSt->colDecimals[i] = LDecDigits > 0 ? LDecDigits : 0;
                    LSt->colRounded[i] = LDecDigits < 0 ? -LDecDigits : 0;
                }
            }
            LSt->indicators[i] = 0;
        }
        LSt->colsCached = true;
    }
}

/* A statement that has failed: every further Step fails too, and what the server has left to say is given up, so that the
   connection is free for the next statement before this one is finalized. The error is noted already. */
static int FailStmt(OdbcStmt* ASt)
{
    ASt->executeFailed = true;
    ASt->rowFetched = false;
    ASt->db->activePhase = PHASE_IDLE;
    if (!ASt->db->broken)
        SQLFreeStmt(ASt->hStmt, SQL_CLOSE);
    return LumiOdbc_ERROR;
}

/* A value of the row that cannot be read, or not to its end, is an error: it is not an empty or a shorter one. */
static int FailValue(OdbcStmt* ASt)
{
    SetOdbcError(ASt->db, SQL_HANDLE_STMT, ASt->hStmt);
    return FailStmt(ASt);
}

/* On a line of its own: the statement may end in a comment. Without a semicolon: it may have one already. */
static const wchar_t* const COUNT_QUESTION = L"\nselect @@rowcount";

/* The text a statement is sent with. */
static std::wstring SentText(OdbcStmt* ASt)
{
    return ASt->counted ? ASt->sql + COUNT_QUESTION : ASt->sql;
}

/* Reads the answers of a counted statement that has just run: the counts the server tells, and last the answer to
   COUNT_QUESTION. */
static int ReadCounts(OdbcStmt* ASt)
{
    OdbcDB* LDB = ASt->db;
    LDB->activePhase = PHASE_READS;
    SQLLEN LTold = -1;
    SQLBIGINT LCount = 0;
    for (;;)
    {
        CollectInfoMessages(LDB, SQL_HANDLE_STMT, ASt->hStmt);
        SQLSMALLINT LColumns = 0;
        SQLNumResultCols(ASt->hStmt, &LColumns);
        SQLRETURN LRC;
        if (LColumns == 0)
        {
            SQLLEN LRows = -1;
            SQLRowCount(ASt->hStmt, &LRows);
            if (LRows > LTold) LTold = LRows;
        }
        else
        {
            /* the last result set is the answer: whatever a trigger or a procedure selects comes before it */
            for (;;)
            {
                if (ReadingStops(LDB, ASt->startedAt)) return FailStmt(ASt);
                if (!SqlOk(LRC = Settle(LDB, ASt->hStmt, SQLFetch(ASt->hStmt)))) break;
                SQLLEN LInd = 0;
                /* any one column that a trigger or a procedure selects comes here too: a text is no count, and no error */
                if (LColumns == 1 && (!SqlOk(SQLGetData(ASt->hStmt, 1, SQL_C_SBIGINT, &LCount, 0, &LInd)) || LInd == SQL_NULL_DATA))
                    LCount = 0;
            }
            if (LRC != SQL_NO_DATA) break;
        }
        LRC = Settle(LDB, ASt->hStmt, SQLMoreResults(ASt->hStmt));
        if (LRC == SQL_NO_DATA)
        {
            LDB->lastToldRows = LTold;
            LDB->lastAffectedRows = (SQLLEN)LCount;
            ASt->finished = true;
            LDB->activePhase = PHASE_IDLE;
            return LumiOdbc_OK;
        }
        if (!SqlOk(LRC)) break;
    }
    SetOdbcError(LDB, SQL_HANDLE_STMT, ASt->hStmt);
    CollectInfoMessages(LDB, SQL_HANDLE_STMT, ASt->hStmt);
    return FailStmt(ASt);
}

static void SetupOdbcColumns(OdbcStmt* LSt)
{
    DescribeOdbcColumns(LSt);
    LSt->db->activePhase = LSt->colCount > 0 ? PHASE_READS : PHASE_IDLE;

    /* Get affected rows for non-SELECT */
    NoteRowCount(LSt->db, LSt->hStmt, LSt->colCount > 0);
}

/* Runs a statement without parameters: as a text of its own and not as a prepared one. SQL Server runs a prepared statement
   (sp_prepexec) as it runs a procedure: with it end the #temp tables it has made, what it has SET and its USE, and nothing
   tells so. */
static SQLRETURN RunText(OdbcStmt* ASt)
{
    ASt->startedAt = GetTickCount64();
    ASt->db->activePhase = PHASE_RUNS;
    return Settle(ASt->db, ASt->hStmt, SQLExecDirectW(ASt->hStmt, (SQLWCHAR*)SentText(ASt).c_str(), SQL_NTS));
}

static int PrepareImpl(HOdbcDB ADB, const wchar_t* ASQL, HOdbcStmt* AOutStmt, bool ACounted = false)
{
    if (!ADB || !ASQL || !AOutStmt) return LumiOdbc_MISUSE;
    *AOutStmt = nullptr;

    auto* LDB = static_cast<OdbcDB*>(ADB);
    SQLHSTMT LStmt;
    NoteSessionText(LDB, ASQL);
    ACounted = ACounted && LDB->isSqlServer;

    SQLRETURN LRC = AllocStmt(LDB, &LStmt);
    if (!SqlOk(LRC))
    {
        SetOdbcError(LDB, SQL_HANDLE_DBC, LDB->hDbc);
        return LumiOdbc_ERROR;
    }

    /* Prepare: only what may have a parameter. Whether a question mark is one the driver knows. */
    bool LMarked = wcschr(ASQL, L'?') != nullptr;
    if (LMarked)
    {
        std::wstring LSent(ASQL);
        if (ACounted) LSent += COUNT_QUESTION;
        LRC = Settle(LDB, LStmt, SQLPrepareW(LStmt, (SQLWCHAR*)LSent.c_str(), SQL_NTS));
        if (!SqlOk(LRC))
        {
            SetOdbcError(LDB, SQL_HANDLE_STMT, LStmt);
            SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
            return LumiOdbc_ERROR;
        }
    }

    auto* LSt = new OdbcStmt();
    LSt->hStmt = LStmt;
    LSt->db = LDB;
    LSt->sql = ASQL;
    LSt->counted = ACounted;

    /* Track active statement for Cancel — Cancel/Finalize 와 직렬화(UAF 방지) */
    {
        std::lock_guard<std::mutex> LLock(g_activeStmtMutex);
        LDB->activeStmt = LStmt;
        LDB->activePhase = PHASE_RUNS;
        LDB->stopAsked = false;
    }

    /* ? 파라미터가 있으면 즉시 실행하지 않고 deferred — Bind* 후 첫 Step 에서 실행 */
    SQLSMALLINT LNumParams = 0;
    if (LMarked)
        SQLNumParams(LStmt, &LNumParams);
    if (LNumParams > 0)
    {
        LSt->deferred = true;
        LSt->executed = false;
        LSt->paramCount = LNumParams;
        LSt->paramText.resize(LNumParams);
        LSt->paramBin.resize(LNumParams);
        LSt->paramIsBlob.assign(LNumParams, 0);
        LSt->paramIsInt.assign(LNumParams, 0);
        LSt->paramInt.assign(LNumParams, 0);
        LSt->paramNumber.assign(LNumParams, 0);
        LSt->paramDbl.assign(LNumParams, 0.0);
        LSt->paramPrecision.assign(LNumParams, 0);
        LSt->paramScale.assign(LNumParams, 0);
        LSt->paramIsNull.assign(LNumParams, 1);   /* 미바인딩 파라미터는 NULL */
        LSt->paramInd.assign(LNumParams, 0);
        /* 열은 지금 알린다(드라이버가 준비된 문에서 읽는다). 못 읽으면 0 으로 두고 실행 뒤에 다시 읽는다. */
        /* Not inside a transaction of SQL Server: the question goes to the server (sp_describe_first_result_set) and may
           fail, on a #temp table for one; with XACT_ABORT ON that would take the transaction with it, unnoticed. */
        /* Nor for a counted one: it gives no columns. */
        if (!ACounted && (!LDB->isSqlServer || (!LDB->inTransaction && !LDB->textTransaction)))
            DescribeOdbcColumns(LSt);
        LDB->activePhase = PHASE_IDLE;
        *AOutStmt = static_cast<HOdbcStmt>(LSt);
        return LumiOdbc_OK;
    }

    /* 무파라미터: 즉시 실행 + 컬럼 메타데이터 */
    LRC = RunText(LSt);
    if (!SqlExecOk(LRC))   /* SQL_NO_DATA(0행 UPDATE/DELETE)는 성공 */
    {
        SetOdbcError(LDB, SQL_HANDLE_STMT, LStmt);
        /* activeStmt 로 등록해 둔 핸들을 free 하므로 Cancel 과 직렬화하며 클리어 */
        {
            std::lock_guard<std::mutex> LLock(g_activeStmtMutex);
            if (LDB->activeStmt == LStmt)
                LDB->activeStmt = SQL_NULL_HSTMT;
        }
        /* 락 밖에서 푼다 — activeStmt 를 비운 뒤라 Cancel 이 이 핸들을 잡을 수 없고, 푸는 동안 서버를 기다려도
           다른 연결의 Prepare·Finalize·Cancel 을 막지 않는다. */
        if (!LDB->broken)
            SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
        delete LSt;
        return LumiOdbc_ERROR;
    }
    LSt->executed = true;
    if (ACounted)
        ReadCounts(LSt);   /* an error is noted: Step tells it */
    else
        SetupOdbcColumns(LSt);

    *AOutStmt = static_cast<HOdbcStmt>(LSt);
    return LumiOdbc_OK;
}

/* deferred stmt 를 첫 Step 에서 실행: 저장된 파라미터를 SQLBindParameter 후 SQLExecute.
   텍스트는 SQL_C_WCHAR, 바이너리는 SQL_C_BINARY, NULL 은 indicator=SQL_NULL_DATA 로 바인딩
   (SQL Server 가 대상 컬럼 타입으로 변환). 버퍼/indicator 는 stmt 멤버라 execute 동안 유지된다. */
static int ExecuteDeferredOdbcStmt(OdbcStmt* LSt)
{
    for (int I = 0; I < LSt->paramCount; ++I)
    {
        SQLRETURN LBindRC;
        if (LSt->paramIsNull[I])
        {
            LSt->paramInd[I] = SQL_NULL_DATA;
            LBindRC = SQLBindParameter(LSt->hStmt, (SQLUSMALLINT)(I + 1), SQL_PARAM_INPUT,
                SQL_C_WCHAR, SQL_WVARCHAR, 1, 0, nullptr, 0, &LSt->paramInd[I]);
        }
        else if (LSt->paramIsBlob[I])
        {
            SQLLEN LSize = (SQLLEN)LSt->paramBin[I].size();
            LSt->paramInd[I] = LSize;
            /* 8000 바이트를 넘으면 varbinary 의 크기로 받지 않는다("잘못된 정밀도 값") */
            LBindRC = SQLBindParameter(LSt->hStmt, (SQLUSMALLINT)(I + 1), SQL_PARAM_INPUT,
                SQL_C_BINARY, LSize > 8000 ? SQL_LONGVARBINARY : SQL_VARBINARY, LSize > 0 ? LSize : 1, 0,
                (SQLPOINTER)LSt->paramBin[I].data(), LSize, &LSt->paramInd[I]);
        }
        else if (LSt->paramIsInt[I])
        {
            /* 정수는 정수로: 글로 묶으면 offset :o rows 처럼 정수만 받는 자리에서 거절된다 */
            LSt->paramInd[I] = 0;
            LBindRC = SQLBindParameter(LSt->hStmt, (SQLUSMALLINT)(I + 1), SQL_PARAM_INPUT,
                SQL_C_SBIGINT, SQL_BIGINT, 0, 0, &LSt->paramInt[I], 0, &LSt->paramInd[I]);
        }
        else if (LSt->paramNumber[I] == PARAM_DECIMAL)
        {
            /* 리터럴을 적은 것과 같은 decimal(p,s). 글로 묶으면 :a + 1 은 변환 오류, :a + :b 는 글을 이어 붙인다 */
            LSt->paramInd[I] = SQL_NTS;
            LBindRC = SQLBindParameter(LSt->hStmt, (SQLUSMALLINT)(I + 1), SQL_PARAM_INPUT,
                SQL_C_WCHAR, SQL_DECIMAL, (SQLULEN)LSt->paramPrecision[I], (SQLSMALLINT)LSt->paramScale[I],
                (SQLPOINTER)LSt->paramText[I].c_str(), 0, &LSt->paramInd[I]);
        }
        else if (LSt->paramNumber[I] == PARAM_DOUBLE)
        {
            LSt->paramInd[I] = 0;
            LBindRC = SQLBindParameter(LSt->hStmt, (SQLUSMALLINT)(I + 1), SQL_PARAM_INPUT,
                SQL_C_DOUBLE, SQL_DOUBLE, 0, 0, &LSt->paramDbl[I], 0, &LSt->paramInd[I]);
        }
        else
        {
            SQLLEN LChars = (SQLLEN)LSt->paramText[I].size();
            LSt->paramInd[I] = SQL_NTS;
            /* 4000 자를 넘으면 nvarchar 의 크기로 받지 않는다("잘못된 정밀도 값") */
            LBindRC = SQLBindParameter(LSt->hStmt, (SQLUSMALLINT)(I + 1), SQL_PARAM_INPUT,
                SQL_C_WCHAR, LChars > 4000 ? SQL_WLONGVARCHAR : SQL_WVARCHAR, LChars > 0 ? LChars : 1, 0,
                (SQLPOINTER)LSt->paramText[I].c_str(), 0, &LSt->paramInd[I]);
        }

        if (!SqlOk(LBindRC))
        {
            SetOdbcError(LSt->db, SQL_HANDLE_STMT, LSt->hStmt);
            return LumiOdbc_ERROR;
        }
    }

    LSt->startedAt = GetTickCount64();
    LSt->db->stopAsked = false;
    LSt->db->activePhase = PHASE_RUNS;
    if (!SqlExecOk(Settle(LSt->db, LSt->hStmt, SQLExecute(LSt->hStmt))))   /* SQL_NO_DATA(0행 UPDATE/DELETE)는 성공 */
    {
        SetOdbcError(LSt->db, SQL_HANDLE_STMT, LSt->hStmt);
        return FailStmt(LSt);
    }

    if (LSt->counted)
        return ReadCounts(LSt);
    SetupOdbcColumns(LSt);
    return LumiOdbc_OK;
}

/* The text with its ? markers named @P1, @P2 ... as the driver names them when it sends the statement. ACount: how many. */
static std::wstring NameMarkers(const std::wstring& ASQL, int& ACount)
{
    std::wstring LResult;
    LResult.reserve(ASQL.size() + 32);
    ACount = 0;
    size_t I = 0;
    size_t LSize = ASQL.size();
    while (I < LSize)
    {
        size_t LStart = I;
        wchar_t LChar = ASQL[I];
        wchar_t LNext = I + 1 < LSize ? ASQL[I + 1] : L'\0';
        if (LChar == L'?')
        {
            LResult += L"@P" + std::to_wstring(++ACount);
            /* ?and: a name would run on */
            if (iswalnum(LNext) || LNext == L'_') LResult += L' ';
            ++I;
            continue;
        }
        if (LChar == L'\'' || LChar == L'"' || LChar == L'[')
        {
            /* a doubled end mark is two parts side by side, which copies the same */
            size_t LEnd = ASQL.find(LChar == L'[' ? L']' : LChar, I + 1);
            I = LEnd == std::wstring::npos ? LSize : LEnd + 1;
        }
        else if (LChar == L'-' && LNext == L'-')
        {
            size_t LEnd = ASQL.find(L'\n', I);
            I = LEnd == std::wstring::npos ? LSize : LEnd + 1;
        }
        else if (LChar == L'/' && LNext == L'*')
        {
            /* comments nest */
            int LDepth = 0;
            do
            {
                if (ASQL.compare(I, 2, L"/*") == 0) { ++LDepth; I += 2; }
                else if (ASQL.compare(I, 2, L"*/") == 0) { --LDepth; I += 2; }
                else ++I;
            }
            while (LDepth > 0 && I < LSize);
        }
        else
            ++I;
        LResult.append(ASQL, LStart, I - LStart);
    }
    return LResult;
}

/* A type of sys.types as the SQL_* number the driver would give. What is no number is told as a text. */
static int SqlTypeOfSystemType(int ASystemType)
{
    switch (ASystemType)
    {
    case 104: return SQL_BIT;
    case 48:  return SQL_TINYINT;
    case 52:  return SQL_SMALLINT;
    case 56:  return SQL_INTEGER;
    case 127: return SQL_BIGINT;
    case 108: return SQL_NUMERIC;
    case 106:
    case 60:                        /* money */
    case 122: return SQL_DECIMAL;   /* smallmoney */
    case 59:  return SQL_REAL;
    case 62:  return SQL_FLOAT;
    case 98:  return -150;          /* sql_variant */
    default:  return SQL_WVARCHAR;
    }
}

/* Asks the server itself, in place of SQLDescribeParam. When it cannot tell (a #temp table, :a + :b) it answers with an
   error, and with XACT_ABORT ON that error rolls back the transaction the program is in. Inside sp_executesql the option
   is off for the question only: a SET in a dynamic batch ends with the batch. One request, as the driver's own. */
static int AskParamTypes(OdbcStmt* ASt, int* ATypes, int ACount)
{
    OdbcDB* LDB = ASt->db;
    std::wstring LSource = ASt->sql;
    if (LSource.find(L'{') != std::wstring::npos)
    {
        /* {fn now()}, {ts '...'}: the driver knows what they stand for */
        std::vector<SQLWCHAR> LNative(LSource.size() * 2 + 256);
        SQLINTEGER LLength = 0;
        if (SqlOk(SQLNativeSqlW(LDB->hDbc, (SQLWCHAR*)LSource.c_str(), SQL_NTS, LNative.data(),
                (SQLINTEGER)LNative.size(), &LLength)) && LLength > 0 && (size_t)LLength < LNative.size())
            LSource.assign(LNative.data(), LLength);
    }
    int LMarkers = 0;
    std::wstring LText = NameMarkers(LSource, LMarkers);
    if (LMarkers != ACount)
    {
        SetError(LDB, LumiOdbc_ERROR, L"The parameters of the statement could not be told apart");
        return LumiOdbc_ERROR;
    }

    SQLHSTMT LAsk;
    if (!SqlOk(AllocStmt(LDB, &LAsk)))
    {
        SetOdbcError(LDB, SQL_HANDLE_DBC, LDB->hDbc);
        return LumiOdbc_ERROR;
    }
    /* Cancel reaches the question while it runs */
    {
        std::lock_guard<std::mutex> LLock(g_activeStmtMutex);
        LDB->activeStmt = LAsk;
        LDB->activePhase = PHASE_RUNS;
        LDB->stopAsked = false;
    }

    SQLLEN LInd = SQL_NTS;
    SQLRETURN LRC = SQLBindParameter(LAsk, 1, SQL_PARAM_INPUT, SQL_C_WCHAR,
        LText.size() > 4000 ? SQL_WLONGVARCHAR : SQL_WVARCHAR, LText.size(), 0, (SQLPOINTER)LText.c_str(), 0, &LInd);
    if (SqlOk(LRC))
        LRC = Settle(LDB, LAsk, SQLExecDirectW(LAsk, (SQLWCHAR*)
            L"exec sp_executesql N'set xact_abort off; exec sp_describe_undeclared_parameters @tsql = @text', "
            L"N'@text nvarchar(max)', @text = ?", SQL_NTS));

    int LFound = 0;
    while (SqlOk(LRC))
    {
        SQLSMALLINT LColumns = 0;
        SQLNumResultCols(LAsk, &LColumns);
        if (LColumns >= 3)
        {
            /* parameter_ordinal, name, suggested_system_type_id */
            while (SqlOk(LRC = Settle(LDB, LAsk, SQLFetch(LAsk))))
            {
                SQLINTEGER LOrdinal = 0, LType = 0;
                SQLLEN LOrdinalInd = 0, LTypeInd = 0;
                if (SqlOk(SQLGetData(LAsk, 1, SQL_C_SLONG, &LOrdinal, 0, &LOrdinalInd)) &&
                    SqlOk(SQLGetData(LAsk, 3, SQL_C_SLONG, &LType, 0, &LTypeInd)) &&
                    LTypeInd != SQL_NULL_DATA && LOrdinal >= 1 && LOrdinal <= ACount)
                {
                    ATypes[LOrdinal - 1] = SqlTypeOfSystemType(LType);
                    ++LFound;
                }
            }
            if (LRC != SQL_NO_DATA) break;
        }
        /* read to the end: what is left would be cancelled with the handle, and with XACT_ABORT ON a cancel ends the
           transaction as well */
        LRC = Settle(LDB, LAsk, SQLMoreResults(LAsk));
    }

    bool LTold = LRC == SQL_NO_DATA && LFound == ACount;
    if (LRC != SQL_NO_DATA)
        SetOdbcError(LDB, SQL_HANDLE_STMT, LAsk);   /* the reason */
    else if (!LTold)
        SetError(LDB, LumiOdbc_ERROR, L"The server did not tell the types of the parameters");
    {
        std::lock_guard<std::mutex> LLock(g_activeStmtMutex);
        if (LDB->activeStmt == LAsk)
            LDB->activeStmt = ASt->hStmt;
        LDB->activePhase = PHASE_IDLE;
    }
    if (!LDB->broken)
        SQLFreeHandle(SQL_HANDLE_STMT, LAsk);
    return LTold ? LumiOdbc_OK : LumiOdbc_ERROR;
}

/* SQL Server 가 준비된 문의 파라미터를 어떤 타입(SQL_*)으로 보는지. 서버에 한 번 다녀온다.
   추론하지 못하는 문장이면 ERROR — 문은 그대로 쓸 수 있고, 까닭은 연결의 오류 글에 남는다. */
static int DescribeParamsImpl(HOdbcStmt AStmt, int* ATypes, int ACount)
{
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->deferred || LSt->executed || ACount != LSt->paramCount) return LumiOdbc_MISUSE;
    /* sp_describe_undeclared_parameters came with SQL Server 2012 (11) */
    if (LSt->db->isSqlServer && _wtoi(LSt->db->serverVersion.c_str()) >= 11)
        return AskParamTypes(LSt, ATypes, ACount);
    for (int I = 0; I < ACount; ++I)
    {
        SQLSMALLINT LType = 0, LScale = 0, LNullable = 0;
        SQLULEN LSize = 0;
        if (!SqlOk(SQLDescribeParam(LSt->hStmt, (SQLUSMALLINT)(I + 1), &LType, &LSize, &LScale, &LNullable)))
        {
            /* the reason: the failure may have taken the transaction along */
            SetOdbcError(LSt->db, SQL_HANDLE_STMT, LSt->hStmt);
            return LumiOdbc_ERROR;
        }
        ATypes[I] = LType;
    }
    return LumiOdbc_OK;
}

static int StepImpl(HOdbcStmt AStmt)
{
    if (!AStmt) return LumiOdbc_MISUSE;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);

    /* 행 텍스트 누적 시 std::bad_alloc 등이 extern "C" 경계를 넘지 않도록 방어 */
    try
    {
    LSt->rowFetched = false;

    /* deferred 파라미터 쿼리 — 첫 Step 에서 바인딩된 값으로 실행 */
    if (LSt->deferred && !LSt->executed)
    {
        LSt->executed = true;
        if (ExecuteDeferredOdbcStmt(LSt) != LumiOdbc_OK)
            return FailStmt(LSt);
    }

    if (LSt->executeFailed)
        return LumiOdbc_ERROR;
    if (LSt->finished)
        return LumiOdbc_DONE;

    if (LSt->colCount > 0 && ReadingStops(LSt->db, 0))
        return FailStmt(LSt);

    SQLRETURN LRC = LSt->colCount == 0 ? SQL_NO_DATA : Settle(LSt->db, LSt->hStmt, SQLFetch(LSt->hStmt));
    if (LRC == SQL_NO_DATA)
    {
        LSt->finished = true;
        return ReadToEnd(LSt->db, LSt->hStmt, false, 0) == LumiOdbc_OK ? LumiOdbc_DONE : FailStmt(LSt);
    }

    if (!SqlOk(LRC))
    {
        SetOdbcError(LSt->db, SQL_HANDLE_STMT, LSt->hStmt);
        return FailStmt(LSt);
    }

    /* Fetch each column via SQLGetData (1-based!) */
    for (int i = 0; i < LSt->colCount; i++)
    {
        LSt->indicators[i] = 0;
        LSt->rowTexts[i].clear();
        LSt->rowBins[i].clear();

        /* 바이너리 열은 바이트로 받는다 — 글로 받으면 16진 글자가 오고, 그것을 바이트로 내주던 값은 길이도 내용도
           달랐다 */
        if (MapSqlTypeToCategory(LSt->colSqlTypes[i]) == LumiOdbc_BLOB)
        {
            static thread_local char LBin[COL_BUF_SIZE];
            for (;;)
            {
                SQLLEN LBinInd = 0;
                LRC = SQLGetData(LSt->hStmt, (SQLUSMALLINT)(i + 1), SQL_C_BINARY, LBin, sizeof(LBin), &LBinInd);
                LRC = Settle(LSt->db, LSt->hStmt, LRC);
                if (LRC == SQL_NO_DATA)
                    break;
                if (!SqlOk(LRC))
                    return FailValue(LSt);
                if (LBinInd == SQL_NULL_DATA)
                {
                    LSt->indicators[i] = SQL_NULL_DATA;
                    break;
                }
                SQLLEN LGot = (LBinInd == SQL_NO_TOTAL || LBinInd > (SQLLEN)sizeof(LBin)) ? (SQLLEN)sizeof(LBin) : LBinInd;
                if (LGot > 0)
                    LSt->rowBins[i].append(LBin, (size_t)LGot);
                if (LRC != SQL_SUCCESS_WITH_INFO)
                    break;
            }
            continue;
        }

        /* First call to get data */
        SQLWCHAR LBuf[COL_BUF_SIZE / sizeof(SQLWCHAR)];
        SQLLEN LInd = 0;

        LRC = SQLGetData(LSt->hStmt, (SQLUSMALLINT)(i + 1),
            SQL_C_WCHAR, LBuf, sizeof(LBuf), &LInd);
        LRC = Settle(LSt->db, LSt->hStmt, LRC);
        if (!SqlOk(LRC) && LRC != SQL_NO_DATA)
            return FailValue(LSt);

        if (LInd == SQL_NULL_DATA)
        {
            LSt->indicators[i] = SQL_NULL_DATA;
            continue;
        }

        if (SqlOk(LRC) || LRC == SQL_SUCCESS_WITH_INFO)
        {
            SQLLEN LBufChars = (sizeof(LBuf) / sizeof(SQLWCHAR)) - 1;

            if (LInd >= 0 && (LInd / (SQLLEN)sizeof(SQLWCHAR)) <= LBufChars)
            {
                /* 한 번에 전부 수신 */
                LSt->rowTexts[i] = std::wstring(LBuf, LInd / sizeof(SQLWCHAR));
            }
            else
            {
                /* 잘림: LInd 가 버퍼보다 큰 실제 길이이거나 SQL_NO_TOTAL(-4, 길이 미상).
                   기존 코드는 SQL_NO_TOTAL 일 때 첫 청크만 담고 멈춰 데이터가 유실됐다.
                   → SQL_SUCCESS 가 나올 때까지 청크를 이어붙인다. 첫 청크는 이미 LBuf 에
                   있고 LRC/LInd 가 그 상태이므로, 그것부터 처리한다. */
                for (;;)
                {
                    SQLLEN LChunkChars;
                    if (LInd == SQL_NO_TOTAL || (LInd / (SQLLEN)sizeof(SQLWCHAR)) > LBufChars)
                        LChunkChars = LBufChars;                 /* 버퍼가 꽉 참 → 더 있음 */
                    else
                        LChunkChars = LInd / sizeof(SQLWCHAR);   /* 마지막(부분) 청크 */

                    if (LChunkChars > 0)
                        LSt->rowTexts[i].append(LBuf, LChunkChars);

                    if (LRC != SQL_SUCCESS_WITH_INFO)
                        break;                                   /* SQL_SUCCESS → 끝 */

                    LRC = SQLGetData(LSt->hStmt, (SQLUSMALLINT)(i + 1),
                        SQL_C_WCHAR, LBuf, sizeof(LBuf), &LInd);
                    LRC = Settle(LSt->db, LSt->hStmt, LRC);
                    if (!SqlOk(LRC) && LRC != SQL_NO_DATA)
                        return FailValue(LSt);
                    if (LRC == SQL_NO_DATA || LInd == SQL_NULL_DATA)
                        break;
                }
            }
        }
    }

    LSt->rowFetched = true;
    return LumiOdbc_ROW;
    }
    catch (...)
    {
        if (LSt->db)
            SetError(LSt->db, LumiOdbc_ERROR, L"Step: 예외 발생");
        return LumiOdbc_ERROR;
    }
}

/* Runs a statement, if it has not run, and reads its results to the end without handing out a row. */
static int ReadRestImpl(HOdbcStmt AStmt)
{
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    LSt->rowFetched = false;
    if (LSt->deferred && !LSt->executed)
    {
        LSt->executed = true;
        if (ExecuteDeferredOdbcStmt(LSt) != LumiOdbc_OK)
            return FailStmt(LSt);
    }
    if (LSt->executeFailed) return LumiOdbc_ERROR;
    if (LSt->finished) return LumiOdbc_DONE;
    LSt->finished = true;
    return ReadToEnd(LSt->db, LSt->hStmt, LSt->colCount > 0, LSt->startedAt) == LumiOdbc_OK ? LumiOdbc_DONE : FailStmt(LSt);
}

static int FinalizeImpl(HOdbcStmt AStmt)
{
    if (!AStmt) return LumiOdbc_MISUSE;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);

    /* activeStmt 를 락 안에서 비운 뒤 핸들은 락 밖에서 푼다 — Cancel 은 락 안에서 핸들을 읽고 SQLCancel 까지
       마치므로, 비운 뒤에는 이 핸들을 잡을 수 없다(UAF 없음). 푸는 동안 서버를 기다려도(커서 닫기) 다른 연결의
       Prepare·Finalize·Cancel 을 막지 않는다. */
    {
        std::lock_guard<std::mutex> LLock(g_activeStmtMutex);
        if (LSt->db && LSt->db->activeStmt == LSt->hStmt)
        {
            LSt->db->activeStmt = SQL_NULL_HSTMT;
            LSt->db->activePhase = PHASE_IDLE;
            LSt->db->stopAsked = false;
        }
    }

    /* 망가진 연결의 문은 서버에 알리지 않는다 — 연결을 끊을 때 드라이버가 함께 푼다. */
    if (LSt->hStmt != SQL_NULL_HSTMT && !(LSt->db && LSt->db->broken))
        SQLFreeHandle(SQL_HANDLE_STMT, LSt->hStmt);
    LSt->hStmt = SQL_NULL_HSTMT;

    FreeStmtBuffers(LSt);
    delete LSt;
    return LumiOdbc_OK;
}

static int ResetImpl(HOdbcStmt AStmt)
{
    if (!AStmt) return LumiOdbc_MISUSE;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);

    SQLCloseCursor(LSt->hStmt);

    if (LSt->deferred)
    {
        /* deferred: 파라미터 바인딩을 풀고 다음 Step 이 현재 값으로 다시 bind+execute 하도록
           표시한다(Reset 후 Bind* 로 값을 바꾸면 옛 std::string/vector 버퍼가 재할당돼 dangling). */
        SQLFreeStmt(LSt->hStmt, SQL_RESET_PARAMS);
        LSt->executed = false;
    }
    else if (LSt->executed)
    {
        /* 무파라미터 stmt 는 재실행해 커서를 처음으로 되감는다(스트리밍은 rewind 불가). */
        if (!SqlExecOk(RunText(LSt)))   /* SQL_NO_DATA 는 성공 */
        {
            SetOdbcError(LSt->db, SQL_HANDLE_STMT, LSt->hStmt);
            return FailStmt(LSt);
        }
        LSt->db->activePhase = LSt->colCount > 0 ? PHASE_READS : PHASE_IDLE;
        if (LSt->counted)
        {
            LSt->executeFailed = false;
            return ReadCounts(LSt);
        }
    }
    LSt->executeFailed = false;
    LSt->rowFetched = false;
    LSt->finished = false;
    return LumiOdbc_OK;
}

/* ---- Column Info ---- */

static int ColumnCountImpl(HOdbcStmt AStmt)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);

    /* 준비 단계에서 열을 못 받은 파라미터 문(insert … output inserted.id, offset :o rows fetch …): 부르는 쪽은 값을
       묶은 뒤 열 수를 묻는다 — 여기서 실행해 열을 읽는다. 실패는 첫 Step 이 알린다. 주의: 다시 실행하지 않는다 —
       실패가 트랜잭션을 되돌렸으면 두 번째 실행은 그 밖에서 돈다. */
    if (LSt->deferred && !LSt->executed && LSt->colCount == 0)
    {
        LSt->executed = true;
        LSt->executeFailed = ExecuteDeferredOdbcStmt(LSt) != LumiOdbc_OK;
    }
    return LSt->colCount;
}

const wchar_t* __stdcall LumiOdbc_ColumnName(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount) return L"";
    return LSt->colNames[ACol].c_str();
}

int __stdcall LumiOdbc_ColumnType(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return LumiOdbc_NULL;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return LumiOdbc_NULL;
    if (LSt->indicators[ACol] == SQL_NULL_DATA) return LumiOdbc_NULL;
    return MapSqlTypeToCategory(LSt->colSqlTypes[ACol]);
}

const wchar_t* __stdcall LumiOdbc_ColumnDeclType(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount) return L"";
    return LSt->colDeclTypes[ACol].c_str();
}

int __stdcall LumiOdbc_ColumnDecimals(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return -1;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount || ACol >= (int)LSt->colDecimals.size()) return -1;
    return LSt->colDecimals[ACol];
}

int __stdcall LumiOdbc_ColumnRoundedDigits(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount || ACol >= (int)LSt->colRounded.size()) return 0;
    return LSt->colRounded[ACol];
}

int __stdcall LumiOdbc_ColumnPrecision(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (ACol < 0 || ACol >= LSt->colCount || ACol >= (int)LSt->colPrecision.size()) return 0;
    return LSt->colPrecision[ACol];
}

int64_t __stdcall LumiOdbc_ColumnInt64(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0;
    if (LSt->indicators[ACol] == SQL_NULL_DATA) return 0;
    return _wtoi64(LSt->rowTexts[ACol].c_str());
}

double __stdcall LumiOdbc_ColumnDouble(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return 0.0;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0.0;
    if (LSt->indicators[ACol] == SQL_NULL_DATA) return 0.0;
    return _wtof(LSt->rowTexts[ACol].c_str());
}

const wchar_t* __stdcall LumiOdbc_ColumnText(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return nullptr;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return nullptr;
    if (LSt->indicators[ACol] == SQL_NULL_DATA) return nullptr;
    /* 바이너리 열을 글로 묻는 쪽에는 전처럼 16진 글자를 준다(물을 때 만든다) */
    if (LSt->rowTexts[ACol].empty() && !LSt->rowBins[ACol].empty())
    {
        static const wchar_t LHex[] = L"0123456789ABCDEF";
        const std::string& LBytes = LSt->rowBins[ACol];
        std::wstring& LOut = LSt->rowTexts[ACol];
        LOut.reserve(LBytes.size() * 2);
        for (unsigned char LByte : LBytes)
        {
            LOut.push_back(LHex[LByte >> 4]);
            LOut.push_back(LHex[LByte & 15]);
        }
    }
    return LSt->rowTexts[ACol].c_str();
}

const void* __stdcall LumiOdbc_ColumnBlob(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return nullptr;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return nullptr;
    if (LSt->indicators[ACol] == SQL_NULL_DATA) return nullptr;
    if (MapSqlTypeToCategory(LSt->colSqlTypes[ACol]) == LumiOdbc_BLOB)
        return LSt->rowBins[ACol].data();
    /* Return raw text data as blob bytes */
    return LSt->rowTexts[ACol].c_str();
}

int __stdcall LumiOdbc_ColumnBytes(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 0;
    if (LSt->indicators[ACol] == SQL_NULL_DATA) return 0;
    if (MapSqlTypeToCategory(LSt->colSqlTypes[ACol]) == LumiOdbc_BLOB)
        return (int)LSt->rowBins[ACol].size();
    return (int)(LSt->rowTexts[ACol].size() * sizeof(wchar_t));
}

int __stdcall LumiOdbc_ColumnIsNull(HOdbcStmt AStmt, int ACol)
{
    if (!AStmt) return 1;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->rowFetched || ACol < 0 || ACol >= LSt->colCount) return 1;
    return (LSt->indicators[ACol] == SQL_NULL_DATA) ? 1 : 0;
}

/* ---- Parameter Binding ---- */

int __stdcall LumiOdbc_BindParamCount(HOdbcStmt AStmt)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    return LSt->paramCount;
}

int __stdcall LumiOdbc_BindInt64(HOdbcStmt AStmt, int AIdx, int64_t AValue)
{
    if (!AStmt || AIdx < 1) return LumiOdbc_MISUSE;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->deferred || AIdx > LSt->paramCount) return LumiOdbc_OK;
    int LK = AIdx - 1;
    LSt->paramInt[LK] = AValue;
    LSt->paramIsNull[LK] = 0;
    LSt->paramIsBlob[LK] = 0;
    LSt->paramIsInt[LK] = 1;
    LSt->paramNumber[LK] = 0;
    return LumiOdbc_OK;
}

int __stdcall LumiOdbc_BindDouble(HOdbcStmt AStmt, int AIdx, double AValue)
{
    wchar_t LBuf[64];
    swprintf_s(LBuf, L"%.17g", AValue);
    int LRC = LumiOdbc_BindText(AStmt, AIdx, LBuf);
    if (LRC != LumiOdbc_OK) return LRC;

    /* 다른 DBMS 의 드라이버는 숫자 파라미터를 어떻게 다루는지 알 수 없어 글자 그대로 둔다 */
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (LSt->deferred && AIdx <= LSt->paramCount && LSt->db && LSt->db->isSqlServer && std::isfinite(AValue))
    {
        LSt->paramDbl[AIdx - 1] = AValue;
        LSt->paramNumber[AIdx - 1] = PARAM_DOUBLE;
    }
    return LumiOdbc_OK;
}

/* AText: 지수 없는 십진수('.' 구분자)와 그 정밀도·소수 자릿수. SQL Server 가 아니거나 38 자리를 넘으면 글자로 보낸다. */
int __stdcall LumiOdbc_BindDecimal(HOdbcStmt AStmt, int AIdx, const wchar_t* AText, int APrecision, int AScale)
{
    if (!AText) return LumiOdbc_MISUSE;
    int LRC = LumiOdbc_BindText(AStmt, AIdx, AText);
    if (LRC != LumiOdbc_OK) return LRC;

    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (LSt->deferred && AIdx <= LSt->paramCount && LSt->db && LSt->db->isSqlServer &&
        APrecision >= 1 && APrecision <= 38 && AScale >= 0 && AScale <= APrecision)
    {
        LSt->paramPrecision[AIdx - 1] = APrecision;
        LSt->paramScale[AIdx - 1] = AScale;
        LSt->paramNumber[AIdx - 1] = PARAM_DECIMAL;
    }
    return LumiOdbc_OK;
}

int __stdcall LumiOdbc_BindText(HOdbcStmt AStmt, int AIdx, const wchar_t* AValue)
{
    if (!AStmt || AIdx < 1) return LumiOdbc_MISUSE;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->deferred || AIdx > LSt->paramCount) return LumiOdbc_OK;
    int LK = AIdx - 1;
    LSt->paramText[LK] = AValue ? AValue : L"";
    LSt->paramNumber[LK] = 0;
    LSt->paramIsNull[LK] = 0;
    LSt->paramIsBlob[LK] = 0;
    LSt->paramIsInt[LK] = 0;
    return LumiOdbc_OK;
}

int __stdcall LumiOdbc_BindBlob(HOdbcStmt AStmt, int AIdx, const void* AData, int ASize)
{
    if (!AStmt || AIdx < 1) return LumiOdbc_MISUSE;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->deferred || AIdx > LSt->paramCount) return LumiOdbc_OK;
    int LK = AIdx - 1;
    if (AData && ASize > 0)
        LSt->paramBin[LK].assign(static_cast<const char*>(AData), ASize);
    else
        LSt->paramBin[LK].clear();
    LSt->paramIsNull[LK] = 0;
    LSt->paramIsBlob[LK] = 1;
    LSt->paramNumber[LK] = 0;
    LSt->paramIsInt[LK] = 0;
    return LumiOdbc_OK;
}

int __stdcall LumiOdbc_BindNull(HOdbcStmt AStmt, int AIdx)
{
    if (!AStmt || AIdx < 1) return LumiOdbc_MISUSE;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    if (!LSt->deferred || AIdx > LSt->paramCount) return LumiOdbc_OK;
    LSt->paramIsNull[AIdx - 1] = 1;
    return LumiOdbc_OK;
}

/* ---- Transaction ---- */

/* SQL Server: the statements themselves, with the driver left in autocommit mode. In manual mode the driver begins a
   new transaction before the next statement when the server has rolled the open one back (a failed conversion, a
   deadlock, XACT_ABORT ON): the program would go on in it unaware, and nothing could tell, not even XACT_STATE(). */
static int BeginImpl(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);

    if (LDB->isSqlServer)
    {
        if (LDB->inTransaction) return LumiOdbc_OK;
        int LResult = ExecuteImpl(ADB, L"BEGIN TRANSACTION", false);
        if (LResult == LumiOdbc_OK) LDB->inTransaction = true;
        return LResult;
    }

    SQLRETURN LRC = SQLSetConnectAttr(LDB->hDbc, SQL_ATTR_AUTOCOMMIT,
        (SQLPOINTER)SQL_AUTOCOMMIT_OFF, 0);
    if (!SqlOk(LRC))
    {
        SetOdbcError(LDB, SQL_HANDLE_DBC, LDB->hDbc);
        return LumiOdbc_ERROR;
    }
    return LumiOdbc_OK;
}

static int CommitImpl(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);

    if (LDB->isSqlServer)
    {
        if (!LDB->inTransaction) return LumiOdbc_OK;
        /* Fails (3902) when the server has no transaction any more. A procedure that left a BEGIN of its own open has
           raised @@TRANCOUNT: the first COMMIT would then save nothing and tell no error. */
        int LResult = ExecuteImpl(ADB,
            L"COMMIT TRANSACTION; WHILE @@TRANCOUNT > 0 AND XACT_STATE() = 1 COMMIT TRANSACTION", false);
        if (LResult == LumiOdbc_OK) LDB->inTransaction = false;
        return LResult;
    }

    SQLRETURN LRC = SQLEndTran(SQL_HANDLE_DBC, LDB->hDbc, SQL_COMMIT);
    if (!SqlOk(LRC))
    {
        SetOdbcError(LDB, SQL_HANDLE_DBC, LDB->hDbc);
        return LumiOdbc_ERROR;
    }

    /* Restore autocommit */
    SQLSetConnectAttr(LDB->hDbc, SQL_ATTR_AUTOCOMMIT,
        (SQLPOINTER)SQL_AUTOCOMMIT_ON, 0);
    return LumiOdbc_OK;
}

static int RollbackImpl(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);

    if (LDB->isSqlServer)
    {
        if (!LDB->inTransaction) return LumiOdbc_OK;
        int LResult = ExecuteImpl(ADB, L"IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION", false);
        if (LResult == LumiOdbc_OK) LDB->inTransaction = false;
        return LResult;
    }

    SQLRETURN LRC = SQLEndTran(SQL_HANDLE_DBC, LDB->hDbc, SQL_ROLLBACK);
    if (!SqlOk(LRC))
    {
        SetOdbcError(LDB, SQL_HANDLE_DBC, LDB->hDbc);
        return LumiOdbc_ERROR;
    }

    /* Restore autocommit */
    SQLSetConnectAttr(LDB->hDbc, SQL_ATTR_AUTOCOMMIT,
        (SQLPOINTER)SQL_AUTOCOMMIT_ON, 0);
    return LumiOdbc_OK;
}

int __stdcall LumiOdbc_IsAutoCommit(HOdbcDB ADB)
{
    if (!ADB) return 1;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (LDB->broken) return 1;
    if (LDB->isSqlServer) return LDB->inTransaction ? 0 : 1;

    SQLULEN LVal = 0;
    SQLGetConnectAttr(LDB->hDbc, SQL_ATTR_AUTOCOMMIT,
        &LVal, SQL_IS_UINTEGER, nullptr);
    return (LVal == SQL_AUTOCOMMIT_ON) ? 1 : 0;
}

/* ---- Cancel ---- */

int __stdcall LumiOdbc_Cancel(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);

    /* Finalize 와 직렬화 — 락 안에서 핸들을 읽고 SQLCancel 까지 마쳐야
       그 사이 Finalize 가 핸들을 free 하는 UAF 를 막는다. */
    /* 망가진 연결은 취소할 것이 없다(취소도 서버의 답을 기다린다). */
    if (LDB->broken) return LumiOdbc_ERROR;

    SQLHSTMT LStmt;
    {
        std::lock_guard<std::mutex> LLock(g_activeStmtMutex);
        LStmt = LDB->activeStmt;
        /* a statement that does nothing must not be cancelled: the next one would find the cancel */
        if (LStmt == SQL_NULL_HSTMT || LDB->activePhase == PHASE_IDLE) return LumiOdbc_OK;
        LDB->stopAsked = true;
        if (LDB->activePhase == PHASE_RUNS)
        {
            SQLCancel(LStmt);
            return LumiOdbc_OK;
        }
    }

    /* its rows come: whoever reads them stops before the next one, unless that one does not come */
    for (int I = 0; I < 30; ++I)
    {
        Sleep(10);
        if (!LDB->stopAsked || LDB->broken) return LumiOdbc_OK;
    }
    std::lock_guard<std::mutex> LLock(g_activeStmtMutex);
    if (LDB->activeStmt == LStmt && LDB->stopAsked && LDB->activePhase != PHASE_IDLE)
        SQLCancel(LStmt);
    return LumiOdbc_OK;
}

/* ---- Server-side info messages (PRINT / RAISERROR severity ≤ 10) ---- */

int __stdcall LumiOdbc_GetInfoMessageCount(HOdbcDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    return static_cast<int>(LDB->infoMessages.size());
}

int __stdcall LumiOdbc_DrainInfoMessages(HOdbcDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (LDB->infoMessages.empty())
    {
        if (ABuf && ABufLen > 0) ABuf[0] = 0;
        return 0;
    }

    std::wstring LJoined;
    for (size_t i = 0; i < LDB->infoMessages.size(); ++i)
    {
        if (i > 0) LJoined += L"\n";
        LJoined += LDB->infoMessages[i];
    }

    int LNeeded = static_cast<int>(LJoined.size()) + 1;
    if (!ABuf || ABufLen < LNeeded)
        return LNeeded;  /* caller 가 다시 호출 */

    wcsncpy_s(ABuf, ABufLen, LJoined.c_str(), _TRUNCATE);
    int LCount = static_cast<int>(LDB->infoMessages.size());
    LDB->infoMessages.clear();
    return LCount;
}

/* ---- Command timeout: the exports that go to the server ----
 *
 * 제한 시간이 없으면(0) 위의 *Impl 을 그대로 부른다. 있으면 연결의 일꾼 스레드에서 돌리고 시간을 정해 기다린다
 * (RunGuarded). 주의: 일꾼에서 도는 람다는 부른 쪽이 떠난 뒤에도 돌 수 있다 — 부른 쪽의 글·버퍼·out 인자를
 * 그대로 잡지 않고, 값으로 복사하거나 shared_ptr 에 받아 끝난 뒤 옮긴다. */

static bool Unguarded(OdbcDB* ADB)
{
    return ADB->commandTimeoutMs <= 0 && !ADB->broken;
}

static int GuardedInt(OdbcDB* ADB, std::function<int64_t()> AJob, int AFailed = LumiOdbc_ERROR)
{
    int64_t LResult = 0;
    try
    {
        if (!RunGuarded(ADB, std::move(AJob), LResult))
            return AFailed;
    }
    catch (...) { return AFailed; }
    return static_cast<int>(LResult);
}

int __stdcall LumiOdbc_SetCommandTimeout(HOdbcDB ADB, int ATimeoutMs)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (LDB->abandoned) return LumiOdbc_ERROR;
    LDB->commandTimeoutMs = (ATimeoutMs > 0) ? ATimeoutMs : 0;
    return LumiOdbc_OK;
}

int __stdcall LumiOdbc_IsBroken(HOdbcDB ADB)
{
    if (!ADB) return 0;
    return static_cast<OdbcDB*>(ADB)->broken ? 1 : 0;
}

int __stdcall LumiOdbc_Ping(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (Unguarded(LDB)) return PingImpl(ADB);
    return GuardedInt(LDB, [ADB]() -> int64_t { return PingImpl(ADB); });
}

int __stdcall LumiOdbc_Execute(HOdbcDB ADB, const wchar_t* ASQL)
{
    if (!ADB || !ASQL) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (!LDB->abandoned) NoteSessionText(LDB, ASQL);
    if (Unguarded(LDB)) return ExecuteImpl(ADB, ASQL);
    try
    {
        std::wstring LSQL(ASQL);
        return GuardedInt(LDB, [ADB, LSQL]() -> int64_t { return ExecuteImpl(ADB, LSQL.c_str()); });
    }
    catch (...) { return LumiOdbc_ERROR; }
}

int64_t __stdcall LumiOdbc_LastInsertId(HOdbcDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (Unguarded(LDB)) return LastInsertIdImpl(ADB);
    int64_t LResult = 0;
    try
    {
        if (!RunGuarded(LDB, [ADB]() -> int64_t { return LastInsertIdImpl(ADB); }, LResult))
            return 0;
    }
    catch (...) { return 0; }
    return LResult;
}

static int GuardedPrepare(HOdbcDB ADB, const wchar_t* ASQL, HOdbcStmt* AOutStmt, bool ACounted)
{
    if (!ADB || !ASQL || !AOutStmt) return LumiOdbc_MISUSE;
    *AOutStmt = nullptr;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (Unguarded(LDB)) return PrepareImpl(ADB, ASQL, AOutStmt, ACounted);
    try
    {
        std::wstring LSQL(ASQL);
        auto LStmt = std::make_shared<HOdbcStmt>(nullptr);
        int LRC = GuardedInt(LDB, [ADB, LSQL, LStmt, ACounted]() -> int64_t {
            return PrepareImpl(ADB, LSQL.c_str(), LStmt.get(), ACounted); });
        /* 버려졌으면 LStmt 는 일꾼이 쓰는 중일 수 있다 — 읽지 않는다. */
        if (!LDB->abandoned)
            *AOutStmt = *LStmt;
        return LRC;
    }
    catch (...) { return LumiOdbc_ERROR; }
}

int __stdcall LumiOdbc_Prepare(HOdbcDB ADB, const wchar_t* ASQL, HOdbcStmt* AOutStmt)
{
    return GuardedPrepare(ADB, ASQL, AOutStmt, false);
}

int __stdcall LumiOdbc_PrepareCounted(HOdbcDB ADB, const wchar_t* ASQL, HOdbcStmt* AOutStmt)
{
    return GuardedPrepare(ADB, ASQL, AOutStmt, true);
}

int64_t __stdcall LumiOdbc_ToldRows(HOdbcDB ADB)
{
    return ADB ? static_cast<OdbcDB*>(ADB)->lastToldRows : -1;
}

/* 문 하나를 받는 export 공통: 버려진 연결의 문은 일꾼이 쓰는 중일 수 있어 건드리지 않는다. */
static int GuardedStmt(HOdbcStmt AStmt, int (*AImpl)(HOdbcStmt), int AFailed)
{
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    OdbcDB* LDB = LSt->db;
    if (!LDB || Unguarded(LDB)) return AImpl(AStmt);
    return GuardedInt(LDB, [AStmt, AImpl]() -> int64_t { return AImpl(AStmt); }, AFailed);
}

const wchar_t* __stdcall LumiOdbc_DbmsName(HOdbcDB ADB)
{
    return ADB ? static_cast<OdbcDB*>(ADB)->dbmsName.c_str() : L"";
}

int __stdcall LumiOdbc_IsSqlServer(HOdbcDB ADB)
{
    return ADB && static_cast<OdbcDB*>(ADB)->isSqlServer ? 1 : 0;
}

int __stdcall LumiOdbc_SessionState(HOdbcDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (LDB->abandoned) return 0;
    return (LDB->textTransaction ? LumiOdbc_SESSION_TRANSACTION : 0) | (LDB->isolationChanged ? LumiOdbc_SESSION_ISOLATION : 0);
}

/* The driver only sets a mark here, and sends it with the next request (RESETCONNECTION in the head of the packet). The
   attribute is the SQL Server driver's own: the general SQL_ATTR_RESET_CONNECTION is of ODBC 3.8, and this library asks
   for 3.0. */
int __stdcall LumiOdbc_RenewSession(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (LDB->broken || LDB->abandoned || !LDB->isSqlServer) return LumiOdbc_ERROR;
    constexpr SQLINTEGER RESET_CONNECTION = 1246;   /* SQL_COPT_SS_RESET_CONNECTION, SQL_RESET_YES = 1 */
    if (!SqlOk(SQLSetConnectAttrW(LDB->hDbc, RESET_CONNECTION, (SQLPOINTER)1, SQL_IS_INTEGER)))
        return LumiOdbc_ERROR;
    LDB->textTransaction = false;
    return LumiOdbc_OK;
}

int __stdcall LumiOdbc_DescribeParams(HOdbcStmt AStmt, int* ATypes, int ACount)
{
    if (!AStmt || !ATypes || ACount < 1) return LumiOdbc_MISUSE;
    OdbcDB* LDB = static_cast<OdbcStmt*>(AStmt)->db;
    if (!LDB || Unguarded(LDB)) return DescribeParamsImpl(AStmt, ATypes, ACount);
    try
    {
        /* 버린 호출은 일꾼에서 계속 돈다 — 부른 쪽의 배열이 아니라 함께 가진 배열에 쓴다. */
        auto LTypes = std::make_shared<std::vector<int>>(ACount, 0);
        int LRC = GuardedInt(LDB, [AStmt, LTypes, ACount]() -> int64_t {
            return DescribeParamsImpl(AStmt, LTypes->data(), ACount); });
        if (LRC == LumiOdbc_OK && !LDB->abandoned)
            for (int I = 0; I < ACount; ++I) ATypes[I] = (*LTypes)[I];
        return LRC;
    }
    catch (...) { return LumiOdbc_ERROR; }
}

int __stdcall LumiOdbc_Step(HOdbcStmt AStmt)
{
    if (!AStmt) return LumiOdbc_MISUSE;
    return GuardedStmt(AStmt, StepImpl, LumiOdbc_ERROR);
}

int __stdcall LumiOdbc_ReadRest(HOdbcStmt AStmt)
{
    if (!AStmt) return LumiOdbc_MISUSE;
    return GuardedStmt(AStmt, ReadRestImpl, LumiOdbc_ERROR);
}

int __stdcall LumiOdbc_Reset(HOdbcStmt AStmt)
{
    if (!AStmt) return LumiOdbc_MISUSE;
    return GuardedStmt(AStmt, ResetImpl, LumiOdbc_ERROR);
}

int __stdcall LumiOdbc_ColumnCount(HOdbcStmt AStmt)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    /* 망가진 연결: 실행하지 않고 아는 만큼만 답한다(버려진 연결의 문은 읽지 않는다). */
    if (LSt->db && LSt->db->abandoned) return 0;
    if (LSt->db && LSt->db->broken) return LSt->colCount;
    return GuardedStmt(AStmt, ColumnCountImpl, 0);
}

int __stdcall LumiOdbc_Finalize(HOdbcStmt AStmt)
{
    if (!AStmt) return LumiOdbc_MISUSE;
    auto* LSt = static_cast<OdbcStmt*>(AStmt);
    OdbcDB* LDB = LSt->db;
    /* 버려진 연결의 문은 해제하지 않는다(일꾼이 쓰는 중일 수 있다). */
    if (LDB && LDB->abandoned) return LumiOdbc_OK;
    /* 망가진 연결: 서버에 가지 않으니 그대로 푼다(FinalizeImpl 이 핸들 해제를 건너뛴다). */
    if (!LDB || Unguarded(LDB) || LDB->broken) return FinalizeImpl(AStmt);
    GuardedInt(LDB, [AStmt]() -> int64_t { return FinalizeImpl(AStmt); });
    return LumiOdbc_OK;
}

int __stdcall LumiOdbc_Begin(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (Unguarded(LDB)) return BeginImpl(ADB);
    return GuardedInt(LDB, [ADB]() -> int64_t { return BeginImpl(ADB); });
}

int __stdcall LumiOdbc_Commit(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (Unguarded(LDB)) return CommitImpl(ADB);
    return GuardedInt(LDB, [ADB]() -> int64_t { return CommitImpl(ADB); });
}

int __stdcall LumiOdbc_Rollback(HOdbcDB ADB)
{
    if (!ADB) return LumiOdbc_MISUSE;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    if (Unguarded(LDB)) return RollbackImpl(ADB);
    return GuardedInt(LDB, [ADB]() -> int64_t { return RollbackImpl(ADB); });
}

/* ---- Metadata (JSON) — delegate to lumiodbc_meta.cpp ---- */

/* 메타데이터 export 는 JSON wstring 을 대량 할당하므로 std::bad_alloc/length_error
   가 extern "C" 경계를 넘지 않도록 try/catch 로 감싼다(경계 밖 예외는 UB).
   제한 시간이 있으면 JSON 은 일꾼에서 만들어 shared_ptr 로 받고, 부른 쪽 버퍼에는 끝난 뒤 옮긴다. */
static int MetaToBuffer(HOdbcDB ADB, const wchar_t* ATable, wchar_t* ABuf, int ABufLen,
    std::wstring (*AProduce)(OdbcDB*, const wchar_t*))
{
    if (!ADB) return 0;
    auto* LDB = static_cast<OdbcDB*>(ADB);
    try
    {
        if (Unguarded(LDB))
            return CopyToBuffer(AProduce(LDB, ATable), ABuf, ABufLen);

        bool LHasTable = ATable != nullptr;
        std::wstring LTable(LHasTable ? ATable : L"");
        auto LJson = std::make_shared<std::wstring>();
        int64_t LIgnored = 0;
        if (!RunGuarded(LDB, [LDB, LHasTable, LTable, LJson, AProduce]() -> int64_t {
                *LJson = AProduce(LDB, LHasTable ? LTable.c_str() : nullptr);
                return 0;
            }, LIgnored))
            return CopyToBuffer(L"{\"error\":\"" + JsonEscape(LumiOdbc_GetErrorMessage(ADB)) + L"\"}", ABuf, ABufLen);
        return CopyToBuffer(*LJson, ABuf, ABufLen);
    }
    catch (...) { return 0; }
}

int __stdcall LumiOdbc_GetTables(HOdbcDB ADB, wchar_t* ABuf, int ABufLen)
{
    return MetaToBuffer(ADB, nullptr, ABuf, ABufLen,
        [](OdbcDB* LDB, const wchar_t*) { return MetaGetTables(LDB); });
}

int __stdcall LumiOdbc_GetColumns(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    return MetaToBuffer(ADB, ATable, ABuf, ABufLen, MetaGetColumns);
}

int __stdcall LumiOdbc_GetIndexes(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    return MetaToBuffer(ADB, ATable, ABuf, ABufLen, MetaGetIndexes);
}

int __stdcall LumiOdbc_GetForeignKeys(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    return MetaToBuffer(ADB, ATable, ABuf, ABufLen, MetaGetForeignKeys);
}

int __stdcall LumiOdbc_GetTriggers(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    return MetaToBuffer(ADB, ATable, ABuf, ABufLen, MetaGetTriggers);
}

int __stdcall LumiOdbc_GetDBInfo(HOdbcDB ADB, wchar_t* ABuf, int ABufLen)
{
    return MetaToBuffer(ADB, nullptr, ABuf, ABufLen,
        [](OdbcDB* LDB, const wchar_t*) { return MetaGetDBInfo(LDB); });
}

int __stdcall LumiOdbc_GetTableSQL(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    return MetaToBuffer(ADB, ATable, ABuf, ABufLen, MetaGetTableSQL);
}

int __stdcall LumiOdbc_GetTableInfo(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen)
{
    return MetaToBuffer(ADB, ATable, ABuf, ABufLen, MetaGetTableInfo);
}
