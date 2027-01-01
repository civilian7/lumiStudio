unit LumiRun;

{ Running another program from the tools: its output read as it comes (stdout, stderr with it or not), its exit
  code; or started on its own and stopped later (a test server). CreateProcess with pipes, on the platform's
  RTL (FPC's Process unit is not part of it). Arguments are quoted as Windows' command line parser reads them
  (CommandLineToArgvW). }

interface

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils;
{$ENDREGION}

type
  { a piece of the output as it comes (bytes as written: the tools' children write UTF-8) }
  TRunChunk = reference to procedure(const AChunk: RawByteString);

{ AExe with AArgs in ADir ('' the current folder), no console window; its output (stderr too when
  AWithStderr) given to AOnChunk as it comes (nil: none) and returned whole; the exit code. EOSError when it
  cannot start.
  AIdleMs: how long it may say nothing (0: as long as it likes) before it is stopped with everything it started;
  AStopped^ then True. ACancel^ True, set by another thread: stopped as well, AStopped^ stays False.
  ADesktop: the desktop its windows are on ('' this program's), see TOwnDesktop. AWindows^: of one stopped for
  saying nothing, the windows it had open, as "Caption" (class), comma separated ('' none) - what it waits in. }
function RunCapture(const AExe: string; const AArgs: array of string; const ADir: string; AWithStderr: Boolean;
  AOnChunk: TRunChunk; out AOutput: RawByteString; AIdleMs: Cardinal = 0; AStopped: PBoolean = nil;
  const ADesktop: string = ''; ACancel: PBoolean = nil; AWindows: PString = nil): Cardinal;

type
  { a desktop nobody sees: the windows of a program started on it neither show on the user's screen nor take the keys
    the user types. Nothing is painted there. EOSError when there is none to be had. There while the object is }
  TOwnDesktop = class
  strict private
    FHandle: THandle;
    FName: string;
  public
    constructor Create;
    destructor Destroy; override;
    property Name: string read FName;
  end;

{ AExe with AArgs started on its own (no console window, no pipes): its process handle, for StopProcess.
  EOSError when it cannot start. }
function StartProcess(const AExe: string; const AArgs: array of string): THandle;

{ AExe with AArgs in ADir until it ends, on this program's own input and output: a server run from the command line.
  Ctrl+C is the started one's to answer. Its exit code; EOSError when it cannot start. }
function RunAttached(const AExe: string; const AArgs: array of string; const ADir: string): Cardinal;

{ True when the program AExe is built for the console (its PE subsystem says so); False for a windowed one and for a
  file that cannot be read. }
function IsConsoleProgram(const AExe: string): Boolean;

{ What a program wrote, as text: UTF-8 when every byte of it is that, else the OEM code page (what a console program
  started without a console of its parent's writes in: 949 on a Korean Windows). }
function ProgramText(const ARaw: RawByteString): string;

{ the process ended (when it still runs) and its handle closed; 0 afterwards }
procedure StopProcess(var AProcess: THandle);

{ an argument as the command line carries it: quoted when it has a space, a tab or a quote, or is empty }
function QuoteArgument(const AArg: string): string;

implementation

var
  { all zero is a free one }
  StartLock: SRWLOCK;

function QuoteArgument(const AArg: string): string;
begin
  if (AArg <> '') and (LastDelimiter(' '#9'"', AArg) = 0) then
    Exit(AArg);
  Result := '"';
  var Backslashes := 0;
  for var Character in AArg do
  begin
    if Character = '\' then
    begin
      Inc(Backslashes);
      Continue;
    end;
    { backslashes before a quote are doubled, and the quote escaped }
    if Character = '"' then
      Result := Result + StringOfChar('\', Backslashes * 2 + 1) + '"'
    else
      Result := Result + StringOfChar('\', Backslashes) + Character;
    Backslashes := 0;
  end;
  { backslashes before the closing quote are doubled }
  Result := Result + StringOfChar('\', Backslashes * 2) + '"';
end;

function CommandLine(const AExe: string; const AArgs: array of string): string;
begin
  Result := QuoteArgument(AExe);
  for var Arg in AArgs do
    Result := Result + ' ' + QuoteArgument(Arg);
end;

function CreateDesktopW(AName, ADevice: PWideChar; AMode: Pointer; AFlags, AAccess: DWORD; ASecurity: Pointer): THandle; stdcall;
  external 'user32.dll';
function CloseDesktop(ADesktop: THandle): BOOL; stdcall; external 'user32.dll';

constructor TOwnDesktop.Create;
begin
  inherited Create;
  FName := Format('lumi-tests-%d-%d', [GetCurrentProcessId, GetTickCount64]);
  FHandle := CreateDesktopW(PWideChar(FName), nil, nil, 0, GENERIC_ALL, nil);
  if FHandle = 0 then
    raise EOSError.Create('no desktop of its own for the program: ' + SysErrorMessage(GetLastError));
end;

destructor TOwnDesktop.Destroy;
begin
  if FHandle <> 0 then
    CloseDesktop(FHandle);
  inherited Destroy;
end;

function Launch(const AExe: string; const AArgs: array of string; const ADir: string; AStdout, AStderr: THandle;
  out AInfo: TProcessInformation; const ADesktop: string = ''): Boolean;
begin
  var Startup: TStartupInfoW := Default(TStartupInfoW);
  Startup.cb := SizeOf(Startup);
  var Desktop := ADesktop;
  if Desktop <> '' then
    Startup.lpDesktop := PWideChar(Desktop);
  if AStdout <> 0 then
  begin
    Startup.dwFlags := STARTF_USESTDHANDLES;
    Startup.hStdInput := GetStdHandle(STD_INPUT_HANDLE);
    Startup.hStdOutput := AStdout;
    Startup.hStdError := AStderr;
  end;
  { CreateProcessW may write into the command line: a copy of its own }
  var Line := CommandLine(AExe, AArgs);
  UniqueString(Line);
  var Dir: PWideChar := nil;
  if ADir <> '' then
    Dir := PWideChar(ADir);
  Result := CreateProcessW(nil, PWideChar(Line), nil, nil, AStdout <> 0, CREATE_NO_WINDOW, nil, Dir, Startup, AInfo);
end;

{ a stopped process is not gone at once, and its program file stays locked until it is: all of the job's, ten seconds
  at most }
procedure WaitForJob(AJob: THandle);
begin
  var Deadline := GetTickCount64 + 10000;
  var Accounting: JOBOBJECT_BASIC_ACCOUNTING_INFORMATION;
  while QueryInformationJobObject(AJob, JobObjectBasicAccountingInformation, @Accounting, SizeOf(Accounting), nil) and
    (Accounting.ActiveProcesses > 0) and (GetTickCount64 < Deadline) do
    Sleep(20);
end;

function EnumDesktopWindows(ADesktop: THandle; ACallback: Pointer; AParam: NativeInt): BOOL; stdcall;
  external 'user32.dll';
function OpenDesktopW(AName: PWideChar; AFlags: DWORD; AInherit: BOOL; AAccess: DWORD): THandle; stdcall;
  external 'user32.dll';
function IsProcessInJob(AProcess, AJob: THandle; out AResult: BOOL): BOOL; stdcall; external 'kernel32.dll';

type
  TWindowList = record
    Job: THandle;
    Count: Integer;
    Text: string;
  end;
  PWindowList = ^TWindowList;

function TakeWindow(AWindow: HWND; AParam: NativeInt): BOOL; stdcall;
const
  Most = 5;
  QueryLimited = $1000;
begin
  Result := True;
  var List := PWindowList(AParam);
  var Id: DWORD := 0;
  GetWindowThreadProcessId(AWindow, @Id);
  if not IsWindowVisible(AWindow) then
    Exit;
  var Process := OpenProcess(QueryLimited, False, Id);
  if Process = 0 then
    Exit;
  var Ours: BOOL := False;
  IsProcessInJob(Process, List^.Job, Ours);
  CloseHandle(Process);
  if not Ours or (List^.Count >= Most) then
    Exit;
  var Caption: array[0..255] of WideChar;
  var Name: array[0..255] of WideChar;
  { of another process's window: what is kept of it, nothing is asked of the program that hangs }
  Caption[GetWindowTextW(AWindow, @Caption[0], 255)] := #0;
  Name[GetClassNameW(AWindow, @Name[0], 255)] := #0;
  { one without a title says nothing (Windows' own input windows on a desktop of its own) }
  if Caption[0] = #0 then
    Exit;
  Inc(List^.Count);
  if List^.Text <> '' then
    List^.Text := List^.Text + ', ';
  List^.Text := List^.Text + '"' + string(PWideChar(@Caption[0])) + '" (' + string(PWideChar(@Name[0])) + ')';
end;

{ the visible windows of the job's processes, on the desktop they are on }
function WindowsOf(AJob: THandle; const ADesktop: string): string;
const
  ReadAndEnumerate = $0041;
begin
  var List := Default(TWindowList);
  List.Job := AJob;
  var Desktop: THandle := 0;
  if ADesktop <> '' then
  begin
    Desktop := OpenDesktopW(PWideChar(ADesktop), 0, False, ReadAndEnumerate);
    if Desktop = 0 then
      Exit('');
  end;
  EnumDesktopWindows(Desktop, @TakeWindow, NativeInt(@List));
  if Desktop <> 0 then
    CloseDesktop(Desktop);
  Result := List.Text;
end;

function RunCapture(const AExe: string; const AArgs: array of string; const ADir: string; AWithStderr: Boolean;
  AOnChunk: TRunChunk; out AOutput: RawByteString; AIdleMs: Cardinal; AStopped: PBoolean; const ADesktop: string;
  ACancel: PBoolean; AWindows: PString): Cardinal;
begin
  AOutput := '';
  if Assigned(AStopped) then
    AStopped^ := False;
  var ReadEnd, WriteEnd: THandle;
  if not CreatePipe(ReadEnd, WriteEnd, nil, 0) then
    RaiseLastOSError;
  try
    var Info: TProcessInformation;
    { the child inherits the write end only; one start at a time, or a child of another thread would inherit it as well
      and keep the pipe open }
    AcquireSRWLockExclusive(StartLock);
    try
      SetHandleInformation(WriteEnd, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT);
      var ErrorEnd := if AWithStderr then WriteEnd else GetStdHandle(STD_ERROR_HANDLE);
      if not Launch(AExe, AArgs, ADir, WriteEnd, ErrorEnd, Info, ADesktop) then
        raise EOSError.CreateFmt('cannot start %s: %s', [AExe, SysErrorMessage(GetLastError)]);
      { ours closed: the pipe ends when the child (and what it started with the handle) is done }
      CloseHandle(WriteEnd);
      WriteEnd := 0;
    finally
      ReleaseSRWLockExclusive(StartLock);
    end;
    { one that may be stopped, in a job: what the program starts is stopped with it }
    var MayStop := (AIdleMs > 0) or Assigned(ACancel);
    var Job: THandle := 0;
    if MayStop then
    begin
      Job := CreateJobObject(nil, nil);
      AssignProcessToJobObject(Job, Info.hProcess);
    end;
    try
      var Chunk: array[0..4095] of Byte;
      var Count: DWORD := 0;
      var LastHeard := GetTickCount64;
      while True do
      begin
        { a read waits for ever: only what is there is read when it may be stopped }
        var Waiting: DWORD := 0;
        while MayStop and PeekNamedPipe(ReadEnd, nil, 0, nil, @Waiting, nil) and (Waiting = 0) and
          ((AIdleMs = 0) or (GetTickCount64 - LastHeard < AIdleMs)) and not (Assigned(ACancel) and ACancel^) do
          Sleep(10);
        var IsCancelled := Assigned(ACancel) and ACancel^;
        if IsCancelled or ((AIdleMs > 0) and (Waiting = 0) and (GetTickCount64 - LastHeard >= AIdleMs)) then
        begin
          if Assigned(AStopped) and not IsCancelled then
            AStopped^ := True;
          if Assigned(AWindows) and not IsCancelled then
            AWindows^ := WindowsOf(Job, ADesktop);
          TerminateJobObject(Job, 1);
          TerminateProcess(Info.hProcess, 1);
          WaitForJob(Job);
          Break;
        end;
        if not ReadFile(ReadEnd, Chunk[0], SizeOf(Chunk), Count, nil) or (Count = 0) then
          Break;
        LastHeard := GetTickCount64;
        var Part: RawByteString;
        SetString(Part, PAnsiChar(@Chunk[0]), Count);
        AOutput := AOutput + Part;
        if Assigned(AOnChunk) then
          AOnChunk(Part);
      end;
      WaitForSingleObject(Info.hProcess, INFINITE);
      Result := 0;
      GetExitCodeProcess(Info.hProcess, Result);
    finally
      if Job <> 0 then
        CloseHandle(Job);
      CloseHandle(Info.hThread);
      CloseHandle(Info.hProcess);
    end;
  finally
    CloseHandle(ReadEnd);
    if WriteEnd <> 0 then
      CloseHandle(WriteEnd);
  end;
end;

function StartProcess(const AExe: string; const AArgs: array of string): THandle;
begin
  var Info: TProcessInformation;
  if not Launch(AExe, AArgs, '', 0, 0, Info) then
    raise EOSError.CreateFmt('cannot start %s: %s', [AExe, SysErrorMessage(GetLastError)]);
  CloseHandle(Info.hThread);
  Result := Info.hProcess;
end;

{ taken here, so that this program is still there when the started one has finished its requests }
function LeaveToTheOther(AEvent: DWORD): BOOL; stdcall;
begin
  Result := (AEvent = CTRL_C_EVENT) or (AEvent = CTRL_BREAK_EVENT);
end;

function RunAttached(const AExe: string; const AArgs: array of string; const ADir: string): Cardinal;
begin
  var Startup: TStartupInfoW := Default(TStartupInfoW);
  Startup.cb := SizeOf(Startup);
  var Line := CommandLine(AExe, AArgs);
  UniqueString(Line);
  var Info: TProcessInformation;
  SetConsoleCtrlHandler(@LeaveToTheOther, True);
  try
    if not CreateProcessW(nil, PWideChar(Line), nil, nil, True, 0, nil, PWideChar(ADir), Startup, Info) then
      raise EOSError.CreateFmt('cannot start %s: %s', [AExe, SysErrorMessage(GetLastError)]);
    CloseHandle(Info.hThread);
    WaitForSingleObject(Info.hProcess, INFINITE);
    Result := 0;
    GetExitCodeProcess(Info.hProcess, Result);
    CloseHandle(Info.hProcess);
  finally
    SetConsoleCtrlHandler(@LeaveToTheOther, False);
  end;
end;

function IsConsoleProgram(const AExe: string): Boolean;
const
  { from the PE signature: the signature (4), the file header (20), then Subsystem at 68 of the optional header }
  SubsystemAt = 92;
  ConsoleSubsystem = 3;
begin
  Result := False;
  var Handle := CreateFileW(PWideChar(AExe), GENERIC_READ, FILE_SHARE_READ, nil, OPEN_EXISTING, 0, 0);
  if Handle = INVALID_HANDLE_VALUE then
    Exit;
  try
    var Read: DWORD := 0;
    var HeaderAt: DWORD := 0;
    var Subsystem: Word := 0;
    SetFilePointer(Handle, $3C, nil, FILE_BEGIN);
    if not ReadFile(Handle, HeaderAt, SizeOf(HeaderAt), Read, nil) or (Read <> SizeOf(HeaderAt)) then
      Exit;
    SetFilePointer(Handle, HeaderAt + SubsystemAt, nil, FILE_BEGIN);
    Result := ReadFile(Handle, Subsystem, SizeOf(Subsystem), Read, nil) and (Read = SizeOf(Subsystem)) and
      (Subsystem = ConsoleSubsystem);
  finally
    CloseHandle(Handle);
  end;
end;

function ProgramText(const ARaw: RawByteString): string;
const
  RefuseInvalid = 8;   // MB_ERR_INVALID_CHARS
begin
  Result := '';
  if ARaw = '' then
    Exit;
  var CodePage: Cardinal := CP_UTF8;
  var Flags: DWORD := RefuseInvalid;
  var Count := MultiByteToWideChar(CodePage, Flags, PAnsiChar(ARaw), Length(ARaw), nil, 0);
  if Count = 0 then
  begin
    CodePage := GetOEMCP;
    Flags := 0;
    Count := MultiByteToWideChar(CodePage, Flags, PAnsiChar(ARaw), Length(ARaw), nil, 0);
  end;
  SetLength(Result, Count);
  MultiByteToWideChar(CodePage, Flags, PAnsiChar(ARaw), Length(ARaw), PWideChar(Result), Count);
end;

procedure StopProcess(var AProcess: THandle);
begin
  if AProcess = 0 then
    Exit;
  if WaitForSingleObject(AProcess, 0) = WAIT_TIMEOUT then
  begin
    TerminateProcess(AProcess, 0);
    WaitForSingleObject(AProcess, 5000);
  end;
  CloseHandle(AProcess);
  AProcess := 0;
end;

end.
