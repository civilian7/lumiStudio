/// <summary>
///   Generic ODBC IDatabaseProvider — connects to any ODBC data source with a DSN/connection string.
///     Uses an `odbc://DSN=name` or `odbc://Driver={...};Server=...;...` URI.
///     Engine-specific special SQL (MSSQL/Oracle etc.) has its own separately registered Provider —
///     this Provider offers only dialect-neutral metadata browsing through the standard ODBC catalog functions
///     (SQLTables/SQLColumns/SQLPrimaryKeys etc.).
/// </summary>
unit Data.Sql.Odbc.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  Data.Sql.BaseProvider,
  Data.Sql.Odbc.Connection,
  Data.Sql.Odbc.Database,
  Data.Sql.Odbc.Types;
{$ENDREGION}

type
  /// <summary>
  ///   Generic ODBC provider — any data source by DSN or connection string.
  /// </summary>
  TOdbcProvider = class(TBaseProvider)
  protected
    function  DatabaseConnected: Boolean; override;
    procedure CloseDatabase; override;
    function  GetColumnNames(const ATable: string): TArray<string>; override;
    function  GetPKColumnNames(const ATable: string): TArray<string>; override;
    procedure RegisterCommands; override;
    procedure InvalidateSchemaCache; override;
    function  OdbcDatabase: TOdbcDatabase; inline;
  public
    constructor Create(ADatabase: TOdbcDatabase; AOwnsDatabase: Boolean = True);

    function  GetDisplayName: string; override;
    /// <summary>Returns the connection URI for display with the user and password entries masked.</summary>
    /// <remarks>Warning: masking ends at a semicolon, so if a value contains a semicolon the rest may be
    /// exposed.</remarks>
    function  GetFilePath: string; override;
    /// <summary>Returns <c>odbc</c> as the icon name to use for an ODBC connection.</summary>
    function  GetIconName: string; override;
    /// <summary>Makes a display hint by masking the user and password entries of the connection URI and escaping HTML
/// special characters.</summary>
    function  GetHintText: string; override;
    /// <summary>Queries table and view names and kinds from the ODBC catalog.</summary>
    function  GetTables: TArray<TNavTableInfo>; override;
    /// <summary>Queries the column names, data types, primary key and default value information of the given table
/// from the ODBC catalog.</summary>
    function  GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    /// <summary>Queries the index names, uniqueness and member columns of the given table from the ODBC
/// catalog.</summary>
    function  GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    /// <summary>Queries the trigger names of the given table from SQL Server's <c>sys.triggers</c>. If the table name
/// is empty, queries all.</summary>
    /// <remarks>Does not ask other servers and returns an empty list.</remarks>
    function  GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>Returns <c>nil</c> without querying driver-specific connection properties.</summary>
    function  GetProperties: TArray<TNavPropertyInfo>; override;
    /// <summary>Returns <c>nil</c> because the standard ODBC catalog has no sequence query function.</summary>
    function  GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>Returns <c>nil</c> without querying the list of user functions registered in the database.</summary>
    function  GetFunctions: TArray<TNavRoutineInfo>; override;
    /// <summary>Returns <c>nil</c> without querying the list of stored procedures.</summary>
    function  GetProcedures: TArray<TNavRoutineInfo>; override;
    /// <summary>Returns an empty string because a table definition statement cannot be reconstructed with the standard
/// ODBC catalog.</summary>
    function  GetDDL(const ATable: string): string; override;
    /// <summary>Returns an empty string without generating an insert-or-update SQL, because the engine-specific
/// dialect is unknown.</summary>
    function  GenerateUpsert(const ATable: string): string; override;
    /// <summary>Queries column and constraint detail information of the given table from the SQL Server system
/// catalog.</summary>
    /// <remarks>Does not ask other servers and returns a record with an empty table name and column
    /// list.</remarks>
    function  GetTableDetail(const ATable: string): TNavTableDetail; override;
    /// <summary>Queries the foreign key columns, referenced table and columns, and update and delete rules of the
/// given table from the ODBC catalog.</summary>
    function  GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    /// <summary>Returns an empty string without querying the description of a database object.</summary>
    function  GetComment(const AType, AName, ASubName: string): string; override;
    /// <summary>Saving object descriptions is not supported, so a request returns without any change.</summary>
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    /// <summary>Always returns <c>False</c> because no comment table for saving object descriptions is used.</summary>
    function  HasCommentTable: Boolean; override;

    /// <summary>Returns the ODBC database object the provider uses.</summary>
    property Database: TOdbcDatabase read OdbcDatabase;
  end;

  /// <summary>Opens the database with an ODBC connection URI and creates a provider that owns it.</summary>
  TOdbcProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary>Opens the database with an <c>odbc://</c> URI and returns a provider that owns it.</summary>
    /// <remarks>Warning: <c>APassword</c> is ignored, so the password needed to connect must be included in the
    /// URI.</remarks>
    function CreateProvider(const AFilePath: string; const APassword: string = ''): IDatabaseProvider;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Sql.Drivers,
  Data.Sql.Manager,
  Data.Sql.Dialect.Generic,   // dialect-중립 폴백 — ANSI 표준 SQL(식별자 인용/OFFSET-FETCH 등)
  Data.Sql.Odbc.Api,
  Data.Sql.Redact;
{$ENDREGION}

{$REGION 'TOdbcProvider'}

constructor TOdbcProvider.Create(ADatabase: TOdbcDatabase; AOwnsDatabase: Boolean);
begin
  if ADatabase = nil then
    raise EArgumentNilException.Create('ADatabase');

  inherited Create;

  FColor := DB_COLOR_NONE;
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
  { 일반 ODBC 는 dialect 종속적인 SQL 빌더가 없으므로 MSSQL dialect 를 폴백.
    엔진별 정밀한 SQL 이 필요하면 전용 Provider(MSSQL 등) 등록을 권장. }
  FDialect := TGenericDialect.Create;
  FConnection := TOdbcConnection.Create(ADatabase, False);
  InitCommandRouter;
end;

function TOdbcProvider.OdbcDatabase: TOdbcDatabase;
begin
  Result := TOdbcDatabase(FDatabase);
end;

function TOdbcProvider.DatabaseConnected: Boolean;
begin
  Result := OdbcDatabase.Connected;
end;

procedure TOdbcProvider.CloseDatabase;
begin
  OdbcDatabase.Close;
end;

procedure TOdbcProvider.InvalidateSchemaCache;
begin
  OdbcDatabase.InvalidateSchemaCache;
end;

function TOdbcProvider.GetColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := OdbcDatabase.GetColumns(ATable);
  SetLength(Result, Length(LCols));
  for var I := 0 to High(LCols) do
    Result[I] := LCols[I].Name;
end;

function TOdbcProvider.GetPKColumnNames(const ATable: string): TArray<string>;
var
  LCols: TArray<TNavColumnInfo>;
begin
  LCols := OdbcDatabase.GetColumns(ATable);
  Result := [];
  for var I := 0 to High(LCols) do
    if LCols[I].PK > 0 then
      Result := Result + [LCols[I].Name];
end;

procedure TOdbcProvider.RegisterCommands;
begin
  { ODBC 일반은 엔진 고유 커맨드 없음 — 공통 커맨드(invalidate_schema_cache)만 사용. }
end;

function TOdbcProvider.GetDisplayName: string;
begin
  if GetConnected then
    Result := 'ODBC'
  else
    Result := 'ODBC (disconnected)';
end;

// connection-string 형식 URI 에서 비밀번호/사용자 토큰을 마스킹하여 표시용으로 반환한다.
// (PWD=/Password=/UID=/User=/User Id= 등의 값을 *** 로 치환 — 자격증명 평문 노출 방지)
function MaskCredentials(const AURI: string): string;
const
  SENSITIVE_KEYS: array[0..4] of string = (
    'PWD',
    'PASSWORD',
    'UID',
    'USER ID',
    'USER'
  );
begin
  Result := AURI;

  for var I := Low(SENSITIVE_KEYS) to High(SENSITIVE_KEYS) do
  begin
    // key=value 토큰을 찾아 value 부분만 *** 로 치환. 구분자는 ';' 또는 문자열 끝.
    var LSearchFrom := 1;
    repeat
      var LKeyPos := Result.ToUpper.IndexOf(SENSITIVE_KEYS[I] + '=', LSearchFrom - 1);
      if LKeyPos < 0 then
      begin
        Break;
      end;

      // '=' 바로 앞 글자가 키의 시작인지 확인(부분 일치 방지 — 예: 'PASSWORD' 안의 'WORD' 등).
      var LValStart := LKeyPos + SENSITIVE_KEYS[I].Length + 1;   // 0-based, '=' 다음
      var LIsBoundary := (LKeyPos = 0) or
        not CharInSet(Result[LKeyPos], ['A'..'Z', 'a'..'z', '0'..'9']);   // 1-based 직전 글자

      if LIsBoundary then
      begin
        var LValEnd := Result.IndexOf(';', LValStart);
        if LValEnd < 0 then
        begin
          LValEnd := Result.Length;
        end;

        Result := Result.Substring(0, LValStart) + '***' + Result.Substring(LValEnd);
        LSearchFrom := LValStart + 3 + 1;
      end
      else
      begin
        LSearchFrom := LKeyPos + 2;
      end;
    until LSearchFrom > Result.Length;
  end;
end;

function TOdbcProvider.GetFilePath: string;
begin
  Result := MaskCredentials(OdbcDatabase.ConnectionURI);
end;

function TOdbcProvider.GetIconName: string;
begin
  Result := 'odbc';
end;

function TOdbcProvider.GetHintText: string;

  function Esc(const AStr: string): string;
  begin
    // '&' 를 가장 먼저 치환해야 이후 치환 결과(&lt; 등)가 다시 인코딩되지 않는다.
    Result := AStr.Replace('&', '&amp;')
                  .Replace('<', '&lt;')
                  .Replace('>', '&gt;');
  end;

begin
  // 비밀번호 등 자격증명은 마스킹한 뒤 HTML 이스케이프하여 hint 에 표시.
  Result := '<html><b>ODBC</b><br><span style="color:#909090">' +
    Esc(MaskCredentials(OdbcDatabase.ConnectionURI)) + '</span>';
end;

function TOdbcProvider.GetTables: TArray<TNavTableInfo>;
begin
  Result := OdbcDatabase.GetTables;
end;

function TOdbcProvider.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  Result := OdbcDatabase.GetColumns(ATable);
end;

function TOdbcProvider.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  Result := OdbcDatabase.GetIndexes(ATable);
end;

function TOdbcProvider.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  Result := OdbcDatabase.GetTriggers(ATable);
end;

function TOdbcProvider.GetProperties: TArray<TNavPropertyInfo>;
begin
  Result := nil;   // 일반 ODBC 는 driver 별 차이 — 표시할 표준 속성 없음
end;

function TOdbcProvider.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := nil;   // ODBC 카탈로그에 시퀀스 함수 없음
end;

function TOdbcProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := nil;
end;

function TOdbcProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := nil;
end;

function TOdbcProvider.GetDDL(const ATable: string): string;
begin
  Result := '';   // 표준 ODBC 카탈로그에 DDL 재구성 함수 없음
end;

function TOdbcProvider.GenerateUpsert(const ATable: string): string;
begin
  Result := '';   // dialect 미상 — upsert 문법 불가
end;

function TOdbcProvider.GetTableDetail(const ATable: string): TNavTableDetail;
begin
  Result := OdbcDatabase.GetTableInfo(ATable);
end;

function TOdbcProvider.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  Result := OdbcDatabase.GetForeignKeys(ATable);
end;

function TOdbcProvider.GetComment(const AType, AName, ASubName: string): string;
begin
  Result := '';
end;

procedure TOdbcProvider.SetComment(const AType, AName, ASubName, AComment: string);
begin
  // no-op — 표준 ODBC 코멘트 매커니즘 없음
end;

function TOdbcProvider.HasCommentTable: Boolean;
begin
  Result := False;
end;

{$ENDREGION}

{$REGION 'TOdbcProviderFactory'}

function TOdbcProviderFactory.CreateProvider(const AFilePath: string; const APassword: string): IDatabaseProvider;
var
  LDB: TOdbcDatabase;
  LURI: string;
begin
  if not AFilePath.StartsWith('odbc://', True) then
    raise EOdbcError.Create(LumiOdbc_MISUSE, 'Invalid ODBC URI: ' + RedactConnectionString(AFilePath));

  LDB := TOdbcDatabase.Create;
  try
    LURI := AFilePath;
    { 비밀번호 삽입은 connection string 형식에 따라 다양해 사용자 책임 —
      URI 에 password 가 포함되어 있다고 가정. APassword 파라미터는 무시. }
    LDB.Open(LURI);
  except
    LDB.Free;
    raise;
  end;
  Result := TOdbcProvider.Create(LDB, True);
end;

{$ENDREGION}

initialization
  Data.Sql.Manager.TDatabaseManager.Instance.RegisterFactory(TDialects.ODBC, TOdbcProviderFactory.Create);
  RegisterDatabaseDriver(TDatabaseDriverInfo.Make(dbODBC, 'ODBC', TDialects.ODBC, 'odbc', 0, True, True));

finalization
  UnregisterDatabaseDriver(dbODBC);
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.ODBC);

end.
