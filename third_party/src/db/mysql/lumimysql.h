/**
 * lumimysql.h - MySQL/MariaDB wrapper DLL public API
 *
 * Conventions (matching lumisqlite.dll):
 *   - Calling convention: __stdcall
 *   - Strings: const wchar_t* (UTF-16LE)
 *   - Handles: opaque void* (HMySQLDB, HMySQLStmt)
 *   - Metadata: JSON wchar_t* buffer + length
 *   - Result codes: LumiMysql_OK(0), LumiMysql_ERROR(1), LumiMysql_ROW(100), LumiMysql_DONE(101)
 */
#ifndef LUMI_MYSQL_H
#define LUMI_MYSQL_H

#ifdef __cplusplus
extern "C" {
#endif

#ifdef LUMI_MYSQL_EXPORTS
  #define LUMI_API __declspec(dllexport)
#else
  #define LUMI_API __declspec(dllimport)
#endif

#include <stdint.h>

/* ---- Opaque handles ---- */
typedef void* HMySQLDB;
typedef void* HMySQLStmt;

/* ---- Result codes ---- */
#define LumiMysql_OK         0
#define LumiMysql_ERROR      1
#define LumiMysql_BUSY       5
#define LumiMysql_NOMEM      7
#define LumiMysql_MISUSE    21
#define LumiMysql_ROW      100
#define LumiMysql_DONE     101

/* ---- Column types ---- */
#define LumiMysql_INTEGER    1
#define LumiMysql_FLOAT      2
#define LumiMysql_TEXT        3
#define LumiMysql_BLOB       4
#define LumiMysql_NULL       5
#define LumiMysql_DATE       6
#define LumiMysql_DATETIME   7

/* ---- TLS modes (LumiMysql_TlsMode): what the address's sslmode, or the older ssl / sslverify / sslca, chose ---- */
#define LumiMysql_TLS_LEGACY       0   /* no option: verify-full when the server does TLS, unencrypted when it does not */
#define LumiMysql_TLS_DISABLE      1
#define LumiMysql_TLS_PREFER       2
#define LumiMysql_TLS_REQUIRE      3   /* TLS required, the certificate not checked (sslverify=0) */
#define LumiMysql_TLS_VERIFY_FULL  4   /* TLS required, the certificate and the host name checked (ssl=1, sslca) */

/* ---- Lifecycle ---- */

/* AURI: mysql://user:password@host:port/database?name=value&...
   TLS: sslmode=disable | prefer | require | verify-full (and sslca=<PEM file> with verify-full). Without sslmode the old
   spellings stand: sslverify=0 = require, ssl=1 or sslca = verify-full, none = verify-full when the server does TLS and
   an unencrypted connection when it does not. "require" and "verify-full" never log in without TLS. */
LUMI_API int __stdcall LumiMysql_Open(const wchar_t* AURI, HMySQLDB* AOutDB);

LUMI_API int __stdcall LumiMysql_Close(HMySQLDB ADB);

LUMI_API const wchar_t* __stdcall LumiMysql_GetErrorMessage(HMySQLDB ADB);
LUMI_API int __stdcall LumiMysql_GetErrorCode(HMySQLDB ADB);
LUMI_API int __stdcall LumiMysql_Ping(HMySQLDB ADB);

/* 세션을 접속 직후로 되돌리고 문자 집합을 다시 정한다. ADatabaseChanged != 0 이면 접속한 데이터베이스로 돌아간다. */
LUMI_API int __stdcall LumiMysql_ResetSession(HMySQLDB ADB, int ADatabaseChanged);

/* 명령 하나의 답을 기다리는 최대 시간(ms, 0 = 제한 없음). 넘기면 그 호출은 오류로 끝나고 연결은 broken 이 된다. */
LUMI_API int __stdcall LumiMysql_SetCommandTimeout(HMySQLDB ADB, int ATimeoutMs);
LUMI_API int __stdcall LumiMysql_IsBroken(HMySQLDB ADB);
LUMI_API const wchar_t* __stdcall LumiMysql_ServerVersion(HMySQLDB ADB);

/* The TLS cipher of the connection (as the server and the client agreed, e.g. TLS_AES_256_GCM_SHA384); empty when the
   connection is not encrypted. Read once, when the connection was opened. */
LUMI_API const wchar_t* __stdcall LumiMysql_SslCipher(HMySQLDB ADB);
/* The TLS mode the address chose: one of LumiMysql_TLS_*. An unencrypted connection in LumiMysql_TLS_LEGACY or
   LumiMysql_TLS_PREFER is one that fell back because the server does not do TLS. */
LUMI_API int __stdcall LumiMysql_TlsMode(HMySQLDB ADB);

/* ---- Query Execution ---- */

LUMI_API int __stdcall LumiMysql_Execute(HMySQLDB ADB, const wchar_t* ASQL);
LUMI_API int64_t __stdcall LumiMysql_AffectedRows(HMySQLDB ADB);
LUMI_API int64_t __stdcall LumiMysql_LastInsertId(HMySQLDB ADB);

/* ---- Prepared Statement ---- */

LUMI_API int __stdcall LumiMysql_Prepare(HMySQLDB ADB, const wchar_t* ASQL,
    HMySQLStmt* AOutStmt);
LUMI_API int __stdcall LumiMysql_Step(HMySQLStmt AStmt);
LUMI_API int __stdcall LumiMysql_Finalize(HMySQLStmt AStmt);
LUMI_API int __stdcall LumiMysql_Reset(HMySQLStmt AStmt);

/* ---- Column Info ---- */

LUMI_API int __stdcall LumiMysql_ColumnCount(HMySQLStmt AStmt);
LUMI_API const wchar_t* __stdcall LumiMysql_ColumnName(HMySQLStmt AStmt, int ACol);
LUMI_API int __stdcall LumiMysql_ColumnType(HMySQLStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiMysql_ColumnDeclType(HMySQLStmt AStmt, int ACol);
/* The decimals of a DECIMAL/NUMERIC column of a table; -1 when it is none or what it keeps is not known. */
LUMI_API int __stdcall LumiMysql_ColumnDecimals(HMySQLStmt AStmt, int ACol);
/* The digits a decimal column or expression can have, 0 when the server does not say. */
LUMI_API int __stdcall LumiMysql_ColumnPrecision(HMySQLStmt AStmt, int ACol);
LUMI_API int64_t __stdcall LumiMysql_ColumnInt64(HMySQLStmt AStmt, int ACol);
LUMI_API double __stdcall LumiMysql_ColumnDouble(HMySQLStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiMysql_ColumnText(HMySQLStmt AStmt, int ACol);
LUMI_API const void* __stdcall LumiMysql_ColumnBlob(HMySQLStmt AStmt, int ACol);
LUMI_API int __stdcall LumiMysql_ColumnBytes(HMySQLStmt AStmt, int ACol);
LUMI_API int __stdcall LumiMysql_ColumnIsNull(HMySQLStmt AStmt, int ACol);

/* ---- Parameter Binding ---- */

LUMI_API int __stdcall LumiMysql_BindParamCount(HMySQLStmt AStmt);
LUMI_API int __stdcall LumiMysql_BindInt64(HMySQLStmt AStmt, int AIdx, int64_t AValue);
LUMI_API int __stdcall LumiMysql_BindDouble(HMySQLStmt AStmt, int AIdx, double AValue);
LUMI_API int __stdcall LumiMysql_BindDecimal(HMySQLStmt AStmt, int AIdx, const wchar_t* AText);
LUMI_API int __stdcall LumiMysql_BindText(HMySQLStmt AStmt, int AIdx, const wchar_t* AValue);
LUMI_API int __stdcall LumiMysql_BindBlob(HMySQLStmt AStmt, int AIdx,
    const void* AData, int ASize);
LUMI_API int __stdcall LumiMysql_BindNull(HMySQLStmt AStmt, int AIdx);

/* ---- Transaction ---- */

LUMI_API int __stdcall LumiMysql_Begin(HMySQLDB ADB);
LUMI_API int __stdcall LumiMysql_Commit(HMySQLDB ADB);
LUMI_API int __stdcall LumiMysql_Rollback(HMySQLDB ADB);
LUMI_API int __stdcall LumiMysql_IsAutoCommit(HMySQLDB ADB);
LUMI_API int __stdcall LumiMysql_InTransaction(HMySQLDB ADB);

/* ---- Interrupt ---- */

LUMI_API int __stdcall LumiMysql_Kill(HMySQLDB ADB);

/* ---- Metadata (JSON) ---- */

LUMI_API int __stdcall LumiMysql_GetTables(HMySQLDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiMysql_GetColumns(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiMysql_GetIndexes(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiMysql_GetForeignKeys(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiMysql_GetTriggers(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiMysql_GetDBInfo(HMySQLDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiMysql_GetTableSQL(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiMysql_GetTableInfo(HMySQLDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);

#ifdef __cplusplus
}
#endif

#endif /* LUMI_MYSQL_H */
