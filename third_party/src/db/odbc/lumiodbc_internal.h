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

/* ---- Internal structures ---- */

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

    std::wstring serverVersion;

    /* Worker statement handle for Cancel support */
    SQLHSTMT     activeStmt;

    /* Server-side info messages (PRINT / RAISERROR severity≤10).
       SQLGetDiagRec class '01000' (general warning) / '01003' (NULL eliminated) /
       SQL Server 'NOCOUNT' messages. 64 항목 ring buffer.
       각 항목 형식: "<state>\t<native>\t<message>". */
    std::vector<std::wstring> infoMessages;
};

struct OdbcStmt {
    SQLHSTMT     hStmt = SQL_NULL_HSTMT;
    OdbcDB*      db = nullptr;

    int           colCount = 0;
    std::wstring* colNames = nullptr;
    std::wstring* colDeclTypes = nullptr;
    SQLSMALLINT*  colSqlTypes = nullptr;

    /* Current row text cache */
    std::wstring* rowTexts = nullptr;
    std::string*  rowBins = nullptr;      /* 바이너리 열의 바이트(글로 받으면 16진 글자가 된다) */
    SQLLEN*       indicators = nullptr;
    bool          colsCached = false;
    bool          rowFetched = false;
    bool          executed = false;

    /* 파라미터 바인딩 — ? 마커가 있으면 deferred 실행.
       Prepare 는 SQLPrepare 만, Bind* 로 값 모은 뒤 첫 Step 에서 SQLBindParameter+SQLExecute. */
    bool          deferred = false;
    int           paramCount = 0;
    std::vector<std::wstring>  paramText;   /* 텍스트 파라미터(wide) */
    std::vector<std::string>   paramBin;    /* 바이너리 파라미터 바이트 */
    std::vector<unsigned char> paramIsBlob; /* 1=바이너리 */
    std::vector<unsigned char> paramIsInt;  /* 1=정수(SQL_BIGINT 로 묶는다) */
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
/* SQLSTATE class '01' (warning) 항목들을 ring buffer (max 64) 에 push.
   PRINT / RAISERROR(severity ≤ 10) / NULL eliminated / general warning 등 수집. */
void CollectInfoMessages(OdbcDB* ADB, SQLSMALLINT AHandleType, SQLHANDLE AHandle);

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
std::wstring BuildOdbcConnStr(const URIParams& AParams);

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
