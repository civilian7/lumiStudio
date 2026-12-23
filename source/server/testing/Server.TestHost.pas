unit Server.TestHost;

(* A service under test without a network: a call goes through everything a request does on the server - who calls,
  may they, the input's check, the service, the answer - except the socket.

    var Host := autofree TServiceTestHost.Create(TOrderService, 'sqlite::memory:');
    Host.LoginAs('kim', ['sales']);
    var Order := Host.Post<TOrderInput, TOrder>('', NewOrder);
    Host.ExpectStatus(409).Put<TOrderInput, TOrder>($'/{Order.Id}', StaleOrder);

  A call whose status is not the one expected (2xx when nothing was said) raises ETestCall with the answer. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  System.Json,
  System.JsonMapper,
  Data.Sql.Components,
  Server.Config,
  Server.Contract,
  Server.Databases,
  Server.Pipeline;
{$ENDREGION}

type
  ETestCall = class(Exception);

  TServiceTestHost = class
  strict private
    FConfig: TServerConfig;
    FDatabases: TDatabasePools;
    FExpected: Integer;
    FHeaders: TStringList;
    FLastBody: string;
    FLastHeaders: TStringList;
    FLastStatus: Integer;
    FPipeline: TServicePipeline;
    FRoles: TArray<string>;
    FServiceName: string;
    FUserName: string;
    { the answer's JSON; '' when its status is not a success }
    function CallText(const AMethod, APath, ABody: string): string;
  public
    { the tested service as "test"; ADatabase: the address of its main database, '' for none; ASettings: the JSON of its
      settings }
    constructor Create(AClass: TLumiServiceClass; const ADatabase: string = ''; const ASettings: string = '');
    { a whole configuration, for the services registered in the program; paths start with the service's name then }
    constructor CreateFromConfig(const AConfig: string);
    destructor Destroy; override;

    { who the following calls come from }
    procedure LoginAs(const AUserName: string; const ARoles: array of string);
    procedure Logout;
    { a header of the following calls; an empty value takes it away }
    procedure SetHeader(const AHeader, AValue: string);
    { the next call must be answered with this status; its result is empty when that is an error's }
    function ExpectStatus(AStatus: Integer): TServiceTestHost;

    function Get<TAnswer>(const APath: string): TAnswer;
    function Post<TInput, TAnswer>(const APath: string; const AInput: TInput): TAnswer;
    function Put<TInput, TAnswer>(const APath: string; const AInput: TInput): TAnswer;
    function Patch<TAnswer>(const APath, AJson: string): TAnswer;
    procedure Delete(const APath: string);
    { a request as it is written, whatever its answer: the status comes back, the rest is in LastBody }
    function Send(const AMethod, APath: string; const ABody: string = '';
      const AContentType: string = 'application/json'): Integer;

    { the test's own look at the database, to fill it and to see what a call left }
    procedure UseDatabase(const AWork: TProc<TDatabase>);

    property LastStatus: Integer read FLastStatus;
    property LastBody: string read FLastBody;
    { Name=value }
    property LastHeaders: TStringList read FLastHeaders;
    property Pipeline: TServicePipeline read FPipeline;
  end;

{ for the generic methods: an array's JSON as the record the mapper reads, a record's as it is }
function AnswerJson(const AText: string; AType: PTypeInfo): string;

implementation

type
  { the caller is the test's say, not a token's }
  TTestPipeline = class(TServicePipeline)
  public
    UserName: string;
    UserRoles: TArray<string>;
  protected
    function Authenticate(ARequest: TServerRequest): TServiceUser; override;
  end;

  TTestRequest = class(TServerRequest)
  strict private
    FHeaders: TStringList;
  public
    constructor Create(AHeaders: TStringList);
    function Header(const AHeader: string): string; override;
  end;

function TTestPipeline.Authenticate(ARequest: TServerRequest): TServiceUser;
begin
  Result := if UserName = '' then nil else TServiceUser.Create(UserName, UserRoles);
end;

constructor TTestRequest.Create(AHeaders: TStringList);
begin
  inherited Create;
  FHeaders := AHeaders;
end;

function TTestRequest.Header(const AHeader: string): string;
begin
  Result := FHeaders.Values[AHeader];
end;

function AnswerJson(const AText: string; AType: PTypeInfo): string;
begin
  Result := if AType^.Kind = tkDynArray then '{"Items":' + AText + '}' else AText;
end;

const
  TestServiceName = 'test';

constructor TServiceTestHost.Create(AClass: TLumiServiceClass; const ADatabase, ASettings: string);
begin
  inherited Create;
  FServiceName := TestServiceName;
  FHeaders := TStringList.Create;
  FLastHeaders := TStringList.Create;

  var Config := autofree TJsonObject.Create;
  if ADatabase <> '' then
    Config.O['databases'].O[DefaultDatabaseName].S['uri'] := ADatabase;
  if ASettings <> '' then
    Config.O['services'].O[TestServiceName].O['settings'] := TJsonBaseObject.Parse(ASettings) as TJsonObject;
  FConfig := TServerConfig.Create(Config.ToJSON, GetCurrentDir);
  FDatabases := TDatabasePools.Create(FConfig);
  FPipeline := TTestPipeline.Create(FConfig, FDatabases, nil);

  var Registration: TServiceRegistration;
  Registration.Name := TestServiceName;
  Registration.ServiceClass := AClass;
  Registration.PackageName := '';
  Registration.ContractVersion := ServiceContractVersion;
  FPipeline.AddService(Registration, False);
  FPipeline.SetReady;
end;

constructor TServiceTestHost.CreateFromConfig(const AConfig: string);
begin
  inherited Create;
  FHeaders := TStringList.Create;
  FLastHeaders := TStringList.Create;
  FConfig := TServerConfig.Create(AConfig, GetCurrentDir);
  FDatabases := TDatabasePools.Create(FConfig);
  FPipeline := TTestPipeline.Create(FConfig, FDatabases, nil);
  for var Registration in RegisteredServices do
    FPipeline.AddService(Registration, False);
  FPipeline.SetReady;
end;

destructor TServiceTestHost.Destroy;
begin
  FPipeline.Free;
  FDatabases.Free;
  FConfig.Free;
  FHeaders.Free;
  FLastHeaders.Free;
  inherited Destroy;
end;

procedure TServiceTestHost.LoginAs(const AUserName: string; const ARoles: array of string);
begin
  FUserName := AUserName;
  FRoles := nil;
  for var Role in ARoles do
    FRoles := FRoles + [Role];
end;

procedure TServiceTestHost.Logout;
begin
  FUserName := '';
  FRoles := nil;
end;

procedure TServiceTestHost.SetHeader(const AHeader, AValue: string);
begin
  FHeaders.Values[AHeader] := AValue;
end;

function TServiceTestHost.ExpectStatus(AStatus: Integer): TServiceTestHost;
begin
  FExpected := AStatus;
  Result := Self;
end;

function TServiceTestHost.Send(const AMethod, APath, ABody, AContentType: string): Integer;
begin
  var Headers := autofree TStringList.Create;
  Headers.Assign(FHeaders);
  if (ABody <> '') and (AContentType <> '') then
    Headers.Values['Content-Type'] := AContentType;

  var Request := autofree TTestRequest.Create(Headers);
  Request.Method := AMethod;
  var Address := if (FServiceName = '') or APath.StartsWith('/health/') then APath else '/' + FServiceName + APath;
  var Question := Address.IndexOf('?');
  Request.Path := if Question < 0 then Address else Address.Substring(0, Question);
  Request.Query := if Question < 0 then '' else Address.Substring(Question + 1);
  Request.Body := TEncoding.UTF8.GetBytes(ABody);
  Request.HasBody := ABody <> '';
  Request.PeerAddress := 'test';

  var Pipeline := FPipeline as TTestPipeline;
  Pipeline.UserName := FUserName;
  Pipeline.UserRoles := FRoles;
  var Answer := autofree TServerAnswer.Create;
  Pipeline.Handle(Request, Answer);

  FLastStatus := Answer.Status;
  FLastBody := Answer.Body;
  FLastHeaders.Assign(Answer.Headers);
  FLastHeaders.Values['Content-Type'] := Answer.ContentType;
  Result := FLastStatus;
end;

function TServiceTestHost.CallText(const AMethod, APath, ABody: string): string;
begin
  var Expected := FExpected;
  FExpected := 0;
  Send(AMethod, APath, ABody);

  var IsSuccess := (FLastStatus >= 200) and (FLastStatus <= 299);
  if (if Expected = 0 then not IsSuccess else FLastStatus <> Expected) then
    raise ETestCall.CreateFmt('%s %s: status %d, expected %s; %s', [AMethod, APath, FLastStatus,
      if Expected = 0 then '2xx' else IntToStr(Expected), FLastBody]);
  Result := if IsSuccess then FLastBody else '';
end;

function TServiceTestHost.Get<TAnswer>(const APath: string): TAnswer;
begin
  Result := Default(TAnswer);
  var Text := CallText('GET', APath, '');
  if Text = '' then
    Exit;
  if PTypeInfo(TypeInfo(TAnswer))^.Kind = tkDynArray then
    Result := TJsonMapper.FromJson<TArrayHolder<TAnswer>>(AnswerJson(Text, TypeInfo(TAnswer))).Items
  else
    Result := TJsonMapper.FromJson<TAnswer>(Text);
end;

function TServiceTestHost.Post<TInput, TAnswer>(const APath: string; const AInput: TInput): TAnswer;
begin
  Result := Default(TAnswer);
  var Text := CallText('POST', APath, TJsonMapper.ToJsonString<TInput>(AInput));
  if Text <> '' then
    Result := TJsonMapper.FromJson<TAnswer>(Text);
end;

function TServiceTestHost.Put<TInput, TAnswer>(const APath: string; const AInput: TInput): TAnswer;
begin
  Result := Default(TAnswer);
  var Text := CallText('PUT', APath, TJsonMapper.ToJsonString<TInput>(AInput));
  if Text <> '' then
    Result := TJsonMapper.FromJson<TAnswer>(Text);
end;

function TServiceTestHost.Patch<TAnswer>(const APath, AJson: string): TAnswer;
begin
  Result := Default(TAnswer);
  var Text := CallText('PATCH', APath, AJson);
  if Text <> '' then
    Result := TJsonMapper.FromJson<TAnswer>(Text);
end;

procedure TServiceTestHost.Delete(const APath: string);
begin
  CallText('DELETE', APath, '');
end;

procedure TServiceTestHost.UseDatabase(const AWork: TProc<TDatabase>);
begin
  var Database := autofree FDatabases.Borrow(DefaultDatabaseName);
  AWork(Database);
end;

end.
