/// <summary>
///   lumipgsql.dll import declarations. PostgreSQL wrapper DLL.
/// </summary>
unit Data.Sql.PostgreSQL.Api;

{$WARN SYMBOL_PLATFORM OFF}

interface

const
  PgSQLDll = {$IFDEF MSWINDOWS}'lumipgsql.dll'{$ELSE}'liblumipgsql.so'{$ENDIF};

  { Result codes }
  LumiPgsql_OK      = 0;
  LumiPgsql_ERROR   = 1;
  LumiPgsql_BUSY    = 5;
  LumiPgsql_NOMEM   = 7;
  LumiPgsql_MISUSE  = 21;
  LumiPgsql_ROW     = 100;
  LumiPgsql_DONE    = 101;

  { Column types }
  LumiPgsql_INTEGER  = 1;
  LumiPgsql_FLOAT    = 2;
  LumiPgsql_TEXT     = 3;
  LumiPgsql_BLOB     = 4;
  LumiPgsql_NULL     = 5;

  { LumiPgsql_TransactionStatus }
  PG_TRANSACTION_IDLE   = 0;
  PG_TRANSACTION_ACTIVE = 1;  { a statement is still running }
  PG_TRANSACTION_OPEN   = 2;
  PG_TRANSACTION_FAILED = 3;  { a COMMIT would roll back }
  LumiPgsql_DATE     = 6;
  LumiPgsql_DATETIME = 7;

  { Flags }
  LumiPgsql_FLAG_SSL = $0001;

type
  HPgDB   = type Pointer;
  HPgStmt = type Pointer;

{ ---- Lifecycle ---- }

/// <summary>Opens the metadata query connection and the SQL execution connection with a URI and stores the handle
/// in AOutDB.</summary>
/// <remarks>Even if the connection fails, a handle holding the error information may be returned. Check the error,
/// then call LumiPgsql_Close.</remarks>
function LumiPgsql_Open(AURI: PWideChar; out AOutDB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Closes the metadata query connection and the SQL execution connection and releases the database
/// handle.</summary>
function LumiPgsql_Close(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Returns the error message stored in the database handle as a UTF-16 string pointer.</summary>
function LumiPgsql_GetErrorMessage(ADB: HPgDB): PWideChar; stdcall; external PgSQLDll delayed;
/// <summary>Returns the wrapper error code stored in the database handle.</summary>
function LumiPgsql_GetErrorCode(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Returns the 5-character SQLSTATE stored from a server error result.</summary>
/// <remarks>Warning: even if LumiPgsql_Execute succeeds, the stored SQLSTATE may remain.</remarks>
function LumiPgsql_GetSqlState(ADB: HPgDB): PWideChar; stdcall; external PgSQLDll delayed;
/// <summary>Checks the state of the metadata query connection and tries to reconnect if it is bad.</summary>
function LumiPgsql_Ping(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Sets the maximum time to wait for the answer of one command (ms). 0 is no limit.</summary>
/// <remarks>If the server does not answer for that time, the call ends with an error and the connection is marked
/// broken (<c>LumiPgsql_IsBroken</c>).</remarks>
function LumiPgsql_SetCommandTimeout(ADB: HPgDB; ATimeoutMs: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Returns 1 if the connection was discarded for no answer. Such a connection cannot be used except to
/// close it.</summary>
function LumiPgsql_IsBroken(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Returns the PostgreSQL server version string stored when the connection was opened.</summary>
function LumiPgsql_ServerVersion(ADB: HPgDB): PWideChar; stdcall; external PgSQLDll delayed;

{ ---- Query Execution ---- }

/// <summary>Executes SQL synchronously, stores the affected row count and discards the result set.</summary>
function LumiPgsql_Execute(ADB: HPgDB; ASQL: PWideChar): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Returns the affected row count last stored in the connection from SQL execution results.</summary>
function LumiPgsql_AffectedRows(ADB: HPgDB): Int64; stdcall; external PgSQLDll delayed;
/// <summary>Queries and returns lastval() of the work session. 0 if no sequence has been used or the transaction
/// is broken.</summary>
/// <remarks>Warning: if another sequence was used last in the same session, its value may be returned.</remarks>
function LumiPgsql_LastInsertId(ADB: HPgDB): Int64; stdcall; external PgSQLDll delayed;

{ ---- Prepared Statement ---- }

/// <summary>Stores in AOutStmt the statement handle to use for SQL execution.</summary>
/// <remarks>Warning: SQL without parameters is executed as soon as it is called. SQL in which $N was detected is
/// executed with the bound values at the first LumiPgsql_Step.</remarks>
function LumiPgsql_Prepare(ADB: HPgDB; ASQL: PWideChar; out AOutStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Reads the next result row and makes it the current row.</summary>
/// <returns>LumiPgsql_ROW if a row is read, LumiPgsql_DONE if the result has ended, LumiPgsql_ERROR if execution
/// fails.</returns>
function LumiPgsql_Step(AStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Consumes the remaining results and releases the statement handle and result buffers.</summary>
function LumiPgsql_Finalize(AStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Invalidates the current row and lets a statement with parameters be executed again at the next
/// LumiPgsql_Step.</summary>
/// <remarks>Warning: for a statement without parameters, the cursor does not go back to the start even if
/// LumiPgsql_OK is returned.</remarks>
function LumiPgsql_Reset(AStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;

{ ---- Column Info ---- }

/// <summary>Returns the number of result columns stored in the statement.</summary>
/// <remarks>Column information of a statement with parameters is filled in after the result is received at the
/// first LumiPgsql_Step.</remarks>
function LumiPgsql_ColumnCount(AStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Returns the name of the column at 0-based position ACol in the result set.</summary>
function LumiPgsql_ColumnName(AStmt: HPgStmt; ACol: Integer): PWideChar; stdcall; external PgSQLDll delayed;
/// <summary>Returns the SCPG type code of the value at 0-based position ACol in the current row.</summary>
/// <returns>LumiPgsql_NULL if the value is NULL or the current row or column is not valid.</returns>
function LumiPgsql_ColumnType(AStmt: HPgStmt; ACol: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Converts the result column type OID at 0-based position ACol into the wrapper's type name and returns
/// it.</summary>
function LumiPgsql_ColumnDeclType(AStmt: HPgStmt; ACol: Integer): PWideChar; stdcall; external PgSQLDll delayed;
/// <summary>Converts the value at position ACol in the current row to a 64-bit integer. The column index is
/// 0-based.</summary>
/// <returns>0 if the current row or column is not valid or the value is NULL.</returns>
function LumiPgsql_ColumnInt64(AStmt: HPgStmt; ACol: Integer): Int64; stdcall; external PgSQLDll delayed;
/// <summary>Converts the value at position ACol in the current row to a double-precision real. The column index is
/// 0-based.</summary>
/// <returns>0 if the current row or column is not valid or the value is NULL.</returns>
function LumiPgsql_ColumnDouble(AStmt: HPgStmt; ACol: Integer): Double; stdcall; external PgSQLDll delayed;
/// <summary>Returns the value at position ACol in the current row as a UTF-16 string pointer. The column index is
/// 0-based.</summary>
/// <returns>nil if the current row or column is not valid or the value is NULL.</returns>
/// <remarks>The returned string is in the statement's internal buffer, so copy it before reading the next
/// row.</remarks>
function LumiPgsql_ColumnText(AStmt: HPgStmt; ACol: Integer): PWideChar; stdcall; external PgSQLDll delayed;
/// <summary>Returns a pointer to the bytea data decoded at position ACol in the current row. The column index is
/// 0-based.</summary>
/// <remarks>Check the data length with LumiPgsql_ColumnBytes and copy it before reading the next row.</remarks>
function LumiPgsql_ColumnBlob(AStmt: HPgStmt; ACol: Integer): Pointer; stdcall; external PgSQLDll delayed;
/// <summary>Returns the number of bytes of the bytea data decoded at position ACol in the current row. The column
/// index is 0-based.</summary>
function LumiPgsql_ColumnBytes(AStmt: HPgStmt; ACol: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Returns 1 if the value at position ACol in the current row is SQL NULL, 0 if there is a value. The
/// column index is 0-based.</summary>
/// <returns>Returns 1 also if the current row or column is not valid.</returns>
function LumiPgsql_ColumnIsNull(AStmt: HPgStmt; ACol: Integer): Integer; stdcall; external PgSQLDll delayed;

{ ---- Parameter Binding ---- }

/// <summary>Returns the largest $N number detected in the SQL as the number of binding slots.</summary>
function LumiPgsql_BindParamCount(AStmt: HPgStmt): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Stores a 64-bit integer as a decimal string in the 1-based parameter AIdx.</summary>
/// <remarks>Warning: if there are no parameters or AIdx is out of range, the value is not stored and LumiPgsql_OK
/// is returned.</remarks>
function LumiPgsql_BindInt64(AStmt: HPgStmt; AIdx: Integer; AValue: Int64): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Stores a double-precision real as a string in the 1-based parameter AIdx.</summary>
/// <remarks>Warning: if there are no parameters or AIdx is out of range, the value is not stored and LumiPgsql_OK
/// is returned.</remarks>
function LumiPgsql_BindDouble(AStmt: HPgStmt; AIdx: Integer; AValue: Double): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Stores decimal text (the decimal point is a period) as numeric type in the 1-based parameter
/// AIdx.</summary>
/// <remarks>Warning: if there are no parameters or AIdx is out of range, the value is not stored and LumiPgsql_OK
/// is returned.</remarks>
function LumiPgsql_BindNumeric(AStmt: HPgStmt; AIdx: Integer; AText: PWideChar): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Asks what type (OID) the server sees for the statement's parameters. Only prepares, does not
/// execute.</summary>
/// <remarks>ATypes is the types we set (0 lets the server infer), AOutTypes is the answer, both with ACount
/// slots. If the server rejects the statement,
///   LumiPgsql_ERROR (error text and SQLSTATE); if it is in a state where it cannot ask, LumiPgsql_MISUSE. The
///   transaction is not broken.</remarks>
function LumiPgsql_DescribeParams(ADB: HPgDB; ASQL: PWideChar; ATypes: PInteger; ACount: Integer; AOutTypes: PInteger): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Stores a UTF-16 input as a UTF-8 string in the 1-based parameter AIdx.</summary>
/// <remarks>Warning: nil is stored as an empty string. If there are no parameters or AIdx is out of range, the
/// value is not stored and LumiPgsql_OK is returned.</remarks>
function LumiPgsql_BindText(AStmt: HPgStmt; AIdx: Integer; AValue: PWideChar): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Copies ASize bytes from AData and stores them as a binary value in the 1-based parameter
/// AIdx.</summary>
/// <remarks>Warning: if there are no parameters or AIdx is out of range, the value is not stored and LumiPgsql_OK
/// is returned.</remarks>
function LumiPgsql_BindBlob(AStmt: HPgStmt; AIdx: Integer; AData: Pointer; ASize: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Assigns SQL NULL to the 1-based parameter AIdx.</summary>
/// <remarks>Warning: if there are no parameters or AIdx is out of range, the value is not stored and LumiPgsql_OK
/// is returned.</remarks>
function LumiPgsql_BindNull(AStmt: HPgStmt; AIdx: Integer): Integer; stdcall; external PgSQLDll delayed;

{ ---- Transaction ---- }

/// <summary>Executes BEGIN on the work connection to start a transaction.</summary>
function LumiPgsql_Begin(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Executes COMMIT on the work connection to commit the transaction.</summary>
function LumiPgsql_Commit(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Executes ROLLBACK on the work connection to roll back the transaction.</summary>
function LumiPgsql_Rollback(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Returns 0 if the wrapper has recorded that a transaction is in progress, otherwise 1.</summary>
/// <remarks>Warning: if transactions are controlled directly with SQL, the wrapper's record and the server state
/// may diverge.</remarks>
function LumiPgsql_IsAutoCommit(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>The transaction state (PG_TRANSACTION_*) the server told in its last answer. Does not go to the
/// server, and knows about a BEGIN sent directly too.</summary>
function LumiPgsql_TransactionStatus(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;

{ ---- Interrupt ---- }

/// <summary>Asks the server to cancel the query running on the work connection.</summary>
function LumiPgsql_Cancel(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;

{ ---- Server-side notices (NOTICE / WARNING / RAISE NOTICE) ----
  Active after building the DLL. Calling an unbuilt DLL raises EExternalException — the caller uses try/except. }
/// <summary>Returns the number of server notice and warning messages accumulated in the connection.</summary>
function LumiPgsql_GetNoticeCount(ADB: HPgDB): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Writes the accumulated server messages joined by line breaks into ABuf, and empties them if writing
/// succeeds.</summary>
/// <param name="ABufLen">Buffer capacity including the null character (UTF-16 code units).</param>
/// <returns>The written length (excluding null), 0 if there are no messages, or the negative of the required
/// length (including null) if there is no buffer or it is too small.</returns>
function LumiPgsql_DrainNotices(ADB: HPgDB; ABuf: PWideChar; ABufLen: Integer): Integer; stdcall; external PgSQLDll delayed;

{ ---- Bulk COPY FROM STDIN —— 10~50× acceleration over multi-VALUES INSERT.
  Usage: Begin('COPY t FROM STDIN ...') → Data(ptr, len) repeatedly → End(nil or err). }
/// <summary>Executes a COPY FROM STDIN command to prepare for sending data to the server.</summary>
function LumiPgsql_CopyBegin(ADB: HPgDB; ASQL: PWideChar): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Sends the ALen bytes pointed to by AData to the COPY FROM STDIN in progress.</summary>
/// <returns>LumiPgsql_BUSY if a retry is needed until it can send.</returns>
function LumiPgsql_CopyData(ADB: HPgDB; AData: PAnsiChar; ALen: Integer): Integer; stdcall; external PgSQLDll delayed;
/// <summary>Ends COPY FROM STDIN and checks the server's final result.</summary>
/// <param name="AErrorMsg">Message to pass to the server when aborting due to an error. If nil or an empty
/// string, requests a normal end.</param>
function LumiPgsql_CopyEnd(ADB: HPgDB; AErrorMsg: PWideChar): Integer; stdcall; external PgSQLDll delayed;

implementation

uses
  System.DllLoader;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(SCDllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);

end.
