/// <summary>
///   Starts processes, communicates with them, kills whole trees and lists them.
///   Takes the place of the six copies of runners scattered across the repository.
/// </summary>
/// <remarks>
///   <para>The same contract holds on Linux. What differs there:</para>
///   <list type="bullet">
///     <item>The tree is a session (<c>setsid</c>). A daemon that left for a session of its own is not found once the process
///       that started it has ended. What <c>ShowWindow</c> starts uses our terminal and gets no session.</item>
///     <item><c>KillOnParentExit</c>: the whole tree stops if we end normally; if we are killed (<c>SIGKILL</c>), the kernel
///       stops only the direct child.</item>
///     <item>The exit code of a child ended by a signal is 128 + the signal number (137 for <c>SIGKILL</c>). On Windows it is
///       1.</item>
///     <item>A command line string is split by the quoting rules of Windows on both systems. No shell is involved.</item>
///     <item>Environment variables and process names are case-sensitive. <c>peOem</c> and <c>peAnsi</c> are the character set
///       of the locale.</item>
///   </list>
/// </remarks>
unit System.Process;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ENDIF}
  System.Generics.Collections;
{$ENDREGION}

const
  /// <summary>Exit code returned when the child could not be started.</summary>
  /// <remarks>
  ///   Warning: this value is not distinguished from a real exit code <c>0xFFFFFFFF</c>.
  ///   If you need to know whether starting failed, look at <c>TProcResult.SpawnFailed</c>.
  /// </remarks>
  PROC_SPAWN_FAILED = -1;

  /// <summary>Exit code returned when the time limit was exceeded and the tree was killed.</summary>
  PROC_TIMEOUT = -2;

  /// <summary>Exit code returned when the cancel query returned true and the tree was killed.</summary>
  PROC_CANCELLED = -3;

  /// <summary>Default limit (bytes) of the stdout/stderr buffer a session accumulates.</summary>
  PROC_DEFAULT_MAX_BUFFER = 16 * 1024 * 1024;

type
  /// <summary>Exception for session start failure, a session state unfit for the call, or failure to write the child's stdin.</summary>
  EProcessError = class(Exception);

  /// <summary>Code page used to turn the bytes the child emits into strings.</summary>
  TProcEncoding = (
    peAuto,
    peUtf8,
    peOem,
    peAnsi
  );

  /// <summary>Turns the encoding choice for talking with a child process into a display name.</summary>
  TProcEncodingHelper = record helper for TProcEncoding
    /// <summary>Returns <c>UTF-8</c>, <c>OEM</c>, <c>ANSI</c> for <c>peUtf8</c>, <c>peOem</c>, <c>peAnsi</c>, and <c>Auto</c> for other values.</summary>
    function ToString: string;
  end;

  /// <summary>Options for starting a child.</summary>
  TProcOptions = record
    /// <summary>Output decoding. Default <c>peAuto</c> (strict UTF-8 check, falling back to the OEM code page).</summary>
    Encoding: TProcEncoding;

    /// <summary>Environment variable list in <c>NAME=VALUE</c> form. By default overlays the current environment.</summary>
    Env: TArray<string>;

    /// <summary>Kills the child tree too when our process ends (default True).</summary>
    KillOnParentExit: Boolean;

    /// <summary>If True, the environment is completely replaced with <c>Env</c> only.</summary>
    ReplaceEnv: Boolean;

    /// <summary>If True, shows the child's window (for GUI targets). Default False: <c>CREATE_NO_WINDOW</c>.</summary>
    ShowWindow: Boolean;

    /// <summary>Time limit (ms). 0 means unlimited.</summary>
    TimeoutMs: Cardinal;

    /// <summary>Working directory. If empty, the current directory is inherited.</summary>
    WorkDir: string;

    /// <summary>Creates options filled with defaults.</summary>
    /// <returns><c>peAuto</c>, 30 seconds, no window, ends with the parent.</returns>
    class function Create: TProcOptions; static;

    /// <summary>Overrides one environment variable (replaces an existing one of the same name).</summary>
    /// <param name="AName">Variable name. Case-insensitive.</param>
    /// <param name="AValue">Value</param>
    procedure PutEnv(const AName, AValue: string);
  end;

  /// <summary>Result of <c>Exec</c>.</summary>
  TProcResult = record
    ElapsedMs: Integer;
    ExitCode: Integer;

    /// <summary>
    ///   True if the child could not be started at all.
    ///   Warning: <c>ExitCode = PROC_SPAWN_FAILED(-1)</c> alone is not distinguished from a real exit code
    ///   <c>0xFFFFFFFF</c>. To tell "no such program" from "program that ended with -1", look at this value.
    /// </summary>
    SpawnFailed: Boolean;

    StdErr: string;
    StdOut: string;
    TimedOut: Boolean;
  end;

  /// <summary>Result of <c>ExecRaw</c>: returns output bytes as they are, without decoding.</summary>
  TProcRawResult = record
    /// <summary>True if the cancel query returned true and the tree was killed.</summary>
    Cancelled: Boolean;
    ElapsedMs: Integer;
    ExitCode: Integer;
    /// <summary>Why starting failed. Empty string if started.</summary>
    SpawnError: string;
    SpawnFailed: Boolean;
    StdErr: TBytes;
    StdOut: TBytes;
    TimedOut: Boolean;
  end;

  /// <summary>Cancel query asked repeatedly while running. Returning True kills the tree.</summary>
  TProcCancelQuery = reference to function: Boolean;

  /// <summary>One chunk read from stderr. Called on the calling thread.</summary>
  TProcChunkProc = reference to procedure(const AChunk: TBytes);

  /// <summary>One process item in a listing.</summary>
  TProcInfo = record
    /// <summary>Executable file name (no path).</summary>
    Name: string;

    /// <summary>Full path. Warning: an empty string if it cannot be obtained for lack of rights (the item remains).</summary>
    Path: string;

    ParentPid: Cardinal;
    Pid: Cardinal;
    SessionId: Cardinal;
  end;

  /// <summary>One Job and its root process handle. Held to kill later what <c>Run</c> started.</summary>
  TProcJobEntry = record
    Job: THandle;
    Process: THandle;
  end;

  /// <summary>
  ///   Child process. As an instance it is a standard I/O session; through class methods it does plain run
  ///   (<c>Run</c>), captured run (<c>Exec</c>), listing and stopping.
  /// </summary>
  /// <remarks>
  ///   The session contract is <c>Start</c> → (repeat <c>WriteLine</c>/<c>ReadLine</c>) → <c>CloseInput</c> →
  ///   <c>WaitFor</c>.
  ///   Warning: <c>CloseInput</c> is part of the contract: many CLIs read stdin EOF as "done", so without it the child
  ///   never ends.
  ///   Warning: if <c>ReadLine</c> exceeds the time limit, the instance is discarded (<c>Broken</c>). If a late
  ///   response slips into the place of the next request's answer, every answer from then shifts by one, a fault that
  ///   silently gives wrong values and cannot be found.
  /// </remarks>
  TProcess = class
  strict private
    class var FJobLock: TCriticalSection;
    class var FJobs: TDictionary<Cardinal, TProcJobEntry>;
    class constructor Create;
    class destructor Destroy;
  private
    FBroken: Boolean;
    FCmdLine: string;
    FErrBuf: TBytes;
    FErrLen: Integer;
    FErrRead: THandle;
    FErrTrimmed: Boolean;
    FChildrenLeft: Boolean;
    FInJob: Boolean;
    FInWrite: THandle;
    FJob: THandle;
    FLineEvent: TEvent;
    FLines: TQueue<string>;
    FLock: TCriticalSection;
    FMaxBuffer: Integer;
    FOptions: TProcOptions;
    FOutBuf: TBytes;
    FOutEof: Boolean;
    FOutLen: Integer;
    FOutRead: THandle;

    // Warning: where ExtractLines last scanned. Rescanning from the start each time becomes O(n²) on a large chunk without
    //   newlines.
    FOutScan: Integer;
    FPid: Cardinal;
    FProcess: THandle;
    FReaderErr: TThread;
    FReaderOut: TThread;
    FStarted: Boolean;
    FThread: THandle;

    // Warning: stdin writes are guarded with a lock different from FLock. With the same one, while WriteFile is
    //   blocked on a full pipe the reader thread stops waiting for that lock in FeedOut, and then nobody empties the
    //   child's stdout, so they wait for each other forever.
    FWriteLock: TCriticalSection;
{$IFNDEF MSWINDOWS}
    { raised when this is freed: a process that left the tree may keep a pipe open for as long as it runs }
    FStopSignal: THandle;
{$ENDIF}
    procedure CloseInputForced;
    procedure ExtractLines;
    procedure FeedErr(const ABuf: TBytes; ACount: Integer);
    procedure FeedOut(const ABuf: TBytes; ACount: Integer);
    function  GetExitCode: Integer;
    function  GetRunning: Boolean;
    function  GetStdErrText: string;
    procedure ReaderDone(ALineMode: Boolean);
    class function Enumerate(APidFilter: Cardinal; const ANameFilter: string; AWithPath: Boolean): TArray<TProcInfo>; static;
    class function ExecCore(const ACmdLine: string; const AOptions: TProcOptions; const AInput: TBytes;
      const AIsCancelled: TProcCancelQuery; const AOnStdErr: TProcChunkProc): TProcRawResult; static;
    class function KillTreeByScan(APid: Cardinal): Boolean; static;
    class procedure RegisterJob(APid: Cardinal; AJob, AProcess: THandle); static;
    class procedure SweepJobs; static;
  public
    /// <summary>Prepares a session with default options. Does not start yet: call <c>Start</c>.</summary>
    /// <param name="AExe">Executable. Quoting is done on this side.</param>
    /// <param name="AArgs">Argument array. Warning: each argument is quoted by <c>CommandLineToArgvW</c> rules.</param>
    constructor Create(const AExe: string; const AArgs: array of string); overload;

    /// <summary>Prepares a session with the given options. Does not start yet.</summary>
    /// <param name="AExe">Executable</param>
    /// <param name="AArgs">Argument array</param>
    /// <param name="AOptions">Encoding, time limit, working directory, environment variables</param>
    constructor Create(const AExe: string; const AArgs: array of string; const AOptions: TProcOptions); overload;

    /// <summary>Prepares a session with an already assembled command line. Does not start yet.</summary>
    /// <param name="ACmdLine">Whole command line. Warning: quoting is the caller's responsibility (use
    /// <c>QuoteArg</c>).</param>
    /// <remarks>
    ///   A path for callers holding the whole command line (when a "run command" line is stored in settings).
    ///   Warning: do not wrap with <c>cmd.exe /c</c>: <c>cmd</c> strips the closing quote unless there are exactly two
    ///   quotes.
    /// </remarks>
    constructor CreateCmdLine(const ACmdLine: string); overload;

    /// <summary>Prepares a session with an already assembled command line and options.</summary>
    /// <param name="ACmdLine">Whole command line. Quoting is the caller's responsibility.</param>
    /// <param name="AOptions">Encoding, time limit, working directory, environment variables</param>
    constructor CreateCmdLine(const ACmdLine: string; const AOptions: TProcOptions); overload;

    /// <summary>If alive, kills the whole tree and cleans up pipes and reader threads.</summary>
    destructor Destroy; override;

    /// <summary>
    ///   Closes the child's standard input to signal EOF.
    ///   Warning: CLIs that read stdin EOF as "done" are common, so be sure to call it before waiting.
    /// </summary>
    procedure CloseInput;

    /// <summary>Discards the stderr collected so far.</summary>
    /// <remarks>
    ///   Warning: in a long-lived session like a resident worker, stderr piles up endlessly until the session
    ///   ends. Read and process it periodically with <c>StdErrText</c>, then empty it with this.
    ///   Even without emptying, it is cut from the front at <c>MaxBufferBytes</c>, so memory does not blow up.
    /// </remarks>
    procedure ClearStdErr;

    /// <summary>
    ///   Releases processes the child started (grandchildren). After that, <c>Terminate</c>, destruction and the end of
    ///   our process kill only the child.
    /// </summary>
    /// <remarks>Warning: if a grandchild inherited and holds the child's standard output, the destructor waits until
    /// that grandchild ends.</remarks>
    procedure LeaveChildren;

    /// <summary>
    ///   Takes the next line the reader thread collected. Waits up to the time limit if there is none.
    /// </summary>
    /// <param name="ALine">The line taken. Trailing CR/LF removed.</param>
    /// <param name="ATimeoutMs">Time limit (ms). 0 means the options' <c>TimeoutMs</c>.</param>
    /// <returns>True if a line was taken. False if the child finished output (EOF) or the time limit passed.</returns>
    /// <exception cref="EProcessError">Not yet <c>Start</c>ed, or an already discarded (<c>Broken</c>)
    /// instance</exception>
    /// <remarks>Warning: exceeding the time limit kills the tree and sets <c>Broken</c>. It cannot be used
    /// afterwards.</remarks>
    function  ReadLine(out ALine: string; ATimeoutMs: Cardinal = 0): Boolean;

    /// <summary>Creates pipes and starts the child. The reader thread starts draining output right away.</summary>
    /// <exception cref="EProcessError">The pipes could not be made or <c>CreateProcess</c> failed</exception>
    procedure Start;

    /// <summary>Forcibly kills the child and its grandchildren (Job Object).</summary>
    /// <remarks>Warning: if Job assignment failed, it falls back to <c>TerminateProcess</c>, which is in the
    /// log.</remarks>
    procedure Terminate;

    /// <summary>Waits for the child to end.</summary>
    /// <param name="ATimeoutMs">Time limit (ms). <c>INFINITE</c> means unlimited.</param>
    /// <returns>True if it ended within the time limit.</returns>
    function  WaitFor(ATimeoutMs: Cardinal = INFINITE): Boolean;

    /// <summary>Writes to the child's standard input as is (no line break added).</summary>
    /// <param name="AText">String to send</param>
    /// <exception cref="EProcessError">Before start, a discarded instance, or the write failed</exception>
    procedure Write(const AText: string);

    /// <summary>Writes one line to the child's standard input (adds <c>#10</c>).</summary>
    /// <param name="AText">Line to send</param>
    /// <exception cref="EProcessError">Before start, a discarded instance, or the write failed</exception>
    procedure WriteLine(const AText: string);

    /// <summary>
    ///   Starts the child and does not wait. Makes no pipes.
    /// </summary>
    /// <param name="AExe">Executable</param>
    /// <param name="AArgs">Argument array</param>
    /// <param name="AOptions">Options</param>
    /// <returns>PID of the child. 0 if it could not be started.</returns>
    /// <remarks>
    ///   Warning: the child goes into a Job: only then does <c>KillTree</c> work later.
    ///   With the default <c>KillOnParentExit=True</c>, the child dies when our process ends.
    ///   Set it to False when starting something that must survive on its own.
    ///   Warning: when no window is shown (<c>ShowWindow=False</c>), all standard I/O goes to <c>NUL</c>.
    /// </remarks>
    class function Run(const AExe: string; const AArgs: array of string; const AOptions: TProcOptions): Cardinal; overload; static;

    /// <summary>Starts a child with default options and does not wait.</summary>
    /// <param name="AExe">Executable</param>
    /// <param name="AArgs">Argument array</param>
    /// <returns>PID of the child. 0 if it could not be started.</returns>
    class function Run(const AExe: string; const AArgs: array of string): Cardinal; overload; static;

    /// <summary>Starts the child, waits until it ends and returns stdout/stderr collected separately.</summary>
    /// <param name="AExe">Executable</param>
    /// <param name="AArgs">Argument array</param>
    /// <param name="AOptions">Options</param>
    /// <returns>Exit code and output. <c>PROC_SPAWN_FAILED</c> if it could not start, <c>PROC_TIMEOUT</c> if the time
    /// limit passed.</returns>
    /// <remarks>Warning: the child's standard input is <c>NUL</c>: otherwise tools asking for credentials would wait
    /// forever.</remarks>
    class function Exec(const AExe: string; const AArgs: array of string; const AOptions: TProcOptions): TProcResult; overload; static;

    /// <summary>Captured run specifying only the time limit and working directory.</summary>
    /// <param name="AExe">Executable</param>
    /// <param name="AArgs">Argument array</param>
    /// <param name="ATimeoutMs">Time limit (ms). 0 means unlimited.</param>
    /// <param name="AWorkDir">Working directory</param>
    /// <returns>Exit code and output</returns>
    class function Exec(const AExe: string; const AArgs: array of string; ATimeoutMs: Cardinal = 30000; const AWorkDir: string = ''): TProcResult; overload; static;

    /// <summary>Captured run with an already assembled command line.</summary>
    /// <param name="ACmdLine">Whole command line. Warning: quoting is the caller's responsibility (use
    /// <c>QuoteArg</c>).</param>
    /// <param name="AOptions">Options</param>
    /// <returns>Exit code and output</returns>
    /// <remarks>Warning: do not wrap with <c>cmd.exe /c</c>: <c>cmd</c> strips the closing quote unless there are
    /// exactly two quotes. If you need shell features, name <c>cmd.exe</c> as the target.</remarks>
    class function ExecCmdLine(const ACmdLine: string; const AOptions: TProcOptions): TProcResult; static;

    /// <summary>Starts the child, waits until it ends and returns the output as raw bytes.</summary>
    /// <param name="AExe">Executable</param>
    /// <param name="AArgs">Argument array. Each is quoted by <c>CommandLineToArgvW</c> rules.</param>
    /// <param name="AOptions">Time limit, working directory, environment variables (<c>Encoding</c> is not used)</param>
    /// <param name="AInput">Bytes to send to the child's stdin. If empty, stdin is <c>NUL</c>.</param>
    /// <param name="AIsCancelled">Cancel query. No cancelling if nil.</param>
    /// <param name="AOnStdErr">Callback receiving stderr chunks as they are read. Not called if nil.</param>
    /// <returns>Exit code and byte output. <c>PROC_CANCELLED</c> on cancel, <c>PROC_TIMEOUT</c> on time limit.</returns>
    /// <remarks>
    ///   Warning: stdin is written by a separate thread: reading only after writing all would let the child stop
    ///   with stdout full and both block (the pipe buffer is 4KB).
    ///   Warning: <c>AIsCancelled</c> and <c>AOnStdErr</c> are called on the calling thread. To touch the
    ///   screen, the caller passes to the main thread.
    ///   Warning: output has no limit (<c>MaxBufferBytes</c> belongs to the session side): a large blob must be
    ///   received as is.
    /// </remarks>
    class function ExecRaw(const AExe: string; const AArgs: array of string; const AOptions: TProcOptions;
      const AInput: TBytes; const AIsCancelled: TProcCancelQuery = nil;
      const AOnStdErr: TProcChunkProc = nil): TProcRawResult; static;

    /// <summary>Finds one process by PID.</summary>
    /// <param name="APid">PID to find</param>
    /// <param name="AInfo">The item found</param>
    /// <returns>True if found</returns>
    class function Find(APid: Cardinal; out AInfo: TProcInfo): Boolean; static;

    /// <summary>Checks whether that PID is alive now.</summary>
    /// <param name="APid">PID to check</param>
    /// <returns>True if alive</returns>
    class function IsRunning(APid: Cardinal): Boolean; overload; static;

    /// <summary>Checks whether any process of that name is alive.</summary>
    /// <param name="AName">Executable name (e.g. <c>notepad.exe</c>). Case-insensitive.</param>
    /// <returns>True if there is any</returns>
    class function IsRunning(const AName: string): Boolean; overload; static;

    /// <summary>Forcibly kills only one process (grandchildren remain).</summary>
    /// <param name="APid">PID to kill</param>
    /// <returns>True if killed</returns>
    class function Kill(APid: Cardinal): Boolean; static;

    /// <summary>Kills the whole tree rooted at that PID.</summary>
    /// <param name="APid">Root PID</param>
    /// <returns>True if the root was killed</returns>
    /// <remarks>
    ///   What we started with <c>Run</c> is killed reliably at once through the Job.
    ///   Warning: other processes have no Job, so parent-child links are traced down from a snapshot: creation times are
    ///   compared to guard against PID reuse, but grandchildren appearing while tracing may be missed.
    /// </remarks>
    class function KillTree(APid: Cardinal): Boolean; static;

    /// <summary>Lists all processes alive now.</summary>
    /// <returns>PID, parent PID, name, path, session. Warning: items whose path could not be obtained for lack of rights
    /// are not left out (the path is an empty string).</returns>
    class function List: TArray<TProcInfo>; static;

    /// <summary>Lists processes alive now, filling only name, PID and parent PID.</summary>
    /// <returns>
    ///   PID, parent PID, name. Warning: <c>Path</c> is an empty string and <c>SessionId</c> is 0: not
    ///   because they could not be obtained but because they were not asked.
    /// </returns>
    /// <remarks>
    ///   Warning: why it is fast: <c>List</c> calls <c>OpenProcess</c> + <c>QueryFullProcessImageName</c> +
    ///   <c>ProcessIdToSessionId</c> for every item. Here those three are skipped and only values the snapshot
    ///   already carries are used: name, PID and parent PID are free.
    ///   Use it where matching the name is enough (checking whether it runs, killing by name, polling loops). Use
    ///   <c>List</c> if you need the path or session.
    ///   Warning: the item count is the same as <c>List</c>: items are not dropped even without rights.
    /// </remarks>
    class function ListBasic: TArray<TProcInfo>; static;

    /// <summary>Lists filtered by name.</summary>
    /// <param name="AName">Executable file name. Case-insensitive.</param>
    /// <returns>Items whose name matches</returns>
    class function ListByName(const AName: string): TArray<TProcInfo>; static;

    /// <summary>True if the instance was discarded for exceeding the time limit. It can no longer exchange data.</summary>
    property Broken: Boolean read FBroken;

    /// <summary>Child's exit code. <c>STILL_ACTIVE</c>($103) while still running.</summary>
    property ExitCode: Integer read GetExitCode;

    /// <summary>Limit (bytes) of the stdout/stderr buffer the session accumulates. 0 means unlimited.</summary>
    /// <remarks>
    ///   Warning: default <c>PROC_DEFAULT_MAX_BUFFER</c> (16MB). On overflow stderr drops the front and keeps the
    ///   recent, and stdout sends out what has accumulated cut as one line (some children never give a newline).
    ///   Either way it goes to the log.
    /// </remarks>
    property MaxBufferBytes: Integer read FMaxBuffer write FMaxBuffer;

    /// <summary>Child's PID. 0 if not started yet.</summary>
    property Pid: Cardinal read FPid;

    /// <summary>True if the child is still running.</summary>
    property Running: Boolean read GetRunning;

    /// <summary>Everything the child has written to stderr since the session started.</summary>
    property StdErrText: string read GetStdErrText;
  end;

{$IFNDEF MSWINDOWS}
  /// <summary>The open files a <c>TChildProcess</c> receives.</summary>
  TChildFiles = record
    /// <summary>Standard input. 0: <c>/dev/null</c>.</summary>
    StdIn: THandle;
    /// <summary>Standard output. 0: shares ours.</summary>
    StdOut: THandle;
    /// <summary>Standard error. 0: shares ours.</summary>
    StdErr: THandle;
    /// <summary>The file the child gets as number 3 (<c>CHILD_EXTRA_FILE</c>). 0: none.</summary>
    Extra: THandle;
  end;

  /// <summary>A child whose standard files the caller chooses and that can be waited for by its handle. Only on Linux.</summary>
  /// <remarks>
  ///   The child has a session of its own: Ctrl+C in the terminal does not reach it, and Destroy and <c>Kill</c> stop the
  ///   whole session.
  ///   It inherits no file but those of <c>TChildFiles</c> and cannot gain rights (<c>PR_SET_NO_NEW_PRIVS</c>).
  /// </remarks>
  TChildProcess = class
  strict private
    FJob: THandle;
    FPid: Cardinal;
    FProcess: THandle;
    function GetExitCode: Integer;
  public
    /// <summary>Starts the child. The files stay the caller's to close.</summary>
    /// <param name="ACmdLine">The whole command line. Quoting is up to the caller (<c>QuoteArg</c>).</param>
    /// <param name="AOptions">Working directory, environment variables, <c>KillOnParentExit</c>.</param>
    /// <param name="AFiles">The files the child receives.</param>
    /// <exception cref="EProcessError">It could not be started.</exception>
    constructor Create(const ACmdLine: string; const AOptions: TProcOptions; const AFiles: TChildFiles);
    /// <summary>Stops the whole session if it is alive.</summary>
    destructor Destroy; override;
    /// <summary>True once the child has ended.</summary>
    function  HasEnded: Boolean;
    /// <summary>Stops the whole session and waits for the child to end.</summary>
    procedure Kill;
    /// <summary>The exit code. <c>STILL_ACTIVE</c> ($103) while running, 128 + the signal number if a signal ended it.</summary>
    property ExitCode: Integer read GetExitCode;
    /// <summary>The pidfd. <c>poll</c> reports it readable once the child has ended.</summary>
    property Handle: THandle read FProcess;
    /// <summary>The PID of the child.</summary>
    property Pid: Cardinal read FPid;
  end;

const
  /// <summary>The number <c>TChildFiles.Extra</c> has in the child.</summary>
  CHILD_EXTRA_FILE = 3;
{$ENDIF}

/// <summary>
///   Quotes one command line argument by Windows <c>CommandLineToArgvW</c> rules.
///   (Backslash runs before a quote doubled plus <c>\"</c>, runs before the closing quote doubled)
/// </summary>
/// <param name="AArg">Argument to quote</param>
/// <returns>The original as is if no quoting is needed, otherwise wrapped in quotes</returns>
function QuoteArg(const AArg: string): string;

/// <summary>Assembles an executable and argument array into one command line (each piece quoted with <c>QuoteArg</c>).</summary>
/// <param name="AExe">Executable</param>
/// <param name="AArgs">Argument array</param>
/// <returns>The assembled command line</returns>
function BuildCmdLine(const AExe: string; const AArgs: array of string): string;

/// <summary>Finds an executable in PATH.</summary>
/// <param name="AName">Name to find (<c>.exe</c> added if there is no extension). A name containing a path is not
/// searched for, only checked for existence.</param>
/// <returns>Full path found. Empty string if none.</returns>
/// <remarks>
///   Search order is application folder → system folder → Windows folder → absolute path entries of <c>PATH</c>.
///   Warning: the current folder and relative PATH entries are not searched, so that an exe of the same name
///   lying in an opened folder is not picked up.
/// </remarks>
function FindInPath(const AName: string): string;

resourcestring
  SProcessCreateJobObjectFailed = 'CreateJobObject 실패(오류 %d) — 트리째 종료가 아니라 TerminateProcess 폴백으로 내려간다(손자가 남는다).';
  SProcessUpdateAttrHandleListFailed = 'UpdateProcThreadAttribute(HANDLE_LIST) 실패(오류 %d) — 상속 목록 없이 띄운다(핸들이 샐 수 있다).';
  SProcessInitAttrListFailed = 'InitializeProcThreadAttributeList 실패(오류 %d) — 상속 목록 없이 띄운다.';
  SProcessInitAttrListNoSize = 'InitializeProcThreadAttributeList 가 크기를 주지 않았다 — 상속 목록 없이 띄운다.';
  SProcessCreateProcessFailed = 'CreateProcess 실패: %s';
  SProcessAssignJobObjectFailed = 'AssignProcessToJobObject 실패(오류 %d, pid=%d) — 자식이 Job 밖에서 돈다. 중지는 TerminateProcess 폴백이라 손자가 남는다.';
  SProcessResumeThreadFailed = 'ResumeThread 실패: %s';
  SProcessResumeThreadRecover = '%s — 정지한 채 남지 않도록 자식(pid=%d)을 세운다.';
  SProcessOutputReadFailedRepeatedly = '자식 출력 읽기가 %d 번 잇따라 실패했습니다(오류 %d) — 읽기를 멈춥니다.';
  SProcessStdinLockTimeout = '표준 입력 자물쇠를 2초 안에 얻지 못했습니다(pid=%d) — 다른 스레드가 아직 쓰고 있습니다. 그대로 닫습니다: %s';
  SProcessOutputLineTooLong = '자식(pid=%d)이 개행 없이 %d 바이트를 뱉어 상한(%d)에 닿았습니다 — 그 자리에서 한 줄로 끊습니다.';
  SProcessStderrOverflowTruncated = '자식(pid=%d)의 stderr 가 상한(%d 바이트)을 넘어 앞쪽을 버립니다: %s';
  SProcessCreatePipeStdoutFailed = 'CreatePipe(stdout) 실패: %s';
  SProcessCreatePipeStderrFailed = 'CreatePipe(stderr) 실패: %s';
  SProcessOpenNulFailedStdin = 'NUL 장치를 열지 못했습니다(오류 %d) — 자식의 표준 입력을 막지 못합니다: %s';
  SProcessGetExitCodeFailed = 'GetExitCodeProcess 실패(오류 %d, pid=%d): %s';
  SProcessTimeoutKilledTree = '제한 시간 %d ms 를 넘겨 트리째 세웠습니다.';
  SProcessSnapshotFailed = 'CreateToolhelp32Snapshot 실패(오류 %d)';
  SProcessNotStartedRead = '아직 시작하지 않은 프로세스에서 읽으려 했습니다.';
  SProcessTimedOutRestart = '제한 시간을 넘겨 버린 프로세스입니다. 다시 띄우세요.';
  SProcessUnresponsiveKilled = '자식(pid=%d)이 %d ms 안에 응답하지 않아 트리째 세우고 버립니다: %s';
  SProcessOpenNulFailedConsole = 'NUL 장치를 열지 못했습니다(오류 %d) — 자식이 콘솔 표준입출력을 물려받습니다: %s';
  SProcessAlreadyStarted = '이미 시작한 프로세스입니다.';
  SProcessCreatePipeStdinFailed = 'CreatePipe(stdin) 실패: %s';
  SProcessNotStartedWrite = '아직 시작하지 않은 프로세스에 쓰려 했습니다.';
  SProcessStdinClosed = '표준 입력이 이미 닫혔습니다.';
  SProcessStdinWriteFailed = '표준 입력 쓰기 실패: %s';
  SProcessStdinWroteZeroBytes = '표준 입력에 한 바이트도 쓰이지 않았습니다.';

implementation

{$REGION 'uses'}
uses
{$IFDEF MSWINDOWS}
  Winapi.TlHelp32,
{$ELSE}
  BaseUnix,
  UnixType,
  Syscall,
  System.CommandLine,
  System.Internal.LinuxIo,
{$ENDIF}
  System.Log,
  System.Lang;
{$ENDREGION}

const
  LOG_TAG = 'Proc';

  { 자식의 표준 출력·오류 파이프 크기. 기본(4KB)이면 출력이 많은 자식(git diff, 컴파일러)이 버퍼를 채우고 멈춘 채
    읽는 쪽의 다음 확인(10ms)을 기다려, 초당 수백 KB 로 묶인다. }
  PIPE_BUFFER_SIZE = 1 shl 20;

{$IFDEF MSWINDOWS}
const
  // 주의: RTL(Winapi.Windows.pas, Studio 37.0)에 없다.
  //   ProcThreadAttributeValue(ProcThreadAttributeHandleList=2, Thread=F, Input=T, Additive=F)
  //   = 2 or PROC_THREAD_ATTRIBUTE_INPUT($20000).
  PROC_THREAD_ATTRIBUTE_HANDLE_LIST = $00020002;

  // 주의: RTL 에 없다. Vista 이상 — 다른 계정의 프로세스도 열려면 이 최소 권한을 쓴다.
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;

type
  // 주의: RTL 에 JOBOBJECT_BASIC_ACCOUNTING_INFORMATION 이 없다. ActiveProcesses 만 쓴다.
  TJobAccounting = record
    TotalUserTime: Int64;
    TotalKernelTime: Int64;
    ThisPeriodTotalUserTime: Int64;
    ThisPeriodTotalKernelTime: Int64;
    TotalPageFaultCount: DWORD;
    TotalProcesses: DWORD;
    ActiveProcesses: DWORD;
    TotalTerminatedProcesses: DWORD;
  end;

// RTL 에 셋 다 선언이 있다(Winapi.Windows.pas). 그중 <b>못 쓰는 것은 하나뿐이다</b>:
//   주의: UpdateProcThreadAttribute — lpReturnSize 를 `var` 로 받아 <b>NULL 을 넘길 방법이 없다</b>.
//     MSDN 은 이 인자를 "reserved and must be NULL" 이라고 못박고 있다.
//   Initialize…/Delete… 는 RTL 판으로 충분하다(반환형이 ByteBool 이지만 이 API 들이 돌려주는
//   BOOL 은 0/1 이라 낮은 바이트만 읽어도 결과가 같다). 셋을 한자리에서 읽히게 하려고
//   여기 함께 선언해 둘 뿐이다 — 이름을 달리해 RTL 선언과 섞이지 않게 한다.
function InitializeProcThreadAttributeListEx(lpAttributeList: Pointer; dwAttributeCount, dwFlags: DWORD;
  var lpSize: NativeUInt): BOOL; stdcall; external kernel32 name 'InitializeProcThreadAttributeList';

function UpdateProcThreadAttributeEx(lpAttributeList: Pointer; dwFlags: DWORD; Attribute: NativeUInt;
  lpValue: Pointer; cbSize: NativeUInt; lpPreviousValue: Pointer; lpReturnSize: Pointer): BOOL; stdcall;
  external kernel32 name 'UpdateProcThreadAttribute';

procedure DeleteProcThreadAttributeListEx(lpAttributeList: Pointer); stdcall;
  external kernel32 name 'DeleteProcThreadAttributeList';

// 주의: RTL 에 없다 — 열어서 확인했다. GetModuleFileNameEx 는 WOW64 에서 어긋나므로 이쪽을 쓴다.
function QueryFullProcessImageNameW(hProcess: THandle; dwFlags: DWORD; lpExeName: PWideChar;
  var lpdwSize: DWORD): BOOL; stdcall; external kernel32 name 'QueryFullProcessImageNameW';

{ names of variables: Path and PATH are one }
function SameEnvName(const AFirst, ASecond: string): Boolean;
begin
  Result := SameText(AFirst, ASecond);
end;
{$ELSE}
{$I System.Process.LinuxApi.inc}
{$ENDIF}

type
  TProcSpawn = record
    CmdLine: string;
    ErrorText: string;
    InJob: Boolean;
    Job: THandle;
    Options: TProcOptions;
    Pid: Cardinal;
    Process: THandle;
    Redirect: Boolean;
    StdErr: THandle;
    StdIn: THandle;
    StdOut: THandle;
    Thread: THandle;
{$IFNDEF MSWINDOWS}
    { TChildProcess: the descriptor for its number 3, and no rights but ours (no set-user-ID) }
    Extra: THandle;
    NoNewRights: Boolean;
{$ENDIF}
  end;

  TProcReader = class(TThread)
  private
    FLineMode: Boolean;
    FOwner: TProcess;
    FPipe: THandle;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TProcess; APipe: THandle; ALineMode: Boolean);
  end;

  /// <summary>자식 stdin 에 바이트를 다 쓰고 닫는다 — <c>ExecCore</c> 의 드레인 고리와 나란히 돈다.</summary>
  TProcInputWriter = class(TThread)
  private
{$IFNDEF MSWINDOWS}
    FStop: THandle;
{$ENDIF}
    FData: TBytes;
    FPipe: THandle;
  protected
    procedure Execute; override;
  public
    constructor Create(APipe: THandle; const AData: TBytes);

    /// <summary>
    ///   남은 쓰기를 그만두게 하고 스레드가 끝날 때까지 기다립니다. 파이프는 스레드가 닫습니다.
    /// </summary>
{$IFNDEF MSWINDOWS}
    destructor Destroy; override;
{$ENDIF}
    procedure StopAndWait;
  end;

function QuoteArg(const AArg: string): string;
begin
  // 인용이 필요 없는 경우(공백·따옴표·탭 없음, 빈 문자열 아님)는 원문 그대로
  if (AArg <> '') and (Pos(' ', AArg) = 0) and (Pos(#9, AArg) = 0) and (Pos('"', AArg) = 0) then
  begin
    Exit(AArg);
  end;

  // CommandLineToArgvW 규칙:
  //  - 따옴표 직전의 백슬래시 런은 2배로 늘리고 따옴표는 \" 로
  //  - 인용 종료 따옴표 직전의 백슬래시 런도 2배
  //  - 그 외 백슬래시는 그대로
  var LSB := TStringBuilder.Create;
  try
    LSB.Append('"');

    var LBackslashes := 0;
    for var I := 1 to Length(AArg) do
    begin
      var LCh := AArg[I];

      if LCh = '\' then
      begin
        Inc(LBackslashes);
      end
      else
      if LCh = '"' then
      begin
        LSB.Append('\', LBackslashes * 2 + 1);
        LSB.Append('"');
        LBackslashes := 0;
      end
      else
      begin
        if LBackslashes > 0 then
        begin
          LSB.Append('\', LBackslashes);
          LBackslashes := 0;
        end;

        LSB.Append(LCh);
      end;
    end;

    if LBackslashes > 0 then
    begin
      LSB.Append('\', LBackslashes * 2);
    end;

    LSB.Append('"');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function BuildCmdLine(const AExe: string; const AArgs: array of string): string;
begin
  Result := QuoteArg(AExe);
  for var LArg in AArgs do
  begin
    Result := Result + ' ' + QuoteArg(LArg);
  end;
end;

{$IFDEF MSWINDOWS}
{ ADir 안에 AFile 이 있으면 전체 경로. ADir 이 루트에서 시작하지 않으면(상대 PATH 항목) 보지 않는다. }
function WhichInDir(const ADir, AFile: string): string;
begin
  Result := '';
  var LDir := ADir.Trim.DeQuotedString('"').Trim;
  if (Length(LDir) = 2) and (LDir[2] = ':') then
  begin
    LDir := LDir + PathDelim;
  end;

  var LRooted := LDir.StartsWith('\\') or
    ((Length(LDir) >= 3) and (LDir[2] = ':') and CharInSet(LDir[3], ['\', '/']));
  if not LRooted then
  begin
    Exit;
  end;

  var LPath := IncludeTrailingPathDelimiter(LDir) + AFile;
  if FileExists(LPath) then
  begin
    Result := LPath;
  end;
end;

function FindInPath(const AName: string): string;
begin
  Result := '';
  if AName.Trim = '' then
  begin
    Exit;
  end;

  var LFile := AName;
  if ExtractFileExt(LFile) = '' then
  begin
    LFile := LFile + '.exe';
  end;

  // 경로를 적어 준 이름은 찾지 않고 그대로 확인만 한다.
  if (Pos('\', LFile) > 0) or (Pos('/', LFile) > 0) then
  begin
    LFile := ExpandFileName(LFile);
    if FileExists(LFile) then
    begin
      Result := LFile;
    end;

    Exit;
  end;

  // 주의: SearchPathW(nil, …) 를 쓰지 않는다 — 그 순서에는 <b>현재 폴더</b>가 끼어, 저장소나 내려받기 폴더를 열어 둔
  //   앱이 거기 놓인 git.exe·cmd.exe 를 찾아 돌렸다. 앱 폴더 → 시스템 폴더 → Windows 폴더 → PATH 의 절대 경로만 본다.
  var LBuf: array[0..MAX_PATH] of Char;
  var LDirs: TArray<string> := [ExtractFileDir(ParamStr(0))];

  var LLen := GetSystemDirectory(LBuf, Length(LBuf));
  if (LLen > 0) and (Integer(LLen) < Length(LBuf)) then
  begin
    LDirs := LDirs + [string(LBuf)];
  end;

  LLen := GetWindowsDirectory(LBuf, Length(LBuf));
  if (LLen > 0) and (Integer(LLen) < Length(LBuf)) then
  begin
    LDirs := LDirs + [string(LBuf)];
  end;

  LDirs := LDirs + GetEnvironmentVariable('PATH').Split([';'], TStringSplitOptions.ExcludeEmpty);

  for var LDir in LDirs do
  begin
    Result := WhichInDir(LDir, LFile);
    if Result <> '' then
    begin
      Exit;
    end;
  end;
end;

/// <summary>
///   바이트 시퀀스가 유효한 UTF-8 인지 엄격하게 검사합니다.
///   overlong 인코딩 · 서로게이트 범위 · 범위 초과 코드포인트를 모두 무효로 봅니다.
/// </summary>
{$ENDIF}

function IsValidUtf8(const ABytes: TBytes; AOffset, ASize: Integer): Boolean;
begin
  Result := True;

  var LEnd := AOffset + ASize;
  var I := AOffset;

  while I < LEnd do
  begin
    var LB0 := ABytes[I];

    if LB0 <= $7F then
    begin
      Inc(I);
      Continue;
    end;

    var LContCount: Integer;
    var LMin: Integer;

    if (LB0 and $E0) = $C0 then
    begin
      LContCount := 1;
      LMin := $80;
    end
    else
    if (LB0 and $F0) = $E0 then
    begin
      LContCount := 2;
      LMin := $800;
    end
    else
    if (LB0 and $F8) = $F0 then
    begin
      LContCount := 3;
      LMin := $10000;
    end
    else
    begin
      Exit(False);
    end;

    if I + LContCount >= LEnd then
    begin
      Exit(False);
    end;

    var LCodePoint := LB0 and ($FF shr (LContCount + 2));
    for var J := 1 to LContCount do
    begin
      var LB := ABytes[I + J];

      if (LB and $C0) <> $80 then
      begin
        Exit(False);
      end;

      LCodePoint := (LCodePoint shl 6) or (LB and $3F);
    end;

    if (LCodePoint < LMin) or (LCodePoint > $10FFFF) or ((LCodePoint >= $D800) and (LCodePoint <= $DFFF)) then
    begin
      Exit(False);
    end;

    I := I + LContCount + 1;
  end;
end;

/// <summary>지정한 코드페이지로 관용(lossy) 디코드합니다. 절대 예외를 내지 않습니다.</summary>
{$IFDEF MSWINDOWS}
function DecodeWithCodePage(ACodePage: Cardinal; const ABytes: TBytes; AOffset, ASize: Integer): string;
begin
  // 주의: 길이를 넘겨서 부른다 — PAnsiChar 를 널종료 문자열로 넘기면 중간의 #0 뒤가 통째로 잘린다.
  // 주의: TEncoding 을 쓰지 않는 이유: "유니코드 UTF-8 전역" 옵션이 켜진 시스템은 GetOEMCP=65001 이라
  //   TEncoding.GetEncoding(65001) 이 엄격 모드 TUTF8Encoding 을 돌려주고, 이미 UTF-8 이 아니라고
  //   판정된 바이트를 그것으로 디코드하면 EEncodingError 가 난다. MultiByteToWideChar(플래그 없음)는
  //   잘못된 바이트를 대체문자로 바꿀 뿐 실패하지 않는다.
  try
    var LWideLen := Winapi.Windows.MultiByteToWideChar(ACodePage, 0, PAnsiChar(@ABytes[AOffset]), ASize, nil, 0);
    if LWideLen <= 0 then
    begin
      RaiseLastOSError;
    end;

    SetLength(Result, LWideLen);
    Winapi.Windows.MultiByteToWideChar(ACodePage, 0, PAnsiChar(@ABytes[AOffset]), ASize, PWideChar(Result), LWideLen);
  except
    // 코드페이지 자체가 없는 극단적 상황 — 원문 보존을 위해 1:1 승격한다. 이 경로는 실패할 수 없다.
    SetLength(Result, ASize);
    for var I := 0 to ASize - 1 do
    begin
      Result[I + 1] := WideChar(ABytes[AOffset + I]);
    end;
  end;
end;

/// <summary>자식의 원시 출력 바이트를 문자열로 옮깁니다. 계약상 절대 예외를 내지 않습니다.</summary>
{$ENDIF}

function DecodeChildOutput(const ABytes: TBytes; AOffset, ASize: Integer; AEncoding: TProcEncoding): string;
begin
  if ASize <= 0 then
  begin
    Exit('');
  end;

  case AEncoding of
    peUtf8:
      begin
        Exit(DecodeWithCodePage(CP_UTF8, ABytes, AOffset, ASize));
      end;

    peOem:
      begin
        Exit(DecodeWithCodePage(GetOEMCP, ABytes, AOffset, ASize));
      end;

    peAnsi:
      begin
        Exit(DecodeWithCodePage(GetACP, ABytes, AOffset, ASize));
      end;
  end;

  // peAuto — UTF-8 로 엄격 검증해서 통과하면 UTF-8(git·node 등이 그렇다),
  // 아니면 cmd·레거시 콘솔 도구가 쓰는 시스템 OEM 코드페이지(한국어 Windows 는 CP949)로 폴백.
  if IsValidUtf8(ABytes, AOffset, ASize) then
  begin
    Result := DecodeWithCodePage(CP_UTF8, ABytes, AOffset, ASize);
  end
  else
  begin
    Result := DecodeWithCodePage(GetOEMCP, ABytes, AOffset, ASize);
  end;
end;

/// <summary>문자열을 자식 stdin 에 보낼 바이트로 옮깁니다.</summary>
function EncodeChildInput(const AText: string; AEncoding: TProcEncoding): TBytes;
begin
  var LCodePage: Cardinal := CP_UTF8;

  case AEncoding of
    peOem:
      begin
        LCodePage := GetOEMCP;
      end;

    peAnsi:
      begin
        LCodePage := GetACP;
      end;
  end;

  if AText = '' then
  begin
    Exit(nil);
  end;

{$IFNDEF MSWINDOWS}
  if LCodePage = CP_UTF8 then
  begin
    Exit(TEncoding.UTF8.GetBytes(AText));
  end;

  var LEncoding := autofree TEncoding.GetEncoding(LCodePage);
  Result := LEncoding.GetBytes(AText);
{$ELSE}
  var LLen := Winapi.Windows.WideCharToMultiByte(LCodePage, 0, PWideChar(AText), Length(AText), nil, 0, nil, nil);
  if LLen <= 0 then
  begin
    Exit(nil);
  end;

  SetLength(Result, LLen);
  Winapi.Windows.WideCharToMultiByte(LCodePage, 0, PWideChar(AText), Length(AText), PAnsiChar(@Result[0]), LLen, nil, nil);
{$ENDIF}
end;

function EnvNameOf(const AEntry: string): string;
begin
  // "=C:=C:\..." 처럼 '=' 로 시작하는 드라이브 변수가 있어서 두 번째 글자부터 찾는다.
  var LPos := 0;
  for var I := 2 to Length(AEntry) do
  begin
    if AEntry[I] = '=' then
    begin
      LPos := I;
      Break;
    end;
  end;

  if LPos = 0 then
  begin
    Exit(AEntry);
  end;

  Result := Copy(AEntry, 1, LPos - 1);
end;

{$IFDEF MSWINDOWS}
function CompareEnvEntry(AList: TStringList; AIndex1, AIndex2: Integer): Integer;
begin
  Result := CompareText(EnvNameOf(AList[AIndex1]), EnvNameOf(AList[AIndex2]));
end;

/// <summary>자식에게 줄 유니코드 환경 블록(이중 널 종료)을 만듭니다.</summary>
function BuildEnvBlock(const AEnv: TArray<string>; AReplace: Boolean): TArray<Char>;
begin
  var LList := TStringList.Create;
  try
    if not AReplace then
    begin
      var LCur := Winapi.Windows.GetEnvironmentStringsW;
      if LCur <> nil then
      begin
        try
          var LP := LCur;
          while LP^ <> #0 do
          begin
            var LEntry := string(LP);
            LList.Add(LEntry);
            Inc(LP, Length(LEntry) + 1);
          end;
        finally
          Winapi.Windows.FreeEnvironmentStringsW(LCur);
        end;
      end;
    end;

    for var LNew in AEnv do
    begin
      var LName := EnvNameOf(LNew);
      for var I := LList.Count - 1 downto 0 do
      begin
        if SameText(EnvNameOf(LList[I]), LName) then
        begin
          LList.Delete(I);
        end;
      end;

      LList.Add(LNew);
    end;

    // CreateProcess 는 이름순으로 정렬된 블록을 기대한다.
    LList.CustomSort(CompareEnvEntry);

    var LTotal := 1;
    for var I := 0 to LList.Count - 1 do
    begin
      Inc(LTotal, Length(LList[I]) + 1);
    end;

    SetLength(Result, LTotal);
    FillChar(Result[0], LTotal * SizeOf(Char), 0);

    var LPos := 0;
    for var I := 0 to LList.Count - 1 do
    begin
      var LEntry := LList[I];
      if LEntry <> '' then
      begin
        Move(PChar(LEntry)^, Result[LPos], Length(LEntry) * SizeOf(Char));
      end;

      Inc(LPos, Length(LEntry) + 1);
    end;
  finally
    LList.Free;
  end;
end;

/// <summary>자식 stdin 으로 줄 NUL 장치를 엽니다.</summary>
/// <remarks>
///   주의: 무효 핸들(0)로 두면 자식이 <b>콘솔 입력을 물려받아</b>, 자격 증명을 묻는 도구(git 등)가
///   영원히 기다린다.
/// </remarks>
function OpenNulDevice: THandle;
begin
  var LSA := Default(TSecurityAttributes);
  LSA.nLength := SizeOf(LSA);
  LSA.bInheritHandle := True;

  Result := CreateFileW('NUL', GENERIC_READ or GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE,
    @LSA, OPEN_EXISTING, 0, 0);

  if Result = INVALID_HANDLE_VALUE then
  begin
    Result := 0;
  end;
end;

procedure CloseIfOpen(var AHandle: THandle);
begin
  if (AHandle <> 0) and (AHandle <> INVALID_HANDLE_VALUE) then
  begin
    CloseHandle(AHandle);
  end;

  AHandle := 0;
end;

/// <summary>
///   자식을 만들어 Job 에 넣고 재개합니다.
///   주의: 순서(CREATE_SUSPENDED → Assign → Resume)를 지켜야 그 사이에 자식이 띄운 손자가 빠져나가지 않습니다.
/// </summary>
{ the end of the pipe that stays ours: the child does not inherit it }
procedure KeepPipeEnd(AHandle: THandle);
begin
  SetHandleInformation(AHandle, HANDLE_FLAG_INHERIT, 0);
end;

{ lets go of the process handle and of its tree (job) }
procedure CloseTree(var AProcess, AJob: THandle);
begin
  CloseIfOpen(AProcess);
  CloseIfOpen(AJob);
end;

function SpawnProcess(var ASpawn: TProcSpawn): Boolean;
begin
  Result := False;
  ASpawn.ErrorText := '';
  ASpawn.InJob := False;
  ASpawn.Job := 0;
  ASpawn.Pid := 0;
  ASpawn.Process := 0;
  ASpawn.Thread := 0;

  var LJob := CreateJobObject(nil, nil);
  if LJob <> 0 then
  begin
    var LLimit: JOBOBJECT_EXTENDED_LIMIT_INFORMATION;
    ZeroMemory(@LLimit, SizeOf(LLimit));

    if ASpawn.Options.KillOnParentExit then
    begin
      LLimit.BasicLimitInformation.LimitFlags := JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    end;

    SetInformationJobObject(LJob, JobObjectExtendedLimitInformation, @LLimit, SizeOf(LLimit));
  end
  else
  begin
    TLog.Instance.Warn(SRes(@SProcessCreateJobObjectFailed, [GetLastError]), LOG_TAG);
  end;

  var LEnvBlock: TArray<Char> := nil;
  var LEnvPtr: Pointer := nil;
  if (Length(ASpawn.Options.Env) > 0) or ASpawn.Options.ReplaceEnv then
  begin
    LEnvBlock := BuildEnvBlock(ASpawn.Options.Env, ASpawn.Options.ReplaceEnv);
    LEnvPtr := @LEnvBlock[0];
  end;

  var LFlags: DWORD := CREATE_SUSPENDED;
  if not ASpawn.Options.ShowWindow then
  begin
    LFlags := LFlags or CREATE_NO_WINDOW;
  end;

  if LEnvPtr <> nil then
  begin
    LFlags := LFlags or CREATE_UNICODE_ENVIRONMENT;
  end;

  var LSIEx: TStartupInfoExW;
  ZeroMemory(@LSIEx, SizeOf(LSIEx));
  LSIEx.StartupInfo.cb := SizeOf(TStartupInfoW);
  LSIEx.StartupInfo.dwFlags := STARTF_USESHOWWINDOW;

  if ASpawn.Options.ShowWindow then
  begin
    LSIEx.StartupInfo.wShowWindow := SW_SHOWNORMAL;
  end
  else
  begin
    LSIEx.StartupInfo.wShowWindow := SW_HIDE;
  end;

  var LHandles: TArray<THandle> := nil;
  if ASpawn.Redirect then
  begin
    LSIEx.StartupInfo.dwFlags := LSIEx.StartupInfo.dwFlags or STARTF_USESTDHANDLES;
    LSIEx.StartupInfo.hStdInput := ASpawn.StdIn;
    LSIEx.StartupInfo.hStdOutput := ASpawn.StdOut;
    LSIEx.StartupInfo.hStdError := ASpawn.StdErr;

    var LStdSet: TArray<THandle> := [ASpawn.StdIn, ASpawn.StdOut, ASpawn.StdErr];
    for var LH in LStdSet do
    begin
      if (LH = 0) or (LH = INVALID_HANDLE_VALUE) then
      begin
        Continue;
      end;

      var LDup := False;
      for var LKnown in LHandles do
      begin
        if LKnown = LH then
        begin
          LDup := True;
          Break;
        end;
      end;

      if not LDup then
      begin
        LHandles := LHandles + [LH];
      end;
    end;
  end;

  // 주의: 상속 목록을 명시한다 — bInheritHandles=True 만으로는 다른 스레드가 그 순간 연
  //   소켓·파일까지 자식에게 새어 나간다. 실패하면 전체 상속으로 물러나되
  //   조용히 넘어가지 않는다.
  var LAttr: Pointer := nil;
  if Length(LHandles) > 0 then
  begin
    var LAttrSize: NativeUInt := 0;
    // 첫 호출은 반드시 실패하고 필요한 크기만 돌려준다(ERROR_INSUFFICIENT_BUFFER).
    InitializeProcThreadAttributeListEx(nil, 1, 0, LAttrSize);

    if LAttrSize > 0 then
    begin
      LAttr := AllocMem(NativeInt(LAttrSize));

      if InitializeProcThreadAttributeListEx(LAttr, 1, 0, LAttrSize) then
      begin
        if UpdateProcThreadAttributeEx(LAttr, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST, @LHandles[0],
             NativeUInt(Length(LHandles) * SizeOf(THandle)), nil, nil) then
        begin
          LSIEx.lpAttributeList := LAttr;
          LSIEx.StartupInfo.cb := SizeOf(LSIEx);
          LFlags := LFlags or EXTENDED_STARTUPINFO_PRESENT;
        end
        else
        begin
          TLog.Instance.Warn(SRes(@SProcessUpdateAttrHandleListFailed, [GetLastError]), LOG_TAG);
          DeleteProcThreadAttributeListEx(LAttr);
          FreeMem(LAttr);
          LAttr := nil;
        end;
      end
      else
      begin
        TLog.Instance.Warn(SRes(@SProcessInitAttrListFailed, [GetLastError]), LOG_TAG);
        FreeMem(LAttr);
        LAttr := nil;
      end;
    end
    else
    begin
      TLog.Instance.Warn(SRes(@SProcessInitAttrListNoSize), LOG_TAG);
    end;
  end;

  // 주의: CreateProcess 는 명령행 버퍼를 고쳐 쓴다 — 참조를 공유한 문자열을 그대로 넘기면 남의 문자열이 바뀐다.
  var LCmd := ASpawn.CmdLine;
  UniqueString(LCmd);

  var LDir: PWideChar := nil;
  if ASpawn.Options.WorkDir <> '' then
  begin
    LDir := PWideChar(ASpawn.Options.WorkDir);
  end;

  var LPI: TProcessInformation;
  ZeroMemory(@LPI, SizeOf(LPI));

  var LOk := CreateProcessW(nil, PWideChar(LCmd), nil, nil, ASpawn.Redirect, LFlags, LEnvPtr, LDir,
    LSIEx.StartupInfo, LPI);
  var LSpawnError := GetLastError;

  if LAttr <> nil then
  begin
    DeleteProcThreadAttributeListEx(LAttr);
    FreeMem(LAttr);
  end;

  if not LOk then
  begin
    ASpawn.ErrorText := SRes(@SProcessCreateProcessFailed, [SysErrorMessage(LSpawnError)]);
    CloseIfOpen(LJob);
    Exit;
  end;

  if LJob <> 0 then
  begin
    if AssignProcessToJobObject(LJob, LPI.hProcess) then
    begin
      ASpawn.InJob := True;
    end
    else
    begin
      // 주의: 삼키지 않는다 — 부모가 breakaway 제한 job 안이면 자식은 job 밖에서 돈다.
      //   그때는 종료가 TerminateProcess 폴백이 되어 손자가 남는다. 「트리째 죽는 줄 알았는데
      //   아니었다」가 가장 나쁘므로 반드시 드러낸다.
      TLog.Instance.Warn(SRes(@SProcessAssignJobObjectFailed, [GetLastError, LPI.dwProcessId]), LOG_TAG);
    end;
  end;

  // 주의: 반환값을 봐야 한다 — 재개에 실패하면 자식이 CREATE_SUSPENDED 그대로 <b>정지한 채</b> 남아
  //   「출력이 안 온다」로만 보인다. 원인을 찾을 단서가 아무 데도 없다.
  if ResumeThread(LPI.hThread) = DWORD(-1) then
  begin
    ASpawn.ErrorText := SRes(@SProcessResumeThreadFailed, [SysErrorMessage(GetLastError)]);
    TLog.Instance.Warn(SRes(@SProcessResumeThreadRecover, [ASpawn.ErrorText, LPI.dwProcessId]), LOG_TAG);

    TerminateProcess(LPI.hProcess, 1);
    CloseHandle(LPI.hThread);
    CloseHandle(LPI.hProcess);
    CloseIfOpen(LJob);
    ASpawn.InJob := False;
    Exit;
  end;

  ASpawn.Job := LJob;
  ASpawn.Pid := LPI.dwProcessId;
  ASpawn.Process := LPI.hProcess;
  ASpawn.Thread := LPI.hThread;
  Result := True;
end;

/// <summary>띄운 자식을 트리째 세웁니다. Job 에 들지 못했으면 뿌리만 세웁니다(손자가 남습니다).</summary>
procedure KillSpawnTree(const ASpawn: TProcSpawn);
begin
  if ASpawn.InJob then
  begin
    TerminateJobObject(ASpawn.Job, 1);
  end
  else
  begin
    TerminateProcess(ASpawn.Process, 1);
  end;
end;

/// <summary>파이프에 고인 것을 한 번 읽어 <c>AStream</c> 뒤에 붙이고, 읽은 바이트 수를 돌려줍니다.</summary>
/// <remarks>
///   주의: 고인 것이 없으면 읽지 않는다(Peek 먼저) — 곧장 ReadFile 하면 여기서 막혀 다른 파이프를 비우지 못한다.
///   주의: 0바이트 읽기는 일시적이다 — 파이프가 열려 있는 한 EOF 로 보지 않는다. EOF 는 ERROR_BROKEN_PIPE 뿐.
/// </remarks>
function DrainPipeOnce(APipe: THandle; var AOpen: Boolean; const ABuf: TBytes; AStream: TStream): Integer;
begin
  Result := 0;

  var LAvail: DWORD := 0;

  if not PeekNamedPipe(APipe, nil, 0, nil, @LAvail, nil) then
  begin
    AOpen := False;

    Exit;
  end;

  if LAvail = 0 then
  begin
    Exit;
  end;

  var LBytesRead: DWORD := 0;

  if ReadFile(APipe, ABuf[0], DWORD(Length(ABuf)), LBytesRead, nil) then
  begin
    if LBytesRead > 0 then
    begin
      AStream.Write(ABuf[0], LBytesRead);
      Result := Integer(LBytesRead);
    end;
  end
  else
  if GetLastError = ERROR_BROKEN_PIPE then
  begin
    AOpen := False;
  end;
end;

/// <summary>로그에 남길 명령 이름 — 실행 파일 이름과 첫 인자(하위 명령)만.</summary>
/// <remarks>
///   주의: 명령줄 전체를 남기지 않는다 — 원격 URL 에 박힌 토큰·커밋 메시지·경로가 인자로 온다.
///   인용 규칙을 끝까지 풀 필요는 없다 — 따옴표로 감싼 조각 하나를 한 토막으로 보면 충분하다.
/// </remarks>
{$ELSE}
{$I System.Process.Linux.inc}
{$ENDIF}

function CmdLineLogLabel(const ACmdLine: string): string;
begin
  var LTokens: TArray<string> := nil;
  var LPos := 1;
  var LLen := Length(ACmdLine);

  while (LPos <= LLen) and (Length(LTokens) < 2) do
  begin
    while (LPos <= LLen) and CharInSet(ACmdLine[LPos], [' ', #9]) do
    begin
      Inc(LPos);
    end;

    if LPos > LLen then
    begin
      Break;
    end;

    var LStart := LPos;

    if ACmdLine[LPos] = '"' then
    begin
      Inc(LPos);

      while (LPos <= LLen) and (ACmdLine[LPos] <> '"') do
      begin
        Inc(LPos);
      end;

      LTokens := LTokens + [Copy(ACmdLine, LStart + 1, LPos - LStart - 1)];
      Inc(LPos);
    end
    else
    begin
      while (LPos <= LLen) and not CharInSet(ACmdLine[LPos], [' ', #9]) do
      begin
        Inc(LPos);
      end;

      LTokens := LTokens + [Copy(ACmdLine, LStart, LPos - LStart)];
    end;
  end;

  if Length(LTokens) = 0 then
  begin
    Exit('');
  end;

  Result := ExtractFileName(LTokens[0]);

  if Length(LTokens) > 1 then
  begin
    Result := Result + ' ' + LTokens[1];
  end;
end;

/// <summary>APid 가 AParentPid 보다 늦게 만들어졌는지 봅니다(PID 재사용 방어).</summary>
{$IFDEF MSWINDOWS}
function IsCreatedAfter(APid, AParentPid: Cardinal): Boolean;

  function CreationOf(ATarget: Cardinal; out ATime: Int64): Boolean;
  begin
    Result := False;
    ATime := 0;

    var LHandle := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, ATarget);
    if LHandle = 0 then
    begin
      Exit;
    end;

    try
      var LCreate: TFileTime;
      var LExit: TFileTime;
      var LKernel: TFileTime;
      var LUser: TFileTime;

      if GetProcessTimes(LHandle, LCreate, LExit, LKernel, LUser) then
      begin
        ATime := Int64(LCreate.dwHighDateTime) shl 32 or LCreate.dwLowDateTime;
        Result := True;
      end;
    finally
      CloseHandle(LHandle);
    end;
  end;

begin
  var LChildTime: Int64;
  var LParentTime: Int64;

  // 권한이 없어 시각을 못 얻으면 부모-자식 관계를 믿는다 — 놓치는 쪽이 더 나쁘다.
  if not CreationOf(APid, LChildTime) then
  begin
    Exit(True);
  end;

  if not CreationOf(AParentPid, LParentTime) then
  begin
    Exit(True);
  end;

  Result := LChildTime >= LParentTime;
end;

/// <summary>그 Job 안에 아직 도는 프로세스가 있는지 봅니다.</summary>
/// <remarks>
///   주의: 텅 빈 Job 에도 <c>TerminateJobObject</c> 는 <b>성공</b>한다 — 그 반환값을 그대로 믿으면
///   「트리째 죽였다」가 거짓말이 된다.
/// </remarks>
function JobHasActiveProcess(AJob: THandle): Boolean;
begin
  if AJob = 0 then
  begin
    Exit(False);
  end;

  var LAcc: TJobAccounting;
  ZeroMemory(@LAcc, SizeOf(LAcc));

  if not QueryInformationJobObject(AJob, JobObjectBasicAccountingInformation, @LAcc, SizeOf(LAcc), nil) then
  begin
    // 물어보지 못하면 「있다」로 본다 — 놓치는 쪽이 더 나쁘다.
    Exit(True);
  end;

  Result := LAcc.ActiveProcesses > 0;
end;

/// <summary>그 PID 가 지금 살아 있는지 봅니다(전 프로세스 열거 없이).</summary>
/// <remarks>
///   주의: 스냅샷 열거는 호출당 40~50ms 가 든다 — 폴링 루프에 쓰면 그대로 드러난다.
///   여기서는 <c>OpenProcess</c> 하나로 끝낸다(0ms).
/// </remarks>
function PidIsAlive(APid: Cardinal): Boolean;
begin
  if APid = 0 then
  begin
    Exit(False);
  end;

  var LHandle := OpenProcess(SYNCHRONIZE or PROCESS_QUERY_LIMITED_INFORMATION, False, APid);
  if LHandle = 0 then
  begin
    // 권한이 없어 못 여는 것과 아예 없는 것은 다르다 — 거부는 「있다」는 뜻이다.
    Exit(GetLastError = ERROR_ACCESS_DENIED);
  end;

  try
    // 주의: GetExitCodeProcess + STILL_ACTIVE 비교는 쓰지 않는다 — 종료 코드 259 로 끝난
    //   프로세스가 영영 「돌고 있다」로 보인다.
    Result := WaitForSingleObject(LHandle, 0) = WAIT_TIMEOUT;
  finally
    CloseHandle(LHandle);
  end;
end;
{$ENDIF}

{$REGION 'TProcEncodingHelper'}
function TProcEncodingHelper.ToString: string;
begin
  case Self of
    peUtf8:
      begin
        Result := 'UTF-8';
      end;

    peOem:
      begin
        Result := 'OEM';
      end;

    peAnsi:
      begin
        Result := 'ANSI';
      end;
  else
    Result := 'Auto';
  end;
end;
{$ENDREGION}

{$REGION 'TProcOptions'}
class function TProcOptions.Create: TProcOptions;
begin
  Result := Default(TProcOptions);
  Result.Encoding := peAuto;
  Result.KillOnParentExit := True;
  Result.TimeoutMs := 30000;
end;

procedure TProcOptions.PutEnv(const AName, AValue: string);
begin
  for var I := 0 to High(Env) do
  begin
    if SameEnvName(EnvNameOf(Env[I]), AName) then
    begin
      Env[I] := AName + '=' + AValue;
      Exit;
    end;
  end;

  Env := Env + [AName + '=' + AValue];
end;
{$ENDREGION}

{$REGION 'TProcReader'}
constructor TProcReader.Create(AOwner: TProcess; APipe: THandle; ALineMode: Boolean);
begin
  inherited Create(True);
  FOwner := AOwner;
  FPipe := APipe;
  FLineMode := ALineMode;
  FreeOnTerminate := False;
end;

procedure TProcReader.Execute;
begin
  var LBuf: TBytes;
  SetLength(LBuf, 8192);

  var LFails := 0;

  try
    while not Terminated do
    begin
      var LRead: DWORD := 0;

      if not ReadFile(FPipe, LBuf[0], DWORD(Length(LBuf)), LRead, {$IFDEF MSWINDOWS}nil{$ELSE}FOwner.FStopSignal{$ENDIF}) then
      begin
        var LErr := GetLastError;

        // 주의: EOF 는 ERROR_BROKEN_PIPE 뿐이다. 어떤 실패든 Break 하면 일시적인 오류에서
        //   자식의 남은 출력을 통째로 버린다(Exec 쪽에는 이 구분이 이미 있었다).
        if (LErr = ERROR_BROKEN_PIPE) or (LErr = ERROR_INVALID_HANDLE) or (LErr = ERROR_HANDLE_EOF) then
        begin
          Break;
        end;

        Inc(LFails);
        if LFails >= 50 then
        begin
          TLog.Instance.Warn(SRes(@SProcessOutputReadFailedRepeatedly, [LFails, LErr]), LOG_TAG);
          Break;
        end;

        Sleep(5);
        Continue;
      end;

      LFails := 0;

      if LRead = 0 then
      begin
        // 주의: 0바이트는 EOF 가 아니다 — 파이프가 살아 있는 한 계속 읽는다.
        Sleep(1);
        Continue;
      end;

      if FLineMode then
      begin
        FOwner.FeedOut(LBuf, Integer(LRead));
      end
      else
      begin
        FOwner.FeedErr(LBuf, Integer(LRead));
      end;
    end;
  finally
    FOwner.ReaderDone(FLineMode);
  end;
end;
{$ENDREGION}

{$REGION 'TProcInputWriter'}
constructor TProcInputWriter.Create(APipe: THandle; const AData: TBytes);
begin
  FPipe := APipe;
  FData := AData;
{$IFNDEF MSWINDOWS}
  FStop := MakeSignal;
{$ENDIF}
  FreeOnTerminate := False;

  inherited Create(False);
end;

procedure TProcInputWriter.Execute;
begin
  var LPos := 0;

  while (LPos < Length(FData)) and not Terminated do
  begin
    var LChunk := Length(FData) - LPos;

    if LChunk > 65536 then
    begin
      LChunk := 65536;
    end;

    var LWritten: DWORD := 0;

    // 실패는 자식이 먼저 끝났거나, 세웠거나, StopAndWait 가 쓰기를 취소한 것이다 — 더 쓸 곳이 없다.
    if not WriteFile(FPipe, FData[LPos], DWORD(LChunk), LWritten, {$IFDEF MSWINDOWS}nil{$ELSE}FStop{$ENDIF}) then
    begin
      Break;
    end;

    Inc(LPos, Integer(LWritten));
  end;

  // 주의: 닫아야 자식이 EOF 를 본다 — hash-object --stdin·commit -F - 는 EOF 를 「끝」으로 읽는다.
  CloseIfOpen(FPipe);
end;

{$IFNDEF MSWINDOWS}
destructor TProcInputWriter.Destroy;
begin
  inherited;
  CloseIfOpen(FStop);
end;
{$ENDIF}

procedure TProcInputWriter.StopAndWait;
begin
  Terminate;

{$IFDEF MSWINDOWS}
  // 주의: 막힌 WriteFile 은 Terminated 를 보지 못한다 — 자식이 끝났어도 손자가 stdin 을 물려받아 읽지 않으면
  //   파이프가 가득 찬 채 영영 막힌다. 동기 I/O 를 푸는 길은 CancelSynchronousIo 다.
  //   주의: 핸들을 이쪽에서 CloseHandle 하지 않는다 — 쓰기 스레드가 그 값으로 WriteFile 에 들어가는 순간과 겹치면
  //   닫힌(또는 다른 것으로 재사용된) 핸들에 쓰게 된다. 닫기는 쓰기 스레드 한 곳에서만 한다.
  //   취소가 WriteFile 에 들어가기 직전에 빗나갈 수 있어 끝날 때까지 되풀이한다.
  while WaitForSingleObject(Handle, 50) = WAIT_TIMEOUT do
  begin
    CancelSynchronousIo(Handle);
  end;
{$ELSE}
  { a write that waits for room is woken }
  RaiseSignal(FStop);
{$ENDIF}
  WaitFor;
end;
{$ENDREGION}

{$REGION 'TProcess'}
class constructor TProcess.Create;
begin
  FJobLock := TCriticalSection.Create;
  FJobs := TDictionary<Cardinal, TProcJobEntry>.Create;
{$IFNDEF MSWINDOWS}
  StartHost;
{$ENDIF}
end;

class destructor TProcess.Destroy;
begin
  // Job 핸들을 닫으면 KILL_ON_JOB_CLOSE 가 걸린 트리는 함께 죽는다 — 의도한 마지막 안전망이다.
  for var LPair in FJobs do
  begin
    var LEntry := LPair.Value;
    CloseTree(LEntry.Process, LEntry.Job);
  end;

  FJobs.Free;
  FJobLock.Free;
{$IFNDEF MSWINDOWS}
  StopHost;
{$ENDIF}
end;

constructor TProcess.Create(const AExe: string; const AArgs: array of string);
begin
  Create(AExe, AArgs, TProcOptions.Create);
end;

constructor TProcess.Create(const AExe: string; const AArgs: array of string; const AOptions: TProcOptions);
begin
  CreateCmdLine(BuildCmdLine(AExe, AArgs), AOptions);
end;

constructor TProcess.CreateCmdLine(const ACmdLine: string);
begin
  CreateCmdLine(ACmdLine, TProcOptions.Create);
end;

constructor TProcess.CreateCmdLine(const ACmdLine: string; const AOptions: TProcOptions);
begin
  inherited Create;
  FCmdLine := ACmdLine;
  FOptions := AOptions;
  FLock := TCriticalSection.Create;
  FWriteLock := TCriticalSection.Create;
  FLineEvent := TEvent.Create(nil, False, False, '');
  FLines := TQueue<string>.Create;
  FMaxBuffer := PROC_DEFAULT_MAX_BUFFER;
  SetLength(FOutBuf, 8192);
  SetLength(FErrBuf, 8192);
end;

destructor TProcess.Destroy;
begin
  if FStarted then
  begin
    // 주의: 리더 스레드를 합류시키기 전에 트리를 <b>무조건</b> 세운다. 자식의 stdout write 핸들이
    //   닫혀야 리더가 EOF 를 받는다 — 순서를 바꾸면 join 이 영구 블록된다.
    //   주의: 여기에 `if GetRunning` 가드를 두면 안 된다. 직계 자식이 <b>먼저 끝나고</b> 손자가
    //   그 핸들을 물려받아 쥐고 있는 것이 바로 이 함정이 터지는 자리다(npm·git·cmd /c start·
    //   래퍼 배치가 전부 그렇게 동작한다). 그때 GetRunning 은 False 라 Terminate 를 건너뛰고,
    //   손자가 살아 있는 20초 내내 Free 가 돌아오지 않는다(19,847ms).
    //   Job 종료는 직계 자식의 생사와 무관하게 손자까지 닿는다.
    Terminate;
{$IFNDEF MSWINDOWS}
    RaiseSignal(FStopSignal);
{$ENDIF}
    CloseInputForced;

    if Assigned(FReaderOut) then
    begin
      FReaderOut.WaitFor;
      FreeAndNil(FReaderOut);
    end;

    if Assigned(FReaderErr) then
    begin
      FReaderErr.WaitFor;
      FreeAndNil(FReaderErr);
    end;
  end;

  CloseIfOpen(FOutRead);
  CloseIfOpen(FErrRead);
  CloseIfOpen(FInWrite);
  CloseIfOpen(FThread);
  CloseTree(FProcess, FJob);
{$IFNDEF MSWINDOWS}
  CloseIfOpen(FStopSignal);
{$ENDIF}

  FLines.Free;
  FLineEvent.Free;
  FWriteLock.Free;
  FLock.Free;
  inherited;
end;

procedure TProcess.ClearStdErr;
begin
  FLock.Enter;
  try
    FErrLen := 0;
    FErrTrimmed := False;
  finally
    FLock.Leave;
  end;
end;

procedure TProcess.CloseInput;
begin
  FWriteLock.Enter;
  try
    CloseIfOpen(FInWrite);
  finally
    FWriteLock.Leave;
  end;
end;

procedure TProcess.CloseInputForced;
begin
  // 주의: 소멸자에서는 자물쇠를 무한정 기다리지 않는다. 다른 스레드가 Write 안에서 — 파이프가
  //   가득 찬 WriteFile 에서 — 막혀 있으면 그 자물쇠는 영영 안 풀리고, 소멸이 그 자리에서
  //   함께 선다. 부르는 쪽에서는 「Free 가 돌아오지 않는다」로만 보인다.
  //   여기 오기 전에 Job 을 이미 세웠으므로 그 WriteFile 은 곧 broken pipe 로 실패한다.
  var LDeadline := GetTickCount64 + 2000;
  var LGot := False;

  while GetTickCount64 < LDeadline do
  begin
    if FWriteLock.TryEnter then
    begin
      LGot := True;
      Break;
    end;

    Sleep(5);
  end;

  try
    if not LGot then
    begin
      TLog.Instance.Warn(SRes(@SProcessStdinLockTimeout, [FPid, CmdLineLogLabel(FCmdLine)]), LOG_TAG);
    end;

    CloseIfOpen(FInWrite);
  finally
    if LGot then
    begin
      FWriteLock.Leave;
    end;
  end;
end;

procedure TProcess.ExtractLines;
begin
  var LStart := 0;

  // 주의: 이미 훑은 자리(FOutScan)부터만 본다. 매 피드마다 누적 버퍼 <b>전체</b>를 다시 훑으면
  //   개행을 오래 안 주는 자식에서 O(n²) 가 된다 — 개행 없는 16MB 가 12.5초였다(Exec 은 0.6초).
  //   주의: 통합 대상인 MCP·AI CLI·파이썬 워커가 「줄 하나에 JSON 전체」라 정확히 이 경로를 탄다.
  for var I := FOutScan to FOutLen - 1 do
  begin
    if FOutBuf[I] <> 10 then
    begin
      Continue;
    end;

    var LEnd := I;
    if (LEnd > LStart) and (FOutBuf[LEnd - 1] = 13) then
    begin
      Dec(LEnd);
    end;

    FLines.Enqueue(DecodeChildOutput(FOutBuf, LStart, LEnd - LStart, FOptions.Encoding));
    LStart := I + 1;
  end;

  if LStart > 0 then
  begin
    var LRest := FOutLen - LStart;
    if LRest > 0 then
    begin
      Move(FOutBuf[LStart], FOutBuf[0], LRest);
    end;

    FOutLen := LRest;
    // 남은 조각은 방금 훑었고 개행이 없다 — 다음에는 그 뒤부터 본다.
    FOutScan := LRest;
  end
  else
  begin
    FOutScan := FOutLen;
  end;

  // 주의: 개행을 한 번도 안 주는 자식이 있다 — 상한을 두지 않으면 그대로 메모리를 다 먹는다.
  //   버리지 않고 한 줄로 끊어 내보낸다(경계에서 글자 하나가 깨질 수 있어 로그로 드러낸다).
  if (FMaxBuffer > 0) and (FOutLen >= FMaxBuffer) then
  begin
    TLog.Instance.Warn(SRes(@SProcessOutputLineTooLong, [FPid, FOutLen, FMaxBuffer]), LOG_TAG);

    FLines.Enqueue(DecodeChildOutput(FOutBuf, 0, FOutLen, FOptions.Encoding));
    FOutLen := 0;
    FOutScan := 0;
  end;
end;

procedure TProcess.FeedErr(const ABuf: TBytes; ACount: Integer);
begin
  FLock.Enter;
  try
    if FErrLen + ACount > Length(FErrBuf) then
    begin
      SetLength(FErrBuf, (FErrLen + ACount) * 2);
    end;

    Move(ABuf[0], FErrBuf[FErrLen], ACount);
    Inc(FErrLen, ACount);

    // 주의: stderr 는 세션이 끝날 때까지 무한 누적된다 — 상주 워커에서는 그대로 누수다.
    //   앞쪽을 버리고 최근 것을 남긴다(진단에 쓸모 있는 쪽은 꼬리다). 비우는 길은 ClearStdErr.
    if (FMaxBuffer > 0) and (FErrLen > FMaxBuffer) then
    begin
      var LKeep := FMaxBuffer div 2;
      Move(FErrBuf[FErrLen - LKeep], FErrBuf[0], LKeep);
      FErrLen := LKeep;

      if not FErrTrimmed then
      begin
        FErrTrimmed := True;
        TLog.Instance.Warn(SRes(@SProcessStderrOverflowTruncated, [FPid, FMaxBuffer, CmdLineLogLabel(FCmdLine)]), LOG_TAG);
      end;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TProcess.FeedOut(const ABuf: TBytes; ACount: Integer);
begin
  FLock.Enter;
  try
    if FOutLen + ACount > Length(FOutBuf) then
    begin
      SetLength(FOutBuf, (FOutLen + ACount) * 2);
    end;

    Move(ABuf[0], FOutBuf[FOutLen], ACount);
    Inc(FOutLen, ACount);
    // 주의: 바이트를 누적해 두었다가 줄이 완성될 때 디코드한다 — 청크마다 디코드하면
    //   멀티바이트 문자가 경계에서 깨진다.
    ExtractLines;
  finally
    FLock.Leave;
  end;

  FLineEvent.SetEvent;
end;

class function TProcess.Exec(const AExe: string; const AArgs: array of string; const AOptions: TProcOptions): TProcResult;
begin
  Result := ExecCmdLine(BuildCmdLine(AExe, AArgs), AOptions);
end;

class function TProcess.Exec(const AExe: string; const AArgs: array of string; ATimeoutMs: Cardinal; const AWorkDir: string): TProcResult;
begin
  var LOptions := TProcOptions.Create;
  LOptions.TimeoutMs := ATimeoutMs;
  LOptions.WorkDir := AWorkDir;
  Result := ExecCmdLine(BuildCmdLine(AExe, AArgs), LOptions);
end;

class function TProcess.ExecCmdLine(const ACmdLine: string; const AOptions: TProcOptions): TProcResult;
begin
  var LRaw := ExecCore(ACmdLine, AOptions, nil, nil, nil);

  Result := Default(TProcResult);
  Result.ElapsedMs := LRaw.ElapsedMs;
  Result.ExitCode := LRaw.ExitCode;
  Result.SpawnFailed := LRaw.SpawnFailed;
  Result.TimedOut := LRaw.TimedOut;

  if LRaw.SpawnFailed then
  begin
    Result.StdErr := LRaw.SpawnError;

    Exit;
  end;

  // 드레인이 끝난 뒤 누적 바이트를 한 번에 디코드한다(멀티바이트 경계 손상 방지).
  Result.StdOut := DecodeChildOutput(LRaw.StdOut, 0, Length(LRaw.StdOut), AOptions.Encoding);
  Result.StdErr := DecodeChildOutput(LRaw.StdErr, 0, Length(LRaw.StdErr), AOptions.Encoding);

  if Result.TimedOut then
  begin
    if Result.StdErr <> '' then
    begin
      Result.StdErr := Result.StdErr + sLineBreak;
    end;

    Result.StdErr := Result.StdErr + SRes(@SProcessTimeoutKilledTree, [AOptions.TimeoutMs]);
  end;
end;

class function TProcess.ExecRaw(const AExe: string; const AArgs: array of string; const AOptions: TProcOptions;
  const AInput: TBytes; const AIsCancelled: TProcCancelQuery; const AOnStdErr: TProcChunkProc): TProcRawResult;
begin
  Result := ExecCore(BuildCmdLine(AExe, AArgs), AOptions, AInput, AIsCancelled, AOnStdErr);
end;

class function TProcess.ExecCore(const ACmdLine: string; const AOptions: TProcOptions; const AInput: TBytes;
  const AIsCancelled: TProcCancelQuery; const AOnStdErr: TProcChunkProc): TProcRawResult;
begin
  Result := Default(TProcRawResult);
  Result.ExitCode := PROC_SPAWN_FAILED;
  Result.SpawnFailed := True;

  var LStart := GetTickCount64;

  var LSA := Default(TSecurityAttributes);
  LSA.nLength := SizeOf(LSA);
  LSA.bInheritHandle := True;

  var LOutRead: THandle := 0;
  var LOutWrite: THandle := 0;
  var LErrRead: THandle := 0;
  var LErrWrite: THandle := 0;
  var LInRead: THandle := 0;
  var LInWrite: THandle := 0;

  if not CreatePipe(LOutRead, LOutWrite, @LSA, PIPE_BUFFER_SIZE) then
  begin
    Result.SpawnError := SRes(@SProcessCreatePipeStdoutFailed, [SysErrorMessage(GetLastError)]);

    Exit;
  end;

  if not CreatePipe(LErrRead, LErrWrite, @LSA, PIPE_BUFFER_SIZE) then
  begin
    Result.SpawnError := SRes(@SProcessCreatePipeStderrFailed, [SysErrorMessage(GetLastError)]);
    CloseIfOpen(LOutRead);
    CloseIfOpen(LOutWrite);

    Exit;
  end;

  // 주의: 부모 쪽 끝은 자식이 물려받지 않게 한다 — 물려받으면 자식이 끝나도 파이프가 닫히지 않아
  //   부모가 EOF 를 영영 못 본다.
  KeepPipeEnd(LOutRead);
  KeepPipeEnd(LErrRead);

  if Length(AInput) > 0 then
  begin
    if not CreatePipe(LInRead, LInWrite, @LSA, 0) then
    begin
      Result.SpawnError := SRes(@SProcessCreatePipeStdinFailed, [SysErrorMessage(GetLastError)]);
      CloseIfOpen(LOutRead);
      CloseIfOpen(LOutWrite);
      CloseIfOpen(LErrRead);
      CloseIfOpen(LErrWrite);

      Exit;
    end;

    KeepPipeEnd(LInWrite);
  end
  else
  begin
    LInRead := OpenNulDevice;

    if LInRead = 0 then
    begin
      // 주의: 조용히 넘어가면 안 된다 — 자식의 stdin 이 막히지 않아 자격 증명을 묻는 도구가
      //   제한 시간이 다 찰 때까지 기다린다. 「왜 느린가」의 단서가 아무 데도 안 남는다.
      TLog.Instance.Warn(SRes(@SProcessOpenNulFailedStdin, [GetLastError, CmdLineLogLabel(ACmdLine)]), LOG_TAG);
    end;
  end;

  var LSpawn := Default(TProcSpawn);
  LSpawn.CmdLine := ACmdLine;
  LSpawn.Options := AOptions;
  LSpawn.Redirect := True;
  LSpawn.StdIn := LInRead;
  LSpawn.StdOut := LOutWrite;
  LSpawn.StdErr := LErrWrite;

  if not SpawnProcess(LSpawn) then
  begin
    Result.SpawnError := LSpawn.ErrorText;
    CloseIfOpen(LOutRead);
    CloseIfOpen(LOutWrite);
    CloseIfOpen(LErrRead);
    CloseIfOpen(LErrWrite);
    CloseIfOpen(LInRead);
    CloseIfOpen(LInWrite);
    Result.ElapsedMs := Integer(GetTickCount64 - LStart);

    Exit;
  end;

  Result.SpawnFailed := False;

  // 자식이 물려받은 사본을 지금 닫아야 자식이 끝날 때 파이프가 실제로 닫힌다.
  CloseIfOpen(LOutWrite);
  CloseIfOpen(LErrWrite);
  CloseIfOpen(LInRead);

  var LWriter: TProcInputWriter := nil;

  if LInWrite <> 0 then
  begin
    LWriter := TProcInputWriter.Create(LInWrite, AInput);
    // 이제 닫는 것은 쓰는 스레드의 몫이다.
    LInWrite := 0;
  end;

  var LTimeout := AOptions.TimeoutMs;

  if LTimeout = 0 then
  begin
    LTimeout := INFINITE;
  end;

  var LBuf: TBytes;
  SetLength(LBuf, 65536);

  var LOutBytes := TBytesStream.Create;
  var LErrBytes := TBytesStream.Create;
  var LKilled := False;
  try
    var LOutOpen := True;
    var LErrOpen := True;
    var LTimedOut := False;
    var LCancelled := False;
    var LIdleAfterExit := 0;

    // 주의: stdout/stderr 를 <b>교대로</b> 비운다. 기본 파이프 버퍼는 4KB 라서 한쪽만 먼저 완전히
    //   읽으면 자식이 다른 파이프를 가득 채운 채 블록되어 부모가 영원히 멈춘다.
    while LOutOpen or LErrOpen do
    begin
      // 주의: 출력이 끊이지 않고 쏟아지는 자식에서도 제한 시간·취소가 서야 한다 — 「아무것도 못 읽은
      //   회차」에서만 검사하면 계속 뱉는 자식은 시간을 넘겨도 빠져나오지 못한다.
      if (LTimeout <> INFINITE) and ((GetTickCount64 - LStart) > LTimeout) then
      begin
        LTimedOut := True;

        Break;
      end;

      if Assigned(AIsCancelled) and AIsCancelled() then
      begin
        LCancelled := True;

        Break;
      end;

      var LDidRead := False;

      if LOutOpen then
      begin
        LDidRead := DrainPipeOnce(LOutRead, LOutOpen, LBuf, LOutBytes) > 0;
      end;

      if LErrOpen then
      begin
        var LErrCount := DrainPipeOnce(LErrRead, LErrOpen, LBuf, LErrBytes);

        if LErrCount > 0 then
        begin
          LDidRead := True;

          if Assigned(AOnStdErr) then
          begin
            AOnStdErr(Copy(LBuf, 0, LErrCount));
          end;
        end;
      end;

      if LDidRead then
      begin
        LIdleAfterExit := 0;

        Continue;
      end;

      // 주의: 탈출 조건을 파이프 EOF 하나로 두면 안 된다. 자식이 손자에게 stdout write 핸들을
      //   물려주고 <b>먼저 끝나면</b> EOF 가 영영 오지 않는다 — npm·git·cmd /c start·래퍼
      //   배치가 전부 그렇게 동작한다. 그러면 성공적으로 끝난 자식이 제한 시간까지 끌려가
      //   <b>ExitCode 가 조용히 PROC_TIMEOUT 으로 바뀐다</b>(exit=0 인데 -2 를 돌려줬다).
      //   TimeoutMs=0(무제한)이면 아예 돌아오지 않았다.
      //   그래서 프로세스 종료를 함께 본다: 끝났고 파이프에 남은 것이 없으면 나간다.
      //   주의: 한 번 더 훑고 나간다 — 종료 직후 커널이 아직 파이프에 밀어 넣는 중일 수 있다.
      if WaitForSingleObject(LSpawn.Process, 0) = WAIT_OBJECT_0 then
      begin
        Inc(LIdleAfterExit);

        if LIdleAfterExit >= 2 then
        begin
          Break;
        end;

        Sleep(5);

        Continue;
      end;

      LIdleAfterExit := 0;
      Sleep(10);
    end;

    if not (LTimedOut or LCancelled) then
    begin
      // 주의: 파이프가 닫혔다고 INFINITE 로 기다리지 않는다 — 제한 시간 밖에서 영영 막힌다.
      var LRemain: DWORD := INFINITE;

      if LTimeout <> INFINITE then
      begin
        var LSpent := GetTickCount64 - LStart;

        if LSpent >= LTimeout then
        begin
          LRemain := 0;
        end
        else
        begin
          LRemain := LTimeout - DWORD(LSpent);
        end;
      end;

      if WaitForSingleObject(LSpawn.Process, LRemain) = WAIT_OBJECT_0 then
      begin
        var LCode: DWORD := 0;

        // 반환값을 안 보면 실패가 ExitCode=0(성공)으로 은폐된다.
        if GetExitCodeProcess(LSpawn.Process, LCode) then
        begin
          Result.ExitCode := Integer(LCode);
        end
        else
        begin
          // 띄우기는 성공했으니 SpawnFailed 는 세우지 않는다 — 종료 코드만 못 읽은 것이다.
          TLog.Instance.Warn(SRes(@SProcessGetExitCodeFailed,
            [GetLastError, LSpawn.Pid, CmdLineLogLabel(ACmdLine)]), LOG_TAG);
          Result.ExitCode := PROC_SPAWN_FAILED;
        end;
      end
      else
      begin
        LTimedOut := True;
      end;
    end;

    if LTimedOut or LCancelled then
    begin
      KillSpawnTree(LSpawn);
      LKilled := True;
      WaitForSingleObject(LSpawn.Process, 2000);
    end;

    if LTimedOut then
    begin
      Result.ExitCode := PROC_TIMEOUT;
      Result.TimedOut := True;
    end;

    if LCancelled then
    begin
      Result.ExitCode := PROC_CANCELLED;
      Result.Cancelled := True;
    end;

    Result.StdOut := Copy(LOutBytes.Bytes, 0, NativeInt(LOutBytes.Size));
    Result.StdErr := Copy(LErrBytes.Bytes, 0, NativeInt(LErrBytes.Size));
  finally
    // 드레인 중 예외로 빠져나가면 자식이 아직 살아 있을 수 있다.
    if (not LKilled) and (WaitForSingleObject(LSpawn.Process, 0) <> WAIT_OBJECT_0) then
    begin
      KillSpawnTree(LSpawn);
    end;

    if Assigned(LWriter) then
    begin
      // 주의: 여기까지 오면 자식은 끝났거나 세워졌다 — 남은 쓰기는 받을 사람이 없다. 쓰기 스레드가 손자에게
      //   물려준 stdin 에 막혀 있어도 StopAndWait 가 풀어 준다(그냥 WaitFor 하면 영영 돌아오지 않는다).
      LWriter.StopAndWait;
      LWriter.Free;
    end;

    CloseIfOpen(LOutRead);
    CloseIfOpen(LErrRead);
    CloseIfOpen(LSpawn.Thread);
    CloseTree(LSpawn.Process, LSpawn.Job);

    LErrBytes.Free;
    LOutBytes.Free;
  end;

  Result.ElapsedMs := Integer(GetTickCount64 - LStart);
end;

class function TProcess.Enumerate(APidFilter: Cardinal; const ANameFilter: string; AWithPath: Boolean): TArray<TProcInfo>;
{$IFDEF MSWINDOWS}
begin
  Result := nil;

  var LSnap := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if LSnap = INVALID_HANDLE_VALUE then
  begin
    TLog.Instance.Warn(SRes(@SProcessSnapshotFailed, [GetLastError]), LOG_TAG);
    Exit;
  end;

  try
    var LEntry: TProcessEntry32W;
    ZeroMemory(@LEntry, SizeOf(LEntry));
    LEntry.dwSize := SizeOf(LEntry);

    if not Process32FirstW(LSnap, LEntry) then
    begin
      Exit;
    end;

    var LCount := 0;
    SetLength(Result, 256);

    repeat
      if (APidFilter <> 0) and (LEntry.th32ProcessID <> APidFilter) then
      begin
        Continue;
      end;

      if (ANameFilter <> '') and not SameText(string(LEntry.szExeFile), ANameFilter) then
      begin
        Continue;
      end;

      if LCount = Length(Result) then
      begin
        SetLength(Result, LCount * 2);
      end;

      var LInfo := Default(TProcInfo);
      LInfo.Pid := LEntry.th32ProcessID;
      LInfo.ParentPid := LEntry.th32ParentProcessID;
      LInfo.Name := LEntry.szExeFile;

      // 주의: 권한이 없어 경로·세션을 못 얻어도 항목을 버리지 않는다 — 빈 값으로 둔다.
      //   「목록이 짧아지는」 것이 「경로가 비는」 것보다 나쁘다.
      // 주의: 경로를 물어보는 것이 이 열거에서 가장 비싼 일이다(프로세스마다 OpenProcess +
      //   QueryFullProcessImageName). 부모-자식만 필요한 곳에서는 AWithPath=False 로 건너뛴다.
      if AWithPath then
      begin
        var LHandle := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, LInfo.Pid);
        if LHandle <> 0 then
        begin
          try
            var LBuf: array[0..1023] of WideChar;
            var LSize: DWORD := Length(LBuf);
            if QueryFullProcessImageNameW(LHandle, 0, @LBuf[0], LSize) then
            begin
              SetString(LInfo.Path, PWideChar(@LBuf[0]), LSize);
            end;
          finally
            CloseHandle(LHandle);
          end;
        end;

        var LSession: DWORD := 0;
        if ProcessIdToSessionId(LInfo.Pid, LSession) then
        begin
          LInfo.SessionId := LSession;
        end;
      end;

      Result[LCount] := LInfo;
      Inc(LCount);
    until not Process32NextW(LSnap, LEntry);

    SetLength(Result, LCount);
  finally
    CloseHandle(LSnap);
  end;
end;
{$ELSE}
begin
  Result := ListProcesses(APidFilter, ANameFilter, AWithPath);
end;
{$ENDIF}

class function TProcess.Find(APid: Cardinal; out AInfo: TProcInfo): Boolean;
begin
  Result := False;
  AInfo := Default(TProcInfo);

  // 주의: 하나를 찾자고 <b>모든</b> 프로세스의 경로를 묻지 않는다 — 그것만으로 호출당 40ms 가 든다.
  var LFound := Enumerate(APid, '', True);
  if Length(LFound) > 0 then
  begin
    AInfo := LFound[0];
    Result := True;
  end;
end;

function TProcess.GetExitCode: Integer;
begin
  if FProcess = 0 then
  begin
    Exit(PROC_SPAWN_FAILED);
  end;

  var LCode: DWORD := 0;
  if GetExitCodeProcess(FProcess, LCode) then
  begin
    Result := Integer(LCode);
  end
  else
  begin
    Result := PROC_SPAWN_FAILED;
  end;
end;

function TProcess.GetRunning: Boolean;
begin
  Result := (FProcess <> 0) and (WaitForSingleObject(FProcess, 0) = WAIT_TIMEOUT);
end;

function TProcess.GetStdErrText: string;
begin
  FLock.Enter;
  try
    Result := DecodeChildOutput(FErrBuf, 0, FErrLen, FOptions.Encoding);
  finally
    FLock.Leave;
  end;
end;

class function TProcess.IsRunning(APid: Cardinal): Boolean;
begin
  // 주의: 스냅샷으로 전 프로세스를 훑지 않는다 — 호출당 40~50ms 라 폴링 루프에 쓰면 그대로 드러난다
  //   (10회에 431ms → 0ms).
  Result := PidIsAlive(APid);
end;

class function TProcess.IsRunning(const AName: string): Boolean;
begin
  Result := Length(ListByName(AName)) > 0;
end;

class function TProcess.Kill(APid: Cardinal): Boolean;
{$IFDEF MSWINDOWS}
begin
  Result := False;

  var LHandle := OpenProcess(PROCESS_TERMINATE, False, APid);
  if LHandle = 0 then
  begin
    Exit;
  end;

  try
    Result := TerminateProcess(LHandle, 1);
  finally
    CloseHandle(LHandle);
  end;
end;
{$ELSE}
begin
  Result := PidIsAlive(APid) and (fpKill(APid, SIGKILL) = 0);
end;
{$ENDIF}

class function TProcess.KillTree(APid: Cardinal): Boolean;
begin
  Result := False;
  if APid = 0 then
  begin
    Exit;
  end;

  FJobLock.Enter;
  try
    var LEntry: TProcJobEntry;
    if FJobs.TryGetValue(APid, LEntry) then
    begin
      // 주의: 등록부에는 <b>시체가 남아 있다</b> — SweepJobs 는 Run 진입 때만 돌기 때문이다.
      //   그리고 텅 빈 Job 에도 TerminateJobObject 는 성공한다. 그 값을 그대로 돌려주면
      //   「트리째 죽였다」가 거짓이 되고, PID 가 재사용된 뒤라면 <b>아무것도 안 죽이고 True</b> 다.
      //   부르는 쪽은 그 True 를 믿고 확인을 그만둔다 — 사양이 「가장 나쁘다」고 적은 그 상태다.
      var LAlive := JobHasActiveProcess(LEntry.Job);
      if LAlive then
      begin
        Result := TerminateJobObject(LEntry.Job, 1);
        WaitForSingleObject(LEntry.Process, 2000);
      end;

      CloseTree(LEntry.Process, LEntry.Job);
      FJobs.Remove(APid);
      Exit;
    end;
  finally
    FJobLock.Leave;
  end;

  Result := KillTreeByScan(APid);
end;

class function TProcess.KillTreeByScan(APid: Cardinal): Boolean;
begin
  // 주의: 뿌리가 이미 죽었어도 <b>자손 사냥은 한다</b>. Windows 는 고아를 다른 부모에게 넘기지
  //   않으므로 손자의 ParentPid 는 죽은 PID 를 그대로 가리킨다 — 여기서 그만두면 「직계 자식이
  //   먼저 끝나고 손자가 남는」 바로 그 경우에 아무것도 안 죽인다.
  //   주의: 다만 그때 True 를 돌려주지는 않는다. TerminateProcess 는 이미 끝난 프로세스에도
  //   성공하므로, 뿌리의 생사를 여기서 미리 재 두지 않으면 「죽였다」가 거짓이 된다.
  var LRootAlive := PidIsAlive(APid);

  // 부모-자식만 필요하다 — 경로를 묻지 않으면 열거가 몇 배 빨라진다.
  var LAll := Enumerate(0, '', False);
  var LTargets := TList<Cardinal>.Create;
  try
    LTargets.Add(APid);

    var I := 0;
    while I < LTargets.Count do
    begin
      var LParent := LTargets[I];

      for var LInfo in LAll do
      begin
        if (LInfo.ParentPid <> LParent) or (LInfo.Pid = LParent) or (LInfo.Pid = 0) then
        begin
          Continue;
        end;

        if LTargets.IndexOf(LInfo.Pid) >= 0 then
        begin
          Continue;
        end;

        // 주의: PID 는 재사용된다 — 부모 자리에 새 프로세스가 들어앉았을 수 있으므로
        //   자식이 부모보다 늦게 만들어졌는지 견준다.
        if IsCreatedAfter(LInfo.Pid, LParent) then
        begin
          LTargets.Add(LInfo.Pid);
        end;
      end;

      Inc(I);
    end;

    // 자손부터 세운다 — 뿌리를 먼저 죽이면 그 사이에 손자가 새 부모를 얻어 빠져나간다.
    for var J := LTargets.Count - 1 downto 1 do
    begin
      Kill(LTargets[J]);
    end;

    if LRootAlive then
    begin
      Result := Kill(APid);
    end
    else
    begin
      Result := False;
    end;
  finally
    LTargets.Free;
  end;
end;

class function TProcess.List: TArray<TProcInfo>;
begin
  Result := Enumerate(0, '', True);
end;

class function TProcess.ListBasic: TArray<TProcInfo>;
begin
  // 스냅샷이 늘 채워 주는 것만 쓴다 — 경로·세션을 캐는 프로세스당 세 번의 호출을 통째로 건너뛴다.
  Result := Enumerate(0, '', False);
end;

class function TProcess.ListByName(const AName: string): TArray<TProcInfo>;
begin
  Result := Enumerate(0, AName, True);
end;

function TProcess.ReadLine(out ALine: string; ATimeoutMs: Cardinal): Boolean;
begin
  ALine := '';

  if not FStarted then
  begin
    raise EProcessError.Create(SRes(@SProcessNotStartedRead));
  end;

  if FBroken then
  begin
    raise EProcessError.Create(SRes(@SProcessTimedOutRestart));
  end;

  var LTimeout := ATimeoutMs;
  if LTimeout = 0 then
  begin
    LTimeout := FOptions.TimeoutMs;
  end;

  if LTimeout = 0 then
  begin
    LTimeout := INFINITE;
  end;

  var LDeadline: UInt64 := 0;
  if LTimeout <> INFINITE then
  begin
    LDeadline := GetTickCount64 + LTimeout;
  end;

  while True do
  begin
    FLock.Enter;
    try
      if FLines.Count > 0 then
      begin
        ALine := FLines.Dequeue;
        Exit(True);
      end;

      if FOutEof then
      begin
        Exit(False);
      end;
    finally
      FLock.Leave;
    end;

    if (LTimeout <> INFINITE) and (GetTickCount64 >= LDeadline) then
    begin
      // 주의: 늦게 온 응답이 다음 요청의 답 자리에 끼어들면 그때부터 모든 답이 한 칸씩 밀린다.
      //   조용히 틀린 값을 주는 고장이라 찾을 수가 없다 — 버리는 것이 유일하게 안전한 처리다.
      FBroken := True;
      TLog.Instance.Warn(SRes(@SProcessUnresponsiveKilled, [FPid, LTimeout, CmdLineLogLabel(FCmdLine)]), LOG_TAG);
      Terminate;
      Exit(False);
    end;

    FLineEvent.WaitFor(50);
  end;
end;

procedure TProcess.ReaderDone(ALineMode: Boolean);
begin
  if not ALineMode then
  begin
    Exit;
  end;

  FLock.Enter;
  try
    // 줄바꿈 없이 끝난 마지막 조각도 한 줄로 넘긴다.
    if FOutLen > 0 then
    begin
      FLines.Enqueue(DecodeChildOutput(FOutBuf, 0, FOutLen, FOptions.Encoding));
      FOutLen := 0;
      FOutScan := 0;
    end;

    FOutEof := True;
  finally
    FLock.Leave;
  end;

  FLineEvent.SetEvent;
end;

{$IFNDEF MSWINDOWS}
{$I System.Process.LinuxChild.inc}
{$ENDIF}

class procedure TProcess.RegisterJob(APid: Cardinal; AJob, AProcess: THandle);
begin
  FJobLock.Enter;
  try
    // 주의: PID 는 재사용된다 — 같은 자리를 덮어쓰기 전에 옛 핸들을 닫지 않으면 Job·Process 핸들이
    //   프로세스가 끝날 때까지 영영 새어 나간다(AddOrSetValue 는 값만 갈아 끼운다).
    //   옛 Job 을 닫으면 KILL_ON_JOB_CLOSE 로 그 트리가 함께 죽지만, 그 자리의 PID 가 이미
    //   재사용됐다는 것은 뿌리가 사라졌다는 뜻이라 의도한 마지막 안전망이 도는 것이다.
    var LOld: TProcJobEntry;
    if FJobs.TryGetValue(APid, LOld) then
    begin
      CloseTree(LOld.Process, LOld.Job);
    end;

    var LEntry := Default(TProcJobEntry);
    LEntry.Job := AJob;
    LEntry.Process := AProcess;
    FJobs.AddOrSetValue(APid, LEntry);
  finally
    FJobLock.Leave;
  end;
end;

class function TProcess.Run(const AExe: string; const AArgs: array of string; const AOptions: TProcOptions): Cardinal;
begin
  Result := 0;
  SweepJobs;

  var LSpawn := Default(TProcSpawn);
  LSpawn.CmdLine := BuildCmdLine(AExe, AArgs);
  LSpawn.Options := AOptions;

  // 창을 띄우는 대상(GUI·콘솔)은 표준입출력을 그대로 두고, 창 없이 띄우는 것은 NUL 로 묶는다.
  // 주의: 무효 핸들로 두면 자식이 콘솔 입력을 물려받아 자격 증명을 묻는 도구가 영원히 기다린다.
  var LNul: THandle := 0;
  if not AOptions.ShowWindow then
  begin
    LNul := OpenNulDevice;
    if LNul <> 0 then
    begin
      LSpawn.Redirect := True;
      LSpawn.StdIn := LNul;
      LSpawn.StdOut := LNul;
      LSpawn.StdErr := LNul;
    end
    else
    begin
      // 주의: 조용히 넘어가면 안 된다 — Redirect 가 False 로 남아 자식이 <b>우리 콘솔의 표준입력을
      //   그대로 물려받는다</b>. 사양 §5.5 가 막으려던 바로 그 상태이고, 자격 증명을 묻는 도구가
      //   영원히 기다린다. 증상은 「아무 일도 안 일어난다」뿐이라 원인을 찾을 단서가 없다.
      TLog.Instance.Warn(SRes(@SProcessOpenNulFailedConsole, [GetLastError, LSpawn.CmdLine]), LOG_TAG);
    end;
  end;

  try
    if not SpawnProcess(LSpawn) then
    begin
      TLog.Instance.Warn(Format('%s — %s', [LSpawn.ErrorText, LSpawn.CmdLine]), LOG_TAG);
      Exit;
    end;
  finally
    CloseIfOpen(LNul);
  end;

  CloseIfOpen(LSpawn.Thread);

  if LSpawn.InJob then
  begin
    // 주의: Job 핸들을 들고 있어야 나중에 KillTree 가 트리째 세울 수 있다.
    RegisterJob(LSpawn.Pid, LSpawn.Job, LSpawn.Process);
  end
  else
  begin
    CloseTree(LSpawn.Process, LSpawn.Job);
  end;

  Result := LSpawn.Pid;
end;

class function TProcess.Run(const AExe: string; const AArgs: array of string): Cardinal;
begin
  Result := Run(AExe, AArgs, TProcOptions.Create);
end;

procedure TProcess.Start;
begin
  if FStarted then
  begin
    raise EProcessError.Create(SRes(@SProcessAlreadyStarted));
  end;

  var LSA := Default(TSecurityAttributes);
  LSA.nLength := SizeOf(LSA);
  LSA.bInheritHandle := True;

  var LInRead: THandle := 0;
  var LOutWrite: THandle := 0;
  var LErrWrite: THandle := 0;

{$IFNDEF MSWINDOWS}
  if FStopSignal = 0 then
  begin
    FStopSignal := MakeSignal;
    if FStopSignal = -1 then
    begin
      FStopSignal := 0;
      raise EProcessError.CreateFmt(SRes(@SProcessCreatePipeStdinFailed), [SysErrorMessage(GetLastError)]);
    end;
  end;
{$ENDIF}

  if not CreatePipe(LInRead, FInWrite, @LSA, 0) then
  begin
    raise EProcessError.CreateFmt(SRes(@SProcessCreatePipeStdinFailed), [SysErrorMessage(GetLastError)]);
  end;

  try
    if not CreatePipe(FOutRead, LOutWrite, @LSA, 0) then
    begin
      raise EProcessError.CreateFmt(SRes(@SProcessCreatePipeStdoutFailed), [SysErrorMessage(GetLastError)]);
    end;

    if not CreatePipe(FErrRead, LErrWrite, @LSA, 0) then
    begin
      raise EProcessError.CreateFmt(SRes(@SProcessCreatePipeStderrFailed), [SysErrorMessage(GetLastError)]);
    end;

    KeepPipeEnd(FInWrite);
    KeepPipeEnd(FOutRead);
    KeepPipeEnd(FErrRead);

    var LSpawn := Default(TProcSpawn);
    LSpawn.CmdLine := FCmdLine;
    LSpawn.Options := FOptions;
    LSpawn.Redirect := True;
    LSpawn.StdIn := LInRead;
    LSpawn.StdOut := LOutWrite;
    LSpawn.StdErr := LErrWrite;

    if not SpawnProcess(LSpawn) then
    begin
      raise EProcessError.Create(LSpawn.ErrorText);
    end;

    FInJob := LSpawn.InJob;
    FJob := LSpawn.Job;
    FPid := LSpawn.Pid;
    FProcess := LSpawn.Process;
    FThread := LSpawn.Thread;
    FStarted := True;
  finally
    // 자식이 물려받은 사본은 부모 쪽에서 닫아야 EOF 가 성립한다.
    CloseIfOpen(LInRead);
    CloseIfOpen(LOutWrite);
    CloseIfOpen(LErrWrite);
  end;

  // 주의: stdin 에 쓰는 동안 누군가는 계속 읽고 있어야 한다 — 아니면 자식이 stdout 을 가득 채운 채
  //   블록되고 부모는 stdin 쓰기에서 막혀 서로 기다린다.
  FReaderOut := TProcReader.Create(Self, FOutRead, True);
  FReaderErr := TProcReader.Create(Self, FErrRead, False);
  FReaderOut.Start;
  FReaderErr.Start;
end;

class procedure TProcess.SweepJobs;
begin
  FJobLock.Enter;
  try
    var LDead := TList<Cardinal>.Create;
    try
      for var LPair in FJobs do
      begin
{$IFDEF MSWINDOWS}
        var LAcc: TJobAccounting;
        ZeroMemory(@LAcc, SizeOf(LAcc));

        // 뿌리가 끝났어도 손자가 남아 있으면 Job 을 닫으면 안 된다(닫는 순간 죽는다).
        if QueryInformationJobObject(LPair.Value.Job, JobObjectBasicAccountingInformation,
             @LAcc, SizeOf(LAcc), nil) then
        begin
          if LAcc.ActiveProcesses = 0 then
          begin
            LDead.Add(LPair.Key);
          end;
        end;
{$ELSE}
        if not JobHasActiveProcess(LPair.Value.Job) then
        begin
          LDead.Add(LPair.Key);
        end;
{$ENDIF}
      end;

      for var LPid in LDead do
      begin
        var LEntry := FJobs[LPid];
        CloseTree(LEntry.Process, LEntry.Job);
        FJobs.Remove(LPid);
      end;
    finally
      LDead.Free;
    end;
  finally
    FJobLock.Leave;
  end;
end;

procedure TProcess.LeaveChildren;
begin
  FChildrenLeft := True;

  if FInJob then
  begin
{$IFDEF MSWINDOWS}
    // 프로세스는 Job 을 떠날 수 없으므로 「닫히면 죽인다」는 제한을 걷는다.
    var LLimit: JOBOBJECT_EXTENDED_LIMIT_INFORMATION;
    ZeroMemory(@LLimit, SizeOf(LLimit));
    SetInformationJobObject(FJob, JobObjectExtendedLimitInformation, @LLimit, SizeOf(LLimit));
{$ELSE}
    ReleaseTree(FJob);
{$ENDIF}
  end;
end;

procedure TProcess.Terminate;
begin
  if FProcess = 0 then
  begin
    Exit;
  end;

  if FChildrenLeft then
  begin
    TerminateProcess(FProcess, 1);
  end
  else if FInJob then
  begin
    TerminateJobObject(FJob, 1);
  end
  else
  begin
    // 주의: Job 할당이 실패한 경우(부모가 breakaway 제한 job 안이거나 Job 중첩 깊이가 다 찼을 때).
    //   TerminateProcess 하나로 끝내면 <b>손자가 그대로 살아남는다</b> — 클래스 KillTree 는
    //   같은 상황에서 스냅샷으로 되짚어 내려가는데 인스턴스 쪽만 그 폴백이 없었다.
    //   실측(중첩 깊이 100 을 채워 실제로 Assign 을 실패시킨 상태): 손자 생존.
    if FPid <> 0 then
    begin
      KillTreeByScan(FPid);
    end;

    TerminateProcess(FProcess, 1);
  end;

  WaitForSingleObject(FProcess, 2000);
end;

function TProcess.WaitFor(ATimeoutMs: Cardinal): Boolean;
begin
  if FProcess = 0 then
  begin
    Exit(False);
  end;

  Result := WaitForSingleObject(FProcess, ATimeoutMs) = WAIT_OBJECT_0;
end;

procedure TProcess.Write(const AText: string);
begin
  if not FStarted then
  begin
    raise EProcessError.Create(SRes(@SProcessNotStartedWrite));
  end;

  if FBroken then
  begin
    raise EProcessError.Create(SRes(@SProcessTimedOutRestart));
  end;

  if AText = '' then
  begin
    Exit;
  end;

  var LBytes := EncodeChildInput(AText, FOptions.Encoding);
  if Length(LBytes) = 0 then
  begin
    Exit;
  end;

  FWriteLock.Enter;
  try
    if FInWrite = 0 then
    begin
      raise EProcessError.Create(SRes(@SProcessStdinClosed));
    end;

    var LWritten: DWORD := 0;
    var LOffset := 0;
    while LOffset < Length(LBytes) do
    begin
      if not WriteFile(FInWrite, LBytes[LOffset], DWORD(Length(LBytes) - LOffset), LWritten, {$IFDEF MSWINDOWS}nil{$ELSE}FStopSignal{$ENDIF}) then
      begin
        raise EProcessError.CreateFmt(SRes(@SProcessStdinWriteFailed), [SysErrorMessage(GetLastError)]);
      end;

      if LWritten = 0 then
      begin
        raise EProcessError.Create(SRes(@SProcessStdinWroteZeroBytes));
      end;

      Inc(LOffset, Integer(LWritten));
    end;
  finally
    FWriteLock.Leave;
  end;
end;

procedure TProcess.WriteLine(const AText: string);
begin
  Write(AText + #10);
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  ProcessResStrings: array[0..27] of TResStringItem;

initialization
  ProcessResStrings[0].Res := @SProcessCreateJobObjectFailed; ProcessResStrings[0].Name := 'SProcessCreateJobObjectFailed';
  ProcessResStrings[1].Res := @SProcessUpdateAttrHandleListFailed; ProcessResStrings[1].Name := 'SProcessUpdateAttrHandleListFailed';
  ProcessResStrings[2].Res := @SProcessInitAttrListFailed; ProcessResStrings[2].Name := 'SProcessInitAttrListFailed';
  ProcessResStrings[3].Res := @SProcessInitAttrListNoSize; ProcessResStrings[3].Name := 'SProcessInitAttrListNoSize';
  ProcessResStrings[4].Res := @SProcessCreateProcessFailed; ProcessResStrings[4].Name := 'SProcessCreateProcessFailed';
  ProcessResStrings[5].Res := @SProcessAssignJobObjectFailed; ProcessResStrings[5].Name := 'SProcessAssignJobObjectFailed';
  ProcessResStrings[6].Res := @SProcessResumeThreadFailed; ProcessResStrings[6].Name := 'SProcessResumeThreadFailed';
  ProcessResStrings[7].Res := @SProcessResumeThreadRecover; ProcessResStrings[7].Name := 'SProcessResumeThreadRecover';
  ProcessResStrings[8].Res := @SProcessOutputReadFailedRepeatedly; ProcessResStrings[8].Name := 'SProcessOutputReadFailedRepeatedly';
  ProcessResStrings[9].Res := @SProcessStdinLockTimeout; ProcessResStrings[9].Name := 'SProcessStdinLockTimeout';
  ProcessResStrings[10].Res := @SProcessOutputLineTooLong; ProcessResStrings[10].Name := 'SProcessOutputLineTooLong';
  ProcessResStrings[11].Res := @SProcessStderrOverflowTruncated; ProcessResStrings[11].Name := 'SProcessStderrOverflowTruncated';
  ProcessResStrings[12].Res := @SProcessCreatePipeStdoutFailed; ProcessResStrings[12].Name := 'SProcessCreatePipeStdoutFailed';
  ProcessResStrings[13].Res := @SProcessCreatePipeStderrFailed; ProcessResStrings[13].Name := 'SProcessCreatePipeStderrFailed';
  ProcessResStrings[14].Res := @SProcessOpenNulFailedStdin; ProcessResStrings[14].Name := 'SProcessOpenNulFailedStdin';
  ProcessResStrings[15].Res := @SProcessGetExitCodeFailed; ProcessResStrings[15].Name := 'SProcessGetExitCodeFailed';
  ProcessResStrings[16].Res := @SProcessTimeoutKilledTree; ProcessResStrings[16].Name := 'SProcessTimeoutKilledTree';
  ProcessResStrings[17].Res := @SProcessSnapshotFailed; ProcessResStrings[17].Name := 'SProcessSnapshotFailed';
  ProcessResStrings[18].Res := @SProcessNotStartedRead; ProcessResStrings[18].Name := 'SProcessNotStartedRead';
  ProcessResStrings[19].Res := @SProcessTimedOutRestart; ProcessResStrings[19].Name := 'SProcessTimedOutRestart';
  ProcessResStrings[20].Res := @SProcessUnresponsiveKilled; ProcessResStrings[20].Name := 'SProcessUnresponsiveKilled';
  ProcessResStrings[21].Res := @SProcessOpenNulFailedConsole; ProcessResStrings[21].Name := 'SProcessOpenNulFailedConsole';
  ProcessResStrings[22].Res := @SProcessAlreadyStarted; ProcessResStrings[22].Name := 'SProcessAlreadyStarted';
  ProcessResStrings[23].Res := @SProcessCreatePipeStdinFailed; ProcessResStrings[23].Name := 'SProcessCreatePipeStdinFailed';
  ProcessResStrings[24].Res := @SProcessNotStartedWrite; ProcessResStrings[24].Name := 'SProcessNotStartedWrite';
  ProcessResStrings[25].Res := @SProcessStdinClosed; ProcessResStrings[25].Name := 'SProcessStdinClosed';
  ProcessResStrings[26].Res := @SProcessStdinWriteFailed; ProcessResStrings[26].Name := 'SProcessStdinWriteFailed';
  ProcessResStrings[27].Res := @SProcessStdinWroteZeroBytes; ProcessResStrings[27].Name := 'SProcessStdinWroteZeroBytes';
  RegisterLangStrings('System.Process', ProcessResStrings);

finalization
  UnregisterLangStrings(ProcessResStrings);

end.
