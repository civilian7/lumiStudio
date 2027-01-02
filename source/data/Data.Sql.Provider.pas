/// <summary>
///   Database provider abstraction. A generic interface that does not depend on the DB engine.
/// </summary>
unit Data.Sql.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,
  Data.DB,
  Data.Sql.QueryResult;
{$ENDREGION}

resourcestring
  SMetaUnread = '데이터베이스의 목록을 끝까지 읽지 못했습니다: %s';
  SMetaTableUnread = '"%s" 의 정보를 끝까지 읽지 못했습니다: %s';
  SMetaNoAnswer = '드라이버의 답이 없습니다';
  SNoRowCondition = '"%s" 에 행 하나를 가리키는 열(기본 키나 NOT NULL 고유 색인)이 없어 %s 문을 만들지 않습니다';

const
  /// <summary>
  ///   Default buffer size of the DLL metadata API (64KB)
  /// </summary>
  META_BUF_SIZE = 65536;
  /// <summary>
  ///   Large buffer size of the DLL metadata API (128KB, GetTableInfo etc.)
  /// </summary>
  META_BUF_LARGE = 131072;

type
  /// <summary>
  ///   Color that distinguishes a connection on screen. It has the same values as <c>TColor</c> and they are
  ///   assignable to each other.
  /// </summary>
  /// <remarks>
  ///   Warning: this unit does not take screen types. If <c>Vcl.Graphics</c> is put into the interface
  ///   <c>uses</c> to use <c>TColor</c>, everything that depends on this unit (dialect, DDL
  ///   builder, connection) drags in the VCL, and even applications running as console or service link GDI.
  ///   The values stay <c>TColor</c>-compatible, so design-time
  ///   code assigns them as is without a cast.
  /// </remarks>
  TDBColor = Integer;

  /// <summary>
  ///   DLL metadata function callback (without table name: GetTables etc.)
  /// </summary>
  TMetaFunc = function(AHandle: Pointer; ABuf: PWideChar; ABufSize: Integer): Integer; stdcall;
  /// <summary>
  ///   DLL metadata function callback (with table name: GetColumns etc.)
  /// </summary>
  TMetaTableFunc = function(AHandle: Pointer; ATable: PWideChar; ABuf: PWideChar; ABufSize: Integer): Integer; stdcall;

/// <summary>Makes an exception that says a list such as tables or columns could not be read or stopped while being
/// read.</summary>
/// <param name="AMessage">Error of the server or driver. If empty, writes that there was no answer.</param>
/// <param name="ATable">Table asked about. If empty, it is not written.</param>
function MetaError(const AMessage: string; const ATable: string = ''): EDatabaseError;
/// <summary>The list given by <c>CallMetaAPI</c>. The caller frees it.</summary>
/// <exception cref="EDatabaseError">When the answer is not a list. An empty list comes out only when there really
/// is none.</exception>
function MetaList(const AJSON: string): TJsonArray;
/// <summary>Information on one table given by <c>CallMetaAPI</c>. The caller frees it.</summary>
/// <exception cref="EDatabaseError">When the answer is not an object.</exception>
function MetaObject(const AJSON: string): TJsonObject;

/// <summary>
///   Calls a DLL metadata API and returns a JSON string.
/// </summary>
/// <exception cref="EDatabaseError">When the list could not be read to the end.</exception>
function CallMetaAPI(AHandle: Pointer; AFunc: TMetaFunc; ABufSize: Integer = META_BUF_SIZE): string; overload;
/// <summary>
///   Calls a DLL metadata API and returns a JSON string (with a table).
/// </summary>
/// <exception cref="EDatabaseError">When the list could not be read to the end.</exception>
function CallMetaAPI(AHandle: Pointer; AFunc: TMetaTableFunc; const ATable: string; ABufSize: Integer = META_BUF_SIZE): string; overload;

type
  { ---- record types ---- }

  /// <summary>Table or view name and a kind that distinguishes ordinary tables, views, materialized views and
/// partitioned tables.</summary>
  TNavTableInfo = record
    Name: string;
    SchemaName: string; // SQL Server and ODBC only: tables of all schemas come out. Other DBs give only the current schema, so it is empty
    TableType: string;  // 'table' / 'view' / 'mview' (materialized view) / 'partitioned'
  end;

  /// <summary>Column metadata for schema browsing. Holds type, default value, key, nullability etc.</summary>
  TNavColumnInfo = record
    AutoIncrement: Boolean;
    DefaultValue: string;
    FKColumn: string;
    FKTable: string;
    Generated: Integer; // 0=ordinary, 2=STORED, 3=VIRTUAL
    HasDefault: Boolean;
    Name: string;
    ColType: string;
    NotNull: Boolean;
    PK: Integer;
    PKDeferrable: Boolean; // Primary key duplication may be checked only at commit: during a transaction two rows may have the same key
  end;

  /// <summary>Index name, list of member column names, whether it is a unique index.</summary>
  TNavIndexInfo = record
    Name: string;
    Columns: TArray<string>;
    IsUnique: Boolean;
    IsPartial: Boolean;   // Even if unique, Columns cannot identify a row for: an index with WHERE, an index using an expression, a disabled index, a unique constraint checked only at commit (DEFERRABLE)
  end;

  /// <summary>Holds the name of a trigger attached to a table.</summary>
  TNavTriggerInfo = record
    Name: string;
  end;

  /// <summary>A pair of a name and string value displaying an engine setting or server information.</summary>
  TNavPropertyInfo = record
    Name: string;
    Value: string;
  end;

  /// <summary>Sequence name, reported current value, increment.</summary>
  TNavSequenceInfo = record
    Name: string;
    CurrentValue: Int64;
    Increment: Int64;
  end;

  /// <summary>Stored function or procedure name, kind, return type and implementation language.</summary>
  TNavRoutineInfo = record
    Name: string;
    RoutineType: string;  // 'FUNCTION' or 'PROCEDURE'
    ReturnType: string;
    Language: string;      // PG: plpgsql etc.
  end;

  /// <summary>Foreign key source columns, referenced table and columns, and the behavior on update and
/// delete.</summary>
  TNavForeignKeyInfo = record
    FromColumn: string;
    ToTable: string;
    ToColumn: string;
    OnUpdate: string;
    OnDelete: string;
  end;

  /// <summary>
  ///   Unified column detail information (for the Structure tab)
  /// </summary>
  TNavColumnDetail = record
    Cid: Integer;
    Name: string;
    ColType: string;
    PK: Integer;
    NotNull: Boolean;
    IsUnique: Boolean;
    DefaultValue: string;
    HasDefault: Boolean;
    FKTable: string;
    FKColumn: string;
    FKOnUpdate: string;
    FKOnDelete: string;
    CheckExpr: string;
    Collation: string;
    Generated: Integer;  // 0=normal, 2=stored, 3=virtual
  end;

  /// <summary>
  ///   Unified table detail information (for the Structure tab)
  /// </summary>
  TNavTableDetail = record
    Name: string;
    WithoutRowId: Boolean;
    IsStrict: Boolean;
    Columns: TArray<TNavColumnDetail>;
    TableChecks: TArray<string>;
  end;

  { ---- query results (generic) ---- }

  /// <summary>
  ///   Query result column type (DB-independent)
  /// </summary>
  TColumnKind = (
    ckText,
    ckInteger,
    ckFloat,
    ckBlob,
    ckNull,
    ckBoolean,
    ckDate
  );

  /// <summary>
  ///   Parameter type — on Connection binding, dispatches per Kind to the appropriate
  ///   LumiSqlite_BindText / BindInt / BindDouble / BindBlob / BindNull.
  /// </summary>
  TParamKind = (
    pkText,      // default — the Value string as is
    pkInteger,   // IntValue
    pkFloat,     // FloatValue
    pkBoolean,   // stored as IntValue (0/1)
    pkDateTime,  // DateValue (ISO format per Provider, or native)
    pkBlob,      // BlobData binary
    pkNull       // explicit NULL — distinguished from an empty string
  );

  /// <summary>Parameter direction — pdOut/pdInOut are for retrieving Oracle RETURNING / PL-SQL OUT.</summary>
  TParamDirection = (
    pdIn,     // input only (default)
    pdOut,    // output only
    pdInOut   // input/output
  );

  /// <summary>
  ///   Query parameter value. Value(string) is backward-compat — new code is advised to state Kind
  ///   with the FromBlob/FromInt/FromDateTime/FromNull helpers.
  /// </summary>
  TParamValue = record
    Name: string;
    Value: string;     // pkText or fallback representation
    Kind: TParamKind;
    IntValue: Int64;   // pkInteger / pkBoolean
    FloatValue: Double;// pkFloat
    IsDecimal: Boolean; // pkFloat where Value is the decimal text as is ('.' separator) — the driver sends this text instead of the Double
    DateValue: TDateTime; // pkDateTime
    BlobData: TBytes;  // pkBlob
    Direction: TParamDirection;  // default pdIn (Default initialization)
    IsNull: Boolean;   // whether the OUT retrieval result is NULL

    /// <summary>Creates an input parameter with a name, holding a string as is.</summary>
    class function FromText(const AName, AValue: string): TParamValue; static;
    /// <summary>Creates a named 64-bit integer input parameter and also stores its string representation.</summary>
    class function FromInt(const AName: string; AValue: Int64): TParamValue; static;
    /// <summary>Creates a named double-precision real input parameter and also stores text with all digits written
/// (the decimal point is <c>.</c>).</summary>
    class function FromFloat(const AName: string; AValue: Double): TParamValue; static;
    /// <summary>Creates a money input parameter. Kind is pkFloat and the decimals remain exact in Value.</summary>
    class function FromCurrency(const AName: string; const AValue: Currency): TParamValue; static;
    /// <summary>Creates an input parameter holding decimal text ('.' separator, no exponent). Kind is
/// pkFloat.</summary>
    /// <exception cref="EConvertError">When it is not a number.</exception>
    class function FromDecimal(const AName, AText: string): TParamValue; static;
    /// <summary>Creates a named input parameter holding true and false as 1 and 0.</summary>
    class function FromBool(const AName: string; AValue: Boolean): TParamValue; static;
    /// <summary>Creates a named input parameter holding a date and time value and also stores a string representation
/// to the second.</summary>
    class function FromDateTime(const AName: string; AValue: TDateTime): TParamValue; static;
    /// <summary>Creates a named BLOB input parameter holding a byte array.</summary>
    class function FromBlob(const AName: string; const AData: TBytes): TParamValue; static;
    /// <summary>Creates a named input parameter to be bound as SQL NULL.</summary>
    class function FromNull(const AName: string): TParamValue; static;
    /// <summary>Declares an OUT parameter. Creates a placeholder for retrieving Oracle RETURNING / PL-SQL
/// OUT.</summary>
    /// <param name="AName">Parameter name</param>
    /// <param name="AKind">Type of the value to retrieve</param>
    /// <returns>TParamValue initialized with Direction=pdOut and the given Kind</returns>
    class function FromOut(const AName: string; AKind: TParamKind): TParamValue; static;
    /// <summary>The text of a pkFloat value. Money and decimals are the digits as written, reals are text that reads
/// back as the same value (the decimal point is <c>.</c>).</summary>
    function NumberText: string;
  end;

  /// <summary>Request for a feature the dialect does not support (e.g. an OUT parameter on a non-Oracle
/// dialect).</summary>
  ENotSupported = class(EDatabaseError);

  /// <summary>
  ///   Generic query result
  /// </summary>
  IQueryResult = interface
    ['{C3D4E5F6-A7B8-9012-CDEF-123456789012}']
    /// <summary>Returns the number of columns defined in the query result.</summary>
    function GetColumnCount: Integer;
    /// <summary>Returns the name of a result column by 0-based index.</summary>
    function GetColumnName(AIndex: Integer): string;
    /// <summary>Returns the common type of a result column by 0-based index.</summary>
    function GetColumnKind(AIndex: Integer): TColumnKind;
    /// <summary>Returns the number of data rows held in the query result.</summary>
    function GetRowCount: Integer;
    /// <summary>Returns the string value of a result cell by 0-based column and row index.</summary>
    function GetCell(ACol, ARow: Integer): string;
    /// <summary>Indicates whether the execution result is a result set returning rows.</summary>
    function GetIsSelect: Boolean;
    /// <summary>Returns the number of rows affected by SQL execution.</summary>
    function GetChanges: Int64;
    /// <summary>Returns the time taken by query execution in milliseconds.</summary>
    function GetElapsedMs: Double;
    /// <summary>Returns the error message recorded during SQL execution.</summary>
    function GetErrorMessage: string;
    /// <summary>Returns the DB engine's numeric error code. 0 if not set.</summary>
    function GetErrorCode: Integer;
    /// <summary>Returns the 5-character SQLSTATE error code. An empty string if not set.</summary>
    function GetSqlState: string;
    /// <summary>Returns the error line number in the SQL body. The first line is 1, 0 if the position is
/// unknown.</summary>
    function GetErrorLine: Integer;
    /// <summary>Returns the position within the line where the error occurred. The first column is 1, 0 if the
/// position is unknown.</summary>
    function GetErrorColumn: Integer;
    /// <summary>Returns whether SQL execution succeeded.</summary>
    function GetSuccess: Boolean;

    /// <summary>Number of columns defined in the query result.</summary>
    property ColumnCount: Integer read GetColumnCount;
    /// <summary>Number of data rows held in the query result.</summary>
    property RowCount: Integer read GetRowCount;
    /// <summary>Value indicating whether the SQL execution result is a result set.</summary>
    property IsSelect: Boolean read GetIsSelect;
    /// <summary>Number of rows affected by SQL execution.</summary>
    property Changes: Int64 read GetChanges;
    /// <summary>Time taken by query execution (milliseconds).</summary>
    property ElapsedMs: Double read GetElapsedMs;
    /// <summary>Error message recorded during SQL execution.</summary>
    property ErrorMessage: string read GetErrorMessage;
    /// <summary>
    ///   Vendor-specific numeric error code — SQLite extended_errcode, MySQL errno,
    ///   PG unused because it has XSQLSTATE, MSSQL/ODBC SQL_DIAG_NATIVE, Oracle ORA-NNNNN.
    ///   0 if not set.
    /// </summary>
    property ErrorCode: Integer read GetErrorCode;
    /// <summary>
    ///   SQLSTATE 5-character code — the PG/MSSQL/ODBC standard. An empty string for other dialects.
    /// </summary>
    property SqlState: string read GetSqlState;
    /// <summary>
    ///   Error line within the SQL body (1-based). 0 if unknown.
    /// </summary>
    property ErrorLine: Integer read GetErrorLine;
    /// <summary>
    ///   Error column within the SQL body (1-based). 0 if unknown.
    /// </summary>
    property ErrorColumn: Integer read GetErrorColumn;
    /// <summary>Whether SQL execution succeeded.</summary>
    property Success: Boolean read GetSuccess;
  end;

  /// <summary>
  ///   Common base of IQueryResult implementations. The 5 DB engines inherit it.
  /// </summary>
  TBaseQueryResult = class(TInterfacedObject, IQueryResult)
  protected
    FChanges: Int64;
    FColumns: TArray<string>;
    FColumnKinds: TArray<TColumnKind>;
    FElapsedMs: Double;
    FErrorMessage: string;
    FErrorCode: Integer;
    FSqlState: string;
    FErrorLine: Integer;
    FErrorColumn: Integer;
    FIsSelect: Boolean;
    FRows: TList<TArray<string>>;
    FSuccess: Boolean;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Gets the string from a column of the given 0-based row. An empty string if the row or column is out of
/// range.</summary>
    function GetCell(ACol, ARow: Integer): string;
    /// <summary>Returns the affected row count stored in the result.</summary>
    function GetChanges: Int64;
    /// <summary>Returns the length of the stored array of result column names.</summary>
    function GetColumnCount: Integer;
    /// <summary>Gets the value at a 0-based index of the column type array. ckText if out of range.</summary>
    function GetColumnKind(AIndex: Integer): TColumnKind;
    /// <summary>Gets the value at a 0-based index of the column name array. An empty string if out of range.</summary>
    function GetColumnName(AIndex: Integer): string;
    /// <summary>Returns the execution time (milliseconds) stored in the result.</summary>
    function GetElapsedMs: Double;
    /// <summary>Returns the SQL execution error message stored in the result.</summary>
    function GetErrorMessage: string;
    /// <summary>Returns the DB engine's numeric error code stored in the result. 0 if not set.</summary>
    function GetErrorCode: Integer;
    /// <summary>Returns the 5-character SQLSTATE code stored in the result. An empty string if not set.</summary>
    function GetSqlState: string;
    /// <summary>Returns the SQL error line number stored in the result. The first line is 1, 0 if the position is
/// unknown.</summary>
    function GetErrorLine: Integer;
    /// <summary>Returns the position within the SQL error line stored in the result. The first column is 1, 0 if the
/// position is unknown.</summary>
    function GetErrorColumn: Integer;
    /// <summary>Returns whether the execution result was recorded as a result set.</summary>
    function GetIsSelect: Boolean;
    /// <summary>Returns the number of rows stored in the result's row list.</summary>
    function GetRowCount: Integer;
    /// <summary>Returns whether SQL execution success was recorded in the result.</summary>
    function GetSuccess: Boolean;

    /// <summary>Reads or sets the number of rows affected by SQL execution.</summary>
    property Changes: Int64 read FChanges write FChanges;
    /// <summary>Array of result column types listed in column order.</summary>
    property ColumnKinds: TArray<TColumnKind> read FColumnKinds write FColumnKinds;
    /// <summary>Array holding the result column names in order; the array length is the number of result
/// columns.</summary>
    property Columns: TArray<string> read FColumns write FColumns;
    /// <summary>Reads or sets the query execution time in milliseconds.</summary>
    property ElapsedMs: Double read FElapsedMs write FElapsedMs;
    /// <summary>Reads or sets the message of an error that occurred during SQL execution.</summary>
    property ErrorMessage: string read FErrorMessage write FErrorMessage;
    /// <summary>The DB engine's numeric error code. 0 if not set.</summary>
    property ErrorCode: Integer read FErrorCode write FErrorCode;
    /// <summary>5-character SQLSTATE error code. An empty string if not set.</summary>
    property SqlState: string read FSqlState write FSqlState;
    /// <summary>Line number in the SQL body where the error occurred. The first line is 1, 0 if the position is
/// unknown.</summary>
    property ErrorLine: Integer read FErrorLine write FErrorLine;
    /// <summary>Position within the line where the error occurred. The first column is 1, 0 if the position is
/// unknown.</summary>
    property ErrorColumn: Integer read FErrorColumn write FErrorColumn;
    /// <summary>Value recording whether SQL execution returned a result set.</summary>
    property IsSelect: Boolean read FIsSelect write FIsSelect;
    /// <summary>Row list owned by the result object. Each row is a string array in column order.</summary>
    property Rows: TList<TArray<string>> read FRows;
    /// <summary>Value recording whether SQL execution succeeded.</summary>
    property Success: Boolean read FSuccess write FSuccess;
  end;

  { ---- DDL options ---- }

  /// <summary>
  ///   DDL option kinds
  /// </summary>
  TDDLOptionKind = (dokCheckBox, dokCombo);

  /// <summary>
  ///   DDL option definition. Dynamically creates the option panel of the table/view designer.
  /// </summary>
  TDDLOption = record
    Key: string;              // internal identifier (e.g. 'without_rowid', 'engine')
    Caption: string;          // display text
    Kind: TDDLOptionKind;
    Items: TArray<string>;    // choices for dokCombo
    DefaultValue: string;     // default value (checkbox: '0'/'1', combo: value)
  end;

  /// <summary>
  ///   Table column definition (for DDL generation)
  /// </summary>
  TColumnDef = record
    Name: string;
    ColType: string;
    IsPK: Boolean;
    NotNull: Boolean;
    IsUnique: Boolean;
    DefaultValue: string;
    ForeignKey: string;     // 'table.column' form
    CheckExpr: string;
    // Used only in ALTER — the original name of a renamed column. If empty, the original column is found by Name.
    // Warning: if left empty, a rename is handled as 'delete + add' and the column's data is lost.
    OldName: string;
  end;

  { ---- SQL dialect ---- }

  /// <summary>
  ///   SQL dialect interface. Abstracts SQL syntax differences between DBs.
  /// </summary>
  ISQLDialect = interface
    ['{D4E5F6A7-B8C9-0123-DEFA-234567890123}']
    /// <summary>
    ///   Quotes an identifier (table name, column name).
    /// </summary>
    function QuoteIdentifier(const AName: string): string;
    /// <summary>
    ///   Quotes a string value literal into SQL-safe form. Single quotes are escaped by doubling, and
    ///   if the dialect treats backslash as an escape character (MySQL default mode etc.), backslashes are
    ///   escaped too. When inserting a literal directly into an SQL statement (a path that does not use parameter
    ///   binding), it must go through this function to prevent injection and broken syntax.
    /// </summary>
    function QuoteLiteral(const AValue: string): string;
    /// <summary>
    ///   Returns SQL with LIMIT/TOP applied to a SELECT.
    /// </summary>
    function BuildSelectLimit(const ASQL: string; ALimit: Integer): string;
    /// <summary>
    ///   Applies paging (LIMIT+OFFSET / OFFSET FETCH) to a SELECT.
    /// </summary>
    /// <param name="ALimit">
    ///   Number of rows (-1 means no limit, only OFFSET is applied)
    /// </param>
    /// <param name="AOffset">
    ///   Number of rows to skip
    /// </param>
    function BuildSelectPage(const ASQL: string; ALimit, AOffset: Integer): string;
    /// <summary>
    ///   Returns a parameter placeholder. (?, :name, $1, @name)
    /// </summary>
    function ParamPlaceholder(AIndex: Integer): string;
    /// <summary>
    ///   Dialect name (sqlite, mysql, postgresql, mssql etc.)
    /// </summary>
    function GetDialectName: string;
    /// <summary>
    ///   AUTOINCREMENT syntax
    /// </summary>
    function AutoIncrementSQL: string;
    /// <summary>
    ///   Current date/time function
    /// </summary>
    function CurrentTimestampSQL: string;
    /// <summary>
    ///   EXPLAIN syntax prefix
    /// </summary>
    function ExplainPrefix: string;
    /// <summary>
    ///   SQL that queries the auto-increment key (AUTO_INCREMENT/IDENTITY etc.) generated by the previous INSERT.
    ///   Execute this SQL right after INSERT on the same connection/session to retrieve the generated key.
    /// </summary>
    /// <returns>SQL that queries the generated key. If an empty string, this dialect does not support a
    ///   session-wide query (e.g. Oracle — needs the RETURNING clause approach), and the caller must skip
    ///   retrieval.</returns>
    function LastInsertIdSQL: string;
    /// <summary>Assembles the RETURNING clause for retrieving the generated key, to append to an INSERT statement.
    ///   Oracle gives ' RETURNING "key" INTO :ret_key' (OUT parameter), PostgreSQL ' RETURNING "key"' (result
    ///   row), unsupported dialects an empty string.</summary>
    /// <param name="ATable">Target table (unused by some dialects)</param>
    /// <param name="AKeyCol">Name of the generated key column to retrieve</param>
    /// <returns>RETURNING clause (with leading space) or an empty string</returns>
    function BuildInsertReturning(const ATable, AKeyCol: string): string;

    { ---- DDL designer support ---- }

    /// <summary>
    ///   Column type list (for dropdown)
    /// </summary>
    function GetColumnTypes: TArray<string>;
    /// <summary>
    ///   List of table creation options
    /// </summary>
    function GetTableOptions: TArray<TDDLOption>;
    /// <summary>
    ///   List of view creation options
    /// </summary>
    function GetViewOptions: TArray<TDDLOption>;
    /// <summary>
    ///   List of trigger creation options (including timing/event/FOR EACH etc.)
    /// </summary>
    function GetTriggerOptions: TArray<TDDLOption>;
    /// <summary>
    ///   List of sequence creation options
    /// </summary>
    function GetSequenceOptions: TArray<TDDLOption>;

    /// <summary>Dialect identifier that distinguishes SQL syntax (sqlite, postgresql etc.).</summary>
    property DialectName: string read GetDialectName;
  end;

  { ---- database connection ---- }

  /// <summary>
  ///   Abstract interface for bulk COPY (mass insert) support. Implemented by supporting providers (e.g.
  ///   PostgreSQL COPY); the caller detects it with Supports(AConn, IBulkCopy) and runs a session
  ///   (Begin → AddRow* → End). If unsupported, Supports fails → the caller falls back to multi-VALUES. Offers
  ///   mass insert without exposing a provider's concrete API.
  /// </summary>
  IBulkCopy = interface
    ['{C7D8E9F0-1A2B-3C4D-5E6F-708192A3B4C5}']
    /// <summary>Starts a bulk session. AColumnList=target column list ([] brackets allowed). False=failed to start
/// (fallback possible).</summary>
    function  BulkBegin(const ATableName, AColumnList: string): Boolean;
    /// <summary>Adds one row (value '' = NULL). Raises on failure.</summary>
    procedure BulkAddRow(const AValues: TArray<string>);
    /// <summary>Ends the session and flushes. Raises on failure.</summary>
    procedure BulkEnd;
    /// <summary>Aborts and cleans up the COPY session in progress. No-op if not started (or already ended/aborted) —
    ///   safe for the caller to call unconditionally in the exception path.</summary>
    procedure BulkAbort;
    /// <summary>True after BulkBegin succeeds. If True, no fallback (risk of duplicate insert).</summary>
    function  BulkStarted: Boolean;
  end;

  /// <summary>
  ///   Contract to notify the connection object when the database object disappears first — the provider calls it
  ///   right before releasing the database.
  /// </summary>
  /// <remarks>
  ///   Warning: if a connection is taken out inside an expression, as in <c>Provider.Connection.QueryStr(...)</c>,
  ///   the compiler's hidden temporary variable holds that connection until the end of the function. If the
  ///   provider is released meanwhile, the database is released first, and the connection released later touched
  ///   the already gone database (lock, native handle) (access violation). A connection after detaching does not
  ///   touch the database.
  /// </remarks>
  IDbDetachable = interface
    ['{6B1E2C4D-8A3F-4E57-9C21-D4F0A7B35E19}']
    /// <summary>Cleans up cursors and bulk copy and cuts the link to the database. Call while the database is still
/// alive.</summary>
    procedure DetachDatabase;
  end;

  /// <summary>Option interface of a connection (ODBC) where which DBMS it is is only known after
/// connecting.</summary>
  IDbmsName = interface
    ['{0F6B1A52-7C1E-4E0B-9B57-2D5C8E4A9F13}']
    /// <summary>Name of the DBMS reported by the driver: Oracle, PostgreSQL, Microsoft SQL Server, TEXT etc. Empty if
/// unknown.</summary>
    function DbmsName: string;
  end;

  /// <summary>Option interface of a connection that can return the rows an INSERT inserted as a result
/// (<c>INSERT … RETURNING column, …</c>).</summary>
  /// <remarks>Oracle receives them as OUT parameters rather than result rows, so it does not belong here.</remarks>
  IDbInsertReturning = interface
    ['{7E3C2B94-51D8-4A0F-8C66-0B9E4F21D7A3}']
    /// <summary>Whether this server knows <c>RETURNING</c>. MariaDB from 10.5, MySQL does not.</summary>
    function ReturnsInserted: Boolean;
  end;

  /// <summary>Option interface of a connection that executes statements judged by the number of changed rows (0
/// means the row is already gone).</summary>
  IDbChangeCount = interface
    ['{B5C1E1F2-3C0B-4B57-9A43-6D0B7C2E51A8}']
    /// <summary>Executes a statement and counts the changed rows without error. The caller frees it.</summary>
    /// <remarks>
    ///   With <c>SET NOCOUNT ON</c>, SQL Server does not report row counts, and with a trigger it reports the
    ///   trigger's row count first. So <c>@@ROWCOUNT</c> is asked in the same request and put into <c>Changes</c>.
    ///   If it still cannot be known (a procedure with <c>SET NOCOUNT ON</c>), <c>ChangesUnknown</c> is True. The
    ///   rows the statement selected are discarded. Other engines are the same as ordinary execution.
    /// </remarks>
    /// <param name="ASQL">One INSERT, UPDATE, DELETE or MERGE, or a procedure call that does it.</param>
    /// <param name="AParams">Parameters. May be omitted.</param>
    function QueryCounted(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
  end;

  /// <summary>Option interface of a connection that executes statements needing no result rows
/// (TQuery.ExecSQL).</summary>
  IDbRowlessRun = interface
    ['{6E0C7A53-54B5-4E0B-8C1E-2F1B9D7A6C40}']
    /// <summary>Executes a statement to the end and returns only the number of changed rows. The caller frees
/// it.</summary>
    /// <remarks>
    ///   SQL Server reads and discards the rows the statement selected without storing them, and the command time
    ///   limit counts all the time spent reading them. Other engines are the same as ordinary execution
    ///   (<c>QueryResult</c>).
    /// </remarks>
    /// <param name="ASQL">Statement to execute. May be several.</param>
    /// <param name="AParams">Parameters. May be omitted.</param>
    function RunRowless(const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
  end;

  /// <summary>
  ///   Generic database connection interface.
  /// </summary>
  IDatabaseConnection = interface
    ['{E5F6A7B8-C9D0-1234-EFAB-345678901234}']
    /// <summary>Returns whether the database connection is open in this connection.</summary>
    function GetConnected: Boolean;
    /// <summary>Returns the database file path or connection URI used for the connection.</summary>
    function GetFilePath: string;

    /// <summary>
    ///   Executes SQL (DML/DDL without SELECT)
    /// </summary>
    procedure Execute(const ASQL: string);
    /// <summary>
    ///   Executes SELECT + returns the result
    /// </summary>
    function Query(const ASQL: string): IQueryResult;
    /// <summary>
    ///   Queries a single integer value (COUNT, MAX etc.)
    /// </summary>
    function QueryInt(const ASQL: string): Int64;
    /// <summary>
    ///   Queries a single string value. An empty string if there are no rows or it is NULL.
    /// </summary>
    /// <remarks>For questions that may fail, use <c>TConnectionCommon.TryQueryStr</c>.</remarks>
    /// <exception cref="EDatabaseError">If the statement fails.</exception>
    function QueryStr(const ASQL: string): string;

    /// <summary>
    ///   Executes SELECT + rich result (including BLOB/DeclType). The caller frees it.
    /// </summary>
    function QueryResult(const ASQL: string): TQueryResult; overload;
    /// <summary>
    ///   Executes a query with parameter binding. The caller frees it.
    /// </summary>
    function QueryResult(const ASQL: string;
      const AParams: TArray<TParamValue>): TQueryResult; overload;
    /// <summary>Executes SQL with parameters and returns with Direction=pdOut/pdInOut parameters filled with values
    ///   after execution. If there are no OUT parameters, it is the same as IN-only execution.</summary>
    /// <param name="ASQL">SQL to execute (may include a RETURNING clause)</param>
    /// <param name="AParams">IN/OUT parameters. pdOut/pdInOut elements are updated with values after
    /// execution.</param>
    /// <returns>Number of affected rows</returns>
    /// <exception cref="ENotSupported">If an OUT parameter is passed to a non-Oracle dialect</exception>
    function ExecuteBound(const ASQL: string; var AParams: TArray<TParamValue>): Int64;
    /// <summary>
    ///   Executes a query with a row limit. If HasMore=True, load more with FetchMore.
    /// </summary>
    function QueryResultPaged(const ASQL: string; AMaxRows: Integer): TQueryResult;
    /// <summary>
    ///   Gets the next page of the previous QueryResultPaged.
    /// </summary>
    function FetchMore(AMaxRows: Integer): TQueryResult;
    /// <summary>
    ///   Closes the open cursor.
    /// </summary>
    procedure CloseCursor;
    /// <summary>
    ///   Executes semicolon-separated SQL sequentially. The caller frees each result.
    /// </summary>
    function QueryMultiResult(const ASQL: string): TArray<TQueryResult>;

    /// <summary>
    ///   Interrupts the running query.
    /// </summary>
    procedure Interrupt;

    /// <summary>Starts a transaction that groups changes on the current connection.</summary>
    procedure BeginTransaction;
    /// <summary>Commits the changes of the current transaction and ends the transaction.</summary>
    procedure Commit;
    /// <summary>Cancels the uncommitted changes of the current transaction and ends the transaction.</summary>
    procedure Rollback;

    /// <summary>
    ///   Gets the information messages the server accumulated after execution and empties the buffer.
    ///   PG NOTICE / MySQL SHOW WARNINGS / Oracle DBMS_OUTPUT / MSSQL PRINT,RAISERROR(severity≤10).
    ///   Format: '&lt;severity&gt;TAB&lt;sqlstate&gt;TAB&lt;message&gt;' lines joined with '\n'.
    ///   Unsupported dialects (SQLite) give an empty string.
    /// </summary>
    function DrainServerMessages: string;

    /// <summary>
    ///   Creates a savepoint inside a transaction.
    ///   SQLite/MySQL/PG/Oracle issue the standard SAVEPOINT, MSSQL issues SAVE TRANSACTION
    ///   (the implementation handles it per dialect). Calling outside a transaction starts one automatically or
    ///   errors in some dialects.
    /// </summary>
    procedure BeginSavepoint(const AName: string);
    /// <summary>
    ///   Releases a savepoint (commits the changes up to that savepoint).
    ///   MSSQL/Oracle have no RELEASE syntax, so it is a no-op (released implicitly on commit).
    /// </summary>
    procedure ReleaseSavepoint(const AName: string);
    /// <summary>
    ///   Rolls back to a savepoint (cancels changes after that savepoint,
    ///   the savepoint itself is kept).
    /// </summary>
    procedure RollbackToSavepoint(const AName: string);

    /// <summary>Cleans up the open cursor and closes the database connection.</summary>
    procedure Close;

    /// <summary>
    ///   Reads part or all of the bytes of a BLOB column. For lazy loading of large BLOBs.
    ///   SQLite: true partial read with sqlite3_blob_open + read (memory-efficient).
    ///   PG/MSSQL/MySQL: cut on the DB side with SUBSTRING + WHERE pseudo-rowid and returned.
    ///   Oracle: reads only that piece with the row's LOB locator.
    ///   Unsupported dialects or an empty ARowKey string return an empty TBytes.
    ///   Interpreting the return value (guide for callers — C1)
    ///     - Length(Result) &gt; 0: normal chunk
    ///     - Length(Result) = 0: the value is now NULL, or past the end, or an unsupported dialect.
    ///       A piece that is empty or short when not at the end is an exception.
    ///     - Exception: ARowKey is not in this server's form, the row is gone (moved, deleted), it is not a BLOB
    ///       column, or the query failed.
    ///       SQLite attaches types to values, so for text it gives the stored bytes, and for a number it is an
    ///       exception. It is also an exception if the row disappears in the middle of reading in pieces — what was
    ///       read until then is not complete.
    ///       **A valid 0-byte BLOB does not enter this path** — entry into the query result's BlobList itself is
    ///       filtered by the `LBlobSize &gt; 0` guard. So the caller can safely treat an empty result as
    ///       "cannot be displayed".
    /// </summary>
    /// <param name="ATable">
    ///   Table name (without schema prefix)
    /// </param>
    /// <param name="AColumn">
    ///   BLOB column name
    /// </param>
    /// <param name="ARowKey">
    ///   SQLite rowid (integer string) / Oracle ROWID / PG ctid / MSSQL %%physloc%% (0x and 16 hex characters)
    ///   / MySQL primary key (only when it is a single integer or text column). Pass the result's
    ///   <c>TSqlBlobData.RowKey</c> as is.
    /// </param>
    /// <param name="AOffset">
    ///   Offset to start reading (0-based)
    /// </param>
    /// <param name="ASize">
    ///   Number of bytes to read (-1 = all)
    /// </param>
    function ReadBlobChunk(const ATable, AColumn, ARowKey: string; AOffset, ASize: Int64): TBytes;
    /// <summary>
    ///   Quickly queries the total size of a BLOB column. -1 if NULL or unsupported.
    ///   Raises if ARowKey is not in this server's form, the row is gone, or the query fails.
    /// </summary>
    function GetBlobSize(const ATable, AColumn, ARowKey: string): Int64;

    /// <summary>Value indicating whether the database connection is open.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>Database file path or URI of the connection target.</summary>
    property FilePath: string read GetFilePath;
  end;

  { ---- database provider ---- }

  /// <summary>
  ///   Database provider interface. Schema browsing + SQL generation + connection management.
  /// </summary>
  IDatabaseProvider = interface
    ['{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}']
    /// <summary>Returns the color used to distinguish the connection on screen.</summary>
    function  GetColor: TDBColor;
    /// <summary>Returns whether the connection of the database the provider uses is open.</summary>
    function  GetConnected: Boolean;
    /// <summary>Returns the connection interface used for query and transaction execution.</summary>
    function  GetConnection: IDatabaseConnection;
    /// <summary>Returns the dialect interface used for SQL generation and identifier quoting.</summary>
    function  GetDialect: ISQLDialect;
    function  GetDisplayName: string;
    /// <summary>Returns the file path or URI that represents the provider's connection.</summary>
    function  GetFilePath: string;
    /// <summary>Returns the name used to choose the icon for the DB engine on screen.</summary>
    function  GetIconName: string;
    /// <summary>Stores the color used to distinguish the connection on screen.</summary>
    procedure SetColor(AValue: TDBColor);

    { schema browsing }
    /// <summary>
    ///   Returns all tables/views (distinguished as 'table' / 'view' by TableType).
    ///   If you need them separated, use SCDbProviderHelper.FilterTables/FilterViews.
    /// </summary>
    /// <remarks>This and the lists below are empty if not connected, and raise <c>EDatabaseError</c> if reading
    /// fails.</remarks>
    function GetTables: TArray<TNavTableInfo>;
    /// <summary>Returns schema information such as column names, types, keys and default values of the given
/// table.</summary>
    /// <remarks>A name without a schema is a table in the connected user's default schema (on SQL Server, then
    /// dbo). On SQL Server and ODBC, a name that is not in the default schema but is in several other schemas is
    /// <c>EDatabaseError</c> (using <c>TDBProviderHelper.TableReference</c> distinguishes it). The other lists
    /// that take a table are the same.</remarks>
    function GetColumns(const ATable: string): TArray<TNavColumnInfo>;
    /// <summary>Returns the index names, member columns and uniqueness of the given table.</summary>
    /// <remarks>Columns are only the key columns (columns attached with INCLUDE are left out). On SQL Server,
    /// PostgreSQL and MySQL the primary key's index is omitted.</remarks>
    function GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
    /// <summary>Returns the list of names of triggers attached to the given table.</summary>
    function GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
    /// <summary>Returns the settings or server information the engine provides as a name/value list.</summary>
    function GetProperties: TArray<TNavPropertyInfo>;
    /// <summary>
    ///   Returns the sequence list. An empty array for unsupported DBs.
    /// </summary>
    function GetSequences: TArray<TNavSequenceInfo>;
    /// <summary>
    ///   Returns the function list. An empty array for unsupported DBs.
    /// </summary>
    function GetFunctions: TArray<TNavRoutineInfo>;
    /// <summary>
    ///   Returns the procedure list. An empty array for unsupported DBs.
    /// </summary>
    function GetProcedures: TArray<TNavRoutineInfo>;

    { SQL generation }
    /// <summary>Queries the total row count of the given table with COUNT(*).</summary>
    function GetRowCount(const ATable: string): Int64;
    /// <summary>Returns the definition SQL of the given table or view. An empty string if querying is unsupported or
/// it cannot be written as one statement.</summary>
    function GetDDL(const ATable: string): string;
    /// <summary>Generates a SELECT statement listing the table's columns. If ALimit is positive, limits the row count
/// according to the dialect.</summary>
    function GenerateSelect(const ATable: string; ALimit: Integer = 0): string;
    /// <summary>Generates a SELECT statement with column comments as aliases. If a comment is empty, the column name
/// is used as the alias.</summary>
    function GenerateSelectAlias(const ATable: string): string;
    /// <summary>Generates an INSERT statement using a named parameter for each column of the table.</summary>
    function GenerateInsert(const ATable: string): string;
    /// <summary>The columns that identify one row. The primary key, or otherwise a unique index whose columns are all
/// NOT NULL (the one with the fewest columns).</summary>
    /// <remarks>A DEFERRABLE primary key and unique constraint are not used. Before commit two rows may have the
    /// same value.</remarks>
    /// <returns>An empty array if there is neither (view, nonexistent table, table without key).</returns>
    function GetRowKeyNames(const ATable: string): TArray<string>;
    /// <summary>Generates an UPDATE statement that uses <see cref="GetRowKeyNames"/> as the WHERE condition and
/// updates the remaining columns.</summary>
    /// <remarks>Each call asks the server again for columns and keys (a few ms). Make the statement once and use
    /// it with parameters for many rows.</remarks>
    /// <exception cref="EDatabaseError">When there are no columns that identify a row. It does not make a WHERE
    /// clause from other columns instead.</exception>
    function GenerateUpdate(const ATable: string): string;
    /// <summary>Generates a DELETE statement that uses <see cref="GetRowKeyNames"/> as the WHERE condition.</summary>
    /// <remarks>Like <see cref="GenerateUpdate"/>, asks the server on every call.</remarks>
    /// <exception cref="EDatabaseError">When there are no columns that identify a row. It does not make a WHERE
    /// clause from other columns instead.</exception>
    function GenerateDelete(const ATable: string): string;
    /// <summary>Generates, according to the dialect, SQL that updates the existing row on a key conflict. An empty
/// string if unsupported.</summary>
    /// <remarks>Warning: without a primary key, some dialects generate only an INSERT statement.</remarks>
    function GenerateUpsert(const ATable: string): string;

    { schema details }
    /// <summary>Returns the column definitions, constraints and table options of the given table as structure
/// information.</summary>
    function GetTableDetail(const ATable: string): TNavTableDetail;
    /// <summary>Returns the column pairs by which the given table references another key, and the update and delete
/// behaviors.</summary>
    function GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;

    { comments }
    /// <summary>Returns the comment of the given table or column. An empty string if there is no comment or it is
/// unsupported.</summary>
    function GetComment(const AType, AName, ASubName: string): string;
    /// <summary>Saves the comment of the given table or column.</summary>
    /// <param name="AType">Target kind (table or column).</param>
    /// <param name="AName">Table name.</param>
    /// <param name="ASubName">Column name. An empty string for a table comment.</param>
    /// <remarks>Warning: the generic ODBC provider does not apply a comment save request.</remarks>
    procedure SetComment(const AType, AName, ASubName, AComment: string);
    /// <summary>Returns whether comments can be queried on the current connection. SQLite checks whether the storage
/// table exists.</summary>
    function HasCommentTable: Boolean;

    { utilities }
    /// <summary>Returns at most ALimit distinct values of a column (excluding NULL).</summary>
    /// <param name="ATable">Table name.</param>
    /// <param name="AColumn">Column name.</param>
    /// <param name="ALimit">Maximum number to return.</param>
    /// <param name="ASampleRows">
    ///   If 0 (default), computed exactly over the whole table. If positive, computed looking only at that many
    ///   rows from the front.
    /// </param>
    /// <returns>List of distinct values.</returns>
    /// <remarks>
    ///   Warning: for a column with fewer distinct values than ALimit, DISTINCT cannot fill the count and
    ///   scans to the end of the table — on a large table one column takes several seconds.
    ///   Where an approximation is enough, such as hints and previews, pass ASampleRows. The result is then
    ///   sample-based, with no guarantee that it is all the values.
    /// </remarks>
    function GetDistinctValues(const ATable, AColumn: string; ALimit: Integer = 10;
      ASampleRows: Integer = 0): TArray<string>;
    /// <summary>Closes the database connection the provider uses.</summary>
    procedure Close;

    /// <summary>
    ///   Returns HTML text to show in the navigator tooltip.
    /// </summary>
    function GetHintText: string;

    /// <summary>
    ///   Engine-specific extension command. An unsupported command returns an empty string.
    /// </summary>
    /// <param name="ACommand">
    ///   Command name (optimize, analyze, check_integrity, rekey, backup etc.)
    /// </param>
    /// <param name="AParams">
    ///   JSON parameters (an empty string if none)
    /// </param>
    /// <returns>
    ///   Result message ('ok' on success, the error message on error, an empty string if unsupported)
    /// </returns>
    function SendCommand(const ACommand: string; const AParams: string = ''): string;

    { read-only }
    /// <summary>Returns the read-only flag stored in the provider.</summary>
    function GetReadOnly: Boolean;
    /// <summary>Sets the provider's read-only flag.</summary>
    /// <remarks>Warning: this setting alone does not block write SQL on an open connection.</remarks>
    procedure SetReadOnly(AValue: Boolean);

    { properties }
    /// <summary>Display color that distinguishes the connection on screen.</summary>
    property Color: TDBColor read GetColor write SetColor;
    /// <summary>Value indicating whether the connection of the database the provider uses is open.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary>Connection interface used for SQL execution and transaction control.</summary>
    property Connection: IDatabaseConnection read GetConnection;
    /// <summary>Interface providing this provider's SQL syntax generation and identifier quoting rules.</summary>
    property Dialect: ISQLDialect read GetDialect;
    /// <summary>DB engine name to display on screen.</summary>
    property DisplayName: string read GetDisplayName;
    /// <summary>File path or connection URI of the database the provider uses.</summary>
    property FilePath: string read GetFilePath;
    /// <summary>Name used to find the DB engine icon on screen.</summary>
    property IconName: string read GetIconName;
    /// <summary>Read-only flag stored in the provider.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly;
  end;

  /// <summary>
  ///   DB provider factory interface
  /// </summary>
  IDatabaseProviderFactory = interface
    ['{B2C3D4E5-F6A7-8901-BCDE-F12345678901}']
    /// <summary>Opens a database with a file path or connection URI and creates a connected provider.</summary>
    /// <param name="AFilePath">Database file path or connection URI.</param>
    /// <param name="APassword">Optional password used by the engine implementation.</param>
    function CreateProvider(const AFilePath: string; const APassword: string = ''): IDatabaseProvider;
  end;

type
  /// <summary>
  ///   Database dialect constants + URI mapping. Used in the form TDialects.MySQL instead of hardcoding.
  /// </summary>
  TDialects = class
  public
    const SQLite     = 'sqlite';
    const MySQL      = 'mysql';
    const PostgreSQL = 'postgresql';
    const MSSQL      = 'mssql';
    const Oracle     = 'oracle';
    const ODBC       = 'odbc';

    /// <summary>
    ///   Extracts the dialect from the URI scheme.
    /// </summary>
    /// <param name="AURI">
    ///   Connection URI or file path
    /// </param>
    /// <returns>
    ///   Dialect string (sqlite/mysql/postgresql/mssql/oracle/odbc, or that of a driver registered with
    ///   RegisterDatabaseDriver); sqlite for a file path and for a scheme nobody registered
    /// </returns>
    class function FromURI(const AURI: string): string; static;

    /// <summary>
    ///   Returns the path with the scheme prefix removed from the URI (for SQLite).
    /// </summary>
    /// <param name="AURI">
    ///   sqlite:///path or a file path
    /// </param>
    /// <returns>
    ///   Actual path
    /// </returns>
    class function ExtractPath(const AURI: string): string; static;

    /// <summary>
    ///   Returns the URI scheme corresponding to the dialect.
    /// </summary>
    class function ToScheme(const ADialect: string): string; static;
  end;

const
  /// <summary>'No color'. The same value as <c>Vcl.Graphics.clNone</c> but without taking a screen unit.</summary>
  /// <remarks>
  ///   Warning: there is one reason this constant exists. Driver implementations used <c>Vcl.Graphics</c> because
  ///   of the single line <c>FColor := clNone;</c>, so all six driver packages
  ///   required <c>vcl</c>. The work of changing <see cref="TDBColor"/> to <c>Integer</c> to remove the screen
  ///   types from the interface (the comment of that declaration) was only half done on the implementation side.
  /// </remarks>
  DB_COLOR_NONE = TDBColor($1FFFFFFF);

  CDBColors: array[0..7] of TDBColor = (
    $CC7832, $2E8B57, $4169E1, $8B008B,
    $008080, $CD5C5C, $9370DB, $20B2AA
  );

/// <summary>
///   Converts SQL keywords according to the formatter setting (keywordCase).
/// </summary>
function FmtKeyword(const AKeyword: string): string;

/// <summary>
///   SELECT alias SQL generation helper — shared by 5 providers. Quotes and escapes both column aliases and
///   identifiers with ADialect.QuoteIdentifier.
/// </summary>
/// <param name="ADialect">
///   Dialect (quoting rules)
/// </param>
/// <param name="ATable">
///   Table name (unquoted original)
/// </param>
/// <param name="AColumnNames">
///   Column name array (unquoted originals)
/// </param>
/// <param name="AAliasResolver">
///   Column name → alias conversion (if an empty string, the column name is used)
/// </param>
function BuildSelectAliasSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames: TArray<string>; AAliasResolver: TFunc<string, string>): string;

/// <summary>
///   SELECT SQL generation helper — quotes columns/table + automatically applies LIMIT/TOP/FETCH per
///   dialect with Dialect.BuildSelectLimit.
/// </summary>
function BuildSelectSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames: TArray<string>; ALimit: Integer = 0): string;

/// <summary>
///   INSERT SQL generation helper — column names are quoted as identifiers, values are :name named parameters.
/// </summary>
function BuildInsertSQL(ADialect: ISQLDialect; const ATable: string;
  const AColumnNames: TArray<string>): string;

/// <summary>
///   UPDATE SQL generation helper — the columns that identify a row are excluded from SET and used as the WHERE
///   condition. EDatabaseError if there are none.
/// </summary>
function BuildUpdateSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames, APKColumnNames: TArray<string>): string;

/// <summary>
///   DELETE SQL generation helper — uses the columns that identify a row as the WHERE condition. EDatabaseError if
///   there are none.
/// </summary>
function BuildDeleteSQL(ADialect: ISQLDialect; const ATable: string; const AKeyColumnNames: TArray<string>): string;

type
  /// <summary>
  ///   Helper that splits the GetTables result of IDatabaseProvider into 'table'/'view'.
  ///   The caller filters without adding a method to the interface. TableType comparison is
  ///   case-insensitive.
  /// </summary>
  TDBProviderHelper = class
  public
    /// <summary>Name to use when passing a table given by <c>GetTables</c> to lists such as <c>GetColumns</c> and
/// <c>GetIndexes</c>.</summary>
    /// <returns><c>[schema].[table]</c> if there is a schema. It refers only to that table even if several schemas
    /// have the same name.</returns>
    class function TableReference(const ATable: TNavTableInfo): string; static;
    /// <summary>Returns, in input order, the items whose kind is table or empty. Case is ignored.</summary>
    class function FilterTables(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>; static;
    /// <summary>Returns, in input order, the items whose kind is view. Case is ignored.</summary>
    class function FilterViews(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>; static;
    /// <summary>Returns, in input order, the items whose kind is mview, materialized_view or matview. Case is
/// ignored.</summary>
    class function FilterMaterializedViews(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>; static;
    /// <summary>Returns, in input order, the items whose kind is partitioned. Case is ignored.</summary>
    class function FilterPartitionedTables(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>; static;
  end;

/// <summary>
///   Splits SQL statements at semicolons. Semicolons inside string literals are ignored.
/// </summary>
function SplitSQLStatements(const ASQL: string): TArray<string>;

/// <summary>
///   Checks whether an SQL statement is a data-changing (DML/DDL) statement.
/// </summary>
function IsDMLStatement(const ASQL: string): Boolean;

/// <summary>
///   Whether the connection URI query has <c>meta=1</c> — decides whether to open a separate metadata-only
///   connection.
/// </summary>
/// <remarks>
///   Warning: by default there is one connection. A connection pool holds one database object per item, so always
///   opening a metadata connection would use up the server connection limit first, at several times the pool
///   maximum. Only tools that must query metadata separately while running long queries turn it on.
/// </remarks>
function DbUriWantsMeta(const AURI: string): Boolean;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Drivers,
  System.DateUtils,
  System.Lang,
  System.Settings,
  System.Utils;
{$ENDREGION}

{ TParamValue }

class function TParamValue.FromText(const AName, AValue: string): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.Value := AValue;
  Result.Kind := pkText;
end;

class function TParamValue.FromInt(const AName: string; AValue: Int64): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.IntValue := AValue;
  Result.Value := IntToStr(AValue);
  Result.Kind := pkInteger;
end;

class function TParamValue.FromFloat(const AName: string; AValue: Double): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.FloatValue := AValue;
  Result.Value := Result.NumberText;
  Result.Kind := pkFloat;
end;

class function TParamValue.FromCurrency(const AName: string; const AValue: Currency): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.FloatValue := CurrToFloat(AValue);
  Result.Value := CurrToStr(AValue, TFormatSettings.Invariant);
  Result.Kind := pkFloat;
  Result.IsDecimal := True;
end;

class function TParamValue.FromDecimal(const AName, AText: string): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.FloatValue := StrToFloat(AText, TFormatSettings.Invariant);
  Result.Value := AText;
  Result.Kind := pkFloat;
  Result.IsDecimal := True;
end;

function TParamValue.NumberText: string;
begin
  Result := if IsDecimal then Value else FloatToStoredStr(FloatValue, TFormatSettings.Invariant);
end;

class function TParamValue.FromBool(const AName: string; AValue: Boolean): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  if AValue then
    Result.IntValue := 1
  else
    Result.IntValue := 0;
  Result.Value := Result.IntValue.ToString;
  Result.Kind := pkBoolean;
end;

class function TParamValue.FromDateTime(const AName: string; AValue: TDateTime): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.DateValue := AValue;
  // 주의: FormatDateTime 의 ':' 는 로캘 시각 구분자로 바뀐다('.' 로캘에서 '12.30.00' — SQLite 날짜 함수가 NULL).
  //   구분자는 따옴표로 박는다. 밀리초는 0 이 아닐 때만 붙인다 — 늘 붙이면 초 단위로 저장된 글자와 같지 않게 된다.
  Result.Value := FormatDateTime('yyyy"-"mm"-"dd" "hh":"nn":"ss', AValue);
  var LMs := MilliSecondOf(AValue);
  if LMs <> 0 then
    Result.Value := Result.Value + '.' + Format('%.3d', [LMs]);
  Result.Kind := pkDateTime;
end;

class function TParamValue.FromBlob(const AName: string; const AData: TBytes): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.BlobData := AData;
  Result.Kind := pkBlob;
end;

class function TParamValue.FromNull(const AName: string): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.Kind := pkNull;
end;

class function TParamValue.FromOut(const AName: string; AKind: TParamKind): TParamValue;
begin
  Result := Default(TParamValue);
  Result.Name := AName;
  Result.Kind := AKind;
  Result.Direction := pdOut;
end;

{ CallMetaAPI }

function DbUriWantsMeta(const AURI: string): Boolean;
begin
  var LQ := Pos('?', AURI);
  if LQ = 0 then
  begin
    Exit(False);
  end;

  for var LPart in Copy(AURI, LQ + 1, MaxInt).Split(['&']) do
  begin
    if SameText(LPart, 'meta=1') then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function MetaError(const AMessage: string; const ATable: string): EDatabaseError;
begin
  var Reason := if AMessage = '' then SRes(@SMetaNoAnswer) else AMessage;
  Result := EDatabaseError.Create(if ATable = '' then SRes(@SMetaUnread, [Reason]) else SRes(@SMetaTableUnread, [ATable, Reason]));
end;

function MetaList(const AJSON: string): TJsonArray;
begin
  var Answer: TJsonBaseObject := if AJSON = '' then nil else TJsonBaseObject.Parse(AJSON);
  if Answer is TJsonArray then
    Exit(TJsonArray(Answer));
  Answer.Free;
  raise MetaError('');
end;

function MetaObject(const AJSON: string): TJsonObject;
begin
  var Answer: TJsonBaseObject := if AJSON = '' then nil else TJsonBaseObject.Parse(AJSON);
  if Answer is TJsonObject then
    Exit(TJsonObject(Answer));
  Answer.Free;
  raise MetaError('');
end;

type
  { the call of one driver function: into the buffer, telling the length the answer has }
  TMetaCall = reference to function(ABuffer: PWideChar; ASize: Integer): Integer;

function AnswerOf(const ACall: TMetaCall; ASize: Integer; const ATable: string): string;
const
  { what a driver gives in place of a list it could not read, or not to its end }
  Failure = '{"error":';
begin
  if ASize <= 0 then
    ASize := META_BUF_SIZE;
  var Buffer: TArray<WideChar>;
  repeat
    SetLength(Buffer, ASize);
    { it is asked again, and the list may have grown since }
    var Needed := ACall(@Buffer[0], ASize);
    var Fits := Needed < ASize;
    ASize := Needed + 1;
  until Fits;

  { DLL 이 NUL 종단을 빠뜨려도 PChar 변환이 버퍼를 넘어 스캔하지 않도록 보장. }
  Buffer[High(Buffer)] := #0;
  Result := PChar(@Buffer[0]);

  if Result.StartsWith(Failure) then
  begin
    var Answer := MetaObject(Result);
    try
      raise MetaError(Answer.S['error'], ATable);
    finally
      Answer.Free;
    end;
  end;
end;

function CallMetaAPI(AHandle: Pointer; AFunc: TMetaFunc; ABufSize: Integer): string;
begin
  Result := AnswerOf(
    function(ABuffer: PWideChar; ASize: Integer): Integer
    begin
      Result := AFunc(AHandle, ABuffer, ASize);
    end, ABufSize, '');
end;

function CallMetaAPI(AHandle: Pointer; AFunc: TMetaTableFunc; const ATable: string; ABufSize: Integer): string;
begin
  Result := AnswerOf(
    function(ABuffer: PWideChar; ASize: Integer): Integer
    begin
      Result := AFunc(AHandle, PWideChar(ATable), ABuffer, ASize);
    end, ABufSize, ATable);
end;

{ TBaseQueryResult }

constructor TBaseQueryResult.Create;
begin
  inherited;
  FRows := TList<TArray<string>>.Create;
end;

destructor TBaseQueryResult.Destroy;
begin
  FRows.Free;
  inherited;
end;

function TBaseQueryResult.GetCell(ACol, ARow: Integer): string;
begin
  if (ARow >= 0) and (ARow < FRows.Count) and  (ACol >= 0) and (ACol < Length(FRows[ARow])) then
    Result := FRows[ARow][ACol]
  else
    Result := '';
end;

function TBaseQueryResult.GetChanges: Int64;
begin
  Result := FChanges;
end;

function TBaseQueryResult.GetColumnCount: Integer;
begin
  Result := Length(FColumns);
end;

function TBaseQueryResult.GetColumnKind(AIndex: Integer): TColumnKind;
begin
  if (AIndex >= 0) and (AIndex < Length(FColumnKinds)) then
    Result := FColumnKinds[AIndex]
  else
    Result := ckText;
end;

function TBaseQueryResult.GetColumnName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < Length(FColumns)) then
    Result := FColumns[AIndex]
  else
    Result := '';
end;

function TBaseQueryResult.GetElapsedMs: Double;
begin
  Result := FElapsedMs;
end;

function TBaseQueryResult.GetErrorMessage: string;
begin
  Result := FErrorMessage;
end;

function TBaseQueryResult.GetErrorCode: Integer;
begin
  Result := FErrorCode;
end;

function TBaseQueryResult.GetSqlState: string;
begin
  Result := FSqlState;
end;

function TBaseQueryResult.GetErrorLine: Integer;
begin
  Result := FErrorLine;
end;

function TBaseQueryResult.GetErrorColumn: Integer;
begin
  Result := FErrorColumn;
end;

function TBaseQueryResult.GetIsSelect: Boolean;
begin
  Result := FIsSelect;
end;

function TBaseQueryResult.GetRowCount: Integer;
begin
  Result := FRows.Count;
end;

function TBaseQueryResult.GetSuccess: Boolean;
begin
  Result := FSuccess;
end;

{ TDialects }

class function TDialects.FromURI(const AURI: string): string;
begin
  if AURI.StartsWith('mysql://', True) then
    Result := MySQL
  else
  if AURI.StartsWith('postgresql://', True) then
    Result := PostgreSQL
  else
  if AURI.StartsWith('mssql://', True) then
    Result := MSSQL
  else
  if AURI.StartsWith('oracle://', True) then
    Result := Oracle
  else
  if AURI.StartsWith('odbc://', True) then
    Result := ODBC
  else
  if AURI.StartsWith('sqlite://', True) then
    Result := SQLite
  else
  begin
    Result := SQLite; { a file path }
    var At := Pos('://', AURI);
    var Info: TDatabaseDriverInfo;
    if (At > 1) and FindDriverOfDialect(Copy(AURI, 1, At - 1), Info) then
      Result := Info.Dialect;
  end;
end;

class function TDialects.ExtractPath(const AURI: string): string;
begin
  if AURI.StartsWith('sqlite://', True) then
  begin
    Result := AURI.Substring(9);
    if Result.StartsWith('/') then
      Result := Result.Substring(1);
  end
  else
    Result := AURI;
end;

class function TDialects.ToScheme(const ADialect: string): string;
begin
  if ADialect = MySQL then
    Result := 'mysql://'
  else
  if ADialect = PostgreSQL then
    Result := 'postgresql://'
  else
  if ADialect = MSSQL then
    Result := 'mssql://'
  else
  if ADialect = Oracle then
    Result := 'oracle://'
  else
  if ADialect = SQLite then
    Result := 'sqlite://'
  else
  begin
    var Info: TDatabaseDriverInfo;
    Result := if FindDriverOfDialect(ADialect, Info) then Info.Dialect + '://' else '';
  end;
end;

function BuildSelectAliasSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames: TArray<string>; AAliasResolver: TFunc<string, string>): string;
begin
  var LSB := TStringBuilder.Create;
  try
    LSB.AppendLine(FmtKeyword('select'));
    for var I := 0 to High(AColumnNames) do
    begin
      var LColQ := 'a.' + ADialect.QuoteIdentifier(AColumnNames[I]);
      var LAlias := '';

      if Assigned(AAliasResolver) then
        LAlias := AAliasResolver(AColumnNames[I]);

      if LAlias = '' then
        LAlias := AColumnNames[I];

      if I = 0 then
        LSB.Append('  ' + LColQ)
      else
        LSB.Append('  , ' + LColQ);

      LSB.Append(' ' + FmtKeyword('as') + ' ' + ADialect.QuoteIdentifier(LAlias));
      LSB.AppendLine;
    end;

    LSB.Append(FmtKeyword('from') + ' ' + ADialect.QuoteIdentifier(ATable) + ' a');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function BuildSelectSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames: TArray<string>; ALimit: Integer): string;
var
  LBase: string;
  LWithLimit: string;
begin
  var LSB := TStringBuilder.Create;
  try
    LSB.AppendLine(FmtKeyword('select'));
    for var I := 0 to High(AColumnNames) do
    begin
      if I = 0 then
        LSB.Append('  ' + ADialect.QuoteIdentifier(AColumnNames[I]))
      else
        LSB.Append('  , ' + ADialect.QuoteIdentifier(AColumnNames[I]));
      LSB.AppendLine;
    end;
    LSB.Append(FmtKeyword('from') + #13#10'  ' + ADialect.QuoteIdentifier(ATable));
    LBase := LSB.ToString;
  finally
    LSB.Free;
  end;

  if ALimit > 0 then
  begin
    LWithLimit := ADialect.BuildSelectLimit(LBase, ALimit);
    { 접미형 dialect(LIMIT/FETCH FIRST): 공백 대신 줄바꿈 — 원본 서식 유지 }
    if LWithLimit.StartsWith(LBase + ' ') then
      Result := LBase + #13#10 + LWithLimit.Substring(LBase.Length + 1)
    else
      Result := LWithLimit;
  end
  else
    Result := LBase;

  Result := Result + ';';
end;

function BuildInsertSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames: TArray<string>): string;
begin
  Result := BuildString(
    procedure(LSB: TStringBuilder)
    begin
      LSB.AppendLine(FmtKeyword('insert into') + ' ' + ADialect.QuoteIdentifier(ATable) + ' (');
      for var I := 0 to High(AColumnNames) do
      begin
        if I = 0 then
          LSB.Append('  ' + ADialect.QuoteIdentifier(AColumnNames[I]))
        else
          LSB.Append('  , ' + ADialect.QuoteIdentifier(AColumnNames[I]));

        LSB.AppendLine;
      end;

      LSB.AppendLine(')');
      LSB.AppendLine(FmtKeyword('values') + ' (');

      for var I := 0 to High(AColumnNames) do
      begin
        if I = 0 then
          LSB.Append('  :' + AColumnNames[I])
        else
          LSB.Append('  , :' + AColumnNames[I]);

        LSB.AppendLine;
      end;
      LSB.Append(');');
    end
  );
end;

function BuildUpdateSQL(ADialect: ISQLDialect; const ATable: string; const AColumnNames, APKColumnNames: TArray<string>): string;

  function IsPK(const AName: string): Boolean;
  begin
    for var LPK in APKColumnNames do
      if LPK = AName then
        Exit(True);

    Result := False;
  end;

begin
  if Length(APKColumnNames) = 0 then
    raise EDatabaseError.Create(SRes(@SNoRowCondition, [ATable, 'UPDATE']));

  var LSB := TStringBuilder.Create;
  var LFirst := True;
  try
    LSB.AppendLine(FmtKeyword('update') + ' ' + ADialect.QuoteIdentifier(ATable));
    LSB.AppendLine(FmtKeyword('set'));
    for var I := 0 to High(AColumnNames) do
    begin
      if IsPK(AColumnNames[I]) then
        Continue;

      if LFirst then
        LSB.Append('  ' + ADialect.QuoteIdentifier(AColumnNames[I]) + ' = :' + AColumnNames[I])
      else
        LSB.Append('  , ' + ADialect.QuoteIdentifier(AColumnNames[I]) + ' = :' + AColumnNames[I]);

      LSB.AppendLine;
      LFirst := False;
    end;

    LSB.AppendLine(FmtKeyword('where'));
    for var I := 0 to High(APKColumnNames) do
    begin
      if I = 0 then
        LSB.Append('  ' + ADialect.QuoteIdentifier(APKColumnNames[I]) + ' = :' + APKColumnNames[I])
      else
        LSB.Append('  ' + FmtKeyword('and') + ' ' + ADialect.QuoteIdentifier(APKColumnNames[I]) + ' = :' + APKColumnNames[I]);
      LSB.AppendLine;
    end;

    LSB.Append(';');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function BuildDeleteSQL(ADialect: ISQLDialect; const ATable: string; const AKeyColumnNames: TArray<string>): string;
begin
  if Length(AKeyColumnNames) = 0 then
    raise EDatabaseError.Create(SRes(@SNoRowCondition, [ATable, 'DELETE']));

  var LSB := TStringBuilder.Create;
  try
    LSB.AppendLine(FmtKeyword('delete from') + ' ' + ADialect.QuoteIdentifier(ATable));

    for var I := 0 to High(AKeyColumnNames) do
    begin
      if I = 0 then
        LSB.Append(FmtKeyword('where') + ' ' + ADialect.QuoteIdentifier(AKeyColumnNames[I]) + ' = :' + AKeyColumnNames[I])
      else
        LSB.Append('  ' + FmtKeyword('and') + ' ' + ADialect.QuoteIdentifier(AKeyColumnNames[I]) + ' = :' + AKeyColumnNames[I]);

      LSB.AppendLine;
    end;

    LSB.Append(';');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function FmtKeyword(const AKeyword: string): string;
begin
  var LCase := TAppConfig.Default.ReadString('formatter.keywordCase', 'upper');
  if LCase = 'lower' then
    Result := AKeyword.ToLower
  else
  if LCase = 'preserve' then
    Result := AKeyword
  else
    Result := AKeyword.ToUpper;
end;

function SplitSQLStatements(const ASQL: string): TArray<string>;

  // 현재 위치 I 에서 PG 달러 인용 태그($$ 또는 $tag$)를 인식해 태그 문자열을 반환.
  // 인용 시작이 아니면 빈 문자열 반환. (식별자 안전 문자만 태그로 허용)
  function MatchDollarTag(const ASrc: string; APos, ALen: Integer): string;
  var
    LJ: Integer;
    LCh: Char;
  begin
    Result := '';
    if ASrc[APos] <> '$' then
    begin
      Exit;
    end;

    LJ := APos + 1;
    while LJ <= ALen do
    begin
      LCh := ASrc[LJ];
      if LCh = '$' then
      begin
        // $...$ 닫힘 → 전체 태그 반환
        Result := Copy(ASrc, APos, LJ - APos + 1);
        Exit;
      end;

      // 태그 본문은 영문/숫자/언더스코어만 허용 (그 외 문자가 나오면 달러 인용 아님)
      if not (CharInSet(LCh, ['A'..'Z', 'a'..'z', '0'..'9', '_'])) then
      begin
        Exit;
      end;

      Inc(LJ);
    end;
  end;

var
  LStart, I, LLen: Integer;
  LInSingle, LInDouble: Boolean;
  LInLineComment, LInBlockComment: Boolean;
  LDollarTag: string;
  LC: Char;
  LStmt: string;
begin
  var LList := TList<string>.Create;
  try
    LLen := Length(ASQL);
    LStart := 1;
    LInSingle := False;
    LInDouble := False;
    LInLineComment := False;
    LInBlockComment := False;
    LDollarTag := '';

    I := 1;
    while I <= LLen do
    begin
      LC := ASQL[I];

      if LInLineComment then
      begin
        // -- 라인 주석: 줄 끝(개행)에서 종료. 개행은 그대로 통과시켜 다음 루프에서 처리.
        if (LC = #10) or (LC = #13) then
        begin
          LInLineComment := False;
        end;
      end
      else
      if LInBlockComment then
      begin
        // /* */ 블록 주석: */ 에서 종료 (중첩은 표준 SQL 비지원으로 단순 처리)
        if (LC = '*') and (I < LLen) and (ASQL[I + 1] = '/') then
        begin
          Inc(I);
          LInBlockComment := False;
        end;
      end
      else
      if LDollarTag <> '' then
      begin
        // PG 달러 인용 본문: 동일 태그가 다시 나오면 종료. 내부 ';' 는 무시.
        if (LC = '$') and (I + Length(LDollarTag) - 1 <= LLen) and (Copy(ASQL, I, Length(LDollarTag)) = LDollarTag) then
        begin
          Inc(I, Length(LDollarTag) - 1);
          LDollarTag := '';
        end;
      end
      else
      if LInSingle then
      begin
        if (LC = '''') then
        begin
          if (I < LLen) and (ASQL[I + 1] = '''') then
            Inc(I) { escaped '' }
          else
            LInSingle := False;
        end;
      end
      else
      if LInDouble then
      begin
        if LC = '"' then
          LInDouble := False;
      end
      else
      begin
        if LC = '''' then
          LInSingle := True
        else
        if LC = '"' then
          LInDouble := True
        else
        if (LC = '-') and (I < LLen) and (ASQL[I + 1] = '-') then
        begin
          Inc(I);
          LInLineComment := True;
        end
        else
        if (LC = '/') and (I < LLen) and (ASQL[I + 1] = '*') then
        begin
          Inc(I);
          LInBlockComment := True;
        end
        else
        if LC = '$' then
        begin
          // PG 달러 인용 시작 여부 검사 (예: CREATE FUNCTION ... AS $$ ... $$)
          LDollarTag := MatchDollarTag(ASQL, I, LLen);
          if LDollarTag <> '' then
          begin
            Inc(I, Length(LDollarTag) - 1);
          end;
        end
        else
        if LC = ';' then
        begin
          LStmt := Trim(Copy(ASQL, LStart, I - LStart));
          if LStmt <> '' then
            LList.Add(LStmt);

          LStart := I + 1;
        end;
      end;

      Inc(I);
    end;

    { 마지막 문 (세미콜론 없이 끝난 경우) }
    LStmt := Trim(Copy(ASQL, LStart, LLen - LStart + 1));
    if LStmt <> '' then
      LList.Add(LStmt);

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

// 선행 공백/주석(라인 '--'·블록 '/* */')을 건너뛰어 첫 실제 SQL 문자부터 시작하는
// 부분 문자열을 반환한다. SCConnection.Common.IsDDLStatement 의 스킵 로직과 동일 —
// `-- comment\nDELETE ...` 처럼 주석 뒤에 숨은 DML 을 IsDMLStatement 가 놓치지
// 않도록(=read-only 가드 우회 방지) 동일하게 적용한다.
function SkipSQLLeadingNoise(const ASQL: string): string;
var
  I, LLen: Integer;
  LCh: Char;
begin
  LLen := Length(ASQL);
  I := 1;
  while I <= LLen do
  begin
    LCh := ASQL[I];
    if CharInSet(LCh, [#9, #10, #13, ' ']) then
    begin
      Inc(I);
      Continue;
    end;

    { 라인 주석 }
    if (LCh = '-') and (I + 1 <= LLen) and (ASQL[I + 1] = '-') then
    begin
      while (I <= LLen) and (ASQL[I] <> #10) and (ASQL[I] <> #13) do
        Inc(I);

      Continue;
    end;

    { 블록 주석 }
    if (LCh = '/') and (I + 1 <= LLen) and (ASQL[I + 1] = '*') then
    begin
      Inc(I, 2);
      while I <= LLen do
      begin
        if (ASQL[I] = '*') and (I + 1 <= LLen) and (ASQL[I + 1] = '/') then
        begin
          Inc(I, 2);
          Break;
        end;
        Inc(I);
      end;
      Continue;
    end;

    Break;
  end;

  Result := Copy(ASQL, I, LLen - I + 1);
end;

function IsDMLStatement(const ASQL: string): Boolean;

  // CTE(WITH ...) 정의가 끝나는 위치(최상위 괄호 depth 가 0 으로 돌아온 뒤,
  // 콤마로 이어지는 다중 CTE 도 모두 소비한 지점)의 0-based 인덱스를 찾는다.
  // 본문 시작 토큰을 정확히 가리키며, 판정 불가 시 -1 을 반환해 호출 측이
  // 보수적으로(차단) 처리하도록 한다. 문자열 리터럴('..') 은 건너뛴다.
  function FindCTEBodyStart(const AUpper: string): Integer;
  var
    LDepth: Integer;
    LInSingle: Boolean;
    LIdx, LLen: Integer;
    LCh: Char;
  begin
    Result := -1;
    LLen := Length(AUpper);
    LDepth := 0;
    LInSingle := False;
    LIdx := 1;
    while LIdx <= LLen do
    begin
      LCh := AUpper[LIdx];

      if LInSingle then
      begin
        if LCh = '''' then
        begin
          if (LIdx < LLen) and (AUpper[LIdx + 1] = '''') then
            Inc(LIdx) { escaped '' }
          else
            LInSingle := False;
        end;
      end
      else
      begin
        if LCh = '''' then
          LInSingle := True
        else
        if LCh = '(' then
          Inc(LDepth)
        else
        if LCh = ')' then
        begin
          if LDepth > 0 then
            Dec(LDepth);

          // 최상위 CTE 항목의 닫는 괄호 직후: 콤마면 다음 CTE, 아니면 본문 시작.
          if LDepth = 0 then
          begin
            var LScan := LIdx + 1;
            while (LScan <= LLen) and CharInSet(AUpper[LScan], [' ', #9, #10, #13]) do
              Inc(LScan);

            if LScan > LLen then
            begin
              Exit; // 본문 없음 → 판정 불가
            end;

            if AUpper[LScan] = ',' then
            begin
              LIdx := LScan; // 다음 CTE 항목으로 진행
            end
            else
            begin
              Result := LScan - 1; // 0-based 본문 시작 인덱스
              Exit;
            end;
          end;
        end;
      end;

      Inc(LIdx);
    end;
  end;

begin
  var LTrimmed := SkipSQLLeadingNoise(ASQL).ToUpper;

  { CTE: WITH ... SELECT → 허용, WITH ... DELETE/UPDATE/INSERT → 차단 }
  if LTrimmed.StartsWith('WITH ') then
  begin
    { 괄호 depth 추적으로 CTE 정의 종료 후 본문 키워드를 재검사.
      판정 불가 시 안전하게 DML(차단)로 간주 }
    var LBodyPos := FindCTEBodyStart(LTrimmed);
    if LBodyPos >= 0 then
    begin
      var LAfter := LTrimmed.Substring(LBodyPos).TrimLeft;
      Result := IsDMLStatement(LAfter);
    end
    else
      Result := True;
    Exit;
  end;

  Result :=
    LTrimmed.StartsWith('INSERT ') or
    LTrimmed.StartsWith('UPDATE ') or
    LTrimmed.StartsWith('DELETE ') or
    LTrimmed.StartsWith('REPLACE ') or
    LTrimmed.StartsWith('UPSERT ') or
    LTrimmed.StartsWith('MERGE ') or
    LTrimmed.StartsWith('DROP ') or
    LTrimmed.StartsWith('ALTER ') or
    LTrimmed.StartsWith('CREATE ') or
    LTrimmed.StartsWith('TRUNCATE ') or
    LTrimmed.StartsWith('RENAME ') or
    LTrimmed.StartsWith('GRANT ') or
    LTrimmed.StartsWith('REVOKE ');
end;

class function TDBProviderHelper.TableReference(const ATable: TNavTableInfo): string;
begin
  Result := ATable.Name;
  if ATable.SchemaName <> '' then
    Result := '[' + ATable.SchemaName.Replace(']', ']]') + '].[' + ATable.Name.Replace(']', ']]') + ']';
end;

class function TDBProviderHelper.FilterTables(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>;
begin
  var LList := TList<TNavTableInfo>.Create;
  try
    for var LItem in AAll do
      if SameText(LItem.TableType, 'table') or (LItem.TableType = '') then
        LList.Add(LItem);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

class function TDBProviderHelper.FilterViews(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>;
begin
  var LList := TList<TNavTableInfo>.Create;
  try
    for var LItem in AAll do
      if SameText(LItem.TableType, 'view') then
        LList.Add(LItem);

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

class function TDBProviderHelper.FilterMaterializedViews(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>;
begin
  var LList := TList<TNavTableInfo>.Create;
  try
    for var LItem in AAll do
      if SameText(LItem.TableType, 'mview') or
         SameText(LItem.TableType, 'materialized_view') or
         SameText(LItem.TableType, 'matview') then
        LList.Add(LItem);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

class function TDBProviderHelper.FilterPartitionedTables(const AAll: TArray<TNavTableInfo>): TArray<TNavTableInfo>;
begin
  var LList := TList<TNavTableInfo>.Create;
  try
    for var LItem in AAll do
      if SameText(LItem.TableType, 'partitioned') then
        LList.Add(LItem);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

var
  ProviderTexts: array[0..3] of TResStringItem;

initialization
  ProviderTexts[0].Res := @SMetaUnread; ProviderTexts[0].Name := 'SMetaUnread';
  ProviderTexts[1].Res := @SMetaTableUnread; ProviderTexts[1].Name := 'SMetaTableUnread';
  ProviderTexts[2].Res := @SMetaNoAnswer; ProviderTexts[2].Name := 'SMetaNoAnswer';
  ProviderTexts[3].Res := @SNoRowCondition; ProviderTexts[3].Name := 'SNoRowCondition';
  RegisterLangStrings('Data.Sql.Provider', ProviderTexts);

finalization
  UnregisterLangStrings(ProviderTexts);

end.
