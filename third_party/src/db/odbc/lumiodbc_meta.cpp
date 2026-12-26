/**
 * lumiodbc_meta.cpp - Metadata queries via ODBC catalog functions (JSON output)
 *
 * JSON key names match lumimysql_meta.cpp / lumipgsql_meta.cpp for Delphi parsing compatibility.
 */
#include "lumiodbc.h"
#include "lumiodbc_internal.h"
#include <cstring>

/* Helper: check SQL return code */
static bool SqlOk(SQLRETURN ARC)
{
    return (ARC == SQL_SUCCESS || ARC == SQL_SUCCESS_WITH_INFO);
}

/* SQL 문자열 리터럴(N'...') 안의 ' 를 '' 로 이스케이프해 인젝션·구문오류를 막는다.
   catalog 함수(SQLColumnsW 등)는 파라미터라 안전하지만, sys.* 를 직접 조회하는
   경로는 테이블명을 리터럴로 삽입하므로 반드시 이스케이프한다. */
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

/* Helper: get wstring from SQLGetData */
static std::wstring GetColStr(SQLHSTMT AStmt, SQLUSMALLINT ACol)
{
    SQLWCHAR LBuf[4096];
    SQLLEN LInd = 0;
    if (SqlOk(SQLGetData(AStmt, ACol, SQL_C_WCHAR, LBuf, sizeof(LBuf), &LInd)))
    {
        if (LInd == SQL_NULL_DATA || LInd < 0)
            return L"";
        SQLLEN LChars = LInd / sizeof(SQLWCHAR);
        SQLLEN LMax = (sizeof(LBuf) / sizeof(SQLWCHAR)) - 1;
        if (LChars > LMax) LChars = LMax;
        return std::wstring(LBuf, LChars);
    }
    return L"";
}

static int GetColInt(SQLHSTMT AStmt, SQLUSMALLINT ACol)
{
    SQLINTEGER LVal = 0;
    SQLLEN LInd = 0;
    if (SqlOk(SQLGetData(AStmt, ACol, SQL_C_SLONG, &LVal, sizeof(LVal), &LInd)))
    {
        if (LInd == SQL_NULL_DATA) return 0;
        return (int)LVal;
    }
    return 0;
}

static SQLSMALLINT GetColSmallInt(SQLHSTMT AStmt, SQLUSMALLINT ACol)
{
    SQLSMALLINT LVal = 0;
    SQLLEN LInd = 0;
    if (SqlOk(SQLGetData(AStmt, ACol, SQL_C_SSHORT, &LVal, sizeof(LVal), &LInd)))
    {
        if (LInd == SQL_NULL_DATA) return 0;
        return LVal;
    }
    return 0;
}

/* Helper: execute a simple query and collect text rows */
struct SimpleRow { std::vector<std::wstring> cols; };
struct SimpleResult { std::vector<SimpleRow> rows; int colCount; };

static bool QuerySimple(OdbcDB* ADB, const wchar_t* ASQL, SimpleResult& AOut)
{
    AOut.rows.clear();
    AOut.colCount = 0;

    SQLHSTMT LStmt;
    if (!SqlOk(AllocStmt(ADB, &LStmt)))
    {
        SetOdbcError(ADB, SQL_HANDLE_DBC, ADB->hDbc);
        return false;
    }

    SQLRETURN LRC = Settle(ADB, LStmt, SQLExecDirectW(LStmt, (SQLWCHAR*)ASQL, SQL_NTS));
    if (!SqlOk(LRC))
    {
        SetOdbcError(ADB, SQL_HANDLE_STMT, LStmt);
        SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
        return false;
    }

    SQLSMALLINT LNumCols = 0;
    SQLNumResultCols(LStmt, &LNumCols);
    AOut.colCount = LNumCols;

    while (SQL_SUCCEEDED(SQLFetch(LStmt)))   /* WITH_INFO 행도 보존 */
    {
        SimpleRow LRow;
        LRow.cols.resize(LNumCols);
        for (SQLSMALLINT i = 0; i < LNumCols; i++)
            LRow.cols[i] = GetColStr(LStmt, (SQLUSMALLINT)(i + 1));
        AOut.rows.push_back(std::move(LRow));
    }

    SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
    return true;
}

/* ---- GetTables ---- */

std::wstring MetaGetTables(OdbcDB* ADB)
{
    SQLHSTMT LStmt;
    if (!SqlOk(AllocStmt(ADB, &LStmt)))
        return L"[]";

    /* SQLTablesW: catalog=NULL, schema=NULL, table=NULL, types="TABLE,VIEW" */
    SQLRETURN LRC = SQLTablesW(LStmt, NULL, 0, NULL, 0, NULL, 0,
        (SQLWCHAR*)L"TABLE,VIEW", SQL_NTS);
    if (!SqlOk(LRC))
    {
        SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
        return L"[]";
    }

    std::wstring LJson = L"[";
    bool LFirst = true;

    while (SQL_SUCCEEDED(SQLFetch(LStmt)))   /* WITH_INFO 행도 보존 */
    {
        /* Col 2 = TABLE_SCHEM, Col 3 = TABLE_NAME, Col 4 = TABLE_TYPE */
        auto LSchema = GetColStr(LStmt, 2);
        auto LName = GetColStr(LStmt, 3);
        auto LTypeStr = GetColStr(LStmt, 4);

        /* Skip system tables */
        if (LName == L"sysdiagrams")
            continue;

        if (!LFirst) LJson += L",";
        LFirst = false;

        auto LType = (LTypeStr == L"VIEW") ? L"view" : L"table";
        LJson += L"{\"name\":\"" + JsonEscape(LName) + L"\",\"type\":\"" + LType + L"\"}";
    }

    SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
    LJson += L"]";
    return LJson;
}

/* ---- GetColumns ---- */

std::wstring MetaGetColumns(OdbcDB* ADB, const wchar_t* ATable)
{
    if (!ATable || !*ATable) return L"[]";   /* null 테이블명 → 드라이버 deref 방지 */

    /* First, get primary key columns */
    std::vector<std::wstring> LPKCols;
    {
        SQLHSTMT LStmt;
        if (SqlOk(AllocStmt(ADB, &LStmt)))
        {
            if (SqlOk(SQLPrimaryKeysW(LStmt, NULL, 0, NULL, 0,
                (SQLWCHAR*)ATable, SQL_NTS)))
            {
                while (SQL_SUCCEEDED(SQLFetch(LStmt)))   /* WITH_INFO 행도 보존 */
                {
                    /* Col 4 = COLUMN_NAME */
                    LPKCols.push_back(GetColStr(LStmt, 4));
                }
            }
            SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
        }
    }

    /* Now get columns */
    SQLHSTMT LStmt;
    if (!SqlOk(AllocStmt(ADB, &LStmt)))
        return L"[]";

    SQLRETURN LRC = SQLColumnsW(LStmt, NULL, 0, NULL, 0,
        (SQLWCHAR*)ATable, SQL_NTS, NULL, 0);
    if (!SqlOk(LRC))
    {
        SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
        return L"[]";
    }

    std::wstring LJson = L"[";
    bool LFirst = true;

    while (SQL_SUCCEEDED(SQLFetch(LStmt)))   /* WITH_INFO 행도 보존 */
    {
        /* Col 4  = COLUMN_NAME
           Col 6  = TYPE_NAME
           Col 7  = COLUMN_SIZE
           Col 11 = NULLABLE (SQL_NULLABLE / SQL_NO_NULLS)
           Col 13 = COLUMN_DEF
           Col 17 = ORDINAL_POSITION */
        auto LName = GetColStr(LStmt, 4);
        auto LTypeName = GetColStr(LStmt, 6);
        auto LColSize = GetColStr(LStmt, 7);
        auto LNullable = GetColSmallInt(LStmt, 11);
        auto LDefault = GetColStr(LStmt, 13);

        /* Build type with size */
        std::wstring LType = LTypeName;
        if (!LColSize.empty() && LColSize != L"0")
        {
            /* Don't show size for certain types */
            if (LTypeName != L"int" && LTypeName != L"bigint" &&
                LTypeName != L"smallint" && LTypeName != L"tinyint" &&
                LTypeName != L"bit" && LTypeName != L"float" &&
                LTypeName != L"real" && LTypeName != L"datetime" &&
                LTypeName != L"date" && LTypeName != L"time" &&
                LTypeName != L"text" && LTypeName != L"ntext" &&
                LTypeName != L"image" && LTypeName != L"xml" &&
                LTypeName != L"uniqueidentifier" && LTypeName != L"money" &&
                LTypeName != L"smallmoney" && LTypeName != L"timestamp")
            {
                LType += L"(" + LColSize + L")";
            }
        }

        bool LNotNull = (LNullable == SQL_NO_NULLS);

        /* Check PK */
        int LPK = 0;
        for (auto& pk : LPKCols)
        {
            if (pk == LName) { LPK = 1; break; }
        }

        /* Check auto-increment via IDENTITY */
        bool LAutoInc = false;
        if (LTypeName.find(L"identity") != std::wstring::npos)
            LAutoInc = true;
        /* Also check via IS_AUTOINCREMENT column remark - fallback via separate query */

        if (!LFirst) LJson += L",";
        LFirst = false;

        LJson += L"{\"name\":\"" + JsonEscape(LName) + L"\"";
        LJson += L",\"type\":\"" + JsonEscape(LType) + L"\"";
        LJson += L",\"notnull\":" + std::wstring(LNotNull ? L"true" : L"false");
        LJson += L",\"pk\":" + std::to_wstring(LPK);
        if (!LDefault.empty())
            LJson += L",\"dflt_value\":\"" + JsonEscape(LDefault) + L"\"";
        else
            LJson += L",\"dflt_value\":null";
        LJson += L"}";
    }

    SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
    LJson += L"]";
    return LJson;
}

/* ---- GetIndexes ---- */

std::wstring MetaGetIndexes(OdbcDB* ADB, const wchar_t* ATable)
{
    if (!ATable || !*ATable) return L"[]";

    SQLHSTMT LStmt;
    if (!SqlOk(AllocStmt(ADB, &LStmt)))
        return L"[]";

    SQLRETURN LRC = SQLStatisticsW(LStmt, NULL, 0, NULL, 0,
        (SQLWCHAR*)ATable, SQL_NTS, SQL_INDEX_ALL, SQL_QUICK);
    if (!SqlOk(LRC))
    {
        SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
        return L"[]";
    }

    /* Group by index name */
    struct IdxInfo {
        bool unique;
        std::vector<std::wstring> columns;
    };
    std::map<std::wstring, IdxInfo> LIndexes;

    while (SQL_SUCCEEDED(SQLFetch(LStmt)))   /* WITH_INFO 행도 보존 */
    {
        /* Col 4 = NON_UNIQUE (0=unique)
           Col 6 = INDEX_NAME
           Col 9 = COLUMN_NAME
           Col 7 = TYPE (0=table stats, skip) */
        auto LType = GetColSmallInt(LStmt, 7);
        if (LType == SQL_TABLE_STAT) continue; /* Skip table statistics row */

        auto LIdxName = GetColStr(LStmt, 6);
        auto LNonUnique = GetColSmallInt(LStmt, 4);
        auto LColName = GetColStr(LStmt, 9);

        if (LIdxName.empty()) continue;

        /* Skip PK index (often named PK_*) - we show PK in columns */
        /* Keep for now, filter in Delphi if needed */

        auto& LIdx = LIndexes[LIdxName];
        LIdx.unique = (LNonUnique == 0);
        LIdx.columns.push_back(LColName);
    }

    SQLFreeHandle(SQL_HANDLE_STMT, LStmt);

    std::wstring LJson = L"[";
    bool LFirst = true;
    for (auto& pair : LIndexes)
    {
        if (!LFirst) LJson += L",";
        LFirst = false;

        LJson += L"{\"name\":\"" + JsonEscape(pair.first) + L"\"";
        LJson += L",\"unique\":" + std::wstring(pair.second.unique ? L"true" : L"false");
        LJson += L",\"columns\":[";
        for (size_t i = 0; i < pair.second.columns.size(); i++)
        {
            if (i > 0) LJson += L",";
            LJson += L"\"" + JsonEscape(pair.second.columns[i]) + L"\"";
        }
        LJson += L"]}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetForeignKeys ---- */

std::wstring MetaGetForeignKeys(OdbcDB* ADB, const wchar_t* ATable)
{
    if (!ATable || !*ATable) return L"[]";

    SQLHSTMT LStmt;
    if (!SqlOk(AllocStmt(ADB, &LStmt)))
        return L"[]";

    /* SQLForeignKeysW: PKTable=NULL (any), FKTable=ATable */
    SQLRETURN LRC = SQLForeignKeysW(LStmt,
        NULL, 0, NULL, 0, NULL, 0,    /* PK catalog, schema, table */
        NULL, 0, NULL, 0, (SQLWCHAR*)ATable, SQL_NTS);  /* FK catalog, schema, table */
    if (!SqlOk(LRC))
    {
        SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
        return L"[]";
    }

    std::wstring LJson = L"[";
    bool LFirst = true;

    while (SQL_SUCCEEDED(SQLFetch(LStmt)))   /* WITH_INFO 행도 보존 */
    {
        /* Col 3 = PKTABLE_NAME, Col 4 = PKCOLUMN_NAME
           Col 7 = FKTABLE_NAME, Col 8 = FKCOLUMN_NAME
           Col 10 = UPDATE_RULE, Col 11 = DELETE_RULE */
        auto LPKTable = GetColStr(LStmt, 3);
        auto LPKCol = GetColStr(LStmt, 4);
        auto LFKCol = GetColStr(LStmt, 8);
        auto LUpdateRule = GetColSmallInt(LStmt, 10);
        auto LDeleteRule = GetColSmallInt(LStmt, 11);

        /* Map rule numbers to strings */
        auto RuleStr = [](SQLSMALLINT R) -> std::wstring {
            switch (R) {
            case SQL_CASCADE:    return L"CASCADE";
            case SQL_SET_NULL:   return L"SET NULL";
            case SQL_SET_DEFAULT:return L"SET DEFAULT";
            case SQL_RESTRICT:   return L"RESTRICT";
            default:             return L"NO ACTION";
            }
        };

        if (!LFirst) LJson += L",";
        LFirst = false;

        LJson += L"{\"from\":\"" + JsonEscape(LFKCol) + L"\"";
        LJson += L",\"table\":\"" + JsonEscape(LPKTable) + L"\"";
        LJson += L",\"to\":\"" + JsonEscape(LPKCol) + L"\"";
        LJson += L",\"on_update\":\"" + RuleStr(LUpdateRule) + L"\"";
        LJson += L",\"on_delete\":\"" + RuleStr(LDeleteRule) + L"\"}";
    }

    SQLFreeHandle(SQL_HANDLE_STMT, LStmt);
    LJson += L"]";
    return LJson;
}

/* ---- GetTriggers ---- */

std::wstring MetaGetTriggers(OdbcDB* ADB, const wchar_t* ATable)
{
    /* ODBC has no catalog function for triggers; query sys.triggers for MSSQL */
    std::wstring LSQL;
    if (ATable && *ATable)
    {
        LSQL = L"SELECT t.name FROM sys.triggers t "
               L"JOIN sys.tables tb ON t.parent_id = tb.object_id "
               L"WHERE tb.name = N'" + EscapeSqlLiteral(ATable) + L"' "
               L"ORDER BY t.name";
    }
    else
    {
        LSQL = L"SELECT name FROM sys.triggers ORDER BY name";
    }

    SimpleResult LRes;
    if (!QuerySimple(ADB, LSQL.c_str(), LRes))
        return L"[]";

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        LJson += L"{\"name\":\"" + JsonEscape(LRes.rows[i].cols[0]) + L"\"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetDBInfo ---- */

std::wstring MetaGetDBInfo(OdbcDB* ADB)
{
    std::wstring LJson = L"{";

    /* Version */
    LJson += L"\"version\":\"" + JsonEscape(ADB->serverVersion) + L"\"";

    /* Database name */
    SimpleResult LRes;
    if (QuerySimple(ADB, L"SELECT DB_NAME()", LRes) && !LRes.rows.empty())
        LJson += L",\"database\":\"" + JsonEscape(LRes.rows[0].cols[0]) + L"\"";

    /* Table count */
    if (QuerySimple(ADB, L"SELECT COUNT(*) FROM sys.tables", LRes) && !LRes.rows.empty())
        LJson += L",\"table_count\":" + LRes.rows[0].cols[0];

    /* Database size */
    if (QuerySimple(ADB,
        L"SELECT SUM(size * 8 * 1024) FROM sys.database_files", LRes) && !LRes.rows.empty())
    {
        auto& LSize = LRes.rows[0].cols[0];
        LJson += L",\"file_size\":" + (LSize.empty() ? L"0" : LSize);
    }

    /* Collation */
    if (QuerySimple(ADB,
        L"SELECT DATABASEPROPERTYEX(DB_NAME(), 'Collation')", LRes) && !LRes.rows.empty())
        LJson += L",\"collation\":\"" + JsonEscape(LRes.rows[0].cols[0]) + L"\"";

    LJson += L"}";
    return LJson;
}

/* ---- GetTableSQL ---- */

std::wstring MetaGetTableSQL(OdbcDB* ADB, const wchar_t* ATable)
{
    if (!ATable || !*ATable) return L"";

    /* MSSQL doesn't have SHOW CREATE TABLE; construct DDL from metadata */
    /* For now, query sp_helptext for views, or construct basic DDL */

    std::wstring LEscTable = EscapeSqlLiteral(ATable);

    /* Check if it's a view */
    std::wstring LSQL = L"SELECT definition FROM sys.sql_modules m "
        L"JOIN sys.objects o ON m.object_id = o.object_id "
        L"WHERE o.name = N'" + LEscTable + L"'";

    SimpleResult LRes;
    if (QuerySimple(ADB, LSQL.c_str(), LRes) && !LRes.rows.empty() && !LRes.rows[0].cols[0].empty())
        return LRes.rows[0].cols[0];

    /* Table: construct CREATE TABLE from columns */
    /* Get columns */
    LSQL = L"SELECT c.name, t.name AS type_name, c.max_length, c.precision, c.scale, "
        L"c.is_nullable, c.is_identity, "
        L"OBJECT_DEFINITION(c.default_object_id) AS def_val "
        L"FROM sys.columns c "
        L"JOIN sys.types t ON c.user_type_id = t.user_type_id "
        L"WHERE c.object_id = OBJECT_ID(N'" + LEscTable + L"') "
        L"ORDER BY c.column_id";

    if (!QuerySimple(ADB, LSQL.c_str(), LRes))
        return L"";

    std::wstring LDDL = L"CREATE TABLE [" + std::wstring(ATable) + L"] (\n";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        auto& R = LRes.rows[i].cols;
        if (i > 0) LDDL += L",\n";
        LDDL += L"  [" + R[0] + L"] " + R[1];

        /* Size */
        if (R[1] == L"varchar" || R[1] == L"nvarchar" || R[1] == L"char" || R[1] == L"nchar"
            || R[1] == L"varbinary" || R[1] == L"binary")
        {
            if (R[2] == L"-1")
                LDDL += L"(MAX)";
            else
            {
                /* nvarchar max_length is in bytes, divide by 2 */
                if (R[1].find(L'n') != std::wstring::npos)
                {
                    int LBytes = _wtoi(R[2].c_str());
                    LDDL += L"(" + std::to_wstring(LBytes / 2) + L")";
                }
                else
                    LDDL += L"(" + R[2] + L")";
            }
        }
        else if (R[1] == L"decimal" || R[1] == L"numeric")
            LDDL += L"(" + R[3] + L"," + R[4] + L")";

        /* IDENTITY */
        if (R[6] == L"1")
            LDDL += L" IDENTITY(1,1)";

        /* NULL */
        if (R[5] == L"0")
            LDDL += L" NOT NULL";
        else
            LDDL += L" NULL";

        /* Default */
        if (!R[7].empty())
            LDDL += L" DEFAULT " + R[7];
    }

    /* Primary key */
    LSQL = L"SELECT c.name FROM sys.index_columns ic "
        L"JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id "
        L"JOIN sys.indexes i ON ic.object_id = i.object_id AND ic.index_id = i.index_id "
        L"WHERE i.is_primary_key = 1 AND i.object_id = OBJECT_ID(N'" + LEscTable + L"') "
        L"ORDER BY ic.key_ordinal";

    SimpleResult LPKRes;
    if (QuerySimple(ADB, LSQL.c_str(), LPKRes) && !LPKRes.rows.empty())
    {
        LDDL += L",\n  CONSTRAINT PK_" + std::wstring(ATable) + L" PRIMARY KEY (";
        for (size_t i = 0; i < LPKRes.rows.size(); i++)
        {
            if (i > 0) LDDL += L", ";
            LDDL += L"[" + LPKRes.rows[i].cols[0] + L"]";
        }
        LDDL += L")";
    }

    LDDL += L"\n);";
    return LDDL;
}

/* ---- GetTableInfo ---- */

std::wstring MetaGetTableInfo(OdbcDB* ADB, const wchar_t* ATable)
{
    if (!ATable || !*ATable) return L"{\"name\":\"\",\"columns\":[]}";

    std::wstring LEscTable = EscapeSqlLiteral(ATable);

    /* Columns via sys.columns + sys.types */
    std::wstring LSQL =
        L"SELECT c.column_id, c.name, t.name AS type_name, c.max_length, c.precision, c.scale, "
        L"c.is_nullable, c.is_identity, c.is_computed, "
        L"OBJECT_DEFINITION(c.default_object_id) AS def_val, "
        L"cc.definition AS computed_def "
        L"FROM sys.columns c "
        L"JOIN sys.types t ON c.user_type_id = t.user_type_id "
        L"LEFT JOIN sys.computed_columns cc ON c.object_id = cc.object_id AND c.column_id = cc.column_id "
        L"WHERE c.object_id = OBJECT_ID(N'" + LEscTable + L"') "
        L"ORDER BY c.column_id";

    SimpleResult LColRes;
    if (!QuerySimple(ADB, LSQL.c_str(), LColRes))
        return L"{\"name\":\"\",\"columns\":[]}";

    /* PK columns */
    LSQL = L"SELECT c.name FROM sys.index_columns ic "
        L"JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id "
        L"JOIN sys.indexes i ON ic.object_id = i.object_id AND ic.index_id = i.index_id "
        L"WHERE i.is_primary_key = 1 AND i.object_id = OBJECT_ID(N'" + LEscTable + L"') "
        L"ORDER BY ic.key_ordinal";

    SimpleResult LPKRes;
    QuerySimple(ADB, LSQL.c_str(), LPKRes);
    std::vector<std::wstring> LPKCols;
    for (auto& r : LPKRes.rows)
        LPKCols.push_back(r.cols[0]);

    /* FK info */
    LSQL = L"SELECT c.name AS from_col, "
        L"OBJECT_NAME(fk.referenced_object_id) AS to_table, "
        L"rc.name AS to_col, "
        L"fk.update_referential_action_desc, fk.delete_referential_action_desc "
        L"FROM sys.foreign_key_columns fkc "
        L"JOIN sys.foreign_keys fk ON fkc.constraint_object_id = fk.object_id "
        L"JOIN sys.columns c ON fkc.parent_object_id = c.object_id AND fkc.parent_column_id = c.column_id "
        L"JOIN sys.columns rc ON fkc.referenced_object_id = rc.object_id AND fkc.referenced_column_id = rc.column_id "
        L"WHERE fkc.parent_object_id = OBJECT_ID(N'" + LEscTable + L"')";

    SimpleResult LFKRes;
    QuerySimple(ADB, LSQL.c_str(), LFKRes);

    /* Unique columns */
    LSQL = L"SELECT c.name FROM sys.index_columns ic "
        L"JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id "
        L"JOIN sys.indexes i ON ic.object_id = i.object_id AND ic.index_id = i.index_id "
        L"WHERE i.is_unique = 1 AND i.is_primary_key = 0 "
        L"AND i.object_id = OBJECT_ID(N'" + LEscTable + L"')";

    SimpleResult LUniRes;
    QuerySimple(ADB, LSQL.c_str(), LUniRes);
    std::vector<std::wstring> LUniqCols;
    for (auto& r : LUniRes.rows)
        LUniqCols.push_back(r.cols[0]);

    /* Build JSON */
    std::wstring LJson = L"{\"name\":\"" + JsonEscape(std::wstring(ATable)) + L"\"";
    LJson += L",\"columns\":[";

    for (size_t i = 0; i < LColRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LColRes.rows[i].cols;
        auto LName = R.size() > 1 ? R[1] : L"";
        auto LTypeName = R.size() > 2 ? R[2] : L"TEXT";
        auto LMaxLen = R.size() > 3 ? R[3] : L"0";
        auto LPrec = R.size() > 4 ? R[4] : L"0";
        auto LScale = R.size() > 5 ? R[5] : L"0";
        auto LNullable = R.size() > 6 ? R[6] : L"1";
        auto LIdentity = R.size() > 7 ? R[7] : L"0";
        auto LComputed = R.size() > 8 ? R[8] : L"0";
        auto LDefault = R.size() > 9 ? R[9] : L"";
        auto LComputedDef = R.size() > 10 ? R[10] : L"";

        /* Build type string */
        std::wstring LType = LTypeName;
        if (LTypeName == L"varchar" || LTypeName == L"nvarchar" || LTypeName == L"char" ||
            LTypeName == L"nchar" || LTypeName == L"varbinary" || LTypeName == L"binary")
        {
            if (LMaxLen == L"-1")
                LType += L"(MAX)";
            else if (LTypeName.find(L'n') != std::wstring::npos)
            {
                int LBytes = _wtoi(LMaxLen.c_str());
                LType += L"(" + std::to_wstring(LBytes / 2) + L")";
            }
            else
                LType += L"(" + LMaxLen + L")";
        }
        else if (LTypeName == L"decimal" || LTypeName == L"numeric")
            LType += L"(" + LPrec + L"," + LScale + L")";

        bool LNotNull = (LNullable == L"0");
        bool LIsIdentity = (LIdentity == L"1");

        /* PK */
        int LPK = 0;
        for (auto& pk : LPKCols)
        {
            if (pk == LName) { LPK = 1; break; }
        }

        /* Unique */
        bool LIsUnique = false;
        for (auto& u : LUniqCols)
        {
            if (u == LName) { LIsUnique = true; break; }
        }

        /* FK */
        std::wstring LFKTable, LFKCol, LFKOnUp, LFKOnDel;
        for (auto& fk : LFKRes.rows)
        {
            if (fk.cols[0] == LName)
            {
                LFKTable = fk.cols[1];
                LFKCol = fk.cols[2];
                LFKOnUp = fk.cols[3];
                LFKOnDel = fk.cols[4];
                break;
            }
        }

        /* Generated */
        int LGenerated = 0;
        if (LComputed == L"1")
            LGenerated = 3; /* computed = virtual-like */

        LJson += L"{\"cid\":" + std::to_wstring(i);
        LJson += L",\"name\":\"" + JsonEscape(LName) + L"\"";
        LJson += L",\"type\":\"" + JsonEscape(LType) + L"\"";
        LJson += L",\"pk\":" + std::to_wstring(LPK);
        LJson += L",\"notnull\":" + std::wstring(LNotNull ? L"true" : L"false");
        LJson += L",\"unique\":" + std::wstring(LIsUnique ? L"true" : L"false");
        if (!LDefault.empty())
            LJson += L",\"dflt_value\":\"" + JsonEscape(LDefault) + L"\"";
        else
            LJson += L",\"dflt_value\":null";
        LJson += L",\"has_default\":" + std::wstring(!LDefault.empty() ? L"true" : L"false");
        if (!LFKTable.empty())
        {
            LJson += L",\"fk_table\":\"" + JsonEscape(LFKTable) + L"\"";
            LJson += L",\"fk_column\":\"" + JsonEscape(LFKCol) + L"\"";
            LJson += L",\"fk_on_update\":\"" + JsonEscape(LFKOnUp) + L"\"";
            LJson += L",\"fk_on_delete\":\"" + JsonEscape(LFKOnDel) + L"\"";
        }
        if (LGenerated > 0)
            LJson += L",\"generated\":" + std::to_wstring(LGenerated);
        LJson += L"}";
    }

    LJson += L"]}";
    return LJson;
}
