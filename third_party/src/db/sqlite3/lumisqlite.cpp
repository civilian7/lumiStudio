/**
 * lumisqlite.dll — Core implementation
 *
 * Lifecycle, Query Execution, Parameter Binding, Transaction,
 * PRAGMA, Extension, Callback, Script Execution
 */

#include "lumisqlite_internal.h"
#include "sqlite3recover.h"
#include "sqlite-vec.h"
#include <windows.h>
#include <atomic>
#include <memory>

/* FTS5 "icu" 토크나이저 등록 진입점(fts5_icu.c, C 링크) */
extern "C" int sqlite3_fts5icu_init(sqlite3*, char**, const sqlite3_api_routines*);

/* FTS5 "mecab" 토크나이저 등록 진입점(fts5_mecab.cpp, 한국어 형태소).
   번들 libmecab_static.a 가 x64 전용이라 32비트 빌드에서는 LUMI_NO_MECAB 로 제외(ICU 토크나이저는 유지). */
#ifndef LUMI_NO_MECAB
extern "C" int sqlite3_fts5mecab_init(sqlite3*, char**, const sqlite3_api_routines*);
#endif

/* ── DLL version ── */
static const int    LUMI_DLL_VERSION = 1000000;  // 1.0.0
static const wchar_t* LUMI_DLL_VERSION_STR = L"1.0.0";

/* ── DLL Entry Point ── */
BOOL APIENTRY DllMain(HMODULE, DWORD AReason, LPVOID AReserved)
{
    if (AReason == DLL_PROCESS_ATTACH)
    {
        // sqlite-vec(vec0 가상 테이블 + vec_* 함수)을 모든 신규 연결에 자동 등록
        sqlite3_auto_extension((void(*)(void))sqlite3_vec_init);
        /* 주의: FTS5 토크나이저(icu/mecab)는 auto-extension 으로 걸지 않는다.
           등록 함수는 fts5_api 를 얻으려고 "SELECT fts5(?1)" 을 prepare 하는데,
           prepare 는 스키마를 읽는다. auto-extension 은 sqlite3_open_v2 <b>안에서</b>
           돌므로 아직 키를 줄 기회가 없고, 암호화 DB 에서는 그 prepare 가
           SQLITE_NOTADB 로 실패한다. openDatabase 는 끝에서 sqlite3_errcode(db) 를
           그대로 반환하므로 <b>열기 자체가 NOTADB 로 실패</b>한다 — 키·cipher·URI 를
           무엇으로 줘도 마찬가지다(암호화 DB 를 아예 못 여는 원인이었다).
           대신 RegisterConnectionExtensions 로 열기 직후와 키 설정 직후에 등록한다. */
        sqlite3_initialize();
    }
    else if (AReason == DLL_PROCESS_DETACH)
    {
        // AReserved != NULL → 프로세스 종료 중. 이때 다른 스레드는 이미 강제
        // 종료됐고 CRT/힙이 정리 중이라 sqlite3_shutdown() 이 뮤텍스 파괴/힙
        // 접근에서 교착·AV 를 일으킬 수 있으므로 no-op. NULL(FreeLibrary 언로드)
        // 일 때만 정상 정리한다.
        if (AReserved == nullptr)
            sqlite3_shutdown();
    }

    return TRUE;
}

#ifndef _WIN32
/* dlclose 때 하는 일은 없다: 프로세스가 끝나는 것과 구별할 수 없다. */
__attribute__((constructor)) static void AttachLibrary()
{
    DllMain(nullptr, DLL_PROCESS_ATTACH, nullptr);
}
#endif

/* ══════════════════════════════════════════════════════════════════
   Helper: open a single sqlite3 connection
   ══════════════════════════════════════════════════════════════════ */

static int OpenConnection(const char* APath, int AFlags, sqlite3** AOut)
{
    int LFlags = 0;

    if (AFlags & LumiSqlite_OPEN_READONLY)
        LFlags = SQLITE_OPEN_READONLY;
    else if (AFlags & LumiSqlite_OPEN_CREATE)
        LFlags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE;
    else
        LFlags = SQLITE_OPEN_READWRITE;

    /* per-connection 직렬화 뮤텍스. primary/meta 는 별개 연결이라 평소엔
       UI/백그라운드가 병렬로 돌지만, meta 연결은 백그라운드 SyncSchemaCache
       스레드와 UI 스레드의 메타데이터 호출(MCP get_schema 등)이 함께 쓴다.
       NOMUTEX(THREADSAFE=2 기본)이면 한 연결의 동시 접근이 SQLite 내부를
       손상시켜 비결정적 AV(문자열을 포인터로 역참조) 발생 — FULLMUTEX 로
       동일 연결 접근을 SQLite 가 직렬화하게 한다. 서로 다른 연결은 각자
       뮤텍스라 병렬성 유지. */
    LFlags |= SQLITE_OPEN_FULLMUTEX;

    /* URI 허용 — 암호화 DB 는 열기 전에 키를 알아야 한다.

       ⚠️ 암호화된 파일을 평범한 경로로 열면 sqlite3_open_v2 가 SQLITE_NOTADB(26) 로
          실패한다. 헤더 복호화가 open 단계에서 일어나기 때문이다. 즉 "열고 나서
          LumiSqlite_Key 를 부른다" 는 순서가 성립하지 않는다.
          호출자는 file:...?key=... 형태의 URI 로 열어야 하며, 그 처리는
          sqlite3mcConfigureFromUri 가 맡는다.
          파일명에 '?' 를 쓸 수 없는 Windows 에서는 일반 경로와 충돌하지 않는다. */
    LFlags |= SQLITE_OPEN_URI;

    return sqlite3_open_v2(APath, AOut, LFlags, nullptr);
}

static const int BUSY_TIMEOUT_MS = 5000;

/* main 파일의 처음 16바이트(평문의 머리말, 암호화 파일의 salt). 빈 파일이면 빈 글, 파일이 없거나(:memory:) 못 읽으면
   AOutRead 가 false. */
static std::string ReadFileStart(sqlite3* ADB, bool* AOutRead = nullptr)
{
    if (AOutRead)
        *AOutRead = false;

    const char* LName = sqlite3_db_filename(ADB, "main");
    if (!LName || !LName[0])
        return std::string();

    std::wstring LPath = Utf8ToWide(LName);
    HANDLE LFile = CreateFileW(LPath.c_str(), GENERIC_READ,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (LFile == INVALID_HANDLE_VALUE)
        return std::string();

    char LStart[16];
    DWORD LRead = 0;
    BOOL LDone = ReadFile(LFile, LStart, sizeof(LStart), &LRead, nullptr);
    CloseHandle(LFile);
    if (!LDone)
        return std::string();

    if (AOutRead)
        *AOutRead = true;
    return std::string(LStart, LRead);
}

/* 이 열쇠로 읽히지 않는가(틀린 열쇠, 평문 파일, 낡은 salt). 잠겨서 모르면 아니라고 답한다. */
static bool IsUnreadable(sqlite3* ADB)
{
    return sqlite3_exec(ADB, "SELECT count(*) FROM sqlite_master", nullptr, nullptr, nullptr) == SQLITE_NOTADB;
}

/* 열쇠를 건 연결의 파일이 사실은 평문인가: 머리말이 평문이고, 이 열쇠로 읽히지 않는다.
   (머리말만 평문으로 두는 cipher 설정이 있어 머리말만 보고 정하지 않는다.) */
static bool HasPlainStart(sqlite3* ADB)
{
    return ReadFileStart(ADB) == std::string("SQLite format 3", 16);
}

static bool IsPlainFile(sqlite3* ADB)
{
    return HasPlainStart(ADB) && IsUnreadable(ADB);
}

/* 경로에 열쇠가 있는가(file:...?key= 또는 hexkey=) */
static bool HasKeyInPath(sqlite3* ADB)
{
    const char* LName = sqlite3_db_filename(ADB, "main");
    if (!LName)
        return false;

    for (const char* LParam : { "key", "hexkey" })
    {
        const char* LValue = sqlite3_uri_parameter(LName, LParam);
        if (LValue && LValue[0])
            return true;
    }
    return false;
}

/* 열쇠를 건 연결의 파일이 비어 있으면 암호화된 첫 쪽을 써서 파일을 만든다.

   salt 는 파일의 첫 16바이트다. 빈 파일에 열쇠를 건 연결은 저마다 새 salt 를 뽑으므로, 파일을 바로 만들지 않으면
   함께 연 다른 연결(풀)은 먼저 쓴 쪽의 파일을 끝내 읽지 못한다. 쓰기 잠금 아래에서 만들며, 그 사이에 다른
   연결이 만들었으면 SQLITE_NOTADB 다. */
static int StartEncryptedFile(sqlite3* ADB)
{
    bool LRead = false;
    if (sqlite3_db_readonly(ADB, "main") != 0 || !ReadFileStart(ADB, &LRead).empty() || !LRead)
        return SQLITE_OK;

    int LRC = sqlite3_exec(ADB, "BEGIN IMMEDIATE", nullptr, nullptr, nullptr);
    if (LRC == SQLITE_OK)
    {
        LRC = sqlite3_exec(ADB, "COMMIT", nullptr, nullptr, nullptr);
        if (LRC != SQLITE_OK)
            sqlite3_exec(ADB, "ROLLBACK", nullptr, nullptr, nullptr);
    }
    return LRC;
}

/* 열쇠를 걸고(AApplyKey), 빈 파일이면 만든다. 열쇠는 거는 순간의 파일에서 salt 를 읽는다: 그 사이에 다른 연결이
   파일을 만들고 있었으면 salt 가 낡아 옳은 열쇠로도 읽히지 않으므로 다시 건다. 파일이 그대로인데 읽히지 않으면
   열쇠가 틀렸거나 평문이다 — 여기서는 오류가 아니다. */
template <typename TApplyKey>
static int KeyAndStart(sqlite3*& ADB, TApplyKey AApplyKey)
{
    int LRC = SQLITE_OK;
    for (int I = 0; I < 5; I++)
    {
        std::string LBefore = ReadFileStart(ADB);
        LRC = AApplyKey();
        if (LRC != SQLITE_OK)
            return LRC;

        sqlite3_busy_timeout(ADB, BUSY_TIMEOUT_MS);
        LRC = StartEncryptedFile(ADB);
        if (LRC != SQLITE_OK && LRC != SQLITE_NOTADB)
            return LRC;
        if (!IsUnreadable(ADB) || (!LBefore.empty() && ReadFileStart(ADB) == LBefore))
            return SQLITE_OK;
    }
    return LRC;
}

/* SQLite 는 큰 정렬, 임시 테이블, VACUUM 의 사본을 임시 폴더의 파일로 내리고, 그 파일은 암호화되지 않는다. 열쇠가 있는
   연결은 그것을 메모리에 둔다. */
static void KeepTempInMemory(sqlite3* ADB)
{
    sqlite3_exec(ADB, "PRAGMA temp_store=MEMORY", nullptr, nullptr, nullptr);
}

/* FTS5 토크나이저를 이 연결에 등록한다.

   실패는 무시한다 — 암호화 DB 는 키를 주기 전이라 실패하는 것이 정상이고,
   LumiSqlite_Key 가 키를 건 뒤 다시 부른다. 실패가 연결에 남긴 오류 코드는 이후 첫
   정상 호출이 덮으므로 호출자에게 새어 나가지 않는다. */
static void RegisterConnectionExtensions(sqlite3* ADB)
{
    if (!ADB)
        return;

#ifndef LUMI_NO_ICU
    sqlite3_fts5icu_init(ADB, nullptr, nullptr);
#endif
#ifndef LUMI_NO_MECAB
    sqlite3_fts5mecab_init(ADB, nullptr, nullptr);
#endif
}

/* ══════════════════════════════════════════════════════════════════
   Progress callback bridge
   ══════════════════════════════════════════════════════════════════ */

static int ProgressBridge(void* AUserData)
{
    auto* LDB = static_cast<SQLiteDB*>(AUserData);
    if (LDB && LDB->progressCb)
        return LDB->progressCb(LDB->progressUserData);
    return 0;
}

/* ══════════════════════════════════════════════════════════════════
   Busy callback bridge
   ══════════════════════════════════════════════════════════════════ */

static int BusyBridge(void* AUserData, int ARetryCount)
{
    auto* LDB = static_cast<SQLiteDB*>(AUserData);
    if (LDB && LDB->busyCb)
        return LDB->busyCb(LDB->busyUserData, ARetryCount);
    return 0;
}

/* ══════════════════════════════════════════════════════════════════
   API — Lifecycle
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_Open(const wchar_t* AFilePath, int AFlags, HSQLiteDB* AOutDB)
{
    if (!AFilePath || !AOutDB)
        return LumiSqlite_MISUSE;

    *AOutDB = nullptr;

    std::string LPath = WideToUtf8(AFilePath);
    auto* LDB = new SQLiteDB();
    LDB->filePath = AFilePath;
    LDB->readOnly = (AFlags & LumiSqlite_OPEN_READONLY) != 0;
    LDB->lastErrorCode = LumiSqlite_OK;
    LDB->progressCb = nullptr;
    LDB->progressUserData = nullptr;
    LDB->busyCb = nullptr;
    LDB->busyUserData = nullptr;
    LDB->updateCb = nullptr;
    LDB->updateUserData = nullptr;
    LDB->commitCb = nullptr;
    LDB->commitUserData = nullptr;
    LDB->rollbackCb = nullptr;
    LDB->rollbackUserData = nullptr;

    /* Primary connection (UI thread) */
    int LRC = OpenConnection(LPath.c_str(), AFlags, &LDB->primary);

    /* 열쇠가 있는 연결은 열쇠가 걸리기 전에 파일에 아무것도 쓰지 않는다: 새 파일에 WAL 을 켜면 평문 머리말이
       남고 뒤에 건 열쇠와 맞지 않는다. 열쇠는 경로(file:...?key=)로 이미 걸렸거나, LumiSqlite_OPEN_KEY 로
       알린 대로 곧 LumiSqlite_Key 로 온다. */
    bool LKeyInPath = false;
    if (LRC == SQLITE_OK)
    {
        LKeyInPath = HasKeyInPath(LDB->primary);
        if (LKeyInPath)
        {
            LRC = KeyAndStart(LDB->primary, [&]() {
                sqlite3_close(LDB->primary);
                LDB->primary = nullptr;
                return OpenConnection(LPath.c_str(), AFlags, &LDB->primary);
            });
            if (LRC == SQLITE_OK && IsPlainFile(LDB->primary))
                LRC = SQLITE_NOTADB;
            if (LRC == SQLITE_OK)
            {
                const char* LValue = sqlite3_uri_parameter(sqlite3_db_filename(LDB->primary, "main"), "key");
                LDB->password = LValue ? LValue : "";
                KeepTempInMemory(LDB->primary);
            }
        }
    }

    if (LRC != SQLITE_OK)
    {
        SetError(LDB, LRC, LDB->primary ? sqlite3_errmsg(LDB->primary) : "Failed to open database");
        if (LDB->primary)
            sqlite3_close(LDB->primary);
        int LErr = LDB->lastErrorCode;
        delete LDB;
        return LErr;
    }

    /* Meta connection (background thread) — 요청한 경우에만 연다.

       ⚠️ 기본은 연결 한 벌이다. meta 는 쿼리 브라우저(DataChat)처럼 UI 스레드와
          백그라운드 메타데이터 조회가 동시에 도는 앱에서만 필요하다.
          일반 앱까지 두 벌을 열면
            · 암호화 DB 에서 두 연결의 키 적용 순서가 어긋나 재열기가 깨지고,
            · 쓰지도 않는 두 번째 연결이 파일 핸들과 캐시를 낭비한다.
          meta 가 없으면 GetWorkerHandle 이 primary 로 폴백하므로 기능은 그대로다. */
    if (AFlags & LumiSqlite_OPEN_META)
    {
        LRC = OpenConnection(LPath.c_str(), AFlags, &LDB->meta);
        if (LRC != SQLITE_OK)
        {
            SetError(LDB, LRC, LDB->meta ? sqlite3_errmsg(LDB->meta) : "Failed to open meta connection");
            if (LDB->meta)
                sqlite3_close(LDB->meta);
            sqlite3_close(LDB->primary);
            int LErr = LDB->lastErrorCode;
            delete LDB;
            return LErr;
        }
        if (LKeyInPath)
            KeepTempInMemory(LDB->meta);
    }

    /* Default busy timeout (5 seconds) */
    sqlite3_busy_timeout(LDB->primary, BUSY_TIMEOUT_MS);
    if (LDB->meta)
        sqlite3_busy_timeout(LDB->meta, BUSY_TIMEOUT_MS);

    /* 평문 DB 는 여기서 토크나이저가 붙는다. 열쇠가 뒤따르면 LumiSqlite_Key 가 열쇠를 건 뒤 등록한다 —
       그 전에 등록하면 빈 스키마가 읽혀 남는다. */
    if (!(AFlags & LumiSqlite_OPEN_KEY))
    {
        RegisterConnectionExtensions(LDB->primary);
        if (LDB->meta)
            RegisterConnectionExtensions(LDB->meta);
    }

    /* WAL mode if requested.
       열쇠가 있는 연결은 journal_mode 를 정하지 않는다: 있는 파일은 제 방식 그대로, 새 파일은 rekey 로 암호화한
       파일(WAL 에서는 rekey 가 안 된다)과 같은 delete 다. 파일 하나만 복사해 백업하는 앱이 최근 내용을
       빠뜨리지 않는다. WAL 이 필요하면 앱이 PRAGMA journal_mode=WAL 을 실행한다(파일에 남는다). */
    if ((AFlags & LumiSqlite_OPEN_WAL) && !(AFlags & LumiSqlite_OPEN_KEY) && !LKeyInPath)
    {
        sqlite3_exec(LDB->primary, "PRAGMA journal_mode=WAL", nullptr, nullptr, nullptr);
        if (LDB->meta)
            sqlite3_exec(LDB->meta, "PRAGMA journal_mode=WAL", nullptr, nullptr, nullptr);
    }

    *AOutDB = static_cast<HSQLiteDB>(LDB);
    return LumiSqlite_OK;
}

int __stdcall LumiSqlite_Close(HSQLiteDB ADB)
{
    if (!ADB)
        return LumiSqlite_MISUSE;

    auto* LDB = static_cast<SQLiteDB*>(ADB);

    if (LDB->meta)
        sqlite3_close_v2(LDB->meta);
    if (LDB->primary)
        sqlite3_close_v2(LDB->primary);

    delete LDB;
    return LumiSqlite_OK;
}

const wchar_t* __stdcall LumiSqlite_GetErrorMessage(HSQLiteDB ADB)
{
    if (!ADB) return L"";
    // 락 하 스레드-로컬 버퍼 복사본 반환 — 다른 스레드의 SetError 재할당과 무관
    return CopyErrorMessage(static_cast<SQLiteDB*>(ADB));
}

int __stdcall LumiSqlite_GetErrorCode(HSQLiteDB ADB)
{
    if (!ADB) return LumiSqlite_MISUSE;
    return GetErrorCodeSafe(static_cast<SQLiteDB*>(ADB));
}

int __stdcall LumiSqlite_Version(void)
{
    return LUMI_DLL_VERSION;
}

const wchar_t* __stdcall LumiSqlite_VersionString(void)
{
    return LUMI_DLL_VERSION_STR;
}

/* SQLite engine version (sqlite3_libversion, e.g. "3.53.1"). The wrapper
   DLL version (LumiSqlite_VersionString) is unrelated — the host's dialect
   version policy must compare against the engine version. */
const wchar_t* __stdcall LumiSqlite_SQLiteVersionString(void)
{
    static wchar_t buf[32] = { 0 };
    if (buf[0] == 0)
    {
        const char* v = sqlite3_libversion();   /* ASCII, e.g. "3.53.1" */
        MultiByteToWideChar(CP_UTF8, 0, v, -1, buf, 32);
    }
    return buf;
}

/* ══════════════════════════════════════════════════════════════════
   API — Query Execution (simple)
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_Execute(HSQLiteDB ADB, const wchar_t* ASQL)
{
    if (!ADB || !ASQL)
        return LumiSqlite_MISUSE;

    auto* LDB = static_cast<SQLiteDB*>(ADB);
    std::string LSql = WideToUtf8(ASQL);

    char* LErr = nullptr;
    int LRC = sqlite3_exec(LDB->primary, LSql.c_str(), nullptr, nullptr, &LErr);

    if (LRC != SQLITE_OK)
    {
        SetError(LDB, LRC, LErr ? LErr : sqlite3_errmsg(LDB->primary));
        if (LErr)
            sqlite3_free(LErr);
        return LRC;
    }

    if (LErr)
        sqlite3_free(LErr);

    ClearError(LDB);
    return LumiSqlite_OK;
}

int __stdcall LumiSqlite_Changes(HSQLiteDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    return sqlite3_changes(LDB->primary);
}

int64_t __stdcall LumiSqlite_TotalChanges(HSQLiteDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    return sqlite3_total_changes64(LDB->primary);
}

int64_t __stdcall LumiSqlite_LastInsertRowId(HSQLiteDB ADB)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    return sqlite3_last_insert_rowid(LDB->primary);
}

/* ══════════════════════════════════════════════════════════════════
   API — Prepared Statement
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_Prepare(HSQLiteDB ADB, const wchar_t* ASQL,
                             HSQLiteStmt* AOutStmt, const wchar_t** AOutTail)
{
    if (!ADB || !ASQL || !AOutStmt)
        return LumiSqlite_MISUSE;

    *AOutStmt = nullptr;
    if (AOutTail)
        *AOutTail = nullptr;

    auto* LDB = static_cast<SQLiteDB*>(ADB);

    /* sqlite3_prepare16_v2 works with UTF-16 directly */
    sqlite3_stmt* LStmt = nullptr;
    const void* LTail = nullptr;
    int LByteLen = static_cast<int>(wcslen(ASQL) * sizeof(wchar_t));

    int LRC = sqlite3_prepare16_v2(MetaOrPrimary(LDB), ASQL, LByteLen, &LStmt, &LTail);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, MetaOrPrimary(LDB));
        return LRC;
    }

    if (!LStmt)
    {
        /* Empty or whitespace-only SQL */
        return LumiSqlite_OK;
    }

    auto* LSt = new SQLiteStmt();
    LSt->stmt = LStmt;
    LSt->db = LDB;

    *AOutStmt = static_cast<HSQLiteStmt>(LSt);

    if (AOutTail && LTail)
        *AOutTail = static_cast<const wchar_t*>(LTail);

    ClearError(LDB);
    return LumiSqlite_OK;
}

int __stdcall LumiSqlite_PreparePrimary(HSQLiteDB ADB, const wchar_t* ASQL,
                             HSQLiteStmt* AOutStmt, const wchar_t** AOutTail)
{
    if (!ADB || !ASQL || !AOutStmt)
        return LumiSqlite_MISUSE;

    *AOutStmt = nullptr;
    if (AOutTail)
        *AOutTail = nullptr;

    auto* LDB = static_cast<SQLiteDB*>(ADB);

    sqlite3_stmt* LStmt = nullptr;
    const void* LTail = nullptr;
    int LByteLen = static_cast<int>(wcslen(ASQL) * sizeof(wchar_t));

    int LRC = sqlite3_prepare16_v2(LDB->primary, ASQL, LByteLen, &LStmt, &LTail);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return LRC;
    }

    if (!LStmt)
        return LumiSqlite_OK;

    auto* LSt = new SQLiteStmt();
    LSt->stmt = LStmt;
    LSt->db = LDB;

    *AOutStmt = static_cast<HSQLiteStmt>(LSt);

    if (AOutTail && LTail)
        *AOutTail = static_cast<const wchar_t*>(LTail);

    ClearError(LDB);
    return LumiSqlite_OK;
}

int __stdcall LumiSqlite_Step(HSQLiteStmt AStmt)
{
    if (!AStmt) return LumiSqlite_MISUSE;

    auto* LSt = static_cast<SQLiteStmt*>(AStmt);
    int LRC = sqlite3_step(LSt->stmt);

    if (LRC != SQLITE_ROW && LRC != SQLITE_DONE)
        SetErrorFromDB(LSt->db, sqlite3_db_handle(LSt->stmt));

    return LRC;
}

int __stdcall LumiSqlite_Finalize(HSQLiteStmt AStmt)
{
    if (!AStmt) return LumiSqlite_MISUSE;

    auto* LSt = static_cast<SQLiteStmt*>(AStmt);
    int LRC = sqlite3_finalize(LSt->stmt);
    delete LSt;
    return LRC;
}

int __stdcall LumiSqlite_Reset(HSQLiteStmt AStmt)
{
    if (!AStmt) return LumiSqlite_MISUSE;
    auto* LSt = static_cast<SQLiteStmt*>(AStmt);
    return sqlite3_reset(LSt->stmt);
}

/* ── Column info ── */

int __stdcall LumiSqlite_ColumnCount(HSQLiteStmt AStmt)
{
    if (!AStmt) return 0;
    auto* LSt = static_cast<SQLiteStmt*>(AStmt);
    return sqlite3_column_count(LSt->stmt);
}

static void CacheColumns(SQLiteStmt* ASt)
{
    if (ASt->colsCached)
        return;

    ASt->colCount = sqlite3_column_count(ASt->stmt);
    if (ASt->colCount > 0)
    {
        ASt->colNames = new std::wstring[ASt->colCount];
        ASt->colDeclTypes = new std::wstring[ASt->colCount];

        for (int I = 0; I < ASt->colCount; I++)
        {
            const void* LName = sqlite3_column_name16(ASt->stmt, I);
            if (LName)
                ASt->colNames[I] = static_cast<const wchar_t*>(LName);

            const void* LType = sqlite3_column_decltype16(ASt->stmt, I);
            if (LType)
                ASt->colDeclTypes[I] = static_cast<const wchar_t*>(LType);
        }
    }

    ASt->colsCached = true;
}

const wchar_t* __stdcall LumiSqlite_ColumnName(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    auto* LSt = static_cast<SQLiteStmt*>(AStmt);
    CacheColumns(LSt);
    if (ACol < 0 || ACol >= LSt->colCount) return L"";
    return LSt->colNames[ACol].c_str();
}

int __stdcall LumiSqlite_ColumnType(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return LumiSqlite_NULL;
    auto* LSt = static_cast<SQLiteStmt*>(AStmt);
    return sqlite3_column_type(LSt->stmt, ACol);
}

const wchar_t* __stdcall LumiSqlite_ColumnDeclType(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    auto* LSt = static_cast<SQLiteStmt*>(AStmt);
    CacheColumns(LSt);
    if (ACol < 0 || ACol >= LSt->colCount) return L"";
    return LSt->colDeclTypes[ACol].c_str();
}

/* ── Column values ── */

int64_t __stdcall LumiSqlite_ColumnInt64(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    return sqlite3_column_int64(static_cast<SQLiteStmt*>(AStmt)->stmt, ACol);
}

double __stdcall LumiSqlite_ColumnDouble(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return 0.0;
    return sqlite3_column_double(static_cast<SQLiteStmt*>(AStmt)->stmt, ACol);
}

const wchar_t* __stdcall LumiSqlite_ColumnText(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    /* sqlite3_column_text16 returns UTF-16 directly — zero copy */
    const void* LText = sqlite3_column_text16(static_cast<SQLiteStmt*>(AStmt)->stmt, ACol);
    return LText ? static_cast<const wchar_t*>(LText) : L"";
}

const void* __stdcall LumiSqlite_ColumnBlob(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return nullptr;
    return sqlite3_column_blob(static_cast<SQLiteStmt*>(AStmt)->stmt, ACol);
}

int __stdcall LumiSqlite_ColumnBytes(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return 0;
    return sqlite3_column_bytes(static_cast<SQLiteStmt*>(AStmt)->stmt, ACol);
}

/* ── Column origin (COLUMN_METADATA) ── */

const wchar_t* __stdcall LumiSqlite_ColumnOriginName(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    const void* LName = sqlite3_column_origin_name16(static_cast<SQLiteStmt*>(AStmt)->stmt, ACol);
    return LName ? static_cast<const wchar_t*>(LName) : L"";
}

const wchar_t* __stdcall LumiSqlite_ColumnTableName(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    const void* LName = sqlite3_column_table_name16(static_cast<SQLiteStmt*>(AStmt)->stmt, ACol);
    return LName ? static_cast<const wchar_t*>(LName) : L"";
}

const wchar_t* __stdcall LumiSqlite_ColumnDatabaseName(HSQLiteStmt AStmt, int ACol)
{
    if (!AStmt) return L"";
    const void* LName = sqlite3_column_database_name16(static_cast<SQLiteStmt*>(AStmt)->stmt, ACol);
    return LName ? static_cast<const wchar_t*>(LName) : L"";
}

/* ══════════════════════════════════════════════════════════════════
   API — Parameter Binding
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_BindParamCount(HSQLiteStmt AStmt)
{
    if (!AStmt) return 0;
    return sqlite3_bind_parameter_count(static_cast<SQLiteStmt*>(AStmt)->stmt);
}

const wchar_t* __stdcall LumiSqlite_BindParamName(HSQLiteStmt AStmt, int AIndex)
{
    if (!AStmt) return L"";

    auto* LSt = static_cast<SQLiteStmt*>(AStmt);

    if (!LSt->paramsCached)
    {
        LSt->paramCount = sqlite3_bind_parameter_count(LSt->stmt);
        if (LSt->paramCount > 0)
        {
            LSt->paramNames = new std::wstring[LSt->paramCount + 1];  // 1-based
            for (int I = 1; I <= LSt->paramCount; I++)
            {
                const char* LName = sqlite3_bind_parameter_name(LSt->stmt, I);
                if (LName)
                    LSt->paramNames[I] = Utf8ToWide(LName);
            }
        }
        LSt->paramsCached = true;
    }

    if (AIndex < 1 || AIndex > LSt->paramCount) return L"";
    return LSt->paramNames[AIndex].c_str();
}

int __stdcall LumiSqlite_BindInt64(HSQLiteStmt AStmt, int AIndex, int64_t AValue)
{
    if (!AStmt) return LumiSqlite_MISUSE;
    return sqlite3_bind_int64(static_cast<SQLiteStmt*>(AStmt)->stmt, AIndex, AValue);
}

int __stdcall LumiSqlite_BindDouble(HSQLiteStmt AStmt, int AIndex, double AValue)
{
    if (!AStmt) return LumiSqlite_MISUSE;
    return sqlite3_bind_double(static_cast<SQLiteStmt*>(AStmt)->stmt, AIndex, AValue);
}

int __stdcall LumiSqlite_BindText(HSQLiteStmt AStmt, int AIndex, const wchar_t* AValue)
{
    if (!AStmt) return LumiSqlite_MISUSE;
    if (!AValue)
        return sqlite3_bind_null(static_cast<SQLiteStmt*>(AStmt)->stmt, AIndex);

    /* sqlite3_bind_text16 — SQLite copies the text internally (SQLITE_TRANSIENT) */
    return sqlite3_bind_text16(static_cast<SQLiteStmt*>(AStmt)->stmt, AIndex,
                                AValue, -1, SQLITE_TRANSIENT);
}

int __stdcall LumiSqlite_BindBlob(HSQLiteStmt AStmt, int AIndex, const void* AData, int ASize)
{
    if (!AStmt) return LumiSqlite_MISUSE;
    // 주의: 길이 0 은 NULL 이 아니라 빈 BLOB 이다 — NULL 은 LumiSqlite_BindNull 로 따로 묶는다.
    if (ASize == 0)
        return sqlite3_bind_zeroblob(static_cast<SQLiteStmt*>(AStmt)->stmt, AIndex, 0);
    if (!AData || ASize < 0)
        return LumiSqlite_MISUSE;

    return sqlite3_bind_blob(static_cast<SQLiteStmt*>(AStmt)->stmt, AIndex,
                              AData, ASize, SQLITE_TRANSIENT);
}

int __stdcall LumiSqlite_BindNull(HSQLiteStmt AStmt, int AIndex)
{
    if (!AStmt) return LumiSqlite_MISUSE;
    return sqlite3_bind_null(static_cast<SQLiteStmt*>(AStmt)->stmt, AIndex);
}

int __stdcall LumiSqlite_ClearBindings(HSQLiteStmt AStmt)
{
    if (!AStmt) return LumiSqlite_MISUSE;
    return sqlite3_clear_bindings(static_cast<SQLiteStmt*>(AStmt)->stmt);
}

/* ══════════════════════════════════════════════════════════════════
   API — Transaction
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_Begin(HSQLiteDB ADB)
{
    return LumiSqlite_Execute(ADB, L"BEGIN IMMEDIATE");
}

int __stdcall LumiSqlite_Commit(HSQLiteDB ADB)
{
    return LumiSqlite_Execute(ADB, L"COMMIT");
}

int __stdcall LumiSqlite_Rollback(HSQLiteDB ADB)
{
    return LumiSqlite_Execute(ADB, L"ROLLBACK");
}

int __stdcall LumiSqlite_IsAutoCommit(HSQLiteDB ADB)
{
    if (!ADB) return 1;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    return sqlite3_get_autocommit(LDB->primary);
}

/* ══════════════════════════════════════════════════════════════════
   API — PRAGMA
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_GetPragma(HSQLiteDB ADB, const wchar_t* AName,
                               wchar_t* ABuf, int ABufLen)
{
    if (!ADB || !AName)
        return -LumiSqlite_MISUSE;

    auto* LDB = static_cast<SQLiteDB*>(ADB);
    std::string LSql = "PRAGMA " + WideToUtf8(AName);

    sqlite3_stmt* LStmt = nullptr;
    int LRC = sqlite3_prepare_v2(LDB->primary, LSql.c_str(), -1, &LStmt, nullptr);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return -LRC;
    }

    std::wstring LValue;
    LRC = sqlite3_step(LStmt);
    if (LRC == SQLITE_ROW)
    {
        const void* LText = sqlite3_column_text16(LStmt, 0);
        if (LText)
            LValue = static_cast<const wchar_t*>(LText);
    }

    if (LRC != SQLITE_ROW && LRC != SQLITE_DONE)
        SetErrorFromDB(LDB, LDB->primary);
    sqlite3_finalize(LStmt);
    if (LRC != SQLITE_ROW && LRC != SQLITE_DONE)
        return -LRC;
    return CopyToBuffer(LValue, ABuf, ABufLen);
}

int __stdcall LumiSqlite_SetPragma(HSQLiteDB ADB, const wchar_t* AName,
                               const wchar_t* AValue)
{
    if (!ADB || !AName || !AValue)
        return LumiSqlite_MISUSE;

    std::wstring LSql = L"PRAGMA ";
    LSql += AName;
    LSql += L"=";
    LSql += AValue;

    return LumiSqlite_Execute(ADB, LSql.c_str());
}

int __stdcall LumiSqlite_SetBusyTimeout(HSQLiteDB ADB, int AMs)
{
    if (!ADB) return LumiSqlite_MISUSE;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    sqlite3_busy_timeout(LDB->primary, AMs);
    /* meta 는 LumiSqlite_OPEN_META 로 연 DB 에만 있다 — nullptr 을 넘기면 그대로 죽는다. */
    if (LDB->meta)
        sqlite3_busy_timeout(LDB->meta, AMs);
    return LumiSqlite_OK;
}

int __stdcall LumiSqlite_SetForeignKeys(HSQLiteDB ADB, int AEnabled)
{
    return LumiSqlite_Execute(ADB, AEnabled ? L"PRAGMA foreign_keys=ON" : L"PRAGMA foreign_keys=OFF");
}

int __stdcall LumiSqlite_GetJournalMode(HSQLiteDB ADB, wchar_t* ABuf, int ABufLen)
{
    return LumiSqlite_GetPragma(ADB, L"journal_mode", ABuf, ABufLen);
}

int __stdcall LumiSqlite_SetJournalMode(HSQLiteDB ADB, const wchar_t* AMode)
{
    if (!ADB || !AMode)
        return LumiSqlite_MISUSE;

    std::wstring LSql = L"PRAGMA journal_mode=";
    LSql += AMode;
    return LumiSqlite_Execute(ADB, LSql.c_str());
}

/* ══════════════════════════════════════════════════════════════════
   API — Metadata (delegates to lumisqlite_meta.cpp)
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_GetTables(HSQLiteDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return LumiSqlite_MISUSE;
    auto LJson = MetaGetTables(static_cast<SQLiteDB*>(ADB));
    return CopyToBuffer(LJson, ABuf, ABufLen);
}

int __stdcall LumiSqlite_GetColumns(HSQLiteDB ADB, const wchar_t* ATable,
                                wchar_t* ABuf, int ABufLen)
{
    if (!ADB || !ATable) return LumiSqlite_MISUSE;
    auto LJson = MetaGetColumns(static_cast<SQLiteDB*>(ADB), ATable);
    return CopyToBuffer(LJson, ABuf, ABufLen);
}

int __stdcall LumiSqlite_GetIndexes(HSQLiteDB ADB, const wchar_t* ATable,
                                wchar_t* ABuf, int ABufLen)
{
    if (!ADB || !ATable) return LumiSqlite_MISUSE;
    auto LJson = MetaGetIndexes(static_cast<SQLiteDB*>(ADB), ATable);
    return CopyToBuffer(LJson, ABuf, ABufLen);
}

int __stdcall LumiSqlite_GetForeignKeys(HSQLiteDB ADB, const wchar_t* ATable,
                                    wchar_t* ABuf, int ABufLen)
{
    if (!ADB || !ATable) return LumiSqlite_MISUSE;
    auto LJson = MetaGetForeignKeys(static_cast<SQLiteDB*>(ADB), ATable);
    return CopyToBuffer(LJson, ABuf, ABufLen);
}

int __stdcall LumiSqlite_GetTriggers(HSQLiteDB ADB, const wchar_t* ATable,
                                 wchar_t* ABuf, int ABufLen)
{
    if (!ADB || !ATable) return LumiSqlite_MISUSE;
    auto LJson = MetaGetTriggers(static_cast<SQLiteDB*>(ADB), ATable);
    return CopyToBuffer(LJson, ABuf, ABufLen);
}

int __stdcall LumiSqlite_GetDBInfo(HSQLiteDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return LumiSqlite_MISUSE;
    auto LJson = MetaGetDBInfo(static_cast<SQLiteDB*>(ADB));
    return CopyToBuffer(LJson, ABuf, ABufLen);
}

int __stdcall LumiSqlite_GetTableSQL(HSQLiteDB ADB, const wchar_t* ATable,
                                 wchar_t* ABuf, int ABufLen)
{
    if (!ADB || !ATable) return LumiSqlite_MISUSE;
    auto LJson = MetaGetTableSQL(static_cast<SQLiteDB*>(ADB), ATable);
    return CopyToBuffer(LJson, ABuf, ABufLen);
}

int __stdcall LumiSqlite_GetTableInfo(HSQLiteDB ADB, const wchar_t* ATable,
                                  wchar_t* ABuf, int ABufLen)
{
    if (!ADB || !ATable) return LumiSqlite_MISUSE;
    auto LJson = MetaGetTableInfo(static_cast<SQLiteDB*>(ADB), ATable);
    return CopyToBuffer(LJson, ABuf, ABufLen);
}

/* ══════════════════════════════════════════════════════════════════
   API — Extension & Maintenance
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_LoadExtension(HSQLiteDB ADB, const wchar_t* APath,
                                   const wchar_t* AEntryPoint)
{
    if (!ADB || !APath) return LumiSqlite_MISUSE;

    auto* LDB = static_cast<SQLiteDB*>(ADB);
    sqlite3_enable_load_extension(LDB->primary, 1);

    std::string LPath = WideToUtf8(APath);
    std::string LEntry = AEntryPoint ? WideToUtf8(AEntryPoint) : "";
    char* LErr = nullptr;

    int LRC = sqlite3_load_extension(LDB->primary, LPath.c_str(),
                                      LEntry.empty() ? nullptr : LEntry.c_str(), &LErr);
    if (LRC != SQLITE_OK)
    {
        SetError(LDB, LRC, LErr ? LErr : "Extension load failed");
        if (LErr) sqlite3_free(LErr);
        return LRC;
    }

    if (LErr) sqlite3_free(LErr);
    return LumiSqlite_OK;
}

/* 문자열 리터럴('...') 안의 ' 를 '' 로 이스케이프 */
static std::wstring EscapeSqlLiteral(const wchar_t* AStr)
{
    std::wstring LResult;
    if (!AStr) return LResult;
    for (const wchar_t* P = AStr; *P; ++P)
    {
        if (*P == L'\'')
            LResult += L"''";
        else
            LResult += *P;
    }
    return LResult;
}

/* 식별자("...") 안의 " 를 "" 로 이스케이프 */
static std::wstring EscapeSqlIdent(const wchar_t* AStr)
{
    std::wstring LResult;
    if (!AStr) return LResult;
    for (const wchar_t* P = AStr; *P; ++P)
    {
        if (*P == L'"')
            LResult += L"\"\"";
        else
            LResult += *P;
    }
    return LResult;
}

int __stdcall LumiSqlite_AttachDatabase(HSQLiteDB ADB, const wchar_t* AFilePath,
                                    const wchar_t* AAlias)
{
    if (!ADB || !AFilePath || !AAlias) return LumiSqlite_MISUSE;

    // 경로는 문자열 리터럴('...'), 별칭은 식별자("...") 로 각각 이스케이프해 삽입(인젝션 차단)
    std::wstring LSql = L"ATTACH DATABASE '";
    LSql += EscapeSqlLiteral(AFilePath);
    LSql += L"' AS \"";
    LSql += EscapeSqlIdent(AAlias);
    LSql += L"\"";
    return LumiSqlite_Execute(ADB, LSql.c_str());
}

int __stdcall LumiSqlite_DetachDatabase(HSQLiteDB ADB, const wchar_t* AAlias)
{
    if (!ADB || !AAlias) return LumiSqlite_MISUSE;

    // ATTACH 와 동일하게 별칭을 식별자로 인용(같은 스키마명을 참조하도록 일치시킴)
    std::wstring LSql = L"DETACH DATABASE \"";
    LSql += EscapeSqlIdent(AAlias);
    LSql += L"\"";
    return LumiSqlite_Execute(ADB, LSql.c_str());
}

int __stdcall LumiSqlite_Vacuum(HSQLiteDB ADB)
{
    return LumiSqlite_Execute(ADB, L"VACUUM");
}

int __stdcall LumiSqlite_Analyze(HSQLiteDB ADB)
{
    return LumiSqlite_Execute(ADB, L"ANALYZE");
}

int __stdcall LumiSqlite_IntegrityCheck(HSQLiteDB ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return -LumiSqlite_MISUSE;

    auto* LDB = static_cast<SQLiteDB*>(ADB);
    sqlite3_stmt* LStmt = nullptr;

    int LRC = sqlite3_prepare_v2(LDB->primary, "PRAGMA integrity_check", -1, &LStmt, nullptr);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return -LRC;
    }

    std::wstring LResult;
    while ((LRC = sqlite3_step(LStmt)) == SQLITE_ROW)
    {
        const void* LText = sqlite3_column_text16(LStmt, 0);
        if (LText)
        {
            if (!LResult.empty()) LResult += L"\n";
            LResult += static_cast<const wchar_t*>(LText);
        }
    }

    if (LRC != SQLITE_DONE)
        SetErrorFromDB(LDB, LDB->primary);
    sqlite3_finalize(LStmt);
    if (LRC != SQLITE_DONE)
        return -LRC;
    return CopyToBuffer(LResult, ABuf, ABufLen);
}

/* ══════════════════════════════════════════════════════════════════
   API — Callback
   ══════════════════════════════════════════════════════════════════ */

void __stdcall LumiSqlite_SetProgressCallback(HSQLiteDB ADB, int ANOps,
                                          TSQLiteProgressCallback ACb,
                                          void* AUserData)
{
    if (!ADB) return;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    LDB->progressCb = ACb;
    LDB->progressUserData = AUserData;

    if (ACb)
        sqlite3_progress_handler(MetaOrPrimary(LDB), ANOps, ProgressBridge, LDB);
    else
        sqlite3_progress_handler(MetaOrPrimary(LDB), 0, nullptr, nullptr);
}

void __stdcall LumiSqlite_SetBusyCallback(HSQLiteDB ADB, TSQLiteBusyCallback ACb,
                                      void* AUserData)
{
    if (!ADB) return;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    LDB->busyCb = ACb;
    LDB->busyUserData = AUserData;

    if (ACb)
    {
        sqlite3_busy_handler(LDB->primary, BusyBridge, LDB);
        sqlite3_busy_handler(MetaOrPrimary(LDB), BusyBridge, LDB);
    }
    else
    {
        sqlite3_busy_handler(LDB->primary, nullptr, nullptr);
        sqlite3_busy_handler(MetaOrPrimary(LDB), nullptr, nullptr);
        /* Restore default timeout */
        sqlite3_busy_timeout(LDB->primary, 5000);
        if (LDB->meta)
            sqlite3_busy_timeout(LDB->meta, 5000);
    }
}

void __stdcall LumiSqlite_Interrupt(HSQLiteDB ADB)
{
    if (!ADB) return;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    sqlite3_interrupt(MetaOrPrimary(LDB));
}

/* ══════════════════════════════════════════════════════════════════
   API — Script Execution (multi-statement)
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_ExecuteScript(HSQLiteDB ADB, const wchar_t* ASQL,
                                   TSQLiteScriptCallback AOnResult,
                                   TSQLiteScriptErrorCallback AOnError,
                                   void* AUserData)
{
    if (!ADB || !ASQL)
        return LumiSqlite_MISUSE;

    auto* LDB = static_cast<SQLiteDB*>(ADB);
    std::string LSql = WideToUtf8(ASQL);
    const char* LRemaining = LSql.c_str();
    int LStmtIndex = 0;

    while (LRemaining && *LRemaining)
    {
        /* Skip whitespace */
        while (*LRemaining && (*LRemaining == ' ' || *LRemaining == '\t' ||
               *LRemaining == '\n' || *LRemaining == '\r'))
            LRemaining++;

        if (!*LRemaining)
            break;

        sqlite3_stmt* LStmt = nullptr;
        const char* LTail = nullptr;

        int LRC = sqlite3_prepare_v2(MetaOrPrimary(LDB), LRemaining, -1, &LStmt, &LTail);
        if (LRC != SQLITE_OK)
        {
            if (AOnError)
            {
                std::wstring LErrMsg = Utf8ToWide(sqlite3_errmsg(MetaOrPrimary(LDB)));
                int LContinue = AOnError(AUserData, LStmtIndex, LRC, LErrMsg.c_str());
                if (LContinue == 0)
                {
                    SetErrorFromDB(LDB, MetaOrPrimary(LDB));
                    return -LStmtIndex - 1;
                }
            }
            else
            {
                SetErrorFromDB(LDB, MetaOrPrimary(LDB));
                return -LStmtIndex - 1;
            }

            // prepare 실패 시 pzTail 은 신뢰할 수 없다(전진 안 하거나 null 가능).
            // tail 이 전진하지 않으면 같은 문장을 무한 재시도하므로, 다음 ';' 뒤로
            // 강제 전진시켜 오류 문장을 건너뛴다.
            if (!LTail || LTail <= LRemaining)
            {
                const char* LScan = LRemaining;
                while (*LScan && *LScan != ';')
                    ++LScan;
                if (*LScan == ';')
                    ++LScan;
                LRemaining = LScan;
            }
            else
            {
                LRemaining = LTail;
            }

            LStmtIndex++;
            continue;
        }

        if (!LStmt)
        {
            // 공백/주석뿐인 조각: tail 이 전진하지 않으면(무한루프 방지) 종료.
            if (!LTail || LTail <= LRemaining)
                break;

            LRemaining = LTail;
            continue;
        }

        /* Execute the statement */
        sqlite3_int64 LTotalBefore = sqlite3_total_changes64(MetaOrPrimary(LDB));
        LRC = sqlite3_step(LStmt);

        if (LRC == SQLITE_ROW || LRC == SQLITE_DONE)
        {
            /* 주의: sqlite3_changes 는 행을 바꾸지 않는 문(SELECT·DDL)에서 갱신되지 않아 앞 문의 수를
               그대로 돌려준다. 누적 변경 수가 그대로면 이 문은 아무 행도 바꾸지 않은 것이다. */
            int LChanges = 0;
            if (sqlite3_total_changes64(MetaOrPrimary(LDB)) != LTotalBefore)
                LChanges = sqlite3_changes(MetaOrPrimary(LDB));

            /* For SELECT, we need to provide the statement handle for row iteration.
               Reset it first so the callback can Step through rows. */
            if (LRC == SQLITE_ROW)
                sqlite3_reset(LStmt);

            if (AOnResult)
            {
                /* Wrap in HSQLiteStmt for callback */
                auto* LWrap = new SQLiteStmt();
                LWrap->stmt = LStmt;
                LWrap->db = LDB;

                int LStop = AOnResult(AUserData, LStmtIndex,
                                       static_cast<HSQLiteStmt>(LWrap), LChanges);

                /* Finalize after callback is done */
                LWrap->stmt = nullptr;  // prevent double finalize
                delete LWrap;
                sqlite3_finalize(LStmt);

                if (LStop != 0)
                    return LStmtIndex + 1;
            }
            else
            {
                sqlite3_finalize(LStmt);
            }
        }
        else
        {
            /* Error during execution */
            if (AOnError)
            {
                std::wstring LErrMsg = Utf8ToWide(sqlite3_errmsg(MetaOrPrimary(LDB)));
                int LContinue = AOnError(AUserData, LStmtIndex, LRC, LErrMsg.c_str());
                sqlite3_finalize(LStmt);

                if (LContinue == 0)
                {
                    SetErrorFromDB(LDB, MetaOrPrimary(LDB));
                    return -LStmtIndex - 1;
                }
            }
            else
            {
                SetErrorFromDB(LDB, MetaOrPrimary(LDB));
                sqlite3_finalize(LStmt);
                return -LStmtIndex - 1;
            }
        }

        LRemaining = LTail;
        LStmtIndex++;
    }

    return LStmtIndex;
}

/* ══════════════════════════════════════════════════════════════════
   Encryption (SQLite3 Multiple Ciphers)
   ══════════════════════════════════════════════════════════════════ */

/* 기본 cipher 이름. CMakeLists 의 CODEC_TYPE(=CODEC_TYPE_CHACHA20) 과 일치해야 한다.
   여기를 바꾸면 기존 DB 를 열 수 없게 되므로 배포 후에는 바꾸지 않는다. */
#ifndef LUMI_DEFAULT_CIPHER_NAME
#define LUMI_DEFAULT_CIPHER_NAME "chacha20"
#endif

/* 기본 cipher 인덱스(1-based).

   ⚠️ cipher 를 명시적으로 선택하지 않으면 sqlite3_key() 가 SQLITE_OK 를
      반환하면서도 DB 가 평문으로 남는다. 새로 만드는 DB 에서 특히 그렇다.
      인덱스를 하드코딩하면 cipher 목록 순서가 바뀔 때 조용히 어긋나므로
      이름으로 찾는다. */
static int GetDefaultCipherIndex()
{
    static int LCached = 0;
    if (LCached > 0)
        return LCached;

    int LCount = sqlite3mc_cipher_count();
    for (int I = 1; I <= LCount; I++)
    {
        const char* LName = sqlite3mc_cipher_name(I);
        if (LName && _stricmp(LName, LUMI_DEFAULT_CIPHER_NAME) == 0)
        {
            LCached = I;
            return LCached;
        }
    }

    LCached = 1;   /* 못 찾으면 첫 번째로 대체 — 암호화 자체는 되게 한다 */
    return LCached;
}

LUMI_API int __stdcall LumiSqlite_Key(HSQLiteDB ADB, const wchar_t* AKey)
{
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    if (!LDB || !LDB->primary)
        return SQLITE_MISUSE;

    if (!AKey || AKey[0] == L'\0')
        return SQLITE_OK;

    std::string LKeyUtf8 = WideToUtf8(AKey);

    int LRC = KeyAndStart(LDB->primary, [&]() {
        return sqlite3_key(LDB->primary, LKeyUtf8.c_str(), static_cast<int>(LKeyUtf8.size()));
    });
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return LRC;
    }

    /* 평문 파일을 암호화된 줄 알고 쓰지 않게 여기서 까닭을 말한다. SQLite 의 글은 앱이 찾으므로 앞에 남긴다. */
    if (IsPlainFile(LDB->primary))
    {
        SetError(LDB, SQLITE_NOTADB, "file is not a database: the file is not encrypted, but a password was given");
        return SQLITE_NOTADB;
    }

    LDB->password = LKeyUtf8;
    KeepTempInMemory(LDB->primary);

    /* 이제야 스키마를 읽을 수 있다 — 열기 때 실패했던 토크나이저 등록을 여기서 마친다. */
    RegisterConnectionExtensions(LDB->primary);

    /* meta 는 메타데이터 조회 전용이고, 실패하면 GetWorkerHandle 이 primary 로
       폴백한다. 그러므로 meta 의 키 설정 실패를 함수 전체의 실패로 올리지 않는다.
       올리면 primary 가 정상인데도 호출자가 "키 설정 실패" 로 판단해 DB 를 못 쓴다. */
    if (LDB->meta)
    {
        int LWorkerRC = sqlite3_key(LDB->meta,
            LKeyUtf8.c_str(), static_cast<int>(LKeyUtf8.size()));

        if (LWorkerRC != SQLITE_OK)
        {
            sqlite3_close_v2(LDB->meta);
            LDB->meta = nullptr;
        }
        else
        {
            KeepTempInMemory(LDB->meta);
            RegisterConnectionExtensions(LDB->meta);
        }
    }

    return SQLITE_OK;
}

LUMI_API int __stdcall LumiSqlite_ReKey(HSQLiteDB ADB, const wchar_t* ANewKey)
{
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    if (!LDB || !LDB->primary)
        return SQLITE_MISUSE;

    /* rekey 는 제 트랜잭션을 확정한다: 열려 있던 변경까지 함께 확정하고 뒤의 ROLLBACK 이 조용히 무의미해진다. */
    if (!sqlite3_get_autocommit(LDB->primary))
    {
        SetError(LDB, SQLITE_ERROR, "the password cannot be changed within a transaction");
        return SQLITE_ERROR;
    }

    std::string LKeyUtf8 = ANewKey ? WideToUtf8(ANewKey) : std::string();
    if (!LKeyUtf8.empty())
        KeepTempInMemory(LDB->primary);

    int LRC = sqlite3_rekey(LDB->primary, LKeyUtf8.empty() ? nullptr : LKeyUtf8.c_str(), static_cast<int>(LKeyUtf8.size()));
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return LRC;
    }
    LDB->password = LKeyUtf8;

    /* meta 연결도 새 열쇠로 읽는다. */
    if (LDB->meta)
    {
        LRC = lumi_sqlite3_copy_key(LDB->primary, LDB->meta);
        if (LRC != SQLITE_OK)
        {
            SetError(LDB, LRC, "the password was changed, but not for the metadata connection: open the database again");
            return LRC;
        }
        if (!LKeyUtf8.empty())
            KeepTempInMemory(LDB->meta);
    }

    ClearError(LDB);
    return SQLITE_OK;
}

LUMI_API int __stdcall LumiSqlite_IsEncrypted(const wchar_t* AFilePath)
{
    if (!AFilePath)
        return -1;

    std::string LPath = WideToUtf8(AFilePath);
    sqlite3* LConn = nullptr;
    int LRC = sqlite3_open_v2(LPath.c_str(), &LConn,
                               SQLITE_OPEN_READONLY, nullptr);
    if (LRC != SQLITE_OK)
    {
        if (LConn) sqlite3_close(LConn);
        return -1;
    }

    /* Try to read from the DB without a key.
     * If it's encrypted, any query will fail with SQLITE_NOTADB. */
    sqlite3_stmt* LStmt = nullptr;
    LRC = sqlite3_prepare_v2(LConn, "SELECT count(*) FROM sqlite_master", -1, &LStmt, nullptr);

    // 판정 규약: 0=평문, 1=암호화(또는 헤더 불일치=NOTADB), -1=판정불가.
    // BUSY/LOCKED 등 일시적 오류를 암호화로 오판하면 안 되므로 NOTADB 만 암호화로 본다.
    int LResult;
    if (LRC == SQLITE_OK)
    {
        LRC = sqlite3_step(LStmt);
        sqlite3_finalize(LStmt);

        if (LRC == SQLITE_ROW || LRC == SQLITE_DONE)
            LResult = 0;                    // 정상적으로 읽힘 → 평문
        else if (LRC == SQLITE_NOTADB)
            LResult = 1;                    // 헤더 복호화 실패 → 암호화
        else
            LResult = -1;                   // BUSY/LOCKED/기타 → 판정 불가
    }
    else
    {
        LResult = (LRC == SQLITE_NOTADB) ? 1 : -1;
    }

    sqlite3_close(LConn);
    return LResult;
}

LUMI_API int __stdcall LumiSqlite_ConfigCipher(HSQLiteDB ADB,
                                         const wchar_t* ACipher,
                                         const wchar_t* AParamName,
                                         int AValue)
{
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    if (!LDB || !LDB->primary)
        return -1;

    std::string LCipher = WideToUtf8(ACipher);
    std::string LParam  = WideToUtf8(AParamName);

    return sqlite3mc_config_cipher(LDB->primary, LCipher.c_str(), LParam.c_str(), AValue);
}

LUMI_API int __stdcall LumiSqlite_CipherCount(void)
{
    return sqlite3mc_cipher_count();
}

LUMI_API void __stdcall LumiSqlite_CipherName(int AIndex, wchar_t* ABuf, int ABufLen)
{
    const char* LName = sqlite3mc_cipher_name(AIndex + 1);  // 1-based internally
    if (LName)
    {
        std::wstring LWide = Utf8ToWide(LName);
        CopyToBuffer(LWide, ABuf, ABufLen);
    }
    else if (ABuf && ABufLen > 0)
    {
        ABuf[0] = L'\0';
    }
}

/* ══════════════════════════════════════════════════════════════════
   API — Online Backup
   ══════════════════════════════════════════════════════════════════ */

/* 새로 만드는 DB 파일. 임시 이름으로 다 쓴 뒤 제 이름으로 바꾼다: 실패하거나 도중에 그만두면 남는 것이 없고,
   이미 있던 파일은 그대로다. */
class NewDatabaseFile
{
public:
    explicit NewDatabaseFile(const wchar_t* ATarget) : FTarget(ATarget)
    {
        static std::atomic<unsigned> LCount{ 0 };
        FTemp = FTarget + L"." + std::to_wstring(GetCurrentProcessId()) + L"-" + std::to_wstring(++LCount) + L".tmp";
        DeleteTemp();
    }

    ~NewDatabaseFile() { DeleteTemp(); }

    std::string TempName() const { return WideToUtf8(FTemp.c_str()); }

    /* 임시 파일의 연결을 모두 닫은 뒤 부른다. 빈 글이면 바뀌었고, 아니면 까닭이다. */
    std::string Replace()
    {
        /* 대상이 마무리되지 않은 DB 다: 본 파일만 바꾸면 SQLite 가 옛 기록을 새 파일에 덧씌운다. */
        if (IsUnfinished(FTarget + L"-wal", 0) || IsUnfinished(FTarget + L"-journal", 0xd9))
            return "the file to replace is a database in use, or one that was not closed (it has a -wal or -journal file)";

        if (!MoveFileExW(FTemp.c_str(), FTarget.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH))
            return "cannot write the file (Windows error " + std::to_string(GetLastError()) + ")";

        for (const wchar_t* LEnding : { L"-wal", L"-shm", L"-journal" })
            DeleteFileW((FTarget + LEnding).c_str());
        return std::string();
    }

private:
    std::wstring FTarget;
    std::wstring FTemp;

    void DeleteTemp()
    {
        for (const wchar_t* LEnding : { L"", L"-wal", L"-shm", L"-journal" })
            DeleteFileW((FTemp + LEnding).c_str());
    }

    /* 내용이 있는 기록 파일인가. AFirst 가 0 이 아니면 첫 바이트가 그것일 때만(다 쓴 -journal 은 0 으로 지워져 있다).
       읽지 못하면 쓰는 중으로 본다. */
    static bool IsUnfinished(const std::wstring& AFile, unsigned char AFirst)
    {
        HANDLE LFile = CreateFileW(AFile.c_str(), GENERIC_READ,
            FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (LFile == INVALID_HANDLE_VALUE)
        {
            DWORD LError = GetLastError();
            return LError != ERROR_FILE_NOT_FOUND && LError != ERROR_PATH_NOT_FOUND;
        }

        unsigned char LByte = 0;
        DWORD LRead = 0;
        BOOL LDone = ReadFile(LFile, &LByte, 1, &LRead, nullptr);
        CloseHandle(LFile);
        return !LDone || (LRead == 1 && (AFirst == 0 || LByte == AFirst));
    }
};

struct SQLiteBackup {
    sqlite3_backup*  backup;
    sqlite3*         destConn;
    SQLiteDB*        srcDB;
    NewDatabaseFile* destFile;
    bool             done;
};

/* 남은 쪽을 모두 복사한다. 다른 연결이 잠그고 있으면 busy timeout 만큼 기다린다. */
static int CopyAllPages(sqlite3_backup* ABackup)
{
    ULONGLONG LUntil = GetTickCount64() + BUSY_TIMEOUT_MS;
    int LRC;
    while ((LRC = sqlite3_backup_step(ABackup, -1)) == SQLITE_BUSY || LRC == SQLITE_LOCKED)
    {
        if (GetTickCount64() >= LUntil)
            break;
        Sleep(20);
    }
    return LRC;
}

#ifdef __linux__
/* 다른 연결이 쉬지 않고 쓰면 파일은 커밋과 커밋 사이의 몇 밀리초만 읽을 수 있고, fsync 가 느린 기계에서는 그 사이가
   더 드물다. SQLite 의 busy timeout 은 100 ms 까지 간격을 벌리며 물어 그 틈을 거듭 놓친다("database is locked").
   복사하는 동안은 1 ms 마다 묻는다. 프로그램이 정한 콜백이 있으면 그것을 둔다. */
class EagerWait
{
public:
    explicit EagerWait(SQLiteDB* ADB) : FDB(ADB->busyCb ? nullptr : ADB->primary)
    {
        if (!FDB)
            return;
        sqlite3_exec(FDB, "PRAGMA busy_timeout", ReadTimeout, &FTimeoutMs, nullptr);
        FUntil = GetTickCount64() + (FTimeoutMs > BUSY_TIMEOUT_MS ? FTimeoutMs : BUSY_TIMEOUT_MS);
        sqlite3_busy_handler(FDB, Wait, this);
    }
    ~EagerWait()
    {
        if (FDB)
            sqlite3_busy_timeout(FDB, FTimeoutMs);
    }
private:
    static int ReadTimeout(void* ATarget, int, char** AValues, char**)
    {
        *static_cast<int*>(ATarget) = AValues[0] ? atoi(AValues[0]) : 0;
        return 0;
    }
    static int Wait(void* ASelf, int)
    {
        if (GetTickCount64() >= static_cast<EagerWait*>(ASelf)->FUntil)
            return 0;
        Sleep(1);
        return 1;
    }
    sqlite3* FDB;
    int FTimeoutMs = 0;
    ULONGLONG FUntil = 0;
};
#endif

HSQLiteBackup __stdcall LumiSqlite_BackupInit(HSQLiteDB ADB, const wchar_t* ADestPath)
{
    if (!ADB || !ADestPath)
        return nullptr;

    auto* LDB = static_cast<SQLiteDB*>(ADB);
    auto LFile = std::make_unique<NewDatabaseFile>(ADestPath);

    sqlite3* LDest = nullptr;
    int LRC = sqlite3_open_v2(LFile->TempName().c_str(), &LDest,
                               SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX,
                               nullptr);
    if (LRC != SQLITE_OK)
    {
        SetError(LDB, LRC, LDest ? sqlite3_errmsg(LDest) : "Failed to open destination");
        if (LDest) sqlite3_close(LDest);
        return nullptr;
    }

    /* 암호화 DB 의 백업은 같은 열쇠로 암호화된다. */
    LRC = lumi_sqlite3_copy_key(LDB->primary, LDest);
    if (LRC != SQLITE_OK)
    {
        SetError(LDB, LRC, sqlite3_errstr(LRC));
        sqlite3_close(LDest);
        return nullptr;
    }

    sqlite3_backup* LBk = sqlite3_backup_init(LDest, "main", LDB->primary, "main");
    if (!LBk)
    {
        SetError(LDB, sqlite3_errcode(LDest), sqlite3_errmsg(LDest));
        sqlite3_close(LDest);
        return nullptr;
    }

    auto* LHandle = new SQLiteBackup();
    LHandle->backup = LBk;
    LHandle->destConn = LDest;
    LHandle->srcDB = LDB;
    LHandle->destFile = LFile.release();
    LHandle->done = false;
    return static_cast<HSQLiteBackup>(LHandle);
}

int __stdcall LumiSqlite_BackupStep(HSQLiteBackup ABackup, int ANPages)
{
    if (!ABackup) return LumiSqlite_MISUSE;
    auto* LBk = static_cast<SQLiteBackup*>(ABackup);
    int LRC = sqlite3_backup_step(LBk->backup, ANPages);
    LBk->done = LRC == SQLITE_DONE;
    return LRC;
}

int __stdcall LumiSqlite_BackupFinish(HSQLiteBackup ABackup)
{
    if (!ABackup) return LumiSqlite_MISUSE;
    auto* LBk = static_cast<SQLiteBackup*>(ABackup);
    std::unique_ptr<NewDatabaseFile> LFile(LBk->destFile);

    int LRC = sqlite3_backup_finish(LBk->backup);
    if (LRC == SQLITE_OK && !LBk->done)
        LRC = SQLITE_ABORT;
    if (LRC == SQLITE_OK)
        LRC = sqlite3_exec(LBk->destConn, "SELECT count(*) FROM sqlite_master", nullptr, nullptr, nullptr);
    if (LRC != SQLITE_OK)
        SetError(LBk->srcDB, LRC, LBk->done ? sqlite3_errmsg(LBk->destConn) : "the backup was not finished: no file was made");
    sqlite3_close(LBk->destConn);

    if (LRC == SQLITE_OK)
    {
        std::string LReason = LFile->Replace();
        if (!LReason.empty())
        {
            LRC = SQLITE_CANTOPEN;
            SetError(LBk->srcDB, LRC, ("backup: " + LReason).c_str());
        }
    }
    delete LBk;
    return LRC;
}

int __stdcall LumiSqlite_BackupRemaining(HSQLiteBackup ABackup)
{
    if (!ABackup) return 0;
    return sqlite3_backup_remaining(static_cast<SQLiteBackup*>(ABackup)->backup);
}

int __stdcall LumiSqlite_BackupPageCount(HSQLiteBackup ABackup)
{
    if (!ABackup) return 0;
    return sqlite3_backup_pagecount(static_cast<SQLiteBackup*>(ABackup)->backup);
}

int __stdcall LumiSqlite_BackupToFile(HSQLiteDB ADB, const wchar_t* ADestPath)
{
    HSQLiteBackup LHandle = LumiSqlite_BackupInit(ADB, ADestPath);
    if (!LHandle) return LumiSqlite_ERROR;

    auto* LBk = static_cast<SQLiteBackup*>(LHandle);
    auto* LDB = LBk->srcDB;
#ifdef __linux__
    EagerWait LWait(LDB);
#endif
    int LRC = CopyAllPages(LBk->backup);
    LBk->done = LRC == SQLITE_DONE;
    int LFinal = LumiSqlite_BackupFinish(LHandle);
    if (LRC == SQLITE_DONE)
        return LFinal;

    SetError(LDB, LRC, sqlite3_errstr(LRC));
    return LRC;
}

int __stdcall LumiSqlite_RestoreFromFile(HSQLiteDB ADB, const wchar_t* ASrcPath)
{
    if (!ADB || !ASrcPath) return LumiSqlite_MISUSE;

    auto* LDB = static_cast<SQLiteDB*>(ADB);
    std::string LPath = WideToUtf8(ASrcPath);

    sqlite3* LSrc = nullptr;
    int LRC = sqlite3_open_v2(LPath.c_str(), &LSrc,
                               SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nullptr);
    if (LRC != SQLITE_OK)
    {
        SetError(LDB, LRC, LSrc ? sqlite3_errmsg(LSrc) : "Failed to open source");
        if (LSrc) sqlite3_close(LSrc);
        return LRC;
    }
    sqlite3_busy_timeout(LSrc, BUSY_TIMEOUT_MS);

    const char* LReason = nullptr;
    if (lumi_sqlite3_is_encrypted(LDB->primary))
    {
        /* 이 DB 의 백업이면 열쇠와 salt 가 같다. 그 뒤 rekey 로 salt 가 바뀌었으면 비밀번호로 열쇠를 다시 만든다. */
        LRC = lumi_sqlite3_copy_key(LDB->primary, LSrc);
        if (LRC != SQLITE_OK)
            LReason = sqlite3_errstr(LRC);
        else if (IsPlainFile(LSrc))
            LReason = "file is not a database: the backup is not encrypted, and the database is";
        else if (IsUnreadable(LSrc) && !LDB->password.empty())
        {
            sqlite3_key(LSrc, LDB->password.c_str(), static_cast<int>(LDB->password.size()));
        }
    }
    if (!LReason && IsUnreadable(LSrc))
        LReason = "file is not a database: the backup is encrypted with another password, or damaged";
    if (LReason)
    {
        LRC = LRC == SQLITE_OK ? SQLITE_NOTADB : LRC;
        SetError(LDB, LRC, LReason);
        sqlite3_close(LSrc);
        return LRC;
    }

    sqlite3_backup* LBk = sqlite3_backup_init(LDB->primary, "main", LSrc, "main");
    if (!LBk)
    {
        SetError(LDB, sqlite3_errcode(LDB->primary), sqlite3_errmsg(LDB->primary));
        sqlite3_close(LSrc);
        return LumiSqlite_ERROR;
    }

    LRC = CopyAllPages(LBk);
    int LFinal = sqlite3_backup_finish(LBk);
    if (LRC == SQLITE_DONE)
        LRC = LFinal;
    if (LRC != SQLITE_OK)
        SetError(LDB, LRC, sqlite3_errstr(LRC));
    sqlite3_close(LSrc);
    return LRC;
}

/* ══════════════════════════════════════════════════════════════════
   API — WAL Checkpoint
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_WalCheckpoint(HSQLiteDB ADB, int AMode,
                                   int* AOutLog, int* AOutCkpt)
{
    if (!ADB) return LumiSqlite_MISUSE;
    auto* LDB = static_cast<SQLiteDB*>(ADB);

    int LLog = 0, LCkpt = 0;
    int LRC = sqlite3_wal_checkpoint_v2(LDB->primary, nullptr, AMode, &LLog, &LCkpt);

    if (AOutLog)  *AOutLog = LLog;
    if (AOutCkpt) *AOutCkpt = LCkpt;

    if (LRC != SQLITE_OK)
        SetErrorFromDB(LDB, LDB->primary);

    return LRC;
}

/* ══════════════════════════════════════════════════════════════════
   API — Table Column Metadata
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_TableColumnMetadata(HSQLiteDB ADB,
                                         const wchar_t* ATable,
                                         const wchar_t* AColumn,
                                         wchar_t* ABuf, int ABufLen)
{
    if (!ADB || !ATable || !AColumn) return -LumiSqlite_MISUSE;

    auto* LDB = static_cast<SQLiteDB*>(ADB);
    std::string LTable = WideToUtf8(ATable);
    std::string LCol   = WideToUtf8(AColumn);

    const char* LDataType = nullptr;
    const char* LCollSeq  = nullptr;
    int LNotNull = 0, LPK = 0, LAutoInc = 0;

    int LRC = sqlite3_table_column_metadata(LDB->primary, nullptr,
                LTable.c_str(), LCol.c_str(),
                &LDataType, &LCollSeq, &LNotNull, &LPK, &LAutoInc);

    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return -LRC;
    }

    std::wstring LJson = L"{\"type\":\"";
    LJson += JsonEscape(Utf8ToWide(LDataType ? LDataType : ""));
    LJson += L"\",\"collation\":\"";
    LJson += JsonEscape(Utf8ToWide(LCollSeq ? LCollSeq : ""));
    LJson += L"\",\"notnull\":";
    LJson += std::to_wstring(LNotNull);
    LJson += L",\"pk\":";
    LJson += std::to_wstring(LPK);
    LJson += L",\"autoinc\":";
    LJson += std::to_wstring(LAutoInc);
    LJson += L"}";

    return CopyToBuffer(LJson, ABuf, ABufLen);
}

/* ══════════════════════════════════════════════════════════════════
   API — BLOB I/O
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_BlobOpen(HSQLiteDB ADB, const wchar_t* ATable,
                              const wchar_t* AColumn, int64_t ARowId,
                              int AWritable, HSQLiteBlob* AOutBlob)
{
    if (!ADB || !ATable || !AColumn || !AOutBlob)
        return LumiSqlite_MISUSE;

    *AOutBlob = nullptr;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    std::string LTable = WideToUtf8(ATable);
    std::string LCol   = WideToUtf8(AColumn);

    sqlite3_blob* LBlob = nullptr;
    int LRC = sqlite3_blob_open(LDB->primary, "main", LTable.c_str(), LCol.c_str(),
                                 ARowId, AWritable, &LBlob);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return LRC;
    }

    *AOutBlob = static_cast<HSQLiteBlob>(LBlob);
    return LumiSqlite_OK;
}

int __stdcall LumiSqlite_BlobRead(HSQLiteBlob ABlob, void* ABuf, int ASize, int AOffset)
{
    if (!ABlob || !ABuf) return LumiSqlite_MISUSE;
    return sqlite3_blob_read(static_cast<sqlite3_blob*>(ABlob), ABuf, ASize, AOffset);
}

int __stdcall LumiSqlite_BlobWrite(HSQLiteBlob ABlob, const void* AData, int ASize, int AOffset)
{
    if (!ABlob || !AData) return LumiSqlite_MISUSE;
    return sqlite3_blob_write(static_cast<sqlite3_blob*>(ABlob), AData, ASize, AOffset);
}

int __stdcall LumiSqlite_BlobClose(HSQLiteBlob ABlob)
{
    if (!ABlob) return LumiSqlite_MISUSE;
    return sqlite3_blob_close(static_cast<sqlite3_blob*>(ABlob));
}

int __stdcall LumiSqlite_BlobBytes(HSQLiteBlob ABlob)
{
    if (!ABlob) return 0;
    return sqlite3_blob_bytes(static_cast<sqlite3_blob*>(ABlob));
}

int __stdcall LumiSqlite_BlobReopen(HSQLiteBlob ABlob, int64_t ARowId)
{
    if (!ABlob) return LumiSqlite_MISUSE;
    return sqlite3_blob_reopen(static_cast<sqlite3_blob*>(ABlob), ARowId);
}

/* ══════════════════════════════════════════════════════════════════
   User-defined function bridge callbacks
   ══════════════════════════════════════════════════════════════════ */

static void ScalarBridge(sqlite3_context* ACtx, int AArgc, sqlite3_value** AArgv)
{
    auto* LData = static_cast<UserFuncData*>(sqlite3_user_data(ACtx));
    if (LData && LData->scalarFunc)
        LData->scalarFunc(static_cast<HSQLiteContext>(ACtx), AArgc,
                           reinterpret_cast<HSQLiteValue*>(AArgv), LData->userData);
}

static void AggStepBridge(sqlite3_context* ACtx, int AArgc, sqlite3_value** AArgv)
{
    auto* LData = static_cast<UserFuncData*>(sqlite3_user_data(ACtx));
    if (LData && LData->stepFunc)
        LData->stepFunc(static_cast<HSQLiteContext>(ACtx), AArgc,
                         reinterpret_cast<HSQLiteValue*>(AArgv), LData->userData);
}

static void AggFinalBridge(sqlite3_context* ACtx)
{
    auto* LData = static_cast<UserFuncData*>(sqlite3_user_data(ACtx));
    if (LData && LData->finalFunc)
        LData->finalFunc(static_cast<HSQLiteContext>(ACtx), LData->userData);
}

/* ══════════════════════════════════════════════════════════════════
   API — User-Defined Functions
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_CreateScalarFunction(HSQLiteDB ADB, const wchar_t* AName,
                                          int ANArgs, TSQLiteScalarFunc AFunc,
                                          void* AUserData)
{
    if (!ADB || !AName) return LumiSqlite_MISUSE;
    auto* LDB = static_cast<SQLiteDB*>(ADB);

    auto* LData = new UserFuncData();
    LData->scalarFunc = AFunc;
    LData->stepFunc = nullptr;
    LData->finalFunc = nullptr;
    LData->userData = AUserData;
    LDB->userFuncs.push_back(LData);

    std::string LName = WideToUtf8(AName);
    int LRC = sqlite3_create_function(LDB->primary, LName.c_str(), ANArgs,
                                       SQLITE_UTF8, LData, ScalarBridge, nullptr, nullptr);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return LRC;
    }

    return LumiSqlite_OK;
}

int __stdcall LumiSqlite_CreateAggregateFunction(HSQLiteDB ADB, const wchar_t* AName,
                                             int ANArgs,
                                             TSQLiteAggStepFunc AStep,
                                             TSQLiteAggFinalFunc AFinal,
                                             void* AUserData)
{
    if (!ADB || !AName) return LumiSqlite_MISUSE;
    auto* LDB = static_cast<SQLiteDB*>(ADB);

    auto* LData = new UserFuncData();
    LData->scalarFunc = nullptr;
    LData->stepFunc = AStep;
    LData->finalFunc = AFinal;
    LData->userData = AUserData;
    LDB->userFuncs.push_back(LData);

    std::string LName = WideToUtf8(AName);
    int LRC = sqlite3_create_function(LDB->primary, LName.c_str(), ANArgs,
                                       SQLITE_UTF8, LData, nullptr, AggStepBridge, AggFinalBridge);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return LRC;
    }

    return LumiSqlite_OK;
}

int __stdcall LumiSqlite_DeleteFunction(HSQLiteDB ADB, const wchar_t* AName, int ANArgs)
{
    if (!ADB || !AName) return LumiSqlite_MISUSE;
    auto* LDB = static_cast<SQLiteDB*>(ADB);

    std::string LName = WideToUtf8(AName);
    int LRC = sqlite3_create_function(LDB->primary, LName.c_str(), ANArgs,
                                       SQLITE_UTF8, nullptr, nullptr, nullptr, nullptr);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return LRC;
    }

    return LumiSqlite_OK;
}

/* ── Value getters ── */

int __stdcall LumiSqlite_ValueType(HSQLiteValue AVal)
{
    if (!AVal) return LumiSqlite_NULL;
    return sqlite3_value_type(static_cast<sqlite3_value*>(AVal));
}

int64_t __stdcall LumiSqlite_ValueInt64(HSQLiteValue AVal)
{
    if (!AVal) return 0;
    return sqlite3_value_int64(static_cast<sqlite3_value*>(AVal));
}

double __stdcall LumiSqlite_ValueDouble(HSQLiteValue AVal)
{
    if (!AVal) return 0.0;
    return sqlite3_value_double(static_cast<sqlite3_value*>(AVal));
}

const wchar_t* __stdcall LumiSqlite_ValueText(HSQLiteValue AVal)
{
    if (!AVal) return L"";
    const void* LText = sqlite3_value_text16(static_cast<sqlite3_value*>(AVal));
    return LText ? static_cast<const wchar_t*>(LText) : L"";
}

const void* __stdcall LumiSqlite_ValueBlob(HSQLiteValue AVal)
{
    if (!AVal) return nullptr;
    return sqlite3_value_blob(static_cast<sqlite3_value*>(AVal));
}

int __stdcall LumiSqlite_ValueBytes(HSQLiteValue AVal)
{
    if (!AVal) return 0;
    return sqlite3_value_bytes(static_cast<sqlite3_value*>(AVal));
}

/* ── Result setters ── */

void __stdcall LumiSqlite_ResultNull(HSQLiteContext ACtx)
{
    if (!ACtx) return;
    sqlite3_result_null(static_cast<sqlite3_context*>(ACtx));
}

void __stdcall LumiSqlite_ResultInt64(HSQLiteContext ACtx, int64_t AValue)
{
    if (!ACtx) return;
    sqlite3_result_int64(static_cast<sqlite3_context*>(ACtx), AValue);
}

void __stdcall LumiSqlite_ResultDouble(HSQLiteContext ACtx, double AValue)
{
    if (!ACtx) return;
    sqlite3_result_double(static_cast<sqlite3_context*>(ACtx), AValue);
}

void __stdcall LumiSqlite_ResultText(HSQLiteContext ACtx, const wchar_t* AValue)
{
    if (!ACtx) return;
    if (!AValue)
    {
        sqlite3_result_null(static_cast<sqlite3_context*>(ACtx));
        return;
    }
    sqlite3_result_text16(static_cast<sqlite3_context*>(ACtx), AValue,
                           -1, SQLITE_TRANSIENT);
}

void __stdcall LumiSqlite_ResultBlob(HSQLiteContext ACtx, const void* AData, int ASize)
{
    if (!ACtx) return;
    if (!AData || ASize <= 0)
    {
        sqlite3_result_null(static_cast<sqlite3_context*>(ACtx));
        return;
    }
    sqlite3_result_blob(static_cast<sqlite3_context*>(ACtx), AData, ASize, SQLITE_TRANSIENT);
}

void __stdcall LumiSqlite_ResultError(HSQLiteContext ACtx, const wchar_t* AMsg)
{
    if (!ACtx) return;
    if (!AMsg)
    {
        sqlite3_result_error16(static_cast<sqlite3_context*>(ACtx), L"Error", -1);
        return;
    }
    sqlite3_result_error16(static_cast<sqlite3_context*>(ACtx), AMsg, -1);
}

/* ── Aggregate context ── */

void* __stdcall LumiSqlite_AggregateContext(HSQLiteContext ACtx, int ASize)
{
    if (!ACtx) return nullptr;
    return sqlite3_aggregate_context(static_cast<sqlite3_context*>(ACtx), ASize);
}

/* ══════════════════════════════════════════════════════════════════
   API — User-Defined Collation
   ══════════════════════════════════════════════════════════════════ */

static int CollationBridge(void* AUserData, int ALenA, const void* AA,
                            int ALenB, const void* AB)
{
    auto* LData = static_cast<UserCollData*>(AUserData);
    if (LData && LData->func)
        return LData->func(LData->userData, ALenA, AA, ALenB, AB);
    return 0;
}

int __stdcall LumiSqlite_CreateCollation(HSQLiteDB ADB, const wchar_t* AName,
                                     TSQLiteCollationFunc AFunc, void* AUserData)
{
    if (!ADB || !AName) return LumiSqlite_MISUSE;
    auto* LDB = static_cast<SQLiteDB*>(ADB);

    auto* LData = new UserCollData();
    LData->func = AFunc;
    LData->userData = AUserData;
    LDB->userColls.push_back(LData);

    std::string LName = WideToUtf8(AName);
    int LRC = sqlite3_create_collation(LDB->primary, LName.c_str(), SQLITE_UTF16,
                                        LData, CollationBridge);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return LRC;
    }

    return LumiSqlite_OK;
}

/* ══════════════════════════════════════════════════════════════════
   API — Hooks (Update, Commit, Rollback)
   ══════════════════════════════════════════════════════════════════ */

static void UpdateHookBridge(void* AUserData, int AOperation,
                              const char* ADatabase, const char* ATable,
                              sqlite3_int64 ARowId)
{
    auto* LDB = static_cast<SQLiteDB*>(AUserData);
    if (LDB && LDB->updateCb)
    {
        std::wstring LDatabase = Utf8ToWide(ADatabase);
        std::wstring LTable = Utf8ToWide(ATable);
        LDB->updateCb(LDB->updateUserData, AOperation,
                       LDatabase.c_str(), LTable.c_str(), ARowId);
    }
}

static int CommitHookBridge(void* AUserData)
{
    auto* LDB = static_cast<SQLiteDB*>(AUserData);
    if (LDB && LDB->commitCb)
        return LDB->commitCb(LDB->commitUserData);
    return 0;
}

static void RollbackHookBridge(void* AUserData)
{
    auto* LDB = static_cast<SQLiteDB*>(AUserData);
    if (LDB && LDB->rollbackCb)
        LDB->rollbackCb(LDB->rollbackUserData);
}

void __stdcall LumiSqlite_SetUpdateHook(HSQLiteDB ADB, TSQLiteUpdateCallback ACb,
                                    void* AUserData)
{
    if (!ADB) return;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    LDB->updateCb = ACb;
    LDB->updateUserData = AUserData;

    if (ACb)
        sqlite3_update_hook(LDB->primary, UpdateHookBridge, LDB);
    else
        sqlite3_update_hook(LDB->primary, nullptr, nullptr);
}

void __stdcall LumiSqlite_SetCommitHook(HSQLiteDB ADB, TSQLiteCommitCallback ACb,
                                    void* AUserData)
{
    if (!ADB) return;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    LDB->commitCb = ACb;
    LDB->commitUserData = AUserData;

    if (ACb)
        sqlite3_commit_hook(LDB->primary, CommitHookBridge, LDB);
    else
        sqlite3_commit_hook(LDB->primary, nullptr, nullptr);
}

void __stdcall LumiSqlite_SetRollbackHook(HSQLiteDB ADB, TSQLiteRollbackCallback ACb,
                                      void* AUserData)
{
    if (!ADB) return;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    LDB->rollbackCb = ACb;
    LDB->rollbackUserData = AUserData;

    if (ACb)
        sqlite3_rollback_hook(LDB->primary, RollbackHookBridge, LDB);
    else
        sqlite3_rollback_hook(LDB->primary, nullptr, nullptr);
}

/* ══════════════════════════════════════════════════════════════════
   API — Serialize / Deserialize
   ══════════════════════════════════════════════════════════════════ */

void* __stdcall LumiSqlite_Serialize(HSQLiteDB ADB, int64_t* AOutSize)
{
    if (!ADB || !AOutSize) return nullptr;
    auto* LDB = static_cast<SQLiteDB*>(ADB);

    sqlite3_int64 LSize = 0;
    unsigned char* LData = sqlite3_serialize(LDB->primary, "main", &LSize, 0);

    *AOutSize = LSize;
    return static_cast<void*>(LData);
}

int __stdcall LumiSqlite_Deserialize(HSQLiteDB ADB, const void* AData, int64_t ASize)
{
    if (!ADB || !AData || ASize <= 0) return LumiSqlite_MISUSE;
    auto* LDB = static_cast<SQLiteDB*>(ADB);

    /* SQLite takes ownership of the buffer for SQLITE_DESERIALIZE_FREEONCLOSE,
       so we must allocate a copy with sqlite3_malloc64. */
    unsigned char* LCopy = static_cast<unsigned char*>(sqlite3_malloc64(ASize));
    if (!LCopy)
        return LumiSqlite_NOMEM;

    memcpy(LCopy, AData, static_cast<size_t>(ASize));

    int LRC = sqlite3_deserialize(LDB->primary, "main", LCopy, ASize, ASize,
                                   SQLITE_DESERIALIZE_FREEONCLOSE | SQLITE_DESERIALIZE_RESIZEABLE);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return LRC;
    }

    return LumiSqlite_OK;
}

void __stdcall LumiSqlite_Free(void* APtr)
{
    if (APtr)
        sqlite3_free(APtr);
}

/* ══════════════════════════════════════════════════════════════════
   Comment / Metadata
   ══════════════════════════════════════════════════════════════════ */

int __stdcall LumiSqlite_CommentExists(HSQLiteDB ADB)
{
    if (!ADB) return 0;
    return MetaCommentExists(static_cast<SQLiteDB*>(ADB)) ? 1 : 0;
}

int __stdcall LumiSqlite_CommentEnsure(HSQLiteDB ADB)
{
    if (!ADB) return LumiSqlite_MISUSE;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    int LRC = MetaCommentEnsure(LDB);
    if (LRC != SQLITE_OK)
        SetErrorFromDB(LDB, LDB->primary);
    return LRC;
}

int __stdcall LumiSqlite_CommentSet(HSQLiteDB ADB, const wchar_t* AType,
                                const wchar_t* AName, const wchar_t* ASubName,
                                const wchar_t* AComment)
{
    if (!ADB) return LumiSqlite_MISUSE;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    int LRC = MetaCommentSet(LDB, AType, AName, ASubName, AComment);
    if (LRC != SQLITE_OK)
        SetErrorFromDB(LDB, LDB->primary);
    return LRC;
}

int __stdcall LumiSqlite_CommentGet(HSQLiteDB ADB, const wchar_t* AType,
                                const wchar_t* AName, const wchar_t* ASubName,
                                wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    auto LResult = MetaCommentGet(LDB, AType, AName, ASubName);
    return CopyToBuffer(LResult, ABuf, ABufLen);
}

int __stdcall LumiSqlite_CommentList(HSQLiteDB ADB, const wchar_t* AType,
                                 const wchar_t* AName,
                                 wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    auto* LDB = static_cast<SQLiteDB*>(ADB);
    auto LResult = MetaCommentList(LDB, AType, AName);
    return CopyToBuffer(LResult, ABuf, ABufLen);
}

/* ── Recovery ── */

int __stdcall LumiSqlite_Recover(const wchar_t* ASrcPath,
                             const wchar_t* ADestPath,
                             const wchar_t* APassword,
                             wchar_t* ABuf, int ABufLen)
{
    if (!ASrcPath || !ADestPath) return LumiSqlite_MISUSE;

    /* 손상된 파일은 읽기만 하고, 결과는 다 되었을 때만 제 이름이 된다. */
    NewDatabaseFile LFile(ADestPath);
    auto LSrc = WideToUtf8(ASrcPath);
    bool LKeyed = APassword && APassword[0];
    auto LPassword = LKeyed ? WideToUtf8(APassword) : std::string();

    auto LReport = [&](const std::string& AText) { CopyToBuffer(Utf8ToWide(AText.c_str()), ABuf, ABufLen); };

    sqlite3* LSrcDB = nullptr;
    int LRC = sqlite3_open_v2(LSrc.c_str(), &LSrcDB,
        SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nullptr);
    if (LRC != SQLITE_OK) {
        LReport(sqlite3_errmsg(LSrcDB));
        sqlite3_close(LSrcDB);
        return LRC;
    }
    sqlite3_busy_timeout(LSrcDB, BUSY_TIMEOUT_MS);

    if (LKeyed) {
        /* 쪽마다 있는 검사 값이 맞지 않으면 그 쪽 전체를 못 읽는다. 손상된 쪽도 읽히는 데까지 읽는다. */
        sqlite3mc_config(LSrcDB, "hmac_check", 0);
        sqlite3_key(LSrcDB, LPassword.c_str(), static_cast<int>(LPassword.size()));
        if (HasPlainStart(LSrcDB)) {
            LReport("file is not a database: the file is not encrypted, but a password was given");
            sqlite3_close(LSrcDB);
            return SQLITE_NOTADB;
        }
        /* 검사 값을 보지 않으므로 틀린 비밀번호로 푼 난수도 읽힌다. 그것이 우연히 표의 쪽처럼 보이면 쓰레기를 건졌다고
           하게 되니, 이 비밀번호로 온전한 쪽이 하나라도 있는지 먼저 본다. */
        if (lumi_sqlite3_key_fits(LSrcDB) == 0) {
            LReport("Recovery error: nothing could be read: the password is wrong, or the file is too damaged");
            sqlite3_close(LSrcDB);
            return LumiSqlite_ERROR;
        }
    }

    /* 암호화된 파일에서 건진 것도 같은 비밀번호로 암호화한다. sqlite3_recover 는 결과 파일을 스스로 열어 열쇠를 줄 수
       없으므로, 문장으로 받아 우리 연결에서 실행한다. */
    sqlite3* LDestDB = nullptr;
    sqlite3_recover* LRecover = nullptr;
    if (LKeyed) {
        LRC = sqlite3_open_v2(LFile.TempName().c_str(), &LDestDB, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nullptr);
        if (LRC == SQLITE_OK)
            LRC = sqlite3_key(LDestDB, LPassword.c_str(), static_cast<int>(LPassword.size()));
        if (LRC == SQLITE_OK)
            LRC = sqlite3_exec(LDestDB, "PRAGMA temp_store=MEMORY", nullptr, nullptr, nullptr);
        if (LRC != SQLITE_OK) {
            LReport(std::string("Recovery error: ") + sqlite3_errmsg(LDestDB));
            sqlite3_close(LDestDB);
            sqlite3_close(LSrcDB);
            return LRC;
        }
        LRecover = sqlite3_recover_init_sql(LSrcDB, "main",
            [](void* ADest, const char* ASql) {
                return sqlite3_exec(static_cast<sqlite3*>(ADest), ASql, nullptr, nullptr, nullptr);
            }, LDestDB);
    } else {
        LRecover = sqlite3_recover_init(LSrcDB, "main", LFile.TempName().c_str());
    }
    if (!LRecover) {
        LReport("Failed to init recovery");
        sqlite3_close(LDestDB);
        sqlite3_close(LSrcDB);
        return LumiSqlite_ERROR;
    }

    sqlite3_recover_config(LRecover, SQLITE_RECOVER_LOST_AND_FOUND, (void*)"lost_and_found");
    /* 중간 상태를 담는 DB(스키마가 들어간다)를 임시 파일로 내리지 않는다. */
    sqlite3_recover_config(LRecover, 789, (void*)":memory:");

    LRC = sqlite3_recover_run(LRecover);
    std::string LError;
    if (LRC != SQLITE_OK) {
        const char* LText = sqlite3_recover_errmsg(LRecover);
        LError = LText ? LText : sqlite3_errstr(LRC);
        if (LDestDB && sqlite3_errcode(LDestDB) != SQLITE_OK)
            LError += std::string(" (") + sqlite3_errmsg(LDestDB) + ")";
    }
    sqlite3_recover_finish(LRecover);
    sqlite3_close(LDestDB);
    sqlite3_close(LSrcDB);

    /* 아무것도 건지지 못한 빈 파일을 성공이라고 하지 않는다: 틀린 비밀번호가 그렇다. */
    if (LError.empty()) {
        sqlite3* LMade = nullptr;
        bool LFound = false;
        if (sqlite3_open_v2(LFile.TempName().c_str(), &LMade, SQLITE_OPEN_READONLY, nullptr) == SQLITE_OK) {
            if (LKeyed)
                sqlite3_key(LMade, LPassword.c_str(), static_cast<int>(LPassword.size()));
            sqlite3_exec(LMade, "SELECT 1 FROM sqlite_master LIMIT 1",
                [](void* AFound, int, char**, char**) { *static_cast<bool*>(AFound) = true; return 0; }, &LFound, nullptr);
        }
        sqlite3_close(LMade);
        if (!LFound)
            LError = LKeyed ? "nothing could be read: the password is wrong, or the file is too damaged"
                : "nothing could be read: the file is encrypted (give its password), or too damaged";
    }
    if (LError.empty())
        LError = LFile.Replace();

    LReport(LError.empty() ? "Recovery completed successfully." : "Recovery error: " + LError);
    return LError.empty() ? LumiSqlite_OK : LumiSqlite_ERROR;
}
