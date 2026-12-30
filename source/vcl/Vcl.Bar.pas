/// <summary>
///   Vcl.Bar 툴바 및 메뉴바 컴포넌트
/// </summary>
unit Vcl.Bar;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  System.Math,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  System.Async,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.ActnList,   { TCustomAction — Action 프로퍼티가 캡션·활성·체크를 끌어온다 }
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.BarBase,
  Vcl.ImgList,
  Vcl.FontTypes,
  Vcl.ButtonRender,
  Vcl.ButtonTypes,
  Vcl.CommandManager,
  Vcl.MenuManager,
  Vcl.Direct2D,
  Vcl.OwnerDraw,
  Vcl.ControlEvents,
  Vcl.ListBox,
  Vcl.PopupControl,
  System.Settings,
  Vcl.Style,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

const
  /// <summary>
  ///   드롭다운 아이템이 우측에 비워 두는 폭(96DPI 논리 px).
  /// </summary>
  /// <remarks>
  ///   주의: 꺾쇠 <b>글리프 박스(14, <c>Vcl.ButtonRender.CChevronSz</c>)에 좌우 1px 여유</b>만 준 값이다.
  ///   꺾쇠는 SVG 를 14×14 박스에 그리는 것이라 실제 획은 그보다 작아, 칸을 더 벌려도
  ///   여백만 늘 뿐 보기 좋아지지 않는다(28 이면 8px 이 통째로 빈 칸이고 20 도 헐겁다). 꺾쇠는 이 칸의 <b>중앙</b>에 놓는다(PaintTo 참조).
  /// </remarks>
  CBarDropdownArrowWidth = 16;
  CBarItemPaddingH = 8;
  CBarMenuItemPaddingH = 6;
  CBarMenuItemHeight = 26;
  /// <summary>팝업 메뉴의 위·아래 안쪽 여백. 높이 계산(CalcMenuHeight)과 배치(DoLayout)가
  ///   <b>둘 다</b> 이 값을 써야 창과 콘텐츠가 어긋나지 않는다.</summary>
  CBarPopupPadV = 4;
  /// <summary>팝업 메뉴 구분선 한 줄의 높이.</summary>
  CBarPopupSepH = 7;
  /// <summary>
  ///   <see cref="TMenuItem.SubCaption"/> 이 있는 항목이 <b>덧쓰는</b> 높이.
  ///   그 항목의 전체 높이는 <c>CBarMenuItemHeight + 이 값</c> 이다.
  /// </summary>
  /// <remarks>
  ///   주의: 높이를 재는 곳(<c>CalcMenuHeight</c>)과 배치하는 곳(<c>DoLayout</c>)이 <b>같은
  ///   계산</b>을 써야 한다 — 어긋나면 창 높이와 항목 자리가 맞지 않는다.
  ///   그래서 둘 다 <c>TPopupWindow.MenuRowHeight</c> 를 거친다.
  /// </remarks>
  CBarMenuSubCaptionH = 16;
  CBarMenuGutterWidth = 28;
  CBarMenuMinWidth = 120;

type
  /// <summary>
  ///   펼친 메뉴(팝업 메뉴·메뉴 줄과 그 하위 메뉴, 툴바 드롭다운 목록)의 간격 — 모두 96DPI 논리 px.
  /// </summary>
  /// <remarks>
  ///   주의: 툴바 드롭다운(<c>TToolItem.SubItems</c>)은 메뉴 창이 아니라 <c>TListBox</c> 라 제 기본값
  ///   (줄 24 · 여백 8 · 폭 150)이 따로 있다 — 여기서 기본과 <b>다르게</b> 정한 값만 그 목록에 적용된다.
  /// </remarks>
  TMenuMetrics = record
    /// <summary>항목 한 줄의 높이.</summary>
    ItemHeight: Integer;
    /// <summary>항목 내용의 좌우 여백.</summary>
    PaddingH: Integer;
    /// <summary>메뉴의 최소 폭.</summary>
    MinWidth: Integer;
    /// <summary>기본 여백보다 넓힌 만큼 — 아이콘·글자·화살표가 이만큼 안으로 들어온다.</summary>
    function ExtraPadding: Integer;
  end;

var
  /// <summary>
  ///   앱 전체 메뉴 간격. 바꾸면 다음에 여는 메뉴부터 적용된다.
  /// </summary>
  /// <example>
  ///   <code>
  ///   MenuMetrics.ItemHeight := 32;
  ///   MenuMetrics.PaddingH := 12;
  ///   MenuMetrics.MinWidth := 200;
  ///   </code>
  /// </example>
  MenuMetrics: TMenuMetrics = (ItemHeight: CBarMenuItemHeight; PaddingH: CBarMenuItemPaddingH; MinWidth: CBarMenuMinWidth);

const

  /// <summary>
  ///   UIA ExpandCollapse/Invoke 의 비동기 드롭다운·메뉴 오픈 트리거 메시지(ToolBar/MenuBar 공용).
  ///   OpenMenu / ShowDropdown 은 자체 모달 메시지 루프로 팝업이 닫힐 때까지 반환하지 않으므로,
  ///   UIA 패턴 메서드(RunMain → TThread.Synchronize)에서 직접 호출하면 UIA 스레드가 hang 된다.
  ///   PostMessage 로 메인 스레드에 위임하고 즉시 반환한다. WParam = 대상 항목/메뉴 인덱스.
  /// </summary>
  CM_SCUIA_EXPAND = WM_APP + 219;

  /// <summary>
  ///   Alt·F10 으로 메뉴바를 여는 메시지(<see cref="TMenuKeys"/> 가 보낸다). 메뉴는 모달 루프로 열리므로
  ///   메시지 훅 안에서 열지 않고 이 메시지로 미룬다.
  /// </summary>
  CM_SCMENUBAR_KEYACTIVATE = WM_APP + 223;

type
  TToolBar = class;
  TPopupMenu = class;

  /// <summary>
  ///   메뉴 아이템 클릭 이벤트. <c>ASender</c> 로 <b>눌린 아이템</b>(<see cref="TMenuItem"/>)이 넘어옵니다.
  /// </summary>
  /// <remarks>
  ///   <c>Vcl.ControlEvents</c> 의 <see cref="TNotifyProc"/> 별칭이다 — <c>AddItem</c>·<c>AddToolItem</c> 이 받는
  ///   람다이고, 같은 람다를 <c>MapEvent</c> 로 감싸 툴바 항목의 <c>OnClick</c> 에도 걸 수 있다.
  /// </remarks>
  TMenuClickEvent = Vcl.ControlEvents.TNotifyProc;

  /// <summary>
  ///   버튼 스타일
  /// </summary>
  TToolButtonStyle = (
    bbsNormal,
    bbsCheck
  );

  /// <summary>
  ///   버튼 표시 스타일
  /// </summary>
  TDisplayStyle = (
    dsIconOnly,
    dsTextOnly,
    dsIconAndText
  );

  /// <summary>
  ///   툴바 아이템 종류
  /// </summary>
  TToolItemType = (
    tisButton,
    tisDropdown,
    tisToggle,
    tisSeparator,
    tisText,
    tisSpacer,      // 빈 간격. Width>0 이면 고정 간격, Width=0 이면 스프링(잔여 공간 흡수).
    tisControlHost  // 자식 컨트롤 호스트(폰트명/크기 콤보·스타일 그룹·색버튼). 자식이 직접 그림.
  );

  TToolItem = class;

  /// <summary>
  ///   툴바 항목의 상태를 갱신하는 람다 — <c>MapEvent</c> 로 감싸 <c>TToolItem.OnUpdate</c> 에 건다.
  /// </summary>
  /// <remarks>
  ///   보낸 이를 항목 타입으로 받는다 — <c>OnUpdate</c>(<c>TNotifyEvent</c>)는 항목 자신을 <c>Sender</c> 로 넘긴다.
  /// </remarks>
  TToolUpdateEvent = reference to procedure(AItem: TToolItem);

  /// <summary>
  ///   드롭다운 하위 아이템(데이터 모델). 드롭다운 표시 시 런타임 TListBox로 변환됩니다.
  /// </summary>
  TToolSubItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    FCaption: string;
    FChecked: Boolean;
    FColor: TColor;
    FCommandName: string;
    FEnabled: Boolean;
    FHint: string;
    FTag: Integer;
    FIconName: string;
    FImageIndex: Integer;
    FIsSeparator: Boolean;
    FMenuId: string;

    FOnClick: TNotifyEvent;
    FOnSelect: TProc;
    procedure SetCaption(const AValue: string);
    procedure SetChecked(AValue: Boolean);
    procedure SetColor(AValue: TColor);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetIsSeparator(AValue: Boolean);
    function  GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure ActionChanged;
  public
    destructor Destroy; override;
    /// <summary>클릭을 보낸다 — 처리기가 따로 있으면 그것, 아니면 연결된 액션을 실행한다.</summary>
    procedure InvokeClick;
    constructor Create(ACollection: TCollection); override;

    /// <summary>
    ///   선택 핸들러가 하나라도 붙어 있는지 — <see cref="OnClick"/> / <see cref="OnSelect"/> / 액션 중 아무거나.
    /// </summary>
    /// <returns>하나라도 지정돼 있으면 True</returns>
    function  HasSelectHandler: Boolean;

    /// <summary>
    ///   지정된 선택 핸들러를 <b>모두</b> 실행합니다(<c>OnClick</c>·액션 → <c>OnSelect</c> 순).
    ///   자기 자신을 <c>Sender</c> 로 넘깁니다.
    /// </summary>
    procedure InvokeSelectHandlers;

    /// <summary>선택 시 콜백 (런타임 전용 — 스트리밍 불가)</summary>
    property OnSelect: TProc read FOnSelect write FOnSelect;
  published
    /// <summary>연결할 액션. 캡션·활성·표시·힌트·아이콘·체크가 액션을 따라가고, 누르면 실행된다.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>표시 텍스트</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>식별 색상 (clNone이면 없음)</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>연결할 커맨드 이름. 드롭다운 표시 직전 Enabled가 이 커맨드에서 재동기화됩니다.</summary>
    property CommandName: string read FCommandName write FCommandName;
    /// <summary>
    ///   이 항목이 <b>지금 값</b>인지. 소유 아이템의 <c>ShowSubItemMarks</c> 가 켜져 있을 때
    ///   드롭다운에 체크 표시로 나온다.
    /// </summary>
    property Checked: Boolean read FChecked write SetChecked default False;
    /// <summary>활성화 여부</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>SVG 아이콘 이름</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>바의 <c>Images</c> 에서 그릴 번호. 유효하면 <see cref="IconName"/> 보다 우선한다. -1 이면 쓰지 않는다.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>
    ///   호출자가 쓰는 임의의 정수. 컴포넌트는 읽지도 쓰지도 않는다 — 셸이 "이 항목이
    ///   무엇인지" 를 항목 자신에 담아 두는 자리다(인덱스로 맞추면 항목을 끼워 넣는 순간
    ///   어긋난다).
    /// </summary>
    property Tag: Integer read FTag write FTag default 0;
    /// <summary>구분선 여부</summary>
    property IsSeparator: Boolean read FIsSeparator write SetIsSeparator default False;
    /// <summary>툴팁·상태 표시줄에 낼 설명. <c>'짧은힌트|긴힌트'</c> 관례를 쓴다.</summary>
    /// <remarks>
    ///   주의: 툴바가 좁아 항목이 <b>드롭다운으로 접힐 때</b> 원래 항목의 힌트를 여기로 옮긴다
    ///   (<c>TToolBar.AddOverflowEntry</c>). 접힌 자리는 아이콘도 캡션도 줄어들어
    ///   <b>설명이 더 필요한</b> 곳인데, 옮기지 않으면 거기서만 설명이 사라진다.
    /// </remarks>
    property Hint: string read FHint write FHint;

    /// <summary>
    ///   선택 시 실행되는 <b>디자이너용 이벤트</b>. <c>Sender</c> 로 고른 하위 항목 자신이 넘어옵니다.
    /// </summary>
    /// <remarks>
    ///   중첩 컬렉션 에디터에서 하위 항목을 고른 뒤 오브젝트 인스펙터로 붙일 수 있는 유일한
    ///   선택 이벤트다 — 익명 메서드인 <see cref="OnSelect"/> 는 DFM 에 스트리밍되지 않기 때문이다.
    ///   코드로 람다를 걸 때는 <c>MapEvent</c> 를 쓰되 주인은 툴바로 준다(항목은 컴포넌트가 아니다).
    /// </remarks>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    /// <summary>메뉴 정보 식별자. 비어 있지 않으면 선택될 때 <c>TMenuManager.Instance.Click</c> 으로 메뉴 정보가 넘어간다.</summary>
    property MenuId: string read FMenuId write FMenuId;
  end;

  /// <summary>
  ///   드롭다운 하위 아이템 컬렉션
  /// </summary>
  TToolSubItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TToolSubItem;
  protected
    { 주의: 항목이 부르는 <c>Changed</c> 를 <b>실제 다시 그리기로 잇는다</b>.
      이 재정의가 없으면 하위 항목의 값을 코드로 바꿔도 <b>화면은 그대로</b>다 —
      <c>TCollection.Update</c> 기본 구현이 비어 있기 때문이다(메뉴 컬렉션도 같다). }
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>하위 아이템을 추가합니다.</summary>
    function Add: TToolSubItem; overload;
    /// <summary>캡션·실행 본문을 지정해 하위 항목을 추가합니다(코드 조립용).</summary>
    /// <param name="ACaption">표시 텍스트.</param>
    /// <param name="AOnSelect">선택 시 실행할 본문. nil 이면 나중에 붙인다.</param>
    /// <param name="AIconName">SVG 아이콘 이름.</param>
    /// <returns>추가된 하위 항목.</returns>
    function Add(const ACaption: string; AOnSelect: TProc = nil;
      const AIconName: string = ''): TToolSubItem; overload;
    /// <summary>구분선을 추가합니다.</summary>
    /// <returns>추가된 구분선 항목.</returns>
    function AddSeparator: TToolSubItem;

    /// <summary>인덱스로 하위 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TToolSubItem read GetItem; default;
  end;

  /// <summary>
  ///   통합 툴바 아이템. ItemType으로 버튼/드롭다운/토글/구분선/텍스트를 모두 표현합니다.
  ///   기존 5개 서브클래스(TToolButton/TBarDropdownItem/...)는 이 클래스의 별칭입니다.
  /// </summary>
  TToolItem = class(TBarItem)
  private
    FAction: TBasicAction;
    FButtonStyle: TToolButtonStyle;
    FChecked: Boolean;
    FColor: TColor;
    FColorKind: TColorKind;   // tisControlHost 색버튼의 종류(전경/배경) — SetColor 매칭용
    FControl: TControl;   // 호스팅 자식 컨트롤(nil=일반 D2D 아이템). 소유는 toolbar.
    FDisplayStyle: TDisplayStyle;
    FFinishesEdit: Boolean;
    FGroupIndex: Integer;
    FItemType: TToolItemType;
    FShowSubItemMarks: Boolean;
    FSubItems: TToolSubItems;
    FTextColor: TColor;
    { 툴바가 자식 컨트롤을 맡아 만든 호스트 항목 — 폼 파일에 쓰지 않고(컨트롤이 파일에 있다), 컨트롤은 폼이 소유한다 }
    FAuto: Boolean;
    { 툴바가 스스로 채운 항목(TControlToolBar) — 폼 파일에 쓰지 않는다 }
    FBuiltIn: Boolean;

    FOnChanged: TProc<Boolean>;
    FOnClick: TNotifyEvent;
    FOnExecute: TProc;
    FOnItemSelect: TProc<Integer>;
    FOnUpdate: TNotifyEvent;
    procedure SetTextColor(AValue: TColor);
    procedure SetColor(AValue: TColor);
    { the picture ImageIndex gives of the bar's Images; nil: IconName is drawn }
    function  ListIcon: TSvgIcon;
    /// <summary>바의 Images 에서 그릴 번호 — 제 ImageIndex, 제 그림이 없으면 액션의 것.</summary>
    function  ListIndex: Integer;
    procedure SetButtonStyle(AValue: TToolButtonStyle);
    procedure SetDisplayStyle(AValue: TDisplayStyle);
    procedure SetShowSubItemMarks(AValue: Boolean);

    procedure DoUpdate;
    function  GetBar: TToolBar;
    function  GetCommand: TCommand;
    function  ItemPPI: Integer;
    procedure SetAction(AValue: TBasicAction);
    procedure SetChecked(AValue: Boolean);
    procedure SetCommand(AValue: TCommand);
    /// <summary>DFM 스트리밍용 SubItems 세터. Assign으로 컬렉션을 복사합니다.</summary>
    procedure SetSubItems(const AValue: TToolSubItems);
    /// <summary>하위 항목이 있을 때만 <c>.dfm</c> 에 <c>SubItems</c> 를 쓴다.</summary>
    function IsSubItemsStored: Boolean;
  protected
    function  ActionIconName: string; override;
    function  CalcWidth(AD2D: TD2DCanvas): Integer; override;
    procedure PaintTo(AD2D: TD2DCanvas); override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>
    ///   화면에 보일 체크 상태. 명령이 연결돼 있으면 <b>명령 쪽 값</b>을 돌려줍니다.
    /// </summary>
    function  GetDisplayChecked: Boolean; override;
    /// <summary>
    ///   체크 상태를 바꿉니다. 명령이 연결돼 있으면 <b>명령에</b> 씁니다.
    /// </summary>
    procedure SetDisplayChecked(AValue: Boolean); override;

    /// <summary>
    ///   눌렀을 때 실제로 실행될 것이 있는지 — 명령·클릭 핸들러·드롭다운 하위 항목 중 하나.
    /// </summary>
    /// <returns>실행 수단이 하나라도 있으면 True</returns>
    /// <remarks>
    ///   주의: 클릭 대상이 아닌 종류(구분선·간격·텍스트·호스트)는 <b>항상 True</b> 로 답한다 —
    ///   실행 수단이 없는 게 정상이라, 자동 비활성 대상이 되면 안 된다.
    ///   드롭다운은 하위 항목이 있으면 여는 것 자체가 동작이고, 토글은
    ///   <see cref="OnChanged"/> 도 실행 수단이다.
    /// </remarks>
    function  HasExecutableTarget: Boolean; override;

    /// <summary>
    ///   툴팁을 세팅하고, 컨트롤을 담은 항목이면 <b>그 컨트롤에도 함께</b> 건다.
    /// </summary>
    /// <param name="AValue">툴팁 문자열.</param>
    /// <remarks>
    ///   주의: <b>호스트 항목의 툴팁은 항목에만 달면 뜨지 않는다.</b> 마우스가 자식 컨트롤
    ///   위에 있으므로 VCL 은 힌트를 <b>그 컨트롤에게</b> 묻고, 툴바의
    ///   <c>CMHintShow</c> 는 아예 불리지 않는다 — 색 선택기·글자 크기 콤보처럼
    ///   컨트롤로 만든 항목만 <b>조용히</b> 툴팁이 안 나오는 상태가 된다.
    ///   주의: <c>ShowHint</c> 도 함께 켠다 — 자식 컨트롤의 기본값은 <c>False</c> 라
    ///   힌트만 넣어서는 여전히 뜨지 않는다.
    /// </remarks>
    procedure SetHint(const AValue: string); override;

    /// <summary>드롭다운 하위 아이템을 추가합니다.</summary>
    /// <param name="ACaption">표시 텍스트</param>
    /// <param name="AIconName">SVG 아이콘 이름 (Vcl.Svg 레지스트리 키)</param>
    /// <param name="AColor">아이템 식별 색상 (clNone이면 없음)</param>
    /// <param name="AOnSelect">선택 시 콜백</param>
    /// <returns>만들어진 하위 항목 — <c>Hint</c> 등을 이어서 세울 수 있다.</returns>
    function  AddItem(const ACaption: string; const AIconName: string = '';
      AColor: TColor = clNone; AOnSelect: TProc = nil): TToolSubItem;
    /// <summary>명령(Command) 기반 드롭다운 하위 아이템을 추가합니다. 표시 시 Enabled가 동기화됩니다.</summary>
    procedure AddCmdItem(ACommand: TCommand);
    /// <summary>드롭다운 하위에 구분선을 추가합니다.</summary>
    procedure AddSeparator;
    /// <summary>모든 드롭다운 하위 아이템을 제거합니다.</summary>
    procedure ClearItems;
    /// <summary>드롭다운을 표시합니다.</summary>
    procedure ShowDropdown;
    { where the dropdown's list opens, in screen pixels: under the item (beside it in a vertical bar) }
    function DropdownOrigin: TPoint;
    /// <summary>클릭 X 좌표가 화살표 영역에 속하는지 판정합니다. Split 버튼 판별용.</summary>
    function  IsArrowHit(AX: Integer): Boolean;

    /// <summary>
    ///   클릭 핸들러가 하나라도 붙어 있는지 — <see cref="OnClick"/> / <see cref="OnExecute"/> 중 아무거나.
    /// </summary>
    /// <returns>하나라도 지정돼 있으면 True</returns>
    /// <remarks>
    ///   드롭다운이 <b>split 버튼</b>인지(메인 액션을 갖는지) 판정하는 데 쓴다.
    ///   주의: <c>OnExecute</c> 하나만 보면 다른 클릭 이벤트로 메인 액션을 붙인 항목이
    ///   split 으로 인식되지 않는다.
    /// </remarks>
    function  HasClickHandler: Boolean;

    /// <summary>
    ///   지정된 클릭 핸들러를 <b>모두</b> 실행합니다(액션 → <c>OnClick</c> → <c>OnExecute</c> 순).
    ///   자기 자신을 <c>Sender</c> 로 넘깁니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>명령(CommandName) 검사는 하지 않는다</b> — 호출하는 쪽이 명령 경로와
    ///   섞이지 않도록 판단한 뒤 부른다.
    /// </remarks>
    procedure InvokeClickHandlers;

    /// <summary>소유 툴바</summary>
    property Bar: TToolBar read GetBar;
    /// <summary>연결 커맨드. 설정 시 CommandName이 갱신되며, 읽으면 CommandName으로 해석된 커맨드(없으면 nil)를 반환합니다.</summary>
    property Command: TCommand read GetCommand write SetCommand;
    /// <summary>호스팅 자식 컨트롤(tisControlHost 전용, 내부용). nil이면 일반 D2D 아이템입니다.</summary>
    property Control: TControl read FControl write FControl;
    /// <summary>텍스트 아이템 색상 (clNone이면 테마 기본색)</summary>
    property TextColor: TColor read FTextColor write SetTextColor;

    /// <summary>Checked 상태 변경 콜백 (토글)</summary>
    property OnChanged: TProc<Boolean> read FOnChanged write FOnChanged;
    /// <summary>메인 영역 클릭 시 실행. 드롭다운에 지정 시 split 버튼으로 동작. (런타임 전용 — 스트리밍 불가)</summary>
    property OnExecute: TProc read FOnExecute write FOnExecute;
    /// <summary>드롭다운 항목 선택 시 인덱스 콜백</summary>
    property OnItemSelect: TProc<Integer> read FOnItemSelect write FOnItemSelect;
  published
    /// <summary>
    ///   연결할 표준 <c>TAction</c>. 캡션·힌트·활성·체크를 액션에서 가져오고,
    ///   눌리면 액션을 실행합니다.
    /// </summary>
    /// <remarks>
    ///   <para>주의: <b>VCL 이 이 항목을 갱신해 주지 않는다</b> — 컨트롤이 아니라 컬렉션
    ///   항목이라 <c>TCustomWinForm.UpdateActions</c> 가 닿지 않는다. 그래서 툴바가 유휴
    ///   시점에 <c>Action.Update</c> 를 직접 부른다(<see cref="TToolBar.UpdateActions"/>).</para>
    ///   <para><see cref="Command"/> 와 함께 쓰지 마십시오 — 명령이 우선합니다.</para>
    ///   <para>주의: <c>.dfm</c> 에 실을 수 있도록 published 다 — 액션을 디자이너에서 붙이던
    ///   VCL 툴바를 그대로 옮길 수 있어야 하기 때문이다.</para>
    /// </remarks>
    property Action: TBasicAction read FAction write SetAction;
    /// <summary>버튼 스타일 (bbsNormal/bbsCheck)</summary>
    property ButtonStyle: TToolButtonStyle read FButtonStyle write SetButtonStyle default bbsNormal;
    /// <summary>
    ///   체크 상태(토글·체크버튼). <see cref="GroupIndex"/> 가 0 이 아니면 라디오로 동작해,
    ///   켜는 순간 같은 바의 같은 그룹이 모두 꺼집니다.
    /// </summary>
    property Checked: Boolean read FChecked write SetChecked default False;
    /// <summary>식별 색상. 드롭다운 버튼 배경에 옅게 표시됩니다.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>표시 스타일 (아이콘/텍스트/아이콘+텍스트)</summary>
    property DisplayStyle: TDisplayStyle read FDisplayStyle write SetDisplayStyle default dsIconOnly;
    /// <summary>실행하기 전에 치던 칸을 값으로 확정하는지. 값이 될 수 없으면 실행하지 않는다.</summary>
    /// <remarks>치던 글을 다루거나(굵게) 버리는(취소) 항목에서 끈다. 명령과 액션은 제 <c>FinishesEdit</c> 도 본다.</remarks>
    property FinishesEdit: Boolean read FFinishesEdit write FFinishesEdit default True;
    /// <summary>
    ///   라디오 그룹 번호(0 = 배타 아님). 같은 바 안에서 같은 번호끼리 하나만 켜집니다.
    /// </summary>
    /// <remarks>
    ///   켜진 항목이 생기면 같은 그룹의 나머지를 끈다.
    ///   <para><see cref="TBarItem.CommandName"/> 으로 명령에 묶인 아이템은 <b>명령 쪽</b>
    ///   <c>GroupIndex</c> 가 적용된다 — 같은 명령을 여러 바에 걸어도 배타가 유지되려면
    ///   그룹이 명령에 있어야 하기 때문이다.</para>
    /// </remarks>
    property GroupIndex: Integer read FGroupIndex write FGroupIndex default 0;
    /// <summary>아이템 종류</summary>
    property ItemType: TToolItemType read FItemType write FItemType default tisButton;
    /// <summary>드롭다운 하위 아이템 컬렉션 (데이터). DFM 스트리밍·중첩 컬렉션 에디터 지원.</summary>
    property SubItems: TToolSubItems read FSubItems write SetSubItems stored IsSubItemsStored;
    /// <summary>
    ///   드롭다운에 <b>지금 값</b>을 체크 표시로 낼지. 하나만 켜지는 값 목록(라디오)에 켠다.
    /// </summary>
    /// <remarks>
    ///   주의: 켜 두면 왼쪽 자리를 늘 차지한다 — 체크된 항목이 있을 때만 자리를 내면 목록을
    ///   열 때마다 글자가 좌우로 움직인다. 값을 <c>TToolSubItem.Checked</c> 로 넣는다.
    ///   주의: 여러 개를 켜고 끄는 목록에는 쓰지 않는다 — 그쪽은 상자(<c>ShowCheckBoxes</c>)다.
    /// </remarks>
    property ShowSubItemMarks: Boolean read FShowSubItemMarks write SetShowSubItemMarks
      default False;

    /// <summary>
    ///   클릭 시 실행되는 <b>디자이너용 이벤트</b>. <c>Sender</c> 로 눌린 아이템 자신이 넘어옵니다.
    /// </summary>
    /// <remarks>
    ///   컬렉션 에디터에서 아이템을 고른 뒤 오브젝트 인스펙터로 붙일 수 있는 유일한 클릭
    ///   이벤트다 — 익명 메서드인 <see cref="OnExecute"/> 는 DFM 에 스트리밍되지 않기 때문이다.
    ///   코드로 람다를 걸 때는 <c>MapEvent</c> 를 쓰되 주인은 툴바로 준다(항목은 컴포넌트가 아니다).
    ///   <para>주의: <see cref="TBarItem.CommandName"/> 이 지정된 아이템에서는 <b>돌지 않는다</b> —
    ///   그 경우 명령이 실행의 주인이다(중복 실행 방지). 명령 쪽에서 호출자를 알아야 하면
    ///   <c>TCommand.Invoker</c> 나 <c>OnExecuteSender</c> 를 쓴다.</para>
    /// </remarks>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    /// <summary>
    ///   항목의 상태(<c>Enabled</c>·<c>Checked</c>·<c>Caption</c> 등)를 지금 값에 맞출
    ///   기회를 줍니다. <b>유휴 시점</b>에 불립니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>메뉴에는 진작 있었는데 툴바에만 없었다.</b> 그래서 <c>Action</c> 을 쓰지
    ///   않는 툴바 항목의 상태를 코드로 맞추려면 <c>TCommand</c> 로 묶거나
    ///   <c>Application.OnIdle</c> 을 직접 거는 수밖에 없었다(전역 지침에 그 우회책이
    ///   적혀 있다). 이제 메뉴와 대칭이다.
    ///   <para>주의: <b>부르는 시점이 메뉴와 다르다.</b> 메뉴는 팝업이 <b>열리기 직전 한 번</b>
    ///   이지만, 툴바는 늘 보이므로 그런 시점이 없어 <b>유휴</b>에 붙였다 —
    ///   <c>Action.Update</c> 와 <b>같은 시점</b>이라 두 경로의 갱신이 어긋나지 않는다.</para>
    ///   <para>주의: 그래서 <b>여기서 무거운 일을 하면 안 된다</b>(DB 조회·파일 접근 금지).
    ///   이미 들고 있는 값으로 판단만 한다.</para>
    ///   <para>주의: <c>Action</c> 이 걸린 항목에서는 <b>불리지 않는다</b> — 그쪽은 액션이
    ///   상태의 원천이고, 둘 다 쓰면 어느 쪽이 이겼는지 화면만 보고 알 수 없다.</para>
    /// </remarks>
    property OnUpdate: TNotifyEvent read FOnUpdate write FOnUpdate;

    /// <summary>
    ///   폼 파일 작성기가 이름으로 묻는 <b>저장 제외</b> 표시 — 툴바가 자식 컨트롤을 맡아 만든 호스트 항목이면 True.
    ///   그 컨트롤은 폼 파일에 컨트롤로 들어 있으므로 항목까지 쓰면 읽을 때 둘로 불어난다.
    /// </summary>
    function IsTransientItem: Boolean;
    /// <summary>툴바가 스스로 채운 항목으로 표시한다 — 폼 파일에 저장되지 않는다.</summary>
    procedure MarkBuiltIn;

    /// <summary>다른 항목의 값을 그대로 받습니다 — 하위 항목까지 재귀 복사합니다.</summary>
    /// <remarks>
    ///   주의: <c>published</c> 는 <see cref="CopyPublished"/> 가 옮기고, <c>public</c> 에만
    ///   있는 익명 핸들러(<c>OnExecute</c>·<c>OnItemSelect</c>·<c>OnChanged</c>)는 여기서 따로 옮긴다.
    /// </remarks>
    procedure Assign(ASource: TPersistent); override;
  end;

  // 기존 5개 서브클래스 — DataChat 등 외부 코드 호환을 위한 별칭(모두 TToolItem)
  // 주의: 구 별칭 TDropDownButton 은 Vcl.Buttons/Vcl.DropDownButton 의 동명 타입과
  // 충돌(Delphi 식별자는 대소문자 무시)해 TBarDropdownItem 으로 개명했다.
  TBarDropdownItem = TToolItem;
  TToolToggleButton = TToolItem;
  TToolSeparator = TToolItem;
  TToolText = TToolItem;

  /// <summary>
  ///   툴바 아이템 컬렉션 (ItemClass = TToolItem)
  /// </summary>
  TToolItems = class(TBarItems)
  private
    function GetItem(AIndex: Integer): TToolItem;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>
    ///   <c>Name</c> 으로 아이템을 찾습니다. 조상의 <c>Find</c> 와 같은 동작이지만
    ///   <see cref="TToolItem"/> 로 돌려주어 호출측이 형변환하지 않아도 됩니다.
    /// </summary>
    /// <param name="AName">찾을 아이템의 <c>Name</c> 값. 대소문자를 가리지 않습니다.</param>
    /// <returns>일치하는 아이템. 없으면 <c>nil</c>.</returns>
    /// <remarks>
    ///   주의: 툴바 아이템은 <b>컴포넌트가 아니라 컬렉션 항목</b>이라 폼의 필드로 잡히지 않습니다.
    ///   VCL <c>TToolButton</c> 을 쓰던 코드를 옮길 때는 폼에 같은 이름의 필드를 두고
    ///   <c>.dfm</c> 을 읽은 뒤 이것으로 한 번 묶어 두십시오.
    /// </remarks>
    function FindItem(const AName: string): TToolItem;

    /// <summary>인덱스로 툴바 아이템에 접근합니다. 베이스의 TBarItem을 TToolItem으로 노출합니다.</summary>
    property Items[AIndex: Integer]: TToolItem read GetItem; default;
  end;

  /// <summary>
  ///   툴바 방향 (기존 외부 코드 호환용 — 베이스 TBarOrientation으로 매핑)
  /// </summary>
  TToolBarOrientation = (
    tboHorizontal,
    tboVertical
  );

  /// <summary>
  ///   Vcl.Bar 툴바. TCustomBar 위에 구축되며 버튼/드롭다운/토글/구분선/텍스트를 지원합니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TToolBar = class(TCustomBar, IAccessibleControl)
  private
    FIdleHooked: Boolean;
    FPendingControlFree: TList<TControl>;   // 해제를 미뤄 둔 호스트 컨트롤(먼저 해제되면 Notification 이 뺀다)
    FAliveToken: IAliveToken;  // 지연 Free 클로저 생존 확인용. Destroy 시 Alive 를 False 로 내린다(참조 계수로 해제)
    FBottomLine: Boolean;
    FIconSize: Integer;
    FInDestroy: Boolean;       // True = TToolBar.Destroy 진행 중(FreeAndNil(FItems) 경로) — ItemRemoved 가 동기 Free 로 분기
    FIndent: Integer;
    FItemPadding: Integer;
    FTopLine: Boolean;
    FUpdatingFormat: Boolean;
    FAutoOverflow: Boolean;
    FFocusIndex: Integer;   // 키보드 포커스 항목(-1 = 없음)
    FOverflowItem: TToolItem;   // 넘친 아이템을 담는 ⋯ 드롭다운(바가 소유·관리)
    FArrangeChildren: Boolean;   // 자식 컨트롤을 호스트 항목으로 맡아 한 줄로 늘어놓는가(디자인 중·폼 파일에서 읽은 툴바)
    FInHostLayout: Boolean;      // 호스트 자식을 놓는 중 — 그 SetBounds 가 되돌아와 배치를 또 무효화하지 않게
    FHostSlots: string;          // 읽은 파일의 "컨트롤이름=항목번호" 목록 — 첫 배치에서 순서를 되살리고 비운다
    FInOverflowUpdate: Boolean;   // UpdateOverflow 재진입 방지   // True인 동안 Set메서드가 서식을 반영 중 — 자식 이벤트 재발화를 억제(재진입 방지)

    FOnColorChange: TFontColorEvent;
    FOnFeatureToggle: TFontFeatureEvent;
    FOnFontNameChange: TFontNameEvent;
    FOnFontSizeChange: TFontSizeEvent;

    procedure IdleUpdate(ASender: TObject; var ADone: Boolean);
    procedure HookIdle;
    procedure UnhookIdle;
    function  GetOrientation: TToolBarOrientation;
    procedure SetAutoOverflow(AValue: Boolean);
    /// <summary>넘치는 아이템을 접고 ⋯ 드롭다운을 채운다(배치 직전에 호출).</summary>
    procedure UpdateOverflow(AD2D: TD2DCanvas);
    /// <summary>모든 접힘을 풀고 ⋯ 드롭다운을 감춘다.</summary>
    procedure ClearOverflow;
    /// <summary>접힌 아이템 하나를 ⋯ 메뉴 항목으로 옮겨 담는다.</summary>
    procedure AddOverflowEntry(AItem: TToolItem);
    /// <summary>메뉴에 보일 이름 — 캡션이 없으면 힌트의 첫 줄을 쓴다.</summary>
    function  OverflowLabel(AItem: TToolItem): string;
    function  GetToolItem(AIndex: Integer): TToolItem;
    function  GetToolItems: TToolItems;
    /// <summary>TopLine·BottomLine 을 BorderEdges 집합에 반영한다(선을 긋는 곳은 한 군데).</summary>
    procedure ApplyEdgeLines;
    procedure SetBottomLine(AValue: Boolean);
    procedure SetIconSize(AValue: Integer);
    procedure SetItemPadding(AValue: Integer);
    procedure SetTopLine(AValue: Boolean);
    procedure SetIndent(AValue: Integer);
    /// <summary>DFM 스트리밍용 Items 세터. Assign으로 컬렉션을 복사합니다.</summary>
    procedure SetItems(const AValue: TToolItems);
    procedure SetOrientation(AValue: TToolBarOrientation);
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    procedure CMSCUIAExpand(var AMsg: TMessage); message CM_SCUIA_EXPAND;
    procedure CMShowingChanged(var AMsg: TMessage); message CM_SHOWINGCHANGED;

    procedure DoColorChange(AKind: TColorKind; AColor: TColor);
    procedure DoFeatureToggle(AFeature: TFontFeature; AOn: Boolean);
    procedure DoFontNameChange(const AName: string);
    procedure DoFontSizeChange(ASize: Double);
    /// <summary>FControl 이 지정 클래스인 첫 호스트 아이템을 반환합니다(없으면 nil).</summary>
    function  FindHostItem(AControlClass: TClass): TToolItem;
    /// <summary>자식 색버튼의 색 변경을 종류(전경/배경)와 함께 OnColorChange 로 전달합니다.</summary>
    procedure HandleChildColor(Sender: TObject);
    /// <summary>자식 스타일 그룹의 속성 토글을 OnFeatureToggle 로 전달합니다.</summary>
    procedure HandleChildFeature(Sender: TObject; AFeature: TFontFeature; AOn: Boolean);
    /// <summary>자식 폰트명 콤보의 확정 변경을 OnFontNameChange 로 전달합니다.</summary>
    procedure HandleChildFontName(Sender: TObject; const AName: string);
    /// <summary>자식 크기 콤보의 확정 변경을 OnFontSizeChange 로 전달합니다.</summary>
    procedure HandleChildFontSize(Sender: TObject; ASize: Double);
    function  IsItemsStored: Boolean;
    function  GetArrangeChildren: Boolean;
    function  GetHostSlots: string;
    function  IsHostSlotsStored: Boolean;
    procedure SetHostSlots(const AValue: string);
    procedure SetArrangeChildren(AValue: Boolean);
    { 자식 컨트롤을 호스트 항목으로 맡고(없어진 자식의 항목은 거두고), 끌어 옮긴 자식은 항목 순서에 반영한다 }
    procedure AdoptChildren;
    function  HostSlotOf(const AName: string): Integer;
  protected
    function  CreateItems: TBarItems; override;
    procedure LayoutChildren; override;
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    procedure ChildBoundsChanged(AChild: TControl); override;
    procedure Loaded; override;
    procedure DispatchClick(const AItem: TBarItem); override;
    /// <summary>
    ///   키보드로 항목 사이를 옮기고 실행합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>TabStop</c> 과 <c>KeyDown</c> 이 없으면 접근성 트리(UIA)에 항목이 나와도
    ///   <b>조작할 방법이 없다</b> — 스크린 리더 사용자에게는 읽히기만 하고 눌리지 않는
    ///   버튼 줄이 된다. 메뉴바와 같은 방식으로 둘 다 갖춘다.
    ///   <para>규칙은 윈도우 툴바·WAI-ARIA 와 같다 — 툴바 전체가 <b>탭 스톱 하나</b>이고,
    ///   그 안에서는 화살표로 옮긴다(Tab 은 툴바를 <b>빠져나간다</b>).</para>
    ///   <para>실행은 <see cref="UIAElementInvoke"/> 를 그대로 쓴다 — 드롭다운·split 을
    ///   커서 위치에 기대지 않고 <b>결정적으로</b> 처리하는 경로가 이미 거기 있다.</para>
    /// </remarks>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    { a click on it leaves the focus where it was (Windows' tool bars): Tab still brings it here }
    function FocusOnClick: Boolean; override;
    function GivesCommands: Boolean; override;
    /// <summary>
    ///   자식 컨트롤(<c>TToolButton</c>·입력 칸·콤보 …)을 호스트 항목으로 맡아 한 줄로 늘어놓고 넘치면 접는가
    ///   (Delphi 의 <c>TToolBar</c>). 디자인 중과 폼 파일에서 자식이 읽힌 툴바는 자동으로 켜진다.
    /// </summary>
    property ArrangeChildren: Boolean read GetArrangeChildren write SetArrangeChildren;
  published
    /// <summary>
    ///   자식 컨트롤이 항목 줄에서 앉는 자리(<c>이름=번호,…</c>) — 폼 파일에 순서를 남긴다. 컨트롤의 <c>Left</c> 만으로는
    ///   파일에 있는 일반 항목(<c>Items</c>)과의 앞뒤를 정할 수 없다(항목 폭은 디자인과 실행이 다르다).
    ///   직접 고치지 않는다.
    /// </summary>
    property HostSlots: string read GetHostSlots write SetHostSlots stored IsHostSlotsStored;
  public
  protected
    /// <summary>포커스를 받으면 첫 항목에 키보드 포커스를 놓습니다.</summary>
    procedure DoEnter; override;
    /// <summary>포커스를 잃으면 키보드 포커스 표시를 지웁니다.</summary>
    procedure DoExit; override;
    /// <summary>화살표 키를 받으려면 대화상자 키 처리에서 가져와야 합니다.</summary>
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    /// <summary>
    ///   키보드 포커스를 <c>ADelta</c> 방향으로 옮깁니다. 구분선·스페이서·감춘 항목·
    ///   접힌 항목은 건너뜁니다.
    /// </summary>
    /// <param name="ADelta">+1 이면 다음, -1 이면 이전. 0 이면 현재 자리를 다시 잡습니다.</param>
    procedure MoveKeyFocus(ADelta: Integer);
    /// <summary>
    ///   키보드로 고를 수 있는 항목인지. <see cref="UIAElements"/> 와 <b>같은 판정</b>이다.
    /// </summary>
    /// <remarks>
    ///   주의: 접근성 트리에 있는데 키보드로 못 가거나 그 반대이면, 두 경로가 서로 다른
    ///   툴바를 말하게 된다.
    /// </remarks>
    /// <param name="AIndex">항목 인덱스.</param>
    /// <returns>고를 수 있으면 True.</returns>
    function  KeyFocusable(AIndex: Integer): Boolean;
    /// <summary>
    ///   얹어 둔 컨트롤이 먼저 해제되면 그 자리의 참조를 끊습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="AddControlHost"/> 로 얹은 컨트롤의 <b>수명은 호출측</b>에 있어
    ///   툴바보다 먼저 죽을 수 있습니다. 끊어 두지 않으면 다음 배치·그리기가
    ///   해제된 객체를 만져 <c>EInvalidPointer</c> 가 납니다(프로브가 실제로 잡았다).
    /// </remarks>
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>레이아웃 계산 후 호스팅 자식 컨트롤을 각 아이템 사각형에 배치합니다.</summary>
    procedure DoItemLayout(AD2D: TD2DCanvas); override;
    /// <summary>첫 아이템 앞 여백(Indent, 96DPI 논리 px)을 leading 여백으로 반환합니다.</summary>
    function  GetContentIndent: Integer; override;
    /// <summary>아이템이 제거되면 호스팅 자식 컨트롤도 함께 해제해 수명을 동기화합니다.</summary>
    procedure ItemRemoved(AItem: TBarItem); override;
    /// <summary>Width=0 스페이서를 스프링(잔여 공간 흡수)으로 판정합니다.</summary>
    function  ItemAutoWidth(const AItem: TBarItem): Boolean; override;

    // IAccessibleControl — UIA(툴바: urToolBar + 툴 항목 urButton Invoke) 노출.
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
    /// <summary>액션이 걸린 항목의 상태를 갱신합니다(유휴 시점에 자동 호출됩니다).</summary>
    /// <remarks>
    ///   주의: VCL 은 이 항목들을 갱신해 주지 않는다 — 컨트롤이 아니라 컬렉션 항목이라
    ///   <c>TCustomWinForm.UpdateActions</c> 가 닿지 않는다. 그래서 툴바가 직접 돈다.
    /// </remarks>
    procedure UpdateActions;

    /// <summary>
    ///   <c>Name</c> 으로 툴바 아이템을 찾습니다(<c>Items.FindItem</c> 과 같습니다).
    /// </summary>
    /// <param name="AName">찾을 아이템의 <c>Name</c> 값. 대소문자를 가리지 않습니다.</param>
    /// <returns>일치하는 아이템. 없으면 <c>nil</c>.</returns>
    /// <remarks>
    ///   주의: 툴바 아이템은 컴포넌트가 아니라 컬렉션 항목이라 폼의 필드로 잡히지 않습니다 —
    ///   VCL <c>TToolButton</c> 을 쓰던 코드를 옮길 때 이것으로 한 번 묶어 두십시오.
    /// </remarks>
    function  FindByName(const AName: string): TToolItem;

    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   아이콘 + 핸들러 버튼을 추가합니다.
    /// </summary>
    function AddButton(const AIconName: string; AOnExecute: TProc): TToolItem; overload;
    /// <summary>
    ///   Command 연동 SVG 아이콘 버튼을 추가합니다. Enabled 상태가 자동 반영됩니다.
    /// </summary>
    function AddButton(ACommand: TCommand): TToolItem; overload;
    /// <summary>
    ///   <b>명령 이름만</b>으로 단추를 추가합니다. 캡션·아이콘·활성·표시·클릭이 모두
    ///   그 명령을 따라옵니다.
    /// </summary>
    /// <param name="ACommandName">등록된 명령 이름. 해석은 폼 스코프 우선 → 전역 폴백.</param>
    /// <returns>추가된 아이템.</returns>
    /// <remarks>
    ///   주의: 기존 <c>AddButton(ACommand)</c> 는 <b>명령 객체</b>를 요구해 호출부가 매니저를
    ///   먼저 뒤져야 했다. 이름만 아는 쪽(디자이너·설정 파일·스크립트)이 훨씬 흔하다.
    /// </remarks>
    function AddCommandItem(const ACommandName: string): TToolItem;
    /// <summary>드롭다운 목록을 가진 항목을 툴바에 추가합니다.</summary>
    /// <param name="ACaption">항목에 표시할 텍스트.</param>
    /// <returns>추가된 항목. 반환값의 <c>SubItems</c> 에 하위 항목을 채우십시오.</returns>
    function AddDropdown(const ACaption: string): TBarDropdownItem;
    /// <summary>
    ///   Split 버튼 헬퍼 — 아이콘 + 메인 액션 + 드롭다운 메뉴.
    ///   메인 영역 클릭 → AOnExecute, 화살표 클릭 → 드롭다운 메뉴.
    ///   AOnExecute 가 nil 이면 전체가 드롭다운.
    /// </summary>
    function AddSplitButton(const AIconName: string; AOnExecute: TProc): TBarDropdownItem;
    /// <summary>
    ///   구분선을 추가합니다.
    /// </summary>
    function AddSeparator: TToolSeparator;
    /// <summary>
    ///   스페이서(빈 간격)를 추가합니다. AWidth &gt; 0 이면 고정 간격(96DPI 논리 px),
    ///   AWidth = 0(기본)이면 스프링 — 잔여 공간을 흡수해 이후 아이템을 반대쪽으로 밀어냅니다.
    ///   Align 을 taRightJustify 로 두면 우측/하단 그룹으로 배치됩니다.
    /// </summary>
    function AddSpacer(AWidth: Integer = 0): TToolItem;
    /// <summary>
    ///   텍스트를 추가합니다.
    /// </summary>
    function AddText(const ACaption: string): TToolText;
    /// <summary>
    ///   토글 버튼을 추가합니다.
    /// </summary>
    /// <param name="ACaption">
    ///   버튼 캡션
    /// </param>
    /// <param name="AOnChanged">
    ///   토글 상태 변경 콜백
    /// </param>
    function AddToggle(const ACaption: string; AOnChanged: TProc<Boolean> = nil): TToolToggleButton;

    /// <summary>
    ///   <b>임의의 컨트롤</b>을 툴바 한 자리에 얹습니다(줌 콤보·페이지 번호 입력처럼
    ///   기성 항목으로 표현되지 않는 것). 컨트롤은 스스로 그리고, 툴바는 자리만 잡아 줍니다.
    /// </summary>
    /// <param name="AControl">얹을 컨트롤. 이 툴바가 <c>Parent</c> 가 됩니다.</param>
    /// <param name="AWidth">
    ///   자리 폭(96DPI 기준 논리값). <c>0</c>(기본)이면 컨트롤의 현재 <c>Width</c> 를 그대로 씁니다.
    /// </param>
    /// <returns>만들어진 호스트 아이템.</returns>
    /// <remarks>
    ///   <para>주의: <c>Parent</c> 를 여기서 <b>가장 먼저</b> 설정합니다 — 호출측이 미리
    ///   <c>SetFocus</c>·<c>Handle</c> 을 건드렸다면 "Control has no parent window" 가 납니다.
    ///   컨트롤을 만든 직후 바로 넘기십시오.</para>
    ///   <para>주의: 수명은 <c>Owner</c> 가 쥡니다 — 이 메서드는 <c>Parent</c> 만 바꿉니다.
    ///   아이템을 지워도 컨트롤은 사라지지 않으므로 호출측이 해제하십시오.</para>
    ///   <para>주의: 글꼴 콤보·색 버튼처럼 <b>정해진 것</b>은 전용 진입점
    ///   (<see cref="AddFontNameCombo"/> 등)을 쓰십시오 — 툴바가 값 변경까지 엮어 줍니다.
    ///   이것은 그런 배선 없이 자리만 내어 줍니다.</para>
    /// </remarks>
    function AddControlHost(AControl: TControl; AWidth: Integer = 0): TToolItem;

    /// <summary>
    ///   글꼴 이름 콤보를 추가합니다. 설치된 글꼴 목록(Screen.Fonts)으로 채워집니다.
    /// </summary>
    function AddFontNameCombo: TToolItem;
    /// <summary>
    ///   글꼴 크기 콤보를 추가합니다.
    /// </summary>
    function AddFontSizeCombo: TToolItem;
    /// <summary>
    ///   색상 선택기(전경/배경)를 추가합니다.
    /// </summary>
    /// <param name="AKind">전경색(ckForeground) 또는 배경색(ckBackground)</param>
    function AddColorPicker(AKind: TColorKind): TToolItem;
    /// <summary>
    ///   폰트 스타일 기능(굵게/기울임/밑줄 등) 토글 버튼들을 일괄 추가합니다.
    /// </summary>
    /// <param name="AFeatures">추가할 기능 집합</param>
    procedure AddFontFeatures(AFeatures: TFontFeatures);
    /// <summary>
    ///   모든 아이템을 제거합니다.
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   레이아웃을 즉시 계산합니다. Bounds 값을 읽기 전에 호출하세요.
    /// </summary>
    procedure UpdateLayout;
    /// <summary>
    ///   가시 아이템 전체를 한 줄에 담는 데 필요한 폭(현재 DPI 로 스케일된 디바이스 px)을 반환합니다.
    ///   각 아이템의 선호 폭(콤보/색픽커 등 호스팅 자식 컨트롤 폭 포함)과 아이템 간 간격(ItemSpacing),
    ///   좌우 패딩(PaddingLeft/PaddingRight) + 첫 아이템 앞 Indent 를 합산하며, 폭이 0인 스프링
    ///   스페이서는 잔여 공간 흡수용이라 선호 폭 0 으로 제외합니다.
    ///   레이아웃 배치를 수행하지 않고 측정만 하므로(BeginDraw 불필요) 부작용이 없습니다.
    ///   멀티밴드 컨테이너(TBarContainer)가 각 밴드(툴바)의 선호 폭으로 행 배치·랩 경계를 계산할 때 사용합니다.
    /// </summary>
    /// <returns>가시 아이템을 한 줄에 담는 데 필요한 폭(디바이스 px). 가시 아이템이 없으면 패딩만 반환합니다.</returns>
    function ContentWidth: Integer;

    /// <summary>
    ///   지정한 부분(part)·상태로 해석된 스타일을 반환합니다. <c>TBarItem</c>(TCollectionItem —
    ///   컨트롤이 아니라 protected <c>ResolvedPartStyle</c> 을 직접 부를 수 없다)이 자신을
    ///   그리는 아이템 렌더러(<c>BarSegmentColors</c> 등)의 결과를 캐스케이드로 덮어쓸 수 있게
    ///   여는 공개 창구입니다.
    /// </summary>
    /// <param name="APart">부분 이름(예: 'item'·'separator'). CSS `::part` 표기의 part 이름.</param>
    /// <param name="AState">조회할 상태(Normal/Hover/Pressed/Checked/Disabled).</param>
    /// <returns>캐스케이드 병합된 스타일. 매칭 규칙이 없으면 미설정 센티넬로 채워집니다.</returns>
    function PartStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;

    /// <summary>
    ///   지정한 종류(전경/배경)의 색상 선택기 버튼 색상을 설정합니다.
    ///   소비자(에디터)가 커서 위치 서식을 툴바 UI에 반영할 때 사용하며, 이벤트를 발생시키지 않습니다.
    /// </summary>
    /// <param name="AKind">전경색(ckForeground) 또는 배경색(ckBackground)</param>
    /// <param name="AColor">설정할 색상</param>
    procedure SetColor(AKind: TColorKind; AColor: TColor);
    /// <summary>
    ///   AddFontFeatures로 생성된 폰트 스타일 그룹의 켜짐 상태를 AFeatures 기준으로 일괄 설정합니다.
    ///   이벤트를 발생시키지 않습니다.
    /// </summary>
    /// <param name="AFeatures">켜짐 상태로 표시할 폰트 기능 집합</param>
    procedure SetFeatures(AFeatures: TFontFeatures);
    /// <summary>
    ///   글꼴 이름 콤보의 선택 글꼴을 설정합니다. 이벤트를 발생시키지 않습니다.
    /// </summary>
    /// <param name="AName">설정할 글꼴 이름</param>
    procedure SetFontName(const AName: string);
    /// <summary>
    ///   글꼴 크기 콤보의 선택 크기를 설정합니다. 이벤트를 발생시키지 않습니다.
    /// </summary>
    /// <param name="ASize">설정할 글꼴 크기</param>
    procedure SetFontSize(ASize: Double);

    /// <summary>
    ///   인덱스로 툴바 아이템에 접근합니다.
    /// </summary>
    property ToolItems[AIndex: Integer]: TToolItem read GetToolItem;


    /// <summary>
    ///   자리가 모자라면 넘치는 아이템을 접어 <b>오른쪽 끝 ⋯ 단추</b>에 모읍니다. 기본 True.
    /// </summary>
    /// <remarks>
    ///   <para>일반적인 툴바의 동작이다. 끄면 넘치는 아이템이 <b>그대로 잘려</b> 그려진다.
    ///   창을 넓히면 접혔던 아이템이 다시 제자리로 돌아온다.</para>
    ///
    ///   <para>주의: 접기는 <c>Visible</c> 이 아니라 <c>TBarItem.Overflowed</c> 로 표시한다 —
    ///   Visible 을 건드리면 사용자가 감춰 둔 아이템까지 되살아난다.</para>
    ///
    ///   <para>구분자만 남는 자리는 만들지 않는다 — 접힌 구간의 맨 앞·뒤 구분자는 메뉴에
    ///   넣지 않는다.</para>
    /// </remarks>
  published
    { 주의: 아래 여섯은 <b>보이는 모양</b>을 정한다 — 디자이너에서 잡고 .dfm 에 실을 수
      있어야 한다. VCL 툴바의 Indent·BorderWidth 를 옮겨 오는 자리이기도 하다. }
    /// <summary>
    ///   폭이 모자라 다 못 그리는 항목을 <b>오버플로 단추(»)</b> 아래로 모을지 여부(기본 True).
    /// </summary>
    /// <remarks>
    ///   끄면 넘치는 항목이 <b>그냥 잘려</b> 보이지 않게 됩니다 — 창을 좁히면 손이 닿지 않는
    ///   기능이 생기므로, 항목 수가 고정이고 폭이 늘 충분한 자리에서만 끄십시오.
    /// </remarks>
    property AutoOverflow: Boolean read FAutoOverflow write SetAutoOverflow default True;

    { 주의: 조상(TCustomBar)이 만든 것을 디자이너에 내놓기만 한다 — 뜻과 기본값(False)은
      거기 주석에 있다. 인자 없는 재선언은 <b>상속받은</b> 프로퍼티에만 되는데,
      이것이 정확히 그 경우다. }
    property ShowFocusRect;
    /// <summary>아래쪽 끝에 가로 구분선 하나(기본 꺼짐).</summary>
    /// <remarks>
    ///   색·굵기는 <see cref="TBorderedControl.Border"/> 를 따르고, 색이 <c>clNone</c>
    ///   (기본)이면 테마의 <c>border</c> 토큰이다.
    ///   값은 <see cref="TBorderedControl.BorderEdges"/> 의 <c>beBottom</c> 으로 흘려보낸다.
    ///   주의: 그래서 <c>BorderEdges</c> 를 <b>직접</b> 만지면 이 값과 어긋날 수 있다 — 둘 중
    ///   하나만 쓴다.
    /// </remarks>
    property BottomLine: Boolean read FBottomLine write SetBottomLine default False;
    /// <summary>
    ///   아이콘 크기 (16 또는 24). 툴바 높이/너비가 자동 조정됩니다.
    /// </summary>
    property IconSize: Integer read FIconSize write SetIconSize default 16;
    /// <summary>
    ///   첫 아이템 앞에 띄울 leading 여백(96DPI 논리 px, DPI 스케일됨). 기본 0.
    ///   PaddingLeft 와 별개로 툴바 시작 지점을 안쪽으로 밀어낸다.
    /// </summary>
    property Indent: Integer read FIndent write SetIndent default 0;
    /// <summary>
    ///   아이템 수평 패딩 (기본 8). 줄이면 버튼 폭이 좁아집니다.
    /// </summary>
    property ItemPadding: Integer read FItemPadding write SetItemPadding default CBarItemPaddingH;
    /// <summary>
    ///   툴바 방향 (기본 가로). 베이스 TBarOrientation으로 매핑됩니다.
    /// </summary>
    property Orientation: TToolBarOrientation read GetOrientation write SetOrientation default tboHorizontal;
    /// <summary>
    ///   항목 아이콘을 줄 이미지 리스트. 항목의 <c>ImageIndex</c> 로 찾고, 없거나 -1 이면 <c>IconName</c>(SVG)으로 물러난다.
    ///   자기 <c>Images</c> 가 없는 <c>TToolButton</c> 도 이 목록에서 그린다.
    /// </summary>
    property Images;
    /// <summary>위쪽 끝에 가로 구분선 하나(기본 꺼짐).</summary>
    /// <remarks><see cref="BottomLine"/> 과 같은 규칙이다 — 그쪽 설명 참고.</remarks>
    property TopLine: Boolean read FTopLine write SetTopLine default False;

    property Align;
    property Anchors;
    property Font;
    property ShowHint;
    property Visible;
    property Color;
    /// <summary>
    ///   툴바 아이템 컬렉션. 디자인타임 DFM 스트리밍·컬렉션 에디터를 지원합니다.
    ///   베이스의 TBarItems를 TToolItems로 노출하여 Items[I]가 TToolItem을 반환합니다.
    /// </summary>
    property Items: TToolItems read GetToolItems write SetItems stored IsItemsStored;
    // 베이스 TCustomBar 의 여백·간격 프로퍼티를 디자인타임에 노출.
    property ItemSpacing;
    property Padding;

    /// <summary>색상 선택기 버튼에서 색을 선택했을 때 발생</summary>
    property OnColorChange: TFontColorEvent read FOnColorChange write FOnColorChange;
    /// <summary>폰트 속성 토글(AddFontFeatures) 클릭 시 발생</summary>
    property OnFeatureToggle: TFontFeatureEvent read FOnFeatureToggle write FOnFeatureToggle;
    /// <summary>글꼴 이름 콤보 값이 확정(편집 또는 드롭다운 선택)되었을 때 발생</summary>
    property OnFontNameChange: TFontNameEvent read FOnFontNameChange write FOnFontNameChange;
    /// <summary>글꼴 크기 콤보 값이 확정되었을 때 발생</summary>
    property OnFontSizeChange: TFontSizeEvent read FOnFontSizeChange write FOnFontSizeChange;
    { 주의: 가리키는 버튼의 <c>Hint</c> 를 상태 표시줄에 한 줄로 내라고 있는 것(베이스에서 옴).
      아이콘만 있는 버튼은 이것이 <b>유일한 설명</b>이므로 Hint 를 반드시 채운다. }
    property OnLongHint;

    { 주의: <b>툴바 위 우클릭을 셸이 받을 수 있게 공개한다</b>. 「어느 툴바를
      보일지」를 툴바 자리에서 바로 고르는 것이 관례다(Office · Visual Studio · 탐색기) —
      그것 없이는 <b>보기 ▸ 툴바 ▸ 항목</b> 3단계를 매번 지나야 한다.
      주의: <c>TControl</c> 이 <c>WM_CONTEXTMENU</c> 에서 이미 발생시키는 이벤트다 — 여기서는
      <b>공개만</b> 한다(동작을 새로 만들지 않는다).
      주의: <c>PopupMenu</c> 도 함께 연다 — VCL <c>TPopupMenu</c> 를 붙이는 앱을 막을 이유가 없다. }
    property OnContextPopup;
    property PopupMenu;
  end;

  TMenuItem = class;

  /// <summary>
  ///   메뉴 아이템의 상태를 갱신하는 람다 — <c>MapEvent</c> 로 감싸 <c>TMenuItem.OnUpdate</c> 에 건다.
  /// </summary>
  /// <remarks>
  ///   보낸 이를 항목 타입으로 받는다 — <c>OnUpdate</c>(<c>TNotifyEvent</c>)는 항목 자신을 <c>Sender</c> 로 넘긴다.
  /// </remarks>
  TMenuUpdateEvent = reference to procedure(AItem: TMenuItem);

  TMenuItems = class;

  /// <summary>델파이의 <c>AutoHotkeys</c> 값 — 캡션의 <c>&amp;</c> 단축 글자를 메뉴가 스스로 매길지.</summary>
  /// <remarks>
  ///   주의: 이 메뉴는 <b>단축 글자를 스스로 매기지 않는다</b>(늘 <c>maManual</c> 처럼 동작). 값은 옮겨 온 코드의
  ///   <c>AutoHotkeys := maManual</c> 이 그대로 되도록 받아서 간직할 뿐이다.
  /// </remarks>
  TMenuItemAutoFlag = (maAutomatic, maManual, maParent);
  /// <summary>항목이 메뉴의 새 열을 시작하는지 — 델파이의 <c>TMenuBreak</c>.</summary>
  /// <remarks><c>mbBreak</c> 는 새 열, <c>mbBarBreak</c> 는 세로줄을 그은 새 열이다.</remarks>
  TMenuBreak = (mbNone, mbBreak, mbBarBreak);

  /// <summary>
  ///   앱이 그리는 항목의 크기를 묻는다. <c>AWidth</c>·<c>AHeight</c> 는 항목의 온 크기이고, 이 메뉴가 그렸을 때의 값이 들어 있다.
  /// </summary>
  TMenuMeasureItemEvent = procedure(ASender: TObject; ACanvas: Vcl.Graphics.TCanvas;
    var AWidth, AHeight: Integer) of object;
  /// <summary>앱이 항목을 그린다 — <c>ARect</c> 는 항목의 온 자리이고 바탕은 칠해져 있다.</summary>
  TMenuDrawItemEvent = procedure(ASender: TObject; ACanvas: Vcl.Graphics.TCanvas; ARect: TRect;
    ASelected: Boolean) of object;
  /// <summary>메뉴가 뜨는 자리: 받은 점이 메뉴의 왼쪽 끝·오른쪽 끝·가운데.</summary>
  TPopupAlignment = (paLeft, paRight, paCenter);

  /// <summary>메뉴 자신(<c>TPopupMenu</c>·<c>TMenuBar</c>)이 갖는 <see cref="TMenuItemAutoFlag"/> 범위.</summary>
  TMenuAutoFlag = maAutomatic..maManual;

  /// <summary>
  ///   메뉴 아이템. 팝업 메뉴와 메뉴바에서 공용. 자식 아이템을 가질 수 있는 트리 노드.
  /// </summary>
  TMenuItem = class(TCollectionItem)
  private
    FAction: TBasicAction;
    FCaption: string;
    FChecked: Boolean;
    FColor: TColor;
    FControl: TControl;
    FControlHeight: Integer;
    FDefault: Boolean;
    FGroupIndex: Integer;
    FRightAligned: Boolean;
    FSubCaption: string;
    FCommand: TCommand;
    FEnabled: Boolean;
    FHint: string;
    FHintKey: string;
    FIconName: string;
    FImageIndex: Integer;
    FBitmap: TBitmap;
    FItems: TMenuItems;
    FIsRoot: Boolean;
    FAutoHotkeys: TMenuItemAutoFlag;
    FBreak: TMenuBreak;
    FHelpContext: THelpContext;
    FLangKey: string;
    FMenuId: string;
    FName: string;
    FShortcut: string;
    FTag: NativeInt;
    FVisible: Boolean;
    FCloseOnClick: Boolean;
    FFinishesEdit: Boolean;
    FCommandName: string;
    FEventOwner: TComponent;

    FOnMeasureItem: TMenuMeasureItemEvent;
    FOnDrawItem: TMenuDrawItemEvent;
    { OnMeasureItem 이 정한 크기 — 메뉴를 재는 쪽이 채운다 }
    FOwnSize: TSize;

    FOnClick: TNotifyEvent;
    { AddItem·AddCmd·AddToolItem 이 받은 람다. 공개 프로퍼티가 아니다 — 코드로 람다를 걸 자리는
      OnClick + MapEvent 다. 항목마다 쥐는 까닭: 다시 짓는 메뉴(최근 파일·창 목록·애드온)에서 어댑터가
      메뉴 주인 아래 쌓이지 않고 항목과 함께 풀린다. }
    FClickProc: TMenuClickEvent;
    FOnPopup: TNotifyEvent;
    FOnUpdate: TNotifyEvent;

    { 런타임 }
    FBounds: TRect;
    FState: TBarItemStates;
    function  RootMenu: TPersistent;
    procedure SetOnMeasureItem(const AValue: TMenuMeasureItemEvent);
    procedure SetOnDrawItem(const AValue: TMenuDrawItemEvent);
    function  GetSubItem(AIndex: Integer): TMenuItem;
    procedure SetBreak(AValue: TMenuBreak);
    procedure SetColor(AValue: TColor);
    procedure SetControlHeight(AValue: Integer);
    procedure SetDefault(AValue: Boolean);
    procedure SetRightAligned(AValue: Boolean);

    procedure ActionNotification(AComponent: TComponent);
    procedure SetAction(AValue: TBasicAction);
    function GetRadioItem: Boolean;
    procedure SetRadioItem(AValue: Boolean);
    function GetCaption: string;
    function GetEnabled: Boolean;
    /// <summary>자식을 집계하지 않은 자기 활성 상태(Command → Action → 자기 값).</summary>
    function OwnEnabled: Boolean;
    function GetChecked: Boolean;
    procedure SetChecked(AValue: Boolean);
    function GetHint: string;
    function GetIconName: string;
    function GetIsSeparator: Boolean;
    function GetParent: TMenuItem;
    { 뿌리(TMenuItems.Root)로 만든다 — AItems 를 제 하위 항목으로 쓸 뿐 갖지 않는다. }
    constructor CreateRoot(AItems: TMenuItems);
    { 주의: published 게터가 <b>남의 값</b>(Command·LangKey·자식 집계)을 돌려주는 자리들이다 —
      그대로 두면 그 남의 값이 .dfm 에 저장되고, 다시 읽을 때 이 항목 자신의 값으로
      굳어 버린다. 자기 값일 때만 저장하도록 stored 로 가른다. }
    function IsCaptionStored: Boolean;
    function IsCheckedStored: Boolean;
    function IsEnabledStored: Boolean;
    function IsHintStored: Boolean;
    function IsIconNameStored: Boolean;
    function IsShortcutStored: Boolean;
    function GetShortcut: string;
    function GetCommand: TCommand;
    /// <summary>묶인 명령이 해제될 때 참조를 끊는다(<c>TCommand.AddFreeObserver</c>).</summary>
    procedure HandleCommandFreed(ACommand: TCommand);
    procedure SetCaption(const AValue: string);
    procedure SetSubCaption(const AValue: string);
    procedure SetCommand(AValue: TCommand);
    procedure SetEnabled(AValue: Boolean);
    procedure SetVisible(AValue: Boolean);
    procedure SetIconNameProp(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    function GetBitmap: TBitmap;
    procedure SetBitmap(AValue: TBitmap);
    function IsBitmapStored: Boolean;
    procedure BitmapChanged(ASender: TObject);
    procedure SetItems(AValue: TMenuItems);
    /// <summary>하위 항목이 있을 때만 <c>.dfm</c> 에 <c>Items</c> 를 쓴다.</summary>
    function IsItemsStored: Boolean;
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>다른 항목의 값을 그대로 받습니다 — 하위 항목까지 재귀 복사합니다.</summary>
    /// <remarks>
    ///   주의: <c>published</c> 는 <see cref="CopyPublished"/> 가 통째로 옮기고, <c>AddItem</c> 이 받은
    ///   람다는 여기서 따로 옮긴다 — 빠뜨리면 <b>복사한 메뉴가 눌러도 아무 일도 하지 않는다</b>.
    ///   주의: <c>OnClick</c> 에 <c>MapEvent</c> 로 건 람다는 메서드 포인터로 옮겨진다 — 그 어댑터는 원본의
    ///   주인에 딸려 있으니, 복사본이 원본 메뉴보다 오래 살면 안 된다(디자이너가 붙인 메서드와 같은 조건).
    /// </remarks>
    procedure Assign(ASource: TPersistent); override;
    /// <summary>클릭 콜백을 발생시킵니다(액션 → <c>OnClick</c> → <c>AddItem</c> 이 받은 람다 순).</summary>
    procedure DoClick(ASender: TObject);
    /// <summary>이 항목과 함께 풀리는 <c>MapEvent</c> 의 주인. 처음 물을 때 만든다.</summary>
    /// <remarks>
    ///   다시 짓는 메뉴(서버 메뉴·애드온·최근 파일)의 항목에 <c>OnClick</c>·<c>OnUpdate</c> 를 코드로 걸 때 쓴다 —
    ///   주인을 메뉴나 폼으로 주면 다시 지을 때마다 옛 어댑터가 그 아래 쌓인다.
    ///   <code>AItem.OnClick := MapEvent(AItem.EventOwner, procedure(Sender: TObject) begin ... end);</code>
    ///   주의: 그 메서드 포인터를 다른 항목에 옮겨 걸면 이 항목이 풀릴 때 함께 죽는다.
    /// </remarks>
    function EventOwner: TComponent;
    /// <summary>펼침 직전 콜백(<c>OnPopup</c>)을 발생시킵니다.</summary>
    procedure DoPopup;
    /// <summary>상태 갱신 콜백(<c>OnUpdate</c>)을 발생시킵니다.</summary>
    procedure DoUpdate;
    /// <summary>이 항목과 <b>모든 하위 항목</b>의 상태 갱신 훅을 부른다.</summary>
    /// <remarks>
    ///   주의: 서브메뉴 부모의 <c>Enabled</c> 는 <b>자식을 집계</b>한다(GetEnabled). 그런데
    ///   자식은 그 서브메뉴가 열릴 때만 갱신되므로, 한 레벨만 갱신하면 <b>부모가 만들 때의
    ///   값으로 남아</b> 처음 연 메뉴에서 잘못된 활성 상태가 보인다 — 마우스로 서브메뉴를
    ///   한 번 열어 봐야 그때 고쳐진다. 팝업을 열 때는 이것을 부른다.
    /// </remarks>
    procedure DoUpdateTree;

    /// <summary>
    ///   이 항목의 클릭 핸들러를 <b>지금 값으로 묶어</b> 하나의 익명 메서드로 돌려줍니다.
    ///   붙은 것이 없으면 <c>nil</c>.
    /// </summary>
    /// <remarks>
    ///   주의: 팝업은 <b>닫은 뒤에</b> 클릭을 실행한다(모달 대화상자 데드락 방지) — 그때는
    ///   항목이 이미 해제됐을 수 있으므로 <b>닫기 전에</b> 핸들러를 떠 두어야 한다.
    ///   액션·이벤트·<c>AddItem</c> 의 람다를 각각 들고 다니지 않도록 여기서 하나로 묶는다.
    /// </remarks>
    function  ClickHandler: TMenuClickEvent;

    /// <summary>
    ///   이 항목이 든 메뉴의 이미지 리스트(<c>TPopupMenu.Images</c>·<c>TMenuBar.Images</c>). 하위 메뉴의 항목도
    ///   맨 위 메뉴의 것을 쓴다. 없으면 nil.
    /// </summary>
    function  MenuImages: TImageList;
    /// <summary>메뉴의 Images 에서 그릴 번호 — 제 <c>ImageIndex</c>, 제 그림이 없으면 액션의 <c>ImageIndex</c>.</summary>
    function  ListIndex: Integer;
    /// <summary>그릴 그림이 있는가 — <c>ImageIndex</c>(메뉴의 Images), <c>IconName</c>, <c>Bitmap</c> 중 하나.</summary>
    function  HasPicture: Boolean;
    /// <summary>항목의 그림을 (AX, AY)에 한 변 ASize 로 그린다. 우선순위는 ImageIndex → IconName → Bitmap.</summary>
    /// <remarks>Bitmap 은 제 색 그대로 그린다(AColor 는 쓰이지 않는다). ASize 보다 크면 줄이고, 작으면 가운데에 둔다.</remarks>
    procedure DrawPicture(AD2D: TD2DCanvas; AX, AY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0);

    /// <summary>
    ///   명령 이름으로 자식 메뉴 아이템을 추가합니다.
    /// </summary>
    function AddCmd(const ACmdName: string): TMenuItem;
    /// <summary>
    ///   일반 자식 메뉴 아이템을 추가합니다.
    /// </summary>
    function AddItem(const ACaption: string; AOnClick: TMenuClickEvent = nil; const AShortcut: string = ''; const AIcon: string = ''): TMenuItem;
    /// <summary>
    ///   구분선을 추가합니다.
    /// </summary>
    function AddSeparator: TMenuItem;
    /// <summary>
    ///   메뉴 한 줄을 <b>컨트롤 자리</b>로 추가합니다(예: 글꼴 콤보).
    /// </summary>
    /// <param name="AControl">그 자리에 놓을 컨트롤. 수명은 원래 Owner 가 갖습니다.</param>
    /// <param name="AHeight">
    ///   줄 높이(96DPI 논리값). <b>0 이면 컨트롤 자신의 높이 + 여백 2px</b> — 대개 이쪽이 맞다.
    ///   주의: 컨트롤이 필요로 하는 높이보다 작게 주면 그만큼 눌려 <b>잘린다</b>(예: 슬라이더의
    ///   썸은 14px + 포커스 링이라 24 미만이면 위아래가 잘린다).
    /// </param>
    /// <returns>추가된 항목.</returns>
    function AddControl(AControl: TControl; AHeight: Integer = 0): TMenuItem;
    /// <summary>
    ///   서브메뉴가 있는 자식 아이템을 추가합니다. 반환된 아이템에 자식을 추가하세요.
    /// </summary>
    function AddSubmenu(const ACaption: string; const ALangKey: string = ''): TMenuItem;
    /// <summary>
    ///   눌렀을 때 실제로 실행될 것이 있는지 — 명령·<c>OnClick</c>·서브메뉴·<c>OnPopup</c> 중 하나.
    /// </summary>
    /// <returns>실행 수단이 하나라도 있으면 True</returns>
    /// <remarks>
    ///   <see cref="AutoDisableDeadItems"/> 가 켜졌을 때 활성 여부 판정에 쓴다.
    ///   구분선·컨트롤 호스트 줄은 클릭 대상이 아니므로 <b>항상 True</b>,
    ///   <see cref="OnPopup"/> 이 있으면 자식이 <b>펼칠 때 만들어지므로</b> 역시 True 다.
    /// </remarks>
    function HasExecutableTarget: Boolean;

    /// <summary>
    ///   이름으로 자손 아이템을 재귀 검색합니다.
    /// </summary>
    function FindByName(const AName: string): TMenuItem;
    /// <summary>
    ///   하위 항목 가운데 캡션이 <paramref name="ACaption"/> 인 첫 항목 — 델파이 <c>Find</c>. 없으면 <c>nil</c>.
    /// </summary>
    /// <remarks>
    ///   양쪽에서 단축 글자 표시(<c>&amp;</c>)를 떼고 대소문자를 가리지 않고 견준다. 더 아래 항목은 찾지 않는다.
    ///   주의: 캡션은 번역되면 달라진다 — 새 코드는 이름으로 찾는 <see cref="FindByName"/> 을 쓴다.
    /// </remarks>
    function Find(const ACaption: string): TMenuItem;
    /// <summary>하위 항목 하나 — 델파이처럼 이름 없이 <c>Item[0]</c> 으로 쓴다(<c>Item.Items[0]</c> 와 같다).</summary>
    property SubItems[AIndex: Integer]: TMenuItem read GetSubItem; default;
    /// <summary>하위 항목 수 — 델파이 <c>TMenuItem.Count</c>(<c>Items.Count</c> 와 같다).</summary>
    function Count: Integer;
    /// <summary>이미 만든 항목을 하위 항목의 끝에 붙인다 — 델파이 <c>TMenuItem.Add(Item)</c>.</summary>
    /// <remarks>다른 메뉴에 있던 항목이면 거기서 떼어 옮긴다. 항목은 <c>TMenuItem.Create(nil)</c> 로 만든다.</remarks>
    procedure Add(AItem: TMenuItem);
    /// <summary>이미 만든 항목을 하위 항목의 <paramref name="AIndex"/> 자리에 넣는다 — 델파이 <c>Insert</c>.</summary>
    procedure Insert(AIndex: Integer; AItem: TMenuItem);
    /// <summary>하위 항목 하나를 지우고 해제한다 — 델파이 <c>Delete</c>.</summary>
    procedure Delete(AIndex: Integer);
    /// <summary>하위 항목을 <b>해제하지 않고</b> 떼어 낸다 — 델파이 <c>Remove</c>. 뗀 항목은 부른 쪽이 해제한다.</summary>
    procedure Remove(AItem: TMenuItem);
    /// <summary>하위 항목 가운데 <paramref name="AItem"/> 의 자리. 없으면 -1.</summary>
    function IndexOf(AItem: TMenuItem): Integer;
    /// <summary>하위 항목을 모두 지운다 — 델파이 <c>Clear</c>.</summary>
    procedure Clear;
    /// <summary>델파이의 <c>AutoHotkeys</c>. 간직만 한다 — <see cref="TMenuItemAutoFlag"/> 참고.</summary>
    property AutoHotkeys: TMenuItemAutoFlag read FAutoHotkeys write FAutoHotkeys;
    /// <summary>델파이의 도움말 번호. 간직만 한다 — 도움말은 번호가 아니라 이름으로 찾는다.</summary>
    property HelpContext: THelpContext read FHelpContext write FHelpContext;
    /// <summary>이 항목이 <b>컨트롤 자리</b>인지(Control 이 지정됐는지).</summary>
    function IsControl: Boolean;
    /// <summary>
    ///   자식이 있는지 확인합니다.
    /// </summary>
    function HasChildren: Boolean;

    /// <summary>
    ///   마지막으로 그린 화면 사각형. 렌더러가 채우며 히트 테스트에 쓰입니다(런타임 전용).
    /// </summary>
    property Bounds: TRect read FBounds write FBounds;
    /// <summary>앱이 그리는 항목인지 — 메뉴의 <c>OwnerDraw</c> 가 켜져 있고 <see cref="OnDrawItem"/> 이 걸려 있다.</summary>
    function  OwnerDrawn: Boolean;
    /// <summary>앱이 그리는 항목의 크기를 묻는다(<see cref="OnMeasureItem"/>). 받은 크기는 이 메뉴가 그렸을 때의 것이다.</summary>
    procedure MeasureOwn(AFont: Vcl.Graphics.TFont; var AWidth: Integer; AHeight: Integer);
    /// <summary>마지막으로 물은 크기.</summary>
    property OwnSize: TSize read FOwnSize;
    /// <summary><see cref="OnDrawItem"/> 으로 그린다. <paramref name="AVisible"/> 밖은 그리지 않는다.</summary>
    procedure DrawOwn(AD2D: TD2DCanvas; AFont: Vcl.Graphics.TFont; const AVisible: TRect; ABackColor: TColor;
      ASelected: Boolean);
    /// <summary>연결 커맨드. 지정하면 <see cref="CommandName"/> 이 함께 갱신됩니다.</summary>
    /// <remarks>
    ///   주의: <c>TCommand</c> 는 컴포넌트가 아니라 <c>.dfm</c> 에 참조를 실을 수 없다 —
    ///   디자이너에서는 <see cref="CommandName"/> 으로 이름을 적는다(툴바와 같은 규칙).
    /// </remarks>
    property Command: TCommand read GetCommand write SetCommand;
    /// <summary>
    ///   이 자리에 놓을 <b>임의 VCL 컨트롤</b>(예: 글꼴 콤보, 슬라이더).
    /// </summary>
    /// <remarks>
    ///   팝업이 열릴 때 팝업 창을 <c>Parent</c> 로 잡고 그 줄에 배치하며, <b>팝업이 닫힐 때
    ///   Parent 를 놓아 준다</b> — 팝업 창은 열 때마다 새로 만들고 닫을 때 파괴되므로,
    ///   놓아 주지 않으면 VCL 이 자식으로 보고 함께 해제해 버린다.
    ///   수명은 원래 Owner 가 계속 갖는다.
    ///
    ///   컨트롤 자리는 클릭·키보드 이동 대상이 아니다 — 컨트롤 자신이 입력을 받는다.
    /// </remarks>
    property Control: TControl read FControl write FControl;
    /// <summary>이 항목이 구분선인지(캡션이 <c>'-'</c> 이면 참).</summary>
    property IsSeparator: Boolean read GetIsSeparator;
    /// <summary>
    ///   부모 항목. 메뉴의 최상위 항목이면 그 메뉴의 뿌리(<see cref="TMenuItems.Root"/>)이고, 뿌리이거나 아직 메뉴에
    ///   넣지 않은 항목이면 <c>nil</c> 이다 — 델파이와 같다.
    /// </summary>
    property Parent: TMenuItem read GetParent;
    /// <summary>메뉴의 뿌리인지(<see cref="TMenuItems.Root"/>). 화면에 나오는 항목은 모두 False 다.</summary>
    property IsRoot: Boolean read FIsRoot;
    /// <summary>렌더 상태(호버·눌림 등). 렌더러가 채웁니다(런타임 전용).</summary>
    property State: TBarItemStates read FState write FState;
  published
    /// <summary>
    ///   메뉴에 표시할 텍스트. <c>'-'</c> 이면 구분선이 됩니다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="Command"/> 나 <see cref="LangKey"/> 가 지정돼 있으면 <b>그쪽 값</b>이
    ///   읽힙니다 — 여기에 넣은 값은 그때 화면에 나오지 않습니다.
    /// </remarks>
    property Caption: string read GetCaption write SetCaption stored IsCaptionStored;
    /// <summary>
    ///   캡션 <b>아래 줄</b>에 작게 덧붙일 글자. 파일 경로·설명처럼 <b>제목만으로는 같은
    ///   것이 여럿일 때</b> 가려 주는 값에 쓴다(탭 목록·최근 파일·명령 팔레트).
    /// </summary>
    /// <remarks>
    ///   주의: <b>비어 있으면 그 항목은 한 줄로 그려진다</b> — 지정한 항목만 두 줄이 되므로
    ///   기존 메뉴의 모양은 바뀌지 않는다.
    ///   주의: 긴 경로는 줄이지 않고 <b>가운데를 생략</b>해 앞머리와 파일명을 남긴다 —
    ///   경로는 끝이 중요해서 뒤를 자르면 정작 볼 것이 사라진다.
    /// </remarks>
    property SubCaption: string read FSubCaption write SetSubCaption;
    /// <summary>
    ///   체크 상태. <see cref="Command"/> 가 연결돼 있으면 <b>명령이 진실의 출처</b>다.
    /// </summary>
    /// <remarks>
    ///   주의: 캡션·활성·힌트·아이콘·단축키는 진작 명령을 따랐는데 <b>체크만 빠져 있었다</b> —
    ///   토글 명령을 메뉴에 걸어도 체크 표시가 붙지 않았다(툴바와 같은 구멍이었다).
    /// </remarks>
    property Checked: Boolean read GetChecked write SetChecked stored IsCheckedStored;
    /// <summary>
    ///   라디오 그룹 번호. 0(기본)이면 일반 토글(체크마크)이고, 1 이상이면 같은 번호끼리
    ///   <b>배타 선택</b>되며 <b>가운데 점</b>으로 그려집니다 — 윈도우 메뉴의 통상 표기입니다.
    /// </summary>
    property GroupIndex: Integer read FGroupIndex write FGroupIndex default 0;
    /// <summary>
    ///   메뉴바에서 이 항목을 <b>오른쪽 끝에</b> 붙일지 여부('도움말' 처럼 떨어뜨려 두는 항목).
    ///   주의: 오른쪽 정렬 항목이 하나라도 있으면 메뉴바는 내용에 맞춘 <b>자동 폭 조정을 멈춥니다</b>
    ///   — 폭이 내용에 맞춰 줄어들면 "오른쪽 끝"이 왼쪽 항목 바로 옆이 되어 의미가 없습니다.
    ///   이 경우 메뉴바를 <c>Align</c> 등으로 원하는 폭에 맞춰 두십시오.
    /// </summary>
    property RightAligned: Boolean read FRightAligned write SetRightAligned default False;
    /// <summary>이 항목부터 메뉴의 새 열을 시작한다(델파이의 <c>Break</c>). 긴 메뉴를 여러 열로 나눌 때 쓴다.</summary>
    /// <remarks>주의: 펼친 메뉴(팝업·하위 메뉴)에서만 듣는다. 메뉴 줄에 늘어선 맨 위 항목은 한 줄로 남는다.</remarks>
    property Break: TMenuBreak read FBreak write SetBreak default mbNone;
    /// <summary>
    ///   항목 고유 색. <c>clNone</c>(기본)이면 테마 색을 그대로 씁니다.
    /// </summary>
    /// <remarks>
    ///   쓰임이 <see cref="IconName"/> 유무로 갈립니다 — 아이콘이 있으면 <b>그 아이콘을 이 색으로</b>
    ///   그리고(예: 색깔별 북마크), 아이콘이 없으면 아이콘 자리에 <b>색 견본</b>을 채웁니다
    ///   (예: 글자색 고르기). 어느 쪽이든 캡션 색은 건드리지 않습니다.
    ///   주의: 체크된 항목에는 나타나지 않습니다 — 같은 자리에 체크마크가 그려집니다.
    /// </remarks>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>
    ///   연결할 표준 <c>TAction</c>. 캡션·힌트·활성·체크·단축키를 액션에서 가져오고,
    ///   눌리면 액션을 실행합니다.
    /// </summary>
    /// <remarks>
    ///   <para>주의: <b>VCL 이 이 항목을 갱신해 주지 않는다.</b> <c>TCustomWinForm.UpdateActions</c> 는
    ///   폼·메인메뉴·<c>csActionClient</c> <b>컨트롤</b>만 훑는데 이 항목은 컨트롤이 아니라
    ///   컬렉션 항목이다. 그래서 이 프로퍼티를 쓰면 SC 가 직접 <c>Action.Update</c> 를 부른다 —
    ///   메뉴는 <b>펼쳐지기 직전</b>(<see cref="DoPopup"/>), 툴바는 유휴 시점이다.</para>
    ///   <para><see cref="Command"/> 와 함께 쓰지 마십시오 — 명령이 우선합니다.</para>
    /// </remarks>
    property Action: TBasicAction read FAction write SetAction;
    /// <summary>연결할 명령의 이름 — <b>식별용 꼬리표일 뿐이다.</b></summary>
    /// <remarks>
    ///   주의: <b>이 프로퍼티만 세우면 아무 일도 일어나지 않는다.</b> <see cref="DoClick"/> 는
    ///   <c>Action</c>·<c>OnClick</c>·<c>AddItem</c> 의 람다만 보고, <c>GetCaption</c>·
    ///   <c>GetEnabled</c>·<c>GetChecked</c> 는 <see cref="Command"/> <b>객체</b>를 본다 —
    ///   어느 쪽도 이 문자열을 읽지 않는다. 눌러도 반응이 없는 메뉴가 이렇게 생긴다.
    ///   <para>명령을 실제로 물리려면 <see cref="AddCmd"/> 를 쓴다 — 그 안에서
    ///   <see cref="Command"/> 대입과 실행 람다 배선을 <b>둘 다</b> 한다.</para>
    ///   <para>주의: <see cref="Command"/> 를 묶으면 캡션·아이콘도 명령 것으로 고정된다.
    ///   서버가 준 캡션이나 <see cref="LangKey"/> 를 살려야 하면 <c>Command</c> 를 비워 두고
    ///   <c>OnClick</c> 으로 실행을, <c>OnUpdate</c> 로 상태를 잇는다(코드에서는 <c>MapEvent</c>).</para>
    /// </remarks>
    property CommandName: string read FCommandName write FCommandName;
    /// <summary>
    ///   활성 여부. False 면 회색으로 그려지고 눌리지 않습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>읽을 때는 자기 값이 아닐 수 있습니다.</b> 자식이 있으면 자식이 모두 비활성일 때
    ///   부모도 비활성으로 읽히고, <see cref="Command"/> 가 있으면 명령 쪽 값을 돌려줍니다.
    ///   잎이 아닌 항목의 이 값을 읽어 비교하는 코드는 의도한 대로 동작하지 않습니다.
    /// </remarks>
    property Enabled: Boolean read GetEnabled write SetEnabled stored IsEnabledStored default True;
    /// <summary>
    ///   상태표시줄에 표시할 롱힌트. Command가 있으면 Command.Hint 우선.
    /// </summary>
    property Hint: string read GetHint write FHint stored IsHintStored;
    /// <summary>
    ///   아이콘의 SVG 레지스트리 이름. <see cref="Command"/> 가 있으면 명령 쪽 값이 우선합니다.
    /// </summary>
    property IconName: string read GetIconName write SetIconNameProp stored IsIconNameStored;
    /// <summary>
    ///   메뉴의 <c>Images</c>(<c>TPopupMenu.Images</c>·<c>TMenuBar.Images</c>)에서 그릴 그림의 번호. -1(기본)이면
    ///   쓰지 않는다 — 델파이 <c>TMenuItem.ImageIndex</c> 대응. 유효하면 <see cref="IconName"/> 보다 먼저다.
    /// </summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>
    ///   항목 앞에 그릴 비트맵 — 델파이 <c>TMenuItem.Bitmap</c> 대응. <c>ImageIndex</c>·<c>IconName</c> 이 없을 때 쓰인다.
    /// </summary>
    /// <remarks>
    ///   주의: 옛 폼을 옮기기 위한 자리다. 비트맵은 배율·테마 색을 따라가지 못한다 — 새 코드는 <c>IconName</c> 을 쓴다.
    /// </remarks>
    property Bitmap: TBitmap read GetBitmap write SetBitmap stored IsBitmapStored;
    /// <summary>
    ///   컨트롤 자리의 줄 높이(96DPI 논리값). <c>0</c>(기본)이면 컨트롤 자신의 높이.
    /// </summary>
    property ControlHeight: Integer read FControlHeight write SetControlHeight default 0;
    /// <summary>
    ///   기본 항목으로 표시할지(VCL <c>TMenuItem.Default</c> 대응). True 면 캡션을
    ///   <b>굵게</b> 그립니다 — 탐색기에서 "더블클릭하면 이것이 실행된다"를 알리는 관용 표기입니다.
    /// </summary>
    /// <remarks>
    ///   <para>주의: <b>표시만 바뀝니다</b> — 더블클릭·기본 실행을 이 컴포넌트가 대신 걸어 주지는
    ///   않습니다. 실제 동작은 호출측이 이 항목의 <see cref="OnClick"/> 을 직접 부르십시오.</para>
    ///   <para>주의: 한 메뉴에 <b>하나만</b> 두는 것이 관례입니다 — 여럿을 굵게 하면 "기본"이라는
    ///   뜻이 사라집니다(컴포넌트가 강제하지는 않습니다).</para>
    /// </remarks>
    property Default: Boolean read FDefault write SetDefault default False;
    /// <summary>자식(서브메뉴) 항목. 폼 디자이너에서 단계별로 편집할 수 있습니다.</summary>
    property Items: TMenuItems read FItems write SetItems stored IsItemsStored;
    /// <summary>
    ///   다국어 키. 설정하면 ApplyLanguage에서 SLang(키)로 캡션을 갱신합니다.
    /// </summary>
    property LangKey: string read FLangKey write FLangKey;
    /// <summary>
    ///   항목 식별 이름. <see cref="FindByName"/> 으로 찾을 때 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: UI 를 <b>캡션</b>으로 식별하지 마십시오 — 번역되면 비교가 깨져 기능이 조용히
    ///   사라집니다. 이 이름으로 판별하십시오.
    /// </remarks>
    property Name: string read FName write FName;
    /// <summary>
    ///   메뉴 정보 식별자. 비어 있지 않으면 이 항목이 눌릴 때 <c>TMenuManager.Instance.Click(MenuId, 이 항목)</c> 으로
    ///   <b>메뉴 정보</b>가 처리기로 넘어간다. 메뉴 JSON 의 <c>id</c> 와 같은 값이다.
    /// </summary>
    property MenuId: string read FMenuId write FMenuId;
    /// <summary>
    ///   호출측이 자유롭게 쓰는 사용자 데이터. 컴포넌트는 해석하지 않습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>.dfm</c> 에 실을 수 있도록 <c>published</c> 다 — VCL <c>TMenuItem.Tag</c> 를
    ///   명령 번호 운반에 쓰던 폼을 그대로 옮길 수 있어야 하기 때문이다.
    /// </remarks>
    property Tag: NativeInt read FTag write FTag default 0;
    /// <summary>
    ///   오른쪽에 표시할 단축키 문자열(<c>'Ctrl+S'</c> 등). <see cref="Command"/> 가 있으면
    ///   명령 쪽 값이 우선합니다.
    /// </summary>
    /// <remarks>주의: 표시만 합니다 — 실제 키 처리는 폼이나 명령 매니저가 합니다.</remarks>
    property Shortcut: string read GetShortcut write FShortcut stored IsShortcutStored;
    /// <summary>
    ///   VCL <c>TMenuItem.RadioItem</c> 대응 — <c>True</c> 면 라디오 표기(가운데 점)가 됩니다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="GroupIndex"/> 의 다른 얼굴입니다. <c>True</c> 로 두면 <c>GroupIndex</c> 가
    ///   0 일 때 1 로 올리고, <c>False</c> 로 두면 0 으로 되돌립니다. 여러 무리를 나누려면
    ///   <c>GroupIndex</c> 를 직접 지정하십시오.
    /// </remarks>
    property RadioItem: Boolean read GetRadioItem write SetRadioItem stored False;
    /// <summary>False 면 메뉴에 나타나지 않습니다.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
    /// <summary>눌렀을 때 팝업을 닫을지(기본 True).</summary>
    /// <remarks>
    ///   주의: <b><u>여러 개를 연속으로 켜는</u> 체크 메뉴에 <c>False</c> 를 주십시오.</b>
    ///   「툴바 보이기」처럼 항목 여럿을 켜고 끄는 목록에서는, 하나 누를 때마다 메뉴가 닫혀
    ///   <b>보기 ▸ 툴바 ▸ 항목</b> 을 매번 다시 열어야 한다 — 둘만 켜도 그 왕복을 두 번 한다.
    ///   주의: <b>기본은 True 로 둔다</b> — 메뉴는 「고르면 닫힌다」가 관례이고, 실행형 항목
    ///   (열기·저장·창 띄우기)에서 열린 채로 남으면 방금 연 창을 가린다.
    ///   주의: <c>False</c> 인 항목은 <b>체크가 그 자리에서 다시 그려진다</b> — 눌렀는데 표시가
    ///   그대로면 안 먹은 줄 안다.
    ///   주의: 서브메뉴를 가진 항목에는 뜻이 없다(그쪽은 원래 닫지 않는다).
    /// </remarks>
    property CloseOnClick: Boolean read FCloseOnClick write FCloseOnClick default True;
    /// <summary>실행하기 전에 치던 칸을 값으로 확정하는지. 값이 될 수 없으면 실행하지 않는다.</summary>
    /// <remarks>치던 글을 다루거나(복사) 버리는(취소) 항목에서 끈다. 명령과 액션은 제 <c>FinishesEdit</c> 도 본다.</remarks>
    property FinishesEdit: Boolean read FFinishesEdit write FFinishesEdit default True;
    /// <summary>항목을 눌렀을 때 발생합니다. 디자이너에서 붙일 수 있습니다.</summary>
    /// <remarks>
    ///   코드로 람다를 걸 때는 <c>MapEvent</c> 를 쓰되 주인은 메뉴(팝업·메뉴바)나 폼으로 준다 — 항목은
    ///   컴포넌트가 아니다. 주의: 다시 짓는 항목이면 주인을 <see cref="EventOwner"/> 로 주거나
    ///   <see cref="AddItem"/> 에 람다를 넘긴다 — 어댑터가 주인 아래 쌓이지 않고 항목과 함께 풀린다.
    /// </remarks>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    /// <summary>
    ///   서브메뉴가 펼쳐지기 직전 호출되는 콜백 (동적 메뉴 구성용).
    ///   <c>ASender</c> 로 펼쳐지는 아이템 자신이 넘어옵니다.
    /// </summary>
    property OnPopup: TNotifyEvent read FOnPopup write FOnPopup;
    /// <summary>
    ///   이 항목이 담긴 팝업이 표시되기 직전 호출되는 상태 갱신 콜백.
    ///   Enabled/Checked/Caption 등을 현재 맥락에 맞게 갱신하는 용도(VCL TAction.OnUpdate 유사).
    ///   표시 시점 훅이므로 단축키 실행 경로에서는 호출되지 않는다 — 실행 핸들러의 자체 가드는 유지할 것.
    /// </summary>
    property OnUpdate: TNotifyEvent read FOnUpdate write FOnUpdate;
    /// <summary>
    ///   앱이 그리는 항목의 크기. 메뉴의 <c>OwnerDraw</c> 와 <see cref="OnDrawItem"/> 이 함께 있을 때만 온다.
    /// </summary>
    /// <remarks>메뉴바에 놓인 맨 위 항목은 폭만 듣는다 — 높이는 막대의 것이다.</remarks>
    property OnMeasureItem: TMenuMeasureItemEvent read FOnMeasureItem write SetOnMeasureItem;
    /// <summary>
    ///   앱이 항목을 그린다. 메뉴의 <c>OwnerDraw</c> 가 True 일 때만 온다. 하위 메뉴의 화살표는 메뉴가 그린다.
    /// </summary>
    property OnDrawItem: TMenuDrawItemEvent read FOnDrawItem write SetOnDrawItem;
  end;

  /// <summary>
  ///   <see cref="TMenuItem"/> 의 컬렉션. 폼 디자이너에서 메뉴를 만들고 편집할 수 있습니다.
  /// </summary>
  TMenuItems = class(TControlOwnedCollection)
  protected
    { 주의: 항목이 부르는 <c>Changed</c> 를 <b>실제 다시 그리기로 잇는다</b>.
      이 재정의가 없어서 메뉴 항목 세터들이 이미 <c>Changed(False)</c> 를 부르고 있었는데도
      아무 일도 일어나지 않았다 — <c>TCollection.Update</c> 기본 구현이 비어 있기 때문이다.
      형제인 <c>TBarItems</c> 에는 같은 재정의가 처음부터 있었다(툴바는 되고 메뉴는 안 되던 이유). }
    procedure Update(AItem: TCollectionItem); override;
  public
    { 주의: TCollection 의 기본 열거자는 TCollectionItem 을 준다 — for-in 을 쓰려면
      타입이 실린 열거자가 필요하다. }
    type
      TEnumerator = record
      private
        FCollection: TMenuItems;
        FIndex: Integer;
        function  GetCurrent: TMenuItem;
      public
        function  MoveNext: Boolean;
        /// <summary>현재 항목.</summary>
        property Current: TMenuItem read GetCurrent;
      end;
  private
    FRoot: TMenuItem;
    function  GetRoot: TMenuItem;
    function  GetItem(AIndex: Integer): TMenuItem;
    procedure SetItem(AIndex: Integer; AValue: TMenuItem);
  public
    constructor Create(AOwner: TPersistent);
    destructor Destroy; override;
    /// <summary>빈 항목을 추가합니다.</summary>
    function  Add: TMenuItem; overload;
    /// <summary>이미 만든 항목을 끝에 붙인다 — 델파이 <c>Items.Add(Item)</c>. 다른 메뉴에 있던 항목이면 옮긴다.</summary>
    procedure Add(AItem: TMenuItem); overload;
    /// <summary>지정한 자리에 빈 항목을 끼워 넣습니다.</summary>
    /// <param name="AIndex">끼워 넣을 자리(0부터). 범위를 벗어나면 예외가 납니다.</param>
    /// <returns>새로 만들어진 항목.</returns>
    /// <remarks>
    ///   VCL <c>TMenuItem.Insert</c> 에 해당합니다 — 최근 파일 목록처럼 <b>구분선 앞</b>에
    ///   넣어야 하는 자리에 씁니다. 넣을 자리는 <c>기준항목.Index</c> 로 구하십시오.
    /// </remarks>
    function  Insert(AIndex: Integer): TMenuItem; overload;
    /// <summary>이미 만든 항목을 지정한 자리에 넣는다 — 델파이 <c>Items.Insert(Index, Item)</c>.</summary>
    procedure Insert(AIndex: Integer; AItem: TMenuItem); overload;
    /// <summary>항목을 <b>해제하지 않고</b> 떼어 낸다 — 델파이 <c>Items.Remove(Item)</c>.</summary>
    procedure Remove(AItem: TMenuItem);
    /// <summary><paramref name="AItem"/> 의 자리. 이 목록의 항목이 아니면 -1.</summary>
    function  IndexOf(AItem: TMenuItem): Integer;
    /// <summary>이 컬렉션을 소유한 컴포넌트(메뉴바·팝업 등). 없으면 <c>nil</c>.</summary>
    /// <returns>소유 컴포넌트 또는 <c>nil</c>.</returns>
    /// <remarks>
    ///   주의: <c>TOwnedCollection.GetOwner</c> 는 protected 라 밖에서 못 부른다 —
    ///   <see cref="TMenuItem.Action"/> 이 파괴 알림을 걸려면 소유자가 필요해 열어 둔다.
    /// </remarks>
    function  OwnerComponent: TComponent;
    /// <summary>
    ///   <c>Name</c> 으로 항목을 <b>자손까지 재귀로</b> 찾습니다.
    /// </summary>
    /// <param name="AName">찾을 항목의 <c>Name</c> 값. 대소문자를 가리지 않습니다.</param>
    /// <returns>일치하는 항목. 없으면 <c>nil</c>.</returns>
    /// <remarks>
    ///   주의: 메뉴 항목은 <b>컴포넌트가 아니라 컬렉션 항목</b>이라 폼의 필드로 잡히지 않습니다.
    ///   VCL <c>TMenuItem</c> 을 쓰던 코드를 옮길 때는 폼에 같은 이름의 필드를 두고
    ///   <c>.dfm</c> 을 읽은 뒤 이것으로 한 번 묶어 두십시오.
    /// </remarks>
    function  FindByName(const AName: string): TMenuItem;
    /// <summary>
    ///   이 목록의 항목 가운데 캡션이 <paramref name="ACaption"/> 인 첫 항목 — 델파이 <c>Items.Find</c>.
    ///   <see cref="TMenuItem.Find"/> 와 같다.
    /// </summary>
    function  Find(const ACaption: string): TMenuItem;
    /// <summary>for-in 순회를 지원합니다.</summary>
    function  GetEnumerator: TEnumerator;
    /// <summary>
    ///   이 목록을 하위 항목으로 갖는 <c>TMenuItem</c>. 하위 메뉴의 목록이면 그 항목이고, 메뉴의 목록이면 화면에
    ///   나오지 않는 뿌리 항목이다 — 델파이의 <c>MainMenu1.Items</c> 에 해당한다.
    /// </summary>
    /// <remarks>
    ///   메뉴를 <c>TMenuItem</c> 하나로 받아 아래로 내려가는 코드에 쓴다: <c>Walk(MainMenu1.Items.Root)</c>.
    ///   뿌리에 넣고 빼는 것은 이 목록에 하는 것과 같다. 뿌리는 이 목록이 갖는다 — 해제하지 않는다.
    /// </remarks>
    property Root: TMenuItem read GetRoot;
    /// <summary>인덱스로 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TMenuItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   팝업 메뉴 (루트 컨테이너 + 팝업 표시)
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  /// <summary>
  ///   컨트롤이 스스로 가진 컨텍스트 메뉴 항목을 앱의 메뉴에 함께 보일지. <c>dmNone</c> 앱의 항목만(델파이), <c>dmBefore</c> 컨트롤의
  ///   항목이 앞, <c>dmAfter</c> 컨트롤의 항목이 뒤.
  /// </summary>
  TDefaultMenuItems = (dmNone, dmBefore, dmAfter);

  /// <summary>누른 자리에 맞춰 컨텍스트 메뉴를 스스로 짜는 컨트롤(그리드·피벗·스프레드시트)의 계약.</summary>
  IDefaultMenu = interface
    ['{E7A15C3D-8B42-4D96-A0F7-2C9B6E4D1F58}']
    /// <summary>메뉴에 항목을 더한다.</summary>
    /// <param name="AMenu">더할 메뉴.</param>
    /// <param name="ASpot">누른 자리(클라이언트 좌표). 키보드로 열었으면 (-1,-1).</param>
    /// <returns>항목이 살아 있는 동안 함께 살아야 하는 것(명령 목록). 부른 쪽이 해제한다. 없으면 nil.</returns>
    function FillDefaultMenu(AMenu: TPopupMenu; const ASpot: TPoint): TObject;
  end;

  TPopupMenu = class(TComponent, IControlContextMenu)
  private
    FItems: TMenuItems;
    FToolbarItems: TMenuItems;
    FImages: TImageList;
    FAutoHotkeys: TMenuAutoFlag;
    FAutoPopup: Boolean;
    FDefaultItems: TDefaultMenuItems;
    FAlignment: TPopupAlignment;
    FOwnerDraw: Boolean;
    FHelpContext: THelpContext;
    FOnPopup: TNotifyEvent;
    FPopupComponent: TComponent;
    procedure SetImages(AValue: TImageList);
    procedure SetPopupComponent(AValue: TComponent);
    procedure SetItems(AValue: TMenuItems);
    procedure SetToolbarItems(AValue: TMenuItems);
    /// <summary>항목이 있을 때만 <c>.dfm</c> 에 <c>Items</c> 를 쓴다.</summary>
    function IsItemsStored: Boolean;
    /// <summary>항목이 있을 때만 <c>.dfm</c> 에 <c>ToolbarItems</c> 를 쓴다.</summary>
    function IsToolbarItemsStored: Boolean;
  protected
    /// <summary>팝업 표시 직전 콜백을 발생시킵니다(이벤트 → 익명 순).</summary>
    procedure DoPopup; virtual;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   명령 이름으로 메뉴 아이템을 추가합니다.
    /// </summary>
    function AddCmd(const ACmdName: string): TMenuItem;
    /// <summary>
    ///   일반 메뉴 아이템을 추가합니다.
    /// </summary>
    function AddItem(const ACaption: string; AOnClick: TMenuClickEvent = nil; const AShortcut: string = ''; const AIcon: string = ''): TMenuItem;
    /// <summary>
    ///   구분선을 추가합니다.
    /// </summary>
    function AddSeparator: TMenuItem;
    /// <summary>
    ///   메뉴 한 줄을 <b>컨트롤 자리</b>로 추가합니다(예: 글꼴 콤보).
    ///   자세한 계약은 <see cref="TMenuItem.Control"/> 참조.
    /// </summary>
    /// <param name="AControl">그 자리에 놓을 컨트롤. 수명은 원래 Owner 가 갖습니다.</param>
    /// <param name="AHeight">
    ///   줄 높이(96DPI 논리값). <b>0 이면 컨트롤 자신의 높이 + 여백 2px</b> — 대개 이쪽이 맞다.
    ///   주의: 컨트롤이 필요로 하는 높이보다 작게 주면 그만큼 눌려 <b>잘린다</b>(예: 슬라이더의
    ///   썸은 14px + 포커스 링이라 24 미만이면 위아래가 잘린다).
    /// </param>
    /// <returns>추가된 항목.</returns>
    function AddControl(AControl: TControl; AHeight: Integer = 0): TMenuItem;
    /// <summary>
    ///   서브메뉴가 있는 아이템을 추가합니다. 반환된 아이템에 자식을 추가하세요.
    /// </summary>
    function AddSubmenu(const ACaption: string; const ALangKey: string = ''): TMenuItem;
    /// <summary>
    ///   메뉴 <b>위쪽 툴바 줄</b>에 아이콘 버튼을 추가합니다(잘라내기·복사·붙여넣기처럼
    ///   자주 쓰는 명령을 한 줄로 모으는 최신 컨텍스트 메뉴 형태).
    ///   툴바 항목이 하나도 없으면 줄 자체가 나오지 않습니다.
    /// </summary>
    /// <param name="AIconName">SVG 아이콘 레지스트리 이름. 등록되지 않은 이름이면 그려지지 않습니다.</param>
    /// <param name="AHint">버튼 힌트. 캡션을 비워 두면 아이콘만 보이므로 여기에 무엇인지 적습니다.</param>
    /// <param name="ACaption">
    ///   아이콘 <b>아래</b>에 표시할 글자. 비워 두면(기본) 아이콘만 있는 낮은 줄이 됩니다.
    ///   주의: 한 항목이라도 캡션이 있으면 <b>줄 전체</b>가 아이콘+글자 형태(높은 줄)가 됩니다 —
    ///   같은 줄에서 어떤 칸은 크고 어떤 칸은 작으면 줄이 어그러집니다.
    /// </param>
    function AddToolItem(const AIconName, AHint: string; AOnClick: TMenuClickEvent = nil;
      const ACaption: string = ''): TMenuItem;
    /// <summary>
    ///   위쪽 툴바 줄에 <b>세로 구분선</b>을 추가합니다(무리를 가를 때). 클릭 대상이 아닙니다.
    /// </summary>
    function AddToolSeparator: TMenuItem;
    /// <summary>
    ///   모든 아이템을 제거합니다(툴바 줄 포함).
    /// </summary>
    procedure Clear;
    /// <summary>델파이의 <c>AutoHotkeys</c>. 간직만 한다 — 이 메뉴는 단축 글자를 스스로 매기지 않는다.</summary>
    property AutoHotkeys: TMenuAutoFlag read FAutoHotkeys write FAutoHotkeys;
    /// <summary>델파이의 도움말 번호. 간직만 한다 — 도움말은 번호가 아니라 이름으로 찾는다.</summary>
    property HelpContext: THelpContext read FHelpContext write FHelpContext;

    /// <summary>
    ///   팝업 메뉴를 화면 좌표에 표시합니다.
    /// </summary>
    procedure Popup(AX, AY: Integer);
    /// <summary>
    ///   컨트롤의 컨텍스트 메뉴로 띄운다(<see cref="IControlContextMenu"/> — SC 컨트롤의 <c>PopupMenu</c> 가 부른다).
    /// </summary>
    /// <returns><see cref="AutoPopup"/> 이 꺼져 있으면 False — 띄우지 않는다.</returns>
    function PopupContext(AControl: TControl; const AScreenPt: TPoint): Boolean;
    /// <summary>메뉴를 띄운 컴포넌트(델파이) — 컨트롤의 <c>PopupMenu</c> 로 뜨면 그 컨트롤. OnPopup 과 항목의 처리기에서 읽습니다.</summary>
    property PopupComponent: TComponent read FPopupComponent write SetPopupComponent;

    /// <summary>
    ///   <c>Name</c> 으로 항목을 <b>자손까지 재귀로</b> 찾습니다. <c>Items</c> 를 먼저 보고,
    ///   없으면 위쪽 툴바 줄(<c>ToolbarItems</c>)까지 찾습니다.
    /// </summary>
    /// <param name="AName">찾을 항목의 <c>Name</c> 값. 대소문자를 가리지 않습니다.</param>
    /// <returns>일치하는 항목. 없으면 <c>nil</c>.</returns>
    /// <remarks>
    ///   주의: 메뉴 항목은 컴포넌트가 아니라 컬렉션 항목이라 폼의 필드로 잡히지 않습니다 —
    ///   VCL <c>TPopupMenu</c> 를 쓰던 코드를 옮길 때 이것으로 한 번 묶어 두십시오.
    /// </remarks>
    function FindByName(const AName: string): TMenuItem;
  published
    /// <summary>
    ///   메뉴 항목. 폼 디자이너의 컬렉션 에디터에서 단계별로 편집할 수 있고
    ///   <c>.dfm</c> 으로 저장·복원됩니다.
    /// </summary>
    property Items: TMenuItems read FItems write SetItems stored IsItemsStored;

    /// <summary>
    ///   메뉴 위쪽 툴바 줄의 항목들(잘라내기·복사처럼 자주 쓰는 명령을 한 줄로 모으는
    ///   최신 컨텍스트 메뉴 형태). 코드로는 <see cref="AddToolItem"/> 로 채웁니다.
    /// </summary>
    property ToolbarItems: TMenuItems read FToolbarItems write SetToolbarItems stored IsToolbarItemsStored;

    /// <summary>
    ///   항목의 <c>ImageIndex</c> 가 가리키는 이미지 리스트 — 델파이 <c>TPopupMenu.Images</c> 대응. 하위 메뉴의 항목도
    ///   이것을 쓴다.
    /// </summary>
    property Images: TImageList read FImages write SetImages;

    /// <summary>
    ///   컨트롤의 <c>PopupMenu</c> 로 걸었을 때 오른쪽 단추(와 Shift+F10·메뉴 글쇠)로 열리는가. 끄면 <see cref="Popup"/> 을
    ///   불러야만 뜬다.
    /// </summary>
    property AutoPopup: Boolean read FAutoPopup write FAutoPopup default True;

    /// <summary>
    ///   컨트롤의 <c>PopupMenu</c> 로 뜰 때 그 컨트롤의 기본 메뉴 항목(그리드의 복사·정렬, 로그 뷰의 지우기 …)도 함께 보일지.
    ///   <c>dmNone</c>(기본)이면 이 메뉴의 항목만 뜬다. 기본 항목은 뜰 때마다 더했다가 닫히면 뺀다 — <c>Items</c> 에 남지 않는다.
    /// </summary>
    property DefaultItems: TDefaultMenuItems read FDefaultItems write FDefaultItems default dmNone;

    /// <summary>
    ///   <see cref="Popup"/> 이 받은 점이 메뉴의 어디인지 — <c>paLeft</c>(기본) 왼쪽 끝, <c>paRight</c> 오른쪽 끝,
    ///   <c>paCenter</c> 가운데. 화면을 벗어나면 안으로 민다.
    /// </summary>
    property Alignment: TPopupAlignment read FAlignment write FAlignment default paLeft;

    /// <summary>True 면 <c>OnDrawItem</c> 이 걸린 항목을 앱이 그린다(하위 메뉴까지). 걸리지 않은 항목은 그대로다.</summary>
    property OwnerDraw: Boolean read FOwnerDraw write FOwnerDraw default False;

    /// <summary>팝업이 표시되기 직전 발생합니다. 디자이너에서 붙일 수 있습니다.</summary>
    property OnPopup: TNotifyEvent read FOnPopup write FOnPopup;
  end;

  /// <summary>
  ///   Vcl.Bar 메뉴바
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TMenuBar = class(TCustomControl, IAccessibleControl)
  private
    FItems: TMenuItems;
    FImages: TImageList;
    FOwnerDraw: Boolean;
    FKeyboardActivation: Boolean;
    FShortCutKeys: Boolean;
    FHotIndex: Integer;
    FLayoutDirtyMenu: Boolean;
    FAutoHotkeys: TMenuAutoFlag;
    FMaxWidth: Integer;
    /// <summary>폭이 모자라 숨긴 첫 최상위 항목의 인덱스. 숨긴 것이 없으면 -1.</summary>
    FOverflowFrom: Integer;
    /// <summary>「»」 단추 자리. 숨긴 것이 없으면 빈 사각형.</summary>
    FOverflowBounds: TRect;
    FOverflowHot: Boolean;
    /// <summary>「»」 팝업에 띄울 목록 — 숨긴 메뉴의 이름들. 열 때마다 다시 채운다.</summary>
    FOverflowItems: TMenuItems;
    FNextOpenIndex: Integer;
    FOpenIndex: Integer;
    FShowFocusRect: Boolean;
    FTrackingMenu: Boolean;
    /// <summary>열린 메뉴가 닫히면 메뉴바 강조(키보드 모드)로 돌아간다 — 맨 위 팝업에서 Esc 를 눌렀다.</summary>
    FReturnToBar: Boolean;
    FKeyboardMode: Boolean;

    procedure DoItemLayout;
    procedure SetImages(AValue: TImageList);
    procedure SetMaxWidth(AValue: Integer);
    procedure SetOwnerDraw(AValue: Boolean);
    { 맨 위 항목의 폭 }
    function  BarItemWidth(AIndex: Integer): Integer;
    procedure SetMenuItems(AValue: TMenuItems);
    /// <summary>「»」 를 눌렀다 — 숨긴 메뉴의 이름을 늘어놓고, 고른 것을 「»」 아래에 연다.</summary>
    procedure ShowOverflow;
    procedure SetShowFocusRect(AValue: Boolean);
    function  FindItemAt(AX, AY: Integer): Integer;
    /// <summary>
    ///   메뉴를 연다. <c>ABarMode</c> 면 팝업 없이 메뉴바만 강조한 키보드 모드로 시작한다(F10·Alt 단독).
    /// </summary>
    procedure OpenMenu(AIndex: Integer; ABarMode: Boolean = False);
    /// <summary>
    ///   메뉴바 키보드 모드 — 팝업 없이 항목을 강조하고 키를 읽는다. 열 항목의 번호를 돌려주고, 메뉴를 나가면 -1.
    /// </summary>
    /// <remarks>
    ///   주의: 메뉴바는 키보드 포커스를 받지 않으므로(누름이 포커스를 남긴다) 팝업 루프처럼 스레드의 키 메시지를 직접
    ///   꺼내 읽고 버린다 — 포커스 컨트롤에 글자가 들어가지 않는다. 마우스 단추를 누르면 그 메시지를 남겨 두고
    ///   나간다 — 누른 자리가 평소대로 처리한다.
    /// </remarks>
    function  TrackBarKeys(AIndex: Integer): Integer;
    /// <summary>TrackBarKeys 의 키 읽기 — 열 항목의 번호, 나가면 -1.</summary>
    function  ReadBarKeys: Integer;
    /// <summary>키보드 강조를 옮긴다 — 강조 항목만 hot 으로 칠한다.</summary>
    procedure SetKeyboardHot(AIndex: Integer);
    /// <summary>
    ///   강조 항목을 바꾼다. 마우스 이동뿐 아니라 <b>키보드 탐색</b>으로도 옮겨지므로,
    ///   대입 지점이 흩어지지 않도록 여기로 모은다(전환 시작도 여기서 한 번만 한다).
    /// </summary>
    procedure SetHotIndex(AValue: Integer);
    procedure NotifyLongHint;

    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CMSCUIAExpand(var AMsg: TMessage); message CM_SCUIA_EXPAND;

    /// <summary>
    ///   <c>Alt+글자</c> 로 최상위 메뉴를 연다. VCL 이 Alt 조합을 <c>CM_DIALOGCHAR</c> 로
    ///   폼 아래 컨트롤에 뿌려 주므로 후킹이 필요 없다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>이것이 없으면 캡션의 <c>&amp;</c> 는 밑줄만 그리는 거짓 약속이 된다.</b>
    ///   <c>KeyDown</c> 의 니모닉 매칭은 메뉴바가 <b>이미 키보드 포커스를 가진 뒤</b>에만
    ///   돌아서, 순수 <c>Alt+글자</c> 로는 아무 일도 일어나지 않는다.
    ///   <para><see cref="TRibbon"/> 이 키팁에 쓰는 것과 같은 경로다.</para>
    /// </remarks>
    procedure CMDialogChar(var AMsg: TCMDialogChar); message CM_DIALOGCHAR;
    procedure CMKeyActivate(var AMsg: TMessage); message CM_SCMENUBAR_KEYACTIVATE;
    function  IsItemsStored: Boolean;
  protected
    function  FollowsFormFont: Boolean; override;
    /// <summary>디자인 중 그 점의 메뉴.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    procedure ApplyLanguage; override;
  public
    { a click on it leaves the focus where it was (Windows' menus): F10 and Alt still bring the keys here }
    function FocusOnClick: Boolean; override;
    function GivesCommands: Boolean; override;
  protected
    /// <summary>포커스가 들어오면(F10·Alt 이후, 코드로 준 포커스) 첫 항목을 키보드 커서로 잡는다.</summary>
    /// <remarks>
    ///   주의: <c>FHotIndex</c> 가 -1 로 시작하므로 이것이 없으면 <c>KeyDown</c> 의 ←→ 가
    ///   <b>곧바로 Exit</b> 한다 — 탭으로 들어와도 화살표가 아무 일도 하지 않는다.
    ///   자매인 <c>TToolBar</c> 도 <c>DoEnter</c> 에서 <c>MoveKeyFocus(0)</c> 한다.
    /// </remarks>
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure ThemeChanged; override;
    function  WantKeyDlgCode: Word; override;

    // IAccessibleControl — UIA(메뉴바: urMenuBar + 최상위 항목 urMenuItem Invoke/ExpandCollapse) 노출.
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
    /// <summary>AIndex 번째 메뉴를 펼친다(눌렀을 때와 같다). 닫힐 때까지 돌아오지 않는다 — 메뉴의 메시지 루프가 돈다.</summary>
    procedure DropDown(AIndex: Integer);


    /// <summary>
    ///   메뉴 항목을 추가합니다. 반환된 TMenuItem에 자식을 추가하세요.
    /// </summary>
    function AddMenu(const ACaption: string; const ALangKey: string = ''): TMenuItem;
    /// <summary>
    ///   모든 메뉴를 제거합니다.
    /// </summary>
    procedure Clear;
    /// <summary>델파이의 <c>AutoHotkeys</c>. 간직만 한다 — 이 메뉴는 단축 글자를 스스로 매기지 않는다.</summary>
    property AutoHotkeys: TMenuAutoFlag read FAutoHotkeys write FAutoHotkeys;
    /// <summary>
    ///   이름으로 메뉴 아이템을 재귀 검색합니다.
    /// </summary>
    function FindByName(const AName: string): TMenuItem;
    /// <summary>
    ///   키보드 모드로 메뉴바를 활성화합니다. 첫 번째 항목을 선택하고 포커스를 가져옵니다.
    /// </summary>
    procedure ActivateKeyboard;
    /// <summary>
    ///   현재 열린 메뉴를 기준으로 ADelta(±1) 방향의 인접 메뉴를 FNextOpenIndex에 예약합니다.
    /// </summary>
    procedure OpenAdjacent(ADelta: Integer);
    /// <summary>
    ///   열린 메뉴가 닫히면 메뉴바 강조로 돌아가게 한다. 맨 위 팝업의 Esc 가 부른다.
    /// </summary>
    procedure ReturnToBar;
    /// <summary>
    ///   팝업 없이 메뉴바만 강조한 키보드 모드(F10·Alt 단독, 맨 위 팝업의 Esc 뒤)인가.
    /// </summary>
    function KeyboardMode: Boolean;
    /// <summary>키보드 모드에서 강조한 최상위 항목, 아니면 nil(시험·진단용).</summary>
    function KeyboardHotItem: TMenuItem;
    /// <summary>
    ///   항목 배치를 다시 계산하도록 표시하고 재도장합니다. 외부에서 최상위 항목의 Visible/
    ///   순서/개수를 바꾼 뒤(예: 문서 유무에 따른 '파일' 메뉴 스위칭) 호출해 숨긴 항목의 슬롯이
    ///   접히고 위치가 재계산되게 합니다. Invalidate 만으로는 재배치되지 않습니다.
    /// </summary>
    procedure InvalidateLayout;
    /// <summary>글꼴·배율이 바뀌면 항목 폭을 다시 잰다(MetricsChanged 주석 참조).</summary>
    procedure MetricsChanged; override;
    /// <summary>
    ///   메뉴바가 차지할 수 있는 최대 폭(픽셀). <c>0</c> 이면 제한 없음(기본).
    /// </summary>
    /// <remarks>
    ///   주의: <b>창이 좁아 메뉴가 다 들어가지 않으면 뒤쪽 메뉴를 숨기고 끝에 「»」 를 세운다</b> — 캡션바의 메뉴가
    ///   오른쪽 단추 밑으로 잘리지 않게. 「»」 를 누르면 숨긴 메뉴가 나열되고, 고른 메뉴가
    ///   「»」 아래에 열린다. Alt+글자로 숨긴 메뉴를 열 때도 「»」 아래에 열린다.
    ///   <para>주의: 폭이 내용에 맞춰 스스로 줄어드는 것은 그대로다 — 이 값은 <b>위쪽 한도</b>일 뿐이다.
    ///   캡션바 안의 메뉴바는 <c>TMainForm.CenterMenuBar</c> 가 캡션바 크기가 바뀔 때마다 세운다.</para>
    ///   <para>주의: 오른쪽 정렬 항목(<c>RightAligned</c>)이 있는 바에는 적용하지 않는다 — 그 바는 폭을 바깥이 정한다.</para>
    /// </remarks>
    property MaxWidth: Integer read FMaxWidth write SetMaxWidth;
  published
    /// <summary>
    ///   메뉴바의 최상위 항목. 폼 디자이너의 컬렉션 에디터에서 단계별로 편집할 수 있고
    ///   <c>.dfm</c> 으로 저장·복원됩니다.
    /// </summary>
    property Items: TMenuItems read FItems write SetMenuItems stored IsItemsStored;

    /// <summary>
    ///   펼친 메뉴의 항목이 <c>ImageIndex</c> 로 쓰는 이미지 리스트 — 델파이 <c>TMainMenu.Images</c> 대응.
    /// </summary>
    /// <remarks>주의: 메뉴바에 놓인 맨 위 항목 자신에는 그림을 그리지 않는다 — 펼친 메뉴의 항목만이다.</remarks>
    property Images: TImageList read FImages write SetImages;

    /// <summary>True 면 <c>OnDrawItem</c> 이 걸린 항목을 앱이 그린다(하위 메뉴까지). 걸리지 않은 항목은 그대로다.</summary>
    property OwnerDraw: Boolean read FOwnerDraw write SetOwnerDraw default False;

    /// <summary>
    ///   Alt(혼자 눌렀다 뗌)·F10 으로 이 메뉴바를 열지. 기본 True.
    /// </summary>
    /// <remarks>
    ///   <para>이 메뉴바가 놓인 폼이 활성일 때만 듣는다. 폼에 더 할 일은 없다 — 스레드 메시지 훅
    ///   (<see cref="TMenuKeys"/>)이 받는다. Alt+글자(<c>&amp;F</c>)는 이 값과 무관하게 늘 된다(<c>CM_DIALOGCHAR</c>).</para>
    ///   <para>주의: 끄면 Alt·F10 은 윈도우 기본 동작(시스템 메뉴)으로 간다.</para>
    /// </remarks>
    property KeyboardActivation: Boolean read FKeyboardActivation write FKeyboardActivation default True;

    /// <summary>
    ///   항목의 <c>Shortcut</c> 문자열(<c>'Ctrl+S'</c>)을 실제 단축키로 쓸지. 기본 True.
    /// </summary>
    /// <remarks>
    ///   <para>폼이 활성일 때 그 키를 누르면 항목의 클릭 처리기를 부르고 키를 삼킨다.
    ///   <c>Action</c> 이나 명령(<c>CommandName</c>)이 걸린 항목은 여기서 다루지 않는다 — 그쪽 단축키는
    ///   <c>TActionList</c>·명령 매니저가 처리한다.</para>
    ///   <para>순서는 VCL <c>TCustomWinForm.IsShortCut</c> 과 같다: 폼 <c>OnShortCut</c>(Handled 면 끝) → 메뉴 항목 →
    ///   <c>TActionList</c>·명령 매니저. 눌러도 실행될 것이 없는 항목(처리기 없음)은 고르지 않고 키를 흘린다.</para>
    ///   <para>주의: 같은 키를 가진 항목이 여럿이면 앞의 것 하나만 실행된다. 같은 키를 <c>TActionList</c> 에도 걸면
    ///   메뉴 항목이 먼저다(VCL 메인 메뉴와 같다).</para>
    /// </remarks>
    property ShortCutKeys: Boolean read FShortCutKeys write FShortCutKeys default True;

    /// <summary>
    ///   키보드 포커스가 놓인 항목을 <b>점선으로 표시할지</b>. 기본 <c>False</c>.
    /// </summary>
    /// <remarks>
    ///   주의: <b>기본이 꺼짐이다</b>. 메뉴 항목은 마우스를 올리면 이미
    ///   배경이 밝아져 어디를 가리키는지 보이는데, 그 위에 점선까지 얹으면
    ///   <b>메뉴를 한 번 쓴 뒤로 계속 남아</b> 지저분해 보인다.
    ///   <para>키보드만으로 쓰는 화면에서는 켜십시오.</para>
    /// </remarks>
    property ShowFocusRect: Boolean read FShowFocusRect write SetShowFocusRect default False;

    property Align;
    property Anchors;
    property Visible;
    property Color;
  end;

  /// <summary>
  ///   폼에 놓인 SC 메뉴에 키보드를 잇는다 — Alt·F10 으로 <see cref="TMenuBar"/> 를 열고, 메뉴 항목의
  ///   <c>Shortcut</c> 을 실제 단축키로 실행한다.
  /// </summary>
  /// <remarks>
  ///   <para>스레드 메시지 훅(<c>WH_GETMESSAGE</c>) 하나가 키 메시지를 보고 <see cref="Route"/> 로 판정한다. 메뉴바·팝업
  ///   메뉴가 실행 중에 하나라도 살아 있으면 걸리고, 모두 사라지면 풀린다(디자인 중에는 걸지 않는다).</para>
  ///   <para>대상: 키가 온 창의 최상위 폼에 놓인 메뉴바(<see cref="TMenuBar.KeyboardActivation"/>·
  ///   <see cref="TMenuBar.ShortCutKeys"/>)와, 포커스 컨트롤 또는 그 조상의 <c>PopupMenu</c> 에 걸린 팝업 메뉴.</para>
  ///   <para>주의: 메뉴를 열거나 항목을 실행하는 일은 훅 안에서 하지 않고 미룬다(메뉴바는 메시지, 항목은
  ///   <c>TThread.ForceQueue</c>) — 둘 다 모달 루프나 대화상자를 띄울 수 있어서다.</para>
  ///   <para>주의: SC 팝업이 열려 있는 동안은 아무것도 하지 않는다 — 키는 팝업의 루프가 받는다.</para>
  /// </remarks>
  TMenuKeys = class abstract
  public
    /// <summary>키·마우스 메시지 하나를 판정한다. True 면 그 메시지를 삼켜야 한다.</summary>
    /// <remarks>메시지 훅이 부른다. 시험이 키를 흉내 내도록 공개한다.</remarks>
    class function Route(const AMsg: TMsg): Boolean; static;
    /// <summary>폼 <paramref name="AForm"/>·포커스 창 <paramref name="AFocus"/> 기준으로 단축키에 걸린 항목. 없으면 nil.</summary>
    class function FindShortcutItem(AForm: TCustomWinForm; AFocus: HWND; AShortCut: TShortCut): TMenuItem; static;
    /// <summary>폼에서 Alt·F10 으로 열 메뉴바. 없으면 nil.</summary>
    class function FindKeyboardBar(AForm: TCustomWinForm): TMenuBar; static;
    /// <summary>메시지 훅이 지금 걸려 있는지.</summary>
    class function HookInstalled: Boolean; static;
  end;

{ ---- 드로잉 프로시저 ---- }

/// <summary>툴바 항목 상태(호버·눌림·비활성)에 맞는 글자색을 테마에서 고릅니다.</summary>
/// <param name="AState">항목의 현재 렌더 상태.</param>
/// <returns>그 상태에서 쓸 글자색.</returns>
function BarTextColor(AState: TBarItemStates): TColor;
/// <summary>메뉴 항목 상태에 맞는 글자색을 테마에서 고릅니다.</summary>
/// <param name="AState">항목의 현재 렌더 상태.</param>
/// <returns>그 상태에서 쓸 글자색.</returns>
/// <remarks>주의: 툴바와 팝업 메뉴는 배경이 달라 색 규칙도 다릅니다 — 섞어 쓰지 마십시오.</remarks>
function BarMenuTextColor(AState: TBarItemStates): TColor;

type
  /// <summary>
  ///   메뉴/툴바 렌더러. 인스턴스를 만들지 않는다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>TD2DCanvas</c> 의 class helper 로 만들지 않는다. 델파이는 한 타입에 대해
  ///   <b>스코프에 헬퍼를 하나만</b> 인정하므로, 다른 헬퍼(<c>Vcl.HtmlText</c> 의 HTML 렌더)를 쓰는
  ///   유닛에서 이쪽을 같이 부르면 나중에 uses 된 쪽이 이기고 진 쪽 메서드가 아예 안 보인다
  ///   (<c>E2003 Undeclared identifier</c>). 정적 클래스라 그 제약이 없다.
  ///
  ///   호출자가 <c>TToolItem</c>(컬렉션 항목) · <c>TMenuBar</c>(컨트롤) ·
  ///   <c>TPopupWindow</c>(폼)로 공통 조상이 없어, 특정 클래스의 메서드로는 둘 수 없다.
  /// </remarks>
  TBarRenderer = class
  public
    /// <summary>툴바 구분선(세로 막대 또는 가로 선)을 그린다.</summary>
    /// <param name="AColor">구분선 색. 호출측이 ::separator 오버레이를 미리 해석해 넘긴다
    ///   (기본값은 호출측의 <c>Theme('text.secondary')</c> 폴백과 같다).</param>
    class procedure DrawSeparator(AD2D: TD2DCanvas; const ARect: TRect; AVertical: Boolean; AColor: TColor); static;
    /// <summary>메뉴바 항목 한 칸을 그린다.</summary>
    /// <param name="AHoverAlpha">
    ///   호버 세기(0~1). 상태 전환 진행률을 넘기면 배경이 서서히 차오르고 빠진다.
    ///   주의: 생략(음수)하면 <c>bisHot</c> 유무로 즉시 켜고 끈다.
    /// </param>
    class procedure DrawMenuBarItem(AD2D: TD2DCanvas; const ARect: TRect;
      AState: TBarItemStates; const ACaption: string; AHoverAlpha: Single = -1); static;
    /// <summary>팝업 메뉴 배경(거터 포함)을 그린다.</summary>
    class procedure DrawMenuBg(AD2D: TD2DCanvas; const ARect: TRect); static;
    /// <summary>
    ///   팝업 메뉴의 <b>호버 배경색</b>. 항목 줄과 위쪽 툴바 줄이 <b>같은 색</b>을 써야
    ///   같은 메뉴 안에서 강조가 두 가지로 보이지 않으므로, 값을 여기 한 곳에만 둡니다.
    /// </summary>
    class function MenuHoverColor: TColor; static;
    /// <summary>
    ///   팝업 메뉴 항목 한 줄(체크/아이콘/캡션/단축키/서브메뉴 화살표)을 그린다.
    ///   <c>ASubCaption</c> 이 있으면 두 줄로 그린다.
    /// </summary>
    /// <param name="AHoverAlpha">
    ///   호버 세기(0~1). 넘기면 <c>bisHot</c> 대신 이 값으로 배경을 판정하므로, 마우스가
    ///   이미 빠져나가 상태가 지워진 항목도 빠지는 동안 계속 그려진다.
    ///   주의: 생략(음수)하면 <c>bisHot</c> 유무로 즉시 켜고 끈다.
    /// </param>
    /// <remarks>
    ///   주의: <c>ASubCaption</c> 은 <b>기본값이 있는 마지막 인자</b>다 — 기존 호출부는 그대로
    ///   한 줄로 그려진다. 높이는 부르는 쪽이 <c>ARect</c> 로 정해 넘긴다.
    /// </remarks>
    class procedure DrawMenuItem(AD2D: TD2DCanvas; const ARect: TRect; AState: TBarItemStates;
      const ACaption, AShortcut: string; AHasSubmenu, AIsSeparator: Boolean;
      AShortcutWidth: Integer = 0; APPI: Integer = 96; AHoverAlpha: Single = -1;
      const ASubCaption: string = ''); static;
  end;

/// <summary>
///   단축키 문자열의 mkdocs 스타일 키 캡 그룹 너비를 측정합니다.
/// </summary>
function MeasureKbdShortcut(AFont: TFont; const AShortcut: string; APPI: Integer = 0; AZoom: Single = 1): Integer;

/// <summary>
///   메뉴 아이템 목록에서 액셀러레이터(&)가 없는 항목에 자동으로 부여합니다. 형제 항목 간
///   중복을 피하며, 캡션에 사용 가능한 영숫자가 있으면 그 앞에 &를 삽입(밑줄)하고, 없으면
///   (예: 한글 전용) "(&X)" 형태로 뒤에 덧붙입니다. 이미 액셀러레이터가 있거나 명령/언어키
///   기반 캡션(자체 관리)은 건너뜁니다. 팝업 표시 직전 전역으로 호출되어 모든 메뉴 항목이
///   기본적으로 액셀러레이터를 갖게 합니다.
/// </summary>
procedure AssignMenuAccelerators(AItems: TMenuItems);

/// <summary>람다를 <c>TToolItem.OnUpdate</c> 에 걸 <c>TNotifyEvent</c> 로 바꾼다 — 람다는 항목을 타입 그대로 받는다.</summary>
/// <param name="AOwner">람다를 쥔 어댑터의 주인 — 보통 툴바. 주인이 해제될 때 람다도 풀린다.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TToolUpdateEvent): TNotifyEvent; overload;
/// <summary>람다를 <c>TMenuItem.OnUpdate</c> 에 걸 <c>TNotifyEvent</c> 로 바꾼다 — 람다는 항목을 타입 그대로 받는다.</summary>
/// <param name="AOwner">람다를 쥔 어댑터의 주인 — 보통 메뉴(팝업·메뉴바)나 폼. 주인이 해제될 때 람다도 풀린다.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TMenuUpdateEvent): TNotifyEvent; overload;

var
  /// <summary>
  ///   현재 키보드 네비게이션 중인 메뉴바. 팝업이 인접 메뉴 전환에 사용합니다.
  /// </summary>
  GActiveMenuBar: TMenuBar;

resourcestring
  SBarCommandNotFoundMenuItemSkippedFormat = '명령 "%s" 를 찾지 못해 메뉴 항목을 만들지 않았습니다';

var
  /// <summary>컨트롤의 기본 메뉴 항목을 메뉴에 더하는 갈고리(<c>Vcl.ControlCommands</c>). 돌려준 것은 항목이 사라진 뒤 해제한다.</summary>
  DefaultMenuFiller: function(AControl: TControl; AMenu: TPopupMenu; const ASpot: TPoint): TObject;

implementation

{$REGION 'uses'}
uses
  Vcl.ShortCuts,
  Vcl.Bar.Popup,
  Vcl.Color,
  Vcl.ColorButton,
  Vcl.FontComboBox,
  Vcl.FontStyleGroup,
  Vcl.HtmlText,   { HtmlTextToPlain — 힌트 태그를 걷어 접근성 이름으로 }
  System.Lang,
  System.Log,
  System.Utils;
{$ENDREGION}

type
  { 람다 하나를 쥐고 항목 갱신 이벤트(TNotifyEvent)로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제).
    Sender 는 OnUpdate 를 쏜 항목 자신이다. }
  TBarUpdateAdapter = class(TComponent)
  public
    ToolProc: TToolUpdateEvent;
    MenuProc: TMenuUpdateEvent;
    procedure Tool(Sender: TObject);
    procedure Menu(Sender: TObject);
  end;

{ 주의: 부르는 동안 지역 변수로 붙잡는다 — 람다가 주인을 해제해 어댑터가 함께 사라져도 도는 클로저는 산다. }

procedure TBarUpdateAdapter.Tool(Sender: TObject);
begin
  var LProc := ToolProc;
  LProc(Sender as TToolItem);
end;

procedure TBarUpdateAdapter.Menu(Sender: TObject);
begin
  var LProc := MenuProc;
  LProc(Sender as TMenuItem);
end;

function MapEvent(AOwner: TComponent; const AProc: TToolUpdateEvent): TNotifyEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TBarUpdateAdapter.Create(AOwner);
    LAdapter.ToolProc := AProc;
    Result := LAdapter.Tool;
  end;
end;

function MapEvent(AOwner: TComponent; const AProc: TMenuUpdateEvent): TNotifyEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TBarUpdateAdapter.Create(AOwner);
    LAdapter.MenuProc := AProc;
    Result := LAdapter.Menu;
  end;
end;

type
  { 주의: <c>TIdleEvent</c> 는 <b>메서드 포인터</b>라 평범한 프로시저를 대입할 수 없다 —
    전역 훅을 담을 작은 객체를 둔다. }
  TBarIdleHook = class
  public
    procedure Idle(ASender: TObject; var ADone: Boolean);
  end;

var
  { 주의: 유휴 갱신은 <b>전역 훅 하나</b>가 맡는다(TToolBar.HookIdle 의 설명 참조). }
  GIdleBars: TList<TToolBar> = nil;
  GIdleHook: TBarIdleHook = nil;
  GPrevIdle: TIdleEvent = nil;
  GIdleHooked: Boolean = False;

{$REGION 'TMenuKeys'}

type
  { <c>TCustomWinForm.OnShortCut</c> 은 protected 다 — 파생 선언으로 읽는다. }
  TMenuKeyFormAccess = class(TCustomWinForm);

var
  GMenuKeyHook: HHOOK = 0;
  GMenuKeyBars: TList<TMenuBar> = nil;
  GMenuKeyPopups: TList<TPopupMenu> = nil;
  { Alt 를 혼자 눌렀는지 — 다른 키·마우스가 끼면 풀린다. }
  GMenuKeyAltArmed: Boolean = False;
  { 메뉴바 키보드 모드를 나가게 한 키(F10·Alt) — 그 키의 남은 메시지(자동반복·뗌)를 라우터가 다시 메뉴 켜기로 보거나
    창에 보내지 않게(Alt 뗌이 DefWindowProc 의 시스템 메뉴로 가지 않게) 뗄 때까지 삼킨다. }
  GMenuBarExitKey: Word = 0;

  { 훅이 본 마지막 키 — 같은 메시지가 앱의 메시지 처리로 다시 와도 두 번 판정하지 않는다. }
  GMenuKeySeen: TMsg;

type
  { 주의: 메시지 훅만으로는 모자란다 — 같은 스레드에 나중에 걸린 WH_GETMESSAGE 훅이 CallNextHookEx 를 부르지 않으면
    앞서 건 우리 훅은 다시 불리지 않는다(화면 캡처 오버레이 DLL 이 든 앱에서는 시작 직후 끊긴다). 그래서 앱의 메시지
    처리(TApplicationEvents.OnMessage)에도 걸어 두고, 훅이 이미 본 키는 건너뛴다. }
  TMenuKeyAppHook = class(Vcl.Base.Forms.TApplicationEvents)
  private
    procedure KeyMessage(var AMsg: Win32.UI.WindowsAndMessaging.MSG; var AHandled: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
  end;

var
  GMenuKeyAppHook: TMenuKeyAppHook = nil;

constructor TMenuKeyAppHook.Create(AOwner: TComponent);
begin
  inherited;
  OnMessage := KeyMessage;
end;

procedure TMenuKeyAppHook.KeyMessage(var AMsg: Win32.UI.WindowsAndMessaging.MSG; var AHandled: Boolean);
begin
  if (AMsg.message < WM_KEYFIRST) or (AMsg.message > WM_KEYLAST) then
  begin
    Exit;
  end;

  if (AMsg.message = GMenuKeySeen.message) and (AMsg.wParam = GMenuKeySeen.wParam) and (AMsg.time = GMenuKeySeen.time) then
  begin
    GMenuKeySeen.message := WM_NULL;
    Exit;
  end;

  if TMenuKeys.Route(TMsg(AMsg)) then
  begin
    AHandled := True;
  end;
end;

function MenuKeyGetMsgProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  { 주의: PM_REMOVE 일 때만 본다 — PM_NOREMOVE 로 엿본 메시지를 판정하면 같은 키를 두 번 처리한다. }
  if (ACode = HC_ACTION) and (AWParam = PM_REMOVE) then
  begin
    try
      var LMsg := PMsg(ALParam);
      if (LMsg^.message >= WM_KEYFIRST) and (LMsg^.message <= WM_KEYLAST) then
      begin
        GMenuKeySeen := LMsg^;
      end;

      if TMenuKeys.Route(LMsg^) then
      begin
        LMsg^.message := WM_NULL;
      end;
    except
      { 주의: 훅 밖으로 예외를 내보내지 않는다 — 메시지 루프 바깥(OS) 프레임을 지난다. }
    end;
  end;

  Result := CallNextHookEx(GMenuKeyHook, ACode, AWParam, ALParam);
end;

procedure MenuKeyUpdateHook;
begin
  var LWant := ((GMenuKeyBars <> nil) and (GMenuKeyBars.Count > 0))
    or ((GMenuKeyPopups <> nil) and (GMenuKeyPopups.Count > 0));

  if LWant and (GMenuKeyHook = 0) and (GetCurrentThreadId = MainThreadID) then
  begin
    GMenuKeyHook := SetWindowsHookEx(WH_GETMESSAGE, @MenuKeyGetMsgProc, 0, GetCurrentThreadId);
  end
  else
  begin
    if not LWant and (GMenuKeyHook <> 0) then
    begin
      UnhookWindowsHookEx(GMenuKeyHook);
      GMenuKeyHook := 0;
    end;
  end;

  if LWant and (GMenuKeyAppHook = nil) and (GetCurrentThreadId = MainThreadID) then
  begin
    GMenuKeyAppHook := TMenuKeyAppHook.Create(nil);
  end
  else
  if not LWant then
  begin
    FreeAndNil(GMenuKeyAppHook);
  end;
end;

procedure MenuKeyAddBar(ABar: TMenuBar);
begin
  if csDesigning in ABar.ComponentState then
  begin
    Exit;
  end;

  if GMenuKeyBars = nil then
  begin
    GMenuKeyBars := TList<TMenuBar>.Create;
  end;

  GMenuKeyBars.Add(ABar);
  MenuKeyUpdateHook;
end;

procedure MenuKeyRemoveBar(ABar: TMenuBar);
begin
  if GMenuKeyBars <> nil then
  begin
    GMenuKeyBars.Remove(ABar);
  end;

  MenuKeyUpdateHook;
end;

procedure MenuKeyAddPopup(APopup: TPopupMenu);
begin
  if csDesigning in APopup.ComponentState then
  begin
    Exit;
  end;

  if GMenuKeyPopups = nil then
  begin
    GMenuKeyPopups := TList<TPopupMenu>.Create;
  end;

  GMenuKeyPopups.Add(APopup);
  MenuKeyUpdateHook;
end;

procedure MenuKeyRemovePopup(APopup: TPopupMenu);
begin
  if GMenuKeyPopups <> nil then
  begin
    GMenuKeyPopups.Remove(APopup);
  end;

  MenuKeyUpdateHook;
end;

{ 키가 온 창의 최상위 VCL 폼. }
function MenuKeyTargetForm(AWnd: HWND): TCustomWinForm;
begin
  Result := nil;
  if AWnd = 0 then
  begin
    Exit;
  end;

  var LCtl := FindControl(GetAncestor(AWnd, GA_ROOT));
  if LCtl is TCustomWinForm then
  begin
    Result := TCustomWinForm(LCtl);
  end;
end;

{ 그 폼에 놓인 메뉴바인지 — 디자인·소멸 중이 아니고, 보이고, 켜져 있고. }
function MenuKeyBarOnForm(ABar: TMenuBar; AForm: TCustomWinForm): Boolean;
begin
  Result := (AForm <> nil) and ([csDesigning, csDestroying] * ABar.ComponentState = [])
    and ABar.Visible and ABar.Enabled and (GetParentForm(ABar) = AForm);
end;

{ 단축키가 걸린 항목을 찾는다 — 보이지 않거나 꺼진 가지는 건너뛴다. }
function MenuKeyFindIn(AItems: TMenuItems; AShortCut: TShortCut): TMenuItem;
begin
  Result := nil;
  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if not LItem.Visible or LItem.IsSeparator then
    begin
      Continue;
    end;

    if (LItem.FShortcut <> '') and (LItem.FAction = nil) and (LItem.FCommand = nil) and (LItem.FCommandName = '')
      and (TextToShortCut(LItem.FShortcut) = AShortCut) then
    begin
      LItem.DoUpdate;
      { 주의: 눌러도 실행될 것이 없는 항목은 고르지 않는다 — 고르면 키만 삼키고 아무 일도 없다. }
      var LHandler := LItem.ClickHandler;
      if LItem.Enabled and LItem.Visible and Assigned(LHandler) then
      begin
        Exit(LItem);
      end;
    end;

    { 주의: 하위 메뉴로는 부모 자신이 꺼졌을 때만 들어가지 않는다 — 부모의 Enabled 는 자식을 집계하는데, 자식 상태는
      메뉴를 열 때(또는 위의 DoUpdate)에만 새로 매겨진다. 집계로 막으면 메뉴를 열었을 때 모두 꺼졌던 하위 메뉴의 단축키가
      다시는 닿지 않는다. 자식은 저마다 DoUpdate 로 지금 상태를 매긴 뒤 본다. }
    if (LItem.Items.Count > 0) and LItem.OwnEnabled then
    begin
      Result := MenuKeyFindIn(LItem.Items, AShortCut);
      if Result <> nil then
      begin
        Exit;
      end;
    end;
  end;
end;

{ 실행을 미룬 항목이 아직 살아 있는지 — 포인터만 견주고 역참조하지 않는다. }
function MenuKeyItemAlive(AItems: TMenuItems; AItem: TMenuItem): Boolean;
begin
  for var I := 0 to AItems.Count - 1 do
  begin
    if (AItems[I] = AItem) or MenuKeyItemAlive(AItems[I].Items, AItem) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function MenuKeyAnyItemAlive(AItem: TMenuItem): Boolean;
begin
  if GMenuKeyBars <> nil then
  begin
    for var LBar in GMenuKeyBars do
    begin
      if MenuKeyItemAlive(LBar.FItems, AItem) then
      begin
        Exit(True);
      end;
    end;
  end;

  if GMenuKeyPopups <> nil then
  begin
    for var LPopup in GMenuKeyPopups do
    begin
      if MenuKeyItemAlive(LPopup.FItems, AItem) or MenuKeyItemAlive(LPopup.FToolbarItems, AItem) then
      begin
        Exit(True);
      end;
    end;
  end;

  Result := False;
end;

class function TMenuKeys.HookInstalled: Boolean;
begin
  Result := GMenuKeyHook <> 0;
end;

class function TMenuKeys.FindKeyboardBar(AForm: TCustomWinForm): TMenuBar;
begin
  Result := nil;
  if GMenuKeyBars = nil then
  begin
    Exit;
  end;

  for var LBar in GMenuKeyBars do
  begin
    if LBar.FKeyboardActivation and MenuKeyBarOnForm(LBar, AForm) and LBar.HandleAllocated then
    begin
      Exit(LBar);
    end;
  end;
end;

class function TMenuKeys.FindShortcutItem(AForm: TCustomWinForm; AFocus: HWND; AShortCut: TShortCut): TMenuItem;
begin
  Result := nil;
  if (AForm = nil) or (AShortCut = 0) then
  begin
    Exit;
  end;

  { 1) 포커스 컨트롤과 그 조상의 PopupMenu — 가까운 쪽이 먼저다. }
  { 주의: 컨트롤은 창이 없어 키 메시지는 폼 창으로 온다 — 그때는 폼의 포커스 컨트롤에서 시작한다. 창 핸들만 보면
    폼이 나와, 컨트롤에 건 메뉴의 단축키가 한 번도 실행되지 않았다. }
  var LCtl: Vcl.Base.Controls.TControl := FindControl(AFocus);
  if (LCtl = nil) or (LCtl = AForm) then
  begin
    LCtl := AForm.ActiveControl;
  end;

  while LCtl <> nil do
  begin
    if (LCtl is TCustomControl) and (TCustomControl(LCtl).PopupMenu is TPopupMenu)
      and (GMenuKeyPopups <> nil) and GMenuKeyPopups.Contains(TPopupMenu(TCustomControl(LCtl).PopupMenu)) then
    begin
      Result := MenuKeyFindIn(TPopupMenu(TCustomControl(LCtl).PopupMenu).FItems, AShortCut);
      if Result <> nil then
      begin
        Exit;
      end;
    end;

    LCtl := LCtl.Parent;
  end;

  { 포커스 칸이 글자를 고치는 데 쓰는 키(Del, Ctrl+C 등)는 메뉴바보다 그 칸이 먼저다. }
  LCtl := FindControl(AFocus);
  if (LCtl = nil) or (LCtl = AForm) then
  begin
    LCtl := AForm.ActiveControl;
  end;

  var LShift: TShiftState := [];
  if AShortCut and scShift <> 0 then
    Include(LShift, ssShift);
  if AShortCut and scCtrl <> 0 then
    Include(LShift, ssCtrl);
  if AShortCut and scAlt <> 0 then
    Include(LShift, ssAlt);
  if (LCtl <> nil) and LCtl.EditsWithKey(AShortCut and $FF, LShift) then
  begin
    Exit;
  end;

  { 2) 폼의 메뉴바. }
  if GMenuKeyBars <> nil then
  begin
    for var LBar in GMenuKeyBars do
    begin
      if LBar.FShortCutKeys and MenuKeyBarOnForm(LBar, AForm) then
      begin
        Result := MenuKeyFindIn(LBar.FItems, AShortCut);
        if Result <> nil then
        begin
          Exit;
        end;
      end;
    end;
  end;
end;

class function TMenuKeys.Route(const AMsg: TMsg): Boolean;
begin
  Result := False;

  case AMsg.message of
    WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN, WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN:
    begin
      GMenuKeyAltArmed := False;
      Exit;
    end;
    WM_KEYDOWN, WM_SYSKEYDOWN, WM_KEYUP, WM_SYSKEYUP:
      ;
  else
    Exit;
  end;

  if HasActivePopup or (GActiveMenuBar <> nil) then
  begin
    GMenuKeyAltArmed := False;
    Exit;
  end;

  var LVk := Word(AMsg.wParam);
  var LDown := (AMsg.message = WM_KEYDOWN) or (AMsg.message = WM_SYSKEYDOWN);

  if GMenuBarExitKey <> 0 then
  begin
    if LVk = GMenuBarExitKey then
    begin
      GMenuKeyAltArmed := False;
      if not LDown then
        GMenuBarExitKey := 0;
      Exit(True);
    end;
    if GetKeyState(GMenuBarExitKey) >= 0 then
      GMenuBarExitKey := 0;
  end;

  if LVk = VK_MENU then
  begin
    if LDown then
    begin
      { 주의: 자동 반복(lParam 30번 비트)은 무시한다. Ctrl 과 함께면(AltGr) 무장하지 않는다. }
      if (AMsg.lParam and (1 shl 30)) = 0 then
      begin
        GMenuKeyAltArmed := GetKeyState(VK_CONTROL) >= 0;
      end;

      Exit;
    end;

    var LArmed := GMenuKeyAltArmed;
    GMenuKeyAltArmed := False;
    if not LArmed then
    begin
      Exit;
    end;

    var LBar := FindKeyboardBar(MenuKeyTargetForm(AMsg.hwnd));
    if LBar <> nil then
    begin
      PostMessage(LBar.Handle, CM_SCMENUBAR_KEYACTIVATE, 0, 0);
      Result := True;
    end;

    Exit;
  end;

  if not LDown then
  begin
    Exit;
  end;

  GMenuKeyAltArmed := False;

  if (LVk = VK_SHIFT) or (LVk = VK_CONTROL) or (LVk = VK_LWIN) or (LVk = VK_RWIN) then
  begin
    Exit;
  end;

  var LForm := MenuKeyTargetForm(AMsg.hwnd);
  if LForm = nil then
  begin
    Exit;
  end;

  var LShift := GetKeyState(VK_SHIFT) < 0;
  var LCtrl := GetKeyState(VK_CONTROL) < 0;
  { 주의: Ctrl 과 함께 누른 Alt 는 WM_SYSKEYDOWN 이 아니라 WM_KEYDOWN 으로 온다 — 메시지 종류만 보면 Ctrl+Alt+D 가
    Ctrl+D(소스 서식 정리)로 읽혀 엉뚱한 명령이 돌았다(2026-12-07). 키 상태로도 본다. }
  var LAlt := ((AMsg.message = WM_SYSKEYDOWN) and ((AMsg.lParam and (1 shl 29)) <> 0)) or (GetKeyState(VK_MENU) < 0);

  if (LVk = VK_F10) and not LShift and not LCtrl then
  begin
    var LBar := FindKeyboardBar(LForm);
    if LBar <> nil then
    begin
      PostMessage(LBar.Handle, CM_SCMENUBAR_KEYACTIVATE, 0, 0);
      Exit(True);
    end;
  end;

  var LShortCut: TShortCut := LVk;
  if LShift then
  begin
    LShortCut := LShortCut or scShift;
  end;

  if LCtrl then
  begin
    LShortCut := LShortCut or scCtrl;
  end;

  if LAlt then
  begin
    LShortCut := LShortCut or scAlt;
  end;

  var LItem := FindShortcutItem(LForm, AMsg.hwnd, LShortCut);
  if LItem = nil then
  begin
    { Alt+글자: 단축키가 없으면 메뉴바의 그 니모닉 메뉴를 연다(윈도우 메뉴와 같다 — 단축키가 먼저).
      주의: 여기서 메뉴바에 보낸다 — 메뉴의 글쇠가 폼의 라벨·단추의 것(TCustomForm.TellAccelerator)보다 먼저다. 없으면
      캡션의 & 가 밑줄만 그리는 거짓 약속이었다(Alt+E 가 아무것도 열지 않았다). }
    if LAlt and not LCtrl and (((LVk >= Ord('A')) and (LVk <= Ord('Z'))) or ((LVk >= Ord('0')) and (LVk <= Ord('9')))) then
    begin
      var LBar := FindKeyboardBar(LForm);
      if (LBar <> nil) and LBar.Enabled and LBar.Visible then
        for var I := 0 to LBar.FItems.Count - 1 do
          if LBar.FItems[I].Visible and LBar.FItems[I].Enabled and
            (GetCaptionAccelerator(LBar.FItems[I].Caption) = Char(LVk)) then
          begin
            PostMessage(LBar.Handle, CM_DIALOGCHAR, LVk, 0);
            Exit(True);
          end;
    end;
    Exit;
  end;

  var LClick := LItem.ClickHandler;
  if not Assigned(LClick) then
  begin
    Exit;
  end;

  { VCL TCustomWinForm.IsShortCut 의 순서를 따른다 — 폼 OnShortCut 이 먼저다. 처리했으면 키를 삼키고(같은 처리기가
    VCL 경로에서 두 번 불리지 않게) 항목은 부르지 않는다.
    주의: 우리 항목이 맞을 때만 묻는다 — 맞는 항목이 없으면 손대지 않고 흘려 VCL 이 평소대로 묻게 둔다. }
  var LFormAccess := TMenuKeyFormAccess(LForm);
  if Assigned(LFormAccess.OnShortCut) then
  begin
    var LKey: TWMKey := Default(TWMKey);
    LKey.Msg := AMsg.message;
    LKey.CharCode := LVk;
    LKey.KeyData := AMsg.lParam;
    var LHandled := False;
    LFormAccess.OnShortCut(LKey, LHandled);
    if LHandled then
    begin
      Exit(True);
    end;
  end;

  TThread.ForceQueue(nil,
    procedure
    begin
      { 주의: 미룬 사이 항목이 사라졌으면 부르지 않는다 — 처리기가 Sender 를 항목으로 읽는다. }
      if MenuKeyAnyItemAlive(LItem) then
      begin
        LClick(LItem);
      end;
    end);

  Result := True;
end;

{$ENDREGION}


const
  CSeparatorWidth = 9;
  CToolbarHeight = 30;
  { 96DPI 기준 논리값 — Sc 로 올려 쓴다. }
  CMenuBarHeight_96 = 26;
  CMenuBarItemPadding_96 = 8;
  { 메뉴바가 좁아 숨긴 메뉴를 여는 단추의 글자(TMenuBar.MaxWidth). }
  CMenuBarOverflowGlyph = '»';

/// <summary>
///   메뉴바 추적 콜백. 마우스가 다른 메뉴 항목 위에 있으면 True를 반환합니다.
/// </summary>
/// <remarks>
///   주의: <b>커서가 앵커와 같으면(=실제로 움직이지 않았으면) 전환하지 않는다.</b>
///   이 가드가 없어서 <b>드롭다운이 열린 상태에서 ←/→ 가 동작하지 않았다</b> —
///   눌린 것은 처리돼 이웃 메뉴가 열리는데, 새 팝업의 추적 루프가 곧바로 이 콜백을
///   부르고 <b>마우스는 아직 처음 누른 항목 위에 있으므로</b> 그리로 되돌려 버린다.
///   한 프레임 만에 원위치라 사용자 눈에는 "아무 일도 없다"로 보인다.
///   <para>팝업 <b>안</b>의 hover 는 <c>GMenuMouseAnchor</c> 로 이미 같은 보호를
///   받고 있었다 — 메뉴바 쪽만 그 앵커를 보지 않았다.</para>
///   <para>마우스를 실제로 움직이면 앵커와 달라지므로 hover 전환은 그대로 산다.</para>
/// </remarks>
function MenuBarTrackFunc: Boolean;
var
  LPt: TPoint;
  LClientPt: TPoint;
  LIndex: Integer;
begin
  Result := False;
  if GActiveMenuBar = nil then
    Exit;

  GetCursorPos(LPt);

  { 키보드로 옮긴 직후에는 커서가 앵커와 같다 — 그때 hover 로 되돌리면 안 된다. }
  if (LPt.X = GMenuMouseAnchor.X) and (LPt.Y = GMenuMouseAnchor.Y) then
    Exit;

  LClientPt := GActiveMenuBar.ScreenToClient(LPt);
  LIndex := GActiveMenuBar.FindItemAt(LClientPt.X, LClientPt.Y);

  if (LIndex >= 0) and (LIndex <> GActiveMenuBar.FOpenIndex) and GActiveMenuBar.FItems[LIndex].Enabled then
  begin
    GMenuOpenedByKey := False;
    GActiveMenuBar.FNextOpenIndex := LIndex;
    Result := True;
  end;
end;

{ ---- 힌트 카드 텍스트 분할 / 단축키 추출 헬퍼 ---- }

const
  CHintWrapWidth = 46;  { 힌트 상세 한 줄 최대 표시 폭 — 반각 기준, CJK 는 2칸 }

{ 문자 표시 폭 — 한글/CJK/전각은 2, ASCII 등은 1 }
function HintCharWidth(C: Char): Integer;
begin
  if Word(C) >= $1100 then
    Result := 2
  else
    Result := 1;
end;

{ 문자열의 표시 폭 합계 }
function HintTextWidth(const AText: string): Integer;
begin
  Result := 0;

  for var C in AText do
    Inc(Result, HintCharWidth(C));
end;

{ 괄호 안 내용이 키보드 단축키 형태인지 판별 — Ctrl+A, Shift+F5, F11 등.
  ASCII 영숫자 / '+' / 공백만 허용하며 '+' 결합이거나 함수키여야 한다.
  '(전체 영역의 90%)' 같은 한글 설명은 ASCII 가 아니므로 자연히 제외된다. }
function HintIsShortcut(const AText: string): Boolean;
begin
  Result := False;

  var LText := AText.Trim;
  if LText = '' then
    Exit;

  for var C in LText do
  begin
    if not CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '+', ' ']) then
      Exit;
  end;

  if Pos('+', LText) > 0 then
    Exit(True);

  if (Length(LText) >= 2) and (UpCase(LText[1]) = 'F') then
  begin
    var LNum := StrToIntDef(Copy(LText, 2, MaxInt), 0);
    Result := (LNum >= 1) and (LNum <= 12);
  end;
end;

{ 제목 끝의 '(단축키)' 를 떼어 AShortcut 으로 돌려주고, 제거된 제목을 반환한다. }
function HintExtractShortcut(const ATitle: string; out AShortcut: string): string;
begin
  AShortcut := '';
  Result := ATitle.TrimRight;
  if not Result.EndsWith(')') then
    Exit;

  var LOpen := Result.LastIndexOf('(');  { 0-base, '(' 미존재 시 -1 }
  if LOpen < 0 then
    Exit;

  var LInner := Copy(Result, LOpen + 2, Length(Result) - LOpen - 2);
  if not HintIsShortcut(LInner) then
    Exit;

  AShortcut := LInner.Trim;
  Result := Copy(Result, 1, LOpen).TrimRight;
end;

{ 개행 없는 한 줄을 단어 단위로 균형 분할 — '가장 긴 줄' 의 폭을 최소화하도록
  분할점에 <br> 를 끼워 반환한다. 한 단어뿐이거나 폭이 충분하면 원본 그대로. }
function HintWrapLine(const ALine: string): string;
var
  LWords: TArray<string>;
  LWidths: TArray<Integer>;

  { ALimit 폭으로 greedy 채울 때 필요한 줄 수 }
  function GreedyLines(ALimit: Integer): Integer;
  begin
    Result := 1;
    var LCur := 0;

    for var I := 0 to High(LWords) do
    begin
      var LAdd := LWidths[I];
      if LCur > 0 then
        Inc(LAdd);  { 단어 사이 공백 }
      if (LCur > 0) and (LCur + LAdd > ALimit) then
      begin
        Inc(Result);
        LCur := LWidths[I];
      end
      else
        Inc(LCur, LAdd);
    end;
  end;

begin
  Result := ALine;
  LWords := ALine.Trim.Split([' '], TStringSplitOptions.ExcludeEmpty);
  if Length(LWords) <= 1 then
    Exit;

  SetLength(LWidths, Length(LWords));
  var LTotal := 0;
  var LMaxWord := 0;
  for var I := 0 to High(LWords) do
  begin
    LWidths[I] := HintTextWidth(LWords[I]);
    if I > 0 then
      Inc(LTotal);  { 공백 }
    Inc(LTotal, LWidths[I]);
    if LWidths[I] > LMaxWord then
      LMaxWord := LWidths[I];
  end;

  if LTotal <= CHintWrapWidth then
    Exit;

  { 목표 줄 수 = 기본 폭으로 분할했을 때의 줄 수. 그 줄 수를 유지하면서
    '가장 긴 줄' 을 최소화하는 limit 을 이분 탐색 (균형 분할). }
  var LTargetLines := GreedyLines(CHintWrapWidth);
  var LLo := LMaxWord;
  var LHi := LTotal;
  while LLo < LHi do
  begin
    var LMid := (LLo + LHi) div 2;
    if GreedyLines(LMid) <= LTargetLines then
      LHi := LMid
    else
      LLo := LMid + 1;
  end;

  { LLo 폭으로 greedy 분할하며 분할점에 <br> 삽입 }
  var LSB := TStringBuilder.Create;
  try
    var LCur := 0;
    for var I := 0 to High(LWords) do
    begin
      var LAdd := LWidths[I];
      if LCur > 0 then
        Inc(LAdd);

      if (LCur > 0) and (LCur + LAdd > LLo) then
      begin
        LSB.Append('<br>');
        LSB.Append(LWords[I]);
        LCur := LWidths[I];
      end
      else
      begin
        if LCur > 0 then
          LSB.Append(' ');

        LSB.Append(LWords[I]);
        Inc(LCur, LAdd);
      end;
    end;
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{ 아이템 힌트 텍스트 — Command(있으면) / HintKey / Hint 순으로 카드형 HTML 힌트를 구성.
  기존 TToolItem.GetHint 동작을 그대로 보존하되 CommandName 으로 커맨드를 해석한다. }
function ToolItemHint(const AItem: TToolItem): string;
var
  LCmd: TCommand;
begin
  LCmd := nil;
  if AItem.CommandName <> '' then
  begin
    var LMgr := TCommandManager.Instance;
    if Assigned(LMgr) then
      LCmd := LMgr.Get(AItem.CommandName);
  end;

  if LCmd <> nil then
  begin
    { 주의: <b>힌트에서도 액셀러레이터를 뗀다</b> — 폴백인 <c>Caption</c> 만 떼면 툴팁에
      <c>&</c> 가 나온다. 명령의 힌트는 메뉴 캡션에서 그대로 가져다 쓰는 일이 흔하다 —
      <b>툴팁은 니모닉을 받는 자리가 아니므로</b> 어디서 왔든 떼는 것이 맞다. }
    Result := StripCaptionAccelerator(GetShortHint(LCmd.Hint));
    if Result = '' then
      Result := StripCaptionAccelerator(LCmd.Caption);
    Result := Result.TrimRight(['.']);

    { 타이틀 줄 + 우측 단축키, 상세가 있으면 <hr> 아래에 추가.
        형식: <html>title<right><kbd>X</kbd></right><hr>detail }
    var LHasShortcut := LCmd.Shortcut <> '';
    var LHasDesc := LCmd.Description <> '';
    if LHasShortcut or LHasDesc then
    begin
      Result := '<html>' + Result;
      if LHasShortcut then
        Result := Result + '<right><kbd>' + LCmd.Shortcut + '</kbd></right>';

      if LHasDesc then
        Result := Result + '<hr>' + StringReplace(LCmd.Description, '\n', '<br>', [rfReplaceAll]);
    end;

    { 주의: 못 하는 이유를 붙인다 — 단추가 회색인데 왜인지 모르는 것이 흔한 실패다.
      비활성일 때만, 이유가 적혀 있을 때만 나간다(무회귀). }
    if not LCmd.Enabled and (LCmd.DisabledHint <> '') then
    begin
      if not Result.StartsWith('<html>') then
      begin
        Result := '<html>' + Result;
      end;

      Result := Result + '<hr>' + LCmd.DisabledHint;
    end;

    Exit;
  end;

  { HintKey 가 있으면 동적으로 현재 언어로 해석. Hint 는 fallback 정적 텍스트.
    제목 끝에 '(Ctrl+A)' 같은 단축키가 있으면 메인 메뉴와 동일하게 떼어
    우측 <kbd> 키 캡으로 렌더링한다. HintKey 에 '.desc' 언어키가 있으면
    메인 툴바와 동일한 카드형 HTML 힌트 (<html>제목<hr>상세) 로 만들고,
    상세의 긴 줄은 단어 단위로 균형 분할한다.
    툴팁에 액셀러레이터('&X')는 노출하지 않는다. }
  if AItem.HintKey <> '' then
  begin
    var LTitle := StripCaptionAccelerator(SLang(AItem.HintKey)).TrimRight(['.']);
    var LShortcut := '';
    LTitle := HintExtractShortcut(LTitle, LShortcut);
    var LDesc := SLangDef(AItem.HintKey + '.desc', '');

    if (LShortcut <> '') or (LDesc <> '') then
    begin
      Result := '<html>' + LTitle;
      if LShortcut <> '' then
        Result := Result + '<right><kbd>' + LShortcut + '</kbd></right>';

      if LDesc <> '' then
      begin
        { 리터럴 '\n' 로 줄을 나눈 뒤 각 줄을 폭 기준으로 추가 분할 }
        var LLines := LDesc.Split(['\n']);
        var LSB := TStringBuilder.Create;
        try
          for var I := 0 to High(LLines) do
          begin
            if I > 0 then
              LSB.Append('<br>');
            LSB.Append(HintWrapLine(LLines[I]));
          end;
          Result := Result + '<hr>' + LSB.ToString;
        finally
          LSB.Free;
        end;
      end;
    end
    else
      Result := LTitle;
    Exit;
  end;

  Result := StripCaptionAccelerator(GetShortHint(AItem.Hint));
end;

{ DisplayStyle → TButtonDisplay 매핑 }
function DisplayToButtonDisplay(ADisplay: TDisplayStyle): TButtonDisplay;
begin
  case ADisplay of
    dsIconOnly:
      Result := bdIcon;
    dsTextOnly:
      Result := bdText;
  else
    Result := bdIconText;
  end;
end;

{ 주의: 클로저는 반드시 이 팩토리를 거쳐 만든다 — 루프 안에서 루프 변수를 직접 캡처하면
  반복마다 <b>같은 캡처 슬롯</b>을 공유해 결국 마지막 항목 하나에만 붙는다.
  팩토리 파라미터로 받은 것을 캡처해야 호출마다 독립된 슬롯이 생긴다. }
function MakeItemClickProc(AItem: TToolItem): TProc;
begin
  Result :=
    procedure
    begin
      AItem.InvokeClickHandlers;
    end;
end;

function MakeSubSelectProc(ASub: TToolSubItem): TProc;
begin
  Result :=
    procedure
    begin
      ASub.InvokeSelectHandlers;
    end;
end;

{$ENDREGION}

{$REGION 'TToolSubItem'}

procedure TToolSubItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;

    { 컬렉션의 Update 재정의가 이 알림을 받아 바를 다시 그린다. }
    Changed(True);
  end;
end;

procedure TToolSubItem.SetChecked(AValue: Boolean);
begin
  if FChecked <> AValue then
  begin
    FChecked := AValue;

    { 컬렉션의 Update 재정의가 이 알림을 받아 바를 다시 그린다. }
    Changed(False);
  end;
end;

procedure TToolSubItem.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;

    { 컬렉션의 Update 재정의가 이 알림을 받아 바를 다시 그린다. }
    Changed(False);
  end;
end;

procedure TToolSubItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;

    { 컬렉션의 Update 재정의가 이 알림을 받아 바를 다시 그린다. }
    Changed(False);
  end;
end;

procedure TToolSubItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;

    { 컬렉션의 Update 재정의가 이 알림을 받아 바를 다시 그린다. }
    Changed(True);
  end;
end;

procedure TToolSubItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(True);
  end;
end;

procedure TToolSubItem.SetIsSeparator(AValue: Boolean);
begin
  if FIsSeparator <> AValue then
  begin
    FIsSeparator := AValue;

    { 컬렉션의 Update 재정의가 이 알림을 받아 바를 다시 그린다. }
    Changed(True);
  end;
end;

constructor TToolSubItem.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
  FEnabled := True;
  FImageIndex := -1;
end;

function TToolSubItem.HasSelectHandler: Boolean;
begin
  Result := Assigned(FOnClick) or Assigned(FOnSelect) or (GetAction <> nil);
end;

procedure TToolSubItem.InvokeSelectHandlers;
begin
  { 지정된 것을 모두 부른다 — 이벤트·액션이 먼저, 인자 없는 OnSelect 가 나중. }
  InvokeClick;

  if Assigned(FOnSelect) then
  begin
    FOnSelect();
  end;

  { 맨 끝 — 메뉴 정의를 다시 읽는 처리기가 이 항목을 해제할 수 있다. }
  if FMenuId <> '' then
  begin
    var LId := FMenuId;
    TMenuManager.Instance.Click(LId, Self);
  end;
end;

{$ENDREGION}

{$REGION 'TToolSubItems'}

function TToolSubItems.Add: TToolSubItem;
begin
  Result := TToolSubItem(inherited Add);
end;

function TToolSubItems.Add(const ACaption: string; AOnSelect: TProc;
  const AIconName: string): TToolSubItem;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.OnSelect := AOnSelect;
  Result.IconName := AIconName;
end;

function TToolSubItems.AddSeparator: TToolSubItem;
begin
  Result := Add;
  Result.IsSeparator := True;
end;

procedure TToolSubItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 하위 항목 → 소유 툴 아이템 → 그 컬렉션 → 바. 한 단계씩 거슬러 올라간다. }
  var LOwner: TPersistent := GetOwner;
  if LOwner is TToolItem then
  begin
    var LColl := TToolItem(LOwner).Collection;
    if LColl is TBarItems then
    begin
      { 주의: GetOwner 는 protected 라 다른 유닛에서 못 부른다 — 그래서 공개 접근자
        GetBarOwner 가 있다(Vcl.BarBase). }
      var LBar := TBarItems(LColl).GetBarOwner;
      if LBar is TCustomBar then
      begin
        TCustomBar(LBar).InvalidateLayout;
      end;
    end;
  end;
end;

function TToolSubItems.GetItem(AIndex: Integer): TToolSubItem;
begin
  Result := TToolSubItem(inherited Items[AIndex]);
end;

{$ENDREGION}

{$REGION 'TToolItem'}
procedure TToolItem.Assign(ASource: TPersistent);
begin
  if not (ASource is TToolItem) then
  begin
    inherited;
    Exit;
  end;

  var LSrc := TToolItem(ASource);
  inherited Assign(ASource);   // published 전부(SubItems 포함) — TBarItem.Assign

  { public 에만 있는 익명 핸들러 — published 훑기에 걸리지 않는다. }
  FOnChanged := LSrc.FOnChanged;
  FOnExecute := LSrc.FOnExecute;
  FOnItemSelect := LSrc.FOnItemSelect;
end;


procedure TToolItem.SetTextColor(AValue: TColor);
begin
  if FTextColor <> AValue then
  begin
    FTextColor := AValue;

    { 컬렉션의 Update 가 이 알림을 받아 바를 다시 그린다. }
    Changed(False);
  end;
end;

procedure TToolItem.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;

    { 컬렉션의 Update 재정의가 이 알림을 받아 바를 다시 그린다. }
    Changed(False);
  end;
end;

procedure TToolItem.SetButtonStyle(AValue: TToolButtonStyle);
begin
  if FButtonStyle <> AValue then
  begin
    FButtonStyle := AValue;

    { 컬렉션의 Update 재정의가 이 알림을 받아 바를 다시 그린다. }
    Changed(False);
  end;
end;

procedure TToolItem.SetDisplayStyle(AValue: TDisplayStyle);
begin
  if FDisplayStyle <> AValue then
  begin
    FDisplayStyle := AValue;

    { 컬렉션의 Update 재정의가 이 알림을 받아 바를 다시 그린다. }
    Changed(True);
  end;
end;

procedure TToolItem.SetShowSubItemMarks(AValue: Boolean);
begin
  if FShowSubItemMarks <> AValue then
  begin
    FShowSubItemMarks := AValue;

    { 컬렉션의 Update 재정의가 이 알림을 받아 바를 다시 그린다. }
    Changed(False);
  end;
end;

function TToolItem.IsSubItemsStored: Boolean;
begin
  Result := FSubItems.Count > 0;
end;

constructor TToolItem.Create(ACollection: TCollection);
begin
  inherited;

  FButtonStyle := bbsNormal;
  { 툴바 버튼 기본은 아이콘 only — 드롭다운/토글/텍스트만 캡션 표시(각 Add* 에서 지정) }
  FColor := clNone;
  FColorKind := ckForeground;
  FDisplayStyle := dsIconOnly;
  FFinishesEdit := True;
  FItemType := tisButton;
  FTextColor := clNone;
  FSubItems := TToolSubItems.Create(Self, TToolSubItem);
end;

destructor TToolItem.Destroy;
begin
  UpdateWorked(Self);
  { FControl(호스팅 자식)은 Owner=toolbar 라 별도 해제하지 않는다.
    아이템 개별 삭제 시의 자식 해제는 TToolBar.ItemRemoved 가 담당한다. }
  FreeAndNil(FSubItems);

  inherited;
end;

procedure TToolItem.DoUpdate;
begin
  if Assigned(FOnUpdate) then
  begin
    FOnUpdate(Self);
  end;
end;

function TToolItem.GetBar: TToolBar;
begin
  // Collection.Owner 가 소유 툴바
  if (Collection <> nil) and (Collection.Owner is TToolBar) then
    Result := TToolBar(Collection.Owner)
  else
    Result := nil;
end;

function TToolItem.ItemPPI: Integer;
begin
  var LBar := GetBar;
  if LBar <> nil then
    Result := LBar.CurrentPPI
  else
    Result := 96;
end;

function TToolItem.GetCommand: TCommand;
begin
  Result := nil;
  if CommandName = '' then
  begin
    Exit;
  end;

  var LMgr := TCommandManager.Instance;
  if Assigned(LMgr) then
  begin
    Result := LMgr.Get(CommandName);
  end;
end;

function TToolItem.GetDisplayChecked: Boolean;
begin
  { 명령에 묶였으면 명령이 진실의 출처 — 같은 명령을 여러 바에 걸어도 상태가 하나로 유지된다.
    묶이지 않았으면 아이템 자신의 상태. }
  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.Checked);
  end;

  Result := FChecked;
end;

procedure TToolItem.SetDisplayChecked(AValue: Boolean);
begin
  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    { 명령 쪽 GroupIndex 가 배타를 처리한다. }
    LCmd.Checked := AValue;

    Exit;
  end;

  SetChecked(AValue);
end;

function TToolItem.ActionIconName: string;
begin
  { 액션의 표준 ImageName 을 SVG 레지스트리 이름으로 읽는다 — SC 액션은 명령을 고르면 이것을 채운다. }
  Result := '';
  if FAction is TCustomAction then
  begin
    Result := TCustomAction(FAction).ImageName;
  end;
end;

procedure TToolItem.SetAction(AValue: TBasicAction);
begin
  if FAction = AValue then
  begin
    Exit;
  end;

  FAction := AValue;

  { 주의: 파괴 알림을 받아야 허상 포인터가 남지 않는다 — 액션이 먼저 죽는 일이 흔하다.
    항목은 컴포넌트가 아니라 컬렉션 항목이라, 알림은 소유 바가 받아 내려보낸다. }
  if Assigned(FAction) and Assigned(Bar) then
  begin
    FAction.FreeNotification(Bar);
  end;

  Changed(False);
end;

procedure TToolItem.SetChecked(AValue: Boolean);
begin
  if FChecked = AValue then
  begin
    Exit;
  end;

  FChecked := AValue;

  { 라디오 배타 — 켜는 방향에서만, 그룹이 지정된 경우에만 형제를 끈다. }
  if AValue and (FGroupIndex > 0) and Assigned(Collection) then
  begin
    for var I := 0 to Collection.Count - 1 do
    begin
      var LSibling := Collection.Items[I];
      if (LSibling <> Self) and (LSibling is TToolItem) and
        (TToolItem(LSibling).FGroupIndex = FGroupIndex) then
      begin
        { 주의: 필드에 직접 대입 — 세터를 타면 서로를 끄며 재귀한다. }
        TToolItem(LSibling).FChecked := False;
      end;
    end;
  end;

  Changed(False);
end;

procedure TToolItem.SetCommand(AValue: TCommand);
begin
  if AValue <> nil then
    CommandName := AValue.Name
  else
    CommandName := '';
end;

procedure TToolItem.SetSubItems(const AValue: TToolSubItems);
begin
  // DFM 스트리밍 시 IDE가 세터를 통해 컬렉션을 복사합니다
  FSubItems.Assign(AValue);
end;

function TToolItem.AddItem(const ACaption: string; const AIconName: string; AColor: TColor; AOnSelect: TProc): TToolSubItem;
begin
  Result := FSubItems.Add;
  Result.Caption := ACaption;
  Result.IconName := AIconName;
  Result.Color := AColor;
  Result.OnSelect := AOnSelect;
end;

procedure TToolItem.AddCmdItem(ACommand: TCommand);
var
  LSub: TToolSubItem;   // 아래 클로저가 캡처하므로 인라인 선언 불가
begin
  if ACommand = nil then
    Exit;

  LSub := FSubItems.Add;
  LSub.Caption := StripCaptionAccelerator(ACommand.Caption);
  LSub.IconName := ACommand.IconName;
  LSub.CommandName := ACommand.Name;
  LSub.Enabled := ACommand.Enabled;
  LSub.OnSelect :=
    procedure
    begin
      { 고른 하위 항목을 호출자로 밝힌다 — 툴바 버튼·메뉴 항목과 같은 규칙.
        (OnSelect 는 인자를 받지 않으므로 캡처한 LSub 을 넘긴다.) }
      ACommand.Execute(nil, LSub);
    end;
end;

procedure TToolItem.AddSeparator;
begin
  var LSub := FSubItems.Add;
  LSub.IsSeparator := True;
end;

procedure TToolItem.ClearItems;
begin
  FSubItems.Clear;
end;

function TToolItem.IsArrowHit(AX: Integer): Boolean;
var
  LArrowW: Integer;
begin
  { 주의: 누르는 자리는 보이는 칸보다 조금 넓게 잡는다. 화살표 칸을 꺾쇠에 딱 맞춰 좁혀
    두었으므로(CBarDropdownArrowWidth), 보이는 대로만 받으면 스플릿 버튼의 화살표를
    누르기가 까다롭다. 구분선 왼쪽으로 4px(96DPI 기준)만 더 받는다. }
  LArrowW := MulDiv(CBarDropdownArrowWidth + 4, ItemPPI, 96);
  Result := AX >= Bounds.Right - LArrowW;
end;

function TToolItem.HasClickHandler: Boolean;
begin
  Result := Assigned(FOnClick) or Assigned(FOnExecute);
end;

function TToolItem.HasExecutableTarget: Boolean;
begin
  { 클릭 대상이 아닌 종류 — 실행 수단이 없는 게 정상이므로 판정에서 뺀다. }
  if FItemType in [tisSeparator, tisSpacer, tisText, tisControlHost] then
  begin
    Exit(True);
  end;

  { 메뉴 정보 관리자가 받는다 — 눌림을 알릴 곳이 있으면 죽은 항목이 아니다. }
  if MenuId <> '' then
  begin
    Exit(True);
  end;

  if CommandName <> '' then
  begin
    var LCmd := ResolveCommand;

    Exit(Assigned(LCmd));
  end;

  if (FAction <> nil) or HasClickHandler then
  begin
    Exit(True);
  end;

  { 드롭다운은 하위 항목이 있으면 여는 것 자체가 동작이다. }
  if (FItemType = tisDropdown) and (FSubItems.Count > 0) then
  begin
    Exit(True);
  end;

  { 토글은 상태 변경 콜백도 실행 수단이다. }
  Result := (FItemType = tisToggle) and Assigned(FOnChanged);
end;

procedure TToolItem.InvokeClickHandlers;
begin
  { 액션이 걸려 있으면 먼저 실행한다 — VCL 이 이 항목을 액션 클라이언트로 보지 않으므로
    여기서 부르지 않으면 아무 일도 일어나지 않는다. }
  if (FAction <> nil) and (CommandName = '') then
  begin
    FAction.Execute;
  end;

  { 지정된 것을 모두 부른다 — 이벤트가 먼저, 인자 없는 OnExecute 가 나중. }
  if Assigned(FOnClick) then
  begin
    FOnClick(Self);
  end;

  if Assigned(FOnExecute) then
  begin
    FOnExecute();
  end;

  { 맨 끝 — 메뉴 정의를 다시 읽는 처리기가 이 항목을 해제할 수 있다. }
  NotifyMenuClick;
end;

function TToolItem.DropdownOrigin: TPoint;
begin
  var LBar := GetBar;
  if LBar = nil then
    Exit(Point(0, 0));
  if LBar.Orientation = tboVertical then
    Result := Point(Bounds.Right, Bounds.Top)
  else
    Result := Point(Bounds.Left, Bounds.Bottom);
  { the bar's own place in its window: a bar that is not at the window's corner (a designer's action bar) opens
    its list under the item, not under the same offset from the window's corner }
  Result := LBar.ClientToScreen(Result);
end;

procedure TToolItem.ShowDropdown;
var
  LPopup: TPopupControl;
  LListBox: TListBox;
  LPt: TPoint;
  LBar: TToolBar;
  LChosen: Integer;               // 클로저 캡처 — 반드시 var 블록 선언
begin
  if FSubItems.Count = 0 then
    Exit;

  LBar := GetBar;
  if LBar = nil then
    Exit;

  { 표시 직전 CommandName 연계 하위 아이템의 Enabled 를 커맨드에서 재동기화 }
  var LMgr := TCommandManager.Instance;
  if Assigned(LMgr) then
  begin
    for var I := 0 to FSubItems.Count - 1 do
    begin
      var LSub := FSubItems[I];
      if LSub.CommandName <> '' then
      begin
        var LCmd := LMgr.Get(LSub.CommandName);
        if LCmd <> nil then
          LSub.Enabled := LCmd.Enabled;
      end;
    end;
  end;

  { 하위 항목의 액션은 펼 때 묻는다 — 닫혀 있는 동안은 아무도 보지 않는다. 처리기가 목록을 다시 짤 수 있어 매번 개수를 본다 }
  var LAsked := 0;
  while LAsked < FSubItems.Count do
  begin
    UpdateItemAction(FSubItems[LAsked].Action);
    Inc(LAsked);
  end;
  if FSubItems.Count = 0 then
    Exit;

  { 주의: 자리를 <b>먼저</b> 잡는다 — 목록을 어느 모니터의 배율로 잴지가 여기서 정해진다. }
  LPt := DropdownOrigin;

  { SubItems(데이터) → 런타임 TListBox 로 변환 }
  LListBox := TListBox.Create(nil);
  try
    { 주의: <b>뜰 모니터의 배율로 먼저 맞춘다</b>(안 맞추면 125% 에서 항목 셋짜리 드롭다운에
      스크롤바가 선다). 부모 없이 만든 목록은 배율이 <b>96</b> 이라 아래 <c>AutoSize</c> 가
      96 기준 높이를 잡는데, 뜬 뒤에는 줄을 그 모니터의 배율로 그려 <b>목록이 모자란다</b>.
      주의: <c>ScaleForPPI</c> 는 이미 그 배율이면 아무것도 하지 않는다. 팝업(<c>TPopupControl</c>)은
      콘텐츠의 배율을 따라 서므로 이것으로 창까지 맞는다. }
    var LTarget := Screen.MonitorFromPoint(LPt);

    if Assigned(LTarget) and (LTarget.PixelsPerInch > 0) then
    begin
      LListBox.ScaleForPPI(LTarget.PixelsPerInch);
    end;

    { 앱이 바꾼 메뉴 간격(MenuMetrics)은 이 목록도 따른다 — 안 바꾼 값은 목록의 것 그대로다. }
    var LMinWidth := 150;
    if MenuMetrics.MinWidth <> CBarMenuMinWidth then
      LMinWidth := MulDiv(MenuMetrics.MinWidth, LListBox.CurrentPPI, 96);
    if MenuMetrics.ItemHeight <> CBarMenuItemHeight then
      LListBox.ItemHeight := MulDiv(MenuMetrics.ItemHeight, LListBox.CurrentPPI, 96);
    var LUsualPadding := LListBox.TextPadding;
    if MenuMetrics.PaddingH <> CBarMenuItemPaddingH then
      LListBox.TextPadding := MenuMetrics.PaddingH;

    LListBox.Width := Max(Bounds.Width, LMinWidth);
    // 주의: 값을 고르는 드롭다운이면 지금 값에 체크 표시를 낸다 — 여는 클릭이 '확인' 을
    // 겸하게 되어, 무엇인지 보려고 열었다가 아무것도 못 보고 닫는 일이 없어진다.
    LListBox.ShowCheckMarks := FShowSubItemMarks;
    LListBox.Images := LBar.Images;

    for var I := 0 to FSubItems.Count - 1 do
    begin
      var LSub := FSubItems[I];
      if LSub.IsSeparator then
      begin
        LListBox.AddSeparator;
        Continue;
      end;

      var LListItem := LListBox.Add(LSub.Caption, LSub.IconName);
      LListItem.ImageIndex := LSub.ImageIndex;
      LListItem.Color := LSub.Color;
      LListItem.Enabled := LSub.Enabled;
      LListItem.Checked := LSub.Checked;
    end;

    LListBox.AutoSize;

    {
      주의: <b>폭을 글자에 맞춰 넓힌다.</b> <c>AutoSize</c> 는 <b>높이만</b> 잡으므로,
        그냥 두면 목록이 <b>단추 폭 그대로</b>라 긴 항목이 <c>…</c> 로 잘린다 —
        무엇을 고르는지 읽을 수 없다.
      주의: 자리는 <c>ShowAt</c> 이 이미 화면 안으로 되돌린다(오른쪽으로 넘치면 왼쪽으로
       민다). 그러니 <b>넓히기만</b> 하면 「잘려서 안 보이는」 문제가 함께 사라진다.
      주의: 그래도 끝없이 넓히지는 않는다 — 화면 폭의 절반을 넘기면 그때는 줄이는 편이 낫다.
    }
    var LTextW := 0;
    for var I := 0 to FSubItems.Count - 1 do
    begin
      var LSub := FSubItems[I];
      if LSub.IsSeparator then
      begin
        Continue;
      end;

      LTextW := Max(LTextW, D2DMeasureTextWidth(LListBox.Font, LSub.Caption, LListBox.CurrentPPI));
    end;

    if LTextW > 0 then
    begin
      { 아이콘·체크 표시·좌우 여백이 글자 앞뒤로 붙는다 }
      var LExtra := MulDiv(28 + (LListBox.TextPadding - LUsualPadding) * 2, LListBox.CurrentPPI, 96);
      if LListBox.ShowCheckMarks then
      begin
        Inc(LExtra, MulDiv(22, LListBox.CurrentPPI, 96));
      end;

      var LWant := LTextW + LExtra;
      var LMax := Screen.WorkAreaWidth div 2;

      LListBox.Width := Max(LListBox.Width, Min(LWant, LMax));
    end;

    LListBox.SelectedIndex := -1;

    LChosen := -1;
    LPopup := TPopupControl.CreatePopup(LListBox);
    try
      LListBox.OnSelect := MapEvent(LListBox,
        procedure(Sender: TObject; AIndex: Integer)
        begin
          LChosen := AIndex;
          LPopup.ClosePopup;
        end);

      LPopup.ShowAt(LPt.X, LPt.Y);
    finally
      LListBox.Parent := nil;
      LPopup.Free;
    end;
  finally
    LListBox.Free;
  end;

  { 주의: 처리기는 <b>드롭다운이 완전히 사라진 뒤에</b> 부른다 — 목록의 선택 이벤트 안에서 부르면 팝업의 루프가
    처리기를 기다리느라 숨지 못해, 처리기가 모달 창을 띄우면 그 뒤에 메뉴가 계속 남는다. }
  if (LChosen >= 0) and (LChosen < FSubItems.Count) then
  begin
    { 항목의 처리기가 메뉴 정의를 다시 읽어 이 항목을 해제할 수 있다 — 먼저 받아 둔다. }
    var LOnItemSelect := FOnItemSelect;
    if FSubItems[LChosen].HasSelectHandler then
      FSubItems[LChosen].InvokeSelectHandlers;
    if Assigned(LOnItemSelect) then
      LOnItemSelect(LChosen);
  end;
end;

function TToolItem.ListIcon: TSvgIcon;
begin
  var LBar := GetBar;
  Result := if (LBar <> nil) and (LBar.Images <> nil) then LBar.Images.GetIcon(ListIndex) else nil;
end;

function TToolItem.ListIndex: Integer;
begin
  Result := ImageIndex;
  if (Result < 0) and (IconName = '') and (CommandName = '') and (FAction is TCustomAction) then
    Result := TCustomAction(FAction).ImageIndex;
end;

function TToolItem.CalcWidth(AD2D: TD2DCanvas): Integer;
var
  LBar: TToolBar;
  LIconSize: Integer;
  LPadding: Integer;
  LCaption: string;
  LHasIcon: Boolean;
begin
  LBar := GetBar;
  if LBar = nil then
    Exit(0);

  { 명시 Width(96DPI 논리) 우선 — 베이스 DoItemLayout 이 스케일하지만 여기서도 일관 처리 }
  if Width > 0 then
    Exit(MulDiv(Width, ItemPPI, 96));

  LIconSize := MulDiv(LBar.IconSize, ItemPPI, 96);
  LPadding := MulDiv(LBar.ItemPadding, ItemPPI, 96);
  LCaption := GetDisplayCaption;
  LHasIcon := (ListIcon <> nil) or (GetDisplayIcon <> '');

  case FItemType of
    tisSeparator:
      Exit(MulDiv(CSeparatorWidth, ItemPPI, 96));
    tisText:
      Exit(AD2D.TextWidth(LCaption) + MulDiv(20, ItemPPI, 96));
    tisSpacer:
      Exit(0);   // Width=0 스페이서 = 스프링(ItemAutoWidth 로 잔여공간 채움)
    tisControlHost:
      begin
        { 호스트 폭 = 자식 컨트롤 선호폭(자식은 이미 현재 DPI 로 스케일된 디바이스 px). }
        if Assigned(FControl) then
        begin
          Exit(FControl.Width);
        end;

        Exit(0);
      end;
  end;

  Result := 2 * LPadding;

  { 디자인 중 아이콘 없는 새 항목: 아이콘 전용이면 빈 칸이라 추가한 것이 안 보인다 — 캡션을 보인다 }
  var LDesignBlank := (csDesigning in LBar.ComponentState) and not LHasIcon;
  var LShowIcon := (FDisplayStyle <> dsTextOnly) and LHasIcon;
  var LShowText := ((FDisplayStyle <> dsIconOnly) or LDesignBlank) and (LCaption <> '');

  if LShowText then
    Result := Result + AD2D.TextWidth(LCaption);

  if LShowIcon then
  begin
    Result := Result + LIconSize;
    if LShowText then
      Result := Result + MulDiv(6, ItemPPI, 96);
  end;

  { 아이콘 전용 버튼(텍스트·드롭다운 없음)은 정사각으로 — 폭 = 바의 <b>교차축</b> 콘텐츠 크기.
    24px 툴바에서 24x24 버튼이 되고, 아이콘은 PaintTo 에서 전체 영역 중앙에 그려진다.

    주의: 교차축을 방향에 따라 고른다. ClientHeight 를 무조건 쓰면 <b>세로 툴바</b>
    에서는 그것이 주축(바 전체 길이, 수백 px)이라 아이콘 버튼 하나가 바를 통째로 차지하고
    나머지가 밀려난다 — 화면에는 <b>빈 띠</b>만 남는다.

    주의: 드롭다운은 <b>일부러 뺀다</b>. 옆에 화살표 칸이 붙으므로 아이콘 칸까지 정사각으로
    키우면 버튼이 통째로 커진다(스플릿 버튼 54px → 아이콘 칸만 34). }
  if LShowIcon and not LShowText and (FItemType <> tisDropdown) then
  begin
    var LSquare: Integer;
    if LBar.Orientation = tboVertical then
    begin
      LSquare := LBar.ClientWidth -
        MulDiv(LBar.Padding.Left + LBar.Padding.Right, ItemPPI, 96);
    end
    else
    begin
      LSquare := LBar.ClientHeight -
        MulDiv(LBar.Padding.Top + LBar.Padding.Bottom, ItemPPI, 96);
    end;

    if LSquare > LIconSize then
      Result := LSquare;
  end;

  { 화살표 칸은 정사각 규칙 다음에 더한다 — 먼저 더하면 그 규칙이 폭을 덮어써 사라진다. }
  if FItemType = tisDropdown then
    Result := Result + MulDiv(CBarDropdownArrowWidth, ItemPPI, 96);
end;

{ 바 아이템 상태 집합을 캐스케이드 조회용 단일 상태로 매핑한다. BarSegmentColors 와
  같은 우선순위(Disabled > Pressed > Checked > Hot > 기본)를 그대로 따른다 — 두 함수가
  다른 우선순위를 쓰면 배경색은 pressed 인데 오버레이 조회는 checked 로 어긋날 수 있다. }
function BarItemStyleState(const AState: TBarItemStates): TControlStyleState;
begin
  if bisDisabled in AState then
  begin
    Result := ssDisabled;
  end
  else
  if bisPressed in AState then
  begin
    Result := ssPressed;
  end
  else
  if bisChecked in AState then
  begin
    Result := ssChecked;
  end
  else
  if bisHot in AState then
  begin
    Result := ssHover;
  end
  else
  begin
    Result := ssNormal;
  end;
end;

procedure TToolItem.PaintTo(AD2D: TD2DCanvas);
var
  LBar: TToolBar;
  LState: TBarItemStates;
  LBg: TColor;
  LFg: TColor;
  LOp: Single;
  LRect: TRect;
begin
  LBar := GetBar;
  if LBar = nil then
    Exit;

  { 스페이서·호스트 아이템 — 빈 간격이거나 자식 컨트롤이 직접 그리므로 D2D 로 그리지 않는다. }
  if (FItemType = tisSpacer) or (FItemType = tisControlHost) then
  begin
    Exit;
  end;

  { 구분선 — ::separator 오버레이(기존 text.secondary 폴백 그대로). }
  if FItemType = tisSeparator then
  begin
    var LSepColor: TColor;
    ResolveStyleColor(LBar.PartStyle('separator', ssNormal).BorderColor, Theme('text.secondary'), LSepColor);
    TBarRenderer.DrawSeparator(AD2D, Bounds, LBar.Orientation = tboHorizontal, LSepColor);
    Exit;
  end;

  LState := State;
  if not GetDisplayEnabled then
    Include(LState, bisDisabled);

  { 텍스트 전용 아이템 — 색상만 결정해 그린다. FTextColor 가 우선(B 축), 미지정이면
    ::item 오버레이(기존 text 폴백 그대로). }
  if FItemType = tisText then
  begin
    var LTextCol: TColor;
    if FTextColor <> clNone then
      LTextCol := FTextColor
    else
      ResolveStyleColor(LBar.PartStyle('item', ssNormal).Fg, Theme('text'), LTextCol);

    { 하단 보더 라인(1px) 영역 제외 }
    AD2D.DrawTextRect(Rect(Bounds.Left, Bounds.Top, Bounds.Right, Bounds.Bottom - 1),
      GetDisplayCaption, Align, LTextCol);
    Exit;
  end;

  { 체크 상태(토글 또는 bbsCheck 버튼) 를 bisChecked 로 반영.
    주의: GetDisplayChecked 를 쓴다 — 명령에 묶였으면 명령이 진실의 출처다. }
  if GetDisplayChecked and ((FItemType = tisToggle) or (FButtonStyle = bbsCheck)) then
    Include(LState, bisChecked);

  BarSegmentColors(LState, LBg, LFg, LOp);

  { ::item 오버레이 — BarSegmentColors 의 결과(위)는 그대로 폴백 자리에 남고, 스타일시트가
    TToolBar::item 을 지정한 경우에만 덮어쓴다(회귀 0). BarSegmentColors 와 같은
    상태 우선순위(BarItemStyleState)로 조회한다. }
  var LItemStyle := LBar.PartStyle('item', BarItemStyleState(LState));
  ResolveStyleColor(LItemStyle.Bg, LBg, LBg);
  ResolveStyleColor(LItemStyle.Fg, LFg, LFg);

  { 식별 색상(드롭다운) 배경 — 세그먼트 배경보다 먼저 옅게 }
  { the shade's corners: the sheet's ToolBar::item border-radius, else 3px }
  var LItemRadius := 3;
  if LItemStyle.Radius >= 0 then
    LItemRadius := LItemStyle.Radius;
  LItemRadius := MulDiv(LItemRadius, ItemPPI, 96);
  if (FItemType = tisDropdown) and (FColor <> clNone) then
    AD2D.FillRoundRect(Bounds, LItemRadius, FColor, 0.25);

  { 상태 배경 }
  if LBg <> clNone then
    AD2D.FillRoundRect(Bounds, LItemRadius, LBg, LOp);

  LRect := Bounds;

  { 드롭다운 — 우측 chevron + 콘텐츠 영역 축소 }
  if FItemType = tisDropdown then
  begin
    var LArrowW := MulDiv(CBarDropdownArrowWidth, ItemPPI, 96);

    { 주의: 꺾쇠를 <b>화살표 칸의 중앙</b>에 놓는다. 사각형 판(DrawDropChevron)은 우측
      여백 기준으로 붙이는 배치라, 칸 폭을 우리가 따로 정하는 여기서는 중심이 어긋난다
      (칸 중앙보다 구분선 쪽으로 3px 치우쳐 보였다). }
    DrawDropChevronAt(AD2D, Bounds.Right - LArrowW div 2,
      Bounds.Top + Bounds.Height div 2, LFg, ItemPPI);

    Dec(LRect.Right, LArrowW);

    { Split 버튼(메인+화살표): 분리선 표시 — ::separator 오버레이 재사용. }
    if Assigned(FOnExecute) then
    begin
      var LSepX := Bounds.Right - LArrowW;
      var LPadY := Bounds.Height div 4;
      var LDropSepColor: TColor;
      ResolveStyleColor(LBar.PartStyle('separator', ssNormal).BorderColor, Theme('text.secondary'), LDropSepColor);
      AD2D.DrawVLine(LSepX, Bounds.Top + LPadY, Bounds.Bottom - LPadY, LDropSepColor, 0.8);
    end;
  end;

  { 좌측 패딩 적용 — 단, 아이콘 전용 버튼은 전체 영역 중앙 정렬을 위해 인셋하지 않는다
    (DrawSegmentContent 가 아이콘 전용일 때 ARect 중앙에 그리므로, 인셋하면 중앙이 어긋난다). }
  var LListIcon := ListIcon;
  var LHasIcon := (LListIcon <> nil) or (GetDisplayIcon <> '');
  var LDesignBlank := (csDesigning in LBar.ComponentState) and not LHasIcon;
  var LStyle := FDisplayStyle;
  if LDesignBlank then
  begin
    { 디자인 중 아이콘 없는 항목: 자리가 보이게 옅은 판을 깔고 캡션을 보인다 }
    AD2D.FillRoundRect(Bounds, LItemRadius, LFg, 0.12);
    LStyle := dsTextOnly;
  end;
  var LShowIcon := (LStyle <> dsTextOnly) and LHasIcon;
  var LShowText := (LStyle <> dsIconOnly) and (GetDisplayCaption <> '');
  if not (LShowIcon and not LShowText) then
    Inc(LRect.Left, MulDiv(LBar.ItemPadding, ItemPPI, 96) div 2);

  DrawSegmentContent(AD2D, LRect, GetDisplayCaption, GetDisplayIcon,
    DisplayToButtonDisplay(LStyle), LBar.IconSize, LFg, ItemPPI, taLeftJustify, not (bisDisabled in LState), LListIcon);
end;

{$ENDREGION}

{$REGION 'TToolItems'}

constructor TToolItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TToolItem);
end;

function TToolItems.FindItem(const AName: string): TToolItem;
begin
  Result := TToolItem(Find(AName));
end;

function TToolItems.GetItem(AIndex: Integer): TToolItem;
begin
  Result := TToolItem(inherited Items[AIndex]);
end;

{$ENDREGION}

{$REGION 'TMenuItem'}
procedure TMenuItem.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(False);
  end;
end;

procedure TMenuItem.SetControlHeight(AValue: Integer);
begin
  if FControlHeight <> AValue then
  begin
    FControlHeight := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(True);
  end;
end;

procedure TMenuItem.SetDefault(AValue: Boolean);
begin
  if FDefault <> AValue then
  begin
    FDefault := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다.
      굵은 글씨는 폭이 늘어나므로 팝업 폭 재계산까지 필요하다(AllItems=True). }
    Changed(True);
  end;
end;

procedure TMenuItem.SetBreak(AValue: TMenuBreak);
begin
  if FBreak <> AValue then
  begin
    FBreak := AValue;
    Changed(True);
  end;
end;

procedure TMenuItem.SetRightAligned(AValue: Boolean);
begin
  if FRightAligned <> AValue then
  begin
    FRightAligned := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(True);
  end;
end;

constructor TMenuItem.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
  FEnabled := True;
  FImageIndex := -1;
  FVisible := True;

  { 메뉴는 「고르면 닫힌다」가 관례다 — 연속으로 켜는 체크 목록만 끈다. }
  FCloseOnClick := True;
  FFinishesEdit := True;

  FState := [];
  FAutoHotkeys := maParent;
  FItems := TMenuItems.Create(Self);
end;

constructor TMenuItem.CreateRoot(AItems: TMenuItems);
begin
  Create(nil);

  FItems.Free;
  FItems := AItems;
  FIsRoot := True;
end;

destructor TMenuItem.Destroy;
begin
  { 뿌리의 목록은 메뉴의 것이다 — 놓기만 한다. }
  if FIsRoot then
  begin
    FItems.FRoot := nil;
    FItems := nil;
  end;

  // 명령이 이 항목보다 오래 살면 해제할 때 죽은 항목을 부른다 — 먼저 해지한다.
  if Assigned(FCommand) then
  begin
    FCommand.RemoveFreeObserver(HandleCommandFreed);
    FCommand := nil;
  end;

  FBitmap.Free;
  FItems.Free;
  FEventOwner.Free;

  inherited;
end;

function TMenuItem.EventOwner: TComponent;
begin
  if not Assigned(FEventOwner) then
  begin
    FEventOwner := TComponent.Create(nil);
  end;

  Result := FEventOwner;
end;

procedure TMenuItem.HandleCommandFreed(ACommand: TCommand);
begin
  if FCommand = ACommand then
  begin
    FCommand := nil;
  end;
end;

function TMenuItem.ClickHandler: TMenuClickEvent;
var
  LAction: TBasicAction;   { 클로저가 캡처하므로 var 블록 }
  LCommand: TObject;
  LEvent: TNotifyEvent;
  LFinishes: Boolean;
  LProc: TMenuClickEvent;
begin
  { 주의: <b>액션도 함께 떠 둔다.</b> 팝업은 <see cref="DoClick"/> 을 부르지 않고 이 함수가
    돌려준 것만 실행한다 — 여기서 빠뜨리면 <c>Action</c> 만 걸린 항목은 캡션·단축키·
    활성 상태까지 액션에서 정확히 가져와 놓고 <b>눌러도 아무 일이 없다</b>. 컴파일도
    통과하고 화면도 멀쩡해 눈으로는 잡히지 않는다. 형제인
    <c>TToolItem.InvokeClickHandlers</c> 도 액션을 실행한다. }
  LAction := nil;
  if (FCommand = nil) and (FCommandName = '') then
  begin
    LAction := FAction;
  end;

  LEvent := FOnClick;
  LProc := FClickProc;

  if (LAction = nil) and (not Assigned(LEvent)) and (not Assigned(LProc)) then
  begin
    Exit(nil);
  end;

  { 클로저가 도는 때에는 항목이 없을 수 있다 — 명령도 떠 둔다 }
  LCommand := if Assigned(FCommand) then TObject(FCommand) else LAction;
  LFinishes := FFinishesEdit;

  Result :=
    procedure(ASender: TObject)
    begin
      if LFinishes and not Vcl.Base.Controls.FinishEditBefore(LCommand) then
      begin
        Exit;
      end;

      if LAction <> nil then
      begin
        LAction.Execute;
      end;

      if Assigned(LEvent) then
      begin
        LEvent(ASender);
      end;

      if Assigned(LProc) then
      begin
        LProc(ASender);
      end;
    end;
end;

procedure TMenuItem.Assign(ASource: TPersistent);
begin
  if not (ASource is TMenuItem) then
  begin
    inherited;
    Exit;
  end;

  var LSrc := TMenuItem(ASource);
  CopyPublished(Self, LSrc);

  { AddItem 이 받은 람다 — published 훑기에 걸리지 않는다. }
  FClickProc := LSrc.FClickProc;
  FAutoHotkeys := LSrc.FAutoHotkeys;
  FHelpContext := LSrc.FHelpContext;
end;

function TMenuItem.IsItemsStored: Boolean;
begin
  Result := FItems.Count > 0;
end;

procedure TMenuItem.DoClick(ASender: TObject);
begin
  if FFinishesEdit and not Vcl.Base.Controls.FinishEditBefore(if Assigned(FCommand) then TObject(FCommand) else FAction) then
  begin
    Exit;
  end;

  { 액션이 걸려 있으면 먼저 실행한다 — VCL 이 이 항목을 액션 클라이언트로 보지 않으므로
    여기서 직접 부르지 않으면 아무 일도 일어나지 않는다. }
  if (FAction <> nil) and (FCommand = nil) then
  begin
    FAction.Execute;
  end;

  if Assigned(FOnClick) then
  begin
    FOnClick(ASender);
  end;

  { 익명 메서드 필드는 지역 복사 후 호출 — 실행 중 자기해제(UAF) 방지. }
  var LProc := FClickProc;
  if Assigned(LProc) then
  begin
    LProc(ASender);
  end;

  { 맨 끝 — 메뉴 정의를 다시 읽는 처리기가 이 항목을 해제할 수 있다. }
  if FMenuId <> '' then
  begin
    var LId := FMenuId;
    TMenuManager.Instance.Click(LId, Self);
  end;
end;

procedure TMenuItem.DoPopup;
begin
  { 주의: 자식들의 액션을 여기서 깨운다 — TCustomWinForm.UpdateActions 는 폼·메인메뉴·컨트롤만
    훑어서 컬렉션 항목인 이 아이템에는 영영 닿지 않는다. 펼쳐지기 직전이 유일하게
    확실한 시점이다. }
  for var I := 0 to FItems.Count - 1 do
  begin
    var LAct := FItems[I].Action;
    if LAct <> nil then
    begin
      LAct.Update;
    end;
  end;

  if Assigned(FOnPopup) then
  begin
    FOnPopup(Self);
  end;
end;

procedure TMenuItem.DoUpdateTree;
begin
  { 주의: <b>연결된 액션도 여기서 깨운다.</b> <c>DoPopup</c> 의 <c>Action.Update</c> 는
    <b>최상위 메뉴 항목의 직계 자식</b>에게만 닿는다(TMenuBar 가 펼칠 때 한 번). 그것만으로는
    「보기 → 도구모음」처럼 <b>한 단계 더 들어간</b> 토글 항목의
    <c>TAction.OnUpdate</c> 가 <b>한 번도 불리지 않아 체크가 그려지지 않는다</b>.
    바로 아래 <c>OnUpdate</c> 주석과 같은 이치다 — 한 레벨만 갱신하면 아래가 틀린다.
    갱신은 이 순회 한 곳에서 끝낸다. }
  var LAct := Action;
  if LAct <> nil then
  begin
    LAct.Update;
  end;

  DoUpdate;

  { 자식이 먼저 최신이어야 부모의 GetEnabled 집계가 맞는다. 잎까지 내려간다 —
    중첩 서브메뉴도 같은 이유로 어긋난다. }
  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].DoUpdateTree;
  end;
end;

procedure TMenuItem.DoUpdate;
begin
  if Assigned(FOnUpdate) then
  begin
    FOnUpdate(Self);
  end;
end;

function TMenuItem.GetCommand: TCommand;
begin
  Result := FCommand;
  if Assigned(Result) then
  begin
    Exit;
  end;

  { 디자이너에서 이름만 적어 둔 경우 — 이름으로 해석한다(툴바와 같은 규칙). }
  if FCommandName = '' then
  begin
    Exit(nil);
  end;

  Result := TCommandManager.Instance.Get(FCommandName);
end;

function TMenuItem.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  if FCommandName <> '' then
  begin
    Result := FCommandName;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

function TMenuItem.GetParent: TMenuItem;
begin
  { 부모는 이 항목이 담긴 컬렉션의 주인이다 — 별도 필드로 들고 있으면 디자이너가
    만든 항목에서 비어 버린다. }
  Result := if Collection is TMenuItems then TMenuItems(Collection).Root else nil;
end;

function TMenuItem.IsCaptionStored: Boolean;
begin
  { Command·LangKey 가 붙으면 GetCaption 은 그쪽 값을 돌려준다 — 저장하지 않는다. }
  Result := (GetCommand = nil) and (FLangKey = '') and (FCaption <> '');
end;

function TMenuItem.IsCheckedStored: Boolean;
begin
  Result := (GetCommand = nil) and FChecked;
end;

function TMenuItem.IsEnabledStored: Boolean;
begin
  { 자식 집계·명령·죽은항목 자동비활성이 끼면 GetEnabled 는 자기 값이 아니다. }
  Result := (GetCommand = nil) and (FItems.Count = 0) and (not FEnabled);
end;

function TMenuItem.IsHintStored: Boolean;
begin
  Result := (GetCommand = nil) and (FHint <> '');
end;

function TMenuItem.IsIconNameStored: Boolean;
begin
  Result := (GetCommand = nil) and (FIconName <> '');
end;

function TMenuItem.IsShortcutStored: Boolean;
begin
  Result := (GetCommand = nil) and (FShortcut <> '');
end;

procedure TMenuItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;

    { 주의: 읽기는 게터(자식을 집계)인데 쓰기가 필드 직접이었다 — 코드로 끄면 값만 바뀌고
      메뉴는 그대로 활성으로 보였다. }
    Changed(False);
  end;
end;

procedure TMenuItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;

    { 주의: <b>숨겨도 그대로 보이던 자리</b>다. 항목이 빠지면 폭이 달라지므로 배치까지 다시 잰다. }
    Changed(True);
  end;
end;

procedure TMenuItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TMenuItem.SetSubCaption(const AValue: string);
begin
  if FSubCaption <> AValue then
  begin
    FSubCaption := AValue;
    Changed(False);
  end;
end;

procedure TMenuItem.SetCommand(AValue: TCommand);
begin
  if FCommand = AValue then
  begin
    Exit;
  end;

  { 주의: 명령 객체를 쥐므로 해제 통지를 받는다 — 명령은 매니저가 소유해 Remove 한 번에 사라지고,
    그 뒤에도 이 항목은 그릴 때마다 Caption·Enabled 를 읽는다(UAF). }
  if Assigned(FCommand) then
  begin
    FCommand.RemoveFreeObserver(HandleCommandFreed);
  end;

  FCommand := AValue;
  if Assigned(FCommand) then
  begin
    FCommand.AddFreeObserver(HandleCommandFreed);
  end;

  if Assigned(AValue) then
  begin
    FCommandName := AValue.Name;
  end;
end;

procedure TMenuItem.SetIconNameProp(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TMenuItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

function TMenuItem.GetBitmap: TBitmap;
begin
  { 쓰는 항목만 만든다 — 메뉴 항목은 많고 비트맵을 쓰는 것은 옮겨 온 옛 폼뿐이다. }
  if FBitmap = nil then
  begin
    FBitmap := TBitmap.Create;
    FBitmap.OnChange := BitmapChanged;
  end;

  Result := FBitmap;
end;

procedure TMenuItem.SetBitmap(AValue: TBitmap);
begin
  if (AValue = nil) or AValue.Empty then
  begin
    if Assigned(FBitmap) then
    begin
      FBitmap.Assign(nil);
    end;
  end
  else
  begin
    GetBitmap.Assign(AValue);
  end;
end;

function TMenuItem.IsBitmapStored: Boolean;
begin
  Result := Assigned(FBitmap) and not FBitmap.Empty;
end;

procedure TMenuItem.BitmapChanged(ASender: TObject);
begin
  Changed(False);
end;

function TMenuItem.RootMenu: TPersistent;
begin
  { 맨 위 메뉴까지 올라간다 — 항목이 든 컬렉션의 주인이 항목이면 하위 메뉴다. }
  Result := if Assigned(Collection) then Collection.Owner else nil;
  while Result is TMenuItem do
  begin
    var LParentItem := TMenuItem(Result);
    Result := if Assigned(LParentItem.Collection) then LParentItem.Collection.Owner else nil;
  end;
end;

procedure TMenuItem.SetOnMeasureItem(const AValue: TMenuMeasureItemEvent);
begin
  FOnMeasureItem := AValue;
  Changed(False);
end;

procedure TMenuItem.SetOnDrawItem(const AValue: TMenuDrawItemEvent);
begin
  FOnDrawItem := AValue;
  Changed(False);
end;

function TMenuItem.OwnerDrawn: Boolean;
begin
  if not Assigned(FOnDrawItem) or IsControl then
  begin
    Exit(False);
  end;

  var LMenu := RootMenu;
  Result := ((LMenu is TPopupMenu) and TPopupMenu(LMenu).OwnerDraw) or
    ((LMenu is TMenuBar) and TMenuBar(LMenu).OwnerDraw and not (csDesigning in TMenuBar(LMenu).ComponentState));
end;

procedure TMenuItem.MeasureOwn(AFont: Vcl.Graphics.TFont; var AWidth: Integer; AHeight: Integer);
begin
  if Assigned(FOnMeasureItem) then
  begin
    var LBitmap := TBitmap.Create(1, 1);
    try
      LBitmap.Canvas.Font := AFont;
      FOnMeasureItem(Self, LBitmap.Canvas, AWidth, AHeight);
    finally
      LBitmap.Free;
    end;
  end;

  AWidth := Max(1, AWidth);
  FOwnSize := TSize.Create(AWidth, Max(1, AHeight));
end;

procedure TMenuItem.DrawOwn(AD2D: TD2DCanvas; AFont: Vcl.Graphics.TFont; const AVisible: TRect; ABackColor: TColor;
  ASelected: Boolean);
begin
  var LLook: TOwnerItemLook;
  LLook.Font := AFont;
  LLook.TextColor := Theme(if Enabled then 'text' else 'text.secondary');
  LLook.BackColor := ABackColor;

  var LBounds := FBounds;
  var LCanvas := Vcl.Graphics.TCanvas.Create;
  try
    var LState: TOwnerDrawState := [];
    if ASelected then
    begin
      LState := [odSelected];
    end;

    PaintOwnerDrawn(AD2D, LCanvas, LBounds, AVisible, LState, LLook,
      procedure
      begin
        FOnDrawItem(Self, LCanvas, LBounds, ASelected);
      end);
  finally
    LCanvas.Free;
  end;
end;

function TMenuItem.MenuImages: TImageList;
begin
  Result := nil;

  var LOwner := RootMenu;

  if LOwner is TPopupMenu then
  begin
    Result := TPopupMenu(LOwner).Images;
  end
  else
  if LOwner is TMenuBar then
  begin
    Result := TMenuBar(LOwner).Images;
  end;
end;

{ 제 번호가 없으면 액션의 것 — 제 그림(명령·아이콘 이름·비트맵)을 정한 항목은 빼고. 목록은 언제나 메뉴의 것이다
  (델파이처럼 액션 목록의 Images 는 쓰지 않는다). }
function TMenuItem.ListIndex: Integer;
begin
  Result := FImageIndex;
  if (Result < 0) and (FCommand = nil) and (FIconName = '') and (not Assigned(FBitmap) or FBitmap.Empty) and
    (FAction is TCustomAction) then
  begin
    Result := TCustomAction(FAction).ImageIndex;
  end;
end;

function TMenuItem.HasPicture: Boolean;
begin
  if IconName <> '' then
  begin
    Exit(True);
  end;

  if Assigned(FBitmap) and not FBitmap.Empty then
  begin
    Exit(True);
  end;

  var LIndex := ListIndex;
  if LIndex < 0 then
  begin
    Exit(False);
  end;

  var LImages := MenuImages;
  Result := Assigned(LImages) and LImages.IsValidIndex(LIndex);
end;

procedure TMenuItem.DrawPicture(AD2D: TD2DCanvas; AX, AY, ASize: Integer; AColor: TColor; AAlpha: Single);
begin
  var LIndex := ListIndex;
  var LImages: TImageList := if LIndex >= 0 then MenuImages else nil;
  if Assigned(LImages) and LImages.IsValidIndex(LIndex) then
  begin
    LImages.Draw(AD2D, LIndex, AX, AY, ASize, AColor, AAlpha);
    Exit;
  end;

  var LIconName := IconName;
  if LIconName <> '' then
  begin
    SvgIcons.Draw(LIconName, AD2D, AX, AY, ASize, AColor, AAlpha);
    Exit;
  end;

  if Assigned(FBitmap) and not FBitmap.Empty then
  begin
    { 자리보다 크면 비율대로 줄이고, 작으면 제 크기로 가운데에 }
    var LWidth := FBitmap.Width;
    var LHeight := FBitmap.Height;
    if (LWidth > ASize) or (LHeight > ASize) then
    begin
      var LLonger := Max(LWidth, LHeight);
      LWidth := Max(1, MulDiv(LWidth, ASize, LLonger));
      LHeight := Max(1, MulDiv(LHeight, ASize, LLonger));
    end;

    var LLeft := AX + (ASize - LWidth) div 2;
    var LTop := AY + (ASize - LHeight) div 2;
    var LDest := Rect(LLeft, LTop, LLeft + LWidth, LTop + LHeight);
    if (FBitmap.PixelFormat = pf32bit) and (FBitmap.AlphaFormat <> afIgnored) then
      AD2D.DrawBitmapAlpha(FBitmap, LDest)
    else
      AD2D.DrawBitmap(FBitmap, LDest);
  end;
end;

procedure TMenuItem.SetItems(AValue: TMenuItems);
begin
  FItems.Assign(AValue);
end;

{$ENDREGION}

{$REGION 'TMenuItems'}

function TMenuItems.TEnumerator.GetCurrent: TMenuItem;
begin
  Result := FCollection[FIndex];
end;

function TMenuItems.TEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FCollection.Count;
end;

constructor TMenuItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TMenuItem);
end;

destructor TMenuItems.Destroy;
begin
  { inherited 가 항목을 해제하는 동안에도 항목의 Parent 는 읽힌다 — 뿌리는 그 뒤에 놓는다. }
  inherited;

  FRoot.Free;
end;

function TMenuItems.GetRoot: TMenuItem;
begin
  if Owner is TMenuItem then
  begin
    Exit(TMenuItem(Owner));
  end;

  if not Assigned(FRoot) then
  begin
    FRoot := TMenuItem.CreateRoot(Self);
  end;

  Result := FRoot;
end;

function TMenuItems.Find(const ACaption: string): TMenuItem;
begin
  var LCaption := StripHotkey(ACaption);
  for var I := 0 to Count - 1 do
  begin
    if AnsiSameText(StripHotkey(GetItem(I).Caption), LCaption) then
    begin
      Exit(GetItem(I));
    end;
  end;

  Result := nil;
end;

function TMenuItems.FindByName(const AName: string): TMenuItem;
begin
  for var I := 0 to Count - 1 do
  begin
    if SameText(GetItem(I).Name, AName) then
    begin
      Exit(GetItem(I));
    end;

    Result := GetItem(I).FindByName(AName);
    if Assigned(Result) then
    begin
      Exit;
    end;
  end;

  Result := nil;
end;

function TMenuItems.OwnerComponent: TComponent;
begin
  Result := nil;
  if GetOwner is TComponent then
  begin
    Result := TComponent(GetOwner);
  end;
end;

procedure TMenuItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 하위 메뉴는 부모 <c>TMenuItem</c> 이 소유하므로 바에 닿을 때까지 거슬러 올라간다. }
  var LOwner: TPersistent := GetOwner;
  while Assigned(LOwner) do
  begin
    if LOwner is TCustomBar then
    begin
      TCustomBar(LOwner).InvalidateLayout;

      Exit;
    end;

    { 주의: 메뉴 줄은 TCustomBar 가 아니다 — 빠뜨리면 항목을 넣거나 고쳐도 자리를 다시 재지 않아, 새 항목이 안 보이고
      누를 수도 없다(디자인 중 항목 추가에서도 마찬가지다). }
    if LOwner is TMenuBar then
    begin
      TMenuBar(LOwner).InvalidateLayout;

      Exit;
    end;

    if LOwner is TMenuItem then
    begin
      LOwner := TMenuItem(LOwner).Collection;
      Continue;
    end;

    if LOwner is TMenuItems then
    begin
      LOwner := TMenuItems(LOwner).GetOwner;
      Continue;
    end;

    Break;
  end;
end;

function TMenuItems.Add: TMenuItem;
begin
  Result := TMenuItem(inherited Add);
end;

function TMenuItems.Insert(AIndex: Integer): TMenuItem;
begin
  Result := TMenuItem(inherited Insert(AIndex));
end;

procedure TMenuItems.Add(AItem: TMenuItem);
begin
  if Assigned(AItem) then
    AItem.Collection := Self;
end;

procedure TMenuItems.Insert(AIndex: Integer; AItem: TMenuItem);
begin
  if not Assigned(AItem) then
    Exit;
  AItem.Collection := Self;
  AItem.Index := AIndex;
end;

procedure TMenuItems.Remove(AItem: TMenuItem);
begin
  if Assigned(AItem) and (AItem.Collection = Self) then
    AItem.Collection := nil;
end;

function TMenuItems.IndexOf(AItem: TMenuItem): Integer;
begin
  Result := if Assigned(AItem) and (AItem.Collection = Self) then AItem.Index else -1;
end;

function TMenuItem.GetSubItem(AIndex: Integer): TMenuItem;
begin
  Result := FItems[AIndex];
end;

function TMenuItem.Count: Integer;
begin
  Result := FItems.Count;
end;

procedure TMenuItem.Add(AItem: TMenuItem);
begin
  FItems.Add(AItem);
end;

procedure TMenuItem.Insert(AIndex: Integer; AItem: TMenuItem);
begin
  FItems.Insert(AIndex, AItem);
end;

procedure TMenuItem.Delete(AIndex: Integer);
begin
  FItems.Delete(AIndex);
end;

procedure TMenuItem.Remove(AItem: TMenuItem);
begin
  FItems.Remove(AItem);
end;

function TMenuItem.IndexOf(AItem: TMenuItem): Integer;
begin
  Result := FItems.IndexOf(AItem);
end;

procedure TMenuItem.Clear;
begin
  FItems.Clear;
end;

function TMenuItems.GetEnumerator: TEnumerator;
begin
  Result.FCollection := Self;
  Result.FIndex := -1;
end;

function TMenuItems.GetItem(AIndex: Integer): TMenuItem;
begin
  Result := TMenuItem(inherited Items[AIndex]);
end;

procedure TMenuItems.SetItem(AIndex: Integer; AValue: TMenuItem);
begin
  inherited SetItem(AIndex, AValue);
end;

{$REGION 'TMenuItem(계속)'}

function TMenuItem.AddCmd(const ACmdName: string): TMenuItem;
var
  LCmd: TCommand;
begin
  LCmd := TCommandManager.Instance.Get(ACmdName);
  if LCmd = nil then
  begin
    { 주의: 조용히 nil 을 돌려주면 메뉴에 항목이 통째로 빠진 채로 끝난다 — 이름 오타를
      알아챌 단서가 없었다. }
    TLog.Instance.Warn(SRes(@SBarCommandNotFoundMenuItemSkippedFormat, [ACmdName]), 'BAR');

    Exit(nil);
  end;

  Result := FItems.Add;
  Result.Command := LCmd;
  Result.FClickProc :=
    procedure(ASender: TObject)
    begin
      { 누른 메뉴 항목을 호출자로 밝힌다 — 툴바 경로와 같은 규칙. }
      LCmd.Execute(nil, ASender);
    end;
end;

function TMenuItem.AddItem(const ACaption: string; AOnClick: TMenuClickEvent; const AShortcut: string; const AIcon: string): TMenuItem;
begin
  Result := FItems.Add;
  Result.Caption := ACaption;
  Result.FClickProc := AOnClick;
  Result.Shortcut := AShortcut;
  Result.IconName := AIcon;
end;

function TMenuItem.AddSeparator: TMenuItem;
begin
  Result := FItems.Add;
  Result.Caption := '-';
end;

function TMenuItem.AddControl(AControl: TControl; AHeight: Integer): TMenuItem;
begin
  Result := FItems.Add;
  Result.Control := AControl;
  Result.ControlHeight := AHeight;
end;

function TMenuItem.AddSubmenu(const ACaption: string; const ALangKey: string): TMenuItem;
begin
  Result := FItems.Add;
  Result.Caption := ACaption;
  Result.LangKey := ALangKey;
end;

function TMenuItem.Find(const ACaption: string): TMenuItem;
begin
  Result := FItems.Find(ACaption);
end;

function TMenuItem.FindByName(const AName: string): TMenuItem;
begin
  for var I := 0 to FItems.Count - 1 do
  begin
    if SameText(FItems[I].FName, AName) then
      Exit(FItems[I]);

    var LSub := FItems[I].FindByName(AName);
    if LSub <> nil then
      Exit(LSub);
  end;

  Result := nil;
end;

function TMenuItem.HasChildren: Boolean;
begin
  Result := FItems.Count > 0;
end;

{ 라디오 그룹 배타 선택을 강제하는 Checked 세터.

  주의: 모델에서 처리해야 마우스·키보드·UIA <b>모든 경로</b>가 같은 결과를 낸다. 클릭 핸들러마다
    형제를 끄는 코드를 두면 한 경로만 빠뜨려도 두 개가 동시에 켜진다.

  주의: 형제는 Parent 를 통해 찾는다. 최상위(루트) 항목은 Parent 가 nil 이라 형제를 알 수 없으므로
    루트 레벨 라디오 그룹은 앱이 직접 관리해야 한다(보통 서브메뉴 안에 둔다). }
function TMenuItem.GetChecked: Boolean;
begin
  { 명령에 묶였으면 명령이 진실의 출처 — 같은 명령을 메뉴와 툴바에 함께 걸어도
    체크 상태가 하나로 유지된다. }
  if FCommand <> nil then
  begin
    Exit(FCommand.Checked);
  end;

  if (FAction <> nil) and (FAction is TCustomAction) then
  begin
    Exit(TCustomAction(FAction).Checked);
  end;

  Result := FChecked;
end;

procedure TMenuItem.SetChecked(AValue: Boolean);
begin
  { 명령에 묶였으면 명령 쪽을 바꾼다 — 배타(GroupIndex)도 명령이 처리한다. }
  if FCommand <> nil then
  begin
    FCommand.Checked := AValue;

    Exit;
  end;

  if FChecked = AValue then
  begin
    Exit;
  end;

  FChecked := AValue;

  var LParent := GetParent;
  if (not AValue) or (FGroupIndex <= 0) or (not Assigned(LParent)) then
  begin
    Exit;
  end;

  for var I := 0 to LParent.Items.Count - 1 do
  begin
    var LSibling := LParent.Items[I];
    if (LSibling <> Self) and (LSibling.GroupIndex = FGroupIndex) then
    begin
      LSibling.FChecked := False;   // 필드 직접 — 세터를 타면 재귀한다
    end;
  end;
end;

procedure TMenuItem.SetAction(AValue: TBasicAction);
begin
  if FAction = AValue then
  begin
    Exit;
  end;

  FAction := AValue;

  { 주의: 파괴 알림을 받아야 허상 포인터가 남지 않는다 — 액션이 먼저 죽는 일이 흔하다.
    항목은 컴포넌트가 아니라 컬렉션 항목이라, 알림은 소유 컨트롤이 받아 내려보낸다. }
  if (FAction <> nil) and (Collection is TMenuItems) then
  begin
    var LOwner := TMenuItems(Collection).OwnerComponent;
    if LOwner <> nil then
    begin
      FAction.FreeNotification(LOwner);
    end;
  end;

  Changed(False);
end;

procedure TMenuItem.ActionNotification(AComponent: TComponent);
begin
  if FAction = AComponent then
  begin
    FAction := nil;
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].ActionNotification(AComponent);
  end;
end;

function TMenuItem.GetRadioItem: Boolean;
begin
  Result := FGroupIndex > 0;
end;

procedure TMenuItem.SetRadioItem(AValue: Boolean);
begin
  if AValue then
  begin
    if FGroupIndex = 0 then
    begin
      FGroupIndex := 1;
    end;
  end
  else
  begin
    FGroupIndex := 0;
  end;
end;

function TMenuItem.GetCaption: string;
begin
  if FCommand <> nil then
    Exit(FCommand.Caption);

  { 주의: <b>자기 캡션이 있으면 액션보다 우선한다</b> — VCL TMenuItem 과 같은 규칙이다(캡션을
    직접 지정하면 그 항목의 액션 링크가 끊긴다). 액션을 무조건 앞세우면 .dfm 이 지정한
    캡션과 번역이 <b>저장은 되는데(IsCaptionStored 가 허용한다) 절대 보이지 않는다</b> —
    액션 캡션이 자리표시자면 그 식별자가 메뉴에 그대로 나온다. 여러 항목이 한 액션을 공유하며 캡션만 달리하는 자리가
    실제로 있다. }
  if FCaption <> '' then
    Exit(FCaption);

  if (FAction <> nil) and (FAction is TCustomAction) then
    Exit(TCustomAction(FAction).Caption);

  if FLangKey <> '' then
    Exit(SLang(FLangKey));

  Result := FCaption;
end;

function TMenuItem.OwnEnabled: Boolean;
begin
  if FCommand <> nil then
  begin
    Exit(FCommand.Enabled);
  end;

  if (FAction <> nil) and (FAction is TCustomAction) then
  begin
    Exit(TCustomAction(FAction).Enabled);
  end;

  Result := FEnabled;
end;

function TMenuItem.GetEnabled: Boolean;
begin
  var LOwn := OwnEnabled;

  { UI 원칙(CLAUDE.md): 서브메뉴(자식 있음)는 자식이 모두 비활성이면 부모도 비활성.
    구분선은 집계 제외, 하나라도 활성이면 부모 활성. 중첩 서브메뉴는 자식 GetEnabled 가
    잎→뿌리로 재귀 평가. 부모가 명시적으로 비활성(LOwn=False)이면 그대로 비활성. }
  if FItems.Count > 0 then
  begin
    if not LOwn then
    begin
      Exit(False);
    end;

    { 주의: 메뉴 막대의 맨 위 메뉴는 예외 — 항목이 모두 회색이어도 열린다(Windows 메뉴와 같다). 회색으로 두면
      키보드가 건너뛰고 Alt+글자도 듣지 않아, 지금 무엇을 못 하는지 볼 길이 없었다(파일이 없을 때의 편집 메뉴). }
    if Assigned(Collection) and (Collection.Owner is TMenuBar) then
    begin
      Exit(True);
    end;

    { 주의: OnPopup 으로 펼칠 때 채우는 하위 메뉴(다시 열기·즐겨찾기 열기)는 지금 자식으로 판정하지 않는다 —
      지금 자식은 자리표시(「(목록 없음)」, 회색)일 뿐이라 부모가 회색이 되고, 회색이면 펼쳐지지 않으니
      OnPopup 이 한 번도 불리지 않아 영영 채워지지 않았다. }
    if Assigned(FOnPopup) then
    begin
      Exit(True);
    end;

    for var LChild in FItems do
    begin
      if (not LChild.IsSeparator) and LChild.GetEnabled then
      begin
        Exit(True);
      end;
    end;

    Exit(False);
  end;

  { 주의: 잎 항목에 실행 수단이 없으면 정책에 따라 회색으로 — 눌러도 아무 일이 없는 항목을
    정직하게 보여준다. 위의 재귀와 맞물려, 그런 잎만 가진 서브메뉴도 함께 비활성이 된다.
    (메뉴 아이템은 코드로만 조립되므로 디자인타임 예외가 필요 없다) }
  if LOwn and AutoDisableDeadItems and not HasExecutableTarget then
  begin
    Exit(False);
  end;

  Result := LOwn;
end;

function TMenuItem.HasExecutableTarget: Boolean;
begin
  { 클릭 대상이 아닌 줄 — 실행 수단이 없는 게 정상이다. }
  if GetIsSeparator or Assigned(FControl) then
  begin
    Exit(True);
  end;

  { 주의: Assigned 는 <b>변수만</b> 받는다 — 접근자 결과는 지역변수로 받아 넘긴다. }
  var LCmd := GetCommand;

  { 주의: Action 도 실행 수단이다 — 빠뜨리면 액션만 걸린 항목이 AutoDisableDeadItems 에서
    회색으로 죽는다(TToolItem.HasExecutableTarget 은 처음부터 세고 있었다). }
  { OnPopup 은 펼치는 순간 자식을 만든다 — 지금 자식이 없다고 죽은 항목이 아니다. }
  Result := Assigned(LCmd) or Assigned(FAction) or Assigned(FOnClick) or Assigned(FClickProc) or
    (FItems.Count > 0) or Assigned(FOnPopup) or (FMenuId <> '');
end;

function TMenuItem.GetHint: string;
begin
  if FCommand <> nil then
    Exit(FCommand.Hint);

  if (FAction <> nil) and (FAction is TCustomAction) then
    Exit(TCustomAction(FAction).Hint);

  if FHintKey <> '' then
    Exit(SLang(FHintKey));

  Result := FHint;
end;

function TMenuItem.GetShortcut: string;
begin
  if FCommand <> nil then
    Exit(FCommand.Shortcut);

  { 표시용 문자열로 바꾼다 — SC 는 단축키를 그리기만 하고 처리는 폼·명령 매니저가 한다. }
  if (FAction <> nil) and (FAction is TCustomAction)
    and (TCustomAction(FAction).ShortCut <> 0) then
    Exit(ShortCutToText(TCustomAction(FAction).ShortCut));

  Result := FShortcut;
end;

function TMenuItem.GetIconName: string;
begin
  if FCommand <> nil then
    Exit(FCommand.IconName);

  Result := FIconName;
  { 자기 아이콘이 없으면 액션의 ImageName 으로 물러난다 — 툴바 항목과 같은 규칙. }
  if (Result = '') and (FAction is TCustomAction) then
  begin
    Result := TCustomAction(FAction).ImageName;
  end;
end;

function TMenuItem.GetIsSeparator: Boolean;
begin
  Result := FCaption = '-';
end;

function TMenuItem.IsControl: Boolean;
begin
  Result := Assigned(FControl);
end;

{$ENDREGION}

{$REGION 'TPopupMenu'}

constructor TPopupMenu.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FItems := TMenuItems.Create(Self);
  FToolbarItems := TMenuItems.Create(Self);
  FAutoHotkeys := maManual;
  FAutoPopup := True;
  MenuKeyAddPopup(Self);
end;

destructor TPopupMenu.Destroy;
begin
  MenuKeyRemovePopup(Self);

  FToolbarItems.Free;
  FItems.Free;

  inherited;
end;

function TPopupMenu.AddCmd(const ACmdName: string): TMenuItem;
var
  LCmd: TCommand;
begin
  LCmd := TCommandManager.Instance.Get(ACmdName);
  if LCmd = nil then
  begin
    { 주의: 조용히 nil 을 돌려주면 메뉴에 항목이 통째로 빠진 채로 끝난다 — 이름 오타를
      알아챌 단서가 없었다. }
    TLog.Instance.Warn(SRes(@SBarCommandNotFoundMenuItemSkippedFormat, [ACmdName]), 'BAR');

    Exit(nil);
  end;

  Result := FItems.Add;
  Result.Command := LCmd;
  Result.FClickProc :=
    procedure(ASender: TObject)
    begin
      { 누른 메뉴 항목을 호출자로 밝힌다 — 툴바 경로와 같은 규칙. }
      LCmd.Execute(nil, ASender);
    end;
end;

function TPopupMenu.AddItem(const ACaption: string; AOnClick: TMenuClickEvent; const AShortcut: string; const AIcon: string): TMenuItem;
begin
  Result := FItems.Add;
  Result.Caption := ACaption;
  Result.FClickProc := AOnClick;
  Result.Shortcut := AShortcut;
  Result.IconName := AIcon;
end;

function TPopupMenu.AddSeparator: TMenuItem;
begin
  Result := FItems.Add;
  Result.Caption := '-';
end;

function TPopupMenu.AddControl(AControl: TControl; AHeight: Integer): TMenuItem;
begin
  Result := FItems.Add;
  Result.Control := AControl;
  Result.ControlHeight := AHeight;
end;

function TPopupMenu.AddSubmenu(const ACaption: string; const ALangKey: string): TMenuItem;
begin
  Result := FItems.Add;
  Result.Caption := ACaption;
  Result.LangKey := ALangKey;
end;

procedure TPopupMenu.SetItems(AValue: TMenuItems);
begin
  FItems.Assign(AValue);
end;

procedure TPopupMenu.SetToolbarItems(AValue: TMenuItems);
begin
  FToolbarItems.Assign(AValue);
end;

procedure TPopupMenu.Clear;
begin
  FToolbarItems.Clear;
  FItems.Clear;
end;

function TPopupMenu.AddToolItem(const AIconName, AHint: string; AOnClick: TMenuClickEvent;
  const ACaption: string): TMenuItem;
begin
  Result := FToolbarItems.Add;
  Result.IconName := AIconName;
  Result.Hint := AHint;
  Result.Caption := ACaption;
  Result.FClickProc := AOnClick;
end;

function TPopupMenu.AddToolSeparator: TMenuItem;
begin
  Result := FToolbarItems.Add;
  Result.Caption := '-';
end;

procedure TPopupMenu.DoPopup;
begin
  if Assigned(FOnPopup) then
  begin
    FOnPopup(Self);
  end;
end;

function TPopupMenu.FindByName(const AName: string): TMenuItem;
begin
  Result := FItems.FindByName(AName);
  if not Assigned(Result) then
  begin
    { 위쪽 툴바 줄도 같은 이름 공간으로 본다 — 호출측이 어디에 넣었는지 몰라도 되게. }
    Result := FToolbarItems.FindByName(AName);
  end;
end;

procedure TPopupMenu.Popup(AX, AY: Integer);
begin
  DoPopup;
  ShowBarPopup(Self, AX, AY);
end;

function TPopupMenu.IsItemsStored: Boolean;
begin
  Result := FItems.Count > 0;
end;

function TPopupMenu.IsToolbarItemsStored: Boolean;
begin
  Result := FToolbarItems.Count > 0;
end;

type
  { whether a menu is still there after its clicks }
  TMenuWatch = class(TComponent)
  public
    Menu: TPopupMenu;
    procedure Watch(AMenu: TPopupMenu);
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  end;

procedure TMenuWatch.Watch(AMenu: TPopupMenu);
begin
  Menu := AMenu;
  AMenu.FreeNotification(Self);
end;

procedure TMenuWatch.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = Menu) then
    Menu := nil;
end;

function TPopupMenu.PopupContext(AControl: TControl; const AScreenPt: TPoint): Boolean;
begin
  if not FAutoPopup then
    Exit(False);
  SetPopupComponent(AControl);
  if (FDefaultItems = dmNone) or not Assigned(DefaultMenuFiller) then
  begin
    Popup(AScreenPt.X, AScreenPt.Y);
    Exit(True);
  end;

  { the control's own items for as long as the menu is open }
  var Own := FItems.Count;
  var Alive := TMenuWatch.Create(nil);
  var Kept: TObject := nil;
  try
    Alive.Watch(Self);
    Kept := DefaultMenuFiller(AControl, Self, AControl.ScreenToClient(AScreenPt));
    var Added: TArray<TMenuItem> := nil;
    for var I := Own to FItems.Count - 1 do
      Added := Added + [FItems[I]];
    var Line: TMenuItem := nil;
    if (Own > 0) and (Length(Added) > 0) then
      Line := AddSeparator;
    if FDefaultItems = dmBefore then
    begin
      for var I := 0 to High(Added) do
        Added[I].Index := I;
      if Assigned(Line) then
        Line.Index := Length(Added);
    end
    else if Assigned(Line) then
      Line.Index := Own;
    try
      Popup(AScreenPt.X, AScreenPt.Y);
    finally
      { the program may have freed this menu in a click }
      if Assigned(Alive.Menu) then
      begin
        for var I := 0 to High(Added) do
          Added[I].Free;
        Line.Free;
      end;
    end;
  finally
    Alive.Free;
    Kept.Free;
  end;
  Result := True;
end;

procedure TPopupMenu.SetPopupComponent(AValue: TComponent);
begin
  if FPopupComponent = AValue then
  begin
    Exit;
  end;

  if Assigned(FPopupComponent) then
  begin
    FPopupComponent.RemoveFreeNotification(Self);
  end;

  FPopupComponent := AValue;
  if Assigned(FPopupComponent) then
  begin
    FPopupComponent.FreeNotification(Self);
  end;
end;

procedure TPopupMenu.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FPopupComponent) then
  begin
    FPopupComponent := nil;
  end;

  if (AOperation = opRemove) and (AComponent = FImages) then
  begin
    FImages := nil;
  end;
end;

procedure TPopupMenu.SetImages(AValue: TImageList);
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
end;

{$ENDREGION}

{$REGION 'TToolBar'}

{ 주의: <b>툴바마다 Application.OnIdle 을 사슬로 잡지 않는다 — 해제 순서에 취약하다.</b>

  각 툴바가 <c>FPrevIdle := Application.OnIdle; Application.OnIdle := IdleUpdate;</c>
  로 <b>자기 앞의 핸들러를 안고</b> 사슬을 잇는 방식은 해제가 <b>정확히 역순(LIFO)</b>
  일 때만 성립한다. A→B→C 로 걸린 뒤 <b>B 가 먼저 해제</b>되면 <c>OnIdle := B.FPrevIdle(=A)</c>
  가 되어 사슬에서 C 가 빠지고, 나중에 C 가 해제될 때 <c>OnIdle := C.FPrevIdle(=B)</c> 로
  <b>이미 해제된 B</b> 가 되살아난다. 그 뒤 유휴마다 해제된 툴바의 <c>Items.Count</c> 를 읽어
  <b>System.Classes.TCollection.GetCount 에서 AV</b> 가 난다(문서 탭을 여닫으면 파괴 순서가
  LIFO 가 아니다). <c>csDestroying</c> 검사는 <b>이미 해제된 메모리</b>를 막지 못한다.

  그래서 <b>전역 훅 하나 + 살아 있는 툴바 목록</b>을 쓴다. 걸고 푸는 순서가 어떻든 목록에서
  빠지면 그만이고, 원래 핸들러는 <b>마지막 툴바가 사라질 때</b> 한 번만 되돌린다. }
{ 살아 있는 툴바 목록 — 유휴 갱신 대상. 걸고 푸는 순서와 무관하게 안전하다. }
procedure TBarIdleHook.Idle(ASender: TObject; var ADone: Boolean);
begin
  if Assigned(GIdleBars) then
  begin
    { 주의: 갱신 중에 툴바가 해제되면 목록이 줄어든다 — 매 틱 사본(ToArray)을 뜨고
      IndexOf 로 생존을 확인하면 틱마다 할당 + 툴바 수의 제곱이 든다. 그래서 <b>뒤에서
      앞으로</b> 돌며 매번 목록에서 다시 읽는다: 목록에 없는(해제된) 툴바는 애초에 집히지
      않고, 앞쪽이 빠져 한 칸 밀리면 같은 툴바를 한 번 더 갱신할 뿐이다(무해).
      주의: 틱 간격을 두는 스로틀은 넣지 않았다 — OnIdle 은 메시지가 끊기면 다시 오지 않으므로,
      건너뛴 틱의 상태 변화가 다음 입력 때까지 화면에 반영되지 않는다. }
    var I := GIdleBars.Count - 1;
    while I >= 0 do
    begin
      if I < GIdleBars.Count then
      begin
        var LBar := GIdleBars[I];

        // 보이지 않는 툴바의 항목 상태는 아무도 보지 않는다. 다시 보일 때 다음 유휴 틱이 맞춘다.
        if LBar.Showing then
        begin
          LBar.IdleUpdate(ASender, ADone);
        end;
      end;

      Dec(I);
    end;
  end;

  if Assigned(GPrevIdle) then
  begin
    GPrevIdle(ASender, ADone);
  end;
end;

function TToolBar.IsItemsStored: Boolean;
begin
  { 자식 컨트롤을 맡아 만든 호스트 항목은 쓰지 않는다 — 폼 파일에는 컨트롤이 있다 }
  Result := False;
  for var I := 0 to Items.Count - 1 do
    if not Items[I].IsTransientItem then
      Exit(True);
end;

function TToolItem.IsTransientItem: Boolean;
begin
  { 호스트 항목과, 바가 스스로 만들어 관리하는 ⋯ 넘침 항목은 파일에 쓰지 않는다 — 읽을 때 바가 다시 만든다 }
  Result := FAuto or FBuiltIn or ((GetBar <> nil) and (GetBar.FOverflowItem = Self));
end;

procedure TToolItem.MarkBuiltIn;
begin
  FBuiltIn := True;
end;

function TToolBar.GetHostSlots: string;
begin
  Result := '';
  var LItems := GetToolItems;
  if not Assigned(LItems) then
    Exit(FHostSlots);
  for var I := 0 to LItems.Count - 1 do
    if LItems[I].FAuto and Assigned(LItems[I].FControl) and (LItems[I].FControl.Name <> '') then
    begin
      if Result <> '' then
        Result := Result + ',';
      Result := Result + LItems[I].FControl.Name + '=' + IntToStr(I);
    end;
  if (Result = '') and (FHostSlots <> '') then
    Result := FHostSlots;
end;

function TToolBar.IsHostSlotsStored: Boolean;
begin
  Result := GetHostSlots <> '';
end;

procedure TToolBar.SetHostSlots(const AValue: string);
begin
  FHostSlots := AValue;
end;

function TToolBar.GetArrangeChildren: Boolean;
begin
  Result := FArrangeChildren or (csDesigning in ComponentState);
end;

procedure TToolBar.SetArrangeChildren(AValue: Boolean);
begin
  if FArrangeChildren = AValue then
    Exit;
  FArrangeChildren := AValue;
  InvalidateLayout;
end;

procedure TToolBar.LayoutChildren;
begin
  inherited;
  { 자식이 들어오거나 나가거나 옮겨졌다(또는 바의 크기가 바뀌었다) — 다음 그리기 전에 다시 놓는다 }
  if not FInHostLayout and GetArrangeChildren and Assigned(GetToolItems) then
    InvalidateLayout;
end;

function TToolBar.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := inherited DesignItemAt(AX, AY);
  { a hosted child is a control of the form, picked and dragged as itself — not an inner item of the bar }
  if (Result is TToolItem) and (TToolItem(Result).FControl <> nil) then
    Result := nil;
end;

procedure TToolBar.ChildBoundsChanged(AChild: TControl);
begin
  inherited;
  { 끌어 옮긴 자식 — 배치가 자기 손으로 놓는 SetBounds 는 제외하고, 다음 그리기에서 순서를 다시 본다 }
  if not FInHostLayout and GetArrangeChildren and Assigned(GetToolItems) then
    InvalidateLayout;
end;

procedure TToolBar.Loaded;
begin
  inherited;
  { 옛 파일에 남은 ⋯ 넘침 항목 — 바가 필요할 때 스스로 만든다. 읽힌 것은 일반 항목처럼 줄 한가운데 끼어 순서를 흩는다 }
  for var I := Items.Count - 1 downto 0 do
  begin
    var LStale := Items[I];
    if (LStale <> FOverflowItem) and (LStale.FItemType = tisDropdown) and (LStale.Align = taRightJustify) and
      (LStale.IconName = 'more-horizontal') then
      Items.Delete(I);
  end;
  { 폼 파일에서 자식이 읽혔다: 코드로 만든 툴바가 아니라 컨트롤을 늘어놓는 툴바다 }
  if ControlCount > 0 then
    FArrangeChildren := True;
  InvalidateLayout;
end;

procedure TToolBar.AdoptChildren;
begin
  if not GetArrangeChildren then
    Exit;
  var LItems := GetToolItems;
  if not Assigned(LItems) then
    Exit;

  { 떠난(또는 해제된) 자식의 호스트 항목을 거둔다 — 컨트롤은 폼이 소유하므로 항목이 해제하지 않는다 }
  for var I := LItems.Count - 1 downto 0 do
  begin
    var LGone := LItems[I];
    if LGone.FAuto and ((LGone.FControl = nil) or (LGone.FControl.Parent <> Self)) then
    begin
      LGone.FControl := nil;
      LItems.Delete(I);
    end;
  end;

  { 끌어 옮긴 자식은 놓인 자리의 순서로 — 배치가 한 번 끝난 뒤 자리를 벗어난 것만 }
  if Orientation = tboHorizontal then
    for var I := 0 to LItems.Count - 1 do
    begin
      var LMoved := LItems[I];
      if LMoved.FAuto and Assigned(LMoved.FControl) and not LMoved.Bounds.IsEmpty and
        (Abs(Round(LMoved.FControl.Left) - LMoved.Bounds.Left) > MulDiv(3, CurrentPPI, 96)) then
      begin
        var LCenter := Round(LMoved.FControl.Left + LMoved.FControl.Width / 2);
        var LAt := 0;
        for var J := 0 to LItems.Count - 1 do
          if (J <> I) and not LItems[J].Bounds.IsEmpty and
            ((LItems[J].Bounds.Left + LItems[J].Bounds.Right) div 2 < LCenter) then
            Inc(LAt);
        LMoved.Index := LAt;
        Break;
      end;
    end;

  { 새 자식을 맡는다 — 놓인 자리(Left)의 순서에 끼운다 }
  var LSlotted := TList<TToolItem>.Create;
  var LSlotIndex := TList<Integer>.Create;
  try
  for var C := 0 to ControlCount - 1 do
  begin
    var LChild := Controls[C];
    var LKnown := False;
    for var J := 0 to LItems.Count - 1 do
      if LItems[J].FControl = LChild then
      begin
        LKnown := True;
        Break;
      end;
    if LKnown then
      Continue;

    { 주의: 호스트 항목이 자리의 유일한 주인이다 — Align 이 남으면 정렬이 자식을 가장자리로 끌고 간다 }
    LChild.Align := alNone;
    LChild.FreeNotification(Self);

    var LNew := TToolItem(LItems.Add);
    LNew.FItemType := tisControlHost;
    LNew.FAuto := True;
    LNew.FControl := LChild;

    { 파일에 자리가 적힌 자식은 아래에서 한꺼번에 앉힌다 }
    var LSlot := HostSlotOf(LChild.Name);
    if LSlot >= 0 then
    begin
      LSlotted.Add(LNew);
      LSlotIndex.Add(LSlot);
      Continue;
    end;

    { 놓인 자리(왼쪽 가장자리)의 순서로, 같은 자리면 뒤에 — 한꺼번에 읽힌 자식(폼 파일)은 만든 차례대로 }
    var LLeft := Round(LChild.Left);
    var LAt := 0;
    for var J := 0 to LItems.Count - 1 do
      if LItems[J] <> LNew then
      begin
        var LOther := LItems[J];
        var LOtherLeft := if Assigned(LOther.FControl) then Round(LOther.FControl.Left)
          else if not LOther.Bounds.IsEmpty then LOther.Bounds.Left
          else MaxInt;
        if LOtherLeft <= LLeft then
          Inc(LAt);
      end;
    LNew.Index := LAt;
  end;

  { 자리가 적힌 자식 — 번호가 작은 것부터 앉히면 큰 번호의 자리가 비지 않는다 }
  while LSlotted.Count > 0 do
  begin
    var LFirst := 0;
    for var J := 1 to LSlotted.Count - 1 do
      if LSlotIndex[J] < LSlotIndex[LFirst] then
        LFirst := J;
    LSlotted[LFirst].Index := Min(LSlotIndex[LFirst], LItems.Count - 1);
    LSlotted.Delete(LFirst);
    LSlotIndex.Delete(LFirst);
  end;
  finally
    LSlotted.Free;
    LSlotIndex.Free;
  end;
  { 읽은 자리표는 한 번 쓰면 끝 — 이후는 항목 순서가 원천이다 }
  FHostSlots := '';
end;

function TToolBar.HostSlotOf(const AName: string): Integer;
begin
  Result := -1;
  if (AName = '') or (FHostSlots = '') then
    Exit;
  for var LPair in FHostSlots.Split([',']) do
  begin
    var LEq := Pos('=', LPair);
    if (LEq > 1) and SameText(Copy(LPair, 1, LEq - 1), AName) then
      Exit(StrToIntDef(Copy(LPair, LEq + 1, MaxInt), -1));
  end;
end;

procedure TToolBar.HookIdle;
begin
  if FIdleHooked or (csDesigning in ComponentState) or not Assigned(Application) then
  begin
    Exit;
  end;

  if GIdleBars = nil then
  begin
    GIdleBars := TList<TToolBar>.Create;
  end;

  if not GIdleHooked then
  begin
    { 주의: 앱이나 TCommandManager 가 걸어 둔 유휴 처리를 삼키지 않도록 보관해 이어 부른다. }
    if GIdleHook = nil then
    begin
      GIdleHook := TBarIdleHook.Create;
    end;

    GPrevIdle := Application.OnIdle;
    Application.OnIdle := GIdleHook.Idle;
    GIdleHooked := True;
  end;

  GIdleBars.Add(Self);
  FIdleHooked := True;
end;

procedure TToolBar.UnhookIdle;
begin
  if not FIdleHooked then
  begin
    Exit;
  end;

  FIdleHooked := False;

  if Assigned(GIdleBars) then
  begin
    GIdleBars.Remove(Self);
  end;

  { 마지막 하나가 빠질 때만 원래 핸들러로 되돌린다.

    주의: <b>그것도 내가 아직 걸려 있을 때만</b>이다. 이 훅이 걸린 뒤에 누가 위에 얹혔으면
    (<c>TCommandManager.HookIdle</c> 이 그렇다) 무조건 되돌리는 순간 <b>그 사람의 훅을
    덮어쓴다</b>. 그러면 그가 보관한 「이전 핸들러」가 바로 우리 것이라, 나중에 그가 풀 때
    <b>이미 푼 우리가 되살아난다</b> — 위의 사슬 문제와 <b>같은 결함</b>이 방향만 바꿔 나타난다.
    되돌리지 못했으면 <c>GPrevIdle</c> 을 비우지 않는다(사슬을 이어야 한다). 목록이
    비어 있으므로 <c>TBarIdleHook.Idle</c> 은 통과 지점으로만 남는다. }
  if GIdleHooked and ((GIdleBars = nil) or (GIdleBars.Count = 0)) then
  begin
    var LStillOurs := False;
    if Assigned(Application) and Assigned(GIdleHook) then
    begin
      { 주의: <c>TMethod(식)</c> 은 캐스트할 수 없다(E2089) — 메서드 포인터 <b>변수</b>로 받는다. }
      var LCurEvt: TIdleEvent := Application.OnIdle;
      var LOursEvt: TIdleEvent := GIdleHook.Idle;
      LStillOurs := (TMethod(LCurEvt).Code = TMethod(LOursEvt).Code) and
        (TMethod(LCurEvt).Data = TMethod(LOursEvt).Data);
    end;

    if LStillOurs then
    begin
      Application.OnIdle := GPrevIdle;
      GPrevIdle := nil;
      GIdleHooked := False;
    end;
  end;
end;

procedure TToolBar.CMShowingChanged(var AMsg: TMessage);
begin
  inherited;

  { 주의: 유휴 갱신은 보이지 않는 툴바를 건너뛴다(bc97f3927). 그대로 두면 다시 보일 때 숨어 있던
    동안의 옛 상태(꺼져야 할 단추가 켜진 채)로 한 번 그려지고, 다음 유휴 틱에야 맞춰진다 —
    메시지가 끊기면 그 틱은 다음 입력 때까지 오지 않는다. 보이는 순간 한 번 맞춰 두면 첫 그리기가
    이미 맞은 상태다(창은 방금 보였고 WM_PAINT 는 아직 큐에 있다). }
  if Showing and FIdleHooked and not (csDestroying in ComponentState) then
  begin
    UpdateActions;
  end;
end;

procedure TToolBar.IdleUpdate(ASender: TObject; var ADone: Boolean);
begin
  if not (csDestroying in ComponentState) then
  begin
    UpdateActions;
  end;
end;

procedure TToolBar.UpdateActions;
var
  LChanged: Boolean;
begin
  LChanged := False;
  { 처리기가 이 툴바를 없앴으면 목록에 없다 }
  var LOnIdleList := FIdleHooked;

  { 주의: 앱의 갱신 처리기(액션 OnUpdate·항목 OnUpdate)가 이 툴바의 항목을 다시 짤 수 있다 — 상한을 고정한 for 는 범위 밖을
    읽고, 처리기 뒤에 붙잡아 둔 항목에 쓰면 해제된 항목에 쓴다. 매번 개수를 다시 보고, 처리기 뒤에는 그 자리가 아직 그
    항목인지 확인한다. }
  var I := 0;
  while I < Items.Count do
  begin
    var LItem := Items[I];
    var LAct := LItem.Action;
    if LAct = nil then
    begin
      { 주의: 액션이 없는 항목은 OnUpdate 로 앱에 기회를 준다 — 액션이 있으면 그쪽이
        상태의 원천이므로 부르지 않는다(둘 다 쓰면 어느 쪽이 이겼는지 알 수 없다).
        상태를 바꾸면 항목 세터가 Changed 를 불러 바가 스스로 다시 그린다. }
      var LSource := Pointer(LItem);
      try
        LItem.DoUpdate;
        UpdateWorked(LSource);
      except
        { 폼의 유휴 갱신과 같다 — 같은 내용은 한 번만 알리고 다음 항목으로 간다 }
        on E: Exception do
          UpdateFailed(LSource, E);
      end;
      if LOnIdleList and (GIdleBars.IndexOf(Self) < 0) then
        Exit;
      Inc(I);

      Continue;
    end;

    var LWasEnabled := LItem.Enabled;
    var LWasChecked := LItem.Checked;
    var LWasVisible := LItem.Visible;

    UpdateItemAction(LAct);
    if LOnIdleList and (GIdleBars.IndexOf(Self) < 0) then
      Exit;

    if (I >= Items.Count) or (Items[I] <> LItem) then
    begin
      // 처리기가 목록을 바꾼 경우 — 다음 유휴에 새 목록으로 다시 돈다.
      LChanged := True;

      Break;
    end;

    { 액션이 상태의 원천이다 — 보임도 따른다(VCL 의 액션 연결과 같다). }
    if LAct is TCustomAction then
    begin
      LItem.Enabled := TCustomAction(LAct).Enabled;
      LItem.Checked := TCustomAction(LAct).Checked;
      LItem.Visible := TCustomAction(LAct).Visible;
    end;

    if (LWasEnabled <> LItem.Enabled) or (LWasChecked <> LItem.Checked) or (LWasVisible <> LItem.Visible) then
    begin
      LChanged := True;
    end;

    Inc(I);
  end;

  { 주의: 이 주석은 오래 "TToolItem.Enabled 는 세터가 없어 스스로 다시 그리지 않는다" 고
    적고 있었으나 <b>지금은 세터가 Changed 를 부른다</b>(TBarItem). 그래도 한 번에
    여러 항목이 바뀌는 자리라 묶어서 한 번만 무효화하는 편이 싸다. }
  if LChanged then
  begin
    Invalidate;
  end;
end;

constructor TToolBar.Create(AOwner: TComponent);
begin
  inherited;

  HookIdle;

  { windowed 자식 컨트롤(폰트 콤보/스타일 그룹/색버튼) 호스팅을 위해 자식 수용을 허용한다.
    베이스가 이미 부여했더라도 중복은 무해하다. }
  ControlStyle := ControlStyle + [csAcceptsControls];
  FIconSize := 16;
  FItemPadding := CBarItemPaddingH;
  FIndent := 0;
  FAutoOverflow := True;
  FFocusIndex := -1;

  { 주의: 툴바 전체가 <b>탭 스톱 하나</b>다(윈도우 툴바·WAI-ARIA 와 같은 규칙).
    항목 사이는 화살표로 옮기고, Tab 은 툴바를 빠져나간다. }
  TabStop := True;
  Height := FIconSize + 8;
  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 폭이 0 이면 폼에서 보이지 않는다. }
  Width := 300;
  ShowHint := True;

  { ItemRemoved 의 지연 Free(TThread.Queue) 클로저가 참조하는 생존 토큰.
    Destroy 에서 False 로 전환해, 지연 Free 가 실행되기 전에 본체가 먼저 파괴되어
    호스팅 자식이 컴포넌트 소유권 자동 해제로 이미 사라진 경우 이중 해제를 막는다. }
  FAliveToken := TAsync.NewAliveToken;
end;

destructor TToolBar.Destroy;
begin
  UnhookIdle;
  FreeAndNil(FPendingControlFree);

  { FreeAndNil(FItems)(베이스 소멸자, inherited 경유) 가 이어지기 전에 먼저 두 가지를
    끊는다:
    ① FInDestroy — 이후 ItemRemoved 호출은 전부 소멸 경로이므로 동기 Free 로 분기시켜
       호스팅 자식을 즉시 해제(뒤따르는 TComponent.Destroy 의 소유 컴포넌트 자동 해제와
       겹치지 않도록 FControl 을 nil 로 끊어둔다).
    ② FAliveToken — 이 시점 이전에 이벤트 유발 삭제로 지연 큐잉된 Free 클로저가 아직
       남아있다면, 그 사이 본체가 파괴되어 호스팅 자식이 이미 컴포넌트 소유권 자동
       해제로 사라졌을 수 있으므로 False 로 전환해 뒤늦게 실행되는 클로저가 dangling
       포인터를 다시 Free 하지 않게 막는다(SCWebBrowser 패턴과 동일하게 토큰은
       참조 계수라 클로저가 쥐고 있어도 마지막 참조가 사라질 때 해제된다). }
  FInDestroy := True;

  if FAliveToken <> nil then
  begin
    FAliveToken.Alive := False;
    FAliveToken := nil;
  end;

  inherited;
end;

function TToolBar.CreateItems: TBarItems;
begin
  Result := TToolItems.Create(Self);
end;

function TToolBar.GetOrientation: TToolBarOrientation;
begin
  if inherited Orientation = boVertical then
    Result := tboVertical
  else
    Result := tboHorizontal;
end;

procedure TToolBar.SetOrientation(AValue: TToolBarOrientation);
begin
  if AValue = tboVertical then
    inherited Orientation := boVertical
  else
    inherited Orientation := boHorizontal;

  { 주의: 생성자 밖에서 주는 크기는 VCL 이 올려 주지 않는다 — IconSize 는 96DPI 논리값이다. }
  if inherited Orientation = boVertical then
    Width := Sc(FIconSize + 8)
  else
    Height := Sc(FIconSize + 8);
end;

function TToolBar.FindByName(const AName: string): TToolItem;
begin
  Result := GetToolItems.FindItem(AName);
end;

procedure TToolItem.SetHint(const AValue: string);
begin
  inherited SetHint(AValue);

  { 컨트롤을 담은 항목이면 그 컨트롤이 힌트의 실제 주인이다 — 마우스가 거기 있으므로
    VCL 이 묻는 대상도 그쪽이다(선언부 주석 참조). }
  if not Assigned(FControl) then
  begin
    Exit;
  end;

  FControl.Hint := AValue;
  FControl.ShowHint := AValue <> '';
end;

function TToolBar.GetToolItems: TToolItems;
begin
  // 베이스 FItems는 CreateItems가 TToolItems를 생성하므로 안전한 다운캐스트
  Result := TToolItems(inherited Items);
end;

function TToolBar.GetToolItem(AIndex: Integer): TToolItem;
begin
  Result := Items[AIndex];
end;

procedure TToolBar.SetItems(const AValue: TToolItems);
begin
  // DFM 스트리밍 시 IDE가 세터를 통해 컬렉션을 복사합니다
  GetToolItems.Assign(AValue);
end;

procedure TToolBar.SetIndent(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FIndent <> AValue then
  begin
    FIndent := AValue;
    InvalidateLayout;
    Invalidate;
  end;
end;

function TToolBar.GetContentIndent: Integer;
begin
  Result := FIndent;
end;

procedure TToolBar.ApplyEdgeLines;
begin
  { 주의: <b>선을 여기서 직접 긋지 않는다.</b> 한 변만 긋는 일은 이미
    <c>BorderEdges</c>(+<c>Border</c> 의 색·굵기)가 하고 있고 <c>DrawBorderEdges</c> 가
    그린다 — 여기서 또 그으면 같은 선을 두 곳이 그리게 되어, 색·굵기·DPI 규칙이
    갈라진다. <c>TopLine</c>/<c>BottomLine</c> 은 그 집합으로 가는 <b>편한 이름</b>일 뿐이다.
    주의: 좌우 변은 건드리지 않는다 — 사용자가 <c>BorderEdges</c> 로 따로 켠 것을 지우지 않게. }
  var LEdges := BorderEdges - [beTop, beBottom];

  if FTopLine then
  begin
    Include(LEdges, beTop);
  end;

  if FBottomLine then
  begin
    Include(LEdges, beBottom);
  end;

  BorderEdges := LEdges;
end;

procedure TToolBar.SetBottomLine(AValue: Boolean);
begin
  if FBottomLine <> AValue then
  begin
    FBottomLine := AValue;
    ApplyEdgeLines;
  end;
end;

procedure TToolBar.SetItemPadding(AValue: Integer);
begin
  if FItemPadding <> AValue then
  begin
    FItemPadding := AValue;
    { 주의: 패딩은 아이템 폭에 들어간다 — 다시 그리기 전에 배치를 무효화해야 한다. }
    Invalidate;
  end;
end;

procedure TToolBar.SetTopLine(AValue: Boolean);
begin
  if FTopLine <> AValue then
  begin
    FTopLine := AValue;
    ApplyEdgeLines;
  end;
end;

procedure TToolBar.SetIconSize(AValue: Integer);
begin
  if AValue < 12 then
    AValue := 12;

  if AValue > 32 then
    AValue := 32;

  if FIconSize <> AValue then
  begin
    FIconSize := AValue;
    if inherited Orientation = boVertical then
      Width := Sc(FIconSize + 8)
    else
      Height := Sc(FIconSize + 8);
    InvalidateLayout;
  end;
end;

function TToolBar.AddButton(const AIconName: string; AOnExecute: TProc): TToolItem;
begin
  Result := TToolItem(Items.Add);
  Result.ItemType := tisButton;
  Result.IconName := AIconName;
  Result.OnExecute := AOnExecute;

  InvalidateLayout;
end;

function TToolBar.AddButton(ACommand: TCommand): TToolItem;
begin
  Result := TToolItem(Items.Add);
  Result.ItemType := tisButton;
  if ACommand <> nil then
    Result.CommandName := ACommand.Name;

  InvalidateLayout;
end;

function TToolBar.AddCommandItem(const ACommandName: string): TToolItem;
begin
  Result := TToolItem(Items.Add);
  Result.ItemType := tisButton;
  Result.CommandName := ACommandName;

  InvalidateLayout;
end;

function TToolBar.AddDropdown(const ACaption: string): TBarDropdownItem;
begin
  Result := TToolItem(Items.Add);
  Result.ItemType := tisDropdown;
  Result.Caption := ACaption;
  Result.DisplayStyle := dsIconAndText;   { 캡션 있는 드롭다운은 아이콘+텍스트 }

  InvalidateLayout;
end;

function TToolBar.AddSplitButton(const AIconName: string; AOnExecute: TProc): TBarDropdownItem;
begin
  Result := TToolItem(Items.Add);
  Result.ItemType := tisDropdown;
  Result.IconName := AIconName;
  Result.OnExecute := AOnExecute;

  InvalidateLayout;
end;

function TToolBar.AddSeparator: TToolSeparator;
begin
  Result := TToolItem(Items.Add);
  Result.ItemType := tisSeparator;
  Result.Width := CSeparatorWidth;

  InvalidateLayout;
end;

function TToolBar.AddSpacer(AWidth: Integer): TToolItem;
begin
  Result := TToolItem(Items.Add);
  Result.ItemType := tisSpacer;
  Result.Width := AWidth;   // 0 = 스프링(잔여 공간 흡수), >0 = 고정 간격

  InvalidateLayout;
end;

function TToolBar.ItemAutoWidth(const AItem: TBarItem): Boolean;
begin
  // Width=0 스페이서를 스프링으로 판정 — 베이스 DoItemLayout 이 잔여 공간을 균등 분배한다.
  Result := (AItem is TToolItem)
    and (TToolItem(AItem).ItemType = tisSpacer)
    and (AItem.Width = 0);
end;

function TToolBar.AddText(const ACaption: string): TToolText;
begin
  Result := TToolItem(Items.Add);
  Result.ItemType := tisText;
  Result.Caption := ACaption;

  InvalidateLayout;
end;

function TToolBar.AddToggle(const ACaption: string; AOnChanged: TProc<Boolean>): TToolToggleButton;
begin
  Result := TToolItem(Items.Add);
  Result.ItemType := tisToggle;
  Result.Caption := ACaption;
  Result.DisplayStyle := dsIconAndText;   { 캡션 있는 토글은 아이콘+텍스트 }
  Result.OnChanged := AOnChanged;

  InvalidateLayout;
end;

procedure TToolBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  // 해제를 미뤄 둔 컨트롤이 먼저 해제됐다 — 목록에서 빼서 다시 해제하지 않게 한다.
  if (AOperation = opRemove) and (FPendingControlFree <> nil) and (AComponent is TControl) then
  begin
    FPendingControlFree.Remove(TControl(AComponent));
  end;

  { 주의: Notification 은 아이템 컬렉션이 <b>아직 없거나 이미 사라진</b> 시점에도 불린다 —
    생성자에서 자식이 붙을 때, 그리고 소멸 중에. 확인 없이 Items 를 만지면 AV 가 나고,
    그 AV 는 폼 생성 도중에 터져 원래 원인을 덮어쓴다. }
  if AOperation <> opRemove then
  begin
    Exit;
  end;

  { 주의: Assigned 는 변수만 받는다 — 함수 결과를 바로 넣으면 E2036. }
  var LItems := GetToolItems;
  if not Assigned(LItems) then
  begin
    Exit;
  end;

  for var I := 0 to LItems.Count - 1 do
  begin
    if LItems[I].Control = AComponent then
    begin
      { 폼이 닫힐 때(소멸 중)도 참조는 끊는다 — 폼 소유 컨트롤은 폼이 툴바보다 먼저 해제하는데, 남겨 두면
        소멸자의 ItemRemoved 가 한 번 더 해제한다. 배치는 다시 하지 않는다. }
      if csDestroying in ComponentState then
      begin
        LItems[I].FControl := nil;
        Continue;
      end;

      LItems[I].Control := nil;
      { 맡은 자식이 해제됐다: 다음 배치에서 그 항목을 거둔다 }
      if LItems[I].FAuto then
        InvalidateLayout;
    end;
  end;
end;

function TToolBar.AddControlHost(AControl: TControl; AWidth: Integer): TToolItem;
begin
  Result := TToolItem(Items.Add);
  Result.FItemType := tisControlHost;

  if Assigned(AControl) then
  begin
    AControl.Parent := Self;   // Parent 를 가장 먼저 — 윈도우 핸들 확보

    { 주의: <b>Align 은 반드시 Parent 대입 뒤에 끈다.</b> 호스트 항목이 컨트롤 위치의
      단일 소유자다 — Align 이 남아 있으면 VCL 정렬이 컨트롤을 툴바 가장자리로
      다시 끌고 가 <b>앞머리 항목들을 덮는다</b>. 호출측이 미리 alNone 을 세워도
      소용없을 수 있다: SetParent 를 재정의해 정렬을 되살리는 컨트롤이 실재한다
      (TRTBPanel). }
    AControl.Align := alNone;

    { 주의: 수명이 호출측에 있으므로 먼저 죽을 수 있다 — 알림을 받아 참조를 끊는다. }
    AControl.FreeNotification(Self);
    if AWidth > 0 then
    begin
      { 논리값으로 받아 현재 DPI 로 올린다 — 호출측이 96DPI 기준으로만 생각하게. }
      AControl.Width := MulDiv(AWidth, CurrentPPI, 96);
    end;
  end;

  Result.FControl := AControl;

  InvalidateLayout;
end;

function TToolBar.AddFontNameCombo: TToolItem;
begin
  Result := TToolItem(Items.Add);
  Result.FItemType := tisControlHost;

  var LCombo := TFontComboBox.Create(Self);
  LCombo.Parent := Self;   // Parent 를 가장 먼저 설정(윈도우 핸들 확보) — Global Constraints
  LCombo.Standalone := False;      // 툴바 임베드 — standalone 라운드 테두리·포커스 글로우 대신 평평한 필드
  LCombo.ShowClearButton := False; // 툴바 폰트 콤보에는 X 클리어 버튼 숨김
  LCombo.Width := MulDiv(160, CurrentPPI, 96);   // 폰트명 콤보 기본 폭(96DPI 논리 160px)
  LCombo.OnFontChange := HandleChildFontName;
  Result.FControl := LCombo;

  InvalidateLayout;
end;

function TToolBar.AddFontSizeCombo: TToolItem;
begin
  Result := TToolItem(Items.Add);
  Result.FItemType := tisControlHost;

  var LCombo := TFontSizeComboBox.Create(Self);
  LCombo.Parent := Self;   // Parent 먼저
  LCombo.Standalone := False;      // 툴바 임베드 — 평평한 필드
  LCombo.ShowClearButton := False; // 툴바 크기 콤보에는 X 클리어 버튼 숨김
  LCombo.Width := MulDiv(64, CurrentPPI, 96);   // 크기 콤보 기본 폭(96DPI 논리 64px)
  LCombo.OnSizeChange := HandleChildFontSize;
  Result.FControl := LCombo;

  InvalidateLayout;
end;

function TToolBar.AddColorPicker(AKind: TColorKind): TToolItem;
begin
  Result := TToolItem(Items.Add);
  Result.FItemType := tisControlHost;
  Result.FColorKind := AKind;

  var LBtn := TColorButton.Create(Self);
  LBtn.Parent := Self;   // Parent 먼저
  LBtn.ShowText := False;   // 툴바에서는 스와치만 표시
  LBtn.Width := MulDiv(36, CurrentPPI, 96);   // 정사각에 가까운 색버튼(96DPI 논리 36px)
  LBtn.Tag := Ord(AKind);   // OnChange 핸들러가 종류를 역참조하도록 태그에 저장
  if AKind = ckForeground then
  begin
    LBtn.Color := clBlack;
  end
  else
  begin
    LBtn.Color := clWhite;
  end;

  LBtn.OnChange := HandleChildColor;
  Result.FControl := LBtn;

  InvalidateLayout;
end;

procedure TToolBar.AddFontFeatures(AFeatures: TFontFeatures);
begin
  var LItem := TToolItem(Items.Add);
  LItem.FItemType := tisControlHost;

  var LGroup := TFontStyleGroup.Create(Self);
  LGroup.Parent := Self;   // Parent 먼저
  LGroup.Width := MulDiv(144, CurrentPPI, 96);   // 6버튼 그룹 기본 폭(96DPI 논리 144px)
  LGroup.Features := AFeatures;   // 초기 켜짐 상태(무발화 세터)
  LGroup.OnFeatureToggle := HandleChildFeature;
  LItem.FControl := LGroup;

  InvalidateLayout;
end;

procedure TToolBar.Clear;
begin
  Items.Clear;

  InvalidateLayout;
end;

procedure TToolBar.UpdateLayout;
begin
  if BeginD2DPaint then
  begin
    try
      DoItemLayout(D2D);
    finally
      D2D.EndDraw;
    end;
  end;

  Invalidate;
end;

function TToolBar.ContentWidth: Integer;
begin
  Result := 0;

  { CalcWidth 가 텍스트/아이콘 폭 측정에 쓰는 D2D 캔버스를 확보한다.
    InitD2D 는 BeginDraw 없이 측정 전용 캔버스를 만든다(MeasureTextWidth 와 동일 경로) — 부작용 없음. }
  InitD2D;
  if D2D = nil then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);

  var LItems := GetToolItems;
  var LVisTotal := 0;
  var LSum := 0;
  for var I := 0 to LItems.Count - 1 do
  begin
    var LItem := LItems[I];
    { 화면에 보이는지는 명령까지 본다 — 명령이 감춘 단추의 폭까지 더하면 밴드에 빈 띠가 남고 줄이 일찍 바뀐다. }
    if not LItem.GetDisplayVisible then
    begin
      Continue;
    end;

    Inc(LVisTotal);

    { 폭 0 스프링(스페이서)은 잔여 공간 흡수용이라 선호 폭 0 — 합산에서 제외 }
    if ItemAutoWidth(LItem) then
    begin
      Continue;
    end;

    Inc(LSum, LItem.CalcWidth(D2D));
  end;

  { 아이템 간 간격 — 가시 아이템이 2개 이상일 때만 (DoItemLayout 의 LGap 합산과 동일) }
  if LVisTotal > 1 then
  begin
    Inc(LSum, MulDiv(ItemSpacing, CurrentPPI, 96) * (LVisTotal - 1));
  end;

  { 좌우 패딩 + 첫 아이템 앞 Indent — DoItemLayout 의 LPadStart/LPadEnd 와 동일하게 스케일 }
  Inc(LSum, MulDiv(Padding.Left + GetContentIndent + Padding.Right, CurrentPPI, 96));

  Result := LSum;
end;

function TToolBar.PartStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;
begin
  Result := ResolvedPartStyle(APart, AState);
end;

{ 소비자(에디터)가 커서 위치 서식을 툴바 UI에 반영하는 Set메서드들.
  주의: 가드 필수성이 세터마다 다르다: 폰트명/크기/속성 자식 세터(SelectedFont/SelectedSize/
  Features)는 값만 바꾸고 이벤트를 발생시키지 않아 FUpdatingFormat 가드가 방어적이지만,
  아래 SetColor 가 세팅하는 TColorButton.Color 세터는 값 변경 시 OnChange 를 실제로
  발화한다 → HandleChildColor 재진입 → DoColorChange 오발화. 따라서 색 경로에서
  FUpdatingFormat 가드는 load-bearing(필수)이며 제거하면 안 된다. }
procedure TToolBar.SetColor(AKind: TColorKind; AColor: TColor);
begin
  FUpdatingFormat := True;
  try
    { 종류(전경/배경)가 일치하는 색버튼 호스트만 갱신. TColorButton.Color 세터가 OnChange 를
      발화하지만 FUpdatingFormat 가드(위 주석)로 HandleChildColor 가 조기 Exit 해 오발화 차단. }
    var LItems := GetToolItems;
    for var I := 0 to LItems.Count - 1 do
    begin
      var LItem := LItems[I];
      if (LItem.FItemType = tisControlHost)
        and (LItem.FColorKind = AKind)
        and (LItem.FControl is TColorButton) then
      begin
        TColorButton(LItem.FControl).Color := AColor;
      end;
    end;
  finally
    FUpdatingFormat := False;
  end;
end;

procedure TToolBar.SetFeatures(AFeatures: TFontFeatures);
begin
  FUpdatingFormat := True;
  try
    var LItem := FindHostItem(TFontStyleGroup);
    if Assigned(LItem) then
    begin
      TFontStyleGroup(LItem.FControl).Features := AFeatures;
    end;
  finally
    FUpdatingFormat := False;
  end;
end;

procedure TToolBar.SetFontName(const AName: string);
begin
  FUpdatingFormat := True;
  try
    var LItem := FindHostItem(TFontComboBox);
    if Assigned(LItem) then
    begin
      TFontComboBox(LItem.FControl).SelectedFont := AName;
    end;
  finally
    FUpdatingFormat := False;
  end;
end;

procedure TToolBar.SetFontSize(ASize: Double);
begin
  FUpdatingFormat := True;
  try
    var LItem := FindHostItem(TFontSizeComboBox);
    if Assigned(LItem) then
    begin
      TFontSizeComboBox(LItem.FControl).SelectedSize := ASize;
    end;
  finally
    FUpdatingFormat := False;
  end;
end;

procedure TToolBar.DispatchClick(const AItem: TBarItem);
var
  LItem: TToolItem;
begin
  LItem := AItem as TToolItem;

  { 주의: 비활성(명령·자동 비활성 포함)이면 아무것도 하지 않는다 — 마우스는 누를 때 걸러지지만 키보드(Enter·Space)와
    보조기술(Invoke)은 이 길로 바로 온다. 그대로 두면 회색 토글이 바뀌고 같은 명령의 메뉴까지 따라 바뀐다. }
  if not LItem.GetDisplayEnabled then
  begin
    Exit;
  end;

  { 목록을 펴기만 하는 항목은 아직 아무것도 실행하지 않는다 }
  if LItem.FinishesEdit and ((LItem.ItemType <> tisDropdown) or LItem.HasClickHandler) and
    not Vcl.Base.Controls.FinishEditBefore(if LItem.CommandName <> '' then TObject(LItem.ResolveCommand) else LItem.Action) then
  begin
    Exit;
  end;

  case LItem.ItemType of
  tisToggle:
    begin
      { 주의: SetDisplayChecked 로 넘긴다 — 명령에 묶였으면 명령을 바꿔야 같은 명령에
        걸린 다른 바·메뉴가 함께 따라온다. }
      LItem.SetDisplayChecked(not LItem.GetDisplayChecked);
      if Assigned(LItem.OnChanged) then
      begin
        LItem.OnChanged(LItem.GetDisplayChecked);

        // 처리기가 이 항목을 지웠을 수 있다 — 아직 목록에 있을 때만 이어 간다.
        var LAlive := False;
        var LItems := GetToolItems;
        if Assigned(LItems) then
        begin
          for var I := 0 to LItems.Count - 1 do
          begin
            if LItems[I] = LItem then
            begin
              LAlive := True;
              Break;
            end;
          end;
        end;

        if not LAlive then
        begin
          Invalidate;
          Exit;
        end;
      end;

      { 주의: 토글도 클릭이다 — 여기서 곧장 빠져나가면 OnChanged 만 돌고
        토글 아이템에 붙인 클릭 이벤트는 조용히 무시된다. 새 상태는 Sender 로 받은
        아이템의 Checked 에서 읽으면 되므로, OnChanged 에 따로 Sender 판을 두지 않는다.
        (명령에 묶인 아이템은 명령이 실행의 주인이라 클릭 이벤트를 돌리지 않는다.) }
      if LItem.CommandName = '' then
      begin
        LItem.InvokeClickHandlers;
      end;

      Invalidate;
      Exit;
    end;
  tisDropdown:
    begin
      { Split: 클릭 핸들러 지정 + 화살표 영역이 아니면 메인 액션, 그 외 드롭다운 }
      var LPt := ScreenToClient(Mouse.CursorPos);
      if LItem.HasClickHandler and not LItem.IsArrowHit(LPt.X) then
      begin
        LItem.InvokeClickHandlers;
      end
      else
      begin
        LItem.ShowDropdown;
      end;

      Exit;
    end;
  end;

  { 일반 버튼: bbsCheck 면 Checked 반전 }
  if LItem.ButtonStyle = bbsCheck then
  begin
    LItem.Checked := not LItem.Checked;
    Invalidate;
  end;

  { CommandName 우선 실행 (베이스), 없으면 클릭 이벤트.
    주의: 명령이 걸린 아이템은 inherited 가 명령을 실행하며 그 안에서 LItem 이 해제될 수 있다.
    따라서 명령 여부를 먼저 읽어 두고, inherited 뒤에는 LItem 을 다시 만지지 않는다(UAF 방지). }
  var LCmdName := LItem.CommandName;

  inherited DispatchClick(AItem);

  if LCmdName <> '' then
  begin
    Exit;
  end;

  LItem.InvokeClickHandlers;
end;

procedure TToolBar.DoColorChange(AKind: TColorKind; AColor: TColor);
begin
  if FUpdatingFormat then
  begin
    Exit;
  end;

  if Assigned(FOnColorChange) then
    FOnColorChange(Self, AKind, AColor);
end;

procedure TToolBar.DoFeatureToggle(AFeature: TFontFeature; AOn: Boolean);
begin
  if FUpdatingFormat then
  begin
    Exit;
  end;

  if Assigned(FOnFeatureToggle) then
    FOnFeatureToggle(Self, AFeature, AOn);
end;

procedure TToolBar.DoFontNameChange(const AName: string);
begin
  if FUpdatingFormat then
  begin
    Exit;
  end;

  if Assigned(FOnFontNameChange) then
    FOnFontNameChange(Self, AName);
end;

procedure TToolBar.DoFontSizeChange(ASize: Double);
begin
  if FUpdatingFormat then
  begin
    Exit;
  end;

  if Assigned(FOnFontSizeChange) then
    FOnFontSizeChange(Self, ASize);
end;

function TToolBar.FindHostItem(AControlClass: TClass): TToolItem;
begin
  Result := nil;

  var LItems := GetToolItems;
  for var I := 0 to LItems.Count - 1 do
  begin
    var LItem := LItems[I];
    if (LItem.FItemType = tisControlHost) and Assigned(LItem.FControl)
      and LItem.FControl.InheritsFrom(AControlClass) then
    begin
      Exit(LItem);
    end;
  end;
end;

procedure TToolBar.HandleChildColor(Sender: TObject);
begin
  if FUpdatingFormat then
  begin
    Exit;
  end;

  if not (Sender is TColorButton) then
  begin
    Exit;
  end;

  { 색버튼 생성 시 Tag 에 저장한 종류(전경/배경)를 역참조해 전달한다. }
  var LBtn := TColorButton(Sender);
  DoColorChange(TColorKind(Integer(LBtn.Tag)), LBtn.Color);
end;

procedure TToolBar.HandleChildFeature(Sender: TObject; AFeature: TFontFeature; AOn: Boolean);
begin
  if FUpdatingFormat then
  begin
    Exit;
  end;

  DoFeatureToggle(AFeature, AOn);
end;

procedure TToolBar.HandleChildFontName(Sender: TObject; const AName: string);
begin
  if FUpdatingFormat then
  begin
    Exit;
  end;

  DoFontNameChange(AName);
end;

procedure TToolBar.HandleChildFontSize(Sender: TObject; ASize: Double);
begin
  if FUpdatingFormat then
  begin
    Exit;
  end;

  DoFontSizeChange(ASize);
end;

procedure TToolBar.ItemRemoved(AItem: TBarItem);
var
  LControl: TControl;
  LAliveToken: IAliveToken;
begin
  { 아이템이 컬렉션에서 제거되면(Items.Delete/Clear/소멸) 호스팅 자식 컨트롤도 함께 해제해
    수명을 동기화한다. Clear 는 Items.Clear → 항목별 cnDeleting → 본 훅으로 흐른다.

    주의: 해제 방식은 경로에 따라 갈린다.
    - 소멸 경로(FInDestroy=True, TToolBar.Destroy → FreeAndNil(FItems)): 이 시점 자식은
      아직 어떤 이벤트 콜스택 위에도 없으므로 동기 Free 가 안전하고, 오히려 필요하다 —
      지연시키면 뒤이은 TComponent.Destroy 의 소유 컴포넌트 자동 해제(inherited)와
      경합해 이중 해제될 수 있다.
    - 이벤트 유발 삭제(FInDestroy=False): 자식이 자신이 발화한 이벤트 콜스택 위에서
      Items.Delete/Clear 를 유발한 경우(예: 폰트콤보 OnChange → 소비자 → Items.Delete)
      동기 Free 하면 그 자식 자신의 메서드 프레임이 살아있는 채로 해제되어 복귀 시 AV.
      → TAsync.PostAlive 로 다음 메시지 루프까지 지연한다(주의: Queue 는 메인 스레드에서 부르면
      <b>그 자리에서 실행</b>되어 지연이 되지 않는다). 그 사이 Bar 자체가 먼저 파괴되면
      호스팅 자식은 컴포넌트 소유권 자동 해제로 이미 사라졌을 수 있으므로, FAliveToken
      으로 확인 후에만 Free 한다(이중 해제 방지). }
  { ⋯ 아이템이 지워지면(Items.Clear 로 다시 채울 때) 잊는다 — 다음 배치가 해제된 아이템을 쓰지 않게 }
  if AItem = FOverflowItem then
    FOverflowItem := nil;
  if (AItem is TToolItem) and TToolItem(AItem).FAuto then
  begin
    { 맡은 자식은 폼(소유자)의 것이다 — 항목이 가면 컨트롤은 그대로 둔다 }
    TToolItem(AItem).FControl := nil;
  end
  else
  if (AItem is TToolItem) and Assigned(TToolItem(AItem).FControl) then
  begin
    LControl := TToolItem(AItem).FControl;
    TToolItem(AItem).FControl := nil;

    if FInDestroy then
    begin
      LControl.Free;
    end
    else
    begin
      { 주의: 미뤄 둔 사이에 <b>앱이 그 컨트롤을 먼저 해제</b>할 수 있다(Items.Delete 뒤에 곧바로 Free). 그때 여기서
        또 해제하면 두 번 해제한다. 해제 통지를 청해 두고(Notification 이 목록에서 뺀다), 차례가 왔을 때
        목록에 남아 있는 것만 해제한다. }
      if FPendingControlFree = nil then
      begin
        FPendingControlFree := TList<TControl>.Create;
      end;

      LControl.FreeNotification(Self);
      FPendingControlFree.Add(LControl);

      LAliveToken := FAliveToken;
      TAsync.PostAlive(LAliveToken,
        procedure
        begin
          if (FPendingControlFree <> nil) and (FPendingControlFree.Remove(LControl) >= 0) then
          begin
            LControl.Free;
          end;
        end);
    end;
  end;

  inherited;
end;

procedure TToolBar.SetAutoOverflow(AValue: Boolean);
begin
  if FAutoOverflow = AValue then
  begin
    Exit;
  end;

  FAutoOverflow := AValue;

  if not FAutoOverflow then
  begin
    ClearOverflow;
  end;

  InvalidateLayout;
end;

function TToolBar.OverflowLabel(AItem: TToolItem): string;
begin
  Result := AItem.Caption;
  if Result <> '' then
  begin
    Exit;
  end;

  { 아이콘 전용 버튼은 캡션이 없다 — 힌트를 쓴다. 힌트는 <hr> 뒤에 상세 설명을 붙이는
    관례라(ToolItemHint) 첫 줄만 잘라 쓴다. }
  Result := GetShortHint(AItem.Hint);

  var LPos := Pos('<', Result);
  if LPos > 0 then
  begin
    Result := Copy(Result, 1, LPos - 1);
  end;

  Result := Trim(Result);

  if Result = '' then
  begin
    Result := AItem.IconName;
  end;
end;

procedure TToolBar.AddOverflowEntry(AItem: TToolItem);
begin
  case AItem.FItemType of
    tisSeparator:
      begin
        FOverflowItem.AddSeparator;
      end;

    tisSpacer, tisControlHost, tisText:
      begin
        { 자리를 채우는 것·자식 컨트롤을 얹은 것은 메뉴로 옮길 수단이 없다 —
          접히기만 하고 메뉴에는 넣지 않는다. }
      end;

    tisDropdown:
      begin
        { 드롭다운이 통째로 접히면 그 하위 항목을 <b>펼쳐서</b> 넣는다. 메뉴 안의 메뉴를
          만들 수단이 없어서이기도 하고, 한 단계로 보이는 편이 찾기도 쉽다. }
        if AItem.SubItems.Count = 0 then
        begin
          { 주의: OnExecute 만이 아니라 클릭 핸들러 전부를 옮긴다 — 그러지 않으면 접힌 뒤에는
            OnClick 으로 붙인 동작이 조용히 사라진다. }
          { 주의: 힌트를 함께 옮긴다 — 접힌 자리는 아이콘도 캡션도 줄어들어 설명이 더 필요한데,
            옮기지 않으면 툴바에서 뜨던 설명이 접히는 순간 사라진다. }
          var LEntry := FOverflowItem.AddItem(OverflowLabel(AItem), AItem.GetDisplayIcon, clNone,
            MakeItemClickProc(AItem));
          LEntry.Hint := AItem.Hint;
          LEntry.ImageIndex := AItem.ListIndex;

          Exit;
        end;

        for var I := 0 to AItem.SubItems.Count - 1 do
        begin
          var LSub := AItem.SubItems[I];
          if LSub.IsSeparator then
          begin
            FOverflowItem.AddSeparator;
          end
          else
          begin
            { 하위 항목이 자기 힌트를 갖고 있으면 그것을, 없으면 어느 드롭다운에서
              왔는지를 부모 힌트로 알린다. }
            var LNew := FOverflowItem.AddItem(LSub.Caption, LSub.IconName, LSub.Color,
              MakeSubSelectProc(LSub));
            LNew.ImageIndex := LSub.ImageIndex;
            if LSub.Hint <> '' then
              LNew.Hint := LSub.Hint
            else
              LNew.Hint := AItem.Hint;
          end;
        end;
      end;
  else
    { 단추·토글 — 누르면 그대로 실행한다. }
    var LTarget := AItem;
    var LEntry := FOverflowItem.AddItem(OverflowLabel(AItem), AItem.GetDisplayIcon, clNone,
      procedure
      begin
        DispatchClick(LTarget);
      end);
    LEntry.Hint := AItem.Hint;
    LEntry.ImageIndex := AItem.ListIndex;
  end;
end;

procedure TToolBar.ClearOverflow;
begin
  var LItems := GetToolItems;
  for var I := 0 to LItems.Count - 1 do
  begin
    SetItemOverflowed(LItems[I], False);
  end;

  if Assigned(FOverflowItem) then
  begin
    FOverflowItem.ClearItems;
    FOverflowItem.Visible := False;
  end;
end;

procedure TToolBar.UpdateOverflow(AD2D: TD2DCanvas);
begin
  if FInOverflowUpdate then
  begin
    Exit;
  end;

  FInOverflowUpdate := True;
  try
    ClearOverflow;

    var LItems := GetToolItems;
    var LGap := MulDiv(ItemSpacing, CurrentPPI, 96);
    var LLimit := ClientWidth - MulDiv(Padding.Right, CurrentPPI, 96);
    var LStart := MulDiv(Padding.Left + FIndent, CurrentPPI, 96);

    { 우측 정렬 그룹은 언제나 자리를 먼저 가져간다 — 접을 대상에서 뺀다. }
    var LRightW := 0;
    var LFwd: TArray<TToolItem> := nil;

    for var I := 0 to LItems.Count - 1 do
    begin
      var LItem := LItems[I];
      if not LItem.Visible or (LItem = FOverflowItem) then
      begin
        Continue;
      end;

      if LItem.Align = taRightJustify then
      begin
        Inc(LRightW, LItem.CalcWidth(AD2D) + LGap);
      end
      else
      begin
        LFwd := LFwd + [LItem];
      end;
    end;

    if Length(LFwd) = 0 then
    begin
      Exit;
    end;

    { 1차 — ⋯ 단추 없이 다 들어가는지 본다. }
    var LAvail := LLimit - LStart - LRightW;
    var LNeed := 0;
    for var I := 0 to High(LFwd) do
    begin
      Inc(LNeed, LFwd[I].CalcWidth(AD2D));
      if I > 0 then
      begin
        Inc(LNeed, LGap);
      end;
    end;

    if LNeed <= LAvail then
    begin
      Exit;
    end;

    { 2차 — ⋯ 단추 자리를 빼고 다시 담는다. 넘치는 첫 아이템부터 끝까지 접는다
      (중간만 골라 접으면 순서가 뒤죽박죽이 되어 어느 것이 접혔는지 알 수 없다). }
    if not Assigned(FOverflowItem) then
    begin
      FOverflowItem := TToolItem(GetToolItems.Add);
      FOverflowItem.FItemType := tisDropdown;
      FOverflowItem.IconName := 'more-horizontal';
      FOverflowItem.Align := taRightJustify;
      FOverflowItem.Hint := SLang('toolbar.overflow');
    end;

    FOverflowItem.Visible := True;
    Dec(LAvail, FOverflowItem.CalcWidth(AD2D) + LGap);

    var LPos := 0;
    var LFolding := False;

    for var I := 0 to High(LFwd) do
    begin
      var LW := LFwd[I].CalcWidth(AD2D);
      if I > 0 then
      begin
        Inc(LW, LGap);
      end;

      if not LFolding and (LPos + LW > LAvail) then
      begin
        LFolding := True;
      end;

      { 주의: <b>컨트롤을 얹은 항목은 접지 않는다.</b> 접힌 것은 ⋯ 메뉴로 옮겨 계속 쓸 수
        있지만, 자식 컨트롤(콤보·입력칸)은 메뉴에 담을 수단이 없어 <b>그냥 사라진다</b> —
        사용자에게는 "기능이 없어졌다" 로 보인다(메모 편집기의 글꼴 콤보,
        미리보기의 쪽 번호 입력칸).
        주의: 자리가 모자라면 오른쪽 끝에서 잘리는 편이 낫다 — 잘린 것은 창을 넓히면
        돌아오지만, 사라진 것은 돌아오는 방법을 사용자가 알 수 없다. }
      if LFolding and (LFwd[I].ItemType <> tisControlHost) then
      begin
        SetItemOverflowed(LFwd[I], True);
      end
      else
      begin
        Inc(LPos, LW);
      end;
    end;

    { 접힌 것을 메뉴로 옮긴다 — 맨 앞·뒤의 구분자는 넣지 않는다(빈 줄만 남는다). }
    var LFirst := -1;
    var LLast := -1;
    for var I := 0 to High(LFwd) do
    begin
      if not LFwd[I].Overflowed then
      begin
        Continue;
      end;

      if LFwd[I].FItemType <> tisSeparator then
      begin
        if LFirst < 0 then
        begin
          LFirst := I;
        end;

        LLast := I;
      end;
    end;

    if LFirst < 0 then
    begin
      { 접힌 것이 구분자뿐이면 단추를 낼 이유가 없다. }
      ClearOverflow;

      Exit;
    end;

    for var I := LFirst to LLast do
    begin
      if LFwd[I].Overflowed then
      begin
        AddOverflowEntry(LFwd[I]);
      end;
    end;
  finally
    FInOverflowUpdate := False;
  end;
end;

procedure TToolBar.DoItemLayout(AD2D: TD2DCanvas);
begin
  AdoptChildren;

  { 주의: 배치 <b>전에</b> 접기를 정한다 — 베이스가 접힌 아이템을 빼고 자리를 잡아야
    ⋯ 단추가 오른쪽 끝에 정확히 붙는다. }
  { 디자인 중에는 접지 않는다 — 접힌 항목은 숨겨져 고르지도 끌지도 못하고, 파일에 남는 자리도 어긋난다 }
  if FAutoOverflow and (Orientation = tboHorizontal) and not (csDesigning in ComponentState) then
  begin
    UpdateOverflow(AD2D);
  end
  else
  begin
    ClearOverflow;
  end;

  inherited;

  { 베이스가 각 아이템 Bounds 를 계산한 뒤, 호스팅 자식 컨트롤을 아이템 사각형 안에
    수직 중앙으로 배치한다(폭은 자식 선호폭 = CalcWidth 가 반환한 FControl.Width). }
  var LItems := GetToolItems;
  var LRelayout := False;
  FInHostLayout := True;
  try
  for var I := 0 to LItems.Count - 1 do
  begin
    var LItem := LItems[I];
    if (LItem.FItemType <> tisControlHost) or (not Assigned(LItem.FControl)) then
    begin
      Continue;
    end;

    var LChild := LItem.FControl;

    { 주의: <b>접힌 호스트는 반드시 숨긴다.</b> 접힌 아이템의 <c>Bounds</c> 는 비어 있어
      (0,0,0,0) 이므로, 그냥 배치하면 자식 컨트롤이 <b>왼쪽 위 모서리에 주차</b>되어
      맨 앞 버튼들을 덮는다. 자식은 진짜 창이라 D2D 로 그린 아이템 위에 그려지므로,
      화면에는 "앞쪽 버튼이 사라지고 엉뚱한 콤보가 맨 앞에 있는" 모습이 된다.
      주의: <c>Visible</c> 만 봐서는 잡히지 않는다 — 접힘은 <c>Overflowed</c> 로 표시된다. }
    if not LItem.Visible or LItem.Overflowed then
    begin
      LChild.Visible := False;
      Continue;
    end;

    var LRect := LItem.Bounds;
    var LTop := LRect.Top + (LRect.Height - LChild.Height) div 2;
    var LWidthBefore := LChild.Width;
    LChild.SetBounds(LRect.Left, LTop, LChild.Width, LChild.Height);
    LChild.Visible := True;
    { 글자에 맞춰 크기를 스스로 재는 자식(AutoSize 레이블)은 놓이는 순간 폭이 바뀐다 — 항목 폭은 옛 값으로 계산됐으니
      다시 놓아야 뒤 항목과 겹치지 않는다(배치 중의 SetBounds 는 알림을 막아 두었다) }
    if LChild.Width <> LWidthBefore then
      LRelayout := True;
  end;
  finally
    FInHostLayout := False;
  end;
  if LRelayout then
    InvalidateLayout;
end;

{ 툴팁 표시 — VCL 이 힌트를 띄우기 직전 호출. 커서 위치의 아이템 힌트를 제공하고
  CursorRect 를 아이템 영역으로 지정해, 다른 버튼으로 이동하면 VCL 이 자동으로
  힌트를 갱신하도록 한다. }
procedure TToolBar.CMHintShow(var AMsg: TCMHintShow);
var
  LHint: string;
  LHrPos: Integer;
begin
  var LItem := FindItemAt(AMsg.HintInfo.CursorPos.X, AMsg.HintInfo.CursorPos.Y);
  if LItem <> nil then
  begin
    LHint := ToolItemHint(TToolItem(LItem));

    { 간단히 보기 — <hr> 이후 상세 설명을 잘라 제목 + 단축키만 표시 }
    if SameText(TAppConfig.Default.ReadString('general.tooltipMode', 'detailed'),
       'simple') then
    begin
      LHrPos := Pos('<hr>', LHint);
      if LHrPos > 0 then
        LHint := Copy(LHint, 1, LHrPos - 1);
    end;

    if LHint <> '' then
    begin
      AnswerPartHint(AMsg, LHint, LItem.Bounds);
      Exit;
    end;
  end;

  AMsg.HintInfo.HintStr := '';
  AMsg.Result := 1;
end;

{$ENDREGION}

{$REGION 'TToolBar UIA'}

function TToolBar.UIARole: TUIARole;
begin
  Result := urToolBar;
end;

function TToolBar.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TToolBar.UIAValue: string;
begin
  // 툴바 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TToolBar.UIAPatterns: TUIAPatterns;
begin
  // 툴바 루트는 컨테이너 — 자체 패턴 없음(각 툴 항목이 Invoke 를 노출).
  Result := [];
end;

function TToolBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TToolBar.UIAInvoke;
begin
  // 툴바 루트는 Invoke 대상 아님(no-op).
end;

function TToolBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TToolBar.UIAToggle;
begin
  // no-op.
end;

function TToolBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TToolBar.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TToolBar.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  var LItems := GetToolItems;
  if (LItems = nil) or (LItems.Count = 0) then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to LItems.Count - 1 do
    begin
      var LItem := LItems[I];
      if LItem = nil then
      begin
        Continue;
      end;

      // 구분선·스페이서·비가시 항목은 UIA 트리에서 제외.
      // 호스트 아이템(tisControlHost)의 자식 컨트롤은 자체 UIA 프로바이더로 별도 노출되므로 여기서 제외한다.
      { 주의: <c>Visible</c> 이 아니라 <c>GetDisplayVisible</c> 을 본다 — 연결된 명령이 감춘
        항목(권한 없음 등)과 자리가 모자라 접힌 항목은 화면에 없으므로 접근성 트리에도
        있으면 안 된다. }
      if (LItem.ItemType = tisSeparator) or (LItem.ItemType = tisSpacer)
        or (LItem.ItemType = tisControlHost) or not ItemShown(LItem) then
      begin
        Continue;
      end;

      { 이름은 AccessibleName → 캡션 → Hint → Name(식별자) 순.
        주의: Hint 는 HTML 이 섞인 표현 문자열이라 이름으로 삼기엔 부적합하다 — 그래서
        폴백으로만 쓰고, 태그는 TUIAProvider 가 넘길 때 걷는다. }
      var LName := LItem.AccessibleName;

      if LName = '' then
      begin
        LName := UIACaptionName(LItem.GetDisplayCaption);
      end;

      if LName = '' then
      begin
        LName := GetShortHint(LItem.Hint);
      end;

      if LName = '' then
      begin
        LName := LItem.Name;
      end;

      var LTopLeft := ClientToScreen(LItem.Bounds.TopLeft);
      var LBotRight := ClientToScreen(LItem.Bounds.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urButton;
      LElement.Name := LName;
      LElement.Value := '';
      { 주의: 항목 Name 을 AutomationId 로 낸다 — 컨트롤은 TUIAProvider 가 컴포넌트 Name 으로 폴백하지만
        항목은 컬렉션 항목이라 그 길을 타지 않는다 — 이것이 없으면 앱이 이름을 지어 줘도 자동화가
        지목할 수 없다. 비어 있으면 보고하지 않는다. }
      LElement.AutomationId := LItem.Name;
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := False;
      { 주의: 연결된 명령이 끈 항목도 흐린 것으로 보여야 한다 — <c>Enabled</c> 만 보면
        명령이 꺼 놓은 단추가 접근성·자동화에는 멀쩡히 켜진 것으로 나온다. }
      LElement.Enabled := LItem.GetDisplayEnabled;
      LElement.Level := -1;
      LElement.ParentId := -1;
      LElement.Checked := LItem.Checked;

      { 주의: 못 하는 이유를 스크린 리더에도 알린다 — 화면에서는 툴팁으로 보이는 것이
        접근성 쪽에서는 아무 데도 나오지 않으면, 볼 수 없는 사용자만 이유를 모른다. }
      if not LElement.Enabled and (LItem.CommandName <> '') then
      begin
        var LMgr := TCommandManager.Instance;
        if Assigned(LMgr) then
        begin
          var LCmd := LMgr.Get(LItem.CommandName);
          if Assigned(LCmd) and (LCmd.DisabledHint <> '') then
          begin
            LElement.HelpText := LCmd.DisabledHint;
          end;
        end;
      end;

      // 토글 항목 — 실제 Checked 상태 + upToggle 광고(DispatchClick 의 tisToggle 분기와
      // 동일한 실경로를 UIAElementToggle 이 호출한다).
      if LItem.ItemType = tisToggle then
      begin
        Include(LElement.Patterns, upToggle);
      end;

      // 드롭다운(split 포함) 항목 — upExpandCollapse 광고. Expanded 는 항상 False 로 보고한다
      // (ShowDropdown 이 자체 모달 메시지 루프로 열리는 동안은 UIA 스레드가 UIAElements 를
      // 재조회할 수 없는 구조이므로 "닫힘" 이 실제와 항상 일치— 프로그램적 Collapse 는 후속 과제).
      if LItem.ItemType = tisDropdown then
      begin
        Include(LElement.Patterns, upExpandCollapse);
        LElement.Expandable := True;
        LElement.Expanded := False;
      end;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TToolBar.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  inherited;

  { 주의: 이게 없으면 화살표·Enter 가 대화상자 처리로 새어 나가 KeyDown 에 오지 않는다.
    Tab 은 <b>달라고 하지 않는다</b> — 툴바를 빠져나가는 것이 맞다. }
  AMsg.Result := AMsg.Result or DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

function TToolBar.GivesCommands: Boolean;
begin
  Result := True;
end;

function TToolBar.FocusOnClick: Boolean;
begin
  Result := False;
end;

procedure TToolBar.DoEnter;
begin
  inherited;

  { 포커스를 받으면 어디에 있는지 보여야 한다 — 아무 데도 없으면 화살표를 눌러도
    무엇이 움직이는지 알 수 없다. 얹은 컨트롤(콤보)이 받았으면 키는 그 컨트롤의 것이다. }
  if Focused and (FFocusIndex < 0) then
  begin
    MoveKeyFocus(0);
  end;

  Invalidate;
end;

procedure TToolBar.DoExit;
begin
  FFocusItem := nil;
  Invalidate;

  inherited;
end;

procedure TToolBar.MoveKeyFocus(ADelta: Integer);
begin
  var LItems := GetToolItems;
  if (LItems = nil) or (LItems.Count = 0) then
  begin
    FFocusIndex := -1;
    FFocusItem := nil;

    Exit;
  end;

  var LNext := FFocusIndex;

  if ADelta = 0 then
  begin
    { 자리 다시 잡기 — 지금 자리가 쓸 수 없으면 첫 후보로. }
    if KeyFocusable(LNext) then
    begin
      FFocusItem := LItems[LNext];

      Exit;
    end;

    LNext := -1;
    for var I := 0 to LItems.Count - 1 do
    begin
      if KeyFocusable(I) then
      begin
        LNext := I;

        Break;
      end;
    end;
  end
  else
  begin
    if LNext < 0 then
    begin
      { 아직 자리가 없으면 방향에 따라 양 끝에서 출발한다. }
      if ADelta > 0 then
      begin
        LNext := -1;
      end
      else
      begin
        LNext := LItems.Count;
      end;
    end;

    var LTried := 0;
    repeat
      LNext := LNext + ADelta;

      { 끝에서 반대쪽으로 순환 — 툴바는 목록이 짧아 순환이 자연스럽다. }
      if LNext < 0 then
      begin
        LNext := LItems.Count - 1;
      end;

      if LNext >= LItems.Count then
      begin
        LNext := 0;
      end;

      Inc(LTried);
    until KeyFocusable(LNext) or (LTried > LItems.Count);

    if not KeyFocusable(LNext) then
    begin
      LNext := -1;
    end;
  end;

  FFocusIndex := LNext;
  if LNext >= 0 then
  begin
    FFocusItem := LItems[LNext];
  end
  else
  begin
    FFocusItem := nil;
  end;

  Invalidate;
end;

function TToolBar.KeyFocusable(AIndex: Integer): Boolean;
begin
  Result := False;

  var LItems := GetToolItems;
  if (LItems = nil) or (AIndex < 0) or (AIndex >= LItems.Count) then
  begin
    Exit;
  end;

  var LItem := LItems[AIndex];
  Result := (LItem <> nil) and
    not (LItem.ItemType in [tisSeparator, tisSpacer, tisControlHost]) and
    ItemShown(LItem) and LItem.GetDisplayEnabled;
end;

procedure TToolBar.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 가로 툴바는 ←/→, 세로 툴바는 ↑/↓ 로 옮긴다 — 화면에 놓인 방향과 손이 맞아야 한다. }
  var LPrev: Word;
  var LNext: Word;
  if Orientation = tboVertical then
  begin
    LPrev := VK_UP;
    LNext := VK_DOWN;
  end
  else
  begin
    LPrev := VK_LEFT;
    LNext := VK_RIGHT;
  end;

  if Key = LPrev then
  begin
    MoveKeyFocus(-1);
    Key := 0;

    Exit;
  end;

  if Key = LNext then
  begin
    MoveKeyFocus(1);
    Key := 0;

    Exit;
  end;

  case Key of
    VK_HOME:
      begin
        FFocusIndex := -1;
        MoveKeyFocus(1);
        Key := 0;

        Exit;
      end;

    VK_END:
      begin
        FFocusIndex := -1;
        MoveKeyFocus(-1);
        Key := 0;

        Exit;
      end;

    VK_RETURN, VK_SPACE:
      begin
        if (FFocusIndex >= 0) and not Vcl.Base.Controls.KeyIsRepeated then
        begin
          { 주의: 실행은 UIAElementInvoke 를 그대로 쓴다 — 드롭다운·split 을 커서 위치에
            기대지 않고 결정적으로 처리하는 경로가 이미 거기 있다. }
          UIAElementInvoke(FFocusIndex);
        end;

        Key := 0;

        Exit;
      end;
  end;

  inherited;
end;

procedure TToolBar.UIAElementInvoke(const AId: Integer);
begin
  var LItems := GetToolItems;
  if (LItems = nil) or (AId < 0) or (AId >= LItems.Count) then
  begin
    Exit;
  end;

  var LItem := LItems[AId];

  // 주의: 드롭다운(split 포함)은 결정적으로 처리한다. DispatchClick 의 tisDropdown 분기는
  // Mouse.CursorPos 히트테스트에 의존하는데, UIA Invoke 는 실제 마우스를 움직이지 않으므로
  // 커서 위치가 우연값이라 메인 액션/드롭다운 여닫이가 무작위로 갈린다. 또한 ShowDropdown 은
  // 자체 모달 루프로 블로킹한다. 따라서:
  //   - split(클릭 핸들러 지정): 메인 액션을 결정적으로 즉시 실행(마우스 위치 무관).
  //   - 순수 드롭다운(핸들러 없음): 블로킹 팝업을 PostMessage 로 위임해 비동기로 연다.
  if LItem.ItemType = tisDropdown then
  begin
    if LItem.HasClickHandler then
    begin
      LItem.InvokeClickHandlers;
    end
    else
    begin
      if HandleAllocated then
      begin
        PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(AId), 0);
      end;
    end;

    Exit;
  end;

  // 그 외 항목 — 툴바 클릭 디스패치 경로(커맨드/OnExecute/토글, Mouse.CursorPos 미사용).
  DispatchClick(LItem);
end;

procedure TToolBar.CMSCUIAExpand(var AMsg: TMessage);
begin
  // UIAElementInvoke 가 PostMessage 로 위임한 지연 드롭다운 오픈(메인 스레드에서 실행).
  // ShowDropdown 의 모달 루프는 메인 스레드 소유이므로 UIA 스레드와 무관하다.
  var LItems := GetToolItems;
  if LItems = nil then
  begin
    Exit;
  end;

  var LId := Integer(AMsg.WParam);
  if (LId < 0) or (LId >= LItems.Count) then
  begin
    Exit;
  end;

  var LItem := LItems[LId];
  if LItem.ItemType = tisDropdown then
  begin
    LItem.ShowDropdown;
  end;
end;

procedure TToolBar.UIAElementSelect(const AId: Integer);
begin
  // 툴바 항목은 선택 개념 없음(no-op).
end;

procedure TToolBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  var LItems := GetToolItems;
  if (LItems = nil) or (AId < 0) or (AId >= LItems.Count) then
  begin
    Exit;
  end;

  var LItem := LItems[AId];
  if LItem.ItemType <> tisDropdown then
  begin
    Exit;
  end;

  // Collapse(AExpand=False): ShowDropdown 이 자체 팝업을 소유·추적하지 않으므로(외부에서
  // 닫을 핸들이 없음) 프로그램적 축소는 후속 과제 — 현재는 no-op.
  if not AExpand then
  begin
    Exit;
  end;

  // Expand(AExpand=True): UIAElementInvoke 의 드롭다운-오픈 경로와 동일하게 비동기 위임
  // (ShowDropdown 의 모달 루프가 UIA 호출 스레드를 블록하지 않도록).
  if HandleAllocated then
  begin
    PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(AId), 0);
  end;
end;

function TToolBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TToolBar.UIASelectSelf;
begin
  // no-op.
end;

procedure TToolBar.UIAElementToggle(const AId: Integer);
begin
  var LItems := GetToolItems;
  if (LItems = nil) or (AId < 0) or (AId >= LItems.Count) then
  begin
    Exit;
  end;

  var LItem := LItems[AId];
  if LItem.ItemType <> tisToggle then
  begin
    Exit;
  end;

  // DispatchClick 의 tisToggle 분기와 동일한 실경로(Checked 반전 + OnChanged 통지).
  LItem.Checked := not LItem.Checked;
  if Assigned(LItem.OnChanged) then
  begin
    LItem.OnChanged(LItem.Checked);
  end;

  Invalidate;
end;

function TToolBar.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TToolBar.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TToolBar.UIAExpanded: Boolean;
begin
  { 툴바는 자기 드롭다운 추적 상태를 따로 두지 않는다(ShowDropdown 이 모달 루프를 돌고
    반환하면 이미 닫혀 있다). 열려 있는 동안에는 그 루프 안이라 이 질의가 오지 않으므로
    False 가 정확하다 — 전역 HasActivePopup 을 쓰면 남의 팝업까지 내 것으로 보고한다. }
  Result := False;
end;

procedure TToolBar.UIAExpandSelf(const AExpand: Boolean);
begin
  { 툴바 자체는 펼침 대상이 아니다 — 드롭다운은 개별 항목이 갖는다
    (UIAElementExpand 가 CM_SCUIA_EXPAND 로 그 항목을 연다).
    다만 접기 요청은 열려 있는 팝업을 닫는 뜻으로 받아 준다. }
  if not AExpand then
  begin
    CloseAllBarPopups;
  end;
end;

{$ENDREGION}

{$REGION 'TMenuBar'}

function TMenuBar.FollowsFormFont: Boolean;
begin
  { Windows 의 글꼴이다 — 폼의 Font 를 따르지 않는다(델파이도) }
  Result := False;
end;

function TMenuBar.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

constructor TMenuBar.Create(AOwner: TComponent);
begin
  inherited;
  KeepsPlace := True;

  FAutoHotkeys := maManual;
  FItems := TMenuItems.Create(Self);
  { 주의: 주인을 주지 않는다 — 주면 항목을 채울 때마다 Update 가 이 바의 배치를 다시 하게 만든다. }
  FOverflowItems := TMenuItems.Create(nil);
  FOverflowFrom := -1;
  SetHotIndex(-1);
  FNextOpenIndex := -1;
  FOpenIndex := -1;
  FTrackingMenu := False;
  { 배율 반영은 DoItemLayout 이 한다 — 여기서는 부모가 없어 CurrentPPI 가 아직 96 이다. }
  Height := CMenuBarHeight_96;
  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 폭이 0 이면 폼에서 보이지 않는다. }
  Width := 300;
  { 주의: 탭 순서에 넣지 않는다 — 윈도우의 메뉴바는 탭으로 들어가지 않고 F10·Alt 로 들어간다. 탭 정지이면 폼이
    처음 포커스를 줄 때 첫 탭 정지인 메뉴바가 받아(DoEnter) 시작하자마자 「파일」이 눌린 듯 강조된다. }
  TabStop := False;
  FKeyboardActivation := True;
  FShortCutKeys := True;
  { 주의: 바탕색은 테마가 <b>바뀔 때</b>(ThemeChanged)만 세워졌다 — 어두운 테마로 시작하면 그 알림이 없어
    기본 흰색이 남았다(글자는 밝은 색이라 안 보임). 만들 때도 지금 테마의 색으로 세운다. }
  GiveColor(Theme('caption.bg'));
  MenuKeyAddBar(Self);
end;

destructor TMenuBar.Destroy;
begin
  MenuKeyRemoveBar(Self);

  if GActiveMenuBar = Self then
    GActiveMenuBar := nil;

  FOverflowItems.Free;
  FItems.Free;

  inherited;
end;

function TMenuBar.AddMenu(const ACaption: string; const ALangKey: string): TMenuItem;
begin
  Result := FItems.Add;
  Result.Caption := ACaption;
  Result.LangKey := ALangKey;
  FLayoutDirtyMenu := True;

  Invalidate;
end;

procedure TMenuBar.SetMenuItems(AValue: TMenuItems);
begin
  FItems.Assign(AValue);
  FLayoutDirtyMenu := True;

  Invalidate;
end;

procedure TMenuBar.SetShowFocusRect(AValue: Boolean);
begin
  if FShowFocusRect <> AValue then
  begin
    FShowFocusRect := AValue;

    Invalidate;
  end;
end;

procedure TMenuBar.Clear;
begin
  FItems.Clear;
  SetHotIndex(-1);
  FOpenIndex := -1;

  Invalidate;
end;

function TMenuBar.FindByName(const AName: string): TMenuItem;
begin
  for var I := 0 to FItems.Count - 1 do
  begin
    if SameText(FItems[I].Name, AName) then
      Exit(FItems[I]);

    var LSub := FItems[I].FindByName(AName);
    if LSub <> nil then
      Exit(LSub);
  end;

  Result := nil;
end;

procedure TMenuBar.MetricsChanged;
begin
  { 주의: 항목 폭은 글자를 재서 캐시해 둔 값이다 — 글꼴이 커지면 그대로 두면 잘린다. }
  InvalidateLayout;

  inherited;
end;

procedure TMenuBar.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  if (Operation = opRemove) and (AComponent = FImages) then
  begin
    FImages := nil;
  end;
end;

procedure TMenuBar.SetImages(AValue: TImageList);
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
end;

procedure TMenuBar.SetMaxWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FMaxWidth = AValue then
  begin
    Exit;
  end;

  FMaxWidth := AValue;
  InvalidateLayout;
end;

{ 주의: 루프 안 인라인 변수를 익명 메서드가 직접 잡으면 반복끼리 한 칸을 함께 써 모든 항목이
  마지막 값을 본다 — 인덱스는 이 함수의 파라미터로 받아 항목마다 따로 잡는다. }
function OverflowPickProc(const ASetPick: TProc<Integer>; AIndex: Integer): TMenuClickEvent;
begin
  Result :=
    procedure(ASender: TObject)
    begin
      ASetPick(AIndex);
    end;
end;

procedure TMenuBar.ShowOverflow;
begin
  if (FOverflowFrom < 0) or FTrackingMenu then
  begin
    Exit;
  end;

  { 주의: 숨긴 메뉴를 옮기지 않고 <b>이름만</b> 늘어놓는다 — 항목을 다른 컬렉션으로 옮기면 부모·주인 사슬이 바뀌어
    명령 상태 갱신이 엉뚱한 곳을 본다. 고르면 그 메뉴를 원래 모습 그대로 「»」 아래에 연다(OpenMenu). }
  var LPick := -1;
  var LSetPick: TProc<Integer> :=
    procedure(AIndex: Integer)
    begin
      LPick := AIndex;
    end;
  FOverflowItems.Clear;

  for var I := FOverflowFrom to FItems.Count - 1 do
  begin
    if not FItems[I].Visible or FItems[I].RightAligned then
      Continue;

    var LEntry := FOverflowItems.Add;
    LEntry.Caption := FItems[I].Caption;
    LEntry.Enabled := FItems[I].Enabled;
    LEntry.FClickProc := OverflowPickProc(LSetPick, I);
  end;

  if FOverflowItems.Count = 0 then
  begin
    Exit;
  end;

  FOverflowHot := True;
  Invalidate;

  try
    var LPt := ClientToScreen(Point(FOverflowBounds.Left, FOverflowBounds.Bottom));
    ShowBarPopupItems(FOverflowItems, LPt.X, LPt.Y, ZoomFactor);
  finally
    FOverflowHot := False;
    Invalidate;
  end;

  if LPick >= 0 then
  begin
    OpenMenu(LPick);
  end;
end;

procedure TMenuBar.InvalidateLayout;
begin
  FLayoutDirtyMenu := True;
  Invalidate;
end;

procedure TMenuBar.SetOwnerDraw(AValue: Boolean);
begin
  if FOwnerDraw <> AValue then
  begin
    FOwnerDraw := AValue;
    InvalidateLayout;
  end;
end;

function TMenuBar.BarItemWidth(AIndex: Integer): Integer;
begin
  var LDummy1: Integer;
  var LDummy2: Integer;
  Result := MeasureTextWidth(StripAccelKeepMnemonic(FItems[AIndex].Caption, LDummy1, LDummy2)) +
    Sc(CMenuBarItemPadding_96) * 2;

  if FItems[AIndex].OwnerDrawn then
  begin
    FItems[AIndex].MeasureOwn(Font, Result, ClientHeight);
  end;
end;

procedure TMenuBar.DoItemLayout;
var
  LX, LW: Integer;
begin
  FLayoutDirtyMenu := False;

  { 주의: 높이를 <b>글꼴에서</b> 끌어낸다 — 상수를 Sc 로만 올리면 <b>앱 줌을 놓친다</b>.
    ZoomPercent 는 ScaleBy → ChangeScale(isDpiChange=False) 라 CurrentPPI 를 <b>바꾸지
    않는다</b>(VCL: `if isDpiChange then FCurrentPPI := M`). 즉 줌에서는 글꼴만 커지고
    Sc() 값은 그대로다 — 상수로 높이를 정하면 글자가 커진 만큼 바가 안 커져 잘린다.
    Font.Height 는 DPI 와 줌 <b>둘 다</b>에 따라 커지므로 이것을 기준으로 삼는다. }
  var LBarH := Max(Sc(CMenuBarHeight_96), Abs(Font.Height) + Sc(10));
  if Height <> LBarH then
  begin
    Height := LBarH;
  end;

  var LPad := Sc(CMenuBarItemPadding_96);
  var LEdge := Sc(4);

  LX := LEdge;

  var LHasRight := False;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Visible and FItems[I].RightAligned then
    begin
      LHasRight := True;
      Break;
    end;
  end;

  FOverflowFrom := -1;
  FOverflowBounds := TRect.Empty;

  { 주의: 넘침 판정 — 다 놓았을 때의 폭을 먼저 잰다. 한도를 넘으면 「»」 자리를 남기고 들어가는 데까지만 놓는다. }
  var LWidths: TArray<Integer>;
  SetLength(LWidths, FItems.Count);
  var LTotal := LEdge * 2;

  for var I := 0 to FItems.Count - 1 do
  begin
    if not FItems[I].Visible or FItems[I].RightAligned then
      Continue;

    LWidths[I] := BarItemWidth(I);
    Inc(LTotal, LWidths[I]);
  end;

  var LLimit := 0;
  var LOverflowW := 0;

  if (FMaxWidth > 0) and not LHasRight and (LTotal > FMaxWidth) then
  begin
    LOverflowW := MeasureTextWidth(CMenuBarOverflowGlyph) + LPad * 2;
    LLimit := FMaxWidth - LEdge - LOverflowW;
  end;

  { 왼쪽 정렬 항목 }
  for var I := 0 to FItems.Count - 1 do
  begin
    if not FItems[I].Visible then
      Continue;

    if FItems[I].RightAligned then
      Continue;

    LW := LWidths[I];

    { 주의: 한도를 넘는 것부터는 빈 사각형으로 둔다 — 그리기·누르기가 빈 사각형을 건너뛴다.
      주의: 한 번 넘치면 그 뒤는 모두 숨긴다(짧은 메뉴가 뒤에서 끼어들면 차례가 뒤섞여 보인다). }
    if (LLimit > 0) and ((FOverflowFrom >= 0) or (LX + LW > LLimit)) then
    begin
      if FOverflowFrom < 0 then
      begin
        FOverflowFrom := I;
      end;

      FItems[I].Bounds := TRect.Empty;
      Continue;
    end;

    FItems[I].Bounds := Rect(LX, 0, LX + LW, ClientHeight);
    LX := LX + LW;
  end;

  if FOverflowFrom >= 0 then
  begin
    FOverflowBounds := Rect(LX, 0, LX + LOverflowW, ClientHeight);
    LX := LX + LOverflowW;
  end;

  { 주의: 오른쪽 정렬 항목이 있으면 자동 폭 조정을 멈춘다. 폭이 내용에 맞춰 줄어들면
    "오른쪽 끝"이 왼쪽 항목 바로 옆이 되어 오른쪽 정렬의 의미가 사라진다. }
  if not LHasRight then
  begin
    Width := LX + LEdge;
    Exit;
  end;

  { 오른쪽 끝에서부터 역순으로 붙인다 — 선언 순서대로 왼쪽에서 오른쪽으로 보이게 된다. }
  var LRX := ClientWidth - LEdge;

  for var I := FItems.Count - 1 downto 0 do
  begin
    if not FItems[I].Visible then
      Continue;

    if not FItems[I].RightAligned then
      Continue;

    LW := BarItemWidth(I);

    { 왼쪽 항목과 겹치면 더 밀지 않는다 — 겹친 항목은 클릭 대상이 뒤엉킨다. }
    if LRX - LW < LX then
    begin
      Break;
    end;

    FItems[I].Bounds := Rect(LRX - LW, 0, LRX, ClientHeight);
    LRX := LRX - LW;
  end;
end;

function TMenuBar.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  { 항목 자리는 그리기 때 계산한다 — 막 항목을 넣고 아직 안 그렸으면 여기서 먼저. }
  if FLayoutDirtyMenu then
  begin
    DoItemLayout;
  end;

  var LIdx := FindItemAt(AX, AY);
  if (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    Result := FItems[LIdx];
  end;
end;

function TMenuBar.FindItemAt(AX, AY: Integer): Integer;
begin
  for var I := 0 to FItems.Count - 1 do
  begin
    if not FItems[I].Visible then
      Continue;
    if PtInRect(FItems[I].Bounds, Point(AX, AY)) then
      Exit(I);
  end;
  Result := -1;
end;

procedure TMenuBar.SetHotIndex(AValue: Integer);
begin
  if FHotIndex = AValue then
  begin
    Exit;
  end;

  FHotIndex := AValue;
  ChangeHotPart(AValue);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
  NotifyLongHint;
end;

function TMenuBar.GivesCommands: Boolean;
begin
  Result := True;
end;

function TMenuBar.FocusOnClick: Boolean;
begin
  Result := False;
end;

procedure TMenuBar.DoEnter;
begin
  inherited;

  if not Focused or (FHotIndex >= 0) then
  begin
    Exit;
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Visible and FItems[I].Enabled then
    begin
      SetHotIndex(I);
      Invalidate;

      Break;
    end;
  end;
end;

procedure TMenuBar.DoExit;
begin
  { 포커스가 떠나면 키보드 커서를 거둔다 — 남겨 두면 마우스 호버처럼 보여
    지금 키가 어디로 가는지 헷갈린다. }
  if not FTrackingMenu then
  begin
    SetHotIndex(-1);
    Invalidate;
  end;

  inherited;
end;

{ 가리키는 최상위 항목의 롱힌트를 알린다. 가리키는 것이 없으면 빈 문자열. }
procedure TMenuBar.NotifyLongHint;
begin
  if not Assigned(BarLongHintNotify) then
  begin
    Exit;
  end;

  if Assigned(FItems) and (FHotIndex >= 0) and (FHotIndex < FItems.Count) then
    BarLongHintNotify(LongHintText(FItems[FHotIndex].Hint))
  else
    BarLongHintNotify('');
end;

procedure TMenuBar.DropDown(AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex < FItems.Count) then
    OpenMenu(AIndex);
end;

procedure TMenuBar.OpenMenu(AIndex: Integer; ABarMode: Boolean);
var
  LPt: TPoint;
  LItem: TMenuItem;
  LSavedTrackFunc: function: Boolean;
begin
  { 재진입 방지 — 이미 메뉴 추적(모달) 중이면 중첩 OpenMenu 가 안쪽 finally 에서
    GActiveMenuBar:=nil / FTrackingMenu:=False 로 바깥 모달의 전역 상태를 오염시켜
    이후 메뉴(F10 포함)가 전혀 동작하지 않게 된다. 인접 메뉴 전환은 FNextOpenIndex
    + while 루프로 처리되므로 재진입이 필요 없다. }
  if FTrackingMenu then
  begin
    Exit;
  end;

  LSavedTrackFunc := GPopupTrackFunc;
  GActiveMenuBar := Self;
  FTrackingMenu := True;

  try
    while True do
    begin
      if ABarMode then
      begin
        ABarMode := False;
        AIndex := TrackBarKeys(AIndex);
        if AIndex < 0 then
          Break;
        GMenuOpenedByKey := True;
      end;

      if (AIndex < 0) or (AIndex >= FItems.Count) then
        Break;

      FReturnToBar := False;
      LItem := FItems[AIndex];
      if not LItem.HasChildren then
        Break;

      FOpenIndex := AIndex;
      FNextOpenIndex := -1;
      LItem.State := [bisPressed];
      Invalidate;

      GPopupTrackFunc := MenuBarTrackFunc;

      LItem.DoPopup;

      { 주의: 숨긴 메뉴(빈 사각형)는 「»」 아래에 연다 — Alt+글자·「»」 목록·←→ 이동 어느 길로 와도 같다. }
      if LItem.Bounds.IsEmpty and not FOverflowBounds.IsEmpty then
      begin
        LPt := ClientToScreen(Point(FOverflowBounds.Left, FOverflowBounds.Bottom));
      end
      else
      begin
        LPt := ClientToScreen(Point(LItem.Bounds.Left, LItem.Bounds.Bottom));
      end;
      { 주의: 팝업은 별도 창이라 폼의 ScaleBy(줌)가 닿지 않는다 — 내 배율을 실어 보낸다. }
      ShowBarPopupItems(LItem.Items, LPt.X, LPt.Y, ZoomFactor);

      { 주의: 여기서 LItem 을 다시 쓰지 않는다. 메뉴가 떠 있는 동안 클릭 처리기가 돌았고, 그것이 메뉴바의 항목을
        다시 짰으면 LItem 은 해제됐다. 번호로 다시 찾는다. }
      if (FOpenIndex >= 0) and (FOpenIndex < FItems.Count) then
      begin
        FItems[FOpenIndex].State := [];
      end;

      var LClosed := FOpenIndex;
      AIndex := FNextOpenIndex;
      if (AIndex < 0) and FReturnToBar then
      begin
        { 맨 위 팝업에서 Esc — 닫은 메뉴 자리를 강조한 채 메뉴바 키보드 모드로 }
        FReturnToBar := False;
        ABarMode := True;
        AIndex := LClosed;
      end;
    end;
  finally
    GPopupTrackFunc := LSavedTrackFunc;
    GActiveMenuBar := nil;
    FOpenIndex := -1;
    FTrackingMenu := False;
    FReturnToBar := False;
    for var I := 0 to FItems.Count - 1 do
      FItems[I].State := [];

    { 주의: 추적이 끝나면 <b>지금 커서 자리</b>로 hot 을 다시 잡는다. FHotIndex 를 그대로
      두면, 항목을 눌러 팝업이 닫힐 때 포인터는 이미 메뉴바를 떠나 있고(대개 그 자리에서
      대화상자가 열린다) 메뉴바는 MouseMove·MouseLeave 를 받지 못한다 — 그래서 최상위
      항목의 음영이 <b>계속 남는다</b>.
      단순히 -1 로 지우지 않는 이유는 Esc 로 닫은 경우다 — 그때는 포인터가 아직 그
      항목 위에 있으므로 hot 이 남아 있는 것이 맞다. 자리를 물어보면 두 경우가 함께 맞는다. }
    var LCursor := ScreenToClient(Mouse.CursorPos);
    SetHotIndex(FindItemAt(LCursor.X, LCursor.Y));

    Invalidate;
  end;
end;

procedure TMenuBar.ApplyLanguage;

  procedure UpdateItem(AItem: TMenuItem);
  begin
    if AItem.LangKey <> '' then
      AItem.Caption := SLang(AItem.LangKey);

    for var I := 0 to AItem.Items.Count - 1 do
      UpdateItem(AItem.Items[I]);
  end;

begin
  for var I := 0 to FItems.Count - 1 do
    UpdateItem(FItems[I]);

  FLayoutDirtyMenu := True;
  Invalidate;
end;

procedure TMenuBar.ThemeChanged;
begin
  inherited;
  GiveColor(Theme('caption.bg'));
end;

procedure TMenuBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 컨테이너 배경 box — 미지정 시 Color 폴백. Color 는 ThemeChanged 가 Theme('caption.bg') 로 세운다.
    주의: 캡션바 안에 있으면 캡션바가 활성/비활성에 따라 Color 를 바꿔 준다(TCaptionBar.ApplyChildColors) —
      Theme('caption.bg') 를 바로 읽으면 창이 포커스를 잃어도 메뉴바만 활성 색으로 남는다.
    내부 메뉴 아이템 글리프는 기존 유지. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, PlainColor, LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  if FLayoutDirtyMenu then
    DoItemLayout;

  if not FOverflowBounds.IsEmpty then
  begin
    var LOvState: TBarItemStates := [];
    if FOverflowHot then
    begin
      LOvState := [bisHot];
    end;

    TBarRenderer.DrawMenuBarItem(D2D, FOverflowBounds, LOvState, CMenuBarOverflowGlyph);
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    { 주의: 빈 사각형 = 폭이 모자라 「»」 뒤로 숨긴 항목(DoItemLayout). }
    if not FItems[I].Visible or FItems[I].Bounds.IsEmpty then
      Continue;

    { 자식이 모두 비활성이면 GetEnabled 가 False — 메뉴바 항목도 비활성(회색)으로 표시.
      (CLAUDE.md: 부모 메뉴 활성 = 자식의 OR) }
    var LState := FItems[I].State;
    if not FItems[I].Enabled then
    begin
      Include(LState, bisDisabled);
    end;

    if FItems[I].OwnerDrawn then
    begin
      FItems[I].DrawOwn(D2D, Font, ClientRect, LBgCol, LState * [bisHot, bisPressed] <> []);
    end
    else
    begin
      TBarRenderer.DrawMenuBarItem(D2D, FItems[I].Bounds, LState, FItems[I].Caption,
        PartHoverAlpha(I));
    end;

    { 주의: 키보드 포커스 표시 — 마우스 호버(bisHot)와 <b>구분되어야 한다</b>. 호버는
      "가리키는 중", 포커스는 "Enter 를 누르면 이것이 열린다" 로 뜻이 다르다.
      TCustomBar(Vcl.BarBase.pas)가 쓰는 규격을 그대로 따른다 — 메뉴바는
      그 조상을 상속하지 않으므로 여기서 따로 그린다.
      주의: <b>기본은 <u>안 그린다</u></b>(<c>ShowFocusRect</c> 기본 False) —
        호버 배경만으로 충분한데 점선이 겹치면 지저분하고, 한 번 쓴 뒤로 계속 남는다. }
    if Focused and (I = FHotIndex) and FShowFocusRect then
    begin
      D2D.DrawFocusRect(FItems[I].Bounds, Theme('accent'));
    end;
  end;
end;

procedure TMenuBar.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LNewHot: Integer;
begin
  inherited;

  var LOvHot := PtInRect(FOverflowBounds, Point(AX, AY));
  if LOvHot <> FOverflowHot then
  begin
    FOverflowHot := LOvHot;
    Invalidate;
  end;

  LNewHot := FindItemAt(AX, AY);
  { 비활성 항목은 hover 강조하지 않음 }
  if (LNewHot >= 0) and not FItems[LNewHot].Enabled then
  begin
    LNewHot := -1;
  end;

  if LNewHot <> FHotIndex then
  begin
    SetHotIndex(LNewHot);
    for var I := 0 to FItems.Count - 1 do
    begin
      if I = FOpenIndex then
        FItems[I].State := [bisPressed]
      else
      if I = FHotIndex then
        FItems[I].State := [bisHot]
      else
        FItems[I].State := [];
    end;

    Invalidate;
  end;
end;

procedure TMenuBar.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton = mbLeft then
  begin
    if PtInRect(FOverflowBounds, Point(AX, AY)) then
    begin
      ShowOverflow;
      Exit;
    end;

    var LIndex := FindItemAt(AX, AY);
    if LIndex >= 0 then
    begin
      { 하위 메뉴가 없는 맨 위 항목은 누르면 바로 실행한다(델파이의 메뉴 막대도 그렇다) —
        MDI 의 최대화한 자식 창 버튼이 이런 항목이다. }
      var LItem := FItems[LIndex];
      if not LItem.HasChildren then
      begin
        if LItem.Enabled and LItem.HasExecutableTarget then
        begin
          LItem.DoClick(LItem);
        end;
        Exit;
      end;

      GMenuOpenedByKey := False;
      OpenMenu(LIndex);
    end;
  end;
end;

procedure TMenuBar.CMMouseLeave(var AMsg: TMessage);
begin
  if FOverflowHot then
  begin
    FOverflowHot := False;
    Invalidate;
  end;

  if not FTrackingMenu then
  begin
    SetHotIndex(-1);
    for var I := 0 to FItems.Count - 1 do
      FItems[I].State := [];

    Invalidate;
  end;
end;

procedure TMenuBar.CMKeyActivate(var AMsg: TMessage);
begin
  if Enabled and Visible and FKeyboardActivation and not HasActivePopup and (GActiveMenuBar = nil) then
  begin
    ActivateKeyboard;
  end;
end;

procedure TMenuBar.CMDialogChar(var AMsg: TCMDialogChar);
begin
  { 주의: Alt 를 누른 채 친 글자만 여기 온다. VCL 이 폼 아래로 뿌려 주므로 후킹이 없다.
    KeyDown 의 니모닉 매칭은 이 컨트롤이 이미 포커스를 가진 뒤에만 도는데, 메뉴바는
    보통 포커스를 갖지 않는다 — 그래서 이 경로가 없으면 캡션의 & 가 밑줄만 그리는
    거짓 약속이 된다. }
  if not (Enabled and Visible) then
  begin
    Exit;
  end;

  var LCh := UpCase(Char(AMsg.CharCode));
  if not CharInSet(LCh, ['A'..'Z', '0'..'9']) then
  begin
    Exit;
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    if not FItems[I].Visible or not FItems[I].Enabled then
    begin
      Continue;
    end;

    if GetCaptionAccelerator(FItems[I].Caption) <> LCh then
    begin
      Continue;
    end;

    { 주의: 겹치는 글자가 있어도 첫 번째를 연다 — KeyDown 은 포커스를 쥔 채 같은 키를
      되풀이하는 상황이라 순환이 맞지만, Alt+글자는 한 번에 열려야 한다. }
    GMenuOpenedByKey := True;
    OpenMenu(I);
    AMsg.Result := 1;

    Exit;
  end;
end;

function TMenuBar.WantKeyDlgCode: Word;
begin
  { 화살표/문자/Enter/Esc 를 메뉴바가 직접 받도록 선언 — 미지정 시 폼의 포커스
    네비게이션(다음 컨트롤로 Tab/화살표 이동)이 화살표를 가로채 메뉴 이동이 동작하지 않는다. }
  Result := DLGC_WANTARROWS or DLGC_WANTCHARS or DLGC_WANTALLKEYS;
end;

procedure TMenuBar.ActivateKeyboard;
begin
  var LFirstIndex := -1;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Visible and FItems[I].Enabled then
    begin
      LFirstIndex := I;
      Break;
    end;
  end;

  if LFirstIndex < 0 then
  begin
    Exit;
  end;

  { 윈도우 메뉴와 같이 F10·Alt 단독은 첫 메뉴를 강조만 하고 펼치지 않는다. 메뉴바는 키보드 포커스를 받지 않으므로
    키는 메뉴바 키보드 모드(TrackBarKeys)가 직접 읽는다. }
  OpenMenu(LFirstIndex, True);
end;

procedure TMenuBar.ReturnToBar;
begin
  FReturnToBar := True;
end;

function TMenuBar.KeyboardMode: Boolean;
begin
  Result := FKeyboardMode;
end;

function TMenuBar.KeyboardHotItem: TMenuItem;
begin
  Result := nil;
  if FKeyboardMode and (FHotIndex >= 0) and (FHotIndex < FItems.Count) then
    Result := FItems[FHotIndex];
end;

procedure TMenuBar.SetKeyboardHot(AIndex: Integer);
begin
  SetHotIndex(AIndex);
  for var I := 0 to FItems.Count - 1 do
    if I = AIndex then
      FItems[I].State := [bisHot]
    else
      FItems[I].State := [];
  Invalidate;
end;

function TMenuBar.TrackBarKeys(AIndex: Integer): Integer;
begin
  Result := -1;
  FOpenIndex := -1;
  SetKeyboardHot(AIndex);
  FKeyboardMode := True;
  try
    Result := ReadBarKeys;
  finally
    FKeyboardMode := False;
  end;
end;

function TMenuBar.ReadBarKeys: Integer;

  { ADelta 방향의 다음 고를 수 있는 항목. 끝에서는 반대쪽으로 돈다. }
  function NextIndex(AFrom, ADelta: Integer): Integer;
  begin
    Result := AFrom;
    for var LStep := 1 to FItems.Count do
    begin
      var LIdx := ((AFrom + ADelta * LStep) mod FItems.Count + FItems.Count) mod FItems.Count;
      if FItems[LIdx].Visible and FItems[LIdx].Enabled then
        Exit(LIdx);
    end;
  end;

  { 글자·숫자 키에 니모닉이 맞는 항목, 없으면 -1 }
  function MnemonicIndex(AVk: Word): Integer;
  begin
    for var I := 0 to FItems.Count - 1 do
      if FItems[I].Visible and FItems[I].Enabled and (GetCaptionAccelerator(FItems[I].Caption) = Char(AVk)) then
        Exit(I);
    Result := -1;
  end;

begin
  Result := -1;
  var LWasForeground := False;
  while not Application.Terminated do
  begin
    { 다른 프로그램이 앞으로 오면 나간다(팝업 루프와 같다 — 우리가 앞이었을 때만) }
    var LFgPid: DWORD := 0;
    var LFg := GetForegroundWindow;
    if LFg <> 0 then
      GetWindowThreadProcessId(LFg, LFgPid);
    if (LFg <> 0) and (LFgPid = GetCurrentProcessId) then
      LWasForeground := True
    else if LWasForeground and (LFg <> 0) then
      Exit;

    var LMsg: TMsg;
    if not PeekMessage(LMsg, 0, 0, 0, PM_NOREMOVE) then
    begin
      Sleep(10);
      { 다른 스레드의 Synchronize 가 기다리지 않게(팝업 루프와 같다) }
      CheckSynchronize;
      Continue;
    end;

    case LMsg.message of
      WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN, WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN, WM_NCMBUTTONDOWN:
        { 누른 자리가 평소대로 처리하게 메시지를 남겨 두고 나간다 }
        Exit;
    end;

    { 주의: 엿본 메시지를 거르지 않고 꺼낸다(맨 앞의 것 = 방금 엿본 것). 창·종류로 걸러 지우는 PeekMessage 가 키
      메시지를 지우지 못하고 False 를 낸 채 위의 것을 다시 처리해, 화살표 한 번에 두 칸씩 움직였다 }
    if not PeekMessage(LMsg, 0, 0, 0, PM_REMOVE) then
      Continue;
    Vcl.Base.Forms.NoticeUserInput(LMsg);
    case LMsg.message of
      WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN, WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN, WM_NCMBUTTONDOWN:
        begin
          { 엿본 뒤에 들어온 누름: 평소대로 보내고 나간다 }
          TranslateMessage(LMsg);
          DispatchMessage(LMsg);
          Exit;
        end;
    end;
    if LMsg.message = WM_QUIT then
    begin
      PostQuitMessage(Integer(LMsg.wParam));
      Exit;
    end;

    { 키 메시지는 여기서 읽고 버린다 — 보내면 포커스 컨트롤에 글자가 들어간다 }
    if (LMsg.message < WM_KEYFIRST) or (LMsg.message > WM_KEYLAST) then
    begin
      TranslateMessage(LMsg);
      DispatchMessage(LMsg);
      Continue;
    end;

    if (LMsg.message <> WM_KEYDOWN) and (LMsg.message <> WM_SYSKEYDOWN) then
      Continue;

    var LVk := Word(LMsg.wParam);
    { IME 가 켜져 있으면 글자가 VK_PROCESSKEY 로 온다 — 스캔 코드로 키를 찾는다 }
    if LVk = VK_PROCESSKEY then
      LVk := Word(MapVirtualKeyW(Cardinal((LMsg.lParam shr 16) and $FF), MAPVK_VSC_TO_VK));
    var LRepeat := (LMsg.lParam and (1 shl 30)) <> 0;

    case LVk of
      VK_LEFT:
        SetKeyboardHot(NextIndex(FHotIndex, -1));
      VK_RIGHT:
        SetKeyboardHot(NextIndex(FHotIndex, 1));
    else
      { 화살표 말고는 누른 채 반복되는 것을 새 누름으로 보지 않는다(이 모드를 켠 F10 의 자동반복도) }
      if LRepeat then
        Continue;
      case LVk of
        VK_ESCAPE:
          Exit;
        VK_F10, VK_MENU:
          begin
            GMenuBarExitKey := LVk;
            Exit;
          end;
        VK_DOWN, VK_UP, VK_RETURN:
          Exit(FHotIndex);
        Ord('A')..Ord('Z'), Ord('0')..Ord('9'):
          begin
            var LMnemonic := MnemonicIndex(LVk);
            if LMnemonic >= 0 then
              Exit(LMnemonic);
          end;
      end;
    end;
  end;
end;

procedure TMenuBar.OpenAdjacent(ADelta: Integer);
var
  LBase: Integer;
  LNext: Integer;
  LCount: Integer;
  LTried: Integer;
begin
  if FOpenIndex >= 0 then
    LBase := FOpenIndex
  else
    LBase := FHotIndex;

  if LBase < 0 then
  begin
    Exit;
  end;

  LCount := FItems.Count;
  LNext := LBase;
  LTried := 0;
  repeat
    LNext := (LNext + ADelta + LCount) mod LCount;
    Inc(LTried);
    if LTried >= LCount then
    begin
      Exit;
    end;
  until FItems[LNext].Visible and FItems[LNext].Enabled;

  FNextOpenIndex := LNext;
end;

procedure TMenuBar.KeyDown(var AKey: Word; AShift: TShiftState);
var
  LCount: Integer;
  LNext: Integer;
  LTried: Integer;
begin
  inherited;

  // 팝업이 열려 있는 동안은 팝업이 키 입력을 처리하므로 무시
  if FTrackingMenu then
  begin
    Exit;
  end;

  LCount := FItems.Count;

  case AKey of
  VK_LEFT:
    begin
      if FHotIndex < 0 then
      begin
        Exit;
      end;

      LNext := FHotIndex;
      LTried := 0;
      repeat
        LNext := (LNext - 1 + LCount) mod LCount;
        Inc(LTried);
        if LTried >= LCount then
        begin
          Exit;
        end;
      until FItems[LNext].Visible and FItems[LNext].Enabled;

      SetHotIndex(LNext);
      for var I := 0 to FItems.Count - 1 do
      begin
        if I = FHotIndex then
          FItems[I].State := [bisHot]
        else
          FItems[I].State := [];
      end;

      Invalidate;
      AKey := 0;
    end;
  VK_RIGHT:
    begin
      if FHotIndex < 0 then
      begin
        Exit;
      end;

      LNext := FHotIndex;
      LTried := 0;
      repeat
        LNext := (LNext + 1) mod LCount;
        Inc(LTried);
        if LTried >= LCount then
        begin
          Exit;
        end;
      until FItems[LNext].Visible and FItems[LNext].Enabled;

      SetHotIndex(LNext);
      for var I := 0 to FItems.Count - 1 do
      begin
        if I = FHotIndex then
          FItems[I].State := [bisHot]
        else
          FItems[I].State := [];
      end;

      Invalidate;
      AKey := 0;
    end;
  VK_DOWN, VK_RETURN:
    begin
      if FHotIndex >= 0 then
      begin
        GMenuOpenedByKey := True;
        OpenMenu(FHotIndex);
        AKey := 0;
      end;
    end;
  VK_ESCAPE:
    begin
      SetHotIndex(-1);
      for var I := 0 to FItems.Count - 1 do
        FItems[I].State := [];

      Invalidate;
      { 포커스를 부모 폼으로 반환 }
      var LParentForm := GetParentForm(Self);
      if LParentForm <> nil then
        LParentForm.SetFocus;
      AKey := 0;
    end;
  else
    begin
      { A–Z / 0–9: mnemonic 매칭 — 중복이면 순환, 단일이면 즉시 열기 }
      var LCh := Char(UpCase(Char(AKey)));
      if CharInSet(LCh, ['A'..'Z', '0'..'9']) then
      begin
        { 1) 매칭 수 집계 }
        var LMatchCount := 0;
        for var I := 0 to FItems.Count - 1 do
        begin
          if not FItems[I].Visible or not FItems[I].Enabled then
            Continue;

          if GetCaptionAccelerator(FItems[I].Caption) = LCh then
            Inc(LMatchCount);
        end;

        if LMatchCount = 1 then
        begin
          { 단일 매칭 — 즉시 열기 }
          for var I := 0 to FItems.Count - 1 do
          begin
            if not FItems[I].Visible or not FItems[I].Enabled then
              Continue;

            if GetCaptionAccelerator(FItems[I].Caption) = LCh then
            begin
              GMenuOpenedByKey := True;
              OpenMenu(I);
              AKey := 0;
              Break;
            end;
          end;
        end
        else
        if LMatchCount >= 2 then
        begin
          { 2개 이상 — FHotIndex 다음부터 순환하며 다음 매칭으로 하이라이트 이동 }
          var LStart := FHotIndex + 1;
          var LFound := -1;
          for var I := LStart to FItems.Count - 1 do
          begin
            if not FItems[I].Visible or not FItems[I].Enabled then
              Continue;

            if GetCaptionAccelerator(FItems[I].Caption) = LCh then
            begin
              LFound := I;
              Break;
            end;
          end;

          if LFound < 0 then
          begin
            for var I := 0 to FItems.Count - 1 do
            begin
              if not FItems[I].Visible or not FItems[I].Enabled then
                Continue;
              if GetCaptionAccelerator(FItems[I].Caption) = LCh then
              begin
                LFound := I;
                Break;
              end;
            end;
          end;

          if LFound >= 0 then
          begin
            SetHotIndex(LFound);
            for var I := 0 to FItems.Count - 1 do
            begin
              if I = FHotIndex then
                FItems[I].State := [bisHot]
              else
                FItems[I].State := [];
            end;

            Invalidate;
            AKey := 0;
          end;
        end;
      end;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TMenuBar UIA'}

function TMenuBar.UIARole: TUIARole;
begin
  Result := urMenuBar;
end;

function TMenuBar.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TMenuBar.UIAValue: string;
begin
  // 메뉴바 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TMenuBar.UIAPatterns: TUIAPatterns;
begin
  // 메뉴바 루트는 컨테이너 — 자체 패턴 없음(각 메뉴 항목이 Invoke/ExpandCollapse 를 노출).
  Result := [];
end;

function TMenuBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TMenuBar.UIAInvoke;
begin
  // 메뉴바 루트는 Invoke 대상 아님(no-op).
end;

function TMenuBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TMenuBar.UIAToggle;
begin
  // no-op.
end;

function TMenuBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TMenuBar.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TMenuBar.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  if (FItems = nil) or (FItems.Count = 0) then
  begin
    Exit;
  end;

  // 항목 Bounds 가 최신이 되도록 필요 시 레이아웃을 갱신한다.
  if FLayoutDirtyMenu then
  begin
    DoItemLayout;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      var LItem := FItems[I];
      if (LItem = nil) or (not LItem.Visible) or LItem.IsSeparator then
      begin
        Continue;
      end;

      var LTopLeft := ClientToScreen(LItem.Bounds.TopLeft);
      var LBotRight := ClientToScreen(LItem.Bounds.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urMenuItem;
      LElement.Name := UIACaptionName(LItem.Caption);
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FOpenIndex);
      LElement.Enabled := LItem.Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      // 서브메뉴(자식)가 있으면 ExpandCollapse 노출.
      if LItem.HasChildren then
      begin
        Include(LElement.Patterns, upExpandCollapse);
        LElement.Expandable := True;
        LElement.Expanded := (I = FOpenIndex);
      end;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TMenuBar.UIAElementInvoke(const AId: Integer);
begin
  if (FItems = nil) or (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  // 메뉴 항목 활성화 = 해당 메뉴 열기. OpenMenu 는 자체 모달 루프로 블로킹하므로 직접 호출하면
  // UIA 스레드가 hang 된다. PostMessage 로 메인 스레드에 위임하고 즉시 반환한다.
  if not HandleAllocated then
  begin
    Exit;
  end;

  PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(AId), 0);
end;

procedure TMenuBar.UIAElementSelect(const AId: Integer);
begin
  // 메뉴바 항목은 선택 개념 없음(no-op).
end;

procedure TMenuBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  if (FItems = nil) or (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  // 확장 = 해당 메뉴 열기. OpenMenu 의 블로킹 모달 루프를 UIA 스레드에서 직접 돌리면 hang 되므로
  // PostMessage 로 위임한다(즉시 반환). 축소는 모달 팝업 루프 특성상 별도 API 가 없어 no-op.
  if AExpand then
  begin
    if not HandleAllocated then
    begin
      Exit;
    end;

    PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(AId), 0);
  end;
end;

procedure TMenuBar.CMSCUIAExpand(var AMsg: TMessage);
begin
  // UIAElementInvoke/UIAElementExpand 가 PostMessage 로 위임한 지연 메뉴 오픈(메인 스레드 실행).
  // OpenMenu 의 모달 루프는 메인 스레드 소유이므로 UIA 스레드와 무관하다.
  // 이미 추적(모달) 중이면 OpenMenu 자체 FTrackingMenu 가드가 중복 오픈을 막는다.
  if FItems = nil then
  begin
    Exit;
  end;

  var LId := Integer(AMsg.WParam);
  if (LId < 0) or (LId >= FItems.Count) then
  begin
    Exit;
  end;

  OpenMenu(LId);
end;

function TMenuBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TMenuBar.UIASelectSelf;
begin
  // no-op.
end;

procedure TMenuBar.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TMenuBar.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TMenuBar.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TMenuBar.UIAExpanded: Boolean;
begin
  { 이 메뉴바가 실제로 메뉴를 펼쳐 놓고 있는지. 전역 HasActivePopup 을 쓰면 <b>다른</b>
    바의 팝업까지 "내가 펼쳤다"고 보고하게 되므로 자기 추적 상태를 본다. }
  Result := FTrackingMenu and (FOpenIndex >= 0);
end;

procedure TMenuBar.UIAExpandSelf(const AExpand: Boolean);
begin
  if not Enabled then
  begin
    Exit;
  end;

  if AExpand then
  begin
    { 첫 메뉴를 연다. 주의: OpenMenu 는 자체 모달 루프라 여기서 직접 부르면 UIA 스레드가
      팝업이 닫힐 때까지 막힌다 — PostMessage 로 메인 스레드에 넘기고 즉시 반환한다. }
    if FTrackingMenu or (FItems = nil) or (FItems.Count = 0) then
    begin
      Exit;
    end;

    PostMessage(Handle, CM_SCUIA_EXPAND, 0, 0);
    Exit;
  end;

  { 접기 — CloseAllBarPopups(Vcl.Bar.Popup)가 모달 추적을 끝낸다. 열려 있을 때만 부른다. }
  if FTrackingMenu then
  begin
    CloseAllBarPopups;
  end;
end;

{$ENDREGION}

{ ================================================================ }
{ 드로잉 프로시저                                                    }
{ ================================================================ }

function BarTextColor(AState: TBarItemStates): TColor;
begin
  if bisDisabled in AState then
    Result := Theme('text.secondary')
  else
  if (bisHot in AState) or (bisPressed in AState) then
  begin
    if IsDarkTheme then
    begin
      Result := $FFFFFF;
    end
    else
    begin
      Result := $000000;
    end;

  end
  else
    Result := Theme('text');
end;

function BarMenuTextColor(AState: TBarItemStates): TColor;
begin
  if bisDisabled in AState then
    Result := Theme('text.secondary')
  else
  if bisHot in AState then
  begin
    if IsDarkTheme then
    begin
      Result := $FFFFFF;
    end
    else
    begin
      Result := $000000;
    end;

  end
  else
    Result := Theme('text');
end;

{ ---- D2D 드로잉 ---- }

{$REGION 'TBarRenderer'}

class procedure TBarRenderer.DrawSeparator(AD2D: TD2DCanvas;
  const ARect: TRect; AVertical: Boolean; AColor: TColor);
begin
  if AVertical then
    AD2D.DrawVLine(ARect.Left + ARect.Width div 2, ARect.Top + AD2D.ScaledPx(6), ARect.Bottom - AD2D.ScaledPx(6), AColor, 0.4)
  else
    AD2D.DrawHLine(ARect.Left + AD2D.ScaledPx(4), ARect.Right - AD2D.ScaledPx(4), ARect.Top + ARect.Height div 2, AColor, 0.4);
end;

class procedure TBarRenderer.DrawMenuBarItem(AD2D: TD2DCanvas;
  const ARect: TRect; AState: TBarItemStates; const ACaption: string; AHoverAlpha: Single);
var
  LTextColor: TColor;
  LInner: TRect;
  LHover: TColor;
  LDisplay: string;
  LMnemonicPos: Integer;
  LMnemonicLen: Integer;
  LPrefixW: Integer;
  LMnemonicW: Integer;
  LTotalW: Integer;
  LTextLeft: Integer;
  LUnderlineX1: Integer;
  LUnderlineX2: Integer;
  LUnderlineY: Integer;
begin
  { 96DPI 기준 2px 안쪽 — 배율은 캔버스에서 꺼낸다(여기는 컨트롤이 아니다). }
  var LInset := AD2D.ScaledPx(2);
  LInner := Rect(ARect.Left + LInset, ARect.Top + LInset,
    ARect.Right - LInset, ARect.Bottom - LInset);

  if IsDarkTheme then
  begin
    LHover := $4D4D4D;
  end
  else
  begin
    LHover := $D0D0D0;
  end;

  { 주의: 세기를 받았으면 그것으로, 아니면 bisHot 유무로 판정한다. 세기로 그려야
    마우스가 이미 빠져나가 상태가 지워진 항목도 빠지는 동안 계속 그려진다. }
  var LHoverT := AHoverAlpha;
  if LHoverT < 0 then
  begin
    LHoverT := 0;
    if bisHot in AState then
    begin
      LHoverT := 1;
    end;
  end;

  if bisPressed in AState then
  begin
    AD2D.FillRoundRect(LInner, AD2D.ScaledPx(3), LHover);
  end
  else
  if LHoverT > 0.001 then
  begin
    AD2D.FillRoundRect(LInner, AD2D.ScaledPx(3), LHover, 0.7 * LHoverT);
  end;

  LTextColor := BarTextColor(AState);

  { 메뉴 표시용 캡션: & 제거, 괄호 보존, mnemonic 위치 추출 }
  LDisplay := StripAccelKeepMnemonic(ACaption, LMnemonicPos, LMnemonicLen);

  { DrawTextRect 의 내부 StripAccelerator 가 살아남은 & 를 재strip 하지 않도록
    표시용 문자열의 & 를 && 로 재이스케이프(StripAccelerator 가 && → & 로 복원).
    너비/밑줄 계산엔 원본 LDisplay 사용. }
  var LDrawText := StringReplace(LDisplay, '&', '&&', [rfReplaceAll]);
  { 주의: 패딩은 <b>좌우 양쪽</b>에 먹는다. 기본 4 를 그대로 두면 고배율에서 글자에 견줘
    여백이 없어 보이고, 항목 폭을 잰 쪽(DoItemLayout)과 어긋나 말줄임이 뜰 수 있다. }
  AD2D.DrawTextRect(ARect, LDrawText, taCenter, LTextColor, 1.0, AD2D.ScaledPx(4));

  { mnemonic 글자 밑줄 — 메뉴 활성/hover 상태(Hot 또는 Pressed)에서만 표시 }
  if (LMnemonicPos >= 1) and ([bisHot, bisPressed] * AState <> []) then
  begin
    LTotalW := AD2D.TextWidth(LDisplay);
    LTextLeft := ARect.Left + (ARect.Width - LTotalW) div 2;

    { 접두어 폭. 주의: 잘라 재면 커닝이 경계에서 끊겨 <b>밑줄이 글자와 어긋난다</b> —
      온전한 문자열의 레이아웃에 위치를 묻는다. }
    LPrefixW := Round(AD2D.TextPrefixWidth(LDisplay, LMnemonicPos - 1));

    { mnemonic 문자 폭 — 같은 레이아웃에서 두 위치의 차로 구한다. }
    LMnemonicW := Round(AD2D.TextPrefixWidth(LDisplay, LMnemonicPos - 1 + LMnemonicLen)) - LPrefixW;

    LUnderlineX1 := LTextLeft + LPrefixW;
    LUnderlineX2 := LUnderlineX1 + LMnemonicW;
    { 텍스트 하단 기준선 아래 1px }
    LUnderlineY := ARect.Top + (ARect.Height * 3) div 4;

    AD2D.DrawHLine(LUnderlineX1, LUnderlineX2, LUnderlineY, LTextColor);
  end;
end;

class function TBarRenderer.MenuHoverColor: TColor;
begin
  if IsDarkTheme then
  begin
    Result := $4D4D4D;
  end
  else
  begin
    Result := $D0D0D0;
  end;
end;

class procedure TBarRenderer.DrawMenuBg(AD2D: TD2DCanvas; const ARect: TRect);
begin
  { 메뉴바는 툴바와 같은 상단 크롬 톤(tab.bar)을 사용해 단차 없이 통일.
    (과거엔 bg 를 썼으나 슬레이트 계열처럼 bg/tab.bar 명도차가 큰 팔레트에서
    메뉴바만 어둡게 떠 보이는 문제가 있었다.) }
  AD2D.FillRect(ARect, Theme('tab.bar'));
  AD2D.DrawRect(ARect, Theme('border'), 0.6);
end;

{ 주의: 키 캡 치수 상수를 <b>여기 다시 적지 않는다</b> — 원본은 <c>Vcl.Direct2D</c> 안에 있고
  (<c>CKbdPadH_96</c>·<c>CKbdGap_96</c>·<c>CKbdHeight_96</c>·<c>CKbdFontName</c>),
  그리는 것도 재는 것도 그쪽이다. 여기 사본이 있으면 <b>배율을 안 올린 값</b>과 견주게
  되어 고DPI 에서 캡이 어긋난다. 높이가 필요하면 <c>AD2D.KbdCapHeight</c> 를 묻는다. }

{ 단축키 문자열을 mkdocs 스타일 키 캡 그룹 너비로 측정 (예: "Ctrl+S" → 2개 박스). }
function MeasureKbdShortcut(AFont: TFont; const AShortcut: string; APPI: Integer = 0; AZoom: Single = 1): Integer;
begin
  Result := 0;
  if AShortcut = '' then
  begin
    Exit;
  end;

  { 렌더(DrawKbdCap)와 동일 측정으로 통일 — 키 캡은 고정 폰트(CKbdFontName/CKbdFontSize 7.5pt)다.
    메뉴 폰트(AFont, DPI 스케일) 크기로 예약하면 렌더 너비와 어긋난다(고DPI·1자에서 두드러짐).
    AFont 는 무관해 무시한다(시그니처는 호출부 호환을 위해 유지). }
  var LCanvas := TD2DCanvas.Create;

  { 주의: 재는 배율이 그리는 배율과 같아야 한다 — 여기가 좁게 잡히면 팝업이 키 캡 자리를
    덜 남겨 단축키가 캡션과 겹치거나 잘린다. 자유 함수라 배율을 알 수 없으므로
    호출자(팝업)가 자기 CurrentPPI 를 넘긴다. 0 이면 캔버스 기본값을 쓴다. }
  if APPI > 0 then
  begin
    LCanvas.PPI := APPI;
  end;

  { 키 캡은 고정 pt 라 앱 줌을 아무도 키워 주지 않는다 — 재는 쪽에도 같은 줌을 준다.
    그리는 쪽만 키우면 잰 자리보다 캡이 넓어져 캡션과 겹친다. }
  LCanvas.Zoom := AZoom;

  try
    Result := LCanvas.MeasureKbdCap(AShortcut);
  finally
    LCanvas.Free;
  end;
end;

procedure AssignMenuAccelerators(AItems: TMenuItems);
const
  CFallback = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  function IsAccelChar(AChar: Char): Boolean;
  begin
    Result := CharInSet(AChar, ['A'..'Z', 'a'..'z', '0'..'9']);
  end;

var
  LUsed: string;
begin
  if AItems = nil then
  begin
    Exit;
  end;

  LUsed := '';

  // 1) 명시적 액셀러레이터를 먼저 수집(형제 항목 간 중복 회피용).
  for var LItem in AItems do
  begin
    if LItem.IsSeparator then
    begin
      Continue;
    end;

    var LAcc := GetCaptionAccelerator(LItem.Caption);
    if LAcc <> #0 then
    begin
      LUsed := LUsed + LAcc;
    end;
  end;

  // 2) 액셀러레이터가 없는 항목에 부여.
  for var LItem in AItems do
  begin
    if LItem.IsSeparator then
    begin
      Continue;
    end;

    { 주의: 비활성 항목에는 붙이지 않는다 — 눌러도 실행되지 않으니 밑줄이 <b>거짓 약속</b>이
      된다. 메뉴 맨 위 <b>제목 줄</b>(비활성 항목으로 만드는 관용구)에 「제목(&J)」 처럼
      붙는 것을 막는 자리이기도 하다. }
    if not LItem.Enabled then
    begin
      Continue;
    end;

    if GetCaptionAccelerator(LItem.Caption) <> #0 then
    begin
      Continue;
    end;

    // 명령/언어키 기반 캡션은 GetCaption 이 FCaption 을 무시하므로 대입해도 효과 없음 → 건너뜀.
    if (LItem.Command <> nil) or (LItem.LangKey <> '') then
    begin
      Continue;
    end;

    var LCap := LItem.Caption;
    var LDone := False;

    // 캡션 내 미사용 영숫자 앞에 & 삽입(밑줄).
    for var I := 1 to Length(LCap) do
    begin
      if IsAccelChar(LCap[I]) and (Pos(UpCase(LCap[I]), LUsed) = 0) then
      begin
        LItem.Caption := Copy(LCap, 1, I - 1) + '&' + Copy(LCap, I, MaxInt);
        LUsed := LUsed + UpCase(LCap[I]);
        LDone := True;
        Break;
      end;
    end;

    // 사용할 영숫자가 없으면(한글 전용 등) "(&X)" 로 덧붙임. 단, 캡션이 생략부호(...)로
    // 끝나면 액셀러레이터를 그 앞에 넣어 "이름(&X)..." 형태로 만든다(끝에 붙이면 "이름...(&X)"
    // 가 되어 표준 표기법에 어긋난다).
    if not LDone then
    begin
      // 후행 생략부호 분리 — "..."(3점) 또는 "…"(U+2026 단일 문자) 모두 대응.
      var LSuffix := '';
      var LBase := LCap;
      if LBase.EndsWith('...') then
      begin
        LSuffix := '...';
        LBase := Copy(LBase, 1, Length(LBase) - 3);
      end
      else
      if LBase.EndsWith('…') then
      begin
        LSuffix := '…';
        LBase := Copy(LBase, 1, Length(LBase) - 1);
      end;

      { 주의: <b>단축키의 글자를 먼저 쓴다</b> — 맥락 없이 a,b,c,d 알파벳순으로 붙이면
        어색하다. 「새로 만들기 Ctrl+N」의 자연스러운
        밑줄은 <b>N</b> 이지 A 가 아니다 — 윈도우 한국어판이 그렇게 한다. 캡션이 한글뿐이라
        딸 글자가 없을 때, 그 항목이 이미 들고 있는 <b>단축키</b>가 유일한 단서다.
        주의: 알파벳 순번은 그 단서마저 없을 때의 <b>마지막 자리</b>다. }
      var LKey := #0;
      var LShort := LItem.Shortcut;

      if LShort <> '' then
      begin
        var LPlus := LShort.LastIndexOf('+') + 1;   { 0-기반 → 1-기반 }
        var LTail := Copy(LShort, LPlus + 1, MaxInt);

        if (Length(LTail) = 1) and IsAccelChar(LTail[1]) and
          (Pos(UpCase(LTail[1]), LUsed) = 0) then
        begin
          LKey := UpCase(LTail[1]);
        end;
      end;

      if LKey <> #0 then
      begin
        LItem.Caption := LBase + '(&' + LKey + ')' + LSuffix;
        LUsed := LUsed + LKey;
      end
      else
      begin
        for var K := 1 to Length(CFallback) do
        begin
          if Pos(CFallback[K], LUsed) = 0 then
          begin
            LItem.Caption := LBase + '(&' + CFallback[K] + ')' + LSuffix;
            LUsed := LUsed + CFallback[K];
            Break;
          end;
        end;
      end;
    end;
  end;
end;

{ ARect.Right 를 기준으로 키 캡 그룹을 우측 정렬하여 그린다. ARect.Top/Bottom 으로 수직 중앙 정렬. }
procedure DrawKbdShortcut(AD2D: TD2DCanvas; const ARect: TRect; const AShortcut: string;
  ABaseColor: TColor);
var
  LTotalW: Integer;
  LX: Integer;
  LY: Integer;
begin
  if AShortcut = '' then
  begin
    Exit;
  end;

  LTotalW := AD2D.MeasureKbdCap(AShortcut);

  { 수직 중앙 정렬 — 주의: 높이는 <b>캔버스에 묻는다</b>. 96DPI 논리값(16)을 여기 적어 두고
    그대로 견주면 고DPI 에서 캡이 <b>위로 치우친다</b> — 캡 자신은 배율을 올려 그린다. }
  LY := ARect.Top + (ARect.Height - AD2D.KbdCapHeight) div 2;
  { 우측 정렬 — 그룹 끝이 ARect.Right }
  LX := ARect.Right - LTotalW;

  { 주의: 색은 <c>DrawShortcutText</c>(Vcl.Controls) 이 정한다 — 여기서 밝기를 틀던 식은 핫키
    편집 칸에도 같은 모양으로 복사돼 있었다. 하나만 고치면 둘이 갈린다. }
  DrawShortcutText(AD2D, LX, LY, AShortcut, ABaseColor);
end;

function TMenuMetrics.ExtraPadding: Integer;
begin
  Result := Max(0, PaddingH - CBarMenuItemPaddingH);
end;

class procedure TBarRenderer.DrawMenuItem(AD2D: TD2DCanvas; const ARect: TRect;
  AState: TBarItemStates; const ACaption, AShortcut: string;
  AHasSubmenu, AIsSeparator: Boolean; AShortcutWidth: Integer; APPI: Integer;
  AHoverAlpha: Single; const ASubCaption: string);
var
  LTextColor: TColor;
  LTextRect: TRect;
  LDisplay: string;
  LMnemonicPos: Integer;
  LMnemonicLen: Integer;
  LPrefixW: Integer;
  LMnemonicW: Integer;
  LUnderlineX1: Integer;
  LUnderlineX2: Integer;
  LUnderlineY: Integer;
begin
  { 좌우 여백을 넓힌 만큼 안쪽 — 강조 배경만 줄 전체(ARect)를 쓴다. }
  var LRow := ARect;
  LRow.Inflate(-AD2D.ScaledPx(MenuMetrics.ExtraPadding), 0);

  if AIsSeparator then
  begin
    { 점선 구분선 — 1px 점을 3px 간격으로(점 1 + 여백 2).
      주의: <b>불투명 · border.strong 으로 찍는다</b> — border · 알파 0.55 는 점선의 성긴 점과 겹쳐
      밝은 테마에서 묶음 사이가 거의 보이지 않는다. }
    var LSepY := ARect.Top + ARect.Height div 2;
    { 주의: 거터·여백은 96DPI 논리값이다 — 팝업(Sc)이 같은 값으로 아이콘 자리와 창 폭을 잡으므로
      여기서도 캔버스 배율(ScaledPx, PPI+줌)로 올려야 글자가 아이콘 위로 올라오지 않는다. }
    var LSepX := LRow.Left + AD2D.ScaledPx(CBarMenuGutterWidth + 4);
    var LSepRight := LRow.Right - AD2D.ScaledPx(4);
    while LSepX < LSepRight do
    begin
      AD2D.FillRect(Rect(LSepX, LSepY, LSepX + 1, LSepY + 1), Theme('border.strong'));
      Inc(LSepX, 3);
    end;
    Exit;
  end;

  { 주의: 세기를 받았으면 그것으로, 아니면 bisHot 유무로 판정한다. 세기로 그려야
    마우스가 이미 빠져나가 상태가 지워진 항목도 빠지는 동안 계속 그려진다. }
  var LHoverT := AHoverAlpha;
  if LHoverT < 0 then
  begin
    LHoverT := 0;
    if bisHot in AState then
    begin
      LHoverT := 1;
    end;
  end;

  if LHoverT > 0.001 then
  begin
    AD2D.FillRoundRect(Rect(ARect.Left + AD2D.ScaledPx(3), ARect.Top + 1, ARect.Right - AD2D.ScaledPx(3), ARect.Bottom - 1), AD2D.ScaledPx(3),
      TBarRenderer.MenuHoverColor, 0.8 * LHoverT);
  end;

  LTextColor := BarMenuTextColor(AState);

  if bisChecked in AState then
  begin
    var LCX := LRow.Left + AD2D.ScaledPx(CBarMenuGutterWidth) div 2;
    var LCY := ARect.Top + ARect.Height div 2;

    if bisRadio in AState then
    begin
      { 라디오 항목 — 가운데 점. 체크마크와 모양을 달리해 "여럿 중 하나"임을 알린다. }
      AD2D.FillCircle(LCX, LCY, MulDiv(3, APPI, 96), LTextColor);
    end
    else
    begin
      { 체크마크는 캔버스 헬퍼를 쓴다 — 직선 두 개로 그리면 꺾이는 지점에서 두께가 튄다
        (DrawCheckmark 주석의 리뷰 108 참조). 크기도 DPI 로 스케일된다. }
      AD2D.DrawCheckmark(LCX, LCY, MulDiv(10, APPI, 96), LTextColor);
    end;
  end;

  LTextRect := LRow;
  LTextRect.Left := LRow.Left + AD2D.ScaledPx(CBarMenuGutterWidth + 8);

  { 두 줄 항목 — 캡션은 <b>윗줄 안에서만</b> 세로 가운데를 잡는다. 이 제한이 없으면
    캡션이 두 줄 전체의 가운데로 내려와 부제와 겹친다. 배경·체크마크는 ARect 전체를
    쓰므로 위에서 이미 그렸다(하이라이트가 반쪽이 되면 안 된다). }
  if ASubCaption <> '' then
  begin
    LTextRect.Bottom := ARect.Top + AD2D.ScaledPx(MenuMetrics.ItemHeight);
  end;

  var LShortArea := AShortcutWidth;
  if (LShortArea = 0) and (AShortcut <> '') then
    LShortArea := AD2D.ScaledPx(80);

  if AShortcut <> '' then
    LTextRect.Right := LRow.Right - LShortArea - AD2D.ScaledPx(24)
  else
  if AHasSubmenu then
    LTextRect.Right := LRow.Right - AD2D.ScaledPx(20)
  else
    LTextRect.Right := LRow.Right - AD2D.ScaledPx(12);

  { 메뉴 표시용 캡션: & 제거, 괄호 보존, mnemonic 위치 추출 }
  LDisplay := StripAccelKeepMnemonic(ACaption, LMnemonicPos, LMnemonicLen);

  { DrawTextRect 의 내부 StripAccelerator 가 살아남은 & 를 재strip 하지 않도록
    표시용 문자열의 & 를 && 로 재이스케이프(StripAccelerator 가 && → & 로 복원).
    너비/밑줄 계산엔 원본 LDisplay 사용. }
  var LDrawText := StringReplace(LDisplay, '&', '&&', [rfReplaceAll]);

  { 주의: 기본 항목만 잠시 굵은 폰트로 바꾸고 다시 되돌린다 — 캔버스 폰트는 팝업이 한 번 세워
    두고 전 항목이 공유하므로, 되돌리지 않으면 이후 항목까지 굵어진다
    (TTreeNode.Bold 와 같은 처방). 아래 mnemonic 밑줄 계산도 이 폰트로 재야
    글자와 어긋나지 않으므로 되돌리기는 그 뒤에 둔다. }
  var LWasBold := AD2D.FontBold;
  if (bisDefault in AState) and not LWasBold then
  begin
    AD2D.SetFont(AD2D.FontFamily, AD2D.FontSize, True, AD2D.FontItalic);
  end;

  AD2D.DrawTextRect(LTextRect, LDrawText, taLeftJustify, LTextColor, 1.0, 0, True);

  { mnemonic 글자 밑줄 — 드롭다운은 항상 키보드 대상이므로 상시 표시 }
  if (LMnemonicPos >= 1) and (not (bisDisabled in AState)) then
  begin
    { 접두어 폭. 주의: 잘라 재면 커닝이 경계에서 끊겨 <b>밑줄이 글자와 어긋난다</b> —
      온전한 문자열의 레이아웃에 위치를 묻는다. }
    LPrefixW := Round(AD2D.TextPrefixWidth(LDisplay, LMnemonicPos - 1));

    { mnemonic 문자 폭 — 같은 레이아웃에서 두 위치의 차로 구한다. }
    LMnemonicW := Round(AD2D.TextPrefixWidth(LDisplay, LMnemonicPos - 1 + LMnemonicLen)) - LPrefixW;

    LUnderlineX1 := LTextRect.Left + LPrefixW;
    LUnderlineX2 := LUnderlineX1 + LMnemonicW;
    { 텍스트 하단 기준선 아래 1px }
    LUnderlineY := ARect.Top + (ARect.Height * 3) div 4;

    AD2D.DrawHLine(LUnderlineX1, LUnderlineX2, LUnderlineY, LTextColor);
  end;

  { 캡션·밑줄을 다 그렸으니 폰트를 되돌린다 — 단축키 캡·다음 항목은 보통 굵기다. }
  if (bisDefault in AState) and not LWasBold then
  begin
    AD2D.SetFont(AD2D.FontFamily, AD2D.FontSize, False, AD2D.FontItalic);
  end;

  { 아랫줄(부제) — 한 급 작게, 흐린 색으로. 제목만으로 같은 것이 여럿일 때 가려 준다. }
  if ASubCaption <> '' then
  begin
    var LSubRect := LRow;
    LSubRect.Left := LTextRect.Left;
    LSubRect.Right := LRow.Right - AD2D.ScaledPx(12);
    LSubRect.Top := ARect.Top + AD2D.ScaledPx(MenuMetrics.ItemHeight);

    var LSubSize := AD2D.FontSize;
    AD2D.SetFont(AD2D.FontFamily, LSubSize - 1, False, AD2D.FontItalic);

    { 주의: 경로는 <b>끝</b>이 중요하다 — 뒤쪽 말줄임으로 자르면 정작 봐야 할 파일명이 사라진다.
      가운데를 자를 근거가 없으면(구분자 없음) 빈 문자열이 오고, 그때는 평소대로 맡긴다. }
    var LSubText := ShortenPathText(AD2D, ASubCaption, LSubRect.Width);
    if LSubText = '' then
    begin
      LSubText := ASubCaption;
    end;

    AD2D.DrawTextRect(LSubRect, LSubText, taLeftJustify,
      Theme('text.secondary'), 1.0, 0, True);

    AD2D.SetFont(AD2D.FontFamily, LSubSize, LWasBold, AD2D.FontItalic);
  end;

  if AShortcut <> '' then
  begin
    { mkdocs 스타일 키 캡 — 캡이 얹히는 면(메뉴 배경)을 넘기면 대비는 그쪽이 잡는다. }
    LTextRect.Left := LRow.Right - LShortArea - AD2D.ScaledPx(16);
    LTextRect.Right := LRow.Right - AD2D.ScaledPx(12);

    DrawKbdShortcut(AD2D, LTextRect, AShortcut, Theme('bg'));
  end;

  if AHasSubmenu then
  begin
    { 서브메뉴 ▶ — 캔버스 헬퍼로 그린다(손으로 찍으면 크기·DPI 가 제각각이 된다).
      DrawArrow 는 밑변 2×ASize / 높이 ASize 라, 세로로 긴 ▶ 는 ASize=4 로 밑변 8 이 된다. }
    var LSize := MulDiv(4, APPI, 96);
    AD2D.DrawArrow(LRow.Right - MulDiv(10, APPI, 96), ARect.Top + ARect.Height div 2,
      adRight, LTextColor, LSize);
  end;
end;

{$ENDREGION}

{ 주의: <c>finalization</c> 은 <c>initialization</c> 이 있어야 쓸 수 있다(비어 있어도 된다). }
{$REGION 'TToolSubItem (Action)'}
function TToolSubItem.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TToolSubItem.SetAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged);
end;

procedure TToolSubItem.ActionChanged;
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
  if icHint in LAct.Changes then
    Hint := LAct.Hint;
  if icChecked in LAct.Changes then
    Checked := LAct.Checked;
  if (icImage in LAct.Changes) and (LAct.ImageName <> '') then
  begin
    IconName := LAct.ImageName;
  end;
end;

procedure TToolSubItem.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;

destructor TToolSubItem.Destroy;
begin
  FreeAndNil(FActionLink);

  inherited;
end;
{$ENDREGION}

var
  BarResStrings: array[0..0] of TResStringItem;

initialization
  BarResStrings[0].Res := @SBarCommandNotFoundMenuItemSkippedFormat; BarResStrings[0].Name := 'SBarCommandNotFoundMenuItemSkippedFormat';
  RegisterLangStrings('Vcl.Bar', BarResStrings);
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TToolBar, TMenuBar, TPopupMenu]);

finalization
  FreeAndNil(GMenuKeyAppHook);
  if GMenuKeyHook <> 0 then
  begin
    UnhookWindowsHookEx(GMenuKeyHook);
    GMenuKeyHook := 0;
  end;

  FreeAndNil(GMenuKeyBars);
  FreeAndNil(GMenuKeyPopups);
  FreeAndNil(GIdleBars);
  FreeAndNil(GIdleHook);
  UnregisterLangStrings(BarResStrings);

end.