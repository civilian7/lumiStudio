/// <summary>
///   테마 지원 콤보박스. 목록에서 고르거나(기본) 직접 입력할 수 있습니다.
/// </summary>
/// <remarks>
///   TDropdownEdit 기반 — 내장 TListBox 를 드롭다운으로 호스팅합니다. 표시명과
///   저장값을 따로 두고(<c>AddItem(Name, Value)</c>) 아이콘을 붙일 수 있으며,
///   <c>Style</c> 로 직접 입력 여부를 정합니다. Alt+Down / F4 로도 목록이 열립니다.
///
///   주의: 목록 전용과 입력 가능은 클래스가 아니라 <c>Style</c> 프로퍼티로 가른다 —
///   둘의 차이는 <b>입력을 받느냐</b>뿐이다.
/// </remarks>
unit Vcl.ComboBox;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Internal.SortBase,   { PSortingAlgorithm }
  System.Json,
  System.ObjectJson,   { IJsonLines }
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ButtonEdit,
  Vcl.Direct2D,
  Vcl.ImgList,
  Vcl.ItemMessages,   { Win32 콤보의 메시지(CB_GETCURSEL …) }
  Vcl.ItemSearch,
  Vcl.ItemsJson,
  Vcl.ListBox,
  Vcl.Svg,          { TSvgIcon — 항목 아이콘 }
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>
  ///   드롭다운이 열리기 직전 목록을 채우는 이벤트 — <c>AItems</c> 를 그 자리에서 바꿀 수 있다.
  /// </summary>
  TComboDropDownEvent = procedure(Sender: TObject; AItems: TStrings) of object;

  /// <summary><see cref="TComboDropDownEvent"/> 와 같은 인자의 익명 메서드 — <see cref="MapEvent"/> 로 건다.</summary>
  TComboDropDownProc = reference to procedure(Sender: TObject; AItems: TStrings);

  /// <summary>선택이 바뀌었을 때의 핸들러. <c>TNotifyEvent</c> 와 같은 인자를 받습니다.</summary>
  TComboChangeEvent = TNotifyEvent;

  /// <summary>항목 하나를 <b>직접 그릴</b> 때의 핸들러.</summary>
  /// <remarks>
  ///   드롭다운 목록과 닫힌 칸에 <b>같은</b> 핸들러가 쓰인다 — 색 견본이 목록에서만 보이고
  ///   칸에서는 글자로 나오면 같은 컨트롤로 보이지 않는다. 닫힌 칸일 때는 <c>ASelected</c>·
  ///   <c>AHover</c> 가 모두 False 로 온다.
  /// </remarks>
  /// <param name="AD2D">그리기 캔버스. 이미 BeginDraw 된 세션이다.</param>
  /// <param name="AIndex">항목 인덱스. 닫힌 칸에서는 현재 선택 인덱스다.</param>
  /// <param name="ARect">그릴 영역(컨트롤 좌표).</param>
  /// <param name="AHandled">True 로 두면 기본 렌더를 하지 않습니다.</param>
  TComboDrawItemEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    AIndex: Integer; const ARect: TRect; ASelected, AHover: Boolean;
    var AHandled: Boolean) of object;

  /// <summary>항목 하나를 한 덩어리로 본 것 — 표시명·저장값·아이콘.</summary>
  TComboItemInfo = record
    /// <summary>화면에 보이는 이름.</summary>
    Name: string;
    /// <summary>이름 뒤에 숨은 저장값(코드 등). 지정하지 않았으면 이름과 같습니다.</summary>
    Value: string;
    /// <summary><see cref="TComboBox.Images"/> 의 아이콘 인덱스. -1 이면 아이콘 없음.</summary>
    ImageIndex: Integer;
    /// <summary>
    ///   전역 SVG 레지스트리의 아이콘 이름. <see cref="ImageIndex"/> 가 유효하면 그쪽이 우선합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>Images</c> 를 따로 만들지 않고도 항목마다 아이콘을 붙일 수 있다 —
    ///   VCL 시절 이런 목록은 <c>OnDrawItem</c> 으로 손수 그려야 했다.
    /// </remarks>
    IconName: string;
  end;

  /// <summary>항목 하나(표시명·저장값·아이콘). <see cref="TComboItemInfo"/> 의 옛 이름.</summary>
  TComboItem = TComboItemInfo;

  { 전방 선언 — TComboStrings 가 이 타입을 파라미터로 받는다(선언 순서가 반대다). }
  TComboItemData = class;

  /// <summary>
  ///   콤보의 항목 목록. <c>Objects[]</c> 에서 <b>자기 부가 정보만</b> 해제합니다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>OwnsObjects := True</c> 로 두면 앱이 <c>Items.AddObject(s, MyObj)</c> 로 넣은
  ///   <b>남의 객체까지 해제</b>한다 — VCL <c>TComboBox</c> 에서 옮겨 온 코드가 거의 다
  ///   그 관용구를 쓰므로, 목록을 비우는 순간 앱의 객체가 사라지고 한참 뒤 엉뚱한 자리에서
  ///   접근 위반이 난다.
  ///   <para>그래서 소유권을 끄고, 우리가 만든 것만 골라 해제한다. 앱이 넣은 객체는 앱이
  ///   그대로 소유한다.</para>
  ///
  ///   주의: <b>골라내는 판별에 <c>is</c> 를 쓰면 안 된다</b>. <c>Objects[]</c> 에
  ///   <b>객체가 아닌 값</b>을 싣는 것이 VCL 의 흔한 관용구다 — 오브젝트 인스펙터는 열거형
  ///   서수를 <c>AddObject(name, TObject(I))</c> 로, 색상 편집기는 <c>TColor</c> 를 그대로
  ///   싣는다. <c>is</c> 는 <c>nil</c> 만 걸러 내고 <b>1·2·3 같은 값을 그대로 역참조</b>해
  ///   <c>Read of address 0000000000000003</c> 으로 죽는다(성별 콤보 = 값 4개, 마지막 서수 3).
  ///   주의: 해제 경로만의 문제가 아니다 — 항목을 <b>읽는</b> <c>GetItem</c> 도 같은 판별을 쓴다.
  ///   그래서 <c>OwnsObjects</c> 를 어떻게 두든 낫지 않는다. 판별은 <b>포인터 신원</b>으로 한다.
  ///
  ///   주의: 부가 정보를 <c>Objects[]</c> <b>밖으로 빼지 않는</b> 이유: <c>TStringList.QuickSort</c> 는
  ///   비가상 <c>ExchangeItems</c> 를 부르므로 <c>Exchange</c> 를 재정의해도 병렬 배열이
  ///   조용히 어긋난다. <c>Objects[]</c> 는 문자열과 함께 옮겨진다.
  ///
  ///   <para><c>TObjectJson</c> 은 이 목록을 문자열 배열로 적되, 이름과 다른 값이나 아이콘이 있으면
  ///   <c>[{"Caption":"가","Value":"1"}]</c> 로 적는다. 읽을 때는 두 모양을 모두 받는다.</para>
  /// </remarks>
  TComboPickedDeleted = procedure(const AText: string) of object;

  TComboStrings = class(TStringList, IJsonLines)
  private
    /// <summary>
    ///   이 목록이 만들어 소유한 부가 정보의 <b>주소값</b>. 판별의 유일한 근거다.
    /// </summary>
    /// <remarks>
    ///   주의: 키가 <c>TObject</c> 가 아니라 <c>NativeUInt</c> 인 것이 핵심이다.
    ///   <c>TDictionary</c> 의 <b>객체 키</b> 기본 비교자는 키의 가상 <c>GetHashCode</c> 를
    ///   호출한다(<c>System.Generics.Defaults.GetHashCode_Class</c>) — 즉 포인터를 역참조한다.
    ///   객체 키면 <c>is</c> 를 안 써도 딕셔너리에서 똑같이 죽는다. 정수 키는 비트만
    ///   해싱하므로 무엇이 들어와도 역참조하지 않는다.
    /// </remarks>
    FOwnData: TDictionary<NativeUInt, Boolean>;
    { 고른 항목의 번호. 선택을 글자로만 기억하면 이름이 같은 항목(동명이인, 값은 다름) 가운데 늘 첫째가 답이 된다.
      -1 이거나 그 항목의 글자가 지금 글자와 다르면(사용자가 직접 쳤다) 글자로 찾는다.
      여기에 두는 까닭: 항목을 끼우고 지우고 옮기는 일이 모두 이 목록을 지난다. }
    FPicked: Integer;
    { 고른 항목이 지워졌다. 인자는 그 항목의 글 }
    FOnPickedDeleted: TComboPickedDeleted;
    FPlaceSorted: Boolean;
    { IJsonLines, without reference counting: the combo box owns the list }
    function QueryInterface(constref AIid: TGUID; out AObject): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
    function SaveJsonLines(ALines: TJsonArray): Boolean;
    function CreateJsonLines: TCollection;
    procedure AssignJsonLines(ALines: TCollection);
  protected
    /// <summary>이 인덱스의 부가 정보만 해제한다(남의 객체는 건드리지 않는다).</summary>
    procedure FreeOwnData(AIndex: Integer);
    procedure InsertItem(AIndex: Integer; const AName: string; AObject: TObject); override;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>항목을 추가한다. 콤보의 <c>Sorted</c> 가 켜져 있으면 끝이 아니라 <b>제 순서 자리</b>에 넣는다.</summary>
    /// <returns>실제로 들어간 인덱스.</returns>
    function  AddObject(const AName: string; AObject: TObject): Integer; override;
    /// <summary><see cref="AddObject"/> 와 같되 딸린 객체가 없다.</summary>
    function  Add(const AName: string): Integer; override;
    /// <summary>이 목록이 소유할 부가 정보와 함께 항목을 추가한다.</summary>
    /// <param name="AName">표시 문자열.</param>
    /// <param name="AData">이 목록이 소유할 부가 정보. <c>nil</c> 이면 소유 등록을 하지 않는다.</param>
    /// <returns>추가된 인덱스.</returns>
    function  AddOwnData(const AName: string; AData: TComboItemData): Integer;
    /// <summary>모든 항목을 지웁니다. 앱이 <c>Objects[]</c> 에 넣은 객체는 <b>해제하지 않습니다</b>.</summary>
    procedure Clear; override;
    /// <summary>항목 하나를 지웁니다. 앱이 넣은 객체는 <b>해제하지 않습니다</b>.</summary>
    procedure Delete(AIndex: Integer); override;
    procedure Exchange(AFirst, ASecond: Integer); override;
    /// <summary>항목을 옮긴다 — 딸린 부가 정보(값·아이콘)도 함께 간다.</summary>
    procedure Move(AFrom, ATo: Integer); override;
    procedure CustomSort(ACompare: TStringListSortCompare; ASortingAlgorithm: PSortingAlgorithm); override;
    /// <summary>그 슬롯에 실린 것이 <b>이 목록이 만든</b> 부가 정보인가.</summary>
    /// <param name="AObject"><c>Objects[]</c> 에서 읽은 값. <b>객체가 아닐 수 있다.</b></param>
    /// <returns>이 목록이 소유한 부가 정보이면 True.</returns>
    /// <remarks>
    ///   주의: <c>is</c> 를 쓰지 않는다 — 포인터 값으로만 조회하므로 서수·색상값이 들어와도 안전하다.
    /// </remarks>
    function  IsOwnData(AObject: TObject): Boolean;
  end;

  /// <summary>항목의 부가 정보(값·아이콘). <c>Items.Objects[]</c> 에 실린다.</summary>
  /// <remarks>
  ///   주의: 부가 정보를 <b>별도 배열</b>로 두지 않고 문자열에 붙여 둔 이유: TStringList 는
  ///   정렬·삽입·삭제 때 Objects 를 문자열과 <b>함께</b> 옮긴다. 따로 두면 Sort 한 번에
  ///   값과 이름이 어긋나고, 그 어긋남은 한참 뒤에야 드러난다.
  ///   그래서 <c>Items.Objects[]</c> 는 이 컨트롤이 쓰는 자리다 — 앱이 다른 객체를 넣으면
  ///   부가 정보가 사라진다.
  /// </remarks>
  TComboItemData = class
  public
    Value: string;
    ImageIndex: Integer;
    IconName: string;
    /// <summary>고를 수 있는가(기본 <c>True</c>). <see cref="TComboBox.ItemEnabled"/> 참조.</summary>
    Enabled: Boolean;
    /// <summary>CB_SETITEMDATA 의 값. 이 항목의 <c>Objects[]</c> 는 콤보가 쓰므로 여기에 따로 둔다.</summary>
    AppData: NativeInt;
    constructor Create(const AValue: string; AImageIndex: Integer;
      const AIconName: string = '');
  end;

  /// <summary>콤보의 입력 방식.</summary>
  /// <remarks>
  ///   주의: <b>편집 가능이 상위집합</b>이라 이 컨트롤(편집 계열)에 "고르기만" 모드를 얹는다.
  ///   반대 방향 — 편집이 없는 컨트롤에 입력을 더하는 것 — 은 캐럿·선택·IME 를 처음부터
  ///   다시 만드는 일이다.
  /// </remarks>
  TComboStyle = (
    /// <summary>직접 입력 + 목록 선택(기본). VCL <c>csDropDown</c> 에 대응.</summary>
    cbsDropDown,
    /// <summary>목록에서 고르기만 한다. VCL <c>csDropDownList</c> 에 대응.</summary>
    cbsDropDownList,
    /// <summary>
    ///   목록에서 고르기만 하고 항목은 앱이 그린다(<see cref="TCustomComboBox.DrawItem"/>). VCL <c>csOwnerDrawFixed</c>.
    /// </summary>
    cbsOwnerDrawFixed,
    /// <summary>
    ///   <c>cbsOwnerDrawFixed</c> 와 같되 줄마다 높이를 묻는다(<see cref="TCustomComboBox.MeasureItem"/>).
    ///   VCL <c>csOwnerDrawVariable</c>.
    /// </summary>
    cbsOwnerDrawVariable
  );

  /// <summary>델파이 <c>Vcl.StdCtrls.TComboBoxStyle</c> — <see cref="TComboStyle"/> 과 <b>같은 타입</b>이다.</summary>
  /// <remarks>
  ///   옮겨 온 코드의 <c>Combo.Style := csDropDownList</c> 가 그대로 되도록 아래 이름들을 함께 둔다.
  ///   주의: <c>csSimple</c> 은 <b>일부러 없다</b> — 늘 펼친 목록은 이 콤보에 없다.
  /// </remarks>
  TComboBoxStyle = TComboStyle;

const
  /// <summary>델파이 이름 — <c>cbsDropDown</c>.</summary>
  csDropDown = cbsDropDown;
  /// <summary>델파이 이름 — <c>cbsDropDownList</c>.</summary>
  csDropDownList = cbsDropDownList;
  /// <summary>델파이 이름 — <c>cbsOwnerDrawFixed</c>.</summary>
  csOwnerDrawFixed = cbsOwnerDrawFixed;
  /// <summary>델파이 이름 — <c>cbsOwnerDrawVariable</c>.</summary>
  csOwnerDrawVariable = cbsOwnerDrawVariable;

type

  /// <summary>
  ///   에디트+드롭다운 콤보 컨트롤.
  ///   TDropdownEdit 를 기반으로 하며, 내장 TListBox 를 DropdownControl 로 호스팅합니다.
  /// </summary>
  TCustomComboBox = class(TDropdownEdit, IItemMessageTarget, IComboMessageTarget)
  private
    FAutoFilter: Boolean;
    FFindByValue: Boolean;
    { cbsDropDownList 타입어헤드 — 누른 글자를 모아 두는 버퍼와 마지막 입력 시각.
      일정 시간이 지나면 버퍼를 버려 다음 타이핑이 새 검색이 되게 한다. }
    FTypeAhead: string;
    { 펼친 목록의 줄 번호 → 원본 항목 번호. 자동 필터로 걸러진 목록에서는 둘이 다르다. }
    FDropSource: TArray<Integer>;
    FTypeAheadTick: Cardinal;
    { 다중 컬럼 드롭다운 — 컬럼별 폭(96DPI 논리 px)을 문자열로 담는다. 비어 있으면 한 칸. }
    FDropDownColumns: TStringList;
    FColumnSeparator: Char;
    FDropDownCount: Integer;
    FDropDownItemHeight: Integer;   // 96DPI 논리 px, 0 = 목록의 기본
    FFillingList: Boolean;    // OnDropDown 이 도는 중이거나, 그것을 부르지 않고 펼친 목록만 다시 채우는 중
    FFilterOnShow: Boolean;   // True 인 동안(타이핑 오픈)만 ShowDropdown 이 Text 로 필터
    FImagesLink: TImageListLink;
    FItems: TComboStrings;
    FListBox: TListBox;
    FStyle: TComboStyle;

    FOwnerDraw: Boolean;
    { 열린 목록에서 화살표로 줄을 옮겼는가 — 그 줄은 사람이 고른 것이다 }
    FLineMoved: Boolean;
    { 고치기 전에 고른 항목 }
    FBeforeIndex: Integer;

    FOnOwnerDrawItem: TDrawItemEvent;
    FOnMeasureItem: TMeasureItemEvent;
    FOnDropDown: TComboDropDownEvent;

    /// <summary>내장 목록에서 고른 항목을 에디트에 적고 팝업을 닫는다.</summary>
    procedure ListSelect(ASender: TObject; AIndex: Integer);
    /// <summary>
    ///   Enter, Tab 처럼 키로 목록을 마친다. 직접 치는 콤보에는 화살표로 고른 줄이나 친 글자와 똑같은 줄만 넣고, 아니면
    ///   친 글자를 그대로 둔다.
    /// </summary>
    procedure TakeListByKey;
    /// <summary>고르기 전용에서 친 글자로 항목을 찾아간다. <paramref name="ADone"/> 이 False 면 입력기가 조합 중인 글자다.</summary>
    procedure TypeAhead(const ATyped: string; ADone: Boolean);
    /// <summary>그 항목의 이름(초성으로도)이나, <see cref="FindByValue"/> 면 저장값이 이렇게 시작하는가.</summary>
    function  ItemStartsWith(AIndex: Integer; const APrefix: string): Boolean;
    /// <summary>직접 친 글자가 저장값인 항목. 없거나 하나가 아니면 -1.</summary>
    function  IndexOfTyped: Integer;
    /// <summary>친 코드를 그 항목으로 바꾼다.</summary>
    procedure TakeTypedCode;
    /// <summary>내장 목록에서 ESC — 팝업을 닫고 포커스를 돌려준다.</summary>
    procedure ListCancel(ASender: TObject);
    /// <summary>내장 목록의 그리기 요청을 <see cref="DrawComboItem"/> 으로 넘긴다.</summary>
    procedure ListDrawItem(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer;
      const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean);
    procedure SetOwnerDraw(AValue: Boolean);
    function  GetItems: TStrings;
    procedure SetItems(AValue: TStrings);
    function  GetSorted: Boolean;
    procedure SetSorted(AValue: Boolean);
    procedure SetDropDownColumns(AValue: TStringList);
    procedure PickedDeleted(const AText: string);
    /// <summary>항목을 <see cref="DrawItem"/> 이 그리는 방식인가.</summary>
    function  OwnerDrawStyle: Boolean;
    /// <summary>칸이나 목록의 한 줄을 GDI 로 그려(<see cref="DrawItem"/>) D2D 면에 얹는다.</summary>
    procedure PaintOwnerItem(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect; AState: TOwnerDrawState);
    procedure SetDropDownItemHeight(AValue: Integer);
    function  GetCount: Integer;
    function  GetItem(AIndex: Integer): TComboItemInfo;
    { IItemMessageTarget, IComboMessageTarget: the messages of Win32's combo box (Vcl.ItemMessages) }
    function  MessageItemCount: Integer;
    function  MessageItemText(AIndex: Integer): string;
    function  MessageItemsOwned: Boolean;
    function  AddMessageItem(const AText: string): Integer;
    procedure InsertMessageItem(AIndex: Integer; const AText: string);
    procedure DeleteMessageItem(AIndex: Integer);
    procedure ClearMessageItems;
    function  GetMessageItemData(AIndex: Integer): NativeInt;
    procedure SetMessageItemData(AIndex: Integer; AValue: NativeInt);
    function  GetMessageItemIndex: Integer;
    procedure SetMessageItemIndex(AValue: Integer);
    function  HasEditField: Boolean;
    function  GetFieldHeight: Integer;
    procedure SetFieldHeight(AValue: Integer);
    function  GetLineHeight(AIndex: Integer): Integer;
    procedure SetLineHeight(AValue: Integer);
    function  LinesVary: Boolean;
    function  GetListWidth: Integer;
    procedure SetListWidth(AValue: Integer);
    function  DroppedRect: TRect;
    function  IsDropped: Boolean;
    procedure DropList(AOpen: Boolean);
    function  GetLinesShown: Integer;
    procedure SetLinesShown(AValue: Integer);
    /// <summary>열린 목록의 고른 줄을 지금 항목에 맞춘다 — 두면 Enter 가 앞의 줄로 되돌린다.</summary>
    procedure ShowPickedLine;
    function  GetItemEnabled(AIndex: Integer): Boolean;
    procedure SetItemEnabled(AIndex: Integer; AValue: Boolean);
    function  GetItemIndex: Integer;
    procedure SetItemIndex(AValue: Integer);
    function  GetSelectedName: string;
    function  GetSelectedValue: string;
    function  GetImages: TImageList;
    procedure SetImages(AValue: TImageList);
    /// <summary>현재 Text 와 같은 항목의 인덱스. 없으면 -1.</summary>
    function  CurrentItemIndex: Integer;
    /// <summary>목록에서 ADelta 만큼 떨어진 항목으로 옮긴다(고르기 전용 모드의 위/아래 키).</summary>
    procedure StepItem(ADelta: Integer);
    /// <summary>
    ///   FItems 로 FListBox 를 채우고(필터 적용) 팝업 높이를 계산합니다.
    ///   팝업이 이미 열려 있으면 그 자리에서 높이까지 반영합니다.
    /// </summary>
    /// <param name="AOpening">목록을 여는 길이다 — <see cref="DropDown"/> 을 부른다. 아니면 이벤트만 낸다.</param>
    /// <returns>표시할 항목이 하나라도 있으면 True.</returns>
    function  PopulateList(AOpening: Boolean = False): Boolean;
    procedure SetSelectedValue(const AValue: string);
    procedure ReplaceItems(const AItems: TJsonListItems);
  protected
    /// <summary>고르기 전용인가 — <c>cbsDropDown</c> 이 아닌 모든 방식.</summary>
    function  PicksOnly: Boolean;
  protected
    { 공개하는 클래스가 OnDrawItem 이라는 이름으로 낸다(TComboBox, TDBComboBox) }
    FOnPaintItem: TComboDrawItemEvent;
    { ---- 델파이 TComboBox 의 이름들 — 옮긴 코드가 <c>property X;</c> 로 다시 공개한다 ---- }
    /// <summary>목록 한 줄의 높이 — <see cref="DropDownItemHeight"/> 의 델파이 이름(96DPI 논리 px, 0 = 기본).</summary>
    property ItemHeight: Integer read FDropDownItemHeight write SetDropDownItemHeight stored False;
    /// <summary>
    ///   줄의 높이를 정한다 — <c>Style</c> 이 <c>csOwnerDrawVariable</c> 일 때 목록을 펼칠 때마다 항목마다 난다.
    ///   <c>Height</c> 에는 <c>ItemHeight</c>(정하지 않았으면 목록의 기본)가 들어온다.
    /// </summary>
    property OnMeasureItem: TMeasureItemEvent read FOnMeasureItem write FOnMeasureItem;
    /// <summary>
    ///   델파이 타입의 그리기 이벤트 — <see cref="DrawItem"/> 이 부른다. <see cref="TComboBox"/> 는 같은 이름으로
    ///   D2D 캔버스를 받는 이벤트를 공개하므로, 거기서는 이것이 <c>OnOwnerDrawItem</c> 이다.
    /// </summary>
    property OnDrawItem: TDrawItemEvent read FOnOwnerDrawItem write FOnOwnerDrawItem;
    { the messages no one took: a derived class's message method (CB_ADDSTRING ...) comes before the combo's answer,
      its inherited leads here }
    procedure DefaultHandler(var AMessage); override;
    procedure SetStyle(AValue: TComboStyle); virtual;
    /// <summary>목록이 열리기 직전, 여는 한 번에 한 번 — 기본은 <see cref="OnDropDown"/> 을 낸다.</summary>
    /// <remarks>
    ///   여기서 <c>Items</c> 를 채우면 그것이 펼쳐진다. 열린 채로 타이핑해 목록을 다시 거를 때는 이벤트만 난다.
    /// </remarks>
    procedure DropDown; virtual;
    /// <summary>펼칠 높이를 정한다 — 앞의 <see cref="DropDownCount"/> 줄이 보이는 높이. 목록을 채운 뒤에 불린다.</summary>
    procedure AdjustDropDown; virtual;
    /// <summary>
    ///   <c>csOwnerDrawFixed</c>·<c>csOwnerDrawVariable</c> 의 항목 하나를 <c>Canvas</c>(GDI)에 그린다 — 델파이와 같다.
    ///   기본은 <see cref="OnDrawItem"/> 을 내고, 핸들러가 없으면 바탕을 칠하고 글자를 쓴다.
    /// </summary>
    /// <param name="ARect">그릴 자리. 96DPI 논리 px 이고 화면 배율은 캔버스가 곱한다 — 글자도 배율대로 또렷하다.</param>
    /// <param name="AState">
    ///   펼친 목록에서 지금 줄은 <c>odSelected</c>·<c>odFocused</c>. 닫힌 칸은 늘 <c>odComboBoxEdit</c> 이고, 포커스가 있고
    ///   목록이 닫혀 있으면 거기에 <c>odSelected</c>·<c>odFocused</c> 가 더해진다. 쓸 수 없으면 <c>odDisabled</c>.
    /// </param>
    /// <remarks>
    ///   부르기 전에 캔버스의 글꼴과 붓을 콤보의 것으로, <c>odSelected</c> 면 <c>clHighlight</c>·<c>clHighlightText</c> 로
    ///   맞춰 둔다. <c>odFocused</c> 면 그린 뒤에 포커스 점선을 겹친다. 고른 항목이 없는 칸은 바탕만 칠하고 부르지 않는다.
    /// </remarks>
    procedure DrawItem(AIndex: Integer; ARect: TRect; AState: TOwnerDrawState); virtual;
    /// <summary><c>csOwnerDrawVariable</c> 에서 항목 하나의 높이를 묻는다. 기본은 <see cref="OnMeasureItem"/> 을 낸다.</summary>
    procedure MeasureItem(AIndex: Integer; var AHeight: Integer); virtual;
    /// <summary>
    ///   드롭다운 목록에 항목이 추가될 때마다 호출됩니다(ShowDropdown 채우기 중).
    ///   서브클래스가 항목별 표시(예: FontName)를 설정하도록 override 합니다. 기본은 no-op.
    /// </summary>
    /// <param name="AItem">방금 추가된 리스트 항목</param>
    /// <param name="AIndex">원본 FItems 상의 인덱스</param>
    procedure InitDropItem(AItem: TListItem; AIndex: Integer); virtual;
    /// <summary>
    ///   항목 하나를 직접 그립니다. 기본 구현은 <see cref="OnDrawItem"/> 을 발화합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 파생 클래스(색·선모양 콤보 등)는 <b>이것을</b> override 한다 — 이벤트를 가로채면
    ///   앱이 쓸 자리를 빼앗는다. 그리고 나서 <c>inherited</c> 를 부르면 앱이 더 얹을 수 있다.
    /// </remarks>
    procedure DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHover: Boolean; var AHandled: Boolean); virtual;
    /// <summary>
    ///   칸 안쪽 영역. 고른 항목에 아이콘이 있으면 그만큼 왼쪽을 비웁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 텍스트 배치와 아이콘 그리기가 <b>같은 값</b>을 보게 하려고 여기서 한 번만 잡는다.
    ///   따로 계산하면 밀도·DPI 를 바꿀 때 한쪽만 따라가 글자가 아이콘에 물린다.
    /// </remarks>
    function  GetEditContentRect: TRect; override;
    function  PaintsText: Boolean; override;
    /// <summary>고른 항목의 아이콘. 없으면 nil.</summary>
    function  SelectedIcon: TSvgIcon;
    /// <summary><see cref="Items"/> 를 <c>.dfm</c> 에 쓸지. 기본 True(비어 있으면 VCL 이 알아서 건너뛴다).</summary>
    /// <returns>쓸 것이면 True.</returns>
    /// <remarks>
    ///   주의: 생성자가 목록을 채우는 파생(글꼴·선 모양·무늬 콤보)은 재정의한다 — 그 목록은 컴퓨터마다,
    ///   언어마다 다른 값이라 <c>.dfm</c> 에 박히면 다른 곳에서 엉뚱한 목록으로 뜬다.
    /// </remarks>
    function  IsItemsStored: Boolean; virtual;
    /// <summary><see cref="ItemIndex"/> 를 <c>.dfm</c> 에 쓸지. 기본 True.</summary>
    /// <returns>쓸 것이면 True.</returns>
    /// <remarks>고른 값이 다른 프로퍼티(<c>BrushStyle</c>·<c>Kind</c>·<c>LineWidth</c>)로 저장되는 파생은 False 로 재정의한다.</remarks>
    function  IsItemIndexStored: Boolean; virtual;
    /// <summary>닫힌 칸의 내용을 <see cref="DrawComboItem"/> 으로 그린다.</summary>
    procedure PaintOverlay(AD2D: TD2DCanvas); override;
    /// <summary>
    ///   IME 조합 중에도 필터를 갱신합니다. 조합 글자는 <c>Text</c> 에 아직 없으므로
    ///   이걸 하지 않으면 한글이 한 음절 확정될 때까지 목록이 따라오지 않습니다.
    /// </summary>
    procedure DoCompositionChange; override;
    procedure DoExit; override;
    /// <summary>고르기 전용(<c>cbsDropDownList</c>)이면 편집을 막는다.</summary>
    /// <remarks>
    ///   주의: <c>ReadOnly</c> 를 대신 켜지 않는다 — 그러면 앱이 설정한 <c>ReadOnly</c> 와
    ///   스타일이 같은 필드를 두고 다투고, 스타일을 되돌릴 때 앱의 의도가 지워진다.
    /// </remarks>
    function  IsReadOnly: Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { the list open: Enter picks its line, Esc closes it (not the dialog's default or cancel button) }
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
    function EnterIsForOpenList: Boolean; override;
    { the list shown (its popup open) }
    function ListOpen: Boolean;
    /// <summary>
    ///   <c>cbsDropDownList</c> 에서 글자를 누르면 그 글자로 시작하는 항목으로 건너뛴다
    ///   (윈도우 콤보의 타입어헤드). 편집 가능한 스타일에서는 타이핑이 곧 입력이므로
    ///   가로채지 않는다 — 그쪽은 <see cref="AutoFilter"/> 가 목록을 걸러 준다.
    /// </summary>
    procedure KeyPress(var Key: Char); override;
    /// <summary>
    ///   목록 전용(<c>cbsDropDownList</c>)이면 칸 전체를 반전합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 그 스타일에는 타이핑이 없으므로 선택은 '글자 일부를 골랐다'가 아니라
    ///   '이 칸이 지금 대상이다'라는 뜻이다 — 글자 폭만 반전하면 편집 가능한 칸처럼
    ///   보인다. 윈도우 기본 콤보도 칸 전체를 반전한다.
    /// </remarks>
    function  SelectionFillsField: Boolean; override;
    function  ShowsSelectionBg: Boolean; override;
    /// <summary>
    ///   휠로 항목을 옮깁니다(위로 굴리면 이전, 아래로 굴리면 다음).
    /// </summary>
    /// <remarks>
    ///   주의: <b>포커스가 있을 때만</b> 값을 바꿉니다. 포커스 없이도 받으면, 스크롤 상자를
    ///   굴리다 위를 지나가는 것만으로 값이 조용히 바뀐다 — 폼에 콤보가 여럿일수록
    ///   위험합니다. 윈도우 기본 콤보도 같은 규칙입니다.
    ///   <para>목록이 열려 있으면 목록이 스크롤되도록 넘깁니다.</para>
    /// </remarks>
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
      AMousePos: TPoint): Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>
    ///   드롭다운에서 항목을 선택해 값이 확정되었을 때 호출됩니다(타이핑 중에는 호출되지 않음).
    ///   서브클래스가 override 하여 확정된 선택을 통지합니다. 기본은 no-op.
    /// </summary>
    procedure DoConfirm; virtual;
    /// <summary>
    ///   <b>열린 목록에서</b> 줄을 골랐을 때(마우스로 누르거나 Enter) 호출됩니다 — 목록은 이미 닫혔고 값은 들어갔습니다.
    ///   기본은 no-op.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="DoConfirm"/> 은 목록이 닫힌 채 방향키·글자로 값을 넘길 때도 불린다 — 「목록에서 골랐다」만
    ///   가려야 하는 파생(고르면 편집을 끝내는 칸 편집기)은 이것을 쓴다.
    /// </remarks>
    procedure DoListPicked; virtual;
    /// <summary>내용이 바뀌면 목록 필터를 갱신한다.</summary>
    /// <remarks>
    ///   주의: 생성자에서 <c>OnChange := DoEditChanged</c> 로 걸면 <b>앱의 이벤트를 빼앗아</b>
    ///   앱이 <c>OnChange</c> 를 아예 쓸 수 없다. 가상 디스패처를 override 하는 것이 규칙이다.
    /// </remarks>
    procedure DoChange; override;
    { 델파이의 콤보처럼 코드가 바꾼 Text·ItemIndex 는 OnChange 를 내지 않는다 }
    procedure TextAssigned; override;
    procedure RememberBefore; override;
    /// <summary>목록에서 고른 값 확정을 앱에 알린다.</summary>
    /// <remarks>
    ///   주의: 필터를 <b>거치지 않는다</b>. 우리 DoChange 는 타이핑에 맞춰 목록을 다시 여는데,
    ///   방금 닫은 팝업을 그 자리에서 또 열면 모달 프레임이 겹친다(한글 조합에서 멈추던
    ///   것과 같은 함정). 그래서 베이스의 통지만 부른다.
    /// </remarks>
    procedure NotifyPicked;
    /// <summary>WM_SETTEXT — 목록에서만 고르는 콤보는 이름이 같은 항목을 고른다.</summary>
    procedure SetMessageText(const AValue: string); override;
    /// <summary><see cref="LoadFromJson"/> 이 목록을 바꿀 때 칸의 글을 그대로 둘지. <c>AItemIndex</c> 는 바꾸기 전에 고른 항목이다.</summary>
    /// <remarks>기본은 <c>cbsDropDown</c> 에 직접 친 글만 그대로 둔다. 글이 곧 값인 파생(<c>TDBComboEdit</c>)이 재정의한다.</remarks>
    function  KeepsTextOnReload(AItemIndex: Integer): Boolean; virtual;
    /// <summary><see cref="LoadFromJson"/> 이 목록과 선택을 바꾼 뒤에 불립니다. 기본은 no-op.</summary>
    procedure ItemsReloaded; virtual;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>표시명과 저장값이 다른 항목을 추가합니다.</summary>
    /// <param name="AName">화면에 보일 이름.</param>
    /// <param name="AValue">이름 뒤에 숨을 값(코드 등).</param>
    /// <returns>추가된 항목의 인덱스.</returns>
    function AddItem(const AName, AValue: string): Integer; overload;
    /// <summary>아이콘까지 지정해 항목을 추가합니다.</summary>
    /// <param name="AImageIndex"><see cref="Images"/> 의 인덱스. -1 이면 아이콘 없음.</param>
    function AddItem(const AName, AValue: string; AImageIndex: Integer): Integer; overload;
    /// <summary>이름·값·<b>레지스트리 아이콘 이름</b>으로 항목을 더합니다.</summary>
    /// <param name="AName">화면에 보이는 이름.</param>
    /// <param name="AValue">숨은 저장값. 빈 문자열을 주면 <c>SelectedValue</c> 도 빈 문자열입니다.</param>
    /// <param name="AIconName">전역 SVG 레지스트리의 아이콘 이름.</param>
    /// <returns>추가된 항목의 인덱스.</returns>
    /// <remarks>
    ///   주의: <see cref="Images"/> 목록을 따로 만들지 않아도 된다 — 아이콘 한 개 때문에
    ///   이미지 리스트를 붙이던 일이 사라진다.
    /// </remarks>
    function AddItem(const AName, AValue, AIconName: string): Integer; overload;
    /// <summary>항목 전체를 JSON 배열로 바꿉니다 — <c>["가","나"]</c> 나 <c>[{"name":"가","value":"1","icon":"star"}]</c>.</summary>
    /// <param name="AJson">JSON 글.</param>
    /// <param name="ANameKey">화면에 보일 이름의 키.</param>
    /// <param name="AValueKey">저장값의 키. <c>value</c> 가 아닌 것을 주면 모든 항목에 있어야 합니다.</param>
    /// <param name="AIconKey">아이콘 이름의 키.</param>
    /// <remarks>
    ///   <para>모두 읽은 뒤에 바꾼다. 글이 틀렸거나 모양이 다르면 <c>EJsonException</c> 이 나고 목록과 선택은 그대로다.
    ///   이름·값·<c>null</c> 을 읽는 규칙은 <see cref="Vcl.ItemsJson"/> 에 있다.</para>
    ///   <para>고른 항목의 <b>값</b>이 새 목록에도 있으면 그 항목이 골라져 있고(이름은 새 이름), 없으면 선택이 풀린다.
    ///   고른 것이 없었거나 <c>cbsDropDown</c> 에 직접 친 글이면 글은 그대로 둔다. <c>OnChange</c> 는 나지 않는다.</para>
    /// </remarks>
    procedure LoadFromJson(const AJson: string; const ANameKey: string = DefaultNameKey;
      const AValueKey: string = DefaultValueKey; const AIconKey: string = DefaultIconKey); overload;
    /// <summary>이미 읽은 배열로 항목 전체를 바꿉니다. 배열은 부른 쪽이 해제합니다.</summary>
    procedure LoadFromJson(AItems: TJsonArray; const ANameKey: string = DefaultNameKey;
      const AValueKey: string = DefaultValueKey; const AIconKey: string = DefaultIconKey); overload;
    /// <summary>
    ///   저장값으로 항목을 찾아 선택합니다. 똑같은 것이 먼저이고, 없으면 끝의 빈칸, 그다음 대소문자만 다른 것입니다.
    /// </summary>
    /// <returns>찾아서 선택했으면 True. 없으면 False 이고 고른 것은 그대로입니다.</returns>
    function SelectByValue(const AValue: string): Boolean;
    /// <summary>필드가 NULL 일 때 고른 것으로 보일 항목 — 저장값을 <b>빈 글로 준</b> 항목("없음")이다. 없으면 -1.</summary>
    /// <remarks>글만 넣은 항목(<c>Items.Add</c>)은 저장값을 준 것이 아니므로 글이 비어 있어도 해당하지 않는다.</remarks>
    function IndexOfNullValue: Integer;
    /// <summary><c>AText</c> 로 시작하는 항목. 대소문자를 가리지 않고 <c>AStart</c> 다음부터 한 바퀴 돈다. 없으면 -1(CB_FINDSTRING).</summary>
    function  FindItem(const AText: string; AStart: Integer = -1): Integer;
    /// <summary>글자가 <c>AText</c> 와 같은 항목. 대소문자를 가리지 않고 <c>AStart</c> 다음부터 한 바퀴 돈다. 없으면 -1(CB_FINDSTRINGEXACT).</summary>
    function  FindExact(const AText: string; AStart: Integer = -1): Integer;
    /// <summary><c>AText</c> 로 시작하는 항목을 찾아 고른다. 없으면 고른 것을 그대로 두고 False(CB_SELECTSTRING).</summary>
    function  SelectString(const AText: string): Boolean;
    /// <summary>고른 항목을 목록에서 지운다. 고른 것이 없으면 아무것도 하지 않는다(CB_DELETESTRING).</summary>
    procedure DeleteSelected;
    /// <summary>목록과 선택을 함께 비웁니다.</summary>
    /// <remarks>
    ///   주의: <c>Clear</c> 와 <b>다르다</b>. <c>Clear</c> 는 에디트에서 물려받은 것이라 글자만
    ///   지우며, 지우기(X) 버튼이 누르는 것도 그쪽이다. 목록을 비우는 뜻을 <c>Clear</c> 에
    ///   실었다면 <b>X 버튼 한 번에 목록 전체가 날아간다</b> — 그래서 이름을 나눴다.
    /// </remarks>
    procedure ClearItems;

    /// <summary>항목 수.</summary>
    property Count: Integer read GetCount;
    /// <summary>항목 하나를 이름·값·아이콘 묶음으로 봅니다.</summary>
    /// <remarks>
    ///   <c>Items[I]</c> 는 이름 문자열만 돌려줍니다. 값·아이콘까지 필요하면 이쪽을 씁니다.
    /// </remarks>
    property Item[AIndex: Integer]: TComboItemInfo read GetItem;

    /// <summary>그 항목을 고를 수 있는가(기본 <c>True</c>).</summary>
    /// <remarks>
    ///   주의: <b>목록에서 빼는 것과 다르다.</b> 빼면 <b>그런 것이 있다는 사실조차</b>
    ///   안 보인다 — 아직 살 수 없는 기능을 알리는 자리에서는 그것이 손해다.
    ///   흐리게 남겨 두면 「있는데 지금은 못 쓴다」가 한눈에 읽힌다.
    ///   주의: <b>고르지 못하게 막는 것은 <c>TListBox</c> 가 이미 한다</b> — 마우스·키보드
    ///   양쪽에서 비활성 항목을 건너뛴다. 여기서는 그 값을 <b>전달만</b> 한다.
    ///   주의: <b>지금 고른 항목을 비활성으로 바꿔도 선택은 그대로다</b> — 저장된 설정이
    ///   조용히 바뀌면 안 되기 때문이다. 못 쓴다는 것은 부르는 쪽이 알린다.
    /// </remarks>
    property ItemEnabled[AIndex: Integer]: Boolean read GetItemEnabled write SetItemEnabled;
    /// <summary>선택된 항목의 표시명. 선택이 없으면 빈 문자열.</summary>
    property SelectedName: string read GetSelectedName;
    /// <summary>선택된 항목의 저장값. 선택이 없으면 빈 문자열. 대입하면 그 값을 가진 항목을 고릅니다.</summary>
    /// <remarks>
    ///   없는 값을 대입하면 선택이 풀리고 칸의 글도 비워진다(<c>ItemIndex := -1</c> 과 같다. <c>cbsDropDown</c> 에
    ///   직접 친 글도 지워진다). 전 선택을 지키려면 <see cref="SelectByValue"/> 를 쓴다. 찾는 규칙도 그것과 같다.
    ///   <c>OnChange</c> 는 나지 않는다.
    /// </remarks>
    property SelectedValue: string read GetSelectedValue write SetSelectedValue;

    /// <summary>
    ///   IAccessibleControl — 역할을 콤보박스로 보고합니다(베이스는 urEdit). ExpandCollapse 는
    ///   TDropdownEdit 에서 상속됩니다.
    /// </summary>
    /// <remarks>
    ///   Selection 패턴은 <b>일부러 광고하지 않습니다</b>. 드롭다운이 열리면 목록은 팝업 창의
    ///   TListBox(자체 HWND + 자체 SelectionProvider)가 담당하므로, 여기서 중복 구현하면
    ///   같은 항목이 두 갈래로 노출되고 선택 상태가 갈립니다. 표준 UIA 상호작용
    ///   (Expand → 목록 항목 Select)이 그대로 성립합니다.
    /// </remarks>
    function  UIARole: TUIARole; override;

    /// <summary>
    ///   <c>cbsDropDownList</c> 면 이름이 같은 항목을 고른다(대소문자 무시). 그런 항목이 없으면
    ///   아무것도 바꾸지 않는다 — 목록에 없는 글이 칸에 들어가지 않는다.
    /// </summary>
    procedure UIASetValue(const AValue: string); override;

    /// <summary>고를 수 있는 값 — <see cref="Items"/> 를 그대로 낸다.</summary>
    /// <remarks>
    ///   주의: 위 <c>UIARole</c> 주석대로 <b>항목을 UIA 로는 내지 않는다</b>. 그래서 도구
    ///   스키마의 선택지는 이 길로만 얻을 수 있다 — 없으면 모델이 항목을 지어낸다.
    /// </remarks>
    function  AgentOptions: TArray<string>; override;

    /// <summary>드롭다운 목록을 펼칩니다.</summary>
    procedure ShowDropdown; override;
    /// <summary>가장 긴 항목이 잘리지 않는 목록 폭 — 글자·아이콘·좌우 여백·세로 스크롤바까지.</summary>
    /// <remarks>주의: 여러 칸(<c>DropDownColumns</c>)을 쓰는 목록은 칸 폭을 앱이 정하므로 0 을 돌려준다.</remarks>
    function DropdownContentWidth: Integer; override;

    /// <summary>
    ///   드롭다운을 닫습니다.
    ///   소멸 도중 클로저가 해제된 Self 를 참조하지 않도록 콜백을 먼저 nil 로 설정합니다.
    /// </summary>
    procedure CloseDropdown; override;
    function LeaveByKey: Boolean; override;
    /// <summary>고치기 전의 글과 항목으로 되돌린다. <see cref="TControl.UndoEdit"/> 참조.</summary>
    function UndoEdit: Boolean; override;
    /// <summary>목록이 열려 있으면 Enter 처럼 마친다(Alt+글자로 누른 단추). <see cref="TControl.FinishEdit"/> 참조.</summary>
    function FinishEdit: Boolean; override;
    procedure InsertText(const AStr: string); override;

    /// <summary>
    ///   타이핑 시 목록 자동 필터링
    /// </summary>
  published
    { Items(TStringList)는 세터가 있어야 스트리밍된다 — 디자이너에서 목록을 넣을 수 있게 한다. }
    /// <summary>항목 목록. <c>AddObject</c> 로 앱 객체를 함께 담아도 안전합니다. 대입하면 줄과 객체를 복사합니다.</summary>
    /// <remarks>
    ///   델파이처럼 <c>TStrings</c> 다 — <c>Combo.Items := Screen.Fonts</c> 가 된다. 실제 객체는 <see cref="TComboStrings"/>
    ///   다. 정렬은 목록이 아니라 콤보의 <see cref="Sorted"/> 로 켠다.
    /// </remarks>
    property Items: TStrings read GetItems write SetItems stored IsItemsStored;
    /// <summary>항목을 글자 순서로 둘지(기본 <c>False</c>). 켜면 있던 항목을 정렬하고, 뒤에 추가하는 항목도 제자리에 넣는다.</summary>
    /// <remarks>
    ///   고른 항목은 자리가 바뀌어도 그대로 골라져 있다. 대소문자는 가리지 않는다.
    ///   주의: <c>Items.Insert</c> 와 <c>Items[I] := …</c> 는 준 자리를 그대로 지킨다(델파이와 같다).
    /// </remarks>
    property Sorted: Boolean read GetSorted write SetSorted default False;
    /// <summary>선택된 항목의 인덱스. 목록에 없는 값이 들어 있으면 -1.</summary>
    /// <remarks>
    ///   대입하면 그 항목의 <b>이름</b>이 Text 가 됩니다. -1 이면 Text 를 비웁니다.
    ///   주의: <b>반드시 <c>Items</c> 뒤에 선언한다.</b> <c>.dfm</c> 은 published 선언 순서대로
    ///   쓰고 그 순서대로 읽으므로, 앞에 두면 <b>목록이 채워지기 전에</b> 인덱스가 들어가
    ///   조용히 -1 로 되돌아간다.
    ///   주의: <b>published 여야 한다</b> — <c>public</c> 이면 디자이너에서 고른 값이 저장되지
    ///   않는 정도가 아니라, <c>.dfm</c> 에 손으로 적으면 <b>폼을 띄우는 순간</b>
    ///   <c>EReadError: Property ItemIndex does not exist</c> 로 죽는다.
    /// </remarks>
    property ItemIndex: Integer read GetItemIndex write SetItemIndex stored IsItemIndexStored default -1;
    /// <summary>입력 방식. 기본 <c>cbsDropDown</c>(직접 입력 + 목록 선택).</summary>
    /// <remarks>
    ///   <c>cbsDropDownList</c> 면 타이핑·붙여넣기·삭제가 막히고 캐럿이 사라지며,
    ///   컨트롤 <b>어디를 눌러도</b> 목록이 열립니다. 위/아래 키로 항목을 옮깁니다.
    ///   목록에 없는 값을 받을 이유가 없는 칸(상태·분류 등)에 씁니다.
    /// </remarks>
    property Style: TComboStyle read FStyle write SetStyle default cbsDropDownList;
    /// <summary>항목 아이콘을 담은 이미지 목록.</summary>
    /// <remarks><see cref="AddItem"/> 의 <c>AImageIndex</c> 가 이 목록을 가리킵니다.</remarks>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>타이핑에 따라 목록을 걸러냅니다. <c>cbsDropDownList</c> 에서는 타이핑이
    ///   없으므로 의미가 없습니다.</summary>
    property AutoFilter: Boolean read FAutoFilter write FAutoFilter default True;
    /// <summary>항목을 저장값(코드)으로도 찾는다. 기본은 False.</summary>
    /// <remarks>
    ///   101 을 치면 저장값이 101 로 시작하는 항목이 목록에 남고, 101 을 다 치고 떠나면 그 항목이 골라진다.
    ///   저장값이 사람이 모르는 내부 번호인 콤보에서는 켜지 않는다.
    /// </remarks>
    property FindByValue: Boolean read FFindByValue write FFindByValue default False;
    /// <summary>
    ///   드롭다운을 <b>여러 칸</b>으로 나눠 그린다 — 한 줄에 하나씩 <b>컬럼 폭</b>(96DPI 논리 px)을
    ///   적는다. 비워 두면(기본) 한 칸으로 그린다.
    /// </summary>
    /// <remarks>
    ///   항목 이름을 <see cref="ColumnSeparator"/> 로 잘라 각 칸에 넣는다. 폭을 적지 않은
    ///   <b>마지막 조각</b>은 남은 자리를 전부 쓴다.
    ///   <para>주의: <see cref="OnDrawItem"/> 을 달아 두면 <b>그쪽이 이긴다</b> — 직접 그리기로
    ///   가져간 것을 우리가 덮어쓰지 않는다.</para>
    ///   <example>
    ///   <code>
    ///   Combo.DropDownColumns.Add('60');    // 코드 칸 60px
    ///   Combo.DropDownColumns.Add('');      // 명칭 칸 — 남은 자리 전부
    ///   Combo.Items.Add('U1'#9'김도현');
    ///   </code>
    ///   </example>
    /// </remarks>
    property DropDownColumns: TStringList read FDropDownColumns write SetDropDownColumns;
    /// <summary>다중 컬럼에서 항목 이름을 자를 문자. 기본 탭(<c>#9</c>).</summary>
    property ColumnSeparator: Char read FColumnSeparator write FColumnSeparator default #9;
    /// <summary>
    ///   드롭다운 최대 표시 항목 수
    /// </summary>
    property DropDownCount: Integer read FDropDownCount write FDropDownCount default 8;
    /// <summary>
    ///   드롭다운 목록 한 줄의 높이(96DPI 논리 px). 0(기본)이면 목록의 기본 높이입니다.
    /// </summary>
    property DropDownItemHeight: Integer read FDropDownItemHeight write SetDropDownItemHeight default 0;
    /// <summary>
    ///   항목을 글자가 아니라 <b>그림</b>으로 보여 줍니다(색 견본·선모양 등).
    /// </summary>
    /// <remarks>
    ///   켜면 닫힌 칸의 기본 텍스트를 그리지 않고 <see cref="OnDrawItem"/>(또는 파생의
    ///   <c>DrawComboItem</c>)이 그 자리를 채웁니다. 드롭다운 목록에는 이 값과 무관하게
    ///   같은 핸들러가 걸립니다 — 목록만 그림이고 칸은 글자인 상태를 만들지 않기 위해서다.
    /// </remarks>
    property OwnerDraw: Boolean read FOwnerDraw write SetOwnerDraw default False;
    /// <summary>
    ///   드롭다운 표시 직전 이벤트
    /// </summary>
    property OnDropDown: TComboDropDownEvent read FOnDropDown write FOnDropDown;
    property OnClick;
  end;

  [ComponentPlatforms(pfidWindows)]
  TComboBox = class(TCustomComboBox)
  published
    /// <summary>
    ///   드롭다운 목록과 닫힌 칸의 항목을 직접 그리는 핸들러(D2D). 델파이 타입의 이벤트는 <see cref="OnOwnerDrawItem"/> 이다.
    /// </summary>
    property OnDrawItem: TComboDrawItemEvent read FOnPaintItem write FOnPaintItem;
    /// <summary>
    ///   델파이의 <c>OnDrawItem</c> — <c>Style</c> 이 <c>csOwnerDrawFixed</c>·<c>csOwnerDrawVariable</c> 일 때 <c>Canvas</c> 에
    ///   그린다. <see cref="OnDrawItem"/> 이 그 항목을 그렸으면(<c>AHandled</c>) 나지 않는다.
    /// </summary>
    property OnOwnerDrawItem: TDrawItemEvent read FOnOwnerDrawItem write FOnOwnerDrawItem;
    property OnMeasureItem;
  end;

/// <summary>람다를 <see cref="TComboDropDownEvent"/>(<c>OnDropDown</c>) 로 바꾼다.</summary>
/// <param name="AOwner">람다를 쥔 어댑터의 주인 — 보통 콤보 자신. 주인이 해제될 때 람다도 풀린다.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TComboDropDownProc): TComboDropDownEvent; overload;

implementation

{$REGION 'uses'}
uses
  System.Hangul,
  System.Math,
  Vcl.InputStyle,
  Vcl.Style,
  Vcl.ControlEvents;   { MapEventCheckOwner }
{$ENDREGION}

const
  CB_ICON_SIZE = 16;   { 항목 아이콘 한 변(96DPI 논리값) — 목록의 것과 같은 크기 }
  CB_ICON_GAP  = 4;    { 아이콘과 글자 사이(96DPI 논리값) }
  { CB_SETITEMHEIGHT(-1): 칸의 높이는 글자 자리만이고 테두리와 여백은 Win32 가 더한다(위아래 셋씩) }
  FIELD_FRAME  = 6;

type
  { the device context as it is, Font, Brush and Pen not put on it }
  TDrawnCanvas = class(Vcl.Graphics.TCanvas);

  { 람다 하나를 쥐고 TComboDropDownEvent 로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TComboDropDownAdapter = class(TComponent)
  public
    Proc: TComboDropDownProc;
    procedure Invoke(Sender: TObject; AItems: TStrings);
  end;

  { one line of a combo box as TObjectJson.Apply reads it: the keys are those of a list box's TListItem }
  TComboLine = class(TCollectionItem)
  private
    FCaption: string;
    FEnabled: Boolean;
    FHasValue: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FValue: string;
    procedure SetValue(const AValue: string);
  public
    constructor Create(ACollection: TCollection); override;
    { the JSON had the key: without it the caption is the value }
    property HasValue: Boolean read FHasValue;
  published
    property Caption: string read FCaption write FCaption;
    property Value: string read FValue write SetValue;
    property IconName: string read FIconName write FIconName;
    property ImageIndex: Integer read FImageIndex write FImageIndex default -1;
    property Enabled: Boolean read FEnabled write FEnabled default True;
  end;

constructor TComboLine.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FEnabled := True;
  FImageIndex := -1;
end;

procedure TComboLine.SetValue(const AValue: string);
begin
  FValue := AValue;
  FHasValue := True;
end;

procedure TComboDropDownAdapter.Invoke(Sender: TObject; AItems: TStrings);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(Sender, AItems);
end;

function MapEvent(AOwner: TComponent; const AProc: TComboDropDownProc): TComboDropDownEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TComboDropDownAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

{$REGION 'TComboItemData'}
{$REGION 'TComboStrings'}
constructor TComboStrings.Create;
begin
  inherited Create;

  FPicked := -1;
  FOwnData := TDictionary<NativeUInt, Boolean>.Create;
end;

destructor TComboStrings.Destroy;
begin
  Clear;
  FOwnData.Free;

  inherited;
end;

function TComboStrings.Add(const AName: string): Integer;
begin
  Result := AddObject(AName, nil);
end;

function TComboStrings.AddObject(const AName: string; AObject: TObject): Integer;
begin
  if not FPlaceSorted then
    Exit(inherited AddObject(AName, AObject));

  { 같은 글자 뒤에 — 넣은 순서가 남는다 }
  Result := 0;
  var After := Count;
  while Result < After do
  begin
    var Middle := (Result + After) div 2;
    if DoCompareText(Strings[Middle], AName) <= 0 then
      Result := Middle + 1
    else
      After := Middle;
  end;
  InsertItem(Result, AName, AObject);
end;

function TComboStrings.AddOwnData(const AName: string; AData: TComboItemData): Integer;
begin
  Result := AddObject(AName, AData);

  if Assigned(AData) then
  begin
    FOwnData.AddOrSetValue(NativeUInt(AData), True);
  end;
end;

function TComboStrings.QueryInterface(constref AIid: TGUID; out AObject): HResult;
begin
  Result := if GetInterface(AIid, AObject) then S_OK else E_NOINTERFACE;
end;

function TComboStrings._AddRef: Integer;
begin
  Result := -1;
end;

function TComboStrings._Release: Integer;
begin
  Result := -1;
end;

function TComboStrings.SaveJsonLines(ALines: TJsonArray): Boolean;
begin
  Result := False;
  for var I := 0 to Count - 1 do
    if IsOwnData(Objects[I]) then
    begin
      var Data := TComboItemData(Objects[I]);
      if (Data.Value <> Strings[I]) or (Data.IconName <> '') or (Data.ImageIndex >= 0) or not Data.Enabled then
        Result := True;
    end;
  if not Result then
    Exit;

  for var I := 0 to Count - 1 do
  begin
    var Line := ALines.AddObject;
    Line.S['Caption'] := Strings[I];
    if not IsOwnData(Objects[I]) then
      Continue;
    var Data := TComboItemData(Objects[I]);
    Line.S['Value'] := Data.Value;
    if Data.IconName <> '' then
      Line.S['IconName'] := Data.IconName;
    if Data.ImageIndex >= 0 then
      Line.I['ImageIndex'] := Data.ImageIndex;
    if not Data.Enabled then
      Line.B['Enabled'] := False;
  end;
end;

function TComboStrings.CreateJsonLines: TCollection;
begin
  Result := TCollection.Create(TComboLine);
end;

procedure TComboStrings.AssignJsonLines(ALines: TCollection);
begin
  BeginUpdate;
  try
    Clear;
    for var I := 0 to ALines.Count - 1 do
    begin
      var Line := TComboLine(ALines.Items[I]);
      var Data := TComboItemData.Create(if Line.HasValue then Line.Value else Line.Caption, Line.ImageIndex, Line.IconName);
      Data.Enabled := Line.Enabled;
      AddOwnData(Line.Caption, Data);
    end;
  finally
    EndUpdate;
  end;
end;

function TComboStrings.IsOwnData(AObject: TObject): Boolean;
begin
  { 주의: is 를 쓰지 않는다 — Objects[] 에는 객체가 아닌 값(열거형 서수·TColor)이 실려 올 수
    있고, is 는 그것을 역참조해 죽는다. 포인터 값 조회는 무엇이 들어와도 안전하다. }
  Result := Assigned(AObject) and Assigned(FOwnData) and FOwnData.ContainsKey(NativeUInt(AObject));
end;

procedure TComboStrings.FreeOwnData(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= Count) then
  begin
    Exit;
  end;

  { 주의: 우리가 만든 부가 정보만 해제한다 — 앱이 넣은 객체는 앱 것이다. }
  var LObj := Objects[AIndex];
  if IsOwnData(LObj) then
  begin
    Objects[AIndex] := nil;
    FOwnData.Remove(NativeUInt(LObj));
    LObj.Free;
  end;
end;

procedure TComboStrings.Clear;
begin
  for var I := Count - 1 downto 0 do
  begin
    FreeOwnData(I);
  end;

  inherited;
end;

procedure TComboStrings.Delete(AIndex: Integer);
begin
  var Picked := (AIndex >= 0) and (AIndex = FPicked) and (AIndex < Count);
  var Text := if Picked then Strings[AIndex] else '';
  FreeOwnData(AIndex);

  inherited;

  if Picked then
  begin
    FPicked := -1;
    if Assigned(FOnPickedDeleted) then
      FOnPickedDeleted(Text);
  end
  else
  if FPicked > AIndex then
    Dec(FPicked);
end;

procedure TComboStrings.InsertItem(AIndex: Integer; const AName: string; AObject: TObject);
begin
  inherited InsertItem(AIndex, AName, AObject);
  if FPicked >= AIndex then
    Inc(FPicked);
end;

procedure TComboStrings.Exchange(AFirst, ASecond: Integer);
begin
  inherited Exchange(AFirst, ASecond);
  if FPicked = AFirst then
    FPicked := ASecond
  else
  if FPicked = ASecond then
    FPicked := AFirst;
end;

{ 주의: 조상은 Delete 하고 InsertObject 한다 — Delete 가 부가 정보를 해제하므로 해제한 객체를 다시 넣게 된다 }
procedure TComboStrings.Move(AFrom, ATo: Integer);
begin
  if AFrom = ATo then
    Exit;

  var Name := Strings[AFrom];
  var Data := Objects[AFrom];
  CheckIndex(ATo);

  var Picked := FPicked;
  BeginUpdate;
  try
    inherited Delete(AFrom);
    inherited InsertItem(ATo, Name, Data);
  finally
    EndUpdate;
  end;
  if Picked = AFrom then
    FPicked := ATo
  else
  begin
    if Picked > AFrom then
      Dec(Picked);
    if Picked >= ATo then
      Inc(Picked);
    FPicked := Picked;
  end;
end;

{ 고른 항목을 정렬한 뒤 다시 찾는다. 글과 딸린 객체가 모두 같은 항목끼리는 어느 것이든 같다 }
procedure TComboStrings.CustomSort(ACompare: TStringListSortCompare; ASortingAlgorithm: PSortingAlgorithm);
begin
  if (FPicked < 0) or (FPicked >= Count) then
  begin
    inherited CustomSort(ACompare, ASortingAlgorithm);
    Exit;
  end;

  var Name := Strings[FPicked];
  var Data := Objects[FPicked];
  inherited CustomSort(ACompare, ASortingAlgorithm);
  FPicked := -1;
  for var I := 0 to Count - 1 do
    if (Pointer(Objects[I]) = Pointer(Data)) and (Strings[I] = Name) then
    begin
      FPicked := I;
      Break;
    end;
end;
{$ENDREGION}

constructor TComboItemData.Create(const AValue: string; AImageIndex: Integer;
  const AIconName: string);
begin
  inherited Create;

  Value := AValue;
  ImageIndex := AImageIndex;
  IconName := AIconName;
  Enabled := True;
end;
{$ENDREGION}

{$REGION 'TComboBox'}
constructor TCustomComboBox.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 소유권은 목록이 스스로 가린다 — OwnsObjects 를 켜면 앱이 Objects[] 에 넣은
    객체까지 해제한다(TComboStrings 주석 참조). }
  FItems := TComboStrings.Create;
  FItems.FOnPickedDeleted := PickedDeleted;

  FImagesLink := TImageListLink.Create(Self);
  FAutoFilter := True;
  FDropDownColumns := TStringList.Create;
  FColumnSeparator := #9;
  FDropDownCount := 8;

  { 주의: 기본은 고르기 전용이다 — 이 컨트롤을 쓰는 곳이 압도적으로 그쪽이고(36곳),
    기본을 편집 가능으로 두면 그 전부가 <b>조용히</b> 자유 입력을 받게 된다. 목록에 없는
    값이 들어오면 SelectedValue 가 빈 문자열이 되므로 증상도 늦게 드러난다.
    직접 입력이 필요한 곳은 Style 을 명시한다. }
  FStyle := cbsDropDownList;

  { FListBox 생성 — DropdownControl 로 베이스에 등록. 소유권은 TComboBox 가 유지 }
  FListBox := TListBox.Create(nil);
  DropdownControl := FListBox;

  { 목록 항목 그리기를 <b>언제나</b> 우리 쪽으로 돌린다 — OwnerDraw 와 무관하다.
    핸들러가 없으면 ListDrawItem 이 AHandled 를 False 로 두고 돌아가 기본 렌더가 그대로 돈다. }
  FListBox.OnDrawItem := ListDrawItem;
end;

destructor TCustomComboBox.Destroy;
begin
  { 소멸자 진입 시 클로저가 freed Self 를 참조하지 않도록 콜백 먼저 해제 }
  if Assigned(FListBox) then
  begin
    FListBox.OnSelect := nil;
    FListBox.OnCancel := nil;
    FListBox.OnDrawItem := nil;
  end;

  { 베이스가 FDropdownControl(= FListBox) 을 참조하기 전에 먼저 nil 로 제거.
    베이스는 FDropdownControl 을 해제하지 않으므로 이중 해제 위험 없음 }
  DropdownControl := nil;

  FreeAndNil(FListBox);
  FreeAndNil(FItems);
  FreeAndNil(FDropDownColumns);
  FreeAndNil(FImagesLink);
  inherited;
end;

procedure TCustomComboBox.SetDropDownItemHeight(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  if AValue = FDropDownItemHeight then
    Exit;

  FDropDownItemHeight := AValue;

  { 목록의 ItemHeight 는 물리 px 이고 목록이 제 DPI 변화에 맞춰 스스로 환산한다 — 목록의 PPI 로 넣는다. }
  var LHeight := if AValue > 0 then AValue else TCustomListBox.DefaultItemHeight;
  FListBox.ItemHeight := MulDiv(LHeight, FListBox.CurrentPPI, 96);
end;

procedure TCustomComboBox.SetDropDownColumns(AValue: TStringList);
begin
  FDropDownColumns.Assign(AValue);
end;

{ DFM 스트리밍용 Items 세터 — Assign 으로 문자열 목록을 복사한다. }

function TCustomComboBox.GetItems: TStrings;
begin
  Result := FItems;
end;

procedure TCustomComboBox.SetItems(AValue: TStrings);
begin
  FItems.Assign(AValue);
end;

function TCustomComboBox.GetSorted: Boolean;
begin
  Result := FItems.FPlaceSorted;
end;

procedure TCustomComboBox.SetSorted(AValue: Boolean);
begin
  if FItems.FPlaceSorted = AValue then
    Exit;

  FItems.FPlaceSorted := AValue;
  if AValue then
    FItems.Sort;
end;

function TCustomComboBox.IsItemsStored: Boolean;
begin
  Result := True;
end;

function TCustomComboBox.IsItemIndexStored: Boolean;
begin
  Result := True;
end;

function TCustomComboBox.PicksOnly: Boolean;
begin
  Result := FStyle <> cbsDropDown;
end;

function TCustomComboBox.OwnerDrawStyle: Boolean;
begin
  Result := FStyle in [cbsOwnerDrawFixed, cbsOwnerDrawVariable];
end;

procedure TCustomComboBox.SetStyle(AValue: TComboStyle);
begin
  if FStyle = AValue then
  begin
    Exit;
  end;

  FStyle := AValue;
  { Windows 의 콤보처럼 가리키는 줄이 곧 odSelected 인 줄이다 }
  FListBox.HoverSelects := OwnerDrawStyle;

  { 캐럿·지우기 버튼이 이 값에 달려 있으므로 다시 그린다. }
  Invalidate;
end;

function TCustomComboBox.IsReadOnly: Boolean;
begin
  Result := inherited IsReadOnly or PicksOnly;
end;

function TCustomComboBox.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TCustomComboBox.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
  Invalidate;
end;

procedure TCustomComboBox.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  { 이미지 목록이 먼저 사라졌을 때 매달린 참조를 끊는 일은 링크가 안다 — 여기서
    직접 비교하면 링크의 규칙(다중 참조·설계시)과 갈라진다. }
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, Operation);
  end;
end;

function TCustomComboBox.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TCustomComboBox.GetItem(AIndex: Integer): TComboItemInfo;
begin
  Result.Name := '';
  Result.Value := '';
  Result.ImageIndex := -1;
  Result.IconName := '';

  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  Result.Name := FItems[AIndex];

  { 주의: 부가 정보가 없을 수 있다 — .dfm 으로 들어온 항목이나 앱이 Items.Add 로 직접 넣은
    항목은 문자열뿐이다. 그때는 값이 곧 이름이다(별도 값을 준 적이 없으므로). }
  if FItems.IsOwnData(FItems.Objects[AIndex]) then
  begin
    var LData := TComboItemData(FItems.Objects[AIndex]);
    Result.Value := LData.Value;
    Result.ImageIndex := LData.ImageIndex;
    Result.IconName := LData.IconName;
  end
  else
  begin
    Result.Value := Result.Name;
  end;
end;

function TCustomComboBox.GetItemEnabled(AIndex: Integer): Boolean;
begin
  { 주의: <b>모르면 「고를 수 있다」</b> — <c>.dfm</c> 이나 <c>Items.Add</c> 로 들어온 항목은
    부가 정보가 없다. 그것을 「못 고른다」로 보면 <b>기존 목록이 통째로 잠긴다</b>. }
  Result := True;

  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  if FItems.IsOwnData(FItems.Objects[AIndex]) then
  begin
    Result := TComboItemData(FItems.Objects[AIndex]).Enabled;
  end;
end;

procedure TCustomComboBox.SetItemEnabled(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  { 주의: 부가 정보가 없는 항목(문자열만)은 켜고 끌 자리가 없다. 조용히 지나간다 —
    여기서 예외를 내면 <c>.dfm</c> 으로 채운 콤보에 이 값을 쓰는 순간 죽는다. }
  if not FItems.IsOwnData(FItems.Objects[AIndex]) then
  begin
    Exit;
  end;

  var LData := TComboItemData(FItems.Objects[AIndex]);
  if LData.Enabled = AValue then
  begin
    Exit;
  end;

  LData.Enabled := AValue;

  { 목록은 열 때마다 다시 채우므로(<c>ShowDropdown</c>) 여기서 손댈 것이 없다. }
end;

function TCustomComboBox.AddItem(const AName, AValue: string): Integer;
begin
  Result := AddItem(AName, AValue, -1);
end;

function TCustomComboBox.AddItem(const AName, AValue: string; AImageIndex: Integer): Integer;
begin
  Result := FItems.AddOwnData(AName, TComboItemData.Create(AValue, AImageIndex));
end;

function TCustomComboBox.AddItem(const AName, AValue, AIconName: string): Integer;
begin
  Result := FItems.AddOwnData(AName, TComboItemData.Create(AValue, -1, AIconName));
end;

function TCustomComboBox.GetItemIndex: Integer;
begin
  Result := CurrentItemIndex;
end;

procedure TCustomComboBox.SetItemIndex(AValue: Integer);
begin
  if (AValue < 0) or (AValue >= FItems.Count) then
  begin
    FItems.FPicked := -1;
    Text := '';
    ShowPickedLine;

    Exit;
  end;

  FItems.FPicked := AValue;
  Text := FItems[AValue];
  ShowPickedLine;
end;

procedure TCustomComboBox.ShowPickedLine;
begin
  if not ListOpen or FFillingList then
  begin
    Exit;
  end;

  var LCurrent := CurrentItemIndex;
  var LShown := -1;
  for var LLine := 0 to High(FDropSource) do
  begin
    if (FDropSource[LLine] = LCurrent) and (LLine < FListBox.Items.Count) then
    begin
      LShown := LLine;
      Break;
    end;
  end;

  FListBox.SelectedIndex := LShown;
end;

{ ---- Win32 콤보의 메시지 ---- }

procedure TCustomComboBox.DefaultHandler(var AMessage);
begin
  if HandleComboMessage(Self, TMessage(AMessage)) then
    Exit;

  inherited DefaultHandler(AMessage);
  RefuseComboMessage(TMessage(AMessage));
end;

function TCustomComboBox.MessageItemCount: Integer;
begin
  Result := FItems.Count;
end;

function TCustomComboBox.MessageItemText(AIndex: Integer): string;
begin
  Result := FItems[AIndex];
end;

function TCustomComboBox.MessageItemsOwned: Boolean;
begin
  Result := True;
end;

function TCustomComboBox.AddMessageItem(const AText: string): Integer;
begin
  var LPicked := CurrentItemIndex;
  Result := FItems.Add(AText);
  { 정렬한 콤보는 고른 항목 앞에도 넣는다. 이름이 같은 항목이 둘이면 번호만이 답이다 }
  if (LPicked >= Result) and (LPicked >= 0) then
    FItems.FPicked := LPicked + 1;
end;

{ 고른 항목을 지우면 고른 것이 없다(CB_DELETESTRING) — 글이 남으면 없는 항목이 골라진 것처럼 보인다. 그 뒤에 다른 글을
  쳤으면 그 글은 사용자의 것이다 }
procedure TCustomComboBox.PickedDeleted(const AText: string);
begin
  if Text = AText then
    ItemIndex := -1;
end;

procedure TCustomComboBox.InsertMessageItem(AIndex: Integer; const AText: string);
begin
  var LPicked := CurrentItemIndex;
  FItems.Insert(AIndex, AText);
  if LPicked >= AIndex then
    FItems.FPicked := LPicked + 1;
end;

procedure TCustomComboBox.DeleteMessageItem(AIndex: Integer);
begin
  var LPicked := CurrentItemIndex;
  FItems.Delete(AIndex);
  if LPicked = AIndex then
    ItemIndex := -1
  else
  if LPicked > AIndex then
    FItems.FPicked := LPicked - 1;
end;

procedure TCustomComboBox.ClearMessageItems;
begin
  ClearItems;
end;

function TCustomComboBox.GetMessageItemData(AIndex: Integer): NativeInt;
begin
  var LObject := FItems.Objects[AIndex];
  Result := if FItems.IsOwnData(LObject) then TComboItemData(LObject).AppData else NativeInt(Pointer(LObject));
end;

procedure TCustomComboBox.SetMessageItemData(AIndex: Integer; AValue: NativeInt);
begin
  var LObject := FItems.Objects[AIndex];
  if FItems.IsOwnData(LObject) then
    TComboItemData(LObject).AppData := AValue
  else
    FItems.Objects[AIndex] := TObject(Pointer(AValue));
end;

function TCustomComboBox.GetMessageItemIndex: Integer;
begin
  Result := CurrentItemIndex;
end;

procedure TCustomComboBox.SetMessageItemIndex(AValue: Integer);
begin
  ItemIndex := AValue;
end;

function TCustomComboBox.HasEditField: Boolean;
begin
  Result := not PicksOnly;
end;

function TCustomComboBox.GetFieldHeight: Integer;
begin
  Result := Max(0, Height - FIELD_FRAME);
end;

procedure TCustomComboBox.SetFieldHeight(AValue: Integer);
begin
  Height := AValue + FIELD_FRAME;
end;

function TCustomComboBox.GetLineHeight(AIndex: Integer): Integer;
begin
  var LLogical := if FDropDownItemHeight > 0 then FDropDownItemHeight else TCustomListBox.DefaultItemHeight;
  if LinesVary and (AIndex >= 0) and (AIndex < FItems.Count) then
    MeasureItem(AIndex, LLogical);
  Result := MulDiv(LLogical, CurrentPPI, 96);
end;

procedure TCustomComboBox.SetLineHeight(AValue: Integer);
begin
  DropDownItemHeight := Max(1, MulDiv(AValue, 96, CurrentPPI));
end;

function TCustomComboBox.LinesVary: Boolean;
begin
  Result := FStyle = cbsOwnerDrawVariable;
end;

function TCustomComboBox.GetListWidth: Integer;
begin
  Result := if DropdownWidth > 0 then DropdownWidth else Width;
end;

procedure TCustomComboBox.SetListWidth(AValue: Integer);
begin
  { 콤보보다 좁은 목록은 없다 — 0(자동)이면 콤보의 폭부터다 }
  DropdownWidth := if AValue > Width then AValue else 0;
end;

function TCustomComboBox.DroppedRect: TRect;
begin
  var LPlace := ClientToScreen(Point(0, 0));
  var LHeight := Height + MulDiv(4, CurrentPPI, 96);
  for var I := 0 to Min(FItems.Count, FDropDownCount) - 1 do
    Inc(LHeight, GetLineHeight(I));
  Result := Rect(LPlace.X, LPlace.Y, LPlace.X + GetListWidth, LPlace.Y + LHeight);
end;

function TCustomComboBox.IsDropped: Boolean;
begin
  Result := IsDropdownOpen or IsDropdownOpening;
end;

procedure TCustomComboBox.DropList(AOpen: Boolean);
begin
  DroppedDown := AOpen;
end;

function TCustomComboBox.GetLinesShown: Integer;
begin
  Result := FDropDownCount;
end;

procedure TCustomComboBox.SetLinesShown(AValue: Integer);
begin
  FDropDownCount := AValue;
end;

function TCustomComboBox.GetSelectedName: string;
begin
  Result := Item[CurrentItemIndex].Name;
end;

function TCustomComboBox.GetSelectedValue: string;
begin
  Result := Item[CurrentItemIndex].Value;
end;

procedure TCustomComboBox.SetSelectedValue(const AValue: string);
begin
  { of items with the same value, the chosen one stays }
  if (CurrentItemIndex >= 0) and (GetSelectedValue = AValue) then
    Exit;

  if not SelectByValue(AValue) then
    ItemIndex := -1;
end;

procedure TCustomComboBox.ClearItems;
begin
  FItems.Clear;
  FItems.FPicked := -1;
  Text := '';
end;

function TCustomComboBox.SelectByValue(const AValue: string): Boolean;
begin
  var LIndex := FindItemValue(FItems.Count, AValue,
    function(AIndex: Integer; out AItemValue: string): Boolean
    begin
      AItemValue := Item[AIndex].Value;
      Result := True;
    end);

  Result := LIndex >= 0;
  if Result then
    ItemIndex := LIndex;
end;

function TCustomComboBox.IndexOfNullValue: Integer;
begin
  Result := FindItemValue(FItems.Count, '',
    function(AIndex: Integer; out AItemValue: string): Boolean
    begin
      Result := FItems.IsOwnData(FItems.Objects[AIndex]);
      if Result then
        AItemValue := TComboItemData(FItems.Objects[AIndex]).Value;
    end);
end;

procedure TCustomComboBox.LoadFromJson(const AJson, ANameKey, AValueKey, AIconKey: string);
begin
  ReplaceItems(ParseListItems(AJson, ANameKey, AValueKey, AIconKey));
end;

procedure TCustomComboBox.LoadFromJson(AItems: TJsonArray; const ANameKey, AValueKey, AIconKey: string);
begin
  ReplaceItems(ParseListItems(AItems, ANameKey, AValueKey, AIconKey));
end;

procedure TCustomComboBox.ReplaceItems(const AItems: TJsonListItems);
begin
  var OldIndex := CurrentItemIndex;
  var Old := Item[OldIndex];
  var KeepsText := (OldIndex < 0) or KeepsTextOnReload(OldIndex);

  FItems.FPicked := -1;
  FItems.BeginUpdate;
  try
    FItems.Clear;
    for var I := 0 to High(AItems) do
      AddItem(AItems[I].Caption, AItems[I].Value, AItems[I].IconName);
  finally
    FItems.EndUpdate;
  end;

  if OldIndex >= 0 then
  begin
    { looked for in the list itself: Sorted may have put the items elsewhere }
    var Reloaded := autofree TReloadedItems.Create;
    for var I := 0 to FItems.Count - 1 do
      Reloaded.Add(FItems[I], Item[I].Value);
    var Found := Reloaded.Find(Old.Name, Old.Value);

    if KeepsText then
    begin
      { of items with the same text, the one chosen before }
      if (Found >= 0) and (FItems[Found] = Text) then
        FItems.FPicked := Found;
    end
    else if Found >= 0 then
    begin
      FItems.FPicked := Found;
      if Text <> FItems[Found] then
        Text := FItems[Found];
    end
    else
      ItemIndex := -1;
  end;

  ItemsReloaded;
  Invalidate;

  { an open list shows the new items; while OnDropDown runs it is about to be filled anyway. OnDropDown is not raised:
    one that asks a server and loads the answer would ask again for ever }
  if ListOpen and not FFillingList then
  begin
    FFillingList := True;
    try
      if not PopulateList then
        CloseDropdown;
    finally
      FFillingList := False;
    end;
  end;
end;

function TCustomComboBox.KeepsTextOnReload(AItemIndex: Integer): Boolean;
begin
  Result := (FStyle = cbsDropDown) and (FItems.FPicked <> AItemIndex);
end;

procedure TCustomComboBox.ItemsReloaded;
begin
end;

function TCustomComboBox.FindItem(const AText: string; AStart: Integer): Integer;
begin
  Result := FindItemText(FItems.Count, AStart, AText, False,
    function(AIndex: Integer): string
    begin
      Result := FItems[AIndex];
    end);
end;

function TCustomComboBox.FindExact(const AText: string; AStart: Integer): Integer;
begin
  Result := FindItemText(FItems.Count, AStart, AText, True,
    function(AIndex: Integer): string
    begin
      Result := FItems[AIndex];
    end);
end;

function TCustomComboBox.SelectString(const AText: string): Boolean;
begin
  var LIndex := FindItem(AText);
  Result := LIndex >= 0;
  if Result then
  begin
    ItemIndex := LIndex;
  end;
end;

procedure TCustomComboBox.DeleteSelected;
begin
  var LIndex := ItemIndex;
  if LIndex >= 0 then
  begin
    FItems.Delete(LIndex);
    ItemIndex := -1;
  end;
end;

function TCustomComboBox.CurrentItemIndex: Integer;
begin
  // 고른 번호가 아직 맞으면(그 항목의 글자가 지금 글자와 같으면) 그것이 답이다 — 이름이 같은 항목을 가른다.
  if (FItems.FPicked >= 0) and (FItems.FPicked < FItems.Count) and (FItems[FItems.FPicked] = Text) then
  begin
    Exit(FItems.FPicked);
  end;

  Result := FItems.IndexOf(Text);
end;

procedure TCustomComboBox.StepItem(ADelta: Integer);
begin
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  { 주의: 목록에 없는 값이면(-1) 첫 항목부터 시작한다 — 아래 키를 눌렀는데 아무 일도
    일어나지 않는 상태를 만들지 않는다. }
  var LNew := CurrentItemIndex + ADelta;
  if CurrentItemIndex < 0 then
  begin
    LNew := 0;
  end;

  if (LNew < 0) or (LNew >= FItems.Count) then
  begin
    Exit;
  end;

  var LOld := Text;
  BeginUserChange;
  try
    FItems.FPicked := LNew;
    Text := FItems[LNew];
  finally
    EndUserChange;
  end;
  SelectAll;

  { 주의: 키보드(위/아래)·휠로 옮긴 것도 <b>값이 바뀐 것</b>이다 — 목록에서 고른 경로
    (ListSelect)와 같은 규칙으로 앱의 OnChange 를 낸다.
    콤보의 SetText 는 통지하지 않으므로(타이핑 경로만 DoChange 를 거친다) 이걸 빼면
    <b>칸에 보이는 값만 바뀌고 앱은 옛 값을 그대로 쓴다</b> — 예외도 로그도 없는
    조용한 불일치라 눈으로 보고도 지나친다(LumiCamera 소스 콤보에서 실측:
    휠 한 칸에 이름은 B 카메라로 바뀌는데 A 카메라가 계속 송출됐다). }
  if LOld <> Text then
  begin
    NotifyPicked;
  end;

  DoConfirm;
end;

{ 주의: <b>목록 전용에서는 선택 강조를 그리지 않는다.</b> 값을 바꿀 때마다 <c>SelectAll</c> 을
  하므로 그대로 두면 <b>고른 값이 늘 파랗게</b> 보인다 — 고칠 수 없는 칸에서 그것은
  「글자를 골라 놓았다」는 <b>거짓 신호</b>다. 편집 가능한 콤보는 그대로 둔다. }
function TCustomComboBox.ShowsSelectionBg: Boolean;
begin
  Result := not PicksOnly;
end;

function TCustomComboBox.SelectionFillsField: Boolean;
begin
  { 주의: <b>칸 전체를 칠하지 않는다</b>. 윈도우 목록 콤보처럼 「이 칸이 지금 대상이다」를
    <b>반전</b>으로 보이면 <b>너무 무겁다</b> — 포커스를 옮겼을 뿐인데 칸이 통째로 물들어 <b>고른 값보다
    칠이 먼저</b> 눈에 들어온다. 이 컨트롤은 이미 <b>테두리 강조</b>로 포커스를 알린다.

    주의: <b>베이스의 기능은 그대로 있다</b>(<c>TCustomEdit.SelectionFillsField</c>) — 켜면
      세로·오른쪽 끝·둥근 모서리까지 제대로 칠해진다. 다른 컨트롤이 필요해지면
      <c>True</c> 하나로 얻는다.
    주의: <b>「윈도우가 그렇게 한다」를 근거로 켜지 말 것.</b> 이 컨트롤의 색·둥근
      모서리·아이콘과 함께 놓으면 인상이 다르다 — <b>눈으로 보고</b> 정할 일이다. }
  Result := False;
end;

function TCustomComboBox.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  { 목록이 열려 있으면 목록이 굴러야 한다 — 뒤에 있는 콤보가 값을 바꾸면 안 된다. }
  if IsDropdownOpen or (not Focused) or ReadOnly or (not Enabled) then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  if FItems.Count = 0 then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  { 위로 굴리면(양수) 이전 항목 — 키보드 위/아래와 같은 방향이다. }
  if AWheelDelta > 0 then
  begin
    StepItem(-1);
  end
  else
  begin
    StepItem(1);
  end;

  { True 를 돌려 부모(스크롤 상자 등)로 넘기지 않는다 — 값을 바꾸면서 화면도 함께
    구르면 어느 쪽을 의도했는지 알 수 없다. }
  Result := True;
end;

function TCustomComboBox.ListOpen: Boolean;
begin
  Result := Assigned(FListBox) and IsDropdownOpen;
end;

function TCustomComboBox.EnterIsForOpenList: Boolean;
begin
  Result := ListOpen;
end;

procedure TCustomComboBox.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;
  if ListOpen and ((AMsg.CharCode = VK_RETURN) or (AMsg.CharCode = VK_ESCAPE)) then
    AMsg.Result := 1;
end;

procedure TCustomComboBox.KeyDown(var Key: Word; Shift: TShiftState);

  { the line AFrom + AStep on, past the lines not to be chosen (a separator, a heading, one turned off); -1 when
    none is left that way }
  function LineFrom(AFrom, AStep: Integer): Integer;
  begin
    Result := AFrom + AStep;
    while (Result >= 0) and (Result < FListBox.Items.Count) and (FListBox.Items[Result].IsSeparator or
      FListBox.Items[Result].IsGroupHeader or not FListBox.Items[Result].Enabled) do
      Inc(Result, AStep);
    if (Result < 0) or (Result >= FListBox.Items.Count) then
      Result := -1;
  end;

begin
  { F4, Alt+Down, Alt+Up: close the open list, taking the chosen line (Windows' combo) }
  if ListOpen and ((Key = VK_F4) or ((Key in [VK_DOWN, VK_UP]) and (ssAlt in Shift))) then
  begin
    Key := 0;
    TakeListByKey;

    Exit;
  end;

  { a read-only combo takes no key that changes the value or opens the list to pick one }
  if ReadOnly and (not ListOpen) and ((Key in [VK_UP, VK_DOWN, VK_F4]) or ((Key = VK_SPACE) and PicksOnly)) then
  begin
    Key := 0;

    Exit;
  end;

  { the list open: the keys move its chosen line and Enter picks it (Windows' combo: the value changes on Enter,
    not on each line passed - the list's own keys pick at once), Esc closes it }
  if ListOpen and not (ssAlt in Shift) then
    case Key of
      VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END:
        begin
          var Page := Max(1, FDropDownCount - 1);
          var Line := -1;
          case Key of
            VK_UP: Line := LineFrom(FListBox.SelectedIndex, -1);
            VK_DOWN: Line := LineFrom(FListBox.SelectedIndex, 1);
            VK_PRIOR: Line := LineFrom(Max(FListBox.SelectedIndex - Page, 0) + 1, -1);
            VK_NEXT: Line := LineFrom(Min(FListBox.SelectedIndex + Page, FListBox.Items.Count - 1) - 1, 1);
            VK_HOME: Line := LineFrom(-1, 1);
            VK_END: Line := LineFrom(FListBox.Items.Count, -1);
          end;
          if Line >= 0 then
          begin
            FListBox.SelectedIndex := Line;
            FLineMoved := True;
          end;
          Key := 0;

          Exit;
        end;
      VK_RETURN:
        begin
          Key := 0;
          TakeListByKey;

          Exit;
        end;
      VK_ESCAPE:
        begin
          Key := 0;
          ListCancel(FListBox);

          Exit;
        end;
    end;

  { Alt+Down / F4 — 어느 스타일에서나 목록을 연다(윈도우 콤보의 관용). }
  if ((Key in [VK_DOWN, VK_UP]) and (ssAlt in Shift)) or (Key = VK_F4) then
  begin
    Key := 0;
    ShowDropdown;

    Exit;
  end;

  { 편집 가능한 스타일도 위/아래로 항목을 옮긴다(윈도우 콤보와 같다) — 좌우·Home/End 는 칸의 캐럿 몫이다. }
  if (not PicksOnly) and (not (ssAlt in Shift)) and (Key in [VK_UP, VK_DOWN]) then
  begin
    if Key = VK_DOWN then
      StepItem(1)
    else
      StepItem(-1);

    Key := 0;

    Exit;
  end;

  if PicksOnly then
  begin
    { 타이핑이 없으므로 위/아래는 목록 이동에 쓴다(윈도우 콤보와 같다). }
    case Key of
      VK_DOWN:
        begin
          Key := 0;
          StepItem(1);

          Exit;
        end;
      VK_UP:
        begin
          Key := 0;
          StepItem(-1);

          Exit;
        end;
      VK_SPACE:
        begin
          Key := 0;
          ShowDropdown;

          Exit;
        end;
    end;
  end;

  inherited;
end;

procedure TCustomComboBox.KeyPress(var Key: Char);
begin
  { 편집 가능한 스타일은 타이핑이 곧 입력이다 — 건드리지 않는다. }
  if (not PicksOnly) or (Key < ' ') or (Count = 0) then
  begin
    inherited;

    Exit;
  end;

  TypeAhead(Key, True);

  { 우리가 소비했다 — 편집 칸으로 흘려보내지 않는다. }
  Key := #0;
end;

procedure TCustomComboBox.InsertText(const AStr: string);
begin
  { 입력기가 마친 한글 — 고르기 전용이면 글자 키와 같다 }
  if PicksOnly then
  begin
    if Focused then
    begin
      TypeAhead(AStr, True);
    end;

    Exit;
  end;

  inherited;
end;

function TCustomComboBox.ItemStartsWith(AIndex: Integer; const APrefix: string): Boolean;
begin
  var LName := Item[AIndex].Name;
  if SameText(Copy(LName, 1, Length(APrefix)), APrefix) then
  begin
    Exit(True);
  end;

  if FFindByValue and SameText(Copy(Item[AIndex].Value, 1, Length(APrefix)), APrefix) then
  begin
    Exit(True);
  end;

  { 초성 — ㅎㄱ 은 현금, 조합 중인 혀 도 현금 }
  Result := ContainsHangul(APrefix) and (Length(LName) >= Length(APrefix));
  for var I := 1 to Length(APrefix) do
  begin
    Result := Result and (HangulCharMatch(UpCase(LName[I]), UpCase(APrefix[I]), I = Length(APrefix)) <> hcmNone);
  end;
end;

procedure TCustomComboBox.TypeAhead(const ATyped: string; ADone: Boolean);
const
  { 이 시간(ms) 이 지나면 모아 둔 글자를 버린다 — 윈도우 탐색기·콤보의 관용값. }
  TYPEAHEAD_RESET_MS = 1000;
begin
  if ReadOnly or (Count = 0) or (ATyped = '') then
  begin
    Exit;
  end;

  var LNow := Winapi.Windows.GetTickCount;
  if (FTypeAhead <> '') and (LNow - FTypeAheadTick > TYPEAHEAD_RESET_MS) then
  begin
    FTypeAhead := '';
  end;

  FTypeAheadTick := LNow;

  var LPrefix := FTypeAhead + ATyped;
  var LStart := 0;

  { 주의: 같은 글자를 거듭 누르면 그 글자로 시작하는 항목을 <b>차례로 돈다</b> — 'ㅅ' 로 시작하는
    항목이 여럿일 때 첫 항목에만 머물면 나머지에 닿을 방법이 없다(윈도우 콤보와 같은 동작).
    코드로 찾는 콤보의 숫자는 돌지 않는다 — 11 은 1 이 둘이 아니라 코드 11 이다. }
  if ADone and (Length(FTypeAhead) = 1) and SameText(FTypeAhead, ATyped) and
    not (FFindByValue and CharInSet(ATyped[1], ['0'..'9'])) then
  begin
    LPrefix := ATyped;
    LStart := ItemIndex + 1;
  end;

  var LFound := -1;
  for var I := 0 to Count - 1 do
  begin
    var LIdx := (LStart + I) mod Count;
    if GetItemEnabled(LIdx) and ItemStartsWith(LIdx, LPrefix) then
    begin
      LFound := LIdx;

      Break;
    end;
  end;

  { 맞는 항목이 없으면 버퍼를 늘리지 않는다 — 오타 한 글자 때문에 이후 타이핑이 전부
    빗나가지 않게 한다. }
  if LFound < 0 then
  begin
    Exit;
  end;

  if ADone then
  begin
    FTypeAhead := LPrefix;
  end;

  { 글자 키로 옮긴 것도 값이 바뀐 것이다 — StepItem 과 같은 규칙으로 알린다(그 주의 참조).
    알리지 않으면 칸에 보이는 값만 바뀌고 앱은 옛 값을 쓴다. }
  var LOldText := Text;
  BeginUserChange;
  try
    ItemIndex := LFound;
  finally
    EndUserChange;
  end;

  if LOldText <> Text then
  begin
    NotifyPicked;
    DoConfirm;
  end;
end;

function TCustomComboBox.IndexOfTyped: Integer;
begin
  Result := -1;
  if not FFindByValue or PicksOnly or not Modified or (Text = '') then
  begin
    Exit;
  end;

  { 코드가 이름이기도 하거나 둘에 있으면 어느 것인지 모른다 — 친 대로 둔다 }
  for var I := 0 to Count - 1 do
  begin
    if SameText(Item[I].Name, Text) then
    begin
      Exit(-1);
    end;

    if SameText(Item[I].Value, Text) and GetItemEnabled(I) then
    begin
      if Result >= 0 then
      begin
        Exit(-1);
      end;

      Result := I;
    end;
  end;
end;

procedure TCustomComboBox.TakeTypedCode;
begin
  var LIndex := IndexOfTyped;
  if LIndex < 0 then
  begin
    Exit;
  end;

  BeginUserChange;
  try
    ItemIndex := LIndex;
  finally
    EndUserChange;
  end;

  NotifyPicked;
  DoConfirm;
end;

procedure TCustomComboBox.DoExit;
begin
  { OnExit 가 읽는 값에 들어 있도록 먼저 }
  if not (csDestroying in ComponentState) then
  begin
    TakeTypedCode;
  end;

  inherited;
end;

procedure TCustomComboBox.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 주의: 고르기 전용이면 <b>어디를 눌러도</b> 목록이 열린다 — 글자 위를 눌렀을 때 캐럿도
    안 서고 목록도 안 열리면 "죽은 칸"으로 보인다. 윈도우 콤보도 같다. }
  if (AButton = mbLeft) and PicksOnly and (not IsDropdownOpen) then
  begin
    if CanFocus and (not Focused) then
    begin
      SetFocus;
    end;

    ShowDropdown;

    Exit;
  end;

  inherited;
end;

procedure TCustomComboBox.SetMessageText(const AValue: string);
begin
  if PicksOnly then
  begin
    UIASetValue(AValue);

    Exit;
  end;

  if Text <> AValue then
  begin
    Text := AValue;
    NotifyPicked;
    Modified := False;
  end;
end;

procedure TCustomComboBox.NotifyPicked;
begin
  inherited DoChange;
end;

procedure TCustomComboBox.TextAssigned;
begin
end;

procedure TCustomComboBox.DoChange;
begin
  { 앱의 OnChange 를 먼저 살린다 — 우리 필터는 그 뒤의 부가 동작이다. }
  inherited;

  { 고르기 전용(cbsDropDownList)은 타이핑이 없으므로 필터가 성립하지 않는다. }
  if not (FAutoFilter and (FStyle = cbsDropDown) and Focused and (Text.Trim <> '')) then
  begin
    Exit;
  end;

  { 사용자 타이핑으로 여는 경우에만 필터 적용. 화살표/프로그램 오픈은 전체 목록을 유지한다 }
  FFilterOnShow := True;

  { 주의: 팝업이 이미 열려 있으면 <b>닫았다 다시 열지 않는다</b>.
    ShowDropdown 은 자체 모달 루프(TPopupControl.ShowAt → Application.HandleMessage)라
    글자마다 부르면 프레임이 중첩된다. 앞 프레임의 루프는 우리가 이 함수에서 반환해야
    비로소 풀리는데, 그 반환은 우리가 방금 연 루프가 끝나야 오므로 서로를 기다린다.
    한글 IME 조합처럼 한 글자 안에서 통지가 여러 번 오면 그대로 멈춘다
    ("맑으" 까지 입력하면 마비). 제자리 갱신이면 모달 프레임이 늘 하나뿐이다. }
  if IsDropdownOpen then
  begin
    try
      if not PopulateList then
      begin
        CloseDropdown;
      end;
    finally
      FFilterOnShow := False;
    end;

    Exit;
  end;

  { 닫혀 있을 때만 새로 연다 — 여기서만 모달 프레임이 하나 생긴다.
    ShowDropdown 도중 Self 가 파괴될 수 있으므로 finally 의 FFilterOnShow 쓰기를 가드한다. }
  var LNode: TAliveNode;
  BeginAliveGuard(LNode);
  try
    ShowDropdown;
  finally
    if EndAliveGuard(LNode) then
    begin
      FFilterOnShow := False;
    end;
  end;
end;

procedure TCustomComboBox.DoCompositionChange;
begin
  inherited;   { 앱이 지정한 OnCompositionChange 도 살린다 }

  if PicksOnly and Focused and (Composition <> '') then
  begin
    TypeAhead(Composition, False);

    Exit;
  end;

  { 조합 중에는 <b>열려 있을 때만</b> 제자리 갱신한다. 조합 도중 팝업을 새로 열면
    모달 루프가 IME 조합 위에 얹혀 조작이 막힌다(B7 과 같은 함정). }
  if FAutoFilter and Focused and IsDropdownOpen then
  begin
    FFilterOnShow := True;
    try
      if not PopulateList then
      begin
        CloseDropdown;
      end;
    finally
      FFilterOnShow := False;
    end;
  end;
end;

procedure TCustomComboBox.InitDropItem(AItem: TListItem; AIndex: Integer);
begin
  // 기본 no-op. 서브클래스가 override.
end;

procedure TCustomComboBox.DrawComboItem(AD2D: TD2DCanvas; AIndex: Integer;
  const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean);
begin
  { 다중 컬럼 — 항목 이름을 구분자로 잘라 컬럼 폭만큼 띄워 그린다.
    주의: 코드+명칭처럼 두 조각을 나란히 보여 주는 조회 UI 의 기본형이다. 앱이 OnDrawItem 을
    직접 달았으면 그쪽이 이긴다(아래에서 먼저 호출하지 않고, 여기서 그린 뒤 넘긴다). }
  if (FDropDownColumns.Count > 0) and not OwnerDrawStyle and not Assigned(FOnPaintItem) and
    (AIndex >= 0) and (AIndex < FItems.Count) then
  begin
    { 주의: <c>FItems</c> 는 <c>TStringList</c> 라 인덱싱하면 <b>문자열</b>이 나온다 — 이름·값·아이콘을
      묶어 보는 것은 <c>Item[]</c> 프로퍼티다. }
    var LParts := Item[AIndex].Name.Split([FColumnSeparator]);
    var LX := ARect.Left + MulDiv(CB_ICON_GAP, CurrentPPI, 96);

    { 색은 컨트롤 폰트를 따른다 — 이 유닛은 테마 토큰을 직접 읽지 않는다(목록 렌더가
      선택 배경을 이미 칠해 두므로 글자색만 있으면 된다). }
    var LColor := Font.Color;

    for var I := 0 to High(LParts) do
    begin
      if LX >= ARect.Right then
      begin
        Break;
      end;

      { 폭을 지정하지 않은 뒤쪽 조각은 남은 자리를 전부 쓴다. }
      var LRight := ARect.Right;
      if I < FDropDownColumns.Count then
      begin
        var LW := StrToIntDef(FDropDownColumns[I], 0);
        if LW > 0 then
        begin
          LRight := LX + MulDiv(LW, CurrentPPI, 96);
          if LRight > ARect.Right then
          begin
            LRight := ARect.Right;
          end;
        end;
      end;

      AD2D.DrawTextRect(Rect(LX, ARect.Top, LRight, ARect.Bottom), LParts[I],
        taLeftJustify, LColor, 1.0, 0, True);

      LX := LRight + MulDiv(CB_ICON_GAP, CurrentPPI, 96);
    end;

    AHandled := True;

    Exit;
  end;

  if Assigned(FOnPaintItem) then
  begin
    FOnPaintItem(Self, AD2D, AIndex, ARect, ASelected, AHover, AHandled);
  end;
end;

procedure TCustomComboBox.ListDrawItem(ASender: TObject; AD2D: TD2DCanvas;
  AIndex: Integer; const ARect: TRect; ASelected, AHover: Boolean;
  var AHandled: Boolean);
begin
  { 목록의 인덱스는 <b>필터가 걸린 목록</b> 기준이다. 원본 FItems 인덱스로 되돌려 넘긴다 —
    파생 클래스는 자기 값 배열을 원본 인덱스로 들고 있다. }
  var LSource := AIndex;
  if (FListBox <> nil) and (AIndex >= 0) and (AIndex < FListBox.Items.Count) then
  begin
    if AIndex < Length(FDropSource) then
    begin
      LSource := FDropSource[AIndex];
    end
    else
    begin
      var LFound := FItems.IndexOf(FListBox.Items[AIndex].Caption);
      if LFound >= 0 then
      begin
        LSource := LFound;
      end;
    end;
  end;

  DrawComboItem(AD2D, LSource, ARect, ASelected, AHover, AHandled);
  if AHandled or not OwnerDrawStyle then
  begin
    Exit;
  end;

  var LState: TOwnerDrawState := [];
  if ASelected then
  begin
    LState := [odSelected, odFocused];
  end;

  if not GetItemEnabled(LSource) then
  begin
    Include(LState, odDisabled);
  end;

  PaintOwnerItem(AD2D, LSource, ARect, LState);
  AHandled := True;
end;

procedure TCustomComboBox.PaintOwnerItem(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect; AState: TOwnerDrawState);
begin
  var LTarget := AD2D.CurrentTarget;
  if (LTarget = nil) or ARect.IsEmpty then
  begin
    Exit;
  end;

  { 그릴 자리를 모니터의 화소로: 비트맵은 그 화소 하나에 점 하나라 배율이 있어도 늘어나지 않는다 }
  var LMatrix: TD2D1Matrix3x2F;
  LTarget.GetTransform(LMatrix);
  var LDpiX, LDpiY: Single;
  LTarget.GetDpi(LDpiX, LDpiY);
  var LScaleX := LMatrix.m11 * LDpiX / 96;
  var LScaleY := LMatrix.m22 * LDpiY / 96;
  if (LScaleX <= 0) or (LScaleY <= 0) then
  begin
    Exit;
  end;

  var LMoveX := LMatrix.dx * LDpiX / 96;
  var LMoveY := LMatrix.dy * LDpiY / 96;
  var LPixels := Rect(Round(ARect.Left * LScaleX + LMoveX), Round(ARect.Top * LScaleY + LMoveY),
    Round(ARect.Right * LScaleX + LMoveX), Round(ARect.Bottom * LScaleY + LMoveY));
  if LPixels.IsEmpty then
  begin
    Exit;
  end;

  var LInfo := Default(TBitmapInfo);
  LInfo.bmiHeader.biSize := SizeOf(LInfo.bmiHeader);
  LInfo.bmiHeader.biWidth := LPixels.Width;
  LInfo.bmiHeader.biHeight := -LPixels.Height;
  LInfo.bmiHeader.biPlanes := 1;
  LInfo.bmiHeader.biBitCount := 32;
  LInfo.bmiHeader.biCompression := BI_RGB;
  var LBits: Pointer := nil;
  var LDib := CreateDIBSection(0, LInfo, DIB_RGB_COLORS, LBits, 0, 0);
  if LDib = 0 then
  begin
    Exit;
  end;

  var LMemory := CreateCompatibleDC(0);
  var LOldBitmap := SelectObject(LMemory, LDib);
  try
    { 핸들러는 ARect 의 좌표로 그린다 — 배율과 자리는 DC 의 변환이 맡는다 }
    SetGraphicsMode(LMemory, GM_ADVANCED);
    var LWorld := Default(TXForm);
    LWorld.eM11 := LScaleX;
    LWorld.eM22 := LScaleY;
    LWorld.eDx := LMoveX - LPixels.Left;
    LWorld.eDy := LMoveY - LPixels.Top;
    SetWorldTransform(LMemory, LWorld);

    var LStyle := ResolvedStyle(ssNormal);
    ApplyOwnColors(ssNormal, LStyle);
    var LVisual := ResolveInputVisual(InputStateOf(Enabled, False, False), False);
    var LBack: TColor;
    if not ResolveStyleColor(LStyle.Bg, LVisual.BgColor, LBack) then
    begin
      LBack := clWindow;
    end;

    var LFore: TColor;
    if not ResolveStyleColor(LStyle.Fg, LVisual.TextColor, LFore) then
    begin
      LFore := clWindowText;
    end;

    var LCanvas := Canvas;
    var LOldHandle := TDrawnCanvas(LCanvas).DeviceContext;
    LCanvas.Handle := LMemory;
    try
      LCanvas.Font := Font;
      LCanvas.Font.Color := LFore;
      LCanvas.Brush.Style := bsSolid;
      LCanvas.Brush.Color := LBack;
      { 핸들러가 다 칠하지 않아도 남는 자리가 검지 않게 }
      LCanvas.FillRect(ARect);

      if (AIndex >= 0) and (AIndex < Count) then
      begin
        if odSelected in AState then
        begin
          LCanvas.Brush.Color := clHighlight;
          LCanvas.Font.Color := clHighlightText;
        end;

        DrawItem(AIndex, ARect, AState);
      end;

      if odFocused in AState then
      begin
        { 핸들러가 바꾼 색으로 점선이 달라지지 않게(XOR) }
        SetTextColor(LMemory, 0);
        SetBkColor(LMemory, $FFFFFF);
        Winapi.Windows.DrawFocusRect(LMemory, ARect);
      end;
    finally
      LCanvas.Handle := LOldHandle;
    end;

    GdiFlush;
    var LProps := Default(TD2D1BitmapProperties);
    { GDI 는 알파를 0 으로 남긴다 }
    LProps.pixelFormat := D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_IGNORE);
    LProps.dpiX := 96;
    LProps.dpiY := 96;
    var LSize := Default(TD2D1SizeU);
    LSize.width := LPixels.Width;
    LSize.height := LPixels.Height;
    var LBitmap: ID2D1Bitmap := nil;
    if Succeeded(LTarget.CreateBitmap(LSize, LBits, LPixels.Width * 4, LProps, LBitmap)) then
    begin
      var LPlace := Default(TD2D1RectF);
      LPlace.left := (LPixels.Left - LMoveX) / LScaleX;
      LPlace.top := (LPixels.Top - LMoveY) / LScaleY;
      LPlace.right := (LPixels.Right - LMoveX) / LScaleX;
      LPlace.bottom := (LPixels.Bottom - LMoveY) / LScaleY;
      LTarget.DrawBitmap(LBitmap, @LPlace, 1.0, D2D1_BITMAP_INTERPOLATION_MODE_NEAREST_NEIGHBOR, nil);
    end;
  finally
    SelectObject(LMemory, LOldBitmap);
    DeleteDC(LMemory);
    DeleteObject(LDib);
  end;
end;

procedure TCustomComboBox.DrawItem(AIndex: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  if Assigned(FOnOwnerDrawItem) then
  begin
    FOnOwnerDrawItem(Self, AIndex, ARect, AState);
    Exit;
  end;

  Canvas.FillRect(ARect);
  if (AIndex >= 0) and (AIndex < Count) then
  begin
    Canvas.TextOut(ARect.Left + 2, ARect.Top, FItems[AIndex]);
  end;
end;

procedure TCustomComboBox.MeasureItem(AIndex: Integer; var AHeight: Integer);
begin
  if Assigned(FOnMeasureItem) then
  begin
    FOnMeasureItem(Self, AIndex, AHeight);
  end;
end;

procedure TCustomComboBox.DropDown;
begin
  if Assigned(FOnDropDown) then
  begin
    FOnDropDown(Self, FItems);
  end;
end;

procedure TCustomComboBox.AdjustDropDown;
begin
  { 여백 4px. 줄마다 높이가 다를 수 있다 }
  var LHeight := 4;
  for var I := 0 to Min(FListBox.Items.Count, FDropDownCount) - 1 do
  begin
    var LItem := FListBox.Items[I];
    Inc(LHeight, if LItem.Height > 0 then LItem.Height else FListBox.ItemHeight);
  end;

  SetDropdownHeight(LHeight);
end;

function TCustomComboBox.SelectedIcon: TSvgIcon;
begin
  Result := nil;

  { 주의: FItems 는 inherited Create 가 끝난 뒤에 만들어진다 — 베이스 생성자가 레이아웃을
    건드리면 이 함수가 그보다 먼저 불린다(GetEditContentRect override 경유).
    그때 FItems 는 아직 nil 이다. }
  if FItems = nil then
  begin
    Exit;
  end;

  if (ItemIndex < 0) or (ItemIndex >= Count) then
  begin
    Exit;
  end;

  var LInfo := Item[ItemIndex];
  Result := ItemIcon(Images, LInfo.ImageIndex, LInfo.IconName);
end;

function TCustomComboBox.GetEditContentRect: TRect;
begin
  Result := inherited;

  { Assigned() 는 변수를 받는다 — 함수 결과는 지역에 받아 판정한다. }
  var LIcon := SelectedIcon;
  if LIcon <> nil then
  begin
    Inc(Result.Left, MulDiv(CB_ICON_SIZE + CB_ICON_GAP, CurrentPPI, 96));
  end;
end;

function TCustomComboBox.PaintsText: Boolean;
begin
  Result := not (FOwnerDraw or OwnerDrawStyle);
end;

procedure TCustomComboBox.PaintOverlay(AD2D: TD2DCanvas);
begin
  { 베이스가 드롭다운 버튼을 그린다 — 칸 <b>내용</b>만 우리가 대신 그린다. }
  inherited PaintOverlay(AD2D);

  { 고른 항목의 아이콘 — 닫힌 상태에서도 보여야 한다. VCL 시절에는 이것 하나 때문에
    OnDrawItem 을 붙이고 목록·칸 두 경우를 손수 갈라 그려야 했다. }
  var LIcon := SelectedIcon;
  if Assigned(LIcon) then
  begin
    var LSize := MulDiv(CB_ICON_SIZE, CurrentPPI, 96);
    var LRect := inherited GetEditContentRect;
    LIcon.Draw(AD2D, LRect.Left, LRect.Top + (LRect.Height - LSize) div 2, LSize, Font.Color);
  end;

  if not (FOwnerDraw or OwnerDrawStyle) then
  begin
    Exit;
  end;

  var LHandled := False;
  DrawComboItem(AD2D, ItemIndex, GetEditContentRect, False, False, LHandled);
  if LHandled or not OwnerDrawStyle then
  begin
    Exit;
  end;

  var LState: TOwnerDrawState := [odComboBoxEdit];
  if not Enabled then
  begin
    Include(LState, odDisabled);
  end
  else
  if Focused and not IsDropdownOpen then
  begin
    LState := LState + [odSelected, odFocused];
  end;

  { Windows 처럼 테두리에서 세 화소 안쪽부터 단추 앞까지. 다른 컨트롤 안에 든 칸은 테두리가 없다 }
  var LInset := if Standalone then 3 else 1;
  PaintOwnerItem(AD2D, ItemIndex, Rect(LInset, LInset, SelectionRightEdge - LInset, Height - LInset), LState);
end;

procedure TCustomComboBox.SetOwnerDraw(AValue: Boolean);
begin
  if FOwnerDraw = AValue then
  begin
    Exit;
  end;

  FOwnerDraw := AValue;
  Invalidate;
end;

procedure TCustomComboBox.DoConfirm;
begin
  // 기본 no-op. 서브클래스가 override.
end;

procedure TCustomComboBox.DoListPicked;
begin
  // 기본 no-op. 서브클래스가 override.
end;

function TCustomComboBox.UIARole: TUIARole;
begin
  Result := urComboBox;
end;

procedure TCustomComboBox.UIASetValue(const AValue: string);
begin
  if not PicksOnly then
  begin
    inherited;

    Exit;
  end;

  for var I := 0 to Count - 1 do
  begin
    if SameText(Item[I].Name, AValue) then
    begin
      { 글자 키로 고른 것과 같은 규칙으로 알린다(KeyPress 의 주의 참조). }
      if I <> ItemIndex then
      begin
        ItemIndex := I;
        NotifyPicked;
        DoConfirm;
      end;

      Exit;
    end;
  end;
end;

function TCustomComboBox.AgentOptions: TArray<string>;
begin
  Result := FItems.ToStringArray;
end;

function TCustomComboBox.PopulateList(AOpening: Boolean): Boolean;
begin
  Result := False;

  { OnDropDown 에서 Items 동적 갱신 }
  if (AOpening or Assigned(FOnDropDown)) and not FFillingList then
  begin
    FFillingList := True;
    try
      if AOpening then
        DropDown
      else
        FOnDropDown(Self, FItems);
    finally
      FFillingList := False;
    end;
  end;

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  FListBox.Clear;
  FDropSource := nil;
  FListBox.Images := GetImages;

  { 필터링 — FFilterOnShow(타이핑으로 열 때)일 때만 적용. 화살표/프로그램 오픈은 전체 목록 표시 }
  { 주의: 조합 중 글자까지 포함해 거른다 — Text 만 보면 한글이 확정돼야 목록이 좁혀진다. }
  var LFilter := TextWithComposition.Trim.ToLower;
  for var I := 0 to FItems.Count - 1 do
  begin
    if FAutoFilter and FFilterOnShow and (LFilter <> '') then
    begin
      if not FItems[I].ToLower.Contains(LFilter) and not (ContainsHangul(LFilter) and HangulMatch(FItems[I], LFilter)) and
        not (FFindByValue and Item[I].Value.ToLower.StartsWith(LFilter)) then
      begin
        Continue;
      end;
    end;

    var LListItem := FListBox.Add(FItems[I]);
    FDropSource := FDropSource + [I];

    { 값·아이콘을 목록 항목에 실어 준다. InitDropItem 보다 <b>먼저</b> 해야 파생이
      필요하면 덮어쓸 수 있다. }
    var LInfo := Item[I];
    LListItem.Value := LInfo.Value;
    LListItem.ImageIndex := LInfo.ImageIndex;
    LListItem.IconName := LInfo.IconName;
    LListItem.Enabled := GetItemEnabled(I);

    if FStyle = cbsOwnerDrawVariable then
    begin
      var LHeight := FListBox.ItemHeight;
      MeasureItem(I, LHeight);
      LListItem.Height := Max(1, LHeight);
    end;

    InitDropItem(LListItem, I);
  end;

  if FListBox.Items.Count = 0 then
  begin
    Exit;
  end;

  AdjustDropDown;

  { the current value's line shown chosen (Windows' combo): the arrow keys go on from it }
  FListBox.SelectedIndex := -1;
  FLineMoved := False;
  var LCurrent := CurrentItemIndex;
  for var LLine := 0 to High(FDropSource) do
    if (FDropSource[LLine] = LCurrent) and (LLine < FListBox.Items.Count) then
    begin
      FListBox.SelectedIndex := LLine;
      Break;
    end;
  Result := True;
end;

procedure TCustomComboBox.ListSelect(ASender: TObject; AIndex: Integer);
begin
  if (FListBox = nil) or (AIndex < 0) or (AIndex >= FListBox.Items.Count) then
  begin
    Exit;
  end;

  var LOld := Text;
  var LOldIndex := CurrentItemIndex;

  BeginUserChange;
  try
    // 걸러진 목록의 줄 번호를 원본 항목 번호로 바꿔 적어 둔다(이름이 같은 항목을 가르는 열쇠).
    if AIndex < Length(FDropSource) then
    begin
      FItems.FPicked := FDropSource[AIndex];
    end
    else
    begin
      FItems.FPicked := -1;
    end;

    Text := FListBox.Items[AIndex].Caption;
  finally
    EndUserChange;
  end;
  CloseDropdown;
  if CanFocus then
  begin
    SetFocus;
  end;
  SelStart := Length(Text);

  { 주의: 목록에서 고른 것도 <b>값이 바뀐 것</b>이다 — 앱의 OnChange 를 여기서 낸다.
    콤보의 SetText 는 통지하지 않으므로(타이핑 경로만 DoChange 를 거친다), 이걸 빼면
    "콤보에서 골랐는데 아무 일도 일어나지 않는" 상태가 된다. }
  // 글자가 같아도 다른 항목을 골랐으면 값이 바뀐 것이다.
  if (LOld <> Text) or (LOldIndex <> CurrentItemIndex) then
  begin
    NotifyPicked;
  end;

  { 선택 확정 통지 — 타이핑 중에는 호출되지 않고, 목록에서 값을 고른 시점에만 호출된다 }
  DoConfirm;
  DoListPicked;
end;

procedure TCustomComboBox.TakeListByKey;
begin
  var LLine := FListBox.SelectedIndex;
  if (LLine >= 0) and (LLine < FListBox.Items.Count) and
    (PicksOnly or FLineMoved or (FListBox.Items[LLine].Caption = Text)) then
  begin
    ListSelect(FListBox, LLine);
  end
  else
  begin
    ListCancel(FListBox);
    TakeTypedCode;
  end;
end;

function TCustomComboBox.LeaveByKey: Boolean;
begin
  if ListOpen then
  begin
    TakeListByKey;
  end;

  Result := inherited LeaveByKey;
end;

procedure TCustomComboBox.RememberBefore;
begin
  if not BeforeKept then
  begin
    FBeforeIndex := CurrentItemIndex;
  end;

  inherited;
end;

function TCustomComboBox.UndoEdit: Boolean;
begin
  if not BeforeKept or ReadOnly or ((Text = BeforeText) and (CurrentItemIndex = FBeforeIndex)) then
  begin
    Exit(False);
  end;

  Result := True;
  BeginUserChange;
  try
    FItems.FPicked := FBeforeIndex;
    Text := BeforeText;
  finally
    EndUserChange;
  end;
  SelectAll;
  NotifyPicked;
  DoConfirm;
end;

function TCustomComboBox.FinishEdit: Boolean;
begin
  if ListOpen then
  begin
    LeaveByKey;
  end;

  TakeTypedCode;
  Result := inherited FinishEdit;
end;

procedure TCustomComboBox.ListCancel(ASender: TObject);
begin
  CloseDropdown;
  if CanFocus then
  begin
    SetFocus;
  end;
end;

procedure TCustomComboBox.ShowDropdown;
begin
  if not PopulateList(True) then
  begin
    CloseDropdown;
    Exit;
  end;

  { 고르면 에디트에 반영하고 닫는다. ESC 면 닫고 포커스를 돌려준다. 닫을 때(CloseDropdown) 다시 떼어 낸다. }
  FListBox.OnSelect := ListSelect;
  FListBox.OnCancel := ListCancel;

  { 베이스 ShowDropdown 호출 — FListBox 를 팝업에 호스팅하고 모달 루프 실행 }
  inherited ShowDropdown;
end;

function TCustomComboBox.DropdownContentWidth: Integer;
begin
  Result := 0;

  if (FItems.Count = 0) or (FDropDownColumns.Count > 0) then
  begin
    Exit;
  end;

  var LHasIcon := False;
  var LMax := 0;

  { 주의: 잰 값을 지역변수에 담고 나서 잠금을 놓는다 — MeasureBegin 의 계약. }
  var LMeasure := MeasureBegin(CurrentPPI);
  try
    LMeasure.SetFont(Font.Name, Font.Size, False, False);

    for var I := 0 to FItems.Count - 1 do
    begin
      var LW := LMeasure.TextWidth(FItems[I]);
      if LW > LMax then
      begin
        LMax := LW;
      end;

      if (Item[I].IconName <> '') or (Item[I].ImageIndex >= 0) then
      begin
        LHasIcon := True;
      end;
    end;
  finally
    MeasureEnd;
  end;

  { 좌우 여백(목록 항목의 글자 들여쓰기 + 오른쪽 여유)과 팝업 테두리. }
  Result := LMax + MulDiv(28, CurrentPPI, 96);

  if LHasIcon then
  begin
    Inc(Result, MulDiv(CB_ICON_SIZE + CB_ICON_GAP + 6, CurrentPPI, 96));
  end;

  { 한 번에 다 못 보이면 세로 스크롤바가 글자 자리를 먹는다. }
  if FItems.Count > FDropDownCount then
  begin
    Inc(Result, GetSystemMetricsForDpi(SM_CXVSCROLL, CurrentPPI));
  end;
end;

procedure TCustomComboBox.CloseDropdown;
begin
  { 팝업 닫기 전 클로저 콜백 해제 — 팝업 닫히는 도중 fired Self 접근 방지 }
  if Assigned(FListBox) then
  begin
    FListBox.OnSelect := nil;
    FListBox.OnCancel := nil;
  end;

  inherited CloseDropdown;
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TComboBox]);

end.
