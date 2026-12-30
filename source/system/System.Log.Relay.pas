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
///   <para>민감 정보 가리기: <c>TLogRelayOptions.Mask</c>, 또는 환경 변수 <c>LUMI_LOG_MASK=1</c> 이면 암호·토큰·전자우편·
///   주민등록번호·카드 번호·휴대 전화 번호를 보내기 전에 별표로 바꾼다(<see cref="TLogRelay.MaskText"/>). 기본은 꺼짐.
///   뒤 스레드가 JSON 으로 바꿀 때 하므로 로그를 남기는 스레드는 늦어지지 않는다. 다른 핸들러(파일 등)의 글은 그대로다.</para>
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
  /// <summary>UDP 데이터그램 하나에 싣는 최대 바이트. IPv4 UDP 데이터 상한(65507)보다 조금 작게 둔다.</summary>
  LOG_RELAY_UDP_MAX_BYTES = 65000;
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
    /// <summary>
    ///   민감 정보를 가리고 보낸다(<see cref="TLogRelay.MaskText"/>) — 글은 언제나, 상세는 형식이 <c>binary</c> 가 아닐 때.
    ///   환경 변수 <c>LUMI_LOG_MASK</c> 가 켜라고 하면 이 값이 False 여도 켜진다.
    /// </summary>
    Mask: Boolean;
    /// <summary>기본값 — 파이프, 표준 이름, 가리지 않음.</summary>
    class function Default: TLogRelayOptions; static;
    /// <summary>
    ///   환경 변수 <c>LUMI_LOG_MASK</c> 의 값이 켜라는 뜻인가 — <c>1</c>·<c>true</c>·<c>on</c>·<c>yes</c>(대소문자 무시).
    ///   그 밖의 값과 빈 값은 False.
    /// </summary>
    class function IsMaskOn(const AText: string): Boolean; static;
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
    /// <summary>
    ///   민감한 값을 별표로 바꾼 글 — <c>Mask</c> 가 켜져 있을 때 중계가 글과 상세에 하는 일이다. 차례로: JWT,
    ///   <c>Bearer</c>·<c>Basic</c> 뒤의 값, 이름이 password·passwd·pwd·secret·token·api_key·access_key·private_key·
    ///   authorization·credential 로 시작하는 항목의 값(<c>이름=값</c>·<c>"이름":"값"</c>), 전자우편의 @ 앞(첫 글자만
    ///   남김), 주민등록번호 뒤 여섯 자리, 카드 번호 앞 열두 자리, 휴대 전화 번호 가운데 자리.
    /// </summary>
    /// <remarks>
    ///   규칙과 결과는 lumiLog 의 다른 언어 클라이언트와 같다(공통 사례: <c>tests\rtl\logrelay\mask-cases.tsv</c>).
    ///   정규식 엔진을 쓰지 않으며 시간은 글 길이에 비례한다. 상태가 없어 어느 스레드에서 불러도 된다.
    /// </remarks>
    /// <param name="AText">원래 글.</param>
    /// <returns>가린 글. 가릴 것이 없으면 <paramref name="AText"/> 그대로(복사하지 않는다).</returns>
    class function MaskText(const AText: string): string; static;
  end;

/// <summary>뷰어가 여는 파이프 이름(접두어 <c>\\.\pipe\</c> 없이).</summary>
function LogRelayPipeName: string;

implementation

{$REGION 'uses'}
uses
{$IFDEF MSWINDOWS}
  Winapi.Windows,
  Winapi.Winsock2,
{$ELSE}
  BaseUnix,
  Syscall,
  UnixType,
  System.Internal.LinuxIo,
{$ENDIF}
  System.Classes,
  System.SyncObjs,
  System.DateUtils,
  System.Generics.Collections,
  System.Math,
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
  Result.Mask := False;
end;

class function TLogRelayOptions.IsMaskOn(const AText: string): Boolean;
begin
  var LText := Trim(AText);
  Result := SameText(LText, '1') or SameText(LText, 'true') or SameText(LText, 'on') or SameText(LText, 'yes');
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
      { 주의: Word 로 바로 넣으면 범위 밖 값(70000)이 잘려 엉뚱한 포트(4464)로 간다 — 범위 밖이면 기본 포트. }
      var LPort := StrToIntDef(LHostPort.Substring(LColon + 1), LOG_RELAY_UDP_PORT);
      if (LPort <= 0) or (LPort > High(Word)) then
      begin
        LPort := LOG_RELAY_UDP_PORT;
      end;

      AOptions.UdpPort := LPort;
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
{$IFDEF MSWINDOWS}
    FSocket: TSocket;
    FAddr: TSockAddrIn;
    FStarted: Boolean;
{$ELSE}
    FSocket: THandle;
    FAddr: array[0..15] of Byte;
{$ENDIF}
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

{$IFDEF MSWINDOWS}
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
{$ELSE}
{$I System.Log.Relay.Linux.inc}
{$ENDIF}

function TUdpTransport.MaxChars: Integer;
begin
  Result := LOG_RELAY_UDP_CHARS;
end;

{ 민감 정보 가리기 — 규칙 아홉 개를 차례로, 규칙마다 글을 처음부터 끝까지 한 번 훑는다.
  정규식 엔진을 쓰지 않는다: 규칙이 모두 「왼쪽부터, 겹치지 않게, 탐욕」이고 되돌아가 볼 갈래가 없어 손으로 쓴 훑기가
  같은 결과를 내며, 글 길이에 비례하는 시간만 든다(키 이름이 줄줄이 붙은 글에서도). 상태가 없어 어느 스레드에서 불러도 된다.
  기준은 lumiLog 의 파이썬 클라이언트(_MASKS)와 공통 사례 파일(tests\rtl\logrelay\mask-cases.tsv)이다. }

type
  { 한 규칙이 고쳐 쓰는 글. 처음 바꿀 때까지는 아무것도 복사하지 않는다 — 가릴 것이 없는 글은 그대로 돌아간다. }
  TMaskOutput = record
  strict private
    FSource: string;
    FBuffer: string;
    FLength: Integer;
    { 원문에서 이미 옮겼거나 건너뛴 글자 수 }
    FTaken: Integer;
    FChanged: Boolean;
    procedure Append(AChars: PChar; ACount: Integer);
  public
    procedure Start(const ASource: string);
    { 원문을 AUntil(0 부터 세는 자리) 앞까지 그대로 옮긴다. }
    procedure Keep(AUntil: Integer);
    procedure Put(const AStars: string);
    procedure PutChar(AChar: Char);
    { 원문을 AUntil 앞까지 버린다. }
    procedure Skip(AUntil: Integer);
    function  Finish: string;
  end;

  { 키 이름 뒤 글자 줄 하나의 결과. 같은 줄에서 끝나는 이름은 모두 결과가 같다 — "pwdpwdpwd…" 에서 이름마다 줄 끝까지
    다시 가지 않게 한다. }
  TMaskKeyRun = record
    First: Integer;
    Last: Integer;
    ValueAt: Integer;
  end;

procedure TMaskOutput.Start(const ASource: string);
begin
  FSource := ASource;
  FBuffer := '';
  FLength := 0;
  FTaken := 0;
  FChanged := False;
end;

procedure TMaskOutput.Append(AChars: PChar; ACount: Integer);
begin
  if ACount <= 0 then
  begin
    Exit;
  end;

  if FLength + ACount > Length(FBuffer) then
  begin
    SetLength(FBuffer, System.Math.Max(FLength + ACount, System.Math.Max(Length(FBuffer) * 2, Length(FSource) + 64)));
  end;

  Move(AChars^, (PChar(Pointer(FBuffer)) + FLength)^, ACount * SizeOf(Char));
  Inc(FLength, ACount);
end;

procedure TMaskOutput.Keep(AUntil: Integer);
begin
  Append(PChar(Pointer(FSource)) + FTaken, AUntil - FTaken);
  FTaken := AUntil;
end;

procedure TMaskOutput.Put(const AStars: string);
begin
  FChanged := True;
  Append(PChar(Pointer(AStars)), Length(AStars));
end;

procedure TMaskOutput.PutChar(AChar: Char);
begin
  FChanged := True;
  Append(@AChar, 1);
end;

procedure TMaskOutput.Skip(AUntil: Integer);
begin
  FChanged := True;
  FTaken := AUntil;
end;

function TMaskOutput.Finish: string;
begin
  if not FChanged then
  begin
    Exit(FSource);
  end;

  Keep(Length(FSource));
  SetLength(FBuffer, FLength);
  Result := FBuffer;
end;

{ 대소문자를 가리지 않는 규칙의 글자 접기. 주의: 파이썬 re.I 는 유니코드로 접는다 — İ·ı 는 i, ſ 는 s, K(켈빈)는 k 와
  같다. 기준 구현과 결과가 같으려면 이 넷도 글자로 쳐야 한다. }
function MaskFold(AChar: Char): Char; inline;
begin
  case AChar of
    'A'..'Z':
      Result := Char(Ord(AChar) + 32);
    #$0130, #$0131:
      Result := 'i';
    #$017F:
      Result := 's';
    #$212A:
      Result := 'k';
  else
    Result := AChar;
  end;
end;

function MaskIsDigit(AChar: Char): Boolean; inline;
begin
  Result := (AChar >= '0') and (AChar <= '9');
end;

{ [A-Za-z0-9] }
function MaskIsAlnum(AChar: Char): Boolean; inline;
begin
  case AChar of
    'A'..'Z', 'a'..'z', '0'..'9':
      Result := True;
  else
    Result := False;
  end;
end;

{ [A-Za-z], 대소문자 무시 }
function MaskIsLetterFolded(AChar: Char): Boolean; inline;
begin
  var LFolded := MaskFold(AChar);
  Result := (LFolded >= 'a') and (LFolded <= 'z');
end;

{ \s — 파이썬의 str.isspace 와 같은 글자들. }
function MaskIsSpace(AChar: Char): Boolean; inline;
begin
  case AChar of
    #9..#13, #$1C..#$20, #$85, #$A0, #$1680, #$2000..#$200A, #$2028, #$2029, #$202F, #$205F, #$3000:
      Result := True;
  else
    Result := False;
  end;
end;

{ [- ] }
function MaskIsSeparator(AChar: Char): Boolean; inline;
begin
  Result := (AChar = '-') or (AChar = ' ');
end;

{ 키 이름의 첫 글자일 수 있는가(p·s·t·a·c, ſ 는 s) — 글자 대부분을 함수 호출 없이 넘기려는 것이다. }
function MaskIsKeyStart(AChar: Char): Boolean; inline;
begin
  case AChar of
    'p', 'P', 's', 'S', 't', 'T', 'a', 'A', 'c', 'C', #$017F:
      Result := True;
  else
    Result := False;
  end;
end;

{ AAt 부터 숫자가 ADigits 개 이상 있는가. }
function MaskDigits(AChars: PChar; AAt, ADigits, ACount: Integer): Boolean;
begin
  if AAt + ADigits > ACount then
  begin
    Exit(False);
  end;

  for var I := AAt to AAt + ADigits - 1 do
  begin
    if not MaskIsDigit(AChars[I]) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

{ (^|[^0-9]) 다음이 AAt 인가 — 글의 처음이거나, 앞 글자가 숫자가 아니면서 앞 치환(AFloor 앞까지)이 먹지 않았다. }
function MaskDigitsStartAt(AChars: PChar; AAt, AFloor: Integer): Boolean; inline;
begin
  Result := (AAt = 0) or ((AAt - 1 >= AFloor) and not MaskIsDigit(AChars[AAt - 1]));
end;

{ (?![0-9]) 가 AAt 에서 맞는가 — 글의 끝이거나 숫자가 아니다. 그 글자를 먹지는 않는다. }
function MaskDigitsEndAt(AChars: PChar; AAt, ACount: Integer): Boolean; inline;
begin
  Result := (AAt >= ACount) or not MaskIsDigit(AChars[AAt]);
end;

{ AAt 에서 AWord(소문자)가 시작하는가, 대소문자 무시. }
function MaskWordAt(AChars: PChar; AAt, ACount: Integer; const AWord: string): Boolean;
begin
  var LLength := Length(AWord);
  if AAt + LLength > ACount then
  begin
    Exit(False);
  end;

  for var I := 0 to LLength - 1 do
  begin
    if MaskFold(AChars[AAt + I]) <> AWord[I + 1] then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

// 1. JWT: eyJ[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]{5,} → ****
function MaskJwt(const AText: string): string;

  function PartEnd(AChars: PChar; AFrom, ACount: Integer): Integer;
  begin
    Result := AFrom;
    while (Result < ACount) and (MaskIsAlnum(AChars[Result]) or (AChars[Result] = '_') or (AChars[Result] = '-')) do
    begin
      Inc(Result);
    end;
  end;

var
  LOutput: TMaskOutput;
begin
  LOutput.Start(AText);
  var LChars := PChar(Pointer(AText));
  var LCount := Length(AText);
  var LAt := 0;
  // 가장 짧은 것이 20자다(eyJ + 5 + . + 5 + . + 5)
  while LAt + 20 <= LCount do
  begin
    if (LChars[LAt] <> 'e') or (LChars[LAt + 1] <> 'y') or (LChars[LAt + 2] <> 'J') then
    begin
      Inc(LAt);
      Continue;
    end;

    var LFirstEnd := PartEnd(LChars, LAt + 3, LCount);
    var LEnd := LFirstEnd;
    var LFound := LFirstEnd - (LAt + 3) >= 5;
    for var I := 2 to 3 do
    begin
      LFound := LFound and (LEnd < LCount) and (LChars[LEnd] = '.');
      if LFound then
      begin
        var LPartEnd := PartEnd(LChars, LEnd + 1, LCount);
        LFound := LPartEnd - (LEnd + 1) >= 5;
        LEnd := LPartEnd;
      end;
    end;

    if LFound then
    begin
      LOutput.Keep(LAt);
      LOutput.Put('****');
      LOutput.Skip(LEnd);
      LAt := LEnd;
    end
    else
    begin
      // 첫 토막 안에서 다시 시작하는 eyJ 는 같은 자리에서 끝나 같은 까닭으로 틀린다 — 토막 끝으로 건너뛴다.
      LAt := LFirstEnd;
    end;
  end;

  Result := LOutput.Finish;
end;

// 2. (^|[^A-Za-z0-9])(bearer|basic)(\s+)[A-Za-z0-9._~+/=-]{8,} → \1\2\3****, 대소문자 무시
function MaskScheme(const AText: string): string;
var
  LOutput: TMaskOutput;
begin
  LOutput.Start(AText);
  var LChars := PChar(Pointer(AText));
  var LCount := Length(AText);
  var LFloor := 0;
  var LAt := 0;
  // 가장 짧은 것이 14자다(basic + 공백 + 8)
  while LAt + 14 <= LCount do
  begin
    var LWord := 0;
    if ((LChars[LAt] = 'b') or (LChars[LAt] = 'B')) and ((LAt = 0) or ((LAt - 1 >= LFloor) and
      not (MaskIsLetterFolded(LChars[LAt - 1]) or MaskIsDigit(LChars[LAt - 1])))) then
    begin
      if MaskWordAt(LChars, LAt, LCount, 'bearer') then
      begin
        LWord := 6;
      end
      else
      if MaskWordAt(LChars, LAt, LCount, 'basic') then
      begin
        LWord := 5;
      end;
    end;

    if LWord = 0 then
    begin
      Inc(LAt);
      Continue;
    end;

    var LValue := LAt + LWord;
    while (LValue < LCount) and MaskIsSpace(LChars[LValue]) do
    begin
      Inc(LValue);
    end;

    var LEnd := LValue;
    if LValue > LAt + LWord then
    begin
      while LEnd < LCount do
      begin
        var LChar := LChars[LEnd];
        if not (MaskIsLetterFolded(LChar) or MaskIsDigit(LChar) or (LChar = '.') or (LChar = '_') or (LChar = '~') or
          (LChar = '+') or (LChar = '/') or (LChar = '=') or (LChar = '-')) then
        begin
          Break;
        end;

        Inc(LEnd);
      end;
    end;

    if LEnd - LValue >= 8 then
    begin
      LOutput.Keep(LValue);
      LOutput.Put('****');
      LOutput.Skip(LEnd);
      LFloor := LEnd;
      LAt := LEnd;
    end
    else
    begin
      Inc(LAt);
    end;
  end;

  Result := LOutput.Finish;
end;

{ 키 이름: password|passwd|pwd|secret|token|api[_-]?key|access[_-]?key|private[_-]?key|authorization|credential.
  AAt 에서 시작하면 그 끝(다음 글자 자리), 아니면 -1. }
function MaskKeyEnd(AChars: PChar; AAt, ACount: Integer): Integer;

  function NameEnd(const AWord: string): Integer;
  begin
    if MaskWordAt(AChars, AAt, ACount, AWord) then
    begin
      Result := AAt + Length(AWord);
    end
    else
    begin
      Result := -1;
    end;
  end;

  { AWord, 있으면 _ 나 -, 그리고 key }
  function NameKeyEnd(const AWord: string): Integer;
  begin
    Result := NameEnd(AWord);
    if Result < 0 then
    begin
      Exit;
    end;

    if (Result < ACount) and ((AChars[Result] = '_') or (AChars[Result] = '-')) then
    begin
      Inc(Result);
    end;

    if MaskWordAt(AChars, Result, ACount, 'key') then
    begin
      Inc(Result, 3);
    end
    else
    begin
      Result := -1;
    end;
  end;

begin
  Result := -1;
  // 가장 짧은 이름이 세 글자다(pwd). 둘째 글자까지 보고 고른다 — 흔한 글자(a·s·t)마다 낱말을 견주지 않는다.
  if AAt + 3 > ACount then
  begin
    Exit;
  end;

  var LSecond := MaskFold(AChars[AAt + 1]);
  case MaskFold(AChars[AAt]) of
    'p':
      case LSecond of
        'a':
          begin
            Result := NameEnd('password');
            if Result < 0 then
            begin
              Result := NameEnd('passwd');
            end;
          end;
        'w':
          Result := NameEnd('pwd');
        'r':
          Result := NameKeyEnd('private');
      end;
    's':
      if LSecond = 'e' then
      begin
        Result := NameEnd('secret');
      end;
    't':
      if LSecond = 'o' then
      begin
        Result := NameEnd('token');
      end;
    'a':
      case LSecond of
        'p':
          Result := NameKeyEnd('api');
        'c':
          Result := NameKeyEnd('access');
        'u':
          Result := NameEnd('authorization');
      end;
    'c':
      if LSecond = 'r' then
      begin
        Result := NameEnd('credential');
      end;
  end;
end;

// 규칙 3~5 의 앞머리: (?:키 이름)[A-Za-z_]*["']?\s*[:=]\s* 가 AAt 에서 맞으면 그 끝(값이 시작하는 자리), 아니면 -1.
function MaskKeyHead(AChars: PChar; AAt, ACount: Integer; var ARun: TMaskKeyRun): Integer;
begin
  var LKeyEnd := MaskKeyEnd(AChars, AAt, ACount);
  if LKeyEnd < 0 then
  begin
    Exit(-1);
  end;

  if (LKeyEnd >= ARun.First) and (LKeyEnd <= ARun.Last) then
  begin
    Exit(ARun.ValueAt);
  end;

  var LAt := LKeyEnd;
  while (LAt < ACount) and (MaskIsLetterFolded(AChars[LAt]) or (AChars[LAt] = '_')) do
  begin
    Inc(LAt);
  end;

  ARun.First := LKeyEnd;
  ARun.Last := LAt;
  ARun.ValueAt := -1;
  if (LAt < ACount) and ((AChars[LAt] = '"') or (AChars[LAt] = '''')) then
  begin
    Inc(LAt);
  end;

  while (LAt < ACount) and MaskIsSpace(AChars[LAt]) do
  begin
    Inc(LAt);
  end;

  if (LAt < ACount) and ((AChars[LAt] = ':') or (AChars[LAt] = '=')) then
  begin
    Inc(LAt);
    while (LAt < ACount) and MaskIsSpace(AChars[LAt]) do
    begin
      Inc(LAt);
    end;

    ARun.ValueAt := LAt;
  end;

  Result := ARun.ValueAt;
end;

// 3·4. 앞머리 다음의 따옴표 안: (앞머리)"[^"]*" → \1"****" (AQuote 가 ' 이면 작은따옴표)
function MaskQuoted(const AText: string; AQuote: Char): string;
var
  LOutput: TMaskOutput;
  LRun: TMaskKeyRun;
begin
  LOutput.Start(AText);
  var LChars := PChar(Pointer(AText));
  var LCount := Length(AText);
  LRun.First := -1;
  LRun.Last := -2;
  var LAt := 0;
  while LAt < LCount do
  begin
    if not MaskIsKeyStart(LChars[LAt]) then
    begin
      Inc(LAt);
      Continue;
    end;

    var LValue := MaskKeyHead(LChars, LAt, LCount, LRun);
    if (LValue < 0) or (LValue >= LCount) or (LChars[LValue] <> AQuote) then
    begin
      Inc(LAt);
      Continue;
    end;

    var LClose := LValue + 1;
    while (LClose < LCount) and (LChars[LClose] <> AQuote) do
    begin
      Inc(LClose);
    end;

    // 닫는 따옴표가 뒤에 없다 — 더 뒤에서 시작해도 없다.
    if LClose >= LCount then
    begin
      Break;
    end;

    LOutput.Keep(LValue + 1);
    LOutput.Put('****');
    LOutput.Skip(LClose);
    LAt := LClose + 1;
  end;

  Result := LOutput.Finish;
end;

// 5. 따옴표 없는 값: (앞머리["']?)[^\s"',;&}]+ → \1****
function MaskValue(const AText: string): string;
var
  LOutput: TMaskOutput;
  LRun: TMaskKeyRun;
begin
  LOutput.Start(AText);
  var LChars := PChar(Pointer(AText));
  var LCount := Length(AText);
  LRun.First := -1;
  LRun.Last := -2;
  var LAt := 0;
  while LAt < LCount do
  begin
    if not MaskIsKeyStart(LChars[LAt]) then
    begin
      Inc(LAt);
      Continue;
    end;

    var LValue := MaskKeyHead(LChars, LAt, LCount, LRun);
    if LValue < 0 then
    begin
      Inc(LAt);
      Continue;
    end;

    if (LValue < LCount) and ((LChars[LValue] = '"') or (LChars[LValue] = '''')) then
    begin
      Inc(LValue);
    end;

    var LEnd := LValue;
    while LEnd < LCount do
    begin
      var LChar := LChars[LEnd];
      if MaskIsSpace(LChar) or (LChar = '"') or (LChar = '''') or (LChar = ',') or (LChar = ';') or (LChar = '&') or
        (LChar = '}') then
      begin
        Break;
      end;

      Inc(LEnd);
    end;

    if LEnd > LValue then
    begin
      LOutput.Keep(LValue);
      LOutput.Put('****');
      LOutput.Skip(LEnd);
      LAt := LEnd;
    end
    else
    begin
      Inc(LAt);
    end;
  end;

  Result := LOutput.Finish;
end;

// 6. 전자우편: ([A-Za-z0-9._%+-])[A-Za-z0-9._%+-]*(@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+) → \1***\2
function MaskMail(const AText: string): string;

  function IsLocal(AChar: Char): Boolean;
  begin
    Result := MaskIsAlnum(AChar) or (AChar = '.') or (AChar = '_') or (AChar = '%') or (AChar = '+') or (AChar = '-');
  end;

  function LabelEnd(AChars: PChar; AFrom, ACount: Integer): Integer;
  begin
    Result := AFrom;
    while (Result < ACount) and (MaskIsAlnum(AChars[Result]) or (AChars[Result] = '-')) do
    begin
      Inc(Result);
    end;
  end;

var
  LOutput: TMaskOutput;
begin
  LOutput.Start(AText);
  var LChars := PChar(Pointer(AText));
  var LCount := Length(AText);
  var LAt := 0;
  var LSign := 0;
  while True do
  begin
    // @ 를 먼저 찾고 그 앞 글자 줄을 거슬러 잡는다 — @ 가 없는 글(대부분)은 여기서 끝난다.
    while (LSign < LCount) and (LChars[LSign] <> '@') do
    begin
      Inc(LSign);
    end;

    if LSign >= LCount then
    begin
      Break;
    end;

    // 줄은 앞 치환이 먹은 곳(LAt)을 넘어가지 않는다.
    var LStart := LSign;
    while (LStart > LAt) and IsLocal(LChars[LStart - 1]) do
    begin
      Dec(LStart);
    end;

    var LEnd := LSign + 1;
    var LLabels := 0;
    if LStart < LSign then
    begin
      LEnd := LabelEnd(LChars, LSign + 1, LCount);
      if LEnd > LSign + 1 then
      begin
        while (LEnd < LCount) and (LChars[LEnd] = '.') do
        begin
          var LNext := LabelEnd(LChars, LEnd + 1, LCount);
          if LNext = LEnd + 1 then
          begin
            Break;
          end;

          LEnd := LNext;
          Inc(LLabels);
        end;
      end;
    end;

    if LLabels > 0 then
    begin
      LOutput.Keep(LStart + 1);
      LOutput.Put('***');
      LOutput.Skip(LSign);
      LAt := LEnd;
      LSign := LEnd;
    end
    else
    begin
      // 이 @ 로는 안 된다 — 다음 @ 의 줄은 이 @ 뒤에서 시작한다.
      LAt := LSign + 1;
      LSign := LAt;
    end;
  end;

  Result := LOutput.Finish;
end;

// 7. 주민등록번호: (^|[^0-9])([0-9]{6}-[1-8])[0-9]{6}(?![0-9]) → \1\2******
// 뒤 세 규칙의 끝은 내다보기만 한다 — 뒤 글자를 먹지 않으므로 글자 하나를 사이에 둔 다음 번호도 한 번에 잡힌다.
function MaskResident(const AText: string): string;
var
  LOutput: TMaskOutput;
begin
  LOutput.Start(AText);
  var LChars := PChar(Pointer(AText));
  var LCount := Length(AText);
  var LFloor := 0;
  var LAt := 0;
  while LAt + 14 <= LCount do
  begin
    if MaskIsDigit(LChars[LAt]) and MaskDigitsStartAt(LChars, LAt, LFloor) and MaskDigits(LChars, LAt, 6, LCount) and (LChars[LAt + 6] = '-') and
      (LChars[LAt + 7] >= '1') and (LChars[LAt + 7] <= '8') and MaskDigits(LChars, LAt + 8, 6, LCount) and
      MaskDigitsEndAt(LChars, LAt + 14, LCount) then
    begin
      LOutput.Keep(LAt + 8);
      LOutput.Put('******');
      LOutput.Skip(LAt + 14);
      LFloor := LAt + 14;
      LAt := LFloor;
    end
    else
    begin
      Inc(LAt);
    end;
  end;

  Result := LOutput.Finish;
end;

// 8. 카드 번호: (^|[^0-9])[0-9]{4}([- ])[0-9]{4}[- ][0-9]{4}([- ][0-9]{4})(?![0-9]) → \1****\2****\2****\3
// 둘째 구분자 자리에도 첫 구분자가 들어간다(기준 구현 그대로).
function MaskCard(const AText: string): string;
var
  LOutput: TMaskOutput;
begin
  LOutput.Start(AText);
  var LChars := PChar(Pointer(AText));
  var LCount := Length(AText);
  var LFloor := 0;
  var LAt := 0;
  while LAt + 19 <= LCount do
  begin
    if MaskIsDigit(LChars[LAt]) and MaskDigitsStartAt(LChars, LAt, LFloor) and MaskDigits(LChars, LAt, 4, LCount) and
      MaskIsSeparator(LChars[LAt + 4]) and MaskDigits(LChars, LAt + 5, 4, LCount) and
      MaskIsSeparator(LChars[LAt + 9]) and MaskDigits(LChars, LAt + 10, 4, LCount) and
      MaskIsSeparator(LChars[LAt + 14]) and MaskDigits(LChars, LAt + 15, 4, LCount) and
      MaskDigitsEndAt(LChars, LAt + 19, LCount) then
    begin
      LOutput.Keep(LAt);
      LOutput.Put('****');
      LOutput.PutChar(LChars[LAt + 4]);
      LOutput.Put('****');
      LOutput.PutChar(LChars[LAt + 4]);
      LOutput.Put('****');
      LOutput.Skip(LAt + 14);
      LFloor := LAt + 19;
      LAt := LFloor;
    end
    else
    begin
      Inc(LAt);
    end;
  end;

  Result := LOutput.Finish;
end;

// 9. 휴대 전화: (^|[^0-9])(01[016789][- ]?)[0-9]{3,4}([- ]?[0-9]{4})(?![0-9]) → \1\2****\3
function MaskPhone(const AText: string): string;
var
  LOutput: TMaskOutput;
begin
  LOutput.Start(AText);
  var LChars := PChar(Pointer(AText));
  var LCount := Length(AText);
  var LFloor := 0;
  var LAt := 0;
  // 가장 짧은 것이 10자다(01x + 3 + 4)
  while LAt + 10 <= LCount do
  begin
    var LFound := False;
    var LMiddle := 0;
    var LLast := 0;
    var LEnd := 0;
    if (LChars[LAt] = '0') and (LChars[LAt + 1] = '1') and MaskDigitsStartAt(LChars, LAt, LFloor) then
    begin
      case LChars[LAt + 2] of
        '0', '1', '6'..'9':
          begin
            LMiddle := LAt + 3;
            if MaskIsSeparator(LChars[LMiddle]) then
            begin
              Inc(LMiddle);
            end;

            // 가운데는 탐욕이라 네 자리를 먼저, 안 되면 세 자리
            for var I := 4 downto 3 do
            begin
              if not MaskDigits(LChars, LMiddle, I, LCount) then
              begin
                Continue;
              end;

              LLast := LMiddle + I;
              LEnd := LLast;
              if (LEnd < LCount) and MaskIsSeparator(LChars[LEnd]) then
              begin
                Inc(LEnd);
              end;

              if MaskDigits(LChars, LEnd, 4, LCount) and MaskDigitsEndAt(LChars, LEnd + 4, LCount) then
              begin
                Inc(LEnd, 4);
                LFound := True;
                Break;
              end;
            end;
          end;
      end;
    end;

    if LFound then
    begin
      LOutput.Keep(LMiddle);
      LOutput.Put('****');
      LOutput.Skip(LLast);
      LFloor := LEnd;
      LAt := LFloor;
    end
    else
    begin
      Inc(LAt);
    end;
  end;

  Result := LOutput.Finish;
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
    { 받는 쪽을 찾아 보았고 없었는가 — Stop 이 줄지 않을 큐를 기다리지 않게 한다. 아직 찾아 보기 전에는 False 라
      켜자마자 끝나는 프로그램의 로그도 보낼 틈이 있다. }
    FNoReceiver: Boolean;
    procedure Run;
    { 큐를 비워 묶음으로 보낸다. 보내지 못한 것은 큐 앞에 되돌린다. }
    procedure SendPending(const ATransport: IRelayTransport);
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
      if (FCount = 0) or FNoReceiver then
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

{ 글과 글자로 된 상세를 가린다. 바이트(base64)는 그대로 둔다. }
procedure MaskEntry(var AEntry: TLogEntry);
begin
  AEntry.Text := TLogRelay.MaskText(AEntry.Text);
  if (AEntry.Detail <> '') and (AEntry.DetailType <> 'binary') then
  begin
    AEntry.Detail := TLogRelay.MaskText(AEntry.Detail);
  end;
end;

{ AMaxLength 글자를 넘는 글만 자르고 자른 표시를 단다. }
function ShortText(const AText: string; AMaxLength: Integer): string;
begin
  Result := AText;
  if Length(AText) > AMaxLength then
  begin
    Result := Copy(AText, 1, AMaxLength) + '…';
  end;
end;

procedure TLogRelayHandler.SendPending(const ATransport: IRelayTransport);
begin
  var LBatch := TakeAll;
  var LFrom := 0;
  var LMaxChars := ATransport.MaxChars;
  var LLimit := LOG_RELAY_BATCH;
  var LShrunk := False;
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
      while (LTo <= High(LBatch)) and (LTo - LFrom < LLimit) and
        ((LTo = LFrom) or (LChars < LMaxChars)) do
      begin
        var LEntry := LBatch[LTo];
        // 가리기는 자르기보다 먼저다 — 잘린 토큰·번호는 규칙에 맞지 않아 앞부분이 그대로 나간다.
        if FOptions.Mask then
        begin
          MaskEntry(LEntry);
        end;

        // 한 건이 한도보다 크면 상세를 잘라 보낸다 — UDP 데이터그램에 들어가야 한다.
        if Length(LEntry.Detail) > LMaxChars then
        begin
          LEntry.Detail := Copy(LEntry.Detail, 1, LMaxChars) + '…';
        end;

        AddJson(LItems, LEntry);
        Inc(LChars, Length(LEntry.Text) + Length(LEntry.Detail) + Length(LEntry.Tag) + 64);
        Inc(LTo);
      end;

      var LText := LMsg.ToJSON(True);

      { 주의: 글자 수 한도는 넣기 전에만 보고 본문(Text)은 자르지 않는다 — 한글은 UTF-8 로 글자당 3바이트라 묶음이
        데이터그램 상한을 넘을 수 있다. 그대로 보내면 sendto 가 늘 실패하고, 실패한 묶음을 큐 앞에 되돌리므로
        그 뒤 로그가 영영 나가지 않는다. 넘치면 묶음을 반으로 줄이고, 한 건뿐이면 본문을 잘라 한 번 더 본다. }
      if (FOptions.Transport = lrtUdp) and (TEncoding.UTF8.GetByteCount(LText) > LOG_RELAY_UDP_MAX_BYTES) then
      begin
        FLock.Enter;
        try
          Inc(FDropped, LMsg.L['dropped']);
        finally
          FLock.Leave;
        end;

        if LTo - LFrom > 1 then
        begin
          LLimit := (LTo - LFrom) div 2;
        end
        else
        if not LShrunk then
        begin
          // 여기서도 먼저 가린다 — 자른 뒤에는 규칙이 알아보지 못한다.
          if FOptions.Mask then
          begin
            MaskEntry(LBatch[LFrom]);
          end;

          LBatch[LFrom].Text := ShortText(LBatch[LFrom].Text, LMaxChars div 4);
          LBatch[LFrom].Detail := ShortText(LBatch[LFrom].Detail, LMaxChars div 4);
          LShrunk := True;
        end
        else
        begin
          // 잘라도 안 들어가면(태그 등) 버리고 센다 — 막힌 한 건이 뒤의 모든 로그를 붙잡지 않게.
          FLock.Enter;
          try
            Inc(FDropped);
          finally
            FLock.Leave;
          end;

          LFrom := LTo;
          LLimit := LOG_RELAY_BATCH;
          LShrunk := False;
        end;

        Continue;
      end;

      if not ATransport.Send(LText) then
      begin
        ATransport.Disconnect;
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
      LLimit := LOG_RELAY_BATCH;
      LShrunk := False;
    finally
      LMsg.Free;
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
        FNoReceiver := True;
        FWake.WaitFor(LOG_RELAY_RETRY_MS);
        Continue;
      end;
    end;

    FNoReceiver := False;

    // UDP 는 연결이 없다 — 뒤늦게 켠 뷰어도 앱 정보를 알게 hello 를 5초마다 다시 보낸다.
    if (FOptions.Transport = lrtUdp) and (GetTickCount64 >= LNextHello) then
    begin
      LTransport.Send(FHello);
      LNextHello := GetTickCount64 + 5000;
    end;

    // 한꺼번에 가져와 묶음(최대 LOG_RELAY_BATCH 건·전송 방식의 최대 글자 수)으로 보낸다.
    // 보내다 끊기면 그 묶음부터 큐 앞에 되돌려 다음 연결에 보낸다.
    // 주의: 뒤 스레드는 예외로 죽으면 아무도 모른 채 큐만 넘친다 — 한 바퀴씩 감싸 다음 바퀴로 넘어간다.
    try
      SendPending(LTransport);
    except
      on E: Exception do
      begin
        OutputDebugString(PChar('[System.Log.Relay] ' + E.ClassName + ': ' + E.Message));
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
    // 받는 곳만 바꾼다 — 코드가 켠 가리기는 남는다.
    LEnv.Mask := LOptions.Mask;
    LOptions := LEnv;
  end;

  // 환경 변수는 켜기만 한다: 앱을 다시 빌드하지 않고 가리게 하는 길이지, 코드가 켠 것을 끄는 길이 아니다.
  if TLogRelayOptions.IsMaskOn(GetEnvironmentVariable('LUMI_LOG_MASK')) then
  begin
    LOptions.Mask := True;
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

class function TLogRelay.MaskText(const AText: string): string;
begin
  Result := AText;
  if Result = '' then
  begin
    Exit;
  end;

  Result := MaskJwt(Result);
  Result := MaskScheme(Result);
  Result := MaskQuoted(Result, '"');
  Result := MaskQuoted(Result, '''');
  Result := MaskValue(Result);
  Result := MaskMail(Result);
  Result := MaskResident(Result);
  Result := MaskCard(Result);
  Result := MaskPhone(Result);
end;

initialization

finalization
  TLogRelay.Uninstall;

end.
