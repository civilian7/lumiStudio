/// <summary>
///   범용 페이지 컨트롤. 탭 스트립과 확장 가능한 도구모음을 제공합니다.
/// </summary>
unit Vcl.PageControl;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  Vcl.ActnList,
  Winapi.Messages,
  Winapi.Windows,

  System.SysUtils,
  System.Math,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  System.UITypes,

  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Graphics,

  Vcl.Controls,
  Vcl.PropertyTypes,
  Vcl.TabMessages,      { TCM_HITTEST }
  Vcl.TabStyleRenderer,
  Vcl.Bar,
  Vcl.Bar.Popup,
  Vcl.Direct2D,
  Vcl.GhostWindow,
  Vcl.ImgList,
  Vcl.Panel,
  Vcl.ScrollController,
  Vcl.TabControl,
  Vcl.TabDocument,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

const
  { 열거형 멤버 재노출 — 이 유닛을 쓰던 코드가 Vcl.TabStyleRenderer 를 uses 하지 않아도 되게 한다. }
  tsFlat      = Vcl.TabStyleRenderer.tsFlat;
  tsUnderline = Vcl.TabStyleRenderer.tsUnderline;
  tsRounded   = Vcl.TabStyleRenderer.tsRounded;
  tsCard      = Vcl.TabStyleRenderer.tsCard;
  tsPill      = Vcl.TabStyleRenderer.tsPill;
  tsButton    = Vcl.TabStyleRenderer.tsButton;
  tsNone      = Vcl.TabStyleRenderer.tsNone;
  tsTrapezoid = Vcl.TabStyleRenderer.tsTrapezoid;
  tsLine      = Vcl.TabStyleRenderer.tsLine;
  tsCompact   = Vcl.TabStyleRenderer.tsCompact;
  tsDock      = Vcl.TabStyleRenderer.tsDock;

  tpTop       = Vcl.TabStyleRenderer.tpTop;
  tpBottom    = Vcl.TabStyleRenderer.tpBottom;
  tpLeft      = Vcl.TabStyleRenderer.tpLeft;
  tpRight     = Vcl.TabStyleRenderer.tpRight;

type
  TPageControl = class;

  /// <summary>
  ///   페이지 컨트롤 옵션
  /// </summary>
  TPageControlOption = (
    pcoAllowTabDrag,   /// 탭 드래그 앤 드롭 재배치 허용
    pcoAllowTabDetach  /// 탭을 바 밖으로 드래그해 별도 창으로 분리(tear-off) 허용
  );

  /// <summary>
  ///   페이지 컨트롤 옵션 집합
  /// </summary>
  TPageControlOptions = set of TPageControlOption;

  /// <summary>탭 바를 어느 변에 둘지.</summary>
  { 주의: 정의는 Vcl.TabStyleRenderer 에 있다 — TTabControl 도 같은 값을 받는다. 여기서는 재노출만 한다
    (멤버는 위 const 블록). }
  TTabPosition = Vcl.TabStyleRenderer.TTabPosition;

  /// <summary>탭을 바의 어느 쪽부터 채울지.</summary>
  TTabAlignment = (
    /// <summary>왼쪽부터(기본).</summary>
    taTabLeft,
    /// <summary>오른쪽 끝에 붙여서.</summary>
    taTabRight
  );

  /// <summary>
  ///   탭 스크롤 화살표 버튼의 표시 방식(흐리게 둘지, 감출지).
  /// </summary>
  TTabScrollButtonMode = (
    /// <summary>항상 자리를 차지하고, 스크롤 불가 방향은 흐리게(기존 동작).</summary>
    tsbAlways,
    /// <summary>스크롤할 수 있는 방향의 버튼만 그린다(불가 방향은 그리지 않음).</summary>
    tsbAuto,
    /// <summary>스크롤 버튼을 아예 그리지 않는다.</summary>
    tsbNever
  );

  /// <summary>탭 아이콘을 캡션의 어느 쪽에 그릴지.</summary>
  TTabIconPos = (
    tipLeft,
    tipRight
  );

  /// <summary>탭의 닫기(x) 버튼을 언제 보일지.</summary>
  TTabCloseStyle = (
    tcsNone,           /// 닫기 버튼 없음
    tcsAll,            /// 항상(모든 탭에 표시)
    tcsActive,         /// 액티브 탭에만 표시
    tcsActiveOrHover,  /// 활성 탭 또는 마우스 호버 탭에 표시
    /// <summary>마우스가 올라간 탭에만 표시(활성 탭이라도 호버 전에는 감춘다).</summary>
    /// <remarks>
    ///   주의: <b>맨 끝에 둔다</b> — 가운데 끼우면 기존 서수가 밀려, 저장된 설정·<c>.dfm</c> 의
    ///   정수 값이 <b>다른 스타일로 조용히 읽힌다</b>.
    /// </remarks>
    tcsHover
  );

  /// <summary>
  ///   탭 렌더링 스타일
  /// </summary>
  { 주의: 탭 모양의 정의는 Vcl.TabStyleRenderer 가 단일 출처다 — TTabSet·TTabControl 도 같은
    열거형을 쓰도록 공통화했다(리뷰 225). 여기서는 기존 코드 호환을 위해 재노출만 한다. }
  TTabStyle = Vcl.TabStyleRenderer.TTabStyle;

  /// <summary>
  ///   탭 관련 옵션을 묶어서 관리합니다.
  /// </summary>
  TTabOptions = class(TProperty)
  private
    FAlignment: TTabAlignment;
    FBarHeight: Integer;
    FBaseLine: Boolean;
    FCloseSize: Integer;
    FCloseStyle: TTabCloseStyle;
    FCornerRadius: Integer;
    FIconPos: TTabIconPos;
    FIconSize: Integer;
    FInset: Integer;
    FMarginStart: Integer;
    FModifiedColor: TColor;
    FMaxWidth: Integer;
    FMinWidth: Integer;
    FOwner: TPageControl;
    FPadding: Integer;
    FPosition: TTabPosition;
    FShoulderWidth: Integer;
    FShowContextMenu: Boolean;
    FShowPreview: Boolean;
    FStyle: TTabStyle;

    procedure SetBarHeight(AValue: Integer);
    procedure SetModifiedColor(AValue: TColor);
    procedure SetBaseLine(AValue: Boolean);
    procedure SetCloseSize(AValue: Integer);
    procedure SetCornerRadius(AValue: Integer);
    procedure SetIconPos(AValue: TTabIconPos);
    procedure SetIconSize(AValue: Integer);
    procedure SetInset(AValue: Integer);
    procedure SetMarginStart(AValue: Integer);
    procedure SetMaxWidth(AValue: Integer);
    procedure SetMinWidth(AValue: Integer);
    procedure SetPadding(AValue: Integer);
    procedure SetPosition(AValue: TTabPosition);
    procedure SetShoulderWidth(AValue: Integer);
    procedure SetStyle(AValue: TTabStyle);
  public
    constructor Create(AOwner: TPageControl); reintroduce;

  published
    { 주의: 하위 객체의 프로퍼티도 published 여야 <b>중첩 스트리밍</b>(TabOptions.Style = ...)이 된다.
      부모에서 TabOptions 만 published 로 올리고 여기를 public 으로 두면
      "Property Style does not exist" 로 폼 로드가 실패한다 — 실제로 그렇게 한 번 실패했다. }
    /// <summary>탭을 바의 어느 쪽부터 채울지(기본 왼쪽).</summary>
    property Alignment: TTabAlignment read FAlignment write FAlignment default taTabLeft;
    /// <summary>탭 바 높이(px). 최소 20.</summary>
    property BarHeight: Integer read FBarHeight write SetBarHeight default 30;
    /// <summary>탭 인접 가로선(baseline)을 그릴지. 기본 True.
    ///   크롬 탭 계열(tsRounded/tsCompact/tsTrapezoid)에서 탭 바와 콘텐츠 사이에 가로선을 긋되
    ///   <b>활성 탭 구간은 끊어</b> 활성 탭이 콘텐츠와 이어지게 한다.
    ///   <para>tsLine 은 이 선이 스타일의 본질이라 옵션과 무관하게 항상 그린다.
    ///   FShowBorder 가 켜져 있으면 그쪽 콘텐츠 테두리가 이미 baseline 을 포함하므로 중복 없이
    ///   건너뛴다.</para></summary>
    property BaseLine: Boolean read FBaseLine write SetBaseLine default True;
    /// <summary>닫기 버튼(x) 글리프 크기(px). 기본 16.</summary>
    property CloseSize: Integer read FCloseSize write SetCloseSize default 16;
    /// <summary>탭의 닫기(x) 버튼을 언제 보일지.</summary>
    property CloseStyle: TTabCloseStyle read FCloseStyle write FCloseStyle default tcsNone;
    /// <summary>[tsRounded/tsLine/tsCompact] 크롬 탭의 모서리 반경(px, tpBottom 이면 하단 모서리).
    ///   기본 7. 클수록 둥글다(작게 쓰는 tsCompact 탭에는 3~4 권장).</summary>
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 7;
    /// <summary>탭 아이콘을 캡션의 <b>왼쪽</b>에 둘지 <b>오른쪽</b>에 둘지(기본 왼쪽).</summary>
    /// <remarks>
    ///   주의: <b>아이콘은 캡션을 밀어내지 않는다.</b> 캡션은 언제나 탭 한가운데 서고 아이콘은
    ///   그 위에 <b>겹쳐 그린다</b> — 아이콘+캡션을 한 덩이로 가운데 놓으면 산술적으로는
    ///   맞는데 눈에는 <b>캡션이 반대쪽으로 치우쳐</b> 보인다. 탭에서 읽는 것은 캡션이고
    ///   아이콘은 곁들인 표지라, 사람은 캡션을 기준으로 가운데를 잡기 때문이다.
    ///   주의: <b>자리는 양쪽에 비운다</b>(<see cref="TPageControl.GetTabWidth"/>) — 아이콘이
    ///     한쪽에만 있어도 반대쪽에 같은 폭을 비워야 가운데 선 캡션이 아이콘을 침범하지 않는다.
    /// </remarks>
    property IconPos: TTabIconPos read FIconPos write SetIconPos default tipLeft;
    /// <summary>탭 아이콘 크기(px). 기본 16.</summary>
    property IconSize: Integer read FIconSize write SetIconSize default 16;
    /// <summary>[tsRounded/tsLine] 탭 본체 좌우 인셋(px). 기본 0 — 본체가 칸 끝까지 닿고 어깨 곡선이 이웃에 얹혀
    ///   탭이 겹쳐 보인다(크롬 인터록). 키우면 탭 사이에 바탕이 드러나 낱장으로 떨어진다.</summary>
    property Inset: Integer read FInset write SetInset default 0;
    /// <summary>
    ///   첫 탭이 시작하는 쪽의 여백(96DPI 논리 px, 기본 8). <see cref="Alignment"/> 방향을 따릅니다.
    /// </summary>
    property MarginStart: Integer read FMarginStart write SetMarginStart default 8;
    /// <summary>
    ///   변경 표시 점의 색. <c>clNone</c>(기본)이면 <b>캡션 색을 따라갑니다</b>.
    /// </summary>
    /// <remarks>
    ///   주의: 기본이 캡션 색인 데는 이유가 있다 — 활성·비활성·호버에서 캡션이 흐려질 때
    ///   점도 <b>함께</b> 흐려져야 한 덩어리로 읽힌다. 색을 박으면 비활성 탭에서 점만
    ///   또렷해져 그 탭이 선택된 것처럼 보인다.
    ///   <para>그래도 「저장 안 됨」을 눈에 띄게 하려는 것이 목적이라면 주황·붉은 계열을
    ///   지정한다. 그때는 <b>일부러</b> 튀게 하는 것이므로 위 우려가 곧 의도가 된다.</para>
    /// </remarks>
    property ModifiedColor: TColor read FModifiedColor write SetModifiedColor default clNone;

    /// <summary>탭 하나의 최대 너비(96DPI 논리 px). 0(기본)이면 제한 없음.</summary>
    property MaxWidth: Integer read FMaxWidth write SetMaxWidth default 0;
    /// <summary>탭 하나의 최소 너비(96DPI 논리 px, 기본 60).</summary>
    property MinWidth: Integer read FMinWidth write SetMinWidth default 0;
    /// <summary>탭 라벨 좌우 여백(96DPI 논리 px, 기본 24).</summary>
    property Padding: Integer read FPadding write SetPadding default 14;
    /// <summary>탭 바를 어느 변에 둘지(기본 위). 왼쪽·오른쪽은 탭 줄을 돌려 세로 띠로 둔다.</summary>
    property Position: TTabPosition read FPosition write SetPosition default tpTop;
    /// <summary>[tsRounded/tsLine] 어깨 곡선 폭(px). [tsTrapezoid] 대각선 베벨 폭(px). 기본 9. 클수록
    ///   모서리가 더 벌어진다.</summary>
    property ShoulderWidth: Integer read FShoulderWidth write SetShoulderWidth default 9;
    /// <summary>탭 영역 우클릭 시 컨텍스트 메뉴(고정·닫기·다른 탭 닫기·오른쪽 탭 닫기·모두 닫기)를
    ///   띄울지. 기본 True. False 면 우클릭에 반응하지 않습니다(같은 기능을 앱 메인메뉴로만 제공하고 싶을 때).</summary>
    property ShowContextMenu: Boolean read FShowContextMenu write FShowContextMenu default True;
    /// <summary>
    ///   탭에 마우스를 올리면 미리보기 창(제목+썸네일+푸터)을 표시할지. 기본 False.
    ///   내용은 <see cref="TPageControl.OnTabPreview"/> 이벤트에서 채웁니다.
    /// </summary>
    property ShowPreview: Boolean read FShowPreview write FShowPreview default False;
    /// <summary>탭 렌더링 스타일(선·둥근 크롬 탭·사다리꼴 등).</summary>
    property Style: TTabStyle read FStyle write SetStyle default tsLine;
  end;

  /// <summary>
  ///   페이지 탭 시트. 기본 컨테이너로, 서브클래스에서 확장합니다.
  ///   ITabDocument 를 기본 구현 — 파생 클래스에서 virtual 메서드 오버라이드로 확장.
  /// </summary>
  TPageTabSheet = class(TCustomControl, ITabDocument)
  private
    FCachedWidth: Integer;
    FColorTag: TColor;
    FTabColor: TColor;
    FGroupKey: string;
    FHint: string;
    FIconName: string;
    FImageIndex: Integer;
    FLastOffsetX: Integer;
    FLastOffsetY: Integer;
    FPageControl: TPageControl;
    FPinned: Boolean;
    FScroll: TScrollController;

    FOnModifiedChanged: TNotifyEvent;
    FOnShow: TNotifyEvent;
    FTabVisible: Boolean;

    procedure SetColorTag(AValue: TColor);
    procedure SetTabColor(AValue: TColor);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetModified(AValue: Boolean);
    procedure SetPinned(AValue: Boolean);
    procedure SetTabVisible(AValue: Boolean);
  private
    FHighlighted: Boolean;
    procedure SetHighlighted(AValue: Boolean);
    procedure SetPageControl(AValue: TPageControl);
    function  GetPageIndex: Integer;
    procedure SetPageIndex(AValue: Integer);
  protected
    FFilePath: string;
    FModified: Boolean;
    procedure ColorApplied; override;
    procedure CaptionChanged; override;

    procedure AdjustClientRect(var ARect: TRect); override;
    /// <summary>주의: 자식이 둥근 모서리 바깥을 메울 때 묻는 색입니다. <c>Paint</c> 와 같은
    ///   규칙(스타일 <c>Bg</c> → <c>Color</c>)을 돌려줍니다.</summary>
    /// <remarks>주의: 기본 구현(<c>Color</c>)은 스타일이 <c>Bg</c> 를 지정하지 <b>않을 때만</b>
    ///   맞다. 지정하면 시트는 그 색을 칠하는데 자식은 <c>Color</c> 를 듣고 모서리를 메워
    ///   <b>라운드가 각져 보인다</b> — 값은 같으므로 실측으로 잡히지 않는다
    ///   (<see cref="TGroupBox"/> 와 같은 함정).</remarks>
    function  PaintedBgColor: TColor; override;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CMMouseWheel(var AMsg: TCMMouseWheel); message CM_MOUSEWHEEL;
    procedure DoScrollChanged(Sender: TObject);
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    function  ChosenColor(out AColor: TColor): Boolean; override;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure ThemeChanged; override;
    procedure UpdateScrollRange;
    procedure WMSize(var AMsg: TWMSize); message WM_SIZE;

    { ITabDocument 기본 구현 — 파생 클래스에서 필요한 것만 오버라이드.
      reference counting 은 TComponent 가 처리 (상속된 _AddRef/_Release/QueryInterface 사용). }
    function GetFilePath: string; virtual;
    function GetModified: Boolean; virtual;
    function GetTitle: string; virtual;
    /// <summary>
    ///   탭 고유 ID — 기본 빈 문자열. ID 필요한 파생(노트북/쿼리)이 override.
    ///   워크스페이스 핸드오프 추적용 GUID 등 안정 식별자.
    /// </summary>
    function GetTabId: string; virtual;
    procedure Save; virtual;
    procedure SaveAs(const APath: string); virtual;
    procedure Reload; virtual;
    function CanClose: Boolean; virtual;
    /// <summary>고정한 탭에 압정을 그리고 풀 수 있게 할지. 늘 고정인 탭(워크스페이스의 홈)은 False 를 돌려준다.</summary>
    function ShowsPin: Boolean; virtual;

    { ── 통합 Save 프로토콜 ── 파생 클래스 책임:
      - 동기 저장 가능 (텍스트/JSON/바이너리 즉시 쓰기) → SaveToPath 안에서 Modified := False
      - 비동기 저장 (WebView2 → JS round-trip) → ExecuteScript 로 트리거만, JS 응답 시 Modified := False
      기본 구현은 no-op — 파생이 명시 override 시에만 SaveAll/cmd.save_all 대상이 됨. }
    /// <summary>
    ///   지정 경로에 저장 (또는 FilePath 가 비어있으면 SaveAs 흐름 — 호출자 책임).
    ///   파생이 override 하지 않으면 IsSavable = False 유지.
    /// </summary>
    procedure SaveToPath(const APath: string); virtual;
    /// <summary>
    ///   이 탭이 SaveToPath 를 구현했는지. SaveAll 등에서 활용.
    /// </summary>
    function IsSavable: Boolean; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   UTF-8 텍스트 파일 쓰기 + FilePath 설정 + Modified := False.
    ///   파생 클래스가 매번 잊고 누락하던 보일러플레이트 통합. Caption 갱신은 호출자 책임.
    /// </summary>
    procedure WriteTextFile(const APath, AText: string);
    /// <summary>
    ///   UTF-8 텍스트 파일 읽기 + FilePath 설정 + Modified := False.
    ///   파일 미존재 시 빈 문자열 반환 (탭은 그대로 유지 — save-on-save 패턴).
    /// </summary>
    function ReadTextFile(const APath: string): string;

    /// <summary>페이지를 꽉 채운(alClient) 컨트롤이 알려 주는 바탕색. 없으면 clNone.</summary>
    function FilledColor: TColor;
  published
    { 주의: 이 클래스에는 published 섹션이 <b>아예 없었다</b> — 그래서 .dfm 이 Caption 조차
      흘려보내지 못했고, 폼에 얹은 탭의 제목이 통째로 비었다.
      런타임 상태(FilePath·Modified·PageControl)는 아래 public 에 남긴다 —
      폼 파일에 적을 값이 아니다. }
    /// <summary>
    ///   탭 제목
    /// </summary>
    property Caption;
    /// <summary>
    ///   색상 태그 (탭 좌측 바 표시용, clNone이면 미표시)
    /// </summary>
    property ColorTag: TColor read FColorTag write SetColorTag;
    /// <summary>
    ///   이 탭이 선택됐을 때의 탭 색. clNone(기본)이면 페이지를 꽉 채운 컨트롤이 알려 주는 색
    ///   (<c>SurfaceColor</c>), 그것도 없으면 스타일·페이지 배경이다.
    /// </summary>
    /// <remarks>본문 색을 알려 주지 못하는 컨트롤(웹뷰)이 채운 페이지에서 탭을 본문 색에 맞출 때 쓴다.</remarks>
    property TabColor: TColor read FTabColor write SetTabColor default clNone;

    /// <summary>
    ///   탭 아이콘 (SVG 레지스트리 이름). 빈 문자열이면 아이콘 없음.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>TPageControl.Images 의 아이콘 인덱스. -1(기본)이면 IconName 을 쓴다.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;


    /// <summary>
    ///   탭 고정 여부. 고정 탭은 닫기 불가, 왼쪽 정렬.
    /// </summary>
    /// <remarks>
    ///   주의: 이 프로퍼티는 <see cref="TPageControl.PinTab"/> 을 경유한다 — 값만 바꾸면
    ///   <b>왼쪽 정렬도, 닫기 금지 갱신도, 구분선도</b> 따라오지 않는다.
    /// </remarks>
    property Pinned: Boolean read FPinned write SetPinned;
    /// <summary>
    ///   그룹 키. 탭 필터링 등에 사용하는 내부 식별 문자열.
    /// </summary>
    property GroupKey: string read FGroupKey write FGroupKey;
    /// <summary>
    ///   탭 툴팁
    /// </summary>
    property TabHint: string read FHint write FHint;
    /// <summary>
    ///   탭 막대에 이 페이지의 탭을 보일지. <c>False</c> 면 탭만 사라지고 페이지는 남습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 표준 <c>TTabSheet.TabVisible</c> 과 같은 자리다 — 조건에 따라 탭을 감췄다 되살리는
    ///   설정 대화상자가 이것에 기댄다.
    ///   <para>감춘 탭은 <b>폭이 0</b>이 되어 자리도 차지하지 않고 클릭도 받지 않는다.
    ///   지금 열려 있는 탭을 감추면 보이는 탭 중 가장 가까운 것으로 옮겨 간다 —
    ///   아무것도 안 보이는 상태로 남지 않는다.</para>
    /// </remarks>
    property TabVisible: Boolean read FTabVisible write SetTabVisible default True;
    /// <summary>탭을 강조색으로 칠해 눈에 띄게 한다(델파이). 열려 있는지와는 관계없다. 기본 False.</summary>
    property Highlighted: Boolean read FHighlighted write SetHighlighted default False;
    /// <summary>이 페이지가 활성 탭이 되어 보이게 될 때 발생합니다.</summary>
    /// <remarks>
    ///   주의: 표준 <c>TTabSheet.OnShow</c> 와 같은 자리다 — 페이지를 처음 열 때 데이터를
    ///   채우는 흔한 패턴이 이것에 걸린다.
    /// </remarks>
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    /// <summary>
    ///   Modified 값이 변경될 때 발생. cmd.save / cmd.save_all 활성/비활성 갱신용.
    ///   옵저버 단일 채널 — 다중 구독 필요 시 PageControl 의 OnTabModifiedChanged 활용.
    /// </summary>
    property OnModifiedChanged: TNotifyEvent read FOnModifiedChanged write FOnModifiedChanged;

    /// <summary>
    ///   페이지 안 자식 컨트롤에 적용할 4방향 여백.
    ///   주의: VCL 의 <c>TWinControl.Padding</c> 을 published 로 노출한 것이다 —
    ///   <see cref="AdjustClientRect"/> override 가 <c>inherited</c> 를 호출하므로 그대로 동작한다.
    /// </summary>
    property Padding;
  public
    /// <summary>
    ///   연결된 파일 경로. 빈 문자열이면 미저장 탭.
    ///   파생 클래스에서 기존 FFilePath 를 쓰던 곳은 이 필드를 재사용해도 됨.
    /// </summary>
    property FilePath: string read FFilePath write FFilePath;
    /// <summary>
    ///   수정 여부 (탭 제목에 표시)
    /// </summary>
    property Modified: Boolean read FModified write SetModified;
    /// <summary>
    ///   소속 페이지 컨트롤. 대입하면 그 컨트롤의 마지막 페이지가 됩니다 — 첫 페이지면 열리고, 아니면 열린 페이지는
    ///   그대로입니다. <c>nil</c> 이면 떼어 냅니다(해제하지 않습니다).
    /// </summary>
    property PageControl: TPageControl read FPageControl write SetPageControl;
    /// <summary>
    ///   페이지 컨트롤 안의 차례(0부터, 감춘 탭도 셉니다). 소속이 없으면 -1. 대입하면 자리를 옮기고 열린 페이지는 그대로입니다.
    /// </summary>
    /// <remarks>
    ///   범위를 벗어난 값은 델파이처럼 <c>EListError</c>. 고정한 탭(<see cref="Pinned"/>)은 늘 왼쪽이라 그 경계는 넘지 않습니다.
    /// </remarks>
    property PageIndex: Integer read GetPageIndex write SetPageIndex;

  public
    function AutomationKind: TAutomationKind; override;
  end;

  /// <summary>
  ///   도구모음 아이템 종류
  /// </summary>
  TToolbarItemKind = (tikButton, tikSplitButton, tikSeparator, tikText);

  /// <summary>
  ///   도구모음 히트 영역
  /// </summary>
  TToolbarHitZone = (thzNone, thzMain, thzDropdown);

  TToolbarItems = class;

  /// <summary>
  ///   도구모음 아이템. 버튼 또는 스플릿 버튼으로 동작합니다.
  /// </summary>
  TToolbarItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    FCaption: string;
    FColor: TColor;
    FDropdownMenu: TPopupMenu;
    FEnabled: Boolean;
    FHint: string;
    FIconText: string;
    FKind: TToolbarItemKind;
    FMinWidth: Integer;
    FVisible: Boolean;

    FOnClick: TNotifyEvent;
    procedure SetColor(AValue: TColor);
    procedure SetMinWidth(AValue: Integer);
    procedure SetCaption(const AValue: string);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconText(const AValue: string);
    procedure SetKind(AValue: TToolbarItemKind);
    procedure SetVisible(AValue: Boolean);
    procedure SetDropdownMenu(AValue: TPopupMenu);
    function  GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  protected
    function  GetDisplayName: string; override;
  public
    destructor Destroy; override;
    /// <summary>클릭을 보낸다 — 처리기가 따로 있으면 그것, 아니면 연결된 액션을 실행한다.</summary>
    procedure InvokeClick;
    constructor Create(ACollection: TCollection); override;

    /// <summary>클릭 콜백(액션·<c>OnClick</c>)을 발생시킵니다.</summary>
    procedure DoClick;
  published
    /// <summary>연결할 액션. 캡션·활성·표시·힌트·아이콘·체크가 액션을 따라가고, 누르면 실행된다.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>
    ///   tikText 아이템의 표시 텍스트.
    /// </summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   tikText 아이템의 글자 색. clNone이면 기본 Text 색상.
    /// </summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>
    ///   <c>tikDropdown</c> 아이템을 눌렀을 때 펼칠 메뉴. 지정하지 않으면 화살표만 그려집니다.
    /// </summary>
    property DropdownMenu: TPopupMenu read FDropdownMenu write SetDropdownMenu;
    /// <summary>False 면 회색으로 그려지고 눌리지 않습니다.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   툴팁. 아이콘만 있는 아이템에는 <b>반드시</b> 채우십시오 — 없으면 스크린리더가
    ///   "버튼"이라고만 읽습니다.
    /// </summary>
    property Hint: string read FHint write FHint;
    /// <summary>아이템 아이콘의 SVG 레지스트리 이름.</summary>
    property IconText: string read FIconText write SetIconText;
    /// <summary>아이템 종류(버튼·텍스트·구분자·드롭다운). 기본 <c>tikButton</c>.</summary>
    property Kind: TToolbarItemKind read FKind write SetKind default tikButton;
    /// <summary>
    ///   tikText 아이템의 최소 너비.
    /// </summary>
    property MinWidth: Integer read FMinWidth write SetMinWidth default 0;
    /// <summary>False 면 그리지 않고 자리도 차지하지 않습니다.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;

    /// <summary>아이템을 눌렀을 때 발생합니다. 디자이너에서 붙일 수 있습니다.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>탭 도구모음 아이템 컬렉션. 폼 디자이너에서 편집할 수 있습니다.</summary>
  TToolbarItems = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TToolbarItem;
    procedure SetItem(AIndex: Integer; AValue: TToolbarItem);
  protected
    { 주의: 항목이 부르는 <c>Changed</c> 를 <b>다시 그리기로 잇는다</b> — 이 재정의가 없으면
      항목 세터가 <c>Changed</c> 를 불러도 아무 일도 일어나지 않는다
      (<c>TCollection.Update</c> 기본 구현이 비어 있다). }
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>빈 아이템을 추가합니다.</summary>
    function  Add: TToolbarItem;
    /// <summary>인덱스로 아이템에 접근합니다.</summary>
    property Items[AIndex: Integer]: TToolbarItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   탭 변경 이벤트
  /// </summary>
  TPageTabChangeEvent = procedure(ASender: TObject; ATabIndex: Integer) of object;
  TBeforeTabCloseEvent = procedure(ASender: TObject; ATabIndex: Integer; var AAllow: Boolean) of object;

  /// <summary>
  ///   탭 owner-draw 이벤트. 각 탭을 그리기 직전 호출됩니다. AD2D 로 탭 영역(ARect)에 직접
  ///   그릴 수 있으며, ADone 을 True 로 설정하면 기본 렌더를 건너뛰고 사용자 그림만 적용됩니다.
  /// </summary>
  /// <param name="AD2D">현재 그리기 캔버스(BeginDraw 세션 내부).</param>
  /// <param name="AIndex">탭 인덱스.</param>
  /// <param name="ARect">이 탭의 화면 사각형(바 좌표).</param>
  /// <param name="AActive">활성 탭 여부.</param>
  /// <param name="AHover">마우스 호버 여부.</param>
  /// <param name="ADone">True 로 설정 시 기본 렌더를 생략(사용자 전담).</param>
  TTabDrawEvent = procedure(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer;
    const ARect: TRect; AActive, AHover: Boolean; var ADone: Boolean) of object;

  /// <summary>
  ///   탭 미리보기(hover preview) 이미지 제공 콜백. TabOptions.ShowPreview 가 켜져 있고 탭에
  ///   마우스를 올리면(지연 후) 호출됩니다. 소비자는 AImage 에 탭 내용을 그립니다(제목/푸터 없이
  ///   이미지만 표시). AImage 의 크기(가로x세로)가 미리보기의 종횡비를 결정하며, 미리보기 창은
  ///   그 비율을 유지한 채 최대 크기에 맞춰 축소합니다.
  /// </summary>
  /// <param name="ATabIndex">미리볼 탭 인덱스.</param>
  /// <param name="AImage">탭 내용을 그릴 비트맵. 소비자가 SetSize 로 실제 내용 크기를 지정하고 그립니다.</param>
  /// <param name="AShow">False 로 설정하면 이 탭의 미리보기를 표시하지 않습니다.</param>
  TTabPreviewEvent = procedure(ASender: TObject; ATabIndex: Integer;
    AImage: Vcl.Graphics.TBitmap; var AShow: Boolean) of object;

  /// <summary>
  ///   탭을 바 밖으로 드래그해 놓았을 때(tear-off) 발생합니다. pcoAllowTabDetach 옵션이 필요합니다.
  ///   소비자가 놓은 자리를 보고 탭을 옮깁니다(다른 페이지 컨트롤·별도 창 — <c>InsertTabSheet</c>).
  /// </summary>
  /// <param name="ATabIndex">분리할 탭 인덱스.</param>
  /// <param name="AScreenPos">마우스를 놓은 화면 좌표(새 창 위치 기준).</param>
  /// <param name="AHandled">소비자가 처리했으면 True 로 둡니다. 주의: 컨트롤은 이 값으로 탭을 닫지 <b>않습니다</b> —
  ///   탭을 닫으면 내용(편집기·웹뷰)까지 해제되므로, 옮기는 일은 소비자가 <c>InsertTabSheet</c> 로 합니다.</param>
  TTabDetachEvent = procedure(ASender: TObject; ATabIndex: Integer;
    const AScreenPos: TPoint; var AHandled: Boolean) of object;

  /// <summary>
  ///   탭을 끄는 동안 마우스가 움직일 때마다 발생합니다(끌기가 시작된 뒤). pcoAllowTabDetach 옵션이 필요합니다.
  /// </summary>
  /// <param name="ATabIndex">끌고 있는 탭 인덱스.</param>
  /// <param name="AScreenPos">커서의 화면 좌표.</param>
  /// <param name="AInTabBar">커서가 이 컨트롤의 탭 줄 안인가 — 안이면 컨트롤이 자리 바꾸기를 하고 있다.</param>
  /// <remarks>소비자는 이것으로 「놓일 자리」(옆 컨트롤·창의 가장자리)를 그립니다. 끌기가 끝나면
  ///   <see cref="TPageControl.OnTabDragEnd"/> 가 옵니다.</remarks>
  TTabDragMoveEvent = procedure(ASender: TObject; ATabIndex: Integer;
    const AScreenPos: TPoint; AInTabBar: Boolean) of object;

  /// <summary>
  ///   범용 페이지 컨트롤. 탭 관리와 확장 가능한 우측 도구모음을 제공합니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TPageControl = class(TCustomTabControl, IAccessibleControl, IRevealHost, ITabMessageTarget)
  public
    /// <summary>False — 값을 넣는 칸이 아니라 Enter 로 칸을 옮길 때 지나친다.</summary>
    function TakesEntry: Boolean; override;
  private
    FActiveTabColor: TColor;
    FActiveTabIndex: Integer;
    { 탭 폭 캐시(FCachedWidth)를 잰 기준 — 배율·글꼴이 이 값과 달라지면 전부 버리고 다시 잰다
      (ValidateTabWidthCache). }
    FTabWidthFontName: string;
    FTabWidthFontSize: Integer;
    FTabWidthFontStyle: TFontStyles;
    FTabWidthPPI: Integer;
    FInactiveTabColor: TColor;
    FContextMenu: TPopupMenu;
    FContextTabIndex: Integer;
    FDetachBitmap: TBitmap;    // detach 존 미리보기 원본 — 고스트가 D2D 로 얹는다
    FDragDetachMode: Boolean;  // 현재 detach 존(미리보기 고스트) 상태
    FDragCurrentX: Integer;    // 탭 줄 좌표(u) — 좌우 탭 줄이면 클라이언트 y 다
    FDragCurrentClient: TPoint; // 커서의 클라이언트 좌표 — detach 미리보기가 커서를 따른다
    FDragGhost: TGhostWindow;
    FDragGhostDetach: Boolean;  // 지금 고스트에 구워져 있는 것이 미리보기인가(탭이 아니라)
    FDragging: Boolean;
    FDragStartX: Integer;
    FDragTabIndex: Integer;
    FDragTabOffsetX: Integer;
    FHoverAddBtn: Boolean;
    FHoverCloseIndex: Integer;
    FHoverScrollLeft: Boolean;
    FHoverScrollRight: Boolean;
    FHoverTabIndex: Integer;
    FHoverToolIndex: Integer;
    FImagesLink: TImageListLink;
    FPressScrollLeft: Boolean;
    FPressScrollRight: Boolean;
    FScrollAutoRepeat: Boolean;
    FScrollRepeatDir: Integer;     // 연속 스크롤 방향(-1 왼쪽, +1 오른쪽, 0 없음)
    FScrollRepeatPhase: Integer;   // 0 지연, 1 반복
    FAddButtonEnabled: Boolean;
    FScrollButtonMode: TTabScrollButtonMode;
    FShowAddButton: Boolean;
    FContentBorderEdges: TBorderEdges;
    FContentPadding: TPadding;
    FShowActiveAccent: Boolean;
    FShowBorder: Boolean;
    FShowFocusRect: Boolean;
    FBorderColor: TColor;
    FOptions: TPageControlOptions;
    FScrollOffset: Integer;
    { 마지막으로 활성 탭을 맞췄을 때의 배치 열쇠(SyncActiveTabScroll). }
    FScrollLayoutKey: TArray<Integer>;
    FShowNavButtons: Boolean;

    { 탭 목록 드롭다운 — 좌측 고정 버튼. 스크롤과 무관하게 늘 같은 자리에 있다. }
    FShowTabListButton: Boolean;
    FTabListOnOverflow: Boolean;
    FHoverTabList: Boolean;
    FPressTabList: Boolean;
    FTabListGroupSize: Integer;
    FTabListMenu: TPopupMenu;

    { 탭 줄의 <b>남은 자리</b>에 앉힌 컨트롤(앱의 검색 상자 따위). <see cref="HeaderControl"/> 참조. }
    FHeaderControl: TControl;
    FHeaderControlWidth: Integer;

    FMultiLine: Boolean;
    { 멀티라인 배치 결과 — RebuildRowLayout 이 채운다. 캐시가 아니라 <b>매번 다시 계산</b>한다.
      주의: 탭 폭·개수·컨트롤 폭·정렬이 바뀔 때마다 무효화해야 하는 캐시는 한 군데만 놓쳐도
        "행이 하나 모자라게 그려지는" 식으로 조용히 어긋난다. 탭 수가 수십 개라 다시
        재는 비용이 무시할 만하므로 무효화 자체를 없앤다. }
    FRowOfTab: TArray<Integer>;
    FRowLeftOfTab: TArray<Integer>;
    FRowCount: Integer;
    FTabBarText: string;
    FTabOptions: TTabOptions;
    FTabs: TObjectList<TPageTabSheet>;
    /// <summary>해제를 <b>미뤄 둔</b> 탭들 — <see cref="CloseTab"/> 설명 참조.</summary>
    /// <remarks>주의: 소유하지 않는 목록이다(<c>TList</c>) — 해제는 <c>WMTabFree</c> 가 손수 한다.</remarks>
    FPendingFree: TList<TPageTabSheet>;
    FToolbarItems: TToolbarItems;
    FUpdating: Boolean;
    FCtxClose: TMenuItem;
    FCtxCloseOthers: TMenuItem;
    FCtxCloseRight: TMenuItem;
    FCtxCloseAll: TMenuItem;
    FCtxPin: TMenuItem;

    FPreviewWindow: TCustomWinForm;  // 실제 타입은 TTabPreviewWindow(implementation) — 캐스팅해 사용
    FPreviewTabIndex: Integer;    // 현재 미리보기 중인 탭(-1 없음)

    FOnAddTabClick: TNotifyEvent;
    FOnBeforeTabClose: TBeforeTabCloseEvent;
    FOnPaintTab: TTabDrawEvent;
    FOnTabChange: TPageTabChangeEvent;
    FOnTabClose: TPageTabChangeEvent;
    FOnTabModifiedChanged: TNotifyEvent;  { Sender = TPageTabSheet }
    FPendingActivePage: TPageTabSheet;  { 스트리밍 중 받은 ActivePage — Loaded 에서 적용 }
    FOnTabPreview: TTabPreviewEvent;
    FOnTabDetach: TTabDetachEvent;
    FOnTabDragEnd: TNotifyEvent;
    FOnTabDragMove: TTabDragMoveEvent;

    procedure BuildContextMenu;
    procedure ClampScrollOffset;
    procedure ContextCloseAll(ASender: TObject);
    procedure ContextCloseOthers(ASender: TObject);
    procedure ContextCloseRight(ASender: TObject);
    procedure ContextCloseTab(ASender: TObject);
    procedure ContextPinTab(ASender: TObject);
    function PinnedCount: Integer;
    { DrawIconButton 제거됨 — D2D + SVG로 대체 }
    procedure EnsureTabVisible(AIndex: Integer);
    /// <summary>활성 탭의 논리 좌·우(스크롤 무관, 탭 줄 x). 활성 탭이 없으면 False.</summary>
    function  ActiveTabSpan(out ALeft, ARight: Integer): Boolean;
    /// <summary>스크롤 위치를 정하는 배치 열쇠 — 영역 폭·전체 폭·활성 탭과 그 자리.</summary>
    function  ScrollLayoutKey: TArray<Integer>;
    /// <summary>배치 열쇠가 마지막으로 맞춘 때와 다르면 활성 탭을 다시 다 보이게 맞춘다. 스크롤이 움직였으면 True.</summary>
    function  SyncActiveTabScroll: Boolean;
    /// <summary>‹ › 로 넘긴 뒤 활성 탭이 걸쳐 있으면 같은 방향으로 마저 밀어 다 보이거나 다 나가게 한다.</summary>
    procedure SnapActiveTabAfterScroll(ADir: Integer);
    /// <summary>탭 하나의 폭이 바뀌었다(제목·변경 표시·아이콘·색 막대) — 활성 탭이 잘리지 않게 다시 맞추고 그린다.</summary>
    procedure TabWidthChanged;
    function GetLeftAreaWidth: Integer;
    function GetRightAreaWidth: Integer;
    function GetToolbarAreaWidth: Integer;
    function NavAreaWidth: Integer;
    function ToolbarOrigin: Integer;
    function ToolbarItemsLeft: Integer;
    /// <summary><see cref="HeaderControl"/> 이 탭 줄에서 <b>미리 차지하는</b> 폭(px, 배율 반영).
    ///   <c>HeaderControlWidth = 0</c>(자리 남는 만큼)이면 0 — 그때는 탭을 밀지 않는다.</summary>
    function GetHeaderControlAreaWidth: Integer;
    /// <summary>탭 줄에 얹은 컨트롤을 남은 자리에 앉힌다. 자리가 없으면 감춘다.</summary>
    procedure LayoutHeaderControl;
    procedure SetHeaderControl(AValue: TControl);
    procedure SetHeaderControlWidth(AValue: Integer);
    function GetTab(AIndex: Integer): TPageTabSheet;
    function GetTabCount: Integer;
    function GetTabsAreaLeft: Integer;
    function GetTabsAreaRight: Integer;
    function GetTabsAreaWidth: Integer;
    function  GetActivePage: TPageTabSheet;
    procedure SetActivePage(AValue: TPageTabSheet);
    procedure ActivateNearestVisibleTab(AFrom: Integer);
    function GetTabScreenLeft(AIndex: Integer): Integer;
    /// <summary>탭 상단 y(클라이언트 좌표). 멀티라인이면 행에 따라 달라진다.</summary>
    function GetTabScreenTop(AIndex: Integer): Integer;
    { 스크롤 네비 버튼(좌/우 화살표)이 활성인지. tsCompact 는 폼 에디터형 좁은 탭이라
      탭 수가 적어 스크롤이 불필요하므로, ShowNavButtons 를 켜도 이 스타일에선 끈다. }
    function NavButtonsActive: Boolean;
    procedure InvalidateTabMetrics;
    procedure ShowTabPreview(ATabIndex: Integer);
    procedure HideTabPreview;
    procedure BuildDetachPreview(ATabIndex: Integer);
    function GetToolbarItemWidth(AItem: TToolbarItem): Integer;
    function GetTotalTabsWidth: Integer;
    function HitTestClose(AX, AY: Integer): Integer;
    /// <summary>[+] 새 탭 버튼과 좌/우 네비 버튼의 클릭 판정 반경(탭바 로컬, 논리 px).
    ///   hit.min(40)까지 넓히고 싶지만 버튼 중심 간격이 BTN_DIAM + BTN_GAP 이라
    ///   그 이상 넓히면 옆 버튼과 판정이 겹쳐 서로의 클릭을 훔친다. 겹치지 않는 최대치로 클램프한다.</summary>
    function ButtonHitRadius: Integer;
    /// <summary>[+] 새 탭 버튼의 클릭 판정 사각형(탭바 로컬 좌표). 시각 반경(BTN_DIAM div 2)은
    ///   그대로 두고 판정 반경만 <see cref="ButtonHitRadius"/> 로 넓힌다. 클릭(MouseDown)과
    ///   호버(MouseMove)가 중심 계산까지 복제돼 있던 것을 여기 하나로 모은다.</summary>
    function AddButtonHitRect: TRect;
    function HitTestScrollLeft(AX, AY: Integer): Boolean;
    function HitTestScrollRight(AX, AY: Integer): Boolean;
    procedure HitTestToolbar(AX, AY: Integer; out AItemIndex: Integer; out AZone: TToolbarHitZone);
    procedure HideDragGhost;
    procedure RenderDragGhost;
    procedure ShowDragGhost;
    procedure UpdateDragGhost;
    function FirstVisibleTabIndex: Integer;
    function TabLeftPos(AIndex: Integer): Integer;
    { PaintToolbarItems 제거됨 — Paint에서 D2D 인라인 }
    procedure SetScrollButtonMode(AValue: TTabScrollButtonMode);
    procedure SetShowAddButton(AValue: Boolean);
    procedure SetShowTabListButton(AValue: Boolean);
    function  HasTabListButton: Boolean;
    function  TabsOverflow: Boolean;
    procedure SetTabListOnOverflow(AValue: Boolean);
    function  TabListButtonRect: TRect;
    function  HitTestTabListButton(AX, AY: Integer): Boolean;
    procedure ShowTabListPopup;
    procedure TabListItemClick(ASender: TObject);
    procedure SetTabOptions(AValue: TTabOptions);
    procedure SetToolbarItems(AValue: TToolbarItems);
    procedure ContentPaddingChanged(ASender: TObject);
    procedure SetContentPadding(const AValue: TPadding);
    /// <summary>콘텐츠 테두리에서 이 변을 그리는가(빈 집합이면 사방 모두).</summary>
    function  ContentEdgeOn(AEdge: TBorderEdge): Boolean;
    procedure SetContentBorderEdges(const AValue: TBorderEdges);
    procedure SetShowActiveAccent(AValue: Boolean);
    procedure SetShowBorder(AValue: Boolean);
    procedure SetShowFocusRect(AValue: Boolean);
    procedure SetBorderColor(AValue: TColor);
    procedure SetMultiLine(AValue: Boolean);
    /// <summary>멀티라인일 때 탭을 행으로 접어 <c>FRowOfTab</c>·<c>FRowLeftOfTab</c>·<c>FRowCount</c> 를 채운다.</summary>
    /// <remarks>
    ///   주의: 단일 행 모드에서도 부른다 — 그때는 전부 0행이고 x 는 누적폭이라, 호출부가
    ///   모드를 따지지 않고 같은 배열을 읽을 수 있다. 분기를 호출부마다 두면 한 곳을
    ///   빠뜨렸을 때 그 경로만 옛 좌표로 그려진다.
    /// </remarks>
    procedure RebuildRowLayout;
    /// <summary>탭 한 줄의 높이(화면 px, 배율 반영). 멀티라인이어도 한 <b>행</b>의 높이는 이것이다.</summary>
    function  GetTabRowHeight: Integer;
    { 조상의 탭 줄은 쓰지 않는다 — 자식 자리에서도, 마우스 판정에서도 높이가 없다 }
    function  EffectiveTabHeight: Integer; override;
    /// <summary><see cref="TabBarHeight"/> 의 읽기 — 설정한 96DPI 논리값 그대로.</summary>
    function  GetTabBarHeightSetting: Integer;
    /// <summary>지금 접혀 있는 행 수. 단일 행이면 1.</summary>
    function  GetTabRowCount: Integer;
    function GetTabAlignment: TTabAlignment;
    function GetTabBarHeight: Integer;
    function GetTabCloseStyle: TTabCloseStyle;
    function GetTabMarginStart: Integer;
    function GetTabMaxWidth: Integer;
    function GetTabMinWidth: Integer;
    function GetTabPadding: Integer;
    function GetTabPosition: TTabPosition;
    function GetTabStyle: TTabStyle;
    function  GetImages: TImageList;
    function  HasAddButton: Boolean;
    /// <summary>콘텐츠 영역이 실제로 칠해지는 배경색. 활성 탭이 이 색을 따라간다.</summary>
    function  PageBackgroundColor: TColor;
    procedure SetActiveTabColor(AValue: TColor);
    procedure SetActiveTabIndex(AValue: Integer);
    function  IsColorStored: Boolean;
    procedure SetAddButtonEnabled(AValue: Boolean);
    procedure SetShowNavButtons(AValue: Boolean);
    procedure SetInactiveTabColor(AValue: TColor);
    procedure SetImages(AValue: TImageList);
    procedure SetTabAlignment(AValue: TTabAlignment);
    procedure SetTabBarHeight(AValue: Integer);
    procedure SetTabBarText(const AValue: string);
    procedure SetTabCloseStyle(AValue: TTabCloseStyle);
    procedure SetTabMarginStart(AValue: Integer);
    procedure SetTabMaxWidth(AValue: Integer);
    procedure SetTabHeight(AValue: Integer);
    function GetFixedTabWidth: Integer;
    procedure SetFixedTabWidth(AValue: Integer);
    procedure SetTabMinWidth(AValue: Integer);
    procedure SetTabPadding(AValue: Integer);
    procedure SetTabPosition(AValue: TTabPosition);
    procedure SetTabStyle(AValue: TTabStyle);
    /// <summary>탭 줄 전체(탭·단추·도구 항목·기준선·콘텐츠 테두리)를 <b>탭 줄 좌표</b>로 그린다.</summary>
    /// <remarks>세로 띠면 <see cref="DoPaintD2D"/> 가 변환을 씌운 채 부른다.</remarks>
    procedure PaintTabBarArea(ACanvas: TD2DCanvas);
    { the tabs the application draws, those that show }
    procedure PaintOwnerTabs(ACanvas: TD2DCanvas);
    procedure PaintTab(AD2D: TD2DCanvas; AIndex, AScreenLeft, ATabW, ATabBarTop: Integer);
    /// <summary>탭 하나를 탭 줄 좌표로 그린다. <see cref="PaintTab"/> 이 왼쪽 띠의 뒤집기를 씌워 부른다.</summary>
    procedure PaintTabBody(AD2D: TD2DCanvas; AIndex, AScreenLeft, ATabW, ATabBarTop: Integer);
    function ShouldShowCloseButton(ATabIndex: Integer): Boolean;
    /// <summary>탭 사각형 안에서 닫기 단추가 차지하는 자리.</summary>
    /// <remarks>
    ///   주의: <b>그리기·맞히기·UIA 가 각자 계산하면 어긋난다.</b> 실제로 멀티라인에서
    ///   둘째 행부터 <b>보이는 곳과 눌리는 곳이 갈린</b> 적이 있다(HitTestClose 주석 참조).
    ///   자리를 이 하나에서 내고 셋이 함께 쓴다.
    ///   <para>탭 사각형을 인자로 받는 이유 — 부르는 쪽마다 좌표계가 다르다(그리기는
    ///   스크롤 반영 좌표, UIA 는 클라이언트 좌표). 사각형만 맞으면 안쪽 산식은 같다.</para>
    /// </remarks>
    /// <param name="ATabRect">탭 하나의 사각형.</param>
    /// <returns>닫기 단추 사각형(같은 좌표계).</returns>
    { 닫기 자리가 탭 폭에 더하는 것(화면 px): 간격 + 버튼 + 오른쪽 여백에서 그것이 대신하는 오른쪽 여백을 뺀 것 }
    function CloseReserve: Integer;
    function CloseBtnRectIn(const ATabRect: TRect): TRect;
    /// <summary>탭 줄 좌표에서 닫기 단추가 <b>눌리는</b> 자리. 왼쪽 탭 줄에서만 <see cref="CloseBtnRectIn"/> 과 다르다.</summary>
    /// <remarks>
    ///   주의: 왼쪽 탭 줄은 탭 줄 좌표를 <b>전치</b>(u→y)해 얹고, 탭 하나하나는 그 안에서 다시 뒤집어
    ///   −90도 회전이 되게 그린다(<see cref="PaintTab"/>). 그래서 탭 안의 「오른쪽 끝」이 탭 줄
    ///   좌표에서는 왼쪽 끝에 그려진다 — 판정도 그 자리를 봐야 보이는 곳과 눌리는 곳이 맞는다.
    /// </remarks>
    function CloseBtnHitRectIn(const ATabRect: TRect): TRect;
    /// <summary>탭 줄이 왼쪽·오른쪽 세로 띠인가.</summary>
    function  IsVerticalTabBar: Boolean;
    /// <summary>탭 줄 방향의 길이(px) — 위·아래면 <c>Width</c>, 왼쪽·오른쪽이면 <c>Height</c>.</summary>
    function  TabBarLength: Integer;
    /// <summary>탭 줄을 가로지르는 방향의 컨트롤 크기(px) — 위·아래면 <c>Height</c>, 왼쪽·오른쪽이면 <c>Width</c>.</summary>
    function  TabBarDepth: Integer;
    /// <summary>클라이언트 점(픽셀)을 탭 줄 좌표로. 위·아래는 그대로다.</summary>
    /// <remarks>
    ///   탭 줄 좌표는 <b>위쪽 탭 줄</b>의 좌표계다 — x(u)가 탭이 늘어서는 방향, y(v)가 바깥(0)에서
    ///   내용 쪽으로. 왼쪽·오른쪽 탭 줄의 배치·판정·그리기는 전부 이 좌표로 하고, 그리기만 변환으로
    ///   돌려 얹는다. 위·아래 탭 줄은 이 좌표가 곧 클라이언트 좌표다(아래쪽의 상하 반전은 원래 코드가 한다).
    /// </remarks>
    function  ClientToTabBar(const APoint: TPoint): TPoint;
    /// <summary>탭 줄 좌표의 점을 클라이언트 좌표로(팝업 기준점용).</summary>
    function  TabBarToClient(const APoint: TPoint): TPoint;
    /// <summary>탭 줄 좌표의 사각형을 클라이언트 사각형으로.</summary>
    function  TabBarRectToClient(const ARect: TRect): TRect;
    /// <summary>탭 줄 좌표에서 본 변(위쪽 탭 줄 기준)을 실제 클라이언트 변으로.</summary>
    function  TabBarEdge(AEdge: TBorderEdge): TBorderEdge;
    /// <summary>
    ///   <paramref name="ALeft"/>~<paramref name="ARight"/>(탭 줄 x) 안에 그릴 글자·아이콘이 왼쪽 탭 줄에서
    ///   거울상이 되지 않게 그 구간을 한 번 더 뒤집는다. 뒤집었으면 True — 짝으로 <c>PopTransform</c>.
    /// </summary>
    function  PushUnmirror(AD2D: TD2DCanvas; ALeft, ARight: Integer): Boolean;
    procedure CMDialogKey(var AMessage: TCMDialogKey); message CM_DIALOGKEY;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure WMTabAction(var AMessage: TMessage); message WM_USER + 200;
    /// <summary>미뤄 둔 탭을 실제로 해제한다 — <see cref="CloseTab"/> 참조.</summary>
    procedure WMTabFree(var AMessage: TMessage); message WM_USER + 201;
    procedure WMTimer(var AMessage: TWMTimer); message WM_TIMER;
    function  DoScrollStep(ADir: Integer): Boolean;
    procedure StartScrollRepeat(ADir: Integer);
    procedure StopScrollRepeat;
  protected
    { TCM_HITTEST, when no message method of a derived class took it }
    function StandsFor: TCommonControlKind; override;
    procedure DefaultHandler(var AMessage); override;
    /// <summary>디자인 중 그 점의 탭(시트).</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>디자인 중 탭을 누르면 그것으로 넘긴다.</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    /// <summary>디자인 중 탭을 끌어 다른 탭 위에 놓으면 순서를 바꾼다.</summary>
    procedure DesignMoveItem(AItem, ATarget: TPersistent); override;
    /// <summary>배율이 바뀌면 탭 폭 캐시를 버린다.</summary>
    /// <param name="M">새 배율 분자.</param>
    /// <param name="D">옛 배율 분모.</param>
    /// <param name="isDpiChange">DPI 변경이면 True.</param>
    /// <remarks>
    ///   주의: 탭 폭은 캡션을 <b>한 번 재서 캐시</b>한다. 그런데 이 캐시를 배율 변경에서
    ///   버리지 않고 있었다 — 모니터를 옮기면 글꼴만 커지고 탭은 옛 픽셀에 머물러
    ///   캡션이 "기..." 로 잘린다. 이 프로젝트는 PerMonitorV2 를 요구한다.
    /// </remarks>
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;

    /// <summary>탭바 로컬 X 좌표가 어느 탭 위인지 판정한다(없으면 -1).</summary>
    /// <remarks>주의: 좌표는 <b>탭 줄 좌표</b>다 — 왼쪽·오른쪽 탭 줄이면 클라이언트 좌표와 다르다.
    ///   클라이언트 좌표로 물을 때는 <see cref="TabAtPos"/> 를 쓴다.</remarks>
    function HitTestTab(AX, AY: Integer): Integer;
    /// <summary>클라이언트 점이 탭 줄의 <b>띠</b>(탭 줄을 가로지르는 방향으로 전체 두께) 안인가 — 줄 방향은 보지 않는다.</summary>
    /// <param name="AX">클라이언트 x.</param>
    /// <param name="AY">클라이언트 y.</param>
    function  InTabBarBand(AX, AY: Integer): Boolean;
    /// <summary>클라이언트 점이 탭 줄 사각형 안인가(띠 + 줄 방향 범위).</summary>
    /// <param name="AX">클라이언트 x.</param>
    /// <param name="AY">클라이언트 y.</param>
    function  TabBarContains(AX, AY: Integer): Boolean;
    /// <summary>클라이언트 점에서 가장 가까운 탭 줄 안의 점(줄 방향은 클램프, 가로지르는 방향은 띠 가운데).</summary>
    /// <param name="AX">클라이언트 x.</param>
    /// <param name="AY">클라이언트 y.</param>
    /// <returns>탭 줄 안의 클라이언트 점.</returns>
    function  TabBarAnchor(AX, AY: Integer): TPoint;
    /// <summary><paramref name="AFrom"/> 에서 <paramref name="ADelta"/> 방향으로 고를 수 있는
    ///   다음 탭. 끝에 닿으면 반대편으로 되감습니다.</summary>
    /// <param name="AFrom">출발 인덱스. 음수면 진행 방향의 첫 탭부터 찾습니다.</param>
    /// <param name="ADelta">+1 이면 다음, -1 이면 이전.</param>
    /// <returns>고를 수 있는 탭의 인덱스. 하나도 없으면 -1.</returns>
    /// <remarks>주의: 숨김(<c>TabVisible</c>=False)·비활성 탭은 건너뛴다 — 거기서 멈추면
    ///   보이지도 않는 페이지가 활성이 되고 더 넘어갈 수도 없다.</remarks>
    function  NextSelectableTab(AFrom: Integer; ADelta: Integer): Integer;
    // IAccessibleControl — UIA 탭 목록(Selection FragmentRoot + 탭시트 항목 프래그먼트).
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
    /// <summary>지정 탭시트의 클라이언트 좌표 사각형(탭바 영역 기준). 범위 밖이면 빈 사각형.</summary>
    function  UIATabScreenRect(AIndex: Integer): TRect;
    /// <summary><see cref="UIATabScreenRect"/> 의 탭 줄 좌표판(세로 띠에서 클라이언트와 다르다).</summary>
    function  UIATabBarRect(AIndex: Integer): TRect;

    /// <summary>콘텐츠 여백을 클라이언트 사각형에 적용한다(현재 DPI 로 스케일).</summary>
    procedure ApplyContentPadding(var ARect: TRect);
    procedure AdjustClientRect(var Rect: TRect); override;
    function CreateTabSheet: TPageTabSheet; virtual;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    procedure ColorApplied; override;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>
    ///   <c>.dfm</c> 로 실려 온 탭 시트를 탭 목록에 등록한다.
    /// </summary>
    /// <remarks>
    ///   주의: 스트리밍은 자식의 <c>Parent</c> 만 잡아 준다 — 이 컨트롤은 탭을 <c>FTabs</c> 로
    ///   따로 들고 있어서, 그것을 채우지 않으면 <b>디자인한 탭이 하나도 보이지 않는다</b>
    ///   (탭 바가 비고 페이지도 겹쳐 놓인다). <c>AddTab</c> 으로 코드에서 만든 탭만
    ///   동작하던 구멍이다.
    /// </remarks>
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure CreateWnd; override;
    procedure Resize; override;
    procedure ThemeChanged; override;
    /// <summary>화살표 키를 직접 받는다(컨트롤 자신이 포커스일 때 ←→ 로 탭 전환).</summary>
    /// <remarks>주의: <c>DLGC_WANTALLKEYS</c> 는 쓰지 않는다 — Tab 까지 삼켜 페이지 안 자식으로
    /// 가는 탭 이동이 막힌다.</remarks>
    function  WantKeyDlgCode: Word; override;
  public
    /// <summary>
    ///   <paramref name="AChild"/> 가 든 페이지를 펼친다(<c>IRevealHost</c>). 검증기가 숨은 탭 안의
    ///   실패 칸에 포커스를 주기 전에 부른다.
    /// </summary>
    /// <param name="AChild">이 페이지 컨트롤의 후손 컨트롤.</param>
    procedure RevealChild(AChild: TControl);
    /// <summary>
    ///   <c>.dfm</c> 로 <b>내보낼 때</b> 탭 시트를 자식으로 열거한다.
    /// </summary>
    /// <remarks>
    ///   주의: <b><c>Loaded</c>(읽기)의 짝이다.</b> 기본 <c>TWinControl.GetChildren</c> 은
    ///   <b>소유자가 폼인 자식만</b> 쓰는데, 코드로 만든 탭(<c>AddTab</c>)은 이 컨트롤이
    ///   소유하므로 <b>한 줄도 안 실린다</b> — 도는 폼을 <c>.dfm</c> 으로 뽑으면 페이지
    ///   컨트롤 껍데기만 나오고 <b>탭과 그 안의 컨트롤이 통째로 사라진다</b>.
    ///   주의: VCL <c>TPageControl.GetChildren</c> 이 <c>FPages</c> 를 그대로 훑는 것과 같다 —
    ///   순서까지 <b>탭 순서대로</b> 나가야 다시 읽을 때 그대로 선다.
    /// </remarks>
    procedure GetChildren(AProc: TGetChildProc; ARoot: TComponent); override;
    /// <summary>
    ///   탭 하나의 폭(px)을 돌려줍니다. 캡션·아이콘·색상 태그·변경 표시·닫기 버튼을 모두 셈합니다.
    /// </summary>
    /// <param name="AIndex">탭 인덱스.</param>
    /// <returns>현재 DPI 기준 폭(px). <see cref="TabOptions"/> 의 MinWidth/MaxWidth 로 잘립니다.</returns>
    /// <remarks>
    ///   값은 탭마다 캐시되며 캡션·아이콘·<see cref="TPageTabSheet.Modified"/> 가 바뀌면 버려집니다.
    ///   <c>OnPaintTab</c>·<c>OnDrawTab</c> 으로 직접 그릴 때 기준 폭을 알아야 하므로 공개합니다.
    /// </remarks>
    function GetTabWidth(AIndex: Integer): Integer;
    /// <summary>탭 폭 캐시가 지금 배율·글꼴로 잰 것인지 확인하고, 아니면 전부 버린다.</summary>
    /// <remarks>
    ///   주의: 캐시를 비우는 곳(ChangeScale 등)을 늘리는 대신 캐시가 스스로 낡음을 안다 — 배율이 바뀌는
    ///   경로는 여럿이고 하나라도 빠지면 옛 배율로 잰 폭이 남아 캡션이 잘린다(125% 모니터에서
    ///   96DPI 폭에 묶여 「중간…」으로 잘린다). 글꼴 변경도 같다.
    /// </remarks>
    procedure ValidateTabWidthCache;

    /// <summary>탭 하나가 차지하는 화면 사각형(클라이언트 좌표).</summary>
    /// <param name="AIndex">탭 인덱스.</param>
    /// <returns>그 탭의 사각형. 인덱스가 범위 밖이면 빈 사각형.</returns>
    /// <remarks>
    ///   주의: <see cref="MultiLine"/> 이면 탭마다 <b>y 가 다르다</b> — 위치를 x 만으로
    ///   계산하는 호스트 코드는 멀티라인에서 전부 첫 행 자리를 가리킨다.
    ///   툴팁·드롭다운을 탭에 붙일 때 이것을 쓰십시오.
    /// </remarks>
    function TabScreenRect(AIndex: Integer): TRect;

    /// <summary>주어진 점에 있는 탭의 인덱스. 없으면 -1.</summary>
    /// <param name="AX">클라이언트 x.</param>
    /// <param name="AY">클라이언트 y. 주의: 멀티라인에서는 <b>반드시</b> 실제 y 여야 한다.</param>
    function TabAtPos(AX, AY: Integer): Integer; override;
    /// <summary><see cref="TabScreenRect"/> 와 같다 — 델파이의 이름.</summary>
    function TabRect(AIndex: Integer): TRect; override;

    /// <summary>탭 영역의 오른쪽 끝(클라이언트 x).</summary>
    property TabsAreaRight: Integer read GetTabsAreaRight;
    /// <summary>
    ///   탭 바가 실제로 차지하는 <b>전체</b> 높이(화면 px, 배율 반영). 멀티라인이면 행 수만큼 곱해진다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="TabBarHeight"/> 와 다르다 — 그쪽은 <b>한 행</b>의 <b>96DPI 논리값</b>이고 쓰기도 된다.
    ///   콘텐츠 영역·히트 판정처럼 화면 좌표와 비교하는 쪽은 반드시 이것을 봐야 한다.
    /// </remarks>
    property TabBarTotalHeight: Integer read GetTabBarHeight;
    /// <summary>지금 탭이 접혀 있는 행 수. 단일 행이면 1.</summary>
    property TabRowCount: Integer read GetTabRowCount;

    /// <summary>
    ///   보이는 탭 중 다음(또는 이전) 것으로 옮겨 갑니다.
    /// </summary>
    /// <param name="AGoForward">True 면 오른쪽, False 면 왼쪽.</param>
    /// <remarks>
    ///   주의: 표준 <c>TPageControl.SelectNextPage</c> 와 같은 자리다. 마법사처럼 "다음/이전"
    ///   단추로 페이지를 넘기는 화면이 이것을 쓴다.
    ///   <para><see cref="TPageTabSheet.TabVisible"/> 이 꺼진 탭은 <b>건너뛴다</b> —
    ///   감춰 둔 페이지가 다음 차례로 튀어나오지 않는다. 끝에 닿으면 아무 일도 하지 않는다
    ///   (표준과 달리 되감지 않는다 — 마법사에서 마지막 다음이 처음이면 곤란하다).</para>
    /// </remarks>
    procedure SelectNextPage(AGoForward: Boolean);
    /// <summary>사용자가 누른 것처럼 탭을 고른다 — <c>OnChanging</c> 이 막을 수 있고 <c>OnChange</c> 가 불린다.</summary>
    /// <returns>그 탭이 활성이면 True.</returns>
    function  ChooseTab(AIndex: Integer): Boolean;
    /// <summary>활성 탭의 다음(이전) 탭의 인덱스. 숨기거나 끈 탭은 건너뛴다. 없으면 -1.</summary>
    /// <param name="AWraps">끝에서 반대편 끝으로 이어 간다.</param>
    function  NextTabIndex(AGoForward: Boolean; AWraps: Boolean = False): Integer;

    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   새 탭을 추가합니다.
    /// </summary>
    /// <param name="ACaption">
    ///   탭 제목
    /// </param>
    /// <returns>
    ///   생성된 탭 시트
    /// </returns>
    function AddTab(const ACaption: string): TPageTabSheet;

    /// <summary>
    ///   탭 시트의 인덱스를 반환합니다. 없으면 -1.
    /// </summary>
    function IndexOfTab(ATab: TPageTabSheet): Integer;

    /// <summary>
    ///   탭 시트를 활성화합니다 (인덱스 검색 + ActiveTabIndex 설정).
    /// </summary>
    procedure ActivateTab(ATab: TPageTabSheet);

    /// <summary>
    ///   predicate 가 True 를 반환하는 첫 탭을 찾습니다. 없으면 nil.
    /// </summary>
    function FindFirstTab(AMatch: TFunc<TPageTabSheet, Boolean>): TPageTabSheet;

    /// <summary>
    ///   탭 시트가 ATabClass 인 첫 탭을 찾습니다. 없으면 nil.
    /// </summary>
    function FindTabByClass(ATabClass: TClass): TPageTabSheet;

    /// <summary>
    ///   탭의 첫 자식 컨트롤이 AContentClass 인 첫 탭을 찾습니다.
    ///   패널 기반 싱글톤 탭(notes/library/snippet 등) 검색에 사용. 없으면 nil.
    /// </summary>
    function FindTabByContent(AContentClass: TClass): TPageTabSheet;

    /// <summary>
    ///   GetTabId 가 AId 와 일치하는 첫 탭을 찾습니다. 없으면 nil.
    ///   핸드오프 추적(쿼리 ↔ 노트북) 등 GUID 기반 역참조용.
    /// </summary>
    function FindTabById(const AId: string): TPageTabSheet;

    /// <summary>
    ///   탭 위치 변경 (드래그 외에도 프로그램적 정렬·인접 배치에 사용).
    /// </summary>
    procedure MoveTab(AFromIndex, AToIndex: Integer);

    /// <summary>
    ///   predicate 매칭 첫 탭을 활성화. 매칭되었으면 True.
    /// </summary>
    function ActivateFirstTab(AMatch: TFunc<TPageTabSheet, Boolean>): Boolean;

    /// <summary>탭 바를 왼쪽으로 더 밀 수 있는지(왼쪽에 가려진 탭이 있는지).</summary>
    function CanScrollLeft: Boolean;
    /// <summary>탭 바를 오른쪽으로 더 밀 수 있는지(오른쪽에 가려진 탭이 있는지).</summary>
    function CanScrollRight: Boolean;
    /// <summary>탭 바를 왼쪽으로 한 칸 스크롤합니다. 더 갈 수 없으면 아무 일도 하지 않습니다.</summary>
    procedure ScrollTabsLeft;
    /// <summary>탭 바를 오른쪽으로 한 칸 스크롤합니다. 더 갈 수 없으면 아무 일도 하지 않습니다.</summary>
    procedure ScrollTabsRight;

    /// <summary>
    ///   이미 생성된 탭 시트를 등록합니다.
    /// </summary>
    /// <param name="ASheet">
    ///   등록할 탭 시트 인스턴스
    /// </param>
    /// <param name="ACaption">
    ///   탭 제목
    /// </param>
    /// <returns>
    ///   등록된 탭 시트
    /// </returns>
    function AddTabSheet(ASheet: TPageTabSheet; const ACaption: string): TPageTabSheet;
    /// <summary>
    ///   탭을 <b>해제하지 않고</b> 이 컨트롤에서 빼냅니다 — 다른 페이지 컨트롤로 옮길 때 씁니다.
    /// </summary>
    /// <param name="ATab">빼낼 탭.</param>
    /// <returns>이 컨트롤의 탭이었으면 True. 아니면 아무것도 하지 않고 False.</returns>
    /// <remarks>
    ///   닫기 판정(<c>CanClose</c>·<c>OnBeforeTabClose</c>·<c>OnTabClose</c>)을 거치지 않습니다 — 닫는 것이 아니라
    ///   옮기는 것입니다. 남은 탭 중 하나를 활성으로 세우고 <c>OnTabChange</c> 를 냅니다(남은 탭이 없으면 -1).
    ///   빼낸 탭은 감춰지고 <c>PageControl</c> 은 nil 이 되며 <c>Parent</c> 는 그대로입니다 — 곧
    ///   <see cref="InsertTabSheet"/> 가 새 부모를 줍니다. 주의: 부모가 바뀌면 VCL 이 창 핸들을 다시 만듭니다.
    /// </remarks>
    function ExtractTabSheet(ATab: TPageTabSheet): Boolean;
    /// <summary>
    ///   이미 만든 탭을 <paramref name="AIndex"/> 자리에 꽂습니다. 다른 페이지 컨트롤의 탭이면 거기서 먼저 빼냅니다.
    /// </summary>
    /// <param name="ATab">꽂을 탭.</param>
    /// <param name="AIndex">자리. 범위 밖(-1 포함)이면 끝. 비고정 탭은 고정 탭 구간 뒤로 당겨집니다.</param>
    /// <param name="AActivate">True 면 활성으로 세웁니다. 이 컨트롤이 비어 있었으면 False 여도 활성이 됩니다.</param>
    /// <remarks>
    ///   <see cref="AddTabSheet"/> 와 달리 <b>제목을 건드리지 않습니다</b> — 옮기는 탭은 제 제목을 가지고 옵니다.
    ///   같은 컨트롤의 탭이면 <see cref="MoveTab"/> 과 같습니다.
    /// </remarks>
    procedure InsertTabSheet(ATab: TPageTabSheet; AIndex: Integer; AActivate: Boolean);

    /// <summary>
    ///   우측 도구모음에 아이템을 추가합니다.
    /// </summary>
    /// <param name="AIconText">
    ///   아이콘 문자 (유니코드)
    /// </param>
    /// <param name="AKind">
    ///   아이템 종류 (버튼 / 스플릿 버튼)
    /// </param>
    /// <returns>
    ///   생성된 도구모음 아이템
    /// </returns>
    function AddToolbarItem(const AIconText: string;
      AKind: TToolbarItemKind = tikButton): TToolbarItem;

    /// <summary>
    ///   테마 변경을 적용합니다.
    /// </summary>
    procedure ApplyTheme; override;

    /// <summary>
    ///   지정 인덱스의 탭을 닫습니다.
    /// </summary>
    /// <param name="AIndex">
    ///   탭 인덱스
    /// </param>
    procedure CloseTab(AIndex: Integer); virtual;

    /// <summary>탭을 <b>전부</b> 닫습니다. 고정 탭·<c>CanClose=False</c> 탭·
    ///   <c>OnBeforeTabClose</c> 가 거부한 탭만 남습니다.
    ///   <para>컨텍스트 메뉴 '모두 닫기'와 앱 메인메뉴가 공유하는 진입점입니다.</para></summary>
    /// <remarks>
    ///   주의: <b>마지막 한 장도 닫는다.</b> 빈 탭바를 다루는 것은 <b>호출자의 몫</b>이다 —
    ///   탭의 × 로 마지막 한 장을 닫아도 어차피 빈 상태가 되므로 호출자는 이미 그 상태를
    ///   다루고 있어야 한다. 이름이 「모두 닫기」인데 하나가 남으면 사용자는 결함으로 겪는다.
    ///   <para>비었을 때는 <c>OnTabChange(-1)</c> 이 온다 — 호출자는 그것으로 빈 화면을 그린다.</para>
    /// </remarks>
    procedure CloseAllTabs; virtual;
    /// <summary><c>AKeepIndex</c> 하나만 남기고 나머지를 닫습니다(닫기 가능한 것만).</summary>
    /// <param name="AKeepIndex">남길 탭 인덱스.</param>
    procedure CloseOtherTabs(AKeepIndex: Integer); virtual;
    /// <summary><c>AFromIndex</c> 의 오른쪽 탭들을 닫습니다(닫기 가능한 것만).</summary>
    /// <param name="AFromIndex">기준 탭 인덱스. 이 탭 자신은 닫지 않습니다.</param>
    procedure CloseTabsToRight(AFromIndex: Integer); virtual;

    /// <summary>
    ///   탭 고정/해제를 토글합니다. 고정 시 왼쪽으로 이동.
    /// </summary>
    procedure PinTab(AIndex: Integer; APin: Boolean); virtual;

  published
    { 주의: 도메인 프로퍼티를 published 로 노출한다 — public 이면 탭 스타일·위치·크기를
      디자이너에서 만질 수 없고, .dfm 에 적으면 폼 로드가 통째로 실패한다.
      스트리밍 불가한 것(TabCount 읽기전용·Tabs 인덱스드·ToolbarItems 제네릭 리스트)은
      아래 public 에 남긴다. }

    /// <summary>
    ///   키보드 포커스를 활성 탭에 <b>점선으로 표시할지</b>. 기본 <c>False</c>.
    /// </summary>
    /// <remarks>
    ///   주의: <b>기본이 꺼짐이다</b>. 활성 탭은 이미 색과 굵기로 또렷이
    ///   구분되는데 그 위에 점선을 얹으면, 탭을 <b>마우스로 한 번 누른 뒤로 계속 남아</b>
    ///   지저분해 보인다. 마우스로 쓰는 자리가 대부분이라 꺼 두는 편이 맞다.
    ///   <para>키보드만으로 쓰는 화면에서는 켜십시오 — 어디서 <c>←</c>·<c>→</c> 가
    ///   출발하는지 보여 준다.</para>
    /// </remarks>
    property ShowFocusRect: Boolean read FShowFocusRect write SetShowFocusRect default False;
    /// <summary>활성 탭의 강조 표시(액센트)를 그릴지. 기본 True.</summary>
    /// <remarks>편집 영역을 여러 그룹으로 나눈 앱이 <b>지금 입력을 받는 그룹</b>만 강조하도록 끌 수 있게 둡니다.
    ///   끄더라도 활성 탭의 배경·글자 굵기는 그대로라 그 그룹 안에서 어느 탭이 앞인지는 보입니다.</remarks>
    property ShowActiveAccent: Boolean read FShowActiveAccent write SetShowActiveAccent default True;

    /// <summary>
    ///   지금 열려 있는 페이지. 표준 <c>TPageControl.ActivePage</c> 와 같은 자리입니다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="ActiveTabIndex"/> 와 같은 것을 가리키는 두 얼굴이다 — 이쪽은
    ///   <b>참조</b>라 폼 파일이 탭을 이름으로 지목할 수 있고, 저쪽은 <b>번호</b>라
    ///   코드에서 다루기 쉽다.
    ///   <para>폼을 읽는 중에는 탭이 아직 목록에 편입되기 전이라 값을 <b>미뤄 두었다가</b>
    ///   <c>Loaded</c> 에서 적용한다 — 그러지 않으면 스트리밍 순서에 따라 조용히 무시된다.</para>
    /// </remarks>
    property ActivePage: TPageTabSheet read GetActivePage write SetActivePage;
    /// <summary>
    ///   지금 열려 있는 페이지의 번호. <see cref="ActiveTabIndex"/> 와 같은 것입니다.
    /// </summary>
    /// <remarks>주의: 표준 <c>TPageControl.TabIndex</c> 와 같은 자리다 — 옮겨 온 코드를 위해 둔다.</remarks>
    property TabIndex: Integer read FActiveTabIndex write SetActiveTabIndex stored False;
    /// <summary>지금 열려 있는 페이지의 번호(0부터). 페이지가 없으면 -1.</summary>
    property ActiveTabIndex: Integer read FActiveTabIndex write SetActiveTabIndex default -1;
    /// <summary>
    ///   활성 탭 배경색. <c>clNone</c>(기본)이면 <b>페이지 배경과 같은 색</b>을 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 활성 탭이 본문과 같은 색이어야 둘이 이어져 보인다(탭 바 아래 구분선은 활성 탭
    ///   구간에서 이미 끊긴다). 기본값이 '페이지 배경 따라가기' 인 이유다 — 테마 토큰
    ///   <c>tab.active</c> 를 그대로 쓰면 앱이 <c>Color</c> 를 바꿨을 때 둘이 갈라진다.
    /// </remarks>
    property ActiveTabColor: TColor read FActiveTabColor write SetActiveTabColor default clNone;
    /// <summary>
    ///   비활성 탭 배경색. <c>clNone</c>(기본)이면 테마(<c>tab.bar</c>)를 따릅니다.
    /// </summary>
    property InactiveTabColor: TColor read FInactiveTabColor write SetInactiveTabColor default clNone;
    /// <summary>
    ///   옵션 집합 (탭 드래그 허용 등)
    /// </summary>
    property Options: TPageControlOptions read FOptions write FOptions default [pcoAllowTabDrag];
    /// <summary>탭 ImageIndex 로 아이콘을 그릴 SVG 이미지 리스트.</summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>
    ///   새 탭 [+] 버튼의 활성 상태. False 면 버튼이 흐리게 표시되고 클릭이 무시됩니다. 기본값: True.
    /// </summary>
    property AddButtonEnabled: Boolean read FAddButtonEnabled write SetAddButtonEnabled default True;
    /// <summary>
    ///   탭 우측에 새 탭 [+] 버튼을 표시합니다. 기본값: False.
    ///   <para>tsCompact 스타일에서는 이 옵션과 무관하게 [+] 버튼을 두지 않습니다(폼 에디터형 고정 탭).</para>
    /// </summary>
    /// <remarks>
    ///   주의: <b>이 프로퍼티 하나가 보이기를 정합니다.</b> <see cref="OnAddTabClick"/> 이 비어
    ///   있어도 버튼은 나오며, 누르면 아무 일도 하지 않습니다 — 표준 VCL 버튼과 같습니다.
    ///   핸들러 유무까지 보면 켜는 스위치가 둘이 되어 켠 쪽이 원인을 찾지 못합니다.
    ///   대신 기본값을 False 로 두어 켜 달라고 한 곳에만 생깁니다.
    /// </remarks>
    property ShowAddButton: Boolean read FShowAddButton write SetShowAddButton default False;
    /// <summary>
    ///   탭 바 <b>왼쪽 끝에 고정</b>된 드롭다운 버튼. 누르면 열려 있는 탭 목록이 펼쳐지고,
    ///   고르면 그 탭으로 옮겨 갑니다. 기본값 <c>False</c> — 켜 달라고 한 곳에만 생깁니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>스크롤과 무관하게 늘 같은 자리</b>입니다. 탭이 밀려도 버튼은 움직이지 않으므로,
    ///   탭이 많아 원하는 것이 화면 밖으로 나가 있을 때 <b>스크롤하지 않고</b> 찾아갈 수 있습니다.
    ///   <para>목록은 탭마다 두 줄로 그립니다 — 제목과, 그 아래 작게 파일 경로. 경로는
    ///   <see cref="Vcl.TabDocument.ITabDocument"/> 의 <c>FilePath</c> 에서 옵니다.
    ///   탭 시트가 그 인터페이스를 구현하지 않거나 경로가 비면 <b>제목 한 줄</b>로 나옵니다 —
    ///   그래서 파일과 무관한 페이지 컨트롤에도 그대로 쓸 수 있습니다.</para>
    /// </remarks>
    property ShowTabListButton: Boolean read FShowTabListButton write SetShowTabListButton default False;
    /// <summary>목록 버튼을 탭이 넘칠 때만 보인다(기본 False — 늘 보인다). <see cref="ShowTabListButton"/> 이 켜져 있어야 한다.</summary>
    property TabListOnOverflow: Boolean read FTabListOnOverflow write SetTabListOnOverflow default False;
    /// <summary>
    ///   탭 목록에서 <b>몇 개마다</b> 점선 구분선을 넣을지. 기본 5. <c>0</c> 이면 넣지 않습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 긴 목록에서 <b>눈이 자리를 잃지 않게</b> 하는 장치입니다 — 다섯 줄마다 선이 있으면
    ///   「위에서 일곱 번째」를 세지 않고 찾습니다. 악보의 마디줄과 같은 노릇입니다.
    ///   <para>보이는 탭만 셉니다(<c>TabVisible</c> 이 False 인 탭은 목록에 없으므로 세지도
    ///   않습니다). 목록 맨 끝의 「모두 닫기」 앞 구분선은 이것과 별개입니다.</para>
    /// </remarks>
    property TabListGroupSize: Integer read FTabListGroupSize write FTabListGroupSize default 5;
    /// <summary>
    ///   탭 줄의 <b>탭이 쓰고 남은 자리</b>에 앉힐 컨트롤. 검색 상자·필터 콤보 따위를
    ///   탭과 같은 줄에 두고 싶을 때 씁니다. 지정하면 <c>Parent</c> 를 이 컨트롤로 바꿉니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>세로는 <u>탭 줄 안</u>에 가운데로 앉힙니다 — 높이는 그대로 둡니다.</b> 줄보다
    ///   크면 줄 높이로 줄여 앉히므로, 컨트롤 쪽 높이를 미리 맞춰 두면 그대로 나옵니다.
    ///   <para>주의: <b>가로는 <see cref="HeaderControlWidth"/> 가 정합니다</b> — 0 이면 남은 자리를
    ///   전부 씁니다(탭이 늘면 좁아지고, 자리가 없으면 감춰집니다). 0 보다 크면 <b>그만큼을
    ///   탭에게서 미리 떼어</b> 두므로 탭이 아무리 많아도 폭이 보장됩니다. 검색 상자처럼
    ///   <b>늘 보여야 하는 것</b>은 0 을 쓰지 마십시오.</para>
    ///   <para>주의: <b>도구모음 아이템(<see cref="ToolbarItems"/>)보다 왼쪽</b>입니다 — 그쪽은
    ///   그려지는 아이템이고 이것은 진짜 컨트롤이라, 겹치지 않게 자리를 나눕니다.</para>
    ///   <para>주의: 멀티라인(<c>MultiLine</c>)에서는 <b>첫 행</b>에 앉습니다.</para>
    /// </remarks>
    property HeaderControl: TControl read FHeaderControl write SetHeaderControl;
    /// <summary>
    ///   <see cref="HeaderControl"/> 의 폭(96DPI 기준 논리값). <b>0(기본)이면 남은 자리를 전부</b>.
    /// </summary>
    /// <remarks>주의: 0 보다 크면 그 폭을 탭에게서 미리 떼어 둔다 — 탭이 넘쳐도 컨트롤이 사라지지
    ///   않는다. 0 은 「자리가 남으면 쓴다」라 탭이 늘면 조용히 사라진다.</remarks>
    property HeaderControlWidth: Integer read FHeaderControlWidth write SetHeaderControlWidth default 0;
    /// <summary>
    ///   탭 스크롤 화살표 버튼(‹ ›) 표시 방식. 기본 <c>tsbAuto</c> — 넘칠 때만 그린다.
    ///   <c>tsbAlways</c> 는 늘 자리를 차지하고 불가 방향을 알파 0.25 로 흐리게 그리며,
    ///   <c>tsbNever</c> 는 아예 그리지 않는다(휠·키보드로만 스크롤).
    /// </summary>
    /// <remarks>
    ///   주의: 기본이 <c>tsbAuto</c> 라 <b>탭이 넘칠 때만</b> 그립니다. <c>tsbAlways</c> 면
    ///   다이얼로그의 두세 개짜리 탭 옆에도 회색 ‹ › 가 늘 자리를 차지해 <b>"누를 수 없는 버튼"</b>
    ///   으로 보입니다. 문서 탭은 넘치는 순간 자동으로 나타납니다.
    /// </remarks>
    property ScrollButtonMode: TTabScrollButtonMode read FScrollButtonMode write SetScrollButtonMode default tsbAuto;
    /// <summary>탭이 한 줄에 다 안 들어가면 <b>여러 줄로 접어</b> 전부 보인다.</summary>
    /// <remarks>
    ///   <para>주의: <b>켜면 좌우 스크롤 버튼(&lt; &gt;)이 사라진다.</b> 접어서 다 보이는데
    ///   넘길 것이 없기 때문이다 — 자리도 잡지 않으므로 그만큼 탭이 넓어진다.
    ///   <c>ScrollButtonMode</c> 를 무엇으로 두든 멀티라인이 이긴다.</para>
    ///
    ///   <para>주의: 탭 바 높이가 <b>행 수만큼 늘어난다</b>. 콘텐츠 영역이 그만큼 줄어드니,
    ///   높이가 빠듯한 폼에서는 탭 캡션이 길어질 때 내용이 밀린다.</para>
    ///
    ///   <para>주의: 행 순서는 <b>탭 순서 그대로</b>다. VCL <c>TPageControl</c> 은 활성 탭이 든
    ///   행을 콘텐츠 쪽으로 끌어오는데, 그러면 탭을 고를 때마다 행이 통째로 움직여
    ///   방금 누른 탭이 다른 자리로 뛴다. 여기서는 그렇게 하지 않는다.</para>
    /// </remarks>
    property MultiLine: Boolean read FMultiLine write SetMultiLine default False;
    /// <summary>
    ///   콘텐츠(페이지) 영역에 테두리를 그립니다. 탭 바를 고려해 탭 바 아래(tpTop) 영역만
    ///   감싸며, 크롬 탭 계열(tsRounded/tsLine/tsTrapezoid/tsCompact)에서는 활성 탭이 콘텐츠와
    ///   이어지도록 탭 인접 변을 <b>활성 탭 구간에서 끊습니다</b>. 색은
    ///   <see cref="BorderColor"/>(clNone 이면 테마 'border'). 기본값: False.
    /// </summary>
    /// <remarks>
    ///   주의: 탭 아래에 가로선이 <b>통째로</b> 보인다면 이 코드가 아니라 <b>안에 넣은 컨트롤의
    ///   테두리</b>를 먼저 의심한다 — 목록·메모의 윗변이 딱 그 자리에 온다.
    /// </remarks>
    property ShowBorder: Boolean read FShowBorder write SetShowBorder default False;
    /// <summary>
    ///   활성 페이지의 <b>자식 배치 영역</b> 안쪽 여백(96DPI 논리 px). 기본 0 = 여백 없음.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="TabPadding"/> 과 다른 것이다 — 그쪽은 <b>탭 라벨</b> 좌우 여백이고,
    ///   이것은 <b>페이지 콘텐츠</b>가 테두리·탭바에서 얼마나 떨어질지다. 자식을 넣을 때마다
    ///   Margins 를 주지 않아도 되게 한다(리뷰 221).
    ///   <para>변별로 주려면 <c>ContentPadding.Left</c> 처럼 그 변만 지정한다(−1 = All 을 따름).</para>
    /// </remarks>
    property ContentPadding: TPadding read FContentPadding write SetContentPadding;
    /// <summary>
    ///   <b>콘텐츠 테두리</b>에서 그릴 변(집합). 빈 집합(기본)이면 사방 모두 — 종전 동작.
    /// </summary>
    /// <remarks>
    ///   주의: 베이스의 <see cref="BorderEdges"/> 와 <b>다른 것</b>이다. 그쪽은 <b>컨트롤 바깥</b>
    ///   테두리이고, 이것은 <see cref="ShowBorder"/> 가 그리는 <b>페이지 영역</b> 테두리다.
    ///   탭 바가 한 변을 차지하므로 둘을 합칠 수 없어 따로 둔다(리뷰 220).
    ///   <para>자식 배치 인셋도 함께 따라간다 — 그리지 않는 변은 인셋도 하지 않는다.
    ///   두 곳이 어긋나면 테두리가 자식에 가리거나 빈 틈이 생긴다.</para>
    /// </remarks>
    property ContentBorderEdges: TBorderEdges read FContentBorderEdges write SetContentBorderEdges default [];
    /// <summary>
    ///   <see cref="ShowBorder"/> 테두리 색. clNone(기본)이면 테마 토큰 'border' 를 사용합니다.
    /// </summary>
    property BorderColor: TColor read FBorderColor write SetBorderColor default clNone;
    /// <summary>탭이 넘칠 때 좌우 스크롤 화살표를 표시할지.</summary>
    property ShowNavButtons: Boolean read FShowNavButtons write SetShowNavButtons default True;
    /// <summary>
    ///   네비 스크롤 버튼을 누르고 있으면 연속으로 스크롤합니다(auto-repeat). 기본값: True.
    /// </summary>
    property ScrollAutoRepeat: Boolean read FScrollAutoRepeat write FScrollAutoRepeat default True;
    /// <summary>
    ///   새 탭 [+] 버튼을 클릭하면 발생합니다. 이 핸들러가 할당되어야 버튼이 표시·동작합니다.
    /// </summary>
    property OnAddTabClick: TNotifyEvent read FOnAddTabClick write FOnAddTabClick;
    /// <summary>
    ///   탭 관련 옵션 (높이, 스타일, 위치, 패딩, 닫기 스타일 등)
    /// </summary>
    property TabOptions: TTabOptions read FTabOptions write SetTabOptions;
    /// <summary>
    ///   탭 <b>한 행</b>의 높이(96DPI 기준 논리값). 화면에서는 현재 배율만큼 커집니다.
    /// </summary>
    /// <remarks>
    ///   주의: 멀티라인이어도 이 값은 그대로다 — 읽기가 총높이를 돌려주면
    ///   <c>TabBarHeight := TabBarHeight</c> 한 번에 높이가 행 수만큼 <b>불어난다</b>.
    ///   주의: 같은 이유로 읽기도 <b>논리값</b>이다 — 화면 px 를 돌려주면 125% 에서 같은 대입이
    ///   높이를 1.25배씩 키운다. 바가 화면에서 실제로 차지하는 높이(px)는
    ///   <see cref="TabBarTotalHeight"/> 다.
    /// </remarks>
    property TabBarHeight: Integer read GetTabBarHeightSetting write SetTabBarHeight default 30;
    /// <summary>탭 한 줄의 높이 — 델파이의 이름이다. <see cref="TabBarHeight"/> 와 같은 값이고, 0 을 넣으면 기본 높이가 된다.</summary>
    /// <remarks>
    ///   저장할 때는 <c>TabBarHeight</c> 로만 적힌다. 폼 파일에 둘이 함께 있으면 적힌 순서와 무관하게
    ///   <c>TabBarHeight</c>(<c>TabOptions.BarHeight</c>)가 이긴다.
    /// </remarks>
    property TabHeight: Integer read GetTabBarHeightSetting write SetTabHeight stored False;
    /// <summary>
    ///   탭 하나의 고정 폭(96DPI 논리 px) — 델파이의 이름이다. <see cref="TabMinWidth"/> 와 <see cref="TabMaxWidth"/> 를 같은 값으로
    ///   둔다. 0 이면 글자에 맞춘다.
    /// </summary>
    /// <remarks>
    ///   저장할 때는 <c>TabMinWidth</c> 와 <c>TabMaxWidth</c> 로 적힌다. 폼 파일에 그 가운데 하나가 함께 있으면 적힌 순서와
    ///   무관하게 그것이 이기고, 없는 쪽만 이 값이 된다.
    /// </remarks>
    property TabWidth: Integer read GetFixedTabWidth write SetFixedTabWidth stored False;
    /// <summary>
    ///   탭 바 좌측에 표시할 보조 텍스트(상태 등). taTabRight 정렬 시 비는 좌측 영역에 그려진다.
    /// </summary>
    property TabBarText: string read FTabBarText write SetTabBarText;
    /// <summary>
    ///   탭 최대 너비 (0이면 제한 없음)
    /// </summary>
    property TabMaxWidth: Integer read GetTabMaxWidth write SetTabMaxWidth default 0;
    /// <summary>
    ///   탭 최소 너비
    /// </summary>
    property TabMinWidth: Integer read GetTabMinWidth write SetTabMinWidth default 0;
    /// <summary>
    ///   탭 좌우 패딩
    /// </summary>
    property TabPadding: Integer read GetTabPadding write SetTabPadding default 14;
    /// <summary>탭을 바의 어느 쪽부터 채울지(기본 왼쪽).</summary>
    property TabAlignment: TTabAlignment read GetTabAlignment write SetTabAlignment default taTabLeft;
    /// <summary>첫 탭이 시작하는 쪽의 여백(px). 기본 8.
    ///   <b>정렬 방향을 따른다</b> — 좌측 정렬(taTabLeft)이면 왼쪽 여백, 우측 정렬(taTabRight)이면
    ///   오른쪽 여백. 그래서 우측 배치 시 마지막(오른쪽 끝) 탭이 가장자리에 딱 붙지 않는다.</summary>
    property TabMarginStart: Integer read GetTabMarginStart write SetTabMarginStart default 8;
    /// <summary>
    ///   탭바 위치(tpTop·tpBottom·tpLeft·tpRight)
    /// </summary>
    /// <remarks>
    ///   주의: 왼쪽·오른쪽은 <b>위쪽 탭 줄을 그대로 돌려</b> 그린다 — 모양·간격·스크롤 단추가 위쪽과 같고
    ///   방향만 다르다. 탭 줄에 얹은 실제 컨트롤(<see cref="HeaderControl"/>)은 돌릴 수 없어
    ///   세로 띠에서는 감춘다.
    /// </remarks>
    property TabPosition: TTabPosition read GetTabPosition write SetTabPosition default tpTop;
    /// <summary>
    ///   탭 렌더링 스타일
    /// </summary>
    property TabStyle: TTabStyle read GetTabStyle write SetTabStyle default tsLine;
    /// <summary>
    ///   탭 닫기 버튼 표시 스타일
    /// </summary>
    property TabCloseStyle: TTabCloseStyle read GetTabCloseStyle write SetTabCloseStyle default tcsNone;
  public
    { 스트리밍 불가 — 런타임 전용. }
    /// <summary>페이지 수.</summary>
    property TabCount: Integer read GetTabCount;
    /// <summary>페이지 수. <see cref="TabCount"/> 와 같습니다(표준 <c>TPageControl.PageCount</c> 자리).</summary>
    property PageCount: Integer read GetTabCount;
    /// <summary>
    ///   탭 시트 배열 접근
    /// </summary>
    property Tabs[AIndex: Integer]: TPageTabSheet read GetTab;
    /// <summary>
    ///   인덱스로 페이지에 접근합니다. <see cref="Tabs"/> 와 같은 것을 가리키는 다른 이름입니다.
    /// </summary>
    /// <remarks>
    ///   주의: 표준 <c>TPageControl.Pages</c> 와 같은 자리다 — 이 이름으로 쓰던 코드를 그대로
    ///   옮길 수 있게 둔다. 새 코드는 <see cref="Tabs"/> 쪽을 쓴다(탭 막대와 페이지가
    ///   같은 것임을 이름이 드러낸다).
    /// </remarks>
    property Pages[AIndex: Integer]: TPageTabSheet read GetTab;

    /// <summary>
    ///   탭 순서·고정·표시 여부와 활성 탭을 JSON 한 덩어리로 담아 돌려줍니다.
    /// </summary>
    /// <returns><see cref="LoadLayout"/> 에 그대로 되돌려 줄 수 있는 JSON. 설정 파일에 담아 두는 용도입니다.</returns>
    /// <remarks>
    ///   주의: 탭을 <b>캡션으로 식별하지 않습니다</b> — 번역되면 짝이 깨져 배치가 조용히 사라집니다.
    ///   식별자는 <see cref="TPageTabSheet.GetTabId"/>(파생이 GUID 등을 돌려주는 경우)를 먼저 쓰고,
    ///   비어 있으면 컴포넌트 <c>Name</c> 을 씁니다. <b>둘 다 없는 탭은 저장에서 빠집니다</b>
    ///   (되돌릴 때 어느 탭인지 가릴 수 없으므로 저장해도 쓸 수 없습니다).
    /// </remarks>
    function  SaveLayout: string;
    /// <summary>
    ///   <see cref="SaveLayout"/> 이 만든 JSON 을 읽어 탭 순서·고정·표시·활성 탭을 되돌립니다.
    /// </summary>
    /// <param name="AJson">저장해 둔 JSON. 빈 문자열이거나 형식이 맞지 않으면 아무 일도 하지 않습니다.</param>
    /// <remarks>
    ///   JSON 에 있지만 지금 없는 탭은 건너뜁니다. 반대로 <b>JSON 에 없는 탭은 지우지 않고</b>
    ///   저장된 탭들 뒤로 밀립니다 — 새 버전에서 늘어난 탭이 사라지지 않게 하기 위함입니다.
    /// </remarks>
    procedure LoadLayout(const AJson: string);

    /// <summary>모든 탭의 폭 합계(px). 탭 사이 간격은 포함하지 않는다.</summary>
    /// <remarks>
    ///   주의: <c>TabsAreaWidth</c> 와 함께 "탭이 다 들어가는가" 를 밖에서 확인하라고 연
    ///   값이다. 탭 폭은 캡션·아이콘·닫기 버튼·최소폭이 함께 정하고 <b>한 번 재서
    ///   캐시</b>되므로, 옵션을 탭 추가 <b>뒤에</b> 바꾸면 조용히 반영되지 않는다 —
    ///   그 실수를 자동 검사로 잡을 수 있게 하려고 노출한다.
    /// </remarks>
    property TabsTotalWidth: Integer read GetTotalTabsWidth;
    /// <summary>탭이 놓일 수 있는 가로 폭(px). 좌우 버튼·도구모음 영역을 뺀 값이다.</summary>
    property TabsAreaWidth: Integer read GetTabsAreaWidth;
    /// <summary>
    ///   좌우 넘김 버튼이 지금 켜져 있는지. 탭이 영역에 다 들어가면 <c>False</c>다.
    /// </summary>
    /// <remarks>
    ///   주의: 탭 넷짜리 대화상자에 넘김 버튼이 뜨는 것은 <b>폭 설정이 잘못됐다는 신호</b>다.
    ///   사람이 매번 눈으로 볼 일이 아니라 검사로 막을 일이다.
    /// </remarks>
    property NavButtonsVisible: Boolean read NavButtonsActive;
    /// <summary>
    ///   도구모음 아이템 목록
    /// </summary>
    property ToolbarItems: TToolbarItems read FToolbarItems write SetToolbarItems;
    /// <summary>탭 우클릭 메뉴. 앱은 여기에 제 항목을 <b>한 번</b> 더합니다.</summary>
    /// <remarks>주의: 켜짐은 항목의 <c>OnUpdate</c> 로 맞춥니다 — 팝업이 뜨기 직전에 불립니다.
    ///   메뉴가 가리키는 탭은 <see cref="ContextTabIndex"/> 입니다.</remarks>
    property TabMenu: TPopupMenu read FContextMenu;
    /// <summary>탭 우클릭 메뉴가 가리키는 탭 인덱스. 없으면 -1.</summary>
    /// <remarks>주의: 메뉴 항목을 누른 처리 안에서 읽습니다. 그 사이 탭이 빠졌으면 -1 이거나 범위 밖일 수 있으니
    ///   확인하고 씁니다.</remarks>
    property ContextTabIndex: Integer read FContextTabIndex;

  published
    /// <summary>
    ///   탭 닫기 전 이벤트. <c>AAllow</c> 를 False 로 설정하면 닫기를 취소합니다.
    /// </summary>
    property OnBeforeTabClose: TBeforeTabCloseEvent read FOnBeforeTabClose write FOnBeforeTabClose;
    /// <summary>
    ///   Direct2D 로 탭을 직접 그리는 이벤트. 탭마다 기본 렌더 직전 호출됩니다. ADone := True 로 설정하면
    ///   기본 렌더를 생략하고 사용자 그림만 적용됩니다. <see cref="TTabDrawEvent"/> 참조.
    /// </summary>
    property OnPaintTab: TTabDrawEvent read FOnPaintTab write FOnPaintTab;
    /// <summary>탭을 앱이 GDI 로 그린다. <see cref="OnDrawTab"/> 이 보이는 탭마다 불린다.</summary>
    /// <remarks>주의: 탭의 글·아이콘·닫기 단추까지 모두 앱의 몫이고, 닫기 단추가 있으면 그 자리는 그대로 눌린다.
    ///   끄는 동안 커서를 따라가는 그림은 보통 탭이다.</remarks>
    property OwnerDraw;
    /// <summary><c>Control</c> 이 이 페이지 컨트롤이다 — <c>(Control as TPageControl).Pages[TabIndex].Caption</c>.</summary>
    property OnDrawTab;
    /// <summary>
    ///   탭 hover 미리보기 내용 콜백. TabOptions.ShowPreview 가 켜져 있을 때 사용.
    ///   제목/푸터/썸네일을 채웁니다. <see cref="TTabPreviewEvent"/> 참조.
    /// </summary>
    property OnTabPreview: TTabPreviewEvent read FOnTabPreview write FOnTabPreview;
    /// <summary>
    ///   탭을 바 밖으로 드래그해 분리(tear-off)할 때 발생. pcoAllowTabDetach 옵션 필요.
    ///   <see cref="TTabDetachEvent"/> 참조.
    /// </summary>
    property OnTabDetach: TTabDetachEvent read FOnTabDetach write FOnTabDetach;
    /// <summary>
    ///   탭을 끄는 동안 마우스가 움직일 때마다 발생합니다. pcoAllowTabDetach 옵션 필요.
    ///   <see cref="TTabDragMoveEvent"/> 참조.
    /// </summary>
    property OnTabDragMove: TTabDragMoveEvent read FOnTabDragMove write FOnTabDragMove;
    /// <summary>
    ///   탭 끌기가 끝났을 때(놓았을 때) 발생합니다 — <see cref="OnTabDetach"/> 보다 <b>먼저</b> 옵니다.
    /// </summary>
    /// <remarks>OnTabDragMove 로 띄운 「놓일 자리」 표시를 여기서 걷습니다.</remarks>
    property OnTabDragEnd: TNotifyEvent read FOnTabDragEnd write FOnTabDragEnd;
    /// <summary>
    ///   활성 탭이 바뀐 <b>뒤</b>에 발생합니다. <see cref="ActiveTabIndex"/> 는 이미 새 값입니다.
    /// </summary>
    /// <remarks>
    ///   폼 밖(창을 함수 하나로 짓는 다이얼로그 도우미 등)에서 람다로 받으려면
    ///   <c>OnTabChange := MapEvent(LPages, procedure(Sender: TObject; AIndex: Integer) ...)</c>.
    /// </remarks>
    property OnTabChange: TPageTabChangeEvent read FOnTabChange write FOnTabChange;
    /// <summary>사용자가 다른 탭으로 옮기기 <b>직전</b>(마우스·글쇠·접근성). <c>AAllowChange := False</c> 로 막는다.</summary>
    /// <remarks>아직 옛 탭이 골라져 있다 — 입력을 검사하기 좋은 자리다. 코드로 옮길 때는 발생하지 않는다(델파이와 같다).</remarks>
    property OnChanging;
    /// <summary>
    ///   <b>사용자가</b> 다른 탭으로 옮긴 뒤(마우스·글쇠·접근성) — 델파이 <c>TPageControl.OnChange</c>. 코드로 옮길 때는 발생하지 않는다.
    /// </summary>
    /// <remarks>누가 옮기든 받으려면 <see cref="OnTabChange"/> 다 — 둘 다 달면 그쪽이 먼저 온다(시트가 보이기 전). 이 이벤트가 올 때는 새 시트가 보인다.</remarks>
    property OnChange;

    /// <summary>
    ///   임의 탭의 Modified 가 변경되면 발생. Sender = TPageTabSheet 인스턴스.
    ///   활성 탭 + 모든 탭에서 발화 — 활성탭 필터링은 핸들러 책임.
    ///   용도: cmd.save / cmd.save_all 활성/비활성 자동 갱신.
    /// </summary>
    property OnTabModifiedChanged: TNotifyEvent read FOnTabModifiedChanged write FOnTabModifiedChanged;
    /// <summary>
    ///   탭 닫기 시 이벤트
    /// </summary>
    property OnTabClose: TPageTabChangeEvent read FOnTabClose write FOnTabClose;

    property Align;
    property AlignWithMargins;
    /// <summary>본문 배경색. 테마가 정하는 색 그대로면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    property Color stored IsColorStored;
    property Height;
    property Margins;
    /// <summary>탭바가 키로 탭을 바꾸므로 기본으로 탭 정지점이다.</summary>
    property TabStop default True;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Json,
  System.JsonHelpers,
  Vcl.BitmapRaster,   { FillBitmap32 — GDI 없이 DIB 단색 채우기 }
  Vcl.FormFile,       { IsAlsoSetByFormFile }
  Vcl.ButtonRender,   { DrawDropChevronAt — 드롭다운 꺾쇠 공용 글리프 }
  System.CrashReport,
  System.Lang,
  System.Log,
  Vcl.Style,
  Vcl.Svg,
  System.Utils;
{$ENDREGION}

const
  { 드래그 고스트 — per-pixel alpha 위에 얹는 전체 불투명도. }
  DRAG_GHOST_OPACITY = 220;
  { detach 미리보기 고스트의 최대 크기(96DPI 논리값). 비율은 유지한다. }
  DETACH_PREVIEW_MAXW = 240;
  DETACH_PREVIEW_MAXH = 160;

  TAB_BAR_H       = 30;
  { 주의: 기본값은 <b>다이얼로그(속성 페이지)</b> 기준이다 — 페이지 컨트롤 사용처의 다수가
    설정/편집 대화상자이고, 그쪽은 캡션에 맞는 아담한 탭이 맞다. 문서 탭(셸의 열린
    문서, 지노그램 문서 등)은 넓은 탭·닫기 버튼을 <b>직접 켠다</b>(TabMinWidth·
    TabPadding·TabCloseStyle). 반대로 두면 문서용 기본값(닫기 ×·넓은 폭)이 모든 대화상자
    탭에 상속되어, 대화상자마다 기본값을 되끄게 된다. }
  TAB_H_PADDING   = 14;
  TAB_COLOR_TAG_W = 14;  { 색상 태그 원이 있을 때 왼쪽 추가 여백 }
  TAB_ICON_SIZE   = 16;
  TAB_ICON_GAP    = 5;
  TAB_CLOSE_SIZE  = 16;
  { 닫기 버튼 글리프 우측 여백(탭 오른쪽 가장자리까지).
    주의: ×는 오른쪽에 붙인다. 16 처럼 <b>글리프 반지름(8)만큼</b> 더 밀면 눈에는 ×가 탭
    한가운데쯤에 떠 있는 것처럼 보인다. }
  TAB_CLOSE_MARGIN = 8;
  { 캡션과 닫기 버튼 사이 간격. 닫기 자리가 있는 탭은 오른쪽 여백(Padding) 대신 이 간격 + 버튼 + 오른쪽
    여백(TAB_CLOSE_MARGIN)을 잡는다 — 여백을 따로 더하면 ×의 자리와 여백이 겹으로 붙어 탭이 넓어진다. }
  TAB_CLOSE_GAP = 4;
  TAB_MIN_W      = 0;   { 0 = 캡션+패딩이 폭을 정한다(다이얼로그 기본) }
  { UIA 닫기 버튼 자식 요소의 Id 오프셋. 탭 아이템 Id(0..탭수-1)와 겹치지 않게 큰 값을 쓴다 —
    닫기 버튼 Id = UIA_CLOSE_ID_BASE + 탭인덱스. UIAElementInvoke 가 이 경계로 선택/닫기를 가른다. }
  UIA_CLOSE_ID_BASE = 100000;
  TAB_COMPACT_PAD = 8;    { [tsCompact] 텍스트 좌우 여백 — 좁은 폼 에디터형 탭 }
  TAB_MODIFIED_DOT = 6;   { Modified 표시 점 지름(96DPI 논리값) }
  TAB_MODIFIED_GAP = 5;   { 캡션과 표시 점 사이 간격(96DPI 논리값) }
  { 변경 표시 점의 <b>탭 왼쪽 가장자리</b>로부터의 거리(96DPI 논리값).
    주의: <b>점은 캡션을 따라다니지 않고 왼쪽에 바짝 붙는다</b>.
    캡션은 탭 한가운데 서므로, 점을 캡션 앞에 붙이면 <b>제목 길이에 따라 점의 x 가 탭마다
    달라진다</b> — 여러 탭을 훑으며 「어느 것이 안 저장됐나」를 읽기 어렵다. }
  TAB_MODIFIED_LEFT = 10;
  SCROLL_STEP    = 80;

  { 스크롤 버튼 연속 누르기(auto-repeat) }
  SCROLL_TIMER_ID    = 41;
  SCROLL_REPEAT_DELAY    = 350;   { 첫 반복까지 지연(ms) }
  SCROLL_REPEAT_INTERVAL = 70;    { 반복 간격(ms) }

  { 탭 hover 미리보기 }
  PREVIEW_TIMER_ID = 42;
  PREVIEW_DELAY    = 500;   { hover 후 미리보기 표시까지 지연(ms) }

  { WM_TAB_ACTION wParam }
  TAB_ACT_CLOSE        = 1;
  TAB_ACT_CLOSE_OTHERS = 2;
  TAB_ACT_CLOSE_RIGHT  = 3;
  TAB_ACT_CLOSE_ALL    = 4;
  TAB_ACT_ACTIVATE     = 5;

  BTN_DIAM       = 20;
  BTN_GAP        = 6;
  BTN_MARGIN     = 6;
  DIVIDER_WIDTH  = 12;
  SPLIT_ARROW_W  = 16;
  DRAG_THRESHOLD = 5;

{$REGION 'TTabPreviewWindow'}
{ 탭 hover 미리보기 창 — 비모달·NOACTIVATE 플로팅 창(툴팁류). 헤더(제목)+썸네일+푸터를 GDI 로 렌더. }

type
  TTabPreviewWindow = class(TCustomWinForm)
  private
    FImage: TBitmap;      // 표시할 내용 이미지 사본(소유). 창은 비율 유지해 축소 표시.
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure Paint; override;
  public
    constructor CreatePreview;
    destructor Destroy; override;
    /// <summary>미리보기를 띄운다. <paramref name="AAnchorRight"/> 면 AScreenX 가 창의 <b>오른쪽</b> 끝이다(오른쪽 탭 띠).</summary>
    procedure ShowImage(AScreenX, AScreenY: Integer; AImage: TBitmap; AAnchorRight: Boolean = False);
    procedure HidePreview;

    /// <summary>포커스를 줄 수 있을 때만 준다 — 받을 수 없는 상태면 조용히 넘어갑니다.</summary>
    /// <remarks>
    ///   주의: VCL <c>SetFocus</c> 는 숨김·비활성 상태에서 <c>EInvalidOperation</c> 을 던진다.
    ///   포커스는 편의 동작이라 실패가 예외일 이유가 없다.
    /// </remarks>
    procedure SetFocus; override;
  end;

constructor TTabPreviewWindow.CreatePreview;
begin
  inherited CreateNew(nil);

  { 주의: VCL 의 <c>CreateNew</c> 는 DPI 를 맞춰 주지 않는다. 아래 <c>Sc()</c> 와
    <c>ShowImage</c> 의 최대 크기가 <c>CurrentPPI</c> 를 쓰므로 여기서 맞춰 둔다. }
  ScaleForCurrentDPI;

  BorderStyle := bsNone;
  FormStyle := fsStayOnTop;
  Position := poDesigned;
  FImage := TBitmap.Create;   // 창이 소유하는 이미지 사본
  FImage.PixelFormat := pf32bit;
end;

destructor TTabPreviewWindow.Destroy;
begin
  FImage.Free;
  inherited;
end;

procedure TTabPreviewWindow.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TTabPreviewWindow.CreateParams(var AParams: TCreateParams);
begin
  inherited;
  AParams.Style := WS_POPUP;
  // NOACTIVATE — 포커스를 뺏지 않아 hover 중에도 부모 창이 활성 유지.
  AParams.ExStyle := WS_EX_TOOLWINDOW or WS_EX_TOPMOST or WS_EX_NOACTIVATE;
  AParams.WindowClass.Style := AParams.WindowClass.Style or CS_DROPSHADOW;
end;

procedure TTabPreviewWindow.ShowImage(AScreenX, AScreenY: Integer; AImage: TBitmap; AAnchorRight: Boolean);
const
  MAXW = 360;   // 미리보기 최대 폭
  MAXH = 260;   // 미리보기 최대 높이
  RADIUS = 12;  // 둥근 모서리 반경
begin
  if (AImage = nil) or (AImage.Width <= 0) or (AImage.Height <= 0) then
  begin
    Exit;
  end;

  FImage.Assign(AImage);   // 사본 보관 → 소비자 임시 비트맵 즉시 해제 가능

  { 주의: 상자 크기는 <b>96DPI 기준 논리값</b>이다. 올려 주지 않으면 고배율 화면에서
    미리보기만 손톱만 하게 나온다. }
  var LMaxW := MulDiv(MAXW, CurrentPPI, 96);
  var LMaxH := MulDiv(MAXH, CurrentPPI, 96);

  // 실제 가로x세로 비율 유지하며 최대 크기에 맞춰 축소(확대는 안 함).
  var LScale := Min(LMaxW / AImage.Width, LMaxH / AImage.Height);
  if LScale > 1.0 then
    LScale := 1.0;

  var LW := Round(AImage.Width * LScale);
  var LH := Round(AImage.Height * LScale);
  if LW < MulDiv(40, CurrentPPI, 96) then
    LW := MulDiv(40, CurrentPPI, 96);
  if LH < MulDiv(30, CurrentPPI, 96) then
    LH := MulDiv(30, CurrentPPI, 96);

  if AAnchorRight then
  begin
    Dec(AScreenX, LW);
  end;

  // 모니터 경계 클램프.
  var LMon := Screen.MonitorFromPoint(Point(AScreenX, AScreenY));
  if LMon <> nil then
  begin
    if AScreenX + LW > LMon.WorkareaRect.Right then
      AScreenX := LMon.WorkareaRect.Right - LW;
    if AScreenY + LH > LMon.WorkareaRect.Bottom then
      AScreenY := LMon.WorkareaRect.Bottom - LH;
    if AScreenX < LMon.WorkareaRect.Left then
      AScreenX := LMon.WorkareaRect.Left;
  end;

  if not HandleAllocated then
    HandleNeeded;

  SetBounds(AScreenX, AScreenY, LW, LH);
  // 둥근 모서리 — 창 리전을 라운드 사각형으로 클리핑(+1 은 우/하 경계 포함).
  { 주의: 모서리 반경도 논리값이다 — 안 올리면 고배율에서 모서리가 각지게 보인다. }
  var LRadius := MulDiv(RADIUS, CurrentPPI, 96);
  SetWindowRgn(Handle, CreateRoundRectRgn(0, 0, LW + 1, LH + 1, LRadius, LRadius), True);

  ShowWindow(Handle, SW_SHOWNOACTIVATE);
  Visible := True;
  Invalidate;
  Repaint;
end;

procedure TTabPreviewWindow.HidePreview;
begin
  if HandleAllocated then
    ShowWindow(Handle, SW_HIDE);
  Visible := False;
end;

procedure TTabPreviewWindow.Paint;
const
  RADIUS = 12;
begin
  { 정식 그리기 경로인 D2D 로 그린다 — 이 창은 TCustomWinForm 파생이라 BeginD2DPaint 가 없어
    창 DC 에 렌더타깃을 직접 붙인다. }
  var LD2D := TD2DCanvas.Create;
  try
    if not LD2D.BeginDraw(Canvas, ClientRect) then
    begin
      Exit;
    end;

    try
      { 내용 이미지를 창 전체에 비율 그대로 채운다(창 크기가 이미 비율 유지). }
      if (FImage <> nil) and (FImage.Width > 0) and (FImage.Height > 0) then
      begin
        { 주의: DrawBitmap 은 픽셀을 한 줄씩 옮기므로 큰 그림에는 비싸다. 여기 이미지는
          ShowImage 가 최대 360x260(96DPI 기준)으로 이미 줄여 둔 것이고, 미리보기 창은
          hover 동안 정적이라 다시 그릴 일이 드물어 그대로 그려도 된다. }
        LD2D.DrawBitmap(FImage, ClientRect);
      end;

      { 둥근 테두리 — GDI RoundRect 는 모서리가 계단진다.
        주의: 인자 순서는 (사각, 반경, 색, 알파, 두께)다. }
      var LRadius := MulDiv(RADIUS, CurrentPPI, 96);
      LD2D.DrawRoundRectOutline(ClientRect, LRadius, Theme('border'));
    finally
      LD2D.EndDraw;
    end;
  finally
    LD2D.Free;
  end;
end;

{$ENDREGION}

{$REGION 'TToolbarItem'}
constructor TToolbarItem.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
  FEnabled := True;
  FVisible := True;
  FKind := tikButton;
end;

procedure TToolbarItem.DoClick;
begin
  InvokeClick;
end;

function TToolbarItem.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  if FIconText <> '' then
  begin
    Result := FIconText;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TToolbarItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TToolbarItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TToolbarItem.SetIconText(const AValue: string);
begin
  if FIconText <> AValue then
  begin
    FIconText := AValue;
    Changed(False);
  end;
end;

procedure TToolbarItem.SetKind(AValue: TToolbarItemKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed(False);
  end;
end;

{ 빌려 쓰는 메뉴: 해제되면 도구모음이 통지를 받아 놓는다(TPageControl.Notification) }
procedure TToolbarItem.SetDropdownMenu(AValue: TPopupMenu);
begin
  FDropdownMenu := AValue;
  if Assigned(AValue) and Assigned(Collection) and (Collection.Owner is TComponent) then
  begin
    AValue.FreeNotification(TComponent(Collection.Owner));
  end;
end;

procedure TToolbarItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

{ TToolbarItems }

procedure TToolbarItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LOwner := GetOwner;
  if LOwner is TControl then
  begin
    TControl(LOwner).Invalidate;
  end;
end;

procedure TToolbarItem.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TToolbarItem.SetMinWidth(AValue: Integer);
begin
  if FMinWidth <> AValue then
  begin
    FMinWidth := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

constructor TToolbarItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TToolbarItem);
end;

function TToolbarItems.Add: TToolbarItem;
begin
  Result := TToolbarItem(inherited Add);
end;

function TToolbarItems.GetItem(AIndex: Integer): TToolbarItem;
begin
  Result := TToolbarItem(inherited Items[AIndex]);
end;

procedure TToolbarItems.SetItem(AIndex: Integer; AValue: TToolbarItem);
begin
  inherited SetItem(AIndex, AValue);
end;

{ TPageTabSheet }

{$ENDREGION}

{$REGION 'TPageTabSheet'}
resourcestring
  SPageIndexOutOfRangeFormat = 'PageIndex %d 은(는) 0~%d 범위를 벗어났습니다';

constructor TPageTabSheet.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csAcceptsControls, csOpaque];
  FColorTag := clNone;
  FTabColor := clNone;
  FImageIndex := -1;
  FModified := False;
  FTabVisible := True;
  Visible := False;

  FScroll := TScrollController.Create(Self);
  FScroll.ScrollBarVisible := sbvBoth;
  FScroll.OnScroll := DoScrollChanged;

  { ThemeChanged 만으로는 부족하다 — 처음부터 어두운 테마면 바뀔 일이 없어 clBtnFace 로 남는다 }
  GiveColor(Theme('bg'));
end;

destructor TPageTabSheet.Destroy;
begin
  FreeAndNil(FScroll);
  inherited;
end;

procedure TPageTabSheet.CaptionChanged;
begin
  inherited;

  FCachedWidth := 0;
  if FPageControl <> nil then
  begin
    FPageControl.TabWidthChanged;
  end;
end;

procedure TPageTabSheet.SetColorTag(AValue: TColor);
begin
  if FColorTag <> AValue then
  begin
    FColorTag := AValue;

    { 주의: 폭 캐시도 버린다 — GetTabWidth 가 색 점 자리를 더하므로, 캡션으로 잰 뒤에 색이 붙으면
      PaintTab 이 그 자리를 빼면서 캡션이 잘린다. }
    FCachedWidth := 0;

    { 탭 왼쪽 색 막대가 이 값으로 그려진다 — 바꾸면 다시 그려야 한다. }
    if FPageControl <> nil then
    begin
      FPageControl.TabWidthChanged;
    end;
  end;
end;

procedure TPageTabSheet.SetTabColor(AValue: TColor);
begin
  if FTabColor <> AValue then
  begin
    FTabColor := AValue;

    if FPageControl <> nil then
    begin
      FPageControl.Invalidate;
    end;
  end;
end;

{ 페이지를 꽉 채운 컨트롤 하나가 알려 주는 바탕색. 없으면 clNone. }
function TPageTabSheet.FilledColor: TColor;
begin
  Result := clNone;

  for var I := 0 to ChildCount - 1 do
  begin
    var LChild := Children[I];

    if LChild.Visible and (LChild.Align = alClient) then
    begin
      Exit(LChild.SurfaceColor);
    end;
  end;
end;

procedure TPageTabSheet.SetPinned(AValue: Boolean);
begin
  if FPinned = AValue then
  begin
    Exit;
  end;

  { 주의: 고정은 <b>재배치를 동반한다</b>(고정 탭은 왼쪽으로 모인다). 필드만 바꾸면
    값과 화면이 어긋나므로 재배치까지 하는 PinTab 을 경유한다.
    주의: PinTab 은 필드(FPinned)를 직접 쓰므로 여기로 되돌아오지 않는다. }
  if FPageControl <> nil then
  begin
    FPageControl.PinTab(FPageControl.FTabs.IndexOf(Self), AValue);
  end
  else
  begin
    FPinned := AValue;
  end;
end;

procedure TPageTabSheet.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    FCachedWidth := 0;
    if (FPageControl <> nil) then
      FPageControl.TabWidthChanged;
  end;
end;

procedure TPageTabSheet.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    FCachedWidth := 0;
    if (FPageControl <> nil) then
      FPageControl.TabWidthChanged;
  end;
end;

procedure TPageTabSheet.SetTabVisible(AValue: Boolean);
begin
  if FTabVisible = AValue then
  begin
    Exit;
  end;

  FTabVisible := AValue;
  FCachedWidth := 0;

  if FPageControl = nil then
  begin
    Exit;
  end;

  { 지금 열린 탭을 감추면 보이는 탭으로 옮긴다 — 페이지가 하나도 안 보이는 상태를 만들지 않는다. }
  if not FTabVisible and (FPageControl.ActivePage = Self) then
  begin
    FPageControl.ActivateNearestVisibleTab(FPageControl.FTabs.IndexOf(Self));
  end;

  FPageControl.InvalidateTabMetrics;
end;

procedure TPageTabSheet.SetHighlighted(AValue: Boolean);
begin
  if FHighlighted <> AValue then
  begin
    FHighlighted := AValue;
    if Assigned(FPageControl) then
    begin
      FPageControl.Invalidate;
    end;
  end;
end;

procedure TPageTabSheet.SetPageControl(AValue: TPageControl);
begin
  if FPageControl = AValue then
  begin
    Exit;
  end;

  if Assigned(AValue) then
  begin
    { 다른 컨트롤에 있었으면 InsertTabSheet 가 거기서 떼어 온다 }
    AValue.InsertTabSheet(Self, -1, False);
  end
  else
  begin
    FPageControl.ExtractTabSheet(Self);
    Parent := nil;
  end;
end;

function TPageTabSheet.GetPageIndex: Integer;
begin
  Result := if Assigned(FPageControl) then FPageControl.IndexOfTab(Self) else -1;
end;

procedure TPageTabSheet.SetPageIndex(AValue: Integer);
begin
  if not Assigned(FPageControl) then
  begin
    Exit;
  end;

  if (AValue < 0) or (AValue >= FPageControl.PageCount) then
  begin
    raise EListError.CreateFmt(SPageIndexOutOfRangeFormat, [AValue, FPageControl.PageCount - 1]);
  end;

  FPageControl.MoveTab(PageIndex, AValue);
end;

procedure TPageTabSheet.SetModified(AValue: Boolean);
begin
  if FModified <> AValue then
  begin
    FModified := AValue;
    FCachedWidth := 0;
    if (FPageControl <> nil) then
    begin
      FPageControl.TabWidthChanged;
      if Assigned(FPageControl.FOnTabModifiedChanged) then
        FPageControl.FOnTabModifiedChanged(Self);
    end;
    if Assigned(FOnModifiedChanged) then
      FOnModifiedChanged(Self);
  end;
end;

function TPageTabSheet.PaintedBgColor: TColor;
begin
  { Paint 와 <b>같은 규칙</b> — 미지정이면 기존 Color 폴백. }
  if not ResolveStyleColor(ResolvedStyle(ssNormal).Bg, PlainColor, Result) then
  begin
    Result := ParentBgColor;
  end;
end;

function TPageTabSheet.IsDefaultColor(AValue: TColor): Boolean;
begin
  { 테마 바탕을 넣는 것은 새 시트가 가진 값 그대로다 — 테마를 계속 따른다 }
  Result := inherited IsDefaultColor(AValue) or (AValue = Theme('bg'));
end;

function TPageTabSheet.ChosenColor(out AColor: TColor): Boolean;
begin
  Result := inherited ChosenColor(AColor) or (Assigned(FPageControl) and FPageControl.ChosenColor(AColor));
end;

procedure TPageTabSheet.ColorApplied;
begin
  inherited;

  { 돌려놓는 값이다 — 이 컨트롤은 정하지 않았을 때 Color 가 곧 칠하는 테마 바탕이다 }
  if (PlainColor = clNone) or (PlainColor = clDefault) then
  begin
    GiveColor(Theme('bg'));
  end;
end;

function TPageTabSheet.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TPageTabSheet.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 시트 콘텐츠 배경 box — 미지정 시 기존 Color 폴백 = 회귀 0 }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, PlainColor, LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  { D2D 스크롤바 오버레이 — EndDraw 전에 D2D 세션 안에서 그린다.
    SetViewport/SetContentSize 는 Paint 에서 호출 금지(무한루프) — Resize/WMSize 경유. }
  if Assigned(FScroll) then
  begin
    FScroll.Paint(D2D);
  end;
end;

procedure TPageTabSheet.ThemeChanged;
begin
  var LChosen: TColor;
  if not inherited ChosenColor(LChosen) then
  begin
    GiveColor(Theme('bg'));
  end;
  inherited;
end;

procedure TPageTabSheet.AdjustClientRect(var ARect: TRect);
begin
  inherited;

  // 예약 폭은 컨트롤러가 그리는 띠 폭과 같아야 한다 — 따로 박은 상수(10)는 그려지는 띠와 어긋났다.
  if Assigned(FScroll) and FScroll.HasV then
  begin
    Dec(ARect.Right, FScroll.EffectiveScrollBarWidth);
  end;

  if Assigned(FScroll) and FScroll.HasH then
  begin
    Dec(ARect.Bottom, FScroll.EffectiveScrollBarWidth);
  end;
end;

procedure TPageTabSheet.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FScroll) then
  begin
    FScroll.MouseEnter;
  end;
end;

procedure TPageTabSheet.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FScroll) then
  begin
    FScroll.MouseLeave;
  end;
end;

procedure TPageTabSheet.CMMouseWheel(var AMsg: TCMMouseWheel);
begin
  if Assigned(FScroll) and FScroll.MouseWheel(AMsg.ShiftState, AMsg.WheelDelta) then
  begin
    AMsg.Result := 1;
  end
  else
  begin
    inherited;
  end;
end;

procedure TPageTabSheet.DoScrollChanged(Sender: TObject);
var
  LDX: Integer;
  LDY: Integer;
begin
  if not Assigned(FScroll) then
  begin
    Exit;
  end;

  LDX := FLastOffsetX - FScroll.OffsetX;
  LDY := FLastOffsetY - FScroll.OffsetY;
  FLastOffsetX := FScroll.OffsetX;
  FLastOffsetY := FScroll.OffsetY;

  if (LDX <> 0) or (LDY <> 0) then
  begin
    ScrollBy(LDX, LDY);
  end;
end;

procedure TPageTabSheet.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if Assigned(FScroll) and FScroll.MouseDown(AButton, AShift, AX, AY) then
  begin
    Exit;
  end;

  inherited MouseDown(AButton, AShift, AX, AY);
end;

procedure TPageTabSheet.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if Assigned(FScroll) and FScroll.MouseMove(AShift, AX, AY) then
  begin
    Exit;
  end;

  inherited MouseMove(AShift, AX, AY);
end;

procedure TPageTabSheet.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if Assigned(FScroll) and FScroll.MouseUp(AButton, AShift, AX, AY) then
  begin
    Exit;
  end;

  inherited MouseUp(AButton, AShift, AX, AY);
end;

procedure TPageTabSheet.Resize;
begin
  inherited;
  UpdateScrollRange;
end;

procedure TPageTabSheet.UpdateScrollRange;
var
  LContentW: Integer;
  LContentH: Integer;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  if not Assigned(FScroll) then
  begin
    Exit;
  end;

  LContentW := 0;
  LContentH := 0;

  if ControlCount > 0 then
  begin
    for var I := 0 to ControlCount - 1 do
    begin
      var LCtrl := Controls[I];

      { 주의: <b>보이지 않는 자식은 세지 않는다.</b> 숨겨 둔 컨트롤이 클라이언트 밖에 서 있으면
        (열 때 자리를 잡으려고 <c>Top</c> 을 미리 크게 준 패널 같은 것) 그것만으로 내용이
        커졌다고 판단해 <b>시트가 제 스크롤바를 하나 더 그린다</b> — 화면에는 아무것도 없는데
        스크롤바만 둘이 된다.
        정렬(<c>AlignControls</c>)도 보이지 않는 컨트롤은 건너뛰므로, 그 자리는 <b>배치에
        참여하지 않는 좌표</b>다 — 범위 계산에 넣을 근거가 없다. }
      if not LCtrl.Visible then
      begin
        Continue;
      end;

      { 주의: <b>정렬된 자식도 세지 않는다</b> — 정렬은 늘 클라이언트 안에 맞추므로 넘칠 수 없다.
        세면 창을 <b>줄이는</b> 순간 아직 옛 폭인 alClient 자식을 「넘친다」로 읽어 스크롤바 자리(10px)를
        잡고, 자식이 줄어든 뒤에는 다시 재지 않아 그 자리가 <b>아무도 칠하지 않는 띠</b>로 남는다.
        내용 크기를
        정하는 것은 제 자리를 스스로 잡은 자식(alNone·alCustom)뿐이다. }
      if LCtrl.Align in [alTop, alBottom, alLeft, alRight, alClient] then
      begin
        Continue;
      end;

      var LRight := LCtrl.Left + LCtrl.Width;
      var LBottom := LCtrl.Top + LCtrl.Height;

      if LRight > LContentW then
      begin
        LContentW := LRight;
      end;

      if LBottom > LContentH then
      begin
        LContentH := LBottom;
      end;
    end;

    Inc(LContentW, FScroll.OffsetX);
    Inc(LContentH, FScroll.OffsetY);
  end;

  if LContentW < ClientWidth then
  begin
    LContentW := ClientWidth;
  end;

  if LContentH < ClientHeight then
  begin
    LContentH := ClientHeight;
  end;

  FScroll.SetViewport(ClientRect);
  FScroll.SetContentSize(LContentW, LContentH);
  Invalidate;
end;

procedure TPageTabSheet.WMSize(var AMsg: TWMSize);
begin
  inherited;
  UpdateScrollRange;
end;

procedure TPageTabSheet.WriteTextFile(const APath, AText: string);
begin
  TFile.WriteAllText(APath, AText, TEncoding.UTF8);
  FFilePath := APath;
  Modified := False;
end;

function TPageTabSheet.ReadTextFile(const APath: string): string;
begin
  if TFile.Exists(APath) then
    Result := TFile.ReadAllText(APath, TEncoding.UTF8)
  else
    Result := '';
  FFilePath := APath;
  Modified := False;
end;

{ ITabDocument — reference counting 은 TComponent 기본 사용 }

function TPageTabSheet.GetFilePath: string;
begin
  Result := FFilePath;
end;

function TPageTabSheet.GetModified: Boolean;
begin
  Result := FModified;
end;

function TPageTabSheet.GetTitle: string;
begin
  Result := Caption;
end;

function TPageTabSheet.GetTabId: string;
begin
  { 기본: ID 없음. 파생(노트북/쿼리)이 GUID 를 반환하도록 override. }
  Result := '';
end;

procedure TPageTabSheet.Save;
begin
  { 기본: no-op. 파생 클래스에서 실제 저장 로직 구현. }
end;

procedure TPageTabSheet.SaveAs(const APath: string);
begin
  { 기본: 경로만 설정. 파생에서 Save 조합으로 처리. }
  FFilePath := APath;
  Save;
end;

procedure TPageTabSheet.SaveToPath(const APath: string);
begin
  { 기본: no-op. 파생 클래스가 override 하면 IsSavable 함께 override. }
end;

function TPageTabSheet.IsSavable: Boolean;
begin
  Result := False;
end;

procedure TPageTabSheet.Reload;
begin
  { 기본: no-op }
end;

function TPageTabSheet.ShowsPin: Boolean;
begin
  Result := True;
end;

function TPageTabSheet.CanClose: Boolean;
begin
  Result := True;
end;

{ TTabOptions }

{$ENDREGION}

{$REGION 'TTabOptions'}
constructor TTabOptions.Create(AOwner: TPageControl);
begin
  inherited Create(AOwner);
  FOwner := AOwner;
  FAlignment := taTabLeft;
  FBarHeight := TAB_BAR_H;
  FBaseLine := True;
  FCloseSize := 16;
  FCloseStyle := tcsNone;   { 다이얼로그 기본 — 문서 탭 사용처가 직접 켠다 }
  FCornerRadius := 7;
  FIconPos := tipLeft;
  FIconSize := 16;
  FInset := 0;   // 탭이 겹쳐 보이게 — property Inset 설명
  FMarginStart := 8;
  FModifiedColor := clNone;
  FMaxWidth := 0;
  FMinWidth := TAB_MIN_W;
  FPadding := TAB_H_PADDING;
  FPosition := tpTop;
  FShoulderWidth := 9;
  FShowContextMenu := True;
  FShowPreview := False;
  FStyle := tsLine;
end;

procedure TTabOptions.SetModifiedColor(AValue: TColor);
begin
  if FModifiedColor <> AValue then
  begin
    FModifiedColor := AValue;
    if FOwner <> nil then
    begin
      { 폭은 그대로다 — 다시 그리기만 하면 된다. }
      FOwner.Invalidate;
    end;
  end;
end;

procedure TTabOptions.SetBarHeight(AValue: Integer);
begin
  if AValue < 20 then
    AValue := 20;

  if FBarHeight <> AValue then
  begin
    FBarHeight := AValue;
    if FOwner <> nil then
    begin
      FOwner.Realign;
      FOwner.Invalidate;
    end;
  end;
end;

procedure TTabOptions.SetBaseLine(AValue: Boolean);
begin
  if FBaseLine <> AValue then
  begin
    FBaseLine := AValue;
    { 레이아웃은 그대로 — 가로선은 장식이라 다시 그리기만 하면 된다. }
    if FOwner <> nil then
    begin
      FOwner.Invalidate;
    end;
  end;
end;

procedure TTabOptions.SetMarginStart(AValue: Integer);
begin
  if FMarginStart <> AValue then
  begin
    FMarginStart := AValue;
    // 첫 탭의 시작 위치가 바뀐다 — 배치를 다시 잡는다.
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;

procedure TTabOptions.SetMaxWidth(AValue: Integer);
begin
  if FMaxWidth <> AValue then
  begin
    FMaxWidth := AValue;
    // 주의: 폭 캐시가 옛 상·하한으로 잰 값이다 — 버리지 않으면 바꿔도 탭이 그대로다.
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;

procedure TTabOptions.SetMinWidth(AValue: Integer);
begin
  if FMinWidth <> AValue then
  begin
    FMinWidth := AValue;
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;

procedure TTabOptions.SetPadding(AValue: Integer);
begin
  if FPadding <> AValue then
  begin
    FPadding := AValue;
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;
procedure TTabOptions.SetCloseSize(AValue: Integer);
begin
  if AValue < 6 then
    AValue := 6;

  if FCloseSize <> AValue then
  begin
    FCloseSize := AValue;
    // 닫기 버튼은 탭 폭에 반영되므로 폭 캐시까지 무효화.
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;

procedure TTabOptions.SetCornerRadius(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FCornerRadius <> AValue then
  begin
    FCornerRadius := AValue;
    if FOwner <> nil then
      FOwner.Invalidate;
  end;
end;

procedure TTabOptions.SetIconPos(AValue: TTabIconPos);
begin
  if FIconPos <> AValue then
  begin
    FIconPos := AValue;
    { 폭은 그대로다 — 자리를 양쪽에 비워 두므로 어느 쪽으로 옮겨도 탭 크기가 안 바뀐다. }
    if FOwner <> nil then
    begin
      FOwner.Invalidate;
    end;
  end;
end;

procedure TTabOptions.SetIconSize(AValue: Integer);
begin
  if AValue < 8 then
    AValue := 8;

  if FIconSize <> AValue then
  begin
    FIconSize := AValue;
    // 아이콘 크기는 탭 폭에 반영되므로 폭 캐시까지 무효화.
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;

procedure TTabOptions.SetInset(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FInset <> AValue then
  begin
    FInset := AValue;
    if FOwner <> nil then
      FOwner.Invalidate;
  end;
end;

procedure TTabOptions.SetShoulderWidth(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FShoulderWidth <> AValue then
  begin
    FShoulderWidth := AValue;
    if FOwner <> nil then
      FOwner.Invalidate;
  end;
end;

procedure TTabOptions.SetPosition(AValue: TTabPosition);
begin
  if FPosition <> AValue then
  begin
    var LWasVertical := FPosition in [tpLeft, tpRight];
    FPosition := AValue;
    if FOwner <> nil then
    begin
      FOwner.Realign;

      { 가로↔세로로 바뀌면 탭 줄 길이가 폭↔높이로 바뀐다 — 스크롤 위치와 얹은 컨트롤을 새 길이에 맞춘다. }
      if LWasVertical <> (AValue in [tpLeft, tpRight]) then
      begin
        FOwner.EnsureTabVisible(FOwner.FActiveTabIndex);
        FOwner.LayoutHeaderControl;
      end;

      FOwner.Invalidate;
    end;
  end;
end;

procedure TTabOptions.SetStyle(AValue: TTabStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    if FOwner <> nil then
    begin
      FOwner.Realign;
      FOwner.Invalidate;
    end;
  end;
end;

{ TPageControl }

{$ENDREGION}

{$REGION 'TPageControl'}
function TPageControl.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TPageControl.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csAcceptsControls, csOpaque];

  { 표준 TPageControl 과 같이 탭바 자체가 포커스를 받는다 — 켜지 않으면 페이지 안 자식은
    Tab 으로 닿는데 정작 <b>탭을 전환할 키가 없다</b>(Vcl.Controls 는 TabStop 일 때만 클릭으로
    포커스를 준다). ←→ 로 전환하는 자리가 여기서 열린다. }
  TabStop := True;
  FActiveTabIndex := -1;
  FActiveTabColor := clNone;     { 페이지 배경을 따라간다 }
  FInactiveTabColor := clNone;   { 테마 tab.bar }
  FAddButtonEnabled := True;
  FShowAddButton := False;  { [+] 새 탭 버튼은 켜 달라고 한 곳에만 — HasAddButton 주석 참조 }
  FShowTabListButton := False;   { 좌측 ▾ 목록 버튼도 켜 달라고 한 곳에만 }
  FTabListGroupSize := 5;        { 목록에서 다섯 줄마다 점선 — TabListGroupSize 주석 참조 }
  FScrollButtonMode := tsbAuto;   { 기존 동작 유지 — 항상 표시, 불가 방향은 흐리게 }
  FContentPadding := TPadding.Create(Self);
  FContentPadding.OnChange := ContentPaddingChanged;
  FShowActiveAccent := True;
  FShowBorder := False;
  FBorderColor := clNone;
  FContextTabIndex := -1;
  FImagesLink := TImageListLink.Create(Self);
  FDragging := False;
  FDragTabIndex := -1;
  FHoverCloseIndex := -1;
  FHoverTabIndex := -1;
  FHoverToolIndex := -1;
  FPreviewTabIndex := -1;
  FOptions := [pcoAllowTabDrag];
  FScrollOffset := 0;
  FScrollAutoRepeat := True;
  FScrollRepeatDir := 0;
  FShowNavButtons := True;
  FTabOptions := TTabOptions.Create(Self);
  FUpdating := False;
  FTabs := TObjectList<TPageTabSheet>.Create(True);
  FPendingFree := TList<TPageTabSheet>.Create;
  FToolbarItems := TToolbarItems.Create(Self);

  // ThemeChanged 이전에도 콘텐츠 배경이 흰색이 아니도록 테마 배경으로 초기화.
  GiveColor(Theme('bg'));

  { 컨텍스트 메뉴 }
  BuildContextMenu;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 400;
  Height := 300;
end;

destructor TPageControl.Destroy;
begin
  TCrashReport.Breadcrumb('PageControl.Destroy begin tabs=' + IntToStr(FTabs.Count));
  { 주의: 알림을 먼저 끊는다 — 해제 중 Changed 가 돌면 사라지는 컨트롤을 Realign 하려 든다. }
  FContentPadding.OnChange := nil;
  FreeAndNil(FContentPadding);
  StopScrollRepeat;
  HideDragGhost;
  if HandleAllocated then
    KillTimer(Handle, PREVIEW_TIMER_ID);
  FreeAndNil(FPreviewWindow);
  FreeAndNil(FDetachBitmap);
  FContextMenu.Free;
  FTabListMenu.Free;
  FTabOptions.Free;
  { nil 로: 뒤따르는 자식 해제 통지(Notification)가 이 목록을 본다 }
  FreeAndNil(FToolbarItems);
  { TabSheet 들은 VCL Owner=Self 가 inherited 단계에서 free 한다. 이중 free 방지를
    위해 OwnsObjects=False 로 전환.
    FTabs 해제는 반드시 inherited 이후에 — inherited 의 자식 컨트롤 파괴가
    TabSheet 마다 Notification(opRemove) 를 발생시키고, TPageControl.Notification
    이 FTabs.IndexOf 로 목록을 정리한다. FTabs 를 inherited 전에 Free 하면
    Notification 이 해제된 FTabs 를 접근해 AV — Free 는 필드를 nil 로 만들지
    않아 Notification 의 FTabs<>nil 가드도 무력. FreeAndNil 로 해제해 혹시
    모를 후속 Notification 의 가드가 작동하도록 한다. }
  FTabs.OwnsObjects := False;

  { 주의: 미뤄 둔 해제를 여기서 마무리한다 — 부쳐 둔 메시지가 오기 전에 컨트롤이 사라지면
    그 탭들은 영영 해제되지 않는다.
    주의: <b>inherited 보다 앞이다</b>. 미뤄 둔 탭도 아직
      이 컨트롤이 <b>소유</b>할 수 있다(InsertTabSheet 가 소유를 옮겨 온 탭). inherited 가 소유 컴포넌트를 먼저 해제하면
      여기서 같은 탭을 한 번 더 Free 한다(EInvalidPointer) — 마지막 탭을 닫아 그 컨트롤을 곧바로 지우는 길이다.
      먼저 해제하면 탭이 소유자 목록에서 스스로 빠지므로 inherited 가 다시 건드리지 않는다. }
  if Assigned(FPendingFree) then
  begin
    { 주의: 목록을 먼저 떼어 낸다 — 탭을 해제하면 Notification 이 이 목록에서 그 탭을 빼려 하므로,
      돌고 있는 목록이 그 자리에서 바뀐다. }
    var LPendingList := FPendingFree;
    FPendingFree := nil;
    try
      for var LPending in LPendingList do
      begin
        LPending.Free;
      end;
    finally
      LPendingList.Free;
    end;
  end;

  TCrashReport.Breadcrumb('PageControl.Destroy calling inherited');
  inherited;

  FreeAndNil(FTabs);
  FreeAndNil(FImagesLink);   // Notification 이 inherited 중 접근하므로 그 이후 해제
end;

function TPageControl.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TPageControl.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TPageControl.BuildContextMenu;
begin
  FContextMenu := TPopupMenu.Create(nil);
  FCtxPin := FContextMenu.AddItem('', ContextPinTab, '', 'pin');
  FContextMenu.AddSeparator;
  FCtxClose := FContextMenu.AddItem(SLangDef('tab.close', '닫기'), ContextCloseTab, '', 'close');
  FCtxCloseOthers := FContextMenu.AddItem(SLangDef('tab.close_others', '다른 탭 닫기'),
    ContextCloseOthers, '', 'tab-close-others');
  FCtxCloseRight := FContextMenu.AddItem(SLangDef('tab.close_right', '오른쪽 탭 닫기'),
    ContextCloseRight, '', 'tab-close-right');
  FContextMenu.AddSeparator;
  FCtxCloseAll := FContextMenu.AddItem(SLangDef('tab.close_all', '모두 닫기'), ContextCloseAll, '', 'close-all');
end;


{ ---- Context menu actions (PostMessage 방식) ---- }

procedure TPageControl.SetShowAddButton(AValue: Boolean);
begin
  if FShowAddButton = AValue then
  begin
    Exit;
  end;

  FShowAddButton := AValue;
  { ScrollButtonMode 와 같다 — 버튼이 생기고 사라지면 탭이 쓸 수 있는 가로 폭이 달라진다. }
  Realign;
  Invalidate;
end;

procedure TPageControl.SetScrollButtonMode(AValue: TTabScrollButtonMode);
begin
  if FScrollButtonMode = AValue then
  begin
    Exit;
  end;

  FScrollButtonMode := AValue;
  { 버튼이 사라지거나 나타나면 탭이 쓸 수 있는 가로 폭이 달라진다 — 레이아웃부터 다시. }
  Realign;
  Invalidate;
end;

{ DFM 스트리밍용 TabOptions 세터 — Assign 으로 하위 객체 내용을 복사한다.
  주의: 세터가 없으면 TWriter 가 tkClass 프로퍼티를 읽기 전용으로 보고 건너뛴다 —
    디자이너에서 바꾼 값이 .dfm 에 <b>기록되지 않는다</b>. }
procedure TPageControl.SetToolbarItems(AValue: TToolbarItems);
begin
  FToolbarItems.Assign(AValue);
  Invalidate;
end;

procedure TPageControl.SetTabOptions(AValue: TTabOptions);
begin
  FTabOptions.Assign(AValue);
end;

procedure TPageControl.SetShowBorder(AValue: Boolean);
begin
  if FShowBorder <> AValue then
  begin
    FShowBorder := AValue;
    // 테두리는 자식 인셋(AdjustClientRect)에 영향 → 재정렬 후 다시 그린다.
    Realign;
    Invalidate;
  end;
end;

procedure TPageControl.SetShowActiveAccent(AValue: Boolean);
begin
  if FShowActiveAccent = AValue then
  begin
    Exit;
  end;

  FShowActiveAccent := AValue;
  Invalidate;
end;

procedure TPageControl.SetShowFocusRect(AValue: Boolean);
begin
  if FShowFocusRect <> AValue then
  begin
    FShowFocusRect := AValue;
    Invalidate;
  end;
end;

procedure TPageControl.SetBorderColor(AValue: TColor);
begin
  if FBorderColor <> AValue then
  begin
    FBorderColor := AValue;
    Invalidate;
  end;
end;

function TPageControl.ContentEdgeOn(AEdge: TBorderEdge): Boolean;
begin
  { 빈 집합 = 사방 모두(베이스 BorderEdges 와 같은 의미). }
  Result := (FContentBorderEdges = []) or (AEdge in FContentBorderEdges);
end;

procedure TPageControl.SetContentBorderEdges(const AValue: TBorderEdges);
begin
  if FContentBorderEdges <> AValue then
  begin
    FContentBorderEdges := AValue;
    Realign;      { 인셋이 바뀐다 }
    Invalidate;
  end;
end;

procedure TPageControl.ContentPaddingChanged(ASender: TObject);
begin
  Realign;      { 자식 배치 영역이 바뀐다 }
  Invalidate;
end;

procedure TPageControl.SetContentPadding(const AValue: TPadding);
begin
  FContentPadding.Assign(AValue);
end;

procedure TPageControl.AdjustClientRect(var Rect: TRect);
begin
  inherited;

  { 조상의 생성자가 크기를 정하는 중 }
  if FTabOptions = nil then
    Exit;

  { 콘텐츠 테두리(옵션) 두께만큼 자식을 안쪽으로 인셋 — 그래야 테두리가 자식에 가리지 않는다.
    탭 인접 변은 탭 바 높이 인셋이 대신하므로 나머지 3변(좌·우·탭 반대편)만 1px 인셋. }
  if FShowBorder then
  begin
    { 주의: 그리는 변만 인셋한다 — 어긋나면 테두리가 자식에 가리거나 빈 틈이 생긴다.
      탭 줄과 맞닿은 변은 탭 줄 인셋이 대신하므로 나머지 세 변만 1px 인셋. }
    if IsVerticalTabBar then
    begin
      if ContentEdgeOn(beTop) then
        Inc(Rect.Top);
      if ContentEdgeOn(beBottom) then
        Dec(Rect.Bottom);

      if FTabOptions.FPosition = tpLeft then
      begin
        if ContentEdgeOn(beRight) then
          Dec(Rect.Right);
      end
      else
      if ContentEdgeOn(beLeft) then
      begin
        Inc(Rect.Left);
      end;
    end
    else
    begin
      if ContentEdgeOn(beLeft) then
        Inc(Rect.Left);
      if ContentEdgeOn(beRight) then
        Dec(Rect.Right);

      if FTabOptions.FPosition = tpBottom then
      begin
        if ContentEdgeOn(beTop) then
          Inc(Rect.Top);
      end
      else
      if ContentEdgeOn(beBottom) then
      begin
        Dec(Rect.Bottom);
      end;
    end;
  end;

  if FTabOptions.FStyle = tsNone then
    Exit;

  { 주의: 한 행의 높이가 아니라 <b>바 전체 높이</b>를 뺀다 — 멀티라인에서 행 수만큼 늘어난다.
    FBarHeight 를 그대로 쓰면 페이지가 탭 밑으로 파고든다.
    세로 띠는 그 두께가 가로 폭이다. }
  case FTabOptions.FPosition of
    tpBottom:
      begin
        Dec(Rect.Bottom, GetTabBarHeight);
      end;

    tpLeft:
      begin
        Inc(Rect.Left, GetTabBarHeight);
      end;

    tpRight:
      begin
        Dec(Rect.Right, GetTabBarHeight);
      end;
  else
    begin
      Inc(Rect.Top, GetTabBarHeight);
    end;
  end;

  ApplyContentPadding(Rect);
end;

procedure TPageControl.ApplyContentPadding(var ARect: TRect);
begin
  { 테두리·탭바 인셋을 모두 마친 <b>가장 안쪽</b>에서 적용한다 — 그래야 여백이
    "콘텐츠가 테두리에서 떨어지는 거리"라는 뜻이 된다.
    값은 96DPI 논리라 현재 배율로 스케일한다. }
  Inc(ARect.Left, Sc(FContentPadding.Left));
  Inc(ARect.Top, Sc(FContentPadding.Top));
  Dec(ARect.Right, Sc(FContentPadding.Right));
  Dec(ARect.Bottom, Sc(FContentPadding.Bottom));
end;

{ 주의: 탭 줄 좌표 ↔ 클라이언트 변환과 얹는 변환은 TTabStyleRenderer 가 단일 출처다 — TTabControl 도
  같은 것을 쓴다. 왼쪽 띠를 순수 −90도 회전이 아니라 전치로 얹는 까닭(첫 탭이 위에 서야 한다)도 거기 있다.
  자동 숨김 띠(Vcl.Dock.AutoHide)는 탭 위치를 거꾸로 세어 같은 결과를 얻는데, 여기서는 스크롤·끌기·멀티라인까지
  탭 줄 좌표를 그대로 써야 해서 위치를 뒤집지 않고 변환 쪽에서 맞춘다. }
function TPageControl.IsVerticalTabBar: Boolean;
begin
  Result := FTabOptions.FPosition in [tpLeft, tpRight];
end;

function TPageControl.TabBarLength: Integer;
begin
  if IsVerticalTabBar then
  begin
    Result := Height;
  end
  else
  begin
    Result := Width;
  end;
end;

function TPageControl.TabBarDepth: Integer;
begin
  if IsVerticalTabBar then
  begin
    Result := Width;
  end
  else
  begin
    Result := Height;
  end;
end;

function TPageControl.ClientToTabBar(const APoint: TPoint): TPoint;
begin
  Result := TTabStyleRenderer.ClientToBar(FTabOptions.FPosition, Width, APoint);
end;

function TPageControl.TabBarToClient(const APoint: TPoint): TPoint;
begin
  Result := TTabStyleRenderer.BarToClient(FTabOptions.FPosition, Width, APoint);
end;

function TPageControl.TabBarRectToClient(const ARect: TRect): TRect;
begin
  Result := TTabStyleRenderer.BarRectToClient(FTabOptions.FPosition, Width, ARect);
end;

function TPageControl.TabBarEdge(AEdge: TBorderEdge): TBorderEdge;
begin
  { 탭 줄 좌표의 왼쪽·오른쪽(u 의 두 끝)은 세로 띠에서 위·아래다. 위(탭 줄 쪽)·아래(내용 끝)는
    왼쪽 띠면 왼쪽·오른쪽, 오른쪽 띠면 오른쪽·왼쪽이다. }
  Result := AEdge;
  if not IsVerticalTabBar then
  begin
    Exit;
  end;

  case AEdge of
    beLeft:
      begin
        Result := beTop;
      end;

    beRight:
      begin
        Result := beBottom;
      end;

    beTop:
      begin
        if FTabOptions.FPosition = tpLeft then
        begin
          Result := beLeft;
        end
        else
        begin
          Result := beRight;
        end;
      end;

    beBottom:
      begin
        if FTabOptions.FPosition = tpLeft then
        begin
          Result := beRight;
        end
        else
        begin
          Result := beLeft;
        end;
      end;
  end;
end;

function TPageControl.PushUnmirror(AD2D: TD2DCanvas; ALeft, ARight: Integer): Boolean;
begin
  Result := FTabOptions.FPosition = tpLeft;
  if not Result then
  begin
    Exit;
  end;

  AD2D.PushTransform(TTabStyleRenderer.UnmirrorMatrix(ALeft, ARight));
end;

function TPageControl.CloseBtnHitRectIn(const ATabRect: TRect): TRect;
begin
  Result := CloseBtnRectIn(ATabRect);
  if FTabOptions.FPosition = tpLeft then
  begin
    var LSum := ATabRect.Left + ATabRect.Right;
    Result := Rect(LSum - Result.Right, Result.Top, LSum - Result.Left, Result.Bottom);
  end;
end;

function TPageControl.InTabBarBand(AX, AY: Integer): Boolean;
begin
  var LBar := ClientToTabBar(TPoint.Create(AX, AY));
  var LTop := 0;
  if FTabOptions.FPosition = tpBottom then
  begin
    LTop := Height - GetTabBarHeight;
  end;

  Result := (LBar.Y >= LTop) and (LBar.Y < LTop + GetTabBarHeight);
end;

function TPageControl.TabBarContains(AX, AY: Integer): Boolean;
begin
  var LBar := ClientToTabBar(TPoint.Create(AX, AY));
  Result := InTabBarBand(AX, AY) and (LBar.X >= 0) and (LBar.X < TabBarLength);
end;

function TPageControl.TabBarAnchor(AX, AY: Integer): TPoint;
begin
  var LBar := ClientToTabBar(TPoint.Create(AX, AY));
  LBar.X := System.Math.EnsureRange(LBar.X, 0, TabBarLength - 1);

  if FTabOptions.FPosition = tpBottom then
  begin
    LBar.Y := Height - GetTabBarHeight div 2;
  end
  else
  begin
    LBar.Y := GetTabBarHeight div 2;
  end;

  { 픽셀 역변환(ClientToTabBar)의 짝 — 오른쪽 띠의 v 칸은 x = Width−1−v 다. }
  case FTabOptions.FPosition of
    tpLeft:
      begin
        Result := TPoint.Create(LBar.Y, LBar.X);
      end;

    tpRight:
      begin
        Result := TPoint.Create(Width - 1 - LBar.Y, LBar.X);
      end;
  else
    begin
      Result := LBar;
    end;
  end;
end;

procedure TPageControl.ContextCloseTab(ASender: TObject);
begin
  if FContextTabIndex >= 0 then
    PostMessage(Handle, WM_USER + 200, TAB_ACT_CLOSE, FContextTabIndex);
end;

procedure TPageControl.ContextCloseOthers(ASender: TObject);
begin
  if (FContextTabIndex >= 0) and (FContextTabIndex < FTabs.Count) then
    PostMessage(Handle, WM_USER + 200, TAB_ACT_CLOSE_OTHERS, FContextTabIndex);
end;

procedure TPageControl.ContextCloseRight(ASender: TObject);
begin
  if (FContextTabIndex >= 0) and (FContextTabIndex < FTabs.Count) then
    PostMessage(Handle, WM_USER + 200, TAB_ACT_CLOSE_RIGHT, FContextTabIndex);
end;

procedure TPageControl.ContextCloseAll(ASender: TObject);
begin
  PostMessage(Handle, WM_USER + 200, TAB_ACT_CLOSE_ALL, 0);
end;

procedure TPageControl.ContextPinTab(ASender: TObject);
begin
  if (FContextTabIndex >= 0) and (FContextTabIndex < FTabs.Count) then
    PinTab(FContextTabIndex, not FTabs[FContextTabIndex].Pinned);
end;

function TPageControl.PinnedCount: Integer;
begin
  Result := 0;
  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].Pinned then
      Inc(Result);
  end;
end;

procedure TPageControl.PinTab(AIndex: Integer; APin: Boolean);
var
  LTab: TPageTabSheet;
  LNewIndex: Integer;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;

  LTab := FTabs[AIndex];
  if LTab.FPinned = APin then
    Exit;

  // 재배치 전에 이 탭이 현재 활성인지 기록 — 비활성 탭을 핀하며 활성으로 승격할 때는
  // 시트 Visible 토글·OnTabChange 를 위해 SetActiveTabIndex 를 경유해야 한다.
  var LWasActive := (FActiveTabIndex = AIndex);

  LTab.FPinned := APin;

  { 고정 탭은 왼쪽, 비고정 탭은 오른쪽으로 이동 }
  if APin then
    LNewIndex := PinnedCount - 1
  else
    LNewIndex := PinnedCount;

  if AIndex <> LNewIndex then
  begin
    FTabs.Extract(LTab);
    FTabs.Insert(LNewIndex, LTab);
  end;

  { 핀/언핀한 탭을 활성으로 유지 }
  var LTargetIdx := FTabs.IndexOf(LTab);
  if LWasActive then
  begin
    // 이미 활성인 탭을 재배치만 함 — 시트/OnTabChange 변화 없이 인덱스만 갱신
    FActiveTabIndex := LTargetIdx;
    EnsureTabVisible(FActiveTabIndex);
    Invalidate;
  end
  else
  begin
    // 비활성 탭이 활성으로 승격 — 시트 Visible 토글 + OnTabChange 를 위해 정식 활성화 경로 사용
    FActiveTabIndex := -1;   // SetActiveTabIndex 조기 종료 방지
    SetActiveTabIndex(LTargetIdx);
  end;
end;

procedure TPageControl.CloseAllTabs;
begin
  // 아래로 순회하며 닫는다. 고정/CanClose=False/OnBeforeTabClose 거부로 닫히지 않는 탭은
  // 건너뛴다(Dec I). 매 반복마다 I 가 줄거나 Count 가 줄어 반드시 종료 — 무한루프 방지.
  var I := FTabs.Count - 1;
  while (I >= 0) and (FTabs.Count > 0) do
  begin
    var LBefore := FTabs.Count;
    CloseTab(I);
    if FTabs.Count = LBefore then
    begin
      Dec(I);   // 이 탭은 닫히지 않음 — 다음(아래) 탭 시도
    end
    else
    if I > FTabs.Count - 1 then
    begin
      I := FTabs.Count - 1;   // 닫혀서 인덱스가 범위를 벗어남 — 새 최상단으로 보정
    end;
  end;
end;

procedure TPageControl.CloseOtherTabs(AKeepIndex: Integer);
var
  I: Integer;
begin
  if (AKeepIndex < 0) or (AKeepIndex >= FTabs.Count) then
    Exit;

  for I := FTabs.Count - 1 downto 0 do
  begin
    if I <> AKeepIndex then
      CloseTab(I);
  end;
end;

procedure TPageControl.CloseTabsToRight(AFromIndex: Integer);
var
  I: Integer;
begin
  if (AFromIndex < 0) or (AFromIndex >= FTabs.Count) then
    Exit;

  for I := FTabs.Count - 1 downto AFromIndex + 1 do
    CloseTab(I);
end;

procedure TPageControl.WMTabAction(var AMessage: TMessage);
begin
  { 컨텍스트 메뉴가 PostMessage 로 넘긴 액션 — 공개 메소드로 귀결시켜 메인메뉴와 로직을 공유한다. }
  case AMessage.WParam of
    TAB_ACT_CLOSE:
      CloseTab(AMessage.LParam);
    TAB_ACT_CLOSE_OTHERS:
      CloseOtherTabs(AMessage.LParam);
    TAB_ACT_CLOSE_RIGHT:
      CloseTabsToRight(AMessage.LParam);
    TAB_ACT_CLOSE_ALL:
      CloseAllTabs;
    TAB_ACT_ACTIVATE:
      if (AMessage.LParam >= 0) and (AMessage.LParam < FTabs.Count) then
      begin
        ChooseTab(AMessage.LParam);
      end;
  end;
end;

{ ---- Toolbar items ---- }

function TPageControl.AddToolbarItem(const AIconText: string;
  AKind: TToolbarItemKind): TToolbarItem;
begin
  Result := FToolbarItems.Add;
  Result.IconText := AIconText;
  Result.Kind := AKind;
  Invalidate;
end;

function TPageControl.GetToolbarItemWidth(AItem: TToolbarItem): Integer;
begin
  case AItem.Kind of
    tikSplitButton: Result := Sc(BTN_DIAM) + 1 + Sc(SPLIT_ARROW_W);
    tikSeparator:   Result := Sc(BTN_GAP) + 1 + Sc(BTN_GAP);
    tikText:
    begin
      Result := MeasureTextWidth(AItem.Caption) + Sc(8);
      if Result < Sc(AItem.MinWidth) then
        Result := Sc(AItem.MinWidth);
    end;
  else
    Result := Sc(BTN_DIAM);
  end;
end;

{ ---- Tab management ---- }

function TPageControl.CreateTabSheet: TPageTabSheet;
begin
  Result := TPageTabSheet.Create(Self);
end;

function TPageControl.GetActivePage: TPageTabSheet;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    Result := FTabs[FActiveTabIndex];
  end
  else
  begin
    Result := nil;
  end;
end;

procedure TPageControl.RevealChild(AChild: TControl);
begin
  { 자식에서 위로 올라가 이 컨트롤 바로 아래의 시트를 찾는다. }
  var LCur := AChild;
  while Assigned(LCur) and (LCur.Parent <> Self) do
  begin
    LCur := LCur.Parent;
  end;

  if (LCur is TPageTabSheet) and (ActivePage <> LCur) then
  begin
    ActivePage := TPageTabSheet(LCur);
  end;
end;

procedure TPageControl.SetActivePage(AValue: TPageTabSheet);
begin
  { 주의: 폼을 읽는 중이면 탭이 아직 FTabs 에 없다 — 지금 인덱스를 찾으면 -1 이 나와
    조용히 무시된다. 미뤄 두었다가 Loaded 에서 적용한다. }
  if csLoading in ComponentState then
  begin
    FPendingActivePage := AValue;

    Exit;
  end;

  if AValue = nil then
  begin
    Exit;
  end;

  var LIdx := FTabs.IndexOf(AValue);
  if LIdx >= 0 then
  begin
    ActiveTabIndex := LIdx;
  end;
end;

procedure TPageControl.GetChildren(AProc: TGetChildProc; ARoot: TComponent);
begin
  { 주의: <c>inherited</c> 를 부르지 않는다 — 그쪽은 <c>Controls</c> 순서로 훑어 탭이
    <b>화면에 놓인 순서</b>로 나가고, 소유자가 폼이 아닌 탭은 아예 건너뛴다.
    여기서는 <c>FTabs</c> 를 <b>탭 순서대로</b> 내보낸다. }
  for var I := 0 to FTabs.Count - 1 do
  begin
    AProc(FTabs[I]);
  end;
end;

function TPageControl.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  if FTabOptions.FStyle = tsNone then
  begin
    Exit;
  end;

  var LIdx := TabAtPos(AX, AY);
  if (LIdx >= 0) and (LIdx < FTabs.Count) then
  begin
    Result := FTabs[LIdx];
  end;
end;

procedure TPageControl.DesignItemClick(AItem: TPersistent);
begin
  var LIdx := FTabs.IndexOf(TPageTabSheet(AItem));
  if (LIdx >= 0) and (LIdx <> FActiveTabIndex) then
  begin
    SetActiveTabIndex(LIdx);
    DesignModified(Self);
  end;
end;

procedure TPageControl.DesignMoveItem(AItem, ATarget: TPersistent);
begin
  { 시트는 컬렉션 항목이 아니라 컴포넌트다 — 탭 목록에서 옮긴다(GetChildren 이 이 순서로 저장한다). }
  if not (AItem is TPageTabSheet) or not (ATarget is TPageTabSheet) or (AItem = ATarget) then
  begin
    Exit;
  end;

  var LFrom := FTabs.IndexOf(TPageTabSheet(AItem));
  var LTo := FTabs.IndexOf(TPageTabSheet(ATarget));
  if (LFrom < 0) or (LTo < 0) then
  begin
    Exit;
  end;

  MoveTab(LFrom, LTo);
  DesignModified(Self);
end;

procedure TPageControl.Loaded;
begin
  inherited;

  { 스트리밍으로 붙은 탭 시트를 목록에 편입한다. 코드로 만든 탭(AddTab)은 이미
    FTabs 에 있으므로 건너뛴다 — 둘을 섞어 써도 순서가 유지된다. }
  for var I := 0 to ControlCount - 1 do
  begin
    if not (Controls[I] is TPageTabSheet) then
    begin
      Continue;
    end;

    var LSheet := TPageTabSheet(Controls[I]);
    if FTabs.IndexOf(LSheet) >= 0 then
    begin
      Continue;
    end;

    LSheet.FPageControl := Self;
    LSheet.Align := alClient;
    FTabs.Add(LSheet);
  end;

  if FTabs.Count > 0 then
  begin
    { 활성 탭을 다시 적용해 나머지를 숨긴다 — 스트리밍 직후에는 모든 페이지가
      Visible 이라 마지막 것만 보이는 것처럼 겹쳐 있다. }
    var LActive := FActiveTabIndex;

    { 폼 파일이 지목한 페이지가 있으면 그것이 이긴다. }
    if Assigned(FPendingActivePage) then
    begin
      var LPend := FTabs.IndexOf(FPendingActivePage);
      if LPend >= 0 then
      begin
        LActive := LPend;
      end;

      FPendingActivePage := nil;
    end;

    if (LActive < 0) or (LActive >= FTabs.Count) then
    begin
      LActive := 0;
    end;

    FActiveTabIndex := -1;   // 세터가 같은 값이면 건너뛰므로 강제로 다르게 둔다
    SetActiveTabIndex(LActive);
  end;
end;

procedure TPageControl.Notification(AComponent: TComponent;
  AOperation: TOperation);
var
  LIdx: Integer;
begin
  inherited;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;

  if (AOperation = opRemove) and Assigned(FToolbarItems) then
  begin
    for var I := 0 to FToolbarItems.Count - 1 do
    begin
      if FToolbarItems[I].FDropdownMenu = AComponent then
      begin
        FToolbarItems[I].FDropdownMenu := nil;
      end;
    end;
  end;

  { 주의: 탭 줄에 얹은 컨트롤이 밖에서 해제되면 <b>참조를 놓는다</b> — 안 놓으면 다음 배치에서
    해제된 객체에 SetBounds 를 건다(UAF). 소유가 아니라 <b>빌려 쓰는</b> 참조다. }
  if (AOperation = opRemove) and (AComponent = FHeaderControl) then
  begin
    FHeaderControl := nil;
  end;

  { 해제를 미뤄 둔 탭이 밖에서 먼저 해제되면 목록에서 뺀다 — 안 빼면 나중에 한 번 더 해제한다. }
  if (AOperation = opRemove) and Assigned(FPendingFree) and (AComponent is TPageTabSheet) then
  begin
    FPendingFree.Remove(TPageTabSheet(AComponent));
  end;

  { TabSheet 가 외부에서 destroy 되면 FTabs 에서 제거 — dangling 방지.
    OwnsObjects=True 이지만 opRemove 통지는 이미 destroy 진행 중이라 제거만 수행. }
  if (AOperation = opRemove) and (FTabs <> nil) and
     (AComponent is TPageTabSheet) then
  begin
    LIdx := FTabs.IndexOf(TPageTabSheet(AComponent));
    if LIdx >= 0 then
    begin
      FTabs.OwnsObjects := False;
      try
        FTabs.Delete(LIdx);
      finally
        FTabs.OwnsObjects := True;
      end;

      { 활성 인덱스 보정: 제거된 탭이 활성 탭보다 앞이면 활성 탭이 한 칸 당겨진다. }
      if LIdx < FActiveTabIndex then
        Dec(FActiveTabIndex);
      if FActiveTabIndex >= FTabs.Count then
        FActiveTabIndex := FTabs.Count - 1;
      if FActiveTabIndex < 0 then
        FActiveTabIndex := 0;

      { 새 활성 시트를 표시한다 — 안 하면 활성 탭이 제거/이동됐을 때 빈 화면이 된다.
        destroy 진행 중이므로 재진입 위험이 있는 OnTabChange/Realign 은 생략하고 Visible 토글만. }
      if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
      begin
        for var I := 0 to FTabs.Count - 1 do
          FTabs[I].Visible := (I = FActiveTabIndex);
      end;

      Invalidate;
    end;
  end;
end;

function TPageControl.GetTab(AIndex: Integer): TPageTabSheet;
begin
  Result := FTabs[AIndex];
end;

function TPageControl.GetTabCount: Integer;
begin
  Result := FTabs.Count;
end;

function TPageControl.GetTotalTabsWidth: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FTabs.Count - 1 do
  begin
    Result := Result + GetTabWidth(I);
    { 고정/비고정 경계 여백 }
    if (I < FTabs.Count - 1) and FTabs[I].Pinned and not FTabs[I + 1].Pinned then
      Inc(Result, Sc(8));
  end;
end;

function TPageControl.NavAreaWidth: Integer;
begin
  Result := 0;
  if NavButtonsActive and (FTabs.Count > 1) then
    Result := 2 * (Sc(BTN_DIAM) + Sc(BTN_GAP));
end;

function TPageControl.ToolbarOrigin: Integer;
begin
  if FTabOptions.FAlignment = taTabRight then
    Exit(0);
  Result := GetTabsAreaRight;
  if HasAddButton then
    Inc(Result, Sc(BTN_DIAM + 4));
end;

function TPageControl.ToolbarItemsLeft: Integer;
begin
  Result := ToolbarOrigin + NavAreaWidth + GetHeaderControlAreaWidth + Sc(DIVIDER_WIDTH) + Sc(BTN_MARGIN);
end;

function TPageControl.GetToolbarAreaWidth: Integer;
var
  I, LCount: Integer;
begin
  Result := NavAreaWidth + Sc(DIVIDER_WIDTH);

  { 주의: 탭 줄에 얹은 컨트롤도 <b>이 폭에 포함</b>한다 — 탭이 차지할 수 있는 자리를 정하는 것이
    이 함수 하나이므로, 여기 넣지 않으면 탭이 컨트롤 밑으로 들어간다. }
  Result := Result + GetHeaderControlAreaWidth;

  LCount := 0;
  for I := 0 to FToolbarItems.Count - 1 do
  begin
    if not FToolbarItems[I].Visible then
      Continue;

    if LCount = 0 then
      Result := Result + Sc(BTN_MARGIN)
    else
      Result := Result + Sc(BTN_GAP);

    Result := Result + GetToolbarItemWidth(FToolbarItems[I]);
    Inc(LCount);
  end;

  if LCount > 0 then
    Result := Result + Sc(BTN_MARGIN);
end;

function TPageControl.GetHeaderControlAreaWidth: Integer;
begin
  Result := 0;

  { 주의: 폭을 지정하지 않았으면(0) <b>자리를 떼지 않는다</b> — 그 모드는 「남으면 쓴다」이고,
    자리를 떼는 순간 「탭이 줄어드는데 컨트롤은 비어 있는」 상태가 된다. }
  if not Assigned(FHeaderControl) or not FHeaderControl.Visible or (FHeaderControlWidth <= 0) then
  begin
    Exit;
  end;

  { 세로 띠에서는 컨트롤을 감추므로(LayoutHeaderControl) 자리도 떼지 않는다. }
  if IsVerticalTabBar then
  begin
    Exit;
  end;

  Result := Sc(FHeaderControlWidth) + Sc(BTN_GAP) * 2;
end;

procedure TPageControl.TabListItemClick(ASender: TObject);
begin
  if not (ASender is TMenuItem) then
  begin
    Exit;
  end;

  { Tag 에 담아 둔 탭 인덱스로 옮겨 간다 — 캡션으로 되짚지 않는다. 번역되거나 같은 제목이
    둘이면 캡션 비교는 엉뚱한 탭을 고른다.
    주의: <b>여기서 바로 옮기지 않고 미룬다.</b> 지금은 팝업의 추적 루프 안이고, 이 항목은
      FTabListMenu 가 소유한다 — OnTabChange 를 받은 앱이 탭을 닫거나 목록을 다시 열면
      <b>실행 중인 항목이 해제</b>된다. 컨텍스트 메뉴의 닫기 계열도 같은 이유로 미룬다. }
  PostMessage(Handle, WM_USER + 200, TAB_ACT_ACTIVATE, TMenuItem(ASender).Tag);
end;

procedure TPageControl.ShowTabListPopup;
begin
  if FTabListMenu = nil then
  begin
    FTabListMenu := TPopupMenu.Create(nil);
  end;

  { 주의: 목록은 펼칠 때마다 다시 짓는다 — 탭은 열리고 닫히고 이름이 바뀐다.
    주의: 여기서 Clear 하는 것은 안전하다(팝업이 아직 떠 있지 않다). 항목 <b>클릭 핸들러</b>
      안에서 지우면 추적 루프가 아직 그 항목을 붙잡고 있어 해제된 객체를 읽는다.
    주의: 탭이 아주 많을 때를 위해 묶어서 고친다 — TCollection 은 항목마다 Update 를 부르므로
      감싸지 않으면 개수의 제곱으로 늘어난다. (뜬 뒤의 비용은 팝업이 이미 감당한다:
      높이는 모니터 작업영역에서 잘려 스크롤되고, 그리기는 뷰포트 밖 항목을 건너뛴다.) }
  FTabListMenu.Items.BeginUpdate;
  try
    FTabListMenu.Items.Clear;

    { 실제로 <b>담은</b> 개수다 — 숨은 탭은 목록에 없으므로 세지 않는다. FTabs 의 인덱스로
      세면 숨은 탭이 섞였을 때 구분선 간격이 들쭉날쭉해진다. }
    var LShown := 0;

    for var I := 0 to FTabs.Count - 1 do
    begin
      var LTab := FTabs[I];
      if not LTab.TabVisible then
      begin
        Continue;
      end;

      { 몇 개마다 점선 — 긴 목록에서 눈이 자리를 잃지 않게 한다(악보의 마디줄). }
      if (FTabListGroupSize > 0) and (LShown > 0) and
         (LShown mod FTabListGroupSize = 0) then
      begin
        FTabListMenu.AddSeparator;
      end;

      var LTitle := LTab.Caption;
      var LPath := '';

      { 제목·경로는 문서 인터페이스에서 온다. 구현하지 않은 탭은 캡션 한 줄로 나온다 —
        파일과 무관한 페이지 컨트롤에도 그대로 쓸 수 있어야 한다. }
      var LDoc: ITabDocument;
      if Supports(LTab, ITabDocument, LDoc) then
      begin
        if LDoc.Title <> '' then
        begin
          LTitle := LDoc.Title;
        end;

        LPath := LDoc.FilePath;
        if LDoc.Modified then
        begin
          LTitle := LTitle + ' *';
        end;
      end;

      var LItem := FTabListMenu.AddItem(LTitle, TabListItemClick);
      LItem.SubCaption := LPath;
      LItem.Tag := I;

      { 주의: 활성 탭은 체크마크가 아니라 <b>라디오 점</b>으로 표시한다 — 탭은 여럿 중 하나만
        열려 있으므로 「켜짐/꺼짐」이 아니라 「그중 이것」이다. 점을 그리게 하는 것은
        GroupIndex 다(0 이면 체크마크가 나온다). }
      LItem.GroupIndex := 1;
      LItem.Checked := (I = FActiveTabIndex);

      Inc(LShown);
    end;

    { 목록 끝에 전체 동작 — 구분선으로 갈라 탭 하나를 고르는 것과 섞이지 않게 한다.
      핸들러는 컨텍스트 메뉴와 공유한다(PostMessage 로 미루는 것까지 같다). }
    if LShown > 0 then
    begin
      FTabListMenu.AddSeparator;
      FTabListMenu.AddItem(SLangDef('tab.close_all', '모두 닫기'), ContextCloseAll, '', 'close-all');
    end;
  finally
    FTabListMenu.Items.EndUpdate;
  end;

  { 세로 띠에서는 단추의 내용 쪽 모서리에서 펼친다 — 왼쪽 띠면 오른쪽 옆, 오른쪽 띠면 아래. }
  var LRect := TabBarRectToClient(TabListButtonRect);
  var LPt: TPoint;
  if FTabOptions.FPosition = tpLeft then
  begin
    LPt := ClientToScreen(Point(LRect.Right + Sc(2), LRect.Top));
  end
  else
  begin
    LPt := ClientToScreen(Point(LRect.Left, LRect.Bottom + Sc(2)));
  end;

  FTabListMenu.Popup(LPt.X, LPt.Y);
end;

function TPageControl.HasTabListButton: Boolean;
begin
  { 탭이 없으면 보여 줄 목록도 없다 — 빈 자리만 차지한다. }
  Result := FShowTabListButton and (FTabs.Count > 0) and (not FTabListOnOverflow or TabsOverflow);
end;

{ 탭이 다 보이지 않는가. 주의: 목록 버튼이 없을 때의 자리로 잰다 — 버튼 몫을 빼고 재면 버튼이 나온 탓에 넘쳐
  버튼이 나왔다 들어갔다 한다. }
function TPageControl.TabsOverflow: Boolean;
begin
  if FTabOptions.FPosition in [tpLeft, tpRight] then
    Exit(False);
  var LRoom := TabBarLength - GetToolbarAreaWidth - Sc(FTabOptions.FMarginStart);
  if HasAddButton then
    Dec(LRoom, Sc(BTN_DIAM + 4));
  Result := GetTotalTabsWidth > LRoom;
end;

procedure TPageControl.SetTabListOnOverflow(AValue: Boolean);
begin
  if FTabListOnOverflow <> AValue then
  begin
    FTabListOnOverflow := AValue;
    Realign;
    Invalidate;
  end;
end;

function TPageControl.TabListButtonRect: TRect;
begin
  { 주의: 탭 영역이 아니라 <b>클라이언트 좌측</b> 기준이다. 그래서 FScrollOffset 이 아무리
    움직여도 이 자리는 변하지 않는다 — 요구사항의 '항상 좌측 고정'이 여기서 나온다.
    주의: 크기는 그리기·히트 판정과 <b>같은 Sc() 경로</b>를 탄다 — 한쪽만 스케일하면 보이는 곳과
    눌리는 곳이 갈린다. }
  var LTop := 0;
  if FTabOptions.FPosition = tpBottom then
  begin
    LTop := Height - GetTabRowHeight;
  end;

  var LCY := LTop + GetTabRowHeight div 2;
  var LR := Sc(BTN_DIAM) div 2;
  Result := Rect(Sc(BTN_MARGIN), LCY - LR, Sc(BTN_MARGIN) + Sc(BTN_DIAM), LCY + LR);
end;

function TPageControl.HitTestTabListButton(AX, AY: Integer): Boolean;
begin
  Result := HasTabListButton and PtInRect(TabListButtonRect, Point(AX, AY));
end;

procedure TPageControl.SetShowTabListButton(AValue: Boolean);
begin
  if FShowTabListButton <> AValue then
  begin
    FShowTabListButton := AValue;
    { ShowAddButton 과 같다 — 버튼이 생기고 사라지면 탭이 쓸 수 있는 가로 폭이 달라진다. }
    Realign;
    Invalidate;
  end;
end;

function TPageControl.GetLeftAreaWidth: Integer;
begin
  Result := 0;

  { 좌측 고정 버튼이 쓰는 폭만큼 탭이 오른쪽에서 시작한다. 이 한 줄이 배치를 정하므로
    버튼을 따로 '피해서' 그릴 필요가 없다.
    주의: 버튼 앞 여백(BTN_MARGIN)도 <b>버튼이 있을 때만</b> 둔다 — 늘 두면 MarginStart 와 겹쳐 첫 탭
      앞이 넓게 빈다. 첫 탭 어깨가 들어갈 자리는 MarginStart 가 맡는다. }
  if HasTabListButton then
  begin
    Inc(Result, Sc(BTN_MARGIN) + Sc(BTN_DIAM) + Sc(BTN_GAP));
  end;

  if FTabOptions.FAlignment = taTabRight then
    Inc(Result, GetToolbarAreaWidth);
end;

function TPageControl.GetRightAreaWidth: Integer;
begin
  if FTabOptions.FAlignment = taTabRight then
    Result := 0
  else
    Result := GetToolbarAreaWidth;
end;

function TPageControl.GetTabsAreaLeft: Integer;
begin
  { MarginStart 는 '첫 탭이 시작하는 쪽'의 여백이다 — 좌측 정렬이면 왼쪽에 준다.
    우측 정렬이면 탭이 오른쪽에 몰리므로 이 여백은 GetTabsAreaRight 가 오른쪽에 준다. }
  Result := GetLeftAreaWidth;
  if FTabOptions.FAlignment = taTabLeft then
    Inc(Result, Sc(FTabOptions.FMarginStart));
end;

function TPageControl.GetTabsAreaRight: Integer;
begin
  Result := TabBarLength - GetRightAreaWidth;
  if HasAddButton then
    Dec(Result, Sc(BTN_DIAM + 4));
  { 우측 정렬이면 첫 탭(=오른쪽 끝 탭)이 오른쪽에서 MarginStart 만큼 떨어지게 한다. }
  if FTabOptions.FAlignment = taTabRight then
    Dec(Result, Sc(FTabOptions.FMarginStart));
  if Result < GetTabsAreaLeft then
    Result := GetTabsAreaLeft;
end;

function TPageControl.HasAddButton: Boolean;
begin
  // 주의: <b>핸들러 유무를 보지 않는다.</b> <c>Assigned(FOnAddTabClick)</c> 도 함께
  // 보면 켜는 스위치가 둘이라 <c>ShowAddButton := True</c> 를 쓴 쪽이 "왜 안
  // 나오지" 를 하게 된다. 표준 VCL 도
  // <c>OnClick</c> 없는 버튼을 그대로 보여 준다 — 보이기를 정하는 것은 표시 프로퍼티다.
  // 대신 기본값을 <c>False</c> 로 두어, 켜 달라고 하지 않은 컨트롤에는 생기지 않는다.
  // 주의: tsCompact 는 폼 에디터형 고정 탭이라 [+] 버튼을 두지 않는다(닫기·스크롤과 동일 방침).
  Result := FShowAddButton and (FTabOptions.FStyle <> tsCompact);
end;

function TPageControl.GetTabsAreaWidth: Integer;
begin
  Result := GetTabsAreaRight - GetTabsAreaLeft;
  if Result < 0 then
    Result := 0;
end;

procedure TPageControl.HideDragGhost;
begin
  FreeAndNil(FDragGhost);
  FDragGhostDetach := False;
end;

{ 주의: 고스트 픽셀을 굽는다. 위치는 UpdateDragGhost 가 따로 옮기므로 여기서는 내용만 본다 —
  드래그 중 마우스가 움직일 때마다 다시 구우면 안 된다. }
procedure TPageControl.RenderDragGhost;
var
  LBarBg: TColor;          { 주의: 클로저가 캡처한다 — 인라인 변수로 두면 컴파일되지 않는다 }
  LDetach: Boolean;
  LH: Integer;
  LPosition: TTabPosition;
  LPpi: Integer;
  LTabIndex: Integer;
  LW: Integer;
begin
  if not Assigned(FDragGhost) then
  begin
    Exit;
  end;

  LDetach := FDragDetachMode and Assigned(FDetachBitmap)
    and (FDetachBitmap.Width > 0) and (FDetachBitmap.Height > 0);
  LPpi := CurrentPPI;

  if LDetach then
  begin
    { 비율을 지켜 줄인다 — 원본은 OnTabPreview 가 준 그대로 들고 있다. }
    var LScale := Min(Sc(DETACH_PREVIEW_MAXW) / FDetachBitmap.Width,
      Sc(DETACH_PREVIEW_MAXH) / FDetachBitmap.Height);
    if LScale > 1.0 then
    begin
      LScale := 1.0;
    end;

    LW := Max(Sc(40), Round(FDetachBitmap.Width * LScale));
    LH := Max(Sc(30), Round(FDetachBitmap.Height * LScale));

    FDragGhost.Render(LW, LH,
      procedure(AD2D: TD2DCanvas)
      begin
        { 주의: D2D 는 선형 보간이다 — GDI StretchDraw 의 기본 COLORONCOLOR 는 축소할 때
          픽셀을 버려 글자가 계단으로 깨졌다. }
        AD2D.DrawBitmap(FDetachBitmap, Rect(0, 0, LW, LH));
      end);
  end
  else
  begin
    LTabIndex := FDragTabIndex;
    if (LTabIndex < 0) or (LTabIndex >= FTabs.Count) then
    begin
      Exit;
    end;

    LW := GetTabWidth(LTabIndex);
    LH := GetTabRowHeight;
    { 탭 바 배경(::bar 부분) — 실제 탭 바와 같은 오버레이 지점을 공유한다. }
    ResolveStyleColor(ResolvedPartStyle('bar', ssNormal).Bg, Theme('tab.bar'), LBarBg);

    if IsVerticalTabBar then
    begin
      { 세로 띠의 고스트는 탭 줄과 같은 변환으로 돌려 굽는다 — 표면은 가로·세로가 바뀐다. }
      LPosition := FTabOptions.FPosition;
      FDragGhost.Render(LH, LW,
        procedure(AD2D: TD2DCanvas)
        begin
          AD2D.PPI := LPpi;
          AD2D.FillRect(Rect(0, 0, LH, LW), LBarBg);
          AD2D.SetFont(Font.Name, Font.Size);
          AD2D.PushTransform(TTabStyleRenderer.BarMatrix(LPosition, LH));
          try
            PaintTab(AD2D, LTabIndex, 0, LW, 0);
          finally
            AD2D.PopTransform;
          end;
        end);
    end
    else
    begin
      FDragGhost.Render(LW, LH,
        procedure(AD2D: TD2DCanvas)
        begin
          { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다.
            PPI 는 글꼴 pt→px 환산에만 쓰이므로 좌표는 그대로 픽셀이다. }
          AD2D.PPI := LPpi;
          AD2D.FillRect(Rect(0, 0, LW, LH), LBarBg);
          AD2D.SetFont(Font.Name, Font.Size);
          PaintTab(AD2D, LTabIndex, 0, LW, 0);
        end);
    end;
  end;

  FDragGhostDetach := LDetach;
end;

procedure TPageControl.ShowDragGhost;
begin
  HideDragGhost;

  if (FDragTabIndex < 0) or (FDragTabIndex >= FTabs.Count) then
  begin
    Exit;
  end;

  FDragGhost := TGhostWindow.Create(Handle);
  FDragGhost.Opacity := DRAG_GHOST_OPACITY;

  RenderDragGhost;
  UpdateDragGhost;
  FDragGhost.Show;
end;

procedure TPageControl.UpdateDragGhost;
var
  LX: Integer;
  LY: Integer;
begin
  if not Assigned(FDragGhost) then
  begin
    Exit;
  end;

  var LDetach := FDragDetachMode and Assigned(FDetachBitmap)
    and (FDetachBitmap.Width > 0) and (FDetachBitmap.Height > 0);

  { 보여 줄 내용이 바뀐 때만 다시 굽는다(탭 고스트 ↔ 내용 미리보기). }
  if LDetach <> FDragGhostDetach then
  begin
    RenderDragGhost;
  end;

  if FDragGhost.Width <= 0 then
  begin
    Exit;
  end;

  { detach 모드면 미리보기를 커서 중앙에, 아니면 탭 고스트를 탭 바 위치에 놓는다. }
  if LDetach then
  begin
    LX := FDragCurrentClient.X - FDragGhost.Width div 2;
    LY := FDragCurrentClient.Y - Sc(8);
  end
  else
  begin
    LX := FDragCurrentX - FDragTabOffsetX;
    if FTabOptions.FPosition = tpBottom then
    begin
      LY := Height - GetTabRowHeight;
    end
    else
    begin
      LY := 0;
    end;

    { 세로 띠는 탭 줄 좌표의 탭 칸을 클라이언트로 옮긴 그 모서리에 둔다. }
    if IsVerticalTabBar then
    begin
      var LCell := TabBarRectToClient(Rect(LX, LY, LX + GetTabWidth(FDragTabIndex), LY + GetTabRowHeight));
      LX := LCell.Left;
      LY := LCell.Top;
    end;
  end;

  FDragGhost.MoveTo(ClientToScreen(Point(LX, LY)));
end;

{ 탭을 되돌릴 때 쓸 안정 식별자. 없으면 빈 문자열(저장 대상에서 빠진다). }
function PageTabKey(ATab: TPageTabSheet): string;
begin
  Result := ATab.GetTabId;
  if Result = '' then
  begin
    Result := ATab.Name;
  end;
end;

function TPageControl.SaveLayout: string;
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['v'] := 1;

    var LActive := '';
    var LTabs := LRoot.A['tabs'];
    for var I := 0 to FTabs.Count - 1 do
    begin
      var LKey := PageTabKey(FTabs[I]);
      if LKey = '' then
      begin
        Continue;                     { 식별할 수 없는 탭은 담지 않는다 }
      end;

      var LItem := LTabs.AddObject;
      LItem.S['k'] := LKey;
      LItem.B['pinned'] := FTabs[I].Pinned;
      LItem.B['visible'] := FTabs[I].TabVisible;

      if I = FActiveTabIndex then
      begin
        LActive := LKey;
      end;
    end;

    LRoot.S['active'] := LActive;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TPageControl.LoadLayout(const AJson: string);
begin
  if AJson = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    Exit;
  end;

  try
    var LTabs := LRoot.PathArr('tabs');
    if not Assigned(LTabs) then
    begin
      Exit;
    end;

    { 저장된 순서대로 앞에서부터 끌어다 놓는다. 저장에 없는 탭은 건드리지 않으므로
      자연히 뒤로 밀린다 — 새 버전에서 늘어난 탭이 사라지지 않게 하는 쪽을 택했다. }
    var LTarget := 0;
    for var I := 0 to LTabs.Count - 1 do
    begin
      if (LTabs.Types[I] <> jdtObject) then
      begin
        Continue;
      end;

      var LItem := LTabs.O[I];

      var LKey := LItem.Str('k');
      if LKey = '' then
      begin
        Continue;
      end;

      var LFound := -1;
      for var J := 0 to FTabs.Count - 1 do
      begin
        if SameText(PageTabKey(FTabs[J]), LKey) then
        begin
          LFound := J;
          Break;
        end;
      end;

      if LFound < 0 then
      begin
        Continue;                     { 지금은 없는 탭 — 건너뛴다 }
      end;

      if LFound <> LTarget then
      begin
        MoveTab(LFound, LTarget);
      end;

      FTabs[LTarget].Pinned := LItem.Bool('pinned', False);
      FTabs[LTarget].TabVisible := LItem.Bool('visible', True);

      Inc(LTarget);
    end;

    var LActive := LRoot.Str('active');
    if LActive <> '' then
    begin
      var LTab := FindTabById(LActive);
      if not Assigned(LTab) then
      begin
        for var J := 0 to FTabs.Count - 1 do
        begin
          if SameText(PageTabKey(FTabs[J]), LActive) then
          begin
            LTab := FTabs[J];
            Break;
          end;
        end;
      end;

      if Assigned(LTab) then
      begin
        ActivePage := LTab;
      end;
    end;
  finally
    LRoot.Free;
  end;

  Invalidate;
end;

procedure TPageControl.MoveTab(AFromIndex, AToIndex: Integer);
begin
  if (AFromIndex < 0) or (AFromIndex >= FTabs.Count) or
     (AToIndex < 0) or (AToIndex >= FTabs.Count) then
    Exit;

  { 고정 탭은 왼쪽 — 드래그(스왑)와 같은 규칙: 비고정 탭은 고정 탭 앞으로, 고정 탭은 비고정 탭 뒤로 못 간다 }
  var LPinnedCount := PinnedCount;
  if FTabs[AFromIndex].Pinned then
  begin
    if AToIndex > LPinnedCount - 1 then
      AToIndex := LPinnedCount - 1;
  end
  else
  if AToIndex < LPinnedCount then
    AToIndex := LPinnedCount;

  if AFromIndex = AToIndex then
    Exit;

  FTabs.OwnsObjects := False;
  try
    var LTab := FTabs[AFromIndex];
    FTabs.Delete(AFromIndex);
    FTabs.Insert(AToIndex, LTab);
  finally
    FTabs.OwnsObjects := True;
  end;

  { 활성 탭 인덱스 추적 }
  if FActiveTabIndex = AFromIndex then
    FActiveTabIndex := AToIndex
  else
  if (AFromIndex < FActiveTabIndex) and (AToIndex >= FActiveTabIndex) then
    Dec(FActiveTabIndex)
  else
  if (AFromIndex > FActiveTabIndex) and (AToIndex <= FActiveTabIndex) then
    Inc(FActiveTabIndex);

  Invalidate;
end;

procedure TPageControl.ClampScrollOffset;
begin
  { 유효 범위 [0, 총탭폭 - 영역폭] 로만 제한한다. 과거엔 초과 시 TabLeftPos(FirstVisibleTabIndex)
    로 되돌려(under-scroll) EnsureTabVisible 가 맞춰둔 마지막 탭 스크롤을 무효화 → 마지막 탭이
    잘렸다. 최대값(LTotal-LArea)으로 클램프하면 마지막 탭이 항상 완전히 보인다. }
  var LTotal := GetTotalTabsWidth;
  var LArea := GetTabsAreaWidth;
  var LMax := LTotal - LArea;
  if LMax < 0 then
    LMax := 0;

  if FScrollOffset > LMax then
    FScrollOffset := LMax;
  if FScrollOffset < 0 then
    FScrollOffset := 0;
end;

function TPageControl.CanScrollLeft: Boolean;
begin
  Result := FScrollOffset > 0;
end;

function TPageControl.CanScrollRight: Boolean;
var
  LMax: Integer;
begin
  LMax := GetTotalTabsWidth - GetTabsAreaWidth;
  if LMax < 0 then
  begin
    LMax := 0;
  end;

  Result := FScrollOffset < LMax;
end;

function TPageControl.FirstVisibleTabIndex: Integer;
var
  LAccum, I: Integer;
begin
  Result := 0;
  LAccum := 0;
  for I := 0 to FTabs.Count - 1 do
  begin
    Inc(LAccum, GetTabWidth(I));
    if LAccum > FScrollOffset then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TPageControl.TabLeftPos(AIndex: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to AIndex - 1 do
  begin
    Inc(Result, GetTabWidth(I));
    { 고정/비고정 경계에 여백 삽입 }
    if (I < FTabs.Count - 1) and FTabs[I].Pinned and not FTabs[I + 1].Pinned then
      Inc(Result, Sc(8));
  end;
end;

procedure TPageControl.ScrollTabsLeft;
var
  LIdx: Integer;
begin
  LIdx := FirstVisibleTabIndex;
  if LIdx > 0 then
    FScrollOffset := TabLeftPos(LIdx - 1)
  else
    FScrollOffset := 0;
  ClampScrollOffset;
  SnapActiveTabAfterScroll(-1);
  Invalidate;
end;

procedure TPageControl.ScrollTabsRight;
var
  LIdx: Integer;
begin
  LIdx := FirstVisibleTabIndex;
  if LIdx < FTabs.Count - 1 then
    FScrollOffset := TabLeftPos(LIdx + 1);
  ClampScrollOffset;
  SnapActiveTabAfterScroll(1);
  Invalidate;
end;

procedure TPageControl.TabWidthChanged;
begin
  { 주의: <b>폭이 바뀌면 활성 탭을 다시 맞춘다</b>. 빈 제목으로 등록돼 곧바로 활성이 된 탭에
    나중에 제목이 붙으면, 활성화 때 잰 폭은 좁은 값이라 넓어진 탭의 오른쪽이 [+] 밑으로 잘린다. 다시 활성화해도
    「이미 활성」이라 SetActiveTabIndex 가 맞추지 않는다. 크기 변경(Resize)과 같은 보정을 폭 변경에도 건다. }
  EnsureTabVisible(FActiveTabIndex);
  Invalidate;
end;

function TPageControl.ActiveTabSpan(out ALeft, ARight: Integer): Boolean;
begin
  ALeft := 0;
  ARight := 0;
  Result := (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count);
  if not Result then
  begin
    Exit;
  end;

  { EnsureTabVisible·그리기와 같은 누적이다(고정 경계 여백은 그리기에도 없다). }
  for var I := 0 to FActiveTabIndex - 1 do
  begin
    Inc(ALeft, GetTabWidth(I));
  end;

  ARight := ALeft + GetTabWidth(FActiveTabIndex);
end;

function TPageControl.ScrollLayoutKey: TArray<Integer>;
begin
  var LLeft: Integer;
  var LRight: Integer;
  ActiveTabSpan(LLeft, LRight);
  Result := [GetTabsAreaWidth, GetTotalTabsWidth, FActiveTabIndex, LLeft, LRight];
end;

function TPageControl.SyncActiveTabScroll: Boolean;
begin
  Result := False;
  { 주의: <b>탭 영역이나 탭 폭이 바뀐 뒤에는 활성 탭을 다시 다 보이게 맞춘다</b>(안 하면 넘친 탭 줄에서
    활성 탭이 + 단추 옆에 반만 그려진다). 맞추는 호출(EnsureTabVisible)을 폭이 바뀌는 길마다
    다는 방식은 새기 쉽다 — + 단추·목록 단추·도구 항목·글꼴·옵션(여백·최소폭·닫기 단추)·다른 탭
    끼우기는 Realign·Invalidate 로만 이어진다. 그래서 길을 세지 않고
    <b>배치 열쇠</b>(영역 폭·전체 폭·활성 탭과 그 자리)가 마지막으로 맞춘 때와 달라졌는지를 그리기·판정 직전에
    본다. 스크롤 위치는 열쇠에 넣지 않는다 — 사용자가 ‹ › 로 넘긴 것은 되돌리지 않는다. }
  var LKey := ScrollLayoutKey;
  if (Length(LKey) = Length(FScrollLayoutKey)) and CompareMem(@LKey[0], @FScrollLayoutKey[0], Length(LKey) * SizeOf(Integer)) then
  begin
    Exit;
  end;

  var LOld := FScrollOffset;
  EnsureTabVisible(FActiveTabIndex);
  Result := FScrollOffset <> LOld;
end;

procedure TPageControl.EnsureTabVisible(AIndex: Integer);
var
  LTabLeft, LTabRight: Integer;
  LAreaWidth, LTotal: Integer;
  I: Integer;
begin
  { 지금 배치에 맞췄다는 표시 — SyncActiveTabScroll 은 이것이 달라졌을 때만 다시 맞춘다. }
  FScrollLayoutKey := ScrollLayoutKey;

  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;

  LAreaWidth := GetTabsAreaWidth;
  LTotal := GetTotalTabsWidth;

  { 전부 들어오면 스크롤 불필요. }
  if LTotal <= LAreaWidth then
  begin
    FScrollOffset := 0;
    Exit;
  end;

  { 대상 탭의 논리 좌/우 좌표(스크롤 무관). }
  LTabLeft := 0;
  for I := 0 to AIndex - 1 do
    LTabLeft := LTabLeft + GetTabWidth(I);
  LTabRight := LTabLeft + GetTabWidth(AIndex);

  { 좌측으로 벗어나면 좌측 정렬, 우측으로 벗어나면 우측 끝을 영역 오른쪽에 맞춘다.
    (GetTabsAreaWidth 는 이미 [+]·네비 버튼 영역을 제외하므로 별도 여백을 더하지 않는다 —
    과거 +BTN_DIAM 여백은 과다 스크롤을 유발해 ClampScrollOffset 이 되돌리며 마지막 탭이 잘렸다.) }
  if LTabLeft < FScrollOffset then
    FScrollOffset := LTabLeft
  else
  if LTabRight > FScrollOffset + LAreaWidth then
    FScrollOffset := LTabRight - LAreaWidth;

  { 유효 범위로 클램프. }
  if FScrollOffset > LTotal - LAreaWidth then
    FScrollOffset := LTotal - LAreaWidth;
  if FScrollOffset < 0 then
    FScrollOffset := 0;
end;

function TPageControl.IndexOfTab(ATab: TPageTabSheet): Integer;
begin
  if ATab = nil then
  begin
    Exit(-1);
  end;

  for var I := 0 to FTabs.Count - 1 do
    if FTabs[I] = ATab then
    begin
      Exit(I);
    end;

  Result := -1;
end;

procedure TPageControl.ActivateTab(ATab: TPageTabSheet);
var
  LIdx: Integer;
begin
  LIdx := IndexOfTab(ATab);
  if LIdx >= 0 then
    ActiveTabIndex := LIdx;
end;

function TPageControl.FindFirstTab(
  AMatch: TFunc<TPageTabSheet, Boolean>): TPageTabSheet;
begin
  if not Assigned(AMatch) then
  begin
    Exit(nil);
  end;

  for var I := 0 to FTabs.Count - 1 do
    if AMatch(FTabs[I]) then
    begin
      Exit(FTabs[I]);
    end;

  Result := nil;
end;

function TPageControl.FindTabByClass(ATabClass: TClass): TPageTabSheet;
begin
  if ATabClass = nil then
  begin
    Exit(nil);
  end;

  for var I := 0 to FTabs.Count - 1 do
    if FTabs[I].InheritsFrom(ATabClass) then
    begin
      Exit(FTabs[I]);
    end;

  Result := nil;
end;

function TPageControl.FindTabByContent(AContentClass: TClass): TPageTabSheet;
begin
  if AContentClass = nil then
  begin
    Exit(nil);
  end;

  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].ControlCount = 0 then
    begin
      Continue;
    end;

    if FTabs[I].Controls[0].InheritsFrom(AContentClass) then
    begin
      Exit(FTabs[I]);
    end;

  end;
  Result := nil;
end;

function TPageControl.FindTabById(const AId: string): TPageTabSheet;
begin
  Result := nil;
  if AId = '' then
  begin
    Exit;  { 빈 ID 는 매칭 안 함 (기본값 충돌 방지) }
  end;

  for var I := 0 to FTabs.Count - 1 do
    if SameText(FTabs[I].GetTabId, AId) then
      Exit(FTabs[I]);
end;

function TPageControl.ActivateFirstTab(
  AMatch: TFunc<TPageTabSheet, Boolean>): Boolean;
var
  LTab: TPageTabSheet;
begin
  LTab := FindFirstTab(AMatch);
  Result := LTab <> nil;
  if Result then
    ActivateTab(LTab);
end;

function TPageControl.AddTab(const ACaption: string): TPageTabSheet;
var
  LLocked: Boolean;
begin
  LLocked := False;
  if HandleAllocated then
  begin
    SendMessage(Handle, WM_SETREDRAW, 0, 0);
    LLocked := True;
  end;

  FUpdating := True;
  try
    Result := CreateTabSheet;
    Result.FPageControl := Self;
    Result.Parent := Self;
    Result.Align := alClient;
    Result.Caption := ACaption;
    Result.Color := Theme('bg');
    FTabs.Add(Result);

    SetActiveTabIndex(FTabs.Count - 1);
  finally
    FUpdating := False;

    if LLocked then
    begin
      SendMessage(Handle, WM_SETREDRAW, 1, 0);
      RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN);
    end;
  end;
end;

function TPageControl.AddTabSheet(ASheet: TPageTabSheet;
  const ACaption: string): TPageTabSheet;
var
  LLocked: Boolean;
begin
  LLocked := False;
  if HandleAllocated then
  begin
    SendMessage(Handle, WM_SETREDRAW, 0, 0);
    LLocked := True;
  end;

  FUpdating := True;
  try
    Result := ASheet;
    Result.FPageControl := Self;
    Result.Parent := Self;
    Result.Align := alClient;
    Result.Caption := ACaption;
    Result.Color := Theme('bg');
    FTabs.Add(Result);

    SetActiveTabIndex(FTabs.Count - 1);
  finally
    FUpdating := False;

    if LLocked then
    begin
      SendMessage(Handle, WM_SETREDRAW, 1, 0);
      RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN);
    end;
  end;
end;

function TPageControl.ExtractTabSheet(ATab: TPageTabSheet): Boolean;
begin
  var LIndex := FTabs.IndexOf(ATab);

  if LIndex < 0 then
  begin
    Exit(False);
  end;

  // 활성 보정은 CloseTab 과 같은 규칙이다 — 두 길이 다른 탭을 앞에 세우면 사용자는 차이를 버그로 읽는다.
  var LNewActive := FActiveTabIndex;

  if LIndex <= FActiveTabIndex then
  begin
    Dec(LNewActive);

    if LNewActive < 0 then
    begin
      LNewActive := 0;
    end;
  end;

  // 주의: 호버·메뉴 대상 인덱스는 목록이 줄면 엉뚱한 탭을 가리킨다.
  FHoverTabIndex := -1;
  FHoverCloseIndex := -1;
  FContextTabIndex := -1;

  FActiveTabIndex := -1;
  FTabs.Extract(ATab);
  ATab.Visible := False;
  ATab.FPageControl := nil;

  if FTabs.Count = 0 then
  begin
    Invalidate;

    if Assigned(FOnTabChange) then
    begin
      FOnTabChange(Self, -1);
    end;
  end
  else
  begin
    ClampScrollOffset;
    SetActiveTabIndex(LNewActive);
    Invalidate;
  end;

  Result := True;
end;

procedure TPageControl.InsertTabSheet(ATab: TPageTabSheet; AIndex: Integer; AActivate: Boolean);
begin
  if not Assigned(ATab) then
  begin
    Exit;
  end;

  var LOwnIndex := FTabs.IndexOf(ATab);

  if LOwnIndex >= 0 then
  begin
    if (AIndex < 0) or (AIndex >= FTabs.Count) then
    begin
      AIndex := FTabs.Count - 1;
    end;

    MoveTab(LOwnIndex, AIndex);

    if AActivate then
    begin
      ActivateTab(ATab);
    end;

    Exit;
  end;

  if Assigned(ATab.PageControl) then
  begin
    ATab.PageControl.ExtractTabSheet(ATab);
  end;

  // 주의: 옛 컨트롤이 소유자면 소유도 옮긴다. 소유자만 해제 통지(Notification)를 받으므로, 그대로 두면
  //   옛 컨트롤이 해제될 때 이 탭을 함께 해제하고도 이 컨트롤의 FTabs 에는 죽은 포인터가 남는다.
  if (ATab.Owner is TPageControl) and (ATab.Owner <> Self) then
  begin
    ATab.Owner.RemoveComponent(ATab);
    InsertComponent(ATab);
  end;

  if (AIndex < 0) or (AIndex > FTabs.Count) then
  begin
    AIndex := FTabs.Count;
  end;

  // 주의: 비고정 탭이 고정 탭 앞에 서면 「고정 탭은 왼쪽」이 깨진다 — PinTab 과 같은 규칙.
  if not ATab.Pinned then
  begin
    var LPinnedCount := PinnedCount;

    if AIndex < LPinnedCount then
    begin
      AIndex := LPinnedCount;
    end;
  end;

  var LActivate := AActivate or (FTabs.Count = 0);
  var LLocked := False;

  if HandleAllocated then
  begin
    SendMessage(Handle, WM_SETREDRAW, 0, 0);
    LLocked := True;
  end;

  FUpdating := True;
  try
    ATab.FPageControl := Self;
    ATab.Parent := Self;
    ATab.Align := alClient;
    FTabs.Insert(AIndex, ATab);

    if (FActiveTabIndex >= 0) and (FActiveTabIndex >= AIndex) then
    begin
      Inc(FActiveTabIndex);
    end;

    if LActivate then
    begin
      SetActiveTabIndex(AIndex);
    end
    else
    begin
      ATab.Visible := False;
    end;
  finally
    FUpdating := False;

    if LLocked then
    begin
      SendMessage(Handle, WM_SETREDRAW, 1, 0);
      RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN);
    end;
  end;

  Invalidate;
end;

procedure TPageControl.SetAddButtonEnabled(AValue: Boolean);
begin
  if FAddButtonEnabled <> AValue then
  begin
    FAddButtonEnabled := AValue;

    { 더하기 단추의 활성 여부가 그리기와 히트테스트 양쪽에 쓰인다. }
    Invalidate;
  end;
end;

procedure TPageControl.SetShowNavButtons(AValue: Boolean);
begin
  if FShowNavButtons <> AValue then
  begin
    FShowNavButtons := AValue;

    { 이동 단추가 자리를 차지하므로 탭 배치가 달라진다. }
    Invalidate;
  end;
end;

procedure TPageControl.CloseTab(AIndex: Integer);
var
  LNewActive: Integer;
  LAllow: Boolean;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;

  { 고정 탭은 닫기 불가 }
  if FTabs[AIndex].Pinned then
    Exit;

  { 탭이 닫기를 일시 거부 (예: 쿼리 실행 중 — 닫으면 펌프 후 dangling 접근). }
  if not FTabs[AIndex].CanClose then
    Exit;

  // 콜백(FOnBeforeTabClose/FOnTabClose)이 탭 목록을 변경할 수 있으므로 대상 탭을 객체로 캡처한다.
  // 인덱스만으로 재확인하면 콜백 후 AIndex 가 엉뚱한 탭을 가리켜 잘못된 탭을 Free 할 수 있다.
  var LTargetTab := FTabs[AIndex];

  { 닫기 전 확인 (미저장 변경 등) }
  if Assigned(FOnBeforeTabClose) then
  begin
    LAllow := True;
    FOnBeforeTabClose(Self, AIndex, LAllow);
    if not LAllow then
      Exit;
  end;

  TLog.Instance.Info('Tab closed, index=' + IntToStr(AIndex), 'TAB');
  if Assigned(FOnTabClose) then
    FOnTabClose(Self, AIndex);

  { 재진입 방어: 콜백에서 대상 탭이 제거됐거나 목록 순서가 바뀌었을 수 있으므로 identity 로 재확인 }
  AIndex := FTabs.IndexOf(LTargetTab);
  if AIndex < 0 then
    Exit;   // 콜백이 이미 이 탭을 제거함

  LNewActive := FActiveTabIndex;
  if AIndex <= FActiveTabIndex then
  begin
    Dec(LNewActive);
    if LNewActive < 0 then
      LNewActive := 0;
  end;

  FActiveTabIndex := -1;
  var LTab := FTabs.Extract(LTargetTab);

  if FTabs.Count = 0 then
  begin
    Invalidate;
    if Assigned(FOnTabChange) then
      FOnTabChange(Self, -1);
  end
  else
  begin
    ClampScrollOffset;
    SetActiveTabIndex(LNewActive);
    Invalidate;
  end;

  { 마지막 탭이었으면 WebView2 보호 플래그 설정 (TWorkspaceQueryTab에서 사용) }
  if FTabs.Count = 0 then
    LTab.Tag := 1;

  { 주의: <b>여기서 해제하지 않는다 — 메시지 처리 한가운데일 수 있다.</b>
    <c>Ctrl+W</c> 로 닫으면 키 메시지는 <b>포커스를 가진 편집기</b>의 <c>WndProc</c> 을 타고
    폼의 단축키 처리로 간다. 그 안에서 이 함수가 불려 탭을 <b>동기적으로</b> 해제하면,
    돌아왔을 때 편집기의 <c>inherited WndProc</c> 이 <b>이미 해제된 <c>Self</c></b> 위에서
    계속 돌아 곧바로 죽는다(스택: <c>TObject.InheritsFrom</c> ← <c>TCustomTextEditor.WndProc</c>
    의 <c>inherited</c>).
    탭의 닫기 단추도 같다 — 그쪽은 이 컨트롤의 마우스 처리 한가운데다.
    주의: 그래서 <b>화면에서만 즉시 걷어내고</b> 해제는 메시지가 풀린 뒤로 미룬다. 이 유닛이
      컨텍스트 메뉴 동작을 <c>PostMessage</c> 로 미루는 것과 같은 까닭이다.
    주의: <b>핸들이 없으면 미룰 수 없다</b> — 부칠 곳이 없다. 그때는 그냥 해제한다(핸들이 없다는
      것은 화면에 없다는 뜻이라 메시지 처리 한가운데일 수도 없다). }
  LTab.Visible := False;

  if not HandleAllocated then
  begin
    LTab.Free;

    Exit;
  end;

  { 주의: 미뤄 둔 탭을 <b>다른 누가 먼저 해제할 수 있다</b> — 탭의 소유자가 폼이면, 메시지가 오기 전에 폼이
    닫힐 때 폼이 그 탭을 해제한다. 그 통지를 받아 목록에서 빼지 않으면 같은 탭을 한 번 더 해제한다.
    소유자가 서로 다르면 통지가 저절로 오지 않으므로 직접 청한다. }
  LTab.FreeNotification(Self);
  FPendingFree.Add(LTab);
  PostMessage(Handle, WM_USER + 201, 0, 0);
end;

procedure TPageControl.CreateWnd;
begin
  inherited;

  { 주의: 미뤄 둔 탭 해제는 창에 부친 메시지로 온다. 그 사이에 창이 다시 만들어지면(RecreateWnd) 메시지가 옛 창과
    함께 사라져, 그 탭이 다음 닫기나 컨트롤 소멸 때까지 숨은 채 남는다. 새 창에 다시 부친다. }
  if (FPendingFree <> nil) and (FPendingFree.Count > 0) then
  begin
    PostMessage(Handle, WM_USER + 201, 0, 0);
  end;
end;

procedure TPageControl.WMTabFree(var AMessage: TMessage);
begin
  { 주의: 뒤에서부터 비운다 — 해제 도중에 또 닫히는 일이 있어도 목록이 어긋나지 않는다. }
  while FPendingFree.Count > 0 do
  begin
    var LTab := FPendingFree[FPendingFree.Count - 1];
    FPendingFree.Delete(FPendingFree.Count - 1);

    LTab.Free;
  end;
end;

function TPageControl.CloseReserve: Integer;
begin
  Result := Max(0, Sc(TAB_CLOSE_GAP) + Sc(FTabOptions.FCloseSize) + Sc(TAB_CLOSE_MARGIN) - Sc(FTabOptions.FPadding));
end;

function TPageControl.CloseBtnRectIn(const ATabRect: TRect): TRect;
begin
  var LSize := Sc(FTabOptions.FCloseSize);
  var LCX := ATabRect.Right - Sc(TAB_CLOSE_MARGIN) - LSize div 2;
  var LCY := (ATabRect.Top + ATabRect.Bottom) div 2;
  Result := Rect(LCX - LSize div 2, LCY - LSize div 2,
    LCX + LSize div 2, LCY + LSize div 2);
end;

function TPageControl.ShouldShowCloseButton(ATabIndex: Integer): Boolean;
begin
  { tsCompact 는 닫기 버튼을 두지 않는다 — 폼 에디터형 고정 탭(Code/Design/History). }
  if FTabOptions.FStyle = tsCompact then
    Exit(False);

  { 고정 탭은 닫기 버튼 없음 }
  if (ATabIndex >= 0) and (ATabIndex < FTabs.Count) and FTabs[ATabIndex].Pinned then
    Exit(False);

  case FTabOptions.FCloseStyle of
    tcsNone:
      Result := False;
    tcsAll:
      Result := True;
    tcsActive:
      Result := (ATabIndex = FActiveTabIndex);
    tcsActiveOrHover:
      Result := (ATabIndex = FActiveTabIndex) or (ATabIndex = FHoverTabIndex);
    tcsHover:
      Result := (ATabIndex = FHoverTabIndex);
  else
    Result := True;
  end;
end;

function TPageControl.PageBackgroundColor: TColor;
begin
  { Paint 가 콘텐츠 영역을 지울 때 쓰는 것과 <b>같은 해석</b>이다 — 한쪽만 고치면
    탭과 본문 색이 다시 갈라진다. }
  if not ResolveStyleColor(ResolvedStyle(ssNormal).Bg, PlainColor, Result) then
  begin
    Result := Theme('bg');
  end;
end;

procedure TPageControl.SetActiveTabColor(AValue: TColor);
begin
  if FActiveTabColor <> AValue then
  begin
    FActiveTabColor := AValue;
    Invalidate;
  end;
end;

procedure TPageControl.SetInactiveTabColor(AValue: TColor);
begin
  if FInactiveTabColor <> AValue then
  begin
    FInactiveTabColor := AValue;
    Invalidate;
  end;
end;

{ the user's own change of tab: OnChanging may refuse it }
function TPageControl.NextTabIndex(AGoForward, AWraps: Boolean): Integer;
begin
  Result := NextSelectableTab(FActiveTabIndex, if AGoForward then 1 else -1);
  if (Result = FActiveTabIndex) or (not AWraps and (Result >= 0) and (FActiveTabIndex >= 0) and
    ((Result > FActiveTabIndex) <> AGoForward)) then
    Result := -1;
end;

function TPageControl.ChooseTab(AIndex: Integer): Boolean;
begin
  if AIndex = FActiveTabIndex then
    Exit(True);

  Result := (AIndex >= 0) and (AIndex < FTabs.Count);
  if Result then
    Result := CanChange;
  if Result then
  begin
    ActiveTabIndex := AIndex;
    Change;
  end;
end;

procedure TPageControl.SetActiveTabIndex(AValue: Integer);
var
  I: Integer;
  LRedrawSuspended: Boolean;
begin
  if (AValue < 0) or (AValue >= FTabs.Count) then
    Exit;

  if FActiveTabIndex = AValue then
    Exit;

  { 델파이와 같다: 포커스가 앞 페이지 안에 있었으면 새 페이지의 첫 컨트롤로 간다 }
  var LWindow := WindowControl;
  var LFocusInPage := Assigned(LWindow) and (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) and
    FTabs[FActiveTabIndex].HoldsControl(LWindow.FocusedControl);

  FActiveTabIndex := AValue;

  { 탭 전환 중 N개 탭 Visible 토글 + Reparent 콜백을 단일 commit 으로 묶음 —
    WebView2/Monaco 자식이 Visible False→True 시 잠깐 검은 frame 노출 방지. }
  LRedrawSuspended := HandleAllocated;
  if LRedrawSuspended then
    SendMessage(Handle, WM_SETREDRAW, 0, 0);
  try
    { 콜백 먼저 호출 — ActivateEditor(Reparent)를 탭 표시 전에 완료 }
    if Assigned(FOnTabChange) then
      FOnTabChange(Self, FActiveTabIndex);

    for I := 0 to FTabs.Count - 1 do
      FTabs[I].Visible := (I = FActiveTabIndex);

    { 새로 보이게 된 페이지에 알린다 — 표준 TTabSheet.OnShow 와 같은 시점(자식이 이미
      Visible 이라 그 안에서 크기·포커스를 만져도 된다). }
    if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    begin
      var LSheet := FTabs[FActiveTabIndex];
      if Assigned(LSheet.FOnShow) then
      begin
        LSheet.FOnShow(LSheet);
      end;

      { 처리기가 포커스를 이미 옮겼으면 그대로 둔다 }
      if LFocusInPage and ((LWindow.FocusedControl = nil) or (LWindow.FocusedControl = Self)) then
      begin
        LSheet.SelectFirst;
      end;
    end;

    EnsureTabVisible(FActiveTabIndex);

    { 활성 시트와 그 자식(grid 등)을 현재 클라이언트 크기에 맞춰 재정렬 —
      숨김 상태로 생성/리사이즈된 alClient 자식이 표시 시점에 시트를 꽉 채우도록
      보장(우측/하단 검은 여백 방지). }
    if HandleAllocated and (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    begin
      Realign;                          // 시트(alClient)를 조정된 클라이언트에 맞춤
      FTabs[FActiveTabIndex].Realign;   // 시트 자식 재정렬
    end;
  finally
    if LRedrawSuspended then
    begin
      SendMessage(Handle, WM_SETREDRAW, 1, 0);
      RedrawWindow(Handle, nil, 0,
        RDW_INVALIDATE or RDW_ALLCHILDREN or RDW_UPDATENOW);
    end
    else
      Invalidate;
  end;
end;

procedure TPageControl.PaintTab(AD2D: TD2DCanvas; AIndex, AScreenLeft, ATabW, ATabBarTop: Integer);
begin
  { 주의: 왼쪽 띠는 탭 줄을 거울상으로 얹으므로(TTabStyleRenderer.BarMatrix) 탭 하나를 제자리에서 다시 뒤집어 −90도 회전으로
    되돌린다 — 글자·아이콘만이 아니라 <b>탭 전체</b>다. 그래야 닫기 단추가 글자 끝(위쪽)에 와서 읽는 순서와
    맞는다. 그 대신 눌리는 자리는 CloseBtnHitRectIn 이 같은 뒤집기로 낸다. }
  var LUnmirror := PushUnmirror(AD2D, AScreenLeft, AScreenLeft + ATabW);
  try
    PaintTabBody(AD2D, AIndex, AScreenLeft, ATabW, ATabBarTop);
  finally
    if LUnmirror then
    begin
      AD2D.PopTransform;
    end;
  end;
end;

procedure TPageControl.PaintTabBody(AD2D: TD2DCanvas; AIndex, AScreenLeft, ATabW, ATabBarTop: Integer);
var
  LText: string;
  LTextColor: TColor;
  LIsActive, LIsHover: Boolean;
  LTabRect: TRect;
  LTextX, LTextY: Integer;
begin
  LIsActive := AIndex = FActiveTabIndex;
  LIsHover := AIndex = FHoverTabIndex;
  LTabRect := Rect(AScreenLeft, ATabBarTop, AScreenLeft + ATabW, ATabBarTop + GetTabRowHeight);

  { OwnerDraw 훅 — ADone := True 로 설정하면 기본 렌더를 건너뛰고 사용자 그림만 적용한다. }
  if Assigned(FOnPaintTab) then
  begin
    var LDone := False;
    FOnPaintTab(Self, AD2D, AIndex, LTabRect, LIsActive, LIsHover, LDone);
    if LDone then
    begin
      Exit;
    end;
  end;

  { 주의: 스타일별 배경은 Vcl.TabStyleRenderer 가 단일 출처다 — TTabSet·TTabControl 이 같은
    모양을 쓸 수 있도록 공통화했다(리뷰 225·233·236·454).
    텍스트·아이콘·닫기 버튼·고정 표시는 이 컨트롤에만 있는 요소라 아래에서 계속 그린다. }
  { 주의: 모양 수치는 96DPI 논리값 그대로 넘기고 배율만 함께 준다 — 올리는 것은 렌더러 몫이다. }
  var LShape := TTabStyleRenderer.DefaultParams(FTabOptions.FStyle, tbpTop, Sc(1.0));
  LShape.CornerRadius := FTabOptions.FCornerRadius;
  LShape.Inset := FTabOptions.FInset;
  LShape.ShoulderWidth := FTabOptions.FShoulderWidth;

  if FTabOptions.FPosition = tpBottom then
  begin
    LShape.Position := tbpBottom;
  end
  else
  begin
    LShape.Position := tbpTop;
  end;

  { hover 전환 — 들어오는 탭은 차오르고 나가는 탭은 빠진다. 활성 탭은 선택 상태라 무관하다.
    주의: 모양(LIsHover)은 즉시 바뀌고 색만 흐른다 — 탭 모양이 반쯤 그려지는 중간 상태는 없다. }
  var LTabOverlay := HotPartStyle('tab', AIndex, LIsActive);

  { 프로퍼티가 지정돼 있으면 시트/테마보다 우선한다(프로퍼티 > 시트 > 테마).
    활성 탭의 기본값은 <b>페이지 배경</b>이다 — 토큰을 그대로 쓰면 앱이 Color 를 바꿨을 때
    탭과 본문이 갈라져 '이어진 느낌' 이 사라진다. }
  if LIsActive and (FTabOptions.FStyle = tsPill) then
  begin
    { 알약은 본문과 이어지지 않는다. 강조색 위에 떠 있고, 색을 정한 때만 그 색이다. }
    LTabOverlay.Bg := if FActiveTabColor <> clNone then FActiveTabColor else FTabs[AIndex].TabColor;
  end
  else
  if LIsActive then
  begin
    { 본문이 탭까지 이어져 보이게: 탭에 정한 색, 없으면 페이지를 채운 컨트롤의 바탕색(차트는 흰색이 아니다) }
    var LSheetColor := FTabs[AIndex].TabColor;

    if LSheetColor = clNone then
    begin
      LSheetColor := FTabs[AIndex].FilledColor;
    end;

    { 주의: 채운 컨트롤이 없으면 시트가 실제로 칠하는 색이다 — 스타일의 탭 색(tab.active)이나 이 컨트롤의
      바탕색을 쓰면, 부모 바탕을 따르는 시트(회색 대화상자) 위에서 탭만 흰 상자로 떠 보인다. }
    if LSheetColor = clNone then
    begin
      LSheetColor := FTabs[AIndex].PaintedBgColor;
    end;

    if FActiveTabColor <> clNone then
    begin
      LTabOverlay.Bg := FActiveTabColor;
    end
    else
    if LSheetColor <> clNone then
    begin
      LTabOverlay.Bg := LSheetColor;
    end
    else
    if LTabOverlay.Bg = clNone then
    begin
      LTabOverlay.Bg := PageBackgroundColor;
    end;
  end
  else
  if (FInactiveTabColor <> clNone) and (PartHoverAlpha(AIndex) <= 0) then
  begin
    { 주의: "지금 hover 인가"가 아니라 세기로 판정한다 — LIsHover 로 보면 마우스가 막 빠져나간
      탭이 곧바로 비활성색으로 덮여 빠지는 전환이 사라진다. }
    LTabOverlay.Bg := FInactiveTabColor;
  end;

  if FTabs[AIndex].Highlighted then
  begin
    LTabOverlay.Bg := Theme('accent');
  end;

  if FTabs[AIndex].Highlighted and (FTabOptions.FStyle in [tsFlat, tsUnderline, tsCard, tsPill]) then
  begin
    { 비활성 탭의 바탕을 옅게 칠하거나 칠하지 않는 모양들 — 강조는 그대로 칠한다 }
    AD2D.FillRoundRect(Rect(LTabRect.Left + Sc(2), LTabRect.Top + Sc(3), LTabRect.Right - Sc(2), LTabRect.Bottom - Sc(3)),
      Sc(4), LTabOverlay.Bg);
  end
  else
  begin
    { 강조한 탭은 닫혀 있어도 채운다 }
    TTabStyleRenderer.PaintBackground(AD2D, LTabRect, FTabOptions.FStyle,
      LIsActive, LIsHover or FTabs[AIndex].Highlighted, LShape, LTabOverlay);
  end;

  { 텍스트 색상 }
  if LIsActive then
  begin
    if FTabOptions.FStyle = tsPill then
      LTextColor := TextColorOn(if LTabOverlay.Bg <> clNone then LTabOverlay.Bg else Theme('accent'))
    else
      ResolveStyleColor(LTabOverlay.Fg, Theme('text'), LTextColor);
  end
  else
  if LIsHover then
  begin
    ResolveStyleColor(LTabOverlay.Fg, Theme('text'), LTextColor);
  end
  else
  begin
    ResolveStyleColor(LTabOverlay.Fg, Theme('text.secondary'), LTextColor);
  end;

  if FTabs[AIndex].Highlighted then
  begin
    LTextColor := if TColorArgb.FromColor(ColorToRGB(LTabOverlay.Bg)).IsDark then clWhite else clBlack;
  end;

  { 탭 텍스트 }
  LText := FTabs[AIndex].Caption;

  { 텍스트 — 시각적 탭 영역 기준 수직 가운데 }
  var LTextW := AD2D.TextWidth(LText);
  var LTextH := AD2D.TextHeight('A');
  var LVisTop := ATabBarTop;
  var LVisBot := ATabBarTop + GetTabRowHeight;
  if FTabOptions.FStyle in [tsRounded, tsLine, tsTrapezoid, tsCompact] then
  begin
    if FTabOptions.FPosition = tpBottom then
      Dec(LVisBot, Sc(4))
    else
      Inc(LVisTop, Sc(4));
  end;
  LTextY := LVisTop + (LVisBot - LVisTop - LTextH) div 2;

  { 주의: <b>가용 텍스트 폭은 <c>GetTabWidth</c> 가 더한 것을 그대로 뺀다.</b> 어림한 상수를
    빼면 여백 2배 + 닫기 크기 + 닫기 여백, 아이콘·변경 점·색 태그를 다 담지 못한다.
    주의: <b>MaxWidth 로 잘린 탭에서 드러난다.</b> 잘리지 않은 탭은 폭이 곧 텍스트 폭이라
    남는 자리가 있어 겹침이 보이지 않지만, 캡션이 길어 MaxWidth 에 걸리면 텍스트가
    <b>닫기 버튼 아래로 파고든다</b>.
    주의: 두 계산이 <b>같은 항을 보게</b> 두는 것이 요점이다 — 어림값은 언젠가 반드시 어긋난다.
    주의: 닫기 버튼이 호버에만 보이더라도 자리는 <b>늘</b> 비운다. 보일 때만 비우면 마우스가
    올라갈 때마다 글자가 움찔한다. }
  var LMaxTextW: Integer;
  if FTabOptions.FStyle = tsCompact then
    LMaxTextW := ATabW - Sc(TAB_COMPACT_PAD)
  else
  begin
    LMaxTextW := ATabW - Sc(FTabOptions.FPadding) * 2;

    if FTabs[AIndex].ColorTag <> clNone then
      LMaxTextW := LMaxTextW - Sc(TAB_COLOR_TAG_W);

    if FTabs[AIndex].Modified then
      LMaxTextW := LMaxTextW - Sc(TAB_MODIFIED_DOT + TAB_MODIFIED_GAP);

    if Assigned(ItemIcon(FImagesLink.Images, FTabs[AIndex].ImageIndex,
      FTabs[AIndex].IconName)) then
      LMaxTextW := LMaxTextW - (Sc(FTabOptions.FIconSize) + Sc(TAB_ICON_GAP)) * 2;

    if FTabOptions.FCloseStyle <> tcsNone then
      LMaxTextW := LMaxTextW - CloseReserve;
  end;
  if LMaxTextW < Sc(20) then
  begin
    LMaxTextW := Sc(20);
  end;

  { 말줄임 처리 }
  if LTextW > LMaxTextW then
  begin
    var LEllW := AD2D.TextWidth('...');
    while (LTextW + LEllW > LMaxTextW) and (Length(LText) > 1) do
    begin
      LText := Copy(LText, 1, Length(LText) - 1);
      LTextW := AD2D.TextWidth(LText);
    end;
    LText := LText + '...';
    LTextW := AD2D.TextWidth(LText);
  end;

  { 주의: <b>캡션은 탭 한가운데, 아이콘은 그 위에 겹쳐 그린다</b>(Images/ImageIndex 우선,
    미지정 시 IconName). 아이콘을 캡션과 한 덩이로 묶어 가운데 놓으면 산술적으로는
    맞는데 눈에는 <b>캡션이 치우쳐</b> 보인다 — 탭에서 읽는 것은 캡션이다.
    주의: 겹쳐도 글자를 가리지 않는다 — GetTabWidth 가 아이콘 자리를 <b>양쪽</b>에 비워 둔다. }
  var LIconSize := Sc(FTabOptions.FIconSize);
  var LCloseSize := Sc(FTabOptions.FCloseSize);
  var LTabIcon := ItemIcon(FImagesLink.Images, FTabs[AIndex].ImageIndex, FTabs[AIndex].IconName);
  var LHasIcon := LTabIcon <> nil;
  var LBlockW := LTextW;

  { 주의: <b>변경 표시 점은 탭의 왼쪽 가장자리에 고정한다</b> — 캡션 블록의 일부가 아니다.
    그래서 폭(<c>LBlockW</c>)에도 넣지 않고, 가운데 정렬도 건드리지 않는다.
    주의: <c>GetTabWidth</c> 는 여전히 점 몫만큼 탭을 넓힌다 — 캡션이 점과 겹칠 자리를
    미리 벌어 두는 것이라 그대로 둔다. }
  var LDotD := Sc(TAB_MODIFIED_DOT);
  var LDotGap := Sc(TAB_MODIFIED_GAP);
  var LShowDot := FTabs[AIndex].Modified;

  { 색 태그가 있으면 그 원 뒤에 선다 — 겹치면 어느 쪽이 무슨 뜻인지 알 수 없게 된다. }
  var LDotLeft := AScreenLeft + Sc(TAB_MODIFIED_LEFT);
  if FTabs[AIndex].ColorTag <> clNone then
  begin
    LDotLeft := LDotLeft + Sc(TAB_COLOR_TAG_W);
  end;

  { 닫기 자리가 있으면 그것을 뺀 나머지의 가운데 — 여백이 양쪽에 같다(GetTabWidth 의 CloseReserve) }
  var LCenterW := ATabW;
  if (FTabOptions.FCloseStyle <> tcsNone) and (FTabOptions.FStyle <> tsCompact) then
    LCenterW := LCenterW - CloseReserve;
  var LBlockX := AScreenLeft + (LCenterW - LBlockW) div 2;

  { 주의: 가운데로 세운 캡션이 점 위로 올라오면 오른쪽으로 민다 — 좁은 탭에서만 걸린다. }
  if LShowDot and (LBlockX < LDotLeft + LDotD + LDotGap) then
  begin
    LBlockX := LDotLeft + LDotD + LDotGap;
  end;

  LTextX := LBlockX;

  if LHasIcon then
  begin
    var LIconY := LVisTop + (LVisBot - LVisTop - LIconSize) div 2;
    var LIconPad := Sc(FTabOptions.FPadding);
    if FTabOptions.FStyle = tsCompact then
    begin
      LIconPad := Sc(TAB_COMPACT_PAD);
    end;

    var LIconX: Integer;
    if FTabOptions.FIconPos = tipLeft then
    begin
      LIconX := AScreenLeft + LIconPad;
    end
    else
    begin
      LIconX := AScreenLeft + ATabW - LIconPad - LIconSize;

      { 닫기 버튼이 그 자리에 앉는다 — 겹치면 둘 다 못 알아본다. }
      if (FTabOptions.FCloseStyle <> tcsNone) and (FTabOptions.FStyle <> tsCompact) then
      begin
        LIconX := LIconX - (LCloseSize + Sc(TAB_CLOSE_MARGIN));
      end;
    end;

    LTabIcon.Draw(AD2D, LIconX, LIconY, LIconSize, LTextColor);
  end;
  if LText <> '' then
    AD2D.DrawText(LText, LTextX, LTextY, LTextColor);

  { 변경 표시 — 저장하지 않은 내용이 있다는 점. <b>탭 왼쪽 가장자리에 고정</b>이다.
    색은 기본이 캡션 색이라, 활성/비활성/호버에서 캡션이 흐려질 때 점도 함께 흐려져
    한 덩어리로 읽힌다. TabOptions.ModifiedColor 로 못 박을 수 있다. }
  if LShowDot then
  begin
    var LDotColor := FTabOptions.FModifiedColor;
    if LDotColor = clNone then
    begin
      LDotColor := LTextColor;
    end;

    var LDotCX := LDotLeft + LDotD div 2;
    var LDotCY := LVisTop + (LVisBot - LVisTop) div 2;
    AD2D.FillCircle(LDotCX, LDotCY, LDotD div 2, LDotColor, 1.0);
  end;

  { 닫기 버튼 / 핀 아이콘 — 자리는 CloseBtnRectIn 하나에서 낸다(맞히기·UIA 와 공유). }
  var LCloseRect := CloseBtnRectIn(Rect(AScreenLeft, LVisTop, AScreenLeft + ATabW, LVisBot));
  var LCloseCX := (LCloseRect.Left + LCloseRect.Right) div 2;
  var LCloseCY := (LCloseRect.Top + LCloseRect.Bottom) div 2;

  if FTabs[AIndex].Pinned then
  begin
    { 고정 탭: 닫기 버튼 자리에 압정을 그린다.
      주의: <b>색을 박지 않는다</b> — 박으면 어떤 테마에서도 그 색이다. 고정은 <b>경고가 아니라 상태</b>이므로 글자색 계열로
        은은히 두고, 강조는 활성·호버일 때 진해지는 것으로 낸다. }
    var LPinAlpha: Single := 0.55;

    if LIsActive or LIsHover then
    begin
      LPinAlpha := 1.0;
    end;

    if FTabs[AIndex].ShowsPin then
      AD2D.DrawPin(LCloseCX, LCloseCY, LTextColor, LPinAlpha, Sc(11));
  end
  else
  if ShouldShowCloseButton(AIndex) then
  begin
    AD2D.DrawCloseButton(LCloseCX, LCloseCY, LCloseSize, Sc(6), AIndex = FHoverCloseIndex, Theme('text.secondary'));
  end;

  { 활성 탭 액센트 표시 — 모양은 Vcl.TabStyleRenderer 가 단일 출처다.
    주의: 여기서 스타일별로 따로 그리지 않는다 — 그러면 tpBottom 의 상하 반전 같은 규칙이
      스타일마다 어긋난다. }
  if LIsActive and FShowActiveAccent then
  begin
    var LAccentRect := Rect(AScreenLeft, ATabBarTop,
      AScreenLeft + ATabW, ATabBarTop + GetTabRowHeight);

    { 위치는 배경 렌더에 쓴 LShape 를 그대로 쓴다 — 배경과 액센트가 갈라질 수 없다. }
    TTabStyleRenderer.PaintAccent(AD2D, LAccentRect, FTabOptions.FStyle,
      LShape, Theme('accent'), Sc(FTabOptions.FPadding));
  end;

  { 색상 태그 원 — 왼쪽 12px, 시각적 가운데 }
  if FTabs[AIndex].ColorTag <> clNone then
    AD2D.FillCircle(AScreenLeft + Sc(12 + 3),
      LVisTop + (LVisBot - LVisTop) div 2, Sc(3), FTabs[AIndex].ColorTag);

  { 키보드 커서 — 마우스 호버("가리키는 중")와 뜻이 다르다. 여기는 "←→ 가 여기서
    출발한다" 이므로 컨트롤이 Focused 일 때만, 활성 탭에만 그린다.
    주의: <b>기본은 <u>안 그린다</u></b>(<c>ShowFocusRect</c> 기본 False).
      활성 탭은 이미 색·굵기로 또렷하게 구분되는데 그 위에 점선까지 얹으면
      <b>탭을 한 번 누른 뒤로 계속 남아</b> 지저분해 보인다. 키보드로만 쓰는 자리에서는
      켤 수 있게 프로퍼티로 남겨 두었다. }
  if LIsActive and Focused and Enabled and FShowFocusRect then
  begin
    var LFocusPad := Sc(3);
    AD2D.DrawFocusRect(Rect(AScreenLeft + LFocusPad, LVisTop + LFocusPad,
      AScreenLeft + ATabW - LFocusPad, LVisBot - LFocusPad), LTextColor, 0.55);
  end;
end;

function TPageControl.GetTabAlignment: TTabAlignment;
begin
  Result := FTabOptions.FAlignment;
end;

procedure TPageControl.SetMultiLine(AValue: Boolean);
begin
  if FMultiLine = AValue then
  begin
    Exit;
  end;

  FMultiLine := AValue;
  { 멀티라인에서는 넘길 것이 없다 — 남아 있던 스크롤 위치를 그대로 두면 단일 행으로
    되돌렸을 때 엉뚱한 데서 시작한다. }
  FScrollOffset := 0;

  { 탭 바 높이가 달라지므로 자식 페이지 영역을 다시 잡아야 한다. }
  Realign;
  Invalidate;
end;

function TPageControl.GetTabRowHeight: Integer;
begin
  { 주의: <c>FBarHeight</c> 는 96DPI 논리값이다 — 화면 좌표에 쓰는 자리는 전부 이 함수를 거친다.
    필드를 그대로 쓰면 125% 에서 글자만 커지고 탭 줄은 30px 에 머문다. }
  Result := Sc(FTabOptions.FBarHeight);
end;

function TPageControl.GetTabBarHeightSetting: Integer;
begin
  Result := FTabOptions.FBarHeight;
end;

procedure TPageControl.RebuildRowLayout;
begin
  SetLength(FRowOfTab, FTabs.Count);
  SetLength(FRowLeftOfTab, FTabs.Count);
  FRowCount := 1;

  if FTabs.Count = 0 then
  begin
    Exit;
  end;

  var LAreaW := GetTabsAreaWidth;

  if not FMultiLine then
  begin
    { 단일 행 — 누적 폭이 곧 x 다. 호출부가 모드를 따지지 않게 여기서도 채운다. }
    var LX := 0;
    for var I := 0 to FTabs.Count - 1 do
    begin
      FRowOfTab[I] := 0;
      FRowLeftOfTab[I] := LX;
      Inc(LX, GetTabWidth(I));
    end;

    Exit;
  end;

  var LRow := 0;
  var LX := 0;
  for var I := 0 to FTabs.Count - 1 do
  begin
    var LW := GetTabWidth(I);

    { 주의: 폭 0(감춘 탭)은 줄을 바꾸지 않는다 — 바꾸면 안 보이는 탭 때문에 빈 행이 생긴다. }
    if (LW > 0) and (LX > 0) and (LX + LW > LAreaW) then
    begin
      Inc(LRow);
      LX := 0;
    end;

    FRowOfTab[I] := LRow;
    FRowLeftOfTab[I] := LX;
    Inc(LX, LW);
  end;

  FRowCount := LRow + 1;
end;

function TPageControl.GetTabRowCount: Integer;
begin
  RebuildRowLayout;
  Result := FRowCount;
end;

function TPageControl.TabScreenRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
  begin
    Exit;
  end;

  var LLeft := GetTabScreenLeft(AIndex);
  var LTop := GetTabScreenTop(AIndex);
  Result := TabBarRectToClient(Rect(LLeft, LTop, LLeft + GetTabWidth(AIndex), LTop + GetTabRowHeight));
end;

function TPageControl.StandsFor: TCommonControlKind;
begin
  Result := cckTab;
end;

procedure TPageControl.DefaultHandler(var AMessage);
begin
  if not HandleTabMessage(Self, TMessage(AMessage)) then
    inherited DefaultHandler(AMessage);
end;

function TPageControl.TabAtPos(AX, AY: Integer): Integer;
begin
  { HitTestTab 은 한 줄일 때 x 만 본다 — 띠 밖(페이지 안)의 점이 그 위의 탭이 된다 }
  if not InTabBarBand(AX, AY) then
  begin
    Exit(-1);
  end;

  var LBar := ClientToTabBar(TPoint.Create(AX, AY));
  Result := HitTestTab(LBar.X, LBar.Y);
end;

function TPageControl.TabRect(AIndex: Integer): TRect;
begin
  Result := TabScreenRect(AIndex);
end;

function TPageControl.GetTabBarHeight: Integer;
begin
  Result := GetTabRowHeight;
  if FMultiLine then
  begin
    RebuildRowLayout;
    Result := Result * FRowCount;
  end;
end;

function TPageControl.GetTabCloseStyle: TTabCloseStyle;
begin
  Result := FTabOptions.FCloseStyle;
end;

function TPageControl.GetTabMarginStart: Integer;
begin
  Result := FTabOptions.FMarginStart;
end;

function TPageControl.GetTabMaxWidth: Integer;
begin
  Result := FTabOptions.FMaxWidth;
end;

function TPageControl.GetTabMinWidth: Integer;
begin
  Result := FTabOptions.FMinWidth;
end;

function TPageControl.GetTabPadding: Integer;
begin
  Result := FTabOptions.FPadding;
end;

function TPageControl.GetTabPosition: TTabPosition;
begin
  Result := FTabOptions.FPosition;
end;

function TPageControl.GetTabStyle: TTabStyle;
begin
  Result := FTabOptions.FStyle;
end;

procedure TPageControl.SetTabAlignment(AValue: TTabAlignment);
begin
  FTabOptions.FAlignment := AValue;
end;

procedure TPageControl.SetTabBarHeight(AValue: Integer);
begin
  FTabOptions.SetBarHeight(AValue);
end;

function TPageControl.EffectiveTabHeight: Integer;
begin
  Result := 0;
end;

procedure TPageControl.SetTabHeight(AValue: Integer);
begin
  if IsAlsoSetByFormFile(Self, 'TabBarHeight') or IsAlsoSetByFormFile(Self, 'TabOptions.BarHeight') then
  begin
    Exit;
  end;

  TabBarHeight := if AValue > 0 then AValue else TAB_BAR_H;
end;

function TPageControl.GetFixedTabWidth: Integer;
begin
  Result := if TabMinWidth = TabMaxWidth then TabMinWidth else 0;
end;

procedure TPageControl.SetFixedTabWidth(AValue: Integer);
begin
  if not (IsAlsoSetByFormFile(Self, 'TabMinWidth') or IsAlsoSetByFormFile(Self, 'TabOptions.MinWidth')) then
  begin
    TabMinWidth := Max(0, AValue);
  end;

  if not (IsAlsoSetByFormFile(Self, 'TabMaxWidth') or IsAlsoSetByFormFile(Self, 'TabOptions.MaxWidth')) then
  begin
    TabMaxWidth := Max(0, AValue);
  end;
end;

procedure TPageControl.SetTabBarText(const AValue: string);
begin
  if FTabBarText <> AValue then
  begin
    FTabBarText := AValue;
    Invalidate;
  end;
end;

procedure TPageControl.SetTabCloseStyle(AValue: TTabCloseStyle);
begin
  FTabOptions.FCloseStyle := AValue;
end;

procedure TPageControl.SetTabMarginStart(AValue: Integer);
begin
  FTabOptions.MarginStart := AValue;
end;

procedure TPageControl.SetTabMaxWidth(AValue: Integer);
begin
  FTabOptions.MaxWidth := AValue;
end;

procedure TPageControl.SetTabMinWidth(AValue: Integer);
begin
  FTabOptions.MinWidth := AValue;
end;

procedure TPageControl.SetTabPadding(AValue: Integer);
begin
  FTabOptions.Padding := AValue;
end;

procedure TPageControl.SetTabPosition(AValue: TTabPosition);
begin
  FTabOptions.SetPosition(AValue);
end;

procedure TPageControl.SetTabStyle(AValue: TTabStyle);
begin
  FTabOptions.SetStyle(AValue);
end;

function TPageControl.NavButtonsActive: Boolean;
begin
  { 주의: tsbNever 면 자리도 잡지 않는다. 그리기(PaintTabBar)만 이 모드를 보고
    <b>영역 계산이 보지 않으면</b>, 버튼을 안 그리면서 폭은 그대로 뺏는다. 클릭 판정도 같은 함수를 쓰므로
    여기서 한 번에 맞춘다(안 그러면 아무것도 없는 자리가 클릭을 먹는다). }
  { 주의: 멀티라인이면 넘길 것이 없으므로 스크롤 버튼은 <b>존재하지 않는다</b> —
    그리기·폭 확보·클릭 판정이 모두 이 함수를 지나므로 여기 한 곳에서 끊는다.
    ScrollButtonMode 를 tsbAlways 로 두어도 멀티라인이 이긴다. }
  Result := FShowNavButtons and (FTabOptions.FStyle <> tsCompact)
    and (FScrollButtonMode <> tsbNever) and not FMultiLine;
end;

function TPageControl.GetTabScreenLeft(AIndex: Integer): Integer;
var
  I: Integer;
begin
  if FMultiLine then
  begin
    { 멀티라인은 접어서 다 보이므로 스크롤도 우측 몰아넣기도 없다 — 행 안에서의 x 뿐이다. }
    RebuildRowLayout;
    Result := GetTabsAreaLeft;
    if (AIndex >= 0) and (AIndex < Length(FRowLeftOfTab)) then
    begin
      Inc(Result, FRowLeftOfTab[AIndex]);
    end;

    Exit;
  end;

  Result := GetTabsAreaLeft;
  if FTabOptions.FAlignment = taTabRight then
  begin
    var LTotalW := GetTotalTabsWidth;
    var LAreaW := GetTabsAreaRight - GetTabsAreaLeft;
    if LTotalW < LAreaW then
      Inc(Result, LAreaW - LTotalW);
  end;
  for I := 0 to AIndex - 1 do
    Result := Result + GetTabWidth(I);
  Result := Result - FScrollOffset;
end;

function TPageControl.GetTabScreenTop(AIndex: Integer): Integer;
begin
  { 탭 바의 시작 y — 아래쪽 탭이면 바 전체 높이만큼 올라간 자리다. }
  if FTabOptions.FPosition = tpBottom then
  begin
    Result := Height - GetTabBarHeight;
  end
  else
  begin
    Result := 0;
  end;

  if not FMultiLine then
  begin
    Exit;
  end;

  RebuildRowLayout;
  if (AIndex >= 0) and (AIndex < Length(FRowOfTab)) then
  begin
    Inc(Result, FRowOfTab[AIndex] * GetTabRowHeight);
  end;
end;

function TPageControl.GetTabWidth(AIndex: Integer): Integer;
var
  LText: string;
begin
  { 주의: 감춘 탭은 폭이 0 이다 — 위치 누적(GetTabScreenLeft)·히트테스트가 모두 이 값을
    쓰므로 여기 한 곳만 막으면 자리도 안 차지하고 클릭도 받지 않는다. }
  if not FTabs[AIndex].TabVisible then
  begin
    Exit(0);
  end;

  ValidateTabWidthCache;
  if FTabs[AIndex].FCachedWidth > 0 then
    Exit(FTabs[AIndex].FCachedWidth);

  LText := FTabs[AIndex].Caption;

  { tsCompact 는 좁은 좌우 여백을 쓰고, 닫기 버튼·MinWidth 를 무시해 텍스트에 딱 맞는
    좁은 탭을 만든다(폼 에디터 하단 탭처럼). 그 외 스타일은 기존 계산 그대로. }
  var LCompact := FTabOptions.FStyle = tsCompact;
  if LCompact then
    Result := MeasureTextWidth(LText) + Sc(TAB_COMPACT_PAD) * 2
  else
    Result := MeasureTextWidth(LText) + Sc(FTabOptions.FPadding) * 2;

  { 색상 태그 원 영역 }
  if FTabs[AIndex].ColorTag <> clNone then
    Result := Result + Sc(TAB_COLOR_TAG_W);

  { 변경 표시 점 — 캡션 뒤에 붙으므로 폭을 늘려야 텍스트가 밀려 말줄임되지 않는다.
    주의: SetModified 가 FCachedWidth 를 버리는 것이 이 때문이다. }
  if FTabs[AIndex].Modified then
    Result := Result + Sc(TAB_MODIFIED_DOT + TAB_MODIFIED_GAP);

  { 주의: <b>아이콘 자리는 <u>양쪽</u>에 비운다</b> — 아이콘은 한쪽에만 그리는데도 그렇다.
    캡션은 탭 한가운데 서므로(PaintTab), 한쪽만 비우면 가운데가 아이콘 쪽으로 밀려
    <b>글자가 아이콘을 침범한다</b>. 양쪽을 같이 비워야 가운데가 실제 가운데가 된다.
    주의: PaintTab 의 가용 폭 계산도 <b>같은 항</b>을 뺀다 — 어긋나면 말줄임이 빗나간다. }
  if Assigned(ItemIcon(FImagesLink.Images, FTabs[AIndex].ImageIndex, FTabs[AIndex].IconName)) then
    Result := Result + (Sc(FTabOptions.FIconSize) + Sc(TAB_ICON_GAP)) * 2;

  { 닫기 자리는 오른쪽 여백을 대신한다(TAB_CLOSE_GAP) }
  if (FTabOptions.FCloseStyle <> tcsNone) and not LCompact then
    Result := Result + CloseReserve;

  if (Result < Sc(FTabOptions.FMinWidth)) and not LCompact then
    Result := Sc(FTabOptions.FMinWidth);
  if (Sc(FTabOptions.FMaxWidth) > 0) and (Result > Sc(FTabOptions.FMaxWidth)) then
    Result := Sc(FTabOptions.FMaxWidth);

  FTabs[AIndex].FCachedWidth := Result;
end;

procedure TPageControl.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { 주의: 폭 캐시는 옛 배율로 잰 값이다. 버리지 않으면 글꼴만 커지고 탭은 그대로라
    캡션이 잘린다(모니터 이동에서 실제로 그렇게 된다). }
  InvalidateTabMetrics;

  { 주의: 탭 줄 높이가 배율을 따르므로 페이지 영역도 다시 잡는다. VCL 은 inherited 안의
    EnableAlign 에서 정렬하는데, 앱 줌(ZoomFactor)은 조상이 그 <b>뒤에</b> 누적하므로
    그때의 정렬은 옛 탭 높이로 끝난다. }
  if not (csLoading in ComponentState) then
  begin
    Realign;
  end;

  Invalidate;
end;

function TPageControl.NextSelectableTab(AFrom: Integer; ADelta: Integer): Integer;
begin
  Result := -1;
  if FTabs.Count = 0 then
  begin
    Exit;
  end;

  var LIdx := AFrom;
  if LIdx < 0 then
  begin
    LIdx := -ADelta;
  end;

  for var I := 1 to FTabs.Count do
  begin
    LIdx := (LIdx + ADelta + FTabs.Count) mod FTabs.Count;
    if FTabs[LIdx].TabVisible and FTabs[LIdx].Enabled then
    begin
      Exit(LIdx);
    end;
  end;
end;

procedure TPageControl.SelectNextPage(AGoForward: Boolean);
begin
  if AGoForward then
  begin
    for var I := FActiveTabIndex + 1 to FTabs.Count - 1 do
    begin
      if FTabs[I].TabVisible then
      begin
        ChooseTab(I);

        Exit;
      end;
    end;
  end
  else
  begin
    for var I := FActiveTabIndex - 1 downto 0 do
    begin
      if FTabs[I].TabVisible then
      begin
        ChooseTab(I);

        Exit;
      end;
    end;
  end;
end;

procedure TPageControl.ActivateNearestVisibleTab(AFrom: Integer);
begin
  { 오른쪽부터 찾고 없으면 왼쪽 — 탭을 닫을 때 눈이 따라가는 방향과 같다. }
  for var I := AFrom + 1 to FTabs.Count - 1 do
  begin
    if FTabs[I].TabVisible then
    begin
      ActiveTabIndex := I;

      Exit;
    end;
  end;

  for var I := AFrom - 1 downto 0 do
  begin
    if FTabs[I].TabVisible then
    begin
      ActiveTabIndex := I;

      Exit;
    end;
  end;
end;

procedure TPageControl.ValidateTabWidthCache;
begin
  if (FTabWidthPPI = CurrentPPI) and (FTabWidthFontSize = Font.Size) and
    (FTabWidthFontStyle = Font.Style) and (FTabWidthFontName = Font.Name) then
  begin
    Exit;
  end;

  for var I := 0 to FTabs.Count - 1 do
  begin
    FTabs[I].FCachedWidth := 0;
  end;

  FTabWidthPPI := CurrentPPI;
  FTabWidthFontSize := Font.Size;
  FTabWidthFontStyle := Font.Style;
  FTabWidthFontName := Font.Name;
end;

procedure TPageControl.InvalidateTabMetrics;
begin
  // 아이콘·닫기 버튼 등 폭에 영향을 주는 옵션 변경 시: 모든 탭 폭 캐시를 비우고 재정렬·재그림.
  for var I := 0 to FTabs.Count - 1 do
    FTabs[I].FCachedWidth := 0;

  Realign;
  EnsureTabVisible(FActiveTabIndex);
  Invalidate;
end;

procedure TPageControl.ShowTabPreview(ATabIndex: Integer);
begin
  if not FTabOptions.FShowPreview then
    Exit;

  if (ATabIndex < 0) or (ATabIndex >= FTabs.Count) then
    Exit;

  // 액티브 탭은 이미 내용이 보이므로 미리보기 제외.
  if ATabIndex = FActiveTabIndex then
    Exit;

  // 이미지 제공 이벤트가 없으면 표시할 내용이 없으므로 미리보기 안 함.
  if not Assigned(FOnTabPreview) then
    Exit;

  // 소비자가 탭 내용을 그릴 비트맵(크기·비율은 소비자가 결정).
  var LImage := TBitmap.Create;
  try
    LImage.PixelFormat := pf32bit;
    var LShow := True;
    FOnTabPreview(Self, ATabIndex, LImage, LShow);

    if not LShow then
    begin
      HideTabPreview;
      Exit;
    end;

    if (LImage.Width <= 0) or (LImage.Height <= 0) then
      Exit;

    if FPreviewWindow = nil then
      FPreviewWindow := TTabPreviewWindow.CreatePreview;

    // 위치 — 탭 바로 아래.
    var LTabLeft := GetTabScreenLeft(ATabIndex);
    { 미리보기는 <b>그 탭이 있는 행</b> 바로 아래에 띄운다 — 바 상단 기준으로 두면
      멀티라인 둘째 행 탭에서 창이 탭을 덮는다. }
    var LPt := ClientToScreen(Point(LTabLeft,
      GetTabScreenTop(ATabIndex) + GetTabRowHeight + Sc(2)));
    var LAnchorRight := False;

    { 세로 띠는 탭의 내용 쪽 옆에 띄운다 — 오른쪽 띠는 창의 <b>오른쪽 끝</b>을 탭 왼쪽에 맞춘다. }
    if IsVerticalTabBar then
    begin
      var LCell := TabScreenRect(ATabIndex);
      if FTabOptions.FPosition = tpLeft then
      begin
        LPt := ClientToScreen(Point(LCell.Right + Sc(2), LCell.Top));
      end
      else
      begin
        LPt := ClientToScreen(Point(LCell.Left - Sc(2), LCell.Top));
        LAnchorRight := True;
      end;
    end;

    TTabPreviewWindow(FPreviewWindow).ShowImage(LPt.X, LPt.Y, LImage, LAnchorRight);
    FPreviewTabIndex := ATabIndex;
  finally
    LImage.Free;   // 창이 Assign 으로 사본 보관 → 원본은 즉시 해제
  end;
end;

procedure TPageControl.HideTabPreview;
begin
  if HandleAllocated then
    KillTimer(Handle, PREVIEW_TIMER_ID);
  FPreviewTabIndex := -1;
  if FPreviewWindow <> nil then
    TTabPreviewWindow(FPreviewWindow).HidePreview;
end;

{ 주의: <b>원본을 그대로 들고 있는다</b> — 줄이는 것은 고스트가 그릴 때 D2D 가 한다
  (RenderDragGhost). 여기서 미리 축소본을 구우면 굽는 자리가 둘이 되고
  고스트의 표면 크기와 이 비트맵의 크기가 어긋날 여지가 생긴다. }
procedure TPageControl.BuildDetachPreview(ATabIndex: Integer);
begin
  // detach 고스트에 쓸 탭 내용 미리보기(OnTabPreview) 이미지를 받아 둔다.
  FreeAndNil(FDetachBitmap);
  if (ATabIndex < 0) or (ATabIndex >= FTabs.Count) or not Assigned(FOnTabPreview) then
  begin
    Exit;
  end;

  var LImg := TBitmap.Create;
  var LKeep := False;
  try
    LImg.PixelFormat := pf32bit;
    var LShow := True;
    FOnTabPreview(Self, ATabIndex, LImg, LShow);
    LKeep := LShow and (LImg.Width > 0) and (LImg.Height > 0);
  finally
    if LKeep then
    begin
      FDetachBitmap := LImg;
    end
    else
    begin
      LImg.Free;
    end;
  end;
end;

{ ---- Icon button drawing ---- }

{ ---- Hit testing ---- }

function TPageControl.ButtonHitRadius: Integer;
begin
  { hit.min(40)까지 넓히고 싶지만 네비 버튼의 중심 간격이 BTN_DIAM + BTN_GAP 이라 그 이상
    넓히면 옆 버튼과 판정이 겹쳐 서로의 클릭을 훔친다. 겹치지 않는 최대치로 클램프하고,
    세로는 탭바 높이를 넘지 않게 한 번 더 클램프한다(넘치면 탭바 밖까지 판정이 번진다).
    주의: 세 값 모두 96DPI 논리값을 Sc() 로 올려 화면 px 로 비교한다 — hit.min 은 HitMin 이
    아니라 ThemeMetric 을 Sc() 로 올린다(HitMin 은 앱 줌을 모른다). }
  Result := System.Math.Min(Sc(ThemeMetric('hit.min', 40)), Sc(BTN_DIAM) + Sc(BTN_GAP)) div 2;
  Result := System.Math.Min(Result, GetTabRowHeight div 2);
end;

function TPageControl.AddButtonHitRect: TRect;
begin
  { [+] 버튼의 클릭 판정 사각형(탭바 로컬 좌표). 시각 반경(BTN_DIAM div 2)은 그대로 두고
    판정 반경만 ButtonHitRadius 로 넓힌다. 중심 계산은 MouseDown(클릭)·MouseMove(호버) 가
    각자 복제하던 것을 여기 하나로 모은 것이다. }
  var LAddScrolled := GetTabsAreaLeft + GetTotalTabsWidth - FScrollOffset + Sc(4);
  var LAddFixed := GetTabsAreaRight + Sc(2);
  var LAddX := System.Math.Min(LAddScrolled, LAddFixed);

  var LCX := LAddX + Sc(BTN_DIAM) div 2;
  var LCY := GetTabRowHeight div 2;
  var LR := ButtonHitRadius;

  Result := Rect(LCX - LR, LCY - LR, LCX + LR, LCY + LR);
end;

function TPageControl.HitTestScrollLeft(AX, AY: Integer): Boolean;
var
  LNavX, LBtnCY, LR, LBase: Integer;
begin
  LBase := ToolbarOrigin;

  { ‹ 를 그리지 않았으면 그 자리는 › 의 것이다(HitTestScrollRight). }
  if (FScrollButtonMode = tsbAuto) and not CanScrollLeft then
  begin
    Exit(False);
  end;

  LNavX := LBase + Sc(BTN_GAP) + Sc(BTN_DIAM) div 2;

  // › 를 그리지 않으면 ‹ 는 오른쪽 자리에 그려진다(PaintTabBar) — 판정도 그 자리를 본다.
  if (FScrollButtonMode = tsbAuto) and not CanScrollRight then
  begin
    Inc(LNavX, Sc(BTN_DIAM) + Sc(BTN_GAP));
  end;

  LBtnCY := GetTabRowHeight div 2;
  LR := ButtonHitRadius;
  Result := (AX >= LNavX - LR) and (AX <= LNavX + LR) and
            (AY >= LBtnCY - LR) and (AY <= LBtnCY + LR);
end;

function TPageControl.HitTestScrollRight(AX, AY: Integer): Boolean;
var
  LNavX, LBtnCY, LR, LBase: Integer;
begin
  LBase := ToolbarOrigin;

  LNavX := LBase + Sc(BTN_GAP) + Sc(BTN_DIAM) + Sc(BTN_GAP) + Sc(BTN_DIAM) div 2;

  { 주의: <b>그리는 자리와 같아야 한다</b> — 다르면 보이는 › 가 눌리지 않는다.
    tsbAuto 는 왼쪽으로 넘길 것이 없으면 ‹ 를 그리지 않고 › 를 <b>그 자리로 당겨</b> 그린다(PaintTabBar).
    판정이 늘 두 번째 자리를 보면 보이는 › 가 빈자리가 된다. }
  if (FScrollButtonMode = tsbAuto) and not CanScrollLeft then
  begin
    Dec(LNavX, Sc(BTN_DIAM) + Sc(BTN_GAP));
  end;

  LBtnCY := GetTabRowHeight div 2;
  LR := ButtonHitRadius;
  Result := (AX >= LNavX - LR) and (AX <= LNavX + LR) and
            (AY >= LBtnCY - LR) and (AY <= LBtnCY + LR);
end;

function TPageControl.HitTestTab(AX, AY: Integer): Integer;
var
  LAbsX: Integer;
  LLeft, I, LW: Integer;
  LAreaLeft, LAreaRight: Integer;
begin
  Result := -1;
  LAreaLeft := GetTabsAreaLeft;
  LAreaRight := GetTabsAreaRight;

  if (AX < LAreaLeft) or (AX >= LAreaRight) then
    Exit;

  { 주의: 멀티라인은 x 만으로 판별할 수 없다 — 같은 x 에 행 수만큼 탭이 겹쳐 있다.
    y 를 안 보면 어느 행을 눌러도 <b>첫 행의 탭</b>이 선택된다. }
  if FMultiLine then
  begin
    RebuildRowLayout;

    var LBarTop := 0;
    if FTabOptions.FPosition = tpBottom then
    begin
      LBarTop := Height - GetTabBarHeight;
    end;

    var LRowH := GetTabRowHeight;
    if LRowH <= 0 then
    begin
      Exit;
    end;

    var LRow := (AY - LBarTop) div LRowH;
    if (AY < LBarTop) or (LRow < 0) or (LRow >= FRowCount) then
    begin
      Exit;
    end;

    for I := 0 to FTabs.Count - 1 do
    begin
      LW := GetTabWidth(I);
      if (LW > 0) and (FRowOfTab[I] = LRow) then
      begin
        var LX := LAreaLeft + FRowLeftOfTab[I];
        if (AX >= LX) and (AX < LX + LW) then
        begin
          Exit(I);
        end;
      end;
    end;

    Exit;
  end;

  LAbsX := (AX - LAreaLeft) + FScrollOffset;

  LLeft := 0;
  if FTabOptions.FAlignment = taTabRight then
  begin
    var LTotalW := GetTotalTabsWidth;
    var LAreaW := LAreaRight - LAreaLeft;
    if LTotalW < LAreaW then
      LLeft := LAreaW - LTotalW;
  end;
  for I := 0 to FTabs.Count - 1 do
  begin
    LW := GetTabWidth(I);
    if (LAbsX >= LLeft) and (LAbsX < LLeft + LW) then
      Exit(I);
    LLeft := LLeft + LW;
  end;
end;

function TPageControl.HitTestClose(AX, AY: Integer): Integer;
var
  LAbsTabLeft: Integer;
  LTabW: Integer;
  LCloseScreenX, LCloseY: Integer;
  LScreenTabLeft: Integer;
  LAreaLeft, LAreaRight: Integer;
  I: Integer;
begin
  Result := -1;
  LAreaLeft := GetTabsAreaLeft;
  LAreaRight := GetTabsAreaRight;

  LAbsTabLeft := 0;
  if FTabOptions.FAlignment = taTabRight then
  begin
    var LTotalW := GetTotalTabsWidth;
    var LAreaW := LAreaRight - LAreaLeft;
    if LTotalW < LAreaW then
      LAbsTabLeft := LAreaW - LTotalW;
  end;
  for I := 0 to FTabs.Count - 1 do
  begin
    LTabW := GetTabWidth(I);
    LScreenTabLeft := LAreaLeft + LAbsTabLeft - FScrollOffset;

    var LCloseSize := Sc(FTabOptions.FCloseSize);

    { 주의: 멀티라인이면 탭의 실제 자리를 물어야 한다 — 누적 x 와 바 상단으로 계산하면
      둘째 행부터 닫기 버튼 판정이 첫 행 자리에 남아, 보이는 곳과 눌리는 곳이 갈린다. }
    if FMultiLine then
    begin
      LScreenTabLeft := GetTabScreenLeft(I);
    end;

    var LBtn := CloseBtnHitRectIn(Rect(LScreenTabLeft, GetTabScreenTop(I),
      LScreenTabLeft + LTabW, GetTabScreenTop(I) + GetTabRowHeight));
    LCloseScreenX := LBtn.Left;
    LCloseY := LBtn.Top;

    if ShouldShowCloseButton(I) and
       (AX >= LCloseScreenX) and (AX <= LCloseScreenX + LCloseSize) and
       (AY >= LCloseY) and (AY <= LCloseY + LCloseSize) and
       (LCloseScreenX >= LAreaLeft) and (LCloseScreenX + LCloseSize <= LAreaRight) then
      Exit(I);

    LAbsTabLeft := LAbsTabLeft + LTabW;
  end;
end;

procedure TPageControl.HitTestToolbar(AX, AY: Integer;
  out AItemIndex: Integer; out AZone: TToolbarHitZone);
var
  LX, I, LW: Integer;
  LItem: TToolbarItem;
  LBtnCY, LR: Integer;
begin
  AItemIndex := -1;
  AZone := thzNone;

  LBtnCY := GetTabRowHeight div 2;
  LR := GetTabRowHeight div 2;

  if (AY < LBtnCY - LR) or (AY > LBtnCY + LR) then
    Exit;

  LX := ToolbarItemsLeft;

  for I := 0 to FToolbarItems.Count - 1 do
  begin
    LItem := FToolbarItems[I];
    if not LItem.Visible then
      Continue;

    LW := GetToolbarItemWidth(LItem);

    if (AX >= LX) and (AX < LX + LW) then
    begin
      AItemIndex := I;

      if LItem.Kind = tikSplitButton then
      begin
        if AX < LX + Sc(BTN_DIAM) then
          AZone := thzMain
        else
          AZone := thzDropdown;
      end
      else
        AZone := thzMain;

      Exit;
    end;

    LX := LX + LW + Sc(BTN_GAP);
  end;
end;

{ ---- Mouse ---- }

procedure TPageControl.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
var
  LTabBarTop: Integer;
  LCloseIdx, LTabIdx: Integer;
  LItemIdx: Integer;
  LZone: TToolbarHitZone;
  LItem: TToolbarItem;
  LPt: TPoint;
  LLocalX, LLocalY: Integer;
begin
  { 주의: 디자인타임 — 탭을 고르기만 한다. 닫기 단추·도구 모음은 누르지 않는다: 닫기는 디자이너 모르게 컴포넌트를
    지운다(DFM 과 어긋남). 페이지 추가·삭제는 우클릭 명령(디자인 패키지)으로. }
  if csDesigning in ComponentState then
  begin
    var LDesignIdx := TabAtPos(AX, AY);
    if (AButton = mbLeft) and (LDesignIdx >= 0) and (LDesignIdx <> FActiveTabIndex) then
    begin
      SetActiveTabIndex(LDesignIdx);
      var LForm := GetParentForm(Self);
      if Assigned(LForm) and Assigned(LForm.Designer) then
      begin
        LForm.Designer.Modified;
      end;
    end;

    Exit;
  end;

  { tsNone: 탭바 없음 — 탭바 히트테스트 건너뜀 }
  if FTabOptions.FStyle = tsNone then
  begin
    inherited;
    Exit;
  end;

  { 판정도 그리기와 같은 스크롤 위치를 보게 먼저 맞춘다(PaintTabBarArea 와 같은 호출). }
  if SyncActiveTabScroll then
  begin
    Invalidate;
  end;

  { 탭바 영역 판정 }
  if FTabOptions.FPosition = tpBottom then
    LTabBarTop := Height - GetTabRowHeight
  else
    LTabBarTop := 0;

  { 주의: 판정은 탭 줄 좌표로 한다 — 세로 띠도 그리기와 같은 좌표라 보이는 곳과 눌리는 곳이 갈리지 않는다.
    위·아래 탭 줄은 이 좌표가 클라이언트 좌표 그대로다. }
  var LBar := ClientToTabBar(Point(AX, AY));

  if (LBar.Y < LTabBarTop) or (LBar.Y >= LTabBarTop + GetTabRowHeight) then
  begin
    inherited;
    Exit;
  end;

  { 탭바 로컬 좌표 }
  LLocalX := LBar.X;
  LLocalY := LBar.Y - LTabBarTop;

  { [platform] 가운데 단추: 그 탭을 닫는다(브라우저·VS·델파이처럼). 닫기 단추와 같은 길(CloseTab) — 고정 탭·
    OnBeforeTabClose 판정을 그대로 거친다. 닫기 단추가 없는 탭은 닫지 않는다. }
  if AButton = mbMiddle then
  begin
    LTabIdx := HitTestTab(LLocalX, LLocalY);
    if (LTabIdx >= 0) and ShouldShowCloseButton(LTabIdx) then
    begin
      CloseTab(LTabIdx);
    end;
    Exit;
  end;

  { 우클릭 컨텍스트 메뉴 }
  if AButton = mbRight then
  begin
    { 옵션이 꺼져 있으면 우클릭에 반응하지 않는다(메뉴를 앱 메인메뉴로만 제공하려는 경우). }
    if not FTabOptions.FShowContextMenu then
    begin
      Exit;
    end;

    LTabIdx := HitTestTab(LLocalX, LLocalY);
    if LTabIdx >= 0 then
    begin
      FContextTabIndex := LTabIdx;

      { 고정/해제 캡션 토글 }
      if FTabs[LTabIdx].Pinned then
        FCtxPin.Caption := SLangDef('tab.unpin', '고정 해제')
      else
        FCtxPin.Caption := SLangDef('tab.pin', '고정');
      FCtxPin.Enabled := FTabs[LTabIdx].ShowsPin;

      { 고정 탭은 닫기 불가 }
      FCtxClose.Enabled := not FTabs[LTabIdx].Pinned and FTabs[LTabIdx].CanClose;
      FCtxCloseOthers.Enabled := False;
      FCtxCloseRight.Enabled := False;
      for var Index := 0 to FTabs.Count - 1 do
        if (Index <> LTabIdx) and not FTabs[Index].Pinned and FTabs[Index].CanClose then
        begin
          FCtxCloseOthers.Enabled := True;
          if Index > LTabIdx then
            FCtxCloseRight.Enabled := True;
        end;
      FCtxCloseAll.Enabled := FCtxClose.Enabled or FCtxCloseOthers.Enabled;

      LPt := ClientToScreen(Point(AX, AY));
      FContextMenu.Popup(LPt.X, LPt.Y);
    end;

    Exit;
  end;

  if AButton <> mbLeft then
    Exit;

  { [+] 새 탭 버튼 — 클릭·호버가 각자 중심을 계산하던 것을 AddButtonHitRect 하나로 모았다 }
  if HasAddButton and FAddButtonEnabled then
  begin
    if AddButtonHitRect.Contains(Point(LLocalX, LLocalY)) then
    begin
      // 주의: 핸들러 없이도 버튼은 보인다(HasAddButton 참조) — 그러니 여기서 확인한다.
      if Assigned(FOnAddTabClick) then
      begin
        FOnAddTabClick(Self);
      end;

      Exit;
    end;
  end;

  { ▾ 탭 목록 — 좌측 고정 버튼 }
  if HitTestTabListButton(LLocalX, LLocalY) then
  begin
    FPressTabList := True;
    Invalidate;
    ShowTabListPopup;
    FPressTabList := False;
    Invalidate;
    Exit;
  end;

  { ← 스크롤 왼쪽 }
  if (NavAreaWidth > 0) and HitTestScrollLeft(LLocalX, LLocalY) then
  begin
    if not CanScrollLeft then
      Exit;
    FPressScrollLeft := True;
    DoScrollStep(-1);
    if FScrollAutoRepeat then
      StartScrollRepeat(-1);
    Exit;
  end;

  { → 스크롤 오른쪽 }
  if (NavAreaWidth > 0) and HitTestScrollRight(LLocalX, LLocalY) then
  begin
    if not CanScrollRight then
      Exit;
    FPressScrollRight := True;
    DoScrollStep(1);
    if FScrollAutoRepeat then
      StartScrollRepeat(1);
    Exit;
  end;

  { 도구모음 아이템 }
  HitTestToolbar(LLocalX, LLocalY, LItemIdx, LZone);
  if LItemIdx >= 0 then
  begin
    LItem := FToolbarItems[LItemIdx];
    ODS('[Tab] Item=%d Enabled=%s Icon=%s',
      [LItemIdx, BoolToStr(LItem.Enabled, True), LItem.IconText]);
    if not LItem.Enabled then
      Exit;

    if LZone = thzMain then
    begin
      LItem.DoClick;
    end
    else
    if LZone = thzDropdown then
    begin
      if (LItem.DropdownMenu <> nil) and (LItem.DropdownMenu.Items.Count > 0) then
      begin
        LPt := ClientToScreen(TabBarToClient(Point(LLocalX, LTabBarTop + GetTabRowHeight)));
        LItem.DropdownMenu.Popup(LPt.X, LPt.Y);
      end;
    end;

    Exit;
  end;

  { 닫기 버튼 클릭 }
  LCloseIdx := HitTestClose(LLocalX, LLocalY);
  if LCloseIdx >= 0 then
  begin
    CloseTab(LCloseIdx);
    Exit;
  end;

  { 탭 클릭 }
  LTabIdx := HitTestTab(LLocalX, LLocalY);
  if LTabIdx >= 0 then
  begin
    { 주의: 여기서는 inherited 를 부르지 않으므로 Vcl.Controls 의 포커스 진입이 돌지 않는다 —
      같은 조건을 직접 맞춘다. 안 그러면 탭을 눌러 놓고 ←→ 를 눌러도 반응이 없다. }
    if TabStop and not Focused and CanFocus then
    begin
      SetFocus;
    end;

    if not ChooseTab(LTabIdx) then
      Exit;

    { 드래그 준비 }
    if pcoAllowTabDrag in FOptions then
    begin
      FDragTabIndex := LTabIdx;
      FDragStartX := LLocalX;
      FDragCurrentX := LLocalX;
      FDragCurrentClient := Point(AX, AY);
      FDragTabOffsetX := LLocalX - GetTabScreenLeft(LTabIdx);
    end;
  end;
end;

procedure TPageControl.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  { 마우스가 떠나면 연속 스크롤 중지 }
  StopScrollRepeat;

  { 탭을 벗어나면 미리보기 숨김 }
  HideTabPreview;

  if (FHoverTabIndex >= 0) or (FHoverCloseIndex >= 0) or (FHoverToolIndex >= 0) or
     FHoverScrollLeft or FHoverScrollRight or FPressScrollLeft or FPressScrollRight or
     FHoverTabList then
  begin
    FHoverTabIndex := -1;
    FHoverCloseIndex := -1;
    FHoverToolIndex := -1;
    FHoverScrollLeft := False;
    FHoverScrollRight := False;
    FPressScrollLeft := False;
    FPressScrollRight := False;
    FHoverTabList := False;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
  Hint := '';
  ShowHint := False;
  Application.CancelHint;
end;

procedure TPageControl.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LTabBarTop: Integer;
  LLocalX, LLocalY: Integer;
  LDragTabW, LDragTabCenter: Integer;
  LTargetCenter: Integer;
  LNewHover: Integer;
  LInTabBar: Boolean;
begin
  { tsNone: 탭바 없음 — 탭바 히트테스트/호버 건너뜀 }
  if FTabOptions.FStyle = tsNone then
  begin
    inherited;
    Exit;
  end;

  { 탭바 영역 판정 }
  if FTabOptions.FPosition = tpBottom then
    LTabBarTop := Height - GetTabRowHeight
  else
    LTabBarTop := 0;

  if not FDragging and SyncActiveTabScroll then
  begin
    Invalidate;
  end;

  { 탭 줄 좌표로 판정한다(MouseDown 과 같다). }
  var LBar := ClientToTabBar(Point(AX, AY));
  LLocalX := LBar.X;
  // 주의: 가로도 본다 — 옆 컨트롤의 탭 줄은 높이가 같아, 세로만 보면 거기 놓은 것을 제 바 안으로 잘못 친다.
  LInTabBar := (LBar.Y >= LTabBarTop) and (LBar.Y < LTabBarTop + GetTabRowHeight) and
    (LBar.X >= 0) and (LBar.X < TabBarLength);
  LLocalY := LBar.Y - LTabBarTop;

  { 호버 탭 추적 (드래그 중이 아닐 때) }
  if not FDragging then
  begin
    if LInTabBar then
      LNewHover := HitTestTab(LLocalX, LLocalY)
    else
      LNewHover := -1;

    var LNewCloseHover := HitTestClose(LLocalX, LLocalY);
    { [+] 새 탭 버튼 호버 — 클릭(MouseDown)과 같은 AddButtonHitRect 를 쓴다.
      주의: 기존 코드는 여기서만 LAddCY 에 LTabBarTop 을 더해 절대좌표와 비교하고 있었는데
      LLocalY 는 상대좌표(AY - LTabBarTop)라 tpBottom 일 때 어긋났다 — 공용 함수로
      모으며 클릭 경로와 같은 상대좌표 기준으로 통일했다. }
    var LNewAddHover := HasAddButton and AddButtonHitRect.Contains(Point(LLocalX, LLocalY));
    { 스크롤 네비 버튼 호버 }
    var LNewScrollL := False;
    var LNewScrollR := False;
    if (NavAreaWidth > 0) and LInTabBar then
    begin
      LNewScrollL := HitTestScrollLeft(LLocalX, LLocalY);
      LNewScrollR := HitTestScrollRight(LLocalX, LLocalY);
    end;

    { 탭 hover 미리보기 — 호버 탭이 바뀌면 지연 타이머 재시작(같은 탭 유지 시 표시).
      액티브 탭은 이미 내용이 보이므로 제외(미리보기 없음). }
    if FTabOptions.FShowPreview and (LNewHover <> FHoverTabIndex) then
    begin
      KillTimer(Handle, PREVIEW_TIMER_ID);
      if (LNewHover >= 0) and (LNewHover <> FActiveTabIndex) then
        SetTimer(Handle, PREVIEW_TIMER_ID, PREVIEW_DELAY, nil)
      else
        HideTabPreview;
    end;

    var LNewTabList := HitTestTabListButton(LBar.X, LBar.Y);

    if (LNewHover <> FHoverTabIndex) or (LNewCloseHover <> FHoverCloseIndex) or
       (LNewAddHover <> FHoverAddBtn) or (LNewScrollL <> FHoverScrollLeft) or
       (LNewScrollR <> FHoverScrollRight) or (LNewTabList <> FHoverTabList) then
    begin
      FHoverTabIndex := LNewHover;
      FHoverCloseIndex := LNewCloseHover;
      FHoverAddBtn := LNewAddHover;
      FHoverScrollLeft := LNewScrollL;
      FHoverScrollRight := LNewScrollR;
      FHoverTabList := LNewTabList;

      { 탭 인덱스가 곧 부분 ID 다 — "없음"인 -1 이 NO_PART 와 그대로 맞는다. }
      ChangeHotPart(FHoverTabIndex);

      Invalidate;
    end;

    { 도구모음 호버 }
    var LToolIdx: Integer;
    var LToolZone: TToolbarHitZone;
    HitTestToolbar(LLocalX, LLocalY, LToolIdx, LToolZone);

    if LToolIdx <> FHoverToolIndex then
    begin
      FHoverToolIndex := LToolIdx;
      Invalidate;
    end;

    { 힌트 — 도구모음 버튼만 (탭 힌트 비활성) }
    var LNewHint := '';
    if (LToolIdx >= 0) and (LToolIdx < FToolbarItems.Count) and
       (FToolbarItems[LToolIdx].Hint <> '') then
      LNewHint := FToolbarItems[LToolIdx].Hint;

    if LNewHint <> Hint then
    begin
      Hint := LNewHint;
      ShowHint := LNewHint <> '';

      { 즉시 힌트 전환 — HintPause 무시 }
      var LSavedPause := Application.HintPause;
      try
        Application.HintPause := 0;
        Application.CancelHint;
        if LNewHint <> '' then
          Application.ActivateHint(Mouse.CursorPos);
      finally
        Application.HintPause := LSavedPause;
      end;
    end
    else
    if (LNewHint = '') and (Hint <> '') then
    begin
      Hint := '';
      ShowHint := False;
      Application.CancelHint;
    end;
  end;

  { 주의: 탭을 누른 채 바 밖으로 나간 경우도 받는다 — 빠르게 끌면 임계값을 넘기 전에 첫 이동이
    이미 바 밖이라, 바 안에서만 판정하던 시절에는 드래그가 아예 시작되지 않았다. }
  var LPressedTab := (ssLeft in AShift) and (FDragTabIndex >= 0);
  if not (LInTabBar or FDragging or LPressedTab) then
  begin
    inherited;
    Exit;
  end;

  if not LPressedTab then
    Exit;

  { 드래그 시작 임계값 — 바를 벗어났으면 그것으로 넘긴 것으로 친다 }
  if not FDragging then
  begin
    if (not LInTabBar) or (Abs(LLocalX - FDragStartX) >= Sc(DRAG_THRESHOLD)) then
    begin
      FDragging := True;
      Cursor := crDrag;
      ShowDragGhost;
    end
    else
      Exit;
  end;

  FDragCurrentX := LLocalX;
  FDragCurrentClient := Point(AX, AY);

  { detach 존 = 바 밖(pcoAllowTabDetach 허용 시). 바 밖에서는 재정렬 스왑을 하지 않고
    고스트만 커서를 따라가며 분리(tear-off)를 대기한다. }
  var LDetachZone := (pcoAllowTabDetach in FOptions) and not LInTabBar;

  if LDetachZone then
  begin
    Cursor := crSizeAll;   // 분리 피드백
    { detach 존 진입 시 내용 미리보기 고스트를 준비(1회). }
    if not FDragDetachMode then
    begin
      FDragDetachMode := True;
      BuildDetachPreview(FDragTabIndex);
    end;
  end
  else
  begin
    Cursor := crDrag;
    FDragDetachMode := False;   // 바로 복귀 → 탭 고스트

    { 드래그 중인 탭의 시각적 중심점 }
    LDragTabW := GetTabWidth(FDragTabIndex);
    LDragTabCenter := (LLocalX - FDragTabOffsetX) + LDragTabW div 2;

    { 왼쪽 탭과 스왑 — 고정/비고정 경계를 넘지 않음 }
    if (FDragTabIndex > 0) then
    begin
      var LCanSwapLeft := FTabs[FDragTabIndex].Pinned = FTabs[FDragTabIndex - 1].Pinned;
      if LCanSwapLeft then
      begin
        LTargetCenter := GetTabScreenLeft(FDragTabIndex - 1) + GetTabWidth(FDragTabIndex - 1) div 2;
        if LDragTabCenter < LTargetCenter then
        begin
          MoveTab(FDragTabIndex, FDragTabIndex - 1);
          FDragTabIndex := FDragTabIndex - 1;
        end;
      end;
    end;

    { 오른쪽 탭과 스왑 — 고정/비고정 경계를 넘지 않음 }
    if (FDragTabIndex < FTabs.Count - 1) then
    begin
      var LCanSwapRight := FTabs[FDragTabIndex].Pinned = FTabs[FDragTabIndex + 1].Pinned;
      if LCanSwapRight then
      begin
        LTargetCenter := GetTabScreenLeft(FDragTabIndex + 1) + GetTabWidth(FDragTabIndex + 1) div 2;
        if LDragTabCenter > LTargetCenter then
        begin
          MoveTab(FDragTabIndex, FDragTabIndex + 1);
          FDragTabIndex := FDragTabIndex + 1;
        end;
      end;
    end;
  end;

  // 주의: 바 밖에서만 알리지 않는다 — 바 안으로 돌아온 것도 알려야 소비자가 놓일 자리 표시를 걷는다.
  if (pcoAllowTabDetach in FOptions) and Assigned(FOnTabDragMove) and (FDragTabIndex >= 0) then
  begin
    FOnTabDragMove(Self, FDragTabIndex, ClientToScreen(Point(AX, AY)), LInTabBar);
  end;

  UpdateDragGhost;
  Invalidate;
end;

procedure TPageControl.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    { 스크롤 버튼 눌림 해제 + 연속 스크롤 중지 }
    if FPressScrollLeft or FPressScrollRight or (FScrollRepeatDir <> 0) then
    begin
      StopScrollRepeat;
      FPressScrollLeft := False;
      FPressScrollRight := False;
      Invalidate;
    end;

    if FDragging then
    begin
      Cursor := crDefault;
      HideDragGhost;
      FDragDetachMode := False;
      FreeAndNil(FDetachBitmap);

      if Assigned(FOnTabDragEnd) then
      begin
        FOnTabDragEnd(Self);
      end;

      { 바 밖에 놓았고 detach 허용 + 핸들러가 있으면 tear-off 이벤트 발생. }
      var LBarTop: Integer;
      if FTabOptions.FPosition = tpBottom then
        LBarTop := Height - GetTabRowHeight
      else
        LBarTop := 0;

      var LBar := ClientToTabBar(Point(AX, AY));
      var LInBar := (LBar.Y >= LBarTop) and (LBar.Y < LBarTop + GetTabRowHeight) and
        (LBar.X >= 0) and (LBar.X < TabBarLength);

      if (not LInBar) and (pcoAllowTabDetach in FOptions) and Assigned(FOnTabDetach) and
         (FDragTabIndex >= 0) and (FDragTabIndex < FTabs.Count) then
      begin
        var LIdx := FDragTabIndex;
        var LScreen := ClientToScreen(Point(AX, AY));
        var LHandled := False;

        // 재진입 방지 — 이벤트 전에 드래그 상태 해제.
        FDragging := False;
        FDragTabIndex := -1;

        FOnTabDetach(Self, LIdx, LScreen, LHandled);
        Invalidate;
        inherited;
        Exit;
      end;

      { 주의: <b>옮긴 탭을 보이게 맞춘다</b> — 탭이 넘쳐 스크롤된 줄에서 맨 앞으로 끌어 놓으면 그 탭이
        스크롤 밖 왼쪽으로 밀려 <b>잘린 채</b> 남는다. }
      if (FDragTabIndex >= 0) and (FDragTabIndex < FTabs.Count) then
      begin
        EnsureTabVisible(FDragTabIndex);
      end;
    end;

    FDragging := False;
    FDragTabIndex := -1;
    Invalidate;
  end;

  inherited;
end;

{ ---- 스크롤 네비 버튼: 한 스텝/연속 스크롤 ---- }

function TPageControl.DoScrollStep(ADir: Integer): Boolean;
begin
  var LOld := FScrollOffset;
  FScrollOffset := FScrollOffset + ADir * Sc(SCROLL_STEP);
  ClampScrollOffset;
  SnapActiveTabAfterScroll(ADir);
  Result := FScrollOffset <> LOld;
  if Result then
    Invalidate;
end;

procedure TPageControl.SnapActiveTabAfterScroll(ADir: Integer);
begin
  { 주의: 사용자가 ‹ › 로 넘겨 활성 탭이 화면 밖으로 나가는 것은 둔다. 다만 <b>반만 걸친 채</b>로는 두지 않는다 —
    들어오는 중이면 다 보이게, 나가는 중이면 다 나가게 같은 방향으로 마저 민다. 넘김 폭(SCROLL_STEP)은 그대로라
    다른 탭은 걸칠 수 있다(활성 탭만 본다 — 넘김 손맛은 바꾸지 않는다). }
  var LLeft: Integer;
  var LRight: Integer;
  if FMultiLine or not ActiveTabSpan(LLeft, LRight) then
  begin
    Exit;
  end;

  var LArea := GetTabsAreaWidth;
  var LViewL := FScrollOffset;
  var LViewR := FScrollOffset + LArea;
  var LCutLeft := (LLeft < LViewL) and (LRight > LViewL);
  var LCutRight := (LLeft < LViewR) and (LRight > LViewR);
  if not (LCutLeft or LCutRight) then
  begin
    Exit;
  end;

  if ADir > 0 then
  begin
    { 탭들이 왼쪽으로 간다 — 왼쪽 끝에 걸치면 나가는 중, 오른쪽 끝이면 들어오는 중. }
    if LCutLeft then
    begin
      FScrollOffset := LRight;
    end
    else
    begin
      FScrollOffset := LRight - LArea;
    end;
  end
  else
  begin
    if LCutRight then
    begin
      FScrollOffset := LLeft - LArea;
    end
    else
    begin
      FScrollOffset := LLeft;
    end;
  end;

  ClampScrollOffset;

  { 범위 끝에 막혀 아직 걸쳐 있으면 다 보이게 한다. }
  if ((LLeft < FScrollOffset) and (LRight > FScrollOffset)) or
     ((LLeft < FScrollOffset + LArea) and (LRight > FScrollOffset + LArea)) then
  begin
    EnsureTabVisible(FActiveTabIndex);
  end;
end;

procedure TPageControl.StartScrollRepeat(ADir: Integer);
begin
  FScrollRepeatDir := ADir;
  FScrollRepeatPhase := 0;   { 첫 반복까지 지연 }
  SetTimer(Handle, SCROLL_TIMER_ID, SCROLL_REPEAT_DELAY, nil);
end;

procedure TPageControl.StopScrollRepeat;
begin
  if FScrollRepeatDir <> 0 then
  begin
    KillTimer(Handle, SCROLL_TIMER_ID);
    FScrollRepeatDir := 0;
    FScrollRepeatPhase := 0;
  end;
end;

procedure TPageControl.WMTimer(var AMessage: TWMTimer);
begin
  if AMessage.TimerID = PREVIEW_TIMER_ID then
  begin
    KillTimer(Handle, PREVIEW_TIMER_ID);
    // 지연 후에도 같은 탭에 여전히 호버 중이면 미리보기 표시.
    if FHoverTabIndex >= 0 then
      ShowTabPreview(FHoverTabIndex);

    Exit;
  end;

  if AMessage.TimerID <> SCROLL_TIMER_ID then
  begin
    inherited;
    Exit;
  end;

  { 지연 단계 → 반복 단계로 전환(간격 단축) }
  if FScrollRepeatPhase = 0 then
  begin
    FScrollRepeatPhase := 1;
    KillTimer(Handle, SCROLL_TIMER_ID);
    SetTimer(Handle, SCROLL_TIMER_ID, SCROLL_REPEAT_INTERVAL, nil);
  end;

  { 더 스크롤할 수 없으면 자동 중지 }
  if not DoScrollStep(FScrollRepeatDir) then
    StopScrollRepeat;
end;

{ ---- Keyboard ---- }

procedure TPageControl.CMDialogKey(var AMessage: TCMDialogKey);
var
  LNewIndex: Integer;
begin
  if FTabs.Count > 1 then
  begin
    { Ctrl+Tab / Ctrl+PageDown → 다음 탭 }
    if (GetKeyState(VK_CONTROL) < 0) and (GetKeyState(VK_SHIFT) >= 0) and
       ((AMessage.CharCode = VK_TAB) or (AMessage.CharCode = VK_NEXT)) then
    begin
      { 주의: 인덱스를 그냥 +1 하면 숨김·비활성 탭에 그대로 내려앉는다 — 보이지 않는 페이지가
        활성이 되고, 다시 눌러도 같은 자리에 머문다. }
      LNewIndex := NextSelectableTab(FActiveTabIndex, 1);
      if LNewIndex >= 0 then
      begin
        ChooseTab(LNewIndex);
      end;

      AMessage.Result := 1;
      Exit;
    end;

    { Ctrl+Shift+Tab / Ctrl+PageUp → 이전 탭 }
    if (GetKeyState(VK_CONTROL) < 0) and
       (((AMessage.CharCode = VK_TAB) and (GetKeyState(VK_SHIFT) < 0)) or
        (AMessage.CharCode = VK_PRIOR)) then
    begin
      LNewIndex := NextSelectableTab(FActiveTabIndex, -1);
      if LNewIndex >= 0 then
      begin
        ChooseTab(LNewIndex);
      end;

      AMessage.Result := 1;
      Exit;
    end;
  end;

  inherited;
end;

function TPageControl.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TPageControl.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 탭바가 없으면 전환할 대상이 화면에 없다 — 화살표를 삼키지 않고 넘긴다. }
  if not Enabled or (FTabOptions.FStyle = tsNone) or (FTabs.Count < 2) then
  begin
    Exit;
  end;

  { Ctrl 조합은 CMDialogKey 가 폼 단위로 처리한다 — 여기서 겹쳐 잡으면 두 번 넘어간다. }
  if ssCtrl in AShift then
  begin
    Exit;
  end;

  { Home/End: 첫/마지막으로 고를 수 있는 탭 }
  if (AKey = VK_HOME) or (AKey = VK_END) then
  begin
    var LEdge := NextSelectableTab(0, -1);
    if AKey = VK_HOME then
    begin
      LEdge := NextSelectableTab(FTabs.Count - 1, 1);
    end;

    if LEdge >= 0 then
    begin
      ChooseTab(LEdge);
    end;

    AKey := 0;

    Exit;
  end;

  var LDelta: Integer;
  if AKey = VK_LEFT then
  begin
    LDelta := -1;
  end
  else
  if AKey = VK_RIGHT then
  begin
    LDelta := 1;
  end
  else
  if (AKey = VK_UP) and IsVerticalTabBar then
  begin
    { 세로 띠는 탭이 위에서 아래로 늘어서므로 ↑↓ 가 자연스러운 방향이다. ←→ 도 그대로 둔다. }
    LDelta := -1;
  end
  else
  if (AKey = VK_DOWN) and IsVerticalTabBar then
  begin
    LDelta := 1;
  end
  else
  begin
    Exit;
  end;

  var LNext := NextSelectableTab(FActiveTabIndex, LDelta);
  if LNext >= 0 then
  begin
    ChooseTab(LNext);
  end;

  AKey := 0;
end;

{ ---- Painting ---- }

procedure TPageControl.ApplyTheme;
begin
  ThemeChanged;
end;

function TPageControl.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = Theme('bg'));
end;

procedure TPageControl.ColorApplied;
begin
  inherited;

  { 돌려놓는 값이다 — 이 컨트롤은 정하지 않았을 때 Color 가 곧 칠하는 테마 바탕이다 }
  if (PlainColor = clNone) or (PlainColor = clDefault) then
  begin
    GiveColor(Theme('bg'));
  end;
end;

function TPageControl.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TPageControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 배경 (탭 시트 영역) — 컨테이너 box(미지정 시 기존 Color 폴백 = 회귀 0).
    탭 바/개별 탭 장식은 글리프 레벨로 기존 유지(box-only 정책). }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  { 스타일/Color 미해결(투명 센티넬)이면 테마 배경으로 폴백 — 탭이 없을 때 콘텐츠 영역이
    D2D 타깃 초기값(흰색)으로 남는 것을 방지한다. 항상 Clear 한다. }
  if not ResolveStyleColor(LStyle.Bg, PlainColor, LBgCol) then
    LBgCol := Theme('bg');
  ACanvas.Clear(LBgCol);

  { tsNone: 탭바 없이 컨텐츠만 }
  if FTabOptions.FStyle = tsNone then
  begin
    Exit;
  end;

  { 주의: 세로 띠는 <b>위쪽 탭 줄을 그대로 그리고 변환으로 돌려 얹는다</b>(자동 숨김 띠 Vcl.Dock.AutoHide 와
    같은 방식). 탭 모양·어깨·반 픽셀 보정·스크롤 단추·도구 항목·기준선·콘텐츠 테두리까지 위쪽과 한 벌의
    코드다 — 세로용으로 따로 그리면 위쪽을 고칠 때마다 세로만 어긋난다. 배치·판정도 같은 탭 줄 좌표를
    쓰므로(ClientToTabBar) 보이는 곳과 눌리는 곳이 갈리지 않는다.
    주의: 바깥 테두리(DrawBorder)는 클라이언트 좌표 그대로라 변환 밖에서 그린다. }
  var LRotated := IsVerticalTabBar;
  if LRotated then
  begin
    ACanvas.PushTransform(TTabStyleRenderer.BarMatrix(FTabOptions.FPosition, Width));
  end;

  try
    PaintTabBarArea(ACanvas);
  finally
    if LRotated then
    begin
      ACanvas.PopTransform;
    end;
  end;

  if OwnerDraw then
    PaintOwnerTabs(ACanvas);

  { 전체 테두리 + 개별 가장자리(A1 공통 규격). Border.Visible 기본 False 이고
    BorderEdges 기본 [] 라 설정하지 않으면 렌더 결과가 종전과 같다(회귀 0). }
  DrawBorder;
  DrawBorderEdges;
end;

procedure TPageControl.PaintOwnerTabs(ACanvas: TD2DCanvas);
begin
  var Top := if FTabOptions.FPosition = tpBottom then Height - GetTabBarHeight else 0;
  ACanvas.PushClip(TabBarRectToClient(Rect(GetTabsAreaLeft, Top, GetTabsAreaRight, Top + GetTabBarHeight)));
  try
    for var I := 0 to FTabs.Count - 1 do
      if FTabs[I].TabVisible and not (FDragging and (I = FDragTabIndex)) then
        DrawOwnerTab(I, TabScreenRect(I), I = FActiveTabIndex, FTabs[I].Enabled);
  finally
    ACanvas.PopClip;
  end;
end;

procedure TPageControl.PaintTabBarArea(ACanvas: TD2DCanvas);
var
  LD: TD2DCanvas;
  LTabBarRect: TRect;
  LTabBarTop: Integer;
  LAreaLeft, LAreaRight: Integer;
  LAbsTabLeft, LScreenLeft, LTabW: Integer;
  LBtnCY: Integer;
  LMaxScroll: Integer;
  LCanScrollLeft, LCanScrollRight: Boolean;
  LIsDragTab: Boolean;
  I: Integer;
begin
  LD := ACanvas;

  { 영역·탭 폭이 바뀌었으면 활성 탭이 반만 그려지지 않게 먼저 스크롤을 맞춘다(끄는 동안은 끌기가 자리를 정한다). }
  { 주의: 여기서는 Invalidate 하지 않는다 — 그리는 중이고, 아래가 바뀐 위치로 그린다. }
  if not FDragging then
  begin
    SyncActiveTabScroll;
  end;

  { 탭 줄 좌표의 가로 길이 — 위·아래면 Width, 세로 띠면 Height(돌려 얹으므로). }
  var LBarLen := TabBarLength;

  { 탭바 위치 계산 — 멀티라인이면 행 수만큼 높다. }
  var LBarH := GetTabBarHeight;
  if FTabOptions.FPosition = tpBottom then
    LTabBarTop := Height - LBarH
  else
    LTabBarTop := 0;

  LTabBarRect := Rect(0, LTabBarTop, LBarLen, LTabBarTop + LBarH);

  { 탭바·도구 영역·내비 버튼이 공유하는 부분 스타일 — 루프 밖에서 각 1회만 해석해
    아래 여러 지점에서 재사용한다(핫패스 원칙). }
  var LBarStyle := ResolvedPartStyle('bar', ssNormal);
  var LButtonNormal := ResolvedPartStyle('button', ssNormal);
  var LButtonHover := ResolvedPartStyle('button', ssHover);
  var LButtonDisabled := ResolvedPartStyle('button', ssDisabled);
  var LSepStyle := ResolvedPartStyle('separator', ssNormal);

  var LBarBg: TColor;
  ResolveStyleColor(LBarStyle.Bg, Theme('tab.bar'), LBarBg);

  { 탭바 배경 }
  LD.FillRect(LTabBarRect, LBarBg);

  { ▾ 탭 목록 버튼 — 좌측 고정. 주의: 탭보다 <b>먼저</b> 그린다. 자리는 GetLeftAreaWidth 가
    이미 비워 두었으므로 탭과 겹치지 않는다(스크롤해도 이 자리는 움직이지 않는다). }
  if HasTabListButton then
  begin
    var LBtnRect := TabListButtonRect;

    if FPressTabList or FHoverTabList then
    begin
      var LTlHoverBg: TColor;
      ResolveStyleColor(LButtonHover.Bg, Theme('accent'), LTlHoverBg);
      LD.FillCircle(LBtnRect.CenterPoint.X, LBtnRect.CenterPoint.Y,
        Sc(BTN_DIAM) div 2, LTlHoverBg, 0.18);
    end;

    var LTlFg: TColor;
    ResolveStyleColor(LButtonNormal.Fg, Theme('text'), LTlFg);
    LD.DrawArrow(LBtnRect.CenterPoint.X, LBtnRect.CenterPoint.Y, adDown, LTlFg,
      Sc(4));
  end;

  { 탭바 좌측 보조 텍스트(상태). taTabRight 로 우측에 몰린 탭의 빈 좌측을 활용. }
  if FTabBarText <> '' then
  begin
    var LTbTextH := LD.TextHeight('A');
    var LTbTextY := LTabBarTop + (GetTabRowHeight - LTbTextH) div 2;
    var LBarFg: TColor;
    ResolveStyleColor(LBarStyle.Fg, Theme('text.secondary'), LBarFg);

    { 목록 버튼이 있으면 그 뒤에서 시작한다 — 둘 다 좌측이라 그냥 두면 겹친다. }
    var LTbTextX := LTabBarRect.Left + Sc(10);
    if HasTabListButton then
    begin
      LTbTextX := TabListButtonRect.Right + Sc(BTN_GAP);
    end;

    var LTbUnmirror := PushUnmirror(LD, LTbTextX, LTbTextX + LD.TextWidth(FTabBarText));
    LD.DrawText(FTabBarText, LTbTextX, LTbTextY, LBarFg);
    if LTbUnmirror then
    begin
      LD.PopTransform;
    end;
  end;

  LAreaLeft := GetTabsAreaLeft;
  LAreaRight := GetTabsAreaRight;
  LBtnCY := LTabBarTop + GetTabRowHeight div 2;

  LMaxScroll := GetTotalTabsWidth - GetTabsAreaWidth;
  if LMaxScroll < 0 then
    LMaxScroll := 0;
  LCanScrollLeft := FScrollOffset > 0;
  LCanScrollRight := FScrollOffset < LMaxScroll;

  { 주의: 탭 줄에 얹은 컨트롤은 <b>여기서</b> 다시 앉힌다 — 탭이 늘고 주는 것을 통지받을 자리가
    마땅치 않다(탭 추가·삭제·이름 변경·스크롤이 전부 Invalidate 로만 이어진다). 값이
    달라졌을 때만 옮기므로 그리기가 되풀이되지 않는다(LayoutHeaderControl 의 설명 참조). }
  LayoutHeaderControl;

  { 주의: 첫 탭의 어깨는 탭 칸보다 왼쪽으로 나간다 — 클립을 칸 왼쪽 끝(LAreaLeft)에 두면 첫 탭의
    왼쪽 곡선·테두리가 잘린다. 스크롤하지
    않았을 때만 어깨만큼 넓힌다 — 스크롤 중에 넓히면 왼쪽으로 밀려난 탭이 그 틈에 비친다.
    주의: ▾ 단추는 침범하지 않는다. }
  var LClipLeft := LAreaLeft;
  if (FScrollOffset = 0) and (FTabOptions.FAlignment = taTabLeft) and
     (FTabOptions.FStyle in [tsRounded, tsLine, tsCompact]) then
  begin
    LClipLeft := LAreaLeft - System.Math.Max(0, Sc(FTabOptions.FShoulderWidth) - Sc(FTabOptions.FInset));

    if HasTabListButton then
    begin
      LClipLeft := System.Math.Max(LClipLeft, TabListButtonRect.Right);
    end
    else
    begin
      LClipLeft := System.Math.Max(LClipLeft, 0);
    end;
  end;

  { 주의: 오른쪽도 같다 — 마지막 탭의 오른쪽 어깨가 칸 오른쪽 끝을 넘는다. 오른쪽으로 더 넘길 탭이
    없을 때만(끝까지 스크롤했거나 다 들어올 때) 어깨만큼 넓힌다 — 아직 넘길 탭이 남았으면 그 틈에
    다음 탭이 비친다. 도구 영역 바탕도
    이 자리 뒤부터 칠한다(아래 LToolBgLeft). }
  var LClipRight := LAreaRight;
  if (FScrollOffset >= LMaxScroll) and (FTabOptions.FAlignment = taTabLeft) and not FMultiLine and
     (FTabOptions.FStyle in [tsRounded, tsLine, tsCompact]) then
  begin
    LClipRight := System.Math.Min(LBarLen,
      LAreaRight + System.Math.Max(0, Sc(FTabOptions.FShoulderWidth) - Sc(FTabOptions.FInset)));
  end;

  { ---- 탭 영역 (D2D 클리핑) ---- }
  LD.PushClip(Rect(LClipLeft, LTabBarTop, LClipRight, LTabBarTop + LBarH));

  LAbsTabLeft := 0;
  if FTabOptions.FAlignment = taTabRight then
  begin
    var LTotalW := GetTotalTabsWidth;
    var LAreaW := LAreaRight - LAreaLeft;
    if LTotalW < LAreaW then
      LAbsTabLeft := LAreaW - LTotalW;
  end;
  { 겹치는 어깨(LFLARE > LINSET)에서 활성 탭이 이웃에 가리지 않도록 활성 탭은 마지막에 그린다. }
  var LActiveScreenLeft := 0;
  var LActiveTabW := 0;
  var LPaintActiveLast := False;
  var LHoverScreenLeft := 0;
  var LHoverTabW := 0;
  var LHoverTop := 0;
  var LPaintHoverLate := False;

  { 멀티라인이면 행 배치를 미리 잡는다. 단일 행에서도 채워지므로 아래 루프는 한 가지
    경로만 탄다 — 모드마다 루프를 따로 두면 한쪽만 고쳐지는 일이 생긴다. }
  RebuildRowLayout;

  var LRowH := GetTabRowHeight;
  var LActiveTop := LTabBarTop;

  for I := 0 to FTabs.Count - 1 do
  begin
    { 주의: <b>감춘 탭은 그리지 않는다.</b> <c>GetTabWidth</c> 는 이미 0 을 주지만, 폭이 0 이어도
      이 루프는 <c>PaintTab</c> 을 부르고 거기서 말줄임 하한(20px)이 걸려 <b>캡션 몇 글자가
      다음 탭 자리에 겹쳐 찍힌다</b>("기본 | 생애 질… 배우자 항…").
      주의: 자리 누적(<c>LAbsTabLeft</c>)은 건드리지 않는다 — 폭이 0 이라 더할 것이 없다.
      주의: <b>활성 판정보다 앞에 둔다</b> — 감춘 탭이 활성이면 <c>LPaintActiveLast</c> 로 넘어가
      루프 뒤에서 다시 폭 0 으로 그려진다. }
    if not FTabs[I].TabVisible then
    begin
      Continue;
    end;

    LTabW := GetTabWidth(I);
    LIsDragTab := FDragging and (I = FDragTabIndex);

    var LTabTop := LTabBarTop;
    if FMultiLine then
    begin
      LScreenLeft := LAreaLeft + FRowLeftOfTab[I];
      Inc(LTabTop, FRowOfTab[I] * LRowH);
    end
    else
    begin
      LScreenLeft := LAreaLeft + LAbsTabLeft - FScrollOffset;

      { 가로로 벗어난 탭 건너뛰기 — 멀티라인에는 스크롤이 없어 이 판정이 필요 없다.
        주의: 그대로 두면 둘째 행부터 x 가 작아 첫 탭이 "왼쪽으로 나갔다"고 잘린다. }
      if LScreenLeft + LTabW <= LAreaLeft then
      begin
        LAbsTabLeft := LAbsTabLeft + LTabW;
        Continue;
      end;

      if LScreenLeft >= LAreaRight then
        Break;
    end;

    { 드래그 중인 탭은 플레이스홀더 }
    if LIsDragTab then
    begin
      LD.DrawRect(Rect(LScreenLeft + Sc(2), LTabTop + Sc(4),
        LScreenLeft + LTabW - Sc(2), LTabTop + LRowH - Sc(4)),
        Theme('border'), 0.4);
      LAbsTabLeft := LAbsTabLeft + LTabW;
      Continue;
    end;

    { PaintOwnerTabs 가 돌림 변환 밖에서 그린다 }
    if OwnerDraw then
    begin
      LAbsTabLeft := LAbsTabLeft + LTabW;
      Continue;
    end;

    if I = FActiveTabIndex then
    begin
      LActiveScreenLeft := LScreenLeft;
      LActiveTabW := LTabW;
      LActiveTop := LTabTop;
      LPaintActiveLast := True;
    end
    else
    if I = FHoverTabIndex then
    begin
      // 주의: 마우스 올린 탭도 이웃 뒤에 그린다 — 칠해진 어깨가 오른쪽 이웃의 배경에 덮이지 않게.
      LHoverScreenLeft := LScreenLeft;
      LHoverTabW := LTabW;
      LHoverTop := LTabTop;
      LPaintHoverLate := True;
    end
    else
      PaintTab(LD, I, LScreenLeft, LTabW, LTabTop);

    LAbsTabLeft := LAbsTabLeft + LTabW;
  end;

  if LPaintHoverLate then
  begin
    PaintTab(LD, FHoverTabIndex, LHoverScreenLeft, LHoverTabW, LHoverTop);
  end;

  { 활성 탭을 맨 위에 — 겹치는 어깨가 이웃 탭 위로 올라온다. }
  if LPaintActiveLast then
    PaintTab(LD, FActiveTabIndex, LActiveScreenLeft, LActiveTabW, LActiveTop);

  { 고정/비고정 경계 — 구분선 없이 여백으로 구분 (TabLeftPos에서 처리) }

  LD.PopClip;

  { ---- 도구 영역 배경 ---- }
  var LToolStart := ToolbarOrigin;

  if FTabOptions.FAlignment = taTabRight then
    LD.FillRect(Rect(0, LTabBarTop, LAreaLeft, LTabBarTop + LBarH), LBarBg)
  else
  begin
    // 넓힌 클립에 그린 마지막 탭의 어깨를 덮지 않는다.
    var LToolBgLeft := System.Math.Max(LToolStart, LClipRight);
    LD.FillRect(Rect(LToolBgLeft, LTabBarTop, LBarLen, LTabBarTop + LBarH), LBarBg);
  end;

  { [+] 새 탭 버튼 — 도구 영역 배경 뒤에 그려서 덮이지 않음. 아이콘·호버 배경은 ::button
    부분(에디터의 인라인 버튼과 같은 관용구) 오버레이. }
  if HasAddButton then
  begin
    var LAddScrolled := LAreaLeft + LAbsTabLeft - FScrollOffset + Sc(4);
    var LAddFixed := LAreaRight + Sc(2);
    var LAddX := Min(LAddScrolled, LAddFixed);
    var LAddCX := LAddX + Sc(BTN_DIAM) div 2;
    var LAddCY := LTabBarTop + GetTabRowHeight div 2;
    if not FAddButtonEnabled then
    begin
      var LDisabledFg: TColor;
      ResolveStyleColor(LButtonDisabled.Fg, Theme('text.secondary'), LDisabledFg);
      LD.DrawPlus(LAddCX, LAddCY, Sc(10), LDisabledFg, 0.2, 1.5);
    end
    else
    if FHoverAddBtn then
    begin
      var LHoverBg: TColor;
      ResolveStyleColor(LButtonHover.Bg, Theme('accent'), LHoverBg);
      LD.FillCircle(LAddCX, LAddCY, Sc(BTN_DIAM) div 2, LHoverBg, 0.25);

      var LHoverFg: TColor;
      ResolveStyleColor(LButtonHover.Fg, Theme('text'), LHoverFg);
      LD.DrawPlus(LAddCX, LAddCY, Sc(10), LHoverFg, 1.0, 1.5);
    end
    else
    begin
      var LNormalFg: TColor;
      ResolveStyleColor(LButtonNormal.Fg, Theme('text.secondary'), LNormalFg);
      LD.DrawPlus(LAddCX, LAddCY, Sc(10), LNormalFg, 0.6, 1.5);
    end;
  end;
  if (FToolbarItems.Count > 0) and (FTabOptions.FAlignment <> taTabRight) then
  begin
    var LDividerColor: TColor;
    ResolveStyleColor(LBarStyle.BorderColor, Theme('border'), LDividerColor);
    LD.DrawVLine(ToolbarItemsLeft - Sc(BTN_MARGIN) - Sc(DIVIDER_WIDTH) div 2,
      LTabBarTop + Sc(8), LTabBarTop + GetTabRowHeight - Sc(8), LDividerColor, 0.3);
  end;

  { 네비 버튼 (D2D) — 탭 영역 오른쪽.
    ScrollButtonMode 로 표시 방식을 고른다(B 축) — tsbNever 면 아예 그리지 않고,
    tsbAuto 면 스크롤 가능한 방향만 그린다. tsbAlways(기본)는 기존 동작. }
  if NavAreaWidth > 0 then
  begin
    var LNavY := LTabBarTop + GetTabRowHeight div 2;
    var LNavSize := Sc(16);
    var LNavX := LToolStart + Sc(BTN_GAP);
    var LNavAlpha: Single;

    { 왼쪽 화살표 — 호버/눌림 시 원형 배경 강조(활성일 때만).
      tsbAuto 에서는 스크롤 불가면 자리도 잡지 않고 건너뛴다. }
    var LNavHoverBg: TColor;
    ResolveStyleColor(LButtonHover.Bg, Theme('accent'), LNavHoverBg);
    var LNavFg: TColor;
    ResolveStyleColor(LButtonNormal.Fg, Theme('text'), LNavFg);

    var LDrawLeft := (FScrollButtonMode = tsbAlways) or LCanScrollLeft;

    { 주의: tsbAuto 에서 › 를 그리지 않으면 ‹ 를 <b>오른쪽 자리</b>로 붙인다 — 그대로 두면 › 자리가 비어
      단추 오른쪽이 넓게 남는다. ‹ 가 없을 때 › 를 당기는 것과 대칭이다.
      판정(HitTestScrollLeft)도 같은 규칙을 따른다. }
    if LDrawLeft and (FScrollButtonMode = tsbAuto) and not LCanScrollRight then
    begin
      LNavX := LNavX + Sc(BTN_DIAM) + Sc(BTN_GAP);
    end;

    if LDrawLeft and LCanScrollLeft and (FPressScrollLeft or FHoverScrollLeft) then
    begin
      var LBgA: Single;
      if FPressScrollLeft then
        LBgA := 0.40
      else
        LBgA := 0.22;
      LD.FillCircle(LNavX + Sc(BTN_DIAM) div 2, LNavY, Sc(BTN_DIAM) div 2, LNavHoverBg, LBgA);
    end;

    if LDrawLeft then
    begin
      if LCanScrollLeft then
      begin
        LNavAlpha := 0.9;
      end
      else
      begin
        LNavAlpha := 0.25;
      end;

      SvgIcons.Draw('chevron-left', LD,
        LNavX + (Sc(BTN_DIAM) - LNavSize) div 2,
        LNavY - LNavSize div 2, LNavSize, LNavFg, LNavAlpha);

      LNavX := LNavX + Sc(BTN_DIAM) + Sc(BTN_GAP);
    end;

    { 오른쪽 화살표 }
    var LDrawRight := (FScrollButtonMode = tsbAlways) or LCanScrollRight;
    if LDrawRight and LCanScrollRight and (FPressScrollRight or FHoverScrollRight) then
    begin
      var LBgA: Single;
      if FPressScrollRight then
        LBgA := 0.40
      else
        LBgA := 0.22;
      LD.FillCircle(LNavX + Sc(BTN_DIAM) div 2, LNavY, Sc(BTN_DIAM) div 2, LNavHoverBg, LBgA);
    end;

    if LDrawRight then
    begin
      if LCanScrollRight then
      begin
        LNavAlpha := 0.9;
      end
      else
      begin
        LNavAlpha := 0.25;
      end;

      SvgIcons.Draw('chevron-right', LD,
        LNavX + (Sc(BTN_DIAM) - LNavSize) div 2,
        LNavY - LNavSize div 2, LNavSize, LNavFg, LNavAlpha);
    end;
  end;

  { 도구모음 아이템 (D2D) }
  if FToolbarItems.Count > 0 then
  begin
    var LToolX := ToolbarItemsLeft;
    var LToolY := LTabBarTop + GetTabRowHeight div 2;
    var LToolIconSize := Sc(14);
    for var TI := 0 to FToolbarItems.Count - 1 do
    begin
      var LItem := FToolbarItems[TI];
      if not LItem.Visible then
        Continue;

      var LW := GetToolbarItemWidth(LItem);

      if LItem.Kind = tikSeparator then
      begin
        var LToolSepColor: TColor;
        ResolveStyleColor(LSepStyle.BorderColor, Theme('text.secondary'), LToolSepColor);
        LD.DrawVLine(LToolX + LW div 2, LToolY - Sc(6), LToolY + Sc(6), LToolSepColor, 0.5);
        LToolX := LToolX + LW + Sc(BTN_MARGIN);
        Continue;
      end;

      if LItem.Kind = tikText then
      begin
        var LTextColor: TColor;
        if LItem.Color <> clNone then
          LTextColor := LItem.Color
        else
          LTextColor := Theme('text');
        LD.SetFont(Font.Name, 9);
        var LTextUnmirror := PushUnmirror(LD, LToolX, LToolX + LW);
        LD.DrawTextRect(Rect(LToolX, LTabBarTop, LToolX + LW,
          LTabBarTop + GetTabRowHeight), LItem.Caption,
          taRightJustify, LTextColor, 1.0, Sc(4));
        if LTextUnmirror then
        begin
          LD.PopTransform;
        end;

        LD.SetFont(Font.Name, Font.Size);
        LToolX := LToolX + LW + Sc(BTN_GAP);
        Continue;
      end;

      var LColor: TColor;
      if LItem.Enabled then
      begin
        ResolveStyleColor(LButtonNormal.Fg, Theme('text'), LColor);
      end
      else
      begin
        ResolveStyleColor(LButtonDisabled.Fg, Theme('border'), LColor);
      end;

      { 호버 배경 }
      if (TI = FHoverToolIndex) and LItem.Enabled then
      begin
        var LToolHoverBg: TColor;
        ResolveStyleColor(LButtonHover.Bg, Theme('border'), LToolHoverBg);
        LD.FillRoundRect(Rect(LToolX, LToolY - Sc(BTN_DIAM) div 2,
          LToolX + LW, LToolY + Sc(BTN_DIAM) div 2), Sc(4), LToolHoverBg, 0.5);
      end;

      if LItem.Kind = tikSplitButton then
      begin
        { 메인 아이콘 }
        var LIcon := SvgIcons.Get(LItem.IconText);
        var LCX := LToolX + Sc(BTN_DIAM) div 2;
        var LIconUnmirror := PushUnmirror(LD, LCX, LCX);
        if LIcon <> nil then
          SvgIcons.DrawState(LItem.IconText, LD,
            LCX - LToolIconSize div 2, LToolY - LToolIconSize div 2,
            LToolIconSize, LColor, LItem.Enabled)
        else
          LD.DrawText(LItem.IconText, LCX - Sc(4), LToolY - Sc(8), LColor);

        if LIconUnmirror then
        begin
          LD.PopTransform;
        end;

        { 구분 }
        var LSplitSepColor: TColor;
        ResolveStyleColor(LSepStyle.BorderColor, Theme('border'), LSplitSepColor);
        LD.DrawVLine(LToolX + Sc(BTN_DIAM), LToolY - Sc(6), LToolY + Sc(6), LSplitSepColor, 0.3);

        { 드롭다운 표시 — 공용 꺾쇠 글리프 }
        var LArrowCX := LToolX + Sc(BTN_DIAM) + 1 + Sc(SPLIT_ARROW_W) div 2;
        DrawDropChevronAt(LD, LArrowCX, LToolY, LColor, FCurrentPPI);
      end
      else
      begin
        var LIcon := SvgIcons.Get(LItem.IconText);
        var LCX := LToolX + Sc(BTN_DIAM) div 2;
        var LIconUnmirror := PushUnmirror(LD, LCX, LCX);
        if LIcon <> nil then
          SvgIcons.DrawState(LItem.IconText, LD,
            LCX - LToolIconSize div 2, LToolY - LToolIconSize div 2,
            LToolIconSize, LColor, LItem.Enabled)
        else
          LD.DrawText(LItem.IconText, LCX - Sc(4), LToolY - Sc(8), LColor);

        if LIconUnmirror then
        begin
          LD.PopTransform;
        end;
      end;

      LToolX := LToolX + LW + Sc(BTN_GAP);
    end;
  end;

  { 경계선 — tsRounded/tsLine/tsTrapezoid 는 활성 탭의 열린 외곽선이 콘텐츠와의 구분을
    대신하므로 하단 가로선을 그리지 않는다(가로선 제거 + 탭 좌우 끊김 해소). 다른 스타일은
    구분선이 필요하므로 유지. }
  if not (FTabOptions.FStyle in [tsRounded, tsLine, tsTrapezoid, tsCompact]) and not FShowBorder then
  begin
    var LBorderY: Integer;
    if FTabOptions.FPosition = tpBottom then
      LBorderY := LTabBarTop
    else
      LBorderY := LTabBarTop + GetTabRowHeight - 1;

    var LBottomBorderColor: TColor;
    ResolveStyleColor(LBarStyle.BorderColor, Theme('border'), LBottomBorderColor);
    LD.DrawHLine(0, LBarLen, LBorderY, LBottomBorderColor);
  end;

  { 탭 인접 baseline(가로선) — 활성 탭 구간은 끊어 활성 탭이 콘텐츠와 이어지게 한다
    ("가로선 + 활성 탭 외곽선" 모양). 콘텐츠를 감싸는 박스(좌우 수직선·반대편 수평선)는
    그리지 않는다 — 그건 FShowBorder 옵션이다. FShowBorder=True 면 아래 블록이 같은 baseline 을
    박스와 함께 그리므로 여기선 건너뛴다.
    주의: 언제 그리나: tsLine 은 이 선이 스타일의 본질이라 항상. 다른 크롬 탭 계열
    (tsRounded/tsCompact/tsTrapezoid)은 TabOptions.BaseLine 옵션이 켜졌을 때. }
  if ((FTabOptions.FStyle = tsLine)
      or ((FTabOptions.FStyle in [tsRounded, tsCompact, tsTrapezoid]) and FTabOptions.FBaseLine))
     and not FShowBorder then
  begin
    var LClr := FBorderColor;
    if LClr = clNone then
      LClr := Theme('border');

    var LBaseY: Integer;
    if FTabOptions.FPosition = tpBottom then
      LBaseY := LTabBarTop
    else
      LBaseY := LTabBarTop + GetTabRowHeight - 1;

    if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    begin
      var LActiveLeft := GetTabScreenLeft(FActiveTabIndex);
      var LActiveRight := LActiveLeft + GetTabWidth(FActiveTabIndex);

      { 주의: 크롬 탭은 <b>어깨 끝까지</b> 끊는다.
        외곽선의 어깨 곡선은 본체(칸 - 인셋)에서 어깨 폭만큼 바깥으로 나가 그 끝에서 가로선과 만난다 —
        칸 폭만큼만 끊으면 그 구간에서 직선이 곡선 밑을 지나 탭 안으로 파고든 것처럼 보인다. }
      if FTabOptions.FStyle in [tsRounded, tsLine, tsCompact] then
      begin
        var LFlare := Sc(FTabOptions.FShoulderWidth) - Sc(FTabOptions.FInset);
        Dec(LActiveLeft, LFlare);
        Inc(LActiveRight, LFlare);
      end;

      { 클리핑: 탭 영역(LAreaLeft~LAreaRight) 안으로 제한 — 스크롤로 탭이 잘려도
        baseline 이 잘린 지점에서 끊기게 한다. }
      if LActiveLeft < LClipLeft then
        LActiveLeft := LClipLeft;
      if LActiveRight > LAreaRight then
        LActiveRight := LAreaRight;

      if LActiveLeft > 0 then
        LD.DrawHLine(0, LActiveLeft, LBaseY, LClr);
      if LActiveRight < LBarLen then
        LD.DrawHLine(LActiveRight, LBarLen, LBaseY, LClr);
    end
    else
      LD.DrawHLine(0, LBarLen, LBaseY, LClr);
  end;

  { 경량 콘텐츠 테두리(옵션) — 탭 바를 고려해 페이지 영역만 감싼다. 탭 인접 상단선은
    tsRounded/tsLine 에서 활성 탭 구간을 끊어 활성 탭이 콘텐츠와 이어지게 한다.

    주의: <b>이 모양이 맞다.</b> 「탭 아래 가로선이 보인다」면 이 코드가 아니라 탭 안에 넣은
      컨트롤(예: <c>Border.Visible</c> 을 무시하고 제 테두리를 그리는 컨트롤)의 <b>윗변</b>을
      먼저 의심한다. 활성 탭 구간을 끊는 계산은 여기서 제대로 돈다.
    주의: <b>낡은 <c>.dcu</c> 를 의심한다</b> — <c>Vcl.ListBox</c> 는 <c>FBControls</c> 에 있으므로
      <c>FBControls.Widgets</c> 만 다시 지으면 고친 코드가 <b>빌드에 들어가지 않는다</b>.
      「고쳤는데 그대로」면 산출물 시각부터 본다. }
  if FShowBorder then
  begin
    var LClr := FBorderColor;
    if LClr = clNone then
      LClr := Theme('border');

    { 콘텐츠 영역 상/하 y (탭 위치에 따라). LNearY = 탭 바 인접 수평 edge. }
    var LTopY: Integer;
    var LBotY: Integer;
    var LNearY: Integer;
    if FTabOptions.FPosition = tpBottom then
    begin
      LTopY := 0;
      LBotY := LTabBarTop;
      LNearY := LBotY;
    end
    else
    begin
      LTopY := LTabBarTop + GetTabRowHeight - 1;
      LBotY := TabBarDepth - 1;
      LNearY := LTopY;
    end;

    { 좌·우 수직선 + 탭 반대편 수평선(전체).
      주의: 변은 탭 줄 좌표의 이름이다 — 세로 띠에서는 TabBarEdge 가 실제 변으로 바꾼다(AdjustClientRect 의
      인셋과 같은 변을 봐야 테두리가 자식에 가리지 않는다). }
    if ContentEdgeOn(TabBarEdge(beLeft)) then
      LD.DrawVLine(0, LTopY, LBotY + 1, LClr);
    if ContentEdgeOn(TabBarEdge(beRight)) then
      LD.DrawVLine(LBarLen - 1, LTopY, LBotY + 1, LClr);

    { 탭 반대편 수평선 — 탭이 아래면 위쪽 변, 탭이 위면 아래쪽 변이다. }
    if FTabOptions.FPosition = tpBottom then
    begin
      if ContentEdgeOn(beTop) then
        LD.DrawHLine(0, LBarLen, LTopY, LClr);
    end
    else
    if ContentEdgeOn(TabBarEdge(beBottom)) then
    begin
      LD.DrawHLine(0, LBarLen, LBotY, LClr);
    end;

    { 탭 인접 수평선 — tsRounded/tsLine/tsTrapezoid 는 활성 탭 구간을 끊어 연결, 그 외는 전체.
      이 변은 탭이 위면 beTop, 아래면 beBottom 이다. }
    var LNearEdge: TBorderEdge;
    if FTabOptions.FPosition = tpBottom then
      LNearEdge := beBottom
    else
      LNearEdge := beTop;

    if not ContentEdgeOn(TabBarEdge(LNearEdge)) then
    begin
      { 이 변은 그리지 않는다 }
    end
    else
    if (FTabOptions.FStyle in [tsRounded, tsLine, tsTrapezoid, tsCompact]) and (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    begin
      var LActiveLeft := GetTabScreenLeft(FActiveTabIndex);
      var LActiveRight := LActiveLeft + GetTabWidth(FActiveTabIndex);

      // 크롬 탭은 어깨 끝까지 끊는다(위 baseline 블록과 같은 까닭).
      if FTabOptions.FStyle in [tsRounded, tsLine, tsCompact] then
      begin
        var LFlare := Sc(FTabOptions.FShoulderWidth) - Sc(FTabOptions.FInset);
        Dec(LActiveLeft, LFlare);
        Inc(LActiveRight, LFlare);
      end;

      { 클리핑: 탭 영역(LAreaLeft~LAreaRight) 안으로 제한 }
      if LActiveLeft < LClipLeft then
        LActiveLeft := LClipLeft;
      if LActiveRight > LAreaRight then
        LActiveRight := LAreaRight;

      if LActiveLeft > 0 then
        LD.DrawHLine(0, LActiveLeft, LNearY, LClr);
      if LActiveRight < LBarLen then
        LD.DrawHLine(LActiveRight, LBarLen, LNearY, LClr);
    end
    else
      LD.DrawHLine(0, LBarLen, LNearY, LClr);
  end;
end;

procedure TPageControl.SetHeaderControl(AValue: TControl);
begin
  if FHeaderControl = AValue then
  begin
    Exit;
  end;

  { 주의: 놓고 가는 컨트롤을 <b>감추지 않는다</b> — 쓰는 쪽이 다른 자리로 옮겨 쓸 수 있다.
    자리만 우리 손에서 놓는다. }
  FHeaderControl := AValue;

  if Assigned(FHeaderControl) then
  begin
    { 주의: <b>Parent 를 먼저</b> — 창 핸들이 있어야 SetBounds 가 뜻을 갖는다. }
    FHeaderControl.Parent := Self;
    { 주의: 정렬은 우리가 좌표로 앉히므로 풀어 둔다. alClient 로 들어온 컨트롤이 탭 시트 자리를
      통째로 먹는 사고를 막는다. }
    FHeaderControl.Align := alNone;
  end;

  LayoutHeaderControl;
  Invalidate;
end;

procedure TPageControl.SetHeaderControlWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeaderControlWidth = AValue then
  begin
    Exit;
  end;

  FHeaderControlWidth := AValue;

  LayoutHeaderControl;
  Invalidate;
end;

procedure TPageControl.LayoutHeaderControl;
begin
  if not Assigned(FHeaderControl) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  { 탭 줄이 없으면 앉힐 자리도 없다.
    주의: 세로 띠에서도 감춘다 — 탭 줄은 그림이라 돌려 그리지만 실제 컨트롤은 돌릴 수 없다. 띠 두께
      (한 행 높이)만 한 폭에 세워 앉히면 검색 상자 따위는 쓸 수 없는 모양이 된다. }
  if (FTabOptions.FStyle = tsNone) or IsVerticalTabBar then
  begin
    FHeaderControl.Visible := False;

    Exit;
  end;

  { 주의: <b>탭이 끝나는 곳</b>부터가 남은 자리다 — [+] 단추까지 지나서 잡는다. }
  var LLeft := GetTabsAreaRight;

  if HasAddButton then
  begin
    Inc(LLeft, Sc(BTN_DIAM + 4));
  end;

  Inc(LLeft, Sc(BTN_GAP));

  { 오른쪽 끝은 도구모음 아이템이 시작하기 <b>전</b>이다. 우리가 미리 뗀 몫
    (GetHeaderControlAreaWidth)은 그 안에 들어 있으므로 도로 더해 준다. }
  var LRight := Width - GetToolbarAreaWidth + GetHeaderControlAreaWidth - Sc(BTN_GAP);

  var LAvail := LRight - LLeft;

  if LAvail <= 0 then
  begin
    { 자리가 없다 — 감춘다. 주의: 0 폭으로 두면 <b>보이지 않는 컨트롤이 포커스를 먹어</b>
      Tab 키가 허공으로 간다. }
    FHeaderControl.Visible := False;

    Exit;
  end;

  var LW := LAvail;

  if FHeaderControlWidth > 0 then
  begin
    LW := System.Math.Min(LAvail, Sc(FHeaderControlWidth));
  end;

  { 한 행 높이 안에 세로 가운데. 주의: 멀티라인이면 <b>첫 행</b>이다 — 아래 행은 탭이 계속
    늘어나는 자리라 컨트롤을 두면 자리가 오락가락한다. }
  var LRowH := GetTabRowHeight;
  var LH := System.Math.Min(FHeaderControl.Height, LRowH);

  if LH <= 0 then
  begin
    LH := LRowH;
  end;

  var LTop := 0;

  if FTabOptions.FPosition = tpBottom then
  begin
    LTop := Height - GetTabBarHeight;
  end;

  Inc(LTop, (LRowH - LH) div 2);

  var LBounds := Rect(LRight - LW, LTop, LRight, LTop + LH);

  { 주의: <b>달라졌을 때만 앉힌다</b> — 이 함수는 <c>Paint</c> 에서도 불린다(탭이 늘고 주는 것을
    통지받을 자리가 마땅치 않다). 매번 <c>SetBounds</c> 를 걸면 그것이 다시 <c>Invalidate</c>
    를 불러 <b>그리기가 끝나지 않는다</b>. }
  if not FHeaderControl.Visible then
  begin
    FHeaderControl.Visible := True;
  end;

  if FHeaderControl.BoundsRect <> LBounds then
  begin
    FHeaderControl.BoundsRect := LBounds;
  end;
end;

procedure TPageControl.Resize;
begin
  inherited;

  { 조상의 생성자가 크기를 정하는 중 }
  if FTabs = nil then
    Exit;

  // 크기 변경(최초 표시 포함) 시 활성 탭이 잘리지 않도록 스크롤을 다시 맞춘다.
  EnsureTabVisible(FActiveTabIndex);
  LayoutHeaderControl;
  Invalidate;
end;

function TPageControl.IsColorStored: Boolean;
begin
  var LChosen: TColor;
  Result := ChosenColor(LChosen);
end;

procedure TPageControl.ThemeChanged;
var
  I: Integer;
begin
  var LChosen: TColor;
  if not ChosenColor(LChosen) then
  begin
    GiveColor(Theme('bg'));
  end;

  for I := 0 to FTabs.Count - 1 do
    FTabs[I].ThemeChanged;

  Invalidate;
  inherited;
end;

function TPageControl.UIATabBarRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
  begin
    Exit;
  end;

  var LLeft := GetTabScreenLeft(AIndex);
  var LWidth := GetTabWidth(AIndex);
  var LBarHeight := GetTabBarHeight;
  var LTop := 0;
  if GetTabPosition = tpBottom then
  begin
    LTop := Height - LBarHeight;
  end;

  Result := Rect(LLeft, LTop, LLeft + LWidth, LTop + LBarHeight);
end;

function TPageControl.UIATabScreenRect(AIndex: Integer): TRect;
begin
  Result := TabBarRectToClient(UIATabBarRect(AIndex));
end;

function TPageControl.UIARole: TUIARole;
begin
  Result := urTab;
end;

function TPageControl.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TPageControl.UIAValue: string;
begin
  // 활성 탭시트 캡션(선택 항목 프래그먼트의 Name 과 동일 텍스트).
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    Result := FTabs[FActiveTabIndex].Caption;
  end
  else
  begin
    Result := '';
  end;
end;

function TPageControl.UIASelectionKey: NativeInt;
begin
  Result := FActiveTabIndex;
end;

function TPageControl.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TPageControl.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TPageControl.UIAInvoke;
begin
  // 페이지 컨트롤 루트는 Invoke 대상 아님(no-op).
end;

function TPageControl.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TPageControl.UIAToggle;
begin
  // no-op.
end;

function TPageControl.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TPageControl.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TPageControl.UIAElements: TUIAElements;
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
      var LBarRect := UIATabBarRect(I);
      var LClientRect := TabBarRectToClient(LBarRect);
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
      LElement.Selected := (I = FActiveTabIndex);
      LElement.Enabled := FTabs[I].Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);

      { 닫기 버튼이 화면에 보이는 탭에는 UIA 자식 버튼도 노출한다 — 자동화/스크린리더가
        탭을 닫을 수 있게 한다(UIA 표준에 탭 닫기 패턴이 없어 닫기 버튼 자식으로 표현).
        닫기 버튼이 없는 스타일(tsCompact 등)은 자식도 없어 화면과 일치한다. }
      if ShouldShowCloseButton(I) then
      begin
        { 렌더·맞히기와 같은 산식(CloseBtnRectIn) — 화면 리더가 짚는 자리와 실제로
          눌리는 자리가 갈리지 않게 한다. }
        var LBtnClient := TabBarRectToClient(CloseBtnHitRectIn(LBarRect));
        var LBtnTL := ClientToScreen(LBtnClient.TopLeft);
        var LBtnBR := ClientToScreen(LBtnClient.BottomRight);

        var LCloseBtn := Default(TUIAElement);
        LCloseBtn.Id := UIA_CLOSE_ID_BASE + I;
        LCloseBtn.Role := urButton;
        LCloseBtn.Name := SLangDef('tab.close', '닫기');
        LCloseBtn.Value := '';
        LCloseBtn.Bounds := TRect.Create(LBtnTL.X, LBtnTL.Y, LBtnBR.X, LBtnBR.Y);
        LCloseBtn.Patterns := [upInvoke];
        LCloseBtn.Row := -1;
        LCloseBtn.Col := -1;
        LCloseBtn.Selected := False;
        LCloseBtn.Enabled := True;
        LCloseBtn.Level := -1;
        LCloseBtn.ParentId := I;   // 탭 아이템의 자식

        LList.Add(LCloseBtn);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TPageControl.UIAElementInvoke(const AId: Integer);
begin
  { 닫기 버튼 자식 요소면 해당 탭을 닫는다. 그 외에는 탭 아이템 → 활성화. }
  if AId >= UIA_CLOSE_ID_BASE then
  begin
    CloseTab(AId - UIA_CLOSE_ID_BASE);
    Exit;
  end;

  // 탭시트 활성화: ActiveTabIndex 설정과 동일(탭은 클릭 즉시 전환).
  ChooseTab(AId);
end;

procedure TPageControl.UIAElementSelect(const AId: Integer);
begin
  ChooseTab(AId);
end;

procedure TPageControl.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 탭시트 항목은 확장/축소 개념 없음(no-op).
end;

function TPageControl.UIASelected: Boolean;
begin
  // 페이지 컨트롤 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TPageControl.UIASelectSelf;
begin
  // no-op.
end;

procedure TPageControl.UIAElementToggle(const AId: Integer);
begin
  // 탭시트 항목은 체크 토글 개념 없음(no-op).
end;

function TPageControl.UIARange: TUIARange;
begin
  // 페이지 컨트롤은 RangeValue 패턴 미지원(Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TPageControl.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TPageControl.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TPageControl.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TToolbarItem (Action)'}
function TToolbarItem.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TToolbarItem.SetAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TToolbarItem.ActionShownOn: TControl;
begin
  Result := if (Collection <> nil) and (Collection.Owner is TControl) then TControl(Collection.Owner) else nil;
end;

procedure TToolbarItem.ActionChanged;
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
end;

procedure TToolbarItem.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;

destructor TToolbarItem.Destroy;
begin
  FreeAndNil(FActionLink);

  inherited;
end;
{$ENDREGION}

function TPageTabSheet.AutomationKind: TAutomationKind;
begin
  Result := akPane;
end;

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TPageControl, TPageTabSheet]);

end.
