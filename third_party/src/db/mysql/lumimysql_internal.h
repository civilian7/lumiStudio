/**
 * lumimysql_internal.h - Internal structures and helpers
 */
#ifndef LUMI_MYSQL_INTERNAL_H
#define LUMI_MYSQL_INTERNAL_H

#include <mysql.h>
#include <string>
#include <map>
#include <vector>

/* ---- Internal structures ---- */

struct MySQLDB {
    MYSQL*       primary;        /* UI thread: metadata, SHOW, information_schema */
    MYSQL*       worker;         /* Worker thread: user queries */
    unsigned long workerConnId;  /* mysql_thread_id(worker) for KILL QUERY */

    /* 단일 연결(기본)에서 LumiMysql_Kill 이 잠깐 여는 연결에 쓴다 — 쿼리가 도는 연결로는 KILL 을 보낼 수 없다. */
    std::string  connHost;
    int          connPort = 0;
    std::string  connUser;
    std::string  connPass;
    std::string  connDb;
    int          connTlsMode = 0;     /* LumiMysql_TLS_* (ResolveTlsMode) */
    std::string  connSslCa;            /* sslca=<PEM>: 서버 인증서를 이 CA 로 검증(verify-full) */
    std::string  connName;      /* application_name of the address */

    std::wstring host;
    int          port;
    std::wstring user;
    std::wstring database;

    std::wstring lastError;
    int          lastErrorCode = 0;
    std::wstring lastSqlState;   /* mysql_sqlstate / mysql_stmt_sqlstate (5자 ANSI) */

    std::wstring serverVersion;
    std::wstring sslCipher;      /* 주 연결의 TLS 암호 이름. 비면 암호화되지 않은 연결 */

    /* 마지막으로 실행한 문의 행 수: 결과 열이 있는 문(SELECT, MariaDB 의 RETURNING)은 -1, 실패한 문은 0.
     * LumiMysql_Execute 는 drain 전에 캡처한다(mysql_next_result 가 -1 로 리셋하는 버그 회피). */
    int64_t      lastAffectedRows = 0;
    bool         inTransaction = false; /* LumiMysql_Begin/Commit/Rollback 가 추적 — IsAutoCommit 용 */

    /* 명령 하나의 답을 기다리는 최대 시간(ms). 0 = 제한 없음.
     * broken: 그 시간을 넘겨(또는 그 제한 아래에서 연결이 끊겨) 다시 쓰지 않을 연결. */
    int          commandTimeoutMs = 0;
    bool         broken = false;
};

/* MySQLStmt::paramNumber */
constexpr unsigned char PARAM_DECIMAL = 1;
constexpr unsigned char PARAM_DOUBLE = 2;

struct MySQLStmt {
    MYSQL_STMT*   stmt = nullptr;
    MYSQL_RES*    metaResult = nullptr;    /* mysql_stmt_result_metadata */
    MySQLDB*      db = nullptr;

    /* Cached column info */
    int           colCount = 0;
    std::wstring* colNames = nullptr;
    std::wstring* colDeclTypes = nullptr;
    std::vector<int> colDecimals;            /* DECIMAL columns of a table; -1 = not known */
    std::vector<int> colPrecision;           /* digits of a decimal; 0 = not known */
    std::vector<std::wstring> preparedTypes; /* prepare 가 알린 열 타입 */

    /* Result binding (for Step) */
    MYSQL_BIND*   resultBinds = nullptr;
    unsigned long* lengths = nullptr;
    my_bool*      isNulls = nullptr;
    my_bool*      errors = nullptr;
    char**        buffers = nullptr;
    int           bufSize = 0;       /* per-column buffer size */

    /* Current row text cache (for ColumnText/ColumnInt64 etc.) */
    std::wstring* rowTexts = nullptr;
    bool          rowFetched = false;

    /* 파라미터 바인딩 — ? 플레이스홀더가 있으면 deferred 실행.
       Prepare 시점엔 mysql_stmt_prepare 만, Bind* 로 값 모은 뒤 첫 Step 에서 bind_param+execute. */
    bool          deferred = false;
    bool          executed = false;   /* execute 완료 (non-deferred 는 Prepare 에서 true) */
    bool          finished = false;   /* 행과, 저장 프로시저가 뒤에 보낸 답까지 모두 읽었다 */
    int           paramCount = 0;
    std::vector<std::string>   paramVals;   /* 텍스트 또는 바이너리 바이트 */
    std::vector<unsigned long> paramLens;   /* 바이트 길이 */
    std::vector<unsigned char> paramNull;   /* 1=NULL */
    std::vector<unsigned char> paramIsBlob; /* 1=BLOB(바이너리), 0=텍스트 */
    std::vector<unsigned char> paramNumber; /* 0=숫자 아님, PARAM_DECIMAL=paramVals 의 글자, PARAM_DOUBLE=paramDbls */
    std::vector<double>        paramDbls;
};

/* ---- Utility functions (lumimysql_util.cpp) ---- */

std::wstring Utf8ToWide(const char* AStr);
std::wstring Utf8ToWide(const char* AStr, int ALen);
std::string  WideToUtf8(const wchar_t* AStr);
std::wstring JsonEscape(const std::wstring& AStr);

void SetError(MySQLDB* ADB, int ACode, const char* AMsg);
void SetError(MySQLDB* ADB, int ACode, const wchar_t* AMsg);
void SetErrorFromConn(MySQLDB* ADB, MYSQL* AConn);
/* 연결의 읽기·쓰기 제한 시간을 바꾼다(ATimeoutMs 0 = 제한 없음). 열려 있는 연결에도 바로 듣는다. */
void ApplyCommandTimeout(MYSQL* AConn, int ATimeoutMs);
void SetErrorFromStmt(MySQLDB* ADB, MYSQL_STMT* AStmt);

int CopyToBuffer(const std::wstring& ASrc, wchar_t* ABuf, int ABufLen);

/* ---- URI parsing (lumimysql_util.cpp) ---- */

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

/* ---- TLS (lumimysql.cpp) ---- */

bool ResolveTlsMode(const std::map<std::string, std::string>& AOptions, int& AMode, std::string& AError);

/* ---- Metadata functions (lumimysql_meta.cpp) ---- */

std::wstring MetaGetTables(MySQLDB* ADB);
std::wstring MetaGetColumns(MySQLDB* ADB, const wchar_t* ATable);
std::wstring MetaGetIndexes(MySQLDB* ADB, const wchar_t* ATable);
std::wstring MetaGetForeignKeys(MySQLDB* ADB, const wchar_t* ATable);
std::wstring MetaGetTriggers(MySQLDB* ADB, const wchar_t* ATable);
std::wstring MetaGetDBInfo(MySQLDB* ADB);
std::wstring MetaGetTableSQL(MySQLDB* ADB, const wchar_t* ATable);
std::wstring MetaGetTableInfo(MySQLDB* ADB, const wchar_t* ATable);

#endif /* LUMI_MYSQL_INTERNAL_H */
