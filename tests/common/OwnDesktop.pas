{ Tests on a desktop of their own: what a person types, clicks or brings to the front meanwhile does not reach them.
  A Ctrl that is held down turns a sent Delete into Ctrl+Delete, a click elsewhere closes a menu, another program's
  window takes the focus: tests of keys, menus and focus then fail at random.

  A test case hands its tests of that kind over in RunBare:

    if not RanOnOwnDesktop(Self, INPUT_TESTS) then
      inherited RunBare;

  The program is started again on a new desktop, once for the list, and each test tells there what came out. Nothing is
  painted on a desktop that is not shown: a test that reads pixels or saves a picture stays where it is. LUMI_TEST_DESKTOP=none keeps all
  of them on the person's desktop (a debugger does too). }
unit OwnDesktop;

interface

{$REGION 'uses'}
uses
  fpcunit;
{$ENDREGION}

{ True: ATest is one of ATests (names of ATest's class, divided by commas) and has passed on its own desktop; it raises
  what failed there. False: it is to run here }
function RanOnOwnDesktop(ATest: TTestCase; const ATests: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows;
{$ENDREGION}

const
  { the program that was started again finds this in its environment }
  MARK = 'LUMI_TEST_DESKTOP';
  HANDLE_INHERITED = 1;
  LIMIT_KILL_ON_JOB_CLOSE = $2000;
  EXTENDED_LIMITS = 9;

type
  { JOBOBJECT_EXTENDED_LIMIT_INFORMATION }
  TJobLimits = record
    PerProcessUserTimeLimit, PerJobUserTimeLimit: Int64;
    LimitFlags: DWORD;
    MinimumWorkingSetSize, MaximumWorkingSetSize: NativeUInt;
    ActiveProcessLimit: DWORD;
    Affinity: NativeUInt;
    PriorityClass, SchedulingClass: DWORD;
    IoCounters: array[0..5] of UInt64;
    ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemoryUsed, PeakJobMemoryUsed: NativeUInt;
  end;

function CreateDesktopW(AName, ADevice: PWideChar; AMode: Pointer; AFlags, AAccess: DWORD; ASecurity: Pointer): THandle; stdcall;
  external 'user32.dll';
function CloseDesktop(ADesktop: THandle): BOOL; stdcall; external 'user32.dll';
function NewJob(ASecurity: Pointer; AName: PWideChar): THandle; stdcall; external 'kernel32.dll' name 'CreateJobObjectW';
function SetJobLimits(AJob: THandle; AKind: Integer; ALimits: Pointer; ASize: DWORD): BOOL; stdcall;
  external 'kernel32.dll' name 'SetInformationJobObject';
function PutInJob(AJob, AProcess: THandle): BOOL; stdcall; external 'kernel32.dll' name 'AssignProcessToJobObject';


var
  { by class: what its tests on the other desktop wrote, a line for each }
  Reports: TStringList;
  { on the other desktop: a window that stays }
  Keeper: HWND;

{ the program's output with --only=AOnly on a desktop of its own; '' when there is none to be had (a service) }
function RunThere(const AOnly: string): string;
begin
  Result := '';
  var DesktopName := 'lumi-test-' + IntToStr(GetCurrentProcessId);
  var Desktop := CreateDesktopW(PChar(DesktopName), nil, nil, 0, GENERIC_ALL, nil);
  if Desktop = 0 then
    Exit;
  var Output := TStringStream.Create('', TEncoding.UTF8);
  { whoever ends this program ends the tests with it }
  var Job := NewJob(nil, nil);
  try
    var Limits: TJobLimits;
    FillChar(Limits, SizeOf(Limits), 0);
    Limits.LimitFlags := LIMIT_KILL_ON_JOB_CLOSE;
    SetJobLimits(Job, EXTENDED_LIMITS, @Limits, SizeOf(Limits));

    var ReadEnd: THandle := 0;
    var WriteEnd: THandle := 0;
    if not CreatePipe(ReadEnd, WriteEnd, nil, 0) then
      Exit;
    SetHandleInformation(WriteEnd, HANDLE_INHERITED, HANDLE_INHERITED);

    var Startup: TStartupInfo;
    var Started: TProcessInformation;
    FillChar(Startup, SizeOf(Startup), 0);
    Startup.cb := SizeOf(Startup);
    Startup.lpDesktop := PChar(DesktopName);
    Startup.dwFlags := STARTF_USESTDHANDLES;
    Startup.hStdOutput := WriteEnd;
    Startup.hStdError := WriteEnd;
    var CommandLine := '"' + ParamStr(0) + '" --only=' + AOnly;
    UniqueString(CommandLine);
    SetEnvironmentVariable(MARK, PChar(DesktopName));
    var Runs := CreateProcess(nil, PChar(CommandLine), nil, nil, True, CREATE_SUSPENDED, nil, nil, Startup, Started);
    SetEnvironmentVariable(MARK, nil);
    CloseHandle(WriteEnd);
    if Runs then
    begin
      PutInJob(Job, Started.hProcess);
      ResumeThread(Started.hThread);
      var Block: array[0..4095] of Byte;
      var Count: DWORD := 0;
      while ReadFile(ReadEnd, Block, SizeOf(Block), Count, nil) and (Count > 0) do
        Output.WriteBuffer(Block, Count);
      CloseHandle(Started.hThread);
      CloseHandle(Started.hProcess);
      Result := Output.DataString;
    end;
    CloseHandle(ReadEnd);
  finally
    CloseHandle(Job);
    CloseDesktop(Desktop);
    Output.Free;
  end;
end;

{ the program was asked for this test: --only=, as LumiTests reads it }
function IsAsked(const AClassName, ATestName: string): Boolean;
begin
  Result := True;
  for var I := 1 to ParamCount do
    if ParamStr(I).StartsWith('--only=') then
    begin
      Result := False;
      for var Name in ParamStr(I).Substring(7).Split([',']) do
        if SameText(Name.Trim, AClassName) or SameText(Name.Trim, AClassName + '.' + ATestName) then
          Exit(True);
    end;
end;

{ A thread's first keyboard state is what the person holds down at that moment, a mouse button too, and no key comes to
  this desktop that would let it go: each test began with it }
procedure LetGoOfTheKeys;
begin
  var State: TKeyboardState;
  FillChar(State, SizeOf(State), 0);
  SetKeyboardState(State);
end;

{ The first window of a thread starts the text services, and the last one that goes ends them. This desktop has no input
  service: each start waits two seconds for it, before every test. With a window that stays there is one start. }
procedure KeepAWindow;
begin
  if Keeper = 0 then
    Keeper := CreateWindowEx(WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE, 'STATIC', nil, WS_POPUP, 0, 0, 0, 0, 0, 0, HInstance, nil);
end;

function RanOnOwnDesktop(ATest: TTestCase; const ATests: string): Boolean;
begin
  var Names := ATests.Split([',']);
  Result := False;
  for var Name in Names do
    if SameText(Name.Trim, ATest.TestName) then
      Result := True;
  if not Result or IsDebuggerPresent then
    Exit(False);
  if GetEnvironmentVariable(MARK) <> '' then
  begin
    LetGoOfTheKeys;
    KeepAWindow;
    Exit(False);
  end;

  if not Assigned(Reports) then
    Reports := TStringList.Create;
  var Place := Reports.IndexOfName(ATest.ClassName);
  var Lines := TStringList.Create;
  try
    if Place < 0 then
    begin
      var Only := '';
      for var Name in Names do
        if IsAsked(ATest.ClassName, Name.Trim) then
          Only := Only + (if Only = '' then '' else ',') + ATest.ClassName + '.' + Name.Trim;
      Lines.Text := RunThere(Only);
      Reports.Add(ATest.ClassName + '=' + Lines.CommaText);
    end
    else
      Lines.CommaText := Reports.ValueFromIndex[Place];
    { no desktop: here, as good as it goes }
    if Lines.Count = 0 then
      Exit(False);

    var Key := '"event":"test","class":"' + ATest.ClassName + '","method":"' + ATest.TestName + '"';
    for var Line in Lines do
      if Line.Contains(Key) then
      begin
        if Line.Contains('"status":"pass"') then
          Exit;
        var Said := Line.IndexOf('"message":');
        TAssert.Fail('on its own desktop: ' + (if Said >= 0 then Line.Substring(Said + 10) else Line));
      end;
    TAssert.Fail('on its own desktop the test did not come to an end; the last line: ' + Lines[Lines.Count - 1]);
  finally
    Lines.Free;
  end;
end;

initialization

finalization
  Reports.Free;

end.
