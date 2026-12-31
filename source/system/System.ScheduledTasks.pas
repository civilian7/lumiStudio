/// <summary>
///   Registers, edits, runs and deletes the app's tasks in the Windows Task Scheduler. Other tasks can only be viewed.
/// </summary>
/// <remarks>
///   <code>
///   var Task := TScheduledTask.Create('Nightly backup', 'C:\Program Files\MyApp\backup.exe', '--all');
///   Task.AddTrigger(TTaskTrigger.Daily(EncodeTime(2, 0, 0, 0)));
///   TScheduledTasks.Save(Task);
///   </code>
///   <para>Own folder. Only tasks under <see cref="TScheduledTasks.Folder"/> (default <c>\Company\App</c>, from
///   <c>TAppInfo</c>) can be created, changed, run and deleted. A name is a name within this folder, and one starting
///   with <c>\</c> is a full path.</para>
///   <para>Defaults that differ from Windows. Unless told otherwise, Windows does not start on battery, stops
///   after 72 hours, runs at low priority and skips what was missed because the PC was off. Here tasks run on battery
///   too, have no time limit, run at normal priority, and what was missed runs once after power-on. Change with the
///   fields of <see cref="TScheduledTask"/>.</para>
///   <para>Administrator rights. Only an administrator can register tasks with any of: at computer startup, at
///   logon of any user, highest privileges, run without logon (<c>tlWithoutPassword</c>), service account, another
///   user. Without rights the text of <see cref="EScheduledTask"/> says why (<c>ErrorCode</c> 5).</para>
///   <para>Threads. Callable from any thread, without preparing COM beforehand.</para>
/// </remarks>
unit System.ScheduledTasks;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.TimeSpan,
  System.EventLog;
{$ENDREGION}

type
  /// <summary>Exception when a task cannot be handled. <c>ErrorCode</c> is a Windows error code or HRESULT.</summary>
  EScheduledTask = class(EOSError);

  /// <summary>Kind of trigger. <c>tkOther</c> is a trigger this unit does not make (idle, session lock …).</summary>
  TTaskTriggerKind = (tkOnce, tkDaily, tkWeekly, tkMonthly, tkMonthlyWeekday, tkLogon, tkStartup, tkEvent, tkOther);

  TTaskWeekday = (twSunday, twMonday, twTuesday, twWednesday, twThursday, twFriday, twSaturday);
  TTaskWeekdays = set of TTaskWeekday;

  /// <summary>Which weekday of the month.</summary>
  TTaskWeek = (tnFirst, tnSecond, tnThird, tnFourth, tnLast);
  TTaskWeeks = set of TTaskWeek;

  TTaskDays = set of 1..31;
  TTaskMonths = set of 1..12;

const
  EVERY_MONTH = [1..12];

type
  /// <summary>One trigger. Make with a <c>class function</c> and edit fields if needed.</summary>
  /// <remarks>Times are this PC's time. Given only a time (date 0), it starts from the next occurrence of that time.</remarks>
  TTaskTrigger = record
    Kind: TTaskTriggerKind;
    Enabled: Boolean;
    /// <summary>From this time on. In time-based triggers it is also the run time. In others 0 means immediately.</summary>
    StartAt: TDateTime;
    /// <summary>Until this time. 0 means no end.</summary>
    EndAt: TDateTime;
    /// <summary>Every how many days (<c>tkDaily</c>) or weeks (<c>tkWeekly</c>).</summary>
    Every: Integer;
    Weekdays: TTaskWeekdays;
    Weeks: TTaskWeeks;
    /// <summary>Days of the month. Months without that day are skipped. The last day is <c>LastDay</c>.</summary>
    Days: TTaskDays;
    LastDay: Boolean;
    Months: TTaskMonths;
    /// <summary>User logging on. If empty, the user who runs the task.</summary>
    User: string;
    /// <summary>Whoever logs on. Only an administrator can register it.</summary>
    AnyUser: Boolean;
    /// <summary>Condition on the event log (Windows query XML).</summary>
    EventQuery: string;
    /// <summary>Time to wait after logon, startup or an event.</summary>
    Delay: TTimeSpan;
    /// <summary>In time-based triggers, delays to any moment within this. Keeps many PCs from hitting the server at once.</summary>
    RandomDelay: TTimeSpan;
    /// <summary>Repeat interval after running (1 minute to 31 days). 0 means no repeat.</summary>
    RepeatEvery: TTimeSpan;
    /// <summary>How long it repeats. 0 means forever.</summary>
    RepeatFor: TTimeSpan;
    /// <summary>When repetition ends, stops the running one too.</summary>
    StopAfterRepeat: Boolean;

    /// <summary>Once.</summary>
    /// <exception cref="EArgumentException">A past time; it would never run.</exception>
    class function Once(AAt: TDateTime): TTaskTrigger; static;
    /// <summary>Daily, or every some days.</summary>
    class function Daily(AAt: TDateTime; AEveryDays: Integer = 1): TTaskTrigger; static;
    /// <summary>Weekly on these weekdays, or every some weeks.</summary>
    class function Weekly(AAt: TDateTime; AWeekdays: TTaskWeekdays; AEveryWeeks: Integer = 1): TTaskTrigger; static;
    /// <summary>Monthly on these days. On the last day too if <c>ALastDay</c>.</summary>
    class function Monthly(AAt: TDateTime; ADays: TTaskDays; ALastDay: Boolean = False): TTaskTrigger; static;
    /// <summary>The last day of each month.</summary>
    class function MonthEnd(AAt: TDateTime): TTaskTrigger; static;
    /// <summary>The nth weekday of the month: <c>MonthlyWeekday(T, [tnSecond], [twTuesday])</c> is the second Tuesday.</summary>
    class function MonthlyWeekday(AAt: TDateTime; AWeeks: TTaskWeeks; AWeekdays: TTaskWeekdays): TTaskTrigger; static;
    /// <summary>Forever at this interval from now. The first run is after one interval.</summary>
    class function Interval(const AEvery: TTimeSpan): TTaskTrigger; static;
    /// <summary>When the user who runs the task logs on.</summary>
    class function Logon: TTaskTrigger; static;
    /// <summary>Whoever logs on. Only an administrator can register it.</summary>
    class function AnyLogon: TTaskTrigger; static;
    /// <summary>At computer startup. Only an administrator can register it.</summary>
    class function Startup: TTaskTrigger; static;
    /// <summary>When an event matching this condition is logged. Uses source, level, event number. <c>Security</c> log for administrators only.</summary>
    class function OnEvent(const AQuery: TEventQuery): TTaskTrigger; static;
  end;

  /// <summary>As whom and when it can run. <c>tlOther</c> is a way this unit does not make (group …).</summary>
  TTaskLogon = (
    /// <summary>Only while the user is logged on. Can show windows. Needs no password or administrator.</summary>
    tlInteractive,
    /// <summary>Even without logon, without storing a password (S4U). Cannot use network shares or encrypted files (EFS). No windows are visible.</summary>
    tlWithoutPassword,
    /// <summary>Even without logon, Windows keeps the password. Can use the network. Must be saved again if the password changes.</summary>
    tlPassword,
    /// <summary><c>SYSTEM</c>, <c>LOCAL SERVICE</c>, <c>NETWORK SERVICE</c>. No windows are visible.</summary>
    tlService,
    tlOther
  );

  /// <summary>When the next run comes while still running.</summary>
  TTaskOverlap = (
    /// <summary>Skips the new one.</summary>
    toSkipNew,
    toRunBoth,
    /// <summary>Waits for it to end, then runs.</summary>
    toQueueNew,
    toStopOld
  );

  /// <summary>Definition of one task. Make with <see cref="Create"/> so that defaults are filled.</summary>
  TScheduledTask = record
    /// <summary>Name within the folder.</summary>
    Name: string;
    Description: string;
    /// <summary>Executable. Do not add quotes even with spaces. Put arguments separately in <c>Arguments</c>.</summary>
    FileName: string;
    /// <summary>Arguments joined in one line. Wrap arguments with spaces using <c>System.Process.QuoteArg</c>.</summary>
    Arguments: string;
    /// <summary>Start folder. <c>System32</c> if empty.</summary>
    WorkFolder: string;
    /// <summary>Triggers. Runs if any matches. If empty, runs only through <see cref="TScheduledTasks.Run"/>.</summary>
    Triggers: TArray<TTaskTrigger>;

    Logon: TTaskLogon;
    /// <summary>Account to run as (<c>domain\user</c>). The current user if empty.</summary>
    User: string;
    /// <summary>With highest privileges. Administrators only. Do not use for executables in folders other users can modify.</summary>
    Highest: Boolean;

    Enabled: Boolean;
    Hidden: Boolean;
    /// <summary>Starts on a PC running on battery too. Default True (Windows: False).</summary>
    StartOnBattery: Boolean;
    /// <summary>Continues even if it switches to battery while running. Default True (Windows: False).</summary>
    KeepOnBattery: Boolean;
    /// <summary>Runs once after power-on what was missed while the PC was off. Default True (Windows: False). Windows starts it a few minutes later.</summary>
    RunMissed: Boolean;
    /// <summary>Stops after this time. Default 0, no limit (Windows: 72 hours).</summary>
    TimeLimit: TTimeSpan;
    Overlap: TTaskOverlap;
    /// <summary>0 (highest) to 10. Default 5, normal (Windows: 7, below normal with slow disk too).</summary>
    Priority: Integer;

    class function Create(const AName, AFileName: string; const AArguments: string = ''): TScheduledTask; static;
    procedure AddTrigger(const ATrigger: TTaskTrigger);
  end;

  /// <summary>Current state. <c>tsUnknown</c> means it could not be obtained.</summary>
  TTaskState = (tsUnknown, tsDisabled, tsQueued, tsReady, tsRunning);

  /// <summary>Meaning of a run result.</summary>
  TTaskOutcome = (
    /// <summary>Never run yet. Not a failure.</summary>
    roNotRun,
    roRunning,
    roQueued,
    /// <summary>The program ended with 0.</summary>
    roSucceeded,
    /// <summary>The program ended with a non-zero code. The program decides what it means.</summary>
    roExitCode,
    /// <summary>Stopped, or stopped for exceeding the time limit.</summary>
    roStopped,
    /// <summary>The program could not be started: file missing, no rights, or logon failed.</summary>
    roNotStarted
  );

  /// <summary>Result of the last run.</summary>
  /// <remarks>Windows keeps the result as a single number. A program ending with a code like <c>$8007xxxx</c> cannot be
  /// told apart from failing to start.</remarks>
  TTaskResult = record
    Outcome: TTaskOutcome;
    /// <summary>The value Windows kept, as is. The program's exit code if <c>roExitCode</c>.</summary>
    Code: Cardinal;
    class function Decode(ACode: Cardinal): TTaskResult; static;
    /// <summary>Text to show.</summary>
    function Text: string;
  end;

  /// <summary>One registered task.</summary>
  TScheduledTaskInfo = record
    /// <summary>Full path joining folder and name.</summary>
    Path: string;
    State: TTaskState;
    /// <summary>Next run time. 0 if none is set (logon trigger, disabled …).</summary>
    NextRun: TDateTime;
    /// <summary>Last run time. 0 if never run.</summary>
    LastRun: TDateTime;
    LastResult: TTaskResult;
    /// <summary>Number of missed runs.</summary>
    MissedRuns: Integer;
    /// <summary>Definition. If <c>DefinitionError</c> is non-zero, all but the name is empty, meaning "unknown", not "none".</summary>
    Task: TScheduledTask;
    DefinitionError: Cardinal;
    /// <summary>
    ///   Things the task has that <c>Task</c> could not hold, by Task Scheduler names (<c>RunOnlyIfIdle</c> …). Saving
    ///   again a task where this is not empty loses them.
    /// </summary>
    NotShown: TArray<string>;
  end;

  /// <summary>Registering, querying and running tasks.</summary>
  TScheduledTasks = class
  strict private
    class var FFolder: string;
    class function GetFolder: string; static;
    class procedure SetFolder(const AValue: string); static;
  public
    /// <summary>Tasks of this folder, including hidden ones.</summary>
    /// <param name="AFolder">Own folder if empty. <c>\</c> is the root folder.</param>
    /// <param name="ASubfolders">Those of subfolders too.</param>
    /// <returns>Empty array if the own folder does not exist yet. Exception if another folder does not exist.</returns>
    /// <remarks>Windows silently leaves out tasks you have no right to see. Run as administrator to see all.</remarks>
    class function List(const AFolder: string = ''; ASubfolders: Boolean = False): TArray<TScheduledTaskInfo>; static;
    /// <summary>Finds one task. False if none, exception if it cannot be viewed.</summary>
    class function Find(const ATask: string; out AInfo: TScheduledTaskInfo): Boolean; static;
    class function Exists(const ATask: string): Boolean; static;

    /// <summary>Registers a task, replacing one of the same name. Creates the folder if missing.</summary>
    /// <param name="APassword">Only for <c>tlPassword</c>. Passed straight to Windows and not kept.</param>
    class procedure Save(const ATask: TScheduledTask; const APassword: string = ''); static;
    /// <summary>Deletes a task, and the folder if it becomes empty. A running program is not stopped.</summary>
    /// <returns>True if deleted, False if there was no such task.</returns>
    class function Delete(const ATask: string): Boolean; static;
    /// <summary>Turns on and off. A disabled task runs neither when triggers match nor by <see cref="Run"/>.</summary>
    class procedure Enable(const ATask: string; AEnabled: Boolean = True); static;
    /// <summary>Runs now.</summary>
    /// <param name="ATimeoutMs">Time to wait for it to end. If 0, only asks to start and returns. Do not wait on the
    /// UI thread.</param>
    /// <returns>The result if waited and ended. <c>roRunning</c> if still running, and the task keeps running.</returns>
    class function Run(const ATask: string; ATimeoutMs: Cardinal = 0): TTaskResult; static;
    /// <summary>Stops the running one. Returns as is if not running.</summary>
    class procedure Stop(const ATask: string); static;

    /// <summary>
    ///   Folder that may be changed. If not set, <c>\Company\Title</c> of <c>TAppInfo</c>. When several programs of one
    ///   product handle tasks together, set all to the same value. An empty string restores the default.
    /// </summary>
    /// <exception cref="EArgumentException">The root folder, under <c>\Microsoft</c>, or an invalid name</exception>
    class property Folder: string read GetFolder write SetFolder;
  end;

resourcestring
  STasksFailed = '작업 "%s": %s';
  STasksDenied = '작업 "%s": 권한이 없습니다. 관리자로 실행해야 할 수 있습니다.';
  STasksDeniedFor = '작업 "%s": 권한이 없습니다. 다음은 관리자로 실행해야 등록할 수 있습니다: %s';
  STasksServiceFailed = '작업 스케줄러에 연결하지 못했습니다: %s';
  STasksNotOwn = '작업 "%s": 앱의 폴더 "%s" 밖의 작업은 바꿀 수 없습니다.';
  STasksBadName = '작업이나 폴더의 이름으로 쓸 수 없습니다: "%s". 빈 이름과 / : * ? " < > | 는 쓸 수 없습니다.';
  STasksBadFolder = '앱의 폴더로 쓸 수 없습니다: "%s". \회사\앱 처럼 \ 로 시작하고 \Microsoft 아래가 아닌 폴더를 정하세요.';
  STasksNoFileName = '작업 "%s": 실행 파일을 정하지 않았습니다.';
  STasksOnceInPast = '한 번 실행할 시각이 지났습니다: %s';
  STasksBadInterval = '간격은 1 이상이어야 합니다: %d';
  STasksBadRepeat = '작업 "%s": 반복 간격은 1분부터 31일까지입니다.';
  STasksTriggerIncomplete = '작업 "%s": 실행 조건 %d에 요일, 날짜, 달 또는 이벤트 조건이 없습니다.';
  STasksTriggerOther = '작업 "%s": 실행 조건 %d은(는) 여기서 저장할 수 없는 종류입니다.';
  STasksLogonOther = '작업 "%s": 여기서 저장할 수 없는 로그온 방식입니다.';
  STasksPasswordNeeded = '작업 "%s": 암호를 보관하는 방식(tlPassword)에는 암호가 필요합니다.';
  STasksPasswordUnused = '작업 "%s": 암호는 tlPassword 방식에서만 씁니다.';
  STasksServiceUser = '작업 "%s": 서비스 계정을 정하지 않았습니다(SYSTEM, LOCAL SERVICE, NETWORK SERVICE).';
  STasksReasonStartup = '컴퓨터를 시작할 때 실행';
  STasksReasonAnyLogon = '다른 사용자가 로그온할 때 실행';
  STasksReasonSecurity = 'Security 이벤트 기록으로 실행';
  STasksReasonHighest = '가장 높은 권한';
  STasksReasonWithoutLogon = '로그온하지 않아도 실행';
  STasksReasonService = '서비스 계정';
  STasksReasonOtherUser = '다른 사용자의 계정';
  STaskResultNotRun = '아직 실행하지 않음';
  STaskResultRunning = '실행 중';
  STaskResultQueued = '실행 대기 중';
  STaskResultSucceeded = '성공';
  STaskResultExitCode = '프로그램의 종료 코드 %d';
  STaskResultStopped = '중지됨';
  STaskResultNotStarted = '시작하지 못함: %s';

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.StrUtils,
  System.AppInfo,
  System.Lang,
  Winapi.Windows,
  Win32.Foundation,
  Win32.Security,
  Win32.Security.Authorization,
  Win32.System.Com,
  Win32.System.Variant,
  Win32.System.Threading,
  Win32.System.TaskScheduler;
{$ENDREGION}

const
  CLSID_TASK_SCHEDULER: TGUID = '{0F87369F-A4E5-4CFC-BD3E-73E6154572DD}';

  { Windows 가 한 번도 실행하지 않은 작업의 마지막 실행 시각으로 주는 1999-11-30 }
  NEVER_RUN_BEFORE = 36494 + 1;

  WAIT_STEP_MS = 50;
  { 도는 것이 끝난 뒤 결과가 적히기까지 }
  RESULT_WAIT_MS = 3000;

  OVERLAPS: array[TTaskOverlap] of TASK_INSTANCES_POLICY = (TASK_INSTANCES_IGNORE_NEW, TASK_INSTANCES_PARALLEL,
    TASK_INSTANCES_QUEUE, TASK_INSTANCES_STOP_EXISTING);

  LOGONS: array[tlInteractive..tlService] of TASK_LOGON_TYPE = (TASK_LOGON_INTERACTIVE_TOKEN, TASK_LOGON_S4U,
    TASK_LOGON_PASSWORD, TASK_LOGON_SERVICE_ACCOUNT);

  TRIGGER_TYPES: array[tkOnce..tkEvent] of TASK_TRIGGER_TYPE2 = (TASK_TRIGGER_TIME, TASK_TRIGGER_DAILY,
    TASK_TRIGGER_WEEKLY, TASK_TRIGGER_MONTHLY, TASK_TRIGGER_MONTHLYDOW, TASK_TRIGGER_LOGON, TASK_TRIGGER_BOOT,
    TASK_TRIGGER_EVENT);

{$REGION '오류'}
{ HRESULT 가 감싼 Windows 오류 코드. 아니면 HRESULT 그대로. }
function CodeOf(AResult: HRESULT): Cardinal;
begin
  Result := Cardinal(AResult);
  if Result and $FFFF0000 = $80070000 then
    Result := Result and $FFFF;
end;

function IsMissing(AResult: HRESULT): Boolean;
begin
  var Code := CodeOf(AResult);
  Result := (Code = ERROR_FILE_NOT_FOUND) or (Code = ERROR_PATH_NOT_FOUND);
end;

{ 스케줄러가 남긴 자세한 까닭("(7,26):Subscription:...") }
function ErrorDetail: string;
begin
  Result := '';
  var Info: IErrorInfo := nil;
  if (GetErrorInfo(0, Info) <> S_OK) or (Info = nil) then
    Exit;

  var Raw: BSTR := nil;
  if (Info.GetDescription(Raw) = S_OK) and (Raw <> nil) then
    Result := string(Raw).Trim;
  SysFreeString(Raw);
end;

function ErrorText(AResult: HRESULT): string;
begin
  Result := SysErrorMessage(Integer(CodeOf(AResult))).Trim;
  if Result = '' then
    Result := '0x' + IntToHex(Cardinal(AResult), 8);
end;

procedure RaiseText(const AText: string; AResult: HRESULT);
begin
  var Error := EScheduledTask.Create(AText);
  Error.ErrorCode := Integer(CodeOf(AResult));
  raise Error;
end;

procedure RaiseTask(const APath: string; AResult: HRESULT);
begin
  if CodeOf(AResult) = ERROR_ACCESS_DENIED then
    RaiseText(SRes(@STasksDenied, [APath]), AResult);

  var Text := ErrorText(AResult);
  var Detail := ErrorDetail;
  if Detail.StartsWith('(') then
    Text := Text + ' ' + Detail;
  RaiseText(SRes(@STasksFailed, [APath, Text]), AResult);
end;

procedure Check(const APath: string; AResult: HRESULT);
begin
  if AResult < 0 then
    RaiseTask(APath, AResult);
end;
{$ENDREGION}

{$REGION 'COM 의 값'}
{ 호출하는 문장이 끝날 때까지 산다. 빈 글은 nil 이고 BSTR 에서는 빈 글과 같다. }
function Bs(const AText: WideString): BSTR;
begin
  Result := BSTR(Pointer(AText));
end;

function TakeText(var ARaw: BSTR): string;
begin
  Result := '';
  if ARaw <> nil then
    SetString(Result, PWideChar(ARaw), SysStringLen(ARaw));
  SysFreeString(ARaw);
  ARaw := nil;
end;

function Vb(AValue: Boolean): VARIANT_BOOL;
begin
  Result := VARIANT_BOOL(0);
  if AValue then
    Result := VARIANT_BOOL(-1);
end;

{ AText 가 사는 동안만 쓴다 }
function TextVariant(const AText: WideString): VARIANT_;
begin
  Result := Default(VARIANT_);
  if AText = '' then
    Exit;
  Result.vt := VT_BSTR;
  Result.bstrVal := BSTR(Pointer(AText));
end;

function IndexVariant(AIndex: Integer): VARIANT_;
begin
  Result := Default(VARIANT_);
  Result.vt := VT_I4;
  Result.lVal := AIndex;
end;

{ 시간의 길이: ISO 8601 의 P1DT2H3M4S }
function SpanText(const ASpan: TTimeSpan): string;
begin
  var Seconds := ASpan.Ticks div TTimeSpan.TicksPerSecond;
  if Seconds <= 0 then
    Exit('PT0S');

  Result := 'P';
  if Seconds >= 86400 then
    Result := Result + (Seconds div 86400).ToString + 'D';
  Seconds := Seconds mod 86400;
  if Seconds = 0 then
    Exit;

  Result := Result + 'T';
  if Seconds >= 3600 then
    Result := Result + (Seconds div 3600).ToString + 'H';
  if Seconds mod 3600 >= 60 then
    Result := Result + (Seconds mod 3600 div 60).ToString + 'M';
  if Seconds mod 60 > 0 then
    Result := Result + (Seconds mod 60).ToString + 'S';
end;

{ 달은 30일, 해는 365일로 센다: 길이만으로는 정해지지 않는다 }
function SpanOf(const AText: string): TTimeSpan;
begin
  var Seconds: Int64 := 0;
  var Number: Int64 := 0;
  var InTime := False;
  for var Symbol in AText do
  begin
    case Symbol of
      '0'..'9': Number := Number * 10 + Ord(Symbol) - Ord('0');
      'T': InTime := True;
      'Y': Inc(Seconds, Number * 365 * 86400);
      'W': Inc(Seconds, Number * 7 * 86400);
      'D': Inc(Seconds, Number * 86400);
      'H': Inc(Seconds, Number * 3600);
      'M': Inc(Seconds, Number * (if InTime then 60 else 30 * 86400));
      'S': Inc(Seconds, Number);
      { 초의 소수는 버린다 }
      '.': Break;
    end;
    if not CharInSet(Symbol, ['0'..'9']) then
      Number := 0;
  end;
  if AText.Contains('.') then
    Inc(Seconds, Number);
  Result := TTimeSpan.FromTicks(Seconds * TTimeSpan.TicksPerSecond);
end;

function TimeText(ATime: TDateTime): string;
begin
  Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', ATime);
end;

{ 시간대가 적혀 있지 않으면 이 PC 의 시간이다 }
function TimeOf(const AText: string): TDateTime;
begin
  Result := 0;
  if AText.Length < 19 then
    Exit;

  if AText.EndsWith('Z') or (AText.IndexOfAny(['+', '-'], 19) >= 0) then
  begin
    if not TryISO8601ToDate(AText, Result, False) then
      Result := 0;
    Exit;
  end;

  var Parts: array[0..5] of Integer;
  const Starts: array[0..5] of Integer = (1, 6, 9, 12, 15, 18);
  for var I := 0 to 5 do
    Parts[I] := StrToIntDef(Copy(AText, Starts[I], if I = 0 then 4 else 2), -1);
  if not TryEncodeDateTime(Word(Parts[0]), Word(Parts[1]), Word(Parts[2]), Word(Parts[3]), Word(Parts[4]),
    Word(Parts[5]), 0, Result) then
    Result := 0;
end;
{$ENDREGION}

{$REGION '계정'}
function CurrentSid: TBytes;
begin
  Result := nil;
  var Token: THandle := 0;
  if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, Token) then
    RaiseLastOSError;
  try
    var Needed: Cardinal := 0;
    SetLength(Result, 512);
    if not GetTokenInformation(Token, TokenUser, @Result[0], Length(Result), Needed) then
      RaiseLastOSError;
  finally
    CloseHandle(Token);
  end;
end;

{ 이름은 바뀔 수 있고 도메인이 빠질 수 있다: 지금 사용자는 SID 로 적는다 }
function CurrentUser: string;
begin
  var Buffer := CurrentSid;
  var Raw: PWideChar := nil;
  if not ConvertSidToStringSidW(PTOKEN_USER(@Buffer[0]).User.Sid, Raw) then
    RaiseLastOSError;
  Result := string(Raw);
  LocalFree(HLOCAL(Raw));
end;

function IsCurrentUser(const AUser: string): Boolean;
begin
  if AUser = '' then
    Exit(True);

  var Mine := CurrentSid;
  var MySid := PTOKEN_USER(@Mine[0]).User.Sid;
  var Sid: array[0..255] of Byte;
  var Domain: array[0..255] of WideChar;
  var SidSize: Cardinal := SizeOf(Sid);
  var DomainSize: Cardinal := Length(Domain);
  var Use: SID_NAME_USE;
  if LookupAccountNameW(nil, PWideChar(AUser), PSID(@Sid[0]), SidSize, @Domain[0], DomainSize, Use) then
    Exit(EqualSid(PSID(@Sid[0]), MySid));
  Result := SameText(AUser, CurrentUser);
end;
{$ENDREGION}

{$REGION '경로'}
function IsValidPath(const APath: string): Boolean;
begin
  if APath.IndexOfAny(['/', ':', '*', '?', '"', '<', '>', '|']) >= 0 then
    Exit(False);
  for var Symbol in APath do
  begin
    if Symbol < ' ' then
      Exit(False);
  end;

  Result := APath.StartsWith('\');
  if not Result then
    Exit;
  for var Part in APath.Substring(1).Split(['\']) do
  begin
    if (Part.Trim = '') or (Part = '.') or (Part = '..') then
      Exit(False);
  end;
end;

{ 앱과 회사의 이름을 폴더의 이름으로: 쓸 수 없는 글자는 _ }
function FolderPart(const AName: string): string;
begin
  Result := AName.Trim;
  for var I := 1 to Result.Length do
  begin
    if (Result[I] < ' ') or (Pos(Result[I], '\/:*?"<>|') > 0) then
      Result[I] := '_';
  end;
  if (Result = '.') or (Result = '..') then
    Result := '_';
end;

function PathOf(const ATask: string): string;
begin
  Result := ATask;
  if not Result.StartsWith('\') then
    Result := TScheduledTasks.Folder + '\' + Result;
  if not IsValidPath(Result) then
    raise EArgumentException.Create(SRes(@STasksBadName, [ATask]));
end;

{ 앱의 폴더 아래인지 }
function OwnPathOf(const ATask: string): string;
begin
  Result := PathOf(ATask);
  var Own := TScheduledTasks.Folder;
  if not Result.StartsWith(Own + '\', True) then
    RaiseText(SRes(@STasksNotOwn, [Result, Own]), HRESULT(E_ACCESSDENIED));
end;
{$ENDREGION}

{$REGION '연결'}
{ AWork 를 COM 이 준비된 채로 부른다. AWork 가 쥔 인터페이스는 거기서 나올 때 모두 놓이므로 COM 을 닫아도 된다. }
procedure InCom(const AWork: TProc);
begin
  { 이미 다른 방식으로 준비한 스레드면(RPC_E_CHANGED_MODE) 그대로 쓴다: 어느 쪽에서도 된다 }
  var Opened := CoInitializeEx(nil, COINIT_MULTITHREADED) >= 0;
  try
    AWork();
  finally
    if Opened then
      CoUninitialize;
  end;
end;

function ConnectService: ITaskService;
begin
  Result := nil;
  var Code := CoCreateInstance(CLSID_TASK_SCHEDULER, nil, CLSCTX_INPROC_SERVER, ITaskService, Result);
  if Code >= 0 then
  begin
    var Empty := Default(VARIANT_);
    Code := Result.Connect(Empty, Empty, Empty, Empty);
  end;
  if Code < 0 then
    RaiseText(SRes(@STasksServiceFailed, [ErrorText(Code)]), Code);
end;

function RootOf(const AService: ITaskService): ITaskFolder;
begin
  Result := nil;
  Check('\', AService.GetFolder(Bs('\'), Result));
end;

{ 없으면 nil }
function TryGetTask(const APath: string): IRegisteredTask;
begin
  Result := nil;
  var Service := ConnectService;
  var Code := RootOf(Service).GetTask(Bs(APath), Result);
  if Code >= 0 then
    Exit;
  Result := nil;
  if not IsMissing(Code) then
    RaiseTask(APath, Code);
end;

function GetTaskOrRaise(const APath: string): IRegisteredTask;
begin
  Result := TryGetTask(APath);
  if Result = nil then
    RaiseTask(APath, HRESULT($80070002));
end;
{$ENDREGION}

{$REGION '읽기'}
type
  { 작업 하나의 정의를 읽는다. 담지 못한 것의 이름을 모은다. }
  TTaskReader = record
  strict private
    FNotShown: TArray<string>;
    FPath: string;
    { 작업의 사용자가 이 프로그램의 사용자인지 }
    FRunsAsCurrent: Boolean;
    procedure Miss(const AName: string);
    function  BoolOf(AResult: HRESULT; const AValue: VARIANT_BOOL): Boolean;
    function  TextOf(AResult: HRESULT; var ARaw: BSTR): string;
    procedure ReadActions(const ADefinition: ITaskDefinition; var ATask: TScheduledTask);
    procedure ReadPrincipal(const ADefinition: ITaskDefinition; var ATask: TScheduledTask);
    procedure ReadSettings(const ADefinition: ITaskDefinition; var ATask: TScheduledTask);
    procedure ReadSchedule(const ANative: ITrigger; var ATrigger: TTaskTrigger);
    function  ReadTrigger(const ANative: ITrigger; AIndex: Integer): TTaskTrigger;
  public
    procedure Start(const APath: string);
    procedure Fill(const ADefinition: ITaskDefinition; out ATask: TScheduledTask);
    property NotShown: TArray<string> read FNotShown;
  end;

procedure TTaskReader.Start(const APath: string);
begin
  FPath := APath;
  FNotShown := nil;
end;

procedure TTaskReader.Miss(const AName: string);
begin
  FNotShown := FNotShown + [AName];
end;

function TTaskReader.BoolOf(AResult: HRESULT; const AValue: VARIANT_BOOL): Boolean;
begin
  Check(FPath, AResult);
  Result := AValue <> VARIANT_BOOL(0);
end;

function TTaskReader.TextOf(AResult: HRESULT; var ARaw: BSTR): string;
begin
  Check(FPath, AResult);
  Result := TakeText(ARaw);
end;

procedure TTaskReader.ReadActions(const ADefinition: ITaskDefinition; var ATask: TScheduledTask);
begin
  var Actions: IActionCollection := nil;
  Check(FPath, ADefinition.get_Actions(Actions));
  var Count := 0;
  Check(FPath, Actions.get_Count(@Count));

  { 스케줄러의 모음은 1부터 센다 }
  for var I := 1 to Count do
  begin
    var Action: IAction := nil;
    Check(FPath, Actions.get_Item(I, Action));
    var Exec: IExecAction := nil;
    if (I > 1) or not Supports(Action, IExecAction, Exec) then
    begin
      Miss('Actions[' + I.ToString + ']');
      Continue;
    end;

    var Raw: BSTR := nil;
    ATask.FileName := TextOf(Exec.get_Path(Raw), Raw);
    ATask.Arguments := TextOf(Exec.get_Arguments(Raw), Raw);
    ATask.WorkFolder := TextOf(Exec.get_WorkingDirectory(Raw), Raw);
  end;
end;

procedure TTaskReader.ReadPrincipal(const ADefinition: ITaskDefinition; var ATask: TScheduledTask);
begin
  var Principal: IPrincipal := nil;
  Check(FPath, ADefinition.get_Principal(Principal));

  var LogonType: TASK_LOGON_TYPE := TASK_LOGON_NONE;
  Check(FPath, Principal.get_LogonType(LogonType));
  ATask.Logon := tlOther;
  for var Kind := Low(LOGONS) to High(LOGONS) do
  begin
    if LOGONS[Kind] = LogonType then
      ATask.Logon := Kind;
  end;
  if ATask.Logon = tlOther then
    Miss('LogonType');

  var Raw: BSTR := nil;
  if TextOf(Principal.get_GroupId(Raw), Raw) <> '' then
    Miss('GroupId');
  ATask.User := TextOf(Principal.get_UserId(Raw), Raw);
  FRunsAsCurrent := (ATask.Logon <> tlService) and IsCurrentUser(ATask.User);
  if FRunsAsCurrent then
    ATask.User := '';

  var Level: TASK_RUNLEVEL_TYPE := TASK_RUNLEVEL_LUA;
  Check(FPath, Principal.get_RunLevel(Level));
  ATask.Highest := Level = TASK_RUNLEVEL_HIGHEST;
end;

procedure TTaskReader.ReadSettings(const ADefinition: ITaskDefinition; var ATask: TScheduledTask);
begin
  var Settings: ITaskSettings := nil;
  Check(FPath, ADefinition.get_Settings(Settings));

  var Flag: VARIANT_BOOL;
  ATask.Enabled := BoolOf(Settings.get_Enabled(Flag), Flag);
  ATask.Hidden := BoolOf(Settings.get_Hidden(Flag), Flag);
  ATask.StartOnBattery := not BoolOf(Settings.get_DisallowStartIfOnBatteries(Flag), Flag);
  ATask.KeepOnBattery := not BoolOf(Settings.get_StopIfGoingOnBatteries(Flag), Flag);
  ATask.RunMissed := BoolOf(Settings.get_StartWhenAvailable(Flag), Flag);

  var Raw: BSTR := nil;
  ATask.TimeLimit := SpanOf(TextOf(Settings.get_ExecutionTimeLimit(Raw), Raw));
  Check(FPath, Settings.get_Priority(@ATask.Priority));

  var Policy: TASK_INSTANCES_POLICY := TASK_INSTANCES_IGNORE_NEW;
  Check(FPath, Settings.get_MultipleInstances(Policy));
  for var Overlap := Low(OVERLAPS) to High(OVERLAPS) do
  begin
    if OVERLAPS[Overlap] = Policy then
      ATask.Overlap := Overlap;
  end;

  if BoolOf(Settings.get_RunOnlyIfIdle(Flag), Flag) then
    Miss('RunOnlyIfIdle');
  if BoolOf(Settings.get_RunOnlyIfNetworkAvailable(Flag), Flag) then
    Miss('RunOnlyIfNetworkAvailable');
  if BoolOf(Settings.get_WakeToRun(Flag), Flag) then
    Miss('WakeToRun');
  if not BoolOf(Settings.get_AllowDemandStart(Flag), Flag) then
    Miss('AllowDemandStart');
  if not BoolOf(Settings.get_AllowHardTerminate(Flag), Flag) then
    Miss('AllowHardTerminate');
  if TextOf(Settings.get_DeleteExpiredTaskAfter(Raw), Raw) <> '' then
    Miss('DeleteExpiredTaskAfter');
  var Restarts := 0;
  Check(FPath, Settings.get_RestartCount(@Restarts));
  if Restarts > 0 then
    Miss('RestartCount');
end;

{ 종류마다 다른 것 }
procedure TTaskReader.ReadSchedule(const ANative: ITrigger; var ATrigger: TTaskTrigger);
begin
  var Raw: BSTR := nil;
  var Number: SmallInt := 0;
  var Flag: VARIANT_BOOL;

  case ATrigger.Kind of
    tkOnce:
      ATrigger.RandomDelay := SpanOf(TextOf((ANative as ITimeTrigger).get_RandomDelay(Raw), Raw));
    tkDaily:
      begin
        var Daily := ANative as IDailyTrigger;
        Check(FPath, Daily.get_DaysInterval(@Number));
        ATrigger.Every := Number;
        ATrigger.RandomDelay := SpanOf(TextOf(Daily.get_RandomDelay(Raw), Raw));
      end;
    tkWeekly:
      begin
        var Weekly := ANative as IWeeklyTrigger;
        Check(FPath, Weekly.get_WeeksInterval(@Number));
        ATrigger.Every := Number;
        Check(FPath, Weekly.get_DaysOfWeek(@Number));
        ATrigger.Weekdays := TTaskWeekdays(Byte(Number));
        ATrigger.RandomDelay := SpanOf(TextOf(Weekly.get_RandomDelay(Raw), Raw));
      end;
    tkMonthly:
      begin
        var Monthly := ANative as IMonthlyTrigger;
        var Days := 0;
        Check(FPath, Monthly.get_DaysOfMonth(@Days));
        for var Day := 1 to 31 do
        begin
          if Cardinal(Days) and (Cardinal(1) shl (Day - 1)) <> 0 then
            Include(ATrigger.Days, Day);
        end;
        ATrigger.LastDay := BoolOf(Monthly.get_RunOnLastDayOfMonth(Flag), Flag);
        Check(FPath, Monthly.get_MonthsOfYear(@Number));
        ATrigger.RandomDelay := SpanOf(TextOf(Monthly.get_RandomDelay(Raw), Raw));
      end;
    tkMonthlyWeekday:
      begin
        var ByWeekday := ANative as IMonthlyDOWTrigger;
        Check(FPath, ByWeekday.get_DaysOfWeek(@Number));
        ATrigger.Weekdays := TTaskWeekdays(Byte(Number));
        Check(FPath, ByWeekday.get_WeeksOfMonth(@Number));
        ATrigger.Weeks := TTaskWeeks(Byte(Number and $0F));
        if BoolOf(ByWeekday.get_RunOnLastWeekOfMonth(Flag), Flag) then
          Include(ATrigger.Weeks, tnLast);
        Check(FPath, ByWeekday.get_MonthsOfYear(@Number));
        ATrigger.RandomDelay := SpanOf(TextOf(ByWeekday.get_RandomDelay(Raw), Raw));
      end;
    tkLogon:
      begin
        var Logon := ANative as ILogonTrigger;
        ATrigger.User := TextOf(Logon.get_UserId(Raw), Raw);
        ATrigger.AnyUser := ATrigger.User = '';
        { 작업의 사용자와 같은 사람은 등록할 때처럼 비운다 }
        if FRunsAsCurrent and IsCurrentUser(ATrigger.User) then
          ATrigger.User := '';
        ATrigger.Delay := SpanOf(TextOf(Logon.get_Delay(Raw), Raw));
      end;
    tkStartup:
      ATrigger.Delay := SpanOf(TextOf((ANative as IBootTrigger).get_Delay(Raw), Raw));
    tkEvent:
      begin
        var Event := ANative as IEventTrigger;
        ATrigger.EventQuery := TextOf(Event.get_Subscription(Raw), Raw);
        ATrigger.Delay := SpanOf(TextOf(Event.get_Delay(Raw), Raw));
      end;
  end;

  if ATrigger.Kind in [tkMonthly, tkMonthlyWeekday] then
  begin
    for var Month := 1 to 12 do
    begin
      if Number and (1 shl (Month - 1)) <> 0 then
        Include(ATrigger.Months, Month);
    end;
  end;
end;

function TTaskReader.ReadTrigger(const ANative: ITrigger; AIndex: Integer): TTaskTrigger;
begin
  Result := Default(TTaskTrigger);
  var NativeKind: TASK_TRIGGER_TYPE2 := TASK_TRIGGER_CUSTOM_TRIGGER_01;
  Check(FPath, ANative.get_Type(NativeKind));

  Result.Kind := tkOther;
  for var Kind := Low(TRIGGER_TYPES) to High(TRIGGER_TYPES) do
  begin
    if TRIGGER_TYPES[Kind] = NativeKind then
      Result.Kind := Kind;
  end;
  if Result.Kind = tkOther then
    Miss('Triggers[' + AIndex.ToString + ']');

  var Raw: BSTR := nil;
  var Flag: VARIANT_BOOL;
  Result.Enabled := BoolOf(ANative.get_Enabled(Flag), Flag);
  Result.StartAt := TimeOf(TextOf(ANative.get_StartBoundary(Raw), Raw));
  Result.EndAt := TimeOf(TextOf(ANative.get_EndBoundary(Raw), Raw));
  if SpanOf(TextOf(ANative.get_ExecutionTimeLimit(Raw), Raw)).Ticks <> 0 then
    Miss('Triggers[' + AIndex.ToString + '].ExecutionTimeLimit');

  var Repetition: IRepetitionPattern := nil;
  Check(FPath, ANative.get_Repetition(Repetition));
  if Repetition <> nil then
  begin
    Result.RepeatEvery := SpanOf(TextOf(Repetition.get_Interval(Raw), Raw));
    Result.RepeatFor := SpanOf(TextOf(Repetition.get_Duration(Raw), Raw));
    Result.StopAfterRepeat := BoolOf(Repetition.get_StopAtDurationEnd(Flag), Flag);
  end;

  ReadSchedule(ANative, Result);
end;

procedure TTaskReader.Fill(const ADefinition: ITaskDefinition; out ATask: TScheduledTask);
begin
  ATask := Default(TScheduledTask);
  ATask.Name := FPath.Substring(FPath.LastIndexOf('\') + 1);

  var Info: IRegistrationInfo := nil;
  Check(FPath, ADefinition.get_RegistrationInfo(Info));
  var Raw: BSTR := nil;
  ATask.Description := TextOf(Info.get_Description(Raw), Raw);

  ReadActions(ADefinition, ATask);
  ReadPrincipal(ADefinition, ATask);
  ReadSettings(ADefinition, ATask);

  var Triggers: ITriggerCollection := nil;
  Check(FPath, ADefinition.get_Triggers(Triggers));
  var Count := 0;
  Check(FPath, Triggers.get_Count(@Count));
  for var I := 1 to Count do
  begin
    var Native: ITrigger := nil;
    Check(FPath, Triggers.get_Item(I, Native));
    ATask.Triggers := ATask.Triggers + [ReadTrigger(Native, I)];
  end;
end;

procedure FillInfo(const ANative: IRegisteredTask; out AInfo: TScheduledTaskInfo);
begin
  AInfo := Default(TScheduledTaskInfo);
  var Raw: BSTR := nil;
  Check('', ANative.get_Path(Raw));
  AInfo.Path := TakeText(Raw);

  var State: TASK_STATE := TASK_STATE_UNKNOWN;
  Check(AInfo.Path, ANative.get_State(State));
  { 차례가 같다 }
  if (State >= 0) and (State <= Ord(High(TTaskState))) then
    AInfo.State := TTaskState(State);

  var When: Double := 0;
  Check(AInfo.Path, ANative.get_NextRunTime(When));
  if When > 0 then
    AInfo.NextRun := When;
  When := 0;
  Check(AInfo.Path, ANative.get_LastRunTime(When));
  if When >= NEVER_RUN_BEFORE then
    AInfo.LastRun := When;

  var Code := 0;
  Check(AInfo.Path, ANative.get_LastTaskResult(Code));
  AInfo.LastResult := TTaskResult.Decode(Cardinal(Code));
  Check(AInfo.Path, ANative.get_NumberOfMissedRuns(AInfo.MissedRuns));

  { 정의를 읽지 못하는 작업 하나가 목록을 막지 않게 한다 }
  AInfo.Task.Name := AInfo.Path.Substring(AInfo.Path.LastIndexOf('\') + 1);
  try
    var Definition: ITaskDefinition := nil;
    Check(AInfo.Path, ANative.get_Definition(Definition));
    var Reader: TTaskReader;
    Reader.Start(AInfo.Path);
    Reader.Fill(Definition, AInfo.Task);
    AInfo.NotShown := Reader.NotShown;
  except
    on E: EScheduledTask do
      AInfo.DefinitionError := Cardinal(E.ErrorCode);
  end;
end;

procedure ReadFolder(const AFolder: ITaskFolder; ASubfolders: Boolean; var AList: TArray<TScheduledTaskInfo>);
begin
  var Raw: BSTR := nil;
  Check('', AFolder.get_Path(Raw));
  var Path := TakeText(Raw);

  var Tasks: IRegisteredTaskCollection := nil;
  Check(Path, AFolder.GetTasks(TASK_ENUM_HIDDEN, Tasks));
  var Count := 0;
  Check(Path, Tasks.get_Count(Count));
  for var I := 1 to Count do
  begin
    var Native: IRegisteredTask := nil;
    var Code := Tasks.get_Item(IndexVariant(I), Native);
    { 읽는 사이에 지워졌다 }
    if IsMissing(Code) then
      Continue;
    Check(Path, Code);
    var Info: TScheduledTaskInfo;
    FillInfo(Native, Info);
    AList := AList + [Info];
  end;

  if not ASubfolders then
    Exit;
  var Folders: ITaskFolderCollection := nil;
  Check(Path, AFolder.GetFolders(0, Folders));
  Check(Path, Folders.get_Count(Count));
  for var I := 1 to Count do
  begin
    var Child: ITaskFolder := nil;
    Check(Path, Folders.get_Item(IndexVariant(I), Child));
    ReadFolder(Child, True, AList);
  end;
end;
{$ENDREGION}

{$REGION '쓰기'}
procedure Validate(const APath: string; const ATask: TScheduledTask; const APassword: string);
begin
  if ATask.FileName.Trim = '' then
    raise EArgumentException.Create(SRes(@STasksNoFileName, [APath]));
  if ATask.Logon = tlOther then
    raise EArgumentException.Create(SRes(@STasksLogonOther, [APath]));
  if (ATask.Logon = tlPassword) and (APassword = '') then
    raise EArgumentException.Create(SRes(@STasksPasswordNeeded, [APath]));
  if (ATask.Logon <> tlPassword) and (APassword <> '') then
    raise EArgumentException.Create(SRes(@STasksPasswordUnused, [APath]));
  if (ATask.Logon = tlService) and (ATask.User = '') then
    raise EArgumentException.Create(SRes(@STasksServiceUser, [APath]));

  for var I := 0 to High(ATask.Triggers) do
  begin
    var Trigger := ATask.Triggers[I];
    var Complete := True;
    case Trigger.Kind of
      tkOther: raise EArgumentException.Create(SRes(@STasksTriggerOther, [APath, I + 1]));
      tkWeekly: Complete := Trigger.Weekdays <> [];
      tkMonthly: Complete := ((Trigger.Days <> []) or Trigger.LastDay) and (Trigger.Months <> []);
      tkMonthlyWeekday: Complete := (Trigger.Weekdays <> []) and (Trigger.Weeks <> []) and (Trigger.Months <> []);
      tkEvent: Complete := Trigger.EventQuery <> '';
    end;
    if not Complete then
      raise EArgumentException.Create(SRes(@STasksTriggerIncomplete, [APath, I + 1]));

    if (Trigger.Kind in [tkDaily, tkWeekly]) and (Trigger.Every < 1) then
      raise EArgumentException.Create(SRes(@STasksBadInterval, [Trigger.Every]));
    if (Trigger.RepeatEvery.Ticks <> 0) and ((Trigger.RepeatEvery.TotalMinutes < 1) or (Trigger.RepeatEvery.TotalDays > 31)) then
      raise EArgumentException.Create(SRes(@STasksBadRepeat, [APath]));
  end;
end;

{ 관리자만 등록할 수 있는 것들(2026-12-27 에 Windows 11 에서 하나씩 등록해 재었다) }
function AdminReasons(const ATask: TScheduledTask): string;
begin
  var Reasons: TArray<string> := nil;
  for var Trigger in ATask.Triggers do
  begin
    var Reason := '';
    if Trigger.Kind = tkStartup then
      Reason := SRes(@STasksReasonStartup)
    else if (Trigger.Kind = tkLogon) and (Trigger.AnyUser or not IsCurrentUser(Trigger.User)) then
      Reason := SRes(@STasksReasonAnyLogon)
    else if (Trigger.Kind = tkEvent) and ContainsText(Trigger.EventQuery, 'Path="Security"') then
      Reason := SRes(@STasksReasonSecurity);
    if (Reason <> '') and (IndexStr(Reason, Reasons) < 0) then
      Reasons := Reasons + [Reason];
  end;

  if ATask.Highest then
    Reasons := Reasons + [SRes(@STasksReasonHighest)];
  if ATask.Logon in [tlWithoutPassword, tlPassword] then
    Reasons := Reasons + [SRes(@STasksReasonWithoutLogon)];
  if ATask.Logon = tlService then
    Reasons := Reasons + [SRes(@STasksReasonService)]
  else if not IsCurrentUser(ATask.User) then
    Reasons := Reasons + [SRes(@STasksReasonOtherUser)];
  Result := string.Join(', ', Reasons);
end;

procedure WriteSchedule(const APath: string; const ATrigger: TTaskTrigger; const AUser: string; const ANative: ITrigger);
begin
  var Months := 0;
  for var Month in ATrigger.Months do
    Months := Months or (1 shl (Month - 1));

  { 0 이면 적지 않는다 }
  var Random := '';
  if ATrigger.RandomDelay.Ticks > 0 then
    Random := SpanText(ATrigger.RandomDelay);
  var Delay := '';
  if ATrigger.Delay.Ticks > 0 then
    Delay := SpanText(ATrigger.Delay);

  case ATrigger.Kind of
    tkOnce:
      if Random <> '' then
        Check(APath, (ANative as ITimeTrigger).put_RandomDelay(Bs(Random)));
    tkDaily:
      begin
        var Daily := ANative as IDailyTrigger;
        Check(APath, Daily.put_DaysInterval(ATrigger.Every));
        if Random <> '' then
          Check(APath, Daily.put_RandomDelay(Bs(Random)));
      end;
    tkWeekly:
      begin
        var Weekly := ANative as IWeeklyTrigger;
        Check(APath, Weekly.put_WeeksInterval(ATrigger.Every));
        Check(APath, Weekly.put_DaysOfWeek(Byte(ATrigger.Weekdays)));
        if Random <> '' then
          Check(APath, Weekly.put_RandomDelay(Bs(Random)));
      end;
    tkMonthly:
      begin
        var Monthly := ANative as IMonthlyTrigger;
        var Days: Cardinal := 0;
        for var Day in ATrigger.Days do
          Days := Days or (Cardinal(1) shl (Day - 1));
        Check(APath, Monthly.put_DaysOfMonth(Integer(Days)));
        Check(APath, Monthly.put_RunOnLastDayOfMonth(Vb(ATrigger.LastDay)));
        Check(APath, Monthly.put_MonthsOfYear(Months));
        if Random <> '' then
          Check(APath, Monthly.put_RandomDelay(Bs(Random)));
      end;
    tkMonthlyWeekday:
      begin
        var ByWeekday := ANative as IMonthlyDOWTrigger;
        Check(APath, ByWeekday.put_DaysOfWeek(Byte(ATrigger.Weekdays)));
        Check(APath, ByWeekday.put_WeeksOfMonth(Byte(ATrigger.Weeks - [tnLast])));
        Check(APath, ByWeekday.put_RunOnLastWeekOfMonth(Vb(tnLast in ATrigger.Weeks)));
        Check(APath, ByWeekday.put_MonthsOfYear(Months));
        if Random <> '' then
          Check(APath, ByWeekday.put_RandomDelay(Bs(Random)));
      end;
    tkLogon:
      begin
        var Logon := ANative as ILogonTrigger;
        if not ATrigger.AnyUser then
          Check(APath, Logon.put_UserId(Bs(if ATrigger.User <> '' then ATrigger.User else AUser)));
        if Delay <> '' then
          Check(APath, Logon.put_Delay(Bs(Delay)));
      end;
    tkStartup:
      if Delay <> '' then
        Check(APath, (ANative as IBootTrigger).put_Delay(Bs(Delay)));
    tkEvent:
      begin
        var Event := ANative as IEventTrigger;
        Check(APath, Event.put_Subscription(Bs(ATrigger.EventQuery)));
        if Delay <> '' then
          Check(APath, Event.put_Delay(Bs(Delay)));
      end;
  end;
end;

procedure WriteTrigger(const APath: string; const ATrigger: TTaskTrigger; const AUser: string; const ANative: ITrigger);
begin
  Check(APath, ANative.put_Enabled(Vb(ATrigger.Enabled)));
  if ATrigger.StartAt <> 0 then
    Check(APath, ANative.put_StartBoundary(Bs(TimeText(ATrigger.StartAt))));
  if ATrigger.EndAt <> 0 then
    Check(APath, ANative.put_EndBoundary(Bs(TimeText(ATrigger.EndAt))));

  if ATrigger.RepeatEvery.Ticks > 0 then
  begin
    var Repetition: IRepetitionPattern := nil;
    Check(APath, ANative.get_Repetition(Repetition));
    Check(APath, Repetition.put_Interval(Bs(SpanText(ATrigger.RepeatEvery))));
    { 적지 않으면 끝없이다 }
    if ATrigger.RepeatFor.Ticks > 0 then
      Check(APath, Repetition.put_Duration(Bs(SpanText(ATrigger.RepeatFor))));
    Check(APath, Repetition.put_StopAtDurationEnd(Vb(ATrigger.StopAfterRepeat)));
  end;

  WriteSchedule(APath, ATrigger, AUser, ANative);
end;

procedure WriteSettings(const APath: string; const ATask: TScheduledTask; const ADefinition: ITaskDefinition);
begin
  var Settings: ITaskSettings := nil;
  Check(APath, ADefinition.get_Settings(Settings));
  Check(APath, Settings.put_Compatibility(TASK_COMPATIBILITY_V2_4));
  Check(APath, Settings.put_Enabled(Vb(ATask.Enabled)));
  Check(APath, Settings.put_Hidden(Vb(ATask.Hidden)));
  Check(APath, Settings.put_DisallowStartIfOnBatteries(Vb(not ATask.StartOnBattery)));
  Check(APath, Settings.put_StopIfGoingOnBatteries(Vb(not ATask.KeepOnBattery)));
  Check(APath, Settings.put_StartWhenAvailable(Vb(ATask.RunMissed)));
  Check(APath, Settings.put_ExecutionTimeLimit(Bs(SpanText(ATask.TimeLimit))));
  Check(APath, Settings.put_MultipleInstances(OVERLAPS[ATask.Overlap]));
  Check(APath, Settings.put_Priority(ATask.Priority));
end;

procedure WriteDefinition(const APath: string; const ATask: TScheduledTask; const AUser: string; const ADefinition: ITaskDefinition);
begin
  var Info: IRegistrationInfo := nil;
  Check(APath, ADefinition.get_RegistrationInfo(Info));
  Check(APath, Info.put_Description(Bs(ATask.Description)));
  Check(APath, Info.put_Author(Bs(TAppInfo.Title)));

  var Principal: IPrincipal := nil;
  Check(APath, ADefinition.get_Principal(Principal));
  Check(APath, Principal.put_UserId(Bs(AUser)));
  Check(APath, Principal.put_LogonType(LOGONS[ATask.Logon]));
  Check(APath, Principal.put_RunLevel(if ATask.Highest then TASK_RUNLEVEL_HIGHEST else TASK_RUNLEVEL_LUA));

  WriteSettings(APath, ATask, ADefinition);

  var Actions: IActionCollection := nil;
  Check(APath, ADefinition.get_Actions(Actions));
  var Action: IAction := nil;
  Check(APath, Actions.Create(TASK_ACTION_EXEC, Action));
  var Exec := Action as IExecAction;
  Check(APath, Exec.put_Path(Bs(ATask.FileName.Trim)));
  Check(APath, Exec.put_Arguments(Bs(ATask.Arguments)));
  Check(APath, Exec.put_WorkingDirectory(Bs(ATask.WorkFolder)));

  var Triggers: ITriggerCollection := nil;
  Check(APath, ADefinition.get_Triggers(Triggers));
  for var Trigger in ATask.Triggers do
  begin
    var Native: ITrigger := nil;
    Check(APath, Triggers.Create(TRIGGER_TYPES[Trigger.Kind], Native));
    WriteTrigger(APath, Trigger, AUser, Native);
  end;
end;

{ 암호는 여기서 만든 사본만 Windows 에 넘기고, 넘긴 뒤에 0 으로 덮는다 }
function RegisterDefinition(const APath, AUser, APassword: string; ALogon: TTaskLogon; const ARoot: ITaskFolder;
  const ADefinition: ITaskDefinition): HRESULT;
begin
  var Account: WideString := AUser;
  var Password := Default(VARIANT_);
  if APassword <> '' then
  begin
    Password.vt := VT_BSTR;
    Password.bstrVal := SysAllocStringLen(PWideChar(APassword), APassword.Length);
  end;

  try
    var Registered: IRegisteredTask := nil;
    Result := ARoot.RegisterTaskDefinition(Bs(APath), ADefinition, TASK_CREATE_OR_UPDATE, TextVariant(Account), Password,
      LOGONS[ALogon], Default(VARIANT_), Registered);
  finally
    if Password.bstrVal <> nil then
    begin
      FillChar(Password.bstrVal^, SysStringByteLen(Password.bstrVal), 0);
      SysFreeString(Password.bstrVal);
    end;
  end;
end;

{ 비었으면 앱의 폴더와 그 위의 폴더를 지운다. 비어 있지 않으면 Windows 가 거절한다. }
procedure DeleteEmptyFolders(const ARoot: ITaskFolder);
begin
  var Path := TScheduledTasks.Folder;
  while Path <> '' do
  begin
    if ARoot.DeleteFolder(Bs(Path.Substring(1)), 0) < 0 then
      Exit;
    Path := Path.Substring(0, Path.LastIndexOf('\'));
  end;
end;

function WaitForEnd(const APath: string; const ATask: IRegisteredTask; const ARunning: IRunningTask; ATimeoutMs: Cardinal): TTaskResult;
begin
  var Started := GetTickCount64;
  while ARunning <> nil do
  begin
    var State: TASK_STATE := TASK_STATE_UNKNOWN;
    { 끝난 실행은 새로 고치지 못한다 }
    if (ARunning.Refresh < 0) or (ARunning.get_State(State) < 0) then
      Break;
    if not (State in [TASK_STATE_RUNNING, TASK_STATE_QUEUED]) then
      Break;
    if (ATimeoutMs <> INFINITE) and (GetTickCount64 - Started >= ATimeoutMs) then
      Exit(TTaskResult.Decode(Cardinal(SCHED_S_TASK_RUNNING)));
    Sleep(WAIT_STEP_MS);
  end;

  Started := GetTickCount64;
  repeat
    var Code := 0;
    Check(APath, ATask.get_LastTaskResult(Code));
    Result := TTaskResult.Decode(Cardinal(Code));
    if not (Result.Outcome in [roNotRun, roRunning, roQueued]) then
      Exit;
    Sleep(WAIT_STEP_MS);
  until GetTickCount64 - Started >= RESULT_WAIT_MS;
end;
{$ENDREGION}

{$REGION 'TTaskTrigger'}
{ 시각만이면 다음에 오는 그 시각 }
function NextStart(AAt: TDateTime): TDateTime;
begin
  Result := AAt;
  if Trunc(AAt) <> 0 then
    Exit;
  Result := Date + AAt;
  if Result <= Now then
    Result := Result + 1;
end;

function NewTrigger(AKind: TTaskTriggerKind; AStartAt: TDateTime): TTaskTrigger;
begin
  Result := Default(TTaskTrigger);
  Result.Kind := AKind;
  Result.Enabled := True;
  Result.StartAt := AStartAt;
end;

class function TTaskTrigger.AnyLogon: TTaskTrigger;
begin
  Result := NewTrigger(tkLogon, 0);
  Result.AnyUser := True;
end;

class function TTaskTrigger.Daily(AAt: TDateTime; AEveryDays: Integer): TTaskTrigger;
begin
  if AEveryDays < 1 then
    raise EArgumentException.Create(SRes(@STasksBadInterval, [AEveryDays]));
  Result := NewTrigger(tkDaily, NextStart(AAt));
  Result.Every := AEveryDays;
end;

class function TTaskTrigger.Interval(const AEvery: TTimeSpan): TTaskTrigger;
begin
  Result := NewTrigger(tkOnce, RecodeMilliSecond(Now + AEvery.TotalDays, 0));
  Result.RepeatEvery := AEvery;
end;

class function TTaskTrigger.Logon: TTaskTrigger;
begin
  Result := NewTrigger(tkLogon, 0);
end;

class function TTaskTrigger.MonthEnd(AAt: TDateTime): TTaskTrigger;
begin
  Result := Monthly(AAt, [], True);
end;

class function TTaskTrigger.Monthly(AAt: TDateTime; ADays: TTaskDays; ALastDay: Boolean): TTaskTrigger;
begin
  Result := NewTrigger(tkMonthly, NextStart(AAt));
  Result.Days := ADays;
  Result.LastDay := ALastDay;
  Result.Months := EVERY_MONTH;
end;

class function TTaskTrigger.MonthlyWeekday(AAt: TDateTime; AWeeks: TTaskWeeks; AWeekdays: TTaskWeekdays): TTaskTrigger;
begin
  Result := NewTrigger(tkMonthlyWeekday, NextStart(AAt));
  Result.Weeks := AWeeks;
  Result.Weekdays := AWeekdays;
  Result.Months := EVERY_MONTH;
end;

class function TTaskTrigger.Once(AAt: TDateTime): TTaskTrigger;
begin
  Result := NewTrigger(tkOnce, NextStart(AAt));
  if Result.StartAt <= Now then
    raise EArgumentException.Create(SRes(@STasksOnceInPast, [DateTimeToStr(AAt)]));
end;

class function TTaskTrigger.OnEvent(const AQuery: TEventQuery): TTaskTrigger;

  function Escape(const AText: string): string;
  begin
    Result := AText.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;');
  end;

begin
  Result := NewTrigger(tkEvent, 0);
  var LogName := Escape(AQuery.LogName);
  Result.EventQuery := Format('<QueryList><Query Id="0" Path="%s"><Select Path="%s">%s</Select></Query></QueryList>',
    [LogName, LogName, Escape(AQuery.ToXPath)]);
end;

class function TTaskTrigger.Startup: TTaskTrigger;
begin
  Result := NewTrigger(tkStartup, 0);
end;

class function TTaskTrigger.Weekly(AAt: TDateTime; AWeekdays: TTaskWeekdays; AEveryWeeks: Integer): TTaskTrigger;
begin
  if AEveryWeeks < 1 then
    raise EArgumentException.Create(SRes(@STasksBadInterval, [AEveryWeeks]));
  Result := NewTrigger(tkWeekly, NextStart(AAt));
  Result.Weekdays := AWeekdays;
  Result.Every := AEveryWeeks;
end;
{$ENDREGION}

{$REGION 'TScheduledTask'}
procedure TScheduledTask.AddTrigger(const ATrigger: TTaskTrigger);
begin
  Triggers := Triggers + [ATrigger];
end;

class function TScheduledTask.Create(const AName, AFileName, AArguments: string): TScheduledTask;
begin
  Result := Default(TScheduledTask);
  Result.Name := AName;
  Result.FileName := AFileName;
  Result.Arguments := AArguments;
  Result.Enabled := True;
  Result.StartOnBattery := True;
  Result.KeepOnBattery := True;
  Result.RunMissed := True;
  Result.Priority := 5;
end;
{$ENDREGION}

{$REGION 'TTaskResult'}
class function TTaskResult.Decode(ACode: Cardinal): TTaskResult;
begin
  Result.Code := ACode;
  case ACode of
    0: Result.Outcome := roSucceeded;
    Cardinal(SCHED_S_TASK_HAS_NOT_RUN): Result.Outcome := roNotRun;
    Cardinal(SCHED_S_TASK_RUNNING): Result.Outcome := roRunning;
    Cardinal(SCHED_S_TASK_QUEUED): Result.Outcome := roQueued;
    Cardinal(SCHED_S_TASK_TERMINATED): Result.Outcome := roStopped;
    { 스케줄러의 다른 알림과 오류(SCHED_S_*, SCHED_E_*), Windows 오류를 감싼 HRESULT }
    $00041300, $00041302, $00041304, $00041305, $00041307..$00041324, $00041326..$0004132F,
    $80041309..$80041330, $80070000..$8007FFFF: Result.Outcome := roNotStarted;
  else
    Result.Outcome := roExitCode;
  end;
end;

function TTaskResult.Text: string;
begin
  case Outcome of
    roNotRun: Result := SRes(@STaskResultNotRun);
    roRunning: Result := SRes(@STaskResultRunning);
    roQueued: Result := SRes(@STaskResultQueued);
    roSucceeded: Result := SRes(@STaskResultSucceeded);
    roStopped: Result := SRes(@STaskResultStopped);
    roNotStarted: Result := SRes(@STaskResultNotStarted, [ErrorText(HRESULT(Code))]);
  else
    Result := SRes(@STaskResultExitCode, [Integer(Code)]);
  end;
end;
{$ENDREGION}

{$REGION 'TScheduledTasks'}
class function TScheduledTasks.Delete(const ATask: string): Boolean;
begin
  var Path := OwnPathOf(ATask);
  var Deleted := False;
  InCom(
    procedure
    begin
      var Service := ConnectService;
      var Root := RootOf(Service);
      var Code := Root.DeleteTask(Bs(Path.Substring(1)), 0);
      if not IsMissing(Code) then
        Check(Path, Code);
      Deleted := Code >= 0;
      DeleteEmptyFolders(Root);
    end);
  Result := Deleted;
end;

class procedure TScheduledTasks.Enable(const ATask: string; AEnabled: Boolean);
begin
  var Path := OwnPathOf(ATask);
  var Wanted := AEnabled;
  InCom(
    procedure
    begin
      Check(Path, GetTaskOrRaise(Path).put_Enabled(Vb(Wanted)));
    end);
end;

class function TScheduledTasks.Exists(const ATask: string): Boolean;
begin
  var Path := PathOf(ATask);
  var Found := False;
  InCom(
    procedure
    begin
      Found := TryGetTask(Path) <> nil;
    end);
  Result := Found;
end;

class function TScheduledTasks.Find(const ATask: string; out AInfo: TScheduledTaskInfo): Boolean;
begin
  var Path := PathOf(ATask);
  var Found := False;
  var Info := Default(TScheduledTaskInfo);
  InCom(
    procedure
    begin
      var Native := TryGetTask(Path);
      Found := Native <> nil;
      if Found then
        FillInfo(Native, Info);
    end);
  AInfo := Info;
  Result := Found;
end;

class function TScheduledTasks.GetFolder: string;
begin
  Result := FFolder;
  if Result <> '' then
    Exit;

  if TAppInfo.Company.Trim <> '' then
    Result := '\' + FolderPart(TAppInfo.Company);
  Result := Result + '\' + FolderPart(TAppInfo.Title);
end;

class function TScheduledTasks.List(const AFolder: string; ASubfolders: Boolean): TArray<TScheduledTaskInfo>;
begin
  var Path := AFolder;
  if Path = '' then
    Path := Folder;
  if (Path <> '\') and not IsValidPath(Path) then
    raise EArgumentException.Create(SRes(@STasksBadName, [Path]));

  var Mine := SameText(Path, Folder);
  var Deep := ASubfolders;
  var Found: TArray<TScheduledTaskInfo> := nil;
  InCom(
    procedure
    begin
      var Service := ConnectService;
      var Native: ITaskFolder := nil;
      var Code := Service.GetFolder(Bs(Path), Native);
      { 아직 아무것도 저장하지 않았다 }
      if Mine and IsMissing(Code) then
        Exit;
      Check(Path, Code);
      ReadFolder(Native, Deep, Found);
    end);
  Result := Found;
end;

class function TScheduledTasks.Run(const ATask: string; ATimeoutMs: Cardinal): TTaskResult;
begin
  var Path := OwnPathOf(ATask);
  var Timeout := ATimeoutMs;
  var Outcome := TTaskResult.Decode(Cardinal(SCHED_S_TASK_RUNNING));
  InCom(
    procedure
    begin
      var Native := GetTaskOrRaise(Path);
      var Running: IRunningTask := nil;
      Check(Path, Native.Run(Default(VARIANT_), Running));
      if Timeout <> 0 then
        Outcome := WaitForEnd(Path, Native, Running, Timeout);
    end);
  Result := Outcome;
end;

class procedure TScheduledTasks.Save(const ATask: TScheduledTask; const APassword: string);
begin
  var Path := OwnPathOf(ATask.Name);
  Validate(Path, ATask, APassword);

  { 닫힌 함수가 암호의 사본을 만들지 않게 이름만 넘긴다: const 인자는 잡지 못한다 }
  var Task := ATask;
  var PasswordAt: ^string := @APassword;
  InCom(
    procedure
    begin
      var User := Task.User;
      if User = '' then
        User := CurrentUser;

      var Service := ConnectService;
      var Definition: ITaskDefinition := nil;
      Check(Path, Service.NewTask(0, Definition));
      WriteDefinition(Path, Task, User, Definition);

      var Code := RegisterDefinition(Path, User, PasswordAt^, Task.Logon, RootOf(Service), Definition);
      if Code >= 0 then
        Exit;

      if CodeOf(Code) = ERROR_ACCESS_DENIED then
      begin
        var Reasons := AdminReasons(Task);
        if Reasons <> '' then
          RaiseText(SRes(@STasksDeniedFor, [Path, Reasons]), Code);
      end;
      RaiseTask(Path, Code);
    end);
end;

class procedure TScheduledTasks.SetFolder(const AValue: string);
begin
  if (AValue <> '') and (not IsValidPath(AValue) or (AValue = '\') or SameText(AValue, '\Microsoft') or AValue.StartsWith('\Microsoft\', True)) then
    raise EArgumentException.Create(SRes(@STasksBadFolder, [AValue]));
  FFolder := AValue;
end;

class procedure TScheduledTasks.Stop(const ATask: string);
begin
  var Path := OwnPathOf(ATask);
  InCom(
    procedure
    begin
      var Code := GetTaskOrRaise(Path).Stop(0);
      if Code <> SCHED_E_TASK_NOT_RUNNING then
        Check(Path, Code);
    end);
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  ScheduledTasksResStrings: array[0..30] of TResStringItem;

initialization
  ScheduledTasksResStrings[0].Res := @STasksFailed; ScheduledTasksResStrings[0].Name := 'STasksFailed';
  ScheduledTasksResStrings[1].Res := @STasksDenied; ScheduledTasksResStrings[1].Name := 'STasksDenied';
  ScheduledTasksResStrings[2].Res := @STasksDeniedFor; ScheduledTasksResStrings[2].Name := 'STasksDeniedFor';
  ScheduledTasksResStrings[3].Res := @STasksServiceFailed; ScheduledTasksResStrings[3].Name := 'STasksServiceFailed';
  ScheduledTasksResStrings[4].Res := @STasksNotOwn; ScheduledTasksResStrings[4].Name := 'STasksNotOwn';
  ScheduledTasksResStrings[5].Res := @STasksBadName; ScheduledTasksResStrings[5].Name := 'STasksBadName';
  ScheduledTasksResStrings[6].Res := @STasksBadFolder; ScheduledTasksResStrings[6].Name := 'STasksBadFolder';
  ScheduledTasksResStrings[7].Res := @STasksNoFileName; ScheduledTasksResStrings[7].Name := 'STasksNoFileName';
  ScheduledTasksResStrings[8].Res := @STasksOnceInPast; ScheduledTasksResStrings[8].Name := 'STasksOnceInPast';
  ScheduledTasksResStrings[9].Res := @STasksBadInterval; ScheduledTasksResStrings[9].Name := 'STasksBadInterval';
  ScheduledTasksResStrings[10].Res := @STasksBadRepeat; ScheduledTasksResStrings[10].Name := 'STasksBadRepeat';
  ScheduledTasksResStrings[11].Res := @STasksTriggerIncomplete; ScheduledTasksResStrings[11].Name := 'STasksTriggerIncomplete';
  ScheduledTasksResStrings[12].Res := @STasksTriggerOther; ScheduledTasksResStrings[12].Name := 'STasksTriggerOther';
  ScheduledTasksResStrings[13].Res := @STasksLogonOther; ScheduledTasksResStrings[13].Name := 'STasksLogonOther';
  ScheduledTasksResStrings[14].Res := @STasksPasswordNeeded; ScheduledTasksResStrings[14].Name := 'STasksPasswordNeeded';
  ScheduledTasksResStrings[15].Res := @STasksPasswordUnused; ScheduledTasksResStrings[15].Name := 'STasksPasswordUnused';
  ScheduledTasksResStrings[16].Res := @STasksServiceUser; ScheduledTasksResStrings[16].Name := 'STasksServiceUser';
  ScheduledTasksResStrings[17].Res := @STasksReasonStartup; ScheduledTasksResStrings[17].Name := 'STasksReasonStartup';
  ScheduledTasksResStrings[18].Res := @STasksReasonAnyLogon; ScheduledTasksResStrings[18].Name := 'STasksReasonAnyLogon';
  ScheduledTasksResStrings[19].Res := @STasksReasonSecurity; ScheduledTasksResStrings[19].Name := 'STasksReasonSecurity';
  ScheduledTasksResStrings[20].Res := @STasksReasonHighest; ScheduledTasksResStrings[20].Name := 'STasksReasonHighest';
  ScheduledTasksResStrings[21].Res := @STasksReasonWithoutLogon; ScheduledTasksResStrings[21].Name := 'STasksReasonWithoutLogon';
  ScheduledTasksResStrings[22].Res := @STasksReasonService; ScheduledTasksResStrings[22].Name := 'STasksReasonService';
  ScheduledTasksResStrings[23].Res := @STasksReasonOtherUser; ScheduledTasksResStrings[23].Name := 'STasksReasonOtherUser';
  ScheduledTasksResStrings[24].Res := @STaskResultNotRun; ScheduledTasksResStrings[24].Name := 'STaskResultNotRun';
  ScheduledTasksResStrings[25].Res := @STaskResultRunning; ScheduledTasksResStrings[25].Name := 'STaskResultRunning';
  ScheduledTasksResStrings[26].Res := @STaskResultQueued; ScheduledTasksResStrings[26].Name := 'STaskResultQueued';
  ScheduledTasksResStrings[27].Res := @STaskResultSucceeded; ScheduledTasksResStrings[27].Name := 'STaskResultSucceeded';
  ScheduledTasksResStrings[28].Res := @STaskResultExitCode; ScheduledTasksResStrings[28].Name := 'STaskResultExitCode';
  ScheduledTasksResStrings[29].Res := @STaskResultStopped; ScheduledTasksResStrings[29].Name := 'STaskResultStopped';
  ScheduledTasksResStrings[30].Res := @STaskResultNotStarted; ScheduledTasksResStrings[30].Name := 'STaskResultNotStarted';
  RegisterLangStrings('System.ScheduledTasks', ScheduledTasksResStrings);

finalization
  UnregisterLangStrings(ScheduledTasksResStrings);

end.
