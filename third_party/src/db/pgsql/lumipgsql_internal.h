/**
 * lumipgsql_internal.h - Internal structures and helpers
 */
#ifndef LUMI_PGSQL_INTERNAL_H
#define LUMI_PGSQL_INTERNAL_H

#include <libpq-fe.h>
#include <string>
#include <map>
#include <vector>
#include <mutex>

/* ---- Internal structures ---- */

struct PgDB {
    PGconn*      primary;        /* UI thread: metadata, information_schema */
    PGconn*      worker;         /* Worker thread: user queries */

    std::wstring host;
    int          port;
    std::wstring user;
    std::wstring database;

    std::wstring lastError;
    int          lastErrorCode;
    std::wstring lastSqlState;   /* PG_DIAG_SQLSTATE (5자 ASCII) — 결과 기반 에러에만 채움 */

    std::wstring serverVersion;

    int64_t      lastAffectedRows;
    bool         inTransaction;

    /* 명령 하나의 답을 기다리는 최대 시간(ms). 0 = 제한 없음(libpq 의 막는 호출을 그대로 쓴다).
     * broken: 그 시간을 넘긴 연결 — 서버가 답하지 않으므로 이후의 모든 호출이 바로 오류로 끝난다. */
    int          commandTimeoutMs = 0;
    bool         broken = false;

    /* Server-side notice buffer — populated by NoticeReceiver callback.
     * 각 항목 형식: "severity\tsqlstate\tmessage". 64 개 초과 시 오래된 것부터 폐기.
     * NoticeReceiver 는 worker/primary 처리 스레드에서, Drain/Count 는 UI 스레드에서
     * 접근하므로 mutex 로 보호한다(동시 push_back/clear 는 UB). */
    std::vector<std::wstring> notices;
    std::mutex                noticesMutex;
};

struct PgStmt {
    PGresult*     currentResult = nullptr;   /* Current row's result (single-row mode) */
    PGresult*     pendingResult = nullptr;   /* Buffered first row from Prepare */
    PgDB*         db = nullptr;

    int           colCount = 0;
    bool          done = false;              /* No more rows to fetch */

    std::wstring* colNames = nullptr;
    std::wstring* colDeclTypes = nullptr;
    int*          colTypeOids = nullptr;     /* PostgreSQL OID per column */

    /* Current row text cache (for ColumnText etc.) */
    std::wstring* rowTexts = nullptr;
    int*          rowBlobSizes = nullptr;
    char**        rowBlobs = nullptr;
    bool          rowFetched = false;

    /* 파라미터 바인딩 — SQL 에 $N 플레이스홀더가 있으면 deferred 실행.
       Prepare 시점엔 실행하지 않고 Bind* 로 값을 모은 뒤 첫 Step 에서 PQsendQueryParams 로 실행. */
    bool          deferred = false;   /* $N 파라미터 보유 → 첫 Step 에서 실행 */
    bool          executed = false;   /* deferred 실행 완료 */
    std::string   sqlUtf8;            /* deferred 실행용 원본 SQL */
    int           paramCount = 0;     /* $N 최댓값 */
    std::vector<std::string>   paramVals;  /* 텍스트 또는 바이너리 바이트 */
    std::vector<int>           paramLens;  /* 바이너리 길이 (텍스트는 0) */
    std::vector<int>           paramFmts;  /* 0=텍스트, 1=바이너리 */
    std::vector<unsigned char> paramNull;  /* 1=NULL */
    std::vector<unsigned int>  paramTypes; /* 타입 OID, 0=서버가 문맥에서 정한다 */
};

/* ---- Utility functions (lumipgsql_util.cpp) ---- */

std::wstring Utf8ToWide(const char* AStr);
std::wstring Utf8ToWide(const char* AStr, int ALen);
std::string  WideToUtf8(const wchar_t* AStr);
std::wstring JsonEscape(const std::wstring& AStr);

void SetError(PgDB* ADB, int ACode, const char* AMsg);
void SetError(PgDB* ADB, int ACode, const wchar_t* AMsg);
void SetErrorFromConn(PgDB* ADB, PGconn* AConn);
void SetErrorFromResult(PgDB* ADB, PGresult* ARes);

/* ---- Command timeout (lumipgsql_util.cpp) ----
 * libpq 의 PQexec / PQgetResult / PQsendQuery 는 서버가 답할 때까지 끝없이 기다린다. 아래는 같은 일을 하되
 * commandTimeoutMs 동안 서버에서 아무것도 오지 않으면 연결을 broken 으로 표시하고 돌아온다(nullptr / 0).
 * commandTimeoutMs 가 0 이면 libpq 의 원래 함수를 그대로 부른다. */
PGresult* PgExec(PgDB* ADB, PGconn* AConn, const char* ASQL);
PGresult* PgGetResult(PgDB* ADB, PGconn* AConn);
int PgSendQuery(PgDB* ADB, PGconn* AConn, const char* ASQL);
int PgSendQueryParams(PgDB* ADB, PGconn* AConn, const char* ASQL, int ANParams,
    const unsigned int* ATypes, const char* const* AVals, const int* ALens, const int* AFmts);
/* 이름 없는 문을 준비만 하고 / 그 문의 파라미터를 묻는다(실행하지 않는다). PgExec 처럼 결과를 다 받고 돌려준다. */
PGresult* PgPrepareUnnamed(PgDB* ADB, PGconn* AConn, const char* ASQL, int ANParams, const unsigned int* ATypes);
PGresult* PgDescribeUnnamed(PgDB* ADB, PGconn* AConn);
int PgPutCopyData(PgDB* ADB, PGconn* AConn, const char* AData, int ALen);
int PgPutCopyEnd(PgDB* ADB, PGconn* AConn, const char* AErrorMsg);
void SetBrokenError(PgDB* ADB);

int CopyToBuffer(const std::wstring& ASrc, wchar_t* ABuf, int ABufLen);

std::string PgEscapeLiteral(PGconn* AConn, const std::string& AStr);

/* ---- URI parsing (lumipgsql_util.cpp) ---- */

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

/* ---- Metadata functions (lumipgsql_meta.cpp) ---- */

std::wstring MetaGetTables(PgDB* ADB);
std::wstring MetaGetColumns(PgDB* ADB, const wchar_t* ATable);
std::wstring MetaGetIndexes(PgDB* ADB, const wchar_t* ATable);
std::wstring MetaGetForeignKeys(PgDB* ADB, const wchar_t* ATable);
std::wstring MetaGetTriggers(PgDB* ADB, const wchar_t* ATable);
std::wstring MetaGetDBInfo(PgDB* ADB);
std::wstring MetaGetTableSQL(PgDB* ADB, const wchar_t* ATable);
std::wstring MetaGetTableInfo(PgDB* ADB, const wchar_t* ATable);

#endif /* LUMI_PGSQL_INTERNAL_H */
