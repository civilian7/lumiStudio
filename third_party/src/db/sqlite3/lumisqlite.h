/**
 * lumisqlite.dll — SQLite3 engine wrapper for DataChat
 *
 * Opaque handle + stdcall + PWideChar pattern (same as sc_editor.dll)
 * SQLite3 amalgamation is statically linked — no separate sqlite3.dll needed.
 */

#ifndef LUMI_SQLITE3_H
#define LUMI_SQLITE3_H

#include <stdint.h>

#ifdef LUMI_SQLITE3_EXPORTS
#define LUMI_API __declspec(dllexport)
#else
#define LUMI_API __declspec(dllimport)
#endif

#ifdef __cplusplus
extern "C" {
#endif

/* ── Opaque handles ── */
typedef void* HSQLiteDB;
typedef void* HSQLiteStmt;
typedef void* HSQLiteResult;

/* ── Result codes (compatible with SQLite) ── */
#define LumiSqlite_OK          0
#define LumiSqlite_ERROR       1
#define LumiSqlite_BUSY        5
#define LumiSqlite_LOCKED      6
#define LumiSqlite_NOMEM       7
#define LumiSqlite_READONLY    8
#define LumiSqlite_INTERRUPT   9
#define LumiSqlite_IOERR      10
#define LumiSqlite_CORRUPT    11
#define LumiSqlite_NOTFOUND   12
#define LumiSqlite_CANTOPEN   14
#define LumiSqlite_CONSTRAINT 19
#define LumiSqlite_MISUSE     21
#define LumiSqlite_RANGE      25
#define LumiSqlite_ROW       100
#define LumiSqlite_DONE      101

/* ── Open flags ── */
#define LumiSqlite_OPEN_READONLY     0x01
#define LumiSqlite_OPEN_READWRITE    0x02
#define LumiSqlite_OPEN_CREATE       0x04
#define LumiSqlite_OPEN_WAL          0x08

/* 메타데이터 조회 전용 두 번째 연결을 함께 연다. 기본은 연결 한 벌이며,
   쿼리 브라우저(DataChat)처럼 UI 와 백그라운드 조회가 동시에 도는 앱만 지정한다.
   지정하지 않으면 메타 조회가 primary 연결로 폴백한다.

   주의: 이름: 두 번째 연결이 하는 일이 "메타" 다. 실제로 질의를 처리하는 쪽은 primary 이므로
     예전 이름(meta)은 주객이 뒤바뀌어 읽혔다. */
#define LumiSqlite_OPEN_META         0x10
/* 구 이름 — 바깥 코드가 깨지지 않도록 남긴다. 새 코드는 LumiSqlite_OPEN_META 를 쓴다. */
#define LumiSqlite_OPEN_WORKER       LumiSqlite_OPEN_META

/* 열쇠가 LumiSqlite_Key 로 뒤따른다. 그 전에는 파일에 아무것도 쓰지 않으며 LumiSqlite_OPEN_WAL 은 무시한다
   (암호화 파일의 journal_mode 는 열면서 바꾸지 않는다). 새 파일은 LumiSqlite_Key 가 암호화된 채로 만든다. */
#define LumiSqlite_OPEN_KEY          0x20

/* ── Column types ── */
#define LumiSqlite_INTEGER    1
#define LumiSqlite_FLOAT      2
#define LumiSqlite_TEXT       3
#define LumiSqlite_BLOB       4
#define LumiSqlite_NULL       5

/* ── BLOB subtypes ── */
#define LumiSqlite_BLOB_BINARY   0
#define LumiSqlite_BLOB_PNG      1
#define LumiSqlite_BLOB_JPEG     2
#define LumiSqlite_BLOB_GIF      3
#define LumiSqlite_BLOB_BMP      4
#define LumiSqlite_BLOB_WEBP     5
#define LumiSqlite_BLOB_PDF      6
#define LumiSqlite_BLOB_ZIP      7
#define LumiSqlite_BLOB_SQLITE   8
#define LumiSqlite_BLOB_XML      9
#define LumiSqlite_BLOB_JSON    10
#define LumiSqlite_BLOB_TEXT    11

/* ── BLOB mode flags ── */
#define LumiSqlite_BLOB_META_ONLY    0x00
#define LumiSqlite_BLOB_TEXT_PREVIEW 0x01
#define LumiSqlite_BLOB_FULL_LOAD   0x02
#define LumiSqlite_BLOB_SKIP        0x04

/* ── Export flags ── */
#define LumiSqlite_EXPORT_HEADER  0x01
#define LumiSqlite_EXPORT_BOM     0x02

/* ── Opaque backup handle ── */
typedef void* HSQLiteBackup;

/* ── WAL checkpoint modes ── */
#define LumiSqlite_CHECKPOINT_PASSIVE  0
#define LumiSqlite_CHECKPOINT_FULL     1
#define LumiSqlite_CHECKPOINT_RESTART  2
#define LumiSqlite_CHECKPOINT_TRUNCATE 3

/* ── Opaque handles for functions/BLOB ── */
typedef void* HSQLiteContext;
typedef void* HSQLiteValue;
typedef void* HSQLiteBlob;

/* ── Update hook operations ── */
#define LumiSqlite_INSERT   18
#define LumiSqlite_DELETE    9
#define LumiSqlite_UPDATE   23

/* ── Callback types ── */
typedef int  (__stdcall* TSQLiteProgressCallback)(void* AUserData);
typedef int  (__stdcall* TSQLiteBusyCallback)(void* AUserData, int ARetryCount);
typedef int  (__stdcall* TSQLiteScriptCallback)(void* AUserData, int AStmtIndex, HSQLiteStmt AStmt, int AChanges);
typedef int  (__stdcall* TSQLiteScriptErrorCallback)(void* AUserData, int AStmtIndex, int AErrorCode, const wchar_t* AErrorMsg);
typedef int  (__stdcall* TSQLiteExportCallback)(void* AUserData, int ACurrentRow, int ATotalRows);
typedef int  (__stdcall* TSQLiteImportCallback)(void* AUserData, int ACurrentRow, int ATotalRows);

/* User-defined function callbacks */
typedef void (__stdcall* TSQLiteScalarFunc)(HSQLiteContext ACtx, int AArgCount,
                                            HSQLiteValue* AArgs, void* AUserData);
typedef void (__stdcall* TSQLiteAggStepFunc)(HSQLiteContext ACtx, int AArgCount,
                                             HSQLiteValue* AArgs, void* AUserData);
typedef void (__stdcall* TSQLiteAggFinalFunc)(HSQLiteContext ACtx, void* AUserData);

/* Hook callbacks */
typedef void (__stdcall* TSQLiteUpdateCallback)(void* AUserData, int AOperation,
                                                const wchar_t* ADatabase,
                                                const wchar_t* ATable, int64_t ARowId);
typedef int  (__stdcall* TSQLiteCommitCallback)(void* AUserData);
typedef void (__stdcall* TSQLiteRollbackCallback)(void* AUserData);

/* Collation callback */
typedef int  (__stdcall* TSQLiteCollationFunc)(void* AUserData,
                                               int ALenA, const void* AA,
                                               int ALenB, const void* AB);

/* Virtual table bridge callbacks — Delphi 측 데이터셋(TSCMemoryDataSet 등)을
 * sqlite3 가상 테이블로 노출할 때 행 데이터를 공급받기 위한 콜백.
 * ARow 는 0-based 표시행. */
typedef long long (__stdcall* TSCVTabRowCountFn)(void* ACtx);
/* ACol 셀 값을 채운다. 반환값 = 값의 타입: 0=NULL, 1=Int64(*AInt 사용),
 * 2=Double(*ADbl 사용), 3=Text(*AText 사용 — 반환된 포인터는 다음 콜백
 * 호출 전까지만 유효, 호출자가 즉시 복사해야 함). */
typedef int  (__stdcall* TSCVTabGetCellFn)(void* ACtx, long long ARow, int ACol,
                                           long long* AInt, double* ADbl,
                                           const wchar_t** AText);

/* ══════════════════════════════════════════════════════════════════
   API — Lifecycle
   ══════════════════════════════════════════════════════════════════ */

LUMI_API int  __stdcall LumiSqlite_Open(const wchar_t* AFilePath, int AFlags, HSQLiteDB* AOutDB);
LUMI_API int  __stdcall LumiSqlite_Close(HSQLiteDB ADB);
LUMI_API const wchar_t* __stdcall LumiSqlite_GetErrorMessage(HSQLiteDB ADB);
LUMI_API int  __stdcall LumiSqlite_GetErrorCode(HSQLiteDB ADB);
LUMI_API int  __stdcall LumiSqlite_Version(void);
LUMI_API const wchar_t* __stdcall LumiSqlite_VersionString(void);
/* SQLite engine version (e.g. "3.53.1") — distinct from the wrapper DLL
   version above. Used by the host's dialect version policy. */
LUMI_API const wchar_t* __stdcall LumiSqlite_SQLiteVersionString(void);

/* ══════════════════════════════════════════════════════════════════
   API — Query Execution
   ══════════════════════════════════════════════════════════════════ */

/* Simple execute (DML/DDL, no result set) */
LUMI_API int  __stdcall LumiSqlite_Execute(HSQLiteDB ADB, const wchar_t* ASQL);
LUMI_API int  __stdcall LumiSqlite_Changes(HSQLiteDB ADB);
/* Rows changed by all INSERT/UPDATE/DELETE since open, triggers included.
   Compare before/after a statement to tell whether it changed anything. */
LUMI_API int64_t __stdcall LumiSqlite_TotalChanges(HSQLiteDB ADB);
LUMI_API int64_t __stdcall LumiSqlite_LastInsertRowId(HSQLiteDB ADB);

/* Prepared statement */
LUMI_API int  __stdcall LumiSqlite_Prepare(HSQLiteDB ADB, const wchar_t* ASQL,
                                     HSQLiteStmt* AOutStmt, const wchar_t** AOutTail);
/* Prepared statement on primary connection (same as Execute) */
LUMI_API int  __stdcall LumiSqlite_PreparePrimary(HSQLiteDB ADB, const wchar_t* ASQL,
                                     HSQLiteStmt* AOutStmt, const wchar_t** AOutTail);
LUMI_API int  __stdcall LumiSqlite_Step(HSQLiteStmt AStmt);
LUMI_API int  __stdcall LumiSqlite_Finalize(HSQLiteStmt AStmt);
LUMI_API int  __stdcall LumiSqlite_Reset(HSQLiteStmt AStmt);

/* Column info (after Step) */
LUMI_API int  __stdcall LumiSqlite_ColumnCount(HSQLiteStmt AStmt);
LUMI_API const wchar_t* __stdcall LumiSqlite_ColumnName(HSQLiteStmt AStmt, int ACol);
LUMI_API int  __stdcall LumiSqlite_ColumnType(HSQLiteStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiSqlite_ColumnDeclType(HSQLiteStmt AStmt, int ACol);

/* Column values */
LUMI_API int64_t        __stdcall LumiSqlite_ColumnInt64(HSQLiteStmt AStmt, int ACol);
LUMI_API double         __stdcall LumiSqlite_ColumnDouble(HSQLiteStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiSqlite_ColumnText(HSQLiteStmt AStmt, int ACol);
LUMI_API const void*    __stdcall LumiSqlite_ColumnBlob(HSQLiteStmt AStmt, int ACol);
LUMI_API int            __stdcall LumiSqlite_ColumnBytes(HSQLiteStmt AStmt, int ACol);

/* Column origin (SQLITE_ENABLE_COLUMN_METADATA) */
LUMI_API const wchar_t* __stdcall LumiSqlite_ColumnOriginName(HSQLiteStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiSqlite_ColumnTableName(HSQLiteStmt AStmt, int ACol);
LUMI_API const wchar_t* __stdcall LumiSqlite_ColumnDatabaseName(HSQLiteStmt AStmt, int ACol);

/* ══════════════════════════════════════════════════════════════════
   API — Parameter Binding
   ══════════════════════════════════════════════════════════════════ */

LUMI_API int  __stdcall LumiSqlite_BindParamCount(HSQLiteStmt AStmt);
LUMI_API const wchar_t* __stdcall LumiSqlite_BindParamName(HSQLiteStmt AStmt, int AIndex);
LUMI_API int  __stdcall LumiSqlite_BindInt64(HSQLiteStmt AStmt, int AIndex, int64_t AValue);
LUMI_API int  __stdcall LumiSqlite_BindDouble(HSQLiteStmt AStmt, int AIndex, double AValue);
LUMI_API int  __stdcall LumiSqlite_BindText(HSQLiteStmt AStmt, int AIndex, const wchar_t* AValue);
LUMI_API int  __stdcall LumiSqlite_BindBlob(HSQLiteStmt AStmt, int AIndex, const void* AData, int ASize);
LUMI_API int  __stdcall LumiSqlite_BindNull(HSQLiteStmt AStmt, int AIndex);
LUMI_API int  __stdcall LumiSqlite_ClearBindings(HSQLiteStmt AStmt);

/* ══════════════════════════════════════════════════════════════════
   API — Transaction
   ══════════════════════════════════════════════════════════════════ */

LUMI_API int  __stdcall LumiSqlite_Begin(HSQLiteDB ADB);
LUMI_API int  __stdcall LumiSqlite_Commit(HSQLiteDB ADB);
LUMI_API int  __stdcall LumiSqlite_Rollback(HSQLiteDB ADB);
LUMI_API int  __stdcall LumiSqlite_IsAutoCommit(HSQLiteDB ADB);

/* ══════════════════════════════════════════════════════════════════
   API — PRAGMA
   ══════════════════════════════════════════════════════════════════ */

LUMI_API int  __stdcall LumiSqlite_GetPragma(HSQLiteDB ADB, const wchar_t* AName,
                                       wchar_t* ABuf, int ABufLen);
LUMI_API int  __stdcall LumiSqlite_SetPragma(HSQLiteDB ADB, const wchar_t* AName,
                                       const wchar_t* AValue);
LUMI_API int  __stdcall LumiSqlite_SetBusyTimeout(HSQLiteDB ADB, int AMs);
LUMI_API int  __stdcall LumiSqlite_SetForeignKeys(HSQLiteDB ADB, int AEnabled);
LUMI_API int  __stdcall LumiSqlite_GetJournalMode(HSQLiteDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int  __stdcall LumiSqlite_SetJournalMode(HSQLiteDB ADB, const wchar_t* AMode);

/* ══════════════════════════════════════════════════════════════════
   API — Metadata (schema queries, JSON output)
   ══════════════════════════════════════════════════════════════════ */

LUMI_API int  __stdcall LumiSqlite_GetTables(HSQLiteDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int  __stdcall LumiSqlite_GetColumns(HSQLiteDB ADB, const wchar_t* ATable,
                                        wchar_t* ABuf, int ABufLen);
LUMI_API int  __stdcall LumiSqlite_GetIndexes(HSQLiteDB ADB, const wchar_t* ATable,
                                        wchar_t* ABuf, int ABufLen);
LUMI_API int  __stdcall LumiSqlite_GetForeignKeys(HSQLiteDB ADB, const wchar_t* ATable,
                                            wchar_t* ABuf, int ABufLen);
LUMI_API int  __stdcall LumiSqlite_GetTriggers(HSQLiteDB ADB, const wchar_t* ATable,
                                         wchar_t* ABuf, int ABufLen);
LUMI_API int  __stdcall LumiSqlite_GetDBInfo(HSQLiteDB ADB, wchar_t* ABuf, int ABufLen);
LUMI_API int  __stdcall LumiSqlite_GetTableSQL(HSQLiteDB ADB, const wchar_t* ATable,
                                         wchar_t* ABuf, int ABufLen);
LUMI_API int  __stdcall LumiSqlite_GetTableInfo(HSQLiteDB ADB, const wchar_t* ATable,
                                          wchar_t* ABuf, int ABufLen);

/* ══════════════════════════════════════════════════════════════════
   API — Extension & Maintenance
   ══════════════════════════════════════════════════════════════════ */

LUMI_API int  __stdcall LumiSqlite_LoadExtension(HSQLiteDB ADB, const wchar_t* APath,
                                           const wchar_t* AEntryPoint);
LUMI_API int  __stdcall LumiSqlite_AttachDatabase(HSQLiteDB ADB, const wchar_t* AFilePath,
                                            const wchar_t* AAlias);
LUMI_API int  __stdcall LumiSqlite_DetachDatabase(HSQLiteDB ADB, const wchar_t* AAlias);
LUMI_API int  __stdcall LumiSqlite_Vacuum(HSQLiteDB ADB);
LUMI_API int  __stdcall LumiSqlite_Analyze(HSQLiteDB ADB);
LUMI_API int  __stdcall LumiSqlite_IntegrityCheck(HSQLiteDB ADB, wchar_t* ABuf, int ABufLen);

/* ══════════════════════════════════════════════════════════════════
   API — Callback
   ══════════════════════════════════════════════════════════════════ */

LUMI_API void __stdcall LumiSqlite_SetProgressCallback(HSQLiteDB ADB, int ANOps,
                                                 TSQLiteProgressCallback ACb,
                                                 void* AUserData);
LUMI_API void __stdcall LumiSqlite_SetBusyCallback(HSQLiteDB ADB, TSQLiteBusyCallback ACb,
                                             void* AUserData);
LUMI_API void __stdcall LumiSqlite_Interrupt(HSQLiteDB ADB);

/* ══════════════════════════════════════════════════════════════════
   API — Script Execution (multi-statement)
   ══════════════════════════════════════════════════════════════════ */

LUMI_API int  __stdcall LumiSqlite_ExecuteScript(HSQLiteDB ADB, const wchar_t* ASQL,
                                           TSQLiteScriptCallback AOnResult,
                                           TSQLiteScriptErrorCallback AOnError,
                                           void* AUserData);

/* ══════════════════════════════════════════════════════════════════
   API — Encryption (SQLite3 Multiple Ciphers)
   ══════════════════════════════════════════════════════════════════ */

/* Set encryption key for database. Must be called right after LumiSqlite_Open.
 * AKey: passphrase (UTF-16). Empty/NULL to remove encryption.
 * Returns LumiSqlite_OK on success. */
LUMI_API int  __stdcall LumiSqlite_Key(HSQLiteDB ADB, const wchar_t* AKey);

/* Change encryption key (re-encrypt entire database).
 * ANewKey: new passphrase. NULL/empty to decrypt (remove encryption).
 * Not within a transaction. Other connections keep the old key: each statement of theirs fails with NOTADB.
 * Returns LumiSqlite_OK on success. */
LUMI_API int  __stdcall LumiSqlite_ReKey(HSQLiteDB ADB, const wchar_t* ANewKey);

/* Check if a database file is encrypted (without opening).
 * Returns 1 if encrypted, 0 if not, negative on error. */
LUMI_API int  __stdcall LumiSqlite_IsEncrypted(const wchar_t* AFilePath);

/* Configure cipher for the database.
 *   ACipher: cipher name (e.g. "chacha20", "aes256cbc", "aes128cbc",
 *            "sqlcipher", "rc4", "ascon128", "aegis256")
 *   AParamName: parameter name (e.g. "legacy", "kdf_iter")
 *   AValue: parameter value
 * Returns previous value or -1 on error. */
LUMI_API int  __stdcall LumiSqlite_ConfigCipher(HSQLiteDB ADB,
                                          const wchar_t* ACipher,
                                          const wchar_t* AParamName,
                                          int AValue);

/* Get number of available cipher schemes */
LUMI_API int  __stdcall LumiSqlite_CipherCount(void);

/* Get cipher name by index (0-based) */
LUMI_API void __stdcall LumiSqlite_CipherName(int AIndex, wchar_t* ABuf, int ABufLen);

/* ══════════════════════════════════════════════════════════════════
   API — Online Backup
   ══════════════════════════════════════════════════════════════════ */

/* Initialize backup from source DB to a file.
 * ADestPath: destination file path. Written under a temporary name beside it, and put in place of it by
 *   LumiSqlite_BackupFinish. Encrypted with the key of the source.
 * Returns opaque backup handle, or NULL on error. */
LUMI_API HSQLiteBackup __stdcall LumiSqlite_BackupInit(HSQLiteDB ADB, const wchar_t* ADestPath);

/* Copy up to ANPages pages. -1 = copy all remaining.
 * Returns LumiSqlite_OK (more pages), LumiSqlite_DONE (complete), or error. */
LUMI_API int __stdcall LumiSqlite_BackupStep(HSQLiteBackup ABackup, int ANPages);

/* Finish and release backup resources. Returns final status: an error, and no file, when not every page was copied. */
LUMI_API int __stdcall LumiSqlite_BackupFinish(HSQLiteBackup ABackup);

/* Number of pages remaining to be backed up. */
LUMI_API int __stdcall LumiSqlite_BackupRemaining(HSQLiteBackup ABackup);

/* Total number of pages in source database. */
LUMI_API int __stdcall LumiSqlite_BackupPageCount(HSQLiteBackup ABackup);

/* Convenience: one-shot backup to file. Blocks until complete.
 * Returns LumiSqlite_OK on success. */
LUMI_API int __stdcall LumiSqlite_BackupToFile(HSQLiteDB ADB, const wchar_t* ADestPath);

/* Convenience: restore from file. Blocks until complete.
 * An encrypted database takes a backup with its own password only; the database is as it was when it fails.
 * Returns LumiSqlite_OK on success. */
LUMI_API int __stdcall LumiSqlite_RestoreFromFile(HSQLiteDB ADB, const wchar_t* ASrcPath);

/* ══════════════════════════════════════════════════════════════════
   API — WAL Checkpoint
   ══════════════════════════════════════════════════════════════════ */

/* Run WAL checkpoint. AMode: LumiSqlite_CHECKPOINT_* constant.
 * AOutLog: total WAL frames, AOutCkpt: checkpointed frames (can be NULL). */
LUMI_API int __stdcall LumiSqlite_WalCheckpoint(HSQLiteDB ADB, int AMode,
                                          int* AOutLog, int* AOutCkpt);

/* ══════════════════════════════════════════════════════════════════
   API — Table Column Metadata
   ══════════════════════════════════════════════════════════════════ */

/* Get column metadata as JSON: {"type":"TEXT","collation":"BINARY",
 * "notnull":0,"pk":1,"autoinc":0}
 * Returns LumiSqlite_OK on success. */
LUMI_API int __stdcall LumiSqlite_TableColumnMetadata(HSQLiteDB ADB,
                                                const wchar_t* ATable,
                                                const wchar_t* AColumn,
                                                wchar_t* ABuf, int ABufLen);

/* ══════════════════════════════════════════════════════════════════
   API — BLOB I/O
   ══════════════════════════════════════════════════════════════════ */

LUMI_API int  __stdcall LumiSqlite_BlobOpen(HSQLiteDB ADB, const wchar_t* ATable,
                                      const wchar_t* AColumn, int64_t ARowId,
                                      int AWritable, HSQLiteBlob* AOutBlob);
LUMI_API int  __stdcall LumiSqlite_BlobRead(HSQLiteBlob ABlob, void* ABuf, int ASize, int AOffset);
LUMI_API int  __stdcall LumiSqlite_BlobWrite(HSQLiteBlob ABlob, const void* AData, int ASize, int AOffset);
LUMI_API int  __stdcall LumiSqlite_BlobClose(HSQLiteBlob ABlob);
LUMI_API int  __stdcall LumiSqlite_BlobBytes(HSQLiteBlob ABlob);
LUMI_API int  __stdcall LumiSqlite_BlobReopen(HSQLiteBlob ABlob, int64_t ARowId);

/* ══════════════════════════════════════════════════════════════════
   API — User-Defined Functions
   ══════════════════════════════════════════════════════════════════ */

/* Register a scalar function. ANArgs=-1 for variadic. */
LUMI_API int  __stdcall LumiSqlite_CreateScalarFunction(HSQLiteDB ADB, const wchar_t* AName,
                                                  int ANArgs, TSQLiteScalarFunc AFunc,
                                                  void* AUserData);

/* Register an aggregate function. */
LUMI_API int  __stdcall LumiSqlite_CreateAggregateFunction(HSQLiteDB ADB, const wchar_t* AName,
                                                     int ANArgs,
                                                     TSQLiteAggStepFunc AStep,
                                                     TSQLiteAggFinalFunc AFinal,
                                                     void* AUserData);

/* Delete a user-defined function by name. */
LUMI_API int  __stdcall LumiSqlite_DeleteFunction(HSQLiteDB ADB, const wchar_t* AName, int ANArgs);

/* ── Value getters (for use inside function callbacks) ── */

LUMI_API int            __stdcall LumiSqlite_ValueType(HSQLiteValue AVal);
LUMI_API int64_t        __stdcall LumiSqlite_ValueInt64(HSQLiteValue AVal);
LUMI_API double         __stdcall LumiSqlite_ValueDouble(HSQLiteValue AVal);
LUMI_API const wchar_t* __stdcall LumiSqlite_ValueText(HSQLiteValue AVal);
LUMI_API const void*    __stdcall LumiSqlite_ValueBlob(HSQLiteValue AVal);
LUMI_API int            __stdcall LumiSqlite_ValueBytes(HSQLiteValue AVal);

/* ── Result setters (for use inside function callbacks) ── */

LUMI_API void __stdcall LumiSqlite_ResultNull(HSQLiteContext ACtx);
LUMI_API void __stdcall LumiSqlite_ResultInt64(HSQLiteContext ACtx, int64_t AValue);
LUMI_API void __stdcall LumiSqlite_ResultDouble(HSQLiteContext ACtx, double AValue);
LUMI_API void __stdcall LumiSqlite_ResultText(HSQLiteContext ACtx, const wchar_t* AValue);
LUMI_API void __stdcall LumiSqlite_ResultBlob(HSQLiteContext ACtx, const void* AData, int ASize);
LUMI_API void __stdcall LumiSqlite_ResultError(HSQLiteContext ACtx, const wchar_t* AMsg);

/* ── Aggregate context ── */
LUMI_API void* __stdcall LumiSqlite_AggregateContext(HSQLiteContext ACtx, int ASize);

/* ══════════════════════════════════════════════════════════════════
   API — User-Defined Collation
   ══════════════════════════════════════════════════════════════════ */

LUMI_API int  __stdcall LumiSqlite_CreateCollation(HSQLiteDB ADB, const wchar_t* AName,
                                             TSQLiteCollationFunc AFunc, void* AUserData);

/* ══════════════════════════════════════════════════════════════════
   API — Hooks (Update, Commit, Rollback)
   ══════════════════════════════════════════════════════════════════ */

LUMI_API void __stdcall LumiSqlite_SetUpdateHook(HSQLiteDB ADB, TSQLiteUpdateCallback ACb,
                                           void* AUserData);
LUMI_API void __stdcall LumiSqlite_SetCommitHook(HSQLiteDB ADB, TSQLiteCommitCallback ACb,
                                           void* AUserData);
LUMI_API void __stdcall LumiSqlite_SetRollbackHook(HSQLiteDB ADB, TSQLiteRollbackCallback ACb,
                                             void* AUserData);

/* ══════════════════════════════════════════════════════════════════
   API — Serialize / Deserialize
   ══════════════════════════════════════════════════════════════════ */

/* Serialize database to memory. Caller must free with LumiSqlite_Free.
 * AOutSize receives the byte count. Returns pointer or NULL. */
LUMI_API void* __stdcall LumiSqlite_Serialize(HSQLiteDB ADB, int64_t* AOutSize);

/* Deserialize (replace database content from memory buffer).
 * ASize: byte count. Returns LumiSqlite_OK on success. */
LUMI_API int   __stdcall LumiSqlite_Deserialize(HSQLiteDB ADB, const void* AData, int64_t ASize);

/* Free memory returned by LumiSqlite_Serialize. */
LUMI_API void  __stdcall LumiSqlite_Free(void* APtr);

/* ══════════════════════════════════════════════════════════════════
   API — Comment / Metadata (_sc_metadata table)
   ══════════════════════════════════════════════════════════════════ */

/* Ensure _sc_metadata table exists. Creates if not present.
 * Returns LumiSqlite_OK on success, LumiSqlite_ERROR if DB is read-only. */
LUMI_API int __stdcall LumiSqlite_CommentEnsure(HSQLiteDB ADB);

/* Check if _sc_metadata table exists. Returns 1=yes, 0=no. */
LUMI_API int __stdcall LumiSqlite_CommentExists(HSQLiteDB ADB);

/* Set a comment. AType: "database","table","column","index".
 * AName: object name (table/index name). ASubName: column name (or "").
 * AComment: comment text (NULL or "" to delete). */
LUMI_API int __stdcall LumiSqlite_CommentSet(HSQLiteDB ADB,
                                       const wchar_t* AType,
                                       const wchar_t* AName,
                                       const wchar_t* ASubName,
                                       const wchar_t* AComment);

/* Get a comment. Returns length written to ABuf (0 if not found). */
LUMI_API int __stdcall LumiSqlite_CommentGet(HSQLiteDB ADB,
                                       const wchar_t* AType,
                                       const wchar_t* AName,
                                       const wchar_t* ASubName,
                                       wchar_t* ABuf, int ABufLen);

/* Get all comments for an object as JSON array.
 * e.g., for AType="table", AName="users": [{"sub":"","key":"comment","value":"..."},...]
 * Returns length written to ABuf. */
LUMI_API int __stdcall LumiSqlite_CommentList(HSQLiteDB ADB,
                                        const wchar_t* AType,
                                        const wchar_t* AName,
                                        wchar_t* ABuf, int ABufLen);

/* ── Recover ── */

/* Recover a damaged database to a new file. The damaged file is only read; ADestPath is made, or replaced, only on
 * success, and is encrypted with APassword when that is given.
 * ASrcPath: path to damaged DB
 * ADestPath: path to output recovered DB
 * APassword: encryption password (NULL if not encrypted)
 * ABuf/ABufLen: receives recovery log message
 * Returns LumiSqlite_OK on success. */
LUMI_API int __stdcall LumiSqlite_Recover(const wchar_t* ASrcPath,
                                    const wchar_t* ADestPath,
                                    const wchar_t* APassword,
                                    wchar_t* ABuf, int ABufLen);

/* ══════════════════════════════════════════════════════════════════
   API — Virtual Table Bridge (콜백 기반 데이터셋 노출)
   ══════════════════════════════════════════════════════════════════ */

/* Delphi 측 데이터셋을 sqlite3 가상 테이블(temp 스키마, 연결 로컬)로 등록한다.
 * ATableName: 가상 테이블 이름(연결 내 고유해야 함).
 * AColumnDecls: CREATE TABLE 컬럼부 그대로("name TYPE, name TYPE, ...").
 * ACtx: ARowCount/AGetCell 콜백에 그대로 전달되는 사용자 데이터.
 * 등록된 테이블은 읽기 전용이며(xUpdate 미구현), primary/meta 두 연결
 * 모두에서 조회 가능하도록 양쪽에 생성된다.
 * Register/Unregister 모두 호출 스레드에서 primary/meta 양쪽에 DDL(CREATE/DROP)을
 * 동기 실행한다.
 * Returns LumiSqlite_OK on success. */
LUMI_API int __stdcall LumiSqlite_RegisterVTab(HSQLiteDB ADB, const wchar_t* ATableName,
                                         const wchar_t* AColumnDecls, void* ACtx,
                                         TSCVTabRowCountFn ARowCount,
                                         TSCVTabGetCellFn AGetCell);

/* LumiSqlite_RegisterVTab 으로 등록한 가상 테이블을 해제한다(DROP + 상태 해제).
 * 계약: 활성 질의가 해당 가상 테이블을 스캔 중이면 DROP 이 SQLITE_LOCKED 계열로
 * 정당하게 실패할 수 있다. 이 경우 내부 상태는 해제되지 않고 등록 상태로 남으므로,
 * 호출자는 실패 시 해당 연결이 유휴 상태가 된 뒤 재시도해야 한다.
 * Returns LumiSqlite_OK on success. */
LUMI_API int __stdcall LumiSqlite_UnregisterVTab(HSQLiteDB ADB, const wchar_t* ATableName);

#ifdef __cplusplus
}
#endif

#endif /* LUMI_SQLITE3_H */
