/**
 * lumisqlite — Internal header (not exposed to consumers)
 */

#ifndef LUMI_SQLITE3_INTERNAL_H
#define LUMI_SQLITE3_INTERNAL_H

#include "sqlite3.h"
#include "sqlite3mc.h"
#include "lumisqlite.h"
#include <string>

/* lumisqlite3mc.c */
extern "C" int lumi_sqlite3_is_encrypted(sqlite3* db);
extern "C" int lumi_sqlite3_copy_key(sqlite3* pFrom, sqlite3* pTo);
extern "C" int lumi_sqlite3_key_fits(sqlite3* db);

#include <mutex>
#include <vector>

/* ── User function registration data ── */
struct UserFuncData {
    TSQLiteScalarFunc   scalarFunc;
    TSQLiteAggStepFunc  stepFunc;
    TSQLiteAggFinalFunc finalFunc;
    void*               userData;
};

/* ── Collation registration data ── */
struct UserCollData {
    TSQLiteCollationFunc func;
    void*                userData;
};

/* ── Virtual table(vtab) 테이블별 등록 상태 ── */
/* SQLiteDB::vtabs 레지스트리에 보관되며, lumisqlite_vtab.cpp 의 "sc_dataset"
   모듈 xCreate/xConnect 가 CREATE VIRTUAL TABLE 의 키 인자로 이 목록을 조회한다. */
struct SCVTabState {
    std::wstring       tableName;     // 가상 테이블 이름(= 조회 키)
    std::wstring       columnDecls;   // "name TYPE, ..." (declare_vtab 스키마)
    void*              ctx;
    TSCVTabRowCountFn  rowCountFn;
    TSCVTabGetCellFn   getCellFn;
};

/* ── Internal DB structure ── */
struct SQLiteDB {
    sqlite3*     primary;       // UI thread (metadata, PRAGMA)
    sqlite3*     meta;        // Worker thread (query, export)
    std::wstring filePath;
    std::string  password;      // 마지막으로 받은 열쇠 글. salt 가 다른 옛 백업을 되돌릴 때만 쓴다
    std::wstring lastError;
    int          lastErrorCode;
    bool         readOnly;

    // primary/meta 두 연결이 서로 다른 스레드에서 각자 SetError* 로
    // lastError/lastErrorCode 를 쓰고, UI 스레드가 GetErrorMessage 로 읽는다.
    // 무락 접근 시 std::wstring 재할당 도중 c_str() 이 dangling → 레이스+UAF.
    // 아래 뮤텍스로 lastError/lastErrorCode 접근을 전부 직렬화한다.
    std::mutex   errMutex;

    // Progress callback
    TSQLiteProgressCallback progressCb;
    void*                   progressUserData;

    // Busy callback
    TSQLiteBusyCallback busyCb;
    void*               busyUserData;

    // Update hook
    TSQLiteUpdateCallback updateCb;
    void*                 updateUserData;

    // Commit hook
    TSQLiteCommitCallback commitCb;
    void*                 commitUserData;

    // Rollback hook
    TSQLiteRollbackCallback rollbackCb;
    void*                   rollbackUserData;

    // Registered user functions (prevent premature free)
    std::vector<UserFuncData*> userFuncs;

    // Registered collations (prevent premature free)
    std::vector<UserCollData*> userColls;

    // Virtual table(vtab) 등록 상태 레지스트리 — LumiSqlite_RegisterVTab/UnregisterVTab
    // 이 목록을 채우고, "sc_dataset" 모듈 콜백이 키로 조회한다.
    std::vector<SCVTabState*> vtabs;
    std::mutex                vtabMutex;
    // "sc_dataset" 모듈은 연결당 1회만 create_module 호출(중복 등록 방지)
    bool vtabModulePrimary = false;
    bool vtabModuleWorker = false;

    ~SQLiteDB() {
        for (auto* p : userFuncs) delete p;
        for (auto* p : userColls) delete p;
        for (auto* p : vtabs) delete p;
    }
};

/* 주의: meta(worker) 연결은 LumiSqlite_OPEN_META 로 열었을 때만 만들어진다(2026-08 변경).
   그 플래그 없이 연 DB 에서 meta 를 그대로 쓰면 nullptr 이 sqlite3_* 로 들어가
   SQLITE_MISUSE 가 되거나(조용히 0 행) 그대로 죽는다 — 실측: 앱의 SQL 레퍼런스
   카탈로그가 통째로 비었고 prepare 에서 AV 가 났다.
   호출부가 "worker 가 없으면 primary 로 폴백" 을 기대하므로 여기 한 곳에서 보장한다. */
inline sqlite3* MetaOrPrimary(SQLiteDB* ADB)
{
    if (!ADB)
        return nullptr;
    return ADB->meta ? ADB->meta : ADB->primary;
}

/* ── Internal statement structure ── */
struct SQLiteStmt {
    sqlite3_stmt* stmt;
    SQLiteDB*     db;

    // Cached column names (wchar_t)
    std::wstring* colNames;
    std::wstring* colDeclTypes;
    int           colCount;
    bool          colsCached;

    // Cached bind param names
    std::wstring* paramNames;
    int           paramCount;
    bool          paramsCached;

    SQLiteStmt() : stmt(nullptr), db(nullptr),
                   colNames(nullptr), colDeclTypes(nullptr), colCount(0), colsCached(false),
                   paramNames(nullptr), paramCount(0), paramsCached(false) {}

    ~SQLiteStmt() {
        delete[] colNames;
        delete[] colDeclTypes;
        delete[] paramNames;
    }
};

/* ── Utility functions (lumisqlite_util.cpp) ── */

// UTF-8 to UTF-16
std::wstring Utf8ToWide(const char* AUtf8);

// UTF-16 to UTF-8
std::string WideToUtf8(const wchar_t* AWide);

// Copy wstring to caller buffer. Returns actual length (excl. null).
int CopyToBuffer(const std::wstring& ASrc, wchar_t* ABuf, int ABufLen);

// Set last error on DB (모두 errMutex 하에서 lastError/lastErrorCode 갱신)
void SetError(SQLiteDB* ADB, int ACode, const char* AMsg);
void SetError(SQLiteDB* ADB, int ACode, const wchar_t* AMsg);
void SetErrorFromDB(SQLiteDB* ADB, sqlite3* AConn);

// 에러 상태 초기화(성공 경로에서 lastError 를 락 하에 클리어)
void ClearError(SQLiteDB* ADB);

// 락 하에 lastError 를 스레드-로컬 고정 버퍼로 복사해 반환(c_str 내부포인터 UAF 방지)
const wchar_t* CopyErrorMessage(SQLiteDB* ADB);

// 락 하에 lastErrorCode 읽기
int GetErrorCodeSafe(SQLiteDB* ADB);

// Simple JSON builder helpers
std::wstring JsonEscape(const std::wstring& AStr);

/* ── Metadata functions (lumisqlite_meta.cpp) ── */

std::wstring MetaGetTables(SQLiteDB* ADB);
std::wstring MetaGetColumns(SQLiteDB* ADB, const wchar_t* ATable);
std::wstring MetaGetIndexes(SQLiteDB* ADB, const wchar_t* ATable);
std::wstring MetaGetForeignKeys(SQLiteDB* ADB, const wchar_t* ATable);
std::wstring MetaGetTriggers(SQLiteDB* ADB, const wchar_t* ATable);
std::wstring MetaGetDBInfo(SQLiteDB* ADB);
std::wstring MetaGetTableSQL(SQLiteDB* ADB, const wchar_t* ATable);
std::wstring MetaGetTableInfo(SQLiteDB* ADB, const wchar_t* ATable);

/* Comment / Metadata */
bool         MetaCommentExists(SQLiteDB* ADB);
int          MetaCommentEnsure(SQLiteDB* ADB);
int          MetaCommentSet(SQLiteDB* ADB, const wchar_t* AType, const wchar_t* AName,
                            const wchar_t* ASubName, const wchar_t* AComment);
std::wstring MetaCommentGet(SQLiteDB* ADB, const wchar_t* AType,
                            const wchar_t* AName, const wchar_t* ASubName);
std::wstring MetaCommentList(SQLiteDB* ADB, const wchar_t* AType, const wchar_t* AName);

#endif /* LUMI_SQLITE3_INTERNAL_H */
