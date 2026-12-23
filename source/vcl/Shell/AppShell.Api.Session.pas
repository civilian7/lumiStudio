/// <summary>
///   세션·메뉴·실행·권한 서비스 계약 — 로그인 사용자와 토큰, 서버 메뉴 모델, 메뉴 실행, 화면별 권한과 감사.
/// </summary>
/// <remarks>
///   <para>주의: <b>클라이언트 권한 검사는 UX 다.</b> 서버는 같은 세션으로 모든 요청을 다시 판정한다 — 여기
///   계약은 무엇을 보이고 잠글지를 정할 뿐 보안 경계가 아니다.</para>
///   <para>주의: 토큰은 응답·로그·설정에 싣지 않는다. 웹 화면에는 일회용 티켓(<c>ExchangeTicket</c>)만 건넨다.</para>
///   <para>주의: 판 규칙 — 공개한 GUID·메서드 순서는 바꾸지 않는다. 늘리면 <c>I…2</c>.</para>
/// </remarks>
unit AppShell.Api.Session;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Value,
  AppShell.Permissions,
  AppShell.Api.Contrib;
{$ENDREGION}

const
  /// <summary>실행 종류 — 업무 화면(레지스트리 → 패키지 확보 → 열기).</summary>
  LAUNCH_MODULE = 'module';
  /// <summary>실행 종류 — 웹 화면.</summary>
  LAUNCH_WEB = 'web';
  /// <summary>실행 종류 — 허용 목록의 외부 프로그램.</summary>
  LAUNCH_EXEC = 'exec';
  /// <summary>실행 종류 — 셸 명령.</summary>
  LAUNCH_COMMAND = 'command';
  /// <summary>실행 종류 — 시스템 브라우저로 여는 주소(http·https 만).</summary>
  LAUNCH_URL = 'url';

type
  /// <summary>로그인 사용자(표시·자리 표시자용 최소 정보).</summary>
  TSessionUser = record
    /// <summary>사용자 ID. 비면 로그인 전.</summary>
    Id: string;
    /// <summary>표시 이름.</summary>
    Name: string;
    /// <summary>부서 코드(<c>{user.dept}</c>).</summary>
    Dept: string;
    /// <summary>역할 이름들.</summary>
    Roles: TArray<string>;
    /// <summary>로그인 전(ID 가 빔)인가.</summary>
    function IsEmpty: Boolean;
  end;

  /// <summary>
  ///   토큰 공급자 — 세션 공급자의 일부. 액세스 토큰은 메모리에만 두고, 갱신 토큰 저장은 구현의 몫이다.
  /// </summary>
  ITokenProvider = interface
    ['{388F17F8-D42F-45E7-A04B-7C0F8469BD93}']
    /// <summary>그 대상(audience)용 액세스 토큰. 만료가 가까우면 갱신한 뒤 준다. 없으면 빈 문자열.</summary>
    function  AccessTokenFor(const AAudience: string): string;
    /// <summary>토큰을 지금 갱신한다. 실패(재로그인 필요)면 False.</summary>
    function  Refresh: Boolean;
    /// <summary>
    ///   웹 출처에 넘길 일회용 티켓(짧은 수명·출처 고정)을 받는다. 실패면 빈 문자열.
    /// </summary>
    /// <param name="AOrigin">티켓을 쓸 웹 출처(<c>https://bi.example</c>) — 정확히 일치해야 한다.</param>
    function  ExchangeTicket(const AOrigin: string): string;
    /// <summary>토큰을 폐기한다(로그아웃).</summary>
    procedure Revoke;
  end;

  /// <summary>세션의 변화를 받는다.</summary>
  ISessionNotifier = interface(INotifier)
    ['{1D0E6134-06E7-4942-AAFB-979EE0782C1E}']
    /// <summary>로그인했다(권한·메뉴를 받은 뒤).</summary>
    procedure SignedIn(const AUser: TSessionUser);
    /// <summary>로그아웃하기 직전 — 화면은 아직 열려 있다.</summary>
    procedure SigningOut;
    /// <summary>로그아웃했다(컨텍스트·서버 메뉴를 비운 뒤).</summary>
    procedure SignedOut;
    /// <summary>토큰을 갱신했다.</summary>
    procedure TokensRefreshed;
  end;

  /// <summary>로그인 창이 셸에 내는 것 — 아이디·비밀번호와 업무마다 더한 칸.</summary>
  TLoginSubmission = record
    /// <summary>아이디(앞뒤 공백을 걷은 값).</summary>
    UserId: string;
    /// <summary>비밀번호. 주의: 셸이 쓰고 나면 지운다 — 창도 들고 있지 않는다.</summary>
    Password: string;
    /// <summary>
    ///   업무마다 더한 칸 — JSON 객체 문자열(예: <c>{"site":"A병원","otp":"123456"}</c>). 세션 공급자가 로그인 본문에
    ///   그대로 합친다(REST 는 <c>POST /auth/login</c> 의 본문). 비어도 된다.
    /// </summary>
    Extra: string;
  end;

  /// <summary>
  ///   셸이 로그인 창에 맡기는 확인 손. 로그인되면 True. 실패면 False 와 창에 보일 문구(비면 창의 기본 문구).
  /// </summary>
  /// <remarks>주의: 실패해도 창을 닫지 않는다 — 문구를 보이고 다시 받는다. 창을 닫는 것은 성공과 사용자의 취소뿐이다.</remarks>
  TLoginSubmitFunc = reference to function(const ASubmission: TLoginSubmission; out AError: string): Boolean;

  /// <summary>셸이 로그인 창에 건네는 문맥.</summary>
  TLoginContext = record
    /// <summary>앱 이름(창 제목·안내에 쓴다).</summary>
    AppTitle: string;
    /// <summary>마지막으로 들어온 아이디. 모르면 빈 문자열.</summary>
    LastUserId: string;
    /// <summary>주인 창 핸들. 메인 폼을 띄우기 전(애플리케이션 초기화 직후)이면 0.</summary>
    OwnerHandle: NativeUInt;
    /// <summary>다시 로그인하는 중인가(로그아웃·사용자 바꾸기·세션 만료 뒤). 처음이면 False.</summary>
    Relogin: Boolean;
  end;

  /// <summary>
  ///   로그인 창 — 업무·사용처마다 모양이 다르므로 셸은 이 인터페이스로만 부른다. 앱은 구현해
  ///   <see cref="TLoginViews.Register"/> 로 갈아 끼운다.
  /// </summary>
  /// <remarks>
  ///   <para>계약: 창을 띄워 사용자가 낼 때마다 <c>ASubmit</c> 을 부른다. False 면 그 문구를 보이고 <b>창을 유지한다</b>.
  ///   True 면 닫고 True 를 돌려준다. 사용자가 취소하면 False.</para>
  ///   <para>주의: 아이디·비밀번호 말고 받는 칸(병원 선택·OTP·부서 등)은 <c>Extra</c> 에 JSON 으로 담는다 — 셸은 그 뜻을
  ///   모르고 서버에 그대로 넘긴다.</para>
  ///   <para>주의: 모달로 띄운다. 메인 폼 전에는 주인 창이 없다(<c>OwnerHandle = 0</c>) — 작업 표시줄에 창이 서야 한다.</para>
  ///   <para>주의: 비밀번호 칸에는 입력 중인 내용을 확인하는 단추를 둔다 — 기본 창은 <c>TPasswordEdit</c> 의 눈 단추를 쓴다.</para>
  /// </remarks>
  ILoginView = interface
    ['{7C1E5B2A-4D93-4F0E-B8A6-2E9D41C7F350}']
    /// <summary>창을 띄워 성공하거나 취소할 때까지 받는다. 로그인되었으면 True.</summary>
    function  Execute(const AContext: TLoginContext; const ASubmit: TLoginSubmitFunc): Boolean;
  end;

  /// <summary>로그인 창 등록부 — 앱이 등록한 창, 없으면 기본 창(업무 셸이 단다).</summary>
  TLoginViews = class
  strict private
    class var FFactory: TFunc<ILoginView>;
    class var FDefaultFactory: TFunc<ILoginView>;
  public
    /// <summary>앱의 로그인 창을 등록한다. nil 이면 기본 창으로 돌아간다. 메인 폼 전 로그인보다 먼저 부른다.</summary>
    class procedure Register(const AFactory: TFunc<ILoginView>); static;
    /// <summary>기본 창을 단다(업무 셸 패키지가 실릴 때). 앱은 부르지 않는다.</summary>
    class procedure RegisterDefault(const AFactory: TFunc<ILoginView>); static;
    /// <summary>쓸 창 하나를 만든다 — 등록한 것, 없으면 기본 창. 둘 다 없으면 nil.</summary>
    class function  CreateView: ILoginView; static;
  end;

  /// <summary>로그인 세션.</summary>
  ISessionServices = interface
    ['{EFF8827E-3BF2-4D96-93FE-9E2390292784}']
    /// <summary>지금 사용자. 로그인 전이면 빈 레코드.</summary>
    function  User: TSessionUser;
    /// <summary>로그인했는가.</summary>
    function  IsSignedIn: Boolean;
    /// <summary>로그인 창을 띄워 로그인한다. 취소·실패면 False.</summary>
    function  SignIn: Boolean;
    /// <summary>로그아웃한다(열린 화면의 <c>CanClose</c> 를 먼저 묻는다).</summary>
    procedure SignOut;
    /// <summary>권한·메뉴를 서버에서 다시 받는다. 실패면 False(지금 것을 유지).</summary>
    function  Refresh: Boolean;
    /// <summary>그 대상용 액세스 토큰(<c>Tokens.AccessTokenFor</c> 와 같다).</summary>
    function  AccessTokenFor(const AAudience: string): string;
    /// <summary>토큰 공급자. 로그인 전이면 nil.</summary>
    function  Tokens: ITokenProvider;
    /// <summary>알림을 구독하고 번호를 돌려준다.</summary>
    function  AddNotifier(const ANotifier: ISessionNotifier): Integer;
    /// <summary>그 번호의 구독을 푼다.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>화면을 여는 방식(메뉴 항목의 <c>open.mode</c>).</summary>
  /// <remarks>주의: 차례를 바꾸지 않는다 — 저장된 값·확장이 서수로 들고 있을 수 있다. 새 값은 끝에 붙인다.</remarks>
  TOpenMode = (
    /// <summary>워크스페이스 호스트에 탭으로 얹는다(<c>tab</c>). 호스트는 <see cref="TLaunchSpec.Host"/>, 비면 활성 호스트.</summary>
    somTab,
    /// <summary>새 떠 있는 워크스페이스 창(탭이 있어 다른 화면을 끌어 넣을 수 있다, <c>window</c>).</summary>
    somWindow,
    /// <summary>모달 창(<c>dialog</c>) — 닫힐 때까지 다른 창을 막는다. 탭 줄 없이 화면 하나만 담는다.</summary>
    somDialog,
    /// <summary>이미 열려 있으면 그것을 앞으로, 없으면 <c>somTab</c>(<c>singleton</c>).</summary>
    somSingleton,
    /// <summary>일반 창(<c>standalone</c>) — 탭 줄 없이 화면 하나만 담은 독립 창. 다른 화면을 받지 않는다.</summary>
    somStandalone
  );

  /// <summary>무엇을 어떻게 실행할지 — 메뉴 항목의 <c>launch</c>·<c>open</c> 과 같은 내용.</summary>
  TLaunchSpec = record
    /// <summary>이 실행을 낳은 메뉴 ID. 코드에서 바로 부르면 빈다.</summary>
    MenuId: string;
    /// <summary>실행 종류(<c>LAUNCH_*</c> 또는 확장이 등록한 종류).</summary>
    Kind: string;
    /// <summary>대상 — 화면 코드·URL 템플릿·명령 ID·허용 목록 키 중 종류에 맞는 것.</summary>
    Target: string;
    /// <summary>권한·레지스트리에 쓰는 화면 코드(웹 화면처럼 대상이 URL 일 때).</summary>
    Screen: string;
    /// <summary>매개변수. 없으면 nil.</summary>
    Params: IValue;
    /// <summary>외부 실행 인자(원소 단위로 인용한다).</summary>
    Args: TArray<string>;
    /// <summary>웹 화면 허용 출처.</summary>
    Origins: TArray<string>;
    /// <summary>여는 방식.</summary>
    OpenMode: TOpenMode;
    /// <summary>모니터(<c>main</c>·<c>cursor</c>·<c>last</c>·번호). 비면 활성 호스트.</summary>
    Monitor: string;
    /// <summary>
    ///   탭으로 얹을 호스트 이름(<c>somTab</c>·<c>somSingleton</c>). 비면 활성 호스트, <c>main</c> 이면 메인 창,
    ///   그 밖에는 앱이 서브 폼에 놓은 호스트(<c>TWorkspaceHostView.HostName</c>).
    /// </summary>
    Host: string;
    /// <summary>같은 화면이 이미 열려 있으면 새로 열지 않고 그것을 앞으로(모든 호스트를 본다).</summary>
    ActivateExisting: Boolean;
    /// <summary>종류와 대상으로 만든다.</summary>
    class function Make(const AKind, ATarget: string): TLaunchSpec; static;
    /// <summary>업무 화면을 연다.</summary>
    class function ForScreen(const AScreenCode: string; const AParams: IValue = nil): TLaunchSpec; static;
    /// <summary>웹 화면을 연다.</summary>
    class function ForWeb(const AScreenCode, AUrl: string; const AOrigins: TArray<string>): TLaunchSpec; static;
    /// <summary>셸 명령을 실행한다.</summary>
    class function ForCommand(const ACommandId: string; const AParams: IValue = nil): TLaunchSpec; static;
    /// <summary>시스템 브라우저로 주소를 연다.</summary>
    class function ForUrl(const AUrl: string): TLaunchSpec; static;
    /// <summary>허용 목록의 외부 프로그램을 띄운다.</summary>
    class function ForExec(const AApp: string; const AArgs: TArray<string>): TLaunchSpec; static;
  end;

  /// <summary>실행 종류 하나를 맡는 쪽 — 확장이 자기 종류를 더할 때 구현한다.</summary>
  IMenuRunner = interface
    ['{875B4FB0-4B2A-4F71-802B-64E7A1CCCA54}']
    /// <summary>실행한다. 권한 검사는 셸이 먼저 마쳤다. 실행하지 못했으면 False.</summary>
    function  Run(const ASpec: TLaunchSpec): Boolean;
  end;

  /// <summary>메뉴 실행 — 종류별 러너로 나눠 보낸다.</summary>
  ILaunchServices = interface
    ['{A83CD646-53FD-4C19-9838-8F0924358D77}']
    /// <summary>실행 종류의 러너를 더한다. 같은 종류가 있으면 나중 것이 이긴다.</summary>
    function  RegisterRunner(const AKind: string; const ARunner: IMenuRunner): IContribution;
    /// <summary>그 종류의 러너가 있는가(없으면 그 종류의 메뉴 항목은 잠긴다).</summary>
    function  HasRunner(const AKind: string): Boolean;
    /// <summary>메뉴 ID 로 실행한다 — 지금 정의와 권한을 다시 본다. 실행하지 못했으면 False.</summary>
    function  Launch(const AMenuId: string): Boolean; overload;
    /// <summary>실행 명세로 실행한다. 실행하지 못했으면 False.</summary>
    function  Launch(const ASpec: TLaunchSpec): Boolean; overload;
  end;

  /// <summary>권한이 바뀌었음을 받는다.</summary>
  IPermissionNotifier = interface(INotifier)
    ['{D9F66050-D282-460A-90FF-B2A9972DA6E9}']
    /// <summary>권한이 바뀌었다(재로그인·역할 전환·갱신).</summary>
    procedure PermissionsChanged(ARevision: Int64);
  end;

  /// <summary>
  ///   화면 하나의 권한 — 셸이 화면을 열 때 <b>열 때 쓴 코드</b>로 만들어 준다(같은 폼을 여러 코드로 열어도 맞다).
  /// </summary>
  IScreenPermissions = interface
    ['{4E7515EA-234D-4235-902A-0C89F72B2864}']
    /// <summary>이 권한이 가리키는 화면 코드.</summary>
    function  Screen: string;
    /// <summary>표준 동작이 허용되는가.</summary>
    function  Can(AAction: TPermissionAction): Boolean;
    /// <summary>화면 고유 키(<c>approve</c> 등)가 허용되는가.</summary>
    function  CanEx(const AKey: string): Boolean;
    /// <summary><c>Can</c> 과 같되, 거부되면 감사 기록을 남긴다. <c>if not Perms.Require(paDelete) then Exit;</c></summary>
    function  Require(AAction: TPermissionAction): Boolean;
    /// <summary>서버 잠금 목록에 그 이름이 있는가.</summary>
    function  Locked(const AName: string): Boolean;
    /// <summary>권한 문서의 리비전.</summary>
    function  Revision: Int64;
    /// <summary>알림을 구독하고 번호를 돌려준다.</summary>
    function  AddNotifier(const ANotifier: IPermissionNotifier): Integer;
    /// <summary>그 번호의 구독을 푼다.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>감사 기록 갈래 — 거부된 시도만 남긴다.</summary>
  TAuditKind = (
    /// <summary><c>Require</c> 가 거부됐다.</summary>
    sakRequireDenied,
    /// <summary>막힌 명령을 실행하려 했다.</summary>
    sakCommandBlocked,
    /// <summary>메뉴 실행이 권한으로 거부됐다.</summary>
    sakMenuDenied,
    /// <summary>외부 실행이 허용 목록·서명 검사로 거부됐다.</summary>
    sakExecDenied
  );

  /// <summary>감사 기록 하나.</summary>
  /// <remarks>주의: 개인정보는 가린 뒤 넣는다(<c>TContextKey.Pii</c> 규칙) — 싱크는 그대로 서버에 보낸다.</remarks>
  TAuditEntry = record
    /// <summary>갈래.</summary>
    Kind: TAuditKind;
    /// <summary>사용자 ID.</summary>
    UserId: string;
    /// <summary>화면 코드(없으면 빈다).</summary>
    Screen: string;
    /// <summary>동작 이름(<c>delete</c>·<c>approve</c>·명령 ID·허용 목록 키).</summary>
    Action: string;
    /// <summary>덧붙일 설명.</summary>
    Detail: string;
    /// <summary>일어난 시각(UTC).</summary>
    At: TDateTime;
    /// <summary>지금 시각으로 기록을 만든다.</summary>
    class function Make(AKind: TAuditKind; const AUserId, AScreen, AAction: string;
      const ADetail: string = ''): TAuditEntry; static;
  end;

  /// <summary>감사 기록을 받는 쪽(기본은 로그, 서버 전송은 앱이 꽂는다).</summary>
  IAuditSink = interface
    ['{19795735-C0ED-4C7D-AD99-0E8B27C57D42}']
    /// <summary>기록 하나를 받는다. 예외를 내도 다른 싱크와 원래 동작은 계속된다.</summary>
    procedure Audit(const AEntry: TAuditEntry);
  end;

  /// <summary>권한 서비스 — 화면별 권한, 공급자, 감사.</summary>
  IPermissionServices = interface
    ['{B528883F-D95E-4309-9528-2C13183743D2}']
    /// <summary>그 화면 코드의 권한.</summary>
    function  ForScreen(const AScreenCode: string): IScreenPermissions;
    /// <summary>지금 권한 공급자(<c>Permissions</c> 와 같다).</summary>
    function  Provider: IPermissionProvider;
    /// <summary>지금 권한 문서의 리비전.</summary>
    function  Revision: Int64;
    /// <summary>화면이 선언한 고유 키들(매니페스트·<c>DeclareScreenPermissions</c>).</summary>
    function  DeclaredActions(const AScreenCode: string): TArray<string>;
    /// <summary>감사 싱크를 더한다.</summary>
    function  AddAuditSink(const ASink: IAuditSink): IContribution;
    /// <summary>감사 기록을 모든 싱크에 보낸다.</summary>
    procedure Audit(const AEntry: TAuditEntry);
    /// <summary>알림을 구독하고 번호를 돌려준다.</summary>
    function  AddNotifier(const ANotifier: IPermissionNotifier): Integer;
    /// <summary>그 번호의 구독을 푼다.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils;
{$ENDREGION}

function TSessionUser.IsEmpty: Boolean;
begin
  Result := Id = '';
end;

{$REGION 'TLoginViews'}

class procedure TLoginViews.Register(const AFactory: TFunc<ILoginView>);
begin
  FFactory := AFactory;
end;

class procedure TLoginViews.RegisterDefault(const AFactory: TFunc<ILoginView>);
begin
  FDefaultFactory := AFactory;
end;

class function TLoginViews.CreateView: ILoginView;
begin
  Result := nil;
  if Assigned(FFactory) then
  begin
    Result := FFactory();
  end;

  if not Assigned(Result) and Assigned(FDefaultFactory) then
  begin
    Result := FDefaultFactory();
  end;
end;

{$ENDREGION}

{$REGION 'TLaunchSpec'}

class function TLaunchSpec.Make(const AKind, ATarget: string): TLaunchSpec;
begin
  Result := Default(TLaunchSpec);
  Result.Kind := AKind;
  Result.Target := ATarget;
  Result.OpenMode := somTab;
end;

class function TLaunchSpec.ForScreen(const AScreenCode: string; const AParams: IValue): TLaunchSpec;
begin
  Result := Make(LAUNCH_MODULE, AScreenCode);
  Result.Screen := AScreenCode;
  Result.Params := AParams;
end;

class function TLaunchSpec.ForWeb(const AScreenCode, AUrl: string; const AOrigins: TArray<string>): TLaunchSpec;
begin
  Result := Make(LAUNCH_WEB, AUrl);
  Result.Screen := AScreenCode;
  Result.Origins := AOrigins;
end;

class function TLaunchSpec.ForCommand(const ACommandId: string; const AParams: IValue): TLaunchSpec;
begin
  Result := Make(LAUNCH_COMMAND, ACommandId);
  Result.Params := AParams;
end;

class function TLaunchSpec.ForUrl(const AUrl: string): TLaunchSpec;
begin
  Result := Make(LAUNCH_URL, AUrl);
end;

class function TLaunchSpec.ForExec(const AApp: string; const AArgs: TArray<string>): TLaunchSpec;
begin
  Result := Make(LAUNCH_EXEC, AApp);
  Result.Args := AArgs;
end;

{$ENDREGION}

class function TAuditEntry.Make(AKind: TAuditKind; const AUserId, AScreen, AAction,
  ADetail: string): TAuditEntry;
begin
  Result.Kind := AKind;
  Result.UserId := AUserId;
  Result.Screen := AScreen;
  Result.Action := AAction;
  Result.Detail := ADetail;
  Result.At := TTimeZone.Local.ToUniversalTime(Now);
end;

end.
