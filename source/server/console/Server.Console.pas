unit Server.Console;

{ The console of a server: pages at an address only this machine reaches. That is everybody who is signed in on it, so
  the pages by themselves show nothing. The administrator has lumiserverctl console ask the supervisor for an address
  with a key in it, good once and for a minute; the page changes the key for a token it sends along with every request.
  The token is the tab's alone. A cookie would go to every port of the machine, to the services' own as well. }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.IOUtils,
  System.Json,
  System.Crypt,
  System.Log,
  System.Types,
  Server.Config,
  Server.Contract,
  Server.Http,
  Server.Pipeline,
  Server.Supervisor,
  Server.Console.Api,
  Winapi.Windows;
{$ENDREGION}

const
  LogTag = 'console';
  DefaultPort = 8090;
  Address = '127.0.0.1';
  KeySeconds = 60;
  { without a request a person made; the page's own asking for the state does not count }
  IdleSeconds = 30 * 60;
  StatePath = '/api/state';
  PagePolicy = 'default-src ''none''; script-src ''self''; style-src ''self''; img-src data:; connect-src ''self''; ' +
    'base-uri ''none''; form-action ''none''; frame-ancestors ''none''';

type
  TPageFile = record
    Path, Resource, ContentType: string;
  end;

const
  PageFiles: array[0..3] of TPageFile = (
    (Path: '/'; Resource: 'CONSOLE_PAGE'; ContentType: 'text/html; charset=utf-8'),
    (Path: '/console.css'; Resource: 'CONSOLE_STYLE'; ContentType: 'text/css; charset=utf-8'),
    (Path: '/console.js'; Resource: 'CONSOLE_SCRIPT'; ContentType: 'text/javascript; charset=utf-8'),
    (Path: '/texts.js'; Resource: 'CONSOLE_TEXTS'; ContentType: 'text/javascript; charset=utf-8'));

type
  { the keys and the tokens that let somebody in, each with whose it is and until when }
  TDoor = class
  strict private type
    TPass = record
      UserName: string;
      EndsAt: UInt64;
    end;
  strict private
    FGuard: TCriticalSection;
    FKeys, FTokens: TDictionary<string, TPass>;
    function AddPass(APasses: TDictionary<string, TPass>; const AUser: string; ASeconds: Integer): string;
  public
    constructor Create;
    destructor Destroy; override;
    function NewKey(const AUser: string): string;
    { the token for a key, which is used up; '' for one that is none }
    function Enter(const AKey: string): string;
    { whose token it is; '' for one that is none. AIsPerson: begins its time again }
    function UserOf(const AToken: string; AIsPerson: Boolean): string;
    procedure Leave(const AToken: string);
  end;

  TConsolePipeline = class(TServicePipeline)
  strict private
    FApi: TConsoleApi;
    { the requests under way }
    FBusy: Integer;
    FDoor: TDoor;
    FFiles: TDictionary<string, string>;
    FHostName: string;
    procedure CheckOrigin(ARequest: TServerRequest);
    { True: APath is a file of the pages }
    function SendFile(ARequest: TServerRequest; AAnswer: TServerAnswer): Boolean;
    function ReadInput(ARequest: TServerRequest): TJsonObject;
    procedure AnswerPage(ARequest: TServerRequest; AAnswer: TServerAnswer);
  protected
    function AnswerFirst(ARequest: TServerRequest; AAnswer: TServerAnswer; const ARequestId: string): Boolean; override;
    procedure WriteAccess(ARequest: TServerRequest; AAnswer: TServerAnswer; const ALine: string;
      AElapsedMs: Int64); override;
  public
    { both stay the caller's }
    constructor CreateConsole(AConfig: TServerConfig; AApi: TConsoleApi; ADoor: TDoor);
    destructor Destroy; override;
    { takes no more requests and waits for those under way }
    procedure Close;
    { 127.0.0.1:8090, once it is known }
    property HostName: string read FHostName write FHostName;
  end;

  TConsole = class(TSupervisorConsole)
  strict private
    FApi: TConsoleApi;
    FConfig: TServerConfig;
    FDoor: TDoor;
    FListener: THttpListener;
    FPipeline: TConsolePipeline;
  public
    constructor Create(const AConfigFile, AServicesFolder: string); override;
    destructor Destroy; override;
    function NewAddress(const AUser: string): string; override;
  end;

{ TDoor }

constructor TDoor.Create;
begin
  inherited Create;
  FGuard := TCriticalSection.Create;
  FKeys := TDictionary<string, TPass>.Create;
  FTokens := TDictionary<string, TPass>.Create;
end;

destructor TDoor.Destroy;
begin
  FKeys.Free;
  FTokens.Free;
  FGuard.Free;
  inherited Destroy;
end;

function TDoor.AddPass(APasses: TDictionary<string, TPass>; const AUser: string; ASeconds: Integer): string;
begin
  { those that are over }
  for var Old in APasses.Keys.ToArray do
    if APasses[Old].EndsAt < GetTickCount64 then
      APasses.Remove(Old);

  Result := '';
  for var Part in TCrypt.RandomBytes(32) do
    Result := Result + IntToHex(Part, 2).ToLower;
  var Pass: TPass;
  Pass.UserName := AUser;
  Pass.EndsAt := GetTickCount64 + UInt64(ASeconds) * 1000;
  APasses.Add(Result, Pass);
end;

function TDoor.NewKey(const AUser: string): string;
begin
  FGuard.Enter;
  try
    Result := AddPass(FKeys, AUser, KeySeconds);
  finally
    FGuard.Leave;
  end;
end;

function TDoor.Enter(const AKey: string): string;
begin
  Result := '';
  FGuard.Enter;
  try
    var Pass: TPass;
    if not FKeys.TryGetValue(AKey, Pass) then
      Exit;
    FKeys.Remove(AKey);
    if Pass.EndsAt >= GetTickCount64 then
      Result := AddPass(FTokens, Pass.UserName, IdleSeconds);
  finally
    FGuard.Leave;
  end;
end;

function TDoor.UserOf(const AToken: string; AIsPerson: Boolean): string;
begin
  Result := '';
  FGuard.Enter;
  try
    var Pass: TPass;
    if not FTokens.TryGetValue(AToken, Pass) or (Pass.EndsAt < GetTickCount64) then
      Exit;
    Result := Pass.UserName;
    if AIsPerson then
    begin
      Pass.EndsAt := GetTickCount64 + IdleSeconds * 1000;
      FTokens[AToken] := Pass;
    end;
  finally
    FGuard.Leave;
  end;
end;

procedure TDoor.Leave(const AToken: string);
begin
  FGuard.Enter;
  try
    FTokens.Remove(AToken);
  finally
    FGuard.Leave;
  end;
end;

{ TConsolePipeline }

function ReadPage(const AResource: string): string;
begin
  { in a package HInstance is the program's }
  var Source := autofree TResourceStream.Create(FindClassHInstance(TConsole), AResource, RT_RCDATA);
  var Data: TBytes := nil;
  SetLength(Data, Source.Size);
  Source.ReadBuffer(Data[0], Length(Data));
  Result := TEncoding.UTF8.GetString(Data);
end;

constructor TConsolePipeline.CreateConsole(AConfig: TServerConfig; AApi: TConsoleApi; ADoor: TDoor);
begin
  inherited Create(AConfig, nil, nil);
  FApi := AApi;
  FDoor := ADoor;
  FFiles := TDictionary<string, string>.Create;
  for var Page in PageFiles do
    FFiles.Add(Page.Path, ReadPage(Page.Resource));
end;

destructor TConsolePipeline.Destroy;
begin
  FFiles.Free;
  inherited Destroy;
end;

{ a page of another site must not get here: neither under a name of its own that leads to this machine, nor by asking
  from there }
procedure TConsolePipeline.CheckOrigin(ARequest: TServerRequest);
begin
  if not SameText(ARequest.Header('Host'), FHostName) then
    raise EServiceError.Create(403, 'this is not the address of the console');
  var Origin := ARequest.Header('Origin');
  if (Origin <> '') and not SameText(Origin, 'http://' + FHostName) then
    raise EServiceError.Create(403, 'not from another site');
end;

function TConsolePipeline.SendFile(ARequest: TServerRequest; AAnswer: TServerAnswer): Boolean;
begin
  Result := False;
  for var Page in PageFiles do
    if (Page.Path = ARequest.Path) and ((ARequest.Method = 'GET') or (ARequest.Method = 'HEAD')) then
    begin
      AAnswer.Status := 200;
      AAnswer.ContentType := Page.ContentType;
      AAnswer.Body := FFiles[Page.Path];
      Exit(True);
    end;
end;

function TConsolePipeline.ReadInput(ARequest: TServerRequest): TJsonObject;
begin
  if ARequest.Method <> 'POST' then
  begin
    Result := TJsonObject.Create;
    var Values := autofree QueryValues(ARequest.Query);
    for var I := 0 to Values.Count - 1 do
      Result.S[Values.Names[I]] := Values.ValueFromIndex[I];
    Exit;
  end;

  if not ARequest.Header('Content-Type').ToLower.StartsWith('application/json') then
    raise EServiceError.Create(415, 'the body must be application/json');
  var Parsed: TJsonBaseObject := nil;
  try
    Parsed := TJsonBaseObject.Parse(TEncoding.UTF8.GetString(ARequest.Body));
  except
    { not its words: they may quote a secret }
    on Exception do
      raise EServiceError.Create(400, 'the body is not JSON');
  end;
  if not (Parsed is TJsonObject) then
  begin
    Parsed.Free;
    raise EServiceError.Create(400, 'the body must be a JSON object');
  end;
  Result := TJsonObject(Parsed);
end;

function TConsolePipeline.AnswerFirst(ARequest: TServerRequest; AAnswer: TServerAnswer;
  const ARequestId: string): Boolean;
begin
  Result := True;
  AtomicIncrement(FBusy);
  try
    if Draining then
      raise EServiceError.Create(503, 'the supervisor is ending');
    AnswerPage(ARequest, AAnswer);
  finally
    AtomicDecrement(FBusy);
  end;
end;

procedure TConsolePipeline.Close;
begin
  BeginDrain;
  while FBusy > 0 do
    Sleep(20);
end;

procedure TConsolePipeline.AnswerPage(ARequest: TServerRequest; AAnswer: TServerAnswer);
begin
  AAnswer.SetHeader('Cache-Control', 'no-store');
  AAnswer.SetHeader('Content-Security-Policy', PagePolicy);
  AAnswer.SetHeader('Referrer-Policy', 'no-referrer');
  AAnswer.SetHeader('Cross-Origin-Resource-Policy', 'same-origin');
  CheckOrigin(ARequest);
  if SendFile(ARequest, AAnswer) then
    Exit;

  var Answer := autofree TJsonObject.Create;
  if (ARequest.Method = 'POST') and (ARequest.Path = '/api/enter') then
  begin
    var Given := autofree ReadInput(ARequest);
    var Token := FDoor.Enter(Given.S['key']);
    if Token = '' then
      raise EServiceError.Create(401, 'the address was used already or is too old');
    Answer.S['token'] := Token;
    AAnswer.SetJson(200, Answer.ToJSON);
    Exit;
  end;

  { before anything else is told: whether there is something at an address as well }
  var Authorization := ARequest.Header('Authorization');
  var Token := if Authorization.StartsWith('Bearer ') then Authorization.Substring(7) else '';
  var UserName := FDoor.UserOf(Token, ARequest.Path <> StatePath);
  if UserName = '' then
    raise EServiceError.Create(401, 'open the console with lumiserverctl console');
  if (ARequest.Method = 'POST') and (ARequest.Path = '/api/leave') then
  begin
    FDoor.Leave(Token);
    AAnswer.SetJson(204, '');
    Exit;
  end;

  var Input := autofree ReadInput(ARequest);
  try
    FApi.Handle(ARequest.Method, ARequest.Path, UserName, Input, Answer);
  except
    on E: EApiError do
      raise EServiceError.Create(E.Status, E.Message);
  end;
  AAnswer.SetJson(200, Answer.ToJSON);
end;

{ the pages ask every other second: what is told is what was changed or refused }
procedure TConsolePipeline.WriteAccess(ARequest: TServerRequest; AAnswer: TServerAnswer; const ALine: string;
  AElapsedMs: Int64);
begin
  if (ARequest.Method = 'POST') or (AAnswer.Status >= 400) then
    TLog.Instance.Info(ALine, LogTag);
end;

{ TConsole }

{ console.json: "port", "title" }
procedure ReadSettings(const AFolder: string; out APort: Integer; out ATitle: string);
begin
  APort := DefaultPort;
  ATitle := '';
  var FileName := AFolder + ConsoleSettingsFile;
  if not FileExists(FileName) then
    Exit;
  var Root := autofree TJsonBaseObject.Parse(TFile.ReadAllText(FileName, TEncoding.UTF8));
  if not (Root is TJsonObject) then
    raise Exception.Create(ConsoleSettingsFile + ' must be a JSON object');
  var Json := TJsonObject(Root);
  for var I := 0 to Json.Count - 1 do
    if (Json.Names[I] <> 'enabled') and (Json.Names[I] <> 'port') and (Json.Names[I] <> 'title') then
      raise Exception.CreateFmt('%s: "%s" is no key of it', [ConsoleSettingsFile, Json.Names[I]]);
  if Json.Contains('port') then
    APort := Json.I['port'];
  ATitle := Json.S['title'];
end;

constructor TConsole.Create(const AConfigFile, AServicesFolder: string);
begin
  inherited Create(AConfigFile, AServicesFolder);
  var Folder := ExtractFilePath(AConfigFile);
  var Port: Integer;
  var Title: string;
  ReadSettings(Folder, Port, Title);

  FConfig := TServerConfig.Create(Format(
    '{"listen":{"address":"%s","port":%d},"limits":{"concurrentRequests":16,"bodyBytes":1048576}}', [Address, Port]),
    Folder);
  FDoor := TDoor.Create;
  FApi := TConsoleApi.Create(AConfigFile, AServicesFolder, if Title = '' then AConfigFile else Title);
  FPipeline := TConsolePipeline.CreateConsole(FConfig, FApi, FDoor);
  FListener := THttpListener.Create(FConfig, FPipeline);
  FListener.Open;
  FPipeline.HostName := Format('%s:%d', [Address, FListener.Port]);
  FPipeline.SetReady;
  TLog.Instance.Info('at http://' + FPipeline.HostName + '/, to be opened with lumiserverctl console', LogTag);
end;

destructor TConsole.Destroy;
begin
  if FListener <> nil then
    FListener.StopListening;
  { the requests under way use the rest }
  if FPipeline <> nil then
    FPipeline.Close;
  FListener.Free;
  FApi.Free;
  FPipeline.Free;
  FDoor.Free;
  FConfig.Free;
  inherited Destroy;
end;

function TConsole.NewAddress(const AUser: string): string;
begin
  { after the # a browser keeps it to itself: it is in no request and no log }
  Result := Format('http://%s/#%s', [FPipeline.HostName, FDoor.NewKey(if AUser = '' then '?' else AUser)]);
end;

initialization
  RegisterConsole(TConsole);

end.
