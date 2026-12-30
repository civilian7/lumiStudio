/// <summary>
///   스크롤 가능한 커스텀 컨트롤 베이스. TScrollController 에 위임하여 D2D 오버레이 스크롤바를
///   제공합니다. 기본(AutoHide)은 포커스 보유 시 또는 스크롤바(트랙) 영역 호버 시에만 표시하고,
///   AutoHide=False 면 내용 초과 시 상시 표시합니다. 서브클래스는 ContentRect 안에 그립니다.
/// </summary>
unit Vcl.ScrollControl;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  System.UITypes,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.HintWindow,
  Vcl.PropertyTypes,
  Vcl.ScrollBarRenderer,
  Vcl.ScrollController,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>스크롤이 움직이는 <b>단위</b>.</summary>
  /// <remarks>
  ///   주의: <b>행이 큰 목록에서는 둘이 아주 다르게 느껴진다.</b> 픽셀 단위는 부드럽지만
  ///   <b>행이 반쯤 잘린 채</b> 멈추고, 행 단위는 늘 줄에 맞춰 서지만 한 번에 뛴다.
  ///   어느 쪽이 나은지는 <b>행 높이와 내용</b>이 정하므로 쓰는 쪽이 고르게 한다.
  ///   주의: <c>suPixel</c> 이 기본이다 — 바꾸면 이미 쓰는 화면들이 말없이 달라진다.
  /// </remarks>
  TScrollUnit = (
    suPixel,
    suRow
  );

  /// <summary>스크롤바 표시 옵션 (Vcl.ScrollController 재노출)</summary>
  TScrollBarVisible = Vcl.ScrollController.TScrollBarVisible;
  /// <summary>스크롤 원인 (Vcl.ScrollController 재노출)</summary>
  TScrollCause = Vcl.ScrollController.TScrollCause;
  /// <summary>스크롤 상태 묶음 (Vcl.ScrollController 재노출)</summary>
  TScrollEventInfo = Vcl.ScrollController.TScrollEventInfo;
  /// <summary>스크롤 알림 이벤트 (Vcl.ScrollController 재노출)</summary>
  TScrollInfoEvent = Vcl.ScrollController.TScrollInfoEvent;
  /// <summary>스크롤 힌트 요청 이벤트 (Vcl.ScrollController 재노출)</summary>
  TScrollHintEvent = Vcl.ScrollController.TScrollHintEvent;

  TScrollBars = class;
  TSyncBarsEvent = procedure of object;
  TStripColorEvent = function: TColor of object;

  /// <summary>
  ///   행 목록 컨트롤의 <b>홀수/짝수 행 배경색</b> 설정. <see cref="TScrollControl"/> 수준에서
  ///   한 번만 정의한다(리스트·체크리스트·리스트뷰가 모두 이 베이스 파생).
  ///   주의: <c>TGrid</c> 의 <c>goAlternateRows</c> + <c>AlternateRowInterval</c> +
  ///     <c>Colors.AltRow</c> 세 갈래를 하나의 서브프로퍼티로 모은 형태다.
  /// </summary>
  TAlternateRows = class(TProperty)
  strict private
    FColor: TColor;
    FEnabled: Boolean;
    FInterval: Integer;

    FOnChange: TNotifyEvent;

    procedure SetColor(const AValue: TColor);
    procedure SetEnabled(const AValue: Boolean);
    procedure SetInterval(const AValue: Integer);
  protected
    procedure Changed; override;
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;

    /// <summary>변경 통지(소유 컨트롤이 Invalidate). TBorder 와 같은 규약.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    /// <summary>
    ///   행 인덱스에 적용할 배경색을 돌려준다. 꺼져 있거나 홀수 구간이 아니면
    ///   <paramref name="ADefault"/> 를 그대로 돌려주므로 호출측은 분기 없이 쓸 수 있다.
    /// </summary>
    /// <param name="AIndex">0-based 행 인덱스.</param>
    /// <param name="ADefault">기본 배경색.</param>
    /// <param name="AFallback">Color 가 clNone 일 때 쓸 교차행 색(보통 Theme('grid.row.alt.bg')).</param>
    function  ColorFor(AIndex: Integer; ADefault, AFallback: TColor): TColor;
  published
    /// <summary>교차 행 배경색. clNone(기본)이면 호출측이 넘긴 테마 폴백을 쓴다.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>교차 배경 사용 여부. 기본 False — 켜지 않으면 렌더가 종전과 같다.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default False;
    /// <summary>
    ///   교차 주기(기본 1 = 한 줄씩). 2 면 두 줄씩 묶어 번갈아 칠한다.
    ///   0 이하는 1 로 보정한다(0 나눗셈·전 행 동일색 방지).
    /// </summary>
    property Interval: Integer read FInterval write SetInterval default 1;
  end;

  /// <summary>
  ///   스크롤바 한 줄(가로 또는 세로)을 그리는 내부 컨트롤. 호스트가 소유한다.
  /// </summary>
  TScrollStrip = class(TCustomControl)
  private
    FBars: TScrollBars;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    /// <summary>호스트에 종속된 스트립을 만듭니다. Owner/Parent 는 모두 호스트입니다.</summary>
    /// <param name="ABars">스크롤 상태를 든 막대 한 벌.</param>
    constructor CreateFor(ABars: TScrollBars); reintroduce;
  end;

  /// <summary>
  ///   컨트롤 하나의 스크롤바 둘을 전용 자식(<see cref="TScrollStrip"/>)으로 그리고, 안쪽 것을 보이는 자리로 굴린다.
  ///   <see cref="TScrollControl"/> 과 스스로 스크롤하는 폼이 함께 쓴다.
  /// </summary>
  TScrollBars = class
  private
    FOwner: Vcl.Base.Controls.TControl;
    FController: TScrollController;
    FHStrip: TScrollStrip;
    FVStrip: TScrollStrip;
    FInner: Vcl.Base.Controls.TControl;
    FHasKept: Boolean;
    FPlacing: Boolean;
    FTakesRoom: Boolean;
    FOnSync: TSyncBarsEvent;
    FOnStripColor: TStripColorEvent;
    procedure PlaceOne(var AStrip: TScrollStrip; AVertical, AShown: Boolean);
  public
    constructor Create(AOwner: Vcl.Base.Controls.TControl; AController: TScrollController);
    /// <summary>뷰포트를 지금 크기에 맞춘다(<see cref="OnSync"/>).</summary>
    procedure Sync;
    /// <summary>띠를 만들고, 스크롤 상태에 맞춰 놓고 감춘다.</summary>
    procedure Place;
    procedure Hide;
    /// <summary>띠를 없앤다. 다시 필요하면 <see cref="Place"/> 가 만든다.</summary>
    procedure Discard;
    procedure Invalidate;
    function  StripColor: TColor;
    /// <summary>포커스가 <paramref name="ATarget"/> 에 온 것이 그 칸을 마우스로 누른 때문인지 — 그때는 굴리지 않는다.</summary>
    function  PressedByMouse(ATarget: Vcl.Base.Controls.TControl): Boolean;
    /// <summary>안쪽 어디에 있든 <paramref name="ATarget"/> 이 보이게 꼭 필요한 만큼만 굴린다.</summary>
    /// <param name="ATarget">보일 컨트롤.</param>
    /// <param name="AWithGroups">
    ///   True(포커스를 따라갈 때)면 그것을 담은 묶음 가운데 화면에 다 들어가는 가장 바깥 것을 통째로 보이고, 이미 다 보이면
    ///   그대로 두며, 막대를 쓰는 방향으로만 굴린다. False 면 그것만 보인다.
    /// </param>
    /// <param name="AMarginX">왼쪽·오른쪽에 남길 자리.</param>
    /// <param name="AMarginY">위·아래에 남길 자리.</param>
    procedure Reveal(ATarget: Vcl.Base.Controls.TControl; AWithGroups: Boolean; AMarginX: Integer = 0;
      AMarginY: Integer = 0);
    property Controller: TScrollController read FController;
    /// <summary>내용을 담고 주인을 채우는 판(대화상자의 <c>ContentPanel</c>). 폼에서만 쓴다.</summary>
    property Inner: Vcl.Base.Controls.TControl read FInner write FInner;
    /// <summary><c>KeepsPlace</c> 인 자식은 굴러가지 않는다 — 폼에서만.</summary>
    property HasKept: Boolean read FHasKept write FHasKept;
    /// <summary>막대가 자리를 차지하는지 — 컨트롤러의 뷰포트에 그 자리가 들어 있으면 보이는 곳은 그만큼 좁다.</summary>
    property TakesRoom: Boolean read FTakesRoom write FTakesRoom;
    property OnSync: TSyncBarsEvent read FOnSync write FOnSync;
    property OnStripColor: TStripColorEvent read FOnStripColor write FOnStripColor;
  end;

  /// <summary>
  ///   스크롤 가능한 커스텀 컨트롤 베이스. 내부적으로 TScrollController 에 위임한다.
  /// </summary>
  /// <remarks>
  ///   <b>UIA Scroll 패턴을 여기서 한 번만 구현한다.</b> 파생 11종(ScrollBox·Memo·ListBox·
  ///   ListView·TreeView·ListBox·HexViewer·HtmlView·ThumbList·CommandView·ThemeViewer)이
  ///   전부 같은 스크롤 모델(ContentHeight/ScrollTop)을 쓰므로, 각자 구현하면 11벌의 퍼센트
  ///   변환 코드가 생기고 그중 하나만 어긋나도 자동화가 엉뚱한 위치로 스크롤한다.
  ///   파생은 <c>UIAPatterns</c> 에 <c>upScroll</c> 만 추가하면 된다(프로바이더는 패턴 광고와
  ///   인터페이스 구현이 <b>둘 다</b> 있을 때만 Scroll 패턴을 붙인다 — 죽은 패턴 방지).
  /// </remarks>
  /// <remarks>
  ///   베이스가 TBorderedControl 이라 파생 전체가 표준 Border
  ///   (Visible/Color/Width/Shape/CornerRadius)를 갖는다. Border.Visible 기본값이
  ///   False 이고 BorderThickness 가 비표시 시 0 을 반환하므로 파생의 클라이언트
  ///   영역·렌더링에는 영향이 없다. 테두리를 실제로 그리려면 파생 Paint 에서
  ///   DrawBorder 를 호출한다.
  /// </remarks>
  TScrollControl = class(TBorderedControl, IAccessibleScroll, IRevealHost)
  private
    FAlternateRows: TAlternateRows;
    procedure AlternateRowsChanged(ASender: TObject);
    procedure SetAlternateRows(const AValue: TAlternateRows);
  private
    FScroll: TScrollController;
    FBars: TScrollBars;
    FScrollBarWindowed: Boolean;
    FHintWnd: THintWindow;

    { 터치 팬(끌어서 스크롤) — 직전 접점 좌표. GID_PAN 은 <b>절대 좌표</b>를 주므로
      이전 값과의 차이로 이동량을 낸다. }
    FPanActive: Boolean;
    FPanLastX: Integer;
    FPanLastY: Integer;
    FTouchScroll: Boolean;

    FOnScrollHint: TScrollHintEvent;
    FOnScrollInfo: TScrollInfoEvent;
    FScrollStep: Integer;
    FScrollUnit: TScrollUnit;
    function  GetOnMarkDraw: TScrollMarkDrawEvent;
    function  GetScrollMarks(AVertical: Boolean): TScrollMarks;
    procedure SetOnMarkDraw(AValue: TScrollMarkDrawEvent);
    procedure SetScrollMarks(AVertical: Boolean; const AValue: TScrollMarks);
    procedure ScrollInfoNotify(ASender: TObject; const AInfo: TScrollEventInfo);
    procedure UpdateScrollHint(const AInfo: TScrollEventInfo);
    procedure InvalidateScrollStrips;
    procedure SetScrollBarWindowed(AValue: Boolean);
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>이 컨트롤 위에서 제스처가 시작될 때 — 어떤 제스처를 받을지 윈도우에 알린다.</summary>
    procedure WMGestureNotify(var AMsg: TMessage); message WM_GESTURENOTIFY;
    /// <summary>팬 제스처를 스크롤로 옮긴다.</summary>
    procedure WMGesture(var AMsg: TMessage); message WM_GESTURE;
    function  GetContentHeight: Integer;
    function  GetContentWidth: Integer;
    function  GetScrollBarAutoHide: Boolean;
    function  GetScrollBarVisible: TScrollBarVisible;
    function  GetScrollLeft: Integer;
    function  GetScrollTop: Integer;
    procedure SetScrollBarAutoHide(AValue: Boolean);
    procedure SetScrollBarVisible(AValue: TScrollBarVisible);
    procedure SetScrollLeft(AValue: Integer);
    procedure SetScrollTop(AValue: Integer);
    procedure ScrollNotify(Sender: TObject);
    procedure SyncViewport;
    { ScrollStripBgColor 는 virtual 이라 만들 때 걸어 두지 못한다 }
    function  StripColor: TColor;
  protected
    FEmptyText: string;
    procedure SetEmptyText(const AValue: string);
    /// <summary>
    ///   항목이 하나도 없을 때 가운데에 안내 문구를 그립니다. 파생이 <b>비어 있을 때</b>
    ///   <c>Paint</c> 안에서 부릅니다.
    /// </summary>
    /// <remarks>
    ///   주의: 비어 있는지 아는 것은 파생뿐이다(항목 수의 뜻이 목록·격자·표마다 다르다) —
    ///   그래서 <b>판정은 파생이 하고 그리기만 여기 둔다</b>.
    /// </remarks>
    procedure PaintEmptyText;
    procedure DoEnter; override;
    /// <summary>
    ///   스크롤 컨트롤의 <b>표준 키보드 조작</b>. 파생이 처리하지 않은 키만 여기서 받는다
    ///   (리뷰 29 "포커스를 가지는 모든 컨트롤은 키보드로 모든 동작을 제어").
    /// </summary>
    /// <remarks>
    ///   위/아래·좌/우 = 한 스텝, PageUp/PageDown = 한 화면, Ctrl+Home/End = 처음/끝.
    ///   파생이 자기 의미로 쓰는 키(리스트의 항목 이동 등)는 <c>inherited</c> 앞에서
    ///   <c>Key := 0</c> 으로 소비하면 여기까지 오지 않는다.
    /// </remarks>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;

    /// <summary>
    ///   방향키가 <b>선택을 옮기는</b> 컨트롤이면 <c>True</c> 를 돌려줍니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>이것이 없으면 목록에서 방향키가 스크롤에 먹힌다.</b> 파생 클래스가
    ///   <c>inherited</c> 를 먼저 부르는 순간 여기서 <c>Key := 0</c> 이 되어, 정작
    ///   선택을 옮기는 코드는 <b>한 번도 돌지 않는다</b> — 화면은 스크롤만 되고
    ///   고른 줄은 그대로다.
    ///   주의: 기본은 <c>False</c> 다 — 선택이라는 개념이 없는 컨트롤(문서 뷰어 등)에서는
    ///   방향키가 곧 스크롤이다.
    /// </remarks>
    function  ArrowKeysMoveSelection: Boolean; virtual;

    /// <summary>
    ///   <c>suRow</c> 일 때 한 걸음의 높이. 기본은 <c>ScrollStep</c> 입니다.
    /// </summary>
    /// <remarks>주의: 행 높이를 아는 것은 파생 클래스뿐이다 — 여기서는 물어보기만 한다.</remarks>
    function  ScrollRowHeight: Integer; virtual;
    function  WantKeyDlgCode: Word; override;
    procedure DoExit; override;
    function DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    /// <summary>콘텐츠 영역(= 클라이언트 전체, 오버레이라 스크롤바 공간 예약 없음).</summary>
    function ContentRect: TRect;
    function IsScrollBarHit(AX, AY: Integer): Boolean;
    function IsScrollDragging: Boolean;
    function CanDragFrom(X, Y: Integer): Boolean; override;

    /// <summary>세로 스크롤바가 현재 활성(콘텐츠가 뷰포트 세로를 초과)인지.</summary>
    function HasVScroll: Boolean;
    /// <summary>가로 스크롤바가 현재 활성(콘텐츠가 뷰포트 가로를 초과)인지.</summary>
    function HasHScroll: Boolean;
    /// <summary>현재 DPI 기준 스크롤바 폭(device px). 자식 배치 영역 예약 등에 사용.</summary>
    function EffectiveScrollBarWidth: Integer;

    /// <summary>스크롤 오프셋이 변경될 때 호출됩니다(마우스/휠/드래그/프로그램). 기본 no-op.
    ///   windowed 자식을 담는 서브클래스가 오버라이드하여 자식을 오프셋만큼 재배치합니다.</summary>
    procedure Scrolled; virtual;

    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;

    /// <summary>스크롤 컨트롤러에 전달할 뷰포트 영역. 기본은 ClientRect(전체). 헤더/상태바를 제외한 서브클래스는 오버라이드.</summary>
    function ScrollViewportRect: TRect; virtual;

    /// <summary>스크롤바를 그릴 영역(컨트롤 안쪽 가장자리). 기본은 ScrollViewportRect 와 동일.
    /// 텍스트 패딩만큼 뷰포트를 좁히면서도 스크롤바는 가장자리에 붙이려는 컨트롤(메모 등)이 오버라이드.</summary>
    function ScrollBarBoundsRect: TRect; virtual;

    /// <summary>스크롤바 오버레이를 D2D 로 그립니다. 서브클래스 Paint 끝에서 호출합니다.</summary>
    /// <remarks>
    ///   <c>ScrollBarWindowed</c> 가 켜져 있으면 스크롤바는 전용 자식 윈도우가 그리므로
    ///   여기서는 아무것도 하지 않습니다(이중 렌더 방지).
    /// </remarks>
    procedure PaintScrollBars; overload;
    procedure PaintScrollBars(AD2D: TD2DCanvas); overload;

    /// <summary>
    ///   스크롤바 띠의 배경색. 스트립 윈도우가 자기 영역을 이 색으로 채운 뒤 바를 그립니다.
    ///   기본은 <c>Theme('bg')</c> — 배경을 달리 칠하는 파생이 오버라이드합니다.
    /// </summary>
    function  ScrollStripBgColor: TColor; virtual;
    /// <summary>스크롤 상태와 그 막대 한 벌 — 내용을 굴리는 것(<c>Vcl.ScrollContent</c>)이 쓴다.</summary>
    property ScrollBars: TScrollBars read FBars;
    /// <summary>포커스가 <paramref name="ATarget"/> 에 온 것이 그 칸을 마우스로 누른 때문인지 — 그때는 굴리지 않는다.</summary>
    function PressedByMouse(ATarget: Vcl.Base.Controls.TControl): Boolean;

    /// <summary>
    ///   스크롤바 스트립 윈도우의 생성·배치·표시를 현재 스크롤 상태에 맞춰 갱신합니다.
    ///   <c>ScrollBarWindowed</c> 가 꺼져 있으면 무동작입니다.
    /// </summary>
    procedure UpdateScrollStrips;

    /// <summary>
    ///   스크롤바를 <b>전용 자식 윈도우</b>로 그릴지 여부. 기본 False(호스트 표면에 오버레이).
    /// </summary>
    /// <remarks>
    ///   windowed 자식을 담는 컨테이너(예: <c>TScrollBox</c>)만 켭니다. 자식 컨트롤이
    ///   스크롤바 띠에 걸쳐도 가려지지 않게 하려는 용도입니다 — 배경만 직접 그리는 컨트롤
    ///   (그리드·리스트·트리 등)은 가려질 자식이 없으므로 켤 이유가 없습니다.
    ///   자세한 배경은 <see cref="TScrollStrip"/> 를 보십시오.
    /// </remarks>
    property ScrollBarWindowed: Boolean read FScrollBarWindowed write SetScrollBarWindowed;

    /// <summary>콘텐츠 전체 크기를 설정합니다.</summary>
    procedure SetContentSize(AWidth, AHeight: Integer);

    /// <summary>스크롤바 auto-hide 정책. True(기본)면 포커스 보유 시 또는 스크롤바(트랙) 영역 호버 시에만,
    ///   False 면 내용 초과 시 상시 표시.</summary>
    property ScrollBarAutoHide: Boolean read GetScrollBarAutoHide write SetScrollBarAutoHide;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   <paramref name="AChild"/> 가 보이는 자리로 세로 스크롤한다(<c>IRevealHost</c>). 검증기가
    ///   스크롤 밖의 실패 칸에 포커스를 주기 전에 부른다. 이미 보이면 아무것도 하지 않는다.
    /// </summary>
    /// <param name="AChild">이 컨트롤의 직계 자식.</param>
    procedure RevealChild(AChild: TControl);
    /// <summary>
    ///   안쪽 어디에 있든 <paramref name="ATarget"/> 이 보이게 굴립니다. 이미 다 보이면 그대로 둡니다.
    /// </summary>
    /// <remarks>
    ///   칸을 담은 묶음(패널·그룹 상자) 가운데 화면에 다 들어가는 가장 바깥 것을 통째로 보이고, 들어가는 묶음이 없으면 칸만
    ///   보입니다. 칸이 화면보다 크면 윗부분(왼쪽)입니다. 스크롤 막대를 쓰는 방향으로만 굴립니다.
    /// </remarks>
    procedure RevealInside(ATarget: Vcl.Base.Controls.TControl);

    /// <summary>
    ///   항목이 하나도 없을 때 가운데에 <b>대신 그릴 안내 문구</b>. 비우면 아무것도
    ///   그리지 않습니다(기본).
    /// </summary>
    /// <remarks>
    ///   주의: <b>빈 목록은 고장난 것처럼 보인다</b> — 테두리만 남은 상자를 보고 사용자는
    ///   무엇을 해야 할지 알 수 없다. "여기로 끌어 놓으세요" 한 줄이 그 자리를 설명한다.
    ///   <para>목록·격자·표가 모두 같은 이유로 필요하므로 <b>베이스</b>에 둔다 — 처음에는
    ///   <c>TListBox</c> 에만 만들었더니 형제 둘에 없어 비대칭이 됐다.</para>
    ///   <para>파생은 <c>published property EmptyText;</c> 로 재공개한다.</para>
    /// </remarks>
    property EmptyText: string read FEmptyText write SetEmptyText;

    /// <summary>
    ///   홀수/짝수 행 배경색(A7 공통 규격). 기본 <c>Enabled=False</c> 라 켜지 않으면
    ///   렌더가 종전과 같다. 행 목록을 그리는 파생(<c>TListView</c>·<c>TListBox</c>·
    ///   <c>TListView</c> 등)이 <see cref="TAlternateRows.ColorFor"/> 로 배경색을 정한다.
    /// </summary>
    property AlternateRows: TAlternateRows read FAlternateRows write SetAlternateRows;
    /// <summary>콘텐츠 전체 높이(px).</summary>
    property ContentHeight: Integer read GetContentHeight;
    /// <summary>콘텐츠 전체 너비(px).</summary>
    property ContentWidth: Integer read GetContentWidth;
    /// <summary>현재 가로 스크롤 오프셋(px). 대입하면 즉시 스크롤합니다.</summary>
    property ScrollLeft: Integer read GetScrollLeft write SetScrollLeft;
    /// <summary>스크롤이 움직이는 단위(픽셀 / 행). 기본은 <c>suPixel</c>.</summary>
    /// <remarks>
    ///   주의: <c>suRow</c> 는 <see cref="ScrollRowHeight"/> 가 0 보다 클 때만 뜻이 있다 —
    ///   행 높이를 모르면 픽셀처럼 움직인다.
    /// </remarks>
    property ScrollUnit: TScrollUnit read FScrollUnit write FScrollUnit default suPixel;

    /// <summary>현재 세로 스크롤 오프셋(px). 대입하면 즉시 스크롤합니다.</summary>
    property ScrollTop: Integer read GetScrollTop write SetScrollTop;
    /// <summary>가능한 최대 가로 오프셋(= ContentWidth - 뷰포트 너비, 최소 0).</summary>
    function  MaxScrollLeft: Integer;
    /// <summary>가능한 최대 세로 오프셋(= ContentHeight - 뷰포트 높이, 최소 0).</summary>
    function  MaxScrollTop: Integer;

    /// <summary>맨 처음으로 스크롤합니다(오프셋 0).</summary>
    /// <param name="AVertical">True 면 세로, False 면 가로.</param>
    procedure ScrollToHome(AVertical: Boolean = True);
    /// <summary>맨 끝으로 스크롤합니다.</summary>
    /// <param name="AVertical">True 면 세로, False 면 가로.</param>
    procedure ScrollToEnd(AVertical: Boolean = True);
    /// <summary>지정 오프셋으로 스크롤합니다. 범위를 벗어나면 자동으로 잘립니다.</summary>
    /// <param name="APos">목표 오프셋(콘텐츠 좌표).</param>
    /// <param name="AVertical">True 면 세로, False 면 가로.</param>
    procedure ScrollToPos(APos: Integer; AVertical: Boolean = True);
    /// <summary>
    ///   지정 콘텐츠 구간이 화면에 들어오도록 <b>최소한만</b> 스크롤합니다.
    ///   이미 전부 보이면 아무 일도 하지 않습니다.
    /// </summary>
    /// <param name="AFrom">구간 시작(콘텐츠 좌표).</param>
    /// <param name="ATo">구간 끝(콘텐츠 좌표).</param>
    /// <param name="AVertical">True 면 세로, False 면 가로.</param>
    procedure ScrollIntoView(AFrom, ATo: Integer; AVertical: Boolean = True);

    /// <summary>
    ///   스크롤바 트랙에 표시할 위치 마커. 콘텐츠 전체가 트랙 전체에 대응하는
    ///   개요(overview ruler) 좌표계이므로 스크롤해도 다시 설정할 필요가 없습니다.
    /// </summary>
    /// <param name="AVertical">True 면 세로 스크롤바, False 면 가로.</param>
    property ScrollMarks[AVertical: Boolean]: TScrollMarks read GetScrollMarks write SetScrollMarks;

    /// <summary>스크롤바에 직접 그릴 기회를 주는 콜백(썸 앞/뒤 2단계).</summary>
    property OnScrollBarDraw: TScrollMarkDrawEvent read GetOnMarkDraw write SetOnMarkDraw;
    /// <summary>
    ///   스크롤 힌트 창을 지정 텍스트로 띄웁니다(썸 옆에 배치). 빈 문자열이면 감춥니다.
    ///   썸을 드래그하는 동안에는 <c>OnScrollHint</c> 를 통해 자동으로 호출되므로, 직접
    ///   부를 일은 그 밖의 상황(검색 이동 등)에서 위치를 알릴 때입니다.
    /// </summary>
    /// <param name="AText">표시할 텍스트. 빈 문자열이면 힌트를 감춥니다.</param>
    /// <param name="AVertical">기준이 될 스크롤바(세로면 True).</param>
    procedure ShowScrollHint(const AText: string; AVertical: Boolean = True);
    /// <summary>스크롤 힌트 창을 감춥니다. 이미 감춰져 있으면 아무 일도 하지 않습니다.</summary>
    procedure HideScrollHint;

    /// <summary>스크롤이 발생할 때마다 원인·위치와 함께 호출됩니다.</summary>
    property OnScrollInfo: TScrollInfoEvent read FOnScrollInfo write FOnScrollInfo;
    /// <summary>
    ///   스크롤 위치의 힌트 텍스트를 묻습니다. 썸을 드래그하는 동안 자동으로 호출되며,
    ///   빈 문자열이 아니면 썸 옆에 힌트 창을 띄웁니다.
    /// </summary>
    property OnScrollHint: TScrollHintEvent read FOnScrollHint write FOnScrollHint;

    // IAccessibleScroll — UIA Scroll 패턴(IScrollProvider). 파생 전체가 공유한다.
    /// <summary>현재 스크롤 상태(가능 여부·퍼센트·뷰 크기)를 UIA 규약(0~100)으로 보고합니다.</summary>
    function  UIAScrollInfo: TUIAScrollInfo;
    /// <summary>지정 증분만큼 스크롤합니다.</summary>
    /// <param name="AHorz">수평 증분(saNoAmount=변경 없음).</param>
    /// <param name="AVert">수직 증분(saNoAmount=변경 없음).</param>
    procedure UIAScroll(const AHorz, AVert: TUIAScrollAmount);
    /// <summary>스크롤 위치를 퍼센트(0~100)로 설정합니다. 음수는 해당 축 유지.</summary>
    /// <param name="AHorzPercent">수평 위치(0~100), 음수면 유지.</param>
    /// <param name="AVertPercent">수직 위치(0~100), 음수면 유지.</param>
    procedure UIAScrollToPercent(const AHorzPercent, AVertPercent: Double);
    /// <summary>
    ///   지정 내부 요소가 보이도록 스크롤합니다. 베이스는 요소 개념이 없어 no-op —
    ///   항목을 가진 파생(리스트·트리 등)이 오버라이드합니다.
    /// </summary>
    /// <param name="AId">대상 요소 Id.</param>
    procedure UIAElementScrollIntoView(const AId: Integer); virtual;
    destructor Destroy; override;

    /// <summary>
    ///   한 번에 굴러가는 양(96DPI 기준 논리 px). <c>0</c>(기본)이면 컨트롤이 알아서 정합니다.
    /// </summary>
    /// <remarks>
    ///   VCL 의 <c>TControlScrollBar.Increment</c> 에 해당합니다 — 행 단위로 스크롤해야 하는
    ///   목록·인스펙터에서 행 높이를 넣으십시오. 지정한 값은 <b>현재 DPI 로 환산</b>됩니다.
    /// </remarks>
    property ScrollStep: Integer read FScrollStep write FScrollStep default 0;
    /// <summary>스크롤바를 언제 보일지(늘·필요할 때만·숨김).</summary>
    property ScrollBarVisible: TScrollBarVisible read GetScrollBarVisible write SetScrollBarVisible;
    /// <summary>
    ///   터치 스크린에서 <b>손가락으로 끌어</b> 내용을 스크롤할 수 있게 합니다(기본 True).
    /// </summary>
    /// <remarks>
    ///   윈도우의 팬 제스처(<c>GID_PAN</c>)를 받아 스크롤로 옮깁니다. 관성(손을 뗀 뒤에도
    ///   미끄러지는 것)과 경계에서 튕기는 표시도 윈도우가 만들어 함께 보냅니다.
    ///   <para>주의: 이 컨트롤을 상속한 모든 컨트롤(트리·목록·뷰어 등)이 함께 얻습니다 —
    ///   컨트롤마다 따로 켤 필요가 없습니다.</para>
    ///   <para>주의: 손가락으로 <b>고르는</b> 동작(탭)은 종전대로 마우스 이벤트로 들어옵니다.
    ///   이 스위치는 <b>끄는</b> 동작만 가로챕니다.</para>
    /// </remarks>
    property TouchScroll: Boolean read FTouchScroll write FTouchScroll default True;
  end;

// 서브클래스에서 Vcl.ScrollController 를 직접 uses 하지 않아도 enum 멤버를 쓸 수 있도록 재노출
const
  sbvNone       = Vcl.ScrollController.sbvNone;
  sbvVertical   = Vcl.ScrollController.sbvVertical;
  sbvHorizontal = Vcl.ScrollController.sbvHorizontal;
  sbvBoth       = Vcl.ScrollController.sbvBoth;

  { 주의: TScrollCause 는 타입만 재노출돼 있어서 <b>멤버를 쓸 수가 없었다</b> —
    OnScrollInfo 를 받아 원인별로 분기하려면 Vcl.ScrollController 를 직접 uses 해야 했다.
    타입을 빌려주면 그 값도 함께 빌려줘야 쓸 수 있다. }
  sccProgram    = Vcl.ScrollController.sccProgram;
  sccWheel      = Vcl.ScrollController.sccWheel;
  sccArrow      = Vcl.ScrollController.sccArrow;
  sccTrackPage  = Vcl.ScrollController.sccTrackPage;
  sccThumbDrag  = Vcl.ScrollController.sccThumbDrag;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.WinForms,    // Screen — 힌트 최대 폭 계산
  Vcl.Style,      // ResolveStyleColor — 시트 우선, 테마 폴백
  Vcl.Themes;      // Theme() — 스크롤바 스트립 배경색
{$ENDREGION}

const
  /// 스크롤 힌트 창과 스크롤바 사이 간격(px, 96DPI 기준).
  HINT_GAP = 6;
  /// 화살표 키 한 번의 스크롤 양(96DPI 논리 px). 휠 한 칸과 같은 감각으로 맞춘다.
  SCROLL_KEY_STEP = 40;

{$REGION 'TScrollStrip'}

constructor TScrollStrip.CreateFor(ABars: TScrollBars);
begin
  { Owner 를 호스트로 두어 수명은 호스트가 책임진다. Name 을 비워 두면 .dfm 스트리밍
    대상이 되지 않으므로(스트리밍은 이름 있는 컴포넌트만) 디자인타임에 새어 나가지 않는다. }
  inherited Create(ABars.FOwner);

  FBars := ABars;

  SetSubComponent(True);
  TabStop := False;

  { Parent 를 가장 먼저 지정한다 — 이후 SetBounds/Visible 이 핸들을 요구한다. }
  Parent := ABars.FOwner;
  Visible := False;
end;

procedure TScrollStrip.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FBars.FController) then
  begin
    FBars.FController.MouseEnter;
  end;
  Invalidate;
end;

procedure TScrollStrip.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FBars.FController) then
  begin
    FBars.FController.MouseLeave;
  end;
  Invalidate;
end;

function TScrollStrip.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  FBars.Sync;
  Result := FBars.FController.MouseWheel(AShift, AWheelDelta);
end;

procedure TScrollStrip.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 컨트롤러는 호스트 클라이언트 좌표로 계산하므로 스트립 원점만큼 되돌려 넘긴다.
    호스트의 MouseDown 이 아니라 컨트롤러로 곧장 보내는 이유는, 이 클릭이 호스트의
    항목 선택 같은 자체 로직까지 건드리면 안 되기 때문이다. }
  FBars.Sync;
  FBars.FController.MouseDown(AButton, AShift, AX + Left, AY + Top);
  Invalidate;
end;

procedure TScrollStrip.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  FBars.Sync;
  FBars.FController.MouseMove(AShift, AX + Left, AY + Top);
  Invalidate;
end;

procedure TScrollStrip.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBars.FController.MouseUp(AButton, AShift, AX + Left, AY + Top);
  Invalidate;
end;

procedure TScrollStrip.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 스트립은 불투명하다 — 띠에 걸친 자식은 여기서 잘려 보인다. 네이티브 스크롤바가
    논클라이언트 영역이라 자식이 잘려 보이던 것과 같은 결과다(의도한 동작). }
  D2D.FillRect(ClientRect, FBars.StripColor);

  { 호스트 클라이언트 좌표계로 옮겨 컨트롤러가 계산한 위치 그대로 그린다.
    반대쪽 바는 스트립 밖이라 윈도우 클리핑으로 잘린다. }
  D2D.TranslateBy(-Left, -Top);
  try
    FBars.Sync;
    FBars.FController.Paint(D2D);
  finally
    D2D.PopTransform;
  end;
end;

{$ENDREGION}

{$REGION 'TScrollBars'}

constructor TScrollBars.Create(AOwner: Vcl.Base.Controls.TControl; AController: TScrollController);
begin
  inherited Create;

  FOwner := AOwner;
  FController := AController;
end;

procedure TScrollBars.Sync;
begin
  if Assigned(FOnSync) then
  begin
    FOnSync();
  end;
end;

function TScrollBars.StripColor: TColor;
begin
  Result := if Assigned(FOnStripColor) then FOnStripColor() else Theme('bg');
end;

{ 바뀐 것이 있을 때만 옮기고 올린다. 주의: 그릴 때마다 불리는데 SetBounds·BringToFront 는 값이 같아도
  다시 그리기를 부른다 — 그냥 부르면 그리기가 끝없이 되풀이되고, 게시된 그리기에 밀려 마우스 입력이 오지 않는다. }
procedure PlaceStrip(AStrip: TControl; const ARect: TRect);
begin
  if AStrip.BoundsRect <> ARect then
  begin
    AStrip.SetBounds(ARect.Left, ARect.Top, ARect.Width, ARect.Height);
  end;

  AStrip.Visible := True;

  var LParent := AStrip.Parent;
  if Assigned(LParent) and (LParent.Controls[LParent.ControlCount - 1] <> AStrip) then
  begin
    { 띠가 둘이면 둘 다 맨 위일 수는 없다 — 위에 다른 띠만 있으면 그대로 둔다(번갈아 올리면 또 되풀이된다). }
    for var I := LParent.ControlCount - 1 downto 0 do
    begin
      if LParent.Controls[I] = AStrip then
      begin
        Exit;
      end;

      if not (LParent.Controls[I] is TScrollStrip) then
      begin
        Break;
      end;
    end;

    AStrip.BringToFront;
  end;
end;

procedure TScrollBars.PlaceOne(var AStrip: TScrollStrip; AVertical, AShown: Boolean);
begin
  if AShown then
  begin
    if not Assigned(AStrip) then
    begin
      AStrip := TScrollStrip.CreateFor(Self);
    end;

    { 띠 영역은 컨트롤러·렌더러에게 묻는다 — 모서리 겹침을 덜어 낸 자리이고, 확장(호버·끌기)
      중에는 안쪽으로 넓어진 자리다. 스트립은 제 창 밖에 그릴 수 없으므로 창 자체를 넓혀야
      넓어진 띠가 자식 위에 겹쳐 보인다. }
    PlaceStrip(AStrip, TScrollBarRenderer.ActiveBounds(FController.BarState(AVertical)));
  end
  else
  if Assigned(AStrip) then
  begin
    AStrip.Visible := False;
  end;
end;

procedure TScrollBars.Place;
begin
  { 스트립을 만들거나 옮기면 Parent 의 배치가 다시 돌고, 거기서 콘텐츠 크기를 재계산하며 여기로 되돌아온다 —
    재진입을 막는다. }
  if FPlacing or (csDestroying in FOwner.ComponentState) then
  begin
    Exit;
  end;

  FPlacing := True;
  try
    Sync;
    PlaceOne(FVStrip, True, FController.HasV);
    PlaceOne(FHStrip, False, FController.HasH);
  finally
    FPlacing := False;
  end;
end;

procedure TScrollBars.Hide;
begin
  if Assigned(FVStrip) then
  begin
    FVStrip.Visible := False;
  end;

  if Assigned(FHStrip) then
  begin
    FHStrip.Visible := False;
  end;
end;

procedure TScrollBars.Discard;
begin
  FreeAndNil(FVStrip);
  FreeAndNil(FHStrip);
end;

procedure TScrollBars.Invalidate;
begin
  if Assigned(FVStrip) and FVStrip.Visible then
  begin
    FVStrip.Invalidate;
  end;

  if Assigned(FHStrip) and FHStrip.Visible then
  begin
    FHStrip.Invalidate;
  end;
end;

function TScrollBars.PressedByMouse(ATarget: Vcl.Base.Controls.TControl): Boolean;

  function Holds(AOuter, AInner: Vcl.Base.Controls.TControl): Boolean;
  begin
    while Assigned(AInner) and (AInner <> AOuter) do
    begin
      AInner := AInner.Parent;
    end;
    Result := Assigned(AInner);
  end;

begin
  var LPressed := FOwner.MouseTarget;
  { 바깥 상자를 누른 처리기가 칸으로 포커스를 옮긴 것은 누른 것이 아니다 }
  Result := Assigned(LPressed) and (LPressed <> FOwner) and Holds(FOwner, LPressed) and
    (Holds(ATarget, LPressed) or Holds(LPressed, ATarget));
end;

procedure TScrollBars.Reveal(ATarget: Vcl.Base.Controls.TControl; AWithGroups: Boolean; AMarginX, AMarginY: Integer);

  { 한 방향으로 얼마나 굴릴지. AStarts·AEnds 는 보일 것부터 바깥 묶음까지의 자리다 }
  function Delta(const AStarts, AEnds: TArray<Single>; AView, AMargin: Integer): Integer;
  begin
    { 포커스를 따라갈 때는 이미 다 보이면 그대로 둔다 }
    if AWithGroups and (AStarts[0] >= 0) and (AEnds[0] <= AView) then
    begin
      Exit(0);
    end;

    var LShown := 0;
    for var I := 1 to High(AStarts) do
    begin
      if AEnds[I] - AStarts[I] <= AView then
      begin
        LShown := I;
      end;
    end;

    { 끝이 보이는 만큼만 가되, 시작은 언제나 보인다 }
    var LStart := Floor(AStarts[LShown]) - AMargin;
    var LEnd := Ceil(AEnds[LShown]) + AMargin;
    Result := if LStart < 0 then LStart else Min(LStart, Max(0, LEnd - AView));
  end;

begin
  if not Assigned(ATarget) or (ATarget = FOwner) then
  begin
    Exit;
  end;

  Sync;

  { 막대의 자리는 보이는 곳이 아니다 }
  var LView := FController.ViewportRect;
  if FTakesRoom and FController.HasV then
  begin
    LView.Right := Min(LView.Right, FController.BarState(True).Bounds.Left);
  end;
  if FTakesRoom and FController.HasH then
  begin
    LView.Bottom := Min(LView.Bottom, FController.BarState(False).Bounds.Top);
  end;

  if LView.IsEmpty then
  begin
    { 아직 보이는 곳이 없다 — 크기를 모르고 굴리면 엉뚱한 데로 간다 }
    Exit;
  end;

  var LLefts, LTops, LRights, LBottoms: TArray<Single>;
  var LItem := ATarget;
  while Assigned(LItem) and (LItem <> FOwner) do
  begin
    var LHolder := LItem.Parent;

    if FHasKept and (LItem <> FInner) and ((LHolder = FInner) or (LHolder = FOwner)) and LItem.KeepsPlace then
    begin
      { 굴러가지 않는 것(메뉴 막대·상태 표시줄) 안의 것이다 }
      Exit;
    end;

    if (Length(LLefts) = 0) or (AWithGroups and (LItem <> FInner)) then
    begin
      LLefts := LLefts + [Single(0)];
      LTops := LTops + [Single(0)];
      LRights := LRights + [Single(LItem.Width)];
      LBottoms := LBottoms + [Single(LItem.Height)];
    end;

    { 안쪽 상자가 가린 데는 보일 수 없으니 자리로 치지 않는다 }
    for var I := 0 to High(LTops) do
    begin
      LLefts[I] := LLefts[I] + LItem.Left;
      LTops[I] := LTops[I] + LItem.Top;
      LRights[I] := LRights[I] + LItem.Left;
      LBottoms[I] := LBottoms[I] + LItem.Top;
      if (LHolder is TScrollControl) and (LHolder <> FOwner) then
      begin
        LLefts[I] := EnsureRange(LLefts[I], 0, LHolder.Width);
        LTops[I] := EnsureRange(LTops[I], 0, LHolder.Height);
        LRights[I] := EnsureRange(LRights[I], 0, LHolder.Width);
        LBottoms[I] := EnsureRange(LBottoms[I], 0, LHolder.Height);
      end;
    end;

    LItem := LHolder;
  end;

  if not Assigned(LItem) then
  begin
    Exit;
  end;

  for var I := 0 to High(LTops) do
  begin
    LLefts[I] := LLefts[I] - LView.Left;
    LTops[I] := LTops[I] - LView.Top;
    LRights[I] := LRights[I] - LView.Left;
    LBottoms[I] := LBottoms[I] - LView.Top;
  end;

  { 포커스를 따라갈 때는 막대를 쓰는 방향으로만 굴린다 }
  if not AWithGroups or (FController.ScrollBarVisible in [sbvVertical, sbvBoth]) then
  begin
    FController.OffsetY := FController.OffsetY + Delta(LTops, LBottoms, LView.Height, AMarginY);
  end;
  if not AWithGroups or (FController.ScrollBarVisible in [sbvHorizontal, sbvBoth]) then
  begin
    FController.OffsetX := FController.OffsetX + Delta(LLefts, LRights, LView.Width, AMarginX);
  end;
end;

{$ENDREGION}

{$REGION 'TScrollControl'}

/// <summary>
///   UIA 스크롤 퍼센트를 계산한다. 스크롤 여지(콘텐츠 - 뷰포트)가 없으면 -1
///   (UIA_ScrollPatternNoScroll)을 돌려 "이 축은 스크롤 불가"를 알린다.
/// </summary>
function ScrollPercentOf(AOffset, AContent, AViewport: Integer): Double;
begin
  var LMax := AContent - AViewport;
  if LMax <= 0 then
  begin
    Exit(-1);   // UIA_ScrollPatternNoScroll
  end;

  Result := EnsureRange(AOffset / LMax * 100, 0, 100);
end;

/// <summary>뷰포트가 콘텐츠에서 차지하는 비율(0~100). 콘텐츠가 뷰포트 이하면 100(전체가 보임).</summary>
function ViewSizeOf(AContent, AViewport: Integer): Double;
begin
  if (AContent <= 0) or (AViewport >= AContent) then
  begin
    Exit(100);
  end;

  Result := EnsureRange(AViewport / AContent * 100, 0, 100);
end;

/// <summary>UIA 스크롤 증분을 픽셀 델타로 환산한다. Large=뷰포트 1페이지, Small=그 1/8.</summary>
function ScrollDeltaOf(const AAmount: TUIAScrollAmount; AViewport: Integer): Integer;
begin
  var LLarge := Max(1, AViewport);
  var LSmall := Max(1, AViewport div 8);

  case AAmount of
    saSmallDecrement:
      Result := -LSmall;
    saLargeDecrement:
      Result := -LLarge;
    saSmallIncrement:
      Result := LSmall;
    saLargeIncrement:
      Result := LLarge;
  else
    Result := 0;   // saNoAmount
  end;
end;

procedure TScrollControl.SetEmptyText(const AValue: string);
begin
  if FEmptyText <> AValue then
  begin
    FEmptyText := AValue;
    Invalidate;
  end;
end;

procedure TScrollControl.PaintEmptyText;
begin
  if (FEmptyText = '') or (D2D = nil) then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);
  D2D.DrawTextRect(ScrollViewportRect, FEmptyText, taCenter,
    Theme('text.secondary'), 1.0, MulDiv(6, CurrentPPI, 96), True);
end;

function TScrollControl.UIAScrollInfo: TUIAScrollInfo;
begin
  Result := Default(TUIAScrollInfo);

  var LView := ScrollViewportRect;

  Result.HorizontallyScrollable := ContentWidth > LView.Width;
  Result.VerticallyScrollable := ContentHeight > LView.Height;

  Result.HorizontalScrollPercent := ScrollPercentOf(ScrollLeft, ContentWidth, LView.Width);
  Result.VerticalScrollPercent := ScrollPercentOf(ScrollTop, ContentHeight, LView.Height);

  Result.HorizontalViewSize := ViewSizeOf(ContentWidth, LView.Width);
  Result.VerticalViewSize := ViewSizeOf(ContentHeight, LView.Height);
end;

procedure TScrollControl.UIAScroll(const AHorz, AVert: TUIAScrollAmount);
begin
  var LView := ScrollViewportRect;

  // SetScrollLeft/SetScrollTop 이 자체적으로 범위를 클램프한다.
  if AHorz <> saNoAmount then
  begin
    ScrollLeft := ScrollLeft + ScrollDeltaOf(AHorz, LView.Width);
  end;

  if AVert <> saNoAmount then
  begin
    ScrollTop := ScrollTop + ScrollDeltaOf(AVert, LView.Height);
  end;
end;

procedure TScrollControl.UIAScrollToPercent(const AHorzPercent, AVertPercent: Double);
begin
  var LView := ScrollViewportRect;

  // 음수(UIA_ScrollPatternNoScroll)는 해당 축 변경 없음.
  if AHorzPercent >= 0 then
  begin
    var LMax := Max(0, ContentWidth - LView.Width);
    ScrollLeft := Round(EnsureRange(AHorzPercent, 0, 100) / 100 * LMax);
  end;

  if AVertPercent >= 0 then
  begin
    var LMax := Max(0, ContentHeight - LView.Height);
    ScrollTop := Round(EnsureRange(AVertPercent, 0, 100) / 100 * LMax);
  end;
end;

procedure TScrollControl.UIAElementScrollIntoView(const AId: Integer);
begin
  // 베이스는 요소 개념이 없다 — 항목을 가진 파생(리스트·트리 등)이 오버라이드한다.
end;

constructor TScrollControl.Create(AOwner: TComponent);
begin
  inherited;


  FScroll := TScrollController.Create(Self);
  FScroll.OnScroll := ScrollNotify;
  FScroll.OnScrollInfo := ScrollInfoNotify;
  FBars := TScrollBars.Create(Self, FScroll);
  FBars.OnSync := SyncViewport;
  FBars.OnStripColor := StripColor;
  FScroll.MarkSender := Self;   // 이벤트 Sender 는 내부 컨트롤러가 아니라 이 컨트롤이어야 한다

  FAlternateRows := TAlternateRows.Create(Self);
  FAlternateRows.OnChange := AlternateRowsChanged;

  { 터치 끌기 스크롤은 기본으로 켠다 — 없던 동작이 생기는 것이라 기존 앱을 깨지 않는다. }
  FTouchScroll := True;
end;

procedure TScrollControl.WMGestureNotify(var AMsg: TMessage);
var
  LConfig: GESTURECONFIG;
begin
  inherited;

  if not FTouchScroll then
  begin
    Exit;
  end;

  { 주의: 이 메시지에 응답해 "무엇을 받겠다"고 알려야 팬이 온다 — 응답하지 않으면 윈도우가
    기본 구성(대개 팬 없음)을 쓰고, 손가락 끌기는 마우스 드래그로 변환돼 버린다.
    관성(GC_PAN_WITH_INERTIA)까지 켜면 손을 뗀 뒤 미끄러지는 것도 윈도우가 만들어 준다. }
  FillChar(LConfig, SizeOf(LConfig), 0);
  LConfig.dwID := GID_PAN;
  LConfig.dwWant := GC_PAN or GC_PAN_WITH_INERTIA or
    GC_PAN_WITH_SINGLE_FINGER_VERTICALLY or GC_PAN_WITH_SINGLE_FINGER_HORIZONTALLY;
  LConfig.dwBlock := GC_PAN_WITH_GUTTER;

  SetGestureConfig(Handle, 0, 1, @LConfig, SizeOf(GESTURECONFIG));

  AMsg.Result := 0;
end;

procedure TScrollControl.WMGesture(var AMsg: TMessage);
var
  LInfo: GESTUREINFO;
begin
  if not FTouchScroll then
  begin
    inherited;

    Exit;
  end;

  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.cbSize := SizeOf(GESTUREINFO);

  if not GetGestureInfo(HGESTUREINFO(AMsg.LParam), LInfo) then
  begin
    inherited;

    Exit;
  end;

  { 주의: 넘긴 제스처의 핸들은 기본 처리(DefWindowProc)가 닫는다 — 여기서 또 닫으면 두 번 닫는다.
    그래서 넘기는 판단은 아래 try/finally <b>밖</b>에서 한다. }
  if LInfo.dwID <> GID_PAN then
  begin
    { 우리가 처리하지 않는 제스처는 기본 처리로 넘긴다(확대·회전 등). }
    inherited;

    Exit;
  end;

  try

    if (LInfo.dwFlags and GF_BEGIN) <> 0 then
    begin
      FPanActive := True;
      FPanLastX := LInfo.ptsLocation.x;
      FPanLastY := LInfo.ptsLocation.y;
    end
    else
    if FPanActive then
    begin
      { 주의: 좌표는 <b>절대</b>값(스크린 기준)이다 — 이동량은 직전 값과의 차이로 낸다.
        손가락을 아래로 끌면 내용이 아래로 따라와야 하므로 스크롤 위치는 <b>반대</b>로 간다. }
      ScrollTop := ScrollTop - (LInfo.ptsLocation.y - FPanLastY);
      ScrollLeft := ScrollLeft - (LInfo.ptsLocation.x - FPanLastX);

      FPanLastX := LInfo.ptsLocation.x;
      FPanLastY := LInfo.ptsLocation.y;
    end;

    if (LInfo.dwFlags and GF_END) <> 0 then
    begin
      FPanActive := False;
    end;

    AMsg.Result := 0;
  finally
    CloseGestureInfoHandle(HGESTUREINFO(AMsg.LParam));
  end;
end;

destructor TScrollControl.Destroy;
begin
  FreeAndNil(FHintWnd);
  FBars.FController := nil;
  FreeAndNil(FScroll);
  inherited;

  { 띠는 inherited 에서 풀린다 }
  FreeAndNil(FBars);

  { inherited 소멸 중 Paint 경로가 FAlternateRows 를 만질 수 있으므로 이후에 해제한다
    (TBorderedControl 의 FBorder 와 같은 순서). }
  FreeAndNil(FAlternateRows);
end;

procedure TScrollControl.AlternateRowsChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TScrollControl.SetAlternateRows(const AValue: TAlternateRows);
begin
  FAlternateRows.Assign(AValue);
end;

{$REGION 'TAlternateRows'}
constructor TAlternateRows.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  FColor := clNone;
  FEnabled := False;
  FInterval := 1;
end;

procedure TAlternateRows.Changed;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TAlternateRows.Assign(ASource: TPersistent);
begin
  if ASource is TAlternateRows then
  begin
    var LSrc := TAlternateRows(ASource);
    FColor := LSrc.FColor;
    FEnabled := LSrc.FEnabled;
    FInterval := LSrc.FInterval;
    Changed;
    Exit;
  end;

  inherited Assign(ASource);
end;

function TAlternateRows.ColorFor(AIndex: Integer; ADefault, AFallback: TColor): TColor;
begin
  Result := ADefault;

  if (not FEnabled) or (AIndex < 0) then
  begin
    Exit;
  end;

  { Interval 은 세터가 1 이상으로 보정하지만, dfm 스트리밍이 필드를 직접 채울 수 있어
    여기서도 방어한다(0 이면 div 0). }
  var LStep := FInterval;
  if LStep < 1 then
  begin
    LStep := 1;
  end;

  if (AIndex div LStep) mod 2 = 1 then
  begin
    if FColor <> clNone then
    begin
      Result := FColor;
    end
    else
    begin
      Result := AFallback;
    end;
  end;
end;

procedure TAlternateRows.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed;
  end;
end;

procedure TAlternateRows.SetEnabled(const AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed;
  end;
end;

procedure TAlternateRows.SetInterval(const AValue: Integer);
begin
  var LNew := AValue;
  if LNew < 1 then
  begin
    LNew := 1;
  end;

  if FInterval <> LNew then
  begin
    FInterval := LNew;
    Changed;
  end;
end;
{$ENDREGION}

function TScrollControl.MaxScrollLeft: Integer;
begin
  SyncViewport;
  Result := FScroll.MaxOffsetX;
end;

function TScrollControl.MaxScrollTop: Integer;
begin
  SyncViewport;
  Result := FScroll.MaxOffsetY;
end;

procedure TScrollControl.ScrollToHome(AVertical: Boolean);
begin
  ScrollToPos(0, AVertical);
end;

procedure TScrollControl.ScrollToEnd(AVertical: Boolean);
begin
  SyncViewport;

  if AVertical then
  begin
    ScrollToPos(FScroll.MaxOffsetY, True);
  end
  else
  begin
    ScrollToPos(FScroll.MaxOffsetX, False);
  end;
end;

procedure TScrollControl.ScrollToPos(APos: Integer; AVertical: Boolean);
begin
  { 뷰포트를 먼저 맞춰야 클램프 기준(MaxOffset)이 현재 크기를 반영한다.
    범위를 벗어난 값은 컨트롤러가 알아서 자른다. }
  SyncViewport;

  if AVertical then
  begin
    FScroll.OffsetY := APos;
  end
  else
  begin
    FScroll.OffsetX := APos;
  end;
end;

procedure TScrollControl.ScrollIntoView(AFrom, ATo: Integer; AVertical: Boolean);
begin
  SyncViewport;

  if ATo < AFrom then
  begin
    var LSwap := AFrom;
    AFrom := ATo;
    ATo := LSwap;
  end;

  var LInfo := FScroll.ScrollInfo(AVertical);
  if LInfo.ViewSize <= 0 then
  begin
    Exit;
  end;

  { 이미 전부 보이면 그대로 둔다 — 불필요한 스크롤로 화면이 튀지 않게. }
  if (AFrom >= LInfo.Offset) and (ATo <= LInfo.Offset + LInfo.ViewSize) then
  begin
    Exit;
  end;

  { 위/왼쪽으로 벗어났으면 시작을 맞추고, 아래/오른쪽으로 벗어났으면 끝을 맞춘다.
    구간이 뷰포트보다 길면 시작을 맞추는 쪽이 쓸모 있다. }
  if (AFrom < LInfo.Offset) or (ATo - AFrom >= LInfo.ViewSize) then
  begin
    ScrollToPos(AFrom, AVertical);
  end
  else
  begin
    ScrollToPos(ATo - LInfo.ViewSize, AVertical);
  end;
end;

function TScrollControl.GetScrollMarks(AVertical: Boolean): TScrollMarks;
begin
  if AVertical then
  begin
    Result := FScroll.VMarks;
  end
  else
  begin
    Result := FScroll.HMarks;
  end;
end;

procedure TScrollControl.SetScrollMarks(AVertical: Boolean; const AValue: TScrollMarks);
begin
  if AVertical then
  begin
    FScroll.VMarks := AValue;
  end
  else
  begin
    FScroll.HMarks := AValue;
  end;

  Invalidate;
  InvalidateScrollStrips;
end;

function TScrollControl.GetOnMarkDraw: TScrollMarkDrawEvent;
begin
  Result := FScroll.OnMarkDraw;
end;

procedure TScrollControl.SetOnMarkDraw(AValue: TScrollMarkDrawEvent);
begin
  FScroll.OnMarkDraw := AValue;
  Invalidate;
  InvalidateScrollStrips;
end;

{ 컨트롤러의 스크롤 알림을 그대로 올려 보내고, 드래그 중이면 힌트를 갱신한다. }
procedure TScrollControl.ScrollInfoNotify(ASender: TObject; const AInfo: TScrollEventInfo);
begin
  if Assigned(FOnScrollInfo) then
  begin
    FOnScrollInfo(Self, AInfo);
  end;

  if AInfo.Cause = sccThumbDrag then
  begin
    UpdateScrollHint(AInfo);
  end;
end;

procedure TScrollControl.UpdateScrollHint(const AInfo: TScrollEventInfo);
begin
  if not Assigned(FOnScrollHint) then
  begin
    Exit;
  end;

  var LText := '';
  FOnScrollHint(Self, AInfo, LText);
  ShowScrollHint(LText, AInfo.Vertical);
end;

procedure TScrollControl.ShowScrollHint(const AText: string; AVertical: Boolean);
begin
  if (AText = '') or (not HandleAllocated) then
  begin
    HideScrollHint;
    Exit;
  end;

  if not Assigned(FHintWnd) then
  begin
    FHintWnd := THintWindow.Create(Self);
  end;

  SyncViewport;

  var LRect := FHintWnd.CalcHintRect(Screen.Width div 3, AText, nil);
  var LThumb := FScroll.ThumbRect(AVertical);

  { 세로바는 <b>왼쪽</b>에, 가로바는 <b>위쪽</b>에 붙인다 — 스크롤바 자체와 마우스 커서를
    가리지 않는 쪽이다. }
  var LAnchor: TPoint;
  if AVertical then
  begin
    LAnchor := Point(ScrollBarBoundsRect.Right - EffectiveScrollBarWidth - LRect.Width - MulDiv(HINT_GAP, CurrentPPI, 96),
      (LThumb.Top + LThumb.Bottom) div 2 - LRect.Height div 2);
  end
  else
  begin
    LAnchor := Point((LThumb.Left + LThumb.Right) div 2 - LRect.Width div 2,
      ScrollBarBoundsRect.Bottom - EffectiveScrollBarWidth - LRect.Height - MulDiv(HINT_GAP, CurrentPPI, 96));
  end;

  LAnchor := ClientToScreen(LAnchor);
  LRect.SetLocation(LAnchor);

  FHintWnd.ActivateHint(LRect, AText);
end;

procedure TScrollControl.HideScrollHint;
begin
  if Assigned(FHintWnd) then
  begin
    FHintWnd.ReleaseHandle;
  end;
end;

function TScrollControl.ScrollStripBgColor: TColor;
begin
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), Result);
end;

function TScrollControl.StripColor: TColor;
begin
  Result := ScrollStripBgColor;
end;

procedure TScrollControl.SetScrollBarWindowed(AValue: Boolean);
begin
  if FScrollBarWindowed = AValue then
  begin
    Exit;
  end;

  FScrollBarWindowed := AValue;
  FBars.TakesRoom := AValue;

  if not FScrollBarWindowed then
  begin
    FBars.Discard;
  end;

  UpdateScrollStrips;
  Invalidate;
end;

procedure TScrollControl.UpdateScrollStrips;
begin
  if FScrollBarWindowed and HandleAllocated then
  begin
    FBars.Place;
  end;
end;

procedure TScrollControl.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  // 파괴 중(FreeAndNil(FScroll) 이후 inherited 가 핸들 소멸 시 발행하는 최종 CM_MOUSEENTER/LEAVE)
  // FScroll 이 nil 일 수 있으므로 가드한다.
  if Assigned(FScroll) then
    FScroll.MouseEnter;
end;

procedure TScrollControl.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FScroll) then
    FScroll.MouseLeave;
end;

function TScrollControl.ContentRect: TRect;
begin
  Result := ClientRect;
end;

function TScrollControl.ArrowKeysMoveSelection: Boolean;
begin
  Result := False;
end;

function TScrollControl.ScrollRowHeight: Integer;
begin
  Result := FScrollStep;
end;

procedure TScrollControl.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { AddKeyEvent 로 등록한 사용자 핸들러가 먼저다(베이스 KeyDown). 거기서 소비되면
    Key 가 0 이 되어 아래 표준 처리로 내려오지 않는다. }
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if Key = 0 then
  begin
    Exit;
  end;

  SyncViewport;

  { 지정한 값이 있으면 그것을, 없으면 기본 보폭을 쓴다. }
  var LStepBase := SCROLL_KEY_STEP;
  if FScrollStep > 0 then
  begin
    LStepBase := FScrollStep;
  end;

  var LStepY := MulDiv(LStepBase, CurrentPPI, 96);

  { 주의: <c>suRow</c> 면 한 걸음이 한 행이다 — 행 높이를 모르는 컨트롤은 그대로 픽셀이다. }
  if (FScrollUnit = suRow) and (ScrollRowHeight > 0) then
  begin
    LStepY := ScrollRowHeight;
  end;
  var LPageY := ScrollViewportRect.Height;
  var LHandled := True;

  { 주의: <b>방향키가 선택을 옮기는 컨트롤에서는 손대지 않는다</b> — 여기서 먹으면
    파생 클래스의 선택 이동이 <b>한 번도 돌지 않는다</b>(위 <c>ArrowKeysMoveSelection</c>
    주석 참조). <c>PageUp</c>·<c>Home</c> 등은 그대로 둔다 — 그쪽도 파생이 다루면
    <c>Key</c> 를 0 으로 만들어 두 번 처리되지 않는다. }
  if ArrowKeysMoveSelection and
     (Key in [VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT,
              VK_PRIOR, VK_NEXT, VK_HOME, VK_END]) then
  begin
    Exit;
  end;

  case Key of
    VK_UP:
      begin
        ScrollTop := ScrollTop - LStepY;
      end;

    VK_DOWN:
      begin
        ScrollTop := ScrollTop + LStepY;
      end;

    VK_LEFT:
      begin
        ScrollLeft := ScrollLeft - LStepY;
      end;

    VK_RIGHT:
      begin
        ScrollLeft := ScrollLeft + LStepY;
      end;

    VK_PRIOR:
      begin
        ScrollTop := ScrollTop - LPageY;
      end;

    VK_NEXT:
      begin
        ScrollTop := ScrollTop + LPageY;
      end;

    VK_HOME:
      begin
        { Ctrl 조합만 처음/끝으로 — Home/End 단독은 파생(리스트·에디터)이 행 단위로
          쓰는 경우가 많아 가로채지 않는다. }
        if ssCtrl in Shift then
        begin
          ScrollTop := 0;
        end
        else
        begin
          LHandled := False;
        end;
      end;

    VK_END:
      begin
        if ssCtrl in Shift then
        begin
          ScrollTop := ContentHeight;
        end
        else
        begin
          LHandled := False;
        end;
      end;
  else
    begin
      LHandled := False;
    end;
  end;

  if LHandled then
  begin
    Key := 0;
  end;
end;

function TScrollControl.WantKeyDlgCode: Word;
begin
  { 화살표·PageUp/Down 을 폼의 포커스 네비게이션에 빼앗기지 않는다 — 그러지 않으면
    스크롤 컨트롤에서 위/아래 키가 다음 컨트롤로 포커스를 옮겨 버린다. }
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TScrollControl.DoEnter;
begin
  inherited;

  // 포커스를 얻으면 스크롤바를 표시한다(호버 없이도) — HasFocus setter 가 Invalidate 처리.
  FScroll.HasFocus := True;
end;

procedure TScrollControl.DoExit;
begin
  inherited;

  // 포커스를 잃으면 스크롤바영역 호버가 아닌 한 다시 숨긴다.
  FScroll.HasFocus := False;
end;

function TScrollControl.GetContentHeight: Integer;
begin
  Result := FScroll.ContentHeight;
end;

function TScrollControl.GetContentWidth: Integer;
begin
  Result := FScroll.ContentWidth;
end;

function TScrollControl.GetScrollBarAutoHide: Boolean;
begin
  Result := FScroll.AutoHide;
end;

function TScrollControl.GetScrollBarVisible: TScrollBarVisible;
begin
  Result := FScroll.ScrollBarVisible;
end;

function TScrollControl.GetScrollLeft: Integer;
begin
  Result := FScroll.OffsetX;
end;

function TScrollControl.GetScrollTop: Integer;
begin
  Result := FScroll.OffsetY;
end;

function TScrollControl.IsScrollBarHit(AX, AY: Integer): Boolean;
begin
  SyncViewport;
  Result := FScroll.IsScrollBarHit(AX, AY);
end;

function TScrollControl.CanDragFrom(X, Y: Integer): Boolean;
begin
  Result := not IsScrollBarHit(X, Y);
end;

function TScrollControl.IsScrollDragging: Boolean;
begin
  Result := FScroll.IsDragging;
end;

function TScrollControl.HasVScroll: Boolean;
begin
  Result := FScroll.HasV;
end;

function TScrollControl.HasHScroll: Boolean;
begin
  Result := FScroll.HasH;
end;

function TScrollControl.EffectiveScrollBarWidth: Integer;
begin
  if HandleAllocated then
  begin
    FScroll.PPI := CurrentPPI;
  end;

  Result := FScroll.EffectiveScrollBarWidth;
end;

procedure TScrollControl.InvalidateScrollStrips;
begin
  { 스트립 모드에서는 스크롤바가 호스트가 아니라 스트립 표면에 있으므로 별도로 무효화한다. }
  FBars.Invalidate;
end;

procedure TScrollControl.ScrollNotify(Sender: TObject);
begin
  { 주의: <b>스크롤됐으면 <u>다시 그린다</u>.</b> 이 줄이 없으면 오프셋은 바뀌는데
    화면이 그대로여서 <b>휠이 안 먹는 것처럼</b> 보인다.
    주의: <c>Scrolled</c> 는 <b>서브클래스의 추가 훅</b>이지 다시 그리는 자리가 아니다 —
      기본이 no-op 이라 그것을 재정의하지 않은 컨트롤(<c>THtmlViewer</c> 등)은
      거기에 기대면 <b>영영 다시 그려지지 않는다</b>.
    주의: 두 번 불러도 <c>Invalidate</c> 는 무효 영역을 표시할 뿐이라 <c>WM_PAINT</c> 는
      한 번만 온다 — 이미 <c>Scrolled</c> 에서 그리던 컨트롤에도 부담이 없다. }
  Invalidate;

  Scrolled;

  InvalidateScrollStrips;
end;

procedure TScrollControl.Scrolled;
begin
  { 서브클래스에서 오버라이드 — 기본 no-op }
end;

procedure TScrollControl.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  SyncViewport;
  FScroll.MouseDown(AButton, AShift, AX, AY);
end;

procedure TScrollControl.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  SyncViewport;
  FScroll.MouseMove(AShift, AX, AY);
end;

procedure TScrollControl.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  FScroll.MouseUp(AButton, AShift, AX, AY);

  { 화살표를 누르는 동안 캡처가 호스트에 걸려 있으므로, 스트립 대신 여기로 오는
    MouseUp 에서도 눌림 강조를 지워 준다. }
  InvalidateScrollStrips;

  { 드래그가 끝나면 스크롤 힌트를 거둔다. }
  HideScrollHint;
end;

procedure TScrollControl.PaintScrollBars;
begin
  if not BeginD2DPaint then
  begin
    Exit;
  end;

  PaintScrollBars(D2D);
  D2D.EndDraw;
end;

procedure TScrollControl.PaintScrollBars(AD2D: TD2DCanvas);
begin
  SyncViewport;

  { 스트립 윈도우가 그리는 모드에서는 호스트 표면에 겹쳐 그리지 않는다. 어차피 자식에게
    가려질 그림이고, 스트립과 이중으로 그리면 알파가 두 번 먹어 색이 진해진다. }
  if FScrollBarWindowed then
  begin
    UpdateScrollStrips;
    Exit;
  end;

  FScroll.Paint(AD2D);
end;

procedure TScrollControl.SetContentSize(AWidth, AHeight: Integer);
begin
  SyncViewport;
  FScroll.SetContentSize(AWidth, AHeight);
end;

procedure TScrollControl.SetScrollBarAutoHide(AValue: Boolean);
begin
  FScroll.AutoHide := AValue;
  Invalidate;
end;

procedure TScrollControl.SetScrollBarVisible(AValue: TScrollBarVisible);
begin
  FScroll.ScrollBarVisible := AValue;
end;

procedure TScrollControl.SetScrollLeft(AValue: Integer);
begin
  FScroll.OffsetX := AValue;
end;

procedure TScrollControl.RevealChild(AChild: TControl);
begin
  RevealInside(AChild);
end;

function TScrollControl.PressedByMouse(ATarget: Vcl.Base.Controls.TControl): Boolean;
begin
  Result := FBars.PressedByMouse(ATarget);
end;

procedure TScrollControl.RevealInside(ATarget: Vcl.Base.Controls.TControl);
begin
  { 창이 있어야 보이는 곳의 크기를 안다(SyncViewport) }
  HandleNeeded;
  FBars.Reveal(ATarget, True);
end;

procedure TScrollControl.SetScrollTop(AValue: Integer);
begin
  FScroll.OffsetY := AValue;
end;

function TScrollControl.ScrollViewportRect: TRect;
begin
  Result := ClientRect;
end;

function TScrollControl.ScrollBarBoundsRect: TRect;
begin
  // 기본: 뷰포트와 동일(바가 뷰포트 가장자리에 그려짐). 메모처럼 텍스트 패딩과
  // 분리해 가장자리에 붙이려는 컨트롤이 오버라이드한다.
  Result := ScrollViewportRect;
end;

procedure TScrollControl.SyncViewport;
begin
  { 핸들 없으면 ScrollViewportRect(ClientRect) 접근이 핸들을 강제 생성 → 부모 미설정 시
    "no parent window". 뷰포트는 Paint 에서 재동기되므로 핸들 있을 때만 동기화한다. }
  if HandleAllocated then
  begin
    { PPI 를 현재 DPI 로 갱신 — DPI 변경 시 ChangeScale 이 재렌더를 유발하고 Paint 가
      SyncViewport 를 호출하므로 별도 WM_DPICHANGED 처리 없이도 자동 갱신된다. }
    FScroll.PPI := CurrentPPI;
    FScroll.SetViewport(ScrollViewportRect);
    FScroll.SetBarBounds(ScrollBarBoundsRect);   // 바 영역(가장자리)을 별도 지정
  end;
end;

function TScrollControl.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  { 델파이 순서: 이벤트(OnMouseWheel, 이어서 OnMouseWheelDown·Up)가 먼저다 — 처리했다고 하면 굴리지 않는다.
    주의: 굴린 뒤에 물으면 처리기가 Handled 로 막을 수 없고, 굴릴 수 있는 동안에는 이벤트가 아예 오지 않는다. }
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if not Result then
  begin
    SyncViewport;
    Result := FScroll.MouseWheel(AShift, AWheelDelta);
  end;
end;
{$ENDREGION}


end.
