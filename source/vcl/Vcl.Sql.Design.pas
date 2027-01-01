unit Vcl.Sql.Design;

{ TQuery's component editor with a data preview: what the designed query returns, its first rows, without
  changing anything. In the design package dcldbsql.

  The design is not touched: the preview opens a connection of its own from the database's settings. What may
  run is held two ways: one SELECT (or WITH) statement only, and a connection that cannot keep a change - SQLite's
  file opened read-only (TDatabase would also switch it to WAL), the others' statement inside a transaction that
  is always rolled back. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Data.Sql.Components,
  Vcl.Designer, Vcl.Designer.Editors, Vcl.Inspector.Types, Vcl.Inspector.Editors;
{$ENDREGION}

type
  { SQL editor, parameters editor, data preview }
  TQueryPreviewEditor = class(TQueryEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

type
  { a TDatabase: its connection's window; a new one tells of decimals its columns do not keep }
  TDatabaseSetupEditor = class(TDatabaseEditor)
  public
    procedure InitNewComponent; override;
  end;

{ The editor of a TQuery's SQL property: the SELECT, INSERT, UPDATE and DELETE in tabs, the last three made from the
  first, and the first run to see what it returns }
type
  TQuerySqlEditor = class(TInspectorEditor)
  public
    function GetAttributes: TInspectorEditorAttributes; override;
    function Edit: Boolean; override;
  end;

{ Mapper.StatementId: the statement ids of the mapper's XML as a list; a global id (the registry's) may still be typed }
type
  TStatementIdEditor = class(TTextInspectorEditor)
  public
    function GetEditKind: TInspectorEditKind; override;
    procedure GetValues(AList: TStrings); override;
  end;

{ Mapper.Xml: the mapper's editor (the XML with its colors, the statements, sample values, the SQL they make) }
type
  TMapperXmlEditor = class(TInspectorEditor)
  public
    function GetAttributes: TInspectorEditorAttributes; override;
    function Edit: Boolean; override;
  end;

{ What the mapper's editor shows for an XML, a statement and sample values: made without showing it (for tests) }
type
  TMapperEditorView = record
    Ids: TArray<string>;
    ParamKeys: TArray<string>;
    Sql: string;
    Status: string;
    { the rows of the run (-1: it was not asked for or it failed) }
    Rows: Integer;
  end;

function ViewMapperEditor(AQuery: TQuery; const AXml, AId: string; AValues: TStrings; ARun: Boolean): TMapperEditorView;

{ '' the statement may be previewed; else why not }
function SqlPreviewRefusal(const ASql: string): string;

{ The columns that name a row of ATable, as AQuery's database says; none: it says of none, or it cannot be asked (not
  open to a reader, a table of another schema). The SQL editor makes UPDATE and DELETE with them }
function RowKeyOfTable(AQuery: TQuery; const ABaseFolder, ATable: string): TArray<string>;

{ The first AMaxRows rows of AQuery (a TQuery). ABaseFolder: where a relative SQLite file is. AValues: name=text
  for parameters, over the design's values ('' null); nil the design's. Raises what stops it. }
function PreviewQueryData(AQuery: TComponent; const ABaseFolder: string; AValues: TStrings;
  AMaxRows: Integer): TDataPreview;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.IOUtils, System.Lang, System.Math, System.RegularExpressions, System.StrUtils,
  System.UITypes, System.Json,
  Data.DB, Data.Sql.MyBatis, Data.Sql.MapperGen, Data.Sql.Provider, Data.Sql.Manager, Data.Sql.QueryResult, Data.Sql.ModifySql,
  Data.Sql.ActualNames, Data.Sql.SQLite.Api, Data.Sql.SQLite.Database, Data.Sql.SQLite.Connection, Data.Sql.SQLite.Provider,
  Data.Sql.Odbc.Drivers,
  Vcl.Db.Design, Vcl.Controls, Vcl.Forms, Vcl.Bar, Vcl.Buttons, Vcl.Edit, Vcl.Grid, Vcl.Labels, Vcl.PageControl,
  Vcl.Panel, Vcl.Memo, Vcl.TextEditor.CodeEditor, Vcl.Splitter, Vcl.ComboBox, Vcl.CheckControls, Vcl.ValEdit, Vcl.Base.Dialogs,
  Vcl.TextEditor.SQL, Vcl.TextEditor.SQL.Editor, Vcl.TextEditor.SQL.SQLite, Vcl.TextEditor.SQL.PostgreSQL,
  Vcl.TextEditor.SQL.MySQL, Vcl.TextEditor.SQL.Oracle, Vcl.TextEditor.SQL.SQLServer;
{$ENDREGION}

const
  PreviewRows = 100;

resourcestring
  SVerbDataPreview = '데이터 미리보기...';
  SPreviewTitle = '데이터 미리보기 - %s';
  SPreviewRun = '실행(&R)';
  SPreviewClose = '닫기';
  SPreviewRowCount = '%d행';
  SPreviewMoreRows = '처음 %d행';
  SPreviewEmptyStatement = 'SQL 이 비어 있습니다';
  SPreviewNotSelect = 'SELECT 문만 미리 볼 수 있습니다';
  SPreviewOneStatement = '문장 하나만 미리 볼 수 있습니다';
  SPreviewForbiddenWord = '데이터를 바꿀 수 있는 SQL 입니다: %s';
  SPreviewNoDatabase = 'Database 속성이 비어 있습니다';
  SPreviewNoDatabaseName = 'DatabaseName 속성이 비어 있습니다';
  SPreviewNoFile = '데이터베이스 파일이 없습니다: %s';
  SPreviewPooled = 'Pool 을 쓰는 데이터베이스는 미리 볼 수 없습니다';
  SSqlTitle = 'SQL 편집 - %s';
  SSqlGenerate = '자동 생성';
  SSqlRun = '실행';
  SSqlOk = '확인';
  SSqlCancel = '취소';
  SSqlGenerated = '%d개 만듦';
  SSqlToMapper = 'MyBatis 로 전환';
  SMapperTitle = 'MyBatis 편집 - %s';
  SMapperToClassic = '고전 SQL 로 전환';
  SMapperStatement = '문장';
  SMapperParams = '파라미터';
  SMapperSql = '만들어진 SQL';
  SMapperResult = '결과';
  SMapperStatements = '문장 %d개';
  SMapperNoStatement = '문장이 없습니다';
  SMapperMakeUnit = 'Pascal 유닛 만들기';
  SMapperUnitMade = '%s 를 만들었습니다';
  SSqlRefreshSchema = '스키마 새로고침';
  SSqlSchemaLoaded = '자동완성용 테이블 및 뷰 %d개를 읽었습니다';
  SSqlSchemaNoProvider = '스키마 조회를 지원하는 데이터베이스 드라이버가 없습니다';
  SDbTitle = '데이터베이스 연결 - %s';
  SDbConnection = '연결';
  SDbParameters = '드라이버 옵션';
  SDbPooling = '연결 풀';
  SDbTest = '연결 테스트';
  SDbTestOk = '연결에 성공했습니다.';
  SDbConnected = '현재 연결됨';
  SDbDisconnected = '현재 연결되지 않음';
  SDbDisconnect = '적용 시 현재 연결 닫기';
  SDbBrowse = '파일 선택…';
  SDbNoPool = '(공유 풀 없음)';
  SDbUriHint = 'URI를 입력하면 개별 접속 설정보다 우선합니다.';
  SDbParamsHint = '선택한 드라이버의 기본값입니다. 필요한 값만 수정하세요.';
  SDbPoolHint = '공유 풀을 선택하면 이 컴포넌트의 내장 풀 설정보다 우선합니다.';
  SDbInvalidNumber = '%s 값은 %d~%d 사이의 정수여야 합니다.';
  SDbInvalidPoolSize = '최소 연결 수는 최대 연결 수보다 클 수 없습니다.';

type
  { the query's own statement building (macros, parameters, a mapper's), which is its descendants' }
  TQueryStatement = class(TQuery)
  public
    function Statement(out AParams: TArray<TParamValue>): string;
  end;

  TQueryPreviewDialog = class(TForm)
  private
    FQuery: TComponent;
    FBaseFolder: string;
    FNames: TArray<string>;
    FEdits: TArray<TEdit>;
    FGrid: TGrid;
    FStatus: TLabel;
    procedure Build;
    procedure RunClick(ASender: TObject);
    procedure Run;
  public
    class procedure Execute(AQuery: TComponent; const ABaseFolder: string);
  end;

function TQueryStatement.Statement(out AParams: TArray<TParamValue>): string;
begin
  Result := BuildExecutionSQL(AParams);
end;

{$REGION 'the statement'}
function SqlPreviewRefusal(const ASql: string): string;
const
  Forbidden: array[0..18] of string = ('insert', 'update', 'delete', 'merge', 'upsert', 'drop', 'create', 'alter',
    'truncate', 'attach', 'detach', 'pragma', 'grant', 'revoke', 'exec', 'execute', 'call', 'into', 'vacuum');
begin
  var Words: TArray<string> := nil;
  var Ended := False;
  var At := 1;
  while At <= Length(ASql) do
  begin
    var Current := ASql[At];
    var Next := if At < Length(ASql) then ASql[At + 1] else #0;
    if (Current = '-') and (Next = '-') then
    begin
      while (At <= Length(ASql)) and (ASql[At] <> #10) do
        Inc(At);
    end
    else if (Current = '/') and (Next = '*') then
    begin
      Inc(At, 2);
      while (At < Length(ASql)) and not ((ASql[At] = '*') and (ASql[At + 1] = '/')) do
        Inc(At);
      Inc(At, 2);
    end
    else if Current <= ' ' then
      Inc(At)
    else if Current = ';' then
    begin
      Ended := True;
      Inc(At);
    end
    else
    begin
      if Ended then
        Exit(SRes(@SPreviewOneStatement));
      { a string or a quoted name: its words are not the statement's }
      if CharInSet(Current, ['''', '"', '`', '[']) then
      begin
        var Closing: Char := if Current = '[' then ']' else Current;
        Inc(At);
        while (At <= Length(ASql)) and (ASql[At] <> Closing) do
          Inc(At);
        Inc(At);
      end
      else if CharInSet(Current, ['A'..'Z', 'a'..'z', '_']) or (Current > #127) then
      begin
        var Start := At;
        while (At <= Length(ASql)) and (CharInSet(ASql[At], ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (ASql[At] > #127)) do
          Inc(At);
        Words := Words + [LowerCase(Copy(ASql, Start, At - Start))];
      end
      else
        Inc(At);
    end;
  end;

  if Length(Words) = 0 then
    Exit(SRes(@SPreviewEmptyStatement));
  if (Words[0] <> 'select') and (Words[0] <> 'with') then
    Exit(SRes(@SPreviewNotSelect));
  for var Word_ in Words do
    for var Bad in Forbidden do
      if Word_ = Bad then
        Exit(SRes(@SPreviewForbiddenWord, [UpperCase(Bad)]));
  Result := '';
end;
{$ENDREGION}

{$REGION 'running'}
{ a text typed for a parameter, as its type (unknown: a whole number as one, else text) }
procedure SetParamText(AParam: TParam; const AText: string);
begin
  var Number: Int64 := 0;
  if AText = '' then
  begin
    if AParam.DataType = ftUnknown then
      AParam.DataType := ftString;
    AParam.Clear;
  end
  else if AParam.DataType <> ftUnknown then
    AParam.Value := AText
  else if TryStrToInt64(AText, Number) then
    AParam.AsLargeInt := Number
  else
    AParam.AsString := AText;
end;

function StatementOf(AQuery: TQuery; AValues: TStrings; out AParams: TArray<TParamValue>;
  const ASql: string = ''): string;
begin
  var Probe := TQueryStatement.Create(nil);
  try
    if AQuery.Mapper.Active then
      { a mapper's statement: the same, from a copy, so the values given here are not left in the design }
      Probe.Mapper.Assign(AQuery.Mapper)
    else
    begin
      if ASql <> '' then
        Probe.SQL.Text := ASql
      else
        Probe.SQL.Assign(AQuery.SQL);
      for var I := 0 to Probe.Macros.Count - 1 do
        for var J := 0 to AQuery.Macros.Count - 1 do
          if SameText(AQuery.Macros[J].Name, Probe.Macros[I].Name) then
            Probe.Macros[I].Assign(AQuery.Macros[J]);
    end;
    for var I := 0 to Probe.Params.Count - 1 do
    begin
      var Param := Probe.Params[I];
      var Designed := AQuery.FindParam(Param.Name);
      if Assigned(Designed) then
        Param.Assign(Designed);
      if Assigned(AValues) and (AValues.IndexOfName(Param.Name) >= 0) then
        SetParamText(Param, AValues.Values[Param.Name]);
    end;
    { a value that is no parameter is a list of a foreach: its items by commas }
    if AQuery.Mapper.Active and Assigned(AValues) then
      for var I := 0 to AValues.Count - 1 do
      begin
        var At := Pos('=', AValues[I]);
        var ListName := if At > 0 then Copy(AValues[I], 1, At - 1) else '';
        if (ListName = '') or Assigned(Probe.FindParam(ListName)) or (Trim(Copy(AValues[I], At + 1, MaxInt)) = '') then
          Continue;
        var Items := Copy(AValues[I], At + 1, MaxInt).Split([',']);
        var Numbers: TArray<Int64> := nil;
        for var Item in Items do
        begin
          var Number: Int64 := 0;
          if not TryStrToInt64(Trim(Item), Number) then
          begin
            Numbers := nil;
            Break;
          end;
          Numbers := Numbers + [Number];
        end;
        if Length(Numbers) = Length(Items) then
          Probe.SetParamList(ListName, Numbers)
        else
        begin
          var Texts: TArray<string> := nil;
          for var Item in Items do
            Texts := Texts + [Trim(Item)];
          Probe.SetParamList(ListName, Texts);
        end;
      end;
    Result := Probe.Statement(AParams);
  finally
    Probe.Free;
  end;
end;

{ an SQLite database opened to read only: nothing can change it, and its journal mode stays }
function OpenReadOnlySQLite(ADatabase: TDatabase; const ABaseFolder: string): TSQLiteDatabase;
begin
  var Name := if ADatabase.URI <> '' then TDialects.ExtractPath(ADatabase.URI) else ADatabase.DatabaseName;
  if Name = '' then
    raise EDatabaseError.Create(SRes(@SPreviewNoDatabaseName));
  if TPath.IsRelativePath(Name) and (ABaseFolder <> '') then
    Name := ExpandFileName(IncludeTrailingPathDelimiter(ABaseFolder) + Name.Replace('/', '\'));
  if not FileExists(Name) then
    raise EDatabaseError.Create(SRes(@SPreviewNoFile, [Name]));

  var Opened := TSQLiteDatabase.Create;
  try
    var OpenName := if ADatabase.URI = '' then SQLitePathWithOptions(Name, ADatabase.Params, True) else Name;
    Opened.Open(OpenName, LumiSqlite_OPEN_READONLY, ADatabase.Password);
  except
    Opened.Free;
    raise;
  end;
  Result := Opened;
end;

{ a server's connection of the preview's own, from the designed database's settings }
function PreviewDatabaseOf(ADatabase: TDatabase): TDatabase;
begin
  Result := TDatabase.Create(nil);
  try
    Result.Driver := ADatabase.Driver;
    Result.DatabaseName := ADatabase.DatabaseName;
    Result.Server := ADatabase.Server;
    Result.Port := ADatabase.Port;
    Result.UserName := ADatabase.UserName;
    Result.Password := ADatabase.Password;
    Result.Params := ADatabase.Params;
    Result.URI := ADatabase.URI;
    { its own connection, closed with it: nothing of the preview stays in a shared pool }
    Result.Pooling.Enabled := False;
  except
    Result.Free;
    raise;
  end;
end;

function PreviewQueryText(AQuery: TComponent; const ABaseFolder: string; AValues: TStrings;
  AMaxRows: Integer; const ASql: string): TDataPreview;
begin
  Result := Default(TDataPreview);
  var Query := AQuery as TQuery;
  if Query.Database = nil then
    raise EDatabaseError.Create(SRes(@SPreviewNoDatabase));

  var Params: TArray<TParamValue>;
  var Sql := StatementOf(Query, AValues, Params, ASql).Trim;
  var Refusal := SqlPreviewRefusal(Sql);
  if Refusal <> '' then
    raise EDatabaseError.Create(Refusal);
  while Sql.EndsWith(';') do
    Sql := Sql.Substring(0, Sql.Length - 1).TrimRight;

  if Assigned(Query.Database.Pool) then
    raise EDatabaseError.Create(SRes(@SPreviewPooled));
  var Driver := Query.Database.Driver;
  { one row more than shown tells whether there are more; the others have no common way to say it in SQL }
  if Driver in [dbSQLite, dbPostgreSQL, dbMySQL] then
    Sql := 'SELECT * FROM (' + sLineBreak + Sql + sLineBreak + ') AS preview_rows LIMIT ' + IntToStr(AMaxRows + 1);

  var Database: TDatabase := nil;
  var Connection: IDatabaseConnection := nil;
  try
    if Driver = dbSQLite then
      Connection := TSQLiteConnection.Create(OpenReadOnlySQLite(Query.Database, ABaseFolder), True)
    else
    begin
      Database := PreviewDatabaseOf(Query.Database);
      Database.Connected := True;
      Connection := Database.Connection;
      Connection.BeginTransaction;
    end;

    try
      var Answer: TQueryResult := if Length(Params) > 0 then Connection.QueryResult(Sql, Params)
        else Connection.QueryResult(Sql);
      try
        if Answer = nil then
          Exit;
        if not Answer.Success then
          raise EDatabaseError.Create(Answer.ErrorMessage);
        for var Column in Answer.Columns do
          Result.Columns := Result.Columns + [Column.Name];
        var Count := Answer.RowCount;
        Result.More := Count > AMaxRows;
        if Result.More then
          Count := AMaxRows;
        SetLength(Result.Rows, Count);
        for var I := 0 to Count - 1 do
          Result.Rows[I] := Copy(Answer.Rows[I]);
      finally
        Answer.Free;
      end;
    finally
      if Driver <> dbSQLite then
        Connection.Rollback;
    end;
  finally
    Connection := nil;
    Database.Free;
  end;
end;

function PreviewQueryData(AQuery: TComponent; const ABaseFolder: string; AValues: TStrings;
  AMaxRows: Integer): TDataPreview;
begin
  Result := PreviewQueryText(AQuery, ABaseFolder, AValues, AMaxRows, '');
end;
{$ENDREGION}

{$REGION 'TQuerySqlDialog'}
{ a connection of its own that lists the tables; nil: the query has no database }
function SchemaProvider(AQuery: TQuery; const ABaseFolder: string): IDatabaseProvider;
begin
  Result := nil;
  var Database := AQuery.Database;
  if Database = nil then
    Exit;
  if Database.Dialect = TDialects.SQLite then
    Exit(TSQLiteDatabaseProvider.Create(OpenReadOnlySQLite(Database, ABaseFolder), True));
  var Factory := TDatabaseManager.Instance.GetFactory(Database.Dialect);
  if Factory = nil then
    raise EDatabaseError.Create(SRes(@SSqlSchemaNoProvider));
  Result := Factory.CreateProvider(Database.ConnectionURI, Database.Password);
end;

function RowKeyOfTable(AQuery: TQuery; const ABaseFolder, ATable: string): TArray<string>;
begin
  Result := nil;
  if ATable = '' then
    Exit;
  try
    var Provider := SchemaProvider(AQuery, ABaseFolder);
    if not Assigned(Provider) then
      Exit;
    var Parts: TArray<string>;
    if ATable.Contains('.') then
      Parts := TActualNames.Stored(Provider.Connection, Provider.Dialect, ATable)
    else
      Parts := [TActualNames.Table(Provider, ATable)];
    Result := TActualNames.PrimaryKey(Provider, Parts);
    if Result <> nil then
      Exit;

    { no primary key: a unique index will do here, where the programmer sees what is written. SQL Server answers for a
      table of another schema; the others know the tables of their own }
    if Length(Parts) = 1 then
      Result := Provider.GetRowKeyNames(Parts[0])
    else
    if Provider.Dialect.DialectName = 'mssql' then
      Result := Provider.GetRowKeyNames(TActualNames.Reference(Provider.Dialect, Parts));
  except
    { not known then, and the generator tells it }
    on Exception do
      Result := nil;
  end;
end;

{ the tables of the other schemas, from the answer of other_schema_columns, which comes in their order }
function OtherTables(const AAnswer: string): TArray<TSQLTableInfo>;
begin
  Result := nil;
  if AAnswer = '' then
    Exit;
  var Items := TJsonArray.Parse(AAnswer) as TJsonArray;
  try
    for var I := 0 to Items.Count - 1 do
    begin
      var Item := Items.O[I];
      if (Result = nil) or (Result[High(Result)].Schema <> Item.S['s']) or (Result[High(Result)].TableName <> Item.S['t']) then
      begin
        var Table := Default(TSQLTableInfo);
        Table.Schema := Item.S['s'];
        Table.TableName := Item.S['t'];
        Result := Result + [Table];
      end;
      var Column := Default(TSQLColumnInfo);
      Column.ColumnName := Item.S['c'];
      Column.DataType := Item.S['d'];
      Column.Nullable := True;
      Result[High(Result)].Columns := Result[High(Result)].Columns + [Column];
    end;
  finally
    Items.Free;
  end;
end;

type
  TQuerySqlDialog = class(TForm)
  private
    FQuery: TQuery;
    FBaseFolder: string;
    FContent: TPanel;
    FPages: TPageControl;
    FEditors: array[0..3] of TSQLEditor;
    FSchema: TSQLSchemaCache;
    FGrid: TGrid;
    FSplitter: TSplitter;
    FResultsRatio: Double;
    FStatus: TToolItem;
    FColumns: TArray<string>;
    { the columns that name a row of the SELECT's table: KeyFields, else what the database says; asked for once a table }
    FKeys: TArray<string>;
    FKeysOf: string;
    FSwitch: Boolean;
    procedure Build;
    procedure GenerateClick(ASender: TObject);
    procedure RunClick(ASender: TObject);
    procedure RefreshSchemaClick(ASender: TObject);
    procedure LayoutResults(ASender: TObject);
    procedure ResultsSplitterMoved(ASender: TObject);
    { the SELECT run: its rows shown, its columns known; False: it failed (why in the status) }
    function Run(AShowResults: Boolean): Boolean;
    { INSERT, UPDATE and DELETE from the SELECT; AOnlyEmpty: those with no text yet }
    procedure Generate(AOnlyEmpty: Boolean);
    procedure FindKeys;
  public
    destructor Destroy; override;
    { True: the statements were taken over by the query; ASwitch: on to the mapper's editor }
    class function Execute(AQuery: TQuery; const ABaseFolder: string; out ASwitch: Boolean): Boolean;
  end;

const
  SqlTabNames: array[0..3] of string = ('SELECT', 'INSERT', 'UPDATE', 'DELETE');

function EditorDialect(ADatabase: TDatabase): TSQLDialect;
begin
  Result := sdGeneric;
  if ADatabase = nil then
    Exit;
  var Dialect := ADatabase.Dialect;
  if Dialect = TDialects.SQLite then
    Result := sdSQLite
  else if Dialect = TDialects.PostgreSQL then
    Result := sdPostgreSQL
  else if Dialect = TDialects.MySQL then
    Result := sdMySQL
  else if Dialect = TDialects.Oracle then
    Result := sdOracle
  else if Dialect = TDialects.MSSQL then
    Result := sdSQLServer
  else if Dialect = TDialects.Firebird then
    Result := sdFirebird;
end;

destructor TQuerySqlDialog.Destroy;
begin
  if Assigned(FContent) then
    FContent.OnResize := nil;
  FreeAndNil(FSplitter);
  for var I := 0 to High(FEditors) do
    FEditors[I].Free;
  FSchema.Free;
  inherited;
end;

class function TQuerySqlDialog.Execute(AQuery: TQuery; const ABaseFolder: string; out ASwitch: Boolean): Boolean;
begin
  Result := False;
  ASwitch := False;
  var Dialog := TQuerySqlDialog.CreateNew(nil);
  try
    Dialog.ScaleForCurrentDPI;
    Dialog.FQuery := AQuery;
    Dialog.FBaseFolder := ABaseFolder;
    Dialog.Build;
    if Dialog.ShowModal <> mrOk then
      Exit;
    ASwitch := Dialog.FSwitch;

    var Texts: array[0..3] of string;
    for var I := 0 to 3 do
      Texts[I] := Dialog.FEditors[I].Lines.Text.TrimRight;
    { with a SELECT given, the others are made when they are empty: a run was not needed to have them }
    Result := (Texts[0] <> AQuery.SQL.Text.TrimRight) or (Texts[1] <> AQuery.SQLInsert.Text.TrimRight) or
      (Texts[2] <> AQuery.SQLUpdate.Text.TrimRight) or (Texts[3] <> AQuery.SQLDelete.Text.TrimRight);
    if not Result then
      Exit;
    AQuery.SQL.Text := Texts[0];
    AQuery.SQLInsert.Text := Texts[1];
    AQuery.SQLUpdate.Text := Texts[2];
    AQuery.SQLDelete.Text := Texts[3];
    { what ApplyUpdates needs to find the row again }
    var Table := SelectTable(Texts[0]);
    if AQuery.TableName = '' then
      AQuery.TableName := Table;
    if (AQuery.KeyFields = '') and (Table = Dialog.FKeysOf) then
      AQuery.KeyFields := string.Join(';', Dialog.FKeys);
  finally
    Dialog.Free;
  end;
end;

procedure TQuerySqlDialog.FindKeys;
begin
  var Table := SelectTable(FEditors[0].Lines.Text);
  if Table <> FKeysOf then
  begin
    FKeys := nil;
    FKeysOf := '';
  end;

  var Given: TArray<string> := nil;
  for var Key in FQuery.KeyFields.Split([',', ';']) do
    if Trim(Key) <> '' then
      Given := Given + [Trim(Key)];
  if Length(Given) > 0 then
  begin
    FKeys := Given;
    FKeysOf := Table;
    Exit;
  end;

  if (Table = '') or (Table = FKeysOf) then
    Exit;
  FKeys := RowKeyOfTable(FQuery, FBaseFolder, Table);
  if Length(FKeys) > 0 then
    FKeysOf := Table;
end;

procedure TQuerySqlDialog.Build;
begin
  Caption := SRes(@SSqlTitle, [FQuery.Name]);
  Width := ScaleValue(860);
  Height := ScaleValue(700);
  Position := poScreenCenter;
  BorderStyle := bsSizeable;

  var Toolbar := TToolBar.Create(Self);
  Toolbar.Parent := Self;
  Toolbar.SetBounds(ScaleValue(12), ScaleValue(4), ClientWidth - ScaleValue(24), ScaleValue(30));
  Toolbar.Anchors := [akLeft, akTop, akRight];
  var RunTool := Toolbar.AddButton('play', procedure begin RunClick(Self); end);
  RunTool.Caption := SRes(@SSqlRun);
  RunTool.Hint := RunTool.Caption + ' (F5)';
  RunTool.DisplayStyle := dsIconAndText;
  var GenerateTool := Toolbar.AddButton('code', procedure begin GenerateClick(Self); end);
  GenerateTool.Caption := SRes(@SSqlGenerate);
  GenerateTool.DisplayStyle := dsIconAndText;
  Toolbar.AddSeparator;
  var MapperTool := Toolbar.AddButton('code', procedure
    begin
      FSwitch := True;
      ModalResult := mrOk;
    end);
  MapperTool.Caption := SRes(@SSqlToMapper);
  MapperTool.DisplayStyle := dsIconAndText;
  Toolbar.AddSeparator;
  var RefreshTool := Toolbar.AddButton('refresh', procedure begin RefreshSchemaClick(Self); end);
  RefreshTool.Caption := SRes(@SSqlRefreshSchema);
  RefreshTool.DisplayStyle := dsIconAndText;
  RefreshTool.Enabled := Assigned(FQuery.Database);

  Toolbar.AddSpacer;
  FStatus := Toolbar.AddText('');

  FContent := TPanel.Create(Self);
  FContent.Parent := Self;
  FContent.SetBounds(ScaleValue(12), ScaleValue(36), ClientWidth - ScaleValue(24),
    ClientHeight - ScaleValue(88));
  FContent.Anchors := [akLeft, akTop, akRight, akBottom];
  FPages := TPageControl.Create(Self);
  FPages.Parent := FContent;
  FPages.Align := alClient;
  FPages.TabStyle := tsLine;
  FPages.TabPadding := 10;
  var Texts: array[0..3] of string;
  Texts[0] := FQuery.SQL.Text;
  Texts[1] := FQuery.SQLInsert.Text;
  Texts[2] := FQuery.SQLUpdate.Text;
  Texts[3] := FQuery.SQLDelete.Text;
  var Dialect := EditorDialect(FQuery.Database);
  var Language := case Dialect of
    sdSQLite: 'SQL - SQLite';
    sdPostgreSQL: 'SQL - PostgreSQL';
    sdMySQL: 'SQL - MySQL';
    sdOracle: 'SQL - Oracle';
    sdSQLServer: 'SQL - Transact';
    sdFirebird: 'SQL - Firebird';
  else 'SQL - Standard';
  FSchema := TSQLSchemaCache.Create;
  FSchema.Dialect := Dialect;
  var Metadata: ISQLMetadataProvider := TSQLSchemaCacheProvider.Create(FSchema);
  for var I := 0 to 3 do
  begin
    var Sheet := FPages.AddTab(SqlTabNames[I]);
    var Editor := TSQLEditor.Create(Self);
    FEditors[I] := Editor;
    Editor.Parent := Sheet;
    Editor.Align := alClient;
    Editor.Fonts.Text.Name := 'D2Coding';
    Editor.Dialect := Dialect;
    Editor.MetadataProvider := Metadata;
    Editor.SetLanguage(Language);
    Editor.Lines.Text := Texts[I];
  end;
  FPages.ActivePage := FPages.Pages[0];
  FEditors[0].OnExecute :=
    procedure(ASender: TObject; const ASql: string; AStartLine, AEndLine: Integer)
    begin
      RunClick(ASender);
    end;

  var CancelButton := TButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.Caption := SRes(@SSqlCancel);
  CancelButton.Cancel := True;
  CancelButton.ModalResult := mrCancel;
  CancelButton.SetBounds(ClientWidth - ScaleValue(108), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));
  CancelButton.Anchors := [akRight, akBottom];

  var OkButton := TButton.Create(Self);
  OkButton.Parent := Self;
  OkButton.Caption := SRes(@SSqlOk);
  OkButton.ModalResult := mrOk;
  OkButton.SetBounds(ClientWidth - ScaleValue(212), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));
  OkButton.Anchors := [akRight, akBottom];

  FGrid := TGrid.Create(Self);
  FGrid.Visible := False;
  FGrid.Parent := FContent;
  FGrid.Align := alBottom;
  FGrid.Options := FGrid.Options + [goReadOnly] - [goIndicator];

  FSplitter := TSplitter.Create(Self);
  FSplitter.Visible := False;
  FSplitter.Parent := FContent;
  FSplitter.Align := alBottom;
  FSplitter.HotZone := 8;
  FSplitter.LinkedControl := FGrid;
  FSplitter.OnMoved := ResultsSplitterMoved;
  FResultsRatio := 1 / 3;
  FContent.OnResize := LayoutResults;
end;

procedure TQuerySqlDialog.LayoutResults(ASender: TObject);
begin
  FSplitter.Visible := FGrid.Visible;
  if FGrid.Visible then
  begin
    var Area := Max(0, FContent.ClientHeight - FSplitter.Height);
    var Minimum := Min(ScaleValue(90), Area div 2);
    FSplitter.MinSize := Minimum;
    FSplitter.MaxSize := Area - Minimum;
    FGrid.Height := EnsureRange(Round(Area * FResultsRatio), Minimum, Area - Minimum);
  end;
end;

procedure TQuerySqlDialog.ResultsSplitterMoved(ASender: TObject);
begin
  var Area := FContent.ClientHeight - FSplitter.Height;
  if Area > 0 then
    FResultsRatio := FGrid.Height / Area;
end;

function TQuerySqlDialog.Run(AShowResults: Boolean): Boolean;
begin
  Result := False;
  var Select := FEditors[0].Lines.Text.Trim;
  if Select = '' then
  begin
    FStatus.Caption := SRes(@SPreviewEmptyStatement);
    if AShowResults then
    begin
      FGrid.Visible := False;
      LayoutResults(Self);
    end;
    Exit;
  end;
  try
    var Preview := PreviewQueryText(FQuery, FBaseFolder, nil, PreviewRows, Select);
    if AShowResults then
    begin
      FGrid.Columns.Clear;
      for var Column in Preview.Columns do
        FGrid.Columns.AddColumn(Column, ScaleValue(120));
      FGrid.FixedRows := 0;
      FGrid.RowCount := Length(Preview.Rows);
      for var I := 0 to High(Preview.Rows) do
        for var J := 0 to High(Preview.Rows[I]) do
          FGrid.Cells[J, I] := Preview.Rows[I][J];
      FGrid.Visible := True;
      LayoutResults(Self);
    end;
    FColumns := Preview.Columns;
    FStatus.Caption := if Preview.More then SRes(@SPreviewMoreRows, [Length(Preview.Rows)])
      else SRes(@SPreviewRowCount, [Length(Preview.Rows)]);
    Result := True;
  except
    on Failure: Exception do
    begin
      if AShowResults then
      begin
        FGrid.Visible := False;
        LayoutResults(Self);
      end;
      FStatus.Caption := Failure.Message;
    end;
  end;
end;

procedure TQuerySqlDialog.Generate(AOnlyEmpty: Boolean);
begin
  if Length(FColumns) = 0 then
    Exit;
  var Generated := Default(TModifySql);
  var Reason := '';
  FindKeys;
  if not GenerateModifySql(FEditors[0].Lines.Text, FColumns, FKeys, Generated, Reason) then
  begin
    FStatus.Caption := Reason;
    Exit;
  end;
  var Texts: array[1..3] of string;
  Texts[1] := Generated.Insert;
  Texts[2] := Generated.Update;
  Texts[3] := Generated.Delete;
  var Made := 0;
  for var I := 1 to 3 do
    if (Texts[I] <> '') and ((not AOnlyEmpty) or (Trim(FEditors[I].Lines.Text) = '')) then
    begin
      FEditors[I].Lines.Text := Texts[I];
      Inc(Made);
    end;
  FStatus.Caption := if (Reason <> '') and ((not AOnlyEmpty) or (Trim(FEditors[3].Lines.Text) = '')) then Reason
    else FStatus.Caption + '  ' + SRes(@SSqlGenerated, [Made]);
end;

procedure TQuerySqlDialog.GenerateClick(ASender: TObject);
begin
  { the columns come from a run of the SELECT }
  if Run(False) then
    Generate(False);
end;

procedure TQuerySqlDialog.RunClick(ASender: TObject);
begin
  { a SELECT run is also how the empty ones are filled: INSERT, UPDATE, DELETE appear without asking }
  if Run(True) then
    Generate(True);
end;

procedure TQuerySqlDialog.RefreshSchemaClick(ASender: TObject);
begin
  try
    var Provider := SchemaProvider(FQuery, FBaseFolder);
    if Provider = nil then
      Exit;
    var Tables := Provider.GetTables;
    var Unread := '';
    var Metadata: TArray<TSQLTableInfo>;
    SetLength(Metadata, Length(Tables));
    for var I := 0 to High(Tables) do
    begin
      Metadata[I].Schema := Tables[I].SchemaName;
      Metadata[I].TableName := Tables[I].Name;
      Metadata[I].TableType := Tables[I].TableType;
      { a view that no longer works is completed without its columns, and the rest with theirs }
      var Columns: TArray<TNavColumnInfo> := nil;
      try
        Columns := Provider.GetColumns(TDBProviderHelper.TableReference(Tables[I]));
      except
        on Failure: Exception do
          if Unread = '' then
            Unread := '. ' + Failure.Message;
      end;
      SetLength(Metadata[I].Columns, Length(Columns));
      for var J := 0 to High(Columns) do
      begin
        Metadata[I].Columns[J].ColumnName := Columns[J].Name;
        Metadata[I].Columns[J].DataType := Columns[J].ColType;
        Metadata[I].Columns[J].Nullable := not Columns[J].NotNull;
        Metadata[I].Columns[J].IsPK := Columns[J].PK > 0;
        Metadata[I].Columns[J].FKTable := Columns[J].FKTable;
        Metadata[I].Columns[J].FKColumn := Columns[J].FKColumn;
      end;
    end;
    { the lists above hold the tables of the default schema only, except those of SQL Server and ODBC }
    var DefaultSchema := Provider.SendCommand('current_schema');
    for var Page in FEditors do
      Page.DefaultSchema := DefaultSchema;
    var Others: TArray<TSQLTableInfo> := nil;
    if (Tables = nil) or (Tables[0].SchemaName = '') then
      Others := OtherTables(Provider.SendCommand('other_schema_columns'));

    FSchema.Clear;
    { first: a table of the default schema takes the place of one with its name }
    for var Table in Others do
      FSchema.AddTable(Table);
    for var Table in Metadata do
      FSchema.AddTable(Table);
    FStatus.Caption := SRes(@SSqlSchemaLoaded, [Length(Metadata)]) + Unread;
  except
    on Failure: Exception do
      FStatus.Caption := Failure.Message;
  end;
end;
{$ENDREGION}

{$REGION 'TDatabaseConnectionDialog'}
type
  TDatabaseField = (dfUri, dfServer, dfPort, dfDatabase, dfUser, dfPassword,
    dfMinPool, dfMaxPool, dfIdleTimeout, dfAcquireTimeout);

  TDatabaseConnectionDialog = class(TForm)
  private
    FDatabase: TDatabase;
    FBaseFolder: string;
    FFields: array[TDatabaseField] of TEdit;
    FDriver, FPool: TComboBox;
    FParams: TValueListEditor;
    FImplicitOptions: TArray<string>;
    FDriverOptions: array[TDatabaseDriver] of TArray<string>;
    FDriverPorts: array[TDatabaseDriver] of string;
    FEditedDriver: TDatabaseDriver;
    FUsePooling, FValidate, FDisconnect: TCheckBox;
    FPages: TPageControl;
    FOptionsPage: TPageTabSheet;
    FStatus: TLabel;
    { a failure in full: it may be longer than the line of FStatus, and it can be copied }
    FFailure: TMemo;
    FBrowse: TButton;
    FChanged: Boolean;
    procedure AddLabel(APage: TPageTabSheet; const AText: string; ALeft, ATop, AWidth: Integer);
    procedure AddField(APage: TPageTabSheet; AField: TDatabaseField; const AValue: string;
      ALeft, ATop, AWidth: Integer);
    procedure Build;
    procedure BrowseClick(Sender: TObject);
    procedure DriverChanged(Sender: TObject);
    procedure LoadOptions;
    procedure RefreshDefaults;
    procedure OptionChanged(ASender: TObject; AIndex: Integer; const AKey, AValue: string);
    function DefaultOption(const AName: string): string;
    function WrittenOption(const AName: string): string;
    function OptionWritten(AIndex: Integer): Boolean;
    function OptionIndex(const AName: string): Integer;
    function OptionLines: TArray<string>;
    procedure ShowStatus(const AText: string);
    procedure ShowFailure(const AText: string);
    procedure ShowOptionToChange(const AText: string);
    procedure TestClick(Sender: TObject);
    procedure ApplyClick(Sender: TObject);
    function ReadDraft: TDatabase;
  public
    class function Execute(ADatabase: TDatabase; const ABaseFolder: string): Boolean;
  end;

const
  DatabaseFieldNames: array[TDatabaseField] of string = ('URI', 'Server', 'Port', 'DatabaseName',
    'UserName', 'Password', 'MinPoolSize', 'MaxPoolSize', 'IdleTimeoutMs', 'AcquireTimeoutMs');
  DatabaseDefaultPorts: array[TDatabaseDriver] of Integer = (0, 5432, 3306, 1521, 1433, 0, 3050);
  { how much taller the window is while it shows a failure }
  FailureHeight = 84;

{ one of Microsoft's drivers for SQL Server: these are given encrypt and trustservercertificate when the options have
  none (SqlServerDriverOf of lumiodbc_util.cpp) }
function IsSqlServerDriver(const AName: string): Boolean;
begin
  Result := SameText(AName, ODBC_SQLSERVER_OLD) or AName.StartsWith('SQL Server Native Client', True) or
    (AName.StartsWith('ODBC Driver ', True) and AName.EndsWith(' for SQL Server', True));
end;

class function TDatabaseConnectionDialog.Execute(ADatabase: TDatabase; const ABaseFolder: string): Boolean;
begin
  var Dialog := TDatabaseConnectionDialog.CreateNew(nil);
  try
    Dialog.ScaleForCurrentDPI;
    Dialog.FDatabase := ADatabase;
    Dialog.FBaseFolder := ABaseFolder;
    Dialog.Build;
    Result := (Dialog.ShowModal = mrOk) and Dialog.FChanged;
  finally
    Dialog.Free;
  end;
end;

procedure TDatabaseConnectionDialog.AddLabel(APage: TPageTabSheet; const AText: string;
  ALeft, ATop, AWidth: Integer);
begin
  var LabelControl := TLabel.Create(Self);
  LabelControl.Parent := APage;
  LabelControl.Caption := AText;
  LabelControl.SetBounds(ScaleValue(ALeft), ScaleValue(ATop), ScaleValue(AWidth), ScaleValue(19));
end;

procedure TDatabaseConnectionDialog.AddField(APage: TPageTabSheet; AField: TDatabaseField;
  const AValue: string; ALeft, ATop, AWidth: Integer);
begin
  AddLabel(APage, DatabaseFieldNames[AField], ALeft, ATop, AWidth);
  var Edit := TEdit.Create(Self);
  Edit.Parent := APage;
  if AField = dfPassword then
    Edit.PasswordChar := '*';
  Edit.Text := AValue;
  Edit.SetBounds(ScaleValue(ALeft), ScaleValue(ATop + 19), ScaleValue(AWidth), ScaleValue(26));
  FFields[AField] := Edit;
end;

procedure TDatabaseConnectionDialog.Build;
begin
  Caption := SRes(@SDbTitle, [FDatabase.Name]);
  Width := ScaleValue(644);
  Height := ScaleValue(396);
  BorderStyle := bsDialog;
  Position := poScreenCenter;

  FPages := TPageControl.Create(Self);
  FPages.Parent := Self;
  FPages.TabStyle := tsLine;
  FPages.TabPadding := 10;
  FPages.SetBounds(ScaleValue(12), ScaleValue(6), ClientWidth - ScaleValue(24), ScaleValue(314));
  var Connection := FPages.AddTab(SRes(@SDbConnection));
  var Params := FPages.AddTab(SRes(@SDbParameters));
  FOptionsPage := Params;
  var Pooling := FPages.AddTab(SRes(@SDbPooling));
  FPages.ActivePage := Connection;

  AddLabel(Connection, 'Driver', 16, 12, 190);
  FDriver := TComboBox.Create(Self);
  FDriver.Parent := Connection;
  for var Name in ['SQLite', 'PostgreSQL', 'MySQL', 'Oracle', 'SQL Server', 'ODBC', 'Firebird'] do
    FDriver.Items.Add(Name);
  FDriver.ItemIndex := Ord(FDatabase.Driver);
  FDriver.SetBounds(ScaleValue(16), ScaleValue(31), ScaleValue(190), ScaleValue(26));
  AddField(Connection, dfServer, FDatabase.Server, 218, 12, 270);
  AddField(Connection, dfPort, IntToStr(FDatabase.Port), 500, 12, 104);
  AddField(Connection, dfDatabase, FDatabase.DatabaseName, 16, 66, 474);
  AddField(Connection, dfUser, FDatabase.UserName, 16, 120, 288);
  AddField(Connection, dfPassword, FDatabase.Password, 316, 120, 288);
  AddField(Connection, dfUri, FDatabase.URI, 16, 174, 588);
  AddLabel(Connection, SRes(@SDbUriHint), 16, 222, 588);

  FBrowse := TButton.Create(Self);
  FBrowse.Parent := Connection;
  FBrowse.Caption := SRes(@SDbBrowse);
  FBrowse.SetBounds(ScaleValue(500), ScaleValue(85), ScaleValue(104), ScaleValue(26));
  FBrowse.OnClick := BrowseClick;
  FFields[dfUri].OnChange := DriverChanged;

  FDisconnect := TCheckBox.Create(Self);
  FDisconnect.Parent := Connection;
  FDisconnect.Caption := SRes(@SDbDisconnect);
  FDisconnect.SetBounds(ScaleValue(16), ScaleValue(247), ScaleValue(400), ScaleValue(24));
  FDisconnect.Visible := FDatabase.Connected;

  AddLabel(Params, SRes(@SDbParamsHint), 16, 12, 588);
  FParams := TValueListEditor.Create(Self);
  FParams.Parent := Params;
  FParams.KeyWidth := 195;
  FParams.ShowClearButton := True;
  FParams.SetBounds(ScaleValue(16), ScaleValue(36), ScaleValue(588), ScaleValue(235));
  FEditedDriver := FDatabase.Driver;
  FDriverOptions[FEditedDriver] := FDatabase.Params.ToStringArray;
  LoadOptions;
  FParams.OnValueChanged := OptionChanged;
  FDriver.OnChange := DriverChanged;
  DriverChanged(nil);

  AddLabel(Pooling, 'Pool', 16, 12, 588);
  FPool := TComboBox.Create(Self);
  FPool.Parent := Pooling;
  FPool.SetBounds(ScaleValue(16), ScaleValue(31), ScaleValue(588), ScaleValue(26));
  FPool.Items.Add(SRes(@SDbNoPool));
  if Assigned(FDatabase.Owner) then
    for var I := 0 to FDatabase.Owner.ComponentCount - 1 do
    begin
      var Candidate := FDatabase.Owner.Components[I];
      if (Candidate is TDBPool) and (Candidate.Name <> '') then
        FPool.Items.AddObject(Candidate.Name, Candidate);
    end;
  var PoolIndex := FPool.Items.IndexOfObject(FDatabase.Pool);
  if Assigned(FDatabase.Pool) and (PoolIndex < 0) then
    PoolIndex := FPool.Items.AddObject(FDatabase.Pool.Name, FDatabase.Pool);
  FPool.ItemIndex := Max(0, PoolIndex);
  AddLabel(Pooling, SRes(@SDbPoolHint), 16, 64, 588);
  FUsePooling := TCheckBox.Create(Self);
  FUsePooling.Parent := Pooling;
  FUsePooling.Caption := 'Pooling.Enabled';
  FUsePooling.Checked := FDatabase.Pooling.Enabled;
  FUsePooling.SetBounds(ScaleValue(16), ScaleValue(94), ScaleValue(288), ScaleValue(24));
  AddField(Pooling, dfMinPool, IntToStr(FDatabase.Pooling.MinPoolSize), 16, 132, 288);
  AddField(Pooling, dfMaxPool, IntToStr(FDatabase.Pooling.MaxPoolSize), 316, 132, 288);
  AddField(Pooling, dfIdleTimeout, IntToStr(FDatabase.Pooling.IdleTimeoutMs), 16, 186, 288);
  AddField(Pooling, dfAcquireTimeout, IntToStr(FDatabase.Pooling.AcquireTimeoutMs), 316, 186, 288);
  FValidate := TCheckBox.Create(Self);
  FValidate.Parent := Pooling;
  FValidate.Caption := 'ValidateOnAcquire';
  FValidate.Checked := FDatabase.Pooling.ValidateOnAcquire;
  FValidate.SetBounds(ScaleValue(316), ScaleValue(94), ScaleValue(288), ScaleValue(24));

  FStatus := TLabel.Create(Self);
  FStatus.Parent := Self;
  FStatus.Caption := if FDatabase.Connected then SRes(@SDbConnected) else SRes(@SDbDisconnected);
  FStatus.SetBounds(ScaleValue(14), ScaleValue(326), ClientWidth - ScaleValue(28), ScaleValue(22));
  FFailure := TMemo.Create(Self);
  FFailure.Parent := Self;
  FFailure.Visible := False;
  FFailure.ReadOnly := True;
  FFailure.WordWrap := True;
  FFailure.ScrollBars := ssVertical;
  FFailure.SetBounds(ScaleValue(12), ScaleValue(324), ClientWidth - ScaleValue(24), ScaleValue(20 + FailureHeight));
  var TestButton := TButton.Create(Self);
  TestButton.Parent := Self;
  TestButton.Caption := SRes(@SDbTest);
  TestButton.OnClick := TestClick;
  TestButton.SetBounds(ScaleValue(14), ClientHeight - ScaleValue(42), ScaleValue(126), ScaleValue(30));
  TestButton.Anchors := [akLeft, akBottom];
  var CancelButton := TButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.Caption := SRes(@SSqlCancel);
  CancelButton.Cancel := True;
  CancelButton.ModalResult := mrCancel;
  CancelButton.SetBounds(ClientWidth - ScaleValue(108), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));
  var ApplyButton := TButton.Create(Self);
  ApplyButton.Parent := Self;
  ApplyButton.Caption := SRes(@SSqlOk);
  ApplyButton.OnClick := ApplyClick;
  ApplyButton.SetBounds(ClientWidth - ScaleValue(212), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));
  ApplyButton.Anchors := [akLeft, akBottom];
  CancelButton.Anchors := [akLeft, akBottom];
end;

procedure TDatabaseConnectionDialog.DriverChanged(Sender: TObject);
begin
  if FDriver.ItemIndex < 0 then
    Exit;
  var Driver := TDatabaseDriver(FDriver.ItemIndex);
  if FEditedDriver <> Driver then
  begin
    FDriverOptions[FEditedDriver] := OptionLines;
    FDriverPorts[FEditedDriver] := FFields[dfPort].Text;
    var Port := FDriverPorts[Driver];
    FFields[dfPort].Text := if Port <> '' then Port else IntToStr(DatabaseDefaultPorts[Driver]);
    FEditedDriver := Driver;
    LoadOptions;
  end;
  FBrowse.Enabled := (FDriver.ItemIndex = Ord(dbSQLite)) and (FFields[dfUri].Text.Trim = '');
end;

function TDatabaseConnectionDialog.OptionIndex(const AName: string): Integer;
begin
  for var I := 0 to FParams.Items.Count - 1 do
    if SameText(FParams.Items[I].Key, AName) then
      Exit(I);
  Result := -1;
end;

function TDatabaseConnectionDialog.OptionLines: TArray<string>;
begin
  Result := nil;
  for var I := 0 to FParams.Items.Count - 1 do
  begin
    var Item := FParams.Items[I];
    if OptionWritten(I) then
      Result := Result + [Item.Key + '=' + Item.Value];
  end;
end;

{ the value of an option that is written; '' for one that is not, or whose row shows only what it is by default }
function TDatabaseConnectionDialog.WrittenOption(const AName: string): string;
begin
  var Index := OptionIndex(AName);
  Result := if (Index < 0) or not OptionWritten(Index) then '' else Trim(FParams.Items[Index].Value);
end;

{ an emptied option is one that is not written, unless the design has it empty }
function TDatabaseConnectionDialog.OptionWritten(AIndex: Integer): Boolean;
begin
  var Item := FParams.Items[AIndex];
  var Line := Item.Key + '=' + Item.Value;
  Result := (IndexStr(Line, FImplicitOptions) < 0) and
    ((Item.Value <> '') or (IndexStr(Line, FDriverOptions[FEditedDriver]) >= 0));
end;

{ what the driver does without the option, beside the options that are written }
function TDatabaseConnectionDialog.DefaultOption(const AName: string): string;
begin
  Result := '';
  if SameText(AName, 'dual') then
    Exit('0');

  case FEditedDriver of
    dbSQLite:
      if SameText(AName, 'mode') then
        Result := 'rwc'
      else if SameText(AName, 'cache') then
        Result := 'private';
    dbPostgreSQL:
      if SameText(AName, 'sslmode') then
        Result := if WrittenOption('ssl') = '1' then 'require' else 'prefer';
    dbMySQL:
      { as ResolveTlsMode of lumimysql.cpp: ssl=1 and sslca are verify-full too }
      if SameText(AName, 'sslmode') then
        Result := if WrittenOption('sslverify') = '0' then 'require' else 'verify-full';
    dbOracle:
      if SameText(AName, 'sysdba') then
        Result := '0';
    dbSQLServer, dbODBC:
      begin
        { as BuildOdbcConnStr of lumiodbc_util.cpp: a DSN and another database's driver are given nothing }
        var Driver := WrittenOption('driver').Replace('+', ' ');
        if (Driver = '') and (WrittenOption('dsn') = '') then
          Driver := TOdbcDrivers.SqlServerDriver;
        if SameText(AName, 'driver') then
          Result := Driver
        else if SameText(AName, 'encrypt') and IsSqlServerDriver(Driver) then
          Result := 'yes'
        else if SameText(AName, 'trustservercertificate') and IsSqlServerDriver(Driver) and
          not SameText(Driver, ODBC_SQLSERVER_OLD) then
          Result := 'no';
      end;
    dbFirebird:
      if SameText(AName, 'charset') then
        Result := 'UTF8'
      else if SameText(AName, 'isolation') then
        Result := 'read committed';
  end;
end;

{ the rows of options that are not written show what the others make of them }
procedure TDatabaseConnectionDialog.RefreshDefaults;
begin
  var Rows: TArray<Integer> := nil;
  for var I := 0 to FParams.Items.Count - 1 do
    if not OptionWritten(I) then
      Rows := Rows + [I];

  var Values: TArray<string> := nil;
  for var Row in Rows do
    Values := Values + [DefaultOption(FParams.Items[Row].Key)];

  FImplicitOptions := nil;
  for var I := 0 to High(Rows) do
  begin
    FParams.SetValue(Rows[I], Values[I]);
    FImplicitOptions := FImplicitOptions + [FParams.Items[Rows[I]].Key + '=' + Values[I]];
  end;
end;

procedure TDatabaseConnectionDialog.OptionChanged(ASender: TObject; AIndex: Integer; const AKey, AValue: string);
begin
  RefreshDefaults;
end;

procedure TDatabaseConnectionDialog.LoadOptions;
  procedure AddOption(const AName: string; const AChoices: string = '');
  begin
    var Index := OptionIndex(AName);
    if Index < 0 then
    begin
      Index := FParams.Items.Count;
      FParams.AddItem(AName, '');
      FImplicitOptions := FImplicitOptions + [AName + '='];
    end;
    if AChoices <> '' then
      FParams.SetItemEditor(Index, vekCombo, AChoices);
  end;

  { an older spelling: only where it is written }
  procedure AddWritten(const AName, AChoices: string);
  begin
    if OptionIndex(AName) >= 0 then
      AddOption(AName, AChoices);
  end;
begin
  FParams.Clear;
  FImplicitOptions := nil;
  for var Line in FDriverOptions[FEditedDriver] do
  begin
    var At := Pos('=', Line);
    if At > 1 then
      FParams.AddItem(Trim(Copy(Line, 1, At - 1)), Copy(Line, At + 1, MaxInt));
  end;
  case FEditedDriver of
    dbSQLite:
      begin
        AddOption('mode', 'ro;rw;rwc');
        AddOption('cache', 'private;shared');
      end;
    dbPostgreSQL:
      begin
        AddOption('sslmode', 'disable;allow;prefer;require;verify-ca;verify-full');
        AddOption('ssl', '0;1');
        AddOption('sslrootcert');
        AddOption('schema');
        AddOption('options');
        AddOption('dual', '0;1');
      end;
    dbMySQL:
      begin
        AddOption('sslmode', 'disable;prefer;require;verify-full');
        AddOption('sslca');
        AddWritten('ssl', '0;1');
        AddWritten('sslverify', '0;1');
        AddOption('dual', '0;1');
      end;
    dbOracle:
      begin
        AddOption('sysdba', '0;1');
        AddOption('dual', '0;1');
      end;
    dbSQLServer, dbODBC:
      begin
        var Drivers := '';
        for var Name in TOdbcDrivers.Installed do
          if (FEditedDriver = dbODBC) or IsSqlServerDriver(Name) then
            Drivers := Drivers + (if Drivers = '' then '' else ';') + Name;
        AddOption('encrypt', 'yes;no');
        AddOption('trustservercertificate', 'yes;no');
        AddOption('driver', Drivers);
        AddOption('dsn');
        AddOption('trusted_connection', 'yes');
        AddOption('trusted', 'yes');
      end;
    dbFirebird:
      begin
        AddOption('charset', 'UTF8;WIN1252;WIN1254;ISO8859_1;KSC_5601;NONE');
        AddOption('role');
        AddOption('client', 'library');
        AddOption('encryption', 'required');
        AddOption('isolation', 'read committed;snapshot');
        AddOption('locktimeout');
      end;
  end;
  RefreshDefaults;
end;

procedure TDatabaseConnectionDialog.BrowseClick(Sender: TObject);
begin
  var Dialog := TFileOpenDialog.Create(nil);
  try
    Dialog.InitialDir := FBaseFolder;
    Dialog.FileName := FFields[dfDatabase].Text;
    Dialog.Filter := 'SQLite (*.db;*.sqlite;*.sqlite3)|*.db;*.sqlite;*.sqlite3|*.*|*.*';
    if Dialog.Execute(Handle) then
      FFields[dfDatabase].Text := Dialog.FileName;
  finally
    Dialog.Free;
  end;
end;

function TDatabaseConnectionDialog.ReadDraft: TDatabase;
  function ReadNumber(AField: TDatabaseField; AMin, AMax: Integer): Integer;
  begin
    if not TryStrToInt(FFields[AField].Text, Result) or (Result < AMin) or (Result > AMax) then
      raise EDatabaseError.Create(SRes(@SDbInvalidNumber, [DatabaseFieldNames[AField], AMin, AMax]));
  end;
begin
  Result := TDatabase.Create(nil);
  try
    Result.Driver := TDatabaseDriver(FDriver.ItemIndex);
    Result.URI := FFields[dfUri].Text.Trim;
    Result.Server := FFields[dfServer].Text;
    Result.Port := ReadNumber(dfPort, 0, 65535);
    Result.DatabaseName := FFields[dfDatabase].Text;
    Result.UserName := FFields[dfUser].Text;
    Result.Password := FFields[dfPassword].Text;
    for var Line in OptionLines do
      Result.Params.Add(Line);
    if FPool.ItemIndex > 0 then
      Result.Pool := TDBPool(FPool.Items.Objects[FPool.ItemIndex]);
    Result.Pooling.Enabled := FUsePooling.Checked;
    Result.Pooling.MinPoolSize := ReadNumber(dfMinPool, 0, MaxInt);
    Result.Pooling.MaxPoolSize := ReadNumber(dfMaxPool, 1, MaxInt);
    if Result.Pooling.MinPoolSize > Result.Pooling.MaxPoolSize then
      raise EDatabaseError.Create(SRes(@SDbInvalidPoolSize));
    Result.Pooling.IdleTimeoutMs := ReadNumber(dfIdleTimeout, 0, MaxInt);
    Result.Pooling.AcquireTimeoutMs := ReadNumber(dfAcquireTimeout, 0, MaxInt);
    Result.Pooling.ValidateOnAcquire := FValidate.Checked;
  except
    Result.Free;
    raise;
  end;
end;

procedure TDatabaseConnectionDialog.ShowStatus(const AText: string);
begin
  FStatus.Caption := AText;
  if FFailure.Visible then
  begin
    FFailure.Visible := False;
    Height := Height - ScaleValue(FailureHeight);
  end;
  FStatus.Visible := True;
end;

procedure TDatabaseConnectionDialog.ShowFailure(const AText: string);
begin
  FFailure.Text := AText;
  FFailure.SelStart := 0;
  if not FFailure.Visible then
  begin
    FStatus.Visible := False;
    Height := Height + ScaleValue(FailureHeight);
    FFailure.Visible := True;
  end;
end;

{ the drivers' errors end with what to write where ("add trustservercertificate=yes"): the first option they name is
  selected, or the address it goes into }
procedure TDatabaseConnectionDialog.ShowOptionToChange(const AText: string);
begin
  { a shared pool has an address of its own, not edited here }
  if FPool.ItemIndex > 0 then
    Exit;

  var Named := TRegEx.Match(AText, '\b(sslmode|sslca|sslverify|ssl|encrypt|trustservercertificate)=', [roIgnoreCase]);
  if not Named.Success then
    Exit;

  if FFields[dfUri].Text.Trim <> '' then
  begin
    FPages.ActivePage := FPages.Pages[0];
    FFields[dfUri].SetFocus;
    { not the whole address selected: the option goes at its end }
    FFields[dfUri].SelStart := Length(FFields[dfUri].Text);
    Exit;
  end;

  var Index := OptionIndex(Named.Groups[1].Value);
  if Index < 0 then
    Exit;
  FPages.ActivePage := FOptionsPage;
  FParams.SelectedRow := Index;
  FParams.SetFocus;
end;

procedure TDatabaseConnectionDialog.TestClick(Sender: TObject);
begin
  try
    var Draft := autofree ReadDraft;
    var Dialect := Draft.Dialect;
    if Assigned(Draft.Pool) then
    begin
      Draft.URI := Draft.Pool.URI;
      Draft.Password := Draft.Pool.Password;
      Dialect := Draft.Pool.Dialect;
      if Dialect = '' then
        Dialect := Draft.Dialect;
    end;
    if SameText(Dialect, TDialects.SQLite) then
    begin
      var Connection := OpenReadOnlySQLite(Draft, FBaseFolder);
      Connection.Free;
    end
    else
    begin
      var Factory := TDatabaseManager.Instance.GetFactory(Dialect);
      if Factory = nil then
        raise EDatabaseError.Create(SRes(@SSqlSchemaNoProvider));
      var Connection := Factory.CreateProvider(Draft.ConnectionURI, Draft.Password);
      Connection := nil;
    end;
    ShowStatus(SRes(@SDbTestOk));
  except
    on Failure: Exception do
    begin
      ShowFailure(Failure.Message);
      ShowOptionToChange(Failure.Message);
    end;
  end;
end;

procedure TDatabaseConnectionDialog.ApplyClick(Sender: TObject);
begin
  try
    var Draft := autofree ReadDraft;
    var Current := FDatabase;
    var Before := Current.Pooling;
    var After := Draft.Pooling;
    var SettingsChanged := (Current.Driver <> Draft.Driver) or (Current.URI <> Draft.URI) or
      (Current.Server <> Draft.Server) or (Current.Port <> Draft.Port) or
      (Current.DatabaseName <> Draft.DatabaseName) or (Current.UserName <> Draft.UserName) or
      (Current.Password <> Draft.Password) or (Current.Params.Text <> Draft.Params.Text) or
      (Current.Pool <> Draft.Pool) or (Before.Enabled <> After.Enabled) or
      (Before.MinPoolSize <> After.MinPoolSize) or (Before.MaxPoolSize <> After.MaxPoolSize) or
      (Before.IdleTimeoutMs <> After.IdleTimeoutMs) or (Before.AcquireTimeoutMs <> After.AcquireTimeoutMs) or
      (Before.ValidateOnAcquire <> After.ValidateOnAcquire);
    var Disconnect := Current.Connected and (SettingsChanged or FDisconnect.Checked);
    if Disconnect then
      Current.Connected := False;
    if SettingsChanged then
    begin
      Current.Driver := Draft.Driver;
      Current.URI := Draft.URI;
      Current.Server := Draft.Server;
      Current.Port := Draft.Port;
      Current.DatabaseName := Draft.DatabaseName;
      Current.UserName := Draft.UserName;
      Current.Password := Draft.Password;
      Current.Params.Assign(Draft.Params);
      if Current.Pool <> Draft.Pool then
        Current.Pool := Draft.Pool;
      Current.Pooling.Assign(Draft.Pooling);
    end;
    FChanged := SettingsChanged or Disconnect;
    ModalResult := mrOk;
  except
    on Failure: Exception do
      ShowFailure(Failure.Message);
  end;
end;

function EditDatabaseProperty(AComponent: TComponent): Boolean;
begin
  Result := TDatabaseConnectionDialog.Execute(AComponent as TDatabase, DesignBaseFolderOf(AComponent));
end;
{$ENDREGION}

{$REGION 'TQueryMapperDialog'}
type
  { the editor of a query that works with a MyBatis mapper: the XML with its colors, the statement chosen from its
    ids, sample values for the parameters, the SQL it makes with them and what it returns }
  TQueryMapperDialog = class(TForm)
  private
    FQuery: TQuery;
    FWork: TQuery;
    FBaseFolder: string;
    FXml: TCodeEditor;
    FIds: TComboBox;
    FPages: TPageControl;
    FParams: TValueListEditor;
    FSqlView: TMemo;
    FGrid: TGrid;
    FStatus: TToolItem;
    FSwitch: Boolean;
    FRemembered: TStringList;
    FLoading: Boolean;
    procedure Build;
    procedure XmlChanged(ASender: TObject);
    procedure IdChanged(ASender: TObject);
    procedure ValueChanged(ASender: TObject; AIndex: Integer; const AKey, AValue: string);
    procedure SwitchClick;
    procedure MakeUnitClick;
    function RunClick: Boolean;
    { what the XML says now: its ids and the statement's parameters; a fault is the status }
    procedure Reload;
    procedure LoadParams(const ANames, ALists: TArray<string>);
    { name=text of the sample values (a list's name without its brackets) }
    function SampleValues: TStringList;
    { the statement with the sample values: its SQL and what is bound }
    procedure ShowSql;
    function CurrentId: string;
  public
    destructor Destroy; override;
    { True: the mapper was changed; ASwitch: back to the classic SQL }
    class function Execute(AQuery: TQuery; const ABaseFolder: string; out ASwitch: Boolean): Boolean;
  end;

{ the collection names of the statement ('ids' of <foreach collection="ids">): the lists it wants }
function CollectionsOf(const AXml, AId: string): TArray<string>;
begin
  Result := nil;
  var Local := AId;
  if Pos('.', Local) > 0 then
    Local := Copy(Local, LastDelimiter('.', Local) + 1, MaxInt);
  var Body := AXml;
  if Local <> '' then
  begin
    var Found := TRegEx.Match(AXml, '<(select|insert|update|delete)\b[^>]*\bid\s*=\s*"' + TRegEx.Escape(Local) +
      '"[^>]*>(.*?)</\1>', [roIgnoreCase, roSingleLine]);
    if not Found.Success then
      Exit;
    Body := Found.Groups[2].Value;
  end;
  for var Hit in TRegEx.Matches(Body, '\bcollection\s*=\s*"([^"]+)"', [roIgnoreCase]) do
    if IndexStr(Hit.Groups[1].Value, Result) < 0 then
      Result := Result + [Hit.Groups[1].Value];
end;

destructor TQueryMapperDialog.Destroy;
begin
  FXml.Free;
  FWork.Free;
  FRemembered.Free;
  inherited;
end;

class function TQueryMapperDialog.Execute(AQuery: TQuery; const ABaseFolder: string; out ASwitch: Boolean): Boolean;
begin
  Result := False;
  ASwitch := False;
  var Dialog := TQueryMapperDialog.CreateNew(nil);
  try
    Dialog.ScaleForCurrentDPI;
    Dialog.FQuery := AQuery;
    Dialog.FBaseFolder := ABaseFolder;
    Dialog.Build;
    if Dialog.ShowModal <> mrOk then
      Exit;
    ASwitch := Dialog.FSwitch;
    var Text := Dialog.FXml.Lines.Text.TrimRight;
    var Id := Dialog.CurrentId;
    Result := (Text <> AQuery.Mapper.Xml.Text.TrimRight) or (Id <> AQuery.Mapper.StatementId);
    if not Result then
      Exit;
    AQuery.Mapper.Xml.Text := Text;
    AQuery.Mapper.StatementId := Id;
  finally
    Dialog.Free;
  end;
end;

function TQueryMapperDialog.CurrentId: string;
begin
  Result := Trim(FIds.Text);
end;

procedure TQueryMapperDialog.Build;
begin
  FRemembered := TStringList.Create;
  Caption := SRes(@SMapperTitle, [FQuery.Name]);
  Width := ScaleValue(900);
  Height := ScaleValue(760);
  Position := poScreenCenter;
  BorderStyle := bsSizeable;

  { a private query of the same database: what is typed here changes nothing until it is accepted }
  FWork := TQuery.Create(nil);
  FWork.Database := FQuery.Database;
  FWork.Mapper.Xml.Text := FQuery.Mapper.Xml.Text;
  FWork.Mapper.StatementId := FQuery.Mapper.StatementId;
  FWork.Mapper.Active := True;

  var Toolbar := TToolBar.Create(Self);
  Toolbar.Parent := Self;
  Toolbar.SetBounds(ScaleValue(12), ScaleValue(4), ClientWidth - ScaleValue(24), ScaleValue(30));
  Toolbar.Anchors := [akLeft, akTop, akRight];
  var RunTool := Toolbar.AddButton('play', procedure begin RunClick; end);
  RunTool.Caption := SRes(@SSqlRun);
  RunTool.Hint := RunTool.Caption + ' (F5)';
  RunTool.DisplayStyle := dsIconAndText;
  Toolbar.AddSeparator;
  var SwitchTool := Toolbar.AddButton('code', procedure begin SwitchClick; end);
  SwitchTool.Caption := SRes(@SMapperToClassic);
  SwitchTool.DisplayStyle := dsIconAndText;
  var UnitTool := Toolbar.AddButton('file-save', procedure begin MakeUnitClick; end);
  UnitTool.Caption := SRes(@SMapperMakeUnit);
  UnitTool.DisplayStyle := dsIconAndText;
  Toolbar.AddSpacer;
  FStatus := Toolbar.AddText('');

  var StatementLabel := TLabel.Create(Self);
  StatementLabel.Parent := Self;
  StatementLabel.Caption := SRes(@SMapperStatement);
  StatementLabel.SetBounds(ScaleValue(12), ScaleValue(44), ScaleValue(60), ScaleValue(22));
  FIds := TComboBox.Create(Self);
  FIds.Parent := Self;
  FIds.Style := cbsDropDown;
  FIds.SetBounds(ScaleValue(76), ScaleValue(40), ClientWidth - ScaleValue(88), ScaleValue(28));
  FIds.Anchors := [akLeft, akTop, akRight];

  FXml := TCodeEditor.Create(Self);
  FXml.Parent := Self;
  FXml.SetBounds(ScaleValue(12), ScaleValue(74), ClientWidth - ScaleValue(24), ScaleValue(330));
  FXml.Anchors := [akLeft, akTop, akRight];
  FXml.Fonts.Text.Name := 'D2Coding';
  FXml.SetLanguage('XML');
  FXml.Lines.Text := FQuery.Mapper.Xml.Text;

  FPages := TPageControl.Create(Self);
  FPages.Parent := Self;
  FPages.TabStyle := tsLine;
  FPages.TabPadding := 10;
  FPages.SetBounds(ScaleValue(12), ScaleValue(410), ClientWidth - ScaleValue(24), ClientHeight - ScaleValue(462));
  FPages.Anchors := [akLeft, akTop, akRight, akBottom];

  var ParamsSheet := FPages.AddTab(SRes(@SMapperParams));
  FParams := TValueListEditor.Create(Self);
  FParams.Parent := ParamsSheet;
  FParams.Align := alClient;
  FParams.KeyWidth := 220;
  FParams.ShowClearButton := True;
  FParams.OnValueChanged := ValueChanged;

  var SqlSheet := FPages.AddTab(SRes(@SMapperSql));
  FSqlView := TMemo.Create(Self);
  FSqlView.Parent := SqlSheet;
  FSqlView.Align := alClient;
  FSqlView.ReadOnly := True;
  FSqlView.Font.Name := 'D2Coding';

  var ResultSheet := FPages.AddTab(SRes(@SMapperResult));
  FGrid := TGrid.Create(Self);
  FGrid.Parent := ResultSheet;
  FGrid.Align := alClient;
  FGrid.Options := FGrid.Options + [goReadOnly] - [goIndicator];

  var CancelButton := TButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.Caption := SRes(@SSqlCancel);
  CancelButton.Cancel := True;
  CancelButton.ModalResult := mrCancel;
  CancelButton.SetBounds(ClientWidth - ScaleValue(108), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));
  CancelButton.Anchors := [akRight, akBottom];

  var OkButton := TButton.Create(Self);
  OkButton.Parent := Self;
  OkButton.Caption := SRes(@SSqlOk);
  OkButton.ModalResult := mrOk;
  OkButton.SetBounds(ClientWidth - ScaleValue(212), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));
  OkButton.Anchors := [akRight, akBottom];

  FPages.ActivePage := FPages.Pages[0];
  FIds.Text := FQuery.Mapper.StatementId;
  Reload;
  FXml.OnChange := XmlChanged;
  FIds.OnChange := IdChanged;
end;

procedure TQueryMapperDialog.SwitchClick;
begin
  { what was typed is kept: the switch only changes which editor shows the query }
  FSwitch := True;
  ModalResult := mrOk;
end;

procedure TQueryMapperDialog.MakeUnitClick;
begin
  { the typed face of this mapper: a unit next to the project's sources, made again whenever the XML changes }
  try
    var UnitName := SuggestMapperUnitName(FXml.Text);
    var Folder := FBaseFolder;
    if Folder = '' then
      Folder := GetCurrentDir;
    var UnitFile := TPath.Combine(Folder, UnitName + '.pas');
    TFile.WriteAllText(UnitFile, GenerateMapperUnit(FXml.Text, UnitName), TEncoding.UTF8);
    FStatus.Caption := Format(SRes(@SMapperUnitMade), [UnitFile]);
  except
    on E: Exception do
      FStatus.Caption := E.Message;
  end;
end;

procedure TQueryMapperDialog.XmlChanged(ASender: TObject);
begin
  Reload;
end;

procedure TQueryMapperDialog.IdChanged(ASender: TObject);
begin
  if not FLoading then
    Reload;
end;

procedure TQueryMapperDialog.ValueChanged(ASender: TObject; AIndex: Integer; const AKey, AValue: string);
begin
  if not FLoading then
    ShowSql;
end;

procedure TQueryMapperDialog.Reload;
begin
  FLoading := True;
  try
    var Text := FXml.Lines.Text;
    FWork.Mapper.Xml.Text := Text;
    FWork.Mapper.StatementId := CurrentId;
    { the fault the XML has, in words: the property editor's own list says nothing of it }
    var Mapper := TMyBatis.Create;
    var Names: TArray<string> := nil;
    try
      var Fault := '';
      try
        Mapper.LoadMapperString(Text);
      except
        on E: Exception do
          Fault := E.Message;
      end;
      var Ids := FWork.Mapper.StatementIds;
      var Typed := CurrentId;
      FIds.Items.Clear;
      for var Id in Ids do
        FIds.Items.Add(Id);
      FIds.Text := Typed;
      if Fault <> '' then
        FStatus.Caption := Fault
      else if Length(Ids) = 0 then
        FStatus.Caption := SRes(@SMapperNoStatement)
      else
        FStatus.Caption := SRes(@SMapperStatements, [Length(Ids)]);
      if (Fault = '') and Mapper.HasStatement(Typed) then
        Names := Mapper.StatementParamNames(Typed);
    finally
      Mapper.Free;
    end;
    LoadParams(Names, CollectionsOf(Text, CurrentId));
  finally
    FLoading := False;
  end;
  ShowSql;
end;

procedure TQueryMapperDialog.LoadParams(const ANames, ALists: TArray<string>);
begin
  { the values typed so far stay with their names }
  for var I := 0 to FParams.Items.Count - 1 do
    FRemembered.Values[FParams.Items[I].Key] := FParams.Items[I].Value;
  FParams.Clear;
  for var Name in ANames do
    if IndexStr(Name, ALists) < 0 then
      FParams.AddItem(Name, FRemembered.Values[Name]);
  for var List in ALists do
    FParams.AddItem(List + '[]', FRemembered.Values[List + '[]']);
end;

function TQueryMapperDialog.SampleValues: TStringList;
begin
  Result := TStringList.Create;
  for var I := 0 to FParams.Items.Count - 1 do
  begin
    var Key := FParams.Items[I].Key;
    if Key.EndsWith('[]') then
      Key := Copy(Key, 1, Length(Key) - 2);
    Result.Add(Key + '=' + FParams.Items[I].Value);
  end;
end;

procedure TQueryMapperDialog.ShowSql;
begin
  FSqlView.Lines.Clear;
  var Values := SampleValues;
  try
    var Bound: TArray<TParamValue>;
    FSqlView.Lines.Add(StatementOf(FWork, Values, Bound).Trim);
    FSqlView.Lines.Add('');
    for var Value in Bound do
      FSqlView.Lines.Add(':' + Value.Name + ' = ' + Value.Value);
  except
    on E: Exception do
      FSqlView.Lines.Add(E.Message);
  end;
  Values.Free;
end;

function TQueryMapperDialog.RunClick: Boolean;
begin
  Result := False;
  var Values := SampleValues;
  try
    try
      var Preview := PreviewQueryText(FWork, FBaseFolder, Values, PreviewRows, '');
      FGrid.Columns.Clear;
      for var Column in Preview.Columns do
        FGrid.Columns.AddColumn(Column, ScaleValue(120));
      FGrid.FixedRows := 0;
      FGrid.RowCount := Length(Preview.Rows);
      for var I := 0 to High(Preview.Rows) do
        for var J := 0 to High(Preview.Rows[I]) do
          FGrid.Cells[J, I] := Preview.Rows[I][J];
      FPages.ActivePage := FPages.Pages[2];
      FStatus.Caption := if Preview.More then SRes(@SPreviewMoreRows, [Length(Preview.Rows)])
        else SRes(@SPreviewRowCount, [Length(Preview.Rows)]);
      Result := True;
    except
      on E: Exception do
        FStatus.Caption := E.Message;
    end;
  finally
    Values.Free;
  end;
end;

// a classic query's text as a mapper's: each :name becomes a hash-brace name, the other statements follow when they are there
procedure SeedMapperFrom(AQuery: TQuery);
begin
  var Statement := function(const AKind, AId, ASql: string): string
    begin
      var Text := TRegEx.Replace(ASql.Trim.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;'),
        '(?<![:\w]):([A-Za-z_]\w*)', '#{$1}');
      Result := '  <' + AKind + ' id="' + AId + '">' + sLineBreak + '    ' + Text + sLineBreak + '  </' + AKind + '>' + sLineBreak;
    end;
  var Xml := '<mapper>' + sLineBreak;
  if Trim(AQuery.SQL.Text) <> '' then
    Xml := Xml + Statement('select', 'select', AQuery.SQL.Text);
  if Trim(AQuery.SQLInsert.Text) <> '' then
    Xml := Xml + Statement('insert', 'insert', AQuery.SQLInsert.Text);
  if Trim(AQuery.SQLUpdate.Text) <> '' then
    Xml := Xml + Statement('update', 'update', AQuery.SQLUpdate.Text);
  if Trim(AQuery.SQLDelete.Text) <> '' then
    Xml := Xml + Statement('delete', 'delete', AQuery.SQLDelete.Text);
  AQuery.Mapper.Xml.Text := Xml + '</mapper>';
  if Trim(AQuery.SQL.Text) <> '' then
    AQuery.Mapper.StatementId := 'select';
end;

function ViewMapperEditor(AQuery: TQuery; const AXml, AId: string; AValues: TStrings; ARun: Boolean): TMapperEditorView;
begin
  Result := Default(TMapperEditorView);
  Result.Rows := -1;
  var Dialog := TQueryMapperDialog.CreateNew(nil);
  try
    Dialog.FQuery := AQuery;
    Dialog.Build;
    Dialog.FXml.Lines.Text := AXml;
    Dialog.FIds.Text := AId;
    Dialog.Reload;
    for var I := 0 to Dialog.FParams.Items.Count - 1 do
    begin
      var Key := Dialog.FParams.Items[I].Key;
      if Assigned(AValues) and (AValues.IndexOfName(Key) >= 0) then
        Dialog.FParams.Items[I].Value := AValues.Values[Key];
      Result.ParamKeys := Result.ParamKeys + [Key];
    end;
    Dialog.ShowSql;
    for var Id in Dialog.FIds.Items do
      Result.Ids := Result.Ids + [Id];
    Result.Sql := Dialog.FSqlView.Lines.Text;
    Result.Status := Dialog.FStatus.Caption;
    if ARun then
    begin
      if Dialog.RunClick then
        Result.Rows := Dialog.FGrid.RowCount;
      Result.Status := Dialog.FStatus.Caption;
    end;
  finally
    Dialog.Free;
  end;
end;

{ the SQL editor of the query, the one its way of working has: the classic one, or the mapper's; the switch goes
  between them and the query's Mapper.Active follows }
function EditQuerySql(AQuery: TQuery; const ABaseFolder: string): Boolean;
begin
  Result := False;
  while True do
  begin
    var Switch := False;
    if AQuery.Mapper.Active then
    begin
      Result := TQueryMapperDialog.Execute(AQuery, ABaseFolder, Switch) or Result;
      if not Switch then
        Break;
      AQuery.Mapper.Active := False;
    end
    else
    begin
      Result := TQuerySqlDialog.Execute(AQuery, ABaseFolder, Switch) or Result;
      if not Switch then
        Break;
      if Trim(AQuery.Mapper.Xml.Text) = '' then
        SeedMapperFrom(AQuery);
      AQuery.Mapper.Active := True;
    end;
    Result := True;
  end;
end;

{ Mapper.Xml of the property list: the mapper's editor (its query is the owner of the mapper) }
function TMapperXmlEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog];
end;

function TMapperXmlEditor.Edit: Boolean;
begin
  Result := False;
  var Owner := (Item.Instance as TMapper).Owner;
  if not (Owner is TQuery) then
    Exit;
  var Query := TQuery(Owner);
  var Was := Query.Mapper.Active;
  Query.Mapper.Active := True;
  Result := EditQuerySql(Query, DesignBaseFolderOf(Query));
  if not Result then
    Query.Mapper.Active := Was;
end;
{$ENDREGION}

{$REGION 'TQuerySqlEditor'}
function TStatementIdEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekComboText;
end;

procedure TStatementIdEditor.GetValues(AList: TStrings);
begin
  if not (Item.Instance is TMapper) then
    Exit;
  { an XML that does not parse gives no ids: the list is empty, the id still typed }
  for var Id in TMapper(Item.Instance).StatementIds do
    AList.Add(Id);
end;

function TQuerySqlEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [ieaDialog];
end;

function TQuerySqlEditor.Edit: Boolean;
begin
  Result := False;
  var Query := Item.Instance as TQuery;
  if Query = nil then
    Exit;
  Result := EditQuerySql(Query, DesignBaseFolderOf(Query));
end;
{$ENDREGION}

{ the verb's SQL editor (and a double click) opens the same window }
function EditQuerySqlProperty(AComponent: TComponent): Boolean;
begin
  Result := EditQuerySql(AComponent as TQuery, DesignBaseFolderOf(AComponent));
end;

{$REGION 'TQueryPreviewDialog'}
class procedure TQueryPreviewDialog.Execute(AQuery: TComponent; const ABaseFolder: string);
begin
  var Dialog := TQueryPreviewDialog.CreateNew(nil);
  try
    { CreateNew leaves the form at 96 DPI: scaled before the controls }
    Dialog.ScaleForCurrentDPI;
    Dialog.FQuery := AQuery;
    Dialog.FBaseFolder := ABaseFolder;
    Dialog.Build;
    Dialog.Run;
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TQueryPreviewDialog.Build;
begin
  var Query := FQuery as TQuery;
  Caption := SRes(@SPreviewTitle, [Query.Name]);
  Width := ScaleValue(720);
  Height := ScaleValue(580);
  Position := poScreenCenter;

  var Top := ScaleValue(12);
  for var I := 0 to Query.Params.Count - 1 do
  begin
    var Param := Query.Params[I];

    var Name := TLabel.Create(Self);
    Name.Parent := Self;
    Name.Caption := Param.Name;
    Name.SetBounds(ScaleValue(12), Top + ScaleValue(4), ScaleValue(140), ScaleValue(20));

    var Edit := TEdit.Create(Self);
    Edit.Parent := Self;
    Edit.SetBounds(ScaleValue(160), Top, ScaleValue(320), ScaleValue(26));
    Edit.Text := if Param.IsNull then '' else Param.AsString;

    FNames := FNames + [Param.Name];
    FEdits := FEdits + [Edit];
    Inc(Top, ScaleValue(32));
  end;

  var RunButton := TButton.Create(Self);
  RunButton.Parent := Self;
  RunButton.Caption := SRes(@SPreviewRun);
  RunButton.Default := True;
  RunButton.OnClick := RunClick;
  RunButton.SetBounds(ScaleValue(12), Top, ScaleValue(96), ScaleValue(30));

  FStatus := TLabel.Create(Self);
  FStatus.Parent := Self;
  FStatus.SetBounds(ScaleValue(120), Top + ScaleValue(6), ClientWidth - ScaleValue(132), ScaleValue(20));
  Inc(Top, ScaleValue(40));

  var CloseButton := TButton.Create(Self);
  CloseButton.Parent := Self;
  CloseButton.Caption := SRes(@SPreviewClose);
  CloseButton.Cancel := True;
  CloseButton.ModalResult := mrCancel;
  CloseButton.SetBounds(ClientWidth - ScaleValue(108), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));
  CloseButton.Anchors := [akRight, akBottom];

  FGrid := TGrid.Create(Self);
  FGrid.Parent := Self;
  FGrid.SetBounds(ScaleValue(12), Top, ClientWidth - ScaleValue(24), ClientHeight - Top - ScaleValue(52));
  FGrid.Anchors := [akLeft, akTop, akRight, akBottom];
  FGrid.Options := FGrid.Options + [goReadOnly] - [goIndicator];
end;

procedure TQueryPreviewDialog.RunClick(ASender: TObject);
begin
  Run;
end;

procedure TQueryPreviewDialog.Run;
begin
  var Values := TStringList.Create;
  try
    { name=value kept even when the value is empty (a null) }
    for var I := 0 to High(FNames) do
      Values.Add(FNames[I] + Values.NameValueSeparator + FEdits[I].Text);
    try
      var Preview := PreviewQueryData(FQuery, FBaseFolder, Values, PreviewRows);
      FGrid.Columns.Clear;
      for var Column in Preview.Columns do
        FGrid.Columns.AddColumn(Column, ScaleValue(120));
      FGrid.FixedRows := 0;
      FGrid.RowCount := Length(Preview.Rows);
      for var I := 0 to High(Preview.Rows) do
        for var J := 0 to High(Preview.Rows[I]) do
          FGrid.Cells[J, I] := Preview.Rows[I][J];
      FStatus.Caption := if Preview.More then SRes(@SPreviewMoreRows, [Length(Preview.Rows)])
        else SRes(@SPreviewRowCount, [Length(Preview.Rows)]);
    except
      on Failure: Exception do
      begin
        FGrid.Columns.Clear;
        FGrid.RowCount := 0;
        FStatus.Caption := Failure.Message;
      end;
    end;
  finally
    Values.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TDatabaseSetupEditor'}
{ a database put on a form reads its numbers without a loss, or says so: both in sight in the form file }
procedure TDatabaseSetupEditor.InitNewComponent;
begin
  var Database := Component as TDatabase;
  Database.EnableBCD := True;
  Database.RaiseOnDecimalLoss := True;
end;
{$ENDREGION}

{$REGION 'TQueryPreviewEditor'}
function TQueryPreviewEditor.GetVerbCount: Integer;
begin
  Result := inherited GetVerbCount + 1 + DataSetVerbCount;
end;

function TQueryPreviewEditor.GetVerb(AIndex: Integer): string;
begin
  var Own := inherited GetVerbCount;
  if AIndex < Own then
    Result := inherited GetVerb(AIndex)
  else if AIndex = Own then
    Result := SRes(@SVerbDataPreview)
  else
    Result := DataSetVerbName(AIndex - Own - 1);
end;

function TQueryPreviewEditor.GetVerbIcon(AIndex: Integer): string;
begin
  var Own := inherited GetVerbCount;
  if AIndex < Own then
    Result := inherited GetVerbIcon(AIndex)
  else if AIndex = Own then
    Result := 'table'
  else
    Result := DataSetVerbIcon(AIndex - Own - 1);
end;

procedure TQueryPreviewEditor.ExecuteVerb(AIndex: Integer);
begin
  var Own := inherited GetVerbCount;
  if AIndex < Own then
    inherited ExecuteVerb(AIndex)
  else if AIndex = Own then
    TQueryPreviewDialog.Execute(Component, Designer.BaseFolder)
  else
    ExecuteDataSetVerb(Designer, TDataSet(Component), AIndex - Own - 1);
end;
{$ENDREGION}

var
  Strings_: array[0..49] of TResStringItem;

initialization
  Strings_[0].Res := @SVerbDataPreview; Strings_[0].Name := 'SVerbDataPreview';
  Strings_[1].Res := @SPreviewTitle; Strings_[1].Name := 'SPreviewTitle';
  Strings_[2].Res := @SPreviewRun; Strings_[2].Name := 'SPreviewRun';
  Strings_[3].Res := @SPreviewClose; Strings_[3].Name := 'SPreviewClose';
  Strings_[4].Res := @SPreviewRowCount; Strings_[4].Name := 'SPreviewRowCount';
  Strings_[5].Res := @SPreviewMoreRows; Strings_[5].Name := 'SPreviewMoreRows';
  Strings_[6].Res := @SPreviewEmptyStatement; Strings_[6].Name := 'SPreviewEmptyStatement';
  Strings_[7].Res := @SPreviewNotSelect; Strings_[7].Name := 'SPreviewNotSelect';
  Strings_[8].Res := @SPreviewOneStatement; Strings_[8].Name := 'SPreviewOneStatement';
  Strings_[9].Res := @SPreviewForbiddenWord; Strings_[9].Name := 'SPreviewForbiddenWord';
  Strings_[10].Res := @SPreviewNoDatabase; Strings_[10].Name := 'SPreviewNoDatabase';
  Strings_[11].Res := @SPreviewNoDatabaseName; Strings_[11].Name := 'SPreviewNoDatabaseName';
  Strings_[12].Res := @SPreviewNoFile; Strings_[12].Name := 'SPreviewNoFile';
  Strings_[13].Res := @SPreviewPooled; Strings_[13].Name := 'SPreviewPooled';
  Strings_[14].Res := @SSqlTitle; Strings_[14].Name := 'SSqlTitle';
  Strings_[15].Res := @SSqlGenerate; Strings_[15].Name := 'SSqlGenerate';
  Strings_[16].Res := @SSqlRun; Strings_[16].Name := 'SSqlRun';
  Strings_[17].Res := @SSqlOk; Strings_[17].Name := 'SSqlOk';
  Strings_[18].Res := @SSqlCancel; Strings_[18].Name := 'SSqlCancel';
  Strings_[19].Res := @SSqlGenerated; Strings_[19].Name := 'SSqlGenerated';
  Strings_[20].Res := @SSqlRefreshSchema; Strings_[20].Name := 'SSqlRefreshSchema';
  Strings_[21].Res := @SSqlSchemaLoaded; Strings_[21].Name := 'SSqlSchemaLoaded';
  Strings_[22].Res := @SSqlSchemaNoProvider; Strings_[22].Name := 'SSqlSchemaNoProvider';
  Strings_[23].Res := @SDbTitle; Strings_[23].Name := 'SDbTitle';
  Strings_[24].Res := @SDbConnection; Strings_[24].Name := 'SDbConnection';
  Strings_[25].Res := @SDbParameters; Strings_[25].Name := 'SDbParameters';
  Strings_[26].Res := @SDbPooling; Strings_[26].Name := 'SDbPooling';
  Strings_[27].Res := @SDbTest; Strings_[27].Name := 'SDbTest';
  Strings_[28].Res := @SDbTestOk; Strings_[28].Name := 'SDbTestOk';
  Strings_[29].Res := @SDbConnected; Strings_[29].Name := 'SDbConnected';
  Strings_[30].Res := @SDbDisconnected; Strings_[30].Name := 'SDbDisconnected';
  Strings_[31].Res := @SDbDisconnect; Strings_[31].Name := 'SDbDisconnect';
  Strings_[32].Res := @SDbBrowse; Strings_[32].Name := 'SDbBrowse';
  Strings_[33].Res := @SDbNoPool; Strings_[33].Name := 'SDbNoPool';
  Strings_[34].Res := @SDbUriHint; Strings_[34].Name := 'SDbUriHint';
  Strings_[35].Res := @SDbParamsHint; Strings_[35].Name := 'SDbParamsHint';
  Strings_[36].Res := @SDbPoolHint; Strings_[36].Name := 'SDbPoolHint';
  Strings_[37].Res := @SDbInvalidNumber; Strings_[37].Name := 'SDbInvalidNumber';
  Strings_[38].Res := @SDbInvalidPoolSize; Strings_[38].Name := 'SDbInvalidPoolSize';
  Strings_[39].Res := @SSqlToMapper; Strings_[39].Name := 'SSqlToMapper';
  Strings_[40].Res := @SMapperTitle; Strings_[40].Name := 'SMapperTitle';
  Strings_[41].Res := @SMapperToClassic; Strings_[41].Name := 'SMapperToClassic';
  Strings_[42].Res := @SMapperStatement; Strings_[42].Name := 'SMapperStatement';
  Strings_[43].Res := @SMapperParams; Strings_[43].Name := 'SMapperParams';
  Strings_[44].Res := @SMapperSql; Strings_[44].Name := 'SMapperSql';
  Strings_[45].Res := @SMapperResult; Strings_[45].Name := 'SMapperResult';
  Strings_[46].Res := @SMapperStatements; Strings_[46].Name := 'SMapperStatements';
  Strings_[47].Res := @SMapperNoStatement; Strings_[47].Name := 'SMapperNoStatement';
  Strings_[48].Res := @SMapperMakeUnit; Strings_[48].Name := 'SMapperMakeUnit';
  Strings_[49].Res := @SMapperUnitMade; Strings_[49].Name := 'SMapperUnitMade';
  RegisterLangStrings('Vcl.Sql.Design', Strings_);
  DataPreviewProvider := PreviewQueryData;
  DataPreviewClass := TQuery;
  RegisterPropertyDialog(TQuery, 'SQL', EditQuerySqlProperty);
  RegisterPropertyDialog(TDatabase, 'Params', EditDatabaseProperty);

finalization
  { the code and the strings live in this package: off the registries before it is unloaded }
  DataPreviewProvider := nil;
  DataPreviewClass := nil;
  UnregisterPropertyDialog(EditQuerySqlProperty);
  UnregisterPropertyDialog(EditDatabaseProperty);
  UnregisterLangStrings(Strings_);

end.
