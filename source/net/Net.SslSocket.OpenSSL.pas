{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.SslSocket.OpenSSL;

{
  SSL 통신 기본 흐름:
  1. 연결이 수립되면 SSL 핸드셰이크를 수행하고, 데이터를 수신할 때도 핸드셰이크 상태를 확인해야 한다
  2. 데이터 전송: SSL_write 로 원본 데이터를 쓰고, BIO_read 로 암호화된 데이터를 읽어 전송한다
  3. 데이터 수신: BIO_write 로 수신한 데이터를 쓰고, SSL_read 로 복호화된 데이터를 읽는다

  전송 계층 보안 프로토콜:
  https://zh.wikipedia.org/wiki/%E5%82%B3%E8%BC%B8%E5%B1%A4%E5%AE%89%E5%85%A8%E5%8D%94%E8%AD%B0
}

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  Winapi.Windows,

  Net.SocketAPI,
  Net.Socket.Base,
  Net.Socket,
  Net.SslSocket.Base,
  Net.OpenSSL,

  System.SyncObjsExt,
  System.TimerQueue,
  System.Utils;

type

  { TOpenSslConnection }

  /// <summary>OpenSSL 기반 연결. TLS 핸드셰이크와 SNI 설정을 맡는다.</summary>
  TOpenSslConnection = class(TSslConnectionBase)
  private type
    /// 암호화할 차례를 기다리는 평문(또는 close_notify). Data 는 송신 콜백이 불릴 때까지 부른 쪽이 살려 둔다
    TSendItem = record
      Data: PByte;
      Count: Integer;
      Offset: Integer;        // SSL_write 로 이미 넘긴 바이트
      CloseNotify: Boolean;   // 평문 대신 close_notify 를 보낸다
      Callback: TConnectionCallback;
    end;
    /// 소켓에 넘긴 암호문 묶음 하나와, 그 묶음으로 끝나는 송신들의 콜백
    TSendBatch = record
      Callbacks: TArray<TConnectionCallback>;
      Done: Boolean;
      Success: Boolean;
    end;
  private
    FSslData: PSSL;
    FBIOIn, FBIOOut: PBIO;
    FLock: ILockable;
    FSslActive: Boolean;
    FUpgrading: Boolean;
    FUpgradeEvent: TEvent;        // 승격 결과 신호. 연결이 소유한다(기다리는 쪽이 연결을 쥐고 있어 해제 경쟁이 없다)
    FUpgradeResult: Integer;      // 0=진행 중, 1=성공, -1=실패. AtomicCmpExchange 로 한 번만 정한다
    FCloseNotifyReceived: Boolean;
    FCloseNotifySent: Boolean;    // _Lock 안에서만 읽고 쓴다
    FPeerCloseHandled: Boolean;   // 상대 close_notify 에 답하고 닫기로 했다. _Lock 안에서만 읽고 쓴다
    FHandshakeStartTick: Int64;   // csHandshaking 진입 tick(0=핸드셰이크중 아님). 핸드셰이크 데드라인용
    { 아래 셋은 _Lock 안에서만 읽고 쓴다(TriggerReceived 참조).
      FConnectNotified  — 「연결됨」을 올리기로 이미 정했다. 두 번 올리지 않는다.
      FHandshakeFlushing — 핸드셰이크 마지막 조각을 보내는 중이고, 그 완료 콜백이 「연결됨」과 첫 데이터를 올린다.
      FDeferredPlain    — 그 사이에 도착해 복호화한 데이터. 콜백이 차례대로 올린다. }
    FConnectNotified: Boolean;
    FHandshakeFlushing: Boolean;
    FDeferredPlain: TBytes;
    { 송신 창. 아래는 모두 _Lock 안에서만 읽고 쓴다(DirectSend 참조).
      FSendItems[FSendHead..FSendTail-1] — 암호화할 차례를 기다리는 평문. 들어온 차례대로 암호화한다.
      FBatches[FBatchHead..]   — 소켓에 넘긴 묶음. 완료가 뒤섞여 와도 콜백은 넘긴 차례대로 부른다.
                                 FBatchBaseSeq 는 FBatches[FBatchHead] 의 일련번호다.
      FSendInFlight            — 완료를 기다리는 묶음 수. TLS_SEND_WINDOW 를 넘지 않는다(FSendInFlightPeak 는 그 최댓값).
      FSendBroken              — 암호문 스트림이 끊겼다. 남은 평문은 보내지 않고 실패로 돌려준다. }
    FSendItems: TArray<TSendItem>;
    FSendHead: Integer;
    FSendTail: Integer;
    FBatches: TArray<TSendBatch>;
    FBatchHead: Integer;
    FBatchBaseSeq: Int64;
    FSendInFlight: Integer;
    FSendInFlightPeak: Integer;
    FSendBroken: Boolean;
    { 주의: <b>FLock 을 쥔 채 사용자 코드나 Close 를 부르지 않는다.</b> 소켓 계층의 송신 실패는 콜백과 Close
        (→ OnDisconnected)를 그 자리에서 부르는데, 그 안에서 다른 연결에 보내면 그 연결의 FLock 을 기다린다 —
        두 연결이 서로에게 그러면 교착한다. 락을 쥔 스레드에서 불린 콜백·Close 는 FDeferred 에 적어 두었다가
        가장 바깥 _Unlock 이 락을 놓은 뒤 적힌 차례대로 부른다.
      FLockOwner/FLockDepth — 락을 쥔 스레드와 재진입 깊이. FDeferred 는 _Lock 안에서만 읽고 쓴다. }
    FLockOwner: Cardinal;
    FLockDepth: Integer;
    FDeferred: TArray<TProc>;

    procedure _Lock;
    procedure _Unlock;
    // 이 스레드가 FLock 을 쥐고 있는지
    function _OwnsLock: Boolean; inline;
    // _Lock 안에서 부른다. 락을 놓은 뒤 부를 일을 적는다
    procedure _Defer(const AAction: TProc);
    // 송신 콜백을 부른다. 이 스레드가 FLock 을 쥐고 있으면 락을 놓은 뒤로 미룬다
    procedure _Complete(const ACallback: TConnectionCallback; const ASuccess: Boolean);

    function _BIO_pending: Integer; inline;
    function _BIO_read(Buf: Pointer; Len: Integer): Integer; overload; inline;
    function _BIO_read: TBytes; overload;
    function _BIO_write(Buf: Pointer; Len: Integer): Integer; inline;

    function _SSL_pending: Integer; inline;
    function _SSL_read(Buf: Pointer; Len: Integer): Integer; overload; inline;
    /// <summary>복호화된 데이터를 모두 읽는다. AFatal 은 close_notify 가 아닌 치명 오류로 멈췄는지.</summary>
    function _SSL_read(out AFatal: Boolean): TBytes; overload;
    function _SSL_write(Buf: Pointer; Len: Integer): Integer; inline;

    function _SSL_do_handshake: Integer; inline;
    function _SSL_is_init_finished: Integer; inline;

    function _SSL_get_error(const ARetCode: Integer): Integer; inline;
    function _SSL_print_error(const ARetCode: Integer; const ATitle: string): Boolean;

    procedure _Send(const ABuffer: Pointer; const ACount: Integer;
      const ACallback: TConnectionCallback = nil); overload;
    procedure _Send(const ABytes: TBytes;
      const ACallback: TConnectionCallback = nil); overload;
    // 치명 오류 뒤 OpenSSL 이 만들어 둔 alert(AData)를 보내고 연결을 닫는다. nil 이면 바로 닫는다
    procedure _SendAndClose(const AData: TBytes);
    // 아래는 모두 _Lock 안에서 부른다.
    // 평문(또는 close_notify)을 송신 대기열 끝에 붙인다. 평문은 복사하지 않는다
    procedure _QueueSend(const ABuffer: PByte; const ACount: Integer; const ACallback: TConnectionCallback;
      const ACloseNotify: Boolean);
    procedure _PopSendItem;
    // 창이 허락하는 만큼 대기열을 암호화해 소켓에 넘긴다. 재협상을 기다려야 하면 멈춘다(수신 경로가 다시 부른다)
    procedure _PumpSend;
    // 암호문 묶음을 소켓에 넘긴다. ACipher 가 nil 이면 이미 끝난 묶음으로 적어 콜백만 차례에 맞춰 부른다
    procedure _PostBatch(const ACipher: TBytes; const ACallbacks: TArray<TConnectionCallback>;
      const ASuccess: Boolean = True);
    procedure _BatchDone(const ASeq: Int64; const ASuccess: Boolean);
    // 앞에서부터 끝난 묶음의 콜백을 차례대로 부르도록 적는다
    procedure _DrainBatches;
    // 대기열의 평문을 버리고 그 콜백에 실패를 알린다(앞서 넘긴 묶음의 콜백보다 뒤에)
    procedure _FailQueuedSends;
    // _Lock 밖에서 부른다. 연결이 끊겼다 — 남은 평문을 실패로 돌려준다
    procedure _FailPendingWrites;
    // _Lock 밖에서 부른다. 상대의 close_notify 를 받았고 아직 답하지 않았으면 답하고 닫는다.
    // 핸드셰이크 마무리 전송을 기다리는 중이면 아무것도 하지 않는다 — 그 전송의 완료 콜백이 다시 부른다
    procedure _HandlePeerClose;
  protected
    /// <summary>
    ///   TLS 가 활성이면 평문을 송신 대기열에 넣고 창(TLS_SEND_WINDOW)만큼씩 암호화해 보낸다.
    ///   ACallback 은 버퍼 전체가 나간 뒤 한 번(실패면 False로) 불린다. 그때까지 ABuffer 는 살아 있어야 한다.
    /// </summary>
    procedure DirectSend(const ABuffer: Pointer; const ACount: Integer;
      const ACallback: TConnectionCallback = nil); override;

    /// <summary>
    ///   SSL 을 우회하여 평문 데이터를 그대로 전송한다(베이스 DirectSend 사용).
    ///   프록시 CONNECT 터널의 평문 핸드셰이크 단계에서만 사용한다.
    /// </summary>
    procedure RawSend(const ABytes: TBytes;
      const ACallback: TConnectionCallback = nil);
  public
    constructor Create(const AOwner: TSocketBase; const AClientSocket: TSocket;
      const AConnectType: TConnectType; const AConnectedCb: TConnectionCallback); override;
    destructor Destroy; override;

    /// <summary>연결을 닫는다. 이 연결의 TLS 잠금을 쥔 스레드에서 불리면 잠금을 놓은 뒤에 닫는다.</summary>
    procedure Close; override;

    /// <summary>연결 대상 호스트명을 설정한다. TLS 클라이언트 연결에서는 SNI 와 호스트명 검증에 쓰며, IP 주소는 제외한다.</summary>
    procedure SetConnectHost(const AHost: string); override;
    /// <summary>이 연결의 TLS 활성 여부(Ssl=True 이고 FSslActive=True 일 때만 True).</summary>
    function SslActive: Boolean;
    /// <summary>이 연결을 deferred(평문) 모드로 전환한다. 기본은 Ssl 플래그와 동일.</summary>
    procedure SetSslDeferred;
    /// <summary>평문 연결을 TLS 로 승격하기 시작한다고 표시한다. 결과는 WaitTlsUpgrade 로 기다린다.</summary>
    procedure BeginTlsUpgrade;
    /// <summary>TLS 승격 성공을 처리한다(ConnectStatus=csConnected, 기다리는 쪽을 깨운다).</summary>
    procedure SignalTlsUpgraded;
    /// <summary>진행 중인 TLS 승격을 실패로 끝낸다(핸드셰이크 오류·연결 끊김). 승격 중이 아니면 아무 일도 하지 않는다.</summary>
    procedure AbortTlsUpgrade;
    /// <summary>
    ///   TLS 승격 결과를 기다린다. 핸드셰이크가 끝났으면 True — 그 뒤 상대가 곧바로 연결을 닫았어도 True 다.
    ///   ATimeoutMs 가 0 이하이면 무한정 기다린다. 시한을 넘기면 ATimedOut 이 True 이고 결과는 False.
    /// </summary>
    function WaitTlsUpgrade(const ATimeoutMs: Integer; out ATimedOut: Boolean): Boolean;
    /// <summary>
    ///   TLS close_notify 를 보낸다(SSL_shutdown). 다 보낸 뒤 ACallback 을 부른다 — 송신 방향 FIN 은 그 안에서 보내야
    ///   close_notify 가 FIN 보다 먼저 나간다. 앞서 보내기로 한 평문이 다 나간 뒤에 나간다.
    ///   TLS 가 활성이 아니거나 이미 보냈으면(남은 평문이 없을 때) ACallback 을 곧바로 부른다.
    ///   수신은 계속된다(상대의 남은 데이터와 close_notify 를 받을 수 있다).
    /// </summary>
    procedure SendCloseNotify(const ACallback: TConnectionCallback);
    /// <summary>
    ///   상대가 TLS close_notify 를 보냈는지. True 면 상대가 보낼 것을 다 보내고 닫은 것이고, False 인 채 끊겼으면
    ///   스트림이 중간에 잘렸을 수 있다(TLS 잘림 공격·중간 장비의 강제 종료와 구별할 때 본다).
    ///   받으면 그때까지 복호화한 데이터를 올린 뒤 close_notify 로 답하고 연결을 닫는다 — 상대(vsftpd 등)는 그 답을 기다린다.
    /// </summary>
    property CloseNotifyReceived: Boolean read FCloseNotifyReceived;
  end;

  /// <remarks>
  ///   이 클래스를 상속하려면 TriggerXXX 가 아니라 LogicXXX 를 오버라이드하라
  /// </remarks>

  { TOpenSslSocket }

  /// <summary>OpenSSL 기반 소켓. TLS 컨텍스트(SSL_CTX)를 가진다.</summary>
  TOpenSslSocket = class(TSslSocketBase)
  private
    FSslCtx: PSSL_CTX;
    FVerifyCert: Boolean;   // 서버 인증서 검증 여부(클라이언트). 기본 False
    FSystemRootsAdded: Boolean;   // 시스템 신뢰 저장소를 이 컨텍스트에 이미 더했다
    FHandshakeTimeoutMs: Int64;   // 핸드셰이크 데드라인(ms). 0=비활성
    FHsSweepTimer: PTimer;      // 데드라인 초과 핸드셰이크 정리 sweep
    FAlpnProtocols: TArray<string>;  // ALPN 광고 목록(예 ['h2','http/1.1']) — 빈 배열=ALPN 비활성
    FAlpnWire: TBytes;               // 인코딩된 ALPN wire 포맷(콜백 수명 동안 유지)
    FAlpnPreSelect: TAlpnSelectCb;   // 일반 선택보다 먼저 묻는 콜백(예 ACME tls-alpn-01). nil=없음
    FAlpnPreSelectArg: Pointer;

    class function AlpnSelectCb(s: PSSL; var outp: PByte; var outlen: Byte;
      const inp: PByte; inlen: Cardinal; arg: Pointer): Integer; cdecl; static;

    procedure _InitSslCtx;
    procedure _FreeSslCtx;
    procedure _ApplyAlpnSelectCb;

    // https://gitlab.com/freepascal.org/fpc/source/-/issues/40403
    // FPC 컴파일러에 BUG 가 있음: 익명 함수 안에서 inherited 를 사용하여 Self 컨텍스트 객체에 올바르게 접근할 수 없다
    // 다만 별도의 메서드를 정의하여 이 BUG 를 우회할 수 있으며, 아래의 _Connected 와 _Received 가 이를 위해 정의된 것이다
    procedure _Connected(const AConnection: IConnection);
    procedure _Received(const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer);
  protected
    procedure SweepHandshakeTimeouts;   // TLS slowloris: 멈춘 핸드셰이크 종료

    procedure TriggerConnected(const AConnection: IConnection); override;
    procedure TriggerDisconnected(const AConnection: IConnection); override;
    procedure TriggerReceived(const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer); override;

    function CreateConnection(const AOwner: TSocketBase; const AClientSocket: TSocket;
      const AConnectType: TConnectType; const AConnectCb: TConnectionCallback): IConnection; override;
  public
    constructor Create(const AIoThreads: Integer; const ASsl: Boolean); override;
    destructor Destroy; override;
    /// <summary>연결 정리 이전에 핸드셰이크 스윕 타이머를 멈춘다.</summary>
    procedure BeforeDestruction; override;

    /// <summary>Ssl 이 켜져 있을 때만 인증서 버퍼를 SSL_CTX 에 적용한다.</summary>
    procedure SetCertificate(const ACertBuf: Pointer; const ACertBufSize: Integer); overload; override;
    /// <summary>Ssl 이 켜져 있을 때만 개인 키 버퍼를 SSL_CTX 에 적용한다.</summary>
    procedure SetPrivateKey(const APKeyBuf: Pointer; const APKeyBufSize: Integer); overload; override;

    /// <summary>
    ///   클라이언트 TLS 핸드셰이크를 시작한다(csHandshaking 으로 전환 후 ClientHello 송신).
    ///   일반 연결은 TriggerConnected 에서, 프록시 CONNECT 터널은 200 응답 수신 후
    ///   터널이 수립된 시점에 호출된다.
    /// </summary>
    procedure BeginSslHandshake(const AConnection: IConnection);

    /// <summary>
    ///   서버 인증서 검증 활성/비활성(클라이언트용). 활성 시 Windows 시스템 신뢰저장소로
    ///   체인 검증(SSL_VERIFY_PEER) + 연결별 호스트명 검증을 수행한다.
    ///   연결을 시작하기 전에 호출할 것.
    /// </summary>
    procedure SetVerifyCert(const AEnable: Boolean);
    /// <summary>mTLS: 클라이언트 인증서를 요구·검증한다(서버용). ACAPem 은 클라 인증서를
    ///   서명한 CA(PEM). 호출 후 인증서 미제시/검증실패 클라는 핸드셰이크 거부. SSL 소켓에만 유효.</summary>
    procedure RequireClientCert(const ACAPem: string = '');

    /// <summary>이미 연결된 평문(deferred) 연결을 TLS 로 승격(STARTTLS)하기 시작한다. 결과는 연결의 WaitTlsUpgrade 로 기다린다.</summary>
    /// <remarks>주의: Ssl 이 False 인 소켓(TLS 컨텍스트 없음)에서는 ESsl 을 낸다.</remarks>
    procedure UpgradeConnTLS(const AConnection: IConnection);
    /// <summary>
    ///   서버 인증서를 검증할 때 시스템 신뢰 저장소에 더해 믿을 CA(PEM, 여럿 이어 붙여도 된다)를 이 소켓의 TLS 컨텍스트에 더한다.
    ///   시스템 저장소는 건드리지 않는다. Ssl 이 False 이거나 빈 문자열이면 아무 일도 하지 않는다.
    /// </summary>
    /// <remarks>주의: 더하기만 한다. 한 번 더한 CA 는 소켓이 끝날 때까지 남는다.</remarks>
    procedure AddTrustedCa(const ACaPem: string);

    /// <summary>TLS 핸드셰이크 데드라인(ms). 초과 시 연결 종료(느린/부분 핸드셰이크 slowloris 방어).
    ///   0=비활성. 기본 15000. 5초 주기 sweep 으로 점검.</summary>
    property HandshakeTimeoutMs: Int64 read FHandshakeTimeoutMs write FHandshakeTimeoutMs;

    /// <summary>ALPN 프로토콜 광고 목록(예 ['h2','http/1.1']). 빈 배열=ALPN 비활성(기본).
    ///   서버: 우선순위대로 클라의 ALPN 과 매칭해 선택. 클라: TLS ClientHello 에 광고.
    ///   _InitSslCtx 가 적용. 변경은 첫 핸드셰이크 전에 할 것.</summary>
    procedure SetAlpnProtocols(const AProtocols: array of string);
    /// <summary>
    ///   서버 ALPN 선택에서 <b>일반 선택보다 먼저</b> 물을 콜백을 건다(예 ACME tls-alpn-01 의 acme-tls/1).
    ///   콜백이 SSL_TLSEXT_ERR_NOACK 을 돌려주면 SetAlpnProtocols 의 일반 선택으로 넘어간다. nil 이면 뗀다.
    /// </summary>
    /// <remarks>
    ///   주의: SSL_CTX 의 ALPN 콜백은 하나뿐이다 — 이 소켓의 컨텍스트에 SSL_CTX_set_alpn_select_cb 를 직접 걸면
    ///   h2/http/1.1 협상이 사라진다. 끼워 넣을 콜백은 이것으로 건다. AArg 는 소켓이 끝날 때까지 살아 있어야 한다.
    /// </remarks>
    procedure SetAlpnPreSelect(const ACallback: TAlpnSelectCb; const AArg: Pointer);
    /// <summary>해당 연결에서 핸드셰이크 후 협상된 ALPN 프로토콜 문자열(없으면 '').</summary>
    function GetAlpnSelected(const AConnection: IConnection): string;
  end;

implementation

uses
  System.Math;

const
  // SSL_write 한 번에 넘기는 평문 — TLS 레코드 하나(16KB). 재협상으로 다시 쓸 때도 같은 길이로 쓴다
  TLS_RECORD_BYTES = 16 * 1024;
  // 잠금 한 번·BIO_read 한 번·WSASend 한 번에 묶는 평문(레코드 하나만큼 넘을 수 있다)
  TLS_BATCH_BYTES = 64 * 1024;
  // 연결마다 소켓에 넘겨 두는 묶음 수 상한. 큰 송신도 암호문은 약 256KB 까지만 쌓이고 WSASend 도 이만큼만
  // 걸린다 — 한꺼번에 다 암호화해 넘기면 평문만 한 암호문이 더 잡히고, 비페이지 풀이 바닥나 WSAENOBUFS 로 끊긴다.
  // 다음 묶음은 앞 묶음의 송신 완료가 만든다.
  TLS_SEND_WINDOW = 4;

{ TOpenSslConnection }

constructor TOpenSslConnection.Create(const AOwner: TSocketBase;
  const AClientSocket: TSocket; const AConnectType: TConnectType;
  const AConnectedCb: TConnectionCallback);
begin
  inherited Create(AOwner, AClientSocket, AConnectType, AConnectedCb);

  if Ssl then
  begin
    FLock := TSafeObject.Create;
    FSslData := SSL_new(TOpenSslSocket(Owner).FSslCtx);
    if (FSslData = nil) then
    begin
      raise ESsl.CreateFmt('SSL 연결 객체를 만들지 못했습니다: %s', [string.Join('; ', ERR_drain_messages)]);
    end;

    FBIOIn := BIO_new(BIO_s_mem());
    FBIOOut := BIO_new(BIO_s_mem());
    if (FBIOIn = nil) or (FBIOOut = nil) then
    begin
      // SSL_set_bio 전이라 BIO 는 아직 SSL 소유가 아니다 — 따로 해제하고, 필드를 비워
      // 생성자 예외로 불리는 Destroy 가 두 번 해제하지 않게 한다.
      if (FBIOIn <> nil) then
      begin
        BIO_free(FBIOIn);
        FBIOIn := nil;
      end;

      if (FBIOOut <> nil) then
      begin
        BIO_free(FBIOOut);
        FBIOOut := nil;
      end;

      SSL_free(FSslData);
      FSslData := nil;
      raise ESsl.Create('SSL 메모리 BIO 를 만들지 못했습니다.');
    end;

    SSL_set_bio(FSslData, FBIOIn, FBIOOut);

    if (ConnectType = ctAccept) then
    begin
      SSL_set_accept_state(FSslData);   // 서버측 연결
      // 주의: 서버는 재협상을 받지 않는다(TLS 1.2). 받으면 SSL_read 가 재협상을 시작해 끝날 때까지 SSL_write 가
      //   WANT_READ 로 거부되므로, 그 사이의 응답이 조용히 실패하거나 여러 레코드짜리 응답이 중간에 끊긴다.
      //   클라이언트 쪽은 서버가 요구하는 재협상을 따라야 해서 켜지 않는다(DirectSend 가 평문을 미뤄 둔다).
      SSL_set_options(FSslData, SSL_OP_NO_RENEGOTIATION);
    end
    else
    begin
      SSL_set_connect_state(FSslData); // 클라이언트측 연결
    end;

    FSslActive := True;
  end;
end;

function _HostIsIPLiteral(const AHost: string): Boolean;
var
  C: Char;
begin
  // SNI 는 호스트명 전용(IP 리터럴은 보내지 않음). IPv6(':' 포함) 또는 숫자/점만으로 구성된 IPv4 판정
  if (AHost = '') then Exit(False);
  if (Pos(':', AHost) > 0) then Exit(True);
  for C in AHost do
    if not CharInSet(C, ['0'..'9', '.']) then Exit(False);
  Result := True;
end;

procedure TOpenSslConnection.SetConnectHost(const AHost: string);
var
  LHost: RawByteString;
begin
  inherited SetConnectHost(AHost);

  if not Ssl or (ConnectType <> ctConnect) or (FSslData = nil) or (AHost = '') then
    Exit;

  // 주의: IP 리터럴에는 SNI 를 보내지 않지만(RFC 6066) 검사는 건다 — 걸지 않으면 IP SAN 이 없는 인증서도
  //   믿는 CA 가 서명했다는 것만으로 통과한다.
  if _HostIsIPLiteral(AHost) then
  begin
    if TOpenSslSocket(Owner).FVerifyCert then
    begin
      LHost := UTF8Encode(AHost.Trim(['[', ']']));
      // 주소 꼴이 아니라 넣지 못하면 같은 문자열을 이름으로 건다 — 검사를 비워 두지 않으려는 것이다(맞는 SAN 이 없어 거부된다)
      if (X509_VERIFY_PARAM_set1_ip_asc(SSL_get0_param(FSslData), PAnsiChar(LHost)) <> 1) then
      begin
        SSL_set1_host(FSslData, PAnsiChar(LHost));
      end;
    end;

    Exit;
  end;

  // 클라이언트 연결의 TLS 핸드셰이크 전에 SNI/호스트명 검증 설정
  SSL_set_tlsext_host_name(FSslData, AHost);   // SNI

  // 인증서 검증이 켜져 있으면 인증서의 호스트명(SAN/CN) 검증 대상도 지정
  if TOpenSslSocket(Owner).FVerifyCert and Assigned(SSL_set1_host) then
  begin
    LHost := UTF8Encode(AHost);
    SSL_set1_host(FSslData, PAnsiChar(LHost));
  end;
end;

destructor TOpenSslConnection.Destroy;
begin
  if Ssl then
  begin
    // _Lock 으로 보호하여 DirectSend/TriggerReceived/TriggerConnected 가
    // 해제 도중의 FSslData/FBIOIn/FBIOOut 에 접근하지 못하게 한다
    // (SSL_free 는 연결된 BIO 도 함께 해제하므로 use-after-free 를 막아야 한다)
    _Lock;
    try
      if (FSslData <> nil) then
      begin
        // 맺어진 연결이면 close_notify 를 「보냈다」고 표시해 둔다 — 그래야 세션이 캐시에서 빠지지 않아 재개에 쓰인다.
        // 만든 레코드는 보내지 않는다(연결이 이미 끝났다).
        // 주의: 한 번만, 핸드셰이크가 끝난 연결에만 부른다. 핸드셰이크 중이거나 치명 오류가 난 연결(OpenSSL 은
        //   치명 오류 뒤 init 상태로 돌아간다)에 부르면 오류만 쌓이고, 그 오류가 이 스레드의 큐에 남아 다음
        //   SSL_get_error 의 판정을 흐린다. 이미 보냈으면 다시 만들 것이 없다.
        if not FCloseNotifySent and (SSL_is_init_finished(FSslData) = TLS_ST_OK) then
        begin
          ERR_clear_error();
          SSL_shutdown(FSslData);
        end;

        SSL_free(FSslData);
        ERR_clear_error();
        FSslData := nil;
        // SSL_free 가 BIO 도 함께 해제하므로 댕글링 포인터를 nil 로 만든다
        FBIOIn := nil;
        FBIOOut := nil;
      end;
    finally
      _Unlock;
    end;
  end;

  FreeAndNil(FUpgradeEvent);

  inherited Destroy;
end;

procedure TOpenSslConnection.DirectSend(const ABuffer: Pointer;
  const ACount: Integer; const ACallback: TConnectionCallback);
begin
  if not SslActive then
  begin
    _Send(ABuffer, ACount, ACallback);
    Exit;
  end;

  if (ACount <= 0) then
  begin
    if Assigned(ACallback) then
    begin
      ACallback(Self, not IsClosed);
    end;

    Exit;
  end;

  // 주의: 암호화는 대기열을 거친다 — 여러 스레드가 같은 연결에 보내도 들어온 차례대로 레코드가 만들어지고
  //   만든 차례대로 소켓에 넘어간다(레코드 순번이 어긋나면 상대가 bad_record_mac 으로 끊는다).
  _Lock;
  try
    _QueueSend(PByte(ABuffer), ACount, ACallback, False);
    _PumpSend;
  finally
    _Unlock;
  end;
end;

procedure TOpenSslConnection.Close;
begin
  // 주의: 락을 쥔 채 닫으면 끊김 처리(OnDisconnected)가 그 안에서 돌고, 거기서 다른 연결에 보내면 교착한다
  if (FLock <> nil) and _OwnsLock and (RefCount > 0) then
  begin
    var LSelf: IConnection := Self;
    _Defer(
      procedure
      begin
        LSelf.Close;
      end);
    Exit;
  end;

  inherited Close;
end;

procedure TOpenSslConnection._Lock;
begin
  FLock.Enter;
  Inc(FLockDepth);
  if (FLockDepth = 1) then
  begin
    FLockOwner := GetCurrentThreadId;
  end;
end;

procedure TOpenSslConnection._Unlock;
var
  LActions: TArray<TProc>;
  LError: TObject;
begin
  LActions := nil;
  if (FLockDepth = 1) then
  begin
    LActions := FDeferred;
    FDeferred := nil;
    FLockOwner := 0;
  end;

  Dec(FLockDepth);
  FLock.Leave;

  // 소멸 중에는 미룬 일이 없다(송신도 Close 도 하지 않는다) — 있어도 참조를 되살릴 수 없어 부르지 않는다
  if (LActions = nil) or (RefCount <= 0) then
  begin
    Exit;
  end;

  // 하나가 예외를 내도 나머지는 부른다 — 기다리는 송신 쪽이 영영 깨지 않는 일이 없게. 첫 예외만 다시 낸다
  LError := nil;
  for var LAction in LActions do
  begin
    try
      LAction();
    except
      if (LError = nil) then
      begin
        LError := AcquireExceptionObject;
      end
      else
      begin
        _Log('TLS deferred callback raised: %s', [Exception(ExceptObject).Message]);
      end;
    end;
  end;

  if (LError <> nil) then
  begin
    raise LError;
  end;
end;

function TOpenSslConnection._OwnsLock: Boolean;
begin
  Result := (FLockDepth > 0) and (FLockOwner = GetCurrentThreadId);
end;

procedure TOpenSslConnection._Defer(const AAction: TProc);
begin
  FDeferred := FDeferred + [AAction];
end;

procedure TOpenSslConnection._Complete(const ACallback: TConnectionCallback; const ASuccess: Boolean);
var
  LCallback: TConnectionCallback;
  LSuccess: Boolean;
  LSelf: IConnection;
begin
  if not Assigned(ACallback) then
  begin
    Exit;
  end;

  if (FLock = nil) or not _OwnsLock or (RefCount <= 0) then
  begin
    ACallback(Self, ASuccess);
    Exit;
  end;

  LCallback := ACallback;
  LSuccess := ASuccess;
  LSelf := Self;
  _Defer(
    procedure
    begin
      LCallback(LSelf, LSuccess);
    end);
end;

procedure TOpenSslConnection._QueueSend(const ABuffer: PByte; const ACount: Integer;
  const ACallback: TConnectionCallback; const ACloseNotify: Boolean);
var
  LItem: TSendItem;
begin
  LItem.Data := ABuffer;
  LItem.Count := ACount;
  LItem.Offset := 0;
  LItem.CloseNotify := ACloseNotify;
  LItem.Callback := ACallback;
  // 끝에 자리가 없으면 앞의 빈자리를 당기거나 두 배로 늘린다 — 작은 송신이 많이 쌓여도 매번 복사하지 않는다
  if (FSendTail >= Length(FSendItems)) then
  begin
    if (FSendHead > 0) and (FSendHead * 2 >= FSendTail) then
    begin
      Delete(FSendItems, 0, FSendHead);
      Dec(FSendTail, FSendHead);
      FSendHead := 0;
      SetLength(FSendItems, Max(Length(FSendItems), FSendTail + 8));
    end
    else
    begin
      SetLength(FSendItems, Max(8, Length(FSendItems) * 2));
    end;
  end;

  FSendItems[FSendTail] := LItem;
  Inc(FSendTail);
end;

procedure TOpenSslConnection._PopSendItem;
begin
  FSendItems[FSendHead].Callback := nil;
  Inc(FSendHead);
  if (FSendHead >= FSendTail) then
  begin
    FSendHead := 0;
    FSendTail := 0;
    // 크게 늘었던 자리는 놓는다
    if (Length(FSendItems) > 64) then
    begin
      FSendItems := nil;
    end;
  end;
end;

procedure TOpenSslConnection._PumpSend;
var
  LBatchBytes, LToWrite, LRetCode: Integer;
  LCallbacks: TArray<TConnectionCallback>;
  LCipher: TBytes;
  LWait, LFail, LFatal: Boolean;
  LItem: ^TSendItem;
begin
  while (FSendHead < FSendTail) and (FSendInFlight < TLS_SEND_WINDOW) do
  begin
    if FSendBroken or (FSslData = nil) then
    begin
      _FailQueuedSends;
      Exit;
    end;

    LBatchBytes := 0;
    LCallbacks := nil;
    LWait := False;
    LFail := False;
    LFatal := False;

    while (LBatchBytes < TLS_BATCH_BYTES) and (FSendHead < FSendTail) do
    begin
      LItem := @FSendItems[FSendHead];
      if LItem.CloseNotify then
      begin
        if not FCloseNotifySent then
        begin
          FCloseNotifySent := True;
          ERR_clear_error();
          // close_notify 를 만든다. 상대 것을 아직 못 받았으면 0, 받았으면 1 이다 — 어느 쪽이든 보낼 것은 같아 반환값은 보지 않는다
          SSL_shutdown(FSslData);
          ERR_clear_error();
        end;

        if Assigned(LItem.Callback) then
        begin
          LCallbacks := LCallbacks + [LItem.Callback];
        end;

        _PopSendItem;
        Continue;
      end;

      LToWrite := Min(LItem.Count - LItem.Offset, TLS_RECORD_BYTES);
      LRetCode := _SSL_write(LItem.Data + LItem.Offset, LToWrite);
      if (LRetCode <= 0) then
      begin
        // 주의: 재시도하지 않는다. 출력이 메모리 BIO 라 WANT_WRITE 는 나지 않고, WANT_READ 는
        //   「상대 데이터가 더 와야 진행된다」(재협상·핸드셰이크 미완료)는 뜻인데 그 데이터는
        //   이 락을 기다리는 TriggerReceived 가 넣는다. 락을 쥔 채 다시 부르면 같은 답만
        //   영원히 받으며 수신 스레드까지 묶는다.
        //   맺어진 연결에서 상대가 시작한 재협상(TLS 1.2 HelloRequest)을 기다리는 것이면 대기열을 그대로 두고,
        //   재협상이 끝나면 수신 경로가 이어서 보낸다.
        if (ConnectStatus = csConnected)
          and (_SSL_get_error(LRetCode) = SSL_ERROR_WANT_READ) and (SSL_in_init(FSslData) = 1) then
        begin
          ERR_clear_error();
          LWait := True;
        end
        else
        begin
          LFatal := _SSL_print_error(LRetCode, 'SSL_write');
          LFail := True;
        end;

        Break;
      end;

      Inc(LItem.Offset, LRetCode);
      Inc(LBatchBytes, LRetCode);
      if (LItem.Offset >= LItem.Count) then
      begin
        if Assigned(LItem.Callback) then
        begin
          LCallbacks := LCallbacks + [LItem.Callback];
        end;

        _PopSendItem;
      end;
    end;

    // 실패했어도 읽는다 — SSL 이 이미 만든 레코드(핸드셰이크·alert)는 보내야 상대와 상태가 맞는다.
    // 주의: 레코드를 만든 <b>같은 임계영역에서</b> 소켓에 넘긴다. 락을 풀고 넘기면 나중에 만든 레코드
    //   (수신 경로의 KeyUpdate 응답 등)가 먼저 나갈 수 있다.
    LCipher := _BIO_read;
    if (LCipher <> nil) or (LCallbacks <> nil) then
    begin
      _PostBatch(LCipher, LCallbacks);
    end;

    if LFail then
    begin
      LItem := @FSendItems[FSendHead];
      if not LFatal then
      begin
        _Log('SSL_write 가 상대 데이터를 기다려야 해 진행하지 못했습니다 — 송신 실패로 처리합니다.');
      end;

      // 앞 레코드가 이미 나갔으면 스트림 중간이 빠진 것이라 이어 쓸 수 없다
      if LFatal or (LItem.Offset > 0) then
      begin
        FSendBroken := True;
        _FailQueuedSends;
        Close;
        Exit;
      end;

      // 한 바이트도 쓰지 못했다(핸드셰이크 중 등) — 이 송신만 실패로 돌려주고 다음 것을 이어 간다
      var LFailed: TArray<TConnectionCallback> := nil;
      if Assigned(LItem.Callback) then
      begin
        LFailed := [LItem.Callback];
      end;

      _PopSendItem;
      if (LFailed <> nil) then
      begin
        _PostBatch(nil, LFailed, False);
      end;

      Continue;
    end;

    if LWait then
    begin
      Exit;
    end;
  end;
end;

procedure TOpenSslConnection._PostBatch(const ACipher: TBytes;
  const ACallbacks: TArray<TConnectionCallback>; const ASuccess: Boolean);
var
  LBatch: TSendBatch;
  LSeq: Int64;
begin
  LSeq := FBatchBaseSeq + (Length(FBatches) - FBatchHead);
  LBatch.Callbacks := ACallbacks;
  LBatch.Done := (ACipher = nil);
  LBatch.Success := ASuccess;
  FBatches := FBatches + [LBatch];

  if (ACipher = nil) then
  begin
    _DrainBatches;
    Exit;
  end;

  Inc(FSendInFlight);
  if (FSendInFlight > FSendInFlightPeak) then
  begin
    FSendInFlightPeak := FSendInFlight;
  end;

  _Send(ACipher,
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      _BatchDone(LSeq, ASuccess);
    end);
end;

procedure TOpenSslConnection._BatchDone(const ASeq: Int64; const ASuccess: Boolean);
var
  LIndex: Integer;
begin
  _Lock;
  try
    Dec(FSendInFlight);
    LIndex := FBatchHead + Integer(ASeq - FBatchBaseSeq);
    if (LIndex >= FBatchHead) and (LIndex < Length(FBatches)) then
    begin
      FBatches[LIndex].Done := True;
      FBatches[LIndex].Success := ASuccess;
    end;

    // 묶음 하나가 못 나갔으면 뒤의 레코드는 순번이 어긋난다 — 남은 평문은 실패로 돌려주고 닫는다
    if not ASuccess and not FSendBroken then
    begin
      FSendBroken := True;
      _FailQueuedSends;
      Close;
    end;

    _DrainBatches;
    _PumpSend;
  finally
    _Unlock;
  end;
end;

procedure TOpenSslConnection._DrainBatches;
begin
  while (FBatchHead < Length(FBatches)) and FBatches[FBatchHead].Done do
  begin
    for var LCallback in FBatches[FBatchHead].Callbacks do
    begin
      _Complete(LCallback, FBatches[FBatchHead].Success);
    end;

    FBatches[FBatchHead].Callbacks := nil;
    Inc(FBatchHead);
    Inc(FBatchBaseSeq);
  end;

  if (FBatchHead >= Length(FBatches)) then
  begin
    FBatches := nil;
    FBatchHead := 0;
  end
  else
  if (FBatchHead >= 64) then
  begin
    Delete(FBatches, 0, FBatchHead);
    FBatchHead := 0;
  end;
end;

procedure TOpenSslConnection._FailQueuedSends;
var
  LFailed: TArray<TConnectionCallback>;
begin
  LFailed := nil;
  for var I := FSendHead to FSendTail - 1 do
  begin
    if Assigned(FSendItems[I].Callback) then
    begin
      LFailed := LFailed + [FSendItems[I].Callback];
    end;
  end;

  FSendItems := nil;
  FSendHead := 0;
  FSendTail := 0;
  if (LFailed <> nil) then
  begin
    _PostBatch(nil, LFailed, False);
  end;
end;

function TOpenSslConnection._BIO_pending: Integer;
begin
  if (FBIOOut = nil) then Exit(0);
  Result := BIO_pending(FBIOOut);
end;

function TOpenSslConnection._BIO_read(Buf: Pointer; Len: Integer): Integer;
begin
  if (FBIOOut = nil) then Exit(-1);
  ERR_clear_error();
  Result := BIO_read(FBIOOut, Buf, Len);
end;

function TOpenSslConnection._BIO_read: TBytes;
const
  BIO_READ_HARD_CAP = 64 * 1024 * 1024;
var
  LPending, LReadedCount, LRetCode: Integer;
begin
  Result := nil;

  // pending 으로 정확 크기 알 수 있음 → 한 번에 SetLength + 단일 BIO_read. O(n²) 재할당 제거.
  LPending := _BIO_pending;
  if (LPending <= 0) then Exit;
  if (LPending > BIO_READ_HARD_CAP) then LPending := BIO_READ_HARD_CAP;
  SetLength(Result, LPending);

  LReadedCount := 0;
  while (LReadedCount < LPending) do
  begin
    LRetCode := _BIO_read(PByte(@Result[LReadedCount]), LPending - LReadedCount);
    if (LRetCode <= 0) then
    begin
      _SSL_print_error(LRetCode, 'BIO_read');
      Break;
    end;
    Inc(LReadedCount, LRetCode);
  end;

  // pending 이 또 있으면(상한 도달 또는 미처리분) — 다음 IO 사이클에서 처리.
  if (LReadedCount <> LPending) then
    SetLength(Result, LReadedCount);
end;

function TOpenSslConnection._BIO_write(Buf: Pointer; Len: Integer
  ): Integer;
begin
  if (FBIOIn = nil) then Exit(-1);
  ERR_clear_error();
  Result := BIO_write(FBIOIn, Buf, Len);
end;

function TOpenSslConnection._SSL_pending: Integer;
begin
  if (FSslData = nil) then Exit(0);
  Result := SSL_pending(FSslData);
end;

function TOpenSslConnection._SSL_read(Buf: Pointer; Len: Integer): Integer;
begin
  if (FSslData = nil) then Exit(-1);
  // 주의: 큐에 남은 옛 오류가 있으면 SSL_get_error 가 이번 결과를 SSL_ERROR_SSL(치명)로 오판한다.
  //   SSL_write·SSL_do_handshake·BIO_read/write 앞도 같은 까닭이다.
  ERR_clear_error();
  Result := SSL_read(FSslData, Buf, Len);
end;

function TOpenSslConnection._SSL_read(out AFatal: Boolean): TBytes;
const
  // SSL_read 는 한 번에 레코드 하나(평문 최대 16KB)까지만 돌려준다 — 남은 자리가 이보다 작으면 넓힌다
  MIN_SLICE = 16 * 1024;
  // 단일 호출에서 메모리를 소진하지 않도록 결과 버퍼 상한을 둔다(OOM 방지)
  SSL_READ_MAX = 64 * 1024 * 1024;
var
  LReadedCount, LRetCode, LCapacity: Integer;
begin
  LReadedCount := 0;
  AFatal := False;

  // 평문은 그것을 실어 온 암호문보다 길지 않다 — 아직 풀지 않은 암호문(입력 BIO)과 풀어 두고 못 읽은
  // 평문(SSL_pending)을 합친 만큼 한 번에 잡는다. 조금씩 늘리면 늘릴 때마다 앞의 것을 다시 복사한다.
  LCapacity := _SSL_pending;
  if (FBIOIn <> nil) then
  begin
    Inc(LCapacity, BIO_pending(FBIOIn));
  end;

  if (LCapacity < MIN_SLICE) then
  begin
    LCapacity := MIN_SLICE;
  end;

  if (LCapacity > SSL_READ_MAX) then
  begin
    LCapacity := SSL_READ_MAX;
  end;

  SetLength(Result, LCapacity);

  while True do
  begin
    // 상한을 초과하면 더 읽지 않고 중단한다(다음 수신 이벤트에서 이어서 처리)
    if (LReadedCount >= SSL_READ_MAX) then
      Break;

    // 어림이 모자라면(재협상 등) 두 배로 넓힌다
    if (Length(Result) - LReadedCount < MIN_SLICE) and (Length(Result) < SSL_READ_MAX) then
    begin
      LCapacity := Length(Result) * 2;
      if (LCapacity > SSL_READ_MAX) then
      begin
        LCapacity := SSL_READ_MAX;
      end;

      SetLength(Result, LCapacity);
    end;

    // 복호화된 데이터를 읽는다
    // 핸드셰이크가 완료되지 않았으면 SSL_read 는 항상 -1 을 반환한다
    LRetCode := _SSL_read(PByte(@Result[LReadedCount]), Length(Result) - LReadedCount);

    if (LRetCode <= 0) then
    begin
      // 주의: 상대가 close_notify 앞에 user_canceled 경고를 보내면(TLS 1.3 에서 Java JSSE 가 닫을 때) OpenSSL 은
      //   close_notify 를 받아 두고도 SSL_ERROR_SYSCALL 을 돌려준다. 받은 종료 표시(SSL_RECEIVED_SHUTDOWN)로 가려
      //   정상 종료로 다룬다 — 치명으로 다루면 같은 묶음에 실려 온 마지막 응답(POP3 QUIT 의 +OK)을 잃는다.
      var LError := _SSL_get_error(LRetCode);
      if (LError = SSL_ERROR_ZERO_RETURN)
        or ((LError = SSL_ERROR_SYSCALL) and Assigned(SSL_get_shutdown)
          and ((SSL_get_shutdown(FSslData) and SSL_RECEIVED_SHUTDOWN) <> 0)) then
      begin
        ERR_clear_error();
        FCloseNotifyReceived := True;
      end
      else
      begin
        // close_notify 말고 치명 오류(MAC 불일치·잘못된 레코드·재협상 실패 등)면 이 연결은 더 쓸 수 없다
        AFatal := _SSL_print_error(LRetCode, 'SSL_read');
      end;

      Break;
    end;

    Inc(LReadedCount, LRetCode);
  end;

  // 길이를 맞추는 것은 끝에서 한 번이다
  SetLength(Result, LReadedCount);
end;

function TOpenSslConnection._SSL_write(Buf: Pointer; Len: Integer
  ): Integer;
begin
  if (FSslData = nil) then Exit(-1);
  ERR_clear_error();
  Result := SSL_write(FSslData, Buf, Len);
end;

function TOpenSslConnection._SSL_do_handshake: Integer;
begin
  if (FSslData = nil) then Exit(-1);
  ERR_clear_error();
  Result := SSL_do_handshake(FSslData);
end;

function TOpenSslConnection._SSL_is_init_finished: Integer;
begin
  if (FSslData = nil) then Exit(0);
  Result := SSL_is_init_finished(FSslData);
end;

function TOpenSslConnection._SSL_get_error(const ARetCode: Integer): Integer;
begin
  if (FSslData = nil) then Exit(SSL_ERROR_SSL);
  Result := SSL_get_error(FSslData, ARetCode);
end;

function TOpenSslConnection._SSL_print_error(const ARetCode: Integer; const ATitle: string): Boolean;
begin
  var LError := _SSL_get_error(ARetCode);
  Result := SSL_is_fatal_error(LError);
  if not Result then
  begin
    Exit;
  end;

  // SSL_get_error 가 큐를 먼저 봐야 하므로 비우기는 그 뒤다. 비우지 않으면 다음 호출의 사유로 섞인다
  var LMessages := ERR_drain_messages;

  // 상대의 close_notify 는 정상 종료다 — 더 쓸 수 없으니 치명으로 돌려주되 오류로 적지는 않는다
  if (LError = SSL_ERROR_ZERO_RETURN) then
  begin
    Exit;
  end;

  // 콘솔 빌드에서만 출력하면 서비스/GUI 빌드에서 진단 정보가 사라지므로 _Log 로 보낸다
  _Log('%s 실패: %s(%d)', [ATitle, SSL_error_message(LError), LError]);
  for var LMessage in LMessages do
  begin
    _Log('%s: %s', [ATitle, LMessage]);
  end;
end;

procedure TOpenSslConnection._SendAndClose(const AData: TBytes);
begin
  if (AData = nil) then
  begin
    Close;
    Exit;
  end;

  // 바로 닫으면 큐에 든 alert 가 버려지므로 송신이 끝난 뒤 닫는다
  _Send(AData,
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      AConnection.Close;
    end);
end;

procedure TOpenSslConnection._FailPendingWrites;
begin
  if (FLock = nil) then
  begin
    Exit;
  end;

  // 콜백은 _Unlock 이 락을 놓은 뒤, 앞서 넘긴 묶음의 콜백 다음에 부른다
  _Lock;
  try
    FSendBroken := True;
    _FailQueuedSends;
  finally
    _Unlock;
  end;
end;

procedure TOpenSslConnection._HandlePeerClose;
var
  LReply: Boolean;
begin
  LReply := False;
  _Lock;
  try
    if FCloseNotifyReceived and not FPeerCloseHandled and not FHandshakeFlushing then
    begin
      FPeerCloseHandled := True;
      LReply := True;
    end;
  finally
    _Unlock;
  end;

  // 상대가 다 보냈다 — 그때까지의 데이터는 이미 올렸다. close_notify 로 답하고 닫는다.
  // 주의: 답하지 않으면 양방향 종료를 기다리는 상대(vsftpd 의 FTPS 데이터 연결)가 연결을 닫지 않아 EOF 가 오지 않는다.
  if LReply then
  begin
    SendCloseNotify(
      procedure(const AConn: IConnection; const ASuccess: Boolean)
      begin
        AConn.Close;
      end);
  end;
end;

procedure TOpenSslConnection._Send(const ABuffer: Pointer;
  const ACount: Integer; const ACallback: TConnectionCallback);
var
  LCallback: TConnectionCallback;
begin
  if not Assigned(ACallback) or (FLock = nil) or not _OwnsLock then
  begin
    inherited DirectSend(ABuffer, ACount, ACallback);
    Exit;
  end;

  // 주의: 소켓 계층은 넘기지 못하면 콜백을 그 자리에서 부른다 — 락을 쥔 채 불리면 락을 놓은 뒤로 미룬다
  LCallback := ACallback;
  inherited DirectSend(ABuffer, ACount,
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      _Complete(LCallback, ASuccess);
    end);
end;

procedure TOpenSslConnection._Send(const ABytes: TBytes;
  const ACallback: TConnectionCallback);
var
  LBytes: TBytes;
begin
  if (ABytes = nil) then
  begin
    _Complete(ACallback, False);
    Exit;
  end;

  LBytes := ABytes;
  _Send(@LBytes[0], Length(LBytes),
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      LBytes := nil;

      if Assigned(ACallback) then
        ACallback(AConnection, ASuccess);
    end);
end;

procedure TOpenSslConnection.RawSend(const ABytes: TBytes;
  const ACallback: TConnectionCallback);
begin
  // _Send 는 베이스(TConnectionBase) DirectSend 로 평문 전송하므로 SSL 암호화를 우회한다
  _Send(ABytes, ACallback);
end;

function TOpenSslConnection.SslActive: Boolean;
begin
  Result := Ssl and FSslActive;
end;

procedure TOpenSslConnection.SetSslDeferred;
begin
  FSslActive := False;
end;

procedure TOpenSslConnection.BeginTlsUpgrade;
begin
  if (FUpgradeEvent = nil) then
    FUpgradeEvent := TEvent.Create(nil, True, False, '')
  else
    FUpgradeEvent.ResetEvent;

  AtomicExchange(FUpgradeResult, 0);
  FUpgrading := True;
  FSslActive := True;
end;

procedure TOpenSslConnection.SignalTlsUpgraded;
begin
  FUpgrading := False;
  ConnectStatus := csConnected;

  if (AtomicCmpExchange(FUpgradeResult, 1, 0) = 0) and (FUpgradeEvent <> nil) then
    FUpgradeEvent.SetEvent;
end;

procedure TOpenSslConnection.AbortTlsUpgrade;
begin
  // 주의: FUpgrading 은 내리지 않는다 — 「이 핸드셰이크는 승격이다」는 표시라, 내리면 늦게 끝난 핸드셰이크가
  //   _Connected 로 가서 연결됨을 두 번 올린다.
  if not FUpgrading then
    Exit;

  if (AtomicCmpExchange(FUpgradeResult, -1, 0) = 0) and (FUpgradeEvent <> nil) then
    FUpgradeEvent.SetEvent;
end;

function TOpenSslConnection.WaitTlsUpgrade(const ATimeoutMs: Integer; out ATimedOut: Boolean): Boolean;
var
  LWait: TWaitResult;
begin
  ATimedOut := False;
  if (FUpgradeEvent = nil) then
    Exit(False);

  if (ATimeoutMs <= 0) then
    LWait := FUpgradeEvent.WaitFor(INFINITE)
  else
    LWait := FUpgradeEvent.WaitFor(Cardinal(ATimeoutMs));

  // 주의: 시한을 넘긴 뒤에는 늦게 끝난 핸드셰이크를 성공으로 치지 않는다 — 결과를 실패로 못 박는다.
  //   부른 쪽이 False 를 받고 떠난 연결이 뒤늦게 TLS 가 되면 그 위의 평문 가정이 어긋난다.
  if (LWait <> wrSignaled) then
    ATimedOut := (AtomicCmpExchange(FUpgradeResult, -1, 0) = 0);

  Result := (AtomicCmpExchange(FUpgradeResult, 0, 0) = 1);
end;

procedure TOpenSslConnection.SendCloseNotify(const ACallback: TConnectionCallback);
var
  LQueued: Boolean;
begin
  LQueued := False;
  if SslActive and (ConnectStatus = csConnected) then
  begin
    _Lock;
    try
      // 주의: 송신 대기열 끝에 선다 — 앞서 보내기로 한 평문이 다 나간 뒤에 close_notify 가 나가야 한다.
      //   이미 보냈어도 대기열에 남은 것이 있으면 그 뒤에 콜백을 부른다(FIN 을 그 안에서 보내는 쪽이 있다)
      if (FSslData <> nil) and (not FCloseNotifySent or (FSendHead < FSendTail)) then
      begin
        _QueueSend(nil, 0, ACallback, True);
        LQueued := True;
        _PumpSend;
      end;
    finally
      _Unlock;
    end;
  end;

  if not LQueued and Assigned(ACallback) then
    ACallback(Self, True);
end;

{ TOpenSslSocket }

constructor TOpenSslSocket.Create(const AIoThreads: Integer; const ASsl: Boolean);
begin
  inherited Create(AIoThreads, ASsl);

  if Ssl then
  begin
    TSSLTools.LoadSSL;
    _InitSslCtx;

    // 멈춘(느린/부분) TLS 핸드셰이크를 5초 주기로 정리(TLS slowloris 방어)
    FHandshakeTimeoutMs := 15000;
    FHsSweepTimer := TTimerQueue.New(5000, SweepHandshakeTimeouts);
  end;
end;

procedure TOpenSslSocket.BeforeDestruction;
begin
  // sweep 정지를 '연결 정리(StopLoop=inherited BeforeDestruction)보다 먼저' 수행한다.
  // RTL 은 BeforeDestruction 을 destructor 체인보다 먼저 호출하므로, 여기서 제거해야
  // CloseAll 이전에 sweep 이 멈춘다(Remove 는 실행 중 콜백 완료까지 대기 → freed 접근 방지).
  if (FHsSweepTimer <> nil) then
  begin
    TTimerQueue.Remove(FHsSweepTimer);
    FHsSweepTimer := nil;
  end;

  inherited BeforeDestruction;   // → StopLoop(CloseAll + IO 스레드 종료)
end;

destructor TOpenSslSocket.Destroy;
begin
  // BeforeDestruction 에서 이미 제거됨(여기는 멱등 가드).
  if (FHsSweepTimer <> nil) then
  begin
    TTimerQueue.Remove(FHsSweepTimer);
    FHsSweepTimer := nil;
  end;

  inherited Destroy;

  if Ssl then
  begin
    _FreeSslCtx;
    TSSLTools.UnloadSSL;
  end;
end;

procedure TOpenSslSocket.SweepHandshakeTimeouts;
var
  LConns: TArray<IConnection>;
  LConn: IConnection;
  LObj: TOpenSslConnection;
  LNow: Int64;
  LStart: Int64;
begin
  if (FHandshakeTimeoutMs <= 0) then Exit;
  LNow := GetTickCount64;
  LConns := Connections;
  for LConn in LConns do
  begin
    if (LConn.ConnectStatus <> csHandshaking) then Continue;
    LObj := LConn as TOpenSslConnection;
    LStart := AtomicCmpExchange(LObj.FHandshakeStartTick, 0, 0);   // 핸드셰이크 시작 tick(원자 읽기)
    if (LStart <> 0) and (LNow - LStart > FHandshakeTimeoutMs) then
      LConn.Close;   // 데드라인 초과 → 종료(TLS slowloris). Disconnect 로는 상대가 닫을 때까지 남는다
  end;
end;

function TOpenSslSocket.CreateConnection(const AOwner: TSocketBase;
  const AClientSocket: TSocket; const AConnectType: TConnectType;
  const AConnectCb: TConnectionCallback): IConnection;
begin
  Result := TOpenSslConnection.Create(AOwner, AClientSocket, AConnectType, AConnectCb);
end;

class function TOpenSslSocket.AlpnSelectCb(s: PSSL; var outp: PByte; var outlen: Byte;
  const inp: PByte; inlen: Cardinal; arg: Pointer): Integer;
var
  LSelf: TOpenSslSocket;
  LPreferred: TBytes;
  LCli: PByte;
  LCliEnd: NativeInt;
  LSrvLen, I, J: Integer;
  LMatched: Boolean;
begin
  // 서버 선호 순서대로 FAlpnProtocols 를 돌며 클라이언트 ALPN 리스트(inp/inlen, wire) 에서 매칭.
  // 매칭 성공 시 outp 를 클라 버퍼 내부 시작 지점, outlen 을 그 프로토콜 길이로 설정하고 OK.
  Result := SSL_TLSEXT_ERR_NOACK;
  LSelf := TOpenSslSocket(arg);
  if (LSelf <> nil) and Assigned(LSelf.FAlpnPreSelect) then
  begin
    Result := LSelf.FAlpnPreSelect(s, outp, outlen, inp, inlen, LSelf.FAlpnPreSelectArg);
    if (Result <> SSL_TLSEXT_ERR_NOACK) then
    begin
      Exit;
    end;
  end;

  if (LSelf = nil) or (Length(LSelf.FAlpnProtocols) = 0) or (inp = nil) or (inlen = 0) then Exit;

  for I := 0 to High(LSelf.FAlpnProtocols) do
  begin
    LPreferred := TEncoding.ASCII.GetBytes(LSelf.FAlpnProtocols[I]);
    if (Length(LPreferred) = 0) then Continue;
    LCli := inp;
    LCliEnd := NativeInt(inp) + NativeInt(inlen);
    while (NativeInt(LCli) < LCliEnd) do
    begin
      LSrvLen := LCli^;
      Inc(LCli);
      // 잘린/악의적 wire 가드: 길이 바이트 뒤에 LSrvLen 바이트가 실제로 남아 있는지 확인.
      if (NativeInt(LCli) + LSrvLen > LCliEnd) then Break;
      if (LSrvLen = Length(LPreferred)) then
      begin
        LMatched := True;
        for J := 0 to LSrvLen - 1 do
          if ((LCli + J)^ <> LPreferred[J]) then
          begin
            LMatched := False;
            Break;
          end;
        if LMatched then
        begin
          outp := LCli;             // 클라 버퍼 내부 시작 지점
          outlen := Byte(LSrvLen);
          Exit(SSL_TLSEXT_ERR_OK);
        end;
      end;
      Inc(LCli, LSrvLen);
    end;
  end;
end;

procedure TOpenSslSocket.SetAlpnProtocols(const AProtocols: array of string);
var
  I: Integer;
begin
  SetLength(FAlpnProtocols, Length(AProtocols));
  for I := 0 to High(AProtocols) do
    FAlpnProtocols[I] := AProtocols[I];

  // 컨텍스트가 이미 생성됐다면 즉시 적용(다음 핸드셰이크부터 반영)
  if (FSslCtx <> nil) and (Length(FAlpnProtocols) > 0) then
  begin
    FAlpnWire := EncodeAlpnList(FAlpnProtocols);
    if Assigned(SSL_CTX_set_alpn_protos) and (Length(FAlpnWire) > 0) then
      SSL_CTX_set_alpn_protos(FSslCtx, @FAlpnWire[0], Length(FAlpnWire));
  end;

  _ApplyAlpnSelectCb;
end;

procedure TOpenSslSocket.SetAlpnPreSelect(const ACallback: TAlpnSelectCb; const AArg: Pointer);
begin
  FAlpnPreSelectArg := AArg;
  FAlpnPreSelect := ACallback;
  _ApplyAlpnSelectCb;
end;

procedure TOpenSslSocket._ApplyAlpnSelectCb;
begin
  // 일반 선택 목록이나 앞선 콜백 중 하나라도 있으면 소켓의 선택 콜백을 건다(앞선 콜백은 그 안에서 먼저 불린다)
  if (FSslCtx = nil) or not Assigned(SSL_CTX_set_alpn_select_cb) then
  begin
    Exit;
  end;

  if (Length(FAlpnProtocols) > 0) or Assigned(FAlpnPreSelect) then
  begin
    SSL_CTX_set_alpn_select_cb(FSslCtx, @TOpenSslSocket.AlpnSelectCb, Self);
  end;
end;

function TOpenSslSocket.GetAlpnSelected(const AConnection: IConnection): string;
begin
  Result := '';
  if (AConnection = nil) then Exit;
  Result := AlpnNegotiated((AConnection as TOpenSslConnection).FSslData);
end;

procedure TOpenSslSocket._InitSslCtx;
begin
  if (FSslCtx <> nil) then Exit;

  // SSL/TLS 컨텍스트 객체 생성
  // 여기서는 TLS_method() 를 사용하며, 이 메서드는 프로그램이 지원 가능한 최고 버전의 TLS 를 자동으로 협상하도록 한다
  FSslCtx := TSSLTools.NewCTX(TLS_method());

  // 인증서 검증 방식 설정
  // SSL_VERIFY_NONE 인증서 검증을 하지 않음, 즉 서버의 인증서를 검증하지 않는다
  // SSL_VERIFY_PEER 서버의 인증서를 검증하지만 인증서의 유효성을 강제하지는 않는다(인증서 검증에 실패해도 연결을 허용한다).
  // SSL_VERIFY_FAIL_IF_NO_PEER_CERT 서버에 인증서 제공을 요구하고 그 유효성을 검증한다. 서버가 인증서를 제공하지 않거나 인증서 검증에 실패하면 연결이 실패한다.
  // SSL_VERIFY_CLIENT_ONCE 클라이언트에 대해 인증서 검증을 한 번만 수행하고 추가 검증은 하지 않는다. 보통 SSL_VERIFY_PEER 와 함께 사용한다.
  // 이 옵션들은 필요에 따라 조합하여 사용하여 특정한 인증서 검증 요구사항을 충족할 수 있다.
  SSL_CTX_set_verify(FSslCtx, SSL_VERIFY_NONE, nil);

  // 동작 모드 설정
  // SSL_MODE_ENABLE_PARTIAL_WRITE: 부분 쓰기 모드를 활성화한다. 이 모드에서는 SSL_write 가 블로킹 없이 데이터를 부분적으로 쓸 수 있어 논블로킹 I/O 작업에 적합하다.
  // SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER: 이동 가능한 쓰기 버퍼를 허용한다. 이 모드에서는 연결을 다시 초기화하지 않고도 서로 다른 쓰기 버퍼로 SSL_write 를 반복 호출할 수 있다.
  // SSL_MODE_AUTO_RETRY: 자동 재시도. 이 모드에서는 OpenSSL 이 핸드셰이크 작업 등 재시도 가능한 작업을 애플리케이션의 명시적 재시도 없이 자동으로 처리한다.
  // SSL_MODE_NO_AUTO_CHAIN: 자동 인증서 체인을 비활성화한다. 이 모드에서는 OpenSSL 이 인증서 체인을 자동으로 구성하지 않으므로 애플리케이션이 인증서 체인을 명시적으로 설정해야 한다.
  // SSL_MODE_RELEASE_BUFFERS: 연결이 쉬는 동안(처리할 레코드가 없을 때) 읽기·쓰기 레코드 버퍼(약 34KB)를 놓았다가 다음 레코드에서 다시 잡는다. 쉬는 연결이 많은 서버의 메모리를 줄인다.
  // SSL_MODE_ENABLE_FALSE_START: False Start 모드를 활성화한다. False Start 는 클라이언트가 서버의 확인을 기다리지 않고 데이터 전송을 시작하도록 허용하여 연결 수립을 가속하는 최적화 기법이다.
  // 이 모드 옵션들은 필요에 따라 조합하여 사용하여 특정한 SSL/TLS 연결 요구사항을 충족할 수 있다.
  // ACCEPT_MOVING_WRITE_BUFFER 를 켜는 까닭: 재협상을 기다린 평문은 나중에 다른 호출에서 다시 쓴다(_PumpSend 참조).
  SSL_CTX_set_mode(FSslCtx, SSL_MODE_AUTO_RETRY or SSL_MODE_RELEASE_BUFFERS or SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER);

  // 주의: 세션 ID 컨텍스트를 비워 두면 SSL_VERIFY_PEER 인 서버(RequireClientCert)가 세션 재개 요청을 받는 순간
  //   internal_error 로 핸드셰이크를 끊는다(SSL_R_SESSION_ID_CONTEXT_UNINITIALIZED). 컨텍스트마다 다른 값을 줘
  //   다른 소켓이 만든 세션으로는 재개하지 않게 한다. SSL_new 가 복사해 가므로 연결을 만들기 전에 정한다.
  var LSidCtx := TEncoding.ASCII.GetBytes(Format('SCNet%.16x', [NativeUInt(Self)]));
  SSL_CTX_set_session_id_context(FSslCtx, @LSidCtx[0], Length(LSidCtx));

  {$region '최신 암호화 스위트로 암호화'}
  // 최소 프로토콜 버전을 TLS 1.2 로 명시(SSLv2/3, TLS1.0/1.1 비활성과 동일 효과이며
  // OpenSSL 권장 API). 최대는 TLS_method() 가 자동으로 최신(TLS 1.3)까지 협상
  SSL_CTX_set_min_proto_version(FSslCtx, TLS1_2_VERSION);

  // 서버 선호에 따라 암호화 스위트를 선택한다
  SSL_CTX_set_options(FSslCtx, SSL_OP_CIPHER_SERVER_PREFERENCE);

  // TLS 1.3 암호군은 set_cipher_list 가 아니라 set_ciphersuites 로 제어된다
  if Assigned(SSL_CTX_set_ciphersuites) then
    SSL_CTX_set_ciphersuites(FSslCtx,
      'TLS_AES_256_GCM_SHA384:' +
      'TLS_CHACHA20_POLY1305_SHA256:' +
      'TLS_AES_128_GCM_SHA256'
    );

  // TLS 1.2 이하 암호화 스위트의 사용 순서 설정
  SSL_CTX_set_cipher_list(FSslCtx,
    // from nodejs(node_constants.h)
    // #define DEFAULT_CIPHER_LIST_CORE
    'ECDHE-RSA-AES128-GCM-SHA256:' +
    'ECDHE-ECDSA-AES128-GCM-SHA256:' +
    'ECDHE-RSA-AES256-GCM-SHA384:' +
    'ECDHE-ECDSA-AES256-GCM-SHA384:' +
    'DHE-RSA-AES128-GCM-SHA256:' +
    'ECDHE-RSA-AES128-SHA256:' +
    'DHE-RSA-AES128-SHA256:' +
    'ECDHE-RSA-AES256-SHA384:' +
    'DHE-RSA-AES256-SHA384:' +
    'ECDHE-RSA-AES256-SHA256:' +
    'DHE-RSA-AES256-SHA256:' +
    'HIGH:' +
    '!aNULL:' +
    '!eNULL:' +
    '!EXPORT:' +
    '!DES:' +
    '!RC4:' +
    '!MD5:' +
    '!PSK:' +
    '!SRP:' +
    '!CAMELLIA'
  );

  // 주의: SSL_CTX_set_tmp_ecdh(P-256) 를 부르지 않는다. 3.x 에서 그 호출은 supported groups 를
  //   P-256 하나로 줄여 X25519 가 빠진다. 곡선은 OpenSSL 기본 목록(X25519 우선)에 맡긴다.
  {$endregion}

  // ALPN(RFC 7301) — h2/http/1.1 등 차상위 프로토콜 협상.
  // 클라(SSL_CTX_set_alpn_protos): ClientHello 에 프로토콜 광고.
  // 서버(SSL_CTX_set_alpn_select_cb): 클라 광고에서 서버 선호 순으로 선택.
  // 한 컨텍스트가 클라/서버 어느 쪽으로 쓰일지에 따라 OpenSSL 이 해당 면만 활용.
  if (Length(FAlpnProtocols) > 0) then
  begin
    FAlpnWire := EncodeAlpnList(FAlpnProtocols);
    if Assigned(SSL_CTX_set_alpn_protos) and (Length(FAlpnWire) > 0) then
      SSL_CTX_set_alpn_protos(FSslCtx, @FAlpnWire[0], Length(FAlpnWire));
  end;

  _ApplyAlpnSelectCb;
end;

procedure TOpenSslSocket._Connected(const AConnection: IConnection);
begin
  inherited TriggerConnected(AConnection);
end;

procedure TOpenSslSocket._Received(const AConnection: IConnection;
  const ABuf: Pointer; const ALen: Integer);
begin
  inherited TriggerReceived(AConnection, ABuf, ALen);
end;

procedure TOpenSslSocket._FreeSslCtx;
begin
  if (FSslCtx = nil) then Exit;

  // ALPN select 콜백을 끊어 freed Self 를 arg 로 부르지 못하게 한다.
  // FreeCTX 전 마지막 핸드셰이크가 깔끔히 끝났더라도 안전 차원에서.
  if Assigned(SSL_CTX_set_alpn_select_cb) then
    SSL_CTX_set_alpn_select_cb(FSslCtx, nil, nil);

  TSSLTools.FreeCTX(FSslCtx);
end;

procedure TOpenSslSocket.SetVerifyCert(const AEnable: Boolean);
begin
  FVerifyCert := AEnable;
  if (FSslCtx = nil) then Exit;

  if AEnable then
  begin
    // 시스템 신뢰저장소(ROOT/CA)를 적재하고 피어(서버) 인증서 체인을 검증.
    // 주의: 컨텍스트에 한 번만 더한다 — 이 메서드는 설정을 바꿀 때마다 거듭 불린다(HttpClient 의 프로퍼티 대입 등).
    if not FSystemRootsAdded then
    begin
      TSSLTools.LoadSystemRootCerts(FSslCtx);
      FSystemRootsAdded := True;
    end;

    SSL_CTX_set_verify(FSslCtx, SSL_VERIFY_PEER, nil);
  end else
    SSL_CTX_set_verify(FSslCtx, SSL_VERIFY_NONE, nil);
end;

procedure TOpenSslSocket.RequireClientCert(const ACAPem: string);
begin
  if (FSslCtx = nil) then Exit;   // SSL 컨텍스트 없음(평문 소켓)

  if (ACAPem <> '') then
    TSSLTools.AddTrustedCert(FSslCtx, ACAPem);

  // 클라 인증서 요구 + 미제시/검증실패 시 핸드셰이크 거부
  SSL_CTX_set_verify(FSslCtx, SSL_VERIFY_PEER or SSL_VERIFY_FAIL_IF_NO_PEER_CERT, nil);
end;

procedure TOpenSslSocket.SetCertificate(const ACertBuf: Pointer;
  const ACertBufSize: Integer);
begin
  if Ssl then
    TSSLTools.SetCertificate(FSslCtx, ACertBuf, ACertBufSize);
end;

procedure TOpenSslSocket.SetPrivateKey(const APKeyBuf: Pointer;
  const APKeyBufSize: Integer);
begin
  if Ssl then
    TSSLTools.SetPrivateKey(FSslCtx, APKeyBuf, APKeyBufSize);
end;

procedure TOpenSslSocket.BeginSslHandshake(const AConnection: IConnection);
var
  LConnection: TOpenSslConnection;
  LRetCode: Integer;
  LHandshakeData: TBytes;
  LFatal: Boolean;
begin
  LConnection := AConnection as TOpenSslConnection;
  LHandshakeData := nil;
  LFatal := False;

  LConnection._Lock;
  try
    LConnection.ConnectStatus := csHandshaking;
    // 새 핸드셰이크다 — 앞선 핸드셰이크가 남긴 전달 상태를 비운다(TriggerReceived 참조).
    LConnection.FConnectNotified := False;
    LConnection.FHandshakeFlushing := False;
    LConnection.FDeferredPlain := nil;
    // 핸드셰이크 데드라인 기산점(sweep 가 csHandshaking 에 멈춘 연결을 종료)
    AtomicExchange(LConnection.FHandshakeStartTick, Int64(GetTickCount64));

    // 핸드셰이크 시작
    // 일반적으로 클라이언트 연결은 여기서 SSL_do_handshake 를 호출하면 핸드셰이크 데이터가 생성된다
    // 반면 서버측 연결은 여기서 SSL_do_handshake 를 호출해도 핸드셰이크 데이터가 생성되지 않고
    // SSL_ERROR_WANT_READ 만 반환하며, 이후 BIO_read 를 호출해도 계속 SSL_ERROR_WANT_READ 를 반환한다
    // TriggerReceived 에서 핸드셰이크 상태를 확인해야 하며, 핸드셰이크가 완료되지 않았으면 SSL_do_handshake 를 다시 호출해야 한다
    LRetCode := LConnection._SSL_do_handshake;
    if (LRetCode <> 1) then
    begin
      LFatal := LConnection._SSL_print_error(LRetCode, 'SSL_do_handshake(BeginSslHandshake)');
    end;

    // 치명 오류여도 읽는다 — OpenSSL 이 상대에게 알릴 alert 를 만들어 두었을 수 있다
    LHandshakeData := LConnection._BIO_read;
  finally
    LConnection._Unlock;
  end;

  // 치명적 핸드셰이크 오류면 연결이 csHandshaking 에 영구히 멈추므로 닫는다
  if LFatal then
  begin
    LConnection._SendAndClose(LHandshakeData);
    Exit;
  end;

  // ClientHello 가 못 나가면 상대는 영영 답하지 않는다 — 데드라인까지 기다리지 말고 닫는다
  if (LHandshakeData <> nil) then
  begin
    LConnection._Send(LHandshakeData,
      procedure(const AConn: IConnection; const ASuccess: Boolean)
      begin
        if not ASuccess then
        begin
          AConn.Close;
        end;
      end);
  end;
end;

procedure TOpenSslSocket.UpgradeConnTLS(const AConnection: IConnection);
var
  LConnection: TOpenSslConnection;
begin
  // 평문 소켓의 연결에는 SSL 객체도 잠금도 없다 — 그대로 진행하면 nil 을 읽는다
  if not Ssl then
    raise ESsl.Create('TLS is not enabled on this socket.');

  LConnection := AConnection as TOpenSslConnection;
  LConnection.BeginTlsUpgrade;
  BeginSslHandshake(LConnection);
end;

procedure TOpenSslSocket.AddTrustedCa(const ACaPem: string);
begin
  if (FSslCtx = nil) then
    Exit;

  TSSLTools.AddTrustedCert(FSslCtx, ACaPem);
end;

procedure TOpenSslSocket.TriggerDisconnected(const AConnection: IConnection);
begin
  inherited TriggerDisconnected(AConnection);

  // 승격을 기다리는 쪽이 시한까지 붙들려 있지 않게 끊김을 곧바로 알린다.
  // 주의: 상태를 csClosed 로 바꾼 inherited 뒤에 부른다 — 승격을 시작하는 쪽은 표시를 세운 뒤 csClosed 를 다시 보므로
  //   어느 순서로 겹쳐도 둘 중 하나는 끊김을 본다.
  (AConnection as TOpenSslConnection).AbortTlsUpgrade;

  // 대기열에 남은 평문은 이제 나갈 수 없다 — 기다리는 송신 쪽(SendSync 등)에 실패를 알린다
  (AConnection as TOpenSslConnection)._FailPendingWrites;
end;

procedure TOpenSslSocket.TriggerConnected(const AConnection: IConnection);
var
  LConnection: TOpenSslConnection;
begin
  LConnection := AConnection as TOpenSslConnection;

  if LConnection.SslActive then
    BeginSslHandshake(LConnection)
  else
    _Connected(LConnection);
end;

procedure TOpenSslSocket.TriggerReceived(const AConnection: IConnection;
  const ABuf: Pointer; const ALen: Integer);
var
  LConnectionObj: TOpenSslConnection;
  LRetCode: Integer;
  LTriggerConnected: Boolean;
  LFatal: Boolean;
  LOwnsFlush: Boolean;
  LSendBroke: Boolean;
  LDecryptedData, LHandshakeData: TBytes;
begin
  LConnectionObj := AConnection as TOpenSslConnection;

  if LConnectionObj.SslActive then
  begin
    LTriggerConnected := False;
    LFatal := False;
    LOwnsFlush := False;
    LSendBroke := False;
    LDecryptedData := nil;
    LHandshakeData := nil;

    LConnectionObj._Lock;
    try
      // 수신한 암호화 데이터를 메모리 BIO 에 써서 OpenSSL 이 복호화하도록 한다
      // 처음 수신하는 데이터는 핸드셰이크 데이터이다
      // 핸드셰이크 상태를 판단한 다음 수신한 데이터를 어떻게 사용할지 결정해야 한다
      LRetCode := LConnectionObj._BIO_write(ABuf, ALen);
      if (LRetCode <> ALen) then
      begin
        if LConnectionObj._SSL_print_error(LRetCode, 'BIO_write') then
          LConnectionObj.Close;
        Exit;
      end;

      // 핸드셰이크 완료(또는 이미 연결된 뒤 — 재협상·KeyUpdate·NewSessionTicket 같은 핸드셰이크 후 메시지)
      // 주의: <b>연결된 뒤에는 init 상태와 무관하게 SSL_read 를 부른다.</b> TLS 1.2 HelloRequest 로 재협상이
      //   시작되면 SSL_is_init_finished 가 0 이 되는데, 그때 SSL_read 를 건너뛰면 재협상 메시지를 아무도
      //   처리하지 않아 연결이 멈춘다. 재협상은 SSL_read 안에서 진행된다.
      if (LConnectionObj._SSL_is_init_finished = TLS_ST_OK)
        or (LConnectionObj.ConnectStatus = csConnected) then
      begin
        if (LConnectionObj.ConnectStatus = csHandshaking) and not LConnectionObj.FConnectNotified then
        begin
          LTriggerConnected := True;
          LConnectionObj.FConnectNotified := True;
          AtomicExchange(LConnectionObj.FHandshakeStartTick, 0);   // 핸드셰이크 종료 → 데드라인 해제
        end;

        // 복호화된 데이터를 읽는다
        LDecryptedData := LConnectionObj._SSL_read(LFatal);

        // 주의: <b>SSL_read 가 상대에게 보낼 레코드를 만들 수 있다</b> — KeyUpdate 응답(TLS 1.3), 재협상
        //   핸드셰이크(TLS 1.2), 치명 오류의 alert. 보내지 않으면 상대가 답을 기다리며 멈춘다.
        //   주의: 송신 경로(SSL_write)와 같은 까닭으로 <b>이 잠금 안에서</b> 소켓에 넘긴다 — 락 밖에서 넘기면
        //   다른 스레드가 새 키로 만든 레코드가 KeyUpdate 보다 먼저 나가 상대가 bad_record_mac 으로 끊는다.
        //   치명 오류의 alert 는 아래에서 보내고 닫는다.
        var LPostHandshake := LConnectionObj._BIO_read;
        if LFatal then
        begin
          LHandshakeData := LPostHandshake;
        end
        else
        begin
          if (LPostHandshake <> nil) then
          begin
            LConnectionObj._Send(LPostHandshake, nil);
          end;

          // 재협상이 방금 끝났으면 기다리던 평문을 이어서 보낸다(핸드셰이크 레코드 뒤에 나가야 한다).
          // 실패 콜백·닫기는 락을 놓은 뒤에 돈다
          var LWasBroken := LConnectionObj.FSendBroken;
          LConnectionObj._PumpSend;
          LSendBroke := not LWasBroken and LConnectionObj.FSendBroken;
        end;
      end else
      if (LConnectionObj.ConnectStatus = csHandshaking) then
      begin
        // 핸드셰이크 계속
        LRetCode := LConnectionObj._SSL_do_handshake;

        if (LRetCode <> 1) then
        begin
          LFatal := LConnectionObj._SSL_print_error(LRetCode, 'SSL_do_handshake(TriggerReceived)');
        end;

        // 핸드셰이크 데이터를 읽는다(치명 오류면 상대에게 보낼 alert)
        LHandshakeData := LConnectionObj._BIO_read;

        // 핸드셰이크가 완료되었으면
        // 복호화된 데이터를 읽는다
        if (LRetCode = 1) then
        begin
          if not LConnectionObj.FConnectNotified then
          begin
            LTriggerConnected := True;
            LConnectionObj.FConnectNotified := True;
          end;

          AtomicExchange(LConnectionObj.FHandshakeStartTick, 0);   // 핸드셰이크 종료 → 데드라인 해제
          LDecryptedData := LConnectionObj._SSL_read(LFatal);
          LHandshakeData := LHandshakeData + LConnectionObj._BIO_read;
        end;
      end;

      { 주의: <b>「연결됨」과 데이터는 도착한 차례대로 올라가야 한다.</b>
        핸드셰이크 마지막 조각을 보내야 할 때는 「연결됨」과 첫 데이터를 그 전송의 완료 콜백에서 올린다.
        그런데 콜백이 돌기 전에 다음 수신이 다른 IO 스레드에서 먼저 도착할 수 있다 — 그것을 곧바로 올리면
        뒤에 온 데이터가 앞선 데이터보다, 심지어 「연결됨」보다 먼저 앱에 닿는다(요청 본문의 앞뒤가 바뀐다).
        전송이 끝나기를 기다리는 동안 도착한 것은 여기 모아 두고, 콜백이 앞선 것을 올린 뒤에 이어서 올린다. }
      if LConnectionObj.FHandshakeFlushing then
      begin
        if (LDecryptedData <> nil) then
        begin
          LConnectionObj.FDeferredPlain := LConnectionObj.FDeferredPlain + LDecryptedData;
          LDecryptedData := nil;
        end;
      end
      else
      if (LHandshakeData <> nil) and not LFatal and (LTriggerConnected or (LDecryptedData <> nil)) then
      begin
        LConnectionObj.FHandshakeFlushing := True;
        LOwnsFlush := True;
      end;
    finally
      LConnectionObj._Unlock;
    end;

    // 치명 오류면 닫는다 — 핸드셰이크 중이면 csHandshaking 에 영구히 멈추고, 연결된 뒤(SSL_read)면 레코드 층이
    // 깨져 이후 데이터를 믿을 수 없다. alert 가 있으면 보낸 뒤 닫는다.
    if LFatal then
    begin
      // 오류 앞에서 이미 풀어 낸 평문은 MAC 검사를 통과한 레코드라 믿을 수 있다 — 버리지 않고 올린 뒤 닫는다.
      // 막 맺어진 연결이면 「연결됨」을 올리지 않으므로 데이터도 올리지 않는다.
      if (LDecryptedData <> nil) and not LTriggerConnected then
      begin
        _Received(AConnection, @LDecryptedData[0], Length(LDecryptedData));
      end;

      LConnectionObj._SendAndClose(LHandshakeData);
      Exit;
    end;

    // 기다리던 평문을 보내다 치명 오류가 나 _Unlock 이 이미 닫았다 — 끊김을 알린 연결에 수신을 올리지 않는다
    if LSendBroke then
    begin
      Exit;
    end;

    // 핸드셰이크 데이터가 있고, 그 전송 뒤에 올릴 것이 없으면(또는 앞선 전송이 올리기로 했으면) 보내기만 한다
    if (LHandshakeData <> nil) and not LOwnsFlush then
    begin
      LConnectionObj._Send(LHandshakeData, nil);
    end
    else
    // 핸드셰이크 데이터가 있으면
    if (LHandshakeData <> nil) then
    begin
      // 먼저 핸드셰이크 데이터를 전송한 다음 연결 이벤트와 데이터 수신 이벤트를 발생시킨다
      LConnectionObj._Send(LHandshakeData,
        procedure(const AConnection: IConnection; const ASuccess: Boolean)
        begin
          // 주의: Finished 가 못 나갔으면 상대에게는 핸드셰이크가 끝나지 않았다. 여기서 연결됨·수신을
          //   올리면 앱은 쓸 수 없는 연결에 요청을 보낸다.
          if not ASuccess then
          begin
            AConnection.Close;
            Exit;
          end;

          // 핸드셰이크 완료, 연결됨 이벤트 발생
          if LTriggerConnected then
          begin
            if LConnectionObj.FUpgrading then
              LConnectionObj.SignalTlsUpgraded
            else
              _Connected(AConnection);
          end;

          // 복호화된 데이터를 수신함
          if (LDecryptedData <> nil) then
          begin
            _Received(AConnection, @LDecryptedData[0], Length(LDecryptedData));
            LDecryptedData := nil;
          end;

          { 전송을 기다리는 동안 도착한 데이터를 차례대로 올린다.
            주의: 「더 없음」을 확인하는 것과 표식을 내리는 것을 한 잠금 안에서 한다 — 그 사이에 끼어든
              수신이 곧바로 올라가 지금 올리고 있는 것보다 앞서지 않게. }
          while True do
          begin
            var LDeferred: TBytes;
            LConnectionObj._Lock;
            try
              LDeferred := LConnectionObj.FDeferredPlain;
              LConnectionObj.FDeferredPlain := nil;
              if LDeferred = nil then
              begin
                LConnectionObj.FHandshakeFlushing := False;
              end;
            finally
              LConnectionObj._Unlock;
            end;

            if LDeferred = nil then
            begin
              Break;
            end;

            _Received(AConnection, @LDeferred[0], Length(LDeferred));
          end;

          // 주의: 기다리는 동안 상대의 close_notify 가 와 있었으면(Finished·데이터와 한 묶음으로 오기도 한다)
          //   수신 경로는 표식 때문에 답을 미뤘다 — 여기서 답하지 않으면 아무도 답하지 않아 상대가 멈춘다.
          LConnectionObj._HandlePeerClose;
        end);
    end
    else
    begin
      // 핸드셰이크 완료, 연결됨 이벤트 발생
      if LTriggerConnected then
      begin
        if LConnectionObj.FUpgrading then
          LConnectionObj.SignalTlsUpgraded
        else
          _Connected(AConnection);
      end;

      // 복호화된 데이터를 수신함
      if (LDecryptedData <> nil) then
        _Received(AConnection, @LDecryptedData[0], Length(LDecryptedData));
    end;

    // 상대의 close_notify 는 위에서 데이터를 올린 뒤에 답한다(한 번만). 핸드셰이크 마무리 전송을 기다리는 중이면
    // 그 완료 콜백이 답한다.
    LConnectionObj._HandlePeerClose;
  end
  else
    _Received(AConnection, ABuf, ALen);
end;

end.
