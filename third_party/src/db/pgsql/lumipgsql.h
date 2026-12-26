/**
 * lumipgsql.h - PostgreSQL wrapper DLL public API
 *
 * Conventions (matching lumimysql.dll / lumisqlite.dll):
 *   - Calling convention: __stdcall
 *   - Strings: const wchar_t* (UTF-16LE)
 *   - Handles: opaque void* (HPgDB, HPgStmt)
 *   - Metadata: JSON wchar_t* buffer + length
 *   - Result codes: LumiPgsql_OK(0), LumiPgsql_ERROR(1), LumiPgsql_ROW(100), LumiPgsql_DONE(101)
 */
#ifndef LUMI_PGSQL_H
#define LUMI_PGSQL_H

#ifdef __cplusplus
extern "C" {
#endif

#ifdef LUMI_PGSQL_EXPORTS
  #define LUMI_API __declspec(dllexport)
#else
  #define LUMI_API __declspec(dllimport)
#endif

#include <stdint.h>

/* ---- Opaque handles ---- */
typedef void* HPgDB;
typedef void* HPgStmt;

/* ---- Result codes ---- */
#define LumiPgsql_OK         0
#define LumiPgsql_ERROR      1
#define LumiPgsql_BUSY       5
#define LumiPgsql_NOMEM      7
#define LumiPgsql_MISUSE    21
#define LumiPgsql_ROW      100
#define LumiPgsql_DONE     101

/* ---- Column types ---- */
#define LumiPgsql_INTEGER    1
#define LumiPgsql_FLOAT      2
#define LumiPgsql_TEXT        3
#define LumiPgsql_BLOB       4
#define LumiPgsql_NULL       5
#define LumiPgsql_DATE       6
#define LumiPgsql_DATETIME   7

/* ---- Flags for LumiPgsql_Open ---- */
#define LumiPgsql_FLAG_SSL   0x0001

/* ---- Lifecycle ---- */

LUMI_API int __stdcall LumiPgsql_Open(const wchar_t* AURI, HPgDB* AOutDB);

LUMI_API int __stdcall LumiPgsql_Close(HPgDB ADB);

LUMI_API const wchar_t* __stdcall LumiPgsql_GetErrorMessage(HPgDB ADB);
LUMI_API int __stdcall LumiPgsql_GetErrorCode(HPgDB ADB);
LUMI_API int __stdcall LumiPgsql_Ping(HPgDB ADB);
LUMI_API const wchar_t* __stdcall LumiPgsql_ServerVersion(HPgDB ADB);

/* 명령 하나의 답을 기다리는 최대 시간(ms, 0 = 제한 없음). 넘기면 그 호출은 오류로 끝나고 연결은 broken 이 된다. */
LUMI_API int __stdcall LumiPgsql_SetCommandTimeout(HPgDB ADB, int ATimeoutMs);
LUMI_API int __stdcall LumiPgsql_IsBroken(HPgDB ADB);

/* ---- Query Execution ---- */

LUMI_API int __stdcall LumiPgsql_Execute(HPgDB ADB, const wchar_t* ASQL);
LUMI_API int64_t __stdcall LumiPgsql_AffectedRows(HPgDB ADB);
LUMI_API int64_t __stdcall LumiPgsql_LastInsertId(HPgDB ADB);

/* ---- Prepared Statement ---- */

LUMI_API int __stdcall LumiPgsql_Prepare(HPgDB ADB, const wchar_t* ASQL,
    HPgStmt* AOutStmt);
LUMI_API int __stdcall LumiPgsql_Step(HPgStmt AStmt);
LUMI_API int __stdcall LumiPgsql_Finalize(HPgStmt AStmt);
LUMI_API int __stdcall LumiPgsql_Reset(HPgStmt AStmt);

/* ---- Column Info ---- */

LUMI_API int __stdcall LumiPgsql_ColumnCount(HPgStmt AStmt);
LUMI_API const wchar_t* __stdcall LumiPgsql_ColumnName(HPgStmt AStmt, int ACol);
LUMI_API int __stdcall LumiPgsql_ColumnType(HPgStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiPgsql_ColumnDeclType(HPgStmt AStmt, int ACol);
LUMI_API int64_t __stdcall LumiPgsql_ColumnInt64(HPgStmt AStmt, int ACol);
LUMI_API double __stdcall LumiPgsql_ColumnDouble(HPgStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiPgsql_ColumnText(HPgStmt AStmt, int ACol);
LUMI_API const void* __stdcall LumiPgsql_ColumnBlob(HPgStmt AStmt, int ACol);
LUMI_API int __stdcall LumiPgsql_ColumnBytes(HPgStmt AStmt, int ACol);
LUMI_API int __stdcall LumiPgsql_ColumnIsNull(HPgStmt AStmt, int ACol);

/* ---- Parameter Binding ---- */

LUMI_API int __stdcall LumiPgsql_DescribeParams(HPgDB ADB, const wchar_t* ASQL, const int* ATypes, int ACount,
    int* AOutTypes);
LUMI_API int __stdcall LumiPgsql_BindParamCount(HPgStmt AStmt);
LUMI_API int __stdcall LumiPgsql_BindInt64(HPgStmt AStmt, int AIdx, int64_t AValue);
LUMI_API int __stdcall LumiPgsql_BindDouble(HPgStmt AStmt, int AIdx, double AValue);
LUMI_API int __stdcall LumiPgsql_BindNumeric(HPgStmt AStmt, int AIdx, const wchar_t* AText);
LUMI_API int __stdcall LumiPgsql_BindText(HPgStmt AStmt, int AIdx, const wchar_t* AValue);
LUMI_API int __stdcall LumiPgsql_BindBlob(HPgStmt AStmt, int AIdx,
    const void* AData, int ASize);
LUMI_API int __stdcall LumiPgsql_BindNull(HPgStmt AStmt, int AIdx);

/* ---- Transaction ---- */

LUMI_API int __stdcall LumiPgsql_Begin(HPgDB ADB);
LUMI_API int __stdcall LumiPgsql_Commit(HPgDB ADB);
LUMI_API int __stdcall LumiPgsql_Rollback(HPgDB ADB);
LUMI_API int __stdcall LumiPgsql_IsAutoCommit(HPgDB ADB);
LUMI_API int __stdcall LumiPgsql_TransactionStatus(HPgDB ADB);

/* ---- Interrupt ---- */

LUMI_API int __stdcall LumiPgsql_Cancel(HPgDB ADB);

/* ---- Server-side notices (NOTICE / WARNING / RAISE NOTICE 등)
 *
 * libpq 가 NoticeReceiver 콜백으로 비동기 전달. DLL 은 ring buffer 에 누적,
 * 호출자(Delphi 측)가 Drain 폴링으로 가져감. UI 가 메시지 패널에 표시.
 * 메인/워커 connection 모두 수집. */

#define LumiPgsql_NOTICE_BUF_SIZE 64  /* 보관 메시지 최대 갯수 (오래된 것부터 폐기) */

/* 한 번에 모든 누적 NOTICE 를 가져오고 버퍼를 비움.
 * 출력은 lines 단위 — 각 라인 사이 '\n' 구분자.
 * 형식: "<severity>\t<sqlstate>\t<message>" */
LUMI_API int __stdcall LumiPgsql_DrainNotices(HPgDB ADB, wchar_t* ABuf, int ABufLen);

/* 누적된 NOTICE 갯수만 조회 (Drain 없이) */
LUMI_API int __stdcall LumiPgsql_GetNoticeCount(HPgDB ADB);

/* ---- Bulk COPY FROM STDIN ----
 *
 * 사용 시퀀스:
 *   1) LumiPgsql_CopyBegin(db, "COPY tablename (col1,col2) FROM STDIN WITH (FORMAT csv)")
 *   2) 데이터 chunk 마다 LumiPgsql_CopyData(db, buf, len)
 *   3) LumiPgsql_CopyEnd(db, errMsgOpt)
 *
 * Multi-VALUES INSERT 보다 10~50배 빠름 — 대용량 import 핵심. */
LUMI_API int __stdcall LumiPgsql_CopyBegin(HPgDB ADB, const wchar_t* ASQL);
LUMI_API int __stdcall LumiPgsql_CopyData(HPgDB ADB, const char* AData, int ALen);
LUMI_API int __stdcall LumiPgsql_CopyEnd(HPgDB ADB, const wchar_t* AErrorMsg);

/* ---- Metadata (JSON) ---- */

LUMI_API int __stdcall LumiPgsql_GetTables(HPgDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiPgsql_GetColumns(HPgDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiPgsql_GetIndexes(HPgDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiPgsql_GetForeignKeys(HPgDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiPgsql_GetTriggers(HPgDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiPgsql_GetDBInfo(HPgDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiPgsql_GetTableSQL(HPgDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);
LUMI_API int __stdcall LumiPgsql_GetTableInfo(HPgDB ADB, const wchar_t* ATable,
    wchar_t* ABuf, int ABufLen);

#ifdef __cplusplus
}
#endif

#endif /* LUMI_PGSQL_H */
