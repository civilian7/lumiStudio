unit Vcl.Workbench;

// 공용 앱 셸의 「판 자리」 — 왼쪽·오른쪽·아래 도크 호스트 셋과 가운데 문서 영역.
//
// 판은 코드(AddPanel)로도 .dfm 으로도 더한다 — .dfm 에서 워크벤치의 자식으로 놓은 판은 Loaded 가
// AdoptPanel 로 거둔다. 디자이너에서는 도크 매니저를 돌리지 않고, 영역마다 판을 탭으로 늘어놓은
// 정적 미리보기만 보인다(IDE 안에서 도크 트리·명령·설정을 건드리지 않게).
// 치수는 96dpi 논리값이다. 워크벤치 자신은 픽셀 필드를 들지 않는다 — 폭은 호스트의
// ExpandedExtent(논리값)가 들고 있어 ChangeScale 재정의가 필요 없다.

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.Generics.Collections,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Panel,
  Vcl.PageControl,
  Vcl.Bar,
  Vcl.CommandManager,
  Vcl.Dock.Panel,
  Vcl.Dock.Manager,
  Vcl.Dock.Host;
{$ENDREGION}

resourcestring
  SWorkbenchCmdHideAll = '모든 패널 숨기기';
  SWorkbenchCmdLayoutLock = '레이아웃 잠금';
  SWorkbenchCmdLayoutReset = '기본 배치로 되돌리기';
  SWorkbenchPanelIdEmpty = '패널 ID 가 비어 있습니다.';
  SWorkbenchPanelIdDuplicate = '같은 ID 의 패널이 이미 있습니다: %s';
  SWorkbenchPanelIdUnknown = '등록되지 않은 패널 ID 입니다: %s';
  SWorkbenchCommandNameTaken = '같은 이름의 명령이 이미 있습니다: %s';
  SWorkbenchLayoutLoadFailed = '저장된 배치를 읽지 못해 기본 배치로 엽니다: %s';
  SWorkbenchPanelRegistered = '이미 등록된 패널입니다 — ID·기본 영역은 등록 뒤 바꿀 수 없습니다: %s';

const
  WB_CMD_HIDE_ALL = 'view.layout.hideAll';
  WB_CMD_LAYOUT_LOCK = 'view.layout.lock';
  WB_CMD_LAYOUT_RESET = 'view.layout.reset';
  WB_CMD_PANEL_PREFIX = 'view.panel.';
  WB_SETTINGS_KEY = 'workbench';
  // 96dpi 논리값 — R7
  WB_DEFAULT_LEFT = 240;
  WB_DEFAULT_RIGHT = 280;
  WB_DEFAULT_BOTTOM = 200;

type
  /// <summary>워크벤치의 판 자리. 문서 영역을 둘러싼 세 가장자리다.</summary>
  TWorkbenchArea = (
    waLeft,
    waRight,
    waBottom
  );

  /// <summary><see cref="TWorkbenchArea"/> 를 저장용 문자열로 바꾼다.</summary>
  TWorkbenchAreaHelper = record helper for TWorkbenchArea
    /// <summary>저장본과 도크 그룹 이름에 쓰는 문자열.</summary>
    /// <returns><c>'left'</c> / <c>'right'</c> / <c>'bottom'</c>.</returns>
    function  ToString: string;
  end;

  /// <summary>판 자리의 집합. 판이 붙을 수 있는 영역을 정할 때 쓴다.</summary>
  TWorkbenchAreas = set of TWorkbenchArea;

  TWorkbenchPanel = class;
  TWorkbench = class;

  /// <summary>판이 실제로 화면에 보이기 시작하거나 가려질 때.</summary>
  TWorkbenchShownEvent = procedure(ASender: TWorkbenchPanel; AShown: Boolean) of object;
  /// <summary>저장된 배치가 없을 때 옛 설정을 옮겨 올 기회.</summary>
  TWorkbenchLegacyEvent = procedure(ASender: TWorkbench) of object;

  /// <summary>워크벤치 사용 오류(빈 ID·중복 ID 등).</summary>
  EWorkbenchError = class(Exception);

  /// <summary>
  ///   워크벤치의 판 하나. 도크 패널 안에서 태어나며, 앱은 이 컨트롤에 자기 화면을 얹는다.
  /// </summary>
  /// <remarks>
  ///   <see cref="TWorkbench.AddPanel"/> 로 만들거나, <c>.dfm</c> 에 워크벤치의 자식으로 놓는다
  ///   (<see cref="TWorkbench.Loaded"/> 가 <see cref="TWorkbench.AdoptPanel"/> 로 거둔다).
  ///   판이 다른 영역으로 옮겨지거나 띄워져도 이 객체는 그대로다 — 앱이 쥔 참조는 끝까지 유효하다.
  ///   주의: <see cref="PanelId"/>·<see cref="DefaultArea"/> 는 <b>등록 전에만</b> 바꿀 수 있다(.dfm 읽기·디자이너·
  ///   코드로 만든 뒤 <c>AdoptPanel</c> 전). 등록된 판에서 바꾸면 <c>EWorkbenchError</c> 가 난다 — 저장본·명령
  ///   이름이 ID 에 묶여 있어 조용히 무시하면 배치가 엉뚱한 판으로 간다.
  ///   주의: 위치·크기(<c>Left</c>·<c>Top</c>·<c>Width</c>·<c>Height</c>)는 <c>.dfm</c> 에 싣지 않는다 — 도크가 정한다.
  /// </remarks>
  TWorkbenchPanel = class(TCustomControl)
  private
    FAllowedAreas: TWorkbenchAreas;
    FClosable: Boolean;
    FDefaultArea: TWorkbenchArea;
    FDockPanel: TDockPanel;
    FIconName: string;
    FMovable: Boolean;
    FPanelId: string;
    FStacked: Boolean;
    FWorkbench: TWorkbench;

    FOnShownChanged: TWorkbenchShownEvent;
    /// <summary>허용 영역을 도크 패널의 허용 그룹으로 옮긴다.</summary>
    procedure ApplyAllowedAreas;
    /// <summary>등록된 판이면 막는다 — ID·기본 영역을 바꾸는 세터가 부른다.</summary>
    procedure CheckNotRegistered;
    /// <summary>디자이너 미리보기를 다시 그리게 한다.</summary>
    procedure DesignChanged;
    function  GetClosable: Boolean;
    function  GetMovable: Boolean;
    procedure HandleDockShownChanged(ASender: TDockPanel; AShown: Boolean);
    procedure SetAllowedAreas(AValue: TWorkbenchAreas);
    procedure SetClosable(AValue: Boolean);
    procedure SetDefaultArea(AValue: TWorkbenchArea);
    procedure SetIconName(const AValue: string);
    procedure SetMovable(AValue: Boolean);
    procedure SetPanelId(const AValue: string);
  protected
    procedure CMTextChanged(var AMessage: TMessage); message CM_TEXTCHANGED;
    /// <summary>보임 변화 통지. <see cref="OnShownChanged"/> 를 부른다.</summary>
    /// <param name="AShown">지금 실제로 보이면 True.</param>
    procedure DoShownChanged(AShown: Boolean); virtual;
    /// <summary>바탕을 칠한다 — 내용이 판을 다 덮지 않을 때 빈 자리가 검게 비치지 않게.</summary>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    /// <summary>판을 만든다. 허용 영역은 셋 다, 끌기·닫기는 켜져 있다.</summary>
    /// <param name="AOwner">수명 소유자. <c>.dfm</c> 에서는 폼이다.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>스트리밍의 부모 — 등록됐으면 도크 패널이 아니라 워크벤치다.</summary>
    /// <returns>워크벤치. 아직 등록 전이면 <c>Parent</c>.</returns>
    function  GetParentComponent: TComponent; override;

    /// <summary>이 판을 담은 도크 패널. 캡션·닫기·끌기는 이쪽이 맡는다. 디자인 중에는 <c>nil</c> 이다.</summary>
    property DockPanel: TDockPanel read FDockPanel;
    /// <summary>이 판을 등록한 워크벤치. 등록 전이면 <c>nil</c>.</summary>
    property Workbench: TWorkbench read FWorkbench;
  published
    /// <summary>
    ///   이 판이 붙을 수 있는 영역. 기본은 셋 다다. 끌어 옮길 때 허용되지 않은 영역에는
    ///   안내가 뜨지 않고, 저장본이 허용되지 않은 영역에 두었으면 불러올 때 기본 영역으로 되돌린다.
    /// </summary>
    /// <remarks>
    ///   넓어야 제 모양이 나는 판(찾기 결과 등)은 <c>[waBottom]</c>, 좁고 긴 판은
    ///   <c>[waLeft, waRight]</c> 로 둔다. <see cref="DefaultArea"/> 는 늘 포함된다 — 빼려 해도
    ///   되돌려 넣는다(기본 배치가 갈 곳이 없어지므로). 띄우기는 이 값과 무관하다.
    /// </remarks>
    property AllowedAreas: TWorkbenchAreas read FAllowedAreas write SetAllowedAreas
      default [waLeft, waRight, waBottom];
    /// <summary>판 제목. 바꾸면 도크 패널의 캡션도 함께 바뀐다.</summary>
    property Caption;
    /// <summary>캡션의 닫기 단추를 보일지(기본 True). 메뉴·명령(<c>view.panel.&lt;ID&gt;</c>)으로는 False 여도 닫힌다.</summary>
    property Closable: Boolean read GetClosable write SetClosable default True;
    /// <summary>처음(기본 배치) 놓이는 영역. 앱 갱신으로 새로 생긴 판도 이 영역에 붙는다.</summary>
    /// <remarks>주의: 등록 뒤에는 바꿀 수 없다(클래스 설명 참조).</remarks>
    property DefaultArea: TWorkbenchArea read FDefaultArea write SetDefaultArea default waLeft;
    /// <summary>높이 — 도크가 정하므로 <c>.dfm</c> 에 싣지 않는다.</summary>
    property Height stored False;
    /// <summary>판을 나타내는 아이콘의 SVG 레지스트리 이름. 메뉴의 체크 항목에는 쓰지 않는다.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>왼쪽 — 도크가 정하므로 <c>.dfm</c> 에 싣지 않는다.</summary>
    property Left stored False;
    /// <summary>
    ///   False 면 끌어 떼기·띄우기·핀·다른 영역으로 옮기기를 막는다. 닫기·크기 조절은 된다.
    /// </summary>
    property Movable: Boolean read GetMovable write SetMovable default True;
    /// <summary>판 ID. 저장본·명령 이름(<c>view.panel.&lt;ID&gt;</c>)의 열쇠다.</summary>
    /// <remarks>주의: 등록 뒤에는 바꿀 수 없다(클래스 설명 참조). 디자이너에서는 같은 워크벤치 안의 겹침을 그 자리에서 막는다.</remarks>
    property PanelId: string read FPanelId write SetPanelId;
    /// <summary>
    ///   True 면 기본 배치에서 같은 영역의 앞 판 <b>아래에 쌓는다</b> — 탭으로 합치지 않아 둘이 함께 보인다.
    ///   기본은 False(탭).
    /// </summary>
    /// <remarks>
    ///   예: 구조(위)·속성(아래). 기본 배치·저장본에 없던 판을 붙일 때만 쓴다 — 사람이 옮긴 배치는 저장본이 따른다.
    /// </remarks>
    property Stacked: Boolean read FStacked write FStacked default False;
    /// <summary>탭 순서 — 판은 도크 패널마다 하나뿐이라 뜻이 없어 <c>.dfm</c> 에 싣지 않는다.</summary>
    property TabOrder stored False;
    /// <summary>위 — 도크가 정하므로 <c>.dfm</c> 에 싣지 않는다.</summary>
    property Top stored False;
    /// <summary>폭 — 도크가 정하므로 <c>.dfm</c> 에 싣지 않는다.</summary>
    property Width stored False;
    /// <summary>판이 실제로 화면에 보이기 시작하거나 가려질 때(탭 전환·영역 감춤·닫기 포함).</summary>
    property OnShownChanged: TWorkbenchShownEvent read FOnShownChanged write FOnShownChanged;

  public
    function AutomationKind: TAutomationKind; override;
  end;

  /// <summary>
  ///   공용 앱 셸의 판 자리 — 왼쪽·오른쪽·아래 도크 호스트와 가운데 문서 영역.
  /// </summary>
  /// <remarks>
  ///   판은 <see cref="AddPanel"/> 로 더하거나 <c>.dfm</c> 에 자식으로 놓고(<see cref="AdoptPanel"/>), 배치는
  ///   <see cref="LoadLayout"/>(저장본 → 없으면 기본) 또는 <see cref="ResetLayout"/> 이 정한다. 판 토글·모두 숨기기·잠금·되돌리기는 명령
  ///   (<c>view.panel.*</c>·<c>view.layout.*</c>)으로도 등록되며,
  ///   폼이 <c>TCustomForm</c> 이면 그 폼의 <c>Commands</c>, 아니면 전역 스코프에 들어간다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TWorkbench = class(TCustomControl)
  private type
    TWorkbenchAreaIds = array[TWorkbenchArea] of TArray<string>;
    TWorkbenchAreaRects = array[TWorkbenchArea] of TRect;
  private
    FCenter: TPanel;
    FCommandNames: TList<string>;
    FCommands: TCommandManager;
    /// <summary>디자이너 미리보기에서 영역마다 앞에 보이는 판. nil 이면 그 영역의 첫 판.</summary>
    FDesignActive: array[TWorkbenchArea] of TWorkbenchPanel;
    FDesignLayouting: Boolean;
    FDocumentArea: TPanel;
    /// <summary>「모든 패널 숨기기」 중인가 — 숨기기 전 영역 보임은 <see cref="FHiddenAreas"/> 에 있다.</summary>
    FHiddenAll: Boolean;
    FHiddenAreas: array[TWorkbenchArea] of Boolean;
    FHosts: array[TWorkbenchArea] of TDockHost;
    FLayoutChangePending: Boolean;
    FLayoutLocked: Boolean;
    FLayoutUpdateDepth: Integer;
    FPanels: TList<TWorkbenchPanel>;
    FSettingsSection: string;
    FTabPosition: TTabPosition;

    FOnLayoutChanged: TNotifyEvent;
    FOnLegacyLayout: TWorkbenchLegacyEvent;
    procedure AddCommand(const AName, ACaption: string; const AOnExecute: TProc;
      const AOnUpdate: TCommandUpdateProc);
    procedure AddCommandItem(AParent: TMenuItem; const AName: string);
    procedure ApplyGroups(const AGroups: TWorkbenchAreaIds);
    function  AreaOf(const AId: string; out AArea: TWorkbenchArea): Boolean;
    /// <summary>AddPanel·AdoptPanel 의 공통 뒷부분 — 도크 패널에 담아 매니저·명령에 등록한다.</summary>
    procedure AttachPanel(APanel: TWorkbenchPanel; ADockPanel: TDockPanel);
    /// <summary>배치 변경 통지를 모은다 — 짝인 EndLayoutUpdate 가 끝에 한 번만 낸다.</summary>
    procedure BeginLayoutUpdate;
    /// <summary>새 판 ID 를 검사한다 — 빈 ID·겹침·명령 이름 충돌. 무엇이든 만들기 전에 부른다.</summary>
    procedure CheckNewPanelId(const AId: string);
    procedure CMControlChange(var AMessage: TCMControlChange); message CM_CONTROLCHANGE;
    /// <summary>디자이너 미리보기에서 그 영역의 앞 판.</summary>
    function  DesignActivePanel(AArea: TWorkbenchArea): TWorkbenchPanel;
    /// <summary>디자이너 미리보기의 영역 사각형과 가운데 문서 사각형. 판이 없는 영역은 폭 0 이다.</summary>
    function  DesignAreaRects(out ADocument: TRect): TWorkbenchAreaRects;
    /// <summary>판 하나가 디자이너에서 바뀌었다(ID·영역·제목) — 미리보기를 다시 짓는다.</summary>
    procedure DesignPanelChanged;
    /// <summary>영역 사각형 안의 탭 줄.</summary>
    function  DesignTabStrip(const AArea: TRect): TRect;
    /// <summary>판의 탭 사각형. 미리보기에 없으면 빈 사각형.</summary>
    function  DesignTabRect(APanel: TWorkbenchPanel): TRect;
    /// <summary>판을 기준 판 곁에 기본 방식으로 붙인다 — 탭(가운데), <c>Stacked</c> 면 아래.</summary>
    procedure DockByDefault(AManager: TDockManager; const AAnchor, AId: string);
    procedure DockUnknownPanels(const AKnown: TArray<string>);
    procedure EndLayoutUpdate;
    procedure EnforceAllowedAreas;
    procedure EnsureCommands;
    procedure FallBackToDefault(const AReason: string);
    function  GetAreaExtent(AArea: TWorkbenchArea): Integer;
    function  GetAreaVisible(AArea: TWorkbenchArea): Boolean;
    function  GetManagers: TArray<TDockManager>;
    function  GetPanel(AIndex: Integer): TWorkbenchPanel;
    function  GetPanelCount: Integer;
    procedure HandleManagerLayoutChanged(ASender: TDockManager);
    /// <summary>디자이너 미리보기 — 문서 영역과 판을 영역 사각형에 놓는다. 앞 판이 아닌 판은 화면 밖으로 뺀다.</summary>
    procedure LayoutDesignPreview;
    /// <summary>판 ID 를 위한 도크 패널을 그 영역 호스트에 만든다(아직 등록하지 않는다).</summary>
    function  NewDockPanel(const AId, ACaption: string; AArea: TWorkbenchArea): TDockPanel;
    procedure NotifyLayoutChanged;
    /// <summary>디자이너 미리보기의 탭 줄을 그린다.</summary>
    procedure PaintDesignPreview;
    /// <summary>디자이너에서 자식으로 들어온 판을 목록에 올린다 — 도크·명령은 건드리지 않는다.</summary>
    procedure RegisterDesignPanel(APanel: TWorkbenchPanel);
    procedure RegisterPanelCommand(const AId, ACaption: string);
    /// <summary>LoadLayout 의 본체 — 통지 모으기 안에서 돈다.</summary>
    procedure RestoreLayout;
    procedure SetAreaExtent(AArea: TWorkbenchArea; AValue: Integer);
    procedure SetAreaVisible(AArea: TWorkbenchArea; AValue: Boolean);
    procedure SetHiddenAll(AValue: Boolean);
    procedure SetLayoutLocked(AValue: Boolean);
    procedure SetTabPosition(AValue: TTabPosition);
    function  GetAutoHideStrips(AArea: TWorkbenchArea): Boolean;
    procedure SetAutoHideStrips(AArea: TWorkbenchArea; AValue: Boolean);
    procedure SetupHost(AHost: TDockHost; AEdge: TDockEdge; AArea: TWorkbenchArea);
    /// <summary>판을 목록에서 뺀다 — 판이 풀리거나(통지) 디자이너에서 다른 부모로 옮겨질 때.</summary>
    procedure UnregisterPanel(APanel: TWorkbenchPanel);
  protected
    /// <summary>디자이너에서는 정렬 뒤 미리보기를 다시 놓는다.</summary>
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    /// <summary>디자이너에서 탭을 끌어 다른 탭 위에 놓으면 그 자리(그 영역)로 옮긴다.</summary>
    procedure DesignMoveItem(AItem, ATarget: TPersistent); override;
    /// <summary>디자이너에서 탭을 누르면 그 판을 앞에 낸다.</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    /// <summary>디자이너에서 그 점의 탭이 가리키는 판.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>디자이너에서 판 탭의 사각형.</summary>
    function  DesignItemRect(AItem: TPersistent): TRect; override;
    /// <summary>배치가 바뀌었음을 알린다. <see cref="OnLayoutChanged"/> 를 부른다.</summary>
    procedure DoLayoutChanged; virtual;
    /// <summary>저장본이 없을 때 한 번 불린다. <see cref="OnLegacyLayout"/> 를 부른다.</summary>
    procedure DoLegacyLayout; virtual;
    /// <summary>
    ///   <c>.dfm</c> 에서 자식으로 읽힌 판을 거둔다 — 실행 중이면 <see cref="AdoptPanel"/> 뒤 기본 배치(통지 없이),
    ///   디자이너면 목록에만 올리고 미리보기를 놓는다.
    /// </summary>
    procedure Loaded; override;
    /// <summary>폼이 소유한 판이 먼저 풀리면 목록과 도크 패널의 <c>Content</c> 에서 뺀다.</summary>
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>디자이너에서는 미리보기의 탭 줄을 그린다. 실행 중에는 상속 그대로다.</summary>
    procedure Paint; override;
  public
    /// <summary>호스트 셋과 가운데 문서 영역을 만든다. 판은 없다.</summary>
    /// <param name="AOwner">수명 소유자.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>등록한 명령을 전부 지운 뒤 해제한다.</summary>
    destructor Destroy; override;

    /// <summary>
    ///   판을 하나 더한다. 그 영역 호스트가 소유하는 도크 패널을 만들고, 그 안에 판을 넣어
    ///   매니저에 등록하고, <c>view.panel.&lt;ID&gt;</c> 명령을 등록한다.
    /// </summary>
    /// <remarks>
    ///   배치는 하지 않는다 — <see cref="LoadLayout"/> 이나 <see cref="ResetLayout"/> 이 정한다.
    ///   처음 부를 때 영역·잠금·되돌리기 명령을 함께 등록하므로, 워크벤치에 <c>Parent</c> 가
    ///   걸린 뒤에 불러야 폼 명령 스코프에 들어간다.
    /// </remarks>
    /// <param name="AId">판 ID. 비어 있으면 안 되고 워크벤치 안에서 유일해야 한다.</param>
    /// <param name="ACaption">판 제목(도크 캡션·메뉴 항목).</param>
    /// <param name="AIcon">아이콘 이름. 비워도 된다.</param>
    /// <param name="AArea">기본 영역.</param>
    /// <returns>만든 판. 앱은 여기에 자기 화면을 얹는다.</returns>
    /// <exception cref="EWorkbenchError">ID 가 비었거나 이미 있을 때.</exception>
    function  AddPanel(const AId, ACaption, AIcon: string; AArea: TWorkbenchArea): TWorkbenchPanel;
    /// <summary>
    ///   이미 만들어진 판을 등록한다 — <see cref="AddPanel"/> 과 같은 길(도크 패널·매니저·<c>view.panel.&lt;ID&gt;</c> 명령)을 탄다.
    ///   <c>.dfm</c> 에서 읽힌 판은 <see cref="Loaded"/> 가 이것으로 거둔다.
    /// </summary>
    /// <remarks>
    ///   판의 <c>PanelId</c>·<c>DefaultArea</c>·<c>Caption</c>·<c>IconName</c>·<c>AllowedAreas</c>·<c>Movable</c>·
    ///   <c>Closable</c> 을 그대로 쓴다. 판의 <c>Parent</c> 는 도크 패널로 바뀌고 <c>Owner</c> 는 그대로다.
    ///   배치는 하지 않는다(<see cref="AddPanel"/> 과 같다). 디자이너에서는 목록에만 올린다.
    /// </remarks>
    /// <param name="APanel">등록할 판. nil 이면 아무 일도 하지 않는다.</param>
    /// <exception cref="EWorkbenchError">ID 가 비었거나 이미 있을 때, 판이 이미 등록됐을 때.</exception>
    procedure AdoptPanel(APanel: TWorkbenchPanel);
    /// <summary>판을 등록 차례로 낸다 — 실행 중의 판은 도크 패널 안에 있어 <c>Controls</c> 로는 잡히지 않는다.</summary>
    /// <param name="Proc">자식마다 부를 손.</param>
    /// <param name="Root">스트리밍의 뿌리. 그것이 소유한 판·자식만 낸다.</param>
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
    /// <summary>
    ///   [검증용] 판이 지금 들어 있는 영역.
    /// </summary>
    /// <param name="AId">판 ID.</param>
    /// <returns>판을 데리고 있는 호스트의 영역.</returns>
    /// <exception cref="EWorkbenchError">그런 판이 없을 때.</exception>
    function  AreaOfForTest(const AId: string): TWorkbenchArea;
    /// <summary>
    ///   메뉴에 「패널」 항목들을 채운다 — 판마다(등록 순서, 체크) · 구분선 · 모든 패널 숨기기(체크) ·
    ///   구분선 · 잠금(체크) · 되돌리기.
    /// </summary>
    /// <remarks>
    ///   각 항목은 명령에 묶인다(캡션·체크는 명령을 따른다). 판을 더한 뒤에 부른다 —
    ///   나중에 더한 판은 메뉴를 다시 지어야 나타난다.
    ///   주의: <b>영역(왼쪽·오른쪽·아래) 항목은 없다</b>. 판은 끌어서 영역 사이를 오가므로
    ///   영역을 따로 켜고 끄면 「판은 켜져 있는데 영역이 꺼져 안 보임」 같은 두 축의 어긋남만 생긴다. 판만 고르고,
    ///   빈 영역은 호스트가 스스로 접는다(<c>CollapseWhenEmpty</c>). 판의 체크는 <b>화면에 보이는가</b>다.
    /// </remarks>
    /// <param name="AParent">항목을 붙일 메뉴. nil 이면 아무 일도 하지 않는다.</param>
    procedure BuildPanelMenu(AParent: TMenuItem);
    /// <summary>판을 ID 로 찾는다(대소문자 무시).</summary>
    /// <param name="AId">판 ID.</param>
    /// <returns>판. 없으면 nil.</returns>
    function  FindPanel(const AId: string): TWorkbenchPanel;
    /// <summary>판을 닫는다(도크에서 뺀다). 다시 열면 마지막 자리로 돌아간다.</summary>
    /// <param name="AId">판 ID. 없으면 아무 일도 하지 않는다.</param>
    procedure HidePanel(const AId: string);
    /// <summary>
    ///   판을 <b>뺀다</b> — 도크 매니저의 모든 자리·복귀 기억에서 걷고, <c>view.panel.&lt;ID&gt;</c> 명령을 지우고, 판과
    ///   도크 패널을 푼다. 확장이 더한 판을 되돌릴 때 쓴다.
    /// </summary>
    /// <remarks>
    ///   저장해 둔 배치에 그 ID 가 남아 있어도 되읽기는 깨지지 않는다 — 없는 판은 건너뛴다. 같은 ID 로 다시
    ///   <see cref="AddPanel"/> 할 수 있다.
    /// </remarks>
    /// <param name="AId">판 ID.</param>
    /// <returns>판이 있었으면 True.</returns>
    function  RemovePanel(const AId: string): Boolean;
    /// <summary>[검증용] 판을 담은 영역 호스트.</summary>
    /// <param name="AArea">영역.</param>
    /// <returns>그 영역의 도크 호스트.</returns>
    function  HostForTest(AArea: TWorkbenchArea): TDockHost;
    /// <summary>[검증용] 판이 닫혀 있지 않은지(도킹·띄움·자동 숨김 중 하나).</summary>
    /// <param name="AId">판 ID.</param>
    /// <returns>어딘가에 자리가 있으면 True.</returns>
    function  IsPanelOpenForTest(const AId: string): Boolean;
    /// <summary>판이 지금 실제로 화면에 보이는지(활성 탭이고 조상이 모두 보임).</summary>
    /// <param name="AId">판 ID.</param>
    /// <returns>보이면 True. 없는 ID 면 False.</returns>
    function  IsPanelShown(const AId: string): Boolean;
    /// <summary>
    ///   저장된 배치를 되돌린다. 저장본이 없으면 기본 배치 후 <see cref="OnLegacyLayout"/> 을
    ///   한 번 부르고 곧바로 저장한다.
    /// </summary>
    /// <remarks>
    ///   기본 배치를 바닥으로 깐 뒤 저장본을 얹는다. 저장본에 없는 판(앱 갱신으로 새로 생긴 판)은
    ///   기본 영역의 첫 판 옆 탭으로 붙인다. 그 뒤 영역 보임·폭·잠금을 적용한다.
    ///   저장 값이 깨졌으면 오류 창 없이 경고 로그를 남기고 기본 배치로 연다.
    ///   <see cref="SettingsSection"/> 이 비어 있으면 저장본이 없는 것과 같다. 디자이너에서는 아무 일도 하지 않는다.
    /// </remarks>
    procedure LoadLayout;
    /// <summary>
    ///   [검증용] 판을 다른 영역으로 옮긴다 — 영역마다 지금 판들을 탭 하나로 다시 묶는다.
    /// </summary>
    /// <param name="AId">옮길 판 ID.</param>
    /// <param name="AArea">옮겨 갈 영역. 그 영역 탭 줄의 끝에 붙는다.</param>
    procedure MovePanelForTest(const AId: string; AArea: TWorkbenchArea);
    /// <summary>
    ///   모든 판의 실제 보임을 다시 잰다. 바뀐 판에는 <see cref="TWorkbenchPanel.OnShownChanged"/> 가 간다.
    /// </summary>
    /// <remarks>
    ///   폼이 처음 보인 뒤·다시 보인 뒤 불러야 판의 실제 보임이 맞는다. VCL 은 보임을 자식부터
    ///   알리고 폼 자신의 보임은 그 뒤에 서므로, 그 사이에 잰 판은 「안 보임」으로 남는다.
    ///   <c>TMainForm</c> 은 스스로 부른다. 다른 폼에 워크벤치를 직접 놓았으면 그 폼의
    ///   <c>CM_SHOWINGCHANGED</c>(<c>inherited</c> 뒤)나 <c>DoShow</c> 뒤에서 부른다.
    /// </remarks>
    procedure RecheckShown;
    /// <summary>
    ///   기본 배치로 되돌린다 — 모든 판을 기본 영역으로 거두고(띄움·자동 숨김 해제), 영역마다
    ///   등록 순서대로 탭 하나에 묶어 첫 판을 활성으로 둔다. 왼쪽·오른쪽은 보이고 아래는 감추며,
    ///   폭은 240·280·200(논리값)이다.
    /// </summary>
    /// <remarks>잠금은 건드리지 않는다. 디자이너에서는 아무 일도 하지 않는다.</remarks>
    procedure ResetLayout;
    /// <summary>
    ///   지금 배치를 설정(<see cref="SettingsSection"/> · <c>workbench</c>)에 JSON 으로 넣는다.
    /// </summary>
    /// <remarks>
    ///   <see cref="SettingsSection"/> 이 비어 있으면 아무것도 하지 않는다. 설정 파일에 쓰는
    ///   시점은 앱의 설정 저장을 따른다.
    /// </remarks>
    procedure SaveLayout;
    /// <summary>
    ///   영역의 자동숨김 판을 가장자리 세로 탭 띠로 보일지(기본 True). 셸의 아이콘 줄이 붙은 영역은 줄이 끈다 —
    ///   같은 판이 아이콘과 탭으로 두 번 보이지 않게.
    /// </summary>
    property AutoHideStrips[AArea: TWorkbenchArea]: Boolean read GetAutoHideStrips write SetAutoHideStrips;
    /// <summary>
    ///   판을 보인다 — 그 영역이 감춰져 있으면 영역을 보이고, 판의 상태(도킹·자동 숨김·띄움·닫힘)를
    ///   지키며 앞으로 낸다.
    /// </summary>
    /// <param name="AId">판 ID. 없으면 아무 일도 하지 않는다.</param>
    procedure ShowPanel(const AId: string);
    /// <summary>판이 보이면 닫고, 아니면 보인다.</summary>
    /// <param name="AId">판 ID.</param>
    procedure TogglePanel(const AId: string);

    /// <summary>영역의 펼친 폭(좌·우) 또는 높이(아래), 96dpi 논리값.</summary>
    /// <remarks>영역이 비어 접혀 있어도 다음에 펼칠 크기를 읽고 쓴다.</remarks>
    property AreaExtent[AArea: TWorkbenchArea]: Integer read GetAreaExtent write SetAreaExtent;
    /// <summary>영역(호스트)의 보임. 트리는 건드리지 않고, 띄운 판은 영향받지 않는다.</summary>
    /// <remarks>메뉴에는 내지 않는다(<see cref="BuildPanelMenu"/>) — 앱이 「찾기 판 접기」처럼 영역째 다룰 때 쓴다.</remarks>
    property AreaVisible[AArea: TWorkbenchArea]: Boolean read GetAreaVisible write SetAreaVisible;
    /// <summary>
    ///   「모든 패널 숨기기」 — True 면 세 영역을 감추고, False 면 감추기 전 보임으로 되돌린다. 띄운 판은 그대로다.
    /// </summary>
    /// <remarks>숨긴 동안 판 하나를 보이면(<see cref="ShowPanel"/>) 먼저 배치를 되돌린다. 저장본에는 감추기 전 보임이 남는다.</remarks>
    property HiddenAll: Boolean read FHiddenAll write SetHiddenAll;
    /// <summary>가운데 문서 영역. 앱은 편집기·문서 탭을 여기에 얹는다.</summary>
    property DocumentArea: TPanel read FDocumentArea;
    /// <summary>등록된 판 수.</summary>
    property PanelCount: Integer read GetPanelCount;
    /// <summary>등록된 판(등록 순서).</summary>
    property Panels[AIndex: Integer]: TWorkbenchPanel read GetPanel;
  published
    /// <summary>
    ///   레이아웃 잠금. 세 호스트 모두에 내려 끌어 떼기·핀·다른 영역 이동을 막는다.
    ///   닫기·크기 조절·같은 탭 줄 안의 순서 바꾸기는 된다.
    /// </summary>
    property LayoutLocked: Boolean read FLayoutLocked write SetLayoutLocked default False;
    /// <summary>배치를 저장할 설정 절 이름. 비우면 저장하지 않는다.</summary>
    property SettingsSection: string read FSettingsSection write FSettingsSection;
    /// <summary>
    ///   탭으로 묶인 판들의 탭 줄 자리(세 호스트 공통). 기본 아래 — 위에는 활성 판의 머리줄(제목·핀·✕)이 선다
    ///   (Visual Studio 도구 창 묶음과 같다).
    /// </summary>
    property TabPosition: TTabPosition read FTabPosition write SetTabPosition default tpBottom;
    /// <summary>배치(판 자리·영역 보임·폭·잠금)가 바뀔 때. 앱은 여기서 저장 시점을 잡는다.</summary>
    property OnLayoutChanged: TNotifyEvent read FOnLayoutChanged write FOnLayoutChanged;
    /// <summary>저장본이 없을 때 <see cref="LoadLayout"/> 이 한 번 부른다 — 옛 설정을 옮겨 올 자리.</summary>
    property OnLegacyLayout: TWorkbenchLegacyEvent read FOnLegacyLayout write FOnLegacyLayout;

  public
    function AutomationKind: TAutomationKind; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  Vcl.WinForms,
  Vcl.Graphics,
  System.Json,
  System.JsonHelpers,
  System.Lang,
  System.Log,
  System.Settings,
  Vcl.Forms,
  Vcl.Themes,
  Vcl.Dock.Types,
  Vcl.Dock.Layout;
{$ENDREGION}

const
  WB_LAYOUT_VERSION = 1;
  WB_LOG_TAG = 'Workbench';

  AREA_NAMES: array[TWorkbenchArea] of string = (
    'left',
    'right',
    'bottom'
  );

  // 96dpi 논리값 — R7
  AREA_DEFAULT_EXTENTS: array[TWorkbenchArea] of Integer = (
    WB_DEFAULT_LEFT,
    WB_DEFAULT_RIGHT,
    WB_DEFAULT_BOTTOM
  );

  AREA_DEFAULT_VISIBLE: array[TWorkbenchArea] of Boolean = (
    True,
    True,
    False
  );

  // 디자이너 미리보기의 탭 줄 높이 — 96dpi 논리값
  DESIGN_TAB_HEIGHT = 24;
  // 앞 판이 아닌 판을 내보낼 자리 — 크기는 그대로 두어 자식의 앵커가 흔들리지 않게 한다.
  DESIGN_PARK = -30000;

  ALL_AREAS = [Low(TWorkbenchArea)..High(TWorkbenchArea)];

// 판 ID 는 'md.explorer' 처럼 점을 품는다 — 컴포넌트 이름(UIA AutomationId)이 될 수 있게 고른다.
function ComponentSafeName(const AId: string): string;
begin
  var LBuilder := TStringBuilder.Create(Length(AId));
  try
    for var LChar in AId do
    begin
      if CharInSet(LChar, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      begin
        LBuilder.Append(LChar);
      end
      else
      begin
        LBuilder.Append('_');
      end;
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

// 'a.b' 와 'a_b' 는 같은 이름으로 정리된다 — 겹치면 번호를 붙인다(EComponentError 로 새지 않게).
function UniqueChildName(AOwner: TComponent; const ABase: string): string;
begin
  Result := ABase;
  var LSerial := 2;
  while Assigned(AOwner.FindComponent(Result)) do
  begin
    Result := ABase + '_' + IntToStr(LSerial);
    Inc(LSerial);
  end;
end;

{$REGION 'TWorkbenchAreaHelper'}

function TWorkbenchAreaHelper.ToString: string;
begin
  Result := AREA_NAMES[Self];
end;

{$ENDREGION}

{$REGION 'TWorkbenchPanel'}

constructor TWorkbenchPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  // 디자이너에서 판 위에 컨트롤을 놓을 수 있어야 한다.
  ControlStyle := ControlStyle + [csAcceptsControls];
  FAllowedAreas := ALL_AREAS;
  FClosable := True;
  FMovable := True;
end;

procedure TWorkbenchPanel.ApplyAllowedAreas;
begin
  if not Assigned(FDockPanel) then
  begin
    Exit;
  end;

  // 셋 다면 제한을 두지 않는다 — 워크벤치 밖 도크(이름 없는 그룹)로도 갈 수 있게.
  if FAllowedAreas = ALL_AREAS then
  begin
    FDockPanel.AllowedGroups := '';
    Exit;
  end;

  var LGroups := '';
  for var LArea in FAllowedAreas do
  begin
    if LGroups <> '' then
    begin
      LGroups := LGroups + ',';
    end;

    LGroups := LGroups + LArea.ToString;
  end;

  FDockPanel.AllowedGroups := LGroups;
end;

procedure TWorkbenchPanel.CheckNotRegistered;
begin
  if Assigned(FDockPanel) then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchPanelRegistered, [FPanelId]));
  end;
end;

procedure TWorkbenchPanel.CMTextChanged(var AMessage: TMessage);
begin
  inherited;

  if Assigned(FDockPanel) then
  begin
    FDockPanel.Title := Caption;
  end;

  DesignChanged;
end;

procedure TWorkbenchPanel.DesignChanged;
begin
  if Assigned(FWorkbench) and not Assigned(FDockPanel) then
  begin
    FWorkbench.DesignPanelChanged;
  end;
end;

procedure TWorkbenchPanel.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.Clear(Theme('bg'));
end;

procedure TWorkbenchPanel.DoShownChanged(AShown: Boolean);
begin
  if Assigned(FOnShownChanged) then
  begin
    FOnShownChanged(Self, AShown);
  end;
end;

function TWorkbenchPanel.GetClosable: Boolean;
begin
  if Assigned(FDockPanel) then
  begin
    Exit(FDockPanel.ShowCloseButton);
  end;

  Result := FClosable;
end;

function TWorkbenchPanel.GetMovable: Boolean;
begin
  if Assigned(FDockPanel) then
  begin
    Exit(FDockPanel.Movable);
  end;

  Result := FMovable;
end;

function TWorkbenchPanel.GetParentComponent: TComponent;
begin
  if Assigned(FWorkbench) then
  begin
    Exit(FWorkbench);
  end;

  Result := inherited GetParentComponent;
end;

procedure TWorkbenchPanel.HandleDockShownChanged(ASender: TDockPanel; AShown: Boolean);
begin
  DoShownChanged(AShown);
end;

procedure TWorkbenchPanel.SetAllowedAreas(AValue: TWorkbenchAreas);
begin
  // 주의: 읽는 중에는 합치지 않는다 — DefaultArea 가 아직 안 읽혔을 수 있어, 여기서 합치면 다시 쓸 때 값이 달라진다.
  //   기본 영역 합치기는 등록(AttachPanel)이 한다.
  if csLoading in ComponentState then
  begin
    FAllowedAreas := AValue;
    Exit;
  end;

  FAllowedAreas := AValue + [FDefaultArea];
  ApplyAllowedAreas;
end;

procedure TWorkbenchPanel.SetClosable(AValue: Boolean);
begin
  FClosable := AValue;
  if Assigned(FDockPanel) then
  begin
    FDockPanel.ShowCloseButton := AValue;
  end;
end;

procedure TWorkbenchPanel.SetDefaultArea(AValue: TWorkbenchArea);
begin
  if FDefaultArea = AValue then
  begin
    Exit;
  end;

  CheckNotRegistered;
  FDefaultArea := AValue;
  if not (csLoading in ComponentState) then
  begin
    FAllowedAreas := FAllowedAreas + [AValue];

    // 디자이너에서 영역을 옮긴 판은 그 영역의 앞에 낸다 — 옮기자마자 안 보이면 옮겨졌는지 알 수 없다.
    if Assigned(FWorkbench) then
    begin
      FWorkbench.FDesignActive[AValue] := Self;
    end;
  end;

  DesignChanged;
end;

procedure TWorkbenchPanel.SetIconName(const AValue: string);
begin
  FIconName := AValue;
  if Assigned(FDockPanel) then
  begin
    FDockPanel.IconName := AValue;
  end;
end;

procedure TWorkbenchPanel.SetMovable(AValue: Boolean);
begin
  FMovable := AValue;
  if Assigned(FDockPanel) then
  begin
    FDockPanel.Movable := AValue;
  end;
end;

procedure TWorkbenchPanel.SetPanelId(const AValue: string);
begin
  if FPanelId = AValue then
  begin
    Exit;
  end;

  CheckNotRegistered;

  // 디자이너에서 겹침을 그 자리에서 막는다 — 실행할 때 AdoptPanel 에서 터지면 원인 자리가 멀다.
  //   읽는 중(붙여넣기 포함)에는 막지 않는다 — 막으면 붙여넣기가 반쯤 된 채 끊긴다.
  if Assigned(FWorkbench) and (AValue <> '') and not (csLoading in ComponentState) then
  begin
    var LOther := FWorkbench.FindPanel(AValue);
    if Assigned(LOther) and (LOther <> Self) then
    begin
      raise EWorkbenchError.Create(SRes(@SWorkbenchPanelIdDuplicate, [AValue]));
    end;
  end;

  FPanelId := AValue;
  DesignChanged;
end;

{$ENDREGION}

{$REGION 'TWorkbench'}

constructor TWorkbench.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPanels := TList<TWorkbenchPanel>.Create;
  FCommandNames := TList<string>.Create;
  FTabPosition := tpBottom;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 640;
  Height := 400;

  // 주의: 좌·우 호스트를 가운데 기둥보다 먼저 만든다 — alClient 가 남은 자리를 차지해야 한다.
  FHosts[waLeft] := AddControl<TDockHost>('hostLeft', '', alLeft);
  SetupHost(FHosts[waLeft], deLeft, waLeft);
  FHosts[waRight] := AddControl<TDockHost>('hostRight', '', alRight);
  SetupHost(FHosts[waRight], deRight, waRight);

  FCenter := AddControl<TPanel>('pnlCenter', '', alClient);
  FHosts[waBottom] := FCenter.AddControl<TDockHost>('hostBottom', '', alBottom);
  SetupHost(FHosts[waBottom], deBottom, waBottom);
  FDocumentArea := FCenter.AddControl<TPanel>('pnlDocument', '', alClient);

  // 디자이너에서는 미리보기가 판 사이의 남은 자리에 가운데 기둥을 놓는다(LayoutDesignPreview).
  if csDesigning in ComponentState then
  begin
    FCenter.Align := alNone;
  end;
end;

destructor TWorkbench.Destroy;
begin
  // 주의: 명령의 클로저가 Self 를 잡고 있다 — 남겨 두면 메뉴·단축키가 해제된 워크벤치를 부른다.
  //   폼의 명령 매니저는 폼 소멸자 끝에서 풀리므로 대개 살아 있지만, 전역 스코프·남의 폼일 수 있어 묻는다.
  if Assigned(FCommands) and TCommandManager.IsAlive(FCommands) then
  begin
    for var LName in FCommandNames do
    begin
      FCommands.Remove(LName);
    end;
  end;

  FCommands := nil;
  FreeAndNil(FCommandNames);
  inherited;
  FreeAndNil(FPanels);
end;

procedure TWorkbench.AddCommand(const AName, ACaption: string; const AOnExecute: TProc;
  const AOnUpdate: TCommandUpdateProc);
begin
  var LCmd := FCommands.Add(AName, '', '', AOnExecute, False);
  LCmd.Caption := ACaption;
  LCmd.OnUpdate := AOnUpdate;
  FCommandNames.Add(AName);
end;

procedure TWorkbench.AddCommandItem(AParent: TMenuItem; const AName: string);
var
  LManager: TCommandManager;
begin
  var LCmd := FCommands.Get(AName);
  if not Assigned(LCmd) then
  begin
    Exit;
  end;

  // 주의: Command 만 묶으면 눌러도 아무 일이 없다 — TMenuItem.DoClick 은 OnClick·AddItem 의 람다만 본다.
  //   클로저는 워크벤치가 아니라 매니저와 이름을 잡는다 — 워크벤치가 먼저 사라져도 메뉴가 안전하다.
  LManager := FCommands;
  var LItem := AParent.AddItem(LCmd.Caption,
    procedure(ASender: TObject)
    begin
      if TCommandManager.IsAlive(LManager) then
      begin
        LManager.Execute(AName);
      end;
    end);
  LItem.Command := LCmd;
end;

function TWorkbench.AddPanel(const AId, ACaption, AIcon: string;
  AArea: TWorkbenchArea): TWorkbenchPanel;
begin
  CheckNewPanelId(AId);

  var LDockPanel := NewDockPanel(AId, ACaption, AArea);
  try
    // 도크 패널마다 새 Owner 라 이름이 겹치지 않는다.
    Result := LDockPanel.AddControl<TWorkbenchPanel>('wbp_' + ComponentSafeName(AId), '', alNone);
  except
    LDockPanel.Free;
    raise;
  end;

  Result.FDefaultArea := AArea;
  Result.FIconName := AIcon;
  Result.FPanelId := AId;
  Result.Caption := ACaption;

  AttachPanel(Result, LDockPanel);
end;

procedure TWorkbench.AdoptPanel(APanel: TWorkbenchPanel);
begin
  if not Assigned(APanel) then
  begin
    Exit;
  end;

  if csDesigning in ComponentState then
  begin
    RegisterDesignPanel(APanel);
    Exit;
  end;

  if Assigned(APanel.FDockPanel) then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchPanelRegistered, [APanel.PanelId]));
  end;

  CheckNewPanelId(APanel.PanelId);
  AttachPanel(APanel, NewDockPanel(APanel.PanelId, APanel.Caption, APanel.DefaultArea));
end;

procedure TWorkbench.AlignControls(AControl: TControl; var ARect: TRect);
begin
  inherited;

  // 주의: 생성자의 크기 대입도 여기를 지난다 — 우리 폼 디자이너에서는 그때 이미 디자인 중이라, 자리들이 서기 전이면 건너뛴다.
  if Assigned(FDocumentArea) and (ComponentState * [csDesigning, csLoading, csDestroying] = [csDesigning]) then
  begin
    LayoutDesignPreview;
  end;
end;

procedure TWorkbench.ApplyGroups(const AGroups: TWorkbenchAreaIds);
begin
  // ① 판마다 소속을 맞추고 지금 자리(트리·띄운 창·자동 숨김)에서 거둔다. 둘 다 프로그램 경로라
  //   잠금·Movable 과 무관하다 — 잠근 채로 되돌려도 띄운 창이 남지 않는다.
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    var LTarget := FHosts[LArea].Docking;
    for var LId in AGroups[LArea] do
    begin
      var LFrom: TWorkbenchArea;
      if not AreaOf(LId, LFrom) then
      begin
        Continue;
      end;

      if LFrom = LArea then
      begin
        LTarget.UndockPanel(LId);
      end
      else
      begin
        FHosts[LFrom].Docking.MovePanelTo(LId, LTarget);
      end;
    end;
  end;

  // ② 영역마다 첫 판을 놓고 나머지를 같은 탭 줄에 붙인 뒤 첫 판을 활성으로 둔다.
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    var LIds := AGroups[LArea];
    if Length(LIds) = 0 then
    begin
      Continue;
    end;

    var LManager := FHosts[LArea].Docking;
    LManager.AddFirstPanel(LIds[0]);
    for var I := 1 to High(LIds) do
    begin
      DockByDefault(LManager, LIds[0], LIds[I]);
    end;

    LManager.ShowPanel(LIds[0]);
  end;
end;

function TWorkbench.AreaOf(const AId: string; out AArea: TWorkbenchArea): Boolean;
begin
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    if Assigned(FHosts[LArea].Docking.FindPanel(AId)) then
    begin
      AArea := LArea;
      Exit(True);
    end;
  end;

  AArea := waLeft;
  Result := False;
end;

procedure TWorkbench.AttachPanel(APanel: TWorkbenchPanel; ADockPanel: TDockPanel);
begin
  APanel.FAllowedAreas := APanel.FAllowedAreas + [APanel.FDefaultArea];
  APanel.FWorkbench := Self;
  APanel.FDockPanel := ADockPanel;

  ADockPanel.Title := APanel.Caption;
  ADockPanel.IconName := APanel.FIconName;
  ADockPanel.Movable := APanel.FMovable;
  ADockPanel.ShowCloseButton := APanel.FClosable;
  APanel.ApplyAllowedAreas;

  ADockPanel.Content := APanel;
  ADockPanel.OnShownChanged := APanel.HandleDockShownChanged;
  FHosts[APanel.FDefaultArea].Docking.RegisterPanel(ADockPanel);
  FPanels.Add(APanel);

  // 주의: 폼이 소유한 판(.dfm·AdoptPanel)은 워크벤치보다 먼저 풀릴 수 있다 — 도크 패널은 Content 의 해제를
  //   통지받지 않으므로 우리가 받아 끊는다. 안 그러면 다음 배치가 해제된 판의 크기를 잡는다.
  if APanel.Owner <> ADockPanel then
  begin
    APanel.FreeNotification(Self);
  end;

  RegisterPanelCommand(APanel.FPanelId, APanel.Caption);
end;

function TWorkbench.AreaOfForTest(const AId: string): TWorkbenchArea;
begin
  if not AreaOf(AId, Result) then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchPanelIdUnknown, [AId]));
  end;
end;

procedure TWorkbench.BuildPanelMenu(AParent: TMenuItem);
begin
  if not Assigned(AParent) then
  begin
    Exit;
  end;

  EnsureCommands;

  for var LPanel in FPanels do
  begin
    AddCommandItem(AParent, WB_CMD_PANEL_PREFIX + LPanel.PanelId);
  end;

  AParent.AddSeparator;
  AddCommandItem(AParent, WB_CMD_HIDE_ALL);
  AParent.AddSeparator;
  AddCommandItem(AParent, WB_CMD_LAYOUT_LOCK);
  AddCommandItem(AParent, WB_CMD_LAYOUT_RESET);
end;

procedure TWorkbench.BeginLayoutUpdate;
begin
  Inc(FLayoutUpdateDepth);
end;

procedure TWorkbench.CheckNewPanelId(const AId: string);
begin
  if AId = '' then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchPanelIdEmpty));
  end;

  if Assigned(FindPanel(AId)) then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchPanelIdDuplicate, [AId]));
  end;

  EnsureCommands;

  // 무엇이든 만들기 전에 묻는다 — 판을 다 지은 뒤 명령에서 막히면 반쯤 된 판이 남는다.
  if Assigned(FCommands.Get(WB_CMD_PANEL_PREFIX + AId)) then
  begin
    raise EWorkbenchError.Create(SRes(@SWorkbenchCommandNameTaken, [WB_CMD_PANEL_PREFIX + AId]));
  end;
end;

procedure TWorkbench.CMControlChange(var AMessage: TCMControlChange);
begin
  inherited;

  // 읽는 중에 들어온 판은 Loaded 가 한꺼번에 거둔다. 여기는 디자이너의 붙여넣기·판 추가 verb·잘라내기 자리다.
  if not (csDesigning in ComponentState) or (csLoading in ComponentState) or
    not (AMessage.Control is TWorkbenchPanel) then
  begin
    Exit;
  end;

  var LPanel := TWorkbenchPanel(AMessage.Control);
  if AMessage.Inserting then
  begin
    RegisterDesignPanel(LPanel);
    // 새로 들어온 판을 앞에 낸다 — 붙이자마자 다른 판 뒤에 숨으면 붙었는지 알 수 없다.
    FDesignActive[LPanel.DefaultArea] := LPanel;
  end
  else
  begin
    LPanel.RemoveFreeNotification(Self);
    UnregisterPanel(LPanel);
  end;

  DesignPanelChanged;
end;

function TWorkbench.DesignActivePanel(AArea: TWorkbenchArea): TWorkbenchPanel;
begin
  var LActive := FDesignActive[AArea];
  if Assigned(LActive) and (LActive.DefaultArea = AArea) and FPanels.Contains(LActive) then
  begin
    Exit(LActive);
  end;

  for var LPanel in FPanels do
  begin
    if LPanel.DefaultArea = AArea then
    begin
      Exit(LPanel);
    end;
  end;

  Result := nil;
end;

function TWorkbench.DesignAreaRects(out ADocument: TRect): TWorkbenchAreaRects;
begin
  var LUsed: array[TWorkbenchArea] of Boolean;
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    LUsed[LArea] := False;
  end;

  for var LPanel in FPanels do
  begin
    LUsed[LPanel.DefaultArea] := True;
  end;

  var LW := ClientWidth;
  var LH := ClientHeight;
  var LLeft := 0;
  var LRight := 0;
  var LBottom := 0;
  // 작은 디자인 폼에서도 문서 영역이 남게 가장자리마다 한도를 둔다.
  if LUsed[waLeft] then
  begin
    LLeft := Min(Sc(AREA_DEFAULT_EXTENTS[waLeft]), LW div 3);
  end;

  if LUsed[waRight] then
  begin
    LRight := Min(Sc(AREA_DEFAULT_EXTENTS[waRight]), LW div 3);
  end;

  if LUsed[waBottom] then
  begin
    LBottom := Min(Sc(AREA_DEFAULT_EXTENTS[waBottom]), LH div 2);
  end;

  Result[waLeft] := Rect(0, 0, LLeft, LH);
  Result[waRight] := Rect(LW - LRight, 0, LW, LH);
  Result[waBottom] := Rect(LLeft, LH - LBottom, LW - LRight, LH);
  ADocument := Rect(LLeft, 0, LW - LRight, LH - LBottom);
end;

function TWorkbench.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;
  for var LPanel in FPanels do
  begin
    if DesignTabRect(LPanel).Contains(Point(AX, AY)) then
    begin
      Exit(LPanel);
    end;
  end;
end;

procedure TWorkbench.DesignItemClick(AItem: TPersistent);
begin
  if not (AItem is TWorkbenchPanel) then
  begin
    Exit;
  end;

  var LPanel := TWorkbenchPanel(AItem);
  FDesignActive[LPanel.DefaultArea] := LPanel;
  DesignPanelChanged;
end;

function TWorkbench.DesignItemRect(AItem: TPersistent): TRect;
begin
  if AItem is TWorkbenchPanel then
  begin
    Exit(DesignTabRect(TWorkbenchPanel(AItem)));
  end;

  Result := TRect.Empty;
end;

procedure TWorkbench.DesignMoveItem(AItem, ATarget: TPersistent);
begin
  if not (AItem is TWorkbenchPanel) or not (ATarget is TWorkbenchPanel) or (AItem = ATarget) then
  begin
    Exit;
  end;

  var LFrom := TWorkbenchPanel(AItem);
  var LTo := TWorkbenchPanel(ATarget);
  // 다른 영역의 탭 위에 놓으면 그 영역으로 옮긴다 — 기본 영역을 고르는 가장 손쉬운 길이다.
  LFrom.DefaultArea := LTo.DefaultArea;
  FPanels.Move(FPanels.IndexOf(LFrom), FPanels.IndexOf(LTo));
  FDesignActive[LFrom.DefaultArea] := LFrom;

  DesignPanelChanged;
  DesignModified(Self);
  DesignSelect(Self, LFrom);
end;

procedure TWorkbench.DesignPanelChanged;
begin
  if not (csDesigning in ComponentState) or (csLoading in ComponentState) then
  begin
    Exit;
  end;

  LayoutDesignPreview;
  Invalidate;
end;

function TWorkbench.DesignTabRect(APanel: TWorkbenchPanel): TRect;
begin
  Result := TRect.Empty;
  var LDoc: TRect;
  var LStrip := DesignTabStrip(DesignAreaRects(LDoc)[APanel.DefaultArea]);
  if LStrip.IsEmpty then
  begin
    Exit;
  end;

  var LCount := 0;
  var LIndex := -1;
  for var LPanel in FPanels do
  begin
    if LPanel.DefaultArea <> APanel.DefaultArea then
    begin
      Continue;
    end;

    if LPanel = APanel then
    begin
      LIndex := LCount;
    end;

    Inc(LCount);
  end;

  if LIndex < 0 then
  begin
    Exit;
  end;

  var LTabW := LStrip.Width div LCount;
  Result := Rect(LStrip.Left + LIndex * LTabW, LStrip.Top, LStrip.Left + (LIndex + 1) * LTabW, LStrip.Bottom);
  if LIndex = LCount - 1 then
  begin
    Result.Right := LStrip.Right;
  end;
end;

function TWorkbench.DesignTabStrip(const AArea: TRect): TRect;
begin
  if AArea.IsEmpty then
  begin
    Exit(TRect.Empty);
  end;

  var LTabH := Min(Sc(DESIGN_TAB_HEIGHT), AArea.Height);
  // 실행 중과 같은 쪽에 둔다 — 위가 아니면 아래다(세로 탭 줄은 미리보기에서 아래로 그린다).
  if FTabPosition = tpTop then
  begin
    Result := Rect(AArea.Left, AArea.Top, AArea.Right, AArea.Top + LTabH);
  end
  else
  begin
    Result := Rect(AArea.Left, AArea.Bottom - LTabH, AArea.Right, AArea.Bottom);
  end;
end;

procedure TWorkbench.DockByDefault(AManager: TDockManager; const AAnchor, AId: string);
begin
  var LPanel := FindPanel(AId);
  if Assigned(LPanel) and LPanel.FStacked then
  begin
    AManager.DockPanel(AAnchor, daBottom, AId);
  end
  else
  begin
    AManager.DockPanel(AAnchor, daCenter, AId);
  end;
end;

procedure TWorkbench.DockUnknownPanels(const AKnown: TArray<string>);
begin
  for var LPanel in FPanels do
  begin
    var LId := LPanel.PanelId;
    if IndexText(LId, AKnown) >= 0 then
    begin
      Continue;
    end;

    // 저장본이 모르는 판은 바닥(ResetLayout)이 기본 영역 호스트에 두었고, LoadLayouts 는 저장본에
    //   적힌 판만 옮기므로 지금도 그 호스트에 있다. 트리에서만 빠졌다(「닫힘」).
    var LArea: TWorkbenchArea;
    if not AreaOf(LId, LArea) then
    begin
      Continue;
    end;

    var LManager := FHosts[LArea].Docking;
    if LManager.IsPanelVisible(LId) or LManager.IsHidden(LId) then
    begin
      Continue;
    end;

    var LAnchors := LManager.Layout.AllPanels;
    if Length(LAnchors) = 0 then
    begin
      LManager.AddFirstPanel(LId);
    end
    else
    begin
      DockByDefault(LManager, LAnchors[0], LId);
    end;
  end;
end;

procedure TWorkbench.DoLayoutChanged;
begin
  if Assigned(FOnLayoutChanged) then
  begin
    FOnLayoutChanged(Self);
  end;
end;

procedure TWorkbench.DoLegacyLayout;
begin
  if Assigned(FOnLegacyLayout) then
  begin
    FOnLegacyLayout(Self);
  end;
end;

procedure TWorkbench.EndLayoutUpdate;
begin
  Dec(FLayoutUpdateDepth);
  if (FLayoutUpdateDepth = 0) and FLayoutChangePending then
  begin
    FLayoutChangePending := False;
    DoLayoutChanged;
  end;
end;

procedure TWorkbench.EnforceAllowedAreas;
begin
  // 저장본은 허용 영역이 생기기 전(또는 앱이 그 값을 바꾸기 전)에 만들어졌을 수 있다.
  //   LoadLayouts 는 프로그램 경로라 AllowedGroups 를 보지 않으므로 여기서 기본 영역으로 되돌린다.
  for var LPanel in FPanels do
  begin
    var LId := LPanel.PanelId;
    var LFrom: TWorkbenchArea;
    if not AreaOf(LId, LFrom) or (LFrom in LPanel.AllowedAreas) then
    begin
      Continue;
    end;

    var LSource := FHosts[LFrom].Docking;
    var LWasOpen := LSource.IsPanelVisible(LId) or LSource.IsHidden(LId);
    var LTarget := FHosts[LPanel.DefaultArea].Docking;
    LSource.MovePanelTo(LId, LTarget);

    // 닫혀 있던 판은 소속만 옮긴다 — 다시 열 때 기본 영역에서 열린다.
    if not LWasOpen then
    begin
      Continue;
    end;

    var LAnchors := LTarget.Layout.AllPanels;
    if Length(LAnchors) = 0 then
    begin
      LTarget.AddFirstPanel(LId);
    end
    else
    begin
      DockByDefault(LTarget, LAnchors[0], LId);
    end;
  end;
end;

procedure TWorkbench.EnsureCommands;
begin
  if Assigned(FCommands) then
  begin
    Exit;
  end;

  var LForm := Vcl.WinForms.GetParentForm(Self);
  if LForm is TCustomForm then
  begin
    FCommands := TCustomForm(LForm).Commands;
  end;

  if not Assigned(FCommands) then
  begin
    FCommands := TCommandManager.Instance;
  end;

  AddCommand(WB_CMD_HIDE_ALL, SRes(@SWorkbenchCmdHideAll),
    procedure
    begin
      HiddenAll := not HiddenAll;
    end,
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := HiddenAll;
    end);

  AddCommand(WB_CMD_LAYOUT_LOCK, SRes(@SWorkbenchCmdLayoutLock),
    procedure
    begin
      LayoutLocked := not LayoutLocked;
    end,
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := LayoutLocked;
    end);

  AddCommand(WB_CMD_LAYOUT_RESET, SRes(@SWorkbenchCmdLayoutReset),
    procedure
    begin
      ResetLayout;
    end,
    nil);
end;

procedure TWorkbench.FallBackToDefault(const AReason: string);
begin
  TLog.Instance.Warn(SRes(@SWorkbenchLayoutLoadFailed, [AReason]), WB_LOG_TAG);
  ResetLayout;
end;

function TWorkbench.FindPanel(const AId: string): TWorkbenchPanel;
begin
  for var LPanel in FPanels do
  begin
    if SameText(LPanel.PanelId, AId) then
    begin
      Exit(LPanel);
    end;
  end;

  Result := nil;
end;

function TWorkbench.GetAreaExtent(AArea: TWorkbenchArea): Integer;
begin
  Result := FHosts[AArea].ExpandedExtent;
end;

function TWorkbench.GetAreaVisible(AArea: TWorkbenchArea): Boolean;
begin
  Result := FHosts[AArea].Visible;
end;

function TWorkbench.GetManagers: TArray<TDockManager>;
begin
  Result := [FHosts[waLeft].Docking, FHosts[waRight].Docking, FHosts[waBottom].Docking];
end;

procedure TWorkbench.GetChildren(Proc: TGetChildProc; Root: TComponent);
begin
  for var LPanel in FPanels do
  begin
    if LPanel.Owner = Root then
    begin
      Proc(LPanel);
    end;
  end;

  for var I := 0 to ControlCount - 1 do
  begin
    var LControl := Controls[I];
    if (LControl.Owner = Root) and
      not ((LControl is TWorkbenchPanel) and FPanels.Contains(TWorkbenchPanel(LControl))) then
    begin
      Proc(LControl);
    end;
  end;
end;

function TWorkbench.GetPanel(AIndex: Integer): TWorkbenchPanel;
begin
  Result := FPanels[AIndex];
end;

function TWorkbench.GetPanelCount: Integer;
begin
  Result := FPanels.Count;
end;

procedure TWorkbench.HandleManagerLayoutChanged(ASender: TDockManager);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  NotifyLayoutChanged;
end;

procedure TWorkbench.HidePanel(const AId: string);
begin
  var LArea: TWorkbenchArea;
  if AreaOf(AId, LArea) then
  begin
    FHosts[LArea].Docking.UndockPanel(AId);
  end;
end;

function TWorkbench.HostForTest(AArea: TWorkbenchArea): TDockHost;
begin
  Result := FHosts[AArea];
end;

function TWorkbench.IsPanelOpenForTest(const AId: string): Boolean;
begin
  var LArea: TWorkbenchArea;
  if not AreaOf(AId, LArea) then
  begin
    Exit(False);
  end;

  var LManager := FHosts[LArea].Docking;
  Result := LManager.IsPanelVisible(AId) or LManager.IsHidden(AId);
end;

function TWorkbench.IsPanelShown(const AId: string): Boolean;
begin
  var LPanel := FindPanel(AId);
  Result := Assigned(LPanel) and Assigned(LPanel.DockPanel) and LPanel.DockPanel.Shown;
end;

procedure TWorkbench.LayoutDesignPreview;
begin
  if FDesignLayouting then
  begin
    Exit;
  end;

  FDesignLayouting := True;
  try
    var LDoc: TRect;
    var LRects := DesignAreaRects(LDoc);
    FCenter.BoundsRect := LDoc;

    for var LPanel in FPanels do
    begin
      var LArea := LRects[LPanel.DefaultArea];
      var LStrip := DesignTabStrip(LArea);
      var LBody := LArea;
      if FTabPosition = tpTop then
      begin
        LBody.Top := LStrip.Bottom;
      end
      else
      begin
        LBody.Bottom := LStrip.Top;
      end;

      if LPanel = DesignActivePanel(LPanel.DefaultArea) then
      begin
        LPanel.BoundsRect := LBody;
      end
      else
      begin
        // 주의: 감추지 않고 화면 밖으로 뺀다 — 디자이너는 Visible = False 인 컨트롤도 그리고, 크기를 0 으로
        //   줄이면 판 위 컨트롤의 앵커가 따라 줄어 .dfm 에 엉뚱한 크기가 실린다.
        LPanel.SetBounds(DESIGN_PARK, DESIGN_PARK, LBody.Width, LBody.Height);
      end;
    end;
  finally
    FDesignLayouting := False;
  end;
end;

procedure TWorkbench.Loaded;
begin
  inherited;

  var LFound: TArray<TWorkbenchPanel> := [];
  for var I := 0 to ControlCount - 1 do
  begin
    if (Controls[I] is TWorkbenchPanel) and not FPanels.Contains(TWorkbenchPanel(Controls[I])) then
    begin
      LFound := LFound + [TWorkbenchPanel(Controls[I])];
    end;
  end;

  if csDesigning in ComponentState then
  begin
    for var LPanel in LFound do
    begin
      RegisterDesignPanel(LPanel);
    end;

    DesignPanelChanged;
    Exit;
  end;

  if Length(LFound) = 0 then
  begin
    Exit;
  end;

  for var LPanel in LFound do
  begin
    AdoptPanel(LPanel);
  end;

  // 거둔 판을 기본 배치로 놓아 코드 없이도 보이게 한다. 주의: 통지는 내지 않는다 — OnLayoutChanged 에서
  //   저장하는 앱이 있으면 저장본이 기본 배치로 덮인다. 저장본은 앱이 LoadLayout 으로 얹는다.
  BeginLayoutUpdate;
  try
    ResetLayout;
  finally
    FLayoutChangePending := False;
    EndLayoutUpdate;
  end;
end;

procedure TWorkbench.LoadLayout;
begin
  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  // 바닥 깔기·복원·영역 적용이 저마다 통지를 쏜다 — 앱이 그때마다 저장하지 않게 끝에 한 번만.
  BeginLayoutUpdate;
  try
    RestoreLayout;
  finally
    EndLayoutUpdate;
  end;
end;

procedure TWorkbench.MovePanelForTest(const AId: string; AArea: TWorkbenchArea);
begin
  var LGroups: TWorkbenchAreaIds;
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    var LManager := FHosts[LArea].Docking;
    for var I := 0 to LManager.PanelCount - 1 do
    begin
      var LId := LManager.Panels[I].PanelId;
      if not SameText(LId, AId) then
      begin
        LGroups[LArea] := LGroups[LArea] + [LId];
      end;
    end;
  end;

  LGroups[AArea] := LGroups[AArea] + [AId];

  BeginLayoutUpdate;
  try
    ApplyGroups(LGroups);
  finally
    EndLayoutUpdate;
  end;
end;

function TWorkbench.NewDockPanel(const AId, ACaption: string; AArea: TWorkbenchArea): TDockPanel;
begin
  var LHost := FHosts[AArea];

  // 도크 패널의 Parent 는 매니저가 배치할 때 정한다 — 그래서 AddControl 로 호스트에 얹지 않는다.
  Result := TDockPanel.Create(LHost);
  try
    Result.Name := UniqueChildName(LHost, 'dock_' + ComponentSafeName(AId));
    Result.PanelId := AId;
    Result.Title := ACaption;
  except
    Result.Free;
    raise;
  end;
end;

procedure TWorkbench.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent is TWorkbenchPanel) then
  begin
    UnregisterPanel(TWorkbenchPanel(AComponent));
  end;
end;

procedure TWorkbench.NotifyLayoutChanged;
begin
  if FLayoutUpdateDepth > 0 then
  begin
    FLayoutChangePending := True;
    Exit;
  end;

  DoLayoutChanged;
end;

procedure TWorkbench.Paint;
begin
  if not (csDesigning in ComponentState) then
  begin
    inherited;
    Exit;
  end;

  PaintDesignPreview;
end;

procedure TWorkbench.PaintDesignPreview;
begin
  var LCanvas := Canvas;
  LCanvas.Brush.Style := bsSolid;
  LCanvas.Brush.Color := Theme('bg.secondary');
  LCanvas.FillRect(ClientRect);
  LCanvas.Font := Font;

  var LDoc: TRect;
  var LRects := DesignAreaRects(LDoc);
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    var LStrip := DesignTabStrip(LRects[LArea]);
    if LStrip.IsEmpty then
    begin
      Continue;
    end;

    LCanvas.Brush.Color := Theme('tab.bar');
    LCanvas.FillRect(LStrip);

    var LActive := DesignActivePanel(LArea);
    for var LPanel in FPanels do
    begin
      if LPanel.DefaultArea <> LArea then
      begin
        Continue;
      end;

      var LTab := DesignTabRect(LPanel);
      if LPanel = LActive then
      begin
        LCanvas.Brush.Color := Theme('bg');
        LCanvas.FillRect(LTab);
        LCanvas.Font.Color := Theme('text');
      end
      else
      begin
        LCanvas.Font.Color := Theme('text.secondary');
      end;

      LCanvas.Pen.Color := Theme('border');
      LCanvas.MoveTo(LTab.Right - 1, LTab.Top);
      LCanvas.LineTo(LTab.Right - 1, LTab.Bottom);

      // 제목이 비었으면 ID 를 보인다 — 어느 판인지 알아볼 길이 그것뿐이다.
      var LText: string := LPanel.Caption;
      if LText = '' then
      begin
        LText := LPanel.PanelId;
      end;

      var LTextRect := LTab;
      LCanvas.Brush.Style := bsClear;
      LCanvas.TextRect(LTextRect, LText, [Vcl.Graphics.tfCenter, Vcl.Graphics.tfVerticalCenter,
        Vcl.Graphics.tfSingleLine, Vcl.Graphics.tfEndEllipsis]);
      LCanvas.Brush.Style := bsSolid;
    end;
  end;
end;

procedure TWorkbench.RecheckShown;
begin
  for var LPanel in FPanels do
  begin
    if Assigned(LPanel.DockPanel) then
    begin
      LPanel.DockPanel.CheckShown;
    end;
  end;
end;

procedure TWorkbench.RegisterDesignPanel(APanel: TWorkbenchPanel);
begin
  if FPanels.Contains(APanel) then
  begin
    Exit;
  end;

  APanel.FWorkbench := Self;
  APanel.FreeNotification(Self);
  FPanels.Add(APanel);
end;

procedure TWorkbench.RegisterPanelCommand(const AId, ACaption: string);
begin
  AddCommand(WB_CMD_PANEL_PREFIX + AId, ACaption,
    procedure
    begin
      TogglePanel(AId);
    end,
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := IsPanelShown(AId);

      // 판 제목이 바뀌면(언어 전환 등) 메뉴 캡션도 따라가게 명령이 판을 읽는다.
      var LPanel := FindPanel(AId);
      if Assigned(LPanel) then
      begin
        ACmd.Caption := LPanel.Caption;
      end;
    end);
end;

procedure TWorkbench.ResetLayout;
begin
  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  var LGroups: TWorkbenchAreaIds;
  for var LPanel in FPanels do
  begin
    LGroups[LPanel.DefaultArea] := LGroups[LPanel.DefaultArea] + [LPanel.PanelId];
  end;

  BeginLayoutUpdate;
  try
    FHiddenAll := False;
    ApplyGroups(LGroups);

    for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
    begin
      AreaExtent[LArea] := AREA_DEFAULT_EXTENTS[LArea];
      AreaVisible[LArea] := AREA_DEFAULT_VISIBLE[LArea];
    end;
  finally
    EndLayoutUpdate;
  end;
end;

procedure TWorkbench.RestoreLayout;
begin
  var LText := '';
  if FSettingsSection <> '' then
  begin
    LText := TAppConfig.Default.ReadString(FSettingsSection + '.' + WB_SETTINGS_KEY, '');
  end;

  if LText = '' then
  begin
    ResetLayout;
    DoLegacyLayout;
    // 곧바로 저장해 둔다 — 다음 기동부터는 저장본이 있어 옛 설정을 다시 옮기지 않는다.
    SaveLayout;
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(LText);
  if not Assigned(LRoot) then
  begin
    FallBackToDefault(SRes(@SDockLayoutsParseFailed));
    Exit;
  end;

  try
    try
      ResetLayout;

      // 주의: 잠금은 맨 끝에 건다 — 잠근 채로 되돌리면 띄운 판이 FloatPanel 에서 거절된다.
      SetLayoutLocked(False);
      TDockManager.LoadLayouts(GetManagers, LRoot.Str('dock'));

      var LKnown: TArray<string> := [];
      var LKnownArr := LRoot.PathArr('known');
      if Assigned(LKnownArr) then
      begin
        for var I := 0 to LKnownArr.Count - 1 do
        begin
          if LKnownArr.Types[I] = jdtString then
          begin
            LKnown := LKnown + [LKnownArr.S[I]];
          end;
        end;
      end;

      DockUnknownPanels(LKnown);
      EnforceAllowedAreas;

      for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
      begin
        var LItem := LRoot.PathObj('areas.' + LArea.ToString);
        if not Assigned(LItem) then
        begin
          Continue;
        end;

        var LExtent := LItem.Int('extent', AREA_DEFAULT_EXTENTS[LArea]);
        if LExtent > 0 then
        begin
          AreaExtent[LArea] := LExtent;
        end;

        AreaVisible[LArea] := LItem.Bool('visible', AREA_DEFAULT_VISIBLE[LArea]);
      end;

      LayoutLocked := LRoot.Bool('locked', False);
    except
      on E: EDockError do
      begin
        FallBackToDefault(E.Message);
      end;
      on E: EJsonException do
      begin
        FallBackToDefault(E.Message);
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

procedure TWorkbench.SaveLayout;
begin
  if FSettingsSection = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonObject.Create;
  try
    LRoot.I['version'] := WB_LAYOUT_VERSION;
    LRoot.B['locked'] := FLayoutLocked;

    var LAreas := LRoot.O['areas'];
    for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
    begin
      var LItem := LAreas.O[LArea.ToString];
      // 모두 숨긴 채 끝내도 다음 기동은 숨기기 전 배치로 연다 — 숨기기는 그 자리의 임시 상태다.
      if FHiddenAll then
      begin
        LItem.B['visible'] := FHiddenAreas[LArea];
      end
      else
      begin
        LItem.B['visible'] := AreaVisible[LArea];
      end;
      LItem.I['extent'] := AreaExtent[LArea];
    end;

    // 저장 당시 있던 판 목록 — 다음 복원에서 「앱 갱신으로 새로 생긴 판」을 가려내는 근거다.
    var LKnown := LRoot.A['known'];
    for var LPanel in FPanels do
    begin
      LKnown.Add(LPanel.PanelId);
    end;

    LRoot.S['dock'] := TDockManager.SaveLayouts(GetManagers);
    TAppConfig.Default.WriteString(FSettingsSection + '.' + WB_SETTINGS_KEY, LRoot.ToJSON);
  finally
    LRoot.Free;
  end;
end;

procedure TWorkbench.SetAreaExtent(AArea: TWorkbenchArea; AValue: Integer);
begin
  if FHosts[AArea].ExpandedExtent = AValue then
  begin
    Exit;
  end;

  FHosts[AArea].ExpandedExtent := AValue;
  NotifyLayoutChanged;
end;

procedure TWorkbench.SetAreaVisible(AArea: TWorkbenchArea; AValue: Boolean);
begin
  // 주의: 호스트의 Visible 이어야 한다 — 판의 보임 알림은 호스트의 CM_SHOWINGCHANGED 가 메운다.
  //   더 위 조상(워크벤치·가운데 기둥)을 감추면 판에 알림이 가지 않는다.
  if FHosts[AArea].Visible = AValue then
  begin
    Exit;
  end;

  // 숨긴 동안 앱이 영역 하나를 열면 숨기기는 끝난 것이다 — 체크가 「숨김」으로 남으면 메뉴가 거짓말을 한다.
  { 주의: 숨기기를 끝낼 때는 다른 영역도 숨기기 전대로 되돌린다 — 이 영역만 열면 나머지가 숨은 채 저장되어, 사용자가
    숨긴 적 없는 영역이 다음 기동에도 숨어 있었다. }
  if AValue and FHiddenAll then
  begin
    BeginLayoutUpdate;
    try
      SetHiddenAll(False);
      FHosts[AArea].Visible := True;
    finally
      EndLayoutUpdate;
    end;

    NotifyLayoutChanged;
    Exit;
  end;

  FHosts[AArea].Visible := AValue;
  NotifyLayoutChanged;
end;

procedure TWorkbench.SetHiddenAll(AValue: Boolean);
begin
  if FHiddenAll = AValue then
  begin
    Exit;
  end;

  BeginLayoutUpdate;
  try
    if AValue then
    begin
      for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
      begin
        FHiddenAreas[LArea] := AreaVisible[LArea];
        AreaVisible[LArea] := False;
      end;

      FHiddenAll := True;
    end
    else
    begin
      FHiddenAll := False;

      for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
      begin
        AreaVisible[LArea] := FHiddenAreas[LArea];
      end;
    end;
  finally
    EndLayoutUpdate;
  end;
end;

procedure TWorkbench.SetLayoutLocked(AValue: Boolean);
begin
  if FLayoutLocked = AValue then
  begin
    Exit;
  end;

  FLayoutLocked := AValue;
  for var LManager in GetManagers do
  begin
    LManager.LayoutLocked := AValue;
  end;

  NotifyLayoutChanged;
end;

procedure TWorkbench.SetTabPosition(AValue: TTabPosition);
begin
  FTabPosition := AValue;
  for var LManager in GetManagers do
  begin
    LManager.TabPosition := AValue;
  end;
end;

function TWorkbench.GetAutoHideStrips(AArea: TWorkbenchArea): Boolean;
begin
  Result := not Assigned(FHosts[AArea]) or FHosts[AArea].Docking.ShowAutoHideStrips;
end;

procedure TWorkbench.SetAutoHideStrips(AArea: TWorkbenchArea; AValue: Boolean);
begin
  if Assigned(FHosts[AArea]) then
  begin
    FHosts[AArea].Docking.ShowAutoHideStrips := AValue;
  end;
end;

procedure TWorkbench.SetupHost(AHost: TDockHost; AEdge: TDockEdge; AArea: TWorkbenchArea);
begin
  AHost.DockEdge := AEdge;
  AHost.DockGroup := AArea.ToString;
  AHost.CollapseWhenEmpty := True;
  AHost.Docking.TabPosition := FTabPosition;
  AHost.Docking.OnLayoutChanged := HandleManagerLayoutChanged;
end;

procedure TWorkbench.ShowPanel(const AId: string);
begin
  var LArea: TWorkbenchArea;
  if not AreaOf(AId, LArea) then
  begin
    Exit;
  end;

  var LManager := FHosts[LArea].Docking;

  // 모두 숨긴 동안 판을 부르면 숨기기 전 배치로 먼저 되돌린다 — 그 판만 홀로 나오면 나머지를 하나씩 다시 켜야 한다.
  if FHiddenAll and not LManager.IsFloating(AId) then
  begin
    HiddenAll := False;
  end;

  // 띄운 판은 영역과 무관하게 보인다 — 그때 감춘 영역까지 펼치면 사람이 고른 배치가 풀린다.
  if not LManager.IsFloating(AId) and not AreaVisible[LArea] then
  begin
    AreaVisible[LArea] := True;
  end;

  LManager.ShowPanel(AId);
end;

function TWorkbench.RemovePanel(const AId: string): Boolean;
begin
  var LPanel := FindPanel(AId);
  Result := Assigned(LPanel);
  if not Result then
  begin
    Exit;
  end;

  var LId := LPanel.PanelId;
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    if Assigned(FHosts[LArea]) and Assigned(FHosts[LArea].Docking.FindPanel(LId)) then
    begin
      FHosts[LArea].Docking.UnregisterPanel(LId);
    end;
  end;

  // 목록에서 먼저 뺀다 — 판을 풀 때 오는 통지가 반쯤 걷힌 판을 다시 만지지 않게.
  UnregisterPanel(LPanel);
  LPanel.RemoveFreeNotification(Self);

  var LName := WB_CMD_PANEL_PREFIX + LId;
  if Assigned(FCommands) and TCommandManager.IsAlive(FCommands) then
  begin
    FCommands.Remove(LName);
  end;

  if Assigned(FCommandNames) then
  begin
    FCommandNames.Remove(LName);
  end;

  var LDockPanel := LPanel.FDockPanel;
  LPanel.FDockPanel := nil;
  if Assigned(LDockPanel) then
  begin
    LDockPanel.OnShownChanged := nil;
    LDockPanel.Content := nil;
  end;

  // 판은 도크 패널이 소유하거나(AddPanel) 폼이 소유한다(.dfm·AdoptPanel) — 어느 쪽이든 여기서 푼다.
  if not Assigned(LDockPanel) or (LPanel.Owner <> LDockPanel) then
  begin
    LPanel.Free;
  end;

  LDockPanel.Free;
  NotifyLayoutChanged;
end;

procedure TWorkbench.UnregisterPanel(APanel: TWorkbenchPanel);
begin
  if not Assigned(FPanels) or (FPanels.IndexOf(APanel) < 0) then
  begin
    Exit;
  end;

  FPanels.Remove(APanel);
  for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
  begin
    if FDesignActive[LArea] = APanel then
    begin
      FDesignActive[LArea] := nil;
    end;
  end;

  // 빈 도크 패널은 그대로 둔다(명령도) — 판이 풀리는 것은 대개 폼이 닫히는 길이고, 그때 도크 트리를 고치면
  //   통지가 해제 중인 앱 코드로 간다. 명령은 판을 찾지 못하면 아무 일도 하지 않는다.
  var LDockPanel := APanel.FDockPanel;
  if Assigned(LDockPanel) and not (csDestroying in LDockPanel.ComponentState) and (LDockPanel.Content = APanel) then
  begin
    LDockPanel.Content := nil;
  end;

  APanel.FWorkbench := nil;
end;

procedure TWorkbench.TogglePanel(const AId: string);
begin
  if IsPanelShown(AId) then
  begin
    HidePanel(AId);
  end
  else
  begin
    ShowPanel(AId);
  end;
end;

{$ENDREGION}

function TWorkbench.AutomationKind: TAutomationKind;
begin
  Result := akPane;
end;

function TWorkbenchPanel.AutomationKind: TAutomationKind;
begin
  Result := akPane;
end;

var
  WorkbenchResStrings: array[0..8] of TResStringItem;

initialization
  WorkbenchResStrings[0].Res := @SWorkbenchCmdHideAll; WorkbenchResStrings[0].Name := 'SWorkbenchCmdHideAll';
  WorkbenchResStrings[1].Res := @SWorkbenchCmdLayoutLock; WorkbenchResStrings[1].Name := 'SWorkbenchCmdLayoutLock';
  WorkbenchResStrings[2].Res := @SWorkbenchCmdLayoutReset; WorkbenchResStrings[2].Name := 'SWorkbenchCmdLayoutReset';
  WorkbenchResStrings[3].Res := @SWorkbenchPanelIdEmpty; WorkbenchResStrings[3].Name := 'SWorkbenchPanelIdEmpty';
  WorkbenchResStrings[4].Res := @SWorkbenchPanelIdDuplicate; WorkbenchResStrings[4].Name := 'SWorkbenchPanelIdDuplicate';
  WorkbenchResStrings[5].Res := @SWorkbenchPanelIdUnknown; WorkbenchResStrings[5].Name := 'SWorkbenchPanelIdUnknown';
  WorkbenchResStrings[6].Res := @SWorkbenchCommandNameTaken; WorkbenchResStrings[6].Name := 'SWorkbenchCommandNameTaken';
  WorkbenchResStrings[7].Res := @SWorkbenchLayoutLoadFailed; WorkbenchResStrings[7].Name := 'SWorkbenchLayoutLoadFailed';
  WorkbenchResStrings[8].Res := @SWorkbenchPanelRegistered; WorkbenchResStrings[8].Name := 'SWorkbenchPanelRegistered';
  RegisterLangStrings('Vcl.Workbench', WorkbenchResStrings);
  // 폼 필드가 없는 판(코드로 읽는 .dfm 조각)도 읽을 때 클래스를 찾게 둔다.
  RegisterClass(TWorkbenchPanel);

finalization
  UnregisterLangStrings(WorkbenchResStrings);

end.
