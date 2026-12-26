/**
 * lumioracle_meta.cpp - Metadata queries via ALL_* / V$ views (JSON output)
 *
 * JSON key names match lumimysql_meta.cpp / lumisqlite_meta.cpp for
 * Delphi parsing compatibility.
 *
 * All queries run on the primary connection (UI thread).
 * SQL literals are UTF-8 (narrow char) — converted for OCI UTF-16 mode.
 */
#include "lumioracle.h"
#include "lumioracle_internal.h"
#include <cstring>
#include <cwchar>

/* ---- Helper: execute a query on primary connection, return rows ---- */

struct SimpleResult {
    std::vector<std::vector<std::wstring>> rows;
    int colCount;
};

/* What is given in place of a list that could not be read, or not to its end: the caller raises it.
   An empty list says that there is nothing. */
static std::wstring MetaFailed(OracleDB* ADB)
{
    AcquireSRWLockShared(&ADB->stateLock);
    std::wstring LError = ADB->lastError;
    ReleaseSRWLockShared(&ADB->stateLock);
    return L"{\"error\":\"" + JsonEscape(LError) + L"\"}";
}

static bool QueryPrimary(OracleDB* ADB, const char* ASQLUtf8, SimpleResult& AOut)
{
    AOut.rows.clear();
    AOut.colCount = 0;

    auto LSQLW = Utf8ToWide(ASQLUtf8);

    OCIStmt* LStmt = nullptr;
    sword LRC = OCIHandleAlloc(ADB->env, (void**)&LStmt, OCI_HTYPE_STMT, 0, nullptr);
    if (LRC != OCI_SUCCESS)
    {
        SetError(ADB, (int)LRC, L"OCIHandleAlloc failed");
        return false;
    }

    ub4 LSQLLen = (ub4)LSQLW.size();
    LRC = OCIStmtPrepare(LStmt, ADB->errPrimary, (const OraText*)LSQLW.c_str(),
        LSQLLen * sizeof(wchar_t), OCI_NTV_SYNTAX, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(ADB, ADB->errPrimary);
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return false;
    }

    LimitRowsAhead(LStmt, ADB->errPrimary);

    /* Execute SELECT (iters=0) */
    LRC = OCIStmtExecute(ADB->svcPrimary, LStmt, ADB->errPrimary,
        0, 0, nullptr, nullptr, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(ADB, ADB->errPrimary);
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return false;
    }

    /* Get column count */
    ub4 LColCount = 0;
    OCIAttrGet(LStmt, OCI_HTYPE_STMT, &LColCount, nullptr,
        OCI_ATTR_PARAM_COUNT, ADB->errPrimary);
    AOut.colCount = (int)LColCount;

    if (LColCount == 0)
    {
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return true;
    }

    /* Columns as text (UTF-16). A LONG (DATA_DEFAULT) and a CLOB (GET_DDL) have no length that fits a buffer: in
       pieces. No other text is longer than 32767 bytes. */
    struct ColBuf {
        std::vector<wchar_t> buf;
        sb2         ind = 0;
        ub2         retLen = 0;
        OCIDefine*  def = nullptr;
        bool        isLong = false;
        LongValue   longValue;
    };
    std::deque<ColBuf> LCols(LColCount);

    for (ub4 i = 0; i < LColCount; i++)
    {
        ub2 LType = 0;
        OCIParam* LParam = nullptr;
        LRC = OCIParamGet(LStmt, OCI_HTYPE_STMT, ADB->errPrimary, (void**)&LParam, i + 1);
        if (LRC == OCI_SUCCESS || LRC == OCI_SUCCESS_WITH_INFO)
        {
            LRC = OCIAttrGet(LParam, OCI_DTYPE_PARAM, &LType, nullptr, OCI_ATTR_DATA_TYPE, ADB->errPrimary);
            OCIDescriptorFree(LParam, OCI_DTYPE_PARAM);
        }

        if (LRC == OCI_SUCCESS || LRC == OCI_SUCCESS_WITH_INFO)
        {
            LCols[i].isLong = LType == SQLT_LNG || LType == SQLT_CLOB;
            if (LCols[i].isLong)
                LRC = DefineLong(LStmt, ADB->errPrimary, i + 1, false, LCols[i].longValue, &LCols[i].def);
            else
            {
                LCols[i].buf.resize(ORA_COL_BUF_SIZE);
                LRC = OCIDefineByPos(LStmt, &LCols[i].def, ADB->errPrimary, i + 1,
                    LCols[i].buf.data(), ORA_COL_BUF_SIZE * (sb4)sizeof(wchar_t), SQLT_STR,
                    &LCols[i].ind, &LCols[i].retLen, nullptr, OCI_DEFAULT);
            }
        }

        if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
        {
            SetErrorFromOCI(ADB, ADB->errPrimary);
            OCIHandleFree(LStmt, OCI_HTYPE_STMT);
            return false;
        }
    }

    /* Fetch rows */
    bool LWhole = false;
    RowsAhead LAhead;
    while (true)
    {
        for (auto& LCol : LCols)
            LCol.longValue.used = 0;

        LRC = FetchRow(LStmt, ADB->errPrimary, LAhead);
        LWhole = LRC == OCI_NO_DATA;
        if (LWhole)
            break;
        if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
        {
            SetErrorFromOCI(ADB, ADB->errPrimary);
            break;
        }

        std::vector<std::wstring> LRow(LColCount);
        for (ub4 i = 0; i < LColCount; i++)
        {
            if (LCols[i].isLong)
                LRow[i] = LCols[i].longValue.Text();
            else if (LCols[i].ind != -1)
                LRow[i] = LCols[i].buf.data();
        }
        AOut.rows.push_back(std::move(LRow));
    }

    OCIHandleFree(LStmt, OCI_HTYPE_STMT);
    return LWhole;
}

/* Helper: query with one string parameter (replace %s with escaped value) */
static bool QueryPrimaryParam(OracleDB* ADB, const char* ASQLUtf8,
    const wchar_t* AParam, SimpleResult& AOut)
{
    /* Oracle uses bind variables, but for metadata queries a simple
       string replacement is safe (table names don't contain quotes
       in ALL_* views). Escape single quotes. */
    auto LParamU = WideToUtf8(AParam);

    /* Escape single quotes */
    std::string LEscaped;
    LEscaped.reserve(LParamU.size() + 16);
    for (char C : LParamU)
    {
        if (C == '\'')
            LEscaped += "''";
        else
            LEscaped += C;
    }

    std::string LSQL(ASQLUtf8);
    auto LPos = LSQL.find("%s");
    while (LPos != std::string::npos)
    {
        LSQL.replace(LPos, 2, LEscaped);
        LPos = LSQL.find("%s", LPos + LEscaped.size());
    }

    return QueryPrimary(ADB, LSQL.c_str(), AOut);
}

/* ---- GetTables ---- */

std::wstring MetaGetTables(OracleDB* ADB)
{
    SimpleResult LRes;
    if (!QueryPrimary(ADB,
        "SELECT TABLE_NAME FROM ALL_TABLES "
        "WHERE OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "ORDER BY TABLE_NAME", LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        LJson += L"{\"name\":\"" + JsonEscape(LRes.rows[i][0]) + L"\",\"type\":\"table\"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetViews ---- */

std::wstring MetaGetViews(OracleDB* ADB)
{
    SimpleResult LRes;
    if (!QueryPrimary(ADB,
        "SELECT VIEW_NAME FROM ALL_VIEWS "
        "WHERE OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "ORDER BY VIEW_NAME", LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        LJson += L"{\"name\":\"" + JsonEscape(LRes.rows[i][0]) + L"\",\"type\":\"view\"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetColumns ---- */

/* 열 메타 SQL. 주의: VIRTUAL_COLUMN 은 ALL_TAB_COLUMNS 가 아니라 ALL_TAB_COLS 에만 있다(11.2·12.1·12.2 실측 ORA-00904) —
   ALL_TAB_COLUMNS 에서 읽으면 질의가 통째로 실패해 열 목록이 빈 배열이 된다. 그래서 모든 판에서 ALL_TAB_COLS 를
   숨은 열을 빼고 읽는다(ALL_TAB_COLUMNS = ALL_TAB_COLS 중 HIDDEN_COLUMN='NO'). IDENTITY_COLUMN 은 12c 부터 —
   11g 는 ID 열이 없으므로 'NO'.
   DATA_DEFAULT 는 LONG 이라 여기서 묻지 않는다: LONG 이 있는 조회는 행을 미리 받지 못해 열마다 왕복이 한 번이다(QueryColumns). */
static std::string ColumnsSql(const OracleDB* ADB)
{
    const bool LLegacy = ADB->majorVersion > 0 && ADB->majorVersion < 12;
    std::string LSql =
        "SELECT c.COLUMN_NAME, c.DATA_TYPE, c.NULLABLE, c.DEFAULT_LENGTH, "
        "c.COLUMN_ID, c.DATA_LENGTH, c.DATA_PRECISION, c.DATA_SCALE, "
        "c.VIRTUAL_COLUMN, ";
    LSql += LLegacy ? "'NO' " : "c.IDENTITY_COLUMN ";
    LSql +=
        "FROM ALL_TAB_COLS c "
        "WHERE c.OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND c.TABLE_NAME = '%s' AND c.HIDDEN_COLUMN = 'NO' "
        "ORDER BY c.COLUMN_ID";
    return LSql;
}

/* The rows of ColumnsSql, with the text of the default (empty: none) in place of its length. */
static bool QueryColumns(OracleDB* ADB, const wchar_t* ATable, SimpleResult& AOut)
{
    if (!QueryPrimaryParam(ADB, ColumnsSql(ADB).c_str(), ATable, AOut))
        return false;

    bool LHasDefaults = false;
    for (auto& R : AOut.rows)
        LHasDefaults = LHasDefaults || !R[3].empty();
    if (!LHasDefaults)
        return true;

    SimpleResult LDefaults;
    if (!QueryPrimaryParam(ADB,
        "SELECT c.COLUMN_NAME, c.DATA_DEFAULT "
        "FROM ALL_TAB_COLS c "
        "WHERE c.OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND c.TABLE_NAME = '%s' AND c.HIDDEN_COLUMN = 'NO' AND c.DEFAULT_LENGTH > 0", ATable, LDefaults))
        return false;
    for (auto& R : AOut.rows)
    {
        R[3].clear();
        for (auto& D : LDefaults.rows)
            if (D[0] == R[0])
                R[3] = D[1];
    }
    return true;
}

std::wstring MetaGetColumns(OracleDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    if (!QueryColumns(ADB, ATable, LRes))
        return MetaFailed(ADB);

    /* Find PK columns */
    SimpleResult LPKRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT cc.COLUMN_NAME, c.DEFERRABLE FROM ALL_CONS_COLUMNS cc "
        "JOIN ALL_CONSTRAINTS c ON c.OWNER = cc.OWNER "
        "AND c.CONSTRAINT_NAME = cc.CONSTRAINT_NAME "
        "WHERE c.OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND c.TABLE_NAME = '%s' AND c.CONSTRAINT_TYPE = 'P' "
        "ORDER BY cc.POSITION", ATable, LPKRes))
        return MetaFailed(ADB);

    std::vector<std::wstring> LPKCols;
    bool LPKDeferrable = false;
    for (auto& R : LPKRes.rows)
    {
        LPKCols.push_back(R[0]);
        LPKDeferrable = R[1] == L"DEFERRABLE";
    }

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        auto LName    = R.size() > 0 ? R[0] : L"";
        auto LType    = R.size() > 1 ? R[1] : L"";
        auto LNullStr = R.size() > 2 ? R[2] : L"Y";
        auto LDefault = R.size() > 3 ? R[3] : L"";
        auto LPrec    = R.size() > 6 ? R[6] : L"";
        auto LScale   = R.size() > 7 ? R[7] : L"";
        auto LVirtual = R.size() > 8 ? R[8] : L"";
        auto LIdentity= R.size() > 9 ? R[9] : L"";

        bool LNotNull = (LNullStr == L"N");

        /* Build full type string: VARCHAR2(100), NUMBER(10,2), etc. */
        std::wstring LFullType = LType;
        if (!LPrec.empty() && LPrec != L"0")
        {
            LFullType += L"(" + LPrec;
            if (!LScale.empty() && LScale != L"0")
                LFullType += L"," + LScale;
            LFullType += L")";
        }

        /* Check if PK */
        int LPK = 0;
        for (auto& pk : LPKCols)
        {
            if (pk == LName) { LPK = 1; break; }
        }

        int LGenerated = 0;
        if (LVirtual == L"YES") LGenerated = 3;  /* VIRTUAL */
        bool LAutoInc = (LIdentity == L"YES");

        /* Trim default value whitespace */
        while (!LDefault.empty() && LDefault.back() == L' ')
            LDefault.pop_back();

        LJson += L"{\"name\":\"" + JsonEscape(LName) + L"\"";
        LJson += L",\"type\":\"" + JsonEscape(LFullType) + L"\"";
        LJson += L",\"notnull\":" + std::wstring(LNotNull ? L"true" : L"false");
        LJson += L",\"pk\":" + std::to_wstring(LPK);
        if (!LDefault.empty())
            LJson += L",\"dflt_value\":\"" + JsonEscape(LDefault) + L"\"";
        else
            LJson += L",\"dflt_value\":null";
        if (LGenerated > 0)
            LJson += L",\"generated\":" + std::to_wstring(LGenerated);
        if (LAutoInc)
            LJson += L",\"auto_increment\":true";
        if (LPK > 0 && LPKDeferrable)
            LJson += L",\"pk_deferrable\":true";
        LJson += L"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetIndexes ---- */

std::wstring MetaGetIndexes(OracleDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT i.INDEX_NAME, i.UNIQUENESS, "
        "LISTAGG(ic.COLUMN_NAME, ',') WITHIN GROUP (ORDER BY ic.COLUMN_POSITION) AS COLS "
        "FROM ALL_INDEXES i "
        "JOIN ALL_IND_COLUMNS ic ON ic.INDEX_OWNER = i.OWNER "
        "AND ic.INDEX_NAME = i.INDEX_NAME "
        /* the owner of the table: an index of this schema may be of another one's table with the same name */
        "WHERE i.TABLE_OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND i.TABLE_NAME = '%s' "
        "GROUP BY i.OWNER, i.INDEX_NAME, i.UNIQUENESS "
        "ORDER BY i.INDEX_NAME", ATable, LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        auto LName = R.size() > 0 ? R[0] : L"";
        bool LUnique = (R.size() > 1 && R[1] == L"UNIQUE");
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

std::wstring MetaGetForeignKeys(OracleDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT cc.COLUMN_NAME, rc_tab.TABLE_NAME AS REF_TABLE, "
        "rcc.COLUMN_NAME AS REF_COLUMN, c.DELETE_RULE "
        "FROM ALL_CONSTRAINTS c "
        "JOIN ALL_CONS_COLUMNS cc ON cc.OWNER = c.OWNER "
        "AND cc.CONSTRAINT_NAME = c.CONSTRAINT_NAME "
        "JOIN ALL_CONSTRAINTS rc ON rc.OWNER = c.R_OWNER "
        "AND rc.CONSTRAINT_NAME = c.R_CONSTRAINT_NAME "
        "JOIN ALL_CONS_COLUMNS rcc ON rcc.OWNER = rc.OWNER "
        "AND rcc.CONSTRAINT_NAME = rc.CONSTRAINT_NAME "
        "AND rcc.POSITION = cc.POSITION "
        "JOIN ALL_TABLES rc_tab ON rc_tab.OWNER = rc.OWNER "
        "AND rc_tab.TABLE_NAME = rc.TABLE_NAME "
        "WHERE c.OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND c.TABLE_NAME = '%s' AND c.CONSTRAINT_TYPE = 'R' "
        "ORDER BY cc.POSITION", ATable, LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        LJson += L"{\"from\":\"" + JsonEscape(R.size() > 0 ? R[0] : L"") + L"\"";
        LJson += L",\"table\":\"" + JsonEscape(R.size() > 1 ? R[1] : L"") + L"\"";
        LJson += L",\"to\":\"" + JsonEscape(R.size() > 2 ? R[2] : L"") + L"\"";
        /* Oracle only has DELETE RULE, no UPDATE RULE */
        auto LDeleteRule = R.size() > 3 ? R[3] : L"NO ACTION";
        LJson += L",\"on_update\":\"NO ACTION\"";
        LJson += L",\"on_delete\":\"" + JsonEscape(LDeleteRule) + L"\"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetTriggers ---- */

std::wstring MetaGetTriggers(OracleDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    bool LOk;
    if (ATable && *ATable)
    {
        LOk = QueryPrimaryParam(ADB,
            "SELECT TRIGGER_NAME FROM ALL_TRIGGERS "
            "WHERE OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
            "AND TABLE_NAME = '%s' "
            "ORDER BY TRIGGER_NAME", ATable, LRes);
    }
    else
    {
        LOk = QueryPrimary(ADB,
            "SELECT TRIGGER_NAME FROM ALL_TRIGGERS "
            "WHERE OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
            "ORDER BY TRIGGER_NAME", LRes);
    }
    if (!LOk) return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        LJson += L"{\"name\":\"" + JsonEscape(LRes.rows[i][0]) + L"\"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetSequences ---- */

std::wstring MetaGetSequences(OracleDB* ADB)
{
    SimpleResult LRes;
    if (!QueryPrimary(ADB,
        "SELECT SEQUENCE_NAME, MIN_VALUE, MAX_VALUE, INCREMENT_BY, "
        "LAST_NUMBER, CACHE_SIZE, CYCLE_FLAG "
        "FROM ALL_SEQUENCES "
        "WHERE SEQUENCE_OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "ORDER BY SEQUENCE_NAME", LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        LJson += L"{\"name\":\"" + JsonEscape(R[0]) + L"\"";
        if (R.size() > 1) LJson += L",\"min_value\":\"" + JsonEscape(R[1]) + L"\"";
        if (R.size() > 2) LJson += L",\"max_value\":\"" + JsonEscape(R[2]) + L"\"";
        if (R.size() > 3) LJson += L",\"increment_by\":\"" + JsonEscape(R[3]) + L"\"";
        if (R.size() > 4) LJson += L",\"last_number\":\"" + JsonEscape(R[4]) + L"\"";
        if (R.size() > 5) LJson += L",\"cache_size\":\"" + JsonEscape(R[5]) + L"\"";
        if (R.size() > 6) LJson += L",\"cycle\":" + std::wstring(R[6] == L"Y" ? L"true" : L"false");
        LJson += L"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetProcedures ---- */

std::wstring MetaGetProcedures(OracleDB* ADB)
{
    SimpleResult LRes;
    if (!QueryPrimary(ADB,
        "SELECT OBJECT_NAME FROM ALL_PROCEDURES "
        "WHERE OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND OBJECT_TYPE = 'PROCEDURE' AND PROCEDURE_NAME IS NULL "
        "ORDER BY OBJECT_NAME", LRes))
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

/* ---- GetFunctions ---- */

std::wstring MetaGetFunctions(OracleDB* ADB)
{
    SimpleResult LRes;
    if (!QueryPrimary(ADB,
        "SELECT OBJECT_NAME FROM ALL_PROCEDURES "
        "WHERE OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND OBJECT_TYPE = 'FUNCTION' AND PROCEDURE_NAME IS NULL "
        "ORDER BY OBJECT_NAME", LRes))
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

/* ---- GetPackages ---- */

std::wstring MetaGetPackages(OracleDB* ADB)
{
    SimpleResult LRes;
    if (!QueryPrimary(ADB,
        "SELECT OBJECT_NAME FROM ALL_OBJECTS "
        "WHERE OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND OBJECT_TYPE = 'PACKAGE' "
        "ORDER BY OBJECT_NAME", LRes))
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

/* ---- GetMaterializedViews ---- */

std::wstring MetaGetMaterializedViews(OracleDB* ADB)
{
    SimpleResult LRes;
    if (!QueryPrimary(ADB,
        "SELECT MVIEW_NAME, REFRESH_MODE, REFRESH_METHOD, LAST_REFRESH_DATE "
        "FROM ALL_MVIEWS "
        "WHERE OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "ORDER BY MVIEW_NAME", LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        LJson += L"{\"name\":\"" + JsonEscape(R[0]) + L"\"";
        if (R.size() > 1) LJson += L",\"refresh_mode\":\"" + JsonEscape(R[1]) + L"\"";
        if (R.size() > 2) LJson += L",\"refresh_method\":\"" + JsonEscape(R[2]) + L"\"";
        if (R.size() > 3 && !R[3].empty())
            LJson += L",\"last_refresh\":\"" + JsonEscape(R[3]) + L"\"";
        LJson += L"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetDBLinks ---- */

std::wstring MetaGetDBLinks(OracleDB* ADB)
{
    SimpleResult LRes;
    if (!QueryPrimary(ADB,
        "SELECT DB_LINK, USERNAME, HOST FROM ALL_DB_LINKS "
        "WHERE OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "ORDER BY DB_LINK", LRes))
        return MetaFailed(ADB);

    std::wstring LJson = L"[";
    for (size_t i = 0; i < LRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LRes.rows[i];
        LJson += L"{\"name\":\"" + JsonEscape(R[0]) + L"\"";
        if (R.size() > 1) LJson += L",\"username\":\"" + JsonEscape(R[1]) + L"\"";
        if (R.size() > 2) LJson += L",\"host\":\"" + JsonEscape(R[2]) + L"\"";
        LJson += L"}";
    }
    LJson += L"]";
    return LJson;
}

/* ---- GetDBInfo ---- */

std::wstring MetaGetDBInfo(OracleDB* ADB)
{
    std::wstring LJson = L"{";

    /* Version */
    LJson += L"\"version\":\"" + JsonEscape(ADB->serverVersion) + L"\"";

    /* Instance info */
    SimpleResult LRes;
    if (QueryPrimary(ADB, "SELECT INSTANCE_NAME, HOST_NAME FROM V$INSTANCE", LRes)
        && !LRes.rows.empty())
    {
        auto& R = LRes.rows[0];
        if (R.size() > 0) LJson += L",\"instance\":\"" + JsonEscape(R[0]) + L"\"";
        if (R.size() > 1) LJson += L",\"host\":\"" + JsonEscape(R[1]) + L"\"";
    }

    /* Database name */
    if (QueryPrimary(ADB, "SELECT NAME FROM V$DATABASE", LRes) && !LRes.rows.empty())
        LJson += L",\"database\":\"" + JsonEscape(LRes.rows[0][0]) + L"\"";

    /* Table count */
    if (QueryPrimary(ADB,
        "SELECT COUNT(*) FROM ALL_TABLES "
        "WHERE OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA')", LRes) && !LRes.rows.empty())
        LJson += L",\"table_count\":" + LRes.rows[0][0];

    /* Character set */
    if (QueryPrimary(ADB,
        "SELECT VALUE FROM NLS_DATABASE_PARAMETERS WHERE PARAMETER = 'NLS_CHARACTERSET'",
        LRes) && !LRes.rows.empty())
        LJson += L",\"charset\":\"" + JsonEscape(LRes.rows[0][0]) + L"\"";

    /* Database size (approximate, user tablespace) */
    if (QueryPrimary(ADB,
        "SELECT SUM(BYTES) FROM USER_SEGMENTS", LRes) && !LRes.rows.empty())
    {
        auto& LSize = LRes.rows[0][0];
        LJson += L",\"file_size\":" + (LSize.empty() ? L"0" : LSize);
    }

    LJson += L"}";
    return LJson;
}

/* ---- GetTableSQL (DBMS_METADATA.GET_DDL) ---- */

std::wstring MetaGetTableSQL(OracleDB* ADB, const wchar_t* ATable)
{
    SimpleResult LRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT DBMS_METADATA.GET_DDL('TABLE', '%s', "
        "SYS_CONTEXT('USERENV','CURRENT_SCHEMA')) FROM DUAL", ATable, LRes))
    {
        /* Fallback: try as VIEW */
        if (!QueryPrimaryParam(ADB,
            "SELECT DBMS_METADATA.GET_DDL('VIEW', '%s', "
            "SYS_CONTEXT('USERENV','CURRENT_SCHEMA')) FROM DUAL", ATable, LRes))
            return L"";
    }

    if (LRes.rows.empty()) return L"";
    return LRes.rows[0].size() > 0 ? LRes.rows[0][0] : L"";
}

/* ---- GetTableInfo (detailed column info as JSON) ---- */

std::wstring MetaGetTableInfo(OracleDB* ADB, const wchar_t* ATable)
{
    /* Columns */
    SimpleResult LColRes;
    if (!QueryColumns(ADB, ATable, LColRes))
        return MetaFailed(ADB);

    /* PK columns */
    SimpleResult LPKRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT cc.COLUMN_NAME FROM ALL_CONS_COLUMNS cc "
        "JOIN ALL_CONSTRAINTS c ON c.OWNER = cc.OWNER "
        "AND c.CONSTRAINT_NAME = cc.CONSTRAINT_NAME "
        "WHERE c.OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND c.TABLE_NAME = '%s' AND c.CONSTRAINT_TYPE = 'P' "
        "ORDER BY cc.POSITION", ATable, LPKRes))
        return MetaFailed(ADB);

    std::vector<std::wstring> LPKCols;
    for (auto& R : LPKRes.rows) LPKCols.push_back(R[0]);

    /* FK columns */
    SimpleResult LFKRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT cc.COLUMN_NAME, rc_tab.TABLE_NAME, rcc.COLUMN_NAME, c.DELETE_RULE "
        "FROM ALL_CONSTRAINTS c "
        "JOIN ALL_CONS_COLUMNS cc ON cc.OWNER = c.OWNER "
        "AND cc.CONSTRAINT_NAME = c.CONSTRAINT_NAME "
        "JOIN ALL_CONSTRAINTS rc ON rc.OWNER = c.R_OWNER "
        "AND rc.CONSTRAINT_NAME = c.R_CONSTRAINT_NAME "
        "JOIN ALL_CONS_COLUMNS rcc ON rcc.OWNER = rc.OWNER "
        "AND rcc.CONSTRAINT_NAME = rc.CONSTRAINT_NAME "
        "AND rcc.POSITION = cc.POSITION "
        "JOIN ALL_TABLES rc_tab ON rc_tab.OWNER = rc.OWNER "
        "AND rc_tab.TABLE_NAME = rc.TABLE_NAME "
        "WHERE c.OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND c.TABLE_NAME = '%s' AND c.CONSTRAINT_TYPE = 'R'", ATable, LFKRes))
        return MetaFailed(ADB);

    /* Unique columns */
    SimpleResult LUniRes;
    if (!QueryPrimaryParam(ADB,
        "SELECT cc.COLUMN_NAME FROM ALL_CONS_COLUMNS cc "
        "JOIN ALL_CONSTRAINTS c ON c.OWNER = cc.OWNER "
        "AND c.CONSTRAINT_NAME = cc.CONSTRAINT_NAME "
        "WHERE c.OWNER = SYS_CONTEXT('USERENV','CURRENT_SCHEMA') "
        "AND c.TABLE_NAME = '%s' AND c.CONSTRAINT_TYPE = 'U'", ATable, LUniRes))
        return MetaFailed(ADB);

    /* Build maps */
    struct FKInfo { std::wstring table, col, onDelete; };
    std::vector<std::pair<std::wstring, FKInfo>> LFKMap;
    for (auto& R : LFKRes.rows)
    {
        FKInfo LFK;
        LFK.table = R.size() > 1 ? R[1] : L"";
        LFK.col = R.size() > 2 ? R[2] : L"";
        LFK.onDelete = R.size() > 3 ? R[3] : L"NO ACTION";
        LFKMap.push_back({R[0], LFK});
    }

    std::vector<std::wstring> LUniqueSet;
    for (auto& R : LUniRes.rows) LUniqueSet.push_back(R[0]);

    /* Build JSON */
    auto LTableName = ATable ? std::wstring(ATable) : L"";
    std::wstring LJson = L"{\"name\":\"" + JsonEscape(LTableName) + L"\"";
    LJson += L",\"columns\":[";

    for (size_t i = 0; i < LColRes.rows.size(); i++)
    {
        if (i > 0) LJson += L",";
        auto& R = LColRes.rows[i];
        auto LName    = R.size() > 0 ? R[0] : L"";
        auto LType    = R.size() > 1 ? R[1] : L"";
        auto LNullStr = R.size() > 2 ? R[2] : L"Y";
        auto LDefault = R.size() > 3 ? R[3] : L"";
        auto LPrec    = R.size() > 6 ? R[6] : L"";
        auto LScale   = R.size() > 7 ? R[7] : L"";
        auto LVirtual = R.size() > 8 ? R[8] : L"";
        auto LIdentity= R.size() > 9 ? R[9] : L"";

        bool LNotNull = (LNullStr == L"N");

        std::wstring LFullType = LType;
        if (!LPrec.empty() && LPrec != L"0")
        {
            LFullType += L"(" + LPrec;
            if (!LScale.empty() && LScale != L"0")
                LFullType += L"," + LScale;
            LFullType += L")";
        }

        int LPK = 0;
        for (auto& pk : LPKCols)
        {
            if (pk == LName) { LPK = 1; break; }
        }

        bool LIsUnique = false;
        for (auto& u : LUniqueSet)
        {
            if (u == LName) { LIsUnique = true; break; }
        }

        std::wstring LFKTable, LFKCol, LFKOnDel;
        for (auto& fk : LFKMap)
        {
            if (fk.first == LName)
            {
                LFKTable = fk.second.table;
                LFKCol = fk.second.col;
                LFKOnDel = fk.second.onDelete;
                break;
            }
        }

        int LGenerated = 0;
        if (LVirtual == L"YES") LGenerated = 3;

        while (!LDefault.empty() && LDefault.back() == L' ')
            LDefault.pop_back();

        bool LHasDefault = !LDefault.empty();

        LJson += L"{\"cid\":" + std::to_wstring(i);
        LJson += L",\"name\":\"" + JsonEscape(LName) + L"\"";
        LJson += L",\"type\":\"" + JsonEscape(LFullType) + L"\"";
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
            LJson += L",\"fk_on_update\":\"NO ACTION\"";
            LJson += L",\"fk_on_delete\":\"" + JsonEscape(LFKOnDel) + L"\"";
        }
        if (LGenerated > 0)
            LJson += L",\"generated\":" + std::to_wstring(LGenerated);
        if (LIdentity == L"YES")
            LJson += L",\"auto_increment\":true";
        LJson += L"}";
    }

    LJson += L"]}";
    return LJson;
}
