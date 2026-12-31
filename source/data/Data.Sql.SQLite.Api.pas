/// <summary>
///   lumisqlite.dll DLL import declarations (low-level stdcall)
/// </summary>
unit Data.Sql.SQLite.Api;

{ delayed is a Windows-only directive, so W1002(SYMBOL_PLATFORM) appears on every declaration.
  This unit is itself a Windows-only DLL binding, so the warning is meaningless —
  turned off only for the unit's scope (not suppressed globally). Handled the same as Data.Sql.Odbc.Api etc. of the same db group. }
{$WARN SYMBOL_PLATFORM OFF}

interface

{$REGION 'uses'}
{$IFDEF MSWINDOWS}
uses
  Winapi.Windows;
{$ENDIF}
{$ENDREGION}

const
  SQLiteDll = {$IFDEF MSWINDOWS}'lumisqlite.dll'{$ELSE}'liblumisqlite.so'{$ENDIF};

  { Result codes }
  LumiSqlite_OK         = 0;
  LumiSqlite_ERROR      = 1;
  LumiSqlite_BUSY       = 5;
  LumiSqlite_LOCKED     = 6;
  LumiSqlite_NOMEM      = 7;
  LumiSqlite_READONLY   = 8;
  LumiSqlite_INTERRUPTED = 9;
  LumiSqlite_IOERR      = 10;
  LumiSqlite_CORRUPT    = 11;
  LumiSqlite_NOTFOUND   = 12;
  LumiSqlite_CANTOPEN   = 14;
  LumiSqlite_CONSTRAINT = 19;
  LumiSqlite_MISUSE     = 21;
  LumiSqlite_NOTADB     = 26;
  LumiSqlite_RANGE      = 25;
  LumiSqlite_ROW        = 100;
  LumiSqlite_DONE       = 101;

  { Open flags }
  LumiSqlite_OPEN_READONLY  = $01;
  LumiSqlite_OPEN_READWRITE = $02;
  LumiSqlite_OPEN_CREATE    = $04;
  LumiSqlite_OPEN_WAL       = $08;

  /// <summary>
  ///   Also opens a worker (background metadata) connection. By default it is one set of connections,
  ///   and only apps where UI and background queries run at once, such as a query browser (DataChat), specify it.
  ///   If not specified, metadata queries fall back to the primary connection, so there is no functional
  ///   difference.
  /// </summary>
  LumiSqlite_OPEN_META      = $10;
  /// <summary>
  ///   The key follows with <see cref="LumiSqlite_Key"/>. Until then nothing is written to the file, and
  ///   <c>LumiSqlite_OPEN_WAL</c> is ignored. A new file is created already encrypted when the key is set.
  /// </summary>
  LumiSqlite_OPEN_KEY       = $20;
  { Old name — new code uses LumiSqlite_OPEN_META. }
  LumiSqlite_OPEN_WORKER    = LumiSqlite_OPEN_META deprecated 'LumiSqlite_OPEN_META 를 사용하십시오';

  { Column types }
  LumiSqlite_INTEGER = 1;
  LumiSqlite_FLOAT   = 2;
  LumiSqlite_TEXT    = 3;
  LumiSqlite_BLOB    = 4;
  LumiSqlite_NULL    = 5;

  { WAL checkpoint modes }
  LumiSqlite_CHECKPOINT_PASSIVE  = 0;
  LumiSqlite_CHECKPOINT_FULL     = 1;
  LumiSqlite_CHECKPOINT_RESTART  = 2;
  LumiSqlite_CHECKPOINT_TRUNCATE = 3;

  { Update hook operations — the same values as the SQLite update-hook/authorizer operation codes }
  LumiSqlite_INSERT = 18;
  LumiSqlite_DELETE = 9;
  LumiSqlite_UPDATE = 23;

type
  HSQLiteDB      = type Pointer;
  HSQLiteStmt    = type Pointer;
  HSQLiteBackup  = type Pointer;
  HSQLiteBlob    = type Pointer;
  HSQLiteContext = type Pointer;
  HSQLiteValue   = type Pointer;
  PHSQLiteDB     = ^HSQLiteDB;
  PHSQLiteStmt   = ^HSQLiteStmt;
  PHSQLiteValue  = ^HSQLiteValue;

  { Callback types }
  TSQLiteProgressCallback = function(AUserData: Pointer): Integer; stdcall;
  TSQLiteBusyCallback = function(AUserData: Pointer; ARetryCount: Integer): Integer; stdcall;
  TSQLiteScriptCallback = function(AUserData: Pointer; AStmtIndex: Integer; AStmt: HSQLiteStmt; AChanges: Integer): Integer; stdcall;
  TSQLiteScriptErrorCallback = function(AUserData: Pointer; AStmtIndex: Integer; AErrorCode: Integer; AErrorMsg: PWideChar): Integer; stdcall;

  { User-defined function callbacks }
  TSQLiteScalarFunc = procedure(ACtx: HSQLiteContext; AArgCount: Integer; AArgs: PHSQLiteValue; AUserData: Pointer); stdcall;
  TSQLiteAggStepFunc = procedure(ACtx: HSQLiteContext; AArgCount: Integer; AArgs: PHSQLiteValue; AUserData: Pointer); stdcall;
  TSQLiteAggFinalFunc = procedure(ACtx: HSQLiteContext; AUserData: Pointer); stdcall;

  { Hook callbacks }
  TSQLiteUpdateCallback = procedure(AUserData: Pointer; AOperation: Integer; ADatabase, ATable: PWideChar; ARowId: Int64); stdcall;
  TSQLiteCommitCallback = function(AUserData: Pointer): Integer; stdcall;
  TSQLiteRollbackCallback = procedure(AUserData: Pointer); stdcall;

  { Collation callback }
  TSQLiteCollationFunc = function(AUserData: Pointer; ALenA: Integer; AA: Pointer; ALenB: Integer; AB: Pointer): Integer; stdcall;

  { Virtual Table Bridge callbacks (Phase 4 VirtualQuery — for TSCVirtualQuery only) }

  /// <summary>
  ///   vtab row count callback — returns the number of rows currently displayed by the Delphi-side dataset
  ///   (<c>TCustomMemoryDataSet.VisibleRowCount</c>).
  /// </summary>
  TVTabRowCountFn = function(ACtx: Pointer): Int64; stdcall;

  /// <summary>
  ///   vtab cell query callback — fills the value of cell (<paramref name="ARow"/>, <paramref name="ACol"/>) into
  ///   the typed out parameters and returns a type code. Return value: 0=NULL,
  ///   1=Int64(<paramref name="AInt"/>), 2=Double(<paramref name="ADbl"/>), 3=Text(<paramref name="AText"/> — a
  ///   pointer valid only until the next callback call; native copies it internally right away with
  ///   <c>SQLITE_TRANSIENT</c>).
  /// </summary>
  TVTabGetCellFn = function(ACtx: Pointer; ARow: Int64; ACol: Integer; AInt: PInt64; ADbl: PDouble; AText: PPWideChar): Integer; stdcall;

{ ── Lifecycle ── }

/// <summary>Opens an SQLite database with the given flags and returns the connection handle in
/// <paramref name="AOutDB"/>.</summary>
/// <remarks>
///   Warning: success opening with <c>LumiSqlite_OPEN_WAL</c> does not guarantee the switch to WAL mode. It is
///   ignored on a connection with a key
///   (<c>LumiSqlite_OPEN_KEY</c>, <c>key=</c> in the path).
/// </remarks>
function LumiSqlite_Open(AFilePath: PWideChar; AFlags: Integer; out AOutDB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Closes the primary and metadata connections and releases the DB handle.</summary>
/// <remarks>Cleans up the statements and BLOB handles made with this connection before closing.</remarks>
function LumiSqlite_Close(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the error message stored in the DB handle into the calling thread's UTF-16 buffer and returns
/// it.</summary>
/// <remarks>The returned pointer may be invalidated by the next error message query on the same thread.</remarks>
function LumiSqlite_GetErrorMessage(ADB: HSQLiteDB): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>Returns the error code stored in the DB handle.</summary>
/// <remarks>Warning: not every call updates the stored code, so check each function's return value
/// first.</remarks>
function LumiSqlite_GetErrorCode(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the wrapper DLL version as an integer (for example, 1.0.0 is 1000000).</summary>
function LumiSqlite_Version: Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the wrapper DLL version as a UTF-16 string.</summary>
function LumiSqlite_VersionString: PWideChar; stdcall; external SQLiteDll delayed;
{ SQLite engine version ("3.53.1" etc.) — separate from the wrapper DLL version (LumiSqlite_VersionString). }
/// <summary>Returns the version of the SQLite engine built into the DLL as a UTF-16 string.</summary>
function LumiSqlite_SQLiteVersionString: PWideChar; stdcall; external SQLiteDll delayed;

{ ── Query Execution ── }

/// <summary>Executes the statements in an SQL string in order on the primary connection and discards result
/// rows.</summary>
function LumiSqlite_Execute(ADB: HSQLiteDB; ASQL: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the number of rows directly changed by the last completed INSERT, UPDATE or DELETE statement
/// on the primary connection.</summary>
function LumiSqlite_Changes(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the cumulative number of rows changed by INSERT, UPDATE and DELETE statements since the
/// primary connection was opened (including rows changed by triggers).</summary>
/// <remarks>
///   Warning: <c>LumiSqlite_Changes</c> still returns the previous statement's count after a statement that
///   changes no rows (SELECT, DDL). Determine whether one statement changed rows by comparing this value before
///   and after execution.
/// </remarks>
function LumiSqlite_TotalChanges(ADB: HSQLiteDB): Int64; stdcall; external SQLiteDll delayed;
/// <summary>Returns the row ID of the last successful rowid insert on the primary connection.</summary>
function LumiSqlite_LastInsertRowId(ADB: HSQLiteDB): Int64; stdcall; external SQLiteDll delayed;

{ ── Prepared Statement ── }

/// <summary>Prepares the first statement of the SQL on the metadata connection, or the primary connection if
/// there is none.</summary>
/// <param name="AOutStmt">Prepared statement handle. For SQL that is only blanks or comments it is nil even on
/// success.</param>
/// <param name="AOutTail">Pointer to receive the position in the input string after the prepared statement. Pass
/// nil if not needed.</param>
function LumiSqlite_Prepare(ADB: HSQLiteDB; ASQL: PWideChar; out AOutStmt: HSQLiteStmt; AOutTail: PPWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>
///   Prepares on the primary connection. Uses the same connection as Execute.
/// </summary>
function LumiSqlite_PreparePrimary(ADB: HSQLiteDB; ASQL: PWideChar; out AOutStmt: HSQLiteStmt; AOutTail: PPWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Executes a prepared statement and advances to the next result row.</summary>
/// <returns><c>LumiSqlite_ROW</c> if there is a row, <c>LumiSqlite_DONE</c> when execution ends, an SQLite error
/// code on failure.</returns>
function LumiSqlite_Step(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Finalizes a prepared statement and releases the statement handle.</summary>
function LumiSqlite_Finalize(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Resets a prepared statement so that it can be executed again from the start.</summary>
/// <remarks>Warning: existing parameter bindings are kept. To set them all to NULL, call
/// <see cref="LumiSqlite_ClearBindings"/>.</remarks>
function LumiSqlite_Reset(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;

{ ── Column Info ── }

/// <summary>Returns the number of result columns a prepared statement returns.</summary>
function LumiSqlite_ColumnCount(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the result column name by 0-based index (the alias if the SQL has one).</summary>
function LumiSqlite_ColumnName(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>Returns the SQLite storage class code of the value of the given column in the current row.</summary>
function LumiSqlite_ColumnType(AStmt: HSQLiteStmt; ACol: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the declared type of the source column a result column refers to. An empty string if there is
/// no declared type.</summary>
function LumiSqlite_ColumnDeclType(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>Reads the value of the given column in the current row as a 64-bit integer. 0 if SQL NULL.</summary>
function LumiSqlite_ColumnInt64(AStmt: HSQLiteStmt; ACol: Integer): Int64; stdcall; external SQLiteDll delayed;
/// <summary>Reads the value of the given column in the current row as a double-precision real. 0 if SQL
/// NULL.</summary>
function LumiSqlite_ColumnDouble(AStmt: HSQLiteStmt; ACol: Integer): Double; stdcall; external SQLiteDll delayed;
/// <summary>Reads the value of the given column in the current row as a UTF-16 string. An empty string if SQL
/// NULL.</summary>
/// <remarks>It is an SQLite internal pointer, so copy what you need before moving to the next row, resetting or
/// releasing the statement, or converting the value.</remarks>
function LumiSqlite_ColumnText(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>Reads the value of the given column in the current row as a BLOB and returns a pointer to the SQLite
/// internal buffer.</summary>
/// <remarks>Copy what you need before moving to the next row, resetting or releasing the statement, or converting
/// the value.</remarks>
function LumiSqlite_ColumnBlob(AStmt: HSQLiteStmt; ACol: Integer): Pointer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the number of bytes when the value of the given column in the current row is read as BLOB or
/// UTF-8 text.</summary>
/// <remarks>Warning: using it to get the size of the UTF-16 string returned by
/// <see cref="LumiSqlite_ColumnText"/> gives a wrong length, and the conversion may also invalidate the text
/// pointer.</remarks>
function LumiSqlite_ColumnBytes(AStmt: HSQLiteStmt; ACol: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the name of the source column a result column refers to. An empty string if the source column
/// cannot be known.</summary>
function LumiSqlite_ColumnOriginName(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>Returns the name of the source table a result column refers to. An empty string if the source table
/// cannot be known.</summary>
function LumiSqlite_ColumnTableName(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>Returns the name of the database to which a result column's source table belongs. An empty string if
/// the source cannot be known.</summary>
function LumiSqlite_ColumnDatabaseName(AStmt: HSQLiteStmt; ACol: Integer): PWideChar; stdcall; external SQLiteDll delayed;

{ ── Parameter Binding ── }

/// <summary>Returns the largest index of the binding parameters of a prepared statement. 0 if there are no
/// parameters.</summary>
function LumiSqlite_BindParamCount(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the parameter name including prefix by 1-based index. An empty string if there is no
/// name.</summary>
function LumiSqlite_BindParamName(AStmt: HSQLiteStmt; AIndex: Integer): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>Binds a 64-bit integer to the 1-based parameter index of a prepared statement.</summary>
function LumiSqlite_BindInt64(AStmt: HSQLiteStmt; AIndex: Integer; AValue: Int64): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Binds a double-precision real to the 1-based parameter index of a prepared statement.</summary>
function LumiSqlite_BindDouble(AStmt: HSQLiteStmt; AIndex: Integer; AValue: Double): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies and binds a UTF-16 string to the given parameter. If nil, binds SQL NULL.</summary>
function LumiSqlite_BindText(AStmt: HSQLiteStmt; AIndex: Integer; AValue: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies <paramref name="ASize"/> bytes and binds them as a BLOB to the given parameter.</summary>
/// <remarks>Warning: if the data pointer is nil or the size is 0 or less, binds SQL NULL.</remarks>
function LumiSqlite_BindBlob(AStmt: HSQLiteStmt; AIndex: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Binds SQL NULL to the given parameter of a prepared statement.</summary>
function LumiSqlite_BindNull(AStmt: HSQLiteStmt; AIndex: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns all parameter values of a prepared statement to SQL NULL.</summary>
function LumiSqlite_ClearBindings(AStmt: HSQLiteStmt): Integer; stdcall; external SQLiteDll delayed;

{ ── Transaction ── }

/// <summary>Starts a write transaction on the primary connection with <c>BEGIN IMMEDIATE</c>.</summary>
function LumiSqlite_Begin(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Commits the current transaction of the primary connection.</summary>
function LumiSqlite_Commit(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Rolls back the current transaction of the primary connection.</summary>
function LumiSqlite_Rollback(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns 1 if autocommit is on for the primary connection, 0 if off. 1 if the DB handle is
/// nil.</summary>
function LumiSqlite_IsAutoCommit(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;

{ ── PRAGMA ── }

/// <summary>Copies the first column of the first row of the given PRAGMA on the primary connection into a UTF-16
/// buffer.</summary>
/// <returns>On a normal query, the whole UTF-16 length excluding the null terminator. Returns the whole length
/// even if truncated because the buffer is small. The negative of the error code on failure.</returns>
function LumiSqlite_GetPragma(ADB: HSQLiteDB; AName: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Executes a <c>PRAGMA name=value</c> statement with the given name and value on the primary
/// connection.</summary>
function LumiSqlite_SetPragma(ADB: HSQLiteDB; AName, AValue: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Sets the lock wait time in milliseconds on the primary connection and the open metadata
/// connection.</summary>
/// <remarks>Warning: this setting replaces the lock retry callback registered on each connection.</remarks>
function LumiSqlite_SetBusyTimeout(ADB: HSQLiteDB; AMs: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Executes the PRAGMA that turns foreign key constraint checking on or off on the primary
/// connection.</summary>
/// <remarks>Warning: called inside an active transaction, the setting is kept unchanged without an
/// error.</remarks>
function LumiSqlite_SetForeignKeys(ADB: HSQLiteDB; AEnabled: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the name of the current journal mode of the primary connection into a UTF-16 buffer.</summary>
function LumiSqlite_GetJournalMode(ADB: HSQLiteDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Executes <c>PRAGMA journal_mode</c> with the given mode on the primary connection.</summary>
/// <remarks>Warning: the mode may stay unchanged even if execution succeeds. Check the applied mode with
/// <see cref="LumiSqlite_GetJournalMode"/>.</remarks>
function LumiSqlite_SetJournalMode(ADB: HSQLiteDB; AMode: PWideChar): Integer; stdcall; external SQLiteDll delayed;

{ ── Metadata (JSON) ── }

/// <summary>Copies the table and view names and types of the main schema into the buffer as a JSON array.
/// Excludes SQLite internal objects.</summary>
/// <returns>On a normal query, the UTF-16 length of the JSON before truncation, not counting the null
/// terminator.</returns>
function LumiSqlite_GetTables(ADB: HSQLiteDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the column names, declared types, default values, NOT NULL and primary key information of the
/// given table into the buffer as a JSON array.</summary>
function LumiSqlite_GetColumns(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the index names, uniqueness and member columns of the given table into the buffer as a JSON
/// array.</summary>
function LumiSqlite_GetIndexes(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the foreign key columns, reference targets, update and delete actions of the given table into
/// the buffer as a JSON array.</summary>
function LumiSqlite_GetForeignKeys(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the names and creation SQL of the triggers attached to the given table into the buffer as a
/// JSON array.</summary>
function LumiSqlite_GetTriggers(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the DB's page size, total and free page counts and computed file size into the buffer as
/// JSON.</summary>
function LumiSqlite_GetDBInfo(ADB: HSQLiteDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies into the buffer the creation SQL of the table or view stored in the main schema. An empty
/// string if there is no such name.</summary>
function LumiSqlite_GetTableSQL(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the columns, constraints, STRICT and WITHOUT ROWID settings of the given table into the buffer
/// as JSON.</summary>
function LumiSqlite_GetTableInfo(ADB: HSQLiteDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── Extension & Maintenance ── }

/// <summary>Loads the SQLite extension at the given path into the primary connection. If the entry point is nil or
/// empty, SQLite chooses.</summary>
function LumiSqlite_LoadExtension(ADB: HSQLiteDB; APath, AEntryPoint: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Attaches the given DB file to the primary connection under an alias.</summary>
function LumiSqlite_AttachDatabase(ADB: HSQLiteDB; AFilePath, AAlias: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Detaches the auxiliary database of the given alias from the primary connection.</summary>
function LumiSqlite_DetachDatabase(ADB: HSQLiteDB; AAlias: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Executes <c>VACUUM</c> on the primary connection to rebuild the main database and reclaim free
/// space.</summary>
function LumiSqlite_Vacuum(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Executes <c>ANALYZE</c> on the primary connection to update table and index statistics used for query
/// planning.</summary>
function LumiSqlite_Analyze(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Checks integrity on the primary connection and copies the result rows joined by line breaks into the
/// buffer.</summary>
/// <returns>UTF-16 length before truncation. The negative of the error code if it could not check.</returns>
function LumiSqlite_IntegrityCheck(ADB: HSQLiteDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── Recovery ── }

/// <summary>
///   Recovers a damaged DB into a new file. The damaged file is only read.
/// </summary>
/// <param name="ASrcPath">
///   Path of the damaged DB
/// </param>
/// <param name="ADestPath">
///   Output path of the recovered DB. Created or replaced only on success.
/// </param>
/// <param name="APassword">
///   Encryption password (unencrypted if nil). The recovered file is also encrypted with this password.
/// </param>
/// <param name="ABuf">
///   Buffer for the recovery result message
/// </param>
/// <param name="ABufLen">
///   Buffer size
/// </param>
function LumiSqlite_Recover(ASrcPath, ADestPath, APassword: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── Callback ── }

/// <summary>Registers a progress callback based on the SQLite operation count on the metadata connection if there
/// is one, otherwise the primary connection.</summary>
/// <param name="ANOps">Number of SQLite virtual machine operations between callback calls.</param>
/// <param name="ACb">Callback that stops execution if it returns a non-zero value. nil unregisters.</param>
procedure LumiSqlite_SetProgressCallback(ADB: HSQLiteDB; ANOps: Integer; ACb: TSQLiteProgressCallback; AUserData: Pointer); stdcall; external SQLiteDll delayed;
/// <summary>Registers on the primary connection and the open metadata connection a callback that decides whether
/// to retry on a lock conflict.</summary>
/// <param name="ACb">Returning 0 stops retrying. nil releases the callback and returns to a 5 second
/// wait.</param>
procedure LumiSqlite_SetBusyCallback(ADB: HSQLiteDB; ACb: TSQLiteBusyCallback; AUserData: Pointer); stdcall; external SQLiteDll delayed;
/// <summary>Requests interruption of the running SQLite work on the metadata connection if there is one,
/// otherwise the primary connection.</summary>
procedure LumiSqlite_Interrupt(ADB: HSQLiteDB); stdcall; external SQLiteDll delayed;

{ ── Script Execution ── }

/// <summary>Executes an SQL script statement by statement on the metadata connection if there is one, otherwise
/// the primary connection.</summary>
/// <param name="AOnResult">Callback that receives execution results. It reads result rows with
/// <see cref="LumiSqlite_Step"/> on the passed statement, and the statement handle is valid only inside the
/// callback. Returning a non-zero value stops.</param>
/// <param name="AOnError">Callback that receives errors. Returning a non-zero value continues with the next
/// statement. If nil, stops at an error.</param>
/// <returns>The number of statements processed, or the negated value of the 0-based index plus 1 of the statement
/// stopped by an error. <c>LumiSqlite_MISUSE</c> if a required argument is nil.</returns>
function LumiSqlite_ExecuteScript(ADB: HSQLiteDB; ASQL: PWideChar; AOnResult: TSQLiteScriptCallback; AOnError: TSQLiteScriptErrorCallback; AUserData: Pointer): Integer; stdcall; external SQLiteDll delayed;

{ ── Encryption ── }

/// <summary>Sets the encryption key on the primary connection and applies it to the open metadata connection. A
/// nil or empty key succeeds without doing anything.</summary>
/// <returns><c>LumiSqlite_NOTADB</c> if the file is not encrypted. A wrong key cannot be known here and the first
/// statement fails.</returns>
/// <remarks>
///   Warning: for a new file, open it with <c>LumiSqlite_OPEN_KEY</c> and then call. If the key cannot be applied
///   to the metadata connection, it closes that connection and returns the success of the primary
///   connection.
/// </remarks>
function LumiSqlite_Key(ADB: HSQLiteDB; AKey: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Re-encrypts the main database with a new key. If the key is nil or empty, removes the
/// encryption.</summary>
/// <remarks>
///   Warning: fails inside a transaction. Other connections keep the old key, and all their later statements fail
///   with <c>LumiSqlite_NOTADB</c>.
/// </remarks>
function LumiSqlite_ReKey(ADB: HSQLiteDB; ANewKey: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Opens the file read-only and checks whether the schema can be read without a key.</summary>
/// <returns>0 if the schema is read, 1 if the schema query is <c>SQLITE_NOTADB</c>, -1 when it cannot be decided,
/// such as failure to open the file.</returns>
/// <remarks>Warning: an unencrypted file is also judged 1 if the schema query raises
/// <c>SQLITE_NOTADB</c>.</remarks>
function LumiSqlite_IsEncrypted(AFilePath: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Queries or sets a parameter of the given cipher algorithm on the primary connection.</summary>
/// <param name="AValue">Pass -1 to query, or a value in the allowed range to set.</param>
/// <returns>The queried or applied value. -1 if the connection or parameter cannot be found.</returns>
/// <remarks>Warning: a setting value out of range may be ignored and the existing value returned.</remarks>
function LumiSqlite_ConfigCipher(ADB: HSQLiteDB; ACipher, AParamName: PWideChar; AValue: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the number of SQLite3 Multiple Ciphers cipher algorithms registered in the DLL.</summary>
function LumiSqlite_CipherCount: Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the name of the cipher algorithm at a 0-based index into the buffer. Writes an empty string if
/// the index is wrong.</summary>
procedure LumiSqlite_CipherName(AIndex: Integer; ABuf: PWideChar; ABufLen: Integer); stdcall; external SQLiteDll delayed;

{ ── Online Backup ── }

/// <summary>Opens or creates the target file and makes a handle for an online backup of the main
/// database.</summary>
/// <returns>Backup handle. nil if initialization fails.</returns>
/// <remarks>Writes under a temporary name beside the target, and <see cref="LumiSqlite_BackupFinish"/> renames it
/// to the real name. A backup of an encrypted DB is encrypted with the same key.</remarks>
function LumiSqlite_BackupInit(ADB: HSQLiteDB; ADestPath: PWideChar): HSQLiteBackup; stdcall; external SQLiteDll delayed;
/// <summary>Copies the given number of pages in an online backup. If the page count is negative, copies all the
/// remaining pages.</summary>
function LumiSqlite_BackupStep(ABackup: HSQLiteBackup; ANPages: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Ends the online backup and cleans up the target connection and backup handle.</summary>
/// <returns>An error if not all pages were copied, and no file is created (an existing target file stays as
/// is).</returns>
function LumiSqlite_BackupFinish(ABackup: HSQLiteBackup): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns how many pages remained to be copied at the end of the most recent backup step.</summary>
function LumiSqlite_BackupRemaining(ABackup: HSQLiteBackup): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the total page count of the source database checked at the most recent backup step.</summary>
function LumiSqlite_BackupPageCount(ABackup: HSQLiteBackup): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Backs up all pages of the main database into the target file at once.</summary>
function LumiSqlite_BackupToFile(ADB: HSQLiteDB; ADestPath: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Opens the source file read-only and copies all pages over the main database.</summary>
function LumiSqlite_RestoreFromFile(ADB: HSQLiteDB; ASrcPath: PWideChar): Integer; stdcall; external SQLiteDll delayed;

{ ── WAL Checkpoint ── }

/// <summary>Tries a checkpoint in the given mode on all WAL databases attached to the primary
/// connection.</summary>
/// <remarks>Warning: since it targets all databases, the frame counts in the output arguments are not
/// reliable.</remarks>
function LumiSqlite_WalCheckpoint(ADB: HSQLiteDB; AMode: Integer; AOutLog, AOutCkpt: PInteger): Integer; stdcall; external SQLiteDll delayed;

{ ── Table Column Metadata ── }

/// <summary>Copies the declared type, collation, NOT NULL, primary key and auto-increment status of the given
/// table column into the buffer as JSON.</summary>
/// <returns>UTF-16 length of the JSON before truncation. The negative of the error code on failure, such as no
/// such column.</returns>
function LumiSqlite_TableColumnMetadata(ADB: HSQLiteDB; ATable, AColumn: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── BLOB I/O ── }

/// <summary>Finds a cell by rowid in the given table and column of the main schema and opens a read-only or
/// read-write BLOB handle.</summary>
function LumiSqlite_BlobOpen(ADB: HSQLiteDB; ATable, AColumn: PWideChar; ARowId: Int64; AWritable: Integer; out AOutBlob: HSQLiteBlob): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Reads the given number of bytes from a byte offset of an open BLOB into a buffer.</summary>
function LumiSqlite_BlobRead(ABlob: HSQLiteBlob; ABuf: Pointer; ASize, AOffset: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Writes the given number of bytes from a byte offset of an open BLOB. The BLOB size is fixed.</summary>
function LumiSqlite_BlobWrite(ABlob: HSQLiteBlob; AData: Pointer; ASize, AOffset: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Closes an open BLOB handle and returns an error if one occurred at the end of a write
/// transaction.</summary>
function LumiSqlite_BlobClose(ABlob: HSQLiteBlob): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the total number of bytes of the value an open BLOB points to.</summary>
function LumiSqlite_BlobBytes(ABlob: HSQLiteBlob): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Moves an open BLOB handle to another rowid of the same table and column.</summary>
function LumiSqlite_BlobReopen(ABlob: HSQLiteBlob; ARowId: Int64): Integer; stdcall; external SQLiteDll delayed;

{ ── User-Defined Functions ── }

/// <summary>Registers a callback for an SQL scalar function identified by name and argument count on the primary
/// connection.</summary>
function LumiSqlite_CreateScalarFunction(ADB: HSQLiteDB; AName: PWideChar; ANArgs: Integer; AFunc: TSQLiteScalarFunc; AUserData: Pointer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Registers, as an SQL aggregate function on the primary connection, a callback that accumulates each
/// input row and a callback that computes the final result.</summary>
function LumiSqlite_CreateAggregateFunction(ADB: HSQLiteDB; AName: PWideChar; ANArgs: Integer; AStep: TSQLiteAggStepFunc; AFinal: TSQLiteAggFinalFunc; AUserData: Pointer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Removes the user-defined SQL function registered with the given name and argument count from the
/// primary connection.</summary>
function LumiSqlite_DeleteFunction(ADB: HSQLiteDB; AName: PWideChar; ANArgs: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── Value Getters ── }

/// <summary>Returns the SQLite storage class code of an SQL function argument value.</summary>
function LumiSqlite_ValueType(AVal: HSQLiteValue): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Reads an SQL function argument as a 64-bit integer. 0 if SQL NULL.</summary>
function LumiSqlite_ValueInt64(AVal: HSQLiteValue): Int64; stdcall; external SQLiteDll delayed;
/// <summary>Reads an SQL function argument as a double-precision real. 0 if SQL NULL.</summary>
function LumiSqlite_ValueDouble(AVal: HSQLiteValue): Double; stdcall; external SQLiteDll delayed;
/// <summary>Reads an SQL function argument as a UTF-16 string. An empty string if SQL NULL.</summary>
/// <remarks>It is an SQLite internal pointer, so copy what you need before the callback ends or the value is
/// converted.</remarks>
function LumiSqlite_ValueText(AVal: HSQLiteValue): PWideChar; stdcall; external SQLiteDll delayed;
/// <summary>Reads an SQL function argument as a BLOB and returns a pointer to the SQLite internal
/// buffer.</summary>
/// <remarks>Copy what you need before the callback ends or the value is converted.</remarks>
function LumiSqlite_ValueBlob(AVal: HSQLiteValue): Pointer; stdcall; external SQLiteDll delayed;
/// <summary>Returns the number of bytes when an SQL function argument is read as BLOB or UTF-8 text.</summary>
/// <remarks>Warning: using it to get the size of the UTF-16 string returned by
/// <see cref="LumiSqlite_ValueText"/> gives a wrong length, and the conversion may also invalidate the text
/// pointer.</remarks>
function LumiSqlite_ValueBytes(AVal: HSQLiteValue): Integer; stdcall; external SQLiteDll delayed;

{ ── Result Setters ── }

/// <summary>Sets the result of a user-defined SQL function to SQL NULL.</summary>
procedure LumiSqlite_ResultNull(ACtx: HSQLiteContext); stdcall; external SQLiteDll delayed;
/// <summary>Sets the result of a user-defined SQL function to a 64-bit integer.</summary>
procedure LumiSqlite_ResultInt64(ACtx: HSQLiteContext; AValue: Int64); stdcall; external SQLiteDll delayed;
/// <summary>Sets the result of a user-defined SQL function to a double-precision real.</summary>
procedure LumiSqlite_ResultDouble(ACtx: HSQLiteContext; AValue: Double); stdcall; external SQLiteDll delayed;
/// <summary>Copies a UTF-16 string and sets it as the result of a user-defined SQL function. If nil, returns SQL
/// NULL.</summary>
procedure LumiSqlite_ResultText(ACtx: HSQLiteContext; AValue: PWideChar); stdcall; external SQLiteDll delayed;
/// <summary>Copies the given bytes and sets them as the BLOB result of a user-defined SQL function.</summary>
/// <remarks>Warning: if the data pointer is nil or the size is 0 or less, the result is SQL NULL.</remarks>
procedure LumiSqlite_ResultBlob(ACtx: HSQLiteContext; AData: Pointer; ASize: Integer); stdcall; external SQLiteDll delayed;
/// <summary>Reports an execution error of a user-defined SQL function with a UTF-16 message. If the message is
/// nil, uses <c>Error</c>.</summary>
procedure LumiSqlite_ResultError(ACtx: HSQLiteContext; AMsg: PWideChar); stdcall; external SQLiteDll delayed;

{ ── Aggregate Context ── }

/// <summary>Returns SQLite-managed memory in which an SQL aggregate function stores per-group accumulated
/// state.</summary>
/// <param name="ASize">Number of bytes to allocate the first time. If 0, only looks up existing memory without
/// allocating.</param>
function LumiSqlite_AggregateContext(ACtx: HSQLiteContext; ASize: Integer): Pointer; stdcall; external SQLiteDll delayed;

{ ── Collation ── }

/// <summary>Registers a named UTF-8 string comparison callback on the primary connection.</summary>
function LumiSqlite_CreateCollation(ADB: HSQLiteDB; AName: PWideChar; AFunc: TSQLiteCollationFunc; AUserData: Pointer): Integer; stdcall; external SQLiteDll delayed;

{ ── Hooks ── }

/// <summary>Registers a callback notified of row inserts, updates and deletes on the primary connection. Passing
/// nil unregisters.</summary>
procedure LumiSqlite_SetUpdateHook(ADB: HSQLiteDB; ACb: TSQLiteUpdateCallback; AUserData: Pointer); stdcall; external SQLiteDll delayed;
/// <summary>Registers a callback to be called right before commit on the primary connection. If the callback
/// returns a non-zero value, it rolls back. nil unregisters.</summary>
procedure LumiSqlite_SetCommitHook(ADB: HSQLiteDB; ACb: TSQLiteCommitCallback; AUserData: Pointer); stdcall; external SQLiteDll delayed;
/// <summary>Registers a callback to be called on transaction rollback on the primary connection. Passing nil
/// unregisters.</summary>
procedure LumiSqlite_SetRollbackHook(ADB: HSQLiteDB; ACb: TSQLiteRollbackCallback;
  AUserData: Pointer); stdcall; external SQLiteDll delayed;

{ ── Serialize / Deserialize ── }

/// <summary>Returns a buffer holding the serialized main database and writes the byte count to
/// <paramref name="AOutSize"/>.</summary>
/// <remarks>Release the returned buffer with <see cref="LumiSqlite_Free"/>.</remarks>
function LumiSqlite_Serialize(ADB: HSQLiteDB; AOutSize: PInt64): Pointer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the serialized data into an internal buffer and changes the main database of the primary
/// connection into a memory DB.</summary>
function LumiSqlite_Deserialize(ADB: HSQLiteDB; AData: Pointer; ASize: Int64): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Releases a buffer SQLite allocated, such as a serialization result.</summary>
procedure LumiSqlite_Free(APtr: Pointer); stdcall; external SQLiteDll delayed;

{ ── Comment / Metadata ── }

/// <summary>Returns 1 if the main schema has the <c>_sc_metadata</c> table for storing comments, 0 if it does not
/// or this cannot be checked.</summary>
function LumiSqlite_CommentExists(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Creates the <c>_sc_metadata</c> table for storing comments if it does not exist.</summary>
function LumiSqlite_CommentEnsure(ADB: HSQLiteDB): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Stores a comment identified by object type, name and sub-name. If the comment is nil or empty,
/// deletes the item.</summary>
/// <remarks>Warning: the delete path taken when passing an empty comment may return success even if the delete
/// execution fails.</remarks>
function LumiSqlite_CommentSet(ADB: HSQLiteDB; AType, AName, ASubName, AComment: PWideChar): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the comment for the object type, name and sub-name into the buffer. An empty string if there is
/// no comment.</summary>
function LumiSqlite_CommentGet(ADB: HSQLiteDB; AType, AName, ASubName: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;
/// <summary>Copies the comment metadata stored for the object of the given type and name into the buffer as a JSON
/// array ordered by sub-name and key.</summary>
function LumiSqlite_CommentList(ADB: HSQLiteDB; AType, AName: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external SQLiteDll delayed;

{ ── Virtual Table Bridge (Phase 4 VirtualQuery) ──
  Warning: new exports — the old deployed DLL does not have them yet (the Task 1 native code is written but the rebuild is the user's
  share). Only these 2 functions are declared 'delayed' as an exception so that the process loads normally even with the old DLL before
  the rebuild (all other imports of this unit are non-delayed — the DLL itself always exists, so they are left as they are,
  and the delayed exception applies only because the new symbols may still be absent). Before calling, be sure to check existence with
  GetProcAddress(GetModuleHandle('lumisqlite.dll'), 'LumiSqlite_RegisterVTab') etc.
  (TSCVirtualQuery.RunQuery performs this guard — SCVirtualQueryExportsAvailable). }

/// <summary>
///   Registers one memory dataset as a virtual table (<paramref name="ATableName"/>) in the temp schema of a
///   <c>:memory:</c> SQLite connection (<paramref name="ADB"/>) (low-level bridge for <c>TSCVirtualQuery</c>
///   only). <paramref name="AColumnDecls"/> is the column part of <c>CREATE TABLE x(...)</c> as is, and
///   quoting identifiers (<c>"..."</c>) is the responsibility of the caller (Delphi) — native trusts the string
///   as is and passes it to <c>sqlite3_declare_vtab</c>.
/// </summary>
/// <param name="ADB">Connection to register on (a separate <c>:memory:</c> DB is recommended — does not
/// contaminate the original DB).</param>
/// <param name="ATableName">Virtual table name (local to the temp schema).</param>
/// <param name="AColumnDecls">Column declarations (<c>"name" TYPE, ...</c>).</param>
/// <param name="ACtx">Opaque context passed to the callbacks as is (pointer to the Delphi-side holder
/// object).</param>
/// <param name="ARowCount">Row count callback.</param>
/// <param name="AGetCell">Cell query callback.</param>
/// <returns><c>LumiSqlite_OK</c> on success, otherwise an SQLite error code.</returns>
function LumiSqlite_RegisterVTab(ADB: HSQLiteDB; ATableName, AColumnDecls: PWideChar; ACtx: Pointer;
  ARowCount: TVTabRowCountFn; AGetCell: TVTabGetCellFn): Integer; stdcall; external SQLiteDll delayed;

/// <summary>
///   Releases a virtual table registered with <see cref="LumiSqlite_RegisterVTab"/> (<c>DROP TABLE</c> +
///   internal state cleanup).
/// </summary>
/// <param name="ADB">Connection used for registration.</param>
/// <param name="ATableName">Name of the virtual table to release.</param>
/// <returns>
///   <c>LumiSqlite_OK</c> on success. If an active query (another cursor) is scanning this virtual table,
///   <c>DROP</c> may fail (e.g. <c>LumiSqlite_LOCKED</c>); in that case the native registration state is
///   preserved as is (to prevent UAF), so retry after the scan ends.
/// </returns>
function LumiSqlite_UnregisterVTab(ADB: HSQLiteDB; ATableName: PWideChar): Integer; stdcall; external SQLiteDll delayed;

implementation

uses
  System.DllLoader;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(SCDllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);

end.
