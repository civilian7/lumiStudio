/**
 * lumimysql_meta.cpp - Metadata queries via information_schema (JSON output)
 *
 * JSON key names match lumisqlite_meta.cpp for Delphi parsing compatibility.
 */
#include "lumimysql.h"
#include "lumimysql_internal.h"
#include <cstring>

/* Helper: execute a query on primary connection and return rows */
struct SimpleResult {
    std::vector<std::vector<std::wstring>> rows;
    int colCount;
};

/* What is given in place of a list that could not be read, or not to its end: the caller raises it.
   An empty list says that there is nothing. */
static std::wstring MetaFailed(MySQLDB* ADB)
{
    return L"{\"error\":\"" + JsonEscape(ADB->lastError) + L"\"}";
}

static bool QueryPrimary(MySQLDB* ADB, const char* ASQL, SimpleResult& AOut)
{
    AOut.rows.clear();
    AOut.colCount = 0;

    if (mysql_real_query(ADB->primary, ASQL, (unsigned long)strlen(ASQL)) != 0)
    {
        SetErrorFromConn(ADB, ADB->primary);
        return false;
    }

    MYSQL_RES* LRes = mysql_store_result(ADB->primary);
    if (!LRes)
    {
        /* Not a SELECT, or an error. The number of fields alone does not tell: it is 0 when the connection was lost
           among the rows. */
        if (mysql_errno(ADB->primary) != 0 || mysql_field_count(ADB->primary) > 0)
        {
            SetErrorFromConn(ADB, ADB->primary);
            return false;
        }
        return true;
    }

    AOut.colCount = (int)mysql_num_fields(LRes);
    MYSQL_ROW LRow;
    while ((LRow = mysql_fetch_row(LRes)) != nullptr)
    {
        unsigned long* LLens = mysql_fetch_lengths(LRes);
        std::vector<std::wstring> LRowData(AOut.colCount);
        for (int i = 0; i < AOut.colCount; i++)
        {
            if (LRow[i])
                LRowData[i] = Utf8ToWide(LRow[i], (int)LLens[i]);
        }
        AOut.rows.push_back(std::move(LRowData));
    }

    /* no more rows, or no more could be read */
    bool LWhole = mysql_errno(ADB->primary) == 0;
    if (!LWhole)
        SetErrorFromConn(ADB, ADB->primary);
    mysql_free_result(LRes);
    return LWhole;
}

static bool QueryPrimaryParam(MySQLDB* ADB, const char* ASQL,
    const wchar_t* AParam, SimpleResult& AOut)
{
    /* Build escaped query — 동적 할당으로 버퍼 오버플로우 방지 */
    auto LParamU = WideToUtf8(AParam);
    std::string LEscaped(LParamU.size() * 2 + 1, '\0');
    auto LEscLen = mysql_real_escape_string(ADB->primary, &LEscaped[0],
        LParamU.c_str(), (unsigned long)LParamU.size());
    LEscaped.resize(LEscLen);

    /* snprintf 대신 std::string 포매팅 */
    std::string LSQL(ASQL);
    auto LPos = LSQL.find("%s");
    if (LPos != std::string::npos)
        LSQL.replace(LPos, 2, LEscaped);

    return QueryPrimary(ADB, LSQL.c_str(), AOut);
}

/* ---- GetTables ---- */

std::wstring MetaGetTables(MySQLDB* ADB)
{
    SimpleResult LRes;
    if (!QueryPrimary(ADB,
        "SELECT TABLE_NAME, TABLE_TYPE "
        "FROM information_schema.TABLES "
        "WHERE TABLE_SCHEMA = DATABASE() "
        "ORDER BY TABLE_NAME", LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& LRow = LRes.rows[i];
        auto LType = (LRow.size() > 1 && LRow[1] == L"VIEW") ? L"view" : L"table";
        LJson += L"{\"name\":\"" + JsonEscape(LRow[0]) + L"\",\"type\":\"" + LType + L"\"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetColumns ---- */

std::wstring MetaGetColumns(MySQLDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COLUMN_KEY, "
        "COLUMN_DEFAULT, EXTRA, ORDINAL_POSITION, GENERATION_EXPRESSION "
        "FROM information_schema.COLUMNS "
        "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '%s' "
        "ORDER BY ORDINAL_POSITION", ATable, LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        auto LName    = R.size() > 0 ? R[0] : L"";
        auto LType    = R.size() > 1 ? R[1] : L"";
        auto LNullStr = R.size() > 2 ? R[2] : L"YES";
        auto LKey     = R.size() > 3 ? R[3] : L"";
        auto LDefault = R.size() > 4 ? R[4] : L"";
        auto LExtra   = R.size() > 5 ? R[5] : L"";
        auto LGenExpr = R.size() > 7 ? R[7] : L"";

        bool LNotNull = (LNullStr == L"NO");
        int LPK = (LKey == L"PRI") ? 1 : 0;
        bool LHasDefault = !LDefault.empty();
        int LGenerated = 0;
        if (!LGenExpr.empty())
        {
            if (LExtra.find(L"STORED") != std::wstring::npos)
                LGenerated = 2;
            else
                LGenerated = 3;  /* VIRTUAL */
        }

        LJson += L"{\"name\":\"" + JsonEscape(LName) + L"\"";
        LJson += L",\"type\":\"" + JsonEscape(LType) + L"\"";
        LJson += L",\"notnull\":" + std::wstring(LNotNull ? L"true" : L"false");
        LJson += L",\"pk\":" + std::to_wstring(LPK);
        if (LHasDefault)
            LJson += L",\"dflt_value\":\"" + JsonEscape(LDefault) + L"\"";
        else
            LJson += L",\"dflt_value\":null";
        if (LGenerated > 0)
            LJson += L",\"generated\":" + std::to_wstring(LGenerated);
        LJson += L"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetIndexes ---- */

std::wstring MetaGetIndexes(MySQLDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT INDEX_NAME, NON_UNIQUE, GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX), "
        /* a part that is an expression has no column name */
        "SUM(CASE WHEN COLUMN_NAME IS NULL THEN 1 ELSE 0 END) "
        "FROM information_schema.STATISTICS "
        "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '%s' "
        "AND INDEX_NAME != 'PRIMARY' "
        "GROUP BY INDEX_NAME, NON_UNIQUE "
        "ORDER BY INDEX_NAME", ATable, LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        auto LName = R.size() > 0 ? R[0] : L"";
        bool LUnique = (R.size() > 1 && R[1] == L"0");
        auto LCols = R.size() > 2 ? R[2] : L"";
        bool LPartial = R.size() < 4 || R[3] != L"0";

        LJson += L"{\"name\":\"" + JsonEscape(LName) + L"\"";
        LJson += L",\"unique\":" + std::wstring(LUnique ? L"true" : L"false");
        LJson += L",\"partial\":" + std::wstring(LPartial ? L"true" : L"false");
        LJson += L",\"columns\":[";

        /* Split comma-separated columns */
        size_t LStart = 0;
        bool LFirst = true;
        for (size_t j = 0; j <= LCols.size(); j++)
        {
            if (j == LCols.size() || LCols[j] == L',')
            {
                auto LCol = LCols.substr(LStart, j - LStart);
                if (!LCol.empty())
                {
                    if (!LFirst) LJson += L",";
                    LJson += L"\"" + JsonEscape(LCol) + L"\"";
                    LFirst = false;
                }
                LStart = j + 1;
            }
        }
        LJson += L"]}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetForeignKeys ---- */

std::wstring MetaGetForeignKeys(MySQLDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT kcu.COLUMN_NAME, kcu.REFERENCED_TABLE_NAME, "
        "kcu.REFERENCED_COLUMN_NAME, rc.UPDATE_RULE, rc.DELETE_RULE "
        "FROM information_schema.KEY_COLUMN_USAGE kcu "
        "JOIN information_schema.REFERENTIAL_CONSTRAINTS rc "
        "  ON rc.CONSTRAINT_SCHEMA = kcu.CONSTRAINT_SCHEMA "
        "  AND rc.CONSTRAINT_NAME = kcu.CONSTRAINT_NAME "
        "WHERE kcu.TABLE_SCHEMA = DATABASE() AND kcu.TABLE_NAME = '%s' "
        "AND kcu.REFERENCED_TABLE_NAME IS NOT NULL "
        "ORDER BY kcu.ORDINAL_POSITION", ATable, LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        LJson += L"{\"from\":\"" + JsonEscape(R.size() > 0 ? R[0] : L"") + L"\"";
        LJson += L",\"table\":\"" + JsonEscape(R.size() > 1 ? R[1] : L"") + L"\"";
        LJson += L",\"to\":\"" + JsonEscape(R.size() > 2 ? R[2] : L"") + L"\"";
        LJson += L",\"on_update\":\"" + JsonEscape(R.size() > 3 ? R[3] : L"") + L"\"";
        LJson += L",\"on_delete\":\"" + JsonEscape(R.size() > 4 ? R[4] : L"") + L"\"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetTriggers ---- */

std::wstring MetaGetTriggers(MySQLDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    bool LOk;
    if (ATable && *ATable)
    {
        LOk = QueryPrimaryParam(ADB,
            "SELECT TRIGGER_NAME "
            "FROM information_schema.TRIGGERS "
            "WHERE EVENT_OBJECT_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = '%s' "
            "ORDER BY TRIGGER_NAME", ATable, LRes);
    }
    else
    {
        LOk = QueryPrimary(ADB,
            "SELECT TRIGGER_NAME "
            "FROM information_schema.TRIGGERS "
            "WHERE EVENT_OBJECT_SCHEMA = DATABASE() "
            "ORDER BY TRIGGER_NAME", LRes);
    }
    if (!LOk)
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        LJson += L"{\"name\":\"" + JsonEscape(LRes.rows[i][0]) + L"\"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetDBInfo ---- */

std::wstring MetaGetDBInfo(MySQLDB* ADB)
{
    std::wstring LJson = L"{";

    /* Database size */
    SimpleResult LRes;
    if (QueryPrimary(ADB,
        "SELECT SUM(DATA_LENGTH + INDEX_LENGTH) "
        "FROM information_schema.TABLES "
        "WHERE TABLE_SCHEMA = DATABASE()", LRes) && !LRes.rows.empty())
    {
        auto& LSize = LRes.rows[0][0];
        LJson += L"\"file_size\":" + (LSize.empty() ? L"0" : LSize);
    }
    else
        LJson += L"\"file_size\":0";

    /* Table count */
    if (QueryPrimary(ADB,
        "SELECT COUNT(*) FROM information_schema.TABLES "
        "WHERE TABLE_SCHEMA = DATABASE()", LRes) && !LRes.rows.empty())
        LJson += L",\"table_count\":" + LRes.rows[0][0];

    /* Version */
    LJson += L",\"version\":\"" + JsonEscape(ADB->serverVersion) + L"\"";

    /* Character set */
    if (QueryPrimary(ADB, "SELECT @@character_set_database", LRes) && !LRes.rows.empty())
        LJson += L",\"charset\":\"" + JsonEscape(LRes.rows[0][0]) + L"\"";

    LJson += L"}";
    return LJson;
}

/* ---- GetTableSQL (SHOW CREATE TABLE) ---- */

/* 백틱 식별자용 이스케이프 — 식별자 내 백틱(`)을 이중 백틱(``)으로 치환한다.
   mysql_real_escape_string 은 문자열 리터럴용이라 백틱을 이스케이프하지 않으므로,
   백틱으로 감싸는 식별자(테이블/컬럼명)에 그대로 쓰면 인젝션(MULTI_STATEMENTS)에 노출된다.
   식별자 삽입 지점에는 반드시 이 헬퍼를 사용한다. */
static std::string EscapeBacktickIdentifier(const std::string& AName)
{
    std::string LResult;
    LResult.reserve(AName.size() + 2);
    for (char LCh : AName)
    {
        if (LCh == '`')
            LResult += "``";
        else
            LResult += LCh;
    }
    return LResult;
}

std::wstring MetaGetTableSQL(MySQLDB* ADB, const wchar_t* ATable)
{
    auto LTableU = WideToUtf8(ATable);

    /* 고정 스택 버퍼(512/1024) 오버플로우 방지 위해 동적 std::string 으로 조립하고,
       백틱 식별자 이스케이프로 인젝션을 막는다. */
    std::string LSQL = "SHOW CREATE TABLE `" + EscapeBacktickIdentifier(LTableU) + "`";

    SimpleResult LRes;
    if (!QueryPrimary(ADB, LSQL.c_str(), LRes) || LRes.rows.empty())
        return L"";

    /* SHOW CREATE TABLE returns: (Table, Create Table) or (Table, Create View) */
    return LRes.rows[0].size() > 1 ? LRes.rows[0][1] : L"";
}

/* ---- GetTableInfo (detailed column info as JSON) ---- */

std::wstring MetaGetTableInfo(MySQLDB* ADB, const wchar_t* ATable)
{
    /* Columns */
    SimpleResult LColRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT c.COLUMN_NAME, c.COLUMN_TYPE, c.IS_NULLABLE, c.COLUMN_KEY, "
        "c.COLUMN_DEFAULT, c.EXTRA, c.ORDINAL_POSITION, c.GENERATION_EXPRESSION, "
        "c.COLLATION_NAME "
        "FROM information_schema.COLUMNS c "
        "WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = '%s' "
        "ORDER BY c.ORDINAL_POSITION", ATable, LColRes))
        return MetaFailed(ADB);

    /* FK lookup */
    SimpleResult LFKRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT kcu.COLUMN_NAME, kcu.REFERENCED_TABLE_NAME, "
        "kcu.REFERENCED_COLUMN_NAME, rc.UPDATE_RULE, rc.DELETE_RULE "
        "FROM information_schema.KEY_COLUMN_USAGE kcu "
        "JOIN information_schema.REFERENTIAL_CONSTRAINTS rc "
        "  ON rc.CONSTRAINT_SCHEMA = kcu.CONSTRAINT_SCHEMA "
        "  AND rc.CONSTRAINT_NAME = kcu.CONSTRAINT_NAME "
        "WHERE kcu.TABLE_SCHEMA = DATABASE() AND kcu.TABLE_NAME = '%s' "
        "AND kcu.REFERENCED_TABLE_NAME IS NOT NULL", ATable, LFKRes))
        return MetaFailed(ADB);

    /* Unique columns from STATISTICS */
    SimpleResult LUniRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT COLUMN_NAME FROM information_schema.STATISTICS "
        "WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = '%s' "
        "AND NON_UNIQUE = 0 AND INDEX_NAME != 'PRIMARY' "
        "GROUP BY COLUMN_NAME "
        "HAVING COUNT(DISTINCT INDEX_NAME) > 0", ATable, LUniRes))
        return MetaFailed(ADB);

    /* Build FK map */
    struct FKInfo { std::wstring table, col, onUpdate, onDelete; };
    std::vector<std::pair<std::wstring, FKInfo>> LFKMap;
    for (auto& R : LFKRes.rows)
    {
        FKInfo LFK;
        LFK.table = R.size() > 1 ? R[1] : L"";
        LFK.col = R.size() > 2 ? R[2] : L"";
        LFK.onUpdate = R.size() > 3 ? R[3] : L"";
        LFK.onDelete = R.size() > 4 ? R[4] : L"";
        LFKMap.push_back({R[0], LFK});
    }

    /* Build unique set */
    std::vector<std::wstring> LUniqueSet;
    for (auto& R : LUniRes.rows)
        LUniqueSet.push_back(R[0]);

    /* Build JSON */
    std::wstring LJson = L"{\"name\":\"" + JsonEscape(Utf8ToWide(WideToUtf8(ATable).c_str())) + L"\"";
    LJson += L",\"columns\":[";

    for (size_t i = 0; i < LColRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LColRes.rows[i];
        auto LName    = R.size() > 0 ? R[0] : L"";
        auto LType    = R.size() > 1 ? R[1] : L"";
        auto LNullStr = R.size() > 2 ? R[2] : L"YES";
        auto LKey     = R.size() > 3 ? R[3] : L"";
        auto LDefault = R.size() > 4 ? R[4] : L"";
        auto LExtra   = R.size() > 5 ? R[5] : L"";
        auto LGenExpr = R.size() > 7 ? R[7] : L"";
        auto LCollation = R.size() > 8 ? R[8] : L"";

        bool LNotNull = (LNullStr == L"NO");
        int LPK = (LKey == L"PRI") ? 1 : 0;
        bool LHasDefault = !LDefault.empty();
        int LGenerated = 0;
        if (!LGenExpr.empty())
            LGenerated = (LExtra.find(L"STORED") != std::wstring::npos) ? 2 : 3;

        /* Check unique */
        bool LIsUnique = false;
        for (auto& u : LUniqueSet)
        {
            if (u == LName) { LIsUnique = true; break; }
        }

        /* Check FK */
        std::wstring LFKTable, LFKCol, LFKOnUp, LFKOnDel;
        for (auto& fk : LFKMap)
        {
            if (fk.first == LName)
            {
                LFKTable = fk.second.table;
                LFKCol = fk.second.col;
                LFKOnUp = fk.second.onUpdate;
                LFKOnDel = fk.second.onDelete;
                break;
            }
        }

        LJson += L"{\"cid\":" + std::to_wstring(i);
        LJson += L",\"name\":\"" + JsonEscape(LName) + L"\"";
        LJson += L",\"type\":\"" + JsonEscape(LType) + L"\"";
        LJson += L",\"pk\":" + std::to_wstring(LPK);
        LJson += L",\"notnull\":" + std::wstring(LNotNull ? L"true" : L"false");
        LJson += L",\"unique\":" + std::wstring(LIsUnique ? L"true" : L"false");
        if (LHasDefault)
            LJson += L",\"dflt_value\":\"" + JsonEscape(LDefault) + L"\"";
        else
            LJson += L",\"dflt_value\":null";
        LJson += L",\"has_default\":" + std::wstring(LHasDefault ? L"true" : L"false");
        if (!LFKTable.empty())
        {
            LJson += L",\"fk_table\":\"" + JsonEscape(LFKTable) + L"\"";
            LJson += L",\"fk_column\":\"" + JsonEscape(LFKCol) + L"\"";
            LJson += L",\"fk_on_update\":\"" + JsonEscape(LFKOnUp) + L"\"";
            LJson += L",\"fk_on_delete\":\"" + JsonEscape(LFKOnDel) + L"\"";
        }
        if (!LCollation.empty())
            LJson += L",\"collation\":\"" + JsonEscape(LCollation) + L"\"";
        if (LGenerated > 0)
            LJson += L",\"generated\":" + std::to_wstring(LGenerated);
        LJson += L"}";
    }

    LJson += L"]}";
    return LJson;
}
