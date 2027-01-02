unit IdeElevation;

{ Work that needs administrator rights, with the user's consent: the IDE says what it is about to do with them,
  then Windows asks (UAC). A running process cannot be elevated, so an elevated process does the work - the IDE
  itself stays as it is (an elevated IDE could not take files dropped from Explorer, nor see mapped drives):

    - the debugger (lumidbg) for a program that requires administrator (requireAdministrator, highestAvailable)
      or a program running elevated (Attach to Process): started elevated, on named pipes (TElevatedLink)
    - Run Without Debugging of such a program: ShellExecuteEx "runas" (its output and log are not the IDE's)
    - saving a file where the user may not write (Program Files): an elevated copy of lumiStudio writes it
      (the task ide.writeFile, Application.RegisterElevatedTask)

  LUMI_ELEVATE_VERB=open (the self-test's): the same paths without UAC, not elevated. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Windows, System.Process;
{$ENDREGION}

type
  { the IDE's side of the debugger: its commands written, its events read line by line }
  TDebuggerLink = class
  public
    procedure Start; virtual; abstract;
    function Running: Boolean; virtual; abstract;
    procedure Write(const AText: string); virtual; abstract;
    { the next event; False when the debugger is gone }
    function ReadLine(out ALine: string; ATimeoutMs: Cardinal = 0): Boolean; virtual; abstract;
    { the debugger ended (a program it still debugs with it): ReadLine comes to its end, so whoever reads can be waited
      for before the link is freed }
    procedure Stop; virtual; abstract;
    { the program was let go (Detach): it is not ended with the debugger or the IDE }
    procedure LeaveProgram; virtual;
  end;

  { lumidbg as a child of the IDE: its standard input and output }
  TProcessLink = class(TDebuggerLink)
  private
    FProcess: TProcess;
  public
    constructor Create(const AExe: string; const AArguments: TArray<string>; AOptions: TProcOptions);
    destructor Destroy; override;
    procedure Start; override;
    function Running: Boolean; override;
    procedure Write(const AText: string); override;
    function ReadLine(out ALine: string; ATimeoutMs: Cardinal = 0): Boolean; override;
    procedure Stop; override;
    procedure LeaveProgram; override;
  end;

  { lumidbg started elevated (lumidbg --elevated <file> ...): UAC's start has no pipes and not the IDE's
    environment, so the file names two pipes the IDE made (its commands, its events), the folder and the
    environment. EElevationCancelled (Vcl.Base.Forms) when the user says no }
  TElevatedLink = class(TDebuggerLink)
  private
    FExe: string;
    FArguments: TArray<string>;
    FEnvironment: TArray<string>;
    FFolder: string;
    FProcess: THandle;
    FCommands, FEvents: THandle;
    FPending: RawByteString;
    FReading: Boolean;
  protected
    { the debugger's process, started with the file that names the pipes }
    function StartTool(const ASettingsFile: string): THandle; virtual;
  public
    { AEnvironment: NAME=VALUE over the IDE's own variables }
    constructor Create(const AExe: string; const AArguments, AEnvironment: TArray<string>; const AFolder: string);
    destructor Destroy; override;
    procedure Start; override;
    function Running: Boolean; override;
    procedure Write(const AText: string); override;
    function ReadLine(out ALine: string; ATimeoutMs: Cardinal = 0): Boolean; override;
    procedure Stop; override;
  end;

  { starts AExe in a terminal; its process (the link's to close) }
  TTerminalStart = reference to function(const AExe: string; const AArguments: TArray<string>): THandle;

  { lumidbg in a terminal of the IDE, which the program it debugs has too: the same pipes as the elevated one's }
  TTerminalLink = class(TElevatedLink)
  private
    FStart: TTerminalStart;
  protected
    function StartTool(const ASettingsFile: string): THandle; override;
  public
    constructor Create(const AExe: string; const AArguments, AEnvironment: TArray<string>; const AFolder: string;
      const AStart: TTerminalStart);
    { lumidbg stays until the program ends: the terminal goes with it }
    procedure LeaveProgram; override;
  end;

  { Windows' answer for a program that needs elevation (ERROR_ELEVATION_REQUIRED) }
  EElevationRequired = class(Exception);

{ the IDE runs with administrator rights }
function IdeIsElevated: Boolean;
{ this process runs elevated (its token cannot be read from here: it is) }
function ProcessIsElevated(AProcessId: Cardinal): Boolean;
{ the user's consent to do AWhat with administrator rights (Windows asks again: UAC); the self-test answers
  through ElevationAnswer }
function ConfirmElevation(const AWhat: string): Boolean;
{ the folder or the file cannot be written by this user, and administrator rights would: not elevated, access
  denied (a read-only file is not that) }
function NeedsElevationToWrite(const APath: string): Boolean;
{ ABytes written to APath by an elevated copy of the IDE (UAC); EElevationCancelled when the user says no }
procedure WriteFileElevated(const APath: string; const ABytes: TBytes);
{ the elevated copy's work: ASource's bytes to ATarget (temporary file beside it, then moved over it) }
function WriteFileTask(const ASource, ATarget: string): Integer;
{ a program started with administrator rights (runas): its process; EElevationCancelled when the user says no }
function StartElevated(const AProgram: string; const AArguments: TArray<string>; const AFolder: string;
  out AProcessId: Cardinal; AHidden: Boolean = False): THandle;
{ the verb of the elevated starts: runas, or LUMI_ELEVATE_VERB }
function ElevateVerb: string;

var
  { the self-test's answer to ConfirmElevation: 0 ask, 1 yes, 2 no }
  ElevationAnswer: Integer;
  { what ConfirmElevation was last asked (the self-test's) }
  ElevationAsked: string;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, Winapi.ShellAPI, Vcl.Base.Forms, Vcl.Base.Dialogs, System.Lang, IdeStrings;
{$ENDREGION}

function QuoteArgument(const AText: string): string;
begin
  if (AText <> '') and (AText.IndexOfAny([' ', #9, '"']) < 0) then
    Exit(AText);
  Result := '"' + StringReplace(AText, '"', '\"', [rfReplaceAll]) + '"';
end;

function JoinArguments(const AArguments: TArray<string>): string;
begin
  Result := '';
  for var Argument in AArguments do
    Result := Result + (if Result = '' then '' else ' ') + QuoteArgument(Argument);
end;

function ElevateVerb: string;
begin
  Result := GetEnvironmentVariable('LUMI_ELEVATE_VERB');
  if Result = '' then
    Result := 'runas';
end;

function IdeIsElevated: Boolean;
begin
  Result := Application.IsElevated;
end;

function ProcessIsElevated(AProcessId: Cardinal): Boolean;
begin
  Result := False;
  var Process := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, AProcessId);
  if Process = 0 then
    Exit(GetLastError = ERROR_ACCESS_DENIED);
  try
    var Token: THandle;
    if not OpenProcessToken(Process, TOKEN_QUERY, Token) then
      Exit(GetLastError = ERROR_ACCESS_DENIED);
    try
      var Elevation: TOKEN_ELEVATION;
      var Size: DWORD := 0;
      if GetTokenInformation(Token, TokenElevation, @Elevation, SizeOf(Elevation), Size) then
        Result := Elevation.TokenIsElevated <> 0;
    finally
      CloseHandle(Token);
    end;
  finally
    CloseHandle(Process);
  end;
end;

function ConfirmElevation(const AWhat: string): Boolean;
begin
  ElevationAsked := AWhat;
  if ElevationAnswer <> 0 then
    Exit(ElevationAnswer = 1);
  if Application.Unattended then
    Exit(False);
  Result := Vcl.Base.Dialogs.ShowMessageBox(AWhat, mkConfirmation, [mbnYes, mbnNo]) = IDYES;
end;

function NeedsElevationToWrite(const APath: string): Boolean;
begin
  Result := False;
  if IdeIsElevated then
    Exit;
  var Attributes := GetFileAttributesW(PWideChar(UnicodeString(APath)));
  if (Attributes <> INVALID_FILE_ATTRIBUTES) and ((Attributes and FILE_ATTRIBUTE_READONLY) <> 0) then
    Exit;
  { a file of its own in the folder (the save writes one there and moves it over the file) }
  var Probe := TPath.Combine(ExtractFilePath(APath), '.lumi-write-' + IntToStr(GetCurrentProcessId) + '.tmp');
  var Handle := CreateFileW(PWideChar(UnicodeString(Probe)), GENERIC_WRITE, 0, nil, CREATE_NEW,
    FILE_ATTRIBUTE_TEMPORARY or FILE_FLAG_DELETE_ON_CLOSE, 0);
  if Handle <> INVALID_HANDLE_VALUE then
  begin
    CloseHandle(Handle);
    { the folder is writable: the file itself may not be }
    if Attributes = INVALID_FILE_ATTRIBUTES then
      Exit;
    Handle := CreateFileW(PWideChar(UnicodeString(APath)), GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE, nil,
      OPEN_EXISTING, 0, 0);
    if Handle <> INVALID_HANDLE_VALUE then
    begin
      CloseHandle(Handle);
      Exit;
    end;
  end;
  Result := GetLastError = ERROR_ACCESS_DENIED;
end;

function WriteFileTask(const ASource, ATarget: string): Integer;
begin
  var Temporary := ATarget + '.lumi-' + IntToStr(GetCurrentProcessId) + '.tmp';
  if not CopyFileW(PWideChar(UnicodeString(ASource)), PWideChar(UnicodeString(Temporary)), False) then
    RaiseLastOSError;
  if not MoveFileExW(PWideChar(UnicodeString(Temporary)), PWideChar(UnicodeString(ATarget)),
    MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
  begin
    var Error := GetLastError;
    DeleteFileW(PWideChar(UnicodeString(Temporary)));
    RaiseLastOSError(Error);
  end;
  Result := 0;
end;

procedure WriteFileElevated(const APath: string; const ABytes: TBytes);
begin
  var Source := TPath.Combine(TPath.GetTempPath, 'lumi-save-' + IntToStr(GetCurrentProcessId) + '-' +
    IntToStr(GetTickCount64) + '.tmp');
  TFile.WriteAllBytes(Source, ABytes);
  try
    if SameText(ElevateVerb, 'runas') then
      Application.RunElevated('ide.writeFile', [Source, APath])
    else
      WriteFileTask(Source, APath);
  finally
    DeleteFileW(PWideChar(UnicodeString(Source)));
  end;
end;

function StartElevated(const AProgram: string; const AArguments: TArray<string>; const AFolder: string;
  out AProcessId: Cardinal; AHidden: Boolean): THandle;
var
  Info: SHELLEXECUTEINFOW;
begin
  var Verb := UnicodeString(ElevateVerb);
  var Exe := UnicodeString(AProgram);
  var Parameters := UnicodeString(JoinArguments(AArguments));
  var Folder := UnicodeString(AFolder);
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  Info.fMask := SEE_MASK_NOCLOSEPROCESS or SEE_MASK_NOASYNC;
  Info.hwnd := DialogOwnerWindow;
  if (Info.hwnd = 0) and Assigned(Application.MainForm) then
    Info.hwnd := Application.MainForm.Handle;
  Info.lpVerb := PWideChar(Verb);
  Info.lpFile := PWideChar(Exe);
  Info.lpParameters := PWideChar(Parameters);
  Info.lpDirectory := if Folder = '' then nil else PWideChar(Folder);
  Info.nShow := if AHidden then SW_HIDE else SW_SHOWNORMAL;
  if not ShellExecuteExW(Info) then
  begin
    var Error := GetLastError;
    if Error = ERROR_CANCELLED then
      raise EElevationCancelled.Create(SRes(@SElevateCancelled));
    RaiseLastOSError(Error);
  end;
  Result := Info.hProcess;
  AProcessId := GetProcessId(Result);
end;

{ the IDE's environment with AOverrides (NAME=VALUE) over it, one variable a line }
function EnvironmentLines(const AOverrides: TArray<string>): TStringList;
begin
  Result := TStringList.Create;
  var Current := GetEnvironmentStringsW;
  if Current <> nil then
  try
    var At := Current;
    while At^ <> #0 do
    begin
      var Entry := string(At);
      if not Entry.StartsWith('=') then
        Result.Add(Entry);
      Inc(At, Length(Entry) + 1);
    end;
  finally
    FreeEnvironmentStringsW(Current);
  end;
  for var Pair in AOverrides do
  begin
    var Equals := Pos('=', Pair);
    if Equals > 1 then
      Result.Values[Trim(Copy(Pair, 1, Equals - 1))] := Copy(Pair, Equals + 1, MaxInt);
  end;
end;

{ TDebuggerLink }

procedure TDebuggerLink.LeaveProgram;
begin
end;

{ TProcessLink }

constructor TProcessLink.Create(const AExe: string; const AArguments: TArray<string>; AOptions: TProcOptions);
begin
  inherited Create;
  FProcess := TProcess.Create(AExe, AArguments, AOptions);
end;

destructor TProcessLink.Destroy;
begin
  FProcess.Free;
  inherited;
end;

procedure TProcessLink.Start;
begin
  FProcess.Start;
end;

function TProcessLink.Running: Boolean;
begin
  Result := FProcess.Running;
end;

procedure TProcessLink.Write(const AText: string);
begin
  FProcess.Write(AText);
end;

function TProcessLink.ReadLine(out ALine: string; ATimeoutMs: Cardinal): Boolean;
begin
  Result := FProcess.ReadLine(ALine, ATimeoutMs);
end;

procedure TProcessLink.Stop;
begin
  FProcess.Terminate;
end;

procedure TProcessLink.LeaveProgram;
begin
  FProcess.LeaveChildren;
end;

{ TElevatedLink }

constructor TElevatedLink.Create(const AExe: string; const AArguments, AEnvironment: TArray<string>; const AFolder: string);
begin
  inherited Create;
  FExe := AExe;
  FArguments := AArguments;
  FEnvironment := AEnvironment;
  FFolder := AFolder;
  FCommands := INVALID_HANDLE_VALUE;
  FEvents := INVALID_HANDLE_VALUE;
end;

destructor TElevatedLink.Destroy;
begin
  Stop;
  if FEvents <> INVALID_HANDLE_VALUE then
    CloseHandle(FEvents);
  if FProcess <> 0 then
    CloseHandle(FProcess);
  inherited;
end;

procedure TElevatedLink.Stop;
begin
  { its commands end: lumidbg stops the program and ends, its events end, the reader with them }
  if FCommands <> INVALID_HANDLE_VALUE then
    CloseHandle(FCommands);
  FCommands := INVALID_HANDLE_VALUE;
  if (FProcess <> 0) and (WaitForSingleObject(FProcess, 5000) <> WAIT_OBJECT_0) then
    TerminateProcess(FProcess, 1);
  var Until_ := GetTickCount64 + 3000;
  while FReading and (GetTickCount64 < Until_) do
    Sleep(10);
  { a read that still waits fails }
  if FEvents <> INVALID_HANDLE_VALUE then
    DisconnectNamedPipe(FEvents);
end;

function TElevatedLink.StartTool(const ASettingsFile: string): THandle;
begin
  { a console program: no window of its own }
  var ProcessId: Cardinal;
  Result := StartElevated(FExe, ['--elevated', ASettingsFile] + FArguments, FFolder, ProcessId, True);
end;

procedure TElevatedLink.Start;
begin
  var Base := Format('\\.\pipe\lumidbg-%d-%d', [GetCurrentProcessId, GetTickCount64]);
  { made without waiting, so the connection is looked for while the start may still fail }
  FCommands := CreateNamedPipeW(PWideChar(UnicodeString(Base + '-in')), PIPE_ACCESS_OUTBOUND,
    PIPE_TYPE_BYTE or PIPE_NOWAIT, 1, 65536, 65536, 0, nil);
  FEvents := CreateNamedPipeW(PWideChar(UnicodeString(Base + '-out')), PIPE_ACCESS_INBOUND,
    PIPE_TYPE_BYTE or PIPE_NOWAIT, 1, 65536, 65536, 0, nil);
  if (FCommands = INVALID_HANDLE_VALUE) or (FEvents = INVALID_HANDLE_VALUE) then
    RaiseLastOSError;

  var Settings := EnvironmentLines(FEnvironment);
  var SettingsFile := TPath.Combine(TPath.GetTempPath, 'lumidbg-elevated-' + IntToStr(GetCurrentProcessId) + '-' +
    IntToStr(GetTickCount64) + '.txt');
  try
    Settings.Insert(0, Base);
    Settings.Insert(1, FFolder);
    Settings.SaveToFile(SettingsFile, TEncoding.UTF8);
  finally
    Settings.Free;
  end;
  try
    FProcess := StartTool(SettingsFile);
  except
    DeleteFileW(PWideChar(UnicodeString(SettingsFile)));
    raise;
  end;

  { both ends connected, or the debugger gone }
  var CommandsIn := False;
  var EventsIn := False;
  var Until_ := GetTickCount64 + 30000;
  while not (CommandsIn and EventsIn) do
  begin
    if not CommandsIn then
      CommandsIn := not ConnectNamedPipe(FCommands, nil) and (GetLastError = ERROR_PIPE_CONNECTED);
    if not EventsIn then
      EventsIn := not ConnectNamedPipe(FEvents, nil) and (GetLastError = ERROR_PIPE_CONNECTED);
    if CommandsIn and EventsIn then
      Break;
    if (WaitForSingleObject(FProcess, 20) = WAIT_OBJECT_0) or (GetTickCount64 > Until_) then
    begin
      DeleteFileW(PWideChar(UnicodeString(SettingsFile)));
      raise Exception.Create(SRes(@SElevateNoDebugger));
    end;
  end;
  var Mode: DWORD := PIPE_READMODE_BYTE or PIPE_WAIT;
  SetNamedPipeHandleState(FCommands, @Mode, nil, nil);
  SetNamedPipeHandleState(FEvents, @Mode, nil, nil);
  FReading := True;
end;

function TElevatedLink.Running: Boolean;
begin
  Result := (FProcess <> 0) and (WaitForSingleObject(FProcess, 0) = WAIT_TIMEOUT);
end;

procedure TElevatedLink.Write(const AText: string);
begin
  var Bytes := TEncoding.UTF8.GetBytes(AText);
  var Done: DWORD := 0;
  if Length(Bytes) > 0 then
    WriteFile(FCommands, Bytes[0], Length(Bytes), Done, nil);
end;

function TElevatedLink.ReadLine(out ALine: string; ATimeoutMs: Cardinal): Boolean;
begin
  ALine := '';
  repeat
    { AnsiChar: with a plain #10 the answer of Pos may count the characters of the converted text, not bytes }
    var Ending := Pos(AnsiChar(#10), FPending);
    if Ending > 0 then
    begin
      var Bytes: TBytes;
      SetLength(Bytes, Ending - 1);
      if Ending > 1 then
        Move(FPending[1], Bytes[0], Ending - 1);
      System.Delete(FPending, 1, Ending);
      ALine := TEncoding.UTF8.GetString(Bytes).TrimRight([#13]);
      Exit(True);
    end;
    var Buffer: array[0..4095] of AnsiChar;
    var Done: DWORD := 0;
    if not ReadFile(FEvents, Buffer[0], SizeOf(Buffer), Done, nil) or (Done = 0) then
    begin
      { a pipe left without waiting (its mode not changed): nothing yet while the debugger runs }
      if ((Done = 0) and (GetLastError = ERROR_NO_DATA)) and Running then
      begin
        Sleep(5);
        Continue;
      end;
      FReading := False;
      Exit(False);
    end;
    var Chunk: RawByteString;
    SetString(Chunk, PAnsiChar(@Buffer[0]), Done);
    FPending := FPending + Chunk;
  until False;
end;

{ TTerminalLink }

constructor TTerminalLink.Create(const AExe: string; const AArguments, AEnvironment: TArray<string>; const AFolder: string;
  const AStart: TTerminalStart);
begin
  inherited Create(AExe, AArguments, AEnvironment, AFolder);
  FStart := AStart;
end;

function TTerminalLink.StartTool(const ASettingsFile: string): THandle;
begin
  Result := FStart(FExe, ['--terminal', ASettingsFile] + FArguments);
end;

procedure TTerminalLink.LeaveProgram;
begin
  if FProcess <> 0 then
    CloseHandle(FProcess);
  FProcess := 0;
end;

initialization
  { the elevated copy of the IDE (--lumi-elevated): Application.Initialize runs the task and ends }
  Application.RegisterElevatedTask('ide.writeFile',
    function(const AArgs: TStringArray): Integer
    begin
      if Length(AArgs) < 2 then
        raise Exception.Create('ide.writeFile: the source and the target');
      Result := WriteFileTask(AArgs[0], AArgs[1]);
    end);
end.
