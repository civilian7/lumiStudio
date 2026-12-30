/// <summary>
///   lumioracle.dll import declarations. Oracle OCI wrapper DLL.
/// </summary>
unit Data.Sql.Oracle.Api;

interface

const
  OracleDll = 'lumioracle.dll';

  { Result codes }
  LumiOracle_OK      = 0;
  LumiOracle_ERROR   = 1;
  LumiOracle_BUSY    = 5;
  LumiOracle_NOMEM   = 7;
  LumiOracle_MISUSE  = 21;
  LumiOracle_ROW     = 100;
  LumiOracle_DONE    = 101;

  { Column types }
  LumiOracle_INTEGER  = 1;
  LumiOracle_FLOAT    = 2;
  LumiOracle_TEXT     = 3;
  LumiOracle_BLOB     = 4;
  LumiOracle_NULL     = 5;
  LumiOracle_DATE     = 6;
  LumiOracle_DATETIME = 7;
  LumiOracle_CLOB     = 8;
  LumiOracle_NCLOB    = 9;

  { Flags }
  LumiOracle_FLAG_SYSDBA = $0001;

type
  HOracleDB   = type Pointer;
  HOracleStmt = type Pointer;

// The 'delayed' directive causes a platform symbol warning (SYMBOL_PLATFORM), so
// the warning is turned off only for the external function declaration section and turned on again after it.
{$WARN SYMBOL_PLATFORM OFF}

{ ---- Lifecycle ---- }

/// <summary>Opens the metadata and SQL execution Oracle sessions with a URI and returns the connection handle in
/// AOutDB.</summary>
function LumiOracle_Open(AURI: PWideChar; out AOutDB: HOracleDB): Integer; stdcall; external OracleDll delayed;

/// <summary>Ends both Oracle sessions and releases the connection handle and the OCI environment.</summary>
function LumiOracle_Close(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;

/// <summary>Copies the last error message recorded in the connection to an internal buffer and returns its
/// pointer.</summary>
function LumiOracle_GetErrorMessage(ADB: HOracleDB): PWideChar; stdcall; external OracleDll delayed;
/// <summary>Returns the last OCI or wrapper error code recorded in the connection.</summary>
function LumiOracle_GetErrorCode(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>Sends an OCI ping to the metadata session to check for a response.</summary>
function LumiOracle_Ping(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>Sets the maximum time to wait for the answer of one command (ms). 0 is no limit.</summary>
/// <remarks>If the server does not answer for that time, the call ends with an error and the connection is marked
/// broken (<c>LumiOracle_IsBroken</c>).</remarks>
function LumiOracle_SetCommandTimeout(ADB: HOracleDB; ATimeoutMs: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Sets the name of the person using the session (<c>V$SESSION.CLIENT_IDENTIFIER</c>, up to 64 bytes).
/// Empty text erases it. It travels with the next call.</summary>
function LumiOracle_SetClientName(ADB: HOracleDB; AName: PWideChar): Integer; stdcall; external OracleDll delayed;
/// <summary>Returns 1 if the connection was discarded for no answer. Such a connection cannot be used except to
/// close it.</summary>
function LumiOracle_IsBroken(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>Returns the Oracle server version string read when the connection was opened.</summary>
function LumiOracle_ServerVersion(ADB: HOracleDB): PWideChar; stdcall; external OracleDll delayed;

{ ---- Query Execution ---- }

/// <summary>Executes SQL immediately in the work session and does not fetch result rows.</summary>
function LumiOracle_Execute(ADB: HOracleDB; ASQL: PWideChar): Integer; stdcall; external OracleDll delayed;
/// <summary>Returns the affected row count last recorded by direct execution or prepared non-SELECT statement
/// execution.</summary>
function LumiOracle_AffectedRows(ADB: HOracleDB): Int64; stdcall; external OracleDll delayed;

{ ---- Prepared Statement ---- }

/// <summary>Prepares SQL and returns the statement handle. If there are no bind positions, executes during
/// preparation.</summary>
/// <remarks>Warning: if there are bind positions, the first Step or a column count, name or declared type query
/// tries execution, so binding must be finished before that.</remarks>
function LumiOracle_Prepare(ADB: HOracleDB; ASQL: PWideChar; out AOutStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;
/// <summary>Executes a statement whose execution was deferred and fetches the next row of a SELECT.</summary>
/// <returns>LumiOracle_ROW if a row is read, LumiOracle_DONE if there are no more rows or it is not a SELECT, an
/// error code on failure.</returns>
function LumiOracle_Step(AStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;
/// <summary>Releases the statement's OCI handle and its bind and result buffers.</summary>
function LumiOracle_Finalize(AStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;
/// <summary>Clears the current row's fetch state and the input and output bind buffers.</summary>
/// <remarks>Warning: the cursor position and execution state stay as they are, so to execute again from the start
/// the statement must be released and prepared again.</remarks>
function LumiOracle_Reset(AStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;

{ ---- Column Info ---- }

/// <summary>Returns the number of columns in the SELECT result. A statement with deferred execution tries to
/// execute first.</summary>
function LumiOracle_ColumnCount(AStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;
/// <summary>Returns the name of the column by 0-based index in the SELECT result. A statement with deferred
/// execution tries to execute first.</summary>
function LumiOracle_ColumnName(AStmt: HOracleStmt; ACol: Integer): PWideChar; stdcall; external OracleDll delayed;
/// <summary>Returns the column of the current row as an SCORA type code. Returns LumiOracle_NULL if no row has
/// been read yet, the index is out of range or the value is NULL.</summary>
function LumiOracle_ColumnType(AStmt: HOracleStmt; ACol: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Returns the Oracle type name of a SELECT result column. A statement with deferred execution tries to
/// execute first.</summary>
function LumiOracle_ColumnDeclType(AStmt: HOracleStmt; ACol: Integer): PWideChar; stdcall; external OracleDll delayed;
/// <summary>Converts the column string of the current row to a 64-bit integer. Returns 0 if it is NULL or there is
/// no value to read.</summary>
function LumiOracle_ColumnInt64(AStmt: HOracleStmt; ACol: Integer): Int64; stdcall; external OracleDll delayed;
/// <summary>Converts the column string of the current row to a double-precision real. Returns 0 if it is NULL or
/// there is no value to read.</summary>
function LumiOracle_ColumnDouble(AStmt: HOracleStmt; ACol: Integer): Double; stdcall; external OracleDll delayed;
/// <summary>Returns the column of the current row as a UTF-16 string. NULL returns nil, and LOB and RAW kinds
/// return a marker string indicating the kind.</summary>
function LumiOracle_ColumnText(AStmt: HOracleStmt; ACol: Integer): PWideChar; stdcall; external OracleDll delayed;
/// <summary>Returns the pointer to the statement-managed buffer holding the whole column value of the current row.
/// The length is ColumnBytes.</summary>
/// <remarks>nil for NULL, an empty value, and when a BLOB could not be read. A BLOB is read whole from the server
/// when this function is first called, so if not all of it is needed,
/// look at the length with ColumnBytes first.</remarks>
function LumiOracle_ColumnBlob(AStmt: HOracleStmt; ACol: Integer): Pointer; stdcall; external OracleDll delayed;
/// <summary>Returns in bytes the length of the value ColumnBlob points to. Text is in UTF-16 bytes. -1 if the
/// length of a BLOB cannot be read.</summary>
function LumiOracle_ColumnBytes(AStmt: HOracleStmt; ACol: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Length (bytes) of a BLOB, RAW or LONG RAW value. A BLOB may exceed 2 GB. -1 if it cannot be read or
/// it is not a binary column.</summary>
function LumiOracle_ColumnLength(AStmt: HOracleStmt; ACol: Integer): Int64; stdcall; external OracleDll delayed;
/// <summary>Reads up to ASize bytes from position AOffset (from 0) of a BLOB, RAW or LONG RAW value into ABuffer.
/// For a BLOB only that piece is read from the server.</summary>
/// <param name="AReceived">Number of bytes read. At the end of the value it is less than ASize.</param>
/// <remarks>Cannot be used for text (including CLOB). A CLOB position is counted in characters, not bytes, and
/// text comes whole together with the row.</remarks>
function LumiOracle_ReadPart(AStmt: HOracleStmt; ACol: Integer; AOffset: Int64; ABuffer: Pointer; ASize: Integer;
  out AReceived: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Returns 1 if the column of the current row is NULL or there is no value to read, 0 if there is a
/// value.</summary>
function LumiOracle_ColumnIsNull(AStmt: HOracleStmt; ACol: Integer): Integer; stdcall; external OracleDll delayed;

{ ---- Parameter Binding ---- }

/// <summary>Returns the number of input and output bind positions OCI reported for the prepared SQL.</summary>
function LumiOracle_BindParamCount(AStmt: HOracleStmt): Integer; stdcall; external OracleDll delayed;
/// <summary>Converts a 64-bit integer to a string and registers it at the 1-based input bind position.</summary>
function LumiOracle_BindInt64(AStmt: HOracleStmt; AIdx: Integer; AValue: Int64): Integer; stdcall; external OracleDll delayed;
/// <summary>Converts a double-precision real to a string and registers it at the 1-based input bind
/// position.</summary>
function LumiOracle_BindDouble(AStmt: HOracleStmt; AIdx: Integer; AValue: Double): Integer; stdcall; external OracleDll delayed;
/// <summary>Registers the bytes of an Oracle NUMBER (SQLT_NUM, 1 to 21 bytes) at the 1-based input bind position.
/// Does not go through the session's numeric format.</summary>
function LumiOracle_BindNumber(AStmt: HOracleStmt; AIdx: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Copies a UTF-16 string and registers it at the 1-based input bind position. If AValue is nil, binds
/// SQL NULL.</summary>
function LumiOracle_BindText(AStmt: HOracleStmt; AIdx: Integer; AValue: PWideChar): Integer; stdcall; external OracleDll delayed;
/// <summary>Copies ASize bytes from AData and registers them at the 1-based input bind position.</summary>
/// <remarks>Warning: if AData is nil or ASize is 0 or less, binds SQL NULL.</remarks>
function LumiOracle_BindBlob(AStmt: HOracleStmt; AIdx: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Registers SQL NULL at the 1-based input bind position.</summary>
function LumiOracle_BindNull(AStmt: HOracleStmt; AIdx: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Binds a date and time as TIMESTAMP (the server accepts it for DATE, TIMESTAMP and TIMESTAMP WITH TIME
/// ZONE columns alike).</summary>
function LumiOracle_BindTimestamp(AStmt: HOracleStmt; AIdx: Integer; AYear, AMonth, ADay, AHour, AMinute, ASecond, AMilliSecond: Integer): Integer; stdcall; external OracleDll delayed;

{ ---- OUT Parameter Binding (RETURNING / PL-SQL OUT) ---- }

/// <summary>Registers, at a 1-based position, a string buffer to receive a RETURNING or PL/SQL OUT value to be
/// read as a 64-bit integer.</summary>
function LumiOracle_BindOutInt64(AStmt: HOracleStmt; AIdx: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Registers, at a 1-based position, a string buffer to receive a RETURNING or PL/SQL OUT value to be
/// read as a double-precision real.</summary>
function LumiOracle_BindOutDouble(AStmt: HOracleStmt; AIdx: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Registers, at a 1-based position, a buffer to receive a RETURNING or PL/SQL OUT string.</summary>
/// <param name="ABufChars">Buffer size including the terminating null, in UTF-16 code units.</param>
function LumiOracle_BindOutText(AStmt: HOracleStmt; AIdx: Integer; ABufChars: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>After execution, returns 1 if the OUT value at the position is NULL or there is no output bind,
/// otherwise 0.</summary>
function LumiOracle_GetOutIsNull(AStmt: HOracleStmt; AIdx: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>After execution, converts the OUT string at the position to a 64-bit integer. Returns 0 if it is NULL
/// or there is no output bind.</summary>
function LumiOracle_GetOutInt64(AStmt: HOracleStmt; AIdx: Integer): Int64; stdcall; external OracleDll delayed;
/// <summary>After execution, converts the OUT string at the position to a double-precision real. Returns 0 if it
/// is NULL or there is no output bind.</summary>
function LumiOracle_GetOutDouble(AStmt: HOracleStmt; AIdx: Integer): Double; stdcall; external OracleDll delayed;
/// <summary>After execution, returns the OUT string at the position. Returns an empty string if it is NULL or
/// there is no output bind.</summary>
function LumiOracle_GetOutText(AStmt: HOracleStmt; AIdx: Integer): PWideChar; stdcall; external OracleDll delayed;

{ ---- Transaction ---- }

/// <summary>Turns off autocommit and uses Oracle's implicit transaction for subsequent SQL execution.</summary>
function LumiOracle_Begin(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>Commits the work session's transaction and turns on autocommit on success.</summary>
function LumiOracle_Commit(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>Rolls back the work session's transaction and turns on autocommit on success.</summary>
function LumiOracle_Rollback(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;
/// <summary>Returns 1 if autocommit is on or the connection handle is nil, 0 if off.</summary>
function LumiOracle_IsAutoCommit(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;

{ ---- Interrupt ---- }

/// <summary>Interrupts the running request of the work session with OCIBreak and resets the session's
/// communication state with OCIReset.</summary>
function LumiOracle_Cancel(ADB: HOracleDB): Integer; stdcall; external OracleDll delayed;

{ ---- Metadata (JSON) ---- }

/// <summary>Copies the table names and object types of the current schema into the buffer as a JSON
/// array.</summary>
/// <returns>Returns the number of UTF-16 code units of the whole result excluding the terminating null. ABufLen
/// must be greater than this length to copy all of it.</returns>
function LumiOracle_GetTables(ADB: HOracleDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Copies the column names, types, default values, primary key status etc. of the given table into the
/// buffer as a JSON array.</summary>
/// <returns>Returns the number of UTF-16 code units of the whole result excluding the terminating null. ABufLen
/// must be greater than this length to copy all of it.</returns>
function LumiOracle_GetColumns(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Copies the index names, uniqueness and index column lists of the given table into the buffer as a JSON
/// array.</summary>
/// <returns>Returns the number of UTF-16 code units of the whole result excluding the terminating null. ABufLen
/// must be greater than this length to copy all of it.</returns>
function LumiOracle_GetIndexes(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Copies the foreign key columns, reference targets and delete rules of the given table into the buffer
/// as a JSON array.</summary>
/// <returns>Returns the number of UTF-16 code units of the whole result excluding the terminating null. ABufLen
/// must be greater than this length to copy all of it.</returns>
function LumiOracle_GetForeignKeys(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Copies the trigger names of the given table into the buffer as a JSON array. If ATable is nil or an
/// empty string, queries the whole current schema.</summary>
/// <returns>Returns the number of UTF-16 code units of the whole result excluding the terminating null. ABufLen
/// must be greater than this length to copy all of it.</returns>
function LumiOracle_GetTriggers(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Copies the sequence names, value ranges, increments, cache settings etc. of the current schema into
/// the buffer as a JSON array.</summary>
/// <returns>Returns the number of UTF-16 code units of the whole result excluding the terminating null. ABufLen
/// must be greater than this length to copy all of it.</returns>
function LumiOracle_GetSequences(ADB: HOracleDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Copies information such as the server version and the queryable instance, database name and character
/// set into the buffer as a JSON object.</summary>
/// <returns>Returns the number of UTF-16 code units of the whole result excluding the terminating null. ABufLen
/// must be greater than this length to copy all of it.</returns>
function LumiOracle_GetDBInfo(ADB: HOracleDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Queries the table DDL of the current schema with DBMS_METADATA and copies it into the buffer. If the
/// table query fails, tries the view DDL.</summary>
/// <returns>Returns the number of UTF-16 code units of the whole result excluding the terminating null. ABufLen
/// must be greater than this length to copy all of it.</returns>
function LumiOracle_GetTableSQL(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;
/// <summary>Copies the columns of the given table and whether each is a primary key, foreign key or unique into
/// the buffer as a JSON object.</summary>
/// <returns>Returns the number of UTF-16 code units of the whole result excluding the terminating null. ABufLen
/// must be greater than this length to copy all of it.</returns>
function LumiOracle_GetTableInfo(ADB: HOracleDB; ATable: PWideChar; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;

{ ---- Oracle-specific ---- }

/// <summary>Enables DBMS_OUTPUT in the work session and, if the PL/SQL block executes successfully, collects and
/// stores the output lines.</summary>
/// <remarks>Warning: if the block fails, the previously stored output remains.</remarks>
function LumiOracle_ExecuteBlock(ADB: HOracleDB; ASQL: PWideChar): Integer; stdcall; external OracleDll delayed;
/// <summary>Copies the last stored DBMS_OUTPUT into the buffer as a string separated by line breaks. The stored
/// output is kept after reading.</summary>
/// <returns>Returns the number of UTF-16 code units of the whole result excluding the terminating null. ABufLen
/// must be greater than this length to copy all of it.</returns>
function LumiOracle_ReadDbmsOutput(ADB: HOracleDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external OracleDll delayed;

{$WARN SYMBOL_PLATFORM ON}

implementation

uses
  System.DllLoader;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(SCDllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);

end.
