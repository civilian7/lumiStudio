/**
 * lumisqlite_vtab.cpp — Virtual Table Bridge
 *
 * Delphi 측 데이터셋(TSCMemoryDataSet 등)을 sqlite3 가상 테이블로 노출하는
 * "sc_dataset" 모듈 구현 + LumiSqlite_RegisterVTab/UnregisterVTab export.
 *
 * 읽기 전용(xUpdate 미구현) · 풀스캔(xBestIndex 상수 비용) · temp 스키마
 * (연결 로컬) · 콜백(TSCVTabRowCountFn/TSCVTabGetCellFn)으로 셀 데이터를
 * 그때그때 공급받는 방식이라 별도 데이터 복제가 없다.
 */

#include "lumisqlite_internal.h"
#include <cstring>

/* ══════════════════════════════════════════════════════════════════
   식별자 / 리터럴 이스케이프 (lumisqlite.cpp 의 동명 헬퍼와 동일 규칙 —
   파일 분리로 인해 static 헬퍼를 공유할 수 없어 이 파일 전용으로 재구현)
   ══════════════════════════════════════════════════════════════════ */

/* 문자열 리터럴('...') 안의 ' 를 '' 로 이스케이프 */
static std::wstring VTabEscapeLiteral(const std::wstring& AStr)
{
    std::wstring LResult;
    LResult.reserve(AStr.size());
    for (wchar_t C : AStr)
    {
        if (C == L'\'')
            LResult += L"''";
        else
            LResult += C;
    }
    return LResult;
}

/* 식별자("...") 안의 " 를 "" 로 이스케이프 */
static std::wstring VTabEscapeIdent(const std::wstring& AStr)
{
    std::wstring LResult;
    LResult.reserve(AStr.size());
    for (wchar_t C : AStr)
    {
        if (C == L'"')
            LResult += L"\"\"";
        else
            LResult += C;
    }
    return LResult;
}

/* CREATE VIRTUAL TABLE 모듈 인자로 전달된 텍스트(따옴표 포함 원문)에서
   감싼 따옴표(' 또는 ")를 벗기고 이중 따옴표 이스케이프를 복원한다.
   sqlite 는 모듈 인자를 파싱하지 않고 원문 그대로 argv 에 넘기므로
   여기서 직접 dequote 해야 한다(csv.c 등 sqlite 확장 모듈의 관례와 동일). */
static std::string VTabDequote(const std::string& AStr)
{
    if (AStr.size() >= 2)
    {
        const char LQuote = AStr.front();
        if ((LQuote == '\'' || LQuote == '"') && AStr.back() == LQuote)
        {
            std::string LInner = AStr.substr(1, AStr.size() - 2);
            std::string LResult;
            LResult.reserve(LInner.size());
            for (size_t I = 0; I < LInner.size(); ++I)
            {
                if (LInner[I] == LQuote && I + 1 < LInner.size() && LInner[I + 1] == LQuote)
                {
                    LResult += LQuote;
                    ++I;
                }
                else
                {
                    LResult += LInner[I];
                }
            }
            return LResult;
        }
    }
    return AStr;
}

/* ══════════════════════════════════════════════════════════════════
   가상 테이블 인스턴스 / 커서
   ══════════════════════════════════════════════════════════════════ */

struct SCVTab {
    sqlite3_vtab base;
    SCVTabState* state;
};

struct SCVTabCursor {
    sqlite3_vtab_cursor base;
    sqlite3_int64       row;
};

/* ══════════════════════════════════════════════════════════════════
   "sc_dataset" 모듈 콜백
   ══════════════════════════════════════════════════════════════════ */

/* xCreate/xConnect 공용 — 영속 저장소가 없는 순수 콜백 브리지라 두 단계를
   구분할 필요가 없다(둘 다 같은 로직: 키로 상태 조회 후 스키마 선언). */
static int SCVTabConnect(sqlite3* ADb, void* AAux, int AArgc, const char* const* AArgv,
                          sqlite3_vtab** AOutVTab, char** AOutErr)
{
    auto* LDB = static_cast<SQLiteDB*>(AAux);

    /* argv[0]=모듈명, argv[1]=DB명("temp"), argv[2]=테이블명, argv[3]=조회 키(인용) */
    if (AArgc < 4)
    {
        *AOutErr = sqlite3_mprintf("sc_dataset: 등록 키 인자가 필요합니다");
        return SQLITE_ERROR;
    }

    const std::string LKeyUtf8 = VTabDequote(AArgv[3]);
    const std::wstring LKey = Utf8ToWide(LKeyUtf8.c_str());

    SCVTabState* LState = nullptr;
    {
        std::lock_guard<std::mutex> LLock(LDB->vtabMutex);
        for (auto* p : LDB->vtabs)
        {
            if (p->tableName == LKey)
            {
                LState = p;
                break;
            }
        }
    }

    if (!LState)
    {
        *AOutErr = sqlite3_mprintf("sc_dataset: 등록되지 않은 테이블입니다: %s", LKeyUtf8.c_str());
        return SQLITE_ERROR;
    }

    const std::string LSchema = "CREATE TABLE x(" + WideToUtf8(LState->columnDecls.c_str()) + ")";
    int LRC = sqlite3_declare_vtab(ADb, LSchema.c_str());
    if (LRC != SQLITE_OK)
        return LRC;

    auto* LVTab = new SCVTab();
    std::memset(&LVTab->base, 0, sizeof(LVTab->base));
    LVTab->state = LState;

    *AOutVTab = &LVTab->base;
    return SQLITE_OK;
}

/* xDisconnect/xDestroy 공용 — 디스크에 별도로 만든 섀도 테이블이 없으므로
   연결 해제와 파괴가 동일하게 인스턴스 메모리만 반환하면 된다. */
static int SCVTabDisconnect(sqlite3_vtab* AVTab)
{
    delete reinterpret_cast<SCVTab*>(AVTab);
    return SQLITE_OK;
}

/* 풀스캔 전용 — 제약조건을 활용하지 않고 항상 선형 스캔 비용을 보고한다. */
static int SCVTabBestIndex(sqlite3_vtab* /*AVTab*/, sqlite3_index_info* AIndexInfo)
{
    AIndexInfo->idxNum = 0;
    AIndexInfo->idxStr = nullptr;
    AIndexInfo->needToFreeIdxStr = 0;
    AIndexInfo->orderByConsumed = 0;
    AIndexInfo->estimatedCost = 1000000.0;
    AIndexInfo->estimatedRows = 1000000;
    return SQLITE_OK;
}

static int SCVTabOpen(sqlite3_vtab* AVTab, sqlite3_vtab_cursor** AOutCursor)
{
    auto* LCursor = new SCVTabCursor();
    std::memset(&LCursor->base, 0, sizeof(LCursor->base));
    /* SQLite 코어는 xCreate/xConnect 후 pModule 은 자동 채우지만, 커서의
       pVtab 은 자동 설정하지 않는다(dbdata.c dbdataOpen 실측) — 직접 설정. */
    LCursor->base.pVtab = AVTab;
    LCursor->row = 0;

    *AOutCursor = &LCursor->base;
    return SQLITE_OK;
}

static int SCVTabClose(sqlite3_vtab_cursor* ACursor)
{
    delete reinterpret_cast<SCVTabCursor*>(ACursor);
    return SQLITE_OK;
}

static int SCVTabFilter(sqlite3_vtab_cursor* ACursor, int /*AIdxNum*/, const char* /*AIdxStr*/,
                         int /*AArgc*/, sqlite3_value** /*AArgv*/)
{
    reinterpret_cast<SCVTabCursor*>(ACursor)->row = 0;
    return SQLITE_OK;
}

static int SCVTabNext(sqlite3_vtab_cursor* ACursor)
{
    ++reinterpret_cast<SCVTabCursor*>(ACursor)->row;
    return SQLITE_OK;
}

static int SCVTabEof(sqlite3_vtab_cursor* ACursor)
{
    auto* LCur = reinterpret_cast<SCVTabCursor*>(ACursor);
    auto* LVTab = reinterpret_cast<SCVTab*>(ACursor->pVtab);
    const long long LRowCount = LVTab->state->rowCountFn(LVTab->state->ctx);
    return LCur->row >= LRowCount ? 1 : 0;
}

static int SCVTabColumn(sqlite3_vtab_cursor* ACursor, sqlite3_context* AContext, int AiCol)
{
    auto* LCur = reinterpret_cast<SCVTabCursor*>(ACursor);
    auto* LVTab = reinterpret_cast<SCVTab*>(ACursor->pVtab);

    long long LInt = 0;
    double LDbl = 0.0;
    const wchar_t* LText = nullptr;
    const int LType = LVTab->state->getCellFn(LVTab->state->ctx, LCur->row, AiCol, &LInt, &LDbl, &LText);

    switch (LType)
    {
        case 1:
            sqlite3_result_int64(AContext, LInt);
            break;
        case 2:
            sqlite3_result_double(AContext, LDbl);
            break;
        case 3:
            /* 콜백이 반환한 포인터는 다음 콜백 호출까지만 유효 — SQLITE_TRANSIENT
               로 sqlite3 내부에 즉시 복사시켜 수명 문제를 없앤다. */
            sqlite3_result_text16(AContext, LText ? LText : L"", -1, SQLITE_TRANSIENT);
            break;
        default:
            sqlite3_result_null(AContext);
            break;
    }

    return SQLITE_OK;
}

static int SCVTabRowid(sqlite3_vtab_cursor* ACursor, sqlite3_int64* AOutRowid)
{
    *AOutRowid = reinterpret_cast<SCVTabCursor*>(ACursor)->row;
    return SQLITE_OK;
}

/* sqlite3.h 의 struct sqlite3_module 필드 순서(iVersion 다음 xCreate..xIntegrity)
   그대로 위치 기반 초기화. xUpdate 이하 모두 nullptr → SQLite 가 자동으로
   SQLITE_READONLY 처리(읽기 전용 가상 테이블). */
static const sqlite3_module gSCVTabModule = {
    1,                    // iVersion
    SCVTabConnect,        // xCreate
    SCVTabConnect,        // xConnect
    SCVTabBestIndex,      // xBestIndex
    SCVTabDisconnect,     // xDisconnect
    SCVTabDisconnect,     // xDestroy
    SCVTabOpen,           // xOpen
    SCVTabClose,          // xClose
    SCVTabFilter,         // xFilter
    SCVTabNext,           // xNext
    SCVTabEof,            // xEof
    SCVTabColumn,         // xColumn
    SCVTabRowid,          // xRowid
    nullptr,              // xUpdate (읽기 전용)
    nullptr,              // xBegin
    nullptr,              // xSync
    nullptr,              // xCommit
    nullptr,              // xRollback
    nullptr,              // xFindFunction
    nullptr,              // xRename
    nullptr,              // xSavepoint
    nullptr,              // xRelease
    nullptr,              // xRollbackTo
    nullptr,              // xShadowName
    nullptr,              // xIntegrity
};

/* ══════════════════════════════════════════════════════════════════
   API — Virtual Table Bridge
   ══════════════════════════════════════════════════════════════════ */

/* 지정 연결에 "sc_dataset" 모듈을 (아직 안 됐다면) 등록한다. */
static int EnsureModuleRegistered(SQLiteDB* ADB, sqlite3* AConn, bool* AFlag)
{
    if (!AConn || *AFlag)
        return SQLITE_OK;

    const int LRC = sqlite3_create_module_v2(AConn, "sc_dataset", &gSCVTabModule, ADB, nullptr);
    if (LRC == SQLITE_OK)
        *AFlag = true;

    return LRC;
}

LUMI_API int __stdcall LumiSqlite_RegisterVTab(HSQLiteDB ADB, const wchar_t* ATableName,
                                         const wchar_t* AColumnDecls, void* ACtx,
                                         TSCVTabRowCountFn ARowCount,
                                         TSCVTabGetCellFn AGetCell)
{
    if (!ADB || !ATableName || !*ATableName || !AColumnDecls || !*AColumnDecls || !ARowCount || !AGetCell)
        return LumiSqlite_MISUSE;

    auto* LDB = static_cast<SQLiteDB*>(ADB);
    const std::wstring LName = ATableName;

    {
        std::lock_guard<std::mutex> LLock(LDB->vtabMutex);
        for (auto* p : LDB->vtabs)
        {
            if (p->tableName == LName)
            {
                SetError(LDB, LumiSqlite_ERROR, L"이미 등록된 가상 테이블입니다");
                return LumiSqlite_ERROR;
            }
        }
    }

    /* 모듈은 연결당 1회만 등록 — 질의가 LumiSqlite_PreparePrimary(primary,
       TSCQuery 의 실제 질의 경로 — SCSQLite3.Query.pas 실측) 를 쓰든
       LumiSqlite_Prepare(meta, Export/Reference 경로) 를 쓰든 가상 테이블이
       보이도록 두 연결 모두에 등록한다. */
    int LRC = EnsureModuleRegistered(LDB, LDB->primary, &LDB->vtabModulePrimary);
    if (LRC != SQLITE_OK)
    {
        SetErrorFromDB(LDB, LDB->primary);
        return LRC;
    }

    /* meta 는 LumiSqlite_OPEN_META 로 연 DB 에만 있다 — 없으면 primary 한 벌뿐이므로
       위에서 이미 등록했다(중복 등록 방지). */
    if (LDB->meta)
    {
        LRC = EnsureModuleRegistered(LDB, LDB->meta, &LDB->vtabModuleWorker);
        if (LRC != SQLITE_OK)
        {
            SetErrorFromDB(LDB, LDB->meta);
            return LRC;
        }
    }

    auto* LState = new SCVTabState();
    LState->tableName = LName;
    LState->columnDecls = AColumnDecls;
    LState->ctx = ACtx;
    LState->rowCountFn = ARowCount;
    LState->getCellFn = AGetCell;

    {
        std::lock_guard<std::mutex> LLock(LDB->vtabMutex);
        LDB->vtabs.push_back(LState);
    }

    /* CREATE VIRTUAL TABLE temp."<name>" USING sc_dataset('<key>')
       — 이름은 식별자로, 키(=같은 이름)는 문자열 리터럴로 각각 이스케이프. */
    std::wstring LSql = L"CREATE VIRTUAL TABLE temp.\"";
    LSql += VTabEscapeIdent(LName);
    LSql += L"\" USING sc_dataset('";
    LSql += VTabEscapeLiteral(LName);
    LSql += L"')";
    const std::string LSqlUtf8 = WideToUtf8(LSql.c_str());

    char* LErr = nullptr;
    int LRCPrimary = SQLITE_OK;
    if (LDB->primary)
    {
        LRCPrimary = sqlite3_exec(LDB->primary, LSqlUtf8.c_str(), nullptr, nullptr, &LErr);
        if (LRCPrimary != SQLITE_OK)
        {
            SetError(LDB, LRCPrimary, LErr ? LErr : sqlite3_errmsg(LDB->primary));
            if (LErr)
            {
                sqlite3_free(LErr);
                LErr = nullptr;
            }
        }
    }

    int LRCWorker = SQLITE_OK;
    if (LRCPrimary == SQLITE_OK && LDB->meta)
    {
        LRCWorker = sqlite3_exec(LDB->meta, LSqlUtf8.c_str(), nullptr, nullptr, &LErr);
        if (LRCWorker != SQLITE_OK)
        {
            SetError(LDB, LRCWorker, LErr ? LErr : sqlite3_errmsg(LDB->meta));
            if (LErr)
            {
                sqlite3_free(LErr);
                LErr = nullptr;
            }
        }
    }

    if (LRCPrimary != SQLITE_OK || LRCWorker != SQLITE_OK)
    {
        /* 부분 성공 방지 — primary 에는 생성됐는데 meta 는 실패한 경우
           되돌려서 두 연결의 가시성을 항상 일치시킨다. */
        int LRollbackRC = SQLITE_OK;
        if (LRCPrimary == SQLITE_OK && LDB->primary)
        {
            const std::wstring LDrop = L"DROP TABLE temp.\"" + VTabEscapeIdent(LName) + L"\"";
            LRollbackRC = sqlite3_exec(LDB->primary, WideToUtf8(LDrop.c_str()).c_str(), nullptr, nullptr, nullptr);
        }

        if (LRollbackRC != SQLITE_OK)
        {
            /* 롤백 DROP 실패 — primary 스키마에 vtab 이 여전히 살아있으므로
               state 를 registry 에 남겨 UAF 를 피한다(LumiSqlite_UnregisterVTab 주석 참조). */
            return LRCPrimary != SQLITE_OK ? LRCPrimary : LRCWorker;
        }

        {
            std::lock_guard<std::mutex> LLock(LDB->vtabMutex);
            for (auto LIt = LDB->vtabs.begin(); LIt != LDB->vtabs.end(); ++LIt)
            {
                if (*LIt == LState)
                {
                    LDB->vtabs.erase(LIt);
                    break;
                }
            }
        }
        delete LState;

        return LRCPrimary != SQLITE_OK ? LRCPrimary : LRCWorker;
    }

    ClearError(LDB);
    return LumiSqlite_OK;
}

LUMI_API int __stdcall LumiSqlite_UnregisterVTab(HSQLiteDB ADB, const wchar_t* ATableName)
{
    if (!ADB || !ATableName || !*ATableName)
        return LumiSqlite_MISUSE;

    auto* LDB = static_cast<SQLiteDB*>(ADB);
    const std::wstring LName = ATableName;

    /* state 는 DROP 이 양쪽 모두 성공한 뒤에만 registry 에서 제거+delete 한다.
       활성 SELECT 커서가 vtab 을 스캔 중이면 DROP 이 SQLITE_LOCKED 로 정당하게
       실패할 수 있는데, 이때 registry 에서 먼저 지우고 state 를 delete 해버리면
       스키마에 살아있는 SCVTab 이 해제된 state(+해제된 함수 포인터)를 참조하여
       다음 xEof/xColumn 호출에서 UAF 가 발생한다. 따라서 DROP 을 먼저 시도하고,
       실패하면 state 를 registry 에 그대로 남겨 호출자가 유휴 시 재시도할 수 있게 한다. */
    SCVTabState* LState = nullptr;
    {
        std::lock_guard<std::mutex> LLock(LDB->vtabMutex);
        for (auto* LCandidate : LDB->vtabs)
        {
            if (LCandidate->tableName == LName)
            {
                LState = LCandidate;
                break;
            }
        }
    }

    if (!LState)
    {
        SetError(LDB, LumiSqlite_ERROR, L"등록되지 않은 가상 테이블입니다");
        return LumiSqlite_ERROR;
    }

    const std::wstring LDrop = L"DROP TABLE temp.\"" + VTabEscapeIdent(LName) + L"\"";
    const std::string LDropUtf8 = WideToUtf8(LDrop.c_str());

    int LRC = LumiSqlite_OK;
    char* LErr = nullptr;

    if (LDB->primary)
    {
        const int LRCPrimary = sqlite3_exec(LDB->primary, LDropUtf8.c_str(), nullptr, nullptr, &LErr);
        if (LRCPrimary != SQLITE_OK)
        {
            SetError(LDB, LRCPrimary, LErr ? LErr : sqlite3_errmsg(LDB->primary));
            LRC = LRCPrimary;
        }
        if (LErr)
        {
            sqlite3_free(LErr);
            LErr = nullptr;
        }
    }

    if (LDB->meta)
    {
        const int LRCWorker = sqlite3_exec(LDB->meta, LDropUtf8.c_str(), nullptr, nullptr, &LErr);
        if (LRCWorker != SQLITE_OK && LRC == SQLITE_OK)
        {
            SetError(LDB, LRCWorker, LErr ? LErr : sqlite3_errmsg(LDB->meta));
            LRC = LRCWorker;
        }
        if (LErr)
            sqlite3_free(LErr);
    }

    if (LRC != SQLITE_OK)
    {
        /* DROP 실패 — state 를 registry 에 남겨둔다(위 UAF 방지 주석 참조). */
        return LRC;
    }

    {
        std::lock_guard<std::mutex> LLock(LDB->vtabMutex);
        for (auto LIt = LDB->vtabs.begin(); LIt != LDB->vtabs.end(); ++LIt)
        {
            if (*LIt == LState)
            {
                LDB->vtabs.erase(LIt);
                break;
            }
        }
    }
    delete LState;

    ClearError(LDB);
    return LRC;
}
