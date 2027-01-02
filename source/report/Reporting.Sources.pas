unit Reporting.Sources;

{ The data module of a template, run: its connections opened - a database by Data.Sql's drivers, a REST service by
  the HTTP client - and the rows of its queries put into the report's data, each a table under the query's name.
  A program that has this unit in its uses runs the queries of the templates it prints (the unit gives itself to
  Reporting.Model's ReportSourceLoad); one without it prints only what the application gives. No screen. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,
  Data.DB,
  Data.Sql.Components,
  Reporting.Data,
  Reporting.Model;
{$ENDREGION}

type
  EReportSource = class(Exception);

  { a connected database for a connection of the template, which stays the giver's and outlives the queries; nil: the
    connection's own settings are used }
  TReportConnect = reference to function(AConnection: TReportConnection): TDatabase;

  { a connection a report server has: where it leads is not told }
  TReportServerConnection = record
    Name: string;
    Kind: TReportConnectionKind;
  end;

  { a report server, asked for the rows of a query whose connection is there (TReportConnection.OnServer); used from
    any thread }
  IReportServerLink = interface
    ['{6B0A53C6-6B0F-4C6B-9C43-5D1B1E3A7F20}']
    { those the templates may name; raises when the server is not there }
    function LoadConnections: TArray<TReportServerConnection>;
    { AParameters: every parameter by its lower-case name; AMaxRows 0: as many as the server gives }
    procedure LoadRows(AQuery: TReportQuery; AParameters: TDictionary<string, Variant>; AData: TReportData;
      AMaxRows: Integer);
  end;

  TReportSources = class
  private
    FDocument: TReportDocument;
    FParameters: TDictionary<string, Variant>;
    FDatabases: TObjectDictionary<string, TDatabase>;
    { made for the first query that has a function; a TReportScript }
    FScript: TObject;
    { of the data being filled }
    FNotes: TStringList;
    FOnConnect: TReportConnect;
    { the query's function of the script: False leaves the query out }
    function IsWanted(AQuery: TReportQuery): Boolean;
    procedure LoadRows(AQuery: TReportQuery; AConnection: TReportConnection; AData: TReportData; AMaxRows: Integer);
    procedure LoadRest(AQuery: TReportQuery; AConnection: TReportConnection; AData: TReportData);
    procedure LoadFromServer(AQuery: TReportQuery; AData: TReportData; AMaxRows: Integer);
  public
    { AParameters: the answers by the lower-case name, not owned; nil: every parameter has its Value }
    constructor Create(ADocument: TReportDocument; AParameters: TDictionary<string, Variant>);
    destructor Destroy; override;
    { the parameter's answer, or its Value; Null: there is no such parameter }
    function ParameterValue(const AParameter: string): Variant;
    (* a text of the data module with each ${parameter} filled in. AForUrl: the values escaped as a URL's *)
    function Resolve(const AText: string; AForUrl: Boolean = False): string;
    { the connection's database, opened once and kept while this object lives }
    function DatabaseOf(AConnection: TReportConnection): TDatabase;
    { opens the database, or asks the service for its base address; raises with what came back }
    procedure Test(AConnection: TReportConnection);
    { the whole address a REST query asks }
    function UrlOf(AQuery: TReportQuery): string;
    { AMaxRows 0: the query's own MaxRows }
    procedure LoadQuery(AQuery: TReportQuery; AData: TReportData; AMaxRows: Integer = 0);
    { AOnly nil: all }
    procedure Load(AData: TReportData; const AOnly: TArray<string> = nil);
    { for a program with databases of its own (a server's pool): what the template says of server and password is not
      looked at then. It raises for a connection it does not know }
    property OnConnect: TReportConnect read FOnConnect write FOnConnect;
  end;

var
  { set once, before reports are made (UseReportServer of Reporting.Server); nil: a template whose connection is on the
    server has no rows here }
  ReportServerLink: IReportServerLink;

{ The array of rows in a REST answer: at APath ("data.items"), or without one the answer itself or the first array in
  it. An object there is one row. nil: there are no rows at that place. AOwned: the caller frees the result }
function ReportRowsOfJson(ARoot: TJsonBaseObject; const APath: string; out AOwned: Boolean): TJsonArray;
{ a value as the data module's texts hold it: a date as 2026-12-24, with its time when it has one }
function ReportSourceText(const AValue: Variant): string;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Variants,
  System.IOUtils,
  System.NetEncoding,
  Data.FmtBcd,
  Reporting.Numbers,
  Reporting.Engine,
  Net.HttpRequest;
{$ENDREGION}

resourcestring
  SSourceQuery = '쿼리 %s: %s';
  SSourceConnection = '연결 %s: %s';
  SSourceNoConnection = '모르는 연결입니다: %s';
  SSourceNoRows = '응답에 행의 배열이 없습니다 (rowsPath: %s)';
  SSourceHttp = 'HTTP %d %s';
  SSourceNotJson = '응답이 JSON 이 아닙니다';
  SSourceNoScript = '이 프로그램에는 스크립트 엔진이 없습니다 (Reporting.Script)';
  SSourceNoHandler = '스크립트에 %s 함수가 없습니다';
  SSourceNoRowsYet = '쿼리를 실행하기 전에는 %s을(를) 쓸 수 없습니다. 매개변수는 params로 읽으십시오';
  SSourceNotOnServer = '리포트 서버에 연결 %s이(가) 없습니다';
  SSourceOnServer = '연결 %s은(는) 리포트 서버에 있습니다. 이 프로그램에는 리포트 서버가 지정되지 않았습니다';
  SSourceBrace = '${ 가 닫히지 않았습니다: %s';

function ReportSourceText(const AValue: Variant): string;
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
    Exit('');

  case VarType(AValue) of
    varDate:
      begin
        var Moment := VarToDateTime(AValue);
        Result := if Frac(Moment) = 0 then FormatDateTime('yyyy"-"mm"-"dd', Moment) else
          FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Moment);
      end;
    varBoolean:
      Result := if Boolean(AValue) then 'true' else 'false';
    varSingle, varDouble:
      Result := FloatToStr(Double(AValue), TFormatSettings.Invariant);
    varCurrency:
      Result := CurrToStr(Currency(AValue), TFormatSettings.Invariant);
  else
    Result := if VarIsFMTBcd(AValue) then ReportNumberText(AValue) else VarToStr(AValue);
  end;
end;

function ReportRowsOfJson(ARoot: TJsonBaseObject; const APath: string; out AOwned: Boolean): TJsonArray;

  function OneRow(ARow: TJsonObject): TJsonArray;
  begin
    Result := TJsonArray.Create;
    Result.AddObject.Assign(ARow);
    AOwned := True;
  end;

begin
  AOwned := False;
  Result := nil;

  if Trim(APath) = '' then
  begin
    if ARoot is TJsonArray then
      Exit(TJsonArray(ARoot));
    if not (ARoot is TJsonObject) then
      Exit;
    var Whole := TJsonObject(ARoot);
    for var I := 0 to Whole.Count - 1 do
      if Whole.Items[I].Typ = jdtArray then
        Exit(Whole.Items[I].ArrayValue);
    Exit(OneRow(Whole));
  end;

  if not (ARoot is TJsonObject) then
    Exit;
  var Place := TJsonObject(ARoot);
  var Steps := APath.Split(['.']);
  for var I := 0 to High(Steps) do
  begin
    var Step := Trim(Steps[I]);
    if not Place.Contains(Step) then
      Exit;
    if I = High(Steps) then
    begin
      case Place.Types[Step] of
        jdtArray: Result := Place.A[Step];
        jdtObject: Result := OneRow(Place.O[Step]);
      end;
      Exit;
    end;
    if Place.Types[Step] <> jdtObject then
      Exit;
    Place := Place.O[Step];
  end;
end;

{$REGION 'TReportSources'}
constructor TReportSources.Create(ADocument: TReportDocument; AParameters: TDictionary<string, Variant>);
begin
  inherited Create;
  FDocument := ADocument;
  FParameters := AParameters;
  FDatabases := TObjectDictionary<string, TDatabase>.Create([doOwnsValues]);
end;

destructor TReportSources.Destroy;
begin
  FScript.Free;
  FDatabases.Free;
  inherited;
end;

function TReportSources.ParameterValue(const AParameter: string): Variant;
begin
  if (FParameters <> nil) and FParameters.TryGetValue(LowerCase(AParameter), Result) then
    Exit;
  var Parameter := FDocument.FindParameter(AParameter);
  Result := if Parameter <> nil then ReportParameterValue(Parameter.Value) else Null;
end;

function TReportSources.Resolve(const AText: string; AForUrl: Boolean): string;
begin
  Result := '';
  var Position := 1;
  while Position <= Length(AText) do
  begin
    if Copy(AText, Position, 2) <> '${' then
    begin
      Result := Result + AText[Position];
      Inc(Position);
      Continue;
    end;

    var Closing := Pos('}', AText, Position);
    if Closing = 0 then
      raise EReportSource.CreateFmt(SRes(@SSourceBrace), [AText]);
    var Filled := ReportSourceText(ParameterValue(Trim(Copy(AText, Position + 2, Closing - Position - 2))));
    Result := Result + (if AForUrl then TNetEncoding.URL.EncodeQuery(Filled, [Ord('&'), Ord('='), Ord('+'), Ord('#'), Ord('?'), Ord('/')]) else Filled);
    Position := Closing + 1;
  end;
end;

const
  DriverNames: array[TReportDriver] of string = (dbSQLite, dbPostgreSQL, dbMySQL, dbOracle, dbSQLServer, dbODBC);

function TReportSources.DatabaseOf(AConnection: TReportConnection): TDatabase;
begin
  var Key := LowerCase(AConnection.Name);
  if FDatabases.TryGetValue(Key, Result) then
    Exit;

  if Assigned(FOnConnect) then
  begin
    Result := FOnConnect(AConnection);
    if Result <> nil then
      Exit;
  end;
  if AConnection.OnServer then
    raise EReportSource.CreateFmt(SRes(@SSourceOnServer), [AConnection.Name]);

  Result := TDatabase.Create(nil);
  try
    Result.Driver := DriverNames[AConnection.Driver];
    Result.Server := Resolve(AConnection.Server);
    Result.Port := AConnection.Port;
    Result.UserName := Resolve(AConnection.UserName);
    Result.Password := Resolve(AConnection.Password);

    var DatabaseName := Resolve(AConnection.Database);
    { a file beside the template }
    if (AConnection.Driver = rdSQLite) and (DatabaseName <> '') and (DatabaseName <> ':memory:') and
      TPath.IsRelativePath(DatabaseName) and (FDocument.BaseFolder <> '') then
      DatabaseName := TPath.Combine(FDocument.BaseFolder, DatabaseName);
    Result.DatabaseName := DatabaseName;

    for var Line in AConnection.Options do
      if Trim(Line) <> '' then
        Result.Params.Add(Resolve(Line));
    Result.Connected := True;
  except
    on Error: Exception do
    begin
      Result.Free;
      raise EReportSource.CreateFmt(SRes(@SSourceConnection), [AConnection.Name, Error.Message]);
    end;
  end;
  FDatabases.Add(Key, Result);
end;

{ the request a connection's settings make of a method and an address }
function RequestOf(ASources: TReportSources; AConnection: TReportConnection; const AMethod, AUrl: string):
  IHttpRequestBuilder;
begin
  Result := THttpRequest.New(AMethod, AUrl).Accept('application/json');
  if AConnection.Timeout > 0 then
    Result.TimeoutMs(AConnection.Timeout * 1000);
  case AConnection.Auth of
    rhBearer:
      Result.Bearer(ASources.Resolve(AConnection.Token));
    rhApiKey:
      Result.Header(if AConnection.ApiKeyHeader <> '' then AConnection.ApiKeyHeader else 'X-API-Key',
        ASources.Resolve(AConnection.Token));
    rhBasic:
      Result.BasicAuth(ASources.Resolve(AConnection.UserName), ASources.Resolve(AConnection.Password));
  end;

  for var Line in AConnection.Headers do
  begin
    var Colon := Pos(':', Line);
    if Colon > 1 then
      Result.Header(Trim(Copy(Line, 1, Colon - 1)), ASources.Resolve(Trim(Copy(Line, Colon + 1, MaxInt))));
  end;
end;

{ what went wrong with an answer; empty: nothing }
function ReplyProblem(const AReply: IHttpReply): string;
begin
  if AReply.IsSuccess then
    Exit('');
  Result := if AReply.StatusCode > 0 then SRes(@SSourceHttp, [AReply.StatusCode, AReply.StatusText]) else AReply.Error;
  { what the service says about it, as far as a line shows }
  var Said := Trim(AReply.Body);
  if Said <> '' then
    Result := Result + ': ' + Copy(Said.Replace(#13, ' ').Replace(#10, ' '), 1, 200);
end;

procedure TReportSources.Test(AConnection: TReportConnection);
begin
  if AConnection.OnServer and not Assigned(FOnConnect) then
  begin
    if ReportServerLink = nil then
      raise EReportSource.CreateFmt(SRes(@SSourceOnServer), [AConnection.Name]);
    for var Known in ReportServerLink.LoadConnections do
      if SameText(Known.Name, AConnection.Name) and (Known.Kind = AConnection.Kind) then
        Exit;
    raise EReportSource.CreateFmt(SRes(@SSourceNotOnServer), [AConnection.Name]);
  end;

  if AConnection.Kind = rcDatabase then
  begin
    DatabaseOf(AConnection);
    Exit;
  end;

  { an answer of the service, whatever it says, shows that it is there; no answer does not }
  var Reply := RequestOf(Self, AConnection, 'GET', Resolve(AConnection.BaseUrl)).Send;
  if Reply.StatusCode = 0 then
    raise EReportSource.CreateFmt(SRes(@SSourceConnection), [AConnection.Name, Reply.Error]);
  if (Reply.StatusCode = 401) or (Reply.StatusCode = 403) then
    raise EReportSource.CreateFmt(SRes(@SSourceConnection), [AConnection.Name, ReplyProblem(Reply)]);
end;

function TReportSources.UrlOf(AQuery: TReportQuery): string;
begin
  var Connection := FDocument.FindConnection(AQuery.Connection);
  if Connection = nil then
    raise EReportSource.CreateFmt(SRes(@SSourceNoConnection), [AQuery.Connection]);

  var Base := Resolve(Connection.BaseUrl);
  var Path := Resolve(AQuery.Path, True);
  if Path = '' then
    Exit(Base);
  if Base.EndsWith('/') and Path.StartsWith('/') then
    Delete(Path, 1, 1)
  else if not Base.EndsWith('/') and not Path.StartsWith('/') and not Path.StartsWith('?') then
    Path := '/' + Path;
  Result := Base + Path;
end;

procedure TReportSources.LoadRows(AQuery: TReportQuery; AConnection: TReportConnection; AData: TReportData;
  AMaxRows: Integer);
begin
  var Rows := TQuery.Create(nil);
  try
    var Database := DatabaseOf(AConnection);
    Rows.Database := Database;
    Rows.SQL.Text := AQuery.Sql.Text;
    for var I := 0 to Rows.Params.Count - 1 do
    begin
      var Parameter := Rows.Params[I];
      var Answer := ParameterValue(Parameter.Name);
      if VarIsNull(Answer) or VarIsEmpty(Answer) then
      begin
        Parameter.DataType := ftString;
        Parameter.Clear;
      end
      else if VarType(Answer) = varDate then
        Parameter.AsDateTime := VarToDateTime(Answer)
      else
        Parameter.Value := Answer;
    end;

    { an amount with all its digits; the application's own database is left as it was }
    var WasExact := Database.EnableBCD;
    Database.EnableBCD := True;
    try
      Rows.Open;
    finally
      Database.EnableBCD := WasExact;
    end;
    AData.AddDataSet(AQuery.Name, Rows, AMaxRows);
  finally
    Rows.Free;
  end;
end;

procedure TReportSources.LoadRest(AQuery: TReportQuery; AConnection: TReportConnection; AData: TReportData);
begin
  var Sent := Resolve(Trim(AQuery.Body.Text));
  { not said: a call that sends something is a POST }
  var Method := if Trim(AQuery.Method) <> '' then UpperCase(Trim(AQuery.Method)) else
    if Sent <> '' then 'POST' else 'GET';
  var Request := RequestOf(Self, AConnection, Method, UrlOf(AQuery));
  if Sent <> '' then
    Request.Json(Sent);

  var Reply := Request.Send;
  var Problem := ReplyProblem(Reply);
  if Problem <> '' then
    raise EReportSource.Create(Problem);

  var Root: TJsonBaseObject;
  try
    Root := TJsonBaseObject.Parse(Reply.Body);
  except
    raise EReportSource.Create(SRes(@SSourceNotJson));
  end;
  try
    var Owned: Boolean;
    var Rows := ReportRowsOfJson(Root, AQuery.RowsPath, Owned);
    if Rows = nil then
      raise EReportSource.CreateFmt(SRes(@SSourceNoRows), [AQuery.RowsPath]);
    try
      var Limit := AQuery.MaxRows;
      if (Limit > 0) and (Rows.Count > Limit) then
      begin
        { the first rows: a copy, as the answer is not ours to cut }
        var First := TJsonArray.Create;
        try
          for var I := 0 to Limit - 1 do
            if Rows.Types[I] = jdtObject then
              First.AddObject.Assign(Rows.O[I]);
          AData.AddJsonArray(AQuery.Name, First);
        finally
          First.Free;
        end;
      end
      else
        AData.AddJsonArray(AQuery.Name, Rows);
    finally
      if Owned then
        Rows.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TReportSources.LoadFromServer(AQuery: TReportQuery; AData: TReportData; AMaxRows: Integer);
begin
  if ReportServerLink = nil then
    raise EReportSource.CreateFmt(SRes(@SSourceOnServer), [AQuery.Connection]);

  { the server does not know the template: it is told every value }
  var Values := autofree TDictionary<string, Variant>.Create;
  for var Parameter in FDocument.Parameters do
    Values.AddOrSetValue(LowerCase(Parameter.Name), ParameterValue(Parameter.Name));
  if FParameters <> nil then
    for var Pair in FParameters do
      Values.AddOrSetValue(Pair.Key, Pair.Value);
  ReportServerLink.LoadRows(AQuery, Values, AData, AMaxRows);
end;

procedure TReportSources.LoadQuery(AQuery: TReportQuery; AData: TReportData; AMaxRows: Integer);
begin
  try
    var Connection := FDocument.FindConnection(AQuery.Connection);
    if Connection = nil then
      raise EReportSource.CreateFmt(SRes(@SSourceNoConnection), [AQuery.Connection]);

    { a program with OnConnect is the server, or has the databases itself }
    if Connection.OnServer and not Assigned(FOnConnect) then
      LoadFromServer(AQuery, AData, if AMaxRows > 0 then AMaxRows else AQuery.MaxRows)
    else if Connection.Kind = rcRest then
      LoadRest(AQuery, Connection, AData)
    else
      LoadRows(AQuery, Connection, AData, if AMaxRows > 0 then AMaxRows else AQuery.MaxRows);
  except
    on Error: Exception do
      raise EReportSource.CreateFmt(SRes(@SSourceQuery), [AQuery.Name, Error.Message]);
  end;
end;

type
  { before the rows: the script has the parameters }
  TQueryHost = class(TReportScriptHost)
  private
    FSources: TReportSources;
  public
    constructor Create(ASources: TReportSources);
    function Value(const AExpression: string): Variant; override;
    function FindField(const AName: string; out AValue: Variant): Boolean; override;
    function FindParameter(const AName: string; out AValue: Variant): Boolean; override;
    function FindRows(const AName: string): TReportTable; override;
    procedure Log(const AText: string); override;
  end;

constructor TQueryHost.Create(ASources: TReportSources);
begin
  inherited Create;
  FSources := ASources;
end;

function TQueryHost.Value(const AExpression: string): Variant;
begin
  raise EReportSource.CreateFmt(SRes(@SSourceNoRowsYet), ['value()']);
end;

function TQueryHost.FindField(const AName: string; out AValue: Variant): Boolean;
begin
  raise EReportSource.CreateFmt(SRes(@SSourceNoRowsYet), ['row']);
end;

function TQueryHost.FindParameter(const AName: string; out AValue: Variant): Boolean;
begin
  Result := (FSources.FParameters <> nil) and FSources.FParameters.ContainsKey(LowerCase(AName)) or
    (FSources.FDocument.FindParameter(AName) <> nil);
  if Result then
    AValue := FSources.ParameterValue(AName);
end;

function TQueryHost.FindRows(const AName: string): TReportTable;
begin
  raise EReportSource.CreateFmt(SRes(@SSourceNoRowsYet), ['rows()']);
end;

procedure TQueryHost.Log(const AText: string);
begin
  if FSources.FNotes <> nil then
    FSources.FNotes.Add(AText);
end;

function TReportSources.IsWanted(AQuery: TReportQuery): Boolean;
begin
  var Handler := Trim(AQuery.OnBeforeQuery);
  if FScript = nil then
  begin
    if not Assigned(ReportScriptFactory) then
      raise EReportSource.Create(SRes(@SSourceNoScript));
    FScript := ReportScriptFactory(FDocument.Script.Text, TQueryHost.Create(Self), 0);
  end;
  var Script := TReportScript(FScript);
  if not Script.HasFunction(Handler) then
    raise EReportSource.CreateFmt(SRes(@SSourceNoHandler), [Handler]);

  { by the names the template has, and those the application gave beside them }
  var Names: TArray<string> := ['sender'];
  var Values: TArray<Variant> := [AQuery.Name];
  for var Parameter in FDocument.Parameters do
  begin
    Names := Names + [Parameter.Name];
    Values := Values + [ParameterValue(Parameter.Name)];
  end;
  for var Name in FParameters.Keys do
    if FDocument.FindParameter(Name) = nil then
    begin
      Names := Names + [Name];
      Values := Values + [FParameters[Name]];
    end;

  var Answer := Script.CallWith(Handler, Names, 1, Values);
  Result := (VarType(Answer) <> varBoolean) or Boolean(Answer);
  for var I := 1 to High(Names) do
    FParameters.AddOrSetValue(LowerCase(Names[I]), Values[I]);
end;

procedure TReportSources.Load(AData: TReportData; const AOnly: TArray<string>);
begin
  for var Query in FDocument.Queries do
  begin
    var Wanted := Length(AOnly) = 0;
    for var Chosen in AOnly do
      Wanted := Wanted or SameText(Chosen, Query.Name);
    if not Wanted then
      Continue;
    if Trim(Query.OnBeforeQuery) = '' then
    begin
      LoadQuery(Query, AData);
      Continue;
    end;

    { what the function sets is this query's alone }
    var Given := FParameters;
    FParameters := TDictionary<string, Variant>.Create;
    try
      if Given <> nil then
        for var Pair in Given do
          FParameters.Add(Pair.Key, Pair.Value);
      FNotes := AData.Notes;
      if IsWanted(Query) then
        LoadQuery(Query, AData)
      else
        AData.AddTable(Query.Name);
    finally
      FParameters.Free;
      FParameters := Given;
    end;
  end;
  FDocument.RelateTables(AData);
end;
{$ENDREGION}

procedure LoadSources(ADocument: TReportDocument; AData: TReportData; AParameters: TDictionary<string, Variant>;
  const AOnly: TArray<string>);
begin
  var Sources := TReportSources.Create(ADocument, AParameters);
  try
    Sources.Load(AData, AOnly);
  finally
    Sources.Free;
  end;
end;

var
  ReportingSourcesResStrings: array[0..11] of TResStringItem;

initialization
  ReportingSourcesResStrings[0].Res := @SSourceQuery; ReportingSourcesResStrings[0].Name := 'SSourceQuery';
  ReportingSourcesResStrings[1].Res := @SSourceConnection; ReportingSourcesResStrings[1].Name := 'SSourceConnection';
  ReportingSourcesResStrings[2].Res := @SSourceNoConnection; ReportingSourcesResStrings[2].Name := 'SSourceNoConnection';
  ReportingSourcesResStrings[3].Res := @SSourceNoRows; ReportingSourcesResStrings[3].Name := 'SSourceNoRows';
  ReportingSourcesResStrings[4].Res := @SSourceHttp; ReportingSourcesResStrings[4].Name := 'SSourceHttp';
  ReportingSourcesResStrings[5].Res := @SSourceNotJson; ReportingSourcesResStrings[5].Name := 'SSourceNotJson';
  ReportingSourcesResStrings[6].Res := @SSourceBrace; ReportingSourcesResStrings[6].Name := 'SSourceBrace';
  ReportingSourcesResStrings[7].Res := @SSourceNoRowsYet; ReportingSourcesResStrings[7].Name := 'SSourceNoRowsYet';
  ReportingSourcesResStrings[8].Res := @SSourceNoScript; ReportingSourcesResStrings[8].Name := 'SSourceNoScript';
  ReportingSourcesResStrings[9].Res := @SSourceNoHandler; ReportingSourcesResStrings[9].Name := 'SSourceNoHandler';
  ReportingSourcesResStrings[10].Res := @SSourceOnServer; ReportingSourcesResStrings[10].Name := 'SSourceOnServer';
  ReportingSourcesResStrings[11].Res := @SSourceNotOnServer; ReportingSourcesResStrings[11].Name := 'SSourceNotOnServer';
  RegisterLangStrings('Reporting.Sources', ReportingSourcesResStrings);
  ReportSourceLoad := LoadSources;

finalization
  ReportSourceLoad := nil;
  ReportServerLink := nil;
  UnregisterLangStrings(ReportingSourcesResStrings);

end.
