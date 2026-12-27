{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.SocketAPI;

interface

uses
  System.SysUtils,
  Winapi.Windows,
  Net.Winsock2,
  Net.Wship6;

type
  TSocket = Net.Winsock2.TSocket;

const
  SOCKET_ERROR   = -1;
  INVALID_SOCKET = TSocket(-1);

  /// <summary>TCP keepalive 기본값: 첫 탐침까지 유휴 시간(초).</summary>
  KEEPALIVE_IDLE_DEFAULT     = 30;
  /// <summary>TCP keepalive 기본값: 응답이 없을 때 탐침 간격(초).</summary>
  KEEPALIVE_INTERVAL_DEFAULT = 5;
  /// <summary>TCP keepalive 기본값: 끊김으로 판정하기까지 보내는 탐침 수(Windows 기본과 같다).</summary>
  KEEPALIVE_COUNT_DEFAULT    = 10;

type
  /// <summary>IPv4·IPv6 소켓 주소를 함께 담는 원시 sockaddr 레코드. AddrLen 에 실제 주소 길이가 들어간다.</summary>
  TRawSockAddrIn = packed record
    AddrLen: Integer;
    case Integer of
      0: (Addr: sockaddr_in);
      1: (Addr6: sockaddr_in6);
  end;

  TRawAddrInfo = Net.Winsock2.{$IFDEF UNICODE}TAddrInfoW{$ELSE}TAddrInfo{$ENDIF};
  PRawAddrInfo = ^TRawAddrInfo;

  /// <summary>
  ///   소켓 기본 인터페이스 래퍼
  /// </summary>
  TSocketAPI = class
  public
    /// <summary>
    ///   새 소켓 생성
    /// </summary>
    class function NewSocket(const ADomain, AType, AProtocol: Integer): TSocket; static;

    /// <summary>
    ///   새 Tcp 소켓 생성
    /// </summary>
    class function NewTcp: TSocket; static;

    /// <summary>
    ///   새 Udp 소켓 생성
    /// </summary>
    class function NewUdp: TSocket; static;

    /// <summary>
    ///   소켓 닫기
    /// </summary>
    class function CloseSocket(const ASocket: TSocket): Integer; static;

    /// <summary>
    ///   소켓 종료(SD_RECEIVE=0, SD_SEND=1, SD_BOTH=2)
    /// </summary>
    class function Shutdown(const ASocket: TSocket; const AHow: Integer = 2): Integer; static;

    /// <summary>
    ///   연결 요청을 수락하고 Socket 을 할당
    /// </summary>
    class function Accept(const ASocket: TSocket; const Addr: PSockAddr; const AddrLen: PInteger): TSocket; static;

    /// <summary>
    ///   지정한 주소와 포트에 소켓을 바인딩, IPv6 지원
    /// </summary>
    class function Bind(const ASocket: TSocket; const Addr: PSockAddr; const AddrLen: Integer): Integer; static;

    /// <summary>
    ///   접속을 받을 소켓을 주소에 묶는다. 환경 변수 LUMI_LOCAL_ONLY 가 1 이면 「모든 주소」(0.0.0.0, ::)를
    ///   이 PC 안의 주소(127.0.0.1, ::1)로 바꾼다 — 시험 중의 서버가 Windows 방화벽의 허용 창을 띄우지 않는다.
    /// </summary>
    class function BindListener(const ASocket: TSocket; const Addr: PSockAddr; const AddrLen: Integer): Integer; static;

    /// <summary>
    ///   호스트에 연결, IPv6 지원
    /// </summary>
    class function Connect(const ASocket: TSocket; const Addr: PSockAddr; const AddrLen: Integer): Integer; static;

    /// <summary>
    ///   리스닝 시작
    /// </summary>
    class function Listen(const ASocket: TSocket; const backlog: Integer = SOMAXCONN): Integer; overload; static;

    /// <summary>
    ///   데이터 수신
    /// </summary>
    class function Recv(const ASocket: TSocket; var Buf; const len: Integer; const flags: Integer = 0): Integer; static;

    /// <summary>
    ///   데이터 전송
    /// </summary>
    class function Send(const ASocket: TSocket; const Buf; const len: Integer; const flags: Integer = 0): Integer; static;

    /// <summary>
    ///    지정한 주소/포트로부터 데이터 수신(UDP 용)
    /// </summary>
    class function RecvFrom(const ASocket: TSocket; const Addr: PSockAddr; var AddrLen: Integer; var Buf; const len: Integer; const flags: Integer = 0): Integer; static;

    /// <summary>
    ///    지정한 주소/포트로 데이터 전송(UDP 용)
    /// </summary>
    class function SendTo(const ASocket: TSocket; const Addr: PSockAddr; const AddrLen: Integer; const Buf; const len: Integer; const flags: Integer = 0): Integer; static;

    /// <summary>
    ///   소켓에 연결된 원격 프로토콜 주소를 반환
    /// </summary>
    class function GetPeerName(const ASocket: TSocket; const Addr: PSockAddr; var AddrLen: Integer): Integer; static;

    /// <summary>
    ///   소켓에 연결된 로컬 프로토콜 주소를 반환
    /// </summary>
    class function GetSockName(const ASocket: TSocket; const Addr: PSockAddr; var AddrLen: Integer): Integer; static;

    /// <summary>
    ///   소켓 옵션 가져오기
    /// </summary>
    class function GetSockOpt(const ASocket: TSocket; const ALevel, AOptionName: Integer; var AOptionValue; var AOptionLen: Integer): Integer; overload; static;

    /// <summary>
    ///   소켓 옵션 가져오기
    /// </summary>
    class function GetSockOpt<T>(const ASocket: TSocket; const ALevel, AOptionName: Integer; var AOptionValue: T): Integer; overload; static;

    /// <summary>
    ///   소켓 옵션 설정
    /// </summary>
    class function SetSockOpt(const ASocket: TSocket; const ALevel, AOptionName: Integer; const AOptionValue: Pointer; AOptionLen: Integer): Integer; overload; static;

    /// <summary>
    ///   소켓 옵션 설정
    /// </summary>
    class function SetSockOpt(const ASocket: TSocket; const ALevel, AOptionName: Integer; const AOptionValue; AOptionLen: Integer): Integer; overload; static;

    /// <summary>
    ///   소켓 옵션 설정
    /// </summary>
    class function SetSockOpt<T>(const ASocket: TSocket; const ALevel, AOptionName: Integer; const AOptionValue: T): Integer; overload; static;

    /// <summary>
    ///   소켓 오류 코드 확인
    /// </summary>
    class function GetError(const ASocket: TSocket): Integer; static;

    /// <summary>
    ///   논블로킹 모드 설정
    /// </summary>
    class function SetNonBlock(const ASocket: TSocket; const ANonBlock: Boolean = True): Integer; static;

    /// <summary>
    ///   주소 재사용 모드 설정
    /// </summary>
    class function SetReUseAddr(const ASocket: TSocket; const AReUseAddr: Boolean = True): Integer; static;

    /// <summary>
    ///   포트 재사용 모드 설정(POSIX)
    /// </summary>
    class function SetReUsePort(const ASocket: TSocket; const AReUsePort: Boolean = True): Integer; static;

    /// <summary>
    ///   keep-alive 파라미터 설정
    /// </summary>
    /// <remarks>
    ///   ACount 는 TCP_KEEPCNT 로 넘긴다(Windows 10 1703 이후). 그보다 오래된 Windows 는 그 옵션이
    ///   없어 무시되고 OS 기본(Vista 이후 10회)을 쓴다 — 결과 값은 SO_KEEPALIVE·SIO_KEEPALIVE_VALS 의 것이다.
    /// </remarks>
    class function SetKeepAlive(const ASocket: TSocket; const AIdleSeconds, AInterval, ACount: Integer): Integer; static;

    /// <summary>
    ///   TCP_NODELAY 활성화
    /// </summary>
    class function SetTcpNoDelay(const ASocket: TSocket; const ANoDelay: Boolean = True): Integer; static;

    /// <summary>
    ///   전송 버퍼 크기 설정
    /// </summary>
    class function SetSndBuf(const ASocket: TSocket; const ABufSize: Integer): Integer; static;

    /// <summary>
    ///   수신 버퍼 크기 설정
    /// </summary>
    class function SetRcvBuf(const ASocket: TSocket; const ABufSize: Integer): Integer; static;

    /// <summary>
    ///   Linger 파라미터 설정(closesocket() 호출 시 아직 전송이 끝나지 않은 데이터가 있을 때 머무를 수 있는 시간(초))
    /// </summary>
    class function SetLinger(const ASocket: TSocket; const AOnOff: Boolean; const ALinger: Integer): Integer; static;

    /// <summary>
    ///   브로드캐스트 SO_BROADCAST 설정
    /// </summary>
    class function SetBroadcast(const ASocket: TSocket; const ABroadcast: Boolean = True): Integer; static;

    /// <summary>
    ///    수신 타임아웃 설정(단위: ms)
    /// </summary>
    class function SetRecvTimeout(const ASocket: TSocket; const ATimeout: Cardinal): Integer; static;

    /// <summary>
    ///    전송 타임아웃 설정(단위: ms)
    /// </summary>
    class function SetSendTimeout(const ASocket: TSocket; const ATimeout: Cardinal): Integer; static;

    /// <summary>
    ///   수신 큐 확인
    ///   ATimeout < 0 블로킹
    ///   ATimeout = 0 논블로킹으로 즉시 반환
    ///   ATimeout > 0 타임아웃 시간만큼 대기
    /// </summary>
    class function Readable(const ASocket: TSocket; const ATimeout: Integer): Integer; static;

    /// <summary>
    ///   전송 큐 확인
    ///   ATimeout < 0 블로킹
    ///   ATimeout = 0 논블로킹으로 즉시 반환
    ///   ATimeout > 0 타임아웃 시간만큼 대기
    /// </summary>
    class function Writeable(const ASocket: TSocket; const ATimeout: Integer): Integer; static;

    /// <summary>
    ///   버퍼에 수신된 바이트 수
    /// </summary>
    class function RecvdCount(const ASocket: TSocket): Integer; static;

    /// <summary>
    ///   주소 정보 파싱, IPv6 지원
    /// </summary>
    class function GetAddrInfo(const AHostName, AServiceName: string; const AHints: TRawAddrInfo): PRawAddrInfo; overload; static;

    /// <summary>
    ///   주소 정보 파싱, IPv6 지원
    /// </summary>
    class function GetAddrInfo(const AHostName: string; const APort: Word; const AHints: TRawAddrInfo): PRawAddrInfo; overload; static;

    /// <summary>
    ///   GetAddrInfo 가 반환한 데이터 해제
    /// </summary>
    class procedure FreeAddrInfo(const ARawAddrInfo: PRawAddrInfo); static;

    /// <summary>
    ///   SockAddr 구조체에서 IP 와 포트를 추출, IPv6 지원
    /// </summary>
    class procedure ExtractAddrInfo(const AAddr: PSockAddr; const AAddrLen: Integer; var AIP: string; var APort: Word); static;

    /// <summary>
    ///   도메인 이름을 IP 주소로 해석, IPv6 지원
    /// </summary>
    class function GetIpAddrByHost(const AHost: string): string; static;

    /// <summary>
    ///    소켓이 유효한지 여부
    /// </summary>
    class function IsValidSocket(const ASocket: TSocket): Boolean; static;

    /// <summary>
    ///    호스트 주소 표준화(주로 IPv6 에 [] 를 보완)
    /// </summary>
    class function StandardAddr(const AHost: string): string; static;
  end;

implementation

const
  // ws2ipdef.h — Windows 10 1703 이후
  TCP_KEEPCNT = 16;

{ TSocketAPI }

class function TSocketAPI.NewSocket(const ADomain, AType, AProtocol: Integer): TSocket;
begin
  Result :=
    Net.Winsock2.
    socket(ADomain, AType, AProtocol);

  {$IFDEF DEBUG}
  if not IsValidSocket(Result) then
    RaiseLastOSError;
  {$ENDIF}
end;

class function TSocketAPI.NewTcp: TSocket;
begin
  Result := TSocketAPI.NewSocket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
end;

class function TSocketAPI.NewUdp: TSocket;
begin
  Result := TSocketAPI.NewSocket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
end;

class function TSocketAPI.Readable(const ASocket: TSocket; const ATimeout: Integer): Integer;
var
  LFDSet: TFDSet;
  LTime_val: TTimeval;
  P: PTimeVal;
begin
  if (ATimeout >= 0) then
  begin
    LTime_val.tv_sec := ATimeout div 1000;
    LTime_val.tv_usec :=  1000 * (ATimeout mod 1000);
    P := @LTime_val;
  end
  else
    P := nil;

  FD_ZERO(LFDSet);
  FD_SET(ASocket, LFDSet);
  Result := Net.Winsock2.select(0, @LFDSet, nil, nil, P);
end;

class function TSocketAPI.Recv(const ASocket: TSocket; var Buf; const len, flags: Integer): Integer;
begin
  Result :=
    Net.Winsock2.
    recv(ASocket, Buf, len, flags);
end;

class function TSocketAPI.RecvdCount(const ASocket: TSocket): Integer;
var
  LTemp : Cardinal;
begin
  if ioctlsocket(ASocket, FIONREAD, LTemp) = SOCKET_ERROR then
    Result := -1
  else
    Result := LTemp;
end;

class function TSocketAPI.RecvFrom(const ASocket: TSocket; const Addr: PSockAddr; var AddrLen: Integer; var Buf; const len, flags: Integer): Integer;
begin
  Result := Net.Winsock2.recvfrom(ASocket, Buf, len, flags, Addr, @AddrLen);
end;

class function TSocketAPI.Accept(const ASocket: TSocket; const Addr: PSockAddr; const AddrLen: PInteger): TSocket;
begin
  Result := Net.Winsock2.accept(ASocket, Addr, AddrLen);
end;

class function TSocketAPI.Bind(const ASocket: TSocket; const Addr: PSockAddr; const AddrLen: Integer): Integer;
begin
  Result := Net.Winsock2.bind(ASocket, Addr, AddrLen);
end;

class function TSocketAPI.BindListener(const ASocket: TSocket; const Addr: PSockAddr; const AddrLen: Integer): Integer;
var
  LAddr4: TSockAddrIn;
  LAddr6: TSockAddrIn6;
begin
  if System.SysUtils.GetEnvironmentVariable('LUMI_LOCAL_ONLY') = '1' then
  begin
    if (Addr.sa_family = AF_INET) and (PSockAddrIn(Addr).sin_addr.S_addr = INADDR_ANY) then
    begin
      LAddr4 := PSockAddrIn(Addr)^;
      LAddr4.sin_addr.S_addr := htonl(INADDR_LOOPBACK);
      Exit(TSocketAPI.Bind(ASocket, @LAddr4, SizeOf(LAddr4)));
    end;
    if (Addr.sa_family = AF_INET6) and (AddrLen >= SizeOf(LAddr6)) then
    begin
      LAddr6 := PSockAddrIn6(Addr)^;
      var LBytes := PByte(@LAddr6.sin6_addr);
      var LIsAny := True;
      for var I := 0 to 15 do
        LIsAny := LIsAny and (LBytes[I] = 0);
      if LIsAny then
      begin
        LBytes[15] := 1;
        Exit(TSocketAPI.Bind(ASocket, @LAddr6, SizeOf(LAddr6)));
      end;
    end;
  end;
  Result := TSocketAPI.Bind(ASocket, Addr, AddrLen);
end;

class function TSocketAPI.CloseSocket(const ASocket: TSocket): Integer;
begin
  Result := Net.Winsock2.closesocket(ASocket);
end;

class function TSocketAPI.Shutdown(const ASocket: TSocket; const AHow: Integer): Integer;
begin
  Result := Net.Winsock2.shutdown(ASocket, AHow);
end;

class function TSocketAPI.StandardAddr(const AHost: string): string;
var
  LHost: string;
begin
  if (AHost = '') then
    Exit('');

  LHost := AHost.Trim.ToLower;

  // IPv6
  if LHost.Contains(':') then
  begin
    if not LHost.StartsWith('[', True) then
      LHost := '[' + LHost;

    if not LHost.EndsWith(']', True) then
      LHost := LHost + ']';
  end;

  Result := LHost;
end;

class function TSocketAPI.Connect(const ASocket: TSocket; const Addr: PSockAddr; const AddrLen: Integer): Integer;
begin
  Result := Net.Winsock2.connect(ASocket, Addr, AddrLen);

  {$IFDEF DEBUG}
  {$ENDIF}
end;

class function TSocketAPI.GetAddrInfo(const AHostName, AServiceName: string; const AHints: TRawAddrInfo): PRawAddrInfo;
var
  M: TMarshaller;
  LHost, LService: Pointer;
  LRet: Integer;
  LAddrInfo: PRawAddrInfo;
begin
  Result := nil;

  // 앞뒤 공백이 붙은 호스트는 getaddrinfo 가 WSAHOST_NOT_FOUND 로 거부한다.
  // URL 표기 그대로의 '[::1]' 은 현 Windows 가 받아 주지만 표준 동작이 아니므로 대괄호도 벗긴다.
  var LHostName := AHostName.Trim;
  if (LHostName.Length >= 2) and (LHostName[1] = '[') and (LHostName[LHostName.Length] = ']') then
  begin
    LHostName := LHostName.Substring(1, LHostName.Length - 2);
  end;

  if (LHostName <> '') then
    LHost := M.OutString(LHostName).ToPointer
  else
    LHost := nil;

  if (AServiceName <> '') then
    LService := M.OutString(AServiceName).ToPointer
  else
    LService := nil;

  LRet := Net.Wship6.getaddrinfo(LHost, LService, @AHints, @LAddrInfo);

  if (LRet <> 0) then
    Exit;

  Result := LAddrInfo;
end;

class function TSocketAPI.GetAddrInfo(const AHostName: string; const APort: Word; const AHints: TRawAddrInfo): PRawAddrInfo;
begin
  Result := GetAddrInfo(AHostName, APort.ToString, AHints);
end;

class function TSocketAPI.GetError(const ASocket: TSocket): Integer;
var
  LRet, LErrLen: Integer;
begin
  LErrLen := SizeOf(Integer);
  LRet := TSocketAPI.GetSockOpt(ASocket, SOL_SOCKET, SO_ERROR, Result, LErrLen);
  if (LRet <> 0) then
    Result := LRet;
end;

class procedure TSocketAPI.FreeAddrInfo(const ARawAddrInfo: PRawAddrInfo);
begin
  Net.Wship6.freeaddrinfo(PAddrInfoW(ARawAddrInfo));
end;

class procedure TSocketAPI.ExtractAddrInfo(const AAddr: PSockAddr; const AAddrLen: Integer; var AIP: string; var APort: Word);
var
  M: TMarshaller;
  LIP, LServInfo: TPtrWrapper;
begin
  LIP := M.AllocMem(NI_MAXHOST);
  LServInfo := M.AllocMem(NI_MAXSERV);
  getnameinfo(AAddr, AAddrLen, LIP.ToPointer, NI_MAXHOST, LServInfo.ToPointer, NI_MAXSERV, NI_NUMERICHOST or NI_NUMERICSERV);
  AIP := TMarshal.ReadStringAsUnicode(LIP);
  APort := TMarshal.ReadStringAsUnicode(LServInfo).ToInteger;
end;

class function TSocketAPI.GetIpAddrByHost(const AHost: string): string;
var
  LHints: TRawAddrInfo;
  LAddrInfo: PRawAddrInfo;
  LPort: Word;
begin
  FillChar(LHints, SizeOf(TRawAddrInfo), 0);
  LAddrInfo := GetAddrInfo(AHost, '', LHints);
  if (LAddrInfo = nil) then Exit('');
  ExtractAddrInfo(LAddrInfo.ai_addr, LAddrInfo.ai_addrlen, Result, LPort);
  FreeAddrInfo(LAddrInfo);
end;

class function TSocketAPI.GetPeerName(const ASocket: TSocket; const Addr: PSockAddr; var AddrLen: Integer): Integer;
begin
  Result := Net.Winsock2.getpeername(ASocket, Addr, AddrLen);
end;

class function TSocketAPI.GetSockName(const ASocket: TSocket; const Addr: PSockAddr; var AddrLen: Integer): Integer;
begin
  Result := Net.Winsock2.getsockname(ASocket, Addr, AddrLen);
end;

class function TSocketAPI.GetSockOpt(const ASocket: TSocket; const ALevel, AOptionName: Integer; var AOptionValue; var AOptionLen: Integer): Integer;
begin
  Result := Net.Winsock2.getsockopt(ASocket, ALevel, AOptionName, PAnsiChar(@AOptionValue), AOptionLen);
end;

class function TSocketAPI.GetSockOpt<T>(const ASocket: TSocket; const ALevel, AOptionName: Integer; var AOptionValue: T): Integer;
var
  LOptionLen: Integer;
begin
  // getsockopt 는 입력 버퍼 길이를 먼저 읽으므로 반드시 초기화해야 함(미초기화 시 스택 쓰레기값 전달)
  LOptionLen := SizeOf(T);
  Result := GetSockOpt(ASocket, ALevel, AOptionName, AOptionValue, LOptionLen);
end;

class function TSocketAPI.IsValidSocket(const ASocket: TSocket): Boolean;
begin
  Result := (ASocket <> INVALID_SOCKET);
end;

class function TSocketAPI.Listen(const ASocket: TSocket; const backlog: Integer): Integer;
begin
  Result := Net.Winsock2.listen(ASocket, backlog);

  {$IFDEF DEBUG}
  {$ENDIF}
end;

class function TSocketAPI.Send(const ASocket: TSocket; const Buf; const len, flags: Integer): Integer;
begin
  Result := Net.Winsock2.send(ASocket, Buf, len, flags);
end;

class function TSocketAPI.SendTo(const ASocket: TSocket; const Addr: PSockAddr; const AddrLen: Integer; const Buf; const len, flags: Integer): Integer;
begin
  Result := Net.Winsock2.sendto(ASocket, Buf, len, flags, Addr, AddrLen);
end;

class function TSocketAPI.SetBroadcast(const ASocket: TSocket; const ABroadcast: Boolean): Integer;
var
  LOptVal: Integer;
begin
  if ABroadcast then
    LOptVal := 1
  else
    LOptVal := 0;
  Result := TSocketAPI.SetSockOpt(ASocket, SOL_SOCKET, SO_BROADCAST, LOptVal, SizeOf(Integer));
end;

class function TSocketAPI.SetKeepAlive(const ASocket: TSocket; const AIdleSeconds, AInterval, ACount: Integer): Integer;
var
  LOptVal: Integer;
  LKeepAlive: tcp_keepalive;
  LBytes: Cardinal;
begin
  LOptVal := 1;
  Result := SetSockOpt(ASocket, SOL_SOCKET, SO_KEEPALIVE, LOptVal, SizeOf(Integer));
  if (Result < 0) then Exit;

  // SIO_KEEPALIVE_VALS 는 유휴 시간·간격만 정한다. 탐침 횟수는 Vista 이후 10회가 OS 기본이고,
  // Windows 10 1703 부터 TCP_KEEPCNT 로 소켓마다 바꿀 수 있다.
  LKeepAlive.onoff := 1;
  LKeepAlive.keepalivetime := AIdleSeconds * 1000;
  LKeepAlive.keepaliveinterval := AInterval * 1000;
  LBytes := 0;
  Result := WSAIoctl(ASocket, SIO_KEEPALIVE_VALS, @LKeepAlive, SizeOf(tcp_keepalive), nil, 0, @LBytes, nil, nil);
  if (Result < 0) then Exit;

  // 주의: 옛 Windows 에서는 WSAENOPROTOOPT 로 실패한다 — 그때는 OS 기본 횟수를 쓰면 되므로 결과에 넣지 않는다.
  if (ACount > 0) then
  begin
    LOptVal := ACount;
    SetSockOpt(ASocket, IPPROTO_TCP, TCP_KEEPCNT, LOptVal, SizeOf(Integer));
  end;
end;

class function TSocketAPI.SetLinger(const ASocket: TSocket; const AOnOff: Boolean; const ALinger: Integer): Integer;
var
  LLinger: linger;
begin
  if AOnOff then
    LLinger.l_onoff := 1
  else
    LLinger.l_onoff := 0;

  LLinger.l_linger := ALinger;
  Result := SetSockOpt(ASocket, SOL_SOCKET, SO_LINGER, LLinger, SizeOf(linger));
end;

class function TSocketAPI.SetNonBlock(const ASocket: TSocket; const ANonBlock: Boolean): Integer;
var
  LFlag: Cardinal;
begin
  if ANonBlock then
    LFlag := 1
  else
    LFlag := 0;

  Result := ioctlsocket(ASocket, FIONBIO, LFlag);
end;

class function TSocketAPI.SetReUseAddr(const ASocket: TSocket; const AReUseAddr: Boolean): Integer;
var
  LOptVal: Integer;
begin
  if AReUseAddr then
    LOptVal := 1
  else
    LOptVal := 0;

  Result := TSocketAPI.SetSockOpt(ASocket, SOL_SOCKET, SO_REUSEADDR, LOptVal, SizeOf(Integer));
end;

class function TSocketAPI.SetReUsePort(const ASocket: TSocket; const AReUsePort: Boolean): Integer;
begin
  Result := -1;
end;

class function TSocketAPI.SetRcvBuf(const ASocket: TSocket; const ABufSize: Integer): Integer;
begin
  Result := TSocketAPI.SetSockOpt(ASocket, SOL_SOCKET, SO_RCVBUF, ABufSize, SizeOf(Integer));
end;

class function TSocketAPI.SetRecvTimeout(const ASocket: TSocket; const ATimeout: Cardinal): Integer;
begin
  Result := SetSockOpt(ASocket, SOL_SOCKET, SO_RCVTIMEO, ATimeout, SizeOf(Cardinal));
end;

class function TSocketAPI.SetSendTimeout(const ASocket: TSocket; const ATimeout: Cardinal): Integer;
begin
  Result := TSocketAPI.SetSockOpt(ASocket, SOL_SOCKET, SO_SNDTIMEO, ATimeout, SizeOf(Cardinal));
end;

class function TSocketAPI.SetSndBuf(const ASocket: TSocket; const ABufSize: Integer): Integer;
begin
  Result := TSocketAPI.SetSockOpt(ASocket, SOL_SOCKET, SO_SNDBUF, ABufSize, SizeOf(Integer));
end;

class function TSocketAPI.SetSockOpt(const ASocket: TSocket; const ALevel, AOptionName: Integer; const AOptionValue: Pointer; AOptionLen: Integer): Integer;
begin
  Result := Net.Winsock2.setsockopt(ASocket, ALevel, AOptionName, AOptionValue, AOptionLen);
end;

class function TSocketAPI.SetSockOpt(const ASocket: TSocket; const ALevel, AOptionName: Integer; const AOptionValue; AOptionLen: Integer): Integer;
begin
  Result := SetSockOpt(ASocket, ALevel, AOptionName, @AOptionValue, AOptionLen);
end;

class function TSocketAPI.SetSockOpt<T>(const ASocket: TSocket; const ALevel, AOptionName: Integer; const AOptionValue: T): Integer;
begin
  Result := SetSockOpt(ASocket, ALevel, AOptionName, AOptionValue, SizeOf(T));
end;

class function TSocketAPI.SetTcpNoDelay(const ASocket: TSocket; const ANoDelay: Boolean): Integer;
var
  LOptVal: Integer;
begin
  if ANoDelay then
    LOptVal := 1
  else
    LOptVal := 0;

  Result := TSocketAPI.SetSockOpt(ASocket, IPPROTO_TCP, TCP_NODELAY, LOptVal, SizeOf(Integer));
end;

class function TSocketAPI.Writeable(const ASocket: TSocket; const ATimeout: Integer): Integer;
var
  LFDSet: TFDSet;
  LTime_val: TTimeval;
  P: PTimeVal;
begin
  if (ATimeout >= 0) then
  begin
    LTime_val.tv_sec := ATimeout div 1000;
    LTime_val.tv_usec :=  1000 * (ATimeout mod 1000);
    P := @LTime_val;
  end
  else
    P := nil;

  FD_ZERO(LFDSet);
  FD_SET(ASocket, LFDSet);
  Result := Net.Winsock2.select(0, nil, @LFDSet, nil, P);
end;

end.
