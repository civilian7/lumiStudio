/**
 * lumiodbc_internal.h - Internal structures and helpers
 */
#ifndef LUMI_ODBC_INTERNAL_H
#define LUMI_ODBC_INTERNAL_H

#include <windows.h>
#include <sql.h>
#include <sqlext.h>
#include <string>
#include <map>
#include <vector>
#include <atomic>
#include <functional>

/* ---- Internal structures ---- */

struct CallGuard;

struct OdbcDB {
    SQLHENV      hEnv;
    SQLHDBC      hDbc;

    std::wstring host;
    int          port;
    std::wstring user;
    std::wstring database;
    std::wstring driverName;

    std::wstring lastError;
    int          lastErrorCode;
    std::wstring lastSqlState;   /* SQL_DIAG_SQLSTATE (5자 ASCII) — 진단 레코드 기반 에러에만 채움 */
    SQLLEN       lastAffectedRows;
    SQLLEN       lastToldRows = -1;       /* LumiOdbc_ToldRows */

    std::wstring serverVersion;
    std::wstring dbmsName;             /* SQL_DBMS_NAME */
    bool         isSqlServer = false;   /* SQL_DBMS_NAME: 숫자 파라미터를 숫자 타입으로 묶는 것은 SQL Server 만 */

    /* Worker statement handle for Cancel support */
    SQLHSTMT     activeStmt;
    /* What activeStmt does, for Cancel. PHASE_RUNS: a call waits for the server's first word. PHASE_READS: its rows
       come, and whoever reads them looks at stopAsked before each. */
    std::atomic<int>   activePhase{0};
    std::atomic<bool>  stopAsked{false};

    /* Server-side info messages (PRINT / RAISERROR severity≤10).
       SQLGetDiagRec class '01000' (general warning) / '01003' (NULL eliminated) /
       SQL Server 'NOCOUNT' messages. 64 항목 ring buffer.
       각 항목 형식: "<state>\t<native>\t<message>". */
    std::vector<std::wstring> infoMessages;

    /* 명령 하나의 답을 기다리는 최대 시간(ms). 0 = 제한 없음.
     *   첫째 줄: 문마다 SQL_ATTR_QUERY_TIMEOUT(초, 올림) — 드라이버가 스스로 끊는다(SQLSTATE HYT00).
     *   둘째 줄: 드라이버가 돌아오지 않을 때(답 없는 연결에서는 취소도 답을 기다린다) — 서버에 가는 호출을
     *            연결의 일꾼 스레드(guard)에서 돌리고, 부른 쪽은 제한 시간 + 여유만 기다린 뒤 그 호출을 버린다.
     * broken:    시간을 넘겼거나 연결이 끊겨 다시 쓰지 않을 연결. 이후의 호출은 서버에 가지 않는다.
     * abandoned: 버린 호출이 일꾼 스레드에서 아직 돌고 있다 — 그 호출이 이 구조체·핸들·문을 쓰고 있으므로
     *            아무것도 해제하지 않는다(일꾼이 돌아오면 연결을 스스로 끊는다). 오류 글은 brokenError 에만 쓴다. */
    int                commandTimeoutMs = 0;
    std::atomic<bool>  broken{false};
    std::atomic<bool>  abandoned{false};
    std::wstring       brokenError;
    CallGuard*         guard = nullptr;

    /* SQL Server: between LumiOdbc_Begin and LumiOdbc_Commit/Rollback (the driver stays in autocommit mode) */
    bool               inTransaction = false;
    /* SQL Server, told by the text of the statements sent since the session was last renewed (NoteSessionText): one
       may have begun a transaction by itself; one has set the isolation level */
    bool               textTransaction = false;
    bool               isolationChanged = false;
};

constexpr int PHASE_IDLE = 0;
constexpr int PHASE_RUNS = 1;
constexpr int PHASE_READS = 2;

/* OdbcStmt::paramNumber */
constexpr unsigned char PARAM_DECIMAL = 1;
constexpr unsigned char PARAM_DOUBLE = 2;

struct OdbcStmt {
    SQLHSTMT     hStmt = SQL_NULL_HSTMT;
    OdbcDB*      db = nullptr;
    ULONGLONG    startedAt = 0;           /* GetTickCount64 when it was sent */
    std::wstring sql;                     /* the text as it was given, with its ? markers */

    int           colCount = 0;
    std::wstring* colNames = nullptr;
    std::wstring* colDeclTypes = nullptr;
    std::vector<int> colDecimals;            /* DECIMAL columns of a table; -1 = not known */
    std::vector<int> colRounded;             /* digits before the point the column rounds away: 2 of numeric(5,-2) */
    std::vector<int> colPrecision;           /* digits of a decimal; 0 = not known */
    SQLSMALLINT*  colSqlTypes = nullptr;

    /* Current row text cache */
    std::wstring* rowTexts = nullptr;
    std::string*  rowBins = nullptr;      /* 바이너리 열의 바이트(글로 받으면 16진 글자가 된다) */
    SQLLEN*       indicators = nullptr;
    bool          colsCached = false;
    bool          rowFetched = false;
    bool          executed = false;
    bool          executeFailed = false;  /* the error is the connection's last one; Step reports it */
    bool          counted = false;        /* LumiOdbc_PrepareCounted: runs with COUNT_QUESTION behind it */
    bool          finished = false;       /* Step has answered DONE: the results are read to their end */

    /* 파라미터 바인딩 — ? 마커가 있으면 deferred 실행.
       Prepare 는 SQLPrepare 만, Bind* 로 값 모은 뒤 첫 Step 에서 SQLBindParameter+SQLExecute. */
    bool          deferred = false;
    int           paramCount = 0;
    std::vector<std::wstring>  paramText;   /* 텍스트 파라미터(wide) */
    std::vector<std::string>   paramBin;    /* 바이너리 파라미터 바이트 */
    std::vector<unsigned char> paramIsBlob; /* 1=바이너리 */
    std::vector<unsigned char> paramIsInt;  /* 1=정수(SQL_BIGINT 로 묶는다) */
    std::vector<unsigned char> paramNumber; /* 0=아님, PARAM_DECIMAL=paramText 의 글자, PARAM_DOUBLE=paramDbl */
    std::vector<double>        paramDbl;
    std::vector<int>           paramPrecision; /* PARAM_DECIMAL 의 정밀도와 소수 자릿수 */
    std::vector<int>           paramScale;
    std::vector<long long>     paramInt;    /* 정수 파라미터 값 */
    std::vector<unsigned char> paramIsNull; /* 1=NULL */
    std::vector<SQLLEN>        paramInd;    /* StrLen_or_Ind — execute 동안 유지돼야 함 */
};

/* ---- Utility functions (lumiodbc_util.cpp) ---- */

std::wstring Utf8ToWide(const char* AStr);
std::wstring Utf8ToWide(const char* AStr, int ALen);
std::string  WideToUtf8(const wchar_t* AStr);
std::wstring JsonEscape(const std::wstring& AStr);

void SetError(OdbcDB* ADB, int ACode, const wchar_t* AMsg);
void SetOdbcError(OdbcDB* ADB, SQLSMALLINT AHandleType, SQLHANDLE AHandle);
/* The answer of a call that ran or read a statement. SQL Server's old driver ("SQL Server") says SUCCESS_WITH_INFO when a
   statement of a batch has failed and more of them follow, and tells the error only in its records: that is SQL_ERROR
   here. Every SQLExecDirect, SQLExecute, SQLFetch and SQLMoreResults of a program's statement goes through it. */
SQLRETURN Settle(OdbcDB* ADB, SQLHSTMT AStmt, SQLRETURN ARC);
/* SQLSTATE class '01' (warning) 항목들을 ring buffer (max 64) 에 push.
   PRINT / RAISERROR(severity ≤ 10) / NULL eliminated / general warning 등 수집. */
void CollectInfoMessages(OdbcDB* ADB, SQLSMALLINT AHandleType, SQLHANDLE AHandle);

/* ---- Command timeout (lumiodbc_util.cpp) ---- */

/* 문 핸들을 만들고 제한 시간이 있으면 SQL_ATTR_QUERY_TIMEOUT 을 건다. */
SQLRETURN AllocStmt(OdbcDB* ADB, SQLHSTMT* AOutStmt);
/* AJob 을 제한 시간 안에서 돌린다. false = 연결이 broken(이미 그랬거나 이번에 답이 없어 버렸다) — AResult 는
   쓰지 않는다. 주의: AJob 은 버려진 뒤에도 돌 수 있다 — 부른 쪽의 스택·버퍼를 참조로 잡지 말 것(값으로 복사). */
bool RunGuarded(OdbcDB* ADB, std::function<int64_t()> AJob, int64_t& AResult, int AMaxWaitMs = 0);
/* 연결을 끊고 핸들을 푼다(두 번 불러도 된다). */
void DisconnectHandles(OdbcDB* ADB);
/* 일꾼 스레드를 끝낸다(버려진 연결에는 부르지 않는다). */
void FreeCallGuard(OdbcDB* ADB);

int CopyToBuffer(const std::wstring& ASrc, wchar_t* ABuf, int ABufLen);

/* ---- URI parsing (lumiodbc_util.cpp) ---- */

struct URIParams {
    std::string scheme;
    std::string user;
    std::string password;
    std::string host;
    int port;
    std::string database;
    std::map<std::string, std::string> options;
};

bool ParseURI(const wchar_t* AURI, URIParams& AOut);

/* Microsoft's drivers for SQL Server, by what their connection string knows */
enum SqlServerDriver
{
    SQLSERVER_NONE,     /* a DSN, or a driver of another maker or database */
    SQLSERVER_OLD,      /* "SQL Server", which comes with Windows: Encrypt, but no TrustServerCertificate */
    SQLSERVER_MODERN    /* ODBC Driver 11 to 18, SQL Server Native Client */
};

/* ADriver: which of them the connection string names */
std::wstring BuildOdbcConnStr(const URIParams& AParams, SqlServerDriver& ADriver);
std::wstring EncryptionAdvice(const URIParams& AParams, SqlServerDriver ADriver, int ANativeError,
    const std::wstring& AMessage);

/* ---- Metadata functions (lumiodbc_meta.cpp) ---- */

std::wstring MetaGetTables(OdbcDB* ADB);
std::wstring MetaGetColumns(OdbcDB* ADB, const wchar_t* ATable);
std::wstring MetaGetIndexes(OdbcDB* ADB, const wchar_t* ATable);
std::wstring MetaGetForeignKeys(OdbcDB* ADB, const wchar_t* ATable);
std::wstring MetaGetTriggers(OdbcDB* ADB, const wchar_t* ATable);
std::wstring MetaGetDBInfo(OdbcDB* ADB);
std::wstring MetaGetTableSQL(OdbcDB* ADB, const wchar_t* ATable);
std::wstring MetaGetTableInfo(OdbcDB* ADB, const wchar_t* ATable);

#endif /* LUMI_ODBC_INTERNAL_H */
