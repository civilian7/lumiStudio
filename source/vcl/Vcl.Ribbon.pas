{ 리본(Ribbon) — 탭 > 그룹 > 아이템 3계층 명령 표면.

  주의: 리본을 툴바와 가르는 것은 '폭이 줄어들 때의 행동'이다. 툴바는 넘치면 잘리거나
  오버플로 단추로 밀어 넣지만, 리본은 그룹이 단계적으로 몸을 줄인다
  (큰 버튼 -> 작은 버튼 3행 -> 그룹 전체가 드롭다운 하나). 이 적응 축소가 이 유닛의
  핵심이고, 나머지(QAT·파일 버튼·컨텍스트 탭·키팁)는 그 위에 얹힌 것이다.

  기존 자산을 그대로 쓴다 — 명령 모델은 TCommand, 아이콘은 ItemIcon/TSvgIcon,
  드롭다운은 TPopupMenu. 키팁 배지는 이미 있는 액셀러레이터 표시 상태
  (Vcl.Direct2D.ShowAccelerators — Alt 를 누르면 Windows 가 WM_UPDATEUISTATE 로
  알려 주고 TCustomForm 이 그 전역을 갱신한다)를 그대로 따라간다. }
unit Vcl.Ribbon;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  Vcl.ControlEvents,
  Vcl.ActnList,
  System.Classes,
  System.Async,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Backstage,     { 파일 단추가 여는 화면 }
  Vcl.Bar,           { TPopupMenu — 드롭다운·split 이 여는 메뉴 }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Forms,          { TRibbonForm 의 조상 }
  Vcl.ImgList,
  Vcl.UIAProvider,
  Vcl.Themes,         { TDensity — 리본의 기본 밀도 }
  Vcl.Ribbon.Theme,   { 리본이 칠하는 색('ribbon.*' 토큰) }
  Vcl.Color;   { IAccessibleControl — 화면 리더·UI 자동화 }
{$ENDREGION}

type
  /// <summary>리본 아이템의 종류.</summary>
  TRibbonItemKind = (
    /// <summary>보통 단추.</summary>
    rikButton,
    /// <summary>눌린 상태를 유지하는 단추.</summary>
    rikToggle,
    /// <summary>누르면 메뉴가 열리는 단추.</summary>
    rikDropdown,
    /// <summary>본체와 화살표가 나뉜 단추 — 본체는 실행, 화살표는 메뉴.</summary>
    rikSplit,
    /// <summary>세로 구분선.</summary>
    rikSeparator,
    /// <summary>임의의 컨트롤을 얹는다(콤보 등).</summary>
    rikControl,
    /// <summary>
    ///   선택지를 가로로 늘어놓는 갤러리(스타일 목록 등). <c>Choices</c> 를 채운다.
    /// </summary>
    rikGallery
  );

  /// <summary>아이템이 <b>원하는</b> 크기. 폭이 모자라면 리본이 더 줄일 수 있다.</summary>
  TRibbonItemSize = (
    /// <summary>큰 단추 — 아이콘 위, 글자 아래. 그룹 높이를 다 쓴다.</summary>
    risLarge,
    /// <summary>보통 — 아이콘과 글자를 가로로. 3행 중 한 행.</summary>
    risMedium,
    /// <summary>작게 — 아이콘만. 3행 중 한 행.</summary>
    risSmall
  );

  /// <summary>그룹이 몸을 줄인 단계.</summary>
  TRibbonGroupState = (
    /// <summary>지정한 크기 그대로.</summary>
    rgsNormal,
    /// <summary>큰 아이템도 보통 크기로 낮춰 3행에 채운다.</summary>
    rgsCompact,
    /// <summary>거기에 더해 그림이 있는 보통 단추는 글자를 떼고 그림만 남긴다.</summary>
    rgsSmall,
    /// <summary>그룹 전체가 드롭다운 단추 하나로 접힌다.</summary>
    rgsCollapsed
  );

  /// <summary>
  ///   키팁(Alt 배지)의 단계. Office 는 Alt 를 누르면 <b>탭 글자만</b> 보여 주고,
  ///   탭을 고른 뒤에야 그 탭의 <b>아이템 글자</b>를 보여 준다.
  /// </summary>
  TRibbonKeyTipStage = (
    /// <summary>키팁을 쓰지 않는 상태(호스트가 단계를 몰면 Alt 눌림으로 폴백).</summary>
    ktsNone,
    /// <summary>1단계 — 탭 글자만 보인다.</summary>
    ktsTabs,
    /// <summary>2단계 — 고른 탭의 아이템 글자가 보인다.</summary>
    ktsItems
  );

  TRibbon = class;
  TRibbonTab = class;
  TRibbonGroup = class;
  TRibbonItem = class;

  /// <summary>아이템을 눌렀을 때.</summary>
  /// <param name="ASender">리본.</param>
  /// <param name="AItem">눌린 아이템.</param>
  TRibbonItemEvent = procedure(ASender: TObject; AItem: TRibbonItem) of object;

  /// <summary>갤러리의 한 칸을 그릴 때 — 선택지의 미리보기를 앱이 직접 그린다.</summary>
  /// <param name="ASender">리본.</param>
  /// <param name="AItem">갤러리 아이템.</param>
  /// <param name="AChoice">그릴 선택지의 번호(<c>Choices</c> 의 순서).</param>
  /// <param name="ACanvas">그릴 캔버스. 칸의 바탕과 테두리는 이미 그려져 있다.</param>
  /// <param name="ARect">칸의 사각형.</param>
  /// <param name="AHandled">True 로 바꾸면 리본이 기본 그림(줄 무늬와 이름)을 그리지 않는다.</param>
  TRibbonDrawGalleryCellEvent = procedure(ASender: TObject; AItem: TRibbonItem; AChoice: Integer;
    ACanvas: TD2DCanvas; const ARect: TRect; var AHandled: Boolean) of object;

  /// <summary>그룹의 다이얼로그 런처를 눌렀을 때.</summary>
  /// <param name="ASender">리본.</param>
  /// <param name="AGroup">해당 그룹.</param>
  TRibbonGroupEvent = procedure(ASender: TObject; AGroup: TRibbonGroup) of object;

  /// <summary>리본 그룹 안의 명령 하나.</summary>
  TRibbonItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    FCaption: string;
    FChecked: Boolean;
    FChoiceIndex: Integer;
    FChoices: TStrings;
    FCommandName: string;
    FControl: TControl;
    FControlWidth: Integer;
    FCellWidth: Integer;
    FDescription: string;
    FDropdownMenu: TPopupMenu;
    FEnabled: Boolean;
    FHint: string;
    FIconName: string;
    FImageIndex: Integer;
    FKeyTip: string;
    FKind: TRibbonItemKind;
    FShortcutText: string;
    FSize: TRibbonItemSize;
    FVisible: Boolean;

    FOnClick: TNotifyEvent;

    { 배치 결과 — 그리기와 히트 테스트가 공유한다. }
    FBounds: TRect;
    FEffSize: TRibbonItemSize;
    { 갤러리에서 맨 왼쪽에 보이는 선택지의 인덱스(▲▼ 로 움직인다). }
    FGalleryTop: Integer;
    procedure SetShortcutText(const AValue: string);
    procedure SetKeyTip(const AValue: string);
    procedure SetHint(const AValue: string);

    procedure ChoicesChanged(ASender: TObject);
    procedure SetChoiceIndex(AValue: Integer);
    procedure SetChoices(AValue: TStrings);
    procedure SetDescription(const AValue: string);

    function  GetGroup: TRibbonGroup;
    function  GetRibbon: TRibbon;
    procedure SetCaption(const AValue: string);
    procedure SetChecked(AValue: Boolean);
    procedure SetCommandName(const AValue: string);
    procedure SetControl(AValue: TControl);
    procedure SetControlWidth(AValue: Integer);
    procedure SetCellWidth(AValue: Integer);
    procedure SetDropdownMenu(AValue: TPopupMenu);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetKind(AValue: TRibbonItemKind);
    procedure SetSize(AValue: TRibbonItemSize);
    procedure SetVisible(AValue: Boolean);
    function  GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  protected
    function GetDisplayName: string; override;
  public
    /// <summary>클릭을 보낸다 — 처리기가 따로 있으면 그것, 아니면 연결된 액션을 실행한다.</summary>
    procedure InvokeClick;
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>실제로 보여 줄 캡션 — 자체 값이 없으면 연결된 명령에서 가져온다.</summary>
    /// <returns>캡션 문자열.</returns>
    function DisplayCaption: string;
    /// <summary>실제로 그릴 아이콘 이름 — 자체 값이 없으면 연결된 명령에서 가져온다.</summary>
    /// <returns>SVG 아이콘 이름.</returns>
    function DisplayIcon: string;
    /// <summary>실제 활성 상태 — 명령이 비활성이면 아이템도 비활성이다.</summary>
    /// <returns>활성이면 True.</returns>
    function DisplayEnabled: Boolean;
    /// <summary>실제 체크 상태 — 명령의 Checked 를 반영한다.</summary>
    /// <returns>체크되어 있으면 True.</returns>
    function DisplayChecked: Boolean;

    /// <summary>이 아이템을 담은 그룹.</summary>
    property Group: TRibbonGroup read GetGroup;
    /// <summary>이 아이템이 속한 리본.</summary>
    property Ribbon: TRibbon read GetRibbon;
    /// <summary>마지막 배치에서 이 아이템이 차지한 사각형(클라이언트 좌표).</summary>
    property Bounds: TRect read FBounds;
    /// <summary>축소를 거쳐 실제로 그려진 크기.</summary>
    property EffectiveSize: TRibbonItemSize read FEffSize;
  published
    /// <summary>연결할 액션. 캡션·활성·표시·힌트·아이콘·체크가 액션을 따라가고, 누르면 실행된다.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>표시할 글자. 비우면 <see cref="CommandName"/> 의 캡션을 쓴다.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>토글 아이템의 눌림 상태.</summary>
    property Checked: Boolean read FChecked write SetChecked default False;
    /// <summary><c>rikGallery</c> 에서 고른 선택지의 인덱스.</summary>
    property ChoiceIndex: Integer read FChoiceIndex write SetChoiceIndex default -1;
    /// <summary><c>rikGallery</c> 가 늘어놓을 선택지들.</summary>
    property Choices: TStrings read FChoices write SetChoices;
    /// <summary>
    ///   연결할 명령 이름(<c>TCommandManager</c> 기준). 캡션·아이콘·활성·체크를 위임한다.
    /// </summary>
    /// <remarks>
    ///   주의: 명령을 연결해도 <see cref="OnClick"/> 은 <b>그대로 발생한다</b> — 명령은
    ///   <c>OnClick</c> 을 대신하는 것이 아니라 그 앞에 하나 더 놓이는 것이다.
    ///   같은 일을 두 번 시키지 않으려면 한쪽만 채운다
    ///   (자세한 계약은 <see cref="TRibbon.ExecuteItem"/> 참조).
    /// </remarks>
    property CommandName: string read FCommandName write SetCommandName;
    /// <summary><c>rikControl</c> 일 때 얹을 컨트롤.</summary>
    property Control: TControl read FControl write SetControl;
    /// <summary><c>rikControl</c> 의 폭(96DPI 논리값). 0 이면 컨트롤의 현재 폭.</summary>
    property ControlWidth: Integer read FControlWidth write SetControlWidth default 0;
    /// <summary><c>rikGallery</c> 의 한 칸 폭(96DPI 논리값). 0 이면 기본 폭.</summary>
    /// <remarks>칸을 직접 그릴 때(<see cref="TRibbon.OnDrawGalleryCell"/>) 미리보기가 들어갈 만큼 넓힌다.</remarks>
    property CellWidth: Integer read FCellWidth write SetCellWidth default 0;
    /// <summary>
    ///   <c>rikDropdown</c> / <c>rikSplit</c> 이 펼칠 메뉴.
    /// </summary>
    /// <remarks>
    ///   지정하지 않으면 <see cref="Choices"/> 로 메뉴를 만들고, 그것도 비어 있으면
    ///   리본의 <c>OnItemDropdown</c> 이벤트만 발생한다. 셋 다 없으면 아무 일도 없다.
    /// </remarks>
    property DropdownMenu: TPopupMenu read FDropdownMenu write SetDropdownMenu;
    /// <summary>
    ///   큰 툴팁의 본문. 비우면 제목만 있는 한 줄짜리 툴팁이 뜬다.
    /// </summary>
    /// <remarks>
    ///   주의: Office 의 툴팁은 '제목 + 설명 + 단축키' 세 줄이다. 이름만 다시 보여 주는
    ///   툴팁은 정보가 없다 — 무엇을 하는 명령인지가 설명에 들어가야 한다.
    /// </remarks>
    property Description: string read FDescription write SetDescription;
    /// <summary>활성 여부. 명령이 비활성이면 이 값과 무관하게 비활성이다.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>툴팁 제목으로 쓸 글. 비우면 캡션을 쓴다.</summary>
    property Hint: string read FHint write SetHint;
    /// <summary>SVG 아이콘 이름(전역 레지스트리 키).</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>리본의 <c>Images</c> 안 인덱스. 지정하면 <see cref="IconName"/> 보다 우선.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>Alt 로 탐색할 때 이 아이템에 배지로 뜨는 글자.</summary>
    property KeyTip: string read FKeyTip write SetKeyTip;
    /// <summary>아이템 종류.</summary>
    property Kind: TRibbonItemKind read FKind write SetKind default rikButton;
    /// <summary>큰 툴팁 오른쪽에 적을 단축키 표기(예: <c>'Ctrl+V'</c>).</summary>
    property ShortcutText: string read FShortcutText write SetShortcutText;
    /// <summary>원하는 크기. 폭이 모자라면 리본이 더 낮출 수 있다.</summary>
    property Size: TRibbonItemSize read FSize write SetSize default risMedium;
    /// <summary>보이기 여부.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;

    /// <summary>눌렸을 때. 명령을 연결했으면 명령이 먼저 실행되고, 그다음 이것이 발생한다.</summary>
    /// <remarks>
    ///   주의: <see cref="CommandName"/> 이 있어도 <b>건너뛰지 않는다</b> — "공통 동작 +
    ///   이 자리에서만 더 하는 일" 을 함께 쓸 수 있다
    ///   (자세한 계약은 <see cref="TRibbon.ExecuteItem"/> 참조).
    /// </remarks>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>그룹 안의 아이템 목록.</summary>
  TRibbonItems = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TRibbonItem;
    procedure SetItem(AIndex: Integer; AValue: TRibbonItem);
  protected
    /// <summary>이 컬렉션을 품은 리본. 없으면 <c>nil</c>.</summary>
    /// <remarks>
    ///   주의: 소유자를 직접 묻는다 — <c>Items[0].Ribbon</c> 처럼 <b>0번 항목을
    ///   경유</b>하면 <c>Count &gt; 0</c> 가드가 필요해져
    ///   <b>마지막 항목을 지울 때 화면이 갱신되지 않는다</b>. 컬렉션은 자기 소유자를
    ///   알고 있으므로 항목 개수와 무관하게 리본을 찾을 수 있다.
    /// </remarks>
    /// <returns>소유 리본. 아직 붙지 않았으면 <c>nil</c>.</returns>
    function  OwnerRibbon: TRibbon;
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>아이템을 하나 추가한다.</summary>
    /// <returns>추가된 아이템.</returns>
    function Add: TRibbonItem;
    /// <summary>캡션·아이콘·크기를 지정해 단추를 추가한다.</summary>
    /// <param name="ACaption">캡션.</param>
    /// <param name="AIconName">SVG 아이콘 이름.</param>
    /// <param name="ASize">원하는 크기.</param>
    /// <returns>추가된 아이템.</returns>
    function AddButton(const ACaption, AIconName: string;
      ASize: TRibbonItemSize = risMedium): TRibbonItem;
    /// <summary>구분선을 추가한다.</summary>
    /// <returns>추가된 아이템.</returns>
    function AddSeparator: TRibbonItem;

    /// <summary>인덱스로 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TRibbonItem read GetItem write SetItem; default;
  end;

  /// <summary>탭 안의 명령 묶음. 캡션이 아래에 붙고, 폭이 모자라면 단계적으로 줄어든다.</summary>
  TRibbonGroup = class(TCollectionItem)
  private
    FCaption: string;
    FIconName: string;
    FItems: TRibbonItems;
    FKeyTip: string;
    FShowLauncher: Boolean;
    FLauncherKeyTip: string;
    FShrinkPriority: Integer;
    FVisible: Boolean;

    FOnLauncherClick: TNotifyEvent;

    { 배치 결과. }
    FBounds: TRect;
    FLauncherRect: TRect;
    FState: TRibbonGroupState;
    procedure SetKeyTip(const AValue: string);

    function  GetRibbon: TRibbon;
    function  GetTab: TRibbonTab;
    procedure SetCaption(const AValue: string);
    procedure SetIconName(const AValue: string);
    procedure SetItems(AValue: TRibbonItems);
    procedure SetShowLauncher(AValue: Boolean);
    procedure SetShrinkPriority(AValue: Integer);
    procedure SetVisible(AValue: Boolean);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>이 그룹을 담은 탭.</summary>
    property Tab: TRibbonTab read GetTab;
    /// <summary>이 그룹이 속한 리본.</summary>
    property Ribbon: TRibbon read GetRibbon;
    /// <summary>마지막 배치에서 그룹이 차지한 사각형.</summary>
    property Bounds: TRect read FBounds;
    /// <summary>마지막 배치에서 정해진 축소 단계.</summary>
    property State: TRibbonGroupState read FState;
  published
    /// <summary>그룹 아래에 적히는 이름.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>접혔을 때(<c>rgsCollapsed</c>) 대표로 보여 줄 아이콘.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>하위 항목. 폼 디자이너의 컬렉션 편집기에서 편집합니다.</summary>
    property Items: TRibbonItems read FItems write SetItems;
    /// <summary>Alt 탐색용 배지 글자.</summary>
    property KeyTip: string read FKeyTip write SetKeyTip;
    /// <summary>True 면 그룹 오른쪽 아래에 대화상자 런처(작은 화살표)를 그린다.</summary>
    property ShowLauncher: Boolean read FShowLauncher write SetShowLauncher default False;
    /// <summary>대화상자 런처의 키팁(Office 의 'FN', 'PG' 같은 것).</summary>
    property LauncherKeyTip: string read FLauncherKeyTip write FLauncherKeyTip;
    /// <summary>
    ///   폭이 모자랄 때 줄어드는 차례. 값이 큰 그룹부터 줄고, 같으면 오른쪽 그룹부터 준다(Word 의 '단락이 스타일보다 먼저' 같은 차례를 낸다).
    /// </summary>
    property ShrinkPriority: Integer read FShrinkPriority write SetShrinkPriority default 0;
    /// <summary>보이기 여부.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;

    /// <summary>대화상자 런처를 눌렀을 때.</summary>
    property OnLauncherClick: TNotifyEvent read FOnLauncherClick write FOnLauncherClick;
  end;

  /// <summary>탭 안의 그룹 목록.</summary>
  TRibbonGroups = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TRibbonGroup;
    procedure SetItem(AIndex: Integer; AValue: TRibbonGroup);
  protected
    /// <summary>이 컬렉션을 품은 리본. 없으면 <c>nil</c>.</summary>
    /// <returns>소유 리본. 아직 붙지 않았으면 <c>nil</c>.</returns>
    function  OwnerRibbon: TRibbon;
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>그룹을 하나 추가한다.</summary>
    /// <param name="ACaption">그룹 이름.</param>
    /// <returns>추가된 그룹.</returns>
    function Add(const ACaption: string = ''): TRibbonGroup;

    /// <summary>인덱스로 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TRibbonGroup read GetItem write SetItem; default;
  end;

  /// <summary>리본의 탭 하나.</summary>
  TRibbonTab = class(TCollectionItem)
  private
    FCaption: string;
    FContextColor: TColor;
    FContextName: string;
    FGroups: TRibbonGroups;
    FKeyTip: string;
    FVisible: Boolean;

    { 배치 결과. }
    FTabRect: TRect;
    procedure SetKeyTip(const AValue: string);

    function  GetRibbon: TRibbon;
    procedure SetCaption(const AValue: string);
    procedure SetContextColor(AValue: TColor);
    procedure SetContextName(const AValue: string);
    procedure SetGroups(AValue: TRibbonGroups);
    procedure SetVisible(AValue: Boolean);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>이 탭이 속한 리본.</summary>
    property Ribbon: TRibbon read GetRibbon;
    /// <summary>마지막 배치에서 탭 머리가 차지한 사각형.</summary>
    property TabRect: TRect read FTabRect;
  published
    /// <summary>탭 머리에 적히는 이름.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   컨텍스트 탭 묶음의 이름. 비어 있지 않으면 <b>컨텍스트 탭</b>이 되어
    ///   탭 머리 위에 같은 이름끼리 묶인 색 띠가 얹힌다.
    /// </summary>
    /// <remarks>
    ///   표를 고르면 '표 도구'가 나타나는 식으로 쓴다 — 상황에 따라
    ///   <see cref="Visible"/> 를 켜고 끄면 된다.
    /// </remarks>
    property ContextName: string read FContextName write SetContextName;
    /// <summary>컨텍스트 띠의 색. <c>clNone</c> 이면 테마 강조색.</summary>
    property ContextColor: TColor read FContextColor write SetContextColor default clNone;
    /// <summary>이 탭의 그룹들.</summary>
    property Groups: TRibbonGroups read FGroups write SetGroups;
    /// <summary>Alt 탐색용 배지 글자.</summary>
    property KeyTip: string read FKeyTip write SetKeyTip;
    /// <summary>보이기 여부. 컨텍스트 탭은 이 값으로 나타났다 사라진다.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>리본의 탭 목록.</summary>
  TRibbonTabs = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TRibbonTab;
    procedure SetItem(AIndex: Integer; AValue: TRibbonTab);
  protected
    /// <summary>이 컬렉션을 품은 리본. 없으면 <c>nil</c>.</summary>
    /// <returns>소유 리본. 아직 붙지 않았으면 <c>nil</c>.</returns>
    function  OwnerRibbon: TRibbon;
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>탭을 하나 추가한다.</summary>
    /// <param name="ACaption">탭 이름.</param>
    /// <returns>추가된 탭.</returns>
    function Add(const ACaption: string = ''): TRibbonTab;

    /// <summary>인덱스로 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TRibbonTab read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   리본 — 탭·그룹·아이템으로 명령을 늘어놓고, <b>폭이 줄면 그룹이 단계적으로 몸을 줄인다.</b>
  /// </summary>
  /// <remarks>
  ///   <code>
  ///   var LTab := Ribbon.Tabs.Add('홈');
  ///   var LGrp := LTab.Groups.Add('클립보드');
  ///   LGrp.Items.AddButton('붙여넣기', 'clipboard', risLarge);
  ///   LGrp.Items.AddButton('잘라내기', 'scissors', risMedium);
  ///   LGrp.ShowLauncher := True;
  ///   </code>
  ///   <para>주의: <c>Align</c> 은 <c>alTop</c> 으로 두고 높이는 리본이 정한다 —
  ///   탭 줄·그룹 영역·컨텍스트 띠가 켜지고 꺼짐에 따라 필요한 높이가 달라진다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TRibbon = class(TCustomControl, IAccessibleControl)
  public
    /// <summary>False — 값을 넣는 칸이 아니라 Enter 로 칸을 옮길 때 지나친다.</summary>
    function TakesEntry: Boolean; override;
  private
    FActiveTabIndex: Integer;
    FApplicationCaption: string;
    FApplicationKeyTip: string;
    FBackstage: TBackstage;
    FGroupHeight: Integer;
    FImages: TImageList;
    FMinimized: Boolean;
    FQuickAccess: TRibbonItems;
    FShowApplicationButton: Boolean;
    FShowQuickAccess: Boolean;
    { 빠른 실행 도구 모음을 제목 표시줄에 올린다(Office). 올린 단추와 그 원래 아이템을 나란히 쥔다. }
    FQuickAccessInTitleBar: Boolean;
    FCaptionQatButtons: System.Classes.TList;   { TCaptionButtonItem }
    FCaptionQatItems: System.Classes.TList;     { TRibbonItem }
    FCaptionQatStale: Boolean;
    FTabs: TRibbonTabs;

    FOnApplicationClick: TNotifyEvent;
    FOnGroupLauncherClick: TRibbonGroupEvent;
    FOnItemClick: TRibbonItemEvent;
    FOnItemDropdown: TRibbonItemEvent;
    FOnTabChange: TNotifyEvent;
    FOnDrawGalleryCell: TRibbonDrawGalleryCellEvent;

    { 배치 결과 — 그리기·히트 테스트가 공유한다. }
    FAppRect: TRect;
    FContextBandRect: TRect;
    FGroupAreaRect: TRect;
    FLayoutValid: Boolean;
    FMinButtonRect: TRect;
    FQatCustomRect: TRect;
    FQatRect: TRect;
    FTabStripRect: TRect;

    { 상호작용 상태. }
    FHotGroup: TRibbonGroup;
    { 마우스가 런처 단추 위에 있는 그룹 }
    FHotLauncher: TRibbonGroup;
    { 탭을 누르기 전에 접혀 있었는지 — 첫 누름이 잠시 펼치므로 두 번 누르기는 이것으로 판단한다 }
    FTabPressMinimized: Boolean;
    FHotItem: TRibbonItem;
    FHotTab: Integer;
    FPressedItem: TRibbonItem;
    { 주의: 키보드 포커스가 앉은 아이템. nil 이면 <b>탭 줄</b>에 있다(리본에 포커스가 있는 동안).
      hot(마우스)과 <b>따로</b> 둔다 — 마우스가 지나가도 키보드 자리는 움직이지 않아야 한다. }
    FKeyItem: TRibbonItem;
    { 이번에 그릴 색 — 테마의 'ribbon.*' 토큰 위에 스타일시트의 부분 색(::tab, ::card, ::item, ::group)을 얹은 것 }
    FColors: array[TRibbonColor] of TColor;
    FColorsReady: Boolean;
    { 키보드로 다루는 중인가 — 마우스로 누른 탭에는 포커스 사각을 그리지 않는다(Word 와 같다) }
    FKeyboardActive: Boolean;
    { ExecuteItem 이 지금 돌리고 있는 항목. 콜백이 그 항목을 지우면 ItemRemoved 가 nil 로 내린다. }
    FExecutingItem: TRibbonItem;
    { 마지막 마우스 자리 — 갤러리 단추처럼 '아이템 안의 어느 조각'을 강조할 때 쓴다. }
    FMouseX: Integer;
    FMouseY: Integer;

    { Alt 를 단독으로 눌렀는지 — 다른 키가 끼면 취소된다(Alt+Tab 등에서 배지가 뜨지 않게). }
    FAltAlone: Boolean;

    { 주의: 키팁 2단계 — Alt→탭 글자를 받으면 그 탭으로 '들어가서' 다음 글자를
      아이템 키팁으로 해석한다. -1 이면 1단계(탭 선택 단계). }
    FKeyTipTab: Integer;
    FKeyTipStage: TRibbonKeyTipStage;
    { 접힌 리본에서 탭을 눌러 잠시만 펼친 상태. 실행하거나 밖을 누르면 도로 접힌다. }
    FTempExpanded: Boolean;
    { 잠시 펼치느라 Align 을 alNone 으로 바꿔 두었는지(되돌릴 때 필요). }
    FFloatRestore: Boolean;
    { 드롭다운 팝업이 떠 있는 동안 세는 깊이 — 그 사이의 클릭은 '바깥'이 아니다. }
    FPopupDepth: Integer;

    { 접힌 그룹을 눌러 띄운 판(Office: 그룹 전체가 그대로 뜬다). 판은 이 클래스의 또 한 벌이고
      그룹 하나만 그린다: 판 쪽에는 FPopupOwner(원래 리본)·FPopupGroup(보여 줄 그룹)이,
      원래 리본에는 FGroupPopup(떠 있는 판)이 채워진다. 그룹과 아이템은 복사하지 않고 원래 것을 쓴다. }
    FPopupOwner: TRibbon;
    FPopupGroup: TRibbonGroup;
    FPopupBounds: TRect;
    FPopupLauncherRect: TRect;
    FGroupPopup: TRibbon;
    FGroupPopupWindow: TWinControl;
    { 판에서 고른 아이템 — 판이 닫힌 뒤에 실행한다(처리기가 대화상자를 띄워도 판의 루프 안이 아니게). }
    FPendingItem: TRibbonItem;
    { 갤러리를 펼친 판(Office: 선택지 전부가 격자로 뜬다). 판은 이 클래스의 또 한 벌이고 격자만 그린다:
      판 쪽에는 FPopupOwner·FPopupGallery(펼친 갤러리)·FGalleryHot(마우스·키보드가 있는 칸)이,
      연 쪽에는 FGalleryWindow(떠 있는 판)·FPendingChoice(판에서 고른 칸)가 채워진다. }
    FPopupGallery: TRibbonItem;
    FGalleryHot: Integer;
    { 판이 넘길 때 맨 위에 보이는 줄 }
    FGalleryPanelTop: Integer;
    { 주인 쪽: 지금 펼쳐 둔 갤러리 판(휠을 넘겨준다) }
    FGalleryPanel: TRibbon;
    FGalleryWindow: TWinControl;
    FPendingChoice: Integer;
    { 키팁으로 지금까지 친 글자(여러 글자 키팁: 'ZC', 'JT'). }
    FKeyTipTyped: string;
    { 탭 줄의 키팁 — 판을 그린 뒤에 얹으려고 모아 둔다 }
    FTabKeyTipRects: TArray<TRect>;
    FTabKeyTipTexts: TArray<string>;
    { 접힌 리본은 탭 줄이 전부라 배지의 아래 절반이 놓일 자리가 없다. 그때만 폼 위에 얹는 층이 대신 그린다 }
    FKeyTipLayer: TGraphicControl;
    FKeyTipLayerWanted: Boolean;
    FAlive: IAliveToken;

    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure CMDialogChar(var AMsg: TCMDialogChar); message CM_DIALOGCHAR;

    function  GetActiveTab: TRibbonTab;
    procedure SetActiveTabIndex(AValue: Integer);
    procedure SetApplicationCaption(const AValue: string);
    function  DisplayApplicationCaption: string;
    procedure SetBackstage(AValue: TBackstage);
    procedure SetGroupHeight(AValue: Integer);
    procedure SetImages(AValue: TImageList);
    procedure SetMinimized(AValue: Boolean);
    procedure SetQuickAccess(AValue: TRibbonItems);
    procedure SetShowApplicationButton(AValue: Boolean);
    procedure SetShowQuickAccess(AValue: Boolean);
    procedure SetQuickAccessInTitleBar(AValue: Boolean);
    /// <summary>캡션 단추를 그릴 수 있는 폼(TFramelessForm) — 디자인 중이거나 다른 폼이면 nil.</summary>
    function  CaptionHost: TFramelessForm;
    /// <summary>빠른 실행 도구 모음이 지금 제목 표시줄에 올라가 있는가.</summary>
    function  QuickAccessMerged: Boolean;
    /// <summary>리본 안에 빠른 실행 도구 모음 줄이 있는가.</summary>
    function  QuickAccessRowShown: Boolean;
    /// <summary>제목 표시줄의 단추를 빠른 실행 도구 모음에 맞춘다(리본이 올린 것만 건드린다).</summary>
    procedure SyncCaptionQuickAccess;
    procedure RemoveCaptionQuickAccess;
    procedure CaptionQuickAccessClick(ASender: TObject);
    procedure CaptionCustomizeClick(ASender: TObject);
    /// <summary>백스테이지가 열리거나 닫혔다 — 제목 표시줄은 남기고 그 위의 빠른 실행 단추는 가린다.</summary>
    procedure BackstageOpenChange(ASender: TObject);
    procedure SetTabs(AValue: TRibbonTabs);

    function  ScF(AValue: Single): Single;

    { --- 컬렉션이 알려 오는 삭제 --- }
    /// <summary>아이템이 해제되기 직전에 컬렉션이 부른다 — 그것을 가리키던 상태를 끊는다.</summary>
    /// <remarks>
    ///   주의: <b>이 통보가 없어서 해제된 객체를 역참조했다.</b> <c>FHotItem</c> ·
    ///   <c>FPressedItem</c> 은 마우스 경로에서만 지워졌는데, 마우스가 아이템 위에 있는
    ///   채로 그것을 코드로 지우면(갤러리 항목 제거·명령에 따른 탭 재구성·
    ///   <c>OnItemClick</c> 안에서의 자기 삭제) 다음 <c>MouseMove</c> 가
    ///   <c>FHotItem.Kind</c> 를 읽었다. <c>Assigned</c> 는 해제된 포인터를 걸러내지 못한다.
    /// </remarks>
    /// <param name="AItem">해제되는 아이템.</param>
    procedure ItemRemoved(AItem: TRibbonItem); virtual;
    /// <summary>그룹이 해제되기 직전에 컬렉션이 부른다 — 그것을 가리키던 상태를 끊는다.</summary>
    /// <param name="AGroup">해제되는 그룹.</param>
    procedure GroupRemoved(AGroup: TRibbonGroup); virtual;
    /// <summary>탭 목록이 바뀐 뒤 활성 탭 번호를 범위 안으로 되돌린다.</summary>
    /// <remarks>
    ///   주의: 탭을 지우면 <c>FActiveTabIndex</c> 가 범위를 벗어난 채 남아
    ///   <see cref="TRibbon.ActiveTab"/> 이 <c>nil</c> 이 됐다 — AV 는 나지 않지만
    ///   <b>리본 본문이 통째로 비었다</b>. 세터는 clamp 하는데 삭제 경로가 세터를
    ///   거치지 않는 것이 원인이었다.
    /// </remarks>
    procedure ValidateActiveTab; virtual;

    { --- 배치 --- }
    procedure Relayout;
    procedure LayoutTabStrip;
    procedure LayoutGroups;
    /// <summary>
    ///   지금 보이지 않는 탭(과 접힌 상태의 모든 탭)의 아이템 자리를 비우고,
    ///   얹은 컨트롤을 숨긴다.
    /// </summary>
    procedure HideInactiveItems;
    function  MeasureGroup(AGroup: TRibbonGroup; AState: TRibbonGroupState): Integer;
    procedure PlaceGroupItems(AGroup: TRibbonGroup; const ARect: TRect);
    function  MeasureItem(AItem: TRibbonItem; ASize: TRibbonItemSize): Integer;
    function  HasContextTabs: Boolean;
    /// <summary>탭이 나타나거나 사라져 필요한 높이가 달라졌으면 맞춘다(컨텍스트 띠).</summary>
    procedure AdjustHeight;
    /// <summary>지금 그리고 누를 수 있는 그룹들 — 보이는 탭의 것, 접힌 그룹의 판에서는 그 그룹 하나.</summary>
    function  ShownGroups: TArray<TRibbonGroup>;
    function  GroupBounds(AGroup: TRibbonGroup): TRect;
    function  GroupLauncher(AGroup: TRibbonGroup): TRect;
    function  GroupState(AGroup: TRibbonGroup): TRibbonGroupState;
    /// <summary>그 축소 단계에서 아이템이 갖는 크기.</summary>
    function  SizeInState(AItem: TRibbonItem; AState: TRibbonGroupState): TRibbonItemSize;
    /// <summary>그룹의 대화상자 런처를 누른 것과 같다.</summary>
    procedure LauncherClick(AGroup: TRibbonGroup);
    /// <summary>이벤트를 가진 리본 — 접힌 그룹의 판에서는 원래 리본.</summary>
    function  EventRibbon: TRibbon;
    function  TabFontSize: Integer;
    function  GalleryCellWidth(AItem: TRibbonItem): Integer;
    /// <summary>갤러리의 한 칸(문단 미리보기와 이름)을 그린다 — 리본 안의 칸과 펼친 판의 칸이 같다.</summary>
    procedure PaintGalleryCell(const ACell: TRect; AItem: TRibbonItem; AChoice: Integer; AHot: Boolean);
    /// <summary>펼친 갤러리 판에서 그 칸의 자리.</summary>
    function  GalleryPanelCell(AChoice: Integer): TRect;
    function  GalleryPanelCellAt(AX, AY: Integer): Integer;
    procedure PaintGalleryPanel;
    function  GalleryPanelRows: Integer;
    /// <summary>판을 넘겨 그 칸이 보이게 한다.</summary>
    procedure ShowGalleryPanelCell(AChoice: Integer);
    /// <summary>펼친 갤러리 판에서 칸을 골랐다 — 판을 닫고 연 쪽이 실행한다.</summary>
    procedure PickGalleryPanelCell(AChoice: Integer);
    /// <summary>
    ///   창의 어디에 포커스가 있든 리본이 먼저 보는 키(Alt 단독 = 키팁, 키팁 글자, Ctrl+F1).
    ///   True 면 그 키는 여기서 끝난다.
    /// </summary>
    function  HookKey(AKey: Word; ADown, ARepeat: Boolean): Boolean;
    /// <summary>떠 있는 접힌 그룹의 판을 닫는다(없으면 아무 일도 없다).</summary>
    procedure CloseGroupPopup;

    { --- 렌더 --- }
    /// <summary>테마와 스타일시트에서 색을 다시 읽는다 — 그릴 때마다 한 번.</summary>
    procedure ResolveColors;
    function  ColorOf(AColor: TRibbonColor): TColor;
    procedure PaintTabStrip;
    procedure PaintMinimizeButton;
    procedure PaintContextBand;
    procedure PaintQuickAccess;
    procedure PaintGroupArea;
    procedure PaintGroup(AGroup: TRibbonGroup);
    procedure PaintItem(AItem: TRibbonItem; AGroup: TRibbonGroup);
    function KeyTipShown(const AText: string; AStage: TRibbonKeyTipStage): Boolean;
    procedure PaintKeyTip(const ARect: TRect; const AText: string;
      AStage: TRibbonKeyTipStage);
    procedure DrawKeyTipBox(ACanvas: TD2DCanvas; const ARect: TRect; const AText: string; AOnBottomEdge: Boolean);
    procedure SyncKeyTipLayer;
    procedure AddTabKeyTip(const ARect: TRect; const AText: string);
    procedure PaintTabKeyTips;

    { --- 동작 --- }
    function  BuildItemHint(AItem: TRibbonItem): string;
    /// <summary>화면 리더에 줄 보충 설명 — 큰 툴팁이 이름 말고 더 알려 줄 것(단축키·설명)이 있을 때만.</summary>
    function  UIAItemHelp(AItem: TRibbonItem): string;
    /// <summary>
    ///   접힌 리본을 <b>본문 위에 떠 있는 판으로</b> 잠시 펼친다(Office 관례).
    /// </summary>
    procedure BeginTempExpand;
    procedure CollapseTemporary;
    /// <summary>
    ///   전환 동안 부모의 <b>재도색을 아예 멈춘다</b>. 반드시 <see cref="EndLayoutFreeze"/>
    ///   와 짝지어 쓴다.
    /// </summary>
    /// <remarks>
    ///   주의: 리본이 <b>줄어들 때만</b> 검게 번쩍인 이유는, 줄어드는 쪽에서만 '아무도 아직
    ///   칠하지 않은 영역' 이 생기기 때문이다(커질 때는 리본이 그 자리를 직접 칠한다).
    ///   전환이 끝난 뒤 다시 그리게 해서는 늦다 — 재배치 중의 <c>SetWindowPos</c> 가
    ///   그 중간 상태를 이미 화면에 올린다. DWM 합성 타이밍에 따라 올라가기도 하고 아니기도
    ///   해서 <b>어떤 때는 깜빡이고 어떤 때는 안 깜빡였다</b>.
    ///   그래서 중간 프레임이 <b>생기지 않게</b> 막고, 끝난 뒤 한 번만 그린다
    ///   (<c>TErdViewer</c>·<c>TPageControl</c> 이 쓰는 것과 같은 관용구).
    /// </remarks>
    procedure BeginLayoutFreeze;
    /// <summary>재도색을 다시 켜고 부모·형제를 한 번에 동기 재도색한다.</summary>
    procedure EndLayoutFreeze;
    /// <summary>
    ///   떠 있는 리본 <b>바깥</b>을 눌렀으면 도로 접는다. 마우스 훅이 부른다.
    /// </summary>
    /// <param name="AScreenPt">눌린 화면 좌표.</param>
    procedure CollapseIfOutside(const AScreenPt: TPoint);
    /// <summary>아이템 하나를 실행한다 — 명령·아이템 이벤트·리본 이벤트를 <b>모두</b> 부른다.</summary>
    /// <remarks>
    ///   <para>주의: <b>실행 통로는 셋이고 서로를 막지 않는다.</b> 순서는 아래와 같다.</para>
    ///   <para>1. <see cref="TRibbonItem.CommandName"/> 이 가리키는 명령 —
    ///   앱 전역에서 뜻이 같은 동작.<br/>
    ///   2. <see cref="TRibbonItem.OnClick"/> — <b>이 아이템에만</b> 있는 처리.<br/>
    ///   3. <see cref="TRibbon.OnItemClick"/> — 어느 아이템이 눌렸든 지나가는 자리
    ///   (로깅·통계 등).</para>
    ///   <para>주의: <b>명령이 붙어 있어도 <c>OnClick</c> 을 건너뛰지 않는다.</b> 건너뛰면
    ///   <c>CommandName</c> 을 채우는 순간 <c>OnClick</c> 이 <b>조용히 죽은 코드</b>가 된다 —
    ///   컴파일도 통과하고 화면도 멀쩡한데 하던 일만 사라지므로 알아채기가 대단히 어렵다.
    ///   둘을 함께 채우는 것은 마이그레이션 중에 자연스럽고, "공통 동작 + 이 자리에서만
    ///   더 하는 일" 이라는 조합 자체가 쓸모 있다. <b>같은 일을 두 번 시키고 싶지 않으면
    ///   한쪽만 채운다</b> — 컨트롤은 그것을 대신 판단하지 않는다.</para>
    ///   <para>토글(<c>rikToggle</c>)의 체크 상태는 명령이 있으면 <b>명령이 갖는다</b> —
    ///   컨트롤이 먼저 뒤집으면 명령의 상태와 어긋난다.</para>
    /// </remarks>
    /// <param name="AItem">실행할 아이템. <c>nil</c> 이거나 비활성이면 아무 일도 하지 않는다.</param>
    /// <summary>지금 탭에서 <b>키보드로 갈 수 있는</b> 아이템을 화면 순서대로 모은다.</summary>
    /// <remarks>
    ///   주의: <b>그릴 때와 같은 조건으로 거른다</b> — 배치되지 않았거나(<c>Bounds</c> 가 비었거나)
    ///   숨겨졌거나 비활성인 것, 구분선은 뺀다. 얹은 컨트롤(<c>rikControl</c>)도 뺀다 —
    ///   그 컨트롤이 스스로 포커스를 받으므로 리본이 대신 잡으면 두 겹이 된다.
    ///   화면에 없는 것에 포커스가 가면 <b>어디에 있는지 알 수 없게 된다.</b>
    /// </remarks>
    /// <returns>화면 순서(그룹 → 아이템)대로 늘어놓은 배열. 없으면 빈 배열.</returns>
    function  KeyItems: TArray<TRibbonItem>;
    /// <summary>키보드 자리를 <paramref name="ADelta"/> 만큼 옮긴다.</summary>
    /// <param name="ADelta">+1 다음, -1 이전.</param>
    procedure MoveKeyItem(ADelta: Integer);
    /// <summary>위·아래 줄의 아이템으로 옮긴다. 그 방향에 아이템이 없으면 False.</summary>
    function  MoveKeyItemVertical(ADown: Boolean): Boolean;
    /// <summary>애플리케이션 단추를 누른 것과 같다.</summary>
    procedure ApplicationButtonClick;
    function  IsApplicationKeyTipStored: Boolean;
    /// <summary>키보드 자리를 지정 아이템으로 옮기고 다시 그린다.</summary>
    /// <param name="AItem">앉힐 아이템. <c>nil</c> 이면 탭 줄로 올라간다.</param>
    procedure SetKeyItem(AItem: TRibbonItem);
    /// <summary>좌표 없이 아이템을 활성화한다 — 키보드·접근성이 쓰는 기본 동작.</summary>
    /// <remarks>
    ///   주의: 마우스는 <b>아이템 안 어디를</b> 눌렀는지까지 보고 갈라지지만(갤러리 칸,
    ///   split 의 화살표) 키보드에는 그 좌표가 없다. 여기서는 <b>주 동작</b>을 고른다 —
    ///   메뉴를 여는 것이 본업인 종류만 펼치고 나머지는 실행한다.
    ///   펼침을 명시적으로 원하면 Alt+↓ 또는 F4 를 쓴다.
    /// </remarks>
    /// <param name="AItem">활성화할 아이템. <c>nil</c> 이거나 비활성이면 아무 일도 없다.</param>
    procedure ActivateItem(AItem: TRibbonItem);
    procedure ExecuteItem(AItem: TRibbonItem);
    { a menu item's handler for one item. Made in a routine, not in the loop that fills the menu: the loop's variables,
      inline ones too, are one for all its passes }
    function ExecuteHandler(AItem: TRibbonItem; AChoiceIndex: Integer = -1): TNotifyProc;
    function ToggleHandler(AItem: TRibbonItem): TNotifyProc;
    function  GalleryCellAt(AItem: TRibbonItem; AX: Integer): Integer;
    /// <summary>
    ///   갤러리 오른쪽 단추 띠(▲▼⌄)가 차지하는 영역. 갤러리가 아니면 빈 사각형.
    /// </summary>
    function  GalleryButtonStrip(AItem: TRibbonItem): TRect;
    /// <summary>
    ///   좌표가 갤러리의 어느 단추 위인지. 0=위로, 1=아래로, 2=펼침, -1=아님.
    /// </summary>
    function  GalleryButtonAt(AItem: TRibbonItem; AX, AY: Integer): Integer;
    /// <summary>갤러리를 좌우로 굴린다(칸 하나씩).</summary>
    /// <param name="AItem">대상 갤러리 아이템.</param>
    /// <param name="ADelta">-1=왼쪽, +1=오른쪽.</param>
    procedure ScrollGallery(AItem: TRibbonItem; ADelta: Integer);
    procedure ShowGalleryDropdown(AItem: TRibbonItem);
    procedure ShowGroupDropdown(AGroup: TRibbonGroup; AKeyTips: Boolean = False);
    /// <summary>QAT 오른쪽 끝 '사용자 지정' 메뉴를 펼친다.</summary>
    procedure ShowQuickAccessMenu;
    /// <summary>
    ///   메뉴를 띄우되 그동안 <c>FPopupDepth</c> 를 올려 둔다 — 떠 있는 리본이
    ///   메뉴 클릭을 '바깥 클릭' 으로 오해해 먼저 접히는 것을 막는다.
    /// </summary>
    /// <param name="AMenu">띄울 메뉴.</param>
    /// <param name="AX">화면 X.</param>
    /// <param name="AY">화면 Y.</param>
    procedure PopupMenuAt(AMenu: TPopupMenu; AX, AY: Integer);
    /// <summary>
    ///   아이템의 드롭다운을 펼친다. <c>DropdownMenu</c> → <c>Choices</c> →
    ///   <c>OnItemDropdown</c> 순으로 찾아 첫 번째로 있는 것을 쓴다.
    /// </summary>
    procedure ShowItemDropdown(AItem: TRibbonItem);
    /// <summary>
    ///   split 단추에서 <b>화살표 쪽</b>이 차지하는 영역. split 이 아니면 빈 사각형.
    /// </summary>
    /// <remarks>
    ///   주의: 큰 단추는 아래 띠, 작은/보통 단추는 오른쪽 띠다 — Office 와 같다.
    ///   본문과 화살표가 서로 다른 동작을 하므로 두 영역은 반드시 나뉘어야 한다.
    /// </remarks>
    function  SplitArrowRect(AItem: TRibbonItem): TRect;

    { --- UIA(접근성) 보조 --- }
    /// <summary>UIA 요소 Id 로 아이템을 되찾는다. 못 찾으면 nil.</summary>
    function  UIAItemById(AId: Integer): TRibbonItem;
    /// <summary>UIA 요소 Id 로 (접힌) 그룹을 되찾는다. 못 찾으면 nil.</summary>
    function  UIAGroupById(AId: Integer): TRibbonGroup;
    /// <summary>클라이언트 사각형을 화면 좌표로 옮긴다(UIA 는 화면 좌표를 쓴다).</summary>
    function  UIAScreenRect(const ARect: TRect): TRect;
    function  IsQuickAccessStored: Boolean;
    function  IsTabsStored: Boolean;
  protected
    /// <summary>디자인 중 그 점의 탭·단추.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>디자인 중 탭을 누르면 그것으로 넘긴다.</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    procedure DblClick; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
      AMousePos: TPoint): Boolean; override;
    procedure DoContextPopup(AMousePos: TPoint; var AHandled: Boolean); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Loaded; override;
    procedure Resize; override;
    /// <summary>글꼴·배율이 바뀌어 <b>글자 폭이 달라졌을 때</b> 배치를 버린다.</summary>
    /// <remarks>
    ///   주의: 리본은 항목·그룹 폭을 <c>MeasureItem</c>/<c>MeasureGroup</c> 으로 <b>재서
    ///   들고 있다</b>(<c>FLayoutValid</c>). 조상의 기본 구현은 다시 그리기만 하므로,
    ///   이 훅을 세우지 않으면 글꼴이 바뀌어도 <b>옛 글자 폭으로 잡은 폭</b>이 그대로 남아
    ///   캡션이 잘린다 — 긴 항목에서만 드러나 원인을 배치가 아닌 곳에서 찾게 된다.
    ///   주의: <c>ChangeScale</c> 도 이 훅을 거치므로 DPI 변경까지 함께 덮인다.
    /// </remarks>
    procedure MetricsChanged; override;
    function  KeepsFontOffsets: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>
    ///   키보드로 리본을 훑고 실행한다 — ←/→ 이동, ↓ 진입, ↑·Esc 복귀, Enter/Space 실행.
    /// </summary>
    /// <remarks>
    ///   주의: <b>키보드로 리본에 들어올 수 있어야 한다</b> — <see cref="UIAElements"/> 가 빠른
    ///   실행 도구 모음·탭·그룹·아이템을 내므로, 키 처리가 없으면 <b>스크린 리더에는 다 읽히는데
    ///   조작할 방법이 없는</b> 상태가 된다(툴바와 같은 규칙).
    ///   <para>자리는 두 층이다 — <b>탭 줄</b>과 <b>아이템</b>. ←/→ 는 그 층 안에서 옮기고,
    ///   ↓ 로 탭 줄에서 아이템으로 내려가며 ↑ 로 돌아온다. 접혀 있으면 ↓ 가 먼저 펼친다
    ///   (Office 관례).</para>
    ///   <para>빠른 실행 도구 모음은 이 순회에 넣지 않았다 — 키팁(Alt)으로 닿는 자리이고,
    ///   화살표 순회에 끼우면 탭과 아이템 사이에 세 번째 층이 생겨 어디 있는지 알기 어려워진다.</para>
    /// </remarks>
    /// <param name="AKey">눌린 가상 키 코드. 처리했으면 0 으로 지운다.</param>
    /// <param name="AShift">보조 키 상태.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>키팁 배지가 떠 있는 동안 <b>Alt 없는 맨 글자</b>를 키팁으로 받는다.</summary>
    /// <remarks>
    ///   Alt 를 누른 채 친 글자는 <c>CM_DIALOGCHAR</c> 로 따로 들어온다 — 여기 오는 것은
    ///   Alt 를 뗀 뒤 이어 치는 글자다(Office 의 Alt→H→B 와 같은 흐름).
    /// </remarks>
    /// <param name="AKey">눌린 문자. 처리했으면 <c>#0</c> 으로 지운다.</param>
    procedure KeyPress(var AKey: Char); override;
    /// <summary>Alt 를 <b>단독으로</b> 눌렀다 떼면 키팁 배지를 켜고 끈다.</summary>
    /// <remarks>
    ///   주의: <b>일반 <c>TWinForm</c> 에 얹힌 리본도 배지를 띄운다</b> — 배지가 안 뜨면 키팁은
    ///   <b>어떤 글자인지 이미 아는 사람만</b> 쓸 수 있고, 배울 방법이 없다.
    ///   <para>리본이 포커스를 가지므로(<see cref="KeyDown"/>) 자기 포커스일 때는
    ///   스스로 받는다. <b>포커스가 다른 컨트롤에 있을 때까지</b> 잡으려면
    ///   여전히 <see cref="TRibbonForm"/> 이 필요하다 — Alt 는 포커스를 가진 창에만 간다.</para>
    /// </remarks>
    /// <param name="AKey">떼어진 가상 키 코드.</param>
    /// <param name="AShift">보조 키 상태.</param>
    procedure KeyUp(var AKey: Word; AShift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    /// <summary>
    ///   얹은 컨트롤이 둥근 모서리 바깥을 메울 때 물어보는 '실제로 칠하는 색'.
    /// </summary>
    /// <returns>그룹 영역의 배경색.</returns>
    function  PaintedBgColor: TColor; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>현재 테마 색을 리본 전체에 다시 적용합니다.</summary>
    procedure ApplyTheme; override;

    /// <summary>배치를 다시 계산하게 한다(다음 그리기에서 반영).</summary>
    procedure InvalidateLayout;

    /// <summary>리본이 필요로 하는 높이. <c>Align=alTop</c> 이면 이 값으로 맞춰진다.</summary>
    /// <returns>픽셀 높이.</returns>
    function CalcHeight: Integer;

    /// <summary>좌표 위의 아이템을 찾는다.</summary>
    /// <param name="AX">클라이언트 X.</param>
    /// <param name="AY">클라이언트 Y.</param>
    /// <returns>찾은 아이템. 없으면 nil.</returns>
    function ItemAt(AX, AY: Integer): TRibbonItem;
    /// <summary>좌표 위의 탭 인덱스를 찾는다.</summary>
    /// <param name="AX">클라이언트 X.</param>
    /// <param name="AY">클라이언트 Y.</param>
    /// <returns>탭 인덱스. 없으면 -1.</returns>
    function TabAt(AX, AY: Integer): Integer;

    /// <summary>
    ///   키팁 1단계를 시작한다 — 탭 글자 배지만 보인다. 보통 호스트 폼이
    ///   Alt 키를 뗀 순간 호출한다(<see cref="TRibbonForm"/> 이 이미 한다).
    /// </summary>
    procedure BeginKeyTips;
    /// <summary>키팁을 끝낸다(배지를 거둔다).</summary>
    procedure EndKeyTips;

    /// <summary>
    ///   아이템을 빠른 실행 도구 모음에 넣는다. 같은 명령·같은 캡션이 이미 있으면
    ///   아무 일도 하지 않는다.
    /// </summary>
    /// <param name="AItem">원본 아이템. 속성만 복사되며 원본은 그대로 둔다.</param>
    /// <returns>새로 만든 QAT 아이템. 이미 있었으면 그 아이템.</returns>
    function AddToQuickAccess(AItem: TRibbonItem): TRibbonItem;
    /// <summary>빠른 실행 도구 모음에서 아이템을 뺀다.</summary>
    /// <param name="AItem">QAT 안의 아이템. 다른 곳의 아이템이면 무시한다.</param>
    procedure RemoveFromQuickAccess(AItem: TRibbonItem);
    /// <summary>이 아이템과 같은 것이 이미 QAT 에 있는지.</summary>
    /// <param name="AItem">확인할 아이템.</param>
    /// <returns>있으면 그 QAT 아이템, 없으면 nil.</returns>
    function FindInQuickAccess(AItem: TRibbonItem): TRibbonItem;

    { IAccessibleControl — 화면 리더·UI 자동화에 탭>그룹>아이템 3계층을 그대로 노출한다. }
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
    function  UIACanSelectMultiple: Boolean;
    /// <summary>
    ///   키팁 단계에서 글자 하나를 처리한다. 1단계면 탭을 고르고 2단계로 넘어가며,
    ///   2단계면 그 탭의 아이템·그룹을 찾아 실행한다.
    /// </summary>
    /// <param name="AChar">눌린 글자(대소문자 무관).</param>
    /// <returns>이 글자를 소비했으면 True.</returns>
    function ProcessKeyTip(AChar: Char): Boolean;

    /// <summary>지금 보이는 탭.</summary>
    property ActiveTab: TRibbonTab read GetActiveTab;
    /// <summary>지금 키팁 단계.</summary>
    property KeyTipStage: TRibbonKeyTipStage read FKeyTipStage;
  published
    /// <summary>보이는 탭의 인덱스.</summary>
    property ActiveTabIndex: Integer read FActiveTabIndex write SetActiveTabIndex default 0;
    /// <summary>애플리케이션 단추의 글자. 비우면(기본) 현재 언어의 번역을 쓴다.</summary>
    /// <remarks>
    ///   주의: 값을 넣으면 <b>번역보다 앞선다</b> — 앱이 정한 이름(예: 제품명)을 쓰려는 것이므로
    ///   언어를 바꿔도 그대로 둔다. 번역을 따르게 하려면 <b>비워 둔다</b>.
    /// </remarks>
    property ApplicationCaption: string read FApplicationCaption write SetApplicationCaption;
    /// <summary>애플리케이션 단추의 키팁(Alt 뒤에 치는 글자). 기본은 Office 와 같은 F.</summary>
    property ApplicationKeyTip: string read FApplicationKeyTip write FApplicationKeyTip stored IsApplicationKeyTipStored;
    /// <summary>
    ///   파일 단추를 눌렀을 때 펼칠 백스테이지. 지정하지 않으면
    ///   <see cref="OnApplicationClick"/> 만 발생한다.
    /// </summary>
    property Backstage: TBackstage read FBackstage write SetBackstage;
    /// <summary>그룹 영역의 높이(96DPI 논리값). 기본 92.</summary>
    property GroupHeight: Integer read FGroupHeight write SetGroupHeight default 106;
    /// <summary>아이템이 <c>ImageIndex</c> 로 참조할 이미지 목록.</summary>
    property Images: TImageList read FImages write SetImages;
    /// <summary>True 면 탭 줄만 남기고 그룹 영역을 접는다.</summary>
    property Minimized: Boolean read FMinimized write SetMinimized default False;
    /// <summary>빠른 실행 도구 모음에 놓을 아이템들.</summary>
    property QuickAccess: TRibbonItems read FQuickAccess write SetQuickAccess stored IsQuickAccessStored;
    /// <summary>True(기본)면 왼쪽 위에 애플리케이션 단추를 그린다.</summary>
    property ShowApplicationButton: Boolean read FShowApplicationButton
      write SetShowApplicationButton default True;
    /// <summary>True(기본)면 빠른 실행 도구 모음을 그린다.</summary>
    property ShowQuickAccess: Boolean read FShowQuickAccess write SetShowQuickAccess default True;
    /// <summary>
    ///   빠른 실행 도구 모음을 제목 표시줄에 올린다(Office 의 기본 자리). 폼이 <c>TFramelessForm</c> 일 때만
    ///   올라가고, 다른 폼에서는 리본 안의 줄에 남는다. 디자인 중에는 늘 리본 안에 보인다.
    /// </summary>
    property QuickAccessInTitleBar: Boolean read FQuickAccessInTitleBar write SetQuickAccessInTitleBar default False;
    /// <summary>탭 목록.</summary>
    property Tabs: TRibbonTabs read FTabs write SetTabs stored IsTabsStored;

    /// <summary>애플리케이션 단추를 눌렀을 때(백스테이지를 여는 자리).</summary>
    property OnApplicationClick: TNotifyEvent read FOnApplicationClick write FOnApplicationClick;
    /// <summary>어느 그룹이든 대화상자 런처를 눌렀을 때.</summary>
    property OnGroupLauncherClick: TRibbonGroupEvent read FOnGroupLauncherClick
      write FOnGroupLauncherClick;
    /// <summary>어느 아이템이든 눌렸을 때 — 아이템의 명령·<c>OnClick</c> 이 <b>모두 끝난 뒤</b>.</summary>
    /// <remarks>
    ///   주의: 아이템별 처리가 아니라 <b>지나가는 자리</b>다(로깅·통계·상태표시줄 갱신).
    ///   아이템 하나에만 있는 동작은 <see cref="TRibbonItem.OnClick"/> 에 둔다.
    /// </remarks>
    property OnItemClick: TRibbonItemEvent read FOnItemClick write FOnItemClick;
    /// <summary>
    ///   드롭다운/split 아이템의 화살표를 눌렀을 때. <c>DropdownMenu</c> 도
    ///   <c>Choices</c> 도 없을 때만 발생하므로, 메뉴를 그때그때 만들어 띄우는 자리다.
    /// </summary>
    property OnItemDropdown: TRibbonItemEvent read FOnItemDropdown write FOnItemDropdown;
    /// <summary>갤러리의 칸을 직접 그린다(리본 안의 칸과 펼친 판의 칸 모두).</summary>
    property OnDrawGalleryCell: TRibbonDrawGalleryCellEvent read FOnDrawGalleryCell write FOnDrawGalleryCell;
    /// <summary>보이는 탭이 바뀌었을 때.</summary>
    property OnTabChange: TNotifyEvent read FOnTabChange write FOnTabChange;

    /// <summary>리본은 폼 위에 붙는 것이 기본이다.</summary>
    property Align default alTop;
    property Anchors;
    property Color;
    property Font;
    property ParentFont;
    property PopupMenu;
    property ShowHint;
    property Visible;
    /// <summary>리본은 촘촘한 밀도가 기본이다.</summary>
    property Density default cdCompact;
  end;

  /// <summary>
  ///   주의: <b>캡션 병합형</b> 리본 폼 — 빠른 실행 도구 모음이 <b>제목 표시줄 안</b>에
  ///   들어간다(Office·DevExpress <c>TdxRibbonForm</c> 과 같은 모양).
  /// </summary>
  /// <remarks>
  ///   <para>OS 캡션을 지우고 클라이언트 영역에 캡션을 그리는 일은 이미
  ///   <see cref="TFramelessForm"/> 이 하고 있다 — 여기서 다시 만들지 않는다.
  ///   QAT 는 캡션바가 이미 제공하는 <b>호스트 버튼</b>(<c>CaptionButtons</c>)으로
  ///   옮겨 그린다. 리본 자신의 QAT 줄은 꺼서 한 줄(약 26px)을 돌려받는다.</para>
  ///   <para>주의: NC 영역에 D2D 캡션을 그리는 <see cref="TForm"/> 방식으로는 이 모양을
  ///   낼 수 없다 — Win11 DWM 이 그 위를 덮는다. 그래서 조상을 프레임리스로 잡는다.</para>
  /// </remarks>
  TRibbonCaptionForm = class(TFramelessForm)
  private
    FRibbon: TRibbon;

    /// <summary>QAT 아이템을 캡션 호스트 버튼으로 옮겨 담는다.</summary>
    procedure SyncQuickAccessToCaption;
    /// <summary>캡션에 얹힌 QAT 버튼을 눌렀을 때 원래 리본 아이템을 실행한다.</summary>
    procedure CaptionQatClick(ASender: TObject);
  protected
    procedure InitializeNewForm; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
  public
    /// <summary>
    ///   리본의 QAT 를 제목 표시줄로 옮겨 다시 그린다. <c>Ribbon.QuickAccess</c> 를
    ///   코드로 바꾼 뒤 한 번 부르면 된다.
    /// </summary>
    procedure RefreshMergedCaption;

    /// <summary>이 폼이 소유한 리본.</summary>
    property Ribbon: TRibbon read FRibbon;
  end;

  /// <summary>
  ///   리본을 캡션 자리까지 끌어올린 폼. 리본 탭이 제목 표시줄과 한 줄로 합쳐집니다.
  /// </summary>
  TRibbonForm = class(TForm)
  private
    FRibbon: TRibbon;
    { 주의: Alt 를 '단독으로' 눌렀다 떼었는지. Alt+H 처럼 조합이면 False 가 되어
      Alt 를 떼는 순간 키팁이 꺼지는 일이 없다. }
    FAltAlone: Boolean;
  protected
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyPress(var AKey: Char); override;
    procedure KeyUp(var AKey: Word; AShift: TShiftState); override;
  public
    /// <summary>
    ///   <c>.dfm</c> 없이 폼을 만듭니다. 리본과 캡션 병합에 필요한 초기화를 함께 합니다.
    /// </summary>
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;

    /// <summary>이 폼이 소유한 리본.</summary>
    property Ribbon: TRibbon read FRibbon;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Canvas,
  Vcl.TitleBarCtrls,    { 병합형 폼이 QAT 를 얹는 캡션 호스트 버튼 }
  Vcl.PopupControl,     { 접힌 그룹을 띄우는 판 }
  Vcl.CommandManager,
  Vcl.Svg,
  Vcl.Style;
{$ENDREGION}


var
  { 주의: 잠시 펼쳐 떠 있는 리본. 마우스 훅이 '어느 리본을 접어야 하는지' 알려면 필요하다.
    떠 있을 수 있는 리본은 한 번에 하나뿐이라 단일 변수로 충분하다. }
  GFloatingRibbon: TRibbon = nil;
  { 훅은 떠 있는 동안에만 건다 — 상시 훅은 비용이 크다(Vcl.HintWindow 와 같은 판단). }
  GRibbonMouseHook: HHOOK = 0;
  { 살아 있는 리본들과 키보드 훅. Office 의 키팁은 포커스가 문서에 있어도 Alt 로 뜬다 —
    폼 종류와 무관하게(TForm 에 리본을 얹기만 해도) 그렇게 되려면 리본이 키를 먼저 봐야 한다.
    훅은 스레드 로컬이다. }
  GRibbons: TList<TRibbon> = nil;
  GRibbonKeyHook: HHOOK = 0;

procedure RegisterRibbon(ARibbon: TRibbon); forward;
procedure UnregisterRibbon(ARibbon: TRibbon); forward;

type
  { 접힌 리본의 탭 키팁. 폼의 오버레이라 리본 아래 본문 위까지 나가고, 마우스는 그대로 지나간다. }
  TRibbonKeyTipLayer = class(TGraphicControl)
  private
    FRects: TArray<TRect>;
    FTexts: TArray<string>;
    FRibbon: TRibbon;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  end;

const
  { 아래 값은 모두 96DPI 기준 논리 픽셀이다. 쓰는 자리에서 CurrentPPI 로 스케일한다. }
  CTAB_H = 31;            // 탭 머리 줄 높이(Word 와 같다)
  CTAB_PAD = 14;          // 탭 머리 좌우 여백
  CQAT_H = 26;            // 빠른 실행 도구 모음 높이
  CQAT_BTN = 24;          // QAT 단추 한 칸
  CCTX_H = 16;            // 컨텍스트 띠 높이
  CGROUP_PAD = 6;         // 그룹 안쪽 여백
  CGROUP_GAP = 2;         // 그룹 사이 간격
  CGROUP_CAPTION_H = 18;  // 그룹 캡션 줄 높이
  CGROUP_MIN_W = 44;      // 접힌 그룹의 최소 폭
  CITEM_GAP = 2;          // 아이템 사이 간격
  CLARGE_ICON = 32;       // 큰 단추 아이콘
  CSMALL_ICON = 16;       // 작은/보통 단추 아이콘
  CROW_H = 26;            // 3행 배치에서 한 행 높이(Word 와 같다)
  CLAUNCHER = 12;         // 대화상자 런처 클릭 영역
  CLAUNCHER_INSET = 2;    // 그 안에서 글리프가 물러나는 여백(글리프 자체는 8)
  CSPLIT_BAND = 14;       // 큰 split 단추에서 화살표가 차지하는 아래 띠 높이
  CSPLIT_ARROW_W = 14;    // 작은 split 단추에서 화살표가 차지하는 오른쪽 띠 폭
  CGALLERY_BTN_W = 14;    // 갤러리 오른쪽 ▲▼⌄ 단추 띠 폭
  CGALLERY_SHOWN = 4;     // 갤러리가 한 번에 보여 주는 칸 수
  CGALLERY_PANEL_ROWS = 5; // 펼친 판이 한 번에 보여 주는 줄 수(넘치면 굴린다)
  CSEP_W = 7;             // 구분선이 차지하는 폭
  CTEXT_PAD = 4;          // 글자 좌우 여백
  CKEYTIP_PAD = 3;        // 키팁 배지 안쪽 여백
  CMIN_BTN = 20;          // 리본 접기 단추
  CGALLERY_CELL = 46;     // 갤러리 한 칸 폭
  CTIP_PAD = 8;           // 큰 툴팁 안쪽 여백
  CTIP_LINE = 3;          // 큰 툴팁 줄 간격
  CTIP_MAXW = 280;        // 큰 툴팁 최대 폭
  CTIP_DELAY = 500;       // 큰 툴팁이 뜨기까지(ms)

  { UIA 요소 Id 대역. 대역이 곧 요소의 종류다(UIAElements 주석 참조). }
  CUIA_APP = 50;          // 애플리케이션 단추('파일')
  CUIA_MINIMIZE = 51;     // 접기 단추
  CUIA_QAT = 100;         // 빠른 실행 도구 모음
  CUIA_TAB = 1000;        // 탭 머리
  CUIA_GROUP = 2000;      // 그룹
  CUIA_LAUNCHER = 5000;   // 그룹의 대화상자 런처(+ 그룹 인덱스)
  CUIA_ITEM = 10000;      // 아이템
  CUIA_ITEM_SPAN = 100;   // 그룹 하나가 쓰는 아이템 Id 폭

{ 마우스 훅 헬퍼 — 구현은 BeginTempExpand 곁에 두었으나 Destroy·SetMinimized 가
  그보다 먼저 나오므로 여기서 미리 알린다. }
procedure InstallRibbonMouseHook(ARibbon: TRibbon); forward;
procedure RemoveRibbonMouseHook(ARibbon: TRibbon); forward;

/// <summary>
///   큰 단추의 캡션을 두 줄로 나눈다. 나눌 자리가 없으면 한 줄로 둔다.
/// </summary>
/// <param name="AText">원래 캡션.</param>
/// <param name="ALine1">첫 줄.</param>
/// <param name="ALine2">둘째 줄. 나누지 않았으면 빈 문자열.</param>
/// <remarks>
///   주의: Office 의 큰 단추는 캡션을 두 줄로 접는다. 한 줄로 두면 '서식 복사' 같은
///   긴 캡션이 단추 폭을 통째로 늘려 리본이 헐렁해 보인다. 가운데에 가장 가까운
///   공백에서 나눠 두 줄의 길이가 비슷해지게 한다.
///   <para>공백이 없는 한국어 캡션('붙여넣기')은 억지로 자르지 않는다 —
///   글자 중간을 끊으면 읽기 더 나빠진다.</para>
/// </remarks>
procedure SplitLargeCaption(const AText: string; out ALine1, ALine2: string);
begin
  ALine1 := AText;
  ALine2 := '';

  var LMid := Length(AText) div 2;
  var LPos := 0;
  var LBest := MaxInt;

  for var I := 1 to Length(AText) do
  begin
    if AText[I] = ' ' then
    begin
      if Abs(I - LMid) < LBest then
      begin
        LBest := Abs(I - LMid);
        LPos := I;
      end;
    end;
  end;

  if LPos > 0 then
  begin
    ALine1 := Copy(AText, 1, LPos - 1);
    ALine2 := Copy(AText, LPos + 1, MaxInt);
  end;
end;

/// <summary>이 컨트롤이 붙은 폼의 명령 관리자에서 명령을 찾는다. 없으면 nil.</summary>
function FindCommand(const AName: string): TCommand;
begin
  Result := nil;

  if AName = '' then
  begin
    Exit;
  end;

  Result := TCommandManager.Instance.Get(AName);
end;

{$REGION 'TRibbonItem'}
procedure TRibbonItem.SetShortcutText(const AValue: string);
begin
  if FShortcutText <> AValue then
  begin
    FShortcutText := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 리본을 다시 잡는다. }
    Changed(False);
  end;
end;

procedure TRibbonItem.SetKeyTip(const AValue: string);
begin
  if FKeyTip <> AValue then
  begin
    FKeyTip := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 리본을 다시 잡는다. }
    Changed(False);
  end;
end;

procedure TRibbonItem.SetHint(const AValue: string);
begin
  if FHint <> AValue then
  begin
    FHint := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 리본을 다시 잡는다. }
    Changed(False);
  end;
end;

constructor TRibbonItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FChoiceIndex := -1;
  FEnabled := True;
  FImageIndex := -1;
  FKind := rikButton;
  FSize := risMedium;
  FVisible := True;
  FEffSize := risMedium;

  var LChoices := TStringList.Create;
  LChoices.OnChange := ChoicesChanged;
  FChoices := LChoices;
end;

destructor TRibbonItem.Destroy;
begin
  FreeAndNil(FActionLink);
  FreeAndNil(FChoices);

  inherited Destroy;
end;

procedure TRibbonItem.ChoicesChanged(ASender: TObject);
begin
  Changed(False);
end;

procedure TRibbonItem.SetChoiceIndex(AValue: Integer);
begin
  var LClamped := AValue;

  if (LClamped < -1) or (LClamped > FChoices.Count - 1) then
  begin
    LClamped := -1;
  end;

  if FChoiceIndex <> LClamped then
  begin
    FChoiceIndex := LClamped;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetChoices(AValue: TStrings);
begin
  FChoices.Assign(AValue);
end;

procedure TRibbonItem.SetDescription(const AValue: string);
begin
  if FDescription <> AValue then
  begin
    FDescription := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.Assign(ASource: TPersistent);
begin
  if not (ASource is TRibbonItem) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  var LSrc := TRibbonItem(ASource);

  FCaption := LSrc.FCaption;
  FChecked := LSrc.FChecked;
  FChoiceIndex := LSrc.FChoiceIndex;
  FCommandName := LSrc.FCommandName;
  FControlWidth := LSrc.FControlWidth;
  FCellWidth := LSrc.FCellWidth;
  FDescription := LSrc.FDescription;
  FEnabled := LSrc.FEnabled;
  FHint := LSrc.FHint;
  FIconName := LSrc.FIconName;
  FImageIndex := LSrc.FImageIndex;
  FKeyTip := LSrc.FKeyTip;
  FKind := LSrc.FKind;
  FShortcutText := LSrc.FShortcutText;
  FSize := LSrc.FSize;
  FVisible := LSrc.FVisible;
  FChoices.Assign(LSrc.FChoices);

  Changed(False);
end;

function TRibbonItem.GetDisplayName: string;
begin
  Result := DisplayCaption;

  if Result = '' then
  begin
    Result := Format('아이템 %d', [Index]);
  end;
end;

function TRibbonItem.GetGroup: TRibbonGroup;
begin
  Result := nil;

  if (Collection <> nil) and (Collection.Owner is TRibbonGroup) then
  begin
    Result := TRibbonGroup(Collection.Owner);
  end;
end;

function TRibbonItem.GetRibbon: TRibbon;
begin
  { QAT 아이템은 리본이 직접 소유하고, 그룹 아이템은 그룹을 거쳐 올라간다. }
  if (Collection <> nil) and (Collection.Owner is TRibbon) then
  begin
    Result := TRibbon(Collection.Owner);
    Exit;
  end;

  var LGroup := GetGroup;
  if Assigned(LGroup) then
  begin
    Result := LGroup.Ribbon;
  end
  else
  begin
    Result := nil;
  end;
end;

function TRibbonItem.DisplayCaption: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
    Exit;
  end;

  var LCmd := FindCommand(FCommandName);
  if Assigned(LCmd) then
  begin
    Result := LCmd.Caption;
  end
  else
  begin
    Result := '';
  end;
end;

function TRibbonItem.DisplayIcon: string;
begin
  if FIconName <> '' then
  begin
    Result := FIconName;
    Exit;
  end;

  var LCmd := FindCommand(FCommandName);
  if Assigned(LCmd) then
  begin
    Result := LCmd.IconName;
  end
  else
  begin
    Result := '';
  end;
end;

function TRibbonItem.DisplayEnabled: Boolean;
begin
  Result := FEnabled;

  if not Result then
  begin
    Exit;
  end;

  var LCmd := FindCommand(FCommandName);
  if Assigned(LCmd) then
  begin
    Result := LCmd.Enabled;
  end;
end;

function TRibbonItem.DisplayChecked: Boolean;
begin
  var LCmd := FindCommand(FCommandName);

  if Assigned(LCmd) then
  begin
    Result := LCmd.Checked;
  end
  else
  begin
    Result := FChecked;
  end;
end;

procedure TRibbonItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetChecked(AValue: Boolean);
begin
  if FChecked <> AValue then
  begin
    FChecked := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetCommandName(const AValue: string);
begin
  if FCommandName <> AValue then
  begin
    FCommandName := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetControl(AValue: TControl);
begin
  if FControl = AValue then
  begin
    Exit;
  end;

  FControl := AValue;

  { 얹은 컨트롤은 리본이 부모가 되어야 리본 안에서 움직인다. }
  var LRibbon := GetRibbon;
  if Assigned(FControl) and Assigned(LRibbon) then
  begin
    FControl.Parent := LRibbon;

    { 주의: 방향에 주의 — 사라질 쪽(FControl)에게 '너 죽을 때 나(LRibbon)한테 알려라'
      라고 등록해야 한다. 반대로 쓰면 리본이 죽을 때 컨트롤이 통보받는 꼴이 되어
      정작 필요한 통보가 오지 않는다. }
    FControl.FreeNotification(LRibbon);
  end;

  Changed(False);
end;

procedure TRibbonItem.SetDropdownMenu(AValue: TPopupMenu);
begin
  if FDropdownMenu = AValue then
  begin
    Exit;
  end;

  FDropdownMenu := AValue;

  { 주의: 방향 주의 — 사라질 쪽(메뉴)에게 '너 죽을 때 리본한테 알려라'고 등록한다. }
  var LRibbon := GetRibbon;

  if Assigned(FDropdownMenu) and Assigned(LRibbon) then
  begin
    FDropdownMenu.FreeNotification(LRibbon);
  end;
end;

procedure TRibbonItem.SetControlWidth(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FControlWidth <> LClamped then
  begin
    FControlWidth := LClamped;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetCellWidth(AValue: Integer);
begin
  var LClamped := Max(0, AValue);

  if FCellWidth <> LClamped then
  begin
    FCellWidth := LClamped;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetKind(AValue: TRibbonItemKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetSize(AValue: TRibbonItemSize);
begin
  if FSize <> AValue then
  begin
    FSize := AValue;
    Changed(False);
  end;
end;

procedure TRibbonItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonItems'}
constructor TRibbonItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TRibbonItem);
end;

function TRibbonItems.Add: TRibbonItem;
begin
  Result := TRibbonItem(inherited Add);
end;

function TRibbonItems.AddButton(const ACaption, AIconName: string;
  ASize: TRibbonItemSize): TRibbonItem;
begin
  Result := Add;

  BeginUpdate;
  try
    Result.Caption := ACaption;
    Result.IconName := AIconName;
    Result.Size := ASize;
  finally
    EndUpdate;
  end;
end;

function TRibbonItems.AddSeparator: TRibbonItem;
begin
  Result := Add;
  Result.Kind := rikSeparator;
end;

function TRibbonItems.GetItem(AIndex: Integer): TRibbonItem;
begin
  Result := TRibbonItem(inherited Items[AIndex]);
end;

procedure TRibbonItems.SetItem(AIndex: Integer; AValue: TRibbonItem);
begin
  inherited Items[AIndex] := AValue;
end;

function TRibbonItems.OwnerRibbon: TRibbon;
begin
  Result := nil;

  { 빠른 실행 도구 모음은 리본이 직접 소유하고, 그룹 아이템은 그룹을 거쳐 올라간다. }
  if Owner is TRibbon then
  begin
    Result := TRibbon(Owner);
  end
  else
  if Owner is TRibbonGroup then
  begin
    Result := TRibbonGroup(Owner).Ribbon;
  end;
end;

procedure TRibbonItems.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  { 주의: 해제되기 <b>전에</b> 알린다 — 그 뒤에는 AItem 이 이미 못 쓸 포인터다.
    RTL 은 삭제 경로에서 cnExtracting 을, 소유 해제에서 cnDeleting 을 보내므로 둘 다 본다. }
  if AAction in [cnDeleting, cnExtracting] then
  begin
    var LRibbon := OwnerRibbon;
    if Assigned(LRibbon) then
    begin
      LRibbon.ItemRemoved(TRibbonItem(AItem));
    end;
  end;

  inherited Notify(AItem, AAction);
end;

procedure TRibbonItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 아이템이 바뀌면 폭이 달라지므로 배치부터 다시 잡아야 한다.
    주의: 소유자에게 직접 묻는다 — 항목이 0개여도(마지막 하나를 지운 직후) 리본을 찾는다. }
  var LRibbon := OwnerRibbon;
  if Assigned(LRibbon) then
  begin
    if Self = LRibbon.FQuickAccess then
    begin
      LRibbon.FCaptionQatStale := True;
    end;

    LRibbon.InvalidateLayout;
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonGroup'}
procedure TRibbonGroup.SetKeyTip(const AValue: string);
begin
  if FKeyTip <> AValue then
  begin
    FKeyTip := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 리본을 다시 잡는다. }
    Changed(False);
  end;
end;

constructor TRibbonGroup.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FItems := TRibbonItems.Create(Self);
  FVisible := True;
  FState := rgsNormal;
end;

destructor TRibbonGroup.Destroy;
begin
  FreeAndNil(FItems);

  inherited Destroy;
end;

procedure TRibbonGroup.Assign(ASource: TPersistent);
begin
  if not (ASource is TRibbonGroup) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  var LSrc := TRibbonGroup(ASource);

  FCaption := LSrc.FCaption;
  FIconName := LSrc.FIconName;
  FKeyTip := LSrc.FKeyTip;
  FShowLauncher := LSrc.FShowLauncher;
  FLauncherKeyTip := LSrc.FLauncherKeyTip;
  FShrinkPriority := LSrc.FShrinkPriority;
  FVisible := LSrc.FVisible;
  FItems.Assign(LSrc.FItems);

  Changed(False);
end;

function TRibbonGroup.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := Format('그룹 %d', [Index]);
  end;
end;

function TRibbonGroup.GetTab: TRibbonTab;
begin
  Result := nil;

  if (Collection <> nil) and (Collection.Owner is TRibbonTab) then
  begin
    Result := TRibbonTab(Collection.Owner);
  end;
end;

function TRibbonGroup.GetRibbon: TRibbon;
begin
  var LTab := GetTab;

  if Assigned(LTab) then
  begin
    Result := LTab.Ribbon;
  end
  else
  begin
    Result := nil;
  end;
end;

procedure TRibbonGroup.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TRibbonGroup.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TRibbonGroup.SetItems(AValue: TRibbonItems);
begin
  FItems.Assign(AValue);
end;

procedure TRibbonGroup.SetShrinkPriority(AValue: Integer);
begin
  if FShrinkPriority <> AValue then
  begin
    FShrinkPriority := AValue;
    Changed(False);
  end;
end;

procedure TRibbonGroup.SetShowLauncher(AValue: Boolean);
begin
  if FShowLauncher <> AValue then
  begin
    FShowLauncher := AValue;
    Changed(False);
  end;
end;

procedure TRibbonGroup.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonGroups'}
constructor TRibbonGroups.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TRibbonGroup);
end;

function TRibbonGroups.Add(const ACaption: string): TRibbonGroup;
begin
  Result := TRibbonGroup(inherited Add);
  Result.Caption := ACaption;
end;

function TRibbonGroups.GetItem(AIndex: Integer): TRibbonGroup;
begin
  Result := TRibbonGroup(inherited Items[AIndex]);
end;

procedure TRibbonGroups.SetItem(AIndex: Integer; AValue: TRibbonGroup);
begin
  inherited Items[AIndex] := AValue;
end;

function TRibbonGroups.OwnerRibbon: TRibbon;
begin
  Result := nil;

  if Owner is TRibbonTab then
  begin
    Result := TRibbonTab(Owner).Ribbon;
  end;
end;

procedure TRibbonGroups.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  if AAction in [cnDeleting, cnExtracting] then
  begin
    var LRibbon := OwnerRibbon;
    if Assigned(LRibbon) then
    begin
      LRibbon.GroupRemoved(TRibbonGroup(AItem));
    end;
  end;

  inherited Notify(AItem, AAction);
end;

procedure TRibbonGroups.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LRibbon := OwnerRibbon;
  if Assigned(LRibbon) then
  begin
    LRibbon.InvalidateLayout;
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonTab'}
procedure TRibbonTab.SetKeyTip(const AValue: string);
begin
  if FKeyTip <> AValue then
  begin
    FKeyTip := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 리본을 다시 잡는다. }
    Changed(False);
  end;
end;

constructor TRibbonTab.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FContextColor := clNone;
  FGroups := TRibbonGroups.Create(Self);
  FVisible := True;
end;

destructor TRibbonTab.Destroy;
begin
  FreeAndNil(FGroups);

  inherited Destroy;
end;

procedure TRibbonTab.Assign(ASource: TPersistent);
begin
  if not (ASource is TRibbonTab) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  var LSrc := TRibbonTab(ASource);

  FCaption := LSrc.FCaption;
  FContextColor := LSrc.FContextColor;
  FContextName := LSrc.FContextName;
  FKeyTip := LSrc.FKeyTip;
  FVisible := LSrc.FVisible;
  FGroups.Assign(LSrc.FGroups);

  Changed(False);
end;

function TRibbonTab.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := Format('탭 %d', [Index]);
  end;
end;

function TRibbonTab.GetRibbon: TRibbon;
begin
  Result := nil;

  if (Collection <> nil) and (Collection.Owner is TRibbon) then
  begin
    Result := TRibbon(Collection.Owner);
  end;
end;

procedure TRibbonTab.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TRibbonTab.SetContextColor(AValue: TColor);
begin
  if FContextColor <> AValue then
  begin
    FContextColor := AValue;
    Changed(False);
  end;
end;

procedure TRibbonTab.SetContextName(const AValue: string);
begin
  if FContextName <> AValue then
  begin
    FContextName := AValue;
    Changed(False);
  end;
end;

procedure TRibbonTab.SetGroups(AValue: TRibbonGroups);
begin
  FGroups.Assign(AValue);
end;

procedure TRibbonTab.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TRibbonTabs'}
constructor TRibbonTabs.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TRibbonTab);
end;

function TRibbonTabs.Add(const ACaption: string): TRibbonTab;
begin
  Result := TRibbonTab(inherited Add);
  Result.Caption := ACaption;
end;

function TRibbonTabs.GetItem(AIndex: Integer): TRibbonTab;
begin
  Result := TRibbonTab(inherited Items[AIndex]);
end;

procedure TRibbonTabs.SetItem(AIndex: Integer; AValue: TRibbonTab);
begin
  inherited Items[AIndex] := AValue;
end;

function TRibbonTabs.OwnerRibbon: TRibbon;
begin
  Result := nil;

  if Owner is TRibbon then
  begin
    Result := TRibbon(Owner);
  end;
end;

procedure TRibbonTabs.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  if AAction in [cnDeleting, cnExtracting] then
  begin
    var LRibbon := OwnerRibbon;
    var LTab := TRibbonTab(AItem);

    { 탭이 품은 그룹·아이템이 hot 이었을 수 있다 — 하위 컬렉션의 Notify 는 탭 소멸자가
      FGroups 를 해제할 때 따로 오지만, 그때 이 탭이 이미 컬렉션에서 빠져 있으면
      소유 리본을 찾지 못한다. 여기서 미리 끊어 둔다.

      주의: <b>단, 탭이 이미 자기 것을 놓은 뒤일 수 있다.</b> <c>TRibbonTab.Destroy</c> 는
      <c>FreeAndNil(FGroups)</c> 를 하고 <b>그 다음</b> <c>inherited</c> 로 컬렉션에서
      빠지는데, 그 빠짐이 바로 이 <c>Notify</c> 를 부른다 — 즉 여기 올 때 <c>Groups</c> 가
      <b>이미 nil</b> 이다. 가드가 없으면 리본 폼을 해제할 때 여기서 AV(read of 0x10)가
      나고, 스모크 결과 파일은 그 전에 쓰인 뒤라 <b>PASS 인데 프로세스만 비정상 종료</b>한다.
      그래서 <b>둘 다</b> 둔다 — 소멸자의 <c>FreeAndNil</c> 과 이 가드. }
    if Assigned(LRibbon) and Assigned(LTab.Groups) then
    begin
      for var G := 0 to LTab.Groups.Count - 1 do
      begin
        var LGroup := LTab.Groups[G];
        if not Assigned(LGroup) or not Assigned(LGroup.Items) then
        begin
          Continue;
        end;

        for var I := 0 to LGroup.Items.Count - 1 do
        begin
          LRibbon.ItemRemoved(LGroup.Items[I]);
        end;

        LRibbon.GroupRemoved(LGroup);
      end;
    end;
  end;

  inherited Notify(AItem, AAction);
end;

procedure TRibbonTabs.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LRibbon := OwnerRibbon;
  if Assigned(LRibbon) then
  begin
    { 주의: 탭이 지워졌을 수 있다 — 활성 번호를 먼저 범위 안으로 되돌린 뒤 배치한다.
      순서가 반대면 없는 탭을 기준으로 한 번 배치하게 된다. }
    LRibbon.ValidateActiveTab;
    { 컨텍스트 탭이 나타나거나 사라지면 띠 한 줄만큼 높이가 달라진다 }
    LRibbon.AdjustHeight;
    LRibbon.InvalidateLayout;
  end;
end;
{$ENDREGION}

{$REGION 'TRibbon'}
function TRibbon.IsTabsStored: Boolean;
begin
  Result := Tabs.Count > 0;
end;

function TRibbon.IsQuickAccessStored: Boolean;
begin
  Result := QuickAccess.Count > 0;
end;

function TRibbon.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TRibbon.Create(AOwner: TComponent);
begin
  FAlive := TAsync.NewAliveToken;
  inherited Create(AOwner);

  FActiveTabIndex := 0;
  { 세 줄(26 x 3) + 캡션 줄 + 여백 — 판이 Word 의 101px 와 같아진다 }
  FGroupHeight := 106;
  FApplicationKeyTip := 'F';
  FGalleryHot := -1;
  FPendingChoice := -1;
  FHotTab := -1;
  FKeyTipTab := -1;
  FShowApplicationButton := True;
  FShowQuickAccess := True;

  FQuickAccess := TRibbonItems.Create(Self);
  RegisterRibbon(Self);
  FTabs := TRibbonTabs.Create(Self);

  { 큰 툴팁은 Hint 를 갈아 끼우며 낸다 — 힌트 표시를 켜 둔다. }
  ShowHint := True;

  { 주의: 키보드로 들어올 수 있어야 한다 — 접근성 트리에는 아이템이 다 나오는데
    조작할 방법이 없으면 두 경로가 서로 다른 리본을 말하게 된다(KeyDown 참조). }
  TabStop := True;

  { 주의: 리본은 compact 밀도 범위다(IDensityScope). 얹은 컨트롤(rikControl)이
    이 범위를 물려받아 24px·9pt 로 줄어든다 — 안 그러면 콤보만 본문 크기(10pt)라
    리본 글자보다 확연히 커 보인다. }
  Density := cdCompact;
  Align := alTop;
  Height := CalcHeight;
end;

destructor TRibbon.Destroy;
begin
  { 주의: 훅을 먼저 거둔다 — 안 거두면 이미 해제된 리본을 훅이 계속 가리켜
    다음 클릭에서 죽는다(전역 변수라 소유자가 사라져도 남는다). }
  if Assigned(FAlive) then
  begin
    FAlive.Alive := False;
  end;

  FreeAndNil(FKeyTipLayer);
  RemoveRibbonMouseHook(Self);
  UnregisterRibbon(Self);
  RemoveCaptionQuickAccess;
  FreeAndNil(FCaptionQatButtons);
  FreeAndNil(FCaptionQatItems);

  { 주의: 이미지 목록에 걸어 둔 통보를 먼저 끊는다 — 안 끊으면 나중에 이미지 목록이
    죽을 때 이미 해제된 리본에게 Notification 을 보낸다. }
  if Assigned(FImages) then
  begin
    FImages.RemoveFreeNotification(Self);
    FImages := nil;
  end;

  if Assigned(FBackstage) then
  begin
    FBackstage.RemoveFreeNotification(Self);
    FBackstage := nil;
  end;

  FreeAndNil(FTabs);
  FreeAndNil(FQuickAccess);

  inherited Destroy;
end;

function TRibbon.ScF(AValue: Single): Single;
begin
  Result := AValue * CurrentPPI / 96;
end;

procedure TRibbon.MetricsChanged;
begin
  // 주의: 항목·그룹 폭이 글자 폭에서 나오므로 글꼴이 바뀌면 통째로 옛 값이다.
  InvalidateLayout;

  inherited;
end;

procedure TRibbon.InvalidateLayout;
begin
  FLayoutValid := False;

  { 주의: 파괴 중에는 다시 그리지 않는다 — 컬렉션이 해제되며 Update 를 부르는 경로가
    여기로 들어온다. }
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FGroupPopup) then
  begin
    FGroupPopup.InvalidateLayout;
  end;

  Invalidate;
end;

procedure TRibbon.AdjustHeight;
begin
  if (csDestroying in ComponentState) or Assigned(FPopupGroup) or not Assigned(FTabs) then
  begin
    Exit;
  end;

  var LNeeded := CalcHeight;
  if Height <> LNeeded then
  begin
    Height := LNeeded;
  end;
end;

function TRibbon.ShownGroups: TArray<TRibbonGroup>;
begin
  Result := nil;

  if Assigned(FPopupGroup) then
  begin
    Exit([FPopupGroup]);
  end;

  var LTab := GetActiveTab;
  if not Assigned(LTab) or FMinimized then
  begin
    Exit;
  end;

  SetLength(Result, LTab.Groups.Count);
  for var I := 0 to LTab.Groups.Count - 1 do
  begin
    Result[I] := LTab.Groups[I];
  end;
end;

function TRibbon.GroupBounds(AGroup: TRibbonGroup): TRect;
begin
  Result := if Assigned(FPopupGroup) then FPopupBounds else AGroup.FBounds;
end;

function TRibbon.GroupLauncher(AGroup: TRibbonGroup): TRect;
begin
  Result := if Assigned(FPopupGroup) then FPopupLauncherRect else AGroup.FLauncherRect;
end;

function TRibbon.GroupState(AGroup: TRibbonGroup): TRibbonGroupState;
begin
  Result := if Assigned(FPopupGroup) then rgsNormal else AGroup.FState;
end;

function TRibbon.TabFontSize: Integer;
begin
  { 탭 이름은 단추 글자보다 한 단계 크다(Word) }
  Result := Font.Size + 1;
end;

function TRibbon.GalleryCellWidth(AItem: TRibbonItem): Integer;
begin
  Result := Sc(CGALLERY_CELL);

  if Assigned(AItem) and (AItem.CellWidth > 0) then
  begin
    Result := Sc(AItem.CellWidth);
  end;
end;

function TRibbon.EventRibbon: TRibbon;
begin
  Result := if Assigned(FPopupOwner) then FPopupOwner else Self;
end;

procedure TRibbon.CloseGroupPopup;
begin
  if FGroupPopupWindow is TPopupControl then
  begin
    TPopupControl(FGroupPopupWindow).ClosePopup;
  end;
end;

procedure TRibbon.ApplyTheme;
begin
  inherited ApplyTheme;

  InvalidateLayout;
end;

procedure TRibbon.Resize;
begin
  inherited Resize;

  InvalidateLayout;

  if Assigned(FKeyTipLayer) then
  begin
    SyncKeyTipLayer;
  end;
end;

procedure TRibbon.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if AOperation <> opRemove then
  begin
    Exit;
  end;

  if AComponent = FImages then
  begin
    FImages := nil;

    if not (csDestroying in ComponentState) then
    begin
      Invalidate;
    end;
  end;

  if AComponent = FBackstage then
  begin
    FBackstage := nil;
  end;

  { 주의: Destroy 가 FTabs 를 이미 해제한 뒤에도 Notification 은 들어올 수 있다
    (소유 컴포넌트들이 차례로 죽으면서 통보한다). 그때 FTabs.Count 를 읽으면
    nil 참조로 죽는다 — 리본 폼을 닫을 때 나던 AV 가 이것이었다. }
  if not Assigned(FTabs) then
  begin
    Exit;
  end;

  { 얹어 둔 컨트롤이 사라지면 참조를 끊는다(허상 포인터 방지). }
  for var T := 0 to FTabs.Count - 1 do
  begin
    for var G := 0 to FTabs[T].Groups.Count - 1 do
    begin
      var LItems := FTabs[T].Groups[G].Items;
      for var I := 0 to LItems.Count - 1 do
      begin
        if LItems[I].FControl = AComponent then
        begin
          LItems[I].FControl := nil;
        end;

        { 붙여 둔 드롭다운 메뉴가 사라져도 참조를 끊는다. }
        if LItems[I].FDropdownMenu = AComponent then
        begin
          LItems[I].FDropdownMenu := nil;
        end;
      end;
    end;
  end;
end;

function TRibbon.HasContextTabs: Boolean;
begin
  Result := False;

  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].Visible and (FTabs[I].ContextName <> '') then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

function TRibbon.CalcHeight: Integer;
begin
  Result := Sc(CTAB_H);

  if QuickAccessRowShown then
  begin
    Inc(Result, Sc(CQAT_H));
  end;

  if HasContextTabs then
  begin
    Inc(Result, Sc(CCTX_H));
  end;

  if not FMinimized then
  begin
    Inc(Result, Sc(FGroupHeight));
  end;
end;

procedure TRibbon.GroupRemoved(AGroup: TRibbonGroup);
begin
  { 떠 있는 판이 보여 주던 그룹이면 판부터 닫는다 }
  if Assigned(FGroupPopup) and (FGroupPopup.FPopupGroup = AGroup) then
  begin
    FGroupPopup.FPopupGroup := nil;
    FGroupPopup.FPopupOwner := nil;
    CloseGroupPopup;
  end;

  if FHotGroup = AGroup then
  begin
    FHotGroup := nil;
  end;

  if FHotLauncher = AGroup then
  begin
    FHotLauncher := nil;
  end;
end;

procedure TRibbon.ItemRemoved(AItem: TRibbonItem);
begin
  if Assigned(FGroupPopup) then
  begin
    FGroupPopup.ItemRemoved(AItem);
  end;

  if FPendingItem = AItem then
  begin
    FPendingItem := nil;
  end;

  if Assigned(FCaptionQatItems) and (FCaptionQatItems.IndexOf(AItem) >= 0) then
  begin
    SyncCaptionQuickAccess;
  end;

  if FHotItem = AItem then
  begin
    FHotItem := nil;
  end;

  if FKeyItem = AItem then
  begin
    FKeyItem := nil;
  end;

  if FPressedItem = AItem then
  begin
    FPressedItem := nil;
  end;

  if FExecutingItem = AItem then
  begin
    FExecutingItem := nil;
  end;
end;

procedure TRibbon.ValidateActiveTab;
begin
  var LClamped := 0;

  if FTabs.Count > 0 then
  begin
    LClamped := EnsureRange(FActiveTabIndex, 0, FTabs.Count - 1);
  end;

  if FActiveTabIndex = LClamped then
  begin
    Exit;
  end;

  FActiveTabIndex := LClamped;

  { 활성 탭이 실제로 바뀌었으므로 알린다 — 앱이 탭에 따라 화면을 맞춘다면 알아야 한다.
    파괴 중에는 쏘지 않는다(컬렉션이 해제되며 이 경로로 들어온다). }
  if not (csDestroying in ComponentState) and Assigned(FOnTabChange) then
  begin
    FOnTabChange(Self);
  end;
end;

function TRibbon.GetActiveTab: TRibbonTab;
begin
  Result := nil;

  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    Result := FTabs[FActiveTabIndex];
  end;
end;

procedure TRibbon.SetActiveTabIndex(AValue: Integer);
begin
  var LClamped := 0;

  if FTabs.Count > 0 then
  begin
    LClamped := EnsureRange(AValue, 0, FTabs.Count - 1);
  end;

  if FActiveTabIndex = LClamped then
  begin
    Exit;
  end;

  FActiveTabIndex := LClamped;
  InvalidateLayout;

  if Assigned(FOnTabChange) then
  begin
    FOnTabChange(Self);
  end;

  { 가려져 있던 동안 묻지 않은 항목 — 첫 그리기 전에 맞춘다 }
  UpdateShownItemActions(Self);
end;

function TRibbon.DisplayApplicationCaption: string;
begin
  Result := FApplicationCaption;

  { 주의: 기본값을 생성자에 <b>박지 않는다</b> — 언어를 바꿔도 갱신되지 않고, 무엇보다
    한글 리터럴이 기본이면 영어 환경에서 '파일' 이 그대로 뜬다. 비어 있을 때만
    그릴 때 번역을 묻는다. }
  if Result = '' then
  begin
    Result := SLang('ribbon.appbutton');
  end;
end;

procedure TRibbon.SetApplicationCaption(const AValue: string);
begin
  if FApplicationCaption <> AValue then
  begin
    FApplicationCaption := AValue;
    InvalidateLayout;
  end;
end;

procedure TRibbon.SetBackstage(AValue: TBackstage);
begin
  if FBackstage = AValue then
  begin
    Exit;
  end;

  if Assigned(FBackstage) then
  begin
    FBackstage.RemoveFreeNotification(Self);
    FBackstage.OnOpenChange := nil;
  end;

  FBackstage := AValue;

  if Assigned(FBackstage) then
  begin
    FBackstage.FreeNotification(Self);
    FBackstage.OnOpenChange := BackstageOpenChange;
  end;
end;

procedure TRibbon.SetGroupHeight(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 48, 200);

  if FGroupHeight <> LClamped then
  begin
    FGroupHeight := LClamped;
    Height := CalcHeight;
    InvalidateLayout;
  end;
end;

procedure TRibbon.SetImages(AValue: TImageList);
begin
  if FImages = AValue then
  begin
    Exit;
  end;

  if Assigned(FImages) then
  begin
    FImages.RemoveFreeNotification(Self);
  end;

  FImages := AValue;

  if Assigned(FImages) then
  begin
    FImages.FreeNotification(Self);
  end;

  InvalidateLayout;
end;

procedure TRibbon.SetMinimized(AValue: Boolean);
begin
  { 주의: 배치를 한 번만 돌린다. Align 복귀와 Height 를 따로 건드리면 부모가 두 번
    재정렬되고, 그 사이 비워진 띠를 아무도 칠하지 않아 검게 번쩍인다.
    떠 있는 동안(alNone)에는 Height 대입이 부모를 건드리지 않으므로 높이를 먼저 정한다. }
  BeginLayoutFreeze;
  try
    if Assigned(Parent) then
    begin
      Parent.DisableAlign;
    end;

    try
      if FTempExpanded then
      begin
        FTempExpanded := False;
        RemoveRibbonMouseHook(Self);
      end;

      FMinimized := AValue;
      Height := CalcHeight;

      if FFloatRestore then
      begin
        FFloatRestore := False;
        Align := alTop;   { 이미 최종 높이 — 배치가 한 번만 돈다 }
      end;
    finally
      if Assigned(Parent) then
      begin
        Parent.EnableAlign;
      end;
    end;

    InvalidateLayout;

    { 얹은 컨트롤 숨김도 얼어 있는 동안 끝낸다 — 자식 창이 사라지는 순간이
      화면에 따로 보이지 않는다. }
    HideInactiveItems;
  finally
    EndLayoutFreeze;
  end;
end;

procedure TRibbon.SetQuickAccess(AValue: TRibbonItems);
begin
  FQuickAccess.Assign(AValue);
end;

procedure TRibbon.SetShowApplicationButton(AValue: Boolean);
begin
  if FShowApplicationButton <> AValue then
  begin
    FShowApplicationButton := AValue;
    InvalidateLayout;
  end;
end;

procedure TRibbon.SetShowQuickAccess(AValue: Boolean);
begin
  if FShowQuickAccess <> AValue then
  begin
    FShowQuickAccess := AValue;
    Height := CalcHeight;
    FCaptionQatStale := True;
    InvalidateLayout;
  end;
end;

procedure TRibbon.SetQuickAccessInTitleBar(AValue: Boolean);
begin
  if FQuickAccessInTitleBar <> AValue then
  begin
    FQuickAccessInTitleBar := AValue;

    if not (csLoading in ComponentState) then
    begin
      SyncCaptionQuickAccess;
      AdjustHeight;
      InvalidateLayout;
    end;
  end;
end;

procedure TRibbon.Loaded;
begin
  inherited Loaded;

  { 폼 파일을 다 읽었다 — 제목 표시줄에 올릴 것이 있으면 올리고 줄 하나만큼 높이를 맞춘다 }
  if FQuickAccessInTitleBar then
  begin
    SyncCaptionQuickAccess;
    AdjustHeight;
    InvalidateLayout;
  end;
end;

function TRibbon.CaptionHost: TFramelessForm;
begin
  Result := nil;

  if (csDesigning in ComponentState) or Assigned(FPopupOwner) or not Assigned(Parent) then
  begin
    Exit;
  end;

  var LForm := TObject(Vcl.WinForms.GetParentForm(Self));
  if LForm is TFramelessForm then
  begin
    Result := TFramelessForm(LForm);
  end;
end;

function TRibbon.QuickAccessMerged: Boolean;
begin
  Result := FQuickAccessInTitleBar and Assigned(CaptionHost);
end;

function TRibbon.QuickAccessRowShown: Boolean;
begin
  Result := FShowQuickAccess and not QuickAccessMerged;
end;

procedure TRibbon.RemoveCaptionQuickAccess;
begin
  if not Assigned(FCaptionQatButtons) then
  begin
    Exit;
  end;

  { 폼의 단추 가운데 리본이 올린 것만 걷는다 — 폼이 먼저 지운 것은 건드리지 않는다 }
  var LHost := CaptionHost;

  if Assigned(LHost) and not (csDestroying in LHost.ComponentState) then
  begin
    LHost.CaptionButtons.BeginUpdate;
    try
      for var I := LHost.CaptionButtons.Count - 1 downto 0 do
      begin
        if FCaptionQatButtons.IndexOf(LHost.CaptionButtons.Items[I]) >= 0 then
        begin
          LHost.CaptionButtons.Delete(I);
        end;
      end;
    finally
      LHost.CaptionButtons.EndUpdate;
    end;
  end;

  FCaptionQatButtons.Clear;
  FCaptionQatItems.Clear;
end;

procedure TRibbon.SyncCaptionQuickAccess;
begin
  FCaptionQatStale := False;
  RemoveCaptionQuickAccess;

  if not QuickAccessMerged or not FShowQuickAccess then
  begin
    Exit;
  end;

  if not Assigned(FCaptionQatButtons) then
  begin
    FCaptionQatButtons := System.Classes.TList.Create;
    FCaptionQatItems := System.Classes.TList.Create;
  end;

  var LHost := CaptionHost;

  LHost.CaptionButtons.BeginUpdate;
  try
    for var I := 0 to FQuickAccess.Count - 1 do
    begin
      var LItem := FQuickAccess[I];

      if not LItem.Visible then
      begin
        Continue;
      end;

      var LButton := TCaptionButtonItem(LHost.CaptionButtons.Add);
      LButton.Align := cbaLeft;   { 앱 아이콘 오른쪽 — Office 의 자리 }
      LButton.IconName := LItem.DisplayIcon;
      LButton.ImageIndex := LItem.ImageIndex;
      LButton.Enabled := LItem.DisplayEnabled;
      LButton.OnClick := CaptionQuickAccessClick;

      { 제목 표시줄에는 그림만 올린다 — 그림이 없는 아이템만 글자를 남긴다(빈 칸이 되지 않게). 이름은 접근성과 툴팁에 남는다. }
      LButton.Caption := if (LItem.DisplayIcon <> '') or (LItem.ImageIndex >= 0) then '' else LItem.DisplayCaption;
      LButton.AccessibleName := LItem.DisplayCaption;
      { 리본 안의 단추와 같은 큰 툴팁(이름·단축키·설명) — 접근성 이름은 위의 평문이다 }
      LButton.Hint := BuildItemHint(LItem);

      FCaptionQatButtons.Add(LButton);
      FCaptionQatItems.Add(LItem);
    end;

    { 맨 끝의 '사용자 지정' 꺾쇠 — 리본 안의 줄에 있던 그 단추(아이템 자리는 nil) }
    var LCustomize := TCaptionButtonItem(LHost.CaptionButtons.Add);
    LCustomize.Align := cbaLeft;
    LCustomize.IconName := 'chevron-down';
    LCustomize.Caption := '';
    LCustomize.AccessibleName := SLang('ribbon.menu.qat.customize');
    LCustomize.Hint := LCustomize.AccessibleName;
    LCustomize.OnClick := CaptionCustomizeClick;
    FCaptionQatButtons.Add(LCustomize);
    FCaptionQatItems.Add(nil);
  finally
    LHost.CaptionButtons.EndUpdate;
  end;
end;

procedure TRibbon.CaptionQuickAccessClick(ASender: TObject);
begin
  if not Assigned(FCaptionQatButtons) or not (ASender is TCaptionButtonItem) then
  begin
    Exit;
  end;

  var LIndex := FCaptionQatButtons.IndexOf(ASender);
  if (LIndex >= 0) and Assigned(FCaptionQatItems[LIndex]) then
  begin
    ExecuteItem(TRibbonItem(FCaptionQatItems[LIndex]));
  end;
end;

procedure TRibbon.CaptionCustomizeClick(ASender: TObject);
begin
  ShowQuickAccessMenu;
end;

procedure TRibbon.BackstageOpenChange(ASender: TObject);
begin
  var LHost := CaptionHost;

  if not Assigned(FBackstage) or not Assigned(LHost) or (FBackstage.Parent <> TWinControl(LHost)) then
  begin
    Exit;
  end;

  { Office 의 백스테이지는 창 단추를 남긴다 — 캡션바 아래부터 덮는다 }
  if FBackstage.Visible and Assigned(LHost.CaptionBar) then
  begin
    var LTop := LHost.CaptionBar.BoundsRect.Bottom;
    FBackstage.SetBounds(0, LTop, LHost.ClientWidth, LHost.ClientHeight - LTop);
  end;

  { 열려 있는 동안 제목 표시줄의 빠른 실행 단추는 보이지 않는다 }
  if Assigned(FCaptionQatButtons) then
  begin
    for var I := 0 to FCaptionQatButtons.Count - 1 do
    begin
      var LButton := TCaptionButtonItem(FCaptionQatButtons[I]);
      var LItem := TRibbonItem(FCaptionQatItems[I]);

      LButton.Visible := not FBackstage.Visible and (not Assigned(LItem) or LItem.Visible);
    end;
  end;
end;

procedure TRibbon.SetTabs(AValue: TRibbonTabs);
begin
  FTabs.Assign(AValue);
end;

function TRibbon.MeasureItem(AItem: TRibbonItem; ASize: TRibbonItemSize): Integer;
begin
  if AItem.Kind = rikSeparator then
  begin
    Result := Sc(CSEP_W);
    Exit;
  end;

  if AItem.Kind = rikGallery then
  begin
    { 갤러리는 선택지를 정해진 칸수까지 보여 주고 오른쪽에 ▲▼⌄ 띠를 둔다. }
    var LShown := Min(CGALLERY_SHOWN, Max(1, AItem.Choices.Count));
    Result := LShown * GalleryCellWidth(AItem) + Sc(CGALLERY_BTN_W);
    Exit;
  end;

  if AItem.Kind = rikControl then
  begin
    if AItem.ControlWidth > 0 then
    begin
      Result := Sc(AItem.ControlWidth);
    end
    else
    if Assigned(AItem.Control) then
    begin
      Result := AItem.Control.Width;
    end
    else
    begin
      Result := Sc(80);
    end;

    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);
  var LTxt := AItem.DisplayCaption;
  var LTw := 0;
  if LTxt <> '' then
  begin
    LTw := Round(D2D.MeasureText(LTxt).cx);
  end;

  case ASize of
    risLarge:
      begin
        { 큰 단추는 글자를 아이콘 아래 두 줄로 두므로, 아이콘과 '가장 긴 줄' 중
          넓은 쪽이 폭을 정한다. }
        var LL1 := '';
        var LL2 := '';
        SplitLargeCaption(LTxt, LL1, LL2);

        var LLineW := 0;
        if LL1 <> '' then
        begin
          LLineW := Round(D2D.MeasureText(LL1).cx);
        end;

        if LL2 <> '' then
        begin
          LLineW := Max(LLineW, Round(D2D.MeasureText(LL2).cx));
        end;

        Result := Max(Sc(CLARGE_ICON) + Sc(CTEXT_PAD) * 2, LLineW + Sc(CTEXT_PAD) * 2);
        Result := Max(Result, Sc(40));
      end;

    risSmall:
      begin
        Result := Sc(CSMALL_ICON) + Sc(CTEXT_PAD) * 2;
      end;
  else
    { risMedium — 아이콘 + 글자를 가로로 }
    Result := Sc(CSMALL_ICON) + Sc(CTEXT_PAD) * 2 + LTw;
    if LTxt <> '' then
    begin
      Inc(Result, Sc(CTEXT_PAD));
    end;
  end;

  { 드롭다운/분할 단추는 화살표 자리가 더 든다.
    주의: split 의 화살표는 '따로 누를 수 있는 영역'이라 드롭다운보다 넓게 잡아야
    본문 글자와 겹치지 않는다. 큰 단추는 화살표가 아래 띠라 폭은 그대로다. }
  if (AItem.Kind = rikSplit) and (ASize <> risLarge) then
  begin
    Inc(Result, Sc(CSPLIT_ARROW_W));
  end
  else
  if AItem.Kind in [rikDropdown, rikSplit] then
  begin
    Inc(Result, Sc(10));
  end;
end;

function TRibbon.SizeInState(AItem: TRibbonItem; AState: TRibbonGroupState): TRibbonItemSize;
begin
  Result := AItem.Size;

  if AState = rgsNormal then
  begin
    Exit;
  end;

  { 압축: 큰 단추가 보통 크기로. 작게: 거기에 더해 보통 단추가 그림만으로 —
    그림이 없는 단추와 얹은 컨트롤·갤러리는 글자(제 모습)를 지킨다, 빈 칸이 되면 안 된다. }
  if Result = risLarge then
  begin
    Result := risMedium;
  end
  else
  if (AState = rgsSmall) and (Result = risMedium) and not (AItem.Kind in [rikControl, rikGallery, rikSeparator]) and
     ((AItem.DisplayIcon <> '') or (AItem.ImageIndex >= 0)) then
  begin
    Result := risSmall;
  end;
end;

procedure TRibbon.LauncherClick(AGroup: TRibbonGroup);
begin
  { 판의 런처면 판을 닫고 알린다 }
  var LEvents := EventRibbon;
  LEvents.CloseGroupPopup;

  if Assigned(AGroup.OnLauncherClick) then
  begin
    AGroup.OnLauncherClick(AGroup);
  end;

  if Assigned(LEvents.FOnGroupLauncherClick) then
  begin
    LEvents.FOnGroupLauncherClick(LEvents, AGroup);
  end;
end;

function TRibbon.MeasureGroup(AGroup: TRibbonGroup; AState: TRibbonGroupState): Integer;
begin
  if AState = rgsCollapsed then
  begin
    { 접힌 그룹은 아이콘 하나 + 캡션 + 화살표. }
    D2D.SetFont(Font.Name, Font.Size);
    var LW := Sc(CGROUP_MIN_W);

    if AGroup.Caption <> '' then
    begin
      LW := Max(LW, Round(D2D.MeasureText(AGroup.Caption).cx) + Sc(CTEXT_PAD) * 2);
    end;

    Result := LW + Sc(CGROUP_PAD) * 2;
    Exit;
  end;

  { 보통/압축 — 큰 아이템은 자기 열을 하나 차지하고,
    나머지는 3행짜리 열에 위에서부터 채운다. }
  var LWidth := 0;
  var LColW := 0;
  var LRow := 0;

  for var I := 0 to AGroup.Items.Count - 1 do
  begin
    var LItem := AGroup.Items[I];
    if not LItem.Visible then
    begin
      Continue;
    end;

    var LSize := SizeInState(LItem, AState);

    if LItem.Kind = rikSeparator then
    begin
      { 구분선은 지금까지 쌓던 열을 끝낸다. }
      if LColW > 0 then
      begin
        Inc(LWidth, LColW + Sc(CITEM_GAP));
        LColW := 0;
        LRow := 0;
      end;

      Inc(LWidth, Sc(CSEP_W));
      Continue;
    end;

    var LIw := MeasureItem(LItem, LSize);

    { 주의: 갤러리는 크기 지정과 무관하게 자기 열을 통째로 쓴다 — 배치와 같은 판정. }
    if (LSize = risLarge) or (LItem.Kind = rikGallery) then
    begin
      { 큰 아이템은 쌓던 열을 끝내고 자기 열을 차지한다. }
      if LColW > 0 then
      begin
        Inc(LWidth, LColW + Sc(CITEM_GAP));
        LColW := 0;
        LRow := 0;
      end;

      Inc(LWidth, LIw + Sc(CITEM_GAP));
      Continue;
    end;

    LColW := Max(LColW, LIw);
    Inc(LRow);

    if LRow >= 3 then
    begin
      Inc(LWidth, LColW + Sc(CITEM_GAP));
      LColW := 0;
      LRow := 0;
    end;
  end;

  if LColW > 0 then
  begin
    Inc(LWidth, LColW + Sc(CITEM_GAP));
  end;

  { 캡션이 아이템보다 넓으면 캡션이 폭을 정한다. }
  if AGroup.Caption <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    LWidth := Max(LWidth, Round(D2D.MeasureText(AGroup.Caption).cx) + Sc(CTEXT_PAD) * 2);
  end;

  Result := LWidth + Sc(CGROUP_PAD) * 2;
end;

procedure TRibbon.PlaceGroupItems(AGroup: TRibbonGroup; const ARect: TRect);
begin
  var LRowH := Sc(CROW_H);
  var LTop := ARect.Top + Sc(CGROUP_PAD);
  var LBodyH := ARect.Height - Sc(CGROUP_PAD) - Sc(CGROUP_CAPTION_H);

  var LX := ARect.Left + Sc(CGROUP_PAD);
  var LColW := 0;
  var LRow := 0;
  var LColStart := LX;

  for var I := 0 to AGroup.Items.Count - 1 do
  begin
    var LItem := AGroup.Items[I];
    LItem.FBounds := TRect.Empty;

    if not LItem.Visible then
    begin
      Continue;
    end;

    var LSize := SizeInState(LItem, GroupState(AGroup));

    LItem.FEffSize := LSize;

    if LItem.Kind = rikSeparator then
    begin
      if LColW > 0 then
      begin
        Inc(LX, LColW + Sc(CITEM_GAP));
        LColW := 0;
        LRow := 0;
      end;

      LItem.FBounds := Rect(LX, LTop, LX + Sc(CSEP_W), LTop + LBodyH);
      Inc(LX, Sc(CSEP_W));
      LColStart := LX;
      Continue;
    end;

    var LIw := MeasureItem(LItem, LSize);

    { 주의: 갤러리는 크기 지정과 무관하게 그룹 높이를 다 쓴다 — 한 행짜리로 두면
      그룹 아래쪽이 통째로 비어 보인다(Office 의 빠른 스타일도 전체 높이다). }
    if (LSize = risLarge) or (LItem.Kind = rikGallery) then
    begin
      if LColW > 0 then
      begin
        Inc(LX, LColW + Sc(CITEM_GAP));
        LColW := 0;
        LRow := 0;
      end;

      LItem.FBounds := Rect(LX, LTop, LX + LIw, LTop + LBodyH);
      Inc(LX, LIw + Sc(CITEM_GAP));
      LColStart := LX;
      Continue;
    end;

    { 작은/보통 — 열 안에서 위에서부터 3행까지 쌓는다. }
    if LRow = 0 then
    begin
      LColStart := LX;
    end;

    LItem.FBounds := Rect(LColStart, LTop + LRow * LRowH, LColStart + LIw,
      LTop + LRow * LRowH + LRowH);

    LColW := Max(LColW, LIw);
    Inc(LRow);

    if LRow >= 3 then
    begin
      Inc(LX, LColW + Sc(CITEM_GAP));
      LColW := 0;
      LRow := 0;
    end;
  end;

  { 주의: 같은 열(같은 Left)의 아이템은 오른쪽 끝을 맞춰 넓힌다.
    안 맞추면 호버 사각형이 글자 길이대로 들쭉날쭉해서 Office 와 확연히 달라 보인다.
    한 번 훑어 열별 최대 오른쪽을 구하고, 두 번째로 훑어 적용한다. }
  for var I := 0 to AGroup.Items.Count - 1 do
  begin
    var LItem := AGroup.Items[I];

    if LItem.FBounds.IsEmpty or (LItem.FEffSize = risLarge) or
       (LItem.Kind = rikSeparator) then
    begin
      Continue;
    end;

    var LRight := LItem.FBounds.Right;

    for var J := 0 to AGroup.Items.Count - 1 do
    begin
      var LOther := AGroup.Items[J];

      if not LOther.FBounds.IsEmpty and (LOther.FEffSize <> risLarge) and
         (LOther.Kind <> rikSeparator) and
         (LOther.FBounds.Left = LItem.FBounds.Left) then
      begin
        LRight := Max(LRight, LOther.FBounds.Right);
      end;
    end;

    LItem.FBounds.Right := LRight;
  end;

  { 얹은 컨트롤은 자리에 맞춰 옮긴다. }
  for var I := 0 to AGroup.Items.Count - 1 do
  begin
    var LItem := AGroup.Items[I];

    if (LItem.Kind = rikControl) and Assigned(LItem.Control) and
       not LItem.FBounds.IsEmpty then
    begin
      { 주의: 컨트롤은 제 높이를 지키고 행 안에서 세로 가운데로 둔다. 행 높이에
        맞춰 눌러 담으면(22-4=18) 글자가 잘린다. 본문 높이는 넘지 않게만 막는다. }
      var LCh := LItem.Control.Height;

      if LCh <= 0 then
      begin
        LCh := LItem.FBounds.Height;
      end;

      LCh := Min(LCh, LBodyH);

      LItem.Control.SetBounds(LItem.FBounds.Left,
        LItem.FBounds.Top + (LItem.FBounds.Height - LCh) div 2,
        LItem.FBounds.Width, LCh);
      LItem.Control.Visible := True;
    end;
  end;
end;

procedure TRibbon.LayoutTabStrip;
begin
  var LTop := 0;

  if QuickAccessRowShown then
  begin
    FQatRect := Rect(0, 0, Width, Sc(CQAT_H));
    LTop := FQatRect.Bottom;
  end
  else
  begin
    FQatRect := TRect.Empty;
  end;

  if HasContextTabs then
  begin
    FContextBandRect := Rect(0, LTop, Width, LTop + Sc(CCTX_H));
    LTop := FContextBandRect.Bottom;
  end
  else
  begin
    FContextBandRect := TRect.Empty;
  end;

  FTabStripRect := Rect(0, LTop, Width, LTop + Sc(CTAB_H));

  { 애플리케이션 단추 }
  var LX := 0;
  if FShowApplicationButton then
  begin
    D2D.SetFont(Font.Name, TabFontSize);
    var LW := Round(D2D.MeasureText(DisplayApplicationCaption).cx) + Sc(CTAB_PAD) * 2;
    FAppRect := Rect(0, FTabStripRect.Top, LW, FTabStripRect.Bottom);
    LX := FAppRect.Right + Sc(4);
  end
  else
  begin
    FAppRect := TRect.Empty;
  end;

  { 탭 머리 }
  D2D.SetFont(Font.Name, TabFontSize);

  for var I := 0 to FTabs.Count - 1 do
  begin
    var LTab := FTabs[I];
    LTab.FTabRect := TRect.Empty;

    if not LTab.Visible then
    begin
      Continue;
    end;

    var LW := Round(D2D.MeasureText(LTab.Caption).cx) + Sc(CTAB_PAD) * 2;
    LTab.FTabRect := Rect(LX, FTabStripRect.Top, LX + LW, FTabStripRect.Bottom);
    Inc(LX, LW);
  end;

  { 접기 단추는 오른쪽 끝에. }
  var LBtn := Sc(CMIN_BTN);
  FMinButtonRect := Rect(Width - LBtn - Sc(6), FTabStripRect.Top + (Sc(CTAB_H) - LBtn) div 2,
    Width - Sc(6), FTabStripRect.Top + (Sc(CTAB_H) - LBtn) div 2 + LBtn);
end;

procedure TRibbon.HideInactiveItems;
begin
  { 주의: 얹은 컨트롤(rikControl)은 진짜 자식 윈도우라, 자리를 안 잡아 준다고 사라지지
    않는다 — 직접 숨겨야 한다. 배치는 '지금 보이는 탭'만 훑으므로 다른 탭의 컨트롤은
    숨길 기회가 아예 없었고, 그래서 홈 탭의 글꼴 콤보가 삽입 탭에서도 떠 있었다.
    접힌 상태에서는 보이는 탭의 컨트롤도 화면에 없으므로 같이 숨긴다. }
  var LActive := GetActiveTab;

  for var T := 0 to FTabs.Count - 1 do
  begin
    var LTab := FTabs[T];

    if (LTab = LActive) and not FMinimized then
    begin
      { 이 탭은 PlaceGroupItems 가 곧 다시 자리를 잡아 준다. }
      Continue;
    end;

    for var G := 0 to LTab.Groups.Count - 1 do
    begin
      var LGrp := LTab.Groups[G];

      for var I := 0 to LGrp.Items.Count - 1 do
      begin
        var LItem := LGrp.Items[I];

        { 화면에 없으면 자리도 없다 — 'FBounds 가 비었다 = 화면에 없다' 를 지킨다. }
        LItem.FBounds := TRect.Empty;

        if (LItem.Kind = rikControl) and Assigned(LItem.Control) then
        begin
          LItem.Control.Visible := False;
        end;
      end;
    end;
  end;
end;

procedure TRibbon.LayoutGroups;
begin
  FGroupAreaRect := Rect(0, FTabStripRect.Bottom, Width,
    FTabStripRect.Bottom + Sc(FGroupHeight));

  { Word 는 펼쳐 있는 동안 접는 꺾쇠를 본문 판의 오른쪽 아래에 둔다. 접혀 있으면 판이 없으니 탭 줄 끝에 남는다. }
  if not FMinimized and not FMinButtonRect.IsEmpty then
  begin
    var LBtn := Sc(CMIN_BTN);

    FMinButtonRect := Rect(Width - Sc(8) - LBtn, FGroupAreaRect.Bottom - Sc(6) - LBtn,
      Width - Sc(8), FGroupAreaRect.Bottom - Sc(6));
  end;

  HideInactiveItems;

  var LTab := GetActiveTab;
  if not Assigned(LTab) or FMinimized then
  begin
    Exit;
  end;

  { 1) 모두 보통 상태로 재 본다. }
  var LStates: TArray<TRibbonGroupState>;
  SetLength(LStates, LTab.Groups.Count);

  var LTotal := Sc(CGROUP_PAD);
  for var I := 0 to LTab.Groups.Count - 1 do
  begin
    LStates[I] := rgsNormal;

    if LTab.Groups[I].Visible then
    begin
      Inc(LTotal, MeasureGroup(LTab.Groups[I], rgsNormal) + Sc(CGROUP_GAP));
    end;
  end;

  var LAvail := Width - Sc(CGROUP_PAD);

  { 접는 꺾쇠의 자리는 그룹이 덮지 않는다 }
  if not FMinButtonRect.IsEmpty then
  begin
    LAvail := FMinButtonRect.Left - Sc(2);
  end;

  { 줄이는 차례 — ShrinkPriority 가 큰 그룹부터, 같으면 오른쪽부터 }
  var LOrder: TArray<Integer>;
  SetLength(LOrder, LTab.Groups.Count);

  for var I := 0 to High(LOrder) do
  begin
    LOrder[I] := High(LOrder) - I;
  end;

  for var I := 1 to High(LOrder) do
  begin
    var LMoved := LOrder[I];
    var J := I - 1;

    while (J >= 0) and (LTab.Groups[LOrder[J]].ShrinkPriority < LTab.Groups[LMoved].ShrinkPriority) do
    begin
      LOrder[J + 1] := LOrder[J];
      Dec(J);
    end;

    LOrder[J + 1] := LMoved;
  end;

  { 2) 넘치면 Word 처럼 <b>오른쪽 그룹부터, 한 그룹을 끝까지</b> 줄인다 — 그 그룹을 압축 → 그림만 → 접힘으로
       낮춰 보고, 그래도 모자라면 그제서야 그 왼쪽 그룹을 건드린다. 왼쪽(가장 자주 쓰는 그룹)은
       오른쪽이 모두 접힐 때까지 제 모습을 지킨다. (Word 를 같은 폭으로 놓고 견준 결과다.) }
  for var LStep := 0 to High(LOrder) do
  begin
    var I := LOrder[LStep];

    if LTotal <= LAvail then
    begin
      Break;
    end;

    if not LTab.Groups[I].Visible then
    begin
      Continue;
    end;

    for var LState := rgsCompact to rgsCollapsed do
    begin
      var LOld := MeasureGroup(LTab.Groups[I], LStates[I]);
      var LNew := MeasureGroup(LTab.Groups[I], LState);

      if LNew < LOld then
      begin
        LStates[I] := LState;
        Dec(LTotal, LOld - LNew);
      end;

      if LTotal <= LAvail then
      begin
        Break;
      end;
    end;
  end;

  { 3) 확정된 상태로 자리를 잡는다. }
  var LX := Sc(CGROUP_PAD);

  for var I := 0 to LTab.Groups.Count - 1 do
  begin
    var LGrp := LTab.Groups[I];
    LGrp.FBounds := TRect.Empty;
    LGrp.FLauncherRect := TRect.Empty;

    if not LGrp.Visible then
    begin
      { 안 보이는 그룹의 아이템은 얹은 컨트롤도 숨긴다. }
      for var K := 0 to LGrp.Items.Count - 1 do
      begin
        LGrp.Items[K].FBounds := TRect.Empty;

        if (LGrp.Items[K].Kind = rikControl) and Assigned(LGrp.Items[K].Control) then
        begin
          LGrp.Items[K].Control.Visible := False;
        end;
      end;

      Continue;
    end;

    LGrp.FState := LStates[I];

    var LW := MeasureGroup(LGrp, LStates[I]);
    LGrp.FBounds := Rect(LX, FGroupAreaRect.Top + Sc(2), LX + LW,
      FGroupAreaRect.Bottom - Sc(2));

    if (LStates[I] = rgsCollapsed) and Assigned(FGroupPopup) and (FGroupPopup.FPopupGroup = LGrp) then
    begin
      { 이 그룹은 지금 판에 떠 있다 — 아이템 자리는 판의 것이니 건드리지 않는다 }
    end
    else
    if LStates[I] = rgsCollapsed then
    begin
      { 접힌 그룹은 아이템 자리를 잡지 않는다 — 눌렀을 때 팝업으로 보여 준다. }
      for var K := 0 to LGrp.Items.Count - 1 do
      begin
        LGrp.Items[K].FBounds := TRect.Empty;

        if (LGrp.Items[K].Kind = rikControl) and Assigned(LGrp.Items[K].Control) then
        begin
          LGrp.Items[K].Control.Visible := False;
        end;
      end;
    end
    else
    begin
      PlaceGroupItems(LGrp, LGrp.FBounds);
    end;

    if LGrp.ShowLauncher and (LStates[I] <> rgsCollapsed) then
    begin
      var LSz := Sc(CLAUNCHER);
      LGrp.FLauncherRect := Rect(LGrp.FBounds.Right - LSz - Sc(3),
        LGrp.FBounds.Bottom - LSz - Sc(1),
        LGrp.FBounds.Right - Sc(3), LGrp.FBounds.Bottom - Sc(1));
    end;

    Inc(LX, LW + Sc(CGROUP_GAP));
  end;
end;

procedure TRibbon.Relayout;
begin
  if Assigned(FPopupGallery) then
  begin
    FQatRect := TRect.Empty;
    FQatCustomRect := TRect.Empty;
    FContextBandRect := TRect.Empty;
    FTabStripRect := TRect.Empty;
    FAppRect := TRect.Empty;
    FMinButtonRect := TRect.Empty;
    FGroupAreaRect := ClientRect;
    FLayoutValid := True;
    Exit;
  end;

  if Assigned(FPopupGroup) then
  begin
    { 접힌 그룹의 판 — 그룹 하나를 줄이지 않은 모습으로 }
    FQatRect := TRect.Empty;
    FQatCustomRect := TRect.Empty;
    FContextBandRect := TRect.Empty;
    FTabStripRect := TRect.Empty;
    FAppRect := TRect.Empty;
    FMinButtonRect := TRect.Empty;
    FGroupAreaRect := ClientRect;
    FPopupBounds := Rect(Sc(CGROUP_PAD), Sc(2), Width - Sc(CGROUP_PAD), Height - Sc(2));
    PlaceGroupItems(FPopupGroup, FPopupBounds);

    FPopupLauncherRect := TRect.Empty;
    if FPopupGroup.ShowLauncher then
    begin
      var LSz := Sc(CLAUNCHER);
      FPopupLauncherRect := Rect(FPopupBounds.Right - LSz - Sc(3), FPopupBounds.Bottom - LSz - Sc(1),
        FPopupBounds.Right - Sc(3), FPopupBounds.Bottom - Sc(1));
    end;

    FLayoutValid := True;
    Exit;
  end;

  { QAT 아이템 자리 — 왼쪽부터 한 칸씩. }
  var LQx := Sc(6);
  var LBtn := Sc(CQAT_BTN);

  for var I := 0 to FQuickAccess.Count - 1 do
  begin
    var LItem := FQuickAccess[I];
    LItem.FBounds := TRect.Empty;
    LItem.FEffSize := risSmall;

    if not LItem.Visible or not QuickAccessRowShown then
    begin
      Continue;
    end;

    LItem.FBounds := Rect(LQx, Sc(1), LQx + LBtn, Sc(1) + LBtn);
    Inc(LQx, LBtn + Sc(1));
  end;

  { 주의: QAT 오른쪽 끝의 '사용자 지정' 꺾쇠 — Office 에 늘 있는 단추다.
    이것이 없으면 QAT 를 손볼 방법이 우클릭뿐이라 발견하기 어렵다. }
  if QuickAccessRowShown then
  begin
    FQatCustomRect := Rect(LQx, Sc(1), LQx + LBtn, Sc(1) + LBtn);
  end
  else
  begin
    FQatCustomRect := TRect.Empty;
  end;

  LayoutTabStrip;
  LayoutGroups;

  FLayoutValid := True;
end;

function TRibbon.TabAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].Visible and FTabs[I].FTabRect.Contains(Point(AX, AY)) then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TRibbon.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  var LTab := TabAt(AX, AY);
  if (LTab >= 0) and (LTab < FTabs.Count) then
  begin
    Exit(FTabs[LTab]);
  end;

  Result := ItemAt(AX, AY);

  { 아이템이 아닌 그룹 안(캡션 줄·빈 자리)이면 그 그룹. 구분선은 실행 중에는 눌리지 않지만 디자인 중에는 고를 수 있다. }
  if Result = nil then
  begin
    for var LGrp in ShownGroups do
    begin
      for var I := 0 to LGrp.Items.Count - 1 do
      begin
        if (LGrp.Items[I].Kind = rikSeparator) and LGrp.Items[I].FBounds.Contains(Point(AX, AY)) then
        begin
          Exit(LGrp.Items[I]);
        end;
      end;

      if LGrp.FBounds.Contains(Point(AX, AY)) then
      begin
        Exit(LGrp);
      end;
    end;
  end;
end;

procedure TRibbon.DesignItemClick(AItem: TPersistent);
begin
  if (AItem is TRibbonTab) and (TRibbonTab(AItem).Index <> FActiveTabIndex) then
  begin
    ActiveTabIndex := TRibbonTab(AItem).Index;
    DesignModified(Self);
  end;
end;

function TRibbon.ItemAt(AX, AY: Integer): TRibbonItem;
begin
  Result := nil;
  var LPt := Point(AX, AY);

  { QAT 먼저 — 위쪽 줄이라 그룹과 겹치지 않는다. }
  for var I := 0 to FQuickAccess.Count - 1 do
  begin
    if FQuickAccess[I].FBounds.Contains(LPt) then
    begin
      Result := FQuickAccess[I];
      Exit;
    end;
  end;

  for var LGrp in ShownGroups do
  begin
    for var I := 0 to LGrp.Items.Count - 1 do
    begin
      var LItem := LGrp.Items[I];

      if (LItem.Kind <> rikSeparator) and LItem.FBounds.Contains(LPt) then
      begin
        Result := LItem;
        Exit;
      end;
    end;
  end;
end;

function TRibbon.UIAItemHelp(AItem: TRibbonItem): string;
begin
  Result := '';

  { 이름뿐인 툴팁은 내지 않는다 — 화면 리더가 같은 말을 두 번 읽는다 }
  if (AItem.ShortcutText <> '') or (AItem.Description <> '') or
     ((AItem.Hint <> '') and (AItem.DisplayCaption <> '') and not SameText(AItem.Hint, AItem.DisplayCaption)) then
  begin
    Result := BuildItemHint(AItem);
  end;
end;

function TRibbon.BuildItemHint(AItem: TRibbonItem): string;
begin
  { 주의: Office 식 '큰 툴팁' — 제목(굵게) + 단축키 + 설명.
    새 팝업을 만들지 않고 이미 있는 THintWindow 의 HTML 힌트를 쓴다. }
  Result := '';

  if not Assigned(AItem) then
  begin
    Exit;
  end;

  var LTitle := AItem.DisplayCaption;

  if LTitle = '' then
  begin
    LTitle := AItem.Hint;
  end;

  if LTitle = '' then
  begin
    Exit;
  end;

  Result := '<b>' + LTitle + '</b>';

  if AItem.ShortcutText <> '' then
  begin
    Result := Result + ' <kbd>' + AItem.ShortcutText + '</kbd>';
  end;

  var LBody := AItem.Description;

  if LBody = '' then
  begin
    LBody := AItem.Hint;
  end;

  { 제목과 같은 글이면 한 번만 보여 준다. }
  if (LBody <> '') and not SameText(LBody, LTitle) then
  begin
    Result := Result + '<br>' + LBody;
  end;
end;

{ 떠 있는 리본 바깥을 눌렀는지 감시한다. WH_MOUSE 는 <b>스레드 로컬</b> 훅이라
  이 앱의 UI 스레드에만 걸린다(Vcl.HintWindow 와 같은 관용구). }
function RibbonMouseHookProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  if (ACode >= 0) and Assigned(GFloatingRibbon) then
  begin
    case AWParam of
      WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN,
      WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN, WM_NCMBUTTONDOWN:
        begin
          GFloatingRibbon.CollapseIfOutside(PMouseHookStruct(ALParam)^.pt);
        end;
    end;
  end;

  Result := CallNextHookEx(GRibbonMouseHook, ACode, AWParam, ALParam);
end;

function RibbonKeyHookProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  { 주의: WH_GETMESSAGE 로 본다 — WH_KEYBOARD 는 큐에 부쳐진 키(자동화·접근성 도구)를 보지 못한다.
    꺼낸 메시지일 때만(PM_REMOVE) 다루고, 삼킬 때는 WM_NULL 로 바꾼다. }
  if (ACode = HC_ACTION) and (AWParam = PM_REMOVE) and Assigned(GRibbons) then
  begin
    var LMsg := PMsg(ALParam);

    if (LMsg^.message = WM_KEYDOWN) or (LMsg^.message = WM_SYSKEYDOWN) or
       (LMsg^.message = WM_KEYUP) or (LMsg^.message = WM_SYSKEYUP) then
    begin
      var LRoot := GetAncestor(LMsg^.hwnd, GA_ROOT);

      for var I := 0 to GRibbons.Count - 1 do
      begin
        var LRibbon := GRibbons[I];

        if Assigned(LRibbon.FPopupOwner) or (csDesigning in LRibbon.ComponentState) or
           (csDestroying in LRibbon.ComponentState) or not LRibbon.Showing then
        begin
          Continue;
        end;

        { 주의: 폼의 Handle 이 아니라 리본이 얹힌 <b>실제 창</b>으로 견준다 — 창 없는 컨트롤이라 그 둘은 다르다 }
        var LWindow := LRibbon.WindowControl;

        if not Assigned(LWindow) or not LWindow.HandleAllocated or
           (GetAncestor(LWindow.Handle, GA_ROOT) <> LRoot) then
        begin
          Continue;
        end;

        var LDown := (LMsg^.message = WM_KEYDOWN) or (LMsg^.message = WM_SYSKEYDOWN);

        if LRibbon.HookKey(Word(LMsg^.wParam), LDown, LDown and ((LMsg^.lParam and $40000000) <> 0)) then
        begin
          LMsg^.message := WM_NULL;
        end;

        Break;
      end;
    end;
  end;

  Result := CallNextHookEx(GRibbonKeyHook, ACode, AWParam, ALParam);
end;

procedure RegisterRibbon(ARibbon: TRibbon);
begin
  if not Assigned(GRibbons) then
  begin
    GRibbons := TList<TRibbon>.Create;
  end;

  GRibbons.Add(ARibbon);

  if GRibbonKeyHook = 0 then
  begin
    GRibbonKeyHook := SetWindowsHookEx(WH_GETMESSAGE, @RibbonKeyHookProc, 0, GetCurrentThreadId);
  end;
end;

procedure UnregisterRibbon(ARibbon: TRibbon);
begin
  if not Assigned(GRibbons) then
  begin
    Exit;
  end;

  GRibbons.Remove(ARibbon);

  if GRibbons.Count = 0 then
  begin
    if GRibbonKeyHook <> 0 then
    begin
      UnhookWindowsHookEx(GRibbonKeyHook);
      GRibbonKeyHook := 0;
    end;

    FreeAndNil(GRibbons);
  end;
end;

function TRibbon.HookKey(AKey: Word; ADown, ARepeat: Boolean): Boolean;
begin
  Result := False;

  if ADown then
  begin
    FKeyboardActive := True;
  end;

  { 판·메뉴·백스테이지가 떠 있는 동안은 그쪽이 키를 받는다 }
  if Assigned(FGroupPopup) or (FPopupDepth > 0) or HasActivePopupControl or
     (Assigned(FBackstage) and FBackstage.Visible) then
  begin
    FAltAlone := False;
    Exit;
  end;

  if AKey = VK_MENU then
  begin
    if ADown then
    begin
      if not ARepeat then
      begin
        FAltAlone := True;
      end;

      Exit;
    end;

    { Alt 를 단독으로 눌렀다 떼면 키팁을 켜고 끈다. 키를 삼킨다 — 안 그러면 창의 시스템 메뉴가 함께 열린다. }
    if FAltAlone then
    begin
      FAltAlone := False;

      if FKeyTipStage = ktsNone then
      begin
        BeginKeyTips;
      end
      else
      begin
        EndKeyTips;
        CollapseTemporary;
      end;

      Result := True;
    end;

    Exit;
  end;

  if ADown then
  begin
    FAltAlone := False;
  end;

  if FKeyTipStage = ktsNone then
  begin
    { Office 관례 — Ctrl+F1 로 리본을 접었다 편다(포커스가 어디 있든). }
    if ADown and (AKey = VK_F1) and (GetKeyState(VK_CONTROL) < 0) then
    begin
      if not ARepeat then
      begin
        Minimized := not Minimized;
      end;

      Result := True;
    end;

    Exit;
  end;

  { 키팁이 떠 있다. Alt 를 누른 채 치는 글자는 CM_DIALOGCHAR 로 온다. }
  if (GetKeyState(VK_MENU) < 0) or (AKey in [VK_SHIFT, VK_CONTROL]) then
  begin
    Exit;
  end;

  case AKey of
    VK_ESCAPE:
    begin
      if ADown then
      begin
        { 한 단계 물러난다 — 친 글자 → 탭 선택 → 해제 }
        if FKeyTipTyped <> '' then
        begin
          FKeyTipTyped := '';
          Invalidate;
        end
        else
        if FKeyTipStage = ktsItems then
        begin
          BeginKeyTips;
          CollapseTemporary;
        end
        else
        begin
          EndKeyTips;
        end;
      end;

      Result := True;
    end;

    Ord('A')..Ord('Z'), Ord('0')..Ord('9'):
    begin
      { 맞는 키팁이 없는 글자는 버린다(Office) — 문서에 글자가 들어가면 안 된다 }
      if ADown then
      begin
        ProcessKeyTip(Char(AKey));
      end;

      Result := True;
    end;

    VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN, VK_TAB:
    begin
      { 화살표를 누르면 키팁이 꺼지고 리본 안을 키보드로 다닌다 — 포커스를 리본으로 옮기면 이 키부터 리본이 받는다 }
      if ADown then
      begin
        EndKeyTips;

        if CanFocus then
        begin
          SetFocus;
        end;
      end;
    end;
  else
    if ADown then
    begin
      EndKeyTips;
      CollapseTemporary;
    end;
  end;
end;

procedure InstallRibbonMouseHook(ARibbon: TRibbon);
begin
  GFloatingRibbon := ARibbon;

  if GRibbonMouseHook = 0 then
  begin
    GRibbonMouseHook := SetWindowsHookEx(WH_MOUSE, @RibbonMouseHookProc, 0,
      GetCurrentThreadId);
  end;
end;

procedure RemoveRibbonMouseHook(ARibbon: TRibbon);
begin
  { 내가 건 훅일 때만 거둔다 — 남의 것을 끊으면 그쪽이 영영 안 닫힌다. }
  if GFloatingRibbon <> ARibbon then
  begin
    Exit;
  end;

  GFloatingRibbon := nil;

  if GRibbonMouseHook <> 0 then
  begin
    UnhookWindowsHookEx(GRibbonMouseHook);
    GRibbonMouseHook := 0;
  end;
end;

procedure TRibbon.PopupMenuAt(AMenu: TPopupMenu; AX, AY: Integer);
begin
  if not Assigned(AMenu) then
  begin
    Exit;
  end;

  Inc(FPopupDepth);
  try
    AMenu.Popup(AX, AY);
  finally
    Dec(FPopupDepth);
  end;
end;

procedure TRibbon.CollapseIfOutside(const AScreenPt: TPoint);
begin
  if not FTempExpanded then
  begin
    Exit;
  end;

  { 주의: 드롭다운이 떠 있는 동안의 클릭은 '바깥'이 아니다 — 메뉴는 리본과 다른 창이라
    이 검사를 빼면 메뉴 항목을 고르는 순간 리본이 먼저 접혀 자리가 흔들린다. }
  if FPopupDepth > 0 then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  var LPt := ScreenToClient(AScreenPt);

  if ClientRect.Contains(LPt) then
  begin
    Exit;   { 리본 안이면 그대로 둔다 }
  end;

  CollapseTemporary;
end;

procedure TRibbon.BeginLayoutFreeze;
begin
  if not Assigned(Parent) or not Parent.HandleAllocated then
  begin
    Exit;
  end;

  { 이 순간부터 부모와 그 자식들은 화면에 아무것도 올리지 않는다 —
    재배치 중의 SetWindowPos 가 만드는 중간 상태가 아예 보이지 않는다. }
  SendMessage(Parent.Handle, WM_SETREDRAW, 0, 0);
end;

procedure TRibbon.EndLayoutFreeze;
begin
  if not Assigned(Parent) or not Parent.HandleAllocated then
  begin
    Exit;
  end;

  SendMessage(Parent.Handle, WM_SETREDRAW, 1, 0);

  { 주의: 재도색을 끈 동안에는 무효 영역이 쌓이지 않는다 — 켠 뒤 <b>직접</b> 전체를
    무효화해야 한다. RDW_ALLCHILDREN 으로 형제까지, RDW_UPDATENOW 로 지금 당장. }
  RedrawWindow(Parent.Handle, nil, 0,
    RDW_INVALIDATE or RDW_ALLCHILDREN or RDW_UPDATENOW or RDW_ERASE);
end;

procedure TRibbon.BeginTempExpand;
begin
  if FTempExpanded or not FMinimized then
  begin
    Exit;
  end;

  FTempExpanded := True;
  FMinimized := False;   { 그룹 영역을 그리도록 — 프로퍼티를 거치면 Align 처리와 엉킨다 }

  { 주의: 본문을 밀지 않고 <b>덮는다</b>. alTop 인 채로 높이만 키우면 VCL 정렬이 다시 돌아
    아래 본문이 통째로 밀려 내려간다 — Office 의 접힌 리본은 떠 있는 판으로 펼쳐진다.
    백스테이지와 같은 수법: 정렬에서 빠져나와 앞으로 끌어올린다.

    주의: 배치를 한 번만 돌게 묶는다. Align 과 Height 를 따로 건드리면 부모가 두 번
    재정렬되고, 그 사이 잠깐 드러나는 띠가 칠해지지 않아 검게 번쩍인다. }
  BeginLayoutFreeze;
  try
    if Assigned(Parent) then
    begin
      Parent.DisableAlign;
    end;

    try
      if Align = alTop then
      begin
        FFloatRestore := True;
        Align := alNone;
        Anchors := [akLeft, akTop, akRight];
      end;

      Height := CalcHeight;
    finally
      if Assigned(Parent) then
      begin
        Parent.EnableAlign;
      end;
    end;

    BringToFront;

    { 떠 있는 동안에만 훅을 건다 — 바깥을 누르면 도로 접는다. }
    InstallRibbonMouseHook(Self);

    InvalidateLayout;
    HideInactiveItems;   { 보이지 않게 될 탭의 얹은 컨트롤 정리 }
  finally
    EndLayoutFreeze;
  end;

  UpdateShownItemActions(Self);
end;

procedure TRibbon.CollapseTemporary;
begin
  { 잠시 펼친 상태였다면 도로 접는다. }
  if not FTempExpanded then
  begin
    Exit;
  end;

  FTempExpanded := False;
  FMinimized := True;

  RemoveRibbonMouseHook(Self);

  { 주의: 순서가 중요하다. Align 을 먼저 되돌리면 그 순간 리본은 아직 '펼친
    높이' 라 부모가 그 높이로 한 번 배치하고(본문이 리본 높이만큼 통째로 내려감),
    이어서 Height 를 줄이며 다시 배치한다 — 그 사이 드러난 띠가 칠해지지 않아
    검게 번쩍인다. 정렬 밖(alNone)에 있는 동안 높이를 먼저 줄이면 부모 재정렬은
    Align 복귀 때 한 번만 일어난다. }
  BeginLayoutFreeze;
  try
    if Assigned(Parent) then
    begin
      Parent.DisableAlign;
    end;

    try
      Height := CalcHeight;   { alNone 이라 이 대입은 부모를 건드리지 않는다 }

      if FFloatRestore then
      begin
        FFloatRestore := False;
        Align := alTop;   { 이미 최종 높이 — 배치가 한 번만 돈다 }
      end;
    finally
      if Assigned(Parent) then
      begin
        Parent.EnableAlign;
      end;
    end;

    InvalidateLayout;

    { 주의: 접히는 쪽이라 여기가 가장 중요하다. }
    HideInactiveItems;
  finally
    EndLayoutFreeze;
  end;
end;

/// <summary>갤러리의 마지막 줄이 시작하는 선택지 인덱스.</summary>
function GalleryLastRow(AItem: TRibbonItem): Integer;
begin
  Result := 0;
  if AItem.Choices.Count > 0 then
  begin
    Result := ((AItem.Choices.Count - 1) div CGALLERY_SHOWN) * CGALLERY_SHOWN;
  end;
end;

function TRibbon.GalleryButtonStrip(AItem: TRibbonItem): TRect;
begin
  Result := TRect.Empty;

  if not Assigned(AItem) or (AItem.Kind <> rikGallery) or AItem.FBounds.IsEmpty then
  begin
    Exit;
  end;

  var LW := Sc(CGALLERY_BTN_W);

  if AItem.FBounds.Width <= LW * 2 then
  begin
    Exit;
  end;

  Result := Rect(AItem.FBounds.Right - LW, AItem.FBounds.Top,
    AItem.FBounds.Right, AItem.FBounds.Bottom);
end;

function TRibbon.GalleryButtonAt(AItem: TRibbonItem; AX, AY: Integer): Integer;
begin
  Result := -1;

  var LStrip := GalleryButtonStrip(AItem);

  if LStrip.IsEmpty or not LStrip.Contains(Point(AX, AY)) then
  begin
    Exit;
  end;

  { 띠를 위에서부터 3등분 — ▲ / ▼ / ⌄(펼침). Office 와 같은 배치다. }
  var LThird := LStrip.Height div 3;

  if LThird <= 0 then
  begin
    Exit(2);
  end;

  Result := Min(2, (AY - LStrip.Top) div LThird);
end;

procedure TRibbon.ScrollGallery(AItem: TRibbonItem; ADelta: Integer);
begin
  if not Assigned(AItem) or (AItem.Kind <> rikGallery) then
  begin
    Exit;
  end;

  { Office 의 갤러리는 <b>한 줄씩</b> 넘긴다 — 보이는 칸 수가 한 줄이다. 마지막 줄은 덜 찰 수 있다. }
  var LMaxTop := GalleryLastRow(AItem);
  var LNew := Max(0, Min(LMaxTop, AItem.FGalleryTop + ADelta * CGALLERY_SHOWN));

  if LNew = AItem.FGalleryTop then
  begin
    Exit;
  end;

  AItem.FGalleryTop := LNew;
  Invalidate;
end;

function TRibbon.GalleryCellAt(AItem: TRibbonItem; AX: Integer): Integer;
begin
  Result := -1;

  if not Assigned(AItem) or (AItem.Kind <> rikGallery) then
  begin
    Exit;
  end;

  { 오른쪽 단추 띠는 칸이 아니다. }
  var LStrip := GalleryButtonStrip(AItem);

  if not LStrip.IsEmpty and (AX >= LStrip.Left) then
  begin
    Exit;
  end;

  var LCell := GalleryCellWidth(AItem);

  if LCell <= 0 then
  begin
    Exit;
  end;

  var LSlot := (AX - AItem.FBounds.Left - Sc(2)) div LCell;

  if (LSlot < 0) or (LSlot >= CGALLERY_SHOWN) then
  begin
    Exit;
  end;

  { 주의: 슬롯이 아니라 <b>선택지 인덱스</b>를 돌려준다 — 굴려 놓은 만큼 더해야 한다.
    이걸 빠뜨리면 스크롤한 뒤 엉뚱한 항목이 골라진다. }
  var LIdx := AItem.FGalleryTop + LSlot;

  if LIdx < AItem.Choices.Count then
  begin
    Result := LIdx;
  end;
end;

procedure TRibbon.ShowGalleryDropdown(AItem: TRibbonItem);
begin
  { 갤러리 펼침 — Office 처럼 선택지 전부를 <b>격자 판</b>으로 낸다. 판은 리본 안의 갤러리 자리를 덮고 뜬다. }
  if not Assigned(AItem) or (AItem.Choices.Count = 0) or Assigned(FGalleryWindow) or Assigned(FPopupGallery) then
  begin
    Exit;
  end;

  { 갤러리가 아닌 아이템의 선택지(드롭다운 단추)는 메뉴다 }
  if AItem.Kind <> rikGallery then
  begin
    var LMenu := TPopupMenu.Create(Self);
    try
      for var I := 0 to AItem.Choices.Count - 1 do
      begin
        var LMi := LMenu.AddItem(AItem.Choices[I], ExecuteHandler(AItem, I));

        if Assigned(LMi) then
        begin
          { 배타 선택이므로 가운데 점 표기 }
          LMi.GroupIndex := 1;
          LMi.Checked := I = AItem.ChoiceIndex;
        end;
      end;

      var LMenuAt := ClientToScreen(Point(AItem.FBounds.Left, AItem.FBounds.Bottom));
      PopupMenuAt(LMenu, LMenuAt.X, LMenuAt.Y);
    finally
      LMenu.Free;
    end;

    Exit;
  end;

  var LPanel := TRibbon.Create(nil);
  var LPopup: TPopupControl := nil;
  try
    LPanel.FPopupOwner := Self;
    LPanel.FPopupGallery := AItem;
    LPanel.FGalleryHot := Max(0, AItem.ChoiceIndex);
    LPanel.FGroupHeight := FGroupHeight;
    LPanel.Align := alNone;
    LPanel.Font := Font;

    { 보이는 줄 수만큼의 크기 — 줄이 더 있으면 굴린다(막대 자리만큼 넓힌다) }
    var LRows := Min(CGALLERY_PANEL_ROWS, LPanel.GalleryPanelRows);
    var LRowEnd := LPanel.GalleryPanelCell(CGALLERY_SHOWN - 1);
    var LLast := LPanel.GalleryPanelCell((LRows - 1) * CGALLERY_SHOWN);
    var LBarW := if LPanel.GalleryPanelRows > CGALLERY_PANEL_ROWS then Sc(5) else 0;

    LPanel.SetBounds(0, 0, LRowEnd.Right + Sc(5) + LBarW, LLast.Bottom + Sc(4));
    LPanel.ShowGalleryPanelCell(LPanel.FGalleryHot);

    LPopup := TPopupControl.CreatePopup(LPanel);
    FGalleryWindow := LPopup;
    FGalleryPanel := LPanel;
    FPendingChoice := -1;

    var LPt := ClientToScreen(Point(AItem.FBounds.Left, AItem.FBounds.Top));

    Inc(FPopupDepth);
    try
      LPopup.Opener := Self;
      LPopup.ShowAt(LPt.X, LPt.Y);
    finally
      Dec(FPopupDepth);
    end;
  finally
    FGalleryWindow := nil;
    FGalleryPanel := nil;
    LPanel.FPopupGallery := nil;
    LPanel.FPopupOwner := nil;
    LPanel.Parent := nil;
    LPopup.Free;
    LPanel.Free;
    Invalidate;
  end;

  { 판에서 고른 칸을 이제 실행한다 }
  var LChoice := FPendingChoice;
  FPendingChoice := -1;

  if (LChoice >= 0) and (LChoice < AItem.Choices.Count) then
  begin
    AItem.ChoiceIndex := LChoice;
    { 리본 안의 갤러리는 고른 칸이 있는 줄을 보여 준다(Office) }
    AItem.FGalleryTop := (LChoice div CGALLERY_SHOWN) * CGALLERY_SHOWN;
    ExecuteItem(AItem);
  end;
end;

procedure TRibbon.ActivateItem(AItem: TRibbonItem);
begin
  if not Assigned(AItem) or not AItem.DisplayEnabled then
  begin
    Exit;
  end;

  { 메뉴를 여는 것이 본업인 종류만 펼친다 — 나머지는(split 포함) 주 명령을 실행한다.
    split 의 화살표는 좌표가 있어야 가려낼 수 있으므로 키보드에서는 Alt+↓ 로 연다. }
  case AItem.Kind of
    rikDropdown:
    begin
      ShowItemDropdown(AItem);
    end;

    rikGallery:
    begin
      ShowGalleryDropdown(AItem);
    end;
  else
    ExecuteItem(AItem);
  end;
end;

procedure TRibbon.DoEnter;
begin
  inherited DoEnter;

  { 들어오면 탭 줄부터 — 아무 데도 앉지 않은 채로 두면 화살표가 어디서 시작할지 알 수 없다. }
  Invalidate;
end;

procedure TRibbon.DoExit;
begin
  { 나갈 때 키보드 자리를 지운다 — 포커스가 없는데 포커스 사각이 남아 있으면
    지금 어디에 입력이 가는지 잘못 알려 준다. }
  FKeyItem := nil;
  FAltAlone := False;

  { 배지도 걷는다 — 다음 글자를 받을 곳이 없는데 배지만 떠 있으면 안내가 거짓이 된다.
    (호스트가 TRibbonForm 이면 그쪽이 계속 받으므로 그때는 폼이 다시 켠다.) }
  EndKeyTips;

  Invalidate;

  inherited DoExit;
end;

function TRibbon.KeyItems: TArray<TRibbonItem>;
begin
  Result := nil;

  var LList := TList<TRibbonItem>.Create;
  try
    for var LGroup in ShownGroups do
    begin
      if not LGroup.Visible then
      begin
        Continue;
      end;

      { 접힌 그룹은 아이템이 배치되지 않는다 — 그룹 자체가 하나의 단추처럼 동작하므로
        아래 Bounds 검사에서 자연히 걸러진다. }
      for var I := 0 to LGroup.Items.Count - 1 do
      begin
        var LItem := LGroup.Items[I];

        if LItem.FBounds.IsEmpty or not LItem.Visible or not LItem.DisplayEnabled then
        begin
          Continue;
        end;

        if LItem.Kind in [rikSeparator, rikControl] then
        begin
          Continue;
        end;

        LList.Add(LItem);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TRibbon.IsApplicationKeyTipStored: Boolean;
begin
  Result := FApplicationKeyTip <> 'F';
end;

procedure TRibbon.ApplicationButtonClick;
begin
  if Assigned(FBackstage) then
  begin
    FBackstage.Open;
  end;

  if Assigned(FOnApplicationClick) then
  begin
    FOnApplicationClick(Self);
  end;
end;

function TRibbon.MoveKeyItemVertical(ADown: Boolean): Boolean;
begin
  Result := False;

  if not Assigned(FKeyItem) then
  begin
    Exit;
  end;

  { 같은 세로줄(가로로 겹치는 것) 가운데 그 방향으로 가장 가까운 아이템 }
  var LFrom := FKeyItem.FBounds;
  var LBest: TRibbonItem := nil;
  var LBestGap := MaxInt;

  for var LItem in KeyItems do
  begin
    var LTo := LItem.FBounds;

    if (LItem = FKeyItem) or (LTo.Right <= LFrom.Left) or (LTo.Left >= LFrom.Right) then
    begin
      Continue;
    end;

    var LGap := if ADown then LTo.Top - LFrom.Bottom else LFrom.Top - LTo.Bottom;

    if (LGap >= -Sc(1)) and (LGap < LBestGap) then
    begin
      LBestGap := LGap;
      LBest := LItem;
    end;
  end;

  if Assigned(LBest) then
  begin
    SetKeyItem(LBest);
    Result := True;
  end;
end;

procedure TRibbon.MoveKeyItem(ADelta: Integer);
begin
  var LItems := KeyItems;
  if Length(LItems) = 0 then
  begin
    Exit;
  end;

  var LIndex := -1;
  for var I := 0 to High(LItems) do
  begin
    if LItems[I] = FKeyItem then
    begin
      LIndex := I;
      Break;
    end;
  end;

  { 아직 아이템에 앉지 않았으면(탭 줄) 방향에 맞는 끝에서 시작한다. }
  if LIndex < 0 then
  begin
    if ADelta >= 0 then
    begin
      SetKeyItem(LItems[0]);
    end
    else
    begin
      SetKeyItem(LItems[High(LItems)]);
    end;

    Exit;
  end;

  { 끝에서 순환하지 않는다 — 되감기면 지금 어디인지 놓치기 쉽다(트리·칸반과 같은 규칙). }
  LIndex := EnsureRange(LIndex + ADelta, 0, High(LItems));
  SetKeyItem(LItems[LIndex]);
end;

procedure TRibbon.SetKeyItem(AItem: TRibbonItem);
begin
  if FKeyItem = AItem then
  begin
    Exit;
  end;

  FKeyItem := AItem;
  Invalidate;
end;

procedure TRibbon.KeyPress(var AKey: Char);
begin
  { 주의: 키팁 2단계 — Alt 를 뗀 뒤에는 '맨 글자'를 키팁으로 받는다.
    (Alt 를 누른 채 친 글자는 CM_DIALOGCHAR 로 리본이 직접 받는다.) }
  if (FKeyTipStage <> ktsNone) and ProcessKeyTip(AKey) then
  begin
    AKey := #0;
    Exit;
  end;

  inherited KeyPress(AKey);
end;

procedure TRibbon.KeyUp(var AKey: Word; AShift: TShiftState);
begin
  if (AKey = VK_MENU) and FAltAlone then
  begin
    FAltAlone := False;

    if FKeyTipStage = ktsNone then
    begin
      BeginKeyTips;
    end
    else
    begin
      EndKeyTips;
    end;

    { 키를 소비한다 — 안 그러면 창의 시스템 메뉴가 함께 열린다. }
    AKey := 0;
    Exit;
  end;

  inherited KeyUp(AKey, AShift);
end;

procedure TRibbon.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if not FKeyboardActive then
  begin
    FKeyboardActive := True;
    Invalidate;
  end;

  { 펼친 갤러리 판 — 화살표로 칸을 옮기고 Enter 로 고른다 }
  if Assigned(FPopupGallery) then
  begin
    var LCount := FPopupGallery.Choices.Count;
    var LNew := FGalleryHot;

    case AKey of
      VK_LEFT: Dec(LNew);
      VK_RIGHT: Inc(LNew);
      VK_UP: Dec(LNew, CGALLERY_SHOWN);
      VK_DOWN: Inc(LNew, CGALLERY_SHOWN);
      VK_HOME: LNew := 0;
      VK_END: LNew := LCount - 1;
      VK_RETURN, VK_SPACE:
      begin
        PickGalleryPanelCell(FGalleryHot);
        AKey := 0;
        Exit;
      end;
    else
      inherited KeyDown(AKey, AShift);
      Exit;
    end;

    if (LNew >= 0) and (LNew < LCount) then
    begin
      FGalleryHot := LNew;
      ShowGalleryPanelCell(LNew);
      Invalidate;
    end;

    AKey := 0;
    Exit;
  end;

  { Alt 단독 여부 판정 — Alt 가 눌리면 후보로 두고, 다른 키가 오면 취소한다.
    (TRibbonForm 과 같은 규칙. 폼이 있으면 폼이 먼저 소비하므로 겹치지 않는다.) }
  FAltAlone := AKey = VK_MENU;

  { Office 관례 — Ctrl+F1 로 리본을 접었다 편다. }
  if (AKey = VK_F1) and (ssCtrl in AShift) then
  begin
    Minimized := not Minimized;
    AKey := 0;
    Exit;
  end;

  { 키팁이 떠 있는 동안 Esc 는 한 단계 물러난다 — 2단계면 탭 선택으로, 1단계면 해제.
    주의: 아래의 '아이템 → 탭 줄' Esc 보다 <b>먼저</b> 본다. 배지가 떠 있는데 키보드 자리만
    올라가면 배지가 남아 무엇이 켜져 있는지 알 수 없다. }
  if (AKey = VK_ESCAPE) and (FKeyTipStage <> ktsNone) then
  begin
    { 여러 글자 키팁을 치던 중이면 친 글자부터 지운다 }
    if FKeyTipTyped <> '' then
    begin
      FKeyTipTyped := '';
      Invalidate;
    end
    else
    if (FKeyTipStage = ktsItems) and not Assigned(FPopupGroup) then
    begin
      BeginKeyTips;
    end
    else
    begin
      EndKeyTips;

      { 판의 키팁에서 물러나면 판이 닫힌다 }
      if Assigned(FPopupOwner) then
      begin
        FPopupOwner.CloseGroupPopup;
      end;
    end;

    AKey := 0;
    Exit;
  end;

  { Alt+↓ / F4 — 펼칠 수 있는 아이템을 명시적으로 연다(콤보 관례). }
  if Assigned(FKeyItem) and
     (((AKey = VK_DOWN) and (ssAlt in AShift)) or (AKey = VK_F4)) then
  begin
    if FKeyItem.Kind in [rikDropdown, rikSplit, rikGallery] then
    begin
      if FKeyItem.Kind = rikGallery then
      begin
        ShowGalleryDropdown(FKeyItem);
      end
      else
      begin
        ShowItemDropdown(FKeyItem);
      end;

      AKey := 0;
      Exit;
    end;
  end;

  case AKey of
    VK_LEFT:
    begin
      if Assigned(FKeyItem) then
      begin
        MoveKeyItem(-1);
      end
      else
      begin
        ActiveTabIndex := ActiveTabIndex - 1;
      end;

      AKey := 0;
    end;

    VK_RIGHT:
    begin
      if Assigned(FKeyItem) then
      begin
        MoveKeyItem(1);
      end
      else
      begin
        ActiveTabIndex := ActiveTabIndex + 1;
      end;

      AKey := 0;
    end;

    VK_DOWN:
    begin
      if not Assigned(FKeyItem) then
      begin
        { 접혀 있으면 먼저 펼친다 — 아이템이 배치돼 있어야 앉을 자리가 생긴다. }
        if FMinimized and not FTempExpanded then
        begin
          BeginTempExpand;
        end;

        MoveKeyItem(1);
      end
      else
      begin
        { 세 줄로 쌓인 단추 사이를 오르내린다(Office) }
        MoveKeyItemVertical(True);
      end;

      AKey := 0;
    end;

    VK_UP:
    begin
      { 위에 아이템이 없으면 탭 줄로 올라간다 }
      if Assigned(FKeyItem) and not MoveKeyItemVertical(False) and not Assigned(FPopupGroup) then
      begin
        SetKeyItem(nil);
      end;

      AKey := 0;
    end;

    VK_TAB:
    begin
      { 아이템에 앉아 있는 동안 Tab 은 명령을 차례로 돈다(Office). 끝에서는 폼으로 넘긴다. }
      if Assigned(FKeyItem) then
      begin
        var LBefore := FKeyItem;
        MoveKeyItem(if ssShift in AShift then -1 else 1);

        if FKeyItem <> LBefore then
        begin
          AKey := 0;
        end;
      end;
    end;

    VK_HOME, VK_END:
    begin
      if Assigned(FKeyItem) then
      begin
        var LItems := KeyItems;
        if Length(LItems) > 0 then
        begin
          if AKey = VK_HOME then
          begin
            SetKeyItem(LItems[0]);
          end
          else
          begin
            SetKeyItem(LItems[High(LItems)]);
          end;
        end;

        AKey := 0;
      end;
    end;

    VK_RETURN, VK_SPACE:
    begin
      if Assigned(FKeyItem) then
      begin
        ActivateItem(FKeyItem);
        AKey := 0;
      end;
    end;

    VK_ESCAPE:
    begin
      { 잠시 펼친 리본은 키보드 자리가 어디든 Esc 로 도로 접힌다(Office) }
      if (Assigned(FKeyItem) or FTempExpanded) and not Assigned(FPopupGroup) then
      begin
        { 한 단계만 올라간다 — 탭 줄에서 다시 Esc 를 누르면 폼이 받는다(닫기 등). }
        SetKeyItem(nil);
        CollapseTemporary;
        AKey := 0;
      end;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TRibbon.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  { 주의: 이것이 없으면 화살표가 KeyDown 에 닿지 않는다 — 대화상자 관리자가 먼저 가로채
    형제 컨트롤로 포커스를 옮긴다. Tab 은 넘겨 둔다(폼 안을 계속 돌 수 있어야 한다). }
  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;

  { 아이템에 앉아 있는 동안은 Tab 도 받는다 — 명령을 차례로 돈다 }
  if Assigned(FKeyItem) then
  begin
    AMessage.Result := AMessage.Result or DLGC_WANTTAB;
  end;
end;

procedure TRibbon.ExecuteItem(AItem: TRibbonItem);
begin
  if not Assigned(AItem) or not AItem.DisplayEnabled then
  begin
    Exit;
  end;

  { 접힌 그룹의 판에서 골랐다 — 판을 닫고, 닫힌 뒤에 원래 리본이 실행한다(Office: 명령을 고르면 판이 닫힌다) }
  if Assigned(FPopupOwner) then
  begin
    FPopupOwner.FPendingItem := AItem;
    FPopupOwner.CloseGroupPopup;
    Exit;
  end;

  { 한 번만 찾아 두고 아래에서 함께 쓴다. }
  var LCmd := FindCommand(AItem.CommandName);

  if not Vcl.Base.Controls.FinishEditBefore(LCmd) then
  begin
    Exit;
  end;

  { 토글은 눌린 상태를 뒤집는다 — 명령이 붙어 있으면 명령 쪽이 상태를 갖는다. }
  if (AItem.Kind = rikToggle) and not Assigned(LCmd) then
  begin
    AItem.Checked := not AItem.Checked;
  end;

  { 주의: <b>콜백이 지금 돌리는 항목을 지울 수 있다</b> — 명령이 리본을 다시 짜거나 탭을 닫는 경우다.
    콜백을 부를 때마다 항목이 살아 있는지 다시 본다. 지워졌으면 <c>ItemRemoved</c> 가
    <c>FExecutingItem</c> 을 내려 두므로, 그 뒤로는 항목을 건드리지 않는다. }
  var LPrevExecuting := FExecutingItem;
  FExecutingItem := AItem;
  try
    { 주의: 셋을 모두 부른다 — 서로를 막지 않는 것이 계약이다(ExecuteItem 의 remarks 참조).
      명령이 있다고 OnClick 을 건너뛰면 CommandName 을 채우는 순간 OnClick 이 조용히
      죽은 코드가 된다. }
    if Assigned(LCmd) then
    begin
      LCmd.Execute;
    end;

    if FExecutingItem = AItem then
    begin
      AItem.InvokeClick;
    end;

    if (FExecutingItem = AItem) and Assigned(FOnItemClick) then
    begin
      FOnItemClick(Self, AItem);
    end;
  finally
    FExecutingItem := LPrevExecuting;
  end;

  { 명령을 하나 고르면 잠시 펼친 리본은 도로 접힌다. }
  CollapseTemporary;

  Invalidate;
end;

function TRibbon.ExecuteHandler(AItem: TRibbonItem; AChoiceIndex: Integer): TNotifyProc;
begin
  Result := procedure(ASender: TObject)
    begin
      if AChoiceIndex >= 0 then
        AItem.ChoiceIndex := AChoiceIndex;
      ExecuteItem(AItem);
    end;
end;

function TRibbon.ToggleHandler(AItem: TRibbonItem): TNotifyProc;
begin
  Result := procedure(ASender: TObject)
    begin
      AItem.Visible := not AItem.Visible;
      FCaptionQatStale := True;
      InvalidateLayout;
      Invalidate;
    end;
end;

procedure TRibbon.ShowQuickAccessMenu;
begin
  { Office 의 '빠른 실행 도구 모음 사용자 지정' — 올려 둔 명령을 켜고 끄고,
    도구 모음·리본 자체를 감추거나 되살린다. }
  var LMenu := TPopupMenu.Create(Self);
  try
    for var I := 0 to FQuickAccess.Count - 1 do
    begin
      var LQ := FQuickAccess[I];

      var LName := LQ.DisplayCaption;

      if LName = '' then
      begin
        LName := LQ.Hint;
      end;

      if LName = '' then
      begin
        LName := Format('명령 %d', [I + 1]);
      end;

      var LMi := LMenu.AddItem(LName, ToggleHandler(LQ));

      if Assigned(LMi) then
      begin
        LMi.Checked := LQ.Visible;
      end;
    end;

    if FQuickAccess.Count > 0 then
    begin
      LMenu.AddSeparator;
    end;

    var LMinMi := LMenu.AddItem(SLang('ribbon.menu.minimize'),
      procedure(Sender: TObject)
      begin
        Minimized := not Minimized;
      end,
      'Ctrl+F1');

    if Assigned(LMinMi) then
    begin
      LMinMi.Checked := FMinimized;
    end;

    LMenu.AddItem(SLang('ribbon.menu.qat.hide'),
      procedure(Sender: TObject)
      begin
        ShowQuickAccess := False;
      end);

    var LPt := ClientToScreen(Point(FQatCustomRect.Left, FQatCustomRect.Bottom));

    { 제목 표시줄에 올라가 있으면 리본 안에 그 단추가 없다 — 누른 자리(마우스) 아래에 띄운다 }
    if FQatCustomRect.IsEmpty then
    begin
      GetCursorPos(LPt);

      var LHost := CaptionHost;

      if Assigned(LHost) and Assigned(LHost.CaptionBar) and Assigned(FCaptionQatButtons) and
         (FCaptionQatButtons.Count > 0) then
      begin
        var LCustomize := TCaptionButtonItem(FCaptionQatButtons[FCaptionQatButtons.Count - 1]);

        if not LCustomize.FRect.IsEmpty then
        begin
          LPt := LHost.CaptionBar.ClientToScreen(Point(LCustomize.FRect.Left, LCustomize.FRect.Bottom));
        end;
      end;
    end;

    PopupMenuAt(LMenu, LPt.X, LPt.Y);
  finally
    LMenu.Free;
  end;
end;

function TRibbon.SplitArrowRect(AItem: TRibbonItem): TRect;
begin
  Result := TRect.Empty;

  if not Assigned(AItem) or (AItem.Kind <> rikSplit) or AItem.FBounds.IsEmpty then
  begin
    Exit;
  end;

  var LR := AItem.FBounds;

  if AItem.FEffSize = risLarge then
  begin
    { 큰 단추 — 캡션 아래 띠가 화살표 몫이다. }
    var LBand := Sc(CSPLIT_BAND);

    if LR.Height <= LBand * 2 then
    begin
      Exit;
    end;

    Result := Rect(LR.Left, LR.Bottom - LBand, LR.Right, LR.Bottom);
  end
  else
  begin
    { 보통/작게 — 오른쪽 띠. }
    var LBand := Sc(CSPLIT_ARROW_W);

    if LR.Width <= LBand * 2 then
    begin
      Exit;
    end;

    Result := Rect(LR.Right - LBand, LR.Top, LR.Right, LR.Bottom);
  end;
end;

procedure TRibbon.ShowItemDropdown(AItem: TRibbonItem);
begin
  if not Assigned(AItem) or not AItem.DisplayEnabled then
  begin
    Exit;
  end;

  var LPt := ClientToScreen(Point(AItem.FBounds.Left, AItem.FBounds.Bottom));

  { 메뉴가 떠 있는 동안 단추는 눌린 모습으로 남는다(Office) }
  FPressedItem := AItem;
  Invalidate;
  try
    { 1) 붙여 둔 메뉴가 최우선이다. }
    if Assigned(AItem.DropdownMenu) then
    begin
      PopupMenuAt(AItem.DropdownMenu, LPt.X, LPt.Y);

      { 판 안의 메뉴에서 골랐으면(또는 닫았으면) 판도 닫는다 }
      if Assigned(FPopupOwner) then
      begin
        FPopupOwner.CloseGroupPopup;
      end;
    end
    else
    { 2) 선택지가 있으면 그것으로 메뉴를 만든다(갤러리와 같은 규칙). }
    if AItem.Choices.Count > 0 then
    begin
      ShowGalleryDropdown(AItem);
    end
    else
    { 3) 둘 다 없으면 앱이 그때그때 띄우도록 이벤트만 낸다. }
    if Assigned(EventRibbon.FOnItemDropdown) then
    begin
      EventRibbon.FOnItemDropdown(EventRibbon, AItem);
    end;
  finally
    { 처리기가 아이템을 지웠으면 ItemRemoved 가 이미 내려 두었다 }
    if FPressedItem = AItem then
    begin
      FPressedItem := nil;
    end;

    Invalidate;
  end;
end;

procedure TRibbon.ShowGroupDropdown(AGroup: TRibbonGroup; AKeyTips: Boolean);
begin
  { 접힌 그룹을 누르면 Office 처럼 <b>그룹 전체가 판으로</b> 뜬다 — 얹은 컨트롤(콤보)과 갤러리까지 그대로.
    판은 리본 한 벌(그룹 하나만 그리는)이고, 그룹과 아이템은 복사하지 않는다: 이벤트와 상태가 원래 것이다. }
  if Assigned(FGroupPopup) or Assigned(FPopupGroup) or not Assigned(AGroup) then
  begin
    Exit;
  end;

  var LPanel := TRibbon.Create(nil);
  var LPopup: TPopupControl := nil;
  var LControls: TArray<TControl> := nil;
  try
    LPanel.FPopupOwner := Self;
    LPanel.FPopupGroup := AGroup;
    LPanel.FGroupHeight := FGroupHeight;
    LPanel.FImages := FImages;
    LPanel.Align := alNone;
    LPanel.Font := Font;
    LPanel.SetBounds(0, 0, MeasureGroup(AGroup, rgsNormal) + Sc(CGROUP_PAD) * 2, Sc(FGroupHeight));

    { 얹은 컨트롤은 판으로 옮겼다가 닫을 때 돌려놓는다 }
    for var I := 0 to AGroup.Items.Count - 1 do
    begin
      var LItem := AGroup.Items[I];
      if (LItem.Kind = rikControl) and Assigned(LItem.Control) then
      begin
        LControls := LControls + [LItem.Control];
        LItem.Control.Parent := LPanel;
      end;
    end;

    if AKeyTips then
    begin
      LPanel.FKeyTipStage := ktsItems;
    end;

    LPopup := TPopupControl.CreatePopup(LPanel);
    FGroupPopup := LPanel;
    FGroupPopupWindow := LPopup;
    FPendingItem := nil;

    var LPt := ClientToScreen(Point(AGroup.FBounds.Left, AGroup.FBounds.Bottom));

    Inc(FPopupDepth);
    try
      LPopup.AnchorHeight := AGroup.FBounds.Height;
      LPopup.Opener := Self;
      LPopup.ShowAt(LPt.X, LPt.Y);
    finally
      Dec(FPopupDepth);
    end;
  finally
    FGroupPopup := nil;
    FGroupPopupWindow := nil;

    for var LControl in LControls do
    begin
      LControl.Visible := False;
      LControl.Parent := Self;
    end;

    { 판이 잡아 둔 아이템 자리를 비운다 — 원래 리본에서 이 그룹은 접혀 있다 }
    if Assigned(LPanel.FPopupGroup) then
    begin
      for var I := 0 to AGroup.Items.Count - 1 do
      begin
        AGroup.Items[I].FBounds := TRect.Empty;
      end;
    end;

    LPanel.FImages := nil;
    LPanel.FPopupGroup := nil;
    LPanel.FPopupOwner := nil;
    LPanel.Parent := nil;
    LPopup.Free;
    LPanel.Free;

    InvalidateLayout;
  end;

  { 판에서 고른 것을 이제 실행한다 }
  var LPending := FPendingItem;
  FPendingItem := nil;

  if Assigned(LPending) then
  begin
    ExecuteItem(LPending);
  end;
end;

procedure TRibbon.DblClick;
begin
  inherited DblClick;

  { Office 관례 — 탭 머리를 두 번 누르면 리본이 접혔다 펴진다. }
  if FHotTab >= 0 then
  begin
    { 주의: 접혀 있었으면 첫 누름이 이미 잠시 펼쳐 놓았다. 지금 상태를 뒤집으면 도로 접힌다. }
    Minimized := not FTabPressMinimized;
  end;
end;

function TRibbon.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);

  if Result then
  begin
    Exit;
  end;

  { 주의: 판이 떠 있어도 휠은 포커스를 쥔 주인에게 온다 — 판으로 넘긴다(탭이 바뀌면 판이 닫힌다). }
  if Assigned(FGalleryPanel) then
  begin
    Exit(FGalleryPanel.DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  { 펼친 갤러리 판은 휠로 한 줄씩 넘긴다 }
  if Assigned(FPopupGallery) then
  begin
    var LTop := FGalleryPanelTop + (if AWheelDelta < 0 then 1 else -1);
    LTop := Max(0, Min(LTop, GalleryPanelRows - CGALLERY_PANEL_ROWS));

    if LTop <> FGalleryPanelTop then
    begin
      FGalleryPanelTop := LTop;
      Invalidate;
    end;

    Exit(True);
  end;

  { 주의: 갤러리 위에서는 휠이 갤러리를 굴린다 — 탭이 바뀌면 보고 있던 목록이 사라진다.
    AMousePos 는 화면 좌표라 클라이언트로 옮겨야 한다. }
  var LPt := ScreenToClient(AMousePos);
  var LOver := ItemAt(LPt.X, LPt.Y);

  if Assigned(LOver) and (LOver.Kind = rikGallery) and LOver.DisplayEnabled then
  begin
    if AWheelDelta < 0 then
    begin
      ScrollGallery(LOver, 1);
    end
    else
    begin
      ScrollGallery(LOver, -1);
    end;

    Exit(True);
  end;

  { 접힌 리본에서는 휠이 탭을 바꾸지 않는다(Office) — 그룹이 보이지 않는데 탭만 바뀌면 알 수 없다 }
  if (FTabs.Count = 0) or (FMinimized and not FTempExpanded) then
  begin
    Exit;
  end;

  { Office 관례 — 리본 위에서 휠을 돌리면 탭이 바뀐다.
    주의: 안 보이는 탭(컨텍스트 꺼짐)은 건너뛴다. }
  var LStep := -1;
  if AWheelDelta < 0 then
  begin
    LStep := 1;
  end;

  var LIdx := FActiveTabIndex;

  for var I := 1 to FTabs.Count do
  begin
    LIdx := LIdx + LStep;

    if (LIdx < 0) or (LIdx > FTabs.Count - 1) then
    begin
      Exit;   { 끝에 닿으면 멈춘다 — 순환하면 어디쯤인지 감을 잃는다 }
    end;

    if FTabs[LIdx].Visible then
    begin
      ActiveTabIndex := LIdx;
      Result := True;
      Exit;
    end;
  end;
end;

procedure TRibbon.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseDown(AButton, AShift, AX, AY);

  if Assigned(FPopupGallery) then
  begin
    if AButton = mbLeft then
    begin
      PickGalleryPanelCell(GalleryPanelCellAt(AX, AY));
    end;

    Exit;
  end;

  { 마우스를 쓰면 키팁은 꺼진다 }
  EndKeyTips;
  FKeyboardActive := False;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LPt := Point(AX, AY);

  { 접기 단추 }
  if FMinButtonRect.Contains(LPt) then
  begin
    Minimized := not Minimized;
    Exit;
  end;

  { QAT 사용자 지정 }
  if not FQatCustomRect.IsEmpty and FQatCustomRect.Contains(LPt) then
  begin
    ShowQuickAccessMenu;
    Exit;
  end;

  { 애플리케이션 단추 — 백스테이지가 붙어 있으면 그것을 펼친다. }
  if FShowApplicationButton and FAppRect.Contains(LPt) then
  begin
    ApplicationButtonClick;
    Exit;
  end;

  { 탭 머리 }
  var LTabIdx := TabAt(AX, AY);
  if LTabIdx >= 0 then
  begin
    { 두 번 누르기의 두 번째 누름 — 접고 펴는 일은 DblClick 이 한다 }
    if ssDouble in AShift then
    begin
      Exit;
    end;

    FTabPressMinimized := FMinimized or FTempExpanded;

    { 주의: 접힌 상태에서 탭을 누르면 '잠시만' 펼친다 — Office 의 관례다.
      명령을 하나 고르거나 리본 밖을 누르면 도로 접힌다. 영구히 펼치면
      접기 상태가 사실상 한 번만 동작한다. }
    if FTempExpanded and (LTabIdx = FActiveTabIndex) then
    begin
      { 잠시 펼친 상태에서 같은 탭을 다시 누르면 도로 접는다. }
      CollapseTemporary;
      Exit;
    end;

    ActiveTabIndex := LTabIdx;
    BeginTempExpand;
    Exit;
  end;

  { 그룹 런처 · 접힌 그룹 }
  for var LGrp in ShownGroups do
  begin
    if not GroupLauncher(LGrp).IsEmpty and GroupLauncher(LGrp).Contains(LPt) then
    begin
      LauncherClick(LGrp);
      Exit;
    end;

    if (GroupState(LGrp) = rgsCollapsed) and GroupBounds(LGrp).Contains(LPt) then
    begin
      ShowGroupDropdown(LGrp);
      Exit;
    end;
  end;

  var LHit := ItemAt(AX, AY);

  { 갤러리 — 오른쪽 띠는 ▲(위로)/▼(아래로)/⌄(펼침), 그 밖은 칸 선택. }
  if Assigned(LHit) and (LHit.Kind = rikGallery) and LHit.DisplayEnabled then
  begin
    var LBtn := GalleryButtonAt(LHit, AX, AY);

    case LBtn of
      0:
        begin
          ScrollGallery(LHit, -1);
        end;

      1:
        begin
          ScrollGallery(LHit, 1);
        end;

      2:
        begin
          ShowGalleryDropdown(LHit);
        end;
    else
      var LCell := GalleryCellAt(LHit, AX);

      if LCell >= 0 then
      begin
        LHit.ChoiceIndex := LCell;
        ExecuteItem(LHit);
      end;
    end;

    Exit;
  end;

  { 주의: 드롭다운은 누르는 즉시 펼친다 — 단추처럼 눌렀다 떼기를 기다리지 않는다.
    split 은 화살표 쪽을 눌렀을 때만 펼치고, 본문 쪽은 주 명령을 실행한다. }
  if Assigned(LHit) and LHit.DisplayEnabled then
  begin
    if LHit.Kind = rikDropdown then
    begin
      ShowItemDropdown(LHit);
      Exit;
    end;

    if LHit.Kind = rikSplit then
    begin
      var LArrow := SplitArrowRect(LHit);

      if not LArrow.IsEmpty and LArrow.Contains(LPt) then
      begin
        ShowItemDropdown(LHit);
        Exit;
      end;
    end;
  end;

  FPressedItem := LHit;
  if Assigned(FPressedItem) then
  begin
    Invalidate;
  end;
end;

procedure TRibbon.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseUp(AButton, AShift, AX, AY);

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LItem := FPressedItem;
  FPressedItem := nil;

  if Assigned(LItem) and (ItemAt(AX, AY) = LItem) then
  begin
    ExecuteItem(LItem);
  end
  else
  begin
    Invalidate;
  end;
end;

procedure TRibbon.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if Assigned(FPopupGallery) then
  begin
    inherited MouseMove(AShift, AX, AY);

    var LCell := GalleryPanelCellAt(AX, AY);
    if (LCell >= 0) and (LCell <> FGalleryHot) then
    begin
      FGalleryHot := LCell;
      Invalidate;
    end;

    Exit;
  end;

  inherited MouseMove(AShift, AX, AY);

  { 주의: 갤러리 ▲▼ 처럼 '아이템 안의 조각'을 강조하려면 아이템만으로는 모자라다.
    자리가 바뀌면 같은 아이템 위여도 다시 그려야 한다. }
  var LOverGallery := Assigned(FHotItem) and (FHotItem.Kind = rikGallery);

  FMouseX := AX;
  FMouseY := AY;

  var LItem := ItemAt(AX, AY);
  var LTab := TabAt(AX, AY);
  var LGroup: TRibbonGroup := nil;

  for var LShown in ShownGroups do
  begin
    if GroupBounds(LShown).Contains(Point(AX, AY)) then
    begin
      LGroup := LShown;
      Break;
    end;
  end;

  var LLauncher: TRibbonGroup := nil;

  if Assigned(LGroup) and GroupLauncher(LGroup).Contains(Point(AX, AY)) then
  begin
    LLauncher := LGroup;
  end;

  if (LItem = FHotItem) and (LTab = FHotTab) and (LGroup = FHotGroup) and (LLauncher = FHotLauncher) then
  begin
    { 갤러리 위에서는 같은 아이템이어도 어느 단추 위인지가 달라질 수 있다. }
    if LOverGallery or (Assigned(LItem) and (LItem.Kind = rikGallery)) then
    begin
      Invalidate;
    end;

    Exit;
  end;

  FHotItem := LItem;
  FHotTab := LTab;
  FHotGroup := LGroup;
  FHotLauncher := LLauncher;

  { 주의: 큰 툴팁 — 제목·단축키·설명을 HTML 힌트로 넘긴다(THintWindow 가 렌더). }
  var LNewHint := BuildItemHint(LItem);

  if LNewHint <> Hint then
  begin
    { 힌트 문자열이 바뀌면 떠 있던 힌트를 거두어야 새 내용으로 다시 뜬다. }
    Application.CancelHint;
    Hint := LNewHint;
  end;

  Invalidate;
end;

procedure TRibbon.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if (FHotItem = nil) and (FHotTab < 0) and (FHotGroup = nil) then
  begin
    Exit;
  end;

  FHotItem := nil;
  FHotTab := -1;
  FHotGroup := nil;
  FHotLauncher := nil;
  Invalidate;
end;

function TRibbon.FindInQuickAccess(AItem: TRibbonItem): TRibbonItem;
begin
  Result := nil;

  if not Assigned(AItem) then
  begin
    Exit;
  end;

  for var I := 0 to FQuickAccess.Count - 1 do
  begin
    var LQ := FQuickAccess[I];

    { 명령 이름이 있으면 그것이 동일성의 기준, 없으면 캡션으로 본다. }
    if AItem.CommandName <> '' then
    begin
      if SameText(LQ.CommandName, AItem.CommandName) then
      begin
        Exit(LQ);
      end;
    end
    else
    if (AItem.Caption <> '') and SameText(LQ.Caption, AItem.Caption) then
    begin
      Exit(LQ);
    end;
  end;
end;

function TRibbon.AddToQuickAccess(AItem: TRibbonItem): TRibbonItem;
begin
  Result := FindInQuickAccess(AItem);

  if Assigned(Result) or not Assigned(AItem) then
  begin
    Exit;
  end;

  Result := FQuickAccess.Add;
  Result.Assign(AItem);
  { Assign 은 액션을 옮기지 않는다 — 두면 눌러도 아무 일이 없고 켜짐·꺼짐도 따르지 않는다 }
  Result.Action := AItem.Action;

  { QAT 는 작은 단추 한 줄이다 — 크기·키팁은 원본을 따르지 않는다. }
  Result.Size := risSmall;
  Result.KeyTip := '';

  InvalidateLayout;
  Invalidate;
end;

procedure TRibbon.RemoveFromQuickAccess(AItem: TRibbonItem);
begin
  if not Assigned(AItem) or (AItem.Collection <> FQuickAccess) then
  begin
    Exit;
  end;

  AItem.Free;

  InvalidateLayout;
  Invalidate;
end;

{ --- IAccessibleControl ---------------------------------------------------------

  Id 대역을 겹치지 않게 나눈다. 대역이 곧 요소의 종류다.
    QAT 아이템 : CUIA_QAT   + 순번
    탭         : CUIA_TAB   + 탭 인덱스
    런처       : CUIA_LAUNCHER + 그룹 인덱스 (그룹 범위 안이지만 그룹 수보다 커서 그룹으로 읽히지 않는다)
    그룹       : CUIA_GROUP + 그룹 인덱스
    아이템     : CUIA_ITEM  + 그룹 인덱스 * CUIA_ITEM_SPAN + 아이템 인덱스
  주의: 탭·QAT 만 ParentId=-1(루트)이고, 그룹은 활성 탭의 자식, 아이템은 그룹의 자식이다.
  화면에 없는 것(다른 탭의 그룹·접혀서 자리를 못 받은 아이템)은 트리에도 내지 않는다. }

function TRibbon.UIAScreenRect(const ARect: TRect): TRect;
begin
  var LTopLeft := ClientToScreen(ARect.TopLeft);
  var LBotRight := ClientToScreen(ARect.BottomRight);
  Result := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
end;

function TRibbon.UIAItemById(AId: Integer): TRibbonItem;
begin
  Result := nil;

  if (AId >= CUIA_QAT) and (AId < CUIA_TAB) then
  begin
    var LIdx := AId - CUIA_QAT;

    if (LIdx >= 0) and (LIdx < FQuickAccess.Count) then
    begin
      Result := FQuickAccess[LIdx];
    end;

    Exit;
  end;

  if AId < CUIA_ITEM then
  begin
    Exit;
  end;

  var LTab := GetActiveTab;

  if not Assigned(LTab) then
  begin
    Exit;
  end;

  var LRel := AId - CUIA_ITEM;
  var LG := LRel div CUIA_ITEM_SPAN;
  var LI := LRel mod CUIA_ITEM_SPAN;

  if (LG < 0) or (LG >= LTab.Groups.Count) then
  begin
    Exit;
  end;

  var LGrp := LTab.Groups[LG];

  if (LI >= 0) and (LI < LGrp.Items.Count) then
  begin
    Result := LGrp.Items[LI];
  end;
end;

function TRibbon.UIAGroupById(AId: Integer): TRibbonGroup;
begin
  Result := nil;

  if (AId < CUIA_GROUP) or (AId >= CUIA_ITEM) then
  begin
    Exit;
  end;

  var LTab := GetActiveTab;

  if not Assigned(LTab) then
  begin
    Exit;
  end;

  var LIdx := AId - CUIA_GROUP;

  if (LIdx >= 0) and (LIdx < LTab.Groups.Count) then
  begin
    Result := LTab.Groups[LIdx];
  end;
end;

function TRibbon.UIARole: TUIARole;
begin
  { 리본 자체는 명령 표면 — 툴바로 보고한다(Office 도 UIA 에서 ToolBar 로 나온다). }
  Result := urToolBar;
end;

function TRibbon.UIAName: string;
begin
  { 주의: Hint 를 쓰지 않는다 — 마우스가 올라간 단추의 큰 툴팁(HTML)으로 갈아 끼우는 값이라
    (HotTrack) 리본의 이름이 '<b>복사</b>…' 로 읽힌다. }
  Result := Name;
end;

function TRibbon.UIAValue: string;
begin
  { 리본은 단일 값을 갖지 않는다 — 지금 탭 이름을 값처럼 알려 준다. }
  var LTab := GetActiveTab;

  if Assigned(LTab) then
  begin
    Result := LTab.Caption;
  end
  else
  begin
    Result := '';
  end;
end;

function TRibbon.UIASelectionKey: NativeInt;
begin
  Result := FActiveTabIndex;
end;

function TRibbon.UIAPatterns: TUIAPatterns;
begin
  { 루트는 컨테이너 — 탭 하나를 고르는 Selection 만 광고한다. }
  Result := [upSelection];
end;

function TRibbon.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TRibbon.UIAInvoke;
begin
  { 루트는 Invoke 대상이 아니다. }
end;

function TRibbon.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TRibbon.UIAToggle;
begin
  { 루트는 토글 대상이 아니다. }
end;

function TRibbon.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TRibbon.UIASetValue(const AValue: string);
begin
  { 값 쓰기 미지원. }
end;

function TRibbon.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TRibbon.UIASelectSelf;
begin
  { 리본 자체는 선택 항목이 아니다. }
end;

function TRibbon.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TRibbon.UIARangeSetValue(const AValue: Double);
begin
  { RangeValue 미지원. }
end;

function TRibbon.UIAExpanded: Boolean;
begin
  { 접힌 리본 = 축소 상태. }
  Result := not FMinimized;
end;

procedure TRibbon.UIAExpandSelf(const AExpand: Boolean);
begin
  Minimized := not AExpand;
end;

function TRibbon.UIACanSelectMultiple: Boolean;
begin
  { 탭은 하나만 고를 수 있다. }
  Result := False;
end;

function TRibbon.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  { 프로바이더가 메인 스레드에서 부른다 — 값 복사 스냅샷을 돌려준다. }
  Result := nil;

  LList := TList<TUIAElement>.Create;
  try
    { --- 빠른 실행 도구 모음(루트) --- }
    if QuickAccessRowShown then
    begin
      for var I := 0 to FQuickAccess.Count - 1 do
      begin
        var LQ := FQuickAccess[I];

        if not LQ.Visible or LQ.FBounds.IsEmpty or (LQ.Kind = rikSeparator) then
        begin
          Continue;
        end;

        var LE := Default(TUIAElement);
        LE.Id := CUIA_QAT + I;
        LE.Role := urButton;
        LE.Name := UIACaptionName(LQ.DisplayCaption);

        if LE.Name = '' then
        begin
          LE.Name := LQ.Hint;
        end;

        LE.HelpText := UIAItemHelp(LQ);
        LE.Bounds := UIAScreenRect(LQ.FBounds);
        LE.Patterns := [upInvoke];
        LE.Row := -1;
        LE.Col := -1;
        LE.Level := 0;
        LE.ParentId := -1;
        LE.Enabled := LQ.DisplayEnabled;
        LList.Add(LE);
      end;
    end;

    { --- 애플리케이션 단추(루트) --- }
    if FShowApplicationButton and not FAppRect.IsEmpty then
    begin
      var LE := Default(TUIAElement);
      LE.Id := CUIA_APP;
      LE.Role := urButton;
      LE.Name := UIACaptionName(DisplayApplicationCaption);
      LE.Bounds := UIAScreenRect(FAppRect);
      LE.Patterns := [upInvoke];
      LE.Row := -1;
      LE.Col := -1;
      LE.Level := 0;
      LE.ParentId := -1;
      LE.Enabled := Enabled;
      LList.Add(LE);
    end;

    { --- 접기 단추(루트) --- }
    if not FMinButtonRect.IsEmpty then
    begin
      var LE := Default(TUIAElement);
      LE.Id := CUIA_MINIMIZE;
      LE.Role := urButton;
      LE.Name := UIACaptionName(SLang('ribbon.menu.minimize'));
      LE.Bounds := UIAScreenRect(FMinButtonRect);
      LE.Patterns := [upInvoke];
      LE.Row := -1;
      LE.Col := -1;
      LE.Level := 0;
      LE.ParentId := -1;
      LE.Enabled := Enabled;
      LList.Add(LE);
    end;

    { --- 탭 머리(루트) --- }
    for var T := 0 to FTabs.Count - 1 do
    begin
      var LTab := FTabs[T];

      if not LTab.Visible or LTab.FTabRect.IsEmpty then
      begin
        Continue;
      end;

      var LE := Default(TUIAElement);
      LE.Id := CUIA_TAB + T;
      LE.Role := urTabItem;
      LE.Name := UIACaptionName(LTab.Caption);
      LE.Bounds := UIAScreenRect(LTab.FTabRect);
      LE.Patterns := [upSelectionItem];
      LE.Row := -1;
      LE.Col := -1;
      LE.Level := 0;
      LE.ParentId := -1;
      LE.Enabled := Enabled;
      LE.Selected := T = FActiveTabIndex;
      LList.Add(LE);
    end;

    { --- 지금 보이는 탭의 그룹·아이템 --- }
    var LActive := GetActiveTab;

    if Assigned(LActive) and not FMinimized then
    begin
      for var G := 0 to LActive.Groups.Count - 1 do
      begin
        var LGrp := LActive.Groups[G];

        if not LGrp.Visible or LGrp.FBounds.IsEmpty then
        begin
          Continue;
        end;

        var LGe := Default(TUIAElement);
        LGe.Id := CUIA_GROUP + G;
        LGe.Role := urGroup;
        LGe.Name := UIACaptionName(LGrp.Caption);
        LGe.Bounds := UIAScreenRect(LGrp.FBounds);
        LGe.Row := -1;
        LGe.Col := -1;
        LGe.Level := 1;
        LGe.ParentId := CUIA_TAB + FActiveTabIndex;
        LGe.Enabled := Enabled;

        { 접힌 그룹은 그 자체가 펼침 단추다 — 아이템을 따로 내지 않는다. }
        if LGrp.State = rgsCollapsed then
        begin
          LGe.Patterns := [upInvoke, upExpandCollapse];
          LGe.Expandable := True;
          LGe.Expanded := False;
          LList.Add(LGe);
          Continue;
        end;

        LGe.Patterns := [];
        LList.Add(LGe);

        for var I := 0 to LGrp.Items.Count - 1 do
        begin
          var LItem := LGrp.Items[I];

          if not LItem.Visible or LItem.FBounds.IsEmpty or
             (LItem.Kind = rikSeparator) then
          begin
            Continue;
          end;

          { 얹은 컨트롤은 그 컨트롤이 자기 프로바이더로 따로 나온다 — 여기서 빼지 않으면
            같은 것이 두 번 보인다. }
          if LItem.Kind = rikControl then
          begin
            Continue;
          end;

          var LE := Default(TUIAElement);
          LE.Id := CUIA_ITEM + G * CUIA_ITEM_SPAN + I;
          LE.Name := UIACaptionName(LItem.DisplayCaption);

          if LE.Name = '' then
          begin
            LE.Name := LItem.Hint;
          end;

          LE.HelpText := UIAItemHelp(LItem);
          LE.Bounds := UIAScreenRect(LItem.FBounds);
          LE.Row := -1;
          LE.Col := -1;
          LE.Level := 2;
          LE.ParentId := CUIA_GROUP + G;
          LE.Enabled := LItem.DisplayEnabled;

          case LItem.Kind of
            rikToggle:
              begin
                LE.Role := urCheckBox;
                LE.Patterns := [upInvoke, upToggle];
                LE.Checked := LItem.DisplayChecked;
              end;

            rikDropdown, rikSplit:
              begin
                LE.Role := urButton;
                LE.Patterns := [upInvoke, upExpandCollapse];
                LE.Expandable := True;
                LE.Expanded := False;
              end;

            rikGallery:
              begin
                { 갤러리는 목록이다 — 고른 선택지를 값으로 알려 준다. }
                LE.Role := urComboBox;
                LE.Patterns := [upValue, upExpandCollapse];
                LE.Expandable := True;
                LE.Expanded := False;

                if (LItem.ChoiceIndex >= 0) and
                   (LItem.ChoiceIndex < LItem.Choices.Count) then
                begin
                  LE.Value := LItem.Choices[LItem.ChoiceIndex];
                end;
              end;
          else
            LE.Role := urButton;
            LE.Patterns := [upInvoke];
          end;

          LList.Add(LE);
        end;

        { 대화상자 런처 — 그룹 아래의 단추. 이름은 그룹 이름이다(여는 것이 그 그룹의 대화상자다). }
        if LGrp.ShowLauncher and not LGrp.FLauncherRect.IsEmpty then
        begin
          var LLauncher := Default(TUIAElement);
          LLauncher.Id := CUIA_LAUNCHER + G;
          LLauncher.Role := urButton;
          LLauncher.Name := UIACaptionName(LGrp.Caption);
          LLauncher.Bounds := UIAScreenRect(LGrp.FLauncherRect);
          LLauncher.Patterns := [upInvoke];
          LLauncher.Row := -1;
          LLauncher.Col := -1;
          LLauncher.Level := 2;
          LLauncher.ParentId := CUIA_GROUP + G;
          LLauncher.Enabled := Enabled;
          LList.Add(LLauncher);
        end;
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TRibbon.UIAElementInvoke(const AId: Integer);
begin
  if AId = CUIA_APP then
  begin
    ApplicationButtonClick;
    Exit;
  end;

  if AId = CUIA_MINIMIZE then
  begin
    Minimized := not Minimized;
    Exit;
  end;

  if (AId >= CUIA_LAUNCHER) and (AId < CUIA_ITEM) then
  begin
    var LTab := GetActiveTab;
    var LGroupIndex := AId - CUIA_LAUNCHER;

    if Assigned(LTab) and (LGroupIndex < LTab.Groups.Count) then
    begin
      LauncherClick(LTab.Groups[LGroupIndex]);
    end;

    Exit;
  end;

  var LGrp := UIAGroupById(AId);

  if Assigned(LGrp) then
  begin
    ShowGroupDropdown(LGrp);
    Exit;
  end;

  ExecuteItem(UIAItemById(AId));
end;

procedure TRibbon.UIAElementSelect(const AId: Integer);
begin
  if (AId >= CUIA_TAB) and (AId < CUIA_GROUP) then
  begin
    var LIdx := AId - CUIA_TAB;

    if (LIdx >= 0) and (LIdx < FTabs.Count) and FTabs[LIdx].Visible then
    begin
      ActiveTabIndex := LIdx;
      BeginTempExpand;
    end;
  end;
end;

procedure TRibbon.UIAElementToggle(const AId: Integer);
begin
  var LItem := UIAItemById(AId);

  if Assigned(LItem) and (LItem.Kind = rikToggle) then
  begin
    { 실제 클릭과 같은 경로로 — 명령이 붙어 있으면 명령이 상태를 갖는다. }
    ExecuteItem(LItem);
  end;
end;

procedure TRibbon.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  if not AExpand then
  begin
    { 팝업은 자체 모달 루프로 닫히므로 프로그램적 축소는 no-op 다. }
    Exit;
  end;

  var LGrp := UIAGroupById(AId);

  if Assigned(LGrp) then
  begin
    ShowGroupDropdown(LGrp);
    Exit;
  end;

  var LItem := UIAItemById(AId);

  if not Assigned(LItem) or not LItem.DisplayEnabled then
  begin
    Exit;
  end;

  if LItem.Kind = rikGallery then
  begin
    ShowGalleryDropdown(LItem);
    Exit;
  end;

  if LItem.Kind in [rikDropdown, rikSplit] then
  begin
    ExecuteItem(LItem);
  end;
end;

procedure TRibbon.DoContextPopup(AMousePos: TPoint; var AHandled: Boolean);
begin
  inherited DoContextPopup(AMousePos, AHandled);

  if AHandled or Assigned(PopupMenu) then
  begin
    Exit;
  end;

  if Assigned(FPopupGroup) or Assigned(FPopupGallery) then
  begin
    AHandled := True;
    Exit;
  end;

  { 주의: 리본 우클릭 — Office 처럼 QAT 넣기/빼기와 리본 접기를 낸다. }
  var LItem := ItemAt(AMousePos.X, AMousePos.Y);

  var LMenu := TPopupMenu.Create(Self);
  try
    if Assigned(LItem) and (LItem.Kind <> rikSeparator) and (LItem.Kind <> rikControl) then
    begin
      { 주의: 클로저가 캡처할 참조는 var 블록 지역 변수로. }
      var LCaptured: TRibbonItem := LItem;

      if LItem.Collection = FQuickAccess then
      begin
        LMenu.AddItem(SLang('ribbon.menu.qat.remove'),
          procedure(Sender: TObject)
          begin
            RemoveFromQuickAccess(LCaptured);
          end);
      end
      else
      begin
        var LExisting := FindInQuickAccess(LItem);
        var LMi := LMenu.AddItem(SLang('ribbon.menu.qat.add'),
          procedure(Sender: TObject)
          begin
            AddToQuickAccess(LCaptured);
          end);

        if Assigned(LMi) and Assigned(LExisting) then
        begin
          LMi.Enabled := False;
        end;
      end;

      LMenu.AddSeparator;
    end;

    var LMinMi := LMenu.AddItem(SLang('ribbon.menu.minimize'),
      procedure(Sender: TObject)
      begin
        Minimized := not Minimized;
      end,
      'Ctrl+F1');

    if Assigned(LMinMi) then
    begin
      LMinMi.Checked := FMinimized;
    end;

    var LPt := ClientToScreen(AMousePos);
    PopupMenuAt(LMenu, LPt.X, LPt.Y);
  finally
    LMenu.Free;
  end;

  AHandled := True;
end;

procedure TRibbon.BeginKeyTips;
begin
  FKeyTipTyped := '';

  if FKeyTipStage = ktsTabs then
  begin
    Exit;
  end;

  FKeyTipStage := ktsTabs;
  FKeyTipTab := -1;
  Invalidate;
end;

procedure TRibbon.EndKeyTips;
begin
  FKeyTipTyped := '';

  if FKeyTipStage = ktsNone then
  begin
    Exit;
  end;

  FKeyTipStage := ktsNone;
  FKeyTipTab := -1;
  Invalidate;
end;

function TRibbon.ProcessKeyTip(AChar: Char): Boolean;
begin
  Result := False;

  if FKeyTipStage = ktsNone then
  begin
    Exit;
  end;

  { 이 단계에서 부를 수 있는 것들 — 키팁은 여러 글자일 수 있다(Office 의 'ZC', 'JT', 'FS').
    대상: TRibbonTab · TRibbonGroup(접힌 그룹) · TRibbonItem · Self(애플리케이션 단추). }
  var LTexts: TArray<string> := nil;
  var LObjects: TArray<TObject> := nil;

  if FKeyTipStage = ktsTabs then
  begin
    { 주의: QAT 는 숫자로 부른다(Alt→1,2,3…) — Office 와 같다. 탭 글자와 겹치지 않는다. }
    if FShowQuickAccess then
    begin
      var LShown := 0;

      for var I := 0 to FQuickAccess.Count - 1 do
      begin
        if FQuickAccess[I].Visible and (LShown < 9) then
        begin
          Inc(LShown);
          LTexts := LTexts + [IntToStr(LShown)];
          LObjects := LObjects + [TObject(FQuickAccess[I])];
        end;
      end;
    end;

    if FShowApplicationButton then
    begin
      LTexts := LTexts + [FApplicationKeyTip];
      LObjects := LObjects + [TObject(Self)];
    end;

    for var I := 0 to FTabs.Count - 1 do
    begin
      if FTabs[I].Visible then
      begin
        LTexts := LTexts + [FTabs[I].KeyTip];
        LObjects := LObjects + [TObject(FTabs[I])];
      end;
    end;
  end
  else
  begin
    for var LGrp in ShownGroups do
    begin
      if not LGrp.Visible then
      begin
        Continue;
      end;

      { 접힌 그룹은 그룹 자체가 하나의 단추다 — 그룹 키팁으로 펼친다. }
      if GroupState(LGrp) = rgsCollapsed then
      begin
        LTexts := LTexts + [LGrp.KeyTip];
        LObjects := LObjects + [TObject(LGrp)];
        Continue;
      end;

      { 런처는 그룹의 아이템(TRibbonItems)으로 가리킨다 — 그룹 자체는 접힌 그룹의 몫이다 }
      if not GroupLauncher(LGrp).IsEmpty then
      begin
        LTexts := LTexts + [LGrp.LauncherKeyTip];
        LObjects := LObjects + [TObject(LGrp.Items)];
      end;

      for var I := 0 to LGrp.Items.Count - 1 do
      begin
        var LItem := LGrp.Items[I];

        if LItem.Visible and LItem.DisplayEnabled and not LItem.FBounds.IsEmpty then
        begin
          LTexts := LTexts + [LItem.KeyTip];
          LObjects := LObjects + [TObject(LItem)];
        end;
      end;
    end;
  end;

  var LTyped := FKeyTipTyped + UpCase(AChar);
  var LHit: TObject := nil;
  var LPartial := False;

  for var I := 0 to High(LTexts) do
  begin
    var LText := UpperCase(LTexts[I]);

    if LText = '' then
    begin
      Continue;
    end;

    if LText = LTyped then
    begin
      LHit := LObjects[I];
      Break;
    end;

    if LText.StartsWith(LTyped) then
    begin
      LPartial := True;
    end;
  end;

  if not Assigned(LHit) then
  begin
    { 더 칠 글자가 남은 키팁이 있으면 기다린다 — 그 글자로 시작하는 배지만 남는다 }
    if LPartial then
    begin
      FKeyTipTyped := LTyped;
      Invalidate;
      Result := True;
    end;

    Exit;
  end;

  Result := True;
  FKeyTipTyped := '';

  if LHit = Self then
  begin
    EndKeyTips;
    ApplicationButtonClick;
  end
  else
  if LHit is TRibbonTab then
  begin
    ActiveTabIndex := TRibbonTab(LHit).Index;
    BeginTempExpand;
    FKeyTipTab := FActiveTabIndex;
    FKeyTipStage := ktsItems;
    Invalidate;
  end
  else
  if LHit is TRibbonGroup then
  begin
    EndKeyTips;
    { 판이 뜨면 그 안의 키팁이 이어진다(Office) }
    ShowGroupDropdown(TRibbonGroup(LHit), True);
  end
  else
  if LHit is TRibbonItems then
  begin
    EndKeyTips;

    for var LGrp in ShownGroups do
    begin
      if LGrp.Items = LHit then
      begin
        LauncherClick(LGrp);
        Break;
      end;
    end;
  end
  else
  begin
    var LItem := TRibbonItem(LHit);
    EndKeyTips;

    if LItem.Kind = rikGallery then
    begin
      ShowGalleryDropdown(LItem);
    end
    else
    if LItem.Kind = rikControl then
    begin
      { 얹은 컨트롤(콤보)은 키팁으로 포커스를 받는다 }
      if (LItem.Control is TWinControl) and TWinControl(LItem.Control).CanFocus then
      begin
        TWinControl(LItem.Control).SetFocus;
      end;
    end
    else
    if LItem.Kind = rikDropdown then
    begin
      ShowItemDropdown(LItem);
    end
    else
    begin
      ExecuteItem(LItem);
    end;
  end;
end;

procedure TRibbon.CMDialogChar(var AMsg: TCMDialogChar);
begin
  { 주의: 키팁 — Alt+글자. VCL 이 Alt 조합을 CM_DIALOGCHAR 로 뿌려 주므로 후킹이 필요 없다.
    Alt 를 누른 채 글자를 치면 단계와 무관하게 바로 먹는다(Office 도 Alt+H+B 로 이어친다).
    호스트가 단계를 몰아 주면(ProcessKeyTip) 두 번째 글자는 Alt 없이도 받는다. }
  var LCh := UpCase(Char(AMsg.CharCode));

  { 아직 단계를 시작하지 않았으면 1단계부터 — 탭을 먼저 맞춰 본다. }
  if FKeyTipStage = ktsNone then
  begin
    FKeyTipStage := ktsTabs;
  end;

  if ProcessKeyTip(LCh) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  { 1단계에서 못 맞췄으면 지금 탭의 아이템으로 한 번 더 시도한다 —
    Alt 를 누른 채로는 탭을 거치지 않고 바로 아이템을 부를 수 있어야 한다. }
  if FKeyTipStage = ktsTabs then
  begin
    FKeyTipStage := ktsItems;
    try
      if ProcessKeyTip(LCh) then
      begin
        AMsg.Result := 1;
        Exit;
      end;
    finally
      { 못 맞췄으면 단계를 되돌린다 — 배지가 엉뚱하게 남지 않도록. }
      if FKeyTipStage = ktsItems then
      begin
        FKeyTipStage := ktsNone;
      end;
    end;
  end;

  inherited;
end;

function TRibbon.KeyTipShown(const AText: string; AStage: TRibbonKeyTipStage): Boolean;
begin
  Result := False;

  if AText = '' then
  begin
    Exit;
  end;

  { 주의: 단계가 돌고 있으면 그 단계의 배지만 낸다 — Office 는 Alt 직후 탭 글자만,
    탭을 고른 뒤에 아이템 글자를 보여 준다.
    단계를 몰아 주는 호스트가 없으면(ktsNone) Alt 눌림으로 판단한다.
    ShowAccelerators 는 WM_UPDATEUISTATE 를 TCustomForm 이 받아 갱신하는 전역 상태다. }
  if FKeyTipStage <> ktsNone then
  begin
    if FKeyTipStage <> AStage then
    begin
      Exit;
    end;
  end
  else
  if not ShowAccelerators then
  begin
    Exit;
  end;

  { 여러 글자 키팁을 치는 중이면 그 글자로 시작하는 것만 남긴다 }
  if (FKeyTipTyped <> '') and not UpperCase(AText).StartsWith(FKeyTipTyped) then
  begin
    Exit;
  end;

  Result := True;
end;

procedure TRibbon.PaintKeyTip(const ARect: TRect; const AText: string;
  AStage: TRibbonKeyTipStage);
begin
  if not KeyTipShown(AText, AStage) then
  begin
    Exit;
  end;

  DrawKeyTipBox(D2D, ARect, AText, False);
end;

procedure TRibbon.AddTabKeyTip(const ARect: TRect; const AText: string);
begin
  if KeyTipShown(AText, ktsTabs) then
  begin
    FTabKeyTipRects := FTabKeyTipRects + [ARect];
    FTabKeyTipTexts := FTabKeyTipTexts + [AText];
  end;
end;

procedure TRibbon.PaintTabKeyTips;
begin
  { 탭은 글자뿐이라 배지를 안에 얹으면 이름이 가려진다. Word 처럼 탭 아래 변에 걸쳐 놓는다 —
    아래 절반이 판 위로 나가므로 판을 다 그린 뒤에 그린다. }
  { 그리는 중에는 폼의 오버레이 목록을 바꿀 수 없다 — 층을 얹고 걷는 일은 그린 뒤로 미룬다. }
  var LWanted := FMinimized and (Length(FTabKeyTipRects) > 0);

  if LWanted <> FKeyTipLayerWanted then
  begin
    FKeyTipLayerWanted := LWanted;
    TAsync.PostAlive(FAlive,
      procedure
      begin
        SyncKeyTipLayer;
      end);
  end;

  if Assigned(FKeyTipLayer) then
  begin
    TRibbonKeyTipLayer(FKeyTipLayer).FRects := FTabKeyTipRects;
    TRibbonKeyTipLayer(FKeyTipLayer).FTexts := FTabKeyTipTexts;
  end
  else
  if not LWanted then
  begin
    for var I := 0 to High(FTabKeyTipRects) do
    begin
      DrawKeyTipBox(D2D, FTabKeyTipRects[I], FTabKeyTipTexts[I], True);
    end;
  end;

  FTabKeyTipRects := nil;
  FTabKeyTipTexts := nil;
  D2D.SetFont(Font.Name, Font.Size);
end;

procedure TRibbon.SyncKeyTipLayer;
begin
  if not FKeyTipLayerWanted then
  begin
    FreeAndNil(FKeyTipLayer);
    Exit;
  end;

  var LForm := Vcl.WinForms.GetParentForm(Self);

  if (LForm = nil) or not LForm.HandleAllocated then
  begin
    Exit;
  end;

  if FKeyTipLayer = nil then
  begin
    var LLayer := TRibbonKeyTipLayer.Create(nil);
    LLayer.FRibbon := Self;
    FKeyTipLayer := LLayer;
    LForm.AddOverlay(LLayer, False);
  end;

  var LCorner := LForm.ScreenToClient(ClientToScreen(Point(0, 0)));
  FKeyTipLayer.SetBounds(LCorner.X, LCorner.Y, Width, Height + Sc(CTAB_H));
  Invalidate;
end;

procedure TRibbonKeyTipLayer.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  for var I := 0 to High(FRects) do
  begin
    FRibbon.DrawKeyTipBox(ACanvas, FRects[I], FTexts[I], True);
  end;
end;

procedure TRibbon.DrawKeyTipBox(ACanvas: TD2DCanvas; const ARect: TRect; const AText: string; AOnBottomEdge: Boolean);
begin
  ACanvas.SetFont(Font.Name, Font.Size - 1, True);
  var LTs := ACanvas.MeasureText(AText);
  var LPad := Sc(CKEYTIP_PAD);

  var LW := Round(LTs.cx) + LPad * 2;
  var LH := Round(LTs.cy) + LPad;

  { 주의: 배지는 대상 사각형 '안' 아래쪽에 얹는다. 아래 변에 가운데를 맞추면
    (ARect.Bottom - LH div 2) 절반이 밖으로 나가 잘려 보인다. 탭 줄만 예외다(PaintTabKeyTips). }
  var LX := ARect.Left + (ARect.Width - LW) div 2;
  var LY := ARect.Bottom - LH - Sc(1);

  if AOnBottomEdge then
  begin
    LY := ARect.Bottom - LH div 2;
  end;

  if LY < ARect.Top then
  begin
    LY := ARect.Top;
  end;

  var LR := Rect(LX, LY, LX + LW, LY + LH);

  ACanvas.FillRoundRect(LR, Sc(2), ColorOf(rcKeyTip));
  ACanvas.DrawRoundRectOutline(LR, Sc(2), ColorOf(rcKeyTipBorder));
  ACanvas.DrawText(AText, LR.Left + LPad, LR.Top + LPad div 2, ColorOf(rcKeyTipText));
end;

procedure TRibbon.PaintQuickAccess;
begin
  if FQatRect.IsEmpty then
  begin
    Exit;
  end;

  D2D.FillRect(FQatRect, ColorOf(rcBackground));

  for var I := 0 to FQuickAccess.Count - 1 do
  begin
    var LItem := FQuickAccess[I];

    if LItem.FBounds.IsEmpty then
    begin
      Continue;
    end;

    var LEnabled := LItem.DisplayEnabled;
    var LFg := ColorOf(rcItemText);

    if not LEnabled then
    begin
      LFg := ColorOf(rcItemDisabledText);
    end;

    if (FHotItem = LItem) and LEnabled then
    begin
      D2D.FillRoundRect(LItem.FBounds, Sc(3), ColorOf(rcItemHover));
    end;

    var LIcon := ItemIcon(FImages, LItem.ImageIndex, LItem.DisplayIcon);
    if Assigned(LIcon) then
    begin
      var LSz := Sc(CSMALL_ICON);
      LIcon.DrawState(D2D,
        LItem.FBounds.Left + (LItem.FBounds.Width - LSz) div 2,
        LItem.FBounds.Top + (LItem.FBounds.Height - LSz) div 2, LSz, LFg, LEnabled);
    end;

    { 주의: QAT 키팁은 Office 에서 숫자다(Alt→1,2,3…). 아이템에 적어 두지 않아도
      자리 순서대로 매긴다 — 순서가 바뀌면 번호도 따라 바뀌는 것이 맞다. }
    if I < 9 then
    begin
      PaintKeyTip(LItem.FBounds, IntToStr(I + 1), ktsTabs);
    end;
  end;

  { 사용자 지정 꺾쇠 }
  if not FQatCustomRect.IsEmpty then
  begin
    D2D.DrawArrow(FQatCustomRect.CenterPoint.X, FQatCustomRect.CenterPoint.Y,
      adDown, ColorOf(rcGlyph), Sc(3));
  end;
end;

procedure TRibbon.PaintContextBand;
begin
  if FContextBandRect.IsEmpty then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);

  { 같은 ContextName 을 가진 연속 탭을 하나의 색 띠로 묶는다. }
  var I := 0;
  while I < FTabs.Count do
  begin
    var LTab := FTabs[I];

    if not LTab.Visible or (LTab.ContextName = '') then
    begin
      Inc(I);
      Continue;
    end;

    var LLeft := LTab.FTabRect.Left;
    var LRight := LTab.FTabRect.Right;
    var LName := LTab.ContextName;

    var LColor := LTab.ContextColor;
    if LColor = clNone then
    begin
      LColor := ColorOf(rcTabActiveLine);
    end;

    var J := I + 1;
    while (J < FTabs.Count) and FTabs[J].Visible and
          SameText(FTabs[J].ContextName, LName) do
    begin
      LRight := FTabs[J].FTabRect.Right;
      Inc(J);
    end;

    var LBand := Rect(LLeft, FContextBandRect.Top, LRight, FContextBandRect.Bottom);
    D2D.FillRect(LBand, LColor, 0.18);
    D2D.DrawHLine(LBand.Left, LBand.Right, LBand.Top, LColor, 1.0, ScF(2));

    var LTs := D2D.MeasureText(LName);
    D2D.DrawText(LName,
      LBand.Left + (LBand.Width - Round(LTs.cx)) div 2,
      LBand.Top + (LBand.Height - Round(LTs.cy)) div 2, LColor);

    I := J;
  end;
end;

procedure TRibbon.PaintTabStrip;
begin
  D2D.FillRect(FTabStripRect, ColorOf(rcBackground));

  { 애플리케이션 단추 }
  if not FAppRect.IsEmpty then
  begin
    { 지금의 Word 는 '파일'도 다른 탭과 같은 글자 탭이다(색을 채운 단추는 2019 까지의 모양). }
    D2D.SetFont(Font.Name, TabFontSize);

    var LCap := DisplayApplicationCaption;
    var LTs := D2D.MeasureText(LCap);
    D2D.DrawText(LCap,
      FAppRect.Left + (FAppRect.Width - Round(LTs.cx)) div 2,
      FAppRect.Top + (FAppRect.Height - Round(LTs.cy)) div 2,
      ColorOf(rcTabText));

    AddTabKeyTip(FAppRect, FApplicationKeyTip);
    D2D.SetFont(Font.Name, TabFontSize);
  end;

  D2D.SetFont(Font.Name, TabFontSize);

  for var I := 0 to FTabs.Count - 1 do
  begin
    var LTab := FTabs[I];

    if LTab.FTabRect.IsEmpty then
    begin
      Continue;
    end;

    var LActive := (I = FActiveTabIndex) and not FMinimized;
    var LFg := ColorOf(rcTabText);

    if LActive then
    begin
      { Word 의 활성 탭은 상자가 아니다 — 글자 아래에 강조색 밑줄만 긋는다(아래에서 글자 폭에 맞춰 그린다). }
      LFg := ColorOf(rcTabActiveText);
    end
    else
    if FHotTab = I then
    begin
      D2D.FillRoundRect(
        Rect(LTab.FTabRect.Left + Sc(2), LTab.FTabRect.Top + Sc(3),
             LTab.FTabRect.Right - Sc(2), LTab.FTabRect.Bottom - Sc(1)),
        Sc(3), ColorOf(rcTabHover), 0.7);
      LFg := ColorOf(rcTabActiveText);
    end;

    { 컨텍스트 탭은 글자색으로도 구분한다 — 띠만으로는 활성 탭에서 표가 안 난다. }
    if LTab.ContextName <> '' then
    begin
      var LC := LTab.ContextColor;
      if LC = clNone then
      begin
        LC := ColorOf(rcTabActiveLine);
      end;

      LFg := LC;
    end;

    var LTs := D2D.MeasureText(LTab.Caption);
    var LTextX := LTab.FTabRect.Left + (LTab.FTabRect.Width - Round(LTs.cx)) div 2;
    var LTextY := LTab.FTabRect.Top + (LTab.FTabRect.Height - Round(LTs.cy)) div 2;

    D2D.DrawText(LTab.Caption, LTextX, LTextY, LFg);

    if LActive then
    begin
      var LLineColor := ColorOf(rcTabActiveLine);

      if (LTab.ContextName <> '') and (LTab.ContextColor <> clNone) then
      begin
        LLineColor := LTab.ContextColor;
      end;

      D2D.FillRoundRect(
        Rect(LTextX, LTab.FTabRect.Bottom - Sc(4), LTextX + Round(LTs.cx), LTab.FTabRect.Bottom - Sc(1)),
        Sc(1), LLineColor);
    end;

    { 키보드가 탭 줄에 있으면(아이템에 앉지 않았으면) 활성 탭에 포커스 사각을 그린다. }
    if Focused and FKeyboardActive and not Assigned(FKeyItem) and (I = FActiveTabIndex) then
    begin
      D2D.DrawFocusRect(LTab.FTabRect, ColorOf(rcFocus));
    end;

    AddTabKeyTip(LTab.FTabRect, LTab.KeyTip);
  end;

end;

procedure TRibbon.PaintMinimizeButton;
begin
  if FMinButtonRect.IsEmpty then
  begin
    Exit;
  end;

  { 접기 단추 — 위/아래 꺾쇠. 펼쳐 있으면 본문 판 위에 놓이므로 판을 그린 다음에 그린다. }
  var LArrowDir := adUp;
  if FMinimized then
  begin
    LArrowDir := adDown;
  end;

  D2D.DrawArrow(FMinButtonRect.CenterPoint.X, FMinButtonRect.CenterPoint.Y,
    LArrowDir, ColorOf(rcGlyph), Sc(4));
end;

procedure TRibbon.PaintItem(AItem: TRibbonItem; AGroup: TRibbonGroup);
begin
  if AItem.FBounds.IsEmpty then
  begin
    Exit;
  end;

  var LR := AItem.FBounds;

  if AItem.Kind = rikSeparator then
  begin
    var LX := LR.CenterPoint.X;
    D2D.DrawLine(LX, LR.Top + Sc(3), LX, LR.Bottom - Sc(3), ColorOf(rcSeparator), 1.0, 1.0);
    Exit;
  end;

  if AItem.Kind = rikControl then
  begin
    Exit;   { 얹은 컨트롤이 스스로 그린다 }
  end;

  if AItem.Kind = rikGallery then
  begin
    { 갤러리 — 칸을 늘어놓고 고른 칸을 강조, 오른쪽 끝에 펼침 화살표.
      칸은 그룹 높이를 다 쓰는 세로로 긴 미리보기다(Office 빠른 스타일과 같다). }
    D2D.FillRoundRect(LR, Sc(3), ColorOf(rcGallery));
    D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcSeparator));

    var LCell := GalleryCellWidth(AItem);
    var LTop := AItem.FGalleryTop;
    var LCount := Min(CGALLERY_SHOWN, Max(0, AItem.Choices.Count - LTop));

    D2D.SetFont(Font.Name, Max(7, Font.Size - 1));

    for var S := 0 to LCount - 1 do
    begin
      var C := LTop + S;   { 슬롯 → 선택지 인덱스 }

      var LCr := Rect(LR.Left + Sc(2) + S * LCell, LR.Top + Sc(2),
        LR.Left + Sc(2) + (S + 1) * LCell - Sc(2), LR.Bottom - Sc(2));

      PaintGalleryCell(LCr, AItem, C, False);
    end;

    { 주의: 오른쪽 단추 띠 — ▲(위로) / ▼(아래로) / ⌄(펼침). Office 갤러리와 같다.
      끝에 닿은 방향은 흐리게 그려 더 굴릴 수 없음을 알린다. }
    var LStrip := GalleryButtonStrip(AItem);

    if not LStrip.IsEmpty then
    begin
      D2D.DrawVLine(LStrip.Left, LStrip.Top + Sc(2), LStrip.Bottom - Sc(2),
        ColorOf(rcSeparator), 0.8, 1.0);

      var LThird := LStrip.Height div 3;
      var LMaxTop := GalleryLastRow(AItem);
      var LCx := LStrip.CenterPoint.X;

      { 눌린 단추 자리를 알 수 있게 마우스가 얹힌 칸은 옅게 칠한다. }
      var LHotBtn := -1;

      if FHotItem = AItem then
      begin
        LHotBtn := GalleryButtonAt(AItem, FMouseX, FMouseY);
      end;

      for var B := 0 to 2 do
      begin
        var LBr := Rect(LStrip.Left, LStrip.Top + B * LThird,
          LStrip.Right, LStrip.Top + (B + 1) * LThird);

        if B = 2 then
        begin
          LBr.Bottom := LStrip.Bottom;   { 나머지 높이는 마지막 칸이 갖는다 }
        end;

        var LEnabledBtn := True;

        if B = 0 then
        begin
          LEnabledBtn := AItem.FGalleryTop > 0;
        end
        else
        if B = 1 then
        begin
          LEnabledBtn := AItem.FGalleryTop < LMaxTop;
        end;

        if (LHotBtn = B) and LEnabledBtn then
        begin
          D2D.FillRect(LBr, ColorOf(rcItemHover), 0.7);
        end;

        { DrawArrow 에는 알파 인자가 없다 — 흐리게 보여야 하면 색을 흐린 토큰으로 바꾼다. }
        var LBtnFg := ColorOf(rcGlyph);

        if not LEnabledBtn then
        begin
          LBtnFg := ColorOf(rcItemDisabledText);
        end;

        var LDir := adUp;

        if B > 0 then
        begin
          LDir := adDown;
        end;

        D2D.DrawArrow(LCx, LBr.CenterPoint.Y, LDir, LBtnFg, Sc(3));
      end;

      { 세 번째는 '펼침' 이라 아래 짧은 선을 덧대 ▼ 와 구분한다. }
      var LMoreY := LStrip.Top + 2 * LThird + (LStrip.Bottom - (LStrip.Top + 2 * LThird)) div 2;
      D2D.DrawHLine(LCx - Sc(3), LCx + Sc(3), LMoreY + Sc(4),
        ColorOf(rcGlyph), 1.0, 1.0);
    end;

    Exit;
  end;

  var LEnabled := AItem.DisplayEnabled;
  var LChecked := AItem.DisplayChecked;

  var LFg := ColorOf(rcItemText);
  if not LEnabled then
  begin
    LFg := ColorOf(rcItemDisabledText);
  end;

  { 배경 — 눌림 > 체크 > 호버.
    주의: 채움만으로는 경계가 흐려 '떠 있는' 느낌이 안 난다. 얇은 테두리를 같이 둔다. }
  if (FPressedItem = AItem) and LEnabled then
  begin
    D2D.FillRoundRect(LR, Sc(3), ColorOf(rcItemAccent), 0.30);
    D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcItemAccent), 0.55);
  end
  else
  if LChecked then
  begin
    D2D.FillRoundRect(LR, Sc(3), ColorOf(rcItemHover));
    D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcItemAccent), 0.45);
  end
  else
  if (FHotItem = AItem) and LEnabled then
  begin
    D2D.FillRoundRect(LR, Sc(3), ColorOf(rcItemHover), 0.60);
    D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcItemAccent), 0.30);
  end;

  var LIcon := ItemIcon(FImages, AItem.ImageIndex, AItem.DisplayIcon);
  var LTxt := AItem.DisplayCaption;

  D2D.SetFont(Font.Name, Font.Size);

  if AItem.FEffSize = risLarge then
  begin
    { 큰 단추 — 아이콘 위, 글자 아래(최대 두 줄). }
    var LSz := Sc(CLARGE_ICON);

    if Assigned(LIcon) then
    begin
      LIcon.DrawState(D2D, LR.Left + (LR.Width - LSz) div 2, LR.Top + Sc(3), LSz, LFg, LEnabled);
    end;

    if LTxt <> '' then
    begin
      var LL1 := '';
      var LL2 := '';
      SplitLargeCaption(LTxt, LL1, LL2);

      var LY := LR.Top + Sc(3) + LSz + Sc(1);
      var LTs := D2D.MeasureText(LL1);

      D2D.DrawText(LL1, LR.Left + (LR.Width - Round(LTs.cx)) div 2, LY, LFg);

      if LL2 <> '' then
      begin
        Inc(LY, Round(LTs.cy));
        var LTs2 := D2D.MeasureText(LL2);
        D2D.DrawText(LL2, LR.Left + (LR.Width - Round(LTs2.cx)) div 2, LY, LFg);
      end;
    end;

    if AItem.Kind in [rikDropdown, rikSplit] then
    begin
      D2D.DrawArrow(LR.CenterPoint.X, LR.Bottom - Sc(4), adDown, LFg, Sc(3));
    end;

    { 주의: split 은 본문과 화살표가 서로 다른 동작을 한다 — 마우스를 얹었을 때만
      경계선을 보여 준다. 늘 그으면 두 줄짜리 캡션과 겹친다. }
    if (FHotItem = AItem) and LEnabled then
    begin
      var LSplitLarge := SplitArrowRect(AItem);

      if not LSplitLarge.IsEmpty then
      begin
        D2D.DrawHLine(LSplitLarge.Left + Sc(4), LSplitLarge.Right - Sc(4),
          LSplitLarge.Top, LFg, 0.35, 1.0);
      end;
    end;
  end
  else
  begin
    { 보통/작게 — 아이콘과 글자를 가로로. }
    var LSz := Sc(CSMALL_ICON);
    var LX := LR.Left + Sc(CTEXT_PAD);

    if Assigned(LIcon) then
    begin
      LIcon.DrawState(D2D, LX, LR.Top + (LR.Height - LSz) div 2, LSz, LFg, LEnabled);
      Inc(LX, LSz + Sc(CTEXT_PAD));
    end;

    if (AItem.FEffSize = risMedium) and (LTxt <> '') then
    begin
      var LTs := D2D.MeasureText(LTxt);
      D2D.DrawText(LTxt, LX, LR.Top + (LR.Height - Round(LTs.cy)) div 2, LFg);
    end;

    if AItem.Kind in [rikDropdown, rikSplit] then
    begin
      D2D.DrawArrow(LR.Right - Sc(6), LR.CenterPoint.Y, adDown, LFg, Sc(3));
    end;

    { split 의 두 영역 경계 — 마우스를 얹었을 때만 세로선을 보여 준다. }
    if (FHotItem = AItem) and LEnabled then
    begin
      var LSplitSmall := SplitArrowRect(AItem);

      if not LSplitSmall.IsEmpty then
      begin
        D2D.DrawVLine(LSplitSmall.Left, LSplitSmall.Top + Sc(3),
          LSplitSmall.Bottom - Sc(3), LFg, 0.35, 1.0);
      end;
    end;
  end;

  { 주의: 키보드 자리는 hot(마우스)과 <b>따로</b> 표시한다 — 마우스를 얹은 것과 지금 입력이
    가는 곳은 다른 뜻이다. 포커스를 잃으면 사라지는 것이 맞다. }
  if Focused and (FKeyItem = AItem) then
  begin
    D2D.DrawFocusRect(LR, ColorOf(rcFocus));
  end;

  PaintKeyTip(LR, AItem.KeyTip, ktsItems);
end;

procedure TRibbon.PaintGalleryCell(const ACell: TRect; AItem: TRibbonItem; AChoice: Integer; AHot: Boolean);
begin
  if AChoice = AItem.ChoiceIndex then
  begin
    D2D.FillRoundRect(ACell, Sc(2), ColorOf(rcItemHover));
    D2D.DrawRoundRectOutline(ACell, Sc(2), ColorOf(rcItemAccent), 0.55);
  end
  else
  begin
    D2D.FillRoundRect(ACell, Sc(2), ColorOf(rcGalleryCell));
    D2D.DrawRoundRectOutline(ACell, Sc(2), ColorOf(rcSeparator), 0.6);
  end;

  { 앱이 미리보기를 직접 그리면 기본 그림은 건너뛴다(Word 의 스타일 갤러리는 이름을 그 서식으로 쓴다) }
  var LHandled := False;

  if Assigned(EventRibbon.FOnDrawGalleryCell) then
  begin
    EventRibbon.FOnDrawGalleryCell(EventRibbon, AItem, AChoice, D2D, ACell, LHandled);
    D2D.SetFont(Font.Name, Font.Size);
  end;

  if LHandled then
  begin
    if AHot then
    begin
      D2D.DrawRoundRectOutline(ACell, Sc(2), ColorOf(rcFocus), 0.9);
    end;

    Exit;
  end;

  { 주의: 칸 안쪽은 '문단 미리보기' — 가로줄 몇 개로 서식을 짐작하게 한다.
    글자만 있으면 칸이 커진 만큼 더 허전해 보인다. }
  var LPad := Sc(5);
  var LLineY := ACell.Top + LPad + Sc(2);
  var LLineGap := Sc(4);
  var LLineH := Max(1, Sc(2));

  for var K := 0 to 2 do
  begin
    if LLineY + LLineH > ACell.Bottom - Sc(16) then
    begin
      Break;
    end;

    { 첫 줄은 제목처럼 굵고 짧게, 나머지는 본문처럼 얇고 길게. }
    var LLineW := ACell.Width - LPad * 2;
    var LThick := LLineH;

    if K = 0 then
    begin
      LLineW := (ACell.Width - LPad * 2) * 2 div 3;
      LThick := LLineH + Sc(1);
    end;

    D2D.FillRect(Rect(ACell.Left + LPad, LLineY,
      ACell.Left + LPad + LLineW, LLineY + LThick), ColorOf(rcGlyph), 0.45);

    Inc(LLineY, LThick + LLineGap);
  end;

  var LTxt := AItem.Choices[AChoice];
  var LTs := D2D.MeasureText(LTxt);

  D2D.DrawText(LTxt,
    ACell.Left + (ACell.Width - Round(LTs.cx)) div 2,
    ACell.Bottom - Round(LTs.cy) - Sc(3), ColorOf(rcItemText));

  { 펼친 판에서 마우스·키보드가 있는 칸 }
  if AHot then
  begin
    D2D.DrawRoundRectOutline(ACell, Sc(2), ColorOf(rcFocus), 0.9);
  end;
end;

function TRibbon.GalleryPanelCell(AChoice: Integer): TRect;
begin
  var LCell := GalleryCellWidth(FPopupGallery);
  var LCellH := Sc(FGroupHeight) - Sc(CGROUP_CAPTION_H) - Sc(12);
  var LCol := AChoice mod CGALLERY_SHOWN;
  var LRow := AChoice div CGALLERY_SHOWN - FGalleryPanelTop;

  { 넘겨져 보이지 않는 줄 }
  if (LRow < 0) or (LRow >= CGALLERY_PANEL_ROWS) then
  begin
    Exit(TRect.Empty);
  end;

  Result := Rect(Sc(3) + LCol * LCell, Sc(3) + LRow * (LCellH + Sc(2)),
    Sc(3) + (LCol + 1) * LCell - Sc(2), Sc(3) + LRow * (LCellH + Sc(2)) + LCellH);
end;

function TRibbon.GalleryPanelCellAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  if not Assigned(FPopupGallery) then
  begin
    Exit;
  end;

  for var I := 0 to FPopupGallery.Choices.Count - 1 do
  begin
    if GalleryPanelCell(I).Contains(Point(AX, AY)) then
    begin
      Exit(I);
    end;
  end;
end;

function TRibbon.GalleryPanelRows: Integer;
begin
  Result := 0;

  if Assigned(FPopupGallery) then
  begin
    Result := (FPopupGallery.Choices.Count + CGALLERY_SHOWN - 1) div CGALLERY_SHOWN;
  end;
end;

procedure TRibbon.ShowGalleryPanelCell(AChoice: Integer);
begin
  var LRow := AChoice div CGALLERY_SHOWN;
  var LTop := FGalleryPanelTop;

  if LRow < LTop then
  begin
    LTop := LRow;
  end
  else
  if LRow >= LTop + CGALLERY_PANEL_ROWS then
  begin
    LTop := LRow - CGALLERY_PANEL_ROWS + 1;
  end;

  LTop := Max(0, Min(LTop, GalleryPanelRows - CGALLERY_PANEL_ROWS));

  if LTop <> FGalleryPanelTop then
  begin
    FGalleryPanelTop := LTop;
    Invalidate;
  end;
end;

procedure TRibbon.PaintGalleryPanel;
begin
  D2D.FillRect(ClientRect, ColorOf(rcGallery));
  D2D.SetFont(Font.Name, Max(7, Font.Size - 1));

  for var I := 0 to FPopupGallery.Choices.Count - 1 do
  begin
    var LCell := GalleryPanelCell(I);

    if not LCell.IsEmpty then
    begin
      PaintGalleryCell(LCell, FPopupGallery, I, I = FGalleryHot);
    end;
  end;

  { 넘칠 때는 오른쪽 가장자리에 지금 자리를 알리는 가는 막대 }
  var LRows := GalleryPanelRows;

  if LRows > CGALLERY_PANEL_ROWS then
  begin
    var LTrack := Rect(Width - Sc(5), Sc(3), Width - Sc(2), Height - Sc(3));
    var LThumbH := Max(Sc(12), LTrack.Height * CGALLERY_PANEL_ROWS div LRows);
    var LThumbY := LTrack.Top + (LTrack.Height - LThumbH) * FGalleryPanelTop div (LRows - CGALLERY_PANEL_ROWS);

    D2D.FillRoundRect(Rect(LTrack.Left, LThumbY, LTrack.Right, LThumbY + LThumbH), Sc(1), ColorOf(rcGlyph), 0.5);
  end;

  D2D.DrawRect(Rect(0, 0, Width - 1, Height - 1), ColorOf(rcPanelBorder));
end;

procedure TRibbon.PickGalleryPanelCell(AChoice: Integer);
begin
  if not Assigned(FPopupOwner) or (AChoice < 0) then
  begin
    Exit;
  end;

  FPopupOwner.FPendingChoice := AChoice;

  if FPopupOwner.FGalleryWindow is TPopupControl then
  begin
    TPopupControl(FPopupOwner.FGalleryWindow).ClosePopup;
  end;
end;

procedure TRibbon.PaintGroup(AGroup: TRibbonGroup);
begin
  if GroupBounds(AGroup).IsEmpty then
  begin
    Exit;
  end;

  var LR := GroupBounds(AGroup);

  { 그룹 사이 구분선 — 그룹과 그룹 '사이 가운데'에 두고 위아래를 넉넉히 띄운다.
    주의: 그룹 경계에 딱 붙이면 아이템과 너무 가까워 답답해 보인다. }
  if not Assigned(FPopupGroup) then
  begin
    D2D.DrawLine(LR.Right + Sc(CGROUP_GAP) div 2, LR.Top + Sc(6),
      LR.Right + Sc(CGROUP_GAP) div 2, LR.Bottom - Sc(6),
      ColorOf(rcSeparator), 1.0, 1.0);
  end;

  D2D.SetFont(Font.Name, Font.Size);

  if GroupState(AGroup) = rgsCollapsed then
  begin
    { 접힌 그룹 — 아이콘 + 캡션 + 아래 화살표를 한 덩어리로. }
    var LFg := ColorOf(rcItemText);

    { 판이 떠 있는 동안은 눌린 모습 }
    if Assigned(FGroupPopup) and (FGroupPopup.FPopupGroup = AGroup) then
    begin
      D2D.FillRoundRect(LR, Sc(3), ColorOf(rcItemAccent), 0.30);
      D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcItemAccent), 0.55);
    end
    else
    if FHotGroup = AGroup then
    begin
      D2D.FillRoundRect(LR, Sc(3), ColorOf(rcItemHover), 0.60);
      D2D.DrawRoundRectOutline(LR, Sc(3), ColorOf(rcItemAccent), 0.30);
    end;

    { Office 의 접힌 그룹: 아이콘, 그 아래 이름, 맨 아래 화살표 — 서로 겹치지 않게 위에서부터 쌓는다 }
    var LIcon := ItemIcon(FImages, -1, AGroup.IconName);
    var LSz := Sc(CLARGE_ICON);
    var LY := LR.Top + Sc(6);

    if Assigned(LIcon) then
    begin
      LIcon.Draw(D2D, LR.Left + (LR.Width - LSz) div 2, LY, LSz, LFg);
    end;

    Inc(LY, LSz + Sc(4));

    if AGroup.Caption <> '' then
    begin
      var LTs := D2D.MeasureText(AGroup.Caption);
      D2D.DrawText(AGroup.Caption, LR.Left + (LR.Width - Round(LTs.cx)) div 2, LY, LFg);
      Inc(LY, Round(LTs.cy));
    end;

    D2D.DrawArrow(LR.CenterPoint.X, Min(LY + Sc(6), LR.Bottom - Sc(5)), adDown, LFg, Sc(3));
    PaintKeyTip(LR, AGroup.KeyTip, ktsItems);
    Exit;
  end;

  for var I := 0 to AGroup.Items.Count - 1 do
  begin
    PaintItem(AGroup.Items[I], AGroup);
  end;

  { 그룹 캡션 — 아래쪽 가운데. 본문보다 한 단계 작게 둔다(Office 와 같은 위계). }
  if AGroup.Caption <> '' then
  begin
    D2D.SetFont(Font.Name, Max(7, Font.Size - 1));
    var LTs := D2D.MeasureText(AGroup.Caption);
    D2D.DrawText(AGroup.Caption,
      LR.Left + (LR.Width - Round(LTs.cx)) div 2,
      LR.Bottom - Sc(CGROUP_CAPTION_H) + Sc(1), ColorOf(rcGroupCaption));
  end;

  { 대화상자 런처 — 구석의 작은 화살표. }
  if not GroupLauncher(AGroup).IsEmpty then
  begin
    var LLr := GroupLauncher(AGroup);

    if FHotLauncher = AGroup then
    begin
      D2D.FillRoundRect(LLr, Sc(2), ColorOf(rcItemHover), 0.60);
    end;

    { 주의: 글리프는 클릭 영역보다 작다. 사각형을 꽉 채워 그리면 Office 것보다 확연히
      커 보인다 — 누르기 쉬운 넓이는 유지하고 표시만 안쪽으로 물린다. }
    var LGlyph := LLr;
    LGlyph.Inflate(-Sc(CLAUNCHER_INSET), -Sc(CLAUNCHER_INSET));

    D2D.DrawDialogLauncher(LGlyph, ColorOf(rcGlyph));
    PaintKeyTip(LLr, AGroup.LauncherKeyTip, ktsItems);
  end;
end;

function TRibbon.PaintedBgColor: TColor;
begin
  { 주의: 리본은 Color 를 놔둔 채 테마색을 칠한다. 이걸 알려 주지 않으면 얹은 컨트롤
    (rikControl 의 콤보 등)이 둥근 모서리 <b>바깥 삼각형</b>을 엉뚱한 색으로 메워
    네 꼭짓점이 각진 얼룩처럼 보인다 — ParentBgColor 가 Color 만 읽기 때문이다.
    PaintGroupArea 가 칠하는 것과 같은 색을 돌려준다. }
  Result := ColorOf(rcCard);
end;

procedure TRibbon.PaintGroupArea;
begin
  if FMinimized then
  begin
    Exit;
  end;

  { 본문은 Word 처럼 탭 줄 바탕 위에 놓인 둥근 판이다. 접힌 그룹의 판은 창 자체가 판이라 가득 채운다. }
  if Assigned(FPopupGroup) then
  begin
    D2D.FillRect(FGroupAreaRect, ColorOf(rcCard));
  end
  else
  begin
    var LCard := Rect(FGroupAreaRect.Left + Sc(4), FGroupAreaRect.Top,
      FGroupAreaRect.Right - Sc(4), FGroupAreaRect.Bottom - Sc(3));

    D2D.FillRect(FGroupAreaRect, ColorOf(rcBackground));
    { 판은 살짝 떠 있다(Word) — 아래로 옅은 그림자. 판 아래 여백(3)을 넘지 않게 번짐을 작게 둔다. }
    D2D.DrawShadow(LCard, Sc(8), Sc(3), 0, Sc(1), clBlack, 0.16);
    D2D.FillRoundRect(LCard, Sc(8), ColorOf(rcCard));
    D2D.DrawRoundRectOutline(LCard, Sc(8), ColorOf(rcCardBorder));
  end;

  for var LGrp in ShownGroups do
  begin
    PaintGroup(LGrp);
  end;

  if Assigned(FPopupGroup) then
  begin
    D2D.DrawRect(Rect(0, 0, Width - 1, Height - 1), ColorOf(rcPanelBorder));
  end;
end;

function TRibbon.KeepsFontOffsets: Boolean;
begin
  { 보조 글자(Font.Size - 1 등)가 있다 — 스타일의 크기가 와도 본문과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

procedure TRibbon.ResolveColors;

  { 스타일시트가 그 색을 정했을 때만 덮는다 }
  procedure Take(AStyleColor: TColor; ATarget: TRibbonColor);
  begin
    if (AStyleColor <> clNone) and (AStyleColor <> STYLE_TRANSPARENT) then
    begin
      FColors[ATarget] := AStyleColor;
    end;
  end;

  procedure TakeState(AStateColor, ANormalColor: TColor; ATarget: TRibbonColor);
  begin
    if AStateColor <> ANormalColor then
    begin
      Take(AStateColor, ATarget);
    end;
  end;

begin
  FColorsReady := True;

  { 판(접힌 그룹·펼친 갤러리)은 스타일시트가 닿지 않는 따로 만든 리본이다 — 주인의 색을 그대로 쓴다 }
  if Assigned(FPopupOwner) then
  begin
    if not FPopupOwner.FColorsReady then
    begin
      FPopupOwner.ResolveColors;
    end;

    FColors := FPopupOwner.FColors;
    Exit;
  end;

  for var LColor := Low(TRibbonColor) to High(TRibbonColor) do
  begin
    FColors[LColor] := RibbonColor(LColor);
  end;

  { 스타일시트의 부분 색 — TRibbon::tab 에 color·background-color 를 정한 규칙 같은 것 }
  var LTab := ResolvedPartStyle('tab', ssNormal);
  Take(LTab.Bg, rcBackground);
  Take(LTab.Fg, rcTabText);

  { 주의: 상태의 스타일은 기본 규칙을 물려받는다 — ::item 에 글자색만 정해도 ::item:disabled 가 같은 색을 돌려준다.
    기본과 <b>다를 때만</b> 그 상태의 색으로 친다. 안 그러면 쓸 수 없는 항목이 흐려지지 않는다. }
  var LTabHover := ResolvedPartStyle('tab', ssHover);
  TakeState(LTabHover.Bg, LTab.Bg, rcTabHover);
  TakeState(LTabHover.Fg, LTab.Fg, rcTabActiveText);

  var LTabSelected := ResolvedPartStyle('tab', ssSelected);
  TakeState(LTabSelected.Fg, LTab.Fg, rcTabActiveText);
  Take(LTabSelected.BorderColor, rcTabActiveLine);

  var LCard := ResolvedPartStyle('card', ssNormal);
  Take(LCard.Bg, rcCard);
  Take(LCard.BorderColor, rcCardBorder);

  var LGroup := ResolvedPartStyle('group', ssNormal);
  Take(LGroup.Fg, rcGroupCaption);
  Take(LGroup.BorderColor, rcSeparator);

  var LItem := ResolvedPartStyle('item', ssNormal);
  Take(LItem.Fg, rcItemText);

  TakeState(ResolvedPartStyle('item', ssHover).Bg, LItem.Bg, rcItemHover);
  TakeState(ResolvedPartStyle('item', ssDisabled).Fg, LItem.Fg, rcItemDisabledText);
  TakeState(ResolvedPartStyle('item', ssPressed).Bg, LItem.Bg, rcItemAccent);
end;

function TRibbon.ColorOf(AColor: TRibbonColor): TColor;
begin
  if not FColorsReady then
  begin
    ResolveColors;
  end;

  Result := FColors[AColor];
end;

procedure TRibbon.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ResolveColors;

  if not FLayoutValid then
  begin
    Relayout;
  end;

  { 제목 표시줄에 올린 단추 — 아이템이 바뀌었으면 다시 올리고, 쓸 수 있는지는 그릴 때마다 맞춘다 }
  if FQuickAccessInTitleBar and not Assigned(FPopupOwner) then
  begin
    if FCaptionQatStale and not (csLoading in ComponentState) then
    begin
      SyncCaptionQuickAccess;
    end;

    if Assigned(FCaptionQatButtons) then
    begin
      for var I := 0 to FCaptionQatButtons.Count - 1 do
      begin
        if not Assigned(FCaptionQatItems[I]) then
        begin
          Continue;
        end;

        var LButton := TCaptionButtonItem(FCaptionQatButtons[I]);
        var LEnabled := TRibbonItem(FCaptionQatItems[I]).DisplayEnabled;

        if LButton.Enabled <> LEnabled then
        begin
          LButton.Enabled := LEnabled;
        end;

        { 키팁 — 제목 표시줄은 다른 컨트롤이라 여기서 그리지 못하고 단추의 배지로 넘긴다. 번호는 자리 순서다. }
        var LBadge := '';

        if (I < 9) and KeyTipShown(IntToStr(I + 1), ktsTabs) then
        begin
          LBadge := IntToStr(I + 1);
        end;

        if LButton.Badge <> LBadge then
        begin
          LButton.Badge := LBadge;
        end;
      end;
    end;
  end;

  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, ColorOf(rcBackground), LBg);
  D2D.FillRect(Rect(0, 0, Width, Height), LBg);

  { 판(접힌 그룹·펼친 갤러리)은 제 몫만 그린다 }
  if Assigned(FPopupGallery) then
  begin
    PaintGalleryPanel;
    Exit;
  end;

  if Assigned(FPopupGroup) then
  begin
    PushPartStyleFont(D2D, ResolvedPartStyle('item', ssNormal), Font.Name, Font.Size);
    PaintGroupArea;
    PopPartStyleFont(D2D, Font.Name, Font.Size);
    Exit;
  end;

  PaintQuickAccess;
  PaintContextBand;
  { 탭 줄은 ::tab, 그룹·항목은 ::item 의 글꼴 }
  PushPartStyleFont(D2D, ResolvedPartStyle('tab', ssNormal), Font.Name, TabFontSize);
  PaintTabStrip;
  PopPartStyleFont(D2D, Font.Name, Font.Size);
  PushPartStyleFont(D2D, ResolvedPartStyle('item', ssNormal), Font.Name, Font.Size);
  PaintGroupArea;
  PopPartStyleFont(D2D, Font.Name, Font.Size);
  PaintMinimizeButton;
  PaintTabKeyTips;

  { 주의: BeginD2DPaint 로 연 배치는 반드시 EndDraw 로 닫는다 — 안 닫으면 아무것도 나오지 않는다. }
end;
{$ENDREGION}

{$REGION 'TRibbonForm'}
constructor TRibbonForm.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);

  { 주의: 디자이너로 만든 폼은 Create 가 CreateNew 를 부르지 않는다. 그래서 리본을
    여기서만 만들면 .dfm 폼에서는 리본이 없다 — TForm 이 InitializeNewForm 에서
    공통 초기화를 하도록 되어 있으므로 그 경로를 타야 안전하다.
    다만 리본은 '있으면 쓰는' 것이 아니라 이 클래스의 정체라, 두 경로 모두에서
    확실히 생기도록 아래에서 한 번 더 확인한다. }
  if not Assigned(FRibbon) then
  begin
    FRibbon := TRibbon.Create(Self);
    FRibbon.Parent := Self;      { 주의: Parent 를 먼저 — 이후 크기 관련 호출이 안전해진다 }
    FRibbon.Align := alTop;
  end;

  KeyPreview := True;   { Ctrl+F1 을 폼이 먼저 받는다 }
end;

procedure TRibbonForm.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  { Alt 단독 여부 판정 — Alt 가 눌리면 후보로 두고, 다른 키가 오면 취소한다. }
  if AKey = VK_MENU then
  begin
    FAltAlone := True;
  end
  else
  begin
    FAltAlone := False;
  end;

  { Office 관례 — Ctrl+F1 로 리본을 접었다 편다. }
  if (AKey = VK_F1) and (ssCtrl in AShift) and Assigned(FRibbon) then
  begin
    FRibbon.Minimized := not FRibbon.Minimized;
    AKey := 0;
    Exit;
  end;

  { 키팁이 떠 있는 동안 Esc 는 한 단계 물러난다 — 2단계면 탭 선택으로, 1단계면 해제. }
  if (AKey = VK_ESCAPE) and Assigned(FRibbon) and (FRibbon.KeyTipStage <> ktsNone) then
  begin
    if FRibbon.KeyTipStage = ktsItems then
    begin
      FRibbon.BeginKeyTips;
    end
    else
    begin
      FRibbon.EndKeyTips;
    end;

    AKey := 0;
    Exit;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TRibbonForm.KeyPress(var AKey: Char);
begin
  { 주의: 키팁 2단계 — Alt 를 뗀 뒤에는 '맨 글자'를 키팁으로 받는다.
    (Alt 를 누른 채 친 글자는 CM_DIALOGCHAR 로 리본이 직접 받는다.) }
  if Assigned(FRibbon) and (FRibbon.KeyTipStage <> ktsNone) and
     FRibbon.ProcessKeyTip(AKey) then
  begin
    AKey := #0;
    Exit;
  end;

  inherited KeyPress(AKey);
end;

procedure TRibbonForm.KeyUp(var AKey: Word; AShift: TShiftState);
begin
  { 주의: Alt 를 단독으로 눌렀다 떼면 키팁 1단계를 시작한다(Office 와 같다).
    Alt+글자 조합이었다면 그 글자에서 이미 CM_DIALOGCHAR 가 처리했으므로
    여기 오는 것은 '조합 없는 Alt' 뿐이다. }
  if (AKey = VK_MENU) and FAltAlone and Assigned(FRibbon) then
  begin
    FAltAlone := False;

    if FRibbon.KeyTipStage = ktsNone then
    begin
      FRibbon.BeginKeyTips;
    end
    else
    begin
      FRibbon.EndKeyTips;
    end;

    AKey := 0;
    Exit;
  end;

  inherited KeyUp(AKey, AShift);
end;
{$ENDREGION}

{$REGION 'TRibbonCaptionForm'}
procedure TRibbonCaptionForm.InitializeNewForm;
begin
  inherited InitializeNewForm;

  if not Assigned(FRibbon) then
  begin
    FRibbon := TRibbon.Create(Self);
    FRibbon.Parent := Self;      { 주의: Parent 를 먼저 }
    FRibbon.Align := alTop;

    { 주의: QAT 는 제목 표시줄로 올라가므로 리본 자신의 QAT 줄은 끈다 — 이것이
      '병합형' 이 한 줄을 돌려받는 지점이다. }
    FRibbon.ShowQuickAccess := False;

    { 캡션바가 alTop 으로 먼저 자리를 잡았으므로 리본은 그 아래로 간다.
      Top 을 캡션바 아래로 밀어 정렬 순서를 확정한다(같은 alTop 은 Top 순). }
    if Assigned(CaptionBar) then
    begin
      FRibbon.Top := CaptionBar.BoundsRect.Bottom;
    end;
  end;

  KeyPreview := True;   { Ctrl+F1 을 폼이 먼저 받는다 }
end;

procedure TRibbonCaptionForm.CaptionQatClick(ASender: TObject);
begin
  { 호스트 버튼의 Sender 는 TCaptionButtonItem 이다. 같은 자리의 QAT 아이템을 실행한다. }
  if not Assigned(FRibbon) or not (ASender is TCaptionButtonItem) then
  begin
    Exit;
  end;

  var LItem := TCaptionButtonItem(ASender);
  var LIdx := LItem.Index;

  if (LIdx >= 0) and (LIdx < FRibbon.QuickAccess.Count) then
  begin
    FRibbon.ExecuteItem(FRibbon.QuickAccess[LIdx]);
  end;
end;

procedure TRibbonCaptionForm.SyncQuickAccessToCaption;
begin
  if not Assigned(FRibbon) then
  begin
    Exit;
  end;

  CaptionButtons.BeginUpdate;
  try
    CaptionButtons.Clear;

    for var I := 0 to FRibbon.QuickAccess.Count - 1 do
    begin
      var LQ := FRibbon.QuickAccess[I];

      if not LQ.Visible then
      begin
        Continue;
      end;

      var LIcon := LQ.DisplayIcon;
      var LHasIcon := (LIcon <> '') or (LQ.ImageIndex >= 0);

      var LBtn := CaptionButtons.Add;
      LBtn.Align := cbaLeft;   { 앱 아이콘 오른쪽 — Office 의 QAT 자리 }
      LBtn.IconName := LIcon;
      LBtn.ImageIndex := LQ.ImageIndex;
      LBtn.Enabled := LQ.DisplayEnabled;
      LBtn.OnClick := CaptionQatClick;

      { 주의: 캡션에 올리는 QAT 는 <b>이미지만</b> 쓴다 — 글자를 같이 넣으면 제목
        표시줄이 금세 좁아지고 Office 와도 다르다.
        다만 아이콘이 없는 항목은 빈 칸이 되어 버리므로 그때만 글자를 남긴다. }
      if LHasIcon then
      begin
        LBtn.Caption := '';
      end
      else
      begin
        LBtn.Caption := LQ.DisplayCaption;
      end;

      { 주의: 그리지 않더라도 <b>이름은 남긴다</b> — 아이콘만 있는 단추가 화면 리더·자동화에
        '이름 없는 단추' 로 나가지 않도록.
        AccessibleName 은 평문(접근성), Hint 는 툴팁이다 — 툴팁은 HTML(큰 툴팁)이라 이름으로 쓸 수 없다. }
      LBtn.AccessibleName := LQ.DisplayCaption;
      LBtn.Hint := FRibbon.BuildItemHint(LQ);
    end;
  finally
    CaptionButtons.EndUpdate;
  end;
end;

procedure TRibbonCaptionForm.RefreshMergedCaption;
begin
  SyncQuickAccessToCaption;

  if Assigned(CaptionBar) then
  begin
    CaptionBar.Invalidate;
  end;
end;

procedure TRibbonCaptionForm.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  { Office 관례 — Ctrl+F1 로 리본을 접었다 편다. }
  if (AKey = VK_F1) and (ssCtrl in AShift) and Assigned(FRibbon) then
  begin
    FRibbon.Minimized := not FRibbon.Minimized;
    AKey := 0;
    Exit;
  end;

  inherited KeyDown(AKey, AShift);
end;
{$ENDREGION}

{$REGION 'TRibbonItem (Action)'}
function TRibbonItem.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TRibbonItem.SetAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TRibbonItem.ActionShownOn: TControl;
begin
  Result := nil;

  var LRibbon := GetRibbon;
  if (LRibbon = nil) or (Assigned(LRibbon.FBackstage) and LRibbon.FBackstage.Visible) then
    Exit;

  var LGroup := GetGroup;
  if LGroup = nil then
    Exit(if LRibbon.FShowQuickAccess then LRibbon else nil);

  { 접힌 그룹의 항목은 판을 펴면 바로 보인다 — 보이는 것으로 친다 }
  if not LRibbon.FMinimized and LGroup.Visible and (LGroup.GetTab = LRibbon.GetActiveTab) then
    Result := LRibbon;
end;

procedure TRibbonItem.ActionChanged;
begin
  if FActionLink = nil then
  begin
    Exit;
  end;

  { 주의: 액션이 아니라 링크에서 읽는다. 바뀐 값만 옮긴다 — 항목이 따로 정한 캡션이 액션이 꺼질 때 되돌아가지 않게. }
  var LAct := FActionLink;
  if icCaption in LAct.Changes then
    Caption := LAct.Caption;
  if icEnabled in LAct.Changes then
    Enabled := LAct.Enabled;
  if icVisible in LAct.Changes then
    Visible := LAct.Visible;
  if icHint in LAct.Changes then
    Hint := LAct.Hint;
  if icChecked in LAct.Changes then
    Checked := LAct.Checked;
  if (icImage in LAct.Changes) and (LAct.ImageName <> '') then
  begin
    IconName := LAct.ImageName;
  end;
end;

procedure TRibbonItem.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;
{$ENDREGION}

end.
