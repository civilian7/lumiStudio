program lumidbg;

(* The platform's debugger (Win64, and Linux x86-64: LinuxTarget has the system's part of it), for the IDE and the command line alike.

    lumidbg lines <exe> [file:line]   the line table: a line's addresses, or a summary
    lumidbg run <exe> [args...]       the program under the debugger; commands on stdin, events on stdout,
                                      one JSON object a line
    lumidbg --elevated <file> run|attach ...   started with administrator rights by the IDE: its pipes, folder and
                                      environment in the file (TakeElevatedStart)
    lumidbg --terminal <file or socket> run ...   started in a terminal of the IDE, which the program has: no output
                                      events. Windows: the file of --elevated; Linux: the socket of
    lumidbg --relay <socket>          its commands and events on pipes (LinuxRelay)
    lumidbg attach <process id>       a running program (Run | Attach to Process): the same commands and
                                      events (no output: its stdout is its own); {"cmd":"detach"} leaves it running

  Commands: {"cmd":"break","file":"X.pas","line":12}  {"cmd":"clear","file":..,"line":..}  {"cmd":"continue"}
            {"cmd":"next"} (step over)  {"cmd":"step"} (step into)  {"cmd":"stack"}  {"cmd":"locals","frame":0}
            {"cmd":"eval","expr":"Box.Title","frame":0,"id":..} ("calls": true - Box.Area(3), Query.RecordCount)  {"cmd":"members","expr":"Box","frame":0,"id":..}  {"cmd":"runto","file":..,"line":..}
            {"cmd":"set","expr":"Count","value":"5","id":..}  {"cmd":"out"}
            {"cmd":"watch","expr":"Counter"} (a data breakpoint: stops after a write)
            {"cmd":"call","routine":"Twice","args":[21],"id":..} (a routine of the program run on the stopped thread;
            "address" instead of "routine"; "timeout" ms, 5000) -> {"event":"call","ok":..,"result":..,"rax":..}
            {"cmd":"break","file":..,"line":..,"condition":"Count > 2"}  {"cmd":"pause"}  {"cmd":"stop"}
            {"cmd":"breakAddress","address":"$1000016A0"} (an address breakpoint: the same properties as a line's)
            -> {"event":"breakpoint","address":..,"file":..,"line":..,"verified":..}  {"cmd":"clearAddress","address":..}
  Events:   {"event":"breakpoint","file":..,"line":..,"verified":true}  {"event":"stopped","reason":..,"file":..,
            "line":..}  {"event":"stack","frames":[{"file":..,"line":..,"address":..}]}  {"event":"exception",
            "code":..,"address":..}  {"event":"output","text":..}  {"event":"exited","code":..}  {"event":"error",..}

  Line information comes from the program's DWARF (.lumiproj "debugInfo": -gw -gl). Breakpoints are int3;
  a step over a call puts a breakpoint after it; the call stack follows the frame pointers. *)

{$APPTYPE CONSOLE}
{$IFDEF MSWINDOWS}
{$R lumidbg.res}
{$ENDIF}

uses
  {$IFDEF MSWINDOWS}Windows,{$ELSE}BaseUnix, LinuxTarget, LinuxRelay, DwarfFrames, ElfFile,{$ENDIF} SysUtils, Classes, Math, SyncObjs,
  Generics.Collections, System.Json, DwarfLines, DwarfInfo, DebugExpr;

{$IFDEF MSWINDOWS}
{ kernel32's, not in the Windows unit }
function QueryFullProcessImageNameW(hProcess: THandle; dwFlags: DWORD; lpExeName: PWideChar;
  var lpdwSize: DWORD): BOOL; stdcall; external 'kernel32' name 'QueryFullProcessImageNameW';
function DebugActiveProcessStop(dwProcessId: DWORD): BOOL; stdcall; external 'kernel32' name 'DebugActiveProcessStop';
function DebugSetProcessKillOnExit(KillOnExit: BOOL): BOOL; stdcall; external 'kernel32' name 'DebugSetProcessKillOnExit';
function GetThreadDescription(hThread: THandle; out ppszThreadDescription: PWideChar): HRESULT; stdcall;
  external 'kernel32' name 'GetThreadDescription';

type
  TThreadBasicInformation = record
    ExitStatus: NativeInt;
    TebBaseAddress: UInt64;
    ProcessId, ThreadId, AffinityMask: NativeUInt;
    Priority, BasePriority: LongInt;
  end;

function NtQueryInformationThread(hThread: THandle; AInformationClass: LongInt; out AInformation: TThreadBasicInformation;
  ASize: ULONG; AReturned: PULONG): LongInt; stdcall; external 'ntdll.dll' name 'NtQueryInformationThread';

{ the thread's block (gs points to it): where its threadvars are found; 0 not told }
function ThreadBlock(AThread: THandle): UInt64;
begin
  var Information: TThreadBasicInformation;
  Result := if NtQueryInformationThread(AThread, 0, Information, SizeOf(Information), nil) >= 0 then Information.TebBaseAddress else 0;
end;
{$ELSE}
{ threadvars are found through TDebugInfo.ThreadPlace }
function ThreadBlock(AThread: THandle): UInt64;
begin
  Result := 0;
end;
{$ENDIF}

var
  { an elevated start (lumidbg --elevated <file> run ...): the two arguments in front; the IDE's pipe of commands
    (read directly: Input keeps reading its own handle) }
  ArgShift: Integer;
  CommandPipe: THandle;
  { lumidbg --terminal <file or socket> run ...: the debugger runs in a terminal of the IDE and the program has that
    terminal, its commands and events have their own way }
  InTerminal: Boolean;
  { let go (Detach) }
  IsDetached: Boolean;

function Arg(AIndex: Integer): string;
begin
  Result := if AIndex = 0 then ParamStr(0) else ParamStr(AIndex + ArgShift);
end;

{ a file's or a folder's whole path; on Linux one of Windows' (E:\work) is where the drive is mounted }
function LocalFile(const AName: string): string;
begin
  Result := ExpandFileName({$IFDEF LINUX}LocalPath(AName){$ELSE}AName{$ENDIF});
end;

function ArgCount: Integer;
begin
  Result := ParamCount - ArgShift;
end;

{$IFDEF MSWINDOWS}
{ Started with administrator rights by the IDE (UAC: ShellExecuteEx, no pipes of its own, not the IDE's environment):
  the file's first line names the IDE's pipes (<name>-in its commands, <name>-out the events), the second the working
  folder, the others the IDE's environment (NAME=VALUE). Input and Output are the pipes from then on. The file is
  deleted. False: the pipes are not there. The same for one started in a terminal of the IDE (--terminal <file>) }
function TakeElevatedStart: Boolean;
begin
  Result := True;
  if (ParamCount < 2) or (ParamStr(1) <> '--elevated') and (ParamStr(1) <> '--terminal') then
    Exit;
  InTerminal := ParamStr(1) = '--terminal';
  ArgShift := 2;
  var Settings := TStringList.Create;
  try
    try
      Settings.LoadFromFile(ParamStr(2), TEncoding.UTF8);
    except
      Exit(False);
    end;
    DeleteFile(ParamStr(2));
    if Settings.Count < 2 then
      Exit(False);
    for var Index := 2 to Settings.Count - 1 do
    begin
      var Equals := Pos('=', Settings[Index]);
      if Equals > 1 then
        SetEnvironmentVariableW(PWideChar(UnicodeString(Copy(Settings[Index], 1, Equals - 1))),
          PWideChar(UnicodeString(Copy(Settings[Index], Equals + 1, MaxInt))));
    end;
    if Settings[1] <> '' then
      SetCurrentDir(Settings[1]);
    { two pipes: one handle read and written by two threads would wait on itself }
    var Commands_ := CreateFileW(PWideChar(UnicodeString(Settings[0] + '-in')), GENERIC_READ, 0, nil, OPEN_EXISTING, 0, 0);
    var Events_ := CreateFileW(PWideChar(UnicodeString(Settings[0] + '-out')), GENERIC_WRITE, 0, nil, OPEN_EXISTING, 0, 0);
    if (Commands_ = INVALID_HANDLE_VALUE) or (Events_ = INVALID_HANDLE_VALUE) then
      Exit(False);
    CommandPipe := Commands_;
    TextRec(Output).Handle := Events_;
  finally
    Settings.Free;
  end;
end;

{ Ctrl+C in the terminal is the program's, which gets it too: the debugger goes on. (A handler, not the "ignore" flag:
  the program would inherit that) }
function PassOverControl(AKind: DWORD): BOOL; stdcall;
begin
  Result := (AKind = CTRL_C_EVENT) or (AKind = CTRL_BREAK_EVENT);
end;
{$ELSE}
{ Started in a terminal of the IDE: the socket of the relay is its input and output. False: the relay is not there }
function TakeTerminalStart: Boolean;
begin
  Result := True;
  if (ParamCount < 2) or (ParamStr(1) <> '--terminal') then
    Exit;
  InTerminal := True;
  ArgShift := 2;
  var Link := ConnectToRelay(ParamStr(2));
  if Link < 0 then
    Exit(False);
  CommandPipe := THandle(Link);
  TextRec(Output).Handle := THandle(Link);
  LinuxTarget.KeepsTerminal := True;
  { the terminal's Ctrl+C and Ctrl+\ are the program's; an IDE that is gone is no reason to die before the program }
  FpSignal(SIGINT, SignalHandler(SIG_IGN));
  FpSignal(SIGQUIT, SignalHandler(SIG_IGN));
  FpSignal(SIGPIPE, SignalHandler(SIG_IGN));
end;
{$ENDIF}

type
  TBreakpoint = record
    Address: UInt64;
    Original: Byte;
    File_: string;
    Line: Integer;
    Temporary: Boolean;
    { run to cursor: a temporary one that stops }
    RunTo: Boolean;
    { a line Trace to Next Source Line stops at }
    NextLine: Boolean;
    { stop only when it holds ("Count > 2", "Name = 'x'", "Flag") }
    Condition: string;
    { Delphi's breakpoint properties: it acts from its PassCount-th pass on (the condition holding); NoBreak: it
      does not stop; LogText and EvalText (its value): written to the event log (event log) }
    PassCount, Hits: Integer;
    NoBreak: Boolean;
    LogText, EvalText: string;
  end;

  TStepMode = (smNone, smOver, smInto);

  { commands from stdin, read on their own thread (the debug calls stay on the main one) }
  TCommandReader = class(TThread)
  protected
    procedure Execute; override;
  end;

  { the program's stdout and stderr (a pipe of its own): "output" events }
  TOutputReader = class(TThread)
  public
    Pipe: THandle;
  protected
    procedure Execute; override;
  end;


{$IFDEF MSWINDOWS}
function DebugBreakProcess(AProcess: THandle): LongBool; stdcall; external 'kernel32.dll';
function GetFinalPathNameByHandleW(AFile: THandle; APath: PWideChar; ALength, AFlags: Cardinal): Cardinal; stdcall;
  external 'kernel32.dll';
{$ENDIF}

var
  Commands: TThreadList;
  EmitLock: TCriticalSection;
  Lines: TLineTable;
  Process, MainThread: THandle;
  ProcessId: Cardinal;
  LoadOffset: Int64;
  Breakpoints: TList<TBreakpoint>;
  Threads: TDictionary<Cardinal, THandle>;
  Stopped: Boolean;
  StopThread: Cardinal;
  StepMode: TStepMode;
  StepLine: Integer;
  StepFile: string;
  StepFrame: UInt64;
  { the thread that steps: the others run into breakpoints meanwhile }
  StepThread: Cardinal;
  { the breakpoint each thread steps over (its int3 written back after one instruction) }
  RearmAddresses: TDictionary<Cardinal, UInt64>;
  { the threads whose trap flag was set here: their next single step event is the debugger's own, even when the step it was
    for has been given up meanwhile. Given to the program it would end it }
  TrappedThreads: TDictionary<Cardinal, Boolean>;
  { Windows: the threads held while another one steps over a breakpoint, whose int3 is out for that one instruction; they
    would run through it unnoticed. See HoldOthers }
  HeldThreads: TDictionary<Cardinal, THandle>;
  HeldSince: UInt64;
  { the threads whose step over a breakpoint did not end soon: nobody is held for them }
  SlowThreads: TDictionary<Cardinal, Boolean>;
  Finished: Boolean;
  { lumidbg cover: the folders whose files are measured (lower case, with a trailing \), the lines with code
    ("file|line", the file as the line table names it) and the ones that ran }
  CoverFolders: TArray<string>;
  CoverLines, CoverHits: TStringList;
  CoverProgram: string;
  { lumidbg profile: the main thread's instruction pointer, sampled about every millisecond (address: samples) }
  Profiling: Boolean;
  ProfileSamples: TDictionary<UInt64, Integer>;
  ProfileTotal: Integer;
  { the program's main thread (a pause shows its stack, not the break-in thread's) }
  MainThreadId: Cardinal;
  PauseAsked: Boolean;
  { the status the stopped event is resumed with: an exception stopped on goes to the program on "continue" }
  ResumeStatus: Cardinal = DBG_CONTINUE;
  { the debug event waiting to be continued (its process and thread): ContinueDebugEvent names that one, whichever
    thread is shown }
  PendingProcess, PendingThread: Cardinal;
  { Delphi's module load breakpoints: the modules' file names (no folder) whose loading stops the program }
  ModuleBreaks: TArray<string>;

procedure Emit(AObject: TJSONObject);
begin
  EmitLock.Enter;
  try
    { Output is each thread's own: the code page the main thread set is not the other threads' }
    SetTextCodePage(Output, CP_UTF8);
    WriteLn(AObject.ToJSON);
    Flush(Output);
  finally
    EmitLock.Leave;
    AObject.Free;
  end;
end;

{ True when AText[0..ACount - 1] is UTF-8; ACut: how many bytes at the end are the beginning of a character }
function IsUtf8(const AText: RawByteString; out ACut: Integer): Boolean;
begin
  ACut := 0;
  var I := 1;
  while I <= Length(AText) do
  begin
    var Lead := Byte(AText[I]);
    var Size := if Lead < $80 then 1 else if (Lead >= $C2) and (Lead <= $DF) then 2
      else if (Lead >= $E0) and (Lead <= $EF) then 3 else if (Lead >= $F0) and (Lead <= $F4) then 4 else 0;
    if Size = 0 then
      Exit(False);
    for var J := 1 to Size - 1 do
    begin
      if I + J > Length(AText) then
      begin
        ACut := Length(AText) - I + 1;
        Exit(True);
      end;
      if Byte(AText[I + J]) and $C0 <> $80 then
        Exit(False);
    end;
    Inc(I, Size);
  end;
  Result := True;
end;

{ A program's output as text: UTF-8 when it is that, else the code page of its console (a console program writes in
  it: 949 on a Korean Windows; Linux has none, and what is not UTF-8 is replaced
  there). AHeld: a character cut at the end of a read, for the next one }
function DecodeOutput(const ABytes: RawByteString; out AHeld: RawByteString): UnicodeString;
begin
  AHeld := '';
  Result := '';
  var Cut: Integer;
  {$IFDEF MSWINDOWS}
  var CodePage: Cardinal := CP_UTF8;
  if not IsUtf8(ABytes, Cut) then
  begin
    CodePage := GetOEMCP;
    var I := 1;
    while I <= Length(ABytes) do
      if not IsDBCSLeadByteEx(CodePage, Byte(ABytes[I])) then
        Inc(I)
      else if I < Length(ABytes) then
        Inc(I, 2)
      else
      begin
        Cut := 1;
        Break;
      end;
  end;
  {$ELSE}
  IsUtf8(ABytes, Cut);
  {$ENDIF}
  var Whole := Length(ABytes) - Cut;
  AHeld := Copy(ABytes, Whole + 1, Cut);
  if Whole = 0 then
    Exit;
  {$IFDEF MSWINDOWS}
  SetLength(Result, MultiByteToWideChar(CodePage, 0, PAnsiChar(ABytes), Whole, nil, 0));
  MultiByteToWideChar(CodePage, 0, PAnsiChar(ABytes), Whole, PWideChar(Result), Length(Result));
  {$ELSE}
  Result := UTF8Decode(Copy(ABytes, 1, Whole));
  {$ENDIF}
end;

procedure TOutputReader.Execute;
begin
  var Buffer: array[0..4095] of AnsiChar;
  var Read: Cardinal := 0;
  var Held: RawByteString := '';
  while ReadFile(Pipe, Buffer[0], SizeOf(Buffer), Read, nil) and (Read > 0) do
  begin
    var Chunk: RawByteString;
    SetString(Chunk, PAnsiChar(@Buffer[0]), Read);
    var Text := DecodeOutput(Held + Chunk, Held);
    if Text <> '' then
      Emit(JsonObjectOf(['event', 'output', 'text', Text]));
  end;
  { what the program ended in the middle of }
  if Held <> '' then
    Emit(JsonObjectOf(['event', 'output', 'text', '?']));
end;

{ ACode: Windows' error (740 the program needs elevation, 5 access denied - the IDE asks to start elevated) }
procedure EmitError(const AText: string; ACode: Cardinal = 0);
begin
  { stopped: the program is still where it stopped (a step or a run-to refused) }
  var Event := JsonObjectOf(['event', 'error', 'message', AText, 'stopped', Stopped]);
  if ACode <> 0 then
    Event.I['code'] := ACode;
  Emit(Event);
end;

procedure TCommandReader.Execute;

  procedure Take(const ALine: string);
  begin
    if Trim(ALine) = '' then
      Exit;
    var List := Commands.LockList;
    try
      List.Add(Pointer(NewStr(ALine)));
    finally
      Commands.UnlockList;
    end;
  end;

begin
  if CommandPipe <> 0 then
  begin
    { the IDE's pipe: UTF-8 lines }
    var Pending: RawByteString := '';
    var Buffer: array[0..4095] of AnsiChar;
    var Done: Cardinal := 0;
    while not Terminated and ReadFile(CommandPipe, Buffer[0], SizeOf(Buffer), Done, nil) and (Done > 0) do
    begin
      var Chunk: RawByteString;
      SetString(Chunk, PAnsiChar(@Buffer[0]), Done);
      Pending := Pending + Chunk;
      { AnsiChar: with a plain #10 the answer of Pos may count the characters of the converted text, not bytes }
      var Ending := Pos(AnsiChar(#10), Pending);
      while Ending > 0 do
      begin
        var Line: RawByteString := Copy(Pending, 1, Ending - 1);
        SetCodePage(Line, CP_UTF8, False);
        Delete(Pending, 1, Ending);
        Take(string(UTF8String(Line)));
        Ending := Pos(AnsiChar(#10), Pending);
      end;
    end;
  end
  else
  begin
    var Line: string;
    while not Terminated and not EOF(Input) do
    begin
      ReadLn(Line);
      Take(Line);
    end;
  end;
  { stdin gone: stop }
  var List := Commands.LockList;
  try
    List.Add(Pointer(NewStr('{"cmd":"stop"}')));
  finally
    Commands.UnlockList;
  end;
end;

function NextCommand: TJSONObject;
begin
  Result := nil;
  var Text := '';
  var List := Commands.LockList;
  try
    if List.Count > 0 then
    begin
      Text := PString(List[0])^;
      DisposeStr(PString(List[0]));
      List.Delete(0);
    end;
  finally
    Commands.UnlockList;
  end;
  if Text = '' then
    Exit;
  Result := ParseJsonObject(Text);
  if Result = nil then
    EmitError('not a command: ' + Text);
end;

{ ---- the target's memory and registers ---- }

function ReadByte(AAddress: UInt64): Byte;
begin
  Result := 0;
  var Done: PtrUInt := 0;
  ReadProcessMemory(Process, Pointer(AAddress), @Result, 1, Done);
end;

function ReadQWord(AAddress: UInt64): UInt64;
begin
  Result := 0;
  var Done: PtrUInt := 0;
  ReadProcessMemory(Process, Pointer(AAddress), @Result, 8, Done);
end;

function ReadMemory(AAddress: UInt64; ABuffer: Pointer; ASize: Integer): Boolean;
begin
  var Done: PtrUInt := 0;
  Result := ReadProcessMemory(Process, Pointer(AAddress), ABuffer, ASize, Done) and (Done = PtrUInt(ASize));
end;

function WriteMemory(AAddress: UInt64; ABuffer: Pointer; ASize: Integer): Boolean;
begin
  var Done: PtrUInt := 0;
  Result := WriteProcessMemory(Process, Pointer(AAddress), ABuffer, ASize, Done) and (Done = PtrUInt(ASize));
end;

{ an FPC language exception (raise): the object is the record's second parameter - its class (the VMT's name, 3
  pointers in) and its message (Exception's first field: a string - element size and length in its header) }
function LanguageException(const ARecord: TExceptionRecord; out AClass, AMessage: string): Boolean;
begin
  AClass := '';
  AMessage := '';
  Result := (ARecord.ExceptionCode = $E0465043) and (ARecord.NumberParameters >= 2);
  if not Result then
    Exit;
  var Instance := UInt64(ARecord.ExceptionInformation[1]);
  var Vmt := ReadQWord(Instance);
  var NameAt := if Vmt <> 0 then ReadQWord(Vmt + 24) else 0;
  if NameAt <> 0 then
  begin
    var Length_ := ReadByte(NameAt);
    var Name: ShortString;
    if (Length_ > 0) and ReadMemory(NameAt, @Name[0], Length_ + 1) then
      AClass := string(Name);
  end;
  { the message: Exception's first field (8 in, or 16 where the compiler keeps a hidden field before the fields) -
    the first that is a string by its header (element size 1 or 2, a sane length) }
  for var Offset in [8, 16] do
  begin
    var Text := ReadQWord(Instance + UInt64(Offset));
    if Text = 0 then
      Continue;
    var ElementSize: Word := 0;
    if not ReadMemory(Text - 14, @ElementSize, 2) or not (ElementSize in [1, 2]) then
      Continue;
    var Count := Int64(ReadQWord(Text - 8));
    if (Count <= 0) or (Count > 1 shl 20) then
      Continue;
    Count := Min(Count, 1024);
    if ElementSize = 2 then
    begin
      var Wide: UnicodeString;
      SetLength(Wide, Count);
      if ReadMemory(Text, @Wide[1], Count * 2) then
        AMessage := Wide;
    end
    else
    begin
      var Bytes: RawByteString;
      SetLength(Bytes, Count);
      if ReadMemory(Text, @Bytes[1], Count) then
        AMessage := UTF8ToString(Bytes);
    end;
    Break;
  end;
end;

procedure WriteByte(AAddress: UInt64; AValue: Byte);
begin
  var Done: PtrUInt := 0;
  WriteProcessMemory(Process, Pointer(AAddress), @AValue, 1, Done);
  FlushInstructionCache(Process, Pointer(AAddress), 1);
end;

type
  PContext = ^TContext;

{ a 16-byte aligned CONTEXT (GetThreadContext needs it) }
var
  ContextBuffer: array[0..SizeOf(TContext) + 16] of Byte;

function ThreadContext(AThread: THandle): PContext;
begin
  Result := PContext((PtrUInt(@ContextBuffer[0]) + 15) and not PtrUInt(15));
  FillChar(Result^, SizeOf(TContext), 0);
  { the debug registers too: the data breakpoints live there }
  Result^.ContextFlags := CONTEXT_FULL or CONTEXT_DEBUG_REGISTERS;
  GetThreadContext(AThread, Result^);
end;

procedure SetContext(AThread: THandle; AContext: PContext);
begin
  SetThreadContext(AThread, AContext^);
end;

function ThreadOf(AId: Cardinal): THandle;
begin
  if not Threads.TryGetValue(AId, Result) then
    Result := MainThread;
end;

{ ---- the modules' lines ---- }

var
  Variables: TDebugInfo;
  { the loaded modules' line tables (a package's from its .dbg beside it, -Xg) and their load offsets: the
    stack and a stop show the RTL's files and lines; stepping stays in the program's own code }
  ModuleLines: TList<TLineTable>;
  ModuleOffsets: TList<Int64>;
  { how far it reaches when the module is the program's own code too: a package with its debug information in it, as a
    project's build makes one (a plug-in, a service). Breakpoints, steps and variables work there. 0: the platform's }
  ModuleSizes: TList<UInt64>;
  { their routines (the call stack's names), read when a frame first needs them; nil until then }
  ModuleInfos: TList<TDebugInfo>;
  { every module loaded (the program first): where, and its file's name - a frame without lines is
    module+offset }
  LoadedBases: TList<UInt64>;
  LoadedNames: TStringList;
  { the own module Lines, LoadOffset and Variables are of; -1: the program, whose own are kept here meanwhile }
  ActiveModule: Integer = -1;
  ProgramLines: TLineTable;
  ProgramOffset: Int64;
  ProgramVariables: TDebugInfo;

{$IFDEF LINUX}
function PlaceInThread(AAddress: UInt64): UInt64;
begin
  Result := ThreadVariable(ThreadOf(StopThread), AAddress);
end;
{$ENDIF}

procedure UseSources(AModule: Integer);
begin
  if AModule = ActiveModule then
    Exit;
  if ActiveModule < 0 then
  begin
    ProgramLines := Lines;
    ProgramOffset := LoadOffset;
    ProgramVariables := Variables;
  end;
  ActiveModule := AModule;
  if AModule < 0 then
  begin
    Lines := ProgramLines;
    LoadOffset := ProgramOffset;
    Variables := ProgramVariables;
    Exit;
  end;
  Lines := ModuleLines[AModule];
  LoadOffset := ModuleOffsets[AModule];
  if ModuleInfos[AModule] = nil then
    ModuleInfos[AModule] := TDebugInfo.Create(Lines, @ReadMemory);
  Variables := ModuleInfos[AModule];
  Variables.Write := @WriteMemory;
  {$IFDEF LINUX}
  Variables.ThreadPlace := @PlaceInThread;
  {$ENDIF}
  Variables.LoadOffset := LoadOffset;
end;

{ Lines, LoadOffset and Variables those of the code at AAddress: an own module's, else the program's }
procedure UseSourcesOf(AAddress: UInt64);
begin
  for var I := 0 to ModuleLines.Count - 1 do
  begin
    var Base := UInt64(ModuleOffsets[I] + Int64(ModuleLines[I].ImageBase));
    if (AAddress >= Base) and (AAddress - Base < ModuleSizes[I]) then
    begin
      UseSources(I);
      Exit;
    end;
  end;
  UseSources(-1);
end;

{ ---- breakpoints ---- }

function BreakpointAt(AAddress: UInt64): Integer;
begin
  for var Index := 0 to Breakpoints.Count - 1 do
    if Breakpoints[Index].Address = AAddress then
      Exit(Index);
  Result := -1;
end;

procedure Arm(AAddress: UInt64; const AFile: string; ALine: Integer; ATemporary: Boolean);
begin
  if BreakpointAt(AAddress) >= 0 then
    Exit;
  var Breakpoint := Default(TBreakpoint);
  Breakpoint.Address := AAddress;
  Breakpoint.Original := ReadByte(AAddress);
  Breakpoint.File_ := AFile;
  Breakpoint.Line := ALine;
  Breakpoint.Temporary := ATemporary;
  Breakpoints.Add(Breakpoint);
  WriteByte(AAddress, $CC);
end;

procedure Disarm(AIndex: Integer);
begin
  WriteByte(Breakpoints[AIndex].Address, Breakpoints[AIndex].Original);
  Breakpoints.Delete(AIndex);
end;

procedure DropTemporaries;
begin
  for var Index := Breakpoints.Count - 1 downto 0 do
    if Breakpoints[Index].Temporary then
      Disarm(Index);
end;

{ the file:line's statement addresses, loaded; the line they are on }
procedure SetBreakpoint(const AFile: string; ALine: Integer; const ACondition: string = ''; APassCount: Integer = 0;
  ANoBreak: Boolean = False; const ALog: string = ''; const AEval: string = ''; AQuiet: Boolean = False);
begin
  var Actual := 0;
  var IsFound := False;
  { the program, then each module of its own code }
  for var Module := -1 to ModuleLines.Count - 1 do
  begin
    if (Module >= 0) and (ModuleSizes[Module] = 0) then
      Continue;
    UseSources(Module);
    var ModuleLine: Integer;
    var Addresses := Lines.AddressesOf(AFile, ALine, ModuleLine);
    if Length(Addresses) = 0 then
      Continue;
    IsFound := True;
    Actual := ModuleLine;
    for var Address in Addresses do
    begin
      var At := UInt64(Int64(Address) + LoadOffset);
      { set already, before another module came: its passes go on }
      if AQuiet and (BreakpointAt(At) >= 0) and not Breakpoints[BreakpointAt(At)].Temporary then
        Continue;
      Arm(At, AFile, Actual, False);
      var Index := BreakpointAt(At);
      if Index >= 0 then
      begin
        var Breakpoint := Breakpoints[Index];
        Breakpoint.Condition := ACondition;
        Breakpoint.PassCount := APassCount;
        Breakpoint.Hits := 0;
        Breakpoint.NoBreak := ANoBreak;
        Breakpoint.LogText := ALog;
        Breakpoint.EvalText := AEval;
        Breakpoints[Index] := Breakpoint;
      end;
    end;
  end;
  UseSources(-1);
  var Result_ := JsonObjectOf(['event', 'breakpoint', 'file', AFile, 'line', Actual, 'verified', IsFound]);
  if AQuiet then
    Result_.Free
  else
    Emit(Result_);
end;

{ run to cursor: a temporary breakpoint that stops (each address of the line) }
function RunTo(const AFile: string; ALine: Integer): Boolean;
begin
  Result := False;
  for var Module := -1 to ModuleLines.Count - 1 do
  begin
    if (Module >= 0) and (ModuleSizes[Module] = 0) then
      Continue;
    UseSources(Module);
    var Actual: Integer;
    { every address of the line: the program's begin has the end's too, and which one runs first is not known }
    for var Address in Lines.AddressesOf(AFile, ALine, Actual) do
    begin
      Result := True;
      var At := UInt64(Int64(Address) + LoadOffset);
      if BreakpointAt(At) >= 0 then
        Continue;
      Arm(At, AFile, Actual, True);
      var Index := BreakpointAt(At);
      var Breakpoint := Breakpoints[Index];
      Breakpoint.RunTo := True;
      Breakpoints[Index] := Breakpoint;
    end;
  end;
  UseSources(-1);
end;

{ a source's whole path, from its name in the line table: one without a folder of its own is in AFolder }
function SourcePath(const AName, AFolder: string): string;
begin
  {$IFDEF LINUX}
  var Name := LocalPath(AName);
  Result := ExpandFileName(if Name.StartsWith('/') then Name else AFolder + Name);
  {$ELSE}
  Result := ExpandFileName(if ExtractFileDrive(AName) <> '' then AName else AFolder + AName);
  {$ENDIF}
end;

{ Delphi's Trace to Next Source Line: every statement of AFolder's sources stops the thread that gets there first - a
  routine called back from code without lines too, which a step into goes over. The line stopped at is left out. }
function RunToAnyLine(const AFolder: string; AFrom: UInt64): Boolean;
begin
  Result := False;
  UseSourcesOf(AFrom);
  var Beside := ExtractFilePath(ParamStr(2));
  var Folder := IncludeTrailingPathDelimiter({$IFDEF LINUX}LocalPath(AFolder){$ELSE}AFolder{$ENDIF});
  var FromFile := '';
  var FromLine := 0;
  Lines.LineOf(UInt64(Int64(AFrom) - LoadOffset), FromFile, FromLine);
  { which of the files are the folder's: asked once each }
  var Inside: TArray<Boolean>;
  SetLength(Inside, Lines.Files.Count);
  for var I := 0 to High(Inside) do
  begin
    var Name := Lines.Files[I];
    { the RTL's files name folders that are not there: only a file that is }
    var Full := SourcePath(Name, Beside);
    Inside[I] := (Full.StartsWith(Folder, True) and FileExists(Full)) or FileExists(Folder + ExtractFileName(Name));
  end;
  for var Row in Lines.Rows do
  begin
    if not Row.IsStatement or Row.EndSequence or (Row.FileIndex < 0) or not Inside[Row.FileIndex] or
      ((Row.Line = FromLine) and SameText(Lines.Files[Row.FileIndex], FromFile)) then
      Continue;
    var At := UInt64(Int64(Row.Address) + LoadOffset);
    if BreakpointAt(At) >= 0 then
      Continue;
    Arm(At, Lines.Files[Row.FileIndex], Row.Line, True);
    var Breakpoint := Breakpoints[Breakpoints.Count - 1];
    Breakpoint.RunTo := True;
    Breakpoint.NextLine := True;
    Breakpoints[Breakpoints.Count - 1] := Breakpoint;
    Result := True;
  end;
end;

{ Delphi's address breakpoint: int3 at a code address (a process address, "$..." or decimal), its line when the
  line table knows it; verified False when the address cannot be read }
procedure SetAddressBreakpoint(AAddress: UInt64; const ACondition: string; APassCount: Integer; ANoBreak: Boolean;
  const ALog, AEval: string);
begin
  var Probe: Byte;
  var Readable := ReadMemory(AAddress, @Probe, 1);
  var FileName := '';
  var Line := 0;
  if Readable then
  begin
    UseSourcesOf(AAddress);
    if not Lines.LineOf(UInt64(Int64(AAddress) - LoadOffset), FileName, Line) then
    begin
      FileName := '';
      Line := 0;
    end;
    Arm(AAddress, FileName, Line, False);
    var Index := BreakpointAt(AAddress);
    var Breakpoint := Breakpoints[Index];
    Breakpoint.Condition := ACondition;
    Breakpoint.PassCount := APassCount;
    Breakpoint.Hits := 0;
    Breakpoint.NoBreak := ANoBreak;
    Breakpoint.LogText := ALog;
    Breakpoint.EvalText := AEval;
    Breakpoints[Index] := Breakpoint;
  end;
  Emit(JsonObjectOf(['event', 'breakpoint', 'address', '$' + IntToHex(AAddress, 16), 'file', FileName, 'line', Line,
    'verified', Readable]));
end;

procedure ClearAddressBreakpoint(AAddress: UInt64);
begin
  var Index := BreakpointAt(AAddress);
  if (Index >= 0) and not Breakpoints[Index].Temporary then
    Disarm(Index);
end;

procedure ClearBreakpoint(const AFile: string; ALine: Integer);
begin
  for var Index := Breakpoints.Count - 1 downto 0 do
    if not Breakpoints[Index].Temporary and SameText(ExtractFileName(Breakpoints[Index].File_), ExtractFileName(AFile)) and
      (Breakpoints[Index].Line = ALine) then
      Disarm(Index);
end;

{ ---- where the program is ---- }

function LineAt(AAddress: UInt64; out AFile: string; out ALine: Integer): Boolean;
begin
  UseSourcesOf(AAddress);
  Result := Lines.LineOf(UInt64(Int64(AAddress) - LoadOffset), AFile, ALine);
end;

{ the program's line table: from the program, else from its .dbg beside it (-Xg, .gnu_debuglink) }
function LoadProgramLines(ALines: TLineTable; const AExe: string): Boolean;
begin
  Result := ALines.LoadFromFile(AExe) and (ALines.Rows.Count > 0);
  if not Result and FileExists(ChangeFileExt(AExe, '.dbg')) then
    Result := ALines.LoadFromFile(ChangeFileExt(AExe, '.dbg'));
end;

{$IFDEF MSWINDOWS}
{ a file handle's path (a module's, from its debug event) }
function PathOfHandle(AFile: THandle): string;
begin
  Result := '';
  if AFile = 0 then
    Exit;
  var Buffer: array[0..1023] of WideChar;
  var Length_ := GetFinalPathNameByHandleW(AFile, @Buffer[0], Length(Buffer), 0);
  if (Length_ > 0) and (Length_ < Length(Buffer)) then
  begin
    Result := string(PWideChar(@Buffer[0]));
    if Result.StartsWith('\\?\') then
      Result := Copy(Result, 5, MaxInt);
  end;
end;
{$ENDIF}

{$IFDEF LINUX}
var
  { a module's file, and how its functions' frames are left (read when a call stack first goes through it), by its base }
  ModulePaths: TDictionary<UInt64, string>;
  FrameTables: TObjectDictionary<UInt64, TFrameTable>;
{$ENDIF}

{ a thread of the current process is still in the step over the breakpoint at AAddress: its int3 stays out. Another
  process may have one at the same address }
function IsSteppedOver(AAddress: UInt64): Boolean;
begin
  Result := False;
  for var Pair in RearmAddresses do
    if (Pair.Value = AAddress) and Threads.ContainsKey(Pair.Key) then
      Exit(True);
end;

{$IFDEF LINUX}
{ the thread is in the step over a breakpoint }
function IsInRearm(AThread: Cardinal): Boolean;
begin
  Result := RearmAddresses.ContainsKey(AThread);
end;
{$ENDIF}

procedure AddLoaded(ABase: UInt64; const APath: string);
begin
  {$IFDEF LINUX}
  ModulePaths.AddOrSetValue(ABase, APath);
  {$ENDIF}
  LoadedBases.Add(ABase);
  LoadedNames.Add(ExtractFileName(APath));
end;

{ the module an address is in: the nearest base at or below it }
function ModuleAt(AAddress: UInt64; out AName: string; out AOffset: UInt64): Boolean;
begin
  Result := False;
  var Best: UInt64 := 0;
  for var Index := 0 to LoadedBases.Count - 1 do
    if (LoadedBases[Index] <= AAddress) and (LoadedBases[Index] >= Best) then
    begin
      Best := LoadedBases[Index];
      AName := LoadedNames[Index];
      Result := True;
    end;
  AOffset := AAddress - Best;
end;

procedure LoadModuleLines(const APath: string; ABase: UInt64);
begin
  { the IDE's Options > Symbol Tables: LUMIDBG_MODULE_SYMBOLS=0 the program's own only; LUMIDBG_SYMBOLS the folders
    (';' between them) a module's .dbg is looked for in when it is not beside the module }
  if (APath = '') or (GetEnvironmentVariable('LUMIDBG_MODULE_SYMBOLS') = '0') then
    Exit;
  var Source := ChangeFileExt(APath, '.dbg');
  if not FileExists(Source) then
    for var Folder in GetEnvironmentVariable('LUMIDBG_SYMBOLS').Split([';'], TStringSplitOptions.ExcludeEmpty) do
      if FileExists(IncludeTrailingPathDelimiter(Trim(Folder)) + ExtractFileName(Source)) then
      begin
        Source := IncludeTrailingPathDelimiter(Trim(Folder)) + ExtractFileName(Source);
        Break;
      end;
  {$IFDEF MSWINDOWS}
  { a package has its own in it (a system DLL has none). The platform's are those beside this tool: their size stays 0,
    a step does not stop in them }
  var Size: Cardinal := 0;
  if not FileExists(Source) then
  begin
    if not SameText(ExtractFileExt(APath), '.fpl') then
      Exit;
    Source := APath;
    { the image's size, from its header }
    var Header: Cardinal := 0;
    if FileExists(ExtractFilePath(ParamStr(0)) + ExtractFileName(APath)) then
      Size := 0
    else if not ReadMemory(ABase + $3C, @Header, 4) or not ReadMemory(ABase + Header + 24 + 56, @Size, 4) then
      Size := 0;
  end;
  {$ELSE}
  { a package has its own in it, the platform's too: those are beside this tool or in the platform's folder of packages.
    The system's shared objects are left out: a source of theirs is not there }
  var Size: UInt64 := 0;
  if not FileExists(Source) then
  begin
    if APath.StartsWith('/lib') or APath.StartsWith('/usr/') then
      Exit;
    Source := APath;
    var Tool := ExtractFilePath(ParamStr(0));
    var Name := ExtractFileName(APath);
    var Elf := autofree TElfFile.Create;
    if not FileExists(Tool + Name) and not FileExists(Tool + '../../redist/linux64/' + Name) and Elf.Open(APath) then
      Size := Elf.HighAddress - Elf.LowAddress;
  end;
  {$ENDIF}
  var Table := TLineTable.Create;
  try
    if Table.LoadFromFile(Source) then
    begin
      ModuleLines.Add(Table);
      ModuleOffsets.Add(Int64(ABase) - Int64(Table.ImageBase));
      ModuleSizes.Add(Size);
      ModuleInfos.Add(nil);
      Table := nil;
    end;
  finally
    Table.Free;
  end;
end;

{ a module gone from the process: its code, with the breakpoints written into it, too }
procedure DropModule(ABase: UInt64);
begin
  var ModuleName: string;
  var Offset: UInt64;
  for var I := Breakpoints.Count - 1 downto 0 do
    if ModuleAt(Breakpoints[I].Address, ModuleName, Offset) and (Breakpoints[I].Address - Offset = ABase) then
      Breakpoints.Delete(I);
  for var Pair in RearmAddresses.ToArray do
    if Threads.ContainsKey(Pair.Key) and ModuleAt(Pair.Value, ModuleName, Offset) and (Pair.Value - Offset = ABase) then
      RearmAddresses.Remove(Pair.Key);

  {$IFDEF LINUX}
  FrameTables.Remove(ABase);
  {$ENDIF}
  UseSources(-1);
  for var I := ModuleLines.Count - 1 downto 0 do
    if UInt64(ModuleOffsets[I] + Int64(ModuleLines[I].ImageBase)) = ABase then
    begin
      ModuleInfos[I].Free;
      ModuleLines[I].Free;
      ModuleInfos.Delete(I);
      ModuleLines.Delete(I);
      ModuleOffsets.Delete(I);
      ModuleSizes.Delete(I);
    end;
  var Loaded := LoadedBases.IndexOf(ABase);
  if Loaded >= 0 then
  begin
    LoadedBases.Delete(Loaded);
    LoadedNames.Delete(Loaded);
  end;
end;

{ the line of any address: the program's, else a module's }
function LineAtAny(AAddress: UInt64; out AFile: string; out ALine: Integer): Boolean;
begin
  Result := LineAt(AAddress, AFile, ALine);
  if Result then
    Exit;
  for var Index := 0 to ModuleLines.Count - 1 do
    if ModuleLines[Index].LineOf(UInt64(Int64(AAddress) - ModuleOffsets[Index]), AFile, ALine) then
      Exit(True);
end;

{$IFDEF LINUX}
var
  { the threads' names as they were told }
  ThreadNames: TDictionary<Cardinal, string>;

{ the names the threads have been given since the last stop: nothing tells of them on Linux. A thread has its maker's
  name until it is given one, the first one the program's (15 bytes of it) }
procedure EmitThreadNames;
begin
  var Main := UTF8ToString(Copy(UTF8Encode(LoadedNames[0]), 1, 15));
  for var Id in Threads.Keys do
  begin
    var Name := ThreadNameOf(Id);
    var Told: string;
    if not ThreadNames.TryGetValue(Id, Told) then
      Told := Main;
    if (Name = '') or (Name = Told) then
      Continue;
    ThreadNames.AddOrSetValue(Id, Name);
    Emit(JsonObjectOf(['event', 'threadname', 'id', Id, 'name', Name]));
  end;
end;
{$ENDIF}

procedure EmitStopped(const AReason: string; AAddress: UInt64);
begin
  {$IFDEF LINUX}
  EmitThreadNames;
  {$ENDIF}
  var FileName: string;
  var Line: Integer;
  LineAtAny(AAddress, FileName, Line);
  Emit(JsonObjectOf(['event', 'stopped', 'reason', AReason, 'file', FileName, 'line', Line, 'address',
    '$' + IntToHex(AAddress, 16), 'thread', StopThread, 'process', ProcessId]));
  Stopped := True;
end;

function RoutineAtAny(AAddress: UInt64): string; forward;
function FrameArguments(ADepth: Integer; AAddress: UInt64): TJSONArray; forward;

{ one frame of the call stack: AAddress the line's (a return address one byte back), APc the frame's own,
  ADepth its place (0 the innermost) }
function StackFrame(AAddress, APc: UInt64; ADepth: Integer): TJSONObject;
begin
  var FileName: string;
  var Line: Integer;
  var Known := LineAtAny(AAddress, FileName, Line);
  Result := JsonObjectOf(['file', FileName, 'line', Line, 'address', '$' + IntToHex(APc, 16), 'known', Known,
    'routine', RoutineAtAny(AAddress)]);
  var Arguments := FrameArguments(ADepth, AAddress);
  if Assigned(Arguments) then
    Result.A['arguments'] := Arguments;
  var ModuleName: string;
  var Offset: UInt64;
  if ModuleAt(APc, ModuleName, Offset) then
  begin
    Result.S['module'] := ModuleName;
    Result.S['offset'] := '$' + IntToHex(Offset, 1);
  end;
end;

type
  {$IFDEF MSWINDOWS}
  TRuntimeFunction = record
    BeginAddress, EndAddress, UnwindData: Cardinal;
  end;
  {$ENDIF}
  { the general registers in the CPU's numbering (rax 0, rcx 1, rdx 2, rbx 3, rsp 4, rbp 5, rsi 6, rdi 7, r8..r15) }
  TUnwindRegisters = array[0..15] of UInt64;

{$IFDEF MSWINDOWS}
{ an address's unwind entry and its module's base: the module's .pdata, read from the process (the PE headers'
  exception directory, searched by halves). False in no module or in none of its functions (a leaf) }
function FunctionEntryAt(AAddress: UInt64; out AEntry: TRuntimeFunction; out ABase: UInt64): Boolean;
begin
  Result := False;
  var ModuleName: string;
  var Offset: UInt64;
  if not ModuleAt(AAddress, ModuleName, Offset) then
    Exit;
  ABase := AAddress - Offset;
  var Header: Cardinal := 0;
  if not ReadMemory(ABase + $3C, @Header, 4) then
    Exit;
  { the signature (4), the file header (20), the 64-bit optional header's data directories at 112: the exception
    table is the fourth }
  var Directory: array[0..1] of Cardinal;
  if not ReadMemory(ABase + Header + 24 + 112 + 3 * 8, @Directory, 8) or (Directory[1] = 0) then
    Exit;
  var Low := 0;
  var High := Integer(Directory[1] div SizeOf(TRuntimeFunction)) - 1;
  while Low <= High do
  begin
    var Middle := (Low + High) div 2;
    if not ReadMemory(ABase + Directory[0] + UInt64(Middle) * SizeOf(TRuntimeFunction), @AEntry, SizeOf(AEntry)) then
      Exit;
    if Offset < AEntry.BeginAddress then
      High := Middle - 1
    else if Offset >= AEntry.EndAddress then
      Low := Middle + 1
    else
      Exit(True);
  end;
end;

{ the caller's rip and rsp (and the registers the prologue saved) from a frame's: its function's unwind codes
  undone, as RtlVirtualUnwind does - only the ones its prologue has run so far; a chained entry's after them. A
  function without an entry is a leaf: the return address on top of the stack. dbghelp's StackWalk64 did not
  unwind a statically linked program's own functions (it repeated the first one with unwind codes) }
function UnwindFrame(var ARip: UInt64; var ARegisters: TUnwindRegisters): Boolean;
begin
  Result := False;
  var Entry: TRuntimeFunction;
  var Base: UInt64;
  var MachineFrame := False;
  if FunctionEntryAt(ARip, Entry, Base) then
  begin
    var InFunction := ARip - Base - Entry.BeginAddress;
    var Chained := False;
    for var Link := 0 to 31 do
    begin
      var Info: array[0..3] of Byte;
      if not ReadMemory(Base + Entry.UnwindData, @Info, 4) then
        Exit;
      var Count := Info[2];
      var Codes: array of Word;
      SetLength(Codes, Count + 1);
      if (Count > 0) and not ReadMemory(Base + Entry.UnwindData + 4, @Codes[0], Count * 2) then
        Exit;
      var FrameRegister := Info[3] and $F;
      var FrameOffset := Info[3] shr 4;
      var Index := 0;
      while Index < Count do
      begin
        var CodeOffset := Codes[Index] and $FF;
        var Operation := (Codes[Index] shr 8) and $F;
        var OperationInfo := Codes[Index] shr 12;
        { how many slots the code takes }
        var Slots := 1;
        case Operation of
          1: Slots := if OperationInfo = 0 then 2 else 3;
          4, 8: Slots := 2;
          5, 9: Slots := 3;
          6: Slots := 2;
        end;
        { a chained entry's codes all ran (its prologue is the function's earlier part) }
        if Chained or (CodeOffset <= InFunction) then
          case Operation of
            0:
              begin
                ARegisters[OperationInfo] := ReadQWord(ARegisters[4]);
                Inc(ARegisters[4], 8);
              end;
            1:
              if OperationInfo = 0 then
                Inc(ARegisters[4], UInt64(Codes[Index + 1]) * 8)
              else
                Inc(ARegisters[4], UInt64(Codes[Index + 1]) or (UInt64(Codes[Index + 2]) shl 16));
            2:
              Inc(ARegisters[4], UInt64(OperationInfo) * 8 + 8);
            3:
              ARegisters[4] := ARegisters[FrameRegister] - UInt64(FrameOffset) * 16;
            4:
              ARegisters[OperationInfo] := ReadQWord(ARegisters[4] + UInt64(Codes[Index + 1]) * 8);
            5:
              ARegisters[OperationInfo] := ReadQWord(ARegisters[4] + (UInt64(Codes[Index + 1]) or
                (UInt64(Codes[Index + 2]) shl 16)));
            10:
              begin
                { an interrupt's or exception's frame: rip and rsp from it }
                if OperationInfo = 1 then
                  Inc(ARegisters[4], 8);
                ARip := ReadQWord(ARegisters[4]);
                ARegisters[4] := ReadQWord(ARegisters[4] + 24);
                MachineFrame := True;
              end;
          end;
        Inc(Index, Slots);
      end;
      { UNW_FLAG_CHAININFO: the entry after the codes (an even count of them) goes on }
      if Info[0] shr 3 and 4 = 0 then
        Break;
      var Next: TRuntimeFunction;
      if not ReadMemory(Base + Entry.UnwindData + 4 + UInt64((Count + 1) and not 1) * 2, @Next, SizeOf(Next)) then
        Exit;
      Entry := Next;
      Chained := True;
    end;
  end;
  if not MachineFrame then
  begin
    ARip := ReadQWord(ARegisters[4]);
    Inc(ARegisters[4], 8);
  end;
  Result := ARip <> 0;
end;
{$ELSE}
const
  { a CPU register's number in DWARF }
  DwarfNumbers: array[0..15] of Integer = (0, 2, 1, 3, 7, 6, 4, 5, 8, 9, 10, 11, 12, 13, 14, 15);

{ the code just before AAddress is a call: it is a return address }
function IsAfterCall(AAddress: UInt64): Boolean;
begin
  var ModuleName: string;
  var Offset: UInt64;
  var Before: array[0..6] of Byte;
  Result := ModuleAt(AAddress, ModuleName, Offset) and ReadMemory(AAddress - 7, @Before, 7) and ((Before[2] = $E8) or
    { call through a register, or through memory with a displacement of none, 1 or 4 bytes }
    (Before[5] = $FF) and (Before[6] and $38 = $10) or (Before[4] = $FF) and (Before[5] and $F8 = $50) or
    (Before[1] = $FF) and ((Before[2] = $15) or (Before[2] and $F8 = $90)));
end;

{ the caller's rip and registers from a frame's: by its module's .eh_frame. An address without an entry: a routine that
  has a frame pointer, else a leaf (the return address on top of the stack) }
function UnwindFrame(var ARip: UInt64; var ARegisters: TUnwindRegisters): Boolean;
begin
  var ModuleName, Path: string;
  var Offset: UInt64;
  var IsInModule := ModuleAt(ARip, ModuleName, Offset);
  if IsInModule and ModulePaths.TryGetValue(ARip - Offset, Path) then
  begin
    var Table: TFrameTable;
    var Low: UInt64 := 0;
    if not FrameTables.TryGetValue(ARip - Offset, Table) then
    begin
      var Elf := autofree TElfFile.Create;
      Elf.Open(Path);
      Table := TFrameTable.Create(Elf, @ReadMemory);
      Table.LowAddress := Elf.LowAddress;
      FrameTables.Add(ARip - Offset, Table);
    end;
    Low := Table.LowAddress;
    var Registers: TFrameRegisters;
    for var I := 0 to 15 do
      Registers[DwarfNumbers[I]] := ARegisters[I];
    Registers[16] := ARip;
    if Table.Unwind(Offset + Low, Registers) then
    begin
      for var I := 0 to 15 do
        ARegisters[I] := Registers[DwarfNumbers[I]];
      ARip := Registers[16];
      Exit(ARip <> 0);
    end;
  end;
  var Frame := ARegisters[5];
  if IsInModule and not IsAfterCall(ReadQWord(ARegisters[4])) and (Frame >= ARegisters[4]) and (Frame - ARegisters[4] < 1 shl 20) and
    ModuleAt(ReadQWord(Frame + 8), ModuleName, Offset) then
  begin
    ARip := ReadQWord(Frame + 8);
    ARegisters[5] := ReadQWord(Frame);
    ARegisters[4] := Frame + 16;
  end
  else
  begin
    ARip := ReadQWord(ARegisters[4]);
    Inc(ARegisters[4], 8);
  end;
  Result := (ARip <> 0) and ModuleAt(ARip, ModuleName, Offset);
end;
{$ENDIF}

{ a stopped thread's registers in the CPU's order }
function UnwindRegisters(AContext: PContext): TUnwindRegisters;
begin
  Result := [AContext^.Rax, AContext^.Rcx, AContext^.Rdx, AContext^.Rbx, AContext^.Rsp, AContext^.Rbp, AContext^.Rsi,
    AContext^.Rdi, AContext^.R8, AContext^.R9, AContext^.R10, AContext^.R11, AContext^.R12, AContext^.R13, AContext^.R14,
    AContext^.R15];
end;

procedure EmitStack;
begin
  var Context := ThreadContext(ThreadOf(StopThread));
  var Frames := TJSONArray.Create;
  var Registers := UnwindRegisters(Context);
  var Rip := Context^.Rip;
  for var Depth := 0 to 63 do
  begin
    { a return address is the instruction after the call: its line is the call's (one byte back) }
    var Address := if Depth = 0 then Rip else Rip - 1;
    Frames.Add(StackFrame(Address, Rip, Depth));
    var Before := Registers[4];
    { unwound from inside the call (a return address may be a function's last byte + 1) }
    var Unwound := Address;
    if not UnwindFrame(Unwound, Registers) or (Registers[4] <= Before) then
      Break;
    Rip := Unwound;
  end;
  var Event := JsonObjectOf(['event', 'stack']);
  Event.A['frames'] := Frames;
  Emit(Event);
end;

{ ---- stepping ---- }

{ the length of a call instruction at AAddress, 0 when it is not one: E8 rel32, FF /2 (with REX, ModRM, SIB,
  displacement) }
function CallLength(AAddress: UInt64): Integer;
begin
  Result := 0;
  var At := AAddress;
  var Code := ReadByte(At);
  var Prefix := 0;
  if Code in [$40..$4F] then
  begin
    Inc(At);
    Inc(Prefix);
    Code := ReadByte(At);
  end;
  if Code = $E8 then
    Exit(Prefix + 5);
  if Code <> $FF then
    Exit;
  var ModRM := ReadByte(At + 1);
  if (ModRM shr 3) and 7 <> 2 then
    Exit;
  var Mode := ModRM shr 6;
  var Rm := ModRM and 7;
  Result := Prefix + 2;
  if (Mode <> 3) and (Rm = 4) then
  begin
    { a SIB byte; base 5 with mod 0: disp32 }
    var Sib := ReadByte(At + 2);
    Inc(Result);
    if (Mode = 0) and (Sib and 7 = 5) then
      Inc(Result, 4);
  end;
  case Mode of
    0: if Rm = 5 then Inc(Result, 4);  { rip-relative }
    1: Inc(Result, 1);
    2: Inc(Result, 4);
  end;
end;

procedure SingleStep(AThreadId: Cardinal);
begin
  var Thread := ThreadOf(AThreadId);
  var Context := ThreadContext(Thread);
  Context^.EFlags := Context^.EFlags or $100;
  SetContext(Thread, Context);
  TrappedThreads.AddOrSetValue(AThreadId, True);
end;

{ the step of a thread over a breakpoint has ended: its int3 is written back, by the last of the threads that step over it.
  Nothing for a thread in no such step }
procedure EndRearm(AThreadId: Cardinal);
begin
  var Address: UInt64;
  if not RearmAddresses.TryGetValue(AThreadId, Address) then
    Exit;
  RearmAddresses.Remove(AThreadId);
  SlowThreads.Remove(AThreadId);
  if (BreakpointAt(Address) >= 0) and not IsSteppedOver(Address) then
    WriteByte(Address, $CC);
end;

procedure ReleaseThread(AThreadId: Cardinal);
begin
  var Thread: THandle;
  if not HeldThreads.TryGetValue(AThreadId, Thread) then
    Exit;
  HeldThreads.Remove(AThreadId);
  ResumeThread(Thread);
end;

{ all of them, of every process }
procedure ReleaseHeld;
begin
  for var Id in HeldThreads.Keys.ToArray do
    ReleaseThread(Id);
end;

{ nothing of the debugger's is left in the current process's threads: no step over a breakpoint, no trap flag, which without
  a debugger would be an exception of the program's own }
procedure EndSteps;
begin
  for var Pair in Threads do
  begin
    ReleaseThread(Pair.Key);
    RearmAddresses.Remove(Pair.Key);
    SlowThreads.Remove(Pair.Key);
    if not TrappedThreads.ContainsKey(Pair.Key) then
      Continue;
    TrappedThreads.Remove(Pair.Key);
    var Context := ThreadContext(Pair.Value);
    if (Context^.EFlags and $100) <> 0 then
    begin
      Context^.EFlags := Context^.EFlags and not Cardinal($100);
      SetContext(Pair.Value, Context);
    end;
  end;
end;

{ one step of a "next" / "step": over a call (a breakpoint after it), else one instruction }
procedure StepOnce;
begin
  var Context := ThreadContext(ThreadOf(StopThread));
  var Length_ := if StepMode = smOver then CallLength(Context^.Rip) else 0;
  if Length_ > 0 then
    Arm(Context^.Rip + UInt64(Length_), '', 0, True)
  else
    SingleStep(StopThread);
end;

procedure StartStep(AMode: TStepMode);
begin
  var Context := ThreadContext(ThreadOf(StopThread));
  StepMode := AMode;
  StepThread := StopThread;
  LineAt(Context^.Rip, StepFile, StepLine);
  StepFrame := Context^.Rsp;
  StepOnce;
  Stopped := False;
end;

{ a statement's inner code the compiler puts on its routine's begin line (a temporary made ready): not that line again }
function InsideStatement(AAddress: UInt64): Boolean; forward;

{ after a step lands at AAddress: stop on another line, step on, or leave code without lines by its return }
procedure StepLanded(AAddress: UInt64);
begin
  var FileName: string;
  var Line: Integer;
  var Known := LineAt(AAddress, FileName, Line);
  var Context := ThreadContext(ThreadOf(StopThread));
  { line 0: code of the compiler's own, of no line }
  if Known and (Line > 0) and ((Line <> StepLine) or not SameText(FileName, StepFile)) and not InsideStatement(AAddress) then
  begin
    StepMode := smNone;
    DropTemporaries;
    EmitStopped('step', AAddress);
    Exit;
  end;
  if not Known then
  begin
    { in code without lines (the RTL): out to its caller, found as the call stack finds it - it may have come here by a
      return, with anything on top of the stack. No caller (a thread's first routine): it runs on }
    var Registers := UnwindRegisters(Context);
    var Caller := AAddress;
    if UnwindFrame(Caller, Registers) and (Registers[4] > Context^.Rsp) then
      Arm(Caller, '', 0, True)
    else
    begin
      StepMode := smNone;
      DropTemporaries;
    end;
    Exit;
  end;
  StepOnce;
end;

{ ---- the debug loop ---- }

{ the pending event continued, the threads left as they are held }
procedure ContinueEvent(AThreadId: Cardinal; AStatus: Cardinal);
begin
  if PendingThread <> 0 then
    ContinueDebugEvent(PendingProcess, PendingThread, AStatus)
  else
    ContinueDebugEvent(ProcessId, AThreadId, AStatus);
end;

{$IFDEF MSWINDOWS}
{ before the current process runs on: while a thread of it steps over a breakpoint, only such threads run; once none does,
  the others go on. It is one instruction, run by the processor alone, so no lock a held thread has is waited for. Should it
  call the system or be suspended by the program, ReleaseSlow lets the others go }
procedure HoldOthers;
begin
  var IsStepping := False;
  for var Id in RearmAddresses.Keys do
    IsStepping := IsStepping or Threads.ContainsKey(Id) and not SlowThreads.ContainsKey(Id);

  for var Pair in Threads do
    if not IsStepping or RearmAddresses.ContainsKey(Pair.Key) and not SlowThreads.ContainsKey(Pair.Key) then
      ReleaseThread(Pair.Key)
    else if not HeldThreads.ContainsKey(Pair.Key) and (SuspendThread(Pair.Value) <> Cardinal(-1)) then
      HeldThreads.Add(Pair.Key, Pair.Value);
  HeldSince := GetTickCount64;
end;

{ no event came: a step over a breakpoint that has not ended by now waits for something, maybe for a held thread }
procedure ReleaseSlow;
const
  LongStep = 50;
begin
  if (HeldThreads.Count = 0) or (GetTickCount64 - HeldSince < LongStep) then
    Exit;
  for var Id in RearmAddresses.Keys do
    SlowThreads.AddOrSetValue(Id, True);
  ReleaseHeld;
end;
{$ENDIF}

procedure Resume(AThreadId: Cardinal; AStatus: Cardinal);
begin
  { $FFFFFFFF: resumed already (a pause) }
  if AStatus = $FFFFFFFF then
    Exit;
  { Linux: the one that steps goes on alone as it is (GoOn of LinuxTarget) }
  {$IFDEF MSWINDOWS}
  HoldOthers;
  {$ENDIF}
  ContinueEvent(AThreadId, AStatus);
end;

var
  { data breakpoints (Delphi's): up to four addresses whose writes stop the program, in DR0..DR3 of every thread }
  WatchAddresses: array[0..3] of UInt64;
  WatchSizes: array[0..3] of Integer;
  WatchNames: array[0..3] of string;

procedure EnsureVariables; forward;

function InsideStatement(AAddress: UInt64): Boolean;
begin
  Result := False;
  UseSourcesOf(AAddress);
  EnsureVariables;
  var Start := Variables.RoutineStart(Variables.RoutineAt(AAddress));
  var FileName, BeginFile: string;
  var Line, BeginLine: Integer;
  if (Start = 0) or not LineAt(AAddress, FileName, Line) or not LineAt(Start, BeginFile, BeginLine) or
    (Line <> BeginLine) or not SameText(FileName, BeginFile) then
    Exit;
  { another line between the routine's start and here: the begin was left before }
  for var Row in Lines.Rows do
  begin
    var At := UInt64(Int64(Row.Address) + LoadOffset);
    if (At > Start) and (At < AAddress) and not Row.EndSequence and Row.IsStatement and (Row.Line <> BeginLine) then
      Exit(True);
  end;
end;

{ the debug registers of a thread as the watches say: DR0..3 the addresses, DR7 on for writes of their size }
procedure ApplyWatches(AThread: THandle);
begin
  var Context := ThreadContext(AThread);
  var Control: UInt64 := 0;
  for var Slot := 0 to 3 do
  begin
    case Slot of
      0: Context^.Dr0 := WatchAddresses[0];
      1: Context^.Dr1 := WatchAddresses[1];
      2: Context^.Dr2 := WatchAddresses[2];
      3: Context^.Dr3 := WatchAddresses[3];
    end;
    if WatchAddresses[Slot] = 0 then
      Continue;
    { local enable, R/W = 01 (writes), LEN: 1 -> 00, 2 -> 01, 8 -> 10, 4 -> 11 }
    var Length_: UInt64 := 3;
    case WatchSizes[Slot] of
      1: Length_ := 0;
      2: Length_ := 1;
      8: Length_ := 2;
    end;
    Control := Control or (UInt64(1) shl (Slot * 2)) or (UInt64(1) shl (16 + Slot * 4)) or (Length_ shl (18 + Slot * 4));
  end;
  Context^.Dr7 := Control;
  SetContext(AThread, Context);
end;

procedure ApplyWatchesEverywhere;
begin
  for var Thread in Threads.Values do
    ApplyWatches(Thread);
  ApplyWatches(MainThread);
end;

{ a frame's registers (0 the stopped one), and the sources of its code in use: unwound as the stack's frames are
  (EmitStack), so that the numbers are the same - an exception stops inside KernelBase, which keeps no frame pointer.
  Stopped on a routine's first instructions (push rbp; mov rbp, rsp not done yet) its frame is the one being made }
function FrameRegisters(AFrame: Integer; out ARegisters: TRegisters): Boolean;
begin
  Result := False;
  FillChar(ARegisters, SizeOf(ARegisters), 0);
  var Context := ThreadContext(ThreadOf(StopThread));
  var Rip := Context^.Rip;
  var Rsp := Context^.Rsp;
  var Rbp := Context^.Rbp;
  ARegisters[0] := Context^.Rax;
  ARegisters[1] := Context^.Rdx;
  ARegisters[2] := Context^.Rcx;
  ARegisters[3] := Context^.Rbx;
  ARegisters[4] := Context^.Rsi;
  ARegisters[5] := Context^.Rdi;
  ARegisters[8] := Context^.R8;
  ARegisters[9] := Context^.R9;
  ARegisters[17] := ThreadBlock(ThreadOf(StopThread));
  if AFrame = 0 then
  begin
    { on the first instructions the frame pointer is still the caller's }
    UseSourcesOf(Rip);
    EnsureVariables;
    var Start := Variables.RoutineStart(Variables.RoutineAt(Rip));
    if (Start <> 0) and (Rip = Start) and (ReadByte(Start) = $55) then
      Rbp := Rsp - 8
    else if (Start <> 0) and (Rip = Start + 1) and (ReadByte(Start) = $55) then
      Rbp := Rsp;
  end
  else
  begin
    var Unwound := UnwindRegisters(Context);
    for var Depth := 1 to AFrame do
    begin
      var Before := Unwound[4];
      var Address := if Depth = 1 then Rip else Rip - 1;
      if not UnwindFrame(Address, Unwound) or (Unwound[4] <= Before) then
        Exit;
      Rip := Address;
    end;
    ARegisters[3] := Unwound[3];
    ARegisters[4] := Unwound[6];
    ARegisters[5] := Unwound[7];
    Rsp := Unwound[4];
    Rbp := Unwound[5];
  end;
  ARegisters[6] := Rbp;
  ARegisters[7] := Rsp;
  { a return address is after its call: one byte back is in the calling line }
  ARegisters[16] := if AFrame = 0 then Rip else Rip - 1;
  UseSourcesOf(ARegisters[16]);
  EnsureVariables;
  Result := True;
end;

{ Delphi's Debug spawned processes (LUMIDBG_CHILDREN=1): the processes the program starts are debugged too. Each
  process has its own state - its handle, lines, breakpoints, threads, modules, variables, data breakpoints, a step
  under way; the one an event (or the stop) is of is swapped into the globals the rest of the debugger works with }
type
  TProcessState = class
    Id: Cardinal;
    Handle, MainThread: THandle;
    MainThreadId: Cardinal;
    Lines: TLineTable;
    LoadOffset: Int64;
    Breakpoints: TList<TBreakpoint>;
    Threads: TDictionary<Cardinal, THandle>;
    ModuleLines: TList<TLineTable>;
    ModuleOffsets: TList<Int64>;
    ModuleSizes: TList<UInt64>;
    ModuleInfos: TList<TDebugInfo>;
    ActiveModule: Integer;
    LoadedBases: TList<UInt64>;
    LoadedNames: TStringList;
    Variables: TDebugInfo;
    WatchAddresses: array[0..3] of UInt64;
    WatchSizes: array[0..3] of Integer;
    WatchNames: array[0..3] of string;
    StepThread: Cardinal;
    StepMode: TStepMode;
    StepLine: Integer;
    StepFile: string;
    StepFrame: UInt64;
    PauseAsked: Boolean;
    { the loader's breakpoint still to come (the first: the program is ready; a child's: its breakpoints set) }
    LoaderBreak: Boolean;
  end;

var
  FollowChildren: Boolean;
  { the program's first, then its children while they run }
  Processes: TList<TProcessState>;
  Current: TProcessState;
  { the source breakpoints asked for ("file|line" = the command): a child started gets them }
  RequestedBreaks: TStringList;

procedure SaveCurrent;
begin
  if Current = nil then
    Exit;
  { Lines and Variables of a state are the program's }
  Current.ActiveModule := ActiveModule;
  UseSources(-1);
  Current.Id := ProcessId;
  Current.Handle := Process;
  Current.MainThread := MainThread;
  Current.MainThreadId := MainThreadId;
  Current.Lines := Lines;
  Current.LoadOffset := LoadOffset;
  Current.Breakpoints := Breakpoints;
  Current.Threads := Threads;
  Current.ModuleLines := ModuleLines;
  Current.ModuleOffsets := ModuleOffsets;
  Current.ModuleSizes := ModuleSizes;
  Current.ModuleInfos := ModuleInfos;
  Current.LoadedBases := LoadedBases;
  Current.LoadedNames := LoadedNames;
  Current.Variables := Variables;
  for var Slot := 0 to 3 do
  begin
    Current.WatchAddresses[Slot] := WatchAddresses[Slot];
    Current.WatchSizes[Slot] := WatchSizes[Slot];
    Current.WatchNames[Slot] := WatchNames[Slot];
  end;
  Current.StepThread := StepThread;
  Current.StepMode := StepMode;
  Current.StepLine := StepLine;
  Current.StepFile := StepFile;
  Current.StepFrame := StepFrame;
  Current.PauseAsked := PauseAsked;
  UseSources(Current.ActiveModule);
end;

procedure LoadState(AState: TProcessState);
begin
  Current := AState;
  ActiveModule := -1;
  ProcessId := AState.Id;
  Process := AState.Handle;
  MainThread := AState.MainThread;
  MainThreadId := AState.MainThreadId;
  Lines := AState.Lines;
  LoadOffset := AState.LoadOffset;
  Breakpoints := AState.Breakpoints;
  Threads := AState.Threads;
  ModuleLines := AState.ModuleLines;
  ModuleOffsets := AState.ModuleOffsets;
  ModuleSizes := AState.ModuleSizes;
  ModuleInfos := AState.ModuleInfos;
  LoadedBases := AState.LoadedBases;
  LoadedNames := AState.LoadedNames;
  Variables := AState.Variables;
  for var Slot := 0 to 3 do
  begin
    WatchAddresses[Slot] := AState.WatchAddresses[Slot];
    WatchSizes[Slot] := AState.WatchSizes[Slot];
    WatchNames[Slot] := AState.WatchNames[Slot];
  end;
  StepThread := AState.StepThread;
  StepMode := AState.StepMode;
  StepLine := AState.StepLine;
  StepFile := AState.StepFile;
  StepFrame := AState.StepFrame;
  PauseAsked := AState.PauseAsked;
  UseSources(AState.ActiveModule);
end;

{ the globals: that process's (nothing when it is not one of them) }
procedure SwitchTo(AProcessId: Cardinal);
begin
  if Assigned(Current) and (Current.Id = AProcessId) then
    Exit;
  for var State in Processes do
    if State.Id = AProcessId then
    begin
      SaveCurrent;
      LoadState(State);
      Exit;
    end;
end;

{ a child process's state: empty, its own tables }
function NewProcessState(AProcessId: Cardinal): TProcessState;
begin
  Result := TProcessState.Create;
  Result.Id := AProcessId;
  Result.Lines := TLineTable.Create;
  Result.Breakpoints := TList<TBreakpoint>.Create;
  Result.Threads := TDictionary<Cardinal, THandle>.Create;
  Result.ModuleLines := TList<TLineTable>.Create;
  Result.ModuleOffsets := TList<Int64>.Create;
  Result.ModuleSizes := TList<UInt64>.Create;
  Result.ActiveModule := -1;
  Result.ModuleInfos := TList<TDebugInfo>.Create;
  Result.LoadedBases := TList<UInt64>.Create;
  Result.LoadedNames := TStringList.Create;
  Result.LoaderBreak := True;
end;

{ a breakpoint command's text as an object (nil: not one) }
function ParseCommand(const AText: string): TJSONObject;
begin
  Result := ParseJsonObject(AText);
end;

{ a source breakpoint asked for (the command's text), set quietly in the current process }
procedure SetAskedBreakpoint(const AAsked: string);
begin
  var Command := ParseCommand(AAsked);
  if Command = nil then
    Exit;
  try
    SetBreakpoint(Command.S['file'], Command.I['line'], Command.S['condition'], Command.I['passCount'],
      not (not Command.Contains('break') or Command.B['break']), Command.S['log'], Command.S['eval'], True);
  finally
    Command.Free;
  end;
end;

{ the source breakpoints asked for, set in the current process (a child just started, a module of its own code loaded) }
procedure ApplyRequestedBreaks;
begin
  for var Index := 0 to RequestedBreaks.Count - 1 do
    SetAskedBreakpoint(RequestedBreaks.ValueFromIndex[Index]);
end;

{ a breakpoint set (AAsked) or cleared (AFile and ALine) in the other processes; the current one back after }
procedure BreakpointElsewhere(const AAsked, AFile: string; ALine: Integer);
begin
  if Processes.Count < 2 then
    Exit;
  SaveCurrent;
  var Back := Current;
  for var State in Processes.ToArray do
    if State <> Back then
    begin
      LoadState(State);
      if AAsked <> '' then
        SetAskedBreakpoint(AAsked)
      else
        ClearBreakpoint(AFile, ALine);
      SaveCurrent;
    end;
  LoadState(Back);
end;

{ the program's end (or the debugger's): its children go on without the debugger, their breakpoints' bytes back }
procedure DetachChildren;
begin
  if Processes.Count < 2 then
    Exit;
  SaveCurrent;
  var Back := Current;
  for var State in Processes.ToArray do
    if State <> Processes[0] then
    begin
      LoadState(State);
      for var Breakpoint in Breakpoints do
      begin
        var Done: PtrUInt := 0;
        var Original := Breakpoint.Original;
        WriteProcessMemory(Process, Pointer(PtrUInt(Breakpoint.Address)), @Original, 1, Done);
      end;
      Breakpoints.Clear;
      EndSteps;
      DebugActiveProcessStop(State.Id);
      Emit(JsonObjectOf(['event', 'process', 'id', State.Id, 'state', 'detached']));
      Processes.Remove(State);
    end;
  LoadState(if Processes.IndexOf(Back) >= 0 then Back else Processes[0]);
end;

{ a child ended: told, its state gone, the program's the current one again }
procedure ChildEnded(ACode: Integer; AStatus: Cardinal);
begin
  Emit(JsonObjectOf(['event', 'process', 'id', ProcessId, 'state', 'exited', 'code', ACode]));
  Resume(StopThread, AStatus);
  { their numbers may be given out again }
  for var Id in Threads.Keys do
  begin
    HeldThreads.Remove(Id);
    RearmAddresses.Remove(Id);
    SlowThreads.Remove(Id);
    TrappedThreads.Remove(Id);
  end;
  Processes.Remove(Current);
  Current := nil;
  LoadState(Processes[0]);
end;

procedure EnsureVariables;
begin
  if Variables = nil then
  begin
    Variables := TDebugInfo.Create(Lines, @ReadMemory);
    Variables.Write := @WriteMemory;
    {$IFDEF LINUX}
    Variables.ThreadPlace := @PlaceInThread;
    {$ENDIF}
  end;
  Variables.LoadOffset := LoadOffset;
end;

{ the routine an address is in, its whole name: the program's, else a package's (its .dbg) }
function RoutineAtAny(AAddress: UInt64): string;
begin
  Result := '';
  try
    UseSourcesOf(AAddress);
    EnsureVariables;
    Result := Variables.QualifiedName(Variables.RoutineAt(AAddress));
    if Result <> '' then
      Exit;
    var FileName: string;
    var Line: Integer;
    for var Index := 0 to ModuleLines.Count - 1 do
      if ModuleLines[Index].LineOf(UInt64(Int64(AAddress) - ModuleOffsets[Index]), FileName, Line) then
      begin
        if ModuleInfos[Index] = nil then
          ModuleInfos[Index] := TDebugInfo.Create(ModuleLines[Index], @ReadMemory);
        ModuleInfos[Index].LoadOffset := ModuleOffsets[Index];
        Exit(ModuleInfos[Index].QualifiedName(ModuleInfos[Index].RoutineAt(AAddress)));
      end;
  except
    Result := '';
  end;
end;

{ the CPU view (Delphi's CPU window, without its disassembly yet): the stopped thread's registers, the code
  bytes at RIP and the stack's top quadwords - event cpu with registers, code (hex bytes) and stack }
procedure EmitCpu;
begin
  var Context := ThreadContext(ThreadOf(StopThread));
  var Registers := TJSONObject.Create;
  Registers.S['rax'] := IntToHex(Context^.Rax, 16);
  Registers.S['rbx'] := IntToHex(Context^.Rbx, 16);
  Registers.S['rcx'] := IntToHex(Context^.Rcx, 16);
  Registers.S['rdx'] := IntToHex(Context^.Rdx, 16);
  Registers.S['rsi'] := IntToHex(Context^.Rsi, 16);
  Registers.S['rdi'] := IntToHex(Context^.Rdi, 16);
  Registers.S['rbp'] := IntToHex(Context^.Rbp, 16);
  Registers.S['rsp'] := IntToHex(Context^.Rsp, 16);
  Registers.S['r8'] := IntToHex(Context^.R8, 16);
  Registers.S['r9'] := IntToHex(Context^.R9, 16);
  Registers.S['r10'] := IntToHex(Context^.R10, 16);
  Registers.S['r11'] := IntToHex(Context^.R11, 16);
  Registers.S['r12'] := IntToHex(Context^.R12, 16);
  Registers.S['r13'] := IntToHex(Context^.R13, 16);
  Registers.S['r14'] := IntToHex(Context^.R14, 16);
  Registers.S['r15'] := IntToHex(Context^.R15, 16);
  Registers.S['rip'] := IntToHex(Context^.Rip, 16);
  Registers.S['eflags'] := IntToHex(Context^.EFlags, 8);
  var Code := '';
  for var Index := 0 to 31 do
    Code := Code + IntToHex(ReadByte(Context^.Rip + UInt64(Index)), 2) + ' ';
  var Stack := TJSONArray.Create;
  for var Index := 0 to 15 do
    Stack.Add(IntToHex(Context^.Rsp + UInt64(Index * 8), 16) + ': ' + IntToHex(ReadQWord(Context^.Rsp + UInt64(Index * 8)), 16));
  Emit(JsonObjectOf(['event', 'cpu', 'registers', Registers, 'code', Trim(Code), 'stack', Stack]));
end;

{ a program frame's arguments, their values (shortened): nil when the frame is not the program's, or its
  registers are not that routine's }
function FrameArguments(ADepth: Integer; AAddress: UInt64): TJSONArray;
begin
  Result := nil;
  try
    EnsureVariables;
    var Routine := Variables.RoutineAt(AAddress);
    if Routine < 0 then
      Exit;
    var Registers: TRegisters;
    if not FrameRegisters(ADepth, Registers) or (Variables.RoutineAt(Registers[16]) <> Routine) then
      Exit;
    Result := TJSONArray.Create;
    for var Item in Variables.Locals(Registers[16], Registers) do
      if Item.IsArgument then
        Result.Add(JsonObjectOf(['name', Item.Name, 'value',
          if Length(Item.Value) > 60 then Copy(Item.Value, 1, 57) + '...' else Item.Value]));
  except
    FreeAndNil(Result);
  end;
end;

procedure EmitLocals(AFrame: Integer);
begin
  EnsureVariables;
  var Registers: TRegisters;
  var List := TJSONArray.Create;
  var Routine := '';
  if FrameRegisters(AFrame, Registers) then
  begin
    Routine := Variables.RoutineName(Variables.RoutineAt(Registers[16]));
    for var Item in Variables.Locals(Registers[16], Registers) do
      List.Add(JsonObjectOf(['name', Item.Name, 'type', Item.TypeName, 'value', Item.Value, 'expandable', Item.Expandable]));
  end;
  var Event := JsonObjectOf(['event', 'locals', 'frame', AFrame, 'routine', Routine]);
  Event.A['variables'] := List;
  Emit(Event);
end;

{ a value's members (a record's or object's fields, an array's elements): event members with items of name,
  expr (to evaluate or expand further), type, value and expandable }
procedure EmitMembers(const AExpression: string; AFrame: Integer; const AId: string);
begin
  EnsureVariables;
  var Registers: TRegisters;
  var Items: TArray<TVariable>;
  var Error := 'no frame';
  var Ok := FrameRegisters(AFrame, Registers) and Variables.Members(AExpression, Registers[16], Registers, Items, Error);
  var Event := JsonObjectOf(['event', 'members', 'expr', AExpression, 'id', AId, 'ok', Ok]);
  var List := TJSONArray.Create;
  for var Item in Items do
    List.Add(JsonObjectOf(['name', Item.Name, 'expr', Item.Expression, 'type', Item.TypeName, 'value', Item.Value,
      'expandable', Item.Expandable]));
  Event.A['items'] := List;
  if not Ok then
    Event.S['error'] := Error;
  Emit(Event);
end;

{ a breakpoint's actions that are not a stop: its message, its expression's value (the stopped thread's frame) }
procedure EmitBreakpointLog(const ABreakpoint: TBreakpoint);
begin
  var Event := JsonObjectOf(['event', 'log', 'file', ABreakpoint.File_, 'line', ABreakpoint.Line, 'text', ABreakpoint.LogText]);
  if ABreakpoint.EvalText <> '' then
  begin
    EnsureVariables;
    var Registers: TRegisters;
    var Item: TVariable;
    var Error := 'no frame';
    if FrameRegisters(0, Registers) and Variables.Evaluate(ABreakpoint.EvalText, Registers[16], Registers, Item, Error) then
      Event.S['value'] := ABreakpoint.EvalText + ' = ' + Item.Value
    else
      Event.S['value'] := ABreakpoint.EvalText + ': ' + Error;
  end;
  Emit(Event);
end;

function EvaluateCall(const AExpression: string; AFrame: Integer; const AId: string; out AItem: TVariable; out AError: string): Boolean;
  forward;

{ an expression with operators, over the frame's variables (and calls into the program, ACalls) }
function CalculateIn(const AExpression: string; AFrame: Integer; const AId: string; ACalls: Boolean;
  out AValue, ATypeName, AError: string): TCalculated;
begin
  Result := Calculate(AExpression,
    function(const AText: string; out AShown, AProblem: string): Boolean
    begin
      var Registers: TRegisters;
      var Item: TVariable;
      AProblem := 'no frame';
      Result := FrameRegisters(AFrame, Registers) and Variables.Evaluate(AText, Registers[16], Registers, Item, AProblem);
      if not Result and ACalls then
      begin
        var CallError: string;
        Result := EvaluateCall(AText, AFrame, AId, Item, CallError);
        if not Result and (CallError <> '') and not CallError.StartsWith('no routine') then
          AProblem := CallError;
      end;
      AShown := Item.Value;
    end, AValue, ATypeName, AError);
end;

{ ACalls: Evaluate's "allow function calls" - what is not a variable may be a call into the program (a tooltip
  never calls: it would run the program's code under the mouse) }
procedure EmitValue(const AExpression: string; AFrame: Integer; const AId: string; ACalls: Boolean = False);
begin
  EnsureVariables;
  var Registers: TRegisters;
  var Item: TVariable;
  var Error := 'no frame';
  var Ok := FrameRegisters(AFrame, Registers) and Variables.Evaluate(AExpression, Registers[16], Registers, Item, Error);
  { operators: calculated over the operands, each a variable or, when calls are allowed, a call }
  var Calculated := calcOperand;
  if not Ok and (Error <> 'no frame') then
  begin
    var Value, ValueType, CalculateError: string;
    Calculated := CalculateIn(AExpression, AFrame, AId, ACalls, Value, ValueType, CalculateError);
    if Calculated = calcDone then
    begin
      Ok := True;
      Item := Default(TVariable);
      Item.Value := Value;
      Item.TypeName := ValueType;
    end
    else if Calculated = calcFailed then
      Error := CalculateError;
  end;
  if not Ok and ACalls and (Calculated = calcOperand) then
  begin
    var CallError: string;
    Ok := EvaluateCall(AExpression, AFrame, AId, Item, CallError);
    { the call's error when it was one (the routine was found); else the variable's }
    if not Ok and (CallError <> '') and not CallError.StartsWith('no routine') then
      Error := CallError;
  end;
  var Event := JsonObjectOf(['event', 'value', 'expr', AExpression, 'id', AId, 'ok', Ok]);
  if Ok then
  begin
    Event.S['value'] := Item.Value;
    Event.S['type'] := Item.TypeName;
    Event.B['expandable'] := Item.Expandable;
  end
  else
    Event.S['error'] := Error;
  Emit(Event);
end;

{ a breakpoint's condition: an expression that is True. One that cannot be evaluated: it stops }
function ConditionHolds(const ACondition: string): Boolean;
begin
  Result := True;
  EnsureVariables;
  var Registers: TRegisters;
  if not FrameRegisters(0, Registers) then
    Exit;
  var Item: TVariable;
  var Error: string;
  if Variables.Evaluate(ACondition, Registers[16], Registers, Item, Error) then
    Exit(SameText(Item.Value, 'True'));
  var Value, ValueType: string;
  if CalculateIn(ACondition, 0, '', False, Value, ValueType, Error) = calcDone then
    Result := SameText(Value, 'True');
end;

{$IFDEF MSWINDOWS}
{ the IDE's heap snapshot while the program stands: the RTL's snapshot thread (named lumi-heap) alone run until it
  answers, every other thread suspended, then the program stopped again (a break-in) as it was. Stopped by a pause
  it runs already: only asked. }
procedure TakeHeapSnapshot(const AId: string);
begin
  var Error := '';
  { the snapshot's thread is not to be held }
  ReleaseHeld;
  var Request := OpenEvent(EVENT_MODIFY_STATE, False, PChar('Local\lumi-heap-' + IntToStr(ProcessId)));
  var Done := OpenEvent(SYNCHRONIZE, False, PChar('Local\lumi-heap-done-' + IntToStr(ProcessId)));
  try
    if (Request = 0) or (Done = 0) then
      Error := 'no snapshots (the leak report is off)'
    else if ResumeStatus = $FFFFFFFF then
    begin
      SetEvent(Request);
      if WaitForSingleObject(Done, 10000) <> WAIT_OBJECT_0 then
        Error := 'no answer';
    end
    else
    begin
      var Suspended: TArray<THandle> := nil;
      var Watcher := False;
      for var Pair in Threads do
      begin
        var Description: PWideChar := nil;
        if Succeeded(GetThreadDescription(Pair.Value, Description)) and (Description <> nil) then
        begin
          var Named := string(Description) = 'lumi-heap';
          LocalFree(HLOCAL(Description));
          if Named then
          begin
            Watcher := True;
            Continue;
          end;
        end;
        if SuspendThread(Pair.Value) <> Cardinal(-1) then
          Suspended := Suspended + [Pair.Value];
      end;
      if not Watcher then
        Error := 'no snapshot thread'
      else
      begin
        SetEvent(Request);
        { the stop's own event goes on as "continue" would have taken it; the program's other threads stay still }
        ContinueEvent(StopThread, ResumeStatus);
        var Answered := False;
        var BrokeIn := False;
        var Until_ := GetTickCount64 + 10000;
        var Event: TDebugEvent;
        while not BrokeIn and (GetTickCount64 < Until_ + 5000) do
        begin
          if not Answered and (WaitForSingleObject(Done, 0) = WAIT_OBJECT_0) then
          begin
            Answered := True;
            DebugBreakProcess(Process);
          end
          else if not Answered and (GetTickCount64 >= Until_) then
          begin
            Answered := True;
            Error := 'no answer';
            DebugBreakProcess(Process);
          end;
          if not WaitForDebugEvent(Event, 20) then
            Continue;
          var Status: Cardinal := DBG_CONTINUE;
          case Event.dwDebugEventCode of
            CREATE_THREAD_DEBUG_EVENT:
              Threads.AddOrSetValue(Event.dwThreadId, Event.CreateThread.hThread);
            EXIT_THREAD_DEBUG_EVENT:
              Threads.Remove(Event.dwThreadId);
            LOAD_DLL_DEBUG_EVENT:
              if Event.LoadDll.hFile <> 0 then
                CloseHandle(Event.LoadDll.hFile);
            EXCEPTION_DEBUG_EVENT:
              if Answered and (Event.Exception.ExceptionRecord.ExceptionCode = EXCEPTION_BREAKPOINT) then
                BrokeIn := True
              else
                Status := DBG_EXCEPTION_NOT_HANDLED;
          end;
          { the break-in's event is the stop now: "continue" and the steps go on from it }
          PendingProcess := Event.dwProcessId;
          PendingThread := Event.dwThreadId;
          if not BrokeIn then
            ContinueDebugEvent(Event.dwProcessId, Event.dwThreadId, Status);
        end;
        ResumeStatus := DBG_CONTINUE;
        if not BrokeIn then
          Error := 'the program did not stop again';
      end;
      for var Thread in Suspended do
        ResumeThread(Thread);
    end;
  finally
    if Request <> 0 then
      CloseHandle(Request);
    if Done <> 0 then
      CloseHandle(Done);
  end;
  if Error = '' then
    Emit(JsonObjectOf(['event', 'heap', 'id', AId, 'ok', True]))
  else
    Emit(JsonObjectOf(['event', 'heap', 'id', AId, 'ok', False, 'error', Error]));
end;
{$ELSE}
{ the RTL's snapshot thread answers through Windows' named events: none here }
procedure TakeHeapSnapshot(const AId: string);
begin
  Emit(JsonObjectOf(['event', 'heap', 'id', AId, 'ok', False, 'error', 'no heap snapshots of a program for Linux']));
end;
{$ENDIF}

{ a routine of the stopped program called on its stopped thread (Delphi's Evaluate with function calls): the
  thread's registers kept, the call made on a frame below its stack (Win64: arguments in RCX RDX R8 R9 then on
  the stack above 32 bytes of shadow space, the stack 16-aligned at the call; Linux: in RDI RSI RDX RCX R8 R9 and
  XMM0..7, each kind counted by itself, then on the stack; APairs: this argument and the next are the halves of one), returning to an int3 on a page of
  its own; the breakpoints are out and the other threads still meanwhile, then everything as it was. Not at an
  exception's stop (that event cannot be delivered again after) }
var
  { a call past its time limit goes on when the program runs: back at its landing, the thread's registers as
    they were at the stop (a thread taken out of a wait half way could leave a lock wrong) }
  LateThread: Cardinal;
  LateLanding: UInt64;
  LateContext: TContext;
  LateId: string;
  { the last call's answer beside RAX and XMM0: a record of up to 16 bytes comes in two registers on Linux }
  AnswerRdx, AnswerXmm1: UInt64;
  { the program ended in a call: its end is told after the call's answer }
  HasEndedInCall: Boolean;
  EndedCode: Integer;

function CallInProgram(const AId: string; AAddress: UInt64; const AArguments: TArray<UInt64>; ATimeout: Cardinal;
  out ARax: UInt64; out AXmm0: Double; out AError: string; const AFloats: TArray<Boolean> = nil;
  const APairs: TArray<Boolean> = nil): Boolean;
begin
  Result := False;
  ARax := 0;
  AXmm0 := 0;
  AError := '';
  if not Stopped then
  begin
    AError := 'running';
    Exit;
  end;
  if ResumeStatus <> DBG_CONTINUE then
  begin
    AError := 'stopped at an exception or a pause: calls are made at a breakpoint or a step';
    Exit;
  end;
  if (LateLanding <> 0) and (LateThread = StopThread) then
  begin
    AError := 'the thread is still in an earlier call (it ends when the program runs)';
    Exit;
  end;

  var Thread := ThreadOf(StopThread);
  var Saved := ThreadContext(Thread)^;
  var Landing := UInt64(PtrUInt(VirtualAllocEx(Process, nil, 4096, MEM_COMMIT or MEM_RESERVE, PAGE_EXECUTE_READWRITE)));
  if Landing = 0 then
  begin
    AError := 'no page for the return';
    Exit;
  end;
  WriteByte(Landing, $CC);

  { the call's frame: well below the stopped one; the stack's arguments after the shadow space }
  var Base := (Saved.Rsp - 2048) and not UInt64(15);
  {$IFDEF MSWINDOWS}
  for var Index := 4 to High(AArguments) do
    WriteMemory(Base + 32 + UInt64(8 * (Index - 4)), @AArguments[Index], 8);
  {$ENDIF}
  var Top := Base - 8;
  WriteMemory(Top, @Landing, 8);
  var Call := ThreadContext(Thread);
  Call^.Rip := AAddress;
  Call^.Rsp := Top;
  Call^.Rax := 0;
  {$IFDEF MSWINDOWS}
  { the first four by their place: an integer register, or a real's XMM register (AFloats) }
  for var Index := 0 to Min(3, High(AArguments)) do
    if (Index < Length(AFloats)) and AFloats[Index] then
    begin
      { the register's low 8 bytes (a Single uses its low 4) }
      var Register := Call^.Xmm0;
      Register.Low := AArguments[Index];
      Register.High := 0;
      case Index of
        0: Call^.Xmm0 := Register;
        1: Call^.Xmm1 := Register;
        2: Call^.Xmm2 := Register;
        3: Call^.Xmm3 := Register;
      end;
    end
    else
      case Index of
        0: Call^.Rcx := AArguments[0];
        1: Call^.Rdx := AArguments[1];
        2: Call^.R8 := AArguments[2];
        3: Call^.R9 := AArguments[3];
      end;
  {$ELSE}
  { not the system call it may have been stopped in again }
  Call^.OrigRax := High(UInt64);
  var Whole := 0;
  var Reals := 0;
  var Above := 0;
  var Place := 0;
  while Place <= High(AArguments) do
  begin
    { an argument in halves is in registers whole, or on the stack }
    var Count := if (Place < Length(APairs)) and APairs[Place] then 2 else 1;
    var NeedsReals := 0;
    for var I := Place to Place + Count - 1 do
      if (I < Length(AFloats)) and AFloats[I] then
        Inc(NeedsReals);
    var IsAbove := (Reals + NeedsReals > 8) or (Whole + Count - NeedsReals > 6);
    for var I := Place to Place + Count - 1 do
      if IsAbove then
      begin
        WriteMemory(Base + UInt64(8 * Above), @AArguments[I], 8);
        Inc(Above);
      end
      else if (I < Length(AFloats)) and AFloats[I] then
      begin
        var Register: TM128;
        Register.Low := AArguments[I];
        Register.High := 0;
        case Reals of
          0: Call^.Xmm0 := Register;
          1: Call^.Xmm1 := Register;
          2: Call^.Xmm2 := Register;
          3: Call^.Xmm3 := Register;
          4: Call^.Xmm4 := Register;
          5: Call^.Xmm5 := Register;
          6: Call^.Xmm6 := Register;
          7: Call^.Xmm7 := Register;
        end;
        Inc(Reals);
      end
      else
      begin
        case Whole of
          0: Call^.Rdi := AArguments[I];
          1: Call^.Rsi := AArguments[I];
          2: Call^.Rdx := AArguments[I];
          3: Call^.Rcx := AArguments[I];
          4: Call^.R8 := AArguments[I];
          5: Call^.R9 := AArguments[I];
        end;
        Inc(Whole);
      end;
    Inc(Place, Count);
  end;
  Call^.Rax := UInt64(Reals);
  {$ENDIF}
  { no single step, no data breakpoints, the direction flag clear (the ABI's) }
  Call^.EFlags := Call^.EFlags and not Cardinal($500);
  Call^.Dr7 := 0;
  SetContext(Thread, Call);

  { the breakpoints out (those armed now: one re-armed after a step holds its own byte already) }
  var Lifted: TArray<UInt64> := nil;
  for var Breakpoint in Breakpoints do
    if ReadByte(Breakpoint.Address) = $CC then
    begin
      WriteByte(Breakpoint.Address, Breakpoint.Original);
      Lifted := Lifted + [Breakpoint.Address];
    end;
  { its own hold of the others }
  ReleaseHeld;
  var Suspended: TArray<THandle> := nil;
  for var Pair in Threads do
    if (Pair.Key <> StopThread) and (SuspendThread(Pair.Value) <> Cardinal(-1)) then
      Suspended := Suspended + [Pair.Value];

  ContinueEvent(StopThread, DBG_CONTINUE);
  var Done := False;
  var TimedOut := False;
  var Ended := False;
  var Until_ := GetTickCount64 + ATimeout;
  var Event: TDebugEvent;
  while not Done do
  begin
    if not TimedOut and (GetTickCount64 >= Until_) then
    begin
      { no answer: the thread held, the program stopped again by a break-in }
      TimedOut := True;
      SuspendThread(Thread);
      DebugBreakProcess(Process);
      Until_ := GetTickCount64 + 5000;
    end
    else if TimedOut and (GetTickCount64 >= Until_) then
    begin
      AError := 'the program did not stop again';
      Break;
    end;
    if not WaitForDebugEvent(Event, 20) then
      Continue;
    PendingProcess := Event.dwProcessId;
    PendingThread := Event.dwThreadId;
    var Status: Cardinal := DBG_CONTINUE;
    case Event.dwDebugEventCode of
      CREATE_THREAD_DEBUG_EVENT:
        Threads.AddOrSetValue(Event.dwThreadId, Event.CreateThread.hThread);
      EXIT_THREAD_DEBUG_EVENT:
        Threads.Remove(Event.dwThreadId);
      {$IFDEF MSWINDOWS}
      LOAD_DLL_DEBUG_EVENT:
        if Event.LoadDll.hFile <> 0 then
          CloseHandle(Event.LoadDll.hFile);
      {$ELSE}
      LOAD_DLL_DEBUG_EVENT:
        AddLoaded(UInt64(PtrUInt(Event.LoadDll.lpBaseOfDll)), Event.Path);
      {$ENDIF}
      EXIT_PROCESS_DEBUG_EVENT:
        begin
          AError := 'the program ended';
          Ended := True;
          HasEndedInCall := True;
          EndedCode := Integer(Event.ExitProcess.dwExitCode);
          { this event is the one to go on from }
          PendingProcess := Event.dwProcessId;
          PendingThread := Event.dwThreadId;
          Done := True;
        end;
      EXCEPTION_DEBUG_EVENT:
        begin
          var Code := Event.Exception.ExceptionRecord.ExceptionCode;
          var Address := UInt64(PtrUInt(Event.Exception.ExceptionRecord.ExceptionAddress));
          if TimedOut and (Code = EXCEPTION_BREAKPOINT) and (Address <> Landing) then
          begin
            AError := Format('no answer in %d ms (the call ends when the program runs)', [ATimeout]);
            Done := True;
          end
          else if (Event.dwThreadId = StopThread) and (Code = EXCEPTION_BREAKPOINT) and (Address = Landing) then
          begin
            var Answer := ThreadContext(Thread);
            ARax := Answer^.Rax;
            Move(Answer^.Xmm0, AXmm0, SizeOf(Double));
            AnswerRdx := Answer^.Rdx;
            Move(Answer^.Xmm1, AnswerXmm1, 8);
            Result := True;
            Done := True;
          end
          else if Event.dwThreadId = StopThread then
          begin
            { the call failed: what was raised }
            var ClassName_, Message_: string;
            if LanguageException(Event.Exception.ExceptionRecord, ClassName_, Message_) then
              AError := Format('%s: %s', [ClassName_, Message_])
            else
              AError := Format('exception $%x at $%x', [Code, Address]);
            Done := True;
          end
          { another thread's, on its way when the call began: a breakpoint it runs into again after, a step over one }
          else if (Code = EXCEPTION_BREAKPOINT) and (BreakpointAt(Address) >= 0) then
          begin
            var Other := ThreadOf(Event.dwThreadId);
            var Its := ThreadContext(Other);
            Its^.Rip := Address;
            SetContext(Other, Its);
          end
          else if (Code = EXCEPTION_SINGLE_STEP) and TrappedThreads.ContainsKey(Event.dwThreadId) then
          begin
            TrappedThreads.Remove(Event.dwThreadId);
            var Passed: UInt64;
            if RearmAddresses.TryGetValue(Event.dwThreadId, Passed) then
            begin
              RearmAddresses.Remove(Event.dwThreadId);
              SlowThreads.Remove(Event.dwThreadId);
              if (BreakpointAt(Passed) >= 0) and not IsSteppedOver(Passed) then
                Lifted := Lifted + [Passed];
            end;
          end
          else
            Status := DBG_EXCEPTION_NOT_HANDLED;
        end;
    end;
    if not Done then
      ContinueDebugEvent(Event.dwProcessId, Event.dwThreadId, Status);
  end;

  { as it was: the thread's registers, the breakpoints, the other threads; the event of now is the stop. A call
    past its time limit is left to end: its registers when it lands }
  if not Ended then
  begin
    if TimedOut then
    begin
      LateThread := StopThread;
      LateLanding := Landing;
      LateContext := Saved;
      LateId := AId;
      ResumeThread(Thread);
    end
    else
    begin
      var Back := ThreadContext(Thread);
      Back^ := Saved;
      Back^.ContextFlags := CONTEXT_FULL or CONTEXT_DEBUG_REGISTERS;
      SetContext(Thread, Back);
      VirtualFreeEx(Process, Pointer(PtrUInt(Landing)), 0, MEM_RELEASE);
    end;
    for var Address in Lifted do
      WriteByte(Address, $CC);
  end;
  for var Held in Suspended do
    ResumeThread(Held);
  ResumeStatus := DBG_CONTINUE;
end;

{ an argument of the call command: a number or $hex (strings are not yet) }
function CallArgument(const AText: string; out AValue: UInt64): Boolean;
begin
  var Value: Int64;
  Result := TryStrToInt64(AText, Value);
  AValue := UInt64(Value);
end;

var
  { memory of the program for the evaluator's calls: their strings and result slots. Never given back: a callee
    may keep a string it was given (a constant one: its reference count -1) }
  ArenaProcess: Cardinal;
  ArenaNext, ArenaEnd: UInt64;

function ArenaTake(ASize: Integer): UInt64;
begin
  Result := 0;
  var Size := (UInt64(ASize) + 15) and not UInt64(15);
  if (ArenaProcess <> ProcessId) or (ArenaNext + Size > ArenaEnd) then
  begin
    var Block := Max(UInt64(65536), Size);
    var Base := UInt64(PtrUInt(VirtualAllocEx(Process, nil, Block, MEM_COMMIT or MEM_RESERVE, PAGE_READWRITE)));
    if Base = 0 then
      Exit;
    ArenaProcess := ProcessId;
    ArenaNext := Base;
    ArenaEnd := Base + Block;
  end;
  Result := ArenaNext;
  Inc(ArenaNext, Size);
end;

{ a constant string in the program (its reference count -1, as a literal's): its characters' address }
function ProgramText(const AText: string; ACharSize: Integer): UInt64;
begin
  Result := 0;
  var Bytes: TBytes;
  if ACharSize = 1 then
    Bytes := TEncoding.UTF8.GetBytes(AText)
  else
    Bytes := TEncoding.Unicode.GetBytes(AText);
  var Count := Length(Bytes) div ACharSize;
  { the header: code page, element size, (padding), reference count, length }
  var Header: array[0..23] of Byte;
  FillChar(Header, SizeOf(Header), 0);
  PWord(@Header[0])^ := if ACharSize = 1 then 65001 else 1200;
  PWord(@Header[2])^ := ACharSize;
  PInt64(@Header[8])^ := -1;
  PInt64(@Header[16])^ := Count;
  var At := ArenaTake(24 + Length(Bytes) + 2);
  if (At = 0) or not WriteMemory(At, @Header[0], 24) or ((Length(Bytes) > 0) and not WriteMemory(At + 24, @Bytes[0], Length(Bytes))) then
    Exit;
  var Ending: Word := 0;
  WriteMemory(At + 24 + UInt64(Length(Bytes)), @Ending, 2);
  Result := At + 24;
end;

{ Evaluate with function calls: the call an expression asks for, made in the program; its result as Evaluate shows
  values (written to a slot of the program's and read as its type) }
function EvaluateCall(const AExpression: string; AFrame: Integer; const AId: string; out AItem: TVariable; out AError: string): Boolean;
begin
  Result := False;
  AItem := Default(TVariable);
  AItem.Name := AExpression;
  AItem.Expression := AExpression;
  var Registers: TRegisters;
  if not FrameRegisters(AFrame, Registers) then
  begin
    AError := 'no frame';
    Exit;
  end;
  var Plan: TCallPlan;
  if not Variables.PlanCall(AExpression, Registers[16], Registers, Plan, AError) then
    Exit;
  var Slot := ArenaTake(Max(16, Plan.ResultSize));
  if Slot = 0 then
  begin
    AError := 'no memory in the program';
    Exit;
  end;
  var Zero: TBytes;
  SetLength(Zero, Max(16, Plan.ResultSize));
  WriteMemory(Slot, @Zero[0], Length(Zero));
  var Arguments: TArray<UInt64> := nil;
  var Floats: TArray<Boolean> := nil;
  var Pairs: TArray<Boolean> := nil;
  for var Index := 0 to High(Plan.Arguments) do
  begin
    { the hidden result's pointer: after Self in a method, first otherwise }
    if (Plan.ResultKind = rkHidden) and (Index = Ord(Plan.HasSelf)) then
    begin
      Arguments := Arguments + [Slot];
      Floats := Floats + [False];
      Pairs := Pairs + [False];
    end;
    var Argument := Plan.Arguments[Index];
    Floats := Floats + [Argument.IsFloat];
    Pairs := Pairs + [Argument.IsPair];
    if Argument.IsPair then
    begin
      Arguments := Arguments + [Argument.Value, Argument.Second];
      Floats := Floats + [Argument.SecondIsFloat];
      Pairs := Pairs + [False];
      Continue;
    end;
    if Argument.IsBytes then
    begin
      { a value for a parameter passed by reference: made in the program, its address }
      var Made := ArenaTake(Length(Argument.Bytes));
      if (Made = 0) or not WriteMemory(Made, @Argument.Bytes[0], Length(Argument.Bytes)) then
      begin
        AError := 'no memory in the program';
        Exit;
      end;
      Arguments := Arguments + [Made];
      Continue;
    end;
    if Argument.IsText then
    begin
      var Made := ProgramText(Argument.Text, Argument.CharSize);
      if (Made = 0) and (Argument.Text <> '') then
      begin
        AError := 'no memory in the program';
        Exit;
      end;
      Arguments := Arguments + [if Argument.Text = '' then UInt64(0) else Made];
    end
    else
      Arguments := Arguments + [Argument.Value];
  end;
  if (Plan.ResultKind = rkHidden) and (Length(Plan.Arguments) = Ord(Plan.HasSelf)) then
  begin
    Arguments := Arguments + [Slot];
    Floats := Floats + [False];
  end;
  var Rax: UInt64;
  var Xmm0: Double;
  if not CallInProgram(AId, Plan.Address, Arguments, 5000, Rax, Xmm0, AError, Floats, Pairs) then
    Exit;
  case Plan.ResultKind of
    rkRegister:
      WriteMemory(Slot, @Rax, 8);
    rkFloat:
      WriteMemory(Slot, @Xmm0, 8);
    rkHalves:
      begin
        { each half from the next register of its kind }
        var Halves: array[0..1] of UInt64;
        Move(Xmm0, Halves[0], 8);
        Halves[1] := if Plan.HalfIsFloat[0] then AnswerXmm1 else Halves[0];
        if not Plan.HalfIsFloat[0] then
          Halves[0] := Rax;
        if not Plan.HalfIsFloat[1] then
          Halves[1] := if Plan.HalfIsFloat[0] then Rax else AnswerRdx;
        WriteMemory(Slot, @Halves, 16);
      end;
  end;
  if Plan.ResultKind = rkNone then
    AItem.Value := '(no value)'
  else
  begin
    AItem.Value := Variables.ValueAt(Plan.ResultType, Slot);
    AItem.TypeName := Variables.TypeName(Plan.ResultType);
  end;
  Result := True;
end;

procedure HandleCommands;
begin
  var Command := NextCommand;
  while Assigned(Command) do
  try
    var Name := Command.S['cmd'];
    if Name = 'break' then
    begin
      SetBreakpoint(Command.S['file'], Command.I['line'], Command.S['condition'], Command.I['passCount'],
        not (not Command.Contains('break') or Command.B['break']), Command.S['log'], Command.S['eval']);
      { kept for what comes later: a child process, a module }
      var Asked := Command.ToJSON;
      RequestedBreaks.Values[LowerCase(ExtractFileName(Command.S['file'])) + '|' + IntToStr(Command.I['line'])] := Asked;
      if FollowChildren then
        BreakpointElsewhere(Asked, '', 0);
    end
    else if (Name = 'breakAddress') or (Name = 'clearAddress') then
    begin
      var Address: UInt64;
      if not TryStrToUInt64(Command.S['address'], Address) or (Address = 0) then
        EmitError(Name + ': an address ("$..." or decimal)')
      else if Name = 'breakAddress' then
        SetAddressBreakpoint(Address, Command.S['condition'], Command.I['passCount'],
          not (not Command.Contains('break') or Command.B['break']), Command.S['log'], Command.S['eval'])
      else
        ClearAddressBreakpoint(Address);
    end
    else if Name = 'set' then
    begin
      { a new value; the answer as for eval (the value read back) }
      if Stopped then
      begin
        EnsureVariables;
        var Registers: TRegisters;
        var Error := 'no frame';
        var Frame := Command.I['frame'];
        if FrameRegisters(Frame, Registers) and Variables.Assign(Command.S['expr'], Command.S['value'], Registers[16], Registers,
          Error) then
          EmitValue(Command.S['expr'], Frame, Command.S['id'])
        else
          Emit(JsonObjectOf(['event', 'value', 'expr', Command.S['expr'], 'id', Command.S['id'], 'ok', False,
            'error', Error]));
      end;
    end
    else if Name = 'modulebreak' then
    begin
      var Module := ExtractFileName(Command.S['name']);
      var Kept: TArray<string> := nil;
      for var Item in ModuleBreaks do
        if not SameText(Item, Module) then
          Kept := Kept + [Item];
      if (not Command.Contains('on') or Command.B['on']) and (Module <> '') then
        Kept := Kept + [Module];
      ModuleBreaks := Kept;
      Emit(JsonObjectOf(['event', 'modulebreak', 'name', Module, 'on', (not Command.Contains('on') or Command.B['on'])]));
    end
    else if Name = 'watch' then
    begin
      { a data breakpoint on an expression's address (its type's size: 1, 2, 4 or 8); "clear": true takes it off }
      if Stopped then
      begin
        EnsureVariables;
        var Registers: TRegisters;
        var Expression := Command.S['expr'];
        var Error := 'no frame';
        var At: UInt64;
        var Kind: Integer;
        var Located := FrameRegisters(Command.I['frame'], Registers) and
          Variables.Locate(Expression, Registers[16], Registers, At, Kind, Error);
        var Slot := -1;
        if Located then
          for var Index := 3 downto 0 do
            if (WatchAddresses[Index] = 0) or (WatchAddresses[Index] = At) then
              Slot := Index;
        if Command.B['clear'] then
        begin
          for var Index := 0 to 3 do
            if SameText(WatchNames[Index], Expression) then
            begin
              WatchAddresses[Index] := 0;
              WatchNames[Index] := '';
            end;
          ApplyWatchesEverywhere;
          Emit(JsonObjectOf(['event', 'watch', 'expr', Expression, 'cleared', True]));
        end
        else if Slot < 0 then
          Emit(JsonObjectOf(['event', 'watch', 'expr', Expression, 'ok', False, 'error', if Located then 'four already' else Error]))
        else
        begin
          WatchAddresses[Slot] := At;
          WatchSizes[Slot] := Variables.SizeOf_(Kind);
          WatchNames[Slot] := Expression;
          ApplyWatchesEverywhere;
          Emit(JsonObjectOf(['event', 'watch', 'expr', Expression, 'ok', True, 'address', '$' + IntToHex(At, 16),
            'size', WatchSizes[Slot]]));
        end;
      end;
    end
    else if ((Name = 'out') or (Name = 'runto') or (Name = 'next') or (Name = 'step') or (Name = 'nextline')) and Stopped and
      (LateLanding <> 0) and (LateThread = StopThread) then
      { its registers are the call's until it ends: a step would go through the call }
      EmitError('the thread is still in an earlier call: run the program to let it end')
    else if Name = 'out' then
    begin
      { until the routine returns: a stopping temporary breakpoint on its return address }
      if Stopped then
      begin
        EnsureVariables;
        var Registers: TRegisters;
        if FrameRegisters(1, Registers) and (Registers[16] <> 0) then
        begin
          var At := Registers[16] + 1;
          if BreakpointAt(At) < 0 then
          begin
            Arm(At, '', 0, True);
            var Index := BreakpointAt(At);
            var Breakpoint := Breakpoints[Index];
            Breakpoint.RunTo := True;
            Breakpoints[Index] := Breakpoint;
          end;
          Stopped := False;
          StepMode := smNone;
          Resume(StopThread, ResumeStatus);
          ResumeStatus := DBG_CONTINUE;
        end
        else
          EmitError('no caller');
      end;
    end
    else if Name = 'runto' then
    begin
      if Stopped then
      begin
        if RunTo(Command.S['file'], Command.I['line']) then
        begin
          Stopped := False;
          StepMode := smNone;
          Resume(StopThread, ResumeStatus);
          ResumeStatus := DBG_CONTINUE;
        end
        else
          EmitError('no code on that line');
      end;
    end
    else if Name = 'clear' then
    begin
      var Cleared := Command.S['file'];
      var ClearedLine: Integer := Command.I['line'];
      ClearBreakpoint(Cleared, ClearedLine);
      RequestedBreaks.Values[LowerCase(ExtractFileName(Cleared)) + '|' + IntToStr(ClearedLine)] := '';
      if FollowChildren then
        BreakpointElsewhere('', Cleared, ClearedLine);
    end
    else if Name = 'stack' then
    begin
      if Stopped then EmitStack;
    end
    else if Name = 'thread' then
    begin
      { another thread made the current one: the stack, the locals and the values are its }
      var Wanted := Cardinal(Command.L['id']);
      if Stopped and Threads.ContainsKey(Wanted) then
      begin
        StopThread := Wanted;
        Emit(JsonObjectOf(['event', 'current', 'thread', Wanted]));
      end
      else
        EmitError('no such thread ' + IntToStr(Wanted));
    end
    else if Name = 'cpu' then
    begin
      if Stopped then EmitCpu;
    end
    else if Name = 'continue' then
    begin
      if Stopped then
      begin
        Stopped := False;
        StepMode := smNone;
        Resume(StopThread, ResumeStatus);
        ResumeStatus := DBG_CONTINUE;
      end;
    end
    else if Name = 'nextline' then
    begin
      if Stopped then
      begin
        if RunToAnyLine(Command.S['folder'], ThreadContext(ThreadOf(StopThread))^.Rip) then
        begin
          Stopped := False;
          StepMode := smNone;
          Resume(StopThread, ResumeStatus);
          ResumeStatus := DBG_CONTINUE;
        end
        else
          EmitError('no line of the project to stop at');
      end;
    end
    else if (Name = 'next') or (Name = 'step') then
    begin
      if Stopped then
      begin
        StartStep(if Name = 'next' then smOver else smInto);
        Resume(StopThread, ResumeStatus);
        ResumeStatus := DBG_CONTINUE;
      end;
    end
    else if Name = 'locals' then
    begin
      if Stopped then EmitLocals(Command.I['frame']);
    end
    else if Name = 'members' then
    begin
      if Stopped then
        EmitMembers(Command.S['expr'], Command.I['frame'], Command.S['id'])
      else
        Emit(JsonObjectOf(['event', 'members', 'expr', Command.S['expr'], 'id', Command.S['id'], 'ok', False,
          'error', 'running']));
    end
    else if Name = 'heap' then
    begin
      if Stopped then
        TakeHeapSnapshot(Command.S['id'])
      else
        Emit(JsonObjectOf(['event', 'heap', 'id', Command.S['id'], 'ok', False, 'error', 'running']));
    end
    else if Name = 'eval' then
    begin
      if Stopped then
        EmitValue(Command.S['expr'], Command.I['frame'], Command.S['id'], Command.B['calls'])
      else
        Emit(JsonObjectOf(['event', 'value', 'expr', Command.S['expr'], 'id', Command.S['id'], 'ok', False,
          'error', 'running']));
    end
    else if Name = 'call' then
    begin
      { a routine of the program called (by name or address) on the stopped thread; its RAX and XMM0 }
      var Answer := JsonObjectOf(['event', 'call', 'id', Command.S['id']]);
      var Error := '';
      var Address: UInt64 := 0;
      var Routine := Command.S['routine'];
      if Routine <> '' then
      begin
        EnsureVariables;
        var Found := Variables.FindRoutine(Routine);
        if Found < 0 then
          Error := 'no routine ' + Routine
        else
        begin
          Address := Variables.RoutineStart(Found);
          Answer.S['routine'] := Variables.QualifiedName(Found);
        end;
      end
      else if not CallArgument(Command.S['address'], Address) or (Address = 0) then
        Error := 'routine or address';
      var Arguments: TArray<UInt64> := nil;
      if (Error = '') and Command.Contains('args') then
        for var Index := 0 to Command.A['args'].Count - 1 do
        begin
          var Value: UInt64;
          if not CallArgument(Command.A['args'].Items[Index].Value, Value) then
            Error := 'argument ' + IntToStr(Index + 1) + ': a number'
          else
            Arguments := Arguments + [Value];
        end;
      var Rax: UInt64 := 0;
      var Xmm0: Double := 0;
      var Timeout := if Command.Contains('timeout') then Cardinal(Command.I['timeout']) else 5000;
      if (Error = '') and CallInProgram(Command.S['id'], Address, Arguments, Timeout, Rax, Xmm0, Error) then
      begin
        Answer.B['ok'] := True;
        Answer.S['result'] := IntToStr(Int64(Rax));
        Answer.S['rax'] := '$' + IntToHex(Rax, 16);
        Answer.S['xmm0'] := FloatToStr(Xmm0, TFormatSettings.Invariant);
      end
      else
      begin
        Answer.B['ok'] := False;
        Answer.S['error'] := Error;
      end;
      Emit(Answer);
    end
    else if Name = 'pause' then
    begin
      if not Stopped and (Processes.Count > 0) then
        SwitchTo(Processes[0].Id);
      if not Stopped and (Process <> 0) then
      begin
        PauseAsked := True;
        DebugBreakProcess(Process);
      end;
    end
    else if Name = 'detach' then
    begin
      { the program goes on without the debugger: breakpoints out (their bytes back), the stopped thread resumed }
      for var Breakpoint in Breakpoints do
      begin
        var Done: PtrUInt := 0;
        var Original := Breakpoint.Original;
        WriteProcessMemory(Process, Pointer(PtrUInt(Breakpoint.Address)), @Original, 1, Done);
      end;
      Breakpoints.Clear;
      EndSteps;
      if Stopped then
      begin
        Stopped := False;
        Resume(StopThread, DBG_CONTINUE);
      end;
      DebugActiveProcessStop(ProcessId);
      DetachChildren;
      Emit(JsonObjectOf(['event', 'exited', 'code', 0, 'detached', True]));
      IsDetached := True;
      Finished := True;
    end
    else if Name = 'stop' then
    begin
      for var State in Processes do
        if (State <> Current) and (State.Handle <> 0) then
          TerminateProcess(State.Handle, 1);
      TerminateProcess(Process, 1);
      if Stopped then
      begin
        Stopped := False;
        Resume(StopThread, DBG_CONTINUE);
      end;
    end
    else
      EmitError('unknown command: ' + Name);
  finally
    Command.Free;
    Command := NextCommand;
  end;
end;

{ every statement line of the covered folders' files: a one-time breakpoint (it is gone after its first run) }
procedure ArmCoverage;
begin
  var Folder := ExtractFilePath(CoverProgram);
  for var Row in Lines.Rows do
  begin
    if not Row.IsStatement or Row.EndSequence or (Row.FileIndex < 0) then
      Continue;
    var Name := Lines.Files[Row.FileIndex];
    var Full := SourcePath(Name, Folder);
    {$IFDEF MSWINDOWS}
    Full := LowerCase(Full);
    {$ENDIF}
    { the RTL's files name no folder: not the program's (only a file that is there) }
    if (CoverLines.IndexOf(Full + '|' + IntToStr(Row.Line)) < 0) and not FileExists(Full) then
      Continue;
    var Wanted := False;
    for var Covered in CoverFolders do
      if Full.StartsWith(Covered, True) then
        Wanted := True;
    if not Wanted then
      Continue;
    var Key := Full + '|' + IntToStr(Row.Line);
    if CoverLines.IndexOf(Key) < 0 then
      CoverLines.Add(Key);
    Arm(UInt64(Int64(Row.Address) + LoadOffset), Full, Row.Line, True);
  end;
end;

{ at the end: each covered file's lines with code and the ones that ran }
procedure EmitCoverage;
begin
  var Files := TStringList.Create;
  try
    Files.Sorted := True;
    Files.Duplicates := dupIgnore;
    for var Key in CoverLines do
      Files.Add(Copy(Key, 1, LastDelimiter('|', Key) - 1));
    for var FileName in Files do
    begin
      var Numbers := TList<Integer>.Create;
      var All := TJSONArray.Create;
      var Ran := TJSONArray.Create;
      try
        for var Key in CoverLines do
          if SameText(Copy(Key, 1, LastDelimiter('|', Key) - 1), FileName) then
            Numbers.Add(StrToIntDef(Copy(Key, LastDelimiter('|', Key) + 1, MaxInt), 0));
        Numbers.Sort;
        for var Line in Numbers do
        begin
          All.Add(Line);
          if CoverHits.IndexOf(FileName + '|' + IntToStr(Line)) >= 0 then
            Ran.Add(Line);
        end;
      finally
        Numbers.Free;
      end;
      var Event := JsonObjectOf(['event', 'coverage', 'file', FileName]);
      Event.A['lines'] := All;
      Event.A['hit'] := Ran;
      Emit(Event);
    end;
  finally
    Files.Free;
  end;
end;

{$IFDEF MSWINDOWS}
function timeBeginPeriod(APeriod: Cardinal): Cardinal; stdcall; external 'winmm.dll';
{$ENDIF}

{ measuring (coverage or a profile): it runs on its own - nothing stops it }
function Measuring: Boolean;
begin
  Result := (Length(CoverFolders) > 0) or Profiling;
end;

{ one sample: the main thread held a moment, where it is }
procedure SampleProfile;
begin
  if MainThread = 0 then
    Exit;
  if SuspendThread(MainThread) = Cardinal(-1) then
    Exit;
  try
    var Context := ThreadContext(MainThread);
    if Context^.Rip <> 0 then
    begin
      var Count := 0;
      ProfileSamples.TryGetValue(Context^.Rip, Count);
      ProfileSamples.AddOrSetValue(Context^.Rip, Count + 1);
      Inc(ProfileTotal);
    end;
  finally
    ResumeThread(MainThread);
  end;
end;

{ at the end: the routines and the lines with the most samples (the program's routines by name, a package's code by
  its file), the most first, then the total }
procedure EmitProfile;
begin
  UseSources(-1);
  EnsureVariables;
  var Routines := TDictionary<string, Integer>.Create;
  var Places := TDictionary<string, Integer>.Create;
  var Order := TStringList.Create;
  try
    for var Pair in ProfileSamples do
    begin
      var FileName := '';
      var Line := 0;
      var HasLine := LineAtAny(Pair.Key, FileName, Line);
      var Routine := Variables.RoutineAt(Pair.Key);
      var Key: string;
      if Routine >= 0 then
      begin
        var StartFile := '';
        var StartLine := 0;
        if not LineAtAny(Variables.RoutineStart(Routine), StartFile, StartLine) then
          StartFile := FileName;
        Key := Variables.RoutineName(Routine) + #9 + StartFile + #9 + IntToStr(StartLine);
      end
      else if HasLine then
        Key := ExtractFileName(FileName) + #9 + FileName + #9 + '0'
      else
      begin
        { a module without lines (the system's: a wait, a call into it): its name }
        var ModuleName := '';
        var Offset: UInt64 := 0;
        Key := (if ModuleAt(Pair.Key, ModuleName, Offset) then ModuleName else '?') + #9 + '' + #9 + '0';
      end;
      var Count := 0;
      Routines.TryGetValue(Key, Count);
      Routines.AddOrSetValue(Key, Count + Pair.Value);
      if HasLine then
      begin
        var PlaceKey := FileName + #9 + IntToStr(Line);
        Count := 0;
        Places.TryGetValue(PlaceKey, Count);
        Places.AddOrSetValue(PlaceKey, Count + Pair.Value);
      end;
    end;
    for var Pair in Routines do
      Order.Add(Format('%.10d', [Pair.Value]) + #9 + 'routine' + #9 + Pair.Key);
    for var Pair in Places do
      Order.Add(Format('%.10d', [Pair.Value]) + #9 + 'line' + #9 + Pair.Key);
    Order.Sort;
    var Shown := 0;
    for var Index := Order.Count - 1 downto 0 do
    begin
      var Parts := Order[Index].Split([#9]);
      var Event := JsonObjectOf(['event', 'profile', 'kind', Parts[1], 'samples', StrToInt(Parts[0])]);
      if Parts[1] = 'routine' then
      begin
        Event.S['name'] := Parts[2];
        Event.S['file'] := Parts[3];
        Event.I['line'] := StrToIntDef(Parts[4], 0);
      end
      else
      begin
        Event.S['file'] := Parts[2];
        Event.I['line'] := StrToIntDef(Parts[3], 0);
      end;
      Emit(Event);
      Inc(Shown);
      if Shown >= 400 then
        Break;
    end;
    Emit(JsonObjectOf(['event', 'profile', 'kind', 'total', 'samples', ProfileTotal]));
  finally
    Order.Free;
    Places.Free;
    Routines.Free;
  end;
end;

procedure DebugLoop;
begin
  var Event: TDebugEvent;
  { the program's state: the globals as they are now }
  Current := TProcessState.Create;
  Current.LoaderBreak := True;
  Processes.Add(Current);
  SaveCurrent;
  while not Finished do
  begin
    HandleCommands;
    if HasEndedInCall then
    begin
      HasEndedInCall := False;
      if Current <> Processes[0] then
      begin
        { a child: the program runs on }
        Stopped := False;
        ChildEnded(EndedCode, DBG_CONTINUE);
        Continue;
      end;
      DetachChildren;
      Resume(StopThread, DBG_CONTINUE);
      {$IFDEF MSWINDOWS}
      WaitForSingleObject(Process, 5000);
      {$ENDIF}
      Emit(JsonObjectOf(['event', 'exited', 'code', EndedCode]));
      Break;
    end;
    if Stopped then
    begin
      Sleep(5);
      Continue;
    end;
    if not WaitForDebugEvent(Event, if Profiling then 1 else 50) then
    begin
      if Profiling and not Processes[0].LoaderBreak then
        SampleProfile;
      {$IFDEF MSWINDOWS}
      ReleaseSlow;
      {$ENDIF}
      Continue;
    end;
    { a thread with an event to tell may be called in, or step next }
    ReleaseThread(Event.dwThreadId);
    { a child starting: its state; any other event: its process's }
    if (Event.dwDebugEventCode = CREATE_PROCESS_DEBUG_EVENT) and (Event.dwProcessId <> Processes[0].Id) then
    begin
      SaveCurrent;
      var Child := NewProcessState(Event.dwProcessId);
      Processes.Add(Child);
      LoadState(Child);
    end
    else
      SwitchTo(Event.dwProcessId);
    var Status: Cardinal := DBG_CONTINUE;
    StopThread := Event.dwThreadId;
    PendingProcess := Event.dwProcessId;
    PendingThread := Event.dwThreadId;
    case Event.dwDebugEventCode of
      CREATE_PROCESS_DEBUG_EVENT:
        begin
          { a child: its own program's lines }
          var ChildPath := '';
          if Current <> Processes[0] then
          begin
            ChildPath := {$IFDEF LINUX}Event.Path{$ELSE}PathOfHandle(Event.CreateProcessInfo.hFile){$ENDIF};
            LoadProgramLines(Lines, ChildPath);
          end;
          Process := Event.CreateProcessInfo.hProcess;
          MainThreadId := Event.dwThreadId;
          MainThread := Event.CreateProcessInfo.hThread;
          Threads.AddOrSetValue(Event.dwThreadId, MainThread);
          LoadOffset := Int64(PtrUInt(Event.CreateProcessInfo.lpBaseOfImage)) - Int64(Lines.ImageBase);
          {$IFDEF LINUX}
          AddLoaded(UInt64(PtrUInt(Event.CreateProcessInfo.lpBaseOfImage)), Event.Path);
          {$ELSE}
          AddLoaded(UInt64(PtrUInt(Event.CreateProcessInfo.lpBaseOfImage)), PathOfHandle(Event.CreateProcessInfo.hFile));
          if Event.CreateProcessInfo.hFile <> 0 then
            CloseHandle(Event.CreateProcessInfo.hFile);
          {$ENDIF}
          if Current = Processes[0] then
            Emit(JsonObjectOf(['event', 'started', 'process', ProcessId]))
          else
            Emit(JsonObjectOf(['event', 'process', 'id', ProcessId, 'path', ChildPath, 'state', 'created']));
          { the main thread is in the Threads window too (its own create event does not come) }
          Emit(JsonObjectOf(['event', 'thread', 'id', Event.dwThreadId, 'state', 'created']));
          { breakpoints asked for before the start (none yet: they come while it waits at the system break) }
        end;
      CREATE_THREAD_DEBUG_EVENT:
        begin
          Threads.AddOrSetValue(Event.dwThreadId, Event.CreateThread.hThread);
          ApplyWatches(Event.CreateThread.hThread);
          Emit(JsonObjectOf(['event', 'thread', 'id', Event.dwThreadId, 'state', 'created']));
        end;
      EXIT_THREAD_DEBUG_EVENT:
        begin
          Threads.Remove(Event.dwThreadId);
          TrappedThreads.Remove(Event.dwThreadId);
          EndRearm(Event.dwThreadId);
          Emit(JsonObjectOf(['event', 'thread', 'id', Event.dwThreadId, 'state', 'exited',
            'code', Event.ExitThread.dwExitCode]));
        end;
      LOAD_DLL_DEBUG_EVENT:
        begin
          { the module: its file's path (from the handle) and where it is loaded }
          {$IFDEF LINUX}
          var Path := Event.Path;
          {$ELSE}
          var Path := PathOfHandle(Event.LoadDll.hFile);
          if Event.LoadDll.hFile <> 0 then
            CloseHandle(Event.LoadDll.hFile);
          {$ENDIF}
          AddLoaded(UInt64(PtrUInt(Event.LoadDll.lpBaseOfDll)), Path);
          LoadModuleLines(Path, UInt64(PtrUInt(Event.LoadDll.lpBaseOfDll)));
          if (ModuleSizes.Count > 0) and (ModuleSizes.Last > 0) then
            ApplyRequestedBreaks;
          Emit(JsonObjectOf(['event', 'module', 'path', Path, 'base', '$' + IntToHex(PtrUInt(Event.LoadDll.lpBaseOfDll), 16)]));
          { a module load breakpoint: stopped on its loading thread (continue resumes it) }
          var Wanted := False;
          for var Item in ModuleBreaks do
            Wanted := Wanted or SameText(Item, ExtractFileName(Path));
          if Wanted then
          begin
            var Context := ThreadContext(ThreadOf(Event.dwThreadId));
            Emit(JsonObjectOf(['event', 'modulebreak', 'name', ExtractFileName(Path), 'hit', True]));
            EmitStopped('module', Context^.Rip);
            Continue;
          end;
        end;
      UNLOAD_DLL_DEBUG_EVENT:
        DropModule(UInt64(PtrUInt(Event.UnloadDll.lpBaseOfDll)));
      {$IFDEF MSWINDOWS}
      OUTPUT_DEBUG_STRING_EVENT:
        begin
          var Info := Event.DebugString;
          var Size := Info.nDebugStringLength;
          if (Size > 0) and (Size < 65536) then
          begin
            var Done: PtrUInt := 0;
            if Info.fUnicode <> 0 then
            begin
              var Text: UnicodeString;
              SetLength(Text, Size);
              ReadProcessMemory(Process, Info.lpDebugStringData, @Text[1], Size * 2, Done);
              Emit(JsonObjectOf(['event', 'output', 'text', string(Text).TrimRight([#0]), 'debugString', True]));
            end
            else
            begin
              var Text: AnsiString;
              SetLength(Text, Size);
              ReadProcessMemory(Process, Info.lpDebugStringData, @Text[1], Size, Done);
              Emit(JsonObjectOf(['event', 'output', 'text', string(Text).TrimRight([#0]), 'debugString', True]));
            end;
          end;
        end;
      {$ENDIF}
      EXCEPTION_DEBUG_EVENT:
        begin
          var Code := Event.Exception.ExceptionRecord.ExceptionCode;
          var Address := UInt64(PtrUInt(Event.Exception.ExceptionRecord.ExceptionAddress));
          if (Code = EXCEPTION_BREAKPOINT) and (LateLanding <> 0) and (Address = LateLanding) and
            (Event.dwThreadId = LateThread) then
          begin
            { a call past its time limit has ended: its answer, the thread back where it stopped }
            var Thread := ThreadOf(Event.dwThreadId);
            var Answer := ThreadContext(Thread);
            Emit(JsonObjectOf(['event', 'call', 'id', LateId, 'late', True, 'ok', True, 'result', IntToStr(Int64(Answer^.Rax)),
              'rax', '$' + IntToHex(Answer^.Rax, 16)]));
            Answer^ := LateContext;
            Answer^.ContextFlags := CONTEXT_FULL or CONTEXT_DEBUG_REGISTERS;
            SetContext(Thread, Answer);
            VirtualFreeEx(Process, Pointer(PtrUInt(LateLanding)), 0, MEM_RELEASE);
            LateLanding := 0;
            LateThread := 0;
            Resume(Event.dwThreadId, DBG_CONTINUE);
            Continue;
          end;
          { the instruction under a breakpoint raised it: that step does not end, and the handler may need the held threads.
            A thread in a late call has its step still before it }
          if (Code <> EXCEPTION_SINGLE_STEP) and ((LateLanding = 0) or (Event.dwThreadId <> LateThread)) then
            EndRearm(Event.dwThreadId);
          if Code = EXCEPTION_BREAKPOINT then
          begin
            var Index := BreakpointAt(Address);
            if Current.LoaderBreak and (Index < 0) and (Current <> Processes[0]) then
            begin
              { a child's loader breakpoint: the breakpoints asked for, then it runs on }
              Current.LoaderBreak := False;
              ApplyRequestedBreaks;
              Resume(Event.dwThreadId, DBG_CONTINUE);
              Continue;
            end;
            if Current.LoaderBreak and (Index < 0) then
            begin
              { the loader's breakpoint: the program is ready - its breakpoints may be set now }
              Current.LoaderBreak := False;
              if Measuring then
              begin
                { measuring: no one sets breakpoints, it runs on }
                if Length(CoverFolders) > 0 then
                  ArmCoverage;
                Resume(Event.dwThreadId, DBG_CONTINUE);
                Continue;
              end;
              Emit(JsonObjectOf(['event', 'ready']));
              Stopped := True;
              Continue;
            end;
            if (Index < 0) and PauseAsked then
            begin
              { the break-in thread DebugBreakProcess made: the program stops; its main thread is the one shown }
              PauseAsked := False;
              ReleaseHeld;
              ContinueEvent(Event.dwThreadId, DBG_CONTINUE);
              StopThread := MainThreadId;
              var Context := ThreadContext(ThreadOf(MainThreadId));
              EmitStopped('pause', Context^.Rip);
              { the event is resumed already: "continue" resumes nothing more }
              ResumeStatus := $FFFFFFFF;
              Continue;
            end;
            if (Index < 0) and (ReadByte(Address) <> $CC) then
            begin
              { a breakpoint taken out while this thread's stop waited for its turn: the instruction is there again }
              var Thread := ThreadOf(Event.dwThreadId);
              var Context := ThreadContext(Thread);
              Context^.Rip := Address;
              SetContext(Thread, Context);
            end;
            if Index >= 0 then
            begin
              { back to the instruction, its byte restored; re-armed after one step unless it was a temporary one }
              var Breakpoint := Breakpoints[Index];
              { a step's own breakpoint that another thread runs into: that one goes on }
              var IsStep := (StepMode <> smNone) and (Event.dwThreadId = StepThread);
              var IsPassing := (StepMode <> smNone) and not IsStep and Breakpoint.Temporary and not Breakpoint.RunTo;
              var Thread := ThreadOf(Event.dwThreadId);
              var Context := ThreadContext(Thread);
              Context^.Rip := Address;
              SetContext(Thread, Context);
              WriteByte(Address, Breakpoint.Original);
              if (Length(CoverFolders) > 0) and Breakpoint.Temporary then
              begin
                var Key := Breakpoint.File_ + '|' + IntToStr(Breakpoint.Line);
                if CoverHits.IndexOf(Key) < 0 then
                  CoverHits.Add(Key);
              end;
              if Breakpoint.Temporary and not IsPassing then
                Breakpoints.Delete(Index)
              else
              begin
                RearmAddresses.AddOrSetValue(Event.dwThreadId, Address);
                SingleStep(Event.dwThreadId);
              end;
              if IsStep then
              begin
                StepLanded(Address);
                if Stopped then
                  Continue;
              end
              else if IsPassing then
                { nothing of its own }
              else if Breakpoint.RunTo and not (Breakpoint.NextLine and InsideStatement(Address)) then
              begin
                DropTemporaries;
                { the thread that got there: its stack and values are the ones shown }
                StopThread := Event.dwThreadId;
                EmitStopped(if Breakpoint.NextLine then 'step' else 'cursor', Address);
                Continue;
              end
              else if not Breakpoint.Temporary then
              begin
                StopThread := Event.dwThreadId;
                if (Breakpoint.Condition = '') or ConditionHolds(Breakpoint.Condition) then
                begin
                  { its pass count: it acts from that pass on }
                  Inc(Breakpoint.Hits);
                  Breakpoints[Index] := Breakpoint;
                  if Breakpoint.Hits >= Breakpoint.PassCount then
                  begin
                    if (Breakpoint.LogText <> '') or (Breakpoint.EvalText <> '') then
                      EmitBreakpointLog(Breakpoint);
                    if not Breakpoint.NoBreak then
                    begin
                      { another thread's step ends here }
                      if StepMode <> smNone then
                      begin
                        StepMode := smNone;
                        DropTemporaries;
                      end;
                      EmitStopped('breakpoint', Address);
                      Continue;
                    end;
                  end;
                end;
              end;
            end;
          end
          else if Code = EXCEPTION_SINGLE_STEP then
          begin
            var IsOwn := TrappedThreads.ContainsKey(Event.dwThreadId);
            TrappedThreads.Remove(Event.dwThreadId);
            EndRearm(Event.dwThreadId);
            { a data breakpoint: DR6 says which (the write is done, the program after it) }
            var Hit := -1;
            var WatchContext := ThreadContext(ThreadOf(Event.dwThreadId));
            for var Slot := 0 to 3 do
              if (WatchAddresses[Slot] <> 0) and ((WatchContext^.Dr6 and (UInt64(1) shl Slot)) <> 0) then
                Hit := Slot;
            if Hit >= 0 then
            begin
              WatchContext^.Dr6 := 0;
              SetContext(ThreadOf(Event.dwThreadId), WatchContext);
              StopThread := Event.dwThreadId;
              Emit(JsonObjectOf(['event', 'watch', 'expr', WatchNames[Hit], 'hit', True]));
              EmitStopped('watch', Address);
              Continue;
            end;
            if (StepMode <> smNone) and (Event.dwThreadId = StepThread) then
            begin
              StepLanded(Address);
              if Stopped then
                Continue;
            end
            else if not IsOwn then
              Status := DBG_EXCEPTION_NOT_HANDLED;
          end
          else
          begin
            { the program's own exception: told; a first chance one of the program's (not the system's notices)
              stops it, as Delphi does - "continue" then passes it to the program (its handlers, or its end) }
            var Notice := (Code = $406D1388) or (Code = $40010006) or (Code = $4001000A) or (Code = $E06D7363) or
              { COM's and RPC's own (RPC_E_.., RPC_S_..), raised and handled inside them: UI Automation's
                $8001010D whenever a screen reader or another client looks at the program }
              (Code and $FFFF0000 = $80010000) or (Code >= 1700) and (Code <= 1935) or
              { Ctrl+C, Ctrl+Break in the console: its handler's, or its end }
              (Code = $40010005) or (Code = $40010008);
            { a thread's name (THREADNAME_INFO: $1000, the name's address, the thread (-1: this one)): told, handled }
            var Record_ := Event.Exception.ExceptionRecord;
            if (Code = $406D1388) and (Record_.NumberParameters >= 3) and (Record_.ExceptionInformation[0] = $1000) then
            begin
              var Bytes: array[0..255] of Byte;
              FillChar(Bytes, SizeOf(Bytes), 0);
              var Done: PtrUInt := 0;
              ReadProcessMemory(Process, Pointer(Record_.ExceptionInformation[1]), @Bytes[0], SizeOf(Bytes) - 1, Done);
              var Length_ := 0;
              while (Length_ < SizeOf(Bytes) - 1) and (Bytes[Length_] <> 0) do
                Inc(Length_);
              var Raw: RawByteString := '';
              SetLength(Raw, Length_);
              if Length_ > 0 then
                Move(Bytes[0], Raw[1], Length_);
              SetCodePage(Raw, CP_UTF8, False);
              var Named := Cardinal(Record_.ExceptionInformation[2]);
              if Named = $FFFFFFFF then
                Named := Event.dwThreadId;
              Emit(JsonObjectOf(['event', 'threadname', 'id', Named, 'name', string(Raw)]));
              Resume(Event.dwThreadId, DBG_CONTINUE);
              Continue;
            end;
            { a language exception's class and message (the IDE's notification and its types to ignore) }
            var ClassName_, Message_: string;
            LanguageException(Event.Exception.ExceptionRecord, ClassName_, Message_);
            Emit(JsonObjectOf(['event', 'exception', 'code', '$' + IntToHex(Code, 8), 'address', '$' + IntToHex(Address, 16),
              'firstChance', Event.Exception.dwFirstChance <> 0, 'class', ClassName_, 'message', Message_]));
            Status := DBG_EXCEPTION_NOT_HANDLED;
            { measuring: nothing stops it (a test's exception goes to its handler) }
            if (Event.Exception.dwFirstChance <> 0) and not Notice and not Measuring then
            begin
              EmitStopped('exception', Address);
              ResumeStatus := DBG_EXCEPTION_NOT_HANDLED;
              Continue;
            end;
          end;
        end;
      EXIT_PROCESS_DEBUG_EVENT:
        if Current <> Processes[0] then
        begin
          ChildEnded(Integer(Event.ExitProcess.dwExitCode), Status);
          Continue;
        end
        else
        begin
          DetachChildren;
          if Length(CoverFolders) > 0 then
            EmitCoverage;
          if Profiling then
            EmitProfile;

          { told once the process is gone: until the event is continued its handles stay open (the leak report
            it wrote, its output file - the IDE reads them on this event) }
          Resume(Event.dwThreadId, Status);
          {$IFDEF MSWINDOWS}
          WaitForSingleObject(Process, 5000);
          {$ENDIF}
          Emit(JsonObjectOf(['event', 'exited', 'code', Integer(Event.ExitProcess.dwExitCode)]));
          Finished := True;
          Continue;
        end;
    end;
    Resume(Event.dwThreadId, Status);
  end;
end;

{ let go in a terminal: the terminal ends with the debugger, so it stays until the program has ended }
procedure StayForProgram;
begin
  if not (InTerminal and IsDetached) then
    Exit;
  Flush(Output);
  {$IFDEF LINUX}
  FpClose(cint(CommandPipe));
  var Status: cint := 0;
  while (FpWaitPid(TPid(ProcessId), Status, 0) < 0) and (fpgeterrno = ESysEINTR) do
    ;
  {$ELSE}
  CloseHandle(TextRec(Output).Handle);
  var Left := OpenProcess(SYNCHRONIZE, False, ProcessId);
  if Left = 0 then
    Exit;
  WaitForSingleObject(Left, INFINITE);
  CloseHandle(Left);
  {$ENDIF}
end;

procedure RunProgram(AFirst: Integer = 2);
begin
  var Exe := LocalFile(Arg(AFirst));
  if not LoadProgramLines(Lines, Exe) then
    EmitError('no line information in ' + Exe + ' (build with "debugInfo": true)');
  {$IFDEF LINUX}
  var Arguments: TArray<string> := nil;
  for var I := AFirst + 1 to ArgCount do
    Arguments := Arguments + [Arg(I)];
  var Folder := LocalPath(GetEnvironmentVariable('LUMIDBG_FOLDER'));
  if Folder = '' then
    Folder := ExtractFilePath(Exe);
  var PipeRead: THandle;
  var StartError := StartProgram(Exe, Arguments, Folder, ProcessId, PipeRead);
  if StartError <> 0 then
  begin
    EmitError('cannot start ' + Exe + ': ' + SysErrorMessage(StartError), StartError);
    ExitCode := 1;
    Exit;
  end;
  {$ELSE}
  var CommandLine := '"' + Exe + '"';
  for var Index := AFirst + 1 to ArgCount do
    CommandLine := CommandLine + ' "' + Arg(Index) + '"';
  { its stdout and stderr: a pipe of its own (the debugger's stdout carries only events) }
  var Security: TSecurityAttributes;
  Security.nLength := SizeOf(Security);
  Security.lpSecurityDescriptor := nil;
  Security.bInheritHandle := True;
  var PipeRead: THandle := 0;
  var PipeWrite: THandle := 0;
  var StartInfo: TStartupInfoW;
  FillChar(StartInfo, SizeOf(StartInfo), 0);
  StartInfo.cb := SizeOf(StartInfo);
  if not InTerminal then
  begin
    CreatePipe(PipeRead, PipeWrite, @Security, 0);
    SetHandleInformation(PipeRead, HANDLE_FLAG_INHERIT, 0);
    StartInfo.dwFlags := STARTF_USESTDHANDLES;
    StartInfo.hStdInput := 0;
    StartInfo.hStdOutput := PipeWrite;
    StartInfo.hStdError := PipeWrite;
  end;
  { the program inherits its own pipe, not the debugger's: let go of, it would hold them open and the IDE would wait
    for the debugger's end }
  SetHandleInformation(GetStdHandle(STD_INPUT_HANDLE), HANDLE_FLAG_INHERIT, 0);
  SetHandleInformation(GetStdHandle(STD_OUTPUT_HANDLE), HANDLE_FLAG_INHERIT, 0);
  SetHandleInformation(GetStdHandle(STD_ERROR_HANDLE), HANDLE_FLAG_INHERIT, 0);
  var ProcessInfo: TProcessInformation;
  var WideLine := UnicodeString(CommandLine);
  UniqueString(WideLine);
  { its working folder: the IDE's (Project Options > Debugger, LUMIDBG_FOLDER), else the program's own; the
    variable is the debugger's, not the program's }
  var Folder := GetEnvironmentVariable('LUMIDBG_FOLDER');
  if Folder = '' then
    Folder := ExtractFilePath(Exe);
  SetEnvironmentVariableW('LUMIDBG_FOLDER', nil);
  if not CreateProcessW(PWideChar(UnicodeString(Exe)), PWideChar(WideLine), nil, nil, not InTerminal,
    (if FollowChildren then DEBUG_PROCESS else DEBUG_ONLY_THIS_PROCESS) or (if InTerminal then 0 else CREATE_NO_WINDOW),
    nil, PWideChar(UnicodeString(Folder)), StartInfo, ProcessInfo) then
  begin
    var StartError := GetLastError;
    EmitError('cannot start ' + Exe + ': ' + SysErrorMessage(StartError), StartError);
    ExitCode := 1;
    Exit;
  end;
  ProcessId := ProcessInfo.dwProcessId;
  CloseHandle(ProcessInfo.hThread);
  CloseHandle(ProcessInfo.hProcess);
  if PipeWrite <> 0 then
    CloseHandle(PipeWrite);
  {$ENDIF}
  { in a terminal its output is there: the reader ends at once }
  var OutputReader := TOutputReader.Create(True);
  OutputReader.Pipe := PipeRead;
  { measuring: its output read to the end before the coverage (the thread waited for) }
  OutputReader.FreeOnTerminate := not Measuring;
  OutputReader.Start;
  { measuring takes no commands (its stdin may be closed: a reader would stop it) }
  if Length(CoverFolders) = 0 then
  begin
    var Reader := TCommandReader.Create(False);
    Reader.FreeOnTerminate := True;
  end;
  DebugLoop;
  if Measuring then
  begin
    OutputReader.WaitFor;
    OutputReader.Free;
  end;
  StayForProgram;
end;

procedure AttachProgram;
begin
  ProcessId := StrToIntDef(Arg(2), 0);
  { its program file: the line information }
  {$IFDEF LINUX}
  var Exe := ProgramOf(ProcessId);
  {$ELSE}
  var Exe := '';
  var Handle := OpenProcess($1000 { PROCESS_QUERY_LIMITED_INFORMATION }, False, ProcessId);
  if Handle <> 0 then
  begin
    var Buffer: array[0..1023] of WideChar;
    var Size: DWORD := Length(Buffer);
    if QueryFullProcessImageNameW(Handle, 0, @Buffer[0], Size) then
      Exe := string(PWideChar(@Buffer[0]));
    CloseHandle(Handle);
  end;
  {$ENDIF}
  if Exe = '' then
  begin
    EmitError('no process ' + Arg(2));
    ExitCode := 1;
    Exit;
  end;
  if not LoadProgramLines(Lines, Exe) then
    EmitError('no line information in ' + Exe + ' (build with "debugInfo": true)');
  if not DebugActiveProcess(ProcessId) then
  begin
    var AttachError := GetLastError;
    EmitError('cannot attach to ' + Arg(2) + ': ' + SysErrorMessage(AttachError), AttachError);
    ExitCode := 1;
    Exit;
  end;
  {$IFDEF MSWINDOWS}
  { the debugger's end is not the program's }
  DebugSetProcessKillOnExit(False);
  {$ENDIF}
  var Reader := TCommandReader.Create(False);
  Reader.FreeOnTerminate := True;
  DebugLoop;
end;

procedure ShowLines;
begin
  var Exe := LocalFile(Arg(2));
  if not LoadProgramLines(Lines, Exe) then
  begin
    EmitError('no line information in ' + Exe);
    ExitCode := 1;
    Exit;
  end;
  if ArgCount >= 3 then
  begin
    var Spec := Arg(3);
    var Colon := LastDelimiter(':', Spec);
    var Actual: Integer;
    var Addresses := Lines.AddressesOf(Copy(Spec, 1, Colon - 1), StrToIntDef(Copy(Spec, Colon + 1, MaxInt), 0), Actual);
    var List := TJSONArray.Create;
    for var Address in Addresses do
    begin
      var FileName: string;
      var Line: Integer;
      Lines.LineOf(Address, FileName, Line);
      List.Add('$' + IntToHex(Address, 16));
    end;
    var Event := JsonObjectOf(['event', 'lines', 'line', Actual]);
    Event.A['addresses'] := List;
    Emit(Event);
  end
  else
    Emit(JsonObjectOf(['event', 'lines', 'rows', Lines.Rows.Count, 'files', Lines.Files.Count,
      'imageBase', '$' + IntToHex(Lines.ImageBase, 16)]));
end;

{ lumidbg where <exe> <offset>...: the source line of each return address in the program (an offset from its image,
  hexadecimal - the memory leak report's stacks) - the call's line, the address before it. An argument
  <module>+<offset> is a package's (rtl.fpl+2766B): its line table from its .dbg, the module found beside the
  program or this tool (bin); its event has the module's path too }
procedure ShowWhere;
begin
  var Exe := LocalFile(Arg(2));
  var ExeLines := LoadProgramLines(Lines, Exe);
  var Tables := TDictionary<string, TLineTable>.Create;
  try
    for var Index := 3 to ArgCount do
    begin
      var Argument := Arg(Index);
      var Table: TLineTable := if ExeLines then Lines else nil;
      var ModulePath := '';
      var OffsetText := Argument;
      var Plus := Pos('+', Argument);
      if Plus > 0 then
      begin
        var ModuleName := Copy(Argument, 1, Plus - 1);
        OffsetText := Copy(Argument, Plus + 1, MaxInt);
        ModulePath := ExtractFilePath(Exe) + ModuleName;
        if not FileExists(ModulePath) then
          ModulePath := ExtractFilePath(ParamStr(0)) + ModuleName;
        if not Tables.TryGetValue(LowerCase(ModulePath), Table) then
        begin
          Table := TLineTable.Create;
          var Source := ChangeFileExt(ModulePath, '.dbg');
          if not FileExists(Source) then
            Source := ModulePath;
          if not FileExists(Source) or not Table.LoadFromFile(Source) then
            FreeAndNil(Table);
          Tables.Add(LowerCase(ModulePath), Table);
        end;
      end;
      { "=address": the image's own address (Delphi's Find Error: the one a run-time error names) }
      if OffsetText.StartsWith('=') and Assigned(Table) then
      begin
        var Address := StrToQWordDef('$' + Copy(OffsetText, 2, MaxInt).Replace('$', ''), 0);
        var ErrorEvent := JsonObjectOf(['event', 'where', 'offset', Argument]);
        var ErrorFile: string;
        var ErrorLine: Integer;
        if (Address >= Table.ImageBase) and Table.LineOf(Address, ErrorFile, ErrorLine) then
        begin
          ErrorEvent.S['file'] := ErrorFile;
          ErrorEvent.I['line'] := ErrorLine;
        end;
        Emit(ErrorEvent);
        Continue;
      end;
      var Offset := StrToInt64Def('$' + OffsetText, -1);
      if (Offset <= 0) or (Table = nil) then
      begin
        Emit(JsonObjectOf(['event', 'where', 'offset', Argument]));
        Continue;
      end;
      var FileName: string;
      var Line: Integer;
      var Event := JsonObjectOf(['event', 'where', 'offset', Argument]);
      if ModulePath <> '' then
        Event.S['module'] := ModulePath;
      if Table.LineOf(Table.ImageBase + UInt64(Offset) - 1, FileName, Line) then
      begin
        Event.S['file'] := FileName;
        Event.I['line'] := Line;
      end;
      Emit(Event);
    end;
    if not ExeLines and (Tables.Count = 0) then
    begin
      EmitError('no line information in ' + Exe);
      ExitCode := 1;
    end;
  finally
    for var Table in Tables.Values do
      Table.Free;
    Tables.Free;
  end;
end;

{$IFDEF LINUX}
{ what a child the program forks must not run into }
function BytesWritten: TArray<TWrittenByte>;
begin
  Result := nil;
  for var Breakpoint in Breakpoints do
    if ReadByte(Breakpoint.Address) = $CC then
      Result := Result + [TWrittenByte.Create(Breakpoint.Address, Breakpoint.Original)];
end;
{$ENDIF}

begin
  {$IFDEF MSWINDOWS}
  if not TakeElevatedStart then
  begin
    ExitCode := 3;
    Exit;
  end;
  if InTerminal then
    SetConsoleCtrlHandler(@PassOverControl, True);
  { the debugged program uses the packages and native libraries of bin (this tool's folder) }
  SetEnvironmentVariableW('PATH', PWideChar(UnicodeString(ExtractFilePath(ParamStr(0)) + ';' + GetEnvironmentVariable('PATH'))));
  {$ELSE}
  if (ParamCount = 2) and (ParamStr(1) = '--relay') then
  begin
    ExitCode := RunRelay(ParamStr(2));
    Exit;
  end;
  if not TakeTerminalStart then
  begin
    ExitCode := 3;
    Exit;
  end;
  SetTextCodePage(Input, CP_UTF8);
  LinuxTarget.WrittenBytes := @BytesWritten;
  ModulePaths := TDictionary<UInt64, string>.Create;
  FrameTables := TObjectDictionary<UInt64, TFrameTable>.Create([doOwnsValues]);
  ThreadNames := TDictionary<Cardinal, string>.Create;
  {$ENDIF}
  Commands := TThreadList.Create;
  ModuleLines := TList<TLineTable>.Create;
  ModuleOffsets := TList<Int64>.Create;
  ModuleSizes := TList<UInt64>.Create;
  ModuleInfos := TList<TDebugInfo>.Create;
  LoadedBases := TList<UInt64>.Create;
  LoadedNames := TStringList.Create;
  EmitLock := TCriticalSection.Create;
  { the answers are UTF-8, as the commands are: they were in this PC's code page, and a path or a text in Korean came
    out broken (no coverage for a project in such a folder) }
  SetTextCodePage(Output, CP_UTF8);
  Lines := TLineTable.Create;
  Breakpoints := TList<TBreakpoint>.Create;
  Threads := TDictionary<Cardinal, THandle>.Create;
  Processes := TList<TProcessState>.Create;
  RequestedBreaks := TStringList.Create;
  RearmAddresses := TDictionary<Cardinal, UInt64>.Create;
  {$IFDEF LINUX}
  IsOverBreakpoint := IsInRearm;
  {$ENDIF}
  TrappedThreads := TDictionary<Cardinal, Boolean>.Create;
  HeldThreads := TDictionary<Cardinal, THandle>.Create;
  SlowThreads := TDictionary<Cardinal, Boolean>.Create;
  FollowChildren := GetEnvironmentVariable('LUMIDBG_CHILDREN') = '1';
  try
    if (ArgCount >= 2) and (Arg(1) = 'lines') then
      ShowLines
    else if (ArgCount >= 2) and (Arg(1) = 'where') then
      ShowWhere
    else if (ArgCount >= 2) and (Arg(1) = 'run') then
      RunProgram
    else if (ArgCount >= 2) and (Arg(1) = 'profile') then
    begin
      { lumidbg profile <program> <arguments>: run to its end (or "stop"), the sampled routines and lines (profile
        events before exited) }
      Profiling := True;
      ProfileSamples := TDictionary<UInt64, Integer>.Create;
      {$IFDEF MSWINDOWS}
      timeBeginPeriod(1);
      {$ENDIF}
      RunProgram;
    end
    else if (ArgCount >= 3) and (Arg(1) = 'cover') then
    begin
      { lumidbg cover <folder;folder...> <program> <arguments>: run to its end, each line of those folders' files that
        ran (coverage events before exited) }
      CoverLines := TStringList.Create;
      CoverLines.Sorted := True;
      CoverHits := TStringList.Create;
      CoverHits.Sorted := True;
      for var Folder in Arg(2).Split([';']) do
        if Folder <> '' then
          CoverFolders := CoverFolders + [LowerCase(IncludeTrailingPathDelimiter(LocalFile(Folder)))];
      CoverProgram := LocalFile(Arg(3));
      RunProgram(3);
    end
    else if (ArgCount >= 2) and (Arg(1) = 'attach') then
      AttachProgram
    else
    begin
      WriteLn('usage: lumidbg lines <exe> [file:line] | lumidbg where <exe> <offset>... | lumidbg run <exe> [args...] | lumidbg attach <process id>');
      ExitCode := 2;
    end;
  finally
    Threads.Free;
    Breakpoints.Free;
    Lines.Free;
  end;
end.
