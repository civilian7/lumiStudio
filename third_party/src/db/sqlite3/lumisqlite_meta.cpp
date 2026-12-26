/**
 * lumisqlite — Metadata API implementation
 *
 * All metadata queries use the primary connection (UI thread).
 * Results are returned as JSON strings.
 */

#include "lumisqlite_internal.h"
#include <functional>
#include <map>
#include <vector>

/* PRAGMA 는 바인드 파라미터를 지원하지 않아 식별자를 문자열 리터럴('...')로 직접
   삽입한다. 리터럴 안의 ' 를 '' 로 이스케이프해 SQL 인젝션·구문오류를 막는다. */
static std::string EscapeSqlLiteral(const std::string& AStr)
{
    std::string LResult;
    LResult.reserve(AStr.size() + 4);
    for (char C : AStr)
    {
        if (C == '\'')
            LResult += "''";
        else
            LResult += C;
    }
    return LResult;
}

/* ── Helper: execute a query and build JSON via callback ── */

using RowCallback = void(*)(sqlite3_stmt* AStmt, std::wstring& AOut, bool AFirst);

/* What is given in place of a list that could not be read, or not to its end: the caller raises it.
   An empty list says that there is nothing. */
static std::wstring MetaFailed(SQLiteDB* ADB)
{
    return L"{\"error\":\"" + JsonEscape(CopyErrorMessage(ADB)) + L"\"}";
}

/* Calls ARow for each row. false: the statement failed, at the start or between two rows. */
static bool ReadRows(SQLiteDB* ADB, const char* ASQL, const wchar_t* AParam,
                     const std::function<void(sqlite3_stmt*)>& ARow)
{
    sqlite3_stmt* LStmt = nullptr;
    int LRC = sqlite3_prepare_v2(ADB->primary, ASQL, -1, &LStmt, nullptr);
    if (LRC == SQLITE_OK)
    {
        if (AParam)
            sqlite3_bind_text(LStmt, 1, WideToUtf8(AParam).c_str(), -1, SQLITE_TRANSIENT);
        while ((LRC = sqlite3_step(LStmt)) == SQLITE_ROW)
            ARow(LStmt);
    }

    bool LWhole = LRC == SQLITE_DONE;
    if (!LWhole)
        SetErrorFromDB(ADB, ADB->primary);
    sqlite3_finalize(LStmt);
    return LWhole;
}

static std::wstring QueryToJsonParam(SQLiteDB* ADB, const char* ASQL,
                                      const wchar_t* AParam, RowCallback ACb)
{
    std::wstring LResult = L"[";
    bool LFirst = true;
    if (!ReadRows(ADB, ASQL, AParam, [&](sqlite3_stmt* S) { ACb(S, LResult, LFirst); LFirst = false; }))
        return MetaFailed(ADB);
    return LResult + L"]";
}

static std::wstring QueryToJson(SQLiteDB* ADB, const char* ASQL, RowCallback ACb)
{
    return QueryToJsonParam(ADB, ASQL, nullptr, ACb);
}

/* ── Helper: get column text as wstring ── */

static std::wstring ColText(sqlite3_stmt* AStmt, int ACol)
{
    const void* LText = sqlite3_column_text16(AStmt, ACol);
    return LText ? static_cast<const wchar_t*>(LText) : L"";
}

static int ColInt(sqlite3_stmt* AStmt, int ACol)
{
    return sqlite3_column_int(AStmt, ACol);
}

/* ══════════════════════════════════════════════════════════════════
   GetTables
   ══════════════════════════════════════════════════════════════════ */

std::wstring MetaGetTables(SQLiteDB* ADB)
{
    return QueryToJson(ADB,
        "SELECT name, type FROM sqlite_master "
        "WHERE type IN ('table','view') AND name NOT LIKE 'sqlite_%' "
        "ORDER BY type, name",
        [](sqlite3_stmt* S, std::wstring& O, bool F)
        {
            if (!F) O += L",";
            O += L"{\"name\":\"" + JsonEscape(ColText(S, 0))
              +  L"\",\"type\":\"" + JsonEscape(ColText(S, 1)) + L"\"}";
        });
}

/* ══════════════════════════════════════════════════════════════════
   GetColumns
   ══════════════════════════════════════════════════════════════════ */

std::wstring MetaGetColumns(SQLiteDB* ADB, const wchar_t* ATable)
{
    /* PRAGMA table_info() doesn't support bind params, so we build SQL */
    std::string LSql = "PRAGMA table_xinfo('" + EscapeSqlLiteral(WideToUtf8(ATable)) + "')";

    return QueryToJson(ADB, LSql.c_str(),
        [](sqlite3_stmt* S, std::wstring& O, bool F)
        {
            if (!F) O += L",";

            std::wstring LName = ColText(S, 1);
            std::wstring LType = ColText(S, 2);
            int LNotNull = ColInt(S, 3);
            std::wstring LDefault = ColText(S, 4);
            int LPK = ColInt(S, 5);

            O += L"{\"name\":\"" + JsonEscape(LName)
              +  L"\",\"type\":\"" + JsonEscape(LType)
              +  L"\",\"notnull\":" + (LNotNull ? L"true" : L"false")
              +  L",\"pk\":" + std::to_wstring(LPK);

            if (sqlite3_column_type(S, 4) == SQLITE_NULL)
                O += L",\"dflt_value\":null";
            else
                O += L",\"dflt_value\":\"" + JsonEscape(LDefault) + L"\"";

            O += L"}";
        });
}

/* ══════════════════════════════════════════════════════════════════
   GetIndexes
   ══════════════════════════════════════════════════════════════════ */

std::wstring MetaGetIndexes(SQLiteDB* ADB, const wchar_t* ATable)
{
    std::string LTableUtf8 = EscapeSqlLiteral(WideToUtf8(ATable));

    /* Step 1: get index list */
    std::string LSql = "PRAGMA index_list('" + LTableUtf8 + "')";

    struct IndexInfo {
        std::wstring name;
        bool unique;
        bool partial;   /* has a WHERE, or a part that is an expression: unique says nothing of the columns alone */
    };

    std::vector<IndexInfo> LIndexes;
    if (!ReadRows(ADB, LSql.c_str(), nullptr, [&](sqlite3_stmt* S)
        { LIndexes.push_back({ ColText(S, 1), ColInt(S, 2) != 0, ColInt(S, 4) != 0 }); }))
        return MetaFailed(ADB);

    /* Step 2: get columns for each index */
    std::wstring LResult = L"[";
    bool LFirst = true;

    for (auto& LIdx : LIndexes)
    {
        if (!LFirst) LResult += L",";
        LFirst = false;

        std::string LIdxSql = "PRAGMA index_info('" + EscapeSqlLiteral(WideToUtf8(LIdx.name.c_str())) + "')";
        std::wstring LCols = L"[";
        bool LColFirst = true;
        if (!ReadRows(ADB, LIdxSql.c_str(), nullptr, [&](sqlite3_stmt* S)
            {
                if (!LColFirst) LCols += L",";
                LColFirst = false;
                if (ColInt(S, 1) == -2) LIdx.partial = true;
                LCols += L"\"" + JsonEscape(ColText(S, 2)) + L"\"";
            }))
            return MetaFailed(ADB);
        LCols += L"]";

        LResult += L"{\"name\":\"" + JsonEscape(LIdx.name)
                +  L"\",\"unique\":" + (LIdx.unique ? L"true" : L"false")
                +  L",\"partial\":" + (LIdx.partial ? L"true" : L"false")
                +  L",\"columns\":" + LCols + L"}";
    }

    LResult += L"]";
    return LResult;
}

/* ══════════════════════════════════════════════════════════════════
   GetForeignKeys
   ══════════════════════════════════════════════════════════════════ */

std::wstring MetaGetForeignKeys(SQLiteDB* ADB, const wchar_t* ATable)
{
    std::string LSql = "PRAGMA foreign_key_list('" + EscapeSqlLiteral(WideToUtf8(ATable)) + "')";

    return QueryToJson(ADB, LSql.c_str(),
        [](sqlite3_stmt* S, std::wstring& O, bool F)
        {
            if (!F) O += L",";
            O += L"{\"from\":\"" + JsonEscape(ColText(S, 3))
              +  L"\",\"table\":\"" + JsonEscape(ColText(S, 2))
              +  L"\",\"to\":\"" + JsonEscape(ColText(S, 4))
              +  L"\",\"on_update\":\"" + JsonEscape(ColText(S, 5))
              +  L"\",\"on_delete\":\"" + JsonEscape(ColText(S, 6)) + L"\"}";
        });
}

/* ══════════════════════════════════════════════════════════════════
   GetTriggers
   ══════════════════════════════════════════════════════════════════ */

std::wstring MetaGetTriggers(SQLiteDB* ADB, const wchar_t* ATable)
{
    return QueryToJsonParam(ADB,
        "SELECT name, sql FROM sqlite_master WHERE type='trigger' AND tbl_name=?1 ORDER BY name",
        ATable,
        [](sqlite3_stmt* S, std::wstring& O, bool F)
        {
            if (!F) O += L",";
            O += L"{\"name\":\"" + JsonEscape(ColText(S, 0))
              +  L"\",\"sql\":\"" + JsonEscape(ColText(S, 1)) + L"\"}";
        });
}

/* ══════════════════════════════════════════════════════════════════
   GetDBInfo
   ══════════════════════════════════════════════════════════════════ */

std::wstring MetaGetDBInfo(SQLiteDB* ADB)
{
    auto GetPragmaInt = [&](const char* APragma) -> int64_t
    {
        sqlite3_stmt* LStmt = nullptr;
        sqlite3_prepare_v2(ADB->primary, APragma, -1, &LStmt, nullptr);
        int64_t LVal = 0;
        if (LStmt && sqlite3_step(LStmt) == SQLITE_ROW)
            LVal = sqlite3_column_int64(LStmt, 0);
        if (LStmt) sqlite3_finalize(LStmt);
        return LVal;
    };

    int64_t LPageSize = GetPragmaInt("PRAGMA page_size");
    int64_t LPageCount = GetPragmaInt("PRAGMA page_count");
    int64_t LFreeList = GetPragmaInt("PRAGMA freelist_count");
    int64_t LFileSize = LPageSize * LPageCount;

    std::wstring LResult = L"{\"page_size\":" + std::to_wstring(LPageSize)
                        +  L",\"page_count\":" + std::to_wstring(LPageCount)
                        +  L",\"freelist_count\":" + std::to_wstring(LFreeList)
                        +  L",\"file_size\":" + std::to_wstring(LFileSize) + L"}";
    return LResult;
}

/* ══════════════════════════════════════════════════════════════════
   GetTableInfo — Unified table structure (Structure tab)
   ══════════════════════════════════════════════════════════════════ */

/* ── SQL parsing helpers ── */

static std::wstring ToUpper(const std::wstring& AStr)
{
    std::wstring LResult = AStr;
    for (auto& c : LResult)
        c = towupper(c);
    return LResult;
}

/* Strip surrounding quotes from an identifier: "name", [name], `name` */
static std::wstring StripQuotes(const std::wstring& AStr)
{
    if (AStr.size() < 2)
        return AStr;

    wchar_t LFirst = AStr.front();
    wchar_t LLast = AStr.back();

    if ((LFirst == L'"' && LLast == L'"') ||
        (LFirst == L'[' && LLast == L']') ||
        (LFirst == L'`' && LLast == L'`'))
        return AStr.substr(1, AStr.size() - 2);

    return AStr;
}

/* Split CREATE TABLE body by top-level commas (respecting paren nesting) */
static std::vector<std::wstring> SplitColumnDefs(const std::wstring& ABody)
{
    std::vector<std::wstring> LParts;
    int LDepth = 0;
    size_t LStart = 0;

    for (size_t I = 0; I < ABody.size(); ++I)
    {
        if (ABody[I] == L'(') ++LDepth;
        else if (ABody[I] == L')') --LDepth;
        else if (ABody[I] == L',' && LDepth == 0)
        {
            LParts.push_back(ABody.substr(LStart, I - LStart));
            LStart = I + 1;
        }
    }

    if (LStart < ABody.size())
        LParts.push_back(ABody.substr(LStart));

    /* Trim whitespace */
    for (auto& P : LParts)
    {
        size_t LS = P.find_first_not_of(L" \t\r\n");
        size_t LE = P.find_last_not_of(L" \t\r\n");
        if (LS != std::wstring::npos)
            P = P.substr(LS, LE - LS + 1);
        else
            P.clear();
    }

    return LParts;
}

/* Extract the first identifier from a column definition */
static std::wstring ExtractFirstIdent(const std::wstring& ADef)
{
    size_t LPos = 0;

    /* Skip leading whitespace */
    while (LPos < ADef.size() && (ADef[LPos] == L' ' || ADef[LPos] == L'\t'))
        ++LPos;

    if (LPos >= ADef.size())
        return L"";

    /* Quoted identifier */
    if (ADef[LPos] == L'"' || ADef[LPos] == L'[' || ADef[LPos] == L'`')
    {
        wchar_t LClose = (ADef[LPos] == L'[') ? L']' : ADef[LPos];
        size_t LEnd = ADef.find(LClose, LPos + 1);
        if (LEnd != std::wstring::npos)
            return ADef.substr(LPos, LEnd - LPos + 1);
    }

    /* Unquoted identifier */
    size_t LEnd = LPos;
    while (LEnd < ADef.size() && ADef[LEnd] != L' ' && ADef[LEnd] != L'\t' &&
           ADef[LEnd] != L'(' && ADef[LEnd] != L',')
        ++LEnd;

    return ADef.substr(LPos, LEnd - LPos);
}

/* Find keyword in definition (case-insensitive, word boundary) */
static size_t FindKeyword(const std::wstring& ADef, const std::wstring& AKeyword, size_t AStart = 0)
{
    std::wstring LUpper = ToUpper(ADef);
    std::wstring LKey = ToUpper(AKeyword);
    size_t LPos = AStart;

    while ((LPos = LUpper.find(LKey, LPos)) != std::wstring::npos)
    {
        /* Check word boundary before */
        if (LPos > 0)
        {
            wchar_t LC = LUpper[LPos - 1];
            if (iswalnum(LC) || LC == L'_')
            {
                ++LPos;
                continue;
            }
        }

        /* Check word boundary after */
        size_t LEnd = LPos + LKey.size();
        if (LEnd < LUpper.size())
        {
            wchar_t LC = LUpper[LEnd];
            if (iswalnum(LC) || LC == L'_')
            {
                ++LPos;
                continue;
            }
        }

        return LPos;
    }

    return std::wstring::npos;
}

/* Extract parenthesized expression after a position */
static std::wstring ExtractParenExpr(const std::wstring& ADef, size_t AStart)
{
    size_t LOpen = ADef.find(L'(', AStart);
    if (LOpen == std::wstring::npos)
        return L"";

    int LDepth = 1;
    size_t I = LOpen + 1;
    while (I < ADef.size() && LDepth > 0)
    {
        if (ADef[I] == L'(') ++LDepth;
        else if (ADef[I] == L')') --LDepth;
        ++I;
    }

    return ADef.substr(LOpen, I - LOpen);
}

/* Extract the word after a keyword (e.g., "COLLATE NOCASE" → "NOCASE") */
static std::wstring ExtractWordAfter(const std::wstring& ADef, size_t AKeywordEnd)
{
    size_t LPos = AKeywordEnd;

    /* Skip whitespace */
    while (LPos < ADef.size() && (ADef[LPos] == L' ' || ADef[LPos] == L'\t'))
        ++LPos;

    if (LPos >= ADef.size())
        return L"";

    size_t LEnd = LPos;
    while (LEnd < ADef.size() && ADef[LEnd] != L' ' && ADef[LEnd] != L'\t' &&
           ADef[LEnd] != L',' && ADef[LEnd] != L')' && ADef[LEnd] != L'(')
        ++LEnd;

    return ADef.substr(LPos, LEnd - LPos);
}

/* ── Column constraint info from SQL parsing ── */
struct ColSQLInfo {
    std::wstring collate;
    std::wstring check;
};

/* ── Main: MetaGetTableInfo ── */

std::wstring MetaGetTableInfo(SQLiteDB* ADB, const wchar_t* ATable)
{
    /* 아래 모든 사용처가 PRAGMA xxx('...') 리터럴 삽입이므로 미리 이스케이프해 둔다. */
    std::string LTableUtf8 = EscapeSqlLiteral(WideToUtf8(ATable));
    std::wstring LTableW = ATable;

    /* ────────────────────────────────────────────────────
       1. PRAGMA table_xinfo → basic column info
       ──────────────────────────────────────────────────── */
    struct ColInfo {
        int         cid;
        std::wstring name;
        std::wstring type;
        bool        notnull;
        std::wstring dfltValue;
        bool        hasDflt;
        int         pk;
        int         hidden;  /* 0=normal, 2=stored gen, 3=virtual gen */
        bool        isUnique;
        std::wstring fkTable;
        std::wstring fkColumn;
        std::wstring fkOnUpdate;
        std::wstring fkOnDelete;
        std::wstring collate;
        std::wstring check;
    };

    std::vector<ColInfo> LCols;
    {
        std::string LSql = "PRAGMA table_xinfo('" + LTableUtf8 + "')";
        if (!ReadRows(ADB, LSql.c_str(), nullptr, [&](sqlite3_stmt* S)
            {
                ColInfo LC;
                LC.cid     = ColInt(S, 0);
                LC.name    = ColText(S, 1);
                LC.type    = ColText(S, 2);
                LC.notnull = ColInt(S, 3) != 0;
                LC.hasDflt = sqlite3_column_type(S, 4) != SQLITE_NULL;
                LC.dfltValue = ColText(S, 4);
                LC.pk      = ColInt(S, 5);
                LC.hidden  = ColInt(S, 6);
                LC.isUnique = false;
                LCols.push_back(LC);
            }))
            return MetaFailed(ADB);
    }

    /* ────────────────────────────────────────────────────
       2. PRAGMA index_list + index_info → unique per column
       ──────────────────────────────────────────────────── */
    {
        std::string LSql = "PRAGMA index_list('" + LTableUtf8 + "')";
        std::vector<std::wstring> LUniqueIndexes;
        if (!ReadRows(ADB, LSql.c_str(), nullptr, [&](sqlite3_stmt* S)
            { if (ColInt(S, 2) != 0) LUniqueIndexes.push_back(ColText(S, 1)); }))
            return MetaFailed(ADB);

        for (auto& LIdx : LUniqueIndexes)
        {
            /* Get columns in this index */
            std::string LIdxSql = "PRAGMA index_info('" + EscapeSqlLiteral(WideToUtf8(LIdx.c_str())) + "')";
            std::vector<std::wstring> LIdxCols;
            if (!ReadRows(ADB, LIdxSql.c_str(), nullptr, [&](sqlite3_stmt* S)
                { LIdxCols.push_back(ColText(S, 2)); }))
                return MetaFailed(ADB);

            /* Single-column unique → mark that column */
            if (LIdxCols.size() == 1)
                for (auto& LC : LCols)
                    if (LC.name == LIdxCols[0])
                        LC.isUnique = true;
        }
    }

    /* ────────────────────────────────────────────────────
       3. PRAGMA foreign_key_list → FK per column
       ──────────────────────────────────────────────────── */
    {
        std::string LSql = "PRAGMA foreign_key_list('" + LTableUtf8 + "')";
        if (!ReadRows(ADB, LSql.c_str(), nullptr, [&](sqlite3_stmt* S)
            {
                std::wstring LFrom = ColText(S, 3);
                for (auto& LC : LCols)
                    if (LC.name == LFrom)
                    {
                        LC.fkTable    = ColText(S, 2);
                        LC.fkColumn   = ColText(S, 4);
                        LC.fkOnUpdate = ColText(S, 5);
                        LC.fkOnDelete = ColText(S, 6);
                    }
            }))
            return MetaFailed(ADB);
    }

    /* ────────────────────────────────────────────────────
       4. CREATE SQL → CHECK, COLLATE, WITHOUT ROWID, STRICT
       ──────────────────────────────────────────────────── */
    bool LWithoutRowid = false;
    bool LStrict = false;
    std::vector<std::wstring> LTableChecks;

    {
        std::wstring LSQL = MetaGetTableSQL(ADB, ATable);
        if (!LSQL.empty())
        {
            /* Find the main body: everything between first ( and last ) */
            size_t LOpenParen = LSQL.find(L'(');
            size_t LCloseParen = LSQL.rfind(L')');

            if (LOpenParen != std::wstring::npos && LCloseParen != std::wstring::npos &&
                LCloseParen > LOpenParen)
            {
                std::wstring LBody = LSQL.substr(LOpenParen + 1, LCloseParen - LOpenParen - 1);
                std::wstring LAfter = LSQL.substr(LCloseParen + 1);
                std::wstring LAfterUpper = ToUpper(LAfter);

                /* WITHOUT ROWID / STRICT from after closing paren */
                if (LAfterUpper.find(L"WITHOUT") != std::wstring::npos &&
                    LAfterUpper.find(L"ROWID") != std::wstring::npos)
                    LWithoutRowid = true;
                if (FindKeyword(LAfter, L"STRICT") != std::wstring::npos)
                    LStrict = true;

                /* Split body by top-level commas */
                auto LDefs = SplitColumnDefs(LBody);

                /* Build column name set for matching */
                std::map<std::wstring, int> LColMap;  /* upper name → index in LCols */
                for (size_t I = 0; I < LCols.size(); ++I)
                    LColMap[ToUpper(LCols[I].name)] = (int)I;

                for (auto& LDef : LDefs)
                {
                    std::wstring LIdent = ExtractFirstIdent(LDef);
                    std::wstring LIdentUpper = ToUpper(StripQuotes(LIdent));

                    /* Is this a column definition? */
                    auto LIt = LColMap.find(LIdentUpper);
                    if (LIt != LColMap.end())
                    {
                        int LIdx = LIt->second;

                        /* Extract COLLATE */
                        size_t LCollPos = FindKeyword(LDef, L"COLLATE");
                        if (LCollPos != std::wstring::npos)
                            LCols[LIdx].collate = ExtractWordAfter(LDef, LCollPos + 7);

                        /* Extract CHECK(...) */
                        size_t LCheckPos = FindKeyword(LDef, L"CHECK");
                        if (LCheckPos != std::wstring::npos)
                            LCols[LIdx].check = ExtractParenExpr(LDef, LCheckPos);
                    }
                    else
                    {
                        /* Table-level constraint */
                        std::wstring LDefUpper = ToUpper(LDef);

                        /* Table-level CHECK */
                        if (LDefUpper.find(L"CHECK") != std::wstring::npos)
                        {
                            size_t LCheckPos = FindKeyword(LDef, L"CHECK");
                            if (LCheckPos != std::wstring::npos)
                            {
                                std::wstring LExpr = ExtractParenExpr(LDef, LCheckPos);
                                if (!LExpr.empty())
                                    LTableChecks.push_back(LExpr);
                            }
                        }
                    }
                }
            }
        }
    }

    /* ────────────────────────────────────────────────────
       5. Try PRAGMA table_list for wr/strict (SQLite 3.37.0+)
       ──────────────────────────────────────────────────── */
    {
        std::string LSql = "PRAGMA table_list('" + LTableUtf8 + "')";
        bool LFirst = true;
        if (!ReadRows(ADB, LSql.c_str(), nullptr, [&](sqlite3_stmt* S)
            {
                /* table_list: schema, name, type, ncol, wr, strict */
                if (LFirst && sqlite3_column_count(S) >= 6)
                {
                    LWithoutRowid = ColInt(S, 4) != 0;
                    LStrict = ColInt(S, 5) != 0;
                }
                LFirst = false;
            }))
            return MetaFailed(ADB);
    }

    /* ────────────────────────────────────────────────────
       6. Build JSON result
       ──────────────────────────────────────────────────── */
    std::wstring LResult = L"{\"name\":\"" + JsonEscape(LTableW) + L"\""
                        +  L",\"without_rowid\":" + (LWithoutRowid ? L"true" : L"false")
                        +  L",\"strict\":" + (LStrict ? L"true" : L"false");

    /* Columns */
    LResult += L",\"columns\":[";
    for (size_t I = 0; I < LCols.size(); ++I)
    {
        auto& LC = LCols[I];
        if (I > 0) LResult += L",";

        LResult += L"{\"cid\":" + std::to_wstring(LC.cid)
                +  L",\"name\":\"" + JsonEscape(LC.name) + L"\""
                +  L",\"type\":\"" + JsonEscape(LC.type) + L"\""
                +  L",\"pk\":" + std::to_wstring(LC.pk)
                +  L",\"notnull\":" + (LC.notnull ? L"true" : L"false")
                +  L",\"unique\":" + (LC.isUnique ? L"true" : L"false");

        if (LC.hasDflt)
            LResult += L",\"dflt_value\":\"" + JsonEscape(LC.dfltValue) + L"\"";
        else
            LResult += L",\"dflt_value\":null";

        LResult += L",\"fk_table\":\"" + JsonEscape(LC.fkTable) + L"\""
                +  L",\"fk_column\":\"" + JsonEscape(LC.fkColumn) + L"\""
                +  L",\"fk_on_update\":\"" + JsonEscape(LC.fkOnUpdate) + L"\""
                +  L",\"fk_on_delete\":\"" + JsonEscape(LC.fkOnDelete) + L"\""
                +  L",\"check\":\"" + JsonEscape(LC.check) + L"\""
                +  L",\"collate\":\"" + JsonEscape(LC.collate) + L"\""
                +  L",\"generated\":" + std::to_wstring(LC.hidden)
                +  L"}";
    }
    LResult += L"]";

    /* Table-level checks */
    LResult += L",\"checks\":[";
    for (size_t I = 0; I < LTableChecks.size(); ++I)
    {
        if (I > 0) LResult += L",";
        LResult += L"\"" + JsonEscape(LTableChecks[I]) + L"\"";
    }
    LResult += L"]}";

    return LResult;
}

/* ══════════════════════════════════════════════════════════════════
   GetTableSQL
   ══════════════════════════════════════════════════════════════════ */

std::wstring MetaGetTableSQL(SQLiteDB* ADB, const wchar_t* ATable)
{
    sqlite3_stmt* LStmt = nullptr;
    int LRC = sqlite3_prepare_v2(ADB->primary,
        "SELECT sql FROM sqlite_master WHERE name=?1 AND type IN ('table','view')",
        -1, &LStmt, nullptr);

    if (LRC != SQLITE_OK)
        return L"";

    std::string LName = WideToUtf8(ATable);
    sqlite3_bind_text(LStmt, 1, LName.c_str(), -1, SQLITE_TRANSIENT);

    std::wstring LResult;
    if (sqlite3_step(LStmt) == SQLITE_ROW)
    {
        const void* LText = sqlite3_column_text16(LStmt, 0);
        if (LText)
            LResult = static_cast<const wchar_t*>(LText);
    }

    sqlite3_finalize(LStmt);
    return LResult;
}

/* ══════════════════════════════════════════════════════════════════
   Comment / Metadata (_sc_metadata table)
   ══════════════════════════════════════════════════════════════════ */

static const char* META_TABLE_DDL =
    "CREATE TABLE IF NOT EXISTS _sc_metadata ("
    "  object_type TEXT NOT NULL,"
    "  object_name TEXT NOT NULL DEFAULT '',"
    "  sub_name    TEXT NOT NULL DEFAULT '',"
    "  key         TEXT NOT NULL DEFAULT 'comment',"
    "  value       TEXT,"
    "  PRIMARY KEY (object_type, object_name, sub_name, key)"
    ")";

bool MetaCommentExists(SQLiteDB* ADB)
{
    sqlite3_stmt* LStmt = nullptr;
    int LRC = sqlite3_prepare_v2(ADB->primary,
        "SELECT 1 FROM sqlite_master WHERE type='table' AND name='_sc_metadata'",
        -1, &LStmt, nullptr);
    if (LRC != SQLITE_OK)
        return false;

    bool LExists = (sqlite3_step(LStmt) == SQLITE_ROW);
    sqlite3_finalize(LStmt);
    return LExists;
}

int MetaCommentEnsure(SQLiteDB* ADB)
{
    return sqlite3_exec(ADB->primary, META_TABLE_DDL, nullptr, nullptr, nullptr);
}

int MetaCommentSet(SQLiteDB* ADB, const wchar_t* AType, const wchar_t* AName,
                   const wchar_t* ASubName, const wchar_t* AComment)
{
    if (!MetaCommentExists(ADB))
    {
        if (MetaCommentEnsure(ADB) != SQLITE_OK)
            return SQLITE_ERROR;
    }

    std::string LType = WideToUtf8(AType);
    std::string LName = WideToUtf8(AName ? AName : L"");
    std::string LSub  = WideToUtf8(ASubName ? ASubName : L"");

    if (AComment == nullptr || AComment[0] == L'\0')
    {
        sqlite3_stmt* LStmt = nullptr;
        sqlite3_prepare_v2(ADB->primary,
            "DELETE FROM _sc_metadata WHERE object_type=?1 AND object_name=?2 "
            "AND sub_name=?3 AND key='comment'",
            -1, &LStmt, nullptr);
        sqlite3_bind_text(LStmt, 1, LType.c_str(), -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(LStmt, 2, LName.c_str(), -1, SQLITE_TRANSIENT);
        sqlite3_bind_text(LStmt, 3, LSub.c_str(), -1, SQLITE_TRANSIENT);
        sqlite3_step(LStmt);
        sqlite3_finalize(LStmt);
        return SQLITE_OK;
    }

    std::string LVal = WideToUtf8(AComment);
    sqlite3_stmt* LStmt = nullptr;
    sqlite3_prepare_v2(ADB->primary,
        "INSERT OR REPLACE INTO _sc_metadata (object_type, object_name, sub_name, key, value) "
        "VALUES (?1, ?2, ?3, 'comment', ?4)",
        -1, &LStmt, nullptr);
    sqlite3_bind_text(LStmt, 1, LType.c_str(), -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(LStmt, 2, LName.c_str(), -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(LStmt, 3, LSub.c_str(), -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(LStmt, 4, LVal.c_str(), -1, SQLITE_TRANSIENT);
    int LRC = sqlite3_step(LStmt);
    sqlite3_finalize(LStmt);

    return (LRC == SQLITE_DONE) ? SQLITE_OK : SQLITE_ERROR;
}

std::wstring MetaCommentGet(SQLiteDB* ADB, const wchar_t* AType,
                            const wchar_t* AName, const wchar_t* ASubName)
{
    if (!MetaCommentExists(ADB))
        return L"";

    std::string LType = WideToUtf8(AType);
    std::string LName = WideToUtf8(AName ? AName : L"");
    std::string LSub  = WideToUtf8(ASubName ? ASubName : L"");

    sqlite3_stmt* LStmt = nullptr;
    sqlite3_prepare_v2(ADB->primary,
        "SELECT value FROM _sc_metadata WHERE object_type=?1 AND object_name=?2 "
        "AND sub_name=?3 AND key='comment'",
        -1, &LStmt, nullptr);
    sqlite3_bind_text(LStmt, 1, LType.c_str(), -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(LStmt, 2, LName.c_str(), -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(LStmt, 3, LSub.c_str(), -1, SQLITE_TRANSIENT);

    std::wstring LResult;
    if (sqlite3_step(LStmt) == SQLITE_ROW)
    {
        const void* LText = sqlite3_column_text16(LStmt, 0);
        if (LText)
            LResult = static_cast<const wchar_t*>(LText);
    }

    sqlite3_finalize(LStmt);
    return LResult;
}

std::wstring MetaCommentList(SQLiteDB* ADB, const wchar_t* AType, const wchar_t* AName)
{
    if (!MetaCommentExists(ADB))
        return L"[]";

    std::string LType = WideToUtf8(AType);
    std::string LName = WideToUtf8(AName ? AName : L"");

    sqlite3_stmt* LStmt = nullptr;
    sqlite3_prepare_v2(ADB->primary,
        "SELECT sub_name, key, value FROM _sc_metadata "
        "WHERE object_type=?1 AND object_name=?2 ORDER BY sub_name, key",
        -1, &LStmt, nullptr);
    sqlite3_bind_text(LStmt, 1, LType.c_str(), -1, SQLITE_TRANSIENT);
    sqlite3_bind_text(LStmt, 2, LName.c_str(), -1, SQLITE_TRANSIENT);

    std::wstring LResult = L"[";
    bool LFirst = true;

    while (sqlite3_step(LStmt) == SQLITE_ROW)
    {
        if (!LFirst) LResult += L",";
        LFirst = false;
        LResult += L"{\"sub\":\"" + JsonEscape(ColText(LStmt, 0))
                +  L"\",\"key\":\"" + JsonEscape(ColText(LStmt, 1))
                +  L"\",\"value\":\"" + JsonEscape(ColText(LStmt, 2)) + L"\"}";
    }

    LResult += L"]";
    sqlite3_finalize(LStmt);
    return LResult;
}
