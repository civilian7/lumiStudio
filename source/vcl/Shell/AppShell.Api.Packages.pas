/// <summary>
///   업무 화면 패키지·확장 상태 서비스 계약 — 열 때 최신으로 맞추기, 실린 패키지 상태, 실린 확장 목록.
/// </summary>
/// <remarks>
///   <para>패키지는 내용 주소 blob 과 서명된 매니페스트로 받고, 버전 폴더에 둔 뒤 <c>current.json</c> 을
///   원자적으로 바꾼다. 이 계약은 그 위에서 「이 화면을 열 수 있게 해 달라」만 묻는다.</para>
///   <para>주의: 델파이는 같은 유닛을 품은 패키지를 둘 실을 수 없다 — 실린 패키지는 반드시 내린 뒤 새 판을 싣는다.
///   그래서 <c>EnsureCurrent</c> 는 열린 인스턴스가 있으면 사용자에게 묻거나 <c>spsPending</c> 으로 미룬다.</para>
///   <para>주의: 판 규칙 — 공개한 GUID·메서드 순서는 바꾸지 않는다. 늘리면 <c>I…2</c>.</para>
/// </remarks>
unit AppShell.Api.Packages;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  AppShell.Api.Contrib;
{$ENDREGION}

type
  /// <summary>열 때 업데이트 정책.</summary>
  TUpdatePolicy = (
    /// <summary>시간 예산 안에 새 판이 오면 그것으로, 넘으면 설치본으로 연다(기본).</summary>
    supBudget,
    /// <summary>새 판을 받을 때까지 기다린다(<c>mandatory</c>·<c>minVersion</c> 미만).</summary>
    supWaitLatest,
    /// <summary>확인하지 않고 설치본으로 연다(오프라인).</summary>
    supInstalledOnly
  );

  /// <summary>패키지 하나의 상태.</summary>
  TPackageState = (
    /// <summary>카탈로그에 없다.</summary>
    spsUnknown,
    /// <summary>카탈로그에 있지만 받지 않았다.</summary>
    spsNotInstalled,
    /// <summary>받아 두었고 실리지 않았다.</summary>
    spsInstalled,
    /// <summary>실려 있다.</summary>
    spsLoaded,
    /// <summary>받거나 바꾸는 중이다.</summary>
    spsUpdating,
    /// <summary>새 판이 다음 시작에 적용된다.</summary>
    spsPending,
    /// <summary>마지막 시도가 실패했다.</summary>
    spsFailed,
    /// <summary>실패한 판이 격리 목록에 있다.</summary>
    spsQuarantined
  );

  /// <summary>진행 중인 패키지 작업.</summary>
  IPackageOperation = interface
    ['{E017915B-679C-4E4D-A951-6802979E03A7}']
    /// <summary>패키지 ID.</summary>
    function  PackageId: string;
    /// <summary>진행률(0~100). 모르면 -1.</summary>
    function  Progress: Integer;
    /// <summary>끝났는가(성공·실패·취소 모두).</summary>
    function  Finished: Boolean;
    /// <summary>취소한다. 이미 받은 blob 은 남는다.</summary>
    procedure Cancel;
  end;

  /// <summary>작업이 끝났음을 받는다 — 메인 스레드에서 불린다.</summary>
  IPackageReady = interface
    ['{A56C69B0-F5B8-4A44-A7AB-DD8F1F1A2D71}']
    /// <summary>작업이 끝났다.</summary>
    /// <param name="AOperation">끝난 작업.</param>
    /// <param name="ASucceeded">화면을 열 수 있게 됐는가.</param>
    /// <param name="AMessage">실패 사유(사용자에게 보일 문구).</param>
    procedure PackageReady(const AOperation: IPackageOperation; ASucceeded: Boolean; const AMessage: string);
  end;

  /// <summary>패키지 수명의 변화를 받는다.</summary>
  IPackageNotifier = interface(INotifier)
    ['{1C972FF2-F049-4AF0-AC4D-F3AB15C0A212}']
    /// <summary>새 판으로 바꾸기 직전(열린 인스턴스를 닫기 전).</summary>
    procedure BeforeUpdate(const APackageId: string);
    /// <summary>새 판으로 바뀌었다.</summary>
    procedure AfterUpdate(const APackageId, AVersion: string);
    /// <summary>실었다.</summary>
    procedure PackageLoaded(const APackageId: string);
    /// <summary>내렸다.</summary>
    procedure PackageUnloaded(const APackageId: string);
    /// <summary>실패했다(되돌린 뒤).</summary>
    procedure PackageFailed(const APackageId, AMessage: string);
  end;

  /// <summary>매니페스트와 blob 을 가져오는 곳(HTTP 배포 서버·폴더).</summary>
  IUpdateProvider = interface
    ['{135ABF2C-E6F8-482B-A2AC-A9B233A33870}']
    /// <summary>공급자 이름(로그용).</summary>
    function  Name: string;
    /// <summary>서명된 매니페스트를 가져온다.</summary>
    /// <param name="AETag">지난번 ETag. 같으면 받지 않는다.</param>
    /// <param name="ANewETag">새 ETag.</param>
    /// <param name="AManifest">받은 매니페스트(서명 봉투 JSON). 바뀌지 않았으면 빈다.</param>
    /// <returns>닿았으면 True(바뀌지 않았어도). 오프라인이면 False.</returns>
    function  FetchManifest(const AETag: string; out ANewETag, AManifest: string): Boolean;
    /// <summary>blob 하나를 파일로 받는다. 해시 검증은 부르는 쪽이 한다.</summary>
    function  FetchBlob(const ASha256, ADestFile: string): Boolean;
  end;

  /// <summary>업무 화면 패키지.</summary>
  IPackageServices = interface
    ['{7ED0B986-2DD8-4DFA-88C7-64F3ABDB1FA7}']
    /// <summary>
    ///   화면 코드를 내놓는 패키지를 정책대로 최신으로 맞추고 싣는다. 워커에서 받고 메인 스레드에서 싣는다.
    /// </summary>
    /// <param name="AScreenCode">열려는 화면 코드.</param>
    /// <param name="APolicy">정책.</param>
    /// <param name="ADone">끝나면 부를 쪽. nil 이면 알리지 않는다.</param>
    /// <returns>작업. 이미 최신이고 실려 있으면 끝난 작업.</returns>
    function  EnsureCurrent(const AScreenCode: string; APolicy: TUpdatePolicy;
      const ADone: IPackageReady): IPackageOperation;
    /// <summary>패키지 상태.</summary>
    function  State(const APackageId: string): TPackageState;
    /// <summary>설치된 판. 없으면 빈 문자열.</summary>
    function  InstalledVersion(const APackageId: string): string;
    /// <summary>지금 공급자.</summary>
    function  Provider: IUpdateProvider;
    /// <summary>알림을 구독하고 번호를 돌려준다.</summary>
    function  AddNotifier(const ANotifier: IPackageNotifier): Integer;
    /// <summary>그 번호의 구독을 푼다.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>확장 하나의 상태.</summary>
  TAddOnState = (
    /// <summary>실려 있고 <c>Initialize</c> 를 마쳤다.</summary>
    sasLoaded,
    /// <summary>싣거나 <c>Initialize</c> 하다 실패해 격리됐다.</summary>
    sasFailed,
    /// <summary>사용자가 껐다.</summary>
    sasDisabled,
    /// <summary>잔여물이 남아 다음 실행에 빠진다.</summary>
    sasPendingRemoval,
    /// <summary>켜져 있지만 지금은 실려 있지 않다(아직 싣지 않았거나 요청으로 내렸다).</summary>
    sasUnloaded
  );

  /// <summary>실린 확장 하나의 정보.</summary>
  TAddOnInfo = record
    /// <summary>확장 ID.</summary>
    Id: string;
    /// <summary>BPL 경로.</summary>
    ModulePath: string;
    /// <summary>판.</summary>
    Version: string;
    /// <summary>상태.</summary>
    State: TAddOnState;
    /// <summary>실패·보류 사유.</summary>
    Message: string;
  end;

  /// <summary>확장 수명의 변화를 받는다.</summary>
  IAddOnNotifier = interface(INotifier)
    ['{5324A882-CA9C-475C-A98E-D09A56FF9648}']
    /// <summary>확장을 싣고 <c>Initialize</c> 를 마쳤다.</summary>
    procedure AddOnLoaded(const AId: string);
    /// <summary>확장을 내렸다.</summary>
    procedure AddOnUnloaded(const AId: string);
    /// <summary>확장이 실패해 격리됐다.</summary>
    procedure AddOnFailed(const AId, AMessage: string);
  end;

  /// <summary>실린 확장 목록·상태.</summary>
  IAddOnServices = interface
    ['{B609F46D-4291-45A6-ADE1-2AFA31F522E8}']
    /// <summary>알고 있는 확장 수(실패·보류 포함).</summary>
    function  Count: Integer;
    /// <summary>그 번호의 확장 정보(0 부터).</summary>
    function  Info(AIndex: Integer): TAddOnInfo;
    /// <summary>ID 로 찾는다.</summary>
    function  Find(const AId: string; out AInfo: TAddOnInfo): Boolean;
    /// <summary>알림을 구독하고 번호를 돌려준다.</summary>
    function  AddNotifier(const ANotifier: IAddOnNotifier): Integer;
    /// <summary>그 번호의 구독을 푼다.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

implementation

end.
