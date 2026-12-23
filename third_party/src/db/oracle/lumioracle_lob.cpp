/**
 * lumioracle_lob.cpp - LOB read, PL/SQL block execution, DBMS_OUTPUT capture
 *
 * LOB: OCILobGetLength2 + OCILobRead2 for CLOB/BLOB reading.
 * DBMS_OUTPUT: ENABLE → execute block → GET_LINES to capture output.
 */
#include "lumioracle.h"
#include "lumioracle_internal.h"
#include <cstring>
#include <cwchar>

/* ================================================================ */
/*                          LOB Read                                 */
/* ================================================================ */

int LobRead(OracleStmt* AStmt, int ACol, void* ABuf, int ABufSize, int* AOutLen)
{
    if (!AStmt || !ABuf || ABufSize <= 0 || !AOutLen)
        return LumiOracle_MISUSE;
    *AOutLen = 0;

    if (ACol < 0 || ACol >= AStmt->colCount)
        return LumiOracle_MISUSE;

    auto& LDef = AStmt->defines[ACol];
    if (!LDef.isLob || !LDef.lobLocator)
        return LumiOracle_MISUSE;

    if (LDef.indicator == -1)
        return LumiOracle_OK;  /* NULL LOB */

    auto* LDB = AStmt->db;

    /* Get LOB length */
    oraub8 LLobLen = 0;
    sword LRC = OCILobGetLength2(LDB->svcWorker, LDB->errWorker,
        LDef.lobLocator, &LLobLen);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(LDB, LDB->errWorker);
        return LumiOracle_ERROR;
    }

    if (LLobLen == 0)
        return LumiOracle_OK;

    /* Read LOB data.
       - BLOB  → byte mode (csid=0, byte amount).
       - CLOB  → char mode, UTF-16 output, implicit charset form.
       - NCLOB → char mode, UTF-16 output, national charset form. NCLOB has the
                 same OCI type (SQLT_CLOB) as CLOB; it is distinguished by the
                 charset form captured at describe time (csForm == SQLCS_NCHAR). */
    bool LIsChar = (LDef.ociType == SQLT_CLOB);  /* CLOB or NCLOB */
    oraub8 LByteAmt = 0;
    oraub8 LCharAmt = 0;
    ub1 LCsForm = SQLCS_IMPLICIT;
    ub2 LCsId = 0;

    if (LIsChar)
    {
        LCharAmt = (oraub8)(ABufSize / sizeof(wchar_t));
        LByteAmt = 0;
        LCsForm = (LDef.csForm == SQLCS_NCHAR) ? SQLCS_NCHAR : SQLCS_IMPLICIT;
        LCsId = OCI_UTF16ID;
    }
    else
    {
        /* BLOB: raw bytes, no charset. */
        LByteAmt = (oraub8)ABufSize;
        LCharAmt = 0;
        LCsForm = SQLCS_IMPLICIT;
        LCsId = 0;
    }

    LRC = OCILobRead2(LDB->svcWorker, LDB->errWorker,
        LDef.lobLocator,
        &LByteAmt, &LCharAmt,
        1,  /* offset (1-based) */
        ABuf, (oraub8)ABufSize,
        OCI_ONE_PIECE,
        nullptr, nullptr,
        LCsId, LCsForm);

    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO
        && LRC != OCI_NEED_DATA)
    {
        SetErrorFromOCI(LDB, LDB->errWorker);
        return LumiOracle_ERROR;
    }

    if (LIsChar)
        *AOutLen = (int)(LCharAmt * sizeof(wchar_t));
    else
        *AOutLen = (int)LByteAmt;

    return LumiOracle_OK;
}

/* ================================================================ */
/*                   DBMS_OUTPUT Enable/Read                         */
/* ================================================================ */

/* Helper: execute a PL/SQL block on primary connection */
static bool ExecPLSQL(OracleDB* ADB, const wchar_t* ASQL)
{
    OCIStmt* LStmt = nullptr;
    sword LRC = OCIHandleAlloc(ADB->env, (void**)&LStmt, OCI_HTYPE_STMT, 0, nullptr);
    if (LRC != OCI_SUCCESS) return false;

    ub4 LSQLLen = (ub4)wcslen(ASQL);
    LRC = OCIStmtPrepare(LStmt, ADB->errPrimary, (const OraText*)ASQL,
        LSQLLen * sizeof(wchar_t), OCI_NTV_SYNTAX, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return false;
    }

    LRC = OCIStmtExecute(ADB->svcPrimary, LStmt, ADB->errPrimary,
        1, 0, nullptr, nullptr, OCI_DEFAULT);
    bool LOk = (LRC == OCI_SUCCESS || LRC == OCI_SUCCESS_WITH_INFO);

    OCIHandleFree(LStmt, OCI_HTYPE_STMT);
    return LOk;
}

/* Helper: execute PL/SQL block on worker with DBMS_OUTPUT capture */
static bool ExecWorkerPLSQL(OracleDB* ADB, const wchar_t* ASQL)
{
    OCIStmt* LStmt = nullptr;
    sword LRC = OCIHandleAlloc(ADB->env, (void**)&LStmt, OCI_HTYPE_STMT, 0, nullptr);
    if (LRC != OCI_SUCCESS)
    {
        SetError(ADB, LumiOracle_NOMEM, L"OCIHandleAlloc(stmt) failed");
        return false;
    }

    ub4 LSQLLen = (ub4)wcslen(ASQL);
    LRC = OCIStmtPrepare(LStmt, ADB->errWorker, (const OraText*)ASQL,
        LSQLLen * sizeof(wchar_t), OCI_NTV_SYNTAX, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(ADB, ADB->errWorker);
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return false;
    }

    LRC = OCIStmtExecute(ADB->svcWorker, LStmt, ADB->errWorker,
        1, 0, nullptr, nullptr, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        SetErrorFromOCI(ADB, ADB->errWorker);
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return false;
    }

    OCIHandleFree(LStmt, OCI_HTYPE_STMT);
    return true;
}

/* Helper: read all DBMS_OUTPUT lines on worker connection */
static std::wstring CaptureDbmsOutput(OracleDB* ADB)
{
    /* PL/SQL block to retrieve DBMS_OUTPUT lines:
       DECLARE
         v_lines  DBMS_OUTPUT.CHARARR;
         v_num    INTEGER := 32767;
       BEGIN
         DBMS_OUTPUT.GET_LINES(v_lines, v_num);
         :1 := v_num;
         IF v_num > 0 THEN
           :2 := v_lines(1);
           -- (simplified: we concatenate in a loop)
         END IF;
       END;

       Simpler approach: use a cursor loop to avoid complex array binding.
    */

    /* We'll use a simpler approach: call GET_LINE in a loop */
    static const wchar_t* LSQL =
        L"DECLARE "
        L"  v_line VARCHAR2(32767); "
        L"  v_stat INTEGER; "
        L"  v_result CLOB := ''; "
        L"BEGIN "
        L"  LOOP "
        L"    DBMS_OUTPUT.GET_LINE(v_line, v_stat); "
        L"    EXIT WHEN v_stat != 0; "
        L"    v_result := v_result || v_line || CHR(10); "
        L"  END LOOP; "
        L"  :out_text := v_result; "
        L"END;";

    OCIStmt* LStmt = nullptr;
    sword LRC = OCIHandleAlloc(ADB->env, (void**)&LStmt, OCI_HTYPE_STMT, 0, nullptr);
    if (LRC != OCI_SUCCESS) return L"";

    ub4 LSQLLen = (ub4)wcslen(LSQL);
    LRC = OCIStmtPrepare(LStmt, ADB->errWorker, (const OraText*)LSQL,
        LSQLLen * sizeof(wchar_t), OCI_NTV_SYNTAX, OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return L"";
    }

    /* Bind output variable as string */
    static const int OUT_BUF_CHARS = 65536;
    auto* LOutBuf = new wchar_t[OUT_BUF_CHARS];
    memset(LOutBuf, 0, OUT_BUF_CHARS * sizeof(wchar_t));
    sb2 LInd = 0;
    ub2 LRetLen = 0;

    OCIBind* LBind = nullptr;
    LRC = OCIBindByPos(LStmt, &LBind, ADB->errWorker, 1,
        LOutBuf, (sb4)(OUT_BUF_CHARS * sizeof(wchar_t)),
        SQLT_STR, &LInd, &LRetLen, nullptr, 0, nullptr,
        OCI_DEFAULT);
    if (LRC != OCI_SUCCESS && LRC != OCI_SUCCESS_WITH_INFO)
    {
        delete[] LOutBuf;
        OCIHandleFree(LStmt, OCI_HTYPE_STMT);
        return L"";
    }

    LRC = OCIStmtExecute(ADB->svcWorker, LStmt, ADB->errWorker,
        1, 0, nullptr, nullptr, OCI_DEFAULT);

    std::wstring LResult;
    if ((LRC == OCI_SUCCESS || LRC == OCI_SUCCESS_WITH_INFO) && LInd != -1)
        LResult = LOutBuf;

    delete[] LOutBuf;
    OCIHandleFree(LStmt, OCI_HTYPE_STMT);
    return LResult;
}

/* ================================================================ */
/*                      ExecuteBlock                                 */
/* ================================================================ */

int ExecBlock(OracleDB* ADB, const wchar_t* ASQL)
{
    if (!ADB || !ASQL) return LumiOracle_MISUSE;

    /* Enable DBMS_OUTPUT */
    ExecWorkerPLSQL(ADB,
        L"BEGIN DBMS_OUTPUT.ENABLE(1000000); END;");

    /* Execute the user's PL/SQL block */
    if (!ExecWorkerPLSQL(ADB, ASQL))
        return LumiOracle_ERROR;

    /* Capture DBMS_OUTPUT (captured on the worker connection before taking the
       state lock — CaptureDbmsOutput runs OCI calls of its own). */
    std::wstring LCaptured = CaptureDbmsOutput(ADB);

    AcquireSRWLockExclusive(&ADB->stateLock);
    ADB->dbmsOutputBuf = LCaptured;
    ADB->lastErrorCode = 0;
    ADB->lastError.clear();
    ReleaseSRWLockExclusive(&ADB->stateLock);
    return LumiOracle_OK;
}

/* ================================================================ */
/*                     ReadDbmsOutput                                */
/* ================================================================ */

int ReadDbmsOutput(OracleDB* ADB, wchar_t* ABuf, int ABufLen)
{
    if (!ADB) return 0;
    /* Copy under the state lock so a concurrent ExecBlock swap of dbmsOutputBuf
       cannot invalidate the source mid-copy. */
    AcquireSRWLockShared(&ADB->stateLock);
    int LResult = CopyToBuffer(ADB->dbmsOutputBuf, ABuf, ABufLen);
    ReleaseSRWLockShared(&ADB->stateLock);
    return LResult;
}
