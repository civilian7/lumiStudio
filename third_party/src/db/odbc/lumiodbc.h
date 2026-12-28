/**
 * lumiodbc.h - ODBC wrapper DLL public API
 *
 * Conventions (matching lumimysql.dll / lumipgsql.dll):
 *   - Calling convention: __stdcall
 *   - Strings: const wchar_t* (UTF-16LE)
 *   - Handles: opaque void* (HOdbcDB, HOdbcStmt)
 *   - Metadata: JSON wchar_t* buffer + length
 *   - Result codes: LumiOdbc_OK(0), LumiOdbc_ERROR(1), LumiOdbc_ROW(100), LumiOdbc_DONE(101)
 */
#ifndef LUMI_ODBC_H
#define LUMI_ODBC_H

#ifdef __cplusplus
extern "C" {
#endif

#ifdef LUMI_ODBC_EXPORTS
  #define LUMI_API __declspec(dllexport)
#else
  #define LUMI_API __declspec(dllimport)
#endif

#include <stdint.h>

/* ---- Opaque handles ---- */
typedef void* HOdbcDB;
typedef void* HOdbcStmt;

/* ---- Result codes ---- */
#define LumiOdbc_OK         0
#define LumiOdbc_ERROR      1
#define LumiOdbc_BUSY       5
#define LumiOdbc_NOMEM      7
#define LumiOdbc_MISUSE    21
#define LumiOdbc_ROW      100
#define LumiOdbc_DONE     101

/* ---- Column types ---- */
#define LumiOdbc_INTEGER    1
#define LumiOdbc_FLOAT      2
#define LumiOdbc_TEXT       3
#define LumiOdbc_BLOB       4
#define LumiOdbc_NULL       5
#define LumiOdbc_DATE       6
#define LumiOdbc_DATETIME   7

/* ---- Lifecycle ---- */

/* AURI: scheme://user:password@host:port/database?name=value&... (driver, dsn, trusted_connection, encrypt,
   trustservercertificate). With one of Microsoft's drivers for SQL Server the connection is encrypted and the server's
   certificate checked, unless encrypt= or trustservercertificate= say otherwise; a DSN and other drivers get only what
   the address has. */
LUMI_API int __stdcall LumiOdbc_Open(const wchar_t* AURI, HOdbcDB* AOutDB);

LUMI_API int __stdcall LumiOdbc_Close(HOdbcDB ADB);

LUMI_API const wchar_t* __stdcall LumiOdbc_GetErrorMessage(HOdbcDB ADB);
LUMI_API int __stdcall LumiOdbc_GetErrorCode(HOdbcDB ADB);
/* 마지막 에러의 SQLSTATE (5자 ASCII, 예: "23000"). 진단 없으면 빈 문자열. */
LUMI_API const wchar_t* __stdcall LumiOdbc_GetSqlState(HOdbcDB ADB);
LUMI_API int __stdcall LumiOdbc_Ping(HOdbcDB ADB);

/* 명령 하나의 답을 기다리는 최대 시간(ms, 0 = 제한 없음). 넘기면 그 호출은 오류로 끝나고 연결은 broken 이 된다. */
LUMI_API int __stdcall LumiOdbc_SetCommandTimeout(HOdbcDB ADB, int ATimeoutMs);
LUMI_API int __stdcall LumiOdbc_IsBroken(HOdbcDB ADB);
LUMI_API const wchar_t* __stdcall LumiOdbc_ServerVersion(HOdbcDB ADB);

/* ---- Query Execution ---- */

LUMI_API int __stdcall LumiOdbc_Execute(HOdbcDB ADB, const wchar_t* ASQL);
LUMI_API int64_t __stdcall LumiOdbc_AffectedRows(HOdbcDB ADB);
LUMI_API int64_t __stdcall LumiOdbc_LastInsertId(HOdbcDB ADB);

/* ---- Prepared Statement ---- */

LUMI_API int __stdcall LumiOdbc_Prepare(HOdbcDB ADB, const wchar_t* ASQL,
    HOdbcStmt* AOutStmt);
/* SQL Server: a statement whose changed rows are to be counted for certain. It is run together with a question for
   @@ROWCOUNT, which SET NOCOUNT ON does not hide and the counts of a trigger do not change; its own result sets are read
   and dropped. The first Step answers DONE, and then LumiOdbc_AffectedRows is what @@ROWCOUNT says. */
LUMI_API int __stdcall LumiOdbc_PrepareCounted(HOdbcDB ADB, const wchar_t* ASQL,
    HOdbcStmt* AOutStmt);
/* After the Step of such a statement: the largest count the server has told by itself (of a statement of a procedure or a
   trigger too), -1 when it has told none (SET NOCOUNT ON). */
LUMI_API int64_t __stdcall LumiOdbc_ToldRows(HOdbcDB ADB);
LUMI_API int __stdcall LumiOdbc_Step(HOdbcStmt AStmt);
/* For a statement whose rows nobody wants: runs it, if it has not run, and reads its results to the end. The command
   timeout holds for all of it, not for each row. LumiOdbc_DONE, or an error. */
LUMI_API int __stdcall LumiOdbc_ReadRest(HOdbcStmt AStmt);
LUMI_API int __stdcall LumiOdbc_Finalize(HOdbcStmt AStmt);
LUMI_API int __stdcall LumiOdbc_Reset(HOdbcStmt AStmt);

/* ---- Column Info ---- */

LUMI_API int __stdcall LumiOdbc_ColumnCount(HOdbcStmt AStmt);
LUMI_API const wchar_t* __stdcall LumiOdbc_ColumnName(HOdbcStmt AStmt, int ACol);
LUMI_API int __stdcall LumiOdbc_ColumnType(HOdbcStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiOdbc_ColumnDeclType(HOdbcStmt AStmt, int ACol);
/* The decimals of a DECIMAL/NUMERIC column of a table; -1 when it is none or what it keeps is not known. */
LUMI_API int __stdcall LumiOdbc_ColumnDecimals(HOdbcStmt AStmt, int ACol);
/* The digits before the decimal point that the column rounds away: 2 of numeric(5,-2), whose decimals are 0. 0: none. */
LUMI_API int __stdcall LumiOdbc_ColumnRoundedDigits(HOdbcStmt AStmt, int ACol);
/* The digits a decimal column or expression can have, 0 when the server does not say. */
LUMI_API int __stdcall LumiOdbc_ColumnPrecision(HOdbcStmt AStmt, int ACol);
LUMI_API int64_t __stdcall LumiOdbc_ColumnInt64(HOdbcStmt AStmt, int ACol);
LUMI_API double __stdcall LumiOdbc_ColumnDouble(HOdbcStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiOdbc_ColumnText(HOdbcStmt AStmt, int ACol);
LUMI_API const void* __stdcall LumiOdbc_ColumnBlob(HOdbcStmt AStmt, int ACol);
LUMI_API int __stdcall LumiOdbc_ColumnBytes(HOdbcStmt AStmt, int ACol);
LUMI_API int __stdcall LumiOdbc_ColumnIsNull(HOdbcStmt AStmt, int ACol);

/* ---- Parameter Binding ---- */

/* The DBMS behind the driver, as the driver names it: Oracle, PostgreSQL, Microsoft SQL Server, TEXT.. */
LUMI_API const wchar_t* __stdcall LumiOdbc_DbmsName(HOdbcDB ADB);
LUMI_API int __stdcall LumiOdbc_IsSqlServer(HOdbcDB ADB);
/* SQL Server: what the statements sent so far may have left in the session (LumiOdbc_SESSION_* added up). */
LUMI_API int __stdcall LumiOdbc_SessionState(HOdbcDB ADB);
/* SQL Server: the next request makes the session as after the login - open transaction, SET options, #temp tables; not the
   isolation level. No request of its own. ERROR: not SQL Server, or the driver cannot. */
LUMI_API int __stdcall LumiOdbc_RenewSession(HOdbcDB ADB);
LUMI_API int __stdcall LumiOdbc_DescribeParams(HOdbcStmt AStmt, int* ATypes, int ACount);
LUMI_API int __stdcall LumiOdbc_BindParamCount(HOdbcStmt AStmt);
LUMI_API int __stdcall LumiOdbc_BindInt64(HOdbcStmt AStmt, int AIdx, int64_t AValue);
LUMI_API int __stdcall LumiOdbc_BindDouble(HOdbcStmt AStmt, int AIdx, double AValue);
LUMI_API int __stdcall LumiOdbc_BindDecimal(HOdbcStmt AStmt, int AIdx, const wchar_t* AText,
    int APrecision, int AScale);
LUMI_API int __stdcall LumiOdbc_BindText(HOdbcStmt AStmt, int AIdx, const wchar_t* AValue);
LUMI_API int __stdcall LumiOdbc_BindBlob(HOdbcStmt AStmt, int AIdx,
    const void* AData, int ASize);
LUMI_API int __stdcall LumiOdbc_BindNull(HOdbcStmt AStmt, int AIdx);

/* ---- Transaction ---- */

LUMI_API int __stdcall LumiOdbc_Begin(HOdbcDB ADB);
LUMI_API int __stdcall LumiOdbc_Commit(HOdbcDB ADB);
LUMI_API int __stdcall LumiOdbc_Rollback(HOdbcDB ADB);
LUMI_API int __stdcall LumiOdbc_IsAutoCommit(HOdbcDB ADB);

/* ---- Cancel ---- */

LUMI_API int __stdcall LumiOdbc_Cancel(HOdbcDB ADB);

/* ---- Server-side info messages (PRINT / RAISERROR severity ≤ 10) ----
 *
 * Statement 실행 후 SQLGetDiagRec 로 SQLSTATE class '01' (warning) 항목들을 추출하여
 * 내부 ring buffer (64) 에 누적. 호출자가 LumiOdbc_DrainInfoMessages 로 수거.
 *
 * 한 라인 형식: "<sqlstate>\t<native_code>\t<message>".
 * 모든 라인은 '\n' 으로 join. ABuf 가 nil 또는 부족하면 필요 길이 반환 (재호출). */

#define LumiOdbc_INFO_BUF_SIZE 64

/* LumiOdbc_SessionState */
#define LumiOdbc_SESSION_TRANSACTION 1
#define LumiOdbc_SESSION_ISOLATION   2

LUMI_API int __stdcall LumiOdbc_GetInfoMessageCount(HOdbcDB ADB);
LUMI_API int __stdcall LumiOdbc_DrainInfoMessages(HOdbcDB ADB, wchar_t* ABuf, int ABufLen);

/* ---- Metadata (JSON) ---- */

LUMI_API int __stdcall LumiOdbc_GetTables(HOdbcDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOdbc_GetColumns(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOdbc_GetIndexes(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOdbc_GetForeignKeys(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOdbc_GetTriggers(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOdbc_GetDBInfo(HOdbcDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOdbc_GetTableSQL(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiOdbc_GetTableInfo(HOdbcDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);

#ifdef __cplusplus
}
#endif

#endif /* LUMI_ODBC_H */
