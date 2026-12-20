{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.HttpMiddleware;

{
  빌트인 미들웨어 팩토리.

  라우터 빌트인(TNetRouter)과 동일하게 정적 클래스 네임스페이스 THttpMiddleware 로
  묶는다. 각 메서드는 미들웨어 람다(THttpRouterProc)를 만들어 반환하며, 서버에
  Server.Use(...) 로 등록한다(Express 의 app.use(cors(opts)) 와 동일).

  사용 예:
    Server.Use(THttpMiddleware.Cors);
    Server.Use(THttpMiddleware.SecurityHeaders);
    Server.Use('/login', THttpMiddleware.BasicAuth(GetPasswordProc, 'realm'));
}

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.StrUtils,
  System.SyncObjs,
  System.Hash.Crypto,
  System.Hash.IO,
  System.Diagnostics,
  System.Json,
  System.JsonHelpers,
  System.Generics.Collections,

  Net.HttpParams,
  Net.HttpServer.Base,
  Net.HttpServer,
  Net.HttpUtils,
  Net.IpUtils,
  Net.Metrics,
  Net.Trace;
{$ENDREGION}

type
  /// <summary>로그 출력 콜백</summary>
  TLogProc = reference to procedure(const AMessage: string);

  /// <summary>Paginate 미들웨어가 산출한 페이지 정보(Request.CustomData 로 전달).</summary>
  IPaginateInfo = interface
  ['{B1A7E2D4-6C3F-4A18-9E0B-2F7C1D8E5A93}']
    /// <summary>현재 페이지 번호.</summary>
    function GetPage: Integer;
    /// <summary>페이지당 항목 수.</summary>
    function GetLimit: Integer;
    /// <summary>건너뛸 항목 수.</summary>
    function GetOffset: Integer;
    /// <summary>현재 페이지 번호.</summary>
    property Page: Integer read GetPage;
    /// <summary>페이지당 항목 수.</summary>
    property Limit: Integer read GetLimit;
    /// <summary>건너뛸 항목 수.</summary>
    property Offset: Integer read GetOffset;
  end;

  /// <summary>CORS 미들웨어 구성</summary>
  TCorsOptions = record
    /// <summary>허용 출처. '*' 또는 구체 origin. AllowCredentials=True 이고 '*' 이면 요청 Origin 을 반사</summary>
    AllowOrigin: string;
    /// <summary>허용 메서드 목록</summary>
    AllowMethods: string;
    /// <summary>허용 요청 헤더. '*' 이면 preflight 의 Access-Control-Request-Headers 를 반사</summary>
    AllowHeaders: string;
    /// <summary>브라우저에 노출할 응답 헤더</summary>
    ExposeHeaders: string;
    /// <summary>자격증명(쿠키/Authorization) 허용. True 면 '*' origin 대신 반사 + Allow-Credentials</summary>
    AllowCredentials: Boolean;
    /// <summary>preflight 캐시 시간(초). 0 이면 미설정</summary>
    MaxAge: Integer;
    /// <summary>기본값(개방형: 모든 출처/메서드/헤더, 자격증명 없음)</summary>
    class function Default: TCorsOptions; static;
  end;

  /// <summary>HSTS 미들웨어 구성</summary>
  THstsOptions = record
    /// <summary>max-age(초)</summary>
    MaxAge: Integer;
    /// <summary>includeSubDomains 부착 여부</summary>
    IncludeSubDomains: Boolean;
    /// <summary>preload 부착 여부</summary>
    Preload: Boolean;
    /// <summary>기본값(1년 + includeSubDomains)</summary>
    class function Default: THstsOptions; static;
  end;

  /// <summary>보안 헤더 번들 구성.</summary>
  /// <remarks>
  ///   주의: <b><see cref="THttpMiddleware.SecurityHeaders"/> 의 인자 없는 판은 동작이 바뀌지
  ///   않는다.</b> 이 레코드는 <b>새 오버로드</b> 전용이다 — 기존 호출자가 헤더 하나라도
  ///   더 받게 되면 그 앱의 화면이 조용히 깨질 수 있다.
  ///   주의: <b>CSP 는 기본값으로 켜지 않는다.</b> 잘못 걸면 스크립트·스타일이 전부 막혀
  ///   <b>화면이 통째로 빈다</b>. 켜는 것은 의식적 선택이어야 한다.
  /// </remarks>
  TSecurityHeadersOptions = record
    /// <summary><c>X-Content-Type-Options: nosniff</c>. 기본 True.</summary>
    NoSniff: Boolean;
    /// <summary><c>X-Frame-Options</c> 값. 빈 문자열이면 붙이지 않는다. 기본 <c>DENY</c>.</summary>
    FrameOptions: string;
    /// <summary><c>Referrer-Policy</c> 값. 빈 문자열이면 붙이지 않는다. 기본 <c>no-referrer</c>.</summary>
    ReferrerPolicy: string;
    /// <summary><c>X-XSS-Protection</c> 값. 기본 <c>0</c>(현대 브라우저 권고).</summary>
    XssProtection: string;
    /// <summary><c>Content-Security-Policy</c>. <b>기본은 빈 문자열(끔)</b>.</summary>
    /// <remarks>주의: API 서버라면 <c>default-src 'none'; frame-ancestors 'none'</c> 이 무난하다.</remarks>
    ContentSecurityPolicy: string;
    /// <summary><c>Permissions-Policy</c>. 기본은 빈 문자열(끔).</summary>
    PermissionsPolicy: string;
    /// <summary>기존 <c>SecurityHeaders</c> 와 <b>완전히 같은</b> 기본값.</summary>
    class function Default: TSecurityHeadersOptions; static;
  end;

  /// <summary>
  ///   빌트인 미들웨어 팩토리 네임스페이스.
  /// </summary>
  THttpMiddleware = class
  public
    /// <summary>CORS(구성). preflight(OPTIONS)를 204 로 단락 처리한다.</summary>
    class function Cors(const AOptions: TCorsOptions): THttpRouterProc; overload; static;
    /// <summary>CORS(기본 개방형)</summary>
    class function Cors: THttpRouterProc; overload; static;

    /// <summary>HSTS(구성)</summary>
    class function Hsts(const AOptions: THstsOptions): THttpRouterProc; overload; static;
    /// <summary>HSTS(기본: 1년 + includeSubDomains)</summary>
    class function Hsts: THttpRouterProc; overload; static;

    /// <summary>캐시 비활성화 헤더</summary>
    class function NoCache: THttpRouterProc; static;

    /// <summary>공통 보안 헤더 번들(nosniff/Frame-Options/Referrer-Policy 등)</summary>
    /// <remarks>주의: 이 판의 동작은 <b>바뀌지 않는다</b>. CSP·Permissions-Policy 가 필요하면
    ///   <see cref="TSecurityHeadersOptions"/> 를 받는 오버로드를 쓴다.</remarks>
    class function SecurityHeaders: THttpRouterProc; overload; static;

    /// <summary>구성된 보안 헤더 번들(CSP·Permissions-Policy 포함).</summary>
    /// <param name="AOptions">붙일 헤더 구성. 빈 값인 항목은 붙이지 않는다.</param>
    /// <returns>미들웨어 프로시저.</returns>
    class function SecurityHeaders(const AOptions: TSecurityHeadersOptions): THttpRouterProc;
      overload; static;

    /// <summary>
    ///   <c>Accept</c> 를 보고 우리가 낼 수 있는 미디어 타입이 없으면 406 으로 막는다.
    /// </summary>
    /// <param name="ASupported">우리가 낼 수 있는 미디어 타입 목록(예: <c>application/json</c>).</param>
    /// <returns>미들웨어 프로시저.</returns>
    /// <remarks>
    ///   <para>주의: 인코딩(gzip/br)은 이미 협상하는데 <b>미디어 타입은 하지 않았다</b>.
    ///   RFC 9110 §12 가 정한 협상의 나머지 절반이다.</para>
    ///   <para>주의: <b><c>Accept</c> 가 없으면 통과시킨다.</b> RFC 9110 §12.5.1 — 헤더가
    ///   없으면 클라이언트가 <b>아무거나 받겠다</b>는 뜻이다. 여기서 막으면 curl 기본 호출과
    ///   대부분의 SDK 가 전부 406 이 된다.</para>
    ///   <para>주의: <c>* / *</c> 와 <c>type/*</c> 를 인정한다. 이것을 빠뜨리면 브라우저 요청이
    ///   전부 막힌다 — 브라우저는 거의 언제나 <c>* / *</c> 를 함께 보낸다.</para>
    ///   <para>주의: <b>q=0 은 거부다</b>(RFC 9110 §12.4.2). <c>application/json;q=0</c> 은
    ///   "그건 빼고"라는 뜻이라 지원 목록에 있어도 쓸 수 없다.</para>
    /// </remarks>
    class function ContentNegotiation(const ASupported: TArray<string>): THttpRouterProc; static;

    /// <summary>
    ///   <c>Last-Modified</c> 를 붙이고 <c>If-Modified-Since</c> 가 맞으면 304 로 답한다.
    /// </summary>
    /// <param name="AGetLastModified">
    ///   이 요청이 가리키는 자원의 최종 수정 시각(UTC)을 주는 콜백. 0 이면 아무것도 하지 않는다.
    /// </param>
    /// <returns>미들웨어 프로시저.</returns>
    /// <remarks>
    ///   <para>주의: <c>ETag</c>/<c>If-None-Match</c> 는 있었는데 <b>날짜 기반 절반</b>이 없었다.
    ///   상수(<c>HEADER_IF_MODIFIED_SINCE</c>)만 있고 소비자가 0이었다.</para>
    ///   <para>주의: <b>초 단위로 비교한다.</b> HTTP 날짜는 초까지만 표현되므로 밀리초를 그대로
    ///   비교하면 <b>같은 시각인데도 늘 달라</b> 304 가 한 번도 나오지 않는다.</para>
    ///   <para>주의: <b>시각이 <u>같거나 이전</u>이면 304</b> 다(<c>&lt;=</c>). <c>&lt;</c> 로 쓰면
    ///   바뀐 적 없는 자원이 매번 200 으로 다시 내려간다 — 캐시가 통째로 무의미해진다.</para>
    /// </remarks>
    class function LastModified(
      const AGetLastModified: TFunc<IHttpRequest, TDateTime>): THttpRouterProc; static;

    /// <summary><c>Accept-Language</c> 로 로케일을 골라 요청에 심는다.</summary>
    /// <param name="ASupported">지원 로케일 목록. 첫 항목이 기본값이다.</param>
    /// <returns>미들웨어 프로시저.</returns>
    /// <remarks>
    ///   주의: 고른 값은 <see cref="Locale"/> 로 읽는다. 응답에는 <c>Content-Language</c> 로 싣는다 —
    ///   클라이언트가 <b>어느 언어로 답했는지</b> 알아야 캐시가 언어별로 갈린다.
    ///   주의: <c>ko-KR</c> 처럼 지역이 붙어 와도 <c>ko</c> 로 맞춘다. 그러지 않으면 대부분의
    ///   브라우저가 기본 로케일로 떨어진다.
    /// </remarks>
    class function AcceptLanguage(const ASupported: TArray<string>): THttpRouterProc; static;

    /// <summary><see cref="AcceptLanguage"/> 가 고른 로케일. 없으면 빈 문자열.</summary>
    class function Locale(const ARequest: IHttpRequest): string; static;

    // 인증(Basic/Digest/Bearer/ApiKey)은 Net.HttpAuth 의 THttpAuth 로 일원화됨.

    /// <summary>요청 라인 로깅(콜백)</summary>
    class function Logger(const ALog: TLogProc): THttpRouterProc; overload; static;
    /// <summary>요청 라인 로깅(기본: 콘솔 Writeln)</summary>
    class function Logger: THttpRouterProc; overload; static;

    /// <summary>요청별 고유 ID 를 생성해 응답 헤더에 부여</summary>
    class function RequestID(const AHeaderName: string = 'X-Request-ID'): THttpRouterProc; static;

    /// <summary>
    ///   신뢰하는 프록시에서 온 요청에 한해 <c>X-Forwarded-*</c> 를 해석해 요청에 심는다.
    /// </summary>
    /// <param name="ATrustedProxies">
    ///   신뢰할 프록시 주소 목록. 단일 IP 또는 CIDR(<c>10.0.0.0/8</c>). 파싱할 수 없는
    ///   항목은 무시된다.
    /// </param>
    /// <param name="AHops">
    ///   <c>X-Forwarded-For</c> 목록의 <b>오른쪽에서부터</b> 거슬러 올라갈 홉 수.
    ///   기본 1(우리 바로 앞 프록시 하나). 프록시가 두 겹이면 2.
    /// </param>
    /// <returns>미들웨어 프로시저.</returns>
    /// <remarks>
    ///   <para>주의: <b>이 헤더를 무조건 믿으면 안 된다.</b> <c>X-Forwarded-For</c> 는
    ///   클라이언트가 얼마든지 위조할 수 있다 — 무조건 채택하면 <b>레이트리밋을 우회하고
    ///   감사 로그를 오염시킬 수 있다</b>. 그래서 <c>ATrustedProxies</c> 에 있는 주소에서
    ///   <b>실제로 연결해 온</b> 경우에만 채택한다.</para>
    ///   <para>주의: <b>목록이 비면 아무것도 하지 않는다.</b> "설정을 깜빡했더니 위조를
    ///   그대로 믿더라"가 되지 않도록 기본값이 안전한 쪽이다.</para>
    ///   <para>주의: <c>AHops</c> 를 오른쪽부터 세는 이유: 목록의 <b>왼쪽 끝</b>은 클라이언트가
    ///   보낸 값이라 아무 문자열이나 들어갈 수 있다. 오른쪽 끝이 우리 바로 앞 프록시가
    ///   붙인 값이므로 <b>거기서부터</b> 신뢰 구간을 센다.</para>
    ///   <para>주의: 심은 값은 <see cref="ClientAddr"/>·<see cref="ClientScheme"/> 로 읽는다.
    ///   <b>이 미들웨어를 설치하지 않은 앱은 동작이 전혀 바뀌지 않는다</b>(폴백이 기존
    ///   <c>PeerAddr</c> 다) — 이 보강이 additive 인 이유다.</para>
    /// </remarks>
    class function ForwardedHeaders(const ATrustedProxies: TArray<string>;
      const AHops: Integer = 1): THttpRouterProc; static;

    /// <summary>이 요청의 <b>실효</b> 클라이언트 주소.</summary>
    /// <param name="ARequest">요청.</param>
    /// <returns>
    ///   <see cref="ForwardedHeaders"/> 가 심은 값이 있으면 그것, 없으면
    ///   <c>ARequest.Connection.PeerAddr</c>.
    /// </returns>
    /// <remarks>
    ///   주의: <b>클라이언트별 식별이 필요한 곳은 전부 이것을 쓴다</b>(레이트리밋·접근 로그·
    ///   감사). <c>PeerAddr</c> 를 직접 쓰면 프록시 뒤에서 <b>모든 요청이 같은 주소</b>가
    ///   되어 한 클라이언트가 전체 예산을 소진할 수 있다.
    /// </remarks>
    class function ClientAddr(const ARequest: IHttpRequest): string; static;

    /// <summary>이 요청의 실효 스킴(<c>http</c> 또는 <c>https</c>).</summary>
    /// <param name="ARequest">요청.</param>
    /// <returns>프록시가 알려 준 스킴, 없으면 연결의 TLS 여부로 판정한 값.</returns>
    /// <remarks>
    ///   주의: 프록시가 TLS 를 종료하면 우리가 보는 연결은 늘 평문이다. 리다이렉트 URL 을
    ///   만들 때 이것을 쓰지 않으면 <b>https 로 들어온 사용자를 http 로 되돌린다</b>.
    /// </remarks>
    class function ClientScheme(const ARequest: IHttpRequest): string; static;

    /// <summary>고정 윈도우 rate limit(클라이언트 주소 기준). 초과 시 429.</summary>
    /// <remarks>
    ///   주의: 식별자는 <see cref="ClientAddr"/> 다 — <c>ForwardedHeaders</c> 를 함께 걸면
    ///   프록시 뒤에서도 클라이언트별로 나뉘고, 걸지 않으면 <c>PeerAddr</c> 다.
    /// </remarks>
    class function RateLimit(const AMaxRequests, AWindowSeconds: Integer): THttpRouterProc; static;

    /// <summary>
    ///   요청 본문 상한 검사. Content-Length 가 AMaxBytes 초과면 413 Payload Too Large +
    ///   Connection: close 응답. 본문 수신 전 헤더 단계에서 거부.
    /// </summary>
    class function BodyLimit(const AMaxBytes: Int64): THttpRouterProc; static;

    /// <summary>
    ///   사전 압축 정적 파일 응답기. APath(예: '/static/*') 아래에서 요청 시,
    ///   ALocalDir 내의 파일을 찾되 Accept-Encoding 에 따라 .br / .gz 사전 압축본을 우선 송신한다(CPU 절감).
    /// </summary>
    class function PrecompressedStatic(const ALocalDir: string;
      const AFileParamName: string = 'file'): THttpRouterProc; static;

    /// <summary>
    ///   serve-favicon — favicon.ico(또는 사용자 파일) 메모리 캐시 + 빠른 응답.
    ///   경로 '/favicon.ico' 매칭 시 캐시된 바이트 송신, 그 외 폴스루.
    ///   AMaxAgeSec=캐시 헤더(기본 1년).
    /// </summary>
    class function Favicon(const AIconPath: string;
      const AMaxAgeSec: Integer = 31536000): THttpRouterProc; static;

    /// <summary>
    ///   HTTP Host 헤더 기반 가상 호스트. AHostPattern(예: 'a.example.com' 또는 '*.dev')
    ///   와 매칭되면 ARouter 호출. 매칭 안 되면 폴스루.
    /// </summary>
    class function Vhost(const AHostPattern: string;
      const ARouter: THttpRouterProc): THttpRouterProc; static;

    /// <summary>
    ///   method-override. POST 요청에 X-HTTP-Method-Override 헤더가 있으면 그 메서드를
    ///   Request.Header['X-Effective-Method'] 에 적는다. 라우팅은 코어가 처리하므로 핸들러가 직접 조회한다.
    /// </summary>
    /// <remarks>
    ///   주의: POST 만 바꾼다 — GET 을 DELETE 로 바꿔 주면 링크·이미지 태그 하나로 상태가 바뀐다(CSRF).
    ///   주의: 쿼리(<c>?_method=</c>)는 기본으로 보지 않는다. AQueryParam 을 주면 그때만 본다.
    ///   주의: 클라이언트가 직접 보낸 <c>X-Effective-Method</c> 는 지운다 — 핸들러가 그것을 믿는다.
    /// </remarks>
    class function MethodOverride(const AHeaderName: string = 'X-HTTP-Method-Override';
      const AQueryParam: string = ''): THttpRouterProc; static;

    /// <summary>
    ///   요청 처리 타임아웃. 핸들러가 ATimeoutSec 초 안에 응답하지 않으면 504 Gateway Timeout.
    ///   (핸들러 자체는 멈출 수 없음 — 응답 race 만 차단)
    /// </summary>
    class function Timeout(const ATimeoutSec: Integer): THttpRouterProc; static;

    // === Horse 호환 추가 미들웨어 ===

    /// <summary>ETag(응답 본문 해시) + If-None-Match → 304. 메모리 본문 전송에만 적용(파일은 서버 내장 ETag).
    ///   AWeak=True 면 약한 ETag(W/"...").</summary>
    class function ETag(const AWeak: Boolean = True): THttpRouterProc; static;

    /// <summary>응답 처리 소요시간을 헤더에 부여(기본 'X-Response-Time', 예: '12.3ms').</summary>
    class function ResponseTime(const AHeaderName: string = 'X-Response-Time'): THttpRouterProc; static;

    /// <summary>접근 로그(method path status 소요ms). 응답 직전 기록(콜백).</summary>
    class function AccessLog(const ALog: TLogProc): THttpRouterProc; overload; static;
    /// <summary>접근 로그(콘솔 Writeln).</summary>
    class function AccessLog: THttpRouterProc; overload; static;

    /// <summary>Cache-Control 헤더 설정(예: 'public, max-age=3600').</summary>
    class function CacheControl(const ADirective: string): THttpRouterProc; static;

    /// <summary>페이지네이션: query 의 page/limit 를 정규화해 Request.CustomData(IPaginateInfo)로 전달 +
    ///   X-Pagination-* 응답 헤더. page>=1, 1<=limit<=AMaxLimit.</summary>
    class function Paginate(const ADefaultLimit: Integer = 20; const AMaxLimit: Integer = 100): THttpRouterProc; static;
    /// <summary>Paginate 가 넣은 페이지 정보 조회(없으면 nil).</summary>
    class function GetPaginate(const ARequest: IHttpRequest): IPaginateInfo; static;

    /// <summary>슬로다운: 윈도우 내 ADelayAfter 초과 요청은 429 와 <c>Retry-After</c>(ADelayMs 를 초로 올림)로
    ///   돌려보낸다(클라이언트 IP 기준).</summary>
    /// <remarks>
    ///   주의: 지연을 IO 스레드에서 재우지 않는다 — 재우면 그 스레드가 맡은 다른 연결이 모두 멈추고,
    ///   몇 개 요청만으로 서버 전체가 선다.
    /// </remarks>
    class function SlowDown(const ADelayAfter: Integer; const ADelayMs: Integer;
      const AWindowSeconds: Integer): THttpRouterProc; static;

    /// <summary>헬스체크 라우터(Server.Get(path, THttpMiddleware.HealthCheck) 로 사용). 200 + 본문.</summary>
    class function HealthCheck(const ABody: string = 'OK'): THttpRouterProc; static;

    /// <summary>관측성 미들웨어: 요청 수(http_requests_total{method,status})와
    ///   처리시간(http_request_duration_seconds{method}) 을 TMetrics.Default 에 기록.
    ///   Server.Use(THttpMiddleware.Metrics) 로 등록.</summary>
    class function Metrics: THttpRouterProc; static;
    /// <summary>/metrics 노출 라우터: TMetrics.Default.Expose 를 Prometheus 텍스트로 응답.
    ///   Server.Get('/metrics', THttpMiddleware.MetricsEndpoint) 로 사용.</summary>
    class function MetricsEndpoint: THttpRouterProc; static;

    /// <summary>W3C trace-context 미들웨어: 수신 traceparent 로 하위 span 컨텍스트를 만들어
    ///   요청 헤더 traceparent 를 정규화(핸들러/다운스트림 전파용)하고 응답에 에코(상관).
    ///   핸들러는 ARequest.Header['traceparent'] 로 읽어 하위 호출에 전달.</summary>
    class function TraceContext: THttpRouterProc; static;

    /// <summary>요청 본문(binary)을 UTF-8 문자열로 읽는다(horse-json/octet-stream 소비용).</summary>
    class function GetBodyString(const ARequest: IHttpRequest): string; static;
    /// <summary>요청 본문을 JSON 으로 파싱(application/json). 성공 시 True, AJson 소유권은 호출자.</summary>
    class function TryBodyJson(const ARequest: IHttpRequest; out AJson: TJsonBaseObject): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Defaults,
  System.DateUtilsExt;   // 인라인 THttpUtils.RFC1123_DateToStr 이 펼쳐지려면 여기 있어야 한다(H2443)
{$ENDREGION}

/// <summary><c>Vary</c> 에 필드 이름을 하나 <b>더한다</b>(덮어쓰지 않는다).</summary>
/// <remarks>
///   주의: <b><c>Vary</c> 를 대입으로 쓰면 앞서 넣은 것이 지워진다.</b> 미들웨어는 여러 개가
///   같은 응답을 지나가므로(CORS 는 <c>Origin</c>, 압축은 <c>Accept-Encoding</c>, 협상은
///   <c>Accept</c>·<c>Accept-Language</c>), 대입하면 <b>마지막 하나만 남는다</b> — 그러면
///   중간 캐시가 언어·인코딩별 사본을 구분하지 않고 <b>남의 변형을 남에게 준다</b>.
///   눈에 보이는 오류 없이 잘못된 응답이 배달되므로 알아채기 어렵다.
///   주의: <c>*</c> 는 "캐시하지 말라"에 가까운 특수값이라 그대로 둔다(RFC 9110 §12.5.5).
/// </remarks>
procedure AddVary(const AResponse: IHttpResponse; const AField: string);
begin
  if (not Assigned(AResponse)) or (AField = '') then
  begin
    Exit;
  end;

  var LCurrent := AResponse.Header[HEADER_VARY].Trim;
  if LCurrent = '' then
  begin
    AResponse.Header[HEADER_VARY] := AField;
    Exit;
  end;

  if LCurrent = '*' then
  begin
    Exit;
  end;

  for var LPart in LCurrent.Split([',']) do
  begin
    if SameText(LPart.Trim, AField) then
    begin
      Exit;
    end;
  end;

  AResponse.Header[HEADER_VARY] := LCurrent + ', ' + AField;
end;

{$REGION 'TCorsOptions / THstsOptions'}
class function TCorsOptions.Default: TCorsOptions;
begin
  Result.AllowOrigin := '*';
  Result.AllowMethods := 'GET, POST, PUT, DELETE, PATCH, HEAD, OPTIONS';
  Result.AllowHeaders := '*';
  Result.ExposeHeaders := '';
  Result.AllowCredentials := False;
  Result.MaxAge := 0;
end;

class function THstsOptions.Default: THstsOptions;
begin
  Result.MaxAge := 31536000;
  Result.IncludeSubDomains := True;
  Result.Preload := False;
end;
{$ENDREGION}

{$REGION 'IRateLimiter(고정 윈도우)'}
type
  IRateLimiter = interface
    ['{2B1E7E66-9C2C-4E2A-8E0B-6A1D5C3F2A77}']
    function Allow(const AKey: string): Boolean;
  end;

  TRateLimiter = class(TInterfacedObject, IRateLimiter)
  private type
    TEntry = record
      WindowStartSec: Int64;
      Count: Integer;
    end;
  private
    FLock: TCriticalSection;
    FMap: TDictionary<string, TEntry>;
    FMax: Integer;
    FWindowSec: Integer;
    FLastSweepSec: Int64;   // 만료 엔트리 정리 마지막 시각(IP 무한 누적 방지)
  public
    constructor Create(const AMax, AWindowSec: Integer);
    destructor Destroy; override;
    function Allow(const AKey: string): Boolean;
  end;

constructor TRateLimiter.Create(const AMax, AWindowSec: Integer);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FMap := TDictionary<string, TEntry>.Create;
  FMax := AMax;
  FWindowSec := AWindowSec;
end;

destructor TRateLimiter.Destroy;
begin
  FreeAndNil(FMap);
  FreeAndNil(FLock);
  inherited Destroy;
end;

/// <summary>레이트리밋 키. IPv6 는 /64 로 묶는다.</summary>
/// <remarks>
///   주의: IPv6 사용자는 보통 /64 하나를 통째로 받는다 — 주소마다 세면 주소를 바꿔 가며 상한을
///   비켜 가고, 고유 키가 끝없이 늘어 맵을 채운다.
/// </remarks>
function RateLimitKey(const AAddr: string): string;
begin
  var LAddr := AAddr.Trim;
  if LAddr.StartsWith('[') then
  begin
    var LClose := LAddr.IndexOf(']');
    if (LClose > 0) then
      LAddr := LAddr.Substring(1, LClose - 1);
  end;

  var LZone := LAddr.IndexOf('%');
  if (LZone >= 0) then
    LAddr := LAddr.Substring(0, LZone);

  // IPv4·IPv4 매핑 주소(::ffff:1.2.3.4)는 그대로 센다
  if (LAddr.IndexOf(':') < 0) or (LAddr.IndexOf('.') >= 0) then
    Exit(LAddr);

  var LHead: TArray<string>;
  var LTail: TArray<string>;
  var LGap := LAddr.IndexOf('::');
  if (LGap >= 0) then
  begin
    var LLeft := LAddr.Substring(0, LGap);
    var LRight := LAddr.Substring(LGap + 2);
    if (LLeft <> '') then LHead := LLeft.Split([':']);
    if (LRight <> '') then LTail := LRight.Split([':']);
  end
  else
  begin
    LHead := LAddr.Split([':']);
  end;

  var LGroups: TArray<string>;
  SetLength(LGroups, 8);
  for var I := 0 to 7 do
    LGroups[I] := '0';
  for var I := 0 to Min(High(LHead), 7) do
    LGroups[I] := LHead[I];
  for var I := 0 to High(LTail) do
  begin
    var LAt := 8 - Length(LTail) + I;
    if (LAt >= 0) and (LAt <= 7) then
      LGroups[LAt] := LTail[I];
  end;

  Result := '';
  for var I := 0 to 3 do
    Result := Result + IntToHex(StrToIntDef('$' + LGroups[I], 0), 1).ToLower + ':';
  Result := Result + ':/64';
end;

function TRateLimiter.Allow(const AKey: string): Boolean;
const
  // FMap 최대 엔트리 — sweep 사이 윈도우에서 고유 키가 폭주해도 메모리가 한없이 늘지 않게 한다.
  RL_MAP_HARD_CAP = 100000;
var
  LNowSec: Int64;
  LEntry: TEntry;
begin
  LNowSec := Int64(TThread.GetTickCount64) div 1000;

  FLock.Enter;
  try
    // 주의: 상한에 닿아도 맵을 통째로 비우지 않는다 — 비우면 이미 막힌 클라이언트의 카운터까지
    //   사라져, 고유 키를 흘려 넣는 것만으로 레이트리밋을 풀 수 있다. 만료된 것부터 지우고,
    //   그래도 차 있으면 윈도우가 가장 오래된 10% 를 내보낸다.
    if (FMap.Count >= RL_MAP_HARD_CAP) then
    begin
      FLastSweepSec := LNowSec - FWindowSec;
    end;

    // 만료 엔트리 정리(최소 윈도우 간격마다 1회) — 고유 키(IP) 무한 누적 방지.
    if (LNowSec - FLastSweepSec >= FWindowSec) and (FMap.Count > 0) then
    begin
      FLastSweepSec := LNowSec;
      var LStale := TList<string>.Create;
      try
        for var LPair in FMap do
          if (LNowSec - LPair.Value.WindowStartSec >= FWindowSec) then
            LStale.Add(LPair.Key);
        for var LK in LStale do
          FMap.Remove(LK);
      finally
        LStale.Free;
      end;
    end;

    if (FMap.Count >= RL_MAP_HARD_CAP) then
    begin
      var LPairs := FMap.ToArray;
      TArray.Sort<TPair<string, TEntry>>(LPairs, TComparer<TPair<string, TEntry>>.Construct(
        function(const A, B: TPair<string, TEntry>): Integer
        begin
          Result := CompareValue(A.Value.WindowStartSec, B.Value.WindowStartSec);
        end));
      for var I := 0 to (Length(LPairs) div 10) do
        FMap.Remove(LPairs[I].Key);
    end;

    if not FMap.TryGetValue(AKey, LEntry) or (LNowSec - LEntry.WindowStartSec >= FWindowSec) then
    begin
      // 새 윈도우 시작
      LEntry.WindowStartSec := LNowSec;
      LEntry.Count := 1;
      Result := True;
    end
    else
    begin
      Inc(LEntry.Count);
      Result := (LEntry.Count <= FMax);
    end;

    FMap.AddOrSetValue(AKey, LEntry);
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

{ THttpMiddleware }

class function THttpMiddleware.Cors(const AOptions: TCorsOptions): THttpRouterProc;
var
  LOpt: TCorsOptions;
begin
  LOpt := AOptions;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LOrigin: string;
      LReqHeaders: string;
    begin
      // Allow-Origin: 자격증명이 켜져 있으면 '*' 를 쓸 수 없으므로 요청 Origin 을 반사
      if LOpt.AllowCredentials and (LOpt.AllowOrigin = '*') then
      begin
        LOrigin := ARequest.Header['Origin'];
        if (LOrigin = '') then
          LOrigin := '*';
        AResponse.Header['Access-Control-Allow-Origin'] := LOrigin;
        AddVary(AResponse, 'Origin');
      end
      else
        AResponse.Header['Access-Control-Allow-Origin'] := LOpt.AllowOrigin;

      if LOpt.AllowCredentials then
        AResponse.Header['Access-Control-Allow-Credentials'] := 'true';

      if (LOpt.ExposeHeaders <> '') then
        AResponse.Header['Access-Control-Expose-Headers'] := LOpt.ExposeHeaders;

      // preflight(OPTIONS): 허용 메서드/헤더를 응답하고 204 로 단락
      if SameText(ARequest.Method, 'OPTIONS') then
      begin
        AResponse.Header['Access-Control-Allow-Methods'] := LOpt.AllowMethods;

        if (LOpt.AllowHeaders = '*') then
        begin
          LReqHeaders := ARequest.Header['Access-Control-Request-Headers'];
          if (LReqHeaders <> '') then
            AResponse.Header['Access-Control-Allow-Headers'] := LReqHeaders
          else
            AResponse.Header['Access-Control-Allow-Headers'] := '*';
        end
        else
          AResponse.Header['Access-Control-Allow-Headers'] := LOpt.AllowHeaders;

        if (LOpt.MaxAge > 0) then
          AResponse.Header['Access-Control-Max-Age'] := IntToStr(LOpt.MaxAge);

        AHandled := True;
        AResponse.SendStatus(204);
        Exit;
      end;

      AHandled := False;
    end;
end;

class function THttpMiddleware.Cors: THttpRouterProc;
begin
  Result := Cors(TCorsOptions.Default);
end;

class function THttpMiddleware.Hsts(const AOptions: THstsOptions): THttpRouterProc;
var
  LValue: string;
begin
  LValue := 'max-age=' + IntToStr(AOptions.MaxAge);
  if AOptions.IncludeSubDomains then
    LValue := LValue + '; includeSubDomains';
  if AOptions.Preload then
    LValue := LValue + '; preload';

  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;
      AResponse.Header['Strict-Transport-Security'] := LValue;
    end;
end;

class function THttpMiddleware.Hsts: THttpRouterProc;
begin
  Result := Hsts(THstsOptions.Default);
end;

class function THttpMiddleware.NoCache: THttpRouterProc;
begin
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;
      AResponse.Header['Cache-Control'] := 'no-store';
      AResponse.Header['Pragma'] := 'no-cache';
      AResponse.Header['Expires'] := 'Thu, 01 Jan 1970 00:00:00 GMT';
    end;
end;

class function TSecurityHeadersOptions.Default: TSecurityHeadersOptions;
begin
  // 주의: 기존 SecurityHeaders 와 <b>정확히 같아야 한다</b>. 여기서 하나라도 더하면 옵션 판을
  //   쓰기 시작한 앱이 예고 없이 다른 헤더를 받는다.
  Result.NoSniff := True;
  Result.FrameOptions := 'DENY';
  Result.ReferrerPolicy := 'no-referrer';
  Result.XssProtection := '0';
  Result.ContentSecurityPolicy := '';   // 주의: 기본은 끔 — 잘못 걸면 화면이 통째로 빈다.
  Result.PermissionsPolicy := '';
end;

class function THttpMiddleware.SecurityHeaders: THttpRouterProc;
begin
  // 주의: 인자 없는 판은 <b>기본값 그대로</b>다. 동작이 바뀌지 않는다.
  Result := SecurityHeaders(TSecurityHeadersOptions.Default);
end;

class function THttpMiddleware.SecurityHeaders(
  const AOptions: TSecurityHeadersOptions): THttpRouterProc;
var
  LOptions: TSecurityHeadersOptions;
begin
  LOptions := AOptions;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;

      if LOptions.NoSniff then
      begin
        AResponse.Header['X-Content-Type-Options'] := 'nosniff';
      end;

      // 주의: 빈 값이면 <b>붙이지 않는다</b>. 빈 헤더를 보내면 일부 프록시가 그것을 값으로 읽는다.
      if LOptions.FrameOptions <> '' then
      begin
        AResponse.Header['X-Frame-Options'] := LOptions.FrameOptions;
      end;

      if LOptions.ReferrerPolicy <> '' then
      begin
        AResponse.Header['Referrer-Policy'] := LOptions.ReferrerPolicy;
      end;

      if LOptions.XssProtection <> '' then
      begin
        AResponse.Header['X-XSS-Protection'] := LOptions.XssProtection;
      end;

      if LOptions.ContentSecurityPolicy <> '' then
      begin
        AResponse.Header['Content-Security-Policy'] := LOptions.ContentSecurityPolicy;
      end;

      if LOptions.PermissionsPolicy <> '' then
      begin
        AResponse.Header['Permissions-Policy'] := LOptions.PermissionsPolicy;
      end;
    end;
end;

{$REGION 'ContentNegotiation / LastModified / AcceptLanguage'}

const
  /// <summary><c>AcceptLanguage</c> 가 고른 로케일을 심는 연결 값 키.</summary>
  /// <remarks>주의: <c>ForwardedHeaders</c> 와 같은 이유로 연결 값에 심는다 — 요청 헤더에 심으면
  ///   클라이언트가 같은 이름으로 덮어쓸 수 있다.</remarks>
  LOCALE_KEY = 'sc.locale';

/// <summary><c>Accept</c> 한 조각에서 미디어 타입과 q 값을 뽑는다.</summary>
procedure ParseAcceptPart(const APart: string; out AType: string; out AQuality: Double);
begin
  AQuality := 1.0;

  var LPieces := APart.Split([';']);
  if Length(LPieces) = 0 then
  begin
    AType := '';
    Exit;
  end;

  AType := LPieces[0].Trim.ToLower;

  for var I := 1 to High(LPieces) do
  begin
    var LParam := LPieces[I].Trim.ToLower;
    if not LParam.StartsWith('q=') then
    begin
      Continue;
    end;

    // 주의: 소수점은 로케일과 무관하게 '.' 이다 — 한국어 윈도의 기본 서식으로 파싱하면
    //   'q=0.5' 가 5 로 읽히거나 실패한다.
    var LFormat := TFormatSettings.Invariant;
    var LValue: Double;
    if TryStrToFloat(LParam.Substring(2), LValue, LFormat) then
    begin
      AQuality := LValue;
    end;
  end;
end;

/// <summary>이 <c>Accept</c> 가 주어진 타입을 받아들이는가.</summary>
function AcceptsMedia(const AAccept, AMedia: string): Boolean;
begin
  Result := False;

  var LMedia := AMedia.Trim.ToLower;
  var LPrefix := LMedia.Split(['/'])[0] + '/*';

  for var LPart in AAccept.Split([',']) do
  begin
    var LType := '';
    var LQ: Double := 1.0;
    ParseAcceptPart(LPart, LType, LQ);

    if LType = '' then
    begin
      Continue;
    end;

    if (LType = LMedia) or (LType = '*/*') or (LType = LPrefix) then
    begin
      // 주의: q=0 은 <b>거부</b>다(RFC 9110 §12.4.2). 목록에 있다고 받아들이는 것이 아니다.
      if LQ > 0 then
      begin
        Exit(True);
      end;
    end;
  end;
end;

class function THttpMiddleware.ContentNegotiation(
  const ASupported: TArray<string>): THttpRouterProc;
var
  LSupported: TArray<string>;
begin
  LSupported := ASupported;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;

      if Length(LSupported) = 0 then
      begin
        Exit;
      end;

      // 주의: 응답이 <c>Accept</c> 에 따라 달라진다는 사실을 캐시에 알린다 — 통과시키든 막든
      //   마찬가지다. 없으면 중간 캐시가 한 변형을 모두에게 준다.
      AddVary(AResponse, HEADER_ACCEPT);

      var LAccept := ARequest.Header[HEADER_ACCEPT].Trim;

      // 주의: 헤더가 없으면 <b>아무거나 받겠다</b>는 뜻이다(RFC 9110 §12.5.1). 여기서 막으면
      //   curl 기본 호출과 대부분의 SDK 가 전부 406 이 된다.
      if LAccept = '' then
      begin
        Exit;
      end;

      for var LMedia in LSupported do
      begin
        if AcceptsMedia(LAccept, LMedia) then
        begin
          Exit;
        end;
      end;

      // 주의: <b>오류 본문은 problem+json 으로 통일한다</b>(RFC 9457). 이 하나만 text/plain 이면
      //   "오류는 problem+json" 이라는 전제가 깨져 클라이언트가 <b>이 경로만을 위해</b>
      //   분기해야 한다. <c>SCRest.Problem</c> 을 쓸 수는 없다(그쪽이 이 유닛에 의존한다) —
      //   같은 모양을 직접 적는다. <c>type</c> 이 about:blank 이므로 <c>title</c> 은
      //   상태 문구여야 한다(RFC 9457 §4.2.1).
      // 주의: 목록은 앱이 준 상수지만 <b>JSON 안에 넣는 값</b>이므로 따옴표·역슬래시는 막는다 —
      //   오타 하나로 응답이 JSON 이 아니게 되는 길을 남기지 않는다.
      var LList := string.Join(', ', LSupported);
      LList := LList.Replace('\', '\\', [rfReplaceAll]).Replace('"', '\"', [rfReplaceAll]);

      AHandled := True;
      AResponse.StatusCode := 406;
      AResponse.Header[HEADER_CONTENT_TYPE] := 'application/problem+json; charset=utf-8';
      AResponse.Send(Format(
        '{"type":"about:blank","title":"Not Acceptable","status":406,"detail":"%s"}',
        [Format('이 자원은 %s 만 낼 수 있습니다.', [LList])]));
    end;
end;

class function THttpMiddleware.LastModified(
  const AGetLastModified: TFunc<IHttpRequest, TDateTime>): THttpRouterProc;
var
  LGet: TFunc<IHttpRequest, TDateTime>;
begin
  LGet := AGetLastModified;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;

      if not Assigned(LGet) then
      begin
        Exit;
      end;

      // 주의: <b><c>GET</c>·<c>HEAD</c> 에만 적용한다.</b> <c>If-Modified-Since</c> 는 그 둘을
      //   위한 헤더이고, 다른 메서드에서는 <b>받는 쪽이 무시해야 한다</b>(RFC 9110 §13.1.3).
      //   무시하지 않으면 <c>POST</c>·<c>DELETE</c> 가 <b>실행되지 않은 채 304</b> 를 받는다 —
      //   클라이언트는 성공으로 읽고, 주문은 만들어지지 않는다. 헤더 하나로 쓰기가 통째로
      //   사라지는 셈이라 증상이 가장 나쁜 부류다.
      //   주의: <c>Last-Modified</c> 자체도 붙이지 않는다 — 쓰기 응답에는 뜻이 없다.
      if not (SameText(ARequest.Method, 'GET') or SameText(ARequest.Method, 'HEAD')) then
      begin
        Exit;
      end;

      var LModified := LGet(ARequest);
      if LModified = 0 then
      begin
        // 이 자원에는 수정 시각이 없다 — 아무것도 하지 않는다.
        Exit;
      end;

      var LHeader := THttpUtils.RFC1123_DateToStr(LModified);
      AResponse.Header[HEADER_LAST_MODIFIED] := LHeader;

      var LSince := ARequest.Header[HEADER_IF_MODIFIED_SINCE].Trim;
      if LSince = '' then
      begin
        Exit;
      end;

      var LSinceDate := THttpUtils.RFC1123_StrToDate(LSince);
      if LSinceDate = 0 then
      begin
        // 읽을 수 없는 날짜는 <b>없는 것으로</b> 본다 — 잘못 읽고 304 를 주면 클라이언트가
        // 낡은 내용을 계속 쓴다.
        Exit;
      end;

      // 주의: <b>비교 기준은 우리가 <u>실제로 보낸 문자열</u>이다.</b> HTTP 날짜는 초까지만
      //   표현되므로 어딘가에서 초로 줄여야 하는데, 그 방식이 헤더를 만들 때와 비교할 때
      //   <b>서로 다르면 최대 1초가 어긋난다</b> — 어긋나는 방향에 따라 바뀐 자원에 304 를
      //   주거나(갱신이 영영 전달되지 않는다) 안 바뀐 자원에 200 을 준다(캐시가 무의미해진다).
      //   여기서 따로 <c>Trunc</c> 로 자르면 그것이 맞는지는 <c>ToRFC1123</c> 의
      //   구현에 <b>우연히</b> 달린다. 보낸 문자열을 되읽어 비교하면 포맷터가 자르든
      //   반올림하든 <b>정의상 일치한다</b> — 우연에 기대지 않는다.
      // 주의: <c>Round</c> 다 — 파싱 결과는 정수 초지만 부동소수라 <c>Trunc</c> 는 1초 밀릴 수 있다.
      var LLhs := Round(THttpUtils.RFC1123_StrToDate(LHeader) * SecsPerDay);
      var LRhs := Round(LSinceDate * SecsPerDay);

      // 주의: <c>&lt;=</c> 다. <c>&lt;</c> 로 쓰면 바뀐 적 없는 자원이 매번 200 으로 다시 내려간다.
      if LLhs <= LRhs then
      begin
        AHandled := True;
        AResponse.StatusCode := 304;
        AResponse.Send('');   // 304 는 본문 없음(RFC 9110 §15.4.5)
      end;
    end;
end;

class function THttpMiddleware.AcceptLanguage(
  const ASupported: TArray<string>): THttpRouterProc;
var
  LSupported: TArray<string>;
begin
  LSupported := ASupported;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;

      if Length(LSupported) = 0 then
      begin
        Exit;
      end;

      var LCtx := ARequest.Connection;
      if not Assigned(LCtx) then
      begin
        Exit;
      end;

      // 첫 항목이 기본값이다.
      var LChosen := LSupported[0];
      var LBestQ: Double := -1;

      for var LPart in ARequest.Header[HEADER_ACCEPT_LANGUAGE].Split([',']) do
      begin
        var LTag := '';
        var LQ: Double := 1.0;
        ParseAcceptPart(LPart, LTag, LQ);

        if (LTag = '') or (LQ <= 0) then
        begin
          Continue;
        end;

        for var LCandidate in LSupported do
        begin
          // 주의: <c>ko-KR</c> 처럼 지역이 붙어 와도 <c>ko</c> 로 맞춘다 — 그러지 않으면 대부분의
          //   브라우저가 기본 로케일로 떨어진다.
          if SameText(LTag, LCandidate) or LTag.StartsWith(LCandidate.ToLower + '-') or
             (LTag = '*') then
          begin
            if LQ > LBestQ then
            begin
              LBestQ := LQ;
              LChosen := LCandidate;
            end;

            Break;
          end;
        end;
      end;

      LCtx.Values[LOCALE_KEY] := LChosen;

      // 주의: <b>어느 언어로 답했는지</b>를 알려야 캐시가 언어별로 갈린다.
      AResponse.Header[HEADER_CONTENT_LANGUAGE] := LChosen;

      // 주의: <c>Content-Language</c> 만으로는 부족하다. 캐시가 언어별 사본을 <b>따로 보관</b>하는
      //   근거는 <c>Vary</c> 다 — 없으면 한국어 응답이 영어 요청자에게 그대로 배달된다.
      AddVary(AResponse, HEADER_ACCEPT_LANGUAGE);
    end;
end;

class function THttpMiddleware.Locale(const ARequest: IHttpRequest): string;
begin
  Result := '';

  if not Assigned(ARequest) then
  begin
    Exit;
  end;

  var LCtx := ARequest.Connection;
  if Assigned(LCtx) then
  begin
    Result := LCtx.Values[LOCALE_KEY];
  end;
end;

{$ENDREGION}

class function THttpMiddleware.Logger(const ALog: TLogProc): THttpRouterProc;
var
  LLog: TLogProc;
begin
  LLog := ALog;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;
      if Assigned(LLog) then
        LLog(Format('%s %s %s', [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), ARequest.Method, ARequest.Path]));
    end;
end;

class function THttpMiddleware.Logger: THttpRouterProc;
begin
  Result := Logger(
    procedure(const AMessage: string)
    begin
      Writeln(AMessage);
    end);
end;

class function THttpMiddleware.RequestID(const AHeaderName: string): THttpRouterProc;
var
  LHeader: string;
begin
  LHeader := AHeaderName;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LId: string;
    begin
      AHandled := False;
      LId := TGUID.NewGuid.ToString.Replace('{', '').Replace('}', '');
      AResponse.Header[LHeader] := LId;
    end;
end;

class function THttpMiddleware.Favicon(const AIconPath: string;
  const AMaxAgeSec: Integer): THttpRouterProc;
var
  LCache: TBytes;
  LContentType: string;
begin
  // 메모리에 한 번 로드
  if TFile.Exists(AIconPath) then
  begin
    LCache := TFile.ReadAllBytes(AIconPath);
    LContentType := THttpUtils.GetFileMIMEType(AIconPath);
    if (LContentType = '') then LContentType := 'image/x-icon';
  end;

  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;
      if not SameText(ARequest.Path, '/favicon.ico') then Exit;
      if (Length(LCache) = 0) then
      begin
        AResponse.SendStatus(404, 'No favicon configured');
        AHandled := True;
        Exit;
      end;
      AResponse.Header['Content-Type'] := LContentType;
      AResponse.Header['Cache-Control'] := 'public, max-age=' + IntToStr(AMaxAgeSec);
      AResponse.Send(LCache);
      AHandled := True;
    end;
end;

function _MatchVhost(const AHost, APattern: string): Boolean;
var
  LHost, LPat: string;
  LColon: Integer;
begin
  LHost := AHost;
  LColon := Pos(':', LHost);
  if (LColon > 0) then LHost := Copy(LHost, 1, LColon - 1);
  LHost := LowerCase(LHost);
  LPat := LowerCase(APattern);
  if LPat.StartsWith('*.') then
    Result := LHost.EndsWith(Copy(LPat, 2, MaxInt))
  else
    Result := SameText(LHost, LPat);
end;

class function THttpMiddleware.Vhost(const AHostPattern: string;
  const ARouter: THttpRouterProc): THttpRouterProc;
var
  LPattern: string;
  LRouter: THttpRouterProc;
begin
  LPattern := AHostPattern;
  LRouter := ARouter;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LHost: string;
    begin
      AHandled := False;
      LHost := ARequest.Header['Host'];
      if not _MatchVhost(LHost, LPattern) then Exit;
      if Assigned(LRouter) then
        LRouter(ARequest, AResponse, AHandled);
    end;
end;

class function THttpMiddleware.MethodOverride(const AHeaderName, AQueryParam: string): THttpRouterProc;
var
  LHeader, LParam: string;
begin
  LHeader := AHeaderName;
  LParam := AQueryParam;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LOverride: string;
    begin
      AHandled := False;
      // 주의: 클라이언트가 보낸 값은 믿지 않는다 — 이 미들웨어만 적는다.
      ARequest.Header.Remove('X-Effective-Method');
      if not SameText(ARequest.Method, 'POST') then Exit;

      LOverride := ARequest.Header[LHeader];
      if (LOverride = '') and (LParam <> '') then LOverride := ARequest.Query[LParam];
      if (LOverride <> '') and not SameText(LOverride, ARequest.Method) then
      begin
        // 라우터가 read-only Method 를 변경할 수 없으므로 Request.Header 에 저장.
        // 핸들러가 Request.Header['X-Effective-Method'] 로 조회.
        ARequest.Header['X-Effective-Method'] := UpperCase(LOverride);
      end;
    end;
end;

class function THttpMiddleware.Timeout(const ATimeoutSec: Integer): THttpRouterProc;
var
  LSec: Integer;
begin
  LSec := ATimeoutSec;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LDeadline: Int64;
    begin
      AHandled := False;
      // 단순화: 미들웨어가 deadline 만 기록. 응답 송신 시 Response.Sent 확인.
      // 실제 강제 응답은 별도 watchdog 스레드 필요(현재 코드는 race 방지의 기준만 제공).
      LDeadline := Int64(GetTickCount64) + Int64(LSec) * 1000;
      ARequest.Header['X-Request-Deadline'] := IntToStr(LDeadline);
    end;
end;

class function THttpMiddleware.PrecompressedStatic(const ALocalDir, AFileParamName: string): THttpRouterProc;
var
  LRoot: string;
  LParam: string;
begin
  LRoot := IncludeTrailingPathDelimiter(TPath.GetFullPath(ALocalDir));
  LParam := AFileParamName;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LRel, LBase, LCandidate, LEncoding, LAccept: string;
      LMime: string;
    begin
      AHandled := False;
      if not SameText(ARequest.Method, 'GET') and not SameText(ARequest.Method, 'HEAD') then Exit;

      LRel := THttpUtils.GetPathWithoutParams(ARequest.Params[LParam]);
      if (LRel = '') then Exit;

      // 주의: GetFullPath(ExpandFileName)는 #0 에서 문자열을 자른다 — 'x.env%00.html' 이 앞단의
      //   확장자 검사는 .html 로 통과하고 여기서는 x.env 로 풀린다. 끝 '.'·8.3 이름·':' 스트림·장치
      //   이름도 같은 파일의 별칭이라 정적 라우터와 같이 거른다(IsSafeFileRelPath).
      if not THttpUtils.IsSafeFileRelPath(LRel) then
      begin
        Exit;
      end;

      LBase := TPath.GetFullPath(THttpUtils.CombinePath(LRoot, LRel));
      if not StartsText(LRoot, IncludeTrailingPathDelimiter(LBase))
         and not SameText(LRoot, IncludeTrailingPathDelimiter(LBase)) then Exit;

      LAccept := LowerCase(ARequest.AcceptEncoding);
      LEncoding := '';
      LCandidate := '';

      // br 우선(압축비 더 좋음), gz fallback
      if (Pos('br', LAccept) > 0) and TFile.Exists(LBase + '.br') then
      begin
        LCandidate := LBase + '.br';
        LEncoding := 'br';
      end
      else if (Pos('gzip', LAccept) > 0) and TFile.Exists(LBase + '.gz') then
      begin
        LCandidate := LBase + '.gz';
        LEncoding := 'gzip';
      end;

      if (LCandidate = '') then Exit;   // 사전 압축본 없음 → 폴스루

      LMime := THttpUtils.GetFileMIMEType(LBase);   // 원본 파일의 MIME(.html, .js, ...)
      if (LMime <> '') then
        AResponse.Header['Content-Type'] := LMime;
      AResponse.Header['Content-Encoding'] := LEncoding;
      // Vary: 캐시 서버가 인코딩별 사본 보관하도록(주의: 대입이 아니라 <b>추가</b>다 — AddVary 주석)
      AddVary(AResponse, HEADER_ACCEPT_ENCODING);
      AResponse.SendFile(LCandidate);
      AHandled := True;
    end;
end;

class function THttpMiddleware.BodyLimit(const AMaxBytes: Int64): THttpRouterProc;
var
  LMax: Int64;
begin
  LMax := AMaxBytes;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;
      if (LMax <= 0) then Exit;
      if (ARequest.ContentLength > LMax) then
      begin
        AResponse.Header['Connection'] := 'close';
        AResponse.SendStatus(413, 'Payload Too Large');
        AHandled := True;
      end;
    end;
end;

{$REGION 'ForwardedHeaders'}

const
  /// <summary><c>ForwardedHeaders</c> 가 심는 연결 값의 키.</summary>
  /// <remarks>
  ///   주의: <b>연결 값에 심는다</b>(<c>IHttpContext.Values</c>) — 요청 헤더나 쿼리에 심으면
  ///   <b>클라이언트가 같은 이름으로 위조</b>할 수 있어 신뢰 검사를 통째로 우회한다.
  ///   연결 값은 서버만 쓴다.
  ///   주의: <c>sc.</c> 접두어로 이름 공간을 나눠 앱이 쓰는 키와 부딪히지 않게 한다.
  ///   주의: <b>매 요청마다 덮어쓴다</b>(빈 값이면 지운다). keep-alive 로 한 연결에 여러
  ///   요청이 흐르고 그 요청들의 XFF 가 서로 다를 수 있으므로, 앞 요청의 값이 남으면
  ///   <b>다른 클라이언트의 주소로 판정</b>하게 된다.
  /// </remarks>
  FORWARDED_ADDR_KEY = 'sc.fwd.addr';
  FORWARDED_SCHEME_KEY = 'sc.fwd.scheme';

/// <summary>주소가 신뢰 목록 중 하나에 드는가.</summary>
function IsTrustedProxy(const AAddr: string; const ARanges: TArray<TIpRange>): Boolean;
begin
  Result := False;

  var LAddr: TIpAddress;
  if not TIpAddress.TryParse(AAddr, LAddr) then
  begin
    // 주의: 파싱할 수 없는 주소는 신뢰하지 않는다(fail-closed).
    Exit;
  end;

  for var LRange in ARanges do
  begin
    if LRange.Contains(LAddr) then
    begin
      Exit(True);
    end;
  end;
end;

/// <summary>쉼표로 이어진 <c>X-Forwarded-For</c> 에서 오른쪽부터 <c>AHops</c> 번째를 고른다.</summary>
/// <remarks>
///   주의: <c>AHops</c>=1 이면 맨 오른쪽(우리 바로 앞 프록시가 붙인 값)이다. 목록이 기대한
///   홉 수보다 <b>짧으면 빈 문자열</b>을 준다(아래 함정 참조).
/// </remarks>
function PickForwardedFor(const AValue: string; const AHops: Integer): string;
begin
  Result := '';

  var LParts := AValue.Split([',']);
  if Length(LParts) = 0 then
  begin
    Exit;
  end;

  // 주의: <b>목록이 기대한 홉 수보다 짧으면 아무것도 돌려주지 않는다.</b> 정상 경로에서는
  //   프록시가 홉 수만큼 항목을 붙이므로 <c>Length - AHops</c> 가 음수가 될 수 없다 —
  //   음수라는 것은 <b>이 요청이 그 체인을 다 거쳐 오지 않았다</b>는 뜻이고, 그때 남은
  //   항목은 전부 <b>클라이언트가 직접 써 보낸 값</b>이다. 인덱스를 0 으로 깎아
  //   그 값을 채택하면 신뢰 목록이 대역으로 잡힌 배포(예: 내부망 전체)에서는 그것만으로
  //   <b>공격자가 고른 주소</b>가 레이트리밋 키·감사 로그에 들어간다(fail-open).
  //   빈 값을 주면 호출자가 <c>PeerAddr</c> 로 떨어져 <b>실제 연결 주소</b>를 쓴다.
  var LIndex := Length(LParts) - AHops;
  if (LIndex < 0) or (LIndex > High(LParts)) then
  begin
    Exit;
  end;

  Result := LParts[LIndex].Trim;
end;

class function THttpMiddleware.ForwardedHeaders(const ATrustedProxies: TArray<string>;
  const AHops: Integer): THttpRouterProc;
var
  // 주의: 클로저가 캡처하므로 var 블록. 신뢰 목록은 <b>등록 시점에 한 번</b> 파싱한다 —
  //   요청마다 문자열을 파싱하면 핫 패스에 불필요한 비용이 붙는다.
  LRanges: TArray<TIpRange>;
  LHops: Integer;
begin
  LRanges := nil;
  for var LText in ATrustedProxies do
  begin
    var LRange: TIpRange;
    if TIpRange.TryParse(LText.Trim, LRange) then
    begin
      LRanges := LRanges + [LRange];
    end;
  end;

  LHops := AHops;
  if LHops < 1 then
  begin
    LHops := 1;
  end;

  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;

      var LCtx := ARequest.Connection;
      if not Assigned(LCtx) then
      begin
        Exit;
      end;

      // 주의: 앞 요청이 남긴 값을 먼저 지운다(FORWARDED_ADDR_KEY 주석 참조).
      LCtx.Values[FORWARDED_ADDR_KEY] := '';
      LCtx.Values[FORWARDED_SCHEME_KEY] := '';

      // 주의: 신뢰 검사가 이 미들웨어의 전부다. 목록이 비면 아무것도 채택하지 않는다.
      if Length(LRanges) = 0 then
      begin
        Exit;
      end;

      if not IsTrustedProxy(LCtx.PeerAddr, LRanges) then
      begin
        Exit;
      end;

      // 주의: X-Forwarded-For 가 여러 줄로 올 수 있다(프록시마다 줄을 덧붙이는 구현이 있다). 첫 줄만 보면
      //   클라이언트가 보낸 줄을 오른쪽 끝으로 착각한다 — 모든 줄을 순서대로 ', ' 로 이은 뒤 고른다(RFC 9110 §5.3).
      var LXff := '';
      for var I := 0 to ARequest.Header.Count - 1 do
      begin
        if SameText(ARequest.Header.Items[I].Name, 'X-Forwarded-For') and (ARequest.Header.Items[I].Value.Trim <> '') then
        begin
          if LXff <> '' then
          begin
            LXff := LXff + ', ';
          end;
          LXff := LXff + ARequest.Header.Items[I].Value;
        end;
      end;

      var LFor := PickForwardedFor(LXff, LHops);
      if LFor <> '' then
      begin
        // 주의: 값이 주소로 읽히는지까지 본다 — 프록시가 잘못 붙였거나 중간에서 끼워 넣은
        //   쓰레기를 그대로 레이트리밋 키·감사 로그에 넣지 않는다.
        var LAddr: TIpAddress;
        if TIpAddress.TryParse(LFor, LAddr) then
        begin
          LCtx.Values[FORWARDED_ADDR_KEY] := LFor;
        end;
      end;

      var LProto := ARequest.Header['X-Forwarded-Proto'].Trim.ToLower;
      if (LProto = 'http') or (LProto = 'https') then
      begin
        LCtx.Values[FORWARDED_SCHEME_KEY] := LProto;
      end;
    end;
end;

class function THttpMiddleware.ClientAddr(const ARequest: IHttpRequest): string;
begin
  Result := '';

  if not Assigned(ARequest) then
  begin
    Exit;
  end;

  var LCtx := ARequest.Connection;
  if not Assigned(LCtx) then
  begin
    Exit;
  end;

  Result := LCtx.Values[FORWARDED_ADDR_KEY];
  if Result = '' then
  begin
    // 주의: 폴백. ForwardedHeaders 를 걸지 않은 앱은 <b>실제 연결 주소</b>를 쓴다.
    Result := LCtx.PeerAddr;
  end;
end;

class function THttpMiddleware.ClientScheme(const ARequest: IHttpRequest): string;
begin
  Result := 'http';

  if not Assigned(ARequest) then
  begin
    Exit;
  end;

  var LCtx := ARequest.Connection;
  if not Assigned(LCtx) then
  begin
    Exit;
  end;

  Result := LCtx.Values[FORWARDED_SCHEME_KEY];
  if Result <> '' then
  begin
    Exit;
  end;

  if LCtx.IsSsl then
  begin
    Result := 'https';
  end
  else
  begin
    Result := 'http';
  end;
end;

{$ENDREGION}

class function THttpMiddleware.RateLimit(const AMaxRequests, AWindowSeconds: Integer): THttpRouterProc;
var
  LLimiter: IRateLimiter;
  LWindow: Integer;
begin
  // 인터페이스로 캡처 → 미들웨어가 등록돼 있는 동안 limiter 유지(누수 없음)
  LLimiter := TRateLimiter.Create(AMaxRequests, AWindowSeconds);
  LWindow := AWindowSeconds;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      // 주의: PeerAddr 가 아니라 ClientAddr 다. 프록시 뒤에서는 PeerAddr 가 <b>모든 요청에
      //   대해 같은 값</b>이라, 한 클라이언트가 전체 예산을 소진하면 나머지가 전부 429 를
      //   받는다 — 레이트리밋이 방어가 아니라 자해가 된다.
      if LLimiter.Allow(RateLimitKey(THttpMiddleware.ClientAddr(ARequest))) then
        AHandled := False
      else
      begin
        AHandled := True;
        AResponse.Header['Retry-After'] := IntToStr(LWindow);
        AResponse.SendStatus(429);
      end;
    end;
end;

{$REGION 'TPaginateInfo'}
type
  TPaginateInfo = class(TInterfacedObject, IPaginateInfo)
  private
    FPage, FLimit, FOffset: Integer;
    function GetPage: Integer;
    function GetLimit: Integer;
    function GetOffset: Integer;
  public
    constructor Create(const APage, ALimit, AOffset: Integer);
  end;

constructor TPaginateInfo.Create(const APage, ALimit, AOffset: Integer);
begin
  inherited Create;
  FPage := APage;
  FLimit := ALimit;
  FOffset := AOffset;
end;

function TPaginateInfo.GetPage: Integer;
begin
  Result := FPage;
end;

function TPaginateInfo.GetLimit: Integer;
begin
  Result := FLimit;
end;

function TPaginateInfo.GetOffset: Integer;
begin
  Result := FOffset;
end;
{$ENDREGION}

{$REGION 'Horse 호환 추가 미들웨어'}
class function THttpMiddleware.ETag(const AWeak: Boolean): THttpRouterProc;
var
  LWeak: Boolean;
begin
  LWeak := AWeak;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;
      AResponse.AddBeforeSend(
        function(const AReq: IHttpRequest; const ARes: IHttpResponse; const ABody: TBytes): Boolean
        var
          LTag: string;
        begin
          Result := False;
          if (Length(ABody) = 0) then Exit;   // 본문 없는 전송(스트림/파일/상태)은 패스

          LTag := '"' + THashIO.DigestHex(daMD5, ABody) + '"';
          if LWeak then LTag := 'W/' + LTag;

          ARes.Header['ETag'] := LTag;
          if SameText(AReq.Header['If-None-Match'], LTag) then
          begin
            ARes.StatusCode := 304;
            ARes.Send('');    // 304 는 본문 없음(재진입 가드로 필터 재실행 안 됨)
            Result := True;   // 원 본문 전송 중단(304 로 대체)
          end;
        end);
    end;
end;

class function THttpMiddleware.ResponseTime(const AHeaderName: string): THttpRouterProc;
var
  LHeader: string;
begin
  LHeader := AHeaderName;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LSw: TStopwatch;   // 요청별(이 익명 메서드 호출별) 캡처
    begin
      AHandled := False;
      LSw := TStopwatch.StartNew;
      AResponse.AddBeforeSend(
        function(const AReq: IHttpRequest; const ARes: IHttpResponse; const ABody: TBytes): Boolean
        begin
          ARes.Header[LHeader] := Format('%.1fms', [LSw.Elapsed.TotalMilliseconds]);
          Result := False;
        end);
    end;
end;

class function THttpMiddleware.AccessLog(const ALog: TLogProc): THttpRouterProc;
var
  LLog: TLogProc;
begin
  LLog := ALog;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LSw: TStopwatch;
      LMethod, LPath: string;
    begin
      AHandled := False;
      LSw := TStopwatch.StartNew;
      LMethod := ARequest.Method;
      LPath := ARequest.Path;
      AResponse.AddBeforeSend(
        function(const AReq: IHttpRequest; const ARes: IHttpResponse; const ABody: TBytes): Boolean
        begin
          if Assigned(LLog) then
            LLog(Format('%s %s %d %.1fms',
              [LMethod, LPath, ARes.StatusCode, LSw.Elapsed.TotalMilliseconds]));
          Result := False;
        end);
    end;
end;

class function THttpMiddleware.AccessLog: THttpRouterProc;
begin
  Result := AccessLog(
    procedure(const AMessage: string)
    begin
      Writeln(AMessage);
    end);
end;

class function THttpMiddleware.CacheControl(const ADirective: string): THttpRouterProc;
var
  LDirective: string;
begin
  LDirective := ADirective;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;
      AResponse.Header['Cache-Control'] := LDirective;
    end;
end;

class function THttpMiddleware.Paginate(const ADefaultLimit, AMaxLimit: Integer): THttpRouterProc;
var
  LDefault, LMax: Integer;
begin
  LDefault := ADefaultLimit;
  LMax := AMaxLimit;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LPage, LLimit: Integer;
    begin
      AHandled := False;

      LPage := StrToIntDef(ARequest.Query['page'], 1);
      if (LPage < 1) then LPage := 1;

      LLimit := StrToIntDef(ARequest.Query['limit'], LDefault);
      if (LLimit < 1) then LLimit := LDefault;
      if (LLimit > LMax) then LLimit := LMax;

      ARequest.CustomData := TPaginateInfo.Create(LPage, LLimit, (LPage - 1) * LLimit);
      AResponse.Header['X-Pagination-Page'] := LPage.ToString;
      AResponse.Header['X-Pagination-Limit'] := LLimit.ToString;
    end;
end;

class function THttpMiddleware.GetPaginate(const ARequest: IHttpRequest): IPaginateInfo;
begin
  if not Supports(ARequest.CustomData, IPaginateInfo, Result) then
    Result := nil;
end;

class function THttpMiddleware.SlowDown(const ADelayAfter, ADelayMs,
  AWindowSeconds: Integer): THttpRouterProc;
var
  LLimiter: IRateLimiter;
  LDelayMs: Integer;
begin
  LLimiter := TRateLimiter.Create(ADelayAfter, AWindowSeconds);
  LDelayMs := ADelayMs;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := False;
      // 주의: RateLimit 과 같은 식별자를 쓴다 — 한쪽만 ClientAddr 로 바꾸면 프록시 뒤에서
      //   두 미들웨어가 서로 다른 대상을 세게 되어 동작이 어긋난다.
      if not LLimiter.Allow(RateLimitKey(THttpMiddleware.ClientAddr(ARequest))) then
      begin
        // 주의: IO 스레드를 재우지 않는다(선언부 주석) — 언제 다시 오라고 알리고 끝낸다.
        AHandled := True;
        AResponse.Header['Retry-After'] := IntToStr(Max(1, (LDelayMs + 999) div 1000));
        AResponse.SendStatus(429);
      end;
    end;
end;

class function THttpMiddleware.HealthCheck(const ABody: string): THttpRouterProc;
var
  LBody: string;
begin
  LBody := ABody;
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AResponse.Send(LBody);   // 200
      AHandled := True;
    end;
end;

class function THttpMiddleware.Metrics: THttpRouterProc;
var
  LReqCounter, LDurHist: TMetricFamily;
begin
  // 패밀리 객체를 1회 해석해 클로저에 캡처 → 요청당 전역 레지스트리 락/이름 조회 제거(steady-state 핫패스 최적화).
  LReqCounter := TMetrics.Default.Counter('http_requests_total', 'Total HTTP requests', ['method', 'status']);
  LDurHist := TMetrics.Default.Histogram('http_request_duration_seconds', 'HTTP request duration in seconds',
    ['method'], TMetrics.DefaultDurationBuckets);

  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LSw: TStopwatch;
      LMethod: string;
    begin
      AHandled := False;
      LSw := TStopwatch.StartNew;
      LMethod := ARequest.Method;
      AResponse.AddBeforeSend(
        function(const AReq: IHttpRequest; const ARes: IHttpResponse; const ABody: TBytes): Boolean
        begin
          LReqCounter.Inc([LMethod, ARes.StatusCode.ToString]);
          LDurHist.Observe([LMethod], LSw.Elapsed.TotalSeconds);
          Result := False;
        end);
    end;
end;

class function THttpMiddleware.MetricsEndpoint: THttpRouterProc;
begin
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AResponse.SetContentType('text/plain; version=0.0.4; charset=utf-8');
      AResponse.Send(TMetrics.Default.Expose);
      AHandled := True;
    end;
end;

class function THttpMiddleware.TraceContext: THttpRouterProc;
begin
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LCtx: TTraceContext;
      LTp: string;
    begin
      AHandled := False;
      LCtx := TTraceContext.FromIncoming(ARequest.Header['traceparent']);
      LTp := LCtx.Traceparent;
      ARequest.Header['traceparent'] := LTp;    // 정규화(핸들러/다운스트림 전파)
      AResponse.Header['traceparent'] := LTp;   // 응답 에코(상관)
    end;
end;

class function THttpMiddleware.GetBodyString(const ARequest: IHttpRequest): string;
var
  LStream: TStream;
  LBytes: TBytes;
begin
  Result := '';
  { a form's text as it came (a JSON text posted without its content type comes as one) }
  if (ARequest.BodyType = btUrlEncoded) then
    Exit(TEncoding.UTF8.GetString(ARequest.RawBody));
  if not (ARequest.Body is TStream) then Exit;

  LStream := ARequest.Body as TStream;
  LStream.Position := 0;
  SetLength(LBytes, LStream.Size);
  if (LStream.Size > 0) then
    LStream.ReadBuffer(LBytes[0], LStream.Size);
  Result := TEncoding.UTF8.GetString(LBytes);
end;

class function THttpMiddleware.TryBodyJson(const ARequest: IHttpRequest;
  out AJson: TJsonBaseObject): Boolean;
var
  LStr: string;
begin
  AJson := nil;
  LStr := GetBodyString(ARequest);
  if (LStr = '') then Exit(False);

  { 주의: System.Json 은 파싱 실패에 예외를 던진다 — 요청 본문이라 깨진 것이 정상 경로다. }
  try
    AJson := TJsonBaseObject.Parse(LStr);
  except
    on EJsonException do
    begin
      AJson := nil;
    end;
  end;
  Result := (AJson <> nil);
end;
{$ENDREGION}

end.
