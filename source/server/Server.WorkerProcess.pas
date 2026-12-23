unit Server.WorkerProcess;

{ The process the supervisor runs the services in. It has the supervisor's account and less of its rights: no
  privilege, no part in the administrators, and the integrity level of a program anybody starts. What carries a
  higher label - the supervisor itself, its pipe, the folders of the services and the configuration as the
  installation labels them - a fault in a service cannot write to. It ends with the supervisor, whatever ends that. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows;
{$ENDREGION}

const
  { the levels of Windows; each may write to its own and below }
  LowLevel = $1000;
  MediumLevel = $2000;
  HighLevel = $3000;

type
  TWorkerProcess = class
  strict private
    FJob, FProcess: THandle;
    FProcessId: Cardinal;
    FStarted: UInt64;
    function GetExitCode: Integer;
  public
    { ALevel: the level it gets, no higher than this process's own. AOutput: where it writes to, one it may inherit; 0:
      where this program does }
    constructor Create(const ACommandLine, AFolder: string; ALevel: Cardinal = MediumLevel; AOutput: THandle = 0);
    { ends the process }
    destructor Destroy; override;
    procedure Kill;
    function HasEnded: Boolean;
    function RunningSeconds: Integer;
    property ExitCode: Integer read GetExitCode;
    property Handle: THandle read FProcess;
    property ProcessId: Cardinal read FProcessId;
  end;

{ runs a program to its end the same way; its exit code, and what it wrote (UTF-8). Raises when it takes longer }
function RunLowered(const ACommandLine, AFolder: string; ATimeoutMs: Cardinal; out AOutput: string): Integer;

{ the level this process runs at }
function OwnLevel: Cardinal;

{ this process could put a file into AFolder; tried without leaving one }
function CanWriteTo(const AFolder: string): Boolean;

implementation

const
  KilledExitCode = 1;
  AdministratorsSid = 'S-1-5-32-544';

function OwnLevel: Cardinal;
begin
  var Token: THandle;
  Win32Check(OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, Token));
  try
    var Buffer: array[0..255] of Byte;
    var Size: Cardinal := 0;
    Win32Check(GetTokenInformation(Token, TokenIntegrityLevel, @Buffer, SizeOf(Buffer), Size));
    var LevelSid := PTokenMandatoryLabel(@Buffer)^.&Label.Sid;
    { the last part of S-1-16-8192 }
    Result := GetSidSubAuthority(LevelSid, GetSidSubAuthorityCount(LevelSid)^ - 1)^;
  finally
    CloseHandle(Token);
  end;
end;

function CanWriteTo(const AFolder: string): Boolean;
begin
  var Folder := CreateFile(PChar(AFolder), FILE_ADD_FILE, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, 0);
  Result := Folder <> INVALID_HANDLE_VALUE;
  if Result then
    CloseHandle(Folder);
end;

procedure SetLevel(AToken: THandle; ALevel: Cardinal);
begin
  var LevelSid: PSID;
  Win32Check(ConvertStringSidToSid(PChar(Format('S-1-16-%d', [ALevel])), LevelSid));
  try
    var Mandatory: TTokenMandatoryLabel;
    Mandatory.&Label.Sid := LevelSid;
    Mandatory.&Label.Attributes := SE_GROUP_INTEGRITY;
    Win32Check(SetTokenInformation(AToken, TokenIntegrityLevel, @Mandatory, SizeOf(Mandatory)));
  finally
    LocalFree(HLOCAL(LevelSid));
  end;
end;

function LowerToken(ALevel: Cardinal): THandle;
begin
  var Token: THandle;
  Win32Check(OpenProcessToken(GetCurrentProcess, TOKEN_ALL_ACCESS, Token));
  try
    var Administrators: SID_AND_ATTRIBUTES;
    Administrators.Attributes := 0;
    Win32Check(ConvertStringSidToSid(PChar(AdministratorsSid), Administrators.Sid));
    try
      Win32Check(CreateRestrictedToken(Token, DISABLE_MAX_PRIVILEGE, 1, @Administrators, 0, nil, 0, nil, Result));
    finally
      LocalFree(HLOCAL(Administrators.Sid));
    end;
  finally
    CloseHandle(Token);
  end;

  try
    if ALevel < OwnLevel then
      SetLevel(Result, ALevel);
  except
    CloseHandle(Result);
    raise;
  end;
end;

{ whatever ends the supervisor closes the job's only handle, and that ends the worker }
function CreateWorkerJob: THandle;
begin
  Result := CreateJobObject(nil, nil);
  Win32Check(Result <> 0);
  var Limits := Default(JOBOBJECT_EXTENDED_LIMIT_INFORMATION);
  Limits.BasicLimitInformation.LimitFlags := JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
  Win32Check(SetInformationJobObject(Result, JobObjectExtendedLimitInformation, @Limits, SizeOf(Limits)));
end;

constructor TWorkerProcess.Create(const ACommandLine, AFolder: string; ALevel: Cardinal; AOutput: THandle);
begin
  inherited Create;
  FJob := CreateWorkerJob;

  var Startup := Default(TStartupInfo);
  Startup.cb := SizeOf(Startup);
  { its output is this program's; a service has none }
  Startup.dwFlags := STARTF_USESTDHANDLES;
  Startup.hStdInput := 0;
  Startup.hStdOutput := if AOutput = 0 then GetStdHandle(STD_OUTPUT_HANDLE) else AOutput;
  Startup.hStdError := if AOutput = 0 then GetStdHandle(STD_ERROR_HANDLE) else AOutput;
  if Startup.hStdOutput <> 0 then
    SetHandleInformation(Startup.hStdOutput, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT);
  if Startup.hStdError <> 0 then
    SetHandleInformation(Startup.hStdError, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT);

  var Token := LowerToken(ALevel);
  try
    { CreateProcess writes into the text }
    var CommandLine := ACommandLine;
    UniqueString(CommandLine);
    { a console of this program's is the worker's too; without one Windows would open a window }
    var Flags: Cardinal := CREATE_SUSPENDED;
    if GetConsoleCP = 0 then
      Flags := Flags or CREATE_NO_WINDOW;
    var Information: TProcessInformation;
    Win32Check(CreateProcessAsUser(Token, nil, PChar(CommandLine), nil, nil, True, Flags, nil, PChar(AFolder),
      Startup, Information));
    FProcess := Information.hProcess;
    FProcessId := Information.dwProcessId;
    try
      { before its first instruction: nothing of it runs outside the job }
      Win32Check(AssignProcessToJobObject(FJob, FProcess));
      ResumeThread(Information.hThread);
    finally
      CloseHandle(Information.hThread);
    end;
  finally
    CloseHandle(Token);
  end;
  FStarted := GetTickCount64;
end;

destructor TWorkerProcess.Destroy;
begin
  Kill;
  if FProcess <> 0 then
    CloseHandle(FProcess);
  if FJob <> 0 then
    CloseHandle(FJob);
  inherited Destroy;
end;

procedure TWorkerProcess.Kill;
begin
  if (FProcess = 0) or HasEnded then
    Exit;
  { by itself as well: one that never came into the job }
  TerminateJobObject(FJob, KilledExitCode);
  TerminateProcess(FProcess, KilledExitCode);
  WaitForSingleObject(FProcess, 5000);
end;

function TWorkerProcess.HasEnded: Boolean;
begin
  Result := WaitForSingleObject(FProcess, 0) = WAIT_OBJECT_0;
end;

function TWorkerProcess.RunningSeconds: Integer;
begin
  Result := (GetTickCount64 - FStarted) div 1000;
end;

function TWorkerProcess.GetExitCode: Integer;
begin
  var Code: Cardinal := 0;
  GetExitCodeProcess(FProcess, Code);
  Result := Integer(Code);
end;

{ what is in the pipe now; False: nothing }
function ReadAvailable(APipe: THandle; var AData: TBytes): Boolean;
begin
  var Available: Cardinal := 0;
  Result := PeekNamedPipe(APipe, nil, 0, nil, @Available, nil) and (Available > 0);
  if not Result then
    Exit;
  var Count := Length(AData);
  SetLength(AData, Count + Integer(Available));
  var Given: Cardinal := 0;
  Win32Check(ReadFile(APipe, AData[Count], Available, Given, nil));
  SetLength(AData, Count + Integer(Given));
end;

function RunLowered(const ACommandLine, AFolder: string; ATimeoutMs: Cardinal; out AOutput: string): Integer;
begin
  var Reading, Writing: THandle;
  Win32Check(CreatePipe(Reading, Writing, nil, 0));
  try
    var Data: TBytes := nil;
    var Running := autofree TWorkerProcess.Create(ACommandLine, AFolder, MediumLevel, Writing);
    var Deadline := GetTickCount64 + ATimeoutMs;
    repeat
      { looked at first: what it wrote last is read after its end }
      var HasEnded := Running.HasEnded;
      while ReadAvailable(Reading, Data) do;
      if HasEnded then
        Break;
      if GetTickCount64 > Deadline then
        raise Exception.CreateFmt('it did not end within %d seconds', [ATimeoutMs div 1000]);
      WaitForSingleObject(Running.Handle, 20);
    until False;
    AOutput := TEncoding.UTF8.GetString(Data);
    Result := Running.ExitCode;
  finally
    CloseHandle(Reading);
    CloseHandle(Writing);
  end;
end;

end.
