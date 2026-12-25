/**
 * lumipgsql_meta.cpp - Metadata queries via information_schema / pg_catalog (JSON output)
 *
 * JSON key names match lumisqlite_meta.cpp / lumimysql_meta.cpp for Delphi parsing compatibility.
 */
#include "lumipgsql.h"
#include "lumipgsql_internal.h"
#include <cstring>

/* Helper: execute a query on primary connection and return rows */
struct SimpleResult {
    std::vector<std::vector<std::wstring>> rows;
    int colCount;
};

static bool QueryPrimary(PgDB* ADB, const char* ASQL, SimpleResult& AOut)
{
    AOut.rows.clear();
    AOut.colCount = 0;

    PGresult* LRes = PgExec(ADB, ADB->primary, ASQL);
    if (!LRes)
    {
        SetErrorFromConn(ADB, ADB->primary);
        return false;
    }

    ExecStatusType LStatus = PQresultStatus(LRes);
    if (LStatus != PGRES_TUPLES_OK)
    {
        if (LStatus != PGRES_COMMAND_OK)
            SetErrorFromResult(ADB, LRes);
        PQclear(LRes);
        return (LStatus == PGRES_COMMAND_OK);
    }

    AOut.colCount = PQnfields(LRes);
    int LRowCount = PQntuples(LRes);
    for (int r = 0; r < LRowCount; r++)
    {
        std::vector<std::wstring> LRowData(AOut.colCount);
        for (int c = 0; c < AOut.colCount; c++)
        {
            if (!PQgetisnull(LRes, r, c))
            {
                const char* LVal = PQgetvalue(LRes, r, c);
                int LLen = PQgetlength(LRes, r, c);
                LRowData[c] = Utf8ToWide(LVal, LLen);
            }
        }
        AOut.rows.push_back(std::move(LRowData));
    }

    PQclear(LRes);
    return true;
}

static bool QueryPrimaryParam(PgDB* ADB, const std::string& ASQL,
    const wchar_t* AParam, SimpleResult& AOut)
{
    auto LParamU = WideToUtf8(AParam);
    auto LEscaped = PgEscapeLiteral(ADB->primary, LParamU);

    /* Replace $1 placeholder with escaped param */
    std::string LFinal = ASQL;
    auto LPos = LFinal.find("$1");
    if (LPos != std::string::npos)
        LFinal.replace(LPos, 2, LEscaped);

    return QueryPrimary(ADB, LFinal.c_str(), AOut);
}

/* ---- GetTables ---- */

std::wstring MetaGetTables(PgDB* ADB)
{
    /* pg_class.relkind: r=ordinary, p=partitioned, m=materialized view, v=view, f=foreign.
       union 으로 모두 한 번에 가져와 type 컬럼 통일. */
    SimpleResult LRes;
    if (!QueryPrimary(ADB,
        "SELECT c.relname, "
        "  CASE c.relkind "
        "    WHEN 'r' THEN 'table' "
        "    WHEN 'p' THEN 'partitioned' "
        "    WHEN 'v' THEN 'view' "
        "    WHEN 'm' THEN 'mview' "
        "    WHEN 'f' THEN 'foreign' "
        "    ELSE 'table' END AS type "
        "FROM pg_class c "
        "JOIN pg_namespace n ON n.oid = c.relnamespace "
        "WHERE n.nspname = current_schema() "
        "  AND c.relkind IN ('r','p','v','m','f') "
        "ORDER BY c.relname", LRes))
        return L"[]";

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& LRow = LRes.rows[i];
        auto LType = (LRow.size() > 1) ? LRow[1] : std::wstring(L"table");
        LJson += L"{\"name\":\"" + JsonEscape(LRow[0]) + L"\",\"type\":\"" + LType + L"\"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetColumns ---- */

std::wstring MetaGetColumns(PgDB* ADB, const wchar_t* ATable)
{
    /* Get PK columns first */
    SimpleResult LPKRes;
    QueryPrimaryParam(ADB,
        "SELECT a.attname "
        "FROM pg_index i "
        "JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey) "
        "WHERE i.indrelid = (SELECT oid FROM pg_class WHERE relname = $1 AND relnamespace = "
        "(SELECT oid FROM pg_namespace WHERE nspname = current_schema())) "
        "AND i.indisprimary", ATable, LPKRes);

    /* Build PK set */
    std::vector<std::wstring> LPKSet;
    for (auto& R : LPKRes.rows)
        LPKSet.push_back(R[0]);

    /* Get columns */
    SimpleResult LRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT column_name, data_type, is_nullable, column_default, "
        "ordinal_position, is_identity, generation_expression "
        "FROM information_schema.columns "
        "WHERE table_schema = current_schema() AND table_name = $1 "
        "ORDER BY ordinal_position", ATable, LRes))
        return L"[]";

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        auto LName    = R.size() > 0 ? R[0] : L"";
        auto LType    = R.size() > 1 ? R[1] : L"";
        auto LNullStr = R.size() > 2 ? R[2] : L"YES";
        auto LDefault = R.size() > 3 ? R[3] : L"";
        auto LIsIdent = R.size() > 5 ? R[5] : L"NO";
        auto LGenExpr = R.size() > 6 ? R[6] : L"";

        bool LNotNull = (LNullStr == L"NO");
        int LPK = 0;
        for (auto& pk : LPKSet)
        {
            if (pk == LName) { LPK = 1; break; }
        }

        bool LHasDefault = !LDefault.empty();
        int LGenerated = 0;
        if (!LGenExpr.empty())
            LGenerated = 2;  /* STORED (PostgreSQL only supports STORED generated columns) */

        /* Detect auto-increment via serial/identity */
        bool LAutoInc = (LIsIdent == L"YES") ||
            (LDefault.find(L"nextval") != std::wstring::npos);

        LJson += L"{\"name\":\"" + JsonEscape(LName) + L"\"";
        LJson += L",\"type\":\"" + JsonEscape(LType) + L"\"";
        LJson += L",\"notnull\":" + std::wstring(LNotNull ? L"true" : L"false");
        LJson += L",\"pk\":" + std::to_wstring(LPK);
        if (LHasDefault)
            LJson += L",\"dflt_value\":\"" + JsonEscape(LDefault) + L"\"";
        else
            LJson += L",\"dflt_value\":null";
        if (LAutoInc)
            LJson += L",\"auto_increment\":true";
        if (LGenerated > 0)
            LJson += L",\"generated\":" + std::to_wstring(LGenerated);
        LJson += L"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetIndexes ---- */

std::wstring MetaGetIndexes(PgDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT i.relname AS index_name, "
        "ix.indisunique, "
        "array_to_string(ARRAY(SELECT a.attname FROM pg_attribute a "
        "WHERE a.attrelid = ix.indrelid AND a.attnum = ANY(ix.indkey) "
        "ORDER BY array_position(ix.indkey, a.attnum)), ',') AS columns "
        "FROM pg_index ix "
        "JOIN pg_class t ON t.oid = ix.indrelid "
        "JOIN pg_class i ON i.oid = ix.indexrelid "
        "JOIN pg_namespace n ON n.oid = t.relnamespace "
        "WHERE n.nspname = current_schema() AND t.relname = $1 "
        "AND NOT ix.indisprimary "
        "ORDER BY i.relname", ATable, LRes))
        return L"[]";

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        auto LName = R.size() > 0 ? R[0] : L"";
        bool LUnique = (R.size() > 1 && R[1] == L"t");
        auto LCols = R.size() > 2 ? R[2] : L"";

        LJson += L"{\"name\":\"" + JsonEscape(LName) + L"\"";
        LJson += L",\"unique\":" + std::wstring(LUnique ? L"true" : L"false");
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

std::wstring MetaGetForeignKeys(PgDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT kcu.column_name, ccu.table_name, ccu.column_name AS ref_column, "
        "rc.update_rule, rc.delete_rule "
        "FROM information_schema.key_column_usage kcu "
        "JOIN information_schema.referential_constraints rc "
        "  ON rc.constraint_schema = kcu.constraint_schema "
        "  AND rc.constraint_name = kcu.constraint_name "
        "JOIN information_schema.constraint_column_usage ccu "
        "  ON ccu.constraint_schema = rc.constraint_schema "
        "  AND ccu.constraint_name = rc.constraint_name "
        "WHERE kcu.table_schema = current_schema() AND kcu.table_name = $1 "
        "ORDER BY kcu.ordinal_position", ATable, LRes))
        return L"[]";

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

std::wstring MetaGetTriggers(PgDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    bool LOk;
    if (ATable && *ATable)
    {
        LOk = QueryPrimaryParam(ADB,
            "SELECT trigger_name "
            "FROM information_schema.triggers "
            "WHERE trigger_schema = 'public' AND event_object_table = $1 "
            "ORDER BY trigger_name", ATable, LRes);
    }
    else
    {
        LOk = QueryPrimary(ADB,
            "SELECT DISTINCT trigger_name "
            "FROM information_schema.triggers "
            "WHERE trigger_schema = 'public' "
            "ORDER BY trigger_name", LRes);
    }
    if (!LOk)
        return L"[]";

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

std::wstring MetaGetDBInfo(PgDB* ADB)
{
    std::wstring LJson = L"{";

    /* Database size */
    SimpleResult LRes;
    if (QueryPrimary(ADB,
        "SELECT pg_database_size(current_database())", LRes) && !LRes.rows.empty())
    {
        auto& LSize = LRes.rows[0][0];
        LJson += L"\"file_size\":" + (LSize.empty() ? L"0" : LSize);
    }
    else
        LJson += L"\"file_size\":0";

    /* Table count */
    if (QueryPrimary(ADB,
        "SELECT COUNT(*) FROM information_schema.tables "
        "WHERE table_schema = current_schema()", LRes) && !LRes.rows.empty())
        LJson += L",\"table_count\":" + LRes.rows[0][0];

    /* Version */
    LJson += L",\"version\":\"" + JsonEscape(ADB->serverVersion) + L"\"";

    /* Encoding */
    if (QueryPrimary(ADB,
        "SELECT pg_encoding_to_char(encoding) FROM pg_database "
        "WHERE datname = current_database()", LRes) && !LRes.rows.empty())
        LJson += L",\"encoding\":\"" + JsonEscape(LRes.rows[0][0]) + L"\"";

    LJson += L"}";
    return LJson;
}

/* ---- GetTableSQL (reconstruct CREATE TABLE from information_schema) ---- */

std::wstring MetaGetTableSQL(PgDB* ADB, const wchar_t* ATable)
{
    auto LTableU = WideToUtf8(ATable);
    auto LTableW = Utf8ToWide(LTableU.c_str());

    /* Check if view */
    SimpleResult LViewRes;
    if (QueryPrimaryParam(ADB,
        "SELECT view_definition FROM information_schema.views "
        "WHERE table_schema = current_schema() AND table_name = $1", ATable, LViewRes) &&
        !LViewRes.rows.empty() && !LViewRes.rows[0][0].empty())
    {
        return L"CREATE OR REPLACE VIEW \"" + JsonEscape(LTableW) + L"\" AS\n" + LViewRes.rows[0][0];
    }

    /* Get columns */
    SimpleResult LColRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT column_name, data_type, character_maximum_length, "
        "is_nullable, column_default, is_identity, generation_expression "
        "FROM information_schema.columns "
        "WHERE table_schema = current_schema() AND table_name = $1 "
        "ORDER BY ordinal_position", ATable, LColRes) || LColRes.rows.empty())
        return L"";

    std::wstring LDDL = L"CREATE TABLE \"" + LTableW + L"\" (\n";

    for (size_t i = 0; i < LColRes.rows.size(); i++)
    {
        auto& R = LColRes.rows[i];
        auto LName    = R.size() > 0 ? R[0] : L"";
        auto LType    = R.size() > 1 ? R[1] : L"";
        auto LMaxLen  = R.size() > 2 ? R[2] : L"";
        auto LNullStr = R.size() > 3 ? R[3] : L"YES";
        auto LDefault = R.size() > 4 ? R[4] : L"";
        auto LGenExpr = R.size() > 6 ? R[6] : L"";

        if (i > 0) LDDL += L",\n";
        LDDL += L"  \"" + LName + L"\" " + LType;

        if (!LMaxLen.empty())
            LDDL += L"(" + LMaxLen + L")";

        if (!LGenExpr.empty())
            LDDL += L" GENERATED ALWAYS AS (" + LGenExpr + L") STORED";
        else if (!LDefault.empty())
            LDDL += L" DEFAULT " + LDefault;

        if (LNullStr == L"NO")
            LDDL += L" NOT NULL";
    }

    /* PK constraint */
    SimpleResult LPKRes;
    if (QueryPrimaryParam(ADB,
        "SELECT string_agg('\"' || a.attname || '\"', ', ' ORDER BY array_position(i.indkey, a.attnum)) "
        "FROM pg_index i "
        "JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey) "
        "WHERE i.indrelid = (SELECT oid FROM pg_class WHERE relname = $1 AND relnamespace = "
        "(SELECT oid FROM pg_namespace WHERE nspname = current_schema())) "
        "AND i.indisprimary", ATable, LPKRes) &&
        !LPKRes.rows.empty() && !LPKRes.rows[0][0].empty())
    {
        LDDL += L",\n  PRIMARY KEY (" + LPKRes.rows[0][0] + L")";
    }

    LDDL += L"\n);";
    return LDDL;
}

/* ---- GetTableInfo (detailed column info as JSON) ---- */

std::wstring MetaGetTableInfo(PgDB* ADB, const wchar_t* ATable)
{
    /* Columns */
    SimpleResult LColRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT c.column_name, c.data_type, c.is_nullable, c.column_default, "
        "c.ordinal_position, c.is_identity, c.generation_expression, "
        "c.character_maximum_length, c.collation_name "
        "FROM information_schema.columns c "
        "WHERE c.table_schema = current_schema() AND c.table_name = $1 "
        "ORDER BY c.ordinal_position", ATable, LColRes))
        return L"{\"name\":\"\",\"columns\":[]}";

    /* PK columns */
    SimpleResult LPKRes;
    QueryPrimaryParam(ADB,
        "SELECT a.attname "
        "FROM pg_index i "
        "JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey) "
        "WHERE i.indrelid = (SELECT oid FROM pg_class WHERE relname = $1 AND relnamespace = "
        "(SELECT oid FROM pg_namespace WHERE nspname = current_schema())) "
        "AND i.indisprimary", ATable, LPKRes);

    std::vector<std::wstring> LPKSet;
    for (auto& R : LPKRes.rows)
        LPKSet.push_back(R[0]);

    /* FK lookup */
    SimpleResult LFKRes;
    QueryPrimaryParam(ADB,
        "SELECT kcu.column_name, ccu.table_name, ccu.column_name AS ref_column, "
        "rc.update_rule, rc.delete_rule "
        "FROM information_schema.key_column_usage kcu "
        "JOIN information_schema.referential_constraints rc "
        "  ON rc.constraint_schema = kcu.constraint_schema "
        "  AND rc.constraint_name = kcu.constraint_name "
        "JOIN information_schema.constraint_column_usage ccu "
        "  ON ccu.constraint_schema = rc.constraint_schema "
        "  AND ccu.constraint_name = rc.constraint_name "
        "WHERE kcu.table_schema = current_schema() AND kcu.table_name = $1", ATable, LFKRes);

    /* Unique columns */
    SimpleResult LUniRes;
    QueryPrimaryParam(ADB,
        "SELECT a.attname "
        "FROM pg_index i "
        "JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey) "
        "WHERE i.indrelid = (SELECT oid FROM pg_class WHERE relname = $1 AND relnamespace = "
        "(SELECT oid FROM pg_namespace WHERE nspname = current_schema())) "
        "AND i.indisunique AND NOT i.indisprimary "
        "AND array_length(i.indkey, 1) = 1", ATable, LUniRes);

    std::vector<std::wstring> LUniqueSet;
    for (auto& R : LUniRes.rows)
        LUniqueSet.push_back(R[0]);

    /* Check constraints */
    SimpleResult LChkRes;
    QueryPrimaryParam(ADB,
        "SELECT cc.check_clause "
        "FROM information_schema.table_constraints tc "
        "JOIN information_schema.check_constraints cc "
        "  ON cc.constraint_schema = tc.constraint_schema "
        "  AND cc.constraint_name = tc.constraint_name "
        "WHERE tc.table_schema = current_schema() AND tc.table_name = $1 "
        "AND tc.constraint_type = 'CHECK' "
        "AND tc.constraint_name NOT LIKE '%_not_null'", ATable, LChkRes);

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

    /* Build JSON */
    auto LTableW = Utf8ToWide(WideToUtf8(ATable).c_str());
    std::wstring LJson = L"{\"name\":\"" + JsonEscape(LTableW) + L"\"";
    LJson += L",\"columns\":[";

    for (size_t i = 0; i < LColRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LColRes.rows[i];
        auto LName    = R.size() > 0 ? R[0] : L"";
        auto LType    = R.size() > 1 ? R[1] : L"";
        auto LNullStr = R.size() > 2 ? R[2] : L"YES";
        auto LDefault = R.size() > 3 ? R[3] : L"";
        auto LIsIdent = R.size() > 5 ? R[5] : L"NO";
        auto LGenExpr = R.size() > 6 ? R[6] : L"";
        auto LCollation = R.size() > 8 ? R[8] : L"";

        bool LNotNull = (LNullStr == L"NO");
        int LPK = 0;
        for (auto& pk : LPKSet)
        {
            if (pk == LName) { LPK = 1; break; }
        }

        bool LHasDefault = !LDefault.empty();
        int LGenerated = 0;
        if (!LGenExpr.empty())
            LGenerated = 2;

        bool LIsUnique = false;
        for (auto& u : LUniqueSet)
        {
            if (u == LName) { LIsUnique = true; break; }
        }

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

    LJson += L"]";

    /* Table-level check constraints */
    if (!LChkRes.rows.empty())
    {
        LJson += L",\"checks\":[";
        for (size_t i = 0; i < LChkRes.rows.size(); i++)
        {
            if (i > 0) LJson += L",";
            LJson += L"\"" + JsonEscape(LChkRes.rows[i][0]) + L"\"";
        }
        LJson += L"]";
    }

    LJson += L"}";
    return LJson;
}
