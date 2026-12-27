/// <summary>
///   사이드 네비게이션 컨트롤. TTreeView 를 대체할 목적의 "현재 위치" 기반 메뉴 네비게이션.
///   선언적 항목 모델(<see cref="TNavItem"/>)을 D2D 로 렌더하며, 섹션 접기·배지·인라인 검색·
///   Compact·인텔리전트 스크롤·자체 리사이즈를 옵션 프로퍼티로 제공한다.
/// </summary>
unit Vcl.NavView;

interface

{$REGION 'uses'}
uses
  Vcl.ActionTargets,
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.PropertyTypes,
  Vcl.AnimTypes,
  Vcl.Animate,
  Vcl.AnimEngine,   // TAnimHandle — 스크롤 전환 트랙을 붙잡아 둔다
  Vcl.Bar,
  Vcl.MenuManager,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.ImgList,
  System.Json,
  Vcl.ScrollBarRenderer,
  Vcl.ScrollControl,
  Vcl.WinXCtrls,
  Vcl.UIAProvider,
  Vcl.Controls,
  Vcl.Color,
  Vcl.Themes;          { TDensity — Density 의 기본값(cdCompact) }
{$ENDREGION}

resourcestring
  SNavViewLoadFromJsonRootNotObject = 'LoadFromJSON: 최상위 JSON 이 객체가 아닙니다.';
  SNavViewLayoutJsonReadFailedFormat = '내비게이션 배치 JSON 을 읽지 못했습니다: %s';
  SNavViewExpandCaption = '확장';
  SNavViewCollapseCaption = '축소';

type
  /// <summary><see cref="TNavView.LoadFromJSON"/> 이 입력 JSON 이 유효하지 않을 때(예: 최상위가
  ///   객체가 아님) 던지는 도메인 예외.</summary>
  ENavViewError = class(Exception);

  /// <summary>내비게이션 헤더 배경의 모서리 모양.</summary>
  TNavHeaderShape = (
    nhsSquare,     // 각진 사각
    nhsRoundTop    // 상단 좌우를 Border.CornerRadius 로 둥글게
  );

  /// <summary>사이드 네비게이션 항목의 종류.</summary>
  TNavItemKind = (
    nikItem,           // 일반 항목(아이콘+라벨+배지, 서브 가능)
    nikGroupHeader,    // 섹션 헤더(클릭 불가, 접기/펼치기)
    nikSeparator       // 구분선
  );

  /// <summary><see cref="TNavItemKind"/> ↔ JSON 문자열("item"/"group"/"separator") 상호 변환 헬퍼.
  ///   <see cref="TNavView.LoadFromJSON"/> 이 사용한다.</summary>
  TNavItemKindHelper = record helper for TNavItemKind
    /// <summary>항목 종류를 JSON 문자열("item"/"group"/"separator")로 변환한다.</summary>
    function ToString: string;
    /// <summary>JSON 문자열을 항목 종류로 변환한다(대소문자 무시). "group"→nikGroupHeader,
    ///   "separator"→nikSeparator, 그 외(빈 문자열·미매칭 포함)는 기본값 nikItem 을 반환한다.</summary>
    class function FromString(const AStr: string): TNavItemKind; static;
  end;

  /// <summary>사이드 네비게이션 전체 표시 모드(펼침/아이콘만/숨김-flyout).</summary>
  TNavDisplayMode = (
    nvmExpanded,
    nvmCompact,
    nvmMinimal
  );

  /// <summary>
  ///   <see cref="TNavItem"/> 을 코드에서 즉시 리터럴 배열로 구성하기 위한 선언적 값 레코드.
  ///   <see cref="TNavView.SetItems"/>/<see cref="TNavView.SetFooterItems"/> 에 배열로 전달하면
  ///   재귀적으로 <see cref="TNavItem"/> 트리(및 <see cref="SubItems"/> 를 통한 1단 서브)로
  ///   변환된다. <b>주의</b>: 값 레코드를 제로 초기화(예: <c>var LDef: TNavItemDef;</c>)하면
  ///   <see cref="Enabled"/>/<see cref="Visible"/> 이 모두 False 가 되는 함정이 있다 — 리터럴을
  ///   직접 채우기보다 <see cref="NavGroup"/>/<see cref="NavItem"/>/<see cref="NavSeparator"/>
  ///   팩토리 함수를 경유해 생성하는 것을 권장한다(둘 다 True 기본값을 보장한다).
  /// </summary>
  TNavItemDef = record
    /// <summary>항목 종류(일반 항목/섹션 헤더/구분선).</summary>
    Kind: TNavItemKind;
    /// <summary>선택·식별자. <see cref="TNavView.SelectedKey"/> 가 가리키는 값.</summary>
    Key: string;
    /// <summary>항목 라벨 텍스트.</summary>
    Caption: string;
    /// <summary>항목 아이콘 이름.</summary>
    IconName: string;
    /// <summary>카운트/상태 텍스트(예: 알림 개수). 빈 문자열이면 배지를 표시하지 않는다.</summary>
    Badge: string;
    /// <summary>단축키 글(예: <c>Ctrl+F2</c>). 메뉴처럼 줄 오른쪽에 흐리게 보인다 — 키를 거는 것은 아니다.</summary>
    Shortcut: string;
    /// <summary>항목 활성화 여부. False 면 클릭·선택이 비활성화된다.</summary>
    Enabled: Boolean;
    /// <summary>항목 표시 여부.</summary>
    Visible: Boolean;
    /// <summary>접힘 상태(기본 False=펼침). <see cref="Kind"/> 가 nikGroupHeader 이면 섹션 접힘을 뜻한다.</summary>
    Collapsed: Boolean;
    /// <summary>서브 항목 정의 목록(inline/flyout 1단). <see cref="TNavView.SetItems"/> 가 재귀
    ///   변환하여 <see cref="TNavItem.SubItems"/> 를 구성한다.</summary>
    SubItems: TArray<TNavItemDef>;
    /// <summary>사용자 정수 데이터(VCL 관례). <see cref="TNavView.DefToItem"/> 이 그대로
    ///   <see cref="TNavItem.Tag"/> 로 옮긴다.</summary>
    Tag: Integer;
    /// <summary>사용자 JSON 데이터(비소유 참조). <see cref="TNavView.DefToItem"/> 이
    ///   <see cref="TNavItem.UserData"/> 에 대입하면 그 setter 가 Clone 하므로, 여기 담긴
    ///   원본 객체의 소유·해제 책임은 호출측에 그대로 남는다.</summary>
    UserData: TJsonObject;
  end;

  TNavItems = class;

  /// <summary>
  ///   사이드 네비게이션 항목(또는 섹션 헤더/구분선) 하나. 소유는 컨트롤
  ///   (<see cref="TNavView.Items"/> / <see cref="TNavView.FooterItems"/>)이며, 트리 노드와
  ///   유사한 수명을 갖는다. <see cref="SubItems"/> 로 inline/flyout 1단 서브메뉴를 구성한다.
  /// </summary>
  TNavItem = class(TCollectionItem)
  private
    FBadge: string;
    FShortcut: string;
    FCaption: string;
    FCollapsed: Boolean;
    FEnabled: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FKey: string;
    FKind: TNavItemKind;
    FMenuId: string;
    FSubItems: TNavItems;
    FTag: Integer;
    FUserData: TJsonObject;
    FVisible: Boolean;
    procedure SetBadge(const AValue: string);
    procedure SetShortcut(const AValue: string);
    procedure SetCaption(const AValue: string);
    procedure SetCollapsed(AValue: Boolean);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetKey(const AValue: string);
    procedure SetKind(AValue: TNavItemKind);
    procedure SetSubItems(AValue: TNavItems);
    procedure SetUserData(const AValue: TJsonObject);
    procedure SetVisible(AValue: Boolean);
  protected
    function  GetDisplayName: string; override;
  public
    /// <summary>기본값(Enabled=True, Visible=True)으로 항목을 생성하고 서브 항목 목록을 초기화한다.</summary>
    constructor Create(ACollection: TCollection); override;
    /// <summary>서브 항목 목록(및 그 항목들)과 <see cref="UserData"/> 복제본을 해제한 뒤 인스턴스를
    ///   파괴한다.</summary>
    destructor Destroy; override;

    /// <summary>이 항목 아래에 서브 항목을 추가한다(inline/flyout 1단).</summary>
    /// <param name="AKey">서브 항목의 선택·식별자.</param>
    /// <param name="ACaption">서브 항목 라벨.</param>
    /// <param name="AIcon">서브 항목 아이콘 이름(선택, 기본 빈 문자열).</param>
    /// <returns>추가된 서브 항목.</returns>
    function AddSub(const AKey, ACaption: string; const AIcon: string = ''): TNavItem;

    /// <summary>사용자 JSON 데이터. <b>설정 시 Clone 되어 항목이 독립적으로 소유</b>하며, 항목이
    ///   해제될 때 함께 해제된다. 읽어온 참조를 외부에서 <c>Free</c> 하지 말 것 — 소유권은 항상
    ///   이 항목에 있다.</summary>
    /// <remarks>주의: JSON 객체는 <c>.dfm</c> 에 실을 수 없어 published 로 두지 않는다.</remarks>
    property UserData: TJsonObject read FUserData write SetUserData;
  published
    /// <summary>카운트/상태 텍스트(예: 알림 개수). 빈 문자열이면 배지를 표시하지 않는다.</summary>
    property Badge: string read FBadge write SetBadge;
    /// <summary>단축키 글(예: <c>Ctrl+F2</c>). 메뉴처럼 줄 오른쪽에 흐리게 보인다 — 키를 거는 것은 아니다(키는 명령이 쥔다).</summary>
    property Shortcut: string read FShortcut write SetShortcut;
    /// <summary>항목 라벨 텍스트.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>접힘 상태(기본 False=펼침). <see cref="Kind"/> 가 nikGroupHeader 이면 섹션 접힘,
    ///   서브 항목을 가진 nikItem 이면 서브 목록 열림/닫힘을 나타낸다.</summary>
    property Collapsed: Boolean read FCollapsed write SetCollapsed default False;
    /// <summary>항목 활성화 여부. False 면 클릭·선택이 비활성화된다.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>항목 아이콘 이름(SVG 레지스트리 키). <see cref="ImageIndex"/> 가 우선한다.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   <see cref="TNavView.Images"/> 의 아이콘 인덱스. -1(기본)이면 <see cref="IconName"/> 을 쓴다.
    /// </summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>선택·식별자. <see cref="TNavView.SelectedKey"/> 가 가리키는 값.</summary>
    property Key: string read FKey write SetKey;
    /// <summary>항목 종류(일반 항목/섹션 헤더/구분선).</summary>
    property Kind: TNavItemKind read FKind write SetKind default nikItem;
    /// <summary>
    ///   메뉴 정보 식별자. 비어 있지 않으면 이 항목이 눌릴 때 <c>TMenuManager.Instance.Click(MenuId, 이 항목)</c> 으로
    ///   <b>메뉴 정보</b>가 처리기로 넘어간다. 메뉴 JSON 의 <c>id</c> 와 같은 값이다(<see cref="Key"/> 는 선택 식별자로 따로 쓴다).
    /// </summary>
    property MenuId: string read FMenuId write FMenuId;
    /// <summary>서브 항목 목록(inline/flyout 1단). 컨트롤이 소유·해제한다.</summary>
    property SubItems: TNavItems read FSubItems write SetSubItems;
    /// <summary>사용자 정수 데이터(VCL 관례). 컨트롤은 이 값을 해석하지 않으며 호출측이 자유롭게 사용한다.</summary>
    property Tag: Integer read FTag write FTag default 0;
    /// <summary>항목 표시 여부.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>
  ///   <see cref="TNavItem"/> 의 컬렉션. 폼 디자이너에서 항목을 만들고 편집할 수 있습니다.
  /// </summary>
  TNavItems = class(TControlOwnedCollection)
  protected
    { 주의: 항목이 부르는 <c>Changed</c> 를 <b>실제 다시 그리기로 잇는다</b>.
      이 재정의가 없어서 항목 값을 코드로 바꿔도 <b>화면은 그대로</b>였다 —
      <c>TCollection.Update</c> 기본 구현이 비어 있기 때문이다. }
    procedure Update(AItem: TCollectionItem); override;
  public
    { 주의: TCollection 의 기본 열거자는 TCollectionItem 을 준다 — for-in 을 쓰려면
      타입이 실린 열거자가 필요하다. }
    type
      TEnumerator = record
      private
        FCollection: TNavItems;
        FIndex: Integer;
        function  GetCurrent: TNavItem;
      public
        function  MoveNext: Boolean;
        /// <summary>현재 항목.</summary>
        property Current: TNavItem read GetCurrent;
      end;
  private
    function  GetItem(AIndex: Integer): TNavItem;
    procedure SetItem(AIndex: Integer; AValue: TNavItem);
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>빈 항목을 추가합니다.</summary>
    function  Add: TNavItem;
    /// <summary>for-in 순회를 지원합니다.</summary>
    function  GetEnumerator: TEnumerator;
    /// <summary>인덱스로 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TNavItem read GetItem write SetItem; default;
  end;

  /// <summary>항목 관련 이벤트(선택·클릭·그룹/서브 토글)의 공통 시그니처.</summary>
  /// <param name="ASender">이벤트를 발생시킨 컨트롤(TNavView).</param>
  /// <param name="AItem">이벤트 대상 항목.</param>
  TNavItemEvent = procedure(ASender: TObject; AItem: TNavItem) of object;

  /// <summary>
  ///   평면화된 화면 표시 행 하나(항목 참조 + 계산된 위치/높이). <see cref="TNavView.Rebuild"/>
  ///   가 생성해 <see cref="TNavView.Paint"/> 가 그대로 순회한다.
  /// </summary>
  TNavVisualRow = record
    /// <summary>이 행이 표시하는 항목(그룹 헤더·구분선·일반 항목 모두 가능). 소유는 컨트롤(Items/FooterItems).</summary>
    Item: TNavItem;
    /// <summary>콘텐츠 좌표계에서 행 상단 Y(스크롤 오프셋 미반영, 현재 PPI 기준 device px).</summary>
    Y: Integer;
    /// <summary>행 높이(현재 PPI 기준 device px). 항목/그룹 헤더/구분선마다 다르다.</summary>
    H: Integer;
    /// <summary>들여쓰기 깊이(0=최상위, 1=서브 항목). 애니(<see cref="TNavView.ComputeAnimBlock"/>)와
    ///   UIA(ParentId)가 이 값에 의존하므로 렌더 들여쓰기 조정 목적으로 바꾸지 않는다 — 렌더 들여쓰기는
    ///   <see cref="Indent"/> 를 사용한다.</summary>
    Depth: Integer;
    /// <summary>렌더 전용 들여쓰기 레벨. 그룹 헤더=0, 섹션(그룹 헤더 다음~다음 그룹 헤더 전) 안의
    ///   최상위 항목/구분선=1(그 서브 항목=2), 섹션 밖 최상위 항목=<see cref="Depth"/> 그대로(그
    ///   서브 항목=1). <see cref="TNavView.PaintItemRow"/> 가 아이콘·텍스트·토글 X 좌표 계산에
    ///   <see cref="Depth"/> 대신 이 값을 사용한다.</summary>
    Indent: Integer;
  end;

  /// <summary>
  ///   내비게이션 헤더(햄버거 버튼 + 인라인 검색창)의 스타일을 묶는 그룹 프로퍼티
  ///   (TProperty 파생). TContentPanel 의 Title/Footer/Description 과 같은 패턴으로,
  ///   Object Inspector 에서 Header.BgColor / Header.Height / ... 로 그룹핑된다.
  /// </summary>
  TNavHeader = class(TProperty)
  strict private
    FBgColor: TColor;
    FDividerColor: TColor;
    FHeight: Integer;
    FIconColor: TColor;
    FIconName: string;
    FShape: TNavHeaderShape;
    FShowDivider: Boolean;
    FShowHamburger: Boolean;

    procedure SetBgColor(const AValue: TColor);
    procedure SetDividerColor(const AValue: TColor);
    procedure SetHeight(const AValue: Integer);
    procedure SetIconColor(const AValue: TColor);
    procedure SetIconName(const AValue: string);
    procedure SetShape(const AValue: TNavHeaderShape);
    procedure SetShowDivider(const AValue: Boolean);
    procedure SetShowHamburger(const AValue: Boolean);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>헤더 배경색. clNone 이면 Theme('nav.bg') 폴백.</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;
    /// <summary>헤더 하단 구분선 색. clNone 이면 Theme('border.subtle') 폴백.</summary>
    property DividerColor: TColor read FDividerColor write SetDividerColor default clNone;
    /// <summary>헤더 높이(96DPI 논리값). 0 이면 기본값(NAV_HEADER_HEIGHT) 사용. 기본 0.</summary>
    property Height: Integer read FHeight write SetHeight default 0;
    /// <summary>햄버거 아이콘 색. clNone 이면 Theme('nav.item.fg') 폴백.</summary>
    property IconColor: TColor read FIconColor write SetIconColor default clNone;
    /// <summary>햄버거 버튼에 사용할 SVG 아이콘 이름. 빈 문자열이면 'menu'.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>헤더 배경 모서리 모양. nhsRoundTop 이면 상단 좌우를 Border.CornerRadius 로
    ///   둥글게 채운다(리뷰 215: 헤더는 기본으로 좌우 모서리가 둥근 스타일). 기본 nhsRoundTop.</summary>
    property Shape: TNavHeaderShape read FShape write SetShape default nhsRoundTop;
    /// <summary>헤더 하단 구분선 표시 여부. 기본 True.</summary>
    property ShowDivider: Boolean read FShowDivider write SetShowDivider default True;
    /// <summary>좌측 햄버거(Compact 토글) 버튼 표시 여부. 기본 True.</summary>
    property ShowHamburger: Boolean read FShowHamburger write SetShowHamburger default True;
  end;

  /// <summary>
  ///   사이드 네비게이션 컨트롤. TScrollControl 을 상속해 스크롤·테마·D2D 캔버스·UIA 뼈대를
  ///   그대로 획득한다. TTreeView 의 "노드 선택"과 달리 "현재 위치"(SelectedKey) 를 유지하는
  ///   네비게이션 시맨틱을 갖는다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TNavView = class(TScrollControl, IAccessibleControl, IViewTarget)
  private
    FActiveFlyoutPopup: TObject;  // 현재 열린 서브 flyout 팝업(TPopupControl). nil=닫힘. TObject 로
                                   // 보관하는 이유는 Vcl.PopupControl 이 implementation uses 에만 있기
                                   // 때문(interface 최소화) — 사용 시점에 캐스팅한다.
    FAnimateCollapse: Boolean;      // 그룹/서브 토글 시 reveal 애니메이션 사용 여부(기본 True)
    FImagesLink: TImageListLink;  // Images 프로퍼티의 수명·통지 관리(다른 SC 컨트롤과 동일 패턴)
    FAnimBlockH: Integer;           // 애니 대상 자식 블록의 전체 높이(콘텐츠 좌표, device px)
    FAnimBlockTop: Integer;         // 애니 대상 자식 블록의 시작 Y(콘텐츠 좌표, device px)
    FAnimExpandedContentH: Integer; // 애니 시작 시점의 "확장" 콘텐츠 전체 높이(콘텐츠 높이 트윈 기준값)
    FAnimExpanding: Boolean;        // True=펼침(progress 0→1), False=접힘(progress 1→0)
    FAnimIsGroupHeader: Boolean;    // 애니 대상이 그룹 헤더인지(True 면 OnDone 에서 DoGroupToggle 발생)
    FAnimItem: TNavItem;          // 현재 애니메이션 중인 항목(비소유 참조). nil=애니 없음
    FAnimProgress: Single;          // 자식 블록 reveal 진행률(0=완전 접힘, 1=완전 펼침)
    FCompactWidth: Integer;
    FIndent: Integer;
    FItemInset: Integer;
    FItemRadius: Integer;
    FContextMenu: TPopupMenu;  // 우클릭 컨텍스트 메뉴(지연 생성, Owner=Self 로 자동 해제)
    FDisplayMode: TNavDisplayMode;
    FFlyoutAliveFlag: PBoolean;   // ShowSubFlyout 모달 루프 중 본체 파괴 감지용 스택 생존 플래그(nil=루프 밖)
    FFooterHeight: Integer;       // 하단 고정 Footer 스트립 전체 높이(device px, FVisualFooter 행 높이 합). Rebuild 가 계산
    FFooterHoverIndex: Integer;   // FVisualFooter 상의 현재 호버 행 인덱스(-1=없음). 본문 FHoverIndex 와 별개
    FFooterItems: TNavItems;
    FHeader: TNavHeader;        // 헤더 스타일 그룹 프로퍼티(배경/구분선/아이콘/모서리/높이)
    FHeaderHeight: Integer;
    FHoverIndex: Integer;
    FItems: TNavItems;
    FMaxWidth: Integer;
    FMinWidth: Integer;
    FResizable: Boolean;
    FResizeStartWidth: Integer;
    FResizeStartX: Integer;
    FResizing: Boolean;
    FSavedWidth: Integer;
    FScrollAnim: TAnimHandle;
    FScrollFrom: Integer;
    FScrollTo: Integer;
    FScrollHoldTimerId: NativeUInt;
    FSearchBox: TSearchBox;      // 헤더 인라인 검색 자식 컨트롤(핸들 생성 후 DoAfterCreateWnd 가 생성)
    FSearchMinChars: Integer;
    FSearchText: string;
    FSelectedKey: string;
    FShowAccentBar: Boolean;
    FShowHeader: Boolean;
    FShowScrollDownArrow: Boolean;
    FShowScrollUpArrow: Boolean;
    FShowSearch: Boolean;
    FVisual: TList<TNavVisualRow>;
    FKeyIndex: Integer;   // 키보드 포커스가 있는 FVisual 행(-1 = 없음)
    FVisualFooter: TList<TNavVisualRow>;  // 하단 고정 Footer 스트립 표시 행(스크롤 콘텐츠와 분리). Y 는 스트립 로컬 좌표(스트립 상단=0)

    FOnDisplayModeChange: TNotifyEvent;
    FOnGroupToggle: TNavItemEvent;
    FOnItemClick: TNavItemEvent;
    FOnItemSelected: TNavItemEvent;
    FOnWidthChanged: TNotifyEvent;

    /// <summary>reveal 애니메이션을 실제로 재생할 수 있는 상태인지 — <see cref="AnimateCollapse"/>=True
    ///   이고 핸들이 할당됐고 DFM 스트리밍(csLoading) 중이 아니어야 한다. False 면 즉시(현행) 전환한다.</summary>
    function  CanAnimateCollapse: Boolean;
    procedure CMCancelMode(var AMsg: TMessage); message CM_CANCELMODE;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>활성 검색 필터(<see cref="FSearchText"/>)를 해제한다 — 검색 UI 가 더 이상 표시되지
    ///   않는 상태로 전환될 때(<see cref="SetDisplayMode"/> 의 Compact 진입, <see cref="SetShowSearch"/>
    ///   가 False 로, <see cref="SetShowHeader"/> 가 False 로 바뀔 때) 공통으로 호출해 필터가 걸린 채
    ///   해제 수단(검색창)만 사라지는 상태를 막는다. <see cref="FSearchText"/> 가 이미 빈 문자열이면
    ///   불필요한 <see cref="Rebuild"/> 를 피하기 위해 아무 동작도 하지 않는다.</summary>
    procedure ClearSearchFilter;
    /// <summary>토글 대상 항목(<see cref="FVisual"/>[AIndex])의 블록 높이와 시작 Y 를 계산한다.
    ///   Kind 로 분기한다 — nikGroupHeader 는 그 섹션에 속한 행들(다음 nikGroupHeader 또는 리스트
    ///   끝 전까지 — Footer 는 더 이상 <see cref="FVisual"/> 에 섞이지 않으므로 별도 경계 처리가
    ///   필요 없다), 그 외(서브 보유 nikItem)는 더 깊은 Depth 자식 행들의 연속 구간. 헤더와 그
    ///   섹션 항목이 모두 Depth 0 이라 Depth 비교만으로는 그룹 헤더 블록을 구분할 수 없다.
    ///   <see cref="FVisual"/> 이 이미 자식을 포함한(확장) 상태일 때 호출해야 한다.</summary>
    /// <param name="AIndex"><see cref="FVisual"/> 상의 토글 대상 항목 행 인덱스.</param>
    /// <param name="ABlockTop">블록 시작 Y(콘텐츠 좌표, device px).</param>
    /// <param name="ABlockH">블록 전체 높이(device px). 대상 행이 없으면(모두 비표시 등) 0.</param>
    procedure ComputeAnimBlock(AIndex: Integer; out ABlockTop, ABlockH: Integer);
    /// <summary><see cref="TNavItemDef"/> 하나(및 <see cref="TNavItemDef.SubItems"/> 를 재귀
    ///   변환한 서브 항목들)를 새 <see cref="TNavItem"/> 인스턴스로 만든다. 소유권은 호출자로
    ///   넘어간다(반환된 인스턴스를 목록에 Add 하지 않으면 호출자가 직접 해제해야 한다).</summary>
    /// <param name="ADef">변환할 항목 정의.</param>
    /// <returns>변환된 항목(서브 항목까지 채워진 상태). Kind/Key/Caption/IconName/Badge/Enabled/
    ///   Visible/Collapsed 를 모두 이관한다.</returns>
    function  DefToItem(const ADef: TNavItemDef; ATarget: TNavItems): TNavItem;
    procedure SetFooterItemsColl(AValue: TNavItems);
    function  IsItemsStored: Boolean;
    function  IsFooterItemsStored: Boolean;
    procedure SetItemsColl(AValue: TNavItems);
    /// <summary>헤더 인라인 검색 자식(<see cref="FSearchBox"/>)의 <c>OnSearchKeyDown</c> 콜백 —
    ///   Enter 키에서 필터가 활성 중이면 첫 번째 매칭 리프 항목을 선택 처리한다(기존 pseudo-input
    ///   KeyDown 의 VK_RETURN 동작과 동일한 사용자 경험을 유지하기 위한 배선).</summary>
    /// <param name="ASender">이벤트를 발생시킨 <see cref="FSearchBox"/>.</param>
    /// <param name="AKey">가상 키 코드(Enter 처리 후 0으로 지운다).</param>
    /// <param name="AShift">함께 눌린 shift 상태(사용하지 않음).</param>
    procedure DoSearchBoxKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    /// <summary>헤더 인라인 검색 자식(<see cref="FSearchBox"/>)의 <c>OnTextChanged</c> 콜백 —
    ///   <see cref="FSearchText"/> 캐시를 갱신하고 <see cref="Rebuild"/> 로 필터를 다시 적용한다.</summary>
    /// <param name="AText">사용자가 입력해 디바운스된 검색 텍스트.</param>
    procedure DoSearchTextChanged(const AText: string);
    ///   없을 수 있어 첫 토글(<see cref="CanAnimateCollapse"/> 확인 이후) 시점에 지연 생성한다.</summary>
    /// <summary>Key 로 <see cref="FItems"/> 트리(각 항목의 <see cref="TNavItem.SubItems"/> 까지
    ///   재귀적으로)를 순회해 일치하는 항목을 찾는다. 컨텍스트 메뉴가 현재 선택 노드
    ///   (<see cref="FSelectedKey"/>)를 항목으로 역매핑할 때 사용한다.</summary>
    /// <param name="AList">순회할 항목 목록(최초 호출은 <see cref="FItems"/>, 재귀 호출은 그 SubItems).</param>
    /// <param name="AKey">찾을 Key.</param>
    /// <returns>일치하는 항목. <paramref name="AKey"/> 가 빈 문자열이거나 찾지 못하면 nil.</returns>
    function  FindItemByKey(AList: TNavItems; const AKey: string): TNavItem;
    /// <summary>UIA 요소 Id(<see cref="UIAElements"/> 가 부여한 값)를 항목으로 역매핑한다. Id 공간은
    ///   0..<see cref="FVisual"/>.Count-1 이 본문, 그 다음이 <see cref="FVisualFooter"/> 순서다
    ///   (Footer 가 <see cref="FVisual"/> 에서 분리된 뒤에도 UIA Id 연속성을 유지하기 위함).</summary>
    /// <param name="AId">UIA 요소 Id.</param>
    /// <returns>해당 Id 의 항목. 범위를 벗어나면 nil.</returns>
    function  ItemForUIAId(const AId: Integer): TNavItem;
    /// <summary><see cref="LoadFromJSON"/> 이 파싱한 JSON 배열(각 원소는 항목 객체)을 재귀적으로
    ///   <see cref="TNavItem"/> 목록으로 변환해 <paramref name="ATarget"/> 에 추가한다. 각 원소의
    ///   <c>items</c> 배열이 있으면 재귀 호출로 <see cref="TNavItem.SubItems"/> 까지 채운다.</summary>
    /// <param name="AArr">변환할 JSON 배열(각 원소는 <c>TJsonObject</c>).</param>
    /// <param name="ATarget">변환된 항목을 추가할 대상 목록(<see cref="FItems"/>/
    ///   <see cref="FFooterItems"/> 또는 재귀 호출 시 부모 항목의 <see cref="TNavItem.SubItems"/>).</param>
    procedure JsonToItems(AArr: TJsonArray; ATarget: TNavItems);
    /// <summary>화살표 호버 연속 스크롤 타이머가 활성 중이면 정지하고 타이머 ID 를 0 으로 되돌린다.</summary>
    procedure KillScrollHoldTimer;
    /// <summary>헤더 인라인 검색 자식(<see cref="FSearchBox"/>)의 표시 여부·위치를 현재 헤더 상태
    ///   (<see cref="ShowSearch"/>/<see cref="ShowHeader"/>/<see cref="DisplayMode"/>)에 맞춰 갱신한다.
    ///   헤더 레이아웃에 영향을 주는 모든 경로(Resize/ChangeScale/SetShowSearch/DisplayMode 변경 등)
    ///   끝에서 호출해야 한다. <see cref="FSearchBox"/> 가 아직 생성되지 않았으면(핸들 이전) 아무 동작도
    ///   하지 않는다.</summary>
    procedure LayoutSearchBox;
    /// <summary><see cref="LoadFromJSON"/> 오버로드들이 공유하는 공통 로직 — 이미 파싱된 최상위 JSON
    ///   객체를 읽어 상단 목록(<see cref="FItems"/>)과 하단 목록(<see cref="FFooterItems"/>)을 통째로
    ///   교체한다. <paramref name="ADoc"/> 의 수명은 관리하지 않는다(호출자 소유 — 이 메서드는 Free
    ///   하지 않는다). 파싱은 임시 목록에서 이루어지며, 성공한 경우에만 기존 목록을 원자적으로
    ///   교체하고 <see cref="Rebuild"/> 를 호출한다 — 파싱 도중 예외가 발생하면 기존 목록은 그대로
    ///   유지된다(부분 갱신 없음).</summary>
    /// <param name="ADoc">이미 파싱된 최상위 JSON 객체. nil 이면 아무 동작도 하지 않는다.</param>
    procedure LoadFromJsonObject(const ADoc: TJsonObject);
    /// <summary><paramref name="AList"/>(및 각 항목의 <see cref="TNavItem.SubItems"/>)를 재귀적으로
    ///   순회하며 그룹 헤더와 SubItems 를 가진 항목의 <see cref="TNavItem.Collapsed"/> 를
    ///   <paramref name="ACollapsed"/> 로 일괄 설정한다. <see cref="ExpandAll"/>/<see cref="CollapseAll"/>
    ///   이 공유하는 내부 헬퍼 — Rebuild 는 호출자가 한 번만 수행한다(재귀 도중 반복 호출 방지).</summary>
    /// <param name="AList">순회할 항목 목록.</param>
    /// <param name="ACollapsed">설정할 접힘 상태.</param>
    procedure SetAllCollapsed(AList: TNavItems; ACollapsed: Boolean);
    procedure SetAnimateCollapse(const AValue: Boolean);
    procedure SetCompactWidth(const AValue: Integer);
    procedure SetIndent(const AValue: Integer);
    procedure SetItemInset(const AValue: Integer);
    procedure SetItemRadius(const AValue: Integer);
    function  ItemFrame(AY, AHeight: Integer): TRect;
    procedure SetDisplayMode(const AValue: TNavDisplayMode);
    procedure SetMaxWidth(const AValue: Integer);
    procedure SetMinWidth(const AValue: Integer);
    procedure SetResizable(const AValue: Boolean);
    procedure SetSearchText(const AValue: string);
    procedure SetSelectedKey(const AValue: string);
    procedure SetShowAccentBar(const AValue: Boolean);
    /// <summary>Header 그룹 프로퍼티 변경 콜백 — 색 변경은 재도색, 높이 변경은 레이아웃까지 갱신.</summary>
    procedure HeaderChanged(ASender: TObject);
    procedure SetHeader(const AValue: TNavHeader);
    procedure SetShowHeader(const AValue: Boolean);
    procedure SetShowSearch(const AValue: Boolean);
    /// <summary>우클릭 컨텍스트 메뉴(<see cref="TPopupMenu"/> 재사용, <see cref="FContextMenu"/> 로
    ///   보유·재구성)를 현재 선택 노드(<see cref="FSelectedKey"/>) 기준으로 구성해 화면 좌표
    ///   (<paramref name="AX"/>, <paramref name="AY"/> 는 클라이언트 좌표 — 내부에서
    ///   <c>ClientToScreen</c> 으로 변환)에 띄운다. 선택 노드가 접기 가능(그룹 헤더이거나 SubItems
    ///   를 가진 항목)하면 그 상태에 맞는 "접기"/"펼치기" 항목(<see cref="ToggleItemCollapse"/> 로
    ///   토글) + 구분선을 먼저 넣고, 항상 "모두 접기"/"모두 펼치기"(<see cref="CollapseAll"/>/
    ///   <see cref="ExpandAll"/>) 를 추가한다.</summary>
    /// <param name="AX">우클릭 클라이언트 X 좌표.</param>
    /// <param name="AY">우클릭 클라이언트 Y 좌표.</param>
    procedure ShowContextMenu(AX, AY: Integer);
    /// <summary><see cref="ToggleItemCollapse"/> 가 준비한 자식 블록(<see cref="FAnimBlockTop"/>/
    ///   <see cref="FAnimBlockH"/>)을 대상으로 reveal 애니메이션을 시작한다. 자식 블록 높이가 0이면
    ///   (모두 비표시 등) 애니메이션 없이 즉시 확정한다. 진행 중이던 애니가 있으면 먼저 안전하게
    ///   정지(콜백 없음)한 뒤 새로 시작한다(점프는 감수).</summary>
    /// <param name="AItem">애니메이션 대상 항목.</param>
    /// <param name="AIndex"><see cref="FVisual"/> 상의 <paramref name="AItem"/> 행 인덱스.</param>
    /// <param name="AExpanding">True=펼침(progress 0→1), False=접힘(progress 1→0).</param>
    /// <param name="AIsGroupHeader">True 면 접힘 완료 시 <see cref="DoGroupToggle"/> 를 발생시킨다.</param>
    procedure StartCollapseAnim(AItem: TNavItem; AIndex: Integer; AExpanding, AIsGroupHeader: Boolean);
    /// <summary>스크롤 화살표 클릭으로 시작하는 스무스 스크롤 애니메이션을 목표 위치로 시작한다.
    ///   진행 중이던 호버 연속 스크롤 타이머는 정지시킨다.</summary>
    /// <param name="ATargetTop">목표 <see cref="TScrollControl.ScrollTop"/>(범위를 벗어나면 클램프).</param>
    procedure StartScrollAnim(ATargetTop: Integer);
    /// <summary>화살표 호버 연속 스크롤 타이머를 시작한다(이미 같은 방향으로 동작 중이면 무시).</summary>
    /// <param name="ATimerId">방향을 나타내는 타이머 ID(<c>NAV_TIMER_HOLD_UP</c>/<c>NAV_TIMER_HOLD_DOWN</c>).</param>
    procedure StartScrollHold(ATimerId: NativeUInt);
    /// <summary>그룹헤더/서브 보유 항목의 접힘 상태를 토글한다. <see cref="CanAnimateCollapse"/> 이면
    ///   자식 블록 reveal 애니메이션(<see cref="StartCollapseAnim"/>)으로, 아니면 즉시 Rebuild 로
    ///   전환한다. 펼침은 <see cref="TNavItem.Collapsed"/> 를 즉시 False 로 반영(+그룹헤더면
    ///   <see cref="DoGroupToggle"/> 즉시 발생), 접힘은 애니 완료(OnDone) 시점에 True 로 확정한다.</summary>
    /// <param name="AItem">토글할 항목(그룹 헤더 또는 서브 보유 nikItem).</param>
    /// <param name="AIndex"><see cref="FVisual"/> 상의 <paramref name="AItem"/> 행 인덱스(호출 시점
    ///   기준 — 토글 전 항목보다 앞선 행은 바뀌지 않으므로 펼침 Rebuild 이후에도 유효하다).</param>
    /// <param name="AIsGroupHeader">True 면 접힘 확정 시 <see cref="DoGroupToggle"/> 를 발생시킨다
    ///   (서브 보유 nikItem 의 서브 목록 토글은 이 디스패처를 호출하지 않는다).</param>
    procedure ToggleItemCollapse(AItem: TNavItem; AIndex: Integer; AIsGroupHeader: Boolean);
    /// <summary>애니 진행 중(<see cref="FAnimItem"/>&lt;&gt;nil) 콘텐츠 전체 높이를 현재
    ///   <see cref="FAnimProgress"/> 로 트윈해 <see cref="TScrollControl.SetContentSize"/> 에
    ///   반영한다 — 스크롤바/화살표가 자식 블록이 드러나는 만큼만 늘어나도록 맞춘다.</summary>
    procedure UpdateAnimContentSize;
    /// <summary>항목 아이콘을 그린다 — ImageIndex(Images) 가 있으면 그것을, 없으면 IconName 을 쓴다.</summary>
    procedure DrawItemIcon(AItem: TNavItem; AD2D: TD2DCanvas;
      AX, AY, ASize: Integer; AColor: TColor);
    function  GetImages: TImageList;
    procedure SetImages(AValue: TImageList);
    procedure WMCaptureChanged(var AMsg: TMessage); message WM_CAPTURECHANGED;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    /// <summary>키보드 포커스를 <c>ADelta</c> 방향의 <b>고를 수 있는</b> 행으로 옮긴다.</summary>
    /// <param name="ADelta">+1 다음, -1 이전, 0 이면 지금 자리를 다시 잡는다.</param>
    { ADelta 0: 자리만 잡고 고르지 않는다(포커스를 받을 때) }
    procedure MoveKeyIndex(ADelta: Integer);
    /// <summary>그 행이 키보드로 고를 수 있는 행인가(구분선·비활성 제외).</summary>
    /// <param name="AIndex"><c>FVisual</c> 행 인덱스.</param>
    /// <returns>고를 수 있으면 True.</returns>
    function  KeyRowSelectable(AIndex: Integer): Boolean;
    /// <summary>누를 것이 없는 선인가: 구분선, 그리고 Compact 의 그룹 헤더(이름도 화살표도 없이 선만 그린다).</summary>
    /// <param name="AItem">볼 항목.</param>
    /// <returns>마우스·키보드·UIA 의 대상이 아니면 True.</returns>
    function  IsRule(AItem: TNavItem): Boolean;
    procedure WMSetCursor(var AMsg: TWMSetCursor); message WM_SETCURSOR;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
  protected
    /// <summary>디자인 중 그 점의 항목.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>
    ///   키보드로 항목 사이를 옮기고 펼치고 고릅니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>키보드로 닿을 수 있어야 한다</b> — 접근성 트리(UIA)에 항목이 나오는 이상
    ///   조작할 방법도 있어야 한다. 내비게이션은 앱의 <b>주 이동 수단</b>이라 여기서
    ///   막히면 키보드만 쓰는 사용자는 화면을 옮겨 다닐 수 없다.
    ///   <para>규칙은 트리 관례를 따른다 — ↑/↓ 로 보이는 항목 사이를 옮기고,
    ///   →/← 로 펼치고 접으며, Enter/Space 로 고른다.</para>
    /// </remarks>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;

    /// <summary>단일 리스트(Items 또는 FooterItems)를 순회하며 <paramref name="ATarget"/> 에 표시
    ///   행을 덧붙인다. 접힌 섹션(<see cref="TNavItem.Collapsed"/>=True 인 nikGroupHeader) 아래
    ///   항목은 제외하고, 열린(비접힘) 항목의 서브 항목은 깊이 1로 이어 붙인다. Footer(<paramref
    ///   name="AApplyFilter"/>=False 로 호출)는 검색 필터·reveal 애니와 무관하게 항상 전체가
    ///   표시돼야 하므로, 이 경우 <see cref="FSearchText"/>/<see cref="IsFilterActive"/> 를 무시한다
    ///   (Collapsed 에 의한 섹션 접힘만 그대로 반영— Footer 는 실무상 그룹 헤더를 두지 않지만
    ///   두더라도 동작이 일관되도록).</summary>
    /// <param name="AList">순회할 항목 목록(Items 또는 FooterItems).</param>
    /// <param name="AY">누적 Y 오프셋(호출 전 값에서 이어서 쌓고, 추가한 행 높이만큼 증가시켜 돌려준다).</param>
    /// <param name="ATarget">행을 추가할 대상 목록 — 본문은 <see cref="FVisual"/>, Footer 는
    ///   <see cref="FVisualFooter"/>.</param>
    /// <param name="AApplyFilter">True 면 <see cref="IsFilterActive"/> 인 경우 검색 필터를 적용한다.
    ///   Footer 호출은 항상 False.</param>
    procedure AppendVisualList(AList: TNavItems; var AY: Integer; ATarget: TList<TNavVisualRow>; AApplyFilter: Boolean); virtual;
    /// <summary>항목 하나를 표시 행으로 만들어 <paramref name="ATarget"/> 에 추가하고
    ///   <paramref name="AY"/> 를 행 높이만큼 전진시킨다.</summary>
    /// <param name="AItem">표시 행으로 만들 항목.</param>
    /// <param name="ADepth">들여쓰기 깊이(0=최상위, 1=서브 항목). 애니/UIA 계약 — <see cref="TNavVisualRow.Depth"/> 참조.</param>
    /// <param name="AIndent">렌더 전용 들여쓰기 레벨. <see cref="TNavVisualRow.Indent"/> 참조.</param>
    /// <param name="AY">누적 Y 오프셋(참조로 전달, 행 높이만큼 증가).</param>
    /// <param name="ATarget">행을 추가할 대상 목록 — 본문은 <see cref="FVisual"/>, Footer 는
    ///   <see cref="FVisualFooter"/>.</param>
    procedure AppendVisualRow(AItem: TNavItem; ADepth, AIndent: Integer; var AY: Integer; ATarget: TList<TNavVisualRow>); virtual;
    /// <summary>DPI 배율 변경 시 자체 px 메트릭(헤더 높이·저장 폭)을 새 배율로 재계산한다.</summary>
    /// <param name="M">새 배율 분자.</param>
    /// <param name="D">새 배율 분모.</param>
    /// <param name="isDpiChange">실제 DPI 변경(모니터 이동 등)에 의한 호출인지.</param>
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>핸들 생성 직후 호출된다(윈도우 핸들이 필요한 자식 컨트롤 생성 시점). 헤더 인라인
    ///   검색 자식(<see cref="FSearchBox"/>)을 여기서 생성한다 — <c>Parent</c> 를 <c>Create</c> 직후
    ///   가장 먼저 지정하고, 텍스트 변경·키 입력 콜백을 배선한 뒤 <see cref="LayoutSearchBox"/> 로
    ///   초기 표시/위치를 맞춘다.</summary>
    procedure DoAfterCreateWnd; override;
    /// <summary><see cref="DisplayMode"/> 가 변경됐을 때 호출된다. 기본 구현은
    ///   <see cref="OnDisplayModeChange"/> 이벤트를 발생시킨다.</summary>
    procedure DoDisplayModeChange; virtual;
    /// <summary>그룹 헤더의 접힘 상태가 사용자 클릭으로 토글됐을 때 호출된다. 기본 구현은
    ///   <see cref="OnGroupToggle"/> 이벤트를 발생시킨다. 서브 보유 nikItem 의 서브 목록 토글은
    ///   이 디스패처를 호출하지 않는다.</summary>
    /// <param name="AItem">토글된 그룹 헤더 항목.</param>
    procedure DoGroupToggle(AItem: TNavItem); virtual;
    /// <summary>리프 항목(서브 없는 nikItem)이 클릭됐을 때 호출된다. 기본 구현은
    ///   <see cref="OnItemClick"/> 이벤트를 발생시킨다.</summary>
    /// <param name="AItem">클릭된 리프 항목.</param>
    procedure DoItemClick(AItem: TNavItem); virtual;
    /// <summary>리프 항목이 클릭으로 선택 처리될 때(이미 선택된 항목을 다시 클릭해도) 호출된다.
    ///   기본 구현은 <see cref="OnItemSelected"/> 이벤트를 발생시킨다.</summary>
    /// <param name="AItem">선택 처리된 리프 항목.</param>
    procedure DoItemSelected(AItem: TNavItem); virtual;
    /// <summary>우측 리사이즈 그립 드래그가 끝나(<see cref="MouseUp"/>) 폭이 확정됐을 때 호출된다.
    ///   기본 구현은 <see cref="OnWidthChanged"/> 이벤트를 발생시킨다.</summary>
    procedure DoWidthChanged; virtual;
    /// <summary>헤더 표시 여부를 반영한 실제 헤더 높이(device px). <see cref="ShowHeader"/>=False 면 0.</summary>
    /// <returns>헤더 높이(device px). 헤더 숨김이면 0.</returns>
    function  EffectiveHeaderHeight: Integer; virtual;
    /// <summary>Compact 서브 flyout 팝업(<see cref="TNavFlyoutContent"/>)에서 서브 항목이 클릭됐을
    ///   때 호출된다. <see cref="SelectLeafItem"/> 로 선택 처리한 뒤 호스트 팝업을 닫는다.</summary>
    /// <param name="ASender">클릭을 보고한 flyout 콘텐츠(TNavFlyoutContent).</param>
    /// <param name="AItem">클릭된 서브 항목.</param>
    procedure FlyoutItemPick(ASender: TObject; AItem: TNavItem);
    /// <summary><see cref="FooterStripRect"/> 좌표계 Y 좌표에 해당하는 <see cref="FVisualFooter"/>
    ///   행 인덱스. 헤더의 <see cref="RowIndexAtY"/> 와 대칭이지만 스크롤 오프셋을 더하지 않는다
    ///   (Footer 는 항상 고정 표시라 스크롤과 무관).</summary>
    /// <param name="AY">클라이언트 Y 좌표.</param>
    /// <returns>해당 좌표의 <see cref="FVisualFooter"/> 인덱스. 스트립 밖이거나 행이 없으면 -1.</returns>
    function  FooterRowIndexAtY(AY: Integer): Integer; virtual;
    /// <summary>하단 고정 Footer 스트립 영역(클라이언트 좌표). <see cref="ScrollViewportRect"/> 의
    ///   아래쪽을 이 높이만큼 줄여 스크롤 콘텐츠와 겹치지 않게 한다(헤더가 위를 고정하는 것과
    ///   대칭). Footer 항목이 없으면(<see cref="FFooterHeight"/>=0) 높이 0인 빈 영역.</summary>
    /// <returns>Footer 스트립 영역(클라이언트 좌표).</returns>
    function  FooterStripRect: TRect; virtual;
    /// <summary>헤더 좌측 햄버거 버튼의 히트테스트 영역(클라이언트 좌표, 정사각). 헤더 숨김이면 빈 사각형.</summary>
    /// <returns>햄버거 버튼 영역(클라이언트 좌표).</returns>
    function  HeaderHamburgerRect: TRect; virtual;
    /// <summary>헤더 인라인 검색 자식(<see cref="FSearchBox"/>)을 배치할 영역(클라이언트 좌표).
    ///   <see cref="LayoutSearchBox"/> 가 <c>SetBounds</c> 좌표 계산에 재사용한다. 검색 비표시
    ///   (<see cref="ShowSearch"/>=False)·헤더 숨김·Compact 모드에서는 빈 사각형을 반환한다.</summary>
    /// <returns>검색창 영역(클라이언트 좌표). 비활성 조건이면 빈 사각형(모든 변 0).</returns>
    function  HeaderSearchBoxRect: TRect; virtual;
    /// <summary>인라인 검색 필터가 현재 표시 목록에 적용 중인지 — <c>Length(Trim(SearchText)) >=
    ///   SearchMinChars</c> 인지 여부.</summary>
    /// <returns>필터 적용 중이면 True.</returns>
    function  IsFilterActive: Boolean; virtual;
    /// <summary>chevron/toggle 렌더가 사용할 "시각적" 펼침 상태 — <paramref name="AItem"/> 이 현재
    ///   접기/펼치기 reveal 애니메이션 대상(<see cref="FAnimItem"/>)이면 콘텐츠 reveal 과 같은 방향
    ///   (<see cref="FAnimExpanding"/>)을 즉시 반영하고, 아니면 <see cref="TNavItem.Collapsed"/>
    ///   를 그대로 반영한다. <see cref="TNavItem.Collapsed"/> 자체는 접힘 애니 동안 애니 완료
    ///   (OnDone)까지 False 로 유지되므로(<see cref="FVisual"/> reveal 계산용) 이 값을 그대로 쓰면
    ///   접힘을 시작해도 chevron 이 애니 끝까지 펼침 방향을 가리키는 문제(콘텐츠와 인디케이터가
    ///   병렬이 아니라 순차로 보임)가 생긴다 — 렌더 전용으로 이 함수를 거쳐야 한다.</summary>
    /// <param name="AItem">펼침 상태를 조회할 항목(그룹 헤더 또는 서브 보유 nikItem).</param>
    /// <returns>True 면 펼침(아래 방향) chevron, False 면 접힘(오른쪽 방향) chevron.</returns>
    function  IsVisuallyExpanded(AItem: TNavItem): Boolean; virtual;
    /// <summary>뷰포트 좌표계 Y 좌표(스크롤 오프셋 반영 전 — 클라이언트 좌표를 그대로 넘기면 내부에서
    ///   <see cref="TScrollControl.ScrollTop"/> 을 더해 콘텐츠 좌표로 변환한다)에 해당하는 표시
    ///   행의 항목을 반환한다. 히트테스트 준비용 헬퍼로, 그룹 헤더·구분선·일반 항목을 가리지 않고
    ///   반환한다(호출자가 <see cref="TNavItem.Kind"/> 로 분기).</summary>
    /// <param name="AY">클라이언트(뷰포트) Y 좌표.</param>
    /// <returns>해당 좌표의 항목. 빈 영역(행이 없는 위치)이면 nil.</returns>
    function  ItemAtY(AY: Integer): TNavItem; virtual;
    /// <summary>본문 항목 영역 클릭 처리. 그룹 헤더는 <see cref="TNavItem.Collapsed"/> 토글 +
    ///   <see cref="Rebuild"/> + <see cref="DoGroupToggle"/>, 서브 보유 nikItem 은 서브 열림/닫힘
    ///   토글 + <see cref="Rebuild"/>, 리프 nikItem 은 <see cref="SelectedKey"/> 갱신 +
    ///   <see cref="DoItemSelected"/> + <see cref="DoItemClick"/>. 구분선·비활성 항목은 무시한다.</summary>
    /// <param name="AButton">눌린 마우스 버튼.</param>
    /// <param name="AShift">함께 눌린 shift 상태.</param>
    /// <param name="AX">클라이언트 X 좌표.</param>
    /// <param name="AY">클라이언트 Y 좌표.</param>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>본문 항목 영역 호버 갱신. 좌표에 해당하는 표시 행 인덱스가 이전 호버와 다르면
    ///   <see cref="FHoverIndex"/> 를 갱신하고 다시 그린다. 구분선 위에서는 호버를 걸지 않는다.</summary>
    /// <param name="AShift">함께 눌린 shift 상태.</param>
    /// <param name="AX">클라이언트 X 좌표.</param>
    /// <param name="AY">클라이언트 Y 좌표.</param>
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>우측 리사이즈 그립 드래그 종료 처리. <see cref="MouseDown"/> 이 그립에서 드래그를
    ///   시작한 경우(<see cref="FResizing"/>=True)면 캡처를 해제하고 <see cref="FSavedWidth"/> 를
    ///   확정 폭으로 갱신한 뒤 <see cref="DoWidthChanged"/> 를 발생시킨다. 드래그 중이 아니면 베이스
    ///   (<see cref="TScrollControl"/>) 동작을 그대로 따른다.</summary>
    /// <param name="AButton">놓인 마우스 버튼.</param>
    /// <param name="AShift">함께 눌린 shift 상태.</param>
    /// <param name="AX">클라이언트 X 좌표.</param>
    /// <param name="AY">클라이언트 Y 좌표.</param>
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  KeepsFontOffsets: Boolean; override;
    procedure Paint; override;
    /// <summary>Compact(<see cref="DisplayMode"/>=nvmCompact) 모드의 일반 항목 행을 그린다.
    ///   아이콘만 중앙에 표시하고 라벨·배지 텍스트·서브 화살표는 생략한다. 배지가 있으면
    ///   아이콘 우상단에 작은 점(dot)으로 축약해 표시한다.</summary>
    /// <param name="AD2D">현재 페인트 사이클의 D2D 캔버스.</param>
    /// <param name="ARow">그릴 표시 행(항목 참조 + 위치/높이).</param>
    /// <param name="AY">뷰포트 좌표계 행 상단 Y(스크롤 오프셋 반영 완료).</param>
    /// <param name="ASelected">이 항목이 현재 선택(<see cref="SelectedKey"/>) 인지.</param>
    /// <param name="AHoverAlpha">호버 세기(0~1). 전환 진행률을 넘기면 배경이 서서히 차오르고 빠진다.</param>
    procedure PaintCompactItemRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer;
      ASelected: Boolean; AHoverAlpha: Single); virtual;
    /// <summary>하단 고정 Footer 스트립(<see cref="FooterStripRect"/>) 전체를 그린다 — 배경, 상단
    ///   구분선, <see cref="FVisualFooter"/> 각 행(그룹 헤더/구분선/일반 항목을 Kind 로 분기해
    ///   기존 Paint* 메서드에 위임). 스크롤·reveal 애니와 무관하게 항상 전체가 보인다.</summary>
    /// <param name="AD2D">현재 페인트 사이클의 D2D 캔버스.</param>
    procedure PaintFooterStrip(AD2D: TD2DCanvas); virtual;
    /// <summary>섹션 헤더(nikGroupHeader) 행 하나를 그린다. 좌측 접기 chevron(Collapsed 상태에 따라
    ///   ▸/▾)과 대문자 변환된 작은 라벨을 담당한다. Compact 모드에서는 라벨 대신 얇은 구분선으로
    ///   축약한다.</summary>
    /// <param name="AD2D">현재 페인트 사이클의 D2D 캔버스.</param>
    /// <param name="ARow">그릴 표시 행(항목 참조 + 위치/높이).</param>
    /// <param name="AY">뷰포트 좌표계 행 상단 Y(스크롤 오프셋 반영 완료).</param>
    procedure PaintGroupHeaderRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer); virtual;
    /// <summary>상단 고정 헤더([좌측 햄버거 버튼][나머지 검색창]) 를 그린다. 스크롤과 무관하게
    ///   항상 컨트롤 최상단에 그려진다.</summary>
    /// <param name="AD2D">현재 페인트 사이클의 D2D 캔버스.</param>
    /// <param name="ARect">헤더 전체 영역(클라이언트 좌표, Top=0).</param>
    procedure PaintHeader(AD2D: TD2DCanvas; const ARect: TRect); virtual;
    /// <summary>일반 항목(nikItem) 행 하나를 그린다. 선택/호버 배경, 아이콘, 라벨, accent bar,
    ///   우측 배지(Badge), 서브 항목 보유 시 우측 서브 화살표를 담당한다.</summary>
    /// <param name="AD2D">현재 페인트 사이클의 D2D 캔버스.</param>
    /// <param name="ARow">그릴 표시 행(항목 참조 + 위치/높이).</param>
    /// <param name="AY">뷰포트 좌표계 행 상단 Y(스크롤 오프셋 반영 완료).</param>
    /// <param name="ASelected">이 항목이 현재 선택(<see cref="SelectedKey"/>) 인지.</param>
    /// <param name="AHoverAlpha">호버 세기(0~1). 전환 진행률을 넘기면 배경이 서서히 차오르고 빠진다.</param>
    procedure PaintItemRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer; ASelected: Boolean; AHoverAlpha: Single); virtual;
    /// <summary>상단/하단 인텔리전트 스크롤 화살표 하나를 그린다 — 그라디언트 페이드(뷰포트
    ///   가장자리는 불투명, 콘텐츠 방향은 투명) 위에 chevron 아이콘을 겹쳐 그린다.</summary>
    /// <param name="AD2D">현재 페인트 사이클의 D2D 캔버스.</param>
    /// <param name="ARect">화살표 존 영역(클라이언트 좌표). <see cref="ScrollArrowUpRect"/>/
    ///   <see cref="ScrollArrowDownRect"/> 참조.</param>
    /// <param name="AUp">True 면 상단(위쪽 화살표), False 면 하단(아래쪽 화살표).</param>
    procedure PaintScrollArrow(AD2D: TD2DCanvas; const ARect: TRect; AUp: Boolean); virtual;
    /// <summary>구분선(nikSeparator) 행 하나를 그린다. 좌우 인셋을 둔 얇은 가로선.</summary>
    /// <param name="AD2D">현재 페인트 사이클의 D2D 캔버스.</param>
    /// <param name="ARow">그릴 표시 행(항목 참조 + 위치/높이).</param>
    /// <param name="AY">뷰포트 좌표계 행 상단 Y(스크롤 오프셋 반영 완료).</param>
    procedure PaintSeparatorRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer); virtual;
    /// <summary>폭·높이 변경에 맞춰 콘텐츠 지오메트리와 스크롤 화살표 표시 상태를 다시
    ///   계산한다(<see cref="Rebuild"/> 위임). 헤더 높이가 고정이라 폭 변화 자체는 행 배치에
    ///   영향이 없지만, 뷰포트 높이 변화로 오버플로 상태가 바뀔 수 있어 재계산이 필요하다.</summary>
    procedure Resize; override;
    /// <summary>우측 리사이즈 그립의 히트테스트 영역(클라이언트 좌표, 세로 전체). <see cref="Resizable"/>
    ///   =False 이거나 <see cref="DisplayMode"/> 가 Expanded 가 아니면(Compact 등) 그립이 없으므로 빈
    ///   사각형을 반환한다. 베이스(<see cref="TScrollControl"/>)의 세로 스크롤바 히트 영역(우측 약
    ///   10px)과 물리적으로 겹치므로, <see cref="MouseDown"/>/<see cref="WMSetCursor"/> 는 반드시 이
    ///   영역을 베이스 처리보다 먼저 검사해 우선권을 준다.</summary>
    /// <returns>그립 영역(클라이언트 좌표). 비활성 조건이면 빈 사각형(모든 변 0).</returns>
    function  ResizeGripRect: TRect; virtual;
    /// <summary>항목 종류별 행 높이(96DPI 기준값을 현재 PPI 로 스케일)를 반환한다.</summary>
    /// <param name="AKind">행 높이를 조회할 항목 종류.</param>
    /// <returns>현재 PPI 기준 행 높이(device px).</returns>
    function  RowHeightFor(AKind: TNavItemKind): Integer; virtual;
    /// <summary>
    ///   항목 하나의 행 높이. nil 이면 일반 항목 높이를 돌려준다.
    /// </summary>
    function  RowHeightForItem(AItem: TNavItem): Integer; virtual;
    /// <summary><see cref="ItemAtY"/> 의 기반 헬퍼 — 좌표에 해당하는 <see cref="FVisual"/> 행
    ///   인덱스를 반환한다. Task 4(상호작용)가 그룹 헤더 토글과 리프 선택을 구분해야 할 때 항목
    ///   객체 대신 행 인덱스가 필요하므로 별도로 노출한다.</summary>
    /// <param name="AY">클라이언트(뷰포트) Y 좌표.</param>
    /// <returns>해당 좌표의 <see cref="FVisual"/> 인덱스. 없으면 -1.</returns>
    function  RowIndexAtY(AY: Integer): Integer; virtual;
    /// <summary>하단 인텔리전트 스크롤 화살표의 히트테스트·렌더 영역(클라이언트 좌표). Footer 스트립
    ///   (<see cref="FooterStripRect"/>) 바로 위, 스크롤 뷰포트 하단 가장자리에 붙는다. 표시 여부
    ///   (<see cref="FShowScrollDownArrow"/>)와 무관하게 항상 기하학적 영역을 반환한다.</summary>
    /// <returns>하단 화살표 존 영역(클라이언트 좌표).</returns>
    function  ScrollArrowDownRect: TRect; virtual;
    /// <summary>상단 인텔리전트 스크롤 화살표의 히트테스트·렌더 영역(클라이언트 좌표). 헤더 바로
    ///   아래(뷰포트 상단 가장자리)에 붙는다. 표시 여부(<see cref="FShowScrollUpArrow"/>)와 무관하게
    ///   항상 기하학적 영역을 반환한다.</summary>
    /// <returns>상단 화살표 존 영역(클라이언트 좌표).</returns>
    function  ScrollArrowUpRect: TRect; virtual;
    /// <summary>스크롤 페이드 존이 가로로 덮을 우측 한계. 스크롤바 띠는 제외한다.</summary>
    function  ScrollArrowZoneRight: Integer;
    /// <summary>베이스(<see cref="TScrollControl"/>)의 세로 스크롤바를 그릴 영역. 기본
    ///   (<see cref="ScrollViewportRect"/>)에서, 우측 리사이즈 그립(<see cref="ResizeGripRect"/>)이
    ///   활성 상태면 그 왼쪽까지로 우측을 좁혀 스크롤바 트랙이 그립과 겹치지 않게 한다.</summary>
    /// <returns>스크롤바 트랙 영역(클라이언트 좌표).</returns>
    function  ScrollBarBoundsRect: TRect; override;
    /// <summary>스크롤 오프셋이 변경될 때(휠/드래그/화살표/프로그램) 호출된다. 화살표 표시 상태를
    ///   최신 스크롤 위치로 갱신한다.</summary>
    procedure Scrolled; override;
    /// <summary>스크롤 뷰포트 영역. 헤더가 표시 중이면 그 높이만큼 상단이 줄어들고(헤더는 스크롤과
    ///   무관하게 항상 고정 표시), Footer 항목이 있으면 <see cref="FFooterHeight"/> 만큼 하단이
    ///   줄어든다(Footer 도 스크롤과 무관하게 항상 고정 표시 — <see cref="FooterStripRect"/> 참조).</summary>
    /// <returns>뷰포트 영역(클라이언트 좌표).</returns>
    function  ScrollViewportRect: TRect; override;
    /// <summary>필터(<paramref name="AFilterText"/>) 적용 중 섹션 헤더를 표시할지 판단하기 위한
    ///   헬퍼. <paramref name="AList"/> 를 <paramref name="AStartIndex"/> 부터 다음 nikGroupHeader
    ///   직전까지(=해당 섹션) 순회하며 라벨(자기 자신 또는 서브 항목)이 필터에 매칭하는 항목이
    ///   하나라도 있는지 검사한다.</summary>
    /// <param name="AList">순회할 항목 목록(Items 또는 FooterItems).</param>
    /// <param name="AStartIndex">섹션 헤더 다음 인덱스(검사 시작 위치).</param>
    /// <param name="AFilterText">대소문자 무시 매칭에 쓸 검색어(이미 Trim 된 값을 전달).</param>
    /// <returns>섹션 안에 매칭 항목이 하나라도 있으면 True.</returns>
    function  SectionHasMatch(AList: TNavItems; AStartIndex: Integer; const AFilterText: string): Boolean; virtual;
    /// <summary>리프 항목(서브 없는 nikItem)을 현재 위치로 선택 처리한다 — <see cref="SelectedKey"/>
    ///   갱신 + <see cref="DoItemSelected"/> + <see cref="DoItemClick"/> 발생. 인라인 검색 입력이
    ///   활성 중이거나 검색어가 남아 있으면 함께 종료한다(<see cref="SearchText"/> 초기화 +
    ///   검색 입력 비활성) — 검색 결과에서 항목을 고르면 필터를 벗어나 전체 목록으로 복귀시키기
    ///   위함이다. <see cref="MouseDown"/> 의 리프 클릭과 <see cref="DoSearchBoxKeyDown"/> 의 Enter 가
    ///   공유한다.</summary>
    /// <param name="AItem">선택 처리할 리프 항목.</param>
    procedure SelectLeafItem(AItem: TNavItem); virtual;
    /// <summary>
    ///   Compact(<see cref="DisplayMode"/>=nvmCompact) 모드에서 서브 보유 항목의 아이콘이 클릭됐을
    ///   때 그 우측(레일 우측 가장자리, 항목 행 Y 정렬)에 서브 목록 flyout 팝업을 띄운다.
    ///   <see cref="TPopupControl"/>(borderless, 외부 클릭/Esc 시 자동 닫힘)에 서브 항목 렌더용
    ///   콘텐츠(<see cref="TNavFlyoutContent"/>)를 호스팅하며, 자체 모달 루프(ShowAt)가 끝날 때까지
    ///   블록한다. 화면 우측 공간이 부족하면 좌측으로 클램프한다. 모달 루프 도중 호스트 폼이 닫혀 이
    ///   컨트롤 자체가 파괴될 수 있으므로 스택 생존 플래그(<see cref="FFlyoutAliveFlag"/>)로 감지해
    ///   파괴된 경우 이후 필드 접근을 건너뛴다. 본문(<see cref="FVisual"/>)·Footer
    ///   (<see cref="FVisualFooter"/>) 어느 쪽 항목이든 호출자가 이미 계산한 클라이언트 Y 좌표를
    ///   넘기므로 이 메서드 자체는 출처를 구분하지 않는다.
    /// </summary>
    /// <param name="AItem">flyout 을 띄울 서브 보유 항목(nikItem, SubItems.Count&gt;0).</param>
    /// <param name="AItemTopY">항목 행 상단의 클라이언트(뷰포트) Y 좌표(스크롤 오프셋 반영 완료).</param>
    procedure ShowSubFlyout(AItem: TNavItem; AItemTopY: Integer); virtual;

    // IAccessibleControl — 현재는 최소 구현(urTree 반환 등). 항목·섹션·선택의 완전한 UIA 트리 노출은
    // 후속 UIA 태스크에서 채운다.
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIAPatterns: TUIAPatterns; virtual;
    function  UIAEnabled: Boolean; virtual;
    procedure UIAInvoke; virtual;
    function  UIAToggleState: TUIAToggle; virtual;
    procedure UIAToggle; virtual;
    function  UIAReadOnly: Boolean; virtual;
    procedure UIASetValue(const AValue: string); virtual;
    function  UIAElements: TUIAElements; virtual;
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); virtual;
    function  UIASelected: Boolean; virtual;
    procedure UIASelectSelf; virtual;
    procedure UIAElementToggle(const AId: Integer); virtual;
    function  UIARange: TUIARange; virtual;
    procedure UIARangeSetValue(const AValue: Double); virtual;
    function  UIAExpanded: Boolean; virtual;
    procedure UIAExpandSelf(const AExpand: Boolean); virtual;

    /// <summary>콘텐츠 오버플로 여부와 현재 <see cref="TScrollControl.ScrollTop"/> 을 기준으로
    ///   상·하 인텔리전트 스크롤 화살표의 표시 상태(<see cref="FShowScrollUpArrow"/>/
    ///   <see cref="FShowScrollDownArrow"/>)를 갱신한다. 콘텐츠가 뷰포트보다 클 때만 화살표
    ///   후보가 되며, 맨 위/맨 아래에서는 해당 방향 화살표를 숨긴다. 표시 상태가 실제로 바뀐
    ///   경우에만 다시 그린다. <see cref="Rebuild"/>(모드변경·필터·리사이즈가 경유) 와
    ///   <see cref="Scrolled"/>(스크롤 후) 가 호출한다.</summary>
    procedure UpdateScrollArrows; virtual;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>False — 값을 넣는 칸이 아니라 Enter 로 칸을 옮길 때 지나친다.</summary>
    function TakesEntry: Boolean; override;
    /// <summary>상단/하단 항목 목록을 생성하고 프로퍼티 기본값(CompactWidth=50, DisplayMode=nvmExpanded 등)을 설정한다.</summary>
    /// <param name="AOwner">소유 컴포넌트.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>상단/하단 항목 목록(및 그 항목들)을 해제한 뒤 인스턴스를 파괴한다.</summary>
    destructor Destroy; override;

    /// <summary>섹션 헤더(클릭 불가, 접기/펼치기 가능)를 상단 목록(<see cref="Items"/>) 끝에 추가한다.
    ///   표시 갱신은 별도로 <see cref="Rebuild"/> 를 호출해야 한다(여러 항목을 한 번에 추가할 때
    ///   매번 다시 그리지 않도록).</summary>
    /// <param name="ACaption">섹션 헤더 라벨.</param>
    /// <returns>추가된 항목(Kind=nikGroupHeader).</returns>
    function AddGroup(const ACaption: string): TNavItem;
    /// <summary>일반 항목을 상단 목록(<see cref="Items"/>) 끝에 추가한다. 표시 갱신은 별도로
    ///   <see cref="Rebuild"/> 를 호출해야 한다.</summary>
    /// <param name="AKey">선택·식별자.</param>
    /// <param name="ACaption">항목 라벨.</param>
    /// <param name="AIcon">아이콘 이름(선택, 기본 빈 문자열).</param>
    /// <param name="ABadge">카운트/상태 배지 텍스트(선택, 기본 빈 문자열). 빈 문자열이면 배지 없음.</param>
    /// <returns>추가된 항목(Kind=nikItem).</returns>
    function AddItem(const AKey, ACaption: string; const AIcon: string = ''; const ABadge: string = ''): TNavItem;
    /// <summary>구분선을 상단 목록(<see cref="Items"/>) 끝에 추가한다. 표시 갱신은 별도로
    ///   <see cref="Rebuild"/> 를 호출해야 한다.</summary>
    /// <returns>추가된 항목(Kind=nikSeparator).</returns>
    function AddSeparator: TNavItem;
    /// <summary>
    ///   현재 <see cref="SearchText"/> 로 표시 목록을 다시 필터링한다. 검색어 Trim 길이가
    ///   <see cref="SearchMinChars"/> 이상이면 라벨(대소문자 무시)에 검색어를 포함하는 리프
    ///   항목만 표시하고, 매칭 리프를 가진 부모/섹션 헤더는 함께 표시하며 강제로 펼쳐 보인다.
    ///   미만이면(또는 빈 문자열이면) 전체 항목을 <see cref="TNavItem.Collapsed"/> 상태 그대로
    ///   표시한다. 내부적으로 <see cref="Rebuild"/> 를 호출하므로 다시 그려진다.
    /// </summary>
    procedure ApplyFilter;
    /// <summary>
    ///   <see cref="Items"/> 트리(각 항목의 <see cref="TNavItem.SubItems"/> 까지 재귀적으로)의
    ///   모든 그룹 헤더와 SubItems 를 가진 항목을 즉시(애니메이션 없이) 접는다 — 개별 토글
    ///   (<see cref="ToggleItemCollapse"/>)의 reveal 애니메이션과 달리, 다수 노드에 동시 적용해도
    ///   애니메이션이 얽히지 않도록 <see cref="Rebuild"/> 로 한 번에 반영한다.
    /// </summary>
    procedure CollapseAll;
    /// <summary>
    ///   <see cref="Items"/> 트리(각 항목의 <see cref="TNavItem.SubItems"/> 까지 재귀적으로)의
    ///   모든 그룹 헤더와 SubItems 를 가진 항목을 즉시(애니메이션 없이) 펼친다. <see cref="CollapseAll"/>
    ///   참조.
    /// </summary>
    procedure ExpandAll;
    /// <summary>보기 명령을 할 수 있는가(IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>보기 명령을 수행한다(IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    /// <summary>
    ///   JSON 문자열(<c>{ "items": [...], "footer": [...] }</c>)을 파싱해 상단 목록(<see cref="Items"/>)
    ///   과 하단 목록(<see cref="FooterItems"/>)을 통째로 교체한다. <see cref="SetItems"/>/
    ///   <see cref="SetFooterItems"/> 와 마찬가지로 기존 목록은 모두 비워지고(OwnsObjects=True 이므로
    ///   자동 해제), 마지막에 <see cref="Rebuild"/> 를 호출해 화면을 다시 그린다. 각 항목 객체의
    ///   <c>kind</c>("item"/"group"/"separator")/<c>key</c>/<c>caption</c>/<c>icon</c>/<c>badge</c>/
    ///   <c>enabled</c>/<c>visible</c>/<c>collapsed</c>/<c>tag</c>/<c>userData</c>/<c>items</c>(서브,
    ///   재귀)를 읽는다. <c>enabled</c>/<c>visible</c> 은 키가 없으면 기본 True, <c>collapsed</c>/
    ///   <c>tag</c> 는 없으면 각각 False/0, <c>userData</c> 는 없거나 null 이면 <see cref="TNavItem.UserData"/>
    ///   를 설정하지 않는다(nil 유지). 파싱은 임시 목록에서 이루어지며, 성공한 경우에만 기존
    ///   <see cref="Items"/>/<see cref="FooterItems"/> 를 원자적으로 교체하고 <see cref="Rebuild"/>
    ///   를 호출한다 — 파싱 도중 예외가 발생하면 기존 목록은 그대로 유지된다(부분 갱신 없음).
    /// </summary>
    /// <param name="AJson">파싱할 JSON 문자열.</param>
    /// <exception cref="ENavViewError">최상위 JSON 이 객체가 아니면 발생.</exception>
    /// <exception cref="Exception">JSON 파싱에 실패하면 System.Json 이 던지는 예외가 그대로 전파된다.</exception>
    procedure LoadFromJSON(const AJson: string); overload;
    /// <summary>스트림에서 JSON 을 읽어 <see cref="LoadFromJSON"/>(string) 과 동일하게 처리한다(UTF-8,
    ///   BOM 유무 자동 판별). 원자적 교체·<see cref="Rebuild"/>·오류 처리 등 나머지 동작은 문자열
    ///   오버로드와 같다.</summary>
    /// <param name="AStream">JSON 을 읽을 스트림. 스트림의 수명은 호출자가 관리한다.</param>
    /// <exception cref="ENavViewError">최상위 JSON 이 객체가 아니면 발생.</exception>
    /// <exception cref="Exception">JSON 파싱에 실패하면 System.Json 이 던지는 예외가 그대로 전파된다.</exception>
    procedure LoadFromJSON(const AStream: TStream); overload;
    /// <summary>이미 파싱된 <see cref="TJsonObject"/> 를 그대로 사용해 <see cref="LoadFromJSON"/>(string)
    ///   과 동일하게 처리한다. 전달한 객체의 수명은 호출자가 관리하며(이 메서드는 Free 하지 않는다),
    ///   항목의 <c>userData</c> 등은 값이 복제되어 보관되므로 호출 후 객체를 해제해도 안전하다.</summary>
    /// <param name="AJsonObject">이미 파싱된 최상위 JSON 객체. nil 이면 아무 동작도 하지 않는다.</param>
    procedure LoadFromJSON(const AJsonObject: TJsonObject); overload;
    /// <summary>파일에서 UTF-8 텍스트를 읽어 <see cref="LoadFromJSON"/> 을 호출한다.</summary>
    /// <param name="AFileName">읽을 JSON 파일 경로.</param>
    /// <exception cref="Exception">파일을 읽을 수 없거나 JSON 파싱에 실패하면 예외가 그대로 전파된다.</exception>
    procedure LoadFromJSONFile(const AFileName: string);
    /// <summary>
    ///   <see cref="Items"/>(+<see cref="FooterItems"/>) 를 순회해 화면 표시용 평면 목록으로
    ///   펼친다. 접힌 섹션(Kind=nikGroupHeader 이고 Collapsed=True) 아래 항목은 제외하고, 접히지
    ///   않은 항목의 서브 항목(<see cref="TNavItem.SubItems"/>)은 깊이 1로 이어 붙인다. 계산된
    ///   전체 콘텐츠 높이를 베이스 스크롤 범위에 반영한다. 항목 추가/펼침/접힘/DisplayMode 변경
    ///   뒤에는 반드시 이 메서드를 호출해야 화면이 갱신된다.
    /// </summary>
    procedure Rebuild;
    /// <summary>
    ///   하단 고정 목록(<see cref="FooterItems"/>)을 <paramref name="ADefs"/> 로 통째로 교체한다.
    ///   기존 <see cref="FooterItems"/> 는 모두 비운다(OwnsObjects=True 이므로 자동 해제되며 누수·
    ///   이중 해제가 없다). 각 <see cref="TNavItemDef"/> 는 <see cref="TNavItemDef.SubItems"/>
    ///   를 재귀적으로 변환해 서브 항목까지 구성한다. <see cref="SelectedKey"/> 는 그대로 유지되며
    ///   (새 목록에 해당 Key 가 없어도 값 자체는 건드리지 않는다), 마지막에 <see cref="Rebuild"/>
    ///   를 호출해 화면을 다시 그린다.
    /// </summary>
    /// <param name="ADefs">하단 목록을 구성할 항목 정의 배열(선언 순서대로 추가된다).</param>
    procedure SetFooterItems(const ADefs: array of TNavItemDef);
    /// <summary>
    ///   상단 목록(<see cref="Items"/>)을 <paramref name="ADefs"/> 로 통째로 교체한다. 기존
    ///   <see cref="Items"/> 는 모두 비운다(OwnsObjects=True 이므로 자동 해제되며 누수·이중 해제가
    ///   없다). 각 <see cref="TNavItemDef"/> 는 <see cref="TNavItemDef.SubItems"/> 를 재귀적으로
    ///   변환해 서브 항목까지 구성한다(<see cref="AddSub"/> 로 하나씩 구성하는 것과 동등한 결과).
    ///   <see cref="SelectedKey"/> 는 그대로 유지되며(새 목록에 해당 Key 가 없어도 값 자체는 건드리지
    ///   않는다), 마지막에 <see cref="Rebuild"/> 를 호출해 화면을 다시 그린다. 코드형 구성
    ///   (<see cref="AddGroup"/>/<see cref="AddItem"/>/<see cref="AddSeparator"/>)과 함께 자유롭게
    ///   섞어 쓸 수 있다 — 이 메서드는 호출 시점의 <see cref="Items"/> 를 완전히 교체할 뿐이다.
    /// </summary>
    /// <param name="ADefs">상단 목록을 구성할 항목 정의 배열(선언 순서대로 추가된다).</param>
    procedure SetItems(const ADefs: array of TNavItemDef);
    /// <summary>전체 표시 모드를 Expanded↔Compact 로 전환한다(nvmMinimal 은 v1 범위 밖이라 대상이
    ///   아니다). Compact 진입 시 현재 폭을 저장했다가 Expanded 복귀 시 그 폭으로 되돌린다.
    ///   내부적으로 <see cref="DisplayMode"/> 를 변경하므로 <see cref="OnDisplayModeChange"/> 가
    ///   발생한다.</summary>
    procedure ToggleCompact;

    /// <summary>인라인 검색 입력 텍스트. 설정 시 <see cref="ApplyFilter"/> 를 호출해 표시 목록을
    ///   다시 필터링하고 다시 그린다. 기본 빈 문자열. 런타임 입력 상태라 스트리밍하지 않는다.</summary>
    property SearchText: string read FSearchText write SetSearchText;
    /// <summary>네비게이션 현재 위치(선택된 항목의 Key). 기본 빈 문자열. 설정 시 값이 실제로
    ///   바뀐 경우에만 다시 그린다. 런타임 선택 상태라 스트리밍하지 않는다.</summary>
    property SelectedKey: string read FSelectedKey write SetSelectedKey;

    /// <summary>
    ///   접힘 상태·선택 항목·표시 모드를 JSON 한 덩어리로 담아 돌려줍니다.
    /// </summary>
    /// <returns><see cref="LoadLayout"/> 에 그대로 되돌려 줄 수 있는 JSON. 설정 파일에 담아 두는 용도입니다.</returns>
    /// <remarks>
    ///   주의: 항목을 <b>캡션으로 식별하지 않습니다</b> — 번역되면 짝이 깨져 상태가 조용히 사라집니다.
    ///   식별자는 <see cref="TNavItem.Key"/> 이며, <b>Key 가 빈 항목은 저장에서 빠집니다</b>.
    ///   서브 항목도 자기 Key 로 함께 담깁니다(중첩 구조가 아니라 평평한 목록이라, 항목을
    ///   다른 그룹으로 옮겨도 접힘 상태가 따라옵니다).
    /// </remarks>
    function  SaveLayout: string;
    /// <summary>
    ///   <see cref="SaveLayout"/> 이 만든 JSON 을 읽어 접힘 상태·선택 항목·표시 모드를 되돌립니다.
    /// </summary>
    /// <param name="AJson">저장해 둔 JSON. 빈 문자열이거나 형식이 맞지 않으면 아무 일도 하지 않습니다.</param>
    /// <remarks>주의: 저장에는 <b>접힌 항목만</b> 담깁니다 — 되돌릴 때 목록에 없는 항목은
    ///   <b>펼침</b>이 됩니다. 그래야 "전부 펼쳐 둔 상태"도 그대로 되돌아옵니다(접힘만 담고
    ///   나머지를 그대로 두면 펼친 것이 접힌 채로 남습니다). 저장 뒤 새로 늘어난 항목도 펼침입니다.</remarks>
    procedure LoadLayout(const AJson: string);
  published
    /// <summary>
    ///   항목 아이콘을 <see cref="TNavItem.ImageIndex"/> 로 가져올 SVG 이미지 리스트.
    ///   지정하지 않으면 항목은 <see cref="TNavItem.IconName"/>(전역 SVG 레지스트리)을 쓴다.
    /// </summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>
    ///   상단 항목 목록 — 폼 디자이너에서 항목 편집기로 짜거나(DFM 에 남는다) 코드로 <see cref="AddGroup"/>/<see cref="AddItem"/>/
    ///   <see cref="AddSeparator"/>. 컨트롤이 소유·해제한다.
    /// </summary>
    /// <remarks>published 라 디자인 중에도 항목을 짜고 고를 수 있다.</remarks>
    property Items: TNavItems read FItems write SetItemsColl stored IsItemsStored;
    /// <summary>하단 고정 항목 목록. Items 와 같은 선택 모델을 공유한다. 컨트롤이 소유·해제한다.</summary>
    property FooterItems: TNavItems read FFooterItems write SetFooterItemsColl stored IsFooterItemsStored;
    /// <summary>헤더 검색 상자까지 촘촘하게 — 생성자가 정하는 기본 밀도다.</summary>
    property Density default cdCompact;
    /// <summary>키보드로 항목을 옮기므로 기본으로 탭 정지점이다.</summary>
    property TabStop default True;
    /// <summary>그룹헤더/서브 보유 항목의 펼침·접힘 전환에 자식 블록 높이 reveal 애니메이션을
    ///   사용할지 여부. 기본 True. False 면 즉시(Rebuild 만으로) 전환한다.</summary>
    property AnimateCollapse: Boolean read FAnimateCollapse write SetAnimateCollapse default True;
    /// <summary>Compact 모드의 고정 폭(96DPI 논리값). 기본 50.</summary>
    property CompactWidth: Integer read FCompactWidth write SetCompactWidth default 50;
    /// <summary>한 단계 들여쓰기 폭(96DPI 논리값) — 섹션 아래 항목과 하위 항목에 쓴다. 기본 10.</summary>
    property Indent: Integer read FIndent write SetIndent default 10;
    /// <summary>선택·호버 배경을 메뉴 가장자리에서 띄우는 여백(96DPI 논리값). 기본 0 — 배경이 양쪽 끝까지 닿는다.</summary>
    /// <remarks>
    ///   <para>글자·아이콘도 그만큼 들어가고, 항목 사이와 목록의 위아래에도 틈이 생긴다. 누를 수 있는 자리는 행 전체 그대로다.</para>
    ///   <para>메뉴 전체를 카드로 보이려면 바깥 여백은 <c>AlignWithMargins</c>·<c>Margins</c>, 테두리와 둥근 모서리는
    ///     <c>Border</c>(<c>Visible</c>, <c>Shape = bscRounded</c>, <c>CornerRadius</c>)와 함께 쓴다.</para>
    /// </remarks>
    property ItemInset: Integer read FItemInset write SetItemInset default 0;
    /// <summary>선택·호버 배경의 모서리 반지름(96DPI 논리값). 기본 0.</summary>
    property ItemRadius: Integer read FItemRadius write SetItemRadius default 0;
    /// <summary>정렬할 때 <c>Margins</c> 만큼 바깥을 비운다 — 그 자리에는 부모의 바탕이 보인다.</summary>
    property AlignWithMargins;
    /// <summary>바깥 여백(<c>AlignWithMargins</c> 일 때).</summary>
    property Margins;
    /// <summary>컨트롤 테두리(표시/색/두께/모양/모서리 반경). Visible 기본 False.
    ///   TScrollControl 이 TBorderedControl 을 상속하면서 제공된다.</summary>
    property Border;
    /// <summary>헤더(햄버거+검색창) 영역의 스타일 그룹 — 배경/구분선/아이콘/모서리/높이.
    ///   TContentPanel 의 Title/Footer 와 동일한 그룹 프로퍼티 패턴.</summary>
    property Header: TNavHeader read FHeader write SetHeader;
    /// <summary>전체 펼침/축소 표시 모드. 초기 지정 + 런타임 읽기/쓰기. 기본 nvmExpanded. 값을 쓰면
    ///   Compact↔Expanded 전환 시 폭을 자동 조정하고(<see cref="ToggleCompact"/> 참조) 다시 그린다.</summary>
    property DisplayMode: TNavDisplayMode read FDisplayMode write SetDisplayMode default nvmExpanded;
    /// <summary>리사이즈 최대 폭(96DPI 논리값). 기본 380.</summary>
    property MaxWidth: Integer read FMaxWidth write SetMaxWidth default 380;
    /// <summary>리사이즈 최소 폭(96DPI 논리값). 기본 170.</summary>
    property MinWidth: Integer read FMinWidth write SetMinWidth default 170;
    /// <summary>우측 가장자리 자체 리사이즈 그립 사용 여부. 기본 True.</summary>
    property Resizable: Boolean read FResizable write SetResizable default True;
    /// <summary>검색 필터가 시작되는 최소 글자 수. 기본 2.</summary>
    property SearchMinChars: Integer read FSearchMinChars write FSearchMinChars default 2;
    /// <summary>선택 항목 좌측 accent bar 표시 여부. 끄면 배경만으로 현재 위치를 표시한다. 기본 False.</summary>
    property ShowAccentBar: Boolean read FShowAccentBar write SetShowAccentBar default False;
    /// <summary>헤더([가장 왼쪽 햄버거 버튼][나머지 검색창]) 영역 표시 여부. 로고·앱 이름은 캡션바
    ///   소관이라 헤더에 넣지 않는다. False 면 헤더 전체가 사라진다. 기본 True.</summary>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default True;
    /// <summary>헤더에 인라인 검색창 노출 여부(항목 필터). 기본 False.</summary>
    property ShowSearch: Boolean read FShowSearch write SetShowSearch default False;

    /// <summary><see cref="DisplayMode"/> 가 변경됐을 때(<see cref="ToggleCompact"/> 포함) 발생.</summary>
    property OnDisplayModeChange: TNotifyEvent read FOnDisplayModeChange write FOnDisplayModeChange;
    /// <summary>그룹 헤더가 클릭으로 접힘/펼침이 토글됐을 때 발생. 서브 보유 항목의 서브 목록
    ///   열림/닫힘 토글은 이 이벤트를 발생시키지 않는다.</summary>
    property OnGroupToggle: TNavItemEvent read FOnGroupToggle write FOnGroupToggle;
    /// <summary>리프 항목이 클릭됐을 때 발생(선택 변경 여부와 무관하게 매 클릭마다).</summary>
    property OnItemClick: TNavItemEvent read FOnItemClick write FOnItemClick;
    /// <summary>리프 항목이 클릭으로 선택 처리될 때 발생. 이미 선택된 항목을 다시 클릭해도
    ///   (<see cref="SelectedKey"/> 값이 같아도) 발생한다.</summary>
    property OnItemSelected: TNavItemEvent read FOnItemSelected write FOnItemSelected;
    /// <summary>우측 리사이즈 그립 드래그가 끝나(<see cref="MouseUp"/>) 폭이 확정됐을 때 발생.</summary>
    property OnWidthChanged: TNotifyEvent read FOnWidthChanged write FOnWidthChanged;
  end;

  /// <summary>섹션 헤더 정의(Kind=nikGroupHeader)를 만든다. <see cref="TNavItemDef.Enabled"/>/
  ///   <see cref="TNavItemDef.Visible"/> 을 True 로 보장한다(값 레코드 제로 초기화 함정 방지).</summary>
  /// <param name="ACaption">섹션 헤더 라벨.</param>
  /// <returns>구성된 항목 정의.</returns>
  function NavGroup(const ACaption: string): TNavItemDef;
  /// <summary>일반 항목 정의(Kind=nikItem)를 만든다. <see cref="TNavItemDef.Enabled"/>/
  ///   <see cref="TNavItemDef.Visible"/> 을 True 로 보장한다(값 레코드 제로 초기화 함정 방지).
  ///   서브 항목은 반환값의 <see cref="TNavItemDef.SubItems"/> 에 직접 배열을 대입해 채운다.</summary>
  /// <param name="AKey">선택·식별자.</param>
  /// <param name="ACaption">항목 라벨.</param>
  /// <param name="AIcon">아이콘 이름(선택, 기본 빈 문자열).</param>
  /// <param name="ABadge">카운트/상태 배지 텍스트(선택, 기본 빈 문자열).</param>
  /// <returns>구성된 항목 정의.</returns>
  function NavItem(const AKey, ACaption: string; const AIcon: string = ''; const ABadge: string = ''): TNavItemDef;
  /// <summary>구분선 정의(Kind=nikSeparator)를 만든다.</summary>
  /// <returns>구성된 항목 정의.</returns>
  function NavSeparator: TNavItemDef;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Math,
  System.StrUtils,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Container,
  Vcl.Glyphs,
  System.Log,            { LoadLayout — 손상된 배치 JSON 을 삼키지 않고 남긴다 }
  Vcl.PopupControl,
  Vcl.Style,
  Vcl.Svg,
  Vcl.UIAutomation,   { UIA_SelectionItem_ElementSelectedEventId }
  System.Lang,
  Vcl.ControlEvents;
{$ENDREGION}

const
  NAV_ITEM_HEIGHT = 30;          // 항목 행 높이 (96DPI 기준 px)
  NAV_GROUP_HEADER_HEIGHT = 28;  // 섹션 헤더 행 높이 (96DPI 기준 px)
  NAV_SEPARATOR_HEIGHT = 9;      // 구분선 행 높이 (96DPI 기준 px)
  NAV_ICON_SIZE = 16;            // 항목 아이콘 크기 (96DPI 기준 px)
  NAV_TEXT_LEFT = 12;            // 항목 좌측 여백(아이콘/라벨 시작) (96DPI 기준 px)
  NAV_ICON_TEXT_GAP = 8;         // 아이콘-라벨 간격 (96DPI 기준 px)
  NAV_RIGHT_PAD = 8;             // 항목 우측 여백 (96DPI 기준 px)
  NAV_ACCENT_WIDTH = 3;          // 선택 accent bar 두께 (96DPI 기준 px)
  { 아래 다섯 상수는 접힌 메뉴의 하위 항목 팝업이 쓴다. 본체는 ItemInset·ItemRadius(기본 0, 같은 모양)를 쓴다.
    주의: <b>선택 배경은 <u>행 전체</u>를 채운다</b>. 좌우를 비워 알약 모양으로 그리면 사이드바가
    좁을 때 그 여백이 <b>덜 칠해진 것</b>처럼 보인다.
    주의: 인셋을 0 으로 두면 모서리 반지름도 0 이라야 한다 — 폭을 꽉 채운 막대의 끝만 둥글면
    가장자리에서 배경이 비쳐 오히려 어설프다(VS Code·탐색기의 사이드바가 각진 막대다). }
  NAV_SEL_RADIUS = 0;            // 선택/호버 배경 모서리 반지름 (96DPI 기준 px)
  NAV_SEL_LEFT_INSET = 0;        // 선택/호버 배경 좌측 인셋 (96DPI 기준 px)
  NAV_SEL_RIGHT_INSET = 0;       // 선택/호버 배경 우측 인셋 (96DPI 기준 px)
  NAV_SEL_TOP_INSET = 0;         // 선택/호버 배경 상단 인셋 (96DPI 기준 px)
  NAV_SEL_BTM_INSET = 0;         // 선택/호버 배경 하단 인셋 (96DPI 기준 px)
  NAV_CHEV_SIZE = 16;            // 펼치기/접기 인디케이터(DrawExpandToggle) 원 지름 (96DPI 기준 px)
  NAV_CHEV_GAP = 4;              // chevron 과 인접 요소(라벨/배지) 간 간격 (96DPI 기준 px)
  NAV_BADGE_HEIGHT = 16;         // 배지(pill) 높이 (96DPI 기준 px)
  NAV_BADGE_PAD_H = 6;           // 배지 좌우 내부 패딩 (96DPI 기준 px)
  NAV_BADGE_GAP = 6;             // 배지와 라벨/서브 화살표 간 간격 (96DPI 기준 px)
  NAV_MIN_FONT_SIZE = 7;         // 그룹 헤더/배지 축소 폰트의 최소 크기 (pt)
  NAV_SEP_INSET = 12;            // 구분선 좌우 인셋 (96DPI 기준 px)
  NAV_HEADER_HEIGHT = PANEL_HEADER_HEIGHT;   // 상단 헤더 높이 — 패널 제목 헤더 공용 표준(Vcl.Controls)
  NAV_HEADER_BTN_ICON_SIZE = 18; // 헤더 햄버거 버튼 아이콘 크기 (96DPI 기준 px)
  NAV_SEARCH_MARGIN = 6;         // 헤더 내 검색창(자식 TSearchBox) 여백(햄버거·헤더 우측과의 간격) (96DPI 기준 px)
  NAV_SEARCH_HEIGHT = 28;        // 헤더 내 검색창(자식 TSearchBox) 높이 (96DPI 기준 px)
  NAV_BADGE_DOT_SIZE = 8;        // Compact 모드 배지 점(dot) 지름 (96DPI 기준 px)
  NAV_RESIZE_GRIP_WIDTH = 6;     // 우측 리사이즈 그립 히트 폭 (96DPI 기준 px)
  NAV_RESIZE_BAR_WIDTH = 3;      // 리사이즈 드래그 중 강조 막대 두께 (96DPI 기준 px)
  NAV_SCROLL_ARROW_HEIGHT = 28;    // 스크롤 화살표 존(그라디언트+chevron) 높이 (96DPI 기준 px)
  NAV_SCROLL_ARROW_CHEV_SIZE = 12; // 스크롤 화살표 chevron 아이콘 크기 (96DPI 기준 px)
  NAV_SCROLL_ARROW_BAND = 0.5;     // 존에서 화살표가 놓이는 띠의 몫 — 가장자리 쪽 절반은 배경으로 덮는다
  NAV_SCROLL_JUMP = 140;           // 화살표 클릭 시 한 번에 스크롤할 거리 (96DPI 기준 px)
  NAV_SCROLL_HOLD_STEP = 14;       // 화살표 호버 유지 연속 스크롤 1틱당 이동 거리 (96DPI 기준 px)
  NAV_SCROLL_HOLD_INTERVAL = 50;   // 화살표 호버 유지 연속 스크롤 타이머 간격 (ms, DPI 무관)
  NAV_SCROLL_ANIM_MS = 160;        // 클릭 점프 스무스 스크롤 애니메이션 총 시간 (ms, DPI 무관)
  { hover 전환용 부분 ID 인코딩 — 본문 항목과 푸터 항목이 서로 다른 축이라 한 공간에 접는다.
    주의: 마우스는 하나라 본문과 푸터에 동시에 올라가지 않으므로 합쳐도 안전하다. }
  NAV_FOOTER_PART_BASE = 1000000;

  NAV_TIMER_HOLD_UP = 1;           // WM_TIMER ID — 화살표 호버 유지 연속 스크롤(위)
  NAV_TIMER_HOLD_DOWN = 2;         // WM_TIMER ID — 화살표 호버 유지 연속 스크롤(아래)

function NavGroup(const ACaption: string): TNavItemDef;
begin
  Result := Default(TNavItemDef);
  Result.Kind := nikGroupHeader;
  Result.Caption := ACaption;
  Result.Enabled := True;
  Result.Visible := True;
end;

function NavItem(const AKey, ACaption: string; const AIcon: string; const ABadge: string): TNavItemDef;
begin
  Result := Default(TNavItemDef);
  Result.Kind := nikItem;
  Result.Key := AKey;
  Result.Caption := ACaption;
  Result.IconName := AIcon;
  Result.Badge := ABadge;
  Result.Enabled := True;
  Result.Visible := True;
end;

function NavSeparator: TNavItemDef;
begin
  Result := Default(TNavItemDef);
  Result.Kind := nikSeparator;
  Result.Enabled := True;
  Result.Visible := True;
end;

function TNavItemKindHelper.ToString: string;
begin
  case Self of
    nikGroupHeader:
      begin
        Result := 'group';
      end;
    nikSeparator:
      begin
        Result := 'separator';
      end;
  else
    begin
      Result := 'item';
    end;
  end;
end;

class function TNavItemKindHelper.FromString(const AStr: string): TNavItemKind;
begin
  if SameText(AStr, 'group') then
  begin
    Result := nikGroupHeader;
  end
  else
  if SameText(AStr, 'separator') then
  begin
    Result := nikSeparator;
  end
  else
  begin
    Result := nikItem;
  end;
end;

/// <summary>푸터 항목 인덱스를 부분 ID 로 옮긴다. 본문 항목 ID 와 겹치지 않게 한다.</summary>
function FooterPartId(AIndex: Integer): Integer;
begin
  if AIndex < 0 then
  begin
    Exit(NO_PART);
  end;

  Result := NAV_FOOTER_PART_BASE + AIndex;
end;

{$REGION 'TNavItem'}
constructor TNavItem.Create(ACollection: TCollection);
begin
  inherited;

  FSubItems := TNavItems.Create(Self);
  FEnabled := True;
  FVisible := True;
  FImageIndex := -1;   // -1 = 이미지 리스트 미사용(IconName 경로)
end;

destructor TNavItem.Destroy;
begin
  FreeAndNil(FSubItems);
  FreeAndNil(FUserData);

  inherited;
end;

function TNavItem.AddSub(const AKey, ACaption: string; const AIcon: string): TNavItem;
begin
  Result := FSubItems.Add;
  Result.Key := AKey;
  Result.Caption := ACaption;
  Result.IconName := AIcon;
  Result.Kind := nikItem;
end;

function TNavItem.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  if FKey <> '' then
  begin
    Result := FKey;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TNavItem.SetShortcut(const AValue: string);
begin
  if FShortcut <> AValue then
  begin
    FShortcut := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetBadge(const AValue: string);
begin
  if FBadge <> AValue then
  begin
    FBadge := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed <> AValue then
  begin
    FCollapsed := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetKey(const AValue: string);
begin
  if FKey <> AValue then
  begin
    FKey := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetKind(AValue: TNavItemKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetSubItems(AValue: TNavItems);
begin
  FSubItems.Assign(AValue);
end;

procedure TNavItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

{$REGION 'TNavItems'}

function TNavItems.TEnumerator.GetCurrent: TNavItem;
begin
  Result := FCollection[FIndex];
end;

function TNavItems.TEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FCollection.Count;
end;

constructor TNavItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TNavItem);
end;

function TNavItems.Add: TNavItem;
begin
  Result := TNavItem(inherited Add);
end;

function TNavItems.GetEnumerator: TEnumerator;
begin
  Result.FCollection := Self;
  Result.FIndex := -1;
end;

procedure TNavItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 캡션·배지가 바뀌면 행 폭·높이가 달라질 수 있어 표시 목록부터 다시 만든다. }
  var LOwner := GetOwner;
  if LOwner is TNavView then
  begin
    TNavView(LOwner).Rebuild;
  end
  else
  if LOwner is TControl then
  begin
    TControl(LOwner).Invalidate;
  end;
end;

function TNavItems.GetItem(AIndex: Integer): TNavItem;
begin
  Result := TNavItem(inherited Items[AIndex]);
end;

procedure TNavItems.SetItem(AIndex: Integer; AValue: TNavItem);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

procedure TNavItem.SetUserData(const AValue: TJsonObject);
begin
  if AValue = FUserData then
  begin
    Exit;
  end;

  FreeAndNil(FUserData);

  if Assigned(AValue) then
  begin
    FUserData := AValue.Clone;
  end;
end;
{$ENDREGION}

type
  /// <summary>
  ///   Compact 모드 서브메뉴 flyout 팝업의 콘텐츠. <see cref="TNavView.ShowSubFlyout"/> 가
  ///   <see cref="TPopupControl"/> 에 호스팅해 사용한다. 부모 항목(<see cref="ParentItem"/>)의
  ///   <see cref="TNavItem.SubItems"/> 를 세로 목록(아이콘+라벨, 선택/호버 강조)으로 그리고,
  ///   서브 항목 클릭 시 <see cref="OnItemPick"/> 을 발생시킨 뒤 스스로 호스트 팝업을 닫는다.
  ///   서브의 서브(2단 중첩)는 지원하지 않는다(spec 상 1단 서브만).
  /// </summary>
  TNavFlyoutContent = class(TCustomControl)
  private
    FHoverIndex: Integer;
    FImages: TImageList;      // 소유 NavView 의 Images(비소유 참조) — 아이콘 해석에만 쓴다
    FParentItem: TNavItem;
    FSelectedKey: string;

    FOnItemPick: TNavItemEvent;
    /// <summary>헤더(부모 캡션) 행 높이(device px). 부모 캡션이 없으면 0.</summary>
    function  HeaderHeightPx: Integer;
    /// <summary>뷰포트 Y 좌표에 해당하는 <see cref="ParentItem"/>.SubItems 상의(가시 항목만 카운트한)
    ///   인덱스. 헤더 영역이거나 항목이 없는 위치면 -1.</summary>
    function  IndexAt(AY: Integer): Integer;
    /// <summary>뷰포트 Y 좌표에 해당하는 서브 항목. 없으면 nil.</summary>
    function  ItemAt(AY: Integer): TNavItem;
    /// <summary>서브 항목 행 높이(device px). Vcl.NavView 의 일반 항목 행과 동일 메트릭을 쓴다.</summary>
    function  RowHeightPx: Integer;
    /// <summary><see cref="ParentItem"/>.SubItems 중 Visible=True 인 항목 수.</summary>
    function  VisibleSubCount: Integer;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>콘텐츠 권장 크기 — 서브 항목 라벨 길이 근사치로 폭을, 헤더+행 수로 높이를
    ///   산정한다(96DPI 논리값을 <see cref="TControl.CurrentPPI"/> 로 스케일).</summary>
    /// <returns>권장 크기(device px).</returns>
    function PreferredSize: TSize;

    /// <summary>아이콘 해석에 쓸 이미지 리스트(소유 NavView 것을 그대로 받는다).</summary>
    property Images: TImageList read FImages write FImages;
    property ParentItem: TNavItem read FParentItem write FParentItem;
    /// <summary>선택 강조 표시에 쓸 SelectedKey 스냅샷(호스트 <see cref="TNavView.SelectedKey"/> 값 복사).</summary>
    property SelectedKey: string read FSelectedKey write FSelectedKey;
    /// <summary>서브 항목이 클릭됐을 때 발생. 발생 직후 이 콘텐츠가 스스로 호스트 팝업을 닫는다.</summary>
    property OnItemPick: TNavItemEvent read FOnItemPick write FOnItemPick;
  end;

{$REGION 'TNavFlyoutContent'}
constructor TNavFlyoutContent.Create(AOwner: TComponent);
begin
  inherited;

  FHoverIndex := -1;
end;

function TNavFlyoutContent.HeaderHeightPx: Integer;
begin
  Result := 0;

  if (FParentItem <> nil) and (FParentItem.Caption <> '') then
  begin
    Result := MulDiv(NAV_GROUP_HEADER_HEIGHT, CurrentPPI, 96);
  end;
end;

function TNavFlyoutContent.RowHeightPx: Integer;
begin
  Result := MulDiv(NAV_ITEM_HEIGHT, CurrentPPI, 96);
end;

function TNavFlyoutContent.VisibleSubCount: Integer;
begin
  Result := 0;

  if FParentItem = nil then
  begin
    Exit;
  end;

  for var LSub in FParentItem.SubItems do
  begin
    if LSub.Visible then
    begin
      Inc(Result);
    end;
  end;
end;

function TNavFlyoutContent.IndexAt(AY: Integer): Integer;
begin
  Result := -1;

  var LHeaderH := HeaderHeightPx;
  if AY < LHeaderH then
  begin
    Exit;
  end;

  var LRowH := RowHeightPx;
  if LRowH <= 0 then
  begin
    Exit;
  end;

  var LIndex := (AY - LHeaderH) div LRowH;
  if (LIndex < 0) or (LIndex >= VisibleSubCount) then
  begin
    Exit;
  end;

  Result := LIndex;
end;

function TNavFlyoutContent.ItemAt(AY: Integer): TNavItem;
begin
  Result := nil;

  var LIndex := IndexAt(AY);
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LCurrent := 0;
  for var LSub in FParentItem.SubItems do
  begin
    if not LSub.Visible then
    begin
      Continue;
    end;

    if LCurrent = LIndex then
    begin
      Result := LSub;
      Exit;
    end;

    Inc(LCurrent);
  end;
end;

function TNavFlyoutContent.PreferredSize: TSize;
begin
  var LTextLeft := MulDiv(NAV_TEXT_LEFT, CurrentPPI, 96);
  var LIconSize := MulDiv(NAV_ICON_SIZE, CurrentPPI, 96);
  var LIconGap := MulDiv(NAV_ICON_TEXT_GAP, CurrentPPI, 96);
  var LRightPad := MulDiv(NAV_RIGHT_PAD, CurrentPPI, 96);
  var LApproxCharW := MulDiv(7, CurrentPPI, 96);
  var LMinW := MulDiv(140, CurrentPPI, 96);
  var LMaxW := MulDiv(280, CurrentPPI, 96);

  var LMaxChars := 0;
  if FParentItem <> nil then
  begin
    for var LSub in FParentItem.SubItems do
    begin
      if LSub.Visible and (Length(LSub.Caption) > LMaxChars) then
      begin
        LMaxChars := Length(LSub.Caption);
      end;
    end;
  end;

  Result.cx := LTextLeft + LIconSize + LIconGap + LMaxChars * LApproxCharW + LRightPad;
  if Result.cx < LMinW then
  begin
    Result.cx := LMinW;
  end;
  if Result.cx > LMaxW then
  begin
    Result.cx := LMaxW;
  end;

  Result.cy := HeaderHeightPx + VisibleSubCount * RowHeightPx + MulDiv(2, CurrentPPI, 96);
end;

procedure TNavFlyoutContent.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    Invalidate;
  end;
end;

procedure TNavFlyoutContent.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LIndex := IndexAt(AY);
  if LIndex <> FHoverIndex then
  begin
    FHoverIndex := LIndex;
    ChangeHotPart(LIndex);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TNavFlyoutContent.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LItem := ItemAt(AY);
  if (LItem = nil) or not LItem.Enabled then
  begin
    Exit;
  end;

  if Assigned(FOnItemPick) then
  begin
    FOnItemPick(Self, LItem);
  end;

  // TDropDownContent.CloseDropDown 과 동일한 패턴 — 콘텐츠가 스스로 호스트 팝업을 닫는다.
  if (Parent <> nil) and (Parent is TPopupControl) then
  begin
    TPopupControl(Parent).ClosePopup;
  end;
end;

procedure TNavFlyoutContent.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LBodyStyle := ResolvedStyle(ssNormal);
  var LBg: TColor;
  ResolveStyleColor(LBodyStyle.Bg, Theme('menu.bg'), LBg);
  D2D.Clear(LBg);

  var LTextLeft := MulDiv(NAV_TEXT_LEFT, CurrentPPI, 96);
  var LRightPad := MulDiv(NAV_RIGHT_PAD, CurrentPPI, 96);
  var LHeaderH := HeaderHeightPx;

  if LHeaderH > 0 then
  begin
    var LHeaderFontSize := Font.Size - 1;
    if LHeaderFontSize < NAV_MIN_FONT_SIZE then
    begin
      LHeaderFontSize := NAV_MIN_FONT_SIZE;
    end;

    var LGroupFg: TColor;
    ResolveStyleColor(ResolvedPartStyle('group', ssNormal).Fg, Theme('nav.group.fg'), LGroupFg);

    D2D.SetFont(Font.Name, LHeaderFontSize);
    D2D.DrawTextRect(Rect(LTextLeft, 0, Width - LRightPad, LHeaderH), UpperCase(FParentItem.Caption),
      taLeftJustify, LGroupFg, 1.0, 0, True);
    D2D.SetFont(Font.Name, Font.Size);

    var LSepColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border.subtle'), LSepColor);
    D2D.DrawHLine(0, Width, LHeaderH - 1, LSepColor);
  end;

  var LRowH := RowHeightPx;
  var LIconSize := MulDiv(NAV_ICON_SIZE, CurrentPPI, 96);
  var LIconGap := MulDiv(NAV_ICON_TEXT_GAP, CurrentPPI, 96);
  var LSelRadius := MulDiv(NAV_SEL_RADIUS, CurrentPPI, 96);
  var LSelLeftInset := MulDiv(NAV_SEL_LEFT_INSET, CurrentPPI, 96);
  var LSelRightInset := MulDiv(NAV_SEL_RIGHT_INSET, CurrentPPI, 96);
  var LSelTopInset := MulDiv(NAV_SEL_TOP_INSET, CurrentPPI, 96);
  var LSelBtmInset := MulDiv(NAV_SEL_BTM_INSET, CurrentPPI, 96);

  { ::item 부분 — 서브 항목 루프 밖에서 상태별 1회만 해석(핫패스 원칙). }
  var LItemSelStyle := ResolvedPartStyle('item', ssSelected);
  var LItemHoverStyle := ResolvedPartStyle('item', ssHover);
  var LItemNormStyle := ResolvedPartStyle('item', ssNormal);
  var LItemDisabledStyle := ResolvedPartStyle('item', ssDisabled);

  var LY := LHeaderH;
  var LIndex := 0;

  if FParentItem <> nil then
  begin
    for var LSub in FParentItem.SubItems do
    begin
      if not LSub.Visible then
      begin
        Continue;
      end;

      var LSelRect := Rect(LSelLeftInset, LY + LSelTopInset, Width - LSelRightInset, LY + LRowH - LSelBtmInset);
      var LSelected := (LSub.Key <> '') and (LSub.Key = FSelectedKey);
      var LFg: TColor;

      if not LSub.Enabled then
      begin
        ResolveStyleColor(LItemDisabledStyle.Fg, Theme('menu.item.disabled.fg'), LFg);
      end
      else
      if LSelected then
      begin
        var LSelBg: TColor;
        ResolveStyleColor(LItemSelStyle.Bg, Theme('nav.item.selected.bg'), LSelBg);
        D2D.FillRoundRect(LSelRect, LSelRadius, LSelBg);
        ResolveStyleColor(LItemSelStyle.Fg, Theme('nav.item.selected.fg'), LFg);
      end
      else
      begin
        { hover 배경은 진행률만큼 차오르고 빠진다 — "지금 hover 인가"로 보면 마우스가
          이미 빠져나간 항목을 그릴 수 없어 빠지는 전환이 사라진다. }
        var LHoverT: Single := 0;
        if LSub.Enabled then
        begin
          LHoverT := PartHoverAlpha(LIndex);
        end;

        if LHoverT > 0.001 then
        begin
          var LHoverBg: TColor;
          ResolveStyleColor(LItemHoverStyle.Bg, Theme('nav.item.hover.bg'), LHoverBg);
          D2D.FillRoundRect(LSelRect, LSelRadius, LHoverBg, LHoverT);
        end;

        ResolveStyleColor(LItemNormStyle.Fg, Theme('nav.item.fg'), LFg);
      end;

      var LX := LTextLeft;
      if LSub.IconName <> '' then
      begin
        { NavView 본체의 DrawItemIcon 과 같은 규칙(ImageIndex → IconName)을 따른다. }
        var LSubIcon := ItemIcon(FImages, LSub.ImageIndex, LSub.IconName);
        if Assigned(LSubIcon) then
        begin
          LSubIcon.DrawState(D2D, LX, LY + (LRowH - LIconSize) div 2, LIconSize, LFg, LSub.Enabled);
        end
        else
        begin
          SvgIcons.DrawState(LSub.IconName, D2D, LX, LY + (LRowH - LIconSize) div 2, LIconSize, LFg, LSub.Enabled);
        end;
        Inc(LX, LIconSize + LIconGap);
      end;

      D2D.DrawTextRect(Rect(LX, LY, Width - LRightPad, LY + LRowH), LSub.Caption, taLeftJustify, LFg, 1.0, 0, True);

      Inc(LY, LRowH);
      Inc(LIndex);
    end;
  end;

  // Windows 네이티브 룩 — 각진 모서리 + 얇은 테두리.
  var LOuterBorder: TColor;
  ResolveStyleColor(LBodyStyle.BorderColor, Theme('border'), LOuterBorder);
  D2D.DrawRect(ClientRect, LOuterBorder, 1.0, 1.0);
end;
{$ENDREGION}

{$REGION 'TNavHeader'}
constructor TNavHeader.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);

  FBgColor := clNone;
  FDividerColor := clNone;
  FHeight := 0;
  FIconColor := clNone;
  FIconName := '';
  FShape := nhsRoundTop;
  FShowDivider := True;
  FShowHamburger := True;
end;

procedure TNavHeader.Assign(ASource: TPersistent);
begin
  if ASource is TNavHeader then
  begin
    var LSrc := TNavHeader(ASource);
    FBgColor := LSrc.BgColor;
    FDividerColor := LSrc.DividerColor;
    FHeight := LSrc.Height;
    FIconColor := LSrc.IconColor;
    FIconName := LSrc.IconName;
    FShape := LSrc.Shape;
    FShowDivider := LSrc.ShowDivider;
    FShowHamburger := LSrc.ShowHamburger;
    Change(pcRelayout);

    Exit;
  end;

  inherited Assign(ASource);
end;

procedure TNavHeader.SetBgColor(const AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetDividerColor(const AValue: TColor);
begin
  if FDividerColor <> AValue then
  begin
    FDividerColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetHeight(const AValue: Integer);
begin
  var LValue := AValue;
  if LValue < 0 then
  begin
    LValue := 0;
  end;

  if FHeight <> LValue then
  begin
    FHeight := LValue;
    Change(pcRelayout);   // 헤더 높이는 뷰포트/스크롤에 영향 → 재배치
  end;
end;

procedure TNavHeader.SetIconColor(const AValue: TColor);
begin
  if FIconColor <> AValue then
  begin
    FIconColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetShape(const AValue: TNavHeaderShape);
begin
  if FShape <> AValue then
  begin
    FShape := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetShowDivider(const AValue: Boolean);
begin
  if FShowDivider <> AValue then
  begin
    FShowDivider := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetShowHamburger(const AValue: Boolean);
begin
  if FShowHamburger <> AValue then
  begin
    FShowHamburger := AValue;
    Change(pcRepaint);
  end;
end;
{$ENDREGION}

{$REGION 'TNavView'}
procedure TNavView.DrawItemIcon(AItem: TNavItem; AD2D: TD2DCanvas;
  AX, AY, ASize: Integer; AColor: TColor);
begin
  { ItemIcon 이 ImageIndex → IconName 순으로 해석한다(다른 SC 컨트롤과 동일 규칙). }
  var LIcon := ItemIcon(FImagesLink.Images, AItem.ImageIndex, AItem.IconName);
  if Assigned(LIcon) then
  begin
    LIcon.Draw(AD2D, AX, AY, ASize, AColor);
    Exit;
  end;

  SvgIcons.Draw(AItem.IconName, AD2D, AX, AY, ASize, AColor);
end;

function TNavView.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TNavView.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TNavView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 이미지 리스트가 먼저 파괴되면 링크가 참조를 끊어 준다(dangling 방지). }
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;

end;

function TNavView.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TNavView.Create(AOwner: TComponent);
begin
  inherited;

  FImagesLink := TImageListLink.Create(Self);
  FItems := TNavItems.Create(Self);
  FFooterItems := TNavItems.Create(Self);
  FVisual := TList<TNavVisualRow>.Create;
  FVisualFooter := TList<TNavVisualRow>.Create;
  FKeyIndex := -1;

  { 주의: 탐색 창을 <b>탭 순서에 넣는다</b>(베이스 기본은 False). 내비게이션은 앱의 주
    이동 수단이라 키보드로 닿을 수 있어야 한다.
    주의: 기존 폼의 <b>탭 순서가 한 자리 늘어난다</b>. 탐색 창 전체가 <b>탭 스톱 하나</b>이고
    항목 사이는 화살표로 옮긴다(WAI-ARIA navigation 패턴). }
  TabStop := True;

  { 주의: 탐색 창은 <b>크롬</b>이지 입력 폼이 아니다 — compact 밀도 범위로 선언한다
    (IDensityScope). 헤더의 검색 상자는 입력 컨트롤이라 기본 밀도에서는 본문
    크기(14px=10pt)를 쓰는데, 항목·메뉴는 caption(12px=9pt)이라 검색 글자만
    한 단계 커 보였다. 항목 높이는 이 컨트롤이 직접 재므로 영향받지 않는다. }
  Density := cdCompact;

  FAnimateCollapse := True;
  FAnimItem := nil;
  FCompactWidth := 50;
  FIndent := 10;
  FDisplayMode := nvmExpanded;
  FFooterHeight := 0;
  FFooterHoverIndex := -1;
  FHeader := TNavHeader.Create(Self);
  FHeader.OnChanged := HeaderChanged;
  FHeaderHeight := MulDiv(NAV_HEADER_HEIGHT, CurrentPPI, 96);
  FHoverIndex := -1;
  FMaxWidth := 380;
  FMinWidth := 170;
  FResizable := True;
  FResizeStartWidth := 0;
  FResizeStartX := 0;
  FResizing := False;
  FSavedWidth := 0;
  FScrollFrom := 0;
  FScrollTo := 0;
  FScrollHoldTimerId := 0;
  FSearchMinChars := 2;
  FSearchText := '';
  FSelectedKey := '';
  FShowAccentBar := False;
  FShowHeader := True;
  FShowScrollDownArrow := False;
  FShowScrollUpArrow := False;
  FShowSearch := False;

  // 세로 스크롤만 사용한다 — 콘텐츠 폭은 Rebuild 에서 항상 클라이언트 폭으로 맞추므로 가로
  // 스크롤은 원래도 발생하지 않지만, 베이스 기본값을 명시적으로 고정해 의도를 분명히 한다.
  ScrollBarVisible := sbvVertical;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 240;
  Height := 400;
end;

destructor TNavView.Destroy;
begin
  // ShowSubFlyout 모달 루프(ShowAt) 도중 호스트 폼이 닫혀 이 컨트롤이 파괴되는 경우를 대비한
  // 생존 플래그 — 루프 복귀 후 이미 해제된 Self 필드를 만지지 않도록 여기서 끈다
  // (TCustomDropDownButton.Destroy 와 동일한 방어 패턴).
  if FFlyoutAliveFlag <> nil then
  begin
    FFlyoutAliveFlag^ := False;
  end;

  // 열려 있는 flyout 을 실제로 닫는다 — 생존 플래그만으로는 크래시만 막을 뿐, 소유자 없는 팝업
  // 창이 화면에 남아 계속 메시지를 펌프한다. SetDisplayMode(Compact 이탈) 와 동일한 정리.
  if FActiveFlyoutPopup <> nil then
  begin
    TPopupControl(FActiveFlyoutPopup).ClosePopup;
  end;

  // 핸들이 아직 유효할 때 타이머를 정리한다(컨트롤 파괴/폼 종료 시 안전).
  if HandleAllocated then
  begin
    KillScrollHoldTimer;
    TAnimEngine.Cancel(FScrollAnim);
  end;

  // 진행 중인 reveal 애니를 먼저 해제한다(TValueAnimator.Destroy 가 내부 생존 플래그로
  // 콜백 재진입까지 방어하므로 순서 자체는 중요하지 않지만, FAnimItem 을 더 이상 참조하지
  // 않는 상태로 명시적으로 정리한다).
  { 진행 중인 애니메이션을 끊는다(엔진이 대상 파괴도 감시하지만 명시적으로). }
  TAnimate.Stop(Self);
  FAnimItem := nil;

  { 주의: 컨트롤 행에 올린 자식을 <b>먼저</b> 놓아 준다. 두 가지를 동시에 막는다:
    ① inherited(TWinControl.Destroy)는 자식 컨트롤을 소유와 무관하게 파괴한다 — 놓아 주지
       않으면 앱이 소유한 콤보가 우리와 함께 사라진다.
    ② 그때 오는 opRemove 알림이 이미 해제된 FItems 를 훑어 종료 시 AV 가 났다. }

  FreeAndNil(FVisualFooter);
  FreeAndNil(FVisual);
  FreeAndNil(FFooterItems);
  FreeAndNil(FItems);
  FreeAndNil(FHeader);
  FreeAndNil(FImagesLink);

  // 참조만 nil — inherited(TComponent.Destroy)가 Owner=Self 인 자식 컨트롤(FSearchBox)을 파괴한다.
  FSearchBox := nil;
  inherited;
end;

procedure TNavView.DoAfterCreateWnd;
begin
  inherited;

  // 헤더 인라인 검색 자식 — 윈도우 핸들이 필요한 속성(SetFocus 등)을 다루므로 핸들 생성 후인
  // 여기서 만든다. Parent 를 Create 직후 가장 먼저 지정한다(동적 컨트롤 생성 규칙).
  FSearchBox := TSearchBox.Create(Self);
  FSearchBox.Parent := Self;
  FSearchBox.OnTextChanged := MapEvent(FSearchBox,
    procedure(ASender: TObject; const AText: string)
    begin
      DoSearchTextChanged(AText);
    end);
  FSearchBox.OnSearchKeyDown := DoSearchBoxKeyDown;
  // Placeholder/PlaceholderKey 는 지정하지 않는다 — TSearchBox 생성자 기본값(PlaceholderKey=
  // 'nav.filter_hint')이 이미 Vcl.TreeView 의 동일 목적 검색창과 같은 문구·언어 전환을 제공한다.

  LayoutSearchBox;
end;

function TNavView.AddGroup(const ACaption: string): TNavItem;
begin
  Result := FItems.Add;
  Result.Caption := ACaption;
  Result.Kind := nikGroupHeader;
end;

function TNavView.AddItem(const AKey, ACaption: string; const AIcon: string;
  const ABadge: string): TNavItem;
begin
  Result := FItems.Add;
  Result.Key := AKey;
  Result.Caption := ACaption;
  Result.IconName := AIcon;
  Result.Badge := ABadge;
  Result.Kind := nikItem;
end;

function TNavView.AddSeparator: TNavItem;
begin
  Result := FItems.Add;
  Result.Kind := nikSeparator;
end;

procedure TNavView.AppendVisualList(AList: TNavItems; var AY: Integer;
  ATarget: TList<TNavVisualRow>; AApplyFilter: Boolean);
begin
  var LFilterActive := AApplyFilter and IsFilterActive;
  var LFilterText := Trim(FSearchText);
  var LSectionCollapsed := False;
  var LSectionVisible := True;
  // 그룹 헤더를 만난 뒤(다음 그룹 헤더 전까지)인지 — 렌더 들여쓰기 계산 전용. 이 목록(AList) 안에서
  // 한 번이라도 헤더를 지나면 계속 True(같은 목록에 헤더가 여러 개면 각 섹션 전부 들여쓰기 대상).
  var LInSection := False;

  for var I := 0 to AList.Count - 1 do
  begin
    var LItem := AList[I];

    if not LItem.Visible then
    begin
      Continue;
    end;

    if LItem.Kind = nikGroupHeader then
    begin
      // 그룹 헤더 자신은 들여쓰지 않는다(Indent=0) — 이후 섹션 항목만 한 단계 들여쓴다.
      LInSection := True;

      if LFilterActive then
      begin
        // 필터 중엔 Collapsed 를 무시 — 이 섹션(다음 헤더 전까지)에 매칭 항목이 있을 때만 헤더를 표시한다.
        LSectionVisible := SectionHasMatch(AList, I + 1, LFilterText);
        if LSectionVisible then
        begin
          AppendVisualRow(LItem, 0, 0, AY, ATarget);
        end;
      end
      else
      begin
        // 이 헤더 자신은 항상 표시 — 이후 항목들의 표시 여부만 갱신한다.
        // 주의: Compact 에서는 접힘을 무시한다 — 헤더가 선으로만 보여, 접힌 섹션은 아이콘이 사라진 채 다시 펼칠
        //   표시가 없다. Collapsed 는 그대로 두므로 Expanded 로 돌아오면 접힌 채로 보인다.
        LSectionCollapsed := LItem.Collapsed and (FDisplayMode <> nvmCompact);
        AppendVisualRow(LItem, 0, 0, AY, ATarget);
      end;

      Continue;
    end;

    // 섹션 안(그룹 헤더 다음)이면 한 단계, 밖(최상위 목록에 헤더가 없는 경우)이면 Depth 그대로.
    var LSectionIndentBump := Ord(LInSection);

    if LItem.Kind = nikSeparator then
    begin
      // 구분선은 필터 중엔 숨긴다(프리뷰 기준).
      if LFilterActive or LSectionCollapsed then
      begin
        Continue;
      end;

      AppendVisualRow(LItem, 0, LSectionIndentBump, AY, ATarget);
      Continue;
    end;

    // nikItem
    if LFilterActive then
    begin
      if not LSectionVisible then
      begin
        Continue;
      end;

      var LSelfMatch := System.StrUtils.ContainsText(LItem.Caption, LFilterText);
      var LHasSubMatch := False;

      for var LSub in LItem.SubItems do
      begin
        if LSub.Visible and System.StrUtils.ContainsText(LSub.Caption, LFilterText) then
        begin
          LHasSubMatch := True;
          Break;
        end;
      end;

      if not (LSelfMatch or LHasSubMatch) then
      begin
        Continue;
      end;

      AppendVisualRow(LItem, 0, LSectionIndentBump, AY, ATarget);

      // 매칭 서브만 강제로 펼쳐 보인다(부모의 영구 Collapsed 상태는 건드리지 않는다).
      // Compact 에선 레일에 최상위 아이콘만 두고 서브는 flyout 팝업(ShowSubFlyout)으로 옮긴다 —
      // 인라인으로 이어 붙이지 않는다.
      if FDisplayMode <> nvmCompact then
      begin
        for var LSub in LItem.SubItems do
        begin
          if LSub.Visible and System.StrUtils.ContainsText(LSub.Caption, LFilterText) then
          begin
            AppendVisualRow(LSub, 1, 1 + LSectionIndentBump, AY, ATarget);
          end;
        end;
      end;
    end
    else
    begin
      if LSectionCollapsed then
      begin
        Continue;
      end;

      AppendVisualRow(LItem, 0, LSectionIndentBump, AY, ATarget);

      // 서브 항목은 부모(LItem)가 열린(Collapsed=False) 상태일 때만 깊이 1로 이어 붙인다.
      // Compact 에선 레일에 최상위 아이콘만 두고 서브는 flyout 팝업(ShowSubFlyout)으로 옮긴다.
      if (FDisplayMode <> nvmCompact) and not LItem.Collapsed and (LItem.SubItems.Count > 0) then
      begin
        for var LSub in LItem.SubItems do
        begin
          if LSub.Visible then
          begin
            AppendVisualRow(LSub, 1, 1 + LSectionIndentBump, AY, ATarget);
          end;
        end;
      end;
    end;
  end;
end;

function TNavView.SectionHasMatch(AList: TNavItems; AStartIndex: Integer;
  const AFilterText: string): Boolean;
begin
  Result := False;

  for var I := AStartIndex to AList.Count - 1 do
  begin
    var LItem := AList[I];

    if LItem.Kind = nikGroupHeader then
    begin
      Break;
    end;

    if not LItem.Visible or (LItem.Kind = nikSeparator) then
    begin
      Continue;
    end;

    if System.StrUtils.ContainsText(LItem.Caption, AFilterText) then
    begin
      Result := True;
      Break;
    end;

    for var LSub in LItem.SubItems do
    begin
      if LSub.Visible and System.StrUtils.ContainsText(LSub.Caption, AFilterText) then
      begin
        Result := True;
        Break;
      end;
    end;

    if Result then
    begin
      Break;
    end;
  end;
end;

procedure TNavView.AppendVisualRow(AItem: TNavItem; ADepth, AIndent: Integer; var AY: Integer;
  ATarget: TList<TNavVisualRow>);
begin
  var LRow: TNavVisualRow;
  LRow.Item := AItem;
  LRow.Depth := ADepth;
  LRow.Indent := AIndent;
  LRow.Y := AY;
  LRow.H := RowHeightForItem(AItem);

  ATarget.Add(LRow);
  Inc(AY, LRow.H);
end;

function TNavView.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := ItemAtY(AY);
end;

function TNavView.ItemAtY(AY: Integer): TNavItem;
begin
  Result := nil;

  var LIndex := RowIndexAtY(AY);
  if LIndex >= 0 then
  begin
    Result := FVisual[LIndex].Item;
  end;
end;

function TNavView.RowIndexAtY(AY: Integer): Integer;
begin
  Result := -1;

  // 헤더 영역(스크롤 무관 고정)은 항목 행이 아니다 — 별도 히트테스트(HeaderHamburgerRect 등)로 처리.
  if AY < EffectiveHeaderHeight then
  begin
    Exit;
  end;

  var LContentY := AY - EffectiveHeaderHeight + ScrollTop;
  for var I := 0 to FVisual.Count - 1 do
  begin
    var LRow := FVisual[I];
    if (LContentY >= LRow.Y) and (LContentY < LRow.Y + LRow.H) then
    begin
      Result := I;
      Break;
    end;
  end;
end;

function TNavView.RowHeightForItem(AItem: TNavItem): Integer;
begin
  if AItem = nil then
  begin
    Result := RowHeightFor(nikItem);
    Exit;
  end;

  Result := RowHeightFor(AItem.Kind);
end;

function TNavView.RowHeightFor(AKind: TNavItemKind): Integer;
begin
  case AKind of
    nikGroupHeader:
    begin
      Result := MulDiv(NAV_GROUP_HEADER_HEIGHT, CurrentPPI, 96);
    end;

    nikSeparator:
    begin
      Result := MulDiv(NAV_SEPARATOR_HEIGHT, CurrentPPI, 96);
    end;
  else
    Result := MulDiv(NAV_ITEM_HEIGHT, CurrentPPI, 96);
  end;
end;

function TNavView.EffectiveHeaderHeight: Integer;
begin
  Result := 0;
  if not FShowHeader then
  begin
    Exit;
  end;

  { Header.Height(96DPI 논리값)가 지정되면 그 값을 우선한다. 0 이면 기본 높이. }
  if Assigned(FHeader) and (FHeader.Height > 0) then
  begin
    Result := MulDiv(FHeader.Height, CurrentPPI, 96);
  end
  else
  begin
    Result := FHeaderHeight;
  end;
end;

procedure TNavView.HeaderChanged(ASender: TObject);
begin
  { 색·아이콘 변경(pcRepaint)은 재도색만, 높이 변경(pcRelayout)은 뷰포트·검색창 재배치까지. }
  if (ASender is TProperty) and (TProperty(ASender).LastChange = pcRepaint) then
  begin
    Invalidate;

    Exit;
  end;

  LayoutSearchBox;
  Rebuild;
  Invalidate;
end;

procedure TNavView.SetHeader(const AValue: TNavHeader);
begin
  FHeader.Assign(AValue);
end;

procedure TNavView.FlyoutItemPick(ASender: TObject; AItem: TNavItem);
begin
  SelectLeafItem(AItem);
end;

function TNavView.FooterRowIndexAtY(AY: Integer): Integer;
begin
  Result := -1;

  var LStripRect := FooterStripRect;
  if (LStripRect.Height <= 0) or (AY < LStripRect.Top) or (AY >= LStripRect.Bottom) then
  begin
    Exit;
  end;

  var LFooterY := AY - LStripRect.Top;
  for var I := 0 to FVisualFooter.Count - 1 do
  begin
    var LRow := FVisualFooter[I];
    if (LFooterY >= LRow.Y) and (LFooterY < LRow.Y + LRow.H) then
    begin
      Result := I;
      Break;
    end;
  end;
end;

function TNavView.FooterStripRect: TRect;
begin
  Result := ContentRect;
  Result.Top := Result.Bottom - FFooterHeight;
end;

function TNavView.HeaderHamburgerRect: TRect;
begin
  var LSize := EffectiveHeaderHeight;

  Result := Rect(0, 0, LSize, LSize);
end;

function TNavView.HeaderSearchBoxRect: TRect;
begin
  Result := Rect(0, 0, 0, 0);

  if not (FShowSearch and FShowHeader and (FDisplayMode <> nvmCompact)) then
  begin
    Exit;
  end;

  var LMargin := MulDiv(NAV_SEARCH_MARGIN, CurrentPPI, 96);
  var LSearchHeight := MulDiv(NAV_SEARCH_HEIGHT, CurrentPPI, 96);
  // 햄버거를 숨기면 그 자리까지 검색창이 차지한다.
  var LLeft := LMargin;
  if FHeader.ShowHamburger then
  begin
    LLeft := HeaderHamburgerRect.Right + LMargin;
  end;
  var LTop := (FHeaderHeight - LSearchHeight) div 2;

  if Width - LMargin <= LLeft then
  begin
    Exit;
  end;

  Result := Rect(LLeft, LTop, Width - LMargin, LTop + LSearchHeight);
end;

procedure TNavView.LayoutSearchBox;
begin
  if not Assigned(FSearchBox) then
  begin
    Exit;
  end;

  var LRect := HeaderSearchBoxRect;
  if LRect.Right > LRect.Left then
  begin
    FSearchBox.Visible := True;
    FSearchBox.SetBounds(LRect.Left, LRect.Top, LRect.Width, LRect.Height);
    // 입력칸 모양(입력 배경 + 얇은 테두리, 돋보기는 오른쪽) — 포커스가 있든 없든 같다.
    FSearchBox.FillOnFocusOnly := False;
    FSearchBox.BackColor := Theme('input.bg');
    FSearchBox.IconAtRight := True;
  end
  else
  begin
    FSearchBox.Visible := False;
  end;
end;

function TNavView.IsFilterActive: Boolean;
begin
  Result := Length(Trim(FSearchText)) >= FSearchMinChars;
end;

function TNavView.IsVisuallyExpanded(AItem: TNavItem): Boolean;
begin
  if FAnimItem = AItem then
  begin
    // reveal 애니 진행 중 — 콘텐츠 reveal 방향(FAnimExpanding)을 즉시 반영해 chevron 이 애니
    // 시작 순간부터 콘텐츠와 같은 방향을 가리키게 한다(접힘 완료까지 기다리지 않음).
    Result := FAnimExpanding;
  end
  else
  begin
    Result := not AItem.Collapsed;
  end;
end;

function TNavView.ScrollViewportRect: TRect;
begin
  Result := ContentRect;
  Result.Top := EffectiveHeaderHeight;
  Result.Bottom := Result.Bottom - FFooterHeight;
end;

function TNavView.ScrollArrowUpRect: TRect;
begin
  var LArrowHeight := MulDiv(NAV_SCROLL_ARROW_HEIGHT, CurrentPPI, 96);
  var LTop := EffectiveHeaderHeight;

  Result := Rect(0, LTop, ScrollArrowZoneRight, LTop + LArrowHeight);
end;

function TNavView.ScrollArrowDownRect: TRect;
begin
  var LArrowHeight := MulDiv(NAV_SCROLL_ARROW_HEIGHT, CurrentPPI, 96);
  var LBottom := Height - FFooterHeight;

  Result := Rect(0, LBottom - LArrowHeight, ScrollArrowZoneRight, LBottom);
end;

function TNavView.ScrollArrowZoneRight: Integer;
begin
  { 스크롤 페이드 존의 우측 한계 — 스크롤바 띠는 침범하지 않는다.
    페이드는 스크롤바보다 나중에 그려지므로 Width 까지 덮으면 스크롤바 상·하단
    (화살표·썸 끝)이 nav.bg 로 덧칠돼 흐려진다. }
  Result := Width;

  if not HasVScroll then
  begin
    Exit;
  end;

  // 확장 폭으로 비켜 둔다 — 호버하면 띠가 안쪽으로 넓어지므로 얇은 폭만 비키면 넓어진
  // 띠의 화살표를 다시 덧칠한다.
  Result := ScrollBarBoundsRect.Right - TScrollBarRenderer.ExpandedThickness(CurrentPPI);
  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TNavView.ScrollBarBoundsRect: TRect;
begin
  Result := ScrollViewportRect;

  // 우측 리사이즈 그립이 활성 상태(Resizable + Expanded)면 스크롤바 트랙 우측을 그립 시작
  // 위치까지 좁혀 두 히트/렌더 영역이 겹치지 않게 한다(그립이 스크롤바 바깥쪽에 위치).
  var LGripRect := ResizeGripRect;
  if LGripRect.Right > LGripRect.Left then
  begin
    Result.Right := LGripRect.Left;
  end;
end;

procedure TNavView.Scrolled;
begin
  inherited;

  UpdateScrollArrows;
end;

procedure TNavView.UpdateScrollArrows;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LViewportHeight := ScrollViewportRect.Height;
  var LHasOverflow := ContentHeight > LViewportHeight;
  var LMaxScrollTop := Max(0, ContentHeight - LViewportHeight);

  var LShowUp := LHasOverflow and (ScrollTop > 0);
  var LShowDown := LHasOverflow and (ScrollTop < LMaxScrollTop);

  if (LShowUp <> FShowScrollUpArrow) or (LShowDown <> FShowScrollDownArrow) then
  begin
    FShowScrollUpArrow := LShowUp;
    FShowScrollDownArrow := LShowDown;
    Invalidate;
  end;

  // 화살표가 사라진 방향으로 호버 연속 스크롤 중이었다면(예: 스크롤 끝에 도달) 타이머를 정리한다.
  if FScrollHoldTimerId = NAV_TIMER_HOLD_UP then
  begin
    if not FShowScrollUpArrow then
    begin
      KillScrollHoldTimer;
    end;
  end
  else
  if FScrollHoldTimerId = NAV_TIMER_HOLD_DOWN then
  begin
    if not FShowScrollDownArrow then
    begin
      KillScrollHoldTimer;
    end;
  end;
end;

procedure TNavView.Rebuild;
begin
  // 외부 트리거(SetItems/ApplyFilter/DisplayMode 변경/DPI 변경 등)로 진행 중이던 reveal 애니가
  // 무효화될 수 있다(FAnimItem 이 가리키던 항목이 해제되거나 FAnimBlockH/Top 이 옛 배치를 가리킴).
  // 안전하게 정지(콜백 없음)하고 애니 없이 이 Rebuild 결과로 확정한다.
  if FAnimItem <> nil then
  begin
    TAnimate.Stop(Self);

    FAnimItem := nil;
  end;

  { 보이는 행이 달라진다 — 키보드 자리는 번호가 아니라 항목을 따라간다. 번호로 두면 숨긴 항목의 표시가 그 자리로 올라온
    다른 항목에 남는다. 항목은 이미 해제됐을 수 있어 같은 것인지만 견준다. }
  var LKeyItem: TNavItem := nil;
  if (FKeyIndex >= 0) and (FKeyIndex < FVisual.Count) then
  begin
    LKeyItem := FVisual[FKeyIndex].Item;
  end;

  FKeyIndex := -1;
  FVisual.Clear;
  FVisualFooter.Clear;

  // Footer 는 스크롤 콘텐츠에서 분리된 하단 고정 스트립이다 — 검색 필터를 적용하지 않고
  // (AApplyFilter=False) 항상 전체를 표시하며, 높이(FFooterHeight)를 먼저 확정해야 이어지는
  // SetContentSize/UpdateScrollArrows 가 참조하는 ScrollViewportRect(하단이 이 높이만큼 줄어듦)가
  // 올바르게 계산된다.
  // 항목을 가장자리에서 띄웠으면(ItemInset) 목록의 위아래도 같은 만큼 띄운다.
  var LRoom := MulDiv(FItemInset, CurrentPPI, 96);
  var LFooterY := LRoom;
  AppendVisualList(FFooterItems, LFooterY, FVisualFooter, False);
  FFooterHeight := if FVisualFooter.Count > 0 then LFooterY + LRoom else 0;

  var LY := LRoom;
  AppendVisualList(FItems, LY, FVisual, True);
  if Assigned(LKeyItem) then
  begin
    for var I := 0 to FVisual.Count - 1 do
    begin
      if (FVisual[I].Item = LKeyItem) and KeyRowSelectable(I) then
      begin
        FKeyIndex := I;
        Break;
      end;
    end;
  end;

  Inc(LY, LRoom);

  SetContentSize(Width, LY);
  UpdateScrollArrows;
  Invalidate;
end;

procedure TNavView.ApplyFilter;
begin
  // 필터 상태(FSearchText/SearchMinChars)는 AppendVisualList 가 직접 참조하므로,
  // 여기서는 표시 목록을 다시 만드는 것으로 충분하다.
  Rebuild;
end;

{ 항목 트리를 평평하게 훑는다(자기 자신 → 서브 항목). Key 가 빈 항목은 건너뛴다. }
procedure NavCollectCollapsed(AItems: TNavItems; AList: TJsonArray);
begin
  if not Assigned(AItems) then
  begin
    Exit;
  end;

  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if (LItem.Key <> '') and LItem.Collapsed then
    begin
      AList.Add(LItem.Key);
    end;

    NavCollectCollapsed(LItem.SubItems, AList);
  end;
end;

{ 저장된 접힘 키 집합을 적용한다. 목록에 없으면 펼침 — 저장이 접힘만 담기 때문이다. }
procedure NavApplyCollapsed(AItems: TNavItems; AKeys: TStringList);
begin
  if not Assigned(AItems) then
  begin
    Exit;
  end;

  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if LItem.Key <> '' then
    begin
      LItem.Collapsed := AKeys.IndexOf(LItem.Key) >= 0;
    end;

    NavApplyCollapsed(LItem.SubItems, AKeys);
  end;
end;

function TNavView.SaveLayout: string;
begin
  { 주의: JSON 은 이 유닛이 이미 쓰는 System.Json 으로 다룬다 — System.JSON 을 함께 uses 하면
    TJsonObject 라는 <b>같은 이름</b>이 둘이 되어 나중에 적은 쪽이 앞의 것을 가린다. }
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['v'] := 1;
    LRoot.S['selected'] := FSelectedKey;
    LRoot.I['mode'] := Ord(FDisplayMode);

    { 접힌 것만 담는다 — 펼침이 기본이라 목록이 짧아지고, 새로 생긴 항목은 자연히 펼침이 된다. }
    var LCollapsed := LRoot.A['collapsed'];
    NavCollectCollapsed(FItems, LCollapsed);
    NavCollectCollapsed(FFooterItems, LCollapsed);

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TNavView.LoadLayout(const AJson: string);
begin
  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  var LBase: TJsonBaseObject;
  try
    LBase := TJsonBaseObject.Parse(AJson);
  except
    on E: EJsonException do
    begin
      { 설정 파일이 손상됐을 뿐이다 — 배치만 못 되돌리고 나머지는 그대로 쓴다. }
      TLog.Instance.Warn(SRes(@SNavViewLayoutJsonReadFailedFormat, [E.Message]), 'UI');

      Exit;
    end;
  end;

  if not (LBase is TJsonObject) then
  begin
    LBase.Free;

    Exit;
  end;

  var LRoot := TJsonObject(LBase);
  try
    if LRoot.Contains('collapsed') then
    begin
      var LKeys := TStringList.Create;
      try
        LKeys.CaseSensitive := False;

        var LArr := LRoot.A['collapsed'];
        for var I := 0 to LArr.Count - 1 do
        begin
          var LKey := LArr.S[I];
          if LKey <> '' then
          begin
            LKeys.Add(LKey);
          end;
        end;

        NavApplyCollapsed(FItems, LKeys);
        NavApplyCollapsed(FFooterItems, LKeys);
      finally
        LKeys.Free;
      end;
    end;

    if LRoot.Contains('mode') then
    begin
      var LMode := LRoot.I['mode'];
      if (LMode >= Ord(Low(TNavDisplayMode))) and (LMode <= Ord(High(TNavDisplayMode))) then
      begin
        DisplayMode := TNavDisplayMode(LMode);
      end;
    end;

    if LRoot.Contains('selected') then
    begin
      SelectedKey := LRoot.S['selected'];
    end;
  finally
    LRoot.Free;
  end;

  Rebuild;
end;

procedure TNavView.ToggleCompact;
begin
  if FDisplayMode = nvmCompact then
  begin
    SetDisplayMode(nvmExpanded);
  end
  else
  begin
    SetDisplayMode(nvmCompact);
  end;
end;

procedure TNavView.SetFooterItemsColl(AValue: TNavItems);
begin
  FFooterItems.Assign(AValue);
  Rebuild;
end;

function TNavView.IsItemsStored: Boolean;
begin
  Result := FItems.Count > 0;
end;

function TNavView.IsFooterItemsStored: Boolean;
begin
  Result := FFooterItems.Count > 0;
end;

procedure TNavView.SetItemsColl(AValue: TNavItems);
begin
  FItems.Assign(AValue);
  Rebuild;
end;

function TNavView.DefToItem(const ADef: TNavItemDef; ATarget: TNavItems): TNavItem;
begin
  Result := ATarget.Add;
  Result.Kind := ADef.Kind;
  Result.Key := ADef.Key;
  Result.Caption := ADef.Caption;
  Result.IconName := ADef.IconName;
  Result.Badge := ADef.Badge;
  Result.Shortcut := ADef.Shortcut;
  Result.Enabled := ADef.Enabled;
  Result.Visible := ADef.Visible;
  Result.Collapsed := ADef.Collapsed;
  Result.Tag := ADef.Tag;
  Result.UserData := ADef.UserData;

  for var LSubDef in ADef.SubItems do
  begin
    DefToItem(LSubDef, Result.SubItems);
  end;
end;

procedure TNavView.SetFooterItems(const ADefs: array of TNavItemDef);
begin
  FFooterItems.Clear;

  for var LDef in ADefs do
  begin
    DefToItem(LDef, FFooterItems);
  end;

  Rebuild;
end;

procedure TNavView.SetItems(const ADefs: array of TNavItemDef);
begin
  FItems.Clear;

  for var LDef in ADefs do
  begin
    DefToItem(LDef, FItems);
  end;

  Rebuild;
end;

procedure TNavView.JsonToItems(AArr: TJsonArray; ATarget: TNavItems);
begin
  if not Assigned(AArr) then
  begin
    Exit;
  end;

  for var I := 0 to AArr.Count - 1 do
  begin
    var LObj := AArr.O[I];

    if not Assigned(LObj) then
    begin
      Continue;
    end;

    var LItem := ATarget.Add;
    try
      LItem.Kind := TNavItemKind.FromString(LObj.S['kind']);
      LItem.Key := LObj.S['key'];
      LItem.Caption := LObj.S['caption'];
      LItem.IconName := LObj.S['icon'];
      LItem.Badge := LObj.S['badge'];
      LItem.MenuId := LObj.S['menuId'];
      LItem.Tag := LObj.I['tag'];

      if LObj.Contains('enabled') then
      begin
        LItem.Enabled := LObj.B['enabled'];
      end
      else
      begin
        LItem.Enabled := True;
      end;

      if LObj.Contains('visible') then
      begin
        LItem.Visible := LObj.B['visible'];
      end
      else
      begin
        LItem.Visible := True;
      end;

      LItem.Collapsed := LObj.B['collapsed'];

      if LObj.Contains('userData') and Assigned(LObj.O['userData']) then
      begin
        LItem.UserData := LObj.O['userData'];
      end;

      if LObj.Contains('items') then
      begin
        JsonToItems(LObj.A['items'], LItem.SubItems);
      end;
    except
      { 주의: TCollectionItem 은 태어날 때부터 컬렉션 소유다 — 실패하면 <b>지운다</b>
        ("성공한 뒤에 옮기는" 방식은 성립하지 않는다). }
      LItem.Free;
      raise;
    end;
  end;
end;

procedure TNavView.LoadFromJsonObject(const ADoc: TJsonObject);
begin
  if not Assigned(ADoc) then
  begin
    Exit;
  end;

  { 파싱이 실패해도 화면 목록이 반쯤 바뀌어 있으면 안 된다 — 임시 컬렉션에 다 채운 뒤
    한 번에 옮긴다. 주인 없는(owner=nil) 컬렉션이라 폼 디자이너와 무관하다. }
  var LNewItems := TNavItems.Create(nil);
  var LNewFooter := TNavItems.Create(nil);
  try
    if ADoc.Contains('items') then
    begin
      JsonToItems(ADoc.A['items'], LNewItems);
    end;

    if ADoc.Contains('footer') then
    begin
      JsonToItems(ADoc.A['footer'], LNewFooter);
    end;
  except
    LNewItems.Free;
    LNewFooter.Free;
    raise;
  end;

  // 여기부터는 실패하지 않음 — 기존 목록을 새 목록으로 원자적 교체
  try
    FItems.Assign(LNewItems);
    FFooterItems.Assign(LNewFooter);
  finally
    LNewItems.Free;
    LNewFooter.Free;
  end;

  Rebuild;
end;

procedure TNavView.LoadFromJSON(const AJson: string);
begin
  var LBase := TJsonObject.Parse(AJson);
  try
    if not (LBase is TJsonObject) then
    begin
      raise ENavViewError.Create(SRes(@SNavViewLoadFromJsonRootNotObject));
    end;

    LoadFromJsonObject(TJsonObject(LBase));
  finally
    LBase.Free;
  end;
end;

procedure TNavView.LoadFromJSON(const AStream: TStream);
begin
  var LBase := TJsonObject.ParseFromStream(AStream);
  try
    if not (LBase is TJsonObject) then
    begin
      raise ENavViewError.Create(SRes(@SNavViewLoadFromJsonRootNotObject));
    end;

    LoadFromJsonObject(TJsonObject(LBase));
  finally
    LBase.Free;
  end;
end;

procedure TNavView.LoadFromJSON(const AJsonObject: TJsonObject);
begin
  if not Assigned(AJsonObject) then
  begin
    Exit;
  end;

  LoadFromJsonObject(AJsonObject);   // 호출측 소유 — Free 하지 않는다
end;

procedure TNavView.LoadFromJSONFile(const AFileName: string);
begin
  LoadFromJSON(TFile.ReadAllText(AFileName, TEncoding.UTF8));
end;

procedure TNavView.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  // 물리 픽셀로 보관하는 자체 메트릭을 새 배율로 재계산(CompactWidth/MinWidth/MaxWidth 는
  // 96DPI 논리값으로 보관되어 사용 시점에 MulDiv 하므로 여기서 재계산하지 않는다).
  FHeaderHeight := MulDiv(FHeaderHeight, M, D);
  if FSavedWidth > 0 then
  begin
    FSavedWidth := MulDiv(FSavedWidth, M, D);
  end;

  inherited;

  // FVisual 의 행 Y/H 와 ContentHeight 는 Rebuild 시점의 PPI 로 고정된 값이라, DPI 변경 후
  // 다음 Rebuild 트리거 전까지 새 배율과 어긋난다. 여기서 즉시 재구성해 본문 지오메트리를 맞춘다.
  Rebuild;

  // 헤더 검색 자식의 위치·크기도 96DPI 논리값 기반이라 새 배율로 다시 맞춰야 한다.
  LayoutSearchBox;
end;

procedure TNavView.Resize;
begin
  inherited;

  // 행 지오메트리는 컨트롤 크기와 무관하므로(행 높이=Kind·PPI, 라벨 말줄임은 Paint 가 계산)
  // Resize 에서 Rebuild 는 불필요하다. 뷰포트 높이 변화에 따른 오버플로/화살표 표시만 갱신한다.
  // (DPI 변경 시 행 높이 재계산은 ChangeScale 의 Rebuild 가 담당.)
  UpdateScrollArrows;

  // 헤더 검색 자식의 폭이 Width 에 의존하므로(HeaderSearchBoxRect) 폭 변경 시 다시 배치한다.
  LayoutSearchBox;
  Invalidate;
end;

function TNavView.ResizeGripRect: TRect;
begin
  Result := Rect(0, 0, 0, 0);

  if not (FResizable and (FDisplayMode = nvmExpanded)) then
  begin
    Exit;
  end;

  var LGripWidth := MulDiv(NAV_RESIZE_GRIP_WIDTH, CurrentPPI, 96);

  Result := Rect(Width - LGripWidth, 0, Width, Height);
end;

function TNavView.KeepsFontOffsets: Boolean;
begin
  { 보조 글자(Font.Size - 1 등)가 있다 — 스타일의 크기가 와도 본문과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

procedure TNavView.Paint;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  InitD2D;
  if (D2D <> nil) and D2D.BeginDraw(Canvas.Handle, ClientRect) then
  begin
    try
      { 주의: 배율까지 함께 세운다 — BeginD2DPaint 를 거치지 않아 글꼴만 세우면 캔버스 PPI 가
        만든 순간의 값에 굳는다(Vcl.TreeView.Paint 의 같은 줄). }
      PrepareCanvasFont;

      // 배경 — 라운드 테두리를 쓰면 배경도 라운드로 채운다. 사각으로 채우면 반지름
      // 바깥 모서리까지 nav.bg 가 덮어 둥근 테두리가 지워진 것처럼 보인다
      // (TCustomContainer.DrawContainerFrame 과 동일한 처리).
      var LNavBT := BorderThickness;
      var LNavRadius := 0;
      if Border.Visible and (Border.Shape = bscRounded) then
      begin
        LNavRadius := MulDiv(Border.CornerRadius, CurrentPPI, 96);
      end;

      { 본체 배경(nav.bg) — 이 Paint 안의 다른 지점(모서리 재도장·풋터 스트립)도 같은
        값을 쓰므로 1회만 해석해 재사용한다. }
      var LNavBg: TColor;
      ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('nav.bg'), LNavBg);

      if LNavRadius > 0 then
      begin
        D2D.Clear(ParentBgColor);
        D2D.FillRoundRect(ClientRect, LNavRadius, LNavBg);
      end
      else
      begin
        D2D.Clear(LNavBg);
      end;

      { 주의: 모서리 정리에 PushLayer 를 쓰면 안 된다 — D2D 레이어는 알파를 가진 중간 표면이라
        그 안에 그려지는 ClearType 텍스트가 깨져 항목 글자가 통째로 바래 보인다
        (Vcl.Direct2D 의 TTextAntialias 주석 참조). 대신 콘텐츠를 다 그린 뒤
        모서리 사각만 다시 칠하는 방식을 쓴다(아래 RepaintRoundCorners). }

      var LEffHdr := EffectiveHeaderHeight;

      if FShowHeader then
      begin
        // 헤더 영역은 테두리 안쪽으로 인셋한다. Rect(0,0,Width,..) 로 그리면
        // 헤더 배경이 테두리 위를 덮는다. 높이도 EffectiveHeaderHeight(Header.Height 반영)를
        // 써야 Header.Height 지정 시 배경과 행 시작 위치가 어긋나지 않는다.
        PaintHeader(D2D, Rect(LNavBT, LNavBT, Width - LNavBT, LEffHdr));
      end;

      if FVisual.Count > 0 then
      begin
        D2D.PushClip(ScrollViewportRect);

        // reveal 애니 진행 중이면(FAnimItem<>nil) 자식 블록 영역·아직 가려진 높이를 미리 계산해
        // 둔다 — 블록 내부 행은 [블록 상단, 블록 상단+드러난 높이] 로 클립하고, 블록 아래 행은
        // 가려진 높이만큼 위로 당겨 그린다(SetContentSize 트윈은 UpdateAnimContentSize 가 담당).
        var LAnimActive := FAnimItem <> nil;
        var LAnimBlockTop := 0;
        var LAnimBlockBottom := 0;
        var LAnimHiddenPx := 0;
        var LAnimClipBottom := 0;

        if LAnimActive then
        begin
          LAnimBlockTop := FAnimBlockTop;
          LAnimBlockBottom := FAnimBlockTop + FAnimBlockH;
          LAnimHiddenPx := FAnimBlockH - Round(FAnimProgress * FAnimBlockH);
          LAnimClipBottom := LAnimBlockTop - ScrollTop + LEffHdr + (FAnimBlockH - LAnimHiddenPx);
        end;

        for var I := 0 to FVisual.Count - 1 do
        begin
          var LRow := FVisual[I];
          var LRowY := LRow.Y - ScrollTop + LEffHdr;
          var LClipReveal := False;

          if LAnimActive then
          begin
            if (LRow.Y >= LAnimBlockTop) and (LRow.Y < LAnimBlockBottom) then
            begin
              // 블록 내부 행 — 아직 전혀 드러나지 않았으면 건너뛰고, 아니면 클립해 그린다.
              if LAnimClipBottom <= LRowY then
              begin
                Continue;
              end;

              LClipReveal := True;
            end
            else
            if LRow.Y >= LAnimBlockBottom then
            begin
              // 블록 아래 행 — 아직 덜 펼쳐진 만큼 위로 당겨 그린다.
              LRowY := LRowY - LAnimHiddenPx;
            end;
          end;

          if LRowY + LRow.H < LEffHdr then
          begin
            Continue;
          end;
          if LRowY > Height then
          begin
            Break;
          end;

          if LClipReveal then
          begin
            D2D.PushClip(Rect(0, LRowY, Width, Min(LRowY + LRow.H, LAnimClipBottom)));
          end;

          { 주의: 키보드 포커스 표시 — 마우스 호버와 <b>구분되어야 한다</b>. 호버는
            "가리키는 중", 포커스는 "Enter 를 누르면 이것이 실행된다" 로 뜻이 다르다.
            포커스가 어디 있는지 보이지 않으면 화살표를 눌러도 무엇이 움직이는지 알 수 없다.
            주의: <b>테두리를 그리지 않는다</b> — 점선 사각형은 선택 배경 위에
            겹쳐 그려져 <b>항목이 두 겹으로</b> 보인다. 대신 <b>선택 배경을 옅게</b> 깐다:
            호버(더 옅다)보다 진하고 선택(불투명)보다 옅어 셋이 눈으로 갈린다.
            주의: 이미 선택된 행이면 덧그리지 않는다 — 선택 배경이 이미 그 자리를 말하고 있고,
            겹쳐 칠하면 그 행만 색이 짙어져 <b>다른 상태처럼</b> 보인다.
            주의: 행보다 먼저 그린다 — 뒤에 덮으면 글자까지 흐려진다. }
          if (I = FKeyIndex) and Focused and
            ((LRow.Item.Key = '') or (LRow.Item.Key <> FSelectedKey)) then
          begin
            var LFocusBg: TColor;
            ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg,
              Theme('nav.item.selected.bg'), LFocusBg);
            D2D.FillRoundRect(ItemFrame(LRowY, LRow.H), MulDiv(FItemRadius, CurrentPPI, 96), LFocusBg, 0.45);
          end;

          case LRow.Item.Kind of
            nikGroupHeader:
            begin
              PaintGroupHeaderRow(D2D, LRow, LRowY);
            end;

            nikSeparator:
            begin
              PaintSeparatorRow(D2D, LRow, LRowY);
            end;

          else
            begin
              var LSelected := (LRow.Item.Key <> '') and (LRow.Item.Key = FSelectedKey);

              PaintItemRow(D2D, LRow, LRowY, LSelected, PartHoverAlpha(I));
            end;
          end;

          if LClipReveal then
          begin
            D2D.PopClip;
          end;
        end;

        D2D.PopClip;
      end;

      // 세로 스크롤바(베이스 TScrollControl 오버레이, 오버플로 시에만·hover 시에만 표시)를 먼저
      // 그리고, 상·하 인텔리전트 화살표는 그 위에 겹쳐 그린다 — 화살표 존(상·하 가장자리 폭 전체)과
      // 스크롤바 트랙(우측 세로)이 겹치는 구간에서는 화살표가 우선해 보조 인디케이터로 남는다.
      // 휠/드래그/키 스크롤 로직은 베이스 그대로이며 SetContentSize/MouseDown/MouseMove/
      // DoMouseWheel 경유로 뷰포트가 계속 동기화된다.
      PaintScrollBars(D2D);

      if FShowScrollUpArrow then
      begin
        PaintScrollArrow(D2D, ScrollArrowUpRect, True);
      end;

      if FShowScrollDownArrow then
      begin
        PaintScrollArrow(D2D, ScrollArrowDownRect, False);
      end;

      // 하단 고정 Footer 스트립 — 헤더와 대칭으로 스크롤·화살표와 무관하게 항상 최상단에 그린다.
      if FVisualFooter.Count > 0 then
      begin
        PaintFooterStrip(D2D);
      end;

      // 우측 리사이즈 드래그 중 시각 피드백 — 그립 가장자리에 세로 전체 강조 막대(맨 마지막에 그려
      // 다른 모든 레이어 위에 겹친다). MouseMove 의 드래그 중 Width 변경이 매 프레임 재도장을
      // 유발하므로 별도 무효화가 필요 없고, MouseUp/WMCaptureChanged/CMCancelMode 로 FResizing 이
      // False 가 되는 즉시(다음 Paint 에서) 자동으로 사라진다.
      if FResizing then
      begin
        var LBarWidth := MulDiv(NAV_RESIZE_BAR_WIDTH, CurrentPPI, 96);
        D2D.FillRect(Rect(Width - LBarWidth, 0, Width, Height), Theme('nav.resize.bar'));
      end;

      { 라운드 모서리 복원 — 행 배경·스크롤바·푸터가 사각으로 채워지며 반지름 바깥
        모서리를 덮었을 수 있다. 해당 모서리 사각 안에서만 부모색으로 지우고 본체
        라운드 배경을 다시 칠해 곡선을 되살린다(클립은 축정렬 사각이라 텍스트 품질에
        영향이 없다).
        상단 두 모서리는 헤더가 자기 라운드로 이미 처리하므로 헤더가 없을 때만 손댄다.
        주의: 배경색은 위에서 이미 해석한 LNavBg 를 그대로 재사용(값이 같아야 이음매가 안 생긴다). }
      if LNavRadius > 0 then
      begin
        var LCorners: TArray<TRect>;
        if FShowHeader then
        begin
          SetLength(LCorners, 2);
        end
        else
        begin
          SetLength(LCorners, 4);
          LCorners[2] := Rect(0, 0, LNavRadius, LNavRadius);
          LCorners[3] := Rect(Width - LNavRadius, 0, Width, LNavRadius);
        end;

        LCorners[0] := Rect(0, Height - LNavRadius, LNavRadius, Height);
        LCorners[1] := Rect(Width - LNavRadius, Height - LNavRadius, Width, Height);

        for var LCorner in LCorners do
        begin
          D2D.PushClip(LCorner);
          D2D.FillRect(LCorner, ParentBgColor);
          D2D.FillRoundRect(ClientRect, LNavRadius, LNavBg);
          D2D.PopClip;
        end;
      end;

      // 테두리 — 모든 레이어 위에 마지막으로 그린다(행/스크롤바가 덮지 않도록).
      // Border.Visible 기본값이 False 라 켜지 않으면 기존과 동일하다.
      // (기본 인자 ssNormal — Vcl.Style 을 interface uses 에 끌어들이지 않기 위해 인자 생략)
      DrawBorder;
      // 한 변만 긋는 선(BorderEdges) — 사이드바는 보통 본문 쪽 한 변만 쓴다. 접힌 상태(nvmCompact)도 이 길을 지난다.
      DrawBorderEdges;
    finally
      D2D.EndDraw;
    end;
  end;

end;

procedure TNavView.PaintCompactItemRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer;
  ASelected: Boolean; AHoverAlpha: Single);
begin
  var LIconSize := MulDiv(NAV_ICON_SIZE, CurrentPPI, 96);
  var LSelRadius := MulDiv(FItemRadius, CurrentPPI, 96);
  var LSelRect := ItemFrame(AY, ARow.H);

  { ::item 부분 — 기본(ssNormal) fg 는 selected/hover 분기에서도 같은 값을 쓰므로
    항상 1회 해석해 공유하고, selected/hover 는 필요할 때만 추가 해석한다. }
  var LItemNormStyle := ResolvedPartStyle('item', ssNormal);

  var LIconColor: TColor;
  if ASelected then
  begin
    var LSelBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('nav.item.selected.bg'), LSelBg);
    AD2D.FillRoundRect(LSelRect, LSelRadius, LSelBg);
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Fg, Theme('nav.item.selected.fg'), LIconColor);
  end
  else
  begin
    { hover 배경은 진행률만큼 차오르고 빠진다 — "지금 hover 인가"로 보면 마우스가 이미
      빠져나간 행을 그릴 수 없어 빠지는 전환이 사라진다. }
    if AHoverAlpha > 0.001 then
    begin
      var LHoverBg: TColor;
      ResolveStyleColor(ResolvedPartStyle('item', ssHover).Bg, Theme('nav.item.hover.bg'), LHoverBg);
      AD2D.FillRoundRect(LSelRect, LSelRadius, LHoverBg, AHoverAlpha);
    end;

    ResolveStyleColor(LItemNormStyle.Fg, Theme('nav.item.fg'), LIconColor);
  end;

  if ARow.Item.IconName = '' then
  begin
    Exit;
  end;

  // Compact 폭 전체 기준으로 아이콘을 가운데 정렬한다(서브 항목 depth 는 무시 — 좁은 아이콘
  // 레일에서는 들여쓰기가 의미를 갖지 못한다).
  var LIconX := (Width - LIconSize) div 2;
  var LIconY := AY + (ARow.H - LIconSize) div 2;

  DrawItemIcon(ARow.Item, AD2D, LIconX, LIconY, LIconSize, LIconColor);

  // 배지는 텍스트 대신 아이콘 우상단의 작은 점(dot)으로 축약한다. ::chip 부분 재사용
  // (전체 배지와 같은 개념 — 우측 배지 관용구).
  if ARow.Item.Badge <> '' then
  begin
    var LDotSize := MulDiv(NAV_BADGE_DOT_SIZE, CurrentPPI, 96);
    var LDotRect := Rect(LIconX + LIconSize - LDotSize div 2, LIconY - LDotSize div 2,
      LIconX + LIconSize + LDotSize div 2, LIconY + LDotSize div 2);

    var LBadgeBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('chip', ssNormal).Bg, Theme('nav.badge.bg'), LBadgeBg);
    AD2D.FillRoundRect(LDotRect, LDotSize div 2, LBadgeBg);
  end;
end;

procedure TNavView.PaintFooterStrip(AD2D: TD2DCanvas);
begin
  var LRect := FooterStripRect;
  if LRect.Height <= 0 then
  begin
    Exit;
  end;

  var LFooterBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('nav.bg'), LFooterBg);
  AD2D.FillRect(LRect, LFooterBg);

  var LFooterDivider: TColor;
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border.subtle'), LFooterDivider);
  AD2D.DrawHLine(LRect.Left, LRect.Right, LRect.Top, LFooterDivider);

  for var I := 0 to FVisualFooter.Count - 1 do
  begin
    var LRow := FVisualFooter[I];
    var LRowY := LRect.Top + LRow.Y;

    case LRow.Item.Kind of
      nikGroupHeader:
      begin
        PaintGroupHeaderRow(AD2D, LRow, LRowY);
      end;

      nikSeparator:
      begin
        PaintSeparatorRow(AD2D, LRow, LRowY);
      end;

    else
      begin
        var LSelected := (LRow.Item.Key <> '') and (LRow.Item.Key = FSelectedKey);

        PaintItemRow(AD2D, LRow, LRowY, LSelected, PartHoverAlpha(FooterPartId(I)));
      end;
    end;
  end;
end;

procedure TNavView.PaintItemRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer;
  ASelected: Boolean; AHoverAlpha: Single);
begin
  // 방어적 가드 — Paint 는 Kind 별로 PaintGroupHeaderRow/PaintSeparatorRow/PaintItemRow 를
  // 분기 호출하므로 정상 경로에서는 도달하지 않는다.
  if ARow.Item.Kind <> nikItem then
  begin
    Exit;
  end;

  // Compact 모드는 아이콘만 표시(라벨·배지 텍스트·서브 화살표 숨김) — 별도 렌더러로 위임.
  if FDisplayMode = nvmCompact then
  begin
    PaintCompactItemRow(AD2D, ARow, AY, ASelected, AHoverAlpha);
    Exit;
  end;

  var LIconSize := MulDiv(NAV_ICON_SIZE, CurrentPPI, 96);
  var LTextLeft := MulDiv(NAV_TEXT_LEFT + FItemInset, CurrentPPI, 96);
  var LIndent := MulDiv(FIndent, CurrentPPI, 96);
  var LIconTextGap := MulDiv(NAV_ICON_TEXT_GAP, CurrentPPI, 96);
  var LRightPad := MulDiv(NAV_RIGHT_PAD + FItemInset, CurrentPPI, 96);
  var LAccentWidth := MulDiv(NAV_ACCENT_WIDTH, CurrentPPI, 96);
  var LSelRadius := MulDiv(FItemRadius, CurrentPPI, 96);
  var LSelRect := ItemFrame(AY, ARow.H);

  { ::item 부분 — 기본(ssNormal) fg 는 selected/hover 분기에서도 같은 값을 쓰므로
    항상 1회 해석해 공유하고, selected/hover 는 필요할 때만 추가 해석한다(행마다 최대 2회). }
  var LItemNormStyle := ResolvedPartStyle('item', ssNormal);

  var LTextColor: TColor;
  if ASelected then
  begin
    var LSelBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('nav.item.selected.bg'), LSelBg);
    AD2D.FillRoundRect(LSelRect, LSelRadius, LSelBg);
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Fg, Theme('nav.item.selected.fg'), LTextColor);
  end
  else
  begin
    { hover 배경은 진행률만큼 차오르고 빠진다(위 컴팩트 행과 같은 규칙). }
    if AHoverAlpha > 0.001 then
    begin
      var LHoverBg: TColor;
      ResolveStyleColor(ResolvedPartStyle('item', ssHover).Bg, Theme('nav.item.hover.bg'), LHoverBg);
      AD2D.FillRoundRect(LSelRect, LSelRadius, LHoverBg, AHoverAlpha);
    end;

    ResolveStyleColor(LItemNormStyle.Fg, Theme('nav.item.fg'), LTextColor);
  end;

  if ASelected and FShowAccentBar then
  begin
    var LBarLeft := if FItemInset > 0 then LSelRect.Left else 0;
    AD2D.FillRect(Rect(LBarLeft, AY + LSelRadius, LBarLeft + LAccentWidth, AY + ARow.H - LSelRadius), Theme('nav.accent'));
  end;

  var LX := LTextLeft + ARow.Indent * LIndent;

  // 아이콘이 없어도 아이콘 자리를 비운다 — 아이콘 있는 항목과 글자 시작이 맞는다.
  if ARow.Item.IconName <> '' then
  begin
    DrawItemIcon(ARow.Item, AD2D, LX, AY + (ARow.H - LIconSize) div 2, LIconSize, LTextColor);
  end;

  Inc(LX, LIconSize + LIconTextGap);

  // 우측 끝부터 역순으로 배치: 서브 화살표 → 배지 → 라벨. 라벨 말줄임 폭은 이 둘이 차지한
  // 만큼 줄어든다(서로 겹치지 않게).
  var LTextRight := Width - LRightPad;

  if ARow.Item.SubItems.Count > 0 then
  begin
    var LChevSize := MulDiv(NAV_CHEV_SIZE, CurrentPPI, 96);
    var LChevX := LTextRight - LChevSize;
    var LChevY := AY + (ARow.H - LChevSize) div 2;

    // 둘레 없는 꺾쇠를 글자색으로 — 원 테두리형은 메뉴 줄에서 흐려 잘 안 보인다.
    TGlyphs.DrawExpand(AD2D, Rect(LChevX, LChevY, LChevX + LChevSize, LChevY + LChevSize),
      IsVisuallyExpanded(ARow.Item), False, CurrentPPI, egkChevron, LTextColor);

    LTextRight := LChevX - MulDiv(NAV_CHEV_GAP, CurrentPPI, 96);
  end;

  if ARow.Item.Badge <> '' then
  begin
    var LBadgeH := MulDiv(NAV_BADGE_HEIGHT, CurrentPPI, 96);
    var LBadgePadH := MulDiv(NAV_BADGE_PAD_H, CurrentPPI, 96);
    var LBadgeFontSize := Font.Size - 2;
    if LBadgeFontSize < NAV_MIN_FONT_SIZE then
    begin
      LBadgeFontSize := NAV_MIN_FONT_SIZE;
    end;

    AD2D.SetFont(Font.Name, LBadgeFontSize);
    var LBadgeW := AD2D.TextWidth(ARow.Item.Badge) + LBadgePadH * 2;
    if LBadgeW < LBadgeH then
    begin
      LBadgeW := LBadgeH;
    end;

    var LBadgeTop := AY + (ARow.H - LBadgeH) div 2;
    var LBadgeRect := Rect(LTextRight - LBadgeW, LBadgeTop, LTextRight, LBadgeTop + LBadgeH);

    { ::chip 부분 재사용 — 우측 배지 관용구. }
    var LChipStyle := ResolvedPartStyle('chip', ssNormal);
    var LChipBg: TColor;
    ResolveStyleColor(LChipStyle.Bg, Theme('nav.badge.bg'), LChipBg);
    var LChipFg: TColor;
    ResolveStyleColor(LChipStyle.Fg, Theme('nav.badge.fg'), LChipFg);

    AD2D.FillRoundRect(LBadgeRect, LBadgeH div 2, LChipBg);
    AD2D.DrawTextRect(LBadgeRect, ARow.Item.Badge, taCenter, LChipFg, 1.0, 0);
    AD2D.SetFont(Font.Name, Font.Size);

    LTextRight := LBadgeRect.Left - MulDiv(NAV_BADGE_GAP, CurrentPPI, 96);
  end;

  // 단축키는 메뉴·툴팁과 같은 키 캡으로. 폭이 모자라면 라벨보다 먼저 뺀다 — 라벨이 잘리는 일은 단축키 때문에 생기지 않는다.
  if ARow.Item.Shortcut <> '' then
  begin
    var LKeyW := AD2D.MeasureKbdCap(ARow.Item.Shortcut);
    var LKeyGap := MulDiv(NAV_BADGE_GAP * 2, CurrentPPI, 96);
    AD2D.SetFont(Font.Name, Font.Size);
    if LTextRight - LKeyW - LKeyGap - LX >= AD2D.TextWidth(ARow.Item.Caption) then
    begin
      var LKeyBase: TColor;
      ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Bg, Theme('nav.bg'), LKeyBase);
      DrawShortcutText(AD2D, LTextRight - LKeyW, AY + (ARow.H - AD2D.KbdCapHeight) div 2, ARow.Item.Shortcut, LKeyBase);
      AD2D.SetFont(Font.Name, Font.Size);
      LTextRight := LTextRight - LKeyW - LKeyGap;
    end;
  end;

  if LTextRight > LX then
  begin
    var LFilterText := Trim(FSearchText);

    if IsFilterActive and System.StrUtils.ContainsText(ARow.Item.Caption, LFilterText) then
    begin
      // 필터 매칭 라벨은 [앞부분 기본색][매칭 nav.search.match(빨강)][뒷부분 기본색] 구간분할로 그린다.
      var LLabelRect := Rect(LX, AY, LTextRight, AY + ARow.H);
      var LTextH := AD2D.TextHeight('Ag');
      var LTextY := AY + (ARow.H - LTextH) div 2;

      AD2D.PushClip(LLabelRect);
      AD2D.DrawHighlightedText(ARow.Item.Caption, LFilterText, LX, LTextY, LTextColor, Theme('nav.search.match'));
      AD2D.PopClip;
    end
    else
    begin
      AD2D.DrawTextRect(Rect(LX, AY, LTextRight, AY + ARow.H), ARow.Item.Caption, taLeftJustify,
        LTextColor, 1.0, 0, True);
    end;
  end;
end;

procedure TNavView.PaintGroupHeaderRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer);
begin
  // Compact 모드는 라벨을 그릴 폭이 없으므로 얇은 구분선으로 축약한다(구분선 렌더와 동일 규칙).
  if FDisplayMode = nvmCompact then
  begin
    var LInset := MulDiv(NAV_SEP_INSET, CurrentPPI, 96);
    var LLineY := AY + ARow.H div 2;

    var LSepColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border.subtle'), LSepColor);
    AD2D.DrawHLine(LInset, Width - LInset, LLineY, LSepColor);
    Exit;
  end;

  var LChevSize := MulDiv(NAV_CHEV_SIZE, CurrentPPI, 96);
  var LTextLeft := MulDiv(NAV_TEXT_LEFT + FItemInset, CurrentPPI, 96);
  var LChevGap := MulDiv(NAV_CHEV_GAP, CurrentPPI, 96);
  var LRightPad := MulDiv(NAV_RIGHT_PAD + FItemInset, CurrentPPI, 96);
  var LGroupColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('group', ssNormal).Fg, Theme('nav.group.fg'), LGroupColor);

  // 접기 단추는 항목 글자색으로 — 흐린 그룹 글자색이면 단추가 있는 줄 모른다.
  var LToggleColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('nav.item.fg'), LToggleColor);
  var LChevY := AY + (ARow.H - LChevSize) div 2;
  TGlyphs.DrawExpand(AD2D, Rect(LTextLeft, LChevY, LTextLeft + LChevSize, LChevY + LChevSize),
    IsVisuallyExpanded(ARow.Item), False, CurrentPPI, egkChevron, LToggleColor);

  var LTextLeftX := LTextLeft + LChevSize + LChevGap;
  var LTextRight := Width - LRightPad;
  if LTextRight > LTextLeftX then
  begin
    // 섹션 헤더는 항목보다 작은 글자로 구분한다(letter-spacing 은 D2D 텍스트 API 가 지원하지
    // 않아 대문자 변환 + 축소 폰트로 대체).
    var LGroupFontSize := Font.Size - 1;
    if LGroupFontSize < NAV_MIN_FONT_SIZE then
    begin
      LGroupFontSize := NAV_MIN_FONT_SIZE;
    end;

    AD2D.SetFont(Font.Name, LGroupFontSize);
    AD2D.DrawTextRect(Rect(LTextLeftX, AY, LTextRight, AY + ARow.H), UpperCase(ARow.Item.Caption),
      taLeftJustify, LGroupColor, 1.0, 0, True);
    AD2D.SetFont(Font.Name, Font.Size);
  end;
end;

procedure TNavView.PaintHeader(AD2D: TD2DCanvas; const ARect: TRect);
begin
  if ARect.Height <= 0 then
  begin
    Exit;
  end;

  // 배경 — Header.BgColor(프로퍼티, B 축) 우선. clNone 이면 ::header 오버레이(기존 nav.bg
  // 폴백 그대로). Header.Shape=nhsRoundTop 이면 상단 좌우를 Border.CornerRadius 로 둥글게
  // 채운다(라운드 사각 채운 뒤 아래쪽 radius 구간을 사각으로 덮음).
  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);

  var LBg := FHeader.BgColor;
  if LBg = clNone then
  begin
    ResolveStyleColor(LHeaderStyle.Bg, Theme('nav.bg'), LBg);
  end;

  { 헤더는 테두리 안쪽에 그려지므로 반지름도 두께만큼 줄여야 테두리와 동심이 된다
    (같은 반지름을 쓰면 헤더 모서리가 테두리 곡선 밖으로 삐져나온다). }
  var LRadius := 0;
  if (FHeader.Shape = nhsRoundTop) and Border.Visible and (Border.Shape = bscRounded) then
  begin
    LRadius := MulDiv(Border.CornerRadius, CurrentPPI, 96) - BorderThickness;
    if LRadius < 0 then
    begin
      LRadius := 0;
    end;
  end;

  if LRadius > 0 then
  begin
    AD2D.FillRoundRect(ARect, LRadius, LBg);
    if ARect.Bottom - LRadius > ARect.Top then
    begin
      AD2D.FillRect(Rect(ARect.Left, ARect.Bottom - LRadius, ARect.Right, ARect.Bottom), LBg);
    end;
  end
  else
  begin
    AD2D.FillRect(ARect, LBg);
  end;

  // 하단 구분선 — Header.DividerColor(프로퍼티) 우선, clNone 이면 ::separator 오버레이.
  if FHeader.ShowDivider then
  begin
    var LDiv := FHeader.DividerColor;
    if LDiv = clNone then
    begin
      ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border.subtle'), LDiv);
    end;

    AD2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1, LDiv);
  end;

  // 가장 왼쪽 정사각 햄버거 버튼(3줄 아이콘) — Expanded/Compact 전환.
  // Header.IconColor(프로퍼티) 우선, clNone 이면 ::header 오버레이.
  if FHeader.ShowHamburger then
  begin
    var LBtnRect := HeaderHamburgerRect;
    var LBtnIconSize := MulDiv(NAV_HEADER_BTN_ICON_SIZE, CurrentPPI, 96);
    var LBtnIconX := LBtnRect.Left + (LBtnRect.Width - LBtnIconSize) div 2;
    var LBtnIconY := LBtnRect.Top + (LBtnRect.Height - LBtnIconSize) div 2;

    var LIconName := FHeader.IconName;
    if LIconName = '' then
    begin
      LIconName := 'menu';
    end;

    var LIconCol := FHeader.IconColor;
    if LIconCol = clNone then
    begin
      ResolveStyleColor(LHeaderStyle.Fg, Theme('nav.item.fg'), LIconCol);
    end;

    SvgIcons.Draw(LIconName, AD2D, LBtnIconX, LBtnIconY, LBtnIconSize, LIconCol);
  end;

  // 검색창은 더 이상 여기서 그리지 않는다 — FSearchBox(TSearchBox 자식 컨트롤)가 자체적으로
  // 그리고(캐럿·클리어 버튼 포함) LayoutSearchBox 가 위치/표시를 관리한다.
end;

procedure TNavView.PaintSeparatorRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer);
begin
  var LInset := MulDiv(NAV_SEP_INSET, CurrentPPI, 96);
  var LLineY := AY + ARow.H div 2;

  var LSepColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border.subtle'), LSepColor);
  AD2D.DrawHLine(LInset, Width - LInset, LLineY, LSepColor);
end;

procedure TNavView.PaintScrollArrow(AD2D: TD2DCanvas; const ARect: TRect; AUp: Boolean);
begin
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('nav.bg'), LBg);

  { 화살표가 놓이는 가장자리 띠는 배경으로 완전히 덮고, 나머지 앞쪽에서만 옅어진다. 띠까지 비치게 두면 화살표가 그 밑
    항목의 글자와 겹쳐 둘 다 읽히지 않는다. 존 전체를 덮지 않는 것은 걸친 항목 두 줄이 바랜 듯 보이기 때문이다. }
  var LStops: TArray<TGradientStop>;
  SetLength(LStops, 3);
  for var I := 0 to 2 do
  begin
    LStops[I].Color := LBg;
    LStops[I].Alpha := 1.0;
  end;

  LStops[0].Offset := 0.0;
  LStops[2].Offset := 1.0;
  if AUp then
  begin
    LStops[1].Offset := NAV_SCROLL_ARROW_BAND;
    LStops[2].Alpha := 0.0;
  end
  else
  begin
    LStops[0].Alpha := 0.0;
    LStops[1].Offset := 1.0 - NAV_SCROLL_ARROW_BAND;
  end;

  AD2D.FillGradientRectEx(ARect, LStops, 90);   // 90=위→아래 축

  var LChevSize := MulDiv(NAV_SCROLL_ARROW_CHEV_SIZE, CurrentPPI, 96);
  var LChevX := ARect.Left + (ARect.Width - LChevSize) div 2;
  var LBand := Round(ARect.Height * NAV_SCROLL_ARROW_BAND);
  var LChevY := (if AUp then ARect.Top else ARect.Bottom - LBand) + (LBand - LChevSize) div 2;

  var LChevColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('nav.item.fg'), LChevColor);

  if AUp then
  begin
    SvgIcons.Draw('chevron-up', AD2D, LChevX, LChevY, LChevSize, LChevColor);
  end
  else
  begin
    SvgIcons.Draw('chevron-down', AD2D, LChevX, LChevY, LChevSize, LChevColor);
  end;
end;

procedure TNavView.SetAnimateCollapse(const AValue: Boolean);
begin
  FAnimateCollapse := AValue;
end;

{ 선택·호버·키보드 자리의 배경이 채우는 사각 — 테두리 안쪽에서 ItemInset 만큼 띄운다 }
function TNavView.ItemFrame(AY, AHeight: Integer): TRect;
begin
  var LSide := BorderThickness + MulDiv(FItemInset, CurrentPPI, 96);
  var LGap := if FItemInset > 0 then MulDiv(1, CurrentPPI, 96) else 0;
  var LRight := Width - LSide;
  { 띄운 배경은 스크롤 막대 앞에서 끝난다 — 막대가 둥근 오른쪽 모서리를 덮는다 }
  if (FItemInset > 0) and HasVScroll then
  begin
    LRight := Min(LRight, ScrollBarBoundsRect.Right - EffectiveScrollBarWidth - MulDiv(2, CurrentPPI, 96));
  end;

  Result := Rect(LSide, AY + LGap, LRight, AY + AHeight - LGap);
end;

procedure TNavView.SetItemInset(const AValue: Integer);
begin
  var LInset := Max(0, AValue);
  if FItemInset <> LInset then
  begin
    FItemInset := LInset;
    Rebuild;
  end;
end;

procedure TNavView.SetItemRadius(const AValue: Integer);
begin
  var LRadius := Max(0, AValue);
  if FItemRadius <> LRadius then
  begin
    FItemRadius := LRadius;
    Invalidate;
  end;
end;

procedure TNavView.SetIndent(const AValue: Integer);
begin
  if FIndent = AValue then
  begin
    Exit;
  end;

  FIndent := AValue;
  Invalidate;
end;

procedure TNavView.SetCompactWidth(const AValue: Integer);
begin
  if FCompactWidth = AValue then
  begin
    Exit;
  end;

  FCompactWidth := AValue;
  Invalidate;
end;

procedure TNavView.ClearSearchFilter;
begin
  // 이미 필터가 비어 있으면 불필요한 Rebuild 를 피한다 — Compact/ShowSearch/ShowHeader 세 경로가
  // 모두 이 가드에 기대어 무조건 호출해도 안전하다.
  if FSearchText = '' then
  begin
    Exit;
  end;

  FSearchText := '';

  // FSearchBox.Clear 가 텍스트 비우기 + 편집 종료(캐럿·포커스 해제)를 함께 처리한다.
  if Assigned(FSearchBox) then
  begin
    FSearchBox.Clear;
  end;

  Rebuild;
end;

procedure TNavView.SetDisplayMode(const AValue: TNavDisplayMode);
begin
  if FDisplayMode = AValue then
  begin
    Exit;
  end;

  // Compact 를 벗어나면 열려 있던 서브 flyout 팝업을 닫는다 — Expanded 는 flyout 을 쓰지 않는다.
  // (일반적으로는 hamburger 클릭 자체가 팝업을 비활성화시켜 먼저 닫히지만, 프로그램적으로
  // DisplayMode 를 바꾸는 경로까지 방어한다.)
  if (FDisplayMode = nvmCompact) and (FActiveFlyoutPopup <> nil) then
  begin
    TPopupControl(FActiveFlyoutPopup).ClosePopup;
  end;

  // Compact 진입 시 현재 폭을 보관 — Expanded 복귀 시 이 폭으로 되돌린다.
  if AValue = nvmCompact then
  begin
    FSavedWidth := Width;

    // Compact 모드는 검색창 자체가 숨겨지므로 검색어(필터)도 함께 해제한다 — 그렇지 않으면 검색창이
    // 사라진 채 필터만 남아 해제 수단 없이 잠긴 상태가 되고, Expanded 로 복귀해도 잔존한다.
    ClearSearchFilter;
  end;

  FDisplayMode := AValue;

  if AValue = nvmCompact then
  begin
    Width := MulDiv(FCompactWidth, CurrentPPI, 96);
  end
  else
  if AValue = nvmExpanded then
  begin
    if FSavedWidth > 0 then
    begin
      Width := FSavedWidth;
    end
    else
    begin
      Width := MulDiv(FMinWidth, CurrentPPI, 96);
    end;
  end;

  // 헤더(검색창 표시 여부)·항목 렌더(아이콘/라벨 축약)가 모두 DisplayMode 에 의존하므로 재구성.
  Rebuild;

  // 검색 자식의 표시 여부가 DisplayMode(Compact 진입/이탈)에 직접 의존한다.
  LayoutSearchBox;
  DoDisplayModeChange;
end;

procedure TNavView.SetMaxWidth(const AValue: Integer);
begin
  if FMaxWidth = AValue then
  begin
    Exit;
  end;

  FMaxWidth := AValue;
  Invalidate;
end;

procedure TNavView.SetMinWidth(const AValue: Integer);
begin
  if FMinWidth = AValue then
  begin
    Exit;
  end;

  FMinWidth := AValue;
  Invalidate;
end;

procedure TNavView.SetResizable(const AValue: Boolean);
begin
  if FResizable = AValue then
  begin
    Exit;
  end;

  FResizable := AValue;
  Invalidate;
end;

procedure TNavView.DoSearchBoxKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if AKey <> VK_RETURN then
  begin
    Exit;
  end;

  // 필터가 실제로 걸려 있을 때만 필터된 첫 번째 리프를 선택 처리한다(기존 pseudo-input KeyDown 의
  // VK_RETURN 동작과 동일). SearchMinChars 미만 입력에서는 아무 동작도 하지 않는다.
  if IsFilterActive then
  begin
    for var I := 0 to FVisual.Count - 1 do
    begin
      var LItem := FVisual[I].Item;
      if (LItem.Kind = nikItem) and (LItem.SubItems.Count = 0) and LItem.Enabled then
      begin
        SelectLeafItem(LItem);

        // SelectLeafItem 은 SearchText:='' 로 텍스트만 지운다(SetSearchText→FSearchBox.SetText 는
        // 편집 모드를 종료하지 않는 계약). Enter 로 선택했으면 검색창의 편집 모드까지 마저 종료해
        // placeholder 상태로 복귀시킨다 — 마우스 클릭 경로는 MouseDown 의 SetFocus 가 FEdit 를
        // blur 시켜 DoEditExit→SetEditing(False) 로 우연히 정상화되지만, 키보드 Enter 경로는 이
        // 호출 없이는 캐럿이 빈 채로 남는다.
        if Assigned(FSearchBox) then
        begin
          FSearchBox.Clear;
        end;

        Break;
      end;
    end;
  end;

  AKey := 0;
end;

procedure TNavView.DoSearchTextChanged(const AText: string);
begin
  FSearchText := AText;
  ApplyFilter;
end;

procedure TNavView.SetSearchText(const AValue: string);
begin
  if FSearchText = AValue then
  begin
    Exit;
  end;

  FSearchText := AValue;

  // 프로그램적 설정 — FSearchBox.SetText 는 OnTextChanged 를 억제하므로 DoSearchTextChanged 를 통한
  // 재귀 호출(무한루프) 없이 자식의 표시 텍스트만 갱신한다.
  if Assigned(FSearchBox) then
  begin
    FSearchBox.SetText(AValue);
  end;

  ApplyFilter;
  Invalidate;
end;

procedure TNavView.SetSelectedKey(const AValue: string);
begin
  if FSelectedKey = AValue then
  begin
    Exit;
  end;

  FSelectedKey := AValue;

  {
    주의: <b>키보드 포커스 자리를 함께 옮긴다.</b> 안 옮기면 마우스로 다른 항목을 고른 뒤에도
      포커스 테두리가 <b>처음 자리에 남아</b>, 화면에 고른 것이 둘로 보인다.
    주의: 그리고 그 상태에서 ↓ 를 누르면 <b>보고 있는 항목이 아니라 테두리가 있던 자리에서</b>
     한 칸 내려가, 선택이 엉뚱한 데로 튄다. 보이는 어긋남보다 이쪽이 더 나쁘다.
    주의: 포커스가 없을 때(<c>FKeyIndex</c> = -1)는 그대로 둔다 — 포커스를 받을 때
     <c>DoEnter</c> 가 선택된 항목에서 출발시킨다.
  }
  if (FKeyIndex >= 0) and Assigned(FVisual) then
  begin
    for var I := 0 to FVisual.Count - 1 do
    begin
      if KeyRowSelectable(I) and (FVisual[I].Item.Key <> '') and
         (FVisual[I].Item.Key = AValue) then
      begin
        FKeyIndex := I;

        Break;
      end;
    end;
  end;

  Invalidate;
end;

procedure TNavView.SetShowAccentBar(const AValue: Boolean);
begin
  if FShowAccentBar = AValue then
  begin
    Exit;
  end;

  FShowAccentBar := AValue;
  Invalidate;
end;

procedure TNavView.SetShowHeader(const AValue: Boolean);
begin
  if FShowHeader = AValue then
  begin
    Exit;
  end;

  FShowHeader := AValue;

  // 헤더가 숨겨지면 검색 자식(HeaderSearchBoxRect 가 FShowHeader 를 검사)도 함께 숨겨진다 — 필터가
  // 걸린 채 해제 수단(검색창)만 사라지지 않도록 함께 해제한다. True 로 복귀할 때는 필터를 건드리지
  // 않는다(사용자가 다시 입력).
  if not AValue then
  begin
    ClearSearchFilter;
  end;

  // 헤더 표시 여부가 EffectiveHeaderHeight 를 통해 뷰포트 높이에 영향을 준다 — 콘텐츠/스크롤
  // 화살표 상태를 재동기화해야 한다(Rebuild 내부에서 SetContentSize→UpdateScrollArrows 및
  // Invalidate 까지 처리한다).
  Rebuild;

  // 헤더가 숨겨지면 검색 자식도 함께 숨겨야 한다(HeaderSearchBoxRect 가 FShowHeader 를 검사).
  LayoutSearchBox;
end;

procedure TNavView.SetShowSearch(const AValue: Boolean);
begin
  if FShowSearch = AValue then
  begin
    Exit;
  end;

  FShowSearch := AValue;

  // 검색창이 숨겨지면 필터가 걸린 채 해제 수단만 사라지지 않도록 함께 해제한다. True 로 다시 켜질
  // 때는 필터를 건드리지 않는다(사용자가 다시 입력).
  if not AValue then
  begin
    ClearSearchFilter;
  end;

  LayoutSearchBox;
  Invalidate;
end;

procedure TNavView.DoDisplayModeChange;
begin
  if Assigned(FOnDisplayModeChange) then
  begin
    FOnDisplayModeChange(Self);
  end;
end;

procedure TNavView.DoGroupToggle(AItem: TNavItem);
begin
  if Assigned(FOnGroupToggle) then
  begin
    FOnGroupToggle(Self, AItem);
  end;
end;

procedure TNavView.DoItemClick(AItem: TNavItem);
begin
  if Assigned(FOnItemClick) then
  begin
    FOnItemClick(Self, AItem);
  end;

  { 맨 끝 — 메뉴 정의를 다시 읽는 처리기가 이 항목을 해제할 수 있다. }
  if AItem.MenuId <> '' then
  begin
    var LId := AItem.MenuId;
    TMenuManager.Instance.Click(LId, AItem);
  end;
end;

procedure TNavView.DoItemSelected(AItem: TNavItem);
begin
  { 주의: 선택이 바뀐 것을 보조기술에 알린다 — 올리지 않으면 이전 항목을 계속 읽는다. }
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);

  if Assigned(FOnItemSelected) then
  begin
    FOnItemSelected(Self, AItem);
  end;
end;

procedure TNavView.DoWidthChanged;
begin
  if Assigned(FOnWidthChanged) then
  begin
    FOnWidthChanged(Self);
  end;
end;

function TNavView.CanAnimateCollapse: Boolean;
begin
  // AnimateCollapse=False, 로딩 중(DFM 스트리밍), 핸들 미할당(아직 화면에 붙지 않은 동적 컨트롤)
  // 이면 애니메이션 없이 즉시 전환한다.
  Result := FAnimateCollapse and HandleAllocated and not (csLoading in ComponentState);
end;

function TNavView.ItemForUIAId(const AId: Integer): TNavItem;
begin
  Result := nil;

  if (AId >= 0) and (AId < FVisual.Count) then
  begin
    Result := FVisual[AId].Item;
  end
  else
  if (AId >= FVisual.Count) and (AId < FVisual.Count + FVisualFooter.Count) then
  begin
    Result := FVisualFooter[AId - FVisual.Count].Item;
  end;
end;

function TNavView.FindItemByKey(AList: TNavItems; const AKey: string): TNavItem;
begin
  Result := nil;

  if AKey = '' then
  begin
    Exit;
  end;

  for var LItem in AList do
  begin
    if LItem.Key = AKey then
    begin
      Result := LItem;
      Exit;
    end;

    if LItem.SubItems.Count > 0 then
    begin
      Result := FindItemByKey(LItem.SubItems, AKey);
      if Result <> nil then
      begin
        Exit;
      end;
    end;
  end;
end;

procedure TNavView.ComputeAnimBlock(AIndex: Integer; out ABlockTop, ABlockH: Integer);
begin
  // 토글 대상의 Kind 에 따라 블록 경계가 다르다 — 그룹 헤더(nikGroupHeader)와 그 섹션에 속한
  // 행들은 모두 Depth 0 이라(섹션 소속은 Depth 가 아니라 AppendVisualList 의 LSectionCollapsed 로
  // 관리) Depth 비교만으로는 경계를 구분할 수 없다.
  ABlockTop := FVisual[AIndex].Y + FVisual[AIndex].H;
  ABlockH := 0;

  if FVisual[AIndex].Item.Kind = nikGroupHeader then
  begin
    // 그룹 헤더 — 블록 = 이 섹션에 속한 행들 = AIndex 다음 행부터 다음 nikGroupHeader(또는
    // FVisual 끝) 전까지. Footer 는 더 이상 FVisual 에 섞이지 않으므로(하단 고정 스트립으로 분리)
    // 별도 경계 클램프가 필요 없다. 이 범위는 AppendVisualList 의 LSectionCollapsed 로직(다음
    // 그룹 헤더를 만날 때까지 숨김)이 숨기는 행과 정확히 같아야 한다.
    var LEnd := FVisual.Count;

    for var I := AIndex + 1 to LEnd - 1 do
    begin
      if FVisual[I].Item.Kind = nikGroupHeader then
      begin
        Break;
      end;

      Inc(ABlockH, FVisual[I].H);
    end;

    Exit;
  end;

  // nikItem(서브 보유) — 기존대로 더 깊은 Depth 자식 행들의 연속 구간.
  var LDepth := FVisual[AIndex].Depth;

  for var I := AIndex + 1 to FVisual.Count - 1 do
  begin
    if FVisual[I].Depth <= LDepth then
    begin
      Break;
    end;

    Inc(ABlockH, FVisual[I].H);
  end;
end;

procedure TNavView.ToggleItemCollapse(AItem: TNavItem; AIndex: Integer; AIsGroupHeader: Boolean);
begin
  var LExpanding := AItem.Collapsed;

  if not CanAnimateCollapse then
  begin
    AItem.Collapsed := not AItem.Collapsed;
    Rebuild;

    if AIsGroupHeader then
    begin
      DoGroupToggle(AItem);
    end;

    Exit;
  end;

  if LExpanding then
  begin
    // 펼침 — Collapsed 를 즉시 반영하고 Rebuild 해 FVisual 이 자식을 포함한 확장 상태가 되게
    // 한다. AIndex 이전 행은 이 Rebuild 로 바뀌지 않으므로 그대로 유효하다.
    AItem.Collapsed := False;
    Rebuild;

    if AIsGroupHeader then
    begin
      DoGroupToggle(AItem);
    end;
  end;
  // 접힘 — 여기서는 Collapsed/Rebuild 를 건드리지 않는다(현재 FVisual 은 이미 확장 상태이므로
  // 그대로 자식 블록 계산에 쓴다). 최종 확정은 StartCollapseAnim 의 OnDone 이 담당한다.

  StartCollapseAnim(AItem, AIndex, LExpanding, AIsGroupHeader);
end;

procedure TNavView.SetAllCollapsed(AList: TNavItems; ACollapsed: Boolean);
begin
  for var LItem in AList do
  begin
    if (LItem.Kind = nikGroupHeader) or (LItem.SubItems.Count > 0) then
    begin
      LItem.Collapsed := ACollapsed;
    end;

    if LItem.SubItems.Count > 0 then
    begin
      SetAllCollapsed(LItem.SubItems, ACollapsed);
    end;
  end;
end;

procedure TNavView.CollapseAll;
begin
  SetAllCollapsed(FItems, True);
  Rebuild;
end;

procedure TNavView.ExpandAll;
begin
  SetAllCollapsed(FItems, False);
  Rebuild;
end;

procedure TNavView.StartCollapseAnim(AItem: TNavItem; AIndex: Integer; AExpanding, AIsGroupHeader: Boolean);
begin
  // 진행 중이던 애니를 안전하게 정지(콜백 없음)한 뒤 새로 시작한다(점프는 감수 — MouseDown 이
  // 애니 진행 중 본문 클릭을 무시하므로 사용자 재토글로는 사실상 발생하지 않지만, 방어적으로 유지).
  TAnimate.Stop(Self);

  FAnimItem := nil;

  var LBlockTop: Integer;
  var LBlockH: Integer;
  ComputeAnimBlock(AIndex, LBlockTop, LBlockH);

  if LBlockH <= 0 then
  begin
    // 자식 행이 없다(전부 비표시 등) — 애니메이션 없이 즉시 확정한다.
    if not AExpanding then
    begin
      AItem.Collapsed := True;
      Rebuild;

      if AIsGroupHeader then
      begin
        DoGroupToggle(AItem);
      end;
    end;

    Exit;
  end;

  FAnimItem := AItem;
  FAnimIsGroupHeader := AIsGroupHeader;
  FAnimBlockTop := LBlockTop;
  FAnimBlockH := LBlockH;
  FAnimExpanding := AExpanding;
  FAnimExpandedContentH := ContentHeight;

  if AExpanding then
  begin
    FAnimProgress := 0;
  end
  else
  begin
    FAnimProgress := 1;
  end;

  // 첫 타이머 틱을 기다리지 않고 progress=0(펼침)/1(접힘) 상태의 콘텐츠 높이를 즉시 반영한다.
  UpdateAnimContentSize;
  Invalidate;

  { 전역 엔진이 굴린다 — 컨트롤마다 타이머를 두지 않는다. }
  TAnimate.Run(Self, 200, ekOutCubic,
    procedure(AEased: Single)
    begin
      if FAnimExpanding then
      begin
        FAnimProgress := AEased;
      end
      else
      begin
        FAnimProgress := 1 - AEased;
      end;

      UpdateAnimContentSize;
      Invalidate;
    end,
    procedure
    begin
      var LItem := FAnimItem;
      var LIsGroupHeader := FAnimIsGroupHeader;
      var LWasCollapsing := not FAnimExpanding;

      FAnimItem := nil;

      if LWasCollapsing then
      begin
        LItem.Collapsed := True;
      end;

      // 최종 상태 확정 — 정확한 FVisual/콘텐츠 높이/스크롤 화살표.
      Rebuild;
      UpdateScrollArrows;
      Invalidate;

      if LIsGroupHeader and LWasCollapsing then
      begin
        DoGroupToggle(LItem);
      end;
    end);
end;

procedure TNavView.UpdateAnimContentSize;
begin
  var LHiddenPx := FAnimBlockH - Round(FAnimProgress * FAnimBlockH);

  SetContentSize(Width, FAnimExpandedContentH - LHiddenPx);

  // SetContentSize 는 DoScroll 을 트리거하지 않아 화살표 표시가 갱신되지 않는다 — 애니 중
  // 콘텐츠 높이가 오버플로 임계를 넘나들 때 화살표가 매 프레임 즉시 반영되도록 명시적으로 호출.
  UpdateScrollArrows;
end;

procedure TNavView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  // 우측 리사이즈 그립 — 베이스(TScrollControl)의 세로 스크롤바 히트 영역(우측 약 10px)과 같은
  // 가장자리를 공유한다. inherited 호출(그 안에서 FScroll.MouseDown 이 스크롤바 트랙 처리로 새어
  // 나갈 수 있다)보다 먼저 그립 판정을 끝내고, 그립이면 여기서 종료한다(inherited 호출 전 Exit).
  if (AButton = mbLeft) and ResizeGripRect.Contains(Point(AX, AY)) then
  begin
    FResizing := True;
    FResizeStartX := AX;
    FResizeStartWidth := Width;
    MouseCapture := True;
    // 드래그로 폭이 바뀌기 전, 마우스를 누른 순간 즉시 리사이즈 막대가 보이도록 재페인트한다.
    Invalidate;
    Exit;
  end;

  // 인텔리전트 스크롤 화살표 — 세로 스크롤바 트랙(우측)과 상/하단 코너에서 겹친다. 스크롤바 트랙
  // 처리(inherited 의 FScroll.MouseDown 페이지 점프)보다 먼저 화살표 존을 판정해, 화면상 위에 그려진
  // 화살표를 눌렀을 때 실제로 화살표의 스무스 점프가 실행되도록(시각=입력) 한다. inherited 호출 전 Exit.
  if (AButton = mbLeft) and not IsScrollDragging then
  begin
    if FShowScrollUpArrow and ScrollArrowUpRect.Contains(Point(AX, AY)) then
    begin
      StartScrollAnim(ScrollTop - MulDiv(NAV_SCROLL_JUMP, CurrentPPI, 96));
      Exit;
    end;

    if FShowScrollDownArrow and ScrollArrowDownRect.Contains(Point(AX, AY)) then
    begin
      StartScrollAnim(ScrollTop + MulDiv(NAV_SCROLL_JUMP, CurrentPPI, 96));
      Exit;
    end;
  end;

  inherited;

  // 우클릭 컨텍스트 메뉴 — 헤더(햄버거/검색)·하단 고정 Footer 스트립·리사이즈 그립은 제외하고
  // 본문 항목 영역에서만 반응한다. 좌클릭 선택/토글 흐름과 완전히 분리된 별도 경로이므로 여기서
  // 처리를 끝낸다(이후의 좌클릭 전용 로직으로 흘러가지 않는다).
  if AButton = mbRight then
  begin
    if (AY >= EffectiveHeaderHeight) and not ResizeGripRect.Contains(Point(AX, AY))
      and not ((FFooterHeight > 0) and (AY >= FooterStripRect.Top)) then
    begin
      ShowContextMenu(AX, AY);
    end;

    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  // 헤더 영역(햄버거 버튼·검색창)은 본문 항목 히트테스트(RowIndexAtY)로 흘러가지 않도록 먼저 분리 처리.
  // 검색창 자체는 이제 자식 컨트롤(FSearchBox)이라 클릭이 이 MouseDown 으로 넘어오지 않고 자식이
  // 직접 받는다 — 여기서는 햄버거 버튼만 히트테스트한다.
  if AY < EffectiveHeaderHeight then
  begin
    if FHeader.ShowHamburger and HeaderHamburgerRect.Contains(Point(AX, AY)) then
    begin
      ToggleCompact;
      Exit;
    end;

    Exit;
  end;

  // 하단 고정 Footer 스트립 — 헤더와 대칭으로 스크롤·reveal 애니와 무관하게 항상 히트 가능하다
  // (Footer 는 FVisual 이 아니라 FVisualFooter 에 있으므로 아래 본문 히트테스트로 흘러가지 않게
  // 먼저 분리 처리한다). Footer 는 그룹 헤더/서브를 두더라도 애니 없이 즉시 토글한다(항상 고정
  // 표시라는 전제와 애니 대상은 FVisual 인덱스 기준인 ToggleItemCollapse/ComputeAnimBlock 을
  // Footer 까지 확장하지 않기 위함 — 실무상 Footer 는 평면 리프 항목뿐이다).
  var LFooterIndex := FooterRowIndexAtY(AY);
  if LFooterIndex >= 0 then
  begin
    var LFooterItem := FVisualFooter[LFooterIndex].Item;

    if not IsRule(LFooterItem) and LFooterItem.Enabled then
    begin
      if LFooterItem.Kind = nikGroupHeader then
      begin
        LFooterItem.Collapsed := not LFooterItem.Collapsed;
        Rebuild;
        DoGroupToggle(LFooterItem);
      end
      else
      if LFooterItem.SubItems.Count > 0 then
      begin
        if FDisplayMode = nvmCompact then
        begin
          ShowSubFlyout(LFooterItem, FooterStripRect.Top + FVisualFooter[LFooterIndex].Y);
        end
        else
        begin
          LFooterItem.Collapsed := not LFooterItem.Collapsed;
          Rebuild;
        end;
      end
      else
      begin
        SelectLeafItem(LFooterItem);
      end;
    end;

    Exit;
  end;

  // (인텔리전트 스크롤 화살표 히트는 inherited 앞에서 이미 처리했다 — 스크롤바 트랙과의 코너 겹침에서
  //  화살표가 입력 우선하도록.)

  // reveal 애니 진행 중엔 본문 히트를 무시한다 — FVisual 이 최종(펼침) 배치를 기준으로 하는 반면
  // 화면상 행 위치는 클립/오프셋으로 임시 표시 중이라 좌표가 어긋난다. 애니는 짧게(200ms) 끝난다.
  if FAnimItem <> nil then
  begin
    Exit;
  end;

  var LIndex := RowIndexAtY(AY);
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LItem := FVisual[LIndex].Item;

  // 구분선·비활성 항목은 클릭을 무시한다.
  if IsRule(LItem) or not LItem.Enabled then
  begin
    Exit;
  end;

  if LItem.Kind = nikGroupHeader then
  begin
    // 필터 활성 중에는 매칭으로 강제 표시된 헤더일 뿐이므로 토글을 무시한다
    // (Collapsed 를 건드리면 검색 해제 후 사용자가 설정해둔 접힘 상태가 뒤바뀐다).
    if not IsFilterActive then
    begin
      ToggleItemCollapse(LItem, LIndex, True);
    end;

    Exit;
  end;

  // 서브 항목을 가진 nikItem.
  if LItem.SubItems.Count > 0 then
  begin
    // Compact 에선 인라인 토글이 아니라 아이콘 우측에 서브 목록 flyout 팝업을 띄운다
    // (레일에는 최상위 아이콘만 — AppendVisualList 참조).
    if FDisplayMode = nvmCompact then
    begin
      ShowSubFlyout(LItem, FVisual[LIndex].Y - ScrollTop + EffectiveHeaderHeight);
      Exit;
    end;

    // Expanded — 기존 그대로 클릭은 선택이 아니라 서브 열림/닫힘 토글.
    // 필터 활성 중에는 매칭으로 강제 표시된 부모일 뿐이므로 토글을 무시한다(위와 동일 이유).
    if not IsFilterActive then
    begin
      ToggleItemCollapse(LItem, LIndex, False);
    end;

    Exit;
  end;

  // 리프(서브 없는 nikItem, 최상위든 서브든 동일) — 현재 위치로 선택.
  SelectLeafItem(LItem);
end;

procedure TNavView.ShowContextMenu(AX, AY: Integer);
var
  LNode: TNavItem;
  LIsGroupHeader: Boolean;
begin
  // TPopupMenu 인스턴스는 첫 우클릭에서 지연 생성해 Owner=Self 로 소유시킨다 — 컨트롤 소멸 시
  // TComponent 소유권으로 자동 해제되므로 별도 FreeAndNil 이 필요 없다. 이후 우클릭마다 Clear 로
  // 항목을 비우고 다시 구성한다(누수·이중 해제 없음).
  if not Assigned(FContextMenu) then
  begin
    FContextMenu := TPopupMenu.Create(Self);
  end;

  FContextMenu.Clear;

  // 현재 선택 노드(FSelectedKey) 기준으로 메뉴를 구성한다 — 우클릭 위치의 항목이 아니라 항상
  // 현재 선택된 노드 기준(브리프 요구사항).
  LNode := FindItemByKey(FItems, FSelectedKey);

  if Assigned(LNode) and ((LNode.Kind = nikGroupHeader) or (LNode.SubItems.Count > 0)) then
  begin
    LIsGroupHeader := (LNode.Kind = nikGroupHeader);

    var LCaption: string;
    if LNode.Collapsed then
    begin
      LCaption := SRes(@SNavViewExpandCaption);
    end
    else
    begin
      LCaption := SRes(@SNavViewCollapseCaption);
    end;

    FContextMenu.AddItem(LCaption,
      procedure(Sender: TObject)
      begin
        var LVisualIndex := -1;
        for var I := 0 to FVisual.Count - 1 do
        begin
          if FVisual[I].Item = LNode then
          begin
            LVisualIndex := I;
            Break;
          end;
        end;

        if LVisualIndex >= 0 then
        begin
          // 개별 토글은 기존 ToggleItemCollapse 를 그대로 재사용해 reveal 애니메이션을 유지한다.
          ToggleItemCollapse(LNode, LVisualIndex, LIsGroupHeader);
        end
        else
        begin
          // 현재 화면에 표시되지 않는 노드(상위 섹션이 접혀 있는 등)라 애니 대상 FVisual 인덱스를
          // 구할 수 없다 — 애니메이션 없이 상태만 반영한다.
          LNode.Collapsed := not LNode.Collapsed;
          Rebuild;
        end;
      end);

    FContextMenu.AddSeparator;
  end;

  FContextMenu.AddItem(SLang('navview.menu.collapse.all'),
    procedure(Sender: TObject)
    begin
      CollapseAll;
    end);

  FContextMenu.AddItem(SLang('navview.menu.expand.all'),
    procedure(Sender: TObject)
    begin
      ExpandAll;
    end);

  var LScreenPt := ClientToScreen(Point(AX, AY));
  FContextMenu.Popup(LScreenPt.X, LScreenPt.Y);
end;

procedure TNavView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  // 리사이즈 드래그 중이면 그립 로직만 처리한다 — 베이스/화살표 호버/항목 호버 갱신은 건드리지 않는다.
  if FResizing then
  begin
    var LMinWidth := MulDiv(FMinWidth, CurrentPPI, 96);
    var LMaxWidth := MulDiv(FMaxWidth, CurrentPPI, 96);
    var LNewWidth := FResizeStartWidth + (AX - FResizeStartX);

    if LNewWidth < LMinWidth then
    begin
      LNewWidth := LMinWidth;
    end;
    if LNewWidth > LMaxWidth then
    begin
      LNewWidth := LMaxWidth;
    end;

    Width := LNewWidth;
    Exit;
  end;

  inherited;

  if IsScrollDragging then
  begin
    Exit;
  end;

  // 화살표 존 호버 유지 → 연속 스크롤 타이머(벗어나면 정지).
  if FShowScrollUpArrow and ScrollArrowUpRect.Contains(Point(AX, AY)) then
  begin
    StartScrollHold(NAV_TIMER_HOLD_UP);
  end
  else
  if FShowScrollDownArrow and ScrollArrowDownRect.Contains(Point(AX, AY)) then
  begin
    StartScrollHold(NAV_TIMER_HOLD_DOWN);
  end
  else
  begin
    KillScrollHoldTimer;
  end;

  // 하단 고정 Footer 스트립 호버 — 헤더와 대칭으로 스크롤·reveal 애니와 무관하게 항상 갱신한다.
  // 구분선 위에서는 호버를 걸지 않는다(본문과 동일 규칙).
  var LFooterIndex := FooterRowIndexAtY(AY);
  if (LFooterIndex >= 0) and IsRule(FVisualFooter[LFooterIndex].Item) then
  begin
    LFooterIndex := -1;
  end;

  if LFooterIndex <> FFooterHoverIndex then
  begin
    FFooterHoverIndex := LFooterIndex;
    ChangeHotPart(FooterPartId(LFooterIndex));
    Invalidate;
  end;

  if LFooterIndex >= 0 then
  begin
    // 마우스가 Footer 위에 있으면 본문 호버는 해제한다(동시에 두 영역이 호버되지 않게).
    if FHoverIndex >= 0 then
    begin
      FHoverIndex := -1;
      Invalidate;
    end;

    Exit;
  end;

  // reveal 애니 진행 중엔 본문 호버 갱신을 멈춘다(MouseDown 과 동일 이유 — 좌표가 임시로 어긋난다).
  if FAnimItem <> nil then
  begin
    Exit;
  end;

  var LIndex := RowIndexAtY(AY);

  // 구분선 위에서는 호버를 걸지 않는다. 컨트롤 행은 ActivateOnClick 이고 아직 플레이스홀더
  // 상태(비활성)일 때만 일반 항목처럼 호버를 건다 — 이미 활성화됐거나 ActivateOnClick 이
  // 아니면(자식이 항상 표시) 자식 창이 마우스를 직접 받으므로 여기 호버는 의미가 없다.
  if LIndex >= 0 then
  begin
    var LHoverItem := FVisual[LIndex].Item;
    if IsRule(LHoverItem) then
    begin
      LIndex := -1;
    end;
  end;

  if LIndex <> FHoverIndex then
  begin
    FHoverIndex := LIndex;
    ChangeHotPart(LIndex);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TNavView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FResizing then
  begin
    try
      FSavedWidth := Width;
      DoWidthChanged;
    finally
      FResizing := False;
      // 리사이즈 종료 즉시 수직 막대가 사라지도록 재페인트한다(마우스 이동을 기다리지 않음).
      Invalidate;

      if MouseCapture then
      begin
        MouseCapture := False;
      end;
    end;

    Exit;
  end;

  inherited;
end;

procedure TNavView.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  // 마우스가 컨트롤을 벗어나면 화살표 호버 연속 스크롤도 함께 멈춘다.
  KillScrollHoldTimer;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;

  if FFooterHoverIndex >= 0 then
  begin
    FFooterHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TNavView.KillScrollHoldTimer;
begin
  if FScrollHoldTimerId = 0 then
  begin
    Exit;
  end;

  if HandleAllocated then
  begin
    Winapi.Windows.KillTimer(Handle, FScrollHoldTimerId);
  end;

  FScrollHoldTimerId := 0;
end;

procedure TNavView.StartScrollHold(ATimerId: NativeUInt);
begin
  if FScrollHoldTimerId = ATimerId then
  begin
    Exit;
  end;

  KillScrollHoldTimer;

  // SetTimer 는 성공 시 요청한 ID 를 그대로 반환하고 실패 시 0 을 반환한다 — 반환값을 그대로
  // 저장하면 실패 상황이 "타이머 없음"(0) 센티널과 자연스럽게 일치한다.
  FScrollHoldTimerId := Winapi.Windows.SetTimer(Handle, ATimerId, NAV_SCROLL_HOLD_INTERVAL, nil);
end;

procedure TNavView.StartScrollAnim(ATargetTop: Integer);
begin
  // 클릭 점프는 호버 연속 스크롤과 동시에 진행하지 않는다.
  KillScrollHoldTimer;

  var LMaxScrollTop := Max(0, ContentHeight - ScrollViewportRect.Height);
  var LTarget := ATargetTop;
  if LTarget < 0 then
  begin
    LTarget := 0;
  end;
  if LTarget > LMaxScrollTop then
  begin
    LTarget := LMaxScrollTop;
  end;

  FScrollFrom := ScrollTop;
  FScrollTo := LTarget;
  if FScrollFrom = FScrollTo then
  begin
    Exit;
  end;

  { 주의: 진행 중이던 <b>스크롤</b>만 끊는다 — 이 컨트롤은 펼침/접힘에도 엔진을 쓰므로
    CancelFor(Self) 로 대상 전체를 멈추면 그쪽까지 죽는다. }
  TAnimEngine.Cancel(FScrollAnim);

  FScrollAnim := TAnimEngine.Start(Self, NAV_SCROLL_ANIM_MS, ekOutQuad,
    procedure(AProgress: Single)
    begin
      { 기존 손계산(1 - Sqr(1 - t))이 곧 ease-out 2차라 ekOutQuad 와 같은 곡선이다. }
      ScrollTop := FScrollFrom + Round((FScrollTo - FScrollFrom) * AProgress);
    end);
end;

procedure TNavView.WMTimer(var AMsg: TWMTimer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // WPARAM(TimerID) 은 8바이트 순서형이라 case 대신 if/else 체인으로 비교한다(Vcl.Bar.Popup.pas 와 동일 관례).
  if AMsg.TimerID = NAV_TIMER_HOLD_UP then
  begin
    ScrollTop := ScrollTop - MulDiv(NAV_SCROLL_HOLD_STEP, CurrentPPI, 96);

    if ScrollTop <= 0 then
    begin
      KillScrollHoldTimer;
    end;
  end
  else
  if AMsg.TimerID = NAV_TIMER_HOLD_DOWN then
  begin
    ScrollTop := ScrollTop + MulDiv(NAV_SCROLL_HOLD_STEP, CurrentPPI, 96);

    if ScrollTop >= Max(0, ContentHeight - ScrollViewportRect.Height) then
    begin
      KillScrollHoldTimer;
    end;
  end;
end;

procedure TNavView.SelectLeafItem(AItem: TNavItem);
begin
  { 주의: 「선택됨」 처리기가 내비 항목을 다시 짜면(작업 공간·권한 전환) AItem 은 해제된다. 열쇠를 적어 두고
    두 번째 이벤트 전에 그 열쇠로 다시 찾는다. }
  var LKey := AItem.Key;
  { 그 항목이 있던 목록에서 찾는다 — 본문과 하단에 같은 열쇠가 있을 수 있다. }
  var LList := FItems;
  if FindItemByKey(FFooterItems, LKey) = AItem then
  begin
    LList := FFooterItems;
  end;

  SelectedKey := LKey;
  DoItemSelected(AItem);

  var LItem := AItem;
  if LKey <> '' then
  begin
    LItem := FindItemByKey(LList, LKey);
  end;

  if LItem <> nil then
  begin
    DoItemClick(LItem);
  end;

  // 검색 결과에서 리프를 골랐으면 필터를 벗어나 전체 목록으로 복귀시킨다.
  if FSearchText <> '' then
  begin
    SearchText := '';
  end;
end;

procedure TNavView.ShowSubFlyout(AItem: TNavItem; AItemTopY: Integer);
begin
  if (AItem = nil) or (AItem.SubItems.Count = 0) then
  begin
    Exit;
  end;

  var LContent := TNavFlyoutContent.Create(nil);
  var LPopup: TPopupControl := nil;
  try
    LContent.Images := FImagesLink.Images;
    LContent.ParentItem := AItem;
    LContent.SelectedKey := FSelectedKey;
    LContent.OnItemPick := FlyoutItemPick;

    var LSz := LContent.PreferredSize;
    LContent.SetBounds(0, 0, LSz.cx, LSz.cy);

    LPopup := TPopupControl.CreatePopup(LContent);

    // 행 화면(screen) 좌표 — 호출자(MouseDown)가 이미 본문/Footer 구분에 맞게 계산한 클라이언트
    // Y 좌표를 그대로 스크린 변환한다. 레일 우측 가장자리(Width)에 붙이고, 행 상단 Y 에 맞춘다.
    var LRowY := AItemTopY;
    var LPtRight := ClientToScreen(Point(Width, LRowY));
    var LFinalX := LPtRight.X;

    // 화면 경계 클램프 — 레일 우측에 표시할 공간이 부족하면 레일 좌측으로 뒤집는다.
    var LMonitor := Screen.MonitorFromPoint(LPtRight);
    if (LMonitor <> nil) and (LFinalX + LSz.cx > LMonitor.WorkareaRect.Right) then
    begin
      var LPtLeft := ClientToScreen(Point(0, LRowY));
      LFinalX := LPtLeft.X - LSz.cx;
    end;

    { ShowAt 은 자체 모달 루프(Application.HandleMessage)를 돈다. 그 도중 호스트 폼이 닫히면
      본체(Self)가 파괴될 수 있으므로 스택 지역 생존 플래그로 감지한다
      (TCustomDropDownButton.DropDown 과 동일한 방어 패턴). 파괴된 경우 이후 Self 필드(FFlyoutAliveFlag
      복원)는 만지지 않는다. LContent/LPopup(둘 다 Owner=nil)은 지역 참조이므로 Self 생존 여부와
      무관하게 항상 해제해 누수를 막는다. }
    var LPrevFlag := FFlyoutAliveFlag;
    var LAlive := True;
    FFlyoutAliveFlag := @LAlive;
    FActiveFlyoutPopup := LPopup;
    try
      LPopup.ShowAt(LFinalX, LPtRight.Y);
    finally
      if LAlive then
      begin
        FFlyoutAliveFlag := LPrevFlag;
        FActiveFlyoutPopup := nil;
      end;
    end;
  finally
    LContent.Parent := nil;
    LContent.OnItemPick := nil;
    LPopup.Free;
    LContent.Free;
  end;
end;

procedure TNavView.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  inherited;

  { 주의: 화살표를 달라고 하지 않으면 대화상자 처리로 새어 나가 KeyDown 에 오지 않는다.
    Tab 은 달라 하지 않는다 — 내비게이션을 <b>빠져나가는</b> 것이 맞다. }
  AMsg.Result := AMsg.Result or DLGC_WANTCHARS or DLGC_WANTARROWS;
end;

function TNavView.IsRule(AItem: TNavItem): Boolean;
begin
  Result := (AItem.Kind = nikSeparator) or ((AItem.Kind = nikGroupHeader) and (FDisplayMode = nvmCompact));
end;

function TNavView.KeyRowSelectable(AIndex: Integer): Boolean;
begin
  Result := False;

  if (FVisual = nil) or (AIndex < 0) or (AIndex >= FVisual.Count) then
  begin
    Exit;
  end;

  var LItem := FVisual[AIndex].Item;
  Result := Assigned(LItem) and not IsRule(LItem) and LItem.Enabled;
end;

procedure TNavView.MoveKeyIndex(ADelta: Integer);
begin
  if (FVisual = nil) or (FVisual.Count = 0) then
  begin
    FKeyIndex := -1;

    Exit;
  end;

  var LNext := FKeyIndex;

  if ADelta = 0 then
  begin
    if KeyRowSelectable(LNext) then
    begin
      Exit;
    end;

    { 아직 자리가 없으면 <b>지금 선택된 항목</b>에서 출발한다 — 포커스를 받자마자
      엉뚱한 곳으로 튀지 않게. }
    LNext := -1;
    for var I := 0 to FVisual.Count - 1 do
    begin
      if KeyRowSelectable(I) and (FVisual[I].Item.Key <> '') and
         (FVisual[I].Item.Key = FSelectedKey) then
      begin
        LNext := I;

        Break;
      end;
    end;

    if LNext < 0 then
    begin
      for var I := 0 to FVisual.Count - 1 do
      begin
        if KeyRowSelectable(I) then
        begin
          LNext := I;

          Break;
        end;
      end;
    end;
  end
  else
  begin
    if LNext < 0 then
    begin
      if ADelta > 0 then
      begin
        LNext := -1;
      end
      else
      begin
        LNext := FVisual.Count;
      end;
    end;

    var LTried := 0;
    repeat
      LNext := LNext + ADelta;

      { 끝에서 멈춘다 — 목록이 길어 순환하면 어디로 갔는지 알기 어렵다. }
      if (LNext < 0) or (LNext >= FVisual.Count) then
      begin
        Exit;
      end;

      Inc(LTried);
    until KeyRowSelectable(LNext) or (LTried > FVisual.Count);

    if not KeyRowSelectable(LNext) then
    begin
      Exit;
    end;
  end;

  FKeyIndex := LNext;

  { 화면 밖으로 나가면 따라간다 — 옮겼는데 보이지 않으면 옮긴 줄 모른다. }
  if FKeyIndex >= 0 then
  begin
    var LRow := FVisual[FKeyIndex];
    ScrollIntoView(LRow.Y, LRow.Y + LRow.H, True);
  end;

  { 주의: <b>옮기면 <u>그 자리에서</u> 고른다</b>. 화살표가 자리만 옮기고 <c>Enter</c> 를
    눌러야 골라지면 <b>오른쪽 본문이 따라오지 않아</b>
    무엇을 고르는 중인지 보이지 않는다 — 목록을 훑는 목적이 「그 내용을 보는 것」인 자리
    (설정 창·탐색기·메일 폴더)에서는 옮김이 곧 고름이다. 윈도우 설정·아웃룩·비주얼 스튜디오
    옵션이 모두 그렇다.
    주의: <b>펼치고 접는 항목은 고르지 않는다</b> — 그룹 머리에서 고르면 본문이 없다. 그때는
    자리만 옮기고 <c>→</c>·<c>Enter</c> 가 펼친다.
    주의: <b>마우스와 <u>같은 경로</u></b>(<c>SelectLeafItem</c>)라 선택 갱신·이벤트·검색 종료가
    한 번에 맞는다. 이미 고른 것이면 다시 고르지 않는다.
    주의: <b>포커스를 받기만 한 것은 고른 것이 아니다</b>(ADelta = 0) — 창이 활성화될 때 첫 항목이 저절로 골라져
    앱이 화면을 하나 더 열었다. }
  if (ADelta <> 0) and KeyRowSelectable(FKeyIndex) then
  begin
    var LItem := FVisual[FKeyIndex].Item;

    if (LItem.Kind <> nikGroupHeader) and (LItem.SubItems.Count = 0) and
       ((LItem.Key = '') or (LItem.Key <> FSelectedKey)) then
    begin
      SelectLeafItem(LItem);
    end;
  end;

  Invalidate;
end;

procedure TNavView.DoEnter;
begin
  inherited;

  MoveKeyIndex(0);
  Invalidate;
end;

procedure TNavView.DoExit;
begin
  FKeyIndex := -1;
  Invalidate;

  inherited;
end;

procedure TNavView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_DOWN:
      begin
        MoveKeyIndex(1);
        Key := 0;

        Exit;
      end;

    VK_UP:
      begin
        MoveKeyIndex(-1);
        Key := 0;

        Exit;
      end;

    VK_HOME:
      begin
        FKeyIndex := -1;
        MoveKeyIndex(1);
        Key := 0;

        Exit;
      end;

    VK_END:
      begin
        FKeyIndex := FVisual.Count;
        MoveKeyIndex(-1);
        Key := 0;

        Exit;
      end;

    VK_RIGHT, VK_LEFT:
      begin
        { 트리 관례 — → 는 펼치고 ← 는 접는다. 접을 수 없는 항목이면 아무 일도 하지 않는다. }
        if KeyRowSelectable(FKeyIndex) then
        begin
          var LItem := FVisual[FKeyIndex].Item;
          var LCanFold := (LItem.Kind = nikGroupHeader) or (LItem.SubItems.Count > 0);
          if LCanFold and (FDisplayMode = nvmCompact) then
          begin
            if Key = VK_RIGHT then
            begin
              ShowSubFlyout(LItem, FVisual[FKeyIndex].Y - ScrollTop + EffectiveHeaderHeight);
            end;
          end
          else
          if LCanFold and (LItem.Collapsed = (Key = VK_RIGHT)) then
          begin
            ToggleItemCollapse(LItem, FKeyIndex, LItem.Kind = nikGroupHeader);
          end;
        end;

        Key := 0;

        Exit;
      end;

    VK_RETURN, VK_SPACE:
      begin
        if KeyRowSelectable(FKeyIndex) then
        begin
          var LItem := FVisual[FKeyIndex].Item;
          if (FDisplayMode = nvmCompact) and (LItem.SubItems.Count > 0) then
          begin
            { 클릭과 같다 — 서브는 레일에 없으므로 접힘을 뒤집으면 보이는 것이 없다. }
            ShowSubFlyout(LItem, FVisual[FKeyIndex].Y - ScrollTop + EffectiveHeaderHeight);
          end
          else
          if (LItem.Kind = nikGroupHeader) or (LItem.SubItems.Count > 0) then
          begin
            ToggleItemCollapse(LItem, FKeyIndex, LItem.Kind = nikGroupHeader);
          end
          else
          begin
            { 주의: 고르기는 SelectLeafItem 을 쓴다 — 마우스 클릭과 <b>같은 경로</b>라
              선택 갱신·이벤트·검색 종료가 한 번에 맞는다. }
            SelectLeafItem(LItem);
          end;
        end;

        Key := 0;

        Exit;
      end;
  end;

  inherited;
end;

procedure TNavView.CMCancelMode(var AMsg: TMessage);
begin
  inherited;

  // CM_CANCELMODE 는 팝업 메뉴 표시 등 VCL 이 "진행 중인 모드 취소"를 통지하는 경로로, 실제 OS 캡처
  // 변경(WM_CAPTURECHANGED) 없이도 발생한다. 이 경로로만 취소가 통지되는 경우에도 FResizing 이
  // 고착되지 않도록 함께 정리한다(비정상 취소이므로 FSavedWidth/OnWidthChanged 는 발생시키지 않는다).
  var LWasResizing := FResizing;
  FResizing := False;
  // 리사이즈 중 취소되면 수직 막대가 즉시 사라지도록 재페인트한다.
  if LWasResizing then
  begin
    Invalidate;
  end;

  // WMCaptureChanged 와 달리 CM_CANCELMODE 시점엔 캡처가 아직 이 컨트롤에 남아 있을 수 있다 —
  // 방어적으로 해제해 마우스 입력이 고착되지 않게 한다.
  if MouseCapture then
  begin
    MouseCapture := False;
  end;
end;

procedure TNavView.WMCaptureChanged(var AMsg: TMessage);
begin
  inherited;

  // 드래그 도중 다른 창/컨트롤이 마우스 캡처를 가져가면(Alt+Tab, 모달 팝업 등) FResizing 이 True 로
  // 고착되는 것을 막는다 — 캡처는 이미 넘어간 뒤이므로 MouseCapture 해제는 하지 않는다(MouseUp 과
  // 대칭인 정상 종료 경로가 아니라 비정상 취소이므로 FSavedWidth/OnWidthChanged 는 발생시키지 않는다).
  var LWasResizing := FResizing;
  FResizing := False;
  // 리사이즈 중 캡처가 넘어가면 수직 막대가 즉시 사라지도록 재페인트한다.
  if LWasResizing then
  begin
    Invalidate;
  end;
end;

procedure TNavView.WMSetCursor(var AMsg: TWMSetCursor);
begin
  // 드래그 중이면 커서 위치와 무관하게 항상 리사이즈 커서를 유지한다.
  if FResizing or ((AMsg.HitTest = HTCLIENT) and ResizeGripRect.Contains(ScreenToClient(Mouse.CursorPos))) then
  begin
    Winapi.Windows.SetCursor(Screen.Cursors[crSizeWE]);
    AMsg.Result := 1;
    Exit;
  end;

  inherited;
end;

{$REGION 'TNavView (IAccessibleControl)'}
function TNavView.UIARole: TUIARole;
begin
  // TTreeView 대체 목적 — 트리와 동일한 계층 네비게이션 역할로 노출한다.
  Result := urTree;
end;

function TNavView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TNavView.UIAValue: string;
begin
  // 컨트롤 자체는 단일 Value 를 갖지 않는다(선택 위치는 요소 단위로 보고).
  Result := '';
end;

function TNavView.UIAPatterns: TUIAPatterns;
begin
  // 루트는 선택 컨테이너(Selection) + 스크롤 가능 — 개별 항목이 SelectionItem/ExpandCollapse/
  // Invoke 를 갖는다(TCustomTreeView 관례와 동일). upScroll 은 베이스(TScrollControl) 의
  // IAccessibleScroll 구현이 GetScrollInfo 를 그대로 처리한다.
  Result := [upSelection, upScroll];
end;

function TNavView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TNavView.UIAInvoke;
begin
  // no-op — 컨트롤 자체는 Invoke 대상 아님.
end;

function TNavView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TNavView.UIAToggle;
begin
  // no-op.
end;

function TNavView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TNavView.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TNavView.UIAElements: TUIAElements;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 현재 표시 중인(FVisual/FVisualFooter) 행만
  // 값복사 스냅샷으로 반환한다 — 접힌 섹션·서브는 Rebuild 가 애초에 걸러내므로(TCustomTreeView 의
  // "가시 노드만" 관례와 동일) 별도 필터링이 필요 없다. Footer 는 스크롤 콘텐츠에서 분리됐지만 UIA
  // 에는 계속 노출한다 — Id 공간을 이어붙여(0..FVisual.Count-1 본문, 그 다음 Footer) 기존 "Id=인덱스"
  // 관례(TCustomTreeView/TPageControl)를 유지한다(<see cref="ItemForUIAId"/> 참조). 구분선은
  // 요소를 만들지 않지만 인덱스는 밀집 재번호 없이 그대로 두어(건너뛸 뿐) ParentId 참조가 항상
  // 유효하게 한다.
  Result := nil;

  if (FVisual.Count = 0) and (FVisualFooter.Count = 0) then
  begin
    Exit;
  end;

  var LList := TList<TUIAElement>.Create;
  try
    var LLastHeaderId := -1;
    var LLastDepth0Id := -1;

    for var I := 0 to FVisual.Count - 1 do
    begin
      var LRow := FVisual[I];

      if IsRule(LRow.Item) then
      begin
        { 컨트롤 행은 자식 컨트롤 자신이 UIA 요소를 노출한다 — 여기서 또 내면 이중이 된다. }
        Continue;
      end;

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urTreeItem;
      LElement.Name := LRow.Item.Caption;
      LElement.Value := LRow.Item.Badge;
      LElement.Level := LRow.Depth;
      LElement.Enabled := LRow.Item.Enabled;

      // 행 화면(screen) 사각형 — Paint 의 LRowY 계산과 동일(헤더 오프셋·스크롤 반영) 후 스크린 변환.
      var LRowY := LRow.Y - ScrollTop + EffectiveHeaderHeight;
      var LTopLeft := ClientToScreen(Point(0, LRowY));
      var LBotRight := ClientToScreen(Point(Width, LRowY + LRow.H));
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

      if LRow.Item.Kind = nikGroupHeader then
      begin
        // 섹션 헤더 — 다음 헤더 전까지 뒤이은 depth0 항목들의 부모가 된다.
        LElement.ParentId := -1;
        LElement.Expandable := True;
        LElement.Expanded := IsVisuallyExpanded(LRow.Item);
        LElement.Patterns := [upExpandCollapse];

        LLastHeaderId := I;
        LLastDepth0Id := -1;
      end
      else
      begin
        // nikItem(리프 또는 서브 보유) — 선택 상태는 Paint 의 LSelected 계산과 동일 규칙을 따른다.
        LElement.Selected := (LRow.Item.Key <> '') and (LRow.Item.Key = FSelectedKey);

        if LRow.Depth = 0 then
        begin
          LElement.ParentId := LLastHeaderId;
          LLastDepth0Id := I;
        end
        else
        begin
          // 서브 항목(Depth=1) — 직전 depth0 항목(FVisual 상 바로 앞서 나온 부모)이 부모다.
          LElement.ParentId := LLastDepth0Id;
        end;

        if LRow.Item.SubItems.Count > 0 then
        begin
          LElement.Expandable := True;
          LElement.Expanded := IsVisuallyExpanded(LRow.Item);
          LElement.Patterns := [upExpandCollapse];
        end
        else
        begin
          LElement.Patterns := [upSelectionItem, upInvoke];
        end;
      end;

      LList.Add(LElement);
    end;

    // 하단 고정 Footer 스트립 — 스크롤 오프셋 없이 스트립 로컬 Y 를 그대로 쓴다. Id 는 본문 뒤로
    // 이어붙이고(FVisual.Count 오프셋), 부모/헤더 추적은 본문과 독립적으로 새로 시작한다(Footer 는
    // 자기 헤더 없는 독립 목록).
    LLastHeaderId := -1;
    LLastDepth0Id := -1;

    var LFooterTop := FooterStripRect.Top;

    for var I := 0 to FVisualFooter.Count - 1 do
    begin
      var LRow := FVisualFooter[I];

      if IsRule(LRow.Item) then
      begin
        { 컨트롤 행은 자식 컨트롤 자신이 UIA 요소를 노출한다 — 여기서 또 내면 이중이 된다. }
        Continue;
      end;

      var LElement := Default(TUIAElement);
      LElement.Id := FVisual.Count + I;
      LElement.Role := urTreeItem;
      LElement.Name := LRow.Item.Caption;
      LElement.Value := LRow.Item.Badge;
      LElement.Level := LRow.Depth;
      LElement.Enabled := LRow.Item.Enabled;

      var LRowY := LFooterTop + LRow.Y;
      var LTopLeft := ClientToScreen(Point(0, LRowY));
      var LBotRight := ClientToScreen(Point(Width, LRowY + LRow.H));
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

      if LRow.Item.Kind = nikGroupHeader then
      begin
        LElement.ParentId := -1;
        LElement.Expandable := True;
        LElement.Expanded := IsVisuallyExpanded(LRow.Item);
        LElement.Patterns := [upExpandCollapse];

        LLastHeaderId := LElement.Id;
        LLastDepth0Id := -1;
      end
      else
      begin
        LElement.Selected := (LRow.Item.Key <> '') and (LRow.Item.Key = FSelectedKey);

        if LRow.Depth = 0 then
        begin
          LElement.ParentId := LLastHeaderId;
          LLastDepth0Id := LElement.Id;
        end
        else
        begin
          LElement.ParentId := LLastDepth0Id;
        end;

        if LRow.Item.SubItems.Count > 0 then
        begin
          LElement.Expandable := True;
          LElement.Expanded := IsVisuallyExpanded(LRow.Item);
          LElement.Patterns := [upExpandCollapse];
        end
        else
        begin
          LElement.Patterns := [upSelectionItem, upInvoke];
        end;
      end;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TNavView.UIAElementInvoke(const AId: Integer);
begin
  // 활성화 — 선택/토글로 위임(TCustomTreeView 관례와 동일).
  UIAElementSelect(AId);
end;

procedure TNavView.UIAElementSelect(const AId: Integer);
begin
  var LItem := ItemForUIAId(AId);

  if (LItem = nil) or not LItem.Enabled then
  begin
    Exit;
  end;

  case LItem.Kind of
    nikGroupHeader:
    begin
      // 섹션 헤더는 선택 대상이 아니다 — 펼침/닫힘 토글로 라우팅한다(MouseDown 클릭과 동일 시맨틱).
      UIAElementExpand(AId, LItem.Collapsed);
    end;

    nikItem:
    begin
      if LItem.SubItems.Count > 0 then
      begin
        // 서브 보유 항목 클릭은 선택이 아니라 서브 목록 열림/닫힘 토글(MouseDown 과 동일 시맨틱).
        UIAElementExpand(AId, LItem.Collapsed);
      end
      else
      begin
        SelectLeafItem(LItem);
      end;
    end;
  else
    // 구분선은 선택 대상 아님(no-op).
  end;
end;

procedure TNavView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  var LItem := ItemForUIAId(AId);

  if (LItem = nil) or not LItem.Enabled then
  begin
    Exit;
  end;

  // 필터 활성 중에는 매칭으로 강제 표시된 헤더/부모일 뿐이므로 토글을 무시한다(MouseDown 과 동일 이유).
  if IsFilterActive then
  begin
    Exit;
  end;

  case LItem.Kind of
    nikGroupHeader:
    begin
      if LItem.Collapsed = AExpand then
      begin
        LItem.Collapsed := not AExpand;
        Rebuild;
        DoGroupToggle(LItem);
      end;
    end;

    nikItem:
    begin
      if (LItem.SubItems.Count > 0) and (LItem.Collapsed = AExpand) then
      begin
        LItem.Collapsed := not AExpand;
        Rebuild;
      end;
    end;
  else
    // nikSeparator 는 확장 개념이 없음(no-op). 서브 없는 리프 nikItem 은 nikItem 분기의 가드에서 무시된다.
  end;
end;

function TNavView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TNavView.UIASelectSelf;
begin
  // no-op.
end;

procedure TNavView.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TNavView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TNavView.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TNavView.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TNavView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}
{$ENDREGION}

{$REGION 'TNavView (IViewTarget)'}
function TNavView.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand in [vwExpandAll, vwCollapseAll];
end;

procedure TNavView.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwExpandAll:
      ExpandAll;
    vwCollapseAll:
      CollapseAll;
  end;
end;
{$ENDREGION}

var
  NavViewResStrings: array[0..3] of TResStringItem;

initialization
  NavViewResStrings[0].Res := @SNavViewLoadFromJsonRootNotObject; NavViewResStrings[0].Name := 'SNavViewLoadFromJsonRootNotObject';
  NavViewResStrings[1].Res := @SNavViewLayoutJsonReadFailedFormat; NavViewResStrings[1].Name := 'SNavViewLayoutJsonReadFailedFormat';
  NavViewResStrings[2].Res := @SNavViewExpandCaption; NavViewResStrings[2].Name := 'SNavViewExpandCaption';
  NavViewResStrings[3].Res := @SNavViewCollapseCaption; NavViewResStrings[3].Name := 'SNavViewCollapseCaption';
  RegisterLangStrings('Vcl.NavView', NavViewResStrings);

finalization
  UnregisterLangStrings(NavViewResStrings);

end.
