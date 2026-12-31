/// <summary>
///   Performance counters. A component that reads the counters offered by Windows and server programs by English name
///   and measures repeatedly.
/// </summary>
/// <remarks>
///   <code>
///   PerfCounters1.Counters.Add('\Processor(_Total)\% Processor Time');
///   PerfCounters1.Counters.Add('\LogicalDisk(*)\% Free Space');
///   PerfCounters1.Active := True;
///
///   procedure TMainForm.PerfCounters1Sample(Sender: TObject; const ASamples: TArray&lt;TPerfSample&gt;);
///   begin
///     for var Sample in ASamples do
///       if Sample.Known then
///         Chart.Add(Sample.Counter, Sample.Instance, Sample.Value);
///   end;
///   </code>
///
///   <para>Names are English. The same names are used on Korean Windows. Existing names can be seen with
///   PowerShell <c>Get-Counter -ListSet *</c> or <c>typeperf -q</c>, but on Korean Windows they show Korean names. Find
///   English names in Microsoft documentation or on English Windows.</para>
///   <para>A path is <c>\Object(Instance)\Counter</c>. An object without instances omits the parentheses.
///   <c>(*)</c> means all that exist, looked up again at each measurement.</para>
///   <para>Per-second quantities and percentages need two measurements. The component's first event comes one interval
///   after turning on.</para>
/// </remarks>
unit System.PerfCounters;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Monitoring;
{$ENDREGION}

type
  /// <summary>Exception when a counter cannot be read. <c>ErrorCode</c> is the Windows or PDH error code.</summary>
  EPerfCounters = class(EOSError);

  /// <summary>One measured value.</summary>
  TPerfSample = record
    /// <summary>Path as written. If written with <c>(*)</c>, several of the same arrive.</summary>
    Counter: string;
    /// <summary>Instance name (<c>C:</c>, <c>_Total</c>). Duplicate names get <c>#1</c>. Empty for objects without them.</summary>
    Instance: string;
    Value: Double;
    /// <summary>Whether a value was obtained. If False, the 0 of <c>Value</c> means "unknown"; the reason is in <c>ErrorCode</c>.</summary>
    Known: Boolean;
    ErrorCode: Cardinal;

    /// <summary>Why no value was obtained. Empty if obtained.</summary>
    function ErrorText: string;
  end;

  /// <summary>Measures counters together. Used on one thread. May be used directly without the component.</summary>
  TPerfQuery = class
  strict private
    type
      TEntry = record
        Handle: Pointer;
        Path: string;
        Wildcard: Boolean;
      end;
    var
      { Reused at every measurement }
      FBuffer: TArray<UInt64>;
      FCollectError: Cardinal;
      FEntries: TArray<TEntry>;
      FQuery: Pointer;
    function  ReadAll(const AEntry: TEntry): TArray<TPerfSample>;
    function  ReadOne(const AEntry: TEntry): TPerfSample;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Adds a counter. Exception for a nonexistent object or counter. A currently absent instance is not an exception (it may appear later).</summary>
    procedure Add(const APath: string);
    /// <summary>Measures all once. Per-second quantities and percentages have values only after two measurements.</summary>
    procedure Collect;
    /// <summary>Values last measured, in the order added.</summary>
    function  Samples: TArray<TPerfSample>;
  end;

  TPerfSamplesEvent = procedure(Sender: TObject; const ASamples: TArray<TPerfSample>) of object;

  /// <summary>Component that measures performance counters repeatedly.</summary>
  TPerfCounters = class(TSystemMonitor)
  strict private
    FCounters: TStrings;
    FIntervalMs: Cardinal;

    FOnSample: TPerfSamplesEvent;
    procedure CountersChanged(ASender: TObject);
    procedure SetCounters(AValue: TStrings);
    procedure SetIntervalMs(AValue: Cardinal);
  protected
    function  CreateSession: IMonitorSession; override;
    procedure DoSample(const ASamples: TArray<TPerfSample>);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Measures once and returns. Measures twice <c>AIntervalMs</c> apart, so it waits that long.</summary>
    class function Measure(const APaths: array of string; AIntervalMs: Cardinal = 1000): TArray<TPerfSample>; static;
  published
    /// <summary>Counters to measure. One per line.</summary>
    property Counters: TStrings read FCounters write SetCounters;
    /// <summary>Measurement interval (ms). Below 100 is taken as 100.</summary>
    property IntervalMs: Cardinal read FIntervalMs write SetIntervalMs default 1000;

    /// <summary>At each measurement. If the previous event has not finished, that turn is skipped.</summary>
    property OnSample: TPerfSamplesEvent read FOnSample write FOnSample;
  end;

resourcestring
  SPerfOpenFailed = '성능 카운터를 열지 못했습니다: %s';
  SPerfAddFailed = '성능 카운터를 더하지 못했습니다(%s): %s';
  SPerfUnknown = '성능 카운터가 없습니다: %s. 이름은 한국어 Windows 에서도 영어로 적습니다(예: \Processor(_Total)\%% Processor Time).';
  SPerfDenied = '성능 카운터를 읽을 권한이 없습니다: %s. 관리자로 실행하거나 계정을 Performance Monitor Users 그룹에 넣으십시오.';
  SPerfNoCounters = '잴 성능 카운터를 정하지 않았습니다.';

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Lang,
  Winapi.Windows,
  Win32.System.Performance;
{$ENDREGION}

const
  DEFAULT_INTERVAL_MS = 1000;
  MIN_INTERVAL_MS = 100;
  { 코어가 여럿이면 프로세스 하나의 CPU 가 100 을 넘는다: 자르지 않는다 }
  PDH_FMT_NOCAP100 = $8000;
  VALUE_FORMAT = PDH_FMT_DOUBLE or PDH_FMT_NOCAP100;

type
  TPerfSession = class(TMonitorSession)
  strict private
    FIntervalMs: Cardinal;
    FMonitor: TPerfCounters;
    FPaths: TArray<string>;
    FQuery: TPerfQuery;
    procedure PostSamples(const ASamples: TArray<TPerfSample>);
  protected
    procedure Close; override;
    procedure Open; override;
    procedure Run; override;
  public
    constructor Create(AMonitor: TPerfCounters);
  end;

{ PDH 의 오류는 Windows 의 글에 없고 pdh.dll 안에 있다 }
function PerfErrorText(ACode: Cardinal): string;
begin
  var Buffer: array[0..1023] of WideChar;
  var Count := FormatMessageW(FORMAT_MESSAGE_FROM_HMODULE or FORMAT_MESSAGE_FROM_SYSTEM or FORMAT_MESSAGE_IGNORE_INSERTS,
    Pointer(GetModuleHandleW('pdh.dll')), ACode, 0, @Buffer[0], Length(Buffer), nil);
  SetString(Result, PWideChar(@Buffer[0]), Count);
  Result := Result.Trim;
  if Result = '' then
    Result := '0x' + IntToHex(ACode, 8);
end;

procedure RaisePerf(ACode: Cardinal; const AMessage: string);
begin
  var Error := EPerfCounters.Create(AMessage);
  Error.ErrorCode := Integer(ACode);
  raise Error;
end;

function IsGood(AStatus: Cardinal): Boolean;
begin
  Result := (AStatus = PDH_CSTATUS_VALID_DATA) or (AStatus = PDH_CSTATUS_NEW_DATA);
end;

{$REGION 'TPerfSample'}
function TPerfSample.ErrorText: string;
begin
  Result := if Known then '' else PerfErrorText(ErrorCode);
end;
{$ENDREGION}

{$REGION 'TPerfQuery'}
constructor TPerfQuery.Create;
begin
  inherited;
  var Code := PdhOpenQueryW(nil, 0, FQuery);
  if Code <> ERROR_SUCCESS then
    RaisePerf(Code, SRes(@SPerfOpenFailed, [PerfErrorText(Code)]));
end;

destructor TPerfQuery.Destroy;
begin
  if FQuery <> nil then
    PdhCloseQuery(FQuery);
  inherited;
end;

procedure TPerfQuery.Add(const APath: string);
begin
  var Entry: TEntry;
  Entry.Path := APath;
  Entry.Wildcard := APath.Contains('*');
  Entry.Handle := nil;
  var Code := PdhAddEnglishCounterW(FQuery, PWideChar(APath), 0, Entry.Handle);
  case Code of
    ERROR_SUCCESS, PDH_CSTATUS_NO_INSTANCE:
      ;
    PDH_CSTATUS_NO_OBJECT, PDH_CSTATUS_NO_COUNTER, PDH_CSTATUS_BAD_COUNTERNAME, PDH_CSTATUS_NO_COUNTERNAME:
      RaisePerf(Code, SRes(@SPerfUnknown, [APath]));
    PDH_ACCESS_DENIED, ERROR_ACCESS_DENIED:
      RaisePerf(Code, SRes(@SPerfDenied, [APath]));
  else
    RaisePerf(Code, SRes(@SPerfAddFailed, [APath, PerfErrorText(Code)]));
  end;
  FEntries := FEntries + [Entry];
end;

procedure TPerfQuery.Collect;
begin
  { 값이 하나도 없는 것(모든 인스턴스가 지금 없는 것)도 여기서 오류로 온다. 카운터마다 까닭을 알려 주므로 예외로 만들지 않는다. }
  FCollectError := PdhCollectQueryData(FQuery);
end;

function TPerfQuery.ReadAll(const AEntry: TEntry): TArray<TPerfSample>;
begin
  Result := nil;
  var Size: Cardinal := 0;
  var Count: Cardinal := 0;
  var Code: Cardinal;
  repeat
    Size := Cardinal(Length(FBuffer)) * SizeOf(UInt64);
    Code := PdhGetFormattedCounterArrayW(AEntry.Handle, VALUE_FORMAT, @Size, Count,
      if FBuffer = nil then nil else PPDH_FMT_COUNTERVALUE_ITEM_W(@FBuffer[0]));
    if Code = PDH_MORE_DATA then
      SetLength(FBuffer, Size div SizeOf(UInt64) + 64);
  until Code <> PDH_MORE_DATA;

  if Code <> ERROR_SUCCESS then
  begin
    var Failed := Default(TPerfSample);
    Failed.Counter := AEntry.Path;
    Failed.ErrorCode := if FCollectError <> ERROR_SUCCESS then FCollectError else Code;
    Exit([Failed]);
  end;

  SetLength(Result, Count);
  var Names := TDictionary<string, Integer>.Create;
  try
    var Native := PPDH_FMT_COUNTERVALUE_ITEM_W(@FBuffer[0]);
    for var I := 0 to Integer(Count) - 1 do
    begin
      Result[I].Counter := AEntry.Path;
      var Instance := string(Native.szName);
      var Same := 0;
      if Names.TryGetValue(Instance, Same) then
        Result[I].Instance := Instance + '#' + Same.ToString
      else
        Result[I].Instance := Instance;
      Names.AddOrSetValue(Instance, Same + 1);

      Result[I].Known := IsGood(Native.FmtValue.CStatus);
      if Result[I].Known then
        Result[I].Value := Native.FmtValue.doubleValue
      else
        Result[I].ErrorCode := Native.FmtValue.CStatus;
      Inc(Native);
    end;
  finally
    Names.Free;
  end;
end;

function TPerfQuery.ReadOne(const AEntry: TEntry): TPerfSample;
begin
  Result := Default(TPerfSample);
  Result.Counter := AEntry.Path;
  var Opened := AEntry.Path.IndexOf('(');
  var Closed := AEntry.Path.LastIndexOf(')\');
  if (Opened > 0) and (Closed > Opened) then
    Result.Instance := AEntry.Path.Substring(Opened + 1, Closed - Opened - 1);

  var Native := Default(PDH_FMT_COUNTERVALUE);
  var Code := PdhGetFormattedCounterValue(AEntry.Handle, VALUE_FORMAT, nil, Native);
  if Code = ERROR_SUCCESS then
    Code := if IsGood(Native.CStatus) then ERROR_SUCCESS else Native.CStatus;
  Result.Known := Code = ERROR_SUCCESS;
  if Result.Known then
    Result.Value := Native.doubleValue
  else
    { 재지 못한 까닭보다 이 카운터의 까닭이 자세하다. "값이 맞지 않음"이면 그 까닭을 쓴다. }
    Result.ErrorCode := if (Code = PDH_INVALID_DATA) and (Native.CStatus <> 0) then Native.CStatus else Code;
end;

function TPerfQuery.Samples: TArray<TPerfSample>;
begin
  Result := nil;
  for var Entry in FEntries do
  begin
    if Entry.Wildcard then
      Result := Result + ReadAll(Entry)
    else
      Result := Result + [ReadOne(Entry)];
  end;
end;
{$ENDREGION}

{$REGION 'TPerfSession'}
constructor TPerfSession.Create(AMonitor: TPerfCounters);
begin
  inherited Create(AMonitor);
  FMonitor := AMonitor;
  FIntervalMs := AMonitor.IntervalMs;
  if FIntervalMs < MIN_INTERVAL_MS then
    FIntervalMs := MIN_INTERVAL_MS;
  for var Line in AMonitor.Counters do
  begin
    if Line.Trim <> '' then
      FPaths := FPaths + [Line.Trim];
  end;
end;

procedure TPerfSession.Close;
begin
  FreeAndNil(FQuery);
end;

procedure TPerfSession.Open;
begin
  if FPaths = nil then
    raise EPerfCounters.Create(SRes(@SPerfNoCounters));

  FQuery := TPerfQuery.Create;
  for var Path in FPaths do
    FQuery.Add(Path);
  FQuery.Collect;
end;

procedure TPerfSession.PostSamples(const ASamples: TArray<TPerfSample>);
begin
  var Monitor := FMonitor;
  var Samples := ASamples;
  Post(
    procedure
    begin
      Monitor.DoSample(Samples);
    end);
end;

procedure TPerfSession.Run;
begin
  var Ignored: Integer;
  while Wait([], FIntervalMs, Ignored) <> mwStopped do
  begin
    { 받는 쪽이 밀렸으면 건너뛴다 }
    if PendingCount > 0 then
      Continue;
    FQuery.Collect;
    PostSamples(FQuery.Samples);
  end;
end;
{$ENDREGION}

{$REGION 'TPerfCounters'}
constructor TPerfCounters.Create(AOwner: TComponent);
begin
  inherited;
  FIntervalMs := DEFAULT_INTERVAL_MS;
  var List := TStringList.Create;
  List.OnChange := CountersChanged;
  FCounters := List;
end;

destructor TPerfCounters.Destroy;
begin
  inherited;
  FCounters.Free;
end;

procedure TPerfCounters.CountersChanged(ASender: TObject);
begin
  Restart;
end;

function TPerfCounters.CreateSession: IMonitorSession;
begin
  Result := TPerfSession.Create(Self);
end;

procedure TPerfCounters.DoSample(const ASamples: TArray<TPerfSample>);
begin
  if Assigned(FOnSample) then
    FOnSample(Self, ASamples);
end;

class function TPerfCounters.Measure(const APaths: array of string; AIntervalMs: Cardinal): TArray<TPerfSample>;
begin
  var Query := TPerfQuery.Create;
  try
    for var Path in APaths do
      Query.Add(Path);
    Query.Collect;
    Sleep(AIntervalMs);
    Query.Collect;
    Result := Query.Samples;
  finally
    Query.Free;
  end;
end;

procedure TPerfCounters.SetCounters(AValue: TStrings);
begin
  FCounters.Assign(AValue);
end;

procedure TPerfCounters.SetIntervalMs(AValue: Cardinal);
begin
  if FIntervalMs = AValue then
    Exit;

  FIntervalMs := AValue;
  Restart;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  PerfCountersResStrings: array[0..4] of TResStringItem;

initialization
  PerfCountersResStrings[0].Res := @SPerfOpenFailed; PerfCountersResStrings[0].Name := 'SPerfOpenFailed';
  PerfCountersResStrings[1].Res := @SPerfAddFailed; PerfCountersResStrings[1].Name := 'SPerfAddFailed';
  PerfCountersResStrings[2].Res := @SPerfUnknown; PerfCountersResStrings[2].Name := 'SPerfUnknown';
  PerfCountersResStrings[3].Res := @SPerfDenied; PerfCountersResStrings[3].Name := 'SPerfDenied';
  PerfCountersResStrings[4].Res := @SPerfNoCounters; PerfCountersResStrings[4].Name := 'SPerfNoCounters';
  RegisterLangStrings('System.PerfCounters', PerfCountersResStrings);

finalization
  UnregisterLangStrings(PerfCountersResStrings);

end.
