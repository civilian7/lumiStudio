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
  Reporting.Model,
  Reporting.Pages;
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

    { with a key that may design }
    function UploadTemplate(const AReport, ATemplate: string): TReportServerUpload;
    { AVersion 0: the newest }
    function LoadTemplate(const AReport: string; AVersion: Integer = 0): string;
    procedure DeleteReport(const AReport: string);

    { Null forgets it: the template's own value is used }
    property Parameters[const AParameter: string]: Variant read GetParameter write SetParameter;
    { the same by the small-letter name, for AskReportParameters }
    property Values: TDictionary<string, Variant> read FValues;
    property Address: string read FAddress;
    { milliseconds a call may take }
    property Timeout: Integer read FTimeout write FTimeout;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Variants,
  System.DateUtils,
  System.NetEncoding,
  Net.HttpClient,
  Net.HttpRequest,
  Reporting.PageFile,
  Reporting.Sources;
{$ENDREGION}

resourcestring
  SReportServerNone = '리포트 서버에 연결하지 못했습니다: %s';
  SReportServerRefused = '리포트 서버가 거절했습니다(%d): %s';
  SReportServerOther = '리포트 서버의 응답이 아닙니다: %s';

const
  JsonType = 'application/json';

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

function TReportServer.LoadFile(const AReport, AFormat: string; APage, ADpi: Integer): TBytes;
begin
  var Order := autofree TJsonObject.Create;
  Order.S['Format'] := AFormat;
  if SameText(AFormat, 'png') then
  begin
    Order.I['Page'] := APage;
    Order.I['Dpi'] := ADpi;
  end;
  var Given := Order.A['Parameters'];
  for var Pair in FValues do
  begin
    var Parameter := Given.AddObject;
    Parameter.S['Name'] := Pair.Key;
    Parameter.S['Value'] := ReportSourceText(Pair.Value);
  end;
  Result := Send('POST', PathOf(AReport) + '/print', JsonType, TEncoding.UTF8.GetBytes(Order.ToJSON));
end;

function TReportServer.LoadPages(const AReport: string): TReportPages;
begin
  Result := TReportPageFile.FromBytes(LoadFile(AReport, 'pages'));
end;

function TReportServer.UploadTemplate(const AReport, ATemplate: string): TReportServerUpload;
begin
  var Answer := autofree SendForJson('POST', PathOf(AReport) + '/template', 'application/xml',
    TEncoding.UTF8.GetBytes(ATemplate));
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

var
  ReportingServerResStrings: array[0..2] of TResStringItem;

initialization
  ReportingServerResStrings[0].Res := @SReportServerNone; ReportingServerResStrings[0].Name := 'SReportServerNone';
  ReportingServerResStrings[1].Res := @SReportServerRefused; ReportingServerResStrings[1].Name := 'SReportServerRefused';
  ReportingServerResStrings[2].Res := @SReportServerOther; ReportingServerResStrings[2].Name := 'SReportServerOther';
  RegisterLangStrings('Reporting.Server', ReportingServerResStrings);

finalization
  UnregisterLangStrings(ReportingServerResStrings);

end.
