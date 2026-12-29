unit Vcl.Controls;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  System.UITypes,
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Win32.Graphics.Direct2D.Common,
  Win32.Graphics.Direct2D,
  Win32.Graphics.Dxgi.Common,
  export Vcl.WinControls,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.AnimEngine,   // TAnimHandle — 진행 중인 전환 트랙을 붙잡아 둔다
  Vcl.PropertyTypes,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.ControlEvents,
  Vcl.Style,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>컨트롤을 코드로 다루다 계약이 어긋났을 때.</summary>
  EControlError = class(Exception);

  /// <summary>
  ///   SC 컨트롤이 소유하는 항목 컬렉션의 공통 베이스.
  /// </summary>
  /// <remarks>
  ///   주의: <b>항목이 드나들면 소유 컨트롤에 구조 변경을 알린다.</b> UIA 클라이언트는 자식
  ///   목록을 캐시하므로, 알리지 않으면 낡은 목록을 들고 있어 스크린리더가 <b>없는
  ///   항목을 읽고</b> 에이전트가 사라진 요소를 조작하려 한다.
  ///   <para>주의: <c>TOwnedCollection</c> 대신 이것을 상속하는 것만으로 얻는다 — 컬렉션이
  ///   40종이 넘어, 바뀌는 자리마다 통지를 얹는 방식으로는 반드시 빠뜨린다.</para>
  ///   <para>소유자가 SC 컨트롤이 아니면(메뉴·이미지 목록 등 비시각 컴포넌트) 아무것도
  ///   하지 않는다.</para>
  /// </remarks>
  TControlOwnedCollection = class(TOwnedCollection)
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
  end;

  /// <summary>UIA 통지의 갈래.</summary>
  TUIANotifyKind = (
    nkFocus,
    nkProperty,
    nkEvent,
    nkStructure
  );

  /// <summary>통지가 실제로 나갔는지, 나가지 않았다면 왜인지.</summary>
  TUIANotifyState = (
    nsSent,
    nsSameValue,
    nsNoProvider,
    nsNoListener
  );

  /// <summary>UIA 통지를 가로채 기록하는 계측 훅의 형태.</summary>
  /// <param name="AControl">통지를 낸 컨트롤.</param>
  /// <param name="AKind">포커스·속성·이벤트 중 무엇인지.</param>
  /// <param name="AId">UIA_*PropertyId 또는 UIA_*EventId.</param>
  /// <param name="AOld">이전 값(속성일 때만 뜻이 있다).</param>
  /// <param name="ANew">새 값(속성일 때만 뜻이 있다).</param>
  /// <param name="AState">실제로 나갔는지, 아니면 어디서 걸렸는지.</param>
  TUIANotifyLogProc = reference to procedure(AControl: TControl;
    AKind: TUIANotifyKind; AId: Cardinal; const AOld, ANew: OleVariant;
    AState: TUIANotifyState);

var
  /// <summary>UIA 통지 계측 훅. 지정하면 <b>모든</b> SC 컨트롤의 통지가 여기로 먼저 들른다.</summary>
  /// <remarks>
  ///   주의: <b>개발·검증 전용이다.</b> 제품 코드에서 켜 두지 말 것 — 통지마다 클로저 호출이 붙는다.
  ///   <para>주의: 이 훅은 <b>가드보다 앞</b>에서 불린다. 그래야 "보내려 했는데 듣는 이가 없어
  ///   건너뛰었다"와 "관문 자체가 안 걸려 아무 시도도 없었다"를 가를 수 있다 — 보조기술
  ///   없이도 관문이 제대로 걸렸는지 확인하려면 이 구분이 있어야 한다.</para>
  ///   <para>어느 스레드에서든 불릴 수 있다. UI 를 건드린다면 <c>TThread.Queue</c> 로 넘길 것.</para>
  /// </remarks>
  UIANotifyLog: TUIANotifyLogProc;

type
  /// <summary>
  ///   다국어 지원 인터페이스. 모든 SC 컴포넌트가 구현합니다.
  /// </summary>
  ILanguage = interface
    ['{A3F7B2C1-8D4E-4F6A-9E2B-1C5D7F8A0E3B}']
    /// <summary>
    ///   현재 언어 설정에 맞춰 텍스트를 갱신합니다.
    /// </summary>
    procedure ApplyLanguage;
  end;

  /// <summary>
  ///   테마 지원 인터페이스. 모든 SC 컴포넌트가 구현합니다.
  /// </summary>
  IThemeable = interface
    ['{B4F8C3D2-9E5F-4A7B-AE3C-2D6E8F9B1F4C}']
    /// <summary>
    ///   현재 테마에 맞춰 색상/스타일을 갱신합니다.
    /// </summary>
    procedure ApplyTheme;
  end;

  /// <summary>여러 줄을 보이는 컨트롤(메모·목록·표)이 줄 수에 맞는 자기 높이를 알려 줍니다.</summary>
  /// <remarks><c>TFieldBox.LineCount</c> 가 씁니다 — 폼에는 픽셀이 아니라 줄 수를 적습니다.</remarks>
  ILineSized = interface
    ['{9C41B7E6-0D58-4F2B-A3C9-7E1D6B24F085}']
    /// <summary><paramref name="ACount"/> 줄이 다 보이는 높이(머리글·바닥글·안 여백 포함, 논리 px).</summary>
    function HeightForLines(ACount: Integer): Integer;
    /// <summary>줄 수를 정하지 않았을 때의 줄 수.</summary>
    function UsualLines: Integer;
  end;

  /// <summary>
  ///   입력 컨트롤이 <b>오류 상태</b>를 표시할 수 있음을 알리는 인터페이스.
  /// </summary>
  /// <remarks>
  ///   주의: 검증기(<c>TValidator</c>)가 어느 컨트롤에 사유를 세울 수 있는지 <b>클래스로
  ///   판정하는 것</b>을 대신한다. <c>if AControl is TCustomEdit</c> 로 가르면
  ///   메모·태그 입력처럼 그 계보 밖의 컨트롤은 <b>검증에 걸려도 아무 표시가 나지 않는다</b> —
  ///   말풍선이 한 번 뜨고 사라지면 어느 칸이 문제였는지 알 수 없다.
  ///   새 입력 컨트롤은 이 인터페이스만 구현하면 검증기가 자동으로 알아본다.
  /// </remarks>
  IErrorState = interface
    ['{4E8B1C57-2A93-4D06-8F71-6B0C9E3A5D28}']
    /// <summary>오류 사유를 세우거나(문자열) 지운다(빈 문자열).</summary>
    /// <param name="AValue">사용자에게 보일 사유. 빈 문자열이면 정상 상태로 되돌린다.</param>
    procedure SetErrorText(const AValue: string);
    /// <summary>지금 세워져 있는 오류 사유. 없으면 빈 문자열.</summary>
    function  GetErrorText: string;
  end;

  /// <summary>
  ///   입력 컨트롤이 <b>자기 규칙으로 스스로 검증</b>할 수 있음을 알리는 인터페이스.
  ///   <c>TCustomForm.ValidateInputs</c> 가 탭 순서로 모아 부른다.
  /// </summary>
  /// <remarks>
  ///   규칙(<c>Required</c>·<c>MinLength</c>·<c>Pattern</c>·<c>OnValidate</c>)은 컨트롤에 선언해 두고,
  ///   저장 시점에는 폼이 한 번에 모은다 — 저장 단추마다 칸을 나열하던 코드가 한 줄이 된다.
  ///   주의: 여기서는 <b>판정만</b> 한다. 오류 표시(<see cref="IErrorState"/>)·포커스·말풍선은
  ///   검증기가 맡는다 — 둘을 섞으면 「판정만 하고 싶은」 호출(저장 단추 활성화)이 불가능해진다.
  /// </remarks>
  IValidatable = interface
    ['{9C4D2E71-6B5A-4F38-A2D0-3E7C1B8F5A64}']
    /// <summary>자기 규칙을 평가한다.</summary>
    /// <param name="AError">실패면 사용자에게 보일 사유(항목 이름을 앞에 붙인 완성 문장).</param>
    /// <returns>통과면 True.</returns>
    function  ValidateInput(out AError: string): Boolean;
  end;

  /// <summary>앱 규칙으로 값을 검증하는 이벤트. <c>AError</c> 를 채우면 실패.</summary>
  TValidateInputEvent = procedure(Sender: TObject; var AError: string) of object;

  /// <summary>
  ///   오류 사유가 힌트를 덮어쓰는 동안 앱의 원래 힌트를 보관하는 자리. <see cref="ApplyErrorHint"/> 와 짝.
  /// </summary>
  TSavedHint = record
    Hint: string;
    ParentShowHint: Boolean;
    ShowHint: Boolean;
    Saved: Boolean;
  end;

/// <summary>
///   오류 사유를 컨트롤의 힌트로 보이고, 지울 때는 앱의 원래 힌트를 되돌린다.
///   <c>IErrorState.SetErrorText</c> 구현이 부른다.
/// </summary>
/// <remarks>
///   주의: 되돌리지 않으면 한 번 검증에 걸린 칸은 고친 뒤에도 마우스를 올리면 옛 사유가 뜬다 —
///   에디트·메모에서 실측한 결함이다. 보관은 처음 오류가 세워질 때 한 번만 한다.
/// </remarks>
/// <param name="AControl">힌트를 바꿀 컨트롤.</param>
/// <param name="AError">세울 사유. 빈 문자열이면 되돌린다.</param>
/// <param name="ASaved">원래 힌트 보관소(컨트롤이 필드로 든다).</param>
procedure ApplyErrorHint(AControl: TControl; const AError: string; var ASaved: TSavedHint);

type
  /// <summary>
  ///   자식을 <b>화면에 드러낼 수 있는 컨테이너</b> — 페이지 컨트롤은 그 자식이 든 탭을 펼치고,
  ///   스크롤 상자는 그 자식이 보이는 자리로 스크롤한다.
  /// </summary>
  /// <remarks>
  ///   검증기가 실패한 칸에 포커스를 주기 전에 조상들을 이것으로 연다. 구체 클래스를 알면 하위
  ///   패키지에 의존하게 되므로(페이지 컨트롤은 Widgets 패키지) 인터페이스로 묻는다.
  /// </remarks>
  IRevealHost = interface
    ['{2F7A9D41-8C3E-4B65-9E12-7D0B5A6C3F88}']
    /// <summary><paramref name="AChild"/>(직계 또는 후손)가 보이도록 자신의 상태를 바꾼다.</summary>
    /// <param name="AChild">드러낼 자식.</param>
    procedure RevealChild(AChild: TControl);
  end;

  /// <summary>
  ///   리사이즈 가능한 가장자리
  /// </summary>
  TResizeEdge = (
    reLeft,
    reTop,
    reRight,
    reBottom
  );

  /// <summary>
  ///   리사이즈 가능한 가장자리 집합
  /// </summary>
  TResizeEdges = set of TResizeEdge;

  /// <summary>보더 모양.</summary>
  TBorderShape = (
    bscRectangle,
    bscRounded
  );

  { TBorderEdge, TBorderEdges: Vcl.WinControls (the bevel edges of a ported control are the same type) }

  /// <summary>
  ///   보더 렌더 스타일(모드). Shape(사각/라운드)·Width·Color·CornerRadius 와 직교 조합된다.
  ///   예: Style=blsDashed + Shape=bscRounded → 라운드 파선. blsUnderline/blsAccentBar 는 Shape 무시.
  /// </summary>
  TBorderLineStyle = (
    blsNone,         // 테두리 없음
    blsSolid,        // 실선(기본)
    blsDashed,       // 파선
    blsDotted,       // 점선
    blsDouble,       // 이중선
    blsGroove,       // 홈(음각 3D — light/dark 엣지 쌍)
    blsInset,        // 안쪽 음각
    blsUnderline,    // 하단 밑줄만
    blsFocusAccent,  // 포커스/활성 상태에서 강조색·굵게, 그 외 일반 실선
    blsShadow,       // 드롭 섀도 + 테두리
    blsAccentBar     // 좌측 세로 강조 막대(카드식)
  );

  /// <summary>TBorderLineStyle ↔ 문자열 변환 헬퍼.</summary>
  TBorderStyleHelper = record helper for TBorderLineStyle
    /// <summary>enum 값을 소문자 식별자 문자열로 변환합니다(예: blsDashed → 'dashed').</summary>
    function ToString: string;
    /// <summary>문자열을 enum 값으로 파싱합니다. 매칭되지 않으면 blsSolid 를 반환합니다.</summary>
    /// <param name="AStr">파싱할 문자열(대소문자 무시).</param>
    class function FromString(const AStr: string): TBorderLineStyle; static;
  end;

  /// <summary>
  ///   컨트롤 보더 서술자(TPersistent 서브프로퍼티). 표시여부·모양·굵기·색·모서리를 지정한다.
  ///   Color=clNone 이면 렌더 시 Theme('border') 폴백 + 스타일시트 캐스케이드가 적용된다.
  ///   TBorderedControl / TBorderedGraphicControl 이 소유하며, 변경 시 OnChange 로 소유 컨트롤을 갱신한다.
  /// </summary>
  TBorder = class(TProperty)
  strict private
    FColor: TColor;
    FCornerRadius: Integer;
    FDefColor: TColor;
    FDefCornerRadius: Integer;
    FDefShape: TBorderShape;
    FDefStyle: TBorderLineStyle;
    FDefVisible: Boolean;
    FDefWidth: Integer;
    FShape: TBorderShape;
    FStyle: TBorderLineStyle;
    FVisible: Boolean;
    FWidth: Integer;

    FOnChange: TNotifyEvent;

    function  IsColorStored: Boolean;
    function  IsCornerRadiusStored: Boolean;
    function  IsShapeStored: Boolean;
    function  IsStyleStored: Boolean;
    function  IsVisibleStored: Boolean;
    function  IsWidthStored: Boolean;
    procedure SetColor(const AValue: TColor);
    procedure SetCornerRadius(const AValue: Integer);
    procedure SetShape(const AValue: TBorderShape);
    procedure SetStyle(const AValue: TBorderLineStyle);
    procedure SetVisible(const AValue: Boolean);
    procedure SetWidth(const AValue: Integer);
  protected
    procedure Changed; override;
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>
    ///   소유 컨트롤 생성자 전용 — 현재값과 소유자별 기본값(FDef*)을 함께 설정해
    ///   dfm stored 판정 기준을 소유자 초기값에 맞춘다(디자이너 설정 소실 방지).
    ///   OnChange 는 발화하지 않으며 Width/LineStyle 은 유지한다.
    /// </summary>
    /// <param name="AVisible">보더 표시 기본값</param>
    /// <param name="AShape">모양 기본값</param>
    /// <param name="AColor">색 기본값</param>
    /// <param name="ACornerRadius">모서리 반지름 기본값(96DPI 논리값)</param>
    procedure InitDefaults(AVisible: Boolean; AShape: TBorderShape; AColor: TColor; ACornerRadius: Integer);

    /// <summary>변경 통지(소유 컨트롤이 Invalidate/Realign).</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    /// <summary>보더 표시 여부(기본값은 소유 컨트롤이 InitDefaults 로 지정).</summary>
    property Visible: Boolean read FVisible write SetVisible stored IsVisibleStored;
    /// <summary>모양(사각/라운드).</summary>
    property Shape: TBorderShape read FShape write SetShape stored IsShapeStored;
    /// <summary>
    ///   보더 렌더 스타일. Shape/Width/Color/CornerRadius 와 직교 조합된다(기본 blsSolid).
    ///   blsSolid 는 기존 실선 렌더와 픽셀 동일하다. 세터는 OnChange 를 발화한다.
    /// </summary>
    property Style: TBorderLineStyle read FStyle write SetStyle stored IsStyleStored;
    /// <summary>굵기(96DPI 논리값, 기본 1).</summary>
    property Width: Integer read FWidth write SetWidth stored IsWidthStored;
    /// <summary>색(clNone 이면 Theme('border') 폴백).</summary>
    property Color: TColor read FColor write SetColor stored IsColorStored;
    /// <summary>모서리 반지름(96DPI 논리값, Shape=Rounded 일 때 사용).</summary>
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius stored IsCornerRadiusStored;
  end;

  /// <summary>
  ///   SC 컨트롤의 <c>PopupMenu</c> 에 걸 수 있는 메뉴. <c>TPopupMenu</c> 가 구현한다.
  /// </summary>
  /// <remarks>
  ///   <c>Vcl.Controls</c> 가 메뉴 유닛을 끌어오지 않도록 이 작은 계약만 둔다.
  /// </remarks>
  IControlContextMenu = interface
    ['{7B2E4C1A-93D5-4F0E-A8C6-2D1B5E9F4A73}']
    /// <summary>컨트롤 <paramref name="AControl"/> 의 메뉴로 화면 좌표 <paramref name="AScreenPt"/> 에 띄운다.</summary>
    /// <returns>False — 메뉴가 스스로 열리지 않는다(<c>AutoPopup</c> 이 꺼져 있다). 아무것도 띄우지 않았다.</returns>
    function  PopupContext(AControl: TControl; const AScreenPt: TPoint): Boolean;
  end;

  /// <summary>칸 하나의 Enter. <see cref="TCustomControl.EnterAction"/> 참조.</summary>
  TEnterAction = (eaForm, eaNext, eaButton);

  /// <summary>
  ///   모든 SC 커스텀 컨트롤의 베이스 클래스
  /// </summary>
  TCustomControl = class(TCustomWinControl, ILanguage, IThemeable, IThemeObserver,
    IUIAAutomationId, IDensityScope)
  strict private
    FEnterAction: TEnterAction;
    FZoomFactor: Single;   { 앱 줌 누적 배율(1.0=없음) — Sc 가 함께 반영한다 }
    { 디자인 중 왼쪽 단추로 누른 내부 요소 — 놓을 때까지 마우스를 받는다. <see cref="DesignItemAt"/> 참조. }
    FDesignDownItem: TPersistent;
    FDesignDownPt: TPoint;
    FDesignDragging: Boolean;
    { 디자인 중 마지막으로 눌러 고른 요소 — 그 위에서 오른쪽 단추를 누르면 요소 메뉴(앞으로·뒤로·삭제·편집기)를 낸다. }
    FDesignLastItem: TPersistent;
    { 끄는 중 놓일 자리 표시 — 그 요소의 사각형에 점선(XOR)을 그렸다 지운다. }
    FDesignDropTarget: TPersistent;
    FDesignDropRect: TRect;
    FDesignMarkShown: Boolean;
    // UIA 루트 프로바이더 호스팅(생성·수명·해제) — TUIAHost 가 전담한다.
    FUIAHost: TUIAHost;
    { 주의: <c>CM_ENABLEDCHANGED</c> 는 <b>부모가 꺼져도</b> 온다 — 그때 이 컨트롤의
      <c>Enabled</c> 는 그대로다. 직전 값을 들고 있어야 <b>실제로 바뀐 때만</b> 보낸다. }
    FUIAEnabledLast: Boolean;
    { UIA 선택 동기화의 직전 키와 "한 번은 봤다" 표시. <see cref="UIASelectionKey"/> 참조. }
    FUIASelLast: NativeInt;
    FUIASelSeen: Boolean;
    procedure LogUIANotify(AKind: TUIANotifyKind; AId: Cardinal; const AOld, ANew: OleVariant);
    procedure SyncUIASelection;
    procedure WMGetObject(var AMessage: TMessage); message WM_GETOBJECT;
    procedure WMNCHitTest(var AMessage: TWMNCHitTest); message WM_NCHITTEST;
    procedure CMEnabledChanged(var AMsg: TMessage); message CM_ENABLEDCHANGED;
    /// <summary>디자인 중 그 점을 이 컨트롤이 받을지 — 내부 요소 위 왼쪽 단추, 또는 누른 뒤 놓기까지.</summary>
    /// <remarks>주의: 오른쪽 단추는 받지 않는다 — IDE 우클릭 메뉴가 사라진다.</remarks>
    procedure CMDesignHitTest(var AMsg: TCMDesignHitTest); message CM_DESIGNHITTEST;
    /// <summary>디자인 중 마우스 — 고르기·더블클릭·끌어 순서 바꾸기. 처리했으면 True(컨트롤 자신의 처리는 건너뛴다).</summary>
    function  DesignMouse(var AMessage: TMessage): Boolean;
    /// <summary>요소 메뉴 — 앞으로·뒤로·삭제(컬렉션 항목)·편집기. 화면 좌표에 띄운다.</summary>
    procedure DesignItemMenu(AItem: TPersistent; const AScreenPt: TPoint);
    /// <summary>놓일 자리 표시를 켜고 끈다(XOR — 같은 사각형에 두 번 그리면 지워진다).</summary>
    procedure DesignDropMark(AShow: Boolean);
  private
    FAfterCreateWndDone: Boolean;
    FAnimateStateChanges: Boolean;
    { 창 없는 자식(TCustomWinControl)이 한 번이라도 들어왔는가 — 그러면 창 렌더타깃을 쓰지 않는다(CMControlListChange). }
    FHasGraphicChild: Boolean;
    FAutomationId: string;
    FBaseFontSize: Integer;
    FD2DCanvas: TD2DCanvas;
    { 받은 DC 가 이 창의 것이 아닌 프레임에서 빌려 쓰는 DC 캔버스와, 그동안 치워 둔 창 캔버스(BeginD2DPaint 참조). }
    FForeignCanvas: TD2DCanvas;
    FParkedCanvas: TD2DCanvas;
    /// <summary>업무상의 이름. 비면 자동 채우기 대상이 아니다 — AgentField 참조.</summary>
    FAgentField: string;
    /// <summary>채우는 쪽에게만 줄 부연. Hint 로 물러서지 않는다 — AgentHint 참조.</summary>
    FAgentHint: string;
    FDensity: TDensity;
    FUseTheme: Boolean;
    FDensityApplied: Boolean;
    FDensityExplicit: Boolean;
    { 생성자가 끝난 직후의 값(AfterConstruction) — 이 값이면 .dfm 에 쓰지 않는다. }
    FDefaultFontSize: Integer;
    FDefaultParentShowHint: Boolean;
    FDefaultShowHint: Boolean;
    FDefaultTabStop: Boolean;
    FMinHeight: Integer;
    FMinWidth: Integer;
    FPartTrans: TPartTransition;   { 부분(항목·탭)별 hover 전환 진행률 }
    FResizeDragEdge: TResizeEdge;
    FResizeDragging: Boolean;
    FResizeDragOriginal: Integer;
    FResizeDragStart: Integer;
    FResizeEdges: TResizeEdges;
    FResolvedDensity: TDensity;
    FStateAnim: TAnimHandle;
    FStateBlend: Single;
    FStyleClass: string;
    FPrevVisualState: TControlStyleState;
    FVisualState: TControlStyleState;

    { ResolvedStyle/ResolvedPartStyle 결과 캐시 — 키 = '상태|부분'.
      TStyleManager.Resolve 는 호출마다 문자열 키를 만들어 딕셔너리를 조회하는데,
      Paint 에서 여러 번 부르면 그 비용이 반복된다. 무효화는 스탬프(테마 세대·앱 시트
      세대·폼 스코프 시트·스코프 세대·StyleClass) 비교로 판정 — CachedResolvedStyle 참조. }
    FStyleCache: TDictionary<string, TResolvedStyle>;
    { Vcl.StyleBridge.AuthoredStyleGeneration of the cached styles: the application's CSS goes over them }
    FStyleCacheCssGen: Integer;
    FStyleCacheThemeGen: Integer;
    FStyleCacheSheetGen: Integer;
    FStyleCacheScopeSheet: TStyleSheet;
    FStyleCacheScopeGen: Integer;
    FStyleCacheStyleClass: string;

    FKeyBindings: TKeyBindings;   { 지연 생성 — 등록이 없으면 만들지 않는다 }
    FOpacity: Byte;                 { 컨트롤 전체 불투명도(255=불투명) }
    FTransparent: Boolean;          { 배경을 부모 색으로 칠한다 — 아래 Transparent 참조 }
    FFontColorChosen: Boolean;      { 앱이 Font.Color 를 정했다 — ChosenTextColor 참조 }
    FGivingFontColor: Boolean;
    FLastFontColor: TColor;
    FColorChosen: Boolean;          { 앱이 Color 를 정했다 — 아래 ChosenColor 참조 }
    FColorGiven: Boolean;           { 라이브러리가 준 색이 있다(GiveColor) — 읽으면 그 값이다 }
    FGivingColor: Boolean;          { GiveColor 안이다 — 라이브러리가 주는 색은 정한 것이 아니다 }
    FUpdateCount: Integer;          { >0 이면 갱신 잠금 — Invalidate 를 보류한다 }
    FUpdatePending: Boolean;        { 잠금 중 Invalidate 요청이 있었는지 }
    FInPaintWindow: Boolean;        { PaintWindow 안이다 — OnAfterPaint 를 이 프레임에 걸어도 된다 }
    FAfterPaintDone: Boolean;       { 이번 PaintWindow 에서 OnAfterPaint 가 같은 프레임에 돌았다 }

    FOnBeforePaint: TPaintEvent;
    FOnAfterPaint: TPaintEvent;

    function  CachedResolvedStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;
    function  EnsureStyleCacheFresh(out AScopeSheet: TStyleSheet; out AScopeGen: Integer): Boolean;
    function  GetHotPart: Integer;
    function  GetKeyBindings: TKeyBindings;
    procedure SetDensity(const AValue: TDensity);
    procedure SetUseTheme(const AValue: Boolean);
    procedure SetOpacity(AValue: Byte);
    procedure SetTransparent(const AValue: Boolean);

    function  HitTestEdge(AX, AY: Integer): TResizeEdge;
    function  IsOnEdge(AX, AY: Integer): Boolean;
    procedure CancelResizeDrag;
    procedure SetStyleClass(const AValue: string);
    procedure WMSetCursor(var AMsg: TWMSetCursor); message WM_SETCURSOR;
    /// <summary>마우스 휠을 <b>이 컨트롤이 직접</b> 받습니다.</summary>
    /// <remarks>
    ///   주의: <b>VCL 의 <c>TWinControl</c> 에는 <c>WM_MOUSEWHEEL</c> 핸들러가 없다.</b> 휠은
    ///   <c>TCustomWinForm.MouseWheelHandler</c> 가 받아 <b><c>ActiveControl</c> 에게만</b>
    ///   넘기는 구조라, <b>포커스가 없는 컨트롤은 커서를 올려도 한 칸도 안 움직인다</b> —
    ///   창(HWND)으로 메시지가 곧장 와도 <b>처리하는 곳이 없어 그냥 흘러간다</b> —
    ///   스크롤바는 멀쩡히 보이는데 휠만 죽는다.
    ///   주의: <b>남이 배달해 주기를 기다리지 않는다.</b> 폼이나 <c>Application</c> 훅으로
    ///     돌리는 길도 있지만, 그러면 <b>그 폼을 쓸 때만</b> 낫고 표준 <c>TWinForm</c> 에
    ///     얹는 순간 다시 죽는다. 휠은 이 컨트롤이 받을 입력이므로 <b>여기서 받는다</b>.
    ///   주의: <b>조상에 두는 이유</b>: 스크롤하는 SC 컨트롤은 <c>TScrollControl</c> 파생만이
    ///     아니다 — 그리드·텍스트 뷰어·로그 뷰어·차트·지도는 제 스크롤(줌)을 스스로
    ///     다룬다. 조상에 한 번 두면
    ///     <c>DoMouseWheel</c> 을 구현한 컨트롤이 <b>전부</b> 살아난다.
    ///   주의: <b>안 쓰는 컨트롤에는 영향이 없다</b> — <c>DoMouseWheel</c> 기본이 <c>False</c> 라
    ///     그대로 <c>inherited</c> 로 흘러간다.
    ///   주의: <b>값이 바뀌는 컨트롤</b>(스핀·스테퍼·콤보)은 <c>DoMouseWheel</c> 안에서
    ///     <c>Focused</c> 를 보고 스스로 막는다 — 커서만 얹었는데 숫자가 바뀌면 사고다.
    /// </remarks>
    procedure WMMouseWheel(var AMessage: TWMMouseWheel); message WM_MOUSEWHEEL;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMCaptureChanged(var AMsg: TMessage); message WM_CAPTURECHANGED;
    procedure CMCancelMode(var AMsg: TCMCancelMode); message CM_CANCELMODE;
    procedure WMEraseBkgnd(var AMsg: TWMEraseBkgnd); message WM_ERASEBKGND;
  protected
    /// <summary>디자인 중 마우스를 먼저 본다 — <see cref="DesignItemAt"/> 참조.</summary>
    procedure WndProc(var AMessage: TMessage); override;
    /// <summary>우클릭·Shift+F10·앱 키 — <c>OnContextPopup</c> 이 처리하지 않았으면 <c>PopupMenu</c> 를 띄운다.</summary>
    procedure DoContextPopup(AMousePos: TPoint; var AHandled: Boolean); override;
    /// <summary>
    ///   글꼴이 생성자가 세운 SC 화면 글꼴과 다를 때만 <c>.dfm</c> 에 쓴다. 크기는 생성자 사슬이
    ///   끝났을 때의 크기(<see cref="AfterConstruction"/>)와 비교한다.
    /// </summary>
    /// <remarks>
    ///   주의: 크기를 9pt 로 못박아 두면 생성자가 다른 크기를 세우는 컨트롤(에디트 10pt·배지 8pt)은
    ///   손대지 않아도 저장할 때마다 글꼴을 쓴다 — 그리고 그 글꼴은 언어의 화면 글꼴 이름까지
    ///   박아 넣어 다른 언어에서도 그 글꼴로 뜬다.
    ///   주의: <see cref="BaseFontSize"/> 와 비교하지 않는다 — 그 값은 배율 변경(<c>ChangeScale</c>)이
    ///   지금 크기로 다시 씨앗해, 바꾼 글꼴을 다시 읽은 뒤에 「기본」으로 오인해 버린다.
    /// </remarks>
    function IsSCFontStored: Boolean;
    /// <summary><c>TabStop</c> 이 생성자가 세운 값과 다를 때만 쓴다.</summary>
    function IsSCTabStopStored: Boolean;
    /// <summary><c>ShowHint</c> 를 쓸지 — 부모를 따르지 않고, 생성자 값과 다를 때.</summary>
    function IsSCShowHintStored: Boolean;
    /// <summary><c>ParentShowHint</c> 가 생성자가 세운 값과 다를 때만 쓴다.</summary>
    function IsSCParentShowHintStored: Boolean;
    /// <summary>
    ///   마지막 밀도 해석에서 밀도가 <b>지정된 것</b>이었는지(자기·조상의 <c>Density</c>). False 면
    ///   전역 기본값을 쓴 것이다.
    /// </summary>
    /// <remarks>
    ///   주의: 디자이너에 놓을 때 전역 기본값이 바꾼 글꼴은 <c>.dfm</c> 으로 다시 읽을 때 재현되지 않는다
    ///   — 스트리밍된 컨트롤에는 전역 기본값을 적용하지 않기 때문이다(<see cref="UpdateDensity"/>).
    ///   그래서 글꼴을 바꾸는 <c>ApplyDensity</c> 는 디자인 중 이 값이 False 면 글꼴을 생성자 값으로 둔다.
    /// </remarks>
    property DensityExplicit: Boolean read FDensityExplicit;
    /// <summary>
    ///   디자인 중 그 점에 있는 내부 요소(열·탭·단추·패널 …). 없으면 <c>nil</c> — 그 자리는 디자이너가 다룬다.
    /// </summary>
    /// <param name="AX">클라이언트 x.</param>
    /// <param name="AY">클라이언트 y.</param>
    /// <remarks>
    ///   돌려주면 그 자리를 왼쪽 단추로 누를 때 요소가 Object Inspector 에 올라가고(<see cref="DesignHooks"/>),
    ///   끌어 같은 컬렉션의 다른 요소 위에 놓으면 순서가 바뀌고(<see cref="DesignMoveItem"/>), 더블클릭은
    ///   컴포넌트 편집기를 연다.
    /// </remarks>
    function  DesignItemAt(AX, AY: Integer): TPersistent; virtual;
    /// <summary>
    ///   디자인 중 내부 요소 위의 마우스를 컨트롤이 스스로 처리하는가(기본 False).
    /// </summary>
    /// <remarks>
    ///   False 면 컨트롤의 실행용 마우스 처리(클릭 이벤트·메뉴 열기 …)를 건너뛰고 기반이 고르기·끌기를 맡는다.
    ///   주의: 디자인 중 이벤트가 불리면 IDE 가 죽을 수 있다 — 스스로 처리하는 컨트롤(그리드 열 끌기)만 True.
    /// </remarks>
    function  DesignOwnsMouse: Boolean; virtual;
    /// <summary>디자인 중 내부 요소를 눌렀다(고른 뒤) — 탭이면 그 페이지로 넘기는 따위.</summary>
    /// <param name="AItem">누른 요소.</param>
    procedure DesignItemClick(AItem: TPersistent); virtual;
    /// <summary>디자인 중 요소를 끌어 다른 요소 위에 놓았다 — 기본은 같은 컬렉션이면 그 자리로 옮긴다.</summary>
    /// <param name="AItem">끈 요소.</param>
    /// <param name="ATarget">놓은 자리의 요소(없으면 nil).</param>
    procedure DesignMoveItem(AItem, ATarget: TPersistent); virtual;
    /// <summary>디자인 중 요소를 끌어 그 점에 놓았다 — 기본은 그 점의 요소와 순서를 바꾼다(<see cref="DesignMoveItem"/>).</summary>
    /// <param name="AItem">끈 요소.</param>
    /// <param name="AX">놓은 클라이언트 x.</param>
    /// <param name="AY">놓은 클라이언트 y.</param>
    /// <remarks>칸에 놓는 배치(그리드 패널)처럼 빈 자리에도 놓을 수 있는 컨트롤이 재정의한다.</remarks>
    procedure DesignDropItem(AItem: TPersistent; AX, AY: Integer); virtual;
    /// <summary>
    ///   요소의 사각형(클라이언트 좌표) — 끄는 중 놓일 자리를 보인다. 기본은 <see cref="DesignItemAt"/> 으로 훑어 구한다
    ///   (느리지 않다 — 대상이 바뀔 때만 부른다). 사각형을 바로 아는 컨트롤은 재정의한다.
    /// </summary>
    function  DesignItemRect(AItem: TPersistent): TRect; virtual;
    /// <summary>토큰(96DPI px)을 실제 픽셀로 바꿀 때 넘기는 <b>유효 PPI</b> — DPI × 앱 줌.</summary>
    /// <remarks>
    ///   주의: <c>ControlHeightFor</c>·<c>TypeScaleSize</c> 같은 토큰 함수에 <c>CurrentPPI</c> 를
    ///   그대로 넘기면 <b>앱 줌을 놓친다</b>. 더 나쁜 것은 그것이 <c>ApplyDensity</c> 에서
    ///   불린다는 점이다 — 줌으로 커진 글꼴·높이를 <b>토큰 값으로 되돌려 놓는다.</b>
    ///   실측: 갤러리 데모에서 라벨은 커지고 에디트만 원래 크기로 남았는데,
    ///   프레임을 붙인 뒤 밀도를 다시 전파하면서 에디트가 자기 글꼴을 되돌린 것이었다.
    ///   <para>주의: 글꼴 <b>pt</b> 에는 이것을 쓰지 않는다 — pt→px 는 캔버스가 <c>PPI</c> 로
    ///   하므로 여기서 DPI 를 또 곱하면 두 배가 된다. pt 에는 <c>ZoomFactor</c> 만 곱한다.</para>
    /// </remarks>
    function  ControlPPI: Integer;
    /// <summary>앱 줌(<c>ZoomPercent</c>) 누적 배율. 1.0 = 줌 없음.</summary>
    /// <remarks>
    ///   주의: <b>앱 줌은 <c>CurrentPPI</c> 를 바꾸지 않는다.</b> VCL 의
    ///   <c>TControl.ChangeScale</c> 은 <c>if isDpiChange then FCurrentPPI := M</c> 이라,
    ///   <c>ScaleBy</c> 로 오는 줌에서는 크기·글꼴만 커지고 <c>CurrentPPI</c> 는 그대로다.
    ///   그래서 <c>Sc()</c> 만 쓰는 컨트롤은 <b>줌을 통째로 놓친다</b> — 글자만 커지고
    ///   행 높이·여백은 100% 로 남아 잘린다(갤러리 데모에서 라벨만 커졌다).
    ///   <para>여기에 줌을 누적해 <c>Sc()</c> 가 <b>DPI 와 줌을 함께</b> 반영하게 한다.
    ///   그러면 이미 <c>Sc()</c> 를 쓰는 컨트롤은 손대지 않아도 줌을 따라간다.</para>
    /// </remarks>
    property ZoomFactor: Single read FZoomFactor;
    /// <summary>글꼴이나 배율이 바뀌어 <b>글자에서 계산한 배치</b>가 무효가 됐음을 알린다.</summary>
    /// <remarks>
    ///   주의: <b>글자 폭으로 크기를 정해 두는 컨트롤은 이것을 재정의해야 한다.</b>
    ///   메뉴바·툴바처럼 항목 폭을 한 번 재서 캐시하는 컨트롤은, 나중에 글꼴이 커지면
    ///   <b>캐시된 폭 그대로 남아</b> 글자가 말줄임(…)으로 잘린다(「도움말(H)」→「도움말(…」).
    ///   짧은 캡션은 여백에 흡수돼 멀쩡해 보이므로
    ///   <b>긴 항목에서만</b> 드러나고, 그래서 원인을 배치가 아닌 곳에서 찾게 된다.
    ///   <para>기본 구현은 다시 그리기만 한다. 배치를 캐시하는 컨트롤은 무효화까지 한다.</para>
    /// </remarks>
    procedure MetricsChanged; virtual;
    procedure FontApplied; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>캔버스를 이 컨트롤의 배율·글꼴로 맞춘다(재기·그리기 공통).</summary>
    /// <remarks>
    ///   주의: <b>재는 경로와 그리는 경로가 같은 준비를 거쳐야 한다.</b> 그리기만 배율을
    ///   넣고 재기는 빠뜨리면 <b>잰 폭보다 그린 글자가 넓어져</b> 항목이 말줄임(…)으로
    ///   잘린다(「파일」→「파…」). 96DPI 에서는
    ///   양쪽이 우연히 같아 드러나지 않는다.
    ///   <para>그래서 준비를 이 한 곳에 두고 <c>BeginD2DPaint</c>·<c>InitD2D</c>·
    ///   <c>MeasureTextWidth</c> 가 모두 이것을 부른다 — 한쪽만 고치는 일이 생기지 않게.</para>
    /// </remarks>
    procedure PrepareCanvasFont;
    /// <summary>스타일시트(<c>font-family</c>·<c>font-size</c>·<c>font-weight</c>·<c>font-style</c>, <c>:root</c> 의 글꼴)를 이
    ///   컨트롤의 모든 글자에 덮어쓸지 정한다. 기본은 예다.</summary>
    /// <remarks>
    ///   주의: 덮어쓰기는 캔버스의 <b>모든</b> <c>SetFont</c> 에 걸린다. 차트·게이지처럼 제목·눈금·라벨의 크기와 글꼴을
    ///   글자마다 따로 정하는 컨트롤이 켜 두면 전부 같은 크기·같은 글꼴로 납작해진다 — 그런 컨트롤은 아니오를 돌려준다.
    /// </remarks>
    function  UsesStyleFont: Boolean; virtual;
    /// <summary>컨트롤 글꼴과 크기가 다른 글자(<c>Font.Size - 1</c> 의 보조 글자 등)가 스타일 글꼴 크기를 받을 때 그 차이를 지킬지 정한다. 기본은 아니오 —
    ///   모든 글자가 스타일의 크기가 된다.</summary>
    /// <summary>이 컨트롤이 그리는 글자가 데이터인가 — 참이면 <c>&amp;</c> 를 가속키로 보지 않는다. 기본은 거짓이다.</summary>
    function  DrawsLiteralText: Boolean; virtual;
    function  KeepsFontOffsets: Boolean; virtual;
    /// <summary>96DPI 기준 논리값을 이 컨트롤의 현재 배율로 올린다.</summary>
    /// <remarks>
    ///   주의: <b>그리기·배치·히트테스트가 모두 이것을 거쳐야 한다.</b> 한 곳만 스케일하면
    ///   눈에 보이는 자리와 클릭이 먹는 자리가 어긋나는데, 개발은 96DPI 에서 하므로
    ///   <b>드러나지 않는다</b> — 고배율에서만 나는 결함이다.
    ///   크기 상수는 96DPI 기준으로 두고 이름에 <c>_96</c> 을 붙여 "쓸 때 올린다"를
    ///   못박은 뒤, 쓰는 자리에서 이 함수를 통과시킨다.
    ///   주의: <b>글꼴 크기(pt)에는 쓰지 않는다</b> — VCL 이 폰트를 따로 스케일하므로
    ///   여기서 또 곱하면 두 번 커진다.
    /// </remarks>
    /// <param name="AValue">96DPI 기준 값.</param>
    /// <returns>현재 DPI 의 픽셀 값.</returns>
    function  Sc(AValue: Integer): Integer; overload;
    /// <summary>96DPI 기준 논리값을 현재 배율로 올린다(실수 — 선 두께·반경용).</summary>
    /// <param name="AValue">96DPI 기준 값.</param>
    /// <returns>현재 DPI 의 픽셀 값.</returns>
    function  Sc(AValue: Single): Single; overload;
    /// <summary>포커스를 얻으면 다시 그린다.</summary>
    /// <remarks>
    ///   주의: 거의 모든 SC 컨트롤이 포커스 상태를 <b>그림으로</b> 표현한다(테두리·강조링).
    ///   VCL 은 포커스가 오갈 때 다시 그려 주지 않으므로 각 컨트롤이 알아서 해야 했고,
    ///   빠뜨리면 <b>다음에 무엇이든 다시 그려질 때까지</b> 옛 모습이 남는다 — 마우스를
    ///   움직이거나 값이 바뀔 때 뒤늦게 바뀌는 것처럼 보인다. 정책을 여기 한 곳에 둔다.
    /// </remarks>
    procedure DoEnter; override;
    /// <summary>포커스를 잃으면 다시 그린다. <see cref="DoEnter"/> 참조.</summary>
    procedure DoExit; override;

    /// <summary>
    ///   보조기술에 <b>속성이 바뀌었음</b>을 알립니다(값·토글 상태 등).
    /// </summary>
    /// <param name="APropertyId"><c>UIA_*PropertyId</c>(<c>Vcl.UIAutomation</c>).</param>
    /// <param name="AOld">이전 값.</param>
    /// <param name="ANew">새 값.</param>
    /// <remarks>
    ///   주의: <b>포커스 이동은 이미 자동이다</b>(<see cref="DoEnter"/>) — 이 메서드는 <b>포커스가
    ///   그대로인 채 값만 바뀌는</b> 자리를 위한 것이다. 체크박스를 스페이스로 켜거나
    ///   슬라이더를 화살표로 옮기면 포커스는 움직이지 않으므로, 이것을 부르지 않으면
    ///   스크린리더가 <b>아무 일도 없었다고 여긴다</b>.
    ///   <para>듣는 쪽이 없거나 프로바이더가 아직 없으면 안에서 곧바로 빠진다(비용 없음).
    ///   같은 값이면 보내지 않는다.</para>
    /// </remarks>
    procedure NotifyUIAProperty(APropertyId: Cardinal; const AOld, ANew: OleVariant);
    /// <summary>보조기술에 UIA 자동화 <b>이벤트</b>를 올린다(속성 변경이 아닌 사건).</summary>
    /// <param name="AEventId">UIA_*EventId. 선택 변경이면 <c>UIA_SelectionItem_ElementSelectedEventId</c>.</param>
    /// <remarks>
    ///   주의: 선택 변경은 <b>속성이 아니라 이벤트</b>다 — <see cref="NotifyUIAProperty"/> 로는
    ///   보낼 수 없다. 목록·트리·탭에서 고른 것이 바뀌었는데 이것을 올리지 않으면
    ///   스크린리더는 <b>여전히 이전 항목을 읽는다</b>.
    ///   <para>주의: 규격대로라면 선택된 <b>항목 fragment</b> 에서 올리는 것이 정확하지만,
    ///   여기서는 컨트롤(루트)에서 올린다. 항목마다 fragment 를 만들어 들고 있어야 하는
    ///   비용이 크고, 스크린리더는 이 이벤트를 받으면 선택을 <b>다시 물어보기</b> 때문에
    ///   실용상 충분하다.</para>
    ///   <para>듣는 쪽이 없거나 프로바이더가 아직 없으면 안에서 곧바로 빠진다(비용 없음).</para>
    /// </remarks>
    procedure NotifyUIAEvent(AEventId: Integer);
    /// <summary>현재 선택을 대표하는 값. 기본은 <c>Low(NativeInt)</c> — 선택 동기화를 하지 않는다.</summary>
    /// <returns>선택 인덱스·키·객체 포인터 등 <b>바뀌면 달라지는</b> 값. 선택이 없으면 -1 등 아무 값이나 좋다.</returns>
    /// <remarks>
    ///   주의: 선택 상태를 담은 필드에 대입하는 자리는 컨트롤마다 <b>열 곳 넘게 흩어져 있다</b>
    ///   (<c>TListBox</c> 11곳·<c>TCustomTreeView</c> 12곳). 자리마다 통지를 얹으면
    ///   반드시 빠뜨리므로, 대신 이 함수 하나만 재정의한다 — 베이스가
    ///   <see cref="Invalidate"/> 마다 값을 견주어 <b>달라졌을 때만</b> 이벤트를 올린다.
    ///   <para>주의: 선택이 바뀌면 반드시 다시 그린다는 전제에 기댄다. 다시 그리지 않는
    ///   경로가 있다면 화면도 안 바뀌므로 그 자체가 결함이고, 다음 <c>Invalidate</c> 에
    ///   잡히므로 놓치지는 않는다(늦을 뿐이다).</para>
    ///   <para>주의: <c>Clear</c>·<c>SetVirtualCount</c> 처럼 선택이 실제로는 안 바뀌는
    ///   자리에서 불려도 값이 같으면 아무것도 보내지 않는다.</para>
    /// </remarks>
    function  UIASelectionKey: NativeInt; virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>기본 렌더가 끝난 뒤 <see cref="OnAfterPaint"/> 를 발화하기 위해 가로챈다.</summary>
    procedure PaintWindow(DC: HDC); override;
    /// <summary>
    ///   이 컨트롤이 직접 받고 싶은 DLGC_* 플래그(기본 0=표준 동작).
    ///   화살표/Enter/문자 키를 폼의 포커스 네비게이션에 빼앗기지 않으려는
    ///   키보드 컨트롤(메뉴바/리스트 등)이 override 하여 DLGC_WANTARROWS 등을 반환한다.
    /// </summary>
    function WantKeyDlgCode: Word; virtual;
  public
    /// <summary>누르는 단추(<c>DLGC_BUTTON</c>)에는 Enter 로 가지 않는다. Tab 으로는 간다.</summary>
    function TakesEntry: Boolean; override;
    /// <summary>
    ///   이 칸에서만 Enter 를 달리 쓴다. <c>eaForm</c>(기본)은 폼의 <c>KeyEntry</c> 를 따르고, <c>eaNext</c> 는 꺼진
    ///   폼에서도 다음 칸으로 가며, <c>eaButton</c> 은 켜진 폼에서도 기본 단추를 누른다(코드 하나를 치고 바로 조회하는 칸).
    /// </summary>
    property EnterAction: TEnterAction read FEnterAction write FEnterAction default eaForm;
  protected
    /// <summary>
    ///   언어 변경 시 호출됩니다. 서브클래스에서 텍스트를 갱신하세요.
    /// </summary>
    procedure ApplyLanguage; virtual;
    /// <summary>
    ///   D2D 페인트를 시작합니다. csDestroying 체크 + InitD2D + BeginDraw를 통합 처리.
    ///   실패 시 GDI로 배경을 채우고 False를 반환합니다.
    /// </summary>
    function  BeginD2DPaint: Boolean;
    /// <summary>
    ///   그릴 내용 — <b>프레임은 베이스가 열고 닫는다</b>. 새 컨트롤은 <c>Paint</c> 대신 이것을 재정의한다.
    /// </summary>
    /// <param name="ACanvas">이미 열린 D2D 캔버스(<see cref="D2D"/> 와 같다).</param>
    /// <remarks>
    ///   주의: <b>이유</b>: <c>Paint</c> 를 직접 재정의하면 <c>BeginD2DPaint</c> 와 <c>D2D.EndDraw</c> 를 손으로
    ///   짝지어야 하고, <c>EndDraw</c> 를 빠뜨리면 <b>컴파일도 오류도 로그도 없이 화면만 빈다</b>.
    ///   이것을 재정의하면 베이스의 <see cref="Paint"/> 가 열기 → 이것 → <c>finally EndDraw</c> 를 한다.
    ///   <para>주의: <c>Exit</c> 로 일찍 나가도 된다 — 닫기는 베이스의 <c>finally</c> 가 한다.</para>
    ///   <para>주의: <c>TGraphicControl.DoPaint</c> 와 이름을 달리한 까닭: 그쪽은 <b>스스로</b> 열고 닫는
    ///   약속이다. 같은 이름에 다른 약속을 얹으면 옮겨 적을 때 틀린다.</para>
    /// </remarks>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); virtual;
    /// <summary>Canvas 로 그린 것에도 Opacity 를 준다.</summary>
    function CanvasOpacity: Single; override;
    /// <summary>cursor 가 스타일시트에 있고 Cursor 속성을 정하지 않았으면 그 모양(pointer, text, ...).</summary>
    function CursorAt(X, Y: Single): TCursor; override;
    /// <summary>마우스 캡처를 잃었다 — 끌고 있던 것(항목·손잡이·경계)을 내린다.</summary>
    /// <remarks>
    ///   주의: 끌기 상태를 「버튼을 뗄 때」에만 풀면, 끄는 도중 Alt+Tab 하거나 처리기가 모달 창을 띄웠을 때 버튼 떼기가
    ///   오지 않아 상태가 남는다 — 돌아오면 버튼 없이 마우스만 움직여도 끌기가 이어지고, 다음 클릭이 엉뚱한 놓기가 된다.
    ///   끌기 상태를 드는 컨트롤은 이것을 재정의해 그 상태를 전부 내린다.
    /// </remarks>
    procedure CancelPointerTracking; virtual;
    /// <summary>
    ///   <see cref="DoPaintD2D"/> 를 재정의한 컨트롤이면 프레임을 열어 그것을 부르고 반드시 닫는다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>재정의하지 않은 컨트롤에서는 아무것도 하지 않는다</b>(VCL 의 <c>Paint</c> 로 넘긴다).
    ///   <c>Paint</c> 를 직접 재정의한 기존 컨트롤 중에는 맨 앞에서 <c>inherited</c> 를 부르는 것이 있을 수
    ///   있는데, 그때 여기서 빈 프레임을 열고 닫으면 <b>빈 화면이 한 번 비쳐</b> 깜빡인다.
    /// </remarks>
    procedure Paint; override;

    /// <summary>
    ///   <see cref="D2D"/> 가 가리킬 캔버스를 <b>잠시</b> 바꿉니다. 이전 캔버스를 돌려주므로
    ///   호출자가 <c>try..finally</c> 로 반드시 되돌려야 합니다.
    /// </summary>
    /// <param name="ACanvas">새로 쓸 캔버스. <c>nil</c> 이면 원래대로 되돌립니다.</param>
    /// <returns>바꾸기 전 캔버스(되돌릴 때 그대로 넘긴다).</returns>
    /// <remarks>
    ///   주의: 인쇄용이다 — 화면에 그리는 <c>PaintXxx</c> 코드를 <b>한 줄도 고치지 않고</b>
    ///   종이(오프스크린 D2D 캔버스)에 그대로 흘려보내기 위한 것이다. 이것이 없으면
    ///   같은 그림을 그리는 코드를 인쇄용으로 한 벌 더 써야 하고, 두 벌은 반드시 어긋난다.
    ///
    ///   <para>주의: <b>화면 페인트 중에는 쓰지 않는다.</b> 이 클래스는 캔버스를 소유하므로
    ///   바꿔 둔 채 <c>Invalidate</c> 가 돌면 엉뚱한 표면에 그린다. 반드시 페인트 밖에서
    ///   쓰고 <c>finally</c> 에서 즉시 되돌린다.</para>
    /// </remarks>
    function SubstituteCanvas(ACanvas: TD2DCanvas): TD2DCanvas;
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    /// <summary>창을 없앱니다 — 창 렌더타깃 캔버스는 옛 창에 묶여 있으므로 함께 버립니다.</summary>
    procedure DestroyWnd; override;
    /// <summary>
    ///   윈도우 핸들 생성 직후 호출됩니다. 서브클래스에서 TWinControl 자식을
    ///   생성해야 할 때 이 메서드를 오버라이드하면 'has no parent window'를 방지합니다.
    /// </summary>
    procedure DoAfterCreateWnd; virtual;
    /// <summary>
    ///   D2D 캔버스를 초기화합니다. 서브클래스에서 D2D를 사용하려면 호출합니다.
    /// </summary>
    procedure InitD2D;
    /// <summary>이 컨트롤을 창 렌더타깃(HWND)으로 그릴지.</summary>
    /// <remarks>
    ///   전역 <see cref="UseHwndRenderTarget"/> 이 켜져 있어도 창 없는 자식(라벨 등)을 품은
    ///   컨테이너는 DC 렌더타깃에 남는다 — 그래픽 자식은 부모 DC 에 따로 그려져, 부모가 창에 직접
    ///   그리면 호버마다 깜빡인다(DC 쪽은 VCL 더블 버퍼로 막는다).
    /// </remarks>
    function  WantsHwndCanvas: Boolean;
    procedure HandleFrameLost;
    procedure RestoreParkedCanvas;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>
    ///   컨트롤 자신이 아니라 내부 "부분"(part) — 예: 그리드 라인, 캡션 스트립 —
    ///   에 대해 StyleClass + 상태로 해석된 스타일을 반환합니다. `TResolvedStyle` 레코드를
    ///   그대로 재사용하며, 부분마다 새 필드를 늘리지 않습니다.
    ///   시트에서 `TypeName::APart` 셀렉터(예: 'TGrid::line')로 지정합니다.
    /// </summary>
    /// <param name="APart">부분 이름(예: 'line'·'header'·'bar'). CSS `::part` 표기의 part 이름에 해당.</param>
    /// <param name="AState">조회할 컨트롤 상태(Normal/Hover/Focus/Pressed/Disabled).</param>
    /// <returns>캐스케이드 병합된 TResolvedStyle. 매칭 규칙이 없으면 미설정 센티넬로 채워진 스타일을 반환합니다.</returns>
    function  ResolvedPartStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;

    /// <summary>
    ///   시각 상태가 바뀌었음을 알립니다 — 색이 <b>서서히</b> 넘어가도록 전환을 시작합니다.
    /// </summary>
    /// <param name="ANewState">새 상태(Hover/Pressed/Normal 등).</param>
    /// <remarks>
    ///   <para>마우스가 들어오고 나갈 때, 눌리고 놓일 때 이 메서드를 부르면 됩니다. 같은 상태로
    ///   다시 부르면 아무 일도 하지 않습니다.</para>
    ///
    ///   <para>주의: <b>그리기는 파생 클래스 몫이다</b> — 이 메서드는 진행률만 굴린다.
    ///   <c>Paint</c> 에서 <see cref="BlendedPartStyle"/> 를 쓰면 전환이 화면에 나타난다.</para>
    ///
    ///   <para>주의: 디자인타임과 <see cref="AnimateStateChanges"/>=False 에서는 전환 없이
    ///   즉시 새 상태로 간다.</para>
    /// </remarks>
    procedure ChangeVisualState(ANewState: TControlStyleState);

    /// <summary>
    ///   전환을 반영한 파트 스타일을 돌려줍니다(색만 섞습니다).
    /// </summary>
    /// <param name="APart">부분 이름. <see cref="ResolvedPartStyle"/> 와 같습니다.</param>
    /// <returns>
    ///   전환 중이면 이전 상태와 현재 상태의 색을 섞은 스타일, 아니면 현재 상태 그대로.
    /// </returns>
    /// <remarks>
    ///   주의: <b>미설정(clNone)은 섞지 않는다</b> — clNone 은 색이 아니라 "지정하지 않음"이라,
    ///   섞으면 검정으로 흘러간다. 한쪽이라도 미설정이면 현재 값을 그대로 쓴다.
    /// </remarks>
    function  BlendedPartStyle(const APart: string): TResolvedStyle;

    /// <summary>
    ///   전환을 반영한 본체 스타일을 돌려줍니다(색만 섞습니다).
    /// </summary>
    /// <param name="AState">지금 그리려는 상태. 보통 Paint 가 산정한 값을 그대로 넘깁니다.</param>
    /// <returns>
    ///   전환 중이고 AState 가 전환의 목표 상태이면 이전 상태 색과 섞은 스타일, 아니면
    ///   <see cref="ResolvedStyle"/> 그대로.
    /// </returns>
    /// <remarks>
    ///   주의: <b>AState 가 목표 상태일 때만 섞는다</b> — 포커스처럼 hover 와 다른 축의 상태를
    ///   그리는 중이라면, 이전 hover 색과 섞어 봐야 엉뚱한 색이 나온다. 그래서 Paint 가
    ///   고른 상태를 그대로 넘기면 알아서 판단한다.
    /// </remarks>
    function  BlendedStyle(AState: TControlStyleState): TResolvedStyle;

    /// <summary>전환을 반영해 두 색을 섞습니다(직접 색을 다루는 Paint 용).</summary>
    /// <param name="AFrom">이전 상태의 색.</param>
    /// <param name="ATo">현재 상태의 색.</param>
    function  BlendStateColor(AFrom, ATo: TColor): TColor;

    /// <summary>지금 목표로 하는 시각 상태.</summary>
    property VisualState: TControlStyleState read FVisualState;
    /// <summary>전환 전 상태. 전환이 끝나면 의미가 없습니다.</summary>
    property PrevVisualState: TControlStyleState read FPrevVisualState;
    /// <summary>전환 진행률(0..1). 1 이면 전환이 끝났습니다.</summary>
    property StateBlend: Single read FStateBlend;

    /// <summary>
    ///   진행 중인 상태·부분 전환을 끊고 <b>끝 상태로 정착</b>시킵니다.
    /// </summary>
    /// <remarks>
    ///   테마나 DPI 가 바뀌면 섞고 있던 이전 값이 더 이상 맞지 않는다 — 옛 테마 색이나
    ///   옛 배율의 치수와 섞이면 잠깐 엉뚱하게 보인다. 그럴 때 새 값으로 바로 보낸다.
    ///   주의: 파생 클래스가 자체 전환(스크롤 위치 등)을 굴린다면 재정의해 함께 끊는다.
    /// </remarks>
    procedure SettleTransitions; virtual;

    /// <summary>컨트롤 전체의 hover 세기(0..1) — 오버레이 알파나 강조색 혼합에 그대로 씁니다.</summary>
    /// <returns>hover 로 들어가는 중이면 차오르는 값, 빠져나오는 중이면 줄어드는 값, 아니면 0.</returns>
    /// <remarks>
    ///   스타일시트로 색을 얻는 경우에는 <see cref="BlendedStyle"/> 가 편하고, 직접 색을
    ///   섞거나 알파를 조절하는 그리기에는 이쪽이 편하다.
    /// </remarks>
    function  HoverAlpha: Single;

    /// <summary>
    ///   이 상태쌍의 전환에 쓸 시간(밀리초)을 돌려줍니다. 0 이하면 전환 없이 즉시 바뀝니다.
    /// </summary>
    /// <param name="AFrom">이전 상태.</param>
    /// <param name="ATo">새 상태.</param>
    /// <remarks>
    ///   <para>기본 구현은 "빠져나오는 길"(<c>ATo = ssNormal</c>)만 구분해
    ///   <see cref="StateFadeOutMs"/> 를 쓰고, 나머지는 <see cref="StateFadeMs"/> 다.</para>
    ///
    ///   <para>컨트롤이 재정의하면 상태쌍마다 다르게 줄 수 있다 — WPF 의
    ///   <c>VisualTransition</c> 이 상태쌍별 시간을 두는 것과 같은 자리다.
    ///   주의: 부분(항목·탭) 전환도 이 함수를 거친다(hover 축으로 매핑해 부른다).</para>
    /// </remarks>
    function  StateTransitionMs(AFrom, ATo: TControlStyleState): Integer; virtual;

    procedure ChangeHotPart(APart: Integer);

    /// <summary>해당 부분의 hover 세기(0..1)를 돌려줍니다 — 오버레이 알파에 그대로 쓰면 됩니다.</summary>
    /// <param name="APart">알고 싶은 부분의 ID.</param>
    /// <returns>
    ///   지금 hot 인 부분이면 차오르는 진행률, 직전 hot 이던 부분이면 빠지는 진행률,
    ///   둘 다 아니면 0.
    /// </returns>
    function  PartHoverAlpha(APart: Integer): Single;

    /// <summary>임의의 진행률로 두 색을 섞습니다(부분별 전환용).</summary>
    /// <param name="AFrom">진행률 0 일 때의 색.</param>
    /// <param name="ATo">진행률 1 일 때의 색.</param>
    /// <param name="AT">진행률(0..1). 보통 <see cref="PartHoverAlpha"/> 결과를 넘깁니다.</param>
    /// <remarks>
    ///   주의: <see cref="BlendStateColor"/> 와 달리 컨트롤 전체 전환 진행률이 아니라 <b>넘겨받은</b>
    ///   진행률을 씁니다. 미설정(clNone) 처리 규칙은 같습니다 — 한쪽이라도 clNone 이면 섞지 않습니다.
    /// </remarks>
    function  BlendPartColor(AFrom, ATo: TColor; AT: Single): TColor;

    /// <summary>
    ///   항목·탭처럼 <b>여러 개가 나열되는 부분</b>의 스타일을, 그 부분의 hover 진행률만큼
    ///   섞어 돌려줍니다.
    /// </summary>
    /// <param name="APart">부분 이름(스타일시트 셀렉터). 예: 'tab', 'item'.</param>
    /// <param name="APartId">부분 ID. 보통 항목·탭 인덱스를 그대로 넘깁니다.</param>
    /// <param name="ASelected">선택된 부분인지. True 면 hover 와 무관하게 선택 스타일을 씁니다.</param>
    /// <remarks>
    ///   선택된 부분은 hover 로 색이 흔들리면 안 되므로 전환에서 빠진다. 나머지는 normal 과
    ///   hover 사이를 <see cref="PartHoverAlpha"/> 만큼 오간다 — 들어오는 쪽은 차오르고
    ///   나가는 쪽은 빠지므로, 목록을 훑을 때 지나온 항목이 뒤따라 식는다.
    /// </remarks>
    function  HotPartStyle(const APart: string; APartId: Integer; ASelected: Boolean): TResolvedStyle;

    /// <summary>지금 hot 인 부분의 ID. 아무 것도 hot 이 아니면 <see cref="NO_PART"/>.</summary>
    property HotPart: Integer read GetHotPart;

    /// <summary>
    ///   ResolvedStyle/ResolvedPartStyle 캐시가 이번 호출에서 무효화됐는지(테마 세대·앱 시트
    ///   세대·폼 스코프 시트/세대·StyleClass 스탬프 중 하나라도 변경) 반환합니다.
    ///   <see cref="TCustomGrid.InitThemeColors"/>·<see cref="TStatusBar.ThemeChanged"/> 처럼
    ///   해석 결과를 스스로 필드(FColors 등)에 캐시해 두는 서브클래스가, Paint 시점마다 그 캐시를
    ///   다시 채울지 판단할 때 씁니다. 새 비교 로직을 만들지 않고 <see cref="CachedResolvedStyle"/>
    ///   과 똑같은 판정을 재사용합니다 — 호출할 때마다 내부 스탬프를 최신으로 갱신하므로 안전합니다.
    /// </summary>
    /// <returns>스탬프가 바뀌어 캐시를 비웠으면 True, 이전과 같으면 False.</returns>
    function  StyleCacheStampChanged: Boolean;
    /// <summary>
    ///   스타일 폰트(이름/크기/Bold/Italic)를 D2D 캔버스에 적용합니다.
    ///   스타일이 폰트를 전혀 지정하지 않으면 아무 동작도 하지 않습니다(기존 폰트 유지).
    /// </summary>
    /// <param name="AStyle">호출부가 ResolvedStyle 로 1회 해석해 넘긴 스타일.</param>
    procedure StyleApplyFont(const AStyle: TResolvedStyle);
    /// <summary>
    ///   스타일 테두리(색/두께/모서리)를 그립니다. 색이 투명이면 그리지 않습니다.
    ///   미설정 색/두께/모서리는 ADef* 폴백으로 기존 Theme 렌더와 동일하게 유지합니다.
    /// </summary>
    /// <param name="ARect">테두리 사각형.</param>
    /// <param name="AStyle">해석된 스타일.</param>
    /// <param name="ADefColor">스타일 미설정 시 사용할 기본 테두리 색.</param>
    /// <param name="ADefWidth">스타일 미설정 시 사용할 기본 두께.</param>
    /// <param name="ADefRadius">스타일 미설정 시 사용할 기본 모서리 반지름.</param>
    procedure StyleDrawBorder(const ARect: TRect; const AStyle: TResolvedStyle; ADefColor: TColor; ADefWidth: Single = 1.0; ADefRadius: Integer = 0; ABorderStyle: TBorderLineStyle = blsSolid);
    /// <summary>
    ///   스타일 배경(색/모서리)으로 박스를 채웁니다. 색이 투명이면 채우지 않습니다.
    ///   미설정 색/모서리는 ADef* 폴백으로 기존 Theme 렌더와 동일하게 유지합니다.
    /// </summary>
    /// <param name="ARect">채울 사각형.</param>
    /// <param name="AStyle">해석된 스타일.</param>
    /// <param name="ADefBg">스타일 미설정 시 사용할 기본 배경색.</param>
    /// <param name="ADefRadius">스타일 미설정 시 사용할 기본 모서리 반지름.</param>
    procedure StyleFillBox(const ARect: TRect; const AStyle: TResolvedStyle; ADefBg: TColor; ADefRadius: Integer = 0);
    /// <summary>
    ///   이 컨트롤이 <b>실제로 칠하는</b> 배경색. 자식이 <see cref="ParentBgColor"/> 로 조회한다.
    /// </summary>
    /// <remarks>
    ///   주의: 기본 구현은 <c>Color</c> 다. 하지만 <c>Color</c> 를 놔둔 채 테마색을 직접 칠하는
    ///   컨테이너가 있다(예: <c>TScrollBox</c> 는 <c>Theme('bg')</c> 를 칠하면서 <c>Color</c> 는
    ///   VCL 기본값 그대로였다). 그런 부모 위에 둥근 컨트롤을 올리면 모서리 삼각형만 엉뚱한
    ///   색으로 메워져 <b>모서리가 각지고 거칠어 보인다</b>. 직접 칠하는 컨테이너는 이걸 override 한다.
    /// </remarks>
    /// <returns>실제 렌더에 쓰는 배경색.</returns>
    function PaintedBgColor: TColor; virtual;
    procedure ColorAssigned(AValue: TColor); override;
    procedure FontColorSetAgain; override;
    function ColorGoesOverStyle: Boolean; override;
    function CountsAsColor(AValue: TColor): Boolean; override;
    function HasColor: Boolean; override;
    function BornWindowColored: Boolean; override;
    procedure SetParentColor(AValue: Boolean); override;
    /// <summary>
    ///   True 면 앱이 정한 <c>Color</c> 가 이 컨트롤의 바탕이 된다 — <see cref="ResolvedStyle"/> 이 테마 색 자리에 넣는다.
    ///   기본은 False(바탕을 따로 해석하는 컨트롤).
    /// </summary>
    function PaintsChosenColor: Boolean; virtual;
    /// <summary>이 값을 넣는 것은 <c>Color</c> 를 정하지 않은 것과 같다. 기본은 <c>clNone</c>·<c>clDefault</c>.</summary>
    function IsDefaultColor(AValue: TColor): Boolean; virtual;
    /// <summary>
    ///   앱이 정한 <c>Color</c>. 시스템 색은 테마의 것으로 바꿔 준다(<c>clWindow</c> 는 내용의 바탕). 정하지 않았으면 False.
    /// </summary>
    /// <remarks>
    ///   입력 칸과 목록처럼 제 바탕을 갖는 컨트롤에 <c>ParentColor := True</c> 를 직접 주면 부모의 색이 그것이다.
    /// </remarks>
    function ChosenColor(out AColor: TColor): Boolean; virtual;
    /// <summary>
    ///   바탕으로 칠할 <see cref="ChosenColor"/>. 정하지 않았거나 <c>UseTheme</c> 이 False 면 False.
    /// </summary>
    /// <remarks>
    ///   색의 차례는 컨트롤 자신의 <c>Style</c> 과 <c>Color</c> > 앱의 CSS > 테마다. <c>Style</c> 과 <c>Color</c> 는 나중에 정한
    ///   것이 이기고, 폼 파일에 둘 다 있으면 <c>Style</c> 이다.
    ///   상태를 알리는 CSS 규칙(<c>:disabled</c>, <c>:focus</c>, <c>:checked</c> 등)은 <c>Color</c> 위에 남는다.
    /// </remarks>
    function ChosenBackground(AState: TControlStyleState; out AColor: TColor; const APart: string = ''): Boolean;
    /// <summary>
    ///   앱이 정한 <c>Font.Color</c> 가 글자색이 되는지. 비활성이거나 <c>ParentFont</c> 면 False. 차례는
    ///   <see cref="ChosenBackground"/> 와 같다.
    /// </summary>
    /// <remarks>
    ///   <para>글꼴의 처음 색(<c>clWindowText</c>)과 그때 테마의 글자색은 정하지 않은 것으로 본다.</para>
    ///   <para>부분(<paramref name="APart"/> — 목록의 항목)을 물으면, 정한 글꼴색이 없을 때 앱의 CSS 가 컨트롤 자신에게 준
    ///   <c>color</c> 도 답한다(CSS 의 상속). 부분에 따로 준 색이 있으면 그것이 먼저다.</para>
    /// </remarks>
    function ChosenTextColor(AState: TControlStyleState; out AColor: TColor; const APart: string = ''): Boolean;
    /// <summary>
    ///   True(기본)면 <see cref="ResolvedStyle"/> 의 글자색 자리에 앱이 정한 <c>Font.Color</c> 를 넣는다.
    /// </summary>
    function PaintsChosenText: Boolean; virtual;
    /// <summary>
    ///   이 컨트롤의 <c>Font.Color</c> 를 앱이 정했는지. <c>Style</c>·CSS 와의 차례는 묻지 않는다.
    /// </summary>
    function HasFontColor: Boolean;
    /// <summary>폼(프레임)의 <c>Font.Color</c> 를 받아 그 색으로 글자를 그리는지. 기본은 예 — 단추는 델파이처럼 제 색이다.</summary>
    function PaintsFormFontColor: Boolean; virtual;
    procedure ParentFontChanged; override;
    /// <summary>앱이 <c>Font</c> 의 이름·크기·모양을 바꿨는지 — 라이브러리가 넣어 둔 그대로면 False. 색은 보지 않는다.</summary>
    function FontIsChosen: Boolean;
    /// <summary>라이브러리가 <c>Color</c> 를 채운다 — 앱이 정한 것으로 치지 않는다.</summary>
    procedure GiveColor(AColor: TColor);
    /// <summary>라이브러리가 <c>Font.Color</c> 를 채운다 — 앱이 정한 것으로 치지 않는다.</summary>
    procedure GiveFontColor(AColor: TColor);
    function ColorForChildren: System.UITypes.TColor; override;
    /// <summary>
    ///   <b>그 자식 자리에</b> 실제로 칠한 배경색. 자식이 <see cref="ParentBgColor"/> 로 조회한다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>한 색으로 답할 수 없는 컨테이너가 있다.</b> 칸마다 바탕이 다른 격자
    ///   (<c>TGridPanel</c>)에서는 자식이 앉은 <b>칸의 색</b>이 그 자식 뒤의 색이다.
    ///   그것을 모르면 둥근 컨트롤의 모서리 삼각형이 <b>패널 바탕색</b>으로 메워져,
    ///   짙은 칸 위에 얹은 단추의 네 귀퉁이만 밝게 뜬다.
    ///   <para>기본 구현은 <see cref="PaintedBgColor"/> 그대로다 — 자리를 가리지 않는
    ///   컨테이너는 재정의할 것이 없다.</para>
    /// </remarks>
    /// <param name="AChild">묻는 자식 컨트롤.</param>
    /// <returns>그 자리의 배경색.</returns>
    function PaintedBgColorFor(AChild: TControl): TColor; virtual;
    /// <summary>
    ///   <b>그 사각형 자리에</b> 이 컨트롤이 실제로 칠한 배경색.
    /// </summary>
    /// <remarks>
    ///   주의: <b>한 색으로 답할 수 없는 컨테이너가 대부분이다.</b> 제목 띠·푸터 띠·격자 칸처럼
    ///   구역마다 다른 색을 칠해 놓고 자식에게는 <b>패널 한 색</b>을 알려 주면, 둥근 자식의
    ///   모서리 삼각형이 엉뚱한 색으로 메워져 <b>네 귀퉁이만 떠 보인다</b>.
    ///   <para>자식이 <b>누구인지</b>가 아니라 <b>어디에 앉았는지</b>가 답을 정한다 — 그래서
    ///   기준을 좌표로 둔다. 컨테이너가 이것 하나만 재정의하면 제목 줄에 얹은 단추든,
    ///   푸터에 얹은 패널이든, 나중에 누가 어디에 갖다 붙이든 전부 맞는 색을 받는다.
    ///   <see cref="PaintedBgColorFor"/> 는 이 함수에 자식의 <c>BoundsRect</c> 를 넘길 뿐이다.</para>
    ///   <para>기본 구현은 <see cref="PaintedBgColor"/> 그대로다 — 한 색으로 칠하는
    ///   컨테이너는 재정의할 것이 없다.</para>
    /// </remarks>
    /// <param name="ARect">묻는 자리(이 컨트롤의 클라이언트 좌표).</param>
    /// <returns>그 자리의 배경색.</returns>
    function PaintedBgColorAt(const ARect: TRect): TColor; virtual;
    /// <summary>
    ///   텍스트 색을 해석합니다. 색이 투명이면 ADraw=False(그리지 말 것).
    ///   미설정이면 ADefColor 폴백.
    /// </summary>
    /// <param name="AStyle">해석된 스타일.</param>
    /// <param name="ADefColor">스타일 미설정 시 사용할 기본 텍스트 색.</param>
    /// <param name="ADraw">그려야 하면 True, 투명이면 False.</param>
    /// <returns>사용할 텍스트 색(ADraw=False 면 무의미).</returns>
    function  StyleTextColor(const AStyle: TResolvedStyle; ADefColor: TColor; out ADraw: Boolean): TColor;
    /// <summary>
    ///   테마 변경 시 호출됩니다. 서브클래스에서 색상을 업데이트하세요.
    /// </summary>
    procedure ThemeChanged; virtual;

    /// <summary>
    ///   D2D 캔버스. InitD2D 호출 후 사용 가능합니다.
    /// </summary>
    property D2D: TD2DCanvas read FD2DCanvas;

    /// <summary>
    ///   라이브러리가 마지막으로 정한 글자 크기(pt). 현재 <c>Font.Size</c> 가 이 값과
    ///   같으면 "아직 아무도 손대지 않았다"는 뜻이고, 그때만 밀도가 글자를 바꾼다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>ParentFont</c> 로는 판단할 수 없다 — 생성자가 폰트를 대입하는 순간
    ///   VCL <c>TControl.FontChanged</c> 가 <c>ParentFont</c> 를 꺼 버린다.
    ///   자손 생성자가 폰트를 다시 대입하면 <b>그 직후 이 값을 재씨앗해야 한다.</b>
    /// </remarks>
    property BaseFontSize: Integer read FBaseFontSize write FBaseFontSize;
    /// <summary>
    ///   해석된 밀도를 자기 크기에 반영한다. <b>기본 구현은 아무것도 하지 않는다</b> —
    ///   입력 컨트롤만 override 한다. 패널·컨테이너는 밀도를 자식에게 물려줄 뿐
    ///   자기 크기를 바꾸지 않는다.
    /// </summary>
    /// <param name="ADensity">적용할 밀도. <c>cdDefault</c> 는 오지 않는다.</param>
    procedure ApplyDensity(ADensity: TDensity); virtual;
    /// <summary>
    ///   VCL 배율 변경 훅. <c>isDpiChange=True</c>(실제 모니터 DPI 변경)면 <c>TFont.ScaleForDPI</c>
    ///   가 <c>Height</c> 와 <c>PixelsPerInch</c> 를 함께 바꿔 <c>Font.Size</c> 가 보존되므로
    ///   <see cref="BaseFontSize"/> 도 그대로 유효하다. 반면 <c>ScaleBy</c>(예: 폼 <c>ZoomPercent</c>)
    ///   는 <c>Font.Height</c> 만 바꿔 <c>Size</c> 가 달라지므로, 그대로 두면 이후 모든
    ///   <c>ApplyDensity</c> 가 "개발자가 폰트를 손댔다"로 오인해 글자 크기를 영영 건드리지 않는다.
    ///   그래서 DPI 변경이 아닐 때만 기준값을 다시 씨앗한다.
    /// </summary>
    procedure Loaded; override;
    /// <summary>
    ///   런타임 생성 컨트롤은 <c>Loaded</c> 가 호출되지 않는다. 부모가 실제로 붙는
    ///   이 시점이 부모 체인이 생기는 시점이므로 여기서 밀도를 재해석한다.
    ///   주의: <c>CM_PARENTCHANGED</c> 메시지는 VCL 에 존재하지 않아(설계 문서의 오기),
    ///   대신 가상 메서드 <c>SetParent</c> 를 override 한다 — 스트리밍 중(<c>csLoading</c>)에는
    ///   <c>Loaded</c> 가 처리하므로 건너뛴다.
    ///   주의: <c>UpdateDensity(True)</c> 로 부른다 — 런타임 생성 컨트롤은 이 경로로만 부모 체인이
    ///   생기므로, 전역 <c>ControlDensity</c> 기본값을 적용할 유일한 지점이다(.dfm 높이가
    ///   없는 컨트롤이기 때문에 안전하다).
    /// </summary>
    procedure SetParent(AParent: TWinControl); override;
    /// <summary>
    ///   해석된 밀도(캐시). <c>Paint</c> 에서 부모 체인을 매번 타지 않으려고 저장해 둔다.
    ///   지정이 없으면 <c>cdNormal</c>.
    /// </summary>
    property ResolvedDensity: TDensity read FResolvedDensity;
    /// <summary>
    ///   부모(컨테이너) 배경색. 둥근모서리 컨트롤의 모서리 삼각형을 부모색으로
    ///   메워 흰 점이 비치는 D2D 아티팩트를 막는 데 사용. 없으면 Theme('bg').
    /// </summary>
    function  ParentBgColor: TColor;
    /// <summary>
    ///   이 컨트롤이 배경으로 칠할 색. <c>Transparent</c> 면 부모 색을 돌려줍니다.
    /// </summary>
    /// <param name="ADefault">투명이 아닐 때 쓸 색(대개 스타일·테마에서 해석한 값).</param>
    /// <returns>배경에 칠할 색.</returns>
    /// <remarks>
    ///   주의: <b>배경을 칠하는 컨트롤은 이것을 거친다.</b> 각자 <c>Transparent</c> 를 확인하면
    ///   확인을 빠뜨린 컨트롤만 조용히 안 먹는데, 그것은 「어떤 건 되고 어떤 건 안 된다」는
    ///   가장 알아채기 어려운 결함이 된다.
    /// </remarks>
    function  BackgroundColor(const ADefault: TColor): TColor;
    /// <summary>
    ///   StyleClass + 상태로 해석된 스타일(미설정 필드는 호출부가 Theme 폴백).
    /// </summary>
    /// <param name="AState">조회할 컨트롤 상태(Normal/Hover/Focus/Pressed/Disabled).</param>
    /// <returns>캐스케이드 병합된 TResolvedStyle. 매칭 규칙이 없으면 미설정 센티넬로 채워진 스타일을 반환합니다.</returns>
    function  ResolvedStyle(AState: TControlStyleState): TResolvedStyle;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>생성자 사슬이 끝난 뒤의 글자 크기·<c>TabStop</c>·<c>ShowHint</c>·<c>ParentShowHint</c> 를 기본값으로 적어 둔다.</summary>
    /// <remarks>
    ///   주의: 자손 생성자가 이 값들을 바꾸므로(에디트는 <c>TabStop := True</c>) 조상 생성자에서는 알 수 없다.
    ///   이 값과 같으면 <c>.dfm</c> 에 쓰지 않는다 — 읽을 때도 같은 생성자가 같은 값을 세우므로 뜻이 같다.
    /// </remarks>
    procedure AfterConstruction; override;

    /// <summary>자식 컨트롤을 만들어 이 컨테이너에 얹는다.</summary>
    /// <param name="AName">
    ///   컨트롤 이름. <b>UIA AutomationId 로 쓰여</b> 자동화·접근성이 이 컨트롤을 지목할 수
    ///   있게 된다. 빈 문자열이면 무명으로 둔다.
    /// </param>
    /// <param name="AText">표시할 글자. 빈 문자열이면 건드리지 않는다.</param>
    /// <param name="AX">왼쪽. <b>96DPI 기준 논리값</b>.</param>
    /// <param name="AY">위. 96DPI 기준 논리값.</param>
    /// <param name="AW">폭. 96DPI 기준 논리값.</param>
    /// <param name="AH">높이. 96DPI 기준 논리값.</param>
    /// <returns>만들어진 컨트롤.</returns>
    /// <exception cref="EControlError">
    ///   <c>AText</c> 를 넘겼는데 그 컨트롤이 글자를 받지 않는 경우.
    /// </exception>
    /// <exception cref="EComponentError">
    ///   같은 Owner 에 같은 이름이 이미 있거나, 이름이 유효한 식별자가 아닌 경우.
    /// </exception>
    /// <remarks>
    ///   주의: <b>이 메서드가 삼키는 것 셋</b> — 생성, <c>Parent</c> 를 <c>SetBounds</c> 보다
    ///   <b>먼저</b> 거는 순서, 그리고 <see cref="Sc"/> 스케일. 손으로 적을 때 이 셋이
    ///   빠지는 자리가 정해져 있고, 셋 다 컴파일을 통과한 뒤 화면에서만 드러난다.
    ///   <code>
    ///   FEdit := AddControl&lt;TEdit&gt;('edtSearch', '', 8, 40, 300, 24);
    ///   </code>
    /// </remarks>
    function AddControl<T: TControl>(const AName, AText: string;
      AX, AY, AW, AH: Integer): T; overload;

    /// <summary>자식 컨트롤을 만들어 정렬 방식으로 얹는다.</summary>
    /// <param name="AName">컨트롤 이름(UIA AutomationId). 빈 문자열이면 무명.</param>
    /// <param name="AText">표시할 글자. 빈 문자열이면 건드리지 않는다.</param>
    /// <param name="AAlign">정렬 방식.</param>
    /// <returns>만들어진 컨트롤.</returns>
    function AddControl<T: TControl>(const AName, AText: string;
      AAlign: TAlign): T; overload;

    /// <summary>표시할 글자를 이 컨트롤의 제자리에 넣는다.</summary>
    /// <param name="AValue">넣을 글자.</param>
    /// <returns>이 컨트롤이 글자를 받으면 True. <b>재정의하지 않았으면 False</b>.</returns>
    /// <remarks>
    ///   주의: <b>제자리는 컨트롤이 정한다</b> — 라벨·버튼은 <c>Caption</c>, 입력 칸은
    ///   <c>Text</c> 다. 부르는 쪽은 어느 프로퍼티인지 알 필요가 없다.
    ///   <see cref="Vcl.Forms.TCustomForm.AddControl"/> 처럼 컨트롤 종류를 모르는 채
    ///   글자를 넣어야 하는 자리에 쓴다.
    ///
    ///   주의: <b>기본 구현은 아무 일도 하지 않고 False 를 돌려준다.</b> 그래서 호출자가
    ///   「글자를 받지 않는 컨트롤」을 <b>조용히 지나치지 않고</b> 가려낼 수 있다 —
    ///   반환값을 버리면 그 장치가 사라지므로 버리지 않는다.
    /// </remarks>
    function SetDisplayText(const AValue: string): Boolean; virtual;

    /// <summary>
    ///   이 칸에서 <b>고를 수 있는 값</b>. 고르는 칸이 아니면 빈 배열.
    /// </summary>
    /// <returns>선택지 목록. 순서는 화면에 보이는 차례.</returns>
    /// <remarks>
    ///   주의: <see cref="AgentField"/> 로 뽑는 도구 스키마에 실린다 — <b>안 실으면 모델이
    ///   없는 항목을 지어낸다</b>(「성별」에 「미상」을 넣는 식).
    ///
    ///   주의: <b><c>UIAElements</c> 로 대신할 수 없어서 따로 둔다.</b> 그것은 「고를 수 있는
    ///   값」이 아니라 컨트롤의 <b>내부 논리 요소 전부</b>다 — 날짜 칸은 세그먼트(년·월·일)를,
    ///   콤보는 드롭다운 <b>단추</b>를 내놓는다. 게다가 콤보는 접근성상 항목을 <b>일부러
    ///   내지 않고</b>(드롭다운이 열리면 팝업의 목록이 담당한다), 목록은 항목이 많으면
    ///   화면에 걸친 것만 낸다. 어느 쪽도 스키마의 선택지로는 쓸 수 없다.
    ///
    ///   주의: 값이 아니라 <b>사람이 읽는 이름</b>을 낸다 — 모델이 답할 말이 그것이고,
    ///   채울 때도 그 이름으로 항목을 찾는다.
    /// </remarks>
    function AgentOptions: TArray<string>; virtual;

    /// <summary>자식 목록이 바뀌었음을 보조기술에 알린다(항목 추가·삭제·정렬·필터).</summary>
    /// <remarks>
    ///   주의: UIA 클라이언트는 자식을 <b>캐시</b>한다 — 알리지 않으면 낡은 목록을 들고 있어
    ///   스크린리더가 <b>없는 항목을 읽는다</b>. 필터가 걸리는 컨트롤에서 특히 크다.
    ///   <para>값 변경(<see cref="NotifyUIAProperty"/>)이 아니라 <b>구조</b> 변경이다 —
    ///   같은 항목의 캡션이 바뀐 것뿐이라면 이것을 부르지 않는다.</para>
    ///   <para>주의: 다른 통지와 달리 <b>public</b> 이다 — 항목을 담는 컬렉션(<c>TItems</c>)이
    ///   바깥에서 부르고, 자기 목록을 직접 관리하는 앱도 쓸 수 있어야 한다.</para>
    /// </remarks>
    procedure NotifyUIAStructureChanged;

    /// <summary>
    ///   키 조합에 익명 메서드 핸들러를 등록한다. <b>체이닝</b>을 위해 자기 자신을 반환한다
    ///   (리뷰 30-36).
    /// </summary>
    /// <param name="AKey">가상 키 코드(VK_*).</param>
    /// <param name="AProc">실행할 핸들러. <c>AHandled := True</c> 로 두면 기본 처리를 막는다.</param>
    /// <param name="AShift">필요한 보조키 조합. 기본은 없음(보조키 없이 눌렀을 때만 일치).</param>
    /// <returns>체이닝용 자기 자신.</returns>
    /// <remarks>
    ///   키 처리를 위해 파생 클래스를 만들거나 <c>OnKeyDown</c> 에서 case 문을 늘리지 않아도 된다.
    ///   <code>
    ///   LList
    ///     .AddKeyEvent(VK_HOME, procedure(ASender: TObject; AShift: TShiftState; var AHandled: Boolean)
    ///       begin
    ///         GoFirst;
    ///         AHandled := True;
    ///       end)
    ///     .AddKeyEvent(VK_END, procedure(ASender: TObject; AShift: TShiftState; var AHandled: Boolean)
    ///       begin
    ///         GoLast;
    ///         AHandled := True;
    ///       end);
    ///   </code>
    ///   등록된 핸들러는 <c>KeyDown</c> 에서 <b>기본 처리보다 먼저</b> 검사된다.
    /// </remarks>
    function AddKeyEvent(AKey: Word; AProc: TKeyProc;
      AShift: TShiftState = []): TCustomControl;
    /// <summary>등록된 키 핸들러를 모두 지운다.</summary>
    procedure ClearKeyEvents;

    /// <summary>
    ///   화면 갱신을 잠근다. 잠금 동안 <c>Invalidate</c> 는 <b>보류</b>되고,
    ///   짝이 되는 <see cref="EndUpdate"/> 에서 <b>한 번만</b> 다시 그린다.
    /// </summary>
    /// <remarks>
    ///   컬렉션에 항목을 여러 개 넣을 때처럼 변경 한 번마다 다시 그리면 깜빡인다(리뷰 23).
    ///   <c>TCustomControl</c> 에 두었으므로 <b>모든 SC 컨트롤</b>이 별도 구현 없이 얻는다.
    ///   중첩 호출이 가능하며 개수가 0 이 될 때만 실제로 다시 그린다.
    ///   <code>
    ///   LList.BeginUpdate;
    ///   try
    ///     for var I := 1 to 1000 do
    ///       LList.Items.Add(...);
    ///   finally
    ///     LList.EndUpdate;   // 여기서 한 번만 그린다
    ///   end;
    ///   </code>
    /// </remarks>
    procedure BeginUpdate;
    /// <summary>
    ///   <see cref="BeginUpdate"/> 잠금을 푼다. 마지막 짝에서 보류된 갱신이 있었으면 다시 그린다.
    ///   짝이 맞지 않는 호출은 무시한다(개수가 음수로 내려가지 않는다).
    /// </summary>
    procedure EndUpdate;
    /// <summary>현재 갱신이 잠겨 있는지.</summary>
    function  UpdateLocked: Boolean;

    /// <summary>화면 갱신 요청. 잠금 중이면 보류했다가 EndUpdate 에서 처리한다.</summary>
    procedure Invalidate; override;

    /// <summary>
    ///   컨트롤이 스스로 그리기 <b>전에</b> 호출된다. <c>ADefaultDraw := False</c> 로 두면
    ///   컨트롤의 기본 렌더를 <b>생략</b>하므로 완전한 owner-draw 가 된다(리뷰 28).
    /// </summary>
    /// <remarks>
    ///   모든 SC 컨트롤은 Paint 첫 줄에서 <c>BeginD2DPaint</c> 를 부르므로, 그 지점에
    ///   훅을 걸면 컨트롤을 고치지 않고도 전 컨트롤에 owner-draw 가 생긴다.
    /// </remarks>
    property OnBeforePaint: TPaintEvent read FOnBeforePaint write FOnBeforePaint;
    /// <summary>
    ///   컨트롤이 그리기를 마친 <b>뒤</b>에 호출된다. 기본 렌더 위에 덧그릴 때 쓴다.
    ///   <c>ADefaultDraw</c> 인자는 여기서는 의미가 없다.
    /// </summary>
    property OnAfterPaint: TPaintEvent read FOnAfterPaint write FOnAfterPaint;

    /// <summary>
    ///   IThemeable 구현. ThemeChanged를 호출합니다.
    /// </summary>
    procedure ApplyTheme; virtual;

    /// <summary>
    ///   현재 컨트롤 폰트로 텍스트의 D2D 픽셀 너비를 측정합니다.
    ///   BeginDraw 없이 호출 가능 — layout (CalcWidth) 시점 안전. GDI TextExtent 가
    ///   한글 ClearType 너비를 좁게 측정하던 차이를 해소.
    /// </summary>
    function MeasureTextWidth(const AText: string): Integer;

    /// <summary>
    ///   현재 컨트롤 폰트로 텍스트의 D2D 픽셀 높이를 측정합니다.
    ///   <see cref="MeasureTextWidth"/> 와 짝이며 마찬가지로 BeginDraw 없이 호출 가능합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>창(핸들)이 없어도 됩니다.</b> <c>Canvas.TextHeight</c> 는 <c>TControlCanvas</c> 가
    ///   DC 를 얻으려고 <c>Handle</c> 을 읽어 <b>창을 만들어 버리므로</b>, Parent 가 아직
    ///   없는 시점(생성자·CM_FONTCHANGED)에 부르면
    ///   <c>EInvalidOperation: Control has no parent window</c> 로 죽습니다. 줄 높이를
    ///   레이아웃 계산에 쓰는 컨트롤은 그쪽 대신 이것을 쓰십시오.
    /// </remarks>
    function MeasureTextHeight(const AText: string): Integer;

    /// <summary>최소 높이 — 리사이즈 제한. <b>96DPI 기준 논리값</b>이다.</summary>
    /// <remarks>
    ///   주의: <b>물리 픽셀을 넣지 않는다.</b> 쓰는 자리에서 <see cref="Sc"/> 로 현재 배율을
    ///   입히므로, 여기에 이미 스케일된 값을 넣으면 고배율에서 두 번 곱해진다.
    /// </remarks>
    property MinHeight: Integer read FMinHeight write FMinHeight;
    /// <summary>최소 너비 — 리사이즈 제한. <b>96DPI 기준 논리값</b>이다.</summary>
    /// <remarks>주의: <b>물리 픽셀을 넣지 않는다</b> — <see cref="MinHeight"/> 참조.</remarks>
    property MinWidth: Integer read FMinWidth write FMinWidth;
    /// <summary>
    ///   리사이즈 가능한 가장자리. 빈 집합이면 리사이즈 비활성.
    /// </summary>
    property ResizeEdges: TResizeEdges read FResizeEdges write FResizeEdges;
    /// <summary>
    ///   IUIAAutomationId 구현 — UIA 프로바이더가 AutomationId 속성 값으로 조회한다.
    ///   빈 문자열을 반환하면 프로바이더가 컴포넌트 <c>Name</c> 으로 폴백한다.
    /// </summary>
    /// <returns><see cref="AutomationId"/> 프로퍼티 값(미지정이면 빈 문자열).</returns>
    function UIAAutomationId: string;

    /// <summary>
    ///   자식 트리에 밀도 재해석을 전파한다. <b>자기 밀도를 명시한 자식에서 멈춘다</b> —
    ///   그 아래는 그 자식이 책임진다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>SetDensity</c>(그리고 <c>TCustomForm.UpdateDensity</c>)에서만 부른다. 로드
    ///   경로는 각 컨트롤의 <c>Loaded</c>/<c>SetParent</c> 가 이미 훑으므로 여기서 재귀하면
    ///   O(n²) 가 된다. <c>protected</c> 가 아니라 <c>public</c> 이다 — <c>TCustomForm</c>
    ///   (다른 유닛, <c>TCustomControl</c> 의 자손이 아니다)이 자식을 재귀 갱신할 때 부른다.
    /// </remarks>
    procedure PropagateDensity;
    /// <summary>IDensityScope — 이 컨트롤이 지정한 밀도.</summary>
    function  ScopeDensity: TDensity;

    /// <summary>
    ///   포커스를 준다. <b>포커스를 받을 수 없는 상태면 조용히 넘어간다</b> —
    ///   VCL 과 달리 <c>EInvalidOperation</c> 을 던지지 않는다.
    /// </summary>
    /// <remarks>
    ///   숨겨진 탭 페이지 위의 컨트롤, 아직 <c>Show</c> 하지 않은 폼, 비활성 컨트롤에
    ///   포커스를 주려 하면 VCL 은 예외를 던진다. 포커스는 <b>편의 동작</b>이라
    ///   실패가 예외일 이유가 없다 — 못 주면 안 주면 된다.
    ///   <para>성공 여부를 알아야 하면 <see cref="TrySetFocus"/> 를 쓴다.</para>
    /// </remarks>
    procedure SetFocus; override;
    /// <summary>포커스를 시도하고 <b>실제로 받았는지</b> 돌려준다.</summary>
    /// <returns>포커스를 주었으면 True, 받을 수 없는 상태여서 건너뛰었으면 False.</returns>
    function  TrySetFocus: Boolean;
    /// <summary>
    ///   현재 <c>Font.Size</c> 를 라이브러리 기준값으로 다시 기록합니다.
    ///   <b>바깥 컨트롤이 자식 인스턴스의 폰트를 대입한 직후</b> 호출하세요.
    /// </summary>
    /// <remarks>
    ///   주의: 호출하지 않으면 그 자식은 "개발자가 폰트를 정한 컨트롤"로 오인되어
    ///   밀도가 글자 크기를 영영 건드리지 않는다.
    /// </remarks>
    procedure SyncBaseFontSize;
    /// <summary>
    ///   지금 글꼴 크기를 「라이브러리가 정한 기본」으로 삼는다 — 밀도가 크기를 정했다면 그것은 개발자가 고른 글꼴이
    ///   아니므로 <c>.form</c> 에 쓰지 않는다. <see cref="BaseFontSize"/> 를 재씨앗하는 밀도 처리가 함께 부른다.
    /// </summary>
    procedure AdoptFontSizeAsDefault;
    /// <summary>
    ///   밀도를 3단 해석해 지정된 것이 있으면 <see cref="ApplyDensity"/> 를 호출한다.
    ///   지정이 없으면 <b>크기를 건드리지 않는다</b> — 기존 폼 무회귀를 위해서다.
    /// </summary>
    /// <param name="AAllowGlobal">
    ///   <b>주의: <c>SetParent</c> 에서만 <c>True</c> 를 넘긴다.</b> 전역 <c>ControlDensity</c>
    ///   기본값을 크기에 적용해도 되는지 여부 — 런타임 생성 컨트롤(<c>.dfm</c> 높이가 없다)에만
    ///   허용한다. <c>Loaded</c>·<c>SetDensity</c>·<see cref="PropagateDensity"/> 경로는 이
    ///   인자 없이(기본값 <c>False</c>) 부른다 — 디자이너로 배치한 컨트롤의 <c>.dfm</c> 높이를
    ///   전역값으로 덮지 않기 위해서다.
    /// </param>
    /// <remarks>주의: <c>protected</c> 가 아니라 <c>public</c> 이다 — 다른 유닛의
    ///   <c>TCustomForm</c> 이 자식을 갱신할 때 부른다.</remarks>
    procedure UpdateDensity(AAllowGlobal: Boolean = False);
  published
    /// <summary>
    ///   UI 자동화(UIA)에서 이 컨트롤을 지목할 안정적 식별자. UIA AutomationId 속성으로
    ///   그대로 노출되어 <c>find({ automationId: '...' })</c> 셀렉터의 대상이 된다.
    ///   <b>비워 두면 컴포넌트 <c>Name</c>(예: <c>btnSave</c>)이 자동으로 쓰인다</b> — 따라서
    ///   대부분의 폼은 아무것도 지정하지 않아도 안정적인 셀렉터를 갖는다. 캡션/언어가 바뀌어도
    ///   흔들리지 않으므로, 자동화 테스트에서는 Name(캡션) 대신 이 값을 쓰는 것이 권장된다.
    ///   컴포넌트명과 다른 식별자를 쓰고 싶을 때만 명시 지정한다.
    /// </summary>
    property AutomationId: string read FAutomationId write FAutomationId;

    /// <summary>
    ///   CSS 스타일 클래스(공백 구분 다중). 변경 시 다시 그립니다. 폼 파일(.form)이 읽을 수 있도록 published 다 —
    ///   public 이면 파일의 <c>StyleClass = "..."</c> 가 조용히 무시된다.
    /// </summary>
    property StyleClass: string read FStyleClass write SetStyleClass;

    /// <summary>
    ///   이 칸이 담는 <b>업무상의 이름</b>(예: <c>'이름'</c>·<c>'생년월일'</c>).
    ///   비워 두면(기본) 이 컨트롤은 자동 채우기의 대상이 아닙니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>AutomationId</c>(=컴포넌트 <c>Name</c>, 예 <c>edtName</c>)와 <b>다른 것</b>이다.
    ///   그쪽은 <b>프로그램이 지목하는 식별자</b>이고, 이것은 <b>사람이 부르는 이름</b>이다.
    ///   음성·자연어에서 온 값을 칸에 잇는 것은 뒤쪽이라야 한다 — 사용자는 「이름」이라고
    ///   말하지 <c>edtName</c> 이라고 말하지 않는다.
    ///
    ///   주의: <b><c>DataField</c>(DB 바인딩)와도 다르다.</b> 이름을 <c>FieldName</c> 으로 두지
    ///   않은 것은 그 낱말이 이 저장소에서 이미 <b>DB 필드명</b>을 뜻하기 때문이다
    ///   (<c>SCMemoryDataSet</c>·<c>SCPivotTypes</c>·<c>SCReport.Classes</c>). 같은 이름을
    ///   다른 뜻으로 쓰면 폼을 읽는 사람이 <b>DB 열을 적는 자리로 오해</b>한다.
    ///
    ///   주의: <b>비어 있으면 채우지 않는다</b>(opt-in). 폼의 모든 칸을 자동으로 대상에 넣으면
    ///   비밀번호·내부용 칸까지 바깥에서 온 값으로 덮인다 — 채울 자리는 <b>명시</b>한다.
    ///
    ///   <para>여기 적은 이름이 그대로 AI 도구 스키마의 인자 이름이 되므로, 폼에 칸을 더하면
    ///   <b>스키마가 저절로 늘어난다</b>. 스키마를 손으로 적으면 폼과 갈라지고, 갈라진 것은
    ///   조용히 틀린 값으로 나타난다.</para>
    /// </remarks>
    property AgentField: string read FAgentField write FAgentField;

    /// <summary>
    ///   이 칸을 채우는 쪽에게만 줄 부연(선택). 비워 두면 <b>아무것도 보내지 않습니다</b>.
    /// </summary>
    /// <remarks>
    ///   주의: <b><c>Hint</c> 로 물러서지 않는다.</b> 「원 단위 정수로」·「YYYY-MM-DD」·
    ///   「우편번호 제외한 도로명만」 같은 말은 <b>기계에게 하는 말</b>이지 사용자에게 보일
    ///   글이 아니다 — <c>Hint</c> 에 적으면 <b>툴팁에 그대로 뜬다</b>.
    ///   <para>게다가 편집 계열에서는 <c>Hint</c> 가 이미 <c>UIAName</c>(= 칸의 이름)이라
    ///   설명으로도 보내면 <b>이름과 설명이 같은 말로 두 번</b> 들어간다. 얻는 것 없이
    ///   길이만 는다.</para>
    ///
    ///   <para>주의: <b>이름만으로 분명한 칸에는 적지 않는다.</b> 「이름」·「전화번호」에 부연을
    ///   붙이면 길이만 늘고 얻는 것이 없다. 값을 하는 자리는 정해져 있다 —
    ///   <b>같은 이름이 둘일 때</b>(자택/직장 주소) · <b>단위가 모호할 때</b>(금액·기간) ·
    ///   <b>규칙이 있을 때</b>(만 나이) · <b>형식이 까다로울 때</b>(예시를 하나 적는 편이
    ///   설명 열 줄보다 낫다).</para>
    /// </remarks>
    property AgentHint: string read FAgentHint write FAgentHint;

    { 주의: VCL 의 끌어다 놓기를 <b>여기서 한 번</b> 재공개한다.
      TControl 에서는 protected 라, 표준 VCL 컨트롤은 concrete 클래스마다 각자
      published 로 다시 연다. 이것이 없으면 표준 컨트롤을 SC 로 갈아 끼우는
      <b>그 순간에만</b> 컴파일이 깨지고, 앱은 가시성만 올리는 빈 파생 클래스로 우회해야 한다.
      베이스에 두면 파생 전부가 함께 열린다 — 컨트롤마다 되풀이하지 않는다. }
    property DragCursor;
    property DragKind;
    property DragMode;
    property OnDragDrop;
    property OnDragOver;
    property OnEndDrag;
    property OnStartDrag;

    /// <summary>
    ///   상태가 바뀔 때 색을 <b>서서히</b> 넘길지(마우스 올림·누름 등).
    /// </summary>
    /// <remarks>
    ///   <para>기본값은 전역 <see cref="AnimateStateChangesDefault"/> 를 따릅니다 — 앱 전체를
    ///   한 줄로 끌 수 있습니다. Windows 의 "애니메이션 효과 표시"를 끈 환경에서는 이 값과
    ///   무관하게 전환이 생략됩니다(엔진이 판단).</para>
    ///
    ///   <para>주의: <b>파생 클래스가 <c>ChangeVisualState</c> 를 부르고 <c>BlendedPartStyle</c> 로
    ///   그려야</b> 실제로 보입니다. 이 스위치만으로는 아무 일도 일어나지 않습니다.</para>
    /// </remarks>
    property AnimateStateChanges: Boolean read FAnimateStateChanges
      write FAnimateStateChanges default True;

    /// <summary>
    ///   이 컨트롤 전체의 불투명도(0=투명 ~ 255=불투명).
    ///   이 컨트롤이 그리는 <b>모든 요소</b>에 일괄 적용된다(리뷰 24).
    /// </summary>
    /// <remarks>
    ///   주의: <c>PushLayer</c> 로 알파를 주면 중간 표면이 생겨 그 안의 ClearType 텍스트가 깨진다.
    ///   그래서 레이어가 아니라 <c>TD2DCanvas.GlobalAlpha</c>(브러시 알파에 곱)로 구현했다.
    ///   <para>windowed 컨트롤이라 <b>부모가 비쳐 보이지는 않는다</b> — 자기 배경 위에서의
    ///   불투명도다. 부모 배경과 섞으려면 컨트롤이 배경을 <c>ParentBgColor</c> 로 칠하면 된다.</para>
    ///   <para>주의: <b>public 이 아니라 published 다</b> — RTTI 로 찾는 프로퍼티 애니메이션
    ///   (<c>TAnimate.Byte_(Ctrl, 'Opacity', ...)</c>)과 디자이너 노출을 위해서다.
    ///   기본값 255 라 값을 바꾸지 않으면 .dfm 에 기록되지 않는다.</para>
    /// </remarks>
    property Opacity: Byte read FOpacity write SetOpacity default 255;

    /// <summary>
    ///   배경을 자기 테마색이 아니라 <b>부모가 그 자리에 칠한 색</b>으로 칠합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>진짜 투명이 아니다.</b> windowed 컨트롤이라 부모 픽셀이 실제로 비치지는
    ///   않는다 — <c>ParentBgColor</c> 를 물어 <b>같은 색으로 칠할</b> 뿐이다.
    ///   단색 배경 위에서는 구별되지 않으므로 실용적으로는 투명과 같고, 그라디언트·그림
    ///   배경 위에서는 <b>이음매가 보인다</b>(그때는 부모를 단색으로 두거나 그래픽 컨트롤을 쓴다).
    ///
    ///   주의: <b>왜 필요한가</b>: 슬라이더·체크박스는 자기 배경을 <c>Theme('bg')</c> 로 칠하는데,
    ///   폼·패널이 다른 토큰으로 칠하면 컨트롤 자리에 <b>색이 다른 네모</b>가 남는다.
    ///
    ///   주의: <c>csOpaque</c> 는 <b>벗기지 않는다</b>(그래픽 컨트롤과 다른 점이다). 배경을
    ///   우리가 온전히 칠하므로 벗길 이유가 없고, 벗기면 리사이즈 때 흰 깜빡임이 돌아온다.
    /// </remarks>
    property Transparent: Boolean read FTransparent write SetTransparent default False;

    /// <summary>
    ///   이 컨트롤(과 자식)의 밀도. <c>cdDefault</c> 면 부모 스코프나 전역을 따른다.
    ///   패널·폼에 지정하면 그 안의 입력 컨트롤이 전부 따라온다.
    /// </summary>
    property Density: TDensity read FDensity write SetDensity default cdDefault;

    /// <summary>
    ///   이 컨트롤이 <b>테마 색을 따를지</b>. 기본 True.
    /// </summary>
    /// <remarks>
    ///   <para>False 로 두면 배경은 정한 <c>Color</c>, 글자색은 정한 <c>Font.Color</c> 를 쓴다 —
    ///   테마를 바꿔도 이 컨트롤만 제 색을 지킨다. 브랜드 색을 박아야 하는 배너,
    ///   의미가 색에 묶인 표시(빨강=위험) 처럼 <b>테마와 무관해야 하는 자리</b>에 쓴다.</para>
    ///
    ///   <para>주의: 스타일시트가 지정한 색이 있으면 그쪽이 여전히 이긴다 — 이 스위치는
    ///   "아무도 지정하지 않았을 때 테마로 가던 자리"를 컨트롤 자신의 값으로 돌린다.
    ///   <c>Color</c> 만 정하면 글자는 그 바탕에서 읽히는 색(흰색이나 짙은 회색)이고, 둘 다 정하지 않으면 켜 둔 것과
    ///   같다.</para>
    ///
    ///   <para>주의: 테두리·강조색처럼 컨트롤에 대응 프로퍼티가 없는 자리는 그대로 테마를 따른다.
    ///   그런 자리까지 묶으려면 스타일시트로 지정한다.</para>
    /// </remarks>
    property UseTheme: Boolean read FUseTheme write SetUseTheme default True;

    // IDE 폼 디자이너 노출 — VCL 공통 프로퍼티/이벤트 (자손 SC 컨트롤 상속).

    property Align;
    { 델파이처럼 모든 컨트롤이 폼 파일에 적을 수 있다(여백은 기본 3, AlignWithMargins 가 켜져야 쓰인다) }

    property AlignWithMargins;
    property Margins;
    property Anchors;
    property Constraints;
    property Enabled;
    /// <summary>
    ///   글꼴. 기본은 SC 화면 글꼴(언어의 <c>system.font</c>)과 컨트롤 생성자가 정한 크기 — 그대로면
    ///   <c>.dfm</c> 에 쓰지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: 쓰지 않으므로 다른 언어로 띄우면 그 언어의 화면 글꼴을 따른다. 글꼴을 바꾸면 그 값이 저장된다.
    /// </remarks>
    property Font stored IsSCFontStored;
    property Hint;
    /// <summary>부모 글꼴을 따를지. 기본 False — SC 컨트롤은 SC 화면 글꼴로 태어난다(그래서 False 는 저장하지 않는다).</summary>
    property ParentFont default False;
    /// <summary>부모의 <c>ShowHint</c> 를 따를지. 생성자가 세운 값이면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    property ParentShowHint stored IsSCParentShowHintStored nodefault;
    /// <summary>
    ///   우클릭·Shift+F10·앱 키로 띄울 메뉴(<see cref="IControlContextMenu"/> 를 구현한 컴포넌트, 보통 <c>TPopupMenu</c>).
    /// </summary>
    /// <remarks>
    ///   <para><c>OnContextPopup</c> 이 Handled 로 끝내면 띄우지 않는다.</para>
    ///   <para>주의: 스스로 우클릭 메뉴를 띄우는 컨트롤(<c>TNavView</c> 항목·<c>TPageControl</c> 탭)에는 걸지 않는다 —
    ///   그 컨트롤의 메뉴와 겹쳐 뜬다. <c>TRibbon</c> 은 이 메뉴가 걸려 있으면 자기 메뉴를 띄우지 않는다.</para>
    ///   <para>주의: 이 메뉴 항목의 <c>Shortcut</c> 은 포커스가 이 컨트롤(또는 그 자손)에 있을 때만 키로 실행된다.</para>
    /// </remarks>
    property PopupMenu;
    /// <summary>힌트를 띄울지. 부모를 따르거나 생성자가 세운 값이면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    property ShowHint stored IsSCShowHintStored;
    property TabOrder;
    /// <summary>Tab 으로 들를지. 생성자가 세운 값이면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    /// <remarks>
    ///   주의: <c>nodefault</c> 다 — VCL 의 <c>default False</c> 를 두면 생성자가 True 로 세우는 컨트롤에서
    ///   False 로 끈 값이 기본값과 같다며 쓰이지 않아, 다시 읽으면 도로 켜진다.
    /// </remarks>
    property TabStop stored IsSCTabStopStored nodefault;
    property Visible;

    property OnClick;
    property OnContextPopup;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnResize;
  end;

  /// <summary>
  ///   SC 그래픽 컨트롤 베이스 (HWND 없음, 경량). 레이블/이미지/구분선 등.
  ///   부모 Canvas의 HDC에 D2D로 렌더링합니다.
  /// </summary>
  TGraphicControl = class(TCustomWinControl, ILanguage, IThemeable, IThemeObserver,
    IUIAAutomationId)
  private
    FZoomFactor: Single;   { 앱 줌 누적 배율(1.0=없음) — Sc 가 함께 반영한다 }
    FAutomationId: string;
    FD2DCanvas: TD2DCanvas;
    FStyleClass: string;
    FTransparent: Boolean;
    FUseTheme: Boolean;

    { ResolvedStyle 결과 캐시 — 키 = 상태. TCustomControl.FStyleCache 와 같은 이유·
      같은 무효화 규칙(CachedResolvedStyle 참조). 이 클래스엔 ResolvedPartStyle 이 없어
      부분(part) 구획은 필요 없다. }
    FStyleCache: TDictionary<TControlStyleState, TResolvedStyle>;
    { Vcl.StyleBridge.AuthoredStyleGeneration of the cached styles: the application's CSS goes over them }
    FStyleCacheCssGen: Integer;
    FStyleCacheThemeGen: Integer;
    FStyleCacheSheetGen: Integer;
    FStyleCacheScopeSheet: TStyleSheet;
    FStyleCacheScopeGen: Integer;
    FStyleCacheStyleClass: string;

    function  CachedResolvedStyle(AState: TControlStyleState): TResolvedStyle;
    procedure SetStyleClass(const AValue: string);
    procedure SetTransparent(const AValue: Boolean);
    { UseTheme 이 꺼졌으면 앱이 정한 색을 넣는다 }
    procedure NoThemeInto(var AStyle: TResolvedStyle);
    procedure SetUseTheme(const AValue: Boolean);
  protected
    { 그림뿐이라 포커스를 받지 않는다(VCL 과 같다). TabStop 을 켠 것만 받는다. }
    function FocusWithoutTabStop: Boolean; override;
    /// <summary>우클릭·Shift+F10·앱 키 — <c>OnContextPopup</c> 이 처리하지 않았으면 <c>PopupMenu</c> 를 띄운다.</summary>
    procedure DoContextPopup(AMousePos: TPoint; var AHandled: Boolean); override;
    /// <summary>글꼴이 생성자가 세운 SC 화면 글꼴과 다를 때만 <c>.dfm</c> 에 쓴다.</summary>
    function IsSCFontStored: Boolean;
    /// <summary>토큰(96DPI px)을 실제 픽셀로 바꿀 때 넘기는 <b>유효 PPI</b> — DPI × 앱 줌.</summary>
    /// <remarks>
    ///   주의: <c>ControlHeightFor</c>·<c>TypeScaleSize</c> 같은 토큰 함수에 <c>CurrentPPI</c> 를
    ///   그대로 넘기면 <b>앱 줌을 놓친다</b>. 더 나쁜 것은 그것이 <c>ApplyDensity</c> 에서
    ///   불린다는 점이다 — 줌으로 커진 글꼴·높이를 <b>토큰 값으로 되돌려 놓는다.</b>
    ///   실측: 갤러리 데모에서 라벨은 커지고 에디트만 원래 크기로 남았는데,
    ///   프레임을 붙인 뒤 밀도를 다시 전파하면서 에디트가 자기 글꼴을 되돌린 것이었다.
    ///   <para>주의: 글꼴 <b>pt</b> 에는 이것을 쓰지 않는다 — pt→px 는 캔버스가 <c>PPI</c> 로
    ///   하므로 여기서 DPI 를 또 곱하면 두 배가 된다. pt 에는 <c>ZoomFactor</c> 만 곱한다.</para>
    /// </remarks>
    function  ControlPPI: Integer;
    /// <summary>앱 줌(<c>ZoomPercent</c>) 누적 배율. 1.0 = 줌 없음.</summary>
    /// <remarks>
    ///   주의: <b>앱 줌은 <c>CurrentPPI</c> 를 바꾸지 않는다.</b> VCL 의
    ///   <c>TControl.ChangeScale</c> 은 <c>if isDpiChange then FCurrentPPI := M</c> 이라,
    ///   <c>ScaleBy</c> 로 오는 줌에서는 크기·글꼴만 커지고 <c>CurrentPPI</c> 는 그대로다.
    ///   그래서 <c>Sc()</c> 만 쓰는 컨트롤은 <b>줌을 통째로 놓친다</b> — 글자만 커지고
    ///   행 높이·여백은 100% 로 남아 잘린다(갤러리 데모에서 라벨만 커졌다).
    ///   <para>여기에 줌을 누적해 <c>Sc()</c> 가 <b>DPI 와 줌을 함께</b> 반영하게 한다.
    ///   그러면 이미 <c>Sc()</c> 를 쓰는 컨트롤은 손대지 않아도 줌을 따라간다.</para>
    /// </remarks>
    property ZoomFactor: Single read FZoomFactor;
    /// <summary>글꼴이나 배율이 바뀌어 <b>글자에서 계산한 배치</b>가 무효가 됐음을 알린다.</summary>
    /// <remarks>
    ///   주의: <b>글자 폭으로 크기를 정해 두는 컨트롤은 이것을 재정의해야 한다.</b>
    ///   메뉴바·툴바처럼 항목 폭을 한 번 재서 캐시하는 컨트롤은, 나중에 글꼴이 커지면
    ///   <b>캐시된 폭 그대로 남아</b> 글자가 말줄임(…)으로 잘린다(「도움말(H)」→「도움말(…」).
    ///   짧은 캡션은 여백에 흡수돼 멀쩡해 보이므로
    ///   <b>긴 항목에서만</b> 드러나고, 그래서 원인을 배치가 아닌 곳에서 찾게 된다.
    ///   <para>기본 구현은 다시 그리기만 한다. 배치를 캐시하는 컨트롤은 무효화까지 한다.</para>
    /// </remarks>
    procedure MetricsChanged; virtual;
    procedure FontApplied; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>캔버스를 이 컨트롤의 배율·글꼴로 맞춘다(재기·그리기 공통).</summary>
    /// <remarks>
    ///   주의: <b>재는 경로와 그리는 경로가 같은 준비를 거쳐야 한다.</b> 그리기만 배율을
    ///   넣고 재기는 빠뜨리면 <b>잰 폭보다 그린 글자가 넓어져</b> 항목이 말줄임(…)으로
    ///   잘린다(「파일」→「파…」). 96DPI 에서는
    ///   양쪽이 우연히 같아 드러나지 않는다.
    ///   <para>그래서 준비를 이 한 곳에 두고 <c>BeginD2DPaint</c>·<c>InitD2D</c>·
    ///   <c>MeasureTextWidth</c> 가 모두 이것을 부른다 — 한쪽만 고치는 일이 생기지 않게.</para>
    /// </remarks>
    procedure PrepareCanvasFont;
    /// <summary>96DPI 기준 논리값을 이 컨트롤의 현재 배율로 올린다.</summary>
    /// <remarks>
    ///   주의: <b>그리기·배치·히트테스트가 모두 이것을 거쳐야 한다.</b> 한 곳만 스케일하면
    ///   눈에 보이는 자리와 클릭이 먹는 자리가 어긋나는데, 개발은 96DPI 에서 하므로
    ///   <b>드러나지 않는다</b> — 고배율에서만 나는 결함이다.
    ///   크기 상수는 96DPI 기준으로 두고 이름에 <c>_96</c> 을 붙여 "쓸 때 올린다"를
    ///   못박은 뒤, 쓰는 자리에서 이 함수를 통과시킨다.
    ///   주의: <b>글꼴 크기(pt)에는 쓰지 않는다</b> — VCL 이 폰트를 따로 스케일하므로
    ///   여기서 또 곱하면 두 번 커진다.
    /// </remarks>
    /// <param name="AValue">96DPI 기준 값.</param>
    /// <returns>현재 DPI 의 픽셀 값.</returns>
    function  Sc(AValue: Integer): Integer; overload;
    /// <summary>96DPI 기준 논리값을 현재 배율로 올린다(실수 — 선 두께·반경용).</summary>
    /// <param name="AValue">96DPI 기준 값.</param>
    /// <returns>현재 DPI 의 픽셀 값.</returns>
    function  Sc(AValue: Single): Single; overload;
    procedure ApplyLanguage; virtual;
    /// <summary>
    ///   D2D 페인트를 시작합니다.
    /// </summary>
    function BeginD2DPaint: Boolean;
    /// <summary>
    ///   D2D로 그리기. 서브클래스에서 오버라이드.
    /// </summary>
    /// <remarks>주의: 프레임을 <b>스스로</b> 열고(<c>BeginD2DPaint</c>) 닫아야(<c>D2D.EndDraw</c>) 한다.
    ///   새 컨트롤은 열고 닫기를 베이스가 해 주는 <see cref="DoPaintD2D"/> 를 쓴다.</remarks>
    procedure DoPaint; virtual;
    /// <summary>
    ///   그릴 내용 — <b>프레임은 베이스가 열고 닫는다</b>. <see cref="TCustomControl.DoPaintD2D"/> 와 같은 약속이다.
    /// </summary>
    /// <param name="ACanvas">이미 열린 D2D 캔버스(<see cref="D2D"/> 와 같다).</param>
    /// <remarks>주의: <c>Exit</c> 로 일찍 나가도 된다 — 닫기는 베이스의 <c>finally</c> 가 한다.</remarks>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); virtual;
    /// <summary>부모가 다시 그려지면 <c>Paint</c> 밖에서 Canvas 로 그린 것도 지워진다(델파이와 같다).</summary>
    procedure ParentInvalidated; override;
    /// <summary>
    ///   <see cref="DoPaintD2D"/> 를 재정의했으면 프레임을 열어 그것을 부르고 반드시 닫는다. 아니면 <see cref="DoPaint"/>.
    /// </summary>
    procedure Paint; override;
    /// <summary>
    ///   StyleClass + 상태로 해석된 스타일(미설정 필드는 호출부가 Theme 폴백).
    /// </summary>
    /// <param name="AState">조회할 컨트롤 상태.</param>
    /// <returns>캐스케이드 병합된 TResolvedStyle.</returns>
    function  ResolvedStyle(AState: TControlStyleState): TResolvedStyle;
    /// <summary>
    ///   스타일 폰트(이름/크기/Bold/Italic)를 D2D 캔버스에 적용합니다.
    ///   스타일이 폰트를 전혀 지정하지 않으면 아무 동작도 하지 않습니다(기존 폰트 유지).
    /// </summary>
    /// <param name="AStyle">호출부가 ResolvedStyle 로 1회 해석해 넘긴 스타일.</param>
    procedure StyleApplyFont(const AStyle: TResolvedStyle);
    /// <summary>
    ///   스타일 테두리(색/두께/모서리)를 그립니다. 색이 투명이면 그리지 않습니다.
    ///   미설정 색/두께/모서리는 ADef* 폴백으로 기존 Theme 렌더와 동일하게 유지합니다.
    /// </summary>
    /// <param name="ARect">테두리 사각형.</param>
    /// <param name="AStyle">해석된 스타일.</param>
    /// <param name="ADefColor">스타일 미설정 시 사용할 기본 테두리 색.</param>
    /// <param name="ADefWidth">스타일 미설정 시 사용할 기본 두께.</param>
    /// <param name="ADefRadius">스타일 미설정 시 사용할 기본 모서리 반지름.</param>
    procedure StyleDrawBorder(const ARect: TRect; const AStyle: TResolvedStyle; ADefColor: TColor; ADefWidth: Single = 1.0; ADefRadius: Integer = 0; ABorderStyle: TBorderLineStyle = blsSolid);
    /// <summary>
    ///   스타일 배경(색/모서리)으로 박스를 채웁니다. 색이 투명이면 채우지 않습니다.
    ///   미설정 색/모서리는 ADef* 폴백으로 기존 Theme 렌더와 동일하게 유지합니다.
    /// </summary>
    /// <param name="ARect">채울 사각형.</param>
    /// <param name="AStyle">해석된 스타일.</param>
    /// <param name="ADefBg">스타일 미설정 시 사용할 기본 배경색.</param>
    /// <param name="ADefRadius">스타일 미설정 시 사용할 기본 모서리 반지름.</param>
    procedure StyleFillBox(const ARect: TRect; const AStyle: TResolvedStyle; ADefBg: TColor; ADefRadius: Integer = 0);
    /// <summary>
    ///   이 컨트롤이 <b>실제로 칠하는</b> 배경색. 자식이 <see cref="ParentBgColor"/> 로 조회한다.
    /// </summary>
    /// <remarks>
    ///   주의: 기본 구현은 <c>Color</c> 다. 하지만 <c>Color</c> 를 놔둔 채 테마색을 직접 칠하는
    ///   컨테이너가 있다(예: <c>TScrollBox</c> 는 <c>Theme('bg')</c> 를 칠하면서 <c>Color</c> 는
    ///   VCL 기본값 그대로였다). 그런 부모 위에 둥근 컨트롤을 올리면 모서리 삼각형만 엉뚱한
    ///   색으로 메워져 <b>모서리가 각지고 거칠어 보인다</b>. 직접 칠하는 컨테이너는 이걸 override 한다.
    /// </remarks>
    /// <returns>실제 렌더에 쓰는 배경색.</returns>
    function PaintedBgColor: TColor; virtual;
    /// <summary>
    ///   부모(컨테이너) 배경색. 둥근모서리 컨트롤의 모서리 삼각형을 부모색으로
    ///   메워 흰 점이 비치는 D2D 아티팩트를 막는 데 사용. 없으면 Theme('bg').
    /// </summary>
    function ParentBgColor: TColor;
    /// <summary>
    ///   텍스트 색을 해석합니다. 색이 투명이면 ADraw=False(그리지 말 것).
    ///   미설정이면 ADefColor 폴백.
    /// </summary>
    /// <param name="AStyle">해석된 스타일.</param>
    /// <param name="ADefColor">스타일 미설정 시 사용할 기본 텍스트 색.</param>
    /// <param name="ADraw">그려야 하면 True, 투명이면 False.</param>
    /// <returns>사용할 텍스트 색(ADraw=False 면 무의미).</returns>
    function  StyleTextColor(const AStyle: TResolvedStyle; ADefColor: TColor; out ADraw: Boolean): TColor;
    procedure ThemeChanged; virtual;

    /// <summary>
    ///   D2D 캔버스. BeginD2DPaint 후 사용.
    /// </summary>
    property D2D: TD2DCanvas read FD2DCanvas;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary><see cref="ThemeChanged"/>를 호출해 현재 테마로 다시 그리도록 한다.</summary>
    procedure ApplyTheme; virtual;
    /// <summary>현재 글꼴과 DPI로 텍스트의 D2D 픽셀 너비를 잰다.</summary>
    /// <returns>픽셀 너비. 빈 문자열이거나 컨트롤이 파괴 중이면 0.</returns>
    function  MeasureTextWidth(const AText: string): Integer;

    /// <summary>표시할 글자를 이 컨트롤의 제자리에 넣는다.</summary>
    /// <param name="AValue">넣을 글자.</param>
    /// <returns>이 컨트롤이 글자를 받으면 True. <b>재정의하지 않았으면 False</b>.</returns>
    /// <remarks>
    ///   주의: <see cref="Vcl.Controls.TCustomControl.SetDisplayText"/> 와 같은 계약이다. 두 벌인
    ///   까닭은 뿌리가 둘이기 때문이다 — 이쪽은 <c>TCustomWinControl</c> 계열(라벨 등),
    ///   저쪽은 <c>TCustomWinControl</c> 계열이라 공통 조상이 <c>TControl</c> 뿐이다.
    /// </remarks>
    function SetDisplayText(const AValue: string): Boolean; virtual;

    /// <summary>
    ///   IUIAAutomationId 구현 — UIA 프로바이더가 AutomationId 속성 값으로 조회한다.
    ///   빈 문자열을 반환하면 프로바이더가 컴포넌트 <c>Name</c> 으로 폴백한다.
    /// </summary>
    /// <returns><see cref="AutomationId"/> 프로퍼티 값(미지정이면 빈 문자열).</returns>
    function UIAAutomationId: string;
  published
    // IDE 폼 디자이너 노출 — 그래픽 컨트롤 공통 (HWND 없음 → TabOrder/Key 이벤트 제외).
    /// <summary>
    ///   UI 자동화(UIA)에서 이 컨트롤을 지목할 안정적 식별자. 비워 두면 컴포넌트 <c>Name</c> 이
    ///   자동으로 쓰인다(윈도우드 컨트롤과 동일 규칙 — <see cref="TCustomControl.AutomationId"/>).
    ///   <b>단, 그래픽 컨트롤은 HWND 가 없어 OS 가 스스로 발견하지 못한다</b> — 부모가 SC 컨트롤
    ///   (프로바이더 보유)일 때만 그 프래그먼트로 UIA 트리에 나타난다. 폼에 직접 얹은 라벨은
    ///   노출되지 않으므로, 자동화 대상이면 SC 패널·카드 등의 컨테이너 안에 둔다.
    /// </summary>
    property AutomationId: string read FAutomationId write FAutomationId;

    /// <summary>
    ///   CSS 스타일 클래스(공백 구분 다중). 변경 시 다시 그립니다. 폼 파일(.form)이 읽을 수 있도록 published 다 —
    ///   public 이면 파일의 <c>StyleClass = "..."</c> 가 조용히 무시된다.
    /// </summary>
    property StyleClass: string read FStyleClass write SetStyleClass;

    /// <summary>True 면 csOpaque 를 제거해 부모가 비쳐 보인다(TLabel 식). 서브클래스가 배경 fill 시 확인.</summary>
    property Transparent: Boolean read FTransparent write SetTransparent default False;

    /// <summary>
    ///   이 컨트롤이 <b>테마 색을 따를지</b>. 기본 True.
    ///   자세한 계약은 <see cref="TCustomControl.UseTheme"/> 를 보십시오.
    /// </summary>
    property UseTheme: Boolean read FUseTheme write SetUseTheme default True;
    property Align;
    { 델파이처럼 모든 컨트롤이 폼 파일에 적을 수 있다(여백은 기본 3, AlignWithMargins 가 켜져야 쓰인다) }

    property AlignWithMargins;
    property Margins;
    property Anchors;
    property Constraints;
    property Enabled;
    /// <summary>
    ///   글꼴. 기본은 SC 화면 글꼴(언어의 <c>system.font</c>, 9pt) — 그대로면 <c>.dfm</c> 에 쓰지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: 쓰지 않으므로 다른 언어로 띄우면 그 언어의 화면 글꼴을 따른다. 글꼴을 바꾸면 그 값이 저장된다.
    /// </remarks>
    property Font stored IsSCFontStored;
    property Hint;
    /// <summary>부모 글꼴을 따를지. 기본 False — SC 컨트롤은 SC 화면 글꼴로 태어난다(그래서 False 는 저장하지 않는다).</summary>
    property ParentFont default False;
    property ParentShowHint;
    /// <summary>
    ///   우클릭·Shift+F10·앱 키로 띄울 메뉴(<see cref="IControlContextMenu"/> 를 구현한 컴포넌트, 보통 <c>TPopupMenu</c>).
    /// </summary>
    /// <remarks>
    ///   <para><c>OnContextPopup</c> 이 Handled 로 끝내면 띄우지 않는다.</para>
    ///   <para>주의: 스스로 우클릭 메뉴를 띄우는 컨트롤(<c>TNavView</c> 항목·<c>TPageControl</c> 탭)에는 걸지 않는다 —
    ///   그 컨트롤의 메뉴와 겹쳐 뜬다. <c>TRibbon</c> 은 이 메뉴가 걸려 있으면 자기 메뉴를 띄우지 않는다.</para>
    ///   <para>주의: 이 메뉴 항목의 <c>Shortcut</c> 은 포커스가 이 컨트롤(또는 그 자손)에 있을 때만 키로 실행된다.</para>
    /// </remarks>
    property PopupMenu;
    property ShowHint;
    property Visible;

    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
  end;

  /// <summary>
  ///   보더를 갖는 SC 윈도우 컨트롤 베이스. TBorder(테마·스타일시트 연동) + DrawBorder + 자식 인셋.
  ///   보더가 필요한 컨트롤(컨테이너·카드·버튼류)이 상속한다. DrawBorder 는 각 컨트롤의 Paint 에서
  ///   BeginDraw 컨텍스트 내에 호출한다(자동 렌더 아님 — SC 컨트롤은 Paint 를 완전 재정의하므로).
  /// </summary>
  TBorderedControl = class(TCustomControl)
  strict private
    FBorder: TBorder;
    FBorderEdges: TBorderEdges;
    FRoundRgnApplied: Boolean;
    FChildRgnHandles: TArray<HWND>;
    procedure BorderChanged(ASender: TObject);
    procedure SetBorder(const AValue: TBorder);
    procedure SetBorderEdges(const AValue: TBorderEdges);
    /// <summary>
    ///   둥근 테두리면 창 영역(window region)을 라운드 사각으로 잘라 <b>자식까지</b> 클리핑한다.
    ///   각진 테두리로 돌아가면 우리가 걸었던 영역만 해제한다.
    /// </summary>
    /// <remarks>
    ///   주의: 자식 인셋으로는 이 문제를 못 푼다. alClient/alTop 자식은 모서리 곡선을 덮고,
    ///   WS_CLIPCHILDREN 이라 부모가 그 위를 다시 그리지 못한다. 그렇다고 자식을 반지름만큼
    ///   물리면 <b>네 변 전체</b>에 부모 배경 띠가 생겨 테두리 안쪽에 선이 하나 더 있는 것처럼
    ///   보인다(실제로 그렇게 만들어 놓고 한 번 헛돌았다). 영역으로 자르면 자식은 제자리에
    ///   두고 모서리만 없앨 수 있다 — Vcl.Toast·Vcl.HintWindow 가 쓰는 방식과 같다.
    /// </remarks>
    procedure UpdateRoundRegion;
    /// <summary>
    ///   둥근 테두리면 각 자식 창을 <b>안쪽 라운드</b>(테두리 두께만큼 줄인 라운드 사각)로
    ///   잘라, 자식이 모서리의 곡선 스트로크를 덮지 못하게 한다.
    /// </summary>
    /// <remarks>
    ///   주의: 자식 <b>사각형</b>을 물리는 것과 다르다. 사각 인셋은 곧은 변까지 물려 안쪽에 띠를
    ///   만들지만, 영역 클리핑은 모서리에서만 잘라낸다 — 변에서는 자식이 테두리 바로 안까지
    ///   그대로 온다.
    /// </remarks>
    procedure UpdateChildRegions;
  strict protected
    procedure AdjustClientRect(var Rect: TRect); override;
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    procedure CreateWnd; override;
    procedure Resize; override;
    /// <summary>
    ///   둥근 모서리를 <b>창 영역</b>(<c>SetWindowRgn</c>)으로도 잘라낼지.
    /// </summary>
    /// <remarks>
    ///   주의: <b>창 영역은 안티에일리어싱이 되지 않는다</b> — 1비트 마스크라 모서리가 계단이
    ///   된다. D2D 가 매끈하게 그려 놓아도 그 위를 각지게 잘라내므로, 둥근 모서리가
    ///   거칠어 보이는 원인이 대개 이것이다.
    ///   <para>주의: <b>그래도 기본은 True 다.</b> 영역을 끄면 반지름 바깥의 모서리 삼각형에
    ///   <b>컨트롤 자신의 배경색</b>이 남는다 — 부모색으로 먼저 지우는 컨트롤만 꺼도 된다
    ///   (<c>TCustomContainer.DrawContainerFrame</c> 이 <c>Clear(ParentBgColor)</c> 로
    ///   그렇게 한다). 그 준비가 없는 컨트롤에서 끄면 모서리에 엉뚱한 색이 남는다.</para>
    ///   <para>주의: 자식 창 클리핑(<c>UpdateChildRegions</c>)은 <b>이것과 별개</b>다. 자식이
    ///   「창」이면 부모가 그 위에 그릴 수 없어 영역 말고는 길이 없다.</para>
    /// </remarks>
    function  UseRoundRegion: Boolean; virtual;
    /// <summary>유효 보더 두께(px, DPI 스케일). 자식 인셋(AdjustClientRect)용.</summary>
    function  BorderThickness: Integer; virtual;
    /// <summary>Border 를 ClientRect 에 그린다. 스타일시트+테마 캐스케이드(StyleDrawBorder 재사용). 하위 override 가능.</summary>
    procedure DrawBorder(AState: TControlStyleState = ssNormal); virtual;
    /// <summary>
    ///   <see cref="BorderEdges"/> 에 지정된 가장자리만 직선으로 그린다(모서리 반경 무관).
    ///   색·두께는 <b>이미 해석된 값</b>을 받는다 — 스타일시트 캐스케이드가 필요한 하위
    ///   (컨테이너)는 자기 해석 결과를 넘기고, 그렇지 않은 컨트롤은
    ///   <see cref="DrawBorderEdges"/> 를 쓴다.
    /// </summary>
    /// <param name="AColor">해석 완료된 선 색.</param>
    /// <param name="AWidth">해석 완료된 선 두께(px).</param>
    procedure DrawBorderEdgeLines(const AColor: TColor; AWidth: Single);
    /// <summary>
    ///   <see cref="BorderEdges"/> 를 <c>Border.Color</c>(clNone 이면 <c>Theme('border')</c>)와
    ///   <c>Border.Width</c> 로 그린다. 스타일시트 캐스케이드가 필요 없는 컨트롤용 편의 메서드.
    /// </summary>
    procedure DrawBorderEdges;
    /// <summary>이 컨트롤에 <b>지금 보이는 테두리가 있는가</b>.</summary>
    /// <remarks>
    ///   <see cref="Border"/> 가 켜져 있고 <c>blsNone</c> 이 아니거나,
    ///   <see cref="BorderEdges"/> 로 한 변이라도 긋고 있으면 참입니다.
    ///   <para>주의: <see cref="DrawFocusBorder"/> 의 판단 근거입니다. 하위가 자기 사정으로
    ///    달리 판단해야 하면 재정의하십시오.</para>
    /// </remarks>
    function  HasVisibleBorder: Boolean; virtual;
    /// <summary>
    ///   컨트롤 <b>둘레</b>에 포커스 점선을 그립니다 — 테두리가 없으면 아무 일도 하지 않습니다.
    /// </summary>
    /// <param name="ARect">점선을 그릴 사각(보통 <c>ClientRect</c> 를 조금 물린 것).</param>
    /// <param name="AColor">점선 색.</param>
    /// <param name="AAlpha">불투명도.</param>
    /// <remarks>
    ///   주의: <b>테두리가 없으면 포커스 테두리도 그리지 않습니다</b>.
    ///    포커스 점선은 컨트롤의 <b>윤곽을 따라</b> 그려지므로, 평소 테두리가 없는 컨트롤에서는
    ///    「없던 상자가 갑자기 생긴」 것으로 읽힙니다(표를 둘러싼 또 하나의 테두리처럼 보입니다).
    ///   <para>주의: <b>대가를 알고 쓰십시오</b>: 테두리를 끈 컨트롤은 탭으로 들어와도 화면이
    ///    달라지지 않습니다. 키보드 표시가 꼭 필요하면 둘레가 아닌 <b>안쪽 표시</b>(항목 강조·
    ///    커서)를 쓰십시오 — 목록·표가 원래 그렇게 합니다.</para>
    ///   <para>주의: 항목·셀·단추 <b>하나</b>를 두르는 포커스 표시는 이 규칙과 무관합니다. 그것은
    ///    컨트롤의 윤곽이 아니라 「지금 이것」을 가리키는 것이라 <c>D2D.DrawFocusRect</c> 를
    ///    그대로 부릅니다.</para>
    /// </remarks>
    procedure DrawFocusBorder(const ARect: TRect; AColor: TColor; AAlpha: Single = 0.55);
  protected
    function  GetBorderStyle: TBorderStyle;
    procedure SetBorderStyle(AValue: TBorderStyle);
    /// <summary>
    ///   델파이의 <c>BorderStyle</c>(<c>bsNone</c>·<c>bsSingle</c>) — <c>Border.Visible</c> 의 다른 얼굴이다.
    ///   패널·목록·리스트 뷰처럼 델파이에 이 속성이 있는 컨트롤을 옮긴 코드가 다시 공개한다(<c>property BorderStyle;</c>).
    /// </summary>
    /// <remarks>값의 주인은 <c>Border.Visible</c> 이라 폼 파일에는 그쪽만 쓴다.</remarks>
    property BorderStyle: TBorderStyle read GetBorderStyle write SetBorderStyle stored False;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    /// <summary>보더 설정(표시/모양/굵기/색/모서리). 테마·스타일시트 연동.</summary>
    property Border: TBorder read FBorder write SetBorder;
    /// <summary>
    ///   개별로 켤 가장자리 집합(기본 빈 집합 = 사용 안 함). <see cref="Border"/> 의 전체
    ///   테두리와 <b>직교</b>한다 — 예: 툴바 하단에만 선을 두려면 <c>Border.Visible := False</c> 로
    ///   두고 <c>BorderEdges := [beBottom]</c>. 모서리 반경은 적용되지 않는다(단변 직선).
    /// </summary>
    property BorderEdges: TBorderEdges read FBorderEdges write SetBorderEdges default [];
  end;

  /// <summary>
  ///   보더를 갖는 SC 그래픽 컨트롤 베이스(HWND 없음). TBorder + DrawBorder.
  ///   자식을 담지 않으므로 ClientRect 인셋은 없다. Transparent(TGraphicControl) 로 부모 투과 지원.
  /// </summary>
  TBorderedGraphicControl = class(TGraphicControl)
  strict private
    FBorder: TBorder;
    procedure BorderChanged(ASender: TObject);
    procedure SetBorder(const AValue: TBorder);
  strict protected
    /// <summary>Border 를 ClientRect 에 그린다. 스타일시트+테마 캐스케이드. 하위 override 가능.</summary>
    procedure DrawBorder(AState: TControlStyleState = ssNormal); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    /// <summary>보더 설정(표시/모양/굵기/색/모서리). 테마·스타일시트 연동.</summary>
    property Border: TBorder read FBorder write SetBorder;
  end;

const
  /// <summary>
  ///   가장자리 히트 테스트 영역 크기 (픽셀)
  /// </summary>
  CResizeHitZone = 4;

  /// <summary>
  ///   <b>컬럼 머리글</b> 표준 높이(96DPI 논리 px). 데이터 행 위에 얹히는 열 머리글 띠 전용입니다.
  /// </summary>
  /// <remarks>
  ///   적용: <c>TGrid</c>(및 <c>TTreeList</c>) · <c>TListView</c> · <c>TListBox</c>.
  ///
  ///   주의: 값을 여기 한 곳에 둔다. 컨트롤마다 상수를 따로 가지면 나란히 놓았을 때
  ///   2px 씩 어긋난다.
  ///
  ///   주의: <b>패널 제목 헤더는 이 값이 아니라</b> <see cref="PANEL_HEADER_HEIGHT"/> 를 쓴다 —
  ///   머리글 띠는 행과 같은 밀도여야 하고, 제목 헤더는 아이콘·검색창을 담아야 해서 성격이 다르다.
  ///
  ///   주의: <b>일부러 맞추지 않은 것</b> — <c>TCustomTreeView</c> 30(검색 상자를 담는 스트립이라
  ///   입력 컨트롤 높이에 종속) · <c>TLogViewer</c>(줄 높이 종속).
  /// </remarks>
  HEADER_HEIGHT = 26;

  /// <summary>
  ///   <b>패널 제목 헤더</b> 표준 높이(96DPI 논리 px). 컨트롤 위쪽에 제목·아이콘·검색창을 담는
  ///   캡션 띠의 공통 기본값입니다. 서로 다른 컨트롤을 나란히 놓아도 헤더 밑선이 한 줄로 맞습니다.
  /// </summary>
  /// <remarks>
  ///   적용: <c>TNavView</c> · <c>TContentPanel</c>(제목 바) ·
  ///   <c>TAccordion</c> · <c>TSplitPanel</c> · <c>TDockPanel</c> 캡션.
  ///
  ///   주의: 40 인 이유 — <c>TNavView</c> 헤더에 들어가는 검색창(28px)이 상하 6px 여백으로 딱 맞고,
  ///   <c>TContentPanel</c> 이 폰트 기준으로 자동 계산하던 높이(12+글자높이+12 ≈ 39)와도
  ///   거의 같아 기존 화면의 시각 변화가 가장 작다.
  /// </remarks>
  PANEL_HEADER_HEIGHT = 40;

  /// <summary>
  ///   입력 컨트롤 오른쪽에 붙는 <b>인라인 스핀/드롭다운 버튼</b> 폭의 하한·상한(96DPI 논리 px).
  ///   폭은 컨트롤 높이의 절반을 기준으로 하되 이 범위로 클램프합니다.
  /// </summary>
  /// <remarks>
  ///   적용: <c>TSpinEdit</c> · <c>TDateTimePicker</c>.
  ///
  ///   주의: 하한이 필요한 이유 — 흔한 높이(26)에서 절반은 13px 이라 화살표가 좌우 여백 없이 답답하다.
  ///   주의: 상한이 필요한 이유 — 높이가 큰 컨트롤에서 버튼만 과도하게 넓어진다.
  ///   주의: 값을 여기 한 곳에 둔다. 컨트롤마다 따로 두면 나란히 놓았을 때 버튼 폭이 어긋난다
  ///   (DateTimePicker 가 고정 20px 을 쓰던 시절 SpinEdit(16)과 4px 씩 달랐다).
  /// </remarks>
  SPIN_BUTTON_MIN_W = 16;
  SPIN_BUTTON_MAX_W = 22;

/// <summary>
///   보더 스타일별 D2D 렌더 헬퍼. 지정한 사각형(ARect)에 ABorderStyle 에 맞춰 테두리를 그립니다.
///   TCustomControl/TGraphicControl 뿐 아니라 자체 프레임을 그리는 컨트롤이
///   공유합니다.
/// </summary>
/// <param name="AD2D">렌더 대상 D2D 캔버스. nil 이면 아무 동작도 하지 않습니다.</param>
/// <param name="ARect">테두리를 그릴 사각 영역.</param>
/// <param name="ABorderStyle">보더 렌더 스타일(blsNone 은 그리지 않음).</param>
/// <param name="AColor">이미 해석·폴백 처리된 테두리 색.</param>
/// <param name="AWidth">테두리 두께(px, DPI 스케일 완료).</param>
/// <param name="ARadius">모서리 반경(px, DPI 스케일 완료). 0 이면 각진 사각형.</param>
/// <param name="APPI">현재 DPI. 논리 메트릭(파선 간격·이중선 간격·악센트바 폭 등) 스케일에 사용.</param>
/// <param name="AFocused">포커스/활성 상태 여부. blsFocusAccent 판정에 사용.</param>
/// <param name="AAlpha">테두리 외곽선 알파(0.0~1.0). 기본 1.0. 카드 기본 외형은 0.5 로 그린다.</param>
procedure RenderBorderStyle(AD2D: TD2DCanvas; const ARect: TRect; ABorderStyle: TBorderLineStyle;
  AColor: TColor; AWidth: Single; ARadius: Integer; APPI: Integer; AFocused: Boolean; AAlpha: Single = 1.0);

/// <summary>
///   단축키 문자열(<c>'Ctrl+Shift+S'</c>)을 <b>키 캡</b>으로 그린다. 그린 너비를 돌려준다.
/// </summary>
/// <remarks>
///   주의: <b>단축키를 보여 주는 자리는 전부 이것을 쓴다</b> — 메뉴·핫키 편집 칸·설정 콤보가
///   제각각 그리면 사용자가 <b>같은 것으로 못 읽는다</b>. 캡 자체는
///   <c>TD2DCanvas.DrawKbdCap</c> 한 곳이 그리고, 이 함수는 <b>색만</b> 정한다 —
///   캔버스는 테마를 모르므로 그 결정이 갈 곳이 없었고, 그래서 부르는 쪽마다 같은 식이
///   복사돼 있었다.
///   <para>주의: <b>바닥색은 부르는 쪽이 준다</b>(<paramref name="ABaseColor"/>) — 캡이 얹히는
///   면은 자리마다 다르다(메뉴는 팝업 배경, 편집 칸은 입력칸 색). 그 면을 기준으로 밝기를
///   틀어야 <b>어느 테마에서도 도드라진다</b>.</para>
/// </remarks>
/// <param name="AD2D">렌더 대상 D2D 캔버스.</param>
/// <param name="AX">왼쪽 좌표(px).</param>
/// <param name="AY">위쪽 좌표(px). 세로 가운데를 맞추려면 <c>AD2D.KbdCapHeight</c> 로 뺀다.</param>
/// <param name="AShortcut">단축키 문자열. <c>'+'</c> 로 갈라 캡 하나씩 그린다. 비면 아무것도 안 그린다.</param>
/// <param name="ABaseColor">캡이 얹히는 면의 색 — 여기서 캡 배경을 뽑는다.</param>
/// <param name="ATextColor">글자색. <c>clNone</c>(기본)이면 <c>Theme('text')</c>.</param>
/// <param name="AHeight">캡 높이(px). <b>0(기본)이면 표준 높이</b>(<c>AD2D.KbdCapHeight</c>).
///   주의: 줄 높이에 맞춰야 하는 자리(편집기 거터의 북마크 표식)에서만 값을 준다 — 까닭은
///   <see cref="TD2DCanvas.DrawKbdCap"/> 의 같은 인자 설명에 있다.</param>
/// <returns>그린 전체 너비(px). 빈 문자열이면 0.</returns>
function DrawShortcutText(AD2D: TD2DCanvas; AX, AY: Integer; const AShortcut: string;
  ABaseColor: TColor; ATextColor: TColor = clNone; AHeight: Integer = 0): Integer;

/// <summary>
///   AParent의 모든 자식 컨트롤에 테마를 적용합니다.
/// </summary>
/// <param name="AParent">
///   대상 부모 컨트롤
/// </param>
procedure ApplyThemeTo(AParent: TWinControl);

/// <summary>
///   AParent의 모든 자식 컨트롤에 언어를 적용합니다.
/// </summary>
/// <param name="AParent">
///   대상 부모 컨트롤
/// </param>
procedure ApplyLanguageTo(AParent: TWinControl);

/// <summary>
///   컨트롤에 포커스를 준다. <b>포커스를 받을 수 없는 상태면 조용히 넘어간다.</b>
/// </summary>
/// <param name="AControl">대상 컨트롤. <c>nil</c> 이면 아무 일도 하지 않는다.</param>
/// <returns>실제로 포커스를 주었으면 True.</returns>
/// <remarks>
///   주의: VCL <c>TWinControl.SetFocus</c> 는 숨김·비활성·부모 폼 없음 같은 상황에서
///   <c>EInvalidOperation('Cannot focus a disabled or invisible window')</c> 를 던진다.
///   포커스는 <b>편의 동작</b>이라 실패가 예외일 이유가 없다 — 못 주면 안 주면 된다.
///   <para>SC 컨트롤은 <c>SetFocus</c> 자체가 이미 조용하므로 이 함수가 필요 없다.
///   표준 VCL 컨트롤이나 타입을 모르는 <c>TWinControl</c> 참조에 쓴다.</para>
///   <code>
///   if not FocusIfPossible(FEdit) then
///     TLog.Instance.Debug('편집기가 아직 보이지 않아 포커스를 건너뛴다', 'UI');
///   </code>
/// </remarks>
function FocusIfPossible(AControl: TWinControl): Boolean;

/// <summary>경로·URL 을 <b>가운데를 생략</b>해 주어진 폭에 맞춘다.</summary>
/// <param name="AD2D">글자 폭을 잴 캔버스. 그릴 때와 <b>같은 폰트</b>여야 한다.</param>
/// <param name="AText">줄일 문자열.</param>
/// <param name="AMaxWidth">허용 폭(px).</param>
/// <returns>
///   줄인 문자열(<c>C:\a…\note.txt</c> 꼴). <b>가운데 생략이 뜻이 없으면 빈 문자열</b> —
///   그때는 부르는 쪽이 평소의 뒤쪽 말줄임으로 물러난다.
/// </returns>
/// <remarks>
///   주의: <b>끝이 중요한 문자열을 위한 것</b>이다. 뒤쪽을 줄이는 평범한 말줄임은 정작 봐야 할
///   파일명을 지운다 — 경로가 길어서 줄이는 것인데 결과가 「<c>C:\Users\long\pa…</c>」 면
///   아무것도 가려 주지 못한다.
///   <para>구분자(<c>\</c> <c>/</c>)가 없거나 마지막 조각조차 안 들어가면 빈 문자열을
///   돌려준다 — 가운데를 자를 근거가 없는 경우다.</para>
/// </remarks>
function ShortenPathText(AD2D: TD2DCanvas; const AText: string;
  AMaxWidth: Integer): string;

/// <summary>컨트롤 종류를 모르는 채 표시 글자를 넣는다.</summary>
/// <param name="AControl">글자를 받을 컨트롤.</param>
/// <param name="AText">넣을 글자. <b>빈 문자열이면 아무 일도 하지 않는다</b>.</param>
/// <exception cref="EControlError">
///   글자를 넘겼는데 그 컨트롤이 <c>SetDisplayText</c> 를 재정의하지 않은 경우.
/// </exception>
/// <remarks>
///   주의: <see cref="TCustomControl.SetDisplayText"/> 로 넘긴다. 두 뿌리
///   (<c>TCustomControl</c>·<c>TGraphicControl</c>)를 여기서 한 번만 가른다 —
///   부르는 쪽마다 <c>is</c> 검사를 적지 않기 위해서다.
///
///   주의: <b>넣지 못하면 조용히 넘어가지 않고 예외를 낸다.</b> 「글자를 넘겼는데 화면이
///   비어 있는」 상태는 컴파일도 게이트도 잡지 못하고, 폼을 띄워 눈으로 봐야만 드러난다.
/// </remarks>
procedure ApplyDisplayText(AControl: TControl; const AText: string);

/// <summary>
///   왼쪽 정렬과 오른쪽 정렬을 서로 바꾼다. 가운데 정렬은 그대로다(델파이의 이름과 동작).
/// </summary>
/// <remarks>오른쪽에서 왼쪽으로 읽는 컨트롤(<c>UseRightToLeftAlignment</c>)이 글자를 그리기 전에 부른다.</remarks>
/// <param name="Alignment">바꿀 정렬.</param>
procedure ChangeBiDiModeAlignment(var Alignment: TAlignment);
{ What ADraw paints with GDI on ACanvas, put onto a Direct2D frame: ARect of the control, in the control's coordinates
  and at the frame's own resolution. ATransparent False: ADraw covers all of ARect. True: GDI knows no transparency, so
  ADraw runs twice, on black and on white - where the two are the same it covered, where they are black and white it drew
  nothing, and between them are the smoothed edges of the letters. }
procedure DrawGdiOnFrame(const ATarget: ID2D1RenderTarget; ACanvas: Vcl.Graphics.TCanvas; const ARect: TRect;
  ATransparent: Boolean; const ADraw: TProc);
{ the function ACode leads to, past the jump stubs of another package: to see whether a class overrides a method }
function RealCodeAddress(ACode: Pointer): Pointer;

/// <summary>96DPI 기준 논리값을 주어진 배율(PPI)로 올린다.</summary>
/// <remarks>
///   주의: <b>조상이 없는 자리를 위한 것</b>이다. <see cref="TCustomControl.Sc"/> 나
///   <c>TCustomForm.Sc</c> 를 상속받는 곳은 그쪽을 쓴다 — 배율을 스스로 알기 때문이다.
///   <c>TWinForm</c> 파생처럼 SC 베이스를 타지 않는 창, 또는 PPI 를 인자로 받아 도는
///   유틸 함수가 이것을 쓴다.
///   <para>주의: 같은 식이 여기저기 복사되는 것을 막으려고 둔다 — 유닛마다 <c>Px</c> 같은
///   이름으로 다시 만들지 않는다.</para>
/// </remarks>
/// <param name="AValue">96DPI 기준 논리값.</param>
/// <param name="APPI">목표 배율. 보통 컨트롤의 <c>CurrentPPI</c>.</param>
/// <returns>그 배율의 픽셀 값.</returns>
function ScaleToPPI(AValue: Integer; APPI: Integer): Integer; overload;
/// <summary>96DPI 기준 논리값을 주어진 배율로 올린다(실수 — 선 두께·반경용).</summary>
/// <remarks>주의: <see cref="ScaleToPPI"/> 의 정수판과 같은 규칙이다.</remarks>
/// <param name="AValue">96DPI 기준 논리값.</param>
/// <param name="APPI">목표 배율.</param>
/// <returns>그 배율의 픽셀 값.</returns>
function ScaleToPPI(AValue: Single; APPI: Integer): Single; overload;

var
  /// <summary>
  ///   새로 만들어지는 컨트롤의 <c>AnimateStateChanges</c> 기본값.
  /// </summary>
  /// <remarks>
  ///   앱 전체에서 상태 전환을 끄려면 폼을 만들기 전에 False 로 두면 된다.
  ///   주의: 이미 만들어진 컨트롤에는 영향이 없다(생성 시점에 한 번 읽는다).
  /// </remarks>
  AnimateStateChangesDefault: Boolean = True;

  /// <summary>
  ///   SC 컨트롤을 창 렌더타깃(HWND)으로 그릴지. 기본 <c>True</c>(<c>USE_COMPOSITED</c> 빌드는 False).
  /// </summary>
  /// <remarks>
  ///   DC 렌더타깃은 그릴 때마다 BeginDraw ≈1.5ms + EndDraw ≈1ms 를 고정으로 낸다 — 창 렌더타깃은
  ///   그 고정비가 거의 없다(TListBox 그리기 2.8~3.4ms 대 0.6~0.7ms).
  ///   <para>창 없는 자식(라벨 등)을 품은 컨테이너는 켜져 있어도 DC 렌더타깃 + 더블 버퍼로 남는다
  ///   (<see cref="TCustomControl.WantsHwndCanvas"/>). 디자이너에서도 DC 다.</para>
  ///   <para>주의: <b>끄는 것이 맞는 경우</b>: 컨트롤을 VCL <c>PaintTo</c>·<c>WM_PRINTCLIENT</c> 로
  ///   비트맵에 떠 내는 코드가 있을 때(빈 그림이 된다 — <c>TD2DBitmapCanvas</c> 로 그릴 것),
  ///   <c>USE_COMPOSITED</c>(폼의 <c>WS_EX_COMPOSITED</c>)를 켠 빌드.
  ///   <c>PrintWindow(PW_RENDERFULLCONTENT)</c> 캡처는 정상이다.</para>
  ///   <para>폼을 만들기 전에 정한다. 이미 그려진 컨트롤은 다음 그리기에서 옮겨 간다.</para>
  /// </remarks>
  UseHwndRenderTarget: Boolean = {$IFDEF USE_COMPOSITED}False{$ELSE}True{$ENDIF};

  /// <summary>상태 전환에 쓸 시간(밀리초).</summary>
  /// <remarks>짧아야 한다 — 길면 반응이 굼떠 보인다. 120~180ms 가 무난하다.</remarks>
  StateFadeMs: Integer = 140;

  /// <summary>
  ///   상태에서 <b>빠져나올 때</b> 쓸 시간(밀리초). 음수(기본)면 <see cref="StateFadeMs"/> 와 같습니다.
  /// </summary>
  /// <remarks>
  ///   들어올 때는 즉각적이고 나갈 때는 여운이 남는 편이 자연스럽다 — 마우스를 올리면
  ///   바로 반응해야 하지만, 지나쳐 간 자리는 천천히 식어도 거슬리지 않는다.
  ///   주의: 상태쌍마다 더 세밀하게 나누려면 <c>TCustomControl.StateTransitionMs</c> 를 재정의한다.
  /// </remarks>
  StateFadeOutMs: Integer = -1;

  /// <summary>팝업·드롭다운이 나타날 때 쓸 페이드 시간(밀리초). 0 이면 즉시 나타납니다.</summary>
  /// <remarks>
  ///   주의: 상태 전환보다도 짧아야 한다 — 목록을 열었는데 내용이 늦게 보이면 굼떠 보인다.
  ///   사라질 때는 페이드하지 않는다: 팝업은 보통 "고르고 닫는" 흐름이라, 고른 뒤에도
  ///   창이 남아 있으면 다음 화면 갱신과 겹쳐 오히려 지저분하다.
  /// </remarks>
  PopupFadeMs: Integer = 110;

/// <summary>
///   팝업 창을 투명한 상태에서 불투명으로 띄웁니다. <c>Show</c> <b>직전</b>에 부릅니다.
/// </summary>
/// <param name="AForm">띄울 창.</param>
/// <remarks>
///   <para>알파를 0 으로 낮춰 두기만 한다 — 실제로 올리는 것은 <see cref="FadeInPopupRun"/>
///   가 하며, 그 사이에 <c>Show</c> 를 부르면 된다. 두 단계로 나눈 것은 창이 보이기 <b>전에</b>
///   투명해져 있어야 첫 프레임이 번쩍이지 않기 때문이다.</para>
///
///   <para><see cref="PopupFadeMs"/> 가 0 이거나 애니메이션이 꺼져 있으면 아무 일도 하지 않는다.</para>
/// </remarks>
procedure FadeInPopupPrepare(AForm: TCustomWinForm);

/// <summary>준비해 둔 팝업 창의 페이드를 시작합니다. <c>Show</c> <b>직후</b>에 부릅니다.</summary>
/// <param name="AForm">띄운 창.</param>
procedure FadeInPopupRun(AForm: TCustomWinForm);

/// <summary>
///   팝업 창의 소유자를 <b>연 순간 앞에 있던 같은 프로세스의 창</b>으로 바꿉니다. <c>Show</c> <b>직전</b>에 부릅니다.
/// </summary>
/// <param name="AForm">띄울 팝업 창.</param>
/// <param name="AForeground">열기 직전의 포그라운드 창(<c>GetForegroundWindow</c>). 다른 프로세스·0 이면 아무것도 하지 않는다.</param>
/// <remarks>
///   주의: VCL 은 소유자를 정하지 않은 폼을 <b>메인 폼</b> 소유로 만든다(MainFormOnTaskbar). 팝업을 띄우고
///   <c>SetForegroundWindow</c> 로 활성화하면 Windows 가 소유자인 메인 폼까지 앞으로 올려, 메인 폼에 딸리지
///   않은 창(독립 최상위 창)에서 콤보·메뉴를 열면 <b>메인 폼이 그 창을 덮는다</b>.
///   연 창을 소유자로 두면 그 창 위에서만 뜬다. 메뉴 안의 하위 메뉴는 앞의 팝업이 소유자가 된다.
/// </remarks>
procedure AttachPopupOwner(AForm: TCustomWinForm; AForeground: HWND);

type
  /// <summary>
  ///   창 테두리에서 마우스 리사이즈를 받을 밴드 폭(px)을 돌려주는 훅.
  /// </summary>
  /// <param name="AForm">검사할 폼.</param>
  /// <returns>밴드 폭(px). 0 이면 이 폼은 대상이 아니다(최대화 상태·일반 폼 등).</returns>
  TFramelessBandFunc = function(AForm: TCustomWinForm): Integer;

/// <summary>
///   프레임리스 폼이 자기 리사이즈 밴드 폭을 알려 주는 훅을 등록합니다.
/// </summary>
/// <param name="AFunc">밴드 폭 함수. <c>nil</c> 이면 기능이 꺼진다.</param>
/// <remarks>
///   <para>주의: <c>Vcl.Controls</c> 가 <c>Vcl.Forms</c> 을 알 수 없어서(반대 방향 의존) 훅으로 뒤집는다.
///   <c>UIASetPlainTextFunc</c> 와 같은 방식이며, 등록은 <c>Vcl.Forms</c> 의
///   <c>initialization</c> 이 한다.</para>
///
///   <para>왜 필요한가 — 프레임리스 폼은 <c>WM_NCCALCSIZE</c> 로 비클라이언트 프레임을
///   없애고 캡션바·콘텐츠 패널이 <b>창의 모든 픽셀</b>을 덮는다. 마우스가 자식 HWND 위에
///   있으면 히트 테스트를 그 자식이 처리하므로 <b>폼의 <c>WM_NCHITTEST</c> 가 아예 호출되지
///   않아</b> 리사이즈 코드가 도달하지 못했다. 자식이 가장자리에서 비켜 주어야 한다.</para>
/// </remarks>
procedure SetFramelessBandFunc(const AFunc: TFramelessBandFunc);

/// <summary>
///   주어진 폼의 리사이즈 밴드 폭(px). 훅이 없거나 대상이 아니면 0.
/// </summary>
/// <param name="AForm">검사할 폼. <c>nil</c> 이면 0.</param>
/// <returns>밴드 폭(px). 0 이면 가장자리 통과 처리를 하지 않는다.</returns>
function GetFramelessBand(AForm: TCustomWinForm): Integer;

/// <summary>
///   문자열에서 캐럿을 <b>한 글자</b> 왼쪽으로 옮긴 위치. 이모지(서로게이트 페어)와
///   결합 문자를 통째로 건너뛴다.
/// </summary>
/// <param name="AText">대상 문자열.</param>
/// <param name="APos">현재 위치(0-based — 그 앞에 놓인 UTF-16 코드 유닛 수).</param>
/// <returns>새 위치. 이미 맨 앞이면 0.</returns>
/// <remarks>
///   주의: <c>Dec(Pos)</c> 로 UTF-16 <b>코드 유닛</b> 하나를 물러서면 이모지 한가운데에 캐럿이 선다.
///   그 상태에서 지우면 <b>반쪽만 지워져</b> 깨진 문자가 남는다. 편집기라면 어디서든 이것을 쓴다.
/// </remarks>
function PrevTextPos(const AText: string; APos: Integer): Integer;

/// <summary>캐럿을 한 글자 오른쪽으로 옮긴 위치(<see cref="PrevTextPos"/> 의 반대 방향).</summary>
/// <param name="AText">대상 문자열.</param>
/// <param name="APos">현재 위치(0-based).</param>
/// <returns>새 위치. 이미 맨 뒤면 문자열 길이.</returns>
function NextTextPos(const AText: string; APos: Integer): Integer;

{ 글자의 종류: 0 공백, 1 낱말 글자, 2 그 밖의 기호 — 낱말 이동·더블클릭 선택이 함께 쓴다 }
function WordCharClass(AChar: Char): Integer;

/// <summary>Ctrl+← 가 가는 곳: 캐럿 앞 낱말의 시작(Windows 편집 상자와 같다).</summary>
/// <param name="AText">대상 문자열.</param>
/// <param name="APos">현재 위치(0-based).</param>
/// <returns>새 위치. 앞의 공백을 건너뛴 뒤, 같은 종류의 글자(낱말 글자 또는 기호)가 이어지는 처음까지. 이미 맨 앞이면 0.</returns>
function PrevWordStart(const AText: string; APos: Integer): Integer;

/// <summary>Ctrl+→ 가 가는 곳: 다음 낱말의 시작(Windows 편집 상자와 같다).</summary>
/// <param name="AText">대상 문자열.</param>
/// <param name="APos">현재 위치(0-based).</param>
/// <returns>새 위치. 지금 낱말을 지나 뒤따르는 공백까지 건너뛴 곳. 이미 맨 뒤면 문자열 길이.</returns>
function NextWordStart(const AText: string; APos: Integer): Integer;

const
  /// <summary>"hot 인 부분이 없음"을 뜻하는 부분 ID. <see cref="TCustomControl.ChangeHotPart"/> 참조.</summary>
  /// <remarks>
  ///   주의: 진행률을 실제로 굴리는 <c>TPartTransition</c> 이 정한 값을 그대로 쓴다 — 두 곳에
  ///   따로 -1 을 적어 두면 한쪽만 바뀌었을 때 조용히 어긋난다.
  /// </remarks>
  NO_PART = TPartTransition.NoPart;

/// <summary>
///   <paramref name="AMenu"/> 를 <paramref name="AControl"/> 의 컨텍스트 메뉴로 띄운다. 띄웠으면 True.
/// </summary>
/// <param name="AMousePos">컨트롤 클라이언트 좌표. 키보드(Shift+F10·앱 키)로 왔으면 (-1,-1) — 그때는 컨트롤 가운데에 띄운다.</param>
function PopupContextMenu(AControl: TControl; AMenu: TComponent; const AMousePos: TPoint): Boolean;

/// <summary>글꼴이 SC 컨트롤 생성자가 세우는 화면 글꼴(언어의 <c>system.font</c>, <paramref name="ABaseSize"/>pt)과 다른지 — <c>.dfm</c> 저장 판정.</summary>
/// <param name="ABaseSize">생성자가 세우는 크기(pt). 기본 9 — <c>TCustomControl</c> 은 생성자 사슬이 끝났을 때의 크기를 넘긴다.</param>
function FontNeedsStoring(AFont: TFont; AParentFont: Boolean; ABaseSize: Integer = 9): Boolean;

/// <summary>
///   생성자가 세운 기본값을 가진 프로퍼티의 <c>stored</c> 판정 — 기본값이면 쓰지 않는다.
/// </summary>
/// <param name="AComponent">프로퍼티의 주인.</param>
/// <param name="AIsDefault">지금 값이 생성자가 세운 값과 같은지.</param>
/// <returns>쓸 것이면 True.</returns>
/// <remarks>
///   주의: 상속 폼·프레임에서 조상이 들여온 컴포넌트(<c>csAncestor</c>)는 언제나 True 다 — 그래야
///   스트리밍이 조상의 값과 비교한다. 여기서 False 를 돌려주면 조상이 바꾼 값을 자손이 기본값으로
///   되돌려 놓은 것이 사라지고 조상 값으로 뜬다.
/// </remarks>
function StoredUnlessDefault(AComponent: TComponent; AIsDefault: Boolean): Boolean;

type
  /// <summary>단추의 <c>ModalResult</c> 를 폼 대신 받는 자리 — 폼 안 대화상자(<c>TInlineDialog</c>)가 구현한다.</summary>
  /// <remarks>주의: 이것이 없으면 폼 안 대화상자의 「확인」이 폼의 <c>ModalResult</c> 를 세워, 폼이 모달 대화상자이면 그 창이 닫힌다.</remarks>
  IModalScope = interface
    ['{6F1E2B7A-4C3D-4E8F-9A1B-2C3D4E5F6A7B}']
    procedure SetScopeModalResult(AValue: TModalResult);
  end;

/// <summary>부모를 따라 올라가며 가장 가까운 <see cref="IModalScope"/> 를 찾는다(폼에서 멈춘다). 없으면 nil.</summary>
function FindModalScope(AControl: TControl): IModalScope;

type
  /// <summary>
  ///   <c>SetFocus</c> 를 조용하게 — 포커스를 받을 수 없으면(숨음·막힘·폼이 아직 안 보임) 아무 일도 하지 않는다. 예외가 없다.
  /// </summary>
  /// <remarks>
  ///   이 유닛(Vcl.Controls)을 uses 한 곳에서는 <c>Edit1.SetFocus</c> 가 이것으로 간다 — 매번 <c>CanFocus</c> 로 검사하지 않아도 된다.
  ///   SC 컨트롤은 자기 <c>SetFocus</c> 가 이미 조용하다(<c>TrySetFocus</c>).
  ///   주의: 정적 타입이 자기 <c>SetFocus</c> 를 다시 선언한 클래스(<c>TCustomWinForm</c>·SC 컨트롤)에는 그 선언이 이긴다 — 폼 자신의
  ///     <c>SetFocus</c> 는 그대로다.
  ///   주의: 델파이는 한 타입에 도우미를 하나만 쓴다 — <c>TWinControl</c> 도우미를 따로 만들면 이것이 가려진다.
  /// </remarks>
  TWinControlFocusHelper = class helper for TWinControl
  public
    /// <summary>받을 수 있으면 포커스를 준다. 못 받으면 조용히 넘어간다.</summary>
    procedure SetFocus;
  end;

resourcestring
  SBaseDesign_Front = '앞으로';
  SBaseDesign_Back = '뒤로';
  SBaseDesign_Delete = '삭제';
  SBaseDesign_Edit = '편집기...';
  SBaseDisplayTextNotAcceptedFormat = '%s 는 표시할 글자를 받지 않습니다 — SetDisplayText 를 재정의하지 않았습니다.';

type
  /// <summary>
  ///   디자이너 갈고리 — 디자인 패키지가 채운다. 런타임 패키지는 <c>DesignIntf</c> 를 볼 수 없다.
  /// </summary>
  TDesignHooks = record
    /// <summary>내부 요소(열·탭·단추 …)를 Object Inspector 에 올린다.</summary>
    Select: procedure(AControl: TControl; AItem: TPersistent);
    /// <summary>컴포넌트 편집기의 기본 동작(컴포넌트 더블클릭과 같다).</summary>
    Edit: procedure(AControl: TControl);
  end;

var
  /// <summary>디자이너 갈고리. 디자인 패키지가 없으면 비어 있다(아무 일도 하지 않는다).</summary>
  DesignHooks: TDesignHooks;
  /// <summary>메뉴를 걸지 않은 컨트롤의 기본 컨텍스트 메뉴를 띄우는 갈고리(<c>Vcl.ControlCommands</c>). 띄웠으면 True.</summary>
  DefaultMenuHook: function(AControl: TControl; const AMousePos: TPoint): Boolean;

/// <summary>내부 요소를 Object Inspector 에 올린다(디자인 중, 갈고리가 있을 때만).</summary>
/// <param name="AControl">요소를 가진 컨트롤.</param>
/// <param name="AItem">올릴 요소.</param>
procedure DesignSelect(AControl: TControl; AItem: TPersistent);
/// <summary>컴포넌트 편집기의 기본 동작을 부른다(디자인 중, 갈고리가 있을 때만).</summary>
/// <param name="AControl">컨트롤.</param>
procedure DesignEdit(AControl: TControl);
/// <summary>디자이너에 바뀌었다고 알린다 — DFM 에 남도록.</summary>
/// <param name="AControl">바뀐 컨트롤.</param>
procedure DesignModified(AControl: TControl);

/// <summary>클릭을 VCL 규칙대로 나눠 보낸다 — 연결된 액션이 있으면 그것을 실행하고, 없으면 처리기를 부른다.</summary>
/// <remarks>
///   주의: <b>OnClick 을 자기 필드로 다시 선언한 컨트롤은 반드시 이것으로 클릭을 보낸다.</b> VCL 은 액션 실행을
///   <c>TControl.Click</c> 안에서 하는데, 자기 필드를 부르는 컨트롤은 그 길을 타지 않는다 — 그러면 Action 을 이어도
///   캡션·사용 가능 여부만 따라오고 <b>눌러도 실행되지 않는다</b>.
///   규칙은 <c>TControl.Click</c> 과 같다: 처리기가 있고 그것이 액션의 OnExecute 와 다르면 처리기가 이기고, 아니면 액션을 실행한다.
/// </remarks>
/// <param name="AControl">클릭된 컨트롤.</param>
/// <param name="AHandler">컨트롤이 들고 있는 OnClick 처리기. 비어 있어도 된다.</param>
procedure DispatchControlClick(AControl: TControl; const AHandler: TNotifyEvent);

/// <summary>부분(part) 스타일의 글꼴(계열·크기·굵게·기울임)을 캔버스에 겹쳐 쓴다. 쓰고 나면 <c>PopPartStyleFont</c> 로 되돌린다.</summary>
/// <param name="ACanvas">그리는 캔버스.</param>
/// <param name="APart">부분 스타일(<c>ResolvedPartStyle</c> 의 결과). 글꼴을 정하지 않은 항목은 컨트롤 글꼴을 따른다.</param>
/// <param name="AFontName">컨트롤 글꼴 이름(되돌릴 때 쓴다).</param>
/// <param name="AFontSize">컨트롤 글꼴 크기(pt).</param>
procedure PushPartStyleFont(ACanvas: TD2DCanvas; const APart: TResolvedStyle; const AFontName: string; AFontSize: Integer);

/// <summary>PushPartStyleFont 로 겹친 글꼴을 벗기고 컨트롤 글꼴로 되돌린다.</summary>
procedure PopPartStyleFont(ACanvas: TD2DCanvas; const AFontName: string; AFontSize: Integer);

/// <summary>글자색을 아무도 정하지 않아 테마의 글자색인데 AGround(글자가 놓일 색) 위에서 읽히지 않으면, 읽히는 색을
/// AStyle 에 넣는다. 앱이 바탕색만 정한 자리(폼의 Color, 노란 입력 칸)를 위한 것이다.</summary>
procedure KeepTextReadable(var AStyle: TResolvedStyle; AGround: TColor);

implementation

{$REGION 'uses'}
uses
  System.Character,   { 서로게이트 페어·결합 문자 판정 — PrevTextPos/NextTextPos }
  System.TypInfo,     { GetTypeData(TypeInfo(T)) — AddControl<T> 가 T 의 클래스를 얻는다 }
  System.Variants,    { VarSameValue — UIA 계측이 옛 값과 새 값을 견준다 }
  Vcl.AnimTypes,
  Winapi.D2D1,   { TD2D1Matrix3x2F — 공유 프레임의 원점 변환 }
  Vcl.Color,      { TColorHelper.AdjustBrightness — DrawShortcutText 이 캡 배경을 뽑는다 }
  System.CrashReport,    { TD2DHwndCanvas — UseHwndRenderTarget 가 켜지면 창 렌더타깃 }
  System.AppInfo,
  Vcl.StyleBridge,   { OverlayAuthoredStyle — 앱 CSS 를 SC 해석 위에 }
  Vcl.HtmlText,   { HtmlTextToPlain — 아래 initialization 이 UIA 태그 제거기로 등록한다 }
  System.Lang,
  System.ObjectJson,   { RegisterUpdateScope — JSON 적용을 BeginUpdate/EndUpdate 로 묶는다(아래 initialization) }
  Vcl.UIAutomation;   { UIA_*PropertyId — 변경 통지에 쓰는 속성 Id }
{$ENDREGION}

{ TObjectJson.RegisterUpdateScope 에 넘기는 짝 — 대상은 언제나 TCustomControl 이나 그 후손이다. }
procedure JsonUpdateBegin(AObject: TObject);
begin
  TCustomControl(AObject).BeginUpdate;
end;

procedure JsonUpdateEnd(AObject: TObject);
begin
  TCustomControl(AObject).EndUpdate;
end;

{$embedstr ControlsLangKorean 'lang\ui\ko.lang'}
{$embedstr ControlsLangEnglish 'lang\ui\en.lang'}

type
  { <c>TControl.Caption</c> 은 <c>protected</c> 라 밖에서 읽고 쓸 수 없다 — 파생 선언으로
    가시성을 연다(VCL 에서 오래 쓰는 수법). <see cref="ApplyDisplayText"/> 가 쓴다. }
  TCaptionAccess = class(TControl);

  { the device context as it is, Font, Brush and Pen not put on it }
  TDrawnCanvas = class(Vcl.Graphics.TCanvas);

{$REGION '휠 배달'}

{ 주의: <b>휠 메시지는 커서 아래 컨트롤에 오지 않는다.</b> 윈도는 <c>WM_MOUSEWHEEL</c> 을
  <b>포커스 창</b>에 보내고, VCL 폼은 그것을 <c>ActiveControl</c> 에게만 넘긴다. 그래서
  <b>한 번도 클릭한 적 없는</b> 목록·뷰어는 커서를 올려 두고 굴려도 한 칸도 안 움직인다.

  <b>뷰어 창에 직접 보내면 스크롤되고, 폼에 보내면 아무 일도 없다</b>. 즉 컨트롤은
  멀쩡한데 <b>메시지가 거기까지 오지 않는 것</b>이 원인이다.

  주의: <b>부모→자식 전달(<c>Perform</c> 체인)이 아니다.</b> 커서 아래 컨트롤의 <b>창으로</b>
    같은 메시지를 그대로 보낸다 — 받는 쪽은 제 <c>WM_MOUSEWHEEL</c> 핸들러로 처리하므로
    남의 폼(표준 <c>TWinForm</c>)에 얹혀도 똑같이 동작한다.
  주의: <b>처리했을 때만 삼킨다</b>(<c>SendMessage</c> 결과가 0 이 아닐 때) — 스크롤할 것이
    없으면 그대로 흘러가 VCL 기본 경로가 받는다.
  주의: <b>기존 핸들러를 반드시 체인</b>한다 — 앱이 이미 <c>Application.OnMessage</c> 를
    쓰고 있을 수 있다. }
{ 플랫폼: 폼이 휠을 커서 아래 컨트롤로 보낸다(Vcl.Base.Controls) — 배달 훅이 필요 없다. 부르는 자리는 그대로 둔다. }
type
  TWheelDelivery = class
  public
    procedure Attach;
    procedure Detach;
    procedure Ensure;
  end;

var
  GWheelDelivery: TWheelDelivery = nil;

procedure TWheelDelivery.Attach;
begin
end;

procedure TWheelDelivery.Detach;
begin
end;

procedure TWheelDelivery.Ensure;
begin
end;

{$ENDREGION}


type
  THintAccess = class(TCustomWinControl);

procedure ApplyErrorHint(AControl: TControl; const AError: string; var ASaved: TSavedHint);
begin
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  if AError <> '' then
  begin
    if not ASaved.Saved then
    begin
      ASaved.Hint := AControl.Hint;
      ASaved.ShowHint := AControl.ShowHint;
      ASaved.ParentShowHint := (AControl is TCustomWinControl) and THintAccess(AControl).ParentShowHint;
      ASaved.Saved := True;
    end;

    AControl.Hint := AError;
    AControl.ShowHint := True;
  end
  else
  if ASaved.Saved then
  begin
    AControl.Hint := ASaved.Hint;
    AControl.ShowHint := ASaved.ShowHint;
    if ASaved.ParentShowHint then
    begin
      THintAccess(AControl).ParentShowHint := True;
    end;

    ASaved.Saved := False;
  end;
end;

{ 이 문자가 앞 글자에 얹히는 결합 문자인가(베트남어 성조·태국어 모음, 풀어 쓴 한글의 가운뎃소리·끝소리).
  맥에서 만든 파일 이름은 한글이 첫·가운뎃·끝소리 자모로 풀려 온다. }
function IsCombiningMark(AChar: Char): Boolean;
begin
  { TCharacter 는 deprecated 다 — 같은 일을 하는 TCharHelper 로 부른다(W1000). }
  Result := AChar.GetUnicodeCategory in
    [TUnicodeCategory.ucNonSpacingMark, TUnicodeCategory.ucCombiningMark,
     TUnicodeCategory.ucEnclosingMark];
  if not Result then
  begin
    Result := ((AChar >= #$1160) and (AChar <= #$11FF)) or ((AChar >= #$D7B0) and (AChar <= #$D7FB));
  end;
end;

function PrevTextPos(const AText: string; APos: Integer): Integer;
begin
  Result := APos - 1;
  if Result <= 0 then
  begin
    Result := 0;

    Exit;
  end;

  { AText 는 1-based — Result 위치의 캐럿에서 <b>왼쪽</b> 글자는 AText[Result],
    <b>오른쪽</b> 글자는 AText[Result + 1] 이다. 서로게이트 페어 한가운데면 하나 더 물러선다. }
  if (Result < Length(AText)) and AText[Result].IsHighSurrogate and
    AText[Result + 1].IsLowSurrogate then
  begin
    Dec(Result);
  end;

  { 결합 문자 앞이면 그 묶음의 시작까지 물러선다. }
  while (Result > 0) and (Result < Length(AText)) and IsCombiningMark(AText[Result + 1]) do
  begin
    Dec(Result);
  end;

  if Result < 0 then
  begin
    Result := 0;
  end;
end;

{ 글자의 종류: 0 공백, 1 낱말 글자(글자·숫자·밑줄, 한글 같은 비ASCII 글자), 2 그 밖의 기호 }
function WordCharClass(AChar: Char): Integer;
begin
  if CharInSet(AChar, [' ', #9, #160]) or (AChar = #$3000) then
  begin
    Result := 0;
  end
  else
  if CharInSet(AChar, ['0'..'9', 'A'..'Z', 'a'..'z', '_']) or (Ord(AChar) > 127) then
  begin
    Result := 1;
  end
  else
  begin
    Result := 2;
  end;
end;

function PrevWordStart(const AText: string; APos: Integer): Integer;
begin
  Result := Min(APos, Length(AText));
  while (Result > 0) and (WordCharClass(AText[Result]) = 0) do
  begin
    Dec(Result);
  end;

  if Result > 0 then
  begin
    var LKind := WordCharClass(AText[Result]);
    while (Result > 0) and (WordCharClass(AText[Result]) = LKind) do
    begin
      Dec(Result);
    end;
  end;
end;

function NextWordStart(const AText: string; APos: Integer): Integer;
begin
  var LLength := Length(AText);
  if APos >= LLength then
  begin
    Exit(LLength);
  end;

  var LIndex := Max(APos, 0) + 1;
  var LKind := WordCharClass(AText[LIndex]);
  if LKind <> 0 then
  begin
    while (LIndex <= LLength) and (WordCharClass(AText[LIndex]) = LKind) do
    begin
      Inc(LIndex);
    end;
  end;

  while (LIndex <= LLength) and (WordCharClass(AText[LIndex]) = 0) do
  begin
    Inc(LIndex);
  end;

  Result := LIndex - 1;
end;

function NextTextPos(const AText: string; APos: Integer): Integer;
begin
  Result := APos + 1;
  if Result >= Length(AText) then
  begin
    Result := Length(AText);

    Exit;
  end;

  if AText[Result].IsHighSurrogate and AText[Result + 1].IsLowSurrogate then
  begin
    Inc(Result);
  end;

  while (Result < Length(AText)) and IsCombiningMark(AText[Result + 1]) do
  begin
    Inc(Result);
  end;
end;

{$REGION '팝업 등장 페이드'}

type
  { 주의: AlphaBlend/AlphaBlendValue 는 TCustomWinForm 에서 protected 이고 TWinForm 에서만 published 된다.
    팝업 창들은 TWinForm 이 아니라 TCustomWinForm 을 직접 상속하므로(디자이너 폼이 아니다)
    같은 유닛의 파생 선언을 거쳐 접근한다 — 널리 쓰이는 관용구다. }
  TFormAlphaAccess = class(TCustomWinForm);

/// <summary>이 창을 페이드로 띄울지 — 애니메이션이 꺼져 있거나 시간이 0 이면 하지 않는다.</summary>
function CanFadePopup(AForm: TCustomWinForm): Boolean;
begin
  Result := Assigned(AForm) and (PopupFadeMs > 0) and
    TAnimEngine.GetEnabled and not TAnimEngine.ReducedMotion;
end;

procedure AttachPopupOwner(AForm: TCustomWinForm; AForeground: HWND);
begin
  if not Assigned(AForm) or (AForeground = 0) or not IsWindow(AForeground) then
  begin
    Exit;
  end;

  var LPid: DWORD := 0;
  GetWindowThreadProcessId(AForeground, LPid);
  if (LPid <> GetCurrentProcessId) or (AForeground = AForm.Handle) then
  begin
    Exit;
  end;

  SetWindowLongPtr(AForm.Handle, GWLP_HWNDPARENT, LONG_PTR(AForeground));
end;

procedure FadeInPopupPrepare(AForm: TCustomWinForm);
begin
  if not CanFadePopup(AForm) then
  begin
    Exit;
  end;

  TFormAlphaAccess(AForm).AlphaBlend := True;
  TFormAlphaAccess(AForm).AlphaBlendValue := 0;
end;

procedure FadeInPopupRun(AForm: TCustomWinForm);
var
  LForm: TCustomWinForm;
begin
  if not CanFadePopup(AForm) then
  begin
    Exit;
  end;

  LForm := AForm;

  { 주의: 다시 그릴 필요가 없다 — 창 알파만 바뀌므로 무효화를 끈다(AInvalidateTarget=False).
    켜 두면 페이드 내내 팝업 내용 전체가 매 프레임 다시 그려진다. }
  TAnimEngine.Start(AForm, PopupFadeMs, ekOutQuad,
    procedure(AProgress: Single)
    begin
      TFormAlphaAccess(LForm).AlphaBlendValue := Round(255 * AProgress);
    end,
    nil, 0, False);
end;

{$ENDREGION}

{$REGION '프레임리스 리사이즈 밴드'}

var
  { 프레임리스 폼의 리사이즈 밴드 폭 공급자. Vcl.Forms 의 initialization 이 등록한다 —
    이 유닛은 Vcl.Forms 을 알지 않는다(SetFramelessBandFunc 의 remarks 참조). }
  GFramelessBandFunc: TFramelessBandFunc = nil;

procedure SetFramelessBandFunc(const AFunc: TFramelessBandFunc);
begin
  GFramelessBandFunc := AFunc;
end;

function GetFramelessBand(AForm: TCustomWinForm): Integer;
begin
  if (not Assigned(GFramelessBandFunc)) or (not Assigned(AForm)) then
  begin
    Exit(0);
  end;

  Result := GFramelessBandFunc(AForm);
end;

{$ENDREGION}

{$REGION 'TBorderStyleHelper'}
function TBorderStyleHelper.ToString: string;
begin
  case Self of
    blsNone:
      Result := 'none';
    blsSolid:
      Result := 'solid';
    blsDashed:
      Result := 'dashed';
    blsDotted:
      Result := 'dotted';
    blsDouble:
      Result := 'double';
    blsGroove:
      Result := 'groove';
    blsInset:
      Result := 'inset';
    blsUnderline:
      Result := 'underline';
    blsFocusAccent:
      Result := 'focusaccent';
    blsShadow:
      Result := 'shadow';
    blsAccentBar:
      Result := 'accentbar';
  else
    Result := 'solid';
  end;
end;

class function TBorderStyleHelper.FromString(const AStr: string): TBorderLineStyle;
begin
  var LKey := LowerCase(Trim(AStr));

  if LKey = 'none' then
  begin
    Result := blsNone;
  end
  else
  if LKey = 'dashed' then
  begin
    Result := blsDashed;
  end
  else
  if LKey = 'dotted' then
  begin
    Result := blsDotted;
  end
  else
  if LKey = 'double' then
  begin
    Result := blsDouble;
  end
  else
  if LKey = 'groove' then
  begin
    Result := blsGroove;
  end
  else
  if LKey = 'inset' then
  begin
    Result := blsInset;
  end
  else
  if LKey = 'underline' then
  begin
    Result := blsUnderline;
  end
  else
  if LKey = 'focusaccent' then
  begin
    Result := blsFocusAccent;
  end
  else
  if LKey = 'shadow' then
  begin
    Result := blsShadow;
  end
  else
  if LKey = 'accentbar' then
  begin
    Result := blsAccentBar;
  end
  else
  begin
    Result := blsSolid;   // 미매칭 → 기본 실선
  end;
end;
{$ENDREGION}

{ 보더 스타일별 D2D 렌더 — TCustomControl/TGraphicControl 의 두 StyleDrawBorder 가 공유한다.
  AColor/AWidth/ARadius 는 이미 해석·DPI 스케일된 값이며, 논리 메트릭(dash 간격·이중선 간격·
  악센트바 폭·섀도 오프셋 등)만 여기서 APPI 로 스케일한다. AFocused 는 blsFocusAccent 판정용. }
procedure RenderBorderStyle(AD2D: TD2DCanvas; const ARect: TRect; ABorderStyle: TBorderLineStyle;
  AColor: TColor; AWidth: Single; ARadius: Integer; APPI: Integer; AFocused: Boolean; AAlpha: Single = 1.0);

  function LScale(AValue: Integer): Integer;
  begin
    Result := MulDiv(AValue, APPI, 96);
  end;

  // 색 밝기 가감(양수=밝게, 음수=어둡게) — groove/inset 2톤 엣지용.
  function LShade(ABase: TColor; ADelta: Integer): TColor;
  begin
    var LRgb := ColorToRGB(ABase);
    var LR := Max(0, Min(255, Integer(GetRValue(LRgb)) + ADelta));
    var LG := Max(0, Min(255, Integer(GetGValue(LRgb)) + ADelta));
    var LB := Max(0, Min(255, Integer(GetBValue(LRgb)) + ADelta));
    Result := TColor(RGB(LR, LG, LB));
  end;

begin
  if not Assigned(AD2D) then
  begin
    Exit;
  end;

  case ABorderStyle of
    blsNone:
      begin
        // 그리지 않음
      end;

    blsSolid:
      begin
        if ARadius > 0 then
        begin
          AD2D.DrawRoundRectOutline(ARect, ARadius, AColor, AAlpha, AWidth);
        end
        else
        begin
          AD2D.DrawRect(ARect, AColor, AAlpha, AWidth);
        end;
      end;

    blsDashed:
      begin
        var LStroke := DashStroke([3, 3]);
        if ARadius > 0 then
        begin
          AD2D.DrawRoundRectOutlineEx(ARect, ARadius, AColor, LStroke, AAlpha, AWidth);
        end
        else
        begin
          AD2D.DrawRectEx(ARect, AColor, LStroke, AAlpha, AWidth);
        end;
      end;

    blsDotted:
      begin
        var LStroke := DashStroke([1, 2]);
        LStroke.StartCap := csRound;   // 둥근 캡 → 점 느낌
        LStroke.EndCap := csRound;
        if ARadius > 0 then
        begin
          AD2D.DrawRoundRectOutlineEx(ARect, ARadius, AColor, LStroke, AAlpha, AWidth);
        end
        else
        begin
          AD2D.DrawRectEx(ARect, AColor, LStroke, AAlpha, AWidth);
        end;
      end;

    blsDouble:
      begin
        var LGap := LScale(2);
        if LGap < 1 then
        begin
          LGap := 1;
        end;

        var LInset := Round(AWidth) + LGap;
        var LInner := ARect;
        InflateRect(LInner, -LInset, -LInset);
        // 작은 컨트롤에서 안쪽 사각형이 뒤집히면(폭/높이 음수) 안쪽 선은 생략하고 바깥 선만 그린다.
        var LInnerValid := (LInner.Right > LInner.Left) and (LInner.Bottom > LInner.Top);

        if ARadius > 0 then
        begin
          var LInnerRadius := ARadius - LInset;
          if LInnerRadius < 0 then
          begin
            LInnerRadius := 0;
          end;

          AD2D.DrawRoundRectOutline(ARect, ARadius, AColor, AAlpha, AWidth);
          if LInnerValid then
          begin
            AD2D.DrawRoundRectOutline(LInner, LInnerRadius, AColor, AAlpha, AWidth);
          end;
        end
        else
        begin
          AD2D.DrawRect(ARect, AColor, AAlpha, AWidth);
          if LInnerValid then
          begin
            AD2D.DrawRect(LInner, AColor, AAlpha, AWidth);
          end;
        end;
      end;

    blsGroove:
      begin
        { 융기(ridge) 느낌 — 상/좌 밝게, 하/우 어둡게. Shape/Radius 는 무시하고 4변으로.
          주의: Bottom·Right 는 <b>배타 경계</b>다. 그 좌표에 선을 그으면 클라이언트 밖이라
            잘려서 <b>위·왼쪽만 보인다</b>(그래서 홈이 아니라 반쪽 테두리로 보였다). }
        var LLight := LShade(AColor, 40);
        var LDark := LShade(AColor, -40);
        var LB := ARect.Bottom - 1;
        var LR := ARect.Right - 1;
        AD2D.DrawLine(ARect.Left, ARect.Top, LR, ARect.Top, LLight, AAlpha, AWidth);
        AD2D.DrawLine(ARect.Left, ARect.Top, ARect.Left, LB, LLight, AAlpha, AWidth);
        AD2D.DrawLine(ARect.Left, LB, LR, LB, LDark, AAlpha, AWidth);
        AD2D.DrawLine(LR, ARect.Top, LR, LB, LDark, AAlpha, AWidth);
      end;

    blsInset:
      begin
        // 눌린(sunken) 느낌 — 상/좌 어둡게, 하/우 밝게(groove 반전). Shape/Radius 무시.
        var LLight := LShade(AColor, 40);
        var LDark := LShade(AColor, -40);
        var LB := ARect.Bottom - 1;
        var LR := ARect.Right - 1;
        AD2D.DrawLine(ARect.Left, ARect.Top, LR, ARect.Top, LDark, AAlpha, AWidth);
        AD2D.DrawLine(ARect.Left, ARect.Top, ARect.Left, LB, LDark, AAlpha, AWidth);
        AD2D.DrawLine(ARect.Left, LB, LR, LB, LLight, AAlpha, AWidth);
        AD2D.DrawLine(LR, ARect.Top, LR, LB, LLight, AAlpha, AWidth);
      end;

    blsUnderline:
      begin
        { 하단 밑줄만 — Shape/CornerRadius 무시.
          주의: Bottom 이 아니라 Bottom-1 이다. 배타 경계에 그으면 보이지 않는다. }
        AD2D.DrawLine(ARect.Left, ARect.Bottom - 1, ARect.Right - 1, ARect.Bottom - 1,
          AColor, AAlpha, AWidth);
      end;

    blsFocusAccent:
      begin
        var LColor := AColor;
        var LWidth := AWidth;
        if AFocused then
        begin
          LColor := Theme('accent');
          LWidth := AWidth * 1.5;
        end;

        if ARadius > 0 then
        begin
          AD2D.DrawRoundRectOutline(ARect, ARadius, LColor, AAlpha, LWidth);
        end
        else
        begin
          AD2D.DrawRect(ARect, LColor, AAlpha, LWidth);
        end;
      end;

    blsShadow:
      begin
        var LShadowOff := LScale(2);
        var LBlur := LShadowOff * 1.5;

        { 주의: 그림자를 <b>안쪽으로 물려</b> 그린다. 컨트롤은 자기 사각형 밖에 그릴 수 없으므로
          ARect 그대로 넘기면 흐릿한 어두운 덩어리가 <b>면 전체를 덮는다</b> — 패널이
          통째로 회색으로 보이던 원인이다. 가장자리 안쪽에 띠로 남겨 두면 떠 있는 느낌만
          남고 내용은 가려지지 않는다. }
        var LShadowRect := ARect;
        InflateRect(LShadowRect, -Round(LBlur), -Round(LBlur));
        if (LShadowRect.Right > LShadowRect.Left) and (LShadowRect.Bottom > LShadowRect.Top) then
        begin
          AD2D.DrawShadow(LShadowRect, ARadius, LBlur, LShadowOff, LShadowOff,
            Theme('shadow'), 0.25);
        end;

        if ARadius > 0 then
        begin
          AD2D.DrawRoundRectOutline(ARect, ARadius, AColor, AAlpha, AWidth);
        end
        else
        begin
          AD2D.DrawRect(ARect, AColor, AAlpha, AWidth);
        end;
      end;

    blsAccentBar:
      begin
        // 좌측 세로 강조 막대 — Shape 무시. 나머지 테두리는 얇게.
        var LBarW := LScale(3);
        if LBarW < 1 then
        begin
          LBarW := 1;
        end;

        AD2D.DrawRect(ARect, AColor, 0.3 * AAlpha, AWidth);
        AD2D.FillRoundRect(Rect(ARect.Left, ARect.Top, ARect.Left + LBarW, ARect.Bottom),
          LBarW div 2, Theme('accent'));
      end;
  end;
end;

function DrawShortcutText(AD2D: TD2DCanvas; AX, AY: Integer; const AShortcut: string;
  ABaseColor: TColor; ATextColor: TColor = clNone; AHeight: Integer = 0): Integer;
const
  { 바닥에서 틀 밝기 — 96DPI 와 무관한 색 값이다. 밝은 테마는 어둡게, 어두운 테마는
    밝게 틀어야 캡이 <b>얹혀 있는 것</b>으로 보인다. }
  CKbdShift = 22;
begin
  Result := 0;
  if (AD2D = nil) or (AShortcut = '') then
  begin
    Exit;
  end;

  var LBg := ABaseColor.AdjustBrightness(-CKbdShift);
  if IsDarkTheme then
  begin
    LBg := ABaseColor.AdjustBrightness(CKbdShift);
  end;

  var LText := ATextColor;
  if LText = clNone then
  begin
    LText := Theme('text');
  end;

  Result := AD2D.DrawKbdCap(AX, AY, AShortcut, LText, LBg, Theme('border'), AHeight);
end;

procedure ApplyThemeTo(AParent: TWinControl);
var
  LThemeable: IThemeable;
begin
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    var LCtrl := AParent.Controls[I];

    if Supports(LCtrl, IThemeable, LThemeable) then
      LThemeable.ApplyTheme;

    if LCtrl is TWinControl then
      ApplyThemeTo(TWinControl(LCtrl));
  end;
end;

procedure ApplyLanguageTo(AParent: TWinControl);
var
  LLang: ILanguage;
begin
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    var LCtrl := AParent.Controls[I];

    if Supports(LCtrl, ILanguage, LLang) then
      LLang.ApplyLanguage;

    if LCtrl is TWinControl then
      ApplyLanguageTo(TWinControl(LCtrl));
  end;
end;

{ CanTakeFocus 는 FBUIA(Vcl.UIAProvider)로 올라갔다 — FBControls 를 쓰지 않는 패키지의
  컨트롤도 같은 판정으로 SetFocus 를 방어하기 위해서다. }

function ScaleToPPI(AValue: Integer; APPI: Integer): Integer;
begin
  Result := MulDiv(AValue, APPI, 96);
end;

function ScaleToPPI(AValue: Single; APPI: Integer): Single;
begin
  Result := AValue * APPI / 96;
end;

function ShortenPathText(AD2D: TD2DCanvas; const AText: string;
  AMaxWidth: Integer): string;
const
  CEllipsis = '…';
begin
  Result := '';

  if (AText = '') or (AMaxWidth <= 0) or (AD2D = nil) then
  begin
    Exit;
  end;

  { 다 들어가면 손대지 않는다. }
  if AD2D.TextWidth(AText) <= AMaxWidth then
  begin
    Result := AText;
    Exit;
  end;

  { 마지막 구분자 뒤 조각(파일명·마지막 세그먼트)을 통째로 남긴다. 구분자가 없으면
    가운데를 자를 근거가 없으므로 빈 문자열로 물러나 뒤쪽 말줄임에 맡긴다. }
  var LCut := 0;
  for var I := Length(AText) downto 1 do
  begin
    if CharInSet(AText[I], ['\', '/']) then
    begin
      LCut := I;
      Break;
    end;
  end;

  if (LCut = 0) or (LCut = Length(AText)) then
  begin
    Exit;
  end;

  var LTail := Copy(AText, LCut, Length(AText) - LCut + 1);

  { 마지막 조각조차 못 들어가면 가운데 생략은 의미가 없다 — 역시 뒤쪽 말줄임에 맡긴다. }
  if AD2D.TextWidth(CEllipsis + LTail) > AMaxWidth then
  begin
    Exit;
  end;

  { 앞머리를 최대 몇 글자까지 붙일 수 있는지 이분 탐색한다. 자주 다시 그려지는 자리라
    한 글자씩 재면 긴 경로에서 측정 호출이 그대로 비용이 된다. }
  var LLow := 0;
  var LHigh := LCut - 1;
  var LBest := 0;
  while LLow <= LHigh do
  begin
    var LMid := (LLow + LHigh) div 2;
    if AD2D.TextWidth(Copy(AText, 1, LMid) + CEllipsis + LTail) <= AMaxWidth then
    begin
      LBest := LMid;
      LLow := LMid + 1;
    end
    else
    begin
      LHigh := LMid - 1;
    end;
  end;

  Result := Copy(AText, 1, LBest) + CEllipsis + LTail;
end;

procedure ChangeBiDiModeAlignment(var Alignment: TAlignment);
begin
  case Alignment of
    taLeftJustify:
      Alignment := taRightJustify;
    taRightJustify:
      Alignment := taLeftJustify;
  end;
end;

procedure ApplyDisplayText(AControl: TControl; const AText: string);
begin
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  if AText = '' then
  begin
    { 주의: <b>VCL 이 <u>이름을 캡션에 베껴</u> 넣는다.</b> <c>TControl.SetName</c> 은
      <c>csSetCaption</c> 컨트롤(패널·라벨·단추 …)의 캡션이 비어 있으면 <b>거기에 이름을
      적는다</b> — 디자이너에서 떨군 패널에 <c>Panel1</c> 이 찍히는 그 동작이다.
      <c>AddControl</c> 은 이름을 먼저 걸므로, 글자를 <b>빈 문자열로</b> 넘긴 컨트롤은
      그대로 두면 화면에 <c>pnlDirection</c> 같은 내부 이름이 그려진다.
      주의: 패널이 제 이름을 그리면 그 위에 놓인 라벨과 <b>겹쳐 보인다</b>. 컴파일도
        게이트도 잡지 못한다.
      주의: <b>이름과 같을 때만</b> 지운다 — 부르는 쪽이 그 전에 일부러 넣어 둔 캡션은 남긴다. }
    if (csSetCaption in AControl.ControlStyle) and (AControl.Name <> '') and
      SameText(TCaptionAccess(AControl).Caption, AControl.Name) then
    begin
      TCaptionAccess(AControl).Caption := '';
    end;

    Exit;
  end;

  var LTaken := False;
  if AControl is TCustomControl then
  begin
    LTaken := TCustomControl(AControl).SetDisplayText(AText);
  end
  else
  if AControl is TGraphicControl then
  begin
    LTaken := TGraphicControl(AControl).SetDisplayText(AText);
  end;

  if not LTaken then
  begin
    raise EControlError.CreateFmt(
      SRes(@SBaseDisplayTextNotAcceptedFormat),
      [AControl.ClassName]);
  end;
end;

function FocusIfPossible(AControl: TWinControl): Boolean;
begin
  Result := False;

  if not Assigned(AControl) then
    Exit;

  { SC 컨트롤은 SetFocus 가 이미 조용하고 성공 여부까지 돌려준다. }
  if AControl is TCustomControl then
  begin
    Result := TCustomControl(AControl).TrySetFocus;
    Exit;
  end;

  if not CanTakeFocus(AControl) then
    Exit;

  AControl.SetFocus;
  Result := True;
end;

{$REGION 'TCustomControl'}

function TCustomControl.ColorGoesOverStyle: Boolean;
begin
  Result := PaintsChosenColor;
end;

procedure TCustomControl.FontApplied;
begin
  inherited;

  if Font.Color <> FLastFontColor then
  begin
    FLastFontColor := Font.Color;
    FFontColorChosen := not FGivingFontColor and (FLastFontColor <> clNone) and (FLastFontColor <> clDefault) and
      (FLastFontColor <> clWindowText) and (FLastFontColor <> Theme('text'));
    { 부모에게서 받은 색은 이 컨트롤에 정한 것이 아니다 }
    ColorSetByProgram(Vcl.Styles.spColor, FFontColorChosen and not FontIsTaken);
  end;

  { 부모의 글꼴을 받은 것은 앱이 정한 크기다 — 밀도가 제 크기로 되돌리지 않게 한다 }
  if FontIsTaken then
  begin
    FBaseFontSize := 0;
  end;

  MetricsChanged;
end;

procedure TCustomControl.MetricsChanged;
begin
  Invalidate;
end;

procedure TCustomControl.PrepareCanvasFont;
begin
  if FD2DCanvas = nil then
  begin
    Exit;
  end;

  FD2DCanvas.LiteralText := DrawsLiteralText;
  FD2DCanvas.PPI := CurrentPPI;

  { 줌은 치수에만 준다 — 글꼴은 Font.Size 가 이미 커져 있어 또 곱하면 두 배가 된다. }
  FD2DCanvas.Zoom := FZoomFactor;
  if not UsesStyleFont then
  begin
    FD2DCanvas.SetStyleFont('', -1, -1, -1);
    FD2DCanvas.SetFont(Font.Name, Font.Size);
    Exit;
  end;

  { 스타일시트의 글꼴을 캔버스에 건다 — 이후 모든 SetFont 가 그것을 앞세운다 }
  var LStyle := ResolvedStyle(FVisualState);
  var LBold := -1;
  var LItalic := -1;
  if LStyle.FontStyleSet then
  begin
    LBold := Ord(fsBold in LStyle.FontStyle);
    LItalic := Ord(fsItalic in LStyle.FontStyle);
  end;
  { :root 의 글꼴 — 스타일이 정하지 않았고 컨트롤도 글꼴을 직접 건드리지 않았을 때만 }
  var LFamily := LStyle.FontName;
  var LSize := LStyle.FontSize;
  if (LFamily = '') and (SheetRootFontName <> '') and SameText(Font.Name, SLang('system.font')) then
    LFamily := SheetRootFontName;
  if (LSize < 0) and (SheetRootFontSize > 0) and (Font.Size = FDefaultFontSize) then
    LSize := SheetRootFontSize;
  var LBase := Single(-1);
  if KeepsFontOffsets then
    LBase := Font.Size;
  FD2DCanvas.SetStyleFont(LFamily, LSize, LBold, LItalic, LBase);
  FD2DCanvas.SetFont(Font.Name, Font.Size);
end;

function TCustomControl.UsesStyleFont: Boolean;
begin
  Result := True;
end;

function TCustomControl.DrawsLiteralText: Boolean;
begin
  Result := False;
end;

function TCustomControl.KeepsFontOffsets: Boolean;
begin
  Result := False;
end;

function TCustomControl.ControlPPI: Integer;
begin
  Result := Round(CurrentPPI * FZoomFactor);
end;

function TCustomControl.Sc(AValue: Integer): Integer;
begin
  { DPI 와 앱 줌을 함께 반영한다 — ZoomFactor 주석 참조. }
  Result := Round(AValue * CurrentPPI / 96 * FZoomFactor);
end;

function TCustomControl.Sc(AValue: Single): Single;
begin
  Result := AValue * CurrentPPI / 96 * FZoomFactor;
end;

procedure TCustomControl.SetOpacity(AValue: Byte);
begin
  if FOpacity = AValue then
  begin
    Exit;
  end;

  FOpacity := AValue;
  Invalidate;
end;

procedure TCustomControl.SetTransparent(const AValue: Boolean);
begin
  if FTransparent = AValue then
  begin
    Exit;
  end;

  FTransparent := AValue;

  { 주의: csOpaque 를 벗기지 않는다 — 배경을 우리가 온전히 칠하므로 벗길 이유가 없고,
    벗기면 리사이즈 때 흰 깜빡임(WMEraseBkgnd 주석 참조)이 돌아온다. }
  Invalidate;
end;

function TCustomControl.AgentOptions: TArray<string>;
begin
  { 대부분의 칸은 고르는 칸이 아니다 — 목록을 가진 컨트롤만 재정의한다. }
  Result := nil;
end;

function TCustomControl.BackgroundColor(const ADefault: TColor): TColor;
begin
  if FTransparent then
  begin
    { 체크 상자는 투명으로 태어난다 — 앱이 정한 Color 가 그 기본값에 묻히면 대입이 조용히 사라진다. }
    var LChosen: TColor;
    if (not PaintsChosenColor or not ChosenColor(LChosen)) and
       not (FUseTheme and CachedResolvedStyle('', ssNormal).BgOverChosen) then
    begin
      Exit(ParentBgColor);
    end;
  end;

  Result := ADefault;
end;

procedure TCustomControl.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TCustomControl.EndUpdate;
begin
  if FUpdateCount <= 0 then
  begin
    Exit;   // 짝이 맞지 않는 호출 — 개수를 음수로 내리지 않는다
  end;

  Dec(FUpdateCount);

  if (FUpdateCount = 0) and FUpdatePending then
  begin
    FUpdatePending := False;
    inherited Invalidate;
  end;
end;

procedure TCustomControl.SetFocus;
begin
  TrySetFocus;
end;

function TCustomControl.TrySetFocus: Boolean;
begin
  Result := CanTakeFocus(Self);

  if not Result then
  begin
    Exit;   // 숨김·비활성·부모 폼 없음 — VCL 이라면 예외였을 자리를 조용히 넘긴다
  end;

  inherited SetFocus;
end;

function TCustomControl.UpdateLocked: Boolean;
begin
  Result := FUpdateCount > 0;
end;

procedure TCustomControl.Invalidate;
begin
  { 잠금 중에는 요청만 기록하고 실제 무효화는 EndUpdate 로 미룬다 —
    컬렉션에 N 개를 넣을 때 N 번 다시 그리는 깜빡임을 없앤다(리뷰 22-23). }
  if FUpdateCount > 0 then
  begin
    FUpdatePending := True;
    Exit;
  end;

  { 주의: 선택이 바뀐 것을 여기서 알아챈다 — 선택 필드에 대입하는 자리가 컨트롤마다
    열 곳 넘게 흩어져 있어 자리마다 얹으면 빠뜨린다. 재정의하지 않은 컨트롤은
    UIASelectionKey 가 센티널을 돌려주어 곧바로 빠진다(비교 한 번).
    주의: 파괴 중에는 파생 필드가 이미 해제됐을 수 있어 키를 읽지 않는다. }
  if not (csDestroying in ComponentState) then
  begin
    SyncUIASelection;
  end;

  inherited;
end;

procedure TCustomControl.PaintWindow(DC: HDC);
begin
  { 주의: <b>덧그리기는 같은 프레임에 싣는다.</b> Paint 가 EndDraw 로 한 번 내보낸 <b>뒤에</b>
    새 프레임을 열어 덧그리면 — 창 렌더타깃은 그때마다 화면에 내보내므로 <b>덧그림 없는 화면이
    한 번 비쳐</b> 깜빡인다. 그래서 BeginD2DPaint 가
    캔버스의 <c>BeforeEndDraw</c> 에 걸어 두고, Paint 끝의 EndDraw 가 커밋 직전에 부른다. }
  FInPaintWindow := True;
  FAfterPaintDone := False;
  { a form designer's surface draws its controls in the look of the application it designs: its theme over the IDE's }
  var LThemeOwner: IThemeScope := nil;
  if ThemeScopesInUse > 0 then
  begin
    var LStyleOwner := OwningStyleForm(Self);
    if (LStyleOwner <> nil) and not Supports(LStyleOwner, IThemeScope, LThemeOwner) then
    begin
      LThemeOwner := nil;
    end;
  end;

  if LThemeOwner <> nil then
  begin
    PushThemeScope(LThemeOwner.ThemeScope);
  end;

  try
    inherited;
  finally
    if LThemeOwner <> nil then
    begin
      PopThemeScope;
    end;

    FInPaintWindow := False;

    { 걸어 둔 것이 불리지 않았으면 다음 프레임(측정용 BeginD2DPaint 따위)에 새지 않게 걷는다. }
    if Assigned(FD2DCanvas) and (FD2DCanvas is TD2DCanvas) then
    begin
      TD2DCanvas(FD2DCanvas).BeforeEndDraw := nil;
    end;
  end;

  if not Assigned(FOnAfterPaint) or FAfterPaintDone then
  begin
    Exit;
  end;

  { 주의: 안전망 — Paint 가 EndDraw 에 닿지 않고 물러난 경우(그릴 것이 없다며 일찍 나간 컨트롤)만
    새 프레임을 열어 덧그린다. }
  if not BeginD2DPaint then
  begin
    Exit;
  end;

  // 처리기가 예외를 내도 프레임은 닫는다 — 닫지 않으면 다음 프레임이 열리지 않는다.
  var LDefault := True;
  try
    FOnAfterPaint(Self, FD2DCanvas, LDefault);
  finally
    FD2DCanvas.EndDraw;
  end;
end;

function TCustomControl.GetKeyBindings: TKeyBindings;
begin
  if not Assigned(FKeyBindings) then
  begin
    FKeyBindings := TKeyBindings.Create;
  end;

  Result := FKeyBindings;
end;

function TCustomControl.AddKeyEvent(AKey: Word; AProc: TKeyProc;
  AShift: TShiftState): TCustomControl;
begin
  GetKeyBindings.Add(AKey, AProc, AShift);
  Result := Self;
end;

procedure TCustomControl.ClearKeyEvents;
begin
  if Assigned(FKeyBindings) then
  begin
    FKeyBindings.Clear;
  end;
end;

procedure TCustomControl.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 등록된 핸들러를 <b>기본 처리보다 먼저</b> 검사한다 — 그래야 사용자가 컨트롤의 기본
    키 동작을 덮어쓸 수 있다. 처리했다고 표시하면 Key 를 0 으로 지워 상속 처리를 막는다. }
  if Assigned(FKeyBindings) and FKeyBindings.HandleKey(Self, Key, Shift) then
  begin
    Key := 0;
    Exit;
  end;

  inherited;
end;

procedure TCustomControl.DoEnter;
begin
  inherited;

  { 주의: <b>보조기술에 포커스 이동을 알린다.</b> 프로바이더는 <b>물었을 때</b> 답할 뿐이라,
    이것을 보내지 않으면 NVDA·내레이터·센스리더는 <b>화면이 그대로인 줄 안다</b> —
    자동화·시험에서는 멀쩡해 보이므로 <b>없다는 사실 자체가 안 드러난다</b>.
    주의: 여기 한 곳에 두어 파생 117종이 저절로 얻는다. 듣는 쪽이 없거나 프로바이더가 아직
    없으면 NotifyFocus 안에서 곧바로 빠진다(비용 없음). }
  { 안의 컨트롤이 받았으면 알리는 것은 그 컨트롤이다. }
  if Focused then
  begin
    FUIAHost.EnsureProvider(Self);
    LogUIANotify(nkFocus, UIA_AutomationFocusChangedEventId, Null, Null);
    FUIAHost.NotifyFocus;
  end;

  Invalidate;
end;

function TCustomControl.TakesEntry: Boolean;
begin
  Result := Perform(WM_GETDLGCODE, 0, 0) and
    (DLGC_BUTTON or DLGC_DEFPUSHBUTTON or DLGC_UNDEFPUSHBUTTON) = 0;
end;

procedure TCustomControl.DoExit;
begin
  inherited;

  Invalidate;
end;

procedure TCustomControl.LogUIANotify(AKind: TUIANotifyKind; AId: Cardinal;
  const AOld, ANew: OleVariant);
begin
  var LProc := UIANotifyLog;
  if not Assigned(LProc) then
  begin
    Exit;
  end;

  { 호스트가 어디서 걸러 낼지를 여기서 미리 가늠한다 — 판정 순서를 호스트와 맞춰
    두어야 로그와 실제가 어긋나지 않는다. }
  var LState := nsSent;
  if not FUIAHost.HasProvider then
  begin
    LState := nsNoProvider;
  end
  else
  if not UiaClientsAreListening then
  begin
    LState := nsNoListener;
  end
  else
  if AKind = nkProperty then
  begin
    { 타입이 다르면 비교가 예외를 낼 수 있다 — 계측 때문에 앱이 죽으면 안 된다. }
    try
      if VarSameValue(AOld, ANew) then
      begin
        LState := nsSameValue;
      end;
    except
      // 비교할 수 없으면 "다른 값"으로 본다(호스트도 그렇게 다룬다).
    end;
  end;

  LProc(Self, AKind, AId, AOld, ANew, LState);
end;

procedure TCustomControl.NotifyUIAProperty(APropertyId: Cardinal; const AOld, ANew: OleVariant);
begin
  { 주의: 프로바이더를 <b>먼저</b> 확보한다 — WM_GETOBJECT 가 통지보다 늦게 오면
    이 컨트롤의 첫 통지가 통째로 버려진다. }
  FUIAHost.EnsureProvider(Self);
  LogUIANotify(nkProperty, APropertyId, AOld, ANew);
  FUIAHost.NotifyPropertyChanged(APropertyId, AOld, ANew);
end;

procedure TCustomControl.NotifyUIAEvent(AEventId: Integer);
begin
  FUIAHost.EnsureProvider(Self);
  LogUIANotify(nkEvent, AEventId, Null, Null);
  FUIAHost.NotifyEvent(AEventId);
end;

procedure TCustomControl.NotifyUIAStructureChanged;
begin
  FUIAHost.EnsureProvider(Self);
  LogUIANotify(nkStructure, 0, Null, Null);
  FUIAHost.NotifyStructureChanged;
end;

procedure TControlOwnedCollection.Notify(AItem: TCollectionItem;
  AAction: TCollectionNotification);
begin
  inherited;

  { 주의: 항목이 <b>드나든 때만</b> 구조 변경이다. 프로퍼티 하나가 바뀌는 것은
    Update 로 오므로 여기 걸리지 않는다 — 거기서 보내면 값 변경까지
    구조 변경으로 알리게 된다. }
  if not (AAction in [cnAdded, cnExtracted, cnDeleting]) then
  begin
    Exit;
  end;

  var LOwner := GetOwner;
  if LOwner is TCustomControl then
  begin
    TCustomControl(LOwner).NotifyUIAStructureChanged;
  end;
end;

function TCustomControl.UIASelectionKey: NativeInt;
begin
  { 센티널 — 재정의하지 않은 컨트롤은 선택 동기화 자체를 하지 않는다. }
  Result := Low(NativeInt);
end;

procedure TCustomControl.SyncUIASelection;
begin
  var LKey := UIASelectionKey;
  if LKey = Low(NativeInt) then
  begin
    Exit;
  end;

  { 주의: 첫 회는 기록만 한다 — 기준선이 없으면 기동하자마자 한 번 쏜다. }
  if not FUIASelSeen then
  begin
    FUIASelSeen := True;
    FUIASelLast := LKey;
    Exit;
  end;

  if FUIASelLast = LKey then
  begin
    Exit;
  end;

  FUIASelLast := LKey;
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);
end;

procedure TCustomControl.CMEnabledChanged(var AMsg: TMessage);
begin
  inherited;

  { 주의: <b>활성/비활성이 바뀐 것을 보조기술에 알린다.</b> 프로바이더는 물었을 때만
    답하므로, 이것을 보내지 않으면 스크린리더는 <b>여전히 누를 수 있는 줄 안다</b>.
    에이전트도 마찬가지로 이미 꺼진 단추를 계속 후보로 둔다.
    주의: <see cref="NotifyUIAProperty"/> 를 여기 한 곳에 두어 파생 전체가 저절로 얻는다.

    주의: <c>CM_ENABLEDCHANGED</c> 는 <b>부모가 꺼져도</b> 온다 — 그때 이 컨트롤의
    <c>Enabled</c> 는 바뀌지 않았으므로 그대로 보내면 <b>거짓 통지</b>가 된다.
    직전 값과 견주어 실제로 달라진 때만 보낸다.
    주의: 기준을 <c>Enabled</c> 자기 값으로 잡은 것은 프로바이더의 폴백
    (<c>UIA_IsEnabledPropertyId</c> → <c>FControl.Enabled</c>)과 <b>같은 값을 보기 위해서</b>다.
    한쪽만 부모까지 따지면 보고와 통지가 어긋난다. }
  if FUIAEnabledLast <> Enabled then
  begin
    NotifyUIAProperty(UIA_IsEnabledPropertyId, FUIAEnabledLast, Enabled);
    FUIAEnabledLast := Enabled;
  end;

  { 주의: <b>다시 그린다.</b> VCL 은 <c>Enabled</c> 가 바뀌어도 창을 무효화하지 않는다 —
    표준 컨트롤은 OS 가 제 모습을 다시 그리지만 <b>우리는 직접 그리므로</b> 아무도 시키지
    않으면 <b>옛 모습이 그대로 남는다</b>. 증상은 「눌러도 안 되는데 켜져 보이다가, 마우스를
    올리면 그제야 회색이 된다」로 나타난다 — 호버가 무효화를 일으켜 우연히 갱신되는 것이다.
    주의: <see cref="Invalidate"/> 는 그릴 것이 없으면 값이 싸다 — 조건 없이 부른다. }
  Invalidate;
end;

constructor TCustomControl.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 첫 SC 컨트롤이 만들어질 때 한 번만 건다(참조 셈). SC 컨트롤이 없는 앱은 지불하지 않는다. }
  if not Assigned(GWheelDelivery) then
  begin
    GWheelDelivery := TWheelDelivery.Create;
  end;

  GWheelDelivery.Attach;

  FZoomFactor := 1;
  { 통지 기준선 — 생성 직후의 상태를 담아 둔다(기본 True). }
  FUIAEnabledLast := Enabled;

  FOpacity := 255;
  FUseTheme := True;
  FLastFontColor := Font.Color;

  { 상태 전환은 전역 기본값을 따른다. 이미 만들어진 컨트롤에는 영향이 없도록
    생성 시점에 한 번만 읽는다. }
  FAnimateStateChanges := AnimateStateChangesDefault;
  FVisualState := ssNormal;
  FPrevVisualState := ssNormal;
  FStateBlend := 1;
  FPartTrans := TPartTransition.Create(Self);

  ControlStyle := ControlStyle + [csOpaque];
  { DoubleBuffered 불필요 — D2D DC 렌더타겟이 자체 버퍼링.
    csOpaque + WMEraseBkgnd 처리(아래)로 리사이즈 시 흰 플리커 방지.
    주의: <b>부모의 더블 버퍼를 물려받지도 않는다.</b> TForm 이 DoubleBuffered 를 켜므로 그대로
      두면 VCL 이 그릴 때마다 메모리 DC·비트맵을 새로 만들고 한 번 더 복사한다 — D2D 버퍼 위에
      겹치는 헛일이다. GDI 로 직접 그리는 파생은 DoubleBuffered := True 를 스스로 켠다.
    주의: 창 없는 자식(라벨)이 들어오면 CMControlListChange 가 다시 켠다 — 없으면 호버마다 깜빡인다. }
  ParentDoubleBuffered := False;
  { 주의: <b>글꼴의 기준 DPI 를 <c>FCurrentPPI</c> 와 맞춘다 — 안 맞추면 두 번 스케일된다.</b>
    <c>TFont.Create</c> 는 <c>FPixelsPerInch := ScreenLogPixels</c>(시스템 DPI)로 태어나는데
    <c>TControl</c> 의 <c>FCurrentPPI</c> 는 <b>96</b> 으로 태어난다. 200% 화면에서
    <c>Size := 9</c> 는 그래서 <c>Height = -24</c> (이미 확대된 값)가 되는데, 이 컨트롤을
    <c>Parent</c> 에 붙이는 순간 VCL <c>TControl.SetParent</c> 가 <c>ScaleForPPI(192)</c> 를
    불러 <c>ChangeScale(192, 96)</c> 로 <b>한 번 더</b> 곱한다 — <c>Height = -48</c>,
    <c>Size = 18</c>. SC 컨트롤은 <c>D2D.SetFont(Font.Name, Font.Size)</c> 로 <b>pt</b> 를
    넘겨 그리므로 그대로 <b>글자만 두 배</b>가 된다.
    주의: <c>.dfm</c> 으로 스트리밍된 컨트롤은 <c>csLoading</c> 이라 <c>ScalingFlags</c> 를 쓰고,
      <c>Font</c> 가 <c>.dfm</c> 에 없으면 <c>sfFont</c> 가 빠져 <b>우연히</b> 맞는다 —
      그래서 <b>코드로 만든 컨트롤에서만</b> 드러난다.
    주의: <b><c>Size</c> 보다 먼저</b> 세워야 한다 — <c>Size</c> 세터가 이 값으로 <c>Height</c> 를 낸다. }
  Font.PixelsPerInch := 96;
  GiveFont(SLang('system.font'), 9);
  FBaseFontSize := Font.Size;
  { 주의: 96DPI <b>논리값</b>이다 — 쓰는 자리에서 <c>Sc()</c> 로 올린다.
    여기서 <c>Screen.PixelsPerInch</c> 로 올려 두면 두 가지가 틀린다:
    ①per-monitor 에서 그것은 <b>주 모니터</b> 값이라 다른 배율의 모니터에서 어긋나고,
    ②<c>ChangeScale</c> 이 이 필드를 재계산하지 않아 <b>DPI 가 바뀌어도 그대로</b>다. }
  FMinWidth := 80;
  FMinHeight := 40;
  FStyleCache := TDictionary<string, TResolvedStyle>.Create;
  RegisterThemeObserver(Self);
end;

destructor TCustomControl.Destroy;
begin
  if Assigned(GWheelDelivery) then
  begin
    GWheelDelivery.Detach;
  end;

  if TAppInfo.ShuttingDown then
    TCrashReport.Breadcrumb(ClassName + '.Destroy begin');

  FStyleCache.Free;

  { 진행 중인 부분 전환을 끊고 상태를 해제한다. }
  FreeAndNil(FPartTrans);

  { 키 바인딩은 지연 생성이라 nil 일 수 있다. }
  FreeAndNil(FKeyBindings);

  // UIA 프로바이더 정리: 내부 참조 무효화(FControl=nil) 후 UIA 프레임워크와 연결 해제.
  // 클라이언트의 잔여 참조가 이후 메서드를 호출해도 nil 가드로 UIA_E_ELEMENTNOTAVAILABLE 반환(dangling 차단).
  // SendMessage 컨텍스트 예외(RPC_E_CANTCALLOUT) 처리까지 TUIAHost.Release 안에 있다.
  FUIAHost.Release;

  UnregisterThemeObserver(Self);
  RestoreParkedCanvas;
  FreeAndNil(FForeignCanvas);
  FreeAndNil(FD2DCanvas);

  inherited;
end;

procedure TCustomControl.ApplyLanguage;
begin
  { 서브클래스에서 오버라이드 }
end;

function TCustomControl.UIAAutomationId: string;
begin
  // 미지정이면 빈 문자열 — 프로바이더(TUIAProvider.RootAutomationId)가 컴포넌트 Name 으로 폴백한다.
  Result := FAutomationId;
end;

procedure TCustomControl.ApplyTheme;
begin
  ThemeChanged;
end;

procedure TCustomControl.RestoreParkedCanvas;
begin
  if FParkedCanvas <> nil then
  begin
    FD2DCanvas := FParkedCanvas;
    FParkedCanvas := nil;
  end;
end;

procedure TCustomControl.HandleFrameLost;
begin
  if HandleAllocated and not (csDestroying in ComponentState) then
  begin
    Invalidate;
  end;
end;

function TCustomControl.SubstituteCanvas(ACanvas: TD2DCanvas): TD2DCanvas;
begin
  Result := FD2DCanvas;
  FD2DCanvas := ACanvas;
end;

function TCustomControl.BeginD2DPaint: Boolean;
begin
  Result := False;
  if csDestroying in ComponentState then
    Exit;

  if (ClientWidth <= 0) or (ClientHeight <= 0) then
    Exit;

  { 창 없는 플랫폼: 폼이 연 프레임(PaintTarget, Paint 안에서만 있다)에 얹혀 그린다 — 창 렌더타깃·
    DC 캔버스 전환과 갱신 영역 클립이 없다(플랫폼 프레임은 통째로 그려진다). }
  var LTarget := PaintTarget;
  if LTarget = nil then
    Exit;

  if FD2DCanvas = nil then
  begin
    FD2DCanvas := TD2DCanvas.Create;
  end;

  var LBase: TD2D1Matrix3x2F;
  LTarget.GetTransform(LBase);
  FD2DCanvas.AttachSharedFrame(LTarget, LBase);
  if not FD2DCanvas.BeginDraw then
    Exit;

  FD2DCanvas.OnFrameLost := HandleFrameLost;
  PrepareCanvasFont;
  FD2DCanvas.GlobalAlpha := FOpacity / 255;
  if FOpacity < 255 then
  begin
    FD2DCanvas.FadeBaseColor := ParentBgColor;
  end
  else
  begin
    FD2DCanvas.FadeBaseColor := clNone;
  end;
  Result := True;
end;

function TCustomControl.CanvasOpacity: Single;
begin
  Result := FOpacity / 255;
end;

procedure TCustomControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 재정의한 컨트롤만 그린다 — 베이스는 그릴 것이 없다. }
end;

type
  TD2DPaintHook = procedure(ACanvas: TD2DCanvas) of object;

{ 코드 주소를 점프 스텁 너머의 실제 함수로 — 다른 패키지(.fpl)의 클래스 VMT 에는 가져온 메서드가
  <b>가져오기 스텁</b>(jmp [rip+disp32])의 주소로 들어 있다. 이 패키지 안의 <c>@TGraphicControl.DoPaintD2D</c>
  는 실제 함수 주소라, 그대로 비교하면 「재정의하지 않았음」을 못 알아본다(vclx 의 TDivider·TLine·TRuler 가
  DoPaint 대신 빈 DoPaintD2D 로 가서 아무것도 그리지 않던 원인). }
function RealCodeAddress(ACode: Pointer): Pointer;
begin
  Result := ACode;
  for var I := 1 to 4 do
  begin
    if Result = nil then
      Exit;
    var LBytes := PByte(Result);
    if (LBytes[0] = $FF) and (LBytes[1] = $25) then
      { jmp qword ptr [rip + disp32]: the address in the slot after the instruction }
      Result := PPointer(LBytes + 6 + PInteger(LBytes + 2)^)^
    else if LBytes[0] = $E9 then
      { jmp rel32 }
      Result := LBytes + 5 + PInteger(LBytes + 1)^
    else
      Exit;
  end;
end;

procedure DrawGdiOnFrame(const ATarget: ID2D1RenderTarget; ACanvas: Vcl.Graphics.TCanvas; const ARect: TRect;
  ATransparent: Boolean; const ADraw: TProc);
begin
  if ARect.IsEmpty or (ATarget = nil) then
    Exit;

  { pixels of the frame for one of the control's units }
  var DpiX, DpiY: Single;
  ATarget.GetDpi(DpiX, DpiY);
  var Scale := EnsureRange(DpiX / 96, 0.25, 8);
  var PaintWidth := Ceil(ARect.Width * Scale);
  var PaintHeight := Ceil(ARect.Height * Scale);

  var Info := Default(TBitmapInfo);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := PaintWidth;
  Info.bmiHeader.biHeight := -PaintHeight;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  Info.bmiHeader.biCompression := BI_RGB;

  var Bits: array[Boolean] of PCardinal := [nil, nil];
  var Pictures: array[Boolean] of HBITMAP := [0, 0];
  try
    for var OnWhite := False to ATransparent do
    begin
      var Pixels: Pointer := nil;
      Pictures[OnWhite] := CreateDIBSection(0, Info, DIB_RGB_COLORS, Pixels, 0, 0);
      if Pictures[OnWhite] = 0 then
        Exit;
      Bits[OnWhite] := Pixels;
      var MemoryDC := CreateCompatibleDC(0);
      var Before := SelectObject(MemoryDC, Pictures[OnWhite]);
      if OnWhite then
        PatBlt(MemoryDC, 0, 0, PaintWidth, PaintHeight, WHITENESS);
      SetGraphicsMode(MemoryDC, GM_ADVANCED);
      var Transform := Default(XFORM);
      Transform.eM11 := Scale;
      Transform.eM22 := Scale;
      Transform.eDx := -ARect.Left * Scale;
      Transform.eDy := -ARect.Top * Scale;
      SetWorldTransform(MemoryDC, Transform);

      var ContextBefore := TDrawnCanvas(ACanvas).BeginContext(MemoryDC);
      try
        ADraw();
      finally
        TDrawnCanvas(ACanvas).EndContext(ContextBefore);
        GdiFlush;
        SelectObject(MemoryDC, Before);
        DeleteDC(MemoryDC);
      end;
    end;

    if ATransparent then
    begin
      { premultiplied: the picture on black, with the alpha the two tell }
      var OnBlack := Bits[False];
      var White := Bits[True];
      for var I := 1 to PaintWidth * PaintHeight do
      begin
        var Dark := OnBlack^;
        var Light := White^;
        var Clear := (Integer(Light and $FF) - Integer(Dark and $FF) +
          Integer((Light shr 8) and $FF) - Integer((Dark shr 8) and $FF) +
          Integer((Light shr 16) and $FF) - Integer((Dark shr 16) and $FF)) div 3;
        var Alpha := Cardinal(255 - EnsureRange(Clear, 0, 255));
        OnBlack^ := (Alpha shl 24) or (Min((Dark shr 16) and $FF, Alpha) shl 16) or
          (Min((Dark shr 8) and $FF, Alpha) shl 8) or Min(Dark and $FF, Alpha);
        Inc(OnBlack);
        Inc(White);
      end;
    end;

    var Properties := Default(D2D1_BITMAP_PROPERTIES);
    Properties.pixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
    Properties.pixelFormat.alphaMode := if ATransparent then D2D1_ALPHA_MODE_PREMULTIPLIED else D2D1_ALPHA_MODE_IGNORE;
    Properties.dpiX := 96;
    Properties.dpiY := 96;
    var Size := Default(D2D_SIZE_U);
    Size.width := PaintWidth;
    Size.height := PaintHeight;
    var Picture: ID2D1Bitmap := nil;
    if Succeeded(ATarget.CreateBitmap(Size, Bits[False], PaintWidth * 4, Properties, Picture)) then
    begin
      var Destination := Default(D2D_RECT_F);
      Destination.left := ARect.Left;
      Destination.top := ARect.Top;
      Destination.right := ARect.Left + PaintWidth / Scale;
      Destination.bottom := ARect.Top + PaintHeight / Scale;
      ATarget.DrawBitmap(Picture, @Destination);
    end;
  finally
    for var OnWhite := False to True do
      if Pictures[OnWhite] <> 0 then
        DeleteObject(Pictures[OnWhite]);
  end;
end;

procedure TCustomControl.Paint;
begin
  { 주의: <b>DoPaintD2D 를 재정의한 컨트롤에서만</b> 프레임을 연다. 안 그러면 Paint 를 직접 재정의하고
    맨 앞에서 inherited 를 부르는 기존 컨트롤이 빈 프레임을 한 번 내보내 깜빡인다. }
  var LHook: TD2DPaintHook := DoPaintD2D;

  if RealCodeAddress(TMethod(LHook).Code) = RealCodeAddress(@TCustomControl.DoPaintD2D) then
  begin
    inherited;

    Exit;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  { 주의: BeginD2DPaint 로 연 프레임은 반드시 EndDraw 로 닫는다 — 안 닫으면 아무것도 화면에 나오지 않는다. }
  try
    { opacity: 스타일시트가 정하면 컨트롤 전체를 그 투명도의 레이어에 그린다 }
    var LStyleOpacity := ResolvedStyle(FVisualState).Opacity;
    if (LStyleOpacity >= 0) and (LStyleOpacity < 1) then
    begin
      D2D.PushLayer(ClientRect, 0, LStyleOpacity);
      try
        DoPaintD2D(D2D);
      finally
        D2D.PopClip;
      end;
    end
    else
    begin
      DoPaintD2D(D2D);
    end;
  finally
    D2D.EndDraw;
  end;
end;

{ CSS 의 cursor 이름을 커서로 }
function CssCursor(const AName: string; out ACursor: TCursor): Boolean;
begin
  Result := True;
  if (AName = 'pointer') or (AName = 'grab') then ACursor := crHandPoint
  else if AName = 'text' then ACursor := crIBeam
  else if (AName = 'default') or (AName = 'auto') then ACursor := crArrow
  else if (AName = 'wait') or (AName = 'progress') then ACursor := crHourGlass
  else if AName = 'not-allowed' then ACursor := crNo
  else if (AName = 'move') or (AName = 'all-scroll') then ACursor := crSizeAll
  else if (AName = 'ew-resize') or (AName = 'col-resize') then ACursor := crSizeWE
  else if (AName = 'ns-resize') or (AName = 'row-resize') then ACursor := crSizeNS
  else if AName = 'nesw-resize' then ACursor := crSizeNESW
  else if AName = 'nwse-resize' then ACursor := crSizeNWSE
  else if AName = 'crosshair' then ACursor := crCross
  else if AName = 'help' then ACursor := crHelp
  else Result := False;
end;

function TCustomControl.CursorAt(X, Y: Single): TCursor;
begin
  Result := inherited CursorAt(X, Y);
  if Result <> crDefault then
    Exit;
  var LName := ResolvedStyle(FVisualState).CursorName;
  var LCursor: TCursor;
  if (LName <> '') and CssCursor(LName, LCursor) then
    Result := LCursor;
end;

procedure TCustomControl.CreateParams(var Params: TCreateParams);
begin
  inherited;

  { 자식 컨트롤을 받는 컨테이너는 Tab 키가 내부를 탐색할 수 있도록 설정 }
  if csAcceptsControls in ControlStyle then
    Params.ExStyle := Params.ExStyle or WS_EX_CONTROLPARENT;

  { 자식 컨트롤 영역을 부모 paint 에서 제외 — 자식 위에 덮어 그리며 생기는 깜빡임 방지
    (예: 툴바 호버 상태 변경 → 전체 invalidate → 자식 SpinEdit 영역 재도색) }
  Params.Style := Params.Style or WS_CLIPCHILDREN;
end;

procedure TCustomControl.CreateWnd;
begin
  inherited;

  if not FAfterCreateWndDone then
  begin
    FAfterCreateWndDone := True;
    DoAfterCreateWnd;
  end;
end;

procedure TCustomControl.DestroyWnd;
begin
  { 주의: 창이 다시 만들어지면(RecreateWnd) 핸들이 바뀐다 — 옛 창에 묶인 렌더타깃에 그리면
    아무것도 보이지 않는다. 다음 그리기의 InitD2D 가 새 창으로 다시 만든다. }
  RestoreParkedCanvas;
  if FD2DCanvas is TD2DHwndCanvas then
  begin
    FreeAndNil(FD2DCanvas);
  end;

  inherited;
end;

procedure TCustomControl.DoAfterCreateWnd;
begin
  { 서브클래스에서 오버라이드 — TWinControl 자식 생성 등 }
end;

function TCustomControl.HitTestEdge(AX, AY: Integer): TResizeEdge;
begin
  { 주의: 히트 폭은 96DPI 논리값이다 — IsOnEdge 와 같은 Sc() 로 올린다. }
  var LZone := Sc(CResizeHitZone);

  { 우선순위: Left → Right → Top → Bottom }
  if (reLeft in FResizeEdges) and (AX < LZone) then
    Result := reLeft
  else
  if (reRight in FResizeEdges) and (AX >= ClientWidth - LZone) then
    Result := reRight
  else
  if (reTop in FResizeEdges) and (AY < LZone) then
    Result := reTop
  else
  if (reBottom in FResizeEdges) and (AY >= ClientHeight - LZone) then
    Result := reBottom
  else
    Result := reLeft; { fallback — IsOnEdge로 먼저 체크하므로 도달하지 않음 }
end;

function TCustomControl.WantsHwndCanvas: Boolean;
begin
  Result := False;   { 창 없는 플랫폼: 컨트롤마다 창 렌더타깃이 없다 }
  Exit;
  Result := UseHwndRenderTarget and not FHasGraphicChild and not (csDesigning in ComponentState);

  { 주의: 창 렌더타깃은 창 전체 크기의 텍스처를 잡는다. 한 변이 장치의 최대 텍스처(16384)를 넘는 컨트롤 —
    스크롤 상자 안에 통째로 펼친 긴 컨트롤 — 은 타깃을 만들지 못해 영영 그려지지 않는다. 그런 컨트롤은
    그릴 영역만 잡는 DC 캔버스로 그린다. }
  if Result and HandleAllocated and ((ClientWidth > 16384) or (ClientHeight > 16384)) then
  begin
    Result := False;
  end;
end;

procedure TCustomControl.InitD2D;
begin
  if (FD2DCanvas <> nil) or (csDestroying in ComponentState) then
    Exit;

  { 창이 아직 없으면(재기만 하는 경로) DC 캔버스로 시작한다 — BeginD2DPaint 가 첫 그리기에서
    창 캔버스로 바꾼다. }
  if WantsHwndCanvas and HandleAllocated then
  begin
    FD2DCanvas := TD2DHwndCanvas.Create(Handle);
  end
  else
  begin
    FD2DCanvas := TD2DCanvas.Create;
  end;

  PrepareCanvasFont;
end;

function TCustomControl.IsOnEdge(AX, AY: Integer): Boolean;
begin
  Result := False;
  if FResizeEdges = [] then
    Exit;

  var LZone := Sc(CResizeHitZone);

  if (reLeft in FResizeEdges) and (AX < LZone) then
    Exit(True);

  if (reRight in FResizeEdges) and (AX >= ClientWidth - LZone) then
    Exit(True);

  if (reTop in FResizeEdges) and (AY < LZone) then
    Exit(True);

  if (reBottom in FResizeEdges) and (AY >= ClientHeight - LZone) then
    Exit(True);
end;

function TCustomControl.MeasureTextHeight(const AText: string): Integer;
begin
  if AText = '' then
    Exit(0);

  { 주의: <b>재려고 캔버스를 만들지 않는다.</b> <c>TD2DCanvas</c> 하나가 <b>70ms</b> 다
    (D2D DC 렌더타깃을 만든다). 아직 한 번도 그리지 않은 컨트롤이
    글자를 재려고 그 값을 치르면, 화면에 나오기도 <b>전에</b> 기동이 그만큼 늦어진다.
    그리기용 캔버스가 이미 있으면 그것으로 재고(같은 준비를 거쳐야 잰 값과 그린 값이 맞는다),
    없으면 <b>공용 측정 캔버스</b>를 빌려 쓴다 — 그리기용은 정말 그릴 때 만들어진다. }  if FD2DCanvas <> nil then
  begin
    { 주의: 재기와 그리기가 같은 준비를 거쳐야 한다 — MeasureTextWidth 의 주석 참조. }
    PrepareCanvasFont;

    Exit(FD2DCanvas.TextHeight(AText));
  end;

  var LMeasure := MeasureBegin(CurrentPPI);
  try
    LMeasure.Zoom := FZoomFactor;
    LMeasure.SetFont(Font.Name, Font.Size);

    Result := LMeasure.TextHeight(AText);
  finally
    MeasureEnd;
  end;
end;

function TCustomControl.AddControl<T>(const AName, AText: string;
  AX, AY, AW, AH: Integer): T;
begin
  var LCtl := TControlClass(GetTypeData(TypeInfo(T))^.ClassType).Create(Self);
  Result := T(LCtl);

  if AName <> '' then
  begin
    { 이름 충돌은 화면에 붙기 전에 드러나는 편이 낫다 — Parent 보다 먼저 건다. }
    LCtl.Name := AName;
  end;

  LCtl.Parent := Self;   { 주의: Parent 를 가장 먼저 — 핸들이 필요한 호출이 그 뒤에 온다 }
  LCtl.SetBounds(Sc(AX), Sc(AY), Sc(AW), Sc(AH));

  ApplyDisplayText(LCtl, AText);
end;

function TCustomControl.AddControl<T>(const AName, AText: string;
  AAlign: TAlign): T;
begin
  var LCtl := TControlClass(GetTypeData(TypeInfo(T))^.ClassType).Create(Self);
  Result := T(LCtl);

  if AName <> '' then
  begin
    LCtl.Name := AName;
  end;

  LCtl.Parent := Self;
  LCtl.Align := AAlign;

  ApplyDisplayText(LCtl, AText);
end;

function TCustomControl.SetDisplayText(const AValue: string): Boolean;
begin
  { 글자를 받는 컨트롤만 재정의한다 — 여기서는 받지 않았다고 알린다. }
  Result := False;
end;

function TCustomControl.MeasureTextWidth(const AText: string): Integer;
begin
  if AText = '' then
    Exit(0);

  { 주의: <b>재려고 캔버스를 만들지 않는다.</b> <c>TD2DCanvas</c> 하나가 <b>70ms</b> 다
    (D2D DC 렌더타깃을 만든다). 아직 한 번도 그리지 않은 컨트롤이
    글자를 재려고 그 값을 치르면, 화면에 나오기도 <b>전에</b> 기동이 그만큼 늦어진다.
    그리기용 캔버스가 이미 있으면 그것으로 재고(같은 준비를 거쳐야 잰 값과 그린 값이 맞는다),
    없으면 <b>공용 측정 캔버스</b>를 빌려 쓴다 — 그리기용은 정말 그릴 때 만들어진다. }  if FD2DCanvas <> nil then
  begin
    { 주의: 그리기와 <b>같은</b> 준비 — 배율을 빠뜨리면 잰 폭보다 그린 글자가 넓어진다. }
    PrepareCanvasFont;

    Exit(FD2DCanvas.TextWidth(AText));
  end;

  var LMeasure := MeasureBegin(CurrentPPI);
  try
    LMeasure.Zoom := FZoomFactor;
    LMeasure.SetFont(Font.Name, Font.Size);
    { 그릴 때와 같은 규칙: '&' 를 글자로 그리는 컨트롤은 글자로 잰다 }
    LMeasure.LiteralText := DrawsLiteralText;

    Result := LMeasure.TextWidth(AText);
  finally
    LMeasure.LiteralText := False;
    MeasureEnd;
  end;
end;

procedure TCustomControl.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and (FResizeEdges <> []) and IsOnEdge(AX, AY) then
  begin
    FResizeDragging := True;
    FResizeDragEdge := HitTestEdge(AX, AY);

    case FResizeDragEdge of
    reLeft:
      begin
        FResizeDragStart := ClientToScreen(Point(AX, 0)).X;
        FResizeDragOriginal := Width;
      end;
    reRight:
      begin
        FResizeDragStart := ClientToScreen(Point(AX, 0)).X;
        FResizeDragOriginal := Width;
      end;
    reTop:
      begin
        FResizeDragStart := ClientToScreen(Point(0, AY)).Y;
        FResizeDragOriginal := Height;
      end;
    reBottom:
      begin
        FResizeDragStart := ClientToScreen(Point(0, AY)).Y;
        FResizeDragOriginal := Height;
      end;
    end;

    MouseCapture := True;
    Exit;
  end;

  { 좌클릭 시 포커스 이동 — TabStop(=포커스 대상으로 의도된) 컨트롤만 대상.
    툴바 플랫버튼·팝업 콘텐츠(TabStop=False)는 제외돼 포커스를 빼앗지 않는다.
    이로써 클릭/Tab 어느 경로로든 포커스 진입점이 일관된다. }
  if (AButton = mbLeft) and TabStop and FocusOnClick and not Focused and CanFocus then
    SetFocus;

  inherited;
end;

procedure TCustomControl.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if FResizeDragging then
  begin
    case FResizeDragEdge of
    reLeft:
      begin
        var LScreenPos := ClientToScreen(Point(AX, 0)).X;
        var LDelta := FResizeDragStart - LScreenPos;
        var LNewSize := Max(Sc(FMinWidth), FResizeDragOriginal + LDelta);

        if Align in [alNone] then
          Left := Left - (LNewSize - Width);

        Width := LNewSize;
      end;
    reRight:
      begin
        var LScreenPos := ClientToScreen(Point(AX, 0)).X;
        var LDelta := LScreenPos - FResizeDragStart;
        Width := Max(Sc(FMinWidth), FResizeDragOriginal + LDelta);
      end;
    reTop:
      begin
        var LScreenPos := ClientToScreen(Point(0, AY)).Y;
        var LDelta := FResizeDragStart - LScreenPos;
        var LNewSize := Max(Sc(FMinHeight), FResizeDragOriginal + LDelta);

        if Align in [alNone] then
          Top := Top - (LNewSize - Height);

        Height := LNewSize;
      end;
    reBottom:
      begin
        var LScreenPos := ClientToScreen(Point(0, AY)).Y;
        var LDelta := LScreenPos - FResizeDragStart;
        Height := Max(Sc(FMinHeight), FResizeDragOriginal + LDelta);
      end;
    end;

    Exit;
  end;

  inherited;
end;

procedure DesignSelect(AControl: TControl; AItem: TPersistent);
begin
  if Assigned(DesignHooks.Select) and Assigned(AItem) then
  begin
    DesignHooks.Select(AControl, AItem);
  end;
end;

procedure DesignEdit(AControl: TControl);
begin
  if Assigned(DesignHooks.Edit) then
  begin
    DesignHooks.Edit(AControl);
  end;
end;

procedure DesignModified(AControl: TControl);
begin
  var LForm := Vcl.WinForms.GetParentForm(AControl);
  if Assigned(LForm) and Assigned(LForm.Designer) then
  begin
    LForm.Designer.Modified;
  end;
end;

type
  { ActionLink(protected)를 읽는 접근자. }
  TClickControlAccess = class(TControl);

procedure DispatchControlClick(AControl: TControl; const AHandler: TNotifyEvent);
begin
  var LLink := TClickControlAccess(AControl).ActionLink;
  var LAction := AControl.Action;

  { 처리기가 따로 달려 있으면(액션의 OnExecute 가 아닌 것) 그것이 이긴다 — TControl.Click 과 같은 규칙. }
  if Assigned(AHandler) and Assigned(LAction) and
     ((TMethod(AHandler).Code <> TMethod(LAction.OnExecute).Code) or
      (TMethod(AHandler).Data <> TMethod(LAction.OnExecute).Data)) then
  begin
    AHandler(AControl);
    Exit;
  end;

  if not (csDesigning in AControl.ComponentState) and Assigned(LLink) then
  begin
    LLink.Execute(AControl);
    Exit;
  end;

  if Assigned(AHandler) then
  begin
    AHandler(AControl);
  end;
end;

function TCustomControl.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;
end;

function TCustomControl.DesignOwnsMouse: Boolean;
begin
  Result := False;
end;

procedure TCustomControl.DesignItemClick(AItem: TPersistent);
begin
end;

procedure TCustomControl.DesignMoveItem(AItem, ATarget: TPersistent);
begin
  if not (AItem is TCollectionItem) or not (ATarget is TCollectionItem) or (AItem = ATarget) then
  begin
    Exit;
  end;

  var LFrom := TCollectionItem(AItem);
  var LTo := TCollectionItem(ATarget);
  if LFrom.Collection <> LTo.Collection then
  begin
    Exit;
  end;

  LFrom.Index := LTo.Index;
  Invalidate;
  DesignModified(Self);
  DesignSelect(Self, LFrom);
end;

function TCustomControl.DesignItemRect(AItem: TPersistent): TRect;
const
  STEP = 4;
begin
  Result := TRect.Empty;
  var LFound := False;
  var Y := 0;
  while Y < ClientHeight do
  begin
    var X := 0;
    while X < ClientWidth do
    begin
      if DesignItemAt(X, Y) = AItem then
      begin
        if not LFound then
        begin
          Result := Rect(X, Y, X + STEP, Y + STEP);
          LFound := True;
        end
        else
        begin
          Result.Union(Rect(X, Y, X + STEP, Y + STEP));
        end;
      end;

      Inc(X, STEP);
    end;

    Inc(Y, STEP);
  end;
end;

procedure TCustomControl.DesignDropMark(AShow: Boolean);
begin
  if (AShow = FDesignMarkShown) or FDesignDropRect.IsEmpty or not HandleAllocated then
  begin
    Exit;
  end;

  var DC := GetDC(Handle);
  try
    var R := FDesignDropRect;
    DrawFocusRect(DC, R);
    InflateRect(R, -1, -1);
    DrawFocusRect(DC, R);
  finally
    ReleaseDC(Handle, DC);
  end;

  FDesignMarkShown := AShow;
end;

procedure TCustomControl.DesignDropItem(AItem: TPersistent; AX, AY: Integer);
begin
  DesignMoveItem(AItem, DesignItemAt(AX, AY));
end;

procedure TCustomControl.CMDesignHitTest(var AMsg: TCMDesignHitTest);
begin
  AMsg.Result := 0;

  if Assigned(FDesignDownItem) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  if (AMsg.Keys and MK_LBUTTON) = 0 then
  begin
    Exit;
  end;

  if Assigned(DesignItemAt(AMsg.XPos, AMsg.YPos)) then
  begin
    AMsg.Result := 1;
  end;
end;

function TCustomControl.DesignMouse(var AMessage: TMessage): Boolean;
begin
  Result := False;

  var LPt := Point(SmallInt(LoWord(Cardinal(AMessage.LParam))), SmallInt(HiWord(Cardinal(AMessage.LParam))));
  var LOwn := DesignOwnsMouse;

  case AMessage.Msg of
    WM_LBUTTONDOWN:
      begin
        var LItem := DesignItemAt(LPt.X, LPt.Y);
        if not Assigned(LItem) then
        begin
          Exit;
        end;

        FDesignDownItem := LItem;
        FDesignDownPt := LPt;
        FDesignDragging := False;
        FDesignLastItem := LItem;

        { 스스로 처리하는 컨트롤은 놓은 뒤에 고른다(WndProc) — 디자이너가 마우스를 넘겨줄 때 컨트롤 자신을
          고르므로 먼저 골라 두면 덮이고, 누르는 중에 고르면 디자이너가 마우스를 끊어 컨트롤의 끌기가 취소된다. }
        if LOwn then
        begin
          Exit;
        end;

        DesignSelect(Self, LItem);
        MouseCapture := True;
        DesignItemClick(LItem);
        Result := True;
      end;

    WM_LBUTTONDBLCLK:
      begin
        if not Assigned(DesignItemAt(LPt.X, LPt.Y)) then
        begin
          Exit;
        end;

        { 컴포넌트 편집기를 연다 — 컴포넌트를 더블클릭한 것과 같다(열 디자이너·항목 편집기). }
        DesignEdit(Self);
        Result := True;
      end;

    WM_MOUSEMOVE:
      begin
        if not Assigned(FDesignDownItem) or LOwn then
        begin
          Exit;
        end;

        if not FDesignDragging and
           ((Abs(LPt.X - FDesignDownPt.X) > 4) or (Abs(LPt.Y - FDesignDownPt.Y) > 4)) then
        begin
          FDesignDragging := True;
        end;

        if FDesignDragging then
        begin
          Winapi.Windows.SetCursor(Screen.Cursors[crDrag]);

          { 놓일 자리 — 대상이 바뀔 때만 다시 구한다. }
          var LTarget := DesignItemAt(LPt.X, LPt.Y);
          if LTarget <> FDesignDropTarget then
          begin
            DesignDropMark(False);
            FDesignDropTarget := LTarget;
            FDesignDropRect := TRect.Empty;
            if Assigned(LTarget) and (LTarget <> FDesignDownItem) then
            begin
              FDesignDropRect := DesignItemRect(LTarget);
            end;

            DesignDropMark(True);
          end;
        end;

        Result := True;
      end;

    WM_LBUTTONUP:
      begin
        if not Assigned(FDesignDownItem) then
        begin
          Exit;
        end;

        { 주의: 스스로 처리하는 컨트롤은 놓기까지 받아야 한다 — 받을지는 상위 WndProc 안의 판정(CM_DESIGNHITTEST)이
          정하므로 지우는 것은 WndProc 가 그 뒤에 한다. }
        if LOwn then
        begin
          Exit;
        end;

        var LItem := FDesignDownItem;
        var LDragged := FDesignDragging;
        FDesignDownItem := nil;
        FDesignDragging := False;
        DesignDropMark(False);
        FDesignDropTarget := nil;
        FDesignDropRect := TRect.Empty;

        MouseCapture := False;
        if LDragged then
        begin
          DesignDropItem(LItem, LPt.X, LPt.Y);
        end;

        Result := True;
      end;

    WM_RBUTTONDOWN, WM_RBUTTONUP:
      begin
        { 방금 고른 요소 위에서만 요소 메뉴 — 다른 자리는 IDE 메뉴(컴포넌트)를 그대로 둔다. }
        var LItem := DesignItemAt(LPt.X, LPt.Y);
        if not Assigned(LItem) or (LItem <> FDesignLastItem) then
        begin
          Exit;
        end;

        if AMessage.Msg = WM_RBUTTONUP then
        begin
          DesignItemMenu(LItem, ClientToScreen(LPt));
        end;

        Result := True;
      end;

    WM_CAPTURECHANGED:
      begin
        { 다른 창이 마우스를 가져갔다(Esc·대화상자) — 끌기를 버린다. }
        if Assigned(FDesignDownItem) and not LOwn and (HWND(AMessage.LParam) <> Handle) then
        begin
          FDesignDownItem := nil;
          FDesignDragging := False;
          DesignDropMark(False);
          FDesignDropTarget := nil;
          FDesignDropRect := TRect.Empty;
        end;
      end;
  end;
end;

procedure TCustomControl.DesignItemMenu(AItem: TPersistent; const AScreenPt: TPoint);
const
  CMD_FRONT = 1;
  CMD_BACK = 2;
  CMD_DELETE = 3;
  CMD_EDIT = 4;

  function Flag(AEnabled: Boolean): UINT;
  begin
    Result := MF_STRING;
    if not AEnabled then
    begin
      Result := Result or MF_GRAYED;
    end;
  end;

begin
  { 주의: 네이티브 메뉴를 TPM_RETURNCMD 로 — 고른 명령을 그 자리에서 받는다(VCL TPopupMenu 는 나중에 WM_COMMAND 로 와서
    메뉴를 바로 풀 수 없다). }
  var LMenu := CreatePopupMenu;
  try
    if AItem is TCollectionItem then
    begin
      var LItem := TCollectionItem(AItem);
      AppendMenu(LMenu, Flag(LItem.Index > 0), CMD_FRONT, PChar(SRes(@SBaseDesign_Front)));
      AppendMenu(LMenu, Flag(LItem.Index < LItem.Collection.Count - 1), CMD_BACK, PChar(SRes(@SBaseDesign_Back)));
      AppendMenu(LMenu, MF_STRING, CMD_DELETE, PChar(SRes(@SBaseDesign_Delete)));
      AppendMenu(LMenu, MF_SEPARATOR, 0, nil);
    end;

    AppendMenu(LMenu, MF_STRING, CMD_EDIT, PChar(SRes(@SBaseDesign_Edit)));

    var LCmd := Integer(TrackPopupMenu(LMenu, TPM_RETURNCMD or TPM_RIGHTBUTTON, AScreenPt.X, AScreenPt.Y, 0,
      Handle, nil));
    case LCmd of
      CMD_FRONT, CMD_BACK:
        begin
          var LItem := TCollectionItem(AItem);
          if LCmd = CMD_FRONT then
          begin
            LItem.Index := LItem.Index - 1;
          end
          else
          begin
            LItem.Index := LItem.Index + 1;
          end;

          Invalidate;
          DesignModified(Self);
          DesignSelect(Self, LItem);
        end;

      CMD_DELETE:
        begin
          { 먼저 컨트롤을 고른다 — Object Inspector 가 지워질 항목을 들고 있으면 안 된다. }
          DesignSelect(Self, Self);
          FDesignLastItem := nil;
          AItem.Free;
          Invalidate;
          DesignModified(Self);
        end;

      CMD_EDIT:
        begin
          DesignEdit(Self);
        end;
    end;
  finally
    DestroyMenu(LMenu);
  end;
end;

function PopupContextMenu(AControl: TControl; AMenu: TComponent; const AMousePos: TPoint): Boolean;
var
  LMenu: IControlContextMenu;
  LPt: TPoint;
begin
  Result := False;
  if (AControl = nil) or not Supports(AMenu, IControlContextMenu, LMenu) then
  begin
    Exit;
  end;

  if (AMousePos.X = -1) and (AMousePos.Y = -1) then
  begin
    LPt := AControl.ClientToScreen(CenterPoint(AControl.ClientRect));
  end
  else
  begin
    LPt := AControl.ClientToScreen(AMousePos);
  end;

  Result := LMenu.PopupContext(AControl, LPt);
end;

function FontNeedsStoring(AFont: TFont; AParentFont: Boolean; ABaseSize: Integer): Boolean;
begin
  if AParentFont then
  begin
    Exit(False);
  end;

  { 주의: 비교 기준은 생성자가 세우는 값과 같아야 한다(TCustomControl·TGraphicControl.Create) —
    어긋나면 손대지 않은 컨트롤도 매번 글꼴을 쓰고, 반대로 바꾼 글꼴을 잃는다. }
  Result := not (SameText(AFont.Name, SLang('system.font')) and (AFont.Size = ABaseSize) and (AFont.Style = [])
    and (AFont.Color = clWindowText) and (AFont.Charset = DEFAULT_CHARSET) and (AFont.Pitch = fpDefault)
    and (AFont.Orientation = 0) and (AFont.Quality = fqDefault));
end;

procedure TCustomControl.DoContextPopup(AMousePos: TPoint; var AHandled: Boolean);
begin
  inherited DoContextPopup(AMousePos, AHandled);

  if FreedInEvent then
  begin
    Exit;
  end;

  { 델파이처럼 PopupMenu 에 건 메뉴를 띄운다. }
  if not AHandled and not (csDesigning in ComponentState) then
  begin
    if (PopupMenu = nil) and Assigned(DefaultMenuHook) then
      AHandled := DefaultMenuHook(Self, AMousePos)
    else
      AHandled := PopupContextMenu(Self, PopupMenu, AMousePos);
  end;
end;

function StoredUnlessDefault(AComponent: TComponent; AIsDefault: Boolean): Boolean;
begin
  Result := (csAncestor in AComponent.ComponentState) or not AIsDefault;
end;

procedure TWinControlFocusHelper.SetFocus;
begin
  if CanTakeFocus(Self) then
  begin
    inherited SetFocus;
  end;
end;

function FindModalScope(AControl: TControl): IModalScope;
begin
  Result := nil;
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  var LParent := AControl.Parent;
  while Assigned(LParent) and not (LParent is TCustomWinForm) do
  begin
    if Supports(LParent, IModalScope, Result) then
    begin
      Exit;
    end;

    LParent := LParent.Parent;
  end;
end;

function TCustomControl.IsSCFontStored: Boolean;
begin
  Result := KeepsOwnFont or (not FontIsTaken and FontNeedsStoring(Font, ParentFont, FDefaultFontSize));
end;

procedure TCustomControl.AfterConstruction;
begin
  inherited;

  FDefaultFontSize := Font.Size;
  FDefaultTabStop := TabStop;
  FDefaultShowHint := ShowHint;
  FDefaultParentShowHint := ParentShowHint;
end;

function TCustomControl.IsSCTabStopStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, TabStop = FDefaultTabStop);
end;

function TCustomControl.IsSCParentShowHintStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, ParentShowHint = FDefaultParentShowHint);
end;

function TCustomControl.IsSCShowHintStored: Boolean;
begin
  { 부모를 따르면 값은 부모에서 온다(VCL 규칙). 생성자가 이미 부모를 끊어 둔 컨트롤만 값을 비교한다 —
    부모를 따르는 것이 기본인 컨트롤은 VCL 처럼 끊긴 순간부터 쓴다. }
  if ParentShowHint then
  begin
    Exit(False);
  end;

  Result := StoredUnlessDefault(Self, (not FDefaultParentShowHint) and (ShowHint = FDefaultShowHint));
end;

procedure TCustomControl.WndProc(var AMessage: TMessage);
begin
  if (csDesigning in ComponentState) and DesignMouse(AMessage) then
  begin
    Exit;
  end;

  { 버튼이 하나도 눌리지 않은 채 마우스가 움직인다 — 끌기는 이미 끝났다. 버튼 떼기를 받지 못하고 남은 끌기 상태
    (끄는 도중 다른 창으로 넘어갔다 온 경우)를 여기서 내린다. }
  if (AMessage.Msg = WM_MOUSEMOVE) and
     ((AMessage.WParam and (MK_LBUTTON or MK_RBUTTON or MK_MBUTTON)) = 0) then
  begin
    CancelPointerTracking;
  end;

  // 마우스가 들어올 때 휠 배달이 아직 걸려 있는지 본다(TWheelDelivery.Ensure 참조).
  if (AMessage.Msg = CM_MOUSEENTER) and Assigned(GWheelDelivery) then
  begin
    GWheelDelivery.Ensure;
  end;

  { 주의: 처리기가 이 컨트롤을 해제했을 수 있다 — 디자인 중이 아니면 돌아온 뒤 자신을 읽지 않는다. }
  var LDesigning := csDesigning in ComponentState;
  inherited WndProc(AMessage);

  if not LDesigning or not Assigned(FDesignDownItem) then
  begin
    Exit;
  end;

  if AMessage.Msg = WM_LBUTTONUP then
  begin
    { 스스로 처리하는 컨트롤(그리드) — 놓기까지 끝난 뒤에 요소를 고른다. }
    var LItem := FDesignDownItem;
    FDesignDownItem := nil;
    FDesignDragging := False;
    DesignSelect(Self, LItem);
  end;
end;

procedure TCustomControl.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and FResizeDragging then
  begin
    FResizeDragging := False;
    MouseCapture := False;
    Exit;
  end;

  inherited;
end;

procedure TCustomControl.CancelResizeDrag;
begin
  if not FResizeDragging then
  begin
    Exit;
  end;

  FResizeDragging := False;

  // 능동 취소 경로(CM_CANCELMODE)에서 아직 캡처를 쥐고 있으면 해제한다.
  // WM_CAPTURECHANGED 는 이미 캡처가 넘어간 뒤이므로 GetCapture 체크로 재해제를 피한다.
  if HandleAllocated and (GetCapture = Handle) then
  begin
    MouseCapture := False;   // VCL CaptureControl 상태까지 동기화(MouseUp 과 대칭; raw ReleaseCapture 대신)
  end;
end;

procedure TCustomControl.WMCaptureChanged(var AMsg: TMessage);
begin
  // 다른 창이 마우스 캡처를 가져가면 리사이즈 드래그를 취소해 FResizeDragging 고착을 막는다.
  CancelResizeDrag;

  { 캡처를 <b>다른 창이 가져갔다</b> — 끌고 있던 것을 내린다.
    주의: 받는 창이 없는 경우(LParam = 0)는 여기서 내리지 않는다. VCL 은 캡처를 옮길 때 놓았다가 다시 잡으므로
    끌기를 막 시작한 순간에도 그 통지가 온다 — 그때 내리면 끌기가 시작하자마자 꺼진다. 그 경우(Alt+Tab 등)는
    버튼 없이 마우스가 움직일 때 WndProc 가 내린다. }
  if (AMsg.LParam <> 0) and (HWND(AMsg.LParam) <> WindowHandle) then
  begin
    CancelPointerTracking;
  end;

  inherited;
end;

procedure TCustomControl.CancelPointerTracking;
begin
  // 기반은 끌기 상태를 따로 들지 않는다.
end;

procedure TCustomControl.CMCancelMode(var AMsg: TCMCancelMode);
begin
  // 팝업/모달 등으로 VCL 이 모드 취소를 알리면 진행 중 리사이즈 드래그를 정리한다.
  CancelResizeDrag;

  if AMsg.Sender <> Self then
  begin
    CancelPointerTracking;
  end;

  inherited;
end;

function TCustomControl.EnsureStyleCacheFresh(out AScopeSheet: TStyleSheet; out AScopeGen: Integer): Boolean;
begin
  // 부모 폼이 IStyleScope 면 폼-로컬 시트를 전역 위에 캐스케이드(폼 우선)
  var LScope := OwningStyleForm(Self);
  AScopeSheet := nil;
  AScopeGen := 0;

  if LScope <> nil then
  begin
    AScopeSheet := LScope.ScopeStyleSheet;
    AScopeGen := LScope.ScopeStyleGen;
  end;

  var LThemeGen := ThemeGeneration;
  var LSheetGen := TStyleManager.Instance.SheetGeneration;

  { 무효화 판정 — 스탬프(테마 세대·앱 시트 세대·폼 스코프 시트·스코프 세대·StyleClass)가
    마지막 캐시 시점과 하나라도 다르면 전체를 비우고 다시 채운다. 이 다섯 값의 조합이
    ResolvedStyle 이 바뀔 수 있는 원인 전부다 — 테마 변경(ThemeChanged), 앱 시트
    재로드(TStyleManager.LoadFromText → SheetGeneration 증가), StyleClass 변경.
    주의: 스코프 시트/세대도 넣었다 — 폼-로컬 CSS 가 다시 로드되거나(ScopeStyleGen 증가) 컨트롤이
    다른 폼으로 재부모(reparent)되면(ScopeStyleSheet 포인터가 바뀜) 위 세 트리거만으로는
    잡히지 않는다. 여기서 값 비교가 아니라 "스탬프 전체 비교"로 처리하므로 ThemeChanged 를
    override 하고 inherited 를 안 부르는 서브클래스(실제로 존재 — TButton/TTabControl 등)가
    있어도 안전하다: 캐시 클리어를 가상 메서드 체인에 맡기지 않고, 조회 시점마다 직접 비교한다.
    주의: StyleCacheStampChanged(FColors 캐시를 스스로 들고 있는 TGrid/TStatusBar 등이 재사용)도
    바로 이 판정을 그대로 타므로, 무효화 조건이 두 곳에서 따로 정의되지 않는다. }
  Result := (FStyleCacheThemeGen <> LThemeGen) or (FStyleCacheSheetGen <> LSheetGen) or
     (FStyleCacheScopeSheet <> AScopeSheet) or (FStyleCacheScopeGen <> AScopeGen) or
     (FStyleCacheStyleClass <> FStyleClass);

  if Result then
  begin
    FStyleCache.Clear;
    FStyleCacheThemeGen := LThemeGen;
    FStyleCacheSheetGen := LSheetGen;
    FStyleCacheScopeSheet := AScopeSheet;
    FStyleCacheScopeGen := AScopeGen;
    FStyleCacheStyleClass := FStyleClass;
  end;
end;

procedure KeepTextReadable(var AStyle: TResolvedStyle; AGround: TColor);
begin
  if AStyle.FgOverChosen then
  begin
    Exit;
  end;

  var LThemeText := Theme('text');
  if (AStyle.Fg <> clNone) and (AStyle.Fg <> LThemeText) then
  begin
    Exit;
  end;

  var LReadable := ReadableTextColor(LThemeText, AGround);
  if LReadable <> LThemeText then
  begin
    AStyle.Fg := LReadable;
  end;
end;

{ 테마를 따르지 않기로 한 컨트롤 — 앱이 <b>정한</b> Color·Font.Color 를 테마색 대신 쓴다. 컨트롤마다 손대지 않고 한 곳에서
  끝난다.
  주의: 바탕과 글자는 늘 같은 쪽에서 나온다. 둘 다 정하지 않았으면 둘 다 테마이고(속성의 처음 값인 Windows 색을 바탕에만 쓰면
  어두운 테마에서 밝은 바탕에 밝은 글자가 된다), 바탕만 정했으면 글자는 그 바탕에서 읽히는 색이다.
  주의: 캐시에 넣기 전이 아니라 <b>돌려주기 직전</b>에 메운다 — Color/Font.Color 는 실행 중에
  바뀔 수 있는데, 캐시에 구워 두면 그 변경이 반영되지 않는다.
  AWhole: 컨트롤 자신의 바탕이고 정한 색을 그대로 칠하는 컨트롤이다(부분은 시트가 비워 둔 자리만 메운다). }
procedure ApplyNoTheme(var AStyle: TResolvedStyle; AColorChosen, AFontChosen, AWhole: Boolean; ABg, AFg: TColor);
begin
  var LOnChosen := AColorChosen and not AStyle.BgOverChosen and (AWhole or (AStyle.Bg = clNone));
  if LOnChosen then
  begin
    AStyle.Bg := ABg;
  end;

  if AStyle.FgOverChosen then
  begin
    Exit;
  end;

  if AFontChosen then
  begin
    if AStyle.Fg = clNone then
    begin
      AStyle.Fg := AFg;
    end;
  end
  else
  if LOnChosen and ((AStyle.Fg = clNone) or (AStyle.Fg = Theme('text'))) then
  begin
    AStyle.Fg := TextColorOn(ABg);
  end;
end;

function TCustomControl.CachedResolvedStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;
begin
  // 디자인 시점이면 전역 디자인 스타일시트를 1회 로드(디자이너 WYSIWYG).
  // 런타임에는 호출되지 않아 회귀가 없다.
  if csDesigning in ComponentState then
  begin
    TStyleManager.Instance.EnsureDesignLoaded;
  end;

  var LScopeSheet: TStyleSheet;
  var LScopeGen: Integer;

  EnsureStyleCacheFresh(LScopeSheet, LScopeGen);
  if FStyleCacheCssGen <> AuthoredStyleGeneration then
  begin
    FStyleCache.Clear;
    FStyleCacheCssGen := AuthoredStyleGeneration;
  end;

  var LKey := IntToStr(Ord(AState)) + '|' + APart;

  if FStyleCache.TryGetValue(LKey, Result) then
  begin
    if not FUseTheme then
    begin
      ApplyNoTheme(Result, FColorChosen, HasFontColor, (APart = '') and PaintsChosenColor, PlainColor, Font.Color);
    end;
    Exit;
  end;

  if LScopeSheet <> nil then
  begin
    Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState,
      LScopeSheet, LScopeGen, APart);
  end
  else
  begin
    Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState, nil, 0, APart);
  end;
  { what the application's CSS says of this control (#name, its form's sheet, its own Style) goes over the theme }
  OverlayAuthoredStyle(Self, APart, AState, Result);

  FStyleCache.Add(LKey, Result);
  if not FUseTheme then
  begin
    ApplyNoTheme(Result, FColorChosen, HasFontColor, (APart = '') and PaintsChosenColor, PlainColor, Font.Color);
  end;
end;

procedure TCustomControl.SetUseTheme(const AValue: Boolean);
begin
  if FUseTheme = AValue then
  begin
    Exit;
  end;

  FUseTheme := AValue;
  Invalidate;
end;

function TCustomControl.ResolvedStyle(AState: TControlStyleState): TResolvedStyle;
begin
  Result := CachedResolvedStyle('', AState);

  { 앱이 정한 Color — 캐시에 굽지 않는다(실행 중에 바뀐다) }
  if PaintsChosenColor then
  begin
    var LChosen: TColor;
    if ChosenBackground(AState, LChosen) then
    begin
      Result.Bg := LChosen;
    end;
  end;

  if FFontColorChosen and PaintsChosenText then
  begin
    var LText: TColor;
    if ChosenTextColor(AState, LText) then
    begin
      Result.Fg := LText;
      Exit;
    end;
  end;

  if Enabled and (AState <> ssDisabled) then
  begin
    if FColorChosen and PaintsChosenColor then
    begin
      KeepTextReadable(Result, Result.Bg);
    end
    else
    if FTransparent and (Parent <> nil) then
    begin
      KeepTextReadable(Result, ParentBgColor);
    end;
  end;
end;

function TCustomControl.ResolvedPartStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;
begin
  Result := CachedResolvedStyle(APart, AState);
end;

procedure TCustomControl.ChangeVisualState(ANewState: TControlStyleState);
begin
  if ANewState = FVisualState then
  begin
    Exit;
  end;

  FPrevVisualState := FVisualState;
  FVisualState := ANewState;

  { 디자이너에서는 즉시 바뀌어야 한다 — 폼을 편집하는데 색이 흐르면 방해만 된다. }
  if not FAnimateStateChanges or (csDesigning in ComponentState) then
  begin
    FStateBlend := 1;
    Invalidate;

    Exit;
  end;

  FStateBlend := 0;

  { 주의: 직전 전환이 아직 돌고 있으면 끊는다 — 두 트랙이 같은 FStateBlend 를 쓰면 값이 튄다.
    (전환 시간 안에 hover 를 여러 번 넘나들면 실제로 일어난다.) 핸들로 이 트랙만
    골라 끊어야 한다 — CancelFor(Self) 는 접기·전환 같은 다른 목적의 트랙까지 죽인다. }
  TAnimEngine.Cancel(FStateAnim);

  { 주의: 엔진이 대상 파괴를 감시하므로 여기서 수명을 따로 챙기지 않아도 된다.
    "동작 줄이기" 환경에서는 엔진이 트랙을 만들지 않고 진행률 1 을 즉시 준다. }
  var LSelf := Self;
  FStateAnim := TAnimEngine.Start(Self, StateTransitionMs(FPrevVisualState, FVisualState), ekOutCubic,
    procedure(AProgress: Single)
    begin
      LSelf.FStateBlend := AProgress;
    end);
end;

function TCustomControl.StateTransitionMs(AFrom, ATo: TControlStyleState): Integer;
begin
  { 빠져나오는 길만 따로 둘 수 있다 — 들어올 때는 즉각, 나갈 때는 여운. }
  if (ATo = ssNormal) and (StateFadeOutMs >= 0) then
  begin
    Exit(StateFadeOutMs);
  end;

  Result := StateFadeMs;
end;

procedure TCustomControl.ChangeHotPart(APart: Integer);
begin
  { being destroyed (the transition is freed before the control leaves its window): nothing to show }
  if FPartTrans = nil then
  begin
    Exit;
  end;

  if APart = FPartTrans.HotPart then
  begin
    Exit;
  end;

  { 디자이너에서는 즉시 바뀌어야 한다 — 폼을 편집하는데 색이 흐르면 방해만 된다.
    주의: 진행률을 굴리는 일은 TPartTransition 이 한다 — 컨트롤 전체 전환과 별개의
      트랙이라, 마우스가 닫기 버튼에 올라가 둘이 동시에 시작돼도 서로 끊지 않는다. }
  if not FAnimateStateChanges or (csDesigning in ComponentState) then
  begin
    FPartTrans.ChangeTo(APart, 0);
    Invalidate;

    Exit;
  end;

  { 부분 전환도 hover 축이다 — 들어오는 길/나가는 길로 매핑해 같은 규칙을 태운다. }
  if APart = NO_PART then
  begin
    FPartTrans.ChangeTo(APart, StateTransitionMs(ssHover, ssNormal));
  end
  else
  begin
    FPartTrans.ChangeTo(APart, StateTransitionMs(ssNormal, ssHover));
  end;
end;

function TCustomControl.BlendPartColor(AFrom, ATo: TColor; AT: Single): TColor;
begin
  { 주의: clNone 은 색이 아니라 "지정하지 않음"이다 — 섞으면 검정으로 흘러간다. }
  if (AT >= 1) or (AFrom = clNone) or (ATo = clNone) or (AFrom = ATo) then
  begin
    Exit(ATo);
  end;

  if AT <= 0 then
  begin
    Exit(AFrom);
  end;

  Result := LerpColor(AFrom, ATo, AT);
end;

function TCustomControl.PartHoverAlpha(APart: Integer): Single;
begin
  { 들어오는 부분은 차오르고, 나가는 부분은 같은 진행률만큼 빠진다. }
  Result := FPartTrans.AlphaOf(APart);
end;

function TCustomControl.GetHotPart: Integer;
begin
  Result := FPartTrans.HotPart;
end;

function TCustomControl.BlendStateColor(AFrom, ATo: TColor): TColor;
begin
  { 주의: clNone 과 STYLE_TRANSPARENT 는 색이 아니라 <b>"색 없음"을 뜻하는 표식</b>이다 —
    RGB 로 알고 섞으면 검정으로 흘러간다.
    주의: clNone 만 걸러 두었더니 STYLE_TRANSPARENT($FE000001)가 그대로 섞여, subtle 버튼에서
      마우스가 빠져나가는 동안(hover→normal 전이) 버튼이 <b>까맣게</b> 됐다. 표식은 하나만
      빼먹어도 증상이 똑같이 난다 — 둘 다 건다. }
  if (FStateBlend >= 1) or (AFrom = clNone) or (ATo = clNone)
    or (AFrom = STYLE_TRANSPARENT) or (ATo = STYLE_TRANSPARENT) or (AFrom = ATo) then
  begin
    Exit(ATo);
  end;

  Result := LerpColor(AFrom, ATo, FStateBlend);
end;

function TCustomControl.BlendedPartStyle(const APart: string): TResolvedStyle;
begin
  Result := ResolvedPartStyle(APart, FVisualState);

  if (FStateBlend >= 1) or (FPrevVisualState = FVisualState) then
  begin
    Exit;
  end;

  var LPrev := ResolvedPartStyle(APart, FPrevVisualState);

  Result.Bg := BlendStateColor(LPrev.Bg, Result.Bg);
  Result.Fg := BlendStateColor(LPrev.Fg, Result.Fg);
  Result.BorderColor := BlendStateColor(LPrev.BorderColor, Result.BorderColor);
end;

function TCustomControl.HotPartStyle(const APart: string; APartId: Integer;
  ASelected: Boolean): TResolvedStyle;
begin
  if ASelected then
  begin
    Exit(ResolvedPartStyle(APart, ssSelected));
  end;

  Result := ResolvedPartStyle(APart, ssNormal);

  var LT := PartHoverAlpha(APartId);
  if LT <= 0 then
  begin
    Exit;
  end;

  var LHover := ResolvedPartStyle(APart, ssHover);

  Result.Bg := BlendPartColor(Result.Bg, LHover.Bg, LT);
  Result.Fg := BlendPartColor(Result.Fg, LHover.Fg, LT);
  Result.BorderColor := BlendPartColor(Result.BorderColor, LHover.BorderColor, LT);
end;

procedure TCustomControl.SettleTransitions;
begin
  TAnimEngine.Cancel(FStateAnim);
  FStateAnim := 0;
  FPrevVisualState := FVisualState;
  FStateBlend := 1;

  FPartTrans.Settle;
end;

function TCustomControl.HoverAlpha: Single;
begin
  if FVisualState = ssHover then
  begin
    Exit(FStateBlend);
  end;

  if FPrevVisualState = ssHover then
  begin
    Exit(1 - FStateBlend);
  end;

  Result := 0;
end;

function TCustomControl.BlendedStyle(AState: TControlStyleState): TResolvedStyle;
begin
  Result := ResolvedStyle(AState);

  if (FStateBlend >= 1) or (FPrevVisualState = FVisualState) or (AState <> FVisualState) then
  begin
    Exit;
  end;

  var LPrev := ResolvedStyle(FPrevVisualState);

  Result.Bg := BlendStateColor(LPrev.Bg, Result.Bg);
  Result.Fg := BlendStateColor(LPrev.Fg, Result.Fg);
  Result.BorderColor := BlendStateColor(LPrev.BorderColor, Result.BorderColor);
end;

function TCustomControl.StyleCacheStampChanged: Boolean;
begin
  var LScopeSheet: TStyleSheet;
  var LScopeGen: Integer;

  Result := EnsureStyleCacheFresh(LScopeSheet, LScopeGen);
end;

procedure TCustomControl.StyleApplyFont(const AStyle: TResolvedStyle);
begin
  if (AStyle.FontName = '') and (AStyle.FontSize < 0) and (not AStyle.FontStyleSet) then
  begin
    Exit;
  end;

  var LFontStyle := Font.Style;

  if AStyle.FontStyleSet then
  begin
    LFontStyle := AStyle.FontStyle;
  end;

  D2D.SetFont(
    PickStr(AStyle.FontName, Font.Name),
    PickInt(AStyle.FontSize, Font.Size),
    fsBold in LFontStyle,
    fsItalic in LFontStyle);
end;

procedure PushPartStyleFont(ACanvas: TD2DCanvas; const APart: TResolvedStyle; const AFontName: string; AFontSize: Integer);
begin
  var LBold := -1;
  var LItalic := -1;
  if APart.FontStyleSet then
  begin
    LBold := Ord(fsBold in APart.FontStyle);
    LItalic := Ord(fsItalic in APart.FontStyle);
  end;

  var LSize := -1;
  if APart.FontSize > 0 then
  begin
    LSize := APart.FontSize;
  end;

  ACanvas.PushStyleFont(APart.FontName, LSize, LBold, LItalic);
  ACanvas.SetFont(AFontName, AFontSize);
end;

procedure PopPartStyleFont(ACanvas: TD2DCanvas; const AFontName: string; AFontSize: Integer);
begin
  ACanvas.PopStyleFont;
  ACanvas.SetFont(AFontName, AFontSize);
end;

procedure TCustomControl.StyleDrawBorder(const ARect: TRect; const AStyle: TResolvedStyle; ADefColor: TColor; ADefWidth: Single; ADefRadius: Integer; ABorderStyle: TBorderLineStyle);
begin
  var LColor: TColor;

  if not ResolveStyleColor(AStyle.BorderColor, ADefColor, LColor) then
  begin
    Exit;
  end;

  var LWidth := PickFloat(AStyle.BorderWidth, ADefWidth);
  var LRadius := PickInt(AStyle.Radius, ADefRadius);

  { 기본 실선은 기존 경로를 그대로 태워 픽셀 동일성을 보장한다(회귀 방지). }
  if ABorderStyle = blsSolid then
  begin
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(ARect, LRadius, LColor, 1.0, LWidth);
    end
    else
    begin
      D2D.DrawRect(ARect, LColor, 1.0, LWidth);
    end;

    Exit;
  end;

  RenderBorderStyle(D2D, ARect, ABorderStyle, LColor, LWidth, LRadius, CurrentPPI, Focused);
end;

function TCustomControl.PaintedBgColor: TColor;
begin
  Result := PlainColor;
end;

procedure TCustomControl.ColorAssigned(AValue: TColor);
begin
  inherited;
  var LChosen := CountsAsColor(AValue);
  { 테마 색을 그대로 넣은 것은 정한 것으로 치지 않지만(쪽 컨트롤) 읽으면 그 값이다 }
  FColorGiven := FGivingColor or (not LChosen and (Integer(AValue) >= 0) and (AValue <> clNone) and (AValue <> clDefault));
  if LChosen <> FColorChosen then
  begin
    { 값이 그대로면 조상은 다시 그리지 않는다 }
    FColorChosen := LChosen;
    Invalidate;
  end;
end;

procedure TCustomControl.SetParentColor(AValue: Boolean);
begin
  if AValue then
  begin
    FColorGiven := False;
  end;
  FColorChosen := FColorChosen and not AValue;
  Invalidate;
  inherited;
end;

procedure TCustomControl.FontColorSetAgain;
begin
  if FFontColorChosen and not FontIsTaken then
  begin
    ColorSetByProgram(Vcl.Styles.spColor, True);
  end;
end;

function TCustomControl.CountsAsColor(AValue: TColor): Boolean;
begin
  Result := not FGivingColor and not IsDefaultColor(AValue);
end;

function TCustomControl.HasColor: Boolean;
begin
  Result := FColorChosen or FColorGiven;
end;

function TCustomControl.BornWindowColored: Boolean;
begin
  Result := IsDefaultColor(clWindow);
end;

function TCustomControl.PaintsChosenColor: Boolean;
begin
  Result := False;
end;

function TCustomControl.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := (AValue = clNone) or (AValue = clDefault);
end;

function TCustomControl.ChosenColor(out AColor: TColor): Boolean;
begin
  Result := FColorChosen;
  AColor := if Result then ThemedColor(PlainColor) else clNone;

  { ParentColor := True 를 직접 주었다. 태어날 때의 True 는 세지 않는다 — 그때는 테마의 바탕이다 }
  if not Result and FollowsParentColor and BornWindowColored then
  begin
    AColor := ThemedColor(Parent.ColorForChildren);
    Result := AColor <> clNone;
  end;
end;

function TCustomControl.ChosenBackground(AState: TControlStyleState; out AColor: TColor; const APart: string): Boolean;
begin
  if not FUseTheme then
  begin
    AColor := clNone;
    Exit(False);
  end;
  if not ChosenColor(AColor) then
  begin
    Exit(False);
  end;

  Result := not CachedResolvedStyle(APart, AState).BgOverChosen;
end;

function TCustomControl.HasFontColor: Boolean;
begin
  Result := FFontColorChosen and FontColorCounts and (PaintsFormFontColor or not FontIsTaken);
end;

function TCustomControl.PaintsChosenText: Boolean;
begin
  Result := True;
end;

function TCustomControl.ChosenTextColor(AState: TControlStyleState; out AColor: TColor; const APart: string): Boolean;
begin
  AColor := Font.Color;
  if APart <> '' then
  begin
    if CachedResolvedStyle(APart, AState).FgOverChosen then
    begin
      Exit(False);
    end;

    { 부분(항목·머리글)의 글자도 컨트롤 자신의 Style 이 정한 글자색을 따른다 }
    var LOwn := CachedResolvedStyle('', AState);
    if Enabled and LOwn.FgOverChosen then
    begin
      Exit(ResolveStyleColor(LOwn.Fg, clNone, AColor));
    end;

    if Enabled and LOwn.FgAuthored and not HasFontColor and not CachedResolvedStyle(APart, AState).FgAuthored then
    begin
      Exit(ResolveStyleColor(LOwn.Fg, clNone, AColor));
    end;
  end;

  Result := Enabled and HasFontColor and not CachedResolvedStyle('', AState).FgOverChosen;
end;

function TCustomControl.PaintsFormFontColor: Boolean;
begin
  Result := True;
end;

procedure TCustomControl.ParentFontChanged;
begin
  var LTook := FontIsTaken;
  inherited;
  { 폼의 글꼴이 도로 비었다 — 크기를 다시 밀도가 정한다 }
  if LTook and not FontIsTaken then
  begin
    FBaseFontSize := Font.Size;
  end;
end;

function TCustomControl.FontIsChosen: Boolean;
begin
  Result := not SameText(Font.Name, SLang('system.font')) or (Font.Size <> BaseFontSize) or (Font.Style <> []);
end;

procedure TCustomControl.GiveColor(AColor: TColor);
begin
  FGivingColor := True;
  try
    Color := AColor;
  finally
    FGivingColor := False;
  end;
end;

procedure TCustomControl.GiveFontColor(AColor: TColor);
begin
  FGivingFontColor := True;
  try
    inherited GiveFontColor(AColor);
  finally
    FGivingFontColor := False;
  end;
end;

function TCustomControl.ColorForChildren: System.UITypes.TColor;
begin
  { 자식이 앉은 자리에 보이는 색이다: 컨트롤 자신의 Style > 정한 Color > 라이브러리가 준 색 > 스스로 칠하는 바탕 > 부모의 것 }
  var LStyle := ResolvedStyle(ssNormal);
  if LStyle.BgOverChosen and ResolveStyleColor(LStyle.Bg, clNone, Result) then
  begin
    Exit;
  end;

  if PaintsChosenColor and ChosenColor(Result) then
  begin
    Exit;
  end;

  if FColorChosen then
  begin
    Exit(PlainColor);
  end;

  if FColorGiven then
  begin
    ResolveStyleColor(LStyle.Bg, PlainColor, Result);
    if Result <> clNone then
    begin
      Exit;
    end;
  end;

  Result := PaintedBgColor;
  if Result = PlainColor then
  begin
    { 칠하는 바탕을 따로 말하지 않는 컨트롤이다 }
    Result := inherited ColorForChildren;
  end;
end;

function TCustomControl.PaintedBgColorFor(AChild: TControl): TColor;
begin
  { 자식이 앉은 자리로 묻는다 — 구역마다 색이 다른 컨테이너는 PaintedBgColorAt 하나만
    재정의하면 되고, 자식 종류를 열거하지 않아도 된다. }
  if Assigned(AChild) then
  begin
    Result := PaintedBgColorAt(AChild.BoundsRect);
    Exit;
  end;

  Result := PaintedBgColor;
end;

function TCustomControl.PaintedBgColorAt(const ARect: TRect): TColor;
begin
  Result := PaintedBgColor;
end;

function TCustomControl.ParentBgColor: TColor;
begin
  Result := clNone;

  if Parent <> nil then
  begin
    { 주의: 부모가 SC 컨트롤이면 <b>실제로 칠하는 색</b>을 묻는다. Color 프로퍼티만 읽으면,
      Color 를 놔둔 채 테마색을 칠하는 컨테이너(TScrollBox 등) 위에서 모서리가 어긋난다. }
    if Parent is TCustomControl then
    begin
      Result := TCustomControl(Parent).PaintedBgColorFor(Self);
    end
    else
    begin
      Result := Parent.ColorForChildren;
    end;
  end;

  if Result = clNone then
  begin
    Result := Theme('bg');
  end;
end;

procedure TCustomControl.StyleFillBox(const ARect: TRect; const AStyle: TResolvedStyle; ADefBg: TColor; ADefRadius: Integer);
begin
  var LBg: TColor;

  if not ResolveStyleColor(AStyle.Bg, ADefBg, LBg) then
  begin
    Exit;   // 투명 → 미채움
  end;

  var LRadius := PickInt(AStyle.Radius, ADefRadius);

  if LRadius > 0 then
  begin
    { 둥근모서리 바깥 코너 삼각형을 부모색으로 먼저 메움 — 흰 점 아티팩트 방지 }
    D2D.FillRect(ARect, ParentBgColor);
    D2D.FillRoundRect(ARect, LRadius, LBg);
  end
  else
  begin
    D2D.FillRect(ARect, LBg);
  end;
end;

function TCustomControl.StyleTextColor(const AStyle: TResolvedStyle; ADefColor: TColor; out ADraw: Boolean): TColor;
begin
  ADraw := ResolveStyleColor(AStyle.Fg, ADefColor, Result);
end;

procedure TCustomControl.SetStyleClass(const AValue: string);
begin
  if FStyleClass <> AValue then
  begin
    FStyleClass := AValue;
    StyleTextChanged;
    Invalidate;
  end;
end;

procedure TCustomControl.ThemeChanged;
begin
  { 주의: 섞고 있던 <b>이전 상태 색이 옛 테마 색</b>이라 그대로 두면 잠깐 엉뚱한 색이 된다.
    테마 토글은 화면의 모든 컨트롤이 한꺼번에 겪으므로 눈에 잘 띈다 — 끊고 새 색으로 간다. }
  SettleTransitions;

  Invalidate;
end;

procedure TCustomControl.WMSetCursor(var AMsg: TWMSetCursor);
begin
  if (FResizeEdges <> []) and (AMsg.HitTest = HTCLIENT) then
  begin
    var LPt := ScreenToClient(Mouse.CursorPos);
    if IsOnEdge(LPt.X, LPt.Y) then
    begin
      case HitTestEdge(LPt.X, LPt.Y) of
        reLeft, reRight:
          Winapi.Windows.SetCursor(Screen.Cursors[crSizeWE]);
        reTop, reBottom:
          Winapi.Windows.SetCursor(Screen.Cursors[crSizeNS]);
      end;
      AMsg.Result := 1;
      Exit;
    end;
  end;

  inherited;
end;

function TCustomControl.WantKeyDlgCode: Word;
begin
  Result := 0;
end;

{ 휠을 스스로 받는다 — 선언부 주석 참조. }
procedure TCustomControl.WMMouseWheel(var AMessage: TWMMouseWheel);
begin
  { 플랫폼의 휠 배달(MouseWheel)에게 알린다 — 여기서 이미 물었으니 처리하지 않았어도 다시 묻지 않는다. }
  FWheelAsked := True;

  if DoMouseWheel(KeysToShiftState(AMessage.Keys), AMessage.WheelDelta,
    SmallPointToPoint(AMessage.Pos)) then
  begin
    AMessage.Result := 1;

    Exit;
  end;

  { 주의: <b>내가 못 하면 <u>부모</u>에게 넘긴다.</b> <c>WM_MOUSEWHEEL</c> 은
    <c>CM_MOUSEWHEEL</c> 과 달리 <b>부모로 전파되지 않는다</b> — 커서가 그리드 안의
    편집칸이나 스크롤 스트립처럼 <b>스스로 스크롤하지 않는 자식</b> 위에 있으면
    거기서 끊겨 <b>정작 굴려야 할 바깥 컨테이너가 못 받는다</b>.
    주의: <c>Parent</c> 를 타고 올라가다 폼에 닿으면 VCL 의 기본 경로로 넘어간다. }
  if Assigned(Parent) and Parent.HandleAllocated then
  begin
    AMessage.Result := SendMessage(Parent.Handle, WM_MOUSEWHEEL,
      TMessage(AMessage).WParam, TMessage(AMessage).LParam);
    if AMessage.Result <> 0 then
    begin
      Exit;
    end;
  end;

  inherited;
end;

procedure TCustomControl.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  inherited;

  AMsg.Result := AMsg.Result or WantKeyDlgCode;
end;

procedure TCustomControl.WMEraseBkgnd(var AMsg: TWMEraseBkgnd);
begin
  // csOpaque 자체 D2D 페인트가 전체 클라이언트를 덮으므로 배경 erase 를 생략해 흰 플래시(리사이즈
  // 깜빡임)를 막는다. 혹시 파생이 csOpaque 를 벗겨 부모가 비쳐야 하는 경우엔 표준 erase 를 수행한다.
  if csOpaque in ControlStyle then
  begin
    AMsg.Result := 1;
  end
  else
  begin
    inherited;
  end;
end;

procedure TCustomControl.WMGetObject(var AMessage: TMessage);
begin
  // 소멸 중 가드·루트 판별·프로바이더 생성은 전부 TUIAHost 안에 있다.
  if not FUIAHost.HandleGetObject(Self, AMessage) then
  begin
    inherited;
  end;
end;

{ 주의: 프레임리스 폼의 창 가장자리에서는 히트 테스트를 폼에게 넘긴다.

  프레임리스 폼은 WM_NCCALCSIZE 로 비클라이언트 프레임을 없애고, 캡션바(alTop)와 콘텐츠
  패널(alClient)이 창의 <b>모든 픽셀</b>을 덮는다. 마우스가 자식 HWND 위에 있으면 히트
  테스트를 그 자식이 처리하므로 <b>폼의 WM_NCHITTEST 가 아예 호출되지 않고</b>, 폼에
  작성돼 있는 HTLEFT/HTRIGHT/HTTOP/HTBOTTOM 코드가 도달하지 못한다 — 마우스로 창 크기를
  바꿀 수 없었던 원인이 이것이다(캡션 드래그·최대화는 캡션바가 자체 구현해 살아 있었다).

  HTTRANSPARENT 를 돌려주면 시스템이 z-order 아래로 계속 찾아 내려간다. 손자 컨트롤도
  전부 TCustomControl 자손이므로 같은 판단을 이어받아 결국 폼에 닿는다 — 한 곳에
  두는 이유다. 가장자리에 <b>비-SC</b> 컨트롤을 놓으면 여전히 막힌다. }
procedure TCustomControl.WMNCHitTest(var AMessage: TWMNCHitTest);
begin
  inherited;

  { 컨트롤이 이미 특별한 값을 냈으면 존중한다(스크롤바 등). }
  if AMessage.Result <> HTCLIENT then
  begin
    Exit;
  end;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  var LForm := Vcl.WinForms.GetParentForm(Self);
  var LBand := GetFramelessBand(LForm);
  if LBand <= 0 then
  begin
    Exit;
  end;

  var LWinRect: TRect;
  if not GetWindowRect(LForm.Handle, LWinRect) then
  begin
    Exit;
  end;

  var LX := AMessage.XPos - LWinRect.Left;
  var LY := AMessage.YPos - LWinRect.Top;

  if (LX < LBand) or (LY < LBand) or
     (LX >= LWinRect.Width - LBand) or (LY >= LWinRect.Height - LBand) then
  begin
    AMessage.Result := HTTRANSPARENT;
  end;
end;

procedure TCustomControl.ApplyDensity(ADensity: TDensity);
begin
  // 기본은 무시. 입력 컨트롤이 override 한다.
end;

procedure TCustomControl.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { 주의: 배율이 바뀌면 섞고 있던 이전 값이 옛 배율 기준이라 맞지 않는다 — 특히 픽셀을
    보간하는 전환(스크롤 위치 등)은 목표 지점이 어긋난다. 끊고 새 값으로 보낸다. }
  SettleTransitions;

  { 주의: DPI 변경이면 TFont.ScaleForDPI 가 Height 와 PixelsPerInch 를 함께 바꿔 Size 가
    보존되므로 기준값도 그대로 유효하다. 반면 ScaleBy(ZoomPercent 등)는 Height 만 바꿔
    Size 가 달라지므로, 그대로 두면 "개발자가 폰트를 정했다"로 오인된다. }
  if not isDpiChange and not ParentFont then
  begin
    FBaseFontSize := Font.Size;
  end;

  { 주의: 앱 줌은 CurrentPPI 를 바꾸지 않으므로 여기서 누적해 둔다 — 안 하면 Sc() 가
    줌을 통째로 놓친다(ZoomFactor 주석 참조). DPI 변경은 CurrentPPI 가 받으므로 제외. }
  if not isDpiChange and (D > 0) then
  begin
    FZoomFactor := FZoomFactor * M / D;
  end;

  { 주의: <b>캔버스의 배율도 여기서 함께 옮긴다.</b> 캔버스 PPI 는 <c>InitD2D</c> 가 만들 때 한 번만
    세우고, 그 뒤로는 <c>BeginD2DPaint</c> 를 거치는 그리기에서만 고친다. 여기서 옮기지 않으면
    <b>재기만 하는</b> 길(내용 폭·줄 높이·자동 크기)과 <c>D2D.BeginDraw</c> 를 직접 여는 Paint 는
    모니터를 옮긴 뒤에도 옛 배율로 잰다.
    <c>CurrentPPI</c> 가 바뀌는 길은 이것 하나뿐이라 여기서 맞추면 전부가 맞는다.
    주의: <c>MetricsChanged</c> <b>보다 먼저</b> — 다시 재는 쪽이 새 배율의 캔버스를 봐야 한다. }
  PrepareCanvasFont;

  { 주의: 배율이 바뀌면 글자 폭에서 계산해 둔 배치가 전부 옛 값이다. }
  MetricsChanged;
end;

procedure TCustomControl.Loaded;
begin
  inherited;

  UpdateDensity;
end;

procedure TCustomControl.PropagateDensity;
begin
  for var I := 0 to ControlCount - 1 do
  begin
    if not (Controls[I] is TCustomControl) then
    begin
      Continue;
    end;

    var LChild := TCustomControl(Controls[I]);
    if LChild.Density <> cdDefault then
    begin
      { 자기 밀도를 명시한 자식 — 그 아래는 그 자식의 스코프다. 건드리지 않는다. }
      Continue;
    end;

    LChild.UpdateDensity;
    LChild.PropagateDensity;
  end;
end;

function TCustomControl.ScopeDensity: TDensity;
begin
  Result := FDensity;
end;

procedure TCustomControl.SetDensity(const AValue: TDensity);
begin
  if FDensity = AValue then
  begin
    Exit;
  end;

  FDensity := AValue;
  UpdateDensity;

  { 주의: 자식 트리 전체(손자 이하 포함)에 재귀 전파한다. 자기 밀도를 명시한 자식을 만나면
    그 아래는 건드리지 않는다 — PropagateDensity 내부에서 판단한다. }
  PropagateDensity;

  Invalidate;
end;

procedure TCustomControl.SetParent(AParent: TWinControl);
begin
  inherited;

  { 스트리밍 중(csLoading)에는 Loaded 에서 처리하므로 건너뛴다. 런타임 생성 컨트롤은
    Loaded 가 호출되지 않으므로, 부모가 실제로 붙는 이 시점에 한 번 해석해야 한다.
    주의: AAllowGlobal=True — 이 경로로 오는 컨트롤은 .dfm 높이가 없는 런타임 생성 컨트롤뿐이라
    전역 ControlDensity 기본값을 크기에 적용해도 안전하다. }
  if not (csLoading in ComponentState) then
  begin
    UpdateDensity(True);
  end;
end;

procedure TCustomControl.AdoptFontSizeAsDefault;
begin
  FBaseFontSize := Font.Size;
  FDefaultFontSize := Font.Size;
end;

procedure TCustomControl.SyncBaseFontSize;
begin
  FBaseFontSize := Font.Size;
end;

procedure TCustomControl.UpdateDensity(AAllowGlobal: Boolean);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LExplicit := False;
  var LDensity := ResolveDensity(Self, LExplicit);

  { 주의: 캐시는 조기 Exit 보다 <b>먼저</b> 저장한다. 여백은 지정 여부와 무관하게
    해석된 밀도를 따라야 하고, Exit 뒤에 두면 영영 cdDefault 로 남는다. }
  FResolvedDensity := LDensity;
  FDensityExplicit := LExplicit;

  { 아무도 지정하지 않았고(LExplicit=False), 전역값 적용도 허용되지 않았고(AAllowGlobal=False),
    지금까지 한 번도 적용한 적이 없으면(FDensityApplied=False) 크기를 건드리지 않는다 —
    .dfm 에 저장된 높이를 지키기 위해서다.
    주의: 한 번이라도 적용했다면(FDensityApplied=True) 지정이 사라져도 되돌려야 한다. 안 그러면
    높이는 compact 인데 여백만 해석된 밀도로 돌아가 어긋난 채 남는다(F2). }
  if not LExplicit and not AAllowGlobal and not FDensityApplied then
  begin
    Exit;
  end;

  { 주의: ApplyDensity 보다 먼저 갱신한다. 되돌리는 호출(LExplicit=False, AAllowGlobal=False)에서는
    False 가 되어, 그다음부터는 다시 건드리지 않는다(무회귀 규칙으로 복귀). }
  FDensityApplied := LExplicit or AAllowGlobal;
  ApplyDensity(LDensity);
end;

{$ENDREGION}

{$REGION 'TGraphicControl'}

procedure TGraphicControl.DoContextPopup(AMousePos: TPoint; var AHandled: Boolean);
begin
  inherited DoContextPopup(AMousePos, AHandled);

  if FreedInEvent then
  begin
    Exit;
  end;

  { 델파이처럼 PopupMenu 에 건 메뉴를 띄운다. }
  if not AHandled and not (csDesigning in ComponentState) then
  begin
    AHandled := PopupContextMenu(Self, PopupMenu, AMousePos);
  end;
end;

function TGraphicControl.IsSCFontStored: Boolean;
begin
  Result := KeepsOwnFont or (not FontIsTaken and FontNeedsStoring(Font, ParentFont));
end;


procedure TGraphicControl.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { 주의: 앱 줌은 CurrentPPI 를 바꾸지 않으므로 여기서 누적한다(ZoomFactor 주석 참조). }
  if not isDpiChange and (D > 0) then
  begin
    FZoomFactor := FZoomFactor * M / D;
  end;

  MetricsChanged;
end;

procedure TGraphicControl.FontApplied;
begin
  inherited;

  MetricsChanged;
end;

procedure TGraphicControl.MetricsChanged;
begin
  Invalidate;
end;

procedure TGraphicControl.PrepareCanvasFont;
begin
  if FD2DCanvas = nil then
  begin
    Exit;
  end;

  FD2DCanvas.PPI := CurrentPPI;

  { 줌은 치수에만 준다 — 글꼴은 Font.Size 가 이미 커져 있어 또 곱하면 두 배가 된다. }
  FD2DCanvas.Zoom := FZoomFactor;
  { 스타일시트의 글꼴을 캔버스에 건다 — 이후 모든 SetFont 가 그것을 앞세운다 }
  var LStyle := ResolvedStyle(ssNormal);
  var LBold := -1;
  var LItalic := -1;
  if LStyle.FontStyleSet then
  begin
    LBold := Ord(fsBold in LStyle.FontStyle);
    LItalic := Ord(fsItalic in LStyle.FontStyle);
  end;
  { :root 의 글꼴 — 스타일이 정하지 않았고 컨트롤도 글꼴을 직접 건드리지 않았을 때만 }
  var LFamily := LStyle.FontName;
  var LSize := LStyle.FontSize;
  if (LFamily = '') and (SheetRootFontName <> '') and SameText(Font.Name, SLang('system.font')) then
    LFamily := SheetRootFontName;
  if (LSize < 0) and (SheetRootFontSize > 0) and (Font.Size = 9) then
    LSize := SheetRootFontSize;
  FD2DCanvas.SetStyleFont(LFamily, LSize, LBold, LItalic);
  FD2DCanvas.SetFont(Font.Name, Font.Size);
end;

function TGraphicControl.ControlPPI: Integer;
begin
  Result := Round(CurrentPPI * FZoomFactor);
end;

function TGraphicControl.Sc(AValue: Integer): Integer;
begin
  { DPI 와 앱 줌을 함께 반영한다 — ZoomFactor 주석 참조. }
  Result := Round(AValue * CurrentPPI / 96 * FZoomFactor);
end;

function TGraphicControl.Sc(AValue: Single): Single;
begin
  Result := AValue * CurrentPPI / 96 * FZoomFactor;
end;

constructor TGraphicControl.Create(AOwner: TComponent);
begin
  inherited;

  FZoomFactor := 1;

  ControlStyle := ControlStyle + [csOpaque];
  { 주의: <b>글꼴의 기준 DPI 를 <c>FCurrentPPI</c> 와 맞춘다 — 안 맞추면 두 번 스케일된다.</b>
    <c>TFont.Create</c> 는 <c>FPixelsPerInch := ScreenLogPixels</c>(시스템 DPI)로 태어나는데
    <c>TControl</c> 의 <c>FCurrentPPI</c> 는 <b>96</b> 으로 태어난다. 200% 화면에서
    <c>Size := 9</c> 는 그래서 <c>Height = -24</c> (이미 확대된 값)가 되는데, 이 컨트롤을
    <c>Parent</c> 에 붙이는 순간 VCL <c>TControl.SetParent</c> 가 <c>ScaleForPPI(192)</c> 를
    불러 <c>ChangeScale(192, 96)</c> 로 <b>한 번 더</b> 곱한다 — <c>Height = -48</c>,
    <c>Size = 18</c>. SC 컨트롤은 <c>D2D.SetFont(Font.Name, Font.Size)</c> 로 <b>pt</b> 를
    넘겨 그리므로 그대로 <b>글자만 두 배</b>가 된다.
    주의: <c>.dfm</c> 으로 스트리밍된 컨트롤은 <c>csLoading</c> 이라 <c>ScalingFlags</c> 를 쓰고,
      <c>Font</c> 가 <c>.dfm</c> 에 없으면 <c>sfFont</c> 가 빠져 <b>우연히</b> 맞는다 —
      그래서 <b>코드로 만든 컨트롤에서만</b> 드러난다.
    주의: <b><c>Size</c> 보다 먼저</b> 세워야 한다 — <c>Size</c> 세터가 이 값으로 <c>Height</c> 를 낸다. }
  Font.PixelsPerInch := 96;
  GiveFont(SLang('system.font'), 9);
  FUseTheme := True;
  FStyleCache := TDictionary<TControlStyleState, TResolvedStyle>.Create;
  RegisterThemeObserver(Self);
end;

destructor TGraphicControl.Destroy;
begin
  UnregisterThemeObserver(Self);
  FreeAndNil(FD2DCanvas);
  FStyleCache.Free;

  inherited;
end;

procedure TGraphicControl.ApplyLanguage;
begin
  { 서브클래스에서 오버라이드 }
end;

procedure TGraphicControl.ApplyTheme;
begin
  ThemeChanged;
end;

function TGraphicControl.UIAAutomationId: string;
begin
  Result := FAutomationId;
end;

function TGraphicControl.CachedResolvedStyle(AState: TControlStyleState): TResolvedStyle;
begin
  // 디자인 시점이면 전역 디자인 스타일시트를 1회 로드(디자이너 WYSIWYG).
  // 런타임에는 호출되지 않아 회귀가 없다.
  if csDesigning in ComponentState then
  begin
    TStyleManager.Instance.EnsureDesignLoaded;
  end;

  // 부모 폼이 IStyleScope 면 폼-로컬 시트를 전역 위에 캐스케이드(폼 우선)
  var LScope := OwningStyleForm(Self);
  var LScopeSheet: TStyleSheet := nil;
  var LScopeGen := 0;

  if LScope <> nil then
  begin
    LScopeSheet := LScope.ScopeStyleSheet;
    LScopeGen := LScope.ScopeStyleGen;
  end;

  var LThemeGen := ThemeGeneration;
  var LSheetGen := TStyleManager.Instance.SheetGeneration;

  // 무효화 판정 — TCustomControl.CachedResolvedStyle 과 동일한 스탬프 비교(그쪽 주석 참조).
  if (FStyleCacheThemeGen <> LThemeGen) or (FStyleCacheSheetGen <> LSheetGen) or
     (FStyleCacheScopeSheet <> LScopeSheet) or (FStyleCacheScopeGen <> LScopeGen) or
     (FStyleCacheStyleClass <> FStyleClass) or (FStyleCacheCssGen <> AuthoredStyleGeneration) then
  begin
    FStyleCache.Clear;
    FStyleCacheThemeGen := LThemeGen;
    FStyleCacheSheetGen := LSheetGen;
    FStyleCacheScopeSheet := LScopeSheet;
    FStyleCacheScopeGen := LScopeGen;
    FStyleCacheStyleClass := FStyleClass;
    FStyleCacheCssGen := AuthoredStyleGeneration;
  end;

  if FStyleCache.TryGetValue(AState, Result) then
  begin
    NoThemeInto(Result);
    Exit;
  end;

  if LScope <> nil then
  begin
    Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState, LScopeSheet, LScopeGen);
  end
  else
  begin
    Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState);
  end;
  { what the application's CSS says of this control (#name, its form's sheet, its own Style) goes over the theme }
  OverlayAuthoredStyle(Self, '', AState, Result);

  FStyleCache.Add(AState, Result);
  NoThemeInto(Result);
end;

procedure TGraphicControl.NoThemeInto(var AStyle: TResolvedStyle);
begin
  if FUseTheme then
  begin
    Exit;
  end;

  var LColor := PlainColor;
  var LColorChosen := not ParentColor and (LColor <> clNone) and (LColor <> clDefault) and (LColor <> clWindow) and
    (LColor <> clBtnFace);
  var LText := Font.Color;
  var LFontChosen := not ParentFont and (LText <> clNone) and (LText <> clDefault) and (LText <> clWindowText) and
    (LText <> Theme('text'));
  ApplyNoTheme(AStyle, LColorChosen, LFontChosen, False, LColor, LText);
end;

procedure TGraphicControl.SetUseTheme(const AValue: Boolean);
begin
  if FUseTheme = AValue then
  begin
    Exit;
  end;

  FUseTheme := AValue;
  Invalidate;
end;

function TGraphicControl.ResolvedStyle(AState: TControlStyleState): TResolvedStyle;
begin
  Result := CachedResolvedStyle(AState);
end;

procedure TGraphicControl.StyleApplyFont(const AStyle: TResolvedStyle);
begin
  if (AStyle.FontName = '') and (AStyle.FontSize < 0) and (not AStyle.FontStyleSet) then
  begin
    Exit;
  end;

  var LFontStyle := Font.Style;

  if AStyle.FontStyleSet then
  begin
    LFontStyle := AStyle.FontStyle;
  end;

  D2D.SetFont(
    PickStr(AStyle.FontName, Font.Name),
    PickInt(AStyle.FontSize, Font.Size),
    fsBold in LFontStyle,
    fsItalic in LFontStyle);
end;

procedure TGraphicControl.StyleDrawBorder(const ARect: TRect; const AStyle: TResolvedStyle; ADefColor: TColor; ADefWidth: Single; ADefRadius: Integer; ABorderStyle: TBorderLineStyle);
begin
  var LColor: TColor;

  if not ResolveStyleColor(AStyle.BorderColor, ADefColor, LColor) then
  begin
    Exit;
  end;

  var LWidth := PickFloat(AStyle.BorderWidth, ADefWidth);
  var LRadius := PickInt(AStyle.Radius, ADefRadius);

  { 기본 실선은 기존 경로를 그대로 태워 픽셀 동일성을 보장한다(회귀 방지). }
  if ABorderStyle = blsSolid then
  begin
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(ARect, LRadius, LColor, 1.0, LWidth);
    end
    else
    begin
      D2D.DrawRect(ARect, LColor, 1.0, LWidth);
    end;

    Exit;
  end;

  { TCustomWinControl 은 포커스를 가질 수 없으므로 AFocused=False. }
  RenderBorderStyle(D2D, ARect, ABorderStyle, LColor, LWidth, LRadius, CurrentPPI, False);
end;

function TGraphicControl.PaintedBgColor: TColor;
begin
  Result := PlainColor;
end;

function TGraphicControl.ParentBgColor: TColor;
begin
  Result := clNone;

  if Parent <> nil then
  begin
    { 주의: 부모가 SC 컨트롤이면 <b>실제로 칠하는 색</b>을 묻는다. Color 프로퍼티만 읽으면,
      Color 를 놔둔 채 테마색을 칠하는 컨테이너(TScrollBox 등) 위에서 모서리가 어긋난다. }
    { 부모는 항상 windowed 컨트롤이므로 TCustomControl 로 본다(그래픽 컨트롤은 부모가 못 된다). }
    if Parent is TCustomControl then
    begin
      Result := TCustomControl(Parent).PaintedBgColorFor(Self);
    end
    else
    begin
      Result := Parent.ColorForChildren;
    end;
  end;

  if Result = clNone then
  begin
    Result := Theme('bg');
  end;
end;

procedure TGraphicControl.StyleFillBox(const ARect: TRect; const AStyle: TResolvedStyle; ADefBg: TColor; ADefRadius: Integer);
begin
  var LBg: TColor;

  if not ResolveStyleColor(AStyle.Bg, ADefBg, LBg) then
  begin
    Exit;   // 투명 → 미채움
  end;

  var LRadius := PickInt(AStyle.Radius, ADefRadius);

  if LRadius > 0 then
  begin
    { 코너 삼각형을 부모색으로 메움 — 흰 점 아티팩트 방지 }
    D2D.FillRect(ARect, ParentBgColor);
    D2D.FillRoundRect(ARect, LRadius, LBg);
  end
  else
  begin
    D2D.FillRect(ARect, LBg);
  end;
end;

function TGraphicControl.StyleTextColor(const AStyle: TResolvedStyle; ADefColor: TColor; out ADraw: Boolean): TColor;
begin
  ADraw := ResolveStyleColor(AStyle.Fg, ADefColor, Result);
end;

function TGraphicControl.FocusWithoutTabStop: Boolean;
begin
  Result := False;
end;

procedure TGraphicControl.SetStyleClass(const AValue: string);
begin
  if FStyleClass <> AValue then
  begin
    FStyleClass := AValue;
    StyleTextChanged;
    Invalidate;
  end;
end;

function TGraphicControl.BeginD2DPaint: Boolean;
begin
  Result := False;

  if csDestroying in ComponentState then
    Exit;

  if (ClientWidth <= 0) or (ClientHeight <= 0) then
    Exit;

  { 창 없는 플랫폼: 폼이 연 프레임(PaintTarget)에 얹혀 그린다 — TCustomControl.BeginD2DPaint 참조. }
  var LTarget := PaintTarget;
  if LTarget = nil then
    Exit;
  if FD2DCanvas = nil then
    FD2DCanvas := TD2DCanvas.Create;
  var LBase: TD2D1Matrix3x2F;
  LTarget.GetTransform(LBase);
  FD2DCanvas.AttachSharedFrame(LTarget, LBase);
  PrepareCanvasFont;
  Result := FD2DCanvas.BeginDraw;
  Exit;

  { Parent handle이 유효할 때만 Canvas.Handle이 안전 }
  if (Parent = nil) or not Parent.HandleAllocated then
    Exit;

  if FD2DCanvas = nil then
    FD2DCanvas := TD2DCanvas.Create;

  { 배율 + 글꼴 — 재는 경로와 같은 준비를 쓴다(PrepareCanvasFont 주석 참조). }
  PrepareCanvasFont;

end;

procedure TGraphicControl.DoPaint;
begin
  { 서브클래스에서 오버라이드 }
end;

function TGraphicControl.SetDisplayText(const AValue: string): Boolean;
begin
  { 글자를 받는 컨트롤만 재정의한다 — 여기서는 받지 않았다고 알린다. }
  Result := False;
end;

function TGraphicControl.MeasureTextWidth(const AText: string): Integer;
begin
  if AText = '' then
    Exit(0);

  if csDestroying in ComponentState then
    Exit(0);

  { 주의: 재려고 캔버스를 만들지 않는다 — 하나에 70ms 다(TCustomControl.MeasureTextWidth 의 설명). }
  if FD2DCanvas <> nil then
  begin
    { 주의: 그리기와 <b>같은</b> 준비 — 배율을 빠뜨리면 잰 폭보다 그린 글자가 넓어진다. }
    PrepareCanvasFont;

    Exit(FD2DCanvas.TextWidth(AText));
  end;

  var LMeasure := MeasureBegin(CurrentPPI);
  try
    LMeasure.SetFont(Font.Name, Font.Size);

    Result := LMeasure.TextWidth(AText);
  finally
    MeasureEnd;
  end;
end;

procedure TGraphicControl.ParentInvalidated;
begin
  Invalidate;
end;

procedure TGraphicControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 재정의한 컨트롤만 그린다 — 베이스는 그릴 것이 없다. }
end;

procedure TGraphicControl.Paint;
begin
  { 주의: DoPaintD2D 를 재정의하지 않은 컨트롤은 DoPaint(스스로 열고 닫는 약속)로 간다. }
  var LHook: TD2DPaintHook := DoPaintD2D;

  if RealCodeAddress(TMethod(LHook).Code) = RealCodeAddress(@TGraphicControl.DoPaintD2D) then
  begin
    DoPaint;

    Exit;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  { 주의: BeginD2DPaint 로 연 프레임은 반드시 EndDraw 로 닫는다 — 안 닫으면 아무것도 화면에 나오지 않는다. }
  try
    DoPaintD2D(D2D);
  finally
    D2D.EndDraw;
  end;
end;

procedure TGraphicControl.ThemeChanged;
begin
  Invalidate;
end;

procedure TGraphicControl.SetTransparent(const AValue: Boolean);
begin
  if FTransparent = AValue then
  begin
    Exit;
  end;

  FTransparent := AValue;
  if AValue then
    ControlStyle := ControlStyle - [csOpaque]
  else
    ControlStyle := ControlStyle + [csOpaque];

  Invalidate;
end;

{$ENDREGION}

{$REGION 'TBorder'}
constructor TBorder.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  { 현재값과 기본값(FDef*)을 함께 초기화 — stored 판정은 F <> FDef 비교 }
  FColor := clNone;
  FDefColor := clNone;
  FCornerRadius := 0;
  FDefCornerRadius := 0;
  FShape := bscRectangle;
  FDefShape := bscRectangle;
  FStyle := blsSolid;
  FDefStyle := blsSolid;
  FVisible := False;
  FDefVisible := False;
  FWidth := 1;
  FDefWidth := 1;
end;

procedure TBorder.Changed;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TBorder.Assign(ASource: TPersistent);
begin
  if ASource is TBorder then
  begin
    { FDef* 는 복사하지 않는다 — 소유 컨트롤별 기본값(stored 판정 기준)을 유지 }
    var LSrc := TBorder(ASource);
    FColor := LSrc.FColor;
    FCornerRadius := LSrc.FCornerRadius;
    FShape := LSrc.FShape;
    FStyle := LSrc.FStyle;
    FVisible := LSrc.FVisible;
    FWidth := LSrc.FWidth;
    Changed;
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TBorder.InitDefaults(AVisible: Boolean; AShape: TBorderShape; AColor: TColor; ACornerRadius: Integer);
begin
  { 소유 컨트롤 생성자 전용 — 현재값과 기본값을 함께 설정해 dfm stored 판정 기준을 맞춘다.
    OnChange 는 발화하지 않는다(생성 중 Realign/Invalidate 불필요). Width/LineStyle 은 유지. }
  FVisible := AVisible;
  FDefVisible := AVisible;
  FShape := AShape;
  FDefShape := AShape;
  FColor := AColor;
  FDefColor := AColor;
  FCornerRadius := ACornerRadius;
  FDefCornerRadius := ACornerRadius;
end;

function TBorder.IsColorStored: Boolean;
begin
  Result := FColor <> FDefColor;
end;

function TBorder.IsCornerRadiusStored: Boolean;
begin
  Result := FCornerRadius <> FDefCornerRadius;
end;

function TBorder.IsShapeStored: Boolean;
begin
  Result := FShape <> FDefShape;
end;

function TBorder.IsStyleStored: Boolean;
begin
  Result := FStyle <> FDefStyle;
end;

function TBorder.IsVisibleStored: Boolean;
begin
  Result := FVisible <> FDefVisible;
end;

function TBorder.IsWidthStored: Boolean;
begin
  Result := FWidth <> FDefWidth;
end;

procedure TBorder.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed;
  end;
end;

procedure TBorder.SetCornerRadius(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FCornerRadius <> LVal then
  begin
    FCornerRadius := LVal;
    Changed;
  end;
end;

procedure TBorder.SetShape(const AValue: TBorderShape);
begin
  if FShape <> AValue then
  begin
    FShape := AValue;
    Changed;
  end;
end;

procedure TBorder.SetStyle(const AValue: TBorderLineStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Changed;
  end;
end;

procedure TBorder.SetVisible(const AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed;
  end;
end;

procedure TBorder.SetWidth(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FWidth <> LVal then
  begin
    FWidth := LVal;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBorderedControl'}
constructor TBorderedControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FBorder := TBorder.Create(Self);
  FBorder.OnChange := BorderChanged;
end;

destructor TBorderedControl.Destroy;
begin
  inherited;

  { inherited 소멸 중(자식 파괴 → AdjustClientRect/BorderThickness 호출 가능)에도
    FBorder 가 살아 있도록 inherited 이후에 해제한다 }
  FreeAndNil(FBorder);
end;

procedure TBorderedControl.SetBorder(const AValue: TBorder);
begin
  FBorder.Assign(AValue);
end;

procedure TBorderedControl.BorderChanged(ASender: TObject);
begin
  { 두께/표시 변경이 AdjustClientRect 에 반영되도록 자식 재배치 후 다시 그림 }
  Realign;

  { 모양·반지름이 바뀌면 창 영역도 따라가야 한다 }
  UpdateRoundRegion;
  UpdateChildRegions;
  Invalidate;
end;

function TBorderedControl.BorderThickness: Integer;
begin
  Result := 0;

  { 소멸 경로에서 FBorder 해제 후 호출될 수 있으므로 가드 }
  if not Assigned(FBorder) then
  begin
    Exit;
  end;

  if FBorder.Visible then
  begin
    Result := MulDiv(FBorder.Width, CurrentPPI, 96);
  end;
end;

procedure TBorderedControl.AdjustClientRect(var Rect: TRect);
begin
  inherited AdjustClientRect(Rect);

  var LT := BorderThickness;
  if LT > 0 then
  begin
    InflateRect(Rect, -LT, -LT);
  end;

  { 둥근 모서리는 여기서 손대지 않는다 — 자식은 제자리에 두고 UpdateRoundRegion 이
    창 영역으로 잘라낸다. 반지름만큼 물리면 네 변에 배경 띠가 생긴다. }
end;

procedure TBorderedControl.CreateWnd;
begin
  inherited;
  UpdateRoundRegion;

  { 주의: 자식 영역도 <b>여기서</b> 다시 건다. 자식 정렬(AlignControls)은 부모 핸들이 생기기
    전에 끝나 있어서, 거기서만 걸면 HandleAllocated 가드에 걸려 조용히 통과한다 —
    클리핑이 한 번도 적용되지 않아 모서리가 계속 자식 밑에 깔려 있었다. }
  UpdateChildRegions;
end;

procedure TBorderedControl.Resize;
begin
  inherited;
  UpdateRoundRegion;
  UpdateChildRegions;
end;

procedure TBorderedControl.AlignControls(AControl: TControl; var Rect: TRect);
begin
  inherited;

  { 자식이 재배치된 뒤라야 자를 위치를 안다 }
  UpdateChildRegions;
end;

procedure TBorderedControl.UpdateChildRegions;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LRounded := Assigned(FBorder) and FBorder.Visible and (FBorder.Shape = bscRounded)
    and (FBorder.CornerRadius > 0);

  if not LRounded then
  begin
    { 주의: 우리가 걸었던 자식만 해제한다 — 그 외 자식의 자체 영역은 건드리지 않는다 }
    for var LWnd in FChildRgnHandles do
    begin
      if Winapi.Windows.IsWindow(LWnd) then
      begin
        Winapi.Windows.SetWindowRgn(LWnd, 0, True);
      end;
    end;

    FChildRgnHandles := nil;
    Exit;
  end;

  var LW := BorderThickness;
  var LRadius := Max(0, MulDiv(FBorder.CornerRadius, CurrentPPI, 96) - LW);

  var LApplied: TArray<HWND> := nil;
  for var I := 0 to ControlCount - 1 do
  begin
    if not (Controls[I] is TWinControl) then
    begin
      Continue;
    end;

    var LChild := TWinControl(Controls[I]);

    { 보이지 않는 자식은 건너뛴다. 보이는데 아직 핸들이 없으면 Handle 접근으로 만든다 —
      부모 핸들이 이미 있으므로 안전하고, 이때 걸지 않으면 다음 재배치까지 클리핑이 빈다. }
    if not LChild.Visible then
    begin
      Continue;
    end;

    { 부모의 안쪽 라운드를 자식 좌표계로 옮겨 자른다. +1 은 우/하 경계가 배타적이기 때문 }
    var LRgn := Winapi.Windows.CreateRoundRectRgn(
      LW - LChild.Left,
      LW - LChild.Top,
      Width - LW - LChild.Left + 1,
      Height - LW - LChild.Top + 1,
      LRadius * 2,
      LRadius * 2);

    { 영역 소유권은 OS 로 넘어간다 — DeleteObject 금지 }
    Winapi.Windows.SetWindowRgn(LChild.Handle, LRgn, True);

    LApplied := LApplied + [LChild.Handle];
  end;

  FChildRgnHandles := LApplied;
end;

function TBorderedControl.UseRoundRegion: Boolean;
begin
  Result := True;
end;

procedure TBorderedControl.UpdateRoundRegion;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LRounded := Assigned(FBorder) and FBorder.Visible and (FBorder.Shape = bscRounded)
    and (FBorder.CornerRadius > 0) and UseRoundRegion;

  if not LRounded then
  begin
    { 주의: 우리가 건 영역만 해제한다. 무조건 지우면 자기 영역을 따로 설정하는 하위
      (Vcl.PageControl 등)의 모양을 말없이 망가뜨린다. }
    if FRoundRgnApplied then
    begin
      FRoundRgnApplied := False;
      Winapi.Windows.SetWindowRgn(Handle, 0, True);
    end;

    Exit;
  end;

  var LRadius := MulDiv(FBorder.CornerRadius, CurrentPPI, 96);

  { +1 은 CreateRoundRectRgn 이 우/하 경계를 배타적으로 보기 때문 }
  var LRgn := Winapi.Windows.CreateRoundRectRgn(0, 0, Width + 1, Height + 1,
    LRadius * 2, LRadius * 2);

  { 영역 소유권은 OS 로 넘어간다 — DeleteObject 금지 }
  Winapi.Windows.SetWindowRgn(Handle, LRgn, True);
  FRoundRgnApplied := True;
end;

procedure TBorderedControl.DrawBorder(AState: TControlStyleState);
begin
  { 소멸 경로에서 FBorder 해제 후 호출될 수 있으므로 가드 }
  if not Assigned(FBorder) then
  begin
    Exit;
  end;

  if not FBorder.Visible then
  begin
    Exit;
  end;

  { 색: Border.Color 우선, clNone 이면 테마. 스타일시트가 다시 override(StyleDrawBorder 내부). }
  var LDef := FBorder.Color;
  if LDef = clNone then
  begin
    LDef := Theme('border');
  end;

  var LRadius := 0;
  if FBorder.Shape = bscRounded then
  begin
    LRadius := MulDiv(FBorder.CornerRadius, CurrentPPI, 96);
  end;

  { 스트로크는 경계 중심에 그려지므로 두께 절반만큼 인셋 — 바깥 절반 클리핑 방지 }
  var LW := MulDiv(FBorder.Width, CurrentPPI, 96);
  var LHalf := Round(LW / 2);
  var LRect := ClientRect;
  InflateRect(LRect, -LHalf, -LHalf);

  StyleDrawBorder(LRect, ResolvedStyle(AState), LDef, LW, LRadius, FBorder.Style);
end;

function TBorderedControl.GetBorderStyle: TBorderStyle;
begin
  Result := if FBorder.Visible then bsSingle else bsNone;
end;

procedure TBorderedControl.SetBorderStyle(AValue: TBorderStyle);
begin
  FBorder.Visible := AValue = bsSingle;
end;

procedure TBorderedControl.SetBorderEdges(const AValue: TBorderEdges);
begin
  if FBorderEdges = AValue then
  begin
    Exit;
  end;

  FBorderEdges := AValue;
  Invalidate;
end;

procedure TBorderedControl.DrawBorderEdgeLines(const AColor: TColor; AWidth: Single);
begin
  if FBorderEdges = [] then
  begin
    Exit;
  end;

  if not Assigned(D2D) then
  begin
    Exit;
  end;

  { 주의: 둥근 모서리면 <b>곡선 구간을 비켜서</b> 그린다.
    가장자리 선은 곧은 직선이라 모서리까지 밀고 나가면, 안으로 휘어 들어간 외곽선
    바깥으로 토막이 삐져나온다 — 외곽선과 무관한 <b>막대 하나</b>가 붙어 보인다.
    반지름만큼 물러나면 직선 구간에만 겹쳐 외곽선과 하나로 이어진다. }
  var LR := 0;
  if Assigned(FBorder) and (FBorder.Shape = bscRounded) then
  begin
    LR := MulDiv(FBorder.CornerRadius, CurrentPPI, 96);
  end;

  if beTop in FBorderEdges then
  begin
    D2D.DrawHLine(LR, ClientWidth - LR, 0, AColor, 1.0, AWidth);
  end;

  if beBottom in FBorderEdges then
  begin
    D2D.DrawHLine(LR, ClientWidth - LR, ClientHeight - 1, AColor, 1.0, AWidth);
  end;

  if beLeft in FBorderEdges then
  begin
    D2D.DrawVLine(0, LR, ClientHeight - LR, AColor, 1.0, AWidth);
  end;

  if beRight in FBorderEdges then
  begin
    D2D.DrawVLine(ClientWidth - 1, LR, ClientHeight - LR, AColor, 1.0, AWidth);
  end;
end;

procedure TBorderedControl.DrawBorderEdges;
begin
  if (FBorderEdges = []) or (not Assigned(FBorder)) then
  begin
    Exit;
  end;

  var LColor := FBorder.Color;
  if LColor = clNone then
  begin
    LColor := Theme('border');
  end;

  DrawBorderEdgeLines(LColor, MulDiv(FBorder.Width, CurrentPPI, 96));
end;

function TBorderedControl.HasVisibleBorder: Boolean;
begin
  if FBorderEdges <> [] then
  begin
    Exit(True);
  end;

  Result := Assigned(FBorder) and FBorder.Visible and (FBorder.Style <> blsNone);
end;

procedure TBorderedControl.DrawFocusBorder(const ARect: TRect; AColor: TColor; AAlpha: Single);
begin
  { 주의: 테두리가 없는 컨트롤에는 그리지 않는다 — 선언부의 설명 참조. }
  if not HasVisibleBorder then
  begin
    Exit;
  end;

  if not Assigned(D2D) then
  begin
    Exit;
  end;

  D2D.DrawFocusRect(ARect, AColor, AAlpha);
end;
{$ENDREGION}

{$REGION 'TBorderedGraphicControl'}
constructor TBorderedGraphicControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FBorder := TBorder.Create(Self);
  FBorder.OnChange := BorderChanged;
end;

destructor TBorderedGraphicControl.Destroy;
begin
  inherited;

  { inherited 소멸 중 FBorder 접근 가능성에 대비해 inherited 이후에 해제한다 }
  FreeAndNil(FBorder);
end;

procedure TBorderedGraphicControl.SetBorder(const AValue: TBorder);
begin
  FBorder.Assign(AValue);
end;

procedure TBorderedGraphicControl.BorderChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TBorderedGraphicControl.DrawBorder(AState: TControlStyleState);
begin
  { 소멸 경로에서 FBorder 해제 후 호출될 수 있으므로 가드 }
  if not Assigned(FBorder) then
  begin
    Exit;
  end;

  if not FBorder.Visible then
  begin
    Exit;
  end;

  var LDef := FBorder.Color;
  if LDef = clNone then
  begin
    LDef := Theme('border');
  end;

  var LRadius := 0;
  if FBorder.Shape = bscRounded then
  begin
    LRadius := MulDiv(FBorder.CornerRadius, CurrentPPI, 96);
  end;

  { 스트로크는 경계 중심에 그려지므로 두께 절반만큼 인셋 — 바깥 절반 클리핑 방지 }
  var LW := MulDiv(FBorder.Width, CurrentPPI, 96);
  var LHalf := Round(LW / 2);
  var LRect := ClientRect;
  InflateRect(LRect, -LHalf, -LHalf);

  StyleDrawBorder(LRect, ResolvedStyle(AState), LDef, LW, LRadius, FBorder.Style);
end;
{$ENDREGION}

var
  ControlsResStrings: array[0..4] of TResStringItem;

initialization
  ControlsResStrings[0].Res := @SBaseDesign_Front; ControlsResStrings[0].Name := 'SBaseDesign_Front';
  ControlsResStrings[1].Res := @SBaseDesign_Back; ControlsResStrings[1].Name := 'SBaseDesign_Back';
  ControlsResStrings[2].Res := @SBaseDesign_Delete; ControlsResStrings[2].Name := 'SBaseDesign_Delete';
  ControlsResStrings[3].Res := @SBaseDesign_Edit; ControlsResStrings[3].Name := 'SBaseDesign_Edit';
  ControlsResStrings[4].Res := @SBaseDisplayTextNotAcceptedFormat; ControlsResStrings[4].Name := 'SBaseDisplayTextNotAcceptedFormat';
  RegisterLangStrings('Vcl.Controls', ControlsResStrings);
  { 컨트롤들의 문구 — 언어 파일이 없는 앱에서도 나오게 코드에 든다 }
  RegisterLangText('ko', ControlsLangKorean);
  RegisterLangText('en', ControlsLangEnglish);
  { 주의: Vcl.AnimEngine(core, FBCore)은 vcl370 을 non-delay 로 끌고 들어오지 않으려고 TControl 을
    직접 참조하지 않는다 — 프레임 끝 무효화는 GAnimInvalidateProc 훅을 통해서만 일어난다.
    이 유닛(Vcl.Controls)이 그 기본 구현을 등록한다. 등록 위치로 Vcl.Controls 를 고른 근거:
    Vcl.Animate·Vcl.Animation·Vcl.Bar.Popup·Vcl.Labels·Vcl.NavView·Vcl.RangeControls·Vcl.ScrollText 는
    전부 FBControls.dpk 안에서 Vcl.Controls 와 함께 패키지화되며(런타임 패키지는 로드 시 자신이
    포함한 모든 유닛의 initialization 을 링크 순서대로 실행한다), Vcl.Direct2D 는 오히려
    Vcl.Controls 가 uses 하는 쪽이라 Vcl.Controls 보다 먼저 링크된다. 즉 "SC 컨트롤을 쓰면" FBControls
    가 로드되고, 이 초기화 절이 앱의 첫 애니메이션보다 항상 먼저 돈다. }
  GAnimInvalidateProc :=
    procedure(const AComponent: TComponent)
    begin
      if AComponent is TControl then
      begin
        TControl(AComponent).Invalidate;
      end;
    end;

  { 주의: 같은 이유의 두 번째 훅 — Vcl.UIAProvider(FBUIA)는 Vcl.HtmlText 를 알지 않는다.
    FBUIA 가 FBControls 아래에 있어야 멀티미디어·시리얼처럼 컨트롤 라이브러리를 쓰지
    않는 패키지도 UIA 를 얹을 수 있기 때문이다. 태그 제거기는 여기서 꽂는다 —
    위 GAnimInvalidateProc 와 같은 근거로 Vcl.Controls 가 등록 위치다. }
  UIASetPlainTextFunc(HtmlTextToPlain);

  { TObjectJson.Apply 가 컨트롤의 속성 여러 개를 바꾸는 동안 다시 그리기를 한 번으로 묶는다. }
  TObjectJson.RegisterUpdateScope(TCustomControl, JsonUpdateBegin, JsonUpdateEnd);

finalization
  { 주의: 이 패키지의 코드 주소를 rtl 의 등록 표에 남긴 채 내려가지 않는다. }
  TObjectJson.Unregister(TCustomControl);
  { 주의: 훅을 건 채로 끝나지 않게 한다 — 남기면 이미 사라진 객체의 메서드가
    Application.OnMessage 에 걸린 채로 남는다. }
  FreeAndNil(GWheelDelivery);
  UnregisterLangStrings(ControlsResStrings);

end.
