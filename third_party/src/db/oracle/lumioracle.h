/**
 * lumioracle.h - Oracle OCI wrapper DLL public API
 *
 * Conventions (matching lumimysql.dll / lumisqlite.dll):
 *   - Calling convention: __stdcall
 *   - Strings: const wchar_t* (UTF-16LE)
 *   - Handles: opaque void* (HOracleDB, HOracleStmt)
 *   - Metadata: JSON wchar_t* buffer + length
 *   - Result codes: LumiOracle_OK(0), LumiOracle_ERROR(1), LumiOracle_ROW(100), LumiOracle_DONE(101)
 *
 * OCI specifics:
 *   - OCIEnvNlsCreate with OCI_UTF16ID for native UTF-16 mode
 *   - All string parameters as wchar_t* (no UTF-8 conversion needed)
 *   - LOB support via OCILobLocator + OCILobRead2
 *   - DBMS_OUTPUT capture via ENABLE + GET_LINES
 */
#ifndef LUMI_ORACLE_H
#define LUMI_ORACLE_H

#ifdef __cplusplus
extern "C" {
#endif

#ifdef LUMI_ORACLE_EXPORTS
  #define LUMI_API __declspec(dllexport)
#else
  #define LUMI_API __declspec(dllimport)
#endif

#include <stdint.h>

/* ---- Opaque handles ---- */
typedef void* HOracleDB;
typedef void* HOracleStmt;

/* ---- Result codes ---- */
#define LumiOracle_OK         0
#define LumiOracle_ERROR      1
#define LumiOracle_BUSY       5
#define LumiOracle_NOMEM      7
#define LumiOracle_MISUSE    21
#define LumiOracle_ROW      100
#define LumiOracle_DONE     101

/* ---- Column types ---- */
#define LumiOracle_INTEGER    1
#define LumiOracle_FLOAT      2
#define LumiOracle_TEXT        3
#define LumiOracle_BLOB       4
#define LumiOracle_NULL       5
#define LumiOracle_DATE       6
#define LumiOracle_DATETIME   7
#define LumiOracle_CLOB       8
#define LumiOracle_NCLOB      9

/* ---- Flags for LumiOracle_Open ---- */
#define LumiOracle_FLAG_SYSDBA  0x0001

/* ---- Lifecycle ---- */

LUMI_API int __stdcall LumiOracle_Open(const wchar_t* AURI, HOracleDB* AOutDB);
LUMI_API int __stdcall LumiOracle_Close(HOracleDB ADB);

LUMI_API const wchar_t* __stdcall LumiOracle_GetErrorMessage(HOracleDB ADB);
LUMI_API int __stdcall LumiOracle_GetErrorCode(HOracleDB ADB);
LUMI_API int __stdcall LumiOracle_Ping(HOracleDB ADB);

/* 명령 하나의 답을 기다리는 최대 시간(ms, 0 = 제한 없음). 넘기면 그 호출은 오류로 끝나고 연결은 broken 이 된다.
   Oracle 클라이언트 18c 이상이어야 한다 — 옛 클라이언트에서는 오류를 돌려준다. */
LUMI_API int __stdcall LumiOracle_SetCommandTimeout(HOracleDB ADB, int ATimeoutMs);
LUMI_API int __stdcall LumiOracle_SetClientName(HOracleDB ADB, const wchar_t* AName);
LUMI_API int __stdcall LumiOracle_IsBroken(HOracleDB ADB);
LUMI_API const wchar_t* __stdcall LumiOracle_ServerVersion(HOracleDB ADB);

/* ---- Query Execution ---- */

LUMI_API int __stdcall LumiOracle_Execute(HOracleDB ADB, const wchar_t* ASQL);
LUMI_API int64_t __stdcall LumiOracle_AffectedRows(HOracleDB ADB);

/* ---- Prepared Statement ---- */

LUMI_API int __stdcall LumiOracle_Prepare(HOracleDB ADB, const wchar_t* ASQL,
    HOracleStmt* AOutStmt);
LUMI_API int __stdcall LumiOracle_Step(HOracleStmt AStmt);
LUMI_API int __stdcall LumiOracle_Finalize(HOracleStmt AStmt);
LUMI_API int __stdcall LumiOracle_Reset(HOracleStmt AStmt);

/* ---- Column Info ---- */

LUMI_API int __stdcall LumiOracle_ColumnCount(HOracleStmt AStmt);
LUMI_API const wchar_t* __stdcall LumiOracle_ColumnName(HOracleStmt AStmt, int ACol);
LUMI_API int __stdcall LumiOracle_ColumnType(HOracleStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiOracle_ColumnDeclType(HOracleStmt AStmt, int ACol);
/* The digits before the decimal point that the column rounds away: 2 of number(5,-2), declared as NUMBER(7). 0: none. */
LUMI_API int __stdcall LumiOracle_ColumnRoundedDigits(HOracleStmt AStmt, int ACol);
/* The digits a decimal column or expression can have, 0 when the server does not say. */
LUMI_API int __stdcall LumiOracle_ColumnPrecision(HOracleStmt AStmt, int ACol);
LUMI_API int64_t __stdcall LumiOracle_ColumnInt64(HOracleStmt AStmt, int ACol);
LUMI_API double __stdcall LumiOracle_ColumnDouble(HOracleStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiOracle_ColumnText(HOracleStmt AStmt, int ACol);
LUMI_API const void* __stdcall LumiOracle_ColumnBlob(HOracleStmt AStmt, int ACol);
LUMI_API int __stdcall LumiOracle_ColumnBytes(HOracleStmt AStmt, int ACol);
LUMI_API int __stdcall LumiOracle_ColumnIsNull(HOracleStmt AStmt, int ACol);

/* ---- Parameter Binding ---- */

LUMI_API int __stdcall LumiOracle_BindParamCount(HOracleStmt AStmt);
LUMI_API int __stdcall LumiOracle_BindInt64(HOracleStmt AStmt, int AIdx, int64_t AValue);
LUMI_API int __stdcall LumiOracle_BindDouble(HOracleStmt AStmt, int AIdx, double AValue);
LUMI_API int __stdcall LumiOracle_BindNumber(HOracleStmt AStmt, int AIdx, const void* AData, int ASize);
LUMI_API int __stdcall LumiOracle_BindText(HOracleStmt AStmt, int AIdx, const wchar_t* AValue);
LUMI_API int __stdcall LumiOracle_BindBlob(HOracleStmt AStmt, int AIdx,
    const void* AData, int ASize);
LUMI_API int __stdcall LumiOracle_BindNull(HOracleStmt AStmt, int AIdx);
LUMI_API int __stdcall LumiOracle_BindTimestamp(HOracleStmt AStmt, int AIdx,
    int AYear, int AMonth, int ADay, int AHour, int AMinute, int ASecond, int AMilliSecond);

/* ---- OUT Parameter Binding (RETURNING / PL-SQL OUT) ---- */

LUMI_API int __stdcall LumiOracle_BindOutInt64(HOracleStmt AStmt, int AIdx);
LUMI_API int __stdcall LumiOracle_BindOutDouble(HOracleStmt AStmt, int AIdx);
LUMI_API int __stdcall LumiOracle_BindOutText(HOracleStmt AStmt, int AIdx, int ABufChars);
LUMI_API int __stdcall LumiOracle_GetOutIsNull(HOracleStmt AStmt, int AIdx);
LUMI_API int64_t __stdcall LumiOracle_GetOutInt64(HOracleStmt AStmt, int AIdx);
LUMI_API double __stdcall LumiOracle_GetOutDouble(HOracleStmt AStmt, int AIdx);
LUMI_API const wchar_t* __stdcall LumiOracle_GetOutText(HOracleStmt AStmt, int AIdx);

/* ---- Transaction ---- */

LUMI_API int __stdcall LumiOracle_Begin(HOracleDB ADB);
LUMI_API int __stdcall LumiOracle_Commit(HOracleDB ADB);
LUMI_API int __stdcall LumiOracle_Rollback(HOracleDB ADB);
LUMI_API int __stdcall LumiOracle_IsAutoCommit(HOracleDB ADB);

/* ---- Interrupt ---- */

LUMI_API int __stdcall LumiOracle_Cancel(HOracleDB ADB);

/* ---- LOB / PL-SQL / DBMS_OUTPUT ---- */

LUMI_API int __stdcall LumiOracle_ReadLob(HOracleStmt AStmt, int ACol,
    void* ABuf, int ABufSize, int* AOutLen);
LUMI_API int64_t __stdcall LumiOracle_ColumnLength(HOracleStmt AStmt, int ACol);
LUMI_API int __stdcall LumiOracle_ReadPart(HOracleStmt AStmt, int ACol, int64_t AOffset,
    void* ABuf, int ASize, int* AReceived);
LUMI_API int __stdcall LumiOracle_ExecuteBlock(HOracleDB ADB, const wchar_t* ASQL);
LUMI_API int __stdcall LumiOracle_ReadDbmsOutput(HOracleDB ADB,
    wchar_t* ABuf, int ABufLen);

/* ---- Metadata (JSON) ---- */

LUMI_API int __stdcall LumiOracle_GetTables(HOracleDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetViews(HOracleDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetColumns(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetIndexes(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetForeignKeys(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetTriggers(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetSequences(HOracleDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetProcedures(HOracleDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetFunctions(HOracleDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetPackages(HOracleDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetMaterializedViews(HOracleDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetDBLinks(HOracleDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetDBInfo(HOracleDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetTableSQL(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOracle_GetTableInfo(HOracleDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);

#ifdef __cplusplus
}
#endif

#endif /* LUMI_ORACLE_H */
