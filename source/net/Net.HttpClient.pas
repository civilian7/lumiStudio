{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.HttpClient;

interface

uses
  System.Classes,
  System.SysUtils,
  System.Math,
  System.ZLib,
  System.Generics.Collections,
  System.SyncObjs,

  Net.SocketAPI,
  Net.Socket.Base,
  Net.SslSocket.Base,
  Net.SslSocket,
  Net.HttpParams,
  Net.HttpUtils,
  Net.HttpParser,

  System.IOUtilsExt,
  System.SyncObjsExt,
  System.ArrayUtils,
  System.Utils;

const
  HTTP_CLIENT_NAME = 'SCHttpClient/1.0';
  CRLF = #13#10;
  /// <summary>메모리로 받는 응답 본문의 상한(바이트). 거짓 Content-Length 로 메모리를 바닥내는 서버를 막는다.</summary>
  DEFAULT_MAX_RESPONSE_BODY = 256 * 1024 * 1024;

type
  /// <summary>HTTP 클라이언트 예외</summary>
  EHttpClient = class(Exception);

  IHttpClientConnection = interface;
  IHttpClientRequest = interface;
  IHttpClientResponse = interface;
  IHttpClient = interface;

  THttpClientConnection = class;
  THttpClientRequest = class;
  THttpClientResponse = class;
  THttpClient = class;
  THttpClientSocket = class;
  TServerDock = class;
  THttpTimeoutScheduler = class;

  {$REGION 'Documentation'}
  /// <summary>
  ///   요청 상태
  /// </summary>
  {$ENDREGION}
  TRequestStatus = (
    /// <summary>
    ///   유휴
    /// </summary>
    rsIdle,

    /// <summary>
    ///   요청 전송 중
    /// </summary>
    rsSending,

    /// <summary>
    ///   응답 대기 중(요청 전송 성공)
    /// </summary>
    rsResponding,

    /// <summary>
    ///   응답 실패(연결 끊김/데이터 이상)
    /// </summary>
    rsRespondFailed,

    /// <summary>
    ///   응답 시간 초과
    /// </summary>
    rsRespondTimeout,

    /// <summary>
    ///   응답에 Connection: close 가 포함되어 연결을 닫아야 함
    /// </summary>
    rsClose);

  {$REGION 'Documentation'}
  /// <summary>
  ///   HTTPS 프록시 CONNECT 터널 진행 상태
  /// </summary>
  {$ENDREGION}
  /// <summary>
  ///   An HTTP proxy: where, the account (Basic, sent to the proxy only) and the hosts reached without it.
  /// </summary>
  /// <remarks>
  ///   <c>Bypass</c> is <c>;</c>-separated as Windows writes it: a host, <c>*.corp.example</c>, <c>&lt;local&gt;</c>
  ///   (a name without a dot). This computer (localhost, 127.0.0.1, ::1) is always reached directly.
  ///   Not done: a proxy auto-configuration script (PAC/WPAD) and Windows' own account (NTLM/Negotiate).
  /// </remarks>
  THttpProxy = record
    Host: string;
    Port: Word;
    User: string;
    Password: string;
    Bypass: string;
    /// <summary>A proxy is set and AHost is not reached without it.</summary>
    function Applies(const AHost: string): Boolean;
    /// <summary>The Proxy-Authorization header's value: Basic for the account, '' none.</summary>
    function Authorization: string;
    /// <summary>
    ///   <c>[scheme://][user[:password]@]host[:port][/]</c> (the account URL-decoded; no port: 80).
    /// </summary>
    class function Parse(const AAddress: string): THttpProxy; static;
    /// <summary>
    ///   As git and curl read it: HTTPS_PROXY, HTTP_PROXY, ALL_PROXY (lower case too), the first set; NO_PROXY
    ///   (<c>,</c>-separated, <c>.corp.example</c>) as the bypass. None set: False; NO_PROXY <c>*</c>: True and no
    ///   proxy.
    /// </summary>
    class function FromEnvironment(out AProxy: THttpProxy): Boolean; static;
    /// <summary>
    ///   Windows' proxy written in its settings (Internet Settings: ProxyEnable, ProxyServer, ProxyOverride - the
    ///   https= one of a per-scheme list, else http=). None: False. An auto-configuration script is not read.
    /// </summary>
    class function FromWindows(out AProxy: THttpProxy): Boolean; static;
  end;

  TProxyTunnelState = (
    /// <summary>터널 불필요(직접 연결 또는 평문 프록시)</summary>
    ptsNone,
    /// <summary>평문 CONNECT 요청을 보내고 프록시의 200 응답을 대기 중</summary>
    ptsConnecting,
    /// <summary>터널 수립 완료(이후 TLS 핸드셰이크 진행)</summary>
    ptsEstablished);

  {$REGION 'Documentation'}
  /// <summary>
  ///   HTTP 연결을 비동기로 가져오는 콜백 함수
  /// </summary>
  {$ENDREGION}
  THttpGetConnectionProc = reference to procedure(const AHttpConnection: IHttpClientConnection);

  {$REGION 'Documentation'}
  /// <summary>
  ///   청크 데이터를 제공하는 익명 함수(False 를 반환하면 더 이상 데이터가 없음을 의미)
  /// </summary>
  {$ENDREGION}
  THttpChunkDataFunc = reference to function(const AData: PPointer; const ADataSize: PNativeInt): Boolean;

  {$REGION 'Documentation'}
  /// <summary>
  ///   요청 초기화 함수
  /// </summary>
  {$ENDREGION}
  THttpRequestInitProc = reference to procedure(const ARequest: IHttpClientRequest);

  {$REGION 'Documentation'}
  /// <summary>
  ///   요청 콜백 함수
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     AResponse 가 nil 을 반환하면 연결에 실패했음을 의미합니다
  ///   </para>
  ///   <para>
  ///     그렇지 않으면 연결에 성공한 것이며, StatusCode 를 통해 응답 성공 여부를 판단해야 합니다
  ///   </para>
  /// </remarks>
  {$ENDREGION}
  THttpResponseProc = reference to procedure(const AResponse: IHttpClientResponse);

  /// <summary>
  ///   본문을 받기 전에 응답 머리(상태 코드·헤더)를 먼저 봐야 하는 응답 본문 스트림의 바탕.
  /// </summary>
  /// <remarks>
  ///   <para><c>AResponseStream</c> 으로 이 파생을 넘기면 본문 첫 바이트 전에 <see cref="ResponseStarted"/> 가 불린다.
  ///   파일로 흘리는 다운로드(206/200 에 따라 이어 쓰기·처음부터 쓰기), 2xx 일 때만 줄 단위로 넘기는 스트리밍이 쓴다.</para>
  ///   <para>주의: <b>IO 스레드에서 불린다.</b> 예외를 밖으로 내지 말 것 — 연결 정리가 끊긴다.</para>
  ///   <para>주의: 리디렉션을 따라가면 응답마다 다시 불린다(앞 응답의 본문은 <c>Size := 0</c> 으로 먼저 비운다).</para>
  ///   <para>주의: 본문이 없는 응답(204·304·HEAD·<c>Content-Length: 0</c>)에는 불리지 않는다 —
  ///   마지막 판단은 완료 콜백이 받은 응답으로 한다.</para>
  /// </remarks>
  THttpResponseSink = class(TStream)
  public
    /// <summary>응답 머리를 다 읽고 본문을 받기 직전에 불린다.</summary>
    /// <param name="AStatusCode">HTTP 상태 코드.</param>
    /// <param name="AHeader">응답 헤더. 이 호출 동안만 유효하다.</param>
    procedure ResponseStarted(const AStatusCode: Integer; const AHeader: THttpHeader); virtual; abstract;
    /// <summary>이 스트림으로 받을 본문의 상한(바이트). 0 이하면 상한이 없다.</summary>
    /// <remarks>기본은 메모리로 받는 본문과 같은 256MB 다. 디스크로 흘리는 다운로드가 0 으로 푼다.</remarks>
    function MaxBodySize: Int64; virtual;
  end;

  /// <summary>
  ///   HTTP 클라이언트 연결
  /// </summary>
  IHttpClientConnection = interface(ISslConnection)
  ['{42507AC7-28E0-4CBE-92F6-FFCA8E5E79D6}']
    /// <summary>호스트 주소 조회</summary>
    function GetHost: string;
    /// <summary>호스트 포트 조회</summary>
    function GetPort: Word;
    /// <summary>프로토콜 조회</summary>
    function GetProtocol: string;
    /// <summary>요청 상태 조회</summary>
    function GetRequestStatus: TRequestStatus;

    {$REGION 'Documentation'}
    /// <summary>
    ///   연결 프로토콜(http/https/ws/wss)
    /// </summary>
    {$ENDREGION}
    property Protocol: string read GetProtocol;

    {$REGION 'Documentation'}
    /// <summary>
    ///   호스트 주소
    /// </summary>
    {$ENDREGION}
    property Host: string read GetHost;

    {$REGION 'Documentation'}
    /// <summary>
    ///   호스트 포트
    /// </summary>
    {$ENDREGION}
    property Port: Word read GetPort;

    {$REGION 'Documentation'}
    /// <summary>
    ///   HTTP 요청 현재 상태
    /// </summary>
    {$ENDREGION}
    property RequestStatus: TRequestStatus read GetRequestStatus;
  end;

  {$REGION 'Documentation'}
  /// <summary>
  ///   HTTP 클라이언트 요청
  /// </summary>
  {$ENDREGION}
  IHttpClientRequest = interface
  ['{659CAE9A-C79C-4D6C-A696-8BC0A032F40A}']
    /// <summary>HTTP 연결 조회</summary>
    function GetConnection: IHttpClientConnection;
    /// <summary>요청 헤더 조회</summary>
    function GetHeader: THttpHeader;
    /// <summary>요청 쿠키 조회</summary>
    function GetCookies: TRequestCookies;

    {$REGION 'Documentation'}
    /// <summary>
    ///   HTTP 연결
    /// </summary>
    {$ENDREGION}
    property Connection: IHttpClientConnection read GetConnection;

    {$REGION 'Documentation'}
    /// <summary>
    ///   요청 헤더
    /// </summary>
    {$ENDREGION}
    property Header: THttpHeader read GetHeader;

    {$REGION 'Documentation'}
    /// <summary>
    ///   쿠키
    /// </summary>
    {$ENDREGION}
    property Cookies: TRequestCookies read GetCookies;
  end;

  {$REGION 'Documentation'}
  /// <summary>
  ///   HTTP 클라이언트 응답
  /// </summary>
  {$ENDREGION}
  IHttpClientResponse = interface
  ['{C9544896-C951-42A1-9E8E-5DBCB3A492AA}']
    /// <summary>HTTP 연결 조회</summary>
    function GetConnection: IHttpClientConnection;
    /// <summary>응답 헤더 조회</summary>
    function GetHeader: THttpHeader;
    /// <summary>응답 쿠키 조회</summary>
    function GetCookies: TResponseCookies;
    /// <summary>응답 본문 스트림 조회</summary>
    function GetContent: TStream;
    /// <summary>Content-Type 조회</summary>
    function GetContentType: string;
    /// <summary>HTTP 상태 코드 조회</summary>
    function GetStatusCode: Integer;
    /// <summary>HTTP 상태 문구 조회</summary>
    function GetStatusText: string;

    {$REGION 'Documentation'}
    /// <summary>
    ///   HTTP 연결
    /// </summary>
    {$ENDREGION}
    property Connection: IHttpClientConnection read GetConnection;

    {$REGION 'Documentation'}
    /// <summary>
    ///   응답 헤더
    /// </summary>
    {$ENDREGION}
    property Header: THttpHeader read GetHeader;

    {$REGION 'Documentation'}
    /// <summary>
    ///   쿠키
    /// </summary>
    {$ENDREGION}
    property Cookies: TResponseCookies read GetCookies;

    {$REGION 'Documentation'}
    /// <summary>
    ///   응답 내용
    /// </summary>
    {$ENDREGION}
    property Content: TStream read GetContent;

    {$REGION 'Documentation'}
    /// <summary>
    ///   응답 내용 타입
    /// </summary>
    {$ENDREGION}
    property ContentType: string read GetContentType;

    {$REGION 'Documentation'}
    /// <summary>
    ///   상태 코드
    /// </summary>
    {$ENDREGION}
    property StatusCode: Integer read GetStatusCode;

    {$REGION 'Documentation'}
    /// <summary>
    ///   상태 설명
    /// </summary>
    {$ENDREGION}
    property StatusText: string read GetStatusText;
  end;

  {$REGION 'Documentation'}
  /// <summary>
  ///   HTTP 클라이언트 SOCKET
  /// </summary>
  {$ENDREGION}
  IHttpClientSocket = interface(ISslSocket)
  ['{F689E29A-0489-4F1E-A0B8-64DA80B0862E}']
    {$REGION 'Documentation'}
    /// <summary>
    ///   요청 전송
    /// </summary>
    /// <param name="ARequest">
    ///   요청 객체
    /// </param>
    procedure DoRequest(const ARequest: IHttpClientRequest); overload;
  end;

  {$REGION 'Documentation'}
  /// <summary>
  ///   HTTP 클라이언트
  /// </summary>
  {$ENDREGION}
  IHttpClient = interface
  ['{99CC5305-02FE-48DA-9D62-3AE1A5FA86D1}']
    /// <summary>연결 유휴 시간(초) 조회</summary>
    function GetIdleout: Integer;
    /// <summary>IO 스레드 수 조회</summary>
    function GetIoThreads: Integer;
    /// <summary>서버당 최대 연결 수 조회</summary>
    function GetMaxConnsPerServer: Integer;
    /// <summary>연결 재사용 여부 조회</summary>
    function GetReUseConnection: Boolean;
    /// <summary>요청 시간 초과(초) 조회</summary>
    function GetTimeout: Integer;
    /// <summary>인증서 검증 여부 조회</summary>
    function GetVerifyCert: Boolean;
    /// <summary>쿠키 사용 여부 조회</summary>
    function GetUseCookies: Boolean;
    /// <summary>리다이렉트 추적 여부 조회</summary>
    function GetFollowRedirects: Boolean;
    /// <summary>최대 리다이렉트 횟수 조회</summary>
    function GetMaxRedirects: Integer;
    /// <summary>프록시 호스트 조회</summary>
    function GetProxyHost: string;
    /// <summary>프록시 포트 조회</summary>
    function GetProxyPort: Word;

    /// <summary>연결 유휴 시간(초) 설정</summary>
    procedure SetIdleout(const AValue: Integer);
    /// <summary>IO 스레드 수 설정</summary>
    procedure SetIoThreads(const AValue: Integer);
    /// <summary>서버당 최대 연결 수 설정</summary>
    procedure SetMaxConnsPerServer(const AValue: Integer);
    /// <summary>연결 재사용 여부 설정</summary>
    procedure SetReUseConnection(const AValue: Boolean);
    /// <summary>요청 시간 초과(초) 설정</summary>
    procedure SetTimeout(const AValue: Integer);
    /// <summary>인증서 검증 여부 설정</summary>
    procedure SetVerifyCert(const AValue: Boolean);
    /// <summary>쿠키 사용 여부 설정</summary>
    procedure SetUseCookies(const AValue: Boolean);
    /// <summary>리다이렉트 추적 여부 설정</summary>
    procedure SetFollowRedirects(const AValue: Boolean);
    /// <summary>최대 리다이렉트 횟수 설정</summary>
    procedure SetMaxRedirects(const AValue: Integer);
    /// <summary>프록시 호스트 설정</summary>
    procedure SetProxyHost(const AValue: string);
    /// <summary>프록시 포트 설정</summary>
    procedure SetProxyPort(const AValue: Word);

    {$REGION 'Documentation'}
    /// <summary>
    ///   요청 객체 사전 생성
    /// </summary>
    {$ENDREGION}
    procedure Prepare(const AProtocols: array of string);

    {$REGION 'Documentation'}
    /// <summary>
    ///   모든 요청 취소(모든 연결 닫기)
    /// </summary>
    {$ENDREGION}
    procedure CancelAll;

    {$REGION 'Documentation'}
    /// <summary>
    ///   원시 데이터 요청(익명 함수가 데이터 청크를 제공)
    /// </summary>
    /// <param name="AMethod">
    ///   요청 메서드
    /// </param>
    /// <param name="AUrl">
    ///   요청 주소
    /// </param>
    /// <param name="AHttpHeaders">
    ///   요청 헤더(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="ARequestData">
    ///   요청 본문 데이터 생성 함수
    /// </param>
    /// <param name="AResponseStream">
    ///   응답 본문을 저장할 스트림 객체(nil 을 전달하면 프로그램이 자동으로 생성)
    /// </param>
    /// <param name="AInitProc">
    ///   초기화 함수
    /// </param>
    /// <param name="ACallback">
    ///   요청 콜백
    /// </param>
    {$ENDREGION}
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: THttpChunkDataFunc;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   원시 데이터 요청(데이터 포인터 지정)
    /// </summary>
    /// <param name="AMethod">
    ///   요청 메서드
    /// </param>
    /// <param name="AUrl">
    ///   요청 주소
    /// </param>
    /// <param name="AHttpHeaders">
    ///   요청 헤더(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="ARequestBody">
    ///   요청 본문
    /// </param>
    /// <param name="ABodySize">
    ///   데이터 크기
    /// </param>
    /// <param name="AResponseStream">
    ///   응답 본문을 저장할 스트림 객체(nil 을 전달하면 프로그램이 자동으로 생성)
    /// </param>
    /// <param name="AInitProc">
    ///   초기화 함수
    /// </param>
    /// <param name="ACallback">
    ///   요청 콜백
    /// </param>
    {$ENDREGION}
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: Pointer; const ABodySize: NativeInt;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   원시 데이터 요청(바이트 배열과 오프셋)
    /// </summary>
    /// <param name="AMethod">
    ///   요청 메서드
    /// </param>
    /// <param name="AUrl">
    ///   요청 주소
    /// </param>
    /// <param name="AHttpHeaders">
    ///   요청 헤더(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="ARequestBody">
    ///   요청 본문
    /// </param>
    /// <param name="AOffset">
    ///   데이터 오프셋
    /// </param>
    /// <param name="ACount">
    ///   데이터 크기
    /// </param>
    /// <param name="AResponseStream">
    ///   응답 본문을 저장할 스트림 객체(nil 을 전달하면 프로그램이 자동으로 생성)
    /// </param>
    /// <param name="AInitProc">
    ///   초기화 함수
    /// </param>
    /// <param name="ACallback">
    ///   요청 콜백
    /// </param>
    {$ENDREGION}
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: TBytes; const AOffset, ACount: NativeInt;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   원시 데이터 요청(바이트 배열)
    /// </summary>
    /// <param name="AMethod">
    ///   요청 메서드
    /// </param>
    /// <param name="AUrl">
    ///   요청 주소
    /// </param>
    /// <param name="AHttpHeaders">
    ///   요청 헤더(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="ARequestBody">
    ///   요청 본문
    /// </param>
    /// <param name="AResponseStream">
    ///   응답 본문을 저장할 스트림 객체(nil 을 전달하면 프로그램이 자동으로 생성)
    /// </param>
    /// <param name="AInitProc">
    ///   초기화 함수
    /// </param>
    /// <param name="ACallback">
    ///   요청 콜백
    /// </param>
    {$ENDREGION}
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: TBytes;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   원시 데이터 요청(데이터 스트림과 오프셋)
    /// </summary>
    /// <param name="AMethod">
    ///   요청 메서드
    /// </param>
    /// <param name="AUrl">
    ///   요청 주소
    /// </param>
    /// <param name="AHttpHeaders">
    ///   요청 헤더(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="ARequestBody">
    ///   요청 본문(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="AOffset">
    ///   데이터 오프셋
    /// </param>
    /// <param name="ACount">
    ///   데이터 크기
    /// </param>
    /// <param name="AResponseStream">
    ///   응답 본문을 저장할 스트림 객체(nil 을 전달하면 프로그램이 자동으로 생성)
    /// </param>
    /// <param name="AInitProc">
    ///   초기화 함수
    /// </param>
    /// <param name="ACallback">
    ///   요청 콜백
    /// </param>
    {$ENDREGION}
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: TStream; const AOffset, ACount: Int64;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   원시 데이터 요청(데이터 스트림)
    /// </summary>
    /// <param name="AMethod">
    ///   요청 메서드
    /// </param>
    /// <param name="AUrl">
    ///   요청 주소
    /// </param>
    /// <param name="AHttpHeaders">
    ///   요청 헤더(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="ARequestBody">
    ///   요청 본문(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="AResponseStream">
    ///   응답 본문을 저장할 스트림 객체(nil 을 전달하면 프로그램이 자동으로 생성)
    /// </param>
    /// <param name="AInitProc">
    ///   초기화 함수
    /// </param>
    /// <param name="ACallback">
    ///   요청 콜백
    /// </param>
    {$ENDREGION}
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: TStream;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   application/x-www-form-urlencoded 요청
    /// </summary>
    /// <param name="AMethod">
    ///   요청 메서드
    /// </param>
    /// <param name="AUrl">
    ///   요청 주소
    /// </param>
    /// <param name="AHttpHeaders">
    ///   요청 헤더(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="ARequestBody">
    ///   요청 본문(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="AResponseStream">
    ///   응답 본문을 저장할 스트림 객체(nil 을 전달하면 프로그램이 자동으로 생성)
    /// </param>
    /// <param name="AInitProc">
    ///   초기화 함수
    /// </param>
    /// <param name="ACallback">
    ///   요청 콜백
    /// </param>
    {$ENDREGION}
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: TFormUrlEncoded;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   multipart/form-data 요청
    /// </summary>
    /// <param name="AMethod">
    ///   요청 메서드
    /// </param>
    /// <param name="AUrl">
    ///   요청 주소
    /// </param>
    /// <param name="AHttpHeaders">
    ///   요청 헤더(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="ARequestBody">
    ///   요청 본문(요청이 비동기이므로 콜백에서 자원을 해제하여 요청 도중 예외가 발생하지 않도록 하세요)
    /// </param>
    /// <param name="AResponseStream">
    ///   응답 본문을 저장할 스트림 객체(nil 을 전달하면 프로그램이 자동으로 생성)
    /// </param>
    /// <param name="AInitProc">
    ///   초기화 함수
    /// </param>
    /// <param name="ACallback">
    ///   요청 콜백
    /// </param>
    {$ENDREGION}
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: THttpMultiPartFormData;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    {$REGION 'Documentation'}
    /// <summary>
    ///   동기(블로킹) 요청. 응답이 올 때까지(또는 Timeout) 대기 후 응답을 반환한다.
    /// </summary>
    /// <remarks>
    ///   주의: IO 스레드(다른 요청의 콜백 등) 안에서 호출하면 데드락이 발생한다.
    ///   반드시 IO 스레드가 아닌 스레드(메인/워커)에서 호출할 것.
    /// </remarks>
    {$ENDREGION}
    function Request(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader = nil;
      const ARequestBody: TBytes = nil;
      const AResponseStream: TStream = nil): IHttpClientResponse;

    /// <summary>동기 GET 요청</summary>
    function Get(const AUrl: string;
      const AResponseStream: TStream = nil;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;

    /// <summary>동기 POST 요청(바이트 본문)</summary>
    function Post(const AUrl: string;
      const ARequestBody: TBytes;
      const AResponseStream: TStream = nil;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;

    /// <summary>동기 PUT 요청(바이트 본문)</summary>
    function Put(const AUrl: string;
      const ARequestBody: TBytes;
      const AResponseStream: TStream = nil;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;

    /// <summary>동기 PATCH 요청(바이트 본문)</summary>
    function Patch(const AUrl: string;
      const ARequestBody: TBytes;
      const AResponseStream: TStream = nil;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;

    /// <summary>동기 DELETE 요청. 일부 서버는 본문도 받음(`application/json` etc).</summary>
    function Delete(const AUrl: string;
      const ARequestBody: TBytes = nil;
      const AResponseStream: TStream = nil;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;

    /// <summary>동기 HEAD 요청.</summary>
    function Head(const AUrl: string;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;

    /// <summary>
    ///   연결 유휴 시간(초, 이 시간을 초과하여 유휴 상태이면 연결이 자동으로 닫힘, <=0 으로 설정하면 유휴 검사를 하지 않고 연결을 계속 유지)
    /// </summary>
    /// <remarks>
    ///   <see cref="IdleoutMs"/> 와 같은 값을 초 단위로 본다. 읽을 때 1초 미만은 올림한다(0.3초 → 1).
    /// </remarks>
    property Idleout: Integer read GetIdleout write SetIdleout;

    /// <summary>
    ///   작업 스레드 수
    /// </summary>
    property IoThreads: Integer read GetIoThreads write SetIoThreads;

    /// <summary>
    ///   호스트당 최대 사용 연결 수 제한(<=0 값으로 설정하면 제한하지 않음)
    /// </summary>
    property MaxConnsPerServer: Integer read GetMaxConnsPerServer write SetMaxConnsPerServer;

    /// <summary>
    ///   연결 재사용 여부
    /// </summary>
    property ReUseConnection: Boolean read GetReUseConnection write SetReUseConnection;

    /// <summary>
    ///   요청 시간 초과(초, 요청 전송 성공 시점부터 계산, 0 으로 설정하면 시간 초과를 검사하지 않음)
    /// </summary>
    /// <remarks>
    ///   <see cref="TimeoutMs"/> 와 같은 값을 초 단위로 본다. 읽을 때 1초 미만은 올림한다(0.3초 → 1).
    /// </remarks>
    property Timeout: Integer read GetTimeout write SetTimeout;

    /// <summary>
    ///   서버 인증서 검증 여부(HTTPS). 기본 True.
    ///   Windows 시스템 신뢰저장소(와 <see cref="TrustedCaPem"/>)로 인증서 체인 + 호스트명을 검증한다.
    ///   첫 HTTPS 요청 전에 설정할 것.
    /// </summary>
    property VerifyCert: Boolean read GetVerifyCert write SetVerifyCert;

    /// <summary>
    ///   쿠키 자동 처리 여부. 기본 False. True 면 응답의 Set-Cookie 를 호스트별로
    ///   저장하고, 이후 동일 호스트 요청에 Cookie 헤더로 자동 첨부한다.
    /// </summary>
    property UseCookies: Boolean read GetUseCookies write SetUseCookies;

    /// <summary>
    ///   3xx 리다이렉트 자동 추적 여부. 기본 True. Location 으로 GET 재요청한다
    ///   (POST 등은 리다이렉트 시 GET 으로 전환되며 본문은 전송하지 않음).
    /// </summary>
    property FollowRedirects: Boolean read GetFollowRedirects write SetFollowRedirects;

    /// <summary>최대 리다이렉트 추적 횟수(기본 10). 초과 시 마지막 3xx 응답을 그대로 반환</summary>
    property MaxRedirects: Integer read GetMaxRedirects write SetMaxRedirects;

    /// <summary>
    ///   HTTP 프록시 호스트. 설정 시:
    ///   - http:// 요청은 프록시를 경유(절대 URI)한다.
    ///   - https:// 요청은 프록시에 평문 CONNECT 터널을 연 뒤 TLS 핸드셰이크를 수행한다.
    /// </summary>
    property ProxyHost: string read GetProxyHost write SetProxyHost;
    /// <summary>HTTP 프록시 포트</summary>
    property ProxyPort: Word read GetProxyPort write SetProxyPort;

    // 주의: 밀리초 판은 맨 끝에 붙인다 — 앞 메서드의 vtable 자리를 옮기지 않기 위해서다.
    /// <summary>연결 유휴 시간(밀리초) 조회</summary>
    function GetIdleoutMs: Integer;
    /// <summary>요청 시간 초과(밀리초) 조회</summary>
    function GetTimeoutMs: Integer;
    /// <summary>연결 유휴 시간(밀리초) 설정</summary>
    procedure SetIdleoutMs(const AValue: Integer);
    /// <summary>요청 시간 초과(밀리초) 설정</summary>
    procedure SetTimeoutMs(const AValue: Integer);

    /// <summary>
    ///   연결 유휴 시간(밀리초). 응답을 마친 연결이 이만큼 쓰이지 않으면 닫는다. 0 이하면 닫지 않는다.
    /// </summary>
    /// <remarks>
    ///   <see cref="Idleout"/>(초)과 같은 값이다 — 어느 쪽을 써도 다른 쪽이 따라 바뀐다.
    ///   바꾸면 이미 유휴 중인 연결에도 곧바로 새 값이 적용된다.
    /// </remarks>
    property IdleoutMs: Integer read GetIdleoutMs write SetIdleoutMs;

    /// <summary>
    ///   요청 시간 초과(밀리초). 연결에 실린 요청은 마지막 송수신 뒤로, 연결 자리를 기다리는 요청은
    ///   큐에 들어간 뒤로 이만큼 지나면 408 로 끝난다. 0 이하면 검사하지 않는다.
    /// </summary>
    /// <remarks>
    ///   <see cref="Timeout"/>(초)과 같은 값이다 — 어느 쪽을 써도 다른 쪽이 따라 바뀐다.
    ///   만료는 기한 순으로 기다리는 스케줄러가 처리하므로 수십 ms 안에 알린다.
    ///   바꾸면 진행 중인 요청과 큐의 요청에도 곧바로 새 값이 적용된다.
    /// </remarks>
    property TimeoutMs: Integer read GetTimeoutMs write SetTimeoutMs;

    /// <summary>추가 신뢰 CA(PEM) 조회</summary>
    function GetTrustedCaPem: string;
    /// <summary>추가 신뢰 CA(PEM) 설정</summary>
    procedure SetTrustedCaPem(const AValue: string);

    /// <summary>
    ///   서버 인증서를 검증할 때 시스템 신뢰 저장소에 더해 믿을 CA 인증서(PEM, 여럿 이어 붙여도 된다).
    ///   사설 CA·시험용 CA 를 이 클라이언트 안에서만 믿게 한다 — 시스템 저장소는 건드리지 않는다.
    /// </summary>
    /// <remarks>
    ///   <see cref="VerifyCert"/> 가 True 일 때만 쓰인다.
    ///   주의: 신뢰는 더하기만 한다. 값을 바꾸거나 비워도 이미 더한 CA 는 이 클라이언트가 끝날 때까지 남는다.
    /// </remarks>
    property TrustedCaPem: string read GetTrustedCaPem write SetTrustedCaPem;

    /// <summary>동기 요청 전체 기한(밀리초) 조회</summary>
    function GetDeadlineMs: Integer;
    /// <summary>동기 요청 전체 기한(밀리초) 설정</summary>
    procedure SetDeadlineMs(const AValue: Integer);
    /// <summary>https → http 리다이렉트 허용 여부 조회</summary>
    function GetAllowInsecureRedirect: Boolean;
    /// <summary>https → http 리다이렉트 허용 여부 설정</summary>
    procedure SetAllowInsecureRedirect(const AValue: Boolean);
    /// <summary>다른 오리진 리다이렉트에서 헤더 유지 여부 조회</summary>
    function GetKeepHeadersOnRedirect: Boolean;
    /// <summary>다른 오리진 리다이렉트에서 헤더 유지 여부 설정</summary>
    procedure SetKeepHeadersOnRedirect(const AValue: Boolean);

    /// <summary>
    ///   동기 요청(<c>Request</c>·<c>Get</c>·<c>Post</c>… 와 <c>Net.HttpRequest</c> 의 <c>Send</c>·<c>SendTo</c>·<c>Download</c>)의
    ///   전체 기한(밀리초). 리다이렉트까지 합쳐 이만큼 지나면 연결을 끊고 끝낸다. 0 이하(기본)면 기한이 없다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="TimeoutMs"/> 는 「마지막 송수신 뒤 조용한 시간」이라, 조금씩 계속 오는 응답은 끝없이 이어진다.
    ///   전체 시간을 묶으려면 이것을 쓴다. 비동기 <c>DoRequest</c> 에는 적용하지 않는다.
    /// </remarks>
    property DeadlineMs: Integer read GetDeadlineMs write SetDeadlineMs;

    /// <summary>
    ///   https 에서 http 로 가는 리다이렉트를 따를지. 기본 False — 따르지 않고 3xx 응답을 그대로 돌려준다.
    /// </summary>
    property AllowInsecureRedirect: Boolean read GetAllowInsecureRedirect write SetAllowInsecureRedirect;

    /// <summary>
    ///   다른 오리진(스킴·호스트·포트)으로 리다이렉트할 때 사용자 헤더를 유지할지. 기본 False —
    ///   <c>Accept*</c>·<c>User-Agent</c>(본문을 보존하는 307/308 이면 <c>Content-Type</c> 도) 만 남기고 모두 뺀다.
    /// </summary>
    /// <remarks>
    ///   주의: 초기화 프로시저(AInitProc)가 넣은 헤더와 요청별 쿠키도 같은 규칙으로 뺀다 —
    ///   <c>Authorization</c>·<c>X-API-Key</c> 같은 자격 증명이 다른 서버로 넘어가지 않게 하기 위해서다.
    /// </remarks>
    property KeepHeadersOnRedirect: Boolean read GetKeepHeadersOnRedirect write SetKeepHeadersOnRedirect;

    // (at the end: the methods before keep their places)
    function GetProxy: THttpProxy;
    procedure SetProxy(const AValue: THttpProxy);
    /// <summary>
    ///   The proxy: its host and port (as ProxyHost, ProxyPort), its account, what it is bypassed for. A new client
    ///   starts with THttpClient.DefaultProxy.
    /// </summary>
    property Proxy: THttpProxy read GetProxy write SetProxy;
  end;

  /// <summary>HTTP 클라이언트 연결 구현</summary>
  THttpClientConnection = class(TSslConnection, IHttpClientConnection)
  private
    FProtocol, FHost: string;
    FPort: Word;
    FServerDock: TServerDock;
    FPending: Integer;
    // 마지막 활동(송수신·체크아웃) 시각, ms(_NowMs). 패킷마다 쓰이므로 스케줄러 힙은 건드리지 않고
    // 이 값만 갱신한다 — 스케줄러가 항목을 꺼낼 때 여기서 실제 기한을 다시 계산한다.
    FActiveTick: Int64;
    // 연결에 요청이 실릴 때마다 늘어난다(요청 락 안). 스케줄러가 판정한 요청과 시간 초과를
    // 집행할 때의 요청이 같은지 가른다 — 그 사이 연결이 재사용됐으면 새 요청을 끊지 않는다.
    FReqSeq: Integer;
    // 스케줄러 힙 안의 자리(-1 = 없음). 스케줄러 락 안에서만 읽고 쓴다.
    FDeadlineSlot: Integer;
    FStatus: Integer; // TRequestStatus

    FCompressType: TCompressType;
    FCallback: THttpResponseProc;

    FRequestObj: THttpClientRequest;
    FRequest: IHttpClientRequest;
    FResponseObj: THttpClientResponse;
    FResponse: IHttpClientResponse;
    FHttpParser: THttpParser;
    FReqLock: ILockable;

    // HTTPS 프록시 CONNECT 터널 상태(평문 CONNECT -> 200 -> TLS 승격)
    FTunnelState: TProxyTunnelState;
    FTunnelBuf: TBytes;

    procedure _OnHeaderData(const ADataPtr: Pointer; const ADataSize: Integer);
    function _OnGetHeaderValue(const AHeaderName: string; out AHeaderValue: string): Boolean;
    procedure _OnBodyBegin;
    procedure _OnBodyData(const ADataPtr: Pointer; const ADataSize: Integer);
    procedure _OnBodyEnd;
    procedure _OnParseBegin;
    procedure _OnParseSuccess;
    procedure _OnParseFailed(const ACode: Integer; const AError: string);

    procedure _BeginRequest; inline;
    procedure _EndRequest; inline;
    function _IsIdle: Boolean; inline;
    procedure _UpdateWatch;
    function _IsIdleout: Boolean;
    function _IsTimeout: Boolean;
    // 지금 상태의 실제 기한(ms). 기한이 없으면 High(Int64). AActive 는 요청 시간 초과 기한인지(아니면 유휴)
    function _DeadlineMs(out AActive: Boolean): Int64;
    // 스케줄러에 지금 상태의 기한을 알린다(더 이르면 앞당긴다). 시간 초과를 관리하지 않는 소켓이면 무시
    procedure _ArmDeadline;
    // ASeq 번째 요청이 아직 실려 있고 기한이 지났으면 408 로 끝내고 닫는다. 끝냈으면 True
    function _ExpireRequest(const ASeq: Integer): Boolean;
    function _SetRequestStatus(const AStatus: TRequestStatus): TRequestStatus;

    procedure _ReqLock; inline;
    procedure _ReqUnlock; inline;
    // 요청·응답 필드를 비운다. 요청 락 안에서 부른다.
    procedure _ReleaseExchange;
    function _CreateRequestHeader(const ABodySize: Int64; AChunked: Boolean): TBytes;

    // HTTPS 프록시 CONNECT 터널: 평문 CONNECT 송신 시작
    procedure _ProxyTunnelConnect;
    // HTTPS 프록시 CONNECT 터널: 평문 응답 수신/파싱. 200 이면 TLS 핸드셰이크로 승격.
    // 헤더 종료(\r\n\r\n) 이후 남은 바이트가 있으면 반환(거의 항상 nil)
    function _ProxyTunnelReceive(const ABuf: Pointer; const ALen: Integer): TBytes;
  protected
    procedure TriggerResponseSuccess; virtual;
    procedure TriggerResponseFailed(const AStatusCode: Integer; const AStatusText: string = ''); virtual;
    procedure TriggerResponseTimeout; virtual;
  protected
    function GetHost: string;
    function GetPort: Word;
    function GetProtocol: string;
    function GetRequestStatus: TRequestStatus;

    procedure ParseRecvData(var ABuf: Pointer; var ALen: Integer); virtual;

    /// <summary>
    ///   101 로 다른 프로토콜(WebSocket 등)로 넘어간 연결인지. 기본 False.
    /// </summary>
    /// <remarks>
    ///   주의: True 면 받은 바이트는 HTTP 응답이 아니라 새 프로토콜의 데이터다 — 「요청하지 않은 바이트」
    ///   검사를 건너뛰고 모두 <see cref="ParseRecvData"/> 로 넘긴다. 업그레이드를 다루는 하위 클래스가 재정의한다.
    /// </remarks>
    function IsProtocolSwitched: Boolean; virtual;

    {$region '내부: 기본 전송 메서드'}
    procedure _Send(const ASource: THttpChunkDataFunc;
      const ASendCb: TConnectionCallback = nil); overload;
    procedure _Send(const AHeaderSource, ABodySource: THttpChunkDataFunc;
      const ASendCb: TConnectionCallback = nil); overload;
    {$endregion}

    {$region '비압축 전송'}
    procedure SendNoCompress(const AChunkSource: THttpChunkDataFunc;
      const ASendCb: TConnectionCallback = nil); overload;
    procedure SendNoCompress(const ABody: Pointer; const ABodySize: NativeInt;
      const ASendCb: TConnectionCallback = nil); overload;
    {$endregion}

    {$region '압축 전송'}
    procedure SendZCompress(const AChunkSource: THttpChunkDataFunc;
      const ACompressType: TCompressType;
      const ASendCb: TConnectionCallback = nil); overload;
    procedure SendZCompress(const ABody: Pointer;
      const ABodySize: NativeInt; const ACompressType: TCompressType;
      const ASendCb: TConnectionCallback = nil); overload;
    {$endregion}

    // 모든 요청 메서드의 핵심
    procedure DoRequest(const ARequest: IHttpClientRequest; const ACallback: THttpResponseProc);
  public
    constructor Create(const AOwner: TSocketBase; const AClientSocket: TSocket;
      const AConnectType: TConnectType; const AConnectCb: TConnectionCallback); override;
    destructor Destroy; override;

    /// <summary>연결 프로토콜(http/https/ws/wss)</summary>
    property Protocol: string read GetProtocol;
    /// <summary>호스트 주소</summary>
    property Host: string read GetHost;
    /// <summary>호스트 포트</summary>
    property Port: Word read GetPort;
    /// <summary>HTTP 요청 현재 상태</summary>
    property RequestStatus: TRequestStatus read GetRequestStatus;
  end;

  /// <summary>HTTP 클라이언트 요청 구현</summary>
  THttpClientRequest = class(TInterfacedObject, IHttpClientRequest)
  private
    FConnection: IHttpClientConnection;

    FUrl, FProtocol, FHost: string;
    FPort: Word;
    FRequestBodyFunc: THttpChunkDataFunc;
    FRequestBody: Pointer;
    FRequestBodySize: NativeInt;
    FResponseStream: TStream;
    FInitProc: THttpRequestInitProc;
    FCallback: THttpResponseProc;
    // dock 큐에 들어간 시각(ms, _NowMs). 큐 대기 시간 초과 판정용 — dock 락 안에서만 읽고 쓴다
    FQueuedTick: Int64;
    // 스케줄러 힙 안의 자리(-1 = 없음). 스케줄러 락 안에서만 읽고 쓴다.
    FDeadlineSlot: Integer;

    FHttpVersion: THttpVersion;
    FMethod: string;
    FPath: string;
    FHeader: THttpHeader;
    FCookies: TRequestCookies;

    procedure _ParseUrl;
  protected
    function GetConnection: IHttpClientConnection;
    function GetHeader: THttpHeader;
    function GetCookies: TRequestCookies;
  public
    constructor Create(
      const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBodyFunc: THttpChunkDataFunc;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    constructor Create(
      const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: Pointer;
      const ABodySize: NativeInt;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    destructor Destroy; override;

    /// <summary>HTTP 연결</summary>
    property Connection: IHttpClientConnection read GetConnection;
    /// <summary>요청 헤더</summary>
    property Header: THttpHeader read GetHeader;
    /// <summary>요청 쿠키</summary>
    property Cookies: TRequestCookies read GetCookies;
  end;

  /// <summary>HTTP 클라이언트 응답 구현</summary>
  THttpClientResponse = class(TInterfacedObject, IHttpClientResponse)
  private
    FConnection: IHttpClientConnection;
    FConnectionObj: THttpClientConnection;

    FRawResponseHeader: string;
    FHttpVer: string;
    FStatusCode: Integer;
    FStatusText: string;
    FContentType: string;
    FContentLength: Int64;
    FTransferEncoding, FContentEncoding: string;
    FIsChunked: Boolean;

    FHeader: THttpHeader;
    FCookies: TResponseCookies;

    FResponseBodyStream: TStream;
    FNeedFreeResponseBodyStream: Boolean;

    procedure _SetResponseStream(const AValue: TStream);
  protected
    function ParseHeader(const ADataPtr: Pointer; const ADataSize: Integer): Boolean;

    procedure TriggerResponseDataBegin; virtual;
    procedure TriggerResponseData(const ABuf: Pointer; const ALen: Integer); virtual;
    procedure TriggerResponseDataEnd; virtual;
  protected
    function GetConnection: IHttpClientConnection;
    function GetHeader: THttpHeader;
    function GetCookies: TResponseCookies;
    function GetContent: TStream;
    function GetContentType: string;
    function GetStatusCode: Integer;
    function GetStatusText: string;
  public
    constructor Create(const AConnection: IHttpClientConnection); overload;
    destructor Destroy; override;

    class function Create(const AStatusCode: Integer; const AStatusText: string = ''): IHttpClientResponse; overload; static;
    /// <summary>상태 코드와 상태 문구를 직접 설정한다(로컬에서 만든 응답용)</summary>
    procedure _SetStatus(const AStatusCode: Integer; const AStatusText: string = '');

    /// <summary>HTTP 연결</summary>
    property Connection: IHttpClientConnection read GetConnection;
    /// <summary>응답 헤더</summary>
    property Header: THttpHeader read GetHeader;
    /// <summary>응답 쿠키</summary>
    property Cookies: TResponseCookies read GetCookies;
    /// <summary>응답 본문 스트림</summary>
    property Content: TStream read GetContent;
    /// <summary>Content-Type 값</summary>
    property ContentType: string read GetContentType;
    /// <summary>HTTP 상태 코드</summary>
    property StatusCode: Integer read GetStatusCode;
    /// <summary>HTTP 상태 문구</summary>
    property StatusText: string read GetStatusText;
  end;

  TRequestQueue = TList<IHttpClientRequest>;
  TClientConnections = TList<IHttpClientConnection>;

  /// <summary>서버(프로토콜·호스트·포트)별 연결과 요청 큐를 관리한다</summary>
  TServerDock = class
  private
    FClientSocket: THttpClientSocket;
    FProtocol, FHost: string;
    FPort: Word;
    FRequestQueue: TRequestQueue;
    FConnections: TClientConnections;
    FConnCount: Integer;
    FLock: ILockable;

    procedure _Lock; inline;
    procedure _Unlock; inline;
    // 지금 요청 하나를 곧바로 처리할 자리(유휴 연결 또는 새 연결 여유)가 있는가
    function  _HasCapacity: Boolean;
    // 큐 대기 요청의 기한(ms). 시간 초과가 꺼져 있으면 NO_DEADLINE
    function  _QueueDueMs(const ARequest: THttpClientRequest): Int64;
  public
    constructor Create(const AClientSocket: THttpClientSocket;
      const AProtocol, AHost: string; const APort: Word);
    destructor Destroy; override;

    /// <summary>연결을 연결 목록에 추가한다</summary>
    procedure AddConnection(const AConnection: IHttpClientConnection);
    /// <summary>연결을 연결 목록에서 제거하고 연결 수를 줄인다</summary>
    procedure RemoveConnection(const AConnection: IHttpClientConnection);
    /// <summary>닫히지 않은 연결 수를 반환한다</summary>
    function GetConnsCount: Integer;
    /// <summary>유휴 상태의 연결을 찾아 반환한다</summary>
    function GetIdleConnection: IHttpClientConnection;

    /// <summary>요청을 대기 큐 끝에 넣고 큐 대기 시간 초과도 함께 건다</summary>
    procedure PushRequest(const ARequest: IHttpClientRequest);
    /// <summary>대기 큐의 첫 요청을 꺼낸다. 큐가 비었으면 False 를 반환한다</summary>
    function PopRequest(out ARequest: IHttpClientRequest): Boolean;

    // 스케줄러가 꺼낸 큐 항목을 판정한다. 아직 큐에 있고 기한이 지났으면 빼내고 True —
    // 콜백은 부르지 않는다(호출자가 모든 락을 놓은 뒤 부른다. 콜백이 새 요청을 넣으면 같은 dock 락을
    // 다시 잡는다). 기한 전이면 새 기한으로 다시 걸고, 이미 연결에 실려 나갔으면 아무것도 하지 않는다.
    /// <summary>큐 대기 요청의 기한이 지났는지 판정한다(지났으면 큐에서 뺀다)</summary>
    function  ExpireQueued(const ARequest: IHttpClientRequest; const ANowMs: Int64): Boolean;

    /// <summary>유휴 연결이 있으면 큐의 다음 요청을 실행한다. 소멸 중이면 아무것도 하지 않는다</summary>
    procedure ProcNext;

    // 모든 요청 메서드의 핵심
    /// <summary>지정한 연결로 요청을 수행한다. 연결이 nil 이면 400 응답으로 끝낸다</summary>
    procedure DoRequest(const AHttpConn: IHttpClientConnection;
      const ARequest: IHttpClientRequest); overload;
    /// <summary>요청을 실행할 연결을 골라 수행한다(유휴 연결을 우선 쓴다)</summary>
    procedure DoRequest(const ARequest: IHttpClientRequest); overload;
  end;

  TServerDockDict = TObjectDictionary<string, TServerDock>;

  /// <summary>HTTP(S) 요청을 서버 단위 dock 으로 나눠 처리하는 소켓</summary>
  THttpClientSocket = class(TSslSocket, IHttpClientSocket)
  private
    FHttpClient: THttpClient;
    FReUseConnection: Boolean;
    FCompressType: TCompressType;
    FServerDockDict: TServerDockDict;
    FServerDockLock: ILockable;
    // 시간 초과 스케줄러(소유하지 않음 — THttpClient 가 만들고 해제한다). nil 이면 이 소켓의 연결·큐는
    // 시간 초과 검사를 받지 않는다(THttpClient.CreateHttpCli 를 거치지 않은 WebSocket 소켓이 그렇다).
    FScheduler: THttpTimeoutScheduler;
    // THttpClient 가 소멸 중이다(StopLoop 전에 세운다). 세워진 뒤로 큐의 요청을 새 연결에 싣지 않는다
    FClosing: Boolean;

    procedure _LockServerDock; inline;
    procedure _UnlockServerDock; inline;

    function _MakeServerDockKey(const AProtocol, AHost: string; const APort: Word): string;
    function _GetServerDock(const AProtocol, AHost: string; const APort: Word;
      out AServerDock: TServerDock): Boolean; overload;
    function _GetServerDock(const AProtocol, AHost: string; const APort: Word): TServerDock; overload;
  protected
    FMaxConnsPerServer: Integer;

    function CreateConnection(const AOwner: TSocketBase; const AClientSocket: TSocket;
      const AConnectType: TConnectType; const AConnectCb: TConnectionCallback): IConnection; override;
    procedure LogicReceived(const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer); override;
    procedure LogicDisconnected(const AConnection: IConnection); override;

    // HTTPS 프록시 CONNECT 터널을 위해 TLS 핸드셰이크/수신 처리를 가로챈다
    procedure TriggerConnected(const AConnection: IConnection); override;
    procedure TriggerReceived(const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer); override;
  public
    constructor Create(const AHttpClient: THttpClient;
      const AIoThreads, AMaxConnsPerServer: Integer; const ASsl, AReUseConnection: Boolean;
      const ACompressType: TCompressType = ctNone); reintroduce; virtual;
    destructor Destroy; override;

    // 모든 요청 메서드의 핵심
    /// <summary>요청을 대상 서버(프로토콜·호스트·포트)의 dock 에 넘긴다</summary>
    procedure DoRequest(const ARequest: IHttpClientRequest); overload;

    // 지금 있는 dock 들의 스냅숏. dock 은 소켓이 해제될 때까지 사전에서 빠지지 않으므로
    // 소켓을 붙잡고 있는 동안 사전 락 밖에서 써도 된다.
    /// <summary>지금 있는 서버 dock 들의 스냅숏을 반환한다</summary>
    function  GetServerDocks: TArray<TServerDock>;
  end;

  /// <summary>
  ///   쿠키 jar 에 보관되는 쿠키 1개.
  /// </summary>
  THttpCookie = class
  private
    FName: string;
    FValue: string;
    FDomain: string;        // 소문자, 선행 점 제거
    FPath: string;
    FExpires: TDateTime;    // 절대 만료(로컬 기준). 0 = 세션 쿠키
    FSecure: Boolean;
    FHttpOnly: Boolean;
    FHostOnly: Boolean;     // True=FDomain 호스트만, False=서브도메인 포함
    FCreatedAt: TDateTime;
    FLastAccess: TDateTime;
  public
    /// <summary>절대 만료를 지난 쿠키인지(세션 쿠키는 항상 False).</summary>
    function IsExpired: Boolean;
    /// <summary>세션 쿠키(만료 미지정)인지.</summary>
    function IsSession: Boolean;
    /// <summary>호스트가 이 쿠키의 도메인 범위에 부합하는지(host-only/서브도메인 규칙).</summary>
    function MatchesHost(const AHost: string): Boolean;
    /// <summary>요청 경로가 이 쿠키의 경로 범위에 부합하는지(RFC 6265 5.1.4).</summary>
    function MatchesPath(const APath: string): Boolean;
    /// <summary>Set-Cookie 형태 문자열(표시/디버깅용).</summary>
    function ToSetCookieString: string;

    /// <summary>쿠키 이름</summary>
    property Name: string read FName;
    /// <summary>쿠키 값(쓰기 가능)</summary>
    property Value: string read FValue write FValue;
    /// <summary>쿠키 도메인(소문자, 선행 점 제거)</summary>
    property Domain: string read FDomain;
    /// <summary>쿠키 경로</summary>
    property Path: string read FPath;
    /// <summary>절대 만료 시각(로컬 기준, 0 이면 세션 쿠키)</summary>
    property Expires: TDateTime read FExpires;
    /// <summary>Secure 속성 여부</summary>
    property Secure: Boolean read FSecure;
    /// <summary>HttpOnly 속성 여부</summary>
    property HttpOnly: Boolean read FHttpOnly;
    /// <summary>호스트 전용 여부(True 면 서브도메인에는 보내지 않는다)</summary>
    property HostOnly: Boolean read FHostOnly;
    /// <summary>생성 시각(로컬 기준)</summary>
    property CreatedAt: TDateTime read FCreatedAt;
    /// <summary>마지막 접근 시각(로컬 기준)</summary>
    property LastAccess: TDateTime read FLastAccess;
  end;

  /// <summary>
  ///   HTTP 클라이언트 쿠키 관리자(쿠키 jar, 스레드 안전).
  /// </summary>
  /// <remarks>
  ///   RFC 6265 단순 구현: host-only/도메인(서브도메인) 매칭, 경로 매칭, Secure 스코프,
  ///   절대 만료(Max-Age/Expires)에 따른 자동 정리, 영구 쿠키 파일 영속화.
  ///   HttpOnly 는 보관/전송엔 영향 없음(스크립트 노출 방지는 클라이언트 영역 밖).
  ///   <para>받지 않는 것: 평문(http) 응답의 Secure 쿠키, Domain 이 한 단계 이름·IP·공개 접미사(일부 목록)인 쿠키,
  ///   IP 로 접속한 응답의 도메인 쿠키. 값은 받은 그대로(퍼센트 디코딩 없이) 보관하고 보낸다.</para>
  /// </remarks>
  THttpCookieJar = class
  private
    FLock: ILockable;
    FItems: TObjectList<THttpCookie>;
    FMaxCount: Integer;     // 총 보관 상한(초과 시 가장 오래 접근 안 된 것부터 제거). 0=무제한
    FMaxPerDomain: Integer; // 도메인당 보관 상한(같은 규칙으로 제거). 0=무제한
    function IndexOf_NoLock(const ADomain, APath, AName: string): Integer;
    procedure PurgeExpired_NoLock;
    procedure EnforceLimit_NoLock(const ADomain: string);
    function Match_NoLock(const AHost, APath: string; const ASsl: Boolean): TArray<THttpCookie>;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>응답의 단일 Set-Cookie 를 요청 맥락(host/path/secure)으로 보관.</summary>
    procedure SetCookie(const AReqHost, AReqPath: string; const AReqSecure: Boolean;
      const ACookie: TResponseCookie);
    /// <summary>응답의 Set-Cookie 묶음을 보관.</summary>
    procedure Store(const AReqHost, AReqPath: string; const AReqSecure: Boolean;
      const ACookies: TResponseCookies); overload;
    /// <summary>하위호환: 경로 '/' 가정.</summary>
    procedure Store(const AHost: string; const ACookies: TResponseCookies); overload;

    /// <summary>요청에 보낼 Cookie 헤더 값(매칭+우선순위 정렬).</summary>
    function CookieHeader(const AHost, APath: string; const ASsl: Boolean): string; overload;
    /// <summary>하위호환: 경로 '/' 가정.</summary>
    function CookieHeader(const AHost: string; const ASsl: Boolean): string; overload;

    /// <summary>주어진 요청 맥락에 매칭되는 쿠키 스냅샷(우선순위 정렬).</summary>
    function GetCookies(const AHost, APath: string; const ASsl: Boolean): TArray<THttpCookie>;
    /// <summary>보관 중인 전체 쿠키 스냅샷.</summary>
    function All: TArray<THttpCookie>;

    /// <summary>보관 중인 모든 쿠키를 제거한다</summary>
    procedure Clear;
    /// <summary>세션 쿠키(만료 미지정)만 제거.</summary>
    procedure ClearSession;
    /// <summary>만료된 쿠키 제거, 제거 수 반환.</summary>
    function PurgeExpired: Integer;
    /// <summary>(domain, path, name) 일치 쿠키 1개 제거.</summary>
    function Remove(const ADomain, APath, AName: string): Boolean;
    /// <summary>해당 호스트에 매칭되는 쿠키 전부 제거, 제거 수 반환.</summary>
    function RemoveHost(const AHost: string): Integer;
    /// <summary>보관 중인 쿠키 수를 반환한다</summary>
    function Count: Integer;

    /// <summary>영구 쿠키를 파일로 저장(세션 쿠키 제외).</summary>
    procedure SaveToFile(const AFileName: string);
    /// <summary>파일에서 쿠키 적재(만료분 자동 제외).</summary>
    procedure LoadFromFile(const AFileName: string);

    /// <summary>총 보관 상한(기본 3000, 0=무제한). 넘으면 가장 오래 접근하지 않은 것부터 지운다.</summary>
    property MaxCount: Integer read FMaxCount write FMaxCount;
    /// <summary>도메인당 보관 상한(기본 50, 0=무제한). 넘으면 그 도메인에서 가장 오래 접근하지 않은 것부터 지운다.</summary>
    property MaxPerDomain: Integer read FMaxPerDomain write FMaxPerDomain;
  end;

  /// <summary>
  ///   HTTP 클라이언트의 시간 초과 스케줄러. 큐 대기 요청·진행 중 요청·유휴 연결의 기한을 최소 힙에 두고,
  ///   가장 이른 기한까지만 잠들었다가 깨어나 만료를 처리하는 전용 스레드다.
  /// </summary>
  /// <remarks>
  ///   THttpClient 가 첫 HTTP(S) 소켓을 만들 때 하나 만든다 — 앱이 직접 만들지 않는다.
  ///   예정된 것이 없으면 INFINITE 로 기다려 전혀 깨어나지 않는다.
  ///   힙 항목은 연결 하나·큐 요청 하나에 하나씩이다. 패킷이 오갈 때는 힙을 건드리지 않고
  ///   연결의 활동 시각만 갱신하며, 항목이 만료될 때 그 시각으로 실제 기한을 다시 재어 아직이면
  ///   다시 건다(게으른 재검사). 기한이 앞당겨지는 전이(요청 시작, 응답 완료)만 힙을 고친다.
  ///   주의: 콜백(408)과 Close 는 스케줄러·dock·연결 락을 모두 놓은 뒤 부른다.
  /// </remarks>
  THttpTimeoutScheduler = class(TThread)
  private type
    TEntry = record
      Due: Int64;
      // 연결 항목이면 Conn/ConnObj, 큐 요청 항목이면 Request/ReqObj/Dock. 인터페이스가 수명을 붙잡는다
      Conn: IHttpClientConnection;
      ConnObj: THttpClientConnection;
      Request: IHttpClientRequest;
      ReqObj: THttpClientRequest;
      Dock: TServerDock;
    end;

    TAction = (
      taNone,
      taQueued,
      taTimeout,
      taIdle
    );
  private
    // 처리 중인 만료 묶음. 스케줄러 스레드만 쓴다(Shutdown 이 그 스레드 위에서 불렸을 때 포함)
    FBatch: TArray<TEntry>;
    FCount: Integer;
    FEvent: TEvent;
    FHeap: TArray<TEntry>;
    FLock: ILockable;
    // 스레드가 잠든 채 깨어나기로 한 시각. 깨어 있으면 -1(무엇을 넣어도 다시 잴 것이므로 신호 불필요)
    FWaitTarget: Int64;
    FWakeCount: Int64;
    function  GetWakeCount: Int64;
    procedure _Decrease(const AIndex: Integer; const ADue: Int64);
    procedure _Insert(const AEntry: TEntry);
    function  _Less(const A, B: Integer): Boolean; inline;
    procedure _Process(const ABatch: TArray<TEntry>; const ANowMs: Int64);
    function  _RemoveAt(const AIndex: Integer): TEntry;
    procedure _SetSlot(const AEntry: TEntry; const ASlot: Integer);
    procedure _SiftDown(AIndex: Integer);
    procedure _SiftUp(AIndex: Integer);
    procedure _Swap(const A, B: Integer);
  protected
    procedure Execute; override;
    procedure TerminatedSet; override;
  public
    /// <summary>스케줄러 스레드를 만들고 곧바로 시작한다(예정이 없으므로 곧장 잠든다).</summary>
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   연결의 지금 상태(진행 중 요청 / 유휴)에 맞는 기한을 건다. 이미 걸려 있으면 더 이를 때만 앞당긴다.
    /// </summary>
    /// <param name="AConn">대상 연결. 이미 닫혔으면 아무것도 하지 않는다.</param>
    procedure ArmConnection(const AConn: THttpClientConnection);

    /// <summary>dock 큐에 들어간 요청의 대기 기한을 건다. 이미 걸려 있으면 더 이를 때만 앞당긴다.</summary>
    /// <param name="ARequest">큐에 넣은 요청</param>
    /// <param name="ADock">요청이 기다리는 dock. 요청이 스케줄러에 있는 동안 살아 있어야 한다.</param>
    /// <param name="ADueMs">기한(ms, 단조 시계). High(Int64) 면 시간 초과 없음(설정이 바뀌면 다시 잰다).</param>
    procedure ArmRequest(const ARequest: THttpClientRequest; const ADock: TServerDock; const ADueMs: Int64);

    /// <summary>
    ///   Timeout·Idleout 설정이 바뀌었을 때 부른다. 모든 항목을 곧바로 다시 재어 새 값으로 다시 건다.
    /// </summary>
    procedure Reschedule;

    /// <summary>닫힌 연결의 항목을 뺀다(없으면 무시).</summary>
    /// <param name="AConn">대상 연결</param>
    procedure RemoveConnection(const AConn: THttpClientConnection);

    /// <summary>큐에서 연결로 나간 요청의 항목을 뺀다(없으면 무시).</summary>
    /// <param name="ARequest">대상 요청</param>
    procedure RemoveRequest(const ARequest: THttpClientRequest);

    /// <summary>
    ///   스레드를 멈추고 남은 항목을 모두 놓는다. 다른 스레드에서 부르면 스레드가 끝날 때까지 기다린다.
    ///   이 뒤로 스케줄러가 부르는 콜백은 없다.
    /// </summary>
    /// <remarks>
    ///   스케줄러 스레드 자신(시간 초과 콜백 안)에서 부르면 기다리지 않는다 — 자신을 기다리면 교착이다.
    ///   그때 스레드는 진행 중인 콜백이 돌아오는 즉시 나머지 처리를 버리고 끝난다.
    /// </remarks>
    procedure Shutdown;

    /// <summary>스레드가 기다림에서 깨어난 횟수(진단용). 예정이 없으면 늘지 않는다.</summary>
    property WakeCount: Int64 read GetWakeCount;
  end;

  /// <summary>HTTP(S) 클라이언트 관리자. 연결 풀·쿠키 jar·리다이렉트·시간 초과를 관리한다</summary>
  THttpClient = class(TInterfacedObject, IHttpClient)
  strict private
    class var FDefaultIOThreads: Integer;
    class var FDefault: IHttpClient;
    class var FDefaultProxy: THttpProxy;

    class constructor Create;
    class destructor Destroy;
  private
    class function GetDefault: IHttpClient; static;
  private
    FIoThreads, FMaxConnsPerServer: Integer;
    FCompressType: TCompressType;
    FLock: ILockable;
    // 첫 HTTP(S) 소켓을 만들 때 함께 만든다(CreateHttpCli) — WebSocket 전용 관리자처럼 HTTP 요청을
    // 한 번도 하지 않는 클라이언트는 스레드를 띄우지 않는다.
    FScheduler: THttpTimeoutScheduler;
    FHttpCli, FHttpsCli: IHttpClientSocket;
    FHttpCliArr: TArray<IHttpClientSocket>;
    FTimeoutMs: Integer;
    FIdleoutMs: Integer;
    FReUseConnection: Boolean;
    FVerifyCert: Boolean;
    FTrustedCaPem: string;
    FUseCookies: Boolean;
    FCookieJar: THttpCookieJar;
    FFollowRedirects: Boolean;
    FMaxRedirects: Integer;
    FProxy: THttpProxy;
    FDeadlineMs: Integer;
    FAllowInsecureRedirect: Boolean;
    FKeepHeadersOnRedirect: Boolean;

    procedure _Reschedule;
    procedure _ApplyTls;
    // 리다이렉트(3xx) 추적: 콜백을 감싸 Location 으로 GET 재요청
    function _RedirectWrap(const ABaseUrl, AOrigMethod: string; const AHttpHeaders: THttpHeader;
      const AOrigBody: Pointer; const AOrigBodySize: NativeInt;
      const AResponseStream: TStream; const AInitProc: THttpRequestInitProc;
      const ARemaining: Integer; const AFinalCb: THttpResponseProc): THttpResponseProc;
    // 리다이렉트 래핑 없이 실제 요청을 수행하는 코어(Pointer 본문)
    procedure _DoRequestCore(const AMethod, AUrl: string; const AHttpHeaders: THttpHeader;
      const ARequestBody: Pointer; const ABodySize: NativeInt; const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc; const ACallback: THttpResponseProc);
  protected
    procedure _Lock; inline;
    procedure _Unlock; inline;

    function CreateHttpCli(const AProtocol: string): IHttpClientSocket; virtual;

    function GetIdleout: Integer;
    function GetIoThreads: Integer;
    function GetMaxConnsPerServer: Integer;
    function GetReUseConnection: Boolean;
    function GetTimeout: Integer;
    function GetVerifyCert: Boolean;
    function GetUseCookies: Boolean;
    function GetFollowRedirects: Boolean;
    function GetMaxRedirects: Integer;
    function GetProxyHost: string;
    function GetProxyPort: Word;
    function GetIdleoutMs: Integer;
    function GetTimeoutMs: Integer;
    function GetTrustedCaPem: string;

    procedure SetIdleout(const AValue: Integer);
    procedure SetIoThreads(const AValue: Integer);
    procedure SetMaxConnsPerServer(const AValue: Integer);
    procedure SetReUseConnection(const AValue: Boolean);
    procedure SetTimeout(const AValue: Integer);
    procedure SetVerifyCert(const AValue: Boolean);
    procedure SetUseCookies(const AValue: Boolean);
    procedure SetFollowRedirects(const AValue: Boolean);
    procedure SetMaxRedirects(const AValue: Integer);
    procedure SetProxyHost(const AValue: string);
    procedure SetProxyPort(const AValue: Word);
    procedure SetIdleoutMs(const AValue: Integer);
    procedure SetTimeoutMs(const AValue: Integer);
    procedure SetTrustedCaPem(const AValue: string);
    function GetDeadlineMs: Integer;
    procedure SetDeadlineMs(const AValue: Integer);
    function GetAllowInsecureRedirect: Boolean;
    procedure SetAllowInsecureRedirect(const AValue: Boolean);
    function GetKeepHeadersOnRedirect: Boolean;
    procedure SetKeepHeadersOnRedirect(const AValue: Boolean);
  public
    constructor Create(const AIoThreads, AMaxConnsPerServer: Integer;
      const ACompressType: TCompressType = ctNone); overload;
    constructor Create(const AIoThreads: Integer = 4;
      const ACompressType: TCompressType = ctNone); overload;
    destructor Destroy; override;

    /// <summary>지정한 프로토콜의 소켓을 미리 만든다</summary>
    procedure Prepare(const AProtocols: array of string);

    /// <summary>
    ///   URL 의 오리진(<c>스킴://호스트:포트</c>, 소문자, 기본 포트를 채운다). 리다이렉트가 같은 오리진인지 가를 때 쓰는 값이다.
    /// </summary>
    /// <remarks><c>https://A.com/x</c> 와 <c>https://a.com:443/y</c> 는 같은 <c>https://a.com:443</c> 이다. 사용자 정보는 뺀다.</remarks>
    class function UrlOrigin(const AUrl: string): string; static;

    /// <summary>진행 중인 모든 요청을 취소하고 모든 연결을 닫는다</summary>
    procedure CancelAll; virtual;

    {$region '원시 데이터 요청'}
    // 모든 요청 메서드의 핵심
    /// <summary>청크 데이터 함수로 본문을 보내는 원시 데이터 요청</summary>
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: THttpChunkDataFunc;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload; virtual;

    /// <summary>메모리 포인터와 크기로 본문을 보내는 원시 데이터 요청</summary>
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: Pointer; const ABodySize: NativeInt;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    /// <summary>바이트 배열의 일부 구간을 본문으로 보내는 요청</summary>
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: TBytes; const AOffset, ACount: NativeInt;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    /// <summary>바이트 배열 전체를 본문으로 보내는 요청</summary>
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: TBytes;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    /// <summary>스트림의 일부 구간을 본문으로 보내는 요청</summary>
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: TStream; const AOffset, ACount: Int64;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    /// <summary>스트림 전체를 본문으로 보내는 요청</summary>
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: TStream;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;
    {$endregion}

    // application/x-www-form-urlencoded 요청
    /// <summary>application/x-www-form-urlencoded 형식 요청</summary>
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: TFormUrlEncoded;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    // multipart/form-data 데이터 요청
    /// <summary>multipart/form-data 형식 요청</summary>
    procedure DoRequest(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader;
      const ARequestBody: THttpMultiPartFormData;
      const AResponseStream: TStream;
      const AInitProc: THttpRequestInitProc;
      const ACallback: THttpResponseProc); overload;

    // 동기(블로킹) 요청
    /// <summary>요청을 보내고 응답이 올 때까지 기다려 반환한다</summary>
    function Request(const AMethod, AUrl: string;
      const AHttpHeaders: THttpHeader = nil;
      const ARequestBody: TBytes = nil;
      const AResponseStream: TStream = nil): IHttpClientResponse;
    /// <summary>GET 요청을 동기로 수행한다</summary>
    function Get(const AUrl: string;
      const AResponseStream: TStream = nil;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;
    /// <summary>POST 요청을 동기로 수행한다</summary>
    function Post(const AUrl: string;
      const ARequestBody: TBytes;
      const AResponseStream: TStream = nil;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;
    /// <summary>PUT 요청을 동기로 수행한다</summary>
    function Put(const AUrl: string;
      const ARequestBody: TBytes;
      const AResponseStream: TStream = nil;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;
    /// <summary>PATCH 요청을 동기로 수행한다</summary>
    function Patch(const AUrl: string;
      const ARequestBody: TBytes;
      const AResponseStream: TStream = nil;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;
    /// <summary>DELETE 요청을 동기로 수행한다</summary>
    function Delete(const AUrl: string;
      const ARequestBody: TBytes = nil;
      const AResponseStream: TStream = nil;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;
    /// <summary>HEAD 요청을 동기로 수행한다</summary>
    function Head(const AUrl: string;
      const AHttpHeaders: THttpHeader = nil): IHttpClientResponse;

    /// <summary>새 클라이언트가 쓰는 기본 IO 스레드 수(기본 4)</summary>
    class property DefaultIOThreads: Integer read FDefaultIOThreads write FDefaultIOThreads;
    class property &Default: IHttpClient read GetDefault;
    /// <summary>The proxy a client starts with (the application's: set it before the first client).</summary>
    class property DefaultProxy: THttpProxy read FDefaultProxy write FDefaultProxy;
    function GetProxy: THttpProxy;
    procedure SetProxy(const AValue: THttpProxy);
    property Proxy: THttpProxy read GetProxy write SetProxy;

    /// <summary>연결 유휴 시간(초, 기본 10). 밀리초 단위는 IdleoutMs 를 쓴다</summary>
    property Idleout: Integer read GetIdleout write SetIdleout;

    /// <summary>
    ///   연결 유휴 시간(밀리초). 응답을 마친 연결이 이만큼 쓰이지 않으면 닫는다. 0 이하면 닫지 않는다(기본 10000).
    /// </summary>
    /// <remarks>
    ///   <see cref="Idleout"/>(초)과 같은 값이다 — 어느 쪽을 써도 다른 쪽이 따라 바뀐다.
    /// </remarks>
    property IdleoutMs: Integer read GetIdleoutMs write SetIdleoutMs;
    /// <summary>IO 스레드 수</summary>
    property IoThreads: Integer read GetIoThreads write SetIoThreads;
    /// <summary>서버당 최대 연결 수</summary>
    property MaxConnsPerServer: Integer read GetMaxConnsPerServer write SetMaxConnsPerServer;
    /// <summary>응답 후 연결을 재사용할지 여부</summary>
    property ReUseConnection: Boolean read GetReUseConnection write SetReUseConnection;
    /// <summary>요청 시간 초과(초, 기본 120). 밀리초 단위는 TimeoutMs 를 쓴다</summary>
    property Timeout: Integer read GetTimeout write SetTimeout;

    /// <summary>
    ///   요청 시간 초과(밀리초). 연결에 실린 요청은 마지막 송수신 뒤로, 연결 자리를 기다리는 요청은
    ///   큐에 들어간 뒤로 이만큼 지나면 408 로 끝난다. 0 이하면 검사하지 않는다(기본 120000).
    /// </summary>
    /// <remarks>
    ///   <see cref="Timeout"/>(초)과 같은 값이다 — 어느 쪽을 써도 다른 쪽이 따라 바뀐다.
    ///   만료는 기한 순 스케줄러가 처리하므로 수십 ms 안에 알린다.
    /// </remarks>
    property TimeoutMs: Integer read GetTimeoutMs write SetTimeoutMs;
    /// <summary>HTTPS 인증서 검증 여부</summary>
    property VerifyCert: Boolean read GetVerifyCert write SetVerifyCert;
    /// <summary>시스템 신뢰 저장소에 더해 믿을 CA(PEM). 이 클라이언트 안에서만 쓰인다.</summary>
    property TrustedCaPem: string read GetTrustedCaPem write SetTrustedCaPem;
    /// <summary>쿠키 자동 저장·전송 여부</summary>
    property UseCookies: Boolean read GetUseCookies write SetUseCookies;
    /// <summary>3xx 리다이렉트 자동 추적 여부</summary>
    property FollowRedirects: Boolean read GetFollowRedirects write SetFollowRedirects;
    /// <summary>최대 리다이렉트 추적 횟수</summary>
    property MaxRedirects: Integer read GetMaxRedirects write SetMaxRedirects;
    /// <summary>HTTP 프록시 호스트</summary>
    property ProxyHost: string read GetProxyHost write SetProxyHost;
    /// <summary>HTTP 프록시 포트</summary>
    property ProxyPort: Word read GetProxyPort write SetProxyPort;
    /// <summary>동기 요청 전체 기한(밀리초, 0 이하 = 없음)</summary>
    property DeadlineMs: Integer read GetDeadlineMs write SetDeadlineMs;
    /// <summary>https → http 리다이렉트를 따를지(기본 False)</summary>
    property AllowInsecureRedirect: Boolean read GetAllowInsecureRedirect write SetAllowInsecureRedirect;
    /// <summary>다른 오리진 리다이렉트에서 사용자 헤더를 유지할지(기본 False)</summary>
    property KeepHeadersOnRedirect: Boolean read GetKeepHeadersOnRedirect write SetKeepHeadersOnRedirect;

    // 쿠키 자Ar(UseCookies=True 일 때 자동 저장/전송). 직접 Clear 등 가능.
    /// <summary>쿠키 관리자(쿠키 jar)</summary>
    property CookieJar: THttpCookieJar read FCookieJar;
  end;

const
  SND_BUF_SIZE = 32768;

implementation

{$REGION 'uses'}
uses
  System.Diagnostics,
  System.Generics.Defaults,
  Net.HttpCompress,
  System.DateUtilsExt,   // 인라인 THttpUtils.RFC1123_DateToStr 이 펼쳐지려면 여기 있어야 한다(H2443)
  System.Log,
  System.Base64,
  Winapi.Windows;
{$ENDREGION}

{$REGION 'THttpProxy'}

function THttpProxy.Applies(const AHost: string): Boolean;
begin
  if Host = '' then
    Exit(False);
  var Name := LowerCase(AHost);
  if Name.StartsWith('[') and Name.EndsWith(']') then
    Name := Copy(Name, 2, Length(Name) - 2);
  { this computer: never through a proxy }
  if (Name = 'localhost') or (Name = '::1') or Name.StartsWith('127.') then
    Exit(False);
  for var Entry in LowerCase(Bypass).Split([';', ',', ' '], TStringSplitOptions.ExcludeEmpty) do
  begin
    var Pattern := Trim(Entry);
    if Pattern.StartsWith('[') and Pattern.EndsWith(']') then
      Pattern := Copy(Pattern, 2, Length(Pattern) - 2);
    if Pattern = '<local>' then
    begin
      if not Name.Contains('.') then
        Exit(False);
    end
    else if Pattern = '*' then
      Exit(False)
    else if Pattern.StartsWith('*') then
    begin
      if Name.EndsWith(Copy(Pattern, 2, MaxInt)) then
        Exit(False);
    end
    else if Name = Pattern then
      Exit(False);
  end;
  Result := True;
end;

function THttpProxy.Authorization: string;
begin
  if User = '' then
    Exit('');
  Result := 'Basic ' + TBase64.Encode(TEncoding.UTF8.GetBytes(User + ':' + Password));
end;

class function THttpProxy.Parse(const AAddress: string): THttpProxy;

  function UrlDecoded(const AText: string): string;
  begin
    var Bytes: TBytes := nil;
    var Index := 1;
    while Index <= Length(AText) do
    begin
      if (AText[Index] = '%') and (Index + 2 <= Length(AText)) then
      begin
        Bytes := Bytes + [Byte(StrToIntDef('$' + Copy(AText, Index + 1, 2), Ord('?')))];
        Inc(Index, 3);
      end
      else
      begin
        Bytes := Bytes + TEncoding.UTF8.GetBytes(AText[Index]);
        Inc(Index);
      end;
    end;
    Result := TEncoding.UTF8.GetString(Bytes);
  end;

begin
  Result := Default(THttpProxy);
  var Address := Trim(AAddress);
  var Scheme := Pos('://', Address);
  if Scheme > 0 then
    Address := Copy(Address, Scheme + 3, MaxInt);
  var Slash := Pos('/', Address);
  if Slash > 0 then
    Address := Copy(Address, 1, Slash - 1);
  var At := LastDelimiter('@', Address);
  if At > 0 then
  begin
    var Account := Copy(Address, 1, At - 1);
    Address := Copy(Address, At + 1, MaxInt);
    var Colon := Pos(':', Account);
    if Colon > 0 then
    begin
      Result.User := UrlDecoded(Copy(Account, 1, Colon - 1));
      Result.Password := UrlDecoded(Copy(Account, Colon + 1, MaxInt));
    end
    else
      Result.User := UrlDecoded(Account);
  end;
  { host:port, [v6]:port }
  Result.Port := 80;
  var PortAt := LastDelimiter(':', Address);
  if (PortAt > 0) and (PortAt > LastDelimiter(']', Address)) then
  begin
    Result.Port := StrToIntDef(Copy(Address, PortAt + 1, MaxInt), 80);
    Address := Copy(Address, 1, PortAt - 1);
  end;
  Result.Host := Address;
end;

class function THttpProxy.FromEnvironment(out AProxy: THttpProxy): Boolean;

  function EnvironmentValue(const AName: string): string;
  begin
    Result := Trim(GetEnvironmentVariable(AName));
    if Result = '' then
      Result := Trim(GetEnvironmentVariable(LowerCase(AName)));
  end;

begin
  AProxy := Default(THttpProxy);
  var Address := '';
  for var Name in ['HTTPS_PROXY', 'HTTP_PROXY', 'ALL_PROXY'] do
  begin
    Address := EnvironmentValue(Name);
    if Address <> '' then
      Break;
  end;
  if Address = '' then
    Exit(False);
  AProxy := Parse(Address);
  if AProxy.Host = '' then
    Exit(False);
  { NO_PROXY: a, .b, *.c, * }
  var Bypass := '';
  for var Entry in EnvironmentValue('NO_PROXY').Split([',', ';', ' '], TStringSplitOptions.ExcludeEmpty) do
  begin
    var Name := Trim(Entry);
    if Name = '*' then
    begin
      AProxy := Default(THttpProxy);
      Exit(True);
    end;
    if Name.StartsWith('.') then
      Bypass := Bypass + ';*' + Name + ';' + Copy(Name, 2, MaxInt)
    else
      Bypass := Bypass + ';' + Name;
  end;
  AProxy.Bypass := Copy(Bypass, 2, MaxInt);
  Result := True;
end;

{ a value of HKEY_CURRENT_USER\<AKey>: a string's text, a DWORD's number as text; '' none }
function UserRegistryValue(const AKey, AName: string): string;
begin
  Result := '';
  var Key: HKEY := 0;
  if RegOpenKeyExW(HKEY_CURRENT_USER, PWideChar(AKey), 0, KEY_READ, Key) <> ERROR_SUCCESS then
    Exit;
  try
    var Kind: DWORD := 0;
    var Size: DWORD := 0;
    if RegQueryValueExW(Key, PWideChar(AName), nil, @Kind, nil, @Size) <> ERROR_SUCCESS then
      Exit;
    if Kind = REG_DWORD then
    begin
      var Number: DWORD := 0;
      Size := SizeOf(Number);
      if RegQueryValueExW(Key, PWideChar(AName), nil, nil, @Number, @Size) = ERROR_SUCCESS then
        Result := IntToStr(Number);
    end
    else if ((Kind = REG_SZ) or (Kind = REG_EXPAND_SZ)) and (Size > 0) then
    begin
      var Text: array of WideChar;
      SetLength(Text, Size div SizeOf(WideChar) + 1);
      if RegQueryValueExW(Key, PWideChar(AName), nil, nil, @Text[0], @Size) = ERROR_SUCCESS then
      begin
        Text[High(Text)] := #0;
        Result := string(PWideChar(@Text[0]));
      end;
    end;
  finally
    RegCloseKey(Key);
  end;
end;

class function THttpProxy.FromWindows(out AProxy: THttpProxy): Boolean;
const
  SETTINGS = 'Software\Microsoft\Windows\CurrentVersion\Internet Settings';
begin
  AProxy := Default(THttpProxy);
  if StrToIntDef(UserRegistryValue(SETTINGS, 'ProxyEnable'), 0) = 0 then
    Exit(False);
  var Server := Trim(UserRegistryValue(SETTINGS, 'ProxyServer'));
  { one for all, or per scheme: http=a:80;https=b:443 }
  if Server.Contains('=') then
  begin
    var ForHttps := '';
    var ForHttp := '';
    for var Part in Server.Split([';'], TStringSplitOptions.ExcludeEmpty) do
    begin
      var Equals := Pos('=', Part);
      var Scheme := LowerCase(Trim(Copy(Part, 1, Equals - 1)));
      if Scheme = 'https' then
        ForHttps := Trim(Copy(Part, Equals + 1, MaxInt))
      else if Scheme = 'http' then
        ForHttp := Trim(Copy(Part, Equals + 1, MaxInt));
    end;
    Server := if ForHttps <> '' then ForHttps else ForHttp;
  end;
  if Server = '' then
    Exit(False);
  AProxy := Parse(Server);
  AProxy.Bypass := UserRegistryValue(SETTINGS, 'ProxyOverride');
  Result := AProxy.Host <> '';
end;

{$ENDREGION}

const
  // 기한 없음(시간 초과 끔). 힙 맨 아래에 머물러 스케줄러를 깨우지 않는다
  NO_DEADLINE = High(Int64);

// 기한 계산용 단조 시계(ms). 주의: GetTickCount64 는 15.6ms 단위로 뛰어 짧은 Timeout 에서 기한이
// 그만큼 일찍 잡힌다 — QPC 로 잰다.
function _NowMs: Int64;
begin
  Result := (TStopwatch.GetTimeStamp * 1000) div TStopwatch.Frequency;
end;

function _SecToMs(const ASec: Integer): Integer;
begin
  Result := Integer(EnsureRange(Int64(ASec) * 1000, -MaxInt, MaxInt));
end;

// 주의: 1초 미만은 올림한다 — 내림하면 0.3초가 0 이 되어 읽는 쪽에는 「시간 초과 꺼짐」으로 보인다
function _MsToSec(const AMs: Integer): Integer;
begin
  if (AMs > 0) then
  begin
    Result := Integer((Int64(AMs) + 999) div 1000);
  end
  else
  begin
    Result := AMs div 1000;
  end;
end;

/// <summary>IPv6 리터럴이면 대괄호로 감싼다(RFC 3986 §3.2.2). 이미 감쌌거나 이름이면 그대로.</summary>
function _BracketHost(const AHost: string): string;
begin
  if (AHost.IndexOf(':') >= 0) and not AHost.StartsWith('[') then
  begin
    Result := '[' + AHost + ']';
  end
  else
  begin
    Result := AHost;
  end;
end;

/// <summary>요청줄에 실을 경로+쿼리를 RFC 3986 에 맞게 인코딩한다.</summary>
/// <remarks>
///   주의: 이미 인코딩된 <c>%XX</c> 는 그대로 둔다(RFC 3986 §2.4 — 인코딩은 한 번만).
///   UrlEncode 를 통째로 씌우면 <c>%20</c> 이 <c>%2520</c> 이 되고, 쿼리의 <c>+</c>(공백)가
///   <c>%2B</c>(더하기)로 뜻이 바뀐다. 경로·쿼리에 그대로 쓸 수 있는 문자(unreserved ·
///   sub-delims · ':' · '@' · '/' · '?')는 두고, 그 밖(공백·한글·제어 문자 등)만 인코딩한다.
/// </remarks>
function EncodeRequestTarget(const ATarget: string): string;
const
  HEX_CHARS: array[0..15] of Char = (
    '0', '1', '2', '3', '4', '5', '6', '7',
    '8', '9', 'A', 'B', 'C', 'D', 'E', 'F'
  );
begin
  var LBytes := TEncoding.UTF8.GetBytes(ATarget);
  var LSB := TStringBuilder.Create(Length(LBytes) * 3);
  try
    var LIdx := 0;
    while (LIdx < Length(LBytes)) do
    begin
      var C := LBytes[LIdx];
      if (C = Ord('%')) and (LIdx + 2 < Length(LBytes))
        and CharInSet(Char(LBytes[LIdx + 1]), ['0'..'9', 'A'..'F', 'a'..'f'])
        and CharInSet(Char(LBytes[LIdx + 2]), ['0'..'9', 'A'..'F', 'a'..'f']) then
      begin
        LSB.Append('%').Append(Char(LBytes[LIdx + 1])).Append(Char(LBytes[LIdx + 2]));
        Inc(LIdx, 3);
        Continue;
      end;

      if CharInSet(Char(C), ['A'..'Z', 'a'..'z', '0'..'9', '-', '.', '_', '~',
        '!', '$', '&', '''', '(', ')', '*', '+', ',', ';', '=', ':', '@', '/', '?']) then
      begin
        LSB.Append(Char(C));
      end
      else
      begin
        LSB.Append('%').Append(HEX_CHARS[C shr 4]).Append(HEX_CHARS[C and $F]);
      end;

      Inc(LIdx);
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{ THttpClientConnection }

constructor THttpClientConnection.Create(const AOwner: TSocketBase;
  const AClientSocket: TSocket; const AConnectType: TConnectType;
  const AConnectCb: TConnectionCallback);
begin
  inherited Create(AOwner, AClientSocket, AConnectType, AConnectCb);

  FHttpParser := THttpParser.Create;
  // 악성 서버가 무한 헤더/거짓 Content-Length 로 OOM 유도하는 것을 방지하는 안전 기본값.
  // 사용자가 더 큰 응답을 받아야 한다면 THttpClient 측에 노출된 프로퍼티로 조정.
  FHttpParser.MaxHeaderSize := 1 * 1024 * 1024;     // 1MB
  FHttpParser.MaxBodyDataSize := DEFAULT_MAX_RESPONSE_BODY;
  FHttpParser.IsResponse := True;   // 길이 없는 응답 본문은 연결이 닫힐 때까지 읽는다
  FHttpParser.OnHeaderData := _OnHeaderData;
  FHttpParser.OnGetHeaderValue := _OnGetHeaderValue;
  FHttpParser.OnBodyBegin := _OnBodyBegin;
  FHttpParser.OnBodyData := _OnBodyData;
  FHttpParser.OnBodyEnd := _OnBodyEnd;
  FHttpParser.OnParseBegin := _OnParseBegin;
  FHttpParser.OnParseSuccess := _OnParseSuccess;
  FHttpParser.OnParseFailed := _OnParseFailed;

  // 요청을 보내야만 새 연결이 생성되므로
  // 연결 상태를 바로 잠가서
  // 다른 요청이 점유하지 못하도록 함
  FDeadlineSlot := -1;
  _BeginRequest;

  FReqLock := TSafeObject.Create;
  FCompressType := (AOwner as THttpClientSocket).FCompressType;
end;

procedure THttpClientConnection.DoRequest(const ARequest: IHttpClientRequest;
  const ACallback: THttpResponseProc);
var
  LConnection: IHttpClientConnection;
  LRequestObj: THttpClientRequest;
  LChunkDataFunc: THttpChunkDataFunc;
  LRequestBody: Pointer;
  LRequestBodySize: NativeInt;
begin
  LConnection := Self;
  LRequestObj := ARequest as THttpClientRequest;
  LRequestObj.FConnection := LConnection;

  // 초기화 함수 호출
  if Assigned(LRequestObj.FInitProc) then
    LRequestObj.FInitProc(ARequest);

  // 압축 방식
  if (FCompressType <> ctNone) then
    LRequestObj.FHeader[HEADER_CONTENT_ENCODING] := ZLIB_CONTENT_ENCODING[FCompressType];

  _ReqLock;
  try
    // 요청 객체 저장
    FRequestObj := LRequestObj;
    FRequest := ARequest;
    AtomicIncrement(FReqSeq);

    // 응답 콜백 설정
    if Assigned(ACallback) then
      FCallback := ACallback
    else
      FCallback := FRequestObj.FCallback;

    LChunkDataFunc := FRequestObj.FRequestBodyFunc;
    LRequestBody := FRequestObj.FRequestBody;
    LRequestBodySize := FRequestObj.FRequestBodySize;

    // 주의: 본문 상한은 요청마다 다시 정한다 — 연결이 재사용되므로 앞 요청의 값이 남는다.
    if (FRequestObj.FResponseStream is THttpResponseSink) then
    begin
      FHttpParser.MaxBodyDataSize := THttpResponseSink(FRequestObj.FResponseStream).MaxBodySize;
    end
    else
    begin
      FHttpParser.MaxBodyDataSize := DEFAULT_MAX_RESPONSE_BODY;
    end;
  finally
    _ReqUnlock;
  end;

  // 요청 전송
  if Assigned(LChunkDataFunc) then
  begin
    SendZCompress(
      LChunkDataFunc,
      FCompressType);
  end else
  begin
    SendZCompress(
      LRequestBody,
      LRequestBodySize,
      FCompressType);
  end;
end;

destructor THttpClientConnection.Destroy;
begin
  _Lock;
  try
    if Assigned(FCallback) then
      TriggerResponseFailed(400, 'Connection destroyed');
  finally
    _Unlock;
  end;

  FreeAndNil(FHttpParser);

  inherited;
end;

function THttpClientConnection.GetHost: string;
begin
  Result := FHost;
end;

function THttpClientConnection.GetPort: Word;
begin
  Result := FPort;
end;

function THttpClientConnection.GetProtocol: string;
begin
  Result := FProtocol;
end;

function THttpClientConnection.GetRequestStatus: TRequestStatus;
begin
  Result := TRequestStatus(AtomicCmpExchange(FStatus, 0, 0));
end;

function THttpClientConnection.IsProtocolSwitched: Boolean;
begin
  Result := False;
end;

procedure THttpClientConnection.ParseRecvData(var ABuf: Pointer;
  var ALen: Integer);
begin
  _UpdateWatch;

  FHttpParser.Decode(ABuf, ALen);
end;

procedure THttpClientConnection.SendNoCompress(
  const AChunkSource: THttpChunkDataFunc;
  const ASendCb: TConnectionCallback);
{
HTTP 헤더\r\n\r\n
청크 크기\r\n
청크 내용
\r\n청크 크기\r\n
청크 내용
\r\n0\r\n\r\n
}
type
  TChunkState = (csHead, csBody, csDone);
const
  CHUNK_END: array [0..6] of Byte = (13, 10, 48, 13, 10, 13, 10); // \r\n0\r\n\r\n
var
  LHeaderBytes, LChunkHeader: TBytes;
  LChunked, LIsFirstChunk: Boolean;
  LChunkState: TChunkState;
  LChunkData: Pointer;
  LChunkSize: NativeInt;
begin
  // 먼저 첫 번째 데이터 청크를 가져옴
  // 데이터가 있을 때만 chunked 방식으로 데이터를 전송해야 함
  if Assigned(AChunkSource) then
  begin
    LChunked := AChunkSource(@LChunkData, @LChunkSize)
      and (LChunkData <> nil)
      and (LChunkSize > 0);
  end else
    LChunked := False;

  LIsFirstChunk := True;
  LChunkState := csHead;

  _Send(
    // HEADER
    function(const AData: PPointer; const ADataSize: PNativeInt): Boolean
    begin
      LHeaderBytes := _CreateRequestHeader(0, LChunked);

      AData^ := @LHeaderBytes[0];
      ADataSize^ := Length(LHeaderBytes);

      Result := (ADataSize^ > 0);
    end,
    // BODY
    function(const AData: PPointer; const ADataSize: PNativeInt): Boolean
    begin
      if not LChunked then Exit(False);

      case LChunkState of
        csHead:
          begin
            if LIsFirstChunk then
            begin
              LIsFirstChunk := False;
              LChunkHeader := [];
            end else
            begin
              LChunkData := nil;
              LChunkSize := 0;
              if not Assigned(AChunkSource)
                or not AChunkSource(@LChunkData, @LChunkSize)
                or (LChunkData = nil)
                or (LChunkSize <= 0) then
              begin
                LChunkState := csDone;

                AData^ := @CHUNK_END[0];
                ADataSize^ := Length(CHUNK_END);

                Result := (ADataSize^ > 0);

                Exit;
              end;

              LChunkHeader := [13, 10];
            end;

            // FPC 컴파일러는 Linux 에서 BUG 가 있음(FPC 3.3.1)
            // 함수가 반환한 바이트 배열을 다른 바이트 배열과 더하기 연산으로 직접 연결할 수 없음
            // 실제로 더하기 연산으로 바이트 배열을 연결하면 그 외에도 여러 가지 이상이 발생함
            // 그래서 TArrayUtils.Concat 을 사용하여 연결하도록 변경함
            LChunkHeader := TArrayUtils<Byte>.Concat([
              LChunkHeader,
              TEncoding.ANSI.GetBytes(IntToHex(LChunkSize, 0)),
              [13, 10]
            ]);

            LChunkState := csBody;

            AData^ := @LChunkHeader[0];
            ADataSize^ := Length(LChunkHeader);

            Result := (ADataSize^ > 0);
          end;

        csBody:
          begin
            LChunkState := csHead;

            AData^ := LChunkData;
            ADataSize^ := LChunkSize;

            Result := (ADataSize^ > 0);
          end;

        csDone:
          begin
            Result := False;
          end;
      else
        Result := False;
      end;
    end,
    // CALLBACK
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      LHeaderBytes := nil;
      LChunkHeader := nil;

      if Assigned(ASendCb) then
        ASendCb(AConnection, ASuccess);
    end);
end;

procedure THttpClientConnection.SendNoCompress(const ABody: Pointer;
  const ABodySize: NativeInt; const ASendCb: TConnectionCallback);
var
  P: PByte;
  LBodySize: NativeInt;
  LHeaderBytes: TBytes;
begin
  P := ABody;
  LBodySize := ABodySize;

  _Send(
    // HEADER
    function(const AData: PPointer; const ADataSize: PNativeInt): Boolean
    begin
      LHeaderBytes := _CreateRequestHeader(LBodySize, False);

      AData^ := @LHeaderBytes[0];
      ADataSize^ := Length(LHeaderBytes);

      Result := (ADataSize^ > 0);
    end,
    // BODY
    function(const AData: PPointer; const ADataSize: PNativeInt): Boolean
    begin
      AData^ := P;
      ADataSize^ := Min(LBodySize, SND_BUF_SIZE);
      Result := (ADataSize^ > 0);

      if (LBodySize > SND_BUF_SIZE) then
      begin
        Inc(P, SND_BUF_SIZE);
        Dec(LBodySize, SND_BUF_SIZE);
      end else
      begin
        LBodySize := 0;
        P := nil;
      end;
    end,
    // CALLBACK
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      LHeaderBytes := nil;

      if Assigned(ASendCb) then
        ASendCb(AConnection, ASuccess);
    end);
end;

procedure THttpClientConnection.SendZCompress(
  const AChunkSource: THttpChunkDataFunc;
  const ACompressType: TCompressType; const ASendCb: TConnectionCallback);
{
  이 메서드는 압축과 데이터 전송을 동시에 수행하므로, 무한히 큰 청크 데이터의 압축 전송을 지원하면서도
  메모리와 CPU 를 많이 점유하지 않음

  zlib 참고 매뉴얼: http://www.zlib.net/zlib_how.html
}
var
  LZStream: TZStreamRec;
  LZFlush: Integer;
  LZResult: Integer;
  LOutSize: Integer;
  LBuffer: TBytes;
begin
  if (ACompressType = ctNone) then
  begin
    SendNoCompress(AChunkSource, ASendCb);
    Exit;
  end;

  SetLength(LBuffer, SND_BUF_SIZE);

  FillChar(LZStream, SizeOf(TZStreamRec), 0);
  LZResult := Z_OK;
  LZFlush := Z_NO_FLUSH;

  if (deflateInit2(LZStream, Z_DEFAULT_COMPRESSION,
    Z_DEFLATED, ZLIB_WINDOW_BITS[ACompressType], 8, Z_DEFAULT_STRATEGY) <> Z_OK) then
  begin
    TriggerResponseFailed(400, 'deflateInit2 failed');

    Exit;
  end;

  SendNoCompress(
    // CHUNK
    function(const AData: PPointer; const ADataSize: PNativeInt): Boolean
    var
      LChunkData: Pointer;
      LChunkSize: NativeInt;
    begin
      repeat
        // deflate(LZStream, Z_FINISH) 가 호출된 후
        // Z_STREAM_END 를 반환하면 모든 데이터 처리가 완료되었음을 의미
        if (LZResult = Z_STREAM_END) then
        begin
          AData^ := nil;
          ADataSize^ := 0;
          Exit(False);
        end;

        // 입력 버퍼 처리가 완료됨
        // 새 데이터를 채워야 함
        if (LZStream.avail_in = 0) then
        begin
          LChunkData := nil;
          LChunkSize := 0;
          if not Assigned(AChunkSource)
            or not AChunkSource(@LChunkData, @LChunkSize)
            or (LChunkData = nil)
            or (LChunkSize <= 0) then
            LZFlush := Z_FINISH // 후속 데이터가 없으면 압축 종료 준비
          else
            LZFlush := Z_NO_FLUSH;

          // 압축 데이터 입력 버퍼
          LZStream.avail_in := LChunkSize;
          LZStream.next_in := LChunkData;
        end;

        // 압축 데이터 출력 버퍼
        LZStream.avail_out := SND_BUF_SIZE;
        LZStream.next_out := @LBuffer[0];

        // 압축 처리 수행
        // 입력 버퍼 데이터는 출력 버퍼보다 클 수 있음
        // 이런 경우 deflate 를 여러 번 호출하여 나누어 압축할 수 있으며,
        // avail_in=0 이 되면 현재 입력 버퍼 데이터의 압축이 완료되었음을 의미
        LZResult := deflate(LZStream, LZFlush);

        // 압축 오류 발생 시 바로 종료
        // 여기서도 Z_STREAM_END(1) 을 반환할 수 있음
        // Z_STREAM_END(1) 을 반환할 때 이번에는 아직 데이터가 있음
        // 그래서 다음번 CHUNK 함수가 호출될 때 종료해야 함
        if (LZResult < 0) then
        begin
          AData^ := nil;
          ADataSize^ := 0;
          Exit(False);
        end;

        // 압축 완료된 데이터 크기
        LOutSize := SND_BUF_SIZE - LZStream.avail_out;
      until (LOutSize > 0);

      // 압축된 데이터
      AData^ := @LBuffer[0];
      ADataSize^ := LOutSize;

      Result := (ADataSize^ > 0);
    end,
    // CALLBACK
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      LBuffer := nil;
      deflateEnd(LZStream);

      if Assigned(ASendCb) then
        ASendCb(AConnection, ASuccess);
    end);
end;

procedure THttpClientConnection.SendZCompress(const ABody: Pointer;
  const ABodySize: NativeInt; const ACompressType: TCompressType;
  const ASendCb: TConnectionCallback);
var
  P: PByte;
  LBodySize: NativeInt;
begin
  if (ACompressType = ctNone) then
  begin
    SendNoCompress(ABody, ABodySize, ASendCb);
    Exit;
  end;

  P := ABody;
  LBodySize := ABodySize;

  SendZCompress(
    // CHUNK
    function(const AData: PPointer; const ADataSize: PNativeInt): Boolean
    begin
      AData^ := P;
      ADataSize^ := Min(LBodySize, SND_BUF_SIZE);
      Result := (ADataSize^ > 0);

      if (LBodySize > SND_BUF_SIZE) then
      begin
        Inc(P, SND_BUF_SIZE);
        Dec(LBodySize, SND_BUF_SIZE);
      end else
      begin
        LBodySize := 0;
        P := nil;
      end;
    end,
    ACompressType,
    ASendCb);
end;

procedure THttpClientConnection.TriggerResponseFailed(
  const AStatusCode: Integer; const AStatusText: string);
var
  LCallback: THttpResponseProc;
  LResponse: IHttpClientResponse;
begin
  _ReqLock;
  try
    // 이 트리거가 실제로 진행 중인 요청을 소유한 경우에만 처리해야 함
    // 스케줄러 스레드의 시간 초과 등이 이미 유휴 풀로 반환되어 재사용될 수도 있는
    // 연결에 대해 Close/상태 변경을 강제하는 것을 방지함
    // 주의: 인수하지 않았으면 <b>아무것도 건드리지 않고</b> 나간다. 이 Exit 가 finally 안의
    //   정리(요청·응답 필드 비우기, FPending 감소)를 거치면, 늦게 온 트리거가 재사용된
    //   연결의 <b>새 요청</b>을 지우고 FPending 을 음수로 만든다.
    if (not Assigned(FCallback))
      and not (RequestStatus in [rsSending, rsResponding]) then Exit;

    LCallback := FCallback;
    FCallback := nil;

    _SetRequestStatus(rsRespondFailed);
    _ReleaseExchange;
  finally
    _ReqUnlock;
  end;

  _EndRequest;

  // 주의: Close 는 요청 락 밖에서 — Close 는 연결 락을 거쳐 LogicDisconnected 에서 dock 락을 잡는다.
  //   요청 락을 쥔 채 부르면 「요청 락 → 연결 락」 순서가 생겨, 수신 스레드의
  //   「연결 락 → 요청 락」(파싱 중 _OnParseBegin)과 교착할 수 있다.
  Close;

  if Assigned(LCallback) then
  try
    LResponse := THttpClientResponse.Create(AStatusCode, AStatusText);
    LCallback(LResponse);
  except
    // 사용자 콜백의 예외는 IO/스케줄러 스레드로 올리지 않는다 — 올라가면 연결 정리가 끊긴다.
    on E: Exception do
      TLog.Instance.Error(Format('HTTP 응답 콜백 예외(실패 %d): %s: %s',
        [AStatusCode, E.ClassName, E.Message]), 'HTTP');
  end;
end;

procedure THttpClientConnection.TriggerResponseSuccess;
var
  LCallback: THttpResponseProc;
  LResponse: IHttpClientResponse;
  LReqPath: string;
  LClose: Boolean;
begin
  _ReqLock;
  try
    // 진행 중인 요청일 때만 응답 완료 콜백을 트리거해야 함
    // 응답 완료 데이터가 시간 초과 후에 도착할 수도 있는데, 이때 요청 상태는 이미 시간 초과로 설정되어 있음
    // 따라서 완료 콜백을 다시 트리거해서는 안 됨
    // 주의: rsSending 도 받는다. 상태를 rsResponding 으로 바꾸는 것은 송신 완료 콜백인데, 응답이 빠르면
    //   (로컬 서버) 그 콜백보다 수신·파싱이 먼저 끝난다. rsResponding 만 받으면 그 응답을
    //   버려 호출자가 Timeout 까지 기다린 뒤 408 을 받는다(4000회 중 9회).
    // 주의: 인수하지 않았으면 아무것도 건드리지 않는다(TriggerResponseFailed 주석).
    var LPrevStatus := RequestStatus;
    if not (LPrevStatus in [rsSending, rsResponding]) then Exit;

    LCallback := FCallback;
    FCallback := nil;
    LResponse := FResponse;
    if (FRequestObj <> nil) then LReqPath := FRequestObj.FPath;   // 비우기 전에 캡처

    // 주의: 송신 완료가 확정되지 않은 연결은 풀로 돌려보내지 않고 닫는다. 서버가 본문을 다 받기 전에
    //   먼저 응답한 경우(업로드 중 401·413 등) 아직 쓰는 중인 연결을 다른 요청이 집으면 쓰기가
    //   섞인다. 흔한 경우(GET, 실은 송신이 끝남)에는 드물게 연결을 새로 여는 비용뿐이다.
    // 주의: 이미 닫힌 연결(닫힘으로 끝나는 본문)과 keep-alive 를 말하지 않은 HTTP/1.0 응답도 닫는다 —
    //   풀로 돌려보내면 다음 요청이 죽은 연결을 집는다.
    LClose := (LPrevStatus = rsSending)
      or IsClosed
      or (FResponseObj = nil)
      or SameText(FResponseObj.FHeader[HEADER_CONNECTION], 'close')
      or (SameText(FResponseObj.FHttpVer, 'HTTP/1.0')
        and not SameText(FResponseObj.FHeader[HEADER_CONNECTION], 'keep-alive'));

    if LClose then
    begin
      _SetRequestStatus(rsClose);
    end
    else
    begin
      _UpdateWatch;
      _SetRequestStatus(rsIdle);
    end;

    _ReleaseExchange;
  finally
    _ReqUnlock;
  end;

  _EndRequest;

  // 요청 락 밖에서 닫는다(TriggerResponseFailed 주석)
  if LClose then
  begin
    Close;
  end
  else
  begin
    // 주의: 유휴 기한(Idleout)은 대개 요청 기한(Timeout)보다 짧다 — 걸려 있던 요청 기한까지 기다리면
    //   유휴 연결이 그만큼 늦게 닫히므로 여기서 앞당긴다. _EndRequest 뒤라야 유휴로 판정된다.
    _ArmDeadline;
  end;

  // 쿠키 매니저: 응답의 Set-Cookie 를 요청 맥락(host/path/secure)으로 저장(콜백 전에)
  if (LResponse <> nil) then
  begin
    var LCliObj := (Owner as THttpClientSocket).FHttpClient;
    if (LCliObj <> nil) and LCliObj.FUseCookies then
      LCliObj.FCookieJar.Store(FHost, LReqPath, Ssl, LResponse.Cookies);
  end;

  if Assigned(LCallback) then
  try
    LCallback(LResponse);
  except
    // 사용자 콜백의 예외는 IO 스레드로 올리지 않는다(TriggerResponseFailed 주석)
    on E: Exception do
      TLog.Instance.Error(Format('HTTP 응답 콜백 예외: %s: %s', [E.ClassName, E.Message]), 'HTTP');
  end;
end;

procedure THttpClientConnection.TriggerResponseTimeout;
begin
  _ExpireRequest(AtomicCmpExchange(FReqSeq, 0, 0));
end;

function THttpClientConnection._ExpireRequest(const ASeq: Integer): Boolean;
var
  LCallback: THttpResponseProc;
  LResponse: IHttpClientResponse;
begin
  Result := False;

  _ReqLock;
  try
    // 이 트리거가 실제로 진행 중인 요청을 소유한 경우에만 처리해야 함
    // 스케줄러의 시간 초과가 이미 유휴 풀로 반환되어 재사용될 수도 있는
    // 연결에 대해 Close/상태 변경을 강제하는 것을 방지함
    // 주의: 스케줄러가 판정한 요청(ASeq)이 아직 실려 있는지 먼저 본다 — 판정과 집행 사이에 응답이
    //   끝나고 같은 연결에 새 요청이 실렸으면 그 새 요청을 408 로 끊으면 안 된다.
    //   그리고 락 안에서 시간 초과를 다시 잰다(판정 뒤에 패킷이 왔으면 기한이 늘었다).
    if (FReqSeq <> ASeq) or not _IsTimeout then
    begin
      Exit;
    end;

    if (not Assigned(FCallback))
      and not (RequestStatus in [rsSending, rsResponding]) then
    begin
      Exit;
    end;

    LCallback := FCallback;
    FCallback := nil;

    _SetRequestStatus(rsRespondTimeout);
    _ReleaseExchange;
  finally
    _ReqUnlock;
  end;

  Result := True;
  _EndRequest;

  // 요청 락 밖에서 닫는다(TriggerResponseFailed 주석)
  Close;

  if Assigned(LCallback) then
  try
    // 408 = Request Time-out
    LResponse := THttpClientResponse.Create(408);
    LCallback(LResponse);
  except
    // 사용자 콜백의 예외는 스케줄러 스레드로 올리지 않는다(TriggerResponseFailed 주석)
    on E: Exception do
      TLog.Instance.Error(Format('HTTP 응답 콜백 예외(시간 초과): %s: %s', [E.ClassName, E.Message]), 'HTTP');
  end;
end;

procedure THttpClientConnection._ReleaseExchange;
begin
  // 객체 참조를 먼저 지운다 — 인터페이스를 놓는 순간 객체가 해제될 수 있다
  FRequestObj := nil;
  FRequest := nil;
  FResponseObj := nil;
  FResponse := nil;
end;

procedure THttpClientConnection._BeginRequest;
begin
  AtomicIncrement(FPending);
  _UpdateWatch;
end;

function THttpClientConnection._CreateRequestHeader(const ABodySize: Int64;
  AChunked: Boolean): TBytes;
var
  LRequestObj: THttpClientRequest;
  LHeaderStr, LCookieStr: string;
begin
  _ReqLock;
  try
    // 동시 타임아웃/실패가 FReqLock 하에서 FRequestObj 를 nil 로 만들 수 있으므로
    // 잠금 안에서 스냅샷을 떠서 사용하고, nil 이면 빈 바이트를 반환함
    LRequestObj := FRequestObj;
    if (LRequestObj = nil) then Exit(nil);

    if (LRequestObj.FHeader[HEADER_CACHE_CONTROL] = '') then
      LRequestObj.FHeader[HEADER_CACHE_CONTROL] := 'no-cache';

    if (LRequestObj.FHeader[HEADER_PRAGMA] = '') then
      LRequestObj.FHeader[HEADER_PRAGMA] := 'no-cache';

    if (LRequestObj.FHeader[HEADER_CONNECTION] = '') then
      LRequestObj.FHeader[HEADER_CONNECTION] := 'keep-alive';

    // 데이터 형식 설정
    if (LRequestObj.FHeader[HEADER_CONTENT_TYPE] = '')
      and (AChunked or (ABodySize > 0)) then
      LRequestObj.FHeader[HEADER_CONTENT_TYPE] := TMediaType.APPLICATION_OCTET_STREAM;

    // 호스트 정보 설정
    if (LRequestObj.FHeader[HEADER_HOST] = '') then
    begin
      if (not Ssl and (FPort = HTTP_DEFAULT_PORT))
        or (Ssl and (FPort = HTTPS_DEFAULT_PORT)) then
        LRequestObj.FHeader[HEADER_HOST] := FHost
      else
        LRequestObj.FHeader[HEADER_HOST] := FHost + ':' + FPort.ToString;
    end;

    // 허용할 데이터 전송 방식 설정
    if AChunked then
      LRequestObj.FHeader[HEADER_TRANSFER_ENCODING] := 'chunked'
    else if (ABodySize > 0) then
      LRequestObj.FHeader[HEADER_CONTENT_LENGTH] := ABodySize.ToString;

    // 허용할 데이터 인코딩 방식 설정
    // 주의: 풀 수 있는 것만 알린다 — 코덱 유무와 무관하게 'gzip, deflate' 를 박으면
    //   lumicompress.dll 이 없을 때 압축된 바이트가 그대로 본문으로 넘어간다.
    if (LRequestObj.FHeader[HEADER_ACCEPT_ENCODING] = '') then
      LRequestObj.FHeader[HEADER_ACCEPT_ENCODING] := THttpContentCodecs.AcceptEncoding;

    // Cookies 설정 (쿠키 매니저 + 요청별 쿠키 병합)
    LCookieStr := LRequestObj.FCookies.Encode;
    var LCliObj := (Owner as THttpClientSocket).FHttpClient;
    if (LCliObj <> nil) and LCliObj.FUseCookies then
    begin
      var LJarStr := LCliObj.FCookieJar.CookieHeader(FHost, LRequestObj.FPath, Ssl);
      if (LJarStr <> '') then
      begin
        if (LCookieStr <> '') then
          LCookieStr := LJarStr + '; ' + LCookieStr
        else
          LCookieStr := LJarStr;
      end;
    end;
    if (LCookieStr <> '') then
      LRequestObj.FHeader[HEADER_COOKIE] := LCookieStr;

    if (LRequestObj.FHeader[HEADER_SC_HTTP_CLIENT] = '') then
      LRequestObj.FHeader[HEADER_SC_HTTP_CLIENT] := HTTP_CLIENT_NAME;

    // 요청 라인 설정
    // HTTP 프록시 경유(평문)면 절대 URI 를, 아니면 경로만 사용
    var LRequestTarget: string;
    // 주의: 절대 URI 도 경로는 인코딩한다 — FUrl 을 그대로 실으면 한글·공백이 ANSI 로 깨져 나간다.
    if (LCliObj <> nil) and LCliObj.FProxy.Applies(FHost) and (not Ssl) then
    begin
      if (LCliObj.FProxy.User <> '') then
        LRequestObj.FHeader['Proxy-Authorization'] := LCliObj.FProxy.Authorization;
      var LAuthority := _BracketHost(FHost);
      if (FPort <> HTTP_DEFAULT_PORT) then
      begin
        LAuthority := LAuthority + ':' + FPort.ToString;
      end;
      LRequestTarget := 'http://' + LAuthority + EncodeRequestTarget(LRequestObj.FPath);
    end
    else
    begin
      LRequestTarget := EncodeRequestTarget(LRequestObj.FPath);
    end;

    LHeaderStr := LRequestObj.FMethod + ' '
      + LRequestTarget + ' '
      + HTTP_VER_STR[LRequestObj.FHttpVersion] + CRLF;

    LHeaderStr := LHeaderStr + LRequestObj.FHeader.Encode;
  finally
    _ReqUnlock;
  end;

  Result := TEncoding.ANSI.GetBytes(LHeaderStr);
end;

procedure THttpClientConnection._ProxyTunnelConnect;
var
  LTarget, LReqStr: string;
begin
  FTunnelState := ptsConnecting;
  FTunnelBuf := nil;

  // 터널 수립 전까지는 연결됨으로 취급되지 않도록 핸드셰이크 상태로 둔다
  // (유휴 연결 선택/연결 콜백 발화 방지)
  ConnectStatus := csHandshaking;

  // 논리 타깃(SetConnectHost/Port 로 핸드셰이크 전에 전달된 실제 호스트:포트)
  // 주의: IPv6 는 대괄호로 감싼다 — 'CONNECT ::1:443' 은 호스트와 포트를 가를 수 없다.
  LTarget := _BracketHost(ConnectHost) + ':' + ConnectPort.ToString;

  LReqStr := 'CONNECT ' + LTarget + ' HTTP/1.1' + CRLF
    + 'Host: ' + LTarget + CRLF
    + 'Proxy-Connection: keep-alive' + CRLF;
  var LProxy := (Owner as THttpClientSocket).FHttpClient.FProxy;
  if (LProxy.User <> '') then
    LReqStr := LReqStr + 'Proxy-Authorization: ' + LProxy.Authorization + CRLF;
  LReqStr := LReqStr + CRLF;

  // SSL 을 우회하여 평문으로 CONNECT 요청을 전송
  RawSend(TEncoding.ANSI.GetBytes(LReqStr));
end;

function THttpClientConnection._ProxyTunnelReceive(const ABuf: Pointer;
  const ALen: Integer): TBytes;
const
  TUNNEL_HEADER_MAX = 64 * 1024;
var
  LOldLen, LMarker, I, LRest, LStatusCode: Integer;
  LHeaderBytes: TBytes;
  LRespStr, LFirstLine: string;
  LParts: TArray<string>;
begin
  Result := nil;

  // 평문 CONNECT 응답을 누적
  LOldLen := Length(FTunnelBuf);
  if (ALen > 0) then
  begin
    SetLength(FTunnelBuf, LOldLen + ALen);
    Move(ABuf^, FTunnelBuf[LOldLen], ALen);
  end;

  // 헤더 종료(\r\n\r\n) 탐색
  LMarker := -1;
  if (Length(FTunnelBuf) >= 4) then
    for I := 0 to Length(FTunnelBuf) - 4 do
      if (FTunnelBuf[I] = 13) and (FTunnelBuf[I + 1] = 10)
        and (FTunnelBuf[I + 2] = 13) and (FTunnelBuf[I + 3] = 10) then
      begin
        LMarker := I;
        Break;
      end;

  // 아직 응답 헤더가 끝나지 않음 -> 다음 수신을 대기
  if (LMarker < 0) then
  begin
    // 비정상적으로 큰 응답이면 방어적으로 닫는다
    if (Length(FTunnelBuf) > TUNNEL_HEADER_MAX) then
    begin
      FTunnelState := ptsNone;
      FTunnelBuf := nil;
      Close;
    end;

    Exit;
  end;

  // 상태 라인 파싱: "HTTP/1.1 200 Connection Established"
  SetLength(LHeaderBytes, LMarker);
  if (LMarker > 0) then
    Move(FTunnelBuf[0], LHeaderBytes[0], LMarker);

  LRespStr := TEncoding.ANSI.GetString(LHeaderBytes);
  LFirstLine := LRespStr;
  var LNL := Pos(#13#10, LFirstLine);
  if (LNL > 0) then
    LFirstLine := Copy(LFirstLine, 1, LNL - 1);

  LStatusCode := 0;
  LParts := LFirstLine.Split([' ']);
  if (Length(LParts) >= 2) then
    LStatusCode := StrToIntDef(LParts[1], 0);

  // 2xx 가 아니면 터널 실패 -> 닫는다(연결 콜백이 실패로 전달됨)
  if (LStatusCode < 200) or (LStatusCode > 299) then
  begin
    FTunnelState := ptsNone;
    FTunnelBuf := nil;
    Close;
    Exit;
  end;

  // 터널 수립 완료
  FTunnelState := ptsEstablished;

  // 헤더 종료 이후 남은 바이트(거의 항상 없음)를 반환
  LRest := Length(FTunnelBuf) - (LMarker + 4);
  if (LRest > 0) then
  begin
    SetLength(Result, LRest);
    Move(FTunnelBuf[LMarker + 4], Result[0], LRest);
  end;
  FTunnelBuf := nil;

  // 이제 TLS 핸드셰이크 시작(SNI/인증서 호스트명은 SetConnectHost 로 이미 실제 호스트로 설정됨)
  (Owner as TSslSocket).BeginSslHandshake(Self);
end;

procedure THttpClientConnection._EndRequest;
begin
  AtomicDecrement(FPending);
end;

function THttpClientConnection._IsIdle: Boolean;
begin
  Result := (ConnectStatus = csConnected)
    and (GetRequestStatus in [rsIdle])
    and (AtomicCmpExchange(FPending, 0, 0) = 0);
end;

function THttpClientConnection._IsIdleout: Boolean;
begin
  var LIdleout := (Owner as THttpClientSocket).FHttpClient.FIdleoutMs;
  if (LIdleout <= 0) then
  begin
    Exit(False);
  end;

  // FPending = 0 조건을 추가하여, GetIdleConnection 에서 _BeginRequest 로
  // 이미 체크아웃(FPending 증가)된 연결은 유휴 타임아웃 정리 대상에서 제외함
  // (체크아웃 ~ 요청 전송 시작(rsSending) 사이에 스케줄러가 연결을 닫는 경쟁 조건 방지)
  Result := (GetRequestStatus = rsIdle)
    and (AtomicCmpExchange(FPending, 0, 0) = 0)
    and (_NowMs - FActiveTick >= LIdleout);
end;

function THttpClientConnection._IsTimeout: Boolean;
begin
  var LTimeout := (Owner as THttpClientSocket).FHttpClient.FTimeoutMs;
  if (LTimeout <= 0) then
  begin
    Exit(False);
  end;

  Result := (GetRequestStatus in [rsSending, rsResponding])
    and (_NowMs - FActiveTick >= LTimeout);
end;

function THttpClientConnection._DeadlineMs(out AActive: Boolean): Int64;
begin
  Result := NO_DEADLINE;
  AActive := False;

  var LClient := (Owner as THttpClientSocket).FHttpClient;
  var LStatus := GetRequestStatus;
  if (LStatus in [rsSending, rsResponding]) then
  begin
    AActive := True;
    if (LClient.FTimeoutMs > 0) then
    begin
      Result := FActiveTick + LClient.FTimeoutMs;
    end;
  end
  else
  if (LStatus = rsIdle) and (AtomicCmpExchange(FPending, 0, 0) = 0) then
  begin
    if (LClient.FIdleoutMs > 0) then
    begin
      Result := FActiveTick + LClient.FIdleoutMs;
    end;
  end;

  // 그 밖(체크아웃됐지만 아직 송신 전, 닫히는 중)은 기한이 없다 — 송신 시작(_Send)이 다시 건다
end;

procedure THttpClientConnection._ArmDeadline;
begin
  var LScheduler := (Owner as THttpClientSocket).FScheduler;
  if Assigned(LScheduler) then
  begin
    LScheduler.ArmConnection(Self);
  end;
end;

procedure THttpClientConnection._OnBodyBegin;
begin
  // 동시 타임아웃/실패가 FReqLock 하에서 FResponseObj 를 nil 로 만들 수 있으므로 가드
  if (FResponseObj = nil) then Exit;

  FResponseObj.TriggerResponseDataBegin;
end;

procedure THttpClientConnection._OnBodyData(const ADataPtr: Pointer;
  const ADataSize: Integer);
begin
  if (FResponseObj = nil) then Exit;

  FResponseObj.TriggerResponseData(ADataPtr, ADataSize);
end;

procedure THttpClientConnection._OnBodyEnd;
begin
  if (FResponseObj = nil) then Exit;

  FResponseObj.TriggerResponseDataEnd;
end;

function THttpClientConnection._OnGetHeaderValue(const AHeaderName: string;
  out AHeaderValue: string): Boolean;
begin
  if (FResponseObj = nil) then Exit(False);

  Result := FResponseObj.FHeader.GetParamValue(AHeaderName, AHeaderValue);
end;

procedure THttpClientConnection._OnHeaderData(const ADataPtr: Pointer;
  const ADataSize: Integer);
begin
  if (FResponseObj = nil) then Exit;

  FResponseObj.ParseHeader(ADataPtr, ADataSize);

  // 주의: 본문 유무는 헤더만으로 정해지지 않는다(RFC 9112 §6.3). HEAD 의 응답과 1xx/204/304 는
  //   Content-Length 가 있어도 본문이 없다 — 그것을 기다리면 타임아웃(408)까지 멈춘다.
  var LStatus := FResponseObj.FStatusCode;
  if (LStatus >= 100) and (LStatus < 200) and (LStatus <> 101) then
  begin
    // 100 Continue 등 중간 응답은 버리고 최종 응답을 기다린다
    FHttpParser.Interim := True;
  end
  else
  if ((LStatus >= 100) and (LStatus < 200)) or (LStatus = 204) or (LStatus = 304)
    or ((FRequestObj <> nil) and SameText(FRequestObj.FMethod, 'HEAD')) then
  begin
    FHttpParser.NoBody := True;
  end;
end;

procedure THttpClientConnection._OnParseBegin;
begin
  _ReqLock;
  try
    FResponseObj := THttpClientResponse.Create(Self);
    FResponse := FResponseObj;

    // 요청 없이 도착한 바이트(타임아웃 뒤 늦은 응답 등)면 요청 객체가 이미 비었다
    if (FRequestObj <> nil) then
    begin
      FResponseObj._SetResponseStream(FRequestObj.FResponseStream);
    end;
  finally
    _ReqUnLock;
  end;
end;

procedure THttpClientConnection._OnParseFailed(const ACode: Integer;
  const AError: string);
begin
  TriggerResponseFailed(ACode, AError);
end;

procedure THttpClientConnection._OnParseSuccess;
begin
  TriggerResponseSuccess;
end;

procedure THttpClientConnection._ReqLock;
begin
  FReqLock.Enter;
end;

procedure THttpClientConnection._ReqUnlock;
begin
  FReqLock.Leave;
end;

procedure THttpClientConnection._Send(
  const ASource: THttpChunkDataFunc;
  const ASendCb: TConnectionCallback);
var
  LHttpConnection: IHttpClientConnection;
  LSender: TConnectionCallback;
  LFinished: Boolean;
begin
  LHttpConnection := Self;

  // 요청 전송 중으로 표시
  _SetRequestStatus(rsSending);

  // 타이머 갱신
  _UpdateWatch;

  // 걸려 있던 기한(유휴 또는 없음)보다 요청 기한이 이르면 앞당긴다. 이후 송수신은 활동 시각만 갱신한다
  _ArmDeadline;

  LFinished := False;

  // 주의: LSender 는 자기 자신을 붙잡는 고리다(같은 프레임이 연결·원본·ASendCb 도 붙잡는다). 끝나는 모든
  //   길 — 성공·실패·원본이나 송신의 예외 — 에서 finally 로 끊는다. 하나라도 빠지면 연결이 영영 남는다.
  //   주의: 송신이 콜백을 이미 부른 뒤 예외를 내면 안쪽 호출이 먼저 끝낸다 — LFinished 로 한 번만 끝낸다.
  LSender :=
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    var
      LData: Pointer;
      LCount: NativeInt;
      LOk: Boolean;
      LError: TObject;
    begin
      LOk := ASuccess;
      LError := nil;
      if LOk then
      begin
        try
          // 타이머 갱신
          _UpdateWatch;

          LData := nil;
          LCount := 0;
          if Assigned(ASource)
            and ASource(@LData, @LCount)
            and (LData <> nil)
            and (LCount > 0) then
          begin
            LHttpConnection.SendBuf(LData^, LCount, LSender);
            Exit;
          end;
        except
          // 원본이나 송신이 예외를 냈다 — 실패로 마무리한 뒤 같은 예외를 올린다
          LOk := False;
          LError := AcquireExceptionObject;
        end;
      end;

      if LFinished then
      begin
        if (LError <> nil) then
        begin
          raise LError;
        end;
        Exit;
      end;
      LFinished := True;

      try
        try
          if not LOk then
          begin
            Close;
            TriggerResponseFailed(400, 'Send failed');
          end
          else
          begin
            // 응답 대기 중으로 표시
            // 주의: rsSending 일 때만 바꾼다. 응답이 이 콜백보다 먼저 끝나 TriggerResponseSuccess 가 이미
            //   상태를 넘겼으면(rsClose 등) 늦게 온 이 콜백이 그것을 rsResponding 으로 덮어써서는 안 된다.
            AtomicCmpExchange(FStatus, Integer(rsResponding), Integer(rsSending));
          end;
        finally
          LHttpConnection := nil;
          LSender := nil;
        end;

        if Assigned(ASendCb) then
        begin
          ASendCb(AConnection, LOk);
        end;
      except
        // 마무리가 예외를 냈다 — 앞선 예외 대신 이것을 올린다
        LError.Free;
        raise;
      end;

      if (LError <> nil) then
      begin
        raise LError;
      end;
    end;

  LSender(LHttpConnection, True);
end;

procedure THttpClientConnection._Send(const AHeaderSource,
  ABodySource: THttpChunkDataFunc;
  const ASendCb: TConnectionCallback);
var
  LHeaderDone: Boolean;
begin
  LHeaderDone := False;

  _Send(
    function(const AData: PPointer; const ADataSize: PNativeInt): Boolean
    begin
      if not LHeaderDone then
      begin
        LHeaderDone := True;
        Result := Assigned(AHeaderSource) and AHeaderSource(AData, ADataSize);
      end else
      begin
        Result := Assigned(ABodySource) and ABodySource(AData, ADataSize);
      end;
    end,
    ASendCb);
end;

function THttpClientConnection._SetRequestStatus(
  const AStatus: TRequestStatus): TRequestStatus;
begin
  Result := TRequestStatus(AtomicExchange(FStatus, Integer(AStatus)));
end;

procedure THttpClientConnection._UpdateWatch;
begin
  FActiveTick := _NowMs;
end;

{ THttpClientRequest }

constructor THttpClientRequest.Create(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader;
  const ARequestBodyFunc: THttpChunkDataFunc;
  const AResponseStream: TStream; const AInitProc: THttpRequestInitProc;
  const ACallback: THttpResponseProc);
begin
  FHeader := THttpHeader.Create;
  FCookies := TRequestCookies.Create;
  FHttpVersion := hvHttp11;

  FMethod := AMethod;
  FUrl := AUrl;
  if (AHttpHeaders <> nil) then
    FHeader.Assign(AHttpHeaders);
  FRequestBodyFunc := ARequestBodyFunc;
  FRequestBody := nil;
  FRequestBodySize := 0;
  FResponseStream := AResponseStream;
  FInitProc := AInitProc;
  FCallback := ACallback;
  FDeadlineSlot := -1;

  _ParseUrl;
end;

constructor THttpClientRequest.Create(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader; const ARequestBody: Pointer;
  const ABodySize: NativeInt; const AResponseStream: TStream;
  const AInitProc: THttpRequestInitProc;
  const ACallback: THttpResponseProc);
begin
  FHeader := THttpHeader.Create;
  FCookies := TRequestCookies.Create;
  FHttpVersion := hvHttp11;

  FMethod := AMethod;
  FUrl := AUrl;
  if (AHttpHeaders <> nil) then
    FHeader.Assign(AHttpHeaders);
  FRequestBodyFunc := nil;
  FRequestBody := ARequestBody;
  FRequestBodySize := ABodySize;
  FResponseStream := AResponseStream;
  FInitProc := AInitProc;
  FCallback := ACallback;
  FDeadlineSlot := -1;

  _ParseUrl;
end;

destructor THttpClientRequest.Destroy;
begin
  FreeAndNil(FHeader);
  FreeAndNil(FCookies);

  inherited;
end;

function THttpClientRequest.GetConnection: IHttpClientConnection;
begin
  Result := FConnection;
end;

function THttpClientRequest.GetCookies: TRequestCookies;
begin
  Result := FCookies;
end;

function THttpClientRequest.GetHeader: THttpHeader;
begin
  Result := FHeader;
end;

procedure THttpClientRequest._ParseUrl;
begin
  if not THttpUtils.ExtractUrl(FUrl, FProtocol, FHost, FPort, FPath) then
  begin
    if Assigned(FCallback) then
      FCallback(THttpClientResponse.Create(400, 'Invalid URL'));

    Abort;
  end;
end;

{ THttpClientResponse }

constructor THttpClientResponse.Create(
  const AConnection: IHttpClientConnection);
begin
  FConnection := AConnection;
  FConnectionObj := AConnection as THttpClientConnection;

  FHeader := THttpHeader.Create;
  FCookies := TResponseCookies.Create;
end;

class function THttpClientResponse.Create(const AStatusCode: Integer;
  const AStatusText: string): IHttpClientResponse;
var
  LResponseObj: THttpClientResponse;
begin
  LResponseObj := THttpClientResponse.Create(nil);
  LResponseObj._SetStatus(AStatusCode, AStatusText);
  Result := LResponseObj;
end;

destructor THttpClientResponse.Destroy;
begin
  FreeAndNil(FHeader);
  FreeAndNil(FCookies);

  if FNeedFreeResponseBodyStream and (FResponseBodyStream <> nil) then
    FreeAndNil(FResponseBodyStream);

  inherited;
end;

function THttpClientResponse.GetCookies: TResponseCookies;
begin
  Result := FCookies;
end;

function THttpClientResponse.GetHeader: THttpHeader;
begin
  Result := FHeader;
end;

function THttpClientResponse.GetStatusCode: Integer;
begin
  Result := FStatusCode;
end;

function THttpClientResponse.GetStatusText: string;
begin
  Result := FStatusText;
end;

function THttpClientResponse.GetConnection: IHttpClientConnection;
begin
  Result := FConnection;
end;

function THttpClientResponse.GetContent: TStream;
begin
  Result := FResponseBodyStream;
end;

function THttpClientResponse.GetContentType: string;
begin
  Result := FContentType;
end;

function THttpClientResponse.ParseHeader(const ADataPtr: Pointer;
  const ADataSize: Integer): Boolean;
var
  LResponseFirstLine, LResponseHeader: string;
  I, J: Integer;
  LHeader: TNameValue;
begin
  {
  HTTP/1.1 200 OK
  Content-Type: application/json;charset=utf-8
  Content-Encoding: gzip
  Connection: keep-alive
  Transfer-Encoding: chunked
  }
  {
  HTTP/1.1 200 OK
  Content-Type: text/plain
  Accept-Ranges: bytes
  Content-Encoding: gzip
  Connection: keep-alive
  Transfer-Encoding: chunked
  }
  FRawResponseHeader := THttpUtils.HeaderBytesToString(ADataPtr, ADataSize);
  I := FRawResponseHeader.IndexOf(#13#10);
  // 첫 번째 줄은 응답 상태
  // HTTP/1.1 200 OK
  LResponseFirstLine := FRawResponseHeader.Substring(0, I);
  // 두 번째 줄부터는 요청 헤더
  LResponseHeader := FRawResponseHeader.Substring(I + 2);
  // 요청 헤더 파싱
  FHeader.Decode(LResponseHeader);

  // HTTP 버전(HTTP/1.0 HTTP/1.1)
  I := LResponseFirstLine.IndexOf(' ');
  FHttpVer := LResponseFirstLine.Substring(0, I).ToUpper;

  // 응답 상태 코드(200 400 404)
  J := LResponseFirstLine.IndexOf(' ', I + 1);
  FStatusCode := StrToIntDef(LResponseFirstLine.Substring(I + 1, J - I - 1), 0);

  // 응답 상태 텍스트(OK)
  FStatusText := LResponseFirstLine.SubString(J + 1);

  // Set-Cookie 파싱
  for LHeader in FHeader do
  begin
    if SameText(LHeader.Name, HEADER_SETCOOKIE) then
      FCookies.Add(TResponseCookie.Create(LHeader.Value, FConnectionObj.FHost));
  end;

  FContentType := FHeader[HEADER_CONTENT_TYPE];
  if not TryParseContentLength(Trim(FHeader[HEADER_CONTENT_LENGTH]), FContentLength) then
  begin
    FContentLength := -1;
  end;

  // 데이터의 인코딩 방식
  // 인코딩 방식은 한 가지뿐: chunked
  // Transfer-Encoding 이 Header 에 존재하지 않으면 데이터는 연속적이며 청크 인코딩을 사용하지 않음
  // 이론상 Transfer-Encoding 과 Content-Length 는 둘 중 하나만 존재해야 함
  FTransferEncoding := FHeader[HEADER_TRANSFER_ENCODING];

  FIsChunked := SameText(FTransferEncoding, 'chunked');

  // 데이터의 압축 방식
  // 가능한 값: gzip deflate br 중 하나
  // br: Brotli 압축 알고리즘, Brotli 는 일반적으로 gzip 과 deflate 보다 효율적임
  FContentEncoding := FHeader[HEADER_CONTENT_ENCODING];

  Result := True;
end;

procedure THttpClientResponse.TriggerResponseData(const ABuf: Pointer;
  const ALen: Integer);
begin
  if (FResponseBodyStream = nil)
    or (ABuf = nil) or (ALen <= 0) then Exit;

  FResponseBodyStream.Write(ABuf^, ALen);
end;

procedure THttpClientResponse.TriggerResponseDataBegin;
begin
  if (FResponseBodyStream = nil) then
  begin
    FResponseBodyStream := TBytesStream.Create;
    FNeedFreeResponseBodyStream := True;
  end;
  if (FResponseBodyStream.Size > 0) then
    FResponseBodyStream.Size := 0;

  if (FResponseBodyStream is THttpResponseSink) then
  begin
    THttpResponseSink(FResponseBodyStream).ResponseStarted(FStatusCode, FHeader);
  end;
end;

{ THttpResponseSink }

function THttpResponseSink.MaxBodySize: Int64;
begin
  Result := DEFAULT_MAX_RESPONSE_BODY;
end;

procedure THttpClientResponse.TriggerResponseDataEnd;
begin
  if (FResponseBodyStream <> nil) and (FResponseBodyStream.Size > 0) then
    FResponseBodyStream.Position := 0;
end;

procedure THttpClientResponse._SetResponseStream(const AValue: TStream);
begin
  if (FResponseBodyStream = AValue) then Exit;

  if FNeedFreeResponseBodyStream and (FResponseBodyStream <> nil) then
    FreeAndNil(FResponseBodyStream);

  FResponseBodyStream := AValue;
  FNeedFreeResponseBodyStream := False;
end;

procedure THttpClientResponse._SetStatus(const AStatusCode: Integer;
  const AStatusText: string);
begin
  FStatusCode := AStatusCode;
  if (AStatusText <> '') then
    FStatusText := AStatusText
  else
    FStatusText := THttpUtils.GetHttpStatusText(AStatusCode);
end;

{ THttpClientSocket }

constructor THttpClientSocket.Create(const AHttpClient: THttpClient;
  const AIoThreads, AMaxConnsPerServer: Integer; const ASsl, AReUseConnection: Boolean;
  const ACompressType: TCompressType);
begin
  FHttpClient := AHttpClient;
  FReUseConnection := AReUseConnection;
  FMaxConnsPerServer := AMaxConnsPerServer;
  FCompressType := ACompressType;

  inherited Create(AIoThreads, ASsl);

  FServerDockDict := TServerDockDict.Create([doOwnsValues]);
  FServerDockLock := TSafeObject.Create;
end;

function THttpClientSocket.CreateConnection(const AOwner: TSocketBase;
  const AClientSocket: TSocket; const AConnectType: TConnectType;
  const AConnectCb: TConnectionCallback): IConnection;
begin
  Result := THttpClientConnection.Create(AOwner, AClientSocket, AConnectType, AConnectCb);
end;

destructor THttpClientSocket.Destroy;
begin
  FreeAndNil(FServerDockDict);
  inherited;
end;

procedure THttpClientSocket.DoRequest(const ARequest: IHttpClientRequest);
var
  LRequestObj: THttpClientRequest;
  LServerDock: TServerDock;
begin
  LRequestObj := ARequest as THttpClientRequest;
  _LockServerDock;
  try
    LServerDock := _GetServerDock(
      LRequestObj.FProtocol,
      LRequestObj.FHost,
      LRequestObj.FPort);
  finally
    _UnlockServerDock;
  end;

  LServerDock.DoRequest(ARequest);
end;

function THttpClientSocket.GetServerDocks: TArray<TServerDock>;
begin
  _LockServerDock;
  try
    Result := FServerDockDict.Values.ToArray;
  finally
    _UnlockServerDock;
  end;
end;

procedure THttpClientSocket.LogicDisconnected(
  const AConnection: IConnection);
var
  LServerDock: TServerDock;
  LConn: IHttpClientConnection;
  LConnObj: THttpClientConnection;
begin
  LConn := AConnection as IHttpClientConnection;
  LConnObj := LConn as THttpClientConnection;

  // 길이도 chunked 도 없는 응답(HTTP/1.0 식)은 닫힘이 곧 본문의 끝이다 — 성공으로 마무리한다.
  // (TriggerDisconnected 가 연결 락을 쥐고 부르므로 수신 경로의 파서와 겹치지 않는다)
  if (LConnObj.FHttpParser <> nil) then
    LConnObj.FHttpParser.FinishOnClose;

  // 응답 대기 중에 연결이 끊어짐
  // 콜백 함수를 트리거해야 함
  if Assigned(LConnObj.FCallback) then
    LConnObj.TriggerResponseFailed(400, 'Connection lost');

  // 힙이 닫힌 연결을 기한까지 붙잡고 있지 않도록 곧바로 뺀다
  if Assigned(FScheduler) then
  begin
    FScheduler.RemoveConnection(LConnObj);
  end;

  _LockServerDock;
  try
    if _GetServerDock(
      LConnObj.Protocol,
      LConnObj.Host,
      LConnObj.Port,
      LServerDock) then
      LServerDock.RemoveConnection(LConn);
  finally
    _UnlockServerDock;
  end;
end;

procedure THttpClientSocket.LogicReceived(const AConnection: IConnection;
  const ABuf: Pointer; const ALen: Integer);
var
  LConnObj: THttpClientConnection;
  LBuf: Pointer;
  LLen: Integer;
  LPrevLen: Integer;
begin
  LConnObj := AConnection as THttpClientConnection;
  LBuf := ABuf;
  LLen := ALen;

  // 주의: 101 로 넘어간 연결(WebSocket 등)의 바이트는 HTTP 응답이 아니다 — 아래 검사 없이 모두 넘긴다.
  //   이 연결은 풀로 돌아가지 않으므로 응답 밀어 넣기를 걱정할 일이 없다.
  if LConnObj.IsProtocolSwitched then
  begin
    LConnObj.ParseRecvData(LBuf, LLen);
    Exit;
  end;

  // 주의: 요청을 보내지 않은 연결(풀에서 쉬는 중·체크아웃 직후)에 온 바이트는 어느 응답의 것도 아니다.
  //   파서에 넣으면 다음 요청의 응답으로 읽힌다(응답 밀어 넣기) — 연결을 닫는다.
  if (LLen > 0) and not (LConnObj.RequestStatus in [rsSending, rsResponding]) then
  begin
    AConnection.Close;
    Exit;
  end;

  while (LLen > 0) do
  begin
    // 파서가 더 이상 바이트를 소비하지 않으면(실패/종료 후) 무한 루프 및 nil 역참조 방지
    LPrevLen := LLen;
    var LSeq := AtomicCmpExchange(LConnObj.FReqSeq, 0, 0);
    LConnObj.ParseRecvData(LBuf, LLen);

    // 한 번의 반복에서 LLen 이 줄지 않았거나 연결이 닫혔으면 루프 탈출
    if (LLen >= LPrevLen) or AConnection.IsClosed then Break;

    // 101 응답과 같은 묶음으로 온 새 프로토콜 바이트는 요청하지 않은 데이터가 아니다
    if LConnObj.IsProtocolSwitched then
    begin
      Continue;
    end;

    // 주의: 응답 하나를 마쳤는데 바이트가 남았다 — 파이프라이닝을 하지 않으므로 요청하지 않은 데이터다.
    //   남은 것을 다음 요청의 응답으로 읽지 않도록 연결을 닫는다.
    if (LLen > 0)
      and ((AtomicCmpExchange(LConnObj.FReqSeq, 0, 0) <> LSeq)
        or not (LConnObj.RequestStatus in [rsSending, rsResponding])) then
    begin
      AConnection.Close;
      Break;
    end;
  end;
end;

procedure THttpClientSocket.TriggerConnected(const AConnection: IConnection);
var
  LConn: THttpClientConnection;
begin
  LConn := AConnection as THttpClientConnection;

  // SSL + 프록시 설정 + 아직 터널 미진행 => TLS 핸드셰이크 대신 평문 CONNECT 를 먼저 보낸다
  if Ssl and FHttpClient.FProxy.Applies(LConn.ConnectHost) and (LConn.FTunnelState = ptsNone) then
    LConn._ProxyTunnelConnect
  else
    inherited TriggerConnected(AConnection);
end;

procedure THttpClientSocket.TriggerReceived(const AConnection: IConnection;
  const ABuf: Pointer; const ALen: Integer);
var
  LConn: THttpClientConnection;
  LLeftover: TBytes;
begin
  LConn := AConnection as THttpClientConnection;

  // CONNECT 터널 응답 대기 중이면 평문으로 파싱(아직 TLS 가 아님)
  if (LConn.FTunnelState = ptsConnecting) then
  begin
    LLeftover := LConn._ProxyTunnelReceive(ABuf, ALen);

    // CONNECT 응답 헤더 뒤에 붙어온 데이터가 있고 터널이 수립되었으면 TLS 수신 경로로 전달
    // (정상적인 프록시는 클라이언트의 ClientHello 이전에 데이터를 보내지 않으므로 거의 발생하지 않음)
    if (LLeftover <> nil) and (LConn.FTunnelState = ptsEstablished)
      and (not AConnection.IsClosed) then
      inherited TriggerReceived(AConnection, @LLeftover[0], Length(LLeftover));

    Exit;
  end;

  inherited TriggerReceived(AConnection, ABuf, ALen);
end;

function THttpClientSocket._GetServerDock(const AProtocol, AHost: string;
  const APort: Word): TServerDock;
var
  LKey: string;
begin
  LKey := _MakeServerDockKey(AProtocol, AHost, APort);
  if not FServerDockDict.TryGetValue(LKey, Result) then
  begin
    Result := TServerDock.Create(Self, AProtocol, AHost, APort);
    FServerDockDict.Add(LKey, Result);
  end;
end;

function THttpClientSocket._GetServerDock(const AProtocol, AHost: string;
  const APort: Word; out AServerDock: TServerDock): Boolean;
var
  LKey: string;
begin
  LKey := _MakeServerDockKey(AProtocol, AHost, APort);
  Result := FServerDockDict.TryGetValue(LKey, AServerDock);
end;

procedure THttpClientSocket._LockServerDock;
begin
  FServerDockLock.Enter;
end;

function THttpClientSocket._MakeServerDockKey(const AProtocol,
  AHost: string; const APort: Word): string;
begin
  Result := Format('%s://%s:%d', [
    AProtocol, AHost, APort
  ]);
end;

procedure THttpClientSocket._UnlockServerDock;
begin
  FServerDockLock.Leave;
end;

function _IsRedirectStatus(const ACode: Integer): Boolean;
begin
  Result := (ACode = 301) or (ACode = 302) or (ACode = 303) or (ACode = 307) or (ACode = 308);
end;

function _ResolveRedirectUrl(const ABase, ALocation: string): string;
var
  LProto, LHost, LPath, LAuthority, LDir: string;
  LPort: Word;
  I: Integer;
begin
  // 절대 URL 이면 그대로 사용
  if (Pos('://', ALocation) > 0) then Exit(ALocation);

  if not THttpUtils.ExtractUrl(ABase, LProto, LHost, LPort, LPath) then Exit(ALocation);
  LAuthority := LProto + '://' + LHost + ':' + LPort.ToString;

  if ALocation.StartsWith('/') then
    Result := LAuthority + ALocation     // 루트 상대 경로
  else
  begin
    // base 경로의 디렉터리 + 상대 경로
    LDir := LPath;
    I := LDir.LastIndexOf('/');
    if (I >= 0) then
      LDir := LDir.Substring(0, I + 1)
    else
      LDir := '/';
    Result := LAuthority + LDir + ALocation;
  end;
end;

{ 쿠키 헬퍼 }

const
  UNIX_EPOCH_DT = 25569.0;   // EncodeDate(1970,1,1)

function _NormHost(const AHost: string): string;
begin
  Result := AHost.Trim.ToLower;
  while Result.EndsWith('.') do
    Result := Result.Substring(0, Result.Length - 1);
end;

function _NormPath(const APath: string): string;
var
  LQ: Integer;
begin
  Result := APath;
  LQ := Result.IndexOf('?');
  if (LQ >= 0) then Result := Result.Substring(0, LQ);
  LQ := Result.IndexOf('#');
  if (LQ >= 0) then Result := Result.Substring(0, LQ);
  if (Result = '') or (not Result.StartsWith('/')) then Result := '/';
end;

const
  // 쿠키 Domain 으로 받지 않는 다단계 공개 접미사.
  // 주의: <b>일부만 담은 목록이다</b>(Public Suffix List 전체가 아니다). 한 단계 이름(com·kr …)은
  //   목록 없이 「점이 없으면 거부」로 막고, 여기에는 흔한 국가별 2단계와 널리 쓰는 호스팅 접미사만 둔다.
  //   목록에 없는 공개 접미사로 Domain 을 주면 형제 사이트끼리 쿠키를 나눌 수 있다.
  COOKIE_PUBLIC_SUFFIXES: array[0..110] of string = (
    // 한국
    'co.kr', 'or.kr', 'go.kr', 'ac.kr', 'ne.kr', 're.kr', 'pe.kr', 'hs.kr', 'ms.kr', 'es.kr',
    'sc.kr', 'kg.kr', 'mil.kr', 'seoul.kr', 'busan.kr', 'daegu.kr', 'incheon.kr', 'gwangju.kr',
    'daejeon.kr', 'ulsan.kr', 'gyeonggi.kr', 'gangwon.kr', 'chungbuk.kr', 'chungnam.kr',
    'jeonbuk.kr', 'jeonnam.kr', 'gyeongbuk.kr', 'gyeongnam.kr', 'jeju.kr',
    // 영국·일본·중국
    'co.uk', 'org.uk', 'ac.uk', 'gov.uk', 'ltd.uk', 'plc.uk', 'me.uk', 'net.uk', 'sch.uk',
    'co.jp', 'ne.jp', 'or.jp', 'ac.jp', 'go.jp', 'ad.jp', 'ed.jp', 'gr.jp', 'lg.jp',
    'com.cn', 'net.cn', 'org.cn', 'gov.cn', 'edu.cn',
    // 호주·뉴질랜드·브라질·대만·홍콩·싱가포르·인도·남아공·멕시코·인도네시아
    'com.au', 'net.au', 'org.au', 'edu.au', 'gov.au', 'asn.au', 'id.au',
    'co.nz', 'net.nz', 'org.nz', 'govt.nz', 'ac.nz',
    'com.br', 'net.br', 'org.br', 'gov.br',
    'com.tw', 'net.tw', 'org.tw', 'edu.tw', 'gov.tw', 'idv.tw',
    'com.hk', 'net.hk', 'org.hk', 'edu.hk', 'gov.hk', 'idv.hk',
    'com.sg', 'net.sg', 'org.sg', 'edu.sg', 'gov.sg',
    'co.in', 'net.in', 'org.in', 'gov.in', 'ac.in',
    'co.za', 'org.za', 'gov.za',
    'com.mx', 'org.mx', 'gob.mx',
    'co.id', 'or.id', 'ac.id', 'go.id',
    // 사용자마다 하위 도메인을 나눠 주는 호스팅
    'github.io', 'herokuapp.com', 'blogspot.com', 'appspot.com', 'cloudfront.net',
    'azurewebsites.net', 'pages.dev', 'vercel.app', 'netlify.app', 'firebaseapp.com', 'web.app');

function _IsIpLiteral(const AHost: string): Boolean;
begin
  if (AHost = '') then
  begin
    Exit(False);
  end;

  // IPv6(콜론이 있다) 또는 숫자와 점뿐인 IPv4
  if (AHost.IndexOf(':') >= 0) or AHost.StartsWith('[') then
  begin
    Exit(True);
  end;

  for var LCh in AHost do
  begin
    if not CharInSet(LCh, ['0'..'9', '.']) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

function _IsCookiePublicSuffix(const ADomain: string): Boolean;
begin
  for var LSuffix in COOKIE_PUBLIC_SUFFIXES do
  begin
    if (ADomain = LSuffix) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function _DTToUnix(const ADT: TDateTime): Int64;
begin
  Result := Round((ADT - UNIX_EPOCH_DT) * SecsPerDay);
end;

function _UnixToDT(const AUnix: Int64): TDateTime;
begin
  Result := UNIX_EPOCH_DT + (AUnix / SecsPerDay);
end;

function _B01(const AValue: Boolean): string;
begin
  if AValue then Result := '1' else Result := '0';
end;

{ THttpCookie }

function THttpCookie.IsSession: Boolean;
begin
  Result := (FExpires <= 0);
end;

function THttpCookie.IsExpired: Boolean;
begin
  Result := (FExpires > 0) and (Now > FExpires);
end;

function THttpCookie.MatchesHost(const AHost: string): Boolean;
var
  LHost: string;
begin
  LHost := _NormHost(AHost);
  if (FDomain = '') then Exit(False);
  if (LHost = FDomain) then Exit(True);
  if FHostOnly then Exit(False);
  // 도메인 쿠키: 서브도메인 매칭
  Result := LHost.EndsWith('.' + FDomain);
end;

function THttpCookie.MatchesPath(const APath: string): Boolean;
var
  LReq: string;
begin
  LReq := _NormPath(APath);
  if (FPath = LReq) then Exit(True);
  if LReq.StartsWith(FPath) then
  begin
    if FPath.EndsWith('/') then Exit(True);
    if (LReq.Length > FPath.Length) and (LReq.Chars[FPath.Length] = '/') then Exit(True);
  end;
  Result := False;
end;

function THttpCookie.ToSetCookieString: string;
begin
  Result := FName + '=' + FValue;
  if not IsSession then
    Result := Result + '; Expires=' + THttpUtils.RFC1123_DateToStr(FExpires);
  if (FPath <> '') then
    Result := Result + '; Path=' + FPath;
  if (FDomain <> '') and not FHostOnly then
    Result := Result + '; Domain=' + FDomain;
  if FSecure then Result := Result + '; Secure';
  if FHttpOnly then Result := Result + '; HttpOnly';
end;

{ THttpCookieJar }

constructor THttpCookieJar.Create;
begin
  FLock := TSafeObject.Create;
  FItems := TObjectList<THttpCookie>.Create(True);
  FMaxCount := 3000;
  FMaxPerDomain := 50;
end;

destructor THttpCookieJar.Destroy;
begin
  FLock.Enter;
  try
    FreeAndNil(FItems);
  finally
    FLock.Leave;
  end;
  inherited;
end;

function THttpCookieJar.IndexOf_NoLock(const ADomain, APath, AName: string): Integer;
begin
  for var I := 0 to FItems.Count - 1 do
    if (FItems[I].FDomain = ADomain) and (FItems[I].FPath = APath) and (FItems[I].FName = AName) then
      Exit(I);
  Result := -1;
end;

procedure THttpCookieJar.PurgeExpired_NoLock;
begin
  for var I := FItems.Count - 1 downto 0 do
    if FItems[I].IsExpired then
      FItems.Delete(I);
end;

procedure THttpCookieJar.EnforceLimit_NoLock(const ADomain: string);
begin
  // 도메인당 상한 — 한 사이트가 쿠키를 쏟아 다른 사이트의 쿠키를 밀어내지 못하게 먼저 본다
  if (FMaxPerDomain > 0) then
  begin
    while True do
    begin
      var LCount := 0;
      var LOldest := -1;
      for var I := 0 to FItems.Count - 1 do
      begin
        if (FItems[I].FDomain = ADomain) then
        begin
          Inc(LCount);
          if (LOldest < 0) or (FItems[I].FLastAccess < FItems[LOldest].FLastAccess) then
          begin
            LOldest := I;
          end;
        end;
      end;

      if (LCount <= FMaxPerDomain) then
      begin
        Break;
      end;

      FItems.Delete(LOldest);
    end;
  end;

  if (FMaxCount <= 0) then Exit;

  while (FItems.Count > FMaxCount) do
  begin
    // 가장 오래 접근 안 된 쿠키 제거
    var LOldest := 0;
    for var I := 1 to FItems.Count - 1 do
      if (FItems[I].FLastAccess < FItems[LOldest].FLastAccess) then
        LOldest := I;
    FItems.Delete(LOldest);
  end;
end;

procedure THttpCookieJar.SetCookie(const AReqHost, AReqPath: string;
  const AReqSecure: Boolean; const ACookie: TResponseCookie);
var
  LReqHost: string;
  LDomain: string;
  LPath: string;
  LHostOnly: Boolean;
  LExpires: TDateTime;
  LIdx: Integer;
  LItem: THttpCookie;
begin
  if (ACookie.Name = '') then Exit;

  // 평문 응답이 Secure 쿠키를 심지 못한다(RFC 6265bis §5.6) — 심게 두면 http 중간자가 https 쿠키를 덮는다.
  if ACookie.Secure and not AReqSecure then Exit;

  LReqHost := _NormHost(AReqHost);
  if (LReqHost = '') then Exit;

  // 도메인 / host-only 판정
  LDomain := ACookie.Domain.Trim.ToLower;
  while LDomain.StartsWith('.') do
    LDomain := LDomain.Substring(1);
  while LDomain.EndsWith('.') do
    LDomain := LDomain.Substring(0, LDomain.Length - 1);

  if (LDomain = '') or (LDomain = LReqHost) then
  begin
    LDomain := LReqHost;
    LHostOnly := True;
  end
  else
  begin
    LHostOnly := False;
    // 도메인 쿠키는 요청 호스트가 해당 도메인에 속해야만 허용(스푸핑 방지)
    if (LReqHost <> LDomain) and not LReqHost.EndsWith('.' + LDomain) then Exit;

    // 주의: 한 단계 이름(com·kr)·IP·공개 접미사(co.kr)에 거는 쿠키는 그 아래 모든 사이트로 간다 — 받지 않는다.
    //   IP 로 접속했으면 도메인 쿠키 자체가 성립하지 않는다(1.2.3.4 가 2.3.4 에 걸 수 없다).
    if (LDomain.IndexOf('.') < 0) or _IsIpLiteral(LDomain) or _IsIpLiteral(LReqHost)
      or _IsCookiePublicSuffix(LDomain) then Exit;
  end;

  // 경로
  LPath := ACookie.Path;
  if (LPath = '') then LPath := _NormPath(AReqPath);

  FLock.Enter;
  try
    LIdx := IndexOf_NoLock(LDomain, LPath, ACookie.Name);

    // 삭제 지시(Max-Age<0 또는 과거 Expires)
    if (ACookie.MaxAge < 0) then
    begin
      if (LIdx >= 0) then FItems.Delete(LIdx);
      Exit;
    end;

    if (ACookie.MaxAge = 0) then
      LExpires := 0                                  // 세션 쿠키
    else
      LExpires := Now + (ACookie.MaxAge / SecsPerDay);

    if (LIdx >= 0) then
      LItem := FItems[LIdx]                           // 갱신(CreatedAt 유지)
    else
    begin
      LItem := THttpCookie.Create;
      LItem.FCreatedAt := Now;
      FItems.Add(LItem);
    end;

    LItem.FName := ACookie.Name;
    LItem.FValue := ACookie.Value;
    LItem.FDomain := LDomain;
    LItem.FPath := LPath;
    LItem.FExpires := LExpires;
    LItem.FSecure := ACookie.Secure;
    LItem.FHttpOnly := ACookie.HttpOnly;
    LItem.FHostOnly := LHostOnly;
    LItem.FLastAccess := Now;

    PurgeExpired_NoLock;
    EnforceLimit_NoLock(LDomain);
  finally
    FLock.Leave;
  end;
end;

procedure THttpCookieJar.Store(const AReqHost, AReqPath: string;
  const AReqSecure: Boolean; const ACookies: TResponseCookies);
var
  LCookie: TResponseCookie;
begin
  if (ACookies = nil) then Exit;
  for LCookie in ACookies do
    SetCookie(AReqHost, AReqPath, AReqSecure, LCookie);
end;

procedure THttpCookieJar.Store(const AHost: string; const ACookies: TResponseCookies);
begin
  Store(AHost, '/', False, ACookies);
end;

// path 길이 내림차순 → 생성시각 오름차순(RFC 6265 5.4)
procedure _SortCookies(var AArr: TArray<THttpCookie>);
begin
  if (Length(AArr) < 2) then
  begin
    Exit;
  end;

  TArray.Sort<THttpCookie>(AArr, TComparer<THttpCookie>.Construct(
    function(const ALeft, ARight: THttpCookie): Integer
    begin
      Result := CompareValue(Length(ARight.FPath), Length(ALeft.FPath));
      if (Result = 0) then
      begin
        Result := CompareValue(ALeft.FCreatedAt, ARight.FCreatedAt);
      end;
    end));
end;

function THttpCookieJar.Match_NoLock(const AHost, APath: string;
  const ASsl: Boolean): TArray<THttpCookie>;
var
  LCount: Integer;
  LNow: TDateTime;
begin
  PurgeExpired_NoLock;

  // 배열을 한 번에 잡고 채운다 — 한 칸씩 늘리면 쿠키 수의 제곱으로 복사한다
  SetLength(Result, FItems.Count);
  LCount := 0;
  LNow := Now;
  for var LItem in FItems do
  begin
    if LItem.FSecure and not ASsl then Continue;
    if not LItem.MatchesHost(AHost) then Continue;
    if not LItem.MatchesPath(APath) then Continue;
    LItem.FLastAccess := LNow;
    Result[LCount] := LItem;
    Inc(LCount);
  end;
  SetLength(Result, LCount);
  _SortCookies(Result);
end;

function THttpCookieJar.GetCookies(const AHost, APath: string;
  const ASsl: Boolean): TArray<THttpCookie>;
begin
  FLock.Enter;
  try
    Result := Match_NoLock(AHost, APath, ASsl);
  finally
    FLock.Leave;
  end;
end;

function THttpCookieJar.CookieHeader(const AHost, APath: string; const ASsl: Boolean): string;
var
  LArr: TArray<THttpCookie>;
  LSB: TStringBuilder;
begin
  // 주의: 문자열은 락 안에서 만든다 — 락을 놓은 뒤 읽으면 다른 스레드의 SetCookie 가 지운 객체를 읽는다.
  LSB := TStringBuilder.Create;
  try
    FLock.Enter;
    try
      LArr := Match_NoLock(AHost, APath, ASsl);
      for var LItem in LArr do
      begin
        if (LSB.Length > 0) then LSB.Append('; ');
        LSB.Append(LItem.FName).Append('=').Append(LItem.FValue);
      end;
    finally
      FLock.Leave;
    end;
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function THttpCookieJar.CookieHeader(const AHost: string; const ASsl: Boolean): string;
begin
  Result := CookieHeader(AHost, '/', ASsl);
end;

function THttpCookieJar.All: TArray<THttpCookie>;
begin
  FLock.Enter;
  try
    Result := FItems.ToArray;
  finally
    FLock.Leave;
  end;
end;

procedure THttpCookieJar.Clear;
begin
  FLock.Enter;
  try
    FItems.Clear;
  finally
    FLock.Leave;
  end;
end;

procedure THttpCookieJar.ClearSession;
begin
  FLock.Enter;
  try
    for var I := FItems.Count - 1 downto 0 do
      if FItems[I].IsSession then
        FItems.Delete(I);
  finally
    FLock.Leave;
  end;
end;

function THttpCookieJar.PurgeExpired: Integer;
begin
  FLock.Enter;
  try
    Result := FItems.Count;
    PurgeExpired_NoLock;
    Result := Result - FItems.Count;
  finally
    FLock.Leave;
  end;
end;

function THttpCookieJar.Remove(const ADomain, APath, AName: string): Boolean;
begin
  FLock.Enter;
  try
    var LIdx := IndexOf_NoLock(_NormHost(ADomain), APath, AName);
    Result := (LIdx >= 0);
    if Result then FItems.Delete(LIdx);
  finally
    FLock.Leave;
  end;
end;

function THttpCookieJar.RemoveHost(const AHost: string): Integer;
begin
  Result := 0;
  FLock.Enter;
  try
    for var I := FItems.Count - 1 downto 0 do
      if FItems[I].MatchesHost(AHost) then
      begin
        FItems.Delete(I);
        Inc(Result);
      end;
  finally
    FLock.Leave;
  end;
end;

function THttpCookieJar.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FItems.Count;
  finally
    FLock.Leave;
  end;
end;

procedure THttpCookieJar.SaveToFile(const AFileName: string);
var
  LLines: TStringList;
  LItem: THttpCookie;
begin
  LLines := TStringList.Create;
  try
    LLines.Add('# SCHttp Cookie Jar/1');
    FLock.Enter;
    try
      PurgeExpired_NoLock;
      for LItem in FItems do
      begin
        if LItem.IsSession then Continue;   // 영구 쿠키만 저장
        LLines.Add(string.Join(#9, [
          LItem.FDomain,
          _B01(LItem.FHostOnly),
          LItem.FPath,
          _B01(LItem.FSecure),
          _B01(LItem.FHttpOnly),
          _DTToUnix(LItem.FExpires).ToString,
          LItem.FName,
          THttpUtils.UrlEncode(LItem.FValue)]));
      end;
    finally
      FLock.Leave;
    end;
    LLines.SaveToFile(AFileName, TEncoding.UTF8);
  finally
    LLines.Free;
  end;
end;

procedure THttpCookieJar.LoadFromFile(const AFileName: string);
var
  LLines: TStringList;
  LParts: TArray<string>;
  LLine: string;
  LExpUnix: Int64;
  LItem: THttpCookie;
begin
  if not FileExists(AFileName) then Exit;

  LLines := TStringList.Create;
  try
    LLines.LoadFromFile(AFileName, TEncoding.UTF8);

    FLock.Enter;
    try
      for LLine in LLines do
      begin
        if (LLine = '') or LLine.StartsWith('#') then Continue;
        LParts := LLine.Split([#9]);
        if (Length(LParts) < 8) then Continue;
        if not TryStrToInt64(LParts[5], LExpUnix) then Continue;

        // 만료분은 건너뜀
        if (LExpUnix > 0) and (_UnixToDT(LExpUnix) < Now) then Continue;

        var LDomain := _NormHost(LParts[0]);
        var LPath := LParts[2];
        var LName := LParts[6];

        var LIdx := IndexOf_NoLock(LDomain, LPath, LName);
        if (LIdx >= 0) then
          LItem := FItems[LIdx]
        else
        begin
          LItem := THttpCookie.Create;
          LItem.FCreatedAt := Now;
          FItems.Add(LItem);
        end;

        LItem.FDomain := LDomain;
        LItem.FHostOnly := (LParts[1] = '1');
        LItem.FPath := LPath;
        LItem.FSecure := (LParts[3] = '1');
        LItem.FHttpOnly := (LParts[4] = '1');
        LItem.FExpires := _UnixToDT(LExpUnix);
        LItem.FName := LName;
        LItem.FValue := THttpUtils.UrlDecode(LParts[7]);
        LItem.FLastAccess := Now;
      end;
    finally
      FLock.Leave;
    end;
  finally
    LLines.Free;
  end;
end;

{ THttpClient }

procedure THttpClient.CancelAll;
var
  LHttpCli: IHttpClientSocket;
begin
  for LHttpCli in FHttpCliArr do
    LHttpCli.CloseAll;
end;

function THttpClient.Request(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader; const ARequestBody: TBytes;
  const AResponseStream: TStream): IHttpClientResponse;
var
  LEvent: TEvent;
  LResponse: IHttpClientResponse;
  LLock: TCriticalSection;
  LConnection: IHttpClientConnection;
  LExpired: Boolean;
begin
  // 비동기 DoRequest 를 TEvent 로 대기하여 동기화한다.
  // 콜백(성공/실패/타임아웃)은 항상 1회 호출되므로 대기는 반드시 풀린다.
  LExpired := False;
  LLock := TCriticalSection.Create;
  LEvent := TEvent.Create(nil, True, False, '');
  try
    DoRequest(AMethod, AUrl, AHttpHeaders, ARequestBody, AResponseStream,
      // 리다이렉트 홉마다 불린다 — 지금 홉의 연결을 기억해 두었다가 기한이 지나면 끊는다
      procedure(const ARequest: IHttpClientRequest)
      var
        LClose: Boolean;
      begin
        LLock.Enter;
        try
          LConnection := ARequest.Connection;
          LClose := LExpired;
        finally
          LLock.Leave;
        end;

        if LClose and (ARequest.Connection <> nil) then
        begin
          ARequest.Connection.Close;
        end;
      end,
      procedure(const AResp: IHttpClientResponse)
      begin
        LResponse := AResp;
        LEvent.SetEvent;
      end);

    // 주의: TimeoutMs 는 「마지막 송수신 뒤 조용한 시간」이다 — 조금씩 계속 오는 응답은 그것으로 끝나지 않으므로
    //   DeadlineMs 가 있으면 전체 시간으로 한 번 더 묶는다.
    var LDeadline := FDeadlineMs;
    if (LDeadline > 0) and (LEvent.WaitFor(Cardinal(LDeadline)) <> wrSignaled) then
    begin
      var LToClose: IHttpClientConnection;
      LLock.Enter;
      try
        LExpired := True;
        LToClose := LConnection;
      finally
        LLock.Leave;
      end;

      if (LToClose <> nil) then
      begin
        LToClose.Close;
      end;
    end;

    LEvent.WaitFor;   // 기본 INFINITE — 클라이언트 Timeout 이 응답/실패 콜백을 보장
    Result := LResponse;
  finally
    LEvent.Free;
    LLock.Free;
    LConnection := nil;
  end;
end;

function THttpClient.Get(const AUrl: string;
  const AResponseStream: TStream; const AHttpHeaders: THttpHeader): IHttpClientResponse;
begin
  Result := Request('GET', AUrl, AHttpHeaders, nil, AResponseStream);
end;

function THttpClient.Post(const AUrl: string; const ARequestBody: TBytes;
  const AResponseStream: TStream; const AHttpHeaders: THttpHeader): IHttpClientResponse;
begin
  Result := Request('POST', AUrl, AHttpHeaders, ARequestBody, AResponseStream);
end;

function THttpClient.Put(const AUrl: string; const ARequestBody: TBytes;
  const AResponseStream: TStream; const AHttpHeaders: THttpHeader): IHttpClientResponse;
begin
  Result := Request('PUT', AUrl, AHttpHeaders, ARequestBody, AResponseStream);
end;

function THttpClient.Patch(const AUrl: string; const ARequestBody: TBytes;
  const AResponseStream: TStream; const AHttpHeaders: THttpHeader): IHttpClientResponse;
begin
  Result := Request('PATCH', AUrl, AHttpHeaders, ARequestBody, AResponseStream);
end;

function THttpClient.Delete(const AUrl: string; const ARequestBody: TBytes;
  const AResponseStream: TStream; const AHttpHeaders: THttpHeader): IHttpClientResponse;
begin
  Result := Request('DELETE', AUrl, AHttpHeaders, ARequestBody, AResponseStream);
end;

function THttpClient.Head(const AUrl: string;
  const AHttpHeaders: THttpHeader): IHttpClientResponse;
begin
  Result := Request('HEAD', AUrl, AHttpHeaders, nil, nil);
end;

constructor THttpClient.Create(const AIoThreads,
  AMaxConnsPerServer: Integer; const ACompressType: TCompressType);
begin
  // 일단 시간 초과를 2분으로 설정
  // 실제 연결은 데이터 패킷을 하나 받을 때마다 타이머를 갱신함
  // 그래서 2분 안에 대용량 데이터 수신을 완료하지 못할까 걱정할 필요 없음
  // 정상적인 응답은 데이터가 크면 여러 개의 작은 데이터 패킷으로 나뉘어 전송됨
  // 각각의 작은 데이터 패킷이 2분 안에 전송되지 못할 가능성은 낮으며, 정말로 2분 안에 작은 데이터 패킷 하나도 전송하지 못하는 경우라면
  // 시간 초과로 판정하는 것이 맞음. 왜냐하면 그런 네트워크 환경은 정말 너무 열악하여 정상적인 네트워크 통신을 거의 완료할 수 없기 때문
  FTimeoutMs := 120000;

  // 유휴 시간 초과 기본값을 10초로 설정
  FIdleoutMs := 10000;

  // 기본적으로 연결 재사용
  FReUseConnection := True;

  // 보안 기본값: HTTPS 서버 인증서를 검증한다(체인 + 호스트명). 자체서명/개발 환경은
  // 명시적으로 Client.VerifyCert := False 로 해제(curl/브라우저와 동일한 strict 기본).
  FVerifyCert := True;

  // 기본적으로 3xx 리다이렉트 추적
  FFollowRedirects := True;
  FMaxRedirects := 10;

  FProxy := FDefaultProxy;

  FIoThreads := AIoThreads;
  FMaxConnsPerServer := AMaxConnsPerServer;
  FCompressType := ACompressType;
  FLock := TSafeObject.Create;
  FCookieJar := THttpCookieJar.Create;
  FHttpCliArr := [];
end;

constructor THttpClient.Create(const AIoThreads: Integer;
  const ACompressType: TCompressType);
begin
  Create(AIoThreads, 2, ACompressType);
end;

destructor THttpClient.Destroy;
begin
  // 주의: 스케줄러를 소켓보다 먼저 멈춘다 — 멈춘 뒤로는 시간 초과 콜백이 없다. 이 소멸자가 스케줄러의
  //   콜백 안에서 불렸으면(마지막 참조를 콜백이 놓음) 자신을 기다릴 수 없으므로 기다리지 않고,
  //   스레드는 그 콜백이 돌아오는 즉시 끝나며 스스로 해제된다(FreeOnTerminate).
  var LOnSchedulerThread := False;
  if Assigned(FScheduler) then
  begin
    LOnSchedulerThread := (TThread.CurrentThread.ThreadID = FScheduler.ThreadID);
    FScheduler.Shutdown;
  end;

  for var LHttpCli in FHttpCliArr do
  begin
    (LHttpCli as THttpClientSocket).FClosing := True;
  end;

  if (FHttpCli <> nil) then
    FHttpCli.StopLoop;

  if (FHttpsCli <> nil) then
    FHttpsCli.StopLoop;

  if Assigned(FScheduler) then
  begin
    // IO 스레드가 모두 멈춘 뒤라 소켓이 더는 스케줄러를 부르지 않는다. StopLoop 중에 다시 걸린
    // 항목도 소켓이 살아 있는 지금 놓는다(연결의 소멸자가 소켓을 만진다).
    for var LHttpCli in FHttpCliArr do
    begin
      (LHttpCli as THttpClientSocket).FScheduler := nil;
    end;

    FScheduler.Shutdown;
    if LOnSchedulerThread then
    begin
      FScheduler.FreeOnTerminate := True;
      FScheduler := nil;
    end
    else
    begin
      FreeAndNil(FScheduler);
    end;
  end;

  FreeAndNil(FCookieJar);

  inherited;
end;

class constructor THttpClient.Create;
begin
  FDefaultIOThreads := 4;
end;

class destructor THttpClient.Destroy;
begin
  // GetDefault 의 수동 _AddRef 와 클래스 변수 참조를 균형 있게 해제하여
  // 프로세스 종료 시 IO 스레드/소켓 누수 및 언로드 시 크래시를 방지함
  if (FDefault <> nil) then
  begin
    // GetDefault 에서 수행한 수동 _AddRef 를 상쇄
    FDefault._Release;

    // 클래스 변수가 보유한 인터페이스 참조를 해제(refcount 0 이면 Destroy 호출 →
    // 내부적으로 FHttpCli/FHttpsCli.StopLoop 수행)
    FDefault := nil;
  end;
end;

function THttpClient.CreateHttpCli(const AProtocol: string): IHttpClientSocket;
begin
  // 호출자가 _Lock 을 쥐고 부른다(DoRequest·Prepare) — 스케줄러도 그 안에서 한 번만 만든다
  if SameText(AProtocol, HTTP) then
  begin
    if (FHttpCli = nil) then
    begin
      if not Assigned(FScheduler) then
      begin
        FScheduler := THttpTimeoutScheduler.Create;
      end;

      FHttpCli := THttpClientSocket.Create(Self, FIoThreads, FMaxConnsPerServer, False, FReUseConnection, FCompressType);
      (FHttpCli as THttpClientSocket).FScheduler := FScheduler;
      FHttpCliArr := FHttpCliArr + [FHttpCli];
    end;

    Result := FHttpCli;
  end else
  if SameText(AProtocol, HTTPS) then
  begin
    if (FHttpsCli = nil) then
    begin
      if not Assigned(FScheduler) then
      begin
        FScheduler := THttpTimeoutScheduler.Create;
      end;

      FHttpsCli := THttpClientSocket.Create(Self, FIoThreads, FMaxConnsPerServer, True, FReUseConnection, FCompressType);
      // 서버 인증서 검증 설정 적용(생성 직후, 첫 연결 전)
      _ApplyTls;
      (FHttpsCli as THttpClientSocket).FScheduler := FScheduler;
      FHttpCliArr := FHttpCliArr + [FHttpsCli];
    end;

    Result := FHttpsCli;
  end else
    raise EHttpClient.CreateFmt('Invalid protocol:%s', [AProtocol]);
end;

procedure THttpClient.DoRequest(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader;
  const ARequestBody: THttpChunkDataFunc;
  const AResponseStream: TStream;
  const AInitProc: THttpRequestInitProc;
  const ACallback: THttpResponseProc);
var
  LHttpCli: IHttpClientSocket;
  LRequestObj: THttpClientRequest;
  LRequest: IHttpClientRequest;
begin
  LRequestObj := THttpClientRequest.Create(
    AMethod,
    AUrl,
    AHttpHeaders,
    ARequestBody,
    AResponseStream,
    AInitProc,
    // chunked 본문 함수형 경로 — 307/308 보존 시 본문 재전송 불가(스트림 1회 소비).
    // 이 경로는 GET 변환만 지원.
    _RedirectWrap(AUrl, '', AHttpHeaders, nil, 0, AResponseStream, AInitProc, FMaxRedirects, ACallback));
  LRequest := LRequestObj;

  // 프로토콜에 따라 HttpCli 객체를 가져옴
  _Lock;
  try
    LHttpCli := CreateHttpCli(LRequestObj.FProtocol);
  finally
    _Unlock;
  end;

  LHttpCli.DoRequest(LRequest);
end;

procedure THttpClient.DoRequest(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader; const ARequestBody: Pointer;
  const ABodySize: NativeInt; const AResponseStream: TStream;
  const AInitProc: THttpRequestInitProc;
  const ACallback: THttpResponseProc);
begin
  _DoRequestCore(AMethod, AUrl, AHttpHeaders, ARequestBody, ABodySize,
    AResponseStream, AInitProc,
    _RedirectWrap(AUrl, AMethod, AHttpHeaders, ARequestBody, ABodySize,
      AResponseStream, AInitProc, FMaxRedirects, ACallback));
end;

procedure THttpClient._DoRequestCore(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader; const ARequestBody: Pointer;
  const ABodySize: NativeInt; const AResponseStream: TStream;
  const AInitProc: THttpRequestInitProc; const ACallback: THttpResponseProc);
var
  LHttpCli: IHttpClientSocket;
  LRequestObj: THttpClientRequest;
  LRequest: IHttpClientRequest;
begin
  LRequestObj := THttpClientRequest.Create(
    AMethod, AUrl, AHttpHeaders, ARequestBody, ABodySize,
    AResponseStream, AInitProc, ACallback);
  LRequest := LRequestObj;

  _Lock;
  try
    LHttpCli := CreateHttpCli(LRequestObj.FProtocol);
  finally
    _Unlock;
  end;

  LHttpCli.DoRequest(LRequest);
end;

procedure THttpClient.DoRequest(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader; const ARequestBody: TBytes; const AOffset,
  ACount: NativeInt; const AResponseStream: TStream;
  const AInitProc: THttpRequestInitProc;
  const ACallback: THttpResponseProc);
var
  LBody: TBytes;
  LOffset, LCount: NativeInt;
begin
  // 참조 카운트 증가
  LBody := ARequestBody;

  LOffset := AOffset;
  LCount := ACount;
  THttpUtils.AdjustOffsetCount(Length(LBody), LOffset, LCount);

  DoRequest(AMethod, AUrl, AHttpHeaders,
    Pointer(PByte(LBody) + LOffset), LCount,
    AResponseStream,
    AInitProc,
    procedure(const AResponse: IHttpClientResponse)
    begin
      // 참조 카운트 감소
      LBody := nil;

      if Assigned(ACallback) then
        ACallback(AResponse);
    end);
end;

procedure THttpClient.DoRequest(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader; const ARequestBody: TBytes;
  const AResponseStream: TStream;
  const AInitProc: THttpRequestInitProc;
  const ACallback: THttpResponseProc);
begin
  DoRequest(AMethod, AUrl, AHttpHeaders,
    ARequestBody, 0, Length(ARequestBody),
    AResponseStream,
    AInitProc,
    ACallback);
end;

procedure THttpClient.DoRequest(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader; const ARequestBody: TStream; const AOffset,
  ACount: Int64; const AResponseStream: TStream;
  const AInitProc: THttpRequestInitProc;
  const ACallback: THttpResponseProc);
var
  LOffset, LCount: Int64;
  LBody: TStream;
  LBuffer: TBytes;
begin
  if (ARequestBody <> nil) then
  begin
    LOffset := AOffset;
    LCount := ACount;
    THttpUtils.AdjustOffsetCount(ARequestBody.Size, LOffset, LCount);

    if (ARequestBody is TCustomMemoryStream) then
    begin
      DoRequest(AMethod, AUrl, AHttpHeaders,
        (PByte(TCustomMemoryStream(ARequestBody).Memory) + LOffset), LCount,
        AResponseStream,
        AInitProc,
        ACallback);

      Exit;
    end;

    LBody := ARequestBody;
    LBody.Position := LOffset;

    SetLength(LBuffer, SND_BUF_SIZE);
  end else
    LCount := 0;

  DoRequest(AMethod, AUrl, AHttpHeaders,
    function(const AData: PPointer; const ACount: PNativeInt): Boolean
    begin
      if (LCount <= 0) then
      begin
        LBuffer := nil;
        Exit(False);
      end;

      AData^ := @LBuffer[0];
      ACount^ := LBody.Read(LBuffer[0], Min(LCount, SND_BUF_SIZE));

      Result := (ACount^ > 0);

      if Result then
        Dec(LCount, ACount^);
    end,
    AResponseStream,
    AInitProc,
    ACallback);
end;

procedure THttpClient.DoRequest(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader; const ARequestBody,
  AResponseStream: TStream;
  const AInitProc: THttpRequestInitProc;
  const ACallback: THttpResponseProc);
begin
  DoRequest(AMethod, AUrl, AHttpHeaders,
    ARequestBody, 0, 0,
    AResponseStream,
    AInitProc,
    ACallback);
end;

procedure THttpClient._Lock;
begin
  FLock.Enter;
end;

procedure THttpClient._Reschedule;
begin
  if Assigned(FScheduler) then
  begin
    FScheduler.Reschedule;
  end;
end;

procedure THttpClient._Unlock;
begin
  FLock.Leave;
end;

procedure THttpClient.DoRequest(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader; const ARequestBody: TFormUrlEncoded;
  const AResponseStream: TStream;
  const AInitProc: THttpRequestInitProc;
  const ACallback: THttpResponseProc);
var
  LReqBytes: TBytes;
  LUrl: string;
  LHasBody: Boolean;
begin
  LUrl := AUrl;
  LReqBytes := nil;

  // 주의: GET·HEAD 는 본문을 싣지 않는다 — 폼은 쿼리 문자열로 붙인다(HTML 폼 제출과 같다).
  //   본문에 넣으면 서버는 쿼리가 빈 GET 을 받는다.
  LHasBody := not (SameText(AMethod, 'GET') or SameText(AMethod, 'HEAD'));
  if (ARequestBody <> nil) and (ARequestBody.Count > 0) then
  begin
    var LEncoded := ARequestBody.Encode;
    if LHasBody then
    begin
      LReqBytes := TEncoding.ANSI.GetBytes(LEncoded);
    end
    else
    begin
      var LHashAt := LUrl.IndexOf('#');
      var LFragment := '';
      if (LHashAt >= 0) then
      begin
        LFragment := LUrl.Substring(LHashAt);
        LUrl := LUrl.Substring(0, LHashAt);
      end;

      if (LUrl.IndexOf('?') < 0) then
        LUrl := LUrl + '?' + LEncoded
      else
      if LUrl.EndsWith('?') or LUrl.EndsWith('&') then
        LUrl := LUrl + LEncoded
      else
        LUrl := LUrl + '&' + LEncoded;

      LUrl := LUrl + LFragment;
    end;
  end;

  DoRequest(AMethod, LUrl, AHttpHeaders,
    LReqBytes,
    AResponseStream,
    procedure(const ARequest: IHttpClientRequest)
    begin
      if Assigned(AInitProc) then
        AInitProc(ARequest);

      // 폼 형식은 본문을 실을 때만, 사용자가 정해 두지 않았을 때만 적는다
      if LHasBody and (ARequest.Header[HEADER_CONTENT_TYPE] = '') then
        ARequest.Header[HEADER_CONTENT_TYPE] := TMediaType.APPLICATION_FORM_URLENCODED_TYPE;
    end,
    ACallback);
end;

procedure THttpClient.DoRequest(const AMethod, AUrl: string;
  const AHttpHeaders: THttpHeader; const ARequestBody: THttpMultiPartFormData;
  const AResponseStream: TStream; const AInitProc: THttpRequestInitProc;
  const ACallback: THttpResponseProc);
var
  LHttpMultiPartFormData: TStream;
begin
  if (ARequestBody <> nil) then
    LHttpMultiPartFormData := THttpMultiPartFormStream.Create(ARequestBody)
  else
    LHttpMultiPartFormData := nil;

  DoRequest(AMethod, AUrl, AHttpHeaders,
    LHttpMultiPartFormData,
    AResponseStream,
    procedure(const ARequest: IHttpClientRequest)
    begin
      if Assigned(AInitProc) then
        AInitProc(ARequest);

      if (ARequestBody <> nil) then
        ARequest.Header[HEADER_CONTENT_TYPE] := TMediaType.MULTIPART_FORM_DATA + '; boundary=' + ARequestBody.Boundary;
    end,
    procedure(const AResponse: IHttpClientResponse)
    begin
      if (LHttpMultiPartFormData <> nil) then
        FreeAndNil(LHttpMultiPartFormData);

      if Assigned(ACallback) then
        ACallback(AResponse);
    end);
end;

class function THttpClient.GetDefault: IHttpClient;
var
  LDefault: IHttpClient;
begin
  if (FDefault = nil) then
  begin
    LDefault := THttpClient.Create(FDefaultIOThreads);
    if AtomicCmpExchange(Pointer(FDefault), Pointer(LDefault), nil) <> nil then
      LDefault := nil
    else
      FDefault._AddRef;
  end;
  Result := FDefault;
end;

function THttpClient.GetIdleout: Integer;
begin
  Result := _MsToSec(FIdleoutMs);
end;

function THttpClient.GetIdleoutMs: Integer;
begin
  Result := FIdleoutMs;
end;

function THttpClient.GetIoThreads: Integer;
begin
  Result := FIoThreads;
end;

function THttpClient.GetMaxConnsPerServer: Integer;
begin
  Result := FMaxConnsPerServer;
end;

function THttpClient.GetReUseConnection: Boolean;
begin
  Result := FReUseConnection;
end;

function THttpClient.GetTimeout: Integer;
begin
  Result := _MsToSec(FTimeoutMs);
end;

function THttpClient.GetTimeoutMs: Integer;
begin
  Result := FTimeoutMs;
end;

function THttpClient.GetVerifyCert: Boolean;
begin
  Result := FVerifyCert;
end;

procedure THttpClient.SetVerifyCert(const AValue: Boolean);
begin
  FVerifyCert := AValue;
  // 이미 https 소켓이 만들어졌다면 즉시 반영(아직이면 CreateHttpCli 에서 적용)
  if (FHttpsCli <> nil) then
    _ApplyTls;
end;

function THttpClient.GetTrustedCaPem: string;
begin
  Result := FTrustedCaPem;
end;

procedure THttpClient.SetTrustedCaPem(const AValue: string);
begin
  FTrustedCaPem := AValue;
  if (FHttpsCli <> nil) then
    _ApplyTls;
end;

procedure THttpClient._ApplyTls;
var
  LSocket: THttpClientSocket;
begin
  LSocket := FHttpsCli as THttpClientSocket;
  LSocket.SetVerifyCert(FVerifyCert);
  if FVerifyCert and (FTrustedCaPem <> '') then
  begin
    // 주의: RequireClientCert 는 PEM 을 이 SSL_CTX 의 신뢰 저장소에 더하고 SSL_VERIFY_PEER 를 켠다.
    //   이름은 서버용이지만 클라이언트에서는 FAIL_IF_NO_PEER_CERT 가 무시되므로 서버 인증서 검증에 그대로 맞는다.
    LSocket.RequireClientCert(FTrustedCaPem);
  end;
end;

function THttpClient.GetUseCookies: Boolean;
begin
  Result := FUseCookies;
end;

procedure THttpClient.SetUseCookies(const AValue: Boolean);
begin
  FUseCookies := AValue;
end;

function THttpClient.GetFollowRedirects: Boolean;
begin
  Result := FFollowRedirects;
end;

procedure THttpClient.SetFollowRedirects(const AValue: Boolean);
begin
  FFollowRedirects := AValue;
end;

function THttpClient.GetMaxRedirects: Integer;
begin
  Result := FMaxRedirects;
end;

procedure THttpClient.SetMaxRedirects(const AValue: Integer);
begin
  FMaxRedirects := AValue;
end;

function THttpClient.GetProxyHost: string;
begin
  Result := FProxy.Host;
end;

procedure THttpClient.SetProxyHost(const AValue: string);
begin
  FProxy.Host := AValue;
end;

function THttpClient.GetProxyPort: Word;
begin
  Result := FProxy.Port;
end;

procedure THttpClient.SetProxyPort(const AValue: Word);
begin
  FProxy.Port := AValue;
end;

function THttpClient.GetProxy: THttpProxy;
begin
  Result := FProxy;
end;

procedure THttpClient.SetProxy(const AValue: THttpProxy);
begin
  FProxy := AValue;
end;

function THttpClient.GetDeadlineMs: Integer;
begin
  Result := FDeadlineMs;
end;

procedure THttpClient.SetDeadlineMs(const AValue: Integer);
begin
  FDeadlineMs := AValue;
end;

function THttpClient.GetAllowInsecureRedirect: Boolean;
begin
  Result := FAllowInsecureRedirect;
end;

procedure THttpClient.SetAllowInsecureRedirect(const AValue: Boolean);
begin
  FAllowInsecureRedirect := AValue;
end;

function THttpClient.GetKeepHeadersOnRedirect: Boolean;
begin
  Result := FKeepHeadersOnRedirect;
end;

procedure THttpClient.SetKeepHeadersOnRedirect(const AValue: Boolean);
begin
  FKeepHeadersOnRedirect := AValue;
end;

function _UrlScheme(const AUrl: string): string;
var
  LP: Integer;
begin
  LP := Pos('://', AUrl);
  if (LP > 0) then
  begin
    Result := Copy(AUrl, 1, LP - 1).ToLower;
  end
  else
  begin
    Result := '';
  end;
end;

// 스킴://호스트:포트 — 기본 포트를 채워 https://a 와 https://a:443 이 같은 오리진이 되게 한다.
function _UrlOrigin(const AUrl: string): string;
var
  LP, LEnd, LAt, LColon: Integer;
  LScheme, LAuth, LHost, LPort: string;
begin
  LP := Pos('://', AUrl);
  if (LP <= 0) then
  begin
    Exit(AUrl.ToLower);
  end;

  LScheme := Copy(AUrl, 1, LP - 1).ToLower;
  LAuth := Copy(AUrl, LP + 3, Length(AUrl));
  LEnd := Length(LAuth) + 1;
  for var I := 1 to Length(LAuth) do
  begin
    if CharInSet(LAuth[I], ['/', '?', '#']) then
    begin
      LEnd := I;
      Break;
    end;
  end;
  LAuth := Copy(LAuth, 1, LEnd - 1).ToLower;

  // 사용자 정보(user:pass@)는 오리진이 아니다
  LAt := LAuth.LastIndexOf('@');
  if (LAt >= 0) then
  begin
    LAuth := LAuth.Substring(LAt + 1);
  end;

  LPort := '';
  if LAuth.StartsWith('[') then
  begin
    var LClose := LAuth.IndexOf(']');
    if (LClose < 0) then
    begin
      LHost := LAuth;
    end
    else
    begin
      LHost := LAuth.Substring(0, LClose + 1);
      if (LAuth.Length > LClose + 2) and (LAuth.Chars[LClose + 1] = ':') then
      begin
        LPort := LAuth.Substring(LClose + 2);
      end;
    end;
  end
  else
  begin
    LColon := LAuth.LastIndexOf(':');
    if (LColon >= 0) then
    begin
      LHost := LAuth.Substring(0, LColon);
      LPort := LAuth.Substring(LColon + 1);
    end
    else
    begin
      LHost := LAuth;
    end;
  end;

  if (LPort = '') then
  begin
    if (LScheme = 'https') or (LScheme = 'wss') then
    begin
      LPort := '443';
    end
    else
    if (LScheme = 'http') or (LScheme = 'ws') then
    begin
      LPort := '80';
    end;
  end;

  Result := LScheme + '://' + LHost + ':' + LPort;
end;

class function THttpClient.UrlOrigin(const AUrl: string): string;
begin
  Result := _UrlOrigin(AUrl);
end;

// 다른 오리진으로 넘어갈 때 남겨도 되는 헤더 — 자격 증명이 실릴 수 없는 것만.
function _IsCrossOriginSafeHeader(const AName: string; const AKeepContentType: Boolean): Boolean;
begin
  Result := SameText(AName, 'Accept')
    or AName.StartsWith('Accept-', True)
    or SameText(AName, 'User-Agent')
    or (AKeepContentType and SameText(AName, HEADER_CONTENT_TYPE));
end;

procedure _StripCrossOriginHeaders(const AHeader: THttpHeader; const AKeepContentType: Boolean);
begin
  if (AHeader = nil) then
  begin
    Exit;
  end;

  for var I := AHeader.Count - 1 downto 0 do
  begin
    if not _IsCrossOriginSafeHeader(AHeader.Items[I].Name, AKeepContentType) then
    begin
      AHeader.Remove(I);
    end;
  end;
end;

function THttpClient._RedirectWrap(const ABaseUrl, AOrigMethod: string;
  const AHttpHeaders: THttpHeader;
  const AOrigBody: Pointer; const AOrigBodySize: NativeInt;
  const AResponseStream: TStream;
  const AInitProc: THttpRequestInitProc; const ARemaining: Integer;
  const AFinalCb: THttpResponseProc): THttpResponseProc;
begin
  // 추적 비활성 또는 횟수 소진 -> 원본 콜백 그대로
  if (not FFollowRedirects) or (ARemaining <= 0) then
  begin
    Result := AFinalCb;
    Exit;
  end;

  Result :=
    procedure(const AResp: IHttpClientResponse)
    var
      LLoc, LNewUrl: string;
      LBaseOrigin, LNewOrigin: string;
      LSafeHeaders: THttpHeader;
      LCleaned: Integer;
    begin
      // AResp 는 연결 실패 시 nil 가능(THttpResponseProc 계약) → 가드
      if (AResp <> nil) and _IsRedirectStatus(AResp.StatusCode) then
      begin
        LLoc := AResp.Header['Location'];
        if (LLoc <> '') then
        begin
          LNewUrl := _ResolveRedirectUrl(ABaseUrl, LLoc);

          // 사이클 감지: 자기 자신으로의 redirect 즉시 중단.
          if SameText(LNewUrl, ABaseUrl) then
          begin
            AFinalCb(AResp);
            Exit;
          end;

          // https 에서 http 로 내려가는 리다이렉트는 기본으로 따르지 않는다 — 3xx 를 그대로 돌려준다.
          if (_UrlScheme(ABaseUrl) = 'https') and (_UrlScheme(LNewUrl) = 'http')
            and not FAllowInsecureRedirect then
          begin
            AFinalCb(AResp);
            Exit;
          end;

          // 사용자 지정 스트림이면 이전(3xx) 본문을 비움
          if (AResponseStream <> nil) then
            AResponseStream.Size := 0;

          // RFC 7231/7538:
          //  - 301/302/303 → GET 변환(관행, 호환성).
          //  - 307/308 → 원 메서드/본문 보존(스펙 요구). AOrigMethod 빈 값이면 GET.
          var LNextMethod: string;
          var LNextBody: Pointer;
          var LNextBodySize: NativeInt;
          if ((AResp.StatusCode = 307) or (AResp.StatusCode = 308)) and (AOrigMethod <> '') then
          begin
            LNextMethod := AOrigMethod;
            LNextBody := AOrigBody;
            LNextBodySize := AOrigBodySize;
          end
          else
          begin
            LNextMethod := 'GET';
            LNextBody := nil;
            LNextBodySize := 0;
          end;

          // 다른 오리진(스킴·호스트·포트)으로 가면 안전한 헤더만 남긴다. 초기화 프로시저가 넣는 헤더와
          // 요청별 쿠키도 같은 규칙으로 빼도록 감싼다 — 다음 홉들에도 그대로 이어진다.
          var LNextInit := AInitProc;
          LBaseOrigin := _UrlOrigin(ABaseUrl);
          LNewOrigin := _UrlOrigin(LNewUrl);
          if (LBaseOrigin <> LNewOrigin) and not FKeepHeadersOnRedirect then
          begin
            var LKeepContentType := (LNextBody <> nil);
            LSafeHeaders := THttpHeader.Create;
            if (AHttpHeaders <> nil) then
            begin
              LSafeHeaders.Assign(AHttpHeaders);
            end;
            _StripCrossOriginHeaders(LSafeHeaders, LKeepContentType);

            LNextInit :=
              procedure(const ARequest: IHttpClientRequest)
              begin
                if Assigned(AInitProc) then
                begin
                  AInitProc(ARequest);
                end;

                var LReqObj := ARequest as THttpClientRequest;
                _StripCrossOriginHeaders(LReqObj.FHeader, LKeepContentType);
                LReqObj.FCookies.Clear;
              end;
          end
          else
          begin
            LSafeHeaders := AHttpHeaders;
          end;

          // LSafeHeaders 누수 해결: 새로 만든 임시 헤더는 chain 끝 final callback 호출 시
          // 해제. cleanup wrapper 가 AFinalCb 를 호출 후 LSafeHeaders 를 free.
          var LToFree := LSafeHeaders;
          var LOwnsHeaders := (LSafeHeaders <> AHttpHeaders);
          // 콜백이 두 번 이상 호출되면 더블 free → AV. 한 번만 정리되도록 atomic flag.
          // (미호출/한 번 호출 모두 안전. 한 번 호출 후 또 호출되면 정리 스킵.)
          // 주의: 플래그는 클로저가 캡처한 변수에 둔다 — 캡처 변수는 참조 카운트로 사는 프레임에 있어
          //   콜백이 살아 있는 한 사라지지 않는다. GetMem 한 칸을 첫 호출에서 FreeMem 하면
          //   두 번째 호출의 AtomicExchange 가 해제된 메모리에 쓴다(use-after-free).
          LCleaned := 0;
          var LCleanupCb: THttpResponseProc :=
            procedure(const AResp2: IHttpClientResponse)
            begin
              if (AtomicExchange(LCleaned, 1) <> 0) then
              begin
                AFinalCb(AResp2);   // 두 번째 호출은 정리 없이 통과(누수 < AV).
                Exit;
              end;
              try
                AFinalCb(AResp2);
              finally
                if LOwnsHeaders then LToFree.Free;
              end;
            end;
          _DoRequestCore(LNextMethod, LNewUrl, LSafeHeaders, LNextBody, LNextBodySize,
            AResponseStream, LNextInit,
            _RedirectWrap(LNewUrl, LNextMethod, LSafeHeaders, LNextBody, LNextBodySize,
              AResponseStream, LNextInit, ARemaining - 1, LCleanupCb));
          Exit;
        end;
      end;

      AFinalCb(AResp);
    end;
end;

procedure THttpClient.Prepare(const AProtocols: array of string);
var
  LProtocol: string;
begin
  _Lock;
  try
    for LProtocol in AProtocols do
      CreateHttpCli(LProtocol);
  finally
    _Unlock;
  end;
end;

procedure THttpClient.SetIdleout(const AValue: Integer);
begin
  SetIdleoutMs(_SecToMs(AValue));
end;

procedure THttpClient.SetIdleoutMs(const AValue: Integer);
begin
  FIdleoutMs := AValue;
  _Reschedule;
end;

procedure THttpClient.SetIoThreads(const AValue: Integer);
begin
  FIoThreads := AValue;
end;

procedure THttpClient.SetMaxConnsPerServer(const AValue: Integer);
begin
  FMaxConnsPerServer := AValue;
end;

procedure THttpClient.SetReUseConnection(const AValue: Boolean);
begin
  FReUseConnection := AValue;
end;

procedure THttpClient.SetTimeout(const AValue: Integer);
begin
  SetTimeoutMs(_SecToMs(AValue));
end;

procedure THttpClient.SetTimeoutMs(const AValue: Integer);
begin
  FTimeoutMs := AValue;
  _Reschedule;
end;

{ TServerDock }

procedure TServerDock.AddConnection(
  const AConnection: IHttpClientConnection);
begin
  _Lock;
  try
    FConnections.Add(AConnection);
  finally
    _Unlock;
  end;
end;

constructor TServerDock.Create(const AClientSocket: THttpClientSocket;
  const AProtocol, AHost: string; const APort: Word);
begin
  FClientSocket := AClientSocket;
  FProtocol := AProtocol;
  FHost := AHost;
  FPort := APort;

  FRequestQueue := TRequestQueue.Create;
  FConnections := TClientConnections.Create;

  FLock := TSafeObject.Create;
end;

destructor TServerDock.Destroy;
begin
  FreeAndNil(FRequestQueue);
  FreeAndNil(FConnections);

  inherited;
end;

procedure TServerDock.DoRequest(const AHttpConn: IHttpClientConnection;
  const ARequest: IHttpClientRequest);
var
  LConnectionObj: THttpClientConnection;
  LRequest: IHttpClientRequest;
  LRequestObj: THttpClientRequest;
begin
  LRequest := ARequest;
  LRequestObj := ARequest as THttpClientRequest;

  if (AHttpConn <> nil) then
  begin
    LConnectionObj := AHttpConn as THttpClientConnection;
    LConnectionObj.DoRequest(ARequest,
      procedure(const AResponse: IHttpClientResponse)
      begin
        try
          if Assigned(LRequestObj.FCallback) then
            LRequestObj.FCallback(AResponse);
        finally
          LRequest := nil;
          ProcNext;
        end;
      end);
  end else
  begin
    try
      if Assigned(LRequestObj.FCallback) then
        LRequestObj.FCallback(THttpClientResponse.Create(400, 'Connect failed'));
    finally
      LRequest := nil;
      ProcNext;
    end;
  end;
end;

procedure TServerDock.DoRequest(const ARequest: IHttpClientRequest);
var
  LRequest: IHttpClientRequest;
  LHttpConn: IHttpClientConnection;
  LServerDock: TServerDock;
begin
  LRequest := ARequest;
  LHttpConn := nil;

  // 유휴 연결을 우선 사용
  if FClientSocket.FReUseConnection then
    LHttpConn := GetIdleConnection;

  if (LHttpConn <> nil) then
  begin
    DoRequest(LHttpConn, LRequest);
    Exit;
  end;

  // 유휴 연결이 없고 연결 수가 제한을 초과하지 않음
  // 새 연결 생성
  if (FClientSocket.FMaxConnsPerServer <= 0)
    or (AtomicCmpExchange(FConnCount, 0, 0) < FClientSocket.FMaxConnsPerServer) then
  begin
    LServerDock := Self;

    // 프록시 경유면 TCP 접속 대상은 프록시(다이얼), 논리 대상(SNI/터널 타깃)은 FHost 그대로.
    // - 평문(http): 프록시에 절대 URI 로 요청
    // - HTTPS: 프록시에 평문 CONNECT 터널을 연 뒤 TLS 핸드셰이크(TriggerConnected 에서 처리)
    // 프록시 미설정이면 ADialHost='' 로 일반 직접 연결과 동일하게 동작
    var LDialHost := '';
    var LDialPort: Word := 0;
    if FClientSocket.FHttpClient.FProxy.Applies(FHost) then
    begin
      LDialHost := FClientSocket.FHttpClient.FProxy.Host;
      LDialPort := FClientSocket.FHttpClient.FProxy.Port;
    end;

    FClientSocket.ConnectVia(FHost, FPort, LDialHost, LDialPort,
      procedure(const AConnection: IConnection; const ASuccess: Boolean)
      var
        LHttpConn: IHttpClientConnection;
        LHttpConnObj: THttpClientConnection;
      begin
        // 연결 성공
        if ASuccess then
        begin
          // 연결에 성공한 후에야 연결 수를 증가시킴
          // 이렇게 하면 좋은 점은, 동시 요청을 최대한 빠르게 처리할 수 있다는 것
          //   요청할 서버를 사용할 수 없을 때, 여러 동시 요청이 빠르게 연결 실패함. 그렇지 않으면 동시 요청이 많을수록 뒤쪽 요청의 대기 시간이 길어지고
          //   요청이 점점 더 많이 쌓이게 됨
          // 나쁜 점은 동시 연결 수를 정확하게 제한할 수 없다는 것
          AtomicIncrement(FConnCount);

          LHttpConn := AConnection as IHttpClientConnection;
          LHttpConnObj := LHttpConn as THttpClientConnection;
          LHttpConnObj.FProtocol := FProtocol;
          LHttpConnObj.FHost := FHost;
          LHttpConnObj.FPort := FPort;
          LHttpConnObj.FServerDock := LServerDock;
          LServerDock.AddConnection(LHttpConn);
        end else
          LHttpConn := nil;

        DoRequest(LHttpConn, LRequest);
      end);

    Exit;
  end;

  // 유휴 연결이 없고 연결 수가 제한값에 도달함
  // 요청을 큐에 넣음
  PushRequest(LRequest);

  // 주의: 위 검사와 PushRequest 사이에 연결이 반납되면 그 반납의 ProcNext 는 빈 큐를 보고 끝난다 —
  //   방금 넣은 요청은 다음 반납·끊김까지 누구도 꺼내지 않는다(큐 대기 시간 초과까지 기다리다 408 로 끝난다).
  //   넣은 뒤 자리가 났는지 한 번 더 보고, 났으면 직접 꺼낸다.
  if _HasCapacity then
    ProcNext;
end;

function TServerDock._HasCapacity: Boolean;
begin
  if FClientSocket.FReUseConnection then
  begin
    _Lock;
    try
      for var LConn in FConnections do
      begin
        if (LConn as THttpClientConnection)._IsIdle then
        begin
          Exit(True);
        end;
      end;
    finally
      _Unlock;
    end;
  end;

  Result := (FClientSocket.FMaxConnsPerServer <= 0)
    or (AtomicCmpExchange(FConnCount, 0, 0) < FClientSocket.FMaxConnsPerServer);
end;

function TServerDock.GetConnsCount: Integer;
var
  LConn: IConnection;
begin
  _Lock;
  try
    Result := 0;

    for LConn in FConnections do
    begin
      if not LConn.IsClosed then
        Inc(Result);
    end;
  finally
    _Unlock;
  end;
end;

function TServerDock.GetIdleConnection: IHttpClientConnection;
var
  LConn: IConnection;
  LHttpConnObj: THttpClientConnection;
begin
  _Lock;
  try
    for LConn in FConnections do
    begin
      LHttpConnObj := LConn as THttpClientConnection;
      if LHttpConnObj._IsIdle then
      begin
        LHttpConnObj._BeginRequest;
        Exit(LConn as IHttpClientConnection);
      end;
    end;

    Result := nil;
  finally
    _Unlock;
  end;
end;

function TServerDock.PopRequest(out ARequest: IHttpClientRequest): Boolean;
begin
  _Lock;
  try
    if (FRequestQueue.Count <= 0) then Exit(False);

    ARequest := FRequestQueue.Items[0];
    FRequestQueue.Delete(0);
    Result := True;

    // 연결로 나가면 큐 대기 기한은 끝이다 — 힙에 남겨 두면 요청(과 그것이 붙잡는 연결)을 기한까지 살린다
    if Assigned(FClientSocket.FScheduler) then
    begin
      FClientSocket.FScheduler.RemoveRequest(ARequest as THttpClientRequest);
    end;
  finally
    _Unlock;
  end;
end;

procedure TServerDock.ProcNext;
var
  LRequest: IHttpClientRequest;
begin
  // 주의: 소멸 중이면 큐의 요청을 꺼내지 않는다. 꺼내면 StopLoop 의 CloseAll 이 연결을 닫을 때 반납(RemoveConnection
  //   → ProcNext)이 큐의 요청을 CloseAll 뒤에 생긴 새 연결에 싣고, 그 연결은 아무도 닫지 않아
  //   StopLoop 가 연결 수 0 을 영원히 기다린다(MaxConnsPerServer 가 찬 채 소멸하면 재현).
  //   남은 요청은 콜백 없이 dock 과 함께 해제된다.
  if FClientSocket.FClosing then
  begin
    Exit;
  end;

  if not PopRequest(LRequest) then Exit;

  DoRequest(LRequest);
end;

procedure TServerDock.PushRequest(const ARequest: IHttpClientRequest);
begin
  _Lock;
  try
    var LRequestObj := ARequest as THttpClientRequest;
    LRequestObj.FQueuedTick := _NowMs;
    FRequestQueue.Add(ARequest);

    // 주의: 큐에서 자리를 기다리는 요청도 시간 초과를 받는다. 연결의 시간 초과만 있으면
    //   MaxConnsPerServer 가 다 찬 채 응답하지 않는 서버 앞에서, 큐의 요청은 앞 요청들이 하나씩
    //   408 로 끝날 때마다 한 칸씩 전진해 Timeout 의 몇 배를 기다린다.
    if Assigned(FClientSocket.FScheduler) then
    begin
      FClientSocket.FScheduler.ArmRequest(LRequestObj, Self, _QueueDueMs(LRequestObj));
    end;
  finally
    _Unlock;
  end;
end;

function TServerDock._QueueDueMs(const ARequest: THttpClientRequest): Int64;
begin
  var LTimeout := FClientSocket.FHttpClient.FTimeoutMs;
  if (LTimeout > 0) then
  begin
    Result := ARequest.FQueuedTick + LTimeout;
  end
  else
  begin
    Result := NO_DEADLINE;
  end;
end;

function TServerDock.ExpireQueued(const ARequest: IHttpClientRequest; const ANowMs: Int64): Boolean;
begin
  Result := False;
  _Lock;
  try
    var LIndex := FRequestQueue.IndexOf(ARequest);
    if (LIndex < 0) then
    begin
      // 스케줄러가 꺼낸 뒤 연결로 나갔다(PopRequest)
      Exit;
    end;

    var LRequestObj := ARequest as THttpClientRequest;
    var LDue := _QueueDueMs(LRequestObj);
    if (LDue <= ANowMs) then
    begin
      FRequestQueue.Delete(LIndex);
      Result := True;
    end
    else
    begin
      // 설정이 바뀌어(Reschedule) 일찍 꺼냈거나 시간 초과를 껐다 — 새 기한으로 다시 건다.
      // dock 락 안에서 거는 것은 PopRequest 의 제거와 순서를 맞추기 위해서다
      if Assigned(FClientSocket.FScheduler) then
      begin
        FClientSocket.FScheduler.ArmRequest(LRequestObj, Self, LDue);
      end;
    end;
  finally
    _Unlock;
  end;
end;

procedure TServerDock.RemoveConnection(
  const AConnection: IHttpClientConnection);
begin
  AtomicDecrement(FConnCount);

  _Lock;
  try
    FConnections.Remove(AConnection);
  finally
    _Unlock;
  end;

  // 닫힌 연결로 인해 동시 연결 용량이 확보되었으므로, 대기 중인 요청 큐를
  // 처리하여 멈춰 있던 요청이 영원히 대기하지 않도록 함
  ProcNext;
end;

procedure TServerDock._Lock;
begin
  FLock.Enter;
end;

procedure TServerDock._Unlock;
begin
  FLock.Leave;
end;

{ THttpTimeoutScheduler }

constructor THttpTimeoutScheduler.Create;
begin
  FLock := TSafeObject.Create;
  FEvent := TEvent.Create(nil, False, False, '');
  FWaitTarget := -1;
  inherited Create(False);
end;

destructor THttpTimeoutScheduler.Destroy;
begin
  // TThread.Destroy 가 Terminate(→ TerminatedSet 이 깨움) 뒤 스레드를 기다린다. 이벤트는 그 뒤에 푼다
  inherited;
  FreeAndNil(FEvent);
end;

procedure THttpTimeoutScheduler.ArmConnection(const AConn: THttpClientConnection);
var
  LEntry: TEntry;
begin
  var LActive: Boolean;
  var LDue := AConn._DeadlineMs(LActive);
  var LSignal: Boolean;

  FLock.Enter;
  try
    // 주의: 닫힘 여부는 락 안에서 본다. Close 는 csClosed 를 먼저 세운 뒤 끊김 처리(RemoveConnection)로
    //   가므로, 락 안에서 닫히지 않았으면 제거가 아직 오지 않은 것이다 — 락 밖에서 보면 그 사이에
    //   제거가 지나가 닫힌 연결이 기한 없이 힙에 남을 수 있다.
    var LSlot := AConn.FDeadlineSlot;
    if AConn.IsClosed then
    begin
      LSignal := False;
    end
    else
    if (LSlot < 0) then
    begin
      // 주의: 레코드의 비관리 필드(객체 포인터)는 초기화되지 않는다 — _SetSlot 이 쓰레기 ConnObj 를 믿고 쓰지 않도록 비운다
      LEntry := Default(TEntry);
      LEntry.Due := LDue;
      LEntry.Conn := AConn;
      LEntry.ConnObj := AConn;
      _Insert(LEntry);
      LSignal := (LDue < FWaitTarget);
    end
    else
    if (LDue < FHeap[LSlot].Due) then
    begin
      _Decrease(LSlot, LDue);
      LSignal := (LDue < FWaitTarget);
    end
    else
    begin
      LSignal := False;
    end;
  finally
    FLock.Leave;
  end;

  if LSignal then
  begin
    FEvent.SetEvent;
  end;
end;

procedure THttpTimeoutScheduler.ArmRequest(const ARequest: THttpClientRequest;
  const ADock: TServerDock; const ADueMs: Int64);
var
  LEntry: TEntry;
begin
  var LSignal: Boolean;

  FLock.Enter;
  try
    var LSlot := ARequest.FDeadlineSlot;
    if (LSlot < 0) then
    begin
      LEntry := Default(TEntry);
      LEntry.Due := ADueMs;
      LEntry.Request := ARequest;
      LEntry.ReqObj := ARequest;
      LEntry.Dock := ADock;
      _Insert(LEntry);
      LSignal := (ADueMs < FWaitTarget);
    end
    else
    if (ADueMs < FHeap[LSlot].Due) then
    begin
      _Decrease(LSlot, ADueMs);
      LSignal := (ADueMs < FWaitTarget);
    end
    else
    begin
      LSignal := False;
    end;
  finally
    FLock.Leave;
  end;

  if LSignal then
  begin
    FEvent.SetEvent;
  end;
end;

procedure THttpTimeoutScheduler.Execute;
begin
  NameThreadForDebugging('SCHttpTimeoutScheduler');

  while not Terminated do
  begin
    var LBatch: TArray<TEntry> := nil;
    var LNow: Int64;
    var LTarget: Int64 := NO_DEADLINE;

    FLock.Enter;
    try
      LNow := _NowMs;
      var LTaken := 0;
      while (FCount > 0) and (FHeap[0].Due <= LNow) do
      begin
        if (LTaken = Length(LBatch)) then
        begin
          SetLength(LBatch, Max(8, LTaken * 2));
        end;

        LBatch[LTaken] := _RemoveAt(0);
        Inc(LTaken);
      end;

      SetLength(LBatch, LTaken);

      if (LTaken > 0) then
      begin
        FWaitTarget := -1;
      end
      else
      begin
        if (FCount > 0) then
        begin
          LTarget := FHeap[0].Due;
        end;

        // 이보다 이른 기한이 들어오면 Arm* 이 깨운다
        FWaitTarget := LTarget;
      end;
    finally
      FLock.Leave;
    end;

    if (Length(LBatch) > 0) then
    begin
      // 주의: 필드에 둔다 — 콜백이 클라이언트를 해제하면 소멸자의 Shutdown 이 소켓이 살아 있을 때 이것을
      //   놓는다. 지역변수로 두면 소켓이 해제된 뒤에야 연결의 마지막 참조가 풀려 소멸자가 해제된
      //   소켓(Owner)을 만진다.
      FBatch := LBatch;
      LBatch := nil;
      _Process(FBatch, LNow);
      FBatch := nil;
      Continue;
    end;

    var LWait: Cardinal := INFINITE;
    if (LTarget <> NO_DEADLINE) then
    begin
      // 하루를 넘는 기한은 잘라서 기다린다 — 깨어나 다시 재면 된다
      LWait := Cardinal(Min(LTarget - LNow, Int64(24 * 3600 * 1000)));
    end;

    FEvent.WaitFor(LWait);
    AtomicIncrement(FWakeCount);
  end;
end;

function THttpTimeoutScheduler.GetWakeCount: Int64;
begin
  Result := AtomicCmpExchange(FWakeCount, 0, 0);
end;

procedure THttpTimeoutScheduler.RemoveConnection(const AConn: THttpClientConnection);
var
  LEntry: TEntry;
begin
  // 꺼낸 항목(LEntry)은 락을 놓은 뒤 이 프로시저를 나가며 풀린다 — 마지막 참조면 소멸자가
  // 돌 수 있으므로 스케줄러 락 안에서 놓지 않는다
  FLock.Enter;
  try
    if (AConn.FDeadlineSlot >= 0) then
    begin
      LEntry := _RemoveAt(AConn.FDeadlineSlot);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure THttpTimeoutScheduler.RemoveRequest(const ARequest: THttpClientRequest);
var
  LEntry: TEntry;
begin
  FLock.Enter;
  try
    if (ARequest.FDeadlineSlot >= 0) then
    begin
      LEntry := _RemoveAt(ARequest.FDeadlineSlot);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure THttpTimeoutScheduler.Reschedule;
begin
  var LSignal: Boolean;

  FLock.Enter;
  try
    // 모두 「지금 만료」로 돌려 스레드가 새 설정으로 하나씩 다시 재게 한다. 값이 모두 같으니 힙 순서는 그대로다
    for var I := 0 to FCount - 1 do
    begin
      FHeap[I].Due := 0;
    end;

    LSignal := (FCount > 0);
  finally
    FLock.Leave;
  end;

  if LSignal then
  begin
    FEvent.SetEvent;
  end;
end;

procedure THttpTimeoutScheduler.Shutdown;
var
  LHeap: TArray<TEntry>;
  LBatch: TArray<TEntry>;
begin
  Terminate;

  if (TThread.CurrentThread.ThreadID <> ThreadID) then
  begin
    WaitFor;
  end
  else
  begin
    // 스레드 자신(콜백 안)이다 — 처리 중이던 묶음은 _Process 가 Terminated 를 보고 더는 읽지 않는다
    LBatch := FBatch;
    FBatch := nil;
  end;

  FLock.Enter;
  try
    for var I := 0 to FCount - 1 do
    begin
      _SetSlot(FHeap[I], -1);
    end;

    LHeap := FHeap;
    FHeap := nil;
    FCount := 0;
  finally
    FLock.Leave;
  end;

  // 붙잡고 있던 연결·요청은 락 밖에서 놓는다(RemoveConnection 주석)
  LHeap := nil;
  LBatch := nil;
end;

procedure THttpTimeoutScheduler.TerminatedSet;
begin
  inherited;
  FEvent.SetEvent;
end;

procedure THttpTimeoutScheduler._Decrease(const AIndex: Integer; const ADue: Int64);
begin
  FHeap[AIndex].Due := ADue;
  _SiftUp(AIndex);
end;

procedure THttpTimeoutScheduler._Insert(const AEntry: TEntry);
begin
  if (FCount = Length(FHeap)) then
  begin
    SetLength(FHeap, Max(16, FCount * 2));
  end;

  FHeap[FCount] := AEntry;
  _SetSlot(AEntry, FCount);
  Inc(FCount);
  _SiftUp(FCount - 1);
end;

function THttpTimeoutScheduler._Less(const A, B: Integer): Boolean;
begin
  Result := (FHeap[A].Due < FHeap[B].Due);
end;

procedure THttpTimeoutScheduler._Process(const ABatch: TArray<TEntry>; const ANowMs: Int64);
begin
  var LActions: TArray<TAction>;
  var LSeqs: TArray<Integer>;
  SetLength(LActions, Length(ABatch));
  SetLength(LSeqs, Length(ABatch));

  // 주의: 큐 요청을 연결보다 먼저 판정한다 — 연결의 시간 초과가 연결을 닫으면 반납(ProcNext)이 이미
  //   기한이 지난 큐 요청을 새 연결에 실어 Timeout 을 처음부터 다시 세게 한다.
  for var I := 0 to High(ABatch) do
  begin
    if Assigned(ABatch[I].ReqObj) and ABatch[I].Dock.ExpireQueued(ABatch[I].Request, ANowMs) then
    begin
      LActions[I] := taQueued;
    end;
  end;

  for var I := 0 to High(ABatch) do
  begin
    var LConn := ABatch[I].ConnObj;
    if not Assigned(LConn) or LConn.IsClosed then
    begin
      Continue;
    end;

    // 순번을 기한보다 먼저 뜬다 — 판정한 요청과 집행할 요청이 같은지 _ExpireRequest 가 이것으로 가른다
    LSeqs[I] := AtomicCmpExchange(LConn.FReqSeq, 0, 0);
    var LActive: Boolean;
    var LDue := LConn._DeadlineMs(LActive);
    if (LDue > ANowMs) then
    begin
      // 그 사이 송수신이 있어 기한이 늘었다(게으른 재검사) — 늘어난 기한으로 다시 건다
      ArmConnection(LConn);
    end
    else
    if LActive then
    begin
      LActions[I] := taTimeout;
    end
    else
    begin
      LActions[I] := taIdle;
    end;
  end;

  // 이 아래는 콜백·Close 를 부른다 — 모든 락 밖이다. 주의: 콜백이 클라이언트의 마지막 참조를 놓아
  // 소멸자가 이 스레드에서 돌았으면(Terminated) 클라이언트·소켓이 사라졌으므로 곧바로 물러난다.
  for var I := 0 to High(ABatch) do
  begin
    if (LActions[I] = taTimeout) then
    begin
      var LConn := ABatch[I].ConnObj;
      if not LConn._ExpireRequest(LSeqs[I]) then
      begin
        ArmConnection(LConn);
      end;

      if Terminated then
      begin
        Exit;
      end;
    end;
  end;

  // 유휴 연결: 수집 뒤에 GetIdleConnection 이 같은 연결을 체크아웃했을 수 있으므로, 체크아웃에 쓰는
  // 같은 dock 락 안에서 _IsIdleout 을 다시 보고 FPending 을 올려 「선점」한다 — 이후 _IsIdle 이
  // 거짓이 되어 누구도 체크아웃하지 못한다.
  // 주의: 닫기(Close)는 dock 락을 놓은 뒤에 한다. Close → TriggerDisconnected 는 연결 락을 잡고
  //   LogicDisconnected → dock 사전 락 → RemoveConnection → dock 락으로 간다(연결 → dock).
  //   dock 락을 쥔 채 닫으면 순서가 dock → 연결이 되어 다른 연결을 끊고 있는 IO 스레드와 교착한다.
  for var I := 0 to High(ABatch) do
  begin
    if (LActions[I] = taIdle) then
    begin
      var LConn := ABatch[I].ConnObj;
      var LClaimed := False;
      if Assigned(LConn.FServerDock) then
      begin
        LConn.FServerDock._Lock;
        try
          if LConn._IsIdleout then
          begin
            AtomicIncrement(LConn.FPending);
            LClaimed := True;
          end;
        finally
          LConn.FServerDock._Unlock;
        end;
      end
      else
      begin
        LClaimed := LConn._IsIdleout;
      end;

      if LClaimed then
      begin
        LConn.Close;
      end
      else
      begin
        ArmConnection(LConn);
      end;

      if Terminated then
      begin
        Exit;
      end;
    end;
  end;

  for var I := 0 to High(ABatch) do
  begin
    if (LActions[I] = taQueued) then
    begin
      var LCallback := ABatch[I].ReqObj.FCallback;
      if Assigned(LCallback) then
      try
        // 연결에 실린 요청의 시간 초과(_ExpireRequest)와 같은 408
        LCallback(THttpClientResponse.Create(408));
      except
        // 사용자 콜백의 예외는 스케줄러 스레드로 올리지 않는다(_ExpireRequest 와 같다)
        on E: Exception do
          TLog.Instance.Error(Format('HTTP 응답 콜백 예외(큐 대기 시간 초과): %s: %s',
            [E.ClassName, E.Message]), 'HTTP');
      end;

      if Terminated then
      begin
        Exit;
      end;
    end;
  end;
end;

function THttpTimeoutScheduler._RemoveAt(const AIndex: Integer): TEntry;
begin
  // 주의: 여기서 비우는 칸은 마지막 참조가 아니다 — 꺼낸 항목은 Result 가, 옮긴 항목은 새 칸이 붙잡는다.
  //   그래서 스케줄러 락 안에서 소멸자가 돌 일이 없다.
  Result := FHeap[AIndex];
  _SetSlot(Result, -1);
  Dec(FCount);

  if (AIndex < FCount) then
  begin
    FHeap[AIndex] := FHeap[FCount];
    _SetSlot(FHeap[AIndex], AIndex);
    FHeap[FCount] := Default(TEntry);
    _SiftDown(AIndex);
    _SiftUp(AIndex);
  end
  else
  begin
    FHeap[FCount] := Default(TEntry);
  end;
end;

procedure THttpTimeoutScheduler._SetSlot(const AEntry: TEntry; const ASlot: Integer);
begin
  if Assigned(AEntry.ConnObj) then
  begin
    AEntry.ConnObj.FDeadlineSlot := ASlot;
  end
  else
  begin
    AEntry.ReqObj.FDeadlineSlot := ASlot;
  end;
end;

procedure THttpTimeoutScheduler._SiftDown(AIndex: Integer);
begin
  while True do
  begin
    var LChild := AIndex * 2 + 1;
    if (LChild >= FCount) then
    begin
      Break;
    end;

    if (LChild + 1 < FCount) and _Less(LChild + 1, LChild) then
    begin
      Inc(LChild);
    end;

    if not _Less(LChild, AIndex) then
    begin
      Break;
    end;

    _Swap(LChild, AIndex);
    AIndex := LChild;
  end;
end;

procedure THttpTimeoutScheduler._SiftUp(AIndex: Integer);
begin
  while (AIndex > 0) do
  begin
    var LParent := (AIndex - 1) div 2;
    if not _Less(AIndex, LParent) then
    begin
      Break;
    end;

    _Swap(AIndex, LParent);
    AIndex := LParent;
  end;
end;

procedure THttpTimeoutScheduler._Swap(const A, B: Integer);
begin
  var LTemp := FHeap[A];
  FHeap[A] := FHeap[B];
  FHeap[B] := LTemp;
  _SetSlot(FHeap[A], A);
  _SetSlot(FHeap[B], B);
end;

end.
