/// <summary>
///   D2D 탭 컨트롤(TTabControl) — 탭 헤더 + 단일 클라이언트 영역(TTabControl 대체) 단일 클래스 유닛.
/// </summary>
unit Vcl.TabControl;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Classes,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Items,
  Vcl.TabMessages,      { TCM_HITTEST }
  Vcl.TabStyleRenderer,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>사용자가 탭의 닫기 글리프를 눌렀을 때.</summary>
  /// <param name="ASender">탭 컨트롤.</param>
  /// <param name="AIndex">닫으라고 지목된 탭(0부터).</param>
  /// <remarks>주의: 컨트롤은 <b>탭을 스스로 지우지 않는다</b> — 무엇을 닫을지·닫아도 되는지는
  ///   쓰는 쪽이 안다(첫 탭은 못 닫는다 같은 규칙). 핸들러가 <c>Tabs.Delete</c> 를 부른다.</remarks>
  TTabCloseEvent = procedure(ASender: TObject; AIndex: Integer) of object;
  /// <summary>델파이 <c>Vcl.ComCtrls.TTabGetImageEvent</c> — 옮긴 코드가 이름으로 쓴다(<c>OnGetImageIndex</c>, 값만 보관).</summary>
  TTabGetImageEvent = procedure(Sender: TObject; TabIndex: Integer; var ImageIndex: Integer) of object;

  TCustomTabControl = class;

  /// <summary>탭 하나를 앱이 그린다(<see cref="TCustomTabControl.OwnerDraw"/>) — <c>Control.Canvas</c> 의 <c>Rect</c> 안에.</summary>
  TDrawTabEvent = procedure(Control: TCustomTabControl; TabIndex: Integer; const Rect: TRect; Active: Boolean) of object;

  /// <summary>탭 하나. <c>TItem</c> 에서 캡션·아이콘·색·활성·태그를 물려받는다.</summary>
  /// <remarks>
  ///   주의: 탭 목록은 <c>TStrings</c> 가 아니라 항목 컬렉션이다 — 그래야 아이콘·비활성·닫기
  ///   가능 여부를 <b>탭마다</b> 줄 수 있고, <c>TStrings.Objects[]</c> 를 태그 저장소로 쓰는
  ///   우회(<c>Tabs.AddObject</c>)가 필요 없다.
  /// </remarks>
  TTabItem = class(TItem)
  private
    FCanClose: Boolean;
    FHint: string;
    FVisible: Boolean;
    procedure SetCanClose(AValue: Boolean);
    procedure SetVisible(AValue: Boolean);
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>이 탭에 닫기 글리프를 보일지. <c>False</c> 면 컨트롤의
    ///   <see cref="TTabControl.ShowCloseButton"/> 이 켜져 있어도 이 탭만 닫을 수 없다.</summary>
    /// <remarks>주의: "첫 탭은 못 닫는다" 같은 규칙을 쓰는 쪽이 이벤트에서 막지 않고
    ///   <b>데이터로</b> 표현할 수 있다.</remarks>
    property CanClose: Boolean read FCanClose write SetCanClose default True;
    /// <summary>이 탭 위에 머무를 때 보일 도움말. 비우면 표시하지 않는다.</summary>
    property Hint: string read FHint write FHint;
    /// <summary>이 탭을 탭 바에 보일지.</summary>
    /// <remarks>
    ///   주의: 숨은 탭은 <b>자리를 차지하지 않는다</b> — 빈 칸이 남지 않는다.
    ///   주의: 인덱스는 그대로다. <c>Tabs[2]</c> 는 두 번째 탭이 숨어도 여전히 같은 탭이고
    ///   <see cref="TTabControl.TabIndex"/> 도 전체 기준이다. 보이는 것만 세거나
    ///   훑으려면 <see cref="TTabControl.VisibleCount"/> ·
    ///   <see cref="TTabControl.VisibleTabs"/> 를 쓴다.
    /// </remarks>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>탭 목록.</summary>
  TTabItems = class(TItems)
  private
    function  GetItem(AIndex: Integer): TTabItem;
  public
    /// <summary>탭을 더한다.</summary>
    /// <param name="ACaption">탭에 보일 글자.</param>
    /// <param name="AIconName">SVG 아이콘 이름(<c>SvgIcons</c> 등록명). 비우면 아이콘 없음.</param>
    /// <returns>더해진 탭.</returns>
    function  Add(const ACaption: string; const AIconName: string = ''): TTabItem; reintroduce;
    /// <summary>그 자리의 탭(읽기 전용).</summary>
    property  Items[AIndex: Integer]: TTabItem read GetItem; default;
  end;

  /// <summary>
  ///   D2D 탭 컨트롤. 탭 헤더 + 단일 클라이언트 영역 (TTabControl 대체).
  /// </summary>
  /// <remarks>
  ///   <c>TPageControl</c> 의 조상이기도 하다(델파이와 같다) — <c>OnDrawTab</c> 처리기가 <c>Control as TPageControl</c> 로
  ///   읽는다. 페이지 컨트롤의 탭은 제 시트들이라 여기의 <c>Tabs</c> 는 늘 비어 있고, 탭 줄도 제 것을 그린다.
  /// </remarks>
  TCustomTabControl = class(TBorderedControl, IAccessibleControl, ITabMessageTarget)
  public
    /// <summary>False — 값을 넣는 칸이 아니라 Enter 로 칸을 옮길 때 지나친다.</summary>
    function TakesEntry: Boolean; override;
  private
    { 보통 높이(96DPI) }
    const TAB_HEIGHT = 28;
  private
    FCloseHoverIndex: Integer;
    FHoverIndex: Integer;
    FShowCloseButton: Boolean;
    FShowFocusRect: Boolean;
    FTabHeight: Integer;
    FTabIndex: Integer;
    FTabPosition: TTabPosition;
    FTabStyle: TTabStyle;
    FTabs: TTabItems;
    FTabWidth: Integer;
    { 델파이 호환 — 값만 보관한다(선언부 주석 참조) }
    FHotTrack: Boolean;
    FMultiLine: Boolean;
    FRaggedRight: Boolean;
    FScrollOpposite: Boolean;
    FOnGetImageIndex: TTabGetImageEvent;
    FOwnerDraw: Boolean;
    FOnDrawTab: TDrawTabEvent;

    FOnChange: TNotifyEvent;
    FOnChanging: TTabChangingEvent;
    FOnCloseTab: TTabCloseEvent;
    procedure SetShowCloseButton(AValue: Boolean);
    procedure SetShowFocusRect(AValue: Boolean);
    procedure SetTabHeight(AValue: Integer);
    procedure SetTabWidth(AValue: Integer);
    procedure SetOwnerDraw(AValue: Boolean);
    { the tabs the application draws, over the bar: with GDI, in the control's coordinates (not turned) }
    procedure PaintOwnerTabs;
    procedure CNDrawItem(var AMsg: TWMDrawItem); message CN_DRAWITEM;

    /// <summary>이 탭에 닫기 글리프가 붙는지(컨트롤 설정 <b>과</b> 탭 자신의 허용).</summary>
    function  TabHasClose(AIndex: Integer): Boolean;
    /// <summary>이 탭을 고를 수 있는지(보이고 <b>또</b> 켜져 있어야 한다).</summary>
    function  IsSelectable(AIndex: Integer): Boolean;
    function  GetVisibleCount: Integer;
    function  GetVisibleTab(AIndex: Integer): TTabItem;
    /// <summary>보이고 고를 수 있는 탭을 <c>AFrom</c> 에서 <c>ADelta</c> 방향으로 찾는다.</summary>
    /// <returns>찾은 전체 인덱스. 없으면 <c>AFrom</c> 그대로.</returns>
    function  NextSelectable(AFrom, ADelta: Integer): Integer;
    /// <summary>닫기 글리프 한 변(device px).</summary>
    function  CloseBoxSize: Integer;
    /// <summary>탭 하나의 폭(device px). 글자·여백·닫기 자리를 모두 셈한다.</summary>
    /// <remarks>주의: <b>폭의 단일 출처.</b> <c>TabRect</c>·<c>TabAtX</c>·<c>Paint</c> 가 모두
    ///   이것을 쓴다 — 계산을 복사해 두면 하나만 고쳤을 때 <b>그린 자리와 누른 자리가
    ///   어긋난다</b>.</remarks>
    function  TabItemWidth(AIndex: Integer): Integer;
    /// <summary>닫기 글리프를 <b>그리는</b> 사각형(탭 줄 좌표). 닫기가 꺼져 있으면 빈 사각형.</summary>
    function  CloseRect(AIndex: Integer): TRect;
    /// <summary>닫기 글리프가 <b>눌리는</b> 사각형(탭 줄 좌표). 왼쪽 띠에서만 <see cref="CloseRect"/> 와 다르다.</summary>
    /// <remarks>주의: 왼쪽 띠는 탭 하나하나를 제자리에서 뒤집어 그린다(TTabStyleRenderer.BarMatrix 참조) —
    ///   탭 안 오른쪽 끝의 글리프가 탭 줄 좌표에서는 왼쪽 끝에 보인다. 판정도 그 자리를 봐야 맞는다.</remarks>
    function  CloseHitRect(AIndex: Integer): TRect;
    /// <summary>좌표(탭 줄 좌표)가 어느 탭의 닫기 글리프 위인지. 아니면 -1.</summary>
    function  CloseAt(AX, AY: Integer): Integer;

    /// <summary>탭 줄 좌표 x 가 어느 탭 위인지. 아니면 -1.</summary>
    function  TabAtX(AX: Integer): Integer;
    /// <summary>탭 줄이 왼쪽·오른쪽 세로 띠인가.</summary>
    function  IsVerticalBar: Boolean;
    /// <summary>탭 줄 방향의 길이(px) — 위·아래면 <c>Width</c>, 세로 띠면 <c>Height</c>.</summary>
    function  BarLength: Integer;
    /// <summary>탭 줄 좌표에서 탭 줄의 윗변 — 아래쪽이면 <c>Height − 높이</c>, 나머지는 0.</summary>
    function  BarTop: Integer;
    /// <summary>탭 하나의 사각형(탭 줄 좌표). 숨은 탭이면 빈 사각형.</summary>
    function  BarTabRect(AIndex: Integer): TRect;
    /// <summary>클라이언트 점이 탭 줄 띠 안인가. 안이면 <paramref name="ABar"/> 에 탭 줄 좌표를 준다.</summary>
    function  HitBar(AX, AY: Integer; out ABar: TPoint): Boolean;
    /// <summary>탭 줄 전체를 탭 줄 좌표로 그린다. 세로 띠면 <see cref="DoPaintD2D"/> 가 변환을 씌워 부른다.</summary>
    procedure PaintTabBar(ACanvas: TD2DCanvas);
    procedure SetTabIndex(AValue: Integer);
    procedure SetTabPosition(AValue: TTabPosition);
    procedure SetTabStyle(AValue: TTabStyle);
    procedure SetTabs(AValue: TTabItems);
    procedure TabsChanged(Sender: TObject; AItem: TCollectionItem);
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  IsTabsStored: Boolean;
  protected
    /// <summary>디자인 중 그 점의 탭.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>디자인 중 탭을 누르면 그것으로 넘긴다.</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>좌우 화살표·Home·End 로 탭을 옮긴다.</summary>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>방향키를 대화상자에 넘기지 않고 직접 받는다.</summary>
    function  WantKeyDlgCode: Word; override;
    { ---- 델파이 TTabControl 의 이름들 — 옮긴 코드가 <c>property X;</c> 로 다시 공개한다 ---- }
    /// <summary>탭 하나의 고정 폭(96DPI 논리 px). 0(기본)이면 글자에 맞춘다 — 델파이 <c>TabWidth</c>.</summary>
    property TabWidth: Integer read FTabWidth write SetTabWidth default 0;
    /// <summary>값만 보관한다 — 탭은 늘 마우스 아래에서 강조된다.</summary>
    property HotTrack: Boolean read FHotTrack write FHotTrack default False;
    /// <summary>값만 보관한다 — 탭 줄은 한 줄이다.</summary>
    property MultiLine: Boolean read FMultiLine write FMultiLine default False;
    /// <summary>값만 보관한다 — 여러 줄 탭의 설정이다.</summary>
    property RaggedRight: Boolean read FRaggedRight write FRaggedRight default False;
    property ScrollOpposite: Boolean read FScrollOpposite write FScrollOpposite default False;
    /// <summary>값만 보관한다 — 탭의 그림은 항목의 <c>IconName</c> 이 정하고, 이 이벤트로 묻지 않는다.</summary>
    property OnGetImageIndex: TTabGetImageEvent read FOnGetImageIndex write FOnGetImageIndex;

    /// <summary>탭을 앱이 그린다. <see cref="OnDrawTab"/> 이 탭마다 불린다.</summary>
    /// <remarks>주의: 탭의 글·닫기 단추까지 모두 앱의 몫이다. 탭 줄이 세로여도 글자를 돌려 주지 않는다(델파이와 같다).</remarks>
    property OwnerDraw: Boolean read FOwnerDraw write SetOwnerDraw default False;
    property OnDrawTab: TDrawTabEvent read FOnDrawTab write FOnDrawTab;
    /// <summary>사용자가 다른 탭을 고르려 한다 — 기본은 <see cref="OnChanging"/> 에 묻는다. False 면 옮기지 않는다.</summary>
    function  CanChange: Boolean; virtual;
    /// <summary>탭이 바뀌었다 — 기본은 <see cref="OnChange"/> 를 부른다.</summary>
    procedure Change; virtual;
    /// <summary>탭 하나를 그린다. 기본은 <see cref="OnDrawTab"/> 을 부르고, 없으면 바탕만 칠한다.</summary>
    procedure DrawTab(TabIndex: Integer; const Rect: TRect; Active: Boolean); virtual;
    /// <summary>앱이 그리는 탭 하나를 화면 프레임에 얹는다 — <c>CN_DRAWITEM</c> 을 거쳐 <see cref="DrawTab"/> 으로.</summary>
    procedure DrawOwnerTab(AIndex: Integer; const ARect: TRect; AActive, AEnabled: Boolean);

    /// <summary>포커스 표시를 다시 그리려고 가로챈다.</summary>
    procedure DoEnter; override;
    /// <summary>포커스 표시를 지우려고 가로챈다.</summary>
    procedure DoExit; override;
    // IAccessibleControl — UIA 탭 목록(Selection FragmentRoot + 탭 항목 프래그먼트).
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

    procedure AdjustClientRect(var Rect: TRect); override;
    /// <summary>
    ///   현재 DPI 로 환산한 탭 바 높이(device px).
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="TabHeight"/> 는 96DPI 기준 <b>논리값</b>이다. 그 값을 device px 로
    ///   그대로 쓰면 100% 가 아닌 배율에서 탭 바가 얇아지고 자식 컨트롤을 위한 예약 영역도
    ///   같이 어긋난다.
    ///   높이를 쓰는 곳은 모두 이 함수를 거친다 — 한 곳만 보면 렌더·배치·클릭이 같이 맞는다.
    /// </remarks>
    function  EffectiveTabHeight: Integer; virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>툴팁 — 마우스 아래 탭의 <see cref="TTabItem.Hint"/> 를 그 탭 사각형에 건다. 없으면 컨트롤 자신의 것.</summary>
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
    { TCM_HITTEST, when no message method of a derived class took it }
    function StandsFor: TCommonControlKind; override;
    procedure DefaultHandler(var AMessage); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>지정 탭의 클라이언트 좌표 사각형(탭 헤더 영역 기준). 범위 밖이면 빈 사각형.</summary>
    function  TabRect(AIndex: Integer): TRect; virtual;
    /// <summary>그 점의 탭. 없으면 -1(TCM_HITTEST).</summary>
    function  TabAtPos(AX, AY: Integer): Integer; virtual;
    /// <summary>사용자가 누른 것처럼 탭을 고른다 — <c>OnChanging</c> 이 막을 수 있고 <c>OnChange</c> 가 불린다.</summary>
    procedure ChooseTab(AIndex: Integer);
    /// <summary>활성 탭의 다음(이전) 탭의 인덱스. 끈 탭은 건너뛴다. 없으면 -1.</summary>
    /// <param name="AWraps">끝에서 반대편 끝으로 이어 간다.</param>
    function  NextTabIndex(AGoForward: Boolean; AWraps: Boolean = False): Integer;

  protected

    { 주의: Tabs 를 TabIndex 보다 <b>먼저</b> 선언한다. TabIndex 는 탭 개수로 클램프되므로,
      탭이 채워지기 전에 흐르면 항상 잘린다.
      알파벳 순(TabHeight → TabIndex → TabStyle → Tabs)으로 두면 <b>틀린다</b>. }
    /// <summary>
    ///   탭 제목 목록. 한 줄이 탭 하나입니다.
    /// </summary>
    /// <remarks>
    ///   주의: 이 컨트롤은 탭 <b>머리</b>만 그립니다 — 탭마다 다른 화면을 두려면
    ///   <c>TPageControl</c> 을 쓰십시오.
    /// </remarks>
    property Tabs: TTabItems read FTabs write SetTabs stored IsTabsStored;
    /// <summary>탭 바 높이(96DPI 논리 px, 기본 28). 0 을 넣으면 기본 높이다(델파이와 같다). 실제 렌더는 현재 DPI 로 환산됩니다.</summary>
    property TabHeight: Integer read FTabHeight write SetTabHeight default TAB_HEIGHT;
    /// <summary>선택된 탭 인덱스(0부터). 탭이 없으면 -1.</summary>
    property TabIndex: Integer read FTabIndex write SetTabIndex default -1;
    /// <summary>탭 줄을 어느 변에 둘지(기본 위). <c>TPageControl.TabPosition</c> 과 같은 값이다.</summary>
    /// <remarks>
    ///   주의: 왼쪽·오른쪽은 위쪽 탭 줄을 <b>그대로 돌려</b> 그린다 — 왼쪽은 −90도(글자는 아래→위),
    ///   오른쪽은 +90도(글자는 위→아래). 탭은 위에서 아래로 늘어서고, 키보드는 ↑↓ 도 받는다.
    ///   자식 컨트롤 자리(<c>AdjustClientRect</c>)도 그 변만큼 비켜 준다.
    /// </remarks>
    property TabPosition: TTabPosition read FTabPosition write SetTabPosition default tpTop;
    /// <summary>
    ///   탭 모양. <c>Vcl.PageControl</c> 과 <b>같은 스타일 집합</b>을 쓴다
    ///   (리뷰 236 "탭 모양은 Vcl.PageControl 과 동일"). 기본 <c>tsLine</c>.
    /// </summary>
    property TabStyle: TTabStyle read FTabStyle write SetTabStyle default tsLine;

    /// <summary>포커스가 이 컨트롤에 있을 때 선택 탭에 점선 테두리를 그릴지. 기본 <c>False</c>.</summary>
    /// <remarks>
    ///   주의: <b>끄더라도 키보드로 탭을 옮길 수 있다</b> — 이 프로퍼티는 <b>그리기만</b> 정한다.
    ///   좌우 화살표·Home·End 동작과 UIA 노출은 그대로다.
    ///   <para>기본을 끔으로 둔 것은 활성 탭에 이미 악센트 표시가 있어 점선이 겹쳐 지저분해
    ///   보이기 때문이다. 키보드만 쓰는 화면이나 접근성을 강조해야 하는 자리에서 켠다.</para>
    /// </remarks>
    property ShowFocusRect: Boolean read FShowFocusRect
      write SetShowFocusRect default False;

    /// <summary>탭이 바뀐 <b>뒤</b>에 발생합니다. <see cref="TabIndex"/> 는 이미 새 값입니다.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>사용자가 다른 탭으로 옮기기 <b>직전</b>(마우스·글쇠·접근성). <c>AAllowChange := False</c> 로 막는다.</summary>
    /// <remarks>아직 옛 탭이 골라져 있다 — 입력을 검사하기 좋은 자리다. 코드로 옮길 때는 발생하지 않는다(델파이와 같다).</remarks>
    property OnChanging: TTabChangingEvent read FOnChanging write FOnChanging;

  end;

  [ComponentPlatforms(pfidWindows)]
  TTabControl = class(TCustomTabControl)
  public
    /// <summary>지금 보이는(<c>Visible</c>) 탭의 수.</summary>
    /// <remarks>주의: <c>Tabs.Count</c> 는 숨은 것까지 센다. 화면에 몇 개가 있는지는 이쪽이다.</remarks>
    property VisibleCount: Integer read GetVisibleCount;
    /// <summary>보이는 탭만 훑는다. <c>AIndex</c> 는 <b>보이는 것들 중</b> 몇 번째인가다.</summary>
    /// <param name="AIndex">0 부터 <see cref="VisibleCount"/>-1.</param>
    /// <returns>해당 탭. 범위를 벗어나면 <c>nil</c>.</returns>
    /// <remarks>
    ///   주의: <c>Tabs[i]</c> 와 <b>번호가 다르다</b>. 앞의 탭을 숨기면 같은 탭이
    ///   <c>Tabs[2]</c> 이면서 <c>VisibleTabs[1]</c> 이 된다. <see cref="TabIndex"/> 는
    ///   언제나 <c>Tabs</c> 기준이므로 둘을 섞어 쓰지 말 것.
    /// </remarks>
    property VisibleTabs[AIndex: Integer]: TTabItem read GetVisibleTab;
  published
    { 순서가 뜻을 가진다: Tabs 가 TabIndex 보다 먼저다(TCustomTabControl 의 주석 참조). }
    property Tabs;
    property TabHeight;
    property TabWidth;
    property TabIndex;
    property TabPosition;
    property TabStyle;
    /// <summary>탭마다 오른쪽에 닫기(×) 글리프를 그립니다(기본 꺼짐).</summary>
    /// <remarks>
    ///   주의: 켜면 탭 폭이 글리프만큼 넓어집니다 — 폭·그리기·클릭 판정이 모두
    ///   같은 계산을 보므로 배율이 달라져도 어긋나지 않습니다.
    ///
    ///   주의: <b>컨트롤은 탭을 지우지 않습니다.</b> 누르면 <see cref="OnCloseTab"/> 만 발생하고,
    ///   무엇을 어떻게 닫을지는 쓰는 쪽이 정합니다. 이 컨트롤은 탭 <b>머리</b>만 알고
    ///   그 탭이 무엇을 뜻하는지는 모르기 때문입니다.
    /// </remarks>
    property ShowCloseButton: Boolean read FShowCloseButton
      write SetShowCloseButton default False;
    property ShowFocusRect;
    property OnChange;
    property OnChanging;
    /// <summary>닫기 글리프를 눌렀을 때 발생합니다(<see cref="ShowCloseButton"/> 이 켜져 있을 때만).</summary>
    property OnCloseTab: TTabCloseEvent read FOnCloseTab write FOnCloseTab;
    property OwnerDraw;
    property OnDrawTab;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  Winapi.Windows,   { MulDiv — DPI 환산 }
  Vcl.Style,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

const
  TC_TAB_PAD   = 12;
  TC_TAB_GAP   = 2;
  /// <summary>닫기 글리프가 차지할 정사각 한 변(96DPI 논리 px).</summary>
  TC_CLOSE_BOX = 14;
  /// <summary>글자와 닫기 글리프 사이 간격(96DPI 논리 px).</summary>
  TC_CLOSE_GAP = 4;

{$REGION 'TTabItem'}

constructor TTabItem.Create(ACollection: TCollection);
begin
  inherited;

  FCanClose := True;
  FVisible := True;
end;

procedure TTabItem.Assign(ASource: TPersistent);
begin
  inherited;

  if ASource is TTabItem then
  begin
    FCanClose := TTabItem(ASource).FCanClose;
    FHint := TTabItem(ASource).FHint;
    FVisible := TTabItem(ASource).FVisible;
    Changed(False);
  end;
end;

procedure TTabItem.SetCanClose(AValue: Boolean);
begin
  if FCanClose = AValue then
  begin
    Exit;
  end;

  FCanClose := AValue;
  { 닫기 글리프가 붙고 떨어지면 탭 폭이 달라진다 — 뒤 탭들이 밀린다. }
  Changed(False);
end;

procedure TTabItem.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then
  begin
    Exit;
  end;

  FVisible := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TTabItems'}

function TTabItems.Add(const ACaption: string; const AIconName: string): TTabItem;
begin
  Result := TTabItem(inherited Add(ACaption, AIconName));
end;

function TTabItems.GetItem(AIndex: Integer): TTabItem;
begin
  Result := TTabItem(inherited Items[AIndex]);
end;

{$ENDREGION}

function TCustomTabControl.IsTabsStored: Boolean;
begin
  Result := Tabs.Count > 0;
end;

function TCustomTabControl.CloseBoxSize: Integer;
begin
  Result := MulDiv(TC_CLOSE_BOX, CurrentPPI, 96);
end;

function TCustomTabControl.TabItemWidth(AIndex: Integer): Integer;
begin
  Result := 0;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
  begin
    Exit;
  end;

  { 고정 폭(델파이 TabWidth) — 0 이면 글자에 맞춘다 }
  if FTabWidth > 0 then
  begin
    Exit(MulDiv(FTabWidth, CurrentPPI, 96));
  end;

  Result := MeasureTextWidth(FTabs[AIndex].Caption) + MulDiv(TC_TAB_PAD, CurrentPPI, 96) * 2;

  if TabHasClose(AIndex) then
  begin
    Inc(Result, MulDiv(TC_CLOSE_GAP, CurrentPPI, 96) + CloseBoxSize);
  end;
end;

procedure TCustomTabControl.SetTabWidth(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FTabWidth <> AValue then
  begin
    FTabWidth := AValue;
    Invalidate;
  end;
end;

function TCustomTabControl.TabHasClose(AIndex: Integer): Boolean;
begin
  Result := FShowCloseButton and (AIndex >= 0) and (AIndex < FTabs.Count)
    and FTabs[AIndex].CanClose;
end;

function TCustomTabControl.CloseRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if not TabHasClose(AIndex) then
  begin
    Exit;
  end;

  var LTab := BarTabRect(AIndex);
  if LTab.IsEmpty then
  begin
    Exit;
  end;

  { 탭 오른쪽 안쪽에 정사각으로 세로 가운데. 주의: 그리기도 판정도 <b>이 한 함수</b>를 본다 —
    자리를 두 번 계산하면 눌러도 안 닫히거나 엉뚱한 곳에서 닫힌다. }
  var LBox := CloseBoxSize;
  var LRight := LTab.Right - MulDiv(TC_TAB_PAD, CurrentPPI, 96) div 2;
  var LTop := LTab.Top + (LTab.Height - LBox) div 2;

  Result := Rect(LRight - LBox, LTop, LRight, LTop + LBox);
end;

function TCustomTabControl.CloseAt(AX, AY: Integer): Integer;
begin
  Result := -1;
  if not FShowCloseButton then
  begin
    Exit;
  end;

  var LIdx := TabAtX(AX);
  if LIdx < 0 then
  begin
    Exit;
  end;

  if CloseHitRect(LIdx).Contains(Point(AX, AY)) then
  begin
    Result := LIdx;
  end;
end;

function TCustomTabControl.CloseHitRect(AIndex: Integer): TRect;
begin
  Result := CloseRect(AIndex);
  if (FTabPosition <> tpLeft) or Result.IsEmpty then
  begin
    Exit;
  end;

  var LTab := BarTabRect(AIndex);
  var LSum := LTab.Left + LTab.Right;
  Result := Rect(LSum - Result.Right, Result.Top, LSum - Result.Left, Result.Bottom);
end;

function TCustomTabControl.IsVerticalBar: Boolean;
begin
  Result := FTabPosition in [tpLeft, tpRight];
end;

function TCustomTabControl.BarLength: Integer;
begin
  if IsVerticalBar then
  begin
    Result := Height;
  end
  else
  begin
    Result := Width;
  end;
end;

function TCustomTabControl.BarTop: Integer;
begin
  Result := 0;
  if FTabPosition = tpBottom then
  begin
    Result := Height - EffectiveTabHeight;
  end;
end;

function TCustomTabControl.HitBar(AX, AY: Integer; out ABar: TPoint): Boolean;
begin
  ABar := TTabStyleRenderer.ClientToBar(FTabPosition, Width, TPoint.Create(AX, AY));

  { 주의: 위쪽은 y < 높이 만 본다 — 끌다가 위로 벗어난 좌표도 탭 줄로 친다. }
  if FTabPosition = tpTop then
  begin
    Result := ABar.Y < EffectiveTabHeight;
  end
  else
  begin
    Result := (ABar.Y >= BarTop) and (ABar.Y < BarTop + EffectiveTabHeight);
  end;
end;

procedure TCustomTabControl.SetTabPosition(AValue: TTabPosition);
begin
  if FTabPosition = AValue then
  begin
    Exit;
  end;

  FTabPosition := AValue;
  { 탭 줄이 다른 변으로 가면 자식 자리도 바뀐다. }
  Realign;
  Invalidate;
end;

procedure TCustomTabControl.SetShowFocusRect(AValue: Boolean);
begin
  if FShowFocusRect = AValue then
  begin
    Exit;
  end;

  FShowFocusRect := AValue;
  Invalidate;
end;

procedure TCustomTabControl.SetShowCloseButton(AValue: Boolean);
begin
  if FShowCloseButton <> AValue then
  begin
    FShowCloseButton := AValue;
    { 탭 폭이 달라지므로 다시 그린다. }
    Invalidate;
  end;
end;

{$REGION 'TTabControl'}

procedure TCustomTabControl.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 주의: FTabHeight 는 <b>물리 픽셀</b>로 보관하므로 배율이 바뀌면 여기서 다시 잡아야 한다.
    안 하면 글자만 커지고 줄은 그대로여서 위아래가 잘린다 — 모니터 DPI 뿐 아니라
    앱 줌(ScaleBy)도 이 경로로 오므로 둘 다 여기서 처리된다.
    주의: 개발자가 지정한 값도 비율을 지켜 따라간다(상수로 되돌리지 않는다). }
  FTabHeight := MulDiv(FTabHeight, M, D);

  inherited;
end;

procedure TCustomTabControl.SetTabHeight(AValue: Integer);
begin
  if AValue <= 0 then
  begin
    AValue := TAB_HEIGHT;
  end;

  if FTabHeight <> AValue then
  begin
    FTabHeight := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

function TCustomTabControl.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TCustomTabControl.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csAcceptsControls];

  { 주의: 탭은 키보드로 갈 수 있어야 한다 — 켜지 않으면 마우스로만 바꿀 수 있고,
    스크린리더 사용자에게는 이 컨트롤이 없는 것과 같다. }
  TabStop := True;

  FTabs := TTabItems.Create(Self, TTabItem);
  FTabs.OnChange := TabsChanged;
  FTabIndex := -1;
  FTabPosition := tpTop;
  FTabHeight := TAB_HEIGHT;
  FTabStyle := tsLine;   { Vcl.PageControl 기본과 동일 — 리뷰 236 }
  FHoverIndex := -1;
  FCloseHoverIndex := -1;
  Width := 300;
  Height := 200;
end;

destructor TCustomTabControl.Destroy;
begin
  FTabs.Free;

  inherited;
end;

function TCustomTabControl.EffectiveTabHeight: Integer;
begin
  Result := MulDiv(FTabHeight, CurrentPPI, 96);
end;

procedure TCustomTabControl.AdjustClientRect(var Rect: TRect);
begin
  inherited;

  case FTabPosition of
    tpBottom:
      begin
        Dec(Rect.Bottom, EffectiveTabHeight);
      end;

    tpLeft:
      begin
        Inc(Rect.Left, EffectiveTabHeight);
      end;

    tpRight:
      begin
        Dec(Rect.Right, EffectiveTabHeight);
      end;
  else
    begin
      Inc(Rect.Top, EffectiveTabHeight);
    end;
  end;
end;

procedure TCustomTabControl.SetTabStyle(AValue: TTabStyle);
begin
  if FTabStyle = AValue then
  begin
    Exit;
  end;

  FTabStyle := AValue;
  Invalidate;
end;

{ the user's own change of tab: OnChanging may refuse it }
procedure TCustomTabControl.ChooseTab(AIndex: Integer);
begin
  if AIndex = FTabIndex then
    Exit;

  if CanChange then
    TabIndex := AIndex;
end;

function TCustomTabControl.CanChange: Boolean;
begin
  Result := True;
  if Assigned(FOnChanging) then
    FOnChanging(Self, Result);
end;

procedure TCustomTabControl.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TCustomTabControl.SetTabIndex(AValue: Integer);
begin
  if AValue >= FTabs.Count then
    AValue := FTabs.Count - 1;

  if AValue < -1 then
    AValue := -1;

  { 주의: 숨었거나 꺼진 탭은 고를 수 없다 — 그대로 두면 선택 표시가 화면 어디에도 없어
    "눌렀는데 아무 일도 안 일어난" 것처럼 보인다. 가장 가까운 고를 수 있는 탭으로
    옮기고, 없으면 선택을 바꾸지 않는다. }
  if (AValue >= 0) and not IsSelectable(AValue) then
  begin
    var LNext := NextSelectable(AValue, 1);
    if LNext = AValue then
    begin
      LNext := NextSelectable(AValue, -1);
    end;

    if LNext = AValue then
    begin
      Exit;
    end;

    AValue := LNext;
  end;

  if FTabIndex <> AValue then
  begin
    FTabIndex := AValue;
    Invalidate;
    Change;
  end;
end;

procedure TCustomTabControl.SetTabs(AValue: TTabItems);
begin
  FTabs.Assign(AValue);
end;

procedure TCustomTabControl.TabsChanged(Sender: TObject; AItem: TCollectionItem);
begin
  if FTabIndex >= FTabs.Count then
  begin
    FTabIndex := FTabs.Count - 1;
  end;

  { 주의: 고를 수 없게 된 탭이 선택돼 있으면 옮겨 준다 — 숨기거나 꺼 놓은 탭이
    선택된 채로 남으면 화면에 선택 표시가 <b>어디에도 없다</b>. }
  if (FTabIndex >= 0) and not IsSelectable(FTabIndex) then
  begin
    var LNext := NextSelectable(FTabIndex, 1);
    if LNext = FTabIndex then
    begin
      LNext := NextSelectable(FTabIndex, -1);
    end;

    if LNext <> FTabIndex then
    begin
      FTabIndex := LNext;
    end;
  end;

  Invalidate;
end;

function TCustomTabControl.IsSelectable(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < FTabs.Count)
    and FTabs[AIndex].Visible and FTabs[AIndex].Enabled;
end;

function TCustomTabControl.NextTabIndex(AGoForward, AWraps: Boolean): Integer;
begin
  var LStep := if AGoForward then 1 else -1;
  Result := NextSelectable(FTabIndex, LStep);
  if (Result = FTabIndex) and AWraps then
    Result := NextSelectable(if AGoForward then -1 else FTabs.Count, LStep);
  if (Result = FTabIndex) or (Result < 0) or (Result >= FTabs.Count) then
    Result := -1;
end;

function TCustomTabControl.NextSelectable(AFrom, ADelta: Integer): Integer;
begin
  Result := AFrom;

  var LIdx := AFrom + ADelta;
  while (LIdx >= 0) and (LIdx < FTabs.Count) do
  begin
    if IsSelectable(LIdx) then
    begin
      Exit(LIdx);
    end;

    Inc(LIdx, ADelta);
  end;
end;

function TCustomTabControl.GetVisibleCount: Integer;
begin
  Result := 0;
  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].Visible then
    begin
      Inc(Result);
    end;
  end;
end;

function TCustomTabControl.GetVisibleTab(AIndex: Integer): TTabItem;
begin
  Result := nil;
  if AIndex < 0 then
  begin
    Exit;
  end;

  var LSeen := 0;
  for var I := 0 to FTabs.Count - 1 do
  begin
    if not FTabs[I].Visible then
    begin
      Continue;
    end;

    if LSeen = AIndex then
    begin
      Exit(FTabs[I]);
    end;

    Inc(LSeen);
  end;
end;

function TCustomTabControl.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  var LBar: TPoint;
  if not HitBar(AX, AY, LBar) then
  begin
    Exit;
  end;

  var LIdx := TabAtX(LBar.X);
  if (LIdx >= 0) and (LIdx < FTabs.Count) then
  begin
    Result := FTabs[LIdx];
  end;
end;

procedure TCustomTabControl.DesignItemClick(AItem: TPersistent);
begin
  var LIdx := TCollectionItem(AItem).Index;
  if LIdx <> FTabIndex then
  begin
    TabIndex := LIdx;
    DesignModified(Self);
  end;
end;

function TCustomTabControl.TabAtX(AX: Integer): Integer;
begin
  Result := -1;

  { 주의: 자리 계산은 TabRect 하나만 한다 — 여기와 Paint 가 각자 누적하면 숨김·닫기버튼처럼
    폭에 영향을 주는 것이 생길 때마다 어긋난다. }
  for var I := 0 to FTabs.Count - 1 do
  begin
    var LRect := BarTabRect(I);
    if LRect.IsEmpty then
    begin
      Continue;
    end;

    if (AX >= LRect.Left) and (AX < LRect.Right) then
    begin
      Exit(I);
    end;
  end;
end;

procedure TCustomTabControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 전체 배경 — 컨테이너(미지정 시 기존 Theme('bg') 폴백 = 회귀 0) }
  var LCtrlBg: TColor;
  if ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LCtrlBg) then
  begin
    ACanvas.Clear(LCtrlBg);
  end;

  { 주의: 세로 띠는 위쪽 탭 줄을 그대로 그리고 변환으로 돌려 얹는다 — TPageControl·자동 숨김 띠와 같은
    방식이다. 배치·판정도 같은 탭 줄 좌표(BarTabRect·HitBar)라 보이는 곳과 눌리는 곳이 갈리지 않는다. }
  var LRotated := IsVerticalBar;
  if LRotated then
  begin
    ACanvas.PushTransform(TTabStyleRenderer.BarMatrix(FTabPosition, Width));
  end;

  try
    PaintTabBar(ACanvas);
  finally
    if LRotated then
    begin
      ACanvas.PopTransform;
    end;
  end;

  if FOwnerDraw then
  begin
    PaintOwnerTabs;
  end;

  DrawBorder;
  DrawBorderEdges;
end;

procedure TCustomTabControl.SetOwnerDraw(AValue: Boolean);
begin
  if FOwnerDraw <> AValue then
  begin
    FOwnerDraw := AValue;
    Invalidate;
  end;
end;

procedure TCustomTabControl.PaintOwnerTabs;
begin
  for var I := 0 to FTabs.Count - 1 do
    DrawOwnerTab(I, TabRect(I), I = FTabIndex, FTabs[I].Enabled);
end;

procedure TCustomTabControl.DrawOwnerTab(AIndex: Integer; const ARect: TRect; AActive, AEnabled: Boolean);
begin
  if ARect.IsEmpty then
    Exit;

  var Item := Default(TDrawItemStruct);
  Item.CtlType := ODT_TAB;
  Item.itemID := AIndex;
  Item.itemAction := ODA_DRAWENTIRE;
  Item.rcItem := ARect;
  if AActive then
    Item.itemState := ODS_SELECTED;
  if not AEnabled then
    Item.itemState := Item.itemState or ODS_DISABLED;

  DrawGdiOnFrame(PaintTarget, Canvas, ARect, False, procedure
    begin
      Canvas.Font := Font;
      Canvas.Font.Color := Theme('text');
      Canvas.Brush.Color := Theme('tab.bar');
      Canvas.FillRect(Item.rcItem);
      Item.hDC := Canvas.Handle;
      Perform(CN_DRAWITEM, 0, LPARAM(@Item));
    end);
end;

procedure TCustomTabControl.CNDrawItem(var AMsg: TWMDrawItem);
begin
  DrawTab(AMsg.DrawItemStruct^.itemID, AMsg.DrawItemStruct^.rcItem, AMsg.DrawItemStruct^.itemState and ODS_SELECTED <> 0);
  AMsg.Result := 1;
end;

procedure TCustomTabControl.DrawTab(TabIndex: Integer; const Rect: TRect; Active: Boolean);
begin
  if Assigned(FOnDrawTab) then
    FOnDrawTab(Self, TabIndex, Rect, Active);
end;

procedure TCustomTabControl.PaintTabBar(ACanvas: TD2DCanvas);
var
  LTabRect: TRect;
  LFg: TColor;
begin
  { 핫패스 — 활성/비활성 스타일은 루프 밖에서 각 1회만 해석(탭마다 Resolve 금지). }
  var LStyleNormal := ResolvedStyle(ssNormal);
  var LStyleSelected := ResolvedStyle(ssSelected);

  { 탭 바 높이는 한 번만 환산해 재사용한다(핫패스). }
  var LTabH := EffectiveTabHeight;
  var LLen := BarLength;
  var LTop := BarTop;
  var LAtBottom := FTabPosition = tpBottom;

  { 탭 바 배경(::bar 부분 — Vcl.PageControl 과 같은 부분 이름을 쓴다) }
  var LBarStyle := ResolvedPartStyle('bar', ssNormal);
  var LBarBg: TColor;
  ResolveStyleColor(LBarStyle.Bg, Theme('tab.bar'), LBarBg);
  ACanvas.FillRect(Rect(0, LTop, LLen, LTop + LTabH), LBarBg);

  { 탭 바와 내용 사이 구분선 — 아래쪽 탭 줄이면 줄의 윗변이 내용 쪽이다. }
  var LBarBorder: TColor;
  ResolveStyleColor(LBarStyle.BorderColor, Theme('border'), LBarBorder);
  if LAtBottom then
  begin
    ACanvas.DrawHLine(0, LLen, LTop, LBarBorder);
  end
  else
  begin
    ACanvas.DrawHLine(0, LLen, LTabH - 1, LBarBorder);
  end;

  var LShapePos := tbpTop;
  if LAtBottom then
  begin
    LShapePos := tbpBottom;
  end;

  { 탭 그리기 — 자리는 BarTabRect 가 정한다(누적을 여기서 다시 하지 않는다). }
  for var I := 0 to FTabs.Count - 1 do
  begin
    LTabRect := BarTabRect(I);
    if LTabRect.IsEmpty then
    begin
      { 숨은 탭. }
      Continue;
    end;

    if FOwnerDraw then
    begin
      { PaintOwnerTabs 가 그린다. }
      Continue;
    end;

    { 주의: 왼쪽 띠는 탭 줄을 거울상으로 얹으므로 탭 하나를 제자리에서 다시 뒤집어 −90도 회전으로 되돌린다
      — 그래야 글자가 읽히고 닫기 글리프가 글자 끝(위)에 온다. 눌리는 자리는 CloseHitRect 가 맞춘다. }
    var LUnmirror := FTabPosition = tpLeft;
    if LUnmirror then
    begin
      ACanvas.PushTransform(TTabStyleRenderer.UnmirrorMatrix(LTabRect.Left, LTabRect.Right));
    end;

    { 글자색 폴백 산정(배경은 아래 공통 렌더러가 그린다) }
    var LActive := (I = FTabIndex);
    if LActive or (I = FHoverIndex) then
    begin
      LFg := Theme('text');
    end
    else
    begin
      LFg := Theme('text.secondary');
    end;

    { 주의: 배경 모양은 Vcl.TabStyleRenderer 가 단일 출처다 — Vcl.PageControl 과 같은 스타일 집합을
      쓴다. }
    var LShape := TTabStyleRenderer.DefaultParams(FTabStyle, LShapePos, Sc(1.0));
    { 배경색은 hover 진행률만큼 흐른다(모양은 즉시 바뀐다 — 반쯤 그려진 탭은 없다). }
    TTabStyleRenderer.PaintBackground(ACanvas, LTabRect, FTabStyle,
      LActive, I = FHoverIndex, LShape, HotPartStyle('tab', I, LActive));

    { 알약은 강조색 위에 글자가 놓인다. 기본 시트의 글자색(본문색)은 정한 색으로 보지 않는다. }
    var LOnPill := LActive and (FTabStyle = tsPill) and
      ((LStyleSelected.Fg = clNone) or (LStyleSelected.Fg = Theme('text')));
    if LOnPill then
    begin
      ResolveStyleColor(HotPartStyle('tab', I, True).Bg, Theme('accent'), LFg);
      LFg := TextColorOn(LFg);
    end;

    var LTabFg: TColor;
    if LActive then
    begin
      if LOnPill or not ResolveStyleColor(LStyleSelected.Fg, LFg, LTabFg) then
      begin
        LTabFg := LFg;
      end;
    end
    else
    begin
      if not ResolveStyleColor(LStyleNormal.Fg, LFg, LTabFg) then
      begin
        LTabFg := LFg;
      end;
    end;
    { 주의: 닫기가 켜져 있으면 글자는 그 자리를 <b>비켜</b> 가운데 정렬한다 — 안 그러면 긴 제목이
      글리프 밑으로 흘러 × 가 글자 위에 겹친다. }
    var LTextRect := LTabRect;
    if TabHasClose(I) then
    begin
      Dec(LTextRect.Right, CloseBoxSize + MulDiv(TC_CLOSE_GAP, CurrentPPI, 96));
    end;

    { 꺼진 탭은 흐리게 — 누를 수 없다는 것을 색으로 알린다. }
    var LTextAlpha := 1.0;
    if not FTabs[I].Enabled then
    begin
      LTextAlpha := 0.4;
    end;

    ACanvas.DrawTextRect(LTextRect, FTabs[I].Caption, taCenter, LTabFg, LTextAlpha);

    if TabHasClose(I) then
    begin
      var LClose := CloseRect(I);
      { 마우스가 글리프 위면 또렷하게, 아니면 흐리게 — 누를 수 있다는 것을 보이되
        읽는 데 방해하지 않는다. }
      var LCloseFg := LTabFg;
      var LAlpha := 0.55;
      if I = FCloseHoverIndex then
      begin
        LAlpha := 1.0;
        ACanvas.FillRoundRect(LClose, MulDiv(3, CurrentPPI, 96), Theme('button.hover'));
      end;

      { 주의: DrawClose 는 <b>중심 좌표 + 전체 폭</b>을 받는다(사각형이 아니다).
        글리프는 상자보다 조금 작게 — 상자 가장자리에 닿으면 답답해 보인다. }
      ACanvas.DrawClose(LClose.CenterPoint.X, LClose.CenterPoint.Y,
        MulDiv(LClose.Width, 2, 3), LCloseFg, LAlpha);
    end;

    { 활성 탭 악센트 라인(글리프 — 기존 유지). 내용과 맞닿는 변에 붙는다 — 아래쪽 탭 줄이면 윗변. }
    if LActive then
    begin
      if LAtBottom then
      begin
        ACanvas.FillRect(Rect(LTabRect.Left, LTop, LTabRect.Right, LTop + Sc(2)), Theme('accent'));
      end
      else
      begin
        ACanvas.FillRect(Rect(LTabRect.Left, LTabH - Sc(2), LTabRect.Right, LTabH), Theme('accent'));
      end;
    end;

    { 켜 두면 키보드로 왔을 때 어느 탭에 있는지 점선으로 보여 준다. 기본은 끔 —
      활성 탭에 이미 악센트 표시가 있어 겹치면 지저분하다(ShowFocusRect 참조). }
    if FShowFocusRect and LActive and Focused then
    begin
      var LFocusRect := LTabRect;
      LFocusRect.Inflate(-MulDiv(2, CurrentPPI, 96), -MulDiv(2, CurrentPPI, 96));
      ACanvas.DrawFocusRect(LFocusRect, LTabFg);
    end;

    if LUnmirror then
    begin
      ACanvas.PopTransform;
    end;
  end;
end;

function TCustomTabControl.WantKeyDlgCode: Word;
begin
  { 좌우 화살표를 대화상자가 포커스 이동에 쓰지 않고 이리로 넘기게 한다. }
  Result := DLGC_WANTARROWS;
end;

procedure TCustomTabControl.DoEnter;
begin
  inherited;

  { 포커스 표시는 그림이라 다시 그려야 나타난다. }
  Invalidate;
end;

procedure TCustomTabControl.DoExit;
begin
  inherited;

  Invalidate;
end;

procedure TCustomTabControl.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if FTabs.Count = 0 then
  begin
    Exit;
  end;

  { 주의: 숨었거나 꺼진 탭은 건너뛴다 — 방향키를 눌렀는데 아무 일도 안 일어나면
    사용자는 컨트롤이 죽은 줄 안다. 끝에서 되감지는 않는다. }
  var LNew: Integer;
  case Key of
    VK_LEFT:
      begin
        LNew := NextSelectable(FTabIndex, -1);
      end;

    VK_RIGHT:
      begin
        LNew := NextSelectable(FTabIndex, 1);
      end;

    { 세로 띠는 탭이 위에서 아래로 늘어서므로 ↑↓ 가 자연스러운 방향이다(←→ 도 그대로 둔다). }
    VK_UP:
      begin
        if not IsVerticalBar then
        begin
          Exit;
        end;

        LNew := NextSelectable(FTabIndex, -1);
      end;

    VK_DOWN:
      begin
        if not IsVerticalBar then
        begin
          Exit;
        end;

        LNew := NextSelectable(FTabIndex, 1);
      end;

    VK_HOME:
      begin
        LNew := NextSelectable(-1, 1);
      end;

    VK_END:
      begin
        LNew := NextSelectable(FTabs.Count, -1);
      end;
  else
    Exit;
  end;

  Key := 0;   // 먹은 키는 넘기지 않는다
  ChooseTab(LNew);
end;

procedure TCustomTabControl.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
var
  LIdx: Integer;
  LBar: TPoint;
begin
  { 주의: 판정은 탭 줄 좌표로 한다 — 그리기와 같은 좌표라 세로 띠에서도 보이는 곳과 눌리는 곳이 같다. }
  if (AButton = mbLeft) and HitBar(AX, AY, LBar) then
  begin
    { 주의: 닫기 글리프가 먼저다 — 아니면 닫으려 누른 것이 <b>탭 선택</b>으로 먹힌다. }
    LIdx := CloseAt(LBar.X, LBar.Y);
    if LIdx >= 0 then
    begin
      if Assigned(FOnCloseTab) then
      begin
        FOnCloseTab(Self, LIdx);
      end;

      inherited;

      Exit;
    end;

    LIdx := TabAtX(LBar.X);
    if LIdx >= 0 then
      ChooseTab(LIdx);
  end;
  inherited;
end;

procedure TCustomTabControl.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LNew: Integer;
  LBar: TPoint;
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  var LInBar := HitBar(AX, AY, LBar);
  if LInBar then
    LNew := TabAtX(LBar.X)
  else
    LNew := -1;

  { 닫기 글리프 위인지도 함께 본다 — 그래야 눌러도 되는 자리인지 보인다. }
  var LNewClose := -1;
  if LInBar then
  begin
    LNewClose := CloseAt(LBar.X, LBar.Y);
  end;

  if LNewClose <> FCloseHoverIndex then
  begin
    FCloseHoverIndex := LNewClose;
    Invalidate;
  end;

  if LNew <> FHoverIndex then
  begin
    FHoverIndex := LNew;
    ChangeHotPart(LNew);   { 탭 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TCustomTabControl.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FCloseHoverIndex >= 0 then
  begin
    FCloseHoverIndex := -1;
    Invalidate;
  end;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TCustomTabControl.ThemeChanged;
begin
  inherited;

  Invalidate;
end;

procedure TCustomTabControl.CMHintShow(var AMsg: TCMHintShow);
begin
  var LIndex := TabAtPos(AMsg.HintInfo.CursorPos.X, AMsg.HintInfo.CursorPos.Y);

  { 페이지 컨트롤의 탭은 FTabs 에 없다 }
  var LHint := '';
  if (LIndex >= 0) and (LIndex < FTabs.Count) then
  begin
    LHint := GetShortHint(FTabs[LIndex].Hint);
  end;

  if LHint = '' then
  begin
    inherited;

    Exit;
  end;

  AnswerPartHint(AMsg, LHint, TabRect(LIndex));
end;

function TCustomTabControl.StandsFor: TCommonControlKind;
begin
  Result := cckTab;
end;

procedure TCustomTabControl.DefaultHandler(var AMessage);
begin
  if not HandleTabMessage(Self, TMessage(AMessage)) then
    inherited DefaultHandler(AMessage);
end;

function TCustomTabControl.TabAtPos(AX, AY: Integer): Integer;
begin
  var LBar: TPoint;
  Result := if HitBar(AX, AY, LBar) then TabAtX(LBar.X) else -1;
end;

function TCustomTabControl.TabRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  var LBarRect := BarTabRect(AIndex);
  if LBarRect.IsEmpty then
  begin
    Exit;
  end;

  Result := TTabStyleRenderer.BarRectToClient(FTabPosition, Width, LBarRect);
end;

function TCustomTabControl.BarTabRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
  begin
    Exit;
  end;

  { 숨은 탭은 자리가 없다 — 빈 사각형을 돌려주면 그리기·판정이 저절로 건너뛴다. }
  if not FTabs[AIndex].Visible then
  begin
    Exit;
  end;

  var LX := 0;
  for var I := 0 to AIndex - 1 do
  begin
    { 주의: 숨은 탭은 폭도 간격도 차지하지 않는다 — 건너뛰지 않으면 빈 칸이 남는다. }
    if not FTabs[I].Visible then
    begin
      Continue;
    end;

    LX := LX + TabItemWidth(I) + MulDiv(TC_TAB_GAP, CurrentPPI, 96);
  end;

  var LW := TabItemWidth(AIndex);
  Result := Rect(LX, BarTop, LX + LW, BarTop + EffectiveTabHeight);
end;

function TCustomTabControl.UIARole: TUIARole;
begin
  Result := urTab;
end;

function TCustomTabControl.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomTabControl.UIAValue: string;
begin
  // 탭 컨트롤 자체는 단일 Value 를 갖지 않는다(선택된 탭 캡션은 항목 프래그먼트의 Name).
  Result := '';
end;

function TCustomTabControl.UIASelectionKey: NativeInt;
begin
  Result := FTabIndex;
end;

function TCustomTabControl.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TCustomTabControl.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomTabControl.UIAInvoke;
begin
  // 탭 컨트롤 루트는 Invoke 대상 아님(no-op).
end;

function TCustomTabControl.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomTabControl.UIAToggle;
begin
  // no-op.
end;

function TCustomTabControl.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomTabControl.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCustomTabControl.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  Result := nil;
  if FTabs.Count = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FTabs.Count - 1 do
    begin
      { 주의: 숨은 탭은 보조기술에도 내보내지 않는다 — 화면에 없는 것을 읽어 주면
        사용자가 찾아갈 수 없는 항목을 좇게 된다. }
      if not FTabs[I].Visible then
      begin
        Continue;
      end;

      var LClientRect := TabRect(I);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urTabItem;
      LElement.Name := FTabs[I].Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FTabIndex);
      LElement.Enabled := FTabs[I].Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCustomTabControl.UIAElementInvoke(const AId: Integer);
begin
  // 탭 활성화: 선택과 동일(탭은 클릭 즉시 전환).
  if (AId < 0) or (AId >= FTabs.Count) then
  begin
    Exit;
  end;

  ChooseTab(AId);
end;

procedure TCustomTabControl.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FTabs.Count) then
  begin
    Exit;
  end;

  ChooseTab(AId);
end;

procedure TCustomTabControl.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 탭 항목은 확장/축소 개념 없음(no-op).
end;

function TCustomTabControl.UIASelected: Boolean;
begin
  // 탭 컨트롤 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TCustomTabControl.UIASelectSelf;
begin
  // no-op.
end;

procedure TCustomTabControl.UIAElementToggle(const AId: Integer);
begin
  // 탭 항목은 체크 토글 개념 없음(no-op).
end;

function TCustomTabControl.UIARange: TUIARange;
begin
  // 탭 컨트롤은 RangeValue 패턴 미지원(Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TCustomTabControl.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TCustomTabControl.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TCustomTabControl.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TTabControl]);

end.
