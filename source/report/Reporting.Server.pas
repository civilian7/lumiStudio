unit Reporting.Server;

{ A client of the report server: the templates and their data are there, and the pages come here ready to be shown,
  printed and exported.

    var Server := autofree TReportServer.Create('https://reports.example.com', ApiKey);
    Server.Parameters['orderNo'] := 1024;
    var Pages := autofree Server.LoadPages('invoice');
    PreviewReportPages(Pages);

  What the template asks of the reader is asked with its own dialog:

    var Questions := autofree Server.LoadQuestions('invoice');
    if AskReportParameters(Questions, nil, Server.Values) then ...

  The calls wait for the answer: from a thread of its own where a window must go on. No screen. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Json,
  Reporting.Data,
  Reporting.Model,
  Reporting.Pages,
  Reporting.Sources;
{$ENDREGION}

type
  { Status 0: the server was not reached, or what came is none of its answers }
  EReportServer = class(Exception)
  private
    FStatus: Integer;
  public
    constructor Create(AStatus: Integer; const AText: string);
    property Status: Integer read FStatus;
  end;

  TReportServerItem = record
    Id, Title: string;
    Version: Integer;
    ChangedAt: TDateTime;
    ChangedBy: string;
  end;

  { of a template that was sent }
  TReportServerUpload = record
    Version: Integer;
    { what keeps the server from making it: a connection it does not know }
    Problems: TArray<string>;
  end;

  TReportServer = class
  private
    FAddress: string;
    FApiKey: string;
    FTimeout: Integer;
    FValues: TDictionary<string, Variant>;
    function GetParameter(const AParameter: string): Variant;
    procedure SetParameter(const AParameter: string; const AValue: Variant);
    procedure AddValues(AOrder: TJsonObject);
    function Send(const AMethod, APath, AContentType: string; const ABody: TBytes): TBytes;
    function SendForJson(const AMethod, APath, AContentType: string; const ABody: TBytes): TJsonObject;
  public
    { AAddress: the server's, without /reports }
    constructor Create(const AAddress, AApiKey: string);
    destructor Destroy; override;
    function LoadList: TArray<TReportServerItem>;
    { the parameters the template asks for and its dialogs, as a template without bands; the caller frees it }
    function LoadQuestions(const AReport: string): TReportDocument;
    { the report made with Parameters, as it is shown and printed; the caller frees the pages }
    function LoadPages(const AReport: string): TReportPages;
    { the same as a file: pdf, xlsx, hwpx, pages, or png (one page, from 1) }
    function LoadFile(const AReport, AFormat: string; APage: Integer = 1; ADpi: Integer = 150): TBytes;

    { with a key that may design. What a template says of addresses, users and passwords is taken out before it is sent }
    function UploadTemplate(const AReport, ATemplate: string): TReportServerUpload;
    { AVersion 0: the newest }
    function LoadTemplate(const AReport: string; AVersion: Integer = 0): string;
    procedure DeleteReport(const AReport: string);
    { what the templates may name }
    function LoadConnections: TArray<TReportServerConnection>;
    { the rows AQuery brings on the server with Values as its parameters, into AData under the query's name.
      AMaxRows 0: as many as the server gives. True: there are more of them }
    function LoadRows(AQuery: TReportQuery; AData: TReportData; AMaxRows: Integer = 0): Boolean;

    { Null forgets it: the template's own value is used }
    property Parameters[const AParameter: string]: Variant read GetParameter write SetParameter;
    { the same by the small-letter name, for AskReportParameters }
    property Values: TDictionary<string, Variant> read FValues;
    property Address: string read FAddress;
    { milliseconds a call may take }
    property Timeout: Integer read FTimeout write FTimeout;
  end;

{ The queries whose connection is on the server get their rows from this one from now on, in every template the program
  makes itself. For a designer: the key is one that may design. Set before reports are made; an empty address: none }
procedure UseReportServer(const AAddress, AApiKey: string);

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Variants,
  System.DateUtils,
  System.NetEncoding,
  Net.HttpClient,
  Net.HttpRequest,
  Reporting.PageFile;
{$ENDREGION}

resourcestring
  SReportServerNone = '리포트 서버에 연결하지 못했습니다: %s';
  SReportServerRefused = '리포트 서버가 거절했습니다(%d): %s';
  SReportServerMoreRows = '쿼리 %s: 리포트 서버가 처음 %d행만 보냈습니다';
  SReportServerOther = '리포트 서버의 응답이 아닙니다: %s';

const
  JsonType = 'application/json';
  { milliseconds, for what the server knows without a database }
  ShortTimeout = 20000;
  ConnectionsPath = '/reports/connections';

constructor EReportServer.Create(AStatus: Integer; const AText: string);
begin
  inherited Create(AText);
  FStatus := AStatus;
end;

constructor TReportServer.Create(const AAddress, AApiKey: string);
begin
  inherited Create;
  FAddress := AAddress.TrimRight(['/']);
  FApiKey := AApiKey;
  FTimeout := 120000;
  FValues := TDictionary<string, Variant>.Create;
end;

destructor TReportServer.Destroy;
begin
  FValues.Free;
  inherited;
end;

function TReportServer.GetParameter(const AParameter: string): Variant;
begin
  if not FValues.TryGetValue(LowerCase(AParameter), Result) then
    Result := Null;
end;

procedure TReportServer.SetParameter(const AParameter: string; const AValue: Variant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
    FValues.Remove(LowerCase(AParameter))
  else
    FValues.AddOrSetValue(LowerCase(AParameter), AValue);
end;

function PathOf(const AReport: string): string;
begin
  { it begins with a slash }
  Result := '/reports' + TNetEncoding.URL.EncodePath(AReport, [Ord('/'), Ord('?'), Ord('#'), Ord('%')]);
end;

{ what a refusal says of itself (RFC 9457), else its body }
function ReasonOf(const ABody: string): string;
begin
  Result := Trim(ABody);
  try
    var Root := autofree TJsonBaseObject.Parse(ABody);
    if Root is TJsonObject then
      for var Field in TArray<string>.Create('detail', 'title') do
        if TJsonObject(Root).S[Field] <> '' then
          Exit(TJsonObject(Root).S[Field]);
  except
    { no JSON: something else than the server answered }
  end;
end;

function TReportServer.Send(const AMethod, APath, AContentType: string; const ABody: TBytes): TBytes;
begin
  var Client: IHttpClient := THttpClient.Create(1);
  Client.Timeout := FTimeout;
  var Request := THttpRequest.New(AMethod, FAddress + APath, Client).Bearer(FApiKey);
  if AContentType <> '' then
    Request.ContentType(AContentType).BodyBytes(ABody);

  var Reply := Request.Send;
  if Reply.StatusCode = 0 then
    raise EReportServer.Create(0, Format(SRes(@SReportServerNone), [Reply.Error]));
  if (Reply.StatusCode < 200) or (Reply.StatusCode > 299) then
    raise EReportServer.Create(Reply.StatusCode, Format(SRes(@SReportServerRefused), [Reply.StatusCode, ReasonOf(Reply.Body)]));
  Result := Reply.BodyBytes;
end;

function TReportServer.SendForJson(const AMethod, APath, AContentType: string; const ABody: TBytes): TJsonObject;
begin
  var Text := TEncoding.UTF8.GetString(Send(AMethod, APath, AContentType, ABody));
  var Root: TJsonBaseObject := nil;
  try
    Root := TJsonBaseObject.Parse(Text);
  except
    { told below }
  end;
  if not (Root is TJsonObject) then
  begin
    Root.Free;
    raise EReportServer.Create(0, Format(SRes(@SReportServerOther), [Copy(Text, 1, 200)]));
  end;
  Result := TJsonObject(Root);
end;

function TReportServer.LoadList: TArray<TReportServerItem>;
begin
  Result := nil;
  var Answer := autofree SendForJson('GET', '/reports', '', nil);
  var Items := Answer.A['Items'];
  for var I := 0 to Items.Count - 1 do
  begin
    var Entry := Items.O[I];
    var Item: TReportServerItem;
    Item.Id := Entry.S['Id'];
    Item.Title := Entry.S['Title'];
    Item.Version := Entry.I['Version'];
    Item.ChangedAt := UnixToDateTime(Entry.L['ChangedAt'], False);
    Item.ChangedBy := Entry.S['ChangedBy'];
    Result := Result + [Item];
  end;
end;

function TReportServer.LoadQuestions(const AReport: string): TReportDocument;
begin
  var Answer := autofree SendForJson('GET', PathOf(AReport), '', nil);
  Result := TReportDocument.Create;
  try
    Result.ReadsFiles := False;
    Result.LoadFromText(Answer.S['Questions']);
  except
    Result.Free;
    raise;
  end;
end;

procedure TReportServer.AddValues(AOrder: TJsonObject);
begin
  var Given := AOrder.A['Parameters'];
  for var Pair in FValues do
  begin
    var Parameter := Given.AddObject;
    Parameter.S['Name'] := Pair.Key;
    Parameter.S['Value'] := ReportSourceText(Pair.Value);
  end;
end;

function TReportServer.LoadFile(const AReport, AFormat: string; APage, ADpi: Integer): TBytes;
begin
  var Order := autofree TJsonObject.Create;
  Order.S['Format'] := AFormat;
  if SameText(AFormat, 'png') then
  begin
    Order.I['Page'] := APage;
    Order.I['Dpi'] := ADpi;
  end;
  AddValues(Order);
  Result := Send('POST', PathOf(AReport) + '/print', JsonType, TEncoding.UTF8.GetBytes(Order.ToJSON));
end;

function TReportServer.LoadPages(const AReport: string): TReportPages;
begin
  Result := TReportPageFile.FromBytes(LoadFile(AReport, 'pages'));
end;

function TReportServer.UploadTemplate(const AReport, ATemplate: string): TReportServerUpload;
begin
  var Answer := autofree SendForJson('POST', PathOf(AReport) + '/template', 'application/xml',
    TEncoding.UTF8.GetBytes(ReportTemplateForServer(ATemplate)));
  Result.Version := Answer.I['Version'];
  Result.Problems := nil;
  var Problems := Answer.A['Problems'];
  for var I := 0 to Problems.Count - 1 do
    Result.Problems := Result.Problems + [Problems.S[I]];
end;

function TReportServer.LoadTemplate(const AReport: string; AVersion: Integer): string;
begin
  Result := TEncoding.UTF8.GetString(Send('GET', PathOf(AReport) + '/template' + (if AVersion = 0 then '' else
    '?version=' + IntToStr(AVersion)), '', nil));
end;

procedure TReportServer.DeleteReport(const AReport: string);
begin
  Send('DELETE', PathOf(AReport), '', nil);
end;

function TReportServer.LoadConnections: TArray<TReportServerConnection>;
begin
  Result := nil;
  var Answer := autofree SendForJson('GET', ConnectionsPath, '', nil);
  var Items := Answer.A['Items'];
  for var I := 0 to Items.Count - 1 do
  begin
    var Item: TReportServerConnection;
    Item.Name := Items.O[I].S['Name'];
    Item.Kind := if Items.O[I].S['Kind'] = 'rest' then rcRest else rcDatabase;
    Result := Result + [Item];
  end;
end;

function TReportServer.LoadRows(AQuery: TReportQuery; AData: TReportData; AMaxRows: Integer): Boolean;
begin
  var Order := autofree TJsonObject.Create;
  Order.S['Name'] := AQuery.Name;
  Order.S['Sql'] := AQuery.Sql.Text;
  Order.S['Method'] := AQuery.Method;
  Order.S['Path'] := AQuery.Path;
  Order.S['Body'] := AQuery.Body.Text;
  Order.S['RowsPath'] := AQuery.RowsPath;
  if AMaxRows > 0 then
    Order.I['MaxRows'] := AMaxRows;
  { this client reads them; a server sends others the numbers of before }
  Order.B['Decimals'] := True;
  AddValues(Order);
  var Answer := autofree SendForJson('POST', ConnectionsPath + TNetEncoding.URL.EncodePath(AQuery.Connection,
    [Ord('/'), Ord('?'), Ord('#'), Ord('%')]) + '/rows', JsonType, TEncoding.UTF8.GetBytes(Order.ToJSON));
  AData.AddTablesFromJson(Answer.A['Tables']);
  Result := Answer.B['HasMore'];
end;

{$REGION 'the link'}
type
  TReportServerLink = class(TInterfacedObject, IReportServerLink)
  private
    FAddress, FApiKey: string;
  public
    constructor Create(const AAddress, AApiKey: string);
    function LoadConnections: TArray<TReportServerConnection>;
    procedure LoadRows(AQuery: TReportQuery; AParameters: TDictionary<string, Variant>; AData: TReportData;
      AMaxRows: Integer);
  end;

constructor TReportServerLink.Create(const AAddress, AApiKey: string);
begin
  inherited Create;
  FAddress := AAddress;
  FApiKey := AApiKey;
end;

function TReportServerLink.LoadConnections: TArray<TReportServerConnection>;
begin
  var Server := autofree TReportServer.Create(FAddress, FApiKey);
  Server.Timeout := ShortTimeout;
  Result := Server.LoadConnections;
end;

procedure TReportServerLink.LoadRows(AQuery: TReportQuery; AParameters: TDictionary<string, Variant>;
  AData: TReportData; AMaxRows: Integer);
begin
  { one of its own: this may be called from several threads }
  var Server := autofree TReportServer.Create(FAddress, FApiKey);
  for var Pair in AParameters do
    Server.Parameters[Pair.Key] := Pair.Value;
  { rows the template itself leaves out are not missed }
  if Server.LoadRows(AQuery, AData, AMaxRows) and (AMaxRows = 0) then
    AData.Notes.Add(SRes(@SReportServerMoreRows, [AQuery.Name, AData.FindTable(AQuery.Name).RowCount]));
end;

procedure UseReportServer(const AAddress, AApiKey: string);
begin
  ReportServerLink := if AAddress = '' then nil else IReportServerLink(TReportServerLink.Create(AAddress, AApiKey));
end;
{$ENDREGION}

var
  ReportingServerResStrings: array[0..3] of TResStringItem;

initialization
  ReportingServerResStrings[0].Res := @SReportServerNone; ReportingServerResStrings[0].Name := 'SReportServerNone';
  ReportingServerResStrings[1].Res := @SReportServerRefused; ReportingServerResStrings[1].Name := 'SReportServerRefused';
  ReportingServerResStrings[2].Res := @SReportServerOther; ReportingServerResStrings[2].Name := 'SReportServerOther';
  ReportingServerResStrings[3].Res := @SReportServerMoreRows; ReportingServerResStrings[3].Name := 'SReportServerMoreRows';
  RegisterLangStrings('Reporting.Server', ReportingServerResStrings);

finalization
  UnregisterLangStrings(ReportingServerResStrings);

end.
