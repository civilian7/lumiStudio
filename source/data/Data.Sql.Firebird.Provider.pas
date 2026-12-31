/// <summary>
///   Firebird IDatabaseProvider implementation
/// </summary>
unit Data.Sql.Firebird.Provider;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  Data.Sql.BaseProvider,
  Data.Sql.Firebird.Database;
{$ENDREGION}

type
  /// <summary>Firebird provider implementation</summary>
  TFirebirdProvider = class(TBaseProvider)
  private
    function GetFirebird: TFirebirdDatabase; inline;
  protected
    { TBaseProvider hooks }
    function DatabaseConnected: Boolean; override;
    procedure CloseDatabase; override;
    function GetColumnNames(const ATable: string): TArray<string>; override;
    function GetPKColumnNames(const ATable: string): TArray<string>; override;
    procedure RegisterCommands; override;
    function CommentsSql: string; override;
    procedure InvalidateSchemaCache; override;
  public
    constructor Create(ADatabase: TFirebirdDatabase; AOwnsDatabase: Boolean = True);
    function GetDisplayName: string; override;
    /// <summary>The address of the database, without the password.</summary>
    function GetFilePath: string; override;
    function GetIconName: string; override;
    function GetHintText: string; override;
    function GetTables: TArray<TNavTableInfo>; override;
    function GetColumns(const ATable: string): TArray<TNavColumnInfo>; override;
    function GetIndexes(const ATable: string): TArray<TNavIndexInfo>; override;
    function GetTriggers(const ATable: string): TArray<TNavTriggerInfo>; override;
    /// <summary>The version of the server, the character set, page size, on-disk structure and SQL dialect of the
    ///   database.</summary>
    function GetProperties: TArray<TNavPropertyInfo>; override;
    function GetSequences: TArray<TNavSequenceInfo>; override;
    /// <summary>The stored functions, which came with 3.0; an external function (UDF) is among them.</summary>
    function GetFunctions: TArray<TNavRoutineInfo>; override;
    function GetProcedures: TArray<TNavRoutineInfo>; override;
    /// <summary>The CREATE statement of a table or view, put together from the dictionary. Without its indexes and
    ///   triggers; a domain is written as the type it stands for.</summary>
    function GetDDL(const ATable: string): string; override;
    /// <summary>UPDATE OR INSERT ... MATCHING with the primary key; a plain INSERT when there is none.</summary>
    function GenerateUpsert(const ATable: string): string; override;
    function GetTableDetail(const ATable: string): TNavTableDetail; override;
    function GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>; override;
    function GetComment(const AType, AName, ASubName: string): string; override;
    procedure SetComment(const AType, AName, ASubName, AComment: string); override;
    function HasCommentTable: Boolean; override;

    /// <summary>The database behind it, for what only Firebird has.</summary>
    property Database: TFirebirdDatabase read GetFirebird;
  end;

  /// <summary>Firebird provider factory</summary>
  TFirebirdProviderFactory = class(TInterfacedObject, IDatabaseProviderFactory)
  public
    /// <summary>Opens a <c>firebird://</c> address and creates a provider that owns the connection.</summary>
    /// <param name="APassword">Takes the place of the password in the address when it is not empty.</param>
    function CreateProvider(const AFilePath: string; const APassword: string = ''): IDatabaseProvider;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Data.Sql.Manager,
  Data.Sql.UpsertBuilder,
  Data.Sql.Firebird.Types,
  Data.Sql.Firebird.Dialect,
  Data.Sql.Firebird.Connection;
{$ENDREGION}

{$REGION 'TFirebirdProvider'}
constructor TFirebirdProvider.Create(ADatabase: TFirebirdDatabase; AOwnsDatabase: Boolean);
begin
  if ADatabase = nil then
    raise EArgumentNilException.Create('ADatabase');

  inherited Create;
  FColor := DB_COLOR_NONE;
  FDatabase := ADatabase;
  FOwnsDatabase := AOwnsDatabase;
  FDialect := TFirebirdDialect.Create(
    function: Integer
    begin
      Result := if ADatabase.Session <> nil then ADatabase.Session.SqlDialect else 3;
    end,
    function: Integer
    begin
      Result := if ADatabase.Session <> nil then ADatabase.Session.Major else 3;
    end);
  FConnection := TFirebirdConnection.Create(ADatabase, False);
  InitCommandRouter;
end;

function TFirebirdProvider.GetFirebird: TFirebirdDatabase;
begin
  Result := TFirebirdDatabase(FDatabase);
end;

function TFirebirdProvider.DatabaseConnected: Boolean;
begin
  Result := Database.Connected;
end;

procedure TFirebirdProvider.CloseDatabase;
begin
  Database.Close;
end;

procedure TFirebirdProvider.InvalidateSchemaCache;
begin
  Database.InvalidateSchemaCache;
end;

function TFirebirdProvider.GetColumnNames(const ATable: string): TArray<string>;
begin
  Result := nil;
  for var Column in Database.GetColumns(ATable) do
    Result := Result + [Column.Name];
end;

function TFirebirdProvider.GetPKColumnNames(const ATable: string): TArray<string>;
begin
  Result := nil;
  for var Column in Database.GetColumns(ATable) do
    if Column.PK > 0 then
      Result := Result + [Column.Name];
end;

procedure TFirebirdProvider.RegisterCommands;
begin
  FCommandRouter.Add('server_version',
    function(const AParams: string): string
    begin
      Result := if Database.Session <> nil then Database.Session.Version else '';
    end);
end;

function TFirebirdProvider.GetDisplayName: string;
begin
  Result := 'Firebird';
end;

function TFirebirdProvider.GetFilePath: string;
begin
  Result := Database.ConnectionURI;
end;

function TFirebirdProvider.GetIconName: string;
begin
  Result := TDialects.Firebird;
end;

function TFirebirdProvider.GetHintText: string;

  function Esc(const AText: string): string;
  begin
    Result := AText.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;');
  end;

  function Gray(const AText: string): string;
  begin
    Result := if AText = '' then '' else '<span style="color:#909090">' + Esc(AText) + '</span><br>';
  end;

begin
  var Params := Database.Params;
  Result := '<html><b>' + Esc(Params.Database) + '</b><br>' +
    Gray(if Params.Host = '' then '' else Params.Host + ':' + IntToStr(Params.Port)) + Gray(Params.User) +
    '<span style="color:' + (if GetConnected then '#80C080' else '#E08080') + '">' +
    (if GetConnected then SLang('nav.connected') else SLang('nav.disconnected')) + '</span>';
end;

function TFirebirdProvider.GetTables: TArray<TNavTableInfo>;
begin
  Result := Database.GetTables;
end;

function TFirebirdProvider.GetColumns(const ATable: string): TArray<TNavColumnInfo>;
begin
  Result := Database.GetColumns(ATable);
end;

function TFirebirdProvider.GetIndexes(const ATable: string): TArray<TNavIndexInfo>;
begin
  Result := Database.GetIndexes(ATable);
end;

function TFirebirdProvider.GetTriggers(const ATable: string): TArray<TNavTriggerInfo>;
begin
  Result := Database.GetTriggers(ATable);
end;

function TFirebirdProvider.GetProperties: TArray<TNavPropertyInfo>;
begin
  if not GetConnected then
    Exit(nil);
  var Row := Database.Ask('select d.rdb$character_set_name, m.mon$page_size, m.mon$ods_major || ''.'' || m.mon$ods_minor, ' +
    'm.mon$sql_dialect from rdb$database d cross join mon$database m')[0];
  SetLength(Result, 5);
  Result[0].Name := 'version';
  Result[0].Value := Database.Session.Version;
  var Names: TArray<string> := ['character_set', 'page_size', 'ods_version', 'sql_dialect'];
  for var I := 0 to High(Names) do
  begin
    Result[I + 1].Name := Names[I];
    Result[I + 1].Value := Row[I];
  end;
end;

function TFirebirdProvider.GetSequences: TArray<TNavSequenceInfo>;
begin
  Result := Database.GetSequences;
end;

function TFirebirdProvider.GetFunctions: TArray<TNavRoutineInfo>;
begin
  Result := Database.GetRoutines(True);
end;

function TFirebirdProvider.GetProcedures: TArray<TNavRoutineInfo>;
begin
  Result := Database.GetRoutines(False);
end;

function TFirebirdProvider.GetDDL(const ATable: string): string;
begin
  Result := Database.GetTableSQL(ATable);
end;

function TFirebirdProvider.GenerateUpsert(const ATable: string): string;
begin
  InvalidateSchemaCache;
  { a computed column takes no value }
  var Columns: TArray<TNavColumnInfo> := nil;
  for var Column in Database.GetColumns(ATable) do
    if Column.Generated = 0 then
      Columns := Columns + [Column];
  Result := TSQLUpsertBuilder.BuildFirebird(FDialect, ATable, TSQLUpsertBuilder.SplitColumns(Columns));
end;

function TFirebirdProvider.GetTableDetail(const ATable: string): TNavTableDetail;
begin
  Result := Database.GetTableInfo(ATable);
end;

function TFirebirdProvider.GetForeignKeys(const ATable: string): TArray<TNavForeignKeyInfo>;
begin
  Result := Database.GetForeignKeys(ATable);
end;

function TFirebirdProvider.GetComment(const AType, AName, ASubName: string): string;
begin
  Result := '';
  if not GetConnected then
    Exit;
  var Rows: TArray<TArray<string>> := nil;
  if SameText(AType, 'table') then
    Rows := Database.Ask('select rdb$description from rdb$relations where rdb$relation_name = ?', [AName])
  else
  if SameText(AType, 'column') then
    Rows := Database.Ask('select rdb$description from rdb$relation_fields where rdb$relation_name = ? and rdb$field_name = ?',
      [AName, ASubName]);
  if Rows <> nil then
    Result := Rows[0][0];
end;

procedure TFirebirdProvider.SetComment(const AType, AName, ASubName, AComment: string);
begin
  if not GetConnected then
    Exit;
  if SameText(AType, 'table') then
  begin
    { a view has a statement of its own }
    var IsView := False;
    for var Table in Database.GetTables do
      IsView := IsView or ((Table.Name = AName) and (Table.TableType = 'view'));
    Database.Execute('COMMENT ON ' + (if IsView then 'VIEW ' else 'TABLE ') + FDialect.QuoteIdentifier(AName) + ' IS ' +
      FDialect.QuoteLiteral(AComment));
  end
  else
  if SameText(AType, 'column') then
    Database.Execute('COMMENT ON COLUMN ' + FDialect.QuoteIdentifier(AName) + '.' + FDialect.QuoteIdentifier(ASubName) + ' IS ' +
      FDialect.QuoteLiteral(AComment));
end;

function TFirebirdProvider.CommentsSql: string;
begin
  Result := '''
    SELECT TRIM(RDB$RELATION_NAME), CAST(NULL AS VARCHAR(63)), RDB$DESCRIPTION, CAST('' AS VARCHAR(63)) FROM RDB$RELATIONS
     WHERE RDB$DESCRIPTION IS NOT NULL AND COALESCE(RDB$SYSTEM_FLAG, 0) = 0
    UNION ALL
    SELECT TRIM(F.RDB$RELATION_NAME), TRIM(F.RDB$FIELD_NAME), F.RDB$DESCRIPTION, CAST('' AS VARCHAR(63)) FROM RDB$RELATION_FIELDS F
     WHERE F.RDB$DESCRIPTION IS NOT NULL AND COALESCE(F.RDB$SYSTEM_FLAG, 0) = 0
    ''';
end;

function TFirebirdProvider.HasCommentTable: Boolean;
begin
  { COMMENT ON is part of the server }
  Result := GetConnected;
end;
{$ENDREGION}

{$REGION 'TFirebirdProviderFactory'}
function TFirebirdProviderFactory.CreateProvider(const AFilePath: string; const APassword: string): IDatabaseProvider;
begin
  var Database := TFirebirdDatabase.Create;
  try
    Database.Open(AFilePath, APassword);
    Result := TFirebirdProvider.Create(Database, True);
  except
    Database.Free;
    raise;
  end;
end;
{$ENDREGION}

initialization
  Data.Sql.Manager.TDatabaseManager.Instance.RegisterFactory(TDialects.Firebird, TFirebirdProviderFactory.Create);

finalization
  Data.Sql.Manager.TDatabaseManager.Instance.UnregisterFactory(TDialects.Firebird);

end.
