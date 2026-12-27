/// <summary>
///   툴바·상태바 공통 데이터 모델 및 레이아웃·페인트·히트테스트 엔진.
///   TBarItem(TCollectionItem), TBarItems(TOwnedCollection),
///   TCustomBar(TCustomControl)을 정의합니다.
/// </summary>
unit Vcl.BarBase;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.TypInfo,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Controls,
  Vcl.CommandManager,
  Vcl.MenuManager,
  Vcl.Direct2D,
  Vcl.ImgList,   // Images/ImageIndex 연동 — 툴바·메뉴바·상태바가 함께 얻는다
  System.Log,         // 해석되지 않는 CommandName 진단
  Vcl.PropertyTypes,
  Vcl.Themes,
  Vcl.UITypes;
{$ENDREGION}

const
  /// <summary>바의 <c>Images</c> 가 바뀌었다 — 바가 자식 컨트롤에게 알린다(<c>TToolButton</c> 은 자기 목록이 없으면
  ///   바의 목록에서 그린다).</summary>
  CM_SCBAR_IMAGES = WM_APP + 224;

var
  /// <summary>
  ///   <b>실행 수단이 없는 항목을 자동으로 비활성 표시</b>할지 여부. 기본 False.
  /// </summary>
  /// <remarks>
  ///   켜면 클릭 핸들러도 없고 <c>CommandName</c> 도 해석되지 않는 메뉴·툴바 항목이
  ///   회색으로 그려진다 — 눌러도 아무 일이 없는 항목을 사용자에게 정직하게 보여준다.
  ///   <para>주의: 기본이 False 인 이유: 항목을 먼저 만들고 핸들러를 <b>나중에</b> 배선하는 코드가
  ///   흔한데, 그런 앱에서 켜면 멀쩡하던 버튼이 회색이 된다. 앱이 시작 시 한 번 켜는
  ///   전역 정책 스위치로 쓴다.</para>
  ///   <para>디자인타임에는 이 값과 무관하게 적용되지 않는다 — 디자이너에서 항목이
  ///   전부 회색이면 작업할 수 없다.</para>
  /// </remarks>
  AutoDisableDeadItems: Boolean = False;

type
  /// <summary>
  ///   바 아이템의 런타임 상태 플래그
  /// </summary>
  TBarItemState = (
    bisHot,
    bisPressed,
    bisChecked,
    bisDisabled,
    /// <summary>
    ///   라디오 항목(같은 <c>GroupIndex</c> 안에서 배타 선택). <c>bisChecked</c> 와 함께 오면
    ///   체크마크 대신 <b>가운데 점</b>으로 그린다 — 윈도우 메뉴의 통상 표기다.
    /// </summary>
    bisRadio,
    /// <summary>
    ///   기본 항목(VCL <c>TMenuItem.Default</c> 대응) — 캡션을 <b>굵게</b> 그린다. 더블클릭했을 때
    ///   실행될 항목이 어느 것인지 알리는 윈도우 탐색기 관용 표기다.
    /// </summary>
    /// <remarks>주의: 굵게 그린 뒤에는 <b>폰트를 반드시 되돌려야</b> 한다 — 캔버스 폰트는 항목들이
    ///   공유하므로 되돌리지 않으면 이후 항목까지 굵어진다.</remarks>
    bisDefault
  );
  { 주의: 새 상태는 반드시 <b>끝에</b> 추가한다. 집합형이라 중간에 넣으면 기존 값의 비트가 밀린다. }

  /// <summary>
  ///   바 아이템 상태 집합
  /// </summary>
  TBarItemStates = set of TBarItemState;

  TBarItem = class;
  TBarItems = class;

  /// <summary>
  ///   툴바·상태바 공통 아이템 기본 클래스.
  ///   CommandName이 지정된 경우 TCommandManager에서 Caption/Icon/Enabled를 해석합니다.
  /// </summary>
  TBarItem = class(TCollectionItem)
  private
    FAlign: TAlignment;
    FBounds: TRect;
    FCaption: string;
    FAccessibleName: string;
    FCommandName: string;
    FEnabled: Boolean;
    FHint: string;
    FHintKey: string;
    FIconName: string;
    FImageIndex: Integer;
    FMarginY: Integer;
    FMenuId: string;
    FName: string;
    FState: TBarItemStates;
    FTag: NativeInt;
    FVisible: Boolean;
    FWidth: Integer;
    FOverflowed: Boolean;

    procedure SetAlign(AValue: TAlignment);
    procedure SetCaption(const AValue: string);
    procedure SetCommandName(const AValue: string);
    procedure SetEnabled(AValue: Boolean);
    procedure SetImageIndex(AValue: Integer);
    procedure SetHintKey(const AValue: string);
    procedure SetIconName(const AValue: string);
    procedure SetMarginY(AValue: Integer);
    procedure SetName(const AValue: string);
    procedure SetVisible(AValue: Boolean);
    procedure SetWidth(AValue: Integer);
  protected
    /// <summary>연결된 액션의 아이콘 이름. 액션을 들지 않는 항목은 빈 문자열.</summary>
    /// <remarks><see cref="GetDisplayIcon"/> 의 마지막 물러설 자리다 — 자기 IconName·명령 아이콘이 모두 없을 때만 쓴다.</remarks>
    function  ActionIconName: string; virtual;
    /// <summary>
    ///   소유 D2D 캔버스 기준으로 아이템 너비를 계산합니다.
    /// </summary>
    /// <param name="AD2D">렌더링에 사용할 D2D 캔버스</param>
    /// <returns>계산된 너비(픽셀)</returns>
    function  CalcWidth(AD2D: TD2DCanvas): Integer; virtual; abstract;

    /// <summary>툴팁 문자열을 세팅합니다.</summary>
    /// <param name="AValue">툴팁 문자열.</param>
    /// <remarks>
    ///   주의: <b>파생이 재정의한다.</b> 컨트롤을 담는 항목(<c>tisControlHost</c>)은 마우스가
    ///   <b>자식 컨트롤 위</b>에 있으므로 VCL 이 힌트를 그 컨트롤에게 묻는다 — 항목에만
    ///   달아 둔 힌트는 <b>영영 뜨지 않는다</b>. 파생이 자식에게 넘겨 준다.
    /// </remarks>
    procedure SetHint(const AValue: string); virtual;

    /// <summary>
    ///   D2D 캔버스에 아이템을 렌더링합니다.
    /// </summary>
    /// <param name="AD2D">렌더링에 사용할 D2D 캔버스</param>
    procedure PaintTo(AD2D: TD2DCanvas); virtual; abstract;
  public
    constructor Create(ACollection: TCollection); override;

    /// <summary>다른 항목의 값을 그대로 받습니다(<c>published</c> 프로퍼티 전부).</summary>
    /// <remarks>
    ///   주의: 이것이 없으면 <c>Items := 다른목록</c> 같은 컬렉션 대입이 RTL 의
    ///   <c>TPersistent.AssignTo</c> 로 떨어져 <b>EConvertError</b> 가 난다 — 세터가
    ///   "Assign 으로 복사합니다"라고 적혀 있어도 실제로는 복사되지 않는다.
    /// </remarks>
    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   표시 캡션을 반환합니다.
    ///   자체 Caption이 설정된 경우 그 값을 우선하며,
    ///   CommandName이 지정된 경우 커맨드 Caption을 반환합니다.
    /// </summary>
    /// <returns>표시용 캡션 문자열</returns>
    function  GetDisplayCaption: string;

    /// <summary>
    ///   이 아이템의 <c>CommandName</c> 을 해석합니다. 없으면 nil.
    /// </summary>
    /// <remarks>
    ///   주의: 조회는 이 한 곳에서만 한다 — 캡션·아이콘·활성·클릭이 같은 줄을 각자 복사해
    ///   가지면 한 곳만 고쳤을 때 나머지가 어긋난다.
    /// </remarks>
    function  ResolveCommand: TCommand;

    /// <summary>
    ///   이 항목을 눌렀을 때 <b>실제로 실행될 것이 있는지</b>.
    /// </summary>
    /// <returns>연결된 명령이 해석되거나 클릭 핸들러가 붙어 있으면 True</returns>
    /// <remarks>
    ///   <see cref="AutoDisableDeadItems"/> 가 켜졌을 때 활성 여부 판정에 쓴다.
    ///   베이스에는 클릭 수단이 없으므로 <c>CommandName</c> 해석 결과만 본다 —
    ///   자체 핸들러를 갖는 파생(<c>TToolItem</c>)이 오버라이드해 채운다.
    /// </remarks>
    function  HasExecutableTarget: Boolean; virtual;

    /// <summary>
    ///   <see cref="MenuId"/> 가 있으면 메뉴 정보 관리자(<c>TMenuManager</c>)에 눌림을 알린다.
    ///   파생의 클릭 처리 <b>맨 끝</b>에서 부른다.
    /// </summary>
    /// <remarks>
    ///   주의: 처리기가 메뉴 정의를 다시 읽으면 이 항목이 해제될 수 있다 — 부른 뒤에는 <c>Self</c> 를 만지지 않는다.
    /// </remarks>
    procedure NotifyMenuClick;

    /// <summary>소유 바가 디자이너 안에 있는지(디자인타임 전용 예외 처리용).</summary>
    function  IsDesigning: Boolean;

    /// <summary>
    ///   표시 여부. 자체 <c>Visible</c> 이 False 이거나 연결된 명령이 감춰져 있으면 False.
    /// </summary>
    function  GetDisplayVisible: Boolean;

    /// <summary>
    ///   표시 아이콘 이름을 반환합니다.
    ///   자체 IconName이 설정된 경우 그 값을 우선하며,
    ///   CommandName이 지정된 경우 커맨드 IconName을 반환합니다.
    /// </summary>
    /// <returns>SVG 아이콘 이름 문자열</returns>
    function  GetDisplayIcon: string;

    /// <summary>
    ///   표시용 활성화 여부를 반환합니다.
    ///   Enabled가 False이면 False. CommandName이 지정된 경우 커맨드의 Enabled도 함께 고려합니다.
    /// </summary>
    /// <returns>아이템이 활성화되어 있으면 True</returns>
    function  GetDisplayEnabled: Boolean;

    /// <summary>
    ///   표시용 체크 상태 — 연결된 명령이 있으면 <b>명령이 진실의 출처</b>이고,
    ///   없으면 아이템 자신의 상태를 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 캡션·아이콘·활성·표시와 달리 <b>체크만 명령을 따르지 않고 있었다</b> —
    ///   토글 명령을 만들어 툴바에 걸어도 눌린 모양이 되지 않았다.
    ///   <para>다른 넷과 우선순위가 반대인 점에 주의한다: 캡션은 "자체 값이 있으면 그것"
    ///   이지만, 체크는 상태라서 <b>명령이 있으면 명령이 이긴다</b>. 같은 명령을 여러 바에
    ///   걸었을 때 한 곳만 눌린 채로 남는 것을 막기 위해서다.</para>
    /// </remarks>
    function  GetDisplayChecked: Boolean; virtual;
    /// <summary>
    ///   체크 상태를 바꿉니다 — 연결된 명령이 있으면 <b>명령 쪽</b>을 바꾼다
    ///   (그래야 같은 명령에 묶인 다른 바·메뉴가 함께 따라온다).
    /// </summary>
    /// <param name="AValue">새 체크 상태.</param>
    procedure SetDisplayChecked(AValue: Boolean); virtual;

    /// <summary>
    ///   런타임 상태 플래그 (Hot/Pressed/Checked/Disabled). 비publish 런타임 전용.
    /// </summary>
    property State: TBarItemStates read FState write FState;

    /// <summary>
    ///   마지막으로 렌더링된 아이템 경계 사각형. 비publish 런타임 전용.
    /// </summary>
    property Bounds: TRect read FBounds write FBounds;
  published
    /// <summary>
    ///   수평 정렬. 기본값 taLeftJustify.
    /// </summary>
    property Align: TAlignment read FAlign write SetAlign default taLeftJustify;

    /// <summary>
    ///   아이템에 직접 지정한 캡션. 비어있으면 CommandName의 캡션으로 대체됩니다.
    /// </summary>
    property Caption: string read FCaption write SetCaption;

    /// <summary>
    ///   연결할 커맨드 이름.
    /// </summary>
    /// <remarks>
    ///   해석 순서는 <b>이 아이템이 속한 폼의 스코프 우선 → 전역 폴백</b>입니다
    ///   (<c>FindNamedCommand</c>). 주의: 전역 싱글턴만 보면 같은 이름이라도
    ///   액션(<c>TCommandAction</c>)과 툴바가 <b>서로 다른 명령</b>으로 풀립니다.
    /// </remarks>
    property CommandName: string read FCommandName write SetCommandName;

    /// <summary>
    ///   메뉴 정보 식별자. 비어 있지 않으면 이 항목이 눌릴 때 <c>TMenuManager.Instance.Click(MenuId, 이 항목)</c> 이
    ///   불려 <b>메뉴 정보</b>가 처리기로 넘어간다. 메뉴 JSON 의 <c>id</c> 와 같은 값이다.
    /// </summary>
    property MenuId: string read FMenuId write FMenuId;

    /// <summary>
    ///   아이템 활성화 여부. False이면 CommandName과 무관하게 비활성.
    /// </summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;

    /// <summary>
    ///   화면에 <b>그리지 않는</b> 접근성 이름(UIA Name). <b>평문이어야 한다.</b>
    /// </summary>
    /// <remarks>
    ///   보통은 캡션이 곧 이름이라 비워 두면 된다. 아이콘만 있는 아이템처럼 캡션이
    ///   없을 때 채운다.
    ///   <para>주의: <c>Hint</c> 를 이름으로 쓰지 않는 이유 — 힌트는 <c>THintWindow</c> 가
    ///   HTML 로 렌더하므로 <b>태그가 섞인 표현 문자열</b>이다. 이름은 평문이어야 하고,
    ///   UIA 에서 툴팁의 제자리는 <c>Name</c> 이 아니라 <c>HelpText</c> 다.</para>
    ///   <para>주의: <c>Name</c> 이 아닌 이유 — 이 클래스의 <see cref="Name"/> 은
    ///   <c>Find()</c> 검색용 <b>식별자</b>다.</para>
    ///   비어 있으면 캡션 → <c>Hint</c> → <c>Name</c> 순으로 대신 쓴다(과거 동작 유지).
    /// </remarks>
    property AccessibleName: string read FAccessibleName write FAccessibleName;

    /// <summary>
    ///   툴팁 텍스트. <b>HTML 태그를 쓸 수 있다</b>(<c>THintWindow</c> 가 렌더한다).
    ///   접근성 이름은 <see cref="AccessibleName"/> 을 쓴다.
    /// </summary>
    property Hint: string read FHint write SetHint;

    /// <summary>
    ///   툴팁 단축키 표시용 키 문자열.
    /// </summary>
    property HintKey: string read FHintKey write SetHintKey;

    /// <summary>
    ///   아이템에 직접 지정한 아이콘 이름. 비어있으면 CommandName의 아이콘으로 대체됩니다.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   소유 바의 <see cref="TCustomBar.Images"/> 아이콘 인덱스(-1=미지정).
    ///   지정하면 <see cref="IconName"/> 보다 <b>우선</b>한다 — 공용 규칙
    ///   <c>ItemIcon(Images, ImageIndex, IconName)</c> 과 동일.
    /// </summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;

    /// <summary>
    ///   세로 여백(픽셀, 96DPI 기준). 기본값 0.
    /// </summary>
    property MarginY: Integer read FMarginY write SetMarginY default 0;

    /// <summary>
    ///   아이템 식별 이름. Find() 검색에 사용됩니다.
    /// </summary>
    property Name: string read FName write SetName;

    /// <summary>
    ///   임의 정수 태그.
    /// </summary>
    property Tag: NativeInt read FTag write FTag default 0;

    /// <summary>
    ///   표시 여부. False이면 레이아웃에서 제외됩니다.
    /// </summary>
    property Visible: Boolean read FVisible write SetVisible default True;

    /// <summary>
    ///   자리가 모자라 <b>접힌</b> 아이템인지. 바가 정하며 사용자는 읽기만 합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="Visible"/> 와 나눠 둔 이유 — 접힘은 바가 매 배치마다 다시 정하는
    ///   <b>일시적 상태</b>다. Visible 을 건드려 접으면 사용자가 지정한 값을 덮어써,
    ///   창을 넓혔을 때 원래 숨겨 두었던 아이템까지 되살아난다.
    /// </remarks>
    property Overflowed: Boolean read FOverflowed;

    /// <summary>
    ///   고정 너비(픽셀, 96DPI 기준). 0이면 CalcWidth()로 자동 계산합니다.
    /// </summary>
    property Width: Integer read FWidth write SetWidth default 0;
  end;

  /// <summary>
  ///   TBarItem 컬렉션.
  ///   하위 클래스가 구체 ItemClass를 생성자 인수로 전달합니다.
  /// </summary>
  TBarItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TBarItem;
  public
    /// <summary>컬렉션의 소유자가 컴포넌트이면 반환한다. 그 외에는 <c>nil</c>을 반환한다.</summary>
    function GetBarOwner: TComponent;
  protected
    procedure Notify(Item: TCollectionItem; Action: TCollectionNotification); override;

    /// <summary>
    ///   아이템 속성 변경(Changed) 시 소유 바를 다시 레이아웃·리페인트합니다.
    ///   Caption/Dimmed/Active 등 세터가 호출하는 Changed 가 화면에 즉시 반영되도록 합니다.
    /// </summary>
    procedure Update(Item: TCollectionItem); override;
  public
    /// <summary>
    ///   컬렉션을 생성합니다.
    /// </summary>
    /// <param name="AOwner">소유 컴포넌트(바 컨트롤)</param>
    /// <param name="AItemClass">실제로 생성할 아이템 클래스</param>
    constructor Create(AOwner: TPersistent; AItemClass: TCollectionItemClass);

    /// <summary>
    ///   Name 속성으로 아이템을 찾습니다.
    /// </summary>
    /// <param name="AName">찾을 아이템의 Name 값</param>
    /// <returns>일치하는 TBarItem. 없으면 nil.</returns>
    function Find(const AName: string): TBarItem;

    /// <summary>컬렉션에서 0부터 시작하는 인덱스로 바 아이템을 읽는다.</summary>
    property Items[AIndex: Integer]: TBarItem read GetItem; default;
  end;

  /// <summary>
  ///   바 컨트롤 방향
  /// </summary>
  TBarOrientation = (
    boHorizontal,
    boVertical
  );

  TCustomBar = class;

  /// <summary>
  ///   바 안쪽 여백(Left/Top/Right/Bottom) 그룹 프로퍼티.
  ///   값은 소유 바(TCustomBar)의 GetPad/SetPad 에 index(0~3)로 위임한다.
  /// </summary>
  TBarPadding = class(TProperty)
  private
    FBar: TCustomBar;
    function  GetValue(AIndex: Integer): Integer;
    procedure SetValue(AIndex: Integer; AValue: Integer);
  public
    /// <summary>소유 바를 받아 생성한다.</summary>
    /// <param name="ABar">이 여백 그룹을 소유한 바 컨트롤.</param>
    constructor Create(ABar: TCustomBar); reintroduce;
  published
    /// <summary>바 왼쪽 안쪽 여백(96DPI 논리 px, 기본 4 = 구 EDGE_PAD).</summary>
    property Left: Integer index 0 read GetValue write SetValue default 4;
    /// <summary>
    ///   바 위쪽 안쪽 여백(96DPI 논리 px, 기본 0).
    ///   구버전 레이아웃은 교차축에 MarginY 만 적용했으므로 기본 0 이 하위 호환.
    ///   (가로 바 기준 교차축 — 세로 바에서는 주축 시작 여백이 된다)
    /// </summary>
    property Top: Integer index 1 read GetValue write SetValue default 0;
    /// <summary>바 오른쪽 안쪽 여백(96DPI 논리 px, 기본 4 = 구 EDGE_PAD).</summary>
    property Right: Integer index 2 read GetValue write SetValue default 4;
    /// <summary>
    ///   바 아래쪽 안쪽 여백(96DPI 논리 px, 기본 0).
    ///   구버전 레이아웃은 교차축에 MarginY 만 적용했으므로 기본 0 이 하위 호환.
    ///   (가로 바 기준 교차축 — 세로 바에서는 주축 끝 여백이 된다)
    /// </summary>
    property Bottom: Integer index 3 read GetValue write SetValue default 0;
  end;

  /// <summary>
  ///   툴바·상태바 공통 추상 베이스 컨트롤.
  ///   레이아웃, 히트테스트, 마우스 상태 관리, D2D 페인트를 제공합니다.
  ///   서브클래스는 CreateItems와 각 TBarItem의 CalcWidth/PaintTo를 구현합니다.
  /// </summary>
  /// <summary>가리키는 항목이 바뀔 때 그 항목의 롱힌트를 알립니다.</summary>
  /// <param name="ASender">알린 바.</param>
  /// <param name="AHint">가리키는 항목의 <c>Hint</c>. 가리키는 것이 없으면 빈 문자열.</param>
  /// <remarks>
  ///   주의: 상태 표시줄에 한 줄로 내라고 있는 것이다 — 툴팁(<c>THintWindow</c>)과는 다른
  ///   경로다. 툴팁은 마우스가 <b>머물러야</b> 뜨고 HTML 카드로 그려지지만, 이 알림은
  ///   <b>지나가기만 해도</b> 즉시 오고 문자열 한 줄이다.
  /// </remarks>
  TBarLongHintEvent = procedure(ASender: TObject; const AHint: string) of object;

  /// <summary>메뉴 항목을 가리킬 때 그 롱힌트를 받는 <b>전역</b> 통지.</summary>
  /// <remarks>
  ///   주의: 메뉴는 왜 이벤트가 아니라 전역인가 — 드롭다운 창(<c>TPopupWindow</c>)은
  ///   자유 함수(<c>ShowBarPopup</c>)가 그때그때 만들고 <b>서브메뉴가 또 자신을 만든다</b>.
  ///   콜백을 인자로 꿰면 그 경로 어딘가에서 반드시 빠지고, 빠진 자리는 「어떤 메뉴만
  ///   설명이 안 뜬다」로 나타나 원인을 찾기 어렵다. 어차피 화면에 떠 있는 메뉴 사슬은
  ///   하나뿐이고 받는 상태 표시줄도 하나다.
  ///   주의: 가리키는 것이 없으면 빈 문자열이 온다 — 그때 칸을 비우면 된다.
  /// </remarks>
  TBarLongHintNotify = reference to procedure(const AHint: string);


  /// <summary>툴바와 상태바의 아이템 배치, D2D 그리기, 마우스 좌표에 따른 아이템 판정을 처리하는 공통 추상 컨트롤이다.</summary>
  TCustomBar = class(TBorderedControl)
  public
    /// <summary>False — 값을 넣는 칸이 아니라 Enter 로 칸을 옮길 때 지나친다.</summary>
    function TakesEntry: Boolean; override;
  private
    FItems: TBarItems;
    FItemSpacing: Integer;
    FLayoutDirty: Boolean;
    FOrientation: TBarOrientation;
    FHotItem: TBarItem;
    FPadBottom: Integer;
    FImagesLink: TImageListLink;
    FPadding: TBarPadding;
    FPadLeft: Integer;
    FPadRight: Integer;
    FPadTop: Integer;
    FPressedItem: TBarItem;
    FShowFocusRect: Boolean;
    FStretchToParent: Boolean;

    FOnLongHint: TBarLongHintEvent;

    function  GetPad(AIndex: Integer): Integer;
    procedure SetItemSpacing(AValue: Integer);
    procedure SetShowFocusRect(AValue: Boolean);
    procedure SetOrientation(AValue: TBarOrientation);
    procedure SetStretchToParent(AValue: Boolean);
    procedure SetPad(AIndex: Integer; AValue: Integer);
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    { the list, or what is in it, is another: the items' widths and the children that draw from it }
    procedure ImagesLinkChanged(ASender: TObject);
  protected
    { 주의: 키보드 포커스가 있는 항목. 파생(툴바)이 화살표로 옮기므로 protected 다.
      마우스 호버(FHotItem)와 <b>다른 뜻</b>이다 — 호버는 "가리키는 중", 포커스는
      "Enter 를 누르면 이것이 실행된다". }
    FFocusItem: TBarItem;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>디자인 중 그 점의 항목(단추·패널).</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    { 주의: 가리키는 항목을 바꾸는 <b>유일한 자리</b>. MouseMove·MouseUp·CMMouseLeave 가
      각자 FHotItem 을 건드리지 않고 이것을 부른다 — 같은 로직을 세 번 적으면 반드시 갈린다. }
    procedure SetHotItem(AItem: TBarItem);
    /// <summary>가리키는 항목이 바뀌었음을 알립니다(롱힌트).</summary>
    /// <param name="AItem">지금 가리키는 항목. 없으면 <c>nil</c>.</param>
    procedure DoLongHint(AItem: TBarItem); virtual;
    /// <summary>
    ///   아이템이 컬렉션에서 제거(삭제/추출)될 때 호출됩니다. 기본 구현은
    ///   FHotItem/FPressedItem 참조를 정리합니다. 서브클래스는 override 하여
    ///   제거되는 아이템을 참조하는 자체 상태(예: 편집 오버레이 대상)를 정리하고
    ///   반드시 inherited 를 호출해야 합니다.
    /// </summary>
    /// <param name="AItem">제거되는 아이템</param>
    procedure ItemRemoved(AItem: TBarItem); virtual;

    /// <summary>
    ///   서브클래스가 구체 아이템 클래스를 결정하는 컬렉션 팩토리.
    /// </summary>
    /// <returns>생성된 TBarItems 인스턴스</returns>
    function  CreateItems: TBarItems; virtual; abstract;

    /// <summary>
    ///   D2D 캔버스를 이용하여 아이템 Bounds를 계산합니다.
    ///   가로/세로 방향, 좌/우 정렬, MarginY, AutoWidth를 통합 처리합니다.
    /// </summary>
    /// <param name="AD2D">너비 계산에 사용할 D2D 캔버스</param>
    function  GetImages: TImageList;
    procedure SetImages(AValue: TImageList);
    procedure DoItemLayout(AD2D: TD2DCanvas); virtual;



    /// <summary>
    ///   레이아웃 시작(주축 leading)에 추가할 여백(96DPI 논리 px). 기본 0.
    ///   툴바 등이 override 하여 첫 아이템 앞 여백(Indent)을 준다.
    /// </summary>
    function  GetContentIndent: Integer; virtual;

    /// <summary>
    ///   아이템이 AutoWidth(잔여 공간 채움) 대상인지 반환합니다.
    ///   기본값은 False. 상태바가 override하여 AutoWidth 패널을 처리합니다.
    /// </summary>
    /// <param name="AItem">검사할 아이템</param>
    /// <returns>AutoWidth이면 True</returns>
    function  ItemAutoWidth(const AItem: TBarItem): Boolean; virtual;

    /// <summary>
    ///   아이템이 <b>화면에 자리를 차지하는지</b>. 배치·그리기·히트테스트가 모두 이것으로 거른다.
    /// </summary>
    /// <remarks>
    ///   사용자가 감춘 것(<c>Visible</c>=False)과 자리가 모자라 접힌 것
    ///   (<c>Overflowed</c>)을 한 곳에서 판정한다 — 다섯 군데의 <c>Visible</c> 검사가
    ///   따로 놀면 접힌 아이템이 배치에서는 빠지고 히트테스트에는 남는 식으로 어긋난다.
    /// </remarks>
    function  ItemShown(const AItem: TBarItem): Boolean;

    /// <summary>
    ///   아이템의 접힘 상태를 세웁니다. 바 자신만 부릅니다.
    /// </summary>
    /// <remarks>
    ///   주의: 필드가 <c>TBarItem</c> 의 private 이라 다른 유닛의 파생 바(예: 툴바)가 직접
    ///   건드릴 수 없다. 같은 유닛에 있는 여기서 대신 세워 준다.
    /// </remarks>
    procedure SetItemOverflowed(const AItem: TBarItem; AValue: Boolean);

    /// <summary>
    ///   지정 좌표에 있는 Visible 아이템을 반환합니다.
    /// </summary>
    /// <param name="AX">컨트롤 기준 X 좌표</param>
    /// <param name="AY">컨트롤 기준 Y 좌표</param>
    /// <returns>해당 아이템. 없으면 nil.</returns>
    function  FindItemAt(AX, AY: Integer): TBarItem;

    /// <summary>가리키는 항목이 바뀔 때 그 항목의 <c>Hint</c> 를 알립니다.
    ///   상태 표시줄에 한 줄로 내라고 있는 것입니다.</summary>
    /// <remarks>
    ///   주의: <b>지나가기만 해도</b> 온다 — 툴팁처럼 머물기를 기다리지 않는다.
    ///   가리키는 것이 없어지면 빈 문자열이 오므로 그때 칸을 비우면 된다.
    ///   주의: 아이콘만 있는 버튼은 <c>Hint</c> 를 반드시 채울 것 — 그것이 유일한 설명이다.
    /// </remarks>
    property OnLongHint: TBarLongHintEvent read FOnLongHint write FOnLongHint;

    /// <summary>
    ///   아이템 클릭을 처리합니다. CommandName이 있으면 TCommandManager.Execute를 호출합니다.
    ///   서브클래스는 override 후 inherited를 호출하여 추가 처리를 수행합니다.
    /// </summary>
    /// <param name="AItem">클릭된 아이템</param>
    procedure DispatchClick(const AItem: TBarItem); virtual;

    /// <summary>바가 <b>실제로 칠하는</b> 배경색 — 얹힌 투명 자식이 이것을 제 배경으로 쓴다.</summary>
    /// <returns>시트가 준 색, 없으면 <c>tab.bar</c>.</returns>
    /// <remarks>주의: <see cref="Paint"/> 와 <b>같은 식</b>이라야 한다 — 갈리면 바 위의 체크박스·
    ///   라벨만 색이 다른 네모로 뜬다.</remarks>
    function  PaintedBgColor: TColor; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintBarD2D(ACanvas: TD2DCanvas);
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    procedure Resize; override;

    /// <summary>
    ///   DPI 변경 시 레이아웃을 무효화합니다.
    /// </summary>
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   키보드 포커스가 놓인 항목을 <b>점선으로 표시할지</b>. 기본 <c>False</c>.
    /// </summary>
    /// <remarks>
    ///   주의: <b>기본이 꺼짐이다</b>. 항목은 마우스를 올리면 이미 배경이
    ///   밝아져 어디를 가리키는지 보이는데, 그 위에 점선까지 얹으면 <b>한 번 쓴 뒤로
    ///   계속 남아</b> 지저분해 보인다.
    ///   <para>키보드만으로 쓰는 화면에서는 켜십시오.</para>
    ///   <para>주의: 여기서는 <c>public</c> 이다 — 파생 클래스(<c>TToolBar</c>)가
    ///   <c>published</c> 로 다시 올린다. 조상에서 올리면 이 조상을 쓰는 <b>모든</b> 바에
    ///   한꺼번에 나타나는데, 그것이 맞는지는 각 파생이 정할 일이다.</para>
    /// </remarks>
    property ShowFocusRect: Boolean read FShowFocusRect write SetShowFocusRect default False;

    /// <summary>
    ///   레이아웃을 무효화합니다. 다음 Paint 시 DoItemLayout이 재실행됩니다.
    ///   (구 TToolBar.InvalidateLayout 과 동일하게 public — 소비자 코드가 직접 호출)
    /// </summary>
    procedure InvalidateLayout;
    /// <summary>글꼴·배율이 바뀌면 항목 폭을 다시 잰다.</summary>
    /// <remarks>
    ///   주의: 항목 폭은 글자를 재서 <b>캐시해 둔</b> 값이다. 나중에 글꼴이 커져도 그대로
    ///   두면 캡션이 말줄임(…)으로 잘린다 — 짧은 항목은 여백에 흡수돼 멀쩡해 보이므로
    ///   <b>긴 항목에서만</b> 드러난다.
    /// </remarks>
    procedure MetricsChanged; override;

    /// <summary>
    ///   바 아이템 컬렉션
    /// </summary>
    property Items: TBarItems read FItems;

    /// <summary>
    ///   바 방향 (가로/세로). 변경 시 레이아웃이 재계산됩니다.
    /// </summary>
    property Orientation: TBarOrientation read FOrientation write SetOrientation;

    /// <summary>아이템 사이 기본 간격(96DPI 논리 px, 기본 2). 스페이서와 별개의 균일 간격.</summary>
    property ItemSpacing: Integer read FItemSpacing write SetItemSpacing default 2;

    /// <summary>
    ///   바를 <b>부모 영역 끝까지</b> 늘립니다(가로 바는 폭, 세로 바는 높이). 기본 False.
    /// </summary>
    /// <remarks>
    ///   <para>끝쪽 여백은 <b>시작쪽 여백과 같게</b> 둡니다 — 가로 바를 Left=12 에 놓았으면
    ///   오른쪽에도 12 가 남습니다. 좌우가 어긋나 보이지 않게 하려는 것입니다.</para>
    ///
    ///   <para>주의: <c>Anchors</c> 를 함께 세워 <b>이후의 부모 크기 변화</b>도 따라가게 합니다.
    ///   앵커만으로는 켠 <b>그 순간</b>의 크기가 맞지 않으므로(앵커는 변화분만 반영),
    ///   켤 때 한 번 직접 맞춥니다.</para>
    ///
    ///   <para>바가 담을 수 있는 것보다 아이템이 많으면 넘치는 아이템은 <b>그대로 잘립니다</b> —
    ///   이 옵션은 자리를 넓혀 줄 뿐 접어 넣지는 않습니다.</para>
    /// </remarks>
    property StretchToParent: Boolean read FStretchToParent write SetStretchToParent default False;

    /// <summary>
    ///   아이템 아이콘을 공급할 이미지 리스트. 지정하면 아이템의
    ///   <see cref="TBarItem.ImageIndex"/> 로 아이콘을 찾고, 없거나 -1 이면
    ///   <see cref="TBarItem.IconName"/>(전역 SVG 레지스트리)로 폴백한다.
    ///   주의: <c>TCustomBar</c> 에 두었으므로 <b>툴바·메뉴바·상태바가 함께</b> 얻는다.
    /// </summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>아이템 배치에 적용하는 바의 상하좌우 안쪽 여백(96DPI 논리 픽셀)이다. 여백을 바꾸면 레이아웃을 다시 계산한다.</summary>
    property Padding: TBarPadding read FPadding;
  end;

/// <summary>힌트를 상태 표시줄에 낼 <b>한 줄 평문</b>으로 바꿉니다.</summary>
/// <param name="AHint">항목의 <c>Hint</c>. 어떤 형식이든 받습니다.</param>
/// <returns>태그 없는 한 줄. 낼 것이 없으면 빈 문자열.</returns>
/// <remarks>
///   힌트를 적는 방식이 저장소에 <b>둘</b> 있고 둘 다 「짧은 것 + 긴 것」이다:
///   <list type="bullet">
///     <item>VCL 관례 — <c>'짧은힌트|긴힌트'</c></item>
///     <item>SC 카드 힌트 — <c>'&lt;html&gt;제목&lt;hr&gt;설명'</c>(툴바·팔레트가 쓴다)</item>
///   </list>
///   주의: 둘 다 <b>뒤쪽이 긴 설명</b>이므로 여기서 함께 다룬다 — 그래야 이미 적혀 있는
///   카드 힌트가 <b>내용을 고치지 않고</b> 상태 표시줄에 나온다.
///   주의: 태그를 남기면 상태 표시줄에 <c>&lt;br&gt;</c> 가 글자로 보인다. 줄바꿈 태그는
///   공백으로 바꾸고 나머지는 걷는다 — 상태 표시줄은 한 줄이다.
/// </remarks>
function LongHintText(const AHint: string): string;

/// <summary>
///   <c>ASource</c> 의 <b>published 프로퍼티 전부</b>를 <c>ADest</c> 로 복사합니다.
///   컬렉션(하위 항목)은 그 컬렉션의 <c>Assign</c> 으로 재귀 복사되고, 그 밖의 객체
///   프로퍼티(액션 등)는 <b>참조만</b> 옮깁니다.
/// </summary>
/// <param name="ADest">받는 쪽.</param>
/// <param name="ASource">주는 쪽. 이름·형이 같은 프로퍼티만 골라 옮깁니다.</param>
/// <remarks>
///   주의: 필드를 손으로 나열하지 <b>않는다</b> — 나열은 프로퍼티가 늘 때 조용히 낡고,
///   빠뜨린 하나는 "복사했는데 그 값만 다르다"로 나타나 원인을 찾기 어렵다. published
///   집합은 <c>.dfm</c> 이 저장하는 집합과 같으므로 <b>저장되는 것은 전부 복사된다</b>.
///   주의: <c>public</c> 에만 있는 것(익명 메서드 핸들러 <c>OnExecute</c> 등)은 들어오지
///   않는다 — 필요한 클래스가 자기 <c>Assign</c> 에서 따로 옮긴다.
/// </remarks>
procedure CopyPublished(ADest, ASource: TPersistent);

var
  /// <summary>메뉴 롱힌트 전역 통지. 앱이 한 번 걸어 둔다(<c>nil</c> 이면 아무 일도 없음).</summary>
  /// <remarks>주의: <c>var</c> 는 <b>type 블록 밖</b>에 둔다 — 안에 끼우면 그 자리에서 type
  ///   섹션이 끝나 <c>TCustomBar</c> 의 전방 선언과 본선언이 다른 섹션으로 갈린다
  ///   (E2086/E2004). </remarks>
  BarLongHintNotify: TBarLongHintNotify = nil;

resourcestring
  SBarBaseCommandNotFoundClickIgnoredFormat = '명령 "%s" 를 찾지 못해 항목 "%s" 클릭이 무시되었습니다';

implementation

{$REGION 'uses'}
uses
  Vcl.Style,
  System.Lang;
{$ENDREGION}

{$REGION 'CopyPublished'}
function LongHintText(const AHint: string): string;
begin
  Result := GetLongHint(AHint);

  { 카드 힌트는 <hr> 뒤가 설명이다. 없으면 전체가 설명이다. }
  var LPos := Pos('<hr', LowerCase(Result));
  if LPos > 0 then
  begin
    var LEnd := Pos('>', Result, LPos);
    if LEnd > 0 then
    begin
      Result := Copy(Result, LEnd + 1, MaxInt);
    end;
  end;

  { 줄바꿈 태그는 공백으로 — 상태 표시줄은 한 줄이다. }
  Result := StringReplace(Result, '<br>', ' ', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '<br/>', ' ', [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '<br />', ' ', [rfReplaceAll, rfIgnoreCase]);

  { 나머지 태그를 걷는다. }
  var LOut := '';
  var LDepth := 0;
  for var I := 1 to Length(Result) do
  begin
    if Result[I] = '<' then
    begin
      Inc(LDepth);
      Continue;
    end;

    if Result[I] = '>' then
    begin
      if LDepth > 0 then
      begin
        Dec(LDepth);
      end;

      Continue;
    end;

    if LDepth = 0 then
    begin
      LOut := LOut + Result[I];
    end;
  end;

  Result := Trim(LOut);
end;

procedure CopyPublished(ADest, ASource: TPersistent);
begin
  if not (Assigned(ADest) and Assigned(ASource)) then
  begin
    Exit;
  end;

  var LCount := GetTypeData(ASource.ClassInfo)^.PropCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LList: PPropList;
  GetMem(LList, LCount * SizeOf(Pointer));
  try
    GetPropInfos(ASource.ClassInfo, LList);

    for var I := 0 to LCount - 1 do
    begin
      var LSrcProp := LList^[I];

      // 읽을 수 없으면 옮길 것이 없다(읽기 전용 계산 프로퍼티 등).
      if not Assigned(LSrcProp^.GetProc) then
      begin
        Continue;
      end;

      { 주의: <b>stored 지정자를 그대로 따른다.</b> 게터가 늘 자기 값을 돌려주는 것은
        아니다 — 바 항목의 Caption·Enabled·Checked·Shortcut 은 연결된 액션이나 명령의
        값을 대신 돌려주고, stored 는 바로 그 경우를 걸러내려고 있는 것이다. 이것을
        건너뛰고 게터 값을 옮기면 <b>남의 값이 복사본의 자기 값으로 굳어</b> 이후
        원본이 바뀌어도 따라오지 않는다(액션 캡션을 복사한 메뉴의 캡션이 멈춘다).

        결국 이 루틴의 계약은 "<c>.dfm</c> 이 저장하는 것을 그대로 옮긴다" 이고,
        저장 여부를 정하는 것은 stored 다. 같은 판정을 쓰면 둘이 어긋날 수 없다. }
      if not IsStoredProp(ASource, LSrcProp) then
      begin
        Continue;
      end;

      // 받는 쪽에 같은 이름·형이 없으면 건너뛴다 — 클래스가 달라도 겹치는 것만 옮긴다.
      var LDstProp := GetPropInfo(ADest.ClassInfo, string(LSrcProp^.Name), [LSrcProp^.PropType.Kind]);
      if not (Assigned(LDstProp) and Assigned(LDstProp^.SetProc)) then
      begin
        Continue;
      end;

      case LSrcProp^.PropType.Kind of
        tkClass:
          begin
            var LObj := GetObjectProp(ASource, LSrcProp);

            { 컬렉션(하위 항목)은 <b>참조를 옮기면 안 된다</b> — 두 메뉴가 같은 항목
              목록을 가리키게 되어 한쪽을 지우면 다른 쪽이 무너진다. 그 컬렉션의
              Assign 으로 <b>내용</b>을 복사한다(항목마다 다시 이 루틴을 탄다). }
            if LObj is TCollection then
            begin
              var LDstObj := GetObjectProp(ADest, LDstProp);
              if LDstObj is TCollection then
              begin
                TCollection(LDstObj).Assign(TCollection(LObj));
              end;
            end
            else
            begin
              { 액션·컨트롤 같은 외부 객체는 <b>참조만</b> 옮긴다 — 복제하면 원본과
                따로 놀아 상태가 갈린다. }
              SetObjectProp(ADest, LDstProp, LObj);
            end;
          end;

        tkMethod:
          begin
            SetMethodProp(ADest, LDstProp, GetMethodProp(ASource, LSrcProp));
          end;
      else
        SetPropValue(ADest, LDstProp, GetPropValue(ASource, LSrcProp));
      end;
    end;
  finally
    FreeMem(LList);
  end;
end;
{$ENDREGION}

{$REGION 'TBarItem'}
procedure TBarItem.Assign(ASource: TPersistent);
begin
  if ASource is TBarItem then
  begin
    CopyPublished(Self, ASource);
    Exit;
  end;

  inherited;
end;

constructor TBarItem.Create(ACollection: TCollection);
begin
  inherited;

  FAlign := taLeftJustify;
  FEnabled := True;
  FImageIndex := -1;   { 미지정 — IconName 폴백을 쓴다 }
  FVisible := True;
  FWidth := 0;
  FMarginY := 0;
end;

function TBarItem.GetDisplayCaption: string;
begin
  if FCaption <> '' then
  begin
    Exit(FCaption);
  end;

  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.Caption);
  end;

  Result := '';
end;

function TBarItem.ResolveCommand: TCommand;
begin
  Result := nil;

  if FCommandName = '' then
  begin
    Exit;
  end;

  { 컬렉션의 소유자(= 바 컨트롤)에서 출발해 Owner 사슬을 거슬러 올라간다.
    주의: 소유자를 못 얻으면 전역만 본다 — 디자인타임·폼 스트리밍 중에는 사슬이 아직 없다. }
  var LOwner: TComponent := nil;
  if Collection is TBarItems then
  begin
    LOwner := TBarItems(Collection).GetBarOwner;
  end;

  Result := FindNamedCommand(LOwner, FCommandName);
end;

function TBarItem.GetDisplayVisible: Boolean;
begin
  if not FVisible then
  begin
    Exit(False);
  end;

  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.Visible);
  end;

  Result := True;
end;

function TBarItem.GetDisplayIcon: string;
begin
  if FIconName <> '' then
  begin
    Exit(FIconName);
  end;

  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.IconName);
  end;

  Result := ActionIconName;
end;

function TBarItem.ActionIconName: string;
begin
  Result := '';
end;

function TBarItem.HasExecutableTarget: Boolean;
begin
  { 베이스에는 클릭 핸들러가 없다 — 명령이 해석되는지만 본다.
    (인자 없는 함수는 Assigned 에 직접 넣을 수 없다 — 함수 포인터로 해석된다) }
  var LCmd := ResolveCommand;
  Result := Assigned(LCmd) or (FMenuId <> '');
end;

procedure TBarItem.NotifyMenuClick;
begin
  if FMenuId <> '' then
  begin
    var LId := FMenuId;
    TMenuManager.Instance.Click(LId, Self);
  end;
end;

function TBarItem.GetDisplayEnabled: Boolean;
begin
  if not FEnabled then
  begin
    Exit(False);
  end;

  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.Enabled);
  end;

  { 주의: 명령을 못 찾았다 — 그대로 True 를 돌려주면 오타 난 CommandName 이 오히려
    "활성"으로 그려진다(눌러도 아무 일 없는 버튼). 정책이 켜져 있으면 정직하게 회색으로.
    디자인타임은 제외 — 디자이너에서 전부 회색이면 작업할 수 없다. }
  if AutoDisableDeadItems and not IsDesigning and not HasExecutableTarget then
  begin
    Exit(False);
  end;

  Result := True;
end;

function TBarItem.IsDesigning: Boolean;
begin
  Result := False;

  if not (Collection is TBarItems) then
  begin
    Exit;
  end;

  var LOwner := TBarItems(Collection).GetBarOwner;
  Result := Assigned(LOwner) and (csDesigning in LOwner.ComponentState);
end;

function TBarItem.GetDisplayChecked: Boolean;
begin
  { 베이스 아이템에는 체크 개념이 없다 — 명령이 있으면 그것만 본다.
    자체 상태를 가진 파생(TToolItem)이 오버라이드해 폴백을 채운다. }
  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    Exit(LCmd.Checked);
  end;

  Result := False;
end;

procedure TBarItem.SetDisplayChecked(AValue: Boolean);
begin
  var LCmd := ResolveCommand;
  if Assigned(LCmd) then
  begin
    LCmd.Checked := AValue;
  end;
end;

procedure TBarItem.SetAlign(AValue: TAlignment);
begin
  if FAlign <> AValue then
  begin
    FAlign := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetCommandName(const AValue: string);
begin
  if FCommandName <> AValue then
  begin
    FCommandName := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;

    { 주의: 형제(Caption·Enabled·Visible)는 모두 Changed 를 부르는데 이것만 필드 직접이었다 —
      아이콘을 코드로 바꾸면 <b>값만 바뀌고 화면은 그대로</b>였다. }
    Changed(False);
  end;
end;

procedure TBarItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetHint(const AValue: string);
begin
  if FHint <> AValue then
  begin
    FHint := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetHintKey(const AValue: string);
begin
  if FHintKey <> AValue then
  begin
    FHintKey := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetMarginY(AValue: Integer);
begin
  if FMarginY <> AValue then
  begin
    FMarginY := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetName(const AValue: string);
begin
  if FName <> AValue then
  begin
    FName := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

procedure TBarItem.SetWidth(AValue: Integer);
begin
  if FWidth <> AValue then
  begin
    FWidth := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TBarItems'}

constructor TBarItems.Create(AOwner: TPersistent; AItemClass: TCollectionItemClass);
begin
  inherited Create(AOwner, AItemClass);
end;

function TBarItems.Find(const AName: string): TBarItem;
begin
  Result := nil;

  for var I := 0 to Count - 1 do
  begin
    var LItem := GetItem(I);

    if SameText(LItem.Name, AName) then
    begin
      Exit(LItem);
    end;
  end;
end;

function TBarItems.GetBarOwner: TComponent;
begin
  Result := nil;

  if GetOwner is TComponent then
  begin
    Result := TComponent(GetOwner);
  end;
end;

function TBarItems.GetItem(AIndex: Integer): TBarItem;
begin
  Result := inherited Items[AIndex] as TBarItem;
end;

procedure TBarItems.Notify(Item: TCollectionItem; Action: TCollectionNotification);
begin
  inherited;

  // 아이템 제거/삭제 시 소유 바의 캐시 포인터(FHotItem/FPressedItem)를 무효화한다.
  // (OnClick 핸들러가 자기 아이템을 삭제하는 등으로 이후 stale 포인터 역참조 UAF 방지)
  if Action in [cnExtracting, cnDeleting] then
  begin
    if GetOwner is TCustomBar then
    begin
      TCustomBar(GetOwner).ItemRemoved(TBarItem(Item));
    end;
  end;
end;

procedure TBarItems.Update(Item: TCollectionItem);
begin
  inherited;

  // Caption/Dimmed 등 세터의 Changed 호출을 바 리페인트로 연결. Text 폭 변화 대비
  // 레이아웃도 갱신(고정폭 패널은 사실상 리페인트만 수행).
  if GetOwner is TCustomBar then
  begin
    TCustomBar(GetOwner).InvalidateLayout;
  end;
end;

{$ENDREGION}

{$REGION 'TBarPadding'}

constructor TBarPadding.Create(ABar: TCustomBar);
begin
  inherited Create(ABar);

  FBar := ABar;
end;

function TBarPadding.GetValue(AIndex: Integer): Integer;
begin
  Result := FBar.GetPad(AIndex);
end;

procedure TBarPadding.SetValue(AIndex: Integer; AValue: Integer);
begin
  FBar.SetPad(AIndex, AValue);
end;

{$ENDREGION}

{$REGION 'TCustomBar'}

function TCustomBar.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TCustomBar.Create(AOwner: TComponent);
begin
  inherited;

  FItems := CreateItems;
  FLayoutDirty := True;
  FOrientation := boHorizontal;
  FFocusItem := nil;
  FHotItem := nil;
  FPressedItem := nil;

  // 기본값 = 구버전 하드코딩값과 하위 호환: 주축(가로 바 기준 Left/Right) = 구 EDGE_PAD(4),
  // 아이템 간격 = 구 ITEM_GAP(2). 교차축(Top/Bottom)은 구버전이 MarginY 만 적용했으므로 0.
  FItemSpacing := 2;
  FPadLeft := 4;
  FPadTop := 0;
  FPadRight := 4;
  FPadBottom := 0;

  FImagesLink := TImageListLink.Create(Self);
  FImagesLink.OnChange := ImagesLinkChanged;
  FPadding := TBarPadding.Create(Self);
end;

procedure TCustomBar.ItemRemoved(AItem: TBarItem);
begin
  if FFocusItem = AItem then
  begin
    { 주의: 해제되는 항목을 포커스로 들고 있으면 다음 그리기에서 해제된 메모리를 읽는다. }
    FFocusItem := nil;
  end;

  if FHotItem = AItem then
  begin
    { 주의: SetHotItem 을 쓰지 않는다 — 그것은 이전 항목의 FState 를 만지는데 여기서는
      그 항목이 사라지는 중이다. 필드만 끊고 <b>알림은 따로</b> 낸다(상태 표시줄에
      없어진 항목의 설명이 남아 있지 않도록). }
    FHotItem := nil;
    DoLongHint(nil);
  end;

  if FPressedItem = AItem then
  begin
    FPressedItem := nil;
  end;
end;

destructor TCustomBar.Destroy;
begin
  FreeAndNil(FImagesLink);
  FreeAndNil(FPadding);
  FreeAndNil(FItems);

  inherited;
end;

procedure TCustomBar.SetOrientation(AValue: TBarOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    InvalidateLayout;
  end;
end;

procedure TCustomBar.SetStretchToParent(AValue: Boolean);
begin
  if FStretchToParent = AValue then
  begin
    Exit;
  end;

  FStretchToParent := AValue;

  if not FStretchToParent then
  begin
    Align := alNone;
    AlignWithMargins := False;

    Exit;
  end;

  { 주의: VCL 의 <c>Align</c> + <c>Margins</c> 를 그대로 쓴다. 앵커로 폭을 따라가게 해 봤더니,
    부모가 아주 잠깐 좁아지는 순간(프레임을 붙이고 레이아웃이 잡히기 전 같은)에 폭이 0 까지
    눌리고 VCL 이 그 0 을 새 기준으로 기억해 <b>부모가 넓어져도 되돌아오지 않았다</b> —
    툴바가 화면에서 통째로 사라졌다. Align 은 매 배치마다 부모 크기에서 다시 계산하므로
    그런 어긋남이 없고, 붙는 시점도 VCL 이 알아서 맞춘다. }
  AlignWithMargins := True;

  { 여백은 <b>지금 놓인 자리</b>에서 가져온다 — 디자인 타임에 잡아 둔 간격을 그대로 지킨다. }
  if FOrientation <> boVertical then
  begin
    Margins.Left := Left;
    Margins.Right := Left;
    Margins.Top := Top;
    Margins.Bottom := 0;
    Align := alTop;
  end
  else
  begin
    Margins.Left := Left;
    Margins.Right := 0;
    Margins.Top := Top;
    Margins.Bottom := Top;
    Align := alLeft;
  end;
end;

procedure TCustomBar.SetShowFocusRect(AValue: Boolean);
begin
  if FShowFocusRect <> AValue then
  begin
    FShowFocusRect := AValue;

    Invalidate;
  end;
end;

procedure TCustomBar.SetItemSpacing(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FItemSpacing <> AValue then
  begin
    FItemSpacing := AValue;
    InvalidateLayout;
  end;
end;

function TCustomBar.GetPad(AIndex: Integer): Integer;
begin
  case AIndex of
    0: Result := FPadLeft;
    1: Result := FPadTop;
    2: Result := FPadRight;
  else
    Result := FPadBottom;
  end;
end;

procedure TCustomBar.SetPad(AIndex: Integer; AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  case AIndex of
    0: if FPadLeft <> AValue then
       begin
         FPadLeft := AValue;
         InvalidateLayout;
       end;
    1: if FPadTop <> AValue then
       begin
         FPadTop := AValue;
         InvalidateLayout;
       end;
    2: if FPadRight <> AValue then
       begin
         FPadRight := AValue;
         InvalidateLayout;
       end;
    3: if FPadBottom <> AValue then
       begin
         FPadBottom := AValue;
         InvalidateLayout;
       end;
  end;
end;

procedure TCustomBar.MetricsChanged;
begin
  InvalidateLayout;

  inherited;
end;

procedure TCustomBar.InvalidateLayout;
begin
  FLayoutDirty := True;
  Invalidate;
end;

function TCustomBar.ItemAutoWidth(const AItem: TBarItem): Boolean;
begin
  // 기본값 False — 상태바가 override하여 AutoWidth 패널을 처리함
  Result := False;
end;

function TCustomBar.ItemShown(const AItem: TBarItem): Boolean;
begin
  Result := AItem.GetDisplayVisible and not AItem.FOverflowed;
end;

procedure TCustomBar.SetItemOverflowed(const AItem: TBarItem; AValue: Boolean);
begin
  if Assigned(AItem) then
  begin
    AItem.FOverflowed := AValue;
  end;
end;

function TCustomBar.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := FindItemAt(AX, AY);
end;

function TCustomBar.FindItemAt(AX, AY: Integer): TBarItem;
begin
  Result := nil;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];

    if not ItemShown(LItem) then
    begin
      Continue;
    end;

    if PtInRect(LItem.Bounds, Point(AX, AY)) then
    begin
      Exit(LItem);
    end;
  end;
end;

function TCustomBar.GetContentIndent: Integer;
begin
  Result := 0;
end;

procedure TCustomBar.DoItemLayout(AD2D: TD2DCanvas);
var
  LHorz: Boolean;
  LGap: Integer;
  LPadStart: Integer;
  LPadEnd: Integer;
  LCrossNear: Integer;
  LCrossFar: Integer;
  LMainSize: Integer;
  LCrossSize: Integer;
  LItem: TBarItem;
  LSize: Integer;
  LFixedFwd: Integer;
  LFixedRight: Integer;
  LVisTotal: Integer;
  LSpringCount: Integer;
  LSpringTotal: Integer;
  LSpringSize: Integer;
  LSpringRem: Integer;
  LPos: Integer;
  LEndPos: Integer;

  // 아이템 주축 크기: Width>0 이면 고정(DPI 스케일), 아니면 CalcWidth.
  function ItemMainSize(AItem: TBarItem): Integer;
  begin
    if AItem.FWidth > 0 then
      Result := MulDiv(AItem.FWidth, CurrentPPI, 96)
    else
      Result := AItem.CalcWidth(AD2D);
  end;

  // 주축 위치·크기 + 교차축(패딩+MarginY) 으로 Bounds 를 방향에 맞게 구성.
  procedure PlaceItem(AItem: TBarItem; AMainStart, AMainSize: Integer);
  var
    LMargin: Integer;
    LCrN: Integer;
    LCrF: Integer;
  begin
    LMargin := MulDiv(AItem.FMarginY, CurrentPPI, 96);
    LCrN := LCrossNear + LMargin;
    LCrF := LCrossSize - LCrossFar - LMargin;

    if LHorz then
      AItem.Bounds := Rect(AMainStart, LCrN, AMainStart + AMainSize, LCrF)
    else
      AItem.Bounds := Rect(LCrN, AMainStart, LCrF, AMainStart + AMainSize);
  end;

begin
  FLayoutDirty := False;

  { 주의: <b>재는 폰트를 여기서 세운다 — 부르는 길이 여럿이다.</b> Paint 만 세워 두면
    UpdateLayout(BeginD2DPaint 로 직접 배치) 같은 다른 길이 <b>폰트 없이</b> 재고,
    그렇게 잡힌 폭은 다음 Paint 에서 그대로 쓰인다(FLayoutDirty 가 이미 내려가 있어
    다시 재지 않는다). 그러면 TextWidth 가 0 을 돌려 항목이 패딩 폭으로만 잡히고
    화면에는 빈 칸만 남는다. }
  if Assigned(AD2D) then
  begin
    AD2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  end;

  LHorz := FOrientation <> boVertical;
  LGap := MulDiv(FItemSpacing, CurrentPPI, 96);

  // 패딩을 주축(시작/끝)·교차축(near/far)으로 매핑 — 방향에 따라 회전.
  // 주축 leading 에 추가 여백(Indent) — 첫 아이템 앞을 띄운다. LPadStart 에 포함시켜
  // 스프링 잔여공간·정방향 시작 위치가 일관되게 반영되도록 한다.
  var LIndent := GetContentIndent;
  if LHorz then
  begin
    LMainSize := ClientWidth;
    LCrossSize := ClientHeight;
    LPadStart := MulDiv(FPadLeft + LIndent, CurrentPPI, 96);
    LPadEnd := MulDiv(FPadRight, CurrentPPI, 96);
    LCrossNear := MulDiv(FPadTop, CurrentPPI, 96);
    LCrossFar := MulDiv(FPadBottom, CurrentPPI, 96);
  end
  else
  begin
    LMainSize := ClientHeight;
    LCrossSize := ClientWidth;
    LPadStart := MulDiv(FPadTop + LIndent, CurrentPPI, 96);
    LPadEnd := MulDiv(FPadBottom, CurrentPPI, 96);
    LCrossNear := MulDiv(FPadLeft, CurrentPPI, 96);
    LCrossFar := MulDiv(FPadRight, CurrentPPI, 96);
  end;

  // 1) 측정 — 고정 크기 합(정방향/우측), 스프링(가변 스페이서) 수, 가시 아이템 수.
  LFixedFwd := 0;
  LFixedRight := 0;
  LSpringCount := 0;
  LVisTotal := 0;

  for var I := 0 to FItems.Count - 1 do
  begin
    LItem := FItems[I];
    if not ItemShown(LItem) then
      Continue;

    Inc(LVisTotal);

    if ItemAutoWidth(LItem) then
      Inc(LSpringCount)
    else
    if LItem.Align = taRightJustify then
      Inc(LFixedRight, ItemMainSize(LItem))
    else
      Inc(LFixedFwd, ItemMainSize(LItem));
  end;

  // 스프링에 분배할 잔여 공간 = 전체 - 패딩 - 고정합 - 균일간격. 스프링이 이 공간을 균등 분배.
  LSpringTotal := LMainSize - LPadStart - LPadEnd - LFixedFwd - LFixedRight;
  if LVisTotal > 1 then
    Dec(LSpringTotal, LGap * (LVisTotal - 1));
  if LSpringTotal < 0 then
    LSpringTotal := 0;

  if LSpringCount > 0 then
  begin
    LSpringSize := LSpringTotal div LSpringCount;
    LSpringRem := LSpringTotal mod LSpringCount;   // 나머지 px 는 먼저 배치되는 스프링(우측 그룹 → 정방향 순)부터 1px 씩 분배
  end
  else
  begin
    LSpringSize := 0;
    LSpringRem := 0;
  end;

  // 2) 우측/하단 정렬(taRightJustify) 아이템 — 끝에서 역순 배치.
  //    스프링(AutoWidth)도 Align=taRightJustify 면 구버전과 동일하게 우측 그룹에 배치한다.
  //    우측 그룹의 스프링은 잔여 공간 몫을 받아, 컬렉션 순서상 자기보다 앞의
  //    우측 아이템들을 정방향 그룹 쪽으로 밀어낸다 (그룹 내 분리자 시맨틱).
  LEndPos := LMainSize - LPadEnd;
  for var I := FItems.Count - 1 downto 0 do
  begin
    LItem := FItems[I];
    if (not ItemShown(LItem)) or (LItem.Align <> taRightJustify) then
      Continue;

    if ItemAutoWidth(LItem) then
    begin
      LSize := LSpringSize;

      if LSpringRem > 0 then
      begin
        Inc(LSize);
        Dec(LSpringRem);
      end;
    end
    else
    begin
      LSize := ItemMainSize(LItem);
    end;

    Dec(LEndPos, LSize);
    PlaceItem(LItem, LEndPos, LSize);
    Dec(LEndPos, LGap);
  end;

  // 3) 정방향(기본 정렬 + 스프링) 아이템 — 시작에서 순서대로 배치.
  LPos := LPadStart;
  for var I := 0 to FItems.Count - 1 do
  begin
    LItem := FItems[I];
    if not ItemShown(LItem) then
      Continue;

    if LItem.Align = taRightJustify then
    begin
      Continue;   // 우측 그룹(스프링 포함)은 2)에서 처리
    end;

    if ItemAutoWidth(LItem) then
    begin
      LSize := LSpringSize;
      if LSpringRem > 0 then
      begin
        Inc(LSize);
        Dec(LSpringRem);
      end;
    end
    else
      LSize := ItemMainSize(LItem);

    PlaceItem(LItem, LPos, LSize);
    Inc(LPos, LSize + LGap);
  end;
end;

procedure TCustomBar.DispatchClick(const AItem: TBarItem);
begin
  if AItem.CommandName <> '' then
  begin
    var LCmd := AItem.ResolveCommand;
    if Assigned(LCmd) then
    begin
      { 누른 아이템을 호출자로 밝힌다 — 같은 명령을 여러 바·메뉴에 걸었을 때
        핸들러가 출처를 구분할 수 있다(TCommand.Invoker / OnExecuteSender). }
      LCmd.Execute(nil, AItem);
    end
    else
    begin
      { 주의: 조용히 삼키지 않는다 — 이름 오타·미등록·스코프 밖이면 클릭이 아무 일도 하지
        않는다 — 로그가 없으면 "버튼이 죽었다"로만 보인다. 클릭 시점에만
        남기므로(렌더 경로 아님) 오탐도 로그 폭주도 없다. }
      TLog.Instance.Warn(SRes(@SBarBaseCommandNotFoundClickIgnoredFormat, [AItem.CommandName, AItem.Name]), 'BAR');
    end;

    Exit;
  end;

  // 서브클래스가 OnExecute/토글 등 추가 처리 (override 후 inherited)
end;

function TCustomBar.GetImages: TImageList;
begin
  { the children go after the link when the bar is freed, and may still ask }
  Result := if FImagesLink <> nil then FImagesLink.Images else nil;
end;

procedure TCustomBar.ImagesLinkChanged(ASender: TObject);
begin
  if csDestroying in ComponentState then
    Exit;

  InvalidateLayout;
  for var I := 0 to ControlCount - 1 do
    Controls[I].Perform(CM_SCBAR_IMAGES, 0, 0);
end;

procedure TCustomBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { the list is freed before the bar: without this the link kept pointing at it }
  if (AOperation = opRemove) and (FImagesLink <> nil) and (AComponent = FImagesLink.Images) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
    ImagesLinkChanged(FImagesLink);
  end;
end;

procedure TCustomBar.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
  Invalidate;
end;

function TCustomBar.PaintedBgColor: TColor;
begin
  { 주의: <b><see cref="Paint"/> 가 <u>실제로 칠하는</u> 색을 돌려준다.</b> 조상의 기본은
    <c>Color</c> 인데 바는 그것을 쓰지 않고 <c>tab.bar</c> 를 칠한다 — 그래서 바 위에 얹은
    <b>투명 자식</b>(체크박스·라벨)이 제 배경으로 <c>Color</c> 를 받으면 <b>저만 색이 다른
    네모</b>로 떠오른다.
    주의: 칠하는 식과 <b>같은 식</b>을 쓴다 — 두 곳이 갈리면 시트를 준 앱에서만 다시 어긋난다. }
  if not ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('tab.bar'), Result) then
  begin
    Result := inherited PaintedBgColor;
  end;
end;

procedure TCustomBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // a flat look keeps the items' shades square, except where the sheet gives the items a radius (ToolBar::item)
  var LSquare := BeginStyledCorners(ResolvedPartStyle('item', ssNormal).Radius);
  try
    PaintBarD2D(ACanvas);
  finally
    EndStyledCorners(LSquare);
  end;
end;

procedure TCustomBar.PaintBarD2D(ACanvas: TD2DCanvas);
begin
  { 주의: <b>글자를 재는 폰트와 그리는 폰트가 같아야 한다.</b> 여기서 폰트를 세우지 않으면
    캔버스가 만들어질 때의 기본값(system.font 9pt)으로 재고 그린다 — 컨트롤 Font 가 그보다
    크면 항목 폭이 <b>작게</b> 잡히고, 그 좁은 칸에 큰 글자를 그리다 DrawTextRect 의 말줄임이
    글자를 <b>통째로 지운다</b>. 화면에는 빈 칸만 남아 「그림이 빠졌다」로 보인다. }
  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);

  // 배경 렌더링 (기존 툴바 배경색 'tab.bar' 사용)
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('tab.bar'), LBg);
  D2D.FillRect(ClientRect, LBg);

  // 레이아웃이 무효화된 경우 재계산 (D2D 캔버스로 CalcWidth 호출 가능)
  if FLayoutDirty then
  begin
    DoItemLayout(D2D);
  end;

  // 화면에 자리를 차지하는 아이템만 렌더링(감춘 것·접힌 것 제외)
  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];

    if not ItemShown(LItem) then
    begin
      Continue;
    end;

    LItem.PaintTo(D2D);

    { 주의: 키보드 포커스 표시 — 마우스 호버(bisHot)와 <b>구분되어야 한다</b>. 호버는
      "가리키는 중", 포커스는 "Enter 를 누르면 이것이 실행된다" 로 뜻이 다르다.
      주의: <b>기본은 <u>안 그린다</u></b>(<c>ShowFocusRect</c> 기본 False) —
        호버 배경만으로 충분한데 점선이 겹치면 지저분하고, 한 번 쓴 뒤로 계속 남는다. }
    if (LItem = FFocusItem) and Focused and FShowFocusRect then
    begin
      D2D.DrawFocusRect(LItem.Bounds, Theme('accent'));
    end;
  end;

  { 전체 테두리 + 개별 가장자리 — 바 계열은 보통 "아래쪽만" 같은 한 변 선을 쓴다.
    Border.Visible 기본 False 라 아무 것도 설정하지 않으면 렌더 결과가 종전과 같다. }
  DrawBorder;   // 기본 인자 ssNormal — Vcl.Style 을 uses 에 끌어들이지 않으려고 생략한다
  DrawBorderEdges;
end;

procedure TCustomBar.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  SetHotItem(FindItemAt(AX, AY));
end;

procedure TCustomBar.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton = mbLeft then
  begin
    var LItem := FindItemAt(AX, AY);

    // 앞서 눌린 단추가 남아 있으면(떼기가 오지 않았다) 놓는다 — 아니면 그 단추가 눌린 모양으로 영영 남는다.
    if Assigned(FPressedItem) and (FPressedItem <> LItem) then
    begin
      Exclude(FPressedItem.FState, bisPressed);
      FPressedItem := nil;
    end;

    if Assigned(LItem) and LItem.GetDisplayEnabled then
    begin
      FPressedItem := LItem;
      Include(FPressedItem.FState, bisPressed);
      { 눌린 항목이 곧 가리키는 항목이다 — bisHot 만 켜 두면 마우스가 지나간 적 없는 항목(터치, 보낸 클릭)에서 끄는 곳이 없다 }
      SetHotItem(LItem);
      Invalidate;
    end;
  end;
end;

procedure TCustomBar.CancelPointerTracking;
begin
  inherited;

  { 주의: 끌거나 누른 채 캡처를 잃으면(Alt+Tab, 처리기가 띄운 대화상자) 버튼 떼기가 오지 않는다. 그대로 두면 버튼 없이 마우스만 움직여도 단추가 눌린 모양으로 남는다 — 상태를 내린다. }
  if Assigned(FPressedItem) then
  begin
    Exclude(FPressedItem.FState, bisPressed);
    FPressedItem := nil;
    Invalidate;
  end;
end;

procedure TCustomBar.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton = mbLeft then
  begin
    var LItem := FindItemAt(AX, AY);

    if Assigned(FPressedItem) then
    begin
      Exclude(FPressedItem.FState, bisPressed);
    end;

    // 마우스업 위치가 누른 아이템과 같으면 클릭으로 처리
    if Assigned(LItem) and (LItem = FPressedItem) and LItem.GetDisplayEnabled then
    begin
      DispatchClick(LItem);
    end;

    FPressedItem := nil;

    { 주의: 클릭을 처리한 <b>뒤</b>라 AX·AY 는 이미 낡았다 — DispatchClick 이 모달 대화상자나
      드롭다운을 띄우면 그 사이에 포인터가 툴바를 떠나고, 옛 좌표로 hot 을 다시 잡으면
      그때 온 CM_MOUSELEAVE 를 되돌려 음영이 계속 남는다. 모달 중에
      CM_MOUSELEAVE 가 오지 않은 경우에도 같은 항목이라 SetHotItem 이 조기 Exit 해
      역시 남는다 — 두 경우 모두 <b>지금 커서 자리</b>를 물어보면 함께 맞는다.
      커서가 아직 그 항목 위면 결과가 같으므로 보통 클릭의 동작은 달라지지 않는다. }
    var LCursor := ScreenToClient(Mouse.CursorPos);
    SetHotItem(FindItemAt(LCursor.X, LCursor.Y));
    Invalidate;
  end;
end;

procedure TCustomBar.SetHotItem(AItem: TBarItem);
begin
  if FHotItem = AItem then
  begin
    Exit;
  end;

  if Assigned(FHotItem) then
  begin
    Exclude(FHotItem.FState, bisHot);
  end;

  FHotItem := AItem;

  { 비활성 항목은 가리켜도 강조하지 않는다 — 다만 <b>가리킨다는 사실</b>은 알린다.
    「왜 눌리지 않는지」를 상태 표시줄이 설명할 수 있어야 하기 때문이다. }
  if Assigned(FHotItem) and FHotItem.GetDisplayEnabled then
  begin
    Include(FHotItem.FState, bisHot);

    if FHotItem = FPressedItem then
    begin
      Include(FHotItem.FState, bisPressed);
    end;
  end;

  DoLongHint(FHotItem);
  Invalidate;
end;

procedure TCustomBar.DoLongHint(AItem: TBarItem);
begin
  if not Assigned(FOnLongHint) then
  begin
    Exit;
  end;

  { 주의: VCL 관례 — <c>Hint</c> 는 '짧은힌트|긴힌트' 한 문자열에 둘을 담는다.
    툴팁은 <c>GetShortHint</c>(앞), 상태 표시줄은 <c>GetLongHint</c>(뒤)를 쓴다.
    구분자가 없으면 둘 다 문자열 전체를 돌려주므로 기존 힌트는 그대로 동작한다. }
  if Assigned(AItem) then
    FOnLongHint(Self, LongHintText(AItem.Hint))
  else
    FOnLongHint(Self, '');
end;

procedure TCustomBar.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  // 모든 아이템 상태 초기화
  SetHotItem(nil);

  if Assigned(FPressedItem) then
  begin
    Exclude(FPressedItem.FState, bisPressed);
    FPressedItem := nil;
  end;

  Invalidate;
end;

procedure TCustomBar.Resize;
begin
  inherited;
  InvalidateLayout;
end;

procedure TCustomBar.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  InvalidateLayout;

  inherited;
end;

{$ENDREGION}

var
  BarBaseResStrings: array[0..0] of TResStringItem;

initialization
  BarBaseResStrings[0].Res := @SBarBaseCommandNotFoundClickIgnoredFormat; BarBaseResStrings[0].Name := 'SBarBaseCommandNotFoundClickIgnoredFormat';
  RegisterLangStrings('Vcl.BarBase', BarBaseResStrings);

finalization
  UnregisterLangStrings(BarBaseResStrings);

end.
