/// <summary>
///   로그 중계 — 이 프로세스의 로그(<c>TLog</c>)를 이름 있는 파이프로 로그뷰어 앱에 실시간으로 보낸다.
/// </summary>
/// <remarks>
///   <para>앱은 <c>.fpr</c> 에서 한 줄로 켠다: <c>TLogRelay.Install;</c>. 뷰어는 <c>LogRelayPipeName</c> 으로
///   <c>TIpcPipeServer</c> 를 열고 메시지(JSON)를 받는다. 여러 앱이 한 뷰어에 연결된다.</para>
///   <para>메시지: 처음 연결할 때 <c>{"type":"hello","app","pid","exe"}</c>, 그 뒤 로그를 묶어
///   <c>{"type":"batch","dropped"(앞 묶음 뒤 넘쳐 버린 건수),"items":[로그…]}</c>. 로그 한 건은
///   <c>{"seq","time"(ISO 8601, 로컬),"level"(0..5 = TLogLevel),"tag","text","detail"·"detailType"(있을 때만)}</c>.</para>
///   <para>주의: <b>로그를 남기는 스레드를 늦추지 않는다.</b> 그 스레드는 로그 항목을 큐에 복사만 한다(문자열은 참조 복사) —
///   JSON 만들기·파이프 쓰기는 뒤 스레드가 한다. 깨우는 신호도 큐가 비어 있다가 처음 찰 때만 보낸다. 뷰어가 없으면 뒤 스레드가
///   <c>LOG_RELAY_RETRY_MS</c> 마다 한 번 연결을 시도할 뿐이다. 큐가 <c>LOG_RELAY_QUEUE</c> 를 넘으면 오래된 것부터
///   버리고, 버린 건수는 다음 묶음의 <c>dropped</c> 로 알린다 — 뷰어를 늦게 켜도 그 직전 로그는 보인다.</para>
///   <para>기본은 이름 있는 파이프 <c>\\.\pipe\LumiLogRelay</c>(같은 PC). 다른 PC 의 뷰어로 보내려면 UDP
///   (<c>TLogRelayOptions</c>, 또는 환경 변수 <c>LUMI_LOG_RELAY=udp://호스트:포트</c>).</para>
/// </remarks>
unit System.Log.Relay;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Log;
{$ENDREGION}

const
  /// <summary>보내지 못한 로그를 붙들어 두는 최대 건수. 넘으면 오래된 것부터 버린다.</summary>
  LOG_RELAY_QUEUE = 50000;
  /// <summary>파이프 메시지 하나에 담는 최대 건수. 한 건씩 보내면 전송 횟수가 로그 수만큼이라 몰릴 때 따라가지 못한다.</summary>
  LOG_RELAY_BATCH = 500;
  /// <summary>파이프 메시지 하나의 대략적인 최대 크기(글자 수).</summary>
  LOG_RELAY_BATCH_CHARS = 256 * 1024;
  /// <summary>뷰어가 없을 때 다시 붙어 보는 간격(ms).</summary>
  LOG_RELAY_RETRY_MS = 1000;

  /// <summary>UDP 로 보낼 때 묶음 하나의 최대 글자 수 — 데이터그램 하나(64KB)에 들어가야 한다(UTF-8 은 글자당 최대 3바이트).</summary>
  LOG_RELAY_UDP_CHARS = 16 * 1024;
  /// <summary>UDP 기본 포트.</summary>
  LOG_RELAY_UDP_PORT = 51515;

type
  /// <summary>로그를 보내는 방식.</summary>
  TLogRelayTransport = (
    /// <summary>이름 있는 파이프 — 같은 PC 의 로그 뷰어. 연결 지향이라 뷰어가 없으면 큐에 남았다가 연결되면 간다.</summary>
    lrtPipe,
    /// <summary>UDP — 다른 PC 의 로그 뷰어로도 보낸다. 연결이 없어 뷰어가 없으면 그대로 사라진다.</summary>
    lrtUdp
  );

  /// <summary>로그 중계 설정.</summary>
  TLogRelayOptions = record
    /// <summary>보내는 방식.</summary>
    Transport: TLogRelayTransport;
    /// <summary>파이프 이름(접두어 없이). 비면 <see cref="LogRelayPipeName"/>.</summary>
    PipeName: string;
    /// <summary>UDP 받는 쪽 호스트(이름 또는 주소). 비면 127.0.0.1.</summary>
    UdpHost: string;
    /// <summary>UDP 포트. 0 이면 <c>LOG_RELAY_UDP_PORT</c>.</summary>
    UdpPort: Word;
    /// <summary>기본값 — 파이프, 표준 이름.</summary>
    class function Default: TLogRelayOptions; static;
    /// <summary>
    ///   <c>pipe://이름</c>·<c>udp://호스트:포트</c> 꼴을 읽는다. 환경 변수 <c>LUMI_LOG_RELAY</c> 가 같은 꼴이다.
    /// </summary>
    /// <returns>읽었으면 True.</returns>
    class function TryParse(const AText: string; out AOptions: TLogRelayOptions): Boolean; static;
  end;

  /// <summary>로그 중계를 켜고 끈다.</summary>
  TLogRelay = class
  strict private
    class var FHandler: ILogHandler;
  public
    /// <summary>
    ///   켠다 — <c>TLog.Instance</c> 에 중계 핸들러를 단다. 두 번째부터는 아무 일도 하지 않는다.
    /// </summary>
    /// <param name="AAppName">뷰어에 보일 앱 이름. 비면 실행 파일 이름.</param>
    /// <param name="APipeName">보낼 파이프 이름(접두어 없이). 비면 <see cref="LogRelayPipeName"/> — 시험이 바꾼다.</param>
    class procedure Install(const AAppName: string = ''; const APipeName: string = ''); overload; static;
    /// <summary>
    ///   설정대로 켠다. 주의: 환경 변수 <c>LUMI_LOG_RELAY</c>(<c>pipe://이름</c>·<c>udp://호스트:포트</c>)가 있으면 그것이
    ///   이긴다 — 앱을 다시 빌드하지 않고 받는 곳을 바꾸는 길이다.
    /// </summary>
    /// <param name="AAppName">뷰어에 보일 앱 이름. 비면 실행 파일 이름.</param>
    /// <param name="AOptions">전송 설정.</param>
    class procedure Install(const AAppName: string; const AOptions: TLogRelayOptions); overload; static;
    /// <summary>끈다 — 남은 로그를 잠깐(최대 1초) 보내 보고 연결을 닫는다.</summary>
    class procedure Uninstall; static;
    /// <summary>켜져 있는가.</summary>
    class function Installed: Boolean; static;
  end;

/// <summary>뷰어가 여는 파이프 이름(접두어 <c>\\.\pipe\</c> 없이).</summary>
function LogRelayPipeName: string;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.Classes,
  System.SyncObjs,
  System.DateUtils,
  System.Generics.Collections,
  System.Math,
  Winapi.Winsock2,
  System.Json,
  System.Ipc.Pipe;
{$ENDREGION}

function LogRelayPipeName: string;
begin
  Result := 'LumiLogRelay';
end;

{ TLogRelayOptions }

class function TLogRelayOptions.Default: TLogRelayOptions;
begin
  Result.Transport := lrtPipe;
  Result.PipeName := LogRelayPipeName;
  Result.UdpHost := '127.0.0.1';
  Result.UdpPort := LOG_RELAY_UDP_PORT;
end;

class function TLogRelayOptions.TryParse(const AText: string; out AOptions: TLogRelayOptions): Boolean;
begin
  AOptions := Default;
  var LText := Trim(AText);
  Result := False;
  if LText.StartsWith('pipe://', True) then
  begin
    AOptions.Transport := lrtPipe;
    if LText.Length > 7 then
    begin
      AOptions.PipeName := LText.Substring(7);
    end;

    Exit(True);
  end;

  if LText.StartsWith('udp://', True) then
  begin
    AOptions.Transport := lrtUdp;
    var LHostPort := LText.Substring(6);
    var LColon := LHostPort.LastIndexOf(':');
    if LColon >= 0 then
    begin
      AOptions.UdpPort := StrToIntDef(LHostPort.Substring(LColon + 1), LOG_RELAY_UDP_PORT);
      LHostPort := LHostPort.Substring(0, LColon);
    end;

    if LHostPort <> '' then
    begin
      AOptions.UdpHost := LHostPort;
    end;

    Exit(True);
  end;
end;

type
  { 보내는 길 하나 — 파이프와 UDP 가 같은 꼴로 뒤 스레드에 붙는다. }
  IRelayTransport = interface
    function  Connected: Boolean;
    function  Connect: Boolean;
    function  Send(const AText: string): Boolean;
    procedure Disconnect;
    { 묶음 하나의 최대 글자 수. }
    function  MaxChars: Integer;
  end;

  TPipeTransport = class(TInterfacedObject, IRelayTransport)
  strict private
    FClient: TIpcPipeClient;
  public
    constructor Create(const APipeName: string);
    destructor Destroy; override;
    function  Connected: Boolean;
    function  Connect: Boolean;
    function  Send(const AText: string): Boolean;
    procedure Disconnect;
    function  MaxChars: Integer;
  end;

  { UDP — 연결이 없으므로 「연결됨」은 소켓을 열었다는 뜻뿐이다. 받는 쪽이 없어도 보내기는 성공한다. }
  TUdpTransport = class(TInterfacedObject, IRelayTransport)
  strict private
    FHost: string;
    FPort: Word;
    FSocket: TSocket;
    FAddr: TSockAddrIn;
    FStarted: Boolean;
  public
    constructor Create(const AHost: string; APort: Word);
    destructor Destroy; override;
    function  Connected: Boolean;
    function  Connect: Boolean;
    function  Send(const AText: string): Boolean;
    procedure Disconnect;
    function  MaxChars: Integer;
  end;

constructor TPipeTransport.Create(const APipeName: string);
begin
  inherited Create;
  FClient := TIpcPipeClient.Create(APipeName);
end;

destructor TPipeTransport.Destroy;
begin
  FClient.Disconnect;
  FClient.Free;
  inherited;
end;

function TPipeTransport.Connected: Boolean;
begin
  Result := FClient.Connected;
end;

function TPipeTransport.Connect: Boolean;
begin
  Result := FClient.Connect(0);

  { 주의: 이름을 다 안다 — 다른 사용자의 프로그램이 먼저 그 이름으로 파이프를 열어 두면 로그가 그리로 갔다 }
  if Result and not FClient.ServerIsSameUser then
  begin
    FClient.Disconnect;
    Result := False;
  end;
end;

function TPipeTransport.Send(const AText: string): Boolean;
begin
  Result := FClient.Send(AText);
end;

procedure TPipeTransport.Disconnect;
begin
  FClient.Disconnect;
end;

function TPipeTransport.MaxChars: Integer;
begin
  Result := LOG_RELAY_BATCH_CHARS;
end;

constructor TUdpTransport.Create(const AHost: string; APort: Word);
begin
  inherited Create;
  FHost := AHost;
  FPort := APort;
  FSocket := INVALID_SOCKET;
end;

destructor TUdpTransport.Destroy;
begin
  Disconnect;
  if FStarted then
  begin
    WSACleanup;
  end;

  inherited;
end;

function TUdpTransport.Connected: Boolean;
begin
  Result := FSocket <> INVALID_SOCKET;
end;

function TUdpTransport.Connect: Boolean;
var
  LData: TWSAData;
  LHints: addrinfoW;
  LInfo: PaddrinfoW;
begin
  Result := Connected;
  if Result then
  begin
    Exit;
  end;

  if not FStarted then
  begin
    FStarted := WSAStartup($0202, LData) = 0;
    if not FStarted then
    begin
      Exit;
    end;
  end;

  // 호스트 이름도 받는다 — 첫 IPv4 주소를 쓴다.
  FillChar(LHints, SizeOf(LHints), 0);
  LHints.ai_family := AF_INET;
  LHints.ai_socktype := SOCK_DGRAM;
  LInfo := nil;
  if GetAddrInfoW(PChar(FHost), PChar(IntToStr(FPort)), @LHints, LInfo) <> 0 then
  begin
    Exit;
  end;

  try
    Move(LInfo.ai_addr^, FAddr, SizeOf(FAddr));
  finally
    FreeAddrInfoW(LInfo);
  end;

  FSocket := socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
  Result := Connected;
end;

function TUdpTransport.Send(const AText: string): Boolean;
begin
  var LBytes := TEncoding.UTF8.GetBytes(AText);
  Result := sendto(FSocket, PAnsiChar(@LBytes[0]), Length(LBytes), 0, PSockAddr(@FAddr), SizeOf(FAddr)) = Length(LBytes);
end;

procedure TUdpTransport.Disconnect;
begin
  if FSocket <> INVALID_SOCKET then
  begin
    closesocket(FSocket);
    FSocket := INVALID_SOCKET;
  end;
end;

function TUdpTransport.MaxChars: Integer;
begin
  Result := LOG_RELAY_UDP_CHARS;
end;

type
  { 큐에 넣고 뒤 스레드가 보낸다. Write 는 여러 스레드에서 동시에 온다(ILogHandler 계약). }
  TLogRelayHandler = class(TInterfacedObject, ILogHandler)
  strict private
    FLock: TCriticalSection;
    { 고정 크기 원형 버퍼 — 넘치면 가장 오래된 칸을 덮는다(O(1)). 목록 앞을 지우는 방식은 넘친 뒤 로그마다 큐 전체를 당긴다. }
    FRing: TArray<TLogEntry>;
    FHead: Integer;
    FCount: Integer;
    FWake: TEvent;
    FThread: TThread;
    FStopping: Boolean;
    FSeq: Int64;
    FDropped: Int64;
    FHello: string;
    FOptions: TLogRelayOptions;
    FAppName: string;
    procedure Run;
    function  TakeAll: TArray<TLogEntry>;
    function  TakeAllLocked: TArray<TLogEntry>;
    procedure PutBackLocked(const AEntries: TArray<TLogEntry>; AFrom: Integer);
    procedure AddJson(AItems: TJsonArray; const AEntry: TLogEntry);
  public
    constructor Create(const AAppName: string; const AOptions: TLogRelayOptions);
    destructor Destroy; override;
    procedure Close;
    procedure Flush;
    procedure Write(const AEntry: TLogEntry);
    procedure Stop(AWaitMs: Cardinal);
  end;

constructor TLogRelayHandler.Create(const AAppName: string; const AOptions: TLogRelayOptions);
begin
  inherited Create;
  FOptions := AOptions;
  FAppName := AAppName;
  FLock := TCriticalSection.Create;
  SetLength(FRing, LOG_RELAY_QUEUE);
  FWake := TEvent.Create(nil, False, False, '');

  var LHello := TJsonObject.Create;
  try
    LHello.S['type'] := 'hello';
    LHello.S['app'] := AAppName;
    LHello.I['pid'] := Integer(GetCurrentProcessId);
    LHello.S['exe'] := ParamStr(0);
    FHello := LHello.ToJSON(True);
  finally
    LHello.Free;
  end;

  FThread := TThread.CreateAnonymousThread(Run);
  FThread.FreeOnTerminate := False;
  FThread.Start;
end;

destructor TLogRelayHandler.Destroy;
begin
  Stop(0);
  FWake.Free;
  FLock.Free;
  inherited;
end;

procedure TLogRelayHandler.Stop(AWaitMs: Cardinal);
begin
  if not Assigned(FThread) then
  begin
    Exit;
  end;

  // 남은 것을 잠깐 보내 보게 둔다 — 뷰어가 없으면 곧바로 끝난다.
  var LDeadline := GetTickCount64 + AWaitMs;
  while (GetTickCount64 < LDeadline) do
  begin
    FLock.Enter;
    try
      if FCount = 0 then
      begin
        Break;
      end;
    finally
      FLock.Leave;
    end;

    FWake.SetEvent;
    Sleep(20);
  end;

  FStopping := True;
  FWake.SetEvent;
  FThread.WaitFor;
  FreeAndNil(FThread);
end;

procedure TLogRelayHandler.Close;
begin
  // 연결은 뒤 스레드가 쥐고 있다 — 끊고 다시 붙는 것도 그쪽이 한다.
end;

procedure TLogRelayHandler.Flush;
begin
  FWake.SetEvent;
end;

procedure TLogRelayHandler.Write(const AEntry: TLogEntry);
var
  LWasEmpty: Boolean;
begin
  // 로그를 남긴 스레드에서 온다 — 칸 하나에 복사하고(문자열은 참조 복사) 짧은 잠금만 한다. 직렬화·전송은 뒤 스레드 몫이다.
  FLock.Enter;
  try
    LWasEmpty := FCount = 0;
    if FCount < Length(FRing) then
    begin
      FRing[(FHead + FCount) mod Length(FRing)] := AEntry;
      Inc(FCount);
    end
    else
    begin
      // 꽉 찼다 — 가장 오래된 칸을 덮고 머리를 한 칸 민다. 버린 건수는 다음 묶음에 실어 뷰어가 알게 한다.
      FRing[FHead] := AEntry;
      Inc(FDropped);
      FHead := (FHead + 1) mod Length(FRing);
    end;
  finally
    FLock.Leave;
  end;

  // 이미 차 있으면 뒤 스레드가 깨어 있거나 곧 깬다 — 로그마다 커널 호출을 하지 않는다.
  if LWasEmpty then
  begin
    FWake.SetEvent;
  end;
end;

function TLogRelayHandler.TakeAll: TArray<TLogEntry>;
begin
  FLock.Enter;
  try
    Result := TakeAllLocked;
  finally
    FLock.Leave;
  end;
end;

function TLogRelayHandler.TakeAllLocked: TArray<TLogEntry>;
begin
  SetLength(Result, FCount);
  for var I := 0 to FCount - 1 do
  begin
    var LSlot := (FHead + I) mod Length(FRing);
    Result[I] := FRing[LSlot];
    FRing[LSlot] := Default(TLogEntry);
  end;

  FHead := 0;
  FCount := 0;
end;

procedure TLogRelayHandler.PutBackLocked(const AEntries: TArray<TLogEntry>; AFrom: Integer);
begin
  // 보내지 못한 것을 큐 앞에 되돌린다 — 그 사이 새로 온 것 뒤가 아니라 앞이어야 차례가 맞다. 넘치면 오래된 쪽을 버린다.
  var LPending := TakeAllLocked;
  var LAll := Copy(AEntries, AFrom, Length(AEntries) - AFrom) + LPending;
  var LStart := System.Math.Max(0, Length(LAll) - Length(FRing));
  for var I := LStart to High(LAll) do
  begin
    FRing[I - LStart] := LAll[I];
  end;

  FHead := 0;
  FCount := Length(LAll) - LStart;
end;

procedure TLogRelayHandler.AddJson(AItems: TJsonArray; const AEntry: TLogEntry);
begin
  var LJson := AItems.AddObject;
  LJson.L['seq'] := TInterlocked.Increment(FSeq);
  LJson.S['time'] := DateToISO8601(AEntry.Timestamp, False);
  LJson.I['level'] := Ord(AEntry.Level);
  LJson.S['tag'] := AEntry.Tag;
  { 받는 쪽이 채우는 값이라 보통 비어 있다: 있을 때만 싣는다(없어도 읽힌다) }
  if AEntry.Source <> '' then
    LJson.S['source'] := AEntry.Source;
  LJson.S['text'] := AEntry.Text;
  if AEntry.Detail <> '' then
  begin
    LJson.S['detail'] := AEntry.Detail;
    if AEntry.DetailType <> '' then
    begin
      LJson.S['detailType'] := AEntry.DetailType;
    end;
  end;
end;

procedure TLogRelayHandler.Run;
begin
  var LTransport: IRelayTransport;
  if FOptions.Transport = lrtUdp then
  begin
    LTransport := TUdpTransport.Create(FOptions.UdpHost, FOptions.UdpPort);
  end
  else
  begin
    LTransport := TPipeTransport.Create(FOptions.PipeName);
  end;

  var LNextTry: UInt64 := 0;
  var LNextHello: UInt64 := 0;
  while not FStopping do
  begin
    if not LTransport.Connected then
    begin
      // 뷰어가 없으면 가끔만 연결을 시도한다 — 로그가 올 때마다 찾지 않는다.
      if GetTickCount64 >= LNextTry then
      begin
        LNextTry := GetTickCount64 + LOG_RELAY_RETRY_MS;
        if LTransport.Connect and not LTransport.Send(FHello) then
        begin
          LTransport.Disconnect;
        end;

        LNextHello := GetTickCount64 + 5000;
      end;

      if not LTransport.Connected then
      begin
        FWake.WaitFor(LOG_RELAY_RETRY_MS);
        Continue;
      end;
    end;

    // UDP 는 연결이 없다 — 뒤늦게 켠 뷰어도 앱 정보를 알게 hello 를 5초마다 다시 보낸다.
    if (FOptions.Transport = lrtUdp) and (GetTickCount64 >= LNextHello) then
    begin
      LTransport.Send(FHello);
      LNextHello := GetTickCount64 + 5000;
    end;

    // 한꺼번에 가져와 묶음(최대 LOG_RELAY_BATCH 건·전송 방식의 최대 글자 수)으로 보낸다.
    // 보내다 끊기면 그 묶음부터 큐 앞에 되돌려 다음 연결에 보낸다.
    var LBatch := TakeAll;
    var LFrom := 0;
    var LMaxChars := LTransport.MaxChars;
    while LFrom <= High(LBatch) do
    begin
      var LMsg := TJsonObject.Create;
      try
        LMsg.S['type'] := 'batch';
        // 묶음마다 보낸 앱을 싣는다 — UDP 는 연결로 앱을 알 수 없다.
        LMsg.S['app'] := FAppName;
        LMsg.I['pid'] := Integer(GetCurrentProcessId);
        FLock.Enter;
        try
          LMsg.L['dropped'] := FDropped;
          FDropped := 0;
        finally
          FLock.Leave;
        end;

        var LItems := LMsg.A['items'];
        var LChars := 0;
        var LTo := LFrom;
        while (LTo <= High(LBatch)) and (LTo - LFrom < LOG_RELAY_BATCH) and
          ((LTo = LFrom) or (LChars < LMaxChars)) do
        begin
          var LEntry := LBatch[LTo];
          // 한 건이 한도보다 크면 상세를 잘라 보낸다 — UDP 데이터그램에 들어가야 한다.
          if Length(LEntry.Detail) > LMaxChars then
          begin
            LEntry.Detail := Copy(LEntry.Detail, 1, LMaxChars) + '…';
          end;

          AddJson(LItems, LEntry);
          Inc(LChars, Length(LEntry.Text) + Length(LEntry.Detail) + Length(LEntry.Tag) + 64);
          Inc(LTo);
        end;

        if not LTransport.Send(LMsg.ToJSON(True)) then
        begin
          LTransport.Disconnect;
          FLock.Enter;
          try
            Inc(FDropped, LMsg.L['dropped']);
            PutBackLocked(LBatch, LFrom);
          finally
            FLock.Leave;
          end;

          Break;
        end;

        LFrom := LTo;
      finally
        LMsg.Free;
      end;
    end;

    FWake.WaitFor(250);
  end;

  LTransport.Disconnect;
end;

{ TLogRelay }

class procedure TLogRelay.Install(const AAppName, APipeName: string);
begin
  var LOptions := TLogRelayOptions.Default;
  if APipeName <> '' then
  begin
    LOptions.PipeName := APipeName;
  end;

  Install(AAppName, LOptions);
end;

class procedure TLogRelay.Install(const AAppName: string; const AOptions: TLogRelayOptions);
var
  LEnv: TLogRelayOptions;
begin
  if Assigned(FHandler) then
  begin
    Exit;
  end;

  var LName := AAppName;
  if LName = '' then
  begin
    LName := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  end;

  var LOptions := AOptions;
  if TLogRelayOptions.TryParse(GetEnvironmentVariable('LUMI_LOG_RELAY'), LEnv) then
  begin
    LOptions := LEnv;
  end;

  if LOptions.PipeName = '' then
  begin
    LOptions.PipeName := LogRelayPipeName;
  end;

  if LOptions.UdpHost = '' then
  begin
    LOptions.UdpHost := '127.0.0.1';
  end;

  if LOptions.UdpPort = 0 then
  begin
    LOptions.UdpPort := LOG_RELAY_UDP_PORT;
  end;

  FHandler := TLogRelayHandler.Create(LName, LOptions);
  TLog.Instance.AddHandler(FHandler);
end;

class procedure TLogRelay.Uninstall;
begin
  if not Assigned(FHandler) then
  begin
    Exit;
  end;

  TLog.Instance.RemoveHandler(FHandler);
  (FHandler as TLogRelayHandler).Stop(1000);
  FHandler := nil;
end;

class function TLogRelay.Installed: Boolean;
begin
  Result := Assigned(FHandler);
end;

initialization

finalization
  TLogRelay.Uninstall;

end.
