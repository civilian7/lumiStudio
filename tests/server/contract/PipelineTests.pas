unit PipelineTests;

{ What a request goes through: addresses, bodies, answers, failures, the setting up of a service. }

interface

{$REGION 'uses'}
uses
  fpcunit,
  testregistry,
  Server.Contract,
  Server.TestHost;
{$ENDREGION}

type
  TPipelineTests = class(TTestCase)
  strict private
    FHost: TServiceTestHost;
    procedure CheckRefused(AClass: TLumiServiceClass; const AText: string; const ASettings: string = '');
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Path_ValueIsDecoded;
    procedure Path_EncodedSlashStaysInItsPart;
    procedure Path_BrokenCode_Is400;
    procedure Path_FixedPartGoesBeforeAName;
    procedure Path_Unknown_Is404;
    procedure Method_Wrong_Is405WithAllow;
    procedure Query_IsDecoded;
    procedure Body_Empty_Is400;
    procedure Body_BrokenJson_Is400;
    procedure Body_Array_Is400;
    procedure Body_OtherType_Is415;
    procedure Body_TooLarge_Is413;
    procedure Body_WrongTypes_NameEachField;
    procedure Body_EveryTypeComesThrough;
    procedure Body_NestedRulesNameTheirPlace;
    procedure Body_NullIsLeftOutButKnown;
    procedure Answer_ArrayOfRecords;
    procedure RequestId_IsKeptOrMade;
    procedure Failure_Is500WithTheNumberOnly;
    procedure ServiceError_WithSuccessStatus_Is500;
    procedure Page_IsHeldToTheLimit;
    procedure Cors_OnlyForTheOriginsNamed;
    procedure Drain_RefusesWorkAndIsNotReady;
    procedure Database_NotConfigured_Is500;
    procedure Setup_WrongServicesAreRefused;
    procedure Setup_WrongSettingsAreRefused;
    procedure Setup_DeclaredDatabaseMustBeThere;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Server.Validation,
  TestChk;
{$ENDREGION}

type
  TColorName = (red, green);

  TLineInput = record
    [VMin(1)]
    Quantity: Integer;
  end;

  TEchoInput = record
    [VRequired]
    Text: string;
    Flag: Boolean;
    Color: TColorName;
    Large: Int64;
    Small: Byte;
    Rate: Double;
    Price: Currency;
    Day: TDateTime;
    Lines: TArray<TLineInput>;
    [VOneOf('a,b')]
    Choice: string;
  end;

  TText = record
    Text: string;
  end;

  TEchoService = class(TLumiService)
  strict private
    function Echo(const ACall: TServiceCall; const AInput: TEchoInput): TEchoInput;
    function Fail(const ACall: TServiceCall; const AInput: TNoInput): TText;
    function FixedPart(const ACall: TServiceCall; const AInput: TNoInput): TText;
    function HasColor(const ACall: TServiceCall; const AInput: TEchoInput): TText;
    function ListTexts(const ACall: TServiceCall; const AInput: TNoInput): TArray<TText>;
    function PageText(const ACall: TServiceCall; const AInput: TNoInput): TText;
    function PathPart(const ACall: TServiceCall; const AInput: TNoInput): TText;
    function QueryPart(const ACall: TServiceCall; const AInput: TNoInput): TText;
    function UseDatabase(const ACall: TServiceCall; const AInput: TNoInput): TText;
    function WrongStatus(const ACall: TServiceCall; const AInput: TNoInput): TText;
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

procedure TEchoService.Routes(const ARoutes: TServiceRoutes);
begin
  { a name before the fixed part it could take: the order they are written in does not count }
  ARoutes.Get<TText>('/parts/:part', PathPart).AllowAnonymous;
  ARoutes.Get<TText>('/parts/fixed', FixedPart).AllowAnonymous;
  ARoutes.Post<TEchoInput, TEchoInput>('/echo', Echo).AllowAnonymous;
  ARoutes.Patch<TEchoInput, TText>('/echo', HasColor).AllowAnonymous;
  ARoutes.Get<TArray<TText>>('/texts', ListTexts).AllowAnonymous;
  ARoutes.Get<TText>('/query', QueryPart).AllowAnonymous;
  ARoutes.Get<TText>('/page', PageText).AllowAnonymous;
  ARoutes.Get<TText>('/fail', Fail).AllowAnonymous;
  ARoutes.Get<TText>('/status', WrongStatus).AllowAnonymous;
  ARoutes.Get<TText>('/database', UseDatabase).AllowAnonymous;
end;

function TEchoService.PathPart(const ACall: TServiceCall; const AInput: TNoInput): TText;
begin
  Result.Text := 'part ' + ACall.PathText('part');
end;

function TEchoService.FixedPart(const ACall: TServiceCall; const AInput: TNoInput): TText;
begin
  Result.Text := 'fixed';
end;

function TEchoService.QueryPart(const ACall: TServiceCall; const AInput: TNoInput): TText;
begin
  Result.Text := ACall.QueryText('q', 'none');
end;

function TEchoService.PageText(const ACall: TServiceCall; const AInput: TNoInput): TText;
begin
  Result.Text := $'{ACall.Page.Offset} {ACall.Page.Limit}';
end;

function TEchoService.Echo(const ACall: TServiceCall; const AInput: TEchoInput): TEchoInput;
begin
  Result := AInput;
end;

function TEchoService.HasColor(const ACall: TServiceCall; const AInput: TEchoInput): TText;
begin
  Result.Text := BoolToStr(ACall.HasInput('Color'), 'given', 'left out');
end;

function TEchoService.ListTexts(const ACall: TServiceCall; const AInput: TNoInput): TArray<TText>;
begin
  var First, Second: TText;
  First.Text := 'one';
  Second.Text := 'two';
  Result := [First, Second];
end;

function TEchoService.Fail(const ACall: TServiceCall; const AInput: TNoInput): TText;
begin
  Result := Default(TText);
  raise Exception.Create('table secret_table is not there');
end;

function TEchoService.WrongStatus(const ACall: TServiceCall; const AInput: TNoInput): TText;
begin
  Result := Default(TText);
  raise EServiceError.Create(200, 'not an error');
end;

function TEchoService.UseDatabase(const ACall: TServiceCall; const AInput: TNoInput): TText;
begin
  Result.Text := ACall.Database.URI;
end;

{ services that must not start }

type
  TNoRouteService = class(TLumiService)
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

  TSameAddressService = class(TEchoService)
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

  TPointerAnswer = record
    Text: string;
    Owner: TObject;
  end;

  TUnfitService = class(TLumiService)
  strict private
    function Answer(const ACall: TServiceCall; const AInput: TNoInput): TPointerAnswer;
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

  TSettings = record
    [VRequired]
    Folder: string;
    Days: Integer;
  end;

  TReportService = class(TEchoService)
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

  TSettingsService = class(TEchoService)
  public
    procedure Start(const AHost: TServiceHost); override;
  end;

procedure TReportService.Routes(const ARoutes: TServiceRoutes);
begin
  inherited Routes(ARoutes);
  ARoutes.UsesDatabase('Reports');
end;

procedure TNoRouteService.Routes(const ARoutes: TServiceRoutes);
begin
end;

procedure TSameAddressService.Routes(const ARoutes: TServiceRoutes);
begin
  inherited Routes(ARoutes);
  ARoutes.Get<TText>('/parts/:other',
    function(const ACall: TServiceCall; const AInput: TNoInput): TText
    begin
      Result.Text := '';
    end);
end;

function TUnfitService.Answer(const ACall: TServiceCall; const AInput: TNoInput): TPointerAnswer;
begin
  Result.Text := '';
  Result.Owner := nil;
end;

procedure TUnfitService.Routes(const ARoutes: TServiceRoutes);
begin
  ARoutes.Get<TPointerAnswer>('', Answer);
end;

procedure TSettingsService.Start(const AHost: TServiceHost);
begin
  AHost.Settings<TSettings>;
end;

{ TPipelineTests }

procedure TPipelineTests.SetUp;
begin
  FHost := TServiceTestHost.Create(TEchoService);
end;

procedure TPipelineTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TPipelineTests.Path_ValueIsDecoded;
begin
  Chk.AreEqual('part 가 +', FHost.Get<TText>('/parts/%EA%B0%80%20+').Text, 'text');
end;

procedure TPipelineTests.Path_EncodedSlashStaysInItsPart;
begin
  Chk.AreEqual('part a/b', FHost.Get<TText>('/parts/a%2Fb').Text, 'text');
end;

procedure TPipelineTests.Path_BrokenCode_Is400;
begin
  Chk.AreEqual(400, FHost.Send('GET', '/parts/%zz'), 'no digits');
  Chk.AreEqual(400, FHost.Send('GET', '/parts/a%2'), 'cut off');
  Chk.AreEqual(400, FHost.Send('GET', '/parts/%FF'), 'no UTF-8');
  Chk.AreEqual(400, FHost.Send('GET', '/parts/a%00b'), 'a zero');
end;

procedure TPipelineTests.Path_FixedPartGoesBeforeAName;
begin
  Chk.AreEqual('fixed', FHost.Get<TText>('/parts/fixed').Text, 'text');
end;

procedure TPipelineTests.Path_Unknown_Is404;
begin
  Chk.AreEqual(404, FHost.Send('GET', '/nothing'), 'status');
  Chk.AreEqual(404, FHost.Send('GET', '/parts/a/b'), 'one part more');
end;

procedure TPipelineTests.Method_Wrong_Is405WithAllow;
begin
  Chk.AreEqual(405, FHost.Send('DELETE', '/echo'), 'status');
  Chk.AreEqual('POST, PATCH', FHost.LastHeaders.Values['Allow'], 'what it takes');
end;

procedure TPipelineTests.Query_IsDecoded;
begin
  Chk.AreEqual('a b&c', FHost.Get<TText>('/query?q=a+b%26c&q=second').Text, 'text');
  Chk.AreEqual('none', FHost.Get<TText>('/query').Text, 'default');
end;

procedure TPipelineTests.Body_Empty_Is400;
begin
  Chk.AreEqual(400, FHost.Send('POST', '/echo', ''), 'status');
end;

procedure TPipelineTests.Body_BrokenJson_Is400;
begin
  Chk.AreEqual(400, FHost.Send('POST', '/echo', '{"Text":"private words'), 'cut off');
  Chk.IsFalse(FHost.LastBody.Contains('private'), 'the body is not repeated');
  Chk.AreEqual(400, FHost.Send('POST', '/echo', '{"Text":"a"} more'), 'something after it');
  Chk.AreEqual(400, FHost.Send('POST', '/echo', '   '), 'blanks');
end;

procedure TPipelineTests.Body_Array_Is400;
begin
  Chk.AreEqual(400, FHost.Send('POST', '/echo', '[{"Text":"a"}]'), 'status');
end;

procedure TPipelineTests.Body_OtherType_Is415;
begin
  Chk.AreEqual(415, FHost.Send('POST', '/echo', '{"Text":"a"}', 'text/plain'), 'text');
  Chk.AreEqual(415, FHost.Send('POST', '/echo', '{"Text":"a"}', ''), 'none');
  Chk.AreEqual(201, FHost.Send('POST', '/echo', '{"Text":"a"}', 'application/json; charset=utf-8'), 'json');
end;

procedure TPipelineTests.Body_TooLarge_Is413;
begin
  Chk.AreEqual(413, FHost.Send('POST', '/echo', '{"Text":"' + StringOfChar('x', 4 * 1024 * 1024) + '"}'), 'status');
end;

procedure TPipelineTests.Body_WrongTypes_NameEachField;
begin
  Chk.AreEqual(400, FHost.Send('POST', '/echo', '{"Text":1,"Flag":"yes","Color":"blue","Large":1.5,"Small":300,' +
    '"Rate":"x","Day":"yesterday","Lines":{}}'), 'status');
  for var Field in ['Text', 'Flag', 'Color', 'Large', 'Small', 'Rate', 'Day', 'Lines'] do
    Chk.Contains(FHost.LastBody, '"field":"' + Field + '"', 'the fields');
end;

procedure TPipelineTests.Body_EveryTypeComesThrough;
begin
  Chk.AreEqual(201, FHost.Send('POST', '/echo', '{"text":"가","Flag":true,"Color":"green","Large":9007199254740993,' +
    '"Small":255,"Rate":0.1,"Price":19.99,"Day":"2026-12-23","Lines":[{"Quantity":3}],"Choice":"b"}'), 'status');
  for var Part in ['"Text":"가"', '"Flag":true', '"Color":"green"', '"Large":9007199254740993', '"Small":255',
    '"Rate":0.1', '"Price":19.99', '"Day":"2026-12-23T00:00:00', '"Lines":[{"Quantity":3}]', '"Choice":"b"'] do
    Chk.Contains(FHost.LastBody, Part, 'the answer');
end;

procedure TPipelineTests.Body_NestedRulesNameTheirPlace;
begin
  Chk.AreEqual(400, FHost.Send('POST', '/echo', '{"Text":"a","Lines":[{"Quantity":1},{"Quantity":0}],"Choice":"c"}'),
    'status');
  Chk.Contains(FHost.LastBody, '"field":"Lines[1].Quantity"', 'in the array');
  Chk.Contains(FHost.LastBody, '"field":"Choice"', 'one of');
end;

procedure TPipelineTests.Body_NullIsLeftOutButKnown;
begin
  Chk.AreEqual('given', FHost.Patch<TText>('/echo', '{"Text":"a","Color":null}').Text, 'null');
  Chk.AreEqual('left out', FHost.Patch<TText>('/echo', '{"Text":"a"}').Text, 'none');
  Chk.AreEqual(400, FHost.Send('PATCH', '/echo', '{"Text":null}'), 'a required null');
end;

procedure TPipelineTests.Answer_ArrayOfRecords;
begin
  var Texts := FHost.Get<TArray<TText>>('/texts');
  Chk.AreEqual('[{"Text":"one"},{"Text":"two"}]', FHost.LastBody, 'the array itself');
  Chk.AreEqual(2, Length(Texts), 'read back');
end;

procedure TPipelineTests.RequestId_IsKeptOrMade;
begin
  FHost.SetHeader('X-Request-Id', 'proxy-17');
  FHost.Send('GET', '/query');
  Chk.AreEqual('proxy-17', FHost.LastHeaders.Values['X-Request-Id'], 'kept');
  FHost.SetHeader('X-Request-Id', 'a b'#10'c');
  FHost.Send('GET', '/query');
  Chk.AreEqual(32, Length(FHost.LastHeaders.Values['X-Request-Id']), 'made');
end;

procedure TPipelineTests.Failure_Is500WithTheNumberOnly;
begin
  FHost.SetHeader('X-Request-Id', 'number-1');
  Chk.AreEqual(500, FHost.Send('GET', '/fail'), 'status');
  Chk.Contains(FHost.LastBody, '"requestId":"number-1"', 'the number');
  Chk.IsFalse(FHost.LastBody.Contains('secret_table'), 'nothing of the failure');
end;

procedure TPipelineTests.ServiceError_WithSuccessStatus_Is500;
begin
  Chk.AreEqual(500, FHost.Send('GET', '/status'), 'status');
end;

procedure TPipelineTests.Page_IsHeldToTheLimit;
begin
  Chk.AreEqual('0 200', FHost.Get<TText>('/page').Text, 'default');
  Chk.AreEqual('40 200', FHost.Get<TText>('/page?offset=40&limit=5000').Text, 'too many');
end;

procedure TPipelineTests.Cors_OnlyForTheOriginsNamed;
begin
  FHost.SetHeader('Origin', 'https://app.example.com');
  FHost.Send('GET', '/query');
  Chk.AreEqual('', FHost.LastHeaders.Values['Access-Control-Allow-Origin'], 'none are named');

  var Host := autofree TServiceTestHost.CreateFromConfig(
    '{"cors":{"origins":["https://app.example.com"]},"databases":{"main":{"uri":"sqlite::memory:"}}}');
  Host.SetHeader('Origin', 'https://app.example.com');
  Host.SetHeader('Access-Control-Request-Method', 'PUT');
  Chk.AreEqual(204, Host.Send('OPTIONS', '/customers/1'), 'asked before');
  Chk.AreEqual('https://app.example.com', Host.LastHeaders.Values['Access-Control-Allow-Origin'], 'allowed');
  Host.SetHeader('Origin', 'https://other.example.com');
  Host.Send('OPTIONS', '/customers/1');
  Chk.AreEqual('', Host.LastHeaders.Values['Access-Control-Allow-Origin'], 'another');
end;

procedure TPipelineTests.Drain_RefusesWorkAndIsNotReady;
begin
  Chk.AreEqual(200, FHost.Send('GET', '/health/ready'), 'ready');
  FHost.Pipeline.BeginDrain;
  Chk.AreEqual(503, FHost.Send('GET', '/health/ready'), 'not ready');
  Chk.AreEqual(200, FHost.Send('GET', '/health/live'), 'live');
  Chk.AreEqual(503, FHost.Send('GET', '/query'), 'no work');
  Chk.AreEqual('1', FHost.LastHeaders.Values['Retry-After'], 'when to come back');
end;

procedure TPipelineTests.Database_NotConfigured_Is500;
begin
  Chk.AreEqual(500, FHost.Send('GET', '/database'), 'status');
end;

procedure TPipelineTests.CheckRefused(AClass: TLumiServiceClass; const AText, ASettings: string);
begin
  try
    var Host := autofree TServiceTestHost.Create(AClass, '', ASettings);
    Host.Logout;
  except
    on E: EServiceSetup do
    begin
      Chk.Contains(E.Message, AText, string(AClass.ClassName));
      Exit;
    end;
  end;
  TAssert.Fail(string(AClass.ClassName) + ' started');
end;

procedure TPipelineTests.Setup_WrongServicesAreRefused;
begin
  CheckRefused(TNoRouteService, 'no route');
  CheckRefused(TSameAddressService, 'the same address');
  CheckRefused(TUnfitService, 'Owner');
end;

procedure TPipelineTests.Setup_WrongSettingsAreRefused;
begin
  CheckRefused(TSettingsService, 'Folder: required');
  CheckRefused(TSettingsService, 'Folders: unknown key', '{"Folder":"a","Folders":"b"}');
  CheckRefused(TSettingsService, 'Days: must be a whole number', '{"Folder":"a","Days":"3"}');
  CheckRefused(TEchoService, 'does not read', '{"Folder":"a"}');
  var Host := autofree TServiceTestHost.Create(TSettingsService, '', '{"Folder":"a","Days":3}');
  Chk.AreEqual(200, Host.Send('GET', '/query'), 'the right ones');
end;

procedure TPipelineTests.Setup_DeclaredDatabaseMustBeThere;
begin
  CheckRefused(TReportService, 'uses the database "reports"');
end;

initialization
  RegisterTest(TPipelineTests);

end.
