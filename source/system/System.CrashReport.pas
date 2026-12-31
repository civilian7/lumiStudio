/// <summary>
///   Lightweight crash reporter v3. Comprehensive crash diagnosis system.
/// </summary>
/// <remarks>
///   Main features:
///     1) rtl-only stack walking (System.StackWalk): x64=RtlVirtualUnwind+leaf pop, x86=EBP chain+verified scan
///     2) MiniDumpWriteDump: a .dmp file generated in parallel (for WinDbg/VS analysis)
///     3) .dbg binary: function name + unit:line number resolution
///     4) Breadcrumb ring buffer: records the last 128 actions before a crash
///     5) App state snapshot: records app context as key-value pairs
///     6) Delphi exception message extraction ($0EEDFADE)
///     7) Freed object class estimation (VMT analysis on AV)
///     8) Exception chain walking (nested exceptions)
///     9) Recent exception buffer (history of swallowed exceptions)
///    10) GDI/USER handle counts
///    11) Raw dump of stack memory (around RSP)
///    12) Stack dump of all threads
///    13) SetThreadStackGuarantee + AddVectoredExceptionHandler
///    14) OS/system information, GetLastError, heap protection
///   Build flow: dcc64 -GD → .map → map2dbg.exe → .dbg
///
///   On Linux there is only the report of an unhandled Pascal exception (call stack, breadcrumbs, recent exceptions). A
///   fault that came as a signal is in it too: the RTL turns it into an exception. Stack overflow, abort and SIGKILL end
///   without a report (systemd-coredump has the core). Missing: WalkStack(PContext), the minidump, the stacks of all
///   threads, the module and memory lists, UseDbgHelp (True raises ENotImplemented). A frame is "file!0xoffset", with a
///   line number if the program has lnfodwrf (-gl). StackTraceOf has a value only while that exception is handled.
/// </remarks>
unit System.CrashReport;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Generics.Collections,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ENDIF}
  System.AppInfo;      // TAppInfo.Paths.Logs: where reports are written
{$ENDREGION}

type
{$IFDEF MSWINDOWS}
  /// <summary>Symbol entry storing a function start position and function name as addresses relative to the .dbg base.</summary>
  TMapEntry = record
    Addr: UInt64;
    Name: string;
  end;

  /// <summary>Symbol entry storing the source unit name and line number corresponding to an address relative to the .dbg base.</summary>
  TLineEntry = record
    Addr: UInt64;
    Line: Cardinal;
    UnitName: string;
  end;

  /// <summary>Symbol tables (functions/lines) of one module + rebase reference value.</summary>
  TModuleSymbols = record
    Loaded: Boolean;          // Load attempt done (success or not: prevents retrying)
    PreferredBase: UInt64;    // Fixed convention base value of .dbg (map2dbg) (MAP_NOMINAL_PREFERRED_BASE): not the actual PE ImageBase
    ActualBase: UInt64;       // Run-time load base (= HMODULE)
    Funcs: TArray<TMapEntry>;
    Lines: TArray<TLineEntry>;
  end;

{$ENDIF}
  /// <summary>Class that collects exceptions and call stacks, resolves them to symbols and records crash diagnostics.</summary>
  TCrashReport = class
  private
{$IFDEF MSWINDOWS}
    class var FCacheLock: TRTLCriticalSection;   // Serializes access to FModuleCache (for multithreaded ResolveAddress)
{$ENDIF}
    class var FInitialized: Boolean;
    class var FLogDir: string;
{$IFDEF MSWINDOWS}
    class var FModuleCache: TDictionary<HMODULE, TModuleSymbols>;
{$ENDIF}
    class var FShowSystemFrames: Boolean;
    class var FShuttingDown: Boolean;
    class var FStartTick: UInt64;
    class var FUseDbgHelp: Boolean;

{$IFDEF MSWINDOWS}
    class procedure InitCache;
    class procedure DoneCache;
    class function  ModuleFromAddress(AAddr: UInt64): HMODULE;
    class function  DecodeDbg(const AStream: TStream; ALength: Int64; out ABody: TBytes): Boolean;
    class function  LoadDbgBytes(AModule: HMODULE; out ABytes: TBytes): Boolean;
    class procedure ParseDbgBytes(const ABytes: TBytes; var ASyms: TModuleSymbols);
    class function  GetModuleSymbols(AModule: HMODULE): TModuleSymbols;
    class function  IsKnownFunctionAddr(AAddr: UInt64): Boolean;
    class function  IsTraceableFrame(const AResolved: string): Boolean;
    class function  ResolveLineIn(const ASyms: TModuleSymbols; ARelAddr: UInt64): string;
{$ENDIF}
    class procedure SetUseDbgHelp(const AValue: Boolean); static;
  public
    /// <summary>Resolves a run-time address by dbghelp symbols, then per-module .dbg, and returns a function name or unit:line.</summary>
    /// <returns>The resolved location string. If no symbol is found, module name!offset; if no module name either, the original address in hex.</returns>
    class function ResolveAddress(AAddr: UInt64): string;
    /// <summary>Finds the unit:line of the nearest preceding or equal address in the .dbg of the module containing the run-time address.</summary>
    /// <returns>Unit name:line number. Empty string if there is no candidate or the address difference from the candidate is 8192 bytes or more.</returns>
    class function ResolveLine(AAddr: UInt64): string;
    /// <summary>Writes the title, record time and body to the crash log file and calls the registered sending hook.</summary>
    /// <remarks>Warning: in shutdown mode recording is skipped, and exceptions during file recording are left only in debug output.</remarks>
    class procedure WriteReport(const ATitle: string; const ALines: TArray<string>);
  public
    /// <summary>
    ///   Whether to use dbghelp.dll. Default True. If False, the DLL is not loaded at all:
    ///   stack walking and symbol resolution all take the rtl-only path.
    /// </summary>
    /// <remarks>
    ///   Warning: must be set before <see cref="InstallStage0"/>: loading dbghelp.dll in <c>LoadAPIs</c> happens
    ///   in Stage0, and <c>TSymbolResolver</c> self-initializes at the first address resolution (while the report is being
    ///   written), when it is too late.
    ///   Warning: the setter also synchronizes <c>TSymbolResolver.Enabled</c>: the crash report's <c>ResolveAddress</c>
    ///   calls <c>TSymbolResolver.Resolve</c> on the PDB-first path, and that side self-initializes independently
    ///   with <c>EnsureLoaded</c>, so blocking only <c>LoadAPIs</c> does not guarantee no leak. This one property blocks
    ///   both load paths.
    ///   Warning: the minidump (<c>MiniDumpWriteDump</c>) is also a dbghelp function, so with False no .dmp is
    ///   generated. The WER fallback works as usual, so the OS-side dump remains.
    ///   Also used for field diagnosis: to rule out an old or corrupt dbghelp at a customer as the cause.
    /// </remarks>
    class property UseDbgHelp: Boolean read FUseDbgHelp write SetUseDbgHelp;

    /// <summary>
    ///   Whether to also show untraceable system frames in the call stack. Default <c>False</c> (hidden).
    /// </summary>
    /// <remarks>
    ///   Warning: what is hidden are frames of <c>ntdll</c>, <c>user32</c>, <c>UIAutomationCore</c> etc. whose names are
    ///   only guesses without a PDB (<c>~CreateWindowExW +$6E9</c>, <c>foo.dll!0x1234</c>, <c>0x00007ff…</c>). The
    ///   cause is almost always on the calling side, and even if it were the OS side there is nothing to do about
    ///   it: they take half of the stack and tell nothing.
    ///   Delphi frames such as <c>System.*</c> and <c>Vcl.*</c> have source and are unaffected by this switch.
    ///   Warning: the innermost frame is not hidden: if the crash happened inside a system DLL, that fact itself is
    ///   the answer, and a filter added for readability must not remove the answer.
    ///   Warning: where frames are omitted, <c>'... 시스템 프레임 N개 생략'</c> is left. Simply removing them would make two
    ///   separate Delphi frames look as if they called each other directly, when often they are on a different
    ///   path with a window procedure or kernel callback in between.
    /// </remarks>
    class property ShowSystemFrames: Boolean read FShowSystemFrames write FShowSystemFrames;

    /// <summary>
    ///   Stage0: call at the top of the dpr. Ring 1 MMF + minimal SEH filter + VEH (to preserve the original context).
    ///   Does not load symbols or hook Application.
    ///   May fail (early stage, works in fallback degraded mode).
    /// </summary>
    /// <remarks>
    ///   Warning: about the recommended <c>JITEnable</c> (global in System.pas): this crash reporter does not
    ///   require a value. <c>JITEnable</c> is originally the JIT debugger hook, and whether
    ///   <c>SetUnhandledExceptionFilter</c> is called is decided by <c>JITEnable > JITCheckVal</c> (System.pas:21339).
    ///   <c>JITCheckVal</c> is 1 if it can be converted to a Pascal exception (including AV→<c>EAccessViolation</c>), and 0
    ///   only for unconvertible foreign exceptions. So with <c>JITEnable=1</c> the filter is called "only when not a Pascal
    ///   exception", and with <c>JITEnable&gt;1</c> even exceptions caught and handled normally by local try/except all
    ///   come to <c>CrashHandler</c>: the RTL calls the filter before it finishes searching for SEH handlers, so at
    ///   that point there is no way to judge "whether it will be caught in the end".
    ///   A Win64 console harness needs <c>JITEnable&gt;1</c> to receive main thread hardware exceptions in this filter, so
    ///   <c>crash/test</c> uses 2, at the price that even handled exceptions all flow into the filter (<c>CrashHandler</c>
    ///   eases <c>DELPHI_EXCEPTION_CODE</c> with a lightweight path + rate limit, but the root cause is this flag).
    ///   Warning: for actually deployed apps the default (0) or 1 is recommended. Get exception diagnostics through
    ///   <c>E.StackTrace</c> (already exact unit:line) and the <c>Application.OnException</c>/<c>RecordException</c>
    ///   path: these always work regardless of JITEnable.
    /// </remarks>
    class procedure InstallStage0;

    /// <summary>
    ///   Stage1: call before Application.Initialize.
    ///   Loads .dbg/.pdb symbols. Stacks can be resolved from this point on.
    ///   Warning: the VEH is installed at Stage0: the filter (SetUnhandledExceptionFilter) is in place from Stage0, so if
    ///   the VEH were late, a crash in between would not get the EffectiveContext fallback.
    /// </summary>
    class procedure InstallStage1;

    /// <summary>
    ///   Stage2: call after Application.Initialize.
    ///   Hooks Delphi's global ExceptProc (SCExceptionRouter). The Application.OnException hook is handled separately by
    ///   SCExceptionRouterVcl of FBCrash.Vcl (only when a VCL app uses that package).
    /// </summary>
    class procedure InstallStage2;

    /// <summary>
    ///   Compatibility with the old API: calls Stage0, Stage1 and Stage2 in order.
    ///   New code is advised to call the stages explicitly in the dpr.
    /// </summary>
    class procedure Install;

{$IFDEF MSWINDOWS}
    /// <summary>
    ///   Walks the call stack from the exception Context into human-readable strings. Collection is done by
    ///   <c>System.StackWalk.CollectFrames</c> (x64=RtlVirtualUnwind+leaf pop, x86=EBP chain+verified scan, both rtl-only),
    ///   and here only resolution and formatting.
    /// </summary>
    /// <param name="AContext">Exception context. Empty array if nil or unusable.</param>
    /// <param name="AMaxFrames">Maximum number of frames. A value over the collection cap
    ///   (<c>MAX_STACK_FRAMES</c>=64) is silently clipped to 64.</param>
    /// <returns>Array of frame strings.</returns>
    /// <remarks>
    ///   Warning: frames picked up by scanning (<c>foScan</c>) are discarded if they fail the .dbg function table
    ///   verification (the returned array gets shorter and there may be gaps in index labels), and survivors get a
    ///   <c>? </c> prefix: consumers that parse this string must allow for the prefix. The unit:line of caller frames is
    ///   resolved at return address-1 (correcting attribution to the next line when the call is at the end of a statement).
    /// </remarks>
    class function  WalkStack(AContext: PContext; AMaxFrames: Integer = 60): TArray<string>;
{$ENDIF}

    /// <summary>
    ///   Returns the current stack trace as a string array.
    /// </summary>
    class function  CaptureStackTrace(ASkip: Integer = 1; AMaxFrames: Integer = 40): TArray<string>;

    /// <summary>
    ///   Records exception information + stack trace to a file.
    /// </summary>
    class procedure LogException(const AContext: string; E: Exception);

    /// <summary>
    ///   Records a breadcrumb. For tracing actions just before a crash.
    /// </summary>
    /// <param name="AMsg">
    ///   Description of the action (e.g. 'Grid.Destroy begin')
    /// </param>
    class procedure Breadcrumb(const AMsg: string);

    /// <summary>
    ///   Registers an app state key-value. Dumped on crash.
    /// </summary>
    /// <param name="AKey">
    ///   State key (e.g. 'ActiveDB')
    /// </param>
    /// <param name="AValue">
    ///   State value (e.g. 'test.db')
    /// </param>
    class procedure SetState(const AKey, AValue: string);

    /// <summary>
    ///   Removes an app state key.
    /// </summary>
    class procedure RemoveState(const AKey: string);

    /// <summary>
    ///   Records a recent exception in the buffer (called from Application.OnException).
    /// </summary>
    class procedure RecordException(E: Exception; const AContext: string = '');

    /// <summary>
    ///   Leaves a crash log with the call stack for an exception that was caught nowhere and rose to the RTL's <c>ExceptProc</c>.
    /// </summary>
    /// <param name="AExceptObj">Exception object (first argument of <c>ExceptProc</c>).</param>
    /// <param name="AExceptAddr">Exception address (second argument of <c>ExceptProc</c>).</param>
    /// <remarks>
    ///   Warning: do not believe the unhandled crash filter does this instead. On Win64 the RTL converts hardware
    ///   exceptions such as AV into Pascal exceptions and then goes straight to <c>ExceptProc</c> without calling
    ///   the filter (the <c>JITEnable</c> default). In apps without an exception window (console, service) and code outside
    ///   the message loop, this function is the only place that leaves a call stack.
    ///   If the filter has already written the same exception (Win32), it is not written again. <c>InstallStage0</c>
    ///   installs the hook.
    /// </remarks>
    class procedure ReportUnhandledException(AExceptObj: TObject; AExceptAddr: Pointer);

    /// <summary>
    ///   Installs the Exception stack trace callback. E.StackTrace is filled automatically when an exception occurs.
    /// </summary>
    class procedure InstallExceptionStackTrace;

    /// <summary>
    ///   Shows an error dialog including the exception stack trace.
    /// </summary>
    class procedure ShowExceptionDialog(E: Exception);

    /// <summary>
    ///   Enters shutdown mode. After this ShowExceptionDialog does not show a dialog.
    /// </summary>
    class procedure BeginShutdown;

    /// <summary>
    ///   Returns the content of the breadcrumb ring buffer as a string.
    /// </summary>
    class function GetBreadcrumbsText: string;

    /// <summary>
    ///   Returns the last stack captured by the VEH as a string.
    ///   Used when E.StackTrace is empty (EHeapException etc.).
    /// </summary>
    /// <param name="AFilterUserOnly">
    ///   True=user code only, False=all
    /// </param>
    class function GetLastVEHStackTrace(AFilterUserOnly: Boolean = True): string;

    /// <summary>
    ///   Returns the call stack string of an exception. Usually the same as <c>E.StackTrace</c>, and for
    ///   <c>EHeapException</c> (<c>EInvalidPointer</c>, <c>EOutOfMemory</c>), where that is empty, it is filled with the
    ///   stack the VEH captured when that very exception object was raised.
    /// </summary>
    /// <param name="E">Exception object. Empty string if nil.</param>
    /// <returns>Call stack (same format as <c>E.StackTrace</c>). Empty string if it cannot be obtained.</returns>
    /// <remarks>
    ///   Warning: the RTL's <c>EHeapException.RaisingException</c> does not call <c>GetExceptionStackInfoProc</c>
    ///   because the heap may be broken: so <c>E.StackTrace</c> of that exception is always empty. VEH capture uses no
    ///   heap, so it can fill that gap.
    ///   Warning: used only when the exception object is the same as the last one the VEH saw: if another exception
    ///   passed in between, it is left empty rather than attaching someone else's stack.
    /// </remarks>
    class function StackTraceOf(E: Exception): string;
  end;

type
  /// <summary>
  ///   Exception dialog display callback. controls (Vcl.ExceptionDialog) registers it at boot.
  /// </summary>
  /// <param name="AExClass">
  ///   Exception class name
  /// </param>
  /// <param name="AExMessage">
  ///   Exception message
  /// </param>
  /// <param name="AStackTrace">
  ///   Call stack string
  /// </param>
  /// <returns>
  ///   TModalResult (Integer). If mrAbort (=3), the process is terminated.
  /// </returns>
  TExceptionDialogProc = function(const AExClass, AExMessage, AStackTrace: string): Integer;

  /// <summary>Sending hook called right after the crash report is written to a file. The app decides sending/uploading.</summary>
  /// <param name="AReportPath">Path of the report file just written.</param>
  /// <param name="AReportText">Body text, same content as the file (so the file need not be read again).</param>
  /// <remarks>
  ///   <para>Warning: it also fires on stack overflow (SO, <c>$C00000FD</c>). This path calls it only after
  ///   <c>logs\crash_stackoverflow.log</c> has actually been written, and runs with the stack nearly exhausted:
  ///   so <c>AReportText</c> is always an empty string (the cost and danger of reassembling the file content are not
  ///   taken). If the content is needed, read <c>AReportPath</c> later (outside this hook).</para>
  ///
  ///   <para>The hook body on the SO path must be extremely small: no network I/O, large heap allocations or
  ///   recursive calls. With no stack to spare, such work fails or can finish off the process entirely. The recommended
  ///   pattern is to only queue it and defer actual sending to the next process run.</para>
  ///
  ///   <para>For lightweight Delphi exception reports suppressed by the rate limit and on the <c>FShuttingDown</c> path
  ///   no report file is written, so this hook does not fire.</para>
  ///
  ///   <para>Warning: this hook is called while holding the reentry latch of <c>CrashHandler</c>: if a hardware fault
  ///   (AV etc.) happens inside the hook body, that crash is blocked by the latch, never enters <c>CrashHandler</c>
  ///   again and is never recorded. For the same reason as the ban on network I/O, the hook body must be that
  ///   short, non-failing code.</para>
  /// </remarks>
  TCrashReportProc = reference to procedure(const AReportPath, AReportText: string);

var
  /// <summary>
  ///   Exception dialog callback. If not registered (nil), ShowExceptionDialog falls back to MessageBox.
  ///   (The inverted point so that core does not depend directly on the visual unit Vcl.ExceptionDialog.)
  /// </summary>
  ExceptionDialogProc: TExceptionDialogProc = nil;

  /// <summary>
  ///   Whether a destination is set. Used by the exception dialog to decide whether to show the send button.
  ///   Unset means there is nowhere to send, so the button does not appear.
  /// </summary>
  /// <remarks>
  ///   Warning: why it is inverted into a callback: the dialog is in <c>FBControls.Widgets</c> and uploading is in
  ///   <c>FBCrash</c>. If the dialog took uploading directly, the control package would depend on the crash
  ///   package, dragging it even into apps that do not use crash reporting. Only the hook is here (core) and
  ///   <c>SCCrashUpload</c> wires it.
  /// </remarks>
  GCrashCanUploadProc: TFunc<Boolean> = nil;
  /// <summary>
  ///   What will be sent in human-readable form. Shown as is in the '보낼 내용' tab of the exception dialog.
  /// </summary>
  /// <remarks>
  ///   Warning: what is shown and what is sent must be the same. Otherwise what the user consented to and what
  ///   actually went out diverge.
  /// </remarks>
  GCrashUploadPreviewProc: TFunc<string> = nil;
  /// <summary>Sends now. The argument is the report body. True if sent.</summary>
  GCrashUploadNowProc: TFunc<string, Boolean> = nil;

  /// <summary>Mirrors breadcrumbs to external storage (MMF etc.). No-op if unset.</summary>
  GCrashBreadcrumbProc: TProc<string> = nil;
  /// <summary>Mirrors setting an app state key-value. No-op if unset.</summary>
  GCrashSetStateProc: TProc<string, string> = nil;
  /// <summary>Mirrors removing an app state key. No-op if unset.</summary>
  GCrashRemoveStateProc: TProc<string> = nil;
  /// <summary>Opens a crash session (external storage). No-op if unset.</summary>
  GCrashOpenSessionProc: TProc = nil;

  /// <summary>
  ///   Called right after the crash report is written to a file (path, body). The app decides sending/uploading.
  ///   Does nothing if unset.
  /// </summary>
  /// <remarks>
  ///   Warning: called on the path right after a crash: do not do synchronous network I/O here.
  ///   Queuing and sending at the next run is safe (the queue of <c>SCTelemetrySink</c> is for that).
  ///   Warning: exceptions thrown by the hook are swallowed: a send failure must not break report writing.
  /// </remarks>
  GCrashReportProc: TCrashReportProc = nil;

const
  /// <summary>Kind of crash: the value left in the session record (CrashType of the SCLiveState header).</summary>
  CRASH_NONE = 0;
  CRASH_ACCESS_VIOLATION = 1;
  CRASH_STACK_OVERFLOW = 2;
  CRASH_HANG = 3;
  CRASH_OTHER = 4;

var
  /// <summary>
  ///   Called with the crash kind (<c>SC_CRASH_*</c>) right before writing the crash report. SCLiveState leaves it in the
  ///   session header.
  /// </summary>
  /// <remarks>
  ///   Warning: not called for records of handled exceptions (<c>LogException</c>): they are not crashes.
  ///   Warning: also called on the path where the stack is exhausted: do no more than writing one value in memory.
  /// </remarks>
  GCrashMarkProc: TProc<Cardinal> = nil;

/// <summary>Builds the command line to put in the crash report: keeps only the executable and switch names and masks values and positional arguments.</summary>
/// <param name="ACmdLine">Original command line (<c>GetCommandLine</c>).</param>
/// <returns>E.g. <c>"C:\App\app.exe" --instance=*** --verbose &lt;arg&gt;</c>.</returns>
/// <remarks>
///   Warning: the report is uploaded: the command line carries <c>--password=…</c>, URLs with tokens and document paths
///   as is. Which switch is a secret cannot be told by name, so all values are masked.
/// </remarks>
function CrashRedactCommandLine(const ACmdLine: string): string;

implementation

{$REGION 'uses'}
uses
{$IFNDEF MSWINDOWS}
  BaseUnix,
  dl,
  System.IOUtils,
  System.SysConst,
  System.Internal.LinuxIo;
{$ELSE}
  System.DialogOwner,
  System.IOUtils,
  System.UITypes,
  System.ZLib,
  System.StackWalk,
  System.SymbolResolver;
{$ENDIF}
{$ENDREGION}

{$IFDEF MSWINDOWS}

{ Delphi's Winapi/System names the FPC Windows unit spells differently or
  lacks }
type
  PHMODULE = ^HMODULE;
  TExceptionPointers = record
    ExceptionRecord: PExceptionRecord;
    ContextRecord: PContext;
  end;
  PExceptionPointers = ^TExceptionPointers;

{ ---- Windows API 선언 ---- }

type
  TRtlCaptureStackBackTrace = function(FramesToSkip, FramesToCapture: ULONG;
    BackTrace: Pointer; BackTraceHash: PULONG): USHORT; stdcall;

{$IFDEF CPUX64}
  { --- Win64 예외 언와인드 (.pdata/RtlVirtualUnwind 기반) --- }
  PRUNTIME_FUNCTION = ^RUNTIME_FUNCTION;
  RUNTIME_FUNCTION = record
    BeginAddress: DWORD;
    EndAddress: DWORD;
    UnwindData: DWORD;
  end;

  TRtlLookupFunctionEntry = function(ControlPc: UInt64; var ImageBase: UInt64; HistoryTable: Pointer): PRUNTIME_FUNCTION; stdcall;
  TRtlVirtualUnwind = function(HandlerType: DWORD; ImageBase: UInt64;
    ControlPc: UInt64; FunctionEntry: PRUNTIME_FUNCTION;
    var Context: TContext; out HandlerData: Pointer;
    var EstablisherFrame: UInt64; ContextPointers: Pointer): Pointer; stdcall;
{$ENDIF}

  TMiniDumpWriteDump = function(
    hProcess: THandle;
    ProcessId: DWORD;
    hFile: THandle;
    DumpType: Cardinal;
    ExceptionParam: Pointer;
    UserStreamParam: Pointer;
    CallbackParam: Pointer): BOOL; stdcall;

  { 주의: dbghelp.h 는 이 구조체를 4바이트 묶음(pshpack4)으로 선언한다 — Win64 에서 자연 정렬이면 포인터가
    오프셋 8(규격은 4)에 놓여 dbghelp 가 엉뚱한 곳을 읽고 ERROR_NOACCESS 로 실패한다(예외 정보 없는 덤프만 남는다). }
  MINIDUMP_EXCEPTION_INFORMATION = packed record
    ThreadId: DWORD;
    ExceptionPointers: PExceptionPointers;
    ClientPointers: BOOL;
  end;
  PMINIDUMP_EXCEPTION_INFORMATION = ^MINIDUMP_EXCEPTION_INFORMATION;

  { --- Windows Error Reporting API (wer.dll) --- }

  HREPORT = THandle;

  WER_REPORT_INFORMATION = record
    dwSize: DWORD;
    _pad1: DWORD;
    hProcess: THandle;
    wzConsentKey: array[0..63] of WideChar;
    wzFriendlyEventName: array[0..127] of WideChar;
    wzApplicationName: array[0..127] of WideChar;
    wzApplicationPath: array[0..MAX_PATH - 1] of WideChar;
    wzDescription: array[0..511] of WideChar;
    hwndParent: HWND;
  end;

  WER_EXCEPTION_INFORMATION = record
    pExceptionPointers: PExceptionPointers;
    bClientPointers: BOOL;
  end;

  TWerReportCreate = function(pwzEventType: PWideChar; repType: DWORD; pReportInformation: Pointer; var phReportHandle: HREPORT): HRESULT; stdcall;
  TWerReportAddDump = function(hReportHandle: HREPORT; hProcess: THandle; hThread: THandle; dumpType: DWORD; pExceptionParam: Pointer; pDumpCustomOptions: Pointer; dwFlags: DWORD): HRESULT; stdcall;
  TWerReportSubmit = function(hReportHandle: HREPORT; consent: DWORD; dwFlags: DWORD; pSubmitResult: Pointer): HRESULT; stdcall;
  TWerReportCloseHandle = function(hReportHandle: HREPORT): HRESULT; stdcall;

  { 스택 프레임 포인터 배열을 힙에 저장 }
  PStackFrames = ^TStackFrames;
  TStackFrames = record
    Count: Integer;
    Frames: array[0..39] of UInt64;
    /// <summary>Frames[0] 이 폴트 지점(예외 컨텍스트의 PC)인지. True 면 그 프레임만 -1 보정에서 제외한다.</summary>
    FirstIsFaultPC: Boolean;
  end;

const
  UNW_FLAG_NHANDLER = 0;
  DELPHI_EXCEPTION_CODE = $0EEDFADE;
  MiniDumpWithDataSegs     = $00000001;
  MiniDumpWithHandleData   = $00000004;
  MiniDumpWithThreadInfo   = $00001000;
  MiniDumpWithIndirectlyReferencedMemory = $00000040;

  { WER 상수 }
  WER_REPORT_APPLICATION_CRASH = 2;
  WER_DUMP_TYPE_MINIDUMP       = 2;
  WER_CONSENT_APPROVED         = 2;
  WER_SUBMIT_QUEUE             = $00000004;
  WER_SUBMIT_OUTOFPROCESS      = $00000020;
  WER_SUBMIT_NO_CLOSE_UI       = $00000040;
  WER_SUBMIT_NO_QUEUE          = $00000080;
  WER_SUBMIT_NO_ARCHIVE        = $00000100;
  WER_SUBMIT_SUPPRESS_OUTPUT   = $00000400;

{$ELSE}
{$I System.CrashReport.Linux.inc}

const
{$ENDIF}
  BREADCRUMB_SIZE = 128;
  RECENT_EXCEPTION_SIZE = 16;

var
{$IFDEF MSWINDOWS}
  _RtlCaptureStackBackTrace: TRtlCaptureStackBackTrace = nil;
{$IFDEF CPUX64}
  _RtlLookupFunctionEntry: TRtlLookupFunctionEntry = nil;
  _RtlVirtualUnwind: TRtlVirtualUnwind = nil;
{$ENDIF}
  _MiniDumpWriteDump: TMiniDumpWriteDump = nil;

  { WER (Windows Error Reporting) — MiniDump 실패 시 OS가 대신 처리 }
  _WerReportCreate: TWerReportCreate = nil;
  _WerReportAddDump: TWerReportAddDump = nil;
  _WerReportSubmit: TWerReportSubmit = nil;
  _WerReportCloseHandle: TWerReportCloseHandle = nil;

{$ENDIF}
  { Breadcrumb 링 버퍼 (lock-free: 단일 스레드 쓰기 가정, InterlockedIncrement로 인덱스) }
  { in place, ended by #0 (a longer one is cut): nothing is allocated for one, so there is no heap to read when the
    process is broken, and what stays in the ring is not taken for a leak by a test }
  GBreadcrumbs: array[0..BREADCRUMB_SIZE - 1] of array[0..255] of WideChar;
  GBreadcrumbTicks: array[0..BREADCRUMB_SIZE - 1] of UInt64;
  GBreadcrumbIdx: Integer = 0;

  { 앱 상태 스냅샷 }
  GStateKeys: array[0..63] of string;
  GStateValues: array[0..63] of string;
  GStateCount: Integer = 0;
  GStateLock: TRTLCriticalSection;

  { 최근 예외 버퍼 }
  GRecentExceptions: array[0..RECENT_EXCEPTION_SIZE - 1] of string;
  GRecentExcIdx: Integer = 0;

{$IFDEF MSWINDOWS}
threadvar
  { VEH에서 캡처한 스택 프레임 }
  GOsExceptFrames: TStackFrames;
  GOsExceptValid: Boolean;
  { Delphi 예외 전용 — WebView2 등 non-Delphi 예외에 덮어쓰이지 않음 }
  GDelphiExceptFrames: TStackFrames;
  GDelphiExceptValid: Boolean;
  { GDelphiExceptFrames 를 잡을 때 raise 된 예외 객체 — StackTraceOf 가 「이 예외의 스택인가」를
    가리는 열쇠. 역참조하지 않는다(이미 해제됐을 수 있다). }
  GDelphiExceptObj: Pointer;

var
  { 스레드 무관 폴백 미러 — VEH 캡처는 threadvar 라, 워커 스레드에서 발생한 예외를
    메인 스레드 다이얼로그가 GetLastVEHStackTrace 로 읽으면 빈 값이 된다. 마지막
    캡처를 전역에도 미러링해, 호출 스레드 threadvar 가 비었을 때 폴백으로 쓴다.
    (진단용 — 미러 복사 중 race 로 약간 찢어진 스택이 나와도 크래시는 아니다.) }
  GLastFrames: TStackFrames;
  GLastValid: Integer = 0;  { InterlockedExchange 경유 — 0=없음, 1=유효 }

  { 주의: Task 5.5 — VEH 컨텍스트 폴백. Win32 RTL 은 UnhandledExceptionFilter 로 넘기는
    ContextRecord 자리에 EstablisherFrame 을 캐스팅해 넣는다(System.pas _ExceptionHandler)
    — CrashHandler 가 받는 컨텍스트가 사실상 쓰레기다. VEH(VEHCaptureContext)는 RTL 변환
    전에 first-chance 로 원본 CONTEXT 를 보므로, 여기서 값 복사해 뒀다가 CrashHandler 가
    못 쓸 컨텍스트를 받으면 이걸로 대신한다.
    주의: threadvar 금지 — 스택오버플로 직후 threadvar TLS 지연 할당이 힙을 건드릴 수 있다.
    전역 1슬롯 + Interlocked 로만 유효성을 알린다(포인터 아닌 값 복사 — OS CONTEXT 는
    KiUserExceptionDispatch 프레임에 있어 디스패치가 진행되며 덮어쓰인다). }
  GVehContext: TContext;
  GVehContextTid: DWORD;
  GVehContextCode: DWORD;
  GVehContextAddr: Pointer;
  GVehContextValid: Integer = 0;  { InterlockedExchange 경유 — 0=없음, 1=유효 }

procedure LoadAPIs;
begin
  var LKernel := GetModuleHandle('kernel32.dll');
  if LKernel <> 0 then
    @_RtlCaptureStackBackTrace := GetProcAddress(LKernel, 'RtlCaptureStackBackTrace');

{$IFDEF CPUX64}
  var LNtdll := GetModuleHandle('ntdll.dll');
  if LNtdll <> 0 then
  begin
    @_RtlLookupFunctionEntry := GetProcAddress(LNtdll, 'RtlLookupFunctionEntry');
    @_RtlVirtualUnwind := GetProcAddress(LNtdll, 'RtlVirtualUnwind');
  end;
{$ENDIF}

  { 주의: System.StackWalk 는 자체 GLookupFn/GVirtualUnwind 를 독립적으로 지연 로드한다(위
    _RtlLookupFunctionEntry/_RtlVirtualUnwind 와는 별개의 변수). 크래시 시점(다른 스레드를
    SuspendThread 한 채로) 최초 호출되면 GetModuleHandle/GetProcAddress 가 잡는 로더 락이
    데드락으로 이어질 수 있어, 여기 정상 실행 경로에서 미리 예열해둔다. }
  StackWalkPreload;

  { 주의: UseDbgHelp=False 면 DLL 자체를 로드하지 않는다 — "rtl-only 로 돌아간다"를 실제로
    증명할 수 있어야 하고, 현장에서 dbghelp 를 원인에서 배제할 때도 쓴다.
    미니덤프도 dbghelp 함수라 이때는 .dmp 가 생기지 않는다(WER 폴백은 그대로).
    주의: 이 블록은 MiniDumpWriteDump 로드만 담당한다 — 심볼 해석용 dbghelp 로드는
    TSymbolResolver 가 완전히 독립된 _DbgHelp 핸들로 자기 안에서 한다(System.SymbolResolver.pas
    의 LoadDbgHelp). 그쪽은 TCrashReport.SetUseDbgHelp 가 TSymbolResolver.Enabled 를
    동기화해 막는다(Initialize 내부 게이트, C1 수정) — 여기서 막는다고 그쪽도 막히는 게
    아니다, 두 로드 경로가 서로 다른 파일의 서로 다른 코드다. }
  if TCrashReport.FUseDbgHelp then
  begin
    var LDbgHelp := LoadLibrary('dbghelp.dll');

    if LDbgHelp <> 0 then
    begin
      @_MiniDumpWriteDump := GetProcAddress(LDbgHelp, 'MiniDumpWriteDump');
    end;
  end;

  // WER 폴백: MiniDump가 실패해도 OS가 덤프 생성·로컬 아카이브.
  //  Vista+ 기본 탑재. 실패해도 앱 동작에 영향 없음.
  var LWer := LoadLibrary('wer.dll');
  if LWer <> 0 then
  begin
    @_WerReportCreate      := GetProcAddress(LWer, 'WerReportCreate');
    @_WerReportAddDump     := GetProcAddress(LWer, 'WerReportAddDump');
    @_WerReportSubmit      := GetProcAddress(LWer, 'WerReportSubmit');
    @_WerReportCloseHandle := GetProcAddress(LWer, 'WerReportCloseHandle');
  end;
end;

{ WER 폴백 리포트 생성. MiniDumpWriteDump 실패 여부와 무관하게
  병행 호출 — OS가 자체 큐에서 덤프를 만들어 LocalAppData\CrashDumps 등에 보관.
  WER_SUBMIT_QUEUE + WER_SUBMIT_OUTOFPROCESS 조합으로 MS 서버로 자동 전송 차단
  (사용자가 Windows 설정에서 활성화한 경우에만 전송됨). }
procedure WriteWerReport(AExceptionInfo: PExceptionPointers; AThread: THandle = 0);
var
  LInfo: WER_REPORT_INFORMATION;
  LExcInfo: WER_EXCEPTION_INFORMATION;
  LReport: HREPORT;
  LAppName, LAppPath: string;
begin
  if not Assigned(_WerReportCreate) then
    Exit;

  if not Assigned(_WerReportAddDump) then
    Exit;

  if not Assigned(_WerReportSubmit) then
    Exit;

  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.dwSize := SizeOf(LInfo);
  LInfo.hProcess := GetCurrentProcess;

  LAppPath := ParamStr(0);
  LAppName := ExtractFileName(LAppPath);

  lstrcpynW(@LInfo.wzApplicationName[0], PWideChar(LAppName), 128);
  lstrcpynW(@LInfo.wzApplicationPath[0], PWideChar(LAppPath), MAX_PATH);
  { 주의: 이름은 <b>실행파일 이름</b>에서 딴다 — 고정 이름을 쓰면 어느 앱이 죽어도 같은 앱으로
    보고된다. TAppInfo.Title 을
    쓰지 않는 까닭은 크래시 경로라서다 — 종료 중이면 그 싱글턴이 이미 사라졌을 수 있다.
    DataChat.exe 는 옛 동의 키(DataChatCrashReport)를 그대로 얻는다. }
  var LBaseName := ChangeFileExt(LAppName, '');
  var LEventName := LBaseName + ' Crash';
  var LConsentKey := LBaseName + 'CrashReport';
  lstrcpynW(@LInfo.wzFriendlyEventName[0], PWideChar(LEventName), 128);
  lstrcpynW(@LInfo.wzConsentKey[0], PWideChar(LConsentKey), 64);
  lstrcpynW(@LInfo.wzDescription[0], 'The application encountered an unhandled exception', 512);
  LInfo.hwndParent := 0;

  LReport := 0;
  if _WerReportCreate('APPCRASH', WER_REPORT_APPLICATION_CRASH, @LInfo, LReport) <> S_OK then
    Exit;

  if LReport = 0 then
    Exit;

  try
    LExcInfo.pExceptionPointers := AExceptionInfo;
    LExcInfo.bClientPointers := False;  { 자기 프로세스 포인터 }

    { AThread: 죽은 스레드의 핸들. 다른 스레드에서 대신 부를 때 준다(0 이면 지금 스레드). }
    if AThread = 0 then
      AThread := GetCurrentThread;

    _WerReportAddDump(LReport, GetCurrentProcess, AThread, WER_DUMP_TYPE_MINIDUMP, @LExcInfo, nil, 0);

    { QUEUE + OUTOFPROCESS: OS가 별도 프로세스(WerFault.exe)로 덤프 작성.
      NO_CLOSE_UI: 우리 앱에 WER 다이얼로그 띄우지 않음.
      NO_QUEUE 지정 안 함 → 덤프가 로컬 큐에 보관됨. }
    _WerReportSubmit(LReport, WER_CONSENT_APPROVED, WER_SUBMIT_QUEUE or WER_SUBMIT_OUTOFPROCESS or WER_SUBMIT_NO_CLOSE_UI, nil);
  finally
    if Assigned(_WerReportCloseHandle) then
      _WerReportCloseHandle(LReport);
  end;
end;

type
  TWerThreadArgs = record
    Info: PExceptionPointers;
    Thread: THandle;
  end;
  PWerThreadArgs = ^TWerThreadArgs;

function WerThreadProc(AParam: Pointer): DWORD; stdcall;
begin
  Result := 0;
  try
    WriteWerReport(PWerThreadArgs(AParam).Info, PWerThreadArgs(AParam).Thread);
  except
    { 보고는 덤이다 — 실패해도 이미 쓴 로그·덤프를 건드리지 않는다. }
  end;
end;

{ 주의: 스택 오버플로에서는 WER 보고를 <b>새 스레드</b>에서 한다. WER 는 문자열 조립과 깊은 API 호출로
  스택을 많이 쓰는데, 죽은 스레드에는 보장분(64KB)밖에 남지 않아 그 자리에서 부르면 다시 죽는다 —
  그러면 재진입 가드에 걸려 프로세스가 그대로 끝난다. }
procedure WriteWerReportOnFreshStack(AExceptionInfo: PExceptionPointers);
var
  LArgs: TWerThreadArgs;
  LThread: THandle;
  LThreadId: DWORD;
begin
  LArgs.Info := AExceptionInfo;
  LArgs.Thread := 0;
  if not DuplicateHandle(GetCurrentProcess, GetCurrentThread, GetCurrentProcess, @LArgs.Thread, 0, False,
    DUPLICATE_SAME_ACCESS) then
  begin
    Exit;
  end;

  try
    IsMultiThread := True;   { 새 스레드가 RTL 메모리 관리자를 쓴다 }
    LThread := CreateThread(nil, 0, @WerThreadProc, @LArgs, 0, LThreadId);
    if LThread <> 0 then
    begin
      { 주의: 반드시 기다린다 — LArgs 와 AExceptionInfo 는 이 스택에 있다. }
      WaitForSingleObject(LThread, INFINITE);
      CloseHandle(LThread);
    end;
  finally
    CloseHandle(LArgs.Thread);
  end;
end;

{$ENDIF}
{ ---- Breadcrumb 링 버퍼 ---- }

class procedure TCrashReport.Breadcrumb(const AMsg: string);
var
  LIdx: Integer;
begin
  { Ring 1 (MMF) — 프로세스가 어떻게 죽어도 남는 증거 }
  if Assigned(GCrashBreadcrumbProc) then
    GCrashBreadcrumbProc(AMsg);

  { 기존 in-memory ring buffer 병행 유지 — 현재 CrashHandler가 이걸 읽음.
    CR-3에서 CrashSnapshot이 MMF를 직접 읽도록 전환하면 제거 가능 }
  LIdx := InterlockedIncrement(GBreadcrumbIdx) - 1;
  LIdx := LIdx and (BREADCRUMB_SIZE - 1); { mod 128 }
  var Count := Length(AMsg);
  if Count > High(GBreadcrumbs[0]) then
    Count := High(GBreadcrumbs[0]);
  if Count > 0 then
    Move(PWideChar(AMsg)^, GBreadcrumbs[LIdx][0], Count * SizeOf(WideChar));
  GBreadcrumbs[LIdx][Count] := #0;
  GBreadcrumbTicks[LIdx] := GetTickCount64;
end;

function BreadcrumbText(AIndex: Integer): string;
begin
  Result := string(PWideChar(@GBreadcrumbs[AIndex][0]));
end;

procedure CollectBreadcrumbs(ALines: TList<string>);
var
  LCurrent, LIdx: Integer;
  LTick: UInt64;
  LNow: UInt64;
begin
  LCurrent := GBreadcrumbIdx;
  LNow := GetTickCount64;

  { 가장 오래된 것부터 최신까지 순서대로 }
  for var I := 0 to BREADCRUMB_SIZE - 1 do
  begin
    LIdx := (LCurrent + I) and (BREADCRUMB_SIZE - 1);
    if GBreadcrumbs[LIdx][0] <> #0 then
    begin
      LTick := GBreadcrumbTicks[LIdx];
      ALines.Add(Format('  [-%dms] %s', [LNow - LTick, BreadcrumbText(LIdx)]));
    end;
  end;
end;

{ ---- 앱 상태 스냅샷 ---- }

class procedure TCrashReport.SetState(const AKey, AValue: string);
begin
  { Ring 1 (MMF) }
  if Assigned(GCrashSetStateProc) then
    GCrashSetStateProc(AKey, AValue);

  EnterCriticalSection(GStateLock);
  try
    { 기존 키 업데이트 }
    for var I := 0 to GStateCount - 1 do
    begin
      if GStateKeys[I] = AKey then
      begin
        GStateValues[I] := AValue;
        Exit;
      end;
    end;

    { 새 키 추가 }
    if GStateCount < Length(GStateKeys) then
    begin
      GStateKeys[GStateCount] := AKey;
      GStateValues[GStateCount] := AValue;
      Inc(GStateCount);
    end;
  finally
    LeaveCriticalSection(GStateLock);
  end;
end;

class procedure TCrashReport.RemoveState(const AKey: string);
begin
  { Ring 1 (MMF) }
  if Assigned(GCrashRemoveStateProc) then
    GCrashRemoveStateProc(AKey);

  EnterCriticalSection(GStateLock);
  try
    for var I := 0 to GStateCount - 1 do
    begin
      if GStateKeys[I] = AKey then
      begin
        GStateKeys[I] := GStateKeys[GStateCount - 1];
        GStateValues[I] := GStateValues[GStateCount - 1];
        GStateKeys[GStateCount - 1] := '';
        GStateValues[GStateCount - 1] := '';
        Dec(GStateCount);
        Exit;
      end;
    end;
  finally
    LeaveCriticalSection(GStateLock);
  end;
end;

procedure CollectAppState(ALines: TList<string>);
begin
  EnterCriticalSection(GStateLock);
  try
    for var I := 0 to GStateCount - 1 do
      ALines.Add(Format('  %s = %s', [GStateKeys[I], GStateValues[I]]));
  finally
    LeaveCriticalSection(GStateLock);
  end;
end;

{ ---- 최근 예외 버퍼 ---- }

class procedure TCrashReport.RecordException(E: Exception; const AContext: string);
var
  LIdx: Integer;
  LMsg: string;
begin
  LMsg := FormatDateTime('hh:nn:ss.zzz', Now) + ' ';
  if AContext <> '' then
    LMsg := LMsg + '[' + AContext + '] ';
  LMsg := LMsg + E.ClassName + ': ' + E.Message;

  LIdx := InterlockedIncrement(GRecentExcIdx) - 1;
  LIdx := LIdx and (RECENT_EXCEPTION_SIZE - 1);
  GRecentExceptions[LIdx] := LMsg;
end;

var
  { 필터(CrashHandler)가 풀 리포트를 쓴 마지막 예외 주소 — ReportUnhandledException 의 중복 방지용. }
  GFilterReportedAddr: UInt64 = 0;
  { ReportUnhandledException 이 마지막으로 적은 예외 객체 — 훅이 겹쳐 두 번 불려도 한 번만 적는다. }
  GLastUnhandledObj: Pointer = nil;

procedure CollectRecentExceptions(ALines: TList<string>); forward;

class procedure TCrashReport.ReportUnhandledException(AExceptObj: TObject; AExceptAddr: Pointer);
var
  LLines: TList<string>;
  LTrace: string;
begin
  if FShuttingDown or (AExceptObj = nil) then
    Exit;

  if (AExceptAddr <> nil) and (UInt64(NativeUInt(AExceptAddr)) = GFilterReportedAddr) then
    Exit;

  if InterlockedExchangePointer(GLastUnhandledObj, Pointer(AExceptObj)) = Pointer(AExceptObj) then
    Exit;

  try
    LLines := TList<string>.Create;
    try
      LLines.Add('Exception class: ' + AExceptObj.ClassName);
      if AExceptObj is Exception then
        LLines.Add('Message: ' + Exception(AExceptObj).Message);
      if AExceptAddr <> nil then
        LLines.Add('Address: ' + ResolveAddress(UInt64(NativeUInt(AExceptAddr))));
      LLines.Add('Thread ID: ' + IntToStr(GetCurrentThreadId));

      { 스택은 예외가 발생한 순간에 잡아 둔 것이다 — 여기는 이미 다 풀린 뒤라 지금 걸으면 이 함수만 나온다. }
      LTrace := '';
      if AExceptObj is Exception then
      begin
        LTrace := '';
        if LTrace = '' then
          LTrace := StackTraceOf(Exception(AExceptObj));
      end;

      LLines.Add('');
      LLines.Add('Stack trace (captured when the exception was raised):');
      if LTrace <> '' then
        LLines.Add(LTrace)
      else
        LLines.Add('  (none)');

      LLines.Add('');
      LLines.Add('Breadcrumbs:');
      CollectBreadcrumbs(LLines);

      LLines.Add('');
      LLines.Add('Recent exceptions:');
      CollectRecentExceptions(LLines);

      WriteReport('CRASH: UNHANDLED_EXCEPTION', LLines.ToArray);
    finally
      LLines.Free;
    end;
  except
    { 리포트를 쓰다 난 예외가 원래 예외의 처리를 막으면 안 된다. }
  end;
end;

procedure CollectRecentExceptions(ALines: TList<string>);
var
  LCurrent, LIdx: Integer;
begin
  LCurrent := GRecentExcIdx;
  for var I := 0 to RECENT_EXCEPTION_SIZE - 1 do
  begin
    LIdx := (LCurrent + I) and (RECENT_EXCEPTION_SIZE - 1);
    if GRecentExceptions[LIdx] <> '' then
      ALines.Add('  ' + GRecentExceptions[LIdx]);
  end;
end;

{$IFDEF MSWINDOWS}
{ ---- 유틸: 모듈 정보 (forward) ---- }

const
  GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS = $00000004;
  GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT = $00000002;

  { 이 상수는 nominal ImageBase($400000, 레거시 EXE 기본 베이스)다. **map2dbg 가 .dbg 에
    실제로 더하는 리터럴($401000)과 혼동하지 말 것** — 아래 상쇄 관계 때문에 값은 정확하다:
      · map2dbg(ConvertMapToDbg): .dbg주소 = seg_offset + $401000
                                          = $400000(ImageBase) + ($1000 + seg_offset)
                                          = $400000 + RVA   (여기서 $1000 = .text 섹션 RVA)
      · 런타임:               AAddr    = ActualBase(로드베이스) + RVA
      · 재베이스(GetModuleSymbols): LRel = AAddr - ActualBase + $400000 = RVA + $400000 = .dbg주소
    즉 .text 섹션 RVA($1000)는 map2dbg 인코딩과 런타임 주소 **양쪽에 모두 포함되어 상쇄**되므로,
    여기서는 순수 ImageBase($400000)만 쓴다. 주의: 이 상수를 map2dbg 의 $401000 에 "맞추려" 바꾸면
    LRel 이 $1000 어긋나고, 함수매칭 가드($10000)·라인 tolerance($2000) 창 안이라 예외 없이
    **조용히 틀린 유닛:라인**을 낸다 — 절대 변경 금지. (map2dbg 의 세그먼트 오프셋 규약은 프로젝트가
    실제 링크된 PE ImageBase 나 ASLR 런타임 베이스와 무관한 .map 자체의 고정 표기다.) 64비트 빌드도
    동일 상수를 쓴다(실측 확인 — FBCore.bpl 은 실제 PE ImageBase 가 $140000000 이지만
    .map 의 세그먼트 오프셋은 여전히 $400000 기준으로 기록된다).
    주의: 따라서 모듈의 실제 PE ImageBase 를 동적으로 읽어(PE 헤더 파싱) PreferredBase 로 쓰면
    안 된다: Windows 로더가 ASLR 로 재배치한 모듈은 메모리상 헤더의 ImageBase 필드가
    (레거시 코드 호환을 위해) 실제 로드 베이스와 동일하게 관측되어, 동적으로 읽으면 재베이스가
    사실상 무효화되고 .dbg 주소와 항상 어긋나 유닛:라인 해석이 전부 실패한다. }
  MAP_NOMINAL_PREFERRED_BASE = $400000;

function _GetModuleHandleExW(dwFlags: DWORD; lpModuleName: Pointer; var phModule: HMODULE): BOOL; stdcall; external kernel32 name 'GetModuleHandleExW';
function GetModuleFromAddr(AAddr: Pointer; out AName: string; out ABase: UInt64): Boolean; forward;

{ ---- 모듈별 심볼 캐시 ---- }

class procedure TCrashReport.InitCache;
begin
  if FModuleCache = nil then
  begin
    InitializeCriticalSection(FCacheLock);
    FModuleCache := TDictionary<HMODULE, TModuleSymbols>.Create;
  end;
end;

class procedure TCrashReport.DoneCache;
begin
  FreeAndNil(FModuleCache);
  DeleteCriticalSection(FCacheLock);
end;

/// <summary>주소가 속한 모듈의 HMODULE(=베이스 주소)를 식별합니다.</summary>
/// <param name="AAddr">모듈 소속을 확인할 임의 주소</param>
/// <returns>식별된 모듈 핸들. 실패 시 0</returns>
class function TCrashReport.ModuleFromAddress(AAddr: UInt64): HMODULE;
var
  LModule: HMODULE;
begin
  Result := 0;
  LModule := 0;
  if _GetModuleHandleExW(
       GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS or GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
       Pointer(AAddr), LModule) then
  begin
    Result := LModule;
  end;
end;

/// <summary>
///   .dbg 머리(매직 'SCDB'·판·원래 크기)를 확인하고 이어지는 zlib 본문을 풉니다.
/// </summary>
/// <param name="AStream">머리 첫 바이트에 위치한 스트림(내장 꼬리 또는 외부 .dbg 파일)</param>
/// <param name="ALength">머리를 포함한 .dbg 전체 바이트 수</param>
/// <param name="ABody">풀린 본문(함수 테이블부터). 실패 시 nil</param>
/// <returns>판이 맞고 끝까지 풀었으면 True</returns>
/// <remarks>
///   판이 DB_VERSION 이 아니면(옛 비압축 v2 등) 읽지 않고 False 를 돌려준다 — 그 모듈은
///   심볼 없이 주소로 떨어진다. 손상된 본문은 EZDecompressionError/EReadError 를 내며
///   GetModuleSymbols 가 잡는다.
/// </remarks>
class function TCrashReport.DecodeDbg(const AStream: TStream; ALength: Int64; out ABody: TBytes): Boolean;
const
  DB_VERSION = 3;
  DB_HEADER_SIZE = 12;
  // deflate 의 이론상 최대 압축비가 약 1032:1 이다. 그보다 크다고 적힌 원래 크기는 손상이므로
  // 거대한 할당을 시도하기 전에 거른다.
  DEFLATE_MAX_RATIO = 1032;
  MAX_BODY_SIZE = 512 * 1024 * 1024;
var
  LMagic: array[0..3] of AnsiChar;
  LVersion: Cardinal;
  LRawSize: Cardinal;
begin
  Result := False;
  ABody := nil;
  if ALength <= DB_HEADER_SIZE then
  begin
    Exit;
  end;

  AStream.ReadBuffer(LMagic, 4);
  if (LMagic[0] <> 'S') or (LMagic[1] <> 'C') or (LMagic[2] <> 'D') or (LMagic[3] <> 'B') then
  begin
    Exit;
  end;

  AStream.ReadBuffer(LVersion, 4);
  if LVersion <> DB_VERSION then
  begin
    Exit;
  end;

  AStream.ReadBuffer(LRawSize, 4);
  var LPackedSize := ALength - DB_HEADER_SIZE;
  if (LRawSize = 0) or (LRawSize > MAX_BODY_SIZE) or (Int64(LRawSize) > LPackedSize * DEFLATE_MAX_RATIO) then
  begin
    Exit;
  end;

  // 주의: 압축본을 따로 메모리에 올리지 않고 파일에서 바로 푼다 — 크래시 시점의 최대 할당이
  //   옛 비압축 판과 같은 「원래 크기 하나」로 유지된다(+ zlib 상태 수십 KB).
  SetLength(ABody, LRawSize);
  var LInflate := TZDecompressionStream.Create(AStream);
  try
    LInflate.ReadBuffer(ABody[0], LRawSize);
  finally
    LInflate.Free;
  end;

  Result := True;
end;

/// <summary>모듈 파일 꼬리에 내장된 .dbg 를 풀어 읽고, 없으면 외부 &lt;module&gt;.dbg 로 폴백합니다.</summary>
/// <param name="AModule">대상 모듈(HMODULE). 파일 경로 조회에 사용</param>
/// <param name="ABytes">압축을 푼 .dbg 본문(함수 테이블부터). 실패 시 nil</param>
/// <returns>본문을 확보했으면 True. 판이 다르거나 없으면 False</returns>
class function TCrashReport.LoadDbgBytes(AModule: HMODULE; out ABytes: TBytes): Boolean;
const
  EMB_MAGIC: array[0..7] of AnsiChar = ('S','C','D','B','E','M','B',#0);
var
  LPath: array[0..MAX_PATH] of WideChar;
  LFooter: array[0..23] of Byte;   // magic(8)+size(8)+magic(8)
begin
  Result := False;
  ABytes := nil;
  if GetModuleFileNameW(AModule, LPath, MAX_PATH) = 0 then
  begin
    Exit;
  end;

  var LFile: string := LPath;
  if not FileExists(LFile) then
  begin
    Exit;
  end;

  var LStream := TFileStream.Create(LFile, fmOpenRead or fmShareDenyNone);
  try
    if LStream.Size >= 24 then
    begin
      LStream.Position := LStream.Size - 24;
      LStream.ReadBuffer(LFooter, 24);
      var LOk := True;
      for var I := 0 to 7 do
      begin
        if (LFooter[I] <> Byte(EMB_MAGIC[I])) or (LFooter[16 + I] <> Byte(EMB_MAGIC[I])) then
        begin
          LOk := False;
          Break;
        end;
      end;

      if LOk then
      begin
        var LSize: UInt64;
        Move(LFooter[8], LSize, 8);
        if (LSize > 0) and (LSize < UInt64(LStream.Size) - 24) then
        begin
          // 내장본이 있으면 판이 달라도 외부 파일로 넘어가지 않는다(종전과 같다).
          LStream.Position := Int64(LStream.Size) - 24 - Int64(LSize);
          Exit(DecodeDbg(LStream, Int64(LSize), ABytes));
        end;
      end;
    end;
  finally
    LStream.Free;
  end;

  LFile := ChangeFileExt(LFile, '.dbg');
  if FileExists(LFile) then
  begin
    var LExternal := TFileStream.Create(LFile, fmOpenRead or fmShareDenyNone);
    try
      Result := DecodeDbg(LExternal, LExternal.Size, ABytes);
    finally
      LExternal.Free;
    end;
  end;
end;

/// <summary>풀린 .dbg 본문(함수 테이블 + 라인 테이블)을 파싱해 모듈 심볼에 채웁니다.</summary>
/// <param name="ABytes">LoadDbgBytes 가 풀어 준 본문. 머리(매직·판·크기)는 이미 걷혀 있다</param>
/// <param name="ASyms">파싱 결과를 채울 모듈 심볼 레코드(Funcs/Lines)</param>
class procedure TCrashReport.ParseDbgBytes(const ABytes: TBytes; var ASyms: TModuleSymbols);
var
  LStream: TBytesStream;
  LCount: Cardinal;
  LNameLen: Word;
  LNameBytes: TBytes;
begin
  if Length(ABytes) < 8 then
  begin
    Exit;
  end;

  LStream := TBytesStream.Create(ABytes);
  try
    { 함수 테이블 }
    LStream.ReadBuffer(LCount, 4);
    { 손상/악의적 파일 방어: 항목당 최소 10바이트(Addr 8 + NameLen 2)이므로
      남은 스트림 바이트로 가능한 최대 항목 수를 계산해 상한을 둔다.
      LCount 가 상한을 넘으면 손상으로 간주하고 중단. }
    var LMaxEntries := (LStream.Size - LStream.Position) div 10;
    if Int64(LCount) > LMaxEntries then
    begin
      Exit;
    end;

    SetLength(ASyms.Funcs, LCount);
    for var I := 0 to Integer(LCount) - 1 do
    begin
      LStream.ReadBuffer(ASyms.Funcs[I].Addr, 8);
      LStream.ReadBuffer(LNameLen, 2);
      SetLength(LNameBytes, LNameLen);
      if LNameLen > 0 then
      begin
        LStream.ReadBuffer(LNameBytes[0], LNameLen);
      end;
      ASyms.Funcs[I].Name := TEncoding.UTF8.GetString(LNameBytes);
    end;

    { 라인 테이블 }
    if LStream.Position < LStream.Size then
    begin
      LStream.ReadBuffer(LCount, 4);
      { 손상/악의적 파일 방어: 항목당 최소 14바이트(Addr 8 + Line 4 + NameLen 2).
        남은 스트림으로 가능한 최대 항목 수를 넘으면 손상으로 간주하고 중단. }
      var LMaxLineEntries := (LStream.Size - LStream.Position) div 14;
      if Int64(LCount) > LMaxLineEntries then
      begin
        Exit;
      end;

      SetLength(ASyms.Lines, LCount);
      for var I := 0 to Integer(LCount) - 1 do
      begin
        LStream.ReadBuffer(ASyms.Lines[I].Addr, 8);
        LStream.ReadBuffer(ASyms.Lines[I].Line, 4);
        LStream.ReadBuffer(LNameLen, 2);
        SetLength(LNameBytes, LNameLen);
        if LNameLen > 0 then
        begin
          LStream.ReadBuffer(LNameBytes[0], LNameLen);
        end;
        ASyms.Lines[I].UnitName := TEncoding.UTF8.GetString(LNameBytes);
      end;
    end;
  finally
    LStream.Free;
  end;
end;

/// <summary>모듈의 심볼 테이블을 지연 로드하고 캐시합니다. 두 번째 호출부터는 캐시에서 즉시 반환.</summary>
/// <param name="AModule">대상 모듈(HMODULE)</param>
/// <returns>해당 모듈의 심볼 테이블(재베이스 기준값 포함)</returns>
class function TCrashReport.GetModuleSymbols(AModule: HMODULE): TModuleSymbols;
var
  LSyms: TModuleSymbols;
  LBytes: TBytes;
  LFound: Boolean;
begin
  InitCache;

  { 1차 조회: 락 안에서 짧게. TDictionary 는 스레드 안전하지 않으므로
    워커 스레드 크래시 + 메인 스레드 ShowExceptionDialog 동시 호출 시
    TryGetValue/AddOrSetValue 경합으로 딕셔너리가 손상될 수 있다. }
  EnterCriticalSection(FCacheLock);
  try
    LFound := FModuleCache.TryGetValue(AModule, Result);
  finally
    LeaveCriticalSection(FCacheLock);
  end;

  if LFound then
  begin
    Exit;
  end;

  { LoadDbgBytes/ParseDbgBytes 는 파일 I/O 로 수백ms 걸릴 수 있어 락 밖에서 수행.
    두 스레드가 동시에 같은 모듈을 처음 로드하면 중복 파싱이 발생할 수 있으나
    안전하며(각자 로컬 LSyms), 아래 2차 조회(double-checked)로 캐시 일관성을 보장한다. }
  FillChar(LSyms, SizeOf(LSyms), 0);
  LSyms.Loaded := True;
  LSyms.ActualBase := AModule;
  LSyms.PreferredBase := MAP_NOMINAL_PREFERRED_BASE;   // map2dbg 와 동일한 고정 규약(위 상수 설명 참조)

  try
    if LoadDbgBytes(AModule, LBytes) then
    begin
      ParseDbgBytes(LBytes, LSyms);
    end;
  except
    // 크래시 리포트를 쓰는 중이라 여기서 예외가 새면 보고서가 통째로 사라진다. 손상된 본문이나
    // 메모리 부족(EOutOfMemory 는 미리 만들어 둔 객체라 이 상황에서도 던져진다)이면 이 모듈은
    // 심볼 없이 주소로 떨어지게 두고 반쯤 채운 표는 버린다. 실패도 캐시해 다시 시도하지 않는다.
    LSyms.Funcs := nil;
    LSyms.Lines := nil;
  end;

  // 풀린 본문은 파싱이 끝나면 쓸모없다 — 캐시에는 표만 남긴다.
  LBytes := nil;

  { 2차 조회(double-checked): 락을 다시 잡고, 그 사이 다른 스레드가 이미
    채워뒀으면 그 결과를 그대로 재사용(중복 삽입 방지). }
  EnterCriticalSection(FCacheLock);
  try
    if not FModuleCache.TryGetValue(AModule, Result) then
    begin
      FModuleCache.AddOrSetValue(AModule, LSyms);
      Result := LSyms;
    end;
  finally
    LeaveCriticalSection(FCacheLock);
  end;
end;

/// <summary>
///   그 주소가 <b>알려진 함수 안</b>인지 .dbg 함수 테이블로 확인합니다. 스택에서 주운 후보를
///   거르는 데 씁니다.
/// </summary>
/// <remarks>
///   주의: 이 검증기가 이 저장소의 이점입니다 — 일반 스택 스캐너(JCL·madExcept)는 "코드처럼 보이는
///   값"에서 멈추므로 유령 프레임이 섞입니다.
///   주의: .dbg 가 없는 모듈은 판정할 수 없으므로 <b>True 를 돌려줍니다</b>(모른다 ≠ 가짜).
///   거르는 쪽으로 기울면 시스템 DLL 프레임이 통째로 사라집니다.
/// </remarks>
/// <param name="AAddr">검사할 주소.</param>
/// <returns>알려진 함수 안이거나 판정할 수 없으면 True.</returns>
class function TCrashReport.IsKnownFunctionAddr(AAddr: UInt64): Boolean;
begin
  Result := True;

  var LModule := ModuleFromAddress(AAddr);

  if LModule = 0 then
  begin
    Exit(False);
  end;

  var LSyms := GetModuleSymbols(LModule);

  if Length(LSyms.Funcs) = 0 then
  begin
    { .dbg 가 없는 모듈 — 판정할 수 없다. }
    Exit;
  end;

  var LRel := AAddr - LSyms.ActualBase + LSyms.PreferredBase;

  { Funcs 는 주소 오름차순이다. 마지막으로 LRel 이하인 항목을 찾는다. }
  var LLo := 0;
  var LHi := High(LSyms.Funcs);
  var LBest := -1;

  while LLo <= LHi do
  begin
    var LMid := (LLo + LHi) div 2;

    if LSyms.Funcs[LMid].Addr <= LRel then
    begin
      LBest := LMid;
      LLo := LMid + 1;
    end
    else
    begin
      LHi := LMid - 1;
    end;
  end;

  if LBest < 0 then
  begin
    Exit(False);
  end;

  { 다음 함수 시작 전이면 그 함수 안이다. 마지막 함수면 상한을 알 수 없으니 통과시킨다. }
  if LBest < High(LSyms.Funcs) then
  begin
    Result := LRel < LSyms.Funcs[LBest + 1].Addr;
  end;
end;

{ ---- 주소 해석 (다중모듈) ---- }

/// <summary>모듈 심볼(재베이스된 상대주소 기준)에서 유닛:라인 정보를 이분탐색으로 조회합니다.</summary>
/// <param name="ASyms">GetModuleSymbols 로 확보한 모듈 심볼 테이블</param>
/// <param name="ARelAddr">dbg 주소 기준(PreferredBase 기준)으로 재베이스된 상대 주소</param>
/// <returns>'유닛명:라인번호' 형식 문자열. 근접 라인 항목이 없으면 빈 문자열</returns>
class function TCrashReport.ResolveLineIn(const ASyms: TModuleSymbols; ARelAddr: UInt64): string;
var
  LLo, LHi, LMid, LBestIdx: Integer;
begin
  Result := '';
  if Length(ASyms.Lines) = 0 then
  begin
    Exit;
  end;

  LLo := 0;
  LHi := Length(ASyms.Lines) - 1;
  LBestIdx := -1;
  while LLo <= LHi do
  begin
    LMid := (LLo + LHi) div 2;
    if ASyms.Lines[LMid].Addr <= ARelAddr then
    begin
      LBestIdx := LMid;
      LLo := LMid + 1;
    end
    else
    begin
      LHi := LMid - 1;
    end;
  end;

  if (LBestIdx >= 0) and ((ARelAddr - ASyms.Lines[LBestIdx].Addr) < 8192) then
  begin
    Result := Format('%s:%d', [ASyms.Lines[LBestIdx].UnitName, ASyms.Lines[LBestIdx].Line]);
  end;
end;

/// <summary>UseDbgHelp 프로퍼티의 setter. 주의: C1(리뷰) 수정 — LoadAPIs 의 dbghelp.dll 로드
///   차단만으로는 부족했다. TSymbolResolver.Resolve → EnsureLoaded 가 첫 주소 해석
///   시점(크래시 리포트 작성 중)에 자가 초기화하며 그 안에서 독립적으로 dbghelp.dll 을
///   로드하므로, 그 클래스의 Enabled 스위치도 여기서 함께 동기화해야 "로드 자체를 막는다"
///   계약이 실제로 지켜진다.</summary>
class procedure TCrashReport.SetUseDbgHelp(const AValue: Boolean);
begin
  FUseDbgHelp := AValue;
  TSymbolResolver.Enabled := AValue;
end;

/// <summary>런타임 주소가 속한 모듈을 식별해 유닛:라인을 조회합니다. 하위호환용 — 내부적으로 ResolveLineIn 에 위임.</summary>
/// <param name="AAddr">해석할 런타임 주소</param>
/// <returns>'유닛명:라인번호' 형식 문자열. 실패 시 빈 문자열</returns>
class function TCrashReport.ResolveLine(AAddr: UInt64): string;
var
  LModule: HMODULE;
  LSyms: TModuleSymbols;
begin
  Result := '';
  LModule := ModuleFromAddress(AAddr);
  if LModule = 0 then
  begin
    Exit;
  end;

  LSyms := GetModuleSymbols(LModule);
  Result := ResolveLineIn(LSyms, AAddr - LSyms.ActualBase + LSyms.PreferredBase);
end;

/// <summary>런타임 주소를 함수명(+오프셋)·유닛:라인·모듈명!오프셋 순으로 해석합니다.
///   dbghelp/PDB(TSymbolResolver)를 우선 시도하고, 실패하면 모듈별 지연로드 .dbg 심볼로 폴백합니다.
///   메인 .exe·모든 로드된 .bpl/.dll 을 동일 경로로 처리(다중모듈).</summary>
/// <param name="AAddr">해석할 런타임 주소</param>
/// <returns>해석된 사람이 읽을 수 있는 위치 문자열. 완전히 실패하면 '0x' 로 시작하는 원본 주소</returns>
class function TCrashReport.ResolveAddress(AAddr: UInt64): string;
var
  LModule: HMODULE;
  LSyms: TModuleSymbols;
  LRel: UInt64;
  LLo, LHi, LMid, LBestIdx: Integer;
  LModName: array[0..MAX_PATH] of WideChar;
  LOffset: UInt64;
  LLine: string;
begin
  // 1) dbghelp/PDB 우선(기존, 다중모듈 자동) — 단, "진짜 함수 심볼(FnOk)"을 찾고
  //    그 심볼로부터의 오프셋이 작은(=실제 그 함수 안) 경우에만 채택.
  // dbghelp 는 invade=True 로 로드된 모든 모듈을 제네릭하게 등록하므로, PDB/임베디드 디버그
  // 정보가 없는 .bpl(예: FBCore, {$DEBUGINFO OFF})도 "모듈명+오프셋" 형태를 반환해버린다.
  // 이를 "raw 16진 주소가 아니면 성공"으로 보고 Exit 하면 아래 2)의 훨씬 정확한
  // map2dbg 내장 .dbg 유닛:라인 해석이 dbghelp 초기화 이후로는 전혀 발동하지 않는다.
  // 그래서 FnOk 로 "실제 심볼 발견" 여부만 가려서 채택.
  // 주의: 메인 .exe 는 export 테이블에 `_dbk_fcall_wrapper` 등 몇 개의 심볼만 노출한다.
  //   PDB 가 없으면 dbghelp 는 이들 중 "가장 가까운 export"를 오프셋 수 MB 를 붙여 반환하며
  //   FnOk=True 가 된다. 그대로 채택하면 내장 .dbg 의 정확한 유닛:라인이 export 이름+거대
  //   오프셋으로 가려진다(데모 CrashDemo.exe 에서 실측). 오프셋이 함수 크기 상한을 넘으면
  //   "진짜 그 함수"가 아니므로 기각하고 아래 .dbg 해석으로 넘긴다.
  // 주의: 서식에 방금 얻은 LDbg 를 그대로 넘긴다 — 인자 없는 FormatAddress 는 안에서 Resolve 를
  //   다시 돌아, 채택된 프레임마다 dbghelp 왕복(SymFromAddrW+SymGetLineFromAddrW64+
  //   SymGetModuleInfoW64, 전부 전역 락 안)이 두 배가 됐다.
  var LDbg := TSymbolResolver.Resolve(AAddr);
  if TSymbolResolver.IsAvailable and LDbg.FnOk and (LDbg.Offset < $10000) then
  begin
    Result := TSymbolResolver.FormatAddress(AAddr, LDbg);
    Exit;
  end;

  // 2) 다중모듈 .dbg
  LModule := ModuleFromAddress(AAddr);
  if LModule = 0 then
  begin
    Result := Format('0x%.16x', [AAddr]);
    Exit;
  end;

  LSyms := GetModuleSymbols(LModule);

  // 재베이스: 런타임주소 → dbg주소(선호베이스 기준)
  LRel := AAddr - LSyms.ActualBase + LSyms.PreferredBase;

  LLine := ResolveLineIn(LSyms, LRel);

  if Length(LSyms.Funcs) > 0 then
  begin
    LLo := 0;
    LHi := Length(LSyms.Funcs) - 1;
    LBestIdx := -1;
    while LLo <= LHi do
    begin
      LMid := (LLo + LHi) div 2;
      if LSyms.Funcs[LMid].Addr <= LRel then
      begin
        LBestIdx := LMid;
        LLo := LMid + 1;
      end
      else
      begin
        LHi := LMid - 1;
      end;
    end;

    if LBestIdx >= 0 then
    begin
      LOffset := LRel - LSyms.Funcs[LBestIdx].Addr;

      { 주의: 상한 정책: 다음 함수 항목이 있으면 그 시작 주소가 "이 함수 안"의 정확한 상한이다
        (그 너머는 이미 다른 함수 영역). 마지막 함수는 다음 항목이 없어 상한을 알 수 없다.
        map2dbg 는 Win32 .map 의 세그먼트 0001(.text/CODE)만 함수 테이블로 인코딩하고
        세그먼트 0002(.itext/ICODE — .fpr 메인 프로그램 블록·유닛 initialization/
        finalization 이 이 세그먼트에 놓이는 Win32 전용 링커 배치)는 통째로 빠진다.
        그 결과 ICODE 안의 주소를 조회하면 이분탐색이 .text 세그먼트의 마지막 함수로
        떨어진다. 마지막 함수를 무제한 허용하면 수만 바이트 오프셋과 함께 그 이름을 그대로
        채택한다(예: Win32 `Finalization +$61F2`. Win64 는 ICODE 분리가 없어 같은 주소가
        정확히 `GoalProbe.GoalProbe`로 해석된다).
        검증 불가한 마지막 함수는 라인 매칭과 동일한 보수적 상한($2000)만 허용해
        "모른다"(모듈!오프셋으로 폴백)를 그럴듯한 오답보다 우선한다. }
      var LMaxOffset: UInt64;
      if LBestIdx < High(LSyms.Funcs) then
      begin
        LMaxOffset := LSyms.Funcs[LBestIdx + 1].Addr - LSyms.Funcs[LBestIdx].Addr;
        if LMaxOffset > $10000 then
        begin
          LMaxOffset := $10000;
        end;
      end
      else
      begin
        LMaxOffset := $2000;
      end;

      if LOffset < LMaxOffset then
      begin
        if LLine <> '' then
        begin
          Result := Format('%s [%s]', [LSyms.Funcs[LBestIdx].Name, LLine]);
        end
        else
        begin
          Result := Format('%s +$%x', [LSyms.Funcs[LBestIdx].Name, LOffset]);
        end;
        Exit;
      end;
    end;
  end;

  if LLine <> '' then
  begin
    Result := LLine;
    Exit;
  end;

  // 심볼 없음 → 모듈명!오프셋
  if GetModuleFileNameW(LModule, LModName, MAX_PATH) > 0 then
  begin
    Result := Format('%s!0x%x', [ExtractFileName(string(LModName)), AAddr - LSyms.ActualBase]);
  end
  else
  begin
    Result := Format('0x%.16x', [AAddr]);
  end;
end;

class function TCrashReport.IsTraceableFrame(const AResolved: string): Boolean;
begin
  { 주의: <b>이 판정은 한 곳에만 둔다.</b> 렌더러마다 각자 필터를 적으면 어긋난다 —
    <c>Contains('.dll ')</c>(뒤에 <b>공백</b>)처럼 적힌 필터는 실제 출력인 <c>foo.dll!0x1234</c> 를
    한 번도 걸러내지 못하고, 필터가 있는데 아무것도 안 걸러지는 상태로 남는다. }
  if FShowSystemFrames or (AResolved = '') then
  begin
    Exit(True);
  end;

  { 유닛:라인이 붙었으면 우리 코드다 — 내장 .dbg 나 PDB 가 그 주소를 안다는 뜻이다. }
  if AResolved.Contains('[') then
  begin
    Exit(True);
  end;

  { 서식은 "이름" 또는 "이름 +$오프셋" 이다(ResolveAddress·TSymbolResolver.FormatAddress). }
  var LName := AResolved;
  var LSep := LName.IndexOf(' +$');
  if LSep > 0 then
  begin
    LName := LName.Substring(0, LSep);
  end;

  { 주의: '~' 는 <b>export 테이블에서 추정한</b> 이름이라는 표시다(FormatAddress). PDB 없는 시스템
    DLL 이 전부 여기 오고, 주석이 적어 두었듯 이름이 엉뚱할 수도 있다. }
  if LName.StartsWith('~') then
  begin
    Exit(False);
  end;

  { 주의: 심볼 없는 <b>앱 실행 파일</b> 프레임은 남긴다 — 앱 코드의 자리라 모듈·오프셋만으로도 map 파일로 찾아갈 수 있다.
    지우면 .dbg 를 넣지 않은 앱에서 난 예외의 스택이 RTL 한 줄만 남는다. }
  if LName.Contains('.exe!') then
  begin
    Exit(True);
  end;

  { 'mod!0x1234' · '0x00007ff…' — 심볼이 아예 없다. }
  if LName.Contains('!') or LName.StartsWith('0x') then
  begin
    Exit(False);
  end;

  { 'ntdll.dll' 처럼 모듈 이름만 나온 것. 델파이 유닛 이름은 이 확장자로 끝나지 않는다. }
  if LName.EndsWith('.dll', True) or LName.EndsWith('.exe', True) or LName.EndsWith('.bpl', True) then
  begin
    Exit(False);
  end;

  { 주의: 유닛으로 한정되지 않은 이름은 DLL export 다(<c>Ordinal95</c>·<c>Ordinal2635</c> — 서수만
    내보내는 시스템 DLL 이 이렇게 나온다). 델파이 심볼은 언제나 <c>유닛.무엇</c> 꼴이다. }
  Result := LName.Contains('.');
end;

{ ---- 스택 워킹(해석·서식) — 수집은 System.StackWalk(x64=RtlVirtualUnwind, x86=EBP 체인+스캔) ---- }

class function TCrashReport.WalkStack(AContext: PContext; AMaxFrames: Integer): TArray<string>;
var
  LFrames: TStackWalkFrames;
  LList: TList<string>;
begin
  Result := nil;

  { 주의: 수집은 System.StackWalk 이 한다 — 무할당·rtl-only. 여기서부터는 비치명 경로라 할당해도 된다.
    x86/x64 모두 CollectFrames 로 통일 — 아키텍처 차이는 System.StackWalk 안에만 있다. }
  if not CollectFrames(AContext, LFrames) then
  begin
    Exit;
  end;

  var LMax := AMaxFrames;

  if LMax > LFrames.Count then
  begin
    LMax := LFrames.Count;
  end;

  LList := TList<string>.Create;
  try
    for var I := 0 to LMax - 1 do
    begin
      var LAddr := LFrames.Addrs[I];

      { 주의: 반환 주소는 call 다음 명령을 가리킨다 — 호출문이 함수의 마지막 문장이면 다음 줄로
        귀속돼 유닛:라인이 한 줄 밀린다. 크래시 지점 자체인 첫 foContext 프레임만 원 주소
        그대로 두고, 호출자 프레임(인덱스>0 또는 foChain/foScan)은 -1 한 주소로 해석한다.
        IsKnownFunctionAddr 도 같은 보정 주소로 판정해야 ResolveAddress 가 채택할 함수와
        같은 함수를 놓고 안/밖을 가린다(둘이 다른 주소를 보면 판정과 표시가 어긋난다). }
      var LResolveAddr := LAddr;

      if (I > 0) or (LFrames.Origins[I] in [foChain, foScan]) then
      begin
        Dec(LResolveAddr);
      end;

      if LFrames.Origins[I] = foScan then
      begin
        { 주의: 스캔으로 주운 것만 거른다. 체인 프레임은 근거가 달라 검증에 실패해도 버리지
          않는다 — .dbg 가 없는 시스템 DLL 이 정상적으로 여기 온다. }
        if not IsKnownFunctionAddr(LResolveAddr) then
        begin
          Continue;
        end;
      end;

      var LResolved := ResolveAddress(LResolveAddr);

      { 추적할 수 없는 시스템 프레임은 말없이 건너뛴다(ShowSystemFrames 참조).
        가장 안쪽 프레임은 그 자체가 답일 수 있어 감추지 않는다. }
      if (I > 0) and not IsTraceableFrame(LResolved) then
      begin
        Continue;
      end;

      if LFrames.Origins[I] = foScan then
      begin
        { 주의: 불확실 표시 없이 섞으면 읽는 사람이 확실한 프레임과 추정을 구별할 수 없다.
          크래시 리포트에서 이건 없는 호출을 쫓게 만든다. }
        LList.Add(Format(' [%2d] ? %s', [I, LResolved]));
      end
      else
      begin
        LList.Add(Format(' [%2d] %s', [I, LResolved]));
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

{ ---- RtlCaptureStackBackTrace 기반 (LogException용 폴백) ---- }

class function TCrashReport.CaptureStackTrace(ASkip: Integer; AMaxFrames: Integer): TArray<string>;
var
  LFrames: array[0..63] of Pointer;
  LCount: Integer;
  LList: TList<string>;
begin
  Result := nil;
  if not Assigned(_RtlCaptureStackBackTrace) then
    Exit;

  if AMaxFrames > 64 then
    AMaxFrames := 64;

  LCount := _RtlCaptureStackBackTrace(ASkip, AMaxFrames, @LFrames[0], nil);
  LList := TList<string>.Create;
  try
    for var I := 0 to LCount - 1 do
    begin
      var LResolved := ResolveAddress(UInt64(LFrames[I]));

      { 추적할 수 없는 시스템 프레임은 말없이 감춘다(ShowSystemFrames 참조). }
      if (I > 0) and not IsTraceableFrame(LResolved) then
      begin
        Continue;
      end;

      LList.Add(Format(' [%2d] %s', [I, LResolved]));
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

{$ENDIF}
{ ---- 리포트 출력 ---- }

{ 리포트 제목(「CRASH: <종류>」)으로 크래시 종류를 알린다. 크래시가 아닌 제목이면 부르지 않는다. }
procedure MarkCrashFromTitle(const ATitle: string);
begin
  if not Assigned(GCrashMarkProc) or not ATitle.StartsWith('CRASH: ') then
  begin
    Exit;
  end;

  var LType: Cardinal := CRASH_OTHER;
  if ATitle.EndsWith('ACCESS_VIOLATION') then
    LType := CRASH_ACCESS_VIOLATION
  else
  if ATitle.EndsWith('STACK_OVERFLOW') then
    LType := CRASH_STACK_OVERFLOW
  else
  if ATitle.EndsWith('HANG') then
    LType := CRASH_HANG;

  try
    GCrashMarkProc(LType);
  except
    // 기록 실패가 리포트 작성을 막지 않는다.
  end;
end;

class procedure TCrashReport.WriteReport(const ATitle: string; const ALines: TArray<string>);
var
  LFile: TextFile;
  LPath: string;
begin
  MarkCrashFromTitle(ATitle);

  { shutdown 단계엔 RTL string/file IO 가 손상 가능 — skip.
    raw marker + crash_finalize.log 만 남김 (Win32 API only). }
  if FShuttingDown then
    Exit;

  try
    ForceDirectories(FLogDir);

    var LDir := FLogDir;
    if LDir = '' then
      LDir := ExtractFilePath(ParamStr(0));
    { 주의: 파일명이 초 단위라 같은 초에 두 번 쓰면 Rewrite 가 앞의 리포트를 덮어써 유실된다.
      재진입 래치가 모든 경로에서 풀리므로 연속 리포트는 정상 동작이고, 실제로 부딪힌다.
      이미 있으면 -2, -3 … 을 붙여 비켜 간다(상한을 두어 무한 탐색을 막는다). }
    LPath := TPath.Combine(LDir, 'crash_' + FormatDateTime('yyyymmdd_hhnnss', Now) + '.log');

    if TFile.Exists(LPath) then
    begin
      var LBase := Copy(LPath, 1, Length(LPath) - Length('.log'));
      var LFound := False;

      for var LSeq := 2 to 99 do
      begin
        var LTry := LBase + '-' + IntToStr(LSeq) + '.log';

        if not TFile.Exists(LTry) then
        begin
          LPath := LTry;
          LFound := True;

          Break;
        end;
      end;

      { 주의: -2~-99 까지 전부 소진되면(짧은 시간에 크래시 다발) LPath 가 원래 이름 그대로
        남아 기존 리포트를 덮어썼다. 밀리초 틱 + PID 를 붙여 충돌 가능성을 사실상
        없앤 이름으로 폴백한다 — GetTickCount64/GetCurrentProcessId 는 할당 없는
        Win32 API 라 크래시 핸들러 안에서도 안전하다. 이 폴백 이름조차 이미 있으면
        (사실상 불가능) 더 비켜가지 않고 그대로 쓴다 — 크래시 핸들러 안에서는
        "무엇이든 기록되는 것"이 완벽한 유일성보다 우선이다. }
      if not LFound then
      begin
        LPath := LBase + '-' + IntToStr(GetTickCount64) + '-' + IntToStr(GetCurrentProcessId) + '.log';
      end;
    end;

    { 주의: 파일에 쓸 본문과 훅(GCrashReportProc)에 넘길 본문을 지역 변수 하나(LBody)로
      통일한다 — 파일에는 ATitle+타임스탬프+빈줄을 쓰고 훅에는 ALines 만 넘기면, 그대로
      업로드하는 소비자가 크래시 종류와 시각을 조용히 잃는다. 형식을 두 벌로 두면
      벌어지므로 여기서 한 번만 조합한다. }
    var LBody := ATitle + sLineBreak + FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now) +
      sLineBreak + sLineBreak + string.Join(sLineBreak, ALines);

    AssignFile(LFile, LPath);
    Rewrite(LFile);
    try
      Write(LFile, LBody);
      WriteLn(LFile);   // 파일 말미 개행 보존(기존 WriteLn 누적 방식과 동일한 바이트 결과)

      Flush(LFile);
    finally
      CloseFile(LFile);
    end;

    { 주의: 리포트가 파일로 완성된 뒤에만 발화한다 — 쓰다 만 파일 경로를 앱에 주면 안 된다.
      훅 예외는 삼킨다(전송 실패가 리포트 작성을 무너뜨리면 안 된다). LBody 는 위에서
      파일에 쓴 것과 같은 문자열이라 소비자가 파일을 다시 읽지 않아도 된다. }
    if Assigned(GCrashReportProc) then
    begin
      try
        GCrashReportProc(LPath, LBody);
      except
        // 훅 실패는 리포트 작성 성공에 영향을 주지 않는다 — 의도적으로 삼킨다.
      end;
    end;
  except
    on E: Exception do
      OutputDebugString(PChar(Format('[CrashReport] breadcrumb error: %s', [E.Message])));
  end;
end;

class procedure TCrashReport.LogException(const AContext: string; E: Exception);
var
  LLines: TList<string>;
  LStack: TArray<string>;
begin
  LLines := TList<string>.Create;
  try
    LLines.Add('Context: ' + AContext);
    LLines.Add('Exception: ' + E.ClassName);
    LLines.Add('Message: ' + E.Message);

    { E4: E.StackTrace 기록 (예외 발생 시점의 정확한 스택) }
    var LExcStack := StackTraceOf(E);
    if LExcStack <> '' then
    begin
      LLines.Add('');
      LLines.Add('Exception.StackTrace:');
      LLines.Add(LExcStack);
    end;

    LLines.Add('');
    LLines.Add('Stack trace (capture point):');
    LStack := CaptureStackTrace(2, 30);
    LLines.AddRange(LStack);
    WriteReport('Exception', LLines.ToArray);
  finally
    LLines.Free;
  end;
end;

{$IFDEF MSWINDOWS}
{ ---- 유틸: 모듈 정보 ---- }

function OpenThread(dwDesiredAccess: DWORD; bInheritHandle: BOOL; dwThreadId: DWORD): THandle; stdcall; external kernel32 name 'OpenThread';

function GetModuleFromAddr(AAddr: Pointer; out AName: string; out ABase: UInt64): Boolean;
const
  FLAG_FROM_ADDRESS = $00000004;
  FLAG_UNCHANGED_REFCOUNT = $00000002;
var
  LModule: HMODULE;
  LBuf: array[0..MAX_PATH] of Char;
begin
  Result := False;
  AName := '';
  ABase := 0;
  LModule := 0;
  if _GetModuleHandleExW(FLAG_FROM_ADDRESS or FLAG_UNCHANGED_REFCOUNT, AAddr, LModule) then
  begin
    ABase := UInt64(LModule);
    if GetModuleFileName(LModule, LBuf, MAX_PATH) > 0 then
      AName := ExtractFileName(LBuf);

    Result := True;
  end;
end;

procedure CollectModuleList(ALines: TList<string>);
type
  TEnumProcessModules = function(hProcess: THandle; lphModule: PHMODULE; cb: DWORD; var lpcbNeeded: DWORD): BOOL; stdcall;
var
  LPsApi: HMODULE;
  LEnum: TEnumProcessModules;
  LModules: array[0..511] of HMODULE;
  LNeeded: DWORD;
  LBuf: array[0..MAX_PATH] of Char;
  LCount: Integer;
begin
  LPsApi := LoadLibrary('psapi.dll');
  if LPsApi = 0 then
    Exit;

  try
    @LEnum := GetProcAddress(LPsApi, 'EnumProcessModules');
    if not Assigned(LEnum) then
      Exit;

    if not LEnum(GetCurrentProcess, @LModules[0], SizeOf(LModules), LNeeded) then
      Exit;

    LCount := LNeeded div SizeOf(HMODULE);
    for var I := 0 to LCount - 1 do
    begin
      if GetModuleFileName(LModules[I], LBuf, MAX_PATH) > 0 then
        ALines.Add(Format('  0x%.16x  %s', [UInt64(LModules[I]), ExtractFileName(LBuf)]));
    end;
  finally
    FreeLibrary(LPsApi);
  end;
end;

procedure CollectMemoryInfo(ALines: TList<string>);
type
  TProcessMemoryCounters = record
    cb: DWORD;
    PageFaultCount: DWORD;
    PeakWorkingSetSize: NativeUInt;
    WorkingSetSize: NativeUInt;
    QuotaPeakPagedPoolUsage: NativeUInt;
    QuotaPagedPoolUsage: NativeUInt;
    QuotaPeakNonPagedPoolUsage: NativeUInt;
    QuotaNonPagedPoolUsage: NativeUInt;
    PagefileUsage: NativeUInt;
    PeakPagefileUsage: NativeUInt;
  end;

  TGetProcessMemoryInfo = function(hProcess: THandle; var pmc: TProcessMemoryCounters; cb: DWORD): BOOL; stdcall;
var
  LPsApi: HMODULE;
  LGetMem: TGetProcessMemoryInfo;
  LMem: TProcessMemoryCounters;
  LGlobalMem: TMemoryStatusEx;
begin
  LPsApi := LoadLibrary('psapi.dll');
  if LPsApi <> 0 then
  try
    @LGetMem := GetProcAddress(LPsApi, 'GetProcessMemoryInfo');
    if Assigned(LGetMem) then
    begin
      FillChar(LMem, SizeOf(LMem), 0);
      LMem.cb := SizeOf(LMem);
      if LGetMem(GetCurrentProcess, LMem, SizeOf(LMem)) then
      begin
        ALines.Add(Format('  Working Set: %.1f MB', [LMem.WorkingSetSize / (1024 * 1024)]));
        ALines.Add(Format('  Peak Working Set: %.1f MB', [LMem.PeakWorkingSetSize / (1024 * 1024)]));
        ALines.Add(Format('  Page File: %.1f MB', [LMem.PagefileUsage / (1024 * 1024)]));
      end;
    end;
  finally
    FreeLibrary(LPsApi);
  end;

  FillChar(LGlobalMem, SizeOf(LGlobalMem), 0);
  LGlobalMem.dwLength := SizeOf(LGlobalMem);
  if GlobalMemoryStatusEx(LGlobalMem) then
  begin
    ALines.Add(Format('  System Total: %.0f MB, Available: %.0f MB (%d%% used)',
      [LGlobalMem.ullTotalPhys / (1024 * 1024),
       LGlobalMem.ullAvailPhys / (1024 * 1024),
       LGlobalMem.dwMemoryLoad]));
  end;
end;

{ ---- OS/시스템 정보 ---- }

procedure CollectSystemInfo(ALines: TList<string>);
type
  TOSVersionInfoExW = record
    dwOSVersionInfoSize: DWORD;
    dwMajorVersion: DWORD;
    dwMinorVersion: DWORD;
    dwBuildNumber: DWORD;
    dwPlatformId: DWORD;
    szCSDVersion: array[0..127] of WideChar;
    wServicePackMajor: Word;
    wServicePackMinor: Word;
    wSuiteMask: Word;
    wProductType: Byte;
    wReserved: Byte;
  end;

  TRtlGetVersion = function(var lpVersionInformation: TOSVersionInfoExW): LONG; stdcall;
  TGetGuiResources = function(hProcess: THandle; uiFlags: DWORD): DWORD; stdcall;

var
  LNtdll: HMODULE;
  LGetVer: TRtlGetVersion;
  LOsVer: TOSVersionInfoExW;
  LSysInfo: TSystemInfo;
  LUptime: UInt64;
  LUser32: HMODULE;
  LGetGui: TGetGuiResources;
  LGdi, LUser: DWORD;
begin
  { OS 버전 }
  LNtdll := GetModuleHandle('ntdll.dll');
  if LNtdll <> 0 then
  begin
    @LGetVer := GetProcAddress(LNtdll, 'RtlGetVersion');
    if Assigned(LGetVer) then
    begin
      FillChar(LOsVer, SizeOf(LOsVer), 0);
      LOsVer.dwOSVersionInfoSize := SizeOf(LOsVer);
      if LGetVer(LOsVer) = 0 then
        ALines.Add(Format('  OS: Windows %d.%d Build %d', [LOsVer.dwMajorVersion, LOsVer.dwMinorVersion, LOsVer.dwBuildNumber]));
    end;
  end;

  { CPU }
  GetSystemInfo(LSysInfo);
  ALines.Add(Format('  Processors: %d', [LSysInfo.dwNumberOfProcessors]));

  { 앱 실행 시간 }
  LUptime := (GetTickCount64 - TCrashReport.FStartTick) div 1000;
  ALines.Add(Format('  App Uptime: %d:%02d:%02d', [LUptime div 3600, (LUptime div 60) mod 60, LUptime mod 60]));

  { GDI / USER 핸들 수 }
  LUser32 := GetModuleHandle('user32.dll');
  if LUser32 <> 0 then
  begin
    @LGetGui := GetProcAddress(LUser32, 'GetGuiResources');
    if Assigned(LGetGui) then
    begin
      LGdi := LGetGui(GetCurrentProcess, 0 {GR_GDIOBJECTS});
      LUser := LGetGui(GetCurrentProcess, 1 {GR_USEROBJECTS});
      ALines.Add(Format('  GDI Objects: %d, USER Objects: %d', [LGdi, LUser]));
    end;
  end;

  { 커맨드 라인 — 값은 가린다(CrashRedactCommandLine 참조). }
  ALines.Add('  CommandLine: ' + CrashRedactCommandLine(GetCommandLine));
end;

{$ENDIF}
function CrashRedactCommandLine(const ACmdLine: string): string;
begin
  Result := '';
  var LPos := 1;
  var LLen := Length(ACmdLine);
  var LIndex := 0;

  while LPos <= LLen do
  begin
    while (LPos <= LLen) and CharInSet(ACmdLine[LPos], [' ', #9]) do
    begin
      Inc(LPos);
    end;

    if LPos > LLen then
    begin
      Break;
    end;

    // 따옴표 안의 공백은 끊지 않는다. 이스케이프까지 풀 필요는 없다 — 잘못 끊어도 더 가릴 뿐이다.
    var LStart := LPos;
    var LQuoted := False;
    while (LPos <= LLen) and (LQuoted or not CharInSet(ACmdLine[LPos], [' ', #9])) do
    begin
      if ACmdLine[LPos] = '"' then
      begin
        LQuoted := not LQuoted;
      end;

      Inc(LPos);
    end;

    var LToken := Copy(ACmdLine, LStart, LPos - LStart);
    var LOut: string;
    if LIndex = 0 then
    begin
      LOut := LToken;
    end
    else
    if LToken.StartsWith('-') then
    begin
      var LEq := Pos('=', LToken);
      if LEq > 0 then
      begin
        LOut := Copy(LToken, 1, LEq) + '***';
      end
      else
      begin
        LOut := LToken;
      end;
    end
    else
    begin
      LOut := '<arg>';
    end;

    if Result <> '' then
    begin
      Result := Result + ' ';
    end;

    Result := Result + LOut;
    Inc(LIndex);
  end;
end;

{$IFDEF MSWINDOWS}
{ ---- Delphi 예외 메시지 추출 ---- }

function ExtractDelphiExceptionMessage(AExcInfo: PExceptionPointers): string;
begin
  Result := '';

  if AExcInfo.ExceptionRecord.ExceptionCode <> DELPHI_EXCEPTION_CODE then
    Exit;

  if AExcInfo.ExceptionRecord.NumberParameters < 7 then
    Exit;

  try
    var LObj := TObject(AExcInfo.ExceptionRecord.ExceptionInformation[1]);
    if (LObj <> nil) and (LObj is Exception) then
      Result := Exception(LObj).ClassName + ': ' + Exception(LObj).Message;
  except
    Result := '(failed to read Delphi exception)';
  end;
end;

{ ---- 예외 체인 워킹 ---- }

procedure CollectExceptionChain(AExcInfo: PExceptionPointers; ALines: TList<string>);
var
  LRec: Pointer; { PExceptionRecord — 타입 스코프 충돌 회피 }
  LDepth: Integer;
  LCodeStr: string;
  LCode: DWORD;
  LAddr: Pointer;
  LNext: Pointer;
begin
  LRec := AExcInfo.ExceptionRecord.ExceptionRecord;
  LDepth := 0;

  while (LRec <> nil) and (LDepth < 8) do
  begin
    LCode := PExceptionRecord(LRec).ExceptionCode;
    LAddr := PExceptionRecord(LRec).ExceptionAddress;
    LNext := PExceptionRecord(LRec).ExceptionRecord;

    case LCode of
      $C0000005:
        LCodeStr := 'ACCESS_VIOLATION';
      $C00000FD:
        LCodeStr := 'STACK_OVERFLOW';
      DELPHI_EXCEPTION_CODE:
        LCodeStr := 'DELPHI_EXCEPTION';
    else
      LCodeStr := Format('0x%.8x', [LCode]);
    end;

    ALines.Add(Format('  [%d] %s at %s', [LDepth, LCodeStr, TCrashReport.ResolveAddress(UInt64(LAddr))]));

    LRec := LNext;
    Inc(LDepth);
  end;
end;

{ ---- 해제된 객체 클래스 추정 (AV 시 VMT 분석) ---- }

procedure TryIdentifyObject(AAddr: UInt64; ALines: TList<string>);
var
  LPtr: Pointer;
  LVmt: Pointer;
  LClass: TClass;
  LClassName: string;
begin
  { AV 대상 주소에서 객체 포인터를 추론: 주소가 작은 오프셋이면 Self 포인터를 역추적 }
  { AAddr 자체가 객체의 필드 접근이었다면, 실제 Self는 RCX/RDX 등 레지스터에 있음 }
  { 여기서는 AV 대상 주소가 아닌 RCX(Self 후보)를 검사 }
  if AAddr < $10000 then
    Exit; { 낮은 주소는 NULL 포인터 역참조 }

  LPtr := Pointer(AAddr);

  { 메모리 읽기 가능 여부 확인 }
  var LMbi: TMemoryBasicInformation;
  if VirtualQuery(LPtr, LMbi, SizeOf(LMbi)) = 0 then
    Exit;

  if (LMbi.State <> MEM_COMMIT) or ((LMbi.Protect and (PAGE_READONLY or PAGE_READWRITE or PAGE_EXECUTE_READ or PAGE_EXECUTE_READWRITE)) = 0) then
    Exit;

  try
    { VMT 포인터 읽기 (객체의 첫 8바이트) }
    LVmt := PPointer(LPtr)^;
    if (UInt64(LVmt) < $10000) or (UInt64(LVmt) > $7FFFFFFFFFFF) then
      Exit;

    { VMT가 유효한 주소인지 확인 }
    var LMbi2: TMemoryBasicInformation;
    if VirtualQuery(LVmt, LMbi2, SizeOf(LMbi2)) = 0 then
      Exit;

    if (LMbi2.State <> MEM_COMMIT) or ((LMbi2.Protect and (PAGE_READONLY or PAGE_READWRITE or PAGE_EXECUTE_READ or PAGE_EXECUTE_READWRITE)) = 0) then
      Exit;

    LClass := TClass(LVmt);
    LClassName := LClass.ClassName;

    { 클래스명이 합리적인지 검증 (ASCII/유니코드 문자열) }
    if (Length(LClassName) > 0) and (Length(LClassName) < 200) and  (LClassName[1] = 'T') then
      ALines.Add(Format('  Possible class at RCX: %s (VMT=0x%.16x)', [LClassName, UInt64(LVmt)]));
  except
    { 읽기 실패 — 무시 }
  end;
end;

{ ---- 스택 메모리 raw dump ---- }

procedure CollectStackDump(ARSP: UInt64; ALines: TList<string>);
const
  DUMP_BYTES = 512; { RSP 기준 512바이트 (64 포인터) }
var
  LBase: UInt64;
  LVal: UInt64;
  LResolved: string;
begin
  LBase := ARSP;
  if LBase = 0 then
    Exit;

  { 읽기 가능 여부 확인 }
  var LMbi: TMemoryBasicInformation;
  if VirtualQuery(Pointer(LBase), LMbi, SizeOf(LMbi)) = 0 then
    Exit;

  if (LMbi.State <> MEM_COMMIT) or ((LMbi.Protect and (PAGE_READONLY or PAGE_READWRITE or PAGE_EXECUTE_READ or PAGE_EXECUTE_READWRITE)) = 0) then
    Exit;

  var LModBase: UInt64 := UInt64(GetModuleHandle(nil));

  try
    for var I := 0 to (DUMP_BYTES div 8) - 1 do
    begin
      LVal := PUInt64(LBase + UInt64(I * 8))^;

      { EXE 이미지 범위 내 주소만 해석 시도 }
      if (LVal >= LModBase) and (LVal < LModBase + $10000000) then
      begin
        LResolved := TCrashReport.ResolveAddress(LVal);
        ALines.Add(Format('  RSP+$%.3x: %.16x  <- %s', [I * 8, LVal, LResolved]));
      end
      else
      begin
        ALines.Add(Format('  RSP+$%.3x: %.16x', [I * 8, LVal]));
      end;
    end;
  except
    ALines.Add('  (stack memory read failed)');
  end;
end;

{ ---- 전체 스레드 스택 덤프 ---- }

procedure CollectThreadStacks(ALines: TList<string>; ACrashThreadId: DWORD);
type
  THREADENTRY32 = record
    dwSize: DWORD;
    cntUsage: DWORD;
    th32ThreadID: DWORD;
    th32OwnerProcessID: DWORD;
    tpBasePri: LONG;
    tpDeltaPri: LONG;
    dwFlags: DWORD;
  end;

  TCreateToolhelp32Snapshot = function(dwFlags, th32ProcessID: DWORD): THandle; stdcall;
  TThread32First = function(hSnapshot: THandle; var lpte: THREADENTRY32): BOOL; stdcall;
  TThread32Next = function(hSnapshot: THandle; var lpte: THREADENTRY32): BOOL; stdcall;

const
  TH32CS_SNAPTHREAD = $00000004;
  THREAD_SUSPEND_RESUME = $0002;
  THREAD_GET_CONTEXT = $0008;
  THREAD_QUERY_INFORMATION = $0040;
var
  LKernel: HMODULE;
  LCreateSnap: TCreateToolhelp32Snapshot;
  LFirst: TThread32First;
  LNext: TThread32Next;
  LSnap: THandle;
  LEntry: THREADENTRY32;
  LPid: DWORD;
  LThread: THandle;
  LCtx: TContext;
  LStack: TArray<string>;
  LThreadCount: Integer;
begin
  { 주의: 스택 워킹은 이제 WalkStack→CollectFrames(System.StackWalk) 가 전담한다. x86 은 dbghelp 없이도
    걷고, x64 의 unwind API 유무는 CollectFrames 가 스스로 확인하므로 여기서 dbghelp/unwind
    API 를 게이트로 앞세울 이유가 없다 — 남겨두면 --no-dbghelp 에서 전체 스레드 스택이
    통째로 사라진다. }
  LKernel := GetModuleHandle('kernel32.dll');
  if LKernel = 0 then
    Exit;

  @LCreateSnap := GetProcAddress(LKernel, 'CreateToolhelp32Snapshot');
  @LFirst := GetProcAddress(LKernel, 'Thread32First');
  @LNext := GetProcAddress(LKernel, 'Thread32Next');

  if not Assigned(LCreateSnap) or not Assigned(LFirst) or not Assigned(LNext) then
    Exit;

  LPid := GetCurrentProcessId;
  LSnap := LCreateSnap(TH32CS_SNAPTHREAD, 0);
  if LSnap = INVALID_HANDLE_VALUE then
  begin
    Exit;
  end;

  try
    FillChar(LEntry, SizeOf(LEntry), 0);
    LEntry.dwSize := SizeOf(LEntry);
    if not LFirst(LSnap, LEntry) then
      Exit;

    LThreadCount := 0;
    repeat
      if (LEntry.th32OwnerProcessID = LPid) and (LEntry.th32ThreadID <> ACrashThreadId) then
      begin
        LThread := OpenThread(THREAD_SUSPEND_RESUME or THREAD_GET_CONTEXT or THREAD_QUERY_INFORMATION, False, LEntry.th32ThreadID);
        if LThread <> 0 then
        try
          if SuspendThread(LThread) <> DWORD(-1) then
          try
            FillChar(LCtx, SizeOf(LCtx), 0);
            LCtx.ContextFlags := CONTEXT_FULL;
            if GetThreadContext(LThread, LCtx) then
            begin
              Inc(LThreadCount);
{$IFDEF CPUX64}
              ALines.Add(Format('  --- Thread %d (TID=%d) RIP=0x%.16x ---', [LThreadCount, LEntry.th32ThreadID, LCtx.Rip]));
{$ELSE}
              ALines.Add(Format('  --- Thread %d (TID=%d) EIP=0x%.8x ---', [LThreadCount, LEntry.th32ThreadID, LCtx.Eip]));
{$ENDIF}
              LStack := TCrashReport.WalkStack(@LCtx, 30);
              for var S in LStack do
                ALines.Add('  ' + S);
            end;
          finally
            ResumeThread(LThread);
          end;
        finally
          CloseHandle(LThread);
        end;
      end;
    until not LNext(LSnap, LEntry);
  finally
    CloseHandle(LSnap);
  end;
end;

{ ---- MiniDump 생성 ---- }

procedure WriteMiniDump(AExceptionInfo: PExceptionPointers; const ALogDir: string);
var
  LPath: string;
  LFile: THandle;
  LExcInfo: MINIDUMP_EXCEPTION_INFORMATION;
begin
  if not Assigned(_MiniDumpWriteDump) then
    Exit;
  { shutdown 단계엔 RTL 손상 가능 — minidump skip. crash_finalize.log 로 충분. }
  if TCrashReport.FShuttingDown then
  begin
    Exit;
  end;

  try
    ForceDirectories(ALogDir);
    LPath := IncludeTrailingPathDelimiter(ALogDir) + 'crash_' + FormatDateTime('yyyymmdd_hhnnss', Now) + '.dmp';
    LFile := CreateFile(PChar(LPath), GENERIC_WRITE, 0, nil, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
    if LFile = INVALID_HANDLE_VALUE then
      Exit;

    var LOk: BOOL;
    var LErr: DWORD := 0;

    try
      LExcInfo.ThreadId := GetCurrentThreadId;
      LExcInfo.ExceptionPointers := AExceptionInfo;
      LExcInfo.ClientPointers := False;

      { 주의: 반환값을 확인한다 — 실패하면 CreateFile 이 만든 0바이트 파일이 그대로
        남는다(Win64). 덤프가 "있는데 비어 있는" 상태는 되는 것처럼
        보여 진단을 헛돌게 만든다. }
      LOk := _MiniDumpWriteDump(GetCurrentProcess, GetCurrentProcessId, LFile,
        MiniDumpWithDataSegs or MiniDumpWithHandleData or
        MiniDumpWithThreadInfo or MiniDumpWithIndirectlyReferencedMemory,
        @LExcInfo, nil, nil);

      if not LOk then
      begin
        LErr := GetLastError;

        { 주의: 예외 정보를 붙인 쓰기가 실패하면 예외 정보 없이 한 번 더 쓴다 — 전 스레드 스택·메모리를 담은
          덤프는 없는 것보다 훨씬 낫다(손상된 예외 문맥에서는 구조체가 맞아도 실패할 수 있다). }
        SetFilePointer(LFile, 0, nil, FILE_BEGIN);
        SetEndOfFile(LFile);

        LOk := _MiniDumpWriteDump(GetCurrentProcess, GetCurrentProcessId, LFile,
          MiniDumpWithDataSegs or MiniDumpWithHandleData or
          MiniDumpWithThreadInfo or MiniDumpWithIndirectlyReferencedMemory,
          nil, nil, nil);

        if LOk then
        begin
          OutputDebugString(PChar(Format(
            '[CrashReport] MiniDump: 예외 정보 첨부 실패(0x%.8x) — 예외 정보 없이 생성함',
            [LErr])));
        end;
      end;
    finally
      CloseHandle(LFile);
    end;

    if not LOk then
    begin
      { 실패했으면 빈 파일을 남기지 않는다 — WER 폴백이 별도로 덤프를 만든다. }
      OutputDebugString(PChar(Format('[CrashReport] MiniDumpWriteDump 실패 (GetLastError=0x%.8x) — %s',
        [LErr, LPath])));

      try
        TFile.Delete(LPath);
      except
        { 삭제 실패는 무시 — 빈 파일이 남는 것이 리포트 작성을 막을 이유는 아니다. }
      end;
    end;
  except
    on E: Exception do
      OutputDebugString(PChar(Format('[CrashReport] resolve addr error: %s', [E.Message])));
  end;
end;

{ ---- 최소 크래시 마커 (RTL 의존 없이 Win32 API만 사용) ---- }

var
  GCrashMarkerPath: array[0..MAX_PATH + 63] of WideChar; { Install 시 사전 설정 }

procedure HexToAnsi(AVal: UInt64; ADigits: Integer; var ABuf: array of AnsiChar; var APos: Integer);
const
  HEX: array[0..15] of AnsiChar = '0123456789ABCDEF';
begin
  for var I := ADigits - 1 downto 0 do
  begin
    ABuf[APos + I] := HEX[AVal and $F];
    AVal := AVal shr 4;
  end;

  Inc(APos, ADigits);
end;

procedure AppendAnsi(const ASrc: AnsiString; var ABuf: array of AnsiChar; var APos: Integer);
begin
  for var I := 1 to Length(ASrc) do
  begin
    ABuf[APos] := ASrc[I];
    Inc(APos);
  end;
end;

{ shutdown 시 RTL 의존 코드(Format/TList/TLog)로 풀 log 작성이 실패해도 의미있는
  정보를 남기는 raw dumper. CrashHandler 가 marker 직후 호출. Win32 API 만 사용. }
procedure WriteCrashRawDump(ExceptionInfo: PExceptionPointers);
var
  LFile: THandle;
  LBuf: array[0..2047] of AnsiChar;
  LPos: Integer;
  LWritten: DWORD;
  LPath: array[0..MAX_PATH + 63] of WideChar;
  LCtx: PContext;
  LSelf, LVmt: UInt64;
  LBytesRead: NativeUInt;
  LBase: UInt64;
begin
  if GCrashMarkerPath[0] = #0 then
    Exit;

  if (ExceptionInfo = nil) or (ExceptionInfo.ContextRecord = nil) then
    Exit;

  CreateDirectoryW(PWideChar(@GCrashMarkerPath), nil);
  lstrcpyW(@LPath, @GCrashMarkerPath);
  lstrcatW(@LPath, '\crash_last.raw');

  LFile := CreateFileW(@LPath, GENERIC_WRITE, 0, nil, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if LFile = INVALID_HANDLE_VALUE then
    Exit;

  FillChar(LBuf, SizeOf(LBuf), 0);
  LPos := 0;
  LCtx := ExceptionInfo.ContextRecord;

  { 모듈 심볼은 크래시 시점 지연로드(다중모듈)이므로, RVA 계산용 베이스는
    항상 현재 프로세스의 메인 모듈 핸들에서 직접 확보한다. }
  LBase := UInt64(GetModuleHandle(nil));

  AppendAnsi('CODE=', LBuf, LPos); HexToAnsi(ExceptionInfo.ExceptionRecord.ExceptionCode, 8, LBuf, LPos);
{$IFDEF CPUX64}
  AppendAnsi(' RIP=', LBuf, LPos); HexToAnsi(LCtx.Rip, 16, LBuf, LPos);
  if (LCtx.Rip >= LBase) and (LCtx.Rip < LBase + $10000000) then
  begin
    AppendAnsi(' RVA=', LBuf, LPos); HexToAnsi(LCtx.Rip - LBase, 16, LBuf, LPos);
  end;
  AppendAnsi(#13#10'RAX=', LBuf, LPos); HexToAnsi(LCtx.Rax, 16, LBuf, LPos);
  AppendAnsi(' RBX=', LBuf, LPos); HexToAnsi(LCtx.Rbx, 16, LBuf, LPos);
  AppendAnsi(' RCX=', LBuf, LPos); HexToAnsi(LCtx.Rcx, 16, LBuf, LPos);
  AppendAnsi(' RDX=', LBuf, LPos); HexToAnsi(LCtx.Rdx, 16, LBuf, LPos);
  AppendAnsi(#13#10'RSI=', LBuf, LPos); HexToAnsi(LCtx.Rsi, 16, LBuf, LPos);
  AppendAnsi(' RDI=', LBuf, LPos); HexToAnsi(LCtx.Rdi, 16, LBuf, LPos);
  AppendAnsi(' RSP=', LBuf, LPos); HexToAnsi(LCtx.Rsp, 16, LBuf, LPos);
  AppendAnsi(' RBP=', LBuf, LPos); HexToAnsi(LCtx.Rbp, 16, LBuf, LPos);
{$ELSE}
  AppendAnsi(' EIP=', LBuf, LPos); HexToAnsi(LCtx.Eip, 8, LBuf, LPos);
  if (LCtx.Eip >= LBase) and (LCtx.Eip < LBase + $10000000) then
  begin
    AppendAnsi(' RVA=', LBuf, LPos); HexToAnsi(LCtx.Eip - LBase, 8, LBuf, LPos);
  end;
  AppendAnsi(#13#10'EAX=', LBuf, LPos); HexToAnsi(LCtx.Eax, 8, LBuf, LPos);
  AppendAnsi(' EBX=', LBuf, LPos); HexToAnsi(LCtx.Ebx, 8, LBuf, LPos);
  AppendAnsi(' ECX=', LBuf, LPos); HexToAnsi(LCtx.Ecx, 8, LBuf, LPos);
  AppendAnsi(' EDX=', LBuf, LPos); HexToAnsi(LCtx.Edx, 8, LBuf, LPos);
  AppendAnsi(#13#10'ESI=', LBuf, LPos); HexToAnsi(LCtx.Esi, 8, LBuf, LPos);
  AppendAnsi(' EDI=', LBuf, LPos); HexToAnsi(LCtx.Edi, 8, LBuf, LPos);
  AppendAnsi(' ESP=', LBuf, LPos); HexToAnsi(LCtx.Esp, 8, LBuf, LPos);
  AppendAnsi(' EBP=', LBuf, LPos); HexToAnsi(LCtx.Ebp, 8, LBuf, LPos);
{$ENDIF}

  { AV 의 access info: ExceptionInformation[0]=R/W, [1]=fault addr }
  if (ExceptionInfo.ExceptionRecord.ExceptionCode = $C0000005) and (ExceptionInfo.ExceptionRecord.NumberParameters >= 2) then
  begin
    AppendAnsi(#13#10'FAULT_ADDR=', LBuf, LPos);
{$IFDEF CPUX64}
    HexToAnsi(ExceptionInfo.ExceptionRecord.ExceptionInformation[1], 16, LBuf, LPos);
{$ELSE}
    HexToAnsi(ExceptionInfo.ExceptionRecord.ExceptionInformation[1], 8, LBuf, LPos);
{$ENDIF}
    if ExceptionInfo.ExceptionRecord.ExceptionInformation[0] = 0 then
      AppendAnsi(' READ', LBuf, LPos)
    else
    if ExceptionInfo.ExceptionRecord.ExceptionInformation[0] = 1 then
      AppendAnsi(' WRITE', LBuf, LPos)
    else
      AppendAnsi(' DEP', LBuf, LPos);
  end;

  { TObject.Free 패턴: (R/E)CX=Self. Self 의 첫 포인터(VMT) 시도 읽기 }
{$IFDEF CPUX64}
  LSelf := LCtx.Rcx;
  if LSelf > $10000 then
  begin
    AppendAnsi(#13#10'SELF_PTR=', LBuf, LPos); HexToAnsi(LSelf, 16, LBuf, LPos);
    { ReadProcessMemory 로 안전하게 읽기 — invalid pointer 면 자동 fail }
    LVmt := 0;
    if ReadProcessMemory(GetCurrentProcess, Pointer(LSelf), @LVmt, 8, LBytesRead) and (LBytesRead = 8) then
    begin
      AppendAnsi(' VMT=', LBuf, LPos); HexToAnsi(LVmt, 16, LBuf, LPos);
      { VMT 가 모듈 범위면 valid 클래스 — stale 이면 random/debug pattern }
      if (LVmt >= LBase) and (LVmt < LBase + $10000000) then
        AppendAnsi(' (in-module)', LBuf, LPos)
      else
      if (LVmt = $FEEEFEEEFEEEFEEE) or (LVmt = $DDDDDDDDDDDDDDDD) or (LVmt = $CDCDCDCDCDCDCDCD) or (LVmt = $0808080808080808) then
        AppendAnsi(' (DEBUG-FREED-PATTERN)', LBuf, LPos)
      else
        AppendAnsi(' (out-of-module - likely STALE)', LBuf, LPos);
    end
    else
      AppendAnsi(' (UNREADABLE - freed memory)', LBuf, LPos);
  end;
{$ELSE}
  LSelf := LCtx.Ecx;

  if LSelf > $10000 then
  begin
    AppendAnsi(#13#10'SELF_PTR=', LBuf, LPos); HexToAnsi(LSelf, 8, LBuf, LPos);
    LVmt := 0;

    if ReadProcessMemory(GetCurrentProcess, Pointer(NativeUInt(LSelf)), @LVmt, 4, LBytesRead) and (LBytesRead = 4) then
    begin
      AppendAnsi(' VMT=', LBuf, LPos); HexToAnsi(LVmt, 8, LBuf, LPos);
      if (LVmt >= LBase) and (LVmt < LBase + $10000000) then
        AppendAnsi(' (in-module)', LBuf, LPos)
      else
      if (LVmt = $FEEEFEEE) or (LVmt = $DDDDDDDD) or (LVmt = $CDCDCDCD) or (LVmt = $08080808) then
        AppendAnsi(' (DEBUG-FREED-PATTERN)', LBuf, LPos)
      else
        AppendAnsi(' (out-of-module - likely STALE)', LBuf, LPos);
    end
    else
      AppendAnsi(' (UNREADABLE - freed memory)', LBuf, LPos);
  end;
{$ENDIF}

  AppendAnsi(#13#10, LBuf, LPos);

  { Exception chain — finalization 의 first-cause 추적. RTL 이 unhandled
    exception 잡고 cascade 한 패턴 (RuntimeError 217 → @Halt → AV at TObject.Free).
    chain 의 첫 ER 이 진짜 raise 지점. }
  var LER := ExceptionInfo.ExceptionRecord.ExceptionRecord;
  var LChainIdx := 1;
  while (LER <> nil) and (LChainIdx <= 8) do
  begin
    AppendAnsi('CHAIN['#0, LBuf, LPos); LBuf[LPos-1] := AnsiChar(Ord('0') + LChainIdx);
    AppendAnsi('] CODE=', LBuf, LPos); HexToAnsi(LER.ExceptionCode, 8, LBuf, LPos);
    AppendAnsi(' ADDR=', LBuf, LPos); HexToAnsi(UInt64(LER.ExceptionAddress), 16, LBuf, LPos);
    if (UInt64(LER.ExceptionAddress) >= LBase) and (UInt64(LER.ExceptionAddress) < LBase + $10000000) then
    begin
      AppendAnsi(' RVA=', LBuf, LPos);
      HexToAnsi(UInt64(LER.ExceptionAddress) - LBase, 16, LBuf, LPos);
    end;

    { Delphi exception (0x0EEDFADE) 면 param[1] = ExceptObject 포인터 }
    if (LER.ExceptionCode = $0EEDFADE) and (LER.NumberParameters >= 7) then
    begin
      AppendAnsi(' ExceptObj=', LBuf, LPos);
      HexToAnsi(LER.ExceptionInformation[1], 16, LBuf, LPos);
    end;

    AppendAnsi(#13#10, LBuf, LPos);
    LER := LER.ExceptionRecord;
    Inc(LChainIdx);
  end;

  { 스택 워킹 — raw IP 만 (resolve 는 후처리). 크래시 컨텍스트라 무할당 필수.
    주의: 수집은 System.StackWalk.CollectFrames 가 전담한다 — 무할당·rtl-only 라 이 경로의 제약을
    그대로 만족하고, 옛 인라인 워커의 두 결함을 함께 없앤다: x64 는 RtlLookupFunctionEntry 가
    nil(=unwind 정보 없는 프레임)일 때 그냥 멈춰 스택이 잘렸고, x86 은 검증 없는 EBP 체인이라
    프레임 없는 함수에서 끊겼다. 아키텍처 차이는 이제 System.StackWalk 안에만 있다. }
  begin
    var LFrames: TStackWalkFrames;

    if CollectFrames(LCtx, LFrames) then
    begin
      AppendAnsi('STACK:'#13#10, LBuf, LPos);

      var LMax := LFrames.Count;

      if LMax > 31 then
      begin
        LMax := 31;
      end;

      for var I := 0 to LMax - 1 do
      begin
        if LPos > SizeOf(LBuf) - 80 then
        begin
          Break;
        end;

        var LAddr := LFrames.Addrs[I];

        AppendAnsi('  ', LBuf, LPos); HexToAnsi(I, 2, LBuf, LPos);
{$IFDEF CPUX64}
        AppendAnsi(' RIP=', LBuf, LPos); HexToAnsi(LAddr, 16, LBuf, LPos);
{$ELSE}
        AppendAnsi(' EIP=', LBuf, LPos); HexToAnsi(LAddr, 8, LBuf, LPos);
{$ENDIF}

        if (LAddr >= LBase) and (LAddr < LBase + $10000000) then
        begin
          AppendAnsi(' RVA=', LBuf, LPos);
{$IFDEF CPUX64}
          HexToAnsi(LAddr - LBase, 16, LBuf, LPos);
{$ELSE}
          HexToAnsi(LAddr - LBase, 8, LBuf, LPos);
{$ENDIF}
        end;

        { 스캔으로 주운 프레임은 추정이다 — raw 덤프에서도 구별되게 표시한다. }
        if LFrames.Origins[I] = foScan then
        begin
          AppendAnsi(' ?', LBuf, LPos);
        end;

        AppendAnsi(#13#10, LBuf, LPos);
      end;
    end;
  end;

  { 파일 + DebugView 동시 출력 (DebugView/SysInternals 실시간 캡처) }
  if LPos < SizeOf(LBuf) then
    LBuf[LPos] := #0;

  OutputDebugStringA(@LBuf);
  WriteFile(LFile, LBuf, LPos, LWritten, nil);
  FlushFileBuffers(LFile);
  CloseHandle(LFile);
end;

procedure WriteMinimalCrashMarker(ACode: DWORD; AAddr: UInt64; ATid: DWORD);
var
  LFile: THandle;
  LBuf: array[0..255] of AnsiChar;
  LPos: Integer;
  LWritten: DWORD;
  LMarker: array[0..MAX_PATH + 63] of WideChar;
begin
  if GCrashMarkerPath[0] = #0 then
    Exit;

  { logs 폴더 생성 시도 }
  CreateDirectoryW(PWideChar(@GCrashMarkerPath), nil);

  { 마커 파일 경로: logs\crash_last.marker }
  lstrcpyW(@LMarker, @GCrashMarkerPath);
  lstrcatW(@LMarker, '\crash_last.marker');

  LFile := CreateFileW(@LMarker, GENERIC_WRITE, 0, nil, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if LFile = INVALID_HANDLE_VALUE then
    Exit;

  { 최소 정보 — wvsprintfA 대신 직접 변환 (64비트 안전).
    BASE+RVA — 종료시 AV 분석용. ADDR-BASE 로 RVA 계산,
    DataChat.map / .pdb 로 함수명 lookup 가능. }
  FillChar(LBuf, SizeOf(LBuf), 0);
  LPos := 0;
  AppendAnsi('CODE=', LBuf, LPos);
  HexToAnsi(ACode, 8, LBuf, LPos);
  AppendAnsi(' ADDR=', LBuf, LPos);
  HexToAnsi(AAddr, 16, LBuf, LPos);
  AppendAnsi(' TID=', LBuf, LPos);
  HexToAnsi(ATid, 8, LBuf, LPos);
  { 모듈 심볼은 크래시 시점 지연로드(다중모듈)이므로, RVA 계산용 베이스는
    항상 현재 프로세스의 메인 모듈 핸들에서 직접 확보한다. }
  var LBase: UInt64 := UInt64(GetModuleHandle(nil));

  AppendAnsi(' BASE=', LBuf, LPos);
  HexToAnsi(LBase, 16, LBuf, LPos);
  if (LBase <> 0) and (AAddr >= LBase) and (AAddr < LBase + $10000000) then
  begin
    AppendAnsi(' RVA=', LBuf, LPos);
    HexToAnsi(AAddr - LBase, 16, LBuf, LPos);
  end;

  WriteFile(LFile, LBuf, LPos, LWritten, nil);
  CloseHandle(LFile);
end;

{ ---- Stack Overflow 전용: Win32 API만 사용하는 경량 크래시 로그 ---- }

procedure WriteRawLine(AFile: THandle; const ALine: AnsiString);
var
  LWritten: DWORD;
  LCRLF: AnsiString;
begin
  if (AFile = 0) or (AFile = INVALID_HANDLE_VALUE) then
    Exit;

  if Length(ALine) > 0 then
    WriteFile(AFile, ALine[1], Length(ALine), LWritten, nil);

  LCRLF := #13#10;
  WriteFile(AFile, LCRLF[1], 2, LWritten, nil);
end;

procedure WriteRawHexLine(AFile: THandle; const APrefix: AnsiString; AVal: UInt64; ADigits: Integer);
var
  LBuf: array[0..127] of AnsiChar;
  LPos: Integer;
  LWritten: DWORD;
  LCRLF: AnsiString;
begin
  if (AFile = 0) or (AFile = INVALID_HANDLE_VALUE) then
    Exit;

  FillChar(LBuf, SizeOf(LBuf), 0);
  LPos := 0;
  AppendAnsi(APrefix, LBuf, LPos);
  HexToAnsi(AVal, ADigits, LBuf, LPos);
  WriteFile(AFile, LBuf, LPos, LWritten, nil);
  LCRLF := #13#10;
  WriteFile(AFile, LCRLF[1], 2, LWritten, nil);
end;

{ 핸들러가 받은 컨텍스트가 쓸 만하면 그대로, 가짜면 VEH 보존분(같은 크래시일 때만), 둘 다
  아니면 nil. nil 이면 Registers 절이 생략되고 WalkStack(nil) 이 False 를 돌려줘
  CaptureStackTrace 폴백이 살아난다.
  주의: @GVehContext(전역 슬롯 포인터)를 그대로 돌려주면 안 된다.
  호출자(CrashHandler)가 그 포인터를 미니덤프→Registers→WalkStack→CollectStackDump 까지
  수백 ms 들고 있는 동안, VEHCaptureContext 는 가드 없이 계속 불릴 수 있어 다른 스레드의
  처리되는 예외(이 저장소 네이티브 DLL 이 던지는 C++ EH $E06D7363 — severity=오류라 캡처
  필터를 통과)가 슬롯을 덮어써 레지스터·스택·미니덤프가 통째로 남의 예외 것이 된다.
  그래서 호출자의 스택 로컬 ALocal 로 값을 복사한 "직후" tid·code·addr 를 재검증하고, 그새
  덮였으면 nil 로 물러난다 — 리포트 작성 중 VEHCaptureContext 자체를 얼리는 방어(아래
  참조)와 함께 이중으로 막는다. }
function EffectiveContext(AInfo: PExceptionPointers; var ALocal: TContext): PContext;
begin
  Result := nil;

  if AInfo = nil then
  begin
    Exit;
  end;

  if IsUsableContext(AInfo.ContextRecord) then
  begin
    Result := AInfo.ContextRecord;
    Exit;
  end;

  { 주의: 스레드 ID 대조 필수 — 다른 스레드에서 캡처된 VEH 컨텍스트를 쓰면 조용히 틀린 스택이
    된다. ExceptionCode·ExceptionAddress 까지 맞아야 "같은 크래시" 로 본다. }
  if (InterlockedCompareExchange(GVehContextValid, 0, 0) = 1) and
     (GVehContextTid = GetCurrentThreadId) and
     (GVehContextCode = AInfo.ExceptionRecord.ExceptionCode) and
     (GVehContextAddr = AInfo.ExceptionRecord.ExceptionAddress) then
  begin
    ALocal := GVehContext;

    { 주의: 복사하는 동안에도 슬롯이 덮일 수 있으므로 복사 직후 다시 검증한다 — 통과해야만
      호출자에게 신뢰 가능한 로컬 사본의 주소를 돌려준다. }
    if (InterlockedCompareExchange(GVehContextValid, 0, 0) = 1) and
       (GVehContextTid = GetCurrentThreadId) and
       (GVehContextCode = AInfo.ExceptionRecord.ExceptionCode) and
       (GVehContextAddr = AInfo.ExceptionRecord.ExceptionAddress) then
    begin
      Result := @ALocal;
    end;
  end;
end;

procedure WriteStackOverflowLog(AExceptionInfo: PExceptionPointers; ACode: DWORD; AAddr: UInt64);
var
  LFile: THandle;
  LPath: array[0..MAX_PATH + 63] of WideChar;
  LTimeBuf: array[0..31] of WideChar;
  LCtx: PContext;
  LCtxLocal: TContext;  { EffectiveContext 의 소비자 스택 사본 — C1 참조 }
  LIdx, LCurrent: Integer;
  LNow, LTick: UInt64;
  LBreadcrumb: string;
  LAnsi: AnsiString;
  LStack: TArray<string>;
  LBuf2: array[0..127] of AnsiChar;
  LPos2: Integer;
  LWritten2: DWORD;
  LCRLF: AnsiString;
begin
  if GCrashMarkerPath[0] = #0 then
  begin
    Exit;
  end;

  { 파일 경로: logs\crash_stackoverflow.log }
  CreateDirectoryW(PWideChar(@GCrashMarkerPath), nil);
  lstrcpyW(@LPath, @GCrashMarkerPath);
  lstrcatW(@LPath, '\crash_stackoverflow.log');

  LFile := CreateFileW(@LPath, GENERIC_WRITE, 0, nil, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if LFile = INVALID_HANDLE_VALUE then
  begin
    Exit;
  end;

  LCRLF := #13#10;
  try
    WriteRawLine(LFile, 'CRASH: STACK_OVERFLOW');

    { 시간 }
    GetTimeFormatW(LOCALE_USER_DEFAULT, 0, nil, 'HH:mm:ss', @LTimeBuf, 32);
    LAnsi := AnsiString(WideString(PWideChar(@LTimeBuf)));
    WriteRawLine(LFile, 'Time: ' + LAnsi);

    WriteRawHexLine(LFile, 'Code: ', ACode, 8);
    WriteRawHexLine(LFile, 'Address: ', AAddr, 16);
    WriteRawHexLine(LFile, 'ThreadId: ', GetCurrentThreadId, 8);

    { 레지스터 — 주의: Task 5.5: SO 도 Win32 RTL 의 가짜 컨텍스트 문제를 그대로 겪는다.
      EffectiveContext 로 VEH 보존분을 우선 시도한다(로컬 사본 LCtxLocal 로 값 복사 후
      재검증 — C1). }
    LCtx := EffectiveContext(AExceptionInfo, LCtxLocal);
    if LCtx <> nil then
    begin
      WriteRawLine(LFile, '');
      WriteRawLine(LFile, 'Registers:');
{$IFDEF CPUX64}
      WriteRawHexLine(LFile, '  RAX=', LCtx.Rax, 16);
      WriteRawHexLine(LFile, '  RBX=', LCtx.Rbx, 16);
      WriteRawHexLine(LFile, '  RCX=', LCtx.Rcx, 16);
      WriteRawHexLine(LFile, '  RDX=', LCtx.Rdx, 16);
      WriteRawHexLine(LFile, '  RSP=', LCtx.Rsp, 16);
      WriteRawHexLine(LFile, '  RBP=', LCtx.Rbp, 16);
      WriteRawHexLine(LFile, '  RIP=', LCtx.Rip, 16);
{$ELSE}
      WriteRawHexLine(LFile, '  EAX=', LCtx.Eax, 8);
      WriteRawHexLine(LFile, '  EBX=', LCtx.Ebx, 8);
      WriteRawHexLine(LFile, '  ECX=', LCtx.Ecx, 8);
      WriteRawHexLine(LFile, '  EDX=', LCtx.Edx, 8);
      WriteRawHexLine(LFile, '  ESP=', LCtx.Esp, 8);
      WriteRawHexLine(LFile, '  EBP=', LCtx.Ebp, 8);
      WriteRawHexLine(LFile, '  EIP=', LCtx.Eip, 8);
{$ENDIF}
    end;

    { 스택 트레이스 — SetThreadStackGuarantee로 64KB 확보한 상태에서 시도 }
    WriteRawLine(LFile, '');
    WriteRawLine(LFile, 'Stack trace:');
    if LCtx <> nil then
    begin
      LStack := TCrashReport.WalkStack(LCtx, 40);
      for var I := 0 to High(LStack) do
      begin
        LAnsi := AnsiString(LStack[I]);
        WriteRawLine(LFile, LAnsi);
      end;
    end;

    { Breadcrumb — 전역 배열 직접 접근 }
    WriteRawLine(LFile, '');
    WriteRawLine(LFile, 'Breadcrumbs:');
    LNow := GetTickCount64;
    LCurrent := GBreadcrumbIdx;
    for var I := 0 to BREADCRUMB_SIZE - 1 do
    begin
      LIdx := (LCurrent + I) and (BREADCRUMB_SIZE - 1);
      LBreadcrumb := BreadcrumbText(LIdx);

      if LBreadcrumb <> '' then
      begin
        LTick := GBreadcrumbTicks[LIdx];
        LAnsi := AnsiString(LBreadcrumb);
        FillChar(LBuf2, SizeOf(LBuf2), 0);
        LPos2 := 0;
        AppendAnsi('  [-', LBuf2, LPos2);
        HexToAnsi(LNow - LTick, 8, LBuf2, LPos2);
        AppendAnsi('ms] ', LBuf2, LPos2);
        WriteFile(LFile, LBuf2, LPos2, LWritten2, nil);
        if Length(LAnsi) > 0 then
          WriteFile(LFile, LAnsi[1], Length(LAnsi), LWritten2, nil);

        WriteFile(LFile, LCRLF[1], 2, LWritten2, nil);
      end;
    end;
  finally
    FlushFileBuffers(LFile);
    CloseHandle(LFile);
  end;

  { 주의: 파일 쓰기가 성공했을 때만 훅을 부른다 — 위 두 조기 Exit(마커 없음·CreateFileW 실패)를
    거치지 않고 여기까지 왔다는 것 자체가 파일이 쓰였다는 뜻이다. 스택이 거의 소진된
    상태라 본문 문자열을 새로 조립하지 않고 빈 문자열을 넘긴다(TCrashReportProc.remarks
    참조 — 소비자는 필요하면 AReportPath 를 나중에 읽는다). 훅 예외는 삼킨다 — 이 지점은
    스택 여유가 없어 Format 등 추가 할당이 위험하므로 리터럴 한 줄만 OutputDebugString 한다. }
  if Assigned(GCrashMarkProc) then
  begin
    try
      GCrashMarkProc(CRASH_STACK_OVERFLOW);
    except
      OutputDebugString('[CrashReport] mark hook failed');
    end;
  end;

  if Assigned(GCrashReportProc) then
  begin
    try
      GCrashReportProc(string(PWideChar(@LPath)), '');
    except
      OutputDebugString('[CrashReport] SO 리포트 훅 호출 중 예외 발생 — 무시함');
    end;
  end;
end;

{ ---- SEH 핸들러 ---- }

const
  { Delphi 예외($0EEDFADE) 경량 리포트 상한 — JITEnable>1 환경(하네스 등)에서는 로컬
    try/except 로 잡혀 앱이 정상 처리하는 예외까지 전부 이 필터로 온다. 무제한 파일
    생성을 막는 안전망. 하드웨어 폴트(AV/SO 등)는 이 상한 대상이 아니다(치명적이라
    전부 남긴다) — 아래 CrashHandler 의 분기 참조. }
  MAX_DELPHI_EXCEPTION_REPORTS = 20;

  { 주의: 상한을 프로세스 수명으로 두면 오래 도는 앱은 초반 20건을 쓰고 나머지 수명 내내 침묵한다
    — 정작 알고 싶은 건 대개 나중에 생긴 문제다. 창이 지나면 예산을 되살린다.
    10분: 폭주(초당 수십 건)는 여전히 창 안에서 막히고, 드문드문 나는 진짜 예외는 계속 남는다. }
  DELPHI_EXCEPTION_WINDOW_MS = 10 * 60 * 1000;

var
  GCrashHandlerEntered: Integer = 0; { 재진입 방지 }
  GDelphiExceptionReportCount: Integer = 0; { 현재 창의 경량 리포트 수 — Interlocked 전용 }
  GDelphiExceptionWindowStart: UInt64 = 0;  { 현재 창의 시작 tick(GetTickCount64) }

function CrashHandler(ExceptionInfo: PExceptionPointers): LONG; stdcall;
var
  LLines: TList<string>;
  LStack: TArray<string>;
  LCode: DWORD;
  LAddr: UInt64;
  LCodeStr, LModName, LDelphiMsg: string;
  LModBase: UInt64;
  LCtx: PContext;
  LCtxLocal: TContext;  { EffectiveContext 의 소비자 스택 사본 — C1 참조 }
  LIsDelphiException: Boolean;  { LCode = DELPHI_EXCEPTION_CODE — 경량 경로 분기용 }
  LDelphiReportSeq: Integer;    { GDelphiExceptionReportCount 의 이번 증가 후 값 }
  { 주의: PExceptionPointers 는 이 유닛에서 System.PExceptionPointers 로 해석된다(ExceptionRecord
    필드가 System.PExceptionRecord). 바로 아래 LDumpInfo 를 그 짝인 System.TExceptionPointers 로
    명시해야 ExceptionRecord 필드 대입이 타입 일치한다 — 무한정 'TExceptionPointers' 만 쓰면
    Winapi.Windows 쪽으로 해석돼 E2010 이 난다. }
  LDumpInfo: TExceptionPointers;
  LDumpInfoPtr: PExceptionPointers;
  LLastError: DWORD;
  S: string;
begin
  { EXCEPTION_CONTINUE_SEARCH — bare Exit 경로(shutdown 등)의 기본 반환값.
    함수 끝(정상 경로)에서도 0 을 설정하나, 조기 Exit 가 미정의 반환을
    내지 않도록 진입 시 명시. }
  Result := 0;
  { 재진입 방지: 핸들러 내부에서 다시 크래시하면 즉시 종료 }
  if InterlockedExchange(GCrashHandlerEntered, 1) <> 0 then
    Exit(0);

  { C2 — 래치 해제를 모든 반환 경로(조기 Exit 2곳: shutdown·스택오버플로 + 정상 종결)에서
    보장한다. 래치의 목적은 "리포트 작성 중 재진입 방지"이지 프로세스 수명 동안 1회 제한이
    아니다. finally 는 이 호출이 완전히 끝나는 시점(작성 완료 또는 조기 반환)에만
    풀리므로, 작성 도중의 중첩 재진입은 여전히 위 InterlockedExchange 검사에서
    막히고(VEH 캡처 동결 로직과의 상호작용도 그대로 유지된다), 동시 다중 크래시의
    "슬롯 1개" 한계도 바뀌지 않는다.
    주의: 위 재진입 가드의 Exit(0) 은 이 try 바깥에 의도적으로 둔다 — 안으로 들이면 두 번째
    진입자(다른 스레드)가 finally 를 타면서 첫 번째 스레드가 쥔 래치를 풀어 버린다.
    그러면 작성 중 VEH 캡처 동결이 깨지고 중첩 재진입까지 열린다. 옮기지 말 것. }
  try
    { GetLastError는 다른 API 호출 전에 즉시 캡처 }
    LLastError := GetLastError;

    LCode := ExceptionInfo.ExceptionRecord.ExceptionCode;
    LAddr := UInt64(ExceptionInfo.ExceptionRecord.ExceptionAddress);

    { 주의: Task 5.5 — 핸들러가 받은 컨텍스트가 Win32 RTL 특유의 가짜(EstablisherFrame 캐스팅)이면
      VEH 가 first-chance 로 보존해 둔 원본으로 갈아 끼운다. 이하 Registers/TryIdentifyObject/
      WalkStack/CollectStackDump 는 전부 이 LCtx 하나만 본다. VEH 보존분을 골랐으면
      LCtxLocal(이 함수의 스택 로컬)로 값 복사한 뒤 재검증까지 마친 상태다 — WriteMiniDump
      호출(아래)보다 반드시 앞서야 미니덤프도 같이 고쳐진다. }
    LCtx := EffectiveContext(ExceptionInfo, LCtxLocal);

    { MiniDump/WER 는 ExceptionPointers 통째로 받는다 — LCtx 가 VEH 폴백으로 바뀐 경우에만
      ExceptionRecord 는 원본, ContextRecord 만 교체한 스택 로컬 사본을 대신 넘긴다(Win32
      미니덤프의 예외 컨텍스트가 쓰레기인 문제를 함께 고친다). }
    LDumpInfoPtr := ExceptionInfo;
    if (LCtx <> nil) and (LCtx <> ExceptionInfo.ContextRecord) then
    begin
      LDumpInfo.ExceptionRecord := ExceptionInfo.ExceptionRecord;
      LDumpInfo.ContextRecord := LCtx;
      LDumpInfoPtr := @LDumpInfo;
    end;

    { 최소 크래시 마커: RTL 해제 후에도 기록됨 }
    WriteMinimalCrashMarker(LCode, LAddr, GetCurrentThreadId);
    { raw register/Self dump: 종료시 finalization AV 의 stale 객체 식별용.
      주의: I2 — LDumpInfoPtr(위에서 보정 완료) 을 넘긴다. 원본 ExceptionInfo 를 그대로 넘기면
      Win32 에서 crash_last.raw 의 레지스터가 여전히 쓰레기였다. }
    WriteCrashRawDump(LDumpInfoPtr);

    { shutdown 단계엔 즉시 return — RTL 본문 작성 시도가 cascade exception 야기.
      비종결(EXCEPTION_CONTINUE_SEARCH) 조기 반환이므로 재진입 가드를 풀어
      이후의 진짜 미처리 크래시가 누락되지 않게 한다. }
    if TCrashReport.FShuttingDown then
    begin
      Exit;
    end;

    { Stack Overflow: RTL 기반 전체 리포트 불가 → 경량 Win32 로그 + MiniDump + WER 폴백 }
    if LCode = $C00000FD then
    begin
      { 주의: <b>로그를 맨 먼저 쓴다.</b> 콜스택이 든 것은 로그뿐이고 가장 적은 스택으로 끝난다.
        덤프·WER 를 앞에 두면 그쪽이 남은 스택을 다 쓰고 죽을 때 로그까지 함께 잃는다
        (Win64 에서 WER 가 그렇게 죽어 리포트가 하나도 남지 않았다). }
      WriteStackOverflowLog(ExceptionInfo, LCode, LAddr);  { 주의: 내부에서 EffectiveContext 로 자체 치환 }
      GFilterReportedAddr := LAddr;
      WriteMiniDump(LDumpInfoPtr, TCrashReport.FLogDir);
      WriteWerReportOnFreshStack(LDumpInfoPtr);      { WER 폴백: OS가 덤프 대체 }
      { 비종결 반환 — 가드를 풀어 이후 다른 스레드의 크래시도 보고되게 한다. }
      Exit(0);
    end;

    case LCode of
      $C0000005:
        LCodeStr := 'ACCESS_VIOLATION';
      $C0000094:
        LCodeStr := 'INTEGER_DIVIDE_BY_ZERO';
      $C0000096:
        LCodeStr := 'PRIVILEGED_INSTRUCTION';
      $C000008C:
        LCodeStr := 'ARRAY_BOUNDS_EXCEEDED';
      $C0000006:
        LCodeStr := 'IN_PAGE_ERROR';
      $C000001D:
        LCodeStr := 'ILLEGAL_INSTRUCTION';
      $C0000025:
        LCodeStr := 'NONCONTINUABLE_EXCEPTION';
      DELPHI_EXCEPTION_CODE:
        LCodeStr := 'DELPHI_EXCEPTION';
    else
      LCodeStr := Format('0x%.8x', [LCode]);
    end;

    { 주의: Delphi 예외($0EEDFADE)는 경량 경로로 — System.pas:2164 의 JITEnable 정의상 1이면
      "Pascal 예외가 아닐 때만" 이 필터(UnhandledExceptionFilter)가 불리지만, >1(하네스가
      쓰는 값)이면 모든 예외에 대해 불린다(조건은 JITEnable > JITCheckVal, System.pas:21339).
      즉 로컬 try/except 로 앱이 이미 잡아 정상 처리하는 예외까지 전부 여기로 온다 —
      네이티브 DLL(PDFium/litehtml/QuickJS 등)이 일상적으로 던지고 앱이 받는 C++/Delphi
      예외가 대표적이다. RTL 은 SEH 핸들러 탐색이 끝나기 전에 이 필터를 부르므로, 이
      시점에는 "결국 잡힐 예외인지" 알 방법이 없다(먼저 도착해 이미 처리된 뒤일 수도,
      아직 탐색 전일 수도 있다). 그래서 무거운 진단(미니덤프 파일·WER 큐 등록·전 스레드
      SuspendThread)은 하드웨어 폴트(AV/SO 등, 진짜 크래시 — 위 case 의 $Cxxxxxxx 코드들)
      에만 쓰고, Delphi 예외는 그 셋을 건너뛴다. 사용자가 원하는 "런타임 오류의 유닛:라인"
      은 스택 워킹만으로 나오므로 경량 리포트(WriteReport, 아래)는 그대로 남긴다. }
    LIsDelphiException := LCode = DELPHI_EXCEPTION_CODE;

    if LIsDelphiException then
    begin
      { 레이트 리밋(안전망) — JITEnable>1 환경에서 처리되는 예외가 반복되면 경량 리포트
        조차 무제한으로 쌓일 수 있다. 상한 도달 이후는 파일을 아예 쓰지 않고 카운터만
        증가시킨다(Interlocked, 무할당·스레드 안전). 상한을 막 넘긴 그 순간에만 한 줄
        로그를 남겨 "이후 억제됨"을 알린다 — 매번 로그하면 그 자체가 또 비용이다.
        하드웨어 폴트는 이 게이트 밖(else 분기)이라 상한이 없다.
        주의: 창(DELPHI_EXCEPTION_WINDOW_MS)이 지나면 예산을 되살린다 — 프로세스 수명 상한이면
        오래 도는 앱이 초반에 예산을 다 쓰고 나머지 내내 침묵한다. }
      var LNowTick := GetTickCount64;
      var LWindowStart := UInt64(InterlockedCompareExchange64(Int64(GDelphiExceptionWindowStart), 0, 0));

      if (LWindowStart = 0) or (LNowTick - LWindowStart >= DELPHI_EXCEPTION_WINDOW_MS) then
      begin
        { 창 갱신 — 경합해서 둘이 동시에 리셋해도 손해는 "예산이 한 번 더 살아나는" 것뿐이다.
          창 시작을 먼저 옮기고 카운터를 0 으로 — 순서가 반대면 그 사이 유입이 옛 창의
          예산을 쓰면서 새 창으로 계산돼 상한이 느슨해진다. }
        InterlockedExchange64(Int64(GDelphiExceptionWindowStart), Int64(LNowTick));
        InterlockedExchange(GDelphiExceptionReportCount, 0);
      end;

      LDelphiReportSeq := InterlockedIncrement(GDelphiExceptionReportCount);
      if LDelphiReportSeq > MAX_DELPHI_EXCEPTION_REPORTS then
      begin
        if LDelphiReportSeq = MAX_DELPHI_EXCEPTION_REPORTS + 1 then
        begin
          OutputDebugString(PChar(Format(
            '[CrashReport] Delphi 예외 경량 리포트 상한(%d건/%d분) 도달 — 창이 지날 때까지 억제됨',
            [MAX_DELPHI_EXCEPTION_REPORTS, DELPHI_EXCEPTION_WINDOW_MS div 60000])));
        end;

        Exit(0);
      end;
    end
    else
    begin
      { 하드웨어 폴트 전용 — MiniDump 먼저 (최소 의존성으로 풀 상태 저장) }
      WriteMiniDump(LDumpInfoPtr, TCrashReport.FLogDir);

      { WER 폴백 — MiniDump 실패(0바이트 파일) 경우에도 OS가 별도 프로세스(WerFault)로
        덤프 생성·로컬 큐에 보관. 병행 호출이므로 MiniDump가 성공해도 오버헤드 미미. }
      WriteWerReport(LDumpInfoPtr);
    end;

    LLines := TList<string>.Create;
    try
      try
      { 기본 예외 정보 }
      LLines.Add(Format('Code: %s (0x%.8x)', [LCodeStr, LCode]));
      LLines.Add(Format('Address: %s', [TCrashReport.ResolveAddress(LAddr)]));
      LLines.Add(Format('Thread ID: %d', [GetCurrentThreadId]));
      LLines.Add(Format('Last Win32 Error: %d (0x%.8x)', [LLastError, LLastError]));

      { Delphi 예외 메시지 }
      LDelphiMsg := ExtractDelphiExceptionMessage(ExceptionInfo);
      if LDelphiMsg <> '' then
        LLines.Add('Delphi Exception: ' + LDelphiMsg);

      { 크래시 모듈 }
      if GetModuleFromAddr(ExceptionInfo.ExceptionRecord.ExceptionAddress, LModName, LModBase) then
        LLines.Add(Format('Module: %s (base 0x%.16x, offset 0x%x)', [LModName, LModBase, LAddr - LModBase]));

      { AV 상세 }
      if (LCode = $C0000005) and (ExceptionInfo.ExceptionRecord.NumberParameters >= 2) then
      begin
{$IFDEF CPUX64}
        if ExceptionInfo.ExceptionRecord.ExceptionInformation[0] = 0 then
        begin
          LLines.Add(Format('Attempted read of address 0x%.16x', [ExceptionInfo.ExceptionRecord.ExceptionInformation[1]]));
        end
        else
        if ExceptionInfo.ExceptionRecord.ExceptionInformation[0] = 1 then
        begin
          LLines.Add(Format('Attempted write to address 0x%.16x',
            [ExceptionInfo.ExceptionRecord.ExceptionInformation[1]]));
        end
        else
        begin
          LLines.Add(Format('DEP violation at address 0x%.16x', [ExceptionInfo.ExceptionRecord.ExceptionInformation[1]]));
        end;

        { 해제된 객체 클래스 추정: RCX(Self 후보) 검사 }
        if (LCtx <> nil) and (LCtx.Rcx > $10000) then
          TryIdentifyObject(LCtx.Rcx, LLines);
{$ELSE}
        if ExceptionInfo.ExceptionRecord.ExceptionInformation[0] = 0 then
          LLines.Add(Format('Attempted read of address 0x%.8x', [ExceptionInfo.ExceptionRecord.ExceptionInformation[1]]))
        else
        if ExceptionInfo.ExceptionRecord.ExceptionInformation[0] = 1 then
          LLines.Add(Format('Attempted write to address 0x%.8x', [ExceptionInfo.ExceptionRecord.ExceptionInformation[1]]))
        else
          LLines.Add(Format('DEP violation at address 0x%.8x', [ExceptionInfo.ExceptionRecord.ExceptionInformation[1]]));

        { 해제된 객체 클래스 추정: ECX(Self 후보) 검사 }
        if (LCtx <> nil) and (LCtx.Ecx > $10000) then
          TryIdentifyObject(LCtx.Ecx, LLines);
{$ENDIF}
      end;

      { 예외 체인 (중첩 예외) }
      if ExceptionInfo.ExceptionRecord.ExceptionRecord <> nil then
      begin
        LLines.Add('');
        LLines.Add('Exception chain:');
        CollectExceptionChain(ExceptionInfo, LLines);
      end;

      { CPU 레지스터 (x64) }
      if LCtx <> nil then
      begin
        LLines.Add('');
        LLines.Add('Registers:');
{$IFDEF CPUX64}
        LLines.Add(Format('  RAX=%.16x  RBX=%.16x  RCX=%.16x  RDX=%.16x', [LCtx.Rax, LCtx.Rbx, LCtx.Rcx, LCtx.Rdx]));
        LLines.Add(Format('  RSI=%.16x  RDI=%.16x  RSP=%.16x  RBP=%.16x', [LCtx.Rsi, LCtx.Rdi, LCtx.Rsp, LCtx.Rbp]));
        LLines.Add(Format('  R8 =%.16x  R9 =%.16x  R10=%.16x  R11=%.16x', [LCtx.R8, LCtx.R9, LCtx.R10, LCtx.R11]));
        LLines.Add(Format('  R12=%.16x  R13=%.16x  R14=%.16x  R15=%.16x', [LCtx.R12, LCtx.R13, LCtx.R14, LCtx.R15]));
        LLines.Add(Format('  RIP=%.16x  EFLAGS=%.8x', [LCtx.Rip, LCtx.EFlags]));
{$ELSE}
        LLines.Add(Format('  EAX=%.8x  EBX=%.8x  ECX=%.8x  EDX=%.8x', [LCtx.Eax, LCtx.Ebx, LCtx.Ecx, LCtx.Edx]));
        LLines.Add(Format('  ESI=%.8x  EDI=%.8x  ESP=%.8x  EBP=%.8x', [LCtx.Esi, LCtx.Edi, LCtx.Esp, LCtx.Ebp]));
        LLines.Add(Format('  EIP=%.8x  EFLAGS=%.8x', [LCtx.Eip, LCtx.EFlags]));
{$ENDIF}
      end;

      { 스택 트레이스 — 주의: 라벨이 실제 방식을 말해야 한다. Win32 에는 RtlVirtualUnwind 가
        존재하지도 않는데 그 이름을 달면 읽는 사람이 x64 언와인드 수준의 정확도를 전제한다
        (? 표시를 넣은 이유와 정확히 같은 종류의 오해를 헤더가 만든다). }
      LLines.Add('');
{$IFDEF CPUX64}
      LLines.Add('Stack trace (RtlVirtualUnwind from crash context):');
{$ELSE}
      LLines.Add('Stack trace (EBP chain + verified scan from crash context):');
{$ENDIF}
      LStack := TCrashReport.WalkStack(LCtx, 60);
      if Length(LStack) > 0 then
      begin
        for S in LStack do
          LLines.Add(S);
      end
      else
      begin
        LLines.Add('  (crash context unavailable, fallback to RtlCaptureStackBackTrace)');
        LStack := TCrashReport.CaptureStackTrace(0, 50);
        for S in LStack do
          LLines.Add(S);
      end;

      { 스택 메모리 raw dump }
{$IFDEF CPUX64}
      if (LCtx <> nil) and (LCtx.Rsp <> 0) then
      begin
        LLines.Add('');
        LLines.Add('Stack memory (RSP vicinity):');
        CollectStackDump(LCtx.Rsp, LLines);
      end;
{$ELSE}
      if (LCtx <> nil) and (LCtx.Esp <> 0) then
      begin
        LLines.Add('');
        LLines.Add('Stack memory (ESP vicinity):');
        CollectStackDump(LCtx.Esp, LLines);
      end;
{$ENDIF}

      { Breadcrumb (크래시 직전 동작) }
      LLines.Add('');
      LLines.Add('Breadcrumbs (recent actions):');
      CollectBreadcrumbs(LLines);

      { 앱 상태 스냅샷 }
      if GStateCount > 0 then
      begin
        LLines.Add('');
        LLines.Add('Application state:');
        CollectAppState(LLines);
      end;

      { 최근 예외 이력 }
      if GRecentExcIdx > 0 then
      begin
        LLines.Add('');
        LLines.Add('Recent exceptions (before crash):');
        CollectRecentExceptions(LLines);
      end;

      { 다른 스레드 스택 — 주의: 하드웨어 폴트 전용. CollectThreadStacks 는 프로세스의 다른
        스레드를 전부 SuspendThread 하는 무거운 수집이라, 처리되는 Delphi 예외(정상 흐름일
        수 있다)에는 쓰지 않는다. }
      if not LIsDelphiException then
      begin
        LLines.Add('');
        LLines.Add('Other threads:');
        CollectThreadStacks(LLines, GetCurrentThreadId);
      end;

      { 시스템 정보 }
      LLines.Add('');
      LLines.Add('System:');
      CollectSystemInfo(LLines);

      { 메모리 정보 }
      LLines.Add('');
      LLines.Add('Memory:');
      CollectMemoryInfo(LLines);

      { 로드된 모듈 }
      LLines.Add('');
      LLines.Add('Loaded modules:');
      CollectModuleList(LLines);

      TCrashReport.WriteReport('CRASH: ' + LCodeStr, LLines.ToArray);
      GFilterReportedAddr := LAddr;   { 같은 예외가 ExceptProc 으로도 오면 다시 적지 않는다 }
      except
        { 손상된 힙·메모리 고갈로 풀 리포트 생성(TList/Format/수집 루틴) 자체가
          실패할 수 있다 — WriteMinimalCrashMarker/WriteCrashRawDump 가 이미
          allocation-free 경로로 핵심 정보를 남겼으므로 여기서는 조용히 포기한다. }
      end;
    finally
      LLines.Free;
    end;

    Result := 0; { EXCEPTION_CONTINUE_SEARCH }
  finally
    InterlockedExchange(GCrashHandlerEntered, 0);
  end;
end;

{ ---- Vectored Exception Handler (first-chance, 치명적 예외만 로깅) ---- }

{ VectoredHandler 제거: first-chance에서 모든 하드웨어 예외를 잡으면
  Delphi RTL의 try/except와 충돌하여 다이얼로그 무한 반복 발생.
  SetUnhandledExceptionFilter만 사용 — Delphi가 처리하지 못한 예외만 포착. }

{ ---- 설치 ---- }

function SetThreadStackGuarantee(var StackSizeInBytes: ULONG): BOOL; stdcall; external kernel32 name 'SetThreadStackGuarantee';
function AddVectoredExceptionHandler(First: ULONG; Handler: Pointer): Pointer; stdcall; external kernel32 name 'AddVectoredExceptionHandler';
function HeapSetInformation(HeapHandle: THandle; HeapInformationClass: Cardinal; HeapInformation: Pointer; HeapInformationLength: NativeUInt): BOOL; stdcall; external kernel32 name 'HeapSetInformation';

{ ---- Exception 스택 트레이스 콜백 ---- }

{ 주의: x86 Delphi raise 폴백(CaptureCurrentContext+CollectFrames) 전용 복사 헬퍼 — 이웃한
  중복 주소를 걸러 TStackFrames 로 옮긴다. 실측: 이 폴백을 부르는 함수 자신의 지역 배열
  (예: ExcGetStackInfoProc 의 40칸 LFrames)이 CollectFrames 의 ESP..EBP 스캔 구간에 함께
  들어가, 같은 반환 주소를 이웃한 슬롯에서 중복으로 줍는 경우가 있다 — 재귀처럼 같은
  콜사이트가 실제로 반복되는 경우와 달리 이 중복은 항상 바로 이웃해서 나오므로, 인접
  중복만 접어도 안전하다(재귀 깊이가 먼 프레임끼리 우연히 같은 주소면 그건 접지 않는다). }
function CopyDedupFrames(const AWalk: TStackWalkFrames; var AOut: TStackFrames): Boolean;
begin
  AOut.Count := 0;

  for var I := 0 to AWalk.Count - 1 do
  begin
    if AOut.Count > High(AOut.Frames) then
    begin
      { 주의: TStackFrames.Frames 는 40칸, TStackWalkFrames 는 MAX_STACK_FRAMES(64)칸 —
        클램프 없이 복사하면 버퍼 오버런이다. }
      Break;
    end;

    if (AOut.Count > 0) and (AOut.Frames[AOut.Count - 1] = AWalk.Addrs[I]) then
    begin
      Continue;
    end;

    AOut.Frames[AOut.Count] := AWalk.Addrs[I];
    Inc(AOut.Count);
  end;

  { 주의: RtlCaptureContext 가 채우는 Eip 는 호출 직후 복귀 주소와 같은 성격이라, 첫 프레임도
    다른 프레임과 똑같이 반환 주소로 취급해 -1 보정 대상에 넣는다(ExcGetStackInfoStringProc
    참조) — CollectFrames 의 foContext(=폴트 지점) 의미와 다르다. }
  AOut.FirstIsFaultPC := False;

  Result := AOut.Count > 0;
end;

{ 이 예외 코드가 "진짜 폴트"(미처리면 프로세스가 죽는 것)인가 — VEH 가 컨텍스트를 보존할지
  가르는 판정. 상세 근거는 아래 VEHCaptureContext 의 주석 참조. }
function IsFaultExceptionCode(ACode: DWORD): Boolean;
const
  STATUS_GUARD_PAGE_VIOLATION   = DWORD($80000001);
  STATUS_DATATYPE_MISALIGNMENT  = DWORD($80000002);
begin
  { severity=오류($Cxxxxxxx) — AV·SO·0 나눗셈 등 대부분의 하드웨어 결함. }
  if (ACode and $C0000000) = $C0000000 then
  begin
    Exit(True);
  end;

  { severity=경고 중 진짜 폴트 둘만. BREAKPOINT($80000003)·SINGLE_STEP($80000004) 은
    같은 대역이지만 디버거 이벤트라 받으면 안 된다. }
  Result := (ACode = STATUS_GUARD_PAGE_VIOLATION) or (ACode = STATUS_DATATYPE_MISALIGNMENT);
end;

{ H3: VEH — OS 예외(AV 등) 발생 시점의 정확한 Context에서 스택 워킹 }
function VEHCaptureContext(ExceptionInfo: PExceptionPointers): Longint; stdcall;
begin
  { 주의: Task 5.5 — VEH 는 first-chance 라 RTL 이 ContextRecord 를 망가뜨리기 전에 원본을 본다.
    값으로 복사해 전역 1슬롯에 보존한다(포인터 보관 금지 — OS CONTEXT 는 디스패치가 진행되며
    덮어쓰인다). CrashHandler 는 나중에 같은 크래시(스레드ID·코드·주소 3중 일치)일 때만
    이걸 폴백으로 쓴다.
    주의: 이 블록을 함수 맨 위, threadvar(GOsExceptValid 등) 접근보다 앞에 둔다 — "threadvar
    금지" 원칙이 실제 코드 순서로도 지켜지게(전역 1슬롯 경로가 threadvar 터치 뒤에 오면
    원칙이 문서상으로만 참이 된다).
    주의: 리뷰 C1 — 리포트 작성 중(CrashHandler 진행 중, GCrashHandlerEntered<>0)이면 캡처
    자체를 건너뛴다. 안 그러면 다른 스레드의 처리되는 예외(이 저장소 네이티브 DLL 이 흔히
    던지는 C++ EH $E06D7363 — severity=오류라 아래 필터를 통과)가 CrashHandler 가 슬롯을
    읽는 수백 ms 동안 계속 슬롯을 덮어써, 레지스터·스택·미니덤프가 통째로 남의 예외
    것이 된다(겉보기엔 그럴듯해 신호 없이 틀린다). EffectiveContext 의 소비자측 재검증과
    합쳐 이중 방어.
    주의: 실측(Win32 av 프로브, VEH 호출 트레이스로 확인): 진짜 AV(코드 0xC0000005) 하나
    다음에 0x40010006(DBG_PRINTEXCEPTION_C — OS 가 UnhandledExceptionFilter 로 넘어가기
    전에 내부적으로 하는 OutputDebugString 호출이 일으키는 통지용 예외, KERNELBASE.dll
    안에서 발생)이 VEH 를 한 번 더 태운다. NTSTATUS 상위 2비트가 severity 다(0=성공,
    1=정보, 2=경고, 3=오류) — 진짜 하드웨어 결함(AV=0xC0000005, SO=0xC00000FD 등)은 대부분
    severity=오류($Cxxxxxxx) 다. DELPHI_EXCEPTION_CODE($0EEDFADE, severity=성공)도 이
    필터로 자동으로 걸러진다.
    주의: severity=경고($8xxxxxxx)에도 진짜 폴트가 둘 있다 — GUARD_PAGE_VIOLATION($80000001)과
    DATATYPE_MISALIGNMENT($80000002). 미처리면 프로세스가 죽으므로 캡처한다 — 빼면
    Win32 에서 컨텍스트 폴백을 못 받아 그 크래시 유형만 유닛:라인이 안 나온다.
    주의: 단 경고대역을 통째로 열면 안 된다 — BREAKPOINT($80000003)·SINGLE_STEP($80000004)
    가 같은 대역인데 그건 크래시가 아니라 디버거 이벤트다. 디버거를 붙인 채 돌리면
    쉬지 않고 캡처가 돌아 보존 슬롯이 계속 덮인다. 그래서 두 코드만 명시적으로 받는다.
    주의: 쓰기 순서: Valid 를 먼저 0 으로 내려("찢어진 컨텍스트가 3중 대조를 통과하는 창"을
    없앤다) → tid/code/addr(식별자) → 컨텍스트 본체 → 마지막에 Valid=1. 본체를 먼저 복사하고
    식별자를 나중에 쓰면, 그 사이(Valid 는 여전히 1) 다른 스레드가 읽어 새 본체 + 옛 식별자가
    섞인 찢어진 컨텍스트를 진짜로 오인할 수 있다. }
  if (ExceptionInfo.ExceptionRecord.ExceptionCode <> DELPHI_EXCEPTION_CODE) and
     (InterlockedCompareExchange(GCrashHandlerEntered, 0, 0) = 0) and
     (ExceptionInfo.ContextRecord <> nil) and
     IsFaultExceptionCode(ExceptionInfo.ExceptionRecord.ExceptionCode) then
  begin
    InterlockedExchange(GVehContextValid, 0);
    GVehContextTid := GetCurrentThreadId;
    GVehContextCode := ExceptionInfo.ExceptionRecord.ExceptionCode;
    GVehContextAddr := ExceptionInfo.ExceptionRecord.ExceptionAddress;
    { 주의: ExceptionInfo.ContextRecord 는 System.TExceptionPointers 기준 무타입 Pointer(_PContext)
      라 그대로 역참조할 수 없다 — 이 함수의 기존 코드와 같은 관례로 PContext 캐스트 후 역참조. }
    GVehContext := PContext(ExceptionInfo.ContextRecord)^;
    InterlockedExchange(GVehContextValid, 1);
  end;

  GOsExceptValid := False;

  if ExceptionInfo.ExceptionRecord.ExceptionCode = DELPHI_EXCEPTION_CODE then
  begin
    { Delphi 예외: VEH는 같은 콜 체인에 있으므로 RtlCaptureStackBackTrace 사용.
      RtlVirtualUnwind + ExceptionContext는 Delphi raise에서 잘못된 결과 생성.
      Skip: VEHCaptureContext(1) + KiUserExceptionDispatch(1) + RtlDispatchException(1)
            + RaiseException(1) + _RaiseExcept(1) = 5 }
    GDelphiExceptObj := nil;
{$IFDEF CPUX64}
    if Assigned(_RtlCaptureStackBackTrace) then
    begin
      var LFrames: array[0..39] of Pointer;
      { Skip 최소화: RtlCaptureStackBackTrace(1) + VEH(1) = 2.
        RTL 내부 프레임(_RaiseExcept 등)은 출력 시 필터로 제거.
        Skip이 너무 크면 얕은 콜스택에서 사용자 코드까지 건너뜀. }
      var LCount := _RtlCaptureStackBackTrace(2, 40, @LFrames[0], nil);

      GOsExceptFrames.Count := LCount;
      for var I := 0 to LCount - 1 do
        GOsExceptFrames.Frames[I] := UInt64(LFrames[I]);

      { 주의: RtlCaptureStackBackTrace 가 주는 프레임은 전부 반환 주소다 — 폴트 지점이 아니므로
        첫 프레임도 -1 보정 대상이다(ExcGetStackInfoStringProc 참조). }
      GOsExceptFrames.FirstIsFaultPC := False;

      GOsExceptValid := LCount > 0;

      { Delphi 전용 저장소 — non-Delphi 예외에 덮어쓰이지 않음 }
      if GOsExceptValid then
      begin
        GDelphiExceptFrames := GOsExceptFrames;
        GDelphiExceptValid := True;
      end;
    end;
{$ELSE}
    { 주의: Win32 실측 근거 — x86 의 RtlCaptureStackBackTrace 는 내부적으로 EBP 체인만 걷는다.
      Delphi raise 기계(KiUserExceptionDispatch/RtlDispatchException/_RaiseExcept 등) 사이
      어느 프레임이 FPO(프레임 포인터 생략)면 그 자리에서 체인이 끊겨 0~소수 프레임만
      돌아온다 — x64 는 .pdata 언와인드 데이터 기반이라 이 문제가 없다(이 폴백을 x86
      전용 브랜치로 완전히 분리해 두는 이유 — Win64 는 위 블록과 100% 동일한 코드를 그대로
      컴파일한다).
      "사용자 코드 프레임이 하나라도 있는가"는 캡처 시점엔 주소를 해석해야 알 수 있어
      여기서는 판단할 수 없다 — 대신 실용적 기준으로 프레임 수 3 이하(VEHCaptureContext ~
      raise 기계 내부 프레임 수 근방)면 못 쓴다고 보고 System.StackWalk 로 재시도한다. }
    var LDelphiFrameCount := 0;

    if Assigned(_RtlCaptureStackBackTrace) then
    begin
      var LFrames: array[0..39] of Pointer;
      { Skip 최소화: RtlCaptureStackBackTrace(1) + VEH(1) = 2.
        RTL 내부 프레임(_RaiseExcept 등)은 출력 시 필터로 제거.
        Skip이 너무 크면 얕은 콜스택에서 사용자 코드까지 건너뜀. }
      LDelphiFrameCount := _RtlCaptureStackBackTrace(2, 40, @LFrames[0], nil);

      GOsExceptFrames.Count := LDelphiFrameCount;
      for var I := 0 to LDelphiFrameCount - 1 do
        GOsExceptFrames.Frames[I] := UInt64(LFrames[I]);

      { 주의: RtlCaptureStackBackTrace 가 주는 프레임은 전부 반환 주소다 — 폴트 지점이 아니므로
        첫 프레임도 -1 보정 대상이다(ExcGetStackInfoStringProc 참조). }
      GOsExceptFrames.FirstIsFaultPC := False;

      GOsExceptValid := LDelphiFrameCount > 0;

      { Delphi 전용 저장소 — non-Delphi 예외에 덮어쓰이지 않음 }
      if GOsExceptValid then
      begin
        GDelphiExceptFrames := GOsExceptFrames;
        GDelphiExceptValid := True;
      end;
    end;

    if LDelphiFrameCount <= 3 then
    begin
      { 예외 컨텍스트(ExceptionInfo.ContextRecord)를 그대로 CollectFrames 에 넘기면
        안 된다 — 위 주석 그대로 "RtlVirtualUnwind + ExceptionContext 는 Delphi raise 에서
        잘못된 결과"를 낸다(그 컨텍스트는 raise 기계가 조작한 것으로 실제 raise 지점과
        무관하다). 대신 RtlCaptureContext 로 "지금 이 VEH 콜백"의 현재 레지스터를 찍는다 —
        VEH 는 raise 와 같은 콜 체인 위에서 실행되므로 지금 스택이 곧 우리가 원하는
        스택이다(위에서 RtlCaptureStackBackTrace 를 고른 논리와 동일). CollectFrames 는
        EBP 체인이 끊긴 자리를 검증된 스캔으로 메워, FPO 프레임 하나 때문에 전체가 끊기지
        않는다. }
      var LCtx: TContext;

      if CaptureCurrentContext(LCtx) then
      begin
        var LWalk: TStackWalkFrames;

        if CollectFrames(@LCtx, LWalk) and (LWalk.Count > LDelphiFrameCount) and
           CopyDedupFrames(LWalk, GOsExceptFrames) then
        begin
          GOsExceptValid := True;
          GDelphiExceptFrames := GOsExceptFrames;
          GDelphiExceptValid := True;
        end;
      end;
    end;
{$ENDIF}

    { 이번 캡처가 성공했을 때만 객체를 적는다 — 실패했는데 적으면 앞선 예외의 프레임이
      이 객체의 것으로 둔갑한다. ExceptionInformation[1] 이 예외 객체다(_InternalRaiseAtExcept). }
    if GOsExceptValid and (ExceptionInfo.ExceptionRecord.NumberParameters >= 2) then
    begin
      GDelphiExceptObj := Pointer(ExceptionInfo.ExceptionRecord.ExceptionInformation[1]);
    end;
  end
  else
  begin
    { Non-Delphi 예외 (AV, SO 등): System.StackWalk(CollectFrames) 로 워킹 — x64=RtlVirtualUnwind
      +leaf pop, x86=EBP 체인+검증 스캔. 첫 프레임(foContext)이 예외 컨텍스트의 PC, 즉
      폴트 지점 자체다. }
    var LWalk: TStackWalkFrames;

    if CollectFrames(PContext(ExceptionInfo.ContextRecord), LWalk) then
    begin
      GOsExceptFrames.Count := LWalk.Count;
      if GOsExceptFrames.Count > High(GOsExceptFrames.Frames) + 1 then
      begin
        { 주의: TStackFrames.Frames 는 40칸, TStackWalkFrames 는 MAX_STACK_FRAMES(64)칸 — 클램프
          없이 복사하면 버퍼 오버런이다. }
        GOsExceptFrames.Count := High(GOsExceptFrames.Frames) + 1;
      end;

      for var I := 0 to GOsExceptFrames.Count - 1 do
      begin
        GOsExceptFrames.Frames[I] := LWalk.Addrs[I];
      end;

      GOsExceptFrames.FirstIsFaultPC := True;
      GOsExceptValid := GOsExceptFrames.Count > 0;
    end;
  end;

  { 스레드 무관 폴백 미러 갱신 — 다른 스레드의 GetLastVEHStackTrace 가
    threadvar 가 비었을 때 이 전역으로 폴백한다. }
  if GOsExceptValid then
  begin
    GLastFrames := GOsExceptFrames;
    InterlockedExchange(GLastValid, 1);
  end;

  { 주의: Delphi raise 의 캡처는 <b>우편함에 남기지 않는다</b>. 위 순서(ExcGetStackInfoProc 주석)
    때문에 이 캡처를 <b>이번 예외</b>가 가져갈 일은 영영 없다 — 남겨 두면 오직 <b>다음 예외</b>가
    잘못 집어 가는 데만 쓰인다. 소비자가 없는 값을 유효 표시해 두는 것이 결함의 뿌리였다.
    주의: Delphi 전용 사본(GDelphiExceptFrames)과 전역 미러(GLastFrames)는 위에서 이미 채웠으므로
    <c>GetLastVEHStackTrace</c>·크래시 리포트는 그대로 동작한다. }
  if ExceptionInfo.ExceptionRecord.ExceptionCode = DELPHI_EXCEPTION_CODE then
  begin
    GOsExceptValid := False;
  end;

  Result := 0; { EXCEPTION_CONTINUE_SEARCH }
end;

function ExcGetStackInfoProc(P: PExceptionRecord): Pointer;
var
  LFrames: array[0..39] of Pointer;
  LCount: Integer;
  LData: PStackFrames;
begin
  Result := nil;

  { H1 + H2: Delphi 예외 전용 처리 }
  if (P.ExceptionCode = DELPHI_EXCEPTION_CODE) and (P.NumberParameters >= 2) then
  begin
    var LObj: TObject;
    try
      LObj := TObject(P.ExceptionInformation[1]);
    except
      LObj := nil;
    end;

    if LObj <> nil then
    begin
      { H1: EAbort는 스택 트레이스 불필요 }
      if LObj is EAbort then
        Exit;

      { H2: reraise 시 기존 StackInfo 보존 }
    end;
  end;

  { VEH에서 캡처한 정확한 스택 사용 — <b>OS 예외에만</b> 해당한다.
    주의: <c>P.ExceptionCode</c> 를 반드시 함께 본다. 이 함수와 VEH 는 예외 종류에 따라
    <b>순서가 뒤바뀐다</b>:
      · OS 예외(AV 등) — VEH(first-chance)가 <b>먼저</b> 돌아 폴트 지점을 캡처하고,
        RTL 이 그것을 Delphi 객체로 바꾸며 이 함수를 부른다 → 우편함이 이번 예외의 것이다.
      · Delphi <c>raise</c> — <c>_InternalRaiseAtExcept</c> 가 <c>RaiseExceptObjProc</c>(→ 이 함수)를
        먼저 부르고 <b>그 뒤에</b> <c>RaiseExceptionProc</c> 로 OS 디스패치를 건다
        (System.pas:22597~22617) → 이번 예외의 VEH 캡처는 <b>아직 없다</b>.
    종류를 가리지 않고 우편함을 열면 <b>앞선 예외가 남긴</b> 캡처를 집어, 잡은 예외와
    <b>전혀 다른 곳</b>을 가리키는 스택이 나온다.
    주의: Alpha 경로에서 한 번 raise 해 잡은 뒤 Bravo 경로에서 raise 하면, Bravo 의
    <c>E.StackTrace</c> 가 <b>Alpha 프레임만</b> 담게 된다 — 낡은 스택은 없는 것보다 나쁘다.
    엉뚱한 곳을 파게 만든다.
    Delphi raise 는 아래 <c>RtlCaptureStackBackTrace</c> 폴백이 맡는다(그쪽 주석 참조). }
  if GOsExceptValid and (P.ExceptionCode <> DELPHI_EXCEPTION_CODE) then
  begin
    GOsExceptValid := False;
    GetMem(LData, SizeOf(TStackFrames));
    LData^ := GOsExceptFrames;
    Result := LData;
    Exit;
  end;

  { 폴백: RtlCaptureStackBackTrace. 주의: 이 함수는 raise 콜 체인 안에서 직접 불린다(RaiseExceptObjProc
    후킹 경유 — VEH 가 도는 OS 예외 디스패치보다 먼저다) — GOsExceptValid 는 아직 이번 예외에
    대해 세팅되지 않은 상태(VEH 는 나중에 옴)라 사실상 매번 이 폴백을 탄다. H2(reraise 보존)
    때문에 여기서 만든 StackInfo 는 그대로 굳어 VEH 가 나중에 더 나은 결과를 얻어도 소용없다
    — 즉 이 함수가 Delphi raise 스택 정확도의 실질적 결정점이다. }
  if Assigned(_RtlCaptureStackBackTrace) then
  begin
    { SkipFrames: ExcGetStackInfoProc(1) + RTL(2~3) = 3 }
    LCount := _RtlCaptureStackBackTrace(3, 40, @LFrames[0], nil);
  end
  else
  begin
    LCount := 0;
  end;

{$IFNDEF CPUX64}
  { 주의: Win32 에서는 <b>언제나</b> 컨텍스트 기반 워커(EBP 체인 + 검증된 스캔)를 함께 돌려, 프레임을
    더 많이 얻은 쪽을 쓴다. RtlCaptureStackBackTrace 는 EBP 체인만 따라가는데
    ① System._RaiseExcept 가 손으로 짠 asm 이라 표준 프롤로그가 없고
    ② 지역 변수가 없는 Delphi 함수는 프레임을 만들지 않는다($STACKFRAMES OFF 가 기본).
    그래서 체인만으로는 <b>던진 함수와 그 호출자</b>가 통째로 빠지고 스택이 「잡은 함수」부터
    시작한다 — 예외를 어디서 던졌는지가 사라진다. 프레임이 3개 이하일 때만 이 길을 타던 때는
    체인이 「멀쩡해 보이는」 대부분의 경우에 그 누락을 그대로 내보냈다.
    x64 는 .pdata 언와인드라 이 문제가 없다. }
  begin
    var LCtx: TContext;

    if CaptureCurrentContext(LCtx) then
    begin
      var LWalk: TStackWalkFrames;

      if CollectFrames(@LCtx, LWalk) and (LWalk.Count > LCount) then
      begin
        GetMem(LData, SizeOf(TStackFrames));

        if CopyDedupFrames(LWalk, LData^) then
        begin
          Result := LData;
          Exit;
        end;

        FreeMem(LData);
      end;
    end;
  end;
{$ENDIF}

  if LCount = 0 then
    Exit;

  GetMem(LData, SizeOf(TStackFrames));
  LData.Count := LCount;
  for var I := 0 to LCount - 1 do
    LData.Frames[I] := UInt64(LFrames[I]);

  { 주의: GetMem 은 0 으로 채우지 않는다 — RtlCaptureStackBackTrace 프레임은 전부 반환 주소라
    첫 프레임도 -1 보정 대상이다. 명시하지 않으면 쓰레기 값이 보정을 뒤집는다. }
  LData.FirstIsFaultPC := False;

  Result := LData;
end;

function ExcGetStackInfoStringProc(AInfo: Pointer): string;
var
  LData: PStackFrames;
  LLines: TStringBuilder;
begin
  Result := '';
  if AInfo = nil then
    Exit;

  LData := PStackFrames(AInfo);
  LLines := TStringBuilder.Create;
  try
    var LIdx := 0;
    for var I := 0 to LData.Count - 1 do
    begin
      var LAddr := LData.Frames[I];

      { 주의: 반환 주소는 call 다음을 가리킨다 — 그대로 해석하면 호출문이 문장 끝일 때 다음 줄로
        귀속된다. 폴트 지점(컨텍스트 PC)만 예외다. WalkStack 과 같은 규칙. }
      if not ((I = 0) and LData.FirstIsFaultPC) then
      begin
        Dec(LAddr);
      end;

      var LResolved := TCrashReport.ResolveAddress(LAddr);

      { 주의: 맨 앞의 <b>raise 기계 장치</b>는 건너뛴다 — Delphi raise 의 첫 줄이 RTL 내부 함수면
        읽는 사람은 둘째 줄부터 봐야 던진 곳을 안다. 이름이 아래 다섯 가운데 하나일 때만, 그리고 아직
        한 줄도 내보내지 않았을 때만 건너뛴다(RTL 안에서 난 진짜 오류의 첫 프레임은 남는다). }
      if (LIdx = 0) and
         (LResolved.Contains('RaisingException') or
          LResolved.Contains('RaiseExceptObject') or
          LResolved.Contains('@RaiseExcept') or
          LResolved.Contains('@InternalRaiseAtExcept') or
          LResolved.Contains('@RaiseAtExcept')) then
      begin
        Continue;
      end;

      { 주의: 가장 안쪽 프레임은 필터에서 제외한다 — 오류가 RTL/VCL/시스템 DLL 안에서 나면 그
        프레임이 곧 오류 지점인데, 읽기 편하라고 넣은 필터가 정작 답을 지워 버린다. }
      if (LIdx > 0) and
         (LResolved.StartsWith('System.') or
          LResolved.StartsWith('Vcl.') or
          LResolved.StartsWith('Winapi.') or
          LResolved.StartsWith('Data.')) then
        Continue;

      { 추적할 수 없는 시스템 프레임은 <b>말없이</b> 건너뛴다(ShowSystemFrames 참조).
        주의: 몇 개를 생략했는지 적지 않는다 — 읽는 사람이 손댈 수 없는 프레임의 <b>개수</b>도
        쓸모가 없기는 마찬가지다. 스택은 짧을수록 읽힌다. }
      if (LIdx > 0) and not TCrashReport.IsTraceableFrame(LResolved) then
      begin
        Continue;
      end;

      { VCL 메시지 루프 이후 중단 }
      if LResolved.Contains('ProcessMessage') or
         LResolved.Contains('HandleMessage') then
        Break;

      if LIdx > 0 then
        LLines.AppendLine;

      LLines.Append(Format(' [%2d] %s', [LIdx, LResolved]));
      Inc(LIdx);
    end;

    Result := LLines.ToString;
  finally
    LLines.Free;
  end;
end;

procedure ExcCleanUpStackInfoProc(AInfo: Pointer);
begin
  if AInfo <> nil then
    FreeMem(AInfo);
end;

class procedure TCrashReport.InstallExceptionStackTrace;
begin
  { FPC's Exception has no stack info slots: StackTraceOf takes the stack
    the VEH captured instead }
end;

{ ---- 에러 다이얼로그 ---- }

class procedure TCrashReport.ShowExceptionDialog(E: Exception);
var
  LMsg: string;
  LStack: string;
begin
  { 최근 예외 버퍼에 기록 }
  RecordException(E);

  { EStackOverflow / EOutOfMemory: 치명적 예외 — Win32 API만으로 최소 로그 }
  {$WARN SYMBOL_DEPRECATED OFF}
  if (E is EStackOverflow) or (E is EOutOfMemory) then
  {$WARN SYMBOL_DEPRECATED ON}
  begin
    { RTL 기반 LogException 사용 불가 — Stack Overflow 시 추가 스택 소비로 재크래시.
      Win32 API(CreateFileW/WriteFile)만 사용하여 Breadcrumb + 예외 정보 기록. }
    var LFile: THandle;
    var LPath: array[0..MAX_PATH + 63] of WideChar;

    if GCrashMarkerPath[0] <> #0 then
    begin
      CreateDirectoryW(PWideChar(@GCrashMarkerPath), nil);
      lstrcpyW(@LPath, @GCrashMarkerPath);
      lstrcatW(@LPath, '\crash_stackoverflow.log');
      LFile := CreateFileW(@LPath, GENERIC_WRITE, 0, nil, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);

      if LFile <> INVALID_HANDLE_VALUE then
      begin
        var LAnsi: AnsiString;
        var LWritten: DWORD;
        var LCRLF: AnsiString := #13#10;

        LAnsi := AnsiString('FATAL: ' + E.ClassName + ': ' + E.Message);
        WriteFile(LFile, LAnsi[1], Length(LAnsi), LWritten, nil);
        WriteFile(LFile, LCRLF[1], 2, LWritten, nil);

        { Breadcrumb 기록 }
        LAnsi := AnsiString(#13#10'Breadcrumbs:');
        WriteFile(LFile, LAnsi[1], Length(LAnsi), LWritten, nil);
        WriteFile(LFile, LCRLF[1], 2, LWritten, nil);
        var LNow := GetTickCount64;
        for var BI := 0 to BREADCRUMB_SIZE - 1 do
        begin
          var LIdx := (GBreadcrumbIdx + BI) and (BREADCRUMB_SIZE - 1);
          if GBreadcrumbs[LIdx][0] <> #0 then
          begin
            { Format 사용 금지 — Stack Overflow 상태에서 RTL 스택 소비로 이중 크래시 }
            var LBuf2: array[0..127] of AnsiChar;
            var LPos2 := 0;
            FillChar(LBuf2, SizeOf(LBuf2), 0);
            AppendAnsi('  [-', LBuf2, LPos2);
            HexToAnsi(LNow - GBreadcrumbTicks[LIdx], 8, LBuf2, LPos2);
            AppendAnsi('ms] ', LBuf2, LPos2);
            WriteFile(LFile, LBuf2, LPos2, LWritten, nil);
            LAnsi := AnsiString(BreadcrumbText(LIdx));
            if Length(LAnsi) > 0 then
              WriteFile(LFile, LAnsi[1], Length(LAnsi), LWritten, nil);
            WriteFile(LFile, LCRLF[1], 2, LWritten, nil);
          end;
        end;

        FlushFileBuffers(LFile);
        CloseHandle(LFile);
      end;
    end;

    { 마커 갱신 }
    WriteMinimalCrashMarker($C00000FD, UInt64(-1), GetCurrentThreadId);

    if not FShuttingDown then
      MessageBoxW(0, PWideChar(E.ClassName + ': ' + E.Message), 'Fatal Error', MB_OK or MB_ICONERROR or MB_TOPMOST);

    Exit;
  end;

  { 셧다운 중에는 다이얼로그 표시하지 않음 }
  if FShuttingDown then
    Exit;

  LStack := StackTraceOf(E);

  { 커스텀 예외 다이얼로그 (controls 가 등록한 콜백) — 미등록/실패 시 MessageBox 폴백 }
  var LShown := False;
  if Assigned(ExceptionDialogProc) then
  begin
    try
      var LResult := ExceptionDialogProc(E.ClassName, E.Message, LStack);
      if LResult = mrAbort then
        Halt(1);

      LShown := True;
    except
      { 다이얼로그 자체 실패 시 아래 폴백으로 }
    end;
  end;

  if not LShown then
  begin
    LMsg := E.ClassName + ': ' + E.Message;
    if LStack <> '' then
      LMsg := LMsg + #13#10#13#10 + 'Call Stack:' + #13#10 + LStack;

    MessageBoxW(OwnerForDialog, PWideChar(LMsg), 'Error', MB_OK or MB_ICONERROR or MB_TOPMOST);
  end;
end;

var
  GFinalizationVEHHandle: Pointer = nil;
  GFinalizationLogPath: array[0..MAX_PATH + 31] of WideChar;
  GOriginalRaiseExceptObjProc: Pointer = nil;


{ first-chance VEH — shutdown 단계만 활성화. finalization 중 raise 의 첫 발생
  지점을 RTL 의 try/except 가 잡기 전에 캡처. 각 발생을 1줄로 raw 파일에 append.
  EXCEPTION_CONTINUE_SEARCH 반환하여 RTL 정상 처리 보존. }
function FinalizationVEH(ExceptionInfo: PExceptionPointers): Longint; stdcall;
var
  LFile: THandle;
  LBuf: array[0..255] of AnsiChar;
  LPos: Integer;
  LWritten: DWORD;
  LBytesIO: NativeUInt;  { ReadProcessMemory 의 SIZE_T }
  LCode: DWORD;
  LAddr, LBase: UInt64;
begin
  Result := 0; { EXCEPTION_CONTINUE_SEARCH — 정상 처리 유지 }
  if (ExceptionInfo = nil) or (ExceptionInfo.ExceptionRecord = nil) then
  begin
    Exit;
  end;

  LCode := ExceptionInfo.ExceptionRecord.ExceptionCode;
  { 의미있는 코드만: AV / Delphi exception / 기타 fatal codes }
  if (LCode <> $C0000005) and (LCode <> $0EEDFADE) and
     (LCode <> $C00000FD) and (LCode <> $C0000094) and
     (LCode <> $C000008C) and (LCode <> $C000001D) then
     begin
       Exit;
     end;

  if GFinalizationLogPath[0] = #0 then
  begin
    Exit;
  end;

  LAddr := UInt64(ExceptionInfo.ExceptionRecord.ExceptionAddress);
  LBase := UInt64(GetModuleHandle(nil));

  { FILE_SHARE_WRITE 도 허용 — 종료 중 예외가 연속 발생하면 직전 append 핸들과
    경합해 INVALID_HANDLE_VALUE 가 되어 기록이 누락된다. FILE_APPEND_DATA 는
    OS 가 원자적 추가를 보장하므로 동시 write 공유는 안전. }
  LFile := CreateFileW(@GFinalizationLogPath, FILE_APPEND_DATA, FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if LFile = INVALID_HANDLE_VALUE then
    Exit;

  SetFilePointer(LFile, 0, nil, FILE_END);
  FillChar(LBuf, SizeOf(LBuf), 0);

  LPos := 0;
  AppendAnsi('CODE=', LBuf, LPos); HexToAnsi(LCode, 8, LBuf, LPos);
  AppendAnsi(' ADDR=', LBuf, LPos); HexToAnsi(LAddr, 16, LBuf, LPos);

  if (LAddr >= LBase) and (LAddr < LBase + $10000000) then
  begin
    AppendAnsi(' RVA=', LBuf, LPos); HexToAnsi(LAddr - LBase, 16, LBuf, LPos);
  end;

  { Delphi exception (0x0EEDFADE) 의 ExceptObject 포인터 + ClassName lookup }
  if (LCode = $0EEDFADE) and (ExceptionInfo.ExceptionRecord.NumberParameters >= 7) then
  begin
    var LExceptObj := ExceptionInfo.ExceptionRecord.ExceptionInformation[1];
    AppendAnsi(' ExceptObj=', LBuf, LPos);
    HexToAnsi(LExceptObj, 16, LBuf, LPos);

    { Exception.FMessage — Exception 의 첫 추가 필드(=ExceptObj+8 x64).
      UnicodeString. 그 포인터 dereference 한 곳 = WideChar buffer.
      Length 는 buffer-4 (StrRec.length). ASCII fold 로 추출. }
    if LExceptObj > $10000 then
    begin
      var LMsgPtr: UInt64 := 0;
      if ReadProcessMemory(GetCurrentProcess, Pointer(LExceptObj + 8), @LMsgPtr, 8, LBytesIO) and (LBytesIO = 8) and (LMsgPtr > $10000) then
      begin
        var LMsgBuf: array[0..255] of Word;
        FillChar(LMsgBuf, SizeOf(LMsgBuf), 0);
        if ReadProcessMemory(GetCurrentProcess, Pointer(LMsgPtr), @LMsgBuf, SizeOf(LMsgBuf), LBytesIO) and (LBytesIO >= 2) then
        begin
          AppendAnsi(' Msg="', LBuf, LPos);
          { WideChar → ASCII 강제 fold. \0 만나면 종료. 최대 200 char. }
          var LI := 0;
          while (LI < 200) and (LMsgBuf[LI] <> 0) and (LPos < SizeOf(LBuf) - 4) do
          begin
            if (LMsgBuf[LI] >= 32) and (LMsgBuf[LI] < 127) then
              LBuf[LPos] := AnsiChar(LMsgBuf[LI])
            else
              LBuf[LPos] := '?';

            Inc(LPos);
            Inc(LI);
          end;

          if LPos < SizeOf(LBuf) - 1 then
          begin
            LBuf[LPos] := '"';
            Inc(LPos);
          end;
        end;
      end;
    end;

    { Delphi x64 VMT layout (System.pas:513): vmtClassName = -112.
      [Self+0]=VMT, [VMT-112]=PShortString ClassName. }
    if LExceptObj > $10000 then
    begin
      var LVmt: UInt64 := 0;
      if ReadProcessMemory(GetCurrentProcess, Pointer(LExceptObj), @LVmt, SizeOf(Pointer), LBytesIO) and (LBytesIO = SizeOf(Pointer)) then
      begin
        AppendAnsi(' VMT=', LBuf, LPos); HexToAnsi(LVmt, {$IFDEF CPUX64}16{$ELSE}8{$ENDIF}, LBuf, LPos);
        { VMT 가 module 범위 내인지 검증 — 코드 영역이어야 valid VMT }
        if (LVmt > LBase) and (LVmt < LBase + $10000000) then
        begin
          var LNamePtr: UInt64 := 0;
          { vmtClassName 오프셋: x64=-112, x86=-56 (System.pas). [VMT+오프셋]=PShortString ClassName }
{$IFDEF CPUX64}
          if ReadProcessMemory(GetCurrentProcess, Pointer(LVmt - 112), @LNamePtr, SizeOf(Pointer), LBytesIO) and (LBytesIO = SizeOf(Pointer)) and (LNamePtr > $10000) then
{$ELSE}
          if ReadProcessMemory(GetCurrentProcess, Pointer(NativeUInt(LVmt) - 56), @LNamePtr, SizeOf(Pointer), LBytesIO) and (LBytesIO = SizeOf(Pointer)) and (LNamePtr > $10000) then
{$ENDIF}
          begin
            AppendAnsi(' NamePtr=', LBuf, LPos); HexToAnsi(LNamePtr, {$IFDEF CPUX64}16{$ELSE}8{$ENDIF}, LBuf, LPos);
            var LNameBuf: array[0..127] of AnsiChar;
            FillChar(LNameBuf, SizeOf(LNameBuf), 0);
            if ReadProcessMemory(GetCurrentProcess, Pointer(LNamePtr), @LNameBuf, 128, LBytesIO) and (LBytesIO >= 2) then
            begin
              var LNameLen := Byte(LNameBuf[0]);
              if (LNameLen > 0) and (LNameLen < 128) then
              begin
                AppendAnsi(' Class=', LBuf, LPos);
                for var I := 1 to LNameLen do
                  if LPos < SizeOf(LBuf) - 1 then
                  begin
                    LBuf[LPos] := LNameBuf[I];
                    Inc(LPos);
                  end;
              end;
            end;
          end;
        end
        else
          AppendAnsi(' (VMT out-of-module)', LBuf, LPos);
      end;
    end;
  end;

  AppendAnsi(' TID=', LBuf, LPos); HexToAnsi(GetCurrentThreadId, 8, LBuf, LPos);

  { RSP 부근 raw memory scan — stack 위 32 qword 중 module range 안의 값 = 가능한 return address.
    주의: "RtlVirtualUnwind 가 짧게 끊긴 경우"는
    위의 CollectFrames(x64 leaf pop · x86 검증 스캔)가 해결한다 — 이 블록은
    그 워커마저 실패했을 때의 최후 증거로 남긴다. finalization 은 스택 자체가 이미 손상돼
    있을 수 있어 검증을 통과하는 프레임이 하나도 없을 수 있다. }
{$IFDEF CPUX64}
  if (ExceptionInfo.ContextRecord <> nil) then
  begin
    AppendAnsi(#13#10' RSP_SCAN:', LBuf, LPos);
    var LRsp: UInt64 := PContext(ExceptionInfo.ContextRecord)^.Rsp;
    var LScanBuf: array[0..31] of UInt64;
    FillChar(LScanBuf, SizeOf(LScanBuf), 0);
    if ReadProcessMemory(GetCurrentProcess, Pointer(LRsp), @LScanBuf, SizeOf(LScanBuf), LBytesIO) and (LBytesIO > 0) then
    begin
      for var I := 0 to 31 do
      begin
        if LPos > SizeOf(LBuf) - 24 then
          Break;

        if (LScanBuf[I] >= LBase) and (LScanBuf[I] < LBase + $10000000) then
        begin
          AppendAnsi(' ', LBuf, LPos);
          HexToAnsi(LScanBuf[I] - LBase, 8, LBuf, LPos);
        end;
      end;
    end;
  end;
{$ELSE}
  if (ExceptionInfo.ContextRecord <> nil) then
  begin
    AppendAnsi(#13#10' ESP_SCAN:', LBuf, LPos);
    var LEsp: NativeUInt := PContext(ExceptionInfo.ContextRecord)^.Esp;
    var LScanBuf: array[0..31] of DWORD;
    FillChar(LScanBuf, SizeOf(LScanBuf), 0);

    if ReadProcessMemory(GetCurrentProcess, Pointer(LEsp), @LScanBuf, SizeOf(LScanBuf), LBytesIO) and (LBytesIO > 0) then
    begin
      for var I := 0 to 31 do
      begin
        if LPos > SizeOf(LBuf) - 24 then
          Break;

        if (LScanBuf[I] >= LBase) and (LScanBuf[I] < LBase + $10000000) then
        begin
          AppendAnsi(' ', LBuf, LPos);
          HexToAnsi(LScanBuf[I] - LBase, 8, LBuf, LPos);
        end;
      end;
    end;
  end;
{$ENDIF}

  { Stack walk — raise 한 caller 찾기. RaiseException 안의 Context.
    주의: 수집은 System.StackWalk.CollectFrames 가 전담한다(무할당·rtl-only 라 이 경로의 제약을
    만족). 옛 인라인 워커는 x64 에서 RtlLookupFunctionEntry 가 nil 이면 멈춰 스택이 잘렸고
    (바로 아래 RSP_SCAN 이 그 절단을 메우려던 임시방편이다), x86 은 검증 없는 EBP 체인이라
    프레임 없는 함수에서 끊겼다. }
  if ExceptionInfo.ContextRecord <> nil then
  begin
    var LFrames: TStackWalkFrames;

    if CollectFrames(PContext(ExceptionInfo.ContextRecord), LFrames) then
    begin
      AppendAnsi(#13#10' STACK:', LBuf, LPos);

      var LMax := LFrames.Count;

      if LMax > 10 then
      begin
        LMax := 10;
      end;

      for var I := 0 to LMax - 1 do
      begin
        if LPos >= SizeOf(LBuf) - 60 then
        begin
          Break;
        end;

        var LFrameAddr := LFrames.Addrs[I];

        AppendAnsi(' ', LBuf, LPos);

        if (LFrameAddr >= LBase) and (LFrameAddr < LBase + $10000000) then
        begin
          HexToAnsi(LFrameAddr - LBase, 8, LBuf, LPos);
        end
        else
        begin
          HexToAnsi(LFrameAddr, {$IFDEF CPUX64}16{$ELSE}8{$ENDIF}, LBuf, LPos);
        end;

        { 스캔으로 주운 프레임은 추정 — 구별되게 표시한다. }
        if LFrames.Origins[I] = foScan then
        begin
          AppendAnsi('?', LBuf, LPos);
        end;
      end;
    end;
  end;

  AppendAnsi(#13#10, LBuf, LPos);

  { 파일 + DebugView 동시 출력 — kernel32 API only, RTL 무의존, finalization 안전 }
  if LPos < SizeOf(LBuf) then
    LBuf[LPos] := #0;

  OutputDebugStringA(@LBuf);
  WriteFile(LFile, LBuf, LPos, LWritten, nil);
  CloseHandle(LFile);
end;

class procedure TCrashReport.BeginShutdown;
var
  LDir: PWideChar;
  I: Integer;
begin
  FShuttingDown := True;

  { finalization first-chance VEH 활성화 — RTL try/except 보다 먼저 호출.
    EXCEPTION_CONTINUE_SEARCH 반환으로 RTL 정상 처리 유지. }
  if GFinalizationLogPath[0] = #0 then
  begin
    LDir := PWideChar(@GCrashMarkerPath);
    I := 0;
    while LDir[I] <> #0 do
    begin
      GFinalizationLogPath[I] := LDir[I];
      Inc(I);
    end;
    lstrcatW(@GFinalizationLogPath, '\crash_finalize.log');
    { 새 세션 — 기존 파일 truncate }
    var LFile := CreateFileW(@GFinalizationLogPath, GENERIC_WRITE, 0, nil, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
    if LFile <> INVALID_HANDLE_VALUE then
      CloseHandle(LFile);
  end;

  if GFinalizationVEHHandle = nil then
    GFinalizationVEHHandle := AddVectoredExceptionHandler(1, @FinalizationVEH);

  { RTL RaiseExceptObjProc 후킹 — ExceptObject 가 valid 한 시점의 ClassName/Message
    캡처. RTL 의 정확한 vmtClassName 사용 (VEH RPM 의 -112 추측 무관). }
end;

{$ENDIF}
class function TCrashReport.GetBreadcrumbsText: string;
var
  LBuf: TStringBuilder;
  LIdx, LCurrent: Integer;
  LNow: UInt64;
begin
  LBuf := TStringBuilder.Create;
  try
    LNow := GetTickCount64;
    LCurrent := GBreadcrumbIdx;

    for var I := 0 to BREADCRUMB_SIZE - 1 do
    begin
      LIdx := (LCurrent + I) and (BREADCRUMB_SIZE - 1);
      if GBreadcrumbs[LIdx][0] <> #0 then
        LBuf.AppendLine(Format('[-%dms] %s', [LNow - GBreadcrumbTicks[LIdx], BreadcrumbText(LIdx)]));
    end;

    Result := LBuf.ToString.TrimRight;
    if Result = '' then
      Result := '(no breadcrumbs)';
  finally
    LBuf.Free;
  end;
end;

{$IFDEF MSWINDOWS}
class function TCrashReport.GetLastVEHStackTrace(AFilterUserOnly: Boolean): string;
var
  LIdx: Integer;
  LLines: TStringBuilder;
  LFrames: PStackFrames;
  LResolved: string;
begin
  Result := '';

  { Delphi 예외 스택 우선 (WebView2 등 non-Delphi 예외에 영향받지 않음) }
  if GDelphiExceptValid then
  begin
    LFrames := @GDelphiExceptFrames;
    GDelphiExceptValid := False; { consumed }
  end
  else
  if GOsExceptValid then
    LFrames := @GOsExceptFrames
  else
  if InterlockedCompareExchange(GLastValid, 0, 0) <> 0 then
    { 호출 스레드의 threadvar 가 비었음 — 워커 스레드 등 다른 스레드에서 캡처된
      마지막 예외 스택으로 폴백한다 (전역 미러). }
    LFrames := @GLastFrames
  else
    Exit;

  var LModBase: UInt64 := UInt64(GetModuleHandle(nil));

  LLines := TStringBuilder.Create;
  try
    LIdx := 0;
    for var I := 0 to LFrames.Count - 1 do
    begin
      { EXE 이미지 밖 (DLL) 프레임 제외 }
      if (LFrames.Frames[I] < LModBase) or (LFrames.Frames[I] >= LModBase + $10000000) then
        Continue;

      LResolved := ResolveAddress(LFrames.Frames[I]);

      { VCL 메시지 루프 도달 시 중단 }
      if LResolved.Contains('ProcessMessage') or LResolved.Contains('HandleMessage') or LResolved.Contains('.Run ') then
        Break;

      { RTL/VCL/Winapi 프레임 제외 — 사용자 코드만 표시 }
      if AFilterUserOnly then
      begin
        if LResolved.StartsWith('System.') or
           LResolved.StartsWith('Vcl.') or
           LResolved.StartsWith('Winapi.') or
           LResolved.StartsWith('Data.') then
          Continue;
      end;

      { 추적할 수 없는 시스템 프레임은 AFilterUserOnly 와 무관하게 감춘다(ShowSystemFrames). }
      if (LIdx > 0) and not IsTraceableFrame(LResolved) then
        Continue;

      if LIdx > 0 then
        LLines.AppendLine;

      LLines.Append(Format(' [%2d] %s', [LIdx, LResolved]));
      Inc(LIdx);
    end;
    Result := LLines.ToString;
  finally
    LLines.Free;
  end;
end;

class function TCrashReport.StackTraceOf(E: Exception): string;
begin
  if not Assigned(E) then
  begin
    Exit('');
  end;

  Result := '';
  if (Result <> '') or not (E is EHeapException) then
  begin
    Exit;
  end;

  if GDelphiExceptObj <> Pointer(E) then
  begin
    Exit;
  end;

  { 문자열로 푸는 동안 다른 예외가 threadvar 를 덮어도 섞이지 않게 값으로 떠 온다. }
  var LFrames := GDelphiExceptFrames;

  { VEH 에서 잡은 스택은 OS 디스패처(ntdll·KERNELBASE)로 시작한다. 문자열화는 가장 안쪽
    프레임을 거르지 않으므로(오류 지점일 수 있어서) 그 머리를 여기서 떼어 낸다. }
  var LSkip := 0;
  while (LSkip < LFrames.Count) and
        not IsTraceableFrame(ResolveAddress(LFrames.Frames[LSkip] - 1)) do
  begin
    Inc(LSkip);
  end;

  for var I := LSkip to LFrames.Count - 1 do
  begin
    LFrames.Frames[I - LSkip] := LFrames.Frames[I];
  end;

  LFrames.Count := LFrames.Count - LSkip;
  Result := ExcGetStackInfoStringProc(@LFrames);
end;

{ ---- 설치 ---- }

type
  TExceptProcType = procedure(AExceptObj: TObject; AExceptAddr: Pointer);

var
  GPrevExceptProc: Pointer = nil;

{ FPC's ExceptProc also gets the frames; the report collects its own }
procedure EngineExceptProc(AExceptObj: TObject; AExceptAddr: CodePointer; AFrameCount: LongInt;
  AFrames: PCodePointer);
begin
  TCrashReport.ReportUnhandledException(AExceptObj, AExceptAddr);

  if GPrevExceptProc <> nil then
    TExceptProc(GPrevExceptProc)(AExceptObj, AExceptAddr, AFrameCount, AFrames);
end;

class procedure TCrashReport.InstallStage0;
var
  LStackGuarantee: ULONG;
begin
  if FInitialized then
    Exit;

  FStartTick := GetTickCount64;
  FLogDir := TAppInfo.Paths.Logs;
  if FLogDir = '' then
    FLogDir := ExtractFilePath(ParamStr(0));

  { Ring 1 MMF — 프로세스가 어떻게 죽어도 남는 증거 }
  if Assigned(GCrashOpenSessionProc) then
    GCrashOpenSessionProc();
  if Assigned(GCrashBreadcrumbProc) then
    GCrashBreadcrumbProc('CrashReport S0');

  { 크래시 마커 경로 사전 설정 }
  FillChar(GCrashMarkerPath, SizeOf(GCrashMarkerPath), 0);
  lstrcpynW(@GCrashMarkerPath, PWideChar(FLogDir), MAX_PATH);

  { Stack Overflow 대응 64KB 스택 예약 }
  LStackGuarantee := 65536;
  SetThreadStackGuarantee(LStackGuarantee);

  { 힙 손상 시 즉시 종료 }
  HeapSetInformation(0, 1, nil, 0);

  LoadAPIs;

  { 주의: VEH 는 여기(Stage0, SetUnhandledExceptionFilter 직전)에서 건다.
    필터는 Stage0 부터 걸리는데 VEH 가 Stage1 에 있으면 그 사이에 크래시가 날 때
    GVehContext 가 비어 있어 EffectiveContext 폴백이 불가하다. AddVectoredExceptionHandler
    는 심볼 초기화(TSymbolResolver.Initialize)와 무관하므로 여기서 걸어도 안전하다.
    함수 맨 위 FInitialized 가드가 중복 설치도 막는다(Stage0 은 1회만 실행). }
  AddVectoredExceptionHandler(1, @VEHCaptureContext);

  { 최소 SEH 필터 — 이 시점부터 Unhandled 예외에 대해 MMF + MiniDump + WER 보장 }
  SetUnhandledExceptionFilter(@CrashHandler);

  { 주의: 필터만으로는 모자란다 — Win64 RTL 은 Pascal 예외로 바뀐 하드웨어 예외에 필터를 부르지 않는다
    (ReportUnhandledException 참조). RTL 의 마지막 정류장도 함께 건다. 앞서 걸린 훅은 뒤이어 부른다. }
  { classic procvars: a procvar named alone is called, so copy its bits }
  var LPrevProc: TExceptProc := System.ExceptProc;
  Move(LPrevProc, GPrevExceptProc, SizeOf(Pointer));
  System.ExceptProc := EngineExceptProc;

  FInitialized := True;
end;

class procedure TCrashReport.InstallStage1;
begin
  if Assigned(GCrashBreadcrumbProc) then
    GCrashBreadcrumbProc('CrashReport S1');

  { PDB 우선 로드 (dbghelp invade=True → EXE + DLL 전체). UseDbgHelp=False 여도 여기서
    조건 분기하지 않는다 — TSymbolResolver.Initialize 자신이 Enabled(=FUseDbgHelp 와
    SetUseDbgHelp 로 동기화됨)를 보고 게이트한다(C1 수정 — 호출부 여러 곳에 게이트를
    복제하는 대신 System.SymbolResolver 쪽 한 곳에 둔다). }
  TSymbolResolver.Initialize;

  { 모듈별 .dbg 심볼은 사전 로드하지 않는다 — GetModuleSymbols 가 크래시
    시점(ResolveAddress 최초 호출)에 모듈 단위로 지연 로드·캐시한다. }

  { Exception 발생 시 자동 스택 트레이스 }
  InstallExceptionStackTrace;
end;

class procedure TCrashReport.InstallStage2;
begin
  if Assigned(GCrashBreadcrumbProc) then
    GCrashBreadcrumbProc('CrashReport S2');

  { ExceptProc 훅은 SCExceptionRouter가, Application.OnException 훅은 (VCL 앱이면)
    FBCrash.Vcl의 SCExceptionRouterVcl이 각각 담당. 순환 참조 회피를 위해 여기선
    호출하지 않고 dpr에서 명시적으로 TExceptionRouter.FullInstall(및 필요 시
    TExceptionRouterVcl.Install) 호출. }
end;

class procedure TCrashReport.Install;
begin
  { 기존 호출자 호환 — 3단계를 묶어서 실행.
    실제로는 S2의 Router 설치가 빠지지만, 레거시 경로에서는 이 설치가
    Application.Initialize 이후 호출된다고 가정하지 않으므로 안전한 기본값.
    신규 코드(DataChat.dpr)는 Stage0/1/2를 각각 호출할 것. }
  InstallStage0;
  InstallStage1;
  { Stage2는 Router 모듈에 위임. dpr에서 별도 호출. }
end;

{$ENDIF}
initialization
  // Install 이전에 SetState/RemoveState 가 호출돼도 안전하도록 유닛 로드 시점에 초기화한다.
  // (InstallStage0 에서만 초기화하면 Install 전 공개 API 사용 시 미초기화 CS 진입 UB)
  {$IFDEF MSWINDOWS}InitializeCriticalSection{$ELSE}InitCriticalSection{$ENDIF}(GStateLock);

  // GStateLock 은 의도적으로 finalization 에서 삭제하지 않는다 — SetUnhandledExceptionFilter/VEH
  // 크래시 핸들러(CollectAppState → EnterCriticalSection(GStateLock))는 프로세스 수명 내내(종료 단계
  // 포함) 발화할 수 있다. 삭제하면 finalization 이후 크래시 시 삭제된 CS 진입 UB 가 되므로,
  // OS 가 프로세스 종료 시 회수하는 일회성 누수를 택한다(크래시 핸들러 안전 우선).

{$IFDEF MSWINDOWS}
  TCrashReport.InitCache;
  TCrashReport.UseDbgHelp := True;
{$ENDIF}

finalization
{$IFDEF MSWINDOWS}
  TCrashReport.DoneCache;
{$ENDIF}

end.
