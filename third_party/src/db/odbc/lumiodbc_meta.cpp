/**
 * lumiodbc_meta.cpp - Metadata queries via ODBC catalog functions (JSON output)
 *
 * JSON key names match lumimysql_meta.cpp / lumipgsql_meta.cpp for Delphi parsing compatibility.
 */
#include "lumiodbc.h"
#include "lumiodbc_internal.h"
#include <algorithm>
#include <cstring>

/* Helper: check SQL return code */
static bool SqlOk(SQLRETURN ARC)
{
    return (ARC == SQL_SUCCESS || ARC == SQL_SUCCESS_WITH_INFO);
}

/* What is given in place of a list that could not be read, or not to its end: the caller raises it.
   An empty list says that there is nothing. */
static std::wstring MetaFailed(OdbcDB* ADB)
{
    return L"{\"error\":\"" + JsonEscape(ADB->lastError) + L"\"}";
}

/* The rows of a catalog function or a statement, one by one. An error, also in the middle, is not the end of the list. */
class MetaRows
{
public:
    explicit MetaRows(OdbcDB* ADB) : db(ADB)
    {
        if (!SqlOk(AllocStmt(db, &stmt)))
        {
            stmt = SQL_NULL_HSTMT;
            failed = true;
            SetOdbcError(db, SQL_HANDLE_DBC, db->hDbc);
        }
    }
    ~MetaRows() { if (stmt != SQL_NULL_HSTMT) SQLFreeHandle(SQL_HANDLE_STMT, stmt); }
    MetaRows(const MetaRows&) = delete;
    MetaRows& operator=(const MetaRows&) = delete;

    /* AOptional: a catalog function the driver may not have (IM001, HYC00). It has nothing to tell then. */
    void Ran(SQLRETURN ARC, bool AOptional = false)
    {
        ARC = Settle(db, stmt, ARC);
        running = SqlOk(ARC);
        if (running || ARC == SQL_NO_DATA) return;
        SetOdbcError(db, SQL_HANDLE_STMT, stmt);
        failed = !(AOptional && (db->lastSqlState == L"IM001" || db->lastSqlState == L"HYC00"));
    }

    bool Next()
    {
        if (!running) return false;
        SQLRETURN LRC = Settle(db, stmt, SQLFetch(stmt));
        if (SqlOk(LRC)) return true;   /* WITH_INFO 행도 보존 */
        running = false;
        if (LRC != SQL_NO_DATA)
        {
            SetOdbcError(db, SQL_HANDLE_STMT, stmt);
            failed = true;
        }
        return false;
    }

    /* A text of the row, whole: a default or a routine may be longer than the buffer, and comes in parts then.
       The columns are asked for from left to right only: SQL Server's drivers cannot go back (07009; SQL_GETDATA_EXTENSIONS
       has no SQL_GD_ANY_ORDER). A value that cannot be read ends the list with the error. */
    std::wstring Text(SQLUSMALLINT ACol)
    {
        constexpr SQLLEN MOST = 4095;
        SQLWCHAR LBuf[MOST + 1];
        std::wstring LText;
        for (;;)
        {
            SQLLEN LInd = 0;
            if (!Got(SQLGetData(stmt, ACol, SQL_C_WCHAR, LBuf, sizeof(LBuf), &LInd)) || LInd == SQL_NULL_DATA)
                return LText;
            /* what is left, or SQL_NO_TOTAL */
            SQLLEN LChars = LInd / (SQLLEN)sizeof(SQLWCHAR);
            bool LMore = LInd < 0 || LChars > MOST;
            LText.append(LBuf, LMore ? MOST : LChars);
            if (!LMore)
                return LText;
        }
    }

    /* A small number of the row; AIfNull for NULL. */
    SQLSMALLINT Number(SQLUSMALLINT ACol, SQLSMALLINT AIfNull = 0)
    {
        SQLSMALLINT LValue = 0;
        SQLLEN LInd = 0;
        if (!Got(SQLGetData(stmt, ACol, SQL_C_SSHORT, &LValue, sizeof(LValue), &LInd)) || LInd == SQL_NULL_DATA)
            return AIfNull;
        return LValue;
    }

    OdbcDB*  db;
    SQLHSTMT stmt = SQL_NULL_HSTMT;
    bool     running = false;
    bool     failed = false;

private:
    /* false: nothing is left of the value, or it cannot be read */
    bool Got(SQLRETURN ARC)
    {
        if (failed) return false;
        ARC = Settle(db, stmt, ARC);
        if (SqlOk(ARC)) return true;
        if (ARC != SQL_NO_DATA)
        {
            SetOdbcError(db, SQL_HANDLE_STMT, stmt);
            failed = true;
            running = false;
        }
        return false;
    }
};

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

/* Helper: execute a simple query and collect text rows */
struct SimpleRow { std::vector<std::wstring> cols; };
struct SimpleResult { std::vector<SimpleRow> rows; int colCount; };

static bool QuerySimple(OdbcDB* ADB, const wchar_t* ASQL, SimpleResult& AOut)
{
    AOut.rows.clear();
    AOut.colCount = 0;

    MetaRows LRows(ADB);
    if (LRows.failed) return false;

    LRows.Ran(SQLExecDirectW(LRows.stmt, (SQLWCHAR*)ASQL, SQL_NTS));
    if (LRows.failed) return false;

    SQLSMALLINT LNumCols = 0;
    SQLNumResultCols(LRows.stmt, &LNumCols);
    AOut.colCount = LNumCols;

    while (LRows.Next())
    {
        SimpleRow LRow;
        LRow.cols.resize(LNumCols);
        for (SQLSMALLINT i = 0; i < LNumCols; i++)
            LRow.cols[i] = LRows.Text((SQLUSMALLINT)(i + 1));
        AOut.rows.push_back(std::move(LRow));
    }
    return !LRows.failed;
}

/* The one table (or view) that a name means. A catalog function given a name alone answers with the tables of this name of
   every schema, and with others that fit it as a pattern (_ and %): their columns and keys would be taken for this one's. */
struct TablePlace
{
    bool         found = false;
    std::wstring catalog, schema, name;
    std::wstring id;            /* object_id, SQL Server only */

    static SQLWCHAR* Arg(const std::wstring& AText) { return AText.empty() ? NULL : (SQLWCHAR*)AText.c_str(); }
    static SQLSMALLINT Len(const std::wstring& AText) { return AText.empty() ? 0 : SQL_NTS; }

    /* The name for an argument that is a pattern, so that it fits this name. It may fit others too, the rows are compared
       with IsOf. SQL Server's procedures take a [ for the start of a set, whatever the driver's escape is: a _ fits it. */
    std::wstring Pattern(OdbcDB* ADB) const
    {
        SQLWCHAR LEscape[16] = L"";
        SQLSMALLINT LLen = 0;
        if (!ADB->isSqlServer && !SqlOk(SQLGetInfoW(ADB->hDbc, SQL_SEARCH_PATTERN_ESCAPE, LEscape, sizeof(LEscape), &LLen)))
            LEscape[0] = 0;

        std::wstring LResult;
        for (wchar_t LChar : name)
        {
            if (ADB->isSqlServer && (LChar == L'[' || LChar == L']' || LChar == L'\\'))
                LChar = L'_';
            else if (LEscape[0] != 0 && (LChar == L'_' || LChar == L'%' || LChar == LEscape[0]))
                LResult += LEscape;
            LResult += LChar;
        }
        return LResult;
    }

    bool IsOf(const std::wstring& ACatalog, const std::wstring& ASchema, const std::wstring& AName) const
    {
        return AName == name && (schema.empty() || ASchema == schema) && (catalog.empty() || ACatalog == catalog);
    }
};

/* The name as OBJECT_ID has it: in the schema of the user, or else in dbo, or in the schema it is written with. A name that this
   does not find is looked for in the other schemas, for the list of the tables has it: sys' own (sys.columns and
   INFORMATION_SCHEMA.COLUMNS) only when nobody made one of this name. */
static bool FindSqlServerTable(OdbcDB* ADB, const wchar_t* ATable, std::vector<TablePlace>& AFound)
{
    std::wstring LName = L"N'" + EscapeSqlLiteral(ATable) + L"'";
    std::wstring LSame = L"o.object_id = OBJECT_ID(" + LName + L") AND (PARSENAME(" + LName + L", 3) IS NULL OR PARSENAME("
        + LName + L", 3) = DB_NAME())";
    SimpleResult LRes;
    if (!QuerySimple(ADB, (L"SELECT o.object_id, s.name, o.name, CASE WHEN " + LSame + L" THEN 1 ELSE 0 END, o.is_ms_shipped "
        L"FROM sys.all_objects o JOIN sys.schemas s ON s.schema_id = o.schema_id "
        L"WHERE o.type IN ('U', 'V', 'S', 'IT', 'IF', 'TF', 'FT') AND (o.name = " + LName + L" OR " + LSame + L")").c_str(), LRes))
        return false;

    std::vector<TablePlace> LSystem;
    for (auto& LRow : LRes.rows)
    {
        TablePlace LPlace;
        LPlace.found = true;
        LPlace.id = LRow.cols[0];
        LPlace.schema = LRow.cols[1];
        LPlace.name = LRow.cols[2];
        if (LRow.cols[3] == L"1")
        {
            AFound.assign(1, LPlace);
            return true;
        }
        (LRow.cols[4] == L"1" ? LSystem : AFound).push_back(LPlace);
    }
    if (AFound.empty())
        AFound = LSystem;
    return true;
}

/* [schema].[table], as TDbProviderHelper.TableReference writes it (a ] is doubled). Any other name is the table's, dots and all. */
static TablePlace PlaceOf(const wchar_t* AText)
{
    TablePlace LResult;
    std::vector<std::wstring> LParts;
    const wchar_t* LNext = AText;
    while (*LNext == L'[')
    {
        std::wstring LPart;
        for (++LNext; *LNext != 0 && (*LNext != L']' || LNext[1] == L']'); ++LNext)
        {
            LPart += *LNext;
            if (*LNext == L']') ++LNext;
        }
        if (*LNext != L']') break;
        ++LNext;
        LParts.push_back(LPart);
        if (*LNext != L'.') break;
        ++LNext;
    }
    if (*LNext == 0 && LParts.size() == 2)
    {
        LResult.schema = LParts[0];
        LResult.name = LParts[1];
    }
    else
        LResult.name = AText;
    return LResult;
}

static bool FindListedTable(OdbcDB* ADB, const wchar_t* ATable, std::vector<TablePlace>& AFound)
{
    TablePlace LWanted = PlaceOf(ATable);
    MetaRows LRows(ADB);
    if (LRows.failed) return false;
    LRows.Ran(SQLTablesW(LRows.stmt, NULL, 0, NULL, 0, (SQLWCHAR*)LWanted.Pattern(ADB).c_str(), SQL_NTS, NULL, 0), true);

    std::vector<TablePlace> LOtherCase;
    while (LRows.Next())
    {
        TablePlace LPlace;
        LPlace.found = true;
        LPlace.catalog = LRows.Text(1);
        LPlace.schema = LRows.Text(2);
        LPlace.name = LRows.Text(3);
        if (!LWanted.schema.empty() && LPlace.schema != LWanted.schema)
            continue;
        if (LPlace.name == LWanted.name)
            AFound.push_back(LPlace);
        else if (_wcsicmp(LPlace.name.c_str(), LWanted.name.c_str()) == 0)
            LOtherCase.push_back(LPlace);
    }
    if (AFound.empty())
        AFound = LOtherCase;
    return !LRows.failed;
}

/* false: the dictionary cannot be read, or the name may mean several tables. A table that is not there is not found. */
static bool FindTable(OdbcDB* ADB, const wchar_t* ATable, TablePlace& APlace)
{
    std::vector<TablePlace> LFound;
    if (!(ADB->isSqlServer ? FindSqlServerTable(ADB, ATable, LFound) : FindListedTable(ADB, ATable, LFound)))
        return false;
    if (LFound.size() > 1)
    {
        std::wstring LText = L"More than one table has the name \"" + std::wstring(ATable) + L"\":";
        for (auto& LPlace : LFound)
            LText += L" " + (LPlace.schema.empty() ? LPlace.catalog : LPlace.schema) + L"." + LPlace.name;
        SetError(ADB, LumiOdbc_ERROR, LText.c_str());
        return false;
    }
    if (!LFound.empty())
        APlace = LFound[0];
    return true;
}

/* ---- GetTables ---- */

std::wstring MetaGetTables(OdbcDB* ADB)
{
    MetaRows LRows(ADB);
    if (LRows.failed) return MetaFailed(ADB);

    /* SQLTablesW: catalog=NULL, schema=NULL, table=NULL, types="TABLE,VIEW" */
    LRows.Ran(SQLTablesW(LRows.stmt, NULL, 0, NULL, 0, NULL, 0,
        (SQLWCHAR*)L"TABLE,VIEW", SQL_NTS));
    if (LRows.failed) return MetaFailed(ADB);

    std::wstring LJson = L"[";
    bool LFirst = true;

    while (LRows.Next())
    {
        /* Col 2 = TABLE_SCHEM, Col 3 = TABLE_NAME, Col 4 = TABLE_TYPE */
        auto LSchema = LRows.Text(2);
        auto LName = LRows.Text(3);
        auto LTypeStr = LRows.Text(4);

        /* Skip system tables */
        if (LName == L"sysdiagrams")
            continue;

        if (!LFirst) LJson += L",";
        LFirst = false;

        auto LType = (LTypeStr == L"VIEW") ? L"view" : L"table";
        LJson += L"{\"name\":\"" + JsonEscape(LName) + L"\",\"schema\":\"" + JsonEscape(LSchema) + L"\",\"type\":\"" + LType + L"\"}";
    }

    if (LRows.failed) return MetaFailed(ADB);
    LJson += L"]";
    return LJson;
}

/* ---- GetColumns ---- */

std::wstring MetaGetColumns(OdbcDB* ADB, const wchar_t* ATable)
{
    if (!ATable || !*ATable) return L"[]";   /* null 테이블명 → 드라이버 deref 방지 */

    TablePlace LPlace;
    if (!FindTable(ADB, ATable, LPlace)) return MetaFailed(ADB);
    if (!LPlace.found) return L"[]";

    /* First, get primary key columns */
    std::vector<std::wstring> LPKCols;
    {
        MetaRows LKeys(ADB);
        if (!LKeys.failed)
            LKeys.Ran(SQLPrimaryKeysW(LKeys.stmt, LPlace.Arg(LPlace.catalog), LPlace.Len(LPlace.catalog),
                LPlace.Arg(LPlace.schema), LPlace.Len(LPlace.schema), (SQLWCHAR*)LPlace.name.c_str(), SQL_NTS), true);
        while (LKeys.Next())
            LPKCols.push_back(LKeys.Text(4));   /* Col 4 = COLUMN_NAME */
        if (LKeys.failed) return MetaFailed(ADB);
    }

    /* Now get columns */
    MetaRows LRows(ADB);
    if (LRows.failed) return MetaFailed(ADB);

    /* the schema is a pattern too: the rows tell theirs */
    LRows.Ran(SQLColumnsW(LRows.stmt, LPlace.Arg(LPlace.catalog), LPlace.Len(LPlace.catalog), NULL, 0,
        (SQLWCHAR*)LPlace.Pattern(ADB).c_str(), SQL_NTS, NULL, 0));
    if (LRows.failed) return MetaFailed(ADB);

    std::wstring LJson = L"[";
    bool LFirst = true;

    while (LRows.Next())
    {
        /* Col 1 to 3 = TABLE_CAT, TABLE_SCHEM, TABLE_NAME
           Col 4  = COLUMN_NAME
           Col 6  = TYPE_NAME
           Col 7  = COLUMN_SIZE
           Col 11 = NULLABLE (SQL_NULLABLE / SQL_NO_NULLS)
           Col 13 = COLUMN_DEF
           Col 17 = ORDINAL_POSITION */
        auto LCatalog = LRows.Text(1);
        auto LSchema = LRows.Text(2);
        auto LTable = LRows.Text(3);
        if (!LPlace.IsOf(LCatalog, LSchema, LTable)) continue;

        auto LName = LRows.Text(4);
        auto LTypeName = LRows.Text(6);
        auto LColSize = LRows.Text(7);
        auto LNullable = LRows.Number(11);
        auto LDefault = LRows.Text(13);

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

    if (LRows.failed) return MetaFailed(ADB);
    LJson += L"]";
    return LJson;
}

/* ---- GetIndexes ---- */

std::wstring MetaGetIndexes(OdbcDB* ADB, const wchar_t* ATable)
{
    if (!ATable || !*ATable) return L"[]";

    TablePlace LPlace;
    if (!FindTable(ADB, ATable, LPlace)) return MetaFailed(ADB);
    if (!LPlace.found) return L"[]";

    /* By index name. The index of the primary key is not here with SQL Server: the columns tell the key. */
    struct IdxInfo {
        bool unique = false;
        bool partial = false;
        std::vector<std::wstring> columns;
    };
    std::map<std::wstring, IdxInfo> LIndexes;

    if (ADB->isSqlServer)
    {
        /* SQLStatistics does not tell a filtered or a disabled index: unique says nothing of the other rows. A column that is
           only carried (INCLUDE) is no part of the key; a columnstore has no key and carries all of them. */
        SimpleResult LRes;
        if (!QuerySimple(ADB, (L"SELECT i.name, i.is_unique, "
            L"CASE WHEN i.has_filter = 1 OR i.is_disabled = 1 OR i.is_hypothetical = 1 THEN 1 ELSE 0 END, c.name "
            L"FROM sys.indexes i "
            L"JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id "
            L"JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id "
            L"WHERE i.object_id = " + LPlace.id + L" AND i.name IS NOT NULL AND i.is_primary_key = 0 "
            L"AND (ic.key_ordinal > 0 OR i.type NOT IN (1, 2)) "
            L"ORDER BY i.name, ic.key_ordinal, ic.index_column_id").c_str(), LRes))
            return MetaFailed(ADB);
        for (auto& LRow : LRes.rows)
        {
            auto& LIdx = LIndexes[LRow.cols[0]];
            LIdx.unique = LRow.cols[1] == L"1";
            LIdx.partial = LRow.cols[2] != L"0";
            LIdx.columns.push_back(LRow.cols[3]);
        }
    }
    else
    {
        MetaRows LRows(ADB);
        if (LRows.failed) return MetaFailed(ADB);
        LRows.Ran(SQLStatisticsW(LRows.stmt, LPlace.Arg(LPlace.catalog), LPlace.Len(LPlace.catalog),
            LPlace.Arg(LPlace.schema), LPlace.Len(LPlace.schema),
            (SQLWCHAR*)LPlace.name.c_str(), SQL_NTS, SQL_INDEX_ALL, SQL_QUICK), true);
        if (LRows.failed) return MetaFailed(ADB);
        SQLSMALLINT LColCount = 0;
        if (LRows.running) SQLNumResultCols(LRows.stmt, &LColCount);

        while (LRows.Next())
        {
            /* Col 4 = NON_UNIQUE (0=unique; NULL in the row of the table's statistics)
               Col 6 = INDEX_NAME
               Col 7 = TYPE (0=table stats, skip)
               Col 9 = COLUMN_NAME (empty for an expression)
               Col 13 = FILTER_CONDITION */
            auto LNonUnique = LRows.Number(4, 1);
            auto LIdxName = LRows.Text(6);
            auto LType = LRows.Number(7);
            if (LType == SQL_TABLE_STAT || LIdxName.empty()) continue;
            auto LColName = LRows.Text(9);
            bool LFiltered = LColCount >= 13 && !LRows.Text(13).empty();

            auto& LIdx = LIndexes[LIdxName];
            LIdx.unique = LNonUnique == 0;
            LIdx.partial = LIdx.partial || LFiltered || LColName.empty();
            LIdx.columns.push_back(LColName);
        }
        if (LRows.failed) return MetaFailed(ADB);
    }

    std::wstring LJson = L"[";
    bool LFirst = true;
    for (auto& pair : LIndexes)
    {
        if (!LFirst) LJson += L",";
        LFirst = false;

        LJson += L"{\"name\":\"" + JsonEscape(pair.first) + L"\"";
        LJson += L",\"unique\":" + std::wstring(pair.second.unique ? L"true" : L"false");
        LJson += L",\"partial\":" + std::wstring(pair.second.partial ? L"true" : L"false");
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

    TablePlace LPlace;
    if (!FindTable(ADB, ATable, LPlace)) return MetaFailed(ADB);
    if (!LPlace.found) return L"[]";

    MetaRows LRows(ADB);
    if (LRows.failed) return MetaFailed(ADB);

    /* SQLForeignKeysW: PKTable=NULL (any), FKTable=ATable */
    LRows.Ran(SQLForeignKeysW(LRows.stmt,
        NULL, 0, NULL, 0, NULL, 0,    /* PK catalog, schema, table */
        LPlace.Arg(LPlace.catalog), LPlace.Len(LPlace.catalog), LPlace.Arg(LPlace.schema), LPlace.Len(LPlace.schema),
        (SQLWCHAR*)LPlace.name.c_str(), SQL_NTS), true);  /* FK catalog, schema, table */
    if (LRows.failed) return MetaFailed(ADB);

    std::wstring LJson = L"[";
    bool LFirst = true;

    while (LRows.Next())
    {
        /* Col 3 = PKTABLE_NAME, Col 4 = PKCOLUMN_NAME
           Col 7 = FKTABLE_NAME, Col 8 = FKCOLUMN_NAME
           Col 10 = UPDATE_RULE, Col 11 = DELETE_RULE */
        auto LPKTable = LRows.Text(3);
        auto LPKCol = LRows.Text(4);
        auto LFKCol = LRows.Text(8);
        auto LUpdateRule = LRows.Number(10);
        auto LDeleteRule = LRows.Number(11);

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

    if (LRows.failed) return MetaFailed(ADB);
    LJson += L"]";
    return LJson;
}

/* ---- GetTriggers ---- */

std::wstring MetaGetTriggers(OdbcDB* ADB, const wchar_t* ATable)
{
    /* ODBC has no catalog function for triggers; query sys.triggers for MSSQL */
    if (!ADB->isSqlServer) return L"[]";
    std::wstring LSQL;
    if (ATable && *ATable)
    {
        TablePlace LPlace;
        if (!FindTable(ADB, ATable, LPlace)) return MetaFailed(ADB);
        if (!LPlace.found) return L"[]";
        LSQL = L"SELECT name FROM sys.triggers WHERE parent_id = " + LPlace.id + L" ORDER BY name";
    }
    else
    {
        LSQL = L"SELECT name FROM sys.triggers ORDER BY name";
    }

    SimpleResult LRes;
    if (!QuerySimple(ADB, LSQL.c_str(), LRes))
        return MetaFailed(ADB);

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

/* A name between brackets; a ] in it is doubled. */
static std::wstring Bracketed(const std::wstring& AName)
{
    std::wstring LResult = L"[";
    for (wchar_t LChar : AName)
    {
        LResult += LChar;
        if (LChar == L']') LResult += LChar;
    }
    return LResult + L"]";
}

/* The length of a type as it is declared. The catalog has bytes: only nchar and nvarchar have two for a character. */
static std::wstring DeclaredLength(const std::wstring& AType, const std::wstring& ABytes)
{
    if (AType != L"varchar" && AType != L"nvarchar" && AType != L"char" && AType != L"nchar" &&
        AType != L"varbinary" && AType != L"binary")
        return L"";
    if (ABytes == L"-1")
        return L"(MAX)";
    if (AType[0] == L'n')
        return L"(" + std::to_wstring(_wtoi(ABytes.c_str()) / 2) + L")";
    return L"(" + ABytes + L")";
}

std::wstring MetaGetTableSQL(OdbcDB* ADB, const wchar_t* ATable)
{
    if (!ATable || !*ATable) return L"";

    /* SQL Server has no text of a table: it is written from the catalog. That of a view is kept. */
    TablePlace LPlace;
    if (!FindTable(ADB, ATable, LPlace) || LPlace.id.empty()) return L"";

    std::wstring LSQL = L"SELECT definition FROM sys.sql_modules WHERE object_id = " + LPlace.id;

    SimpleResult LRes;
    if (QuerySimple(ADB, LSQL.c_str(), LRes) && !LRes.rows.empty())
        return LRes.rows[0].cols[0];    /* empty: the text is encrypted */

    LSQL = L"SELECT c.name, t.name AS type_name, c.max_length, c.precision, c.scale, "
        L"c.is_nullable, c.is_identity, "
        L"OBJECT_DEFINITION(c.default_object_id) AS def_val, "
        L"cc.definition, cc.is_persisted, "
        L"CAST(ic.seed_value AS nvarchar(40)), CAST(ic.increment_value AS nvarchar(40)), "
        L"CASE WHEN t.is_user_defined = 1 THEN SCHEMA_NAME(t.schema_id) END, "
        L"CASE WHEN c.collation_name COLLATE Latin1_General_BIN <> CAST(DATABASEPROPERTYEX(DB_NAME(), 'Collation') AS nvarchar(128)) "
        L"THEN c.collation_name END "
        L"FROM sys.columns c "
        L"JOIN sys.types t ON c.user_type_id = t.user_type_id "
        L"LEFT JOIN sys.computed_columns cc ON cc.object_id = c.object_id AND cc.column_id = c.column_id "
        L"LEFT JOIN sys.identity_columns ic ON ic.object_id = c.object_id AND ic.column_id = c.column_id "
        L"WHERE c.object_id = " + LPlace.id + L" "
        L"ORDER BY c.column_id";

    if (!QuerySimple(ADB, LSQL.c_str(), LRes))
        return L"";

    std::wstring LDDL = L"CREATE TABLE " + Bracketed(LPlace.schema) + L"." + Bracketed(LPlace.name) + L" (\n";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        auto& R = LRes.rows[i].cols;
        if (i > 0) LDDL += L",\n";
        LDDL += L"  " + Bracketed(R[0]) + L" ";

        if (!R[8].empty())
        {
            LDDL += L"AS " + R[8];
            if (R[9] == L"1")
                LDDL += (R[5] == L"0") ? L" PERSISTED NOT NULL" : L" PERSISTED";
            continue;
        }

        if (!R[12].empty())
            LDDL += Bracketed(R[12]) + L"." + Bracketed(R[1]);
        else
            LDDL += R[1] + DeclaredLength(R[1], R[2]);
        if (R[1] == L"decimal" || R[1] == L"numeric")
            LDDL += L"(" + R[3] + L"," + R[4] + L")";
        else if (R[1] == L"datetime2" || R[1] == L"datetimeoffset" || R[1] == L"time")
            LDDL += L"(" + R[4] + L")";
        if (!R[13].empty() && R[12].empty())    /* a type of the database's own takes none */
            LDDL += L" COLLATE " + R[13];

        if (R[6] == L"1")
            LDDL += L" IDENTITY(" + R[10] + L"," + R[11] + L")";

        if (R[5] == L"0")
            LDDL += L" NOT NULL";
        else
            LDDL += L" NULL";

        if (!R[7].empty())
            LDDL += L" DEFAULT " + R[7];
    }

    /* Primary key; the name of its index is that of the constraint */
    LSQL = L"SELECT c.name, i.name, i.type_desc, ic.is_descending_key FROM sys.index_columns ic "
        L"JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id "
        L"JOIN sys.indexes i ON ic.object_id = i.object_id AND ic.index_id = i.index_id "
        L"WHERE i.is_primary_key = 1 AND ic.key_ordinal > 0 AND i.object_id = " + LPlace.id + L" "
        L"ORDER BY ic.key_ordinal";

    SimpleResult LPKRes;
    if (!QuerySimple(ADB, LSQL.c_str(), LPKRes))
        return L"";
    if (!LPKRes.rows.empty())
    {
        auto& LKey = LPKRes.rows[0].cols;
        LDDL += L",\n  CONSTRAINT " + Bracketed(LKey[1]) + L" PRIMARY KEY " +
            (LKey[2] == L"NONCLUSTERED" ? L"NONCLUSTERED (" : L"(");
        for (size_t i = 0; i < LPKRes.rows.size(); i++)
        {
            if (i > 0) LDDL += L", ";
            LDDL += Bracketed(LPKRes.rows[i].cols[0]);
            if (LPKRes.rows[i].cols[3] == L"1") LDDL += L" DESC";
        }
        LDDL += L")";
    }

    LDDL += L"\n);";
    return LDDL;
}

/* ---- GetTableInfo ---- */

std::wstring MetaGetTableInfo(OdbcDB* ADB, const wchar_t* ATable)
{
    if (!ATable || !*ATable || !ADB->isSqlServer) return L"{\"name\":\"\",\"columns\":[]}";

    TablePlace LPlace;
    if (!FindTable(ADB, ATable, LPlace)) return MetaFailed(ADB);
    if (!LPlace.found) return L"{\"name\":\"" + JsonEscape(std::wstring(ATable)) + L"\",\"columns\":[]}";

    /* Columns via sys.columns + sys.types */
    std::wstring LSQL =
        L"SELECT c.column_id, c.name, t.name AS type_name, c.max_length, c.precision, c.scale, "
        L"c.is_nullable, c.is_identity, c.is_computed, "
        L"OBJECT_DEFINITION(c.default_object_id) AS def_val, "
        L"cc.definition AS computed_def "
        L"FROM sys.columns c "
        L"JOIN sys.types t ON c.user_type_id = t.user_type_id "
        L"LEFT JOIN sys.computed_columns cc ON c.object_id = cc.object_id AND c.column_id = cc.column_id "
        L"WHERE c.object_id = " + LPlace.id + L" "
        L"ORDER BY c.column_id";

    SimpleResult LColRes;
    if (!QuerySimple(ADB, LSQL.c_str(), LColRes))
        return MetaFailed(ADB);

    /* PK columns */
    LSQL = L"SELECT c.name FROM sys.index_columns ic "
        L"JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id "
        L"JOIN sys.indexes i ON ic.object_id = i.object_id AND ic.index_id = i.index_id "
        L"WHERE i.is_primary_key = 1 AND i.object_id = " + LPlace.id + L" "
        L"ORDER BY ic.key_ordinal";

    SimpleResult LPKRes;
    if (!QuerySimple(ADB, LSQL.c_str(), LPKRes))
        return MetaFailed(ADB);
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
        L"WHERE fkc.parent_object_id = " + LPlace.id;

    SimpleResult LFKRes;
    if (!QuerySimple(ADB, LSQL.c_str(), LFKRes))
        return MetaFailed(ADB);

    /* Unique columns */
    LSQL = L"SELECT c.name FROM sys.index_columns ic "
        L"JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id "
        L"JOIN sys.indexes i ON ic.object_id = i.object_id AND ic.index_id = i.index_id "
        L"WHERE i.is_unique = 1 AND i.is_primary_key = 0 "
        L"AND i.object_id = " + LPlace.id;

    SimpleResult LUniRes;
    if (!QuerySimple(ADB, LSQL.c_str(), LUniRes))
        return MetaFailed(ADB);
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
        LType += DeclaredLength(LTypeName, LMaxLen);
        if (LTypeName == L"decimal" || LTypeName == L"numeric")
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
