/// <summary>
///   D2D 기반 리스트박스 컨트롤. 드롭다운 등에서 사용합니다.
/// </summary>
unit Vcl.ListBox;

interface

{$REGION 'uses'}
uses
  Vcl.EditTarget,
  System.UITypes,
  System.Math,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Json,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.StdCtrls,           { TListBoxStyle }
  Vcl.Direct2D,
  Vcl.Canvas,          { TCanvasBase — IPrintable.PrintPage 의 캔버스 }
  Vcl.Glyphs,          { TCheckGlyphState — 머리글 전체선택 상자의 3-상태 }
  Vcl.Printers,           { IPrintable — 인쇄 계약 }
  Vcl.ImgList,
  Vcl.ScrollControl,
  Vcl.ItemMessages,       { Win32 목록의 메시지(LB_GETCURSEL …) }
  Vcl.ItemSearch,
  Vcl.ItemsJson,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  { Delphi's Vcl.StdCtrls.TListBoxStyle, here too: a unit with a list has this unit and not always that one }
  TListBoxStyle = Vcl.StdCtrls.TListBoxStyle;

const
  lbStandard = Vcl.StdCtrls.lbStandard;
  lbOwnerDrawFixed = Vcl.StdCtrls.lbOwnerDrawFixed;
  lbOwnerDrawVariable = Vcl.StdCtrls.lbOwnerDrawVariable;
  lbVirtual = Vcl.StdCtrls.lbVirtual;
  lbVirtualOwnerDraw = Vcl.StdCtrls.lbVirtualOwnerDraw;

type
  /// <summary>델파이 가상 목록의 <c>OnData</c> — <c>Index</c> 번째 줄의 글자를 <c>Data</c> 에 넣는다.</summary>
  TLBGetDataEvent = procedure(Control: TWinControl; Index: Integer; var Data: string) of object;
  /// <summary>델파이 가상 목록의 <c>OnDataObject</c> — <c>Strings.Objects[Index]</c> 로 줄 객체를 넣는다.</summary>
  TLBGetDataObjectEvent = procedure(Control: TWinControl; Index: Integer; var DataObject: TObject) of object;
  /// <summary>델파이 가상 목록의 <c>OnDataFind</c> — <c>FindString</c> 으로 시작하는 줄의 번호. 없으면 -1.</summary>
  TLBFindDataEvent = function(Control: TWinControl; FindString: string): Integer of object;

  /// <summary>
  ///   항목을 직접 그릴 때 쓰는 이벤트. <c>AHandled := True</c> 로 두면 기본 렌더를 건너뜁니다.
  /// </summary>
  /// <param name="ASender">목록 컨트롤.</param>
  /// <param name="AD2D">캔버스.</param>
  /// <param name="AIndex">항목 인덱스.</param>
  /// <param name="ARect">항목 사각형(클라이언트 좌표).</param>
  /// <param name="ASelected">선택 상태.</param>
  /// <param name="AHover">호버 상태.</param>
  /// <param name="AHandled">True 로 두면 기본 렌더를 하지 않습니다.</param>
  TListDrawItemEvent = procedure(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer;
    const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean) of object;

  /// <summary>항목 인덱스를 전달하는 이벤트.</summary>
  TListBoxItemEvent = procedure(ASender: TObject; AIndex: Integer) of object;

  /// <summary>취소 가능한 항목 이벤트(삭제 확인 등).</summary>
  TListBoxAllowEvent = procedure(ASender: TObject; AIndex: Integer; var AAllow: Boolean) of object;

  /// <summary>머리글의 사용자 버튼을 눌렀을 때(<see cref="TListBox.HeaderButtons"/> 인덱스).</summary>
  TListHeaderButtonEvent = procedure(ASender: TObject; AButtonIndex: Integer) of object;

  /// <summary>항목 사이에 가는 구분선을 넣는 방식.</summary>
  TListSeparatorMode = (
    /// <summary>넣지 않는다(기본).</summary>
    lsmNone,
    /// <summary>항목마다 넣는다.</summary>
    lsmAlways,
    /// <summary><see cref="TListBox.SeparatorEvery"/> 개마다 한 줄 넣는다.</summary>
    lsmEvery
  );

  /// <summary><see cref="TListBox.ShowCheckBoxes"/> 가 켜졌을 때 체크를 그리는 모양.</summary>
  TListCheckStyle = (
    /// <summary>항목 <b>왼쪽</b>의 체크 상자(기본).</summary>
    lcsCheckBox,
    /// <summary>항목 <b>오른쪽</b>의 켜기/끄기 스위치 — 설정처럼 「켜져 있는가」를 고르는 목록.</summary>
    lcsSwitch
  );

  TListItems = class;

  /// <summary>
  ///   목록의 항목 하나.
  /// </summary>
  /// <remarks>
  ///   주의: <c>TCollectionItem</c> 이다 — 그래야 <b>폼 디자이너에서 항목을 만들고 편집</b>할 수
  ///   있고 <c>.dfm</c> 에 저장된다. 제네릭 컨테이너(<c>TObjectList&lt;TListItem&gt;</c>)는
  ///   스트리밍 대상이 아니라 <b>런타임에 코드로 채우는 것만</b> 된다.
  ///   같은 유닛의 <see cref="Vcl.ListView.TListColumns"/> 가 이미 이 짜임이다.
  /// </remarks>
  TListItem = class(TCollectionItem)
  private
    FCaption: string;
    FChecked: Boolean;
    FColor: TColor;
    FData: TObject;
    FDescription: string;
    FEnabled: Boolean;
    FFontName: string;
    FHasValue: Boolean;
    FHeight: Integer;
    FHint: string;
    FIconName: string;
    FImageIndex: Integer;
    FIsGroupHeader: Boolean;
    FLocked: Boolean;
    FIsSeparator: Boolean;
    FTag: NativeInt;
    FValue: string;

    FOnSelect: TNotifyEvent;
    FSelected: Boolean;
    procedure SetChecked(AValue: Boolean);
    procedure SetColor(AValue: TColor);
    procedure SetDescription(const AValue: string);
    procedure SetEnabled(AValue: Boolean);
    procedure SetFontName(const AValue: string);
    function  IsEmptyValueGiven: Boolean;
    procedure SetHasValue(AValue: Boolean);
    procedure SetHeight(AValue: Integer);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetIsGroupHeader(AValue: Boolean);
    procedure SetIsSeparator(AValue: Boolean);
    procedure SetLocked(AValue: Boolean);
    procedure SetValue(const AValue: string);

    procedure SetCaption(const AValue: string);
    /// <summary>소속 컬렉션의 체크/체크가능 개수에 이 항목의 몫을 더하거나(1) 뺀다(-1).</summary>
    procedure AdjustCounts(ADelta: Integer);
  protected
    function  GetDisplayName: string; override;
    procedure SetCollection(AValue: TCollection); override;
  public
    constructor Create(ACollection: TCollection); override;

    /// <summary>필드에 쓰고 견주는 값: 준 <c>Value</c>, 주지 않았으면 <c>Caption</c>.</summary>
    function  StoredValue: string;

    /// <summary>런타임 부가 데이터. 폼 파일에 저장되지 않습니다.</summary>
    /// <remarks>주의: 소유하지 않는다 — 넣은 쪽이 해제한다. <c>TObject</c> 참조라 스트리밍 대상이 아니다.</remarks>
    property Data: TObject read FData write FData;
    /// <summary>다른 항목의 published 값을 모두 받는다. <c>Data</c> 와 선택은 받지 않는다.</summary>
    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   이 항목이 선택되어 있는지. <see cref="TListBox.MultiSelect"/> 가
    ///   <c>True</c> 일 때 여러 항목이 함께 선택될 수 있습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 단일 선택일 때는 <see cref="TListBox.SelectedIndex"/> 가 진실이다 —
    ///   이 플래그는 다중 선택에서만 쓴다. 체크(<c>Checked</c>)와는 다른 축이다.
    /// </remarks>
    property Selected: Boolean read FSelected write FSelected;
  published
    /// <summary>항목에 표시할 텍스트.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   체크 상태. <see cref="TListBox.ShowCheckBoxes"/> 가 True 일 때만 화면에 나온다.
    /// </summary>
    /// <remarks>
    ///   주의: 선택(SelectedIndex)과는 <b>다른 축</b>이다 — 선택은 한 항목, 체크는 여럿이다.
    ///   여러 개를 골라 한 번에 옮기는 흐름(예: TDualListBox)에 쓴다.
    /// </remarks>
    property Checked: Boolean read FChecked write SetChecked;
    /// <summary>
    ///   제목 아래에 한 줄 더 붙는 <b>설명</b>. 비우면(기본) 한 줄짜리 항목이다.
    /// </summary>
    /// <remarks>
    ///   <para>설명이 있으면 그 항목만 높이가 늘어난다 — 목록은 항목마다 높이를 따로 물어
    ///   (<c>ItemHeightAt</c>) 누적하므로 섞여 있어도 된다.</para>
    ///   <para>주의: 설명은 <b>HTML 렌더러</b>로 그린다 — <c>&lt;b&gt;</c>·<c>&lt;span color=&gt;</c>·
    ///   <c>&lt;kbd&gt;</c> 같은 태그를 그대로 쓸 수 있다. 줄을 나누려면 <c>&lt;br&gt;</c> 를 쓴다
    ///   (날 개행은 공백이 된다 — HTML 규칙 그대로).</para>
    /// </remarks>
    property Description: string read FDescription write SetDescription;
    /// <summary>
    ///   아이템 식별 색상. clNone이면 표시하지 않습니다.
    /// </summary>
    property Color: TColor read FColor write SetColor;
    /// <summary>
    ///   비활성화 상태. False 면 그레이 + 선택 불가.
    /// </summary>
    property Enabled: Boolean read FEnabled write SetEnabled;
    /// <summary>이 항목 텍스트를 그릴 글꼴 이름. 빈 문자열(기본)이면 리스트 컨트롤 폰트를 상속합니다.</summary>
    property FontName: string read FFontName write SetFontName;
    /// <summary>
    ///   이 항목만의 높이(96DPI 기준 논리 px). <c>0</c>(기본)이면 목록의 값을 따릅니다.
    /// </summary>
    /// <remarks>
    ///   <para>목록은 그릴 때·좌표로 항목을 찾을 때 모두 <c>ItemHeightAt</c> 로 항목마다
    ///   높이를 물어 누적하므로, 높이가 제각각인 항목이 한 목록에 섞여 있어도 됩니다.</para>
    ///   <para>0 일 때의 기본 높이는 종류와 내용에 따라 갈립니다 — 구분선은 얇은 고정 높이,
    ///   그룹 머리글은 늘 <c>TListBox.ItemHeight</c>, <see cref="Description"/> 가 있으면
    ///   그 줄 수만큼 더 높아지고, 그 밖에는 <c>TListBox.ItemHeight</c> 입니다.</para>
    ///   <para>주의: 값을 주면 <b>종류보다 이것이 이깁니다</b> — 구분선·그룹 머리글에 지정하면
    ///   그 높이로 그려집니다. 설명 줄에 따른 자동 증가도 적용되지 않습니다.</para>
    /// </remarks>
    property Height: Integer read FHeight write SetHeight;
    /// <summary>
    ///   호버 시 표시되는 툴팁 텍스트. 빈 문자열이면 표시 안 함.
    /// </summary>
    property Hint: string read FHint write FHint;
    /// <summary>
    ///   SVG 아이콘 이름 (Vcl.Svg 레지스트리 키). ImageIndex 가 유효하면 그쪽이 우선.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   TListBox.Images 의 아이콘 인덱스. -1(기본)이면 미사용하고 IconName 을 쓴다.
    /// </summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex;
    /// <summary>
    ///   그룹 머리글인지. True 면 <b>선택·호버 대상에서 빠지고</b> 캡션만 구분되는 모양으로
    ///   그려집니다(구분선과 달리 글자가 있다).
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="IsSeparator"/> 는 선만 긋는다. 목록 중간에 "최근 항목" 같은 제목을
    ///   넣으려면 이쪽을 쓴다.
    /// </remarks>
    property IsGroupHeader: Boolean read FIsGroupHeader write SetIsGroupHeader;
    /// <summary>
    ///   잠긴 항목인지. True 면 <b>옮기거나 재정렬할 수 없습니다</b>(선택·표시는 그대로).
    /// </summary>
    /// <remarks>
    ///   <c>TDualListBox</c> 에서 "이 항목은 반대편으로 넘길 수 없다" 를 나타낼 때,
    ///   드래그 재정렬에서 자리를 고정할 때 쓴다.
    /// </remarks>
    property Locked: Boolean read FLocked write SetLocked;
    /// <summary>True 면 항목 대신 가로 구분선을 그립니다. 고를 수 없습니다.</summary>
    property IsSeparator: Boolean read FIsSeparator write SetIsSeparator;
    /// <summary>호출측이 자유롭게 쓰는 사용자 데이터. 컴포넌트는 해석하지 않습니다.</summary>
    property Tag: NativeInt read FTag write FTag;
    /// <summary>DB 바인딩 등에서 사용할 저장값. 주지 않으면 <c>Caption</c> 이 저장값이다(<see cref="StoredValue"/>).</summary>
    property Value: string read FValue write SetValue;
    /// <summary>
    ///   <see cref="Value"/> 를 준 항목인가. <c>Value</c> 에 무엇이든 넣으면 켜진다 — 빈 글도 준 것이다.
    /// </summary>
    /// <remarks>
    ///   저장값이 <b>빈 글</b>인 항목("전체", "없음")과 저장값을 주지 않은 항목을 가른다. 끄면 <c>Value</c> 도 비운다.
    ///   폼에는 <c>Value</c> 가 비었을 때만 저장한다 — 비지 않은 값은 그것으로 안다.
    /// </remarks>
    property HasValue: Boolean read FHasValue write SetHasValue stored IsEmptyValueGiven default False;
    /// <summary>
    ///   이 항목을 고를 때 발생합니다. 디자이너에서 붙일 수 있습니다.
    /// </summary>
    /// <remarks>
    ///   코드로 람다를 걸 때는 <c>MapEvent</c> 를 쓰되, 주인은 목록 컨트롤로 준다 — 항목은
    ///   컴포넌트가 아니라 주인이 될 수 없다.
    /// </remarks>
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
  public
    /// <summary>이 항목의 선택 콜백(<see cref="OnSelect"/>)을 발생시킵니다.</summary>
    procedure DoSelect;
  end;

  /// <summary>
  ///   목록 항목 컬렉션. 폼 디자이너에서 항목을 만들고 편집할 수 있습니다.
  /// </summary>
  /// <summary>
  ///   가상 모드(<see cref="TListBox.VirtualCount"/>)에서 한 줄의 내용을 채우는 이벤트.
  /// </summary>
  /// <param name="ASender">목록 컨트롤.</param>
  /// <param name="AIndex">채울 줄의 인덱스.</param>
  /// <param name="AItem">내용을 채워 넣을 <b>임시</b> 항목. 재사용되므로 보관하지 않는다.</param>
  TListBoxGetItemEvent = procedure(ASender: TObject; AIndex: Integer;
    AItem: TListItem) of object;

  /// <summary>목록 항목 컬렉션. 폼 디자이너에서 항목을 만들고 고칠 수 있습니다.</summary>
  TListItems = class(TControlOwnedCollection)
  private
    { 체크할 수 있는 항목 수(구분선·그룹 머리글 제외)와 체크된 항목 수.
      주의: Paint 가 머리글 3-상태·바닥글 개수를 매번 묻는다 — 20k 항목에서 순회 넷이 한 번
      그릴 때마다 돌았다. 항목의 세터(Checked·IsSeparator·IsGroupHeader)와 SetCollection
      (생성·해제·Clear·이동)만이 값을 바꾸므로 거기서 유지하면 BeginUpdate 중에도 맞다. }
    FCheckableCount: Integer;
    FCheckedCount: Integer;
    function  GetItem(AIndex: Integer): TListItem;
    procedure SetItem(AIndex: Integer; AValue: TListItem);
  protected
    { 주의: 항목이 부르는 <c>Changed</c> 를 <b>실제 다시 그리기로 잇는다</b>.
      이 재정의가 없어서 <c>TListItem.SetCaption</c> 이 <c>Changed(False)</c> 를
      부르며 "컬렉션이 소유 컨트롤에 알려 다시 그린다"고 주석까지 달아 두었는데
      <b>아무 일도 일어나지 않았다</b> — <c>TCollection.Update</c> 기본 구현이 비어 있다. }
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>다른 컬렉션을 복사합니다. <c>TStrings</c> 를 주면 한 줄이 항목 하나가 됩니다(객체는 <c>Data</c> 로).</summary>
    procedure Assign(ASource: TPersistent); override;

    /// <summary>항목을 하나 더합니다.</summary>
    function  Add: TListItem; overload;
    /// <summary>캡션(과 아이콘 이름)을 지정해 항목을 더합니다.</summary>
    function  Add(const ACaption: string; const AIconName: string = ''): TListItem; overload;

    /// <summary>인덱스로 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TListItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   D2D 기반 리스트박스. 아이템 선택, 스크롤, 키보드 네비게이션을 지원합니다.
  ///   스크롤 인프라(오버레이 스크롤바 + PPI 인식)는 TScrollControl 베이스가 제공합니다.
  /// </summary>
  TCustomListBox = class;

  /// <summary>
  ///   <see cref="TListBox.Items"/> 를 <c>TStrings</c> 처럼 다루게 해 주는 창.
  /// </summary>
  /// <remarks>
  ///   <para>주의: <b>복사본이 아니다</b> — 컬렉션을 직접 읽고 쓴다. 어느 쪽으로 바꿔도
  ///   서로 보인다.</para>
  ///   <para>문자열은 항목의 <c>Caption</c>, <c>Objects[]</c> 는 항목의 <c>Data</c> 에
  ///   대응한다. <c>Value</c>·<c>IconName</c> 등 SC 고유 항목 속성은 이 창으로 보이지
  ///   않으므로, 새 코드는 <see cref="TListBox.Items"/> 를 직접 쓰는 편이 낫다.</para>
  ///   <para>주의: VCL <c>TListBox.Items</c> 를 쓰던 폼을 그대로 옮기기 위한 자리다.</para>
  /// </remarks>
  TListBoxStrings = class(TStrings)
  private
    FOwner: TCustomListBox;
  protected
    function  Get(AIndex: Integer): string; override;
    function  GetCount: Integer; override;
    function  GetObject(AIndex: Integer): TObject; override;
    procedure Put(AIndex: Integer; const AValue: string); override;
    procedure PutObject(AIndex: Integer; AValue: TObject); override;
    procedure SetUpdateState(AUpdating: Boolean); override;
  public
    constructor Create(AOwner: TCustomListBox);
    /// <summary>모든 항목을 지웁니다. 항목에 딸린 부가 정보(아이콘·구분선 표시 등)도 함께 사라집니다.</summary>
    procedure Clear; override;
    /// <summary>항목 하나를 지웁니다.</summary>
    /// <param name="AIndex">지울 항목의 인덱스.</param>
    procedure Delete(AIndex: Integer); override;
    /// <summary>항목을 추가한다. 목록의 <c>Sorted</c> 가 켜져 있으면 제 순서 자리에 들어간다.</summary>
    /// <returns>실제로 들어간 인덱스.</returns>
    function  Add(const AValue: string): Integer; override;
    /// <summary>지정한 자리에 항목을 끼워 넣습니다.</summary>
    /// <param name="AIndex">끼워 넣을 자리. 뒤의 항목들이 한 칸씩 밀립니다.</param>
    /// <param name="AValue">항목 텍스트.</param>
    procedure Insert(AIndex: Integer; const AValue: string); override;
  end;

  /// <summary>
  ///   테마 적용 목록 상자. 항목마다 아이콘·설명 줄·구분선을 둘 수 있고, 체크박스와
  ///   다중 선택을 켤 수 있습니다.
  /// </summary>
  /// <remarks>
  ///   항목은 <see cref="Items"/>(<c>TStrings</c> 계약)로 다루고, 아이콘·설명 같은 부가 정보는
  ///   항목 인덱스로 접근하는 프로퍼티로 붙입니다.
  ///   <para>주의: 대량 항목을 넣을 때는 <c>Items.BeginUpdate</c>/<c>EndUpdate</c> 로 감싸십시오 —
  ///   항목마다 배치를 다시 재면 O(N²) 가 됩니다.</para>
  /// </remarks>
  { a row that is followed: it stays with its item when items are added, deleted, moved, exchanged or sorted }
  TFollowedRow = record
    Number: Integer;
    { compared by its address only; nil: a virtual list's row, a number and nothing more }
    Item: TListItem;
  end;

  TCustomListBox = class(TScrollControl, IAccessibleControl, IAccessibleSelectionState, IPrintable, IEditTarget, ILineSized,
    IItemMessageTarget, IListMessageTarget)
  private
    { 구분선 논리 높이(96DPI 기준) — 일반 항목보다 얇게, 24px 통째 차지 방지 }
    const CSeparatorHLogical = 9;
    { 아이콘/행 높이 논리 기본값(96DPI 기준) — Create 에서 CurrentPPI 로 물리 픽셀 환산 }
    const CIconSizeLogical = 16;
    const CItemHeightLogical = 24;
    { 설명 줄이 차지하는 높이(96DPI 논리값). 제목 줄(CItemHeightLogical) 아래에 더해진다. }
    const CDescHeightLogical = 18;
    { 텍스트 좌측 여백 논리값(96DPI 기준) }
    const CTextPadLogical = 8;
    const CIconGapLogical = 6;
    { 행 안 스위치(CheckStyle = lcsSwitch) 크기 논리값(96DPI 기준) }
    const CSwitchWLogical = 32;
    const CSwitchHLogical = 18;
    function  IsIconSizeStored: Boolean;
    function  IsItemHeightStored: Boolean;
    function  IsItemsStored: Boolean;
  private
    FAllowDragReorder: Boolean;
    FDragIndex: Integer;      // 드래그 중인 항목(-1=없음)
    FDragStartY: Integer;
    FDropIndex: Integer;      // 삽입 표시 위치(-1=없음)
    FFooterCaption: string;
    FHeaderButtons: TStringList;
    FHeaderCaption: string;
    FScrollBarOverlay: Boolean;
    FShowFooter: Boolean;
    FHoverButton: Integer;    // 머리글 사용자 버튼 호버(-1=없음)
    FHoverHeader: Boolean;    // 머리글의 전체선택 상자 호버
    FHoverIndex: Integer;
    FHoverSelects: Boolean;
    FHoverColor: TColor;      // 호버 배경(clNone=Theme('accent') 알파 0.25)
    { 가상 모드에서 셀 수 있는 항목(구분선·머리글이 아닌 것)의 수 — CheckableCount 참조. }
    FVirtCheckable: Integer;
    FVirtCheckableValid: Boolean;
    { HasAnyIcon 캐시 — 항목·이미지 리스트가 바뀌면 버린다. }
    FHasIconCache: Boolean;
    FHasIconValid: Boolean;
    FIconSize: Integer;
    FShowHeader: Boolean;
    FIsDragging: Boolean;
    FSelectionColor: TColor;  // 선택 배경(clNone=Theme('accent') 알파 0.5)
    FImagesLink: TImageListLink;
    FItemHeight: Integer;
    FColumns: Integer;       // 보이는 열의 수(0 = 한 열, 세로로 굴린다)
    FScrollWidth: Integer;   // 항목 폭(물리 px, 0 = 목록의 폭)
    FTextPadding: Integer;   // 96DPI 논리 px
    { 항목 윗변의 누적 높이(콘텐츠 좌표). [I] = 항목 I 의 윗변, [Count] = 전체 높이.
      주의: 보통 모드 전용 — 가상 모드는 OnGetItem 이 높이를 말없이 바꿀 수 있어 쓰지 않는다. }
    FItemTops: TArray<Integer>;
    FItemTopsHeight: Integer;   // 이 캐시를 만들 때의 FItemHeight
    FItemTopsPPI: Integer;      // 이 캐시를 만들 때의 CurrentPPI
    FItemTopsValid: Boolean;
    { 내용 크기를 아직 스크롤 쪽에 알리지 않았다 — 누적 높이를 다음에 짤 때 알린다(EnsureItemTops) }
    FContentSizeStale: Boolean;
    FPrintRowsPerPage: Integer;   // PreparePrint 가 잰 값 — PrintPage 가 그대로 쓴다
    FShowCheckBoxes: Boolean;
    FShowCheckMarks: Boolean;
    FCheckStyle: TListCheckStyle;
    FOnCheckClick: TListBoxItemEvent;
    { 앞의 둘은 값만 보관한다(선언부 주석 참조) }
    FExtendedSelect: Boolean;
    FIntegralHeight: Boolean;
    FOnMeasureItem: TMeasureItemEvent;
    FTabWidth: Integer;
    FOnDrawItem: TDrawItemEvent;
    FOnData: TLBGetDataEvent;
    FOnDataFind: TLBFindDataEvent;
    FOnDataObject: TLBGetDataObjectEvent;
    FStyle: TListBoxStyle;
    FMeasuring: Boolean;     // OnMeasureItem 이 도는 중
    FSeparatorColor: TColor;
    FSeparatorEvery: Integer;
    FSeparatorMode: TListSeparatorMode;
    FItems: TListItems;
    FStrings: TListBoxStrings;
    FMultiSelect: Boolean;
    FSorted: Boolean;
    { 가상 모드 — 항목 객체 없이 개수만 두고 내용은 그릴 때마다 이벤트로 채운다.
      주의: 선택·체크는 그림과 무관하게 <b>남아 있어야</b> 하므로 컨트롤이 배열로 보관한다. }
    FVirtualCount: Integer;
    FVirtSelected: TArray<Boolean>;
    FVirtChecked: TArray<Boolean>;
    FScratchItem: TListItem;   // 가상 모드에서 이벤트가 채우는 재사용 객체
    FOnGetItem: TListBoxGetItemEvent;
    { 고른 행(여럿 고르기에서는 글쇠가 놓인 행). 읽을 때 항목이 지금 있는 자리로 맞춘다 — 정렬·맞바꿈처럼 항목이
      옮겨지는 길이 여럿이라, 길마다 번호를 고치면 빠뜨린 길에서 남의 항목을 가리킨다. }
    FCurrent: TFollowedRow;
    FAnchor: TFollowedRow;     // 여럿 고르기에서 Shift 범위의 시작 행(-1 이면 아직 없음)
    FTypeAhead: string;         // 글자를 쳐서 찾는 중인 접두어
    FTypeAheadTick: Cardinal;   // 마지막 글자를 친 시각(ms)
    FOnDblClickItem: TListBoxItemEvent;
    FConfirmDelete: Boolean;
    FConfirmDeleteText: string;
    FShowDeleteButton: Boolean;

    FOnCancel: TNotifyEvent;
    FOnHeaderButton: TListHeaderButtonEvent;
    FOnDeleting: TListBoxAllowEvent;
    FOnItemMoved: TListBoxItemEvent;
    FOnPaintItem: TListDrawItemEvent;
    FOnDrawItemText: TListDrawItemEvent;
    FOnSelect: TListBoxItemEvent;
    { 줄의 내용을 앱이 준다 — VirtualCount 이거나 Style 이 가상 목록이다 }
    function  VirtualMode: Boolean;
    { 가상 줄에 글자뿐이다(OnGetItem 이 없다) — 높이·아이콘·구분선을 줄마다 물을 것이 없다 }
    function  OnlyTexts: Boolean;
    function  OwnerDrawStyle: Boolean;
    function  DataFind(const AText: string): Integer;
    function  ItemObject(AIndex: Integer): TObject;
    { 지금 고른 줄로 그릴 항목인가 }
    function  ShownSelected(AIndex: Integer; AItem: TListItem): Boolean;
    procedure PaintCheck(AIndex: Integer; AItem: TListItem; ATop, AShift: Integer; ATextColor: TColor);
    procedure PaintOwnerItem(AIndex: Integer; const ARect: TRect; AState: TOwnerDrawState; ABack, AFore: TColor);
    procedure SetCount(AValue: Integer);
    procedure SetOnDrawItem(const AValue: TDrawItemEvent);
    procedure SetOnMeasureItem(const AValue: TMeasureItemEvent);
    procedure SetTabWidth(AValue: Integer);
    { 탭(#9)으로 나눈 글을 TabWidth 의 칸에 맞춰 그린다 }
    procedure DrawTabbedText(const ARect: TRect; const AText: string; AColor: TColor; AAlpha: Single; AInset: Integer);
    procedure SetIconSize(AValue: Integer);
    procedure SetItemHeight(AValue: Integer);
    procedure SetTextPadding(AValue: Integer);
    procedure SetHeaderCaption(const AValue: string);
    procedure SetFooterCaption(const AValue: string);
    procedure SetShowDeleteButton(AValue: Boolean);
    { ILineSized }
    function  HeightForLines(ACount: Integer): Integer;
    function  UsualLines: Integer;

    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>지정 항목의 삭제(x) 버튼 사각. 꺼져 있으면 빈 사각.</summary>
    function  DeleteButtonRect(AIndex: Integer): TRect;
    function  GetContentHeight: Integer;
    function  GetImages: TImageList;
    function  GetTextLeft: Integer;
    function  HasAnyIcon: Boolean;
    procedure ImagesLinkChanged(ASender: TObject);
    /// <summary>머리글이 실제로 차지하는 높이(물리 px). 꺼져 있으면 0.</summary>
    function  EffectiveHeaderHeight: Integer;
    /// <summary>바닥글이 실제로 차지하는 높이(물리 px). 꺼져 있으면 0.</summary>
    function  EffectiveFooterHeight: Integer;
    /// <summary>항목 영역의 아래 경계(클라이언트 Y) — 바닥글 위까지.</summary>
    function  ContentBottom: Integer;
    /// <summary>체크할 수 있는 항목 수(구분선·그룹 머리글 제외).</summary>
    function  CheckableCount: Integer;
    /// <summary>바닥글 오른쪽에 그릴 개수 문구(체크 상자 유무에 따라 달라진다).</summary>
    function  FooterCountText: string;
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetShowFooter(const AValue: Boolean);
    procedure SetScrollBarOverlay(const AValue: Boolean);
    /// <summary>
    ///   항목 영역의 원점(클라이언트 Y). 머리글 높이에서 스크롤을 뺀 값이다.
    /// </summary>
    /// <remarks>
    ///   주의: 인덱스↔화면 좌표를 오가는 <b>모든</b> 자리가 이 한 함수를 쓴다 — 그리기·히트 판정·
    ///   UIA 경계가 각자 오프셋을 더하면 머리글이 켜졌을 때 한쪽만 어긋난다.
    /// </remarks>
    function  ContentTop: Integer;
    /// <summary>머리글의 AIndex 번째 사용자 버튼 사각형. 없으면 빈 사각형.</summary>
    function  HeaderButtonRect(AIndex: Integer): TRect;
    /// <summary>좌표 위의 머리글 버튼 인덱스. 없으면 -1.</summary>
    function  HeaderButtonAt(AX, AY: Integer): Integer;
    /// <summary>머리글 전체선택 상자의 3-상태(전부/일부/없음).</summary>
    function  HeaderCheckState: TCheckGlyphState;
    procedure SetHeaderButtons(AValue: TStringList);
    procedure SetShowHeader(const AValue: Boolean);
    /// <summary>머리글 클릭 — 하나라도 빠져 있으면 전부 체크, 전부면 전부 해제.</summary>
    procedure ToggleAllFromHeader;
    procedure SetHoverColor(AValue: TColor);
    procedure SetSeparatorColor(const AValue: TColor);
    procedure SetCheckStyle(const AValue: TListCheckStyle);
    procedure SetShowCheckBoxes(const AValue: Boolean);
    procedure SetShowCheckMarks(const AValue: Boolean);
    /// <summary>스위치 모양일 때 AIndex 항목의 스위치 사각(클라이언트 좌표). 아니면 빈 사각.</summary>
    function  SwitchRect(AIndex: Integer): TRect;
    /// <summary>스위치가 오른쪽에서 차지하는 폭(간격 포함). 스위치 모양이 아니면 0.</summary>
    function  SwitchReserveWidth: Integer;
    procedure SetSeparatorEvery(const AValue: Integer);
    procedure SetSeparatorMode(const AValue: TListSeparatorMode);
    procedure PlaceSorted(AItem: TListItem);
    procedure SetSorted(AValue: Boolean);
    procedure SortItems;
    procedure SetItems(AValue: TListItems);
    procedure SetImages(AValue: TImageList);
    procedure SetSelectionColor(AValue: TColor);
    /// <summary>
    ///   인덱스 i 항목의 높이. 구분선은 CSeparatorH(물리 px), 그 외는 FItemHeight.
    /// </summary>
    function  ItemHeightAt(AIndex: Integer): Integer;
    /// <summary>체크 상자가 차지하는 폭(0 = 표시 안 함). 좌표 계산의 단일 출처.</summary>
    function  CheckBoxWidth: Integer;
    /// <summary>AIndex 항목 아래에 구분선을 그을지(SeparatorMode 규칙).</summary>
    function  NeedsSeparatorAfter(AIndex: Integer): Boolean;
    /// <summary>설명이 차지할 줄 수(<c>&lt;br&gt;</c> 개수 + 1). 빈 문자열이면 0.</summary>
    function  DescLineCount(const ADesc: string): Integer;
    /// <summary>누적 높이 캐시를 쓸 수 있게 맞춥니다. 가상 모드면 False — 호출자는 누적 루프로 갑니다.</summary>
    function  EnsureItemTops: Boolean;
    procedure PushContentSize;
    /// <summary>콘텐츠 Y 에 걸린 항목(캐시 이분 탐색). 항목 밖이면 -1.</summary>
    function  GetTopIndex: Integer;
    procedure SetTopIndex(AValue: Integer);
    function  ItemIndexAtContentY(AContentY: Integer): Integer;
    procedure ReplaceItems(const AItems: TJsonListItems);
    /// <summary>콘텐츠 크기를 스크롤 컨트롤러에 알립니다 — 캐시는 <b>무효화하지 않는다</b>.</summary>
    /// <remarks>
    ///   주의: <c>MouseMove</c>·<c>Paint</c> 처럼 자주 도는 자리는 이것을 쓴다. 배치가 바뀌었다는
    ///   통지는 <see cref="UpdateContentSize"/> 다(캐시를 버리고 다시 잰다).
    /// </remarks>
    procedure SyncContentSize;
    procedure UpdateContentSize;
    { IItemMessageTarget, IListMessageTarget: the messages of Win32's list box (Vcl.ItemMessages) }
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
    function  SelectsMany: Boolean;
    function  IsItemChosen(AIndex: Integer): Boolean;
    procedure ChooseItem(AIndex: Integer; AValue: Boolean);
    procedure ChooseAll(AValue: Boolean);
    function  GetSelectionAnchor: Integer;
    procedure SetSelectionAnchor(AValue: Integer);
    function  IsItemShown(AIndex: Integer): Boolean;
    function  NearestItem(AX, AY: Integer; out AInside: Boolean): Integer;
    function  GetLineHeight(AIndex: Integer): Integer;
    procedure SetLineHeight(AValue: Integer);
    function  GetScrollWidth: Integer;
    procedure SetScrollWidth(AValue: Integer);
    procedure SetColumns(AValue: Integer);
    /// <summary>항목이 여러 열로 놓이는가. 높이가 항목마다 다른 목록(<c>lbOwnerDrawVariable</c>)은 한 열이다.</summary>
    function  InColumns: Boolean;
    /// <summary>열이 놓이는 자리의 크기 — 머리글·바닥글과 가로 막대의 자리를 뺀다.</summary>
    function  ColumnArea: TPoint;
    /// <summary>한 열에 놓이는 항목 수.</summary>
    function  ColumnRows: Integer;
    function  ColumnWidth: Integer;
    /// <summary>모든 열의 폭.</summary>
    function  ColumnsExtent: Integer;
    /// <summary>항목의 오른쪽 끝에 붙는 것(삭제 단추·스위치)의 끝.</summary>
    function  RowRight(AIndex: Integer): Integer;
    function  SetVirtualItemCount(AValue: Integer): Boolean;
    { 항목을 그 자리에 넣고 지운다 — 고른 항목은 번호가 밀려도 그 항목이고, 지워지면 선택이 없다 }
    procedure InsertItemAt(AIndex: Integer; const ACaption: string);
    procedure RemoveItemAt(AIndex: Integer);
    /// <summary>가로로 굴릴 내용의 폭. 0 이면 가로로 굴리지 않는다.</summary>
    function  ContentExtent: Integer;
    /// <summary>항목의 내용이 왼쪽으로 밀린 거리(가로 스크롤).</summary>
    function  ContentShift: Integer;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
  protected
    { ---- 델파이 TListBox 의 이름들 — 옮긴 코드가 <c>property X;</c> 로 다시 공개한다.
      BorderStyle 은 TBorderedControl 의 것(Border.Visible) ---- }
    /// <summary>
    ///   값만 보관한다(기본 True) — 다중 선택(<c>MultiSelect</c>)은 늘 Shift·Ctrl 로 범위와 낱개를 고른다.
    ///   False(누를 때마다 뒤집기)는 지원하지 않는다.
    /// </summary>
    property ExtendedSelect: Boolean read FExtendedSelect write FExtendedSelect default True;
    /// <summary>값만 보관한다 — 목록 높이를 줄 높이의 배수로 맞추지 않는다.</summary>
    property IntegralHeight: Boolean read FIntegralHeight write FIntegralHeight default False;
    procedure SetStyle(AValue: TListBoxStyle); virtual;
    /// <summary>
    ///   <c>lbOwnerDrawFixed</c>·<c>lbOwnerDrawVariable</c>·<c>lbVirtualOwnerDraw</c> 의 항목 하나를 <c>Canvas</c>(GDI)에
    ///   그린다. 기본은 <see cref="OnDrawItem"/> 을 내고, 핸들러가 없으면 바탕을 칠하고 글자를 쓴다.
    /// </summary>
    /// <param name="ARect">
    ///   그릴 자리(컨트롤 좌표, 96DPI 논리 px). 화면 배율은 캔버스가 곱한다. 체크 상자가 있으면 그 자리는 빠져 있고
    ///   상자는 목록이 그린다.
    /// </param>
    /// <param name="AState">
    ///   고른 줄은 <c>odSelected</c>, 글쇠가 놓인 줄은 목록에 포커스가 있을 때 <c>odFocused</c>. 쓸 수 없으면 <c>odDisabled</c>.
    /// </param>
    /// <remarks>
    ///   부르기 전에 캔버스의 글꼴과 붓을 목록의 것으로, <c>odSelected</c> 면 <c>clHighlight</c>·<c>clHighlightText</c> 로
    ///   맞춰 둔다. <c>odFocused</c> 면 그린 뒤에 포커스 점선을 겹친다.
    /// </remarks>
    procedure DrawItem(AIndex: Integer; ARect: TRect; AState: TOwnerDrawState); virtual;
    /// <summary><c>lbOwnerDrawVariable</c> 에서 항목 하나의 높이를 묻는다. 기본은 <see cref="OnMeasureItem"/> 을 낸다.</summary>
    procedure MeasureItem(AIndex: Integer; var AHeight: Integer); virtual;
    /// <summary>
    ///   사용자가 체크를 바꿨을 때 <c>OnCheckClick</c> 직전에 부른다 — 델파이 <c>TCheckListBox.ClickCheck</c>.
    ///   옮긴 코드가 재정의한다.
    /// </summary>
    procedure ClickCheck; virtual;
    function  DrawsLiteralText: Boolean; override;
    procedure CancelPointerTracking; override;
    function CanDragFrom(X, Y: Integer): Boolean; override;
    { 주의: 필드는 메서드보다 앞이어야 한다(E2169) — 선택 접근자는 여기 둔다. }
    function  GetSelected(AIndex: Integer): Boolean;
    procedure SetVirtualCount(AValue: Integer);
    procedure SetMultiSelect(AValue: Boolean);
    function  RowNow(var ARow: TFollowedRow): Integer;
    procedure Follow(var ARow: TFollowedRow; ANumber: Integer);
    { AItem 이 목록을 떠난다 }
    procedure ItemLeaves(AItem: TListItem);
    function  GetCurrentRow: Integer;
    procedure SetCurrentRow(AValue: Integer);
    function  GetAnchorRow: Integer;
    procedure SetAnchorRow(AValue: Integer);
    { 값만 옮긴다 — 보이게 끌어오는 것은 SelectedIndex 의 세터다 }
    property CurrentRow: Integer read GetCurrentRow write SetCurrentRow;
    property AnchorRow: Integer read GetAnchorRow write SetAnchorRow;
    procedure SetSelected(AIndex: Integer; AValue: Boolean);

    { 이벤트 디스패처 — 메서드 포인터판 먼저, 익명판 나중에 부른다(Vcl.ControlEvents 규약). }
    procedure DoCancel; virtual;
    procedure DoDblClickItem(AIndex: Integer); virtual;
    procedure DoSelect(AIndex: Integer); virtual;
    /// <summary><see cref="LoadFromJson"/> 이 목록과 선택을 바꾼 뒤에 불립니다. 기본은 no-op.</summary>
    procedure ItemsReloaded; virtual;

    // IAccessibleControl — UIA 리스트(Selection FragmentRoot + 항목 프래그먼트) 노출.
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
    { IAccessibleSelectionState — 선택 항목은 스크롤 밖이어도 보고한다. }
    function  UIASelectedElements: TUIAElements;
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
    /// <summary>지정 항목의 클라이언트 좌표 사각형(누적 높이 기준). 범위 밖이면 빈 사각형.</summary>
    function  ItemClientRect(AIndex: Integer): TRect;
    /// <summary>선택/활성화 공통 경로 — 인덱스 유효·비구분선·활성 시 선택 후 콜백 발화.</summary>
    procedure SelectItemByUIA(AIndex: Integer);
    /// <summary>
    ///   키보드 이동으로 선택이 바뀌었을 때의 공통 마무리 — 보이게 스크롤하고 다시 그린 뒤
    ///   <c>OnSelect</c> 를 발화한다.
    /// </summary>
    /// <remarks>
    ///   주의: 네 방향키가 각자 인덱스만 바꾸고 알리지 않던 것을 한 곳으로 모았다. 선택이
    ///   조용히 바뀌면 그것을 보고 버튼을 켜고 끄는 쪽(예: 듀얼 목록)이 영영 갱신되지 않는다.
    /// </remarks>
    procedure SelectByKey(AIndex: Integer);
    { 여럿 고르기: 보통 = 그 행만, Ctrl = 그 행만 뒤집기, Shift = 기준 행부터 그 행까지(윈도우 확장 선택) }
    procedure PickMulti(AIndex: Integer; AShift: TShiftState);
    { 글쇠로 옮길 때의 고르기 — 여럿 고르기에서 Ctrl 만 누르면 선택은 두고 커서만 옮긴다 }
    procedure PickByKey(AIndex: Integer; AShift: TShiftState);
    function  IsPickable(AIndex: Integer): Boolean;

    /// <summary>
    ///   스크롤 뷰포트 — 머리글 아래, 바닥글 위까지. 베이스가 이 사각형으로 스크롤바를
    ///   그리고 페이지 높이도 여기서 잰다.
    /// </summary>
    /// <remarks>
    ///   주의: 스크롤바가 두 띠를 침범하지 않게 하는 것과, 페이지 이동량이 실제로 보이는
    ///   높이를 쓰게 하는 것이 <b>같은 한 값</b>에서 나온다 — 따로 두면 한쪽만 어긋난다.
    /// </remarks>
    function  ScrollViewportRect: TRect; override;
    /// <summary>스크롤바를 그릴 영역 — 뷰포트가 좁아져도 바는 컨트롤 가장자리에 붙는다.</summary>
    function  ScrollBarBoundsRect: TRect; override;

    /// <summary>방향키는 <b>선택을 옮긴다</b> — 조상의 「뷰포트 스크롤」로 쓰지 않는다.</summary>
    /// <remarks>
    ///   주의: <b>이것을 내리지 않으면 <see cref="KeyDown"/> 의 위·아래 처리가 <u>한 번도 돌지
    ///    않는다</u></b> — 화살표로 항목을 옮길 수 없게 된다.
    ///    <c>KeyDown</c> 이 <c>inherited</c> 를 먼저 부르는데, <c>TScrollControl</c> 이
    ///    방향키를 스크롤로 처리하고 <c>Key := 0</c> 으로 삼켜 버린다.
    ///   <para><see cref="TListView"/>·<c>TCustomTreeView</c> 도 같은 갈래를 내린다.</para>
    /// </remarks>
    function  ArrowKeysMoveSelection: Boolean; override;

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure Loaded; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyPress(var AKey: Char); override;
    procedure DblClick; override;
    function  KeepsFontOffsets: Boolean; override;
    function  PaintsChosenColor: Boolean; override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;

    /// <summary>
    ///   항목을 다 그린 뒤, 스크롤바보다 <b>먼저</b> 불린다 — 목록 위에 겹쳐 둘 것을
    ///   여기서 그린다(떠 있는 단추·빈 목록 안내·워터마크 따위).
    /// </summary>
    /// <remarks>
    ///   주의: <c>Paint</c> 를 재정의해 <c>inherited</c> 뒤에 그리면 안 된다 — 베이스가
    ///    이미 <c>EndDraw</c> 로 한 프레임을 내보낸 뒤라 <b>화면이 두 번 나가고</b>
    ///    다시 그릴 때마다 겹쳐 그린 것이 <b>깜박인다</b>. 여기는 같은 패스 안이다.
    ///   주의: <c>Border.Visible</c> 이 꺼져 있어도 불린다.
    /// </remarks>
    procedure DrawOverlay; virtual;
    procedure Resize; override;
    { the messages no one took: a derived class's message method (LB_ADDSTRING ...) comes before the list's answer,
      its inherited leads here }
    procedure DefaultHandler(var AMessage); override;
  public
    /// <summary>한 줄의 기본 높이(96DPI 논리 px).</summary>
    const DefaultItemHeight = CItemHeightLogical;
    /// <summary>항목 내용의 좌우 여백(96DPI 논리 px, 기본 8).</summary>
    property TextPadding: Integer read FTextPadding write SetTextPadding default CTextPadLogical;
    /// <summary>고를 수 있는 값 — 구분선을 뺀 모든 항목의 캡션.</summary>
    /// <remarks>
    ///   주의: <c>UIAElements</c> 와 달리 <b>화면 밖 항목도 낸다</b>. 그쪽은 성능 때문에
    ///   뷰포트에 걸친 것만 담는 관례라, 그대로 도구 스키마에 쓰면 <b>스크롤 위치에 따라
    ///   선택지가 달라진다</b>.
    ///   주의: 조상(<c>TBase</c>)이 public 이라 여기서도 public 이다 — 파생이 가시성을 낮추면
    ///   실제로 가려지지도 않으면서 읽는 사람만 헷갈린다(H2269). 형제 <c>TComboBox</c> 도 같다.
    /// </remarks>
    function  AgentOptions: TArray<string>; override;
    /// <summary>
    ///   항목 하나의 선택 상태. <see cref="MultiSelect"/> 가 <c>False</c> 면
    ///   <see cref="SelectedIndex"/> 와 같은 뜻입니다.
    /// </summary>
    /// <param name="AIndex">항목 인덱스.</param>
    /// <remarks>
    ///   VCL <c>TListBox.Selected[i]</c> 대응.
    ///   주의: 인덱스 프로퍼티는 <c>published</c> 가 될 수 없어(E2188) 여기 둔다.
    /// </remarks>
    property Selected[AIndex: Integer]: Boolean read GetSelected write SetSelected;
    /// <summary>
    ///   실제로 보여 줄 항목 수 — 가상 모드면 <see cref="VirtualCount"/>, 아니면 <c>Items.Count</c>.
    /// </summary>
    function  ItemCount: Integer;
    /// <summary>
    ///   그 자리의 항목. <b>가상 모드에서는 매번 같은 임시 객체</b>를 채워 돌려줍니다.
    /// </summary>
    /// <param name="AIndex">항목 인덱스.</param>
    /// <returns>항목. 범위를 벗어나면 빈 임시 객체(nil 이 아님).</returns>
    /// <remarks>
    ///   주의: <b>가상 모드에서 이 참조를 보관하지 마십시오</b> — 다음 호출에 내용이 덮입니다.
    ///   값을 써도 목록에 남지 않습니다(선택·체크만 <see cref="SetItemSelected"/>·
    ///   <see cref="SetItemChecked"/> 로 따로 보관됩니다).
    /// </remarks>
    function  ItemAt(AIndex: Integer): TListItem;
    /// <summary>
    ///   클라이언트 Y 좌표에 놓인 항목의 인덱스(VCL <c>TListBox.ItemAtPos</c> 대응).
    /// </summary>
    /// <param name="AY">클라이언트 Y 좌표.</param>
    /// <returns>항목 인덱스. 머리글 위이거나 항목 범위를 벗어나면 <c>-1</c>.</returns>
    /// <remarks>
    ///   머리글 높이와 스크롤 오프셋을 모두 반영하므로 <c>MouseMove</c>/<c>MouseDown</c> 이
    ///   받은 값을 그대로 넘기면 됩니다.
    ///   <para>주의: <b>드래그앤드롭에서 "놓은 자리"를 알아내라고 연 것이다</b> — 파생 클래스
    ///   hack(<c>class(TListBox)</c>)으로 뚫지 말고 이것을 쓴다. 화면 좌표는 <c>ScreenToClient</c> 로 먼저 옮겨 넣는다.</para>
    ///   <para>주의: X 는 보지 않는다. 여러 열(<see cref="Columns"/>)이면 맨 왼쪽에 보이는 열의 항목이다 —
    ///   <see cref="ItemAtPoint"/> 를 쓴다.</para>
    /// </remarks>
    function  ItemAtY(AY: Integer): Integer;
    /// <summary>그 점의 항목(클라이언트 좌표). 여러 열(<see cref="Columns"/>)이면 X 도 본다. 없으면 -1.</summary>
    function  ItemAtPoint(AX, AY: Integer): Integer;
    /// <summary>
    ///   그 점의 항목(델파이). 항목 아래의 빈자리는 <paramref name="AExisting"/> 이 True 면 -1, False 면 항목 수다 —
    ///   끌어다 놓을 자리(<c>Items.Insert</c>)로 바로 쓴다. 목록 밖이면 늘 -1.
    /// </summary>
    function  ItemAtPos(const APos: TPoint; AExisting: Boolean): Integer;
    /// <summary><c>AText</c> 로 시작하는 항목. 대소문자를 가리지 않고 <c>AStart</c> 다음부터 한 바퀴 돈다. 없으면 -1(LB_FINDSTRING).</summary>
    function  FindItem(const AText: string; AStart: Integer = -1): Integer;
    /// <summary>글자가 <c>AText</c> 와 같은 항목. 대소문자를 가리지 않고 <c>AStart</c> 다음부터 한 바퀴 돈다. 없으면 -1(LB_FINDSTRINGEXACT).</summary>
    function  FindExact(const AText: string; AStart: Integer = -1): Integer;
    /// <summary><c>AText</c> 로 시작하는 항목을 찾아 고른다. 없으면 고른 것을 그대로 두고 False(LB_SELECTSTRING).</summary>
    function  SelectString(const AText: string): Boolean;
    /// <summary>항목이 놓인 자리, 컨트롤 기준. 보이지 않는 항목은 보이는 영역 밖의 자리다(LB_GETITEMRECT).</summary>
    function  ItemRect(AIndex: Integer): TRect;
    /// <summary><c>AFrom</c> 부터 <c>ATo</c> 까지 고르거나 푼다. <see cref="MultiSelect"/> 일 때만(LB_SELITEMRANGE).</summary>
    procedure SelectRange(AFrom, ATo: Integer; AValue: Boolean = True);
    /// <summary>고른 항목들의 번호(LB_GETSELITEMS).</summary>
    function  SelectedIndices: TArray<Integer>;
    /// <summary>맨 위에 보이는 항목. 넣으면 그 항목이 맨 위로 오게 굴린다(LB_GETTOPINDEX·LB_SETTOPINDEX).</summary>
    property TopIndex: Integer read GetTopIndex write SetTopIndex;

    { IPrintable — 보이는 항목을 한 줄씩 인쇄한다. }
    /// <summary>
    ///   주어진 지면에 맞춰 인쇄 배치를 계산하고 총 페이지 수를 돌려줍니다(<c>IPrintable</c>).
    /// </summary>
    /// <param name="APage">지면 정보.</param>
    /// <returns>총 페이지 수. 항목이 없으면 0.</returns>
    /// <remarks>주의: 가상 모드에서도 동작합니다 — <see cref="ItemAt"/> 로 한 건씩 물어 그립니다.</remarks>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>계산된 배치로 한 페이지를 캔버스에 그립니다(<c>IPrintable</c>).</summary>
    /// <param name="ACanvas">그릴 캔버스.</param>
    /// <param name="APage">그릴 페이지 정보.</param>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
    /// <summary>선택 상태를 세웁니다 — 가상 모드에서도 안전합니다.</summary>
    procedure SetItemSelected(AIndex: Integer; AValue: Boolean);
    /// <summary>체크 상태를 세웁니다 — 가상 모드에서도 안전합니다.</summary>
    procedure SetItemChecked(AIndex: Integer; AValue: Boolean);
    /// <summary>
    ///   항목을 <b>지우거나 옮길 수 있는</b> 상태인가. 삭제 단추·끌기 재배치·
    ///   <see cref="DeleteSelected"/> 가 모두 이 하나를 본다.
    /// </summary>
    /// <remarks>
    ///   주의: 가상 모드(<see cref="VirtualCount"/> &gt; 0 이거나 <see cref="Style"/> 이 가상 목록)는 항목을 컨트롤이 소유하지 않아
    ///   지우거나 옮길 대상이 <b>없다</b>. 그런데 판정이 없어서 삭제 단추가 그대로 그려졌고
    ///   끌기도 시작됐다 — 누르거나 놓는 순간 <c>FItems</c>(가상 모드에서는 <b>비어 있다</b>)
    ///   를 인덱싱해 <b>예외로 터졌다</b>.
    ///   <para>못 하는 일에는 자리를 내주지 않는다(그리드의 <c>CanGroup</c> 과 같은 규칙).</para>
    /// </remarks>
    /// <returns>내부 항목을 소유하고 있으면 True.</returns>
    function  CanModifyItems: Boolean;
    /// <summary>
    ///   마우스가 지나가는 줄이 곧 선택된 줄이 된다(기본 <c>False</c>) — 펼친 콤보 목록의 Windows 동작이다.
    ///   <c>OnSelect</c> 는 나지 않는다.
    /// </summary>
    property HoverSelects: Boolean read FHoverSelects write FHoverSelects;
    /// <summary><see cref="SelectedIndex"/> 의 다른 이름 — 델파이와 콤보 상자가 부르는 이름이다.</summary>
    /// <remarks>
    ///   폼에는 <c>SelectedIndex</c> 하나만 저장한다(그래서 published 가 아니다). 다중 선택에서는 글쇠가 놓인 줄이다 —
    ///   고른 줄이 아닐 수 있다(LB_GETCURSEL 도 같다). 고른 줄은 <see cref="Selected"/> 로 본다.
    /// </remarks>
    property ItemIndex: Integer read GetCurrentRow write SetSelectedIndex;
    /// <summary>
    ///   모든 항목을 선택합니다. <see cref="MultiSelect"/> 가 꺼져 있으면 아무 일도 하지 않습니다.
    /// </summary>
    /// <remarks>주의: 구분선 항목도 함께 선택되지는 않습니다 — 고를 수 없는 항목이기 때문입니다.</remarks>
    procedure SelectAll;
    /// <summary>선택을 모두 해제합니다. 포커스 항목(<see cref="SelectedIndex"/>)은 그대로 둡니다.</summary>
    procedure ClearSelection;

    /// <summary>
    ///   항목을 <c>TStrings</c> 처럼 다루는 창(VCL <c>TListBox.Items</c> 대응).
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="Items"/> 와 <b>같은 데이터</b>다 — 복사본이 아니다.
    ///   새 코드는 <c>Items</c> 를 직접 쓰십시오(<c>Value</c>·<c>IconName</c> 등은
    ///   이 창으로 보이지 않는다).
    /// </remarks>
    function  Strings: TStrings;

    /// <summary>항목 수(VCL <c>TListBox.Count</c> 대응).</summary>
    /// <remarks>
    ///   대입은 가상 목록(<see cref="Style"/> 이 <c>lbVirtual</c>·<c>lbVirtualOwnerDraw</c> 이거나 <see cref="OnGetItem"/> 을
    ///   단 것)에서만 된다. 다른 목록에서는 <c>EInvalidOperation</c>. 같은 수를 넣으면 내용을 다시 묻는다.
    /// </remarks>
    property Count: Integer read ItemCount write SetCount;

    /// <summary>선택된 항목 수(VCL <c>SelCount</c> 대응). 단일 선택이면 0 또는 1.</summary>
    function  SelectedCount: Integer;

    /// <summary>선택된 항목을 모두 지웁니다(VCL <c>DeleteSelected</c> 대응).</summary>
    /// <returns>지운 항목 수.</returns>
    /// <remarks>주의: 뒤에서부터 지운다 — 앞에서 지우면 남은 것의 인덱스가 밀린다.</remarks>
    function  DeleteSelected: Integer;
    /// <summary>
    ///   고른 항목을 지우고 그 자리의 다음 항목을 고릅니다. 다음 항목이 없으면 앞 항목입니다. 「삭제」 단추를 거듭 눌러
    ///   지워 나가는 목록에 씁니다.
    /// </summary>
    /// <returns>지운 항목 수. 고른 것이 없으면 0 이고 아무것도 바뀌지 않습니다.</returns>
    /// <remarks>
    ///   고를 수 없는 줄(구분선·머리글·꺼진 항목)은 건너뜁니다. 여럿을 골랐으면 모두 지우고 첫 자리의 다음 항목을 고릅니다.
    ///   <c>OnSelect</c> 는 <see cref="SelectedIndex"/> 를 바꿀 때처럼 나지 않습니다.
    /// </remarks>
    function  DeleteAndSelectNext: Integer;
    // IEditTarget — 전체 선택·선택 항목 삭제만(항목은 글이 아니다).
    /// <summary>잘라낼 수 있으면 True.</summary>
    function  CanCut: Boolean;
    /// <summary>복사할 수 있으면 True.</summary>
    function  CanCopy: Boolean;
    /// <summary>붙여넣을 수 있으면 True.</summary>
    function  CanPaste: Boolean;
    /// <summary>지울 수 있으면 True.</summary>
    function  CanDelete: Boolean;
    /// <summary>전체 선택할 수 있으면 True.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>잘라낸다.</summary>
    procedure EditCut;
    /// <summary>복사한다.</summary>
    procedure EditCopy;
    /// <summary>붙여넣는다.</summary>
    procedure EditPaste;
    /// <summary>지운다.</summary>
    procedure EditDelete;
    /// <summary>전체를 선택한다.</summary>
    procedure EditSelectAll;

    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   아이템을 추가합니다.
    /// </summary>
    function Add(const ACaption: string; const AIconName: string = ''): TListItem;
    /// <summary>
    ///   구분선을 추가합니다.
    /// </summary>
    function AddSeparator: TListItem;
    /// <summary>
    ///   선택되지 않는 그룹 머리글을 추가합니다. 목록을 구획으로 나눌 때 씁니다.
    /// </summary>
    /// <param name="ACaption">머리글 텍스트.</param>
    /// <returns>추가된 항목.</returns>
    function AddGroupHeader(const ACaption: string): TListItem;
    /// <summary>
    ///   아이템 수에 맞게 높이를 자동 조정합니다.
    /// </summary>
    procedure AutoSize;
    /// <summary>
    ///   모든 아이템을 제거합니다.
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   지정 인덱스의 항목이 보이도록 스크롤합니다. 항목이 뷰포트 위쪽으로 벗어나 있으면
    ///   그 항목이 맨 위에 오도록, 아래쪽으로 벗어나 있으면 맨 아래에 오도록 스크롤 위치를
    ///   조정합니다. 이미 보이는 항목이면 스크롤하지 않습니다.
    /// </summary>
    /// <param name="AIndex">보이게 할 항목 인덱스. 범위를 벗어나면 아무 동작도 하지 않습니다.</param>
    procedure EnsureItemVisible(AIndex: Integer);
    /// <summary>가상 모드에서 항목의 내용이 바뀌었음을 알린다 — 높이를 다시 재고 다시 그린다.</summary>
    /// <remarks>주의: 줄 수가 그대로면 컨트롤은 높이(설명 줄·구분선)가 달라진 것을 알 수 없다. 글자만 바뀌었으면 <c>Invalidate</c> 로 충분하다.</remarks>
    procedure VirtualItemsChanged;
    /// <summary>저장값으로 아이템을 찾습니다. 똑같은 것이 먼저이고, 없으면 끝의 빈칸, 그다음 대소문자만 다른 것입니다. 없으면 -1.</summary>
    /// <remarks><c>Value</c> 를 주지 않은 항목은 글로 견준다(<c>TListItem.StoredValue</c>). 구분선과 머리글은 건너뛴다.</remarks>
    function IndexOfValue(const AValue: string): Integer;
    /// <summary>필드가 NULL 일 때 고른 것으로 보일 항목 — 저장값을 <b>빈 글로 준</b> 항목("없음")이다. 없으면 -1.</summary>
    /// <remarks>저장값을 주지 않은 항목(<c>HasValue = False</c>)은 글이 비어 있어도 해당하지 않는다.</remarks>
    function IndexOfNullValue: Integer;
    /// <summary>머리글 영역(클라이언트 좌표). <c>ShowHeader</c> 가 False 면 빈 사각형입니다.</summary>
    function HeaderRect: TRect;
    /// <summary>체크된 항목 수. <c>ShowCheckBoxes</c> 와 무관하게 셉니다.</summary>
    function CheckedCount: Integer;
    /// <summary>모든 항목의 체크를 지웁니다.</summary>
    procedure ClearChecks;
    /// <summary>
    ///   구분선·그룹 머리글을 뺀 모든 항목을 체크하거나 해제합니다
    ///   (<c>OnCheckClick</c> 은 발생하지 않습니다 — 코드가 부른 변경이므로).
    /// </summary>
    procedure CheckAll(AChecked: Boolean);
    /// <summary>화면 텍스트와 <b>코드값</b>을 함께 넣습니다.</summary>
    /// <param name="ACaption">화면에 보이는 글.</param>
    /// <param name="AValue">코드값(<c>Item.Value</c>) — 저장·전송에 쓰는 쪽이다.</param>
    /// <param name="AIconName">아이콘 이름(선택).</param>
    /// <returns>추가된 항목 — 설명·체크 등을 이어서 지정할 수 있습니다.</returns>
    function AddItem(const ACaption, AValue: string; const AIconName: string = ''): TListItem;
    /// <summary>항목 전체를 JSON 배열로 바꿉니다 — <c>["가","나"]</c> 나 <c>[{"name":"가","value":"1","icon":"star"}]</c>.</summary>
    /// <param name="AJson">JSON 글.</param>
    /// <param name="ANameKey">화면에 보일 이름의 키.</param>
    /// <param name="AValueKey">저장값의 키. <c>value</c> 가 아닌 것을 주면 모든 항목에 있어야 합니다.</param>
    /// <param name="AIconKey">아이콘 이름의 키.</param>
    /// <remarks>
    ///   <para>모두 읽은 뒤에 바꾼다. 글이 틀렸거나 모양이 다르면 <c>EJsonException</c> 이 나고 목록과 선택은 그대로다.
    ///   이름·값·<c>null</c> 을 읽는 규칙은 <see cref="Vcl.ItemsJson"/> 에 있다.</para>
    ///   <para>고른 항목, 여럿 고른 항목, 체크한 항목을 <b>값</b>으로 다시 찾는다. 새 목록에 없는 것은 풀린다. 있던
    ///   그룹 머리글과 구분선은 없어진다. <c>OnSelect</c>·<c>OnCheckClick</c> 은 나지 않는다.</para>
    ///   <para>주의: 문자열만 넣은 항목은 이름이 <c>Value</c> 에도 들어간다. 가상 모드에서는 예외다.</para>
    /// </remarks>
    procedure LoadFromJson(const AJson: string; const ANameKey: string = DefaultNameKey;
      const AValueKey: string = DefaultValueKey; const AIconKey: string = DefaultIconKey); overload;
    /// <summary>이미 읽은 배열로 항목 전체를 바꿉니다. 배열은 부른 쪽이 해제합니다.</summary>
    procedure LoadFromJson(AItems: TJsonArray; const ANameKey: string = DefaultNameKey;
      const AValueKey: string = DefaultValueKey; const AIconKey: string = DefaultIconKey); overload;
    /// <summary>선택된 항목의 <b>코드값</b>(<c>Item.Value</c>, 주지 않은 항목은 글).</summary>
    /// <returns>선택이 없으면 빈 문자열.</returns>
    function GetSelectedValue: string;
    /// <summary>코드값이 일치하는 항목을 찾아 선택합니다.</summary>
    /// <param name="AValue">찾을 코드값. 대소문자를 구분하지 않습니다.</param>
    /// <remarks>일치하는 항목이 없으면 선택을 <b>해제</b>합니다.</remarks>
    procedure SetSelectedValue(const AValue: string);

  published
    { 주의: VCL 드래그는 TControl 이 이미 갖고 있다 — 재공개만 하면 디자이너에서 붙고
      .dfm 으로 흐른다. 필드 목록을 다른 목록으로 끌어다 놓는 화면(리포트 크로스
      편집기 등)이 이것 없이는 옮겨지지 않는다. }
    property DragCursor;
    property DragKind;
    property DragMode;
    property OnDragDrop;
    property OnDragOver;
    property OnEndDrag;
    property OnStartDrag;

    /// <summary>
    ///   호버 배경색. <c>clNone</c>(기본)이면 <c>Theme('accent')</c> 를 알파 0.25 로
    ///   칠한다(기존 렌더). 색을 명시하면 불투명하게 칠한다.
    /// </summary>
    property HoverColor: TColor read FHoverColor write SetHoverColor default clNone;
    /// <summary>항목 아이콘 한 변의 크기(96DPI 기준 논리 px). DPI 로 스케일됩니다.</summary>
    property IconSize: Integer read FIconSize write SetIconSize stored IsIconSizeStored;
    /// <summary>아이템 ImageIndex 로 아이콘을 그릴 SVG 이미지 리스트.</summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>
    ///   Ctrl·Shift 로 여러 항목을 고를 수 있는지(기본 <c>False</c>).
    /// </summary>
    /// <remarks>
    ///   주의: 끄면 선택을 <b>하나로 정리한다</b> — 여럿 켜진 채로 두면 화면과
    ///   <c>SelectedIndex</c> 가 어긋난다.
    /// </remarks>
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;
    /// <summary>항목을 글자 순서로 둘지(기본 <c>False</c>). 켜면 있던 항목을 정렬하고, 뒤에 추가하는 항목도 제자리에 넣는다.</summary>
    /// <remarks>
    ///   그룹 머리글과 구분선은 제자리에 있고 <b>그 사이의 항목끼리</b> 정렬한다. 고른 항목은 자리가 바뀌어도 그대로
    ///   골라져 있다. 대소문자는 가리지 않는다.
    ///   주의: 있는 항목의 <c>Caption</c> 을 고치거나 <c>Strings.Insert</c> 로 끼우면 그 자리에 둔다(델파이와 같다).
    /// </remarks>
    property Sorted: Boolean read FSorted write SetSorted default False;
    /// <summary>
    ///   델파이의 <c>TListBox.Style</c>. 기본 <c>lbStandard</c>.
    /// </summary>
    /// <remarks>
    ///   <c>lbOwnerDrawFixed</c> 는 줄마다 <see cref="OnDrawItem"/>, <c>lbOwnerDrawVariable</c> 은 거기에 높이도
    ///   <see cref="OnMeasureItem"/> 으로 묻는다. <c>lbVirtual</c>·<c>lbVirtualOwnerDraw</c> 는 줄 수를 <see cref="Count"/> 로
    ///   받고 글자를 <see cref="OnData"/> 로 묻는다 — <see cref="Items"/> 는 보이지 않는다.
    ///   <para>주의: 다른 컨트롤의 <c>Style</c>(CSS 선언)이 아니다. 목록의 CSS 는 <c>StyleClass</c> 로 준다.</para>
    /// </remarks>
    property Style: TListBoxStyle read FStyle write SetStyle default lbStandard;
    /// <summary>
    ///   <b>가상 모드</b> — 항목 객체를 만들지 않고 이 개수만큼의 줄을 그립니다.
    ///   <c>0</c>(기본)이면 보통 모드(<c>Items</c> 를 씁니다).
    /// </summary>
    /// <remarks>
    ///   내용은 <see cref="OnGetItem"/> 이 그릴 때마다 채웁니다 — 수십만 줄을 담아도 메모리가
    ///   개수에 비례하지 않습니다.
    ///   <para>주의: 가상 모드에서는 <c>Items</c> 를 보지 않습니다. 선택·체크 상태만 컨트롤이
    ///   따로 보관하고, 나머지(글자·아이콘·구분선 여부 등)는 <b>매번 이벤트가 답해야</b> 합니다.</para>
    ///   <para>주의: 개수를 줄이면 그 뒤쪽의 선택·체크 상태는 <b>버려집니다</b>.</para>
    /// </remarks>
    property VirtualCount: Integer read FVirtualCount write SetVirtualCount default 0;
    /// <summary>
    ///   가상 모드에서 한 줄의 내용을 채웁니다. <paramref name="AItem"/> 에 값을 넣으면 됩니다.
    /// </summary>
    /// <remarks>주의: <paramref name="AItem"/> 은 <b>재사용되는 임시 객체</b>입니다 — 보관하지 말고
    ///   필요한 값을 매번 채우십시오(안 채운 값은 <b>직전 줄의 것이 남습니다</b>).</remarks>
    property OnGetItem: TListBoxGetItemEvent read FOnGetItem write FOnGetItem;
    /// <summary>
    ///   가상 목록에서 한 줄의 글자를 묻는다(델파이와 같은 타입). 아이콘·설명처럼 글자 말고도 줄 것이 있으면
    ///   <see cref="OnGetItem"/> 을 쓴다 — 둘 다 달면 이것이 먼저다.
    /// </summary>
    property OnData: TLBGetDataEvent read FOnData write FOnData;
    /// <summary>
    ///   가상 목록에서 글자를 쳐서 찾을 때와 <see cref="FindItem"/> 에서 줄을 묻는다. 달지 않으면 줄마다
    ///   글자를 물어 찾는다.
    /// </summary>
    property OnDataFind: TLBFindDataEvent read FOnDataFind write FOnDataFind;
    /// <summary>가상 목록에서 <c>Strings.Objects[Index]</c> 를 읽을 때 줄 객체를 묻는다.</summary>
    property OnDataObject: TLBGetDataObjectEvent read FOnDataObject write FOnDataObject;
    /// <summary>
    ///   항목 한 줄의 높이(96DPI 기준 논리 px). <c>Description</c> 이 있는 항목은
    ///   이보다 높아집니다.
    /// </summary>
    property ItemHeight: Integer read FItemHeight write SetItemHeight stored IsItemHeightStored;

    /// <summary>
    ///   항목 사이 구분선. <c>lsmNone</c>(기본) · <c>lsmAlways</c>(항목마다) ·
    ///   <c>lsmEvery</c>(<see cref="SeparatorEvery"/> 개마다).
    /// </summary>
    /// <remarks>
    ///   주의: <c>AddSeparator</c> 로 넣는 <b>항목</b> 구분선과는 다르다 — 그쪽은 목록에 자리를
    ///   차지하는 항목이고, 이것은 항목 사이에 그어지는 선이라 높이를 먹지 않는다.
    /// </remarks>
    property SeparatorMode: TListSeparatorMode read FSeparatorMode write SetSeparatorMode default lsmNone;
    /// <summary><c>lsmEvery</c> 일 때 몇 개마다 그을지. 기본 5. 1 미만이면 긋지 않습니다.</summary>
    property SeparatorEvery: Integer read FSeparatorEvery write SetSeparatorEvery default 5;
    /// <summary>
    ///   구분선 색. <c>clNone</c>(기본)이면 테마의 <c>border</c>.
    /// </summary>
    /// <remarks>
    ///   이 목록의 <b>두 가지 구분선에 모두</b> 적용된다 — <see cref="SeparatorMode"/> 가 항목
    ///   사이에 긋는 선과, <see cref="TListItem.IsSeparator"/> 항목이 자기 자리에 긋는 선.
    ///   배경과 같은 색을 넣으면 <c>IsSeparator</c> 항목이 <b>선 없는 여백</b>이 된다(높이는
    ///   그대로 차지하므로 그룹 사이 간격을 만드는 데 쓴다).
    /// </remarks>
    property SeparatorColor: TColor read FSeparatorColor write SetSeparatorColor default clNone;
    /// <summary>
    ///   항목의 폭(px). 목록보다 넓으면 가로 스크롤바가 생긴다. 0(기본)이면 항목은 목록의 폭이고, 긴 글은 줄인다
    ///   (델파이의 <c>ScrollWidth</c>, LB_SETHORIZONTALEXTENT).
    /// </summary>
    /// <remarks>
    ///   주의: 글의 폭을 스스로 재지 않는다 — 가장 긴 항목의 폭은 넣는 쪽이 잰다. 체크가 스위치 모양
    ///   (<c>lcsSwitch</c>)이면 듣지 않는다(스위치가 목록의 오른쪽 끝에 붙는다).
    /// </remarks>
    property ScrollWidth: Integer read FScrollWidth write SetScrollWidth default 0;
    /// <summary>
    ///   한 번에 보이는 열의 수. 0(기본)이면 한 열이고 세로로 굴린다. 1 이상이면 항목이 아래까지 찬 뒤 다음 열로 이어지고
    ///   가로로 굴린다(델파이의 <c>Columns</c>, LBS_MULTICOLUMN).
    /// </summary>
    /// <remarks>
    ///   주의: 항목의 높이는 모두 <c>ItemHeight</c> 다. 그래서 항목의 설명(<c>Description</c>)과 제 높이는 보이지 않고,
    ///   <c>lbOwnerDrawVariable</c> 이면 듣지 않는다. <see cref="ScrollWidth"/> 는 한 열일 때의 것이다.
    /// </remarks>
    property Columns: Integer read FColumns write SetColumns default 0;

    /// <summary>
    ///   항목 글자의 탭(#9)을 맞출 칸의 폭. 델파이처럼 대화상자 단위(글자 평균 폭의 1/4)라 <c>40</c> 이면 열 글자쯤이다.
    ///   <c>0</c>(기본)이면 탭으로 나누지 않는다.
    /// </summary>
    /// <remarks>앱이 그리는 항목(<c>OnDrawItem</c>·<c>OnDrawItemText</c>)에는 효과가 없다.</remarks>
    property TabWidth: Integer read FTabWidth write SetTabWidth default 0;

    /// <summary>
    ///   항목 앞에 체크 상자를 보여 줍니다. 기본 False.
    /// </summary>
    /// <remarks>
    ///   상자를 누르면 그 항목의 <c>Checked</c> 만 바뀌고 <b>선택은 움직이지 않는다</b> —
    ///   여러 개를 고르는 도중에 선택이 따라다니면 방해가 된다. 상자 밖을 누르면 평소처럼
    ///   선택이다. 스페이스바는 지금 선택된 항목을 토글한다.
    /// </remarks>
    property ShowCheckBoxes: Boolean read FShowCheckBoxes write SetShowCheckBoxes default False;
    /// <summary>
    ///   <c>ShowCheckBoxes</c> 가 켜졌을 때 체크의 모양. 기본 <c>lcsCheckBox</c>(왼쪽 상자).
    /// </summary>
    /// <remarks>
    ///   <c>lcsSwitch</c> 면 항목 <b>오른쪽 끝</b>에 스위치를 그리고 왼쪽 자리를 비운다 — 아이콘·글자가
    ///   왼쪽 끝에서 시작한다. 체크를 바꾸는 것은 스위치를 눌렀을 때뿐이고(행의 나머지는 선택),
    ///   스페이스바·머리글의 전체선택·<c>OnCheckClick</c> 은 상자 모양과 똑같다.
    ///   주의: 삭제(x) 단추를 함께 켜면 스위치가 그 왼쪽으로 물러난다.
    /// </remarks>
    property CheckStyle: TListCheckStyle read FCheckStyle write SetCheckStyle default lcsCheckBox;
    /// <summary>
    ///   체크된 항목에 <b>체크 표시</b>를 그립니다(상자가 아니라 ✓ 자국). 값을 고르는
    ///   목록 — 라디오 그룹처럼 하나만 켜지는 목록 — 에 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>ShowCheckBoxes</c> 와 다른 축이다. 상자는 <b>여러 개</b>를 켜고 끄는 목록의
    ///   그림이고, 이것은 <b>지금 값이 무엇인가</b>를 알리는 표시다. 여러 값 중 하나를
    ///   고르는 드롭다운에 상자를 깔면 여러 개를 켤 수 있다는 뜻이 되어 잘못 읽힌다.
    ///   주의: 자리(왼쪽 여백)는 켜져 있는 동안 <b>늘</b> 차지한다 — 체크된 항목이 있을 때만
    ///   자리를 내면 목록을 열 때마다 글자가 좌우로 움직인다.
    /// </remarks>
    property ShowCheckMarks: Boolean read FShowCheckMarks write SetShowCheckMarks default False;

    /// <summary>
    ///   목록 위에 머리글 띠를 표시합니다. 기본 False. 높이는 공통값 <c>HEADER_HEIGHT</c>.
    /// </summary>
    /// <remarks>
    ///   머리글은 스크롤에 딸려 가지 않고 늘 맨 위에 붙어 있습니다. <c>ShowCheckBoxes</c> 가
    ///   켜져 있으면 왼쪽에 <b>3-상태 전체선택 상자</b>(전부/일부/없음)와 <c>선택수 / 전체수</c>
    ///   가 함께 나오고, 상자를 누르면 전부 체크·해제됩니다.
    ///   <para>주의: 체크 상자를 쓰지 않는 목록에서는 전체선택 상자와 개수를 <b>그리지 않는다</b> —
    ///   화면에 없는 상태를 토글하는 단추가 되기 때문이다. 그때 머리글은 캡션과
    ///   <see cref="HeaderButtons"/> 만 담는 띠다.</para>
    /// </remarks>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default False;

    /// <summary>머리글 캡션. 비우면 <c>'전체'</c> 가 쓰입니다.</summary>
    property HeaderCaption: string read FHeaderCaption write SetHeaderCaption;

    /// <summary>
    ///   목록 아래에 상태 띠를 표시합니다. 기본 False. 높이는 <c>HEADER_HEIGHT</c>.
    /// </summary>
    /// <remarks>
    ///   주의: 선택 개수는 <b>여기 오른쪽 끝</b>에 둔다 — 머리글에 캡션·사용자 버튼과 함께
    ///   넣으면 폭을 서로 빼앗아 셋 다 말줄임표가 된다. 바닥글은 가로 폭을 통째로 쓴다.
    ///   <para>스크롤바는 이 띠를 침범하지 않는다(<c>ScrollViewportRect</c> 참조).</para>
    /// </remarks>
    property ShowFooter: Boolean read FShowFooter write SetShowFooter default False;

    /// <summary>
    ///   세로 스크롤바를 항목 위에 <b>겹쳐</b> 그릴지 여부. 기본 True(겹침).
    /// </summary>
    /// <remarks>
    ///   False 로 두면 바가 자기 폭만큼 자리를 차지하고 항목 영역이 그만큼 좁아집니다 —
    ///   긴 글이 바 밑으로 들어가지 않는 고전적인 목록 모습입니다. 내용이 넘치지 않아
    ///   바가 없을 때는 좁히지 않으므로 빈 홈이 남지 않습니다.
    ///   <para>자리를 차지하면(False) 내용이 넘치는 동안 바가 <b>늘</b> 보이고, 겹치면(True)
    ///   가리키거나 포커스가 있을 때만 보입니다 — 이 값을 바꾸면 <c>ScrollBarAutoHide</c> 도
    ///   함께 바뀝니다(그 뒤에 따로 바꿀 수는 있습니다).</para>
    /// </remarks>
    property ScrollBarOverlay: Boolean read FScrollBarOverlay write SetScrollBarOverlay default True;

    /// <summary>
    ///   바닥글 <b>왼쪽</b>에 함께 표시할 문구(비우면 표시하지 않음).
    /// </summary>
    /// <remarks>
    ///   개수는 이것과 무관하게 늘 오른쪽에 나옵니다 — 체크 상자를 쓰면
    ///   <c>선택 n / m</c>, 아니면 <c>항목 m개</c>.
    /// </remarks>
    property FooterCaption: string read FFooterCaption write SetFooterCaption;

    /// <summary>
    ///   머리글 오른쪽에 놓을 <b>사용자 버튼</b>의 캡션들(한 줄에 하나). 누르면
    ///   <see cref="OnHeaderButton"/> 이 발생합니다. <c>ShowHeader</c> 가 꺼져 있으면
    ///   표시되지 않습니다.
    /// </summary>
    property HeaderButtons: TStringList read FHeaderButtons write SetHeaderButtons;

    /// <summary>선택된 항목의 <b>코드값</b>. 대입하면 그 값을 가진 항목을 선택합니다.</summary>
    /// <remarks>
    ///   선택이 없으면 빈 문자열이고, 없는 값을 대입하면 선택이 풀린다(SelectedIndex = -1)
    ///   — 엉뚱한 항목이 선택된 채로 남는 것보다 낫다. 저장된 코드를 화면에 되살릴 때 쓴다.
    /// </remarks>
    property SelectedValue: string read GetSelectedValue write SetSelectedValue;

    /// <summary>
    ///   항목의 체크가 바뀔 때 발생합니다(마우스·스페이스바 모두). 인덱스를 전달합니다.
    /// </summary>
    /// <remarks>
    ///   코드로 <c>Items[I].Checked</c> 를 바꾼 경우에는 발생하지 않습니다 — 사용자의 조작만
    ///   알린다(코드가 스스로 부른 변경까지 되돌려 받으면 재귀가 된다).
    /// </remarks>
    property OnCheckClick: TListBoxItemEvent read FOnCheckClick write FOnCheckClick;
    /// <summary>
    ///   머리글의 사용자 버튼을 눌렀을 때 발생합니다(<c>HeaderButtons</c> 의 인덱스).
    /// </summary>
    property OnHeaderButton: TListHeaderButtonEvent read FOnHeaderButton write FOnHeaderButton;
    /// <summary>선택된 항목의 인덱스. 선택이 없으면 <c>-1</c>.</summary>
    /// <remarks>
    ///   주의: <b>범위 밖 값을 넣으면 선택이 풀린다(-1).</b> 빈 목록에 0 이 그대로 남으면 뒤이어
    ///   <c>Strings.Objects[0]</c> 을 읽는 코드가 빈 컬렉션을 짚어 터진다 — 호출측은
    ///   <c>SelectedIndex := 0</c> 뒤에 <b>-1 로 떨어질 것을 전제</b>해도 된다.
    ///   주의: 대입만으로는 <c>OnSelect</c> 를 부르지 않는다 — 코드가 고른 것과 사용자가 고른
    ///   것을 섞으면 핸들러가 두 번 돌거나 재진입한다.
    ///   <para>항목을 넣고 지우고 옮기고 정렬하면(<c>Items</c> 로든 <c>Strings</c> 로든) <b>고른 항목을 따라 번호가
    ///   바뀐다</b>. 고른 항목을 지우면 -1 이다 — 그 자리로 온 다음 항목이 아니다.</para>
    /// </remarks>
    property SelectedIndex: Integer read GetCurrentRow write SetSelectedIndex default -1;
    /// <summary>
    ///   선택 배경색. <c>clNone</c>(기본)이면 <c>Theme('accent')</c> 를 알파 0.5 로 칠한다.
    /// </summary>
    property SelectionColor: TColor read FSelectionColor write SetSelectionColor default clNone;
    { 베이스(TScrollControl)가 들고 있는 것을 디자이너에 노출한다. }
    property EmptyText;
    /// <summary>
    ///   드래그로 항목 순서를 바꿀 수 있게 합니다(기본 False).
    /// </summary>
    /// <remarks>
    ///   주의: 기본값이 False 라 기존 동작은 그대로다. 켜면 항목을 끌어 놓은 자리로 옮기고
    ///   <see cref="OnItemMoved"/> 를 발생시킨다.
    /// </remarks>
    property AllowDragReorder: Boolean read FAllowDragReorder write FAllowDragReorder default False;
    /// <summary>
    ///   삭제(×) 버튼을 눌렀을 때 <b>확인 대화상자</b>를 띄울지(기본 False).
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="OnDeleting"/> 훅은 진작 있었지만 <b>확인을 앱이 직접 구현</b>해야 했다.
    ///   흔한 요구라 프로퍼티로 뺐다(리뷰 341 "삭제시 컨펌도 프러퍼티화").
    ///   <para>순서는 <b>확인 먼저, 그다음 <c>OnDeleting</c></b> 이다 — 사용자가 취소하면
    ///   훅을 부를 이유가 없다.</para>
    /// </remarks>
    property ConfirmDelete: Boolean read FConfirmDelete write FConfirmDelete default False;
    /// <summary>확인 대화상자 문구. 비우면 기본 문구를 쓴다.</summary>
    property ConfirmDeleteText: string read FConfirmDeleteText write FConfirmDeleteText;
    /// <summary>
    ///   마우스를 올린 항목 오른쪽에 삭제(×) 버튼을 표시할지(기본 False).
    /// </summary>
    /// <remarks>
    ///   누르면 <see cref="ConfirmDelete"/> → <see cref="OnDeleting"/> 순으로 확인한 뒤 지웁니다.
    /// </remarks>
    property ShowDeleteButton: Boolean read FShowDeleteButton write SetShowDeleteButton default False;
    /// <summary>
    ///   ESC 키 등으로 취소 시 콜백
    /// </summary>
  public
    /// <summary>
    ///   스크롤바 자동 숨김. True(기본)면 포커스·호버 시에만, False 면 넘칠 때 늘 보입니다.
    /// </summary>
    /// <remarks>
    ///   베이스에서는 파생용(protected)이라 밖에서 쓸 수 없었다 — 목록은 바를 늘 보이게
    ///   두는 쓰임이 흔해(<see cref="ScrollBarOverlay"/> 와 짝) 여기서 연다.
    /// </remarks>
    property ScrollBarAutoHide;

  published
    /// <summary>
    ///   배경색. 정하지 않으면 테마의 것이고 폼 파일에 적히지 않는다.
    /// </summary>
    /// <remarks>
    ///   <c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다. <c>clWindow</c> 는 정하지 않은
    ///   것과 같다.
    /// </remarks>
    property Color;
    /// <summary>항목 컬렉션. 폼 디자이너에서 편집할 수 있습니다.</summary>
    property Items: TListItems read FItems write SetItems stored IsItemsStored;
    /// <summary>목록에서 ESC 를 눌렀을 때 발생합니다(드롭다운 호스트가 닫을 자리).</summary>
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
    /// <summary>
    ///   항목을 골랐을 때 발생합니다(인자는 항목 인덱스).
    /// </summary>
    /// <remarks>
    ///   항목 자신의 <c>OnSelect</c> 가 <b>먼저</b> 불리고 그다음 이것이 옵니다.
    /// </remarks>
    property OnSelect: TListBoxItemEvent read FOnSelect write FOnSelect;
    /// <summary>
    ///   항목을 더블클릭했을 때 발생합니다(인자는 항목 인덱스). 선택된 항목이 없으면
    ///   발생하지 않습니다.
    /// </summary>
    property OnDblClickItem: TListBoxItemEvent read FOnDblClickItem write FOnDblClickItem;
    /// <summary>
    ///   항목을 Direct2D 로 직접 그립니다. <c>AHandled := True</c> 면 기본 렌더(배경·아이콘·텍스트)를 건너뜁니다.
    ///   <see cref="Style"/> 과 무관하게 불리고, <see cref="OnDrawItem"/> 보다 먼저입니다.
    /// </summary>
    /// <remarks>구분선·그룹 머리글에는 발생하지 않습니다 — 그 둘은 항목이 아니라 구획 표시다.</remarks>
    property OnPaintItem: TListDrawItemEvent read FOnPaintItem write FOnPaintItem;
    /// <summary>
    ///   델파이의 <c>OnDrawItem</c> — <see cref="Style"/> 이 <c>lbOwnerDrawFixed</c>·<c>lbOwnerDrawVariable</c>·
    ///   <c>lbVirtualOwnerDraw</c> 일 때 항목을 <c>Canvas</c> 에 그립니다.
    /// </summary>
    /// <remarks>
    ///   <c>Control</c> 이 이 목록이다 — <c>(Control as TListBox).Canvas</c>. 구분선·그룹 머리글에는 발생하지 않습니다.
    ///   <para>주의: 이 이름이 0.4 까지는 <see cref="OnPaintItem"/> 이었다.</para>
    /// </remarks>
    property OnDrawItem: TDrawItemEvent read FOnDrawItem write SetOnDrawItem;
    /// <summary>
    ///   줄의 높이를 정합니다 — <see cref="Style"/> 이 <c>lbOwnerDrawVariable</c> 일 때 항목마다 묻습니다.
    /// </summary>
    /// <remarks>
    ///   <c>Height</c> 에는 <see cref="ItemHeight"/> 가 들어 있습니다. 항목이나 목록의 크기가 바뀌면 다시 묻고,
    ///   그 밖의 까닭으로 높이가 달라졌으면 <see cref="VirtualItemsChanged"/> 를 부릅니다. 자기 <c>Height</c> 가 있는
    ///   항목과 구분선·그룹 머리글은 묻지 않습니다.
    /// </remarks>
    property OnMeasureItem: TMeasureItemEvent read FOnMeasureItem write SetOnMeasureItem;
    /// <summary>
    ///   항목의 <b>글자만</b> 직접 그릴 때 지정합니다 — 배경·체크 상자·아이콘은 목록이 그립니다.
    ///   <c>ARect</c> 는 글자가 놓일 자리이고, <c>AHandled := True</c> 면 기본 글자를 그리지 않습니다.
    /// </summary>
    property OnDrawItemText: TListDrawItemEvent read FOnDrawItemText write FOnDrawItemText;
    /// <summary>
    ///   삭제 직전 발생. <c>AAllow := False</c> 로 취소할 수 있습니다.
    /// </summary>
    /// <remarks>
    ///   <see cref="ConfirmDelete"/> 확인 대화상자가 <b>먼저</b>이고, 사용자가 취소하면
    ///   이 훅은 불리지 않습니다.
    /// </remarks>
    property OnDeleting: TListBoxAllowEvent read FOnDeleting write FOnDeleting;
    /// <summary>드래그로 항목이 옮겨진 뒤 발생합니다(새 인덱스를 전달).</summary>
    property OnItemMoved: TListBoxItemEvent read FOnItemMoved write FOnItemMoved;
  end;

  [ComponentPlatforms(pfidWindows)]
  TListBox = class(TCustomListBox)
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.RichText,        { 조각 렌더 계약 — 항목 설명을 HTML 로 그린다 }
  System.Lang,            { SLangDef — 확인 문구, SLang — 고정폭 글꼴 이름 }
  Vcl.MessageDialog,   { TMessageDialog.Confirm — 삭제 확인 }
  Vcl.OwnerDraw,
  Vcl.UIAutomation,   { UIA_SelectionItem_ElementSelectedEventId }
  Vcl.Style;
{$ENDREGION}

resourcestring
  SListBoxVirtualItems = '가상 모드(VirtualCount, lbVirtual)의 목록에는 항목을 넣을 수 없습니다';
  SListBoxCountNotVirtual = 'Count 는 가상 목록(Style = lbVirtual, lbVirtualOwnerDraw)에서만 0 이상으로 정할 수 있습니다';

{$REGION 'TListItem'}

procedure TListItem.Assign(ASource: TPersistent);
begin
  if not (ASource is TListItem) then
  begin
    inherited;
    Exit;
  end;

  var LFrom := TListItem(ASource);
  IsGroupHeader := LFrom.IsGroupHeader;
  IsSeparator := LFrom.IsSeparator;
  Caption := LFrom.Caption;
  Description := LFrom.Description;
  Checked := LFrom.Checked;
  Color := LFrom.Color;
  Enabled := LFrom.Enabled;
  FontName := LFrom.FontName;
  Height := LFrom.Height;
  Hint := LFrom.Hint;
  IconName := LFrom.IconName;
  ImageIndex := LFrom.ImageIndex;
  Locked := LFrom.Locked;
  Tag := LFrom.Tag;
  Value := LFrom.Value;
  HasValue := LFrom.HasValue;
end;

constructor TListItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FColor := clNone;
  FEnabled := True;
  FFontName := '';
  FImageIndex := -1;
end;

procedure TListItem.AdjustCounts(ADelta: Integer);
begin
  // 가상 모드의 재사용 항목(FScratchItem)은 컬렉션이 없어 여기서 걸러진다.
  if not (Collection is TListItems) then
  begin
    Exit;
  end;

  var LItems := TListItems(Collection);

  if FChecked then
  begin
    Inc(LItems.FCheckedCount, ADelta);
  end;

  if not (FIsSeparator or FIsGroupHeader) then
  begin
    Inc(LItems.FCheckableCount, ADelta);
  end;
end;

procedure TListItem.DoSelect;
begin
  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self);
  end;
end;

function TListItem.GetDisplayName: string;
begin
  { 컬렉션 편집기 목록에 보이는 이름 — 캡션이 비면 기본 이름으로 떨어진다. }
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TListItem.SetChecked(AValue: Boolean);
begin
  if FChecked <> AValue then
  begin
    AdjustCounts(-1);
    FChecked := AValue;
    AdjustCounts(1);
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetCollection(AValue: TCollection);
begin
  // 주의: 생성·해제·Clear·다른 컬렉션으로 옮기기가 모두 이 자리를 지난다 — 옛 컬렉션에서
  //   몫을 빼고 새 컬렉션에 더하면 개수가 항목 집합과 어긋날 경로가 없다.
  AdjustCounts(-1);
  if Assigned(Collection) and (Collection.Owner is TCustomListBox) then
    TCustomListBox(Collection.Owner).ItemLeaves(Self);
  inherited;
  AdjustCounts(1);
end;

procedure TListItem.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetDescription(const AValue: string);
begin
  if FDescription <> AValue then
  begin
    FDescription := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetFontName(const AValue: string);
begin
  if FFontName <> AValue then
  begin
    FFontName := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetHeight(AValue: Integer);
begin
  if FHeight <> AValue then
  begin
    FHeight := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetIsGroupHeader(AValue: Boolean);
begin
  if FIsGroupHeader <> AValue then
  begin
    AdjustCounts(-1);
    FIsGroupHeader := AValue;
    AdjustCounts(1);
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetIsSeparator(AValue: Boolean);
begin
  if FIsSeparator <> AValue then
  begin
    AdjustCounts(-1);
    FIsSeparator := AValue;
    AdjustCounts(1);
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetValue(const AValue: string);
begin
  FValue := AValue;
  FHasValue := True;
end;

function TListItem.StoredValue: string;
begin
  Result := if FHasValue then FValue else FCaption;
end;

function TListItem.IsEmptyValueGiven: Boolean;
begin
  Result := FHasValue and (FValue = '');
end;

procedure TListItem.SetHasValue(AValue: Boolean);
begin
  if FHasValue = AValue then
    Exit;

  FHasValue := AValue;
  if not AValue then
    FValue := '';
  Changed(False);
end;

procedure TListItem.SetLocked(AValue: Boolean);
begin
  if FLocked <> AValue then
  begin
    FLocked := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    var LNamed := FCaption = '';
    FCaption := AValue;
    Changed(False);   { 컬렉션이 소유 컨트롤에 알려 다시 그린다 }

    { 이름을 처음 얻은 항목만 자리를 찾는다 — 이름을 고칠 때마다 옮기면 항목을 돌며 고치는 코드가 건너뛰거나 두 번 본다 }
    if LNamed and Assigned(Collection) and (Collection.Owner is TCustomListBox) then
      TCustomListBox(Collection.Owner).PlaceSorted(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TListItems'}
procedure TListItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 소유자는 목록 컨트롤이다 — 배치(높이·구분선)까지 달라질 수 있으므로 다시 재고 그린다. }
  var LOwner := GetOwner;
  if LOwner is TCustomListBox then
  begin
    { 주의: Items.Clear·Delete 는 TListBox.Clear 를 거치지 않는다 — 없어진 줄을 가리키는 호버는 여기서 푼다
      (남겨 두면 그 줄을 읽는 곳이 범위 밖으로 나간다). 선택은 항목을 따라간다(ItemLeaves). }
    var LList := TCustomListBox(LOwner);
    if LList.FHoverIndex >= LList.FItems.Count then
      LList.FHoverIndex := -1;

    LList.UpdateContentSize;
    LList.Invalidate;
  end;
end;

constructor TListItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TListItem);
end;

procedure TListItems.Assign(ASource: TPersistent);
begin
  if not (ASource is TStrings) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  { 델파이의 TListBox.Items 는 TStrings 다 — 옮겨 온 Items.Assign(목록) 이 그대로 된다. }
  var LLines := TStrings(ASource);
  BeginUpdate;
  try
    Clear;
    for var I := 0 to LLines.Count - 1 do
    begin
      Add(LLines[I]).Data := LLines.Objects[I];
    end;
  finally
    EndUpdate;
  end;
end;

function TListItems.Add: TListItem;
begin
  Result := TListItem(inherited Add);
end;

function TListItems.Add(const ACaption, AIconName: string): TListItem;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.IconName := AIconName;
end;

function TListItems.GetItem(AIndex: Integer): TListItem;
begin
  Result := TListItem(inherited Items[AIndex]);
end;

procedure TListItems.SetItem(AIndex: Integer; AValue: TListItem);
begin
  inherited Items[AIndex] := AValue;
end;

{$ENDREGION}

{$REGION 'TListBox'}

{ where the followed item is now }
function TCustomListBox.RowNow(var ARow: TFollowedRow): Integer;
begin
  if (ARow.Item <> nil) and
     ((ARow.Number >= FItems.Count) or (Pointer(FItems[ARow.Number]) <> Pointer(ARow.Item))) then
    ARow.Number := ARow.Item.Index;
  Result := ARow.Number;
end;

procedure TCustomListBox.Follow(var ARow: TFollowedRow; ANumber: Integer);
begin
  ARow.Number := ANumber;
  ARow.Item := if not VirtualMode and (ANumber >= 0) and (ANumber < FItems.Count) then FItems[ANumber] else nil;
end;

procedure TCustomListBox.ItemLeaves(AItem: TListItem);
begin
  if FCurrent.Item = AItem then
    Follow(FCurrent, -1);
  if FAnchor.Item = AItem then
    Follow(FAnchor, -1);
end;

function TCustomListBox.GetCurrentRow: Integer;
begin
  Result := RowNow(FCurrent);
end;

procedure TCustomListBox.SetCurrentRow(AValue: Integer);
begin
  Follow(FCurrent, AValue);
end;

function TCustomListBox.GetAnchorRow: Integer;
begin
  Result := RowNow(FAnchor);
end;

procedure TCustomListBox.SetAnchorRow(AValue: Integer);
begin
  Follow(FAnchor, AValue);
end;

function TCustomListBox.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

function TCustomListBox.IsItemHeightStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FItemHeight = MulDiv(CItemHeightLogical, CurrentPPI, 96));
end;

function TCustomListBox.IsIconSizeStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FIconSize = MulDiv(CIconSizeLogical, CurrentPPI, 96));
end;

procedure TCustomListBox.SetIconSize(AValue: Integer);
begin
  if FIconSize <> AValue then
  begin
    FIconSize := AValue;
    UpdateContentSize;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TCustomListBox.SetTextPadding(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FTextPadding <> AValue then
  begin
    FTextPadding := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetItemHeight(AValue: Integer);
begin
  if FItemHeight <> AValue then
  begin
    FItemHeight := AValue;
    UpdateContentSize;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TCustomListBox.SetHeaderCaption(const AValue: string);
begin
  if FHeaderCaption <> AValue then
  begin
    FHeaderCaption := AValue;
    UpdateContentSize;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TCustomListBox.SetFooterCaption(const AValue: string);
begin
  if FFooterCaption <> AValue then
  begin
    FFooterCaption := AValue;
    UpdateContentSize;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TCustomListBox.SetShowDeleteButton(AValue: Boolean);
begin
  if FShowDeleteButton <> AValue then
  begin
    FShowDeleteButton := AValue;
    UpdateContentSize;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

constructor TCustomListBox.Create(AOwner: TComponent);
begin
  inherited;

  FExtendedSelect := True;

  { 주의: <b>「테두리를 그린다」를 <u>기본값으로 선언</u>한다.</b> <c>TBorder</c> 의 공장 기본은
    <c>Visible = False</c> 인데 이 컨트롤은 <b>그 값을 보지 않고</b> 늘 그려 왔다. Paint 가
    이제 그 값을 보므로(아래), 여기서 기본을 True 로 세워 두지 않으면 <b>모든 목록의
    테두리가 사라진다</b> — 끄개를 살리려다 기본 모양을 바꾸는 셈이 된다.
    주의: <c>InitDefaults</c> 는 <b>현재값과 기본값을 함께</b> 세운다 — <c>stored</c> 판정이
      「기본과 다른가」라서, 이걸로 세워야 <c>.dfm</c> 에 군더더기가 안 실린다. }
  Border.InitDefaults(True, bscRectangle, clNone, 0);

  FItems := TListItems.Create(Self);
  FImagesLink := TImageListLink.Create(Self);
  FImagesLink.OnChange := ImagesLinkChanged;
  FHeaderButtons := TStringList.Create;
  FShowHeader := False;
  FShowFooter := False;
  FScrollBarOverlay := True;
  FHoverButton := -1;
  FHoverHeader := False;
  { FIconSize / FItemHeight 는 물리 픽셀로 보관 — ChangeScale 에서 재계산 }
  { 색 기본값 — clNone 이면 기존 accent + 알파 렌더 그대로(회귀 0). }
  FHoverColor := clNone;
  FSelectionColor := clNone;
  FIconSize := MulDiv(CIconSizeLogical, CurrentPPI, 96);
  FItemHeight := MulDiv(CItemHeightLogical, CurrentPPI, 96);
  FTextPadding := CTextPadLogical;
  FSeparatorMode := lsmNone;
  FSeparatorEvery := 5;
  FSeparatorColor := clNone;
  FHoverIndex := -1;
  CurrentRow := -1;
  AnchorRow := -1;
  FAllowDragReorder := False;
  FConfirmDelete := False;
  FShowDeleteButton := False;
  FDragIndex := -1;
  FDropIndex := -1;
  FIsDragging := False;
  ShowHint := True;
  TabStop := True;
  Width := 200;
  Height := 100;
end;

destructor TCustomListBox.Destroy;
begin
  { 주의: 파사드를 아이템보다 먼저 지운다 — 반대로 하면 TStrings 소멸자가 이미 없는
    컬렉션을 만진다. }
  FreeAndNil(FStrings);
  FreeAndNil(FItems);
  FreeAndNil(FImagesLink);
  FreeAndNil(FHeaderButtons);
  { 가상 모드 재사용 객체 — 컬렉션에 속하지 않으므로 직접 해제한다(Create(nil) 로 만들었다). }
  FreeAndNil(FScratchItem);

  inherited;
end;

function TCustomListBox.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TCustomListBox.SetHoverColor(AValue: TColor);
begin
  if FHoverColor <> AValue then
  begin
    FHoverColor := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetSelectionColor(AValue: TColor);
begin
  if FSelectionColor <> AValue then
  begin
    FSelectionColor := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TCustomListBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

procedure TCustomListBox.SetSeparatorMode(const AValue: TListSeparatorMode);
begin
  if FSeparatorMode <> AValue then
  begin
    FSeparatorMode := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetSeparatorEvery(const AValue: Integer);
begin
  if FSeparatorEvery <> AValue then
  begin
    FSeparatorEvery := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetSeparatorColor(const AValue: TColor);
begin
  if FSeparatorColor <> AValue then
  begin
    FSeparatorColor := AValue;
    Invalidate;
  end;
end;

{ AIndex 항목 <b>아래</b>에 구분선을 그을지. }
function TCustomListBox.NeedsSeparatorAfter(AIndex: Integer): Boolean;
begin
  Result := False;

  if FSeparatorMode = lsmNone then
  begin
    Exit;
  end;

  { 마지막 항목 아래에는 긋지 않는다 — 목록 테두리와 겹쳐 두 줄로 보인다. }
  if AIndex >= ItemCount - 1 then
  begin
    Exit;
  end;

  { 이미 구획을 나타내는 항목 앞뒤로는 긋지 않는다(선이 겹친다). }
  if ItemAt(AIndex).IsSeparator or ItemAt(AIndex).IsGroupHeader or
     ItemAt(AIndex + 1).IsSeparator or ItemAt(AIndex + 1).IsGroupHeader then
  begin
    Exit;
  end;

  if FSeparatorMode = lsmAlways then
  begin
    Exit(True);
  end;

  if FSeparatorEvery < 1 then
  begin
    Exit;
  end;

  Result := ((AIndex + 1) mod FSeparatorEvery) = 0;
end;

procedure TCustomListBox.DoCancel;
begin
  if Assigned(FOnCancel) then
  begin
    FOnCancel(Self);
  end;
end;

procedure TCustomListBox.DoDblClickItem(AIndex: Integer);
begin
  if Assigned(FOnDblClickItem) then
  begin
    FOnDblClickItem(Self, AIndex);
  end;
end;

procedure TCustomListBox.DoSelect(AIndex: Integer);
begin
  { 주의: 선택이 바뀐 것을 보조기술에 알린다 — 올리지 않으면 이전 항목을 계속 읽는다. }
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);

  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self, AIndex);
  end;
end;

procedure TCustomListBox.SetSelectedIndex(AValue: Integer);
begin
  { 주의: 범위 밖은 <b>선택 없음(-1)</b> 으로 떨어뜨린다. 빈 목록에 0 이 남으면 뒤이어
    Objects[0] 을 읽는 코드가 터진다. }
  if (AValue < 0) or (not Assigned(FItems)) or (AValue >= ItemCount) then
  begin
    AValue := -1;
  end;

  if AValue = CurrentRow then
  begin
    Exit;
  end;

  CurrentRow := AValue;

  { 주의: <b>고른 것은 보여야 한다 — 세터도 예외가 아니다.</b> 글쇠로 옮기는 길
    (<c>SelectByKey</c>)과 접근성 길(<c>SelectItemByUIA</c>)처럼 이 세터도
    <see cref="EnsureItemVisible"/> 을 부른다 — 빠지면 코드가 선택을 옮길 때 표시는 바뀌는데
    목록은 제자리에 남는다.
    주의: <b>부르는 쪽이 기억해야 하는 규칙은 언젠가 잊힌다</b> — 같은 일을 하는 세 길은 같은
    결과를 내야 한다.
    주의: <c>csLoading</c> 에서는 건너뛴다: 스트리밍 도중에는 크기가 아직 정해지지 않아 엉뚱한
    자리로 굴러간다(로드가 끝나면 어차피 다시 그려진다). }
  if not (csLoading in ComponentState) then
  begin
    EnsureItemVisible(CurrentRow);
  end;

  { 주의: OnSelect 는 부르지 않는다 — 코드가 고른 것과 사용자가 고른 것을 섞으면
    핸들러가 두 번 돌거나 재진입한다. 화면만 갱신한다. }
  Invalidate;
end;

procedure TCustomListBox.Loaded;
begin
  inherited;

  if FSorted then
    SortItems;
end;

procedure TCustomListBox.SetSorted(AValue: Boolean);
begin
  if FSorted = AValue then
    Exit;

  FSorted := AValue;
  if FSorted and not (csLoading in ComponentState) then
    SortItems;
end;

{ an item added to a sorted list: to its place among the items between the headers and the lines around it }
procedure TCustomListBox.PlaceSorted(AItem: TListItem);
begin
  if not FSorted or (csLoading in ComponentState) or AItem.IsGroupHeader or AItem.IsSeparator then
    Exit;

  var LAt := AItem.Index;
  var LFirst := LAt;
  while (LFirst > 0) and not (FItems[LFirst - 1].IsGroupHeader or FItems[LFirst - 1].IsSeparator) do
    Dec(LFirst);
  var LLast := LAt;
  while (LLast < FItems.Count - 1) and not (FItems[LLast + 1].IsGroupHeader or FItems[LLast + 1].IsSeparator) do
    Inc(LLast);

  { among the others: after those equal to it }
  var LPlace := LFirst;
  var LAfter := LLast;
  while LPlace < LAfter do
  begin
    var LMiddle := (LPlace + LAfter) div 2;
    var LOther := FItems[if LMiddle < LAt then LMiddle else LMiddle + 1];
    if AnsiCompareText(LOther.Caption, AItem.Caption) <= 0 then
      LPlace := LMiddle + 1
    else
      LAfter := LMiddle;
  end;

  if LPlace <> LAt then
    AItem.Index := LPlace;
end;

procedure TCustomListBox.SortItems;
begin
  FItems.BeginUpdate;
  try
    var LFirst := 0;
    while LFirst < FItems.Count do
    begin
      var LRun := TList<TListItem>.Create;
      try
        while (LFirst + LRun.Count < FItems.Count) and not FItems[LFirst + LRun.Count].IsGroupHeader and
          not FItems[LFirst + LRun.Count].IsSeparator do
          LRun.Add(FItems[LFirst + LRun.Count]);
        LRun.Sort(TComparer<TListItem>.Construct(function(const ALeft, ARight: TListItem): Integer
          begin
            Result := AnsiCompareText(ALeft.Caption, ARight.Caption);
            if Result = 0 then
              Result := ALeft.ID - ARight.ID;
          end));
        for var I := 0 to LRun.Count - 1 do
          LRun[I].Index := LFirst + I;
        LFirst := LFirst + LRun.Count + 1;
      finally
        LRun.Free;
      end;
    end;
  finally
    FItems.EndUpdate;
  end;
end;

procedure TCustomListBox.SetItems(AValue: TListItems);
begin
  FItems.Assign(AValue);
end;

function TCustomListBox.Add(const ACaption: string; const AIconName: string): TListItem;
begin
  Result := FItems.Add(ACaption, AIconName);
  UpdateContentSize;
end;

function TCustomListBox.AddGroupHeader(const ACaption: string): TListItem;
begin
  { 머리글인 것을 먼저 — 이름을 얻을 때 정렬한 목록이 항목으로 보고 옮기지 않게 }
  Result := FItems.Add;
  Result.IsGroupHeader := True;
  Result.Caption := ACaption;
  Result.Enabled := False;   { 키보드 이동에서도 건너뛴다 }
  UpdateContentSize;
end;

function TCustomListBox.AddSeparator: TListItem;
begin
  Result := FItems.Add;
  Result.IsSeparator := True;
  UpdateContentSize;
end;

function TCustomListBox.AddItem(const ACaption, AValue: string; const AIconName: string): TListItem;
begin
  Result := Add(ACaption, AIconName);
  Result.Value := AValue;
end;

{$REGION 'TListBoxStrings'}
constructor TListBoxStrings.Create(AOwner: TCustomListBox);
begin
  inherited Create;

  FOwner := AOwner;
end;

function TListBoxStrings.Get(AIndex: Integer): string;
begin
  { 가상 목록의 줄은 앱에게 묻는다. 없는 번호는 컬렉션이 예외로 답한다 }
  Result := if FOwner.VirtualMode and (AIndex >= 0) and (AIndex < FOwner.ItemCount) then
    FOwner.ItemAt(AIndex).Caption else FOwner.Items[AIndex].Caption;
end;

function TListBoxStrings.GetCount: Integer;
begin
  Result := FOwner.ItemCount;
end;

function TListBoxStrings.GetObject(AIndex: Integer): TObject;
begin
  Result := if FOwner.VirtualMode and (AIndex >= 0) and (AIndex < FOwner.ItemCount) then
    FOwner.ItemObject(AIndex) else FOwner.Items[AIndex].Data;
end;

procedure TListBoxStrings.Put(AIndex: Integer; const AValue: string);
begin
  FOwner.Items[AIndex].Caption := AValue;
end;

procedure TListBoxStrings.PutObject(AIndex: Integer; AValue: TObject);
begin
  FOwner.Items[AIndex].Data := AValue;
end;

procedure TListBoxStrings.SetUpdateState(AUpdating: Boolean);
begin
  if AUpdating then
  begin
    FOwner.Items.BeginUpdate;
  end
  else
  begin
    FOwner.Items.EndUpdate;
    FOwner.Invalidate;
  end;
end;

procedure TListBoxStrings.Clear;
begin
  FOwner.Items.Clear;
  if FOwner.VirtualMode then
  begin
    FOwner.VirtualCount := 0;
  end;

  FOwner.Invalidate;
end;

procedure TListBoxStrings.Delete(AIndex: Integer);
begin
  FOwner.RemoveItemAt(AIndex);
end;

function TListBoxStrings.Add(const AValue: string): Integer;
begin
  { 넣어도 보이지 않는다 — 조용히 받지 않는다 }
  if not FOwner.CanModifyItems then
  begin
    raise EInvalidOperation.Create(SListBoxVirtualItems);
  end;

  Result := FOwner.Items.Add(AValue).Index;
  FOwner.Invalidate;
end;

procedure TListBoxStrings.Insert(AIndex: Integer; const AValue: string);
begin
  if not FOwner.CanModifyItems then
  begin
    raise EInvalidOperation.Create(SListBoxVirtualItems);
  end;

  FOwner.InsertItemAt(AIndex, AValue);
end;
{$ENDREGION}

function TCustomListBox.Strings: TStrings;
begin
  if not Assigned(FStrings) then
  begin
    FStrings := TListBoxStrings.Create(Self);
  end;

  Result := FStrings;
end;

function TCustomListBox.GetSelected(AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit(False);
  end;

  { 단일 선택에서는 SelectedIndex 가 곧 선택이다 — 두 축을 따로 두면 어긋난다. }
  if not FMultiSelect then
  begin
    Exit(AIndex = CurrentRow);
  end;

  Result := ItemAt(AIndex).Selected;
end;

function TCustomListBox.ItemCount: Integer;
begin
  if VirtualMode then
  begin
    Result := FVirtualCount;
  end
  else
  begin
    Result := FItems.Count;
  end;
end;

function TCustomListBox.ItemAt(AIndex: Integer): TListItem;
begin
  if not VirtualMode then
  begin
    { 보통 모드 — FItems 를 그대로 쓴다. }
    if (AIndex >= 0) and (AIndex < FItems.Count) then
    begin
      Exit(FItems[AIndex]);
    end;
  end;

  { 가상 모드(또는 범위 밖) — 재사용 객체를 비우고 이벤트에 묻는다.
    주의: 비우지 않으면 이벤트가 채우지 않은 값에 <b>직전 줄의 것</b>이 남는다. }
  if FScratchItem = nil then
  begin
    FScratchItem := TListItem.Create(nil);
  end;

  FScratchItem.Caption := '';
  FScratchItem.Description := '';
  FScratchItem.HasValue := False;
  FScratchItem.ImageIndex := -1;
  FScratchItem.IconName := '';
  FScratchItem.IsSeparator := False;
  FScratchItem.IsGroupHeader := False;
  FScratchItem.Enabled := True;
  FScratchItem.Locked := False;
  FScratchItem.Height := 0;
  FScratchItem.Data := nil;

  { 선택·체크는 컨트롤이 들고 있는 값이다 — 이벤트가 덮어써도 다음 호출에 다시 세운다. }
  FScratchItem.Selected := (AIndex >= 0) and (AIndex <= High(FVirtSelected)) and FVirtSelected[AIndex];
  FScratchItem.Checked := (AIndex >= 0) and (AIndex <= High(FVirtChecked)) and FVirtChecked[AIndex];

  if (AIndex >= 0) and (AIndex < FVirtualCount) and Assigned(FOnData) then
  begin
    var LText := '';
    FOnData(Self, AIndex, LText);
    FScratchItem.Caption := LText;
  end;

  if (AIndex >= 0) and (AIndex < FVirtualCount) and Assigned(FOnGetItem) then
  begin
    FOnGetItem(Self, AIndex, FScratchItem);

    { 이벤트가 실수로 바꿔도 컨트롤이 보관한 값이 이긴다 — 선택 상태의 진실원본은 하나다. }
    FScratchItem.Selected := (AIndex <= High(FVirtSelected)) and FVirtSelected[AIndex];
    FScratchItem.Checked := (AIndex <= High(FVirtChecked)) and FVirtChecked[AIndex];
  end;

  Result := FScratchItem;
end;

function TCustomListBox.VirtualMode: Boolean;
begin
  Result := (FVirtualCount > 0) or (FStyle in [lbVirtual, lbVirtualOwnerDraw]);
end;

function TCustomListBox.OnlyTexts: Boolean;
begin
  Result := VirtualMode and not Assigned(FOnGetItem);
end;

function TCustomListBox.OwnerDrawStyle: Boolean;
begin
  Result := FStyle in [lbOwnerDrawFixed, lbOwnerDrawVariable, lbVirtualOwnerDraw];
end;

procedure TCustomListBox.SetStyle(AValue: TListBoxStyle);
begin
  if FStyle = AValue then
  begin
    Exit;
  end;

  var LWasVirtual := FStyle in [lbVirtual, lbVirtualOwnerDraw];
  FStyle := AValue;
  if LWasVirtual <> (FStyle in [lbVirtual, lbVirtualOwnerDraw]) then
  begin
    if LWasVirtual then
    begin
      VirtualCount := 0;
    end;

    { 다른 목록이 보인다 — 번호가 남으면 남의 줄을 가리킨다 }
    if (FVirtualCount = 0) and not (csLoading in ComponentState) then
    begin
      CurrentRow := -1;
      AnchorRow := -1;
    end;
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TCustomListBox.SetCount(AValue: Integer);
begin
  if AValue = FVirtualCount then
  begin
    if VirtualMode then
    begin
      VirtualItemsChanged;
      Exit;
    end;
  end;

  if not SetVirtualItemCount(AValue) then
  begin
    raise EInvalidOperation.Create(SListBoxCountNotVirtual);
  end;
end;

procedure TCustomListBox.SetOnDrawItem(const AValue: TDrawItemEvent);
begin
  FOnDrawItem := AValue;
  Invalidate;
end;

procedure TCustomListBox.SetOnMeasureItem(const AValue: TMeasureItemEvent);
begin
  FOnMeasureItem := AValue;
  UpdateContentSize;
end;

function TCustomListBox.DataFind(const AText: string): Integer;
begin
  Result := FOnDataFind(Self, AText);
  if (Result < 0) or (Result >= ItemCount) then
  begin
    Result := -1;
  end;
end;

function TCustomListBox.ItemObject(AIndex: Integer): TObject;
begin
  Result := ItemAt(AIndex).Data;
  if VirtualMode and Assigned(FOnDataObject) and (AIndex >= 0) and (AIndex < FVirtualCount) then
  begin
    FOnDataObject(Self, AIndex, Result);
  end;
end;

procedure TCustomListBox.DrawItem(AIndex: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  if Assigned(FOnDrawItem) then
  begin
    FOnDrawItem(Self, AIndex, ARect, AState);
    Exit;
  end;

  Canvas.FillRect(ARect);
  if (AIndex >= 0) and (AIndex < ItemCount) then
  begin
    Canvas.TextOut(ARect.Left + 2, ARect.Top, ItemAt(AIndex).Caption);
  end;
end;

procedure TCustomListBox.MeasureItem(AIndex: Integer; var AHeight: Integer);
begin
  if Assigned(FOnMeasureItem) then
  begin
    FOnMeasureItem(Self, AIndex, AHeight);
  end;
end;

procedure TCustomListBox.SetItemSelected(AIndex: Integer; AValue: Boolean);
begin
  if VirtualMode then
  begin
    if (AIndex >= 0) and (AIndex <= High(FVirtSelected)) then
    begin
      FVirtSelected[AIndex] := AValue;
    end;

    Exit;
  end;

  if (AIndex >= 0) and (AIndex < FItems.Count) then
  begin
    FItems[AIndex].Selected := AValue;
  end;
end;

procedure TCustomListBox.SetItemChecked(AIndex: Integer; AValue: Boolean);
begin
  if VirtualMode then
  begin
    if (AIndex >= 0) and (AIndex <= High(FVirtChecked)) then
    begin
      FVirtChecked[AIndex] := AValue;
    end;

    Exit;
  end;

  if (AIndex >= 0) and (AIndex < FItems.Count) then
  begin
    FItems[AIndex].Checked := AValue;
  end;
end;

procedure TCustomListBox.VirtualItemsChanged;
begin
  FItemTopsValid := False;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomListBox.SetVirtualCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FVirtualCount = AValue then
  begin
    Exit;
  end;

  FVirtualCount := AValue;
  FItemTopsValid := False;

  { 상태 배열을 새 길이에 맞춘다 — 줄이면 뒤쪽 상태는 버려진다(문서에 적어 둔 그대로). }
  SetLength(FVirtSelected, FVirtualCount);
  SetLength(FVirtChecked, FVirtualCount);

  CurrentRow := -1;
  UpdateContentSize;
  Invalidate;
end;

function TCustomListBox.PreparePrint(const APage: TPrintPageInfo): Integer;
const
  PRINT_ROW_H = 18;   { 인쇄 줄 높이(논리 단위) — 화면 DPI 와 무관하게 종이 기준 }
begin
  FPrintRowsPerPage := 0;

  if APage.ContentRect.Height <= 0 then
  begin
    Exit(0);
  end;

  FPrintRowsPerPage := Trunc(APage.ContentRect.Height / PRINT_ROW_H);
  if (FPrintRowsPerPage <= 0) or (ItemCount = 0) then
  begin
    Exit(0);
  end;

  Result := (ItemCount + FPrintRowsPerPage - 1) div FPrintRowsPerPage;
end;

procedure TCustomListBox.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
const
  PRINT_ROW_H = 18;
  PRINT_FONT_PT = 9;
begin
  if FPrintRowsPerPage <= 0 then
  begin
    Exit;
  end;

  ACanvas.SetFont(Font.Name, PRINT_FONT_PT);

  var LFirst := (APage.PageIndex - 1) * FPrintRowsPerPage;
  var LLast := LFirst + FPrintRowsPerPage - 1;
  if LLast >= ItemCount then
  begin
    LLast := ItemCount - 1;
  end;

  var LY := APage.ContentRect.Top;
  for var I := LFirst to LLast do
  begin
    var LItem := ItemAt(I);

    { 구분선은 글자가 없으므로 선으로 그린다 — 빈 줄만 남으면 목록이 끊긴 것처럼 보인다. }
    if LItem.IsSeparator then
    begin
      ACanvas.DrawLine(APage.ContentRect.Left, LY + PRINT_ROW_H / 2,
        APage.ContentRect.Right, LY + PRINT_ROW_H / 2, TColorArgb.FromColor(clGray), 0.5);
    end
    else
    begin
      var LText := LItem.Caption;
      if FShowCheckBoxes then
      begin
        if LItem.Checked then
        begin
          LText := '[v] ' + LText;
        end
        else
        begin
          LText := '[ ] ' + LText;
        end;
      end;

      ACanvas.DrawText(LText, APage.ContentRect.Left, LY, TColorArgb.FromColor(clBlack));
    end;

    LY := LY + PRINT_ROW_H;
  end;
end;

function TCustomListBox.CanModifyItems: Boolean;
begin
  { 가상 모드는 항목을 앱이 들고 있다 — 컨트롤이 지우거나 옮길 수 없다. }
  Result := not VirtualMode;
end;

procedure TCustomListBox.SelectAll;
begin
  if not FMultiSelect then
  begin
    Exit;
  end;

  { 주의: TListItems 에는 타입이 실린 열거자가 없다(TCollection 기본 열거자는 TCollectionItem
    을 준다) — 인덱스로 돈다. }
  for var I := 0 to ItemCount - 1 do
  begin
    { 구분선은 고를 수 있는 항목이 아니다 — 선택 집합에 넣으면 지우기·복사 같은 조작이
      선만 그어진 빈 줄까지 대상으로 삼는다. }
    SetItemSelected(I, not ItemAt(I).IsSeparator);
  end;

  Invalidate;
end;

procedure TCustomListBox.ClearSelection;
begin
  for var I := 0 to ItemCount - 1 do
  begin
    SetItemSelected(I, False);
  end;

  Invalidate;
end;

procedure TCustomListBox.SetSelected(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit;
  end;

  { 주의: <b>필드가 아니라 프로퍼티를 지난다.</b> <c>CurrentRow</c> 에 바로 쓰면
    <see cref="SelectedIndex"/> 세터가 하는 일(보이는 데까지 끌어오기·다시 그리기)을 통째로
    건너뛰어, 같은 「고르기」인데 어느 길로 들어오느냐에 따라 결과가 달라진다. }
  if not FMultiSelect then
  begin
    if AValue then
    begin
      SelectedIndex := AIndex;
    end
    else
    if CurrentRow = AIndex then
    begin
      SelectedIndex := -1;
    end;

    Exit;
  end;

  SetItemSelected(AIndex, AValue);

  { 여럿 고르는 중에도 <b>커서 행</b>은 방금 켠 것으로 옮긴다 — 글쇠가 이어서 움직일 자리다. }
  if AValue then
  begin
    SelectedIndex := AIndex;
  end;

  { 주의: <c>Invalidate</c> 는 여기 남는다 — 위 세터는 커서 행이 그대로면 일찍 나가는데,
    <b>항목의 선택 표시</b>는 그와 무관하게 바뀌었다(끄는 경우가 늘 그렇다). }
  Invalidate;
end;

procedure TCustomListBox.SetMultiSelect(AValue: Boolean);
begin
  if FMultiSelect = AValue then
  begin
    Exit;
  end;

  FMultiSelect := AValue;

  { 주의: 끄면 선택을 하나로 정리한다 — 여럿 켜진 채로 두면 화면과 SelectedIndex 가 어긋난다. }
  if not FMultiSelect then
  begin
    for var I := 0 to ItemCount - 1 do
    begin
      SetItemSelected(I, I = CurrentRow);
    end;
  end;

  Invalidate;
end;

function TCustomListBox.SelectedCount: Integer;
begin
  if not FMultiSelect then
  begin
    if (CurrentRow >= 0) and (CurrentRow < ItemCount) then
    begin
      Exit(1);
    end;

    Exit(0);
  end;

  Result := 0;
  for var I := 0 to ItemCount - 1 do
  begin
    if ItemAt(I).Selected then
    begin
      Inc(Result);
    end;
  end;
end;

function TCustomListBox.DeleteSelected: Integer;
begin
  Result := 0;

  { 가상 모드는 지울 대상이 없다 — 0 을 돌려주어 호출자가 알 수 있게 한다. }
  if not CanModifyItems then
  begin
    Exit;
  end;

  { 주의: 뒤에서부터 — 앞에서 지우면 남은 것의 인덱스가 밀린다. }
  for var I := ItemCount - 1 downto 0 do
  begin
    if GetSelected(I) then
    begin
      FItems.Delete(I);
      Inc(Result);
    end;
  end;

  if Result > 0 then
  begin
    CurrentRow := -1;
    Invalidate;
  end;
end;

function TCustomListBox.DeleteAndSelectNext: Integer;
begin
  { a virtual list has no items of its own to delete }
  if not CanModifyItems then
    Exit(0);

  var First := 0;
  while (First < ItemCount) and not GetSelected(First) do
    Inc(First);
  if First = ItemCount then
    Exit(0);

  { the item that will be chosen, found while the numbers still are what they were }
  var Neighbour: TListItem := nil;
  for var I := First + 1 to ItemCount - 1 do
    if IsPickable(I) and not GetSelected(I) then
    begin
      Neighbour := FItems[I];
      Break;
    end;
  if Neighbour = nil then
    for var I := First - 1 downto 0 do
      if IsPickable(I) then
      begin
        Neighbour := FItems[I];
        Break;
      end;

  Result := DeleteSelected;
  if Neighbour = nil then
    Exit;

  SetSelectedIndex(Neighbour.Index);
  if FMultiSelect then
  begin
    Neighbour.Selected := True;
    AnchorRow := Neighbour.Index;
  end;
end;

procedure TCustomListBox.LoadFromJson(const AJson, ANameKey, AValueKey, AIconKey: string);
begin
  ReplaceItems(ParseListItems(AJson, ANameKey, AValueKey, AIconKey));
end;

procedure TCustomListBox.LoadFromJson(AItems: TJsonArray; const ANameKey, AValueKey, AIconKey: string);
begin
  ReplaceItems(ParseListItems(AItems, ANameKey, AValueKey, AIconKey));
end;

procedure TCustomListBox.ReplaceItems(const AItems: TJsonListItems);

  { AItem in the new list; -1 when it is gone. APlain: no item had a value, the captions stand for them }
  function PlaceOf(AReloaded: TReloadedItems; const AItem: TJsonListItem; APlain: Boolean): Integer;
  begin
    Result := if APlain then AReloaded.FindPlain(AItem.Caption) else AReloaded.Find(AItem.Caption, AItem.Value);
  end;

  function Remember(AItem: TListItem): TJsonListItem;
  begin
    Result.Caption := AItem.Caption;
    Result.Value := AItem.Value;
    Result.IconName := '';
  end;

begin
  if not CanModifyItems then
    raise EInvalidOperation.Create(SListBoxVirtualItems);

  var Plain := True;
  var ChosenItems := autofree TList<TJsonListItem>.Create;
  var CheckedItems := autofree TList<TJsonListItem>.Create;
  for var I := 0 to FItems.Count - 1 do
  begin
    var ListItem := FItems[I];
    if ListItem.IsSeparator or ListItem.IsGroupHeader then
      Continue;
    if ListItem.Value <> '' then
      Plain := False;
    if ListItem.Selected then
      ChosenItems.Add(Remember(ListItem));
    if ListItem.Checked then
      CheckedItems.Add(Remember(ListItem));
  end;
  var OldIndex := CurrentRow;
  var Current: TJsonListItem;
  if OldIndex >= FItems.Count then
    OldIndex := -1;
  if OldIndex >= 0 then
    Current := Remember(FItems[OldIndex]);

  FItems.BeginUpdate;
  try
    CurrentRow := -1;
    AnchorRow := -1;
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    FItems.Clear;
    { sorted once at the end, not at every item }
    var WasSorted := FSorted;
    FSorted := False;
    try
      for var I := 0 to High(AItems) do
        FItems.Add(AItems[I].Caption, AItems[I].IconName).Value := AItems[I].Value;
    finally
      FSorted := WasSorted;
    end;
    if FSorted then
      SortItems;

    if (OldIndex >= 0) or (ChosenItems.Count > 0) or (CheckedItems.Count > 0) then
    begin
      var Reloaded := autofree TReloadedItems.Create;
      for var I := 0 to FItems.Count - 1 do
        Reloaded.Add(FItems[I].Caption, FItems[I].Value);
      if OldIndex >= 0 then
        CurrentRow := PlaceOf(Reloaded, Current, Plain);
      for var I := 0 to ChosenItems.Count - 1 do
      begin
        var Place := PlaceOf(Reloaded, ChosenItems[I], Plain);
        if Place >= 0 then
          FItems[Place].Selected := True;
      end;
      for var I := 0 to CheckedItems.Count - 1 do
      begin
        var Place := PlaceOf(Reloaded, CheckedItems[I], Plain);
        if Place >= 0 then
          FItems[Place].Checked := True;
      end;
    end;
  finally
    FItems.EndUpdate;
  end;

  { the chosen item has moved: shown, as SelectedIndex shows it }
  if (CurrentRow >= 0) and (CurrentRow <> OldIndex) and not (csLoading in ComponentState) then
    EnsureItemVisible(CurrentRow);
  ItemsReloaded;
end;

procedure TCustomListBox.ItemsReloaded;
begin
end;

function TCustomListBox.GetSelectedValue: string;
begin
  Result := '';
  if (CurrentRow >= 0) and (CurrentRow < ItemCount) then
  begin
    Result := ItemAt(CurrentRow).StoredValue;
  end;
end;

procedure TCustomListBox.SetSelectedValue(const AValue: string);
begin
  { 없는 값을 주면 선택을 푼다 — 엉뚱한 항목이 선택된 채로 남는 것보다 낫다. }
  SelectedIndex := IndexOfValue(AValue);
end;

function TCustomListBox.IndexOfValue(const AValue: string): Integer;
begin
  Result := FindItemValue(ItemCount, AValue,
    function(AIndex: Integer; out AItemValue: string): Boolean
    begin
      var LItem := ItemAt(AIndex);
      Result := not LItem.IsSeparator and not LItem.IsGroupHeader;
      if Result then
        AItemValue := LItem.StoredValue;
    end);
end;

function TCustomListBox.IndexOfNullValue: Integer;
begin
  Result := FindItemValue(ItemCount, '',
    function(AIndex: Integer; out AItemValue: string): Boolean
    begin
      var LItem := ItemAt(AIndex);
      Result := LItem.HasValue and not LItem.IsSeparator and not LItem.IsGroupHeader;
      if Result then
        AItemValue := LItem.Value;
    end);
end;

procedure TCustomListBox.AutoSize;
const
  MAX_ITEMS = 15;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 처음 MAX_ITEMS 개 항목의 누적 높이(구분선은 얇게) }
  var LCount := Min(ItemCount, MAX_ITEMS);
  var LH := 0;
  for var I := 0 to LCount - 1 do
  begin
    LH := LH + ItemHeightAt(I);
  end;

  if LH < FItemHeight then
  begin
    LH := FItemHeight;
  end;

  { 머리글·바닥글은 뷰포트를 먹으므로 높이에 더한다 — 안 더하면 그 띠가 마지막 줄을 가린다. }
  Height := LH + EffectiveHeaderHeight + EffectiveFooterHeight + MulDiv(2, CurrentPPI, 96);
end;

procedure TCustomListBox.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 물리 픽셀로 보관하는 행 높이/아이콘 크기를 새 배율에 맞게 재계산 }
  FIconSize := MulDiv(FIconSize, M, D);
  FItemHeight := MulDiv(FItemHeight, M, D);
  FScrollWidth := MulDiv(FScrollWidth, M, D);
  inherited;
end;

procedure TCustomListBox.Clear;
begin
  FItems.Clear;
  if FStyle in [lbVirtual, lbVirtualOwnerDraw] then
  begin
    VirtualCount := 0;
  end;

  FHoverIndex := -1;
  ChangeHotPart(NO_PART);
  CurrentRow := -1;
  ScrollTop := 0;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomListBox.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;

  { 머리글 호버도 함께 푼다 — 마우스가 나갔는데 버튼이 눌린 듯 남아 있으면 안 된다. }
  if (FHoverButton >= 0) or FHoverHeader then
  begin
    FHoverButton := -1;
    FHoverHeader := False;
    Invalidate;
  end;
end;

procedure TCustomListBox.EnsureItemVisible(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit;
  end;

  { 주의: 부모 창이 없으면 굴릴 창도 없다 — 아래 ClientHeight 가 핸들을 요구해 「no parent window」
    로 죽는다. 표준 TListBox 처럼 부모 없이도 항목·선택을 다룰 수 있어야 한다(선택 세터가 이 길을 탄다). }
  if not HandleAllocated and (not Assigned(Parent)) and (ParentWindow = 0) then
  begin
    Exit;
  end;

  if InColumns then
  begin
    { 늘어난 폭을 먼저 알린다 — 알리지 않은 자리로는 굴러가지 않는다 }
    EnsureItemTops;
    var LCell := ItemClientRect(AIndex);
    if LCell.Left < 0 then
    begin
      ScrollLeft := ScrollLeft + LCell.Left;
    end
    else
    if LCell.Right > ColumnArea.X then
    begin
      ScrollLeft := ScrollLeft + LCell.Right - ColumnArea.X;
    end;

    Exit;
  end;

  var LTop := 0;
  for var I := 0 to AIndex - 1 do
  begin
    LTop := LTop + ItemHeightAt(I);
  end;

  var LBottom := LTop + ItemHeightAt(AIndex);

  { 항목이 실제로 보이는 창은 머리글과 바닥글 사이다 — 그만큼 좁은 창으로 재지 않으면
    맨 아래 항목이 늘 띠 뒤에 절반쯤 숨는다. }
  var LView := ScrollViewportRect.Height;

  if LTop < ScrollTop then
  begin
    ScrollTop := LTop;
  end
  else
  if LBottom > ScrollTop + LView then
  begin
    ScrollTop := LBottom - LView;
  end;
end;

function TCustomListBox.DeleteButtonRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  { 주의: CanModifyItems 를 함께 본다 — 가상 모드에서 단추만 그려 두면 누르는 순간 터진다. }
  if not (FShowDeleteButton and CanModifyItems) then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= ItemCount) or (ItemAt(AIndex).IsSeparator or ItemAt(AIndex).IsGroupHeader) then
  begin
    Exit;
  end;

  { 주의: 행 위치는 ItemClientRect 한 곳에서만 구한다 — 여기서 AIndex * FItemHeight 로 따로
    셈하면 설명이 붙어 높이가 다른 행이나 머리글이 켜진 목록에서 버튼만 딴 자리에 놓인다. }
  var LTop := ItemClientRect(AIndex).Top;
  var LSize := MulDiv(14, CurrentPPI, 96);
  var LPad := MulDiv(FTextPadding, CurrentPPI, 96);

  { 스크롤바가 보이면 그 안쪽에 둔다 — 겹치면 버튼을 누를 수 없다. }
  var LRight := RowRight(AIndex) - LPad;

  Result := Rect(LRight - LSize, LTop + (FItemHeight - LSize) div 2,
    LRight, LTop + (FItemHeight + LSize) div 2);
end;

function TCustomListBox.GetContentHeight: Integer;
begin
  if InColumns then
  begin
    Exit(System.Math.Min(ColumnRows * FItemHeight, ColumnArea.Y));
  end;

  { 주의: 항목 높이만 센다 — 머리글·바닥글은 ScrollViewportRect 가 이미 뷰포트에서 덜어 냈다.
    여기서 또 더하면 두 번 세는 셈이라 끝까지 내려도 빈 자리가 남는다. }
  if EnsureItemTops then
  begin
    Exit(FItemTops[High(FItemTops)]);
  end;

  Result := 0;

  for var I := 0 to ItemCount - 1 do
  begin
    Result := Result + ItemHeightAt(I);
  end;
end;

function TCustomListBox.HeightForLines(ACount: Integer): Integer;
begin
  Result := EffectiveHeaderHeight + ACount * FItemHeight + EffectiveFooterHeight + 2;
end;

function TCustomListBox.UsualLines: Integer;
begin
  Result := 6;
end;

function TCustomListBox.EffectiveHeaderHeight: Integer;
begin
  if FShowHeader then
  begin
    { 주의: 공통 상수 — 머리글을 가진 컨트롤끼리 높이가 어긋나면 나란히 놨을 때 바로 티가 난다. }
    Result := MulDiv(HEADER_HEIGHT, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

function TCustomListBox.EffectiveFooterHeight: Integer;
begin
  if FShowFooter then
  begin
    Result := MulDiv(HEADER_HEIGHT, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

function TCustomListBox.ContentTop: Integer;
begin
  Result := EffectiveHeaderHeight - ScrollTop;
end;

function TCustomListBox.ContentBottom: Integer;
begin
  Result := ClientHeight - EffectiveFooterHeight;
end;

function TCustomListBox.ScrollViewportRect: TRect;
begin
  Result := Rect(0, EffectiveHeaderHeight, ClientWidth, ContentBottom);

  { 오버레이가 아니면 세로 바가 <b>자기 자리</b>를 차지한다 — 그 폭만큼 항목 영역을
    좁혀 글자가 바 밑으로 들어가지 않게 한다. 넘치지 않아 바가 없을 때는 좁히지
    않으므로 빈 홈이 남지 않는다. }
  if (not FScrollBarOverlay) and HasVScroll then
  begin
    Dec(Result.Right, EffectiveScrollBarWidth);
  end;

  { 가로 바도 같다 — 두면 마지막 항목이 바 밑에 남는다 }
  if (not FScrollBarOverlay) and (ContentExtent > 0) and HasHScroll then
  begin
    Dec(Result.Bottom, EffectiveScrollBarWidth);
  end;
end;

function TCustomListBox.ScrollBarBoundsRect: TRect;
begin
  { 바는 늘 가장자리에 붙는다(머리글·바닥글 사이). 뷰포트를 좁히는 것과 바를 어디에
    그리는지는 별개다 — 베이스가 두 사각형을 따로 두는 이유가 이것이다. }
  Result := Rect(0, EffectiveHeaderHeight, ClientWidth, ContentBottom);
end;

procedure TCustomListBox.SetScrollBarOverlay(const AValue: Boolean);
begin
  if FScrollBarOverlay = AValue then
  begin
    Exit;
  end;

  FScrollBarOverlay := AValue;

  // 주의: 자리를 비워 둔 띠에서 바를 숨기면 빈 홈만 남는다 — TTreeView.SetScrollBarOverlay 와 같은 짝.
  ScrollBarAutoHide := AValue;
  UpdateContentSize;   { 뷰포트 폭이 달라졌으니 스크롤 범위를 다시 잡는다 }
  Invalidate;
end;

procedure TCustomListBox.SetShowFooter(const AValue: Boolean);
begin
  if FShowFooter = AValue then
  begin
    Exit;
  end;

  FShowFooter := AValue;
  UpdateContentSize;   { 바닥글도 뷰포트를 먹으므로 스크롤 범위가 그만큼 늘어난다 }
  Invalidate;
end;

function TCustomListBox.CheckableCount: Integer;
begin
  // 보통 모드는 컬렉션이 유지하는 값. 가상 모드는 구분선 여부를 이벤트가 정하므로 센다.
  if not VirtualMode then
  begin
    Exit(FItems.FCheckableCount);
  end;

  if OnlyTexts then
  begin
    Exit(ItemCount);
  end;

  // 바닥글이 그릴 때마다 묻는다 — 누적 높이와 같은 주기로 한 번만 센다(HasAnyIcon 의 주의 참조).
  EnsureItemTops;
  if FVirtCheckableValid then
  begin
    Exit(FVirtCheckable);
  end;

  Result := 0;
  for var I := 0 to ItemCount - 1 do
  begin
    var LItem := ItemAt(I);
    if not (LItem.IsSeparator or LItem.IsGroupHeader) then
    begin
      Inc(Result);
    end;
  end;

  FVirtCheckable := Result;
  FVirtCheckableValid := True;
end;

function TCustomListBox.FooterCountText: string;
begin
  { 체크를 쓰는 목록이면 고른 수가 궁금하고, 아니면 몇 개인지가 궁금하다. }
  if FShowCheckBoxes then
  begin
    Result := Format(SLangDef('listbox.footer.selected', '선택 %d / %d'),
      [CheckedCount, CheckableCount]);
  end
  else
  begin
    Result := Format(SLangDef('listbox.footer.count', '항목 %d개'), [CheckableCount]);
  end;
end;

function TCustomListBox.HeaderRect: TRect;
begin
  Result := Rect(0, 0, ClientWidth, EffectiveHeaderHeight);
end;

procedure TCustomListBox.SetHeaderButtons(AValue: TStringList);
begin
  { 주의: 컬렉션 프로퍼티는 참조를 갈아끼우지 않고 Assign 한다 — 대입하면 소유자가 둘이 되어
    이중 해제가 난다. }
  FHeaderButtons.Assign(AValue);
  Invalidate;
end;

procedure TCustomListBox.SetShowHeader(const AValue: Boolean);
begin
  if FShowHeader = AValue then
  begin
    Exit;
  end;

  FShowHeader := AValue;
  UpdateContentSize;   { 머리글이 뷰포트를 먹으므로 스크롤 범위가 그만큼 늘어난다 }
  Invalidate;
end;

{ 머리글 오른쪽 사용자 버튼의 사각형. 오른쪽 끝에서부터 역순으로 배치한다. }
function TCustomListBox.HeaderButtonRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  var LH := EffectiveHeaderHeight;
  if (LH = 0) or (AIndex < 0) or (AIndex >= FHeaderButtons.Count) then
  begin
    Exit;
  end;

  { 주의: 재는 폰트를 그리는 폰트와 맞춘다. 이 함수는 Paint 밖(마우스 판정)에서도 불리는데,
    그때 남아 있던 폰트로 재면 히트 영역이 화면의 버튼과 어긋난다. }
  D2D.SetFont(Font.Name, Font.Size);

  var LPad := MulDiv(FTextPadding, CurrentPPI, 96);
  var LVPad := MulDiv(3, CurrentPPI, 96);
  var LGap := MulDiv(4, CurrentPPI, 96);
  var LBtnPad := MulDiv(8, CurrentPPI, 96);

  { 오른쪽 끝에서 이 버튼 앞의 버튼들 폭만큼 밀어 놓는다. }
  var LRight := ClientWidth - LPad;

  for var I := FHeaderButtons.Count - 1 downto AIndex + 1 do
  begin
    LRight := LRight - (D2D.TextWidth(FHeaderButtons[I]) + LBtnPad * 2) - LGap;
  end;

  var LW := D2D.TextWidth(FHeaderButtons[AIndex]) + LBtnPad * 2;
  Result := Rect(LRight - LW, LVPad, LRight, LH - LVPad);
end;

function TCustomListBox.HeaderButtonAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  if EffectiveHeaderHeight = 0 then
  begin
    Exit;
  end;

  for var I := 0 to FHeaderButtons.Count - 1 do
  begin
    if PtInRect(HeaderButtonRect(I), Point(AX, AY)) then
    begin
      Exit(I);
    end;
  end;
end;

{ 전부 / 일부 / 없음 을 3-상태 글리프로 옮긴다.
  주의: 셈의 분모는 <b>체크할 수 있는 항목</b>이다 — CheckAll 이 구분선·그룹 머리글을 건너뛰므로
  전체 개수로 재면 그 둘이 섞인 목록에서는 영영 '전부'에 닿지 못해 토글이 한쪽으로만 돈다. }
function TCustomListBox.HeaderCheckState: TCheckGlyphState;
begin
  var LTotal := CheckableCount;
  var LChecked := CheckedCount;

  if (LTotal = 0) or (LChecked = 0) then
  begin
    Result := cgsUnchecked;
  end
  else
  if LChecked = LTotal then
  begin
    Result := cgsChecked;
  end
  else
  begin
    Result := cgsIndeterminate;
  end;
end;

procedure TCustomListBox.ClickCheck;
begin
  { 재정의하는 쪽의 자리 }
end;

procedure TCustomListBox.ToggleAllFromHeader;
begin
  CheckAll(HeaderCheckState <> cgsChecked);

  { 사용자의 조작이므로 알린다. 항목 하나를 특정할 수 없으니 -1 을 넘긴다. }
  ClickCheck;
  if Assigned(FOnCheckClick) then
  begin
    FOnCheckClick(Self, -1);
  end;
end;

function TCustomListBox.CheckBoxWidth: Integer;
begin
  // 상자든 체크 표시든 왼쪽에 같은 폭의 자리를 낸다 — 둘은 그림만 다르다.
  // 스위치는 오른쪽에 놓이므로 왼쪽 자리를 내지 않는다(체크 표시를 함께 쓰는 경우만 뺀다).
  if not ((FShowCheckBoxes and (FCheckStyle = lcsCheckBox)) or FShowCheckMarks) then
  begin
    Exit(0);
  end;

  { 글리프 한 변 + 오른쪽 간격. 아이콘·텍스트가 이 폭만큼 밀린다. }
  Result := MulDiv(16 + CIconGapLogical, CurrentPPI, 96);
end;

function TCustomListBox.CheckedCount: Integer;
begin
  if not VirtualMode then
  begin
    Exit(FItems.FCheckedCount);
  end;

  Result := 0;
  for var I := 0 to High(FVirtChecked) do
  begin
    if FVirtChecked[I] then
    begin
      Inc(Result);
    end;
  end;
end;

procedure TCustomListBox.CheckAll(AChecked: Boolean);
begin
  for var I := 0 to ItemCount - 1 do
  begin
    if not (ItemAt(I).IsSeparator or ItemAt(I).IsGroupHeader) then
    begin
      SetItemChecked(I, AChecked);
    end;
  end;

  Invalidate;
end;

procedure TCustomListBox.ClearChecks;
begin
  for var I := 0 to ItemCount - 1 do
  begin
    SetItemChecked(I, False);
  end;

  Invalidate;
end;

procedure TCustomListBox.SetShowCheckMarks(const AValue: Boolean);
begin
  if FShowCheckMarks <> AValue then
  begin
    FShowCheckMarks := AValue;
    UpdateContentSize;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetShowCheckBoxes(const AValue: Boolean);
begin
  if FShowCheckBoxes <> AValue then
  begin
    FShowCheckBoxes := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetCheckStyle(const AValue: TListCheckStyle);
begin
  if FCheckStyle <> AValue then
  begin
    FCheckStyle := AValue;
    UpdateContentSize;
    Invalidate;
  end;
end;

function TCustomListBox.SwitchReserveWidth: Integer;
begin
  if not (FShowCheckBoxes and (FCheckStyle = lcsSwitch)) then
  begin
    Exit(0);
  end;

  Result := MulDiv(CSwitchWLogical + CIconGapLogical, CurrentPPI, 96);

  if FShowDeleteButton and CanModifyItems then
  begin
    Result := Result + MulDiv(14 + CIconGapLogical, CurrentPPI, 96);
  end;
end;

function TCustomListBox.SwitchRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  if not (FShowCheckBoxes and (FCheckStyle = lcsSwitch)) then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= ItemCount) or ItemAt(AIndex).IsSeparator or ItemAt(AIndex).IsGroupHeader then
  begin
    Exit;
  end;

  var LW := MulDiv(CSwitchWLogical, CurrentPPI, 96);
  var LH := MulDiv(CSwitchHLogical, CurrentPPI, 96);
  var LTop := ItemClientRect(AIndex).Top;

  { 주의: 삭제(x) 단추와 같은 오른쪽 끝을 쓴다(DeleteButtonRect) — 둘 다 켜졌으면 x 가 바깥이다. }
  var LRight := RowRight(AIndex) - MulDiv(FTextPadding, CurrentPPI, 96);
  if FShowDeleteButton and CanModifyItems then
  begin
    LRight := LRight - MulDiv(14 + CIconGapLogical, CurrentPPI, 96);
  end;

  { 제목 줄 기준 세로 가운데 — 체크 상자·아이콘과 같은 규칙. }
  Result := Rect(LRight - LW, LTop + (FItemHeight - LH) div 2, LRight, LTop + (FItemHeight - LH) div 2 + LH);
end;

function TCustomListBox.GetTextLeft: Integer;
begin
  { 주의: 체크 상자 폭을 여기 한 곳에서 더한다 — 아이콘·텍스트·설명이 모두 이 값을 쓰므로
    한 줄만 고치면 셋이 함께 밀린다. }
  Result := MulDiv(FTextPadding, CurrentPPI, 96) + CheckBoxWidth;

  if HasAnyIcon then
  begin
    Result := Result + FIconSize + MulDiv(CIconGapLogical, CurrentPPI, 96);
  end;
end;

function TCustomListBox.HasAnyIcon: Boolean;
begin
  { 주의: Paint 가 매번 부른다 — 보통 모드는 결과를 캐시한다. 아이콘 없는 목록이면 매 그리기가
    전체 항목을 훑었다(호버 한 번에도). 항목이 바뀌면 UpdateContentSize, 이미지 리스트가
    바뀌면 ImagesLinkChanged 가 버린다.
    주의: 가상 모드도 캐시한다. 캐시하지 않으면 아이콘 없는 목록은 그릴 때마다 전 항목을 이벤트로 묻는다
    (항목 10만 개면 마우스를 한 번 움직일 때마다 10만 번). 가상 항목의 아이콘 유무가 달라지면 높이와 마찬가지로
    VirtualItemsChanged 로 알린다. 누적 높이를 다시 짤 때 이 캐시도 함께 버려진다.
    항목은 한 번만 꺼낸다(ItemAt 이 OnGetItem 을 부르므로 두 번 꺼내면 이벤트도 두 번 돈다). }
  if OnlyTexts then
  begin
    Exit(False);
  end;

  if VirtualMode then
  begin
    EnsureItemTops;
  end;

  if FHasIconValid then
  begin
    Exit(FHasIconCache);
  end;

  Result := False;
  for var I := 0 to ItemCount - 1 do
  begin
    var LItem := ItemAt(I);
    if ItemIcon(FImagesLink.Images, LItem.ImageIndex, LItem.IconName) <> nil then
    begin
      Result := True;
      Break;
    end;
  end;

  FHasIconCache := Result;
  FHasIconValid := True;
end;

procedure TCustomListBox.ImagesLinkChanged(ASender: TObject);
begin
  FHasIconValid := False;
end;

function TCustomListBox.ItemHeightAt(AIndex: Integer): Integer;
begin
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit(FItemHeight);
  end;

  if OnlyTexts or FMeasuring or InColumns then
  begin
    Exit(FItemHeight);
  end;

  { 이미 물은 높이 — 그릴 때마다 줄마다 다시 묻지 않는다 }
  if (FStyle = lbOwnerDrawVariable) and FItemTopsValid and (Length(FItemTops) = ItemCount + 1) and
    (FItemTopsHeight = FItemHeight) and (FItemTopsPPI = CurrentPPI) then
  begin
    Exit(FItemTops[AIndex + 1] - FItemTops[AIndex]);
  end;

  { 가상 모드의 ItemAt 은 이벤트다 — 한 줄에 한 번만 묻는다 }
  var LItem := ItemAt(AIndex);

  { 항목이 자기 높이를 지정했으면 그것이 종류·설명보다 먼저다. }
  if LItem.Height > 0 then
  begin
    Exit(MulDiv(LItem.Height, CurrentPPI, 96));
  end;

  { 구분선만 얇다. 묶음 머리글은 글자가 있으니 보통 줄 높이다 — 구분선 높이로 두면 글자 위쪽이 잘린다.
    머리글은 캡션만 그리므로 설명이 있어도 한 줄이다. }
  if LItem.IsSeparator then
  begin
    Exit(MulDiv(CSeparatorHLogical, CurrentPPI, 96));
  end;

  if LItem.IsGroupHeader then
  begin
    Exit(FItemHeight);
  end;

  if FStyle = lbOwnerDrawVariable then
  begin
    var LHeight := MulDiv(FItemHeight, 96, CurrentPPI);
    { 핸들러가 항목의 자리를 물어도 다시 들어오지 않게 }
    FMeasuring := True;
    try
      MeasureItem(AIndex, LHeight);
    finally
      FMeasuring := False;
    end;

    Exit(MulDiv(Max(1, LHeight), CurrentPPI, 96));
  end;

  Result := FItemHeight;

  { 설명이 있는 항목만 그만큼 높아진다 — 목록이 항목마다 높이를 물어 누적하므로
    한 목록 안에 한 줄짜리와 여러 줄짜리가 섞여 있어도 된다. }
  if LItem.Description <> '' then
  begin
    Inc(Result, DescLineCount(LItem.Description) *
      MulDiv(CDescHeightLogical, CurrentPPI, 96));
  end;
end;

function TCustomListBox.DescLineCount(const ADesc: string): Integer;
begin
  if ADesc = '' then
  begin
    Exit(0);
  end;

  { 주의: <br> 만 센다 — HTML 에서 줄을 나누는 것은 그 태그뿐이고, 날 개행은 공백이 된다
    (Vcl.HtmlText 의 규칙). 그래서 높이 계산과 실제 렌더가 같은 셈을 쓴다. }
  { 받는 꼴은 <br> · <br/> · <br /> (대소문자 무관) 셋이다. ToLower+Replace 두 번은
    그릴 때마다 보이는 항목 수만큼 문자열을 셋씩 새로 만들어서, 제자리에서 훑는다. }
  Result := 1;
  var LLen := Length(ADesc);
  var LPos := Pos('<', ADesc);
  while (LPos > 0) and (LPos + 3 <= LLen) do
  begin
    if CharInSet(ADesc[LPos + 1], ['b', 'B']) and CharInSet(ADesc[LPos + 2], ['r', 'R']) then
    begin
      var LTail := LPos + 3;
      if (LTail <= LLen) and (ADesc[LTail] = ' ') then
      begin
        Inc(LTail);
        // ' ' 뒤에는 반드시 '/' 가 와야 한다 — '<br >' 는 원래 규칙에서도 세지 않았다.
        if (LTail > LLen) or (ADesc[LTail] <> '/') then
        begin
          LTail := 0;
        end;
      end;

      if (LTail > 0) and (LTail <= LLen) and (ADesc[LTail] = '/') then
      begin
        Inc(LTail);
      end;

      if (LTail > 0) and (LTail <= LLen) and (ADesc[LTail] = '>') then
      begin
        Inc(Result);
      end;
    end;

    LPos := Pos('<', ADesc, LPos + 1);
  end;
end;

function TCustomListBox.ItemAtY(AY: Integer): Integer;
begin
  { 주의: 머리글 위·바닥글 아래는 항목이 아니다 — 먼저 잘라내지 않으면 음수 콘텐츠 Y 가
    0번 항목으로 읽혀, 머리글을 눌렀을 때 첫 항목이 선택된다. }
  if (AY < EffectiveHeaderHeight) or (AY >= ContentBottom) then
  begin
    Exit(-1);
  end;

  if InColumns then
  begin
    Exit(ItemAtPoint(0, AY));
  end;

  { 화면 Y → 콘텐츠 Y 로 변환. 누적 높이로 항목 인덱스 산출. }
  var LContentY := AY - ContentTop;
  if EnsureItemTops then
  begin
    Exit(ItemIndexAtContentY(LContentY));
  end;

  var LAcc := 0;
  for var I := 0 to ItemCount - 1 do
  begin
    LAcc := LAcc + ItemHeightAt(I);
    if LContentY < LAcc then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TCustomListBox.ItemAtPos(const APos: TPoint; AExisting: Boolean): Integer;
begin
  if not PtInRect(ClientRect, APos) or (APos.Y < EffectiveHeaderHeight) then
  begin
    Exit(-1);
  end;

  Result := ItemAtPoint(APos.X, APos.Y);
  if (Result < 0) and not AExisting then
  begin
    Result := ItemCount;
  end;
end;

procedure TCustomListBox.SetTabWidth(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FTabWidth <> AValue then
  begin
    FTabWidth := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.DrawTabbedText(const ARect: TRect; const AText: string; AColor: TColor; AAlpha: Single;
  AInset: Integer);
begin
  { 대화상자 단위: 글자 평균 폭의 1/4 — LB_SETTABSTOPS 와 같다 }
  const LETTERS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
  var LStop := Max(1, FTabWidth * D2D.TextWidth(LETTERS) / (Length(LETTERS) * 4));

  var LAt: Double := 0;
  for var LPart in AText.Split([#9]) do
  begin
    var LRect := ARect;
    LRect.Left := LRect.Left + Round(LAt);
    if LRect.Width <= AInset then
    begin
      Break;
    end;

    if LPart <> '' then
    begin
      D2D.DrawTextRect(LRect, LPart, taLeftJustify, AColor, AAlpha, AInset);
    end;

    { 글이 끝난 자리 다음의 칸 }
    LAt := (Floor((LAt + D2D.TextWidth(LPart)) / LStop) + 1) * LStop;
  end;
end;

function TCustomListBox.ItemAtPoint(AX, AY: Integer): Integer;
begin
  if not InColumns then
  begin
    Exit(ItemAtY(AY));
  end;

  var LTop := EffectiveHeaderHeight;
  if (AX < 0) or (AX >= ColumnArea.X) or (AY < LTop) or (AY >= LTop + ColumnRows * FItemHeight) or (AY >= ContentBottom) then
  begin
    Exit(-1);
  end;

  Result := ((AX + ScrollLeft) div ColumnWidth) * ColumnRows + (AY - LTop) div FItemHeight;
  if Result >= ItemCount then
  begin
    Result := -1;
  end;
end;

function TCustomListBox.InColumns: Boolean;
begin
  Result := (FColumns > 0) and (FStyle <> lbOwnerDrawVariable) and (FItemHeight > 0);
end;

function TCustomListBox.ColumnArea: TPoint;
begin
  { 주의: 창을 만들 수 없는 동안 ClientWidth 를 물으면 「no parent window」다 — PushContentSize 와 같은 까닭 }
  if HandleAllocated or Assigned(Parent) or (ParentWindow <> 0) then
  begin
    Result := Point(ClientWidth, ContentBottom - EffectiveHeaderHeight);
  end
  else
  begin
    Result := Point(Width, Height - EffectiveHeaderHeight - EffectiveFooterHeight);
  end;

  { 주의: HasHScroll 을 묻지 않는다 — 그 답이 내용의 폭에서 오고, 내용의 폭은 여기서 온다 }
  if not FScrollBarOverlay and (ItemCount > System.Math.Max(1, Result.Y div FItemHeight) * FColumns) then
  begin
    Dec(Result.Y, EffectiveScrollBarWidth);
  end;
end;

function TCustomListBox.ColumnRows: Integer;
begin
  Result := System.Math.Max(1, ColumnArea.Y div FItemHeight);
end;

function TCustomListBox.ColumnWidth: Integer;
begin
  Result := System.Math.Max(1, ColumnArea.X div FColumns);
end;

function TCustomListBox.ColumnsExtent: Integer;
begin
  var LColumns := (ItemCount + ColumnRows - 1) div ColumnRows;
  { 다 보이면 굴릴 것이 없다 — 나누고 남은 폭도 }
  Result := if LColumns <= FColumns then ColumnArea.X else LColumns * ColumnWidth;
end;

function TCustomListBox.RowRight(AIndex: Integer): Integer;
begin
  Result := if InColumns then ItemClientRect(AIndex).Right else ScrollViewportRect.Right;
end;

procedure TCustomListBox.SetColumns(AValue: Integer);
begin
  AValue := System.Math.Max(0, AValue);
  if FColumns = AValue then
  begin
    Exit;
  end;

  FColumns := AValue;
  { SetScrollWidth 와 같다 — 목록은 세로 막대만 켠 채로 태어난다 }
  if (FColumns > 0) and (ScrollBarVisible = sbvVertical) then
  begin
    ScrollBarVisible := sbvBoth;
  end
  else
  if (FColumns = 0) and (FScrollWidth = 0) and (ScrollBarVisible = sbvBoth) then
  begin
    ScrollBarVisible := sbvVertical;
  end;

  ScrollTop := 0;
  ScrollLeft := 0;
  FItemTopsValid := False;
  UpdateContentSize;
  Invalidate;
end;

function TCustomListBox.ArrowKeysMoveSelection: Boolean;
begin
  Result := True;
end;

procedure TCustomListBox.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 스페이스 — 지금 선택된 항목의 체크를 토글한다(상자를 보여 줄 때만).
    주의: 키보드만으로도 여럿 고를 수 있어야 한다 — 마우스로만 되면 접근성이 끊긴다. }
  if FShowCheckBoxes and (AKey = VK_SPACE) and
     (CurrentRow >= 0) and (CurrentRow < ItemCount) and
     ItemAt(CurrentRow).Enabled and not ItemAt(CurrentRow).IsGroupHeader and
     not ItemAt(CurrentRow).IsSeparator then
  begin
    SetItemChecked(CurrentRow, not ItemAt(CurrentRow).Checked);
    Invalidate;
    AKey := 0;

    ClickCheck;
    if Assigned(FOnCheckClick) then
    begin
      FOnCheckClick(Self, CurrentRow);
    end;

    Exit;
  end;

  { 여럿 고르기: Ctrl+A 전체, Space 는 그 행을 고르고 Ctrl+Space 는 뒤집는다 }
  if FMultiSelect and not FShowCheckBoxes then
  begin
    if (AKey = Ord('A')) and (ssCtrl in AShift) then
    begin
      SelectAll;
      AKey := 0;

      Exit;
    end;

    if (AKey = VK_SPACE) and IsPickable(CurrentRow) then
    begin
      PickMulti(CurrentRow, AShift * [ssCtrl]);
      Invalidate;
      DoSelect(CurrentRow);
      AKey := 0;

      Exit;
    end;
  end;

  case AKey of
    VK_LEFT, VK_RIGHT:
      { 옆 열의 같은 줄. 거기에 항목이 없으면(마지막 열) 맨 끝 항목 }
      if InColumns and (ItemCount > 0) then
      begin
        var LIdx := if CurrentRow < 0 then 0
          else if AKey = VK_LEFT then CurrentRow - ColumnRows else CurrentRow + ColumnRows;
        if (LIdx >= ItemCount) and (CurrentRow div ColumnRows < (ItemCount - 1) div ColumnRows) then
        begin
          LIdx := ItemCount - 1;
        end;

        if IsPickable(LIdx) then
        begin
          PickByKey(LIdx, AShift);
        end;

        AKey := 0;
      end;
    VK_UP:
      begin
        var LIdx := CurrentRow - 1;
        while (LIdx >= 0) and (ItemAt(LIdx).IsSeparator or ItemAt(LIdx).IsGroupHeader or not ItemAt(LIdx).Enabled) do
        begin
          Dec(LIdx);
        end;

        if LIdx >= 0 then
        begin
          PickByKey(LIdx, AShift);
        end;
      end;
    VK_DOWN:
      begin
        var LIdx := CurrentRow + 1;
        while (LIdx < ItemCount) and (ItemAt(LIdx).IsSeparator or ItemAt(LIdx).IsGroupHeader or not ItemAt(LIdx).Enabled) do
        begin
          Inc(LIdx);
        end;

        if LIdx < ItemCount then
        begin
          PickByKey(LIdx, AShift);
        end;
      end;
    VK_RETURN:
      if (CurrentRow >= 0) and (CurrentRow < ItemCount)
         and not ItemAt(CurrentRow).IsSeparator
         and not ItemAt(CurrentRow).IsGroupHeader
         and ItemAt(CurrentRow).Enabled then
      begin
        ItemAt(CurrentRow).DoSelect;
        DoSelect(CurrentRow);
      end;
    VK_HOME:
      if ItemCount > 0 then
      begin
        var LIdx := 0;
        while (LIdx < ItemCount) and (ItemAt(LIdx).IsSeparator or ItemAt(LIdx).IsGroupHeader or not ItemAt(LIdx).Enabled) do
        begin
          Inc(LIdx);
        end;

        if LIdx < ItemCount then
        begin
          PickByKey(LIdx, AShift);
        end;
      end;
    VK_END:
      if ItemCount > 0 then
      begin
        var LIdx := ItemCount - 1;
        while (LIdx >= 0) and (ItemAt(LIdx).IsSeparator or ItemAt(LIdx).IsGroupHeader or not ItemAt(LIdx).Enabled) do
        begin
          Dec(LIdx);
        end;

        if LIdx >= 0 then
        begin
          PickByKey(LIdx, AShift);
        end;
      end;
    VK_PRIOR, VK_NEXT:
      if ItemCount > 0 then
      begin
        { 한 쪽(보이는 항목 수)만큼 옮긴다. 도착한 곳이 구분선·머리글·비활성이면 같은 방향으로 가까운 선택 가능 항목까지. }
        var LRowHeight := ItemHeightAt(System.Math.Max(CurrentRow, 0));
        var LPage := 1;
        if LRowHeight > 0 then
        begin
          LPage := System.Math.Max(1, ScrollViewportRect.Height div LRowHeight - 1);
        end;

        if InColumns then
        begin
          LPage := ColumnRows * FColumns;
        end;

        var LDirection := 1;
        if AKey = VK_PRIOR then
        begin
          LDirection := -1;
        end;

        var LIdx := System.Math.EnsureRange(CurrentRow + LDirection * LPage, 0, ItemCount - 1);
        while (LIdx >= 0) and (LIdx < ItemCount) and
              (ItemAt(LIdx).IsSeparator or ItemAt(LIdx).IsGroupHeader or not ItemAt(LIdx).Enabled) do
        begin
          Inc(LIdx, -LDirection);   // 끝 쪽으로 밀렸으면 안쪽으로 되돌아온다
        end;

        if (LIdx >= 0) and (LIdx < ItemCount) then
        begin
          PickByKey(LIdx, AShift);
        end;
      end;
    VK_ESCAPE:
      begin
        DoCancel;
      end;
  end;
end;

procedure TCustomListBox.DblClick;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { MouseDown 이 이미 선택을 옮겼으므로 SelectedIndex 가 더블클릭된 항목이다. }
  if (CurrentRow >= 0) and (CurrentRow < ItemCount) then
  begin
    DoDblClickItem(CurrentRow);
  end;
end;

procedure TCustomListBox.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  UpdateContentSize;

  { 베이스가 스크롤바 드래그/히트를 소비했으면 아이템 선택 안 함 }
  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  { 오른쪽 단추: 그 줄을 고른다(윈도우 목록의 표준 — 문맥 메뉴가 그 줄을 대상으로). 고르기만 하고 끌기·확인란은 없음. }
  if (AButton = mbRight) and not (FShowHeader and (AY < EffectiveHeaderHeight)) then
  begin
    var LRight := ItemAtPoint(AX, AY);
    if (LRight >= 0) and (LRight < ItemCount) and not ItemAt(LRight).IsSeparator and
      not ItemAt(LRight).IsGroupHeader and ItemAt(LRight).Enabled and (LRight <> CurrentRow) then
    begin
      CurrentRow := LRight;
      Invalidate;
      ItemAt(LRight).DoSelect;
      DoSelect(CurrentRow);
    end;
    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 머리글 판정이 가장 먼저 — 아래 판정들은 전부 항목 좌표계를 가정한다. }
  if FShowHeader and (AY < EffectiveHeaderHeight) then
  begin
    { 사용자 버튼이 전체선택보다 우선 — 버튼 위에서도 전체선택이 돌면 안 된다. }
    var LBtn := HeaderButtonAt(AX, AY);
    if LBtn >= 0 then
    begin
      if Assigned(FOnHeaderButton) then
      begin
        FOnHeaderButton(Self, LBtn);
      end;

      Exit;
    end;

    { 전체선택은 항목에 체크 상자가 있을 때만 — 그리지 않은 것을 누를 수는 없다. }
    if FShowCheckBoxes then
    begin
      ToggleAllFromHeader;
    end;

    Exit;
  end;

  var LIndex := ItemAtPoint(AX, AY);

  { 체크 상자가 선택보다 우선한다. 여러 개를 고르는 목록은 상자를 누르면 <b>체크만</b> 바뀌고 선택은 그대로다 — 고르는
    도중 선택이 따라다니면 방해가 된다. 하나를 고르는 목록은 델파이처럼 그 줄도 고른다: 처리기가 ItemIndex 로 줄을
    찾고, 이어서 누른 Space 가 다른 줄을 바꾸지 않는다. }
  var LOnCheck: Boolean;
  if FCheckStyle = lcsSwitch then
  begin
    LOnCheck := PtInRect(SwitchRect(LIndex), Point(AX, AY));
  end
  else
  begin
    LOnCheck := AX - (if InColumns then ItemClientRect(LIndex).Left else -ContentShift) < MulDiv(FTextPadding, CurrentPPI, 96) + CheckBoxWidth;
  end;

  if FShowCheckBoxes and LOnCheck and (LIndex >= 0) and (LIndex < ItemCount) and
     ItemAt(LIndex).Enabled and not ItemAt(LIndex).IsGroupHeader and
     not ItemAt(LIndex).IsSeparator then
  begin
    var LPicks := not FMultiSelect and (LIndex <> CurrentRow);
    if LPicks then
    begin
      CurrentRow := LIndex;
    end;

    SetItemChecked(LIndex, not ItemAt(LIndex).Checked);
    Invalidate;

    ClickCheck;
    if FreedInEvent then
    begin
      Exit;
    end;

    if Assigned(FOnCheckClick) then
    begin
      FOnCheckClick(Self, LIndex);
    end;

    { 처리기가 줄을 지웠거나 다른 줄로 옮겼으면 알릴 것이 없다 }
    if LPicks and not FreedInEvent and (CurrentRow = LIndex) and (LIndex < ItemCount) then
    begin
      ItemAt(LIndex).DoSelect;
      DoSelect(LIndex);
    end;

    Exit;
  end;

  { 삭제(x) 버튼이 선택보다 우선한다 — 같은 행을 공유하므로 지우려다 선택만 바뀌면 곤란하다. }
  if FShowDeleteButton and CanModifyItems and (LIndex >= 0) and (LIndex < ItemCount) and
     PtInRect(DeleteButtonRect(LIndex), Point(AX, AY)) then
  begin
    { 확인이 먼저다 — 사용자가 취소하면 OnDeleting 훅을 부를 이유가 없다. }
    if FConfirmDelete then
    begin
      var LMsg := FConfirmDeleteText;
      if LMsg = '' then
      begin
        LMsg := Format(SLangDef('listbox.confirm.delete', '"%s" 항목을 삭제할까요?'),
          [ItemAt(LIndex).Caption]);
      end;

      if not TMessageDialog.Confirm(LMsg) then
      begin
        Exit;
      end;
    end;

    var LAllow := True;
    if Assigned(FOnDeleting) then
    begin
      FOnDeleting(Self, LIndex, LAllow);
    end;

    if LAllow then
    begin
      RemoveItemAt(LIndex);
    end;

    Exit;
  end;

  if (LIndex >= 0) and (LIndex < ItemCount) and not ItemAt(LIndex).IsSeparator and not ItemAt(LIndex).IsGroupHeader
     and ItemAt(LIndex).Enabled then
  begin
    if FMultiSelect then
    begin
      PickMulti(LIndex, AShift);
    end;

    CurrentRow := LIndex;

    { 드래그 재배치 준비 — 실제 드래그는 MouseMove 에서 임계값을 넘겨야 시작된다.
      (클릭만 해도 드래그로 보면 선택이 흔들린다) }
    { 잠긴 항목은 자리를 옮기지 않는다 — 선택은 되지만 끌 수는 없다. }
    { 주의: 가상 모드에서는 끌기를 시작조차 하지 않는다 — 놓는 순간 FItems 를 인덱싱해 터진다. }
    if FAllowDragReorder and CanModifyItems and not ItemAt(LIndex).Locked then
    begin
      FDragIndex := LIndex;
      FDragStartY := AY;
      FIsDragging := False;
    end;

    Invalidate;

    ItemAt(LIndex).DoSelect;
    DoSelect(CurrentRow);
  end;
end;

function TCustomListBox.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  { 여러 열은 가로로만 굴러간다 — 바퀴 하나로 }
  if InColumns then
  begin
    EnsureItemTops;
    Include(AShift, ssShift);
  end;

  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
end;

procedure TCustomListBox.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 주의: Update 가 아니라 Sync — 마우스가 움직일 때마다 전 항목 높이를 다시 재지 않는다. }
  SyncContentSize;

  { 스크롤바 드래그 중에는 아이템 호버 갱신 안 함 }
  if IsScrollDragging then
  begin
    Exit;
  end;

  { 드래그 재배치 진행 — 임계값(3px)을 넘으면 시작하고, 삽입 위치를 계속 갱신한다. }
  if FDragIndex >= 0 then
  begin
    if not FIsDragging and (Abs(AY - FDragStartY) > 3) then
    begin
      FIsDragging := True;
    end;

    if FIsDragging then
    begin
      var LDrop := ItemAtPoint(AX, AY);
      if LDrop < 0 then
      begin
        LDrop := ItemCount - 1;
      end;

      if LDrop <> FDropIndex then
      begin
        FDropIndex := LDrop;
        Invalidate;
      end;

      Exit;
    end;
  end;

  { 머리글 호버 — 전체선택 상자와 사용자 버튼이 눌린 것처럼 반응해야 누를 수 있다는 게 보인다. }
  if FShowHeader then
  begin
    var LNewBtn := HeaderButtonAt(AX, AY);
    var LNewHdr := (AY < EffectiveHeaderHeight) and (LNewBtn < 0) and FShowCheckBoxes;

    if (LNewBtn <> FHoverButton) or (LNewHdr <> FHoverHeader) then
    begin
      FHoverButton := LNewBtn;
      FHoverHeader := LNewHdr;
      Invalidate;
    end;
  end;

  var LNewHover := ItemAtPoint(AX, AY);
  if (LNewHover < 0) or (LNewHover >= ItemCount) or ItemAt(LNewHover).IsSeparator or ItemAt(LNewHover).IsGroupHeader
     or not ItemAt(LNewHover).Enabled then
  begin
    LNewHover := -1;
  end;

  if LNewHover <> FHoverIndex then
  begin
    FHoverIndex := LNewHover;
    if FHoverSelects and (LNewHover >= 0) then
    begin
      CurrentRow := LNewHover;
    end;
    ChangeHotPart(LNewHover);   { 항목 인덱스가 곧 부분 ID — -1 이 NO_PART 와 맞는다 }

    var LNewHint := '';
    if LNewHover >= 0 then
    begin
      LNewHint := ItemAt(LNewHover).Hint;
    end;

    if Hint <> LNewHint then
    begin
      Hint := LNewHint;
      Application.CancelHint;
    end;

    Invalidate;
  end;
end;

{ an item, and not where the press already moves it in its list }
function TCustomListBox.CanDragFrom(X, Y: Integer): Boolean;
begin
  Result := inherited CanDragFrom(X, Y) and (FDragIndex < 0) and (ItemAtPoint(X, Y) >= 0);
end;

procedure TCustomListBox.CancelPointerTracking;
begin
  inherited;

  if (FDragIndex >= 0) or (FDropIndex >= 0) then
  begin
    FDragIndex := -1;
    FDropIndex := -1;
    Invalidate;
  end;
end;

procedure TCustomListBox.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FIsDragging and (FDragIndex >= 0) and (FDropIndex >= 0) and (FDragIndex <> FDropIndex) then
  begin
    { 주의: Extract 로 꺼낸다 — OwnsObjects 목록에서 Remove/Delete 를 쓰면 옮기려던 항목이
      해제된다(Vcl.TreeView.MoveNode 에서 겪은 것과 같은 함정). }
    { 주의: TCollection 은 Index 를 옮기는 것으로 재배치한다 — Extract/Insert 가 없다. }
    var LItem := FItems[FDragIndex];

    var LTarget := FDropIndex;
    if LTarget > ItemCount then
    begin
      LTarget := ItemCount;
    end;

    LItem.Index := LTarget;
    CurrentRow := LTarget;

    if Assigned(FOnItemMoved) then
    begin
      FOnItemMoved(Self, LTarget);
    end;
  end;

  FDragIndex := -1;
  FDropIndex := -1;
  FIsDragging := False;
  Invalidate;

  inherited;
end;

function TCustomListBox.KeepsFontOffsets: Boolean;
begin
  { 설명 줄은 Font.Size - 1 — 스타일의 크기가 와도 제목과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

function TCustomListBox.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

function TCustomListBox.ShownSelected(AIndex: Integer; AItem: TListItem): Boolean;
begin
  Result := if FMultiSelect then AItem.Selected else AIndex = CurrentRow;
end;

{ 체크 상자 — 제목 줄 기준 세로 가운데(아이콘과 같은 규칙) }
procedure TCustomListBox.PaintCheck(AIndex: Integer; AItem: TListItem; ATop, AShift: Integer; ATextColor: TColor);
begin
  if FShowCheckBoxes and (FCheckStyle = lcsSwitch) and not AItem.IsGroupHeader then
  begin
    TGlyphs.DrawSwitch(D2D, SwitchRect(AIndex), AItem.Checked, AIndex = FHoverIndex,
      AItem.Enabled, CurrentPPI);
  end
  else
  if FShowCheckBoxes and not AItem.IsGroupHeader then
  begin
    var LChkSize := MulDiv(16, CurrentPPI, 96);
    var LChkRect := Rect(
      MulDiv(FTextPadding, CurrentPPI, 96) - AShift,
      ATop + (FItemHeight - LChkSize) div 2,
      MulDiv(FTextPadding, CurrentPPI, 96) + LChkSize - AShift,
      ATop + (FItemHeight + LChkSize) div 2);

    var LChkState := cgsUnchecked;
    if AItem.Checked then
    begin
      LChkState := cgsChecked;
    end;

    TGlyphs.DrawCheckBox(D2D, LChkRect, LChkState, AIndex = FHoverIndex,
      AItem.Enabled, CurrentPPI);
  end
  else
  if FShowCheckMarks and AItem.Checked and not AItem.IsGroupHeader then
  begin
    // 체크 표시 — 상자를 그리지 않는다(하나만 켜지는 목록의 그림이다).
    var LMarkSize := MulDiv(16, CurrentPPI, 96);
    var LMarkCx := MulDiv(FTextPadding, CurrentPPI, 96) + LMarkSize div 2 - AShift;
    var LMarkCy := ATop + FItemHeight div 2;

    D2D.DrawCheckmark(LMarkCx, LMarkCy, MulDiv(10, CurrentPPI, 96), ATextColor);
  end;
end;

procedure TCustomListBox.PaintOwnerItem(AIndex: Integer; const ARect: TRect; AState: TOwnerDrawState; ABack, AFore: TColor);
begin
  var LLook: TOwnerItemLook;
  LLook.Font := Font;
  LLook.BackColor := ABack;
  { 목록에 글자색을 따로 주었으면 그 색이다(입력 칸과 같다) }
  if not ChosenTextColor(ssNormal, LLook.TextColor, 'item') then
  begin
    LLook.TextColor := AFore;
  end;
  PaintOwnerDrawn(D2D, Canvas, ARect, TRect.Create(0, EffectiveHeaderHeight, ClientWidth, ContentBottom), AState, LLook,
    procedure
    begin
      DrawItem(AIndex, ARect, AState);
    end);
end;

function TCustomListBox.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

function TCustomListBox.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

procedure TCustomListBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 콘텐츠 크기 갱신 — 베이스가 뷰포트/PPI 동기화 }
  SetContentSize(Max(ClientWidth, ContentExtent), GetContentHeight);

  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. 부분(part) 스타일은 아이템
    루프 밖에서 1회만 해석(핫패스) — separator/altrow/item(hover·selected·disabled)
    5개를 여기서 미리 풀어 두고 루프 안에서는 색만 참조한다. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  { background-color: transparent (said, not left unset): nothing painted - what is under the list shows (About's
    picture behind its packages) }
  if LStyle.Bg = STYLE_TRANSPARENT then
    LBgCol := Theme('bg')
  else if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    LBgCol := Theme('bg');
    D2D.Clear(LBgCol);
  end;

  var LSepStyle := ResolvedPartStyle('separator', ssNormal);
  var LSepColor: TColor;
  ResolveStyleColor(LSepStyle.BorderColor, Theme('border'), LSepColor);

  var LAltStyle := ResolvedPartStyle('altrow', ssNormal);
  var LAltDefault: TColor;
  ResolveStyleColor(LAltStyle.Bg, Theme('grid.row.alt.bg'), LAltDefault);

  var LSelStyle := ResolvedPartStyle('item', ssSelected);
  var LSelBg: TColor;
  ResolveStyleColor(LSelStyle.Bg, Theme('accent'), LSelBg);

  var LHoverStyle := ResolvedPartStyle('item', ssHover);
  var LHoverBg: TColor;
  ResolveStyleColor(LHoverStyle.Bg, Theme('accent'), LHoverBg);

  var LItemStyle := ResolvedPartStyle('item', ssNormal);
  var LItemFg: TColor;
  if not ChosenTextColor(ssNormal, LItemFg, 'item') then
  begin
    ResolveStyleColor(LItemStyle.Fg, Theme('text'), LItemFg);
  end;

  { 설명 글자색 — 제목보다 한 단계 흐리게(부연이라는 것이 색으로 읽히게). }
  var LDescFg := Theme('text.secondary');

  var LDisabledStyle := ResolvedPartStyle('item', ssDisabled);
  var LDisabledFg: TColor;
  ResolveStyleColor(LDisabledStyle.Fg, Theme('text.secondary'), LDisabledFg);

  var LBorderColor: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderColor);

  { 포커스가 없을 때 선택 강조를 죽이는 배수(Windows 표준). 주의: 진하게 남겨 두면 키보드가
    지금 어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. 완전히 지우지는
    않는다 — 선택이 어디였는지는 여전히 읽혀야 한다. }
  var LSelFade: Single := 1.0;
  if not Focused then
  begin
    LSelFade := 0.45;
  end;

  { 가로로 굴린 만큼 항목의 내용이 왼쪽으로 간다. 배경·선택·구분선은 늘 보이는 폭이다. }
  var LShift := if InColumns then 0 else ContentShift;
  var LTextLeft := GetTextLeft - LShift;

  { 아이템 영역 우측 끝 — 뷰포트에서 가져온다. 오버레이면 클라이언트 끝과 같고,
    아니면 스크롤바가 차지한 폭만큼 이미 좁혀져 있다(ScrollViewportRect 단일 출처). }
  var LContentRight := ScrollViewportRect.Right - MulDiv(1, CurrentPPI, 96);
  { 글의 오른쪽 끝 — ScrollWidth 가 넓으면 보이는 폭을 넘는다 }
  var LRowRight := Max(LContentRight, ContentExtent - LShift);

  { 현재 DPI 로 스케일된 렌더 상수 — Paint 진입 시점 1회 산출 }
  var LIconLeft := MulDiv(FTextPadding, CurrentPPI, 96) + CheckBoxWidth - LShift;

  { DrawTextRect 의 기본 안쪽 여백(4)과 같은 값 — 제목·설명이 같은 X 에서 시작하도록
    두 곳에서 같은 상수를 쓴다. }
  var LTextInset := MulDiv(4, CurrentPPI, 96);

  { 인셋 픽셀 — 96DPI 기준값을 현재 PPI 로 스케일 }
  var LSepLeft    := MulDiv(6, CurrentPPI, 96);   { 구분선 좌측 여백 }
  var LSepRight   := MulDiv(5, CurrentPPI, 96);   { 구분선 우측 여백 }
  { 텍스트 우측 패딩 — 오른쪽 스위치가 있으면 그 자리까지 비운다(글자가 스위치 밑으로 들어가지 않게). }
  var LTextRPad   := MulDiv(7, CurrentPPI, 96) + SwitchReserveWidth;
  var LColorBarL  := MulDiv(1, CurrentPPI, 96);   { 색상 바 좌측 }
  var LColorBarPY := MulDiv(2, CurrentPPI, 96);   { 색상 바 상하 패딩 }
  var LColorBarR  := MulDiv(5, CurrentPPI, 96);   { 색상 바 우측 }

  { 픽셀 기반 렌더: 콘텐츠 원점은 머리글 아래 - ScrollTop (ContentTop 이 단일 출처) }
  var LHdrH := EffectiveHeaderHeight;
  var LBottom := ContentBottom;
  { 빈 목록 안내 — 판정은 여기서(항목 수의 뜻은 파생만 안다), 그리기는 베이스에서. }
  if ItemCount = 0 then
  begin
    PaintEmptyText;
  end;

  { 첫 보이는 항목부터 시작한다 — 0번부터 스크롤 위치까지 누적하며 건너뛰지 않는다. }
  var LY := ContentTop;
  var LFirst := 0;
  if EnsureItemTops then
  begin
    // 머리글 아래 첫 줄에 걸린 항목. 콘텐츠 밖(-1)이면 0번부터 — 아래 루프가 그대로 건너뛴다.
    LFirst := Max(0, ItemIndexAtContentY(LHdrH - ContentTop));
    LY := ContentTop + FItemTops[LFirst];
  end;

  { 여러 열: 줄마다 제 칸의 왼쪽과 오른쪽으로 바꿔 그린다. 한 열이면 처음 값 그대로다 }
  var LColumns := InColumns;
  var LCellLeft := 0;
  if LColumns then
  begin
    LFirst := (ScrollLeft div ColumnWidth) * ColumnRows;
  end;

  for var I := LFirst to ItemCount - 1 do
  begin
    var LItemH := ItemHeightAt(I);

    if LColumns then
    begin
      var LCell := ItemClientRect(I);
      if LCell.Left >= ClientWidth then
      begin
        Break;
      end;

      LY := LCell.Top;
      LTextLeft := LTextLeft + LCell.Left - LCellLeft;
      LIconLeft := LIconLeft + LCell.Left - LCellLeft;
      LCellLeft := LCell.Left;
      LShift := -LCell.Left;
      LContentRight := LCell.Right - MulDiv(1, CurrentPPI, 96);
      LRowRight := LContentRight;
    end;

    { 뷰포트 밖이면 스킵 — 머리글 뒤로 완전히 들어간 행도 그리지 않는다. }
    if LY + LItemH <= LHdrH then
    begin
      LY := LY + LItemH;
      Continue;
    end;

    if LY >= LBottom then
    begin
      Break;
    end;

    // 주의: ItemAt 이다 — 가상 모드(VirtualCount)에서는 FItems 가 비어 있어, 목록을 직접 인덱싱하면
    //   줄이 생기는 순간부터 그릴 때마다 범위 예외가 난다.
    //   주의: ItemAt 이 돌려준 재사용 객체는 다음 ItemAt 호출에 덮이므로 이 반복 안에서만 쓴다.
    var LItem := ItemAt(I);

    { 구분선 — 가운데 가로선만 그리고 호버/선택 없음. 얇은 높이.
      색은 SeparatorColor 가 이긴다(clNone 이면 종전처럼 스타일→Theme('border')).
      주의: 항목 사이 구분선(NeedsSeparatorAfter)과 <b>같은 프로퍼티</b>를 본다 — 이름은 하나인데
      한쪽에만 듣던 것을 맞춘 것이다. 이 줄은 스타일시트 말고는 색을 정할 길이 아예 없었다:
      UseTheme:=False 는 Bg/Fg 만 메우고(Vcl.Controls.ApplyNoTheme) BorderColor 는 건드리지 않는다. }
    if LItem.IsSeparator then
    begin
      var LItemSep := FSeparatorColor;
      if LItemSep = clNone then
      begin
        LItemSep := LSepColor;
      end;

      var LMid := LY + LItemH div 2;
      D2D.FillRect(Rect(LCellLeft + LSepLeft, LMid, LContentRight - LSepRight, LMid + 1), LItemSep);
      LY := LY + LItemH;
      Continue;
    end;

    { 그룹 머리글 — 선택/호버 없이 캡션만 구분되는 모양으로. 구분선과 달리 글자가 있다. }
    if LItem.IsGroupHeader then
    begin
      D2D.SetFont(Font.Name, Font.Size, True);
      D2D.DrawTextRect(Rect(LSepLeft - LShift, LY, LRowRight, LY + LItemH),
        LItem.Caption, taLeftJustify, LSepColor, 1.0, 0);
      D2D.SetFont(Font.Name, Font.Size, False);
      LY := LY + LItemH;
      Continue;
    end;

    { owner draw — 앱이 직접 그리겠다고 하면 기본 렌더를 통째로 건너뛴다.
      구분선·그룹 머리글에는 발생하지 않는다(항목이 아니라 구획 표시라서). }
    var LSelected := ShownSelected(I, LItem);
    if Assigned(FOnPaintItem) then
    begin
      var LHandled := False;
      FOnPaintItem(Self, D2D, I, Rect(1 - LShift, LY, LRowRight, LY + LItemH),
        LSelected, I = FHoverIndex, LHandled);
      if LHandled then
      begin
        LY := LY + LItemH;
        Continue;
      end;

      { 핸들러가 다른 줄을 물었으면 가상 모드의 임시 항목이 그 줄로 바뀌어 있다 }
      LItem := ItemAt(I);
    end;

    { 델파이의 직접 그리기 — 체크 상자만 목록이 그린다(델파이의 TCheckListBox 와 같다) }
    if OwnerDrawStyle then
    begin
      var LState: TOwnerDrawState := [];
      if LSelected then
      begin
        Include(LState, odSelected);
      end;

      if Focused and (I = CurrentRow) then
      begin
        Include(LState, odFocused);
      end;

      if not (Enabled and LItem.Enabled) then
      begin
        Include(LState, odDisabled);
      end;

      PaintCheck(I, LItem, LY, LShift, LItemFg);
      var LLeft := if CheckBoxWidth > 0 then MulDiv(FTextPadding, CurrentPPI, 96) + CheckBoxWidth else 1;
      PaintOwnerItem(I, Rect(LLeft - LShift, LY, LRowRight - SwitchReserveWidth, LY + LItemH), LState, LBgCol, LItemFg);
      LY := LY + LItemH;
      Continue;
    end;

    { 교차 행 배경(A7 공통 규격) — 선택/호버보다 <b>먼저</b> 깔아 강조가 위에 얹히게 한다.
      AlternateRows.Enabled 가 False(기본)면 clNone 이 와서 아무 것도 그리지 않는다. }
    var LAltBg := AlternateRows.ColorFor(I, clNone, LAltDefault);
    if LAltBg <> clNone then
    begin
      D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + LItemH), LAltBg);
    end;

    { 선택/호버 배경 — 비활성 아이템은 호버/선택 무시 }
    if LItem.Enabled then
    begin
      { 색은 프로퍼티 우선(B 축) — clNone 이면 기존 accent + 알파 렌더 그대로. }
      if LSelected then
      begin
        if FSelectionColor <> clNone then
        begin
          D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + LItemH), FSelectionColor, LSelFade);
        end
        else
        begin
          D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + LItemH), LSelBg, 0.5 * LSelFade);
        end;
      end
      else
      begin
        { hover 배경은 진행률만큼 차오르고 빠진다 — 마우스가 빠져나간 항목도 그려야 하므로
          "지금 hover 인가"가 아니라 세기로 판정한다. }
        var LHoverT := PartHoverAlpha(I);
        if LHoverT > 0.001 then
        begin
          if FHoverColor <> clNone then
          begin
            D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + LItemH), FHoverColor, LHoverT);
          end
          else
          begin
            D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + LItemH), LHoverBg, 0.25 * LHoverT);
          end;
        end;
      end;
    end;

    { 아이템 색상 바 (호버/선택 위에 그려야 보임) }
    if LItem.Color <> clNone then
    begin
      D2D.FillRect(Rect(LCellLeft + LColorBarL, LY + LColorBarPY, LCellLeft + LColorBarR, LY + LItemH - LColorBarPY), LItem.Color);
    end;

    { 비활성 시 텍스트/아이콘 알파 감소 }
    var LAlpha: Single := 1.0;
    var LTextColor := LItemFg;
    if not LItem.Enabled then
    begin
      LAlpha := 0.4;
      LTextColor := LDisabledFg;
    end;

    { 체크 상자 — 제목 줄 기준 세로 가운데(아이콘과 같은 규칙). }
    PaintCheck(I, LItem, LY, LShift, LTextColor);

    { 아이콘 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
    var LIcon := ItemIcon(FImagesLink.Images, LItem.ImageIndex, LItem.IconName);
    if LIcon <> nil then
    begin
      { 주의: 아이콘은 <b>제목 줄</b>을 기준으로 세로 가운데다 — 행 전체 기준으로 잡으면
        설명이 붙은 항목에서 아이콘만 아래로 내려가 제목과 어긋난다(좌상 정렬이 기본).
        설명이 없으면 제목 줄 = 행이다. 제목 줄보다 큰 아이콘은 제목과 설명 두 줄에 걸친
        것이라 행 전체의 가운데다. }
      var LIconY := LY + ((if FIconSize > FItemHeight then LItemH else FItemHeight) - FIconSize) div 2;
      LIcon.Draw(D2D, LIconLeft, LIconY, FIconSize, LTextColor, LAlpha);
    end;

    { 텍스트 — 항목별 글꼴(FontName) 지정 시 그 이름으로 임시 전환 후 즉시 원복 }
    if LItem.FontName <> '' then
    begin
      D2D.SetFont(LItem.FontName, Font.Size);
    end;

    { 설명이 있으면 제목은 <b>위쪽 한 줄</b>만 차지한다 — 없으면 행 전체에서
      세로 가운데다(DrawTextRect 가 세로 중앙 정렬이라 rect 만 좁히면 된다). }
    var LTitleH := LItemH;
    var LTextY := LY;
    if LItem.Description <> '' then
    begin
      LTitleH := FItemHeight;
      { 제 높이(Height)가 두 글보다 크면 제목과 설명을 묶어 행의 가운데에 둔다 }
      if LItem.Height > 0 then
      begin
        LTextY := LY + Max(0, LItemH - FItemHeight -
          DescLineCount(LItem.Description) * MulDiv(CDescHeightLogical, CurrentPPI, 96)) div 2;
      end;
    end;

    { 주의: 제목과 설명의 왼쪽을 같은 값으로 맞춘다 — DrawTextRect 는 기본 여백 4 를 안쪽으로
      더하는데 HTML 렌더러(DrawSpans)는 rect 왼쪽에서 바로 시작한다. 그대로 두면 설명만
      4px 왼쪽으로 튀어나온다. 여백을 <b>명시</b>하고 설명 rect 를 그만큼 들여 쓴다. }
    var LTextDrawn := False;
    if Assigned(FOnDrawItemText) then
    begin
      FOnDrawItemText(Self, D2D, I, Rect(LTextLeft + LTextInset, LTextY, LRowRight - LTextRPad, LTextY + LTitleH),
        LSelected, I = FHoverIndex, LTextDrawn);
    end;
    if not LTextDrawn and (FTabWidth > 0) and (Pos(#9, LItem.Caption) > 0) then
    begin
      DrawTabbedText(Rect(LTextLeft, LTextY, LRowRight - LTextRPad, LTextY + LTitleH), LItem.Caption, LTextColor, LAlpha,
        LTextInset);
    end
    else
    if not LTextDrawn then
    begin
      D2D.DrawTextRect(
        Rect(LTextLeft, LTextY, LRowRight - LTextRPad, LTextY + LTitleH),
        LItem.Caption, taLeftJustify, LTextColor, LAlpha, LTextInset);
    end;

    if LItem.FontName <> '' then
    begin
      D2D.SetFont(Font.Name, Font.Size);
    end;

    { 설명 — 주의: HTML 렌더러로 그린다. 태그를 쓸 수 있어야 한다는 요구이고, 색·굵기가
      섞인 짧은 부연을 한 줄에 담기에 맞는다. 글자는 제목보다 한 단계 작고 흐리게. }
    if (LItem.Description <> '') and not LColumns then
    begin
      var LDescRect := Rect(LTextLeft + LTextInset, LTextY + FItemHeight,
        LRowRight - LTextRPad, LY + LItemH);

      var LDescSize := Font.Size - 1;
      if LDescSize < 7 then
      begin
        LDescSize := 7;
      end;

      D2D.SetFont(Font.Name, LDescSize);
      { 주의: 설명의 높이는 <br> 로만 센다(DescLineCount) — 렌더러가 폭에 맞춰 더 접은 줄은
        그 항목 아래로 넘쳐 다음 항목 위에 겹쳤다. 항목의 설명 칸 안으로 자른다. }
      D2D.PushClip(LDescRect);
      try
        var LRich := RichTextRenderer;
        if LRich <> nil then
        begin
          LRich.Draw(D2D, LItem.Description, LDescRect,
            RichTextStyle(LDescFg, Font.Name, LDescSize, SLang('system.font.mono')));
        end;
      finally
        D2D.PopClip;
        D2D.SetFont(Font.Name, Font.Size);
      end;
    end;

    { 삭제(x) 버튼 — 마우스를 올린 행에만 표시한다. 항상 보이면 목록이 어수선해진다. }
    if FShowDeleteButton and CanModifyItems and (I = FHoverIndex) and not LItem.IsSeparator then
    begin
      var LDelRect := DeleteButtonRect(I);
      var LCross := MulDiv(3, CurrentPPI, 96);
      var LCx := (LDelRect.Left + LDelRect.Right) div 2;
      var LCy := (LDelRect.Top + LDelRect.Bottom) div 2;

      { 시그니처는 (x1,y1,x2,y2, 색, 알파, 두께) — 알파와 두께 순서를 헷갈리면
        선이 반투명해지거나 굵기가 안 먹는다. }
      D2D.DrawLine(LCx - LCross, LCy - LCross, LCx + LCross, LCy + LCross,
        Theme('text.secondary'), 1.0, 1.2);
      D2D.DrawLine(LCx + LCross, LCy - LCross, LCx - LCross, LCy + LCross,
        Theme('text.secondary'), 1.0, 1.2);
    end;

    { 드래그 삽입 표시선 — 놓을 자리를 알려 준다. }
    if FIsDragging and (I = FDropIndex) then
    begin
      D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + MulDiv(2, CurrentPPI, 96)), Theme('accent'));
    end;

    { 항목 사이 구분선 — 배경·선택 위, 다음 항목 앞. 마지막 줄에는 긋지 않는다. }
    if NeedsSeparatorAfter(I) then
    begin
      var LSepLine := FSeparatorColor;
      if LSepLine = clNone then
      begin
        LSepLine := Theme('border');
      end;

      D2D.DrawHLine(LTextLeft, LContentRight - LTextRPad, LY + LItemH - 1, LSepLine, 0.6);
    end;

    { 키보드 커서 — 화살표가 옮기는 항목(CurrentRow)을 점선으로 두른다.
      주의: Focused 로 막는다 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
    if Focused and (I = CurrentRow) then
    begin
      D2D.DrawFocusRect(Rect(LCellLeft + 2, LY + 1, LContentRight - 1, LY + LItemH - 1), LTextColor, 0.55);
    end;

    LY := LY + LItemH;
  end;

  { 머리글 — 항목보다 <b>나중에</b> 그린다. 스크롤로 올라온 행을 덮어야 한다. }
  if FShowHeader then
  begin
    var LHeaderStyle := ResolvedPartStyle('header', ssNormal);
    PushPartStyleFont(D2D, LHeaderStyle, Font.Name, Font.Size);
    var LHeaderBg: TColor;
    ResolveStyleColor(LHeaderStyle.Bg, Theme('grid.header.bg'), LHeaderBg);

    var LHeaderFg: TColor;
    ResolveStyleColor(LHeaderStyle.Fg, Theme('text'), LHeaderFg);

    var LHeaderBorder: TColor;
    ResolveStyleColor(LHeaderStyle.BorderColor, Theme('border'), LHeaderBorder);

    D2D.FillRect(Rect(0, 0, ClientWidth, LHdrH), LHeaderBg);
    D2D.DrawLine(0, LHdrH - 1, ClientWidth, LHdrH - 1, LHeaderBorder, 1.0, 1.0);

    var LHPad := MulDiv(FTextPadding, CurrentPPI, 96);
    var LHGap := MulDiv(CIconGapLogical, CurrentPPI, 96);
    var LCapLeft := LHPad;

    { 주의: 전체선택 상자는 항목에 체크 상자가 있을 때만 — 없으면 화면에 보이지도 않는 상태를
      토글하는 단추가 된다. }
    if FShowCheckBoxes then
    begin
      var LChkSize := MulDiv(16, CurrentPPI, 96);
      var LChkY := (LHdrH - LChkSize) div 2;
      TGlyphs.DrawCheckBox(D2D, Rect(LHPad, LChkY, LHPad + LChkSize, LChkY + LChkSize),
        HeaderCheckState, FHoverHeader, Enabled, CurrentPPI);

      LCapLeft := LHPad + LChkSize + LHGap;
    end;

    var LCap := FHeaderCaption;
    if LCap = '' then
    begin
      LCap := SLangDef('listbox.selectall', '전체');
    end;

    { 사용자 버튼 — 오른쪽 끝부터. 있으면 개수 표시는 버튼 왼쪽으로 밀린다. }
    var LRightEdge := ClientWidth - LHPad;

    for var B := 0 to FHeaderButtons.Count - 1 do
    begin
      var LBR := HeaderButtonRect(B);
      var LBtnR := MulDiv(4, CurrentPPI, 96);

      if B = FHoverButton then
      begin
        D2D.FillRoundRect(LBR, LBtnR, Theme('button.hover'));
      end;

      D2D.DrawRoundRectOutline(LBR, LBtnR, Theme('border'), 0.8);
      D2D.DrawTextRect(LBR, FHeaderButtons[B], taCenter, Theme('text'));

      if B = 0 then
      begin
        LRightEdge := LBR.Left - LHGap;
      end;
    end;

    { 주의: 캡션이 머리글의 남은 폭을 <b>전부</b> 쓴다 — 선택 개수는 바닥글에 둔다. 셋(캡션·
      개수·버튼)이 한 줄을 나눠 가지면 서로 폭을 빼앗아 전부 말줄임표가 된다. }
    D2D.DrawTextRect(Rect(LCapLeft, 0, LRightEdge, LHdrH), LCap, taLeftJustify, LHeaderFg);
    PopPartStyleFont(D2D, Font.Name, Font.Size);
  end;

  { 바닥글 — 선택 개수 등 상태 문구. 머리글과 같은 부분 스타일 어휘를 쓴다. }
  if FShowFooter then
  begin
    var LFooterStyle := ResolvedPartStyle('footer', ssNormal);
    PushPartStyleFont(D2D, LFooterStyle, Font.Name, Font.Size);
    var LFooterBg: TColor;
    ResolveStyleColor(LFooterStyle.Bg, Theme('grid.header.bg'), LFooterBg);

    var LFooterFg: TColor;
    ResolveStyleColor(LFooterStyle.Fg, Theme('text.secondary'), LFooterFg);

    var LFooterBorder: TColor;
    ResolveStyleColor(LFooterStyle.BorderColor, Theme('border'), LFooterBorder);

    var LFtrTop := ContentBottom;
    D2D.FillRect(Rect(0, LFtrTop, ClientWidth, ClientHeight), LFooterBg);
    D2D.DrawLine(0, LFtrTop, ClientWidth, LFtrTop, LFooterBorder, 1.0, 1.0);

    var LFtrPad := MulDiv(FTextPadding, CurrentPPI, 96);

    { 개수는 오른쪽 끝에 붙인다 — 목록이 늘고 줄어도 숫자가 제자리에 있어야 눈이 따라간다.
      왼쪽은 앱이 덧붙이는 문구(FooterCaption) 자리다. }
    if FFooterCaption <> '' then
    begin
      D2D.DrawTextRect(Rect(LFtrPad, LFtrTop, ClientWidth - LFtrPad, ClientHeight),
        FFooterCaption, taLeftJustify, LFooterFg);
    end;

    D2D.DrawTextRect(Rect(LFtrPad, LFtrTop, ClientWidth - LFtrPad, ClientHeight),
      FooterCountText, taRightJustify, LFooterFg);
    PopPartStyleFont(D2D, Font.Name, Font.Size);
  end;

  { 테두리 — Border.Color 를 정해 두면 그 색이 이긴다(스타일시트·Theme('border') 폴백보다
    우선). clNone(기본)이면 종전과 똑같이 스타일→테마 색을 쓴다.

    주의: <b><c>Border.Visible</c> 을 <u>본다</u></b> — 무시하면 탭 안에 목록을 끼우고
      <c>Border.Visible := False</c> 로 꺼도 <b>탭 바로 아래 가로선</b>이 남아, 원인을 페이지
      컨트롤 쪽에서 찾게 된다.
    주의: 배경과 같은 색을 넣어 지우던 기존 쓰임(카드 안의 목록)은 그대로 된다. }
  if not Border.Visible then
  begin
    DrawOverlay;
    PaintScrollBars(D2D);

    Exit;
  end;

  if Border.Color <> clNone then
  begin
    LBorderColor := Border.Color;
  end;

  D2D.DrawRect(ClientRect, LBorderColor, 0.6);

  DrawOverlay;

  { 오버레이 스크롤바 — 호버 && 오버플로 시에만 썸 표시 }
  PaintScrollBars(D2D);
end;

procedure TCustomListBox.DrawOverlay;
begin
end;

procedure TCustomListBox.Resize;
begin
  inherited;

  UpdateContentSize;
end;

procedure TCustomListBox.DefaultHandler(var AMessage);
begin
  if HandleListMessage(Self, TMessage(AMessage)) then
    Exit;

  inherited DefaultHandler(AMessage);
  RefuseListMessage(TMessage(AMessage));
end;

{ ---- Win32 목록의 메시지 ---- }

function TCustomListBox.MessageItemCount: Integer;
begin
  Result := ItemCount;
end;

function TCustomListBox.MessageItemText(AIndex: Integer): string;
begin
  Result := ItemAt(AIndex).Caption;
end;

function TCustomListBox.MessageItemsOwned: Boolean;
begin
  Result := CanModifyItems;
end;

function TCustomListBox.AddMessageItem(const AText: string): Integer;
begin
  Result := FItems.Add(AText).Index;
end;

procedure TCustomListBox.InsertMessageItem(AIndex: Integer; const AText: string);
begin
  InsertItemAt(AIndex, AText);
end;

procedure TCustomListBox.DeleteMessageItem(AIndex: Integer);
begin
  RemoveItemAt(AIndex);
end;

procedure TCustomListBox.ClearMessageItems;
begin
  if CanModifyItems then
    Clear
  else
    VirtualCount := 0;
end;

function TCustomListBox.GetMessageItemData(AIndex: Integer): NativeInt;
begin
  Result := NativeInt(Pointer(ItemObject(AIndex)));
end;

procedure TCustomListBox.SetMessageItemData(AIndex: Integer; AValue: NativeInt);
begin
  FItems[AIndex].Data := TObject(Pointer(AValue));
end;

function TCustomListBox.GetMessageItemIndex: Integer;
begin
  Result := CurrentRow;
end;

procedure TCustomListBox.SetMessageItemIndex(AValue: Integer);
begin
  SelectedIndex := AValue;
end;

function TCustomListBox.SelectsMany: Boolean;
begin
  Result := FMultiSelect;
end;

function TCustomListBox.IsItemChosen(AIndex: Integer): Boolean;
begin
  Result := GetSelected(AIndex);
end;

procedure TCustomListBox.ChooseItem(AIndex: Integer; AValue: Boolean);
begin
  SetSelected(AIndex, AValue);
  if AValue then
    AnchorRow := AIndex;
end;

procedure TCustomListBox.ChooseAll(AValue: Boolean);
begin
  if AValue then
    SelectAll
  else
    ClearSelection;
end;

function TCustomListBox.GetSelectionAnchor: Integer;
begin
  Result := if FMultiSelect and (AnchorRow < ItemCount) then AnchorRow else CurrentRow;
end;

procedure TCustomListBox.SetSelectionAnchor(AValue: Integer);
begin
  AnchorRow := AValue;
end;

function TCustomListBox.IsItemShown(AIndex: Integer): Boolean;
begin
  var LRow := ItemClientRect(AIndex);
  if InColumns then
  begin
    Exit((LRow.Right > 0) and (LRow.Left < ColumnArea.X));
  end;

  Result := (LRow.Bottom > EffectiveHeaderHeight) and (LRow.Top < ContentBottom);
end;

function TCustomListBox.NearestItem(AX, AY: Integer; out AInside: Boolean): Integer;
begin
  var LFirst := EffectiveHeaderHeight;
  var LLast := ContentBottom - 1;
  AInside := (AX >= 0) and (AX < ClientWidth) and (AY >= LFirst) and (AY <= LLast);
  if InColumns then
  begin
    LLast := LFirst + ColumnRows * FItemHeight - 1;
    Result := ItemAtPoint(Max(0, Min(AX, ColumnArea.X - 1)), Max(LFirst, Min(AY, LLast)));
  end
  else
  begin
    Result := ItemAtY(Max(LFirst, Min(AY, LLast)));
  end;

  if Result < 0 then
  begin
    AInside := False;
    Result := ItemCount - 1;
  end;
end;

function TCustomListBox.GetLineHeight(AIndex: Integer): Integer;
begin
  Result := if (AIndex >= 0) and (AIndex < ItemCount) then ItemHeightAt(AIndex) else FItemHeight;
end;

procedure TCustomListBox.SetLineHeight(AValue: Integer);
begin
  ItemHeight := AValue;
end;

function TCustomListBox.SetVirtualItemCount(AValue: Integer): Boolean;
begin
  Result := (AValue >= 0) and (VirtualMode or Assigned(FOnGetItem));
  if Result then
    VirtualCount := AValue;
end;

procedure TCustomListBox.InsertItemAt(AIndex: Integer; const ACaption: string);
begin
  { 주의: TCollection.Insert 는 <b>그 자리에</b> 새 항목을 만든다 — Add 후 Move 가 아니다. }
  var LItem := FItems.Insert(AIndex) as TListItem;
  { 준 자리를 지킨다 — Sorted 여도 }
  LItem.FCaption := ACaption;
  LItem.Changed(False);
  Invalidate;
end;

procedure TCustomListBox.RemoveItemAt(AIndex: Integer);
begin
  FItems.Delete(AIndex);
  FHoverIndex := -1;
  ChangeHotPart(NO_PART);
  UpdateContentSize;
  Invalidate;
end;

{ ---- 가로 스크롤 ---- }

function TCustomListBox.GetScrollWidth: Integer;
begin
  Result := FScrollWidth;
end;

procedure TCustomListBox.SetScrollWidth(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FScrollWidth = AValue then
    Exit;

  FScrollWidth := AValue;
  { 목록은 세로 바만 켠 채로 태어난다. 바를 아예 끈 목록(sbvNone)은 그대로 둔다 }
  if (FScrollWidth > 0) and (ScrollBarVisible = sbvVertical) then
    ScrollBarVisible := sbvBoth
  else
  if (FScrollWidth = 0) and (FColumns = 0) and (ScrollBarVisible = sbvBoth) then
    ScrollBarVisible := sbvVertical;
  UpdateContentSize;
  Invalidate;
end;

function TCustomListBox.ContentExtent: Integer;
begin
  if InColumns then
  begin
    Exit(ColumnsExtent);
  end;

  Result := if FShowCheckBoxes and (FCheckStyle = lcsSwitch) then 0 else FScrollWidth;
end;

function TCustomListBox.ContentShift: Integer;
begin
  Result := if ContentExtent > 0 then ScrollLeft else 0;
end;

function TCustomListBox.EnsureItemTops: Boolean;
begin
  { 주의: 가상 모드에서도 누적 높이를 든다. 들지 않으면 그리기·마우스 이동·내용 높이가 매번 0번부터 전 항목을
    이벤트로 물어, 항목이 많을수록 마우스를 움직이는 것만으로 멈춘다. 가상 항목의 높이가 달라지면(설명·구분선)
    VirtualItemsChanged 로 알려야 한다 — 줄 수가 같으면 컨트롤은 알 길이 없다. }
  var LCount := ItemCount;
  if FItemTopsValid and (Length(FItemTops) = LCount + 1) and
    (FItemTopsHeight = FItemHeight) and (FItemTopsPPI = CurrentPPI) then
  begin
    if FContentSizeStale then
    begin
      PushContentSize;
    end;

    Exit(True);
  end;

  // 누적 높이를 다시 짠다 — 같은 주기로 드는 가상 모드의 캐시(아이콘 유무·셀 수 있는 항목 수)도 버린다.
  if VirtualMode then
  begin
    FHasIconValid := False;
    FVirtCheckableValid := False;
  end;

  SetLength(FItemTops, LCount + 1);
  FItemTops[0] := 0;
  for var I := 0 to LCount - 1 do
  begin
    FItemTops[I + 1] := FItemTops[I] + ItemHeightAt(I);
  end;

  FItemTopsHeight := FItemHeight;
  FItemTopsPPI := CurrentPPI;
  FItemTopsValid := True;
  Result := True;

  if FContentSizeStale then
  begin
    PushContentSize;
  end;
end;

procedure TCustomListBox.PushContentSize;
begin
  FContentSizeStale := False;

  { 콘텐츠 크기는 베이스로 — SyncViewport 가 핸들/PPI/뷰포트를 처리한다.
    핸들 없을 때 ClientWidth 접근은 핸들을 강제 생성 → 부모 미설정 시 "no parent window".
    콘텐츠 폭은 Paint 에서 실제 ClientWidth 로 재설정되므로 핸들 없으면 0 으로 둔다. }
  var LWidth := 0;
  if HandleAllocated then
  begin
    LWidth := ClientWidth;
  end;

  SetContentSize(Max(LWidth, ContentExtent), if InColumns then GetContentHeight else FItemTops[High(FItemTops)]);
end;

function TCustomListBox.ItemIndexAtContentY(AContentY: Integer): Integer;
begin
  var LCount := Length(FItemTops) - 1;
  if (AContentY < 0) or (LCount <= 0) or (AContentY >= FItemTops[LCount]) then
  begin
    Exit(-1);
  end;

  // FItemTops[LLo] <= AContentY < FItemTops[LHi] 를 지키며 좁힌다.
  var LLo := 0;
  var LHi := LCount;
  while LHi - LLo > 1 do
  begin
    var LMid := (LLo + LHi) div 2;
    if FItemTops[LMid] <= AContentY then
    begin
      LLo := LMid;
    end
    else
    begin
      LHi := LMid;
    end;
  end;

  Result := LLo;
end;

procedure TCustomListBox.SyncContentSize;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LWidth := 0;
  if HandleAllocated then
  begin
    LWidth := ClientWidth;
  end;

  SetContentSize(Max(LWidth, ContentExtent), GetContentHeight);
end;

procedure TCustomListBox.UpdateContentSize;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 배치가 바뀌었다는 통지다 — 누적 높이를 버린다. 다시 재는 것은 그 값을 처음 쓸 때다(그리기, 위치 찾기, 스크롤:
    모두 EnsureItemTops 를 거친다). 여기서 바로 재면 항목을 하나 넣을 때마다 전체를 다시 더해, 8,000개를 넣는 데
    3.6초가 걸렸다(항목 수의 제곱). }
  FItemTopsValid := False;
  FHasIconValid := False;
  FContentSizeStale := True;

  if HandleAllocated then
  begin
    Invalidate;
  end;
end;

procedure TCustomListBox.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  { Enter·Esc 는 대화상자의 기본·취소 단추가 먼저다(델파이의 목록과 같다). 받을 단추가 없으면 KeyDown 까지 온다 }
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

procedure TCustomListBox.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;
  { OnCancel 을 단 목록(드롭다운·팝업 안)은 Esc 를 스스로 쓴다 }
  if (AMsg.CharCode = VK_ESCAPE) and Assigned(FOnCancel) then
    AMsg.Result := 1;
end;

function TCustomListBox.FindItem(const AText: string; AStart: Integer): Integer;
begin
  if VirtualMode and Assigned(FOnDataFind) then
  begin
    Exit(DataFind(AText));
  end;

  Result := FindItemText(ItemCount, AStart, AText, False,
    function(AIndex: Integer): string
    begin
      Result := ItemAt(AIndex).Caption;
    end);
end;

function TCustomListBox.FindExact(const AText: string; AStart: Integer): Integer;
begin
  Result := FindItemText(ItemCount, AStart, AText, True,
    function(AIndex: Integer): string
    begin
      Result := ItemAt(AIndex).Caption;
    end);
end;

function TCustomListBox.SelectString(const AText: string): Boolean;
begin
  var LIndex := FindItem(AText);
  Result := LIndex >= 0;
  if Result then
  begin
    SelectedIndex := LIndex;
  end;
end;

function TCustomListBox.ItemRect(AIndex: Integer): TRect;
begin
  Result := ItemClientRect(AIndex);
end;

procedure TCustomListBox.SelectRange(AFrom, ATo: Integer; AValue: Boolean);
begin
  if not FMultiSelect then
  begin
    Exit;
  end;

  for var I := Max(0, Min(AFrom, ATo)) to Min(ItemCount - 1, Max(AFrom, ATo)) do
  begin
    if not AValue or IsPickable(I) then
    begin
      SetItemSelected(I, AValue);
    end;
  end;

  Invalidate;
end;

function TCustomListBox.SelectedIndices: TArray<Integer>;
begin
  SetLength(Result, ItemCount);
  var LCount := 0;
  for var I := 0 to ItemCount - 1 do
  begin
    if GetSelected(I) then
    begin
      Result[LCount] := I;
      Inc(LCount);
    end;
  end;

  SetLength(Result, LCount);
end;

function TCustomListBox.GetTopIndex: Integer;
begin
  if InColumns then
  begin
    { 맨 왼쪽에 다 보이는 열의 첫 항목 }
    Exit(Min(Max(0, ItemCount - 1), ((ScrollLeft + ColumnWidth - 1) div ColumnWidth) * ColumnRows));
  end;

  EnsureItemTops;
  Result := Max(0, ItemIndexAtContentY(ScrollTop));
end;

procedure TCustomListBox.SetTopIndex(AValue: Integer);
begin
  if (AValue < 0) or (AValue >= ItemCount) then
  begin
    Exit;
  end;

  if InColumns then
  begin
    EnsureItemTops;
    ScrollLeft := (AValue div ColumnRows) * ColumnWidth;
    Exit;
  end;

  EnsureItemTops;
  ScrollTop := FItemTops[AValue];
end;

function TCustomListBox.ItemClientRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit;
  end;

  if InColumns then
  begin
    var LLeft := (AIndex div ColumnRows) * ColumnWidth - ScrollLeft;
    var LCellTop := EffectiveHeaderHeight + (AIndex mod ColumnRows) * FItemHeight;
    Exit(Rect(LLeft, LCellTop, LLeft + ColumnWidth, LCellTop + FItemHeight));
  end;

  var LTop := ContentTop;
  if EnsureItemTops then
  begin
    Inc(LTop, FItemTops[AIndex]);
  end
  else
  begin
    for var I := 0 to AIndex - 1 do
    begin
      LTop := LTop + ItemHeightAt(I);
    end;
  end;

  Result := Rect(0, LTop, ClientWidth, LTop + ItemHeightAt(AIndex));
end;

function TCustomListBox.IsPickable(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < ItemCount) and not ItemAt(AIndex).IsSeparator and
    not ItemAt(AIndex).IsGroupHeader and ItemAt(AIndex).Enabled;
end;

procedure TCustomListBox.PickMulti(AIndex: Integer; AShift: TShiftState);
begin
  if not IsPickable(AIndex) then
  begin
    Exit;
  end;

  if (ssShift in AShift) then
  begin
    var LAnchor := AnchorRow;
    if (LAnchor < 0) or (LAnchor >= ItemCount) then
    begin
      LAnchor := CurrentRow;
    end;

    if LAnchor < 0 then
    begin
      LAnchor := AIndex;
    end;

    AnchorRow := LAnchor;
    if not (ssCtrl in AShift) then
    begin
      for var I := 0 to ItemCount - 1 do
      begin
        SetItemSelected(I, False);
      end;
    end;

    for var I := System.Math.Min(LAnchor, AIndex) to System.Math.Max(LAnchor, AIndex) do
    begin
      if IsPickable(I) then
      begin
        SetItemSelected(I, True);
      end;
    end;
  end
  else
  if ssCtrl in AShift then
  begin
    SetItemSelected(AIndex, not GetSelected(AIndex));
    AnchorRow := AIndex;
  end
  else
  begin
    for var I := 0 to ItemCount - 1 do
    begin
      SetItemSelected(I, False);
    end;

    SetItemSelected(AIndex, True);
    AnchorRow := AIndex;
  end;
end;

procedure TCustomListBox.PickByKey(AIndex: Integer; AShift: TShiftState);
begin
  if FMultiSelect and not ((ssCtrl in AShift) and not (ssShift in AShift)) then
  begin
    PickMulti(AIndex, AShift);
  end;

  SelectByKey(AIndex);
end;

procedure TCustomListBox.KeyPress(var AKey: Char);
const
  TYPEAHEAD_RESET_MS = 1000;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if (AKey < ' ') or (ItemCount = 0) then
  begin
    Exit;
  end;

  var LNow := Winapi.Windows.GetTickCount;
  if (FTypeAhead <> '') and (LNow - FTypeAheadTick > TYPEAHEAD_RESET_MS) then
  begin
    FTypeAhead := '';
  end;

  FTypeAheadTick := LNow;

  { 같은 글자를 거듭 치면 그 글자로 시작하는 항목을 차례로 돈다(윈도우 목록과 같다) }
  var LPrefix := FTypeAhead + AKey;
  var LStart := CurrentRow + 1;
  if (Length(FTypeAhead) = 1) and SameText(FTypeAhead, string(AKey)) then
  begin
    LPrefix := string(AKey);
  end
  else
  if FTypeAhead <> '' then
  begin
    { 접두어를 늘려 가는 중이면 지금 고른 행부터 본다 }
    LStart := System.Math.Max(CurrentRow, 0);
  end;

  var LFound := -1;
  { 앱이 찾아 주면 줄마다 묻지 않는다. 바로 다음 줄도 맞으면 그 줄이 먼저다 — 앱은 늘 첫 줄을 답한다 }
  var LAsksApp := VirtualMode and Assigned(FOnDataFind);
  for var I := 0 to if LAsksApp then 0 else ItemCount - 1 do
  begin
    var LIdx := (LStart + I) mod ItemCount;
    if IsPickable(LIdx) and SameText(Copy(ItemAt(LIdx).Caption, 1, Length(LPrefix)), LPrefix) then
    begin
      LFound := LIdx;
      Break;
    end;
  end;

  if LAsksApp and (LFound < 0) then
  begin
    LFound := DataFind(LPrefix);
    if (LFound >= 0) and not IsPickable(LFound) then
    begin
      LFound := -1;
    end;
  end;

  if LFound >= 0 then
  begin
    FTypeAhead := LPrefix;
    PickByKey(LFound, []);
    AKey := #0;
  end
  else
  if Length(LPrefix) > 1 then
  begin
    FTypeAhead := '';
  end;
end;

procedure TCustomListBox.SelectByKey(AIndex: Integer);
begin
  CurrentRow := AIndex;
  EnsureItemVisible(CurrentRow);
  Invalidate;

  DoSelect(CurrentRow);
  { Windows' list: a line chosen with a key is a click too }
  if not FreedInEvent then
  begin
    Click;
  end;
end;

procedure TCustomListBox.SelectItemByUIA(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit;
  end;

  if ItemAt(AIndex).IsSeparator or not ItemAt(AIndex).Enabled then
  begin
    Exit;
  end;

  CurrentRow := AIndex;
  EnsureItemVisible(CurrentRow);
  Invalidate;

  { 익명 메서드 필드는 지역 복사 후 호출 — 실행 중 자기해제(UAF) 방지 }
  ItemAt(AIndex).DoSelect;
  DoSelect(CurrentRow);
end;

function TCustomListBox.UIARole: TUIARole;
begin
  Result := urList;
end;

function TCustomListBox.AgentOptions: TArray<string>;
begin
  Result := nil;

  for var I := 0 to ItemCount - 1 do
  begin
    var LItem := ItemAt(I);

    { 구분선은 고를 수 없다 — 캡션이 비어 있어도 선택지 자리를 차지하면 안 된다. }
    if LItem.IsSeparator then
    begin
      Continue;
    end;

    Result := Result + [LItem.Caption];
  end;
end;

function TCustomListBox.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomListBox.UIAValue: string;
begin
  Result := '';
end;

function TCustomListBox.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection, upScroll];
end;

function TCustomListBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomListBox.UIAInvoke;
begin
  // 리스트 루트는 Invoke 대상 아님(no-op).
end;

function TCustomListBox.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomListBox.UIAToggle;
begin
  // no-op.
end;

function TCustomListBox.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomListBox.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCustomListBox.UIASelectedElements: TUIAElements;
begin
  { 주의: UIAElements 는 뷰포트에 걸치는 항목만 담는다(관례). 선택 항목이 스크롤 밖이면
    GetSelection 이 "선택 없음"으로 읽히므로, 여기서는 화면 여부와 무관하게 낸다.
    경계는 화면 밖 좌표가 될 수 있고 그것이 정확한 보고다. }
  Result := nil;

  if (CurrentRow < 0) or (CurrentRow >= ItemCount) then
  begin
    Exit;
  end;

  if ItemAt(CurrentRow).IsSeparator then
  begin
    Exit;
  end;

  var LRow := ItemClientRect(CurrentRow);
  var LTopLeft := ClientToScreen(LRow.TopLeft);
  var LBotRight := ClientToScreen(LRow.BottomRight);

  SetLength(Result, 1);
  Result[0] := Default(TUIAElement);
  Result[0].Id := CurrentRow;
  Result[0].ParentId := -1;
  Result[0].Role := urListItem;
  Result[0].Name := ItemAt(CurrentRow).Caption;
  Result[0].Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
  Result[0].Patterns := [upSelectionItem, upInvoke];
  Result[0].Row := -1;
  Result[0].Col := -1;
  Result[0].Selected := True;
  Result[0].Enabled := ItemAt(CurrentRow).Enabled;
  Result[0].Level := -1;
end;

function TCustomListBox.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  if ItemCount = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    { 주의: 항목이 적으면 <b>전부</b> 낸다 — 스크롤 밖을 빼면 "세 번째를 고르라"가
      스크롤 위치에 따라 갈리고, 선택 통지도 반쪽이 된다(통지는 가는데 클라이언트가
      그 항목을 못 찾는다). 많으면 종전대로 화면에 걸친 것만 — 성능 때문이다. }
    var LEmitAll := UIAEmitAll(ItemCount);

    var LHdrH := EffectiveHeaderHeight;
    var LY := ContentTop;
    for var I := 0 to ItemCount - 1 do
    begin
      var LItemH := ItemHeightAt(I);

      { 구분선은 언제나 뺀다 — 장식이라 고를 수 없다. }
      if ItemAt(I).IsSeparator then
      begin
        LY := LY + LItemH;
        Continue;
      end;

      if InColumns and not LEmitAll and not IsItemShown(I) then
      begin
        Continue;
      end;

      // 뷰포트 밖(위/아래)은 스킵 — 머리글에 가린 행도 보이지 않는 것으로 친다.
      if not InColumns and not LEmitAll and (LY + LItemH <= LHdrH) then
      begin
        LY := LY + LItemH;
        Continue;
      end;

      if not InColumns and not LEmitAll and (LY >= ContentBottom) then
      begin
        Break;
      end;

      var LClientRect := if InColumns then ItemClientRect(I) else Rect(0, LY, ClientWidth, LY + LItemH);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := ItemAt(I).Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := ShownSelected(I, ItemAt(I));
      LElement.Enabled := ItemAt(I).Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);

      LY := LY + LItemH;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCustomListBox.UIAElementInvoke(const AId: Integer);
begin
  // 항목 활성화 = 선택 경로(리스트박스는 선택이 곧 활성화).
  SelectItemByUIA(AId);
end;

procedure TCustomListBox.UIAElementSelect(const AId: Integer);
begin
  SelectItemByUIA(AId);
end;

procedure TCustomListBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 리스트 항목은 확장/축소 개념 없음(no-op).
end;

function TCustomListBox.UIASelected: Boolean;
begin
  // 리스트 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TCustomListBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomListBox.UIAElementToggle(const AId: Integer);
begin
  // 리스트 항목은 체크 토글 개념 없음(no-op).
end;

function TCustomListBox.UIARange: TUIARange;
begin
  // 리스트박스는 RangeValue 패턴 미지원(Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TCustomListBox.UIARangeSetValue(const AValue: Double);
begin
  // 리스트박스는 RangeValue 패턴 미지원 — 무동작.
end;

function TCustomListBox.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TCustomListBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TListBox (IEditTarget)'}
function TCustomListBox.CanCut: Boolean;
begin
  Result := False;
end;

function TCustomListBox.CanCopy: Boolean;
begin
  Result := False;
end;

function TCustomListBox.CanPaste: Boolean;
begin
  Result := False;
end;

function TCustomListBox.CanDelete: Boolean;
begin
  Result := SelectedCount > 0;
end;

function TCustomListBox.CanSelectAll: Boolean;
begin
  Result := MultiSelect and (Count > 0);
end;

procedure TCustomListBox.EditCut;
begin
end;

procedure TCustomListBox.EditCopy;
begin
end;

procedure TCustomListBox.EditPaste;
begin
end;

procedure TCustomListBox.EditDelete;
begin
  DeleteSelected;
end;

procedure TCustomListBox.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TListBox]);

end.
