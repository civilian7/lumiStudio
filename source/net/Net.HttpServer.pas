{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.HttpServer;

{ 풀 기능 HTTP 서버 유닛: 린 코어(Net.HttpServer.Base) + 라우팅 + 미들웨어 +
  정적파일 + 세션. 라우팅이 필요 없는 파생은 Net.HttpServer.Base 만 use 한다. }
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
  Net.Acl,
  Net.Server,
  Net.HttpParams,
  Net.HttpUtils,
  Net.HttpCompress,
  Net.HttpParser,

  System.Hash,
  System.RegularExpressionsCore,
  System.SyncObjsExt,
  Net.HttpServer.Base;
type

  IHttpServer = interface;

  THttpRouter = class;
  THttpServer = class;

  /// <summary>
  ///   라우터 인터페이스
  /// </summary>
  IHttpRouter = interface
  ['{2B095450-6A5D-450F-8DCD-6911526C733F}']
    /// <summary>라우터가 매칭하는 HTTP 메서드(<c>*</c> 는 전체).</summary>
    function  GetMethod: string;
    /// <summary>라우터가 매칭하는 경로 패턴.</summary>
    function  GetPath: string;

    /// <summary>라우터 익명 함수를 호출한다.</summary>
    procedure Execute(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean);
    /// <summary>메서드와 경로가 모두 맞는지 본다. 맞으면 경로 매개변수를 <c>ARequest.Params</c> 에 채운다.</summary>
    function  IsMatch(const ARequest: IHttpRequest): Boolean;

    /// <summary>메서드는 보지 않고 <b>경로만</b> 맞는지 본다.</summary>
    /// <param name="ARequest">검사할 요청.</param>
    /// <returns>경로가 맞으면 True(메서드가 달라도 True).</returns>
    /// <remarks>
    ///   주의: <b>405 를 만들기 위해 있다.</b> 「경로는 있는데 메서드가 없다」와 「경로가 없다」를
    ///   가르려면 경로만 맞춰 보는 수단이 필요하다.
    ///   주의: <b>바깥에서 이 판정을 흉내 내면 안 된다</b> — <c>:param</c>·정규식·catch-all 이
    ///   섞여 있어 재구현은 <b>실제 라우팅과 조용히 어긋난다</b>. 그래서 라우터가 자기 매처를
    ///   그대로 노출한다.
    ///   주의: <see cref="IsMatch"/> 와 같이 <c>ARequest.Params</c> 를 채우는 <b>부작용이 있다</b>.
    ///   응답을 만들지 않는 조회에만 쓴다.
    /// </remarks>
    function  IsMatchPath(const ARequest: IHttpRequest): Boolean;

    /// <summary>매칭 메서드.</summary>
    property Method: string read GetMethod;
    /// <summary>매칭 경로 패턴.</summary>
    property Path: string read GetPath;
  end;
  THttpRouters = TList<IHttpRouter>;

  /// <summary>
  ///   라우터/미들웨어 전용 스레드 안전 컬렉션.
  /// </summary>
  /// <remarks>
  ///   리스트 + RW 락 + COW(copy-on-write) 스냅샷을 한 클래스로 캡슐화한다.
  ///   - 변경(Add/Remove/Clear)은 write 락 안에서 수행하고 즉시 스냅샷을 갱신
  ///   - 읽기(Snapshot)는 짧은 read 락으로 불변 스냅샷 참조만 복사(요소 복사 없음)
  ///   - Update(콜백)는 외부 일괄 변경을 write 락 스코프 안에서 자체완결 처리(누수된
  ///     Lock/Unlock 쌍 대체: 언락 누락 불가, 예외 안전)
  ///   순서가 매칭 우선순위이고 method/path 중복(미들웨어)이 가능하므로 맵이 아닌 리스트 기반
  /// </remarks>
  THttpRouteList = class
  private
    FList: THttpRouters;
    FLock: IReadWriteLock;
    FSnapshot: TArray<IHttpRouter>;

    procedure UpdateSnapshot; inline;   // write 락 보유 상태에서 호출
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>라우터(또는 미들웨어)를 목록 끝에 추가하고 스냅샷을 갱신한다.</summary>
    procedure Add(const ARouter: IHttpRouter);
    /// <summary>메서드와 경로가 같은 항목을 모두 제거한다.</summary>
    procedure Remove(const AMethod, APath: string);
    /// <summary>모든 항목을 제거한다.</summary>
    procedure Clear;
    /// <summary>매칭 반복용 불변 스냅샷(요청 핫패스, 무복사)</summary>
    function Snapshot: TArray<IHttpRouter>;
    /// <summary>원자적 일괄 변경: write 락 안에서 콜백 실행 후 스냅샷 갱신(예외 안전,
    ///   언락 누락 불가). 인자 리스트는 콜백 스코프 안에서만 유효.</summary>
    procedure Update(const AProc: TProc<THttpRouters>);
  end;

  /// <summary>라우터 컬렉션</summary>
  THttpRouterList = class(THttpRouteList);

  /// <summary>미들웨어 컬렉션</summary>
  THttpMiddlewareList = class(THttpRouteList);

  THttpRouterProc = reference to procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean);

  /// <summary>HTTP 서버 인터페이스. 소켓·SSL 표면과 라우팅·미들웨어·세션을 함께 제공한다.</summary>
  IHttpServer = interface(IHttpServerCore)
  ['{224D16AA-317C-435E-9C2E-92868E578DB3}']
    // 소켓/SSL 서버 표면(IHttpServerCore 는 소켓-프리 유지를 위해 IServer 를 상속하지 않으므로,
    //   풀 서버 인터페이스에서 데모/사용자 코드 호환을 위해 다시 노출한다. 구상 THttpServer 가
    //   TServer/TSslSocket 에서 상속받아 충족한다)
    /// <summary>SSL 사용 여부.</summary>
    function  GetSsl: Boolean;
    /// <summary>메모리 버퍼의 인증서를 설정한다.</summary>
    procedure SetCertificate(const ACertBuf: Pointer; const ACertBufSize: Integer); overload;
    /// <summary>인증서 문자열을 설정한다.</summary>
    procedure SetCertificate(const ACertStr: string); overload;
    /// <summary>인증서 파일 경로를 설정한다.</summary>
    procedure SetCertificateFile(const ACertFile: string);
    /// <summary>메모리 버퍼의 개인 키를 설정한다.</summary>
    procedure SetPrivateKey(const APKeyBuf: Pointer; const APKeyBufSize: Integer); overload;
    /// <summary>개인 키 문자열을 설정한다.</summary>
    procedure SetPrivateKey(const APKeyStr: string); overload;
    /// <summary>개인 키 파일 경로를 설정한다.</summary>
    procedure SetPrivateKeyFile(const APKeyFile: string);
    /// <summary>바인드 주소를 돌려준다.</summary>
    function  GetAddr: string;
    /// <summary>바인드 주소를 설정한다.</summary>
    procedure SetAddr(const Value: string);
    /// <summary>listen 포트를 돌려준다.</summary>
    function  GetPort: Word;
    /// <summary>listen 포트를 설정한다.</summary>
    procedure SetPort(const Value: Word);
    /// <summary>서버 실행 여부를 돌려준다.</summary>
    function  GetActive: Boolean;
    /// <summary>서버를 시작하거나 정지한다.</summary>
    procedure SetActive(const Value: Boolean);
    /// <summary>하트비트 옵션을 돌려준다.</summary>
    function  GetHeartbeat: THeartbeatOptions;
    /// <summary>접근 제어 목록을 돌려준다.</summary>
    function  GetAcl: TIpAcl;
    /// <summary>연결 시간 초과 이벤트를 돌려준다.</summary>
    function  GetOnConnectionTimeout: TConnTimeoutEvent;
    /// <summary>연결 시간 초과 이벤트를 설정한다.</summary>
    procedure SetOnConnectionTimeout(const AValue: TConnTimeoutEvent);
    /// <summary>연결 거부 이벤트를 돌려준다.</summary>
    function  GetOnConnectionRejected: TConnRejectedEvent;
    /// <summary>연결 거부 이벤트를 설정한다.</summary>
    procedure SetOnConnectionRejected(const AValue: TConnRejectedEvent);
    /// <summary>지정한 주소와 포트에서 listen 하고 서버 객체를 돌려준다.</summary>
    function  Listen(const AAddr: string; const APort: Word): IServer; overload;
    /// <summary>서버를 시작한다. <c>ACallback</c> 으로 시작 결과를 받을 수 있다.</summary>
    procedure Start(const ACallback: TListenCallback = nil);
    /// <summary>서버를 정지한다.</summary>
    procedure Stop;

    /// <summary>SSL 사용 여부(읽기 전용).</summary>
    property Ssl: Boolean read GetSsl;
    /// <summary>바인드 주소.</summary>
    property Addr: string read GetAddr write SetAddr;
    /// <summary>listen 포트.</summary>
    property Port: Word read GetPort write SetPort;
    /// <summary>서버 실행 여부. 쓰면 시작하거나 정지한다.</summary>
    property Active: Boolean read GetActive write SetActive;
    /// <summary>하트비트 옵션(읽기 전용).</summary>
    property Heartbeat: THeartbeatOptions read GetHeartbeat;
    /// <summary>접근 제어 목록(읽기 전용).</summary>
    property Acl: TIpAcl read GetAcl;
    /// <summary>연결 시간 초과 이벤트.</summary>
    property OnConnectionTimeout: TConnTimeoutEvent read GetOnConnectionTimeout write SetOnConnectionTimeout;
    /// <summary>연결 거부 이벤트.</summary>
    property OnConnectionRejected: TConnRejectedEvent read GetOnConnectionRejected write SetOnConnectionRejected;

    /// <summary>세션 관리 인터페이스를 돌려준다.</summary>
    function GetSessions: ISessions;
    /// <summary>세션 ID 쿠키 이름을 돌려준다.</summary>
    function GetSessionIDCookieName: string;
    /// <summary>세션 관리 인터페이스를 설정한다.</summary>
    procedure SetSessions(const Value: ISessions);
    /// <summary>세션 ID 쿠키 이름을 설정한다.</summary>
    procedure SetSessionIDCookieName(const Value: string);

    /// <summary>
    ///   라우터 객체를 생성합니다
    /// </summary>
    /// <param name="AMethod">
    ///   요청 방식
    /// </param>
    /// <param name="APath">
    ///   요청 경로
    /// </param>
    /// <param name="ARouterProc">
    ///   라우터 익명 함수
    /// </param>
    function CreateRouter(const AMethod, APath: string; const ARouterProc: THttpRouterProc): IHttpRouter;

    /// <summary>
    ///   미들웨어를 등록합니다
    /// </summary>
    /// <param name="AMethod">
    ///   요청 방식
    /// </param>
    /// <param name="APath">
    ///   요청 경로
    /// </param>
    /// <param name="AMiddlewareProc">
    ///   미들웨어 처리 익명 함수. 처리 함수 실행이 끝난 뒤 AHandled=False이면 이후 매칭되는 미들웨어 및 라우터가 계속 실행되고,
    ///   그렇지 않으면 이후 매칭되는 미들웨어 및 라우터는 실행되지 않습니다
    /// </param>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       미들웨어는 등록된 순서대로 엄격하게 호출됩니다
    ///     </item>
    ///     <item>
    ///       미들웨어는 라우터보다 먼저 실행됩니다
    ///     </item>
    ///   </list>
    /// </remarks>
    function Use(const AMethod, APath: string; const AMiddlewareProc: THttpRouterProc): IHttpServer; overload;

    /// <summary>
    ///   미들웨어를 등록합니다
    /// </summary>
    /// <param name="APath">
    ///   요청 경로
    /// </param>
    /// <param name="AMiddlewareProc">
    ///   미들웨어 처리 익명 함수. 처리 함수 실행이 끝난 뒤 AHandled=False이면 이후 매칭되는 미들웨어 및 라우터가 계속 실행되고,
    ///   그렇지 않으면 이후 매칭되는 미들웨어 및 라우터는 실행되지 않습니다
    /// </param>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       미들웨어는 등록된 순서대로 엄격하게 호출됩니다
    ///     </item>
    ///     <item>
    ///       미들웨어는 라우터보다 먼저 실행됩니다
    ///     </item>
    ///   </list>
    /// </remarks>
    function Use(const APath: string; const AMiddlewareProc: THttpRouterProc): IHttpServer; overload;

    /// <summary>
    ///   미들웨어를 등록합니다
    /// </summary>
    /// <param name="AMiddlewareProc">
    ///   미들웨어 처리 익명 함수. 처리 함수 실행이 끝난 뒤 AHandled=False이면 이후 매칭되는 미들웨어 및 라우터가 계속 실행되고,
    ///   그렇지 않으면 이후 매칭되는 미들웨어 및 라우터는 실행되지 않습니다
    /// </param>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       미들웨어는 등록된 순서대로 엄격하게 호출됩니다
    ///     </item>
    ///     <item>
    ///       미들웨어는 라우터보다 먼저 실행됩니다
    ///     </item>
    ///   </list>
    /// </remarks>
    function Use(const AMiddlewareProc: THttpRouterProc): IHttpServer; overload;

    /// <summary>
    ///   라우터(요청 처리 함수)를 등록합니다
    /// </summary>
    /// <param name="AMethod">
    ///   요청 방식, GET/POST/PUT/DELETE 등, 정규식 지원, *는 모든 요청 방식을 처리함을 의미합니다
    /// </param>
    /// <param name="APath">
    ///   요청 경로, 정규식 지원, *는 모든 요청 경로를 처리함을 의미합니다,<br />예:
    ///   /path/:param1/:param2(\d+)|/path/:param
    /// </param>
    /// <param name="ARouterProc">
    ///   라우터 처리 익명 함수
    /// </param>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       라우터는 등록된 순서대로 엄격하게 호출됩니다. 따라서 AMethod=*,
    ///       APath=*인 라우터를 등록한 이후에 등록된 다른 라우터는 호출되지 않습니다. 그러므로 "* 라우터"는 맨 마지막에 등록하기를 강력히 권장합니다.
    ///     </item>
    ///     <item>
    ///       라우터에서의 정규식 사용법은 node.js express와 동일합니다
    ///     </item>
    ///   </list>
    /// </remarks>
    function Route(const AMethod, APath: string; const ARouterProc: THttpRouterProc): IHttpServer;

    /// <summary>
    ///   GET 라우터(요청 처리 함수)를 등록합니다
    /// </summary>
    /// <param name="APath">
    ///   요청 경로, 정규식 지원, *는 모든 요청 경로를 처리함을 의미합니다,<br />예:
    ///   /path/:param1/:param2(\d+)|/path/:param
    /// </param>
    /// <param name="ARouterProc">
    ///   라우터 처리 익명 함수
    /// </param>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       라우터는 등록된 순서대로 엄격하게 호출됩니다. 따라서 AMethod=*,
    ///       APath=*인 라우터를 등록한 이후에 등록된 다른 라우터는 호출되지 않습니다. 그러므로 "* 라우터"는 맨 마지막에 등록하기를 강력히 권장합니다.
    ///     </item>
    ///     <item>
    ///       라우터에서의 정규식 사용법은 node.js express와 동일합니다
    ///     </item>
    ///   </list>
    /// </remarks>
    function Get(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;

    /// <summary>
    ///   PUT 라우터(요청 처리 함수)를 등록합니다
    /// </summary>
    /// <param name="APath">
    ///   요청 경로, 정규식 지원, *는 모든 요청 경로를 처리함을 의미합니다,<br />예:
    ///   /path/:param1/:param2(\d+)|/path/:param
    /// </param>
    /// <param name="ARouterProc">
    ///   라우터 처리 익명 함수
    /// </param>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       라우터는 등록된 순서대로 엄격하게 호출됩니다. 따라서 AMethod=*,
    ///       APath=*인 라우터를 등록한 이후에 등록된 다른 라우터는 호출되지 않습니다. 그러므로 "* 라우터"는 맨 마지막에 등록하기를 강력히 권장합니다.
    ///     </item>
    ///     <item>
    ///       라우터에서의 정규식 사용법은 node.js express와 동일합니다
    ///     </item>
    ///   </list>
    /// </remarks>
    function Put(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;

    /// <summary>
    ///   POST 라우터(요청 처리 함수)를 등록합니다
    /// </summary>
    /// <param name="APath">
    ///   요청 경로, 정규식 지원, *는 모든 요청 경로를 처리함을 의미합니다,<br />예:
    ///   /path/:param1/:param2(\d+)|/path/:param
    /// </param>
    /// <param name="ARouterProc">
    ///   라우터 처리 익명 함수
    /// </param>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       라우터는 등록된 순서대로 엄격하게 호출됩니다. 따라서 AMethod=*,
    ///       APath=*인 라우터를 등록한 이후에 등록된 다른 라우터는 호출되지 않습니다. 그러므로 "* 라우터"는 맨 마지막에 등록하기를 강력히 권장합니다.
    ///     </item>
    ///     <item>
    ///       라우터에서의 정규식 사용법은 node.js express와 동일합니다
    ///     </item>
    ///   </list>
    /// </remarks>
    function Post(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;

    /// <summary>
    ///   DELETE 라우터(요청 처리 함수)를 등록합니다
    /// </summary>
    /// <param name="APath">
    ///   요청 경로, 정규식 지원, *는 모든 요청 경로를 처리함을 의미합니다,<br />예:
    ///   /path/:param1/:param2(\d+)|/path/:param
    /// </param>
    /// <param name="ARouterProc">
    ///   라우터 처리 익명 함수
    /// </param>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       라우터는 등록된 순서대로 엄격하게 호출됩니다. 따라서 AMethod=*,
    ///       APath=*인 라우터를 등록한 이후에 등록된 다른 라우터는 호출되지 않습니다. 그러므로 "* 라우터"는 맨 마지막에 등록하기를 강력히 권장합니다.
    ///     </item>
    ///     <item>
    ///       라우터에서의 정규식 사용법은 node.js express와 동일합니다
    ///     </item>
    ///   </list>
    /// </remarks>
    function Delete(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;

    /// <summary>
    ///   모든 요청 방식 라우터(요청 처리 함수)를 등록합니다
    /// </summary>
    /// <param name="APath">
    ///   요청 경로, 정규식 지원, *는 모든 요청 경로를 처리함을 의미합니다,<br />예:
    ///   /path/:param1/:param2(\d+)|/path/:param
    /// </param>
    /// <param name="ARouterProc">
    ///   라우터 처리 익명 함수
    /// </param>
    /// <remarks>
    ///   <list type="bullet">
    ///     <item>
    ///       라우터는 등록된 순서대로 엄격하게 호출됩니다. 따라서 AMethod=*,
    ///       APath=*인 라우터를 등록한 이후에 등록된 다른 라우터는 호출되지 않습니다. 그러므로 "* 라우터"는 맨 마지막에 등록하기를 강력히 권장합니다.
    ///     </item>
    ///     <item>
    ///       라우터에서의 정규식 사용법은 node.js express와 동일합니다
    ///     </item>
    ///   </list>
    /// </remarks>
    function All(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;

    /// <summary>
    ///   정적 파일 라우터를 등록합니다
    /// </summary>
    /// <param name="APath">
    ///   요청 경로
    /// </param>
    /// <param name="ALocalStaticDir">
    ///   정적 파일 디렉터리. 이 디렉터리 및 하위 디렉터리의 파일이 모두 정적 파일로 반환됩니다
    /// </param>
    function &Static(const APath, ALocalStaticDir: string): IHttpServer;

    /// <summary>
    ///   기본 인덱스 파일을 포함하는 정적 파일 라우터를 등록합니다
    /// </summary>
    /// <param name="APath">
    ///   요청 경로
    /// </param>
    /// <param name="ALocalDir">
    ///   기본 인덱스 파일을 포함하는 로컬 디렉터리
    /// </param>
    /// <param name="ADefIndexFiles">
    ///   기본 인덱스 파일. 순서대로 선택하며, 먼저 찾은 파일을 사용합니다
    /// </param>
    function Index(const APath, ALocalDir: string; const ADefIndexFiles: TArray<string>): IHttpServer;

    /// <summary>라우터 컬렉션을 돌려준다.</summary>
    function GetRouters: THttpRouteList;
    /// <summary>미들웨어 컬렉션을 돌려준다.</summary>
    function GetMiddlewares: THttpRouteList;

    /// <summary>이 경로에 등록된 메서드를 <c>Allow</c> 헤더 꼴로 모은다.</summary>
    /// <param name="ARequest">경로를 볼 요청.</param>
    /// <returns>예: <c>GET, HEAD, OPTIONS</c>. 경로 자체가 없으면 빈 문자열.</returns>
    /// <remarks>
    ///   주의: <b>매칭되지 않은 요청에 405 를 내려는 앱이 쓴다.</b> <c>OnRequest</c> 훅은
    ///   디스패처의 기본 응답보다 <b>먼저</b> 불리므로, 거기서 자기 형식(problem+json 등)으로
    ///   답하려면 «경로는 있는데 메서드만 다른가»를 스스로 물어볼 수단이 필요하다.
    ///   주의: <b>바깥에서 이 판정을 흉내 내면 안 된다</b> — <c>:param</c>·정규식 경로가 섞여
    ///   있어 재구현은 실제 라우팅과 조용히 어긋난다.
    /// </remarks>
    function AllowedMethods(const ARequest: IHttpRequest): string;

    // 라우터/미들웨어의 삭제·일괄변경·스냅샷 등 관리 연산은 자체완결 컬렉션
    // (THttpRouteList: Add/Remove/Clear/Snapshot/Update)에 있다. 서버는 등록 슈가
    // (Get/Post/Route/Use 등)만 제공하고, 그 외 관리는 Routers/Middlewares 로 위임한다.
    //   예) Server.Routers.Remove(m, p) / Server.Routers.Clear / Server.Middlewares.Update(...)

    // 코어 프로퍼티(StoragePath/AutoDeleteFiles/MaxHeaderSize/MaxPostDataSize/
    // Compressible/MinCompressSize/OnRequest*)는 IHttpServerCore 에서 상속

    /// <summary>
    ///   라우터 컬렉션(자체완결: Add/Remove/Clear/Snapshot/Update). 서버가 소유하므로 Free 금지.
    /// </summary>
    /// <remarks>등록은 Get/Post/Route 등 슈가를 권장. 삭제/일괄변경/스냅샷은 이 컬렉션으로.</remarks>
    property Routers: THttpRouteList read GetRouters;

    /// <summary>
    ///   미들웨어 컬렉션(자체완결). 서버가 소유하므로 Free 금지.
    /// </summary>
    /// <remarks>등록은 Use 슈가를 권장. 삭제/일괄변경/스냅샷은 이 컬렉션으로.</remarks>
    property Middlewares: THttpRouteList read GetMiddlewares;

    /// <summary>
    ///   Sessions 인터페이스 객체
    /// </summary>
    /// <remarks>
    ///   이를 통해 모든 Session을 관리하며, 설정하지 않으면 Session 기능이 활성화되지 않습니다
    /// </remarks>
    property Sessions: ISessions read GetSessions write SetSessions;

    /// <summary>
    ///   <para>
    ///     SessionID가 Cookie에 저장될 때의 이름
    ///   </para>
    /// </summary>
    /// <remarks>
    ///   비어 있게 설정하면 Session 기능이 활성화되지 않습니다
    /// </remarks>
    property SessionIDCookieName: string read GetSessionIDCookieName write SetSessionIDCookieName;
  end;

  /// <summary>경로 패턴을 세그먼트 매처 또는 정규식으로 컴파일해 요청과 맞춰 보는 라우터.</summary>
  THttpRouter = class(TInterfacedObject, IHttpRouter)
  private type
    TSegKind = (skLiteral, skParam, skCatchAll);
    TSeg = record
      Kind: TSegKind;
      Text: string;   // 리터럴 값 또는 파라미터 이름
    end;
  private
    FMethod, FPath: string;
    FRouterProc: THttpRouterProc;
    FMethodPattern, FPathPattern: string;
    FPathParamKeys: TArray<string>;
    FMethodRegEx, FPathRegEx: TPerlRegEx;
    FRegExLock: ILockable;
    // 무락 세그먼트 매처(정규식 제약 없는 :param/catch-all 경로). 불가하면 정규식 폴백.
    FFastSegs: TArray<TSeg>;
    FFastPlan: Boolean;
    FFastCatchAll: Boolean;

    function MakeMethodPattern(const AMethod: string): string;
    function MakePathPattern(const APath: string; var AKeys: TArray<string>): string;
    function BuildFastPlan: Boolean;
    function MatchFastPath(const ARequest: IHttpRequest): Boolean;
    /// <summary>경로 매칭 본체. <c>Params</c> 를 지우지 않는다(호출자가 정한다).</summary>
    function DoMatchPath(const ARequest: IHttpRequest): Boolean;
    procedure RemakePattern;

    function GetMethod: string;
    function GetPath: string;
  public
    constructor Create(const AMethod, APath: string; const ARouterProc: THttpRouterProc);
    destructor Destroy; override;

    /// <summary>메서드와 경로가 모두 맞는지 본다. 맞으면 경로 매개변수를 <c>ARequest.Params</c> 에 채운다.</summary>
    function IsMatch(const ARequest: IHttpRequest): Boolean;
    /// <summary>경로만 맞는지 본다(메서드는 보지 않는다).</summary>
    /// <remarks>
    ///   <c>ARequest.Params</c> 를 비운 뒤 채우므로 응답을 만들지 않는 조회에만 쓴다.
    /// </remarks>
    function IsMatchPath(const ARequest: IHttpRequest): Boolean;
    /// <summary>라우터 익명 함수를 호출한다.</summary>
    procedure Execute(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean);
  end;

  /// <summary>
  ///   트랜스포트 무관 디스패치 호스트. 라우터/미들웨어/세션을 보유하고
  ///   완성된 요청/응답 쌍을 받아 디스패치한다(세션→미들웨어→라우터→OnRequest→404).
  ///   IOCP·http.sys 서버가 공유한다.
  /// </summary>
  THttpDispatcher = class
  private
    FRouters: THttpRouterList;
    FMiddlewares: THttpMiddlewareList;
    FSessions: ISessions;
    FSessionIDCookieName: string;

    procedure ApplySession(const ARequest: IHttpRequest; const AResponse: IHttpResponse);
    function  RunMiddlewares(const ARequest: IHttpRequest; const AResponse: IHttpResponse): Boolean;
    function  RunRouters(const ARequest: IHttpRequest; const AResponse: IHttpResponse): Boolean;
    function  RegisterMiddleware(const AMethod, APath: string; const AProc: THttpRouterProc): THttpDispatcher;
    function  RegisterRouter(const AMethod, APath: string; const AProc: THttpRouterProc): THttpDispatcher;

    /// <summary>이 경로에 등록된 메서드를 <c>Allow</c> 헤더 꼴로 모은다.</summary>
    /// <param name="ARequest">경로를 볼 요청.</param>
    /// <returns>예: <c>GET, HEAD, OPTIONS</c>. 경로 자체가 없으면 빈 문자열.</returns>
    /// <remarks>
    ///   주의: <c>*</c> 나 정규식으로 등록된 라우터의 메서드는 <b>빼고</b> 센다 — <c>Allow</c> 에
    ///   <c>*</c> 를 적을 수는 없고, 정규식을 풀어 쓸 수도 없다. <c>'GET|HEAD'</c> 처럼
    ///   <b>대안 나열</b>인 경우만 갈라서 담는다(우리가 실제로 쓰는 형태다).
    ///   주의: <c>OPTIONS</c> 는 아래에서 우리가 직접 답하므로 목록에 늘 넣는다.
    /// </remarks>
    function  AllowedMethods(const ARequest: IHttpRequest): string;

    /// <summary>아무 라우터도 매칭되지 않았을 때의 응답을 만든다.</summary>
    /// <param name="ARequest">요청.</param>
    /// <param name="AResponse">응답.</param>
    /// <remarks>
    ///   주의: <b>경로가 있고 메서드만 다르면 404 가 아니라 405 다</b>(RFC 9110 §15.5.6).
    ///   404 를 주면 클라이언트는 «오타를 냈나»를 «메서드를 잘못 썼다»와 구별하지 못한다.
    ///   규격은 405 에 <c>Allow</c> 를 <b>반드시 붙이라</b>고 정한다 — 그것이 없으면 405 는
    ///   "틀렸다"만 말하고 "무엇이 맞는지"는 말하지 않는 답이 된다.
    ///   주의: <c>OPTIONS</c> 는 여기서 <c>204 + Allow</c> 로 답한다(§9.3.7). 라우터를 따로
    ///   등록하지 않아도 되는 편이 낫다 — 경로마다 손으로 붙이면 반드시 빠지는 곳이 생긴다.
    /// </remarks>
    procedure SendNotMatched(const ARequest: IHttpRequest; const AResponse: IHttpResponse);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>완성된 요청/응답을 디스패치한다. ACore 는 OnRequest 폴백/예외 통지/코어 설정에 사용.</summary>
    procedure Dispatch(const ARequest: IHttpRequest; const AResponse: IHttpResponse; const ACore: IHttpServerCore); reintroduce;

    /// <summary>라우터 객체를 만든다. 등록하지는 않는다.</summary>
    function CreateRouter(const AMethod, APath: string; const AProc: THttpRouterProc): IHttpRouter;
    /// <summary>지정한 메서드와 경로에 라우터를 등록한다.</summary>
    function Route(const AMethod, APath: string; const AProc: THttpRouterProc): THttpDispatcher;
    /// <summary>GET 라우터를 등록한다.</summary>
    function Get(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
    /// <summary>POST 라우터를 등록한다.</summary>
    function Post(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
    /// <summary>PUT 라우터를 등록한다.</summary>
    function Put(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
    /// <summary>DELETE 라우터를 등록한다.</summary>
    function Delete(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
    /// <summary>모든 메서드(<c>*</c>)에 대한 라우터를 등록한다.</summary>
    function All(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
    /// <summary>지정한 메서드와 경로에 미들웨어를 등록한다.</summary>
    function Use(const AMethod, APath: string; const AProc: THttpRouterProc): THttpDispatcher; overload;
    /// <summary>모든 메서드의 지정 경로에 미들웨어를 등록한다.</summary>
    function Use(const APath: string; const AProc: THttpRouterProc): THttpDispatcher; overload;
    /// <summary>모든 요청에 대한 미들웨어를 등록한다.</summary>
    function Use(const AProc: THttpRouterProc): THttpDispatcher; overload;
    function &Static(const APath, ALocalStaticDir: string): THttpDispatcher;
    /// <summary>지정 경로 아래에서 로컬 디렉터리의 기본 인덱스 파일을 서빙하는 미들웨어를 등록한다.</summary>
    function Index(const APath, ALocalDir: string; const ADefIndexFiles: TArray<string>): THttpDispatcher;

    /// <summary>라우터 컬렉션.</summary>
    property Routers: THttpRouterList read FRouters;
    /// <summary>미들웨어 컬렉션.</summary>
    property Middlewares: THttpMiddlewareList read FMiddlewares;
    /// <summary>세션 관리 인터페이스.</summary>
    property Sessions: ISessions read FSessions write FSessions;
    /// <summary>세션 ID 쿠키 이름.</summary>
    property SessionIDCookieName: string read FSessionIDCookieName write FSessionIDCookieName;
  end;

  // 풀 기능 HTTP 서버: 린 코어 + 라우팅 + 미들웨어 + 정적파일 + 세션 (편의 슈퍼셋).
  /// <summary>풀 기능 HTTP 서버. 라우팅·미들웨어·정적 파일·세션은 디스패처에 위임한다.</summary>
  THttpServer = class(THttpServerBase, IHttpServer)
  private
    FDispatcher: THttpDispatcher;
  protected
    function GetSessions: ISessions;
    function GetSessionIDCookieName: string;
    procedure SetSessions(const Value: ISessions);
    procedure SetSessionIDCookieName(const Value: string);
  protected
    function  CreateRouter(const AMethod, APath: string; const ARouterProc: THttpRouterProc): IHttpRouter; virtual;

    procedure DoOnRequest(const AConnection: IHttpConnection); override;
  public
    constructor Create(const AIoThreads: Integer; const ASsl: Boolean); override;
    destructor Destroy; override;

    /// <summary>모든 메서드(<c>*</c>)에 대한 라우터를 등록한다.</summary>
    function  All(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
    /// <summary>DELETE 라우터를 등록한다.</summary>
    function  Delete(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
    /// <summary>GET 라우터를 등록한다.</summary>
    function  Get(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
    /// <summary>POST 라우터를 등록한다.</summary>
    function  Post(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
    /// <summary>PUT 라우터를 등록한다.</summary>
    function  Put(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
    /// <summary>지정한 메서드와 경로에 라우터를 등록한다.</summary>
    function  Route(const AMethod, APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
    /// <summary>지정한 메서드와 경로에 미들웨어를 등록한다.</summary>
    function  Use(const AMethod, APath: string; const AMiddlewareProc: THttpRouterProc): IHttpServer; overload;
    /// <summary>모든 메서드의 지정 경로에 미들웨어를 등록한다.</summary>
    function  Use(const APath: string; const AMiddlewareProc: THttpRouterProc): IHttpServer; overload;
    /// <summary>모든 요청에 대한 미들웨어를 등록한다.</summary>
    function  Use(const AMiddlewareProc: THttpRouterProc): IHttpServer; overload;
    function  &Static(const APath, ALocalStaticDir: string): IHttpServer;
    /// <summary>지정 경로 아래에서 로컬 디렉터리의 기본 인덱스 파일을 서빙한다.</summary>
    function  Index(const APath, ALocalDir: string; const ADefIndexFiles: TArray<string>): IHttpServer;
    /// <summary>라우터 컬렉션을 돌려준다.</summary>
    function  GetRouters: THttpRouteList;
    /// <summary>미들웨어 컬렉션을 돌려준다.</summary>
    function  GetMiddlewares: THttpRouteList;
    /// <summary>경로에 등록된 메서드를 <c>Allow</c> 헤더 꼴로 모은다. 디스패처에 위임한다.</summary>
    function  AllowedMethods(const ARequest: IHttpRequest): string;

    // 코어 프로퍼티(StoragePath/MaxHeaderSize/Compressible/OnRequest* 등)는 THttpServerBase 에서 상속
    /// <summary>라우터 컬렉션.</summary>
    property Routers: THttpRouteList read GetRouters;
    /// <summary>미들웨어 컬렉션.</summary>
    property Middlewares: THttpRouteList read GetMiddlewares;
    /// <summary>세션 관리 인터페이스.</summary>
    property Sessions: ISessions read GetSessions write SetSessions;
    /// <summary>세션 ID 쿠키 이름.</summary>
    property SessionIDCookieName: string read GetSessionIDCookieName write SetSessionIDCookieName;
  end;

implementation

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.Utils,
  Net.HttpRouter;


{ THttpRouter }

constructor THttpRouter.Create(const AMethod, APath: string; const ARouterProc: THttpRouterProc);
begin
  FMethod := AMethod;
  FPath := APath;
  FRouterProc := ARouterProc;

  FMethodRegEx := TPerlRegEx.Create;
  FMethodRegEx.Options := [preCaseLess];

  FPathRegEx := TPerlRegEx.Create;
  FPathRegEx.Options := [preCaseLess];

  FRegExLock := TSafeObject.Create;

  RemakePattern;
end;

destructor THttpRouter.Destroy;
begin
  FMethodRegEx.Free;
  FPathRegEx.Free;
  inherited;
end;

{ a * that is not already the end of .* stands for any text }
function ExpandWildcards(const APattern: string): string;
begin
  Result := '';
  for var I := 1 to Length(APattern) do
    if (APattern[I] = '*') and ((I = 1) or (APattern[I - 1] <> '.')) then
      Result := Result + '.*'
    else
      Result := Result + APattern[I];
end;

{ :name and :name(expression) become named groups; their names are added to AKeys }
function ExpandParameters(const APattern: string; var AKeys: TArray<string>): string;
begin
  Result := '';
  var Position := 1;
  while Position <= Length(APattern) do
  begin
    var Stop := Position + 1;
    if APattern[Position] = ':' then
      while (Stop <= Length(APattern)) and CharInSet(APattern[Stop], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Inc(Stop);
    if Stop = Position + 1 then
    begin
      Result := Result + APattern[Position];
      Inc(Position);
      Continue;
    end;

    var Key := Copy(APattern, Position + 1, Stop - Position - 1);
    var Capture := '([^\/\?]+)';
    Position := Stop;
    if (Position <= Length(APattern)) and (APattern[Position] = '(') then
    begin
      var Closing := Pos(')', APattern, Position);
      if Closing > 0 then
      begin
        Capture := Copy(APattern, Position, Closing - Position + 1);
        Position := Closing + 1;
      end;
    end;
    Result := Result + '(?P<' + Key + '>' + Capture + ')';
    AKeys := AKeys + [Key];
  end;
end;

function THttpRouter.MakeMethodPattern(const AMethod: string): string;
var
  LPattern: string;
begin
  LPattern := AMethod;

  // 와일드카드 *를 정규식으로 변환
  LPattern := ExpandWildcards(LPattern);

  if not LPattern.StartsWith('^', True) then
    LPattern := '^' + LPattern;
  if not LPattern.EndsWith('$') then
    LPattern := LPattern + '$';

  Result := LPattern;
end;

function THttpRouter.MakePathPattern(const APath: string;
  var AKeys: TArray<string>): string;
var
  LPattern: string;
  LKeys: TArray<string>;
begin
  LKeys := [];
  LPattern := APath;

  LPattern := '(?:' + LPattern + ')';

  // /( 를 /(?: 로 치환
  LPattern := LPattern.Replace('/(', '/(?:');

  // /. 를 \/\. 로 치환
  LPattern := LPattern.Replace('/', '\/').Replace('.', '\.');

  // :keyname 형태의 매개변수 이름을 추출
  // 매개변수 뒤에 정규식 한정자를 추가할 수 있습니다 :number(\d+), :word(\w+)
  LPattern := ExpandParameters(LPattern, LKeys);

  // 와일드카드 *를 정규식으로 변환
  LPattern := ExpandWildcards(LPattern);

  if not LPattern.StartsWith('^', True) then
    LPattern := '^' + LPattern;

  // 대상은 쿼리를 뗀 경로(ARequest.Path)다 — 후행 '/' 하나만 허용한다.
  // 주의: 디코드된 PathAndParams 에 쿼리 꼬리를 허용하는 패턴을 맞추면, 쿼리에 '/' 가 있을 때
  //   라우트가 404 가 되고 '/admin%3Fx'(디코드하면 '/admin?x')가 '/admin' 라우트에 걸린다 —
  //   경로로 판정하는 ACL 과 라우터가 서로 다른 경로를 보게 된다.
  if not LPattern.EndsWith('$') then
    LPattern := LPattern + '\/?$';

  AKeys := LKeys;
  Result := LPattern;
end;

function THttpRouter.BuildFastPlan: Boolean;
// FPath 를 무락 세그먼트 플랜으로 변환. 정규식 제약(:id(\d+)) 이나 중간 '*' 등이 있으면 False(정규식 폴백).
  function IsIdentName(const S: string): Boolean;
  begin
    Result := (S <> '');
    if Result then
      for var C in S do
        if not (CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '_'])) then Exit(False);
  end;

  function HasRegexMeta(const S: string): Boolean;
  begin
    for var C in S do
      if CharInSet(C, ['(', ')', '[', ']', '{', '}', '+', '?', '^', '$', '|', '\', '*', ':']) then
        Exit(True);
    Result := False;
  end;
var
  LParts: TArray<string>;
  LSeg: TSeg;
  LName, LCap: string;
  LParen, I: Integer;
begin
  FFastSegs := nil;
  FFastCatchAll := False;
  LParts := FPath.Split(['/']);

  for I := 0 to High(LParts) do
  begin
    var S := LParts[I];

    // 빈 세그먼트: 선두('/')는 리터럴, 말미(후행 '/')는 무시, 중간('//')은 폴백
    if (S = '') then
    begin
      if (I = High(LParts)) then Continue;   // 후행 슬래시
      if (I > 0) then Exit(False);           // 중간 빈 세그먼트
      LSeg.Kind := skLiteral; LSeg.Text := '';
      FFastSegs := FFastSegs + [LSeg];
      Continue;
    end;

    if S.Contains('?') then Exit(False);     // 쿼리 표기 포함 패턴 → 폴백

    // 전체 catch-all
    if (S = '*') then
    begin
      if (I <> High(LParts)) then Exit(False);   // '*' 는 말미에서만
      LSeg.Kind := skCatchAll; LSeg.Text := '';
      FFastSegs := FFastSegs + [LSeg];
      FFastCatchAll := True;
      Continue;
    end;

    if S.StartsWith(':') then
    begin
      LParen := S.IndexOf('(');
      if (LParen < 0) then
      begin
        LName := S.Substring(1);
        if not IsIdentName(LName) then Exit(False);
        LSeg.Kind := skParam; LSeg.Text := LName;
        FFastSegs := FFastSegs + [LSeg];
        Continue;
      end
      else
      begin
        // :name(...) — 말미의 catch-all((*)/(.*)) 만 지원, 그 외 정규식 제약은 폴백
        LName := S.Substring(1, LParen - 1);
        LCap := S.Substring(LParen);
        if (I = High(LParts)) and IsIdentName(LName) and ((LCap = '(*)') or (LCap = '(.*)')) then
        begin
          LSeg.Kind := skCatchAll; LSeg.Text := LName;
          FFastSegs := FFastSegs + [LSeg];
          FFastCatchAll := True;
          Continue;
        end;
        Exit(False);
      end;
    end;

    // 리터럴: 정규식 메타문자 없어야 함('.' 은 리터럴 허용)
    if HasRegexMeta(S) then Exit(False);
    LSeg.Kind := skLiteral; LSeg.Text := S;
    FFastSegs := FFastSegs + [LSeg];
  end;

  Result := True;
end;

function THttpRouter.MatchFastPath(const ARequest: IHttpRequest): Boolean;
var
  LParts: TArray<string>;
  LRi, I: Integer;
  LRest: string;
begin
  // 무락: 요청 경로(쿼리 제외)를 세그먼트 단위로 플랜과 대조하며 :param 캡처
  LParts := ARequest.Path.Split(['/']);
  LRi := 0;

  for I := 0 to High(FFastSegs) do
  begin
    case FFastSegs[I].Kind of
      skLiteral:
        begin
          if (LRi > High(LParts)) then Exit(False);
          if not SameText(LParts[LRi], FFastSegs[I].Text) then Exit(False);
          Inc(LRi);
        end;

      skParam:
        begin
          if (LRi > High(LParts)) or (LParts[LRi] = '') then Exit(False);
          ARequest.Params[FFastSegs[I].Text] := LParts[LRi];   // 원시값(정규식 경로와 동일)
          Inc(LRi);
        end;

      skCatchAll:
        begin
          LRest := '';
          while (LRi <= High(LParts)) do
          begin
            if (LRest <> '') then LRest := LRest + '/';
            LRest := LRest + LParts[LRi];
            Inc(LRi);
          end;
          if (FFastSegs[I].Text <> '') then
            ARequest.Params[FFastSegs[I].Text] := LRest;
        end;
    end;
  end;

  if FFastCatchAll then
    Exit(True);

  // 후행 슬래시 1개 허용
  if (LRi = High(LParts)) and (LParts[High(LParts)] = '') then
    Inc(LRi);
  Result := (LRi > High(LParts));
end;

procedure THttpRouter.RemakePattern;
begin
  if (FPath.Chars[0] <> '/') then
    FPath := '/' + FPath;

  FMethodPattern := MakeMethodPattern(FMethod);
  FPathPattern := MakePathPattern(FPath, FPathParamKeys);
  FFastPlan := BuildFastPlan;   // 무락 매칭 가능 여부 분석(불가 시 정규식 폴백)

  FRegExLock.Enter;
  try
    FMethodRegEx.RegEx := FMethodPattern;
    FPathRegEx.RegEx := FPathPattern;
  finally
    FRegExLock.Leave;
  end;
end;

function THttpRouter.IsMatch(const ARequest: IHttpRequest): Boolean;
  function _IsMatchMethod: Boolean;
  begin
    // Method에는 매개변수가 포함되지 않으므로 SameText를 사용해 속도를 높임(락 불필요)
    if (FMethod = '*') or SameText(ARequest.Method, FMethod) then Exit(True);

    // 정규식은 상태(Subject/Match)를 스레드 간 공유하므로 이 구간만 잠금
    FRegExLock.Enter;
    try
      FMethodRegEx.Subject := ARequest.Method;
      Result := FMethodRegEx.Match;
    finally
      FRegExLock.Leave;
    end;
  end;

begin
  ARequest.Params.Clear;

  // 정적 경로(파라미터 없음)는 무락으로 매칭, 정규식 사용 시에만 라우터별 잠금
  Result := _IsMatchMethod and DoMatchPath(ARequest);
end;

function THttpRouter.IsMatchPath(const ARequest: IHttpRequest): Boolean;
begin
  // 주의: IsMatch 와 같은 자리에서 지운다 — 경로 매칭이 성공하면 Params 를 채우므로,
  //   앞 라우터가 남긴 값이 섞이면 안 된다.
  ARequest.Params.Clear;

  Result := DoMatchPath(ARequest);
end;

function THttpRouter.DoMatchPath(const ARequest: IHttpRequest): Boolean;
  function _GetPurePathLen(const APath: string): Integer;
  begin
    Result := Length(APath);
    if APath.EndsWith('/?', True) then
      Dec(Result, 2)
    else if APath.EndsWith('?', True) then
      Dec(Result)
    else if APath.EndsWith('/', True) then
      Dec(Result);
  end;

  function _SamePath(const APath1, APath2: string): Boolean;
  var
    LPureLen1, LPureLen2: Integer;
  begin
    if (APath1 = '') or (APath2 = '') then Exit(False);

    LPureLen1 := _GetPurePathLen(APath1);
    LPureLen2 := _GetPurePathLen(APath2);

    if (LPureLen1 <> LPureLen2) then Exit(False);

    Result := (string.Compare(APath1, 0, APath2, 0, LPureLen1, True) = 0);
  end;
var
  LParamName: string;
  LParamIndex: Integer;
begin
  // Path에 매개변수가 포함되지 않을 때 _SamePath를 사용해 속도를 높임(락 불필요)
  if (FPath = '*') or (FPath = '/*') or
    ((Length(FPathParamKeys) = 0) and _SamePath(ARequest.Path, FPath)) then Exit(True);

  // 무락 세그먼트 매처(:param/catch-all, 정규식 제약 없음) → 정규식 락 회피로 동시성 향상
  if FFastPlan then
    Exit(MatchFastPath(ARequest));

  // 정규식은 상태(Subject/Match/Groups)를 스레드 간 공유하므로 이 구간만 잠금
  FRegExLock.Enter;
  try
    FPathRegEx.Subject := ARequest.Path;
    Result := FPathRegEx.Match;
    if not Result or (FPathRegEx.GroupCount <= 0) then Exit;

    // Path의 매개변수를 파싱하여 Request.Params에 저장
    for LParamName in FPathParamKeys do
    begin
      LParamIndex := FPathRegEx.NamedGroup(LParamName);
      if (LParamIndex >= 0) then
        ARequest.Params[LParamName] := FPathRegEx.Groups[LParamIndex];
    end;
  finally
    FRegExLock.Leave;
  end;
end;

procedure THttpRouter.Execute(const ARequest: IHttpRequest;
  const AResponse: IHttpResponse; var AHandled: Boolean);
begin
  if Assigned(FRouterProc) then
    FRouterProc(ARequest, AResponse, AHandled);
end;

function THttpRouter.GetMethod: string;
begin
  Result := FMethod;
end;

function THttpRouter.GetPath: string;
begin
  Result := FPath;
end;


{ THttpRouteList }

constructor THttpRouteList.Create;
begin
  inherited Create;

  FList := THttpRouters.Create;
  FLock := TReadWriteLock.Create;
end;

destructor THttpRouteList.Destroy;
begin
  FLock.BeginWrite;
  try
    FreeAndNil(FList);
  finally
    FLock.EndWrite;
  end;

  inherited Destroy;
end;

procedure THttpRouteList.UpdateSnapshot;
begin
  FSnapshot := FList.ToArray;
end;

procedure THttpRouteList.Add(const ARouter: IHttpRouter);
begin
  FLock.BeginWrite;
  try
    FList.Add(ARouter);
    UpdateSnapshot;
  finally
    FLock.EndWrite;
  end;
end;

procedure THttpRouteList.Remove(const AMethod, APath: string);
var
  I: Integer;
begin
  FLock.BeginWrite;
  try
    for I := FList.Count - 1 downto 0 do
      if SameText(FList[I].Method, AMethod) and SameText(FList[I].Path, APath) then
        FList.Delete(I);
    UpdateSnapshot;
  finally
    FLock.EndWrite;
  end;
end;

procedure THttpRouteList.Clear;
begin
  FLock.BeginWrite;
  try
    FList.Clear;
    FSnapshot := nil;
  finally
    FLock.EndWrite;
  end;
end;

function THttpRouteList.Snapshot: TArray<IHttpRouter>;
begin
  FLock.BeginRead;
  try
    Result := FSnapshot;
  finally
    FLock.EndRead;
  end;
end;

procedure THttpRouteList.Update(const AProc: TProc<THttpRouters>);
begin
  if not Assigned(AProc) then Exit;

  FLock.BeginWrite;
  try
    AProc(FList);
    UpdateSnapshot;
  finally
    FLock.EndWrite;
  end;
end;


{ THttpDispatcher }

constructor THttpDispatcher.Create;
begin
  inherited Create;

  FRouters := THttpRouterList.Create;
  FMiddlewares := THttpMiddlewareList.Create;
  FSessionIDCookieName := 'cross_sessionid';   // 기존 SESSIONID_COOKIE_NAME 과 동일 값
end;

destructor THttpDispatcher.Destroy;
begin
  FreeAndNil(FRouters);
  FreeAndNil(FMiddlewares);

  inherited Destroy;
end;

function THttpDispatcher.CreateRouter(const AMethod, APath: string; const AProc: THttpRouterProc): IHttpRouter;
begin
  Result := THttpRouter.Create(AMethod, APath, AProc);
end;

procedure THttpDispatcher.ApplySession(const ARequest: IHttpRequest; const AResponse: IHttpResponse);
var
  LSessionID: string;
  LSession: ISession;
  LSessions: ISessions;
  LCookieName: string;
  LSecure: Boolean;
begin
  if (FSessions = nil) or (FSessionIDCookieName = '') then
  begin
    Exit;
  end;

  LSessionID := ARequest.Cookies[FSessionIDCookieName];
  LSession := nil;

  // 주의: 쿠키가 준 ID 는 <b>서버가 발급해 아직 살아 있는 것</b>만 받는다. 모르는 ID 로 세션을
  //   만들어 주면 공격자가 심어 둔 ID 가 피해자의 로그인 세션이 되고(세션 고정), 요청마다
  //   다른 값을 보내는 것만으로 세션이 끝없이 쌓인다.
  // 주의: 있는지 보기와 가져오기를 <b>한 잠금 안에서</b> 한다 — 둘 사이에 만료 정리가 끼면
  //   「있다」고 본 ID 로 새 세션이 만들어진다.
  if (LSessionID <> '') then
  begin
    FSessions.BeginRead;
    try
      if not FSessions.ExistsSession(LSessionID, LSession) then
        LSession := nil;
    finally
      FSessions.EndRead;
    end;
  end;

  if (LSession <> nil) then
  begin
    (ARequest as THttpRequest).SetSession(LSession);
    Exit;
  end;

  // 주의: 세션은 핸들러가 <c>Session</c> 을 처음 읽을 때 만든다 — 쿠키 없는 요청마다 만들면
  //   봇·헬스체크가 세션을 끝없이 쌓는다.
  LSessions := FSessions;
  LCookieName := FSessionIDCookieName;
  LSecure := (ARequest.Connection <> nil) and ARequest.Connection.IsSsl;
  (ARequest as THttpRequest).SetSessionResolver(
    function(AResp: IHttpResponse): ISession
    begin
      Result := LSessions.Sessions[''];
      // Path=/ 가 없으면 경로마다 세션이 갈리고, HttpOnly 가 없으면 스크립트가 ID 를 읽는다.
      // SameSite=Lax 는 다른 사이트가 시작한 POST 에 쿠키를 싣지 않는다. TLS 면 Secure 를 붙인다.
      if (Result <> nil) and (AResp <> nil) and not AResp.Sent then
      begin
        AResp.Cookies.AddOrSet(LCookieName, Result.SessionID, 0, '/', '', True, LSecure, ssmLax);
      end;
    end);
end;

function THttpDispatcher.RunMiddlewares(const ARequest: IHttpRequest; const AResponse: IHttpResponse): Boolean;
var
  LHandled: Boolean;
  LMiddleware: IHttpRouter;
  LMiddlewares: TArray<IHttpRouter>;
begin
  // 불변 스냅샷으로 매칭(락/복사는 컬렉션 내부에서 처리)
  LMiddlewares := FMiddlewares.Snapshot;
  for LMiddleware in LMiddlewares do
  begin
    // 매칭되는 미들웨어를 실행
    if LMiddleware.IsMatch(ARequest) then
    begin
      // 미들웨어는 보통 요청의 전처리에 사용됩니다
      // 따라서 기본적으로 LHandled를 False로 설정하여 이후 라우터가 실행될 수 있도록 보장합니다
      // 사용자가 미들웨어에서 명시적으로 LHandled := True로 지정한 경우는 예외이며, 이는 해당 요청이 이후 라우터의 응답을 필요로 하지 않음을 의미합니다
      LHandled := False;
      LMiddleware.Execute(ARequest, AResponse, LHandled);

      // 이미 데이터를 전송했다면 이후의 이벤트 및 라우터 응답은 실행할 필요가 없습니다
      if LHandled or AResponse.Sent then Exit(True);
    end;
  end;

  Result := False;
end;

/// 라우터가 GET 을 받는가 — '*' 는 HEAD 를 이미 받았으므로 빼고, 'GET|POST' 같은 목록은 낱낱이 본다.
function _RouterTakesGet(const ARouter: IHttpRouter): Boolean;
begin
  for var LToken in ARouter.GetMethod.Split(['|']) do
  begin
    if SameText(LToken.Trim, 'GET') then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function THttpDispatcher.RunRouters(const ARequest: IHttpRequest; const AResponse: IHttpResponse): Boolean;
var
  LHandled: Boolean;
  LRouter: IHttpRouter;
  LRouters: TArray<IHttpRouter>;
begin
  // 불변 스냅샷으로 매칭(락/복사는 컬렉션 내부에서 처리)
  LRouters := FRouters.Snapshot;
  for LRouter in LRouters do
  begin
    // 매칭되는 라우터를 실행
    if LRouter.IsMatch(ARequest) then
    begin
      // 라우터는 요청에 응답하는 데 사용됩니다
      // 따라서 기본적으로 LHandled를 True로 설정하여 매칭되는 여러 라우터가 실행되지 않도록 보장합니다
      // 사용자가 라우터에서 명시적으로 LHandled := False로 지정한 경우는 예외이며, 이는 해당 라우터가
      // 요청 응답을 완료하지 못하여 이후 라우터가 계속 응답을 진행해야 함을 의미합니다
      LHandled := True;
      LRouter.Execute(ARequest, AResponse, LHandled);

      // 이미 데이터를 전송했다면 이후의 이벤트 및 라우터 응답은 실행할 필요가 없습니다
      if LHandled or AResponse.Sent then Exit(True);
    end;
  end;

  // HEAD 는 본문 없는 GET 이다(RFC 9110 §9.3.2 — 범용 서버는 GET 과 HEAD 를 모두 지원해야 한다).
  // HEAD 로 등록한 라우터가 없을 때만 GET 라우터를 돌리고, 본문은 응답이 HEAD 를 보고 내보내지 않는다.
  if SameText(ARequest.Method, 'HEAD') then
  begin
    for LRouter in LRouters do
    begin
      if _RouterTakesGet(LRouter) and LRouter.IsMatchPath(ARequest) then
      begin
        LHandled := True;
        LRouter.Execute(ARequest, AResponse, LHandled);
        if LHandled or AResponse.Sent then
        begin
          Exit(True);
        end;
      end;
    end;
  end;

  Result := False;
end;

function THttpDispatcher.AllowedMethods(const ARequest: IHttpRequest): string;
var
  LFound: TArray<string>;

  function _IsPlainMethod(const AToken: string): Boolean;
  begin
    // 정규식 메타문자가 섞였으면 이름으로 쓸 수 없다. 영문 대문자만 통과시킨다.
    Result := AToken <> '';
    for var I := Low(AToken) to High(AToken) do
    begin
      if not CharInSet(AToken[I], ['A'..'Z']) then
      begin
        Exit(False);
      end;
    end;
  end;

  procedure _Add(const AMethod: string);
  begin
    for var LExists in LFound do
    begin
      if LExists = AMethod then
      begin
        Exit;
      end;
    end;

    LFound := LFound + [AMethod];
  end;

begin
  Result := '';
  LFound := nil;

  for var LRouter in FRouters.Snapshot do
  begin
    if not LRouter.IsMatchPath(ARequest) then
    begin
      Continue;
    end;

    for var LToken in LRouter.Method.ToUpper.Split(['|']) do
    begin
      if _IsPlainMethod(LToken) then
      begin
        _Add(LToken);
      end;
    end;
  end;

  // 경로 자체가 없으면 빈 문자열 — 호출자가 404 로 간다.
  if Length(LFound) = 0 then
  begin
    Exit;
  end;

  // GET 을 받으면 HEAD 도 받는다(본문 없는 GET 이다). 라우터가 'GET' 만으로 등록돼
  // 있어도 서버가 HEAD 를 처리하므로 목록에 넣는 것이 정직하다.
  for var LExists in LFound do
  begin
    if LExists = 'GET' then
    begin
      _Add('HEAD');
      Break;
    end;
  end;

  _Add('OPTIONS');

  Result := string.Join(', ', LFound);
end;

procedure THttpDispatcher.SendNotMatched(const ARequest: IHttpRequest;
  const AResponse: IHttpResponse);
begin
  var LAllow := AllowedMethods(ARequest);

  // 경로가 아예 없다 — 그대로 404 다.
  if LAllow = '' then
  begin
    AResponse.SendStatus(404);
    Exit;
  end;

  // OPTIONS 는 "무엇을 받는가"를 묻는 것이므로 Allow 만 돌려주면 답이 끝난다.
  if SameText(ARequest.Method, THttpMethod.OPTIONS) then
  begin
    AResponse.Header[HEADER_ALLOW] := LAllow;
    AResponse.SendStatus(204);
    Exit;
  end;

  // 주의: <b>요청한 메서드가 허용 목록에 들어 있으면 405 가 아니다.</b>
  //   그런 상태가 생기는 이유는 <b>스냅샷이 둘</b>이기 때문이다 — 라우터 매칭은 요청
  //   시작 시점의 스냅샷을 보고, <c>AllowedMethods</c> 는 <b>지금</b>의 스냅샷을 본다.
  //   그 사이에 라우트가 등록되면 "매칭은 실패했는데 목록에는 그 메서드가 있는" 상태가 된다.
  //   그때 405 를 주면 <b>요청한 바로 그 메서드를 Allow 에 적어 놓고 거절하는</b>
  //   자기모순이고, 클라이언트는 재시도해도 소용없다고 판단한다.
  //   주의: 서비스를 100회 리로드하며 <b>GET 만</b> 흘려도 405 가 나온다 —
  //     라우트가 붙는 순간과 겹친 GET 이다.
  //   주의: 경합에서는 <b>404 로 물러난다</b> — 그 순간 자원이 없었던 것은 사실이라 거짓이
  //     아니고, 클라이언트가 재시도할 수 있는 답이다.
  if THttpUtils.MethodInList(ARequest.Method, LAllow) then
  begin
    AResponse.SendStatus(404);
    Exit;
  end;

  AResponse.Header[HEADER_ALLOW] := LAllow;
  AResponse.SendStatus(405);
end;

procedure THttpDispatcher.Dispatch(const ARequest: IHttpRequest; const AResponse: IHttpResponse;
  const ACore: IHttpServerCore);
var
  LHandled: Boolean;
begin
  LHandled := False;

  try
    ApplySession(ARequest, AResponse);

    if RunMiddlewares(ARequest, AResponse) then
      Exit;

    if RunRouters(ARequest, AResponse) then
      Exit;

    if Assigned(ACore.OnRequest) and not (LHandled or AResponse.Sent) then
    begin
      ACore.OnRequest(ACore as TObject, ARequest, AResponse, LHandled);

      // 이미 데이터를 전송했다면 이후의 이벤트 및 라우터 응답은 실행할 필요가 없습니다
      if LHandled or AResponse.Sent then
        Exit;
    end;

    // 해당 요청이 어떤 미들웨어, 이벤트, 라우터에도 응답되지 않았다면 404를 반환합니다
    // 주의: 단, 경로는 있고 메서드만 다르면 404 가 아니라 405 다(AllowedMethods 주석 참조).
    if not (LHandled or AResponse.Sent) then
      SendNotMatched(ARequest, AResponse);
  except
    on E: Exception do
    begin
      if Assigned(ACore.OnRequestException) then
        ACore.OnRequestException(ACore as TObject, ARequest, AResponse, E)
      else
      if AResponse.Sent then
        // 라우터가 이미 응답을 전송한 후 예외가 발생한 경우 중복 전송을 방지합니다
      else
      if (E is EHttpStatusException) then
        AResponse.SendStatus(EHttpStatusException(E).StatusCode, EHttpStatusException(E).Message)
      else
      if ((ACore as TObject) is THttpServerBase) and THttpServerBase(ACore as TObject).ExposeErrorDetails then
        AResponse.SendStatus(500, E.Message)
      else
        // 주의: 예외 메시지(경로·SQL·내부 이름)를 상대에게 보이지 않는다.
        AResponse.SendStatus(500);
    end;
  end;
end;

function THttpDispatcher.RegisterRouter(const AMethod, APath: string; const AProc: THttpRouterProc): THttpDispatcher;
begin
  FRouters.Add(CreateRouter(AMethod, APath, AProc));
  Result := Self;
end;

function THttpDispatcher.RegisterMiddleware(const AMethod, APath: string; const AProc: THttpRouterProc): THttpDispatcher;
begin
  FMiddlewares.Add(CreateRouter(AMethod, APath, AProc));
  Result := Self;
end;

function THttpDispatcher.Route(const AMethod, APath: string; const AProc: THttpRouterProc): THttpDispatcher;
begin
  Result := RegisterRouter(AMethod, APath, AProc);
end;

function THttpDispatcher.Get(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
begin
  Result := Route('GET', APath, AProc);
end;

function THttpDispatcher.Post(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
begin
  Result := Route('POST', APath, AProc);
end;

function THttpDispatcher.Put(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
begin
  Result := Route('PUT', APath, AProc);
end;

function THttpDispatcher.Delete(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
begin
  Result := Route('DELETE', APath, AProc);
end;

function THttpDispatcher.All(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
begin
  Result := Route('*', APath, AProc);
end;

function THttpDispatcher.Use(const AMethod, APath: string; const AProc: THttpRouterProc): THttpDispatcher;
begin
  Result := RegisterMiddleware(AMethod, APath, AProc);
end;

function THttpDispatcher.Use(const APath: string; const AProc: THttpRouterProc): THttpDispatcher;
begin
  Result := Use('*', APath, AProc);
end;

function THttpDispatcher.Use(const AProc: THttpRouterProc): THttpDispatcher;
begin
  Result := Use('*', '*', AProc);
end;

function THttpDispatcher.Static(const APath, ALocalStaticDir: string): THttpDispatcher;
var
  LReqPath: string;
begin
  LReqPath := APath;
  if not LReqPath.EndsWith('/') then
    LReqPath := LReqPath + '/';
  LReqPath := LReqPath + ':file(*)';
  // 정적 서빙은 "파일 있으면 응답, 없으면 통과(AHandled:=False)"하는 폴스루 필터 →
  // 라우터(종단)가 아니라 미들웨어로 등록(라우트보다 먼저 해석, Express 의 express.static 과 동일)
  // 주의: HEAD 도 받는다 — 미들웨어에는 라우터의 HEAD→GET 대체가 없어 GET 만 걸면 HEAD 가 404 다.
  Use('GET|HEAD', LReqPath, TNetRouter.Static(ALocalStaticDir, 'file'));
  Result := Self;
end;

function THttpDispatcher.Index(const APath, ALocalDir: string; const ADefIndexFiles: TArray<string>): THttpDispatcher;
var
  LReqPath: string;
begin
  LReqPath := APath;
  if not LReqPath.EndsWith('/') then
    LReqPath := LReqPath + '/';
  LReqPath := LReqPath + ':file(*)';
  // 정적 인덱스도 폴스루 필터이므로 미들웨어로 등록(위 Static 과 동일 사유)
  Use('GET|HEAD', LReqPath, TNetRouter.Index(ALocalDir, 'file', ADefIndexFiles));
  Result := Self;
end;


{ THttpServer }

function THttpServer.All(const APath: string;
  const ARouterProc: THttpRouterProc): IHttpServer;
begin
  FDispatcher.All(APath, ARouterProc);
  Result := Self;
end;

constructor THttpServer.Create(const AIoThreads: Integer; const ASsl: Boolean);
begin
  inherited Create(AIoThreads, ASsl);

  FDispatcher := THttpDispatcher.Create;
end;

function THttpServer.CreateRouter(const AMethod, APath: string;
  const ARouterProc: THttpRouterProc): IHttpRouter;
begin
  Result := FDispatcher.CreateRouter(AMethod, APath, ARouterProc);
end;

destructor THttpServer.Destroy;
begin
  Stop;

  FreeAndNil(FDispatcher);

  inherited Destroy;
end;

function THttpServer.Delete(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
begin
  FDispatcher.Delete(APath, ARouterProc);
  Result := Self;
end;

procedure THttpServer.DoOnRequest(const AConnection: IHttpConnection);
var
  LConnObj: THttpConnection;
begin
  LConnObj := AConnection as THttpConnection;
  FDispatcher.Dispatch(LConnObj.HttpRequest, LConnObj.HttpResponse, Self);
end;

function THttpServer.Get(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
begin
  FDispatcher.Get(APath, ARouterProc);
  Result := Self;
end;

function THttpServer.GetSessionIDCookieName: string;
begin
  Result := FDispatcher.SessionIDCookieName;
end;

function THttpServer.GetSessions: ISessions;
begin
  Result := FDispatcher.Sessions;
end;

procedure THttpServer.SetSessionIDCookieName(const Value: string);
begin
  FDispatcher.SessionIDCookieName := Value;
end;

procedure THttpServer.SetSessions(const Value: ISessions);
begin
  FDispatcher.Sessions := Value;
end;

function THttpServer.Static(const APath, ALocalStaticDir: string): IHttpServer;
begin
  FDispatcher.Static(APath, ALocalStaticDir);
  Result := Self;
end;

function THttpServer.Index(const APath, ALocalDir: string; const ADefIndexFiles: TArray<string>): IHttpServer;
begin
  FDispatcher.Index(APath, ALocalDir, ADefIndexFiles);
  Result := Self;
end;

function THttpServer.Post(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
begin
  FDispatcher.Post(APath, ARouterProc);
  Result := Self;
end;

function THttpServer.Put(const APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
begin
  FDispatcher.Put(APath, ARouterProc);
  Result := Self;
end;

function THttpServer.Route(const AMethod, APath: string; const ARouterProc: THttpRouterProc): IHttpServer;
begin
  FDispatcher.Route(AMethod, APath, ARouterProc);
  Result := Self;
end;

function THttpServer.GetRouters: THttpRouteList;
begin
  Result := FDispatcher.Routers;
end;

function THttpServer.AllowedMethods(const ARequest: IHttpRequest): string;
begin
  Result := FDispatcher.AllowedMethods(ARequest);
end;

function THttpServer.GetMiddlewares: THttpRouteList;
begin
  Result := FDispatcher.Middlewares;
end;

function THttpServer.Use(const AMiddlewareProc: THttpRouterProc): IHttpServer;
begin
  FDispatcher.Use(AMiddlewareProc);
  Result := Self;
end;

function THttpServer.Use(const AMethod, APath: string; const AMiddlewareProc: THttpRouterProc): IHttpServer;
begin
  FDispatcher.Use(AMethod, APath, AMiddlewareProc);
  Result := Self;
end;

function THttpServer.Use(const APath: string; const AMiddlewareProc: THttpRouterProc): IHttpServer;
begin
  FDispatcher.Use(APath, AMiddlewareProc);
  Result := Self;
end;

end.
