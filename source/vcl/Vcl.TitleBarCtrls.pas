/// <summary>
///   캡션바 컨트롤. 시스템 버튼(최소/최대/닫기) + 동적 커스텀 버튼.
/// </summary>
unit Vcl.TitleBarCtrls;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Graphics,
  Winapi.Messages,
  Winapi.Windows,
  Vcl.Bar,
  Vcl.Controls,
  Vcl.CaptionButton,
  Vcl.Direct2D,
  Vcl.ImgList,
  System.Async,          { IAliveToken — 예약한 콜백의 UAF 가드 }
  Vcl.WinXCtrls,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type

  /// <summary>커스텀 캡션 버튼의 시각 스타일.</summary>
  TCaptionButtonStyle = (
    cbsButton,    // 아이콘/캡션, 단순 클릭
    cbsDropdown,  // 우측 화살표 (DropdownMenu 동반)
    cbsToggle,    // 눌림 상태 유지 on/off
    cbsAvatar     // 색 원 + 머리글자(계정) + 캡션 + ▾ — 끝에 둔다(스트리밍 값이 밀리지 않게)
  );

  /// <summary>커스텀 캡션 버튼의 동작 프리셋.</summary>
  TCaptionButtonAction = (
    caCustom,     // OnClick 발화
    caDropdown,   // DropdownMenu 팝업
    caSettings,   // 폼 OnCaptionSettings 발화
    caStayOnTop   // 폼 FormStyle 토글
  );

  /// <summary>커스텀 캡션 버튼의 정렬 영역.</summary>
  TCaptionButtonAlign = (
    cbaLeft,      // 메뉴 버튼 오른쪽
    cbaRight      // 시스템 버튼 왼쪽
  );

  /// <summary>캡션바 커스텀 버튼 컬렉션 항목.</summary>
  TCaptionButtonItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    FAction: TCaptionButtonAction;
    FAlign: TCaptionButtonAlign;
    FCaption: string;
    FDropdownMenu: TPopupMenu;
    FAccessibleName: string;
    FAvatarText: string;
    FBadge: string;
    FEnabled: Boolean;
    FHint: string;
    FIconName: string;
    FImageIndex: Integer;
    FStyle: TCaptionButtonStyle;
    FStyleAssigned: Boolean;
    FVisible: Boolean;

    FOnClick: TNotifyEvent;
    procedure SetAction(AValue: TCaptionButtonAction);
    procedure SetAlign(AValue: TCaptionButtonAlign);
    procedure SetAvatarText(const AValue: string);
    procedure SetBadge(const AValue: string);
    procedure SetCaption(const AValue: string);
    procedure SetDropdownMenu(AValue: TPopupMenu);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetStyle(AValue: TCaptionButtonStyle);
    procedure SetVisible(AValue: Boolean);
    function  GetLinkedAction: TBasicAction;
    procedure SetLinkedAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  public
    FRect: TRect;        // 런타임 레이아웃 캐시 (LayoutButtons 계산)
    FHovered: Boolean;   // 런타임 호버 상태
    FPressed: Boolean;   // 런타임 눌림/토글 on 상태
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    /// <summary>caCustom 단추가 눌렸을 때 — 처리기가 따로 있으면 그것, 아니면 연결된 액션을 실행한다.</summary>
    procedure InvokeClick;
    /// <summary>
    ///   드롭다운 팝업 메뉴. 연결하면 Action 무관하게 자동으로 드롭다운(클릭 시 팝업 + ▾ 화살표)으로 동작한다. 런타임 할당 전용.
    ///   TPopupMenu 는 비컴포넌트(TObject)라 자동 nil-on-free(Notification)가 없으므로,
    ///   팝업 메뉴를 Free 할 때 호출 측이 이 프로퍼티를 nil 로 설정할 책임이 있다(dangling 방지).
    /// </summary>
    property DropdownMenu: TPopupMenu read FDropdownMenu write SetDropdownMenu;
    /// <summary>
    ///   단추 위에 얹는 작은 배지 글자(빈 글: 없음) — 리본의 빠른 실행 단추가 제목 표시줄에 있을 때의
    ///   키팁(1, 2, 3) 같은 것. 실행 중의 표시라 폼 파일에 저장하지 않는다.
    ///   색은 테마 토큰 <c>keytip.bg</c>·<c>keytip.border</c>·<c>keytip.fg</c>(없으면 도움말 풍선 색).
    /// </summary>
    property Badge: string read FBadge write SetBadge;
  published
    /// <summary>연결할 VCL 액션(caCustom 단추용). 캡션·활성·표시·힌트·아이콘이 액션을 따라가고, 누르면 실행된다.</summary>
    /// <remarks>주의: 이름이 <c>Action</c> 이 아닌 까닭 — 그 이름은 단추 종류(<c>TCaptionButtonAction</c>)가 이미 쓰고 .dfm 에
    /// 저장돼 있어 바꿀 수 없다.</remarks>
    property LinkedAction: TBasicAction read GetLinkedAction write SetLinkedAction;
    /// <summary>
    ///   화면에 <b>그리지 않는</b> 접근성 이름(UIA Name). <b>평문이어야 한다.</b>
    /// </summary>
    /// <remarks>
    ///   주의: 아이콘만 있는 버튼(리본 QAT 처럼 <c>Caption</c> 이 빈 버튼)은 이것이 없으면
    ///   화면 리더·자동화에 <b>이름 없는 단추</b>로 나온다.
    ///   <para>주의: <c>Hint</c> 와 겸하지 않는 이유 — 힌트는 <c>THintWindow</c> 가 HTML 로
    ///   렌더할 수 있어 <c>&lt;b&gt;</c>·<c>&lt;br&gt;</c> 같은 태그가 들어갈 수 있다.
    ///   <b>그리는 문자열과 읽히는 이름은 값 자체가 다르다.</b></para>
    ///   <para>주의: <c>Name</c> 이 아닌 이유 — 이 라이브러리의 컬렉션 아이템에서 <c>Name</c> 은
    ///   <c>Find()</c> 검색용 <b>식별자</b>다(<c>TBarItem</c>·<c>TMenuItem</c>).
    ///   같은 낱말이 두 뜻을 갖지 않도록 접근성 이름은 이 이름으로 통일한다.</para>
    ///   비어 있으면 <c>Caption</c> → <c>Hint</c>(태그 제거) → <c>IconName</c> 순으로 대신 쓴다.
    /// </remarks>
    property AccessibleName: string read FAccessibleName write FAccessibleName;
    /// <summary>버튼 동작 프리셋. 기본 caCustom.</summary>
    property Action: TCaptionButtonAction read FAction write SetAction default caCustom;
    /// <summary>배치 영역. 기본 cbaRight(시스템 버튼 왼쪽).</summary>
    property Align: TCaptionButtonAlign read FAlign write SetAlign default cbaRight;
    /// <summary>
    ///   <c>Style = cbsAvatar</c> 일 때 원 안에 그릴 머리글자(1~2자). 비면 원 안에 <c>'user'</c> 아이콘을 그린다.
    /// </summary>
    /// <remarks>주의: 원 색은 <see cref="AvatarColor"/>(Caption → AccessibleName → 이 값 차례) — 같은 사람은 늘 같은 색이다.
    ///   주의: <c>Caption</c> 을 비우면 원 하나만 선다(로그인 단추 자리에 아바타만).</remarks>
    property AvatarText: string read FAvatarText write SetAvatarText;
    /// <summary>버튼 캡션 텍스트.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>활성화 여부. 기본 True.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   마우스를 얹었을 때 보여 줄 툴팁. <b>HTML 태그를 쓸 수 있다</b>
    ///   (<c>THintWindow</c> 가 렌더한다 — <c>&lt;b&gt;</c>·<c>&lt;kbd&gt;</c>·<c>&lt;br&gt;</c> 등).
    /// </summary>
    /// <remarks>
    ///   접근성 이름으로 쓰이는 <see cref="Name"/> 과는 <b>다른 값</b>이다. 여기에 태그가
    ///   들어갈 수 있으므로, 이름이 필요할 때 이 값을 그대로 쓰면 화면 리더가 태그까지
    ///   읽는다. <c>Name</c> 이 비었을 때만 <c>HtmlTextToPlain</c> 을 거쳐 대신 쓴다.
    /// </remarks>
    property Hint: string read FHint write FHint;
    /// <summary>SVG 아이콘 이름.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>TCaptionBar.Images 의 아이콘 인덱스. -1(기본)이면 IconName 을 쓴다.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>시각 스타일. 기본 cbsButton.</summary>
    property Style: TCaptionButtonStyle read FStyle write SetStyle default cbsButton;
    /// <summary>표시 여부. 기본 True.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
    /// <summary>caCustom 동작 시 발화되는 클릭 이벤트.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>캡션바 커스텀 버튼 컬렉션.</summary>
  TCaptionButtonItems = class(TControlOwnedCollection)
  private
    FOnChange: TNotifyEvent;
    function  GetItem(AIndex: Integer): TCaptionButtonItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>새 버튼 항목을 추가하고 반환합니다.</summary>
    function Add: TCaptionButtonItem; overload;
    /// <summary>캡션·아이콘·동작을 지정해 버튼 항목을 추가합니다(코드 조립용).</summary>
    /// <param name="ACaption">표시 텍스트(아이콘만 쓰면 빈 문자열).</param>
    /// <param name="AIconName">SVG 아이콘 이름.</param>
    /// <param name="AAction">눌렀을 때의 동작(기본 <c>caCustom</c> = OnClick 위임).</param>
    /// <returns>추가된 버튼 항목.</returns>
    function Add(const ACaption: string; const AIconName: string = '';
      AAction: TCaptionButtonAction = caCustom): TCaptionButtonItem; overload;
    /// <summary>인덱스로 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TCaptionButtonItem read GetItem; default;
    /// <summary>항목 추가/변경/삭제 시 발생. 캡션바가 재레이아웃에 사용합니다.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>호스트 캡션 버튼의 stateless 측정·레이아웃·히트·렌더 로직.
  /// TCaptionBar(컨트롤)와 TForm(NC 직접 렌더)이 공유한다.</summary>
  TCaptionButtonRenderer = class
  public
    /// <summary>좌표에 해당하는 가시 호스트 버튼을 반환합니다. 없으면 nil.</summary>
    class function HitTest(AItems: TCaptionButtonItems; AX, AY: Integer): TCaptionButtonItem; static;
    /// <summary>버튼 너비를 측정합니다(패딩+아이콘+캡션+드롭다운 화살표).</summary>
    /// <param name="AScale">96DPI 논리값에 곱할 배율(호출 컨트롤의 <c>Sc(1.0)</c>).</param>
    /// <param name="APPI">글자를 잴 배율 — 그리는 캔버스와 같아야 한다(호출 컨트롤의 <c>Sc(96)</c>).</param>
    class function MeasureItem(const AFont: TFont; AItem: TCaptionButtonItem; AScale: Single = 1.0;
      APPI: Integer = 96): Integer; static;
    /// <summary>호스트 버튼들의 FRect 를 좌/우 영역에 배치합니다.</summary>
    class procedure LayoutHostButtons(AItems: TCaptionButtonItems; const AFont: TFont; ALeftStart, ARightStart, AHeight: Integer;
      AScale: Single = 1.0; APPI: Integer = 96); static;
    /// <summary>
    ///   호스트 버튼들을 D2D 캔버스에 렌더합니다(상태배경+아이콘+캡션+드롭다운 화살표).
    ///   <paramref name="AEnabledFg"/>/<paramref name="ADisabledFg"/> 가 <c>clDefault</c> 이면
    ///   기존처럼 <c>Theme('text')</c>/<c>Theme('text.disabled')</c> 리터럴을 쓴다 — 인스턴스가
    ///   없는 정적 메서드라 캐스케이드는 호출측이 해석해 넘겨야 한다(Vcl.TabStyleRenderer 와 동일 구조).
    /// </summary>
    class procedure DrawHostButtons(const AD2D: TD2DCanvas; AItems: TCaptionButtonItems; AImages: TImageList = nil;
      AEnabledFg: TColor = clDefault; ADisabledFg: TColor = clDefault); static;
    /// <summary>단추 사각형 안 아래쪽 가운데에 배지 글자를 그린다(TCaptionButtonItem.Badge).</summary>
    class procedure DrawBadge(const AD2D: TD2DCanvas; const ARect: TRect; const AText: string); static;
  end;

/// <summary>이름·아이디 같은 글자로 아바타 원 색을 고른다 — 같은 글자는 늘 같은 색.</summary>
/// <param name="AKey">색을 정할 글자. 비면 팔레트의 첫 색.</param>
/// <returns>고정 팔레트 8색 중 하나. 흰 글자가 읽히는 진한 색만 담았다.</returns>
function AvatarColor(const AKey: string): TColor;

type
  /// <summary>호스트 커스텀 버튼 클릭 이벤트 콜백 타입.</summary>
  TCaptionButtonClickEvent = procedure(Sender: TObject; AItem: TCaptionButtonItem) of object;

  /// <summary>
  ///   캡션바. 메뉴 버튼 + 동적 커스텀 버튼 + 시스템 버튼(최소/최대/닫기).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TCaptionBar = class(TCustomControl, IAccessibleControl)
  private
    { 주의: 큐에 예약한 코드가 이 컨트롤이 파괴된 뒤 실행될 수 있다 — 표식을 함께 넘겨
      (TAsync.PostAlive) 그때는 아무것도 만지지 않게 한다. }
    FAlive: IAliveToken;
    FActive: Boolean;
    FBtnClose: TCaptionBarButton;
    FBtnMaximize: TCaptionBarButton;
    FBtnMenu: TCaptionBarButton;
    FBtnMinimize: TCaptionBarButton;
    FCustomButtons: TList<TCaptionBarButton>;
    FHostButtons: TCaptionButtonItems;
    FImagesLink: TImageListLink;
    FLastClickPos: TPoint;
    FLastClickTick: Cardinal;
    FMenuPopup: TPopupMenu;
    FSearchBox: TSearchBox;
    FSearchWidth: Integer;
    FShowTitle: Boolean;
    FSideControls: TList<TControl>;
    { FSideControls 와 같은 자리의 순서 값(AddSideControl 의 AOrder) }
    FSideOrders: TList<Integer>;
    FTitle: string;
    FTitleAlignment: TAlignment;

    FOnHostButtonClick: TCaptionButtonClickEvent;
    procedure SetSearchWidth(AValue: Integer);

    function  ActiveBgColor: TColor;
    function  ActiveFgColor: TColor;
    procedure ApplyChildColors;
    function  CustomButtonsWidth: Integer;
    function  GetImages: TImageList;
    function  HostButtonsWidthLeft: Integer;
    function  HostButtonsWidthRight: Integer;
    procedure HostButtonsChanged(Sender: TObject);
    function  MeasureItemWidth(AItem: TCaptionButtonItem): Integer;
    function  RightGroupLeft: Integer;
    function  SideControlsWidth: Integer;
    procedure SetActive(AValue: Boolean);
    procedure SetHostButtons(AValue: TCaptionButtonItems);
    procedure SetImages(AValue: TImageList);
    procedure SetMenuPopup(AValue: TPopupMenu);
    procedure SetShowTitle(AValue: Boolean);
    procedure SetTitle(const AValue: string);
    procedure SetTitleAlignment(AValue: TAlignment);
    function  IsColorStored: Boolean;
  protected
    function  FollowsFormFont: Boolean; override;
    { 창의 가장자리에 붙는다 — 폼의 BorderWidth 는 캡션 아래의 것이다 }
    function  AlignMargins: TRectF; override;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    /// <summary>툴팁 — 마우스 아래 호스트 단추의 <see cref="TCaptionButtonItem.Hint"/> 를 그 단추 사각형에 건다.</summary>
    procedure CMHintShow(var AMessage: TCMHintShow); message CM_HINTSHOW;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function PaintedBgColorFor(AChild: TControl): TColor; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure ThemeChanged; override;

    // IAccessibleControl — 캡션 바(시스템/커스텀 버튼 컨테이너)를 UIA TitleBar 로 노출.
    // 시스템/커스텀 버튼(FBtnMenu/FBtnMinimize/... 및 FCustomButtons)은 자체 HWND TCaptionBarButton
    // 컨트롤이라 개별 UIA 요소로 자동 노출된다. 직접 렌더되는 호스트 버튼(FHostButtons) 항목의
    // UIA 노출은 백로그.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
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
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>커스텀 버튼 ImageIndex 로 아이콘을 그릴 SVG 이미지 리스트.</summary>
    property Images: TImageList read GetImages write SetImages;

    /// <summary>
    ///   커스텀 버튼을 추가합니다. 시스템 버튼 왼쪽에 배치됩니다.
    /// </summary>
    /// <param name="AKind">
    ///   버튼 종류
    /// </param>
    /// <param name="AWidth">
    ///   버튼 너비
    /// </param>
    /// <returns>
    ///   생성된 버튼
    /// </returns>
    function AddButton(AKind: TCaptionBarButtonKind; AWidth: Integer = 36): TCaptionBarButton;
    /// <summary>
    ///   앱의 컨트롤(프로그램 이름·버전 칩 등)을 오른쪽 단추 무리 앞에 세운다. 폭과 높이는 컨트롤 것 그대로 두고 세로 가운데에 놓는다.
    /// </summary>
    /// <remarks>
    ///   제목과 메뉴바는 그만큼 비켜 선다(<see cref="ContentRight"/>) — 창이 좁아지면 제목이 먼저 줄고 컨트롤은 남는다.
    ///   보이지 않는 컨트롤은 자리를 차지하지 않는다.
    ///   주의: 왼쪽(메뉴)에 남는 폭이 너무 좁아지면 세운 컨트롤을 <b>모두 캡션바 밖으로 치운다</b> — 메뉴와 겹쳐 서는 것보다 낫다.
    ///   컨트롤의 <c>Visible</c> 은 건드리지 않으며 창이 넓어지면 돌아온다.
    ///   주의: 컨트롤의 폭이나 <c>Visible</c> 을 바꾼 뒤에는 <see cref="SideControlChanged"/> 를 부른다 — 캡션바는 자식의 크기 변화를
    ///   따로 듣지 않는다.
    /// </remarks>
    /// <param name="AControl">세울 컨트롤. 이미 세운 것이면 아무 일도 하지 않는다.</param>
    /// <param name="AOrder">여럿일 때의 순서 — 값이 큰 것이 창 단추에 가깝다(오른쪽). 같은 값끼리는 더한 순서대로다.
    ///   더한 순서와 무관하게 자리를 정하려는 부품(프로그램 칩 0, 언어·테마 단추 100)이 쓴다.</param>
    procedure AddSideControl(AControl: TControl; AOrder: Integer = 0);
    /// <summary><see cref="AddSideControl"/> 로 세운 컨트롤의 폭·표시가 바뀌었다 — 자리를 다시 잡고 호스트(메뉴바)에게도 알린다.</summary>
    procedure SideControlChanged;
    /// <summary>
    ///   지정 좌표에 해당하는 호스트 커스텀 버튼 항목을 반환합니다. 없으면 nil.
    /// </summary>
    /// <param name="AX">캡션바 클라이언트 X 좌표</param>
    /// <param name="AY">캡션바 클라이언트 Y 좌표</param>
    function ItemAtPos(AX, AY: Integer): TCaptionButtonItem;
    /// <summary>
    ///   오른쪽 단추 무리(호스트 단추·검색 상자·사용자 단추·시스템 단추)가 시작하는 X — 왼쪽 내용이 넘으면 안 되는 경계.
    /// </summary>
    /// <remarks>주의: <c>LayoutButtons</c> 와 같은 셈이다 — 그쪽에 단추를 더하면 여기도 함께 고친다.
    ///   <c>LayoutButtons</c> 가 끝나기 전(캡션바 <c>OnResize</c> 안)에도 맞는 값을 주도록 저장해 두지 않고 매번 센다.</remarks>
    function ContentRight: Integer;
    /// <summary>제목을 그리는 자리 — 왼쪽에 얹힌 컨트롤(메뉴바)의 끝에서 오른쪽 무리의 앞까지. 넘치는 제목은 끝이 말줄임된다.</summary>
    function TitleRect: TRect;
    /// <summary>캡션바 크기와 배율에 맞춰 버튼과 검색 상자의 위치와 크기를 갱신한다.</summary>
    procedure LayoutButtons;
    /// <summary>창 단추 셋을 보이거나 감추고 나머지를 다시 놓는다.</summary>
    procedure ShowWindowButtons(AClose, AMinimize, AMaximize: Boolean);

    /// <summary>
    ///   폼 활성 상태.
    /// </summary>
    property Active: Boolean read FActive write SetActive;
    /// <summary>폼을 닫는 오른쪽 끝 단추.</summary>
    property BtnClose: TCaptionBarButton read FBtnClose;
    /// <summary>폼을 최대화하거나 이전 크기로 복원하는 단추.</summary>
    property BtnMaximize: TCaptionBarButton read FBtnMaximize;
    /// <summary>왼쪽 끝 앱 아이콘 단추. 메뉴가 연결되면 햄버거 아이콘을 표시하고 클릭 시 팝업을 연다.</summary>
    property BtnMenu: TCaptionBarButton read FBtnMenu;
    /// <summary>폼을 최소화하는 단추.</summary>
    property BtnMinimize: TCaptionBarButton read FBtnMinimize;
    /// <summary>
    ///   폼 소유 호스트 커스텀 버튼 컬렉션 참조. LayoutButtons 시 FRect 계산.
    /// </summary>
    property HostButtons: TCaptionButtonItems read FHostButtons write SetHostButtons;
    /// <summary>
    ///   햄버거(메뉴) 버튼에 드롭다운 메뉴 연결 — 클릭 시 버튼 아래 팝업. 런타임 할당.
    /// </summary>
    property MenuPopup: TPopupMenu read FMenuPopup write SetMenuPopup;
    /// <summary>
    ///   검색 박스. 커맨드 팔레트용.
    /// </summary>
    property SearchBox: TSearchBox read FSearchBox;
    /// <summary>
    ///   검색 박스 너비(96DPI 기준 논리값, 기본 220). 화면에서는 현재 배율만큼 커집니다.
    /// </summary>
    property SearchWidth: Integer read FSearchWidth write SetSearchWidth;
    /// <summary>
    ///   타이틀을 캡션바에 그릴지. 기본 True.
    /// </summary>
    /// <remarks>
    ///   주의: <b>창 제목(<c>TCustomWinForm.Caption</c>)을 지우는 것과는 다르다.</b> 그것은 작업
    ///   표시줄·Alt+Tab·창 목록이 읽는 값이라 비우면 그쪽이 이름 없는 창이 된다. 이 값은
    ///   <b>캡션바에 그리는 것만</b> 끈다 — 메뉴를 캡션바에 얹어 제목까지 두면 좁아지는
    ///   앱을 위한 것이다.
    ///   <para>주의: <see cref="Title"/> 을 비우는 우회로 같은 결과를 낼 수는 있지만, 그러면
    ///   호스트가 제목을 옮겨 넣을 때마다 다시 비워야 해서 그 코드가 앱마다 생긴다.</para>
    /// </remarks>
    property ShowTitle: Boolean read FShowTitle write SetShowTitle default True;
    /// <summary>
    ///   타이틀 텍스트.
    /// </summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>
    ///   타이틀 텍스트 정렬. taLeftJustify(기본), taCenter, taRightJustify.
    /// </summary>
    property TitleAlignment: TAlignment read FTitleAlignment write SetTitleAlignment default taLeftJustify;
    /// <summary>
    ///   호스트 커스텀 버튼 클릭 시 발화됩니다.
    /// </summary>
    property OnHostButtonClick: TCaptionButtonClickEvent read FOnHostButtonClick write FOnHostButtonClick;

  published
    { 상속 프로퍼티 재노출 — public 이 아니라 published 여야 오브젝트 인스펙터에 보이고
      .dfm 에 저장된다. }
    property Align;
    property AlignWithMargins;
    /// <summary>배경색. 테마(<c>caption.bg</c>)가 정하는 색 그대로면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    property Color stored IsColorStored;
    property Height;
    property Margins;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.UITypes,
  Vcl.HtmlText,   { HtmlTextToPlain — 힌트 태그를 걷어 접근성 이름으로 }
  System.Lang,
  Vcl.Svg,
  Vcl.Style;
{$ENDREGION}

type
  TGivenColorAccess = class(TCustomControl);
  TControlAccess = class(TControl);

const
  { 96DPI 기준 논리값 — Sc 로 올려 쓴다. }
  WIN_BTN_W_96  = 46;
  MENU_BTN_W_96 = 40;
  GAP_W_96      = 20;
  { AddSideControl 로 세운 컨트롤과 그 오른쪽 이웃 사이 }
  SIDE_GAP_W_96 = 8;
  { 그 컨트롤들이 서려면 왼쪽(아이콘 단추 뒤)에 남아야 하는 폭 — 메뉴 두엇과 「»」 }
  SIDE_MIN_LEFT_W_96 = 160;
  { 이보다 좁으면 제목을 그리지 않는다 }
  TITLE_MIN_W_96 = 24;

const
  { 주의: 흰 글자를 얹으므로 밝은 색은 두지 않는다. BGR(TColor) 값이다. }
  AVATAR_PALETTE: array[0..7] of TColor = (
    $00C0602A, $002E7D32, $00A23C8E, $00B06A00,
    $003949AB, $00007C8B, $006D4C41, $00AD1457
  );

// 주의: 해시 곱셈은 넘치는 것이 정상이다 — 패키지는 OVERFLOWCHECKS ON 이라 이 함수에서만 끈다.
{$IFOPT Q+}{$DEFINE AVATAR_Q}{$Q-}{$ENDIF}
function AvatarColor(const AKey: string): TColor;
begin
  var LHash: Cardinal := 0;

  for var LCh in AKey do
  begin
    LHash := LHash * 31 + Ord(LCh);
  end;

  Result := AVATAR_PALETTE[LHash mod Cardinal(Length(AVATAR_PALETTE))];
end;
{$IFDEF AVATAR_Q}{$Q+}{$UNDEF AVATAR_Q}{$ENDIF}

{$REGION 'TCaptionButtonItem'}

constructor TCaptionButtonItem.Create(ACollection: TCollection);
begin
  inherited;
  FAction := caCustom;
  FAlign := cbaRight;
  FEnabled := True;
  FImageIndex := -1;
  FStyle := cbsButton;
  FVisible := True;
end;

procedure TCaptionButtonItem.SetAction(AValue: TCaptionButtonAction);
begin
  if FAction <> AValue then
  begin
    FAction := AValue;

    { Style 미지정 시 Action 에 맞춰 자동 보정 (명시되면 유지) }
    if not FStyleAssigned then
    begin
      case AValue of
        caDropdown:
          FStyle := cbsDropdown;
        caStayOnTop:
          FStyle := cbsToggle;
      else
        FStyle := cbsButton;
      end;
    end;

    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetStyle(AValue: TCaptionButtonStyle);
begin
  FStyleAssigned := True;
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetAlign(AValue: TCaptionButtonAlign);
begin
  if FAlign <> AValue then
  begin
    FAlign := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetAvatarText(const AValue: string);
begin
  if FAvatarText <> AValue then
  begin
    FAvatarText := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetBadge(const AValue: string);
begin
  if FBadge <> AValue then
  begin
    FBadge := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetDropdownMenu(AValue: TPopupMenu);
begin
  if FDropdownMenu <> AValue then
  begin
    FDropdownMenu := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TCaptionButtonItems'}

{$REGION 'TCaptionButtonItem (LinkedAction)'}
destructor TCaptionButtonItem.Destroy;
begin
  FreeAndNil(FActionLink);

  inherited;
end;

function TCaptionButtonItem.GetLinkedAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TCaptionButtonItem.SetLinkedAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TCaptionButtonItem.ActionShownOn: TControl;
begin
  Result := if (Collection <> nil) and (Collection.Owner is TControl) then TControl(Collection.Owner) else nil;
end;

procedure TCaptionButtonItem.ActionChanged;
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
  if (icImage in LAct.Changes) and (LAct.ImageName <> '') then
  begin
    IconName := LAct.ImageName;
  end;
end;

procedure TCaptionButtonItem.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;
{$ENDREGION}

constructor TCaptionButtonItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TCaptionButtonItem);
end;

function TCaptionButtonItems.Add: TCaptionButtonItem;
begin
  Result := TCaptionButtonItem(inherited Add);
end;

function TCaptionButtonItems.Add(const ACaption, AIconName: string;
  AAction: TCaptionButtonAction): TCaptionButtonItem;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.IconName := AIconName;
  Result.Action := AAction;
end;

function TCaptionButtonItems.GetItem(AIndex: Integer): TCaptionButtonItem;
begin
  Result := TCaptionButtonItem(inherited Items[AIndex]);
end;

procedure TCaptionButtonItems.Update(AItem: TCollectionItem);
begin
  inherited;

  // 항목 추가/변경/삭제 → 호스트 캡션바가 재레이아웃하도록 통지
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TCaptionBar'}

function TCaptionBar.FollowsFormFont: Boolean;
begin
  { Windows 의 글꼴이다 — 폼의 Font 를 따르지 않는다(델파이도) }
  Result := False;
end;

function TCaptionBar.IsColorStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, PlainColor = Theme('caption.bg'));
end;

procedure TCaptionBar.SetSearchWidth(AValue: Integer);
begin
  if FSearchWidth <> AValue then
  begin
    FSearchWidth := AValue;

    { 검색 상자 폭이 바뀌면 오른쪽 단추들의 자리가 함께 밀린다. }
    LayoutButtons;
    Invalidate;
  end;
end;

constructor TCaptionBar.Create(AOwner: TComponent);
begin
  FAlive := TAsync.NewAliveToken;
  inherited;
  KeepsPlace := True;

  FActive := True;
  FShowTitle := True;
  FTitleAlignment := taLeftJustify;
  ControlStyle := ControlStyle + [csAcceptsControls, csCaptureMouse, csOpaque];
  GiveColor(Theme('caption.bg'));
  Height := 30;
  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 폭이 0 이면 폼에서 보이지 않는다. }
  Width := 300;

  FImagesLink := TImageListLink.Create(Self);
  FCustomButtons := TList<TCaptionBarButton>.Create;
  FSideControls := TList<TControl>.Create;
  FSideOrders := TList<Integer>.Create;

  { 왼쪽 고정 버튼 — 기본은 <b>앱 아이콘</b>이다. 메뉴가 붙어 있지도 않은 폼에 누를 것이
    없는 햄버거가 뜨면 안 된다. MenuPopup 을 지정하면 그때 햄버거로 바뀐다(SetMenuPopup). }
  FBtnMenu := TCaptionBarButton.Create(Self);
  FBtnMenu.Parent := Self;
  FBtnMenu.SetBounds(0, 0, Sc(MENU_BTN_W_96), Height);
  FBtnMenu.Kind := cbkAppIcon;

  { 시스템 버튼 (오른쪽, 수동 배치) }
  FBtnMinimize := TCaptionBarButton.Create(Self);
  FBtnMinimize.Parent := Self;
  FBtnMinimize.Kind := cbkMinimize;

  FBtnMaximize := TCaptionBarButton.Create(Self);
  FBtnMaximize.Parent := Self;
  FBtnMaximize.Kind := cbkMaximize;

  FBtnClose := TCaptionBarButton.Create(Self);
  FBtnClose.Parent := Self;
  FBtnClose.Kind := cbkClose;

  { 검색 박스 (커맨드 팔레트) }
  FSearchWidth := 220;
  FSearchBox := TSearchBox.Create(Self);
  FSearchBox.Parent := Self;
  FSearchBox.PlaceholderKey := 'cmd.command_palette';
  FSearchBox.Placeholder := SLangDef('cmd.command_palette', '명령 팔레트 (F11)');
  FSearchBox.Visible := False;
end;

function TCaptionBar.AlignMargins: TRectF;
begin
  Result := inherited AlignMargins;

  if Parent is Vcl.Base.Forms.TForm then
  begin
    Result := Vcl.Base.Forms.TForm(Parent).BarMargins(Result);
  end;
end;

destructor TCaptionBar.Destroy;
begin
  FAlive.Alive := False;

  { 주의: <b>남에게 걸어 둔 콜백을 끊는다.</b> FHostButtons 는 내가 만든 것이 아니라
    호스트(폼)의 컬렉션이라 <b>나보다 오래 산다</b> — 여기서 떼지 않으면 그 컬렉션이
    다음에 바뀔 때 <b>해제된 나</b>의 메서드를 부른다.
    주의: SetHostButtons 는 교체할 때 이전 값에서 떼어 준다. 그 짝이 소멸자에 없었다 —
    "바꿀 때는 챙기고 없앨 때는 잊는" 전형이다. }
  if Assigned(FHostButtons) then
  begin
    FHostButtons.OnChange := nil;
  end;

  FCustomButtons.Free;
  FreeAndNil(FSideControls);
  FreeAndNil(FSideOrders);
  FreeAndNil(FImagesLink);

  inherited;
end;

function TCaptionBar.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TCaptionBar.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TCaptionBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  { 빌려 쓰는 메뉴가 해제되면 놓는다 }
  if (AOperation = opRemove) and (AComponent = FMenuPopup) then
  begin
    FMenuPopup := nil;
  end;
  { 주의: 앱이 세운 컨트롤은 대개 폼이 주인이라 나보다 먼저 해제될 수 있다 — 목록에 남으면 다음 배치가 해제된 것을 만진다. }
  if (AOperation = opRemove) and Assigned(FSideControls) and (AComponent is TControl) then
  begin
    var LPlace := FSideControls.IndexOf(TControl(AComponent));
    if LPlace >= 0 then
    begin
      FSideControls.Delete(LPlace);
      FSideOrders.Delete(LPlace);
    end;
  end;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

function TCaptionBar.ActiveBgColor: TColor;
begin
  { 주의: Windows 표준처럼 <b>포커스를 잃은 창은 캡션 색이 다르다</b> — 여러 창 가운데 어느 것이
    입력을 받는지 캡션만 보고 알 수 있어야 한다. }
  if FActive then
  begin
    Result := Theme('caption.bg');
  end
  else
  begin
    Result := Theme('caption.bg.inactive');
  end;
end;

function TCaptionBar.ActiveFgColor: TColor;
begin
  { Windows 표준: 포커스를 잃은 창은 제목과 단추의 글자가 흐려진다 }
  if FActive then
    Result := Theme('text')
  else
    Result := ThemeColorOr('caption.fg.inactive', Theme('text.disabled'));
end;

function TCaptionBar.PaintedBgColorFor(AChild: TControl): TColor;
begin
  { 주의: 자식(메뉴바·앱의 칩 등)이 ParentBgColor 로 물으면 <b>지금 칠한 색</b>(활성/비활성)을 준다. }
  Result := ActiveBgColor;
end;

procedure TCaptionBar.ApplyChildColors;
begin
  { 주의: 자식의 Color 를 지금 바탕색으로 — 캡션 단추·메뉴바는 Color 로 바탕을 칠한다. }
  var LBg := ActiveBgColor;
  GiveColor(LBg);

  for var I := 0 to ControlCount - 1 do
  begin
    { 라이브러리가 주는 색이다 — 앱이 정한 Color 로 바탕을 칠하는 컨트롤(목록·진행 막대)까지 덮어 칠하지 않는다 }
    if (Controls[I] is TCustomControl) and TGivenColorAccess(Controls[I]).PaintsChosenColor then
    begin
      TGivenColorAccess(Controls[I]).GiveColor(LBg);
    end
    else
    begin
      TControlAccess(Controls[I]).Color := LBg;
    end;
  end;
end;

function TCaptionBar.AddButton(AKind: TCaptionBarButtonKind; AWidth: Integer): TCaptionBarButton;
begin
  Result := TCaptionBarButton.Create(Self);
  Result.Parent := Self;
  Result.Kind := AKind;
  Result.Width := AWidth;
  FCustomButtons.Add(Result);
  LayoutButtons;
end;

procedure TCaptionBar.AddSideControl(AControl: TControl; AOrder: Integer);
begin
  if (AControl = nil) or FSideControls.Contains(AControl) then
  begin
    Exit;
  end;

  AControl.FreeNotification(Self);
  AControl.Parent := Self;

  { 순서 값이 더 큰 첫 컨트롤 앞에 — 같은 값끼리는 더한 순서가 남는다. 목록의 뒤쪽이 창 단추에 가깝다(LayoutButtons). }
  var LPlace := FSideControls.Count;
  for var I := 0 to FSideOrders.Count - 1 do
  begin
    if FSideOrders[I] > AOrder then
    begin
      LPlace := I;
      Break;
    end;
  end;

  FSideControls.Insert(LPlace, AControl);
  FSideOrders.Insert(LPlace, AOrder);
  SideControlChanged;
end;

procedure TCaptionBar.SideControlChanged;
begin
  LayoutButtons;
  Invalidate;
  { 주의: 메뉴바의 폭 한도는 호스트가 캡션바의 OnResize 에서 ContentRight 로 다시 센다(TMainForm.CenterMenuBar) —
    오른쪽 무리의 폭이 바뀐 것은 크기가 바뀐 것과 같은 일이라 같은 통로로 알린다. }
  if Assigned(OnResize) then
  begin
    OnResize(Self);
  end;
end;

function TCaptionBar.SideControlsWidth: Integer;
begin
  Result := 0;
  if FSideControls = nil then
  begin
    Exit;
  end;

  for var I := 0 to FSideControls.Count - 1 do
  begin
    if FSideControls[I].Visible then
    begin
      Inc(Result, Round(FSideControls[I].Width) + Sc(SIDE_GAP_W_96));
    end;
  end;

  { 주의: 자리가 없으면 0 — 이때 LayoutButtons 는 이 컨트롤들을 밖으로 치운다. 한도보다 좁은 폭을 메뉴바에 주면
    메뉴바가 줄지 못하고 컨트롤 밑으로 들어간다. }
  if RightGroupLeft - Result < Sc(MENU_BTN_W_96) + Sc(SIDE_MIN_LEFT_W_96) then
  begin
    Result := 0;
  end;
end;

function TCaptionBar.CustomButtonsWidth: Integer;
begin
  Result := 0;

  for var I := 0 to FCustomButtons.Count - 1 do
  begin
    if FCustomButtons[I].Visible then
      Inc(Result, FCustomButtons[I].Width);
  end;
end;

function TCaptionBar.HostButtonsWidthLeft: Integer;
begin
  { 주의: 왼쪽 호스트 버튼이 차지하는 폭. 제목은 이만큼 밀려나야 한다 —
    안 그러면 버튼이 제목 글자 위에 겹쳐 그려진다(리본 QAT 를 캡션에 올렸을 때 드러났다). }
  Result := 0;
  if FHostButtons = nil then
  begin
    Exit;
  end;

  for var I := 0 to FHostButtons.Count - 1 do
  begin
    var LItem := FHostButtons[I];
    if LItem.Visible and (LItem.FAlign = cbaLeft) and
       ((LItem.FCaption <> '') or (LItem.FIconName <> '')) then
    begin
      Inc(Result, MeasureItemWidth(LItem));
    end;
  end;
end;

function TCaptionBar.HostButtonsWidthRight: Integer;
begin
  Result := 0;
  if FHostButtons = nil then
  begin
    Exit;
  end;

  for var I := 0 to FHostButtons.Count - 1 do
  begin
    var LItem := FHostButtons[I];
    if LItem.Visible and (LItem.FAlign = cbaRight) and
       ((LItem.FCaption <> '') or (LItem.FIconName <> '')) then
    begin
      Inc(Result, MeasureItemWidth(LItem));
    end;
  end;
end;

function TCaptionBar.ContentRight: Integer;
begin
  Result := RightGroupLeft - SideControlsWidth;
end;

function TCaptionBar.RightGroupLeft: Integer;
begin
  Result := ClientWidth;

  if FBtnClose.Visible then
  begin
    Dec(Result, Sc(WIN_BTN_W_96));
  end;

  if FBtnMaximize.Visible then
  begin
    Dec(Result, Sc(WIN_BTN_W_96));
  end;

  if FBtnMinimize.Visible then
  begin
    Dec(Result, Sc(WIN_BTN_W_96));
  end;

  if FCustomButtons.Count > 0 then
  begin
    Dec(Result, Sc(GAP_W_96) + CustomButtonsWidth);
  end;

  if (FSearchBox <> nil) and FSearchBox.Visible then
  begin
    Dec(Result, Sc(GAP_W_96) + Sc(FSearchWidth));
  end;

  Dec(Result, HostButtonsWidthRight);
end;

procedure TCaptionBar.ShowWindowButtons(AClose, AMinimize, AMaximize: Boolean);
begin
  FBtnClose.Visible := AClose;
  FBtnMinimize.Visible := AMinimize;
  FBtnMaximize.Visible := AMaximize;
  LayoutButtons;
  Invalidate;
end;

procedure TCaptionBar.LayoutButtons;
begin
  var LH := ClientHeight;
  var LRight := ClientWidth;

  { 메뉴 버튼 (항상 0,0 고정) — <b>정사각</b>으로 잡는다.
    주의: <b>캡션 높이보다 넓으면 아이콘 오른쪽에 빈 띠가 남는다.</b> 그 자체로는 눈에 띄지
    않지만, 바로 옆에 메뉴바가 붙는 폼(TMainForm)에서는 그 띠와 메뉴바 자신의 여백이
    더해져 <b>아이콘과 첫 메뉴 사이가 뜬다</b>(캡션 높이 34에 버튼 폭 40 이면, 메뉴바
    가장자리 4 + 항목 여백 8 이 더해져 아이콘 끝에서 첫 메뉴까지 24px).
    높이에 맞추면 그 띠가 없어지고, 히트 영역도 정사각이라 어느 배율에서든 일정하다.
    주의: <c>System.Math.</c> 로 한정한다 — 컨트롤 멤버가 RTL 의 <c>Min</c> 을 가려 E2066 이 난다. }
  FBtnMenu.SetBounds(0, 0, System.Math.Min(Sc(MENU_BTN_W_96), LH), LH);

  { 시스템 버튼: 닫기 → 최대 → 최소 }
  if FBtnClose.Visible then
  begin
    Dec(LRight, Sc(WIN_BTN_W_96));
    FBtnClose.SetBounds(LRight, 0, Sc(WIN_BTN_W_96), LH);
  end;

  if FBtnMaximize.Visible then
  begin
    Dec(LRight, Sc(WIN_BTN_W_96));
    FBtnMaximize.SetBounds(LRight, 0, Sc(WIN_BTN_W_96), LH);
  end;

  if FBtnMinimize.Visible then
  begin
    Dec(LRight, Sc(WIN_BTN_W_96));
    FBtnMinimize.SetBounds(LRight, 0, Sc(WIN_BTN_W_96), LH);
  end;

  { 여백 (커스텀 버튼이 있을 때만) }
  if FCustomButtons.Count > 0 then
    Dec(LRight, Sc(GAP_W_96));

  { 커스텀 버튼: 역순 배치 (마지막 추가 = 시스템 버튼에 가까움) }
  for var I := FCustomButtons.Count - 1 downto 0 do
  begin
    if FCustomButtons[I].Visible then
    begin
      Dec(LRight, FCustomButtons[I].Width);
      FCustomButtons[I].SetBounds(LRight, 0, FCustomButtons[I].Width, LH);
    end;
  end;

  { 검색 박스: 커스텀 버튼 왼쪽 (언어 선택 왼쪽) }
  if (FSearchBox <> nil) and FSearchBox.Visible then
  begin
    Dec(LRight, Sc(GAP_W_96));
    { 주의: SearchWidth 는 96DPI 논리값이다 — 제목 영역 계산(Paint)과 같은 Sc 로 올린다. }
    var LBoxH := LH - Sc(8);
    var LBoxTop := (LH - LBoxH) div 2;
    Dec(LRight, Sc(FSearchWidth));
    FSearchBox.SetBounds(LRight, LBoxTop, Sc(FSearchWidth), LBoxH);
  end;

  { 호스트 커스텀 버튼 (직접 렌더) — 좌/우 영역 분리 배치 }
  TCaptionButtonRenderer.LayoutHostButtons(FHostButtons, Font, Sc(MENU_BTN_W_96) + Sc(GAP_W_96), LRight, LH, Sc(1.0),
    Sc(96));

  { 앱이 세운 컨트롤: 오른쪽 무리의 맨 앞(호스트 단추 왼쪽). 역순 — 나중에 더한 것이 단추에 가깝다.
    주의: ContentRight·SideControlsWidth 와 같은 셈이다. }
  if FSideControls <> nil then
  begin
    var LFits := SideControlsWidth > 0;
    LRight := RightGroupLeft;
    for var I := FSideControls.Count - 1 downto 0 do
    begin
      var LSide := FSideControls[I];
      if not LSide.Visible then
      begin
        Continue;
      end;

      if LFits then
      begin
        Dec(LRight, Round(LSide.Width) + Sc(SIDE_GAP_W_96));
        LSide.SetBounds(LRight, (LH - Round(LSide.Height)) div 2, LSide.Width, LSide.Height);
      end
      else
      begin
        { 자리가 없다 — 왼쪽 밖으로. 크기는 그대로 둔다(돌아올 때 쓴다). }
        LSide.SetBounds(-Round(LSide.Width) - 1, (LH - Round(LSide.Height)) div 2, LSide.Width, LSide.Height);
      end;
    end;
  end;
end;

class function TCaptionButtonRenderer.HitTest(AItems: TCaptionButtonItems; AX, AY: Integer): TCaptionButtonItem;
begin
  Result := nil;
  if AItems = nil then
  begin
    Exit;
  end;

  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if LItem.Visible and (not LItem.FRect.IsEmpty) and LItem.FRect.Contains(Point(AX, AY)) then
    begin
      Exit(LItem);
    end;
  end;
end;

class function TCaptionButtonRenderer.MeasureItem(const AFont: TFont; AItem: TCaptionButtonItem; AScale: Single;
  APPI: Integer): Integer;
const
  CPadH    = 10;
  CIconW   = 16;
  CAvatarW = 20;
  CArrowW  = 12;
  CGap     = 4;
begin
  { 주의: 상수는 96DPI 논리값이다 — DrawHostButtons 가 캔버스 배율(ScaledPx)로 같은 값을 올려 그리므로
    여기서도 올려야 잰 폭 안에 아이콘·글자·화살표가 들어간다. }
  Result := Round(CPadH * AScale) * 2;

  var LIsAvatar := AItem.FStyle = cbsAvatar;
  var LHasIcon := LIsAvatar or (AItem.FIconName <> '') or (AItem.FImageIndex >= 0);

  if LIsAvatar then
  begin
    Inc(Result, Round(CAvatarW * AScale));
  end
  else
  if LHasIcon then
  begin
    Inc(Result, Round(CIconW * AScale));
  end;

  if AItem.FCaption <> '' then
  begin
    { 주의: <b>그리는 배율로 잰다</b>(안 그러면 125% 에서 「로그인」 이 「로…」로 잘린다).
      배율 없이 재면 <b>글꼴이 기억하는 배율</b>(Font.PixelsPerInch)을 쓰는데, 그 값은 VCL 이 배율을
      맞추기 전에는 96 에 남는다 — 그리는 캔버스는 창의 실제 DPI(120)라 칸이 글자보다 좁게 잡힌다.
      부르는 컨트롤이 그리는 배율(Sc(96) — 창의 실제 DPI)을 APPI 로 넘기고, 글자는 그 값으로 잰다. }
    Inc(Result, D2DMeasureTextWidth(AFont, AItem.FCaption, APPI));

    if LHasIcon then
    begin
      Inc(Result, Round(CGap * AScale));
    end;
  end;

  if (AItem.FStyle = cbsDropdown) or Assigned(AItem.FDropdownMenu) then
  begin
    Inc(Result, Round(CArrowW * AScale));
  end;
end;

class procedure TCaptionButtonRenderer.LayoutHostButtons(AItems: TCaptionButtonItems; const AFont: TFont; ALeftStart, ARightStart, AHeight: Integer;
  AScale: Single; APPI: Integer);
begin
  if AItems = nil then
  begin
    Exit;
  end;

  var LLeftX := ALeftStart;
  var LRight := ARightStart;
  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if (not LItem.Visible) or ((LItem.FStyle <> cbsAvatar) and (LItem.FCaption = '') and
      (LItem.FIconName = '') and (LItem.FImageIndex < 0)) then
    begin
      LItem.FRect := TRect.Empty;
      Continue;
    end;

    var LW := MeasureItem(AFont, LItem, AScale, APPI);
    if LItem.FAlign = cbaRight then
    begin
      if LRight - LW < LLeftX then
      begin
        LItem.FRect := TRect.Empty;
        Continue;
      end;

      Dec(LRight, LW);
      LItem.FRect := Rect(LRight, 0, LRight + LW, AHeight);
    end
    else
    begin
      if LLeftX + LW > LRight then
      begin
        LItem.FRect := TRect.Empty;
        Continue;
      end;

      LItem.FRect := Rect(LLeftX, 0, LLeftX + LW, AHeight);
      Inc(LLeftX, LW);
    end;
  end;
end;

class procedure TCaptionButtonRenderer.DrawHostButtons(const AD2D: TD2DCanvas; AItems: TCaptionButtonItems; AImages: TImageList;
  AEnabledFg: TColor; ADisabledFg: TColor);
begin
  if AItems = nil then
  begin
    Exit;
  end;

  if AEnabledFg = clDefault then
  begin
    AEnabledFg := Theme('text');
  end;

  if ADisabledFg = clDefault then
  begin
    ADisabledFg := Theme('text.disabled');
  end;

  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if (not LItem.Visible) or LItem.FRect.IsEmpty then
    begin
      Continue;
    end;

    { 상태 배경: 토글 on / 눌림 / 호버. caption.button.hover 토큰 미정의이므로 IsDarkTheme 기반 fallback 사용 }
    if LItem.FPressed or LItem.FHovered then
    begin
      var LHoverColor: TColor;
      if IsDarkTheme then
        LHoverColor := $3E3E3E
      else
        LHoverColor := $D8D8D8;

      AD2D.FillRect(LItem.FRect, LHoverColor);
    end;

    { 아이콘 렌더 — 중앙 수직 정렬. Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
    var LIconRight := LItem.FRect.Left + AD2D.ScaledPx(10);

    if LItem.FStyle = cbsAvatar then
    begin
      { 색 원 + 머리글자 — 색은 이름에서 정해 같은 사람은 늘 같은 색이다. }
      var LSize := AD2D.ScaledPx(20);
      var LTop := LItem.FRect.Top + (LItem.FRect.Height - LSize) div 2;
      var LCircle := Rect(LIconRight, LTop, LIconRight + LSize, LTop + LSize);
      { 주의: 색의 열쇠는 이름이다 — 캡션을 비운 아바타(원 하나)는 접근성 이름(「계정: 이름」)으로 가른다.
        머리글자로 가르면 첫 글자가 같은 사람이 모두 같은 색이 된다. }
      var LKey := LItem.FCaption;

      if LKey = '' then
      begin
        LKey := LItem.FAccessibleName;
      end;

      if LKey = '' then
      begin
        LKey := LItem.FAvatarText;
      end;

      AD2D.FillEllipse(LCircle, AvatarColor(LKey));

      if LItem.FAvatarText <> '' then
      begin
        { 주의: 패딩 0·트리밍 끔 — 원이 좁아 기본값이면 머리글자가 「…」로 잘린다. }
        AD2D.DrawTextRect(LCircle, LItem.FAvatarText, taCenter, clWhite, 1.0, 0, False);
      end
      else
      begin
        var LGlyph := AD2D.ScaledPx(14);
        SvgIcons.Draw('user', AD2D, LCircle.Left + (LSize - LGlyph) div 2,
          LCircle.Top + (LSize - LGlyph) div 2, LGlyph, clWhite);
      end;

      Inc(LIconRight, LSize + AD2D.ScaledPx(4));
    end
    else
    begin
      var LCapIcon := ItemIcon(AImages, LItem.FImageIndex, LItem.FIconName);
      if LCapIcon <> nil then
      begin
        var LIconSize := AD2D.ScaledPx(16);
        var LIconX := LIconRight;
        var LIconY := LItem.FRect.Top + (LItem.FRect.Height - LIconSize) div 2;
        var LIconColor: TColor;
        if LItem.FEnabled then
          LIconColor := AEnabledFg
        else
          LIconColor := ADisabledFg;

        { 주의: 색 아이콘(풀 SVG)은 비활성 색을 받아도 제 색이라 선명하다 — DrawState 가 옅게 그린다. }
        LCapIcon.DrawState(AD2D, LIconX, LIconY, LIconSize, LIconColor, LItem.FEnabled);
        Inc(LIconRight, LIconSize + AD2D.ScaledPx(4));
      end;
    end;

    { 캡션 텍스트 렌더 }
    if LItem.FCaption <> '' then
    begin
      var LTxtRight := LItem.FRect.Right - AD2D.ScaledPx(10);
      if (LItem.FStyle = cbsDropdown) or Assigned(LItem.FDropdownMenu) then
        Dec(LTxtRight, AD2D.ScaledPx(14));

      var LTxtRect := Rect(LIconRight, LItem.FRect.Top, LTxtRight, LItem.FRect.Bottom);
      var LTextColor: TColor;
      if LItem.FEnabled then
        LTextColor := AEnabledFg
      else
        LTextColor := ADisabledFg;

      { 주의: <b>패딩을 두 번 세고 있었다.</b> MeasureItem 이 좌우 <c>CPadH</c> 를 잡아 폭을
    정하고, 그리는 쪽이 그 폭에서 같은 값을 다시 빼 <c>LTxtRect</c> 를 만든다 — 그러면
    사각형의 폭이 <b>정확히 글자 폭</b>이다. 그런데 <c>DrawTextRect</c> 의 <c>APadding</c>
    기본값이 4 이고 <b>좌우 양쪽</b>에 들어가므로, 쓸 수 있는 폭이 글자 폭보다 8 작아진다.
    그러면 <c>ATrimming</c>(기본 True)이 「…」로 잘라 버린다.
    주의: 영문은 한 글자쯤 잘려 눈에 잘 안 띄지만, 한글은 글자가 넓어 두 글자 캡션에서
    한 글자가 통째로 사라진다(「등록」→「등…」) — 한글에서 <b>먼저 보였을 뿐</b>
    한글 측정 문제가 아니었다.
    레이아웃이 이미 여백을 잡았으니 그릴 때는 <b>0</b> 이다. }
  AD2D.DrawTextRect(LTxtRect, LItem.FCaption, taLeftJustify, LTextColor, 1.0, 0);
    end;

    { 드롭다운 화살표 ▾ — Style=cbsDropdown 이거나 DropdownMenu 가 연결된 경우.
      주의: 아바타에는 달지 않는다 — 로그인 단추처럼 원 하나로 선다. }
    if (LItem.FStyle = cbsDropdown) or Assigned(LItem.FDropdownMenu) then
    begin
      var LArrowName := 'chevron-down';
      var LArrowSize := AD2D.ScaledPx(10);
      var LArrowX := LItem.FRect.Right - AD2D.ScaledPx(14);
      var LArrowY := LItem.FRect.Top + (LItem.FRect.Height - LArrowSize) div 2;
      var LArrowColor: TColor;
      if LItem.FEnabled then
        LArrowColor := AEnabledFg
      else
        LArrowColor := ADisabledFg;

      SvgIcons.Draw(LArrowName, AD2D, LArrowX, LArrowY, LArrowSize, LArrowColor);
    end;
  end;

  { 배지 — 단추들을 다 그린 뒤에 얹는다(옆 단추의 바탕에 덮이지 않게) }
  for var J := 0 to AItems.Count - 1 do
  begin
    var LBadgeItem := AItems[J];

    if LBadgeItem.FVisible and (LBadgeItem.FBadge <> '') and not LBadgeItem.FRect.IsEmpty then
    begin
      DrawBadge(AD2D, LBadgeItem.FRect, LBadgeItem.FBadge);
    end;
  end;
end;

class procedure TCaptionButtonRenderer.DrawBadge(const AD2D: TD2DCanvas; const ARect: TRect; const AText: string);

  function BadgeColor(const AKey, AFallback: string): TColor;
  begin
    Result := ThemeColorOr(AKey, Theme(AFallback));
  end;

begin
  var LFamily := AD2D.FontFamily;
  var LSize := AD2D.FontSize;
  var LBold := AD2D.FontBold;
  var LItalic := AD2D.FontItalic;

  { 리본의 키팁과 같은 모양: 한 단계 작은 굵은 글꼴, 대상 사각형 안 아래쪽 가운데 }
  AD2D.SetFont(LFamily, LSize - 1, True);
  try
    var LTextSize := AD2D.MeasureText(AText);
    var LPad := AD2D.ScaledPx(3);
    var LWidth := Round(LTextSize.cx) + LPad * 2;
    var LHeight := Round(LTextSize.cy) + LPad;
    var LLeft := ARect.Left + (ARect.Width - LWidth) div 2;
    var LTop := Max(ARect.Top, ARect.Bottom - LHeight - AD2D.ScaledPx(1));
    var LBox := Rect(LLeft, LTop, LLeft + LWidth, LTop + LHeight);

    AD2D.FillRoundRect(LBox, AD2D.ScaledPx(2), BadgeColor('keytip.bg', 'tooltip.bg'));
    AD2D.DrawRoundRectOutline(LBox, AD2D.ScaledPx(2), BadgeColor('keytip.border', 'tooltip.border'));
    AD2D.DrawText(AText, LBox.Left + LPad, LBox.Top + LPad div 2, BadgeColor('keytip.fg', 'tooltip.fg'));
  finally
    AD2D.SetFont(LFamily, LSize, LBold, LItalic);
  end;
end;

function TCaptionBar.ItemAtPos(AX, AY: Integer): TCaptionButtonItem;
begin
  Result := TCaptionButtonRenderer.HitTest(FHostButtons, AX, AY);
end;

function TCaptionBar.MeasureItemWidth(AItem: TCaptionButtonItem): Integer;
begin
  Result := TCaptionButtonRenderer.MeasureItem(Font, AItem, Sc(1.0), Sc(96));
end;

procedure TCaptionBar.SetHostButtons(AValue: TCaptionButtonItems);
begin
  if FHostButtons <> nil then
  begin
    FHostButtons.OnChange := nil;
  end;

  FHostButtons := AValue;

  if AValue <> nil then
  begin
    AValue.OnChange := HostButtonsChanged;
  end;

  LayoutButtons;
  Invalidate;
end;

procedure TCaptionBar.HostButtonsChanged(Sender: TObject);
begin
  LayoutButtons;
  Invalidate;
end;

procedure TCaptionBar.SetMenuPopup(AValue: TPopupMenu);
begin
  if Assigned(FMenuPopup) and (FMenuPopup <> AValue) then
  begin
    FMenuPopup.RemoveFreeNotification(Self);
  end;

  FMenuPopup := AValue;
  if Assigned(FMenuPopup) then
  begin
    FMenuPopup.FreeNotification(Self);
  end;

  { 메뉴가 붙으면 햄버거, 떼면 앱 아이콘으로 되돌린다. }
  if AValue <> nil then
  begin
    FBtnMenu.Kind := cbkMenu;
  end
  else
  begin
    FBtnMenu.Kind := cbkAppIcon;
  end;

  if AValue <> nil then
  begin
    FBtnMenu.OnAction :=
      procedure
      begin
        // 버튼 Click 은 MouseUp 처리 중 발생한다. 여기서 즉시 Popup 하면 직후
        // 버튼/폼 이벤트 마무리로 팝업이 곧장 비활성화(WMActivate WA_INACTIVE)되어
        // 닫혀버린다. 이벤트 종료 후로 지연 실행해 팝업이 포커스를 유지하게 한다.
        { 주의: FMenuPopup 을 읽는 것도 이 바가 살아 있을 때만 뜻이 있다 — 표식을 함께 넘긴다. }
        TAsync.PostAlive(FAlive,
          procedure
          begin
            if FMenuPopup <> nil then
            begin
              var LPt := ClientToScreen(Point(FBtnMenu.Left, FBtnMenu.Top + FBtnMenu.Height));
              FMenuPopup.Popup(LPt.X, LPt.Y);
            end;
          end);
      end;
  end
  else
  begin
    FBtnMenu.OnAction := nil;
  end;
end;

procedure TCaptionBar.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if FHostButtons <> nil then
  begin
    var LChanged := False;
    for var I := 0 to FHostButtons.Count - 1 do
    begin
      if FHostButtons[I].FHovered then
      begin
        FHostButtons[I].FHovered := False;
        LChanged := True;
      end;
    end;

    if LChanged then
    begin
      Invalidate;
    end;
  end;
end;

procedure TCaptionBar.CMHintShow(var AMessage: TCMHintShow);
begin
  var LItem := ItemAtPos(AMessage.HintInfo.CursorPos.X, AMessage.HintInfo.CursorPos.Y);

  var LHint := '';
  if Assigned(LItem) then
  begin
    LHint := GetShortHint(LItem.Hint);
  end;

  if LHint = '' then
  begin
    inherited;

    Exit;
  end;

  AnswerPartHint(AMessage, LHint, LItem.FRect);
end;

procedure TCaptionBar.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FHostButtons = nil then
  begin
    Exit;
  end;

  var LHit := ItemAtPos(AX, AY);
  var LChanged := False;
  for var I := 0 to FHostButtons.Count - 1 do
  begin
    var LWant := FHostButtons[I] = LHit;
    if FHostButtons[I].FHovered <> LWant then
    begin
      FHostButtons[I].FHovered := LWant;
      LChanged := True;
    end;
  end;

  if LChanged then
  begin
    Invalidate;
  end;
end;

procedure TCaptionBar.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { Windows: 캡션을 오른쪽 버튼으로 누르면 창의 시스템 메뉴(앱 아이콘을 누른 것과 같은 메뉴).
    주의: 캡션바 띠는 클라이언트 영역이라(TFramelessForm.WMNCHitTest) Windows 가 대신 띄워 주지 않는다.
    단추 위(호스트 버튼)와 앱이 제 메뉴(PopupMenu)를 단 캡션바는 건드리지 않는다. }
  if (AButton = mbRight) and (ItemAtPos(AX, AY) = nil) and (PopupMenu = nil) then
  begin
    var LAt := ClientToScreen(Point(AX, AY));
    TAsync.PostAlive(FAlive,
      procedure
      begin
        PopupFormSystemMenu(GetParentForm(Self), LAt);
      end);
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LHit := ItemAtPos(AX, AY);

  if FHostButtons <> nil then
  begin
    var LChanged := False;
    for var I := 0 to FHostButtons.Count - 1 do
    begin
      if FHostButtons[I].FPressed then
      begin
        FHostButtons[I].FPressed := False;
        LChanged := True;
      end;
    end;

    if (LHit <> nil) and LHit.FEnabled and Assigned(FOnHostButtonClick) then
    begin
      FOnHostButtonClick(Self, LHit);
    end;

    if LChanged then
    begin
      Invalidate;
    end;
  end;
end;

procedure TCaptionBar.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 호스트 커스텀 버튼 히트 — 활성 버튼만 가로채 드래그/더블클릭 전파 차단 }
  var LHit := ItemAtPos(AX, AY);
  if (LHit <> nil) and LHit.FEnabled then
  begin
    LHit.FPressed := True;
    Invalidate;
    Exit;
  end;

  var LForm := GetParentForm(Self);
  if LForm = nil then
  begin
    Exit;
  end;

  { 더블클릭 직접 판정 — 아래 WM_NCLBUTTONDOWN(HTCAPTION) 이동 루프가 OS 의 표준
    더블클릭(WM_NCLBUTTONDBLCLK) 생성을 가로채므로, 시간·거리로 직접 감지한다. }
  var LTick := GetTickCount;
  var LIsDouble := (LTick - FLastClickTick <= GetDoubleClickTime)
    and (Abs(AX - FLastClickPos.X) <= GetSystemMetrics(SM_CXDOUBLECLK))
    and (Abs(AY - FLastClickPos.Y) <= GetSystemMetrics(SM_CYDOUBLECLK));
  FLastClickTick := LTick;
  FLastClickPos := Point(AX, AY);

  { 캡션 더블클릭 → 최대화/복원 토글. 단 최대화 버튼이 보이는(=최대화를 지원하는)
    창에서만 — 표준 Windows 캡션 동작과 동일. 대화상자 등은 토글하지 않는다. }
  if LIsDouble and FBtnMaximize.Visible then
  begin
    if LForm.WindowState = wsMaximized then
    begin
      LForm.WindowState := wsNormal;
    end
    else
    begin
      LForm.WindowState := wsMaximized;
    end;

    FBtnMaximize.Invalidate;
    FLastClickTick := 0;  // 트리플클릭이 재토글하지 않도록 리셋

    Exit;
  end;

  ReleaseCapture;
  LForm.Perform(WM_NCLBUTTONDOWN, HTCAPTION, 0);
end;

function TCaptionBar.TitleRect: TRect;
begin
  var LLeft := Sc(8);
  if FBtnMenu.Visible then
  begin
    LLeft := Sc(MENU_BTN_W_96 + 4);
  end;

  { 주의: 왼쪽 호스트 버튼 뒤로 제목을 민다 — LayoutHostButtons 가 이 버튼들을
    MENU_BTN_W + GAP_W 부터 깔기 때문에, 빼 주지 않으면 제목과 겹친다. }
  var LLeftBtns := HostButtonsWidthLeft;
  if LLeftBtns > 0 then
  begin
    LLeft := Sc(MENU_BTN_W_96) + Sc(GAP_W_96) + LLeftBtns + Sc(GAP_W_96);
  end;

  { 오른쪽 경계: 창 단추·검색 상자·호스트 단추·앱이 세운 컨트롤의 왼쪽 }
  var LRight := ContentRight - Sc(GAP_W_96);

  { 앱이 왼쪽에 얹은 컨트롤(TMainForm 의 메뉴바)의 뒤에서 시작한다.
    주의: 빼 주지 않으면 제목이 그 밑에서부터 그려져 앞부분이 말줄임표도 없이 가려진다. }
  for var I := 0 to ControlCount - 1 do
  begin
    var LChild := Controls[I];
    if LChild.Visible and (LChild <> FBtnMenu) and (LChild.Width > 0) and (LChild.Left >= 0) and (LChild.Left < LRight) and
      not FSideControls.Contains(LChild) then
    begin
      LLeft := System.Math.Max(LLeft, Round(LChild.Left + LChild.Width) + Sc(SIDE_GAP_W_96));
    end;
  end;

  Result := Rect(LLeft, 0, System.Math.Max(LLeft, LRight), ClientHeight);
end;

procedure TCaptionBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { CSS 스타일 해석 — StyleClass 미지정이면 전 필드 미설정이라 기존 렌더와 동일.
    배경은 background 우선, 아니면 ActiveBgColor(=Theme('caption.bg')). transparent 면 미클리어. }
  var LStyle := ResolvedStyle(ssNormal);

  var LBg: TColor;
  if ResolveStyleColor(LStyle.Bg, ActiveBgColor, LBg) then
  begin
    D2D.Clear(LBg);
  end;

  { 말줄임표만 남을 자리면 그리지 않는다. }
  var LTextRect := TitleRect;
  if FShowTitle and (FTitle <> '') and (LTextRect.Width >= Sc(TITLE_MIN_W_96)) then
  begin
    { 폰트 오버라이드 — 스타일에서 폰트가 지정된 경우에만 D2D.SetFont 호출.
      미지정이면 D2D 의 기본 폰트(기존 동작) 유지. }
    if (LStyle.FontName <> '') or (LStyle.FontSize >= 0) or LStyle.FontStyleSet then
    begin
      var LFontStyle := Font.Style;
      if LStyle.FontStyleSet then
      begin
        LFontStyle := LStyle.FontStyle;
      end;

      D2D.SetFont(
        PickStr(LStyle.FontName, Font.Name),
        PickInt(LStyle.FontSize, Font.Size),
        fsBold in LFontStyle,
        fsItalic in LFontStyle);
    end;

    { 텍스트색 — color 우선, 아니면 Theme('text'). transparent 면 텍스트 미출력. }
    var LTextColor: TColor;
    if ResolveStyleColor(LStyle.Fg, ActiveFgColor, LTextColor) then
    begin
      D2D.DrawTextRect(LTextRect, FTitle, FTitleAlignment, LTextColor);
    end;
  end;

  { 호스트 커스텀 버튼 직접 렌더 — enabled/disabled 아이콘·텍스트·화살표 색은 ::button
    으로 오버라이드 가능하게 1회 해석해 넘긴다(정적 메서드라 직접 캐스케이드 접근 불가). }
  var LBtnEnabledFg: TColor;
  var LBtnDisabledFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('button', ssNormal).Fg, ActiveFgColor, LBtnEnabledFg);
  ResolveStyleColor(ResolvedPartStyle('button', ssDisabled).Fg, Theme('text.disabled'), LBtnDisabledFg);
  TCaptionButtonRenderer.DrawHostButtons(D2D, FHostButtons, FImagesLink.Images, LBtnEnabledFg, LBtnDisabledFg);
end;

procedure TCaptionBar.Resize;
begin
  inherited;

  LayoutButtons;
end;

procedure TCaptionBar.SetActive(AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    ApplyChildColors;

    for var I := 0 to ControlCount - 1 do
    begin
      if Controls[I] is TCaptionBarButton then
        TCaptionBarButton(Controls[I]).Inactive := not AValue;
      Controls[I].Invalidate;
    end;

    Invalidate;
  end;
end;

procedure TCaptionBar.SetShowTitle(AValue: Boolean);
begin
  if FShowTitle <> AValue then
  begin
    FShowTitle := AValue;
    Invalidate;
  end;
end;

procedure TCaptionBar.SetTitle(const AValue: string);
begin
  if FTitle <> AValue then
  begin
    FTitle := AValue;
    Invalidate;
  end;
end;

procedure TCaptionBar.SetTitleAlignment(AValue: TAlignment);
begin
  if FTitleAlignment <> AValue then
  begin
    FTitleAlignment := AValue;
    Invalidate;
  end;
end;

procedure TCaptionBar.ThemeChanged;
begin
  ApplyChildColors;

  inherited;

  { 주의: 한 번 더 — inherited 가 자식(메뉴바)에 테마를 돌리면 자식이 제 Color 를 'caption.bg' 로 되돌린다.
    비활성인 채 테마가 바뀌면 메뉴바만 활성 색으로 남는다. }
  ApplyChildColors;
end;

function TCaptionBar.UIARole: TUIARole;
begin
  Result := urTitleBar;
end;

function TCaptionBar.UIAName: string;
begin
  Result := FTitle;
  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCaptionBar.UIAValue: string;
begin
  Result := FTitle;
end;

function TCaptionBar.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TCaptionBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCaptionBar.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TCaptionBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCaptionBar.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TCaptionBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCaptionBar.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TCaptionBar.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  { 주의: 호스트 버튼은 캡션바가 <b>직접 그리는</b> 것이라 자체 HWND 가 없다 — 여기서
    내보내지 않으면 화면 리더·자동화에 아예 존재하지 않는다.
    (시스템/커스텀 버튼은 각자 HWND 를 가져 자동으로 노출된다.) }
  Result := nil;

  if (FHostButtons = nil) or (FHostButtons.Count = 0) then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FHostButtons.Count - 1 do
    begin
      var LItem := FHostButtons[I];

      if not LItem.Visible or LItem.FRect.IsEmpty then
      begin
        Continue;
      end;

      { 주의: 이름은 AccessibleName → Caption → Hint → IconName 순.
        아이콘만 있는 버튼(리본 QAT)은 Caption 이 비어 있어 AccessibleName 이 유일한 이름이다.
        주의: Hint 로 떨어질 때는 반드시 태그를 걷는다 — 힌트는 HTML 일 수 있어(THintWindow)
        그대로 넘기면 화면 리더가 '<b>' 까지 읽는다.
        넷 다 없으면 순번이라도 준다 — '이름 없는 단추' 는 자동화에서 가리킬 방법이 없다. }
      var LName := LItem.AccessibleName;

      if LName = '' then
      begin
        LName := LItem.Caption;
      end;

      if LName = '' then
      begin
        LName := HtmlTextToPlain(LItem.Hint);
      end;

      if LName = '' then
      begin
        LName := LItem.IconName;
      end;

      if LName = '' then
      begin
        LName := Format('caption.button.%d', [I]);
      end;

      var LTopLeft := ClientToScreen(LItem.FRect.TopLeft);
      var LBotRight := ClientToScreen(LItem.FRect.BottomRight);

      var LE := Default(TUIAElement);
      LE.Id := I;
      LE.Role := urButton;
      LE.Name := LName;
      LE.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LE.Patterns := [upInvoke];
      LE.Row := -1;
      LE.Col := -1;
      LE.Level := -1;
      LE.ParentId := -1;
      LE.Enabled := LItem.Enabled;

      { 툴팁은 HelpText 로 — 이름과 다른 슬롯이다. 태그는 프래그먼트가 걷는다. }
      LE.HelpText := LItem.Hint;

      { 드롭다운형은 펼침도 알린다 — 여는 동작은 Invoke 와 같은 경로다. }
      if (LItem.Style in [cbsDropdown, cbsAvatar]) or Assigned(LItem.DropdownMenu) then
      begin
        Include(LE.Patterns, upExpandCollapse);
        LE.Expandable := True;
        LE.Expanded := False;
      end;

      LList.Add(LE);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCaptionBar.UIAElementInvoke(const AId: Integer);
begin
  if (FHostButtons = nil) or (AId < 0) or (AId >= FHostButtons.Count) then
  begin
    Exit;
  end;

  var LItem := FHostButtons[AId];

  { 주의: 실제 클릭과 <b>같은 경로</b>로 보낸다(MouseUp 이 하는 것과 동일) — 호스트 폼의
    DispatchCaptionButton 이 Action·OnClick·드롭다운을 모두 처리한다. }
  if LItem.Enabled and Assigned(FOnHostButtonClick) then
  begin
    FOnHostButtonClick(Self, LItem);
  end;
end;

procedure TCaptionBar.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 미노출(no-op).
end;

procedure TCaptionBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TCaptionBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCaptionBar.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCaptionBar.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCaptionBar.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCaptionBar.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCaptionBar.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCaptionBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

{$ENDREGION}

end.
