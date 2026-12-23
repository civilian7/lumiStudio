{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.Socket.Base;

// 큰 데이터 블록을 작은 블록으로 나누어 전송할지 여부(IOCP에서만 유효)
// 주의: 이 스위치를 켠 상태에서는 동일한 연결에서 한 번의 전송이 끝나기 전에 다른 전송을 시작하지 말 것
//       그렇지 않으면 두 데이터 블록이 작은 블록으로 나뉜 후 서로 섞이게 됨
{.$DEFINE __LITTLE_PIECE__}

{$IF defined(DEBUG) or defined(madExcept)}
  {$DEFINE __DEBUG__}
{$ENDIF}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.TypInfo,
  System.Generics.Collections,

  System.DictionaryExt,

  Net.SocketAPI,
  Net.SendQueue,
  System.TimerQueue,
  System.SyncObjsExt;

const
  // 고유 번호 분류
  // 고유 번호는 총 64비트, 상위 2비트는 분류를 나타내는 데 사용
  UID_RAW        = $0;
  UID_LISTEN     = $1;
  UID_CONNECTION = $2;

  // 최대 고유 번호(1이 62개)
  UID_MASK       = UInt64($3FFFFFFFFFFFFFFF);

  IPv4_ALL   = '0.0.0.0';
  IPv6_ALL   = '::';
  IPv4v6_ALL = '';
  IPv4_LOCAL = '127.0.0.1';
  IPv6_LOCAL = '::1';

type
  /// <summary>소켓 모듈 예외의 기본 클래스.</summary>
  ESocket = class(Exception);

  ISocket = interface;
  IListen = interface;
  IConnection = interface;
  TSocketBase = class;
  TIoEventThread = class;

  /// <summary>
  ///   연결 유형
  /// </summary>
  TConnectType = (
    /// <summary>
    ///   알 수 없음
    /// </summary>
    ctUnknown,
    /// <summary>
    ///   리스닝 Accept로 생성된 연결
    /// </summary>
    ctAccept,
    /// <summary>
    ///   Connect 호출로 생성된 연결
    /// </summary>
    ctConnect);

  /// <summary>
  ///   연결 상태
  /// </summary>
  TConnectStatus = (
    /// <summary>
    ///   알 수 없음
    /// </summary>
    csUnknown,
    /// <summary>
    ///   연결 중
    /// </summary>
    csConnecting,
    /// <summary>
    ///   핸드셰이크 중(SSL)
    /// </summary>
    csHandshaking,
    /// <summary>
    ///   연결됨
    /// </summary>
    csConnected,
    /// <summary>
    ///   연결 끊김
    /// </summary>
    csDisconnected,
    /// <summary>
    ///   닫힘
    /// </summary>
    csClosed);

  /// <summary>PostBytes(직렬화 송신) 결과.</summary>
  TSendResult = (
    srQueued,          // 큐에 적재됨(정상)
    srDroppedOverflow, // 백프레셔 초과 → 메시지 폐기(opDrop* 정책)
    srClosed,          // 백프레셔 초과 → 연결 종료됨(opClose 정책)
    srInvalid);        // 이미 닫힌 연결 등

  /// <summary>송신 큐 백프레셔 초과 시 동작.</summary>
  TSendOverflowPolicy = (
    opClose,        // 연결 종료(느린 소비자 격리 — 채팅 기본)
    opDropNewest);  // 새 메시지 폐기(연결 유지, 손실 허용)

  TListenCallback = reference to procedure(const AListen: IListen; const ASuccess: Boolean);
  TConnectionCallback = reference to procedure(const AConnection: IConnection; const ASuccess: Boolean);

  /// <summary>
  ///   기본 데이터 인터페이스
  /// </summary>
  IData = interface
  ['{988404A3-D297-4C6D-9A76-16E50553596E}']
    function GetOwner: TSocketBase;
    /// <summary>소켓 핸들을 반환한다.</summary>
    function GetSocket: TSocket;
    /// <summary>고유 번호(UID)를 반환한다.</summary>
    function GetUID: UInt64;
    /// <summary>로컬 주소를 반환한다. UpdateAddr 호출 후 유효하다.</summary>
    function GetLocalAddr: string;
    /// <summary>로컬 포트를 반환한다. UpdateAddr 호출 후 유효하다.</summary>
    function GetLocalPort: Word;
    /// <summary>닫힘 여부를 반환한다.</summary>
    function GetIsClosed: Boolean;
    /// <summary>사용자 태그 문자열을 반환한다.</summary>
    function GetTag: string;
    /// <summary>사용자 포인터 데이터를 반환한다.</summary>
    function GetUserData: Pointer;
    /// <summary>사용자 객체를 반환한다.</summary>
    function GetUserObject: TObject;
    /// <summary>사용자 인터페이스를 반환한다.</summary>
    function GetUserInterface: IInterface;

    /// <summary>사용자 태그 문자열을 설정한다.</summary>
    procedure SetTag(const AValue: string);
    /// <summary>사용자 포인터 데이터를 설정한다.</summary>
    procedure SetUserData(const AValue: Pointer);
    /// <summary>사용자 객체를 설정한다.</summary>
    procedure SetUserObject(const AValue: TObject);
    /// <summary>사용자 인터페이스를 설정한다.</summary>
    procedure SetUserInterface(const AValue: IInterface);

    /// <summary>
    ///   소켓 주소 정보 갱신
    /// </summary>
    /// <remarks>
    ///   LocalAddr, LocalPort, PeerAddr, PeerPort 는 모두 이 메서드에 의존함
    /// </remarks>
    procedure UpdateAddr;

    /// <summary>
    ///   소켓 닫기
    /// </summary>
    /// <remarks>
    ///   주의: 연결에서는 <b>OnDisconnected 가 Close 안에서 끝난다고 가정하지 않는다.</b> 다른 스레드가
    ///   그 연결의 콜백(OnReceived 등) 안에 있으면 Close 는 소켓만 닫고 곧바로 돌아오며,
    ///   끊김 처리(LogicDisconnected·OnDisconnected)는 그 콜백이 끝난 직후 <b>그 스레드에서</b>
    ///   한 번 실행된다. 콜백 안에서 Synchronize 로 기다리는 동안 메인이 Close 하거나, 두 연결이
    ///   서로의 콜백에서 상대를 닫을 때 교착하지 않기 위해서다.
    /// </remarks>
    procedure Close;

    /// <summary>
    ///   소켓 핸들을 시스템 호출 한 번 동안 빌린다. 닫혔거나 닫히는 중이면 False.
    /// </summary>
    /// <remarks>
    ///   주의: <b>핸들 값으로 직접 시스템 호출(send·recv·shutdown·setsockopt 등)을 하려면
    ///   <c>Socket</c> 을 읽지 말고 이것으로 빌린다.</b> 다른 스레드가 그 사이에 Close 하면
    ///   OS 가 같은 값을 곧바로 새 소켓에 내주므로, 읽어 둔 값으로 한 호출이 남의 연결에 쓰거나
    ///   그 연결을 끊는다. 빌린 동안은 Close 해도 실제 closesocket 이 반납 때로 미뤄진다.
    ///   성공했으면 반드시 <c>ReleaseSocket</c> 으로 돌려준다(try/finally). 빌린 채 오래
    ///   기다리지 않는다 — 그동안 상대는 끊김을 보지 못한다.
    /// </remarks>
    function AcquireSocket(out ASocket: TSocket): Boolean;

    /// <summary>
    ///   <c>AcquireSocket</c> 으로 빌린 핸들을 돌려준다. 닫힌 뒤의 마지막 반납이 소켓을 닫는다.
    /// </summary>
    procedure ReleaseSocket;

    /// <summary>
    ///   디버그 정보
    /// </summary>
    function DebugInfo: string;

    /// <summary>
    ///   소유 객체
    /// </summary>
    property Owner: TSocketBase read GetOwner;

    /// <summary>
    ///   소켓 핸들
    /// </summary>
    property Socket: TSocket read GetSocket;

    /// <summary>
    ///   고유 번호
    /// </summary>
    property UID: UInt64 read GetUID;

    /// <summary>
    ///   로컬 IP 주소
    /// </summary>
    property LocalAddr: string read GetLocalAddr;

    /// <summary>
    ///   로컬 포트
    /// </summary>
    property LocalPort: Word read GetLocalPort;

    /// <summary>
    ///   닫힘 여부
    /// </summary>
    property IsClosed: Boolean read GetIsClosed;

    /// <summary>
    ///   연결 태그
    /// </summary>
    property Tag: string read GetTag write SetTag;

    /// <summary>
    ///   사용자 데이터(사용자 정의 데이터 구조를 저장하는 데 사용 가능)
    /// </summary>
    property UserData: Pointer read GetUserData write SetUserData;

    /// <summary>
    ///   사용자 데이터(사용자 정의 데이터 구조를 저장하는 데 사용 가능)
    /// </summary>
    property UserObject: TObject read GetUserObject write SetUserObject;

    /// <summary>
    ///   사용자 데이터(사용자 정의 데이터 구조를 저장하는 데 사용 가능)
    /// </summary>
    property UserInterface: IInterface read GetUserInterface write SetUserInterface;
  end;
  TDatas = TDictionary<UInt64, IData>;

  /// <summary>
  ///   리스닝 인터페이스
  /// </summary>
  IListen = interface(IData)
  ['{4008919E-8F16-4BBD-A68D-2FD1DE630702}']
    /// <summary>주소 체계(PF_xxx)를 반환한다.</summary>
    function GetFamily: Integer;
    /// <summary>소켓 타입(SOCK_xxx)을 반환한다.</summary>
    function GetSockType: Integer;
    /// <summary>프로토콜(IPPROTO_xxx)을 반환한다.</summary>
    function GetProtocol: Integer;

    /// <summary>
    ///   PF_xxx
    /// </summary>
    property Family: Integer read GetFamily;

    /// <summary>
    ///   SOCK_xxx
    /// </summary>
    property SockType: Integer read GetSockType;

    /// <summary>
    ///   IPPROTO_xxx
    /// </summary>
    property Protocol: Integer read GetProtocol;
  end;
  TListens = IMap<UInt64, IListen>;

  /// <summary>
  ///   연결 인터페이스
  /// </summary>
  IConnection = interface(IData)
  ['{13C2A39E-C918-49B9-BBD3-A99110F94D1B}']
    /// <summary>상대 주소를 반환한다. UpdateAddr 호출 후 유효하다.</summary>
    function GetPeerAddr: string;
    /// <summary>상대 포트를 반환한다. UpdateAddr 호출 후 유효하다.</summary>
    function GetPeerPort: Word;
    /// <summary>연결 유형(Accept 또는 Connect)을 반환한다.</summary>
    function GetConnectType: TConnectType;
    /// <summary>연결 상태를 반환한다.</summary>
    function GetConnectStatus: TConnectStatus;

    /// <summary>연결 상태를 설정한다.</summary>
    procedure SetConnectStatus(const AValue: TConnectStatus);

    /// <summary>AName 에 해당하는 사용자 정의 값을 반환한다.</summary>
    function GetValue(const AName: string): string;
    /// <summary>AName 에 사용자 정의 값을 설정한다.</summary>
    procedure SetValue(const AName, AValue: string);
    /// <summary>AName 에 사용자 정의 값이 있는지 반환한다.</summary>
    function HasValue(const AName: string): Boolean;
    /// <summary>AName 에 해당하는 사용자 정의 값을 삭제한다.</summary>
    procedure RemoveValue(const AName: string);
    /// <summary>모든 사용자 정의 값을 삭제한다.</summary>
    procedure ClearValues;

    /// <summary>연결 생성 시각을 반환한다.</summary>
    function GetCreateTime: TDateTime;
    /// <summary>마지막 수신 시각을 반환한다.</summary>
    function GetLastReceivedTime: TDateTime;
    /// <summary>마지막 송신 시각을 반환한다.</summary>
    function GetLastSentTime: TDateTime;
    /// <summary>사용자 ID 를 반환한다.</summary>
    function GetUserID: string;
    /// <summary>사용자 ID 를 설정한다.</summary>
    procedure SetUserID(const AValue: string);
    /// <summary>누적 수신 바이트 수를 반환한다.</summary>
    function GetBytesReceived: Int64;
    /// <summary>누적 송신 바이트 수를 반환한다.</summary>
    function GetBytesSent: Int64;
    /// <summary>요청 횟수를 반환한다.</summary>
    function GetRequestCount: Int64;
    /// <summary>응답 횟수를 반환한다.</summary>
    function GetResponseCount: Int64;
    /// <summary>요청 횟수를 1 증가시킨다.</summary>
    procedure IncRequestCount;
    /// <summary>응답 횟수를 1 증가시킨다.</summary>
    procedure IncResponseCount;
    /// <summary>인증(로그인) 완료 여부를 반환한다.</summary>
    function GetAuthenticated: Boolean;
    /// <summary>인증(로그인) 완료 여부를 설정한다.</summary>
    procedure SetAuthenticated(const AValue: Boolean);
    /// <summary>초당 송신 제한(바이트)을 반환한다.</summary>
    function GetSendRateLimit: Int64;
    /// <summary>초당 송신 제한(바이트)을 설정한다. 음수는 0 으로 보정되며 토큰 버킷은 즉시 다시 채워진다.</summary>
    procedure SetSendRateLimit(const AValue: Int64);

    /// <summary>
    ///   우아한 종료
    /// </summary>
    procedure Disconnect;

    /// <summary>
    ///   연결별 사용자 정의 값(이름→문자열, 스레드 안전, 지연 생성). 미들웨어/핸들러가
    ///   연결 수명 동안 상태를 보관하는 데 사용. UserData/UserObject/UserInterface 가
    ///   단일 슬롯인 것과 달리 이름 기반 다중 값.
    /// </summary>
    property Values[const AName: string]: string read GetValue write SetValue;

    /// <summary>연결이 생성(Accept/Connect)된 시각. 불변.</summary>
    property CreateTime: TDateTime read GetCreateTime;

    /// <summary>마지막으로 데이터를 수신한 시각(최종 요청 시각에 근사). 수신 시 자동 갱신.</summary>
    property LastReceivedTime: TDateTime read GetLastReceivedTime;

    /// <summary>마지막으로 데이터를 송신한 시각(최종 응답 시각에 근사). 송신 시 자동 갱신.</summary>
    property LastSentTime: TDateTime read GetLastSentTime;

    /// <summary>이 연결에 결부된 사용자 아이디(인증 후 설정 등). 연결 수명 동안 보관.</summary>
    property UserID: string read GetUserID write SetUserID;

    /// <summary>누적 수신 바이트 수. 수신 시 자동 집계(소켓 레벨, 정확).</summary>
    property BytesReceived: Int64 read GetBytesReceived;

    /// <summary>누적 송신 바이트 수. 송신 시 자동 집계(소켓 레벨, 정확).</summary>
    property BytesSent: Int64 read GetBytesSent;

    /// <summary>처리한 요청 수. 프로토콜 서버가 요청 완성 시점에 IncRequestCount 로 집계.</summary>
    property RequestCount: Int64 read GetRequestCount;

    /// <summary>보낸 응답 수. 프로토콜 서버가 응답 송신 시점에 IncResponseCount 로 집계.</summary>
    property ResponseCount: Int64 read GetResponseCount;

    /// <summary>인증(로그인) 완료 여부. 인증 핸들러가 True 로 설정. 서버의 인증 타임아웃 판정에 사용.</summary>
    property Authenticated: Boolean read GetAuthenticated write SetAuthenticated;

    /// <summary>송신 대역폭 상한(bytes/sec). 0=무제한(기본). 토큰버킷으로 SendBytes/PostBytes 전송을
    ///   비차단 페이싱(IO 스레드를 막지 않고 TTimerQueue 로 지연). 1초 버스트 허용.</summary>
    property SendRateLimit: Int64 read GetSendRateLimit write SetSendRateLimit;

    /// <summary>
    ///   메모리 블록 데이터 전송
    /// </summary>
    /// <param name="ABuffer">
    ///   메모리 블록 포인터
    /// </param>
    /// <param name="ACount">
    ///   데이터 크기
    /// </param>
    /// <param name="ACallback">
    ///   모든 데이터 전송 완료 또는 오류 발생 시 호출되는 콜백 함수
    /// </param>
    procedure SendBuf(const ABuffer: Pointer; const ACount: Integer;
      const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   무형식 데이터 전송
    /// </summary>
    /// <param name="ABuffer">
    ///   무형식 데이터
    /// </param>
    /// <param name="ACount">
    ///   데이터 크기
    /// </param>
    /// <param name="ACallback">
    ///   모든 데이터 전송 완료 또는 오류 발생 시 호출되는 콜백 함수
    /// </param>
    procedure SendBuf(const ABuffer; const ACount: Integer;
      const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   바이트 데이터 전송
    /// </summary>
    /// <param name="ABytes">
    ///   바이트 데이터
    /// </param>
    /// <param name="AOffset">
    ///   오프셋
    /// </param>
    /// <param name="ACount">
    ///   데이터 크기
    /// </param>
    /// <param name="ACallback">
    ///   모든 데이터 전송 완료 또는 오류 발생 시 호출되는 콜백 함수
    /// </param>
    procedure SendBytes(const ABytes: TBytes; const AOffset, ACount: Integer;
      const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   바이트 데이터 전송
    /// </summary>
    /// <param name="ABytes">
    ///   바이트 데이터
    /// </param>
    /// <param name="ACallback">
    ///   모든 데이터 전송 완료 또는 오류 발생 시 호출되는 콜백 함수
    /// </param>
    procedure SendBytes(const ABytes: TBytes;
      const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   데이터 스트림 전송(비교적 큰 데이터 전송에 사용)
    /// </summary>
    /// <param name="AStream">
    ///   스트림 데이터
    /// </param>
    /// <param name="ACallback">
    ///   모든 데이터 전송 완료 또는 오류 발생 시 호출되는 콜백 함수
    /// </param>
    /// <remarks>
    ///   순수 비동기 전송이므로 전송 과정 동안 AStream 의 유효성을 반드시 보장해야 하며, AStream 의 해제는 콜백 함수 안에서 처리할 것 <br />
    /// </remarks>
    procedure SendStream(const AStream: TStream;
      const ACallback: TConnectionCallback = nil);

    /// <summary>송신 큐에 대기 중인 바이트 수를 반환한다.</summary>
    function GetPendingSendBytes: Int64;
    /// <summary>송신 큐 최대 대기 바이트 수를 반환한다.</summary>
    function GetMaxPendingBytes: Int64;
    /// <summary>송신 큐 최대 대기 바이트 수를 설정한다.</summary>
    procedure SetMaxPendingBytes(const AValue: Int64);
    /// <summary>송신 큐 초과 시 동작 정책을 반환한다.</summary>
    function GetSendOverflowPolicy: TSendOverflowPolicy;
    /// <summary>송신 큐 초과 시 동작 정책을 설정한다.</summary>
    procedure SetSendOverflowPolicy(const AValue: TSendOverflowPolicy);

    /// <summary>
    ///   연결별 송신 큐로 직렬화 전송한다(메시지 단위 FIFO, 연결당 1건만 in-flight).
    ///   동시 다발 송신(NxN 브로드캐스트 등)에서 스트림 교차/WSAENOBUFS 를 방지한다.
    ///   MaxPendingBytes 초과 시 SendOverflowPolicy 에 따라 폐기/종료된다.
    /// </summary>
    /// <param name="ABytes">전송할 바이트(브로드캐스트 시 동일 버퍼를 여러 연결에 넘기면 복사 없이 ref 공유)</param>
    /// <param name="ACallback">이 메시지 전송 완료/실패 콜백</param>
    /// <returns>적재 결과(TSendResult)</returns>
    function PostBytes(const ABytes: TBytes;
      const ACallback: TConnectionCallback = nil): TSendResult;

    /// <summary>아직 소켓으로 빠져나가지 않은(큐+전송중) 송신 바이트 수.</summary>
    property PendingSendBytes: Int64 read GetPendingSendBytes;
    /// <summary>송신 큐 최대 미전송 바이트(백프레셔 임계). 0=무제한(비권장).</summary>
    property MaxPendingBytes: Int64 read GetMaxPendingBytes write SetMaxPendingBytes;
    /// <summary>백프레셔 초과 시 동작(기본 opClose).</summary>
    property SendOverflowPolicy: TSendOverflowPolicy read GetSendOverflowPolicy write SetSendOverflowPolicy;

    /// <summary>
    ///   연결 IP 주소
    /// </summary>
    property PeerAddr: string read GetPeerAddr;

    /// <summary>
    ///   연결 포트
    /// </summary>
    property PeerPort: Word read GetPeerPort;

    /// <summary>
    ///   연결 유형
    /// </summary>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       ctAccept, 리스닝 Accept로 생성된 연결;
    ///     </item>
    ///     <item>
    ///       ctConnect, Connect 호출로 생성된 연결
    ///     </item>
    ///   </list>
    /// </remarks>
    property ConnectType: TConnectType read GetConnectType;

    /// <summary>
    ///   연결 상태
    /// </summary>
    property ConnectStatus: TConnectStatus read GetConnectStatus write SetConnectStatus;
  end;
  TConnections = IMap<UInt64, IConnection>;

  TIoThreadEvent = procedure(const Sender: TObject; const AIoThread: TIoEventThread) of object;
  TListenEvent = procedure(const Sender: TObject; const AListen: IListen) of object;
  TSocketConnectEvent = procedure(const Sender: TObject; const AConnection: IConnection) of object;
  TSocketDataEvent = procedure(const Sender: TObject; const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer) of object;

  /// <summary>
  ///   크로스 플랫폼 Socket 인터페이스
  /// </summary>
  ISocket = interface
  ['{2371CC3F-EB38-4C5D-8FA9-C913B9CD37A0}']
    /// <summary>IO 스레드 수를 반환한다.</summary>
    function GetIoThreads: Integer;
    /// <summary>현재 연결 수를 반환한다.</summary>
    function GetConnectionsCount: Integer;
    /// <summary>현재 리스닝 수를 반환한다.</summary>
    function GetListensCount: Integer;

    /// <summary>IO 스레드 시작 이벤트를 반환한다.</summary>
    function GetOnIoThreadBegin: TIoThreadEvent;
    /// <summary>IO 스레드 종료 이벤트를 반환한다.</summary>
    function GetOnIoThreadEnd: TIoThreadEvent;
    /// <summary>연결 완료 이벤트를 반환한다.</summary>
    function GetOnConnected: TSocketConnectEvent;
    /// <summary>연결 끊김 이벤트를 반환한다.</summary>
    function GetOnDisconnected: TSocketConnectEvent;
    /// <summary>리스닝 시작 이벤트를 반환한다.</summary>
    function GetOnListened: TListenEvent;
    /// <summary>리스닝 종료 이벤트를 반환한다.</summary>
    function GetOnListenEnd: TListenEvent;
    /// <summary>데이터 수신 이벤트를 반환한다.</summary>
    function GetOnReceived: TSocketDataEvent;
    /// <summary>데이터 송신 이벤트를 반환한다.</summary>
    function GetOnSent: TSocketDataEvent;

    /// <summary>IO 스레드 시작 이벤트를 설정한다.</summary>
    procedure SetOnIoThreadBegin(const AValue: TIoThreadEvent);
    /// <summary>IO 스레드 종료 이벤트를 설정한다.</summary>
    procedure SetOnIoThreadEnd(const AValue: TIoThreadEvent);
    /// <summary>연결 완료 이벤트를 설정한다.</summary>
    procedure SetOnConnected(const AValue: TSocketConnectEvent);
    /// <summary>연결 끊김 이벤트를 설정한다.</summary>
    procedure SetOnDisconnected(const AValue: TSocketConnectEvent);
    /// <summary>리스닝 시작 이벤트를 설정한다.</summary>
    procedure SetOnListened(const AValue: TListenEvent);
    /// <summary>리스닝 종료 이벤트를 설정한다.</summary>
    procedure SetOnListenEnd(const AValue: TListenEvent);
    /// <summary>데이터 수신 이벤트를 설정한다.</summary>
    procedure SetOnReceived(const AValue: TSocketDataEvent);
    /// <summary>데이터 송신 이벤트를 설정한다.</summary>
    procedure SetOnSent(const AValue: TSocketDataEvent);

    /// <summary>
    ///   IO 루프 시작
    /// </summary>
    procedure StartLoop;

    /// <summary>
    ///   IO 루프 중지
    /// </summary>
    procedure StopLoop;

    /// <summary>
    ///   IO 이벤트 처리(내부 사용)
    /// </summary>
    function ProcessIoEvent: Boolean;

    /// <summary>
    ///   포트 리스닝
    /// </summary>
    /// <param name="AHost">
    ///   리스닝 주소:
    ///   <list type="bullet">
    ///     <item>
    ///       IPv4와 IPv6 모든 주소를 리스닝하려면 빈 값으로 설정
    ///     </item>
    ///     <item>
    ///       IPv4만 단독으로 리스닝하려면 '0.0.0.0' 으로 설정
    ///     </item>
    ///     <item>
    ///       IPv6만 단독으로 리스닝하려면 '::' 으로 설정
    ///     </item>
    ///     <item>
    ///       IPv4 루프백 주소를 리스닝하려면 '127.0.0.1' 으로 설정
    ///     </item>
    ///     <item>
    ///       IPv6 루프백 주소를 리스닝하려면 '::1' 으로 설정
    ///     </item>
    ///   </list>
    /// </param>
    /// <param name="APort">
    ///   리스닝 포트, 0으로 설정하면 사용 가능한 포트 하나를 임의로 리스닝함
    /// </param>
    /// <param name="ACallback">
    ///   콜백 익명 함수
    /// </param>
    procedure Listen(const AHost: string; const APort: Word;
      const ACallback: TListenCallback); overload;

    /// <summary>
    ///   호스트에 연결
    /// </summary>
    /// <param name="AHost">
    ///   호스트 주소
    /// </param>
    /// <param name="APort">
    ///   호스트 포트
    /// </param>
    /// <param name="ACallback">
    ///   콜백 익명 함수
    /// </param>
    procedure Connect(const AHost: string; const APort: Word;
      const ACallback: TConnectionCallback = nil);

    /// <summary>
    ///   데이터 전송
    /// </summary>
    /// <param name="AConnection">
    ///   연결 객체
    /// </param>
    /// <param name="ABuf">
    ///   데이터 포인터
    /// </param>
    /// <param name="ALen">
    ///   데이터 크기
    /// </param>
    /// <param name="ACallback">
    ///   콜백 익명 함수
    /// </param>
    /// <remarks>
    ///   전송은 비동기이므로 호출자가 전송 완료 전까지 데이터의 유효성을 보장해야 함
    /// </remarks>
    procedure Send(const AConnection: IConnection; const ABuf: Pointer;
      const ALen: Integer; const ACallback: TConnectionCallback = nil);

    /// <summary>
    ///   모든 연결 닫기
    /// </summary>
    /// <remarks>
    ///   전송 중인 데이터는 손실됨
    /// </remarks>
    procedure CloseAllConnections;

    /// <summary>
    ///   모든 리스닝 닫기
    /// </summary>
    procedure CloseAllListens;

    /// <summary>
    ///   모든 리스닝 및 연결 닫기
    /// </summary>
    procedure CloseAll;

    /// <summary>
    ///   모든 연결 끊기
    /// </summary>
    /// <remarks>
    ///   전송 중인 데이터는 전달됨
    /// </remarks>
    procedure DisconnectAll;

    /// <summary>밖에서 accept 로 받은 소켓을 넘겨받아, 리스너가 수락한 연결과 똑같이 처리한다.</summary>
    /// <remarks>
    ///   부르는 순간부터 소켓은 라이브러리 것이다 — 멈춘 뒤이거나 MaxConnections 를 넘거나 실패하면 라이브러리가 닫는다.
    ///   어느 스레드에서나 부를 수 있고 기다리지 않는다(연결 이벤트는 IO 스레드에서 온다). Listen 은 필요 없다.
    ///   주의: 이미 다른 완료 포트에 묶였거나 WSA_FLAG_OVERLAPPED 없이 만든 소켓은 쓸 수 없다.
    /// </remarks>
    procedure Adopt(const ASocket: TSocket);

    /// <summary>현재 연결 목록의 스냅샷을 반환한다.</summary>
    function GetConnections: TArray<IConnection>;
    /// <summary>현재 리스닝 목록의 스냅샷을 반환한다.</summary>
    function GetListens: TArray<IListen>;

    /// <summary>
    ///   현재 모든 연결의 스레드 안전 스냅샷
    /// </summary>
    property Connections: TArray<IConnection> read GetConnections;

    /// <summary>
    ///   현재 모든 리스닝의 스레드 안전 스냅샷
    /// </summary>
    property Listens: TArray<IListen> read GetListens;

    /// <summary>
    ///   IO 스레드 수
    /// </summary>
    property IoThreads: Integer read GetIoThreads;

    /// <summary>
    ///   연결 수
    /// </summary>
    property ConnectionsCount: Integer read GetConnectionsCount;

    /// <summary>
    ///   리스닝 수
    /// </summary>
    property ListensCount: Integer read GetListensCount;

    /// <summary>
    ///   IO 스레드 시작 이벤트
    /// </summary>
    property OnIoThreadBegin: TIoThreadEvent read GetOnIoThreadBegin write SetOnIoThreadBegin;

    /// <summary>
    ///   IO 스레드 종료 이벤트
    /// </summary>
    property OnIoThreadEnd: TIoThreadEvent read GetOnIoThreadEnd write SetOnIoThreadEnd;

    /// <summary>
    ///   리스닝 성공 이벤트
    /// </summary>
    property OnListened: TListenEvent read GetOnListened write SetOnListened;

    /// <summary>
    ///   리스닝 종료 이벤트
    /// </summary>
    property OnListenEnd: TListenEvent read GetOnListenEnd write SetOnListenEnd;

    /// <summary>
    ///   연결 성공 이벤트
    /// </summary>
    property OnConnected: TSocketConnectEvent read GetOnConnected write SetOnConnected;

    /// <summary>
    ///   연결 끊김 이벤트
    /// </summary>
    property OnDisconnected: TSocketConnectEvent read GetOnDisconnected write SetOnDisconnected;

    /// <summary>
    ///   데이터 수신 이벤트
    /// </summary>
    property OnReceived: TSocketDataEvent read GetOnReceived write SetOnReceived;

    /// <summary>
    ///   데이터 송신 이벤트
    /// </summary>
    property OnSent: TSocketDataEvent read GetOnSent write SetOnSent;
  end;

  /// <summary>소켓 객체의 공통 기반 클래스. 주소, UID, 사용자 데이터를 가진다.</summary>
  TData = class abstract(TInterfacedObject, IData)
  private
    // FPC 에서는 32비트 프로그램의 AtomicIncrement 가 32비트 정수만 지원함
    class var FUIDSeq: UInt64;   // 전역 UID 카운터(인스턴스 FUID 와 구분)
  private
    FOwner: TSocketBase;
    FSocket: TSocket;
    FUID: UInt64;
    FLocalAddr: string;
    FLocalPort: Word;
    FTag: string;
    FUserData: Pointer;
    FUserObject: TObject;
    FUserInterface: IInterface;
    FLock: ILockable;
    FLockDepth: Integer;       // FLock 재진입 깊이. 보유 스레드만 바꾼다
    FPendingClose: Integer;    // 락을 못 잡은 Close 가 남긴 끊김 처리 요청(1), 원자적
    // 핸들 사용 상태(원자적): 비트0 = 닫는 중, 나머지 = 참조 수 × SOCKET_REF.
    // 열려 있는 동안은 객체 자신의 참조 하나를 늘 쥐고 있다.
    FSocketUse: Integer;
    /// <summary>참조가 0 이 된 닫힌 핸들을 실제로 닫는다. 정확히 한 번만 불린다.</summary>
    procedure _FinalCloseSocket;
  protected const
    SOCKET_CLOSING = 1;
    SOCKET_REF     = 2;
  protected
    /// <summary>
    ///   핸들을 닫힘으로 표시하고 객체 자신의 참조를 놓는다. 빌려 쓰는 스레드가 없으면 곧바로,
    ///   있으면 마지막 반납 때 <c>InternalClose</c> 가 돈다. 처음 부른 쪽만 True.
    /// </summary>
    /// <remarks>
    ///   주의: <b>핸들 재사용 경합을 막는 자리다.</b> closesocket 을 곧바로 부르면 Windows 가 같은 핸들
    ///   값을 곧 다른 소켓(새로 수락한 연결, 같은 프로세스의 클라이언트)에 내준다. 그때 다른 스레드가
    ///   상태를 확인한 뒤 읽어 둔 값으로 WSASend·recv·shutdown 을 부르면 <b>남의 연결</b>에 쓰거나
    ///   그것을 끊는다 — 값을 지우는 것만으로는 이미 값을 읽어 간 스레드를 막지 못한다.
    ///   그래서 SafeHandle 처럼 시스템 호출 동안만 참조를 세고, 마지막 참조가 놓일 때 닫는다.
    ///   연결 소멸자까지 미루는 방식은 고르지 않았다 — 사용자가 닫힌 연결의 참조를 쥐고 있는 한
    ///   소켓이 열린 채 남아 상대가 끊김을 보지 못하고, 핸들도 그만큼 묶인다. 빌리는 구간은 논블로킹
    ///   호출 하나라 이 방식은 Close 직후 몇 마이크로초 안에 닫는다. 대기 중이던 겹친 IO 는
    ///   closesocket 이 취소하므로(ERROR_OPERATION_ABORTED 로 완료) 연결이 그 IO 에 붙들리지 않는다.
    ///   상대가 FIN 을 보는지 RST 를 보는지는 InternalClose 가 정한다(TConnectionBase.InternalClose 참조).
    /// </remarks>
    function _CloseSocketHandle: Boolean;
    /// <summary>실제 closesocket. 시험이 닫힘 횟수를 세려고 재정의할 수 있다.</summary>
    procedure InternalClose; virtual;
  protected
    procedure _Lock; inline;
    /// <summary>락을 기다리지 않고 잡는다. 잡았으면 반드시 <c>_Unlock</c> 으로 푼다.</summary>
    function  _TryLock: Boolean;
    /// <summary>락을 푼다. 완전히 풀렸고 미뤄 둔 끊김 처리가 있으면 이어서 실행한다.</summary>
    procedure _Unlock;
    /// <summary>미뤄 둔 끊김 처리를 실행한다(락을 잡을 수 있을 때만). 기본은 아무것도 하지 않는다.</summary>
    procedure ProcessPendingClose; virtual;
  protected
    function GetOwner: TSocketBase;
    function GetUIDTag: Byte; virtual;
    function GetUID: UInt64;
    function GetSocket: TSocket;
    function GetLocalAddr: string;
    function GetLocalPort: Word;
    function GetIsClosed: Boolean; virtual; abstract;
    function GetTag: string;
    function GetUserData: Pointer;
    function GetUserObject: TObject;
    function GetUserInterface: IInterface;

    procedure SetTag(const AValue: string);
    procedure SetUserData(const AValue: Pointer);
    procedure SetUserObject(const AValue: TObject);
    procedure SetUserInterface(const AValue: IInterface);
  public
    constructor Create(const AOwner: TSocketBase;
      const ASocket: TSocket); virtual;
    destructor Destroy; override;

    /// <summary>소켓 주소 정보(LocalAddr, LocalPort 등)를 갱신한다.</summary>
    procedure UpdateAddr; virtual;
    /// <summary>소켓을 닫는다. 파생 클래스에서 구현한다.</summary>
    procedure Close; virtual; abstract;
    /// <summary>소켓 핸들을 시스템 호출 한 번 동안 빌린다(IData.AcquireSocket 참조).</summary>
    function AcquireSocket(out ASocket: TSocket): Boolean;
    /// <summary>빌린 핸들을 돌려준다. 닫힌 뒤의 마지막 반납이 소켓을 닫는다.</summary>
    procedure ReleaseSocket;

    /// <summary>디버그용 상태 문자열을 반환한다.</summary>
    function DebugInfo: string; virtual; abstract;

    /// <summary>소유 서버 객체.</summary>
    property Owner: TSocketBase read GetOwner;
    /// <summary>소켓 핸들.</summary>
    property Socket: TSocket read GetSocket;
    /// <summary>고유 번호(UID).</summary>
    property UID: UInt64 read GetUID;
    /// <summary>로컬 주소. UpdateAddr 호출 후 유효하다.</summary>
    property LocalAddr: string read GetLocalAddr;
    /// <summary>로컬 포트. UpdateAddr 호출 후 유효하다.</summary>
    property LocalPort: Word read GetLocalPort;
    /// <summary>닫힘 여부.</summary>
    property IsClosed: Boolean read GetIsClosed;
    /// <summary>사용자 태그 문자열.</summary>
    property Tag: string read GetTag write SetTag;
    /// <summary>사용자 포인터 데이터.</summary>
    property UserData: Pointer read GetUserData write SetUserData;
    /// <summary>사용자 객체.</summary>
    property UserObject: TObject read GetUserObject write SetUserObject;
    /// <summary>사용자 인터페이스.</summary>
    property UserInterface: IInterface read GetUserInterface write SetUserInterface;
  end;

  /// <summary>리스닝 소켓의 기본 구현.</summary>
  TListenBase = class(TData, IListen)
  private
    FFamily: Integer;
    FSockType: Integer;
    FProtocol: Integer;
    FClosed: Integer;
  protected
    function GetUIDTag: Byte; override;
    function GetFamily: Integer;
    function GetSockType: Integer;
    function GetProtocol: Integer;
    function GetIsClosed: Boolean; override;
  public
    constructor Create(const AOwner: TSocketBase; const AListenSocket: TSocket;
      const AFamily, ASockType, AProtocol: Integer); reintroduce; virtual;

    /// <summary>리스닝 소켓을 닫는다.</summary>
    procedure Close; override;
    /// <summary>리스닝 소켓의 디버그용 상태 문자열을 반환한다.</summary>
    function DebugInfo: string; override;
  end;

  /// <summary>연결 소켓의 기본 구현.</summary>
  TConnectionBase = class(TData, IConnection)
  public const
    SND_BUF_SIZE = 32768;
  private
    FPeerAddr: string;
    FPeerPort: Word;
    FConnectType: TConnectType;
    FConnectStatus: Integer;
    FConnectCb: TConnectionCallback;
    FConnectHost: string;
    FConnectPort: Word;
    FValues: TDictionary<string, string>;
    FValuesLock: ILockable;
    FHeartbeatAwaiting: Integer;   // 하트비트 ping 후 응답 대기(1)/아님(0), 원자적
    FAuthenticated: Integer;       // 인증(로그인) 완료(1)/미완료(0), 원자적
    FSendShutdown: Integer;        // ShutdownSend 로 FIN 을 이미 보냈는가(1), 원자적
    FCreateTime: TDateTime;        // 연결 생성 시각(불변)
    FLastReceivedTime: TDateTime;  // 마지막 수신 시각(_Lock 안에서 갱신, 8B 원자적 read)
    FLastSentTime: TDateTime;      // 마지막 송신 시각(동상)
    // 핫패스 성능: Now=GetLocalTime+timezone(syscall) 회피용 tick 캐시. IOCP 콜백마다 갱신.
    // MarkReceived/MarkSent 는 tick 만 갱신(락-free), FLast*Time 은 가끔 sweep(하트비트 timer)에서만.
    FLastReceivedTick: Int64;
    FLastSentTick: Int64;
    FCreateTick: Int64;            // 연결 생성 tick(불변)
    FUserID: string;               // 사용자 아이디(FValuesLock 보호)
    FBytesReceived: Int64;         // 누적 수신 바이트(AtomicIncrement)
    FBytesSent: Int64;             // 누적 송신 바이트(AtomicIncrement)
    FRequestCount: Int64;          // 처리한 요청 수(프로토콜이 IncRequestCount)
    FResponseCount: Int64;         // 보낸 응답 수(프로토콜이 IncResponseCount)
    FSendQueue: TSendQueue;      // 연결별 송신 직렬화 큐(PostBytes 전용, 지연 생성)
    FSendQueueLock: ILockable;   // FSendQueue 지연 생성 보호
    FPendingSendBytes: Int64;      // 큐+전송중 미전송 바이트(AtomicIncrement/Decrement)
    FMaxPendingBytes: Int64;       // 백프레셔 임계(0=무제한)
    FSendOverflowPolicy: TSendOverflowPolicy;
    FSendRateLimit: Int64;         // 송신 대역폭 상한(bytes/sec, 0=무제한)
    FSendTokens: Double;           // 토큰버킷 잔여 토큰(바이트), FThrottleLock 보호
    FSendThrottleTick: Int64;      // 마지막 토큰 보충 tick(ms)
    FThrottleLock: ILockable;    // 토큰버킷 보호(지연 생성)
    function _SendQueue: TSendQueue;   // 지연 생성 접근자
    /// <summary>토큰버킷에서 ABytes 만큼 소비하고, 지금 보낼 수 있으면 0, 아니면 필요한 지연(ms) 반환.</summary>
    function _AcquireSendTokens(const ABytes: Integer): Cardinal;
    /// <summary>Close 의 뒷부분: 핸들을 닫힘으로 넘긴 뒤 끊김 처리를 건다.</summary>
    procedure _CloseHandle;
  protected
    function GetUIDTag: Byte; override;
    function GetPeerAddr: string;
    function GetPeerPort: Word;
    function GetConnectType: TConnectType;
    function GetConnectStatus: TConnectStatus;
    function GetIsClosed: Boolean; override;

    function GetValue(const AName: string): string;
    procedure SetValue(const AName, AValue: string);
    function HasValue(const AName: string): Boolean;
    procedure RemoveValue(const AName: string);
    procedure ClearValues;

    function GetCreateTime: TDateTime;
    function GetLastReceivedTime: TDateTime;
    function GetLastSentTime: TDateTime;
    function GetUserID: string;
    procedure SetUserID(const AValue: string);
    function GetBytesReceived: Int64;
    function GetBytesSent: Int64;
    function GetRequestCount: Int64;
    function GetResponseCount: Int64;
    procedure IncRequestCount;
    procedure IncResponseCount;
    function GetAuthenticated: Boolean;
    procedure SetAuthenticated(const AValue: Boolean);
    function GetSendRateLimit: Int64;
    procedure SetSendRateLimit(const AValue: Int64);

    /// <summary>수신/송신 시각과 누적 바이트를 갱신한다(TriggerReceived/TriggerSent 가 _Lock 안에서 호출).</summary>
    procedure MarkReceived(const ALen: Integer); inline;
    procedure MarkSent(const ALen: Integer); inline;

    /// <summary>상태를 바꾸고 이전 상태를 돌려준다. 이미 csClosed 면 바꾸지 않고 csClosed 를 돌려준다.</summary>
    function _SetConnectStatus(const AStatus: TConnectStatus): TConnectStatus;
    procedure SetConnectStatus(const AValue: TConnectStatus);

    procedure ProcessPendingClose; override;
    /// <summary>FIN 을 먼저 보내고 소켓을 닫는다.</summary>
    /// <remarks>
    ///   주의: <b>shutdown(SD_SEND) 없이 closesocket 하면 상대는 FIN 이 아니라 RST 를 받는다.</b>
    ///   IOCP 연결에는 늘 0바이트 WSARecv 가 걸려 있는데, 그것을 안은 채 닫으면 Winsock 이 연결을
    ///   중단(abortive)으로 끝낸다. RST 를 받은 상대는 <b>이미 받아 두고 아직 읽지 않은 바이트까지</b>
    ///   잃는다(루프백 실측: 100KB 를 보내고 완료 콜백에서 Close 하면 매번 WSAECONNRESET).
    ///   보내고 닫는 응답(TLS close_notify 뒤의 Close, Connection: close 응답)이 끝부분을 잃던 원인이다.
    ///   주의: 아직 완료되지 않은 송신은 기다리지 않는다 — Close 는 「전송 중인 데이터는 버린다」는
    ///   즉시 종료다. 기다리면 읽지 않는 상대가 소켓을 무한정 붙들 수 있다. 다 보내고 끊으려면
    ///   송신 완료 콜백에서 Close 하거나 Disconnect·ShutdownSend 를 쓴다.
    /// </remarks>
    procedure InternalClose; override;
    procedure DirectSend(const ABuffer: Pointer; const ACount: Integer;
      const ACallback: TConnectionCallback = nil); virtual;
  public
    constructor Create(const AOwner: TSocketBase; const AClientSocket: TSocket;
      const AConnectType: TConnectType;
      const AConnectedCb: TConnectionCallback); reintroduce; virtual;
    destructor Destroy; override;

    /// <summary>연결의 로컬, 상대 주소 정보를 갱신한다.</summary>
    procedure UpdateAddr; override;
    /// <summary>연결을 즉시 닫는다.</summary>
    procedure Close; override;
    /// <summary>OnConnected 발화 전(=ACL 거부/MaxConnections/인증 타임아웃 등) 콜백 발화 없이
    ///   조용히 닫는다. OnConnected ↔ OnDisconnected 짝맞춤 보장.</summary>
    procedure CloseSilently;
    /// <summary>우아하게 연결을 끊는다. 전송 중인 데이터는 전달된다.</summary>
    procedure Disconnect; virtual;

    /// <summary>송신 방향만 반(half) 종료한다 — FIN 을 보내고 <b>수신은 열어 둔다</b>.</summary>
    /// <remarks>
    ///   주의: <b><c>Disconnect</c>(SD_BOTH)가 응답을 잘라먹는 자리를 대신한다.</b>
    ///   수신 반쪽까지 닫으면, 상대가 보낸 바이트가 <b>아직 읽히지 않은 채</b> 남아
    ///   있을 때 Winsock 이 정상 종료 대신 <b>RST</b> 를 보내고 — <b>이미 보낸 응답까지
    ///   버린다</b>(규정된 동작).
    ///   주의: SD_BOTH 로 헤더 상한을 넘긴 2MB 요청을 거절하면 24회 중 <b>10회는
    ///     오류 본문이, 2회는 응답 전체가</b> 사라지고 <b>10/10
    ///     <c>WSAECONNRESET</c></b> 이 난다. 거절 사유가 절반은 상대에게 닿지 않는다.
    ///   주의: <b>연결 상태를 바꾸지 않는다.</b> 상대가 남은 응답을 다 읽고 닫으면 우리 수신이
    ///     0 을 받아 <b>평소의 종료 경로</b>가 그대로 돈다.
    ///   주의: <b>그래서 회수 장치가 반드시 함께 있어야 한다.</b> 상대가 끝내 닫지 않으면
    ///     이 연결은 영원히 남는다 — 그 자체가 소켓 고갈 통로다. HTTP 서버는
    ///     <c>ResponseLingerMs</c> 를 두고 sweep 에서 강제 회수한다.
    ///   주의: <b>가드·데드라인 경로에는 쓰지 않는다.</b> ACL 거부·연결 수 초과·slowloris 는
    ///     <b>의도적으로</b> 즉시 끊는 것이라, 거기서 우아하게 닫으면 공격자가 소켓을
    ///     붙들 시간을 얻는다.
    /// </remarks>
    procedure ShutdownSend;

    /// <summary>
    ///   Connect 대상 호스트를 전달(클라이언트 연결 한정). TLS 핸드셰이크 시작 전에
    ///   호출되며, SSL 백엔드에서 SNI/인증서 호스트명 검증에 사용. 기본 구현은 무동작.
    /// </summary>
    procedure SetConnectHost(const AHost: string); virtual;

    /// <summary>
    ///   Connect 대상(논리) 포트를 전달(클라이언트 연결 한정). SetConnectHost 와 함께
    ///   핸드셰이크 시작 전에 호출되며, 프록시 CONNECT 터널의 타깃 포트로 사용된다.
    /// </summary>
    procedure SetConnectPort(const APort: Word);

    /// <summary>Connect 대상(논리) 호스트(SetConnectHost 로 전달된 값)</summary>
    property ConnectHost: string read FConnectHost;
    /// <summary>Connect 대상(논리) 포트(SetConnectPort 로 전달된 값)</summary>
    property ConnectPort: Word read FConnectPort;

    /// <summary>포인터 버퍼의 데이터를 송신한다.</summary>
    procedure SendBuf(const ABuffer: Pointer; const ACount: Integer;
      const ACallback: TConnectionCallback = nil); overload;
    /// <summary>임의 타입 변수의 메모리를 송신한다.</summary>
    procedure SendBuf(const ABuffer; const ACount: Integer;
      const ACallback: TConnectionCallback = nil); overload; inline;
    /// <summary>TBytes 의 AOffset 위치부터 ACount 바이트를 송신한다.</summary>
    procedure SendBytes(const ABytes: TBytes; const AOffset, ACount: Integer;
      const ACallback: TConnectionCallback = nil); overload;
    /// <summary>TBytes 전체를 송신한다.</summary>
    procedure SendBytes(const ABytes: TBytes;
      const ACallback: TConnectionCallback = nil); overload; inline;
    /// <summary>스트림 데이터를 송신한다. 전송이 끝날 때까지 스트림을 해제하지 않는다.</summary>
    procedure SendStream(const AStream: TStream;
      const ACallback: TConnectionCallback = nil);

    /// <summary>송신 큐에 대기 중인 바이트 수를 반환한다.</summary>
    function GetPendingSendBytes: Int64;
    /// <summary>송신 큐 최대 대기 바이트 수를 반환한다.</summary>
    function GetMaxPendingBytes: Int64;
    /// <summary>송신 큐 최대 대기 바이트 수를 설정한다.</summary>
    procedure SetMaxPendingBytes(const AValue: Int64);
    /// <summary>송신 큐 초과 시 동작 정책을 반환한다.</summary>
    function GetSendOverflowPolicy: TSendOverflowPolicy;
    /// <summary>송신 큐 초과 시 동작 정책을 설정한다.</summary>
    procedure SetSendOverflowPolicy(const AValue: TSendOverflowPolicy);
    /// <summary>연결별 송신 큐에 메시지를 적재해 직렬화 전송한다. 적재 결과를 반환한다.</summary>
    function PostBytes(const ABytes: TBytes;
      const ACallback: TConnectionCallback = nil): TSendResult;

    // 하트비트 상태(서버 베이스 TServer 가 ghost 판정에 사용. 프로토콜이 pong 수신 시 MarkHeartbeatPong)
    // ghost 판정은 LastReceivedTime 기반이므로 ping 송신 시각(틱)은 보관하지 않고 대기 플래그만 둔다.
    /// <summary>하트비트 pong 응답을 기다리는 중인지 반환한다.</summary>
    function HeartbeatAwaiting: Boolean;
    /// <summary>하트비트 ping 을 보냈음을 표시한다.</summary>
    procedure SetHeartbeatSent;
    /// <summary>하트비트 pong 응답을 받았음을 표시한다.</summary>
    procedure MarkHeartbeatPong;
    /// <summary>연결 생성 시점의 TThread.GetTickCount64 값(ms).</summary>
    function CreateTick: Int64;
    /// <summary>마지막 수신 시점의 TThread.GetTickCount64 값(ms). 아직 받은 것이 없으면 CreateTick.</summary>
    /// <remarks>시각(TDateTime)과 달리 Now 를 부르지 않아, 연결마다 경과 시간을 재는 sweep 에 쓴다.</remarks>
    function LastReceivedTick: Int64;

    /// <summary>연결의 디버그용 상태 문자열을 반환한다.</summary>
    function DebugInfo: string; override;

    /// <summary>상대 주소.</summary>
    property PeerAddr: string read GetPeerAddr;
    /// <summary>상대 포트.</summary>
    property PeerPort: Word read GetPeerPort;
    /// <summary>연결 유형(Accept 또는 Connect).</summary>
    property ConnectType: TConnectType read GetConnectType;
    /// <summary>연결 상태.</summary>
    property ConnectStatus: TConnectStatus read GetConnectStatus write SetConnectStatus;
    /// <summary>이름 기반 사용자 정의 값.</summary>
    property Values[const AName: string]: string read GetValue write SetValue;
    /// <summary>연결 생성 시각.</summary>
    property CreateTime: TDateTime read GetCreateTime;
    /// <summary>마지막 수신 시각.</summary>
    property LastReceivedTime: TDateTime read GetLastReceivedTime;
    /// <summary>마지막 송신 시각.</summary>
    property LastSentTime: TDateTime read GetLastSentTime;
    /// <summary>사용자 ID.</summary>
    property UserID: string read GetUserID write SetUserID;
    /// <summary>누적 수신 바이트 수.</summary>
    property BytesReceived: Int64 read GetBytesReceived;
    /// <summary>누적 송신 바이트 수.</summary>
    property BytesSent: Int64 read GetBytesSent;
    /// <summary>요청 횟수.</summary>
    property RequestCount: Int64 read GetRequestCount;
    /// <summary>응답 횟수.</summary>
    property ResponseCount: Int64 read GetResponseCount;
    /// <summary>인증(로그인) 완료 여부.</summary>
    property Authenticated: Boolean read GetAuthenticated write SetAuthenticated;
    /// <summary>송신 큐에 대기 중인 바이트 수.</summary>
    property PendingSendBytes: Int64 read GetPendingSendBytes;
    /// <summary>송신 큐 최대 대기 바이트 수.</summary>
    property MaxPendingBytes: Int64 read GetMaxPendingBytes write SetMaxPendingBytes;
    /// <summary>송신 큐 초과 시 동작 정책.</summary>
    property SendOverflowPolicy: TSendOverflowPolicy read GetSendOverflowPolicy write SetSendOverflowPolicy;
  end;

  /// <summary>IO 이벤트를 처리하는 스레드.</summary>
  TIoEventThread = class(TThread)
  private
    FOwner: TSocketBase;
  protected
    procedure Execute; override;
  public
    constructor Create(const AOwner: TSocketBase); reintroduce;
  end;

  { TSocketBase }

  /// <summary>소켓 공통 기반 클래스. 연결과 리스닝 목록 및 이벤트를 관리한다.</summary>
  TSocketBase = class abstract(TInterfacedObject, ISocket)
  protected const
    RCV_BUF_SIZE = 32768;
  protected class threadvar
    FRecvBuf: array [0..RCV_BUF_SIZE-1] of Byte;
  protected
    FIoThreads: Integer;

    // 소켓 keepalive 파라미터 설정, 비정상 단선(랜선 분리, 호스트 비정상 정전 등으로 인한 네트워크 이상) 처리에 사용
    function SetKeepAlive(const ASocket: TSocket): Integer;
  private
    FKeepAliveIdle: Integer;
    FKeepAliveInterval: Integer;
    FLogicSentOverridden: Boolean;   // LogicSent 를 파생 클래스가 재정의했는가(생성 시 한 번 판정)
    FConnections: TConnections;
    FListens: TListens;
    FMaxConnections: Integer;   // 동시 연결 상한(서버 accept). 0=무제한

    FOnIoThreadBegin: TIoThreadEvent;
    FOnIoThreadEnd: TIoThreadEvent;
    FOnListened: TListenEvent;
    FOnListenEnd: TListenEvent;
    FOnConnected: TSocketConnectEvent;
    FOnDisconnected: TSocketConnectEvent;
    FOnReceived: TSocketDataEvent;
    FOnSent: TSocketDataEvent;
  protected
    function GetConnectionsCount: Integer;
    function GetListensCount: Integer;

    function GetConnections: TArray<IConnection>;
    function GetListens: TArray<IListen>;

    function GetOnIoThreadBegin: TIoThreadEvent;
    function GetOnIoThreadEnd: TIoThreadEvent;
    function GetOnConnected: TSocketConnectEvent;
    function GetOnDisconnected: TSocketConnectEvent;
    function GetOnListened: TListenEvent;
    function GetOnListenEnd: TListenEvent;
    function GetOnReceived: TSocketDataEvent;
    function GetOnSent: TSocketDataEvent;

    procedure SetOnIoThreadBegin(const AValue: TIoThreadEvent);
    procedure SetOnIoThreadEnd(const AValue: TIoThreadEvent);
    procedure SetOnConnected(const AValue: TSocketConnectEvent);
    procedure SetOnDisconnected(const AValue: TSocketConnectEvent);
    procedure SetOnListened(const AValue: TListenEvent);
    procedure SetOnListenEnd(const AValue: TListenEvent);
    procedure SetOnReceived(const AValue: TSocketDataEvent);
    procedure SetOnSent(const AValue: TSocketDataEvent);
  protected
    function ProcessIoEvent: Boolean; virtual; abstract;
    function GetIoThreads: Integer; virtual;

    // 연결 객체 생성
    function CreateConnection(const AOwner: TSocketBase; const AClientSocket: TSocket;
      const AConnectType: TConnectType; const AConnectCb: TConnectionCallback): IConnection; overload; virtual; abstract;
    function CreateConnection(const AOwner: TSocketBase; const AClientSocket: TSocket;
      const AConnectType: TConnectType): IConnection; overload;

    // 리스닝 객체 생성
    function CreateListen(const AOwner: TSocketBase; const AListenSocket: TSocket;
      const AFamily, ASockType, AProtocol: Integer): IListen; virtual; abstract;

    {$region '물리 이벤트'}
    procedure TriggerListened(const AListen: IListen); virtual;
    procedure TriggerListenEnd(const AListen: IListen); virtual;

    procedure TriggerConnecting(const AConnection: IConnection); virtual;
    procedure TriggerConnected(const AConnection: IConnection); virtual;
    procedure TriggerDisconnected(const AConnection: IConnection); virtual;

    procedure TriggerReceived(const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer); virtual;
    procedure TriggerSent(const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer); virtual;
    {$endregion}

    {$region '논리 이벤트'}
    // 이 가상 메서드들은 파생 클래스에서 사용하기 위한 것임
    // 예를 들어 SSL에서 네트워크 포트로 수신되는 것은 암호화된 데이터로, 완전한
    // 암호화 데이터 패킷 하나를 받기까지 여러 번 수신해야 할 수 있고, 그런 다음에야 데이터를 복호화할 수 있음
    // 즉 네트워크 포트의 여러 번 수신이 한 번의 실제 데이터 수신에 대응될 수 있으므로
    // 아래 인터페이스를 설계했으며, 아래 인터페이스는 실제 데이터가
    // 발생할 때만 트리거됨
    procedure LogicConnected(const AConnection: IConnection); virtual;
    procedure LogicDisconnected(const AConnection: IConnection); virtual;
    procedure LogicReceived(const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer); virtual;
    procedure LogicSent(const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer); virtual;
    {$endregion}

    procedure TriggerIoThreadBegin(const AIoThread: TIoEventThread); virtual;
    procedure TriggerIoThreadEnd(const AIoThread: TIoEventThread); virtual;

    procedure StartLoop; virtual; abstract;
    procedure StopLoop; virtual; abstract;

    procedure Listen(const AHost: string; const APort: Word;
      const ACallback: TListenCallback); overload; virtual; abstract;

    procedure Connect(const AHost: string; const APort: Word;
      const ACallback: TConnectionCallback = nil); virtual; abstract;

    procedure Send(const AConnection: IConnection; const ABuf: Pointer;
      const ALen: Integer; const ACallback: TConnectionCallback = nil); virtual; abstract;

    procedure CloseAllConnections; virtual;
    procedure CloseAllListens; virtual;
    procedure CloseAll; virtual;
    procedure DisconnectAll; virtual;
  public
    constructor Create(const AIoThreads: Integer); virtual;
    destructor Destroy; override;

    /// <summary>생성 완료 후 IO 루프를 시작한다.</summary>
    procedure AfterConstruction; override;
    /// <summary>소멸 전에 IO 루프를 중지한다.</summary>
    procedure BeforeDestruction; override;

    /// <summary>밖에서 accept 로 받은 소켓을 넘겨받아, 리스너가 수락한 연결과 똑같이 처리한다.</summary>
    /// <remarks>
    ///   부르는 순간부터 소켓은 라이브러리 것이다 — 멈춘 뒤이거나 MaxConnections 를 넘거나 실패하면 라이브러리가 닫는다.
    ///   어느 스레드에서나 부를 수 있고 기다리지 않는다(연결 이벤트는 IO 스레드에서 온다). Listen 은 필요 없다.
    ///   주의: 이미 다른 완료 포트에 묶였거나 WSA_FLAG_OVERLAPPED 없이 만든 소켓은 쓸 수 없다.
    /// </remarks>
    procedure Adopt(const ASocket: TSocket); virtual; abstract;

    /// <summary>IO 스레드 수.</summary>
    property IoThreads: Integer read GetIoThreads;
    /// <summary>현재 연결 수.</summary>
    property ConnectionsCount: Integer read GetConnectionsCount;
    /// <summary>동시 연결 상한(서버 accept). 초과 시 신규 연결을 즉시 닫음(accept 폭주 OOM/핸들 고갈 방어).
    ///   0=무제한(기본). accept 슬롯은 유지되므로 연결 수가 내려가면 다시 수락한다.</summary>
    property MaxConnections: Integer read FMaxConnections write FMaxConnections;
    /// <summary>TCP keepalive 첫 탐침까지의 유휴 시간(초, 기본 30). 0 이하면 keepalive 를 켜지 않는다.</summary>
    /// <remarks>
    ///   이후에 Accept·Connect 하는 소켓에만 적용된다. 응답이 없으면 KeepAliveInterval 간격으로
    ///   탐침을 다시 보내고, 10회(KEEPALIVE_COUNT_DEFAULT) 응답이 없으면 끊는다. 횟수를 소켓마다 정하는
    ///   TCP_KEEPCNT 가 없는 Windows 10 1703 이전에서는 OS 기본(Vista 이후 10회)을 따른다.
    ///   주의: 너무 짧게 잡으면 모든 유휴 연결에 탐침이 쏟아지고, 잠깐의 경로 장애에도 연결이 끊긴다.
    /// </remarks>
    property KeepAliveIdle: Integer read FKeepAliveIdle write FKeepAliveIdle;
    /// <summary>TCP keepalive 탐침 재전송 간격(초, 기본 5).</summary>
    property KeepAliveInterval: Integer read FKeepAliveInterval write FKeepAliveInterval;
    /// <summary>현재 리스닝 수.</summary>
    property ListensCount: Integer read GetListensCount;
    /// <summary>현재 모든 연결의 스레드 안전 스냅샷.</summary>
    property Connections: TArray<IConnection> read GetConnections;
    /// <summary>현재 모든 리스닝의 스냅샷.</summary>
    property Listens: TArray<IListen> read GetListens;

    /// <summary>IO 스레드 시작 이벤트.</summary>
    property OnIoThreadBegin: TIoThreadEvent read GetOnIoThreadBegin write SetOnIoThreadBegin;
    /// <summary>IO 스레드 종료 이벤트.</summary>
    property OnIoThreadEnd: TIoThreadEvent read GetOnIoThreadEnd write SetOnIoThreadEnd;
    /// <summary>리스닝 시작 이벤트.</summary>
    property OnListened: TListenEvent read GetOnListened write SetOnListened;
    /// <summary>리스닝 종료 이벤트.</summary>
    property OnListenEnd: TListenEvent read GetOnListenEnd write SetOnListenEnd;
    /// <summary>연결 완료 이벤트.</summary>
    property OnConnected: TSocketConnectEvent read GetOnConnected write SetOnConnected;
    /// <summary>연결 끊김 이벤트.</summary>
    property OnDisconnected: TSocketConnectEvent read GetOnDisconnected write SetOnDisconnected;
    /// <summary>데이터 수신 이벤트.</summary>
    property OnReceived: TSocketDataEvent read GetOnReceived write SetOnReceived;
    /// <summary>데이터 송신 이벤트.</summary>
    property OnSent: TSocketDataEvent read GetOnSent write SetOnSent;
  end;

  TLogger = reference to procedure(const S: string);

  /// <summary>UID 최상위 2비트(종류 태그)를 반환한다.</summary>
  function GetTagByUID(const AUID: UInt64): Byte;

  /// <summary>소켓 모듈 로그 출력 콜백을 설정한다.</summary>
  procedure _SetLogger(const ALogger: TLogger);
  /// <summary>마지막 OS 오류를 로그로 남긴다. ATag 가 비어 있지 않으면 앞에 붙인다.</summary>
  procedure _LogLastOsError(const ATag: string = ''); overload;
  /// <summary>포맷 문자열로 만든 태그와 함께 마지막 OS 오류를 로그로 남긴다.</summary>
  procedure _LogLastOsError(const ATagFmt: string; const ATagArgs: array of const); overload;
  /// <summary>로그 문자열을 출력한다. SocketLogEnabled 가 꺼져 있으면 무시한다.</summary>
  procedure _Log(const S: string); overload;
  /// <summary>포맷 문자열로 만든 로그를 출력한다.</summary>
  procedure _Log(const Fmt: string; const Args: array of const); overload;

var
  SocketLogEnabled: Boolean = {$IFDEF DEBUG}True{$ELSE}False{$ENDIF};

implementation

type
  /// <summary>LogicSent 와 같은 꼴의 메서드 포인터. 재정의 여부를 코드 주소로 가린다.</summary>
  TLogicDataProc = procedure(const AConnection: IConnection; const ABuf: Pointer;
    const ALen: Integer) of object;

var
  _Logger: TLogger = nil;

function GetTagByUID(const AUID: UInt64): Byte;
begin
  // 최상위 2비트 추출
  Result := (AUID shr 62) and $03;
end;

procedure _SetLogger(const ALogger: TLogger);
begin
  _Logger := ALogger;
end;

procedure _Log(const S: string); overload;
begin
  if not SocketLogEnabled then Exit;
  
  if Assigned(_Logger) then
    _Logger(S);
end;

procedure _Log(const Fmt: string; const Args: array of const); overload;
begin
  if SocketLogEnabled then
    _Log(Format(Fmt, Args));
end;

procedure _LogLastOsError(const ATag: string);
var
  LError: Integer;
  LErrMsg: string;
begin
  if not SocketLogEnabled then Exit;

  LError := GetLastError;
  if (ATag <> '') then
    LErrMsg := ATag + ' : '
  else
    LErrMsg := '';
  LErrMsg := LErrMsg + Format('System Error: %0:d(0x%0:.4x), %1:s',
    [LError, SysErrorMessage(LError)]);
  _Log(LErrMsg);
end;

procedure _LogLastOsError(const ATagFmt: string; const ATagArgs: array of const);
begin
  if SocketLogEnabled then
    _LogLastOsError(Format(ATagFmt, ATagArgs));
end;

{ TIoEventThread }

constructor TIoEventThread.Create(const AOwner: TSocketBase);
begin
  inherited Create(True);
  FOwner := AOwner;
  Suspended := False;
end;

procedure TIoEventThread.Execute;
begin
  try
    FOwner.TriggerIoThreadBegin(Self);
    while not Terminated do
    begin
      try
        if not FOwner.ProcessIoEvent then Break;
      except
        // 주의: IO 스레드는 예외로 죽으면 안 되므로 삼키되, 흔적은 남긴다 — SSL 연결 생성
        //   실패처럼 생성자에서 난 예외가 운영 중에 보여야 한다. 조건부 컴파일로 감싸지 않고
        //   _Log 가 SocketLogEnabled 로 거른다.
        on e: Exception do
        begin
          _Log('%s Io 스레드 ID %d, 예외 %s, %s', [
            FOwner.ClassName, Self.ThreadID, e.ClassName, e.Message
          ]);
          if (e.StackTrace <> '') then
            _Log('%s 예외 호출 스택:%s', [
              FOwner.ClassName, e.StackTrace
            ]);
        end;
      end;
    end;
  finally
    FOwner.TriggerIoThreadEnd(Self);
  end;
end;

{ TSocketBase }

procedure TSocketBase.CloseAll;
begin
  CloseAllListens;
  CloseAllConnections;
end;

procedure TSocketBase.CloseAllConnections;
var
  LLConnectionArr: TArray<IConnection>;
  LConnection: IConnection;
begin
  if (FConnections = nil) then Exit;

  LLConnectionArr := FConnections.Values;

  for LConnection in LLConnectionArr do
    LConnection.Close;
end;

procedure TSocketBase.CloseAllListens;
var
  LListenArr: TArray<IListen>;
  LListen: IListen;
begin
  if (FListens = nil) then Exit;

  LListenArr := FListens.Values;

  for LListen in LListenArr do
    LListen.Close;
end;

constructor TSocketBase.Create(const AIoThreads: Integer);
begin
  FIoThreads := AIoThreads;

  // 주의: 기본 메모리 관리자는 스레드끼리 부딪치면 Sleep(1) 로 물러난다 — Windows 에서 그 잠은 약 15ms 라,
  //   IO 스레드 수십 개가 짧은 할당을 쏟아내는 서버는 코어 하나 남짓만 쓰고 나머지 시간을 잔다(부하 시험:
  //   같은 서버가 초당 1만 건 → 9만 건). 소켓을 만드는 순간 켠다 — 프로세스 전체 설정이지만 되돌릴 이유가 없다.
  NeverSleepOnMMThreadContention := True;

  // 스레드 안전 맵(잠금 캡슐화) - 별도 ILockable/카운트 필드 불필요
  FListens := TSafeMap<UInt64, IListen>.New;
  FConnections := TSafeMap<UInt64, IConnection>.New;

  FKeepAliveIdle := KEEPALIVE_IDLE_DEFAULT;
  FKeepAliveInterval := KEEPALIVE_INTERVAL_DEFAULT;

  // 송신 완료마다 연결 락을 잡을지 여기서 한 번 정한다 — 재정의한 LogicSent 도 OnSent 도 없으면
  // 락 아래에서 부를 것이 없다.
  var LLogicSent: TLogicDataProc := LogicSent;
  FLogicSentOverridden := (TMethod(LLogicSent).Code <> @TSocketBase.LogicSent);
end;

function TSocketBase.CreateConnection(const AOwner: TSocketBase;
  const AClientSocket: TSocket;
  const AConnectType: TConnectType): IConnection;
begin
  Result := CreateConnection(AOwner, AClientSocket, AConnectType, nil);
end;

destructor TSocketBase.Destroy;
begin
  // 인터페이스 참조 - 자동 관리
  FConnections := nil;
  FListens := nil;

  inherited;
end;

procedure TSocketBase.DisconnectAll;
var
  LLConnectionArr: TArray<IConnection>;
  LConnection: IConnection;
begin
  if (FConnections = nil) then Exit;

  LLConnectionArr := FConnections.Values;

  for LConnection in LLConnectionArr do
    LConnection.Disconnect;
end;

procedure TSocketBase.AfterConstruction;
begin
  StartLoop;
  inherited AfterConstruction;
end;

procedure TSocketBase.BeforeDestruction;
begin
  StopLoop;
  inherited BeforeDestruction;
end;

function TSocketBase.GetConnections: TArray<IConnection>;
begin
  if (FConnections = nil) then Exit(nil);
  Result := FConnections.Values;
end;

function TSocketBase.GetConnectionsCount: Integer;
begin
  if (FConnections = nil) then Exit(0);
  Result := FConnections.Count;
end;

function TSocketBase.GetIoThreads: Integer;
begin
  if (FIoThreads > 0) then
    Result := FIoThreads
  else
    Result := CPUCount * 2 + 1;
end;

function TSocketBase.GetListens: TArray<IListen>;
begin
  if (FListens = nil) then Exit(nil);
  Result := FListens.Values;
end;

function TSocketBase.GetListensCount: Integer;
begin
  if (FListens = nil) then Exit(0);
  Result := FListens.Count;
end;

function TSocketBase.GetOnConnected: TSocketConnectEvent;
begin
  Result := FOnConnected;
end;

function TSocketBase.GetOnDisconnected: TSocketConnectEvent;
begin
  Result := FOnDisconnected;
end;

function TSocketBase.GetOnIoThreadBegin: TIoThreadEvent;
begin
  Result := FOnIoThreadBegin;
end;

function TSocketBase.GetOnIoThreadEnd: TIoThreadEvent;
begin
  Result := FOnIoThreadEnd;
end;

function TSocketBase.GetOnListened: TListenEvent;
begin
  Result := FOnListened;
end;

function TSocketBase.GetOnListenEnd: TListenEvent;
begin
  Result := FOnListenEnd;
end;

function TSocketBase.GetOnReceived: TSocketDataEvent;
begin
  Result := FOnReceived;
end;

function TSocketBase.GetOnSent: TSocketDataEvent;
begin
  Result := FOnSent;
end;

procedure TSocketBase.LogicConnected(const AConnection: IConnection);
begin

end;

procedure TSocketBase.LogicDisconnected(const AConnection: IConnection);
begin

end;

procedure TSocketBase.LogicReceived(const AConnection: IConnection;
  const ABuf: Pointer; const ALen: Integer);
begin

end;

procedure TSocketBase.LogicSent(const AConnection: IConnection;
  const ABuf: Pointer; const ALen: Integer);
begin

end;

function TSocketBase.SetKeepAlive(const ASocket: TSocket): Integer;
begin
  if (FKeepAliveIdle <= 0) then
  begin
    Exit(0);
  end;

  Result := TSocketAPI.SetKeepAlive(ASocket, FKeepAliveIdle, Max(FKeepAliveInterval, 1), KEEPALIVE_COUNT_DEFAULT);
end;

procedure TSocketBase.SetOnConnected(const AValue: TSocketConnectEvent);
begin
  FOnConnected := AValue;
end;

procedure TSocketBase.SetOnDisconnected(const AValue: TSocketConnectEvent);
begin
  FOnDisconnected := AValue;
end;

procedure TSocketBase.SetOnIoThreadBegin(
  const AValue: TIoThreadEvent);
begin
  FOnIoThreadBegin := AValue;
end;

procedure TSocketBase.SetOnIoThreadEnd(
  const AValue: TIoThreadEvent);
begin
  FOnIoThreadEnd := AValue;
end;

procedure TSocketBase.SetOnListened(const AValue: TListenEvent);
begin
  FOnListened := AValue;
end;

procedure TSocketBase.SetOnListenEnd(const AValue: TListenEvent);
begin
  FOnListenEnd := AValue;
end;

procedure TSocketBase.SetOnReceived(const AValue: TSocketDataEvent);
begin
  FOnReceived := AValue;
end;

procedure TSocketBase.SetOnSent(const AValue: TSocketDataEvent);
begin
  FOnSent := AValue;
end;

procedure TSocketBase.TriggerConnecting(const AConnection: IConnection);
begin
  AConnection.ConnectStatus := csConnecting;

  FConnections.Add(AConnection.UID, AConnection);
end;

procedure TSocketBase.TriggerConnected(const AConnection: IConnection);
var
  LConnObj: TConnectionBase;
  LConnectCb: TConnectionCallback;
begin
  LConnObj := AConnection as TConnectionBase;

  LConnObj._Lock;
  try
    AConnection.UpdateAddr;
    AConnection.ConnectStatus := csConnected;

    LogicConnected(AConnection);

    // 주의: 콜백을 꺼내 필드를 비운 <b>뒤에</b> 부른다 — 콜백이 예외를 내도 필드가 남아 있으면
    //   끊길 때 ProcessPendingClose 가 같은 콜백을 실패(False)로 한 번 더 부른다.
    //   OnConnected 도 콜백의 예외와 상관없이 발화해야 OnDisconnected 와 짝이 맞는다.
    LConnectCb := LConnObj.FConnectCb;
    LConnObj.FConnectCb := nil;
    try
      if Assigned(LConnectCb) then
      begin
        LConnectCb(AConnection, True);
      end;
    finally
      if Assigned(FOnConnected) then
      begin
        FOnConnected(Self, AConnection);
      end;
    end;
  finally
    LConnObj._Unlock;
  end;
end;

procedure TSocketBase.TriggerDisconnected(const AConnection: IConnection);
var
  LConnObj: TConnectionBase;
begin
  LConnObj := AConnection as TConnectionBase;

  LConnObj._Lock;
  try
    AConnection.ConnectStatus := csClosed;

    // 주의: 끊김 처리의 예외는 여기서 삼키고 기록만 한다 — 다시 던지면 그 뒤의 정리(파생 클래스가
    //   inherited 다음에 하는 고리 끊기·TLS 승격 중단, 연결 콜백의 실패 통지)가 건너뛰어진다.
    //   이미 닫힌 연결이라 호출자가 예외로 할 수 있는 일도 없다.
    try
      LogicDisconnected(AConnection);
    except
      on E: Exception do
      begin
        _Log('LogicDisconnected raised %s: %s', [E.ClassName, E.Message]);
      end;
    end;

    if Assigned(FOnDisconnected) then
    begin
      try
        FOnDisconnected(Self, AConnection);
      except
        on E: Exception do
        begin
          _Log('OnDisconnected raised %s: %s', [E.ClassName, E.Message]);
        end;
      end;
    end;
  finally
    LConnObj._Unlock;

    FConnections.Remove(AConnection.UID);
  end;
end;

procedure TSocketBase.TriggerIoThreadBegin(const AIoThread: TIoEventThread);
begin
  if Assigned(FOnIoThreadBegin) then
    FOnIoThreadBegin(Self, AIoThread);
end;

procedure TSocketBase.TriggerIoThreadEnd(const AIoThread: TIoEventThread);
begin
  if Assigned(FOnIoThreadEnd) then
    FOnIoThreadEnd(Self, AIoThread);
end;

procedure TSocketBase.TriggerListened(const AListen: IListen);
begin
  AListen.UpdateAddr;

  FListens.Add(AListen.UID, AListen);

  if Assigned(FOnListened) then
    FOnListened(Self, AListen);
end;

procedure TSocketBase.TriggerListenEnd(const AListen: IListen);
begin
  FListens.Remove(AListen.UID);

  if Assigned(FOnListenEnd) then
    FOnListenEnd(Self, AListen);
end;

procedure TSocketBase.TriggerReceived(const AConnection: IConnection;
  const ABuf: Pointer; const ALen: Integer);
var
  LConnObj: TConnectionBase;
begin
  LConnObj := AConnection as TConnectionBase;

  // _Lock(SCSyncObjs.TSafeObject)은 재진입 가능한 TMonitor 기반이므로,
  // 콜백(예: LogicReceived/FOnReceived) 안에서 같은 연결의 Close 등 재진입이
  // 발생해도 자기 자신과 데드락이 아님(Win64 안전).
  //
  // [교차 연결 데드락 없음] 콜백을 _Lock 보유한 채 실행해도 안전한 이유:
  //   주의: Close 는 이 락을 <b>기다리지 않는다</b>. 기다리면 ①콜백 안에서 Synchronize 로
  //   메인을 기다리는 동안 메인이 같은 연결을 Close 하면 교착하고 ②두 IO 스레드가 각자의
  //   콜백에서 서로의 연결을 Close 하면 A↔B 교착한다.
  //   그래서 TryLock 에 실패하면 깃발만 세우고 돌아오며, 끊김 처리는 이 락의 보유자가
  //   _Unlock 에서 이어받는다(TConnectionBase.Close 참조). 이 콜백 안에서 같은 연결을
  //   Close 해도(재진입) 처리는 이 콜백이 끝난 뒤로 미뤄진다. 그래서 끊김 처리가 이 콜백과
  //   겹치지 않는다는 보장은 그대로다.
  //   연결의 _Lock 은 '오직' 이 소유자의 Trigger*(Received/Sent/Connected/Disconnected)에서만,
  //   해당 1개 연결에 대해 획득된다. 연결의 public 메서드(Send/PostBytes/Close/Disconnect/
  //   Values/PeerAddr 등)는 _Lock 을 잡지 않는다 — 송신은 SendQueue 자체 락+atomic(lock-free),
  //   Values 는 별도 FValuesLock. 따라서 채팅 브로드캐스트처럼 콜백 안에서 다른 연결 B 로 송신해도
  //   B._Lock 을 절대 획득하지 않으므로 A._Lock↔B._Lock 사이클이 형성되지 않는다.
  //   (콜백을 락 밖으로 빼지 말 것 — 수신 vs teardown 경쟁만 새로 생기고 이득 없음.)
  LConnObj._Lock;
  try
    LConnObj.MarkReceived(ALen);   // 최종 수신 시각 + 누적 수신 바이트 자동 갱신(락 안)
    LogicReceived(AConnection, ABuf, ALen);

    if Assigned(FOnReceived) then
      FOnReceived(Self, AConnection, ABuf, ALen);
  finally
    LConnObj._Unlock;
  end;
end;

procedure TSocketBase.TriggerSent(const AConnection: IConnection;
  const ABuf: Pointer; const ALen: Integer);
var
  LConnObj: TConnectionBase;
begin
  LConnObj := AConnection as TConnectionBase;
  LConnObj.MarkSent(ALen);   // 최종 송신 시각 + 누적 송신 바이트 자동 갱신(원자적이라 락 밖)

  // 송신 완료는 매 IO 마다 온다 — 부를 것이 없으면 연결 락을 잡지 않는다.
  if (not FLogicSentOverridden) and (not Assigned(FOnSent)) then
  begin
    Exit;
  end;

  LConnObj._Lock;
  try
    LogicSent(AConnection, ABuf, ALen);

    if Assigned(FOnSent) then
      FOnSent(Self, AConnection, ABuf, ALen);
  finally
    LConnObj._Unlock;
  end;
end;

{ TData }

constructor TData.Create(const AOwner: TSocketBase;
  const ASocket: TSocket);
begin
  // 이론상 62비트 고유 번호는 영원히 다 쓸 수 없으므로
  // 번호 재설정 문제는 고려할 필요가 없음
  FUID :=
    // 상위 2비트 플래그 비트
    (UInt64(GetUIDTag and $03) shl 62) or
    // 하위 62비트 번호 비트
    (UID_MASK and AtomicIncrement(FUIDSeq));

  FOwner := AOwner;
  FSocket := ASocket;
  if (ASocket <> INVALID_SOCKET) then
  begin
    FSocketUse := SOCKET_REF;
  end
  else
  begin
    FSocketUse := SOCKET_CLOSING;
  end;
  FLock := TSafeObject.Create;
end;

destructor TData.Destroy;
begin
  // 닫지 않은 채 놓인 객체의 핸들. 빌린 쪽은 객체 참조를 쥐고 있으므로 여기서는 아무도 빌리고 있지 않다.
  if (FSocket <> INVALID_SOCKET) then
  begin
    FSocketUse := SOCKET_CLOSING;
    _FinalCloseSocket;
  end;

  inherited;
end;

function TData.AcquireSocket(out ASocket: TSocket): Boolean;
var
  LOld: Integer;
begin
  repeat
    LOld := FSocketUse;
    if ((LOld and SOCKET_CLOSING) <> 0) then
    begin
      ASocket := INVALID_SOCKET;
      Exit(False);
    end;
  until (AtomicCmpExchange(FSocketUse, LOld + SOCKET_REF, LOld) = LOld);

  // 닫는 중이 아니면 객체 자신의 참조가 남아 있으므로 핸들은 아직 열려 있다.
  ASocket := FSocket;
  Result := True;
end;

procedure TData.ReleaseSocket;
begin
  if (AtomicIncrement(FSocketUse, -SOCKET_REF) = SOCKET_CLOSING) then
  begin
    _FinalCloseSocket;
  end;
end;

function TData._CloseSocketHandle: Boolean;
var
  LOld, LNew: Integer;
begin
  repeat
    LOld := FSocketUse;
    if ((LOld and SOCKET_CLOSING) <> 0) then
    begin
      Exit(False);
    end;
    LNew := (LOld or SOCKET_CLOSING) - SOCKET_REF;
  until (AtomicCmpExchange(FSocketUse, LNew, LOld) = LOld);

  if (LNew = SOCKET_CLOSING) then
  begin
    _FinalCloseSocket;
  end;
  Result := True;
end;

procedure TData._FinalCloseSocket;
begin
  // 주의: 닫은 즉시 값을 지운다 — Socket 을 읽는 쪽이 닫힌(그새 재사용됐을 수 있는) 값을 보지 않게.
  //   핸들로 호출하는 쪽은 AcquireSocket 을 거치므로 이 값을 쓰지 않는다.
  try
    InternalClose;
  finally
    FSocket := INVALID_SOCKET;
  end;
end;

procedure TData.InternalClose;
begin
  TSocketAPI.CloseSocket(FSocket);
end;

function TData.GetLocalAddr: string;
begin
  Result := FLocalAddr;
end;

function TData.GetLocalPort: Word;
begin
  Result := FLocalPort;
end;

function TData.GetOwner: TSocketBase;
begin
  Result := FOwner;
end;

function TData.GetSocket: TSocket;
begin
  Result := FSocket;
end;

function TData.GetTag: string;
begin
  Result := FTag;
end;

function TData.GetUID: UInt64;
begin
  Result := FUID;
end;

function TData.GetUIDTag: Byte;
begin
  Result := UID_RAW;
end;

function TData.GetUserData: Pointer;
begin
  Result := FUserData;
end;

function TData.GetUserInterface: IInterface;
begin
  Result := FUserInterface;
end;

function TData.GetUserObject: TObject;
begin
  Result := FUserObject;
end;

procedure TData.SetTag(const AValue: string);
begin
  FTag := AValue;
end;

procedure TData.SetUserData(const AValue: Pointer);
begin
  FUserData := AValue;
end;

procedure TData.SetUserInterface(const AValue: IInterface);
begin
  FUserInterface := AValue;
end;

procedure TData.SetUserObject(const AValue: TObject);
begin
  FUserObject := AValue;
end;

procedure TData.UpdateAddr;
var
  LAddr: TRawSockAddrIn;
  LSocket: TSocket;
begin
  {$region '로컬 주소 정보'}
  if not AcquireSocket(LSocket) then
  begin
    Exit;
  end;

  try
    FillChar(LAddr, SizeOf(TRawSockAddrIn), 0);
    LAddr.AddrLen := SizeOf(LAddr.Addr6);
    if (TSocketAPI.GetSockName(LSocket, @LAddr.Addr, LAddr.AddrLen) = 0) then
      TSocketAPI.ExtractAddrInfo(@LAddr.Addr, LAddr.AddrLen,
        FLocalAddr, FLocalPort);
  finally
    ReleaseSocket;
  end;
  {$endregion}
end;

procedure TData.ProcessPendingClose;
begin
end;

procedure TData._Lock;
begin
  FLock.Enter;
  Inc(FLockDepth);
end;

function TData._TryLock: Boolean;
begin
  Result := FLock.TryEnter;
  if Result then
  begin
    Inc(FLockDepth);
  end;
end;

procedure TData._Unlock;
begin
  // 주의: 완전히 풀릴 때만 처리한다 — 재진입 안쪽에서 처리하면 바깥 프레임(LogicReceived 등)이
  //   아직 도는 중에 LogicDisconnected 가 끼어들어, 락이 막아 주던 해제 후 접근이 되살아난다.
  Dec(FLockDepth);
  var LReleased := (FLockDepth = 0);
  FLock.Leave;

  // 일반 읽기로 충분하다: Leave(TMonitor.Exit)의 lock cmpxchg 가 완전 배리어이고, Close 쪽도
  // 깃발을 AtomicExchange 로 세운 뒤 TryEnter 로 락 상태를 읽는다 — 둘 다 놓치는 순서는 없다.
  if LReleased and (FPendingClose <> 0) then
  begin
    ProcessPendingClose;
  end;
end;

{ TListenBase }

constructor TListenBase.Create(const AOwner: TSocketBase;
  const AListenSocket: TSocket; const AFamily, ASockType, AProtocol: Integer);
begin
  inherited Create(AOwner, AListenSocket);

  FFamily := AFamily;
  FSockType := ASockType;
  FProtocol := AProtocol;

  FClosed := 0;
end;

function TListenBase.DebugInfo: string;
begin
  Result := Format('socket=%d, listen=(%s:%d)', [
    Socket,
    LocalAddr, LocalPort
  ]);
end;

procedure TListenBase.Close;
begin
  if (AtomicExchange(FClosed, 1) = 1) then Exit;

  // 주의: TriggerListenEnd 가 FListens 에서 빼며 마지막 참조를 놓을 수 있다. 이 지역 참조가
  //   메서드 끝까지 객체를 살려 두어야 해제된 메모리를 만지지 않는다.
  var LSelf: IListen := Self;

  // AcceptEx 를 거는 중인 스레드가 핸들을 빌리고 있으면 그 반납 때 닫힌다. 걸려 있던 AcceptEx 는
  // closesocket 이 취소한다(_CloseSocketHandle 참조).
  if _CloseSocketHandle then
  begin
    FOwner.TriggerListenEnd(LSelf);
  end;
end;

function TListenBase.GetFamily: Integer;
begin
  Result := FFamily;
end;

function TListenBase.GetIsClosed: Boolean;
begin
  Result := (FClosed = 1);
end;

function TListenBase.GetProtocol: Integer;
begin
  Result := FProtocol;
end;

function TListenBase.GetSockType: Integer;
begin
  Result := FSockType;
end;

function TListenBase.GetUIDTag: Byte;
begin
  Result := UID_LISTEN;
end;

{ TConnectionBase }

constructor TConnectionBase.Create(const AOwner: TSocketBase;
  const AClientSocket: TSocket; const AConnectType: TConnectType;
  const AConnectedCb: TConnectionCallback);
begin
  inherited Create(AOwner, AClientSocket);

  FConnectType := AConnectType;
  FConnectCb := AConnectedCb;
  FValuesLock := TSafeObject.Create;   // FValues 는 첫 사용 시 지연 생성
  FSendQueueLock := TSafeObject.Create; // FSendQueue 는 첫 PostBytes 시 지연 생성
  FSendOverflowPolicy := opClose;         // 백프레셔 기본: 느린 소비자 연결 종료
  FThrottleLock := TSafeObject.Create;  // 송신 토큰버킷 보호
  FSendThrottleTick := Int64(TThread.GetTickCount64);
  FCreateTick := FSendThrottleTick;
  FCreateTime := Now;
  FLastReceivedTime := FCreateTime;
  FLastSentTime := FCreateTime;
end;

function TConnectionBase.GetValue(const AName: string): string;
begin
  FValuesLock.Enter;
  try
    if (FValues = nil) or not FValues.TryGetValue(AName, Result) then
      Result := '';
  finally
    FValuesLock.Leave;
  end;
end;

procedure TConnectionBase.SetValue(const AName, AValue: string);
begin
  FValuesLock.Enter;
  try
    if (FValues = nil) then
      FValues := TDictionary<string, string>.Create;
    FValues.AddOrSetValue(AName, AValue);
  finally
    FValuesLock.Leave;
  end;
end;

function TConnectionBase.HasValue(const AName: string): Boolean;
begin
  FValuesLock.Enter;
  try
    Result := (FValues <> nil) and FValues.ContainsKey(AName);
  finally
    FValuesLock.Leave;
  end;
end;

procedure TConnectionBase.RemoveValue(const AName: string);
begin
  FValuesLock.Enter;
  try
    if (FValues <> nil) then
      FValues.Remove(AName);
  finally
    FValuesLock.Leave;
  end;
end;

procedure TConnectionBase.ClearValues;
begin
  FValuesLock.Enter;
  try
    if (FValues <> nil) then
      FValues.Clear;
  finally
    FValuesLock.Leave;
  end;
end;

function TConnectionBase.GetCreateTime: TDateTime;
begin
  Result := FCreateTime;   // 불변이라 락 불필요
end;

function TConnectionBase.GetLastReceivedTime: TDateTime;
var
  LTick: Int64;
begin
  // tick 캐시 → TDateTime lazy 변환. Mark 가 0 이면 한 번도 수신 안 한 상태.
  LTick := AtomicCmpExchange(FLastReceivedTick, 0, 0);
  if (LTick = 0) then Exit(FLastReceivedTime);
  Result := Now - ((Int64(TThread.GetTickCount64) - LTick) / MSecsPerDay);
end;

function TConnectionBase.GetLastSentTime: TDateTime;
var
  LTick: Int64;
begin
  LTick := AtomicCmpExchange(FLastSentTick, 0, 0);
  if (LTick = 0) then Exit(FLastSentTime);
  Result := Now - ((Int64(TThread.GetTickCount64) - LTick) / MSecsPerDay);
end;

function TConnectionBase.GetUserID: string;
begin
  FValuesLock.Enter;
  try
    Result := FUserID;
  finally
    FValuesLock.Leave;
  end;
end;

procedure TConnectionBase.SetUserID(const AValue: string);
begin
  FValuesLock.Enter;
  try
    FUserID := AValue;
  finally
    FValuesLock.Leave;
  end;
end;

function TConnectionBase.GetBytesReceived: Int64;
begin
  Result := FBytesReceived;   // 8바이트 정렬 read(x64 원자적)
end;

function TConnectionBase.GetBytesSent: Int64;
begin
  Result := FBytesSent;
end;

function TConnectionBase.GetRequestCount: Int64;
begin
  Result := FRequestCount;
end;

function TConnectionBase.GetResponseCount: Int64;
begin
  Result := FResponseCount;
end;

procedure TConnectionBase.IncRequestCount;
begin
  AtomicIncrement(FRequestCount);
end;

procedure TConnectionBase.IncResponseCount;
begin
  AtomicIncrement(FResponseCount);
end;

function TConnectionBase.GetAuthenticated: Boolean;
begin
  Result := (AtomicCmpExchange(FAuthenticated, 0, 0) = 1);
end;

procedure TConnectionBase.SetAuthenticated(const AValue: Boolean);
begin
  AtomicExchange(FAuthenticated, Ord(AValue));
end;

function TConnectionBase.GetSendRateLimit: Int64;
begin
  Result := FSendRateLimit;   // 정렬 Int64 read(x64 원자적)
end;

procedure TConnectionBase.SetSendRateLimit(const AValue: Int64);
begin
  FThrottleLock.Enter;
  try
    if (AValue < 0) then
      FSendRateLimit := 0
    else
      FSendRateLimit := AValue;
    // 버킷 리셋: 즉시 1초 버스트 허용분으로 채우고 기준 tick 갱신
    FSendTokens := FSendRateLimit;
    FSendThrottleTick := Int64(TThread.GetTickCount64);
  finally
    FThrottleLock.Leave;
  end;
end;

function TConnectionBase._AcquireSendTokens(const ABytes: Integer): Cardinal;
var
  LRate: Int64;
  LNow: Int64;
  LElapsed: Int64;
  LDeficit: Double;
begin
  LRate := FSendRateLimit;   // 원자적 read; 0=무제한 빠른 경로(락 회피)
  if (LRate <= 0) or (ABytes <= 0) then Exit(0);

  FThrottleLock.Enter;
  try
    // 경과 시간만큼 토큰 보충(최대 1초치 = 버스트 상한)
    LNow := Int64(TThread.GetTickCount64);
    LElapsed := LNow - FSendThrottleTick;
    if (LElapsed > 0) then
    begin
      FSendTokens := FSendTokens + (LElapsed / 1000.0) * LRate;
      if (FSendTokens > LRate) then FSendTokens := LRate;   // 버스트는 1초치로 제한
      FSendThrottleTick := LNow;
    end;

    if (FSendTokens >= ABytes) then
    begin
      FSendTokens := FSendTokens - ABytes;
      Result := 0;   // 지금 전송 가능
    end
    else
    begin
      // 부족분만큼 지연. 토큰을 음수로 소비해 다음 보충에 반영(평균 속도 유지)
      LDeficit := ABytes - FSendTokens;
      FSendTokens := FSendTokens - ABytes;
      Result := Cardinal(Ceil(LDeficit / LRate * 1000.0));
      if (Result = 0) then Result := 1;   // 최소 1ms
    end;
  finally
    FThrottleLock.Leave;
  end;
end;

procedure TConnectionBase.MarkReceived(const ALen: Integer);
begin
  // 핫패스: Now(=syscall) 대신 GetTickCount64. FLastReceivedTime 은 Getter 에서 lazy 계산.
  AtomicExchange(FLastReceivedTick, Int64(TThread.GetTickCount64));
  if (ALen > 0) then
    AtomicIncrement(FBytesReceived, ALen);
end;

procedure TConnectionBase.MarkSent(const ALen: Integer);
begin
  AtomicExchange(FLastSentTick, Int64(TThread.GetTickCount64));
  if (ALen > 0) then
    AtomicIncrement(FBytesSent, ALen);
end;

function TConnectionBase.HeartbeatAwaiting: Boolean;
begin
  Result := (AtomicCmpExchange(FHeartbeatAwaiting, 0, 0) = 1);
end;

procedure TConnectionBase.SetHeartbeatSent;
begin
  AtomicExchange(FHeartbeatAwaiting, 1);
end;

procedure TConnectionBase.MarkHeartbeatPong;
begin
  AtomicExchange(FHeartbeatAwaiting, 0);
end;

function TConnectionBase.CreateTick: Int64;
begin
  Result := FCreateTick;   // 불변
end;

function TConnectionBase.LastReceivedTick: Int64;
begin
  Result := AtomicCmpExchange(FLastReceivedTick, 0, 0);
  if (Result = 0) then
  begin
    Result := FCreateTick;
  end;
end;

procedure TConnectionBase.SetConnectStatus(const AValue: TConnectStatus);
begin
  _SetConnectStatus(AValue);
end;

procedure TConnectionBase.Close;
begin
  if (_SetConnectStatus(csClosed) = csClosed) then Exit;

  // 대기 중인 송신 잡(=캡처된 버퍼 ref)을 즉시 폐기. in-flight 잡은 완료 콜백에서 자연 종료.
  // 주의: 취소 콜백(사용자 코드)이 예외를 내도 소켓은 finally 에서 반드시 닫는다 — 상태가 이미
  //   csClosed 라 다음 Close 는 가드에서 돌아가므로, 여기서 못 닫으면 소켓도 연결 목록 항목도 영영 남는다.
  try
    if (FSendQueue <> nil) then
      FSendQueue.Clear;
  finally
    _CloseHandle;
  end;
end;

procedure TConnectionBase._CloseHandle;
begin
  // 주의: 처리 도중 FConnections 에서 빠지며 마지막 참조가 놓일 수 있다 — 이 지역 참조가 없으면
  //   그 뒤의 필드 접근이 해제된 메모리에 쓴다(TListenBase.Close 와 같은 이유).
  var LSelf: IConnection := Self;

  // 소켓은 락 없이 닫는다 — 상대는 즉시 끊김을 본다. 송신·수신 게시·shutdown 이 그 순간 핸들을
  // 빌리고 있으면 그 호출이 끝나는 반납 때 닫힌다(_CloseSocketHandle 참조).
  if _CloseSocketHandle then
  begin
    // 주의: 끊김 처리는 연결 락 아래에서만 돈다(LogicReceived 와 겹치지 않게). 그런데 락을
    //   기다리면 ①콜백 안에서 Synchronize 로 메인을 기다리는 IO 스레드와 그 연결을 Close 하는
    //   메인이 교착하고 ②두 연결이 서로의 콜백에서 상대를 닫으면 A↔B 교착한다.
    //   그래서 기다리지 않는다: 깃발을 세우고 TryLock 으로 한 번 시도하며, 못 잡으면 지금
    //   보유자가 _Unlock 에서 이어받는다. 깃발을 먼저 세워야 보유자가 막 풀고 나간 틈을 놓치지 않는다.
    AtomicExchange(FPendingClose, 1);
    ProcessPendingClose;
  end;
end;

procedure TConnectionBase.ProcessPendingClose;
begin
  // 소멸 중(_Unlock 을 부르는 파생 소멸자)에는 참조를 되살릴 수 없다. Close 는 참조를 쥔 채
  // 부르고 보유자는 매개변수로 참조를 쥐고 있으므로, 처리할 몫이 여기로 떨어지지는 않는다.
  if (RefCount <= 0) then
  begin
    Exit;
  end;

  var LSelf: IConnection := Self;
  if not _TryLock then
  begin
    Exit;
  end;

  // 주의: TryLock 은 재진입이라 이 스레드가 바깥 프레임(그 연결의 OnReceived 등)에서 이미 락을
  //   쥐고 있어도 성공한다. 그때 여기서 처리하면 콜백 한가운데서 OnDisconnected 가 돌고, 콜백은
  //   끊김 처리가 끝난 연결로 계속 디스패치한다. 깃발은 그대로 두고 깊이만 되돌린다 — 바깥
  //   _Unlock 이 깊이 0 에서 이어받는다.
  if (FLockDepth > 1) then
  begin
    _Unlock;
    Exit;
  end;

  var LConnectCb: TConnectionCallback := nil;
  try
    // 주의: 깃발을 가져간 쪽만 처리한다 — Close 와 보유자가 동시에 와도 끊김 처리는 한 번뿐이다.
    if (AtomicExchange(FPendingClose, 0) = 0) then
    begin
      Exit;
    end;

    FOwner.TriggerDisconnected(LSelf);

    // 연결 성공을 알리기 전에 닫혔으면(TLS 핸드셰이크 실패 등) 여기서 실패를 알린다.
    // 주의: Destroy 에만 맡기면 누가 참조를 쥐고 있는 동안 연결 콜백이 영영 안 불려 기다리는 쪽이 멈춘다.
    //   TriggerConnected 와 같은 락 아래에서 꺼내 비우므로 성공·실패 중 한쪽만, 한 번만 간다
    //   (Destroy 는 비어 있는 것을 보고 건너뛴다).
    LConnectCb := FConnectCb;
    FConnectCb := nil;
  finally
    _Unlock;
  end;

  if Assigned(LConnectCb) then
  begin
    LConnectCb(LSelf, False);
  end;
end;

procedure TConnectionBase.CloseSilently;
begin
  // OnConnected 가 발화되기 전(=ACL 거부 등) 콜백 없이 닫는다. Close 와 달리
  // TriggerDisconnected 를 호출하지 않아 OnDisconnected/LogicDisconnected 가 발화되지 않음 →
  // 사용자 핸들러의 "Connected ↔ Disconnected 짝맞춤" 가정 보호.
  if (_SetConnectStatus(csClosed) = csClosed) then Exit;
  try
    if (FSendQueue <> nil) then FSendQueue.Clear;
  finally
    _CloseSocketHandle;
  end;
  // TriggerConnecting 에서 FConnections.Add 된 항목을 직접 정리.
  if (FOwner <> nil) then
    FOwner.FConnections.Remove(UID);
end;

function TConnectionBase.DebugInfo: string;
begin
  Result := Format('socket=%d, type=%s, local=(%s:%d), remote=(%s:%d)', [
    Socket,
    GetEnumName(TypeInfo(TConnectType), Ord(ConnectType)),
    LocalAddr, LocalPort,
    PeerAddr, PeerPort
  ]);
end;

destructor TConnectionBase.Destroy;
begin
  // 연결 해제 시, 연결 콜백을 호출하여 연결 실패를 알림
  // 연결 성공 후 FConnectCb 는 nil 로 설정되므로,
  // 여기서 FConnectCb 가 nil 이 아니면 연결 해제 시점까지 연결에 성공하지 못했음을 의미함
  if Assigned(FConnectCb) then
  begin
    FConnectCb(Self, False);
    FConnectCb := nil;
  end;

  FreeAndNil(FValues);
  FreeAndNil(FSendQueue);

  inherited;
end;

procedure TConnectionBase.DirectSend(const ABuffer: Pointer;
  const ACount: Integer; const ACallback: TConnectionCallback);
var
  LBuffer: Pointer;
begin
  if (FSocket = INVALID_SOCKET)
    or IsClosed then
  begin
    if Assigned(ACallback) then
      ACallback(Self, False);
    Exit;
  end;

  LBuffer := ABuffer;
  FOwner.Send(Self, LBuffer, ACount,
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      if ASuccess then
        FOwner.TriggerSent(AConnection, LBuffer, ACount);

      if Assigned(ACallback) then
        ACallback(AConnection, ASuccess);
    end);
end;

procedure TConnectionBase.Disconnect;
begin
  if (_SetConnectStatus(csDisconnected) in [csDisconnected, csClosed]) then Exit;

  // 주의: 핸들을 빌려서 부른다 — 상태 확인과 호출 사이에 다른 스레드가 Close 하면 읽어 둔 값이
  //   그새 새로 수락된 남의 연결을 가리킬 수 있다.
  var LSocket: TSocket;
  if AcquireSocket(LSocket) then
  begin
    try
      TSocketAPI.Shutdown(LSocket, 2);
    finally
      ReleaseSocket;
    end;
  end;
end;

procedure TConnectionBase.ShutdownSend;
begin
  // 이미 끊는 중이면 손대지 않는다.
  if (GetConnectStatus in [csDisconnected, csClosed]) then
  begin
    Exit;
  end;

  // 두 번 보내지 않는다 — 두 번째 shutdown 은 WSAENOTCONN 을 낼 뿐 얻는 것이 없다.
  if (AtomicExchange(FSendShutdown, 1) <> 0) then
  begin
    Exit;
  end;

  // 1 = SD_SEND. 상태는 그대로 둔다(선언부 remarks 참조). 핸들은 빌려서 쓴다(Disconnect 와 같은 이유).
  var LSocket: TSocket;
  if AcquireSocket(LSocket) then
  begin
    try
      TSocketAPI.Shutdown(LSocket, 1);
    finally
      ReleaseSocket;
    end;
  end;
end;

procedure TConnectionBase.SetConnectHost(const AHost: string);
begin
  // 논리 타깃 호스트를 보관. SSL 백엔드(TOpenSslConnection)가 override 하여 SNI/검증에도 사용.
  FConnectHost := AHost;
end;

procedure TConnectionBase.SetConnectPort(const APort: Word);
begin
  FConnectPort := APort;
end;

function TConnectionBase.GetConnectStatus: TConnectStatus;
begin
  // 정렬된 4바이트 read 는 x64 에서 원자적. LOCK CMPXCHG(캐시라인 배타화) 회피 — 매 IO 마다 읽히는 핫필드.
  Result := TConnectStatus(FConnectStatus);
end;

function TConnectionBase.GetConnectType: TConnectType;
begin
  Result := FConnectType;
end;

function TConnectionBase.GetIsClosed: Boolean;
begin
  Result := (GetConnectStatus = csClosed);
end;

function TConnectionBase.GetPeerAddr: string;
begin
  Result := FPeerAddr;
end;

function TConnectionBase.GetPeerPort: Word;
begin
  Result := FPeerPort;
end;

function TConnectionBase.GetUIDTag: Byte;
begin
  Result := UID_CONNECTION;
end;

procedure TConnectionBase.InternalClose;
begin
  // 이미 SD_SEND 로 반 종료했거나 상대가 먼저 끊었으면 실패(WSAENOTCONN 등)할 뿐 해가 없다.
  TSocketAPI.Shutdown(FSocket, 1);
  inherited;
end;

procedure TConnectionBase.SendBuf(const ABuffer: Pointer;
  const ACount: Integer; const ACallback: TConnectionCallback);
{$IF defined(POSIX) or not defined(__LITTLE_PIECE__)}
begin
  DirectSend(ABuffer, ACount, ACallback);
end;
{$ELSE} // MSWINDOWS
// Windows에서 iocp 데이터 전송은 비페이지드 메모리를 잠그므로, 비페이지드 메모리 점유를 줄이기 위해
// 큰 데이터를 작은 블록으로 나누어 전송하는 전략을 채택함. 한 블록 전송이 끝난 후 다음 블록을 전송함
var
  P: PByte;
  LSize: Integer;
  LSender: TConnectionCallback;
begin
  P := ABuffer;
  LSize := ACount;

  LSender :=
    procedure(AConnection: IConnection; ASuccess: Boolean)
    var
      LData: Pointer;
      LCount: Integer;
    begin
      if not ASuccess then
      begin
        LSender := nil;

        if Assigned(ACallback) then
          ACallback(AConnection, False);

        AConnection.Close;

        Exit;
      end;

      LData := P;
      LCount := Min(LSize, SND_BUF_SIZE);

      if (LSize > LCount) then
      begin
        Inc(P, LCount);
        Dec(LSize, LCount);
      end else
      begin
        LSize := 0;
        P := nil;
      end;

      if (LData = nil) or (LCount <= 0) then
      begin
        LSender := nil;

        if Assigned(ACallback) then
          ACallback(AConnection, True);

        Exit;
      end;

      (AConnection as TConnectionBase).DirectSend(LData, LCount, LSender);
    end;

  LSender(Self, True);
end;
{$ENDIF}

procedure TConnectionBase.SendBuf(const ABuffer; const ACount: Integer;
  const ACallback: TConnectionCallback);
begin
  SendBuf(@ABuffer, ACount, ACallback);
end;

procedure TConnectionBase.SendBytes(const ABytes: TBytes;
  const AOffset, ACount: Integer; const ACallback: TConnectionCallback);
var
  LBytes: TBytes;
  LDoSend: TProc;
  LDelay: Cardinal;
  LPin: IConnection;
begin
  // 주의: 범위를 벗어난 구간은 보내지 않고 예외로 알린다 — 그대로 두면 버퍼 끝 너머의 힙을 상대에게 보낸다.
  if (AOffset < 0) or (ACount < 0) or (Int64(AOffset) + ACount > Length(ABytes)) then
  begin
    raise EArgumentOutOfRangeException.CreateFmt(
      'SendBytes range out of bounds (offset=%d, count=%d, length=%d)', [AOffset, ACount, Length(ABytes)]);
  end;

  // 보낼 것이 없으면 소켓에 손대지 않는다 — 0바이트 송신은 IO 계층이 실패로 돌려주고, PostBytes 는
  // 그 실패를 끊김으로 보고 큐를 비운다. 빈 버퍼에 @LBytes[AOffset] 를 취하는 것도 막는다.
  if (ACount <= 0) then
  begin
    if Assigned(ACallback) then
    begin
      ACallback(Self, not IsClosed);
    end;
    Exit;
  end;

  // 참조 카운트 증가
  // SendBuf 의 ABuffer 파라미터는 메모리 주소를 직접 전달하므로
  // ABytes 의 참조 카운트가 증가하지 않음. 여기서 전송 과정 동안 데이터의 유효성을 보장하기 위해
  // ABytes 를 참조하는 지역 변수를 정의하여 참조 카운트를 유지해야 함
  LBytes := ABytes;

  // 실제 전송(토큰버킷 페이싱 시 지연 후 호출). LBytes/LDoSend 는 클로저 캡처 위해 var 블록 선언.
  LDoSend :=
    procedure
    begin
      SendBuf(@LBytes[AOffset], ACount,
        procedure(const AConnection: IConnection; const ASuccess: Boolean)
        begin
          LBytes := nil;   // 참조 카운트 감소(전송 완료)

          if Assigned(ACallback) then
            ACallback(AConnection, ASuccess);
        end);
    end;

  // 송신 대역폭 스로틀: 토큰 부족 시 IO 스레드를 막지 않고 TTimerQueue 로 지연 전송.
  // (지연 동안 LBytes 는 LDoSend 클로저가 보유 → 버퍼 유효성 유지)
  // 주의: LDoSend 는 이 루틴의 클로저 프레임에 들어 있고, 그 값(익명 메서드)이 바로 그 프레임이다 —
  //   자기 자신을 참조하는 순환이라 다 쓴 뒤 nil 로 끊지 않으면 SendBytes 한 번마다 프레임(과 LBytes,
  //   ACallback 이 붙잡은 것)이 샌다. 완료 클로저가 프레임을 쥐고 있으므로 끊어도 완료 전에 풀리지 않는다.
  LDelay := _AcquireSendTokens(ACount);
  // 주의: 소멸 중(RefCount 0)에는 참조로 붙잡을 수 없으니 미루지 않고 바로 보낸다.
  if (LDelay = 0) or (RefCount <= 0) then
  begin
    try
      LDoSend;
    finally
      LDoSend := nil;
    end;
  end
  else
  begin
    // 주의: 타이머가 돌 때까지 연결을 인터페이스 참조로 붙잡는다 — LDoSend 는 날 Self 만 쥐고
    //   있어, 그사이 연결이 닫혀 마지막 참조가 놓이면 해제된 객체에서 SendBuf 를 부른다.
    LPin := Self;
    TTimerQueue.Once(LDelay,
      procedure
      begin
        try
          LDoSend;
        finally
          LDoSend := nil;
          LPin := nil;
        end;
      end);
  end;
end;

procedure TConnectionBase.SendBytes(const ABytes: TBytes;
  const ACallback: TConnectionCallback);
begin
  // 주의: 한 번에 보낼 수 있는 것은 Integer 범위까지다 — 그대로 좁히면 음수가 되어 아무것도 보내지
  //   않고 성공을 알린다. 더 큰 데이터는 SendStream(TBytesStream) 이 조각으로 보낸다.
  if (Length(ABytes) > MaxInt) then
  begin
    raise EArgumentOutOfRangeException.CreateFmt(
      'SendBytes length %d exceeds the single-send limit; use SendStream', [Length(ABytes)]);
  end;

  SendBytes(ABytes, 0, Length(ABytes), ACallback);
end;

function TConnectionBase._SendQueue: TSendQueue;
begin
  if (FSendQueue = nil) then
  begin
    FSendQueueLock.Enter;
    try
      if (FSendQueue = nil) then
        FSendQueue := TSendQueue.Create;
    finally
      FSendQueueLock.Leave;
    end;
  end;
  Result := FSendQueue;
end;

function TConnectionBase.GetPendingSendBytes: Int64;
begin
  Result := AtomicCmpExchange(FPendingSendBytes, 0, 0);
end;

function TConnectionBase.GetMaxPendingBytes: Int64;
begin
  Result := AtomicCmpExchange(FMaxPendingBytes, 0, 0);
end;

procedure TConnectionBase.SetMaxPendingBytes(const AValue: Int64);
begin
  AtomicExchange(FMaxPendingBytes, AValue);
end;

function TConnectionBase.GetSendOverflowPolicy: TSendOverflowPolicy;
begin
  Result := FSendOverflowPolicy;
end;

procedure TConnectionBase.SetSendOverflowPolicy(const AValue: TSendOverflowPolicy);
begin
  FSendOverflowPolicy := AValue;
end;

function TConnectionBase.PostBytes(const ABytes: TBytes;
  const ACallback: TConnectionCallback): TSendResult;
var
  LBytes: TBytes;
  LLen: Integer;
  LMax: Int64;
  LNewPending: Int64;
  LSelf: IConnection;   // 잡이 큐에 대기하는 동안 연결을 살려두는 핀(raw Self 캡처 UAF 방지)
begin
  if IsClosed or (FSocket = INVALID_SOCKET) then
  begin
    if Assigned(ACallback) then
      ACallback(Self, False);
    Exit(srInvalid);
  end;

  // 주의: 한 번에 보낼 수 있는 것은 Integer 범위까지다 — 넘는 길이를 Integer 로 좁히면 음수가 되어
  //   아무것도 보내지 않고 성공을 알린다.
  if (Length(ABytes) > MaxInt) then
  begin
    if Assigned(ACallback) then
      ACallback(Self, False);
    Exit(srInvalid);
  end;

  LBytes := ABytes;   // refcount 유지(브로드캐스트 시 동일 버퍼를 여러 연결이 공유 → 복사 0회)
  LLen := Length(LBytes);

  // 백프레셔: 큐+전송중 미전송 누적이 임계를 넘으면 정책대로 처리(느린 소비자 격리)
  // 주의: 먼저 더하고 그 결과로 판정한다 — 읽고 비교한 뒤 더하면 여러 스레드가 동시에 같은 여유를
  //   보고 모두 통과해 임계를 넘긴다. 넘었으면 더한 몫을 되돌린다.
  LMax := FMaxPendingBytes;   // 정렬 Int64 read(x64 원자적); 메시지당 호출 — LOCK 회피
  LNewPending := AtomicIncrement(FPendingSendBytes, LLen);
  if (LMax > 0) and (LNewPending > LMax) then
  begin
    AtomicDecrement(FPendingSendBytes, LLen);
    if Assigned(ACallback) then
      ACallback(Self, False);

    case FSendOverflowPolicy of
      opClose:
        begin
          Close;
          Exit(srClosed);
        end;
    else
      // opDropNewest: 새 메시지만 폐기, 연결 유지
      Exit(srDroppedOverflow);
    end;
  end;

  LSelf := Self;   // 잡 클로저가 IConnection 참조를 캡처 → 큐 대기 중 연결 수명 보장
  _SendQueue.Enqueue(
    procedure
    begin
      // LSelf 참조로 연결을 핀(잡이 in-flight 가 아니어도 Self 유효 보장).
      // 큐가 직렬화하므로 여기서는 원시 SendBytes(청크 체인) 사용 — 연결당 1건만 in-flight
      (LSelf as TConnectionBase).SendBytes(LBytes,
        procedure(const AConn: IConnection; const ASuccess: Boolean)
        begin
          AtomicDecrement(FPendingSendBytes, LLen);
          // 주의: 사용자 콜백이 예외를 내도 Complete 는 반드시 부른다 — 빠지면 큐가 진행 중으로 남아
          //   이 연결의 PostBytes 가 영영 나가지 않는다.
          try
            if Assigned(ACallback) then
              ACallback(AConn, ASuccess);
          finally
            try
              if not ASuccess then
                FSendQueue.Clear;    // 전송 실패(연결 끊김) → 잔여 잡 폐기(각자 취소 프로시저로 실패 통지)
            finally
              FSendQueue.Complete;   // 다음 메시지 진행
            end;
          end;
        end);
    end,
    procedure
    begin
      // 보내 보지도 못하고 버려졌다(Close·앞선 전송 실패) — 잡았던 대기 바이트를 돌려주고 실패를 알린다.
      AtomicDecrement(FPendingSendBytes, LLen);
      if Assigned(ACallback) then
        ACallback(LSelf, False);
    end);
  Result := srQueued;
end;

procedure TConnectionBase.SendStream(const AStream: TStream;
  const ACallback: TConnectionCallback);
var
  LBuffer: TBytes;
  LSender: TConnectionCallback;
begin
  // Integer 로 담기지 않는 남은 길이는 아래의 조각 전송으로 보낸다.
  if (AStream is TBytesStream)
    and (TBytesStream(AStream).Size - TBytesStream(AStream).Position <= MaxInt) then
  begin
    SendBytes(
      TBytesStream(AStream).Bytes,
      TBytesStream(AStream).Position,
      TBytesStream(AStream).Size - TBytesStream(AStream).Position,
      ACallback);
    Exit;
  end;

  SetLength(LBuffer, SND_BUF_SIZE);

  LSender :=
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    var
      LData: Pointer;
      LCount: Integer;
      LReadError: string;
    begin
      if not ASuccess then
      begin
        LSender := nil;
        LBuffer := nil;

        if Assigned(ACallback) then
          ACallback(AConnection, False);

        AConnection.Close;

        Exit;
      end;

      LData := @LBuffer[0];
      // 주의: 스트림 읽기의 예외는 여기서 받아 실패로 알린다 — 빠져나가면 LSender 가 자기 자신을
      //   붙잡은 채 남아(프레임·32KB 버퍼·ACallback 누수) 콜백도 영영 오지 않는다.
      LReadError := '';
      try
        LCount := AStream.Read(LBuffer[0], SND_BUF_SIZE);
      except
        on E: Exception do
        begin
          LReadError := E.ClassName + ': ' + E.Message;
          LCount := -1;
        end;
      end;

      if (LReadError <> '') then
      begin
        _Log('SendStream read failed, %s', [LReadError]);
        LSender := nil;
        LBuffer := nil;

        try
          if Assigned(ACallback) then
            ACallback(AConnection, False);
        finally
          AConnection.Close;
        end;

        Exit;
      end;

      if (LData = nil) or (LCount <= 0) then
      begin
        LSender := nil;
        LBuffer := nil;

        if Assigned(ACallback) then
          ACallback(AConnection, True);

        Exit;
      end;

      (AConnection as TConnectionBase).SendBuf(LData, LCount, LSender);
    end;

  LSender(Self, True);
end;

procedure TConnectionBase.UpdateAddr;
var
  LAddr: TRawSockAddrIn;
begin
  inherited;

  {$region '원격 주소 정보'}
  var LSocket: TSocket;
  if not AcquireSocket(LSocket) then
  begin
    Exit;
  end;

  try
    FillChar(LAddr, SizeOf(TRawSockAddrIn), 0);
    LAddr.AddrLen := SizeOf(LAddr.Addr6);
    if (TSocketAPI.GetPeerName(LSocket, @LAddr.Addr, LAddr.AddrLen) = 0) then
      TSocketAPI.ExtractAddrInfo(@LAddr.Addr, LAddr.AddrLen, FPeerAddr, FPeerPort);
  finally
    ReleaseSocket;
  end;
  {$endregion}
end;

function TConnectionBase._SetConnectStatus(
  const AStatus: TConnectStatus): TConnectStatus;
var
  LOld: Integer;
begin
  // 주의: csClosed 는 끝 상태다 — 한 번 닫히면 무엇을 써도 그대로 둔다. 되돌리면(Disconnect 가
  //   csDisconnected 로 덮는 등) 뒤이은 Close 가 가드를 통과해 그새 재사용된 남의 핸들을 닫는다.
  repeat
    LOld := FConnectStatus;
    if (TConnectStatus(LOld) = csClosed) then
    begin
      Exit(csClosed);
    end;
  until (AtomicCmpExchange(FConnectStatus, Integer(AStatus), LOld) = LOld);

  Result := TConnectStatus(LOld);
end;

end.
