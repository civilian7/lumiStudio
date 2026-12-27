/// <summary>
///   성능 카운터. Windows 와 서버 프로그램이 내놓는 카운터를 영어 이름으로 읽고, 되풀이해 재는 컴포넌트입니다.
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
///   <para><b>이름은 영어다.</b> 한국어 Windows 에서도 같은 이름을 쓴다. 있는 이름은 PowerShell 의
///   <c>Get-Counter -ListSet *</c> 나 <c>typeperf -q</c> 로 보는데, 한국어 Windows 에서는 한국어 이름을 보여 준다. 영어 이름은
///   Microsoft 의 문서나 영어 Windows 에서 찾는다.</para>
///   <para><b>경로</b>는 <c>\개체(인스턴스)\카운터</c> 이다. 인스턴스가 없는 개체는 괄호를 뺀다. <c>(*)</c> 는 있는 것 모두이고,
///   잴 때마다 다시 찾는다.</para>
///   <para>초마다의 양과 백분율은 두 번 재야 나온다. 컴포넌트의 첫 이벤트는 켜고 한 간격 뒤에 온다.</para>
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
  /// <summary>카운터를 읽지 못했을 때의 예외. <c>ErrorCode</c> 는 Windows 나 PDH 의 오류 코드.</summary>
  EPerfCounters = class(EOSError);

  /// <summary>잰 값 하나.</summary>
  TPerfSample = record
    /// <summary>적은 그대로의 경로. <c>(*)</c> 로 적었으면 같은 것이 여럿 온다.</summary>
    Counter: string;
    /// <summary>인스턴스의 이름(<c>C:</c>, <c>_Total</c>). 같은 이름이 여럿이면 <c>#1</c> 이 붙는다. 없는 개체면 비어 있다.</summary>
    Instance: string;
    Value: Double;
    /// <summary>값을 얻었는지. False 면 <c>Value</c> 의 0 은 "모름"이고 까닭은 <c>ErrorCode</c> 에 있다.</summary>
    Known: Boolean;
    ErrorCode: Cardinal;

    /// <summary>값을 얻지 못한 까닭. 얻었으면 비어 있다.</summary>
    function ErrorText: string;
  end;

  /// <summary>카운터들을 함께 재는 것. 스레드 하나에서 쓴다. 컴포넌트 없이 직접 써도 된다.</summary>
  TPerfQuery = class
  strict private
    type
      TEntry = record
        Handle: Pointer;
        Path: string;
        Wildcard: Boolean;
      end;
    var
      { 잴 때마다 다시 쓴다 }
      FBuffer: TArray<UInt64>;
      FCollectError: Cardinal;
      FEntries: TArray<TEntry>;
      FQuery: Pointer;
    function  ReadAll(const AEntry: TEntry): TArray<TPerfSample>;
    function  ReadOne(const AEntry: TEntry): TPerfSample;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>카운터를 더한다. 없는 개체나 카운터면 예외. 지금 없는 인스턴스는 예외가 아니다(나중에 생길 수 있다).</summary>
    procedure Add(const APath: string);
    /// <summary>모두 한 번 잰다. 초마다의 양과 백분율은 두 번 재야 값이 있다.</summary>
    procedure Collect;
    /// <summary>마지막에 잰 값들. 더한 차례.</summary>
    function  Samples: TArray<TPerfSample>;
  end;

  TPerfSamplesEvent = procedure(Sender: TObject; const ASamples: TArray<TPerfSample>) of object;

  /// <summary>성능 카운터를 되풀이해 재는 컴포넌트.</summary>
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

    /// <summary>한 번 재서 돌려준다. <c>AIntervalMs</c> 만큼 사이를 두고 두 번 재므로 그만큼 기다린다.</summary>
    class function Measure(const APaths: array of string; AIntervalMs: Cardinal = 1000): TArray<TPerfSample>; static;
  published
    /// <summary>잴 카운터들. 한 줄에 하나.</summary>
    property Counters: TStrings read FCounters write SetCounters;
    /// <summary>재는 간격(ms). 100 보다 작게 두면 100 이다.</summary>
    property IntervalMs: Cardinal read FIntervalMs write SetIntervalMs default 1000;

    /// <summary>잴 때마다. 앞의 이벤트가 아직 끝나지 않았으면 그 차례는 건너뛴다.</summary>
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
