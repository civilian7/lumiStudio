unit System.Log;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.SyncObjs;
{$ENDREGION}

type
  /// <summary>Defines log severities in ascending order from trace to fatal error.</summary>
  TLogLevel = (
    llTrace,
    llDebug,
    llInfo,
    llWarning,
    llError,
    llFatal
  );
  /// <summary>Groups several log levels as one set.</summary>
  TLogLevels = set of TLogLevel;

  /// <summary>Provides conversion of a log level to output string.</summary>
  TLogLevelHelper = record helper for TLogLevel
  public
    /// <summary>Returns the uppercase form of a log level. llWarning is written as WARN.</summary>
    function ToString: string;
  end;

  /// <summary>Holds the time, level, category tag and message of one log.</summary>
  TLogEntry = record
    Timestamp: TDateTime;
    Level: TLogLevel;
    Tag: string;
    Text: string;
    /// <summary>
    ///   Detail beyond the message (mainly JSON). None if empty. In a file it is appended on the same line after the
    ///   message with <c> | </c>, and the log viewer shows it indented in the detail pane.
    /// </summary>
    Detail: string;
    /// <summary>
    ///   Format of the detail: <c>json</c>, <c>xml</c>, <c>html</c>, <c>sql</c>, <c>yaml</c>, <c>text</c>, <c>binary</c>
    ///   (base64). If empty the receiver decides from the content. The log viewer picks the detail pane viewer (syntax
    ///   highlighting, hex) by this value.
    /// </summary>
    DetailType: string;
    /// <summary>
    ///   Where the log came from (program, file name). Empty when logging; filled by whatever collects logs from several
    ///   places (the log viewer app). Shown in the source column of the log viewer. Not written to files.
    /// </summary>
    Source: string;
  end;

  TLogEntryEvent = procedure(const AEntry: TLogEntry) of object;

  /// <summary>Output handler that receives log lines and sends them somewhere (file, IPC, UDP etc.).</summary>
  /// <remarks>
  ///   <para>Warning: all three methods are called concurrently from several threads. <c>TLog</c> calls them
  ///   directly on the logging thread without holding a lock; a handler that needs serialization has its own lock. That
  ///   way one slow output does not hold other outputs and all logging threads.</para>
  ///   <para>Warning: do not log with <c>TLog</c> inside <c>Write</c>: it re-enters the same handler.</para>
  /// </remarks>
  ILogHandler = interface
    ['{553A82F5-1F9D-4898-BFE8-6EACA82CD34A}']
    /// <summary>Closes held resources (file handles, sockets). If <c>Write</c> comes after, it may reopen.</summary>
    procedure Close;
    /// <summary>Sends out completely what has not yet been sent.</summary>
    procedure Flush;
    /// <summary>Sends out one log.</summary>
    /// <param name="AEntry">Log entry.</param>
    procedure Write(const AEntry: TLogEntry);
  end;

  /// <summary>Handler that appends logs line by line to <c>yyyymmdd.log</c> files.</summary>
  /// <remarks>
  ///   <para>Warning: each line is handed to the OS at once. Buffering loses the last lines when the process
  ///   dies, and those are the lines most needed. Forcing them down to disk happens only when <c>Flush</c> is
  ///   called.</para>
  ///   <para>Building the line and converting to UTF-8 is done outside the lock; inside it there is one write.</para>
  ///   <para>The file is opened append only, so lines do not overwrite each other when several processes write the
  ///   same file.</para>
  /// </remarks>
  TLogFileHandler = class(TInterfacedObject, ILogHandler)
  private
    FCurrentDate: TDate;
    FFailedDate: TDate;     { The file of this date could not be opened: do not retry for every line }
    FHandle: THandle;
    FHasDir: Boolean;       { Copy of FLogDir <> ''. Read without lock so that no line is built when there is no folder }
    FLock: TCriticalSection;
    FLogDir: string;
    FPurgeRunning: Integer; { Prevents duplicate archive cleanup threads (interlocked 0/1) }
    FRetentionDays: Integer;

    class function BuildLine(const AEntry: TLogEntry): string; static;
    class function PurgeDir(const ADir: string; ADays: Integer): Integer; static;

    procedure CloseLocked;
    function  GetCurrentFileName: string;
    function  GetLogDir: string;
    procedure OpenLocked(ADate: TDate);
    procedure SetLogDir(const AValue: string);
    procedure StartPurgeLocked;
  public
    /// <summary>Creates a file handler.</summary>
    /// <param name="ALogDir">Log folder. Nothing is written if empty.</param>
    /// <param name="ARetentionDays">Retention days. Nothing is deleted if 0.</param>
    constructor Create(const ALogDir: string = ''; ARetentionDays: Integer = 0);
    destructor Destroy; override;

    /// <summary>Closes the file. Reopens when the next line comes.</summary>
    procedure Close;
    /// <summary>Flushes what the OS holds down to disk.</summary>
    procedure Flush;
    /// <summary>Deletes log files older than RetentionDays.</summary>
    /// <returns>Number of files deleted</returns>
    function PurgeOldLogs: Integer;
    /// <summary>Writes one log as one line to the file.</summary>
    /// <param name="AEntry">Log entry.</param>
    procedure Write(const AEntry: TLogEntry);

    /// <summary>Full path of the current log file. Empty string if never opened.</summary>
    property CurrentFileName: string read GetCurrentFileName;
    /// <summary>Log folder. Changing it closes the open file.</summary>
    property LogDir: string read GetLogDir write SetLogDir;
    /// <summary>Retention days. When the date changes and a new file opens, older files are deleted. 0 deletes none.</summary>
    property RetentionDays: Integer read FRetentionDays write FRetentionDays;
  end;

  /// <summary>
  ///   Central log manager (singleton).
  ///   Safe to call from any thread.
  ///   Places that produce logs need reference only this unit.
  /// </summary>
  /// <remarks>
  ///   <para>The manager itself writes nowhere: it only filters by level and passes to the attached handlers
  ///   (<c>AddHandler</c>) and subscribers (<c>Subscribe</c>). File saving is one built-in handler
  ///   (<c>TLogFileHandler</c>), and <c>LogDir</c>, <c>FileEnabled</c> and <c>RetentionDays</c> are the paths to that
  ///   handler.</para>
  /// </remarks>
  TLog = class
  strict private
    class var FInstance: TLog;

    class constructor Create;
    class destructor Destroy;
  private type
    { Identification of one dispatch in progress: Seq is a monotonic number for barrier comparison, ThreadId excludes the
      'own thread' entries when waiting, to prevent re-entrant (Unsubscribe inside a callback) self-wait deadlock. }
    TLogDispatch = record
      Seq: Int64;
      ThreadId: TThreadID;
    end;
    { Detached handlers: the references are held until all dispatches numbered up to Barrier end. }
    TLogRetired = record
      Barrier: Int64;
      Handler: ILogHandler;
    end;
  private
    FActiveDispatch: TList<TLogDispatch>;   { List of dispatches in progress (protected by FLock): for the Unsubscribe/Destroy barrier }
    FDispatchSeq: Int64;     { Monotonically increasing number given to each dispatch (protected by FLock) }
    FFileEnabled: Boolean;
    FFileHandler: TLogFileHandler;
    FFileHandlerRef: ILogHandler;         { Reference keeping FFileHandler alive }
    FHandlers: TArray<ILogHandler>;
    FRetired: TArray<TLogRetired>;          { Handlers detached that may still be being called (protected by FLock) }
    FSubscribers: TArray<TLogEntryEvent>;
    FHasTargets: Boolean;    { Whether there is at least one handler or subscriber. Read without lock to end empty calls early }
    FLevel: TLogLevel;
    FLock: TCriticalSection;

    procedure CloseHandlers;
    procedure Deliver(const AEntry: TLogEntry; AToHandlers: Boolean);
    function  GetCurrentFileName: string;
    function  GetLogDir: string;
    function  GetRetentionDays: Integer;
    function  HasDispatchAtOrBelow(ABarrier: Int64): Boolean;
    procedure RemoveActiveDispatch(ASeq: Int64);
    procedure ReleaseRetiredLocked(var AFreed: TArray<ILogHandler>);
    procedure SetFileEnabled(AValue: Boolean);
    procedure SetLogDir(const AValue: string);
    procedure SetRetentionDays(AValue: Integer);
    procedure WaitDispatchBelow(ABarrier: Int64);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Attaches an output handler. Does nothing if already attached.</summary>
    /// <param name="AHandler">Handler to attach. It lives while the manager holds the reference.</param>
    procedure AddHandler(const AHandler: ILogHandler);

    /// <summary>
    ///   Sends a clear notification to subscribers.
    /// </summary>
    procedure Clear;

    // Per-level shortcut methods
    /// <summary>Logs a message and optional tag at llDebug level.</summary>
    procedure Debug(const AText: string; const ATag: string = '');
    /// <summary>Logs a message and optional tag at llError level.</summary>
    procedure Error(const AText: string; const ATag: string = '');
    /// <summary>Logs a message and optional tag at llFatal level.</summary>
    procedure Fatal(const AText: string; const ATag: string = '');

    /// <summary>Calls <c>Flush</c> of all attached handlers; the file handler flushes down to disk.</summary>
    procedure Flush;

    /// <summary>Logs a message and optional tag at llInfo level.</summary>
    procedure Info(const AText: string; const ATag: string = '');

    /// <summary>
    ///   Records a log. Safe from any thread.
    /// </summary>
    /// <param name="AText">
    ///   Log message
    /// </param>
    /// <param name="ALevel">
    ///   Log level
    /// </param>
    /// <param name="ATag">
    ///   Category tag (optional)
    /// </param>
    procedure Log(const AText: string; ALevel: TLogLevel = llInfo; const ATag: string = ''); overload;
    /// <summary>Records a message together with detail (mainly JSON).</summary>
    /// <param name="AText">One-line message.</param>
    /// <param name="ADetail">Detail: if JSON, the log viewer shows it indented. May be multiline.</param>
    /// <param name="ADetailType">Detail format (<see cref="TLogEntry.DetailType"/>). The receiver decides if empty.</param>
    /// <param name="ALevel">Level.</param>
    /// <param name="ATag">Category tag.</param>
    /// <remarks>Warning: build and pass detail only when there is a receiver: check <c>Enabled(level)</c> before
    /// building large JSON.</remarks>
    procedure LogDetail(const AText, ADetail: string; ALevel: TLogLevel = llInfo; const ATag: string = '';
      const ADetailType: string = '');
    /// <summary>Records a message with binary detail, carried as base64 (<c>DetailType = 'binary'</c>), shown as hex.</summary>
    /// <param name="AText">One-line message.</param>
    /// <param name="ABytes">Detail bytes.</param>
    /// <param name="ALevel">Level.</param>
    /// <param name="ATag">Category tag.</param>
    procedure LogBytes(const AText: string; const ABytes: TBytes; ALevel: TLogLevel = llInfo; const ATag: string = '');
    /// <summary>Whether anything receives logs of that level: check before building a large detail (JSON).</summary>
    function  Enabled(ALevel: TLogLevel): Boolean;

    /// <summary>
    ///   Records a log with a format string.
    /// </summary>
    procedure Log(const AFmt: string; const AArgs: array of const; ALevel: TLogLevel = llInfo; const ATag: string = ''); overload;

    /// <summary>
    ///   Deletes log files older than RetentionDays.
    /// </summary>
    /// <returns>
    ///   Number of files deleted
    /// </returns>
    function PurgeOldLogs: Integer;

    /// <summary>Detaches an output handler. After return that handler is no longer called.</summary>
    /// <remarks>The handler is not closed; whether to close it is up to the one detaching.</remarks>
    /// <param name="AHandler">Handler to detach.</param>
    procedure RemoveHandler(const AHandler: ILogHandler);

    /// <summary>
    ///   Subscribes to log events.
    /// </summary>
    /// <param name="AHandler">
    ///   Handler receiving log entries
    /// </param>
    procedure Subscribe(AHandler: TLogEntryEvent);

    /// <summary>Logs a message and optional tag at llTrace level.</summary>
    procedure Trace(const AText: string; const ATag: string = '');

    /// <summary>
    ///   Unsubscribes from log events.
    /// </summary>
    /// <param name="AHandler">
    ///   Handler to remove
    /// </param>
    procedure Unsubscribe(AHandler: TLogEntryEvent);

    /// <summary>Logs a message and optional tag at llWarning level.</summary>
    procedure Warn(const AText: string; const ATag: string = '');

    /// <summary>Returns the shared log manager made by the class constructor.</summary>
    class property Instance: TLog read FInstance;

    /// <summary>
    ///   Returns the full path of the current log file.
    /// </summary>
    property CurrentFileName: string read GetCurrentFileName;

    /// <summary>
    ///   Whether file saving is enabled: attaches or detaches the built-in file handler.
    /// </summary>
    property FileEnabled: Boolean read FFileEnabled write SetFileEnabled;

    /// <summary>
    ///   Records only this level and above. Default: llTrace (records everything)
    /// </summary>
    property Level: TLogLevel read FLevel write FLevel;

    /// <summary>
    ///   Directory where log files are saved.
    ///   Setting it enables file saving automatically.
    ///   File names are generated daily in yyyymmdd.log form.
    /// </summary>
    property LogDir: string read GetLogDir write SetLogDir;

    /// <summary>
    ///   Log retention days. Log files older than this are deleted when PurgeOldLogs is called.
    ///   0 means no automatic deletion. Default: 0.
    /// </summary>
    property RetentionDays: Integer read GetRetentionDays write SetRetentionDays;
  end;

const
  AllLogLevels: TLogLevels = [llTrace, llDebug, llInfo, llWarning, llError, llFatal];

/// <summary>
///   Minimum output level. Only this level and above are output with OutputDebugString.
/// </summary>
var
  ODSLevel: TLogLevel = llDebug;

/// <summary>
///   OutputDebugString with a log level. Ignored if below ODSLevel.
/// </summary>
procedure ODS(ALevel: TLogLevel; const AFmt: string; const AArgs: array of const); overload;

resourcestring
  SLogSubscriberException = '[Log] 구독자 %d 이(가) 예외를 냈습니다: %s: %s';
  SLogHandlerException = '[Log] 핸들러 %d 이(가) 예외를 냈습니다: %s: %s';

implementation

{$REGION 'uses'}
uses
  System.Internal.OsApi,
  System.DateUtils,
  System.IOUtils,
  System.NetEncoding,
  System.Types,
  System.Utils,
  System.Lang;
{$ENDREGION}

const
  { what OsOpenAppend returns for a file it could not open }
  INVALID_HANDLE = THandle(-1);

{$REGION 'Standalone'}
procedure ODS(ALevel: TLogLevel; const AFmt: string; const AArgs: array of const);
begin
  {$IFDEF DEBUG}
  if ALevel >= ODSLevel then
    OsDebugOutput(ALevel.ToString + Format(AFmt, AArgs));
  {$ENDIF}
end;

/// AValue 를 ACount 자리 십진수로 P 에 쓰고(앞을 0 으로 채운다) 그 다음 자리를 돌려준다.
function PutDigits(P: PChar; AValue: Cardinal; ACount: Integer): PChar;
begin
  for var I := ACount - 1 downto 0 do
  begin
    P[I] := Char(Ord('0') + AValue mod 10);
    AValue := AValue div 10;
  end;
  Result := P + ACount;
end;

{$ENDREGION}

{$REGION 'TLogLevelHelper'}
function TLogLevelHelper.ToString: string;
begin
  case Self of
    llTrace:
      Result := 'TRACE';
    llDebug:
      Result := 'DEBUG';
    llInfo:
      Result := 'INFO';
    llWarning:
      Result := 'WARN';
    llError:
      Result := 'ERROR';
    llFatal:
      Result := 'FATAL';
  end;
end;
{$ENDREGION}

{$REGION 'TLogFileHandler'}
constructor TLogFileHandler.Create(const ALogDir: string; ARetentionDays: Integer);
begin
  inherited Create;

  FLock := TCriticalSection.Create;
  FHandle := INVALID_HANDLE;
  FLogDir := ALogDir;
  FHasDir := ALogDir <> '';
  FRetentionDays := ARetentionDays;
end;

destructor TLogFileHandler.Destroy;
begin
  CloseLocked;
  FLock.Free;

  inherited;
end;

class function TLogFileHandler.BuildLine(const AEntry: TLogEntry): string;
const
  // 다섯 칸에 왼쪽 맞춤 — 줄의 꼴은 「[yyyy-mm-dd hh:nn:ss.zzz] LEVEL [태그] 내용」이다.
  LEVEL_TEXT: array[TLogLevel] of string = ('TRACE', 'DEBUG', 'INFO ', 'WARN ', 'ERROR', 'FATAL');
  PREFIX_LEN = 35;   // '[' + 23 + '] ' + 5 + ' [' … '] '
var
  LYear, LMonth, LDay, LHour, LMin, LSec, LMSec: Word;
begin
  var LTagLen := Length(AEntry.Tag);
  var LTextLen := Length(AEntry.Text);
  // 상세는 메시지 뒤에 「 | 」 로 붙인다 — 파일은 한 건 한 줄이라 줄바꿈은 공백으로 편다.
  var LDetail := '';
  if AEntry.Detail <> '' then
  begin
    LDetail := ' | ';
    if AEntry.DetailType <> '' then
    begin
      LDetail := LDetail + '[' + AEntry.DetailType + '] ';
    end;

    LDetail := LDetail + AEntry.Detail.Replace(#13#10, ' ').Replace(#10, ' ').Replace(#13, ' ');
  end;

  var LDetailLen := Length(LDetail);
  SetLength(Result, PREFIX_LEN + LTagLen + LTextLen + LDetailLen + 2);

  DecodeDate(AEntry.Timestamp, LYear, LMonth, LDay);
  DecodeTime(AEntry.Timestamp, LHour, LMin, LSec, LMSec);

  var P := PChar(Pointer(Result));
  P^ := '[';
  P := PutDigits(P + 1, LYear, 4);
  P^ := '-';
  P := PutDigits(P + 1, LMonth, 2);
  P^ := '-';
  P := PutDigits(P + 1, LDay, 2);
  P^ := ' ';
  P := PutDigits(P + 1, LHour, 2);
  P^ := ':';
  P := PutDigits(P + 1, LMin, 2);
  P^ := ':';
  P := PutDigits(P + 1, LSec, 2);
  P^ := '.';
  P := PutDigits(P + 1, LMSec, 3);
  P[0] := ']';
  P[1] := ' ';
  Inc(P, 2);

  Move(Pointer(LEVEL_TEXT[AEntry.Level])^, P^, 5 * SizeOf(Char));
  Inc(P, 5);
  P[0] := ' ';
  P[1] := '[';
  Inc(P, 2);

  if LTagLen > 0 then
  begin
    Move(Pointer(AEntry.Tag)^, P^, LTagLen * SizeOf(Char));
    Inc(P, LTagLen);
  end;
  P[0] := ']';
  P[1] := ' ';
  Inc(P, 2);

  if LTextLen > 0 then
  begin
    Move(Pointer(AEntry.Text)^, P^, LTextLen * SizeOf(Char));
    Inc(P, LTextLen);
  end;

  if LDetailLen > 0 then
  begin
    Move(Pointer(LDetail)^, P^, LDetailLen * SizeOf(Char));
    Inc(P, LDetailLen);
  end;

  P[0] := #13;
  P[1] := #10;
end;

procedure TLogFileHandler.Close;
begin
  FLock.Enter;
  try
    CloseLocked;
    // 다음 줄이 오면 다시 열도록 날짜를 비운다.
    FCurrentDate := 0;
  finally
    FLock.Leave;
  end;
end;

procedure TLogFileHandler.CloseLocked;
begin
  if FHandle <> INVALID_HANDLE then
  begin
    FileClose(FHandle);
    FHandle := INVALID_HANDLE;
  end;
end;

procedure TLogFileHandler.Flush;
begin
  FLock.Enter;
  try
    if FHandle <> INVALID_HANDLE then
      OsFlushHandle(FHandle);
  finally
    FLock.Leave;
  end;
end;

function TLogFileHandler.GetCurrentFileName: string;
begin
  FLock.Enter;
  try
    if (FLogDir <> '') and (FCurrentDate > 0) then
      Result := TPath.Combine(FLogDir, FormatDateTime('yyyymmdd', FCurrentDate) + '.log')
    else
      Result := '';
  finally
    FLock.Leave;
  end;
end;

function TLogFileHandler.GetLogDir: string;
begin
  FLock.Enter;
  try
    Result := FLogDir;
  finally
    FLock.Leave;
  end;
end;

procedure TLogFileHandler.OpenLocked(ADate: TDate);
const
  UTF8_BOM: array[0..2] of Byte = ($EF, $BB, $BF);
begin
  CloseLocked;
  FCurrentDate := ADate;

  var LFileName := TPath.Combine(FLogDir, FormatDateTime('yyyymmdd', ADate) + '.log');
  var LEmpty := False;
  try
    if not TDirectory.Exists(FLogDir) then
      TDirectory.CreateDirectory(FLogDir);

    // 주의: 「붙여 쓰기」로 연다(OsOpenAppend). 그러면 OS 가 쓰기마다 파일 끝을 찾아 붙이므로,
    //   같은 파일에 쓰는 다른 프로세스와 줄이 겹치지 않는다(위치를 제 손에 든 핸들은 서로를 덮어쓴다).
    //   읽기·쓰기 공유를 허용한다 — 앱이 도는 동안에도 다른 프로세스가 오늘 로그를 읽을 수 있어야 한다.
    FHandle := OsOpenAppend(LFileName, LEmpty);
  except
    FHandle := INVALID_HANDLE;
  end;

  if FHandle = INVALID_HANDLE then
  begin
    FFailedDate := ADate;
  end
  else
  begin
    FFailedDate := 0;

    if LEmpty then
      FileWrite(FHandle, UTF8_BOM, SizeOf(UTF8_BOM));
  end;

  StartPurgeLocked;
end;

class function TLogFileHandler.PurgeDir(const ADir: string; ADays: Integer): Integer;
begin
  Result := 0;
  if (ADays <= 0) or (ADir = '') or not TDirectory.Exists(ADir) then
    Exit;

  var LCutoff := DateOf(Now) - ADays;

  // 주의: 로거 자신이라 여기서는 로그를 남길 수 없다(재진입). 목록을 못 읽으면 이번 정리를 건너뛴다.
  var LFiles: TStringDynArray;
  try
    LFiles := TDirectory.GetFiles(ADir, '*.log');
  except
    Exit;
  end;

  for var LFile in LFiles do
  begin
    // yyyymmdd 꼴만 우리 파일이다 — 다른 이름의 .log 는 건드리지 않는다.
    var LBase := TPath.GetFileNameWithoutExtension(LFile);
    if Length(LBase) <> 8 then
      Continue;

    var LYear, LMonth, LDay: Integer;
    var LDate: TDateTime;
    if not (TryStrToInt(Copy(LBase, 1, 4), LYear) and TryStrToInt(Copy(LBase, 5, 2), LMonth) and
      TryStrToInt(Copy(LBase, 7, 2), LDay) and TryEncodeDate(LYear, LMonth, LDay, LDate)) then
      Continue;

    if LDate < LCutoff then
    begin
      try
        TFile.Delete(LFile);
        Inc(Result);
      except
        // 지우지 못한 파일(다른 프로세스가 열어 둠)은 다음 정리 때 다시 본다.
      end;
    end;
  end;
end;

function TLogFileHandler.PurgeOldLogs: Integer;
begin
  Result := PurgeDir(LogDir, FRetentionDays);
end;

procedure TLogFileHandler.SetLogDir(const AValue: string);
begin
  FLock.Enter;
  try
    if FLogDir = AValue then
      Exit;

    CloseLocked;
    FLogDir := AValue;
    FHasDir := AValue <> '';
    FCurrentDate := 0;
    FFailedDate := 0;
  finally
    FLock.Leave;
  end;
end;

procedure TLogFileHandler.StartPurgeLocked;
begin
  // 날짜가 넘어갈 때마다 오므로 동시에 하나만 돈다 — 그러지 않으면 정리 스레드가 쌓인다.
  if (FRetentionDays <= 0) or (TInterlocked.CompareExchange(FPurgeRunning, 1, 0) <> 0) then
    Exit;

  var LDir := FLogDir;
  var LDays := FRetentionDays;
  // 정리가 도는 동안 핸들러가 사라지지 않게 참조를 쥔다.
  var LKeep: ILogHandler := Self;
  try
    TThread.CreateAnonymousThread(
      procedure
      begin
        try
          PurgeDir(LDir, LDays);
        finally
          TInterlocked.Exchange(FPurgeRunning, 0);
          LKeep := nil;
        end;
      end).Start;
  except
    TInterlocked.Exchange(FPurgeRunning, 0);
  end;
end;

procedure TLogFileHandler.Write(const AEntry: TLogEntry);
var
  LStack: array[0..1535] of Byte;
  LHeap: TBytes;
begin
  if not FHasDir then
    Exit;

  // 줄을 만들고 UTF-8 로 바꾸는 일은 잠금 밖에서 한다 — 잠금 안에는 쓰기 한 번만 남긴다.
  var LLine := BuildLine(AEntry);
  var LMax := Length(LLine) * 3;
  var LBuf: PByte;
  if LMax <= SizeOf(LStack) then
    LBuf := @LStack[0]
  else
  begin
    SetLength(LHeap, LMax);
    LBuf := @LHeap[0];
  end;

  var LBytes := Integer(UnicodeToUtf8Buffer(PAnsiChar(LBuf), LMax, PUnicodeChar(LLine), Length(LLine)));
  if LBytes <= 0 then
    Exit;

  var LDate: TDate := Trunc(AEntry.Timestamp);

  FLock.Enter;
  try
    if FLogDir = '' then
      Exit;

    if FHandle = INVALID_HANDLE then
    begin
      if FFailedDate = LDate then
        Exit;
      OpenLocked(LDate);
    end
    else
    // 주의: 날짜는 앞으로만 넘긴다. 자정 무렵에는 어제 시각을 든 줄이 오늘 줄 뒤에 도착하는데,
    //   그때마다 파일을 되돌려 열면 두 파일을 번갈아 여닫게 된다. 늦은 줄은 열려 있는 파일에 쓴다.
    if LDate > FCurrentDate then
      OpenLocked(LDate);

    if FHandle <> INVALID_HANDLE then
    begin
      // 쓰기 실패는 삼킨다 — 로그가 앱을 죽이면 안 된다.
      FileWrite(FHandle, LBuf^, LBytes);
    end;
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

{$REGION 'TLog'}
class constructor TLog.Create;
begin
  { kept to the end on purpose (the class destructor's note): it and all it holds are no leak }
  BeginExpectedMemoryLeaks;
  try
    FInstance := TLog.Create;
  finally
    EndExpectedMemoryLeaks;
  end;
end;

class destructor TLog.Destroy;
begin
  { 싱글톤을 의도적으로 해제하지 않는다 — finalization 시점에 워커 스레드가
    TLog.Log 안에서 FLock 을 잡고 있거나 대기 중이면, FLock.Free 가
    use-after-free/힙 손상을 일으킨다. 핸들러만 닫고 객체와 FLock 은
    프로세스 종료 시 OS 가 회수하게 둔다. FInstance 는 nil 로 만들지 않으므로
    종료 후 ODS/Instance 호출도 계속 안전하다. }
  if Assigned(FInstance) then
  begin
    FInstance.CloseHandlers;
  end;
end;

constructor TLog.Create;
begin
  inherited;

  FLock := TCriticalSection.Create;
  FActiveDispatch := TList<TLogDispatch>.Create;
  FFileHandler := TLogFileHandler.Create;
  FFileHandlerRef := FFileHandler;
  FLevel := llTrace;
  FFileEnabled := False;
end;

destructor TLog.Destroy;
begin
  var LHandlers: TArray<ILogHandler>;
  var LBarrier: Int64;
  FLock.Enter;
  try
    { 목록을 락 안에서 떼어 낸다 — 이후 Log() 는 받는 쪽이 없어 디스패치하지 않으므로(새 순번도 안 생김),
      이 시점의 마지막 순번 이하만 드레인하면 충분하다. }
    LHandlers := FHandlers;
    FHandlers := nil;
    FSubscribers := nil;
    FHasTargets := False;
    LBarrier := FDispatchSeq;
  finally
    FLock.Leave;
  end;

  { in-flight 디스패치(락 밖 invoke + finally 의 FLock 접근)가 끝난 뒤에 해제 —
    FLock.Free 가 진행 중 Log() 와 겹치는 것을 차단한다. }
  WaitDispatchBelow(LBarrier);

  for var I := 0 to High(LHandlers) do
  begin
    try
      LHandlers[I].Close;
    except
      // 닫다가 난 예외가 소멸을 막지 않게 한다.
    end;
  end;

  FFileHandlerRef := nil;
  FLock.Free;
  FActiveDispatch.Free;

  inherited;
end;

procedure TLog.AddHandler(const AHandler: ILogHandler);
begin
  if AHandler = nil then
    Exit;

  FLock.Enter;
  try
    for var I := 0 to High(FHandlers) do
    begin
      if FHandlers[I] = AHandler then
        Exit;
    end;

    FHandlers := FHandlers + [AHandler];
    FHasTargets := True;
  finally
    FLock.Leave;
  end;
end;

procedure TLog.Clear;
begin
  var LEntry: TLogEntry;
  LEntry.Timestamp := Now;
  LEntry.Level := llInfo;
  LEntry.Tag := '';
  LEntry.Text := '__CLEAR__';

  // 화면을 비우라는 알림이라 구독자에게만 간다 — 파일 같은 출력에는 남기지 않는다.
  Deliver(LEntry, False);
end;

procedure TLog.CloseHandlers;
begin
  var LHandlers: TArray<ILogHandler>;
  FLock.Enter;
  try
    LHandlers := FHandlers;
  finally
    FLock.Leave;
  end;

  for var I := 0 to High(LHandlers) do
  begin
    try
      LHandlers[I].Close;
    except
      // 종료 길이다 — 한 핸들러가 던져도 나머지는 닫는다.
    end;
  end;
end;

procedure TLog.Debug(const AText: string; const ATag: string);
begin
  Log(AText, llDebug, ATag);
end;

procedure TLog.Deliver(const AEntry: TLogEntry; AToHandlers: Boolean);
const
  STACK_TARGETS = 8;
type
  PPointerList = ^TPointerList;
  TPointerList = array[0..MaxInt div SizeOf(Pointer) - 1] of Pointer;
  PEventList = ^TEventList;
  TEventList = array[0..MaxInt div SizeOf(TLogEntryEvent) - 1] of TLogEntryEvent;
var
  LHandlerStack: array[0..STACK_TARGETS - 1] of Pointer;
  LHandlerHeap: TArray<Pointer>;
  LHandlers: PPointerList;
  LHandlerCount: Integer;
  LSubStack: array[0..STACK_TARGETS - 1] of TLogEntryEvent;
  LSubHeap: TArray<TLogEntryEvent>;
  LSubs: PEventList;
  LSubCount: Integer;
  LMySeq: Int64;
begin
  // 주의: 받는 쪽 목록을 <b>참조 카운트 없이</b> 제 스택으로 베낀다. 공유 배열이나 인터페이스의 참조 카운트를
  //   올리고 내리면, 여러 스레드가 같은 캐시 줄을 두고 다퉈 잠금보다 그것이 더 비싸진다.
  //   참조 없이 써도 되는 까닭: 뗀 핸들러는 이 디스패치(순번)가 끝날 때까지 FRetired 가 쥐고 있고,
  //   구독자는 Unsubscribe 가 같은 순번을 기다린 뒤에야 돌아간다.
  LHandlerCount := 0;
  LHandlers := @LHandlerStack;
  LSubs := @LSubStack;

  FLock.Enter;
  try
    if AToHandlers then
      LHandlerCount := Length(FHandlers);
    LSubCount := Length(FSubscribers);
    if (LHandlerCount = 0) and (LSubCount = 0) then
      Exit;

    if LHandlerCount > STACK_TARGETS then
    begin
      SetLength(LHandlerHeap, LHandlerCount);
      LHandlers := Pointer(LHandlerHeap);
    end;
    for var I := 0 to LHandlerCount - 1 do
      LHandlers[I] := Pointer(FHandlers[I]);

    if LSubCount > STACK_TARGETS then
    begin
      SetLength(LSubHeap, LSubCount);
      LSubs := Pointer(LSubHeap);
    end;
    for var I := 0 to LSubCount - 1 do
      LSubs[I] := FSubscribers[I];

    // 스냅샷과 같은 락 구간에서 순번·스레드ID 를 부여·활성 목록에 등록 — Unsubscribe/RemoveHandler/Destroy 가
    // 이 디스패치(배리어 이하)의 종료를 기다릴 수 있게 한다(받는 쪽 소유 객체가 콜백 중 해제되는 teardown UAF 방지).
    Inc(FDispatchSeq);
    LMySeq := FDispatchSeq;
    var LDispatch: TLogDispatch;
    LDispatch.Seq := LMySeq;
    LDispatch.ThreadId := System.GetCurrentThreadId;
    FActiveDispatch.Add(LDispatch);
  finally
    FLock.Leave;
  end;

  // 받는 쪽은 Lock 밖에서 부른다 — 받는 쪽 내부의 Lock 과 데드락 방지, 그리고 느린 출력 하나가 전부를 세우지 않게.
  try
    // 주의: 받는 쪽마다 따로 감싼다. 감싸지 않으면 둘이 함께 깨진다 —
    //   ① 예외가 로그 한 줄 남기려던 업무 코드로 올라간다. 부르는 쪽은 로깅이
    //      실패를 던질 수 있다고 생각하지 않으므로 엉뚱한 자리에서 터진다.
    //   ② 던진 것 「뒤」의 받는 쪽들이 통째로 건너뛰어진다. 파일·UI 는
    //      멀쩡한데 감사 기록만 조용히 비는 식이 된다.
    // 주의: 여기서 TLog 로 기록할 수 없다 — 그 길이 다시 이 디스패치로 들어온다.
    //   그래서 ODS(OutputDebugString, DEBUG 전용)로만 남기고 삼킨다.
    // 핸들러(파일 등)가 구독자(화면)보다 먼저다 — 구독자가 오래 걸려도 줄은 이미 남아 있다.
    for var I := 0 to LHandlerCount - 1 do
    begin
      try
        ILogHandler(LHandlers[I]).Write(AEntry);
      except
        on E: Exception do
        begin
          ODS(llError, SLogHandlerException, [I, E.ClassName, E.Message]);
        end;
      end;
    end;

    for var I := 0 to LSubCount - 1 do
    begin
      try
        LSubs[I](AEntry);
      except
        on E: Exception do
        begin
          ODS(llError, SLogSubscriberException,
            [I, E.ClassName, E.Message]);
        end;
      end;
    end;
  finally
    RemoveActiveDispatch(LMySeq);
  end;
end;

procedure TLog.Error(const AText: string; const ATag: string);
begin
  Log(AText, llError, ATag);
end;

procedure TLog.Fatal(const AText: string; const ATag: string);
begin
  Log(AText, llFatal, ATag);
end;

procedure TLog.Flush;
begin
  var LHandlers: TArray<ILogHandler>;
  FLock.Enter;
  try
    LHandlers := FHandlers;
  finally
    FLock.Leave;
  end;

  for var I := 0 to High(LHandlers) do
  begin
    try
      LHandlers[I].Flush;
    except
      on E: Exception do
      begin
        ODS(llError, SLogHandlerException, [I, E.ClassName, E.Message]);
      end;
    end;
  end;
end;

function TLog.GetCurrentFileName: string;
begin
  Result := FFileHandler.CurrentFileName;
end;

function TLog.GetLogDir: string;
begin
  Result := FFileHandler.LogDir;
end;

function TLog.GetRetentionDays: Integer;
begin
  Result := FFileHandler.RetentionDays;
end;

procedure TLog.Info(const AText: string; const ATag: string);
begin
  Log(AText, llInfo, ATag);
end;

procedure TLog.Log(const AText: string; ALevel: TLogLevel; const ATag: string);
begin
  // 받는 쪽이 없으면 시각도 읽지 않는다. 잠금 없이 읽으므로 막 붙은 핸들러는 한 줄쯤 놓칠 수 있다.
  if (ALevel < FLevel) or not FHasTargets then
    Exit;

  var LEntry: TLogEntry;
  LEntry.Timestamp := Now;
  LEntry.Level := ALevel;
  LEntry.Tag := ATag;
  LEntry.Text := AText;

  Deliver(LEntry, True);
end;

function TLog.Enabled(ALevel: TLogLevel): Boolean;
begin
  Result := (ALevel >= FLevel) and FHasTargets;
end;

procedure TLog.LogBytes(const AText: string; const ABytes: TBytes; ALevel: TLogLevel; const ATag: string);
begin
  // 받는 쪽이 없으면 인코딩하지 않는다.
  if (ALevel < FLevel) or not FHasTargets then
    Exit;

  var LEncoding := TBase64Encoding.Create(0);   // 0 = 줄바꿈 없이
  try
    LogDetail(AText, LEncoding.EncodeBytesToString(ABytes), ALevel, ATag, 'binary');
  finally
    LEncoding.Free;
  end;
end;

procedure TLog.LogDetail(const AText, ADetail: string; ALevel: TLogLevel; const ATag, ADetailType: string);
begin
  if (ALevel < FLevel) or not FHasTargets then
    Exit;

  var LEntry: TLogEntry;
  LEntry.Timestamp := Now;
  LEntry.Level := ALevel;
  LEntry.Tag := ATag;
  LEntry.Text := AText;
  LEntry.Detail := ADetail;
  LEntry.DetailType := ADetailType;

  Deliver(LEntry, True);
end;

procedure TLog.Log(const AFmt: string; const AArgs: array of const; ALevel: TLogLevel; const ATag: string);
begin
  // 버려질 줄은 서식화하지 않는다.
  if (ALevel < FLevel) or not FHasTargets then
    Exit;

  Log(Format(AFmt, AArgs), ALevel, ATag);
end;

function TLog.PurgeOldLogs: Integer;
begin
  Result := FFileHandler.PurgeOldLogs;
end;

procedure TLog.RemoveHandler(const AHandler: ILogHandler);
begin
  var LBarrier: Int64;
  FLock.Enter;
  try
    LBarrier := FDispatchSeq;

    var LNext: TArray<ILogHandler>;
    for var I := 0 to High(FHandlers) do
    begin
      if FHandlers[I] <> AHandler then
        LNext := LNext + [FHandlers[I]]
      else
      begin
        // 진행 중인 디스패치는 참조 없이 이 핸들러를 부른다 — 그것들이 끝날 때까지 여기서 쥐고 있는다.
        var LRetired: TLogRetired;
        LRetired.Barrier := LBarrier;
        LRetired.Handler := FHandlers[I];
        FRetired := FRetired + [LRetired];
      end;
    end;
    FHandlers := LNext;
    FHasTargets := (FHandlers <> nil) or (FSubscribers <> nil);
  finally
    FLock.Leave;
  end;

  // 떼기 전에 스냅샷된 디스패치가 이 핸들러를 아직 부르는 중일 수 있다 — 끝나기를 기다린다(Unsubscribe 와 같다).
  WaitDispatchBelow(LBarrier);

  var LFreed: TArray<ILogHandler>;
  FLock.Enter;
  try
    ReleaseRetiredLocked(LFreed);
  finally
    FLock.Leave;
  end;
end;

procedure TLog.SetFileEnabled(AValue: Boolean);
begin
  FLock.Enter;
  try
    if FFileEnabled = AValue then
      Exit;

    FFileEnabled := AValue;
  finally
    FLock.Leave;
  end;

  if AValue then
  begin
    AddHandler(FFileHandlerRef);
  end
  else
  begin
    RemoveHandler(FFileHandlerRef);
    FFileHandler.Close;
  end;
end;

procedure TLog.SetLogDir(const AValue: string);
begin
  FFileHandler.LogDir := AValue;

  if AValue <> '' then
    FileEnabled := True;
end;

procedure TLog.SetRetentionDays(AValue: Integer);
begin
  FFileHandler.RetentionDays := AValue;
end;

procedure TLog.Subscribe(AHandler: TLogEntryEvent);
begin
  if not Assigned(AHandler) then
    Exit;

  FLock.Enter;
  try
    for var I := 0 to High(FSubscribers) do
    begin
      if (TMethod(FSubscribers[I]).Code = TMethod(AHandler).Code) and
        (TMethod(FSubscribers[I]).Data = TMethod(AHandler).Data) then
        Exit;
    end;

    FSubscribers := FSubscribers + [AHandler];
    FHasTargets := True;
  finally
    FLock.Leave;
  end;
end;

procedure TLog.Trace(const AText: string; const ATag: string);
begin
  Log(AText, llTrace, ATag);
end;

procedure TLog.Unsubscribe(AHandler: TLogEntryEvent);
begin
  var LBarrier: Int64;
  FLock.Enter;
  try
    var LNext: TArray<TLogEntryEvent>;
    for var I := 0 to High(FSubscribers) do
    begin
      if (TMethod(FSubscribers[I]).Code <> TMethod(AHandler).Code) or
        (TMethod(FSubscribers[I]).Data <> TMethod(AHandler).Data) then
        LNext := LNext + [FSubscribers[I]];
    end;
    FSubscribers := LNext;
    FHasTargets := (FHandlers <> nil) or (FSubscribers <> nil);
    { 제거와 같은 락 구간에서 배리어를 확정 — 이후 시작되는 디스패치는 이 핸들러를 스냅샷에
      포함하지 않으므로(이미 제거됨), 배리어 이하 디스패치만 기다리면 충분하다. }
    LBarrier := FDispatchSeq;
  finally
    FLock.Leave;
  end;

  { quiescence 보장: 제거 이전에 스냅샷된 디스패치(락 밖 invoke)가 다른 스레드에서 이 핸들러를
    아직 호출 중일 수 있다. 배리어 이하 디스패치가 끝날 때까지 대기해, 반환 후 호출자가 핸들러
    소유 객체(폼 등)를 안전하게 해제할 수 있게 한다 — 구독자 소멸자 teardown UAF 의 근본 차단.
    전역 카운터가 아니라 시퀀스 배리어라, 다중 스레드 지속 로깅 중에도 새 디스패치(배리어 초과)에
    막히지 않고 확실히 드레인된다. }
  WaitDispatchBelow(LBarrier);
end;

function TLog.HasDispatchAtOrBelow(ABarrier: Int64): Boolean;
begin
  { 배리어 이하 순번의 '타 스레드' 디스패치가 아직 활성인지(FLock 보호). 자기 스레드 항목은 제외 —
    콜백 안에서의 Unsubscribe(재진입) 시 자기 자신을 기다리는 데드락 방지. }
  Result := False;
  var LSelf := System.GetCurrentThreadId;
  FLock.Enter;
  try
    for var LItem in FActiveDispatch do
    begin
      if (LItem.ThreadId <> LSelf) and (LItem.Seq <= ABarrier) then
      begin
        Result := True;
        Break;
      end;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TLog.RemoveActiveDispatch(ASeq: Int64);
begin
  { 자기 디스패치 순번을 활성 목록에서 제거(FLock 보호) — Deliver 의 finally 에서 호출. }
  // 주의: 풀려난 핸들러는 락을 놓은 뒤에 놓는다 — 마지막 참조면 여기서 소멸자가 돌고, 그것을 락 안에서 돌리면
  //   소멸자가 TLog 를 건드릴 때 얽힌다.
  var LFreed: TArray<ILogHandler>;
  FLock.Enter;
  try
    for var LIndex := FActiveDispatch.Count - 1 downto 0 do
    begin
      if FActiveDispatch[LIndex].Seq = ASeq then
      begin
        FActiveDispatch.Delete(LIndex);
        Break;
      end;
    end;

    if FRetired <> nil then
      ReleaseRetiredLocked(LFreed);
  finally
    FLock.Leave;
  end;
end;

procedure TLog.ReleaseRetiredLocked(var AFreed: TArray<ILogHandler>);
begin
  // 뗀 핸들러 가운데, 그것을 부르고 있을 수 있는 디스패치(배리어 이하 순번)가 하나도 남지 않은 것을 풀어 준다.
  if FRetired = nil then
    Exit;

  var LOldest: Int64 := High(Int64);
  for var LItem in FActiveDispatch do
  begin
    if LItem.Seq < LOldest then
      LOldest := LItem.Seq;
  end;

  var LKeep: TArray<TLogRetired>;
  for var I := 0 to High(FRetired) do
  begin
    if FRetired[I].Barrier < LOldest then
      AFreed := AFreed + [FRetired[I].Handler]
    else
      LKeep := LKeep + [FRetired[I]];
  end;
  FRetired := LKeep;
end;

procedure TLog.WaitDispatchBelow(ABarrier: Int64);
begin
  { 배리어 이하 in-flight 디스패치가 모두 끝날 때까지 폴링(상한 2초). 통상 0회 대기.
    자기 스레드 항목은 HasDispatchAtOrBelow 가 제외하므로, 콜백 안에서의 Unsubscribe(재진입)도
    자기 자신을 기다리지 않는다. 상한 초과 시 대기 없이 돌아간다 — 느린 구독자가
    종료를 무한 블로킹하지 않게. }
  var LDeadline := GetTickCount64 + 2000;
  while HasDispatchAtOrBelow(ABarrier) do
  begin
    if GetTickCount64 >= LDeadline then
    begin
      Break;
    end;

    Sleep(1);
  end;
end;

procedure TLog.Warn(const AText: string; const ATag: string);
begin
  Log(AText, llWarning, ATag);
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
procedure WriteExitNoteToLog(const AText: string);
begin
  { the file only: who subscribed to the log (a window) is gone }
  if not Assigned(TLog.Instance) or not Assigned(TLog.Instance.FFileHandler) or not TLog.Instance.FFileEnabled then
    Exit;

  var LEntry: TLogEntry := Default(TLogEntry);
  LEntry.Timestamp := Now;
  LEntry.Level := llWarning;
  LEntry.Tag := 'Exit';
  LEntry.Text := AText;
  TLog.Instance.FFileHandler.Write(LEntry);
  TLog.Instance.FFileHandler.Close;
end;

var
  LogResStrings: array[0..1] of TResStringItem;

initialization
  LogResStrings[0].Res := @SLogSubscriberException; LogResStrings[0].Name := 'SLogSubscriberException';
  LogResStrings[1].Res := @SLogHandlerException; LogResStrings[1].Name := 'SLogHandlerException';
  RegisterLangStrings('System.Log', LogResStrings);
  { it stays set: the note comes when units are being finalized, and TLog.Instance is never freed }
  ExitNoteProc := WriteExitNoteToLog;

finalization
  UnregisterLangStrings(LogResStrings);

end.
