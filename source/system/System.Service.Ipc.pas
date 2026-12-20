{******************************************************************************}
{                                                                              }
{       System.Service.Ipc — TService 의 제어 채널(JSON-RPC over 이름 있는 파이프) }
{                                                                              }
{******************************************************************************}
unit System.Service.Ipc;

(*
  도는 서비스·백그라운드 프로세스에 밖에서 물어보고 시킬 수 있게 한다.

    파이프  \\.\pipe\SC.<서비스이름>.ctl      (서비스이름 = BaseName$Instance)
    봉투    JSON-RPC 2.0 (System.Ipc.JsonRpc)
    운반    이름 있는 파이프 (System.Ipc.Pipe)

  주의: 기본은 꺼져 있다 — 이 객체를 만들고 Start 를 불러야 파이프가 생긴다.

  사용:
    FCtl := TServiceControlChannel.Create(Self);   // Self 는 TService = Owner
    FCtl.OnReload :=
      procedure
      begin
        ReloadConfig;
      end;
    FCtl.Start;
    ...
    // 주의: 해제하지 않는다 — 서비스가 Owner 라 TService.Destroy 가 워커를 거둔 뒤에
    //   DestroyComponents 로 놓아 준다. 순서를 앱이 지킬 필요가 없다.
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Json,
  System.Ipc.Pipe,
  System.Ipc.JsonRpc,
  System.Service;
{$ENDREGION}

const
  /// <summary>제어 파이프 이름의 틀. 서비스 이름을 끼워 넣는다.</summary>
  SC_SERVICE_CTL_PIPE_FMT = 'SC.%s.ctl';

  /// <summary>서버가 먼저 보내는 로그 알림의 메서드 이름.</summary>
  SC_SERVICE_CTL_LOG_METHOD = 'log';

  /// <summary>제어 채널이 받아들일 한 건의 기본 상한(1MB).</summary>
  /// <remarks>
  ///   주의: 운반 계층(<c>System.Ipc.Pipe</c>)의 기본값 32MB 를 <b>그대로 쓰지 않는다</b> — 그쪽은
  ///   범용이라 파일 전송 같은 것도 상정하지만, 제어 요청은 수십~수백 바이트다.
  ///   이 파이프는 <b>인증된 사용자 누구나</b> 열 수 있으므로 상한이 곧 한 연결이
  ///   차지할 수 있는 메모리다. 더 큰 것을 받아야 하면
  ///   <see cref="TServiceControlChannel.MaxMessageSize"/> 로 올린다.
  /// </remarks>
  SC_SERVICE_CTL_MAX_MESSAGE = 1024 * 1024;

type
  /// <summary><c>reload</c> 를 받았을 때 앱이 할 일.</summary>
  TServiceReloadProc = reference to procedure;

  /// <summary><c>stats</c> 응답에 앱이 자기 수치를 더할 자리.</summary>
  /// <remarks>기본 수치가 이미 채워진 뒤에 불린다 — 덮어써도 되고 더해도 된다.</remarks>
  TServiceStatsProc = reference to procedure(const AResult: TJsonObject);

  /// <summary>
  ///   <see cref="System.Service|TService"/> 의 제어 채널. 이름 있는 파이프 위에서
  ///   JSON-RPC 2.0 으로 <c>status</c>·<c>stats</c>·<c>reload</c> 에 답하고,
  ///   붙어 있는 클라이언트에 <c>log</c> 알림을 먼저 보낸다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>기본은 꺼짐</b>이다 — <see cref="Start"/> 를 부르기 전에는 파이프가 생기지
  ///   않는다. <c>TService</c> 는 이 유닛을 모른다(그래서 순환이 없다).
  ///   <para>주의: <b>인스턴스마다 파이프가 다르다</b> — 이름을 <c>ServiceName</c>
  ///   (<c>BaseName$Instance</c>)에서 따므로 같은 exe 의 두 인스턴스가 충돌하지 않는다.</para>
  ///   <para>주의: <b>처리기는 워커 스레드에서 불린다.</b> VCL 을 직접 만지지 말고
  ///   <c>TThread.Queue</c> 로 넘긴다. 처리기가 던진 예외는 JSON-RPC <c>error</c> 로
  ///   접혀 클라이언트에게 가고 <b>서비스는 계속 돈다</b> — 파이프는 인증된 사용자
  ///   누구나 보낼 수 있으므로 한 요청이 깨진 것과 프로세스가 죽는 것은 다른 일이다.</para>
  ///   <para>주의: <b>수명은 <c>Owner</c> 가 맡는다 — 앱이 해제하지 않는다.</b>
  ///   <c>Create(AService)</c> 로 만들면 그 서비스가 <c>Owner</c> 가 되고,
  ///   <c>TService.Destroy</c> 는 <c>SignalStop; StopWorker;</c> 를 <b>마친 뒤</b>
  ///   <c>TComponent.Destroy</c>(=<c>DestroyComponents</c>)로 가므로 <b>올바른 순서가
  ///   저절로 나온다</b> — 「<c>DoStop</c> 에서 놓지 말고 소멸자의 <c>inherited</c>
  ///   <b>다음</b>에 놓아라」를 앱마다 지킬 필요가 없다.</para>
  ///   <para>주의: <b>그래도 남는 구멍 하나</b>: <c>StopWorker</c> 가 워커를 <b>거두지 못해
  ///   버린</b> 경우(정지 시간 초과)에는 그 워커가 계속 돌면서 서비스 객체 자체를 만진다.
  ///   채널에 가드를 넣어도 닫히지 않는다 — 버려진 워커가 읽는 것이 <c>Self</c> 이기
  ///   때문이다. 완전히 닫으려면 생존 표식(<c>IAliveToken</c> 류)이 필요하고 그것은
  ///   이 단계 밖이다. 그때까지는 <c>DoExecute</c> 가 <c>WaitStop</c> 에 자주 들러
  ///   제때 빠져나오게 하는 것이 유일한 방어다.</para>
  ///   <para>주의: <b>처리기 안에서 이 객체를 해제하지 마라.</b> 그 경우 소멸자는 자기를
  ///   기다리는 대신 <b>파이프 서버와 디스패처를 일부러 흘린다</b>(끝나 가는 프로세스에서
  ///   핸들 몇 개를 흘리는 편이 접근 위반보다 싸다 — <c>TService</c> 가 조인하지 못한
  ///   워커를 두고 <c>FStopEvent</c> 를 흘리는 것과 같은 판단이다). 정상 경로는 바깥
  ///   스레드에서 해제하는 것이다.</para>
  /// </remarks>
  TServiceControlChannel = class(TComponent)
  strict private
    FDispatcher: TJsonRpcDispatcher;
    FErrorCount: Integer;
    FPipe: TIpcPipeServer;
    FRequestCount: Integer;
    FService: TService;
    FServiceName: string;
    FStartTick: UInt64;

    FOnReload: TServiceReloadProc;
    FOnStats: TServiceStatsProc;
    procedure DoReload(const AParams: TJsonObject; const AResult: TJsonObject);
    procedure DoStats(const AParams: TJsonObject; const AResult: TJsonObject);
    procedure DoStatus(const AParams: TJsonObject; const AResult: TJsonObject);
    function  GetActive: Boolean;
    function  GetFullPipeName: string;
    function  GetLastError: string;
    function  GetMaxMessageSize: Integer;
    function  GetSecuritySddl: string;
    function  GetSendTimeoutMs: Cardinal;
    procedure HandleError(const AContext: string; const AErrorCode: Cardinal; const AText: string);
    procedure HandleMessage(const AConnId: UInt64; const AData: TBytes);
    procedure InitChannel(const AService: TService; const AServiceName: string);
    function  IsCallbackThread: Boolean;
    procedure RegisterDefaults;
    procedure SetMaxMessageSize(const AValue: Integer);
    procedure SetSecuritySddl(const AValue: string);
    procedure SetSendTimeoutMs(const AValue: Cardinal);
  public
    /// <summary>
    ///   서비스에 붙는 제어 채널을 만듭니다. 파이프는 아직 생기지 않습니다.
    ///   <b>그 서비스가 <c>Owner</c> 가 되므로 앱이 해제하지 않습니다.</b>
    /// </summary>
    /// <param name="AService">이름을 딸 서비스이자 <c>Owner</c>. nil 이면 예외입니다.</param>
    /// <exception cref="EIpcPipe">
    ///   <c>Owner</c> 가 <c>TService</c> 가 아니거나 그 이름이 비어 있을 때.
    /// </exception>
    constructor Create(AOwner: TComponent); overload; override;

    /// <summary>서비스 객체 없이 이름만으로 만듭니다(도구·시험용).</summary>
    /// <param name="AOwner">수명을 맡을 소유자. nil 이면 <b>직접 해제해야 합니다</b>.</param>
    /// <param name="AServiceName">파이프 이름을 딸 서비스 이름.</param>
    /// <exception cref="EIpcPipe">이름이 비어 있을 때.</exception>
    /// <remarks>주의: <c>reintroduce</c> 는 <c>TComponent.Create</c>(가상)를 가린다는 W1010 을
    ///   없앤다. 이것은 그 가상 생성자를 대신하려는 것이 아니라 <b>이름만 같은 다른
    ///   생성자</b>이므로 가리는 것이 의도다 — 대신하는 쪽은 위의 한 인자 판이다.</remarks>
    constructor Create(AOwner: TComponent; const AServiceName: string); reintroduce; overload;

    destructor  Destroy; override;

    /// <summary>지금 붙어 있는 클라이언트 수를 셉니다.</summary>
    /// <returns>연결 수.</returns>
    function  ConnectionCount: Integer;

    /// <summary>붙어 있는 모든 클라이언트에 <c>log</c> 알림을 보냅니다.</summary>
    /// <param name="AText">보낼 한 줄.</param>
    /// <param name="ALevel">수준 표시(<c>info</c>·<c>warn</c>·<c>error</c> 따위).</param>
    /// <remarks>
    ///   주의: 알림이라 <b>응답이 없다</b> — 아무도 안 붙어 있으면 조용히 사라진다.
    ///   그것이 정상이다(로그의 원본은 <c>System.Log</c> 이고 이것은 곁가지다).
    /// </remarks>
    procedure Log(const AText: string; const ALevel: string = 'info');

    /// <summary>붙어 있는 모든 클라이언트에 알림 한 건을 보냅니다.</summary>
    /// <param name="AMethod">알림 이름.</param>
    /// <param name="AParams">실을 인자. nil 이면 <c>params</c> 를 넣지 않습니다.</param>
    /// <remarks>주의: <c>AParams</c> 는 복사됩니다 — 이 메서드가 소유하지 않습니다.</remarks>
    procedure Notify(const AMethod: string; const AParams: TJsonObject = nil);

    /// <summary>파이프를 만들고 요청을 받기 시작합니다.</summary>
    /// <exception cref="EIpcPipe">
    ///   이미 켜져 있을 때 · 그 이름의 파이프를 이미 누가 쓰고 있을 때 ·
    ///   보안 서술자를 만들지 못했을 때.
    /// </exception>
    /// <remarks>
    ///   주의: <b>실패를 예외로 드러낸다</b> — 조용히 꺼진 채 도는 서비스는 「제어가 되는 줄
    ///   알았는데 안 되는」 물건이 된다. 그 이름을 이미 누가 쓰고 있으면(파이프 스쿼팅)
    ///   바로 여기서 걸린다.
    /// </remarks>
    procedure Start;

    /// <summary>요청 받기를 멈추고 붙어 있는 연결을 끊습니다.</summary>
    /// <remarks>
    ///   주의: <b>처리기 안에서 불러도 교착하지 않는다</b> — 정지 신호만 주고 곧바로
    ///   돌아오며, 남은 정리는 바깥 스레드의 다음 <c>Stop</c> 이나 소멸자가 맡는다.
    ///   <c>{"method":"shutdown"}</c> 류를 앱이 구현할 때 이 계약에 기댄다.
    /// </remarks>
    procedure Stop;

    /// <summary>돌고 있으면 True.</summary>
    property Active: Boolean read GetActive;
    /// <summary>메서드를 더 등록하거나 모르는 메서드를 가로챌 자리.</summary>
    /// <remarks>
    ///   주의: 기본 메서드(<c>status</c>·<c>stats</c>·<c>reload</c>)는 이미 등록돼 있다.
    ///   같은 이름으로 다시 등록하면 덮어쓴다.
    /// </remarks>
    property Dispatcher: TJsonRpcDispatcher read FDispatcher;
    /// <summary>운반 계층이 알려 온 오류의 누적 수.</summary>
    property ErrorCount: Integer read FErrorCount;
    /// <summary><c>\\.\pipe\</c> 를 붙인 제어 파이프의 전체 이름.</summary>
    property FullPipeName: string read GetFullPipeName;
    /// <summary>운반 계층이 마지막으로 실패한 까닭.</summary>
    property LastError: string read GetLastError;
    /// <summary>받아들일 한 건의 최대 바이트 수. 넘으면 그 연결을 끊습니다.</summary>
    /// <remarks>
    ///   기본값은 <c>SC_SERVICE_CTL_MAX_MESSAGE</c>(1MB) — 운반 계층의 32MB 가 아니다.
    ///   주의: <c>Start</c> <b>이전</b>에 정한다. 이미 붙어 있는 연결에는 반영되지 않는다.
    /// </remarks>
    property MaxMessageSize: Integer read GetMaxMessageSize write SetMaxMessageSize;
    /// <summary>받은 요청의 누적 수.</summary>
    property RequestCount: Integer read FRequestCount;
    /// <summary>한 건을 보내며 기다릴 최대 시간(ms).</summary>
    /// <remarks>
    ///   주의: 기본값 <c>SC_IPC_DEFAULT_SEND_TIMEOUT_MS</c>(30000)는
    ///   <c>TService.StopTimeoutMs</c> 의 기본값 <b>30000 과 같다</b>. 응답을 읽지 않는
    ///   클라이언트에게 보내다 막히면 <b>한 번의 Send 가 정지 예산 전부</b>를 먹어,
    ///   서비스가 제 시간에 멎지 못하고 SCM 이 죽인 것처럼 보인다. 정지 시간이 빠듯한
    ///   서비스라면 이 값을 그보다 <b>훨씬 짧게</b>(예: 2000) 내려 둔다.
    /// </remarks>
    property SendTimeoutMs: Cardinal read GetSendTimeoutMs write SetSendTimeoutMs;
    /// <summary>파이프에 걸 보안 서술자(SDDL). <c>Start</c> 이전에만 뜻이 있습니다.</summary>
    /// <remarks>
    ///   기본값은 <c>SC_IPC_SDDL_AUTH_USERS</c> — SYSTEM·Administrators 전체 권한 +
    ///   인증된 사용자 읽기·쓰기다. 주의: <b>LocalSystem 으로 도는 서비스에 일반 사용자
    ///   GUI 가 붙으려면 이것이 필요하다.</b> 더 좁히려면 <c>Start</c> 전에 바꾼다.
    /// </remarks>
    property SecuritySddl: string read GetSecuritySddl write SetSecuritySddl;
    /// <summary>파이프 이름을 딴 서비스 이름.</summary>
    property ServiceName: string read FServiceName;

    /// <summary><c>reload</c> 를 받았을 때. 없으면 <c>-32601</c> 로 답합니다.</summary>
    property OnReload: TServiceReloadProc read FOnReload write FOnReload;
    /// <summary><c>stats</c> 응답에 앱이 자기 수치를 더할 자리.</summary>
    property OnStats: TServiceStatsProc read FOnStats write FOnStats;
  end;

/// <summary>서비스 이름으로 제어 파이프 이름을 만듭니다(<c>\\.\pipe\</c> 접두어 없음).</summary>
/// <param name="AServiceName">인스턴스가 반영된 서비스 이름(<c>BaseName$Instance</c>).</param>
/// <returns><c>SC.&lt;서비스 이름&gt;.ctl</c>.</returns>
/// <remarks>
///   주의: 이름 생성 규칙을 <b>한 곳에</b> 둔다 — 클라이언트(도구·GUI)도 이 함수를 불러
///   같은 이름을 얻어야 한다. 문자열을 두 군데서 짜 맞추면 한쪽만 고쳐지는 날이 온다.
/// </remarks>
function SCComposeControlPipeName(const AServiceName: string): string; overload;

/// <summary>모드에 맞는 제어 파이프 이름 — 사용자 세션의 백그라운드 프로세스면 세션 번호를 붙인다.</summary>
/// <param name="AServiceName">인스턴스가 반영된 서비스 이름.</param>
/// <param name="ASessionLocal">사용자 세션에서 도는 <c>--background</c> 프로세스인지.</param>
/// <remarks>
///   주의: 백그라운드 프로세스는 사용자마다 따로 돈다 — 기계 전체에 이름 하나면 원격 데스크톱·사용자 전환에서 두 번째
///   사용자의 프로세스가 이름을 못 얻어 시작에 실패하고, 다른 사용자가 남의 프로세스에 붙을 수 있었다. 세션 번호를 붙이고
///   파이프 권한도 그 사용자와 SYSTEM 으로 좁힌다(<see cref="TServiceControlChannel"/>).
/// </remarks>
function SCComposeControlPipeName(const AServiceName: string; ASessionLocal: Boolean): string; overload;

/// <summary>클라이언트가 붙을 제어 파이프 이름 — 이 세션의 백그라운드 프로세스가 있으면 그것, 없으면 서비스의 것.</summary>
/// <param name="AServiceName">인스턴스가 반영된 서비스 이름.</param>
function SCResolveControlPipeName(const AServiceName: string): string;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.SyncObjs,
  Winapi.Windows,
  System.Log,
  System.Service.Types;
{$ENDREGION}

threadvar
  // 주의: 이 스레드가 어느 채널의 콜백 안인지 표시한다. 소멸자가 자기 자신을 기다리는
  //   것을 막는 데만 쓴다(System.Ipc.Pipe 의 GIpcWorkerServer 와 같은 수법).
  GChannelCallback: Pointer;

function SCComposeControlPipeName(const AServiceName: string): string;
begin
  Result := Format(SC_SERVICE_CTL_PIPE_FMT, [AServiceName]);
end;

function SCComposeControlPipeName(const AServiceName: string; ASessionLocal: Boolean): string;
begin
  if not ASessionLocal then
  begin
    Exit(SCComposeControlPipeName(AServiceName));
  end;

  var LSession: DWORD := 0;
  ProcessIdToSessionId(GetCurrentProcessId, LSession);
  Result := Format(SC_SERVICE_CTL_PIPE_FMT, [AServiceName + '.s' + IntToStr(LSession)]);
end;

function SCResolveControlPipeName(const AServiceName: string): string;
begin
  Result := SCComposeControlPipeName(AServiceName, True);

  // 있기만 하면(바빠도) 그것을 쓴다 — 없을 때만 ERROR_FILE_NOT_FOUND 다.
  if WaitNamedPipe(PChar('\\.\pipe\' + Result), 1) or (Winapi.Windows.GetLastError <> ERROR_FILE_NOT_FOUND) then
  begin
    Exit;
  end;

  Result := SCComposeControlPipeName(AServiceName);
end;

function ConvertSidToStringSidW(Sid: PSID; out StringSid: PWideChar): BOOL; stdcall;
  external advapi32 name 'ConvertSidToStringSidW';

{ 이 프로세스 사용자의 SID 문자열(S-1-5-21-…). 못 얻으면 빈 문자열. }
function CurrentUserSid: string;
begin
  Result := '';
  var LToken: THandle;
  if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, LToken) then
  begin
    Exit;
  end;

  try
    var LSize: DWORD := 0;
    GetTokenInformation(LToken, TokenUser, nil, 0, LSize);
    if LSize = 0 then
    begin
      Exit;
    end;

    var LBuf: TBytes;
    SetLength(LBuf, LSize);
    if not GetTokenInformation(LToken, TokenUser, @LBuf[0], LSize, LSize) then
    begin
      Exit;
    end;

    var LText: PWideChar := nil;
    if ConvertSidToStringSidW(PTokenUser(@LBuf[0]).User.Sid, LText) then
    begin
      Result := LText;
      LocalFree(HLOCAL(LText));
    end;
  finally
    CloseHandle(LToken);
  end;
end;

// 열거형 값을 그대로 내보내면 순서가 바뀌는 날 프로토콜이 조용히 달라진다 — 이름으로 낸다.
function _ModeToText(const AMode: TServiceMode): string;
begin
  case AMode of
    smBackground:
      begin
        Result := 'background';
      end;
    smService:
      begin
        Result := 'service';
      end;
    smConsole:
      begin
        Result := 'console';
      end;
    smCommand:
      begin
        Result := 'command';
      end;
  else
    Result := 'none';
  end;
end;

{$REGION 'TServiceControlChannel'}

constructor TServiceControlChannel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  // 주의: TComponent 의 가상 생성자를 그대로 물려받는다 — 그래야 Owner 가 서비스가 되고
  //   TService.Destroy 가 워커를 거둔 뒤 DestroyComponents 로 이것을 놓아 준다.
  //   여기서 Owner 를 강제하는 것이 계약의 전부다(앱이 순서를 지킬 일이 없다).
  if not (AOwner is TService) then
  begin
    raise EIpcPipe.Create('제어 채널의 Owner 는 TService 여야 합니다 — ' +
      '이름만으로 만들려면 Create(AOwner, AServiceName) 을 쓰십시오.');
  end;

  InitChannel(TService(AOwner), TService(AOwner).ServiceName);
end;

constructor TServiceControlChannel.Create(AOwner: TComponent; const AServiceName: string);
begin
  inherited Create(AOwner);

  var LService: TService := nil;

  if AOwner is TService then
  begin
    LService := TService(AOwner);
  end;

  InitChannel(LService, AServiceName);
end;

destructor TServiceControlChannel.Destroy;
begin
  // 주의: 처리기 안에서 해제하면 파이프 서버가 자기 워커 스레드를 기다리게 되어 교착하거나,
  //   기다리지 않고 빠져나가 그 스레드가 해제된 객체를 계속 만진다. 그 경우 일부러
  //   흘린다 — 끝나 가는 프로세스에서 핸들 몇 개를 흘리는 편이 접근 위반보다 싸다.
  //   대신 흔적을 남긴다(조용히 새면 아무도 모른다).
  if IsCallbackThread then
  begin
    if Assigned(FPipe) then
    begin
      FPipe.Stop;   // 자기-대기 가드가 있어 신호만 주고 돌아온다
    end;

    try
      TLog.Instance.Warn(Format('제어 채널(%s)을 처리기 스레드에서 해제했습니다 — ' +
        '파이프 서버와 디스패처를 흘립니다.', [FServiceName]), 'SVC');
    except
      // 기록마저 실패하면 할 수 있는 것이 없다.
    end;
  end
  else
  begin
    Stop;
    FreeAndNil(FPipe);
    FreeAndNil(FDispatcher);
  end;

  inherited;
end;

function TServiceControlChannel.ConnectionCount: Integer;
begin
  Result := 0;
  if Assigned(FPipe) then
  begin
    Result := FPipe.ConnectionCount;
  end;
end;

procedure TServiceControlChannel.DoReload(const AParams: TJsonObject; const AResult: TJsonObject);
begin
  // 주의: 타입을 적어 선언한다 — 인라인 추론(`var X := FOnReload`)은 이름만 쓴 것을
  //   <b>호출</b>로 읽는다(reference to … 라서다).
  var LProc: TServiceReloadProc := FOnReload;
  if not Assigned(LProc) then
  begin
    raise EJsonRpcError.Create(SC_JSONRPC_METHOD_NOT_FOUND,
      '이 서비스는 reload 를 구현하지 않았습니다.');
  end;

  LProc();
  AResult.B['reloaded'] := True;
end;

procedure TServiceControlChannel.DoStats(const AParams: TJsonObject; const AResult: TJsonObject);
begin
  AResult.I['pid'] := Integer(GetCurrentProcessId);
  AResult.L['uptimeMs'] := Int64(GetTickCount64 - FStartTick);
  AResult.I['connections'] := ConnectionCount;
  AResult.I['requests'] := TInterlocked.CompareExchange(FRequestCount, 0, 0);
  AResult.I['errors'] := TInterlocked.CompareExchange(FErrorCount, 0, 0);

  var LProc: TServiceStatsProc := FOnStats;
  if Assigned(LProc) then
  begin
    LProc(AResult);
  end;
end;

procedure TServiceControlChannel.DoStatus(const AParams: TJsonObject; const AResult: TJsonObject);
begin
  AResult.S['service'] := FServiceName;
  AResult.I['pid'] := Integer(GetCurrentProcessId);

  // 주의: 이 값은 SCM 이 보는 상태가 아니라 「이 프로세스가 살아 응답하고 있다」는 뜻이다.
  //   SCM 상태를 알고 싶으면 SCM 에 물어야 한다 — 자기 자신에게 물으면 언제나 running 이다.
  AResult.S['state'] := 'running';
  AResult.L['uptimeMs'] := Int64(GetTickCount64 - FStartTick);

  if Assigned(FService) then
  begin
    AResult.S['instance'] := FService.Instance;
    AResult.S['mode'] := _ModeToText(FService.Mode);
    AResult.S['displayName'] := FService.DisplayName;
    AResult.S['dataDir'] := FService.DataDir;
  end;
end;

function TServiceControlChannel.GetActive: Boolean;
begin
  Result := Assigned(FPipe) and FPipe.Active;
end;

function TServiceControlChannel.GetFullPipeName: string;
begin
  Result := '';
  if Assigned(FPipe) then
  begin
    Result := FPipe.FullName;
  end;
end;

function TServiceControlChannel.GetLastError: string;
begin
  Result := '';
  if Assigned(FPipe) then
  begin
    Result := FPipe.LastError;
  end;
end;

function TServiceControlChannel.GetMaxMessageSize: Integer;
begin
  Result := 0;
  if Assigned(FPipe) then
  begin
    Result := FPipe.MaxMessageSize;
  end;
end;

function TServiceControlChannel.GetSecuritySddl: string;
begin
  Result := '';
  if Assigned(FPipe) then
  begin
    Result := FPipe.SecuritySddl;
  end;
end;

function TServiceControlChannel.GetSendTimeoutMs: Cardinal;
begin
  Result := 0;
  if Assigned(FPipe) then
  begin
    Result := FPipe.SendTimeoutMs;
  end;
end;

procedure TServiceControlChannel.HandleError(const AContext: string; const AErrorCode: Cardinal;
  const AText: string);
begin
  GChannelCallback := Pointer(Self);
  try
    TInterlocked.Increment(FErrorCount);
    try
      TLog.Instance.Warn(Format('제어 채널 오류 [%s] %s (오류 %d)',
        [AContext, AText, AErrorCode]), 'SVC');
    except
      // 기록에 실패해도 워커 스레드로 예외를 올리지 않는다.
    end;
  finally
    GChannelCallback := nil;
  end;
end;

procedure TServiceControlChannel.HandleMessage(const AConnId: UInt64; const AData: TBytes);
begin
  // 주의: 여기서 새어 나간 예외는 운반 계층이 잡아 주지만(그쪽도 try..except 를 갖는다)
  //   그것에 기대지 않는다 — 이 자리가 앱 코드에 가장 가깝고, 파이프는 인증된 사용자
  //   누구나 보낼 수 있다. 파이프만 조용히 죽고 서비스가 멀쩡해 보이는 것이 가장 나쁘다.
  GChannelCallback := Pointer(Self);
  try
    try
      TInterlocked.Increment(FRequestCount);

      var LResponse := FDispatcher.ProcessMessage(SCIpcBytesToText(AData));

      // 알림에는 응답이 없다 — 빈 문자열이면 아무것도 보내지 않는다.
      if (LResponse <> '') then
      begin
        FPipe.Send(AConnId, LResponse);
      end;
    except
      on E: Exception do
      begin
        TInterlocked.Increment(FErrorCount);
        try
          TLog.Instance.Error(Format('제어 채널 요청 처리 중 예외: %s: %s',
            [E.ClassName, E.Message]), 'SVC');
        except
          // 기록마저 실패하면 할 수 있는 것이 없다.
        end;
      end;
    end;
  finally
    GChannelCallback := nil;
  end;
end;

procedure TServiceControlChannel.InitChannel(const AService: TService; const AServiceName: string);
begin
  if (AServiceName = '') then
  begin
    raise EIpcPipe.Create('제어 채널에는 서비스 이름이 필요합니다.');
  end;

  FService := AService;
  FServiceName := AServiceName;
  FStartTick := GetTickCount64;

  FDispatcher := TJsonRpcDispatcher.Create;

  // 사용자 세션의 백그라운드 프로세스는 세션마다 이름을 따로 두고, 그 사용자와 SYSTEM 만 붙게 한다.
  var LSessionLocal := Assigned(AService) and (AService.Mode = smBackground);
  FPipe := TIpcPipeServer.Create(SCComposeControlPipeName(AServiceName, LSessionLocal));
  if LSessionLocal then
  begin
    var LSid := CurrentUserSid;
    if LSid <> '' then
    begin
      FPipe.SecuritySddl := 'D:(A;;GA;;;SY)(A;;GA;;;' + LSid + ')';
    end;
  end;

  // 주의: 운반 계층의 32MB 를 그대로 두지 않는다 — 제어 요청은 수십 바이트인데 이 파이프는
  //   인증된 사용자 누구나 열 수 있다. 상한이 곧 한 연결이 쥘 수 있는 메모리다.
  FPipe.MaxMessageSize := SC_SERVICE_CTL_MAX_MESSAGE;

  FPipe.OnError := HandleError;
  FPipe.OnMessage := HandleMessage;

  RegisterDefaults;
end;

function TServiceControlChannel.IsCallbackThread: Boolean;
begin
  Result := GChannelCallback = Pointer(Self);
end;

procedure TServiceControlChannel.Log(const AText: string; const ALevel: string);
begin
  var LParams := TJsonObject.Create;
  try
    LParams.S['level'] := ALevel;
    LParams.S['text'] := AText;
    LParams.S['time'] := DateToISO8601(Now, False);
    Notify(SC_SERVICE_CTL_LOG_METHOD, LParams);
  finally
    LParams.Free;
  end;
end;

procedure TServiceControlChannel.Notify(const AMethod: string; const AParams: TJsonObject);
begin
  if not Active then
  begin
    Exit;
  end;

  FPipe.Broadcast(SCJsonRpcBuildNotification(AMethod, AParams));
end;

procedure TServiceControlChannel.RegisterDefaults;
begin
  FDispatcher.RegisterMethod('status',
    procedure(const AParams: TJsonObject; const AResult: TJsonObject)
    begin
      DoStatus(AParams, AResult);
    end);

  FDispatcher.RegisterMethod('stats',
    procedure(const AParams: TJsonObject; const AResult: TJsonObject)
    begin
      DoStats(AParams, AResult);
    end);

  FDispatcher.RegisterMethod('reload',
    procedure(const AParams: TJsonObject; const AResult: TJsonObject)
    begin
      DoReload(AParams, AResult);
    end);
end;

procedure TServiceControlChannel.SetMaxMessageSize(const AValue: Integer);
begin
  FPipe.MaxMessageSize := AValue;
end;

procedure TServiceControlChannel.SetSecuritySddl(const AValue: string);
begin
  FPipe.SecuritySddl := AValue;
end;

procedure TServiceControlChannel.SetSendTimeoutMs(const AValue: Cardinal);
begin
  FPipe.SendTimeoutMs := AValue;
end;

procedure TServiceControlChannel.Start;
begin
  FPipe.Start;
  TLog.Instance.Info(Format('제어 채널을 열었습니다: %s', [FPipe.FullName]), 'SVC');
end;

procedure TServiceControlChannel.Stop;
begin
  if Assigned(FPipe) then
  begin
    FPipe.Stop;
  end;
end;

{$ENDREGION}

end.
