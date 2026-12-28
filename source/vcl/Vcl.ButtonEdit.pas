/// <summary>
///   버튼이 포함된 에디트 컨트롤 모음.
///   TButtonEdit: 여러 개의 SVG 아이콘 버튼을 에디트 내부에 직접 렌더링.
///   TDropdownEdit: 드롭다운 버튼 + 팝업 컨트롤.
///   TFileEdit: 파일 선택 다이얼로그 연동.
///   TDirectoryEdit: 폴더 선택 다이얼로그 연동.
///   TPasswordEdit: 눈 모양 버튼으로 마스킹 토글.
/// </summary>
unit Vcl.ButtonEdit;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  Vcl.ActnList,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  System.UITypes,
  System.IOUtils,   { TPath/TDirectory — 파일 다이얼로그 시작 폴더 분리 }
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ShlObj,
  Winapi.ActiveX,
  Vcl.WinControls,
  Vcl.Dialogs,
  Vcl.StdCtrls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Direct2D,
  Vcl.Style,
  System.Lang,
  Vcl.PopupControl,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

const
  // UIA ExpandCollapse 패턴의 비동기 오픈/클로즈 트리거 메시지(Vcl.ComboBox 의 CM_SCUIA_EXPAND 와 동일 목적,
  // 다른 클래스 소속이라 번호를 달리 둔다).
  // UIAExpandSelf 가 블로킹 드롭다운(ShowDropdown → ShowAt 의 자체 메시지 루프)을 직접 호출하면
  // RunMain(TThread.Synchronize) 안에서 UIA 스레드가 팝업이 닫힐 때까지 hang 된다. PostMessage 로
  // 메인 스레드에 위임하고 즉시 반환한다. WParam <> 0 = Expand, 0 = Collapse.
  // (PostMessage 는 컨트롤이 파괴되면 핸들과 함께 사라지므로 TThread.Queue 와 달리 UAF 가 없다.)
  CM_SCUIA_EXPAND = WM_APP + 221;

type
  TButtonEdit = class;
  /// <summary>내장 버튼을 에디트의 어느 쪽에 붙일지.</summary>
  TButtonPosition = (
    /// <summary>오른쪽 끝(기본).</summary>
    bpRight,
    /// <summary>왼쪽 끝.</summary>
    bpLeft
  );

  PAliveNode = ^TAliveNode;
  /// <summary>
  ///   ShowDropdown/파생 클래스의 블로킹 모달 프레임 생존 감시 노드.
  ///   재진입(AutoFilter type-ahead)으로 여러 모달 프레임이 스택에 중첩될 수 있으므로,
  ///   각 프레임이 자신의 노드를 만들어 Prev 로 이전 프레임 노드에 연결한다.
  ///   본체 파괴 시 소멸자가 체인 전체를 순회하며 모든 노드의 Alive 를 False 로 만들어,
  ///   각 프레임의 finally 가 이미 해제된 Self 필드에 접근하지 않도록 한다.
  /// </summary>
  TAliveNode = record
    Alive: Boolean;
    Prev: PAliveNode;
  end;

  /// <summary>
  ///   TButtonEdit의 개별 버튼. SVG 아이콘으로 표시됩니다.
  /// </summary>
  TButtonEditItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    FAccessibleName: string;
    FAutomationId: string;
    FBuiltIn: Boolean;
    FEnabled: Boolean;
    FHint: string;
    FIconName: string;
    FPosition: TButtonPosition;
    FShortCut: TShortCut;
    FVisible: Boolean;
    FWidth: Integer;

    FOnClick: TNotifyEvent;

    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetPosition(AValue: TButtonPosition);
    procedure SetVisible(AValue: Boolean);
    procedure SetWidth(AValue: Integer);
    function  GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  protected
    /// <summary>컬렉션 편집기에 보일 이름 — 아이콘 이름, 없으면 기본 이름.</summary>
    function  GetDisplayName: string; override;
  public
    destructor Destroy; override;
    /// <summary>클릭을 보낸다 — 처리기가 따로 있으면 그것, 아니면 연결된 액션을 실행한다.</summary>
    procedure InvokeClick;
    constructor Create(ACollection: TCollection); override;

    /// <summary>다른 버튼 항목의 값을 모두 복사한다(<c>BuiltIn</c> 은 복사하지 않는다).</summary>
    /// <param name="ASource">복사할 항목.</param>
    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   소유자 TButtonEdit를 반환합니다.
    /// </summary>
    function GetButtonEdit: TButtonEdit;

    /// <summary>
    ///   생성자가 만든 버튼(드롭다운·찾아보기·눈 …)이면 True — <c>.dfm</c> 에 쓰지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: 내장 버튼은 생성자가 다시 만들므로 저장하지 않는다. 그래서 디자이너에서 내장 버튼의 값을 바꾸거나
    ///   지워도 폼을 다시 열면 생성자의 모습으로 돌아온다 — 저장되는 것은 디자이너·코드가 더한 버튼뿐이다.
    /// </remarks>
    property BuiltIn: Boolean read FBuiltIn;
  published
    /// <summary>연결할 액션. 캡션·활성·표시·힌트·아이콘·체크가 액션을 따라가고, 누르면 실행된다.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>
    ///   UI 자동화(UIA)에서 이 버튼을 지목할 안정적 식별자. 버튼은 자체 컨트롤이 아니라
    ///   에디트 내부의 논리 요소라 컴포넌트 <c>Name</c> 이 없으므로, 비워 두면
    ///   <see cref="IconName"/>(예: <c>'chevron-down'</c>)이 대신 쓰인다. 아이콘을 바꿔도
    ///   자동화가 깨지지 않게 하려면 명시 지정한다.
    /// </summary>
    property AutomationId: string read FAutomationId write FAutomationId;
    /// <summary>
    ///   화면에 그리지 않는 <b>접근성 이름</b>(UIA Name). <b>평문이어야 한다.</b>
    /// </summary>
    /// <remarks>
    ///   UIA 는 이름을 둘로 나눈다 — 사람이 읽는 이름과, 자동화가 지목하는
    ///   <see cref="AutomationId"/>. 이 클래스는 후자를 이미 갖고 있었고 여기서 전자를 채운다.
    ///   비어 있으면 <c>Hint</c>(태그 제거) → <c>IconName</c> 순으로 대신 쓴다.
    /// </remarks>
    property AccessibleName: string read FAccessibleName write FAccessibleName;
    /// <summary>False 면 회색으로 그려지고 눌리지 않습니다.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   툴팁. <b>HTML 태그를 쓸 수 있다</b>(<c>THintWindow</c> 가 렌더한다).
    ///   접근성 이름과는 다른 값이다 — <see cref="Name"/> 참조.
    /// </summary>
    property Hint: string read FHint write FHint;
    /// <summary>버튼 아이콘의 SVG 레지스트리 이름(예: <c>'chevron-down'</c>).</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>에디트의 어느 쪽에 붙일지(기본 오른쪽).</summary>
    property Position: TButtonPosition read FPosition write SetPosition default bpRight;
    /// <summary>False 면 버튼이 그려지지 않고 그만큼 텍스트 영역이 넓어집니다.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
    /// <summary>
    ///   이 칸에 포커스가 있을 때 버튼을 누르는 키. 0(기본)이면 없다 — 첫 버튼은 정하지 않아도 F4 와 Alt+↓ 로 눌린다.
    /// </summary>
    property ShortCut: TShortCut read FShortCut write FShortCut default 0;
    /// <summary>버튼 너비(96DPI 논리 px). 0(기본)이면 컨트롤 높이에 비례한 정사각으로
    ///   자동 산정되어 높이와 균형을 맞춥니다. 0 보다 크면 그 값을 현재 DPI 로 스케일해
    ///   고정 너비로 사용합니다.</summary>
    property Width: Integer read FWidth write SetWidth default 0;

    /// <summary>이 버튼을 눌렀을 때 발생합니다.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>
  ///   TButtonEditItem 컬렉션.
  /// </summary>
  TButtonEditItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TButtonEditItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>
    ///   버튼을 추가합니다.
    /// </summary>
    /// <param name="AIconName">
    ///   SvgIcons 등록 아이콘 이름
    /// </param>
    /// <param name="APosition">
    ///   좌/우 배치 (기본 bpRight)
    /// </param>
    /// <returns>추가된 버튼.</returns>
    function Add(const AIconName: string; APosition: TButtonPosition = bpRight): TButtonEditItem;

    /// <summary>인덱스로 버튼에 접근합니다.</summary>
    property Items[AIndex: Integer]: TButtonEditItem read GetItem; default;
  end;

  /// <summary>
  ///   SVG 아이콘 버튼이 포함된 에디트 컨트롤.
  ///   TCustomEdit 를 상속하며 버튼은 GetEditContentRect override 로 영역을 축소하고
  ///   PaintOverlay 에서 직접 렌더링합니다(베이스 D2D 세션 단일 사용).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TButtonEdit = class(TCustomEdit)
  private
    FButtons: TButtonEditItems;
    FHotIndex: Integer;
    FPressedIndex: Integer;

    /// <summary><c>.dfm</c> 에서 읽은 사용자 버튼 — <c>ReadState</c> 끝에서 붙인다.</summary>
    FPendingUser: TButtonEditItems;

    function  HitButton(AX, AY: Integer): Integer;
    function  HasUserButtons: Boolean;
    procedure ReadUserButtons(AReader: TReader);
    procedure SetButtons(AValue: TButtonEditItems);
    /// <summary>사용자 버튼의 값을 한 줄로 — 상속 폼에서 조상과 같은지 견줄 때 쓴다.</summary>
    function  UserButtonsSignature: string;
    procedure WMSize(var AMsg: TWMSize); message WM_SIZE;
    procedure WriteUserButtons(AWriter: TWriter);
  protected
    procedure ButtonsChanged; virtual;
    /// <summary>
    ///   디자이너·코드가 더한 버튼을 <c>UserButtons</c> 로 쓰고 읽는다 — 생성자가 만든 버튼은 쓰지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>Buttons</c> 를 통째로 쓰지 않는 까닭 — 내장 버튼의 클릭 처리기는 이 컨트롤의 메서드라 <c>.dfm</c> 에
    ///   실을 수 없다. 통째로 쓰고 읽으면 VCL 이 컬렉션을 비우고 다시 만들어 드롭다운·찾아보기 단추가 처리기를 잃는다.
    ///   그래서 내장 버튼은 생성자에 맡기고, 사용자 버튼만 따로 실어 읽은 뒤 내장 버튼 뒤에 붙인다.
    /// </remarks>
    procedure DefineProperties(AFiler: TFiler); override;
    /// <summary>
    ///   <c>.dfm</c> 을 읽는다. 읽기가 생성자가 만든 버튼을 갈아 끼웠으면 그 버튼들을 되살리고, <c>UserButtons</c> 로
    ///   읽은 버튼을 그 뒤에 붙인다.
    /// </summary>
    /// <remarks>
    ///   주의: 옛 <c>.dfm</c> 에는 <c>Buttons</c> 가 빈 <c>item end</c> 로 남아 있다. 그것을 읽으면 VCL 이 컬렉션을
    ///   비우고 빈 항목을 새로 만들어 <b>드롭다운·찾아보기 단추가 아이콘도 클릭 처리기도 없이</b> 남는다 —
    ///   그래서 생성자가 만든 버튼을 되살린다.
    ///   <para>주의: 사용자 버튼은 읽는 즉시 붙이지 않고 여기 끝에서 붙인다 — 붙인 뒤에 위 되살리기가 돌면 지워진다.
    ///   상속 폼에서는 자손의 목록이 조상의 것을 갈아 끼운다(조상 것에 덧붙이지 않는다).</para>
    /// </remarks>
    procedure ReadState(AReader: TReader); override;
    /// <summary>
    ///   지정 버튼의 클라이언트 좌표 사각형을 반환합니다. 숨김 버튼이거나 인덱스가 범위를
    ///   벗어나면 빈 사각형(<c>TRect.Empty</c>)을 반환합니다.
    /// </summary>
    /// <remarks>
    ///   히트테스트·렌더·UIA 노출이 <b>모두 이 함수 하나</b>를 쓴다. 좌/우 배치 버튼의 누적
    ///   오프셋 계산은 미묘해서(숨김 버튼 건너뛰기 + 방향별 누적) 복사본이 늘어나면 곧바로
    ///   어긋난다 — 실제로 히트 영역과 그려진 위치가 따로 노는 버그가 된다.
    /// </remarks>
    /// <param name="AIndex">버튼 인덱스.</param>
    /// <returns>버튼 사각형(클라이언트 좌표). 숨김/범위밖이면 빈 사각형.</returns>
    function  ButtonRect(AIndex: Integer): TRect;
    /// <summary>
    ///   지정 버튼을 클릭 디스패치합니다(마우스 클릭과 UIA Invoke 의 공통 경로).
    ///   숨김·비활성 버튼은 무시합니다.
    /// </summary>
    /// <param name="AIndex">버튼 인덱스.</param>
    procedure ClickButton(AIndex: Integer);
    /// <summary>버튼의 실제 렌더/레이아웃 너비(device px)를 반환합니다. 항목 Width 가
    ///   0 이면 컨트롤 높이에 비례한 정사각, 0 보다 크면 그 값을 현재 DPI 로 스케일합니다.</summary>
    function  EffectiveButtonWidth(AItem: TButtonEditItem): Integer;
    /// <summary>버튼 배경을 칠한다.</summary>
    /// <param name="AAlpha">불투명도(0~1). hover 전환 진행률을 넘기면 배경이 서서히 차오르고 빠진다.</param>
    procedure FillButtonBg(const ARect: TRect; AIsRight: Boolean; AColor: TColor; AD2D: TD2DCanvas; AAlpha: Single = 1.0);
    function  GetEditContentRect: TRect; override;
    function  GetLeftButtonsWidth: Integer;
    function  GetRightButtonsWidth: Integer;
    /// <summary>우측 버튼 영역 예약 너비(device px). 베이스 GetEditContentRect 가 이 값을
    ///   텍스트 영역에서 제외하고, Clear(X) 버튼을 그 왼쪽에 배치합니다.
    ///   우측 버튼이 있으면 버튼 너비 합계 + 96DPI 논리 4px 텍스트-버튼 간격을 반환합니다.</summary>
    function  RightReservedWidth: Integer; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>
    ///   F4 와 Alt+↓ 가 누르는 버튼. 기본은 보이고 눌리는 버튼 가운데 칸 바로 오른쪽 것, 없으면 왼쪽 것.
    /// </summary>
    /// <returns>버튼 인덱스. 없으면 -1.</returns>
    function  KeyButton: Integer; virtual;
    function  SelectionRightEdge: Integer; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>
    ///   베이스 Paint 의 EndDraw 직전에 호출됩니다.
    ///   단일 D2D 세션 안에서 모든 버튼을 렌더링합니다.
    /// </summary>
    procedure PaintOverlay(AD2D: TD2DCanvas); override;
    /// <summary>
    ///   개별 버튼을 렌더링합니다. AD2D는 컨트롤의 D2D 캔버스입니다.
    /// </summary>
    procedure PaintButton(AIndex: Integer; const ARect: TRect; AD2D: TD2DCanvas); virtual;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>툴팁 — 마우스 아래 버튼의 <see cref="TButtonEditItem.Hint"/> 를 그 버튼 사각형에 건다. 없으면 에디트 자신의 것.</summary>
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    procedure ThemeChanged; override;
  public
    /// <summary><see cref="Vcl.Base.Controls.TControl.KeyHints"/> 참조.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    constructor Create(AOwner: TComponent); override;
    /// <summary>생성자 사슬이 만든 버튼을 내장 버튼(<see cref="TButtonEditItem.BuiltIn"/>)으로 표시한다.</summary>
    procedure AfterConstruction; override;
    destructor Destroy; override;

    /// <summary>
    ///   IAccessibleControl — 내장 버튼들을 UIA 논리 요소(urButton + Invoke)로 노출합니다.
    ///   버튼은 자체 HWND 가 없어 UIA 가 스스로 발견하지 못하므로, 이 컨트롤의 프래그먼트로
    ///   내보내야 드롭다운·찾아보기·클리어 버튼을 자동화로 클릭할 수 있습니다.
    /// </summary>
    function  UIAElements: TUIAElements; override;
    /// <summary>IAccessibleControl — 지정 버튼을 클릭합니다(마우스와 동일한 <see cref="ClickButton"/> 경로).</summary>
    procedure UIAElementInvoke(const AId: Integer); override;

  published
    /// <summary>
    ///   에디트에 붙은 버튼 목록. 생성자가 내장 버튼을 만들고, 디자이너의 컬렉션 편집기나 코드(<c>Buttons.Add</c>)로
    ///   더할 수 있다.
    /// </summary>
    /// <remarks>
    ///   주의: 이 이름으로는 <c>.dfm</c> 에 쓰지 않는다(<c>stored False</c>) — 더한 버튼만 <c>UserButtons</c> 로
    ///   따로 쓴다(<see cref="DefineProperties"/>). published 인 것은 컬렉션 편집기에 보이게 하고, 옛 <c>.dfm</c> 의
    ///   빈 <c>Buttons = &lt;item end&gt;</c> 를 읽기 위해서다(<see cref="ReadState"/>).
    /// </remarks>
    property Buttons: TButtonEditItems read FButtons write SetButtons stored False;
  end;

  /// <summary>드롭다운을 <b>여는 쪽</b>이 내용에게 건네는 통로.</summary>
  /// <remarks>
  ///   주의: 내용이 스스로 닫고 값을 돌려줄 수 없으면, 드롭다운에 무엇을 넣든 호스트마다
  ///   이벤트를 손으로 이어야 한다(콤보가 리스트박스에 그렇게 하고 있다).
  ///   구현자는 <c>TComponent</c> 계열이라 참조 카운팅이 없다 — 이 참조를 들고 있어도
  ///   수명에 관여하지 않으므로, 닫을 때 <c>nil</c> 로 놓아 주기만 하면 된다.
  /// </remarks>
  IDropdownHost = interface
    ['{3E1B0A54-6C7D-4B2E-9A38-5C1F7D2A9E41}']
    /// <summary>드롭다운을 닫는다(값은 바꾸지 않는다).</summary>
    procedure CloseDropdown;
    /// <summary>값을 확정하고 드롭다운을 닫는다.</summary>
    procedure AcceptDropdownValue(const AValue: string);
  end;

  /// <summary>드롭다운 <b>안에 놓이는 내용</b>이 호스트와 주고받는 계약.</summary>
  /// <remarks>
  ///   드롭다운 내용은 아무 <c>TWinControl</c> 이나 될 수 있고, 이 계약을 구현하지 않아도
  ///   그대로 동작한다 — 구현하면 <b>열 때 현재 값을 받고, 스스로 닫고, 높이를 스스로
  ///   정할 수 있게</b> 될 뿐이다. 옵트인이다.
  /// </remarks>
  IDropdownContent = interface
    ['{9D4C2F71-08A6-4E53-B7C0-2A6E5B348D19}']
    /// <summary>호스트를 건네받는다. 닫힐 때 <c>nil</c> 로 다시 불린다.</summary>
    procedure SetDropdownHost(const AHost: IDropdownHost);
    /// <summary>열리기 직전, 에디트의 현재 값을 받는다.</summary>
    procedure PrepareDropdown(const AValue: string);
    /// <summary>내용이 바라는 높이(device px). 0 이면 호스트가 정한다.</summary>
    function  DropdownPreferredHeight: Integer;
  end;

  /// <summary>
  ///   드롭다운 버튼이 포함된 에디트.
  /// </summary>
  TDropdownEdit = class(TButtonEdit, IDropdownHost)
  private
    { the message window an opening was posted to (DroppedDown := True) and has not come through yet; 0: none }
    FOpeningWindow: HWND;
    FAliveChain: PAliveNode;   // ShowDropdown/파생 생존 감시 프레임 체인(head=최심 프레임). nil=감시 프레임 없음
    FDropdownControl: TWinControl;
    FDropdownHeight: Integer;
    FDropdownWidth: Integer;
    FOnDropdown: TNotifyEvent;
    FOnCloseUp: TNotifyEvent;
    procedure SetDroppedDown(AValue: Boolean);

    procedure CMSCUIAExpand(var AMessage: TMessage); message CM_SCUIA_EXPAND;
    procedure DoDropdownClick(Sender: TObject);
    procedure SetDropdownControl(AValue: TWinControl);
  protected
    /// <summary>
    ///   재진입 안전한 생존 감시 프레임을 시작합니다. 블로킹 모달(예: ShowDropdown 의
    ///   ShowAt) 전후로 ANode 를 생존 체인에 연결하여, 모달 실행 도중 Self 가 파괴되면
    ///   소멸자가 ANode.Alive 를 False 로 만듭니다.
    ///   반드시 finally 에서 EndAliveGuard(ANode) 로 짝을 맞춰 해제해야 합니다.
    /// </summary>
    /// <param name="ANode">호출자 스택에 선언한 생존 노드(프레임 수명 동안 유효해야 함)</param>
    procedure BeginAliveGuard(var ANode: TAliveNode);
    /// <summary>
    ///   생존 감시 프레임을 종료합니다. Self 가 아직 살아 있으면(정상 복귀) 체인에서
    ///   노드를 제거하고 True 를 반환합니다. 프레임 실행 도중 Self 가 파괴됐으면 False —
    ///   이 경우 호출자는 finally 에서 Self 필드를 만지면 안 됩니다.
    /// </summary>
    /// <param name="ANode">BeginAliveGuard 로 시작한 동일 노드</param>
    /// <returns>정상 복귀(Self 생존) 시 True, 파괴 시 False</returns>
    function  EndAliveGuard(var ANode: TAliveNode): Boolean;
    /// <summary>
    ///   드롭다운 팝업이 현재 열려 포커스가 그쪽으로 이전돼 있는지 여부.
    ///   FDropdownControl 이 팝업(TPopupControl)에 호스팅 중이면 True — CloseDropdown 이
    ///   쓰던 것과 동일한 판별 기준을 재사용한다(중복 로직 방지).
    /// </summary>
    { OnDropDown 을 낸다. 목록을 먼저 채우는 파생(콤보)은 채우기 전에 내야 해서 때를 스스로 정한다 }
    procedure DoDropDown; virtual;
    function  IsDropdownOpen: Boolean;
    /// <summary><c>DroppedDown := True</c> 로 열기로 했고 아직 열리지 않았다.</summary>
    function  IsDropdownOpening: Boolean;
    /// <summary>열린 드롭다운을 닫고 곧바로 숨긴다. 포커스는 건드리지 않는다.</summary>
    procedure HideDropdown;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure PaintButton(AIndex: Integer; const ARect: TRect;
      AD2D: TD2DCanvas); override;
  public
    /// <summary><see cref="Vcl.Base.Controls.TControl.KeyHints"/> 참조.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>열린 드롭다운은 Tab 이나 Alt+글자로 떠날 때 닫힌다.</summary>
    function LeaveByKey: Boolean; override;
    /// <summary>위·아래 화살표는 고를 것이 있는 칸의 것이다 — 칸을 옮기지 않는다.</summary>
    function ArrowsLeave: Boolean; override;
    /// <summary>
    ///   열린 동안의 키를 펼친 컨트롤이 받는가(폴더 나무, 계산기). 기본은 False — 콤보처럼 칸에 남는다.
    /// </summary>
    function KeysGoToDropdown: Boolean; virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;

    /// <summary>열려 있는 드롭다운을 닫습니다. 닫혀 있으면 아무 일도 하지 않습니다.</summary>
    procedure CloseDropdown; virtual;
    /// <summary>
    ///   <see cref="DropdownControl"/> 을 팝업에 얹어 엽니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>자체 모달 루프를 돌기 때문에 닫힐 때까지 돌아오지 않습니다.</b> 다른 스레드나
    ///   UIA 경로에서 직접 부르면 그쪽이 멈춥니다 — 그런 자리에서는 메시지로 위임하십시오.
    /// </remarks>
    procedure ShowDropdown; virtual;
    /// <summary>
    ///   드롭다운 내용이 다 보이려면 필요한 폭(픽셀). 0 이면 따로 바라는 폭이 없다(기본).
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="DropdownWidth"/> 가 0(자동)일 때만 쓰인다 — 팝업 폭은 에디트 폭과 이 값 중 큰 쪽이다.
    ///   에디트가 좁아도 항목이 잘리지 않게. 목록을 가진 파생(<c>TComboBox</c>)이 잰다.
    /// </remarks>
    function DropdownContentWidth: Integer; virtual;
    /// <summary>IDropdownHost — 내용이 고른 값을 받아 확정하고 닫는다.</summary>
    /// <remarks>
    ///   주의: 닫기를 <b>먼저</b> 한다. 값 대입은 OnChange 를 부르고, 그 핸들러가 다시 무엇을
    ///   띄우면 아직 열려 있는 모달 루프 위에 프레임이 겹친다.
    /// </remarks>
    procedure AcceptDropdownValue(const AValue: string); virtual;
    /// <summary>
    ///   드롭다운 높이를 설정합니다. <b>팝업이 열려 있으면 그 자리에서 바로 반영</b>합니다.
    /// </summary>
    /// <remarks>
    ///   <c>DropdownHeight</c> 프로퍼티에 직접 대입하면 다음에 열 때부터 적용된다. 열린 채로
    ///   목록을 다시 채우는 경로(타이핑 필터)는 팝업을 닫았다 열 수 없으므로 — 그 경로는
    ///   모달 루프를 중첩시킨다 — 이 메서드로 살아 있는 팝업 창을 직접 키운다.
    /// </remarks>
    /// <param name="AHeight">새 높이(device px).</param>
    procedure SetDropdownHeight(AHeight: Integer);
    /// <summary>드롭다운이 열려 있는가. False 를 넣으면 닫고, True 를 넣으면 연다(CB_SHOWDROPDOWN).</summary>
    /// <remarks>
    ///   주의: 여는 것은 <b>지금 하던 일이 끝난 뒤</b>다 — <see cref="ShowDropdown"/> 과 달리 곧바로 돌아오므로,
    ///   넣은 직후에 읽으면 아직 False 다.
    /// </remarks>
    property DroppedDown: Boolean read IsDropdownOpen write SetDroppedDown;

    /// <summary>IAccessibleControl — 베이스(에디트 + 버튼)에 ExpandCollapse 패턴을 더한다.</summary>
    function  UIAPatterns: TUIAPatterns; override;
    /// <summary>IAccessibleControl — 드롭다운 팝업이 열려 있는지.</summary>
    function  UIAExpanded: Boolean; override;
    /// <summary>
    ///   IAccessibleControl — 드롭다운을 연다/닫는다. <b>Expand 는 비동기</b>다 —
    ///   ShowDropdown 이 자체 모달 루프를 돌기 때문에 여기서 직접 부르면 UIA 스레드가 hang 된다
    ///   (<see cref="CM_SCUIA_EXPAND"/> 참조).
    /// </summary>
    procedure UIAExpandSelf(const AExpand: Boolean); override;

  published
    /// <summary>
    ///   드롭다운에 얹을 컨트롤. 아무 <c>TWinControl</c> 이나 쓸 수 있습니다.
    /// </summary>
    /// <remarks>
    ///   수명은 이 컨트롤이 갖지 않습니다 — 원래 <c>Owner</c> 가 계속 가집니다.
    ///   <c>IDropdownHost</c> 계약을 구현하면 열 때 현재 값을 받고 스스로 닫을 수 있습니다.
    /// </remarks>
    property DropdownControl: TWinControl read FDropdownControl write SetDropdownControl;
    /// <summary>
    ///   드롭다운 팝업 높이(기본 200). 열려 있는 동안 바꾸려면
    ///   <see cref="SetDropdownHeight"/> 를 쓰십시오.
    /// </summary>
    property DropdownHeight: Integer read FDropdownHeight write FDropdownHeight default 200;
    /// <summary>드롭다운 팝업 너비. 0 이면 에디트 너비에 맞춥니다.</summary>
    property DropdownWidth: Integer read FDropdownWidth write FDropdownWidth default 0;

    /// <summary>드롭다운이 열리기 <b>직전</b>에 발생합니다. 목록을 채울 자리입니다.</summary>
    property OnDropDown: TNotifyEvent read FOnDropdown write FOnDropdown;
    /// <summary>드롭다운이 닫힌 뒤에 발생합니다 — 골랐든 그냥 닫았든.</summary>
    property OnCloseUp: TNotifyEvent read FOnCloseUp write FOnCloseUp;
  end;

  /// <summary>
  ///   파일 선택 버튼이 포함된 에디트.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TFileEdit = class(TButtonEdit)
  private
    FDefaultExt: string;
    FDialogTitle: string;
    FFilter: string;
    FSaveMode: Boolean;
    FOnFileSelected: TNotifyEvent;

    procedure DoButtonClick(Sender: TObject);
    function  IsFilterStored: Boolean;
  public
    constructor Create(AOwner: TComponent); override;

  published
    /// <summary>사용자가 확장자를 적지 않았을 때 붙일 기본 확장자(점 없이, 예: <c>'txt'</c>).</summary>
    property DefaultExt: string read FDefaultExt write FDefaultExt;
    /// <summary>파일 대화상자의 제목. 비우면 시스템 기본 제목을 씁니다.</summary>
    property DialogTitle: string read FDialogTitle write FDialogTitle;
    /// <summary>
    ///   파일 형식 필터. VCL <c>TOpenDialog.Filter</c> 와 같은 서식입니다
    ///   (<c>'텍스트 파일|*.txt|모든 파일|*.*'</c>). 기본은 모든 파일 — 그대로면 <c>.dfm</c> 에 쓰지 않는다.
    /// </summary>
    property Filter: string read FFilter write FFilter stored IsFilterStored;
    /// <summary>True 면 저장 대화상자를, False(기본)면 열기 대화상자를 띄웁니다.</summary>
    property SaveMode: Boolean read FSaveMode write FSaveMode default False;

    /// <summary>
    ///   파일을 고르고 확인했을 때 발생합니다. <c>Text</c> 는 이미 새 경로입니다.
    ///   취소하면 발생하지 않습니다.
    /// </summary>
    property OnFileSelected: TNotifyEvent read FOnFileSelected write FOnFileSelected;
  end;

  /// <summary>
  ///   폴더 선택 버튼이 포함된 에디트.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDirectoryEdit = class(TButtonEdit)
  private
    FDialogTitle: string;
    FOnDirectorySelected: TNotifyEvent;

    procedure DoButtonClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;

  published
    /// <summary>폴더 선택 대화상자의 안내 문구. 비우면 시스템 기본 문구를 씁니다.</summary>
    property DialogTitle: string read FDialogTitle write FDialogTitle;

    /// <summary>
    ///   폴더를 고르고 확인했을 때 발생합니다. <c>Text</c> 는 이미 새 경로입니다.
    ///   취소하면 발생하지 않습니다.
    /// </summary>
    property OnDirectorySelected: TNotifyEvent read FOnDirectorySelected write FOnDirectorySelected;
  end;

  /// <summary>
  ///   비밀번호 에디트. 눈 모양 버튼으로 마스킹 토글.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TPasswordEdit = class(TButtonEdit)
  private
    FMasked: Boolean;
    FPlainText: string;
    FSuppressChange: Boolean;

    procedure DoToggleMask(Sender: TObject);
    function  GetPassword: string;
    procedure SetMasked(AValue: Boolean);
    procedure SetPassword(const AValue: string);
    procedure SyncMaskedDisplay;
  protected
    function  MessageText: string; override;
    procedure SetMessageText(const AValue: string); override;
  protected
    procedure DoChange; override;
    procedure TextAssigned; override;
    /// <summary>-1 — 비밀번호를 드러내는 버튼은 잘못 누른 키로 눌리지 않는다.</summary>
    function  KeyButton: Integer; override;
    /// <summary>언제나 False — 화면 버퍼는 가림 글자(●)라 <c>.dfm</c> 에 쓸 값이 아니다.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
    procedure PaintButton(AIndex: Integer; const ARect: TRect; AD2D: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary><c>AddControl&lt;T&gt;</c> 가 넘긴 글자를 <b>이 칸의 <c>Text</c></b>(평문 비밀번호)에 넣습니다.</summary>
    /// <param name="AValue">넣을 비밀번호.</param>
    /// <returns>항상 True.</returns>
    /// <remarks>
    ///   주의: 재정의하지 않으면 <b>비밀번호가 가려지지 않은 채 그대로 보인다</b>.
    ///   조상 <c>TCustomEdit.SetDisplayText</c> 의 <c>Text := AValue</c> 는 그 스코프에서 보이는
    ///   <c>TCustomEdit.Text</c>(=화면 버퍼)에 쓰는데, 이 칸은 그 프로퍼티를
    ///   <see cref="Text"/>(<c>FPlainText</c>)로 <b>가리고</b> 화면에는 ● 를 채운다. 그래서 조상
    ///   경로로 들어온 글자는 ● 로 바뀌지 않고 <c>FPlainText</c> 도 비어 있어, <b>화면에는 평문이
    ///   보이는데 <c>Text</c> 는 빈</b> 어긋난 상태가 된다. 조상이 True 를 돌려주므로
    ///   <c>ApplyDisplayText</c> 는 성공으로 보고 넘어간다.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    // IAccessibleControl — 평문 비밀번호(FPlainText) 노출 금지. 마스크 토글 상태와 무관하게
    // 항상 마스킹된 값만 UIA 에 노출한다(UIA_IsPasswordPropertyId 는 아직 노출하지 않는다).
    function  UIAValue: string; override;
    procedure UIASetValue(const AValue: string); override;

  published
    { 주의: Text(비밀번호)는 published 하지 않는다 — .dfm 은 평문 파일이라 디자이너에서
      입력한 값이 소스 관리에 그대로 남는다. Masked 만 노출한다. }
    /// <summary>
    ///   True 면 입력한 글자를 가려 보여 줍니다. 눈 모양 버튼이 이 값을 토글합니다.
    /// </summary>
    property Masked: Boolean read FMasked write SetMasked default True;
  public
    /// <summary>
    ///   비밀번호 <b>평문</b>. 가림 여부와 무관하게 원문을 읽고 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 일부러 published 하지 않았습니다 — <c>.dfm</c> 은 평문 파일이라 디자이너에서
    ///   넣은 값이 소스 관리에 그대로 남습니다. 코드로만 다루십시오.
    /// </remarks>
    property Text: string read GetPassword write SetPassword;
  end;

resourcestring
  SButtonEditPasswordSyncAssumptionViolated = '비밀번호 평문 동기화: non-● 문자가 비연속(IME/프로그램적 설정) — 가정 위반';

implementation

{$REGION 'uses'}
uses
  Vcl.ShortCuts,
  Vcl.WinForms,
  Vcl.ButtonRender,   { DrawDropChevronAt — 드롭다운 꺾쇠 공용 글리프 }
  Vcl.HtmlText,       { HtmlTextToPlain — 힌트 태그를 걷어 접근성 이름으로 }
  Vcl.SelectDirectory;
{$ENDREGION}

const
  { 아이콘 크기 기준값 — 96DPI 논리 픽셀. 사용 시 MulDiv(ICON_SIZE_96, CurrentPPI, 96) }
  ICON_SIZE_96 = 14;

{$REGION 'TButtonEditItem'}
constructor TButtonEditItem.Create(ACollection: TCollection);
begin
  inherited;
  FEnabled := True;
  FVisible := True;
  FWidth := 0;            // 0 = 자동(높이 비례 정사각)
  FPosition := bpRight;
end;

procedure TButtonEditItem.Assign(ASource: TPersistent);
begin
  if ASource is TButtonEditItem then
  begin
    var LSrc := TButtonEditItem(ASource);
    FAccessibleName := LSrc.FAccessibleName;
    FAutomationId := LSrc.FAutomationId;
    FEnabled := LSrc.FEnabled;
    FHint := LSrc.FHint;
    FIconName := LSrc.FIconName;
    FPosition := LSrc.FPosition;
    FShortCut := LSrc.FShortCut;
    FVisible := LSrc.FVisible;
    FWidth := LSrc.FWidth;
    FOnClick := LSrc.FOnClick;
    Changed(False);
  end
  else
  begin
    inherited;
  end;
end;

function TButtonEditItem.GetDisplayName: string;
begin
  Result := FIconName;
  if Result = '' then
  begin
    Result := inherited GetDisplayName;
  end;
end;

function TButtonEditItem.GetButtonEdit: TButtonEdit;
begin
  if (Collection <> nil) and (Collection is TOwnedCollection) then
    Result := TButtonEdit(TOwnedCollection(Collection).Owner)
  else
    Result := nil;
end;

procedure TButtonEditItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TButtonEditItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TButtonEditItem.SetPosition(AValue: TButtonPosition);
begin
  if FPosition <> AValue then
  begin
    FPosition := AValue;
    Changed(False);
  end;
end;

procedure TButtonEditItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

procedure TButtonEditItem.SetWidth(AValue: Integer);
begin
  if FWidth <> AValue then
  begin
    FWidth := AValue;
    Changed(False);
  end;
end;

{ TButtonEditItems }

{$ENDREGION}

{$REGION 'TButtonEditItems'}
function TButtonEditItems.Add(const AIconName: string;
  APosition: TButtonPosition): TButtonEditItem;
begin
  Result := TButtonEditItem(inherited Add);
  Result.FIconName := AIconName;
  Result.FPosition := APosition;
end;

function TButtonEditItems.GetItem(AIndex: Integer): TButtonEditItem;
begin
  Result := TButtonEditItem(inherited Items[AIndex]);
end;

procedure TButtonEditItems.Update(AItem: TCollectionItem);
begin
  if Owner is TButtonEdit then
    TButtonEdit(Owner).ButtonsChanged;
end;

{ TButtonEdit }

{$ENDREGION}

{$REGION 'TButtonEdit'}
constructor TButtonEdit.Create(AOwner: TComponent);
begin
  inherited;

  Width := 200;
  Height := ControlHeightFor(csMedium, ControlPPI);
  FHotIndex := -1;
  FPressedIndex := -1;
  FButtons := TButtonEditItems.Create(Self, TButtonEditItem);
end;

procedure TButtonEdit.AfterConstruction;
begin
  inherited;

  for var I := 0 to FButtons.Count - 1 do
  begin
    FButtons[I].FBuiltIn := True;
  end;
end;

destructor TButtonEdit.Destroy;
begin
  FreeAndNil(FPendingUser);
  FreeAndNil(FButtons);

  inherited;
end;

{ DFM 스트리밍용 Buttons 세터 — Assign 으로 컬렉션 내용을 복사한다. }
procedure TButtonEdit.SetButtons(AValue: TButtonEditItems);
begin
  FButtons.Assign(AValue);
end;

type
  { 생성자가 만든 버튼 하나의 사본 — ReadState 가 되살릴 때 쓴다. }
  TButtonEditSnap = record
    ID: Integer;
    AccessibleName: string;
    AutomationId: string;
    Enabled: Boolean;
    Hint: string;
    IconName: string;
    Position: TButtonPosition;
    Visible: Boolean;
    Width: Integer;
    BuiltIn: Boolean;
    OnClick: TNotifyEvent;
  end;

procedure TButtonEdit.ReadState(AReader: TReader);
var
  LSnap: TArray<TButtonEditSnap>;
begin
  SetLength(LSnap, FButtons.Count);
  for var I := 0 to FButtons.Count - 1 do
  begin
    var LItem := FButtons[I];
    LSnap[I].ID := LItem.ID;
    LSnap[I].BuiltIn := LItem.FBuiltIn;
    LSnap[I].AccessibleName := LItem.FAccessibleName;
    LSnap[I].AutomationId := LItem.FAutomationId;
    LSnap[I].Enabled := LItem.FEnabled;
    LSnap[I].Hint := LItem.FHint;
    LSnap[I].IconName := LItem.FIconName;
    LSnap[I].Position := LItem.FPosition;
    LSnap[I].Visible := LItem.FVisible;
    LSnap[I].Width := LItem.FWidth;
    LSnap[I].OnClick := LItem.FOnClick;
  end;

  FreeAndNil(FPendingUser);
  inherited;

  { 항목 ID 는 컬렉션 안에서 다시 쓰이지 않는다 — 처음 항목이 그대로 있으면 읽기가 손대지 않은 것이다. }
  var LSame := FButtons.Count = Length(LSnap);
  for var I := 0 to FButtons.Count - 1 do
  begin
    if not LSame then
    begin
      Break;
    end;

    LSame := FButtons[I].ID = LSnap[I].ID;
  end;

  FButtons.BeginUpdate;
  try
    if not LSame then
    begin
      FButtons.Clear;
      for var I := 0 to High(LSnap) do
      begin
        var LItem := FButtons.Add(LSnap[I].IconName, LSnap[I].Position);
        LItem.FAccessibleName := LSnap[I].AccessibleName;
        LItem.FAutomationId := LSnap[I].AutomationId;
        LItem.FBuiltIn := LSnap[I].BuiltIn;
        LItem.FEnabled := LSnap[I].Enabled;
        LItem.FHint := LSnap[I].Hint;
        LItem.FVisible := LSnap[I].Visible;
        LItem.FWidth := LSnap[I].Width;
        LItem.FOnClick := LSnap[I].OnClick;
      end;
    end;

    if Assigned(FPendingUser) then
    begin
      for var I := FButtons.Count - 1 downto 0 do
      begin
        if not FButtons[I].FBuiltIn then
        begin
          FButtons.Delete(I);
        end;
      end;

      for var I := 0 to FPendingUser.Count - 1 do
      begin
        TCollectionItem(FButtons.Add('')).Assign(FPendingUser[I]);
      end;
    end;
  finally
    FreeAndNil(FPendingUser);
    FButtons.EndUpdate;
  end;
end;

function TButtonEdit.HasUserButtons: Boolean;
begin
  Result := False;
  for var I := 0 to FButtons.Count - 1 do
  begin
    if not FButtons[I].FBuiltIn then
    begin
      Exit(True);
    end;
  end;
end;

function TButtonEdit.UserButtonsSignature: string;
begin
  Result := '';
  for var I := 0 to FButtons.Count - 1 do
  begin
    var LItem := FButtons[I];
    if LItem.FBuiltIn then
    begin
      Continue;
    end;

    Result := Result + Format('%s|%s|%s|%s|%d|%d|%d|%d|%d|%p'#10, [LItem.FIconName, LItem.FHint, LItem.FAccessibleName,
      LItem.FAutomationId, Ord(LItem.FEnabled), Ord(LItem.FPosition), Ord(LItem.FVisible), LItem.FWidth, LItem.FShortCut,
      TMethod(LItem.FOnClick).Code]);
  end;
end;

procedure TButtonEdit.DefineProperties(AFiler: TFiler);

  function DoWrite: Boolean;
  begin
    if AFiler.Ancestor is TButtonEdit then
    begin
      Result := UserButtonsSignature <> TButtonEdit(AFiler.Ancestor).UserButtonsSignature;
    end
    else
    begin
      Result := HasUserButtons;
    end;
  end;

begin
  inherited;

  AFiler.DefineProperty('UserButtons', ReadUserButtons, WriteUserButtons, DoWrite);
end;

procedure TButtonEdit.ReadUserButtons(AReader: TReader);
begin
  FreeAndNil(FPendingUser);
  FPendingUser := TButtonEditItems.Create(Self, TButtonEditItem);
  AReader.ReadValue;
  AReader.ReadCollection(FPendingUser);

  { ReadState 밖에서 읽혔으면(컴포넌트를 통째로 읽지 않고 이 프로퍼티만 읽은 경우) 바로 붙인다. }
  if not (csReading in ComponentState) then
  begin
    for var I := 0 to FPendingUser.Count - 1 do
    begin
      TCollectionItem(FButtons.Add('')).Assign(FPendingUser[I]);
    end;

    FreeAndNil(FPendingUser);
  end;
end;

procedure TButtonEdit.WriteUserButtons(AWriter: TWriter);
begin
  var LUser := TButtonEditItems.Create(Self, TButtonEditItem);
  try
    for var I := 0 to FButtons.Count - 1 do
    begin
      if not FButtons[I].FBuiltIn then
      begin
        LUser.Add('').Assign(FButtons[I]);
      end;
    end;

    AWriter.WriteCollection(LUser);
  finally
    LUser.Free;
  end;
end;

procedure TButtonEdit.ButtonsChanged;
begin
  if HandleAllocated then
  begin
    EnsureCaretVisible;
    Invalidate;
  end;
end;

function TButtonEdit.EffectiveButtonWidth(AItem: TButtonEditItem): Integer;
begin
  if AItem.FWidth > 0 then
  begin
    // 명시 너비: 96DPI 논리값을 현재 DPI 로 스케일
    Result := MulDiv(AItem.FWidth, CurrentPPI, 96);
  end
  else
  begin
    // 자동: 컨트롤 높이에 비례한 정사각 → 높이와 균형
    Result := Height;
  end;
end;

procedure TButtonEdit.FillButtonBg(const ARect: TRect; AIsRight: Boolean;
  AColor: TColor; AD2D: TD2DCanvas; AAlpha: Single);
begin
  { 버튼 배경이 외곽 테두리 선·둥근 모서리를 덮지 않도록 프레임 두께만큼 안쪽으로 들인다 }
  var LInset := FrameInset;
  var LFill := ARect;
  Inc(LFill.Top, LInset);
  Dec(LFill.Bottom, LInset);

  { 컨트롤 가장자리에 접한 쪽 모서리만 둥글게 — 안쪽은 각져야 텍스트 영역과 이어져 보인다 }
  var LCorners: TCornerFlags := [];
  if AIsRight then
  begin
    Dec(LFill.Right, LInset);
    if ARect.Right >= Width then
    begin
      LCorners := [cfTopRight, cfBottomRight];
    end;
  end
  else
  begin
    Inc(LFill.Left, LInset);
    if ARect.Left <= 0 then
    begin
      LCorners := [cfTopLeft, cfBottomLeft];
    end;
  end;

  { 실제 칠하기는 캔버스가 한다 — 스핀·드롭다운 버튼과 같은 메서드를 거치게 해
    모서리 처리가 컨트롤마다 갈리지 않게 한다. }
  AD2D.FillRoundRectCorners(LFill, FrameRadius, LCorners, AColor, AAlpha);
end;

function TButtonEdit.GetEditContentRect: TRect;
begin
  // 베이스가 RightReservedWidth(우측 버튼)+Clear 까지 반영하므로 좌측 버튼만 추가 인셋
  Result := inherited GetEditContentRect;
  Inc(Result.Left, GetLeftButtonsWidth);
end;

{ 주의: <b>단추 폭만</b> 뺀다 — 글자-단추 사이 여백까지 빼면 그만큼 <b>흰 띠</b>가 남는다.
  「테두리 안쪽에서 단추만 뺀 전부」가 이 칠의 뜻이다. }
function TButtonEdit.SelectionRightEdge: Integer;
begin
  Result := Width - GetRightButtonsWidth;
end;

function TButtonEdit.RightReservedWidth: Integer;
begin
  Result := GetRightButtonsWidth;
  if Result > 0 then
  begin
    Inc(Result, MulDiv(4, CurrentPPI, 96));   // 96DPI 논리 4px 텍스트-버튼 간격
  end;
end;

function TButtonEdit.GetLeftButtonsWidth: Integer;
begin
  Result := 0;
  for var I := 0 to FButtons.Count - 1 do
  begin
    if FButtons[I].FVisible and (FButtons[I].FPosition = bpLeft) then
    begin
      Inc(Result, EffectiveButtonWidth(FButtons[I]));
    end;
  end;
end;

function TButtonEdit.GetRightButtonsWidth: Integer;
begin
  Result := 0;
  for var I := 0 to FButtons.Count - 1 do
  begin
    if FButtons[I].FVisible and (FButtons[I].FPosition = bpRight) then
    begin
      Inc(Result, EffectiveButtonWidth(FButtons[I]));
    end;
  end;
end;

function TButtonEdit.ButtonRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  if (AIndex < 0) or (AIndex >= FButtons.Count) then
  begin
    Exit;
  end;

  if not FButtons[AIndex].FVisible then
  begin
    Exit;
  end;

  // 좌/우 배치별로 누적 오프셋을 따로 쌓는다(숨김 버튼은 자리를 차지하지 않는다).
  var LLeftX := 0;
  var LRightX := Width - GetRightButtonsWidth;

  for var I := 0 to FButtons.Count - 1 do
  begin
    var LItem := FButtons[I];
    if not LItem.FVisible then
    begin
      Continue;
    end;

    var LW := EffectiveButtonWidth(LItem);
    if LItem.FPosition = bpLeft then
    begin
      if I = AIndex then
      begin
        Exit(Rect(LLeftX, 0, LLeftX + LW, Height));
      end;

      Inc(LLeftX, LW);
    end
    else
    begin
      if I = AIndex then
      begin
        Exit(Rect(LRightX, 0, LRightX + LW, Height));
      end;

      Inc(LRightX, LW);
    end;
  end;
end;

procedure TButtonEdit.ClickButton(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FButtons.Count) then
  begin
    Exit;
  end;

  var LItem := FButtons[AIndex];
  if not LItem.FVisible or not LItem.FEnabled then
  begin
    Exit;
  end;

  LItem.InvokeClick;
end;

function TButtonEdit.KeyButton: Integer;
begin
  for var LSide in [bpRight, bpLeft] do
    for var I := 0 to FButtons.Count - 1 do
    begin
      if (FButtons[I].FPosition = LSide) and FButtons[I].FVisible and FButtons[I].FEnabled then
      begin
        Exit(I);
      end;
    end;

  Result := -1;
end;

procedure TButtonEdit.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  inherited;

  { 뜻을 적어 둔(Hint) 단추만 — 이름 없는 단추는 알릴 말이 없다 }
  var LButton := KeyButton;
  for var I := 0 to FButtons.Count - 1 do
  begin
    var LItem := FButtons[I];
    if not LItem.FVisible or not LItem.FEnabled or (LItem.Hint = '') then
    begin
      Continue;
    end;

    if LItem.FShortCut <> 0 then
    begin
      AAdd(LItem.FShortCut, LItem.Hint);
    end
    else
    if I = LButton then
    begin
      AAdd(VK_F4, LItem.Hint);
    end;
  end;
end;

procedure TButtonEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  var LKey := Key;
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  if (Key = 0) or (Key <> LKey) then
  begin
    Exit;
  end;

  var LButton := -1;
  var LPressed := Vcl.ShortCuts.ShortCut(Key, Shift * [ssShift, ssCtrl, ssAlt]);
  for var I := 0 to FButtons.Count - 1 do
  begin
    if (FButtons[I].FShortCut <> 0) and (FButtons[I].FShortCut = LPressed) and FButtons[I].FVisible and
      FButtons[I].FEnabled then
    begin
      LButton := I;
      Break;
    end;
  end;

  if (LButton < 0) and (((Key = VK_F4) and (Shift * [ssShift, ssCtrl, ssAlt] = [])) or
    ((Key = VK_DOWN) and (Shift * [ssShift, ssCtrl, ssAlt] = [ssAlt]))) then
  begin
    LButton := KeyButton;
  end;

  if LButton >= 0 then
  begin
    { 버튼의 처리기가 이 칸을 없앨 수 있다 }
    Key := 0;
    if not Vcl.Base.Controls.KeyIsRepeated then
    begin
      ClickButton(LButton);
    end;
  end;
end;

function TButtonEdit.HitButton(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to FButtons.Count - 1 do
  begin
    if ButtonRect(I).Contains(Point(AX, AY)) then
    begin
      Exit(I);
    end;
  end;
end;

procedure TButtonEdit.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    var LIdx := HitButton(AX, AY);
    if (LIdx >= 0) and FButtons[LIdx].FEnabled then
    begin
      FPressedIndex := LIdx;
      Invalidate;
      Exit;
    end;
  end;

  inherited;
end;

procedure TButtonEdit.CMHintShow(var AMsg: TCMHintShow);
begin
  var LIndex := HitButton(AMsg.HintInfo.CursorPos.X, AMsg.HintInfo.CursorPos.Y);

  var LHint := '';
  if LIndex >= 0 then
  begin
    LHint := GetShortHint(FButtons[LIndex].Hint);
  end;

  if LHint = '' then
  begin
    inherited;

    Exit;
  end;

  AnswerPartHint(AMsg, LHint, ButtonRect(LIndex));
end;

procedure TButtonEdit.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  var LNewHot := HitButton(AX, AY);
  if LNewHot <> FHotIndex then
  begin
    FHotIndex := LNewHot;
    ChangeHotPart(LNewHot);   { 버튼 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;

  inherited;
end;

procedure TButtonEdit.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  if (AButton = mbLeft) and (FPressedIndex >= 0) then
  begin
    var LIdx := FPressedIndex;
    FPressedIndex := -1;
    Invalidate;

    // 눌렀던 버튼 위에서 뗐을 때만 클릭 — UIA Invoke 와 동일한 디스패치 경로를 쓴다.
    if HitButton(AX, AY) = LIdx then
    begin
      ClickButton(LIdx);
    end;

    Exit;
  end;

  inherited;
end;

function TButtonEdit.UIAElements: TUIAElements;
begin
  Result := nil;

  for var I := 0 to FButtons.Count - 1 do
  begin
    var LRect := ButtonRect(I);
    if LRect.IsEmpty then
    begin
      Continue;   // 숨김 버튼은 노출하지 않는다(렌더·히트테스트와 동일 판정).
    end;

    var LItem := FButtons[I];

    var LElement := Default(TUIAElement);
    LElement.Id := I;
    LElement.Role := urButton;
    LElement.Patterns := [upInvoke];
    LElement.Enabled := LItem.FEnabled;   // 제로필 False 가 '비활성 오보고'가 되므로 반드시 명시.
    LElement.Level := -1;
    LElement.ParentId := -1;

    // 이름: AccessibleName(평문) → Hint(태그 제거) → 아이콘명 폴백.
    // 주의: Hint 는 THintWindow 가 HTML 로 렌더할 수 있어 태그가 섞일 수 있다 —
    //   그대로 넘기면 화면 리더가 '<b>' 까지 읽는다.
    LElement.Name := LItem.FAccessibleName;
    if LElement.Name = '' then
    begin
      LElement.Name := HtmlTextToPlain(LItem.FHint);
    end;

    if LElement.Name = '' then
    begin
      LElement.Name := LItem.FIconName;
    end;

    // AutomationId: 명시값 → 아이콘명 폴백(버튼은 컴포넌트 Name 이 없다).
    LElement.AutomationId := LItem.FAutomationId;
    if LElement.AutomationId = '' then
    begin
      LElement.AutomationId := LItem.FIconName;
    end;

    // 프래그먼트 Bounds 는 스크린 좌표 규약.
    var LTopLeft := ClientToScreen(LRect.TopLeft);
    var LBotRight := ClientToScreen(LRect.BottomRight);
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

    Result := Result + [LElement];
  end;
end;

procedure TButtonEdit.UIAElementInvoke(const AId: Integer);
begin
  ClickButton(AId);   // 마우스 클릭과 동일 경로(가시·활성 검사 포함).
end;

procedure TButtonEdit.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if FHotIndex >= 0 then
  begin
    FHotIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TButtonEdit.PaintOverlay(AD2D: TD2DCanvas);
begin
  { 버튼이 없으면 즉시 반환 }
  if FButtons.Count = 0 then
  begin
    Exit;
  end;

  { 버튼 렌더링 — 이미 열려 있는 D2D 세션(AD2D)을 그대로 사용.
    BeginD2DPaint/EndDraw 호출 금지 }
  for var I := 0 to FButtons.Count - 1 do
  begin
    var LRect := ButtonRect(I);   // 히트테스트·UIA 와 동일한 레이아웃 소스
    if LRect.IsEmpty then
    begin
      Continue;   // 숨김 버튼
    end;

    PaintButton(I, LRect, AD2D);
  end;
end;

procedure TButtonEdit.PaintButton(AIndex: Integer; const ARect: TRect;
  AD2D: TD2DCanvas);
begin
  var LItem := FButtons[AIndex];
  var LIsPressed := (AIndex = FPressedIndex) and LItem.FEnabled;

  { 배경·아이콘 색 — 부분(part) 스타일 'button'.
    주의: hover 는 "지금 hot 인가"가 아니라 세기로 판정한다 — 마우스가 이미 빠져나간 버튼도
      빠지는 동안 계속 그려져야 전환이 끊기지 않는다. 눌림은 즉시(전환 없음). }
  var LHoverT: Single := 0;
  if LItem.FEnabled then
  begin
    LHoverT := PartHoverAlpha(AIndex);
  end;

  if LIsPressed or (LHoverT > 0.001) then
  begin
    var LPartState := ssHover;
    var LDefault := Theme('button.hover');
    var LFillAlpha := LHoverT;
    if LIsPressed then
    begin
      LPartState := ssPressed;
      LDefault := Theme('button.pressed');
      LFillAlpha := 1.0;
    end;

    var LBgColor: TColor;
    if ResolveStyleColor(ResolvedPartStyle('button', LPartState).Bg, LDefault, LBgColor) then
    begin
      FillButtonBg(ARect, LItem.FPosition = bpRight, LBgColor, AD2D, LFillAlpha);
    end;
  end;

  var LIconDefault := Theme('text');
  var LIconState := ssNormal;
  if not LItem.FEnabled then
  begin
    LIconDefault := Theme('text.disabled');
    LIconState := ssDisabled;
  end;

  var LIconColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('button', LIconState).Fg, LIconDefault, LIconColor);

  { 아이콘 크기: 96DPI 기준 14px → 현재 DPI 로 스케일 }
  var LIconSize := MulDiv(ICON_SIZE_96, CurrentPPI, 96);

  if (LItem.FIconName <> '') and SvgIcons.Contains(LItem.FIconName) then
  begin
    var LCX := (ARect.Left + ARect.Right - LIconSize) div 2;
    var LCY := (ARect.Top + ARect.Bottom - LIconSize) div 2;
    SvgIcons.DrawState(LItem.FIconName, AD2D, LCX, LCY, LIconSize, LIconColor, LItem.FEnabled);
  end
  else
  begin
    { "···" 도트 3개를 직접 그리기. 도트 간격 ±4px, 반지름 1px — DPI 스케일 적용 }
    var LCX := (ARect.Left + ARect.Right) div 2;
    var LCY := (ARect.Top + ARect.Bottom) div 2;
    var LDotGap := MulDiv(4, CurrentPPI, 96);
    AD2D.FillCircle(LCX - LDotGap, LCY, 1, LIconColor);
    AD2D.FillCircle(LCX, LCY, 1, LIconColor);
    AD2D.FillCircle(LCX + LDotGap, LCY, 1, LIconColor);
  end;
end;

procedure TButtonEdit.ThemeChanged;
begin
  inherited;
  Invalidate;
end;

procedure TButtonEdit.WMSize(var AMsg: TWMSize);
begin
  inherited;

  if HandleAllocated then
  begin
    EnsureCaretVisible;
    Invalidate;
  end;
end;

{ TDropdownEdit }

{$ENDREGION}

{$REGION 'TDropdownEdit'}
constructor TDropdownEdit.Create(AOwner: TComponent);
begin
  inherited;
  FDropdownHeight := 200;
  FDropdownWidth := 0;

  var LBtn := Buttons.Add('', bpRight);
  LBtn.FWidth := 0;       // 0 = 자동(높이 비례 정사각)
  LBtn.FOnClick := DoDropdownClick;

  { 주의: <b>이름 없는 단추는 스크린리더가 「단추」라고만 읽는다.</b> 이 단추는 아이콘을
    직접 그려(chevron) <c>IconName</c> 이 비어 있으므로 이름 폴백이 전부 빈손이다 —
    여기서 한 번 주면 <b>드롭다운을 쓰는 모든 컨트롤</b>이 덮인다. }
  LBtn.FAccessibleName := SLangDef('ui.expand', '확장');
end;

destructor TDropdownEdit.Destroy;
begin
  { ShowDropdown 모달 루프 도중 호스트 폼이 닫혀 본체가 파괴되면, 스택에 중첩된 모든
    생존 감시 프레임(재진입 type-ahead 로 다중 가능)의 노드를 순회하며 Alive 를 끈다 —
    각 프레임의 finally 가 복귀 후 이미 해제된 Self 필드를 만지지 않도록. }
  var LNode := FAliveChain;
  while LNode <> nil do
  begin
    LNode^.Alive := False;
    LNode := LNode^.Prev;
  end;

  inherited;
end;

procedure TDropdownEdit.BeginAliveGuard(var ANode: TAliveNode);
begin
  ANode.Alive := True;
  ANode.Prev := FAliveChain;
  FAliveChain := @ANode;
end;

function TDropdownEdit.EndAliveGuard(var ANode: TAliveNode): Boolean;
begin
  Result := ANode.Alive;
  if Result then
  begin
    { 정상 복귀 — 이 프레임 노드를 체인에서 제거. 파괴됐으면(Result=False) 체인/Self 는
      이미 무효이므로 FAliveChain 을 만지지 않는다. }
    FAliveChain := ANode.Prev;
  end;
end;

const
  { CM_SCUIA_EXPAND 의 LParam: DroppedDown := True 가 보냈다(0 은 UIA) }
  POSTED_BY_PROPERTY = 1;

procedure TDropdownEdit.CMSCUIAExpand(var AMessage: TMessage);
begin
  { DroppedDown := True 가 보낸 것이다 — 그 사이에 False 를 넣었으면(또는 이미 열렸으면) 열지 않는다 }
  if AMessage.LParam = POSTED_BY_PROPERTY then
  begin
    if not IsDropdownOpening then
    begin
      Exit;
    end;

    FOpeningWindow := 0;
  end;

  // 메인 스레드의 정상 메시지 처리 문맥 — 여기서는 ShowDropdown 의 모달 루프에 들어가도 안전하다.
  if AMessage.WParam <> 0 then
  begin
    if not IsDropdownOpen then
    begin
      ShowDropdown;
    end;
  end
  else
  begin
    CloseDropdown;
  end;
end;

function TDropdownEdit.UIAPatterns: TUIAPatterns;
begin
  Result := inherited UIAPatterns + [upExpandCollapse];
end;

function TDropdownEdit.UIAExpanded: Boolean;
begin
  Result := IsDropdownOpen;
end;

procedure TDropdownEdit.UIAExpandSelf(const AExpand: Boolean);
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  // 주의: 직접 호출 금지 — ShowDropdown 은 자체 모달 루프를 돈다(CM_SCUIA_EXPAND 주석 참조).
  PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(Ord(AExpand)), 0);
end;

procedure TDropdownEdit.SetDroppedDown(AValue: Boolean);
begin
  if not AValue then
  begin
    { 열기로 한 것도 거둔다 — 두면 닫으라고 한 뒤에 열린다 }
    FOpeningWindow := 0;
    CloseDropdown;

    Exit;
  end;

  if IsDropdownOpen or IsDropdownOpening then
  begin
    Exit;
  end;

  if PostMessage(Handle, CM_SCUIA_EXPAND, 1, POSTED_BY_PROPERTY) then
  begin
    FOpeningWindow := Handle;
  end;
end;

{ 창을 다시 만들면 보낸 메시지도 함께 사라진다 — 그때는 열기로 한 것이 아니다 }
function TDropdownEdit.IsDropdownOpening: Boolean;
begin
  Result := (FOpeningWindow <> 0) and HandleAllocated and (FOpeningWindow = Handle);
end;

procedure TDropdownEdit.DoDropdownClick(Sender: TObject);
begin
  ShowDropdown;
end;

procedure TDropdownEdit.SetDropdownControl(AValue: TWinControl);
begin
  if FDropdownControl = AValue then
  begin
    Exit;
  end;

  if Assigned(FDropdownControl) then
  begin
    FDropdownControl.RemoveFreeNotification(Self);
  end;

  FDropdownControl := AValue;

  if Assigned(FDropdownControl) then
  begin
    FDropdownControl.FreeNotification(Self);
  end;
end;

procedure TDropdownEdit.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  // 드롭다운 콘텐츠 컨트롤이 먼저 해제되면 dangling 참조를 끊는다
  // (ShowDropdown 의 Parent 설정 / CloseDropdown 의 Parent 접근 UAF 방지)
  if (Operation = opRemove) and (AComponent = FDropdownControl) then
  begin
    FDropdownControl := nil;
  end;
end;

procedure TDropdownEdit.PaintButton(AIndex: Integer; const ARect: TRect;
  AD2D: TD2DCanvas);
begin
  if AIndex = 0 then
  begin
    var LItem := Buttons[0];
    var LIsPressed := (AIndex = FPressedIndex) and LItem.FEnabled;

    { 배경·화살표 색 — 부분(part) 스타일 'button'(TButtonEdit 과 같은 이름·같은 토큰).
      주의: hover 는 세기로 판정한다(위 DrawButton 과 같은 이유). 눌림은 즉시. }
    var LHoverT: Single := 0;
    if LItem.FEnabled then
    begin
      LHoverT := PartHoverAlpha(AIndex);
    end;

    if LIsPressed or (LHoverT > 0.001) then
    begin
      var LPartState := ssHover;
      var LBgDefault := Theme('button.hover');
      var LFillAlpha := LHoverT;
      if LIsPressed then
      begin
        LPartState := ssPressed;
        LBgDefault := Theme('button.pressed');
        LFillAlpha := 1.0;
      end;

      var LBgColor: TColor;
      if ResolveStyleColor(ResolvedPartStyle('button', LPartState).Bg, LBgDefault, LBgColor) then
      begin
        FillButtonBg(ARect, LItem.FPosition = bpRight, LBgColor, AD2D, LFillAlpha);
      end;
    end;

    var LCX := (ARect.Left + ARect.Right) div 2;
    var LCY := (ARect.Top + ARect.Bottom) div 2;
    var LArrowDefault := Theme('text');
    var LArrowState := ssNormal;
    if not LItem.FEnabled then
    begin
      LArrowDefault := Theme('text.disabled');
      LArrowState := ssDisabled;
    end;

    var LArrowColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('button', LArrowState).Fg, LArrowDefault, LArrowColor);

    { 드롭다운 표시 — 공용 꺾쇠 글리프(Vcl.ButtonRender). 삼각형을 직접 찍지 않는다. }
    DrawDropChevronAt(AD2D, LCX, LCY, LArrowColor, CurrentPPI);
  end
  else
  begin
    inherited;
  end;
end;

procedure TDropdownEdit.DoDropDown;
begin
  if Assigned(FOnDropdown) then
  begin
    FOnDropdown(Self);
  end;
end;

procedure TDropdownEdit.ShowDropdown;
begin
  if FDropdownControl = nil then
  begin
    Exit;
  end;

  DoDropDown;

  var LPopupW := FDropdownWidth;
  if LPopupW <= 0 then
  begin
    LPopupW := Width;

    var LContentW := DropdownContentWidth;
    if LContentW > LPopupW then
    begin
      { 주의: 모니터 작업 영역보다 넓히지 않는다 — 아주 긴 항목 하나가 화면을 가로지르지 않게. }
      var LMon := Screen.MonitorFromWindow(Handle);
      if Assigned(LMon) and (LContentW > LMon.WorkareaRect.Width) then
      begin
        LContentW := LMon.WorkareaRect.Width;
      end;

      LPopupW := LContentW;
    end;
  end;

  { 주의: 드롭다운은 한 번에 하나 — 이 에디트를 담지 않은 다른 팝업을 먼저 닫는다(CloseUnrelatedPopups). }
  CloseUnrelatedPopups(Self);

  var LPt := ClientToScreen(Point(0, Height));

  { 내용이 계약을 구현하면 호스트를 건네고 현재 값을 알려 준다. 구현하지 않은 내용은
    그냥 띄우기만 한다(옵트인). }
  var LContent: IDropdownContent := nil;
  var LHeight := FDropdownHeight;
  if Supports(FDropdownControl, IDropdownContent, LContent) then
  begin
    LContent.SetDropdownHost(Self);
    LContent.PrepareDropdown(Text);

    { 주의: DropdownHeight 를 0 으로 둔 때만 내용에게 묻는다 — 앱이 명시한 높이를 내용이
      말없이 덮으면, 높이를 지정했는데 안 먹는 것처럼 보인다. }
    if LHeight <= 0 then
    begin
      LHeight := LContent.DropdownPreferredHeight;
    end;
  end;

  var LPopup := TPopupControl.CreatePopup(nil);

  { ShowAt 은 자체 모달 루프(Application.HandleMessage)를 돈다. 그 도중 호스트 폼이
    닫히면 본체(Self)가 파괴될 수 있으므로 스택 지역 생존 노드로 감지한다.
    파괴되면 Self 필드(FDropdownControl)는 이미 해제됐으니 만지지 않는다.
    재진입(AutoFilter type-ahead)으로 프레임이 중첩돼도 소멸자가 체인 전체를 끈다. }
  var LNode: TAliveNode;
  var LAlive := True;
  BeginAliveGuard(LNode);
  try
    LPopup.Width := LPopupW;
    LPopup.Height := LHeight;

    FDropdownControl.Parent := LPopup;
    FDropdownControl.Align := alClient;
    { 펼치기 전까지 숨겨 둔 내용(계산기)도 보인다. 숨은 채면 빈 드롭다운이 뜨고 키도 받지 못한다 }
    FDropdownControl.Visible := True;

    LPopup.AnchorHeight := Height;

    LPopup.Opener := Self;   { 이 컨트롤의 창 안에 띄운다 }
    LPopup.FocusStays := not KeysGoToDropdown;
    if KeysGoToDropdown then
    begin
      LPopup.Content := FDropdownControl;
    end;
    LPopup.ShowAt(LPt.X, LPt.Y);
  finally
    LAlive := EndAliveGuard(LNode);
    if LAlive then
    begin
      FDropdownControl.Parent := nil;
      FDropdownControl.Align := alNone;
    end;

    { 주의: 호스트 참조를 놓아 준다 — 참조 카운팅이 없어 수명에 관여하지는 않지만, 닫힌 뒤에도
      들고 있으면 파괴된 에디트를 부르는 길이 남는다. Self 가 파괴됐어도 내용은 앱이
      소유하므로 여기서 부르는 것은 안전하다. }
    if LContent <> nil then
    begin
      LContent.SetDropdownHost(nil);
    end;

    { Self 가 파괴됐어도 LPopup(Owner=nil)은 살아 있고, 콘텐츠는 Self 와 함께
      해제되며 팝업에서 분리됐으므로 LPopup.Free 는 안전하다. }
    LPopup.Free;
  end;

  if LAlive and Assigned(FOnCloseUp) then
  begin
    FOnCloseUp(Self);
  end;
end;

function TDropdownEdit.DropdownContentWidth: Integer;
begin
  Result := 0;
end;

procedure TDropdownEdit.CloseDropdown;
begin
  if IsDropdownOpen then
  begin
    TPopupControl(FDropdownControl.Parent).ClosePopup;
  end;
end;

procedure TDropdownEdit.AcceptDropdownValue(const AValue: string);
begin
  CloseDropdown;

  Text := AValue;
  SelectAll;
end;

procedure TDropdownEdit.SetDropdownHeight(AHeight: Integer);
begin
  if AHeight <= 0 then
  begin
    Exit;
  end;

  FDropdownHeight := AHeight;

  if IsDropdownOpen then
  begin
    TPopupControl(FDropdownControl.Parent).Height := AHeight;
  end;
end;

function TDropdownEdit.IsDropdownOpen: Boolean;
begin
  Result := (FDropdownControl <> nil) and (FDropdownControl.Parent <> nil)
    and (FDropdownControl.Parent is TPopupControl) and not TPopupControl(FDropdownControl.Parent).Closing;
end;

procedure TDropdownEdit.HideDropdown;
begin
  if (FDropdownControl <> nil) and (FDropdownControl.Parent is TPopupControl) then
  begin
    TPopupControl(FDropdownControl.Parent).CloseAtOnce;
  end;
end;

procedure TDropdownEdit.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  AAdd(VK_F4, SLangDef('fieldkey.list', '목록'));
end;

function TDropdownEdit.KeysGoToDropdown: Boolean;
begin
  Result := False;
end;

procedure TDropdownEdit.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;

  { 키가 칸에 남은 채 펼친 것도 Esc 로 닫힌다 — 취소 단추로 가지 않는다 }
  if (AMsg.CharCode = VK_ESCAPE) and IsDropdownOpen then
  begin
    AMsg.Result := 1;
  end;
end;

procedure TDropdownEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and IsDropdownOpen then
  begin
    Key := 0;
    CloseDropdown;

    Exit;
  end;

  inherited;
end;

function TDropdownEdit.ArrowsLeave: Boolean;
begin
  Result := False;
end;

function TDropdownEdit.LeaveByKey: Boolean;
begin
  HideDropdown;
  Result := inherited LeaveByKey;
end;

{ TFileEdit }

{$ENDREGION}

{$REGION 'TFileEdit'}
const
  { 파일 에디트의 기본 필터 — 이 값이면 .dfm 에 쓰지 않는다. }
  CFileEditDefaultFilter = 'All Files (*.*)|*.*';

constructor TFileEdit.Create(AOwner: TComponent);
begin
  inherited;
  FFilter := CFileEditDefaultFilter;

  var LBtn := Buttons.Add('folder-open', bpRight);
  LBtn.FOnClick := DoButtonClick;
end;

{ 'Text (*.txt)|*.txt|All (*.*)|*.*' 형식의 VCL Filter 문자열을 IFileDialog 의
  FileTypes 컬렉션으로 옮긴다. 홀수 인덱스=표시명, 짝수=마스크 쌍이다. }
function TFileEdit.IsFilterStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FFilter = CFileEditDefaultFilter);
end;

procedure SetFileDialogFilter(ADialog: TCustomFileDialog; const AFilter: string);
begin
  ADialog.FileTypes.Clear;
  if AFilter = '' then
  begin
    Exit;
  end;

  var LParts := AFilter.Split(['|']);
  var I := 0;
  while I + 1 < Length(LParts) do
  begin
    var LItem := ADialog.FileTypes.Add;
    LItem.DisplayName := LParts[I];
    LItem.FileMask := LParts[I + 1];
    Inc(I, 2);
  end;
end;

procedure TFileEdit.DoButtonClick(Sender: TObject);
begin
  { 주의: TOpenDialog/TSaveDialog 가 아니라 TFileOpenDialog/TFileSaveDialog 를 직접 쓴다.
    TOpenDialog 는 조건이 어긋나면 조용히 <b>구형(Windows 3.x 형태)</b> 다이얼로그로
    폴백하는데, 실제로 그렇게 떴다. 폴더 선택(Vcl.SelectDirectory)은 처음부터
    TFileOpenDialog 를 써서 문제가 없었으므로 같은 방식으로 맞춘다. }
  var LDlg: TCustomFileDialog;
  if FSaveMode then
  begin
    LDlg := TFileSaveDialog.Create(nil);
  end
  else
  begin
    LDlg := TFileOpenDialog.Create(nil);
  end;

  try
    if FDialogTitle <> '' then
    begin
      LDlg.Title := FDialogTitle;
    end;

    SetFileDialogFilter(LDlg, FFilter);
    LDlg.DefaultExtension := FDefaultExt;

    { FileName 은 파일명 칸에만 넣고, 경로는 시작 폴더로 분리해 넘긴다 —
      전체 경로를 통째로 넣으면 파일명 칸에 경로가 그대로 보인다. }
    if Text <> '' then
    begin
      LDlg.FileName := TPath.GetFileName(Text);
      var LDir := TPath.GetDirectoryName(Text);
      if (LDir <> '') and TDirectory.Exists(LDir) then
      begin
        LDlg.DefaultFolder := LDir;
      end;
    end;

    if FSaveMode then
    begin
      LDlg.Options := [fdoOverWritePrompt, fdoPathMustExist, fdoNoReadOnlyReturn];
    end
    else
    begin
      LDlg.Options := [fdoFileMustExist, fdoPathMustExist];
    end;

    if LDlg.Execute then
    begin
      Text := LDlg.FileName;
      if Assigned(FOnFileSelected) then
      begin
        FOnFileSelected(Self);
      end;
    end;
  finally
    LDlg.Free;
  end;
end;

{ TDirectoryEdit }

{$ENDREGION}

{$REGION 'TDirectoryEdit'}
constructor TDirectoryEdit.Create(AOwner: TComponent);
begin
  inherited;

  var LBtn := Buttons.Add('folder-open', bpRight);
  LBtn.FOnClick := DoButtonClick;
end;

procedure TDirectoryEdit.DoButtonClick(Sender: TObject);
var
  LDir: string;
begin
  var LTitle := FDialogTitle;
  if LTitle = '' then
  begin
    LTitle := SLangDef('dialog.select_folder', '폴더 선택');
  end;

  if SelectDir(LTitle, Text, LDir) then
  begin
    Text := LDir;
    if Assigned(FOnDirectorySelected) then
    begin
      FOnDirectorySelected(Self);
    end;
  end;
end;

{ TPasswordEdit }

{$ENDREGION}

{$REGION 'TPasswordEdit'}
constructor TPasswordEdit.Create(AOwner: TComponent);
begin
  inherited;
  FMasked := True;

  var LBtn := Buttons.Add('', bpRight);
  LBtn.FWidth := 0;       // 0 = 자동(높이 비례 정사각)
  LBtn.FOnClick := DoToggleMask;
end;

function TPasswordEdit.IsTextStored: Boolean;
begin
  Result := False;
end;

function TPasswordEdit.KeyButton: Integer;
begin
  Result := -1;
end;

procedure TPasswordEdit.TextAssigned;
begin
  { 화면 버퍼(●)를 맞추는 대입은 값이 바뀐 것이 아니다 — SetPassword 가 한 번 알린다 }
  if not FSuppressChange then
  begin
    inherited;
  end;
end;

procedure TPasswordEdit.DoChange;
begin
  { FSuppressChange 는 SyncMaskedDisplay 의 재귀 진입을 막기 위해 사용 }
  if FSuppressChange then
  begin
    Invalidate;
    Exit;
  end;

  if FMasked then
  begin
    { 마스크 모드: FText 는 ●(#$25CF)와 방금 입력된 실제 문자가 혼재한다.
      비-● 문자를 스캔해 삽입 구간을 파악하고 FPlainText 를 정확히 동기화한다.

      알고리즘:
        1. FText 에서 비-● 문자의 시작 위치(LRealStart, 0-based)와
           실제 문자열(LRealChars)을 추출한다.
        2. 비-● 문자가 없으면 순수 삭제: SelStart 위치에서 삭제분만큼 제거.
        3. 비-● 문자가 있으면 삽입(또는 교체):
           - LRealStart 이전 ●: FPlainText 의 앞부분(변경 없음)
           - LRealStart 이후 ●: FPlainText 의 뒷부분(변경 없음)
           - 가운데 FPlainText 에서 제거된 구간을 계산해 LRealChars 로 교체. }
    var LCurText := FText;
    var LCurLen := Length(LCurText);
    var LPrevLen := Length(FPlainText);

    { 비-마스크 문자(실제 입력) 탐색
      전제: FText 내 비-● 문자는 하나의 연속 구간에만 존재한다.
      일반 키보드 입력(삽입/삭제/교체)에서는 항상 성립하며,
      IME 또는 프로그램적 텍스트 설정 시에는 위반될 수 있다. }
    var LRealStart := -1;   { FText 내 비-● 문자의 첫 0-based 위치 }
    var LSB := TStringBuilder.Create;
    try
      for var I := 1 to LCurLen do
      begin
        if LCurText[I] <> #$25CF then
        begin
          LSB.Append(LCurText[I]);
          if LRealStart < 0 then
          begin
            LRealStart := I - 1;   { 0-based 변환 }
          end;
        end;
      end;
      var LRealChars := LSB.ToString;

      if LRealChars = '' then
      begin
        { 순수 삭제: SelStart(= 삭제가 끝난 커서 위치)에서 삭제분을 제거 }
        var LDeleted := LPrevLen - LCurLen;
        if LDeleted > 0 then
        begin
          Delete(FPlainText, SelStart + 1, LDeleted);
        end;
      end
      else
      begin
        { 삽입 또는 교체:
            - LRealStart ●: FPlainText 앞부분 유지 개수
            - (LCurLen - LRealStart - Length(LRealChars)) ●: FPlainText 뒷부분 유지 개수
            - 가운데 구간(LPrevLen - 앞유지 - 뒤유지)이 삭제된 원래 문자 수 }
        var LLeadingDots := LRealStart;
        var LTrailingDots := LCurLen - LRealStart - Length(LRealChars);

        { 연속성 전제 검증: 비-● 문자가 하나의 연속 구간을 형성해야 한다.
          위반 시 디버그 빌드에서 즉시 감지(릴리스 빌드에서는 Assert 제거됨) }
        Assert(LRealStart + Length(LRealChars) + LTrailingDots = LCurLen,
          SRes(@SButtonEditPasswordSyncAssumptionViolated));

        var LDeletedCount := LPrevLen - LLeadingDots - LTrailingDots;
        if LDeletedCount < 0 then
        begin
          LDeletedCount := 0;
        end;

        { 삭제 먼저: 삽입 기준점(LLeadingDots+1 번째 문자)에서 교체 원본 제거 }
        if LDeletedCount > 0 then
        begin
          Delete(FPlainText, LLeadingDots + 1, LDeletedCount);
        end;

        { 삽입: 실제 문자들을 해당 위치에 끼워 넣기 }
        Insert(LRealChars, FPlainText, LLeadingDots + 1);
      end;

    finally
      LSB.Free;
    end;

    SyncMaskedDisplay;
  end
  else
  begin
    { 비마스크 모드: 표시 텍스트가 그대로 평문 }
    FPlainText := FText;
  end;

  Invalidate;
  inherited;
end;

procedure TPasswordEdit.DoToggleMask(Sender: TObject);
begin
  SetMasked(not FMasked);

  if CanFocus then
  begin
    SetFocus;
  end;
end;

procedure TPasswordEdit.PaintButton(AIndex: Integer; const ARect: TRect;
  AD2D: TD2DCanvas);
begin
  if AIndex = 0 then
  begin
    { 텍스트 비어있거나, 포커스도 없고 호버도 아니면 아이콘 숨김 }
    if Text = '' then
    begin
      Exit;
    end;

    { 주의: 표시 조건을 같은 칸의 지우기(X) 버튼과 맞춘다 — 한 칸에 나란히 놓인 두 버튼이
      서로 다른 때에 나타나면 안 된다.
      지우기 버튼은 칸 어디든 마우스가 있거나(FMouseInside) 포커스만 있어도 보인다 —
      이 버튼만 <b>버튼 위</b> 호버(FHotIndex)로 보이게 하면 X 만 있고 눈은 없는 상태가 된다.
      주의: "버튼 위 호버"(FHotIndex)는 <b>강조</b>의 기준이지 <b>존재</b>의 기준이 아니다 —
        아래 아이콘 색은 그대로 FHotIndex 로 판정한다. }
    if not (Focused or FMouseInside) and (FPressedIndex < 0) then
    begin
      Exit;
    end;

    var LIsHot := (AIndex = FHotIndex) and Buttons[0].FEnabled;
    var LIsPressed := (AIndex = FPressedIndex) and Buttons[0].FEnabled;

    { 배경 색 — 부분(part) 스타일 'button'(TButtonEdit 과 같은 이름·같은 토큰).
      주의: hover 는 세기로 판정한다(위 두 곳과 같은 이유). 눌림은 즉시. }
    var LHoverT: Single := 0;
    if Buttons[0].FEnabled then
    begin
      LHoverT := PartHoverAlpha(AIndex);
    end;

    if LIsPressed or (LHoverT > 0.001) then
    begin
      var LPartState := ssHover;
      var LBgDefault := Theme('button.hover');
      var LFillAlpha := LHoverT;
      if LIsPressed then
      begin
        LPartState := ssPressed;
        LBgDefault := Theme('button.pressed');
        LFillAlpha := 1.0;
      end;

      var LBgColor: TColor;
      if ResolveStyleColor(ResolvedPartStyle('button', LPartState).Bg, LBgDefault, LBgColor) then
      begin
        FillButtonBg(ARect, Buttons[0].FPosition = bpRight, LBgColor, AD2D, LFillAlpha);
      end;
    end;

    var LIconName: string;
    if FMasked then
    begin
      LIconName := 'eye';
    end
    else
    begin
      LIconName := 'eye-off';
    end;

    { 아이콘 색 — 같은 부분 이름(button)이지만 이 타입 전용 규칙(눈 아이콘은 평소 흐리고
      hover 시에만 또렷해진다)이 기본 규칙을 이긴다. }
    var LIconDefault := Theme('text.secondary');
    var LIconPartState := ssNormal;
    if LIsHot then
    begin
      LIconDefault := Theme('text');
      LIconPartState := ssHover;
    end;

    var LIconColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('button', LIconPartState).Fg, LIconDefault, LIconColor);

    { 아이콘 크기: 96DPI 기준 14px → 현재 DPI 로 스케일 }
    var LIconSize := MulDiv(ICON_SIZE_96, CurrentPPI, 96);
    var LCX := (ARect.Left + ARect.Right - LIconSize) div 2;
    var LCY := (ARect.Top + ARect.Bottom - LIconSize) div 2;
    SvgIcons.Draw(LIconName, AD2D, LCX, LCY, LIconSize, LIconColor);
  end
  else
  begin
    inherited;
  end;
end;

{ 가린 값은 다른 스레드·프로세스가 보낸 메시지에는 내주지 않는다 — 점만 보인다. }
function TPasswordEdit.MessageText: string;
begin
  Result := if InSendMessage then inherited MessageText else Text;
end;

procedure TPasswordEdit.SetMessageText(const AValue: string);
begin
  Text := AValue;
end;

function TPasswordEdit.GetPassword: string;
begin
  if FMasked then
  begin
    Result := FPlainText;
  end
  else
  begin
    Result := FText;
  end;
end;

function TPasswordEdit.SetDisplayText(const AValue: string): Boolean;
begin
  // 조상 판은 가려진 TCustomEdit.Text(화면 버퍼)에 쓴다 — 여기서는 평문 Text 가 보인다.
  Text := AValue;
  Result := True;
end;

procedure TPasswordEdit.SetPassword(const AValue: string);
begin
  var Changed := GetPassword <> AValue;
  FPlainText := AValue;
  if FMasked then
  begin
    SyncMaskedDisplay;
  end
  else
  begin
    FSuppressChange := True;
    try
      inherited Text := AValue;
    finally
      FSuppressChange := False;
    end;
  end;

  if Changed then
  begin
    TextAssigned;
  end;
end;

procedure TPasswordEdit.SyncMaskedDisplay;
begin
  FSuppressChange := True;
  try
    inherited Text := StringOfChar(#$25CF, Length(FPlainText));
    SelStart := Length(FText);
  finally
    FSuppressChange := False;
  end;
end;

procedure TPasswordEdit.SetMasked(AValue: Boolean);
begin
  if FMasked <> AValue then
  begin
    FMasked := AValue;

    FSuppressChange := True;
    try
      if FMasked then
      begin
        FPlainText := FText;
        SyncMaskedDisplay;
      end
      else
      begin
        inherited Text := FPlainText;
      end;
    finally
      FSuppressChange := False;
    end;

    Invalidate;
  end;
end;

function TPasswordEdit.UIAValue: string;
begin
  // 마스크 토글(눈 아이콘) 상태와 무관하게 실제 비밀번호는 절대 반환하지 않는다.
  Result := StringOfChar(#$25CF, Length(FPlainText));
end;

procedure TPasswordEdit.UIASetValue(const AValue: string);
begin
  // 베이스 구현은 FText 를 직접 대입해 FPlainText 동기화를 우회하므로,
  // 여기서는 반드시 자체 Text(=SetPassword) 프로퍼티를 경유해야 한다.
  if not ReadOnly then
  begin
    Text := AValue;
  end;
end;

{$ENDREGION}

{$REGION 'TButtonEditItem (Action)'}
function TButtonEditItem.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TButtonEditItem.SetAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TButtonEditItem.ActionShownOn: TControl;
begin
  Result := if (Collection <> nil) and (Collection.Owner is TControl) then TControl(Collection.Owner) else nil;
end;

procedure TButtonEditItem.ActionChanged;
begin
  if FActionLink = nil then
  begin
    Exit;
  end;

  { 주의: 액션이 아니라 링크에서 읽는다. 바뀐 값만 옮긴다 — 항목이 따로 정한 캡션이 액션이 꺼질 때 되돌아가지 않게. }
  var LAct := FActionLink;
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

procedure TButtonEditItem.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;

destructor TButtonEditItem.Destroy;
begin
  FreeAndNil(FActionLink);

  inherited;
end;
{$ENDREGION}

var
  ButtonEditResStrings: array[0..0] of TResStringItem;

initialization
  ButtonEditResStrings[0].Res := @SButtonEditPasswordSyncAssumptionViolated; ButtonEditResStrings[0].Name := 'SButtonEditPasswordSyncAssumptionViolated';
  RegisterLangStrings('Vcl.ButtonEdit', ButtonEditResStrings);

finalization
  UnregisterLangStrings(ButtonEditResStrings);

end.
