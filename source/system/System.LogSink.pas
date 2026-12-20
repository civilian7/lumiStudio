unit System.LogSink;

/// <summary><c>TLog</c> 의 줄을 JSONL 로 내보내는 비동기 싱크.</summary>
/// <remarks>
///   <para>주의: <b>내장 파일 저장을 끄고 그 자리에 얹는다.</b> <c>TLog</c> 의 내장 파일 핸들러는 줄마다
///   곧바로 OS 에 넘긴다(죽기 직전 줄을 지키려는 것이다) — HTTP 워커가 많으면 줄마다 드는 쓰기 호출과
///   파일 잠금이 처리량 상한이 된다. 이 싱크는 큐에 모아 한 번에 쓴다. 붙는 동안 <c>FileEnabled</c> 를
///   끄고, 떼면 원래 값으로 되돌린다.</para>
///
///   <para>주의: <b>이 클래스는 절대 예외를 내보내지 않는다.</b> <c>TLog</c> 이 구독자의 예외를 삼키기는
///   하지만 디버그 출력으로만 남는다 — 여기서 던지면 그 줄은 <b>아무 흔적 없이</b> 사라진다.
///   유실은 세어서 다음 줄에 남기는 것이 이 클래스의 방식이다.</para>
///
///   <para>주의: <b>큐가 차면 버린다.</b> 블로킹하면 로그가 다시 처리량 상한이 된다 — 정확히
///   지금 고치려는 그 문제다. 버린 수를 세어 다음 줄에 <c>"dropped":N</c> 을 남긴다:
///   <b>유실을 조용히 하면</b> «로그에 없으니 안 일어났다»는 잘못된 추론을 부른다.</para>
///
///   <para>주의: <b><c>llError</c> 이상은 동기로 쓴다.</b> 죽기 직전 줄이 큐에 남아 사라지면
///   정작 필요한 그 줄이 없다.</para>
///
///   <para>주의: <b>싱크 인스턴스를 파일마다 따로 만든다</b>(app·access). 한 인스턴스가 두
///   파일을 쓰게 하면 회전·크기 상한·큐가 얽혀 <b>액세스 폭주가 앱 로그를 밀어낸다</b>.</para>
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,

  System.Log;
{$ENDREGION}

const
  /// <summary>큐 기본 용량(줄 수).</summary>
  SC_LOGSINK_DEFAULT_QUEUE = 8192;
  /// <summary>파일 하나의 기본 상한(바이트). 64MB.</summary>
  SC_LOGSINK_DEFAULT_MAX_FILE = Int64(64) * 1024 * 1024;
  /// <summary>같은 접두어 파일들의 기본 총 상한(바이트). 2GB.</summary>
  /// <remarks>
  ///   주의: <c>retentionDays</c> 는 <b>일 수로만</b> 지운다 — 하루 로그가 폭증하면 보관
  ///   일수를 지켜도 <b>디스크가 먼저 찬다</b>.
  /// </remarks>
  SC_LOGSINK_DEFAULT_MAX_TOTAL = Int64(2) * 1024 * 1024 * 1024;

type
  /// <summary>싱크 하나의 설정.</summary>
  TLogSinkConfig = record
    /// <summary>파일을 둘 폴더. 비면 파일을 쓰지 않는다(stdout 만).</summary>
    Dir: string;
    /// <summary>파일명 접두어. <c>app</c> · <c>access</c>.</summary>
    FilePrefix: string;
    /// <summary>인스턴스 이름. 비면 파일명에 붙지 않는다.</summary>
    /// <remarks>
    ///   주의: <b>규칙만 지금 정하고 기본은 비운다.</b> 프로세스가 여럿이 되면 같은 파일에
    ///   못 쓰는데, 그때 파일명 규칙을 바꾸면 수집기·조회가 함께 깨진다.
    /// </remarks>
    Instance: string;
    MaxFileBytes: Int64;
    MaxTotalBytes: Int64;
    QueueCapacity: Integer;
    /// <summary>stdout 으로도 낼지. 컨테이너·서비스 래퍼가 그것을 수집한다.</summary>
    Stdout: Boolean;

    /// <summary>파일과 stdout 출력을 끄고, 파일명 접두어를 <c>app</c> 으로 두며, 파일 크기 상한과 큐 용량에 기본값을 적용한 설정을 반환한다.</summary>
    class function Default: TLogSinkConfig; static;
  end;

  /// <summary>비동기 JSONL 싱크.</summary>
  TLogSink = class
  strict private
    FConfig: TLogSinkConfig;
    FCurrentPath: string;
    FDayKey: string;
    // 주의: <c>FDropped</c> 은 <b>아직 알리지 않은</b> 유실 수다 — 다음 줄에 실으면서 0 으로
    //   되돌린다. <c>FDroppedTotal</c> 은 그렇게 알린 것까지 더한 <b>누계</b>로,
    //   <c>/metrics</c> 가 그것을 본다(카운터는 줄어들면 안 된다).
    FDropped: Int64;
    FDroppedTotal: Int64;
    FHead: Integer;
    FIdle: TEvent;
    FItems: TArray<string>;
    FLock: TCriticalSection;
    { 표준 출력 한 줄을 한 번에 쓴다 — 오류 줄(호출 스레드)과 큐(쓰기 스레드)가 동시에 Writeln 한다. }
    FStdoutLock: TCriticalSection;
    FPrevFileEnabled: Boolean;
    { Attach 로 TLog 에 붙어 있는지 — 해제할 때 떼어 낸다. }
    FAttached: Boolean;
    FQueueLock: TCriticalSection;
    FStdoutBroken: Boolean;

    // 주의: <c>TThread.Terminate</c> 대신 우리 플래그를 쓴다 — writer 를 익명 스레드로 만들어
    //   <c>Terminated</c> 에 닿을 수 없기 때문이다(아래 생성자 주석 참조).
    FStopping: Boolean;
    FStream: TFileStream;
    FTail: Integer;
    FWakeup: TEvent;
    FWriteErrors: Int64;
    FWriter: TThread;

    function  Count: Integer;
    procedure DrainOnce;
    procedure EnsureStream;
    function  EntryToJson(const AEntry: TLogEntry): string;
    procedure EnforceTotalCap;
    procedure HandleEntry(const AEntry: TLogEntry);
    function  PathFor(const ADayKey: string): string;
    procedure RotateBySize;
    function  TryPush(const ALine: string): Boolean;
    procedure WriteNow(const ALine: string);
    procedure WriteToStdout(const ALine: string);
  public
    /// <summary>싱크를 만든다. 아직 <c>TLog</c> 에 붙지 않는다.</summary>
    /// <param name="AConfig">설정.</param>
    constructor Create(const AConfig: TLogSinkConfig);
    destructor Destroy; override;

    /// <summary><c>TLog</c> 의 파일 쓰기를 끄고 이 싱크를 구독자로 건다.</summary>
    /// <remarks>
    ///   주의: <b>액세스 싱크는 이것을 부르지 않는다</b> — 액세스 줄은 <c>TLog</c> 을 거치지
    ///   않고 <see cref="WriteRaw"/> 로 직접 들어온다.
    /// </remarks>
    procedure Attach;
    /// <summary>구독을 풀고 <c>TLog</c> 의 파일 쓰기를 원래대로 되돌린다.</summary>
    procedure Detach;

    /// <summary>이미 만들어진 JSON 한 줄을 넣는다.</summary>
    /// <param name="AJsonLine">한 줄짜리 JSON(줄바꿈 없이).</param>
    /// <param name="ASync">True 면 큐를 거치지 않고 바로 쓴다.</param>
    procedure WriteRaw(const AJsonLine: string; const ASync: Boolean = False);

    /// <summary>큐가 빌 때까지 기다린다. 종료 드레인용.</summary>
    /// <param name="ATimeoutMs">한도(밀리초).</param>
    /// <returns>다 비웠으면 True.</returns>
    function  Flush(const ATimeoutMs: Integer = 5000): Boolean;

    /// <summary>큐가 차서 버린 줄 수.</summary>
    function  Dropped: Int64;
    /// <summary>파일·stdout 쓰기에 실패한 횟수.</summary>
    function  WriteErrors: Int64;
    /// <summary>지금 큐에 쌓인 줄 수.</summary>
    function  QueueDepth: Integer;
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.IOUtils,
  System.Generics.Collections,
  System.Generics.Defaults,

  System.Json,
  System.LogContext;
{$ENDREGION}

/// <summary>UTC ISO 8601(밀리초). 로그의 모든 시각이 이 모양이다.</summary>
/// <remarks>
///   주의: <c>/admin/audit</c> 이 이미 UTC 다 — 섞으면 병합·정렬이 깨진다.
/// </remarks>
function UtcStamp(const AWhen: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss.zzz"Z"', TTimeZone.Local.ToUniversalTime(AWhen));
end;

function LevelName(const ALevel: TLogLevel): string;
begin
  case ALevel of
    llTrace: Result := 'TRACE';
    llDebug: Result := 'DEBUG';
    llInfo:  Result := 'INFO';
    // 주의: 열거값은 <c>llWarning</c> 이다(<c>llWarn</c> 이 아니다) — 단축 메서드 이름만
    //   <c>Warn</c> 이라 헷갈리기 쉽다.
    llWarning: Result := 'WARN';
    llError: Result := 'ERROR';
    llFatal: Result := 'FATAL';
  else
    Result := 'INFO';
  end;
end;

{$REGION 'TLogSinkConfig'}

class function TLogSinkConfig.Default: TLogSinkConfig;
begin
  Result.Dir := '';
  Result.FilePrefix := 'app';
  Result.Instance := '';
  Result.MaxFileBytes := SC_LOGSINK_DEFAULT_MAX_FILE;
  Result.MaxTotalBytes := SC_LOGSINK_DEFAULT_MAX_TOTAL;
  Result.QueueCapacity := SC_LOGSINK_DEFAULT_QUEUE;
  Result.Stdout := False;
end;

{$ENDREGION}

{$REGION 'TLogSink'}

constructor TLogSink.Create(const AConfig: TLogSinkConfig);
begin
  inherited Create;
  FConfig := AConfig;

  if FConfig.QueueCapacity < 8 then
  begin
    FConfig.QueueCapacity := 8;
  end;

  if FConfig.FilePrefix = '' then
  begin
    FConfig.FilePrefix := 'app';
  end;

  // 주의: 링 버퍼는 «가득 참»과 «빔»을 구별해야 하므로 한 칸을 비워 둔다.
  SetLength(FItems, FConfig.QueueCapacity + 1);
  FHead := 0;
  FTail := 0;

  FLock := TCriticalSection.Create;
  FStdoutLock := TCriticalSection.Create;
  FQueueLock := TCriticalSection.Create;
  FWakeup := TEvent.Create(nil, True, False, '');
  FIdle := TEvent.Create(nil, True, True, '');

  // 주의: <b>파생 <c>TThread</c> 로 만들지 않는다.</b> <c>Create(False)</c> 는 필드를 채우기
  //   <b>전에</b> 스레드를 시작해 <c>Execute</c> 가 nil 을 건드리고, <c>Create(True)</c> 뒤
  //   <c>Start</c> 는 Delphi 13 에서 «Cannot call Start on a running or suspended thread»
  //   로 거부된다. 익명 스레드는 <b>suspended 로 만들어져</b> 우리가
  //   <c>Start</c> 를 부르는 것이 정상 경로다.
  // 주의: 그 대신 <c>Terminated</c> 에 닿을 수 없으므로 <c>FStopping</c> 을 쓴다.
  FWriter := TThread.CreateAnonymousThread(
    procedure
    begin
      TThread.NameThreadForDebugging('System.LogSink');

      while not FStopping do
      begin
        // 주의: 신호를 기다리되 주기적으로도 깨어난다 — SetEvent 와 종료 요청 사이의 좁은
        //   틈에서 영원히 자는 것을 막는다.
        FWakeup.WaitFor(200);
        FWakeup.ResetEvent;
        DrainOnce;
      end;

      // 주의: 종료 직전에 한 번 더 비운다 — 남은 줄을 버리지 않는다.
      DrainOnce;
    end);
  FWriter.FreeOnTerminate := False;
  FWriter.Start;
end;

destructor TLogSink.Destroy;
begin
  { 주의: 붙어 있으면 먼저 뗀다 — 그대로 해제하면 TLog 가 해제된 구독자를 불렀다. }
  Detach;

  if Assigned(FWriter) then
  begin
    FStopping := True;
    FWakeup.SetEvent;

    // 주의: <b><c>TThread.WaitFor</c> 는 스레드에서 난 예외를 <u>여기서 다시 던진다</u></b>
    //   (<c>FFatalException</c>). 소멸자에서 그것이 새면 «로그 싱크를 정리하다가 앱이
    //   죽는다» — 이 클래스가 절대 하지 말아야 할 일이다.
    try
      FWriter.WaitFor;
    except
      on E: Exception do
      begin
        TInterlocked.Increment(FWriteErrors);
      end;
    end;

    FWriter.Free;
  end;

  FLock.Enter;
  try
    FreeAndNil(FStream);
  finally
    FLock.Leave;
  end;

  FIdle.Free;
  FWakeup.Free;
  FQueueLock.Free;
  FLock.Free;
  FStdoutLock.Free;
  inherited;
end;

procedure TLogSink.Attach;
begin
  // 주의: 되돌리기 위해 원래 값을 기억한다. 다른 앱이 파일 쓰기를 쓰고 있을 수 있다.
  FPrevFileEnabled := TLog.Instance.FileEnabled;
  TLog.Instance.FileEnabled := False;
  TLog.Instance.Subscribe(HandleEntry);
  FAttached := True;
end;

procedure TLogSink.Detach;
begin
  if not FAttached then
    Exit;

  FAttached := False;
  TLog.Instance.Unsubscribe(HandleEntry);
  TLog.Instance.FileEnabled := FPrevFileEnabled;
end;

function TLogSink.Count: Integer;
begin
  Result := FTail - FHead;
  if Result < 0 then
  begin
    Result := Result + Length(FItems);
  end;
end;

function TLogSink.TryPush(const ALine: string): Boolean;
begin
  FQueueLock.Enter;
  try
    var LNext := (FTail + 1) mod Length(FItems);
    if LNext = FHead then
    begin
      // 주의: <b>가득 찼다 — 기다리지 않고 버린다.</b> 여기서 블로킹하면 로그가 처리량
      //   상한이 되는데, 그것이 이 싱크를 만든 이유다.
      TInterlocked.Increment(FDropped);
      Exit(False);
    end;

    FItems[FTail] := ALine;
    FTail := LNext;
    FIdle.ResetEvent;
    Result := True;
  finally
    FQueueLock.Leave;
  end;

  FWakeup.SetEvent;
end;

procedure TLogSink.DrainOnce;
var
  LBatch: TArray<string>;
begin
  // 주의: <b>한꺼번에 꺼내 한 번만 쓴다.</b> 줄마다 쓰면 지금 고치려는 문제를 그대로 옮기는
  //   것이다. 락은 베끼는 동안만 쥔다.
  FQueueLock.Enter;
  try
    var LCount := Count;
    if LCount = 0 then
    begin
      FIdle.SetEvent;
      Exit;
    end;

    SetLength(LBatch, LCount);
    for var I := 0 to LCount - 1 do
    begin
      LBatch[I] := FItems[(FHead + I) mod Length(FItems)];
      FItems[(FHead + I) mod Length(FItems)] := '';
    end;

    FHead := FTail;
  finally
    FQueueLock.Leave;
  end;

  for var LLine in LBatch do
  begin
    WriteNow(LLine);
  end;

  FQueueLock.Enter;
  try
    if Count = 0 then
    begin
      FIdle.SetEvent;
    end;
  finally
    FQueueLock.Leave;
  end;
end;

function TLogSink.PathFor(const ADayKey: string): string;
begin
  var LName := FConfig.FilePrefix;
  if FConfig.Instance <> '' then
  begin
    LName := LName + '-' + FConfig.Instance;
  end;

  Result := TPath.Combine(FConfig.Dir, Format('%s-%s.jsonl', [LName, ADayKey]));
end;

procedure TLogSink.EnsureStream;
begin
  var LToday := FormatDateTime('yyyymmdd', TTimeZone.Local.ToUniversalTime(Now));
  if Assigned(FStream) and (LToday = FDayKey) then
  begin
    Exit;
  end;

  FreeAndNil(FStream);
  FDayKey := LToday;
  FCurrentPath := PathFor(LToday);

  ForceDirectories(FConfig.Dir);

  // 주의: <b><c>fmCreate or fmShareDenyNone</c> 은 공유 모드가 <u>먹지 않는다</u>.</b>
  //   <c>fmCreate</c> 는 <c>$FFFF</c> 라 OR 이 아무 효과가 없고, RTL 은 그 값을 보면
  //   <c>FileCreate</c> 로 가서 <b>배타 잠금</b>으로 만든다 — 그러면 아직 살아 있는
  //   읽기·다른 핸들과 부딪혀 <c>ERROR_SHARING_VIOLATION</c> 이 난다.
  //   주의: 그래서 <b>파일을 먼저 만들어 두고 언제나 <c>fmOpenReadWrite</c> 로 연다</b> —
  //   공유 플래그가 실제로 적용되는 경로가 그쪽뿐이다.
  if not TFile.Exists(FCurrentPath) then
  begin
    TFile.WriteAllBytes(FCurrentPath, []);
  end;

  FStream := TFileStream.Create(FCurrentPath, fmOpenReadWrite or fmShareDenyNone);
  FStream.Seek(0, soEnd);
end;

procedure TLogSink.RotateBySize;
begin
  if (FConfig.MaxFileBytes <= 0) or (not Assigned(FStream)) then
  begin
    Exit;
  end;

  if FStream.Size < FConfig.MaxFileBytes then
  begin
    Exit;
  end;

  FreeAndNil(FStream);

  // 주의: 비어 있는 순번을 찾는다. 덮어쓰면 방금 낸 로그가 사라진다.
  var LSeq := 1;
  while TFile.Exists(Format('%s.%d', [FCurrentPath, LSeq])) do
  begin
    Inc(LSeq);
  end;

  TFile.Move(FCurrentPath, Format('%s.%d', [FCurrentPath, LSeq]));

  // 주의: <c>EnsureStream</c> 과 같은 이유로 만들고 나서 연다(공유 플래그가 먹는 경로).
  TFile.WriteAllBytes(FCurrentPath, []);
  FStream := TFileStream.Create(FCurrentPath, fmOpenReadWrite or fmShareDenyNone);

  // 주의: 회전 직후에만 총량을 본다 — 매 줄 폴더를 훑으면 그 자체가 비용이다.
  EnforceTotalCap;
end;

procedure TLogSink.EnforceTotalCap;
begin
  if FConfig.MaxTotalBytes <= 0 then
  begin
    Exit;
  end;

  var LName := FConfig.FilePrefix;
  if FConfig.Instance <> '' then
  begin
    LName := LName + '-' + FConfig.Instance;
  end;

  { 주의: 내 파일만 센다 — 「app-*」 은 다른 인스턴스(app-node2-…)의 파일까지 맞아, 한 싱크가 남의 로그를 지웠다.
    접두어 바로 뒤가 숫자(날짜)인 것만 내 것이다. }
  var LFiles := TDirectory.GetFiles(FConfig.Dir, LName + '-*.jsonl*',
    function(const APath: string; const ASearchRec: TSearchRec): Boolean
    begin
      var LRest := Copy(ASearchRec.Name, Length(LName) + 2, 1);
      Result := (LRest <> '') and CharInSet(LRest[1], ['0'..'9']);
    end);
  var LTotal: Int64 := 0;
  for var LFile in LFiles do
  begin
    LTotal := LTotal + TFile.GetSize(LFile);
  end;

  if LTotal <= FConfig.MaxTotalBytes then
  begin
    Exit;
  end;

  // 주의: 오래된 것부터 지운다. 지금 쓰고 있는 파일은 건드리지 않는다.
  TArray.Sort<string>(LFiles, TComparer<string>.Construct(
    function(const A, B: string): Integer
    begin
      Result := CompareDateTime(TFile.GetLastWriteTime(A), TFile.GetLastWriteTime(B));
    end));

  for var LFile in LFiles do
  begin
    if LTotal <= FConfig.MaxTotalBytes then
    begin
      Break;
    end;

    if SameText(LFile, FCurrentPath) then
    begin
      Continue;
    end;

    var LSize := TFile.GetSize(LFile);
    TFile.Delete(LFile);
    LTotal := LTotal - LSize;
  end;
end;

procedure TLogSink.WriteToStdout(const ALine: string);
begin
  if FStdoutBroken then
  begin
    Exit;
  end;

  { 주의: 델파이 Text 입출력은 스레드 안전하지 않다 — 잠그지 않으면 두 스레드의 JSONL 줄이 섞여 수집기가 줄을
    버렸다. }
  FStdoutLock.Enter;
  try
    try
      Writeln(ALine);
    except
      // 주의: <c>{$APPTYPE CONSOLE}</c> 이 아니거나 stdout 이 닫혀 있으면 던진다.
      //   주의: <b>첫 실패 뒤에는 끈다</b> — 매 줄 예외는 비싸고, 같은 실패를 되풀이해 세면
      //     카운터가 «쓰기 오류»로 가득 차 진짜 파일 오류를 가린다.
      on E: Exception do
      begin
        FStdoutBroken := True;
        TInterlocked.Increment(FWriteErrors);
      end;
    end;
  finally
    FStdoutLock.Leave;
  end;
end;

procedure TLogSink.WriteNow(const ALine: string);
begin
  if FConfig.Stdout then
  begin
    WriteToStdout(ALine);
  end;

  if FConfig.Dir = '' then
  begin
    Exit;
  end;

  FLock.Enter;
  try
    try
      EnsureStream;

      // 주의: 유실을 알린다. 세어 둔 값을 다음 줄에 실어 «로그에 없으니 안 일어났다»는
      //   잘못된 추론을 막는다.
      var LDropped := TInterlocked.Exchange(FDropped, 0);
      var LText := ALine;
      if LDropped > 0 then
      begin
        LText := Format('{"ts":"%s","lvl":"WARN","tag":"LOG","msg":"큐가 넘쳐 로그를 버렸습니다","dropped":%d}',
          [UtcStamp(Now), LDropped]) + sLineBreak + LText;

        // 주의: 버린 사실 자체는 지우지 않는다 — 누계는 /metrics 가 본다.
        TInterlocked.Add(FDroppedTotal, LDropped);
      end;

      var LBytes := TEncoding.UTF8.GetBytes(LText + sLineBreak);
      FStream.WriteBuffer(LBytes[0], Length(LBytes));

      RotateBySize;
    except
      // 주의: <b>여기서 던지면 안 된다.</b> 이 메서드는 <c>HandleEntry</c> 에서도 불리고,
      //   그것은 업무 코드의 <c>Log</c> 호출 스택 위에 있다.
      on E: Exception do
      begin
        FreeAndNil(FStream);
        TInterlocked.Increment(FWriteErrors);
      end;
    end;
  finally
    FLock.Leave;
  end;
end;

function TLogSink.EntryToJson(const AEntry: TLogEntry): string;
begin
  // 주의: <b>필드 매핑은 이 한 곳에만 둔다</b>(설계 §4.4). 나중에 OTLP 로 옮길 때 이 표만 본다.
  //   OTel Logs Data Model 을 짧은 키로: Timestamp→ts · SeverityText→lvl · Body→msg ·
  //   TraceId→trace_id · SpanId→span_id.
  // 주의: <b>System.Json 을 쓴다.</b> RTL System.JSON 은 비ASCII 를 전부 \uXXXX 로 바꿔 한글 한
  //   글자가 여섯 자가 된다 — 파일이 부풀고 사람이 못 읽는다.
  var LDoc := TJsonObject.Create;
  try
    LDoc.S['ts'] := UtcStamp(AEntry.Timestamp);
    LDoc.S['lvl'] := LevelName(AEntry.Level);

    if AEntry.Tag <> '' then
    begin
      LDoc.S['tag'] := AEntry.Tag;
    end;

    LDoc.S['msg'] := AEntry.Text;

    // 주의: <b>지금 읽어야 한다.</b> 이 메서드는 <c>Log</c> 을 부른 스레드에서 동기로 불리므로
    //   threadvar 가 그 요청의 값이다. writer 스레드에서 읽으면 엉뚱한 요청의 id 가 붙는다.
    var LTrace := TLogContext.TraceId;
    if LTrace <> '' then
    begin
      LDoc.S['trace_id'] := LTrace;
    end;

    var LSpan := TLogContext.SpanId;
    if LSpan <> '' then
    begin
      LDoc.S['span_id'] := LSpan;
    end;

    LDoc.I['thr'] := TThread.Current.ThreadID;

    Result := LDoc.ToJSON;
  finally
    LDoc.Free;
  end;
end;

procedure TLogSink.HandleEntry(const AEntry: TLogEntry);
begin
  // 주의: <b>최상단을 통째로 감싼다.</b> System.Log 의 구독자 호출부에는 except 가 없어서,
  //   여기서 예외가 새면 Log 을 부른 업무 코드로 올라가고 뒤의 구독자도 건너뛴다.
  // 주의: <b>방어가 두 겹인 것은 일부러다</b>(여기와 <c>WriteNow</c>). 되돌림 시험 결과
  //   <b>한 겹만 빼면 테스트가 잡지 못하고</b> 두 겹을 다 빼야
  //   실패한다 — 즉 어느 한쪽이 남아 있으면 계약은 지켜진다. 그것이 이 자리에 바라는
  //   성질이다: 나중에 누가 한쪽을 지워도 <b>업무 코드가 죽지는 않는다</b>.
  //   주의: 그 대신 «한 겹을 지워도 테스트가 통과한다»는 사실을 여기 적어 둔다 — 모르고
  //     지우면 방어가 조용히 한 겹이 된다.
  try
    var LLine := EntryToJson(AEntry);

    // 주의: <b>Error 이상은 동기로</b> — 죽기 직전 줄이 큐에 남아 사라지면 정작 필요한 그
    //   줄이 없다. 그 대가로 그 순간만 호출 스레드가 파일 쓰기를 기다린다.
    if AEntry.Level >= llError then
    begin
      WriteNow(LLine);
      Exit;
    end;

    TryPush(LLine);
  except
    on E: Exception do
    begin
      TInterlocked.Increment(FWriteErrors);
    end;
  end;
end;

procedure TLogSink.WriteRaw(const AJsonLine: string; const ASync: Boolean);
begin
  try
    if ASync then
    begin
      WriteNow(AJsonLine);
      Exit;
    end;

    TryPush(AJsonLine);
  except
    on E: Exception do
    begin
      TInterlocked.Increment(FWriteErrors);
    end;
  end;
end;

function TLogSink.Flush(const ATimeoutMs: Integer): Boolean;
begin
  FWakeup.SetEvent;
  Result := FIdle.WaitFor(ATimeoutMs) = wrSignaled;
end;

function TLogSink.Dropped: Int64;
begin
  Result := TInterlocked.Read(FDroppedTotal) + TInterlocked.Read(FDropped);
end;

function TLogSink.WriteErrors: Int64;
begin
  Result := TInterlocked.Read(FWriteErrors);
end;

function TLogSink.QueueDepth: Integer;
begin
  FQueueLock.Enter;
  try
    Result := Count;
  finally
    FQueueLock.Leave;
  end;
end;

{$ENDREGION}

end.
