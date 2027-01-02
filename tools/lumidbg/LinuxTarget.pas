unit LinuxTarget;

{ The debugged program on Linux, in the shape of Windows' debug API: lumidbg is written against that, and this unit gives
  it the same calls over ptrace. One event is told at a time with every thread of the program stopped
  (WaitForDebugEvent), and ContinueDebugEvent lets them go on.

  Differences the rest of lumidbg knows: the program is started by StartProgram or taken by DebugActiveProcess, an event has
  its module's Path, a child process is let go of (its breakpoints taken out), and an exception of the language is an
  event because fpc_raiseexception has a breakpoint of this unit's own. The loader's breakpoint is the program's entry:
  the shared objects it was linked with are loaded by then, and none of its code has run.

  Every call is made on the thread that started the program: ptrace takes no other. }

interface

uses
  SysUtils, Classes, Generics.Collections;

type
  DWORD = Cardinal;
  BOOL = LongBool;

  TM128 = record
    Low, High: UInt64;
  end;

  { a thread's registers }
  TContext = record
    ContextFlags: Cardinal;
    { $100, the trap flag: the thread goes on by one instruction }
    EFlags: Cardinal;
    Rax, Rcx, Rdx, Rbx, Rsp, Rbp, Rsi, Rdi, R8, R9, R10, R11, R12, R13, R14, R15, Rip: UInt64;
    { the system call the thread was stopped in, -1 none: set to -1 when it is sent elsewhere, or the kernel would make
      the call again there }
    OrigRax: UInt64;
    Cs, Ss, Ds, Es, Fs, Gs, FsBase, GsBase: UInt64;
    Dr0, Dr1, Dr2, Dr3, Dr6, Dr7: UInt64;
    Floats: array[0..159] of Byte;
    Xmm0, Xmm1, Xmm2, Xmm3, Xmm4, Xmm5, Xmm6, Xmm7: TM128;
    MoreFloats: array[0..223] of Byte;
  end;

  TExceptionRecord = record
    ExceptionCode: Cardinal;
    ExceptionAddress: Pointer;
    NumberParameters: Cardinal;
    ExceptionInformation: array[0..3] of UInt64;
  end;

  TDebugEvent = record
    dwDebugEventCode, dwProcessId, dwThreadId: Cardinal;
    { a program's or a shared object's file }
    Path: string;
    Exception: record
      ExceptionRecord: TExceptionRecord;
      dwFirstChance: Cardinal;
    end;
    CreateProcessInfo: record
      hProcess, hThread: THandle;
      lpBaseOfImage: Pointer;
    end;
    CreateThread: record
      hThread: THandle;
    end;
    ExitThread, ExitProcess: record
      dwExitCode: Cardinal;
    end;
    LoadDll, UnloadDll: record
      lpBaseOfDll: Pointer;
    end;
  end;

const
  EXCEPTION_DEBUG_EVENT = 1;
  CREATE_THREAD_DEBUG_EVENT = 2;
  CREATE_PROCESS_DEBUG_EVENT = 3;
  EXIT_THREAD_DEBUG_EVENT = 4;
  EXIT_PROCESS_DEBUG_EVENT = 5;
  LOAD_DLL_DEBUG_EVENT = 6;
  UNLOAD_DLL_DEBUG_EVENT = 7;
  EXCEPTION_BREAKPOINT = $80000003;
  EXCEPTION_SINGLE_STEP = $80000004;
  DBG_CONTINUE = $00010002;
  DBG_EXCEPTION_NOT_HANDLED = $80010001;
  CONTEXT_FULL = 1;
  CONTEXT_DEBUG_REGISTERS = 2;
  MEM_COMMIT = $1000;
  MEM_RESERVE = $2000;
  MEM_RELEASE = $8000;
  PAGE_READWRITE = 4;
  PAGE_EXECUTE_READWRITE = $40;

type
  { a breakpoint's address and the byte that was there }
  TWrittenByte = TPair<UInt64, Byte>;

var
  { the breakpoints written into the program now: taken out of a child it forks }
  WrittenBytes: function: TArray<TWrittenByte>;
  { StartProgram's program has the debugger's own input and output (a terminal); the pipe is empty then }
  KeepsTerminal: Boolean;

{ Starts AProgram stopped before its first instruction, its stdout and stderr one pipe (APipe, read it to its end), its
  stdin empty; the variables LUMIDBG_... are not passed on. The answer is 0, or the system's error }
function StartProgram(const AProgram: string; const AArguments: TArray<string>; const AFolder: string; out AProcess: Cardinal;
  out APipe: THandle): Integer;
{ False: why is GetLastError's }
function DebugActiveProcess(AProcess: Cardinal): Boolean;
function GetLastError: Integer;
function DebugActiveProcessStop(AProcess: Cardinal): Boolean;
function WaitForDebugEvent(out AEvent: TDebugEvent; ATimeout: Cardinal): Boolean;
function ContinueDebugEvent(AProcess, AThread, AStatus: Cardinal): Boolean;
{ asks for a break: an EXCEPTION_BREAKPOINT event of the main thread, at no breakpoint }
function DebugBreakProcess(AProcess: THandle): LongBool;
function TerminateProcess(AProcess: THandle; ACode: Cardinal): Boolean;

{ the count of suspensions before; Cardinal(-1): no such thread }
function SuspendThread(AThread: THandle): Cardinal;
function ResumeThread(AThread: THandle): Cardinal;
function GetThreadContext(AThread: THandle; var AContext: TContext): Boolean;
function SetThreadContext(AThread: THandle; const AContext: TContext): Boolean;

function ReadProcessMemory(AProcess: THandle; AAddress, ABuffer: Pointer; ASize: PtrUInt; out ADone: PtrUInt): Boolean;
function WriteProcessMemory(AProcess: THandle; AAddress, ABuffer: Pointer; ASize: PtrUInt; out ADone: PtrUInt): Boolean;
function FlushInstructionCache(AProcess: THandle; AAddress: Pointer; ASize: PtrUInt): Boolean; inline;
{ memory in the program, by a system call its stopped thread is made to do; nil: it could not }
function VirtualAllocEx(AProcess: THandle; AAddress: Pointer; ASize: PtrUInt; AType, AProtection: Cardinal): Pointer;
function VirtualFreeEx(AProcess: THandle; AAddress: Pointer; ASize: PtrUInt; AType: Cardinal): Boolean;

function ReadFile(AFile: THandle; out ABuffer; ASize: Cardinal; out ADone: Cardinal; AOverlapped: Pointer): Boolean;

{ a program's file; '' no such process }
function ProgramOf(AProcess: Cardinal): string;
{ a thread's name as the system keeps it (15 bytes at most) }
function ThreadNameOf(AThread: Cardinal): string;
{ a variable the debug information places at AAddress as this thread has it: a threadvar's place there is only its
  first value's. AAddress itself when it is no threadvar; 0 when the thread has none of its own yet }
function ThreadVariable(AThread: THandle; AAddress: UInt64): UInt64;

{ a path of Windows (E:\work\Unit1.pas) as this system has it (/mnt/e/work/Unit1.pas), by the drives mounted here (WSL);
  \ becomes / in any other }
function LocalPath(const APath: string): string;

var
  { Set by the debugger: whether a thread's step is the one over a breakpoint, whose int3 is out until it ends. }
  IsOverBreakpoint: function(AThread: Cardinal): Boolean;

implementation

uses
  BaseUnix, UnixType, InitC, ElfFile;

const
  PtracePeekUser = 3;
  PtracePokeUser = 6;
  PtraceCont = 7;
  PtraceSingleStep = 9;
  PtraceGetRegs = 12;
  PtraceSetRegs = 13;
  PtraceGetFpRegs = 14;
  PtraceSetFpRegs = 15;
  PtraceDetach = 17;
  PtraceGetEventMessage = $4201;
  PtraceGetSignalInfo = $4202;
  PtraceSeize = $4206;
  PtraceInterrupt = $4207;

  EventFork = 1;
  EventVFork = 2;
  EventClone = 3;
  EventExec = 4;
  EventStop = 128;

  { fork, vfork, clone, exec }
  FollowOptions = $02 or $04 or $08 or $10;
  { the program ends with the debugger }
  ExitKill = $100000;

  WaitAll = $40000000;
  O_CLOEXEC = $80000;
  { user.u_debugreg }
  DebugRegisters = 848;

type
  TKernelRegisters = record
    R15, R14, R13, R12, Rbp, Rbx, R11, R10, R9, R8, Rax, Rcx, Rdx, Rsi, Rdi, OrigRax, Rip, Cs, EFlags, Rsp, Ss, FsBase,
      GsBase, Ds, Es, Fs, Gs: UInt64;
  end;

  TKernelFloats = array[0..511] of Byte;

  TSignalInfo = record
    Signal, Error, Code, Padding: Integer;
    Address: UInt64;
    Rest: array[0..103] of Byte;
  end;

  TTracee = class
    Id: Cardinal;
    Stopped: Boolean;
    Suspensions: Integer;
    { given to it when it goes on }
    Signal: Integer;
    { it goes on by one instruction }
    Stepping: Boolean;
    { a stop of its own that came while another one's was told }
    HasStatus: Boolean;
    Status: Integer;
    { where a signal that was told came from: the RTL raises the language's exception for it there, the same one }
    Fault: UInt64;
  end;

  TInternalKind = (ikEntry, ikLoader, ikRaise);
  { a breakpoint of this unit's own }
  TInternal = record
    Kind: TInternalKind;
    Address: UInt64;
    Original: Byte;
  end;

  TModule = record
    Path: string;
    Bias, Base: UInt64;
  end;

var
  ProcessNumber: Cardinal;
  ProgramPath: string;
  Memory: cint = -1;
  Tracees: TObjectDictionary<Cardinal, TTracee>;
  { events made here, told before anything else }
  Waiting: TList<TDebugEvent>;
  Internals: TList<TInternal>;
  Modules: TList<TModule>;
  { its threads are stopped for an event that was told, and are to go on at the next wait }
  Held: Boolean;
  Told: Cardinal;
  { the thread that steps while the others stay }
  Alone: TTracee;
  LoneSteps: Integer;
  BreakAsked: Boolean;
  { the first exec is the program's start }
  Started: Boolean;
  Killed: Boolean;
  LoaderData: UInt64;
  HasRaise: Boolean;
  ThreadVariables: TDictionary<UInt64, Boolean>;
  ThreadModules: Integer;
  RelocateAt, KeyAt: UInt64;

function ptrace(ARequest: clong; AProcess: cint; AAddress, AData: Pointer): clong; cdecl; external 'c' name 'ptrace';
function pread(AFile: cint; ABuffer: Pointer; ASize: csize_t; AOffset: Int64): Int64; cdecl; external 'c' name 'pread64';
function pwrite(AFile: cint; ABuffer: Pointer; ASize: csize_t; AOffset: Int64): Int64; cdecl; external 'c' name 'pwrite64';
function ReadInto(AFile: cint; ABuffer: Pointer; ASize: csize_t): Int64; cdecl; external 'c' name 'read';
function WriteFrom(AFile: cint; ABuffer: Pointer; ASize: csize_t): Int64; cdecl; external 'c' name 'write';
function tgkill(AProcess, AThread, ASignal: cint): cint; cdecl; external 'c' name 'tgkill';
function pipe2(AEnds: pcint; AFlags: cint): cint; cdecl; external 'c' name 'pipe2';
procedure ExitNow(ACode: cint); cdecl; external 'c' name '_exit';

{$REGION 'memory'}
function OpenMemory(AProcess: Cardinal): cint;
begin
  Result := FpOpen(AnsiString('/proc/' + IntToStr(AProcess) + '/mem'), O_RDWR or O_CLOEXEC);
end;

function ReadProcessMemory(AProcess: THandle; AAddress, ABuffer: Pointer; ASize: PtrUInt; out ADone: PtrUInt): Boolean;
begin
  ADone := 0;
  if (Memory < 0) or (PtrUInt(AAddress) > PtrUInt(High(Int64))) then
    Exit(False);
  var Count := pread(Memory, ABuffer, ASize, Int64(PtrUInt(AAddress)));
  if Count > 0 then
    ADone := PtrUInt(Count);
  Result := Count > 0;
end;

function WriteProcessMemory(AProcess: THandle; AAddress, ABuffer: Pointer; ASize: PtrUInt; out ADone: PtrUInt): Boolean;
begin
  ADone := 0;
  if (Memory < 0) or (PtrUInt(AAddress) > PtrUInt(High(Int64))) then
    Exit(False);
  var Count := pwrite(Memory, ABuffer, ASize, Int64(PtrUInt(AAddress)));
  if Count > 0 then
    ADone := PtrUInt(Count);
  Result := Count = Int64(ASize);
end;

function FlushInstructionCache(AProcess: THandle; AAddress: Pointer; ASize: PtrUInt): Boolean;
begin
  Result := True;
end;

function Peek(AAddress: UInt64): UInt64;
begin
  Result := 0;
  var Done: PtrUInt;
  ReadProcessMemory(0, Pointer(AAddress), @Result, 8, Done);
end;

function PeekByte(AAddress: UInt64): Byte;
begin
  Result := 0;
  var Done: PtrUInt;
  ReadProcessMemory(0, Pointer(AAddress), @Result, 1, Done);
end;

procedure PokeByte(AAddress: UInt64; AValue: Byte);
begin
  var Done: PtrUInt;
  WriteProcessMemory(0, Pointer(AAddress), @AValue, 1, Done);
end;

function PeekText(AAddress: UInt64): string;
begin
  var Bytes: RawByteString := '';
  while (AAddress <> 0) and (Length(Bytes) < 4096) do
  begin
    var Value := PeekByte(AAddress + UInt64(Length(Bytes)));
    if Value = 0 then
      Break;
    Bytes := Bytes + AnsiChar(Value);
  end;
  Result := UTF8ToString(Bytes);
end;
{$ENDREGION}

{$REGION 'registers'}
function GetRegisters(AThread: Cardinal; out ARegisters: TKernelRegisters): Boolean;
begin
  Result := ptrace(PtraceGetRegs, AThread, nil, @ARegisters) = 0;
end;

function SetRegisters(AThread: Cardinal; const ARegisters: TKernelRegisters): Boolean;
begin
  Result := ptrace(PtraceSetRegs, AThread, nil, @ARegisters) = 0;
end;

function DebugRegister(AThread: Cardinal; AIndex: Integer): UInt64;
begin
  { an error is told by errno, and -1 is a value too: none of these is -1 }
  Result := UInt64(ptrace(PtracePeekUser, AThread, Pointer(PtrUInt(DebugRegisters + AIndex * 8)), nil));
  if Result = High(UInt64) then
    Result := 0;
end;

procedure SetDebugRegister(AThread: Cardinal; AIndex: Integer; AValue: UInt64);
begin
  ptrace(PtracePokeUser, AThread, Pointer(PtrUInt(DebugRegisters + AIndex * 8)), Pointer(AValue));
end;

function GetThreadContext(AThread: THandle; var AContext: TContext): Boolean;
begin
  var Registers: TKernelRegisters;
  var Tracee: TTracee;
  Result := Tracees.TryGetValue(Cardinal(AThread), Tracee) and Tracee.Stopped and GetRegisters(Tracee.Id, Registers);
  if not Result then
    Exit;
  AContext.EFlags := Cardinal(Registers.EFlags) and not Cardinal($100);
  if Tracee.Stepping then
    AContext.EFlags := AContext.EFlags or $100;
  AContext.Rax := Registers.Rax;
  AContext.Rcx := Registers.Rcx;
  AContext.Rdx := Registers.Rdx;
  AContext.Rbx := Registers.Rbx;
  AContext.Rsp := Registers.Rsp;
  AContext.Rbp := Registers.Rbp;
  AContext.Rsi := Registers.Rsi;
  AContext.Rdi := Registers.Rdi;
  AContext.R8 := Registers.R8;
  AContext.R9 := Registers.R9;
  AContext.R10 := Registers.R10;
  AContext.R11 := Registers.R11;
  AContext.R12 := Registers.R12;
  AContext.R13 := Registers.R13;
  AContext.R14 := Registers.R14;
  AContext.R15 := Registers.R15;
  AContext.Rip := Registers.Rip;
  AContext.OrigRax := Registers.OrigRax;
  AContext.Cs := Registers.Cs;
  AContext.Ss := Registers.Ss;
  AContext.Ds := Registers.Ds;
  AContext.Es := Registers.Es;
  AContext.Fs := Registers.Fs;
  AContext.Gs := Registers.Gs;
  AContext.FsBase := Registers.FsBase;
  AContext.GsBase := Registers.GsBase;
  ptrace(PtraceGetFpRegs, Tracee.Id, nil, @AContext.Floats);
  AContext.Dr0 := DebugRegister(Tracee.Id, 0);
  AContext.Dr1 := DebugRegister(Tracee.Id, 1);
  AContext.Dr2 := DebugRegister(Tracee.Id, 2);
  AContext.Dr3 := DebugRegister(Tracee.Id, 3);
  AContext.Dr6 := DebugRegister(Tracee.Id, 6);
  AContext.Dr7 := DebugRegister(Tracee.Id, 7);
end;

function SetThreadContext(AThread: THandle; const AContext: TContext): Boolean;
begin
  var Registers: TKernelRegisters;
  var Tracee: TTracee;
  Result := Tracees.TryGetValue(Cardinal(AThread), Tracee) and Tracee.Stopped;
  if not Result then
    Exit;
  Tracee.Stepping := AContext.EFlags and $100 <> 0;
  Registers.EFlags := AContext.EFlags and not Cardinal($100);
  Registers.Rax := AContext.Rax;
  Registers.Rcx := AContext.Rcx;
  Registers.Rdx := AContext.Rdx;
  Registers.Rbx := AContext.Rbx;
  Registers.Rsp := AContext.Rsp;
  Registers.Rbp := AContext.Rbp;
  Registers.Rsi := AContext.Rsi;
  Registers.Rdi := AContext.Rdi;
  Registers.R8 := AContext.R8;
  Registers.R9 := AContext.R9;
  Registers.R10 := AContext.R10;
  Registers.R11 := AContext.R11;
  Registers.R12 := AContext.R12;
  Registers.R13 := AContext.R13;
  Registers.R14 := AContext.R14;
  Registers.R15 := AContext.R15;
  Registers.Rip := AContext.Rip;
  Registers.OrigRax := AContext.OrigRax;
  Registers.Cs := AContext.Cs;
  Registers.Ss := AContext.Ss;
  Registers.Ds := AContext.Ds;
  Registers.Es := AContext.Es;
  Registers.Fs := AContext.Fs;
  Registers.Gs := AContext.Gs;
  Registers.FsBase := AContext.FsBase;
  Registers.GsBase := AContext.GsBase;
  Result := SetRegisters(Tracee.Id, Registers);
  var Floats: TKernelFloats;
  if (ptrace(PtraceGetFpRegs, Tracee.Id, nil, @Floats) = 0) and not CompareMem(@Floats, @AContext.Floats, SizeOf(Floats)) then
    ptrace(PtraceSetFpRegs, Tracee.Id, nil, @AContext.Floats);
  if (DebugRegister(Tracee.Id, 7) <> AContext.Dr7) or (DebugRegister(Tracee.Id, 0) <> AContext.Dr0) or
    (DebugRegister(Tracee.Id, 1) <> AContext.Dr1) or (DebugRegister(Tracee.Id, 2) <> AContext.Dr2) or
    (DebugRegister(Tracee.Id, 3) <> AContext.Dr3) then
  begin
    { off while the addresses change: the kernel checks each against the size in the control register }
    SetDebugRegister(Tracee.Id, 7, 0);
    SetDebugRegister(Tracee.Id, 0, AContext.Dr0);
    SetDebugRegister(Tracee.Id, 1, AContext.Dr1);
    SetDebugRegister(Tracee.Id, 2, AContext.Dr2);
    SetDebugRegister(Tracee.Id, 3, AContext.Dr3);
    SetDebugRegister(Tracee.Id, 7, AContext.Dr7);
  end;
  if DebugRegister(Tracee.Id, 6) <> AContext.Dr6 then
    SetDebugRegister(Tracee.Id, 6, AContext.Dr6);
end;

procedure SetAddress(ATracee: TTracee; AAddress: UInt64);
begin
  var Registers: TKernelRegisters;
  if GetRegisters(ATracee.Id, Registers) then
  begin
    Registers.Rip := AAddress;
    SetRegisters(ATracee.Id, Registers);
  end;
end;
{$ENDREGION}

{$REGION 'threads'}
function IsStop(AStatus: Integer): Boolean; inline;
begin
  Result := AStatus and $FF = $7F;
end;

function StopSignal(AStatus: Integer): Integer; inline;
begin
  Result := (AStatus shr 8) and $FF;
end;

function AddTracee(AId: Cardinal): TTracee;
begin
  if not Tracees.TryGetValue(AId, Result) then
  begin
    Result := TTracee.Create;
    Result.Id := AId;
    Tracees.Add(AId, Result);
  end;
end;

{ waits for a thread that was made to stop: at most two seconds, one that is ending may never say more }
function WaitFor(AThread: Cardinal; out AStatus: cint): Boolean;
begin
  var Until_ := GetTickCount64 + 2000;
  var Turn := 0;
  repeat
    AStatus := 0;
    var Answer := FpWaitPid(AThread, AStatus, WNOHANG or WaitAll);
    if Answer = TPid(AThread) then
      Exit(True);
    if Answer < 0 then
      Exit(False);
    Inc(Turn);
    if Turn > 200 then
      Sleep(1);
  until GetTickCount64 > Until_;
  Result := False;
end;

function InternalAt(AAddress: UInt64): Integer;
begin
  for var I := 0 to Internals.Count - 1 do
    if Internals[I].Address = AAddress then
      Exit(I);
  Result := -1;
end;

procedure AddInternal(AKind: TInternalKind; AAddress: UInt64);
begin
  if (AAddress = 0) or (InternalAt(AAddress) >= 0) then
    Exit;
  var Item: TInternal;
  Item.Kind := AKind;
  Item.Address := AAddress;
  Item.Original := PeekByte(AAddress);
  Internals.Add(Item);
  PokeByte(AAddress, $CC);
end;

procedure Release(ATracee: TTracee);
begin
  if not ATracee.Stopped or ATracee.HasStatus or (ATracee.Suspensions > 0) then
    Exit;
  var Registers: TKernelRegisters;
  if (Internals.Count > 0) and GetRegisters(ATracee.Id, Registers) then
  begin
    var Index := InternalAt(Registers.Rip);
    if Index >= 0 then
    begin
      { over a breakpoint of this unit's: the instruction in its place first, the other threads still }
      PokeByte(Registers.Rip, Internals[Index].Original);
      var Status: cint := 0;
      var Late: TArray<Integer> := nil;
      while (ptrace(PtraceSingleStep, ATracee.Id, nil, nil) = 0) and WaitFor(ATracee.Id, Status) and IsStop(Status) and
        (StopSignal(Status) <> SIGTRAP) do
        { a signal came first: given back to it after the step }
        Late := Late + [StopSignal(Status)];
      PokeByte(Registers.Rip, $CC);
      for var Signal in Late do
        tgkill(ProcessNumber, ATracee.Id, Signal);
      if ATracee.Stepping or not IsStop(Status) or (Status shr 16 <> 0) then
      begin
        ATracee.HasStatus := True;
        ATracee.Status := Status;
        Exit;
      end;
    end;
  end;
  if ptrace(if ATracee.Stepping then PtraceSingleStep else PtraceCont, ATracee.Id, nil, Pointer(PtrUInt(ATracee.Signal))) = 0 then
  begin
    ATracee.Stopped := False;
    ATracee.Signal := 0;
  end;
end;

{ every thread stopped; what one was stopped by meanwhile is kept for its turn }
procedure StopAll;
begin
  var Asked: TArray<TTracee> := nil;
  for var Tracee in Tracees.Values do
    if not Tracee.Stopped and (ptrace(PtraceInterrupt, Tracee.Id, nil, nil) = 0) then
      Asked := Asked + [Tracee];
  for var Tracee in Asked do
  begin
    var Status: cint;
    if not WaitFor(Tracee.Id, Status) then
      Continue;
    Tracee.Stopped := True;
    if not IsStop(Status) or (Status shr 16 <> EventStop) then
    begin
      Tracee.HasStatus := True;
      Tracee.Status := Status;
    end;
  end;
  Alone := nil;
end;

function SuspendThread(AThread: THandle): Cardinal;
begin
  var Tracee: TTracee;
  if not Tracees.TryGetValue(Cardinal(AThread), Tracee) then
    Exit(Cardinal(-1));
  if not Tracee.Stopped then
  begin
    var Status: cint;
    if (ptrace(PtraceInterrupt, Tracee.Id, nil, nil) <> 0) or not WaitFor(Tracee.Id, Status) then
      Exit(Cardinal(-1));
    Tracee.Stopped := True;
    if not IsStop(Status) or (Status shr 16 <> EventStop) then
    begin
      Tracee.HasStatus := True;
      Tracee.Status := Status;
    end;
  end;
  Result := Tracee.Suspensions;
  Inc(Tracee.Suspensions);
end;

function ResumeThread(AThread: THandle): Cardinal;
begin
  var Tracee: TTracee;
  if not Tracees.TryGetValue(Cardinal(AThread), Tracee) then
    Exit(Cardinal(-1));
  Result := Tracee.Suspensions;
  if Tracee.Suspensions > 0 then
    Dec(Tracee.Suspensions);
  { the program runs: this thread with it (held for an event, they all go on together) }
  if (Tracee.Suspensions = 0) and (Told = 0) and not Held then
    Release(Tracee);
end;
{$ENDREGION}

{$REGION 'the modules'}
function NewEvent(ACode: Cardinal): TDebugEvent;
begin
  Result := Default(TDebugEvent);
  Result.dwDebugEventCode := ACode;
  Result.dwProcessId := ProcessNumber;
  Result.dwThreadId := ProcessNumber;
end;

{ a value of the kernel's list for the program (AT_...); 0 it is not there }
function AuxiliaryValue(AKind: UInt64): UInt64;
begin
  Result := 0;
  var File_ := FpOpen(AnsiString('/proc/' + IntToStr(ProcessNumber) + '/auxv'), O_RDONLY or O_CLOEXEC);
  if File_ < 0 then
    Exit;
  var Pair: array[0..1] of UInt64;
  while ReadInto(File_, @Pair, SizeOf(Pair)) = SizeOf(Pair) do
    if Pair[0] = AKind then
    begin
      Result := Pair[1];
      Break;
    end;
  FpClose(File_);
end;

{ the loader's list (r_debug), found from the program's headers in its memory; 0 a program without a loader }
function FindLoaderData: UInt64;
begin
  Result := 0;
  var Headers := AuxiliaryValue(3);
  var Count := AuxiliaryValue(5);
  var Size := AuxiliaryValue(4);
  if (Headers = 0) or (Size < 56) then
    Exit;
  var Bias: UInt64 := 0;
  var Dynamic: UInt64 := 0;
  for var I := 0 to Integer(Count) - 1 do
  begin
    var At := Headers + UInt64(I) * Size;
    case Cardinal(Peek(At)) of
      2: Dynamic := Peek(At + 16);
      6: Bias := Headers - Peek(At + 16);
    end;
  end;
  if Dynamic = 0 then
    Exit;
  for var I := 0 to 255 do
  begin
    var Tag := Peek(Dynamic + Bias + UInt64(I) * 16);
    if Tag = 0 then
      Break;
    if Tag = 21 then
      Exit(Peek(Dynamic + Bias + UInt64(I) * 16 + 8));
  end;
end;

{ the exceptions of the language: the routine every raise goes through, in the program or in the RTL's package }
procedure FindRaise(const AFile: TElfFile; ABias: UInt64);
begin
  if HasRaise then
    Exit;
  var At := AFile.Symbol('fpc_raiseexception');
  if At = 0 then
    Exit;
  HasRaise := True;
  AddInternal(ikRaise, At + ABias);
end;

{ the shared objects loaded and gone since the last time, as events }
procedure CompareModules(AThread: Cardinal);
begin
  if LoaderData = 0 then
    LoaderData := FindLoaderData;
  if LoaderData = 0 then
    Exit;
  var Now_ := TList<TModule>.Create;
  try
    { the first is the program }
    var Item := Peek(Peek(LoaderData + 8) + 24);
    while (Item <> 0) and (Now_.Count < 4096) do
    begin
      var Module := Default(TModule);
      Module.Bias := Peek(Item);
      Module.Path := PeekText(Peek(Item + 8));
      { the kernel's own (linux-vdso) has no file }
      if Module.Path.Contains('/') then
        Now_.Add(Module);
      Item := Peek(Item + 24);
    end;
    for var I := Modules.Count - 1 downto 1 do
    begin
      var IsThere := False;
      for var Module in Now_ do
        IsThere := IsThere or (Module.Bias = Modules[I].Bias) and (Module.Path = Modules[I].Path);
      if IsThere then
        Continue;
      var Event := NewEvent(UNLOAD_DLL_DEBUG_EVENT);
      Event.dwThreadId := AThread;
      Event.Path := Modules[I].Path;
      Event.UnloadDll.lpBaseOfDll := Pointer(Modules[I].Base);
      Waiting.Add(Event);
      Modules.Delete(I);
    end;
    for var Module in Now_ do
    begin
      var IsKnown := False;
      for var Known in Modules do
        IsKnown := IsKnown or (Module.Bias = Known.Bias) and (Module.Path = Known.Path);
      if IsKnown then
        Continue;
      var Added := Module;
      Added.Base := Module.Bias;
      var Elf := autofree TElfFile.Create;
      if Elf.Open(Module.Path) then
      begin
        Added.Base := Module.Bias + Elf.LowAddress;
        if ExtractFileName(Module.Path).StartsWith('librtl') then
          FindRaise(Elf, Module.Bias);
      end;
      Modules.Add(Added);
      var Event := NewEvent(LOAD_DLL_DEBUG_EVENT);
      Event.dwThreadId := AThread;
      Event.Path := Added.Path;
      Event.LoadDll.lpBaseOfDll := Pointer(Added.Base);
      Waiting.Add(Event);
    end;
  finally
    Now_.Free;
  end;
end;

{ the program's own module, its first event }
procedure TellProgram(AThread: Cardinal);
begin
  var Module := Default(TModule);
  Module.Path := ProgramPath;
  var Elf := autofree TElfFile.Create;
  if Elf.Open(ProgramPath) then
  begin
    Module.Bias := AuxiliaryValue(9) - Elf.Entry;
    Module.Base := Module.Bias + Elf.LowAddress;
  end;
  Modules.Add(Module);
  FindRaise(Elf, Module.Bias);
  var Event := NewEvent(CREATE_PROCESS_DEBUG_EVENT);
  Event.dwThreadId := AThread;
  Event.Path := ProgramPath;
  Event.CreateProcessInfo.hProcess := THandle(ProcessNumber);
  Event.CreateProcessInfo.hThread := THandle(AThread);
  Event.CreateProcessInfo.lpBaseOfImage := Pointer(Module.Base);
  Waiting.Add(Event);
end;

{ the loader calls an empty routine of its own when its list changed: a breakpoint there }
procedure WatchLoader;
begin
  if LoaderData <> 0 then
    AddInternal(ikLoader, Peek(LoaderData + 16));
end;

function Exception_(ACode: Cardinal; AAddress: UInt64; AThread: Cardinal): TDebugEvent;
begin
  Result := NewEvent(EXCEPTION_DEBUG_EVENT);
  Result.dwThreadId := AThread;
  Result.Exception.dwFirstChance := 1;
  Result.Exception.ExceptionRecord.ExceptionCode := ACode;
  Result.Exception.ExceptionRecord.ExceptionAddress := Pointer(AAddress);
end;
{$ENDREGION}

{$REGION 'the events'}
{ a child the program made: let go of. A forked one has the breakpoints in its own copy of the memory; one that shares
  the memory (vfork, posix_spawn) runs only libc's code until its exec }
procedure LetGoOfChild(AChild: Cardinal; AShares: Boolean);
begin
  var Status: cint;
  if not WaitFor(AChild, Status) then
    Exit;
  if not AShares then
  begin
    var Its := OpenMemory(AChild);
    if Its >= 0 then
    begin
      var Bytes: TArray<TWrittenByte> := nil;
      if Assigned(WrittenBytes) then
        Bytes := WrittenBytes();
      for var Item in Internals do
        Bytes := Bytes + [TWrittenByte.Create(Item.Address, Item.Original)];
      for var Item in Bytes do
      begin
        var Value := Item.Value;
        pwrite(Its, @Value, 1, Int64(Item.Key));
      end;
      FpClose(Its);
    end;
  end;
  ptrace(PtraceDetach, AChild, nil, nil);
end;

{ what a thread's stop means: True with an event to tell; False: nothing, it goes on }
function Understand(ATracee: TTracee; AStatus: Integer; out AEvent: TDebugEvent): Boolean;
begin
  Result := False;
  AEvent := Default(TDebugEvent);
  if not IsStop(AStatus) then
  begin
    { gone: its exit code, or the signal it was ended by as a shell tells it }
    var Code := if AStatus and $7F = 0 then (AStatus shr 8) and $FF else 128 + (AStatus and $7F);
    if Killed and (AStatus and $7F = SIGKILL) then
      Code := 1;
    AEvent := NewEvent(if ATracee.Id = ProcessNumber then EXIT_PROCESS_DEBUG_EVENT else EXIT_THREAD_DEBUG_EVENT);
    AEvent.dwThreadId := ATracee.Id;
    AEvent.ExitThread.dwExitCode := Code;
    AEvent.ExitProcess.dwExitCode := Code;
    Tracees.Remove(ATracee.Id);
    Exit(True);
  end;

  var Message_: UInt64 := 0;
  case AStatus shr 16 of
    EventFork, EventVFork:
      begin
        ptrace(PtraceGetEventMessage, ATracee.Id, nil, @Message_);
        LetGoOfChild(Cardinal(Message_), AStatus shr 16 = EventVFork);
        Exit;
      end;
    EventClone:
      begin
        ptrace(PtraceGetEventMessage, ATracee.Id, nil, @Message_);
        var Added: TTracee;
        if not Tracees.TryGetValue(Cardinal(Message_), Added) then
        begin
          Added := AddTracee(Cardinal(Message_));
          var Status: cint;
          Added.Stopped := WaitFor(Added.Id, Status);
          if Added.Stopped and not IsStop(Status) then
          begin
            Added.HasStatus := True;
            Added.Status := Status;
          end;
        end;
        AEvent := NewEvent(CREATE_THREAD_DEBUG_EVENT);
        AEvent.dwThreadId := Added.Id;
        AEvent.CreateThread.hThread := THandle(Added.Id);
        Exit(True);
      end;
    EventExec:
      begin
        if Memory >= 0 then
          FpClose(Memory);
        Memory := OpenMemory(ProcessNumber);
        Internals.Clear;
        { a program that turns into another one is not followed }
        if Started then
          Exit;
        Started := True;
        TellProgram(ATracee.Id);
        AddInternal(ikEntry, AuxiliaryValue(9));
        AEvent := Waiting.ExtractAt(0);
        Exit(True);
      end;
    EventStop:
      begin
        if not BreakAsked then
          Exit;
        BreakAsked := False;
        var Registers: TKernelRegisters;
        GetRegisters(ATracee.Id, Registers);
        AEvent := Exception_(EXCEPTION_BREAKPOINT, Registers.Rip, ATracee.Id);
        Exit(True);
      end;
  end;

  var Signal := StopSignal(AStatus);
  var Info := Default(TSignalInfo);
  ptrace(PtraceGetSignalInfo, ATracee.Id, nil, @Info);
  var Registers: TKernelRegisters;
  if not GetRegisters(ATracee.Id, Registers) then
    Exit;
  if (Signal = SIGTRAP) and (Info.Code > 0) then
  begin
    ATracee.Stepping := False;
    { TRAP_TRACE, TRAP_HWBKPT }
    if (Info.Code = 2) or (Info.Code = 4) then
    begin
      AEvent := Exception_(EXCEPTION_SINGLE_STEP, Registers.Rip, ATracee.Id);
      Exit(True);
    end;
    var Address := Registers.Rip - 1;
    var Index := InternalAt(Address);
    if Index < 0 then
    begin
      if PeekByte(Address) <> $CC then
      begin
        { taken out while this thread waited for its turn: the instruction is there again }
        SetAddress(ATracee, Address);
        Exit;
      end;
      AEvent := Exception_(EXCEPTION_BREAKPOINT, Address, ATracee.Id);
      Exit(True);
    end;
    case Internals[Index].Kind of
      ikEntry:
        begin
          PokeByte(Address, Internals[Index].Original);
          Internals.Delete(Index);
          SetAddress(ATracee, Address);
          CompareModules(ATracee.Id);
          WatchLoader;
          Waiting.Add(Exception_(EXCEPTION_BREAKPOINT, Address, ATracee.Id));
        end;
      ikLoader:
        begin
          { the routine is empty: back to its caller }
          Registers.Rip := Peek(Registers.Rsp);
          Registers.Rsp := Registers.Rsp + 8;
          SetRegisters(ATracee.Id, Registers);
          CompareModules(ATracee.Id);
        end;
      ikRaise:
        begin
          { its arguments: the object, the address of the raise }
          SetAddress(ATracee, Address);
          var IsTold := (ATracee.Fault <> 0) and (ATracee.Fault = Registers.Rsi);
          ATracee.Fault := 0;
          if IsTold then
            Exit;
          AEvent := Exception_($E0465043, Registers.Rsi, ATracee.Id);
          AEvent.Exception.ExceptionRecord.NumberParameters := 2;
          AEvent.Exception.ExceptionRecord.ExceptionInformation[1] := Registers.Rdi;
          Exit(True);
        end;
    end;
    if Waiting.Count > 0 then
    begin
      AEvent := Waiting.ExtractAt(0);
      Exit(True);
    end;
    Exit;
  end;

  ATracee.Signal := Signal;
  var Code: Cardinal := 0;
  case Signal of
    SIGSEGV: Code := $C0000005;
    SIGBUS: Code := $C0000006;
    SIGILL: Code := $C000001D;
    SIGABRT: Code := $40000015;
    SIGFPE:
      case Info.Code of
        1: Code := $C0000094;
        2: Code := $C0000095;
        3: Code := $C000008E;
        4: Code := $C0000091;
        5: Code := $C0000093;
        6: Code := $C000008F;
      else
        Code := $C0000090;
      end;
  end;
  { any other signal, and one of these sent by a program, is the program's business }
  if (Code = 0) or (Info.Code <= 0) and (Signal <> SIGABRT) then
    Exit;
  ATracee.Fault := Registers.Rip;
  AEvent := Exception_(Code, Registers.Rip, ATracee.Id);
  AEvent.Exception.ExceptionRecord.NumberParameters := 2;
  AEvent.Exception.ExceptionRecord.ExceptionInformation[1] := Info.Address;
  Result := True;
end;

{ The threads go on: one that steps, alone - a breakpoint is out of its place while it is stepped over. All of them when it
  is about to call the system (it may wait for another thread). A step through the program lets the others run now and then
  too, for it may spin for one; a step over a breakpoint never does: they would all pass the place meanwhile. }
procedure GoOn;
begin
  Held := False;
  Told := 0;
  Alone := nil;
  var Stepper: TTracee := nil;
  var IsOver := False;
  for var Tracee in Tracees.Values do
    if Tracee.Stepping and Tracee.Stopped and not Tracee.HasStatus and (Tracee.Suspensions = 0) then
    begin
      IsOver := Assigned(IsOverBreakpoint) and IsOverBreakpoint(Tracee.Id);
      if IsOver or (Stepper = nil) then
        Stepper := Tracee;
      if IsOver then
        Break;
    end;
  if Stepper <> nil then
  begin
    if not IsOver then
      Inc(LoneSteps);
    var Registers: TKernelRegisters;
    if (IsOver or (LoneSteps mod 64 <> 0)) and GetRegisters(Stepper.Id, Registers)
      and (Peek(Registers.Rip) and $FFFF <> $050F) then
      Alone := Stepper;
  end;
  if Alone <> nil then
    Release(Alone)
  else
    for var Tracee in Tracees.Values.ToArray do
      Release(Tracee);
end;

function WaitForDebugEvent(out AEvent: TDebugEvent; ATimeout: Cardinal): Boolean;
begin
  AEvent := Default(TDebugEvent);
  if ProcessNumber = 0 then
    Exit(False);
  var Tell := function(const AWhat: TDebugEvent): Boolean
    begin
      StopAll;
      Held := False;
      Told := AWhat.dwThreadId;
      Result := True;
    end;
  var Until_ := GetTickCount64 + ATimeout;
  var Turn := 0;
  while True do
  begin
    if Waiting.Count > 0 then
    begin
      AEvent := Waiting.ExtractAt(0);
      Exit(Tell(AEvent));
    end;
    { a stop that waited for its turn }
    if Alone = nil then
    begin
      var Next: TTracee := nil;
      for var Tracee in Tracees.Values do
        if Tracee.HasStatus and (Tracee.Suspensions = 0) then
        begin
          Next := Tracee;
          Break;
        end;
      if Next <> nil then
      begin
        Next.HasStatus := False;
        if Understand(Next, Next.Status, AEvent) then
          Exit(Tell(AEvent));
        if not Held then
          Release(Next);
        Continue;
      end;
    end;
    if Held then
    begin
      GoOn;
      Continue;
    end;

    var Status: cint := 0;
    var Id := FpWaitPid(-1, Status, WNOHANG or WaitAll);
    if Id > 0 then
    begin
      Turn := 0;
      var Tracee: TTracee;
      if not Tracees.TryGetValue(Cardinal(Id), Tracee) then
      begin
        { a new thread that stopped before its maker told of it }
        if IsStop(Status) then
          AddTracee(Cardinal(Id)).Stopped := True;
        Continue;
      end;
      Tracee.Stopped := True;
      var WasAlone := Alone = Tracee;
      if Understand(Tracee, Status, AEvent) then
        Exit(Tell(AEvent));
      if WasAlone then
        { nothing to tell of the one that steps (a signal): on with it }
        Held := True
      else
        Release(Tracee);
      Continue;
    end;
    if GetTickCount64 >= Until_ then
      Exit(False);
    Inc(Turn);
    if Turn > 2000 then
      Sleep(1);
  end;
end;

function ContinueDebugEvent(AProcess, AThread, AStatus: Cardinal): Boolean;
begin
  var Tracee: TTracee;
  if (AStatus = DBG_CONTINUE) and Tracees.TryGetValue(AThread, Tracee) then
    Tracee.Signal := 0;
  Held := True;
  Result := True;
end;

function DebugBreakProcess(AProcess: THandle): LongBool;
begin
  var Main: TTracee;
  if not Tracees.TryGetValue(ProcessNumber, Main) then
    Exit(False);
  if not Main.Stopped and (ptrace(PtraceInterrupt, Main.Id, nil, nil) = 0) then
  begin
    BreakAsked := True;
    Exit(True);
  end;
  { it stands already (held, or ended before the others) }
  var Registers := Default(TKernelRegisters);
  GetRegisters(Main.Id, Registers);
  Waiting.Add(Exception_(EXCEPTION_BREAKPOINT, Registers.Rip, Main.Id));
  Result := True;
end;

function TerminateProcess(AProcess: THandle; ACode: Cardinal): Boolean;
begin
  Killed := True;
  Result := FpKill(TPid(AProcess), SIGKILL) = 0;
end;
{$ENDREGION}

{$REGION 'start, attach, detach'}
procedure Begin_(AProcess: Cardinal; const AProgram: string);
begin
  ProcessNumber := AProcess;
  ProgramPath := AProgram;
  AddTracee(AProcess);
end;

function StartProgram(const AProgram: string; const AArguments: TArray<string>; const AFolder: string; out AProcess: Cardinal;
  out APipe: THandle): Integer;
begin
  AProcess := 0;
  APipe := THandle(-1);
  { everything the child needs, made before it: it may only make system calls }
  var Texts: TArray<RawByteString> := [UTF8Encode(AProgram)];
  for var Argument in AArguments do
    Texts := Texts + [UTF8Encode(Argument)];
  var Variables: TArray<RawByteString> := nil;
  for var I := 1 to GetEnvironmentVariableCount do
  begin
    var Pair := GetEnvironmentString(I);
    if not string(Pair).StartsWith('LUMIDBG_') then
      Variables := Variables + [UTF8Encode(string(Pair))];
  end;
  var ArgumentList, VariableList: TArray<PAnsiChar>;
  SetLength(ArgumentList, Length(Texts) + 1);
  for var I := 0 to High(Texts) do
    ArgumentList[I] := PAnsiChar(Texts[I]);
  SetLength(VariableList, Length(Variables) + 1);
  for var I := 0 to High(Variables) do
    VariableList[I] := PAnsiChar(Variables[I]);
  var Folder: RawByteString := UTF8Encode(AFolder);

  var Output_, Go, Failure: array[0..1] of cint;
  if (pipe2(@Output_, O_CLOEXEC) <> 0) or (pipe2(@Go, O_CLOEXEC) <> 0) or (pipe2(@Failure, O_CLOEXEC) <> 0) then
    Exit(cerrno);
  var Nothing_ := FpOpen(AnsiString('/dev/null'), O_RDWR or O_CLOEXEC);
  var Child := FpFork;
  if Child < 0 then
    Exit(fpgeterrno);
  if Child = 0 then
  begin
    var Letter: Byte := 0;
    { until the debugger has it }
    FpClose(Go[1]);
    ReadInto(Go[0], @Letter, 1);
    if KeepsTerminal then
    begin
      { the debugger passes them over; ignored signals would stay so in the program }
      FpSignal(SIGINT, SignalHandler(SIG_DFL));
      FpSignal(SIGQUIT, SignalHandler(SIG_DFL));
      FpSignal(SIGPIPE, SignalHandler(SIG_DFL));
    end
    else
    begin
      FpDup2(Nothing_, 0);
      FpDup2(Output_[1], 1);
      FpDup2(Output_[1], 2);
    end;
    var Error: cint := 0;
    if (Folder <> '') and (FpChdir(PAnsiChar(Folder)) <> 0) then
      Error := fpgeterrno;
    if Error = 0 then
    begin
      FpExecve(ArgumentList[0], PPAnsiChar(@ArgumentList[0]), PPAnsiChar(@VariableList[0]));
      Error := fpgeterrno;
    end;
    WriteFrom(Failure[1], @Error, SizeOf(Error));
    ExitNow(127);
  end;
  FpClose(Nothing_);
  FpClose(Output_[1]);
  FpClose(Go[0]);
  FpClose(Failure[1]);
  Result := 0;
  if ptrace(PtraceSeize, Child, nil, Pointer(PtrUInt(FollowOptions or ExitKill))) <> 0 then
  begin
    Result := cerrno;
    FpKill(Child, SIGKILL);
  end;
  var Letter: Byte := 0;
  WriteFrom(Go[1], @Letter, 1);
  FpClose(Go[1]);
  { closed by the exec that worked }
  var Error: cint := 0;
  if (Result = 0) and (ReadInto(Failure[0], @Error, SizeOf(Error)) = SizeOf(Error)) then
    Result := Error;
  FpClose(Failure[0]);
  if Result <> 0 then
  begin
    FpClose(Output_[0]);
    var Status: cint := 0;
    FpWaitPid(Child, Status, WaitAll);
    Exit;
  end;
  AProcess := Cardinal(Child);
  APipe := THandle(Output_[0]);
  Begin_(AProcess, AProgram);
end;

function ProgramOf(AProcess: Cardinal): string;
begin
  Result := string(FpReadLink(AnsiString('/proc/' + IntToStr(AProcess) + '/exe')));
end;

{ the process's threads }
function ThreadsOf(AProcess: Cardinal): TArray<Cardinal>;
begin
  Result := nil;
  var Found: TSearchRec;
  if FindFirst('/proc/' + IntToStr(AProcess) + '/task/*', faDirectory, Found) = 0 then
  begin
    repeat
      var Id := StrToIntDef(Found.Name, 0);
      if Id > 0 then
        Result := Result + [Cardinal(Id)];
    until FindNext(Found) <> 0;
    FindClose(Found);
  end;
end;

function DebugActiveProcess(AProcess: Cardinal): Boolean;
begin
  Result := False;
  if ptrace(PtraceSeize, AProcess, nil, Pointer(PtrUInt(FollowOptions))) <> 0 then
    Exit;
  Started := True;
  Begin_(AProcess, ProgramOf(AProcess));
  { the others, until no new one came meanwhile }
  var IsNew: Boolean;
  repeat
    IsNew := False;
    for var Id in ThreadsOf(AProcess) do
      if not Tracees.ContainsKey(Id) and (ptrace(PtraceSeize, Id, nil, Pointer(PtrUInt(FollowOptions))) = 0) then
      begin
        AddTracee(Id);
        IsNew := True;
      end;
  until not IsNew;
  Memory := OpenMemory(AProcess);
  Told := AProcess;
  StopAll;
  TellProgram(AProcess);
  for var Id in Tracees.Keys do
    if Id <> AProcess then
    begin
      var Event := NewEvent(CREATE_THREAD_DEBUG_EVENT);
      Event.dwThreadId := Id;
      Event.CreateThread.hThread := THandle(Id);
      Waiting.Add(Event);
    end;
  CompareModules(AProcess);
  WatchLoader;
  DebugBreakProcess(THandle(AProcess));
  Result := True;
end;

function GetLastError: Integer;
begin
  Result := cerrno;
end;

function DebugActiveProcessStop(AProcess: Cardinal): Boolean;
begin
  StopAll;
  for var Item in Internals do
    PokeByte(Item.Address, Item.Original);
  Internals.Clear;
  for var Tracee in Tracees.Values do
  begin
    { a breakpoint it hit and has not been told of: its instruction is there again }
    if Tracee.HasStatus and IsStop(Tracee.Status) and (Tracee.Status shr 16 = 0) then
    begin
      var Registers: TKernelRegisters;
      var Info := Default(TSignalInfo);
      ptrace(PtraceGetSignalInfo, Tracee.Id, nil, @Info);
      if StopSignal(Tracee.Status) <> SIGTRAP then
        Tracee.Signal := StopSignal(Tracee.Status)
      else if (Info.Code <> 2) and (Info.Code <> 4) and GetRegisters(Tracee.Id, Registers) and (PeekByte(Registers.Rip - 1) <> $CC) then
        SetAddress(Tracee, Registers.Rip - 1);
    end;
    SetDebugRegister(Tracee.Id, 7, 0);
    ptrace(PtraceDetach, Tracee.Id, nil, Pointer(PtrUInt(Tracee.Signal)));
  end;
  Tracees.Clear;
  ProcessNumber := 0;
  Result := True;
end;
{$ENDREGION}

{$REGION 'system calls in the program'}
{ a system call made by the thread the event is of }
function CallSystem(ANumber: UInt64; const AArguments: array of UInt64; out AAnswer: Int64): Boolean;
begin
  Result := False;
  AAnswer := -1;
  var Tracee: TTracee;
  if not Tracees.TryGetValue(if Told <> 0 then Told else ProcessNumber, Tracee) or not Tracee.Stopped then
    Exit;
  var Saved: TKernelRegisters;
  if not GetRegisters(Tracee.Id, Saved) then
    Exit;
  var Before: Word;
  var Done: PtrUInt;
  if not ReadProcessMemory(0, Pointer(Saved.Rip), @Before, 2, Done) or (Done <> 2) then
    Exit;
  var Instruction: Word := $050F;
  WriteProcessMemory(0, Pointer(Saved.Rip), @Instruction, 2, Done);
  var Registers := Saved;
  Registers.OrigRax := High(UInt64);
  Registers.Rax := ANumber;
  Registers.Rdi := AArguments[0];
  Registers.Rsi := AArguments[1];
  if Length(AArguments) > 2 then
  begin
    Registers.Rdx := AArguments[2];
    Registers.R10 := AArguments[3];
    Registers.R8 := AArguments[4];
    Registers.R9 := AArguments[5];
  end;
  SetRegisters(Tracee.Id, Registers);
  var Status: cint := 0;
  var Late: TArray<Integer> := nil;
  while (ptrace(PtraceSingleStep, Tracee.Id, nil, nil) = 0) and WaitFor(Tracee.Id, Status) and IsStop(Status) do
  begin
    if (StopSignal(Status) = SIGTRAP) and (Status shr 16 = 0) then
    begin
      Result := GetRegisters(Tracee.Id, Registers);
      AAnswer := Int64(Registers.Rax);
      Break;
    end;
    if Status shr 16 = 0 then
      Late := Late + [StopSignal(Status)];
  end;
  WriteProcessMemory(0, Pointer(Saved.Rip), @Before, 2, Done);
  SetRegisters(Tracee.Id, Saved);
  for var Signal in Late do
    tgkill(ProcessNumber, Tracee.Id, Signal);
  if not IsStop(Status) then
  begin
    Tracee.HasStatus := True;
    Tracee.Status := Status;
  end;
end;

function VirtualAllocEx(AProcess: THandle; AAddress: Pointer; ASize: PtrUInt; AType, AProtection: Cardinal): Pointer;
begin
  var Answer: Int64;
  var NoFile := High(UInt64);
  { mmap: private, of no file }
  if CallSystem(9, [0, ASize, if AProtection = PAGE_EXECUTE_READWRITE then 7 else 3, $22, NoFile, 0], Answer) and
    (Answer > 0) then
    Result := Pointer(PtrUInt(Answer))
  else
    Result := nil;
end;

function VirtualFreeEx(AProcess: THandle; AAddress: Pointer; ASize: PtrUInt; AType: Cardinal): Boolean;
begin
  var Answer: Int64;
  { munmap: what lumidbg gives back is one page }
  Result := CallSystem(11, [PtrUInt(AAddress), if ASize = 0 then 4096 else ASize], Answer) and (Answer = 0);
end;
{$ENDREGION}

function ReadFile(AFile: THandle; out ABuffer; ASize: Cardinal; out ADone: Cardinal; AOverlapped: Pointer): Boolean;
begin
  var Count: Int64;
  repeat
    Count := ReadInto(cint(AFile), @ABuffer, ASize);
  until (Count >= 0) or (cerrno <> ESysEINTR);
  ADone := if Count > 0 then Cardinal(Count) else 0;
  Result := Count >= 0;
end;

function ThreadNameOf(AThread: Cardinal): string;
begin
  Result := '';
  var File_ := FpOpen(AnsiString(Format('/proc/%d/task/%d/comm', [ProcessNumber, AThread])), O_RDONLY or O_CLOEXEC);
  if File_ < 0 then
    Exit;
  var Bytes: array[0..63] of AnsiChar;
  var Count := ReadInto(File_, @Bytes, SizeOf(Bytes));
  FpClose(File_);
  if Count > 0 then
  begin
    var Text: RawByteString;
    SetString(Text, PAnsiChar(@Bytes), Count);
    Result := TrimRight(UTF8ToString(Text));
  end;
end;

{$REGION 'threadvars'}
{ the units' lists of their threadvars, and what finds a thread's block, from the modules' symbols }
procedure ReadThreadVariables;
begin
  while ThreadModules < Modules.Count do
  begin
    var Module := Modules[ThreadModules];
    Inc(ThreadModules);
    { the system's have none, and are large }
    if Module.Path.StartsWith('/lib') or Module.Path.StartsWith('/usr/lib') then
      Continue;
    var Elf := autofree TElfFile.Create;
    if not Elf.Open(Module.Path) then
      Continue;
    for var List in Elf.SymbolsWith('THREADVARLIST_') do
    begin
      var At := List.Key + Module.Bias;
      for var I := 0 to 4095 do
      begin
        var Variable := Peek(At + UInt64(I) * 16);
        if Variable = 0 then
          Break;
        ThreadVariables.AddOrSetValue(Variable, True);
      end;
    end;
    if RelocateAt = 0 then
    begin
      RelocateAt := Elf.Symbol('FPC_THREADVAR_RELOCATE');
      if RelocateAt <> 0 then
        RelocateAt := RelocateAt + Module.Bias;
    end;
    if KeyAt = 0 then
    begin
      KeyAt := Elf.Symbol('U_$CTHREADS_$$_TLSKEY');
      if KeyAt <> 0 then
        KeyAt := KeyAt + Module.Bias;
    end;
  end;
end;

{ what the thread keeps under a key (pthread_getspecific), by the places libc tells its debuggers }
function ThreadSpecific(AThread: THandle; AKey: Cardinal): UInt64;
begin
  Result := 0;
  var Registers: TKernelRegisters;
  if not GetRegisters(Cardinal(AThread), Registers) then
    Exit;
  for var Module in Modules do
  begin
    if not ExtractFileName(Module.Path).StartsWith('libc.so') and not ExtractFileName(Module.Path).StartsWith('libpthread') then
      Continue;
    var Elf := autofree TElfFile.Create;
    if not Elf.Open(Module.Path) then
      Continue;
    { each is a size in bits, a count and an offset }
    var Specific := Elf.Symbol('_thread_db_pthread_specific');
    var Data := Elf.Symbol('_thread_db_pthread_key_data_data');
    var Level := Elf.Symbol('_thread_db_pthread_key_data_level2_data');
    var Size := Elf.Symbol('_thread_db_sizeof_pthread_key_data');
    if (Specific = 0) or (Data = 0) or (Level = 0) or (Size = 0) then
      Continue;
    var Offset := function(ASymbol: UInt64): UInt64
      begin
        Result := Peek(ASymbol + Module.Bias + 8) and $FFFFFFFF;
      end;
    var PerBlock := Cardinal(Peek(Level + Module.Bias) shr 32);
    if PerBlock = 0 then
      Exit;
    var Block := Peek(Registers.FsBase + Offset(Specific) + UInt64(AKey div PerBlock) * 8);
    if Block = 0 then
      Exit;
    var ItemSize := Peek(Size + Module.Bias) and $FFFFFFFF;
    Exit(Peek(Block + Offset(Level) + UInt64(AKey mod PerBlock) * ItemSize + Offset(Data)));
  end;
end;

function ThreadVariable(AThread: THandle; AAddress: UInt64): UInt64;
begin
  ReadThreadVariables;
  { its number is before its first value, which the debug information names }
  if not ThreadVariables.ContainsKey(AAddress - 8) then
    Exit(AAddress);
  { without threads the first value is the only one }
  if (RelocateAt = 0) or (Peek(RelocateAt) = 0) or (KeyAt = 0) then
    Exit(AAddress);
  Result := ThreadSpecific(AThread, Cardinal(Peek(KeyAt)));
  if Result <> 0 then
    Result := Result + (Peek(AAddress - 8) and $FFFFFFFF);
end;
{$ENDREGION}

var
  { a drive's letter and where it is mounted }
  Drives: TStringList;

function LocalPath(const APath: string): string;
begin
  Result := APath.Replace('\', '/');
  if (Length(APath) < 2) or (APath[2] <> ':') then
    Exit;
  if Drives = nil then
  begin
    Drives := TStringList.Create;
    try
      var Mounts := autofree TStringList.Create;
      Mounts.LoadFromFile('/proc/self/mounts');
      for var Line in Mounts do
      begin
        { "E:\134 /mnt/e 9p ...", or the drive in the options: "drvfs /mnt/e 9p ...;path=E:\134;..." }
        var Fields := string(Line).Split([' ']);
        if Length(Fields) < 4 then
          Continue;
        var Drive := Fields[0];
        var At := Pos('path=', Fields[3]);
        if (Length(Drive) < 2) or (Drive[2] <> ':') then
          Drive := if At > 0 then Copy(Fields[3], At + 5, 2) else '';
        if (Length(Drive) >= 2) and (Drive[2] = ':') and (Drives.IndexOfName(UpCase(Drive[1])) < 0) then
          Drives.Add(UpCase(Drive[1]) + '=' + Fields[1].Replace('\040', ' '));
      end;
    except
      { no list of mounts: the usual place }
    end;
  end;
  var Mounted := Drives.Values[UpCase(APath[1])];
  if Mounted = '' then
    Mounted := '/mnt/' + LowerCase(APath[1]);
  Result := ExcludeTrailingPathDelimiter(Mounted) + Copy(Result, 3, MaxInt);
end;

initialization
  Tracees := TObjectDictionary<Cardinal, TTracee>.Create([doOwnsValues]);
  Waiting := TList<TDebugEvent>.Create;
  Internals := TList<TInternal>.Create;
  Modules := TList<TModule>.Create;
  ThreadVariables := TDictionary<UInt64, Boolean>.Create;

finalization
  Drives.Free;
  ThreadVariables.Free;
  Modules.Free;
  Internals.Free;
  Waiting.Free;
  Tracees.Free;

end.
