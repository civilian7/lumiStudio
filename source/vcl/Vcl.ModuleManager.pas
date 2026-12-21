/// <summary>
///   런타임 패키지 모듈 로더. .fpl 패키지를 로드하고 이름으로 폼을 생성/표시합니다.
///   생성된 폼이 모두 닫히면 해당 패키지를 안전하게(지연) 언로드합니다.
/// </summary>
/// <remarks>
///   로드 대상 .fpl 의 폼 클래스는 자기 유닛에서 반드시 양쪽 모두 계약을 지켜야 합니다:
///   ① initialization 에서 RegisterClass(TfrmXxx) — 그래야 GetClass 로 찾을 수 있습니다.
///   ② finalization 에서 UnregisterClass(TfrmXxx) — 그래야 패키지 언로드(UnloadPackage) 후
///   해제된 코드 영역을 가리키는 댕글링 클래스 참조가 전역 클래스 레지스트리에 남지 않습니다.
///   ②를 빠뜨려도 본 매니저가 Destroy 시 방어적으로 UnregisterClass 를 호출하지만,
///   모듈 작성자는 두 훅을 항상 짝으로 작성해야 합니다.
///
///   폼은 TCustomForm([[Vcl.Forms]]) 계열이면 ShowModal 시 Request/Response 파라미터([[System.Value]])를
///   주고받을 수 있습니다.
///
///   <b>호스트와 패키지는 같은 런타임을 써야 합니다</b>: 호스트 프로그램은 <c>runtimePackages</c> 로 짓는다(<c>.lumiproj</c>
///   의 설정). 정적으로 지은 호스트는 패키지가 <c>vcl.fpl</c> 을 또 하나 불러와 런타임이 둘이 되고, 로드가 접근 위반으로
///   죽는다.
///
///   <b>폼의 수명 = 패키지의 수명</b>: 마지막 폼이 해제되고 점유(<c>Hold</c>)도 없으면 패키지는 메시지 루프에서 내려간다.
///   <c>Open</c> 으로 만든 폼은 닫으면 해제된다(폼이 <c>OnClose</c> 를 스스로 정했다면 그 결정을 따른다). 같은 화면을 여러 개
///   띄울 수 있고(소유자 없음), 패키지를 내리기 전에 그 폼·클래스를 가리키는 <b>인터페이스 참조도 놓아야</b> 한다 —
///   해제는 패키지 코드(<c>_Release</c>)이므로 내려간 뒤에 놓으면 접근 위반이다.
///
///   <b>버전 관리 지점</b>: <c>OnBeforeLoad</c> 가 패키지를 로드하기 직전에 불려, 경로를 바꾸거나(버전 폴더·새 판) 막을 수 있다.
///
///   본 매니저는 VCL 메인 스레드 전용입니다(워커 스레드에서 호출 금지). 패키지 언로드는
///   항상 메시지 루프로 지연됩니다 — 방금 닫힌 폼(그 패키지의 코드)이 콜스택에 남아있는 상태로
///   즉시 UnloadPackage 하면 실행 중인 코드 영역이 해제되어 크래시하기 때문입니다.
/// </remarks>
unit Vcl.ModuleManager;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  Vcl.WinForms,
  Vcl.Forms,
  System.Value;
{$ENDREGION}

resourcestring
  SModulePackageNotFound = '모듈 패키지를 찾을 수 없습니다: %s';
  SModuleLoadCancelledFormat = '패키지 로드가 취소되었습니다: %s (%s)';
  SFormClassNotFound = '폼 클래스를 찾을 수 없습니다: T%s (패키지 %s)';
  SScreenIdNotRegistered = '등록되지 않은 화면 ID: %s';

type
  /// <summary>
  ///   이동 가드. <c>AAllow := False</c> 로 두면 이동을 <b>취소</b>한다.
  /// </summary>
  /// <param name="AFrom">현재 경로(없으면 빈 문자열).</param>
  /// <param name="ATo">이동하려는 경로.</param>
  /// <param name="AAllow">허용 여부. 기본 True.</param>
  TRouteGuard = reference to procedure(const AFrom, ATo: string; var AAllow: Boolean);

  /// <summary>화면 폼이 선택적으로 구현하는 계약. 미구현 폼도 TWinForm 경로로 동작합니다.</summary>
  IScreen = interface
    ['{9DEC7D7F-0F09-4806-9715-094F8022C10E}']
    /// <summary>닫기 가능 여부(저장 확인 등)를 판정합니다.</summary>
    /// <returns>닫아도 되면 True, 취소해야 하면 False.</returns>
    function  CanClose: Boolean;
    /// <summary>화면의 표시 제목을 반환합니다.</summary>
    /// <returns>표시할 제목 문자열.</returns>
    function  GetCaption: string;
    /// <summary>화면이 표시된 직후 호출되는 훅입니다.</summary>
    procedure ScreenActivated;
  end;

  /// <summary>논리 화면ID → (패키지, 폼) 매핑 정보.</summary>
  TScreenInfo = record
    ScreenId: string;
    PackageName: string;
    FormName: string;
  end;

  /// <summary>
  ///   로드된 단일 패키지(.fpl). 자신이 생성한 폼 목록을 추적합니다.
  /// </summary>
  TModulePackage = class(TComponent)
  strict private
    FClasses: TList<TPersistentClass>;
    FFileName: string;
    FForms: TList<TWinForm>;
    FHandle: HMODULE;
    FLastUsed: UInt64;
    FModuleName: string;
    FPinned: Boolean;
    FHolds: Integer;

    FOnEmpty: TProc;
    FOnResidents: TProc<TModulePackage, TArray<string>>;
    function  GetCount: Integer;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(const AModuleName, AFileName: string); reintroduce;
    destructor Destroy; override;

    /// <summary>
    ///   'T' + AFormName 클래스를 찾아 폼을 생성합니다(없으면 nil).
    ///   생성된 폼은 <b>소유자가 없고</b> 패키지가 수명을 쥡니다 — 같은 화면을 여러 개 띄워도 폼 파일의 <c>Name</c> 이
    ///   겹치지 않고(<c>Application</c> 소유면 두 번째가 중복 이름 오류), 패키지를 내릴 때 남은 폼은 패키지가 해제합니다.
    ///   내부적으로 찾은 폼 클래스를 기록해두었다가, 패키지 언로드 시 방어적으로
    ///   UnregisterClass 합니다(I-1).
    /// </summary>
    function CreateForm(const AFormName: string; AFreeOnClose: Boolean = True): TWinForm;

    /// <summary>현재 살아있는 폼 수.</summary>
    property Count: Integer read GetCount;
    /// <summary>폼이 아닌 점유(<c>TFormManager.Hold</c>) 수 — 업무 패키지 이 만든 서비스 객체·콜백 등.</summary>
    property HoldCount: Integer read FHolds;
    /// <summary>폼이나 점유가 하나라도 있다(언로드 대상이 아니다).</summary>
    function InUse: Boolean;
    /// <summary>폼이 아닌 점유 수를 하나 늘려 패키지 언로드를 막고 마지막 사용 시각을 갱신합니다.</summary>
    procedure AddHold;
    /// <summary>점유를 하나 풀고 마지막 사용 시각을 갱신합니다. 폼과 점유가 모두 없으면 OnEmpty 를 호출합니다.</summary>
    /// <remarks>주의: 점유 수가 이미 0 이어도 사용 시각이 갱신되어 유휴 언로드가 늦어질 수 있습니다.</remarks>
    procedure ReleaseHold;
    /// <summary>패키지를 로드할 때 LoadPackage 에 전달한 .fpl 파일 경로.</summary>
    property FileName: string read FFileName;
    /// <summary>로드된 패키지의 Windows 모듈 핸들.</summary>
    property Handle: HMODULE read FHandle;
    /// <summary>마지막으로 사용(CreateForm 호출)된 시각(GetTickCount64). LRU keep-alive 판단에 쓰입니다.</summary>
    property LastUsed: UInt64 read FLastUsed write FLastUsed;
    /// <summary>매니저가 로드된 패키지를 찾는 데 사용하는 이름(대소문자 무시).</summary>
    property ModuleName: string read FModuleName;
    /// <summary>True 이면 유휴 상태(Count=0)여도 UnloadIdle 이 언로드하지 않습니다.</summary>
    property Pinned: Boolean read FPinned write FPinned;

    /// <summary>
    ///   살아있는 폼 수가 0 이 되는 순간(마지막 폼이 닫힐 때) 호출됩니다.
    ///   매니저가 이 콜백에서 유휴 언로드를 지연 큐잉합니다(모달리스 자동 정리, I-3).
    /// </summary>
    property OnEmpty: TProc read FOnEmpty write FOnEmpty;
    /// <summary>
    ///   언로드 직전에 <b>추적하지 못한 잔류물</b>(업무 코드가 직접 만든 팝업·데이터모듈·프레임 등)을
    ///   해제했으면 그 설명 목록과 함께 호출됩니다(<c>TModuleResidents</c>).
    /// </summary>
    property OnResidents: TProc<TModulePackage, TArray<string>> read FOnResidents write FOnResidents;
  end;

  /// <summary>
  ///   패키지를 <b>로드하기 직전</b>의 요청 — 버전 관리 지점. 처리기는 파일 경로를 바꾸거나(버전 폴더 고르기·새 판 받기)
  ///   <see cref="Cancel"/> 로 로드를 막을 수 있다.
  /// </summary>
  TModuleLoadRequest = class
  private
    FCancelled: Boolean;
    FFileName: string;
    FPackageName: string;
    FReason: string;
  public
    constructor Create(const APackageName, AFileName: string);
    /// <summary>로드를 막는다. <c>TFormManager</c> 가 <see cref="EModuleLoadCancelled"/> 를 낸다.</summary>
    /// <param name="AReason">이유(오류 글에 들어간다).</param>
    procedure Cancel(const AReason: string = '');
    /// <summary>막았는지.</summary>
    property Cancelled: Boolean read FCancelled;
    /// <summary>로드할 패키지 파일의 전체 경로. 처리기가 바꾸면 그 파일을 로드한다(파일이 없으면 <c>EFileNotFoundException</c>).</summary>
    property FileName: string read FFileName write FFileName;
    /// <summary>패키지 이름(확장자 없이).</summary>
    property PackageName: string read FPackageName;
    /// <summary>막은 이유.</summary>
    property Reason: string read FReason;
  end;

  /// <summary>패키지를 로드하기 직전에 부르는 처리기(<see cref="TFormManager.OnBeforeLoad"/>).</summary>
  TModuleBeforeLoadEvent = reference to procedure(const ARequest: TModuleLoadRequest);

  /// <summary>처리기가 패키지 로드를 막았다.</summary>
  EModuleLoadCancelled = class(Exception);

  /// <summary>패키지 로드/언로드 알림.</summary>
  TModuleEvent = reference to procedure(const APackage: TModulePackage);

  /// <summary>언로드 직전 잔류물 정리 알림. <c>AFreed</c> 는 해제한 객체의 설명.</summary>
  TModuleResidentsEvent = reference to procedure(const APackage: TModulePackage;
    const AFreed: TArray<string>);

  /// <summary>
  ///   모듈(폼 패키지) 매니저 싱글톤. 패키지 로드 + 이름으로 폼 Open/ShowModal.
  /// </summary>
  TFormManager = class
  strict private
    const
      DEFAULT_PACKAGE_EXT = '.fpl';
    class var
      FInstance: TFormManager;

    class destructor Destroy;
    class function GetInstance: TFormManager; static;
  strict private
    { 주의: 히스토리는 인덱스 기반이다 — 스택이면 뒤로만 갈 수 있어 Forward 가 불가능하다.
      현재 위치를 FHistoryIndex 가 가리키고, 새 이동은 그 뒤를 잘라낸 뒤 덧붙인다
      (브라우저와 같은 동작). }
    FHistory: TList<string>;
    FHistoryIndex: Integer;
    FGuards: TList<TRouteGuard>;
    FItems: TObjectDictionary<string, TModulePackage>;
    FKeepAlive: Integer;
    FIdleUnloadMs: Cardinal;
    FIdleTimer: TObject;   // Vcl.ExtCtrls.TTimer — 유휴 시간이 다 된 패키지를 다시 보러 온다
    FModulePath: string;
    FPackageExtension: string;
    FScreens: TDictionary<string, TScreenInfo>;

    FOnBeforeLoad: TModuleBeforeLoadEvent;
    FOnLoad: TModuleEvent;
    FOnUnload: TModuleEvent;
    FOnResidents: TModuleResidentsEvent;
    FOnResolvePath: TFunc<string, string>;
    function  Load(const APackageName: string): TModulePackage;
    procedure SetPackageExtension(const AValue: string);
    function  MakeForm(const APackageName, AFormName: string; AFreeOnClose: Boolean): TWinForm;
    procedure QueueUnloadIdle;
    procedure IdleTimerTick(Sender: TObject);
    function  ResolveScreen(const AScreenId: string): TScreenInfo;
    /// <summary>
    ///   등록된 <b>경로 패턴</b>에서 실제 경로를 찾아 화면 정보와 경로 파라미터를 돌려준다.
    /// </summary>
    /// <param name="ARoute">실제 경로(예: <c>order/1024</c>).</param>
    /// <param name="AInfo">찾은 화면 정보.</param>
    /// <param name="AParams">
    ///   경로에서 뽑은 파라미터(<c>:id</c> → <c>id</c>)를 <b>여기에 채운다</b>. nil 이면 새로 만든다.
    ///   주의: 이미 있는 키는 덮어쓰지 않는다 — 호출자가 넘긴 값이 이기고, 경로 값은 기본값 성격이다.
    /// </param>
    /// <returns>일치하는 패턴이 있으면 True.</returns>
    function  MatchRoute(const ARoute: string; out AInfo: TScreenInfo;
      var AParams: IValue): Boolean;
    /// <summary>등록된 가드에 이동 허가를 묻는다. 하나라도 거부하면 False.</summary>
    function  CanLeave(const ATo: string): Boolean;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>히스토리를 한 칸 <b>앞으로</b> 이동한다. 앞이 없으면 nil.</summary>
    /// <param name="AParams">화면의 Request 로 전달할 파라미터.</param>
    /// <returns>화면의 Response. 이동하지 않았으면 nil.</returns>
    function GoForward(const AParams: IValue = nil): IValue;
    /// <summary>뒤로 갈 수 있는지.</summary>
    function CanGoBack: Boolean;
    /// <summary>앞으로 갈 수 있는지.</summary>
    function CanGoForward: Boolean;
    /// <summary>현재 위치한 경로. 히스토리가 비어 있으면 빈 문자열.</summary>
    function CurrentRoute: string;

    /// <summary>
    ///   이동 가드를 추가한다. <b>모든 이동 전에</b> 등록 순서대로 호출되며, 하나라도
    ///   <c>AAllow := False</c> 로 두면 이동이 취소된다.
    /// </summary>
    /// <remarks>
    ///   미저장 확인·권한 검사를 화면마다 복붙하지 않기 위한 장치다(설계서 3-3).
    ///   <c>Navigate</c>·<c>GoBack</c>·<c>GoForward</c> 가 모두 이 체인을 지난다.
    ///   <code>
    ///   Router.AddGuard(
    ///     procedure(const AFrom, ATo: string; var AAllow: Boolean)
    ///     begin
    ///       if IsDirty then
    ///         AAllow := Confirm('저장하지 않은 변경이 있습니다. 이동할까요?');
    ///     end);
    ///   </code>
    /// </remarks>
    /// <param name="AGuard">추가할 가드.</param>
    procedure AddGuard(AGuard: TRouteGuard);
    /// <summary>등록된 가드를 모두 제거한다.</summary>
    procedure ClearGuards;
    /// <summary>AddGuard 로 단 가드 하나를 뗀다. 같은 익명 함수 참조를 넘긴다.</summary>
    /// <remarks>
    ///   주의: 화면이 닫히며 가드를 그대로 두면, 그 가드가 해제된 폼의 필드를 읽는다 — 화면이 단 가드는 화면이 닫힐 때
    ///   뗀다. 패키지를 내릴 때는 그 패키지 코드로 된 가드를 매니저가 알아서 뗀다.
    /// </remarks>
    /// <param name="AGuard">뗄 가드.</param>
    procedure RemoveGuard(AGuard: TRouteGuard);
    /// <summary>이동 가드가 허용하면 히스토리를 한 칸 <b>뒤로</b> 이동해 이전 화면을 모달로 표시한다.</summary>
    /// <param name="AParams">화면의 Request 로 전달할 파라미터.</param>
    /// <returns>화면의 Response. 뒤로 갈 항목이 없거나 가드가 거부하면 nil.</returns>
    function GoBack(const AParams: IValue = nil): IValue;
    /// <summary>패키지명(대소문자 무시)이 현재 로드되어 있는지 여부.</summary>
    function IsLoaded(const APackageName: string): Boolean;
    /// <summary>
    ///   화면ID 로 이동(모달 표시)한 뒤 Response 를 반환합니다. 히스토리에 기록되어
    ///   GoBack 으로 되돌아올 수 있습니다.
    /// </summary>
    /// <param name="AScreenId">등록된 논리 화면ID.</param>
    /// <param name="AParams">화면의 Request 로 전달할 파라미터.</param>
    /// <returns>화면의 Response 파라미터.</returns>
    /// <exception cref="EClassNotFound">AScreenId 가 등록되어 있지 않은 경우 발생.</exception>
    function Navigate(const AScreenId: string; const AParams: IValue = nil): IValue;
    /// <summary>
    ///   패키지를 로드(필요 시)하고 폼을 생성해 반환합니다(모달리스). 호출자가 표시/관리.
    /// </summary>
    function Open(const APackageName, AFormName: string): TWinForm;
    /// <summary>
    ///   패키지의 폼을 만들어 <b>모달</b>로 띄우고, 닫히면 해제한다. 보이기 전에 <paramref name="ABeforeShow"/> 로 폼을
    ///   손볼 수 있다(값 채우기 등). 반환값은 모달 결과.
    /// </summary>
    function ShowModalForm(const APackageName, AFormName: string; const ABeforeShow: TProc<TWinForm>): Integer;
    /// <summary>등록된 화면 ID 가 가리키는 패키지·폼(없으면 예외).</summary>
    function GetScreenInfo(const AScreenId: string): TScreenInfo;
    /// <summary>
    ///   RegisterScreen 으로 등록된 논리 화면ID 를 해석해 Open 을 호출합니다. 생성된 폼이
    ///   IScreen 을 지원하면 반환하기 전에 ScreenActivated 를 호출합니다.
    /// </summary>
    /// <param name="AScreenId">등록된 논리 화면ID.</param>
    /// <returns>생성된 폼(모달리스). 호출자가 표시/관리.</returns>
    /// <exception cref="EClassNotFound">AScreenId 가 등록되어 있지 않은 경우 발생.</exception>
    function OpenScreen(const AScreenId: string): TWinForm;
    /// <summary>
    ///   패키지를 로드(필요 시)하고 고정(Pinned)합니다. 고정된 패키지는 폼이 모두 닫혀
    ///   유휴 상태가 되어도 UnloadIdle 이 언로드하지 않습니다.
    /// </summary>
    /// <param name="APackageName">고정할 패키지명(대소문자 무시).</param>
    procedure Pin(const APackageName: string);
    /// <summary>논리 화면ID 를 (패키지, 폼)에 매핑 등록합니다. 이미 등록된 ID 는 덮어씁니다.</summary>
    /// <param name="AScreenId">논리 화면ID(대소문자 무시).</param>
    /// <param name="APackageName">화면 폼이 속한 패키지명.</param>
    /// <param name="AFormName">화면 폼 클래스명('T' 접두어 제외).</param>
    procedure RegisterScreen(const AScreenId, APackageName, AFormName: string);
    /// <summary>
    ///   폼을 생성해 모달로 표시한 뒤 해제합니다. AParams 는 폼의 Request 로 전달됩니다.
    ///   폼이 TCustomForm 계열이 아니면 일반 ShowModal 로 동작합니다.
    /// </summary>
    function ShowModal(const APackageName, AFormName: string; const AParams: IValue = nil): Integer; overload;
    /// <summary>
    ///   모달 표시 후 폼의 Response 파라미터를 돌려줍니다(M-3). 폼이 TCustomForm 계열이 아니면
    ///   AResponse 는 nil 이 됩니다. Response 는 폼을 Free 하기 전에 읽습니다
    ///   (IValue 는 인터페이스이므로 폼 해제 후에도 참조가 유효합니다).
    /// </summary>
    function ShowModal(const APackageName, AFormName: string; const AParams: IValue; out AResponse: IValue): Integer; overload;
    /// <summary>
    ///   RegisterScreen 으로 등록된 논리 화면ID 를 해석해 ShowModal(out AResponse) 을 호출합니다.
    /// </summary>
    /// <param name="AScreenId">등록된 논리 화면ID.</param>
    /// <param name="AParams">폼의 Request 로 전달할 파라미터.</param>
    /// <param name="AResponse">모달 종료 후 폼의 Response 파라미터.</param>
    /// <returns>폼의 ModalResult.</returns>
    /// <exception cref="EClassNotFound">AScreenId 가 등록되어 있지 않은 경우 발생.</exception>
    function ShowModalScreen(const AScreenId: string; const AParams: IValue; out AResponse: IValue): Integer;
    { 경로(패턴 포함)를 풀어 그 화면을 모달로 띄운다 — 경로 파라미터를 Request 에 합친다. }
    function ShowRoute(const ARoute: string; const AParams: IValue; out AResponse: IValue): Integer;
    { 이 모듈의 코드로 된 이동 가드를 뗀다(패키지를 내리기 전). }
    procedure DropGuardsOf(AModule: HMODULE);
    /// <summary>패키지가 로드되어 있으면 고정을 해제합니다(미로드면 아무 동작도 하지 않습니다).</summary>
    /// <param name="APackageName">고정 해제할 패키지명(대소문자 무시).</param>
    procedure Unpin(const APackageName: string);
    /// <summary>
    ///   살아있는 폼이 없고(Count=0) 고정되지 않은 패키지 중, 최근 사용(LastUsed) 순으로
    ///   KeepAlive 개를 남기고 나머지를 언로드합니다.
    /// </summary>
    procedure UnloadIdle;

    /// <summary>공용 폼 매니저 싱글톤을 반환합니다. 아직 없으면 생성합니다.</summary>
    class property Instance: TFormManager read GetInstance;

    /// <summary>
    ///   UnloadIdle 이 유휴 패키지 중 상주시킬 최대 개수(LRU, 최근 사용 순).
    ///   기본값 0 은 하위 호환 동작(고정되지 않은 유휴 패키지를 모두 언로드)입니다.
    /// </summary>
    property KeepAlive: Integer read FKeepAlive write FKeepAlive;
    /// <summary>
    /// 유휴 시간 정책 — 마지막 폼이 닫히거나 점유가 풀린 뒤 이 시간(ms)이 지나야 언로드한다. 0(기본)이면 바로.
    ///   같은 업무 패키지 을 닫았다 곧 다시 여는 흐름(목록 → 상세 → 목록)에서 로드·언로드 반복을 막는다. 시간이 다 되면 타이머가 다시 본다.
    /// </summary>
    property IdleUnloadMs: Cardinal read FIdleUnloadMs write FIdleUnloadMs;
    /// <summary>
    /// 폼이 아닌 점유 — 업무 패키지 의 코드(서비스 객체·콜백·스레드)를 쓰는 동안 그 패키지를 내리지 않게 한다.
    ///   돌려받은 토큰을 놓으면(nil·범위 밖) 풀린다. 토큰은 패키지 이름만 기억하므로 앱 종료 뒤 놓아도 안전하다.
    /// </summary>
    function  Hold(const APackageName: string): IInterface;
    /// <summary>패키지의 점유 수(로드되지 않았으면 0).</summary>
    function  HoldCount(const APackageName: string): Integer;
    /// <summary>패키지가 만든 살아 있는 폼 수와 점유 수의 합(로드되지 않았으면 0). 실행 중 교체가 「열린 인스턴스」로 센다.</summary>
    function  UseCount(const APackageName: string): Integer;
    /// <summary>로드된 패키지. 없으면 nil.</summary>
    function  Find(const APackageName: string): TModulePackage;
    /// <summary>
    ///   <c>AFileName</c> 에서 패키지를 로드해 매니저에 등록한다. 이미 로드돼 있으면 그것을 돌려준다(파일은 보지 않는다).
    ///   업데이트 관리자가 새 판의 버전 폴더에서 실을 때 쓴다.
    /// </summary>
    function  LoadFrom(const APackageName, AFileName: string): TModulePackage;
    /// <summary>
    ///   폼·점유가 없으면 그 패키지를 지금 내린다(<c>OnUnload</c> → 가드 떼기 → 잔류물 정리 → UnloadPackage).
    ///   로드돼 있지 않아도 True. 쓰는 중이면 내리지 않고 False.
    /// </summary>
    /// <remarks>주의: 그 패키지의 코드가 콜스택에 없는 자리(메시지 루프에서 큐로 부른 곳)에서만 부른다.</remarks>
    function  UnloadNow(const APackageName: string): Boolean;
    /// <summary>점유 토큰이 놓일 때 부른다(내부용 — 직접 부르지 않는다).</summary>
    procedure ReleaseHold(const AKey: string);
    /// <summary>싱글톤이 있으면 그것, 없으면 nil(만들지 않는다 — 종료 중 점유 토큰이 쓴다).</summary>
    class function InstanceIfAny: TFormManager; static;
    /// <summary>패키지 파일을 찾을 디렉터리. 기본은 실행 파일의 폴더(TAppInfo.Paths.ExeDir).</summary>
    property ModulePath: string read FModulePath write FModulePath;
    /// <summary>패키지 파일의 확장자. 기본 <c>.fpl</c>. 점이 없으면 붙인다. <see cref="ModulePath"/> 규칙으로 파일을 찾을 때만 쓴다.</summary>
    property PackageExtension: string read FPackageExtension write SetPackageExtension;
    /// <summary>패키지를 새로 로드해 매니저에 등록한 직후 호출됩니다.</summary>
    property OnLoad: TModuleEvent read FOnLoad write FOnLoad;
    /// <summary>
    ///   패키지를 <b>로드하기 직전</b>에 부릅니다(<c>Open</c>·<c>LoadFrom</c> 어느 길이든, 이미 로드된 패키지는 부르지 않는다).
    ///   <b>버전 관리 지점</b> — 처리기가 <see cref="TModuleLoadRequest.FileName"/> 을 바꿔 다른 판을 로드하게 하거나,
    ///   받아 둘 새 판이 있으면 여기서 받고, 맞지 않으면 <see cref="TModuleLoadRequest.Cancel"/> 로 막는다.
    ///   <see cref="OnResolvePath"/> 가 경로를 정한 <b>다음</b>, 파일을 확인하기 <b>전</b>에 불린다.
    /// </summary>
    property OnBeforeLoad: TModuleBeforeLoadEvent read FOnBeforeLoad write FOnBeforeLoad;
    /// <summary>UnloadIdle 이 유휴 패키지를 매니저에서 제거하고 언로드하기 직전에 호출됩니다.</summary>
    property OnUnload: TModuleEvent read FOnUnload write FOnUnload;
    /// <summary>
    ///   패키지를 내리기 직전, 그 패키지 클래스의 객체가 남아 있어 강제로 해제했을 때 호출됩니다.
    ///   업무 패키지 이 화면·데이터모듈을 닫지 않았다는 뜻이므로 개발 모드에서는 경고로 띄웁니다.
    /// </summary>
    property OnResidents: TModuleResidentsEvent read FOnResidents write FOnResidents;
    /// <summary>
    ///   패키지 이름 → 패키지 파일 전체 경로. 빈 문자열을 돌려주면 <c>ModulePath</c> 규칙을 쓴다. 업데이트 엔진의 버전 폴더에서
    ///   찾고 열기 직전에 새 버전을 받는 해석기(<c>TPackageResolver</c>)를 꽂는 자리다.
    /// </summary>
    property OnResolvePath: TFunc<string, string> read FOnResolvePath write FOnResolvePath;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  System.Math,
  Vcl.ExtCtrls,
  System.AppInfo,
  System.Lang,
  Vcl.ModuleResidents;
{$ENDREGION}

type
  { 닫으면 해제 — 매니저가 모달리스로 만든 폼의 OnClose. 핸들러 하나를 모든 폼이 나눠 쓴다(상태가 없다). }
  TFreeOnClose = class
  public
    procedure Closing(ASender: TObject; var AAction: TCloseAction);
  end;

var
  GFreeOnClose: TFreeOnClose;

procedure TFreeOnClose.Closing(ASender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;

{$REGION 'TModuleLoadRequest'}
constructor TModuleLoadRequest.Create(const APackageName, AFileName: string);
begin
  inherited Create;
  FPackageName := APackageName;
  FFileName := AFileName;
end;

procedure TModuleLoadRequest.Cancel(const AReason: string);
begin
  FCancelled := True;
  FReason := AReason;
end;
{$ENDREGION}

{$REGION 'TModulePackage'}
constructor TModulePackage.Create(const AModuleName, AFileName: string);
begin
  inherited Create(nil);
  FModuleName := AModuleName;
  FFileName := AFileName;
  FForms := TList<TWinForm>.Create;
  FClasses := TList<TPersistentClass>.Create;
  FHandle := LoadPackage(AFileName);
end;

destructor TModulePackage.Destroy;
begin
  { 종료순서 UAF 방지(I-2): 언로드 전에 이 패키지가 만든(아직 살아있는) 폼을 먼저 해제한다.
    그렇지 않으면 앱 종료 시 본 매니저(싱글톤)가 Vcl.WinForms 보다 먼저 파이널라이즈되어
    Application 소유 폼을 나중에 해제할 때 이미 언로드된 패키지 코드를 실행하게 되어 AV 가 난다. }
  while FForms.Count > 0 do
  begin
    FForms[0].Free;   { Notification(opRemove) 이 FForms 에서 제거 }
  end;

  { 주의: 업무 코드가 <b>직접</b> 만든 것(팝업·데이터모듈·프레임)은 FForms 에 없다.
    그대로 내리면 Application 이 소유한 채 남았다가 종료 때 언로드된 VMT 를 타고 AV 가 난다.
    내리기 전에 그 모듈 클래스의 객체를 찾아 해제하고 알린다. }
  if FHandle <> 0 then
  begin
    var LFreed := TModuleResidents.FreeAll(FHandle);
    if (Length(LFreed) > 0) and Assigned(FOnResidents) then
    begin
      FOnResidents(Self, LFreed);
    end;
  end;

  { 방어적(I-1): 모듈이 finalization 에서 UnregisterClass 를 빠뜨렸어도
    댕글링 클래스 참조가 전역 레지스트리에 남지 않도록 제거한다. }
  for var LCls in FClasses do
  begin
    UnregisterClass(LCls);
  end;

  FreeAndNil(FClasses);
  FreeAndNil(FForms);

  if FHandle <> 0 then
  begin
    UnloadPackage(FHandle);
    FHandle := 0;
  end;

  inherited;
end;

function TModulePackage.CreateForm(const AFormName: string; AFreeOnClose: Boolean): TWinForm;
begin
  Result := nil;

  var LClass := GetClass('T' + AFormName);
  if (LClass = nil) or not LClass.InheritsFrom(TWinForm) then
  begin
    Exit;
  end;

  if FClasses.IndexOf(TPersistentClass(LClass)) < 0 then
  begin
    FClasses.Add(TPersistentClass(LClass));
  end;

  { 주의: 소유자를 <c>Application</c> 으로 두지 않는다 — 폼 파일이 이름(Name)을 정하므로 같은 화면을 두 번 만들면
    "같은 이름의 컴포넌트가 이미 있다"로 실패한다. 수명은 이 패키지가 쥔다(FForms, Destroy 에서 해제). }
  Result := TWinFormClass(LClass).Create(nil);

  { 닫으면 해제 — 닫기만 하고 살아 있는 폼도 「쓰는 곳」으로 세면 패키지가 영영 내려가지 않는다. 폼 파일이나 폼 클래스가
    <c>OnClose</c> 를 이미 정했으면 그 폼의 결정을 따른다(숨기기로 했다면 그 폼은 아직 쓰이는 것이다). 모달은 매니저가
    직접 해제하므로(ShowModal) 여기서 빠진다. }
  if AFreeOnClose and not Assigned(Result.OnClose) then
  begin
    Result.OnClose := GFreeOnClose.Closing;
  end;
  FForms.Add(Result);
  Result.FreeNotification(Self);
  FLastUsed := GetTickCount64;   // 사용 시점 갱신(LRU keep-alive 판단용)
end;

function TModulePackage.GetCount: Integer;
begin
  Result := FForms.Count;
end;

function TModulePackage.InUse: Boolean;
begin
  Result := (FForms.Count > 0) or (FHolds > 0);
end;

procedure TModulePackage.AddHold;
begin
  Inc(FHolds);
  FLastUsed := GetTickCount64;
end;

procedure TModulePackage.ReleaseHold;
begin
  if FHolds > 0 then
    Dec(FHolds);
  FLastUsed := GetTickCount64;   // 유휴 시간은 마지막 사용이 끝난 때부터
  if not InUse and Assigned(FOnEmpty) then
    FOnEmpty();
end;

procedure TModulePackage.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 주의: <b>소멸 중에도 들어온다.</b> Destroy 가 FForms 를 비운 뒤 inherited 로 내려가면
    TComponent.Destroy 가 아직 남은 free-notification 을 풀며 이 경로를 다시 탄다 —
    그때 FForms 는 이미 해제돼 있다(증상: 종료할 때 AV). FreeAndNil 과 이 가드는
    <b>둘 다</b> 있어야 한다. FreeAndNil 만으로는 nil 역참조이고, 가드만으로는 필드가
    쓰레기 값이다. }
  if not Assigned(FForms) then
  begin
    Exit;
  end;

  if (AOperation = opRemove) and (AComponent is TWinForm) then
  begin
    FForms.Remove(TWinForm(AComponent));

    if FForms.Count = 0 then
      FLastUsed := GetTickCount64;   // 유휴 시간은 마지막 폼이 닫힌 때부터
    if not InUse and Assigned(FOnEmpty) then
    begin
      FOnEmpty();
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TFormManager'}
class destructor TFormManager.Destroy;
begin
  FreeAndNil(FInstance);
end;

class function TFormManager.GetInstance: TFormManager;
begin
  if FInstance = nil then
    FInstance := TFormManager.Create;

  Result := FInstance;
end;

constructor TFormManager.Create;
begin
  inherited Create;
  FPackageExtension := DEFAULT_PACKAGE_EXT;
  FHistory := TList<string>.Create;
  FHistoryIndex := -1;
  FGuards := TList<TRouteGuard>.Create;
  FItems := TObjectDictionary<string, TModulePackage>.Create([doOwnsValues]);
  FScreens := TDictionary<string, TScreenInfo>.Create;
  FKeepAlive := 0;   // 기본 0: 유휴·미고정 패키지 전부 언로드(하위 호환)
  FIdleUnloadMs := 0;

  FModulePath := TAppInfo.Paths.ExeDir;
end;

destructor TFormManager.Destroy;
begin
  FreeAndNil(FIdleTimer);
  FScreens.Free;
  { 주의: 가드를 패키지보다 먼저 놓는다 — 업무 패키지 이 단 가드(익명 함수)를 놓을 때 그 패키지의 코드(_Release)를 부르므로,
    패키지를 내린 뒤에 놓으면 종료 때 AV 가 났다. }
  FGuards.Free;
  FItems.Free;
  FHistory.Free;
  inherited;
end;

procedure TFormManager.AddGuard(AGuard: TRouteGuard);
begin
  if Assigned(AGuard) then
  begin
    FGuards.Add(AGuard);
  end;
end;

procedure TFormManager.ClearGuards;
begin
  FGuards.Clear;
end;

procedure TFormManager.RemoveGuard(AGuard: TRouteGuard);
begin
  FGuards.Remove(AGuard);
end;

procedure TFormManager.DropGuardsOf(AModule: HMODULE);
begin
  { 주의: 패키지를 내리기 전에 그 패키지 코드로 된 가드를 뗀다 — 업무 화면이 문서대로 AddGuard 를 달고 닫히면 유휴 언로드가
    곧바로 패키지를 내리는데, 가드는 남아 다음 이동에서 내려간 코드를 불러 AV 가 났다. 익명 함수는 인터페이스라 그 Invoke
    (QueryInterface·_AddRef·_Release 다음 넷째 칸)가 어느 모듈에 있는지로 가린다. }
  if AModule = 0 then
  begin
    Exit;
  end;

  for var I := FGuards.Count - 1 downto 0 do
  begin
    var LGuard := FGuards[I];
    var LIntf := PPointer(@LGuard)^;
    if LIntf = nil then
    begin
      Continue;
    end;

    var LInvoke := PPointerArray(PPointer(LIntf)^)^[3];
    if FindHInstance(LInvoke) = AModule then
    begin
      FGuards.Delete(I);
    end;
  end;
end;

{ 등록된 가드를 모두 물어본다. 하나라도 거부하면 이동하지 않는다. }
function TFormManager.CanLeave(const ATo: string): Boolean;
begin
  Result := True;

  var LFrom := CurrentRoute;
  for var LGuard in FGuards do
  begin
    LGuard(LFrom, ATo, Result);
    if not Result then
    begin
      Exit;   // 첫 거부에서 멈춘다 — 뒤 가드가 다시 True 로 되돌리지 못하게
    end;
  end;
end;

function TFormManager.CurrentRoute: string;
begin
  if (FHistoryIndex >= 0) and (FHistoryIndex < FHistory.Count) then
  begin
    Result := FHistory[FHistoryIndex];
  end
  else
  begin
    Result := '';
  end;
end;

function TFormManager.CanGoBack: Boolean;
begin
  Result := FHistoryIndex > 0;
end;

function TFormManager.CanGoForward: Boolean;
begin
  Result := (FHistory.Count > 0) and (FHistoryIndex < FHistory.Count - 1);
end;

function TFormManager.GoForward(const AParams: IValue): IValue;
begin
  Result := nil;

  if not CanGoForward then
  begin
    Exit;
  end;

  // 주의: 앞으로 가기도 가드를 지난다(AddGuard 의 약속) — 빠져 있어 미저장 확인 없이 이동했다.
  if not CanLeave(FHistory[FHistoryIndex + 1]) then
  begin
    Exit;
  end;

  Inc(FHistoryIndex);
  ShowRoute(FHistory[FHistoryIndex], AParams, Result);
end;

function TFormManager.GoBack(const AParams: IValue): IValue;
begin
  Result := nil;

  if CanGoBack and CanLeave(FHistory[FHistoryIndex - 1]) then
  begin
    { 인덱스만 뒤로 옮기고 표시한다 — Navigate 를 부르면 히스토리가 다시 잘려
      Forward 가 불가능해진다. }
    Dec(FHistoryIndex);
    ShowRoute(FHistory[FHistoryIndex], AParams, Result);
  end;
end;

procedure TFormManager.SetPackageExtension(const AValue: string);
begin
  if (AValue <> '') and (AValue[1] <> '.') then
    FPackageExtension := '.' + AValue
  else
    FPackageExtension := AValue;
end;

function TFormManager.IsLoaded(const APackageName: string): Boolean;
begin
  Result := FItems.ContainsKey(APackageName.ToLower);
end;

function TFormManager.Load(const APackageName: string): TModulePackage;
begin
  if FItems.TryGetValue(APackageName.ToLower, Result) then
  begin
    Exit;
  end;

  { 로드 전 해석: 업데이트 엔진의 버전 폴더처럼 패키지마다 위치가 다르면 훅이 경로를 정한다(그 자리에서
    「열기 직전 업데이트」도 한다 — TPackageResolver). 빈 문자열이면 ModulePath 규칙. }
  var LFileName := '';
  if Assigned(FOnResolvePath) then
    LFileName := FOnResolvePath(APackageName);
  if LFileName = '' then
    LFileName := TPath.Combine(FModulePath, APackageName + FPackageExtension);
  Result := LoadFrom(APackageName, LFileName);
end;

function TFormManager.Find(const APackageName: string): TModulePackage;
begin
  if not FItems.TryGetValue(APackageName.ToLower, Result) then
    Result := nil;
end;

function TFormManager.UseCount(const APackageName: string): Integer;
begin
  var LPkg := Find(APackageName);
  if LPkg = nil then
    Exit(0);
  Result := LPkg.Count + LPkg.HoldCount;
end;

function TFormManager.UnloadNow(const APackageName: string): Boolean;
begin
  var LPkg := Find(APackageName);
  if LPkg = nil then
    Exit(True);
  if LPkg.InUse then
    Exit(False);
  if Assigned(FOnUnload) then
    FOnUnload(LPkg);
  DropGuardsOf(LPkg.Handle);
  FItems.Remove(APackageName.ToLower);   { doOwnsValues — 패키지 해제(UnloadPackage) }
  Result := True;
end;

function TFormManager.LoadFrom(const APackageName, AFileName: string): TModulePackage;
begin
  if FItems.TryGetValue(APackageName.ToLower, Result) then
  begin
    Exit;
  end;
  var LFileName := AFileName;

  { 버전 관리 지점 — 처리기가 경로를 바꾸거나 막는다. 파일 확인보다 먼저라, 처리기가 새 판을 받아 놓을 수도 있다. }
  if Assigned(FOnBeforeLoad) then
  begin
    var LRequest := TModuleLoadRequest.Create(APackageName, LFileName);
    try
      FOnBeforeLoad(LRequest);
      if LRequest.Cancelled then
      begin
        raise EModuleLoadCancelled.Create(SRes(@SModuleLoadCancelledFormat, [APackageName, LRequest.Reason]));
      end;

      LFileName := LRequest.FileName;
    finally
      LRequest.Free;
    end;
  end;

  if not TFile.Exists(LFileName) then
    raise EFileNotFoundException.Create(SRes(@SModulePackageNotFound, [LFileName]));
  Result := TModulePackage.Create(APackageName, LFileName);
  Result.OnEmpty := QueueUnloadIdle;
  Result.OnResidents :=
    procedure(APackage: TModulePackage; AFreed: TArray<string>)
    begin
      if Assigned(FOnResidents) then
      begin
        FOnResidents(APackage, AFreed);
      end;
    end;
  FItems.Add(APackageName.ToLower, Result);

  if Assigned(FOnLoad) then
    FOnLoad(Result);
end;

function TFormManager.Navigate(const AScreenId: string; const AParams: IValue): IValue;
begin
  { 경로 패턴을 쓰면 화면의 Request 에 경로 파라미터가 합쳐진다 —
    'order/:id' 로 등록하고 'order/1024' 로 이동하면 Request.S['id'] = '1024'. }
  Result := nil;

  if not CanLeave(AScreenId) then
  begin
    Exit;   // 가드가 거부 — 히스토리도 건드리지 않는다
  end;

  { 새 이동은 앞쪽(Forward) 기록을 잘라내고 덧붙인다 — 브라우저와 같은 동작.
    주의: 띄우기 <b>전에</b> 기록한다 — 모달이 끝난 뒤 기록하면 그 화면 안에서 다시 이동할 때 가드의 AFrom 이 그 이전 화면이
    되고 기록이 [안쪽, 바깥쪽] 순서로 쌓여 뒤로 가기가 엉뚱한 화면으로 갔다. }
  while FHistory.Count > FHistoryIndex + 1 do
  begin
    FHistory.Delete(FHistory.Count - 1);
  end;

  FHistory.Add(AScreenId);
  FHistoryIndex := FHistory.Count - 1;

  try
    ShowRoute(AScreenId, AParams, Result);
  except
    // 띄우지 못했으면(등록 없음 등) 기록을 되돌린다.
    var LAt := FHistory.LastIndexOf(AScreenId);
    if LAt >= 0 then
    begin
      FHistory.Delete(LAt);
    end;

    FHistoryIndex := System.Math.Min(FHistoryIndex, FHistory.Count - 1);
    raise;
  end;
end;

function TFormManager.Open(const APackageName, AFormName: string): TWinForm;
begin
  Result := MakeForm(APackageName, AFormName, True);
end;

function TFormManager.MakeForm(const APackageName, AFormName: string; AFreeOnClose: Boolean): TWinForm;
begin
  Result := Load(APackageName).CreateForm(AFormName, AFreeOnClose);
  if Result = nil then
    raise EClassNotFound.Create(SRes(@SFormClassNotFound, [AFormName, APackageName]));
end;

function TFormManager.OpenScreen(const AScreenId: string): TWinForm;
begin
  var LInfo := ResolveScreen(AScreenId);
  Result := Open(LInfo.PackageName, LInfo.FormName);

  var LScreen: IScreen;
  if Supports(Result, IScreen, LScreen) then
  begin
    LScreen.ScreenActivated;
  end;
end;

procedure TFormManager.Pin(const APackageName: string);
begin
  Load(APackageName).Pinned := True;
end;

function TFormManager.GetScreenInfo(const AScreenId: string): TScreenInfo;
begin
  Result := ResolveScreen(AScreenId);
end;

function TFormManager.ShowModalForm(const APackageName, AFormName: string;
  const ABeforeShow: TProc<TWinForm>): Integer;
begin
  var LForm := MakeForm(APackageName, AFormName, False);   // 모달은 아래에서 직접 해제한다
  try
    if Assigned(ABeforeShow) then
    begin
      ABeforeShow(LForm);
    end;

    Result := LForm.ShowModal;
  finally
    LForm.Free;
    QueueUnloadIdle;
  end;
end;

procedure TFormManager.QueueUnloadIdle;
begin
  { 폼 파괴 콜스택에서 즉시 언로드하면 그 폼 코드가 스택에 있어 위험하므로
    메시지 루프로 지연한다(M-1). }
  TThread.ForceQueue(nil,
    procedure
    begin
      if Assigned(FInstance) then
      begin
        FInstance.UnloadIdle;
      end;
    end);
end;

procedure TFormManager.RegisterScreen(const AScreenId, APackageName, AFormName: string);
begin
  var LInfo: TScreenInfo;
  LInfo.ScreenId := AScreenId;
  LInfo.PackageName := APackageName;
  LInfo.FormName := AFormName;
  FScreens.AddOrSetValue(AScreenId.ToLower, LInfo);
end;

function TFormManager.MatchRoute(const ARoute: string; out AInfo: TScreenInfo;
  var AParams: IValue): Boolean;
begin
  Result := False;

  { ① 정확히 일치하는 등록이 있으면 그것이 이긴다 — 기존 동작(패턴 없는 ScreenId)을
    빠른 경로로 유지하기 위해서다. }
  if FScreens.TryGetValue(ARoute.ToLower, AInfo) then
  begin
    Exit(True);
  end;

  { ② 패턴 매칭 — '/' 로 자른 뒤 세그먼트 수가 같은 것만 비교한다.
    ':' 로 시작하는 세그먼트는 무엇이든 받고 그 값을 파라미터로 뽑는다. }
  var LParts := ARoute.ToLower.Split(['/']);

  for var LPair in FScreens do
  begin
    if LPair.Key.IndexOf(':') < 0 then
    begin
      Continue;   // 패턴이 아닌 등록은 ① 에서 이미 걸러졌다
    end;

    var LPatParts := LPair.Key.Split(['/']);
    if Length(LPatParts) <> Length(LParts) then
    begin
      Continue;
    end;

    { 고정 세그먼트가 모두 맞는지 먼저 확인한다 — 확인 전에 파라미터를 채우면
      뒤에서 불일치가 나왔을 때 호출자의 IValue 가 오염된다. }
    var LOk := True;
    for var I := 0 to High(LPatParts) do
    begin
      if (not LPatParts[I].StartsWith(':')) and (LPatParts[I] <> LParts[I]) then
      begin
        LOk := False;
        Break;
      end;
    end;

    if not LOk then
    begin
      Continue;
    end;

    if not Assigned(AParams) then
    begin
      AParams := TValueObject.New;
    end;

    for var I := 0 to High(LPatParts) do
    begin
      if LPatParts[I].StartsWith(':') then
      begin
        var LName := LPatParts[I].Substring(1);
        { 호출자가 이미 넣은 값은 건드리지 않는다. }
        if not AParams.Exists(LName) then
        begin
          AParams.S[LName] := LParts[I];
        end;
      end;
    end;

    AInfo := FScreens[LPair.Key];
    Exit(True);
  end;
end;

function TFormManager.ResolveScreen(const AScreenId: string): TScreenInfo;
begin
  if not FScreens.TryGetValue(AScreenId.ToLower, Result) then
  begin
    raise EClassNotFound.Create(SRes(@SScreenIdNotRegistered, [AScreenId]));
  end;
end;

function TFormManager.ShowModal(const APackageName, AFormName: string;
  const AParams: IValue): Integer;
begin
  var LForm := MakeForm(APackageName, AFormName, False);   // 모달은 아래에서 직접 해제한다
  try
    if LForm is TCustomForm then
      Result := TCustomForm(LForm).ShowModalWithParams(AParams)
    else
      Result := LForm.ShowModal;
  finally
    LForm.Free;
    QueueUnloadIdle;
  end;
end;

function TFormManager.ShowModal(const APackageName, AFormName: string; const AParams: IValue;
  out AResponse: IValue): Integer;
begin
  AResponse := nil;

  var LForm := MakeForm(APackageName, AFormName, False);   // 모달은 아래에서 직접 해제한다
  try
    if LForm is TCustomForm then
    begin
      Result := TCustomForm(LForm).ShowModalWithParams(AParams);
      { Response 는 폼을 Free 하기 전에 읽는다 — IValue 는 인터페이스이므로
        폼 해제 후에도 이 참조는 유효하다(M-3). }
      AResponse := TCustomForm(LForm).Response;
    end
    else
    begin
      Result := LForm.ShowModal;
    end;
  finally
    LForm.Free;
    QueueUnloadIdle;
  end;
end;

function TFormManager.ShowModalScreen(const AScreenId: string; const AParams: IValue;
  out AResponse: IValue): Integer;
begin
  var LInfo := ResolveScreen(AScreenId);
  Result := ShowModal(LInfo.PackageName, LInfo.FormName, AParams, AResponse);
end;

function TFormManager.ShowRoute(const ARoute: string; const AParams: IValue;
  out AResponse: IValue): Integer;
begin
  { 주의: 찾은 등록(LInfo)으로 띄운다 — 화면 ID 로 다시 찾으면 정확히 일치하는 키만 보므로 'order/:id' 로 등록한 화면에
    'order/1024' 로 가면 늘 「등록되지 않은 화면」 예외였다. 뒤로·앞으로 가기도 이 길로 경로 파라미터를 되살린다. }
  var LInfo: TScreenInfo;
  var LParams := AParams;
  if not MatchRoute(ARoute, LInfo, LParams) then
  begin
    LInfo := ResolveScreen(ARoute);   // 없으면 같은 예외
  end;

  Result := ShowModal(LInfo.PackageName, LInfo.FormName, LParams, AResponse);
end;

type
  { 점유 토큰 — 패키지 객체가 아니라 이름을 쥔다(매니저·패키지가 먼저 사라져도 놓을 때 안전). }
  TModuleHold = class(TInterfacedObject)
  strict private
    FName: string;
  public
    constructor Create(const AName: string);
    destructor Destroy; override;
  end;

constructor TModuleHold.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

destructor TModuleHold.Destroy;
begin
  var LMgr := TFormManager.InstanceIfAny;
  if Assigned(LMgr) then
    LMgr.ReleaseHold(FName);
  inherited;
end;

class function TFormManager.InstanceIfAny: TFormManager;
begin
  Result := FInstance;
end;

function TFormManager.Hold(const APackageName: string): IInterface;
begin
  Load(APackageName).AddHold;
  Result := TModuleHold.Create(APackageName.ToLower);
end;

procedure TFormManager.ReleaseHold(const AKey: string);
var
  LPkg: TModulePackage;
begin
  if FItems.TryGetValue(AKey, LPkg) then
    LPkg.ReleaseHold;   // 비면 OnEmpty → QueueUnloadIdle
end;

function TFormManager.HoldCount(const APackageName: string): Integer;
var
  LPkg: TModulePackage;
begin
  if FItems.TryGetValue(APackageName.ToLower, LPkg) then
    Result := LPkg.HoldCount
  else
    Result := 0;
end;

procedure TFormManager.IdleTimerTick(Sender: TObject);
begin
  TTimer(FIdleTimer).Enabled := False;
  UnloadIdle;
end;

procedure TFormManager.Unpin(const APackageName: string);
begin
  var LPackage: TModulePackage;
  if FItems.TryGetValue(APackageName.ToLower, LPackage) then
  begin
    LPackage.Pinned := False;
  end;
end;

procedure TFormManager.UnloadIdle;
begin
  // 언로드 후보: Count=0 & 미고정. 그 중 LastUsed 최신 FKeepAlive 개는 상주(thrash 방지).
  // FKeepAlive=0(기본) 이면 남기는 개수가 0 이므로 후보 전부가 언로드 대상 — 하위 호환.
  var LIdle := TList<TModulePackage>.Create;
  try
    var LNow := GetTickCount64;
    var LWait: UInt64 := 0;   // 아직 유휴 시간이 덜 찬 것 중 가장 빨리 차는 남은 시간
    for var LKey in FItems.Keys.ToArray do
    begin
      var LPkg := FItems[LKey];
      if LPkg.InUse or LPkg.Pinned then
        Continue;
      { 유휴 시간 정책 — 덜 찼으면 이번에는 남기고 타이머로 다시 본다. }
      if (FIdleUnloadMs > 0) and (LNow - LPkg.LastUsed < FIdleUnloadMs) then
      begin
        var LLeft := FIdleUnloadMs - (LNow - LPkg.LastUsed);
        if (LWait = 0) or (LLeft < LWait) then
          LWait := LLeft;
        Continue;
      end;
      LIdle.Add(LPkg);
    end;
    if LWait > 0 then
    begin
      if FIdleTimer = nil then
      begin
        FIdleTimer := TTimer.Create(nil);
        TTimer(FIdleTimer).OnTimer := IdleTimerTick;
      end;
      TTimer(FIdleTimer).Enabled := False;
      TTimer(FIdleTimer).Interval := Cardinal(LWait) + 10;
      TTimer(FIdleTimer).Enabled := True;
    end;

    LIdle.Sort(TComparer<TModulePackage>.Construct(
      function(const A, B: TModulePackage): Integer
      begin
        Result := -CompareValue(A.LastUsed, B.LastUsed);   // 최신 먼저
      end));

    // 앞 FKeepAlive 개는 남기고 나머지 언로드. 음수 KeepAlive 는 0 으로 클램프(LIdle[-1] 범위오류 방지).
    for var I := System.Math.Max(FKeepAlive, 0) to LIdle.Count - 1 do
    begin
      if Assigned(FOnUnload) then
      begin
        FOnUnload(LIdle[I]);
      end;

      DropGuardsOf(LIdle[I].Handle);
      FItems.Remove(LIdle[I].ModuleName.ToLower);   { doOwnsValues — 패키지 해제(UnloadPackage) }
    end;
  finally
    LIdle.Free;
  end;
end;
{$ENDREGION}

var
  ModuleManagerResStrings: array[0..2] of TResStringItem;

initialization
  ModuleManagerResStrings[0].Res := @SModulePackageNotFound; ModuleManagerResStrings[0].Name := 'SModulePackageNotFound';
  ModuleManagerResStrings[1].Res := @SFormClassNotFound; ModuleManagerResStrings[1].Name := 'SFormClassNotFound';
  ModuleManagerResStrings[2].Res := @SScreenIdNotRegistered; ModuleManagerResStrings[2].Name := 'SScreenIdNotRegistered';
  SCRegisterResStrings('Vcl.ModuleManager', ModuleManagerResStrings);
  GFreeOnClose := TFreeOnClose.Create;

finalization
  FreeAndNil(GFreeOnClose);
  SCUnregisterResStrings(ModuleManagerResStrings);

end.
