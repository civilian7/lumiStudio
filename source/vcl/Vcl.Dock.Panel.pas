unit Vcl.Dock.Panel;

{
  SC 도킹 컴포넌트 — 도킹 단위(툴창) 패널.

  캡션바(제목 + 핀 + 닫기)를 D2D 로 직접 그리고, 그 아래에 콘텐츠 컨트롤 1개를 호스팅한다.
  도크 사이트(Vcl.Dock.Site)가 이 패널들을 존에 배치하며, 레이아웃 트리(Vcl.Dock.Layout)의
  패널 ID 와 <see cref="PanelId"/> 로 연결된다.

  [SC* 베이스 사용]
  표준 VCL TPanel 이 아니라 TCustomContainer 를 상속한다 — D2D 렌더·테마 토큰·PerMonitorV2·
  UIA 를 일관되게 얻기 위함이다(문서 25 원칙).

  [콘텐츠 호스팅]
  Content 에 지정한 컨트롤을 캡션바 아래 영역에 alClient 로 채운다. 콘텐츠는 소유하지 않는다
  (호출자가 만든 컨트롤을 빌려 쓸 뿐) — 패널 파괴가 콘텐츠를 해제하지 않는다.

  설계: LumiReport/docs/design/25-sc-docking-component.md §2·§3
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Controls,
  Vcl.Container,
  Vcl.Direct2D,
  Vcl.Dock.Types,
  Vcl.Themes,
  Vcl.UITypes;
{$ENDREGION}

type
  /// <summary>캡션바에서 눌린 지점의 종류(히트테스트 결과).</summary>
  TDockPanelHit = (
    dphNone,
    dphCaption,
    dphDock,
    dphPin,
    dphClose
  );

  TDockPanel = class;

  /// <summary>패널 캡션 버튼 이벤트.</summary>
  TDockPanelEvent = procedure(ASender: TDockPanel) of object;
  { [platform] the right button on the caption: the host's menu at that screen point }
  TDockCaptionMenuEvent = procedure(ASender: TDockPanel; const AScreenPos: TPoint) of object;
  /// <summary>캡션 드래그 시작 통지(플로팅/재도킹의 출발점).</summary>
  TDockPanelDragEvent = procedure(ASender: TDockPanel; const AScreenPos: TPoint) of object;
  /// <summary>판이 실제로 화면에 보이게 되었거나 가려졌을 때.</summary>
  /// <param name="ASender">상태가 바뀐 판.</param>
  /// <param name="AShown">지금 보이면 True.</param>
  TDockShownEvent = procedure(ASender: TDockPanel; AShown: Boolean) of object;

  /// <summary>
  ///   도킹 단위 툴창. 캡션바(제목·핀·닫기) + 콘텐츠 컨트롤 1개.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDockPanel = class(TCustomContainer)
  private
    FAllowedAreas: TDockAreas;
    FAllowedGroups: string;
    FAllowFloat: Boolean;
    FCaptionColor: TColor;          // 캡션 배경(clNone=테마 tab.active 알파 0.5)
    FCaptionDividerColor: TColor;   // 캡션 하단 구분선(clNone=테마 border)
    FCaptionFontColor: TColor;      // 캡션 글자색(clNone=테마 text)
    FCaptionHeight: Integer;
    FShowCaptionDivider: Boolean;
    FContent: TControl;
    FDragging: Boolean;
    FHot: TDockPanelHit;
    FIconName: string;
    FMovable: Boolean;
    FPanelId: string;
    FPinned: Boolean;
    FPressed: TDockPanelHit;
    FActiveCaption: Boolean;
    FShowCaption: Boolean;
    FShowCloseButton: Boolean;
    FShowDockButton: Boolean;
    FShowPinButton: Boolean;
    FShown: Boolean;
    FTitle: string;

    FOnCaptionDblClick: TDockPanelEvent;
    FOnCaptionMenu: TDockCaptionMenuEvent;
    FOnClose: TDockPanelEvent;
    FOnDragEnd: TDockPanelDragEvent;
    FOnDragMove: TDockPanelDragEvent;
    FOnDragStart: TDockPanelDragEvent;
    FOnPinToggle: TDockPanelEvent;
    FOnRedock: TDockPanelEvent;
    FOnShownChanged: TDockShownEvent;
    /// <summary>판과 모든 조상이 지금 화면에 나와 있는지.</summary>
    function  IsActuallyShowing: Boolean;
    /// <summary>96DPI 논리값을 현재 PPI 로 스케일한다.</summary>
    function  Scaled(AValue: Integer): Integer;
    /// <summary>캡션바 사각형(ShowCaption=False 면 빈 사각형).</summary>
    function  CaptionRect: TRect;
    /// <summary>닫기 버튼 사각형.</summary>
    function  CloseRect: TRect;
    /// <summary>핀 버튼 사각형.</summary>
    function  PinRect: TRect;
    /// <summary>오른쪽에서 AVisibleIndex 번째 단추 자리(보이는 것만 센다).</summary>
    function  ButtonRect(AVisibleIndex: Integer): TRect;
    /// <summary>가장 왼쪽 단추의 왼변 — 제목이 쓸 수 있는 오른쪽 한계.</summary>
    function  ButtonsLeft: Integer;
    /// <summary>도크 복귀 버튼 사각형(ShowDockButton=False 면 빈 사각형).</summary>
    function  DockRect: TRect;
    procedure SetShowCloseButton(AValue: Boolean);
    procedure SetShowDockButton(AValue: Boolean);
    procedure SetShowPinButton(AValue: Boolean);
    /// <summary>좌표가 캡션바의 어느 요소에 해당하는지 판정한다.</summary>
    function  HitTest(AX, AY: Integer): TDockPanelHit;
    procedure SetCaptionColor(AValue: TColor);
    procedure SetCaptionDividerColor(AValue: TColor);
    procedure SetCaptionFontColor(AValue: TColor);
    procedure SetShowCaptionDivider(AValue: Boolean);
    procedure SetCaptionHeight(AValue: Integer);
    procedure SetContent(AValue: TControl);
    procedure SetIconName(const AValue: string);
    procedure SetMovable(AValue: Boolean);
    procedure SetPinned(AValue: Boolean);
    procedure SetShowCaption(AValue: Boolean);
    procedure SetActiveCaption(AValue: Boolean);
    procedure SetTitle(const AValue: string);
    /// <summary>호버 중인 캡션 단추에 맞춰 툴팁을 건다(단추 밖이면 지운다).</summary>
    procedure UpdateButtonHint;
    /// <summary>콘텐츠를 캡션바 아래 영역에 맞춘다.</summary>
    procedure UpdateContentBounds;
  protected
    procedure CancelPointerTracking; override;
    procedure CreateParams(var Params: TCreateParams); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure ThemeChanged; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DblClick; override;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure CMShowingChanged(var AMessage: TMessage); message CM_SHOWINGCHANGED;
    /// <summary>자식이 부모 바탕을 그려 달라고 할 때(DrawThemeParentBackground) 받은 DC 를 제 색으로 칠한다.</summary>
    procedure WMPrintClient(var AMessage: TWMPrintClient); message WM_PRINTCLIENT;

    /// <summary>보임 상태 변경 — OnShownChanged 를 발생시킨다.</summary>
    procedure DoShownChanged; virtual;

    /// <summary>캡션 더블클릭 — OnCaptionDblClick 을 발생시킨다(플로팅 창을 마지막 도크 위치로 복귀).</summary>
    procedure DoCaptionDblClick; virtual;

    /// <summary>닫기 버튼 실행 — OnClose 를 발생시킨다.</summary>
    procedure DoClose; virtual;
    /// <summary>도크 복귀 버튼 실행 — OnRedock 을 발생시킨다.</summary>
    procedure DoRedock; virtual;
    /// <summary>핀 토글 — Pinned 를 반전하고 OnPinToggle 을 발생시킨다.</summary>
    procedure DoPinToggle; virtual;
    /// <summary>캡션 드래그 시작 — OnDragStart 를 발생시킨다.</summary>
    procedure DoDragStart(const AScreenPos: TPoint); virtual;
    /// <summary>캡션 드래그 이동 — OnDragMove 를 발생시킨다.</summary>
    procedure DoDragMove(const AScreenPos: TPoint); virtual;
    /// <summary>캡션 드래그 종료 — OnDragEnd 를 발생시킨다.</summary>
    procedure DoDragEnd(const AScreenPos: TPoint); virtual;

    // IAccessibleControl — 툴창 이름은 제목으로 노출한다.
    function  UIAName: string; override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   지금 실제로 보이는지 다시 재고, <see cref="Shown"/> 과 다르면 갱신한 뒤
    ///   <see cref="OnShownChanged"/> 를 낸다. 같으면 아무 일도 하지 않는다.
    /// </summary>
    /// <remarks>
    ///   판 자신의 보임이 바뀌면 스스로 부른다. 조상(탭 시트·도크 호스트)이 감춰지거나
    ///   다시 보이는 것은 VCL 이 판에 알려 주지 않으므로, 도크 매니저가 탭 전환·배치·
    ///   띄우기·되붙이기·닫기 끝에서, 도크 호스트가 자신이 감춰지거나 보일 때 부른다.
    ///   그 밖의 조상을 앱이 감췄다면 앱이 불러야 한다.
    /// </remarks>
    procedure CheckShown;

    /// <summary>
    ///   마지막으로 알린 보임 상태. 판과 그 위의 모든 조상이 화면에 나와 있으면 True —
    ///   가려진 탭·자동 숨김으로 접힌 판·닫힌 판·감춘 호스트 안의 판은 False 다.
    /// </summary>
    property Shown: Boolean read FShown;

    /// <summary>
    ///   캡션(헤더) 배경색. <c>clNone</c>(기본)이면 <c>Theme('dock.caption.bg')</c> 로
    ///   칠한다. 색을 명시하면 불투명하게 칠한다.
    /// </summary>
    property CaptionColor: TColor read FCaptionColor write SetCaptionColor default clNone;
    /// <summary>캡션 하단 구분선 색. <c>clNone</c>(기본)이면 <c>Theme('border')</c>.</summary>
    property CaptionDividerColor: TColor read FCaptionDividerColor write SetCaptionDividerColor default clNone;
    /// <summary>캡션 글자색. <c>clNone</c>(기본)이면 <c>Theme('text')</c>.</summary>
    property CaptionFontColor: TColor read FCaptionFontColor write SetCaptionFontColor default clNone;
    /// <summary>캡션바 높이(96DPI 논리값). 현재 PPI로 환산하며, 음수는 0으로 처리한다.</summary>
    property CaptionHeight: Integer read FCaptionHeight write SetCaptionHeight;
    /// <summary>캡션 하단 구분선 표시 여부(기본 True = 기존 렌더).</summary>
    property ShowCaptionDivider: Boolean read FShowCaptionDivider write SetShowCaptionDivider default True;
    /// <summary>호스팅할 콘텐츠 컨트롤. 소유하지 않는다(패널 파괴가 해제하지 않음).</summary>
    property Content: TControl read FContent write SetContent;
    /// <summary>레이아웃 트리의 패널 ID 와 연결되는 식별자.</summary>
    property PanelId: string read FPanelId write FPanelId;
    /// <summary>고정(핀) 상태. False 면 자동 숨김 대상이 된다(Vcl.Dock.AutoHide).</summary>
    property Pinned: Boolean read FPinned write SetPinned default True;
    /// <summary>캡션바 표시 여부. 탭 존에 들어가면 사이트가 이를 끈다(탭이 제목을 대신).</summary>
    property ShowCaption: Boolean read FShowCaption write SetShowCaption default True;
    /// <summary>
    ///   포커스를 가진 패널의 캡션 — 강조색 바탕에 흰 글자(델파이의 활성 창 제목). 앱이 포커스를 보고 켠다.
    ///   캐스케이드나 CaptionColor 가 바탕을 정했으면 그것이 이긴다.
    /// </summary>
    property ActiveCaption: Boolean read FActiveCaption write SetActiveCaption default False;
    /// <summary>
    ///   캡션의 <b>닫기 버튼</b> 표시 여부(기본 True).
    /// </summary>
    /// <remarks>
    ///   사용자가 닫으면 안 되는 고정 패널(작업 영역·필수 도구창)은 False 로 둔다.
    ///   <para>False 면 <see cref="CloseRect"/> 가 빈 사각형을 돌려주므로 <b>히트테스트도 함께
    ///   막힌다</b> — 그리지 않는 것과 누를 수 없는 것이 한 곳에서 갈린다.</para>
    /// </remarks>
    property ShowCloseButton: Boolean read FShowCloseButton write SetShowCloseButton default True;
    /// <summary>도크 복귀 버튼 표시 여부(기본 False). 캡션바가 보일 때만 표시한다.</summary>
    property ShowDockButton: Boolean read FShowDockButton write SetShowDockButton default False;
    /// <summary>고정 핀 단추를 캡션에 보일지(기본 True).</summary>
    /// <remarks>
    ///   주의: <b>플로팅 중에는 끈다</b> — 핀은 「도크에 고정할지, 가장자리로 접을지」를 정하는
    ///   것이라 도크 밖에서는 가리키는 대상이 없다. 눌러도 아무 일이 없는 단추는
    ///   고장으로 읽힌다.
    ///   주의: False 면 <see cref="PinRect"/> 가 빈 사각형을 돌려주므로 <b>히트테스트도 함께</b>
    ///   꺼진다 — 그리는 자리와 맞히는 자리를 한 곳에서 낸다.
    ///   주의: <b>매니저에 등록된 판에서는 매니저가 관리한다</b> — <c>Movable</c>·매니저의
    ///   <c>LayoutLocked</c>·띄움·자동 숨김 상태로 정한다. 직접 쓴 값은 다음 배치 때 덮인다.
    /// </remarks>
    property ShowPinButton: Boolean read FShowPinButton write SetShowPinButton default True;
    /// <summary>캡션에 표시할 제목.</summary>
    property Title: string read FTitle write SetTitle;

    /// <summary>캡션을 더블클릭했을 때(플로팅 창을 마지막 도크 위치로 복귀시키는 데 쓴다).</summary>
    property OnCaptionDblClick: TDockPanelEvent read FOnCaptionDblClick write FOnCaptionDblClick;
    { [platform] the caption's menu (dock, float, auto hide, close): the IDE builds it }
    property OnCaptionMenu: TDockCaptionMenuEvent read FOnCaptionMenu write FOnCaptionMenu;
    /// <summary>도크 복귀 버튼을 눌렀을 때.</summary>
    property OnRedock: TDockPanelEvent read FOnRedock write FOnRedock;
    /// <summary>닫기 버튼을 눌렀을 때.</summary>
    property OnClose: TDockPanelEvent read FOnClose write FOnClose;
    /// <summary>캡션을 끌기 시작했을 때(플로팅/재도킹 출발점).</summary>
    property OnDragStart: TDockPanelDragEvent read FOnDragStart write FOnDragStart;
    /// <summary>캡션 드래그 중(매 이동). 스크린 좌표를 넘긴다.</summary>
    property OnDragMove: TDockPanelDragEvent read FOnDragMove write FOnDragMove;
    /// <summary>캡션 드래그를 놓았을 때(드롭). 스크린 좌표를 넘긴다.</summary>
    property OnDragEnd: TDockPanelDragEvent read FOnDragEnd write FOnDragEnd;
    /// <summary>핀 상태가 토글됐을 때.</summary>
    property OnPinToggle: TDockPanelEvent read FOnPinToggle write FOnPinToggle;
    /// <summary>
    ///   판이 실제로 보이게 되었거나 가려졌을 때(<see cref="Shown"/> 이 바뀔 때만). 보일 때만
    ///   내용을 새로 고치는 판(그래프·미리보기)이 쓴다.
    /// </summary>
    property OnShownChanged: TDockShownEvent read FOnShownChanged write FOnShownChanged;
  published
    { 상속 프로퍼티 재노출 — public 이 아니라 published 여야 오브젝트 인스펙터에 보이고
      .dfm 에 저장된다. }
    /// <summary>
    ///   이 패널을 <b>붙일 수 있는 방향</b>. 기본은 전부 허용.
    /// </summary>
    /// <remarks>
    ///   드래그 중 가이드 다이아몬드는 <b>여기 든 방향만</b> 그린다 — 갈 수 없는 곳은 아예
    ///   보이지 않아야 사용자가 헤매지 않는다.
    ///   예: 출력 창을 아래에만 붙이려면 <c>[daBottom, daCenter]</c>.
    ///   비우면(<c>[]</c>) 도킹 자체가 불가능해지므로 플로팅 전용 패널이 된다.
    /// </remarks>
    property AllowedAreas: TDockAreas read FAllowedAreas write FAllowedAreas
      default [daLeft, daRight, daTop, daBottom, daCenter];

    /// <summary>
    ///   이 패널을 받아 줄 <b>호스트 그룹</b> 목록(콤마·공백 구분). 비우면 모든 호스트 허용.
    /// </summary>
    /// <remarks>
    ///   호스트의 <c>DockGroup</c> 과 대조한다. 예: 디버그 창을 오른쪽 도크에만 두려면
    ///   그 호스트에 <c>DockGroup='debug'</c>, 패널에 <c>AllowedGroups='debug'</c>.
    ///   허용되지 않은 호스트 위에서는 가이드가 뜨지 않고 드롭해도 원위치에 남는다.
    /// </remarks>
    property AllowedGroups: string read FAllowedGroups write FAllowedGroups;

    /// <summary>
    ///   도크 밖으로 끌어내 <b>플로팅 창</b>으로 만들 수 있는지. 기본 True.
    /// </summary>
    /// <remarks>False 면 도크 밖으로 끌어도 제자리에 남는다(툴창 고정 정책).</remarks>
    property AllowFloat: Boolean read FAllowFloat write FAllowFloat default True;

    /// <summary>
    ///   이 판을 <b>제자리에서 옮길 수 있는지</b>. 기본 True.
    /// </summary>
    /// <remarks>
    ///   False 면 캡션·탭을 끌어 떼어 내거나 다른 자리·다른 호스트로 옮길 수 없고, 가장자리로
    ///   접는 핀 단추도 감춘다(쓰면 핀 단추가 이 값을 따라간다). 같은 탭 줄 안의 순서 바꾸기·
    ///   닫기·크기 조절은 그대로 된다.
    ///   <para>매니저의 <c>LayoutLocked</c> 가 켜져 있으면 이 값과 무관하게 핀 단추를 감춘다.
    ///   실제 판정은 <c>TDockManager.IsMovable</c> 이 한다.</para>
    /// </remarks>
    property Movable: Boolean read FMovable write SetMovable default True;

    /// <summary>
    ///   캡션 제목 왼쪽에 그릴 아이콘의 SVG 레지스트리 이름. 비우면 아이콘 없이 제목만 그린다.
    /// </summary>
    /// <remarks>탭으로 묶이면 캡션은 활성 판의 것이 보이므로 아이콘도 탭을 따라 바뀐다.</remarks>
    property IconName: string read FIconName write SetIconName;

    { 상속 프로퍼티 재노출 }
    property Align;
    property Anchors;
    property Enabled;
    property Font;
    property PopupMenu;
    property Visible;
  end;

const
  /// <summary>캡션바 기본 높이(96DPI 논리값).</summary>
  { 주의: 공용 표준(SC_PANEL_HEADER_HEIGHT=40)을 따르지 않는다 — 그 값은 검색창(28px)을
    담는 헤더(NavView·ContentPanel) 기준이고, 도크 캡션은 제목 글자와 핀/닫기 글리프뿐이라
    40 이면 띠가 과하게 두껍다.
    주의: 문서 탭 줄(Vcl.PageControl 의 TAB_BAR_H=30)과 같게 둔다 — 옆에 나란히 서므로 2px 만
    달라도 아랫선이 어긋나 보인다. 한쪽을 바꾸면 다른 쪽도 바꾼다. }
  { the title strip: the 18-pixel buttons with 3 above and below (2026-12-07: 30 was too tall) }
  SC_DOCK_CAPTION_HEIGHT = 24;
  /// <summary>캡션 버튼 한 변(96DPI 논리값).</summary>
  SC_DOCK_BUTTON_SIZE = 18;

/// <summary>
///   컨트롤의 배율을 그것이 담긴 폼의 배율에 맞춘다. 판을 사이트·띄운 창·팝아웃 자리로
///   옮긴 직후에 부른다. 이미 같으면 아무것도 하지 않으므로 여러 번 불러도 된다.
/// </summary>
/// <param name="AControl">맞출 컨트롤. nil 이거나 폼에 담겨 있지 않으면 아무것도 하지 않는다.</param>
/// <remarks>
///   폼의 배율은 <c>CurrentPPI</c>(핸들이 있으면 창의 실제 DPI)로 읽고, 컨트롤 쪽은
///   <c>ScaleForPPI</c> 가 내부 배율과 비교해 다를 때만 다시 스케일한다.
/// </remarks>
procedure SCDockMatchPPI(AControl: TControl);

var
  /// <summary>지금 끝나는 끌기는 <b>취소</b>다 — 매니저는 놓기로 처리하지 않고 표시만 거둔다.</summary>
  /// <remarks>판·탭이 캡처를 잃어 끌기를 접을 때 끌기 종료 통지를 내는 동안만 켠다(메인 스레드 전용).</remarks>
  GSCDockDragCancel: Boolean = False;

implementation

{$REGION 'uses'}
uses
  Vcl.WinForms,
  Vcl.Graphics,
  Vcl.Style,
  Vcl.Svg,
  Vcl.Dock.Site;
{$ENDREGION}

resourcestring
  SSCDockRedockHint = '도킹';
  SSCDockAutoHideHint = '자동 숨기기';
  SSCDockPinHint = '고정';
  SSCDockCloseHint = '닫기';

{$REGION 'TDockPanel'}

constructor TDockPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 기본은 "어디든" — 제약은 앱이 명시할 때만 걸린다(무회귀). }
  FAllowedAreas := SC_DOCK_ALL_AREAS;
  FAllowFloat := True;
  FMovable := True;
  // TPanel 과 동일한 창 설정 — csOpaque(배경 지우기 생략, 우리가 전면 페인트)
  // + csCaptureMouse(캡션 드래그·버튼 누름 추적). csDoubleClicks 로 캡션 더블클릭을 받는다.
  ControlStyle := ControlStyle + [csCaptureMouse, csOpaque, csDoubleClicks];
  FCaptionHeight := SC_DOCK_CAPTION_HEIGHT;

  { 헤더 색 기본값 — clNone 이면 기존 테마 렌더 그대로(회귀 0). }
  FCaptionColor := clNone;
  FCaptionDividerColor := clNone;
  FCaptionFontColor := clNone;
  FShowCaptionDivider := True;
  FPinned := True;
  FShowCaption := True;
  FShowCloseButton := True;
  FShowPinButton := True;
  FHot := dphNone;
  FPressed := dphNone;
  { 주의: <b>부모 색을 물려받지 않는다.</b> 띄우면 부모가 띄운 창인데 SC 폼의 Color 는
    테두리 색(window.border)이다 — 그대로 두면 ParentColor 인 내용(TWinFrame·트리)이 그 색으로
    칠해져 판이 회색·투명 구멍처럼 보인다. }
  Color := Theme('bg');
  Width := 200;
  Height := 160;
end;

procedure TDockPanel.ThemeChanged;
begin
  // 테마가 바뀌면 내용이 물려받을 색도 따라간다(생성자 주석 참조).
  Color := Theme('bg');

  inherited;
end;

procedure TDockPanel.CreateParams(var Params: TCreateParams);
begin
  inherited;

  // 자식(콘텐츠) 영역을 패널 페인트에서 제외 — D2D 재페인트가 자식 위를 덮어 자식이 스스로
  // 다시 그릴 때까지 빈 화면으로 보이는 문제를 막는다(TPanel 선례).
  Params.Style := Params.Style or WS_CLIPCHILDREN;
end;

function TDockPanel.Scaled(AValue: Integer): Integer;
begin
  // 하드코딩 px 금지 — 96DPI 논리값을 현재 PPI 로 환산한다.
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

function TDockPanel.CaptionRect: TRect;
begin
  if not FShowCaption then
  begin
    Exit(TRect.Empty);
  end;

  Result := TRect.Create(0, 0, Width, Scaled(FCaptionHeight));
end;

{ 주의: <b>단추 자리를 서로 물리지 않게 한다.</b> 핀이 닫기에서, 복귀가 핀에서 자리를
  이어받으면 — 핀을 감출 때 그 사각형이 <c>Empty</c>(0,0,0,0)가 되어 복귀 단추가
  <b>화면 밖(-22)</b>으로 밀리고, 제목의 오른쪽 끝도 0 이 되어 <b>제목이 통째로 사라진다</b>.
  그래서 <b>보이는 것만</b> 오른쪽부터 차례로 앉힌다. }
function TDockPanel.ButtonRect(AVisibleIndex: Integer): TRect;
begin
  var LSize := Scaled(SC_DOCK_BUTTON_SIZE);
  var LMargin := Scaled(4);
  var LGap := Scaled(2);
  var LCap := CaptionRect;
  var LTop := LCap.Top + (LCap.Height - LSize) div 2;
  var LRight := Width - LMargin - AVisibleIndex * (LSize + LGap);
  Result := TRect.Create(LRight - LSize, LTop, LRight, LTop + LSize);
end;

function TDockPanel.ButtonsLeft: Integer;
begin
  { 제목이 쓸 수 있는 오른쪽 한계 — <b>가장 왼쪽 단추</b>의 왼변. 단추가 하나도 없으면
    캡션 오른쪽 여백까지 쓴다. }
  var LCount := 0;
  if FShowCloseButton then
  begin
    Inc(LCount);
  end;

  if FShowPinButton then
  begin
    Inc(LCount);
  end;

  if FShowDockButton then
  begin
    Inc(LCount);
  end;

  if LCount = 0 then
  begin
    Exit(Width - Scaled(4));
  end;

  Result := ButtonRect(LCount - 1).Left;
end;

function TDockPanel.CloseRect: TRect;
begin
  { 감췄으면 빈 사각형 — 렌더와 히트테스트가 같은 판정을 쓰게 한다. }
  if not FShowCaption or not FShowCloseButton then
  begin
    Exit(TRect.Empty);
  end;

  Result := ButtonRect(0);
end;

function TDockPanel.PinRect: TRect;
begin
  if not FShowCaption or not FShowPinButton then
  begin
    Exit(TRect.Empty);
  end;

  Result := ButtonRect(Ord(FShowCloseButton));
end;

function TDockPanel.DockRect: TRect;
begin
  if not FShowCaption or not FShowDockButton then
  begin
    Exit(TRect.Empty);
  end;

  Result := ButtonRect(Ord(FShowCloseButton) + Ord(FShowPinButton));
end;

function TDockPanel.HitTest(AX, AY: Integer): TDockPanelHit;
begin
  Result := dphNone;
  if not FShowCaption then
  begin
    Exit;
  end;

  var LPoint := TPoint.Create(AX, AY);
  if not CaptionRect.Contains(LPoint) then
  begin
    Exit;
  end;

  if CloseRect.Contains(LPoint) then
  begin
    Exit(dphClose);
  end;

  if PinRect.Contains(LPoint) then
  begin
    Exit(dphPin);
  end;

  if DockRect.Contains(LPoint) then
  begin
    Exit(dphDock);
  end;

  Result := dphCaption;
end;

procedure TDockPanel.SetCaptionColor(AValue: TColor);
begin
  if FCaptionColor <> AValue then
  begin
    FCaptionColor := AValue;
    Invalidate;
  end;
end;

procedure TDockPanel.SetCaptionDividerColor(AValue: TColor);
begin
  if FCaptionDividerColor <> AValue then
  begin
    FCaptionDividerColor := AValue;
    Invalidate;
  end;
end;

procedure TDockPanel.SetCaptionFontColor(AValue: TColor);
begin
  if FCaptionFontColor <> AValue then
  begin
    FCaptionFontColor := AValue;
    Invalidate;
  end;
end;

procedure TDockPanel.SetShowCaptionDivider(AValue: Boolean);
begin
  if FShowCaptionDivider <> AValue then
  begin
    FShowCaptionDivider := AValue;
    Invalidate;
  end;
end;

procedure TDockPanel.SetCaptionHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FCaptionHeight = AValue then
  begin
    Exit;
  end;

  FCaptionHeight := AValue;
  UpdateContentBounds;
  Invalidate;
end;

procedure TDockPanel.SetContent(AValue: TControl);
begin
  if FContent = AValue then
  begin
    Exit;
  end;

  FContent := AValue;
  if Assigned(FContent) then
  begin
    // Parent 를 가장 먼저 지정한다(윈도우 핸들 확보).
    FContent.Parent := Self;
    FContent.Align := alNone;   // 캡션바를 피해 직접 배치한다
    UpdateContentBounds;
  end;
end;

procedure TDockPanel.SetIconName(const AValue: string);
begin
  if FIconName = AValue then
  begin
    Exit;
  end;

  FIconName := AValue;
  Invalidate;
end;

procedure TDockPanel.SetMovable(AValue: Boolean);
begin
  FMovable := AValue;
  // 핀은 「가장자리로 옮겨 접기」라 옮길 수 없는 판에서는 누를 대상이 없다.
  ShowPinButton := AValue;
end;

procedure TDockPanel.SetPinned(AValue: Boolean);
begin
  if FPinned = AValue then
  begin
    Exit;
  end;

  FPinned := AValue;
  Invalidate;
end;

procedure TDockPanel.SetActiveCaption(AValue: Boolean);
begin
  if FActiveCaption <> AValue then
  begin
    FActiveCaption := AValue;
    Invalidate;
  end;
end;

procedure TDockPanel.SetShowCaption(AValue: Boolean);
begin
  if FShowCaption = AValue then
  begin
    Exit;
  end;

  FShowCaption := AValue;
  UpdateContentBounds;
  Invalidate;
end;

procedure TDockPanel.SetShowCloseButton(AValue: Boolean);
begin
  if FShowCloseButton <> AValue then
  begin
    FShowCloseButton := AValue;
    Invalidate;
  end;
end;

procedure TDockPanel.SetShowDockButton(AValue: Boolean);
begin
  if FShowDockButton = AValue then
  begin
    Exit;
  end;

  FShowDockButton := AValue;
  Invalidate;
end;

procedure TDockPanel.SetShowPinButton(AValue: Boolean);
begin
  if FShowPinButton = AValue then
  begin
    Exit;
  end;

  FShowPinButton := AValue;
  Invalidate;
end;


procedure TDockPanel.SetTitle(const AValue: string);
begin
  if FTitle = AValue then
  begin
    Exit;
  end;

  FTitle := AValue;
  Invalidate;

  { 주의: <b>탭으로 묶인 판은 사이트의 탭 머리글에도 제목이 있다</b> — 묶인 뒤에 제목을 바꾸면(언어 전환 등)
    탭 머리글은 묶일 때의 글자 그대로 남았다(RefreshTitles 를 부르는 곳이 없었다). }
  {   묶이면 판의 부모는 탭 시트(시트 → 탭 컨트롤 → 사이트)라 위로 올라가며 사이트를 찾는다. }
  var LParent := Parent;
  while Assigned(LParent) and not (LParent is TDockSite) do
  begin
    LParent := LParent.Parent;
  end;
  if Assigned(LParent) then
  begin
    TDockSite(LParent).RefreshTitles;
  end;
end;

procedure TDockPanel.UpdateContentBounds;
begin
  if not Assigned(FContent) then
  begin
    Exit;
  end;

  var LTop := CaptionRect.Bottom;
  FContent.SetBounds(0, LTop, Width, Height - LTop);
end;

procedure TDockPanel.Resize;
begin
  inherited;
  UpdateContentBounds;
end;

procedure TDockPanel.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited ChangeScale(M, D, isDpiChange);
  // 캡션 높이는 96DPI 논리값으로 보관하므로 여기서 재계산할 필요가 없다.
  // 실제 픽셀 환산은 Scaled() 가 CurrentPPI 로 매번 수행한다.
  UpdateContentBounds;
end;

procedure TDockPanel.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton = mbRight then
  begin
    { [platform] the caption's menu }
    if Assigned(FOnCaptionMenu) and (HitTest(AX, AY) = dphCaption) then
      FOnCaptionMenu(Self, ClientToScreen(TPoint.Create(AX, AY)));
    Exit;
  end;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  FPressed := HitTest(AX, AY);
  if FPressed <> dphNone then
  begin
    Invalidate;
  end;

  // 캡션 본문을 눌렀다고 바로 드래그를 시작하지 않는다 — 실제로 움직여야(MouseMove) 시작한다.
  // 그래야 단순 클릭과 구분되고, 클릭만으로 도크 가이드가 뜨는 일이 없다.
end;

procedure TDockPanel.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  // 캡션 본문을 누른 채 움직이는 중 — 드래그(재도킹/플로팅). 캡처를 갖고 있어 밖으로 나가도 온다.
  if (FPressed = dphCaption) and (ssLeft in AShift) then
  begin
    var LScreen := ClientToScreen(TPoint.Create(AX, AY));
    if not FDragging then
    begin
      FDragging := True;
      DoDragStart(LScreen);
    end
    else
    begin
      DoDragMove(LScreen);
    end;

    Exit;
  end;

  var LHot := HitTest(AX, AY);
  // 버튼 강조는 버튼 위에서만 — 캡션 본문은 호버 표시가 없다.
  if not (LHot in [dphDock, dphPin, dphClose]) then
  begin
    LHot := dphNone;
  end;

  if FHot <> LHot then
  begin
    FHot := LHot;
    UpdateButtonHint;
    Invalidate;
  end;
end;

procedure TDockPanel.UpdateButtonHint;
begin
  { 아이콘만 있는 단추라 툴팁이 이름표다. 단추 위에서만 걸고 벗어나면 지운다 — 판 전체에
    남기면 캡션 본문에서도 뜬다. }
  var LHint := '';
  case FHot of
    dphDock:
      begin
        LHint := SSCDockRedockHint;
      end;
    dphPin:
      begin
        if FPinned then
        begin
          LHint := SSCDockAutoHideHint;
        end
        else
        begin
          LHint := SSCDockPinHint;
        end;
      end;
    dphClose:
      begin
        LHint := SSCDockCloseHint;
      end;
  end;

  if Hint = LHint then
  begin
    Exit;
  end;

  Hint := LHint;
  ShowHint := LHint <> '';
  Application.CancelHint;
end;

procedure TDockPanel.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LWasPressed := FPressed;
  FPressed := dphNone;

  // 드래그 중이었으면 드롭으로 마무리한다(버튼 클릭 판정보다 우선).
  if FDragging then
  begin
    FDragging := False;
    DoDragEnd(ClientToScreen(TPoint.Create(AX, AY)));
    Invalidate;
    Exit;
  end;

  // 누른 곳과 뗀 곳이 같을 때만 실행한다(버튼 밖으로 끌어내면 취소 — 표준 버튼 관례).
  if (LWasPressed <> dphNone) and (LWasPressed = HitTest(AX, AY)) then
  begin
    { 닫기·핀·재도킹은 판을 커서 밑에서 치운다 — CM_MOUSELEAVE 가 오지 않아, 다시 열었을 때 단추의
      호버 색과 툴팁이 남아 있었다. 치우기 전에 여기서 푼다. }
    FHot := dphNone;
    UpdateButtonHint;

    case LWasPressed of
      dphClose:
        begin
          DoClose;
        end;
      dphPin:
        begin
          DoPinToggle;
        end;
      dphDock:
        begin
          DoRedock;
        end;
    end;
  end;

  Invalidate;
end;

procedure TDockPanel.DblClick;
begin
  inherited;

  // 캡션 본문 더블클릭만 처리한다(버튼 위 더블클릭은 무시). 더블클릭한 자리로 캡션 히트를 판정한다.
  var LPoint := DblClickPos;
  if HitTest(LPoint.X, LPoint.Y) = dphCaption then
  begin
    DoCaptionDblClick;
  end;
end;

procedure TDockPanel.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;
  if FHot <> dphNone then
  begin
    FHot := dphNone;
    UpdateButtonHint;
    Invalidate;
  end;
end;

procedure TDockPanel.WMPrintClient(var AMessage: TWMPrintClient);
begin
  { 주의: TWinFrame 같은 VCL 창 내용은 ParentBackground 라, 비주얼 테마가 켜진 앱에서는 바탕을 이 판에
    그려 달라고 한다(DrawThemeParentBackground → WM_PRINTCLIENT). 이 판은 D2D 로 <b>창에</b> 그려
    받은 DC 에는 아무것도 못 그리므로, 자식이 덮지 않은 여백이 칠해지지 않은 채 남아 띄운 창에서
    바탕화면이 비친다. 그 DC 를 제 색으로 칠한다.
    주의: 내용의 ParentBackground 를 <b>끄는 것으로 풀지 않는다</b> — 그러면 VCL 이 부모의 다시 그리기를
      그 내용 아래로 전파하지 않아(TWinControl.CMInvalidate 는 csParentBackground 자식에게만 넘긴다)
      탭을 바꾸거나 띄울 때 판이 <b>통째로 그려지지 않는다</b>. }
  var LBrush := CreateSolidBrush(ColorToRGB(Color));
  try
    var LRect := ClientRect;
    Winapi.Windows.FillRect(AMessage.DC, LRect, LBrush);
  finally
    DeleteObject(LBrush);
  end;

  AMessage.Result := 1;
end;

procedure TDockPanel.CMShowingChanged(var AMessage: TMessage);
begin
  inherited;
  CheckShown;
end;

function TDockPanel.IsActuallyShowing: Boolean;
begin
  { 주의: <c>Showing</c> 하나로는 모자란다 — VCL 은 조상을 감출 때 자손의 <c>Showing</c> 을
    고치지 않는다(<c>TWinControl.UpdateShowing</c> 은 숨길 때 자식으로 내려가지 않는다).
    가려진 탭의 판은 시트가 감춰질 뿐 판 자신은 그대로 <c>Showing</c> 이다. 그래서 위로
    올라가며 하나라도 감춰졌으면 안 보이는 것으로 본다. 끝은 폼이거나 남의 창에 얹힌
    컨트롤이어야 한다 — 부모를 잃은 판(닫힘·자동 숨김)은 거기서 걸린다. }
  var LControl: TWinControl := Self;
  while Assigned(LControl) do
  begin
    if not LControl.Showing then
    begin
      Exit(False);
    end;

    if not Assigned(LControl.Parent) then
    begin
      Exit((LControl is TCustomWinForm) or (LControl.ParentWindow <> 0));
    end;

    LControl := LControl.Parent;
  end;

  Result := False;
end;

procedure TDockPanel.CheckShown;
begin
  // 보임은 VCL 의 Showing 이 이미 계산한다 — 상태를 따로 추적하면 탭·자동 숨김·호스트 감춤 경로마다 어긋난다.
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LShown := IsActuallyShowing;
  if LShown = FShown then
  begin
    Exit;
  end;

  FShown := LShown;
  DoShownChanged;
end;

procedure TDockPanel.DoShownChanged;
begin
  if Assigned(FOnShownChanged) then
  begin
    FOnShownChanged(Self, FShown);
  end;
end;

procedure TDockPanel.DoCaptionDblClick;
begin
  if Assigned(FOnCaptionDblClick) then
  begin
    FOnCaptionDblClick(Self);
  end;
end;

procedure TDockPanel.CancelPointerTracking;
begin
  inherited;

  { 주의: 캡션을 끄는 도중 캡처를 잃으면(Alt+Tab, 모달 창, 화면 잠금) 버튼 떼기가 오지 않는다. 그대로 두면
    도킹 안내(다이아몬드)와 고스트가 화면에 남고, 다음에 캡션을 그냥 눌렀다 떼는 것이 「놓기」가 되어 판이 엉뚱하게
    떠오르거나 다시 붙는다. 끌기를 <b>취소</b>로 끝낸다 — 매니저는 아무것도 옮기지 않고 표시만 거둔다. }
  FPressed := dphNone;

  if FDragging then
  begin
    FDragging := False;
    GSCDockDragCancel := True;
    try
      DoDragEnd(Mouse.CursorPos);
    finally
      GSCDockDragCancel := False;
    end;

    Invalidate;
  end;
end;

procedure TDockPanel.DoClose;
begin
  if Assigned(FOnClose) then
  begin
    FOnClose(Self);
  end;
end;

procedure TDockPanel.DoRedock;
begin
  if Assigned(FOnRedock) then
  begin
    FOnRedock(Self);
  end;
end;

procedure TDockPanel.DoPinToggle;
begin
  Pinned := not Pinned;
  if Assigned(FOnPinToggle) then
  begin
    FOnPinToggle(Self);
  end;
end;

procedure TDockPanel.DoDragStart(const AScreenPos: TPoint);
begin
  if Assigned(FOnDragStart) then
  begin
    FOnDragStart(Self, AScreenPos);
  end;
end;

procedure TDockPanel.DoDragMove(const AScreenPos: TPoint);
begin
  if Assigned(FOnDragMove) then
  begin
    FOnDragMove(Self, AScreenPos);
  end;
end;

procedure TDockPanel.DoDragEnd(const AScreenPos: TPoint);
begin
  if Assigned(FOnDragEnd) then
  begin
    FOnDragEnd(Self, AScreenPos);
  end;
end;

function TDockPanel.UIAName: string;
begin
  if FTitle <> '' then
  begin
    Result := FTitle;
  end
  else
  begin
    Result := inherited UIAName;
  end;
end;

procedure TDockPanel.DoPaintD2D(ACanvas: TD2DCanvas);

  // 핀 글리프 — 꽂힌 상태는 세로, 풀린 상태는 눕힌 모양으로 구분한다.
  procedure DrawPinGlyph(const ARect: TRect; AColor: TColor);
  begin
    { 탭의 고정 표시·메뉴의 pin 아이콘과 같은 압정이다 — 꽂힌 상태는 세로, 풀린 상태는 눕힌다. }
    D2D.DrawPin((ARect.Left + ARect.Right) div 2, (ARect.Top + ARect.Bottom) div 2, AColor, 1.0, Scaled(11),
      not FPinned);
  end;


  { 도크 복귀 글리프 — 창 틀의 왼쪽 띠(붙을 자리)와 그쪽을 가리키는 화살표.
    주의: 윗변을 채운 사각형은 쓰지 않는다 — 그것은 <b>최대화 단추</b>의 모양이라 「창을 키운다」로
    읽힌다. }
  procedure DrawDockGlyph(const ARect: TRect; AColor: TColor);
  begin
    var LCX := (ARect.Left + ARect.Right) div 2;
    var LCY := (ARect.Top + ARect.Bottom) div 2;
    var LD := Scaled(5);

    var LBox := TRect.Create(LCX - LD, LCY - LD, LCX + LD, LCY + LD);
    D2D.DrawLine(LBox.Left, LBox.Top, LBox.Right, LBox.Top, AColor, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LBox.Left, LBox.Bottom, LBox.Right, LBox.Bottom, AColor, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LBox.Left, LBox.Top, LBox.Left, LBox.Bottom, AColor, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LBox.Right, LBox.Top, LBox.Right, LBox.Bottom, AColor, 1.0, SC_STROKE_THIN);

    // 붙을 자리 — 왼쪽 띠를 채운다.
    var LStrip := LBox.Left + Scaled(3);
    D2D.FillRect(TRect.Create(LBox.Left, LBox.Top, LStrip, LBox.Bottom), AColor, 1.0);

    // 띠를 가리키는 화살표(←).
    var LTip := LStrip + Scaled(1);
    var LTail := LBox.Right - Scaled(2);
    var LHead := Scaled(2);
    D2D.DrawLine(LTip, LCY, LTail, LCY, AColor, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LTip, LCY, LTip + LHead, LCY - LHead, AColor, 1.0, SC_STROKE_THIN);
    D2D.DrawLine(LTip, LCY, LTip + LHead, LCY + LHead, AColor, 1.0, SC_STROKE_THIN);
  end;

  procedure DrawButton(const ARect: TRect; AHit: TDockPanelHit);
  begin
    if ARect.IsEmpty then
    begin
      Exit;
    end;

    { 상태별 파트(::button) — 미지정 시 기존 리터럴(회귀 0). CaptionBar 등의 ::button 과
      같은 개념 재사용. }
    var LBtnState := ssNormal;
    if FPressed = AHit then
    begin
      LBtnState := ssPressed;
    end
    else
    if FHot = AHit then
    begin
      LBtnState := ssHover;
    end;

    { 닫기는 앱의 모든 닫기 단추와 같은 모양이다(문서 탭과 같다). 사각 배경을 깔지 않는다. }
    if AHit = dphClose then
    begin
      D2D.DrawCloseButton((ARect.Left + ARect.Right) div 2, (ARect.Top + ARect.Bottom) div 2, Scaled(16), Scaled(6),
        LBtnState <> ssNormal, Theme('text.secondary'));

      Exit;
    end;

    var LBtnStyle := ResolvedPartStyle('button', LBtnState);

    // 눌림/호버 배경 — 닫기는 위험 동작이라 눌렀을 때 더 강하게 표시한다.
    if LBtnState = ssPressed then
    begin
      var LBtnBg: TColor;
      SCResolveColor(LBtnStyle.Bg, Theme('accent'), LBtnBg);
      D2D.FillRoundRect(ARect, Scaled(3), LBtnBg, 0.35);
    end
    else
    if LBtnState = ssHover then
    begin
      var LBtnBg: TColor;
      SCResolveColor(LBtnStyle.Bg, Theme('accent'), LBtnBg);
      D2D.FillRoundRect(ARect, Scaled(3), LBtnBg, 0.18);
    end;

    var LColorDefault := Theme('text.secondary');
    if LBtnState <> ssNormal then
    begin
      LColorDefault := Theme('text');
    end;

    var LColor: TColor;
    SCResolveColor(LBtnStyle.Fg, LColorDefault, LColor);

    case AHit of
      dphDock:
        begin
          DrawDockGlyph(ARect, LColor);
        end;
    else
      DrawPinGlyph(ARect, LColor);
    end;
  end;

begin
  // 주의: BeginDraw 를 했으면 반드시 EndDraw 로 제출해야 한다 — 빠뜨리면 그리기 명령이 쌓이기만
  // 하고 화면에는 아무것도 나오지 않는다(실측으로 겪음: 캡션바가 통째로 안 보였다).
  // 아래 조기 Exit 경로에서도 새어나가지 않도록 try..finally 로 감싼다.
  // 배경 + 테두리 — base 가 스타일시트를 인식해 처리한다.
  DrawContainerFrame(D2D);

  if not FShowCaption then
  begin
    Exit;
  end;

  var LCap := CaptionRect;

  { 캡션 배경·구분선·글자색 — 캐스케이드(::header/::separator) > 프로퍼티(B 축) > 테마
    리터럴 순. 캐스케이드·프로퍼티 둘 다 미지정(clNone)이면 테마 폴백. }
  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);

  var LCapBg := SCPickColor(LHeaderStyle.Bg, FCaptionColor);
  var LActiveTint := False;
  if LCapBg = clNone then
  begin
    { 주의: 캡션 기본색은 dock.caption.bg 다 — tab.active(라이트에서 흰색)는 콘텐츠(흰 바탕)와
      같은 색이라 제목 띠가 사라져 패널 경계가 읽히지 않는다. }
    LCapBg := Theme('dock.caption.bg');
    { the active panel: the accent laid thinly over the strip, its text and buttons as they are (2026-12-07: a
      solid accent stood out too much) }
    LActiveTint := FActiveCaption;
  end;

  D2D.FillRect(LCap, LCapBg, 1.0);
  if LActiveTint then
  begin
    D2D.FillRect(LCap, Theme('accent'), 0.16);
  end;

  var LSepStyle := ResolvedPartStyle('separator', ssNormal);
  var LCapLine := SCPickColor(LSepStyle.BorderColor, FCaptionDividerColor);
  if LCapLine = clNone then
  begin
    LCapLine := Theme('border');
  end;

  if FShowCaptionDivider then
  begin
    D2D.DrawLine(LCap.Left, LCap.Bottom - 1, LCap.Right, LCap.Bottom - 1, LCapLine, 1.0, 1.0);
  end;

  var LCapFg := SCPickColor(LHeaderStyle.Fg, FCaptionFontColor);
  if LCapFg = clNone then
  begin
    LCapFg := Theme('text');
  end;

  var LTitleLeft := LCap.Left + Scaled(8);
  if FIconName <> '' then
  begin
    var LIconSize := Scaled(16);
    SvgIcons.Draw(FIconName, D2D, LTitleLeft, LCap.Top + (LCap.Height - LIconSize) div 2, LIconSize, LCapFg);
    LTitleLeft := LTitleLeft + LIconSize + Scaled(6);
  end;

  // 제목 — 버튼 영역을 침범하지 않게 오른쪽 여백을 확보한다.
  if FTitle <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style);

    var LTextRect := LCap;
    LTextRect.Left := LTitleLeft;
    // 가장 왼쪽 버튼(도크 버튼이 보이면 그것, 아니면 핀) 앞까지 제목을 그린다.
    if FShowDockButton then
    begin
      LTextRect.Right := DockRect.Left - Scaled(4);
    end
    else
    begin
      LTextRect.Right := ButtonsLeft - Scaled(4);
    end;

    if LTextRect.Right > LTextRect.Left then
    begin
      D2D.DrawTextRect(LTextRect, FTitle, taLeftJustify, LCapFg);
    end;
  end;

  if FShowDockButton then
  begin
    DrawButton(DockRect, dphDock);
  end;

  if FShowPinButton then
  begin
    DrawButton(PinRect, dphPin);
  end;

  if FShowCloseButton then
  begin
    DrawButton(CloseRect, dphClose);
  end;
end;

{$ENDREGION}

procedure SCDockMatchPPI(AControl: TControl);
begin
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  var LForm := GetParentForm(AControl);
  if not Assigned(LForm) then
  begin
    Exit;
  end;

  { 주의: VCL 13 의 SetParent 는 루트 폼의 <b>기록된</b> 배율(FCurrentPPI)로만 맞춘다.
    창이 다른 배율 모니터에 놓였는데 아직 그 배율을 반영하지 못한 틈에 옮겨 오면 판의 글자·여백이
    옛 배율로 남는다(설계 §3.4). 그래서 창의 실제 배율로 한 번 더 맞춘다.
    주의: <c>AControl.CurrentPPI</c> 와 비교하지 않는다 — 핸들이 있으면 그것도 창의 DPI 를 돌려줘
    늘 같게 보인다. 비교는 내부 배율을 아는 <c>ScaleForPPI</c> 에 맡긴다. }
  AControl.ScaleForPPI(LForm.CurrentPPI);
end;

end.
