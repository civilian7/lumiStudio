{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.HttpServer.Base;

{ 린(lean) HTTP 서버 코어 유닛. 라우팅/미들웨어/세션 없는 THttpServerBase 와
  HTTP 연결/요청/응답 기본형(IHttpServerCore 포함). REST/MCP/WebSocket 등 린
  파생은 이 유닛만 use 하면 되고, 라우팅/세션은 Net.HttpServer(풀)에 있다. }
{
  Linux에서는 zlib1g-dev 개발 패키지를 설치해야 합니다
  sudo apt-get install zlib1g-dev
}

interface

uses
  System.Classes,
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  System.ZLib,

  Net.SocketAPI,
  Net.Socket.Base,
  Net.Socket,
  Net.SslSocket.Base,
  Net.SslSocket,
  Net.Server,
  Net.HttpParams,
  Net.HttpUtils,
  Net.HttpCompress,
  Net.HttpParser,

  System.IOUtilsExt,
  System.Hash.Crypto,
  System.Hash.IO,
  System.RegExExt,
  System.SyncObjsExt,
  System.ArrayUtils,
  System.TimerQueue,
  System.DateUtilsExt;
const
  HTTP_SERVER_NAME = 'SCHttpServer/3.0';
  MIN_COMPRESS_SIZE = 512;

type
  /// <summary>상태 코드(StatusCode)를 함께 지니는 HTTP 처리 예외.</summary>
  EHttpStatusException = class(Exception)
  private
    FStatusCode: Integer;
  public
    constructor Create(const AMessage: string; AStatusCode: Integer = 400); reintroduce; virtual;
    /// <summary>포맷 문자열과 인자로 메시지를 만들고 상태 코드를 설정한다.</summary>
    constructor CreateFmt(const AMessage: string; const AArgs: array of const; AStatusCode: Integer = 400); reintroduce; virtual;

    /// <summary>예외에 대응하는 HTTP 상태 코드.</summary>
    property StatusCode: Integer read FStatusCode write FStatusCode;
  end;

  IHttpServerCore = interface;
  IHttpRequest = interface;
  IHttpResponse = interface;
  IHttpContext = interface;

  THttpServerBase = class;
  THttpRequest = class;
  THttpResponse = class;

  /// <summary>
  ///   응답 전송 직전 필터(미들웨어 후처리용). 헤더/상태 변경 가능.
  ///   메모리 본문(string/bytes) 전송 시 ABody 에 본문이 담기고, 스트림/파일/상태 전송 시 빈 배열.
  ///   True 를 반환하면 원래 전송을 중단(필터가 자체 응답을 보냄, 예: ETag 304).
  /// </summary>
  THttpBeforeSendFilter = reference to function(const ARequest: IHttpRequest;
    const AResponse: IHttpResponse; const ABody: TBytes): Boolean;

  /// <summary>
  ///   디스패치/미들웨어/핸들러가 의존하는 연결 인터페이스. 바이트 송신은 IHttpResponse 경유.
  /// </summary>
  IHttpContext = interface
  ['{6F2C0B41-8A3E-4D2B-93C7-2E5A9D71B4F0}']
    /// <summary>원격(피어) 주소를 돌려준다.</summary>
    function GetPeerAddr: string;
    /// <summary>원격(피어) 포트를 돌려준다.</summary>
    function GetPeerPort: Word;
    /// <summary>로컬 주소를 돌려준다.</summary>
    function GetLocalAddr: string;
    /// <summary>로컬 포트를 돌려준다.</summary>
    function GetLocalPort: Word;
    /// <summary>TLS 연결 여부를 돌려준다.</summary>
    function GetIsSsl: Boolean;
    /// <summary>연결 고유 ID를 돌려준다.</summary>
    function GetUID: UInt64;
    /// <summary>AName 에 해당하는 연결별 사용자 값을 돌려준다.</summary>
    function GetValue(const AName: string): string;
    /// <summary>AName 에 해당하는 연결별 사용자 값을 설정한다.</summary>
    procedure SetValue(const AName, AValue: string);
    /// <summary>연결에 결부된 사용자 아이디를 돌려준다.</summary>
    function GetUserID: string;
    /// <summary>연결에 결부된 사용자 아이디를 설정한다.</summary>
    procedure SetUserID(const AValue: string);
    /// <summary>연결을 끊는다.</summary>
    procedure Disconnect;
    /// <summary>요청 객체를 돌려준다.</summary>
    function GetRequest: IHttpRequest;
    /// <summary>응답 객체를 돌려준다.</summary>
    function GetResponse: IHttpResponse;
    /// <summary>린 코어 서버 인터페이스를 돌려준다.</summary>
    function GetServer: IHttpServerCore;

    /// <summary>원격(피어) 주소</summary>
    property PeerAddr: string read GetPeerAddr;
    /// <summary>원격(피어) 포트</summary>
    property PeerPort: Word read GetPeerPort;
    /// <summary>로컬 주소</summary>
    property LocalAddr: string read GetLocalAddr;
    /// <summary>로컬 포트</summary>
    property LocalPort: Word read GetLocalPort;
    /// <summary>TLS 연결 여부(커널 TLS 포함)</summary>
    property IsSsl: Boolean read GetIsSsl;
    /// <summary>연결 고유 ID</summary>
    property UID: UInt64 read GetUID;
    /// <summary>연결별 사용자 정의 값(미들웨어 상태 보관)</summary>
    property Values[const AName: string]: string read GetValue write SetValue;
    /// <summary>이 연결에 결부된 사용자 아이디</summary>
    property UserID: string read GetUserID write SetUserID;
    /// <summary>요청 객체</summary>
    property Request: IHttpRequest read GetRequest;
    /// <summary>응답 객체</summary>
    property Response: IHttpResponse read GetResponse;
    /// <summary>Server 객체(린 코어 인터페이스)</summary>
    property Server: IHttpServerCore read GetServer;
  end;

  /// <summary>
  ///   HTTP 연결 인터페이스
  /// </summary>
  IHttpConnection = interface(ISslConnection)
  ['{72E9AC44-958C-4C6F-8769-02EA5EC3E9A8}']
    /// <summary>요청 객체를 돌려준다.</summary>
    function GetRequest: IHttpRequest;
    /// <summary>응답 객체를 돌려준다.</summary>
    function GetResponse: IHttpResponse;
    /// <summary>서버 코어 인터페이스를 돌려준다.</summary>
    function GetServer: IHttpServerCore;

    /// <summary>
    ///   요청 객체
    /// </summary>
    property Request: IHttpRequest read GetRequest;

    /// <summary>
    ///   응답 객체
    /// </summary>
    property Response: IHttpResponse read GetResponse;

    /// <summary>
    ///   Server 객체(린 코어 인터페이스). 풀 서버 기능이 필요하면
    ///   IHttpServer 로 캐스팅해서 사용한다.
    /// </summary>
    property Server: IHttpServerCore read GetServer;
  end;

  /// <summary>
  ///   요청 본문 타입
  /// </summary>
  TBodyType = (btNone, btUrlEncoded, btMultiPart, btBinary);

  /// <summary>
  ///   HTTP 요청 인터페이스
  /// </summary>
  IHttpRequest = interface
  ['{B26B7E7B-6B24-4D86-AB58-EBC20722CFDD}']
    /// <summary>HTTP 연결 컨텍스트를 돌려준다.</summary>
    function GetConnection: IHttpContext;
    /// <summary>수신한 원본 요청 텍스트를 돌려준다.</summary>
    function GetRawRequestText: string;
    /// <summary>원본 경로+쿼리 문자열을 돌려준다(절대 URI 형식이면 경로 형식으로 바꾼 값).</summary>
    function GetRawPathAndParams: string;
    /// <summary>요청 메서드(GET·POST 등)를 돌려준다.</summary>
    function GetMethod: string;
    /// <summary>쿼리를 뺀 요청 경로를 돌려준다.</summary>
    function GetPath: string;
    /// <summary>쿼리를 포함한 요청 경로를 돌려준다.</summary>
    function GetPathAndParams: string;
    /// <summary>HTTP 버전 문자열(예: HTTP/1.1)을 돌려준다.</summary>
    function GetVersion: string;
    /// <summary>요청 헤더 컬렉션을 돌려준다.</summary>
    function GetHeader: THttpHeader;
    /// <summary>요청 쿠키 컬렉션을 돌려준다.</summary>
    function GetCookies: TRequestCookies;
    /// <summary>요청에 적용된 세션 객체를 돌려준다.</summary>
    function GetSession: ISession;
    /// <summary>요청별 사용자 정의 데이터를 돌려준다.</summary>
    function GetCustomData: IInterface;
    /// <summary>요청별 사용자 정의 데이터를 설정한다.</summary>
    procedure SetCustomData(const AValue: IInterface);
    /// <summary>경로 매개변수(:name 형식 라우트 값)를 돌려준다.</summary>
    function GetParams: THttpUrlParams;
    /// <summary>쿼리 문자열 매개변수를 돌려준다.</summary>
    function GetQuery: THttpUrlParams;
    /// <summary>본문 객체를 돌려준다. 실제 타입은 BodyType 에 따른다.</summary>
    function GetBody: TObject;
    /// <summary>본문 타입을 돌려준다.</summary>
    function GetBodyType: TBodyType;
    /// <summary>연결 유지(keep-alive) 여부를 돌려준다.</summary>
    function GetKeepAlive: Boolean;
    /// <summary>Accept 헤더 값을 돌려준다.</summary>
    function GetAccept: string;
    /// <summary>Accept-Encoding 헤더 값을 돌려준다.</summary>
    function GetAcceptEncoding: string;
    /// <summary>Accept-Language 헤더 값을 돌려준다.</summary>
    function GetAcceptLanguage: string;
    /// <summary>Referer 헤더 값을 돌려준다.</summary>
    function GetReferer: string;
    /// <summary>User-Agent 헤더 값을 돌려준다.</summary>
    function GetUserAgent: string;
    /// <summary>If-Modified-Since 헤더 값을 TDateTime 으로 돌려준다.</summary>
    function GetIfModifiedSince: TDateTime;
    /// <summary>If-None-Match 헤더 값을 돌려준다.</summary>
    function GetIfNoneMatch: string;
    /// <summary>Range 헤더 값을 돌려준다.</summary>
    function GetRange: string;
    /// <summary>If-Range 헤더 값을 돌려준다.</summary>
    function GetIfRange: string;
    /// <summary>Authorization 헤더 값을 돌려준다.</summary>
    function GetAuthorization: string;
    /// <summary>X-Forwarded-For 헤더 값을 돌려준다.</summary>
    function GetXForwardedFor: string;
    /// <summary>Content-Length 값을 돌려준다.</summary>
    function GetContentLength: Int64;
    /// <summary>Host 헤더의 호스트 이름을 돌려준다.</summary>
    function GetHostName: string;
    /// <summary>Host 헤더의 포트 번호를 돌려준다.</summary>
    function GetHostPort: Word;
    /// <summary>Content-Type 의 미디어 타입(매개변수 제외)을 돌려준다.</summary>
    function GetContentType: string;
    /// <summary>Content-Encoding 헤더 값을 돌려준다.</summary>
    function GetContentEncoding: string;
    /// <summary>Content-Type 의 boundary 매개변수(multipart 경계)를 돌려준다.</summary>
    function GetRequestBoundary: string;
    /// <summary>요청 줄 원문(메서드·경로·버전)을 돌려준다.</summary>
    function GetRequestCmdLine: string;
    /// <summary>Connection 헤더 원문을 돌려준다.</summary>
    function GetRequestConnection: string;
    /// <summary>Transfer-Encoding 헤더 값을 돌려준다.</summary>
    function GetTransferEncoding: string;
    /// <summary>본문이 chunked 전송인지 돌려준다.</summary>
    function GetIsChunked: Boolean;
    /// <summary>본문이 multipart/form-data 인지 돌려준다.</summary>
    function GetIsMultiPartFormData: Boolean;
    /// <summary>본문이 application/x-www-form-urlencoded 인지 돌려준다.</summary>
    function GetIsUrlEncodedFormData: Boolean;
    /// <summary>수신한 POST 데이터 크기(바이트)를 돌려준다.</summary>
    function GetPostDataSize: Int64;

    /// <summary>
    ///   데이터 초기화
    /// </summary>
    procedure Reset;

    /// <summary>
    ///   HTTP 연결 객체
    /// </summary>
    property Connection: IHttpContext read GetConnection;

    /// <summary>
    ///   원본 요청 데이터
    /// </summary>
    property RawRequestText: string read GetRawRequestText;

    /// <summary>
    ///   원본 요청 경로 및 매개변수
    /// </summary>
    property RawPathAndParams: string read GetRawPathAndParams;

    /// <summary>
    ///   요청 메서드
    ///   <list type="bullet">
    ///     <item>
    ///       GET
    ///     </item>
    ///     <item>
    ///       POST
    ///     </item>
    ///     <item>
    ///       PUT
    ///     </item>
    ///     <item>
    ///       DELETE
    ///     </item>
    ///     <item>
    ///       HEAD
    ///     </item>
    ///     <item>
    ///       OPTIONS
    ///     </item>
    ///     <item>
    ///       TRACE
    ///     </item>
    ///     <item>
    ///       CONNECT
    ///     </item>
    ///     <item>
    ///       PATCH
    ///     </item>
    ///     <item>
    ///       COPY
    ///     </item>
    ///     <item>
    ///       LINK
    ///     </item>
    ///     <item>
    ///       UNLINK
    ///     </item>
    ///     <item>
    ///       PURGE
    ///     </item>
    ///     <item>
    ///       LOCK
    ///     </item>
    ///     <item>
    ///       UNLOCK
    ///     </item>
    ///     <item>
    ///       PROPFIND
    ///     </item>
    ///   </list>
    /// </summary>
    property Method: string read GetMethod;

    /// <summary>
    ///   <para>
    ///     요청 경로, 매개변수 부분은 포함하지 않음
    ///   </para>
    ///   <para>
    ///     예: /api/callapi1
    ///   </para>
    /// </summary>
    property Path: string read GetPath;

    /// <summary>
    ///   <para>
    ///     요청 경로 및 매개변수
    ///   </para>
    ///   <para>
    ///     예: /api/callapi1?aaa=111&bbb=222
    ///   </para>
    /// </summary>
    property PathAndParams: string read GetPathAndParams;

    /// <summary>
    ///   요청 버전:
    ///   <list type="bullet">
    ///     <item>
    ///       HTTP/1.0
    ///     </item>
    ///     <item>
    ///       HTTP/1.1
    ///     </item>
    ///   </list>
    /// </summary>
    property Version: string read GetVersion;

    /// <summary>
    ///   HTTP 요청 헤더
    /// </summary>
    property Header: THttpHeader read GetHeader;

    /// <summary>
    ///   클라이언트가 전달한 Cookies
    /// </summary>
    property Cookies: TRequestCookies read GetCookies;

    /// <summary>
    ///   Session 객체
    /// </summary>
    /// <remarks>
    ///   <para>
    ///     Server에서 Session 지원을 활성화한 경우에만 이 속성이 유효하며, 그렇지 않으면 이 속성은 nil입니다
    ///   </para>
    ///   <para>
    ///     Server의 Session 지원을 활성화하려면 Server.SessionIDCookieName을 비어 있지 않게 설정하기만 하면 됩니다
    ///   </para>
    /// </remarks>
    property Session: ISession read GetSession;

    /// <summary>요청별 사용자 정의 데이터(미들웨어→핸들러 컨텍스트 전달용. 예: 인증 주체).
    ///   요청마다 초기화되며 keep-alive 연결에서도 요청 간 공유되지 않는다.</summary>
    property CustomData: IInterface read GetCustomData write SetCustomData;

    /// <summary>
    ///   <para>
    ///     요청 경로에 정의된 매개변수
    ///   </para>
    ///   <para>
    ///     예를 들어 Get('/echo/:text', cb)를 정의하고 /echo/hello 라는 요청이 들어오면 Params
    ///     에는 이름이 'text'이고 값이 'hello'인 매개변수가 들어 있게 됩니다
    ///   </para>
    /// </summary>
    property Params: THttpUrlParams read GetParams;

    /// <summary>
    ///   요청 경로 뒤의 ?key1=value1&amp;key2=value2 형태의 매개변수
    /// </summary>
    property Query: THttpUrlParams read GetQuery;

    /// <summary>
    ///   Body 데이터, BodyType을 확인하면 데이터 타입을 알 수 있습니다:
    ///   <list type="bullet">
    ///     <item>
    ///       btNone(nil)
    ///     </item>
    ///     <item>
    ///       btUrlEncoded(THttpUrlParams)
    ///     </item>
    ///     <item>
    ///       btMultiPart(THttpMultiPartFormData)
    ///     </item>
    ///     <item>
    ///       btBinary(TMemoryStream)
    ///     </item>
    ///   </list>
    /// </summary>
    property Body: TObject read GetBody;

    /// <summary>
    ///   Body의 타입,
    ///   <list type="bullet">
    ///     <item>
    ///       btNone(nil)
    ///     </item>
    ///     <item>
    ///       btUrlEncoded(THttpUrlParams)
    ///     </item>
    ///     <item>
    ///       btMultiPart(THttpMultiPartFormData)
    ///     </item>
    ///     <item>
    ///       btBinary(TMemoryStream)
    ///     </item>
    ///   </list>
    /// </summary>
    property BodyType: TBodyType read GetBodyType;

    /// <summary>
    ///   KeepAlive 플래그
    /// </summary>
    property KeepAlive: Boolean read GetKeepAlive;

    /// <summary>
    ///   클라이언트가 수신할 수 있는 데이터 종류
    /// </summary>
    /// <remarks>
    ///   image/webp,image/*,*/*;q=0.8
    /// </remarks>
    property Accept: string read GetAccept;

    /// <summary>
    ///   클라이언트가 수신할 수 있는 인코딩
    /// </summary>
    /// <remarks>
    ///   gzip, deflate, sdch
    /// </remarks>
    property AcceptEncoding: string read GetAcceptEncoding;

    /// <summary>
    ///   클라이언트가 수신할 수 있는 언어
    /// </summary>
    /// <remarks>
    ///   zh-CN,zh;q=0.8
    /// </remarks>
    property AcceptLanguage: string read GetAcceptLanguage;

    /// <summary>
    ///   참조 주소, 이 요청이 어느 페이지에서 발생했는지 나타냅니다
    /// </summary>
    property Referer: string read GetReferer;

    /// <summary>
    ///   User-Agent (사용자 에이전트)
    /// </summary>
    /// <example>
    ///   Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36 (KHTML, like
    ///   Gecko) Chrome/50.0.2661.102 Safari/537.36
    /// </example>
    property UserAgent: string read GetUserAgent;

    /// <summary>
    ///   요청 콘텐츠의 브라우저 측 캐시 시간
    /// </summary>
    property IfModifiedSince: TDateTime read GetIfModifiedSince;

    /// <summary>
    ///   요청 콘텐츠의 브라우저 측 표식
    /// </summary>
    property IfNoneMatch: string read GetIfNoneMatch;

    /// <summary>
    ///   요청 분할(chunked) 전송
    /// </summary>
    property Range: string read GetRange;

    /// <summary>
    ///   요청 분할 전송 시 서버로 전달되는 표식으로, 서버가 데이터 변경 여부를 비교하는 데 사용됩니다
    /// </summary>
    property IfRange: string read GetIfRange;

    /// <summary>
    ///   간단 인증 정보
    /// </summary>
    property Authorization: string read GetAuthorization;

    /// <summary>
    ///   HTTP 프록시나 로드 밸런서를 통해 웹 서버에 연결한 클라이언트의 가장 원본 IP 주소를 담는 HTTP 요청 헤더 필드
    /// </summary>
    property XForwardedFor: string read GetXForwardedFor;

    /// <summary>
    ///   요청 데이터 길이
    /// </summary>
    property ContentLength: Int64 read GetContentLength;

    /// <summary>
    ///   요청 호스트명(도메인, IP)
    /// </summary>
    property HostName: string read GetHostName;

    /// <summary>
    ///   요청 호스트 포트
    /// </summary>
    property HostPort: Word read GetHostPort;

    /// <summary>
    ///   콘텐츠 타입
    /// </summary>
    property ContentType: string read GetContentType;

    /// <summary>
    ///   요청 명령행(즉 HTTP 요청의 첫 번째 줄)
    /// </summary>
    property RequestCmdLine: string read GetRequestCmdLine;

    /// <summary>
    ///   요청 경계 구분자(boundary)
    /// </summary>
    property RequestBoundary: string read GetRequestBoundary;

    /// <summary>
    ///   전송 인코딩
    /// </summary>
    property TransferEncoding: string read GetTransferEncoding;

    /// <summary>
    ///   콘텐츠 인코딩
    /// </summary>
    property ContentEncoding: string read GetContentEncoding;

    /// <summary>
    ///   연결 방식
    /// </summary>
    property RequestConnection: string read GetRequestConnection;

    /// <summary>
    ///   요청 데이터가 청크(chunked) 인코딩을 사용하는지 여부
    /// </summary>
    property IsChunked: Boolean read GetIsChunked;

    /// <summary>
    ///   요청 데이터가 multipart/form-data 방식으로 제출되었는지 여부
    /// </summary>
    property IsMultiPartFormData: Boolean read GetIsMultiPartFormData;

    /// <summary>
    ///   요청 데이터가 application/x-www-form-urlencoded 방식으로 제출되었는지 여부
    /// </summary>
    property IsUrlEncodedFormData: Boolean read GetIsUrlEncodedFormData;

    /// <summary>
    ///   요청 데이터 크기
    /// </summary>
    property PostDataSize: Int64 read GetPostDataSize;

    // (at the end: the methods before keep their places)
    function GetRawBody: TBytes;
    /// <summary>
    ///   The body as it came, before it was read as a form (btUrlEncoded: Body is then the fields). Empty for the
    ///   other kinds: their Body is the bytes (btBinary) or the parts (btMultiPart).
    /// </summary>
    /// <remarks>
    ///   A client that posts a JSON text without saying so (curl -d, Python's urllib) sends it as a form: what wants
    ///   the text reads it here (THttpMiddleware.GetBodyString does).
    /// </remarks>
    property RawBody: TBytes read GetRawBody;
  end;

  // THttpChunkDataFunc 는 Net.HttpUtils 로 이전됨

  /// <summary>
  ///   Server-Sent Events 스트림 핸들. OpenSSE 로 생성하며, 라우트 핸들러가 끝난 뒤에도
  ///   이벤트를 임의 시점에 push 할 수 있다(연결을 유지). 더 이상 쓰지 않으면 Close.
  /// </summary>
  IHttpSSE = interface
  ['{2A1B7C44-9E3D-4C28-9B71-7F1E2D6A53C0}']
    /// <summary>event + data 이벤트 전송</summary>
    procedure SendEvent(const AEvent, AData: string);
    /// <summary>data 만 있는 이벤트 전송</summary>
    procedure SendData(const AData: string);
    /// <summary>주석(: ...) 전송. keep-alive ping 용도로도 사용</summary>
    procedure Comment(const AText: string);
    /// <summary>스트림 종료(연결 닫음)</summary>
    procedure Close;
    /// <summary>스트림이 열려 있고 연결이 살아 있는지 돌려준다.</summary>
    function Active: Boolean;
    /// <summary>
    ///   스트림이 끝날 때(Close 또는 연결 끊김) 한 번 부를 콜백을 건다. 이미 끝났으면 곧바로 부른다.
    ///   nil 을 주면 걸어 둔 콜백을 푼다.
    /// </summary>
    /// <remarks>
    ///   주의: 연결이 끊길 때는 IO 스레드의 끊김 처리 안에서 불린다 — 오래 걸리는 일·이 스트림에 쓰기를 하지 않는다.
    ///   주의: 콜백이 이 스트림을 붙잡으면 순환 참조다 — 스트림은 포인터로만 가리킨다. 콜백 주인이 먼저
    ///   사라지면 nil 로 풀어야 한다.
    /// </remarks>
    procedure SetOnClose(const ACallback: TProc);
  end;

  /// <summary>
  ///   HTTP 응답 인터페이스
  /// </summary>
  IHttpResponse = interface
  ['{5E15C20F-E221-4B10-90FC-222173A6F3E8}']
    /// <summary>HTTP 연결 컨텍스트를 돌려준다.</summary>
    function GetConnection: IHttpContext;
    /// <summary>요청 객체를 돌려준다.</summary>
    function GetRequest: IHttpRequest;
    /// <summary>상태 코드를 돌려준다.</summary>
    function GetStatusCode: Integer;
    /// <summary>상태 문구(reason)를 돌려준다.</summary>
    function GetStatusText: string;
    /// <summary>Content-Type 값을 돌려준다.</summary>
    function GetContentType: string;
    /// <summary>Location 헤더 값을 돌려준다.</summary>
    function GetLocation: string;
    /// <summary>응답 헤더 컬렉션을 돌려준다.</summary>
    function GetHeader: THttpHeader;
    /// <summary>응답 쿠키 컬렉션을 돌려준다.</summary>
    function GetCookies: TResponseCookies;
    /// <summary>응답 전송이 이미 시작되었는지 돌려준다.</summary>
    function GetSent: Boolean;
    /// <summary>Content-Type 값을 설정한다.</summary>
    procedure SetContentType(const Value: string);
    /// <summary>Location 헤더 값을 설정한다.</summary>
    procedure SetLocation(const Value: string);
    /// <summary>상태 코드를 설정한다.</summary>
    procedure SetStatusCode(Value: Integer);
    /// <summary>상태 문구(reason)를 설정한다.</summary>
    procedure SetStatusText(const Value: string);

    /// <summary>
    ///   데이터 초기화
    /// </summary>
    procedure Reset;

    /// <summary>
    ///   응답 전송 직전에 호출될 필터를 등록합니다(미들웨어 후처리: ETag/응답시간/로깅 등).
    ///   등록 순서대로 1회 실행되며, 필터가 True 를 반환하면 원 전송을 중단합니다.
    /// </summary>
    procedure AddBeforeSend(const AFilter: THttpBeforeSendFilter);

    /// <summary>
    ///   타입 없는 데이터를 전송합니다
    /// </summary>
    /// <param name="ABody">
    ///   타입 없는 데이터
    /// </param>
    /// <param name="ACount">
    ///   데이터 크기
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    procedure Send(const ABody; const ACount: NativeInt; const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   바이트 데이터를 전송합니다
    /// </summary>
    /// <param name="ABody">
    ///   바이트 데이터
    /// </param>
    /// <param name="AOffset">
    ///   오프셋
    /// </param>
    /// <param name="ACount">
    ///   데이터 크기
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    procedure Send(const ABody: TBytes; const AOffset, ACount: NativeInt; const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   바이트 데이터를 전송합니다
    /// </summary>
    /// <param name="ABody">
    ///   바이트 데이터
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    procedure Send(const ABody: TBytes; const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   스트림 데이터를 전송합니다
    /// </summary>
    /// <param name="ABody">
    ///   스트림 데이터
    /// </param>
    /// <param name="AOffset">
    ///   오프셋
    /// </param>
    /// <param name="ACount">
    ///   데이터 크기
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    /// <remarks>
    ///   전송 과정 동안 스트림 객체의 유효성을 보장해야 하며, 스트림 객체의 해제는 콜백 함수 안에서 수행할 수 있습니다
    /// </remarks>
    procedure Send(const ABody: TStream; const AOffset, ACount: Int64; const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   스트림 데이터를 전송합니다
    /// </summary>
    /// <param name="ABody">
    ///   스트림 데이터
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    /// <remarks>
    ///   전송 과정 동안 스트림 객체의 유효성을 보장해야 하며, 스트림 객체의 해제는 콜백 함수 안에서 수행할 수 있습니다
    /// </remarks>
    procedure Send(const ABody: TStream; const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   문자열 데이터를 전송합니다
    /// </summary>
    /// <param name="ABody">
    ///   문자열 데이터
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    procedure Send(const ABody: string; const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   Json 문자열 데이터를 전송합니다
    /// </summary>
    /// <param name="AJson">
    ///   Json 문자열 데이터
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    procedure Json(const AJson: string; const ACallback: TConnectionCallback = nil);

    /// <summary>
    ///   파일 내용을 전송합니다
    /// </summary>
    /// <param name="AFileName">
    ///   파일명
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    procedure SendFile(const AFileName: string; const ACallback: TConnectionCallback = nil);

    /// <summary>
    ///   파일을 다운로드 형식으로 전송합니다
    /// </summary>
    /// <param name="AFileName">
    ///   파일명
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    procedure Download(const AFileName: string; const ACallback: TConnectionCallback = nil);

    /// <summary>
    ///   상태 코드를 전송합니다
    /// </summary>
    /// <param name="AStatusCode">
    ///   상태 코드
    /// </param>
    /// <param name="ADescription">
    ///   설명 정보(body)
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    /// <remarks>
    ///   설명 정보가 곧 body 데이터이며, 비어 있게 설정하면 body도 비게 됩니다
    /// </remarks>
    procedure SendStatus(const AStatusCode: Integer; const ADescription: string; const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   상태 코드를 전송합니다
    /// </summary>
    /// <param name="AStatusCode">
    ///   상태 코드
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    /// <remarks>
    ///   이 메서드는 상태 코드에 따라 기본 body 데이터를 생성합니다
    /// </remarks>
    procedure SendStatus(const AStatusCode: Integer; const ACallback: TConnectionCallback = nil); overload;

    /// <summary>
    ///   Server-Sent Events 스트림을 시작한다. text/event-stream 헤더를 전송하고
    ///   연결을 유지하며, 반환된 핸들로 이후 이벤트를 push 한다. 라우트 핸들러에서
    ///   호출 후 AHandled:=True 로 두면 된다.
    /// </summary>
    function OpenSSE: IHttpSSE;

    /// <summary>
    ///   리다이렉트 Url 명령을 전송합니다
    /// </summary>
    /// <param name="AUrl">
    ///   새 Url
    /// </param>
    /// <param name="ACallback">
    ///   콜백 함수
    /// </param>
    procedure Redirect(const AUrl: string; const ACallback: TConnectionCallback = nil);

    /// <summary>
    ///   Content-Disposition을 설정하여, 클라이언트가 수신한 데이터를 파일 다운로드로 처리하도록 합니다
    /// </summary>
    /// <param name="AFileName">
    ///   파일명
    /// </param>
    procedure Attachment(const AFileName: string);

    /// <summary>
    ///   HTTP 연결 객체
    /// </summary>
    property Connection: IHttpContext read GetConnection;

    /// <summary>
    ///   요청 객체
    /// </summary>
    property Request: IHttpRequest read GetRequest;

    /// <summary>
    ///   상태 코드
    /// </summary>
    property StatusCode: Integer read GetStatusCode write SetStatusCode;

    /// <summary>
    ///   상태 텍스트
    /// </summary>
    property StatusText: string read GetStatusText write SetStatusText;

    /// <summary>
    ///   콘텐츠 타입
    /// </summary>
    property ContentType: string read GetContentType write SetContentType;

    /// <summary>
    ///   리다이렉트 Url
    /// </summary>
    property Location: string read GetLocation write SetLocation;

    /// <summary>
    ///   HTTP 응답 헤더
    /// </summary>
    property Header: THttpHeader read GetHeader;

    /// <summary>
    ///   Cookies 설정
    /// </summary>
    property Cookies: TResponseCookies read GetCookies;

    /// <summary>
    ///   데이터를 이미 전송했는지 여부
    /// </summary>
    property Sent: Boolean read GetSent;
  end;


  THttpConnEvent = procedure(const Sender: TObject; const AConnection: IHttpConnection) of object;
  THttpRequestEvent = procedure(const Sender: TObject; const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean) of object;
  THttpRequestExceptionEvent = procedure(const Sender: TObject; const ARequest: IHttpRequest; const AResponse: IHttpResponse; const AException: Exception) of object;
  THttpDataEvent = procedure(const Sender: TObject; const AClient: IHttpConnection; const ABuf: Pointer; const ALen: Integer) of object;

  THttpBeforeRequestEvent = THttpConnEvent;
  THttpAfterRequestEvent = procedure(const Sender: TObject; const AConnection: IHttpConnection; const ASuccess: Boolean) of object;

  /// <summary>
  ///   <para>
  ///     크로스 플랫폼 HTTP 서버 인터페이스
  ///   </para>
  ///   <para>
  ///     라우터 정의 방식:
  ///   </para>
  ///   <para>
  ///     Route(AMehod, APath, ARouter)
  ///   </para>
  ///   <para>
  ///     Get(APath, ARouter)
  ///   </para>
  ///   <para>
  ///     Put(APath, ARouter)
  ///   </para>
  ///   <para>
  ///     Post(APath, ARouter)
  ///   </para>
  ///   <para>
  ///     Delete(APath, ARouter)
  ///   </para>
  ///   <para>
  ///     All(APath, ARouter)
  ///   </para>
  ///   <para>
  ///     이때 AMehod와 APath는 모두 정규식을 지원하며, ARouter는 객체 메서드일 수도 있고 익명 함수일 수도 있습니다
  ///   </para>
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     여기서는 다소 간략하게 처리하여, HTTP와 HTTPS를 두 개의 서로 다른 인터페이스로 분리해 구현하지 않았습니다. 컴파일 스위치를 통해 HTTP를 사용할지 HTTPS를 사용할지 선택해야 합니다
  ///   </para>
  ///   <para>
  ///     인터페이스 참조 카운트를 통해 연결의 유효성을 보장하므로, 라우터 함수 안에서 스레드 풀을 호출하여 비즈니스 로직을 처리하더라도 처리 과정 중에 연결 객체가 해제될 걱정을 하지 않아도 됩니다
  ///   </para>
  ///   <para>
  ///     각 요청의 응답 흐름은 대략 다음과 같습니다:
  ///   </para>
  ///   <list type="number">
  ///     <item>
  ///       매칭되는 미들웨어를 실행합니다;
  ///     </item>
  ///     <item>
  ///       매칭되는 라우터를 실행합니다
  ///     </item>
  ///   </list>
  /// </remarks>
  /// <example>
  ///   <code lang="Delphi">// 스레드 풀에서 비즈니스 로직 처리
  /// FHttpServer.Route('GET', '/runtask/:name',
  ///   procedure(ARequest: IHttpRequest; AResponse: IHttpResponse)
  ///   begin
  ///     System.Threading.TTask.Run(
  ///       procedure
  ///       begin
  ///         CallTask(ARequest.Params['name']);
  ///       end);
  ///   end);
  /// // 정규식
  /// FHttpServer.Route('GET', '/query/:count(\d+)',
  ///   procedure(ARequest: IHttpRequest; AResponse: IHttpResponse)
  ///   begin
  ///     System.Threading.TTask.Run(
  ///       procedure
  ///       begin
  ///         CallQuery(ARequest.Params['count'].ToInteger);
  ///       end);
  ///   end);</code>
  /// </example>
  // 린 HTTP 서버 코어 인터페이스(인터페이스 분리). 라우팅/세션 없이
  // 바디 한도/압축/스토리지/요청 이벤트만 노출한다. WebSocket 등 린 파생이
  // 라우팅을 끌고 오지 않고 이 인터페이스만 구현/노출할 수 있다.
  /// <summary>린 HTTP 서버 코어 인터페이스. 라우팅·세션 없이 바디 한도·압축·스토리지·요청 이벤트만 노출한다.</summary>
  IHttpServerCore = interface(IInterface)
  ['{0F3B0C0E-2C2A-4E0B-9C2E-7B7E1A2D4F10}']
    /// <summary>요청을 기다리기만 하는 연결을 닫는다. 요청을 받는 중이거나 처리·응답 중인 연결은 둔다.</summary>
    /// <remarks>
    ///   서버를 교대할 때 keep-alive 연결을 비우는 데 쓴다. 어느 스레드에서나 부를 수 있고 기다리지 않는다.
    ///   주의: 접속한 지 1초가 안 됐고 요청을 한 번도 보내지 않은 연결은 남긴다 — 첫 요청이 오는 길일 수 있다.
    ///   모두 비우려면 연결이 없어질 때까지 되풀이해 부른다. WebSocket·SSE 연결은 대상이 아니다.
    /// </remarks>
    procedure CloseIdleConnections;
    /// <summary>저장 디렉터리를 돌려준다.</summary>
    function GetStoragePath: string;
    /// <summary>임시 파일 자동 삭제 설정을 돌려준다.</summary>
    function GetAutoDeleteFiles: Boolean;
    /// <summary>최대 요청 헤더 크기를 돌려준다.</summary>
    function GetMaxHeaderSize: Int64;
    /// <summary>최대 POST 데이터 크기를 돌려준다.</summary>
    function GetMaxPostDataSize: Int64;
    /// <summary>응답 압축 사용 여부를 돌려준다.</summary>
    function GetCompressible: Boolean;
    /// <summary>압축을 적용할 최소 데이터 크기를 돌려준다.</summary>
    function GetMinCompressSize: Int64;
    /// <summary>요청 수신 시작 이벤트 핸들러를 돌려준다.</summary>
    function GetOnRequestBegin: THttpBeforeRequestEvent;
    /// <summary>요청 처리 이벤트 핸들러를 돌려준다.</summary>
    function GetOnRequest: THttpRequestEvent;
    /// <summary>요청 처리 종료 이벤트 핸들러를 돌려준다.</summary>
    function GetOnRequestEnd: THttpAfterRequestEvent;
    /// <summary>요청 처리 중 예외 이벤트 핸들러를 돌려준다.</summary>
    function GetOnRequestException: THttpRequestExceptionEvent;
    /// <summary>저장 디렉터리를 설정한다.</summary>
    procedure SetStoragePath(const Value: string);
    /// <summary>임시 파일 자동 삭제 설정을 지정한다.</summary>
    procedure SetAutoDeleteFiles(const Value: Boolean);
    /// <summary>최대 요청 헤더 크기를 설정한다.</summary>
    procedure SetMaxHeaderSize(const Value: Int64);
    /// <summary>최대 POST 데이터 크기를 설정한다.</summary>
    procedure SetMaxPostDataSize(const Value: Int64);
    /// <summary>응답 압축 사용 여부를 설정한다.</summary>
    procedure SetCompressible(const Value: Boolean);
    /// <summary>압축을 적용할 최소 데이터 크기를 설정한다.</summary>
    procedure SetMinCompressSize(const Value: Int64);
    /// <summary>요청 수신 시작 이벤트 핸들러를 설정한다.</summary>
    procedure SetOnRequestBegin(const Value: THttpBeforeRequestEvent);
    /// <summary>요청 처리 이벤트 핸들러를 설정한다.</summary>
    procedure SetOnRequest(const Value: THttpRequestEvent);
    /// <summary>요청 처리 종료 이벤트 핸들러를 설정한다.</summary>
    procedure SetOnRequestEnd(const Value: THttpAfterRequestEvent);
    /// <summary>요청 처리 중 예외 이벤트 핸들러를 설정한다.</summary>
    procedure SetOnRequestException(const Value: THttpRequestExceptionEvent);

    /// <summary>요청 처리 결과를 임시 저장하는 디렉터리</summary>
    property StoragePath: string read GetStoragePath write SetStoragePath;
    /// <summary>요청 처리 완료 후 업로드된 임시 파일을 자동 삭제할지 여부</summary>
    property AutoDeleteFiles: Boolean read GetAutoDeleteFiles write SetAutoDeleteFiles;
    /// <summary>허용하는 최대 요청 헤더 크기</summary>
    property MaxHeaderSize: Int64 read GetMaxHeaderSize write SetMaxHeaderSize;
    /// <summary>허용하는 최대 POST 데이터 크기</summary>
    property MaxPostDataSize: Int64 read GetMaxPostDataSize write SetMaxPostDataSize;
    /// <summary>응답 데이터 압축 사용 여부</summary>
    property Compressible: Boolean read GetCompressible write SetCompressible;
    /// <summary>압축을 적용할 최소 데이터 크기</summary>
    property MinCompressSize: Int64 read GetMinCompressSize write SetMinCompressSize;

    /// <summary>요청 수신 시작 이벤트</summary>
    property OnRequestBegin: THttpBeforeRequestEvent read GetOnRequestBegin write SetOnRequestBegin;
    /// <summary>요청 처리 이벤트(라우터/미들웨어 미매칭 시 호출)</summary>
    property OnRequest: THttpRequestEvent read GetOnRequest write SetOnRequest;
    /// <summary>요청 처리 종료 이벤트</summary>
    property OnRequestEnd: THttpAfterRequestEvent read GetOnRequestEnd write SetOnRequestEnd;
    /// <summary>요청 처리 중 예외 발생 이벤트</summary>
    property OnRequestException: THttpRequestExceptionEvent read GetOnRequestException write SetOnRequestException;
  end;

  /// <summary>서버 측 HTTP 연결. 수신 바이트를 HTTP 파서에 넘기고, 연결마다 요청·응답 객체를 하나씩 보관한다.</summary>
  THttpConnection = class(TSslConnection, IHttpConnection, IHttpContext)
  private
    FServer: THttpServerBase;
    FRequestObj: THttpRequest;
    FRequest: IHttpRequest;
    FResponseObj: THttpResponse;
    FResponse: IHttpResponse;
    FHttpParser: THttpParser;
    FReqReadStartTick: Int64;   // 요청 수신 시작 tick(0=수신 중 아님). slowloris 데드라인용
    FReqReadTimeoutMs: Int64;   // 이 요청만의 수신 시한(DoOnBodyBegin 이 정함). -1=서버 기본값, 0=없음
    FBodyGiven: Boolean;        // 이 요청의 본문을 DoOnBodyBegin 이 준 스트림에 받는다(FRequestObj.FBody)
    FBodyFailed: Boolean;       // 그 스트림에 쓰다 실패했다 — 더 쓰지 않는다
    FDiscardedBytes: Int64;     // 파싱이 실패로 끝난 뒤 읽어서 버린 바이트(ResponseLingerMaxBytes 참조)
    FMultiPartResult: TFormDataDecodeResult;   // 이번 요청 multipart 본문의 마지막 디코드 결과
    // 주의: 반종료(FIN 만 보냄) 시작 tick(0=반종료 아님). 상대가 끝내 닫지 않는 연결을
    //   sweep 이 회수하는 근거다 — 이것이 없으면 우아한 종료가 곧 소켓 고갈 통로가 된다.
    FLingerStartTick: Int64;
    // 주의: 요청을 기다리기만 하는 상태의 시작 tick(0=요청 수신·처리·응답 중). 접속만 하고
    //   아무것도 보내지 않는 연결과 응답을 받은 뒤 가만히 있는 keep-alive 연결은 수신
    //   데드라인(첫 바이트가 와야 켜진다)에 걸리지 않는다 — 이것이 없으면 영영 남는다.
    FIdleStartTick: Int64;
    FDetachedStream: Boolean;   // 응답 주기가 끝난 뒤에도 서버가 계속 밀어 보내는 연결(SSE) — 유휴 대상이 아니다
    // 이 연결로 연 SSE 스트림. 끊길 때 스트림에 알린다(FRespLock 으로 지킨다).
    // 주의: 스트림도 연결을 붙잡는 순환이다 — 끊김 처리와 스트림 Close 가 끊는다.
    FSse: IInterface;
    // 주의: 파이프라인으로 들어온 요청의 응답은 요청 순서대로, 하나씩 통째로 나가야 한다(RFC 9112 §9.3.2).
    //   응답 전송은 조각마다 완료 콜백으로 이어지므로, 막지 않으면 둘째 응답의 헤더가 첫째 응답의
    //   본문 사이에 끼어 연결 전체가 깨진다(h2load --h1 -m 8 에서 63/64 실패). 요청이 시작될 때
    //   순번을 매기고, 제 차례가 아닌 응답은 앞 응답이 끝날 때까지 출발을 미룬다.
    FRespLock: TObject;
    FRespSeqIssued: Int64;      // 마지막으로 매긴 응답 순번
    FRespSeqTurn: Int64;        // 지금 보낼 차례인 응답 순번
    FRespWaiting: TDictionary<Int64, TProc>;   // 차례를 기다리는 응답의 출발 함수
    FRespClosed: Boolean;       // 연결이 끊겼다 — 더는 기다리게 하지 않는다
    // 주의: 밀린 응답이 상한(MaxPipelinedResponses)에 닿으면 다음 요청을 파싱하지 않고 받은
    //   바이트를 여기 모아 둔다. 안 그러면 읽지 않는 클라이언트 하나가 요청을 끝없이 밀어 넣어
    //   응답 객체·열린 파일을 쌓는다. 앞 응답이 끝나면(_ResponseDone) 이어서 파싱한다.
    FInputPaused: Boolean;
    FInputResuming: Boolean;
    FPendingInput: TBytes;
    // FPendingInput 에서 아직 파싱하지 않은 첫 바이트 — 다시 멈출 때 남은 것을 복사하지 않고 여기만 옮긴다.
    FPendingStart: Integer;
    // _ResumeInput 이 먹이고 있는 버퍼(그 밖에는 nil)
    FResumeSource: TBytes;
    // 응답 전송이 마지막으로 나아간 tick(0=보내는 중 아님). 읽지 않는 상대를 sweep 이 끊는 근거다.
    FSendProgressTick: Int64;

    {$region 'HttpParser 이벤트'}
    // 아래 이벤트들은 모두 FHttpParser.Decode 안에서 발생합니다
    // 그리고 FHttpParser.Decode는 ParseRecvData 안에서 호출됩니다
    // ParseRecvData는 FServer.LogicReceived 안에서 호출됩니다
    // FServer.LogicReceived는 TConnectionBase._Lock으로 보호됩니다
    // 따라서 아래 이벤트들의 멀티스레드 안전성은 걱정할 필요가 없습니다
    procedure _OnHeaderData(const ADataPtr: Pointer; const ADataSize: Integer);
    function _OnGetHeaderValue(const AHeaderName: string; out AHeaderValue: string): Boolean;
    function _OnHeaderCount(const AHeaderName: string): Integer;
    procedure _OnBodyBegin;
    procedure _OnBodyData(const ADataPtr: Pointer; const ADataSize: Integer);
    procedure _WriteGivenBody(const ADataPtr: Pointer; const ADataSize: Integer);
    procedure _GivenBodyFailed(const AError: Exception);
    procedure _OnBodyEnd;
    procedure _OnParseBegin;
    procedure _OnParseSuccess;
    procedure _OnParseFailed(const ACode: Integer; const AError: string);
    {$endregion}

    // 응답 데이터 전송 완료 후 발생. AResponse 는 전송을 마친 응답 객체다.
    procedure _DoOnRequestEnd(const AResponse: THttpResponse; const ASuccess: Boolean);

    function _NextResponseSeq: Int64;
    // 차례가 됐으면 AStart 를 곧바로, 아니면 앞 응답이 끝날 때 부른다
    procedure _ResponseTurn(const ASeq: Int64; const AStart: TProc);
    // ASeq 응답이 끝났다 — 다음 차례가 기다리고 있으면 출발시킨다
    procedure _ResponseDone(const ASeq: Int64);
    // 연결이 끊겼다 — 기다리던 출발 함수를 놓는다(그것들이 연결을 붙잡아 해제를 막는다)
    procedure _DropWaitingResponses;
    // 아직 끝나지 않은(보내는 중이거나 차례를 기다리거나 핸들러가 쥔) 응답 수
    function _OutstandingResponses: Int64;
    // ASeq 응답이 지금 보낼 차례인가(앞 응답이 모두 끝났는가)
    function _IsResponseTurn(const ASeq: Int64): Boolean;
    // 받은 바이트를 파싱한다. 밀린 응답이 상한에 닿으면 나머지를 FPendingInput 에 모으고 멈춘다.
    procedure _FeedInput(const ABuf: Pointer; const ALen: Integer);
    // 멈춰 있으면 받은 바이트를 모아 두고 True
    function _HoldInput(const ABuf: Pointer; const ALen: Integer): Boolean;
    // 밀린 응답이 줄었으면 모아 둔 입력을 이어서 파싱한다
    procedure _ResumeInput;
  protected
    function GetRequest: IHttpRequest;
    function GetResponse: IHttpResponse;
    function GetServer: IHttpServerCore;
    function GetIsSsl: Boolean;   // IHttpContext: 상속 GetSsl 위임(그 외 컨텍스트 멤버는 상속 구현으로 충족)

    procedure ParseRecvData(var ABuf: Pointer; var ALen: Integer); virtual;
    /// <summary>유휴 타임아웃 대상인가. 요청·응답 주기를 벗어난 연결(WebSocket 으로 올라간 연결)은 False 를 돌려준다.</summary>
    function IdleSweepable: Boolean; virtual;
    /// <summary>지금 요청을 기다리기만 하는 상태면 연결을 닫는다. 다른 스레드가 연결을 쓰는 중이면 그냥 둔다.</summary>
    procedure CloseIfIdle;

    procedure ReleaseRequest; virtual;
    procedure ReleaseResponse; virtual;
  public
    constructor Create(const AOwner: TSocketBase; const AClientSocket: TSocket;
      const AConnectType: TConnectType; const AConnectCb: TConnectionCallback); override;
    destructor Destroy; override;

    /// <summary>현재 요청 객체를 돌려준다.</summary>
    function HttpRequest: IHttpRequest;
    /// <summary>현재 응답 객체를 돌려준다.</summary>
    function HttpResponse: IHttpResponse;

    /// <summary>요청 객체</summary>
    property Request: IHttpRequest read GetRequest;
    /// <summary>응답 객체</summary>
    property Response: IHttpResponse read GetResponse;
    /// <summary>Server 객체(린 코어 인터페이스)</summary>
    property Server: IHttpServerCore read GetServer;
  end;

  /// <summary>HTTP 요청 구현. 요청 줄·헤더·쿠키·본문을 파싱해 보관한다.</summary>
  THttpRequest = class(TInterfacedObject, IHttpRequest)
  private
    FRawRequestText: string;
    FMethod, FPath, FPathAndParams, FVersion: string;
    FRawPath, FRawParamsText, FRawPathAndParams: string;
    FHttpVerNum: Integer;
    FKeepAlive: Boolean;
    FAccept: string;
    FReferer: string;
    FAcceptLanguage: string;
    FAcceptEncoding: string;
    FUserAgent: string;
    FIfModifiedSince: TDateTime;
    FIfNoneMatch: string;
    FRange: string;
    FIfRange: string;
    FAuthorization: string;
    FXForwardedFor: string;
    FContentLength: Int64;
    FHostName: string;
    FHostPort: Word;

    FPostDataSize: Int64;

    FRequestCmdLine: string;
    FContentType: string;
    FRequestBoundary: string;
    FTransferEncoding: string;
    FContentEncoding: string;
    FRequestCookies: string;
    FRequestHost: string;
    FRequestConnection: string;

    FConnectionObj: THttpConnection;
    FConnection: IHttpConnection;
    FServer: THttpServerBase;
    FHeader: THttpHeader;
    FCookies: TRequestCookies;
    FSession: ISession;
    FSessionResolver: TFunc<IHttpResponse, ISession>;
    // 이 요청의 응답(약한 참조). 응답이 요청을 붙잡으므로 응답 소멸자가 지운다.
    FResponseWeak: THttpResponse;
    FCustomData: IInterface;
    FParams: THttpUrlParams;
    FQuery: THttpUrlParams;
    FBody: TObject;
    FBodyType: TBodyType;
    FRawBody: TBytes;

    procedure Reset;
  protected
    function GetConnection: IHttpContext;
    function GetRawRequestText: string;
    function GetRawPathAndParams: string;
    function GetMethod: string;
    function GetPath: string;
    function GetPathAndParams: string;
    function GetVersion: string;
    function GetHeader: THttpHeader;
    function GetCookies: TRequestCookies;
    function GetSession: ISession;
    function GetCustomData: IInterface;
    procedure SetCustomData(const AValue: IInterface);
    function GetParams: THttpUrlParams;
    function GetQuery: THttpUrlParams;
    function GetBody: TObject;
    function GetBodyType: TBodyType;
    function GetRawBody: TBytes;
    function GetKeepAlive: Boolean;
    function GetAccept: string;
    function GetAcceptEncoding: string;
    function GetAcceptLanguage: string;
    function GetReferer: string;
    function GetUserAgent: string;
    function GetIfModifiedSince: TDateTime;
    function GetIfNoneMatch: string;
    function GetRange: string;
    function GetIfRange: string;
    function GetAuthorization: string;
    function GetXForwardedFor: string;
    function GetContentLength: Int64;
    function GetHostName: string;
    function GetHostPort: Word;
    function GetContentType: string;
    function GetContentEncoding: string;
    function GetRequestBoundary: string;
    function GetRequestCmdLine: string;
    function GetRequestConnection: string;
    function GetTransferEncoding: string;
    function GetIsChunked: Boolean;
    function GetIsMultiPartFormData: Boolean;
    function GetIsUrlEncodedFormData: Boolean;
    function GetPostDataSize: Int64;

    function ParseHeader(const ADataPtr: Pointer; const ADataSize: Integer): Boolean;
  public
    constructor Create(const AConnection: THttpConnection);

    destructor Destroy; override;

    /// <summary>세션 객체를 설정합니다(풀 서버의 세션 적용 훅에서 사용)</summary>
    /// <param name="AValue">설정할 세션 객체</param>
    procedure SetSession(const AValue: ISession);

    /// <summary>세션이 없을 때 처음 읽는 순간 세션을 만들 함수를 둔다.</summary>
    /// <param name="AResolver">이 요청의 응답을 받아 세션을 만들고 쿠키를 싣는 함수.</param>
    /// <remarks>
    ///   주의: 쿠키 없는 요청마다 세션을 만들면 봇·헬스체크가 세션을 끝없이 쌓는다 —
    ///   핸들러가 <c>Session</c> 을 실제로 읽을 때만 만든다.
    /// </remarks>
    procedure SetSessionResolver(const AResolver: TFunc<IHttpResponse, ISession>);

    /// <summary>요청이 속한 HTTP 연결 컨텍스트.</summary>
    property Connection: IHttpContext read GetConnection;
    /// <summary>수신한 원본 요청 텍스트.</summary>
    property RawRequestText: string read GetRawRequestText;
    /// <summary>원본 경로+쿼리 문자열(절대 URI 형식이면 경로 형식으로 바꾼 값).</summary>
    property RawPathAndParams: string read GetRawPathAndParams;
    /// <summary>요청 메서드(GET·POST 등).</summary>
    property Method: string read GetMethod;
    /// <summary>쿼리를 뺀 요청 경로.</summary>
    property Path: string read GetPath;
    /// <summary>쿼리를 포함한 요청 경로.</summary>
    property PathAndParams: string read GetPathAndParams;
    /// <summary>HTTP 버전 문자열(예: HTTP/1.1).</summary>
    property Version: string read GetVersion;
    /// <summary>요청 헤더 컬렉션.</summary>
    property Header: THttpHeader read GetHeader;
    /// <summary>요청 쿠키 컬렉션.</summary>
    property Cookies: TRequestCookies read GetCookies;
    /// <summary>요청에 적용된 세션 객체.</summary>
    property Session: ISession read GetSession;

    /// <summary>요청별 사용자 정의 데이터(미들웨어→핸들러 컨텍스트 전달용. 예: 인증 주체).
    ///   요청마다 초기화되며 keep-alive 연결에서도 요청 간 공유되지 않는다.</summary>
    property CustomData: IInterface read GetCustomData write SetCustomData;
    /// <summary>경로 매개변수(:name 형식 라우트 값).</summary>
    property Params: THttpUrlParams read GetParams;
    /// <summary>쿼리 문자열 매개변수.</summary>
    property Query: THttpUrlParams read GetQuery;
    /// <summary>본문 객체. 실제 타입은 BodyType 에 따른다. btBinary 는 TStream 이다 — 보통 TMemoryStream,
    ///   DoOnBodyBegin 이 스트림을 줬으면(THttpBodyDecision.ReceiveInto) 그 스트림.</summary>
    property Body: TObject read GetBody;
    /// <summary>본문 타입(btNone·btUrlEncoded·btMultiPart·btBinary).</summary>
    property BodyType: TBodyType read GetBodyType;
    /// <summary>연결 유지(keep-alive) 여부.</summary>
    property KeepAlive: Boolean read GetKeepAlive;
    /// <summary>Accept 헤더 값.</summary>
    property Accept: string read GetAccept;
    /// <summary>Accept-Encoding 헤더 값.</summary>
    property AcceptEncoding: string read GetAcceptEncoding;
    /// <summary>Accept-Language 헤더 값.</summary>
    property AcceptLanguage: string read GetAcceptLanguage;
    /// <summary>Referer 헤더 값.</summary>
    property Referer: string read GetReferer;
    /// <summary>User-Agent 헤더 값.</summary>
    property UserAgent: string read GetUserAgent;
    /// <summary>If-Modified-Since 헤더 값(TDateTime).</summary>
    property IfModifiedSince: TDateTime read GetIfModifiedSince;
    /// <summary>If-None-Match 헤더 값.</summary>
    property IfNoneMatch: string read GetIfNoneMatch;
    /// <summary>Range 헤더 값.</summary>
    property Range: string read GetRange;
    /// <summary>If-Range 헤더 값.</summary>
    property IfRange: string read GetIfRange;
    /// <summary>Authorization 헤더 값.</summary>
    property Authorization: string read GetAuthorization;
    /// <summary>X-Forwarded-For 헤더 값.</summary>
    property XForwardedFor: string read GetXForwardedFor;
    /// <summary>Content-Length 값.</summary>
    property ContentLength: Int64 read GetContentLength;
    /// <summary>Host 헤더의 호스트 이름.</summary>
    property HostName: string read GetHostName;
    /// <summary>Host 헤더의 포트 번호.</summary>
    property HostPort: Word read GetHostPort;
    /// <summary>Content-Type 의 미디어 타입(매개변수 제외).</summary>
    property ContentType: string read GetContentType;

    /// <summary>요청 줄 원문(메서드·경로·버전).</summary>
    property RequestCmdLine: string read GetRequestCmdLine;

    /// <summary>multipart 경계 문자열(boundary 매개변수).</summary>
    property RequestBoundary: string read GetRequestBoundary;
    /// <summary>Transfer-Encoding 헤더 값.</summary>
    property TransferEncoding: string read GetTransferEncoding;
    /// <summary>Content-Encoding 헤더 값.</summary>
    property ContentEncoding: string read GetContentEncoding;
    /// <summary>Connection 헤더 원문.</summary>
    property RequestConnection: string read GetRequestConnection;
    /// <summary>본문이 chunked 전송인지.</summary>
    property IsChunked: Boolean read GetIsChunked;
    /// <summary>본문이 multipart/form-data 인지.</summary>
    property IsMultiPartFormData: Boolean read GetIsMultiPartFormData;
    /// <summary>본문이 application/x-www-form-urlencoded 인지.</summary>
    property IsUrlEncodedFormData: Boolean read GetIsUrlEncodedFormData;
    /// <summary>수신한 POST 데이터 크기(바이트).</summary>
    property PostDataSize: Int64 read GetPostDataSize;
  end;

  /// <summary>HTTP 응답 구현. 헤더·쿠키·상태를 모으고 Send 계열 메서드로 본문을 보낸다.</summary>
  THttpResponse = class(TInterfacedObject, IHttpResponse)
  public const
    SND_BUF_SIZE = TConnection.SND_BUF_SIZE;
  private
    FConnectionObj: THttpConnection;
    FConnection: IHttpConnection;
    FRequest: IHttpRequest;
    FStatusCode: Integer;
    FStatusText: string;
    FHeader: THttpHeader;
    FCookies: TResponseCookies;
    FSendStatus: Integer;
    FSeq: Int64;   // 연결 안에서의 응답 순번(THttpConnection.FRespSeqTurn 참조). 소켓 경로만
    FBeforeSend: TList<THttpBeforeSendFilter>;
    FBeforeSendFired: Boolean;
    // 소켓 경로에서 이 응답의 요청을 파서가 본문 끝까지 읽었는가(_OnParseSuccess 가 세운다)
    FRequestRead: Boolean;
    FAfterSend: TList<TProc<IHttpResponse, Boolean>>;
    FSentBodySize: Int64;   // 헤더에 적은 본문 크기(chunked 면 -1)

    procedure Reset;
    function _CreateHeader(const ABodySize: Int64; AChunked: Boolean): TBytes;

    /// <summary>이 응답을 보낸 뒤 연결을 닫는가 — <c>Connection</c> 헤더와 실제 동작의 단일 출처.</summary>
    /// <remarks>
    ///   주의: 4xx 는 닫지 않는다. 요청을 끝까지 읽은 뒤의 4xx 는 다음 요청과 경계가 분명해
    ///   이어 써도 안전하고, 404 한 번마다 연결을 새로 맺게 하는 것은 순전한 낭비다.
    ///   주의: 닫는 것은 ①요청 본문을 다 읽지 못한 채 답할 때(파싱 실패 — 남은 바이트가 다음
    ///   요청으로 읽혀 프레이밍이 어긋난다) ②5xx ③요청이 <c>close</c> 를 청했거나 keep-alive 없는
    ///   HTTP/1.0 일 때 ④응답 헤더에 <c>Connection: close</c> 가 적혀 있을 때다.
    ///   주의: 핸들러는 파서가 본문을 끝까지 읽은 뒤(<c>_OnParseSuccess</c>)에야 불리므로 ①은
    ///   <c>FRequestRead</c> 하나로 판정된다.
    /// </remarks>
    function  _WillClose: Boolean;
    /// <summary>등록된 before-send 필터를 1회 실행. 어떤 필터가 True 반환 시 True(원 전송 중단).</summary>
    function _RunBeforeSend(const ABody: TBytes): Boolean;

    /// <summary>이 응답이 HEAD 요청에 대한 것인가 — 그렇다면 본문을 내보내지 않는다.</summary>
    /// <remarks>
    ///   주의: <b>RFC 9110 §9.3.2: HEAD 응답에 본문을 실으면 안 된다(MUST NOT).</b> 헤더는
    ///   GET 과 같아야 하므로 <c>Content-Length</c>·<c>Transfer-Encoding</c> 은 <b>그대로 둔다</b> —
    ///   RFC 9112 §6.3 이 "HEAD 응답은 헤더 뒤 빈 줄에서 <b>언제나</b> 끝난다"고 못박아서,
    ///   그 값이 무엇이든 클라이언트는 본문을 읽지 않는다.
    ///   주의: <b>안 지키면 킵얼라이브가 어긋난다.</b> 클라이언트는 본문이 없다고 알고 읽지 않으므로,
    ///   흘린 바이트가 <b>다음 응답의 앞부분으로 해석</b>되어 그때부터 모든 응답이 밀린다.
    ///   연결을 끊고 다시 붙는 클라이언트는 멀쩡해 보이고 <b>재사용하는 쪽만</b> 깨진다
    ///   (한 연결에 HEAD·GET 을 보내면 본문 두 개가 뒤에 몰려 나온다).
    /// </remarks>
    function  _IsHeadRequest: Boolean;

    /// <summary>본문을 실을 수 없는 상태 코드인가(1xx · 204 · 304).</summary>
    /// <remarks>
    ///   주의: 규격이 "이 응답은 <b>내용을 담을 수 없다</b>"고 정한 것들이다
    ///   (RFC 9110 §15.2 · §15.3.5 · §15.4.5). 어기면 <see cref="_IsHeadRequest"/> 와
    ///   <b>똑같은 사고</b>가 난다 — 클라이언트가 읽지 않은 바이트가 킵얼라이브 연결에서
    ///   다음 응답의 앞부분으로 해석되어 그때부터 응답이 밀린다.
    ///   주의: <c>SendStatus(204)</c> 도 이유 문구 «No Content» 를 본문으로 실어
    ///   <c>Content-Length: 10</c> 까지 붙일 수 있는 경로다 — 이 판정으로 막는다.
    /// </remarks>
    function  _IsContentlessStatus: Boolean;

    {$region '내부: 기본 전송 메서드'}
    procedure _Send(const ASource: THttpChunkDataFunc; const ACallback: TConnectionCallback = nil); overload;
    procedure _Send(const AHeaderSource, ABodySource: THttpChunkDataFunc; const ACallback: TConnectionCallback = nil); overload;
    {$endregion}

    /// <summary>
    ///   Body 크기와 ContentType, 서버 설정, 요청 Accept-Encoding 을 종합하여 적용할 압축 코덱을 결정합니다.
    /// </summary>
    /// <param name="ABodySize">Body 데이터 크기</param>
    /// <returns>적용할 코덱(없으면 nil)</returns>
    /// <param name="AIsStream">본문이 스트림·파일인가(메모리에 이미 다 있지 않은가).</param>
    /// <remarks>
    ///   주의: 이미 <c>Content-Encoding</c> 이 붙은 본문(미리 압축한 파일·프록시가 옮기는 응답),
    ///   부분 응답(206·<c>Content-Range</c> — 잘라 낸 조각을 압축하면 범위가 어긋난다),
    ///   HEAD 는 압축하지 않는다.
    /// </remarks>
    function _NegotiateCompressor(const ABodySize: Int64; const AIsStream: Boolean = False): IHttpContentCodec;

    {$region '내부: 청크/압축 전송 코어'}
    /// <summary>
    ///   분할(chunked) 또는 원본(raw) HTTP 전송을 수행하는 코어 메서드입니다.
    /// </summary>
    /// <param name="AChunkSource">블록 데이터를 생성하는 익명 함수</param>
    /// <param name="ACallback">콜백 함수</param>
    procedure _SendChunked(const AChunkSource: THttpChunkDataFunc; const ACallback: TConnectionCallback = nil);

    /// <summary>
    ///   코덱이 주어지면 압축을 적용하여, 그렇지 않으면 원본 그대로 청크 소스를 전송합니다.
    /// </summary>
    /// <param name="ACodec">적용할 압축 코덱(없으면 nil)</param>
    /// <param name="AChunkSource">블록 데이터를 생성하는 익명 함수</param>
    /// <param name="ACallback">콜백 함수</param>
    procedure _SendBody(const ACodec: IHttpContentCodec; const AChunkSource: THttpChunkDataFunc; const ACallback: TConnectionCallback = nil);

    /// <summary>
    ///   알려진 크기의 본문을 Content-Length(비-chunked) 방식으로 직접 전송합니다(무압축 경로).
    /// </summary>
    /// <param name="ABody">전송할 본문 데이터</param>
    /// <param name="ACount">전송할 바이트 수</param>
    /// <param name="ACallback">콜백 함수</param>
    procedure _SendDirect(const ABody: Pointer; const ACount: NativeInt; const ACallback: TConnectionCallback = nil); overload;
    procedure _SendDirect(const ABody; const ACount: NativeInt; const ACallback: TConnectionCallback = nil); overload; inline;
    procedure _SendDirect(const ABody: TStream; const AOffset, ACount: Int64; const ACallback: TConnectionCallback = nil); overload;
    procedure _SendDirect(const ABody: TStream; const ACallback: TConnectionCallback = nil); overload; inline;
    {$endregion}

    {$region '일반 메서드'}
    procedure Send(const ABody: Pointer; const ACount: NativeInt; const ACallback: TConnectionCallback = nil); overload;
    procedure Send(const ABody; const ACount: NativeInt; const ACallback: TConnectionCallback = nil); overload; inline;
    procedure Send(const ABody: TBytes; const AOffset, ACount: NativeInt; const ACallback: TConnectionCallback = nil); overload;
    procedure Send(const ABody: TBytes; const ACallback: TConnectionCallback = nil); overload; inline;
    procedure Send(const ABody: TStream; const AOffset, ACount: Int64; const ACallback: TConnectionCallback = nil); overload;
    procedure Send(const ABody: TStream; const ACallback: TConnectionCallback = nil); overload; inline;
    procedure Send(const ABody: string; const ACallback: TConnectionCallback = nil); overload;
    procedure AddBeforeSend(const AFilter: THttpBeforeSendFilter);
    procedure Json(const AJson: string; const ACallback: TConnectionCallback = nil);
    procedure SendFile(const AFileName: string; const ACallback: TConnectionCallback = nil);
    procedure Download(const AFileName: string; const ACallback: TConnectionCallback = nil);
    procedure SendStatus(const AStatusCode: Integer; const ADescription: string; const ACallback: TConnectionCallback = nil); overload;
    procedure SendStatus(const AStatusCode: Integer; const ACallback: TConnectionCallback = nil); overload;
    function OpenSSE: IHttpSSE;
    procedure Redirect(const AUrl: string; const ACallback: TConnectionCallback = nil);
    procedure Attachment(const AFileName: string);
    {$endregion}
  protected
    function GetConnection: IHttpContext;
    function GetRequest: IHttpRequest;
    function GetStatusCode: Integer;
    function GetStatusText: string;
    function GetContentType: string;
    function GetLocation: string;
    function GetHeader: THttpHeader;
    function GetCookies: TResponseCookies;
    function GetSent: Boolean;
    procedure SetContentType(const Value: string);
    procedure SetLocation(const Value: string);
    procedure SetStatusCode(Value: Integer);
    procedure SetStatusText(const Value: string);
  public
    constructor Create(const AConnection: THttpConnection);
    destructor Destroy; override;

    /// <summary>응답을 다 보낸 뒤(또는 보내다 실패한 뒤) 부를 함수를 더한다.</summary>
    /// <param name="AProc">응답과 성공 여부를 받는다. 이때 상태 코드는 실제로 나간 값이다.</param>
    /// <remarks>
    ///   주의: before-send 필터는 다른 필터가 응답을 바꾸기 <b>전</b>에 불릴 수 있다(304 로 가로채기 등).
    ///   최종 상태를 기록하려면 이것을 쓴다.
    /// </remarks>
    procedure AddAfterSend(const AProc: TProc<IHttpResponse, Boolean>);
    /// <summary>헤더에 적은 본문 크기. chunked 면 -1, 아직 헤더를 만들지 않았으면 0.</summary>
    property SentBodySize: Int64 read FSentBodySize;
  end;

  /// <summary>요청 본문을 받기 전에 내리는 결정. <c>THttpServerBase.DoOnBodyBegin</c> 이 채운다.</summary>
  /// <remarks>
  ///   손대지 않으면 본문을 종전대로 받는다. 본문을 받는 방법에 관한 결정이 늘면 이 레코드에 더한다 —
  ///   훅의 서명은 그대로다.
  /// </remarks>
  THttpBodyDecision = record
  private
    FStatusCode: Integer;
    FStatusText: string;
    FStream: TStream;
  public
    /// <summary>이 요청 본문의 상한(바이트). 훅에 들어올 때는 서버의 MaxPostDataSize 다. 0 이하면 제한 없음.</summary>
    /// <remarks>
    ///   서버 기본값보다 크게도 작게도 정할 수 있고, 이 요청에만 적용된다(같은 연결의 다음 요청은 서버 기본값).
    ///   Content-Length 가 넘으면 본문을 받지 않고 곧바로 413(100 Continue 도 보내지 않는다), chunked 본문은 받다가
    ///   넘는 순간 413 으로 끝난다. 압축(Content-Encoding)된 본문은 받은 크기와 푼 크기 둘 다 이 상한을 지킨다.
    /// </remarks>
    MaxBodySize: Int64;
    /// <summary>이 요청을 다 받기까지의 제한 시간(ms). 훅에 들어올 때는 서버의 RequestReadTimeoutMs 다. 0 이하면 제한 없음.</summary>
    /// <remarks>
    ///   서버 기본값과 같이 <b>요청의 첫 바이트부터</b>(헤더 포함) 잰다. 넘으면 답 없이 연결을 닫는다.
    ///   이 요청에만 적용된다. 주의: 검사는 5초 주기라 실제로 닫히는 때는 이 값보다 최대 5초 늦다.
    /// </remarks>
    ReadTimeoutMs: Int64;
    /// <summary>본문을 메모리에 모으지 않고 이 스트림에 받는다. 스트림은 요청이 가져가 해제한다.</summary>
    /// <param name="AStream">받은 바이트를 순서대로 쓸 스트림(파일 등).</param>
    /// <remarks>
    ///   Content-Type 과 상관없이(multipart·urlencoded·JSON) <b>해석하지 않고</b> 받은 그대로 쓴다. 핸들러에서는
    ///   <c>Request.BodyType = btBinary</c>, <c>Request.Body</c> 가 이 스트림(처음으로 되감긴 상태)이고
    ///   <c>Request.PostDataSize</c> 가 쓴 바이트 수다. RawBody 는 비어 있다.
    ///   해제: 요청 객체가 해제될 때(보통 응답을 다 보낸 뒤). 본문을 다 받지 못하고 끝난 요청 — 연결 끊김,
    ///   제한 시간 초과, 상한 초과, 쓰기 실패, 이 훅에서의 거절·예외 — 도 반드시 해제하며, 끊김·시간 초과는 연결이
    ///   닫히는 그 자리에서 해제한다(핸들러는 불리지 않는다). 임시 파일은 스트림의 Destroy 에서 지우면 된다.
    ///   쓰기(WriteBuffer)나 되감기(Position := 0)가 예외를 내면 500 으로 답하고 연결을 닫는다. 예외 메시지는
    ///   ExposeErrorDetails 일 때만 싣는다.
    ///   압축(Content-Encoding: gzip 등 코덱이 등록된 것)된 본문은 <b>푼 것</b>이 들어간다(Body 와 같다). 주의: 푸는
    ///   쪽은 압축된 본문 전체를 메모리에 모았다가 끝에서 한 번에 푼다 — 큰 업로드를 메모리 밖으로 받으려면 압축된
    ///   요청을 이 훅에서 거절한다. 코덱이 없는 인코딩은 받은 그대로 들어간다.
    ///   주의: 쓰기는 IO 스레드에서 연결 락을 쥔 채 불린다. 두 번 부르면 앞 스트림은 해제한다.
    /// </remarks>
    procedure ReceiveInto(const AStream: TStream);
    /// <summary>본문을 받지 않고 이 상태로 답한 뒤 연결을 닫는다.</summary>
    /// <param name="AStatusCode">응답 상태 코드(400~599).</param>
    /// <param name="AStatusText">응답 본문에 실을 글. 비우면 상태 코드의 표준 글.</param>
    procedure Reject(const AStatusCode: Integer; const AStatusText: string = '');
    /// <summary>거절했는가.</summary>
    function Rejected: Boolean;
    /// <summary>거절한 상태 코드. 거절하지 않았으면 0.</summary>
    property StatusCode: Integer read FStatusCode;
    /// <summary>거절하며 적은 글.</summary>
    property StatusText: string read FStatusText;
  end;

  // ───────────────────────────────────────────────────────────────────────────
  // 린(lean) HTTP 서버 코어. 라우팅/미들웨어/세션 없이, HTTP 수신·파싱·요청 디스패치
  // (DoOnRequest -> OnRequest 이벤트 -> 404)와 바디 한도/압축/스토리지만 가진다.
  // REST/MCP/WebSocket 등은 이 클래스를 상속해 자신의 디스패치를 구현/추가한다.
  // 세션/미들웨어/라우터는 가상 훅(DoApplySession/DoRunMiddlewares/DoRunRouters)으로
  // 비워 두고, 풀 서버(THttpServer)가 채운다.
  // ───────────────────────────────────────────────────────────────────────────
  /// <summary>린 HTTP 서버 코어. 라우팅·세션 없이 HTTP 수신·파싱·요청 디스패치와 바디 한도·압축·저장 경로를 가진다. 파생 클래스가 디스패치를 채운다.</summary>
  THttpServerBase = class(TServer, IHttpServerCore)
  private
    FAutoDeleteFiles: Boolean;
    FCompressible: Boolean;
    FMaxHeaderSize: Int64;
    FMaxPostDataSize: Int64;
    FMinCompressSize: Integer;
    FStoragePath: string;
    FReqReadTimeoutMs: Int64;     // 요청 수신 데드라인(slowloris). 0=비활성
    FResponseLingerMs: Int64;     // 반종료 후 강제 회수까지의 유예. 0=비활성
    FResponseLingerMaxBytes: Int64;   // 실패한 요청 뒤에 읽어서 버리는 입력의 상한. 0=제한 없음
    FIdleTimeoutMs: Int64;        // 요청을 기다리기만 하는 연결의 유휴 한도. 0=비활성
    FSendStallTimeoutMs: Int64;   // 응답 전송이 나아가지 않는 한도. 0=비활성
    FMaxHeaderCount: Integer;
    FMaxPipelinedResponses: Integer;
    FMaxCompressStreamSize: Int64;
    FMaxCompressBodySize: Int64;
    FExposeErrorDetails: Boolean;
    FReqSweepTimer: PTimer;     // 데드라인 초과 연결 정리 sweep

    FOnRequest: THttpRequestEvent;
    FOnRequestBegin: THttpBeforeRequestEvent;
    FOnRequestEnd: THttpAfterRequestEvent;
    FOnRequestException: THttpRequestExceptionEvent;
  protected
    procedure SweepReadTimeouts;   // slowloris sweep(데드라인 초과 연결 종료)
    function GetStoragePath: string;
    function GetAutoDeleteFiles: Boolean;
    function GetMaxHeaderSize: Int64;
    function GetMaxPostDataSize: Int64;
    function GetCompressible: Boolean;
    function GetMinCompressSize: Int64;
    function GetOnRequest: THttpRequestEvent;
    function GetOnRequestEnd: THttpAfterRequestEvent;
    function GetOnRequestBegin: THttpBeforeRequestEvent;
    function GetOnRequestException: THttpRequestExceptionEvent;
    procedure SetStoragePath(const Value: string);
    procedure SetAutoDeleteFiles(const Value: Boolean);
    procedure SetMaxHeaderSize(const Value: Int64);
    procedure SetMaxPostDataSize(const Value: Int64);
    procedure SetCompressible(const Value: Boolean);
    procedure SetMinCompressSize(const Value: Int64);
    procedure SetOnRequest(const Value: THttpRequestEvent);
    procedure SetOnRequestBegin(const Value: THttpBeforeRequestEvent);
    procedure SetOnRequestEnd(const Value: THttpAfterRequestEvent);
    procedure SetOnRequestException(const Value: THttpRequestExceptionEvent);
  protected
    function  CreateConnection(const AOwner: TSocketBase; const AClientSocket: TSocket; const AConnectType: TConnectType; const AConnectCb: TConnectionCallback): IConnection; override;
    procedure LogicReceived(const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer); override;
    procedure LogicConnected(const AConnection: IConnection); override;
    procedure LogicDisconnected(const AConnection: IConnection); override;
    procedure DoOnRequestBegin(const AConnection: IHttpConnection); virtual;
    /// <summary>본문이 있는 요청의 헤더를 다 받고 본문을 받기 직전에 불린다. 기본은 아무것도 하지 않는다(본문을 받는다).</summary>
    /// <param name="AConnection">요청의 연결. <c>Request</c> 의 메서드·경로·쿼리·헤더·쿠키·ContentLength 를 읽을 수 있다.</param>
    /// <param name="ADecision">
    ///   <c>Reject</c> 를 부르면 본문을 받지 않고 그 상태로 답한 뒤 연결을 닫는다. <c>ReceiveInto</c> 로 본문을 받을
    ///   스트림을, <c>MaxBodySize</c>·<c>ReadTimeoutMs</c> 로 이 요청만의 본문 상한과 수신 시한을 정한다.
    /// </param>
    /// <remarks>
    ///   본문이 있는 요청(Content-Length 가 1 이상이거나 chunked)마다 한 번, <c>100 Continue</c> 를 보내기 전에 불린다.
    ///   본문이 없는 요청과 헤더가 깨진 요청에는 불리지 않는다. Content-Length 가 서버의 MaxPostDataSize 를 넘는
    ///   요청에도 불린다 — 여기서 <c>MaxBodySize</c> 를 올리지 않으면 돌아간 뒤 413 으로 끝난다.
    ///   chunked 본문이면 ContentLength 는 -1 이다. 본문(Body·RawBody)은 아직 없다.
    ///   거절하면 답은 <c>DoParseFailed</c> 가 낸다 — 거기서도 이 요청의 헤더가 보인다. 응답 헤더를 더하려면
    ///   (<c>WWW-Authenticate</c> 등) 여기서 <c>AConnection.Response.Header</c> 에 적는다.
    ///   <c>Expect: 100-continue</c> 로 기다리는 상대는 100 대신 그 답을 받는다. 곧장 본문을 보내는 상대의 남은
    ///   바이트는 쌓지 않고 버리며, 답이 닿을 수 있게 <c>ResponseLingerMs</c> 동안 읽다가 닫는다.
    ///   주의: IO 스레드에서 연결 락을 쥔 채 불린다 — 오래 걸리는 일(DB 조회 등)은 그 연결의 수신을 붙든다.
    ///   주의: 여기서 응답을 직접 보내지 않는다. 예외는 EHttpStatusException 이면 그 상태로, 아니면 500 으로 거절한다.
    /// </remarks>
    procedure DoOnBodyBegin(const AConnection: IHttpConnection; var ADecision: THttpBodyDecision); virtual;
    procedure DoOnRequest(const AConnection: IHttpConnection); virtual;
    procedure DoOnRequestEnd(const AConnection: IHttpConnection; const ASuccess: Boolean); virtual;
    /// <summary>요청이 되지 못한 입력(깨진 요청, 상한을 넘은 헤더·본문, DoOnBodyBegin 의 거절)에 답한다. 기본은 상태 코드와 짧은 글.</summary>
    /// <remarks>
    ///   헤더를 다 받은 뒤의 실패(상한을 넘은 본문, DoOnBodyBegin 의 거절, 깨진 본문)면 <c>AConnection.Request</c> 에서
    ///   그 요청의 메서드·경로·헤더(X-Request-Id 등)를 읽을 수 있다. 헤더가 깨진 요청은 비어 있다.
    /// </remarks>
    procedure DoParseFailed(const AConnection: IHttpConnection; const AStatusCode: Integer; const AError: string); virtual;

    // 디스패치 확장 훅(파생에서 채움). Base 는 모두 비어 있음.
    procedure DoApplySession(const ARequest: IHttpRequest; const AResponse: IHttpResponse); virtual;
    function  DoRunMiddlewares(const ARequest: IHttpRequest; const AResponse: IHttpResponse): Boolean; virtual;
    function  DoRunRouters(const ARequest: IHttpRequest; const AResponse: IHttpResponse): Boolean; virtual;
  public
    constructor Create(const AIoThreads: Integer; const ASsl: Boolean); override;
    destructor Destroy; override;

    /// <summary>요청을 기다리기만 하는 연결을 닫는다. 요청을 받는 중이거나 처리·응답 중인 연결은 둔다.</summary>
    /// <remarks>
    ///   서버를 교대할 때 keep-alive 연결을 비우는 데 쓴다. 어느 스레드에서나 부를 수 있고 기다리지 않는다.
    ///   주의: 접속한 지 1초가 안 됐고 요청을 한 번도 보내지 않은 연결은 남긴다 — 첫 요청이 오는 길일 수 있다.
    ///   모두 비우려면 연결이 없어질 때까지 되풀이해 부른다. WebSocket·SSE 연결은 대상이 아니다.
    /// </remarks>
    procedure CloseIdleConnections;

    /// <summary>요청(헤더+바디) 수신 데드라인(ms). 초과 시 연결 종료(slowloris 방어). 0=비활성. 기본 30000.
    ///   수신 단계에만 적용 — 핸들러/SSE/스트리밍은 영향 없음.</summary>
    property RequestReadTimeoutMs: Int64 read FReqReadTimeoutMs write FReqReadTimeoutMs;

    /// <summary>요청을 기다리기만 하는 연결의 유휴 한도(ms). 초과 시 연결 종료. 0=비활성. 기본 60000.</summary>
    /// <remarks>
    ///   접속만 하고 아무것도 보내지 않는 연결과, 응답을 받은 뒤 다음 요청을 보내지 않는 keep-alive 연결에 적용한다.
    ///   요청 수신·핸들러 실행·응답 전송(SSE·스트리밍 포함) 중인 연결과 WebSocket 으로 올라간 연결은 대상이 아니다.
    ///   주의: 정리는 5초 주기라 실제 종료는 한도보다 최대 5초 늦다.
    /// </remarks>
    property IdleTimeoutMs: Int64 read FIdleTimeoutMs write FIdleTimeoutMs;

    /// <summary>응답을 보내고 <b>반종료</b>한 연결을 강제 회수하기까지의 유예(ms). 0=비활성. 기본 5000.</summary>
    /// <remarks>
    ///   주의: 연결을 닫는 응답(<c>Connection: close</c>·5xx·요청을 다 읽지 못한 거절) 뒤 서버는 <b>FIN 만 보내고 수신은
    ///   열어 둔다</b>(<c>ShutdownSend</c>) — 그래야 상대가 보내던 나머지 바이트가 RST 를
    ///   유발해 <b>이미 보낸 응답을 지우는</b> 일이 없다.
    ///   주의: <b>그 대가가 이 유예다.</b> 상대가 끝내 닫지 않으면 연결이 남으므로 sweep 이
    ///   여기 적힌 시간 뒤에 강제로 회수한다. <b>0 으로 두면 절단 결함을 소켓 고갈
    ///   결함으로 바꾸는 것</b>이므로, 끄는 것은 진단 목적에 한한다.
    ///   주의: 실제 회수 시점은 sweep 주기(5초) 때문에 이 값과 그 두 배 사이다.
    /// </remarks>
    property ResponseLingerMs: Int64 read FResponseLingerMs write FResponseLingerMs;

    /// <summary>실패로 끝난 요청(거절·상한 초과·깨진 요청) 뒤에 읽어서 버리는 입력의 상한(바이트). 0=제한 없음. 기본 256MB.</summary>
    /// <remarks>
    ///   답이 상대에게 닿도록 서버는 남은 본문을 <c>ResponseLingerMs</c> 동안 읽어서 버린다. 그 양이 이 값을 넘으면
    ///   곧바로 닫는다 — 본문을 다 보내고서야 답을 읽는 상대는 그때 답 대신 리셋을 본다.
    ///   주의: 거절할 수 있는 가장 큰 본문보다 작게 잡으면 그런 상대가 거절 사유를 받지 못한다.
    /// </remarks>
    property ResponseLingerMaxBytes: Int64 read FResponseLingerMaxBytes write FResponseLingerMaxBytes;

    /// <summary>응답 전송이 이 시간(ms) 동안 나아가지 않으면 연결을 끊는다. 0=비활성. 기본 60000.</summary>
    /// <remarks>
    ///   주의: 응답을 읽지 않는 상대는 송신 버퍼를 채운 채 연결·응답·열린 파일을 붙잡는다.
    ///   핸들러가 응답을 만드는 시간은 재지 않는다 — 전송이 시작된 뒤에만 잰다.
    /// </remarks>
    property SendStallTimeoutMs: Int64 read FSendStallTimeoutMs write FSendStallTimeoutMs;

    /// <summary>요청 헤더 줄 수 상한. 넘으면 431. 0=제한 없음. 기본 100.</summary>
    property MaxHeaderCount: Integer read FMaxHeaderCount write FMaxHeaderCount;

    /// <summary>한 연결에서 끝나지 않은 응답 수 상한(파이프라인). 닿으면 다음 요청을 읽지 않는다. 0=제한 없음. 기본 16.</summary>
    property MaxPipelinedResponses: Integer read FMaxPipelinedResponses write FMaxPipelinedResponses;

    /// <summary>스트림·파일 본문을 압축할 최대 크기(바이트). 넘으면 압축하지 않는다. 0=제한 없음. 기본 1MB.</summary>
    /// <remarks>
    ///   주의: 압축 코덱은 본문 전체를 메모리에 모아 IO 스레드에서 한 번에 압축한다 —
    ///   큰 파일을 압축하면 그 크기만큼 메모리를 잡고 IO 스레드를 붙든다.
    /// </remarks>
    property MaxCompressStreamSize: Int64 read FMaxCompressStreamSize write FMaxCompressStreamSize;
    /// <summary>메모리에 있는 본문을 압축하는 크기 상한(바이트, 0 = 없음). 기본 64MB — 넘으면 그대로 보낸다.</summary>
    property MaxCompressBodySize: Int64 read FMaxCompressBodySize write FMaxCompressBodySize;

    /// <summary>처리하지 못한 예외의 메시지를 500 응답 본문에 싣는가. 기본 False.</summary>
    /// <remarks>
    ///   주의: 예외 메시지에는 경로·SQL·내부 이름이 들어 있다. 개발 중에만 켠다.
    /// </remarks>
    property ExposeErrorDetails: Boolean read FExposeErrorDetails write FExposeErrorDetails;

    /// <summary>요청 처리 결과를 임시 저장하는 디렉터리.</summary>
    property StoragePath: string read GetStoragePath write SetStoragePath;
    /// <summary>요청 처리 완료 후 업로드된 임시 파일을 자동 삭제할지 여부.</summary>
    property AutoDeleteFiles: Boolean read GetAutoDeleteFiles write SetAutoDeleteFiles;
    /// <summary>허용하는 최대 요청 헤더 크기.</summary>
    property MaxHeaderSize: Int64 read GetMaxHeaderSize write SetMaxHeaderSize;
    /// <summary>허용하는 최대 POST 데이터 크기.</summary>
    property MaxPostDataSize: Int64 read GetMaxPostDataSize write SetMaxPostDataSize;
    /// <summary>응답 데이터 압축 사용 여부.</summary>
    property Compressible: Boolean read GetCompressible write SetCompressible;
    /// <summary>압축을 적용할 최소 데이터 크기.</summary>
    property MinCompressSize: Int64 read GetMinCompressSize write SetMinCompressSize;

    /// <summary>요청 수신 시작 이벤트.</summary>
    property OnRequestBegin: THttpBeforeRequestEvent read GetOnRequestBegin write SetOnRequestBegin;
    /// <summary>요청 처리 이벤트(라우터/미들웨어 미매칭 시 호출).</summary>
    property OnRequest: THttpRequestEvent read GetOnRequest write SetOnRequest;
    /// <summary>요청 처리 종료 이벤트.</summary>
    property OnRequestEnd: THttpAfterRequestEvent read GetOnRequestEnd write SetOnRequestEnd;
    /// <summary>요청 처리 중 예외 발생 이벤트.</summary>
    property OnRequestException: THttpRequestExceptionEvent read GetOnRequestException write SetOnRequestException;
  end;

implementation

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.DateUtils,
  System.Utils;

type
  // SSE 스트림이 연결 끊김을 듣는 자리. 끊김 처리(LogicDisconnected)가 부른다.
  IHttpSSELink = interface
  ['{8C0E5B1D-3F7A-4E62-A9D4-1B6C2E7F9A35}']
    procedure ConnectionLost;
  end;


{ EHttpStatusException }

constructor EHttpStatusException.Create(const AMessage: string;
  AStatusCode: Integer);
begin
  inherited Create(AMessage);
  FStatusCode := AStatusCode;
end;

constructor EHttpStatusException.CreateFmt(const AMessage: string;
  const AArgs: array of const; AStatusCode: Integer);
begin
  inherited CreateFmt(AMessage, AArgs);
  FStatusCode := AStatusCode;
end;

{ THttpBodyDecision }

procedure THttpBodyDecision.Reject(const AStatusCode: Integer; const AStatusText: string);
begin
  if (AStatusCode < 400) or (AStatusCode > 599) then
  begin
    raise EArgumentOutOfRangeException.CreateFmt('Reject needs a 4xx or 5xx status code: %d', [AStatusCode]);
  end;

  FStatusCode := AStatusCode;
  if (AStatusText <> '') then
    FStatusText := AStatusText
  else
    FStatusText := THttpUtils.GetHttpStatusText(AStatusCode);
end;

procedure THttpBodyDecision.ReceiveInto(const AStream: TStream);
begin
  if (FStream <> AStream) then
  begin
    FStream.Free;
  end;

  FStream := AStream;
end;

function THttpBodyDecision.Rejected: Boolean;
begin
  Result := (FStatusCode <> 0);
end;

{ THttpConnection }

constructor THttpConnection.Create(const AOwner: TSocketBase;
  const AClientSocket: TSocket; const AConnectType: TConnectType;
  const AConnectCb: TConnectionCallback);
begin
  inherited Create(AOwner, AClientSocket, AConnectType, AConnectCb);

  FServer := AOwner as THttpServerBase;
  FIdleStartTick := Int64(GetTickCount64);   // 첫 요청을 기다린다
  FReqReadTimeoutMs := -1;
  FRespLock := TObject.Create;
  FRespSeqTurn := 1;

  FHttpParser := THttpParser.Create;
  FHttpParser.MaxHeaderSize := FServer.MaxHeaderSize;
  FHttpParser.MaxHeaderCount := FServer.FMaxHeaderCount;
  FHttpParser.MaxBodyDataSize := FServer.MaxPostDataSize;
  FHttpParser.OnHeaderData := _OnHeaderData;
  FHttpParser.OnGetHeaderValue := _OnGetHeaderValue;
  FHttpParser.OnHeaderCount := _OnHeaderCount;
  FHttpParser.OnBodyBegin := _OnBodyBegin;
  FHttpParser.OnBodyData := _OnBodyData;
  FHttpParser.OnBodyEnd := _OnBodyEnd;
  FHttpParser.OnParseBegin := _OnParseBegin;
  FHttpParser.OnParseSuccess := _OnParseSuccess;
  FHttpParser.OnParseFailed := _OnParseFailed;
end;

destructor THttpConnection.Destroy;
begin
  if (FRequest <> nil) then
    (FRequest as THttpRequest).FConnection := nil;

  if (FResponse <> nil) then
    (FResponse as THttpResponse).FConnection := nil;

  FreeAndNil(FHttpParser);
  // 주의: 여기서 놓는 것은 빈 사전뿐이다 — 기다리는 출발 함수는 이 연결을 붙잡고 있어 그것이 남아
  //   있는 동안 소멸자가 오지 않는다. 그 함수들은 끊길 때 _DropWaitingResponses 가 불러서 끝낸다.
  FreeAndNil(FRespWaiting);
  FreeAndNil(FRespLock);

  inherited;
end;

function THttpConnection._NextResponseSeq: Int64;
begin
  TMonitor.Enter(FRespLock);
  try
    Inc(FRespSeqIssued);
    Result := FRespSeqIssued;
  finally
    TMonitor.Exit(FRespLock);
  end;
end;

procedure THttpConnection._ResponseTurn(const ASeq: Int64; const AStart: TProc);
var
  LNow: Boolean;
begin
  TMonitor.Enter(FRespLock);
  try
    LNow := FRespClosed or (ASeq <= FRespSeqTurn);
    if not LNow then
    begin
      if (FRespWaiting = nil) then
      begin
        FRespWaiting := TDictionary<Int64, TProc>.Create;
      end;

      FRespWaiting.AddOrSetValue(ASeq, AStart);
    end;
  finally
    TMonitor.Exit(FRespLock);
  end;

  if LNow then
  begin
    AStart();
  end;
end;

procedure THttpConnection._DropWaitingResponses;
var
  LWaiting: TDictionary<Int64, TProc>;
  LStarts: TArray<TProc>;
begin
  TMonitor.Enter(FRespLock);
  try
    FRespClosed := True;
    LWaiting := FRespWaiting;
    FRespWaiting := nil;
  finally
    TMonitor.Exit(FRespLock);
  end;

  if (LWaiting = nil) then
  begin
    Exit;
  end;

  try
    LStarts := LWaiting.Values.ToArray;
  finally
    LWaiting.Free;
  end;

  // 주의: 출발 함수를 버리기만 하면 안 된다 — 그 함수의 프레임은 자기 송신 콜백이 자기를 붙잡는
  //   고리라(THttpResponse._Send) 버려도 해제되지 않고, 그 프레임이 이 연결과 응답을 붙잡아
  //   끊긴 연결마다 영영 남는다. FRespClosed 가 선 뒤 부르면 보내 보지 않고 실패 길로 가서
  //   고리를 끊고 ACallback(False) 를 부른다. 하나가 예외를 내도 나머지는 마저 부른다.
  //   주의: 끊김 처리(LogicDisconnected) 안이라 연결 락을 쥔 채 돈다 — 이때 부르는 ACallback 이
  //     다른 스레드를 기다리면(Synchronize 등) 그 스레드가 이 연결 락을 기다리는 동안 교착한다.
  for var LStart in LStarts do
  begin
    try
      LStart();
    except
      // 끊긴 연결의 응답이다 — 알릴 곳이 없다
    end;
  end;
end;

procedure THttpConnection._ResponseDone(const ASeq: Int64);
var
  LNext: TProc;
begin
  LNext := nil;
  TMonitor.Enter(FRespLock);
  try
    if (ASeq <> FRespSeqTurn) then
    begin
      Exit;
    end;

    Inc(FRespSeqTurn);
    if (FRespWaiting <> nil) and FRespWaiting.TryGetValue(FRespSeqTurn, LNext) then
    begin
      FRespWaiting.Remove(FRespSeqTurn);
    end;
  finally
    TMonitor.Exit(FRespLock);
  end;

  if Assigned(LNext) then
  begin
    LNext();
  end;

  if FInputPaused then
  begin
    _ResumeInput;
  end;
end;

function THttpConnection._OutstandingResponses: Int64;
begin
  TMonitor.Enter(FRespLock);
  try
    Result := FRespSeqIssued - FRespSeqTurn + 1;
  finally
    TMonitor.Exit(FRespLock);
  end;
end;

function THttpConnection._IsResponseTurn(const ASeq: Int64): Boolean;
begin
  TMonitor.Enter(FRespLock);
  try
    Result := (ASeq = FRespSeqTurn);
  finally
    TMonitor.Exit(FRespLock);
  end;
end;

procedure THttpConnection._FeedInput(const ABuf: Pointer; const ALen: Integer);
var
  LBuf: Pointer;
  LLen: Integer;
  LPrevLen: Integer;
  LMax: Integer;
begin
  LBuf := ABuf;
  LLen := ALen;
  LMax := FServer.FMaxPipelinedResponses;

  while (LLen > 0) do
  begin
    // 주의: 메시지 경계에서만 멈춘다 — 요청 도중에 멈추면 그 요청의 응답이 영영 나오지 않는다.
    if (LMax > 0) and FHttpParser.IsIdle and (_OutstandingResponses >= LMax) then
    begin
      // 주의: 밀린 입력을 다시 먹이다 멈추면 남은 것을 <b>복사하지 않는다</b> — 같은 버퍼의 시작 자리만 옮긴다.
      //   요청 하나마다 남은 전부(최대 4MB)를 새로 복사하면, 작은 요청 수만 개를 한꺼번에 보낸 상대가
      //   요청 수 × 버퍼 크기만큼의 복사를 시킨다.
      if (FResumeSource <> nil) and (FPendingInput = nil)
        and (PByte(LBuf) >= PByte(@FResumeSource[0]))
        and (PByte(LBuf) + LLen = PByte(@FResumeSource[0]) + Length(FResumeSource)) then
      begin
        FPendingInput := FResumeSource;
        FPendingStart := PByte(LBuf) - PByte(@FResumeSource[0]);
      end
      else
      begin
        var LOld := Length(FPendingInput);
        SetLength(FPendingInput, LOld + LLen);
        Move(LBuf^, FPendingInput[LOld], LLen);
      end;

      FInputPaused := True;
      Exit;
    end;

    // 주의: 파서가 더 이상 바이트를 소비하지 않으면(파싱 실패·연결 종료 뒤) 여기서 <b>영원히
    //   돈다</b>. 클라이언트 쪽 쌍둥이(THttpClientSocket.LogicReceived)에도 같은 가드가 있다.
    LPrevLen := LLen;
    ParseRecvData(LBuf, LLen);

    if (LLen >= LPrevLen) or IsClosed then Break;
  end;
end;

function THttpConnection._HoldInput(const ABuf: Pointer; const ALen: Integer): Boolean;
const
  // 멈춘 동안 모아 둘 수 있는 입력 상한 — 넘기면 읽지 않으면서 보내기만 하는 상대다.
  MAX_PENDING_INPUT = 4 * 1024 * 1024;
begin
  Result := FInputPaused;
  if not Result then
  begin
    Exit;
  end;

  // 이미 파싱한 앞부분은 버린다(받을 때마다 한 번 — 요청마다가 아니다)
  if FPendingStart > 0 then
  begin
    FPendingInput := Copy(FPendingInput, FPendingStart, MaxInt);
    FPendingStart := 0;
  end;

  var LOld := Length(FPendingInput);
  if (LOld + ALen > MAX_PENDING_INPUT) then
  begin
    FPendingInput := nil;
    Disconnect;
    Exit;
  end;

  SetLength(FPendingInput, LOld + ALen);
  Move(ABuf^, FPendingInput[LOld], ALen);
end;

procedure THttpConnection._ResumeInput;
var
  LBytes: TBytes;
begin
  _Lock;
  try
    if (not FInputPaused) or FInputResuming or IsClosed then
    begin
      Exit;
    end;

    if (FServer.FMaxPipelinedResponses > 0)
      and (_OutstandingResponses >= FServer.FMaxPipelinedResponses) then
    begin
      Exit;
    end;

    FInputResuming := True;
    try
      LBytes := FPendingInput;
      var LStart := FPendingStart;
      FPendingInput := nil;
      FPendingStart := 0;
      FInputPaused := False;

      if (Length(LBytes) > LStart) then
      begin
        FResumeSource := LBytes;
        try
          _FeedInput(@LBytes[LStart], Length(LBytes) - LStart);
        finally
          FResumeSource := nil;
        end;
      end;
    finally
      FInputResuming := False;
    end;
  finally
    _Unlock;
  end;
end;

function THttpConnection.GetRequest: IHttpRequest;
begin
  Result := FRequest;
end;

function THttpConnection.GetResponse: IHttpResponse;
begin
  Result := FResponse;
end;

function THttpConnection.GetServer: IHttpServerCore;
begin
  Result := Owner as IHttpServerCore;
end;

function THttpConnection.HttpRequest: IHttpRequest;
begin
  Result := FRequest;
end;

function THttpConnection.HttpResponse: IHttpResponse;
begin
  Result := FResponse;
end;

function THttpConnection.GetIsSsl: Boolean;
begin
  Result := GetSsl;   // ISslConnection.GetSsl
end;

procedure THttpConnection.ParseRecvData(var ABuf: Pointer;
  var ALen: Integer);
begin
  FHttpParser.Decode(ABuf, ALen);
end;

function THttpConnection.IdleSweepable: Boolean;
begin
  Result := not FDetachedStream;
end;

procedure THttpConnection.CloseIfIdle;
const
  // 요청을 한 번도 보내지 않은 연결을 이만큼은 둔다 — 갓 접속한 상대의 첫 요청이 오는 길일 수 있다.
  FIRST_REQUEST_GRACE_MS = 1000;
var
  LIdleStart: Int64;
  LSocket: TSocket;
begin
  // 요청 처리 중인 연결은 락을 건드리기 전에 거른다
  if (AtomicCmpExchange(FIdleStartTick, 0, 0) = 0) or not _TryLock then Exit;
  try
    // 주의: 수신·파싱은 이 락 아래에서 돈다 — 여기서 다시 보면 그새 시작된 요청을 끊지 않는다.
    LIdleStart := AtomicCmpExchange(FIdleStartTick, 0, 0);
    if (LIdleStart = 0) or (ConnectStatus <> csConnected) or not IdleSweepable then Exit;
    if not FHttpParser.IsIdle or FInputPaused or (_OutstandingResponses > 0) then Exit;
    // 반종료한 연결은 ResponseLingerMs 가 거둔다 — 지금 끊으면 보낸 응답이 잘릴 수 있다
    if (AtomicCmpExchange(FLingerStartTick, 0, 0) <> 0) then Exit;

    if (FRespSeqIssued = 0) and (Int64(GetTickCount64) - LIdleStart < FIRST_REQUEST_GRACE_MS) then Exit;

    // 다음 요청이 이미 도착해 읽히기를 기다리고 있으면 둔다
    if not AcquireSocket(LSocket) then Exit;
    try
      if (TSocketAPI.RecvdCount(LSocket) > 0) then Exit;
    finally
      ReleaseSocket;
    end;

    // 주의: Disconnect(shutdown)로는 상대가 닫을 때까지 연결이 목록에 남는다 — 비우는 쪽이 기다리지 않게 닫는다.
    //   읽지 않은 데이터가 없으므로 닫아도 RST 가 나가지 않고, 보낸 응답은 커널이 마저 보낸다.
    Close;
  finally
    _Unlock;
  end;
end;

procedure THttpConnection.ReleaseRequest;
begin
  // 주의: 객체 참조를 먼저 지운다 — 인터페이스를 놓는 순간 객체가 해제될 수 있으므로
  //   그 사이에 FRequestObj 가 해제된 메모리를 가리키는 틈을 두지 않는다.
  FRequestObj := nil;
  FRequest := nil;
end;

procedure THttpConnection.ReleaseResponse;
begin
  FResponseObj := nil;
  FResponse := nil;
end;

procedure THttpConnection._DoOnRequestEnd(const AResponse: THttpResponse; const ASuccess: Boolean);
begin
  _Lock;
  try
    FServer.DoOnRequestEnd(Self, ASuccess);
  finally
    try
      // 주의: 파이프라인(keep-alive)에서는 앞 요청의 전송 완료가 <b>다음 요청의 파싱이 시작된 뒤</b>
      //   도착할 수 있다. 그때 무조건 해제하면 진행 중인 다음 요청의 Request/Response 가
      //   사라져 헤더가 버려지고 nil 역참조 끝에 요청이 응답 없이 묻힌다(둘째 요청 헤더가
      //   나뉘어 도착하면 100/100 회). 끝난 응답이 아직 현재 응답일 때만 해제한다.
      if (FResponseObj = AResponse) then
      begin
        ReleaseRequest;
        ReleaseResponse;
        // 다음 요청이 아직 시작되지 않았다 — 여기서부터 유휴다.
        AtomicExchange(FIdleStartTick, Int64(GetTickCount64));
      end;
    finally
      _Unlock;
    end;
  end;
end;

procedure THttpConnection._OnBodyBegin;
var
  LMultiPart: THttpMultiPartFormData;
begin
  // 요청 도중 연결이 닫히면 LogicDisconnected 가 요청을 놓는다
  if (FRequestObj = nil) then Exit;

  {$region '본문을 받을지 서버에 묻는다'}
  // 주의: 본문 객체를 만들기 전, 100 Continue 를 보내기 전이다 — 거절한 요청은 본문을 한 바이트도 쌓지 않는다.
  //   파서는 거절 표시를 보고 곧바로 실패로 끝내며(_OnParseFailed → DoParseFailed), 그 뒤의 입력은 버린다.
  var LDecision := Default(THttpBodyDecision);
  LDecision.MaxBodySize := FServer.FMaxPostDataSize;
  LDecision.ReadTimeoutMs := FServer.FReqReadTimeoutMs;
  try
    FServer.DoOnBodyBegin(Self, LDecision);
  except
    // 주의: 예외를 파서 밖으로 내보내면 그 메시지가 500 응답 본문에 실린다(경로·SQL·내부 이름).
    on E: EHttpStatusException do
      if (E.StatusCode >= 400) and (E.StatusCode <= 599) then
        LDecision.Reject(E.StatusCode, E.Message)
      else
        LDecision.Reject(500);
    on E: Exception do
      if FServer.FExposeErrorDetails then
        LDecision.Reject(500, E.Message)
      else
        LDecision.Reject(500);
  end;

  // 주의: 받은 스트림은 무엇보다 먼저 요청에 넘긴다 — 아래 어느 길(거절·413)로 끝나도 요청이 해제한다.
  if (LDecision.FStream <> nil) then
  begin
    FreeAndNil(FRequestObj.FBody);
    FRequestObj.FBody := LDecision.FStream;
    FRequestObj.FBodyType := btBinary;
    FBodyGiven := True;
  end;

  if LDecision.Rejected then
  begin
    FHttpParser.Reject(LDecision.StatusCode, LDecision.StatusText);
    Exit;
  end;

  // 이 요청만의 상한과 시한(_OnParseBegin 이 요청마다 서버 기본값으로 되돌린다)
  FHttpParser.MaxBodyDataSize := LDecision.MaxBodySize;
  if (LDecision.ReadTimeoutMs > 0) then
    AtomicExchange(FReqReadTimeoutMs, LDecision.ReadTimeoutMs)
  else
    AtomicExchange(FReqReadTimeoutMs, 0);

  // 주의: 100 Continue 를 보내기 전에 본다 — 넘는 본문을 보내라고 해 놓고 413 을 내지 않는다.
  if (LDecision.MaxBodySize > 0) and (FRequestObj.FContentLength > LDecision.MaxBodySize) then
  begin
    FHttpParser.Reject(413, 'Payload too large.');
    Exit;
  end;
  {$endregion}

  {$region 'Body 생성'}
  if not FBodyGiven then
  case FRequestObj.GetBodyType of
    btMultiPart:
      begin
        if (FServer.FStoragePath <> '') and not DirectoryExists(FServer.FStoragePath) then
          ForceDirectories(FServer.FStoragePath);

        LMultiPart := THttpMultiPartFormData.Create;
        LMultiPart.StoragePath := FServer.FStoragePath;
        LMultiPart.AutoDeleteFiles := FServer.FAutoDeleteFiles;
        FreeAndNil(FRequestObj.FBody);
        FRequestObj.FBody := LMultiPart;
        FMultiPartResult := frContinue;
        try
          LMultiPart.InitWithBoundary(FRequestObj.RequestBoundary);
        except
          // 경계가 비었거나 금지 문자가 있으면 본문을 해석할 수 없다 — 요청의 잘못이므로 400.
          on E: Exception do
          begin
            FMultiPartResult := frFailed;
            FHttpParser.Reject(400, 'Invalid multipart boundary.');
          end;
        end;
      end;

    btUrlEncoded, btBinary:
      begin
        FreeAndNil(FRequestObj.FBody);
        FRequestObj.FBody := TMemoryStream.Create;
      end;
  end;
  {$endregion}

  // Expect: 100-continue — 본문을 받겠다고 먼저 알린다(RFC 9110 §10.1.1). 안 알리면 클라이언트(curl 1초)가
  // 기다렸다가 보낸다. 413·잘못된 경계처럼 거절할 요청은 여기 오기 전에 걸러지므로 100 을 보내지 않는다.
  if ((FRequestObj.GetBodyType <> btMultiPart) or (FMultiPartResult <> frFailed))
    and SameText(FRequestObj.Version, 'HTTP/1.1')
    and SameText(Trim(FRequestObj.Header['Expect']), '100-continue')
    // 주의: 앞 응답이 아직 나가는 중이면 보내지 않는다 — 그 응답 사이에 끼어 연결이 깨진다.
    //   클라이언트는 100 을 기다리다 스스로 본문을 보낸다(RFC 9110 §10.1.1).
    and Assigned(FResponseObj) and _IsResponseTurn(FResponseObj.FSeq) then
  begin
    SendBytes(TEncoding.ASCII.GetBytes('HTTP/1.1 100 Continue'#13#10#13#10));
  end;
end;

procedure THttpConnection._OnBodyData(const ADataPtr: Pointer;
  const ADataSize: Integer);
begin
  if (FRequestObj = nil) or (FRequestObj.FBody = nil) then Exit;

  Inc(FRequestObj.FPostDataSize, ADataSize);

  case FRequestObj.GetBodyType of
    btMultiPart:
      begin
        // 주의: 디코드 실패를 버리면 깨진 본문이 반쯤 채워진 폼으로 핸들러에 넘어간다 — 400 으로 끝낸다.
        if (FMultiPartResult = frContinue) then
        begin
          FMultiPartResult := (FRequestObj.FBody as THttpMultiPartFormData).Decode(ADataPtr, ADataSize);
        end
        else
        if (FMultiPartResult = frComplete) then
        begin
          // 닫는 경계 뒤의 CRLF·에필로그도 형식 검사를 받는다
          if ((FRequestObj.FBody as THttpMultiPartFormData).Decode(ADataPtr, ADataSize) = frFailed) then
          begin
            FMultiPartResult := frFailed;
          end;
        end;

        if (FMultiPartResult = frFailed) then
        begin
          FHttpParser.Reject(400, 'Invalid multipart body.');
        end;
      end;

    btUrlEncoded, btBinary:
      if FBodyGiven then
      begin
        _WriteGivenBody(ADataPtr, ADataSize);
      end
      else
      begin
        (FRequestObj.FBody as TStream).Write(ADataPtr^, ADataSize);
      end;
  end;
end;

procedure THttpConnection._WriteGivenBody(const ADataPtr: Pointer; const ADataSize: Integer);
begin
  // 실패한 뒤에도 디코더가 남은 조각을 더 넘길 수 있다 — 다시 쓰지 않는다.
  if FBodyFailed then Exit;

  try
    // 주의: Write 가 아니라 WriteBuffer 다 — 꽉 찬 디스크에서 파일 스트림은 예외 없이 덜 쓰고 돌아온다.
    (FRequestObj.FBody as TStream).WriteBuffer(ADataPtr^, ADataSize);
  except
    on E: Exception do
      _GivenBodyFailed(E);
  end;
end;

procedure THttpConnection._GivenBodyFailed(const AError: Exception);
begin
  // 주의: 예외를 파서 밖(IO 스레드)으로 내보내지 않는다 — 거절 표시만 하면 파서가 콜백에서 돌아와 500 으로 끝낸다.
  //   메시지(경로 등)는 ExposeErrorDetails 일 때만 싣는다.
  FBodyFailed := True;
  if FServer.FExposeErrorDetails then
    FHttpParser.Reject(500, AError.Message)
  else
    FHttpParser.Reject(500, THttpUtils.GetHttpStatusText(500));
end;

procedure THttpConnection._OnBodyEnd;
var
  LUrlEncodedStr: string;
  LUrlEncodedBody: THttpUrlParams;
begin
  if (FRequestObj = nil) or (FRequestObj.FBody = nil) then Exit;

  case FRequestObj.GetBodyType of
    btMultiPart:
      // 닫는 경계(--boundary--)를 못 본 채 본문이 끝났다 — 잘린 업로드다.
      if (FMultiPartResult <> frComplete) then
      begin
        FHttpParser.Reject(400, 'Incomplete multipart body.');
      end;

    btUrlEncoded:
      begin
        SetString(LUrlEncodedStr,
          MarshaledAString((FRequestObj.FBody as TMemoryStream).Memory),
          (FRequestObj.FBody as TMemoryStream).Size);
        LUrlEncodedBody := THttpUrlParams.Create;
        if LUrlEncodedBody.Decode(LUrlEncodedStr) then
        begin
          { the bytes as they came: RawBody }
          var LStream := FRequestObj.FBody as TMemoryStream;
          SetLength(FRequestObj.FRawBody, LStream.Size);
          if LStream.Size > 0 then
            Move(LStream.Memory^, FRequestObj.FRawBody[0], LStream.Size);
          FreeAndNil(FRequestObj.FBody);
          FRequestObj.FBody := LUrlEncodedBody;
        end else
        begin
          FreeAndNil(LUrlEncodedBody);
          // UrlEncoded 방식으로 디코딩에 실패하면 원본 데이터를 유지하고
          // 타입을 btBinary로 변경합니다
          FRequestObj.FBodyType := btBinary;
          (FRequestObj.FBody as TStream).Position := 0;
        end;
      end;

    btBinary:
      if FBodyGiven then
      begin
        if not FBodyFailed then
        begin
          try
            (FRequestObj.FBody as TStream).Position := 0;
          except
            on E: Exception do
              _GivenBodyFailed(E);
          end;
        end;
      end
      else
      begin
        (FRequestObj.FBody as TStream).Position := 0;
      end;
  end;
end;

function THttpConnection._OnGetHeaderValue(const AHeaderName: string;
  out AHeaderValue: string): Boolean;
begin
  if (FRequest = nil) then
  begin
    AHeaderValue := '';
    Exit(False);
  end;

  Result := FRequest.Header.GetParamValue(AHeaderName, AHeaderValue);
end;

function THttpConnection._OnHeaderCount(const AHeaderName: string): Integer;
begin
  if (FRequest = nil) then Exit(0);
  Result := FRequest.Header.CountParam(AHeaderName);
end;

procedure THttpConnection._OnHeaderData(const ADataPtr: Pointer;
  const ADataSize: Integer);
begin
  if (FRequest = nil) then Exit;

  (FRequest as THttpRequest).ParseHeader(ADataPtr, ADataSize);
end;

procedure THttpConnection._OnParseBegin;
begin
  // 요청 수신 시작 → 데드라인 활성(slowloris: 느린 헤더/바디 드립 차단)
  AtomicExchange(FReqReadStartTick, Int64(GetTickCount64));
  AtomicExchange(FIdleStartTick, 0);   // 요청이 시작됐다 — 응답이 끝날 때까지 유휴가 아니다
  // 앞 요청이 DoOnBodyBegin 에서 정한 상한·시한·스트림은 그 요청만의 것이다 — 서버 기본값으로 되돌린다.
  FHttpParser.MaxBodyDataSize := FServer.FMaxPostDataSize;
  AtomicExchange(FReqReadTimeoutMs, -1);
  FBodyGiven := False;
  FBodyFailed := False;
  FRequestObj := THttpRequest.Create(Self);
  FRequest := FRequestObj;
  FResponseObj := THttpResponse.Create(Self);
  FResponse := FResponseObj;
end;

procedure THttpConnection._OnParseFailed(const ACode: Integer;
  const AError: string);
begin
  AtomicExchange(FReqReadStartTick, 0);   // 파싱 실패 → 데드라인 해제
  if (FResponse = nil) then Exit;

  // 요청을 끝까지 읽지 못했으므로(FRequestRead=False) 응답 뒤 연결을 닫는다 — _WillClose.
  // (파서가 실패 후 입력을 소비해 무한 재파싱을 막으므로, 여기서 send 완료 콜백이 정상 도달함)
  FServer.DoParseFailed(Self, ACode, AError);
end;

procedure THttpConnection._OnParseSuccess;
var
  LConnection: IHttpConnection;
begin
  // 요청 수신 완료 → 데드라인 해제. 이후 핸들러/SSE/스트리밍 단계는 read-timeout 대상 아님(SSE 안전).
  AtomicExchange(FReqReadStartTick, 0);
  if (FRequest = nil) then Exit;   // 파싱 도중 연결이 닫혀 요청을 놓았다

  if Assigned(FResponseObj) then
  begin
    FResponseObj.FRequestRead := True;
  end;

  LConnection := Self;
  FServer.DoOnRequestBegin(LConnection);
  FServer.DoOnRequest(LConnection);
end;


{ THttpServerBase }

constructor THttpServerBase.Create(const AIoThreads: Integer; const ASsl: Boolean);
begin
  inherited Create(AIoThreads, ASsl);

  Port := 80;
  Addr := '';

  // 안전 기본값(이전엔 0=무제한 → 헤더/본문 폭탄 OOM DoS). 필요 시 상향 설정 가능.
  FMaxHeaderSize := 64 * 1024;                // 64KB(헤더 블록 상한)
  FMaxHeaderCount := 100;                     // 헤더 줄 수 상한
  FMaxPipelinedResponses := 16;               // 연결당 끝나지 않은 응답 상한
  FMaxCompressBodySize := 64 * 1024 * 1024;   // 64MB(메모리 본문 압축 상한)
  FMaxCompressStreamSize := 1024 * 1024;      // 1MB(스트림·파일 압축 상한)
  FSendStallTimeoutMs := 60000;               // 60s 전송 정체 한도
  FMaxPostDataSize := 64 * 1024 * 1024;       // 64MB(본문 상한; 대용량 업로드는 명시 상향)
  FReqReadTimeoutMs := 30000;                 // 30s 요청 수신 데드라인(slowloris 방어)
  FResponseLingerMs := 5000;                  // 5s 반종료 유예(ResponseLingerMs 주석 참조)
  FResponseLingerMaxBytes := 256 * 1024 * 1024;   // 256MB(실패한 요청 뒤에 버리는 입력 상한)
  FIdleTimeoutMs := 60000;                    // 60s 유휴 한도(IdleTimeoutMs 주석 참조)

  FCompressible := True;
  FMinCompressSize := MIN_COMPRESS_SIZE;
  FStoragePath := THttpUtils.CombinePath(AppPath, 'temp', PathDelim) + PathDelim;

  // 데드라인 초과(느린 헤더/바디 드립) 연결을 5초마다 정리
  FReqSweepTimer := TTimerQueue.New(5000, SweepReadTimeouts);
end;

destructor THttpServerBase.Destroy;
begin
  if (FReqSweepTimer <> nil) then
  begin
    TTimerQueue.Remove(FReqSweepTimer);   // sweep 정지(연결 정리 전에)
    FReqSweepTimer := nil;
  end;
  inherited;
end;

procedure THttpServerBase.CloseIdleConnections;
begin
  for var LConnection in Connections do
  begin
    (LConnection as THttpConnection).CloseIfIdle;
  end;
end;

procedure THttpServerBase.SweepReadTimeouts;
var
  LConns: TArray<IConnection>;
  LConn: IConnection;
  LObj: THttpConnection;
  LNow: Int64;
  LStart: Int64;
  LLinger: Int64;
begin
  // 주의: 데드라인들을 함께 훑는다. 서버 값이 모두 꺼져 있어도 돈다 — 요청이 제 수신 시한을 따로
  //   정했을 수 있다(THttpBodyDecision.ReadTimeoutMs).

  // 주의: 여기서 끝내는 연결은 Disconnect(shutdown)가 아니라 Close 로 닫는다 — shutdown 은 상대가 제 소켓을 닫을
  //   때까지 연결을 목록에 남기는데, 시한을 넘긴 상대는 바로 그것을 하지 않는 쪽이다(TServer._TimeoutClose 와 같다).
  LNow := GetTickCount64;
  LConns := Connections;
  for LConn in LConns do
  begin
    LObj := LConn as THttpConnection;

    // 마지막 데이터를 보내고 Disconnect 한 연결(SSE·WebSocket 닫기, 차단)도 상대가 닫지 않으면 남는다.
    // 처음 본 때부터 유예를 재어 닫는다 — 곧바로 닫으면 가는 중인 데이터가 잘릴 수 있다.
    if (LConn.ConnectStatus = csDisconnected) and (FResponseLingerMs > 0) then
    begin
      LLinger := AtomicCmpExchange(LObj.FLingerStartTick, LNow, 0);
      if (LLinger <> 0) and (LNow - LLinger > FResponseLingerMs) then
      begin
        LConn.Close;
      end;
      Continue;
    end;

    if (LConn.ConnectStatus <> csConnected) then Continue;

    // 요청이 제 시한을 정했으면 그것을, 아니면(-1) 서버 기본값을 쓴다
    var LReadTimeout := AtomicCmpExchange(LObj.FReqReadTimeoutMs, 0, 0);
    if (LReadTimeout < 0) then
    begin
      LReadTimeout := FReqReadTimeoutMs;
    end;

    if (LReadTimeout > 0) then
    begin
      LStart := AtomicCmpExchange(LObj.FReqReadStartTick, 0, 0);   // 수신 중이면 시작 tick
      if (LStart <> 0) and (LNow - LStart > LReadTimeout) then
      begin
        LConn.Close;   // 수신 데드라인 초과 → 종료(slowloris)
        Continue;
      end;
    end;

    if (FSendStallTimeoutMs > 0) then
    begin
      LStart := AtomicCmpExchange(LObj.FSendProgressTick, 0, 0);
      if (LStart <> 0) and (LNow - LStart > FSendStallTimeoutMs) then
      begin
        // 주의: Disconnect(shutdown)가 아니라 Close 다 — 읽지 않는 상대에게 막힌 송신은 shutdown 으로는
        //   끝나지 않아 연결이 남고, 상태가 끊김으로 바뀌어 이 검사도 다시 보지 않는다.
        LConn.Close;   // 응답을 읽지 않는 상대 → 종료
        Continue;
      end;
    end;

    if (FIdleTimeoutMs > 0) and LObj.IdleSweepable then
    begin
      LStart := AtomicCmpExchange(LObj.FIdleStartTick, 0, 0);
      if (LStart <> 0) and (LNow - LStart > FIdleTimeoutMs) then
      begin
        LConn.Close;   // 요청 없이 유휴 한도 초과 → 종료
        Continue;
      end;
    end;

    // 주의: <b>반종료한 연결을 유예 뒤 강제 회수한다.</b> 응답을 다 보낸 뒤 FIN 만 보내고
    //   수신을 열어 두면(<c>ShutdownSend</c>) 응답 절단은 사라지지만, <b>상대가 끝내
    //   닫지 않으면 그 연결이 영원히 남는다</b> — 우아한 종료를 넣으면서 이 회수를
    //   빠뜨리면 <b>절단 결함을 소켓 고갈 결함으로 바꾸는</b> 셈이다.
    //   주의: slowloris 검사와 달리 <c>Continue</c> 로 갈라 둔다 — 한 연결이 두 이유로
    //     동시에 걸리는 일은 없고, 이미 끊은 것을 또 끊지 않는다.
    if (FResponseLingerMs > 0) then
    begin
      LLinger := AtomicCmpExchange(LObj.FLingerStartTick, 0, 0);
      if (LLinger <> 0) and (LNow - LLinger > FResponseLingerMs) then
      begin
        LConn.Close;   // 유예 초과 → 강제 회수
      end;
    end;
  end;
end;

function THttpServerBase.CreateConnection(const AOwner: TSocketBase;
  const AClientSocket: TSocket; const AConnectType: TConnectType;
  const AConnectCb: TConnectionCallback): IConnection;
begin
  Result := THttpConnection.Create(AOwner, AClientSocket, AConnectType, AConnectCb);
end;

procedure THttpServerBase.DoOnRequestBegin(const AConnection: IHttpConnection);
begin
  AConnection.IncRequestCount;   // HTTP 요청 1건(keep-alive 면 요청마다 누적)

  if Assigned(FOnRequestBegin) then
    FOnRequestBegin(Self, AConnection);
end;

procedure THttpServerBase.DoParseFailed(const AConnection: IHttpConnection; const AStatusCode: Integer;
  const AError: string);
begin
  AConnection.Response.SendStatus(AStatusCode, AError);
end;

procedure THttpServerBase.DoOnBodyBegin(const AConnection: IHttpConnection; var ADecision: THttpBodyDecision);
begin
end;

procedure THttpServerBase.DoOnRequestEnd(const AConnection: IHttpConnection; const ASuccess: Boolean);
begin
  AConnection.IncResponseCount;   // 응답 사이클 종료 1회(성공/실패 무관)

  if Assigned(FOnRequestEnd) then
    FOnRequestEnd(Self, AConnection, ASuccess);
end;

// 디스패치 확장 훅: Base 는 모두 비어 있음(린 코어). 풀 서버가 오버라이드해서 채운다.
procedure THttpServerBase.DoApplySession(const ARequest: IHttpRequest;
  const AResponse: IHttpResponse);
begin
end;

function THttpServerBase.DoRunMiddlewares(const ARequest: IHttpRequest;
  const AResponse: IHttpResponse): Boolean;
begin
  Result := False;
end;

function THttpServerBase.DoRunRouters(const ARequest: IHttpRequest;
  const AResponse: IHttpResponse): Boolean;
begin
  Result := False;
end;

procedure THttpServerBase.DoOnRequest(const AConnection: IHttpConnection);
var
  LHttpConnectionObj: THttpConnection;
  LRequest: IHttpRequest;
  LResponse: IHttpResponse;
  LHandled: Boolean;
begin
  LHttpConnectionObj := AConnection as THttpConnection;
  LRequest := LHttpConnectionObj.FRequest;
  LResponse := LHttpConnectionObj.FResponse;
  LHandled := False;

  try
    // 세션 적용(린 코어는 no-op, 풀 서버가 세션 관리자를 연결)
    DoApplySession(LRequest, LResponse);

    // 미들웨어 디스패치(린 코어는 False, 풀 서버가 미들웨어 체인 실행)
    if DoRunMiddlewares(LRequest, LResponse) then Exit;

    // 라우터 디스패치(린 코어는 False, 풀 서버가 라우터 매칭 실행)
    if DoRunRouters(LRequest, LResponse) then Exit;

    {$region '요청 응답 이벤트'}
    if Assigned(FOnRequest)
      and not (LHandled or LResponse.Sent) then
    begin
      FOnRequest(Self, LRequest, LResponse, LHandled);

      // 이미 데이터를 전송했다면 이후의 이벤트 및 라우터 응답은 실행할 필요가 없습니다
      if LHandled or LResponse.Sent then Exit;
    end;
    {$endregion}

    // 해당 요청이 어떤 미들웨어, 이벤트, 라우터에도 응답되지 않았다면 404를 반환합니다
    if not (LHandled or LResponse.Sent) then
      LResponse.SendStatus(404);
  except
    on e: Exception do
    begin
      if Assigned(FOnRequestException) then
        FOnRequestException(Self, LRequest, LResponse, e)
      else
      if LResponse.Sent then
        // 라우터가 이미 응답을 전송한 후 예외가 발생한 경우 중복 전송을 방지합니다
      else
      if (e is EHttpStatusException) then
        LResponse.SendStatus(EHttpStatusException(e).StatusCode, EHttpStatusException(e).Message)
      else
      if FExposeErrorDetails then
        LResponse.SendStatus(500, e.Message)
      else
        // 주의: 예외 메시지(경로·SQL·내부 이름)를 상대에게 보이지 않는다.
        LResponse.SendStatus(500);
    end;
  end;
end;

function THttpServerBase.GetOnRequestEnd: THttpAfterRequestEvent;
begin
  Result := FOnRequestEnd;
end;

function THttpServerBase.GetAutoDeleteFiles: Boolean;
begin
  Result := FAutoDeleteFiles;
end;

function THttpServerBase.GetOnRequestBegin: THttpBeforeRequestEvent;
begin
  Result := FOnRequestBegin;
end;

function THttpServerBase.GetCompressible: Boolean;
begin
  Result := FCompressible;
end;

function THttpServerBase.GetMaxHeaderSize: Int64;
begin
  Result := FMaxHeaderSize;
end;

function THttpServerBase.GetMaxPostDataSize: Int64;
begin
  Result := FMaxPostDataSize;
end;

function THttpServerBase.GetMinCompressSize: Int64;
begin
  Result := FMinCompressSize;
end;

function THttpServerBase.GetOnRequest: THttpRequestEvent;
begin
  Result := FOnRequest;
end;

function THttpServerBase.GetOnRequestException: THttpRequestExceptionEvent;
begin
  Result := FOnRequestException;
end;

function THttpServerBase.GetStoragePath: string;
begin
  Result := FStoragePath;
end;

procedure THttpServerBase.SetOnRequestEnd(const Value: THttpAfterRequestEvent);
begin
  FOnRequestEnd := Value;
end;

procedure THttpServerBase.SetAutoDeleteFiles(const Value: Boolean);
begin
  FAutoDeleteFiles := Value;
end;

procedure THttpServerBase.SetOnRequestBegin(const Value: THttpBeforeRequestEvent);
begin
  FOnRequestBegin := Value;
end;

procedure THttpServerBase.SetCompressible(const Value: Boolean);
begin
  FCompressible := Value;
end;

procedure THttpServerBase.SetMaxHeaderSize(const Value: Int64);
begin
  FMaxHeaderSize := Value;
end;

procedure THttpServerBase.SetMaxPostDataSize(const Value: Int64);
begin
  FMaxPostDataSize := Value;
end;

procedure THttpServerBase.SetMinCompressSize(const Value: Int64);
begin
  FMinCompressSize := Value;
end;

procedure THttpServerBase.SetOnRequest(const Value: THttpRequestEvent);
begin
  FOnRequest := Value;
end;

procedure THttpServerBase.SetOnRequestException(
  const Value: THttpRequestExceptionEvent);
begin
  FOnRequestException := Value;
end;

procedure THttpServerBase.SetStoragePath(const Value: string);
begin
  FStoragePath := Value;
end;

procedure THttpServerBase.LogicReceived(const AConnection: IConnection; const ABuf: Pointer; const ALen: Integer);
var
  LConnObj: THttpConnection;
  LBuf: Pointer;
  LLen: Integer;
  LPrevLen: Integer;
begin
  LConnObj := AConnection as THttpConnection;
  LBuf := ABuf;
  LLen := ALen;
  LPrevLen := LLen;

  if (LLen <= 0) then
  begin
    Exit;
  end;

  // 주의: 실패로 끝난 요청(거절·상한 초과·깨진 요청)의 답이 닿도록 남은 입력은 읽어서 버린다(반종료,
  //   ResponseLingerMs). 그 양에도 상한을 둔다 — 없으면 답을 읽지 않고 보내기만 하는 상대가 유예 시간 내내
  //   회선과 IO 스레드를 쓴다. 넘기면 닫는다(그 상대는 답 대신 리셋을 본다).
  if LConnObj.FHttpParser.Failed then
  begin
    Inc(LConnObj.FDiscardedBytes, LLen);
    if (FResponseLingerMaxBytes > 0) and (LConnObj.FDiscardedBytes > FResponseLingerMaxBytes) then
    begin
      LConnObj.Close;
    end;

    Exit;
  end;

  if LConnObj._HoldInput(LBuf, LPrevLen) then
  begin
    Exit;
  end;

  LConnObj._FeedInput(LBuf, LLen);
end;

procedure THttpServerBase.LogicConnected(const AConnection: IConnection);
begin
  // TLS 는 악수가 끝난 지금부터 첫 요청을 기다린다
  AtomicExchange((AConnection as THttpConnection).FIdleStartTick, Int64(GetTickCount64));

  inherited;
end;

procedure THttpServerBase.LogicDisconnected(const AConnection: IConnection);
begin
  inherited;

  // 주의: 연결과 요청·응답은 서로를 인터페이스로 붙잡는다(Conn.FRequest ↔ Request.FConnection).
  //   평소에는 응답 전송 완료(_DoOnRequestEnd)가 이 고리를 끊지만, 요청을 받는 도중에 끊기면
  //   보낼 응답이 없어 그 완료가 오지 않고 연결 객체가 영영 해제되지 않았다
  //   (요청 중간에 끊은 연결 200개가 200개 모두 남았다). 끊길 때 연결 쪽 고리를 놓는다.
  //   주의: 핸들러가 아직 요청·응답을 쥐고 있으면 그쪽이 놓을 때 함께 해제된다 — 그 전송은
  //     닫힌 연결에서 실패로 끝날 뿐 해제된 메모리를 만지지 않는다.
  var LObj := AConnection as TObject;
  if (LObj is THttpConnection) then
  begin
    AtomicExchange(THttpConnection(LObj).FReqReadStartTick, 0);

    // 주의: 본문을 받던 중에 끊겼으면(상대가 떠남·수신 시한 초과) DoOnBodyBegin 이 준 스트림을 <b>지금</b>
    //   해제한다 — 요청 객체를 누가 더 쥐고 있어도 기다리지 않는다(스트림의 Destroy 가 임시 파일을 지운다).
    //   핸들러는 본문을 다 받은 뒤에야 불리므로 아직 아무도 이 스트림을 쓰지 않는다.
    var LRequestObj := THttpConnection(LObj).FRequestObj;
    var LResponseObj := THttpConnection(LObj).FResponseObj;
    if THttpConnection(LObj).FBodyGiven and (LRequestObj <> nil)
      and ((LResponseObj = nil) or not LResponseObj.FRequestRead)
      and (LRequestObj.FBody <> nil) then
    begin
      THttpConnection(LObj).FBodyGiven := False;
      LRequestObj.FBodyType := btNone;
      try
        FreeAndNil(LRequestObj.FBody);
      except
        // 스트림의 소멸자가 낸 예외가 끊김 처리(연결·요청 해제)를 막지 않는다
      end;
    end;

    THttpConnection(LObj).ReleaseRequest;
    THttpConnection(LObj).ReleaseResponse;
    THttpConnection(LObj)._DropWaitingResponses;
    THttpConnection(LObj).FPendingInput := nil;
    THttpConnection(LObj).FPendingStart := 0;
    THttpConnection(LObj).FInputPaused := False;
    AtomicExchange(THttpConnection(LObj).FSendProgressTick, 0);

    // 열린 SSE 스트림에 끊김을 알린다 — 다음 쓰기를 기다리지 않고 OnClose 가 돈다.
    var LSse: IInterface;
    TMonitor.Enter(THttpConnection(LObj).FRespLock);
    try
      LSse := THttpConnection(LObj).FSse;
      THttpConnection(LObj).FSse := nil;
    finally
      TMonitor.Exit(THttpConnection(LObj).FRespLock);
    end;
    var LLink: IHttpSSELink;
    if Supports(LSse, IHttpSSELink, LLink) then
    begin
      LLink.ConnectionLost;
    end;
  end;
end;


{ THttpRequest }

constructor THttpRequest.Create(const AConnection: THttpConnection);
begin
  FConnectionObj := AConnection;
  FConnection := AConnection;
  FServer := FConnection.Owner as THttpServerBase;

  FHeader := THttpHeader.Create;
  FCookies := TRequestCookies.Create;
  FParams := THttpUrlParams.Create;
  FQuery := THttpUrlParams.Create;
end;

destructor THttpRequest.Destroy;
begin
  FreeAndNil(FHeader);
  FreeAndNil(FCookies);
  FreeAndNil(FParams);
  FreeAndNil(FQuery);
  FreeAndNil(FBody);

  inherited;
end;

function THttpRequest.GetAccept: string;
begin
  Result := FAccept;
end;

function THttpRequest.GetAcceptEncoding: string;
begin
  Result := FAcceptEncoding;
end;

function THttpRequest.GetAcceptLanguage: string;
begin
  Result := FAcceptLanguage;
end;

function THttpRequest.GetAuthorization: string;
begin
  Result := FAuthorization;
end;

function THttpRequest.GetBody: TObject;
begin
  Result := FBody;
end;

function THttpRequest.GetBodyType: TBodyType;
begin
  Result := FBodyType;
end;

function THttpRequest.GetRawBody: TBytes;
begin
  Result := FRawBody;
end;

function THttpRequest.GetConnection: IHttpContext;
begin
  Result := FConnection as IHttpContext;
end;

function THttpRequest.GetContentEncoding: string;
begin
  Result := FContentEncoding;
end;

function THttpRequest.GetContentLength: Int64;
begin
  Result := FContentLength;
end;

function THttpRequest.GetContentType: string;
begin
  Result := FContentType;
end;

function THttpRequest.GetCookies: TRequestCookies;
begin
  Result := FCookies;
end;

function THttpRequest.GetHeader: THttpHeader;
begin
  Result := FHeader;
end;

function THttpRequest.GetHostName: string;
begin
  Result := FHostName;
end;

function THttpRequest.GetHostPort: Word;
begin
  Result := FHostPort;
end;

function THttpRequest.GetIfModifiedSince: TDateTime;
begin
  Result := FIfModifiedSince;
end;

function THttpRequest.GetIfNoneMatch: string;
begin
  Result := FIfNoneMatch;
end;

function THttpRequest.GetIfRange: string;
begin
  Result := FIfRange;
end;

function THttpRequest.GetIsChunked: Boolean;
begin
  Result := SameText(FTransferEncoding, 'chunked');
end;

function THttpRequest.GetIsMultiPartFormData: Boolean;
begin
  Result := SameText(FContentType, TMediaType.MULTIPART_FORM_DATA);
end;

function THttpRequest.GetIsUrlEncodedFormData: Boolean;
begin
  Result := SameText(FContentType, TMediaType.APPLICATION_FORM_URLENCODED_TYPE);
end;

function THttpRequest.GetKeepAlive: Boolean;
begin
  Result := FKeepAlive;
end;

function THttpRequest.GetMethod: string;
begin
  Result := FMethod;
end;

function THttpRequest.GetParams: THttpUrlParams;
begin
  Result := FParams;
end;

function THttpRequest.GetPath: string;
begin
  Result := FPath;
end;

function THttpRequest.GetPathAndParams: string;
begin
  Result := FPathAndParams;
end;

function THttpRequest.GetPostDataSize: Int64;
begin
  Result := FPostDataSize;
end;

function THttpRequest.GetQuery: THttpUrlParams;
begin
  Result := FQuery;
end;

function THttpRequest.GetRange: string;
begin
  Result := FRange;
end;

function THttpRequest.GetRawPathAndParams: string;
begin
  Result := FRawPathAndParams;
end;

function THttpRequest.GetRawRequestText: string;
begin
  Result := FRawRequestText;
end;

function THttpRequest.GetReferer: string;
begin
  Result := FReferer;
end;

function THttpRequest.GetRequestBoundary: string;
begin
  Result := FRequestBoundary;
end;

function THttpRequest.GetRequestCmdLine: string;
begin
  Result := FRequestCmdLine;
end;

function THttpRequest.GetRequestConnection: string;
begin
  Result := FRequestConnection;
end;

function THttpRequest.GetSession: ISession;
var
  LResolver: TFunc<IHttpResponse, ISession>;
begin
  if (FSession = nil) and Assigned(FSessionResolver) and (FResponseWeak <> nil) then
  begin
    LResolver := FSessionResolver;
    FSessionResolver := nil;
    FSession := LResolver(FResponseWeak);
  end;

  Result := FSession;
end;

procedure THttpRequest.SetSession(const AValue: ISession);
begin
  FSession := AValue;
end;

procedure THttpRequest.SetSessionResolver(const AResolver: TFunc<IHttpResponse, ISession>);
begin
  FSessionResolver := AResolver;
end;

function THttpRequest.GetCustomData: IInterface;
begin
  Result := FCustomData;
end;

procedure THttpRequest.SetCustomData(const AValue: IInterface);
begin
  FCustomData := AValue;
end;

function THttpRequest.GetTransferEncoding: string;
begin
  Result := FTransferEncoding;
end;

function THttpRequest.GetUserAgent: string;
begin
  Result := FUserAgent;
end;

function THttpRequest.GetVersion: string;
begin
  Result := FVersion;
end;

function THttpRequest.GetXForwardedFor: string;
begin
  Result := FXForwardedFor;
end;

function THttpRequest.ParseHeader(const ADataPtr: Pointer;
  const ADataSize: Integer): Boolean;
var
  LRequestHeader: string;
  I, J: Integer;
begin
  FRawRequestText := THttpUtils.HeaderBytesToString(ADataPtr, ADataSize);
  I := FRawRequestText.IndexOf(#13#10);
  // 첫 번째 줄은 요청 명령행입니다
  // GET /home?param=123 HTTP/1.1
  FRequestCmdLine := FRawRequestText.Substring(0, I);
  // 두 번째 줄부터는 요청 헤더입니다
  LRequestHeader := FRawRequestText.Substring(I + 2);
  // 요청 헤더를 파싱
  FHeader.Decode(LRequestHeader);

  // 요청 메서드(GET, POST, PUT, DELETE...)
  I := FRequestCmdLine.IndexOf(' ');
  FMethod := FRequestCmdLine.Substring(0, I).ToUpper;

  // 경로 및 매개변수(/home?param=123)
  J := FRequestCmdLine.IndexOf(' ', I + 1);
  FRawPathAndParams := FRequestCmdLine.Substring(I + 1, J - I - 1);

  // 주의: absolute-form 요청줄(`GET http://host/p HTTP/1.1`)을 origin-form 으로 되돌린다.
  //   RFC 9112 §3.2.1 은 <b>원 서버도 이 형태를 받아들이라고 강제한다(MUST)</b> — 프록시로
  //   가는 요청의 정상 모양이고, 도구·구버전 클라이언트가 원 서버에도 그대로 보낸다.
  //   주의: 안 하면 요청줄 전체가 경로가 되어 <b>조용히 404</b> 가 된다.
  //   주의: scheme 만 보고 자르지 않고 <b>authority 뒤의 첫 '/'</b> 를 찾는다. 없으면
  //   («http://host» 처럼) 경로가 비었다는 뜻이므로 '/' 로 본다(§3.2.1).
  if not FRawPathAndParams.StartsWith('/') then
  begin
    var LSchemeAt := FRawPathAndParams.IndexOf('://');
    if LSchemeAt > 0 then
    begin
      var LPathAt := FRawPathAndParams.IndexOf('/', LSchemeAt + 3);
      if LPathAt >= 0 then
        FRawPathAndParams := FRawPathAndParams.Substring(LPathAt)
      else
        FRawPathAndParams := '/';
    end;
  end;

  // 요청의 HTTP 버전(HTTP/1.1)
  FVersion := FRequestCmdLine.Substring(J + 1).ToUpper;

  // ?key1=value1&key2=value2 매개변수를 파싱
  J := FRawPathAndParams.IndexOf('?');
  if (J < 0) then
  begin
    FRawPath := FRawPathAndParams;
    FRawParamsText := '';
  end else
  begin
    FRawPath := FRawPathAndParams.Substring(0, J);
    FRawParamsText := FRawPathAndParams.Substring(J + 1);
  end;

  // 주의: 경로의 '+' 는 글자 그대로다 — '+' → 공백은 쿼리(폼 인코딩)에만 적용한다.
  // 주의: 디코드한 <b>뒤</b> 점 세그먼트를 지운다(%2e%2e 도 '..' 다). ACL·라우터·파일 핸들러가
  //   모두 이 한 경로를 보므로 '/./private'·'//private' 가 '/private/*' 규칙을 비켜 가지 못한다.
  if not THttpUtils.NormalizeUrlPath(THttpUtils.UrlDecode(FRawPath, False), FPath) then
  begin
    FPath := '/';
    if Assigned(FConnectionObj) and Assigned(FConnectionObj.FHttpParser) then
    begin
      FConnectionObj.FHttpParser.Reject(400, 'Invalid request path.');
    end;
  end;
  if (J < 0) then
  begin
    FPathAndParams := FPath;
  end
  else
  begin
    FPathAndParams := FPath + '?' + THttpUtils.UrlDecode(FRawParamsText);
  end;

  FQuery.Decode(FRawParamsText);

  // HTTP 프로토콜 버전
  if (FVersion = '') then
    FVersion := 'HTTP/1.0';
  if (FVersion = 'HTTP/1.0') then
    FHttpVerNum := 10
  else
    FHttpVerNum := 11;
  FKeepAlive := (FHttpVerNum = 11);

  FContentType := FHeader[HEADER_CONTENT_TYPE];
  FRequestBoundary := '';
  J := FContentType.IndexOf(';');
  if (J >= 0) then
  begin
    FRequestBoundary := FContentType.Substring(J + 1);
    if FRequestBoundary.StartsWith(' boundary=', True) then
      FRequestBoundary := FRequestBoundary.Substring(10);

    FContentType := FContentType.Substring(0, J);
  end;

  if not TryParseContentLength(Trim(FHeader[HEADER_CONTENT_LENGTH]), FContentLength) then
  begin
    FContentLength := -1;
  end;

  // IPv4: 192.168.1.100:8080
  //       192.168.1.100
  // IPv6: [fc00::20:80:5:2]:8080
  //       [fc00::20:80:5:2]
  FRequestHost := FHeader[HEADER_HOST];
  // Host 헤더 CRLF/NUL 제거 — 다운스트림(로깅/캐시 키/리다이렉트 URL) 변조 차단.
  // 거부보다 sanitize 가 안전: 정상 요청을 깨지 않고 위험 문자만 제거.
  if (Pos(#13, FRequestHost) > 0) or (Pos(#10, FRequestHost) > 0) or (Pos(#0, FRequestHost) > 0) then
  begin
    FRequestHost := StringReplace(FRequestHost, #13, '', [rfReplaceAll]);
    FRequestHost := StringReplace(FRequestHost, #10, '', [rfReplaceAll]);
    FRequestHost := StringReplace(FRequestHost, #0, '', [rfReplaceAll]);
  end;
  J := FRequestHost.IndexOf(']');
  if (J < 0) then
    J := 0;
  J := FRequestHost.IndexOf(':', J);
  if (J >= 0) then
  begin
    FHostName := FRequestHost.Substring(0, J);
    // 잘못된 형식의 Host 헤더(숫자가 아닌 포트)에서 EConvertError가 발생하지 않도록 합니다
    FHostPort := StrToIntDef(FRequestHost.Substring(J + 1), 0);
  end else
  begin
    FHostName := FRequestHost;
    FHostPort := FServer.Port;
  end;

  FRequestConnection := FHeader[HEADER_CONNECTION];
  // HTTP/1.0은 기본적으로 KeepAlive=False이며, Connection: keep-alive를 명시적으로 지정한 경우에만 KeepAlive=True로 간주합니다
  // HTTP/1.1은 기본적으로 KeepAlive=True이며, Connection: close를 명시적으로 지정한 경우에만 KeepAlive=False로 간주합니다
  if FHttpVerNum = 10 then
    FKeepAlive := SameText(FRequestConnection, 'keep-alive')
  else if SameText(FRequestConnection, 'close') then
    FKeepAlive := False;

  FTransferEncoding := FHeader[HEADER_TRANSFER_ENCODING];
  FContentEncoding := FHeader[HEADER_CONTENT_ENCODING];
  FAccept := FHeader[HEADER_ACCEPT];
  FReferer := FHeader[HEADER_REFERER];
  FAcceptLanguage := FHeader[HEADER_ACCEPT_LANGUAGE];
  FAcceptEncoding := FHeader[HEADER_ACCEPT_ENCODING];
  FUserAgent := FHeader[HEADER_USER_AGENT];
  FAuthorization := FHeader[HEADER_AUTHORIZATION];
  FRequestCookies := FHeader[HEADER_COOKIE];
  FIfModifiedSince := THttpUtils.RFC1123_StrToDate(FHeader[HEADER_IF_MODIFIED_SINCE]);
  FIfNoneMatch := FHeader[HEADER_IF_NONE_MATCH];
  FRange := FHeader[HEADER_RANGE];
  FIfRange := FHeader[HEADER_IF_RANGE];
  FXForwardedFor:= FHeader[HEADER_X_FORWARDED_FOR];

  // Cookies를 파싱
  FCookies.Decode(FRequestCookies, True);

  if IsMultiPartFormData then
    FBodyType := btMultiPart
  else if IsUrlEncodedFormData then
    FBodyType := btUrlEncoded
  else
    FBodyType := btBinary;

  Result := True;
end;

procedure THttpRequest.Reset;
begin
  FHeader.Clear;
  FCookies.Clear;
  FSession := nil;
  FSessionResolver := nil;
  FCustomData := nil;
  FParams.Clear;
  FQuery.Clear;
  FreeAndNil(FBody);
  FBodyType := btNone;
  FRawBody := nil;
end;


{ THttpSSE }

type
  THttpSSE = class(TInterfacedObject, IHttpSSE, IHttpSSELink)
  private
    FConnection: IHttpConnection;   // refcount 로 연결 유지
    FLock: ILockable;
    FActive: Boolean;
    FOnClose: TProc;
    FClosed: Boolean;                 // 끝을 알렸는지(OnClose 는 한 번만)
    // 주의: 앞 응답이 다 나가기 전에는 헤더를 보낼 수 없다(파이프라인) — 그동안의 이벤트는 모아 둔다.
    FStarted: Boolean;
    FPending: TList<TBytes>;
    procedure _Write(const AStr: string);
    // 끝났다고 표시하고 걸린 OnClose 를 꺼낸다(잠금 안에서). 이미 알렸으면 nil.
    function _TakeOnClose: TProc;
  public
    constructor Create(const AConnection: IHttpConnection; const AStarted: Boolean = True);
    destructor Destroy; override;
    /// <summary>응답 헤더를 보내고 모아 둔 이벤트를 이어 보낸다(차례가 왔을 때).</summary>
    procedure Start(const AHeader: TBytes);
    procedure SendEvent(const AEvent, AData: string);
    procedure SendData(const AData: string);
    procedure Comment(const AText: string);
    procedure Close;
    function Active: Boolean;
    procedure SetOnClose(const ACallback: TProc);
    procedure ConnectionLost;
  end;

constructor THttpSSE.Create(const AConnection: IHttpConnection; const AStarted: Boolean);
begin
  inherited Create;
  FConnection := AConnection;
  FLock := TSafeObject.Create;
  FActive := True;
  FStarted := AStarted;
  FPending := TList<TBytes>.Create;
end;

destructor THttpSSE.Destroy;
begin
  FreeAndNil(FPending);
  inherited;
end;

procedure THttpSSE.Start(const AHeader: TBytes);
begin
  FLock.Enter;
  try
    if FStarted then Exit;
    FStarted := True;

    if (FConnection = nil) or FConnection.IsClosed then Exit;

    FConnection.SendBytes(AHeader);
    for var LFrame in FPending do
    begin
      FConnection.SendBytes(LFrame);
    end;

    FPending.Clear;

    // 닫기가 먼저 불렸으면 이제 마무리한다
    if not FActive then
    begin
      FConnection.SendBytes(TEncoding.ANSI.GetBytes('0'#13#10#13#10));
      FConnection.Disconnect;
      FConnection := nil;
    end;
  finally
    FLock.Leave;
  end;
end;

function THttpSSE.Active: Boolean;
begin
  Result := FActive and (FConnection <> nil) and (not FConnection.IsClosed);
end;

function THttpSSE._TakeOnClose: TProc;
begin
  Result := nil;
  if FClosed then Exit;
  FClosed := True;
  Result := FOnClose;
  FOnClose := nil;
end;

procedure THttpSSE.SetOnClose(const ACallback: TProc);
var
  LFire: Boolean;
begin
  FLock.Enter;
  try
    LFire := FClosed;
    if not LFire then
    begin
      FOnClose := ACallback;
    end;
  finally
    FLock.Leave;
  end;

  if LFire and Assigned(ACallback) then
  begin
    ACallback();
  end;
end;

procedure THttpSSE.ConnectionLost;
var
  LOnClose: TProc;
begin
  FLock.Enter;
  try
    FActive := False;
    // 주의: 연결을 여기서 놓지 않는다 — 끊김 처리가 연결 락을 쥔 채 부르므로, 마지막 참조를 놓으면
    //   그 안에서 연결 소멸자가 돈다. 연결이 닫혔으니 쓰기는 모두 걸러진다.
    LOnClose := _TakeOnClose();
  finally
    FLock.Leave;
  end;

  if Assigned(LOnClose) then
  begin
    LOnClose();
  end;
end;

procedure THttpSSE._Write(const AStr: string);
var
  LData: TBytes;
  LHead: TBytes;
  LFrame: TBytes;
  LHeadLen: Integer;
begin
  FLock.Enter;
  try
    if (not FActive) or (FConnection = nil) or FConnection.IsClosed then Exit;

    LData := TEncoding.UTF8.GetBytes(AStr);
    if (Length(LData) = 0) then Exit;

    // chunk 프레임: <hex-size>CRLF <data> CRLF
    LHead := TEncoding.ANSI.GetBytes(IntToHex(Length(LData), 1) + #13#10);
    LHeadLen := Length(LHead);
    SetLength(LFrame, LHeadLen + Length(LData) + 2);
    Move(LHead[0], LFrame[0], LHeadLen);
    Move(LData[0], LFrame[LHeadLen], Length(LData));
    LFrame[High(LFrame) - 1] := 13;
    LFrame[High(LFrame)] := 10;

    if not FStarted then
    begin
      FPending.Add(LFrame);
      Exit;
    end;

    FConnection.SendBytes(LFrame);
  finally
    FLock.Leave;
  end;
end;

procedure THttpSSE.SendEvent(const AEvent, AData: string);
begin
  // SSE 프레임: event 줄 + data 줄, 빈 줄로 종료(LF)
  _Write('event: ' + AEvent + #10 + 'data: ' + AData + #10#10);
end;

procedure THttpSSE.SendData(const AData: string);
begin
  _Write('data: ' + AData + #10#10);
end;

procedure THttpSSE.Comment(const AText: string);
begin
  _Write(': ' + AText + #10);
end;

procedure THttpSSE.Close;
var
  LOnClose: TProc;
begin
  LOnClose := nil;
  FLock.Enter;
  try
    LOnClose := _TakeOnClose();

    // 헤더를 아직 못 보냈으면 Start 가 마무리한다
    if not FStarted then
    begin
      FActive := False;
      Exit;
    end;

    // chunked 종료(0-크기 청크) 후 연결 종료
    if FActive and (FConnection <> nil) and (not FConnection.IsClosed) then
      FConnection.SendBytes(TEncoding.ANSI.GetBytes('0'#13#10#13#10));
    FActive := False;
    if (FConnection <> nil) then
      FConnection.Disconnect;
    FConnection := nil;
  finally
    FLock.Leave;
  end;

  if Assigned(LOnClose) then
  begin
    LOnClose();
  end;
end;


{ THttpResponse }

constructor THttpResponse.Create(const AConnection: THttpConnection);
begin
  FConnectionObj := AConnection;
  FConnection := AConnection;
  FSeq := AConnection._NextResponseSeq;
  FRequest := FConnectionObj.FRequest;
  if (FConnectionObj.FRequestObj <> nil) then
  begin
    FConnectionObj.FRequestObj.FResponseWeak := Self;
  end;
  FHeader := THttpHeader.Create;
  FCookies := TResponseCookies.Create;
  FBeforeSend := TList<THttpBeforeSendFilter>.Create;
  FStatusCode := 200;
end;

procedure THttpResponse.AddAfterSend(const AProc: TProc<IHttpResponse, Boolean>);
begin
  if not Assigned(AProc) then Exit;
  if (FAfterSend = nil) then
    FAfterSend := TList<TProc<IHttpResponse, Boolean>>.Create;
  FAfterSend.Add(AProc);
end;

destructor THttpResponse.Destroy;
begin
  FreeAndNil(FAfterSend);
  if (FRequest <> nil) and ((FRequest as TObject) is THttpRequest)
    and (THttpRequest(FRequest as TObject).FResponseWeak = Self) then
  begin
    THttpRequest(FRequest as TObject).FResponseWeak := nil;
  end;

  FreeAndNil(FHeader);
  FreeAndNil(FCookies);
  FreeAndNil(FBeforeSend);
  inherited;
end;

procedure THttpResponse.AddBeforeSend(const AFilter: THttpBeforeSendFilter);
begin
  if Assigned(AFilter) then
    FBeforeSend.Add(AFilter);
end;

function THttpResponse._RunBeforeSend(const ABody: TBytes): Boolean;
begin
  Result := False;
  if FBeforeSendFired or (FBeforeSend.Count = 0) then Exit;
  FBeforeSendFired := True;   // 재진입 방지(필터가 SendStatus 등을 호출해도 1회만)

  for var LFilter in FBeforeSend do
    if LFilter(FRequest, Self, ABody) then
      Exit(True);   // 필터가 응답을 가로챔(예: 304) → 원 전송 중단
end;

function THttpResponse._IsHeadRequest: Boolean;
begin
  // 주의: FRequest 는 연결이 만들어질 때 세팅되지만, 응답을 단독으로 만들어 쓰는 테스트 경로가
  //   있어 nil 을 배제하지 않는다. 모르면 "HEAD 아님"으로 본다 — 본문을 실수로 빠뜨리는 것이
  //   실수로 흘리는 것보다 고치기 어렵다.
  Result := Assigned(FRequest) and SameText(FRequest.Method, THttpMethod.HEAD);
end;

function THttpResponse._IsContentlessStatus: Boolean;
begin
  Result := ((FStatusCode >= 100) and (FStatusCode < 200))
    or (FStatusCode = 204)
    or (FStatusCode = 304);
end;

procedure THttpResponse.Download(const AFileName: string;
  const ACallback: TConnectionCallback);
begin
  Attachment(AFileName);
  SendFile(AFileName, ACallback);
end;

function THttpResponse.GetConnection: IHttpContext;
begin
  Result := FConnection as IHttpContext;
end;

function THttpResponse.GetContentType: string;
begin
  Result := FHeader[HEADER_CONTENT_TYPE];
end;

function THttpResponse.GetCookies: TResponseCookies;
begin
  Result := FCookies;
end;

function THttpResponse.GetHeader: THttpHeader;
begin
  Result := FHeader;
end;

function THttpResponse.GetLocation: string;
begin
  Result := FHeader[HEADER_LOCATION];
end;

function THttpResponse.GetRequest: IHttpRequest;
begin
  Result := FRequest;
end;

function THttpResponse.GetSent: Boolean;
begin
  Result := (AtomicCmpExchange(FSendStatus, 0, 0) > 0);
end;

function THttpResponse.GetStatusCode: Integer;
begin
  Result := FStatusCode;
end;

function THttpResponse.GetStatusText: string;
begin
  Result := FStatusText;
end;

procedure THttpResponse.Json(const AJson: string;
  const ACallback: TConnectionCallback);
begin
  SetContentType(TMediaType.APPLICATION_JSON_UTF8);
  Send(AJson, ACallback);
end;

procedure THttpResponse.Redirect(const AUrl: string; const ACallback: TConnectionCallback);
begin
  SetLocation(AUrl);
  SendStatus(302, '', ACallback);
end;

function THttpResponse.OpenSSE: IHttpSSE;
var
  LHeaderBytes: TBytes;
begin
  SetContentType('text/event-stream');
  FHeader[HEADER_CACHE_CONTROL] := 'no-cache';
  FHeader[HEADER_CONNECTION] := 'keep-alive';

  // SSE 본문은 chunked transfer-encoding 으로 스트리밍한다(Content-Length 없는 응답을
  // "본문 0" 으로 보는 클라이언트가 있으므로 — 청크 프레이밍이라야 증분 수신 가능).
  // FSendStatus 를 올려 프레임워크가 기본 응답을 보내지 않도록(Sent) 처리.
  AtomicIncrement(FSendStatus);

  LHeaderBytes := _CreateHeader(0, True);

  // 주의: 헤더를 곧바로 쓰면 파이프라인의 앞 응답 사이에 끼어 연결이 깨진다 — 차례를 기다린다.
  //   SSE 는 연결을 계속 쓰므로 이 응답을 끝냄(_ResponseDone)으로 표시하지 않는다.
  var LSseObj := THttpSSE.Create(FConnection, False);
  var LSseRef: IHttpSSE := LSseObj;   // 차례가 올 때까지 객체를 살려 둔다
  Result := LSseRef;

  // 끊길 때 알리도록 연결에 건다. 이미 끊겼으면 곧바로 끝낸다.
  var LLost := False;
  TMonitor.Enter(FConnectionObj.FRespLock);
  try
    if FConnectionObj.IsClosed then
    begin
      LLost := True;
    end
    else
    begin
      FConnectionObj.FSse := LSseRef;
    end;
  finally
    TMonitor.Exit(FConnectionObj.FRespLock);
  end;
  if LLost then
  begin
    LSseObj.ConnectionLost;
  end;
  FConnectionObj._ResponseTurn(FSeq,
    procedure
    begin
      LSseObj.Start(LHeaderBytes);
      LSseRef := nil;
    end);

  // 응답 사이클 종료(라우터 핸들러 관점). 일반 응답 경로의 _DoOnRequestEnd 와 동일하게
  // 1) Request/Response 해제 2) FRequestCount 증가 3) 사용자 OnRequestEnd 트리거.
  // SSE 가 살아있는 동안에도 자기 자신 IHttpConnection ref 로 연결 유지(THttpSSE.FConnection).
  // 주의: 응답 주기는 여기서 끝나지만 스트림은 계속된다 — 유휴 정리가 이 연결을 끊으면 안 된다.
  FConnectionObj.FDetachedStream := True;
  FConnectionObj._DoOnRequestEnd(Self, True);
end;

procedure THttpResponse.Reset;
begin
  FSendStatus := 0;
  FStatusCode := 200;
  FHeader.Clear;
  FCookies.Clear;
  FBeforeSend.Clear;
  FBeforeSendFired := False;
end;

procedure THttpResponse.Attachment(const AFileName: string);
begin
  if (GetContentType = '') then
    SetContentType(THttpUtils.GetFileMIMEType(AFileName));
  FHeader[HEADER_CONTENT_DISPOSITION] := 'attachment; filename="' +
    THttpUtils.UrlEncode(ExtractFileName(AFileName)) + '"';
end;

procedure THttpResponse.Send(const ABody: Pointer; const ACount: NativeInt;
  const ACallback: TConnectionCallback);
var
  P: PByte;
  LSize: NativeInt;
  LCodec: IHttpContentCodec;
  LBodyCopy: TBytes;
begin
  // before-send 필터(ETag 등): 메모리 본문을 넘겨 후처리. 가로채면 원 전송 중단.
  if (FBeforeSend.Count > 0) and not FBeforeSendFired then
  begin
    SetLength(LBodyCopy, ACount);
    if (ACount > 0) then
      Move(ABody^, LBodyCopy[0], ACount);
    if _RunBeforeSend(LBodyCopy) then Exit;
  end;

  LSize := ACount;
  LCodec := _NegotiateCompressor(LSize);

  if (LCodec = nil) then
  begin
    _SendDirect(ABody, ACount, ACallback);
    Exit;
  end;

  P := ABody;

  _SendBody(
    LCodec,
    // CHUNK
    function(const AData: PPointer; const ACount: PNativeInt): Boolean
    begin
      AData^ := P;
      ACount^ := Min(LSize, SND_BUF_SIZE);
      Result := (ACount^ > 0);

      if (LSize > SND_BUF_SIZE) then
      begin
        Inc(P, SND_BUF_SIZE);
        Dec(LSize, SND_BUF_SIZE);
      end else
      begin
        LSize := 0;
        P := nil;
      end;
    end,
    ACallback);
end;

procedure THttpResponse.Send(const ABody; const ACount: NativeInt;
  const ACallback: TConnectionCallback);
begin
  Send(@ABody, ACount, ACallback);
end;

procedure THttpResponse.Send(const ABody: TBytes;
  const AOffset, ACount: NativeInt; const ACallback: TConnectionCallback);
var
  LBody: TBytes;
  LOffset, LCount: NativeInt;
begin
  // 참조 카운트를 증가
  LBody := ABody;

  LOffset := AOffset;
  LCount := ACount;
  THttpUtils.AdjustOffsetCount(Length(ABody), LOffset, LCount);

  Send(Pointer(PByte(LBody) + LOffset), LCount,
    // CALLBACK
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      // 참조 카운트를 감소
      LBody := nil;

      if Assigned(ACallback) then
        ACallback(AConnection, ASuccess);
    end);
end;

procedure THttpResponse.Send(const ABody: TBytes;
  const ACallback: TConnectionCallback);
begin
  Send(ABody, 0, Length(ABody), ACallback);
end;

procedure THttpResponse.Send(const ABody: TStream;
  const AOffset, ACount: Int64; const ACallback: TConnectionCallback);
var
  LOffset, LCount: Int64;
  LBody: TStream;
  LBuffer: TBytes;
  LCodec: IHttpContentCodec;
begin
  // before-send 필터(헤더/상태 후처리; 스트림 본문은 미전달 → 빈 배열). 가로채면 중단.
  if _RunBeforeSend(nil) then Exit;

  if (ABody = nil) then
  begin
    _SendDirect(TStream(nil), ACallback);
    Exit;
  end;

  LCodec := _NegotiateCompressor(ABody.Size, not (ABody is TCustomMemoryStream));

  if (LCodec = nil) then
  begin
    _SendDirect(ABody, AOffset, ACount, ACallback);
    Exit;
  end;

  LOffset := AOffset;
  LCount := ACount;
  THttpUtils.AdjustOffsetCount(ABody.Size, LOffset, LCount);

  if (ABody is TCustomMemoryStream) then
  begin
    Send((PByte(TCustomMemoryStream(ABody).Memory) + LOffset)^, LCount, ACallback);
    Exit;
  end;

  LBody := ABody;
  LBody.Position := LOffset;

  SetLength(LBuffer, SND_BUF_SIZE);

  _SendBody(
    LCodec,
    // CHUNK
    function(const AData: PPointer; const ACount: PNativeInt): Boolean
    begin
      if (LCount <= 0) then Exit(False);

      ACount^ := LBody.Read(LBuffer[0], Min(LCount, SND_BUF_SIZE));
      AData^ := @LBuffer[0];

      Result := (ACount^ > 0);

      if Result then
        Dec(LCount, ACount^);
    end,
    // CALLBACK
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      LBuffer := nil;

      if Assigned(ACallback) then
        ACallback(AConnection, ASuccess);
    end);
end;

procedure THttpResponse.Send(const ABody: TStream;
  const ACallback: TConnectionCallback);
begin
  Send(ABody, 0, 0, ACallback);
end;

procedure THttpResponse.Send(const ABody: string;
  const ACallback: TConnectionCallback);
var
  LBody: TBytes;
begin
  LBody := TEncoding.UTF8.GetBytes(ABody);
  if (GetContentType = '') then
    SetContentType(TMediaType.TEXT_HTML_UTF8);

  Send(LBody, ACallback);
end;

procedure THttpResponse._SendChunked(
  const AChunkSource: THttpChunkDataFunc;
  const ACallback: TConnectionCallback);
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
  // 먼저 첫 번째 데이터 청크를 가져옵니다
  // 데이터가 있을 때만 chunked 방식으로 데이터를 전송할 필요가 있습니다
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
      LHeaderBytes := _CreateHeader(0, LChunked);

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

            // FPC 컴파일러는 Linux에서 버그가 있습니다(FPC 3.3.1)
            // 함수가 반환한 바이트 배열을 다른 바이트 배열과 더하기 연산자로 직접 연결할 수 없습니다
            // 실제로 더하기 연산자로 바이트 배열을 연결하면 그 외에도 여러 가지 예외가 발생합니다
            // 그래서 직접 만든 TArrayUtils.Concat을 사용하여 연결합니다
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

      if Assigned(ACallback) then
        ACallback(AConnection, ASuccess);
    end);
end;

type
  /// <summary>Range 헤더 해석 결과.</summary>
  TByteRangeResult = (
    brIgnore,          // 범위 요청이 아니거나 해석할 수 없다 — 전체를 200 으로
    brUnsatisfiable,   // 문법은 맞으나 파일 밖이다 — 416
    brOk               // 한 구간
  );

/// <summary>`Range` 값을 단일 바이트 구간으로 해석한다(RFC 9110 §14.1.2).</summary>
/// <remarks>
///   주의: 숫자는 10진 숫자만 받는다 — StrToInt64 는 <c>$10</c>·<c>0x10</c> 까지 읽어 앞단과
///   구간이 갈린다. 단위가 <c>bytes</c> 가 아니거나 문법이 틀리면 무시한다(§14.2: 무시해도 된다).
///   주의: 여러 구간(<c>,</c>)은 multipart/byteranges 를 만들지 않고 전체를 200 으로 보낸다.
///   첫 구간만 206 으로 보내면 클라이언트가 나머지를 받은 것으로 안다.
/// </remarks>
function ParseSingleByteRange(const AValue: string; const ASize: Int64;
  out ABegin, AEnd: Int64): TByteRangeResult;

  function _Digits(const S: string; out AValue: Int64): Boolean;
  begin
    AValue := 0;
    Result := (S <> '') and (S.Length <= 18);
    if not Result then Exit;

    for var C in S do
    begin
      if not CharInSet(C, ['0'..'9']) then
      begin
        Exit(False);
      end;

      AValue := AValue * 10 + (Ord(C) - Ord('0'));
    end;
  end;

begin
  Result := brIgnore;
  ABegin := 0;
  AEnd := -1;

  var LEq := AValue.IndexOf('=');
  if (LEq < 0) or not SameText(AValue.Substring(0, LEq).Trim, 'bytes') then
  begin
    Exit;
  end;

  var LSpec := AValue.Substring(LEq + 1).Trim;
  if LSpec.Contains(',') then
  begin
    Exit;
  end;

  var LDash := LSpec.IndexOf('-');
  if (LDash < 0) or (LSpec.IndexOf('-', LDash + 1) >= 0) then
  begin
    Exit;
  end;

  var LFirstStr := LSpec.Substring(0, LDash).Trim;
  var LLastStr := LSpec.Substring(LDash + 1).Trim;
  var LFirst, LLast: Int64;

  if (LFirstStr = '') then
  begin
    // suffix-range: 마지막 N 바이트
    if not _Digits(LLastStr, LLast) then Exit;
    if (LLast = 0) or (ASize = 0) then Exit(brUnsatisfiable);
    if (LLast > ASize) then LLast := ASize;
    ABegin := ASize - LLast;
    AEnd := ASize - 1;
    Exit(brOk);
  end;

  if not _Digits(LFirstStr, LFirst) then Exit;

  if (LLastStr = '') then
  begin
    LLast := ASize - 1;
  end
  else
  begin
    if not _Digits(LLastStr, LLast) then Exit;
    // last < first 는 문법 오류다 — 무시한다(§14.1.1)
    if (LLast < LFirst) then Exit;
    if (LLast >= ASize) then LLast := ASize - 1;
  end;

  if (LFirst >= ASize) then
  begin
    Exit(brUnsatisfiable);
  end;

  ABegin := LFirst;
  AEnd := LLast;
  Result := brOk;
end;

/// <summary>If-None-Match 값이 이 ETag 와 맞는가(약한 비교, RFC 9110 §13.1.2).</summary>
function ETagMatches(const AIfNoneMatch, AETag: string): Boolean;
begin
  for var LItem in AIfNoneMatch.Split([',']) do
  begin
    var LTag := LItem.Trim;
    if (LTag = '*') then Exit(True);
    if LTag.StartsWith('W/') then LTag := LTag.Substring(2);
    if (LTag = AETag) then Exit(True);
  end;

  Result := False;
end;

procedure THttpResponse.SendFile(const AFileName: string;
  const ACallback: TConnectionCallback);
var
  LStream: TFileStream;
  LLastModified: TDateTime;
  LRequest: THttpRequest;
  LLastModifiedStr, LETag: string;
  LRangeBegin, LRangeEnd, LOffset, LCount: Int64;
begin
  // before-send 필터(헤더/상태 후처리). 파일 본문은 미전달(빈 배열). 가로채면 중단.
  if _RunBeforeSend(nil) then Exit;

  if not FileExists(AFileName) then
  begin
    FHeader.Remove(HEADER_CONTENT_DISPOSITION);
    SendStatus(404, ACallback);
    Exit;
  end;

  if (GetContentType = '') then
    SetContentType(THttpUtils.GetFileMIMEType(AFileName));

  try
    LRequest := GetRequest as THttpRequest;
    // 주의: 파일 시각은 지역 시각이다 — HTTP 날짜는 GMT 이므로 UTC 로 바꿔 적고 비교한다.
    //   그대로 쓰면 시차만큼 틀린 Last-Modified 가 나가고 If-Modified-Since 비교가 어긋난다.
    LLastModified := TTimeZone.Local.ToUniversalTime(TFileUtils.GetLastWriteTime(AFileName));
    LLastModifiedStr := THttpUtils.RFC1123_DateToStr(LLastModified);
    LETag := '"' + TUtils.BytesToHex(THashIO.DigestString(daMD5, AFileName + LLastModifiedStr)) + '"';

    // 주의: 호출자가 검증자를 이미 정했으면(WebDAV 는 PROPFIND 의 getetag 와 같은 값을 쓴다) 그것을
    //   쓰고 비교한다 — 덮어쓰면 GET 과 PROPFIND 의 ETag 가 달라 조건부 요청이 늘 빗나간다.
    if (FHeader[HEADER_ETAG] <> '') then
      LETag := FHeader[HEADER_ETAG];
    if (FHeader[HEADER_LAST_MODIFIED] <> '') then
      LLastModifiedStr := FHeader[HEADER_LAST_MODIFIED];

    // 주의: If-None-Match 가 있으면 If-Modified-Since 는 보지 않는다(RFC 9110 §13.1.3).
    if (LRequest.IfNoneMatch <> '') then
    begin
      if ETagMatches(LRequest.IfNoneMatch, LETag) then
      begin
        FHeader[HEADER_ETAG] := LETag;
        FHeader[HEADER_LAST_MODIFIED] := LLastModifiedStr;
        SendStatus(304, '', ACallback);
        Exit;
      end;
    end
    else
    if (LRequest.IfModifiedSince > 0) and (LRequest.IfModifiedSince >= (LLastModified - (1 / SecsPerDay))) then
    begin
      // 304에는 어떤 body 데이터도 포함하면 안 됩니다
      FHeader[HEADER_ETAG] := LETag;
      FHeader[HEADER_LAST_MODIFIED] := LLastModifiedStr;
      SendStatus(304, '', ACallback);
      Exit;
    end;

    LStream := TFileUtils.OpenRead(AFileName);
  except
    on e: Exception do
    begin
      // 주의: 예외 이름·메시지(경로)를 상대에게 보이지 않는다.
      FHeader.Remove(HEADER_CONTENT_DISPOSITION);
      SendStatus(404, ACallback);
      Exit;
    end;
  end;

  // 헤더 구성 및 Range 계산 중 예외가 발생하면 이미 열린 LStream(파일 핸들)이
  // 누수되므로, Send 콜백이 등록되기 전 구간을 try/except 로 보호합니다.
  // 정상 경로에서는 Send 콜백 내부에서 LStream 을 해제합니다.
  try
    FHeader[HEADER_LAST_MODIFIED] := LLastModifiedStr;
    FHeader[HEADER_ETAG] := LETag;
    FHeader[HEADER_ACCEPT_RANGES] := 'bytes';

    LOffset := 0;
    LCount := LStream.Size;

    if (LRequest.Range <> '')
      and ((LRequest.IfRange = '') or (LRequest.IfRange = LETag)) then
    begin
      case ParseSingleByteRange(LRequest.Range, LStream.Size, LRangeBegin, LRangeEnd) of
        brUnsatisfiable:
          begin
            FHeader[HEADER_CONTENT_RANGE] := Format('bytes */%d', [LStream.Size]);
            FreeAndNil(LStream);
            SendStatus(416, '', ACallback);
            Exit;
          end;

        brOk:
          begin
            LOffset := LRangeBegin;
            LCount := LRangeEnd - LRangeBegin + 1;
            FHeader[HEADER_CONTENT_RANGE] := Format('bytes %d-%d/%d',
              [LRangeBegin, LRangeEnd, LStream.Size]);
            FStatusCode := 206;
          end;
      end;
    end;

    Send(LStream, LOffset, LCount,
      procedure(const AConnection: IConnection; const ASuccess: Boolean)
      begin
        FreeAndNil(LStream);

        if Assigned(ACallback) then
          ACallback(AConnection, ASuccess);
      end);
  except
    // Send 콜백 등록 전에 예외가 발생하면 여기서 파일 핸들을 해제하고 재발생시킵니다.
    FreeAndNil(LStream);
    raise;
  end;
end;

procedure THttpResponse.SetContentType(const Value: string);
begin
  FHeader[HEADER_CONTENT_TYPE] := Value;
end;

procedure THttpResponse.SetLocation(const Value: string);
begin
  FHeader[HEADER_LOCATION] := Value;
end;

procedure THttpResponse.SetStatusCode(Value: Integer);
begin
  // 주의: 여기서 Connection 헤더를 적지 않는다 — 닫을지는 보낼 때 _WillClose 가 정한다
  //   (4xx 에 'close' 를 박으면 요청을 다 읽은 404 뒤에도 연결을 끊는다).
  FStatusCode := Value;
end;

procedure THttpResponse.SetStatusText(const Value: string);
begin
  FStatusText := Value;
end;

function THttpResponse._NegotiateCompressor(
  const ABodySize: Int64; const AIsStream: Boolean): IHttpContentCodec;
var
  LContType: string;
  LServer: IHttpServerCore;
begin
  Result := nil;

  if (FHeader[HEADER_CONTENT_ENCODING] <> '') or (FHeader[HEADER_CONTENT_RANGE] <> '')
    or (FStatusCode = 206) or _IsHeadRequest then
  begin
    Exit;
  end;

  if AIsStream and Assigned(FConnectionObj) and Assigned(FConnectionObj.FServer)
    and (FConnectionObj.FServer.FMaxCompressStreamSize > 0)
    and (ABodySize > FConnectionObj.FServer.FMaxCompressStreamSize) then
  begin
    Exit;
  end;

  { a body in memory has its own, higher limit (MaxCompressBodySize): there was none, and compressing one of
    hundreds of megabytes holds the worker for seconds and a second copy of it }
  if not AIsStream and Assigned(FConnectionObj) and Assigned(FConnectionObj.FServer)
    and (FConnectionObj.FServer.FMaxCompressBodySize > 0)
    and (ABodySize > FConnectionObj.FServer.FMaxCompressBodySize) then
  begin
    Exit;
  end;

  LContType := GetContentType;
  LServer := GetConnection.Server;

  if Assigned(LServer)
    and LServer.Compressible
    and (ABodySize > 0)
    and ((LServer.MinCompressSize <= 0) or (ABodySize >= LServer.MinCompressSize))
    and ((Pos('text/', LContType) > 0)
      or (Pos('application/json', LContType) > 0)
      or (Pos('javascript', LContType) > 0)
      or (Pos('xml', LContType) > 0)
    ) then
    Result := THttpContentCodecs.Negotiate(GetRequest.AcceptEncoding)
  else
    Result := nil;
end;

function THttpResponse._CreateHeader(const ABodySize: Int64;
  AChunked: Boolean): TBytes;
var
  LSB: TStringBuilder;
  LStatusText: string;
  LCookie: TResponseCookie;
begin
  if (GetContentType = '') then
    SetContentType(TMediaType.APPLICATION_OCTET_STREAM);
  // 주의: 헤더는 실제 동작(_Send 의 반종료)과 같은 판정을 따른다 — 사용자가 'keep-alive' 를
  //   적어 두었어도 닫을 것이면 'close' 로 고친다. 어긋나면 상대가 닫힐 연결에 다음 요청을 싣는다.
  if _WillClose then
  begin
    FHeader[HEADER_CONNECTION] := 'close';
  end
  else
  if (FHeader[HEADER_CONNECTION] = '') then
  begin
    FHeader[HEADER_CONNECTION] := 'keep-alive';
  end;

  // 주의: 1xx·204 에는 Content-Length 를 보내면 안 된다(RFC 9112 §6.2). 본문이 있을 수 없는
  //   응답이라 길이를 말하는 것 자체가 모순이고, 프레이밍을 다르게 읽는 중개자가 생긴다.
  //   주의: 304 는 다르다 — HEAD 처럼 "GET 이었다면 이만큼"을 알려도 되므로 그대로 둔다.
  // 주의: 나머지는 <b>반드시</b> 한 가지 프레이밍을 적는다. 빈 본문에 Content-Length 를 빼면
  //   keep-alive 응답이 「닫힐 때까지가 본문」으로 읽혀
  //   클라이언트가 멈추고, 사용자가 적어 둔 CL·TE 가 반대 방식과 함께 나가면 CL+TE 동시
  //   전송이 된다 — 중개자와 프레이밍이 갈리는 스머글링 자리다(RFC 9112 §6.1·§6.3).
  if AChunked then
    FSentBodySize := -1
  else
  if _IsHeadRequest or _IsContentlessStatus then
    FSentBodySize := 0
  else
    FSentBodySize := ABodySize;

  if _IsContentlessStatus and not AChunked then
  begin
    if (FStatusCode <> 304) then
      FHeader.Remove(HEADER_CONTENT_LENGTH);
    FHeader.Remove(HEADER_TRANSFER_ENCODING);
  end
  else
  if AChunked then
  begin
    FHeader[HEADER_TRANSFER_ENCODING] := 'chunked';
    FHeader.Remove(HEADER_CONTENT_LENGTH);
  end
  else
  begin
    // HEAD 에 본문 없이 적어 둔 Content-Length 는 「GET 이었다면 이만큼」이라 그대로 둔다(RFC 9110 §8.6) —
    //   리버스 프록시가 원 서버의 HEAD 응답 길이를 옮기는 자리다.
    if not (_IsHeadRequest and (ABodySize = 0) and (FHeader[HEADER_CONTENT_LENGTH] <> '')) then
    begin
      FHeader[HEADER_CONTENT_LENGTH] := ABodySize.ToString;
    end;

    FHeader.Remove(HEADER_TRANSFER_ENCODING);
  end;

  if (FHeader[HEADER_SC_HTTP_SERVER] = '') then
    FHeader[HEADER_SC_HTTP_SERVER] := HTTP_SERVER_NAME;

  if (FStatusText <> '') then
    LStatusText := FStatusText
  else
    LStatusText := THttpUtils.GetHttpStatusText(FStatusCode);
  // CRLF injection 방어 — 사용자가 StatusText 에 임의 문자 넣을 수 있다.
  if (Pos(#13, LStatusText) > 0) or (Pos(#10, LStatusText) > 0) then
  begin
    LStatusText := StringReplace(LStatusText, #13, '', [rfReplaceAll]);
    LStatusText := StringReplace(LStatusText, #10, '', [rfReplaceAll]);
  end;
  // 주의: <b>요청줄을 읽기 전에 거절하면 버전이 비어 있다.</b> 그대로 쓰면 상태줄이
  //   <c>" 400 Bad Request"</c> 로 나가 <b>HTTP 응답이 아니게 된다</b> — 클라이언트는
  //   400 을 받은 것이 아니라 "프로토콜 오류"로 읽고, 무엇이 잘못됐는지 영영 모른다.
  //   주의: 헤더 상한(1MB)을 넘긴 요청의 400 이 정확히 이 꼴이 된다
  //     (수신 바이트 <c>20 34 30 30</c> = 공백+"400"). 상한 검사는 요청줄 파싱보다
  //     <b>앞</b>에서 걸리므로 <c>FVersion</c> 이 아직 비어 있다.
  //   주의: 모를 때는 <c>HTTP/1.1</c> 로 답한다 — 상대가 1.0 이어도 1.1 응답을 이해한다.
  var LVersion := FRequest.Version;
  if LVersion = '' then
  begin
    LVersion := 'HTTP/1.1';
  end;

  LSB := TStringBuilder.Create;
  try
    LSB.Append(LVersion).Append(' ').Append(FStatusCode.ToString).Append(' ')
       .Append(LStatusText).Append(#13#10);

    for LCookie in FCookies do
      LSB.Append(HEADER_SETCOOKIE).Append(': ').Append(LCookie.Encode).Append(#13#10);

    LSB.Append(FHeader.Encode);

    // ANSI 인코딩(코드페이지 룩업) → UTF8 GetBytes 로 변경. HTTP 헤더는 ASCII-only 라
    // UTF8 도 1:1 매핑이며 ANSI 보다 빠른 경로. CRLF injection 방어는 이전에 sanitize.
    Result := TEncoding.UTF8.GetBytes(LSB.ToString);
  finally
    LSB.Free;
  end;
end;

function THttpResponse._WillClose: Boolean;
begin
  // 주의: 요청을 끝까지 읽지 못했으면 남은 바이트가 다음 요청으로 읽힌다 — 상태 코드와 무관하게 닫는다.
  if not FRequestRead then
  begin
    Exit(True);
  end;

  if (FStatusCode >= 500) then
  begin
    Exit(True);
  end;

  if (FRequest = nil) or not FRequest.KeepAlive then
  begin
    Exit(True);
  end;

  Result := LowerCase(FHeader[HEADER_CONNECTION]).Contains('close');
end;

procedure THttpResponse._Send(const ASource: THttpChunkDataFunc;
  const ACallback: TConnectionCallback);
var
  LHttpConnection: IHttpConnection;
  LHttpConnectionObj: THttpConnection;
  LSender: TConnectionCallback;
  LKeepAlive: Boolean;
  LSelfRef: IHttpResponse;
  LSelfObj: THttpResponse;
begin
  // 이중 전송 가드: 이미 전송(또는 OpenSSE 등)된 응답이면 무시
  // (한 요청에 Send 가 두 번 호출되면 동일 연결에 전송 루프가 겹쳐 출력이 깨짐).
  // 주의: 무시하더라도 콜백은 부른다 — 부르지 않으면 완료를 기다리는 쪽이 영원히 기다린다.
  if (AtomicIncrement(FSendStatus) > 1) then
  begin
    if Assigned(ACallback) then
    begin
      ACallback(FConnection, False);
    end;

    Exit;
  end;

  LHttpConnection := FConnection;
  LHttpConnectionObj := FConnectionObj;
  // 헤더(_CreateHeader)와 같은 판정 — 이미 보낸 Connection 값과 실제 동작이 갈리지 않는다
  LKeepAlive := not _WillClose;

  // 주의: 전송이 끝날 때까지 이 응답 객체를 살려 둔다. 파이프라인에서 다음 요청이 시작되면
  //   연결은 이 응답을 놓으므로, 아무도 안 붙잡으면 전송 중에 해제되고 그 주소가 다음
  //   응답에 재사용돼 _DoOnRequestEnd 의 「현재 응답인가」 비교가 엉뚱하게 참이 된다.
  LSelfRef := Self;
  LSelfObj := Self;

  // 주의: LSender 는 자기 자신을 붙잡는 고리다(같은 프레임이 연결·응답도 붙잡는다). 끝나는 모든 길 —
  //   성공·실패·원본이나 콜백의 예외 — 에서 finally 로 끊는다. 하나라도 빠지면 연결과 응답이 영영 남는다.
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
      AtomicExchange(LHttpConnectionObj.FSendProgressTick, Int64(GetTickCount64));
      if LOk then
      begin
        try
          LData := nil;
          LCount := 0;
          if Assigned(ASource)
            and ASource(@LData, @LCount)
            and (LData <> nil)
            and (LCount > 0) then
          begin
            AConnection.SendBuf(LData^, LCount, LSender);
            Exit;
          end;
        except
          // 원본이나 송신이 예외를 냈다 — 실패로 마무리한 뒤 같은 예외를 올린다
          LOk := False;
          LError := AcquireExceptionObject;
        end;
      end;

      AtomicExchange(LHttpConnectionObj.FSendProgressTick, 0);

      if (LSelfObj.FAfterSend <> nil) then
      begin
        for var LAfter in LSelfObj.FAfterSend.ToArray do
        begin
          try
            LAfter(LSelfObj, LOk);
          except
            // 기록용 콜백의 실패가 응답 마무리를 막지 않는다
          end;
        end;
      end;

      try
        try
          if not LOk then
          begin
            if Assigned(ACallback) then
            begin
              ACallback(AConnection, False);
            end;

            LHttpConnectionObj.Close;
            LHttpConnectionObj._DoOnRequestEnd(LSelfObj, False);
            LHttpConnectionObj._ResponseDone(LSelfObj.FSeq);
          end
          else
          begin
            if Assigned(ACallback) then
            begin
              ACallback(AConnection, True);
            end;

            // 주의: <b>여기서 <c>Disconnect</c>(SD_BOTH)를 부르면 방금 보낸 응답이 사라질 수 있다.</b>
            //   상대가 보낸 바이트가 아직 읽히지 않은 채 남아 있으면 Winsock 이 RST 를 보내고
            //   <b>이미 보낸 응답까지 버린다</b>. 그리고 이 분기는 본문을 다 읽지 못한 거절을
            //   포함하므로(_WillClose), 하필 <b>거절 사유를 알려야 하는 요청</b>일수록 큰 본문을 실어
            //   보내 조건이 잘 성립한다.
            //   주의: 2MB 요청 거절 24회 중 10회는 오류 본문이, 2회는 응답 전체가
            //     사라진다(10/10 <c>WSAECONNRESET</c>).
            //   주의: <b>송신만 반종료</b>한다 — FIN 을 보내되 수신은 열어 둬 남은 요청 바이트를
            //     흡수하므로 RST 가 나지 않는다. 상대가 다 읽고 닫으면 평소 종료 경로가 돈다.
            //   주의: 끝내 닫지 않는 상대는 <c>SweepReadTimeouts</c> 가 <c>ResponseLingerMs</c>
            //     뒤에 강제 회수한다 — 그 장치가 없으면 이 변경이 소켓 고갈 통로가 된다.
            if not LKeepAlive then
            begin
              AtomicExchange(LHttpConnectionObj.FLingerStartTick, Int64(GetTickCount64));
              LHttpConnectionObj.ShutdownSend;
            end;

            LHttpConnectionObj._DoOnRequestEnd(LSelfObj, True);
            LHttpConnectionObj._ResponseDone(LSelfObj.FSeq);
          end;
        finally
          LHttpConnection := nil;
          LSelfRef := nil;
          LSender := nil;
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

  // 주의: 연결이 이미 끊겼으면(차례를 기다리다 _DropWaitingResponses 가 부른 경우 포함) 보내 보지 않고
  //   곧바로 실패 길로 간다 — 고리를 끊고 ACallback(False) 를 부르는 곳이 거기다.
  LHttpConnectionObj._ResponseTurn(FSeq,
    procedure
    begin
      LSender(LHttpConnection, not LHttpConnectionObj.FRespClosed);
    end);
end;

procedure THttpResponse._Send(const AHeaderSource,
  ABodySource: THttpChunkDataFunc;
  const ACallback: TConnectionCallback);
var
  LHeaderDone: Boolean;
  LNoBody: Boolean;
begin
  LHeaderDone := False;

  // 주의: <b>여기가 소켓 전송의 유일한 길목이다</b> — 메모리(_SendDirect)·스트림·파일·
  //   청크(_SendChunked)·압축이 전부 이 오버로드를 탄다. 그래서 HEAD 의 본문 억제를
  //   여기 한 곳에만 둔다(경로마다 넣으면 새 경로가 생길 때 조용히 빠진다).
  //   헤더는 손대지 않는다 — GET 과 같은 Content-Length 를 내보내는 것이 규격이다
  //   (_IsHeadRequest 주석 참조).
  //   주의: 1xx·204·304 도 같은 이유로 본문을 막는다 — 규격이 "내용을 담을 수 없다"고 정한
  //     응답이라, 실어 보내면 HEAD 와 똑같이 킵얼라이브가 어긋난다(_IsContentlessStatus).
  LNoBody := _IsHeadRequest or _IsContentlessStatus;

  _Send(
    function(const AData: PPointer; const ACount: PNativeInt): Boolean
    begin
      if not LHeaderDone then
      begin
        LHeaderDone := True;
        Result := Assigned(AHeaderSource) and AHeaderSource(AData, ACount);
      end else
      begin
        Result := (not LNoBody) and Assigned(ABodySource) and ABodySource(AData, ACount);
      end;
    end,
    ACallback);
end;

procedure THttpResponse._SendBody(const ACodec: IHttpContentCodec;
  const AChunkSource: THttpChunkDataFunc;
  const ACallback: TConnectionCallback);
var
  LEncoder: IHttpContentEncoder;
begin
  if (ACodec = nil) then
  begin
    _SendChunked(AChunkSource, ACallback);
    Exit;
  end;

  // 압축 방식을 반환
  FHeader[HEADER_CONTENT_ENCODING] := ACodec.Encoding;

  // 캐시 서버에 Accept-Encoding 필드의 내용에 따라 서로 다른 버전을 각각 캐시하도록 명확히 알립니다
  FHeader[HEADER_VARY] := HEADER_ACCEPT_ENCODING;

  LEncoder := ACodec.CreateEncoder(AChunkSource);
  if (LEncoder = nil) then
  begin
    _SendChunked(AChunkSource, ACallback);
    Exit;
  end;

  _SendChunked(
    // CHUNK
    function(const AData: PPointer; const ACount: PNativeInt): Boolean
    begin
      Result := LEncoder.Read(AData, ACount);
    end,
    // CALLBACK
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      LEncoder := nil;

      if Assigned(ACallback) then
        ACallback(AConnection, ASuccess);
    end);
end;

procedure THttpResponse._SendDirect(const ABody: Pointer;
  const ACount: NativeInt; const ACallback: TConnectionCallback);
{
HTTP 헤더\r\n\r\n
내용
}
var
  P: PByte;
  LSize: NativeInt;
  LHeaderBytes: TBytes;
begin

  P := ABody;
  LSize := ACount;

  _Send(
    // HEADER
    function(const AData: PPointer; const ACount: PNativeInt): Boolean
    begin
      LHeaderBytes := _CreateHeader(LSize, False);

      AData^ := @LHeaderBytes[0];
      ACount^ := Length(LHeaderBytes);

      Result := (ACount^ > 0);
    end,
    // BODY
    function(const AData: PPointer; const ACount: PNativeInt): Boolean
    begin
      AData^ := P;
      ACount^ := Min(LSize, SND_BUF_SIZE);
      Result := (ACount^ > 0);

      if (LSize > SND_BUF_SIZE) then
      begin
        Inc(P, SND_BUF_SIZE);
        Dec(LSize, SND_BUF_SIZE);
      end else
      begin
        LSize := 0;
        P := nil;
      end;
    end,
    // CALLBACK
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      LHeaderBytes := nil;

      if Assigned(ACallback) then
        ACallback(AConnection, ASuccess);
    end);
end;

procedure THttpResponse._SendDirect(const ABody; const ACount: NativeInt;
  const ACallback: TConnectionCallback);
begin
  _SendDirect(@ABody, ACount, ACallback);
end;

procedure THttpResponse._SendDirect(const ABody: TStream;
  const AOffset, ACount: Int64; const ACallback: TConnectionCallback);
var
  LOffset, LCount: Int64;
  LBody: TStream;
  LHeaderBytes, LBuffer: TBytes;
begin
  if (ABody = nil) then
  begin
    _SendDirect(nil, 0, ACallback);
    Exit;
  end;

  LOffset := AOffset;
  LCount := ACount;
  THttpUtils.AdjustOffsetCount(ABody.Size, LOffset, LCount);

  if (ABody is TCustomMemoryStream) then
  begin
    _SendDirect((PByte(TCustomMemoryStream(ABody).Memory) + LOffset)^, LCount, ACallback);
    Exit;
  end;

  LBody := ABody;
  LBody.Position := LOffset;

  SetLength(LBuffer, SND_BUF_SIZE);

  _Send(
    // HEADER
    function(const AData: PPointer; const ACount: PNativeInt): Boolean
    begin
      LHeaderBytes := _CreateHeader(LCount, False);

      AData^ := @LHeaderBytes[0];
      ACount^ := Length(LHeaderBytes);

      Result := (ACount^ > 0);
    end,
    // BODY
    function(const AData: PPointer; const ACount: PNativeInt): Boolean
    begin
      if (LCount <= 0) then Exit(False);

      AData^ := @LBuffer[0];
      ACount^ := LBody.Read(LBuffer[0], Min(LCount, SND_BUF_SIZE));

      Result := (ACount^ > 0);

      if Result then
        Dec(LCount, ACount^);
    end,
    // CALLBACK
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      LHeaderBytes := nil;
      LBuffer := nil;

      if Assigned(ACallback) then
        ACallback(AConnection, ASuccess);
    end);
end;

procedure THttpResponse._SendDirect(const ABody: TStream;
  const ACallback: TConnectionCallback);
begin
  _SendDirect(ABody, 0, 0, ACallback);
end;

procedure THttpResponse.SendStatus(const AStatusCode: Integer;
  const ADescription: string; const ACallback: TConnectionCallback);
begin
  SetStatusCode(AStatusCode);
  // 주의: 상태 설명은 HTML 이 아니다 — text/html 로 내보내면 설명에 섞인 요청 조각이
  //   브라우저에서 스크립트로 해석된다. 형식 추측(sniffing)도 막는다.
  if (GetContentType = '') then
  begin
    SetContentType('text/plain; charset=utf-8');
  end;

  if (FHeader['X-Content-Type-Options'] = '') then
  begin
    FHeader['X-Content-Type-Options'] := 'nosniff';
  end;

  Send(ADescription, ACallback);
end;

procedure THttpResponse.SendStatus(const AStatusCode: Integer;
  const ACallback: TConnectionCallback);
begin
  SendStatus(AStatusCode, THttpUtils.GetHttpStatusText(AStatusCode), ACallback);
end;

end.
