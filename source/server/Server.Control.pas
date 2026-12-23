unit Server.Control;

{ The pipe a running server is asked over: the supervisor asks its worker, the command line asks the supervisor. One
  JSON object goes in ("command" says what is wanted), one comes back ("ok", and "error" when it is false).

  Only the system, the administrators and the account the server runs as may open it, and only from a program of the
  server's own integrity level: the services, in a worker of a lower one, cannot command the supervisor. No command
  gives a secret back and none takes a package. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Json,
  System.Ipc.Pipe;
{$ENDREGION}

type
  { fills AAnswer in; an exception is the answer's "error". Called on the pipe's threads }
  TControlHandler = reference to procedure(const ACommand: string; AQuestion, AAnswer: TJsonObject);

  TControlServer = class
  strict private
    FHandler: TControlHandler;
    FPipe: TIpcPipeServer;
    function AnswerTo(const AText: string): string;
  public
    { raises EIpcPipe when another process has the pipe }
    constructor Create(const APipeName: string; const AHandler: TControlHandler);
    destructor Destroy; override;
  end;

{ one supervisor to a configuration file; every worker has its own }
function SupervisorPipe(const AConfigFile: string): string;
function WorkerPipe(const AConfigFile: string; AProcessId: Cardinal): string;

{ the answer, the caller's to free; nil when none came in time }
function AskControl(const APipeName, ACommand: string; ATimeoutMs: Cardinal = 5000): TJsonObject; overload;
{ with more than the command in the question, which stays the caller's }
function AskControl(const APipeName: string; AQuestion: TJsonObject; ATimeoutMs: Cardinal): TJsonObject; overload;

type
  { csStranger: who has the pipe has fewer rights than this program. Any program may take a name nobody has; an
    administrator's program must not do as it says }
  TControlState = (csNone, csThere, csForbidden, csStranger);
{ who answers for the server of a configuration }
function FindSupervisor(const AConfigFile: string): TControlState;
{ the answer, the caller's to free; nil when none came in time, or from no supervisor to be trusted }
function AskSupervisor(const AConfigFile: string; AQuestion: TJsonObject; ATimeoutMs: Cardinal): TJsonObject;

implementation

{$REGION 'uses'}
uses
  System.SyncObjs,
  System.Hash,
  Winapi.Windows,
  Winapi.AclAPI,
  Server.Secrets,
  Server.WorkerProcess;
{$ENDREGION}

const
  LongestQuestion = 1024 * 1024;

function SupervisorPipe(const AConfigFile: string): string;
begin
  { upper case: one file, however it was typed }
  Result := 'lumiserver-' + THashSHA2.GetHashString(ExpandFileName(AConfigFile).ToUpper).Substring(0, 24).ToLower;
end;

function WorkerPipe(const AConfigFile: string; AProcessId: Cardinal): string;
begin
  Result := SupervisorPipe(AConfigFile) + '-' + AProcessId.ToString;
end;

{ the system, the administrators, the owner; no reading and no writing from a lower level. No higher than an
  administrator's programs have it, who are to come in }
function PipeAccess: string;
begin
  var Level := OwnLevel;
  var LevelName := if Level >= HighLevel then 'HI' else if Level >= MediumLevel then 'ME' else 'LW';
  Result := 'D:(A;;GA;;;SY)(A;;GA;;;BA)(A;;GA;;;OW)S:(ML;;NWNR;;;' + LevelName + ')';
end;

constructor TControlServer.Create(const APipeName: string; const AHandler: TControlHandler);
begin
  inherited Create;
  FHandler := AHandler;
  FPipe := TIpcPipeServer.Create(APipeName);
  FPipe.SecuritySddl := PipeAccess;
  FPipe.MaxMessageSize := LongestQuestion;
  FPipe.OnMessage :=
    procedure(const AConnection: UInt64; const AData: TBytes)
    begin
      FPipe.Send(AConnection, AnswerTo(SCIpcBytesToText(AData)));
    end;
  FPipe.Start;
end;

destructor TControlServer.Destroy;
begin
  FPipe.Free;
  inherited Destroy;
end;

function TControlServer.AnswerTo(const AText: string): string;
begin
  var Answer := autofree TJsonObject.Create;
  Answer.B['ok'] := True;
  try
    var Question := autofree TJsonBaseObject.Parse(AText);
    if not (Question is TJsonObject) then
      raise EArgumentException.Create('the question must be a JSON object');
    FHandler(TJsonObject(Question).S['command'], TJsonObject(Question), Answer);
  except
    on E: Exception do
    begin
      Answer.Clear;
      Answer.B['ok'] := False;
      Answer.S['error'] := HideSecrets(E.Message);
    end;
  end;
  Result := Answer.ToJSON;
end;

{ the level in the pipe's label: nobody can give one higher than his own }
function LevelOf(ALabels: PACL): Cardinal;
begin
  Result := MediumLevel;
  if (ALabels = nil) or (ALabels^.AceCount = 0) then
    Exit;
  var Entry: PSYSTEM_MANDATORY_LABEL_ACE := nil;
  Win32Check(GetAce(ALabels, 0, Entry));
  var LevelSid := PSID(@Entry^.SidStart);
  Result := GetSidSubAuthority(LevelSid, GetSidSubAuthorityCount(LevelSid)^ - 1)^;
end;

function IsOwnUser(ASid: PSID): Boolean;
begin
  var Token: THandle;
  Win32Check(OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, Token));
  try
    var Buffer: array[0..255] of Byte;
    var Size: Cardinal := 0;
    Win32Check(GetTokenInformation(Token, TokenUser, @Buffer, SizeOf(Buffer), Size));
    Result := EqualSid(ASid, PTokenUser(@Buffer)^.User.Sid);
  finally
    CloseHandle(Token);
  end;
end;

function IsTrusted(APipe: THandle): Boolean;
begin
  var Owner, Group: PSID;
  var Labels: PACL := nil;
  var Descriptor: PSECURITY_DESCRIPTOR := nil;
  if GetSecurityInfo(APipe, SE_KERNEL_OBJECT, OWNER_SECURITY_INFORMATION or LABEL_SECURITY_INFORMATION, Owner, Group,
    nil, @Labels, Descriptor) <> ERROR_SUCCESS then
    Exit(False);
  try
    var Level := LevelOf(Labels);
    { an administrator's program made one that has an administrator's level; below it, it must be this very user's }
    Result := (Level >= HighLevel) or ((Level >= OwnLevel) and IsOwnUser(Owner));
  finally
    LocalFree(HLOCAL(Descriptor));
  end;
end;

{ APipe: open while the state is csThere. As long as it is, nobody else can take the name }
function OpenSupervisor(const AConfigFile: string; out APipe: THandle): TControlState;
begin
  var PipeName := SC_IPC_PIPE_PREFIX + SupervisorPipe(AConfigFile);
  var Deadline := GetTickCount64 + 5000;
  repeat
    APipe := CreateFile(PChar(PipeName), GENERIC_READ or GENERIC_WRITE, 0, nil, OPEN_EXISTING, 0, 0);
    if APipe <> INVALID_HANDLE_VALUE then
      Break;
    var Code := GetLastError;
    if Code = ERROR_FILE_NOT_FOUND then
      Exit(csNone);
    if Code = ERROR_ACCESS_DENIED then
      Exit(csForbidden);
    { busy with another who asks }
    if (Code <> ERROR_PIPE_BUSY) or (GetTickCount64 > Deadline) then
      RaiseLastOSError(Code);
    Sleep(20);
  until False;
  if IsTrusted(APipe) then
    Exit(csThere);
  CloseHandle(APipe);
  Result := csStranger;
end;

function FindSupervisor(const AConfigFile: string): TControlState;
begin
  var Pipe: THandle;
  Result := OpenSupervisor(AConfigFile, Pipe);
  if Result = csThere then
    CloseHandle(Pipe);
end;

function AskSupervisor(const AConfigFile: string; AQuestion: TJsonObject; ATimeoutMs: Cardinal): TJsonObject;
begin
  var Pipe: THandle;
  if OpenSupervisor(AConfigFile, Pipe) <> csThere then
    Exit(nil);
  try
    Result := AskControl(SupervisorPipe(AConfigFile), AQuestion, ATimeoutMs);
  finally
    CloseHandle(Pipe);
  end;
end;

function AskControl(const APipeName, ACommand: string; ATimeoutMs: Cardinal): TJsonObject;
begin
  var Question := autofree TJsonObject.Create;
  Question.S['command'] := ACommand;
  Result := AskControl(APipeName, Question, ATimeoutMs);
end;

function AskControl(const APipeName: string; AQuestion: TJsonObject; ATimeoutMs: Cardinal): TJsonObject;
begin
  Result := nil;
  var Text := '';
  var Answered := autofree TEvent.Create(nil, True, False, '');
  var Pipe := autofree TIpcPipeClient.Create(APipeName);
  Pipe.OnMessage :=
    procedure(const AData: TBytes)
    begin
      Text := SCIpcBytesToText(AData);
      Answered.SetEvent;
    end;
  { it ended instead of answering }
  Pipe.OnDisconnect :=
    procedure
    begin
      Answered.SetEvent;
    end;
  if not Pipe.Connect(ATimeoutMs) then
    Exit;

  if Pipe.Send(AQuestion.ToJSON) then
    Answered.WaitFor(ATimeoutMs);
  { its reading thread is gone after this: Text is no longer written }
  Pipe.Disconnect;
  if Text = '' then
    Exit;

  var Parsed := TJsonBaseObject.Parse(Text);
  if Parsed is TJsonObject then
    Result := TJsonObject(Parsed)
  else
    Parsed.Free;
end;

end.
