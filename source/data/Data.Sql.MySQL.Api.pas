/// <summary>
///   lumimysql.dll import declarations. MySQL/MariaDB wrapper DLL.
/// </summary>
unit Data.Sql.MySQL.Api;

{$WARN SYMBOL_PLATFORM OFF}

interface

const
  MySQLDll = 'lumimysql.dll';

  { Result codes }
  LumiMysql_OK      = 0;
  LumiMysql_ERROR   = 1;
  LumiMysql_BUSY    = 5;
  LumiMysql_NOMEM   = 7;
  LumiMysql_MISUSE  = 21;
  LumiMysql_ROW     = 100;
  LumiMysql_DONE    = 101;

  { Column types }
  LumiMysql_INTEGER  = 1;
  LumiMysql_FLOAT    = 2;
  LumiMysql_TEXT     = 3;
  LumiMysql_BLOB     = 4;
  LumiMysql_NULL     = 5;
  LumiMysql_DATE     = 6;
  LumiMysql_DATETIME = 7;

  { Flags }
  LumiMysql_FLAG_SSL = $0001;

  { TLS modes (LumiMysql_TlsMode): the mode chosen by sslmode of the address, or by the old ssl, sslverify, sslca }
  LumiMysql_TLS_DEFAULT     = 0;  { not written: same as verify-full }
  LumiMysql_TLS_DISABLE     = 1;
  LumiMysql_TLS_PREFER      = 2;
  LumiMysql_TLS_REQUIRE     = 3;  { TLS required, no certificate check (sslverify=0) }
  LumiMysql_TLS_VERIFY_FULL = 4;  { TLS required, certificate and host name check (ssl=1, sslca) }

type
  HMySQLDB   = type Pointer;
  HMySQLStmt = type Pointer;

{ ---- Lifecycle ---- }

/// <summary>Opens, from the URI, a connection for metadata queries and one for SQL execution, and stores the
/// handle in AOutDB.</summary>
/// <remarks>Even if the connection fails, a handle carrying error information may be returned. Read the error and
/// release it with LumiMysql_Close.</remarks>
function LumiMysql_Open(AURI: PWideChar; out AOutDB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>Closes the open metadata and work connections and releases the database handle.</summary>
function LumiMysql_Close(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>Returns the error message stored in the database handle as a UTF-16 string pointer.</summary>
function LumiMysql_GetErrorMessage(ADB: HMySQLDB): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>Returns the MySQL error number or wrapper error code stored in the database handle.</summary>
function LumiMysql_GetErrorCode(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>Returns the 5-character SQLSTATE stored from a connection or prepared statement error.</summary>
/// <remarks>Warning: the SQLSTATE may remain even after LumiMysql_Execute succeeds and clears the error code and
/// message.</remarks>
function LumiMysql_GetSqlState(ADB: HMySQLDB): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>Requests a response on the metadata connection, and stores the connection error on failure.</summary>
function LumiMysql_Ping(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>Returns the session to the state right after connecting and sets the character set again. If
/// ADatabaseChanged is not 0, goes back to the database connected to.</summary>
/// <remarks>On failure the state of the session is unknown — it must be closed.</remarks>
function LumiMysql_ResetSession(ADB: HMySQLDB; ADatabaseChanged: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Sets the maximum time to wait for the answer of one command (ms). 0 is no limit.</summary>
/// <remarks>If the server does not answer for that time, the call ends with an error and the connection is marked
/// broken (<c>LumiMysql_IsBroken</c>).</remarks>
function LumiMysql_SetCommandTimeout(ADB: HMySQLDB; ATimeoutMs: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Returns 1 if the connection was discarded for no answer. Such a connection cannot be used except to
/// close it.</summary>
function LumiMysql_IsBroken(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>Returns the server version string stored when the metadata connection was opened.</summary>
function LumiMysql_ServerVersion(ADB: HMySQLDB): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>Returns the TLS cipher name of the connection (e.g. TLS_AES_256_GCM_SHA384). An empty string for an
/// unencrypted connection.</summary>
/// <remarks>A value read once when the connection was opened.</remarks>
function LumiMysql_SslCipher(ADB: HMySQLDB): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>Returns the TLS mode the address chose (<c>LumiMysql_TLS_*</c>).</summary>
/// <remarks>If it is PREFER but the cipher name is empty, the server could not do TLS and the connection fell back
/// to plain text.</remarks>
function LumiMysql_TlsMode(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;

{ ---- Query Execution ---- }

/// <summary>Executes SQL on the work connection, stores the affected row count of the first statement and then
/// discards all result sets.</summary>
function LumiMysql_Execute(ADB: HMySQLDB; ASQL: PWideChar): Integer; stdcall; external MySQLDll delayed;
/// <summary>Returns the affected row count stored when the first statement of direct execution, or a prepared
/// statement with parameters, was executed.</summary>
/// <remarks>Warning: execution of a prepared statement without parameters does not update this value.</remarks>
function LumiMysql_AffectedRows(ADB: HMySQLDB): Int64; stdcall; external MySQLDll delayed;
/// <summary>Queries the auto-generated ID on the work connection with mysql_insert_id.</summary>
function LumiMysql_LastInsertId(ADB: HMySQLDB): Int64; stdcall; external MySQLDll delayed;

{ ---- Prepared Statement ---- }

/// <summary>Prepares SQL on the work connection and stores the statement handle in AOutStmt.</summary>
/// <remarks>Warning: without parameters it executes immediately. With parameters it executes at the first
/// LumiMysql_Step, and unbound parameters are passed as SQL NULL.</remarks>
function LumiMysql_Prepare(ADB: HMySQLDB; ASQL: PWideChar; out AOutStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;
/// <summary>Executes a pending statement first, then reads the next result row and makes it the current
/// row.</summary>
/// <returns>LumiMysql_ROW if a row was read, LumiMysql_DONE if there is no result or it has ended,
/// LumiMysql_ERROR if execution or reading failed.</returns>
function LumiMysql_Step(AStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;
/// <summary>Closes the prepared statement and releases the result metadata, buffers and statement
/// handle.</summary>
function LumiMysql_Finalize(AStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;
/// <summary>Resets the statement and invalidates the current row. A statement with parameters is executed again at
/// the next LumiMysql_Step.</summary>
/// <remarks>Warning: a statement without parameters is re-executed immediately, so data changes may be
/// repeated.</remarks>
function LumiMysql_Reset(AStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;

{ ---- Column Info ---- }

/// <summary>Returns the number of result columns stored in the prepared statement.</summary>
/// <remarks>The result column information of a statement with parameters is built when it is executed at the first
/// LumiMysql_Step.</remarks>
function LumiMysql_ColumnCount(AStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;
/// <summary>Returns the name of the result column at 0-based position ACol.</summary>
function LumiMysql_ColumnName(AStmt: HMySQLStmt; ACol: Integer): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>Converts the column metadata of 0-based ACol in the current row to an SCMY type code.</summary>
/// <returns>LumiMysql_NULL if the current row or column is invalid or the value is SQL NULL.</returns>
function LumiMysql_ColumnType(AStmt: HMySQLStmt; ACol: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Returns the type of the result column at 0-based position ACol as the SQL type name the wrapper
/// mapped.</summary>
function LumiMysql_ColumnDeclType(AStmt: HMySQLStmt; ACol: Integer): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>Converts the text value of 0-based ACol in the current row to a 64-bit integer.</summary>
/// <returns>0 if the current row or column is invalid or the value is SQL NULL.</returns>
function LumiMysql_ColumnInt64(AStmt: HMySQLStmt; ACol: Integer): Int64; stdcall; external MySQLDll delayed;
/// <summary>Converts the text value of 0-based ACol in the current row to a double-precision real.</summary>
/// <returns>0 if the current row or column is invalid or the value is SQL NULL.</returns>
function LumiMysql_ColumnDouble(AStmt: HMySQLStmt; ACol: Integer): Double; stdcall; external MySQLDll delayed;
/// <summary>Returns the value of 0-based ACol in the current row as a UTF-16 internal buffer pointer.</summary>
/// <returns>nil if the current row or column is invalid or the value is SQL NULL.</returns>
/// <remarks>Copy the string before stepping, resetting or releasing the statement.</remarks>
function LumiMysql_ColumnText(AStmt: HMySQLStmt; ACol: Integer): PWideChar; stdcall; external MySQLDll delayed;
/// <summary>Returns the raw result buffer pointer of 0-based ACol in the current row.</summary>
/// <returns>nil if the current row or column is invalid or the value is SQL NULL.</returns>
/// <remarks>Check the length with LumiMysql_ColumnBytes, and copy the data before stepping, resetting or
/// releasing the statement.</remarks>
function LumiMysql_ColumnBlob(AStmt: HMySQLStmt; ACol: Integer): Pointer; stdcall; external MySQLDll delayed;
/// <summary>Returns the length in bytes of the raw result value of 0-based ACol in the current row.</summary>
/// <returns>0 if the current row or column is invalid or the value is SQL NULL.</returns>
function LumiMysql_ColumnBytes(AStmt: HMySQLStmt; ACol: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Returns 1 if the value of 0-based ACol in the current row is SQL NULL, 0 if there is a
/// value.</summary>
/// <returns>Also 1 if the current row or column is invalid.</returns>
function LumiMysql_ColumnIsNull(AStmt: HMySQLStmt; ACol: Integer): Integer; stdcall; external MySQLDll delayed;

{ ---- Parameter Binding ---- }

/// <summary>Returns the number of question mark parameters the server recognized in the prepared SQL.</summary>
function LumiMysql_BindParamCount(AStmt: HMySQLStmt): Integer; stdcall; external MySQLDll delayed;
/// <summary>Converts a 64-bit integer to a decimal string and stores it in the 1-based AIdx parameter.</summary>
/// <remarks>Warning: if AIdx is greater than the number of parameters, the value is not stored and LumiMysql_OK
/// is returned.</remarks>
function LumiMysql_BindInt64(AStmt: HMySQLStmt; AIdx: Integer; AValue: Int64): Integer; stdcall; external MySQLDll delayed;
/// <summary>Stores a double-precision real as DOUBLE in the 1-based AIdx parameter. NaN and infinity are stored
/// as strings.</summary>
/// <remarks>Warning: if AIdx is greater than the number of parameters, the value is not stored and LumiMysql_OK
/// is returned.</remarks>
function LumiMysql_BindDouble(AStmt: HMySQLStmt; AIdx: Integer; AValue: Double): Integer; stdcall; external MySQLDll delayed;
/// <summary>Stores decimal text without an exponent (the decimal point is a period) as DECIMAL in the 1-based
/// AIdx parameter.</summary>
/// <remarks>Warning: if AIdx is greater than the number of parameters, the value is not stored and LumiMysql_OK
/// is returned.</remarks>
function LumiMysql_BindDecimal(AStmt: HMySQLStmt; AIdx: Integer; AText: PWideChar): Integer; stdcall; external MySQLDll delayed;
/// <summary>Converts UTF-16 input to UTF-8 and stores it in the 1-based AIdx parameter. nil is stored as an empty
/// string.</summary>
/// <remarks>Warning: if AIdx is greater than the number of parameters, the value is not stored and LumiMysql_OK
/// is returned.</remarks>
function LumiMysql_BindText(AStmt: HMySQLStmt; AIdx: Integer; AValue: PWideChar): Integer; stdcall; external MySQLDll delayed;
/// <summary>Copies ASize bytes from AData and stores them in the 1-based AIdx parameter. If AData is nil or ASize
/// is 0 or less, stores an empty binary value.</summary>
/// <remarks>Warning: if AIdx is greater than the number of parameters, the value is not stored and LumiMysql_OK
/// is returned.</remarks>
function LumiMysql_BindBlob(AStmt: HMySQLStmt; AIdx: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Assigns SQL NULL to the 1-based AIdx parameter.</summary>
/// <remarks>Warning: if AIdx is greater than the number of parameters, the value is not stored and LumiMysql_OK
/// is returned.</remarks>
function LumiMysql_BindNull(AStmt: HMySQLStmt; AIdx: Integer): Integer; stdcall; external MySQLDll delayed;

{ ---- Transaction ---- }

/// <summary>Executes START TRANSACTION on the work connection and records the in-transaction state on
/// success.</summary>
function LumiMysql_Begin(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>Executes COMMIT on the work connection and clears the wrapper's in-transaction state.</summary>
/// <remarks>Warning: the wrapper's in-transaction state is cleared even if the SQL execution fails.</remarks>
function LumiMysql_Commit(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>Executes ROLLBACK on the work connection and clears the wrapper's in-transaction state.</summary>
/// <remarks>Warning: the wrapper's in-transaction state is cleared even if the SQL execution fails.</remarks>
function LumiMysql_Rollback(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>Returns 0 if a transaction recorded in the wrapper is in progress; otherwise queries @@autocommit on
/// the metadata connection.</summary>
/// <returns>0 if a transaction is in progress or the queried autocommit setting is off. 1 if the setting is on or
/// the query fails.</returns>
/// <remarks>Warning: a transaction or autocommit state changed directly by SQL on the work connection may not be
/// reflected.</remarks>
function LumiMysql_IsAutoCommit(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;
/// <summary>1 if the server said in its last answer that it is in a transaction. Does not go to the server, and
/// also knows a START TRANSACTION sent directly.</summary>
/// <remarks>Warning: an error answer has no status — after a failed statement it is the state before it.</remarks>
function LumiMysql_InTransaction(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;

{ ---- Interrupt ---- }

/// <summary>Executes KILL QUERY on the metadata connection to request cancellation of the current query of the
/// work connection.</summary>
function LumiMysql_Kill(ADB: HMySQLDB): Integer; stdcall; external MySQLDll delayed;

{ ---- Metadata (JSON) ---- }

/// <summary>Writes the names and types of the tables and views of the current schema to ABuf as a JSON
/// array.</summary>
/// <returns>The total number of UTF-16 code units excluding the null. If ABufLen is too small, only the output is
/// truncated.</returns>
function LumiMysql_GetTables(ADB: HMySQLDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Writes to ABuf a JSON array of the column names, types, defaults and constraint information of ATable
/// of the current schema, in declaration order.</summary>
/// <returns>The total number of UTF-16 code units excluding the null. If ABufLen is too small, only the output is
/// truncated.</returns>
function LumiMysql_GetColumns(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Writes to ABuf as a JSON array the index names, uniqueness and member columns of ATable, excluding
/// the primary key.</summary>
/// <returns>The total number of UTF-16 code units excluding the null. If ABufLen is too small, only the output is
/// truncated.</returns>
function LumiMysql_GetIndexes(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Writes to ABuf as a JSON array, per foreign key of ATable, the referenced table and columns and the
/// update and delete rules.</summary>
/// <returns>The total number of UTF-16 code units excluding the null. If ABufLen is too small, only the output is
/// truncated.</returns>
function LumiMysql_GetForeignKeys(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Writes the trigger names of ATable to ABuf as a JSON array. If ATable is nil or empty, queries the
/// whole current schema.</summary>
/// <returns>The total number of UTF-16 code units excluding the null. If ABufLen is too small, only the output is
/// truncated.</returns>
function LumiMysql_GetTriggers(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Writes to ABuf as a JSON object the total size of data and indexes, the table count, the character
/// set and server version of the current schema.</summary>
/// <returns>The total number of UTF-16 code units excluding the null. If ABufLen is too small, only the output is
/// truncated.</returns>
function LumiMysql_GetDBInfo(ADB: HMySQLDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Queries with SHOW CREATE TABLE the table or view creation SQL of ATable and writes it to
/// ABuf.</summary>
/// <returns>The total number of UTF-16 code units excluding the null. If ABufLen is too small, only the output is
/// truncated.</returns>
function LumiMysql_GetTableSQL(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;
/// <summary>Writes to ABuf as a JSON object the column definitions, defaults, keys, generated columns and
/// collation information of ATable.</summary>
/// <returns>The total number of UTF-16 code units excluding the null. If ABufLen is too small, only the output is
/// truncated.</returns>
function LumiMysql_GetTableInfo(ADB: HMySQLDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external MySQLDll delayed;

implementation

uses
  System.DllLoader;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(SCDllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);

end.
