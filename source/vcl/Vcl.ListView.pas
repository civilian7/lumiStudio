/// <summary>
///   D2D 기반 범용 리스트 컨트롤. Report/LargeIcon/SmallIcon/List 4가지 ViewStyle과
///   컬럼 헤더·정렬·virtual 아이콘 훅·선택/호버·키보드 네비게이션을 지원합니다.
/// </summary>
unit Vcl.ListView;

interface

{$REGION 'uses'}
uses
  Vcl.ControlCommands,
  Vcl.ActionTargets,
  System.UITypes,
  System.SysUtils,
  Vcl.Clipbrd,
  System.Classes,
  System.Math,
  System.Types,
  System.Generics.Collections,
  System.Generics.Defaults,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.D2D1,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Glyphs,
  Vcl.ImgList,
  Vcl.Canvas,        { TCanvasBase — IPrintable.PrintPage 의 캔버스 }
  Vcl.Printers,         { IPrintable — 인쇄 계약 }
  Vcl.ScrollControl,
  Vcl.ItemSearch,
  Vcl.Themes,
  Vcl.EditTarget,     { IEditTarget }
  Vcl.Edit,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   표시 행 하나 — 항목이거나 <b>그룹 머리글</b>이다.
  /// </summary>
  /// <remarks>
  ///   주의: 그룹을 켜면 화면의 행 수가 항목 수보다 많아진다. 그때부터 "행"과 "항목"은 다른
  ///   것이고, 둘을 섞으면 머리글을 항목으로 착각해 엉뚱한 줄을 고르거나 지우게 된다 —
  ///   그래서 <b>행↔항목 변환을 이 목록 하나로</b> 모은다.
  /// </remarks>
  TListViewRow = record
    /// <summary>이 행이 그룹 머리글인가.</summary>
    IsHeader: Boolean;
    /// <summary>항목 행이면 <c>Items</c> 인덱스, 머리글이면 -1.</summary>
    ItemIndex: Integer;
    /// <summary>머리글이면 그룹 이름(그룹 컬럼의 값), 항목 행이면 빈 문자열.</summary>
    GroupText: string;
  end;

  /// <summary>TListView 의 표시 스타일.</summary>
  TListViewStyle = (
    lvsLargeIcon,
    lvsSmallIcon,
    lvsList,
    lvsReport
  );

  /// <summary>리스트 아이템 인덱스를 전달하는 이벤트 핸들러 타입.</summary>
  TListItemEvent = procedure(ASender: TObject; AIndex: Integer) of object;

  /// <summary>
  ///   상세(Report) 모드에서 셀 <b>글자</b>를 직접 그릴 때 쓰는 핸들러 타입.
  /// </summary>
  /// <remarks>
  ///   주의: 배경·교차행·선택/호버 강조·아이콘·격자선은 컨트롤이 <b>이미 그린 뒤</b>에 불립니다 —
  ///   앱은 글자만 얹으면 되고, <c>AHandled := True</c> 로 기본 글자 출력만 건너뜁니다.
  ///   (항목 전체를 가져가는 <c>TListBox.OnPaintItem</c> 과 다른 지점입니다. 그쪽은
  ///   <c>AHandled := True</c> 면 삭제 버튼까지 사라집니다.)
  /// </remarks>
  TListViewDrawCellEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    ARow, AColumn: Integer; const ARect: TRect; const AText: string;
    AAlignment: TAlignment; AColor: TColor; var AHandled: Boolean) of object;

  /// <summary>컬럼 정렬 방향. 헤더를 누를 때마다 오름 → 내림 → 없음 순으로 순환합니다.</summary>
  TListSortDirection = (
    lsdNone,
    lsdAscending,
    lsdDescending
  );

  /// <summary>
  ///   정렬 단계 하나. 여러 개를 쌓으면 <b>1순위 → 2순위</b> 순으로 비교합니다
  ///   (앞 단계 값이 같을 때만 다음 단계를 본다).
  /// </summary>
  TListSortLevel = record
    Col: Integer;
    Dir: TListSortDirection;
  end;

  /// <summary>
  ///   TListView 의 컬럼 정의. 상세(Report) 모드에서 헤더와 셀 너비를 결정합니다.
  /// </summary>
  TListColumn = class(TCollectionItem)
  private
    FAlignment: TAlignment;
    FCaption: string;
    FWidth: Integer;
    procedure SetAlignment(AValue: TAlignment);
    procedure SetCaption(const AValue: string);
    procedure SetWidth(AValue: Integer);
  public
    constructor Create(ACollection: TCollection); override;
  published
    { 주의: published 여야 디자이너 컬렉션 에디터와 .dfm 스트리밍이 값을 싣는다 —
      public 에 두면 컬럼을 만들어도 캡션·너비가 조용히 사라진다. }

    /// <summary>셀 텍스트 가로 정렬(상세 모드). 기본 taLeftJustify. 크기 컬럼 등은 taRightJustify.</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>컬럼 헤더에 표시되는 캡션.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>컬럼 너비(96DPI 기준 논리 픽셀). 기본값 80.</summary>
    property Width: Integer read FWidth write SetWidth default 80;
  end;

  /// <summary>
  ///   TListColumn 의 컬렉션. 디자인타임에서 컬럼을 추가/편집합니다.
  /// </summary>
  TListColumns = class(TControlOwnedCollection)
  private
    function  GetColumn(AIndex: Integer): TListColumn;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>컬럼을 추가하고 반환합니다.</summary>
    function  Add: TListColumn; overload;
    /// <summary>제목·폭·정렬을 지정해 컬럼을 추가합니다(코드 조립용).</summary>
    /// <param name="ACaption">머리글 텍스트.</param>
    /// <param name="AWidth">컬럼 폭(96DPI 논리 px, 기본 80).</param>
    /// <param name="AAlignment">셀 정렬(기본 좌측).</param>
    /// <returns>추가된 컬럼.</returns>
    function  Add(const ACaption: string; AWidth: Integer = 80;
      AAlignment: TAlignment = taLeftJustify): TListColumn; overload;
    /// <summary>인덱스로 컬럼에 접근합니다.</summary>
    property Columns[AIndex: Integer]: TListColumn read GetColumn; default;
  end;

  TListItems = class;

  /// <summary>TListView 의 개별 아이템.</summary>
  TListItem = class(TCollectionItem)
  private
    FCaption: string;
    FChecked: Boolean;
    FData: TObject;
    FIconName: string;
    FImageIndex: Integer;
    FOwnsData: Boolean;
    FSelected: Boolean;
    FSeq: Integer;      // 추가된 순서 — 정렬 해제 시 원래 순서를 되살리는 열쇠
    FSubItems: TStrings;
    procedure SetCaption(const AValue: string);
    procedure SetChecked(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetSubItems(AValue: TStrings);
  protected
    function  GetDisplayName: string; override;
    procedure SetCollection(AValue: TCollection); override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>사용자 정의 데이터 객체.</summary>
    property Data: TObject read FData write FData;
    /// <summary>True이면 소멸자에서 Data를 자동 해제합니다.</summary>
    property OwnsData: Boolean read FOwnsData write FOwnsData;
    /// <summary>항목이 보이도록 꼭 필요한 만큼만 굴립니다. 델파이처럼 늘 True 입니다.</summary>
    /// <param name="APartialOK">True 면 항목의 일부라도 보일 때는 굴리지 않습니다.</param>
    function MakeVisible(APartialOK: Boolean): Boolean;
  published
    /// <summary>첫 번째 컬럼에 표시되는 캡션.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   2번째 컬럼부터의 텍스트. SubItems[0] = 2번째 컬럼값.
    ///   Report 모드에서 사용됩니다.
    /// </summary>
    property SubItems: TStrings read FSubItems write SetSubItems;
    /// <summary>아이콘 이미지 인덱스. -1이면 아이콘 없음.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>
    ///   SVG 아이콘 이름(전역 레지스트리 키). <see cref="ImageIndex"/> 가 유효하면 그쪽이 우선합니다.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   체크 상태. <see cref="TListView.ShowCheckBoxes"/> 가 켜져 있을 때만 표시됩니다.
    /// </summary>
    property Checked: Boolean read FChecked write SetChecked default False;

  public
    /// <summary>
    ///   선택 상태. 단일 선택에서도 유지되므로 그리기·조회는 항상 이 값을 본다.
    /// </summary>
    /// <remarks>
    ///   직접 대입하지 말고 <see cref="TListView.SelectedIndex"/> 나
    ///   <c>SelectItem</c>/<c>ClearSelection</c> 를 쓴다 — 앵커·포커스와 어긋나지 않게.
    /// </remarks>
    property Selected: Boolean read FSelected write FSelected;
    /// <summary>
    ///   추가된 순서(0부터). <b>정렬을 해제하면 이 순서로 되돌아갑니다.</b>
    /// </summary>
    /// <remarks>
    ///   주의: 정렬은 목록을 제자리에서 재배열하므로, 이 값이 없으면 "정렬 없음"으로 돌아갈 방법이
    ///   없다 — 3상태 정렬의 세 번째 상태가 성립하려면 원래 순서를 기억해야 한다.
    /// </remarks>
    property Seq: Integer read FSeq;
  end;

  /// <summary>항목 이름을 고치기 직전. <c>AAllowEdit</c> 를 <c>False</c> 로 주면 편집기가 뜨지 않는다.</summary>
  TListViewEditingEvent = procedure(ASender: TObject; AItem: TListItem; var AAllowEdit: Boolean) of object;
  /// <summary>항목 이름을 고친 뒤, <c>Caption</c> 에 넣기 전. <c>AText</c> 를 바꾸면 그 글자가 들어간다.</summary>
  TListViewEditedEvent = procedure(ASender: TObject; AItem: TListItem; var AText: string) of object;

  /// <summary>
  ///   <see cref="TListItem"/> 의 컬렉션. 폼 디자이너에서 항목을 만들고 편집할 수 있습니다.
  /// </summary>
  TListItems = class(TControlOwnedCollection)
  public
    { 주의: TCollection 의 기본 열거자는 TCollectionItem 을 준다 — for-in 을 쓰려면
      타입이 실린 열거자가 필요하다. }
    type
      TEnumerator = record
      private
        FCollection: TListItems;
        FIndex: Integer;
        function  GetCurrent: TListItem;
      public
        function  MoveNext: Boolean;
        /// <summary>현재 항목.</summary>
        property Current: TListItem read GetCurrent;
      end;
  private
    { 체크된 항목 수 — 항목의 SetChecked·SetCollection 이 유지한다.
      주의: Paint 가 머리글 3-상태를 매번 물으므로 O(N) 순회를 없애려고 둔다. 경로가 둘뿐이라
      (체크 세터 · 컬렉션 출입) 추가·삭제·Clear·Assign 이 모두 여기로 모인다. }
    FCheckedCount: Integer;
    function  GetItem(AIndex: Integer): TListItem;
    procedure SetItem(AIndex: Integer; AValue: TListItem);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>빈 항목을 추가하고 반환합니다.</summary>
    function  Add: TListItem; overload;
    /// <summary>캡션을 지정해 항목을 추가합니다(코드 조립용).</summary>
    function  Add(const ACaption: string): TListItem; overload;
    /// <summary>
    ///   비교자로 항목 순서를 바꿉니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>TCollection</c> 에는 정렬이 없다 — 사본을 정렬한 뒤 <c>Index</c> 를 다시 매긴다.
    ///   갱신 알림은 한 번만 나가도록 <c>BeginUpdate</c> 로 감싼다.
    /// </remarks>
    procedure Sort(const AComparer: IComparer<TListItem>);
    /// <summary>for-in 순회를 지원합니다.</summary>
    function  GetEnumerator: TEnumerator;
    /// <summary>인덱스로 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TListItem read GetItem write SetItem; default;
  end;

  { 델파이 Vcl.ComCtrls 의 이름들 — 옮긴 코드가 쓴다. 리스트 뷰는 값만 보관한다(TCustomListView 의 주석 참조). }
  THotTrackStyle = (htHandPoint, htUnderlineCold, htUnderlineHot);
  THotTrackStyles = set of THotTrackStyle;
  TIconArrangement = (iaTop, iaLeft);

  TIconOptions = class(TPersistent)
  private
    FArrangement: TIconArrangement;
    FAutoArrange: Boolean;
    FWrapText: Boolean;
  public
    constructor Create;
    procedure Assign(ASource: TPersistent); override;
  published
    property Arrangement: TIconArrangement read FArrangement write FArrangement default iaTop;
    property AutoArrange: Boolean read FAutoArrange write FAutoArrange default False;
    property WrapText: Boolean read FWrapText write FWrapText default True;
  end;

  /// <summary>
  ///   D2D 기반 범용 리스트 컨트롤. ViewStyle로 Report/LargeIcon/SmallIcon/List 모드를
  ///   전환합니다. 아이콘은 ItemIconBitmap 오버라이드로 제공합니다.
  /// </summary>
  TCustomListView = class(TScrollControl, IAccessibleControl, IAccessibleSelectionState,
    IPrintable, IEditTarget, IExportTarget, ICommandProvider)
  private
    FDefaultPopupMenu: Boolean;
    { 96DPI 기준 논리 크기 상수 }
    { 헤더 높이는 공용 표준을 쓴다(Vcl.Controls.HEADER_HEIGHT) — 따로 두면 TGrid 와 나란히
      놓았을 때 어긋난다. }
    const HEADER_HEIGHT_LOGICAL     = HEADER_HEIGHT;
    const ROW_HEIGHT_LOGICAL        = 22;
    const ICON_SIZE_LOGICAL         = 16;
    const ICON_GAP_LOGICAL          = 4;
    const TEXT_PAD_LOGICAL          = 6;
    const HEADER_DIV_PAD_LOGICAL    = 3;
    const LARGE_ICON_SIZE_LOGICAL   = 32;
    const LARGE_CELL_WIDTH_LOGICAL  = 72;
    const LARGE_CELL_HEIGHT_LOGICAL = 56;
    const CELL_PAD_LOGICAL          = 4;
    const SMALL_CELL_WIDTH_LOGICAL  = 120;
    const RESIZE_GRIP_LOGICAL       = 4;
    const MIN_COL_WIDTH_LOGICAL     = 24;
    function  IsColumnsStored: Boolean;
    function  IsItemsStored: Boolean;
  private
    FColumns: TListColumns;
    FGridLines: Boolean;
    FHoverIndex: Integer;
    FImagesLink: TImageListLink;
    FItems: TListItems;
    FResizeStartW: Integer;
    FResizeStartX: Integer;
    FResizingCol: Integer;
    FAnchorIndex: Integer;   { Shift 범위 선택의 기준점 }
    FMultiSelect: Boolean;
    FSelectedIndex: Integer;
    FTypeAhead: string;         { 글자를 쳐서 찾는 중인 접두어 }
    FTypeAheadTick: Cardinal;   { 마지막 글자를 친 시각(ms) }
    FShowCheckBoxes: Boolean;
    { 델파이 호환 — 값만 보관한다(선언부 주석 참조) }
    FFlatScrollBars: Boolean;
    FHideSelection: Boolean;
    FHotTrack: Boolean;
    FHotTrackStyles: THotTrackStyles;
    FHoverTime: Integer;
    FIconOptions: TIconOptions;
    FHeaderSort: Boolean;
    FMultiSort: Boolean;
    { 주의: 정렬 상태의 단일 출처. 열·방향 필드를 따로 두면 다단계 정렬에서
      "지금 1순위가 뭐냐"를 두 곳에서 답하게 되어 어긋난다. 0번이 1순위다. }
    FSortLevels: TArray<TListSortLevel>;
    FUpdateCount: Integer;
    { 묶음(BeginUpdate) 안에서 항목이 늘거나 줄었다 — 맞추는 일은 EndUpdate 에서 한 번 }
    FItemsStale: Boolean;
    FShowRowNumbers: Boolean;
    FViewStyle: TListViewStyle;
    { 그룹 머리글 — GroupColumn 이 -1 이 아니면 표시 행 목록을 따로 만든다.
      주의: -1(기본)이면 이 배열은 비어 있고, 행 = 항목 인덱스다. }
    FGroupColumn: Integer;
    FPrintRowsPerPage: Integer;   // PreparePrint 가 잰 값 — PrintPage 가 그대로 쓴다
    FRows: TArray<TListViewRow>;

    FOnDrawCell: TListViewDrawCellEvent;
    FAllowDragReorder: Boolean;
    FDragIndex: Integer;      // 끌고 있는 항목(-1=없음)
    FDropIndex: Integer;      // 삽입 표시 위치(-1=없음)
    FDragStartY: Integer;
    FIsDragging: Boolean;
    FBandActive: Boolean;          { 빈 자리에서 끌어 사각형으로 고르는 중 }
    FBandStartX, FBandStartY: Integer;   { 사각형의 시작점(콘텐츠 좌표 — 스크롤해도 제자리) }
    FBandCurX, FBandCurY: Integer;       { 사각형의 현재 끝점(콘텐츠 좌표) }
    FBandBase: TArray<Boolean>;    { Ctrl 을 누르고 시작했으면 시작 때의 선택 상태 }

    FOnItemDblClick: TListItemEvent;
    FOnItemMoved: TListItemEvent;
    FOnItemChecked: TListItemEvent;
    FAllowItemEdit: Boolean;
    FEditItem: TListItem;          { 이름을 고치는 중인 항목(nil=없음) }
    FItemEditor: TEdit;            { 처음 고칠 때 만든다 }
    FOnEdited: TListViewEditedEvent;
    FOnEditing: TListViewEditingEvent;
    FOnSelect: TNotifyEvent;

    procedure FinishItemEdit(AAccept, ARefocus: Boolean);
    function  ItemCaptionRect(AIndex: Integer): TRect;
    procedure ItemEditorExit(Sender: TObject);
    procedure ItemEditorKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  ColAtX(AX: Integer): Integer;
    function  GetCellColCount: Integer;
    function  GetCellHeight: Integer;
    function  GetCellRowsPerCol: Integer;
    function  GetCellWidth: Integer;
    function  GetCount: Integer;
    function  GetSortColumn: Integer;
    function  GetSortDirection: TListSortDirection;
    function  SortLevelOf(ACol: Integer): Integer;
    function  GetItem(AIndex: Integer): TListItem;
    function  GetLargeIconSize: Integer;
    function  GetRowHeight: Integer;
    function  GetTotalColWidth: Integer;
    function  HeaderDividerAtX(AX: Integer): Integer;
    /// <summary>항목을 <c>AFrom</c> 자리에서 <c>ATo</c> 자리로 옮깁니다.</summary>
    /// <remarks>
    ///   주의: <see cref="OnItemMoved"/> 는 발생시키지 않습니다 — 코드로 옮기는 것은 이미
    ///   호출측이 아는 일이고, 이벤트는 <b>사용자가 끌어 옮겼을 때</b>를 위한 것입니다.
    /// </remarks>
    /// <param name="AFrom">옮길 항목의 현재 위치.</param>
    /// <param name="ATo">놓을 위치. 범위를 벗어나면 끝으로 맞춥니다.</param>
    function  CanDragReorder: Boolean;
    procedure MoveItem(AFrom, ATo: Integer);
    function  GetTopIndex: Integer;
    procedure SetTopIndex(AValue: Integer);
    function  IndexAtY(AY: Integer): Integer;
    function  AllChecked: Boolean;
    function  AnyChecked: Boolean;
    function  CheckBoxRect(AIndex: Integer): TRect;
    function  CheckBoxWidth: Integer;
    function  HeaderCheckRect: TRect;
    procedure SetColumns(AValue: TListColumns);
    procedure SetItems(AValue: TListItems);
    function  GetSelected: TListItem;
    procedure SetSelected(AValue: TListItem);
    procedure SetSelectedIndex(AValue: Integer);
    function  GetItemIndex: Integer;
    procedure UpdateBandSelection;
    function  BandRect: TRect;
    /// <summary>앵커부터 지정 항목까지를 선택 범위로 만든다(Shift 클릭·Shift 화살표).</summary>
    procedure ExtendSelectionTo(AIndex: Integer);
    procedure SetMultiSelect(AValue: Boolean);
    procedure SetShowCheckBoxes(AValue: Boolean);
    function  GetImages: TImageList;
    procedure SetGridLines(AValue: Boolean);
    procedure SetImages(AValue: TImageList);
    procedure SetShowRowNumbers(AValue: Boolean);
    procedure SetViewStyle(AValue: TListViewStyle);
    procedure SetGroupColumn(AValue: Integer);
    /// <summary>그룹 머리글을 섞은 표시 행 목록을 다시 만든다(GroupColumn 이 -1 이면 비운다).</summary>
    procedure RebuildRows;
    /// <summary>
    ///   항목 아이콘을 그린다. <see cref="ItemIconBitmap"/> 이 우선하고, 없으면
    ///   <see cref="Images"/>/<c>IconName</c> 을 쓴다. 그린 폭(0=아이콘 없음)을 돌려준다.
    /// </summary>
    function  DrawItemIcon(AIndex, AX, AY, ASize: Integer; AColor: TColor): Integer;
    /// <summary>
    ///   항목 아이콘이 차지할 폭(아이콘 + 뒤 간격). 아이콘이 없으면 0.
    ///   <see cref="DrawItemIcon"/> 과 같은 판정을 쓰되 그리지는 않는다(폭 맞춤용).
    /// </summary>
    function  ItemIconWidth(AIndex: Integer): Integer;
    procedure SortItems;
    function  ShowsPartOf(AIndex: Integer): Boolean;
    function  GetItemFocused: TListItem;
    procedure SetItemFocused(AValue: TListItem);
    procedure UpdateLayout;
    procedure ItemsChanged(AStructure: Boolean);
    procedure VisibleRange(out AFirst, ALast: Integer);
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure SetIconOptions(AValue: TIconOptions);
  protected
    function StandsFor: TCommonControlKind; override;
    { ---- 델파이 TListView 의 이름들 — 옮긴 코드가 <c>property X;</c> 로 다시 공개한다.
      BorderStyle 은 TBorderedControl 의 것(Border.Visible) ---- }
    /// <summary>항목 앞의 체크 상자 — <see cref="ShowCheckBoxes"/> 의 델파이 이름.</summary>
    property Checkboxes: Boolean read FShowCheckBoxes write SetShowCheckBoxes stored False;
    /// <summary>값만 보관한다 — 스크롤 막대의 모양은 테마가 정한다.</summary>
    property FlatScrollBars: Boolean read FFlatScrollBars write FFlatScrollBars default False;
    /// <summary>값만 보관한다(기본 True) — 선택은 포커스가 떠나도 흐린 색으로 남는다.</summary>
    property HideSelection: Boolean read FHideSelection write FHideSelection default True;
    /// <summary>값만 보관한다 — 마우스 아래 항목은 늘 강조되고, 올려 둔 것만으로 고르지는 않는다.</summary>
    property HotTrack: Boolean read FHotTrack write FHotTrack default False;
    property HotTrackStyles: THotTrackStyles read FHotTrackStyles write FHotTrackStyles default [];
    property HoverTime: Integer read FHoverTime write FHoverTime default -1;
    /// <summary>값만 보관한다 — 아이콘 보기의 배치는 폭에 맞춰 왼쪽 위부터 채운다.</summary>
    property IconOptions: TIconOptions read FIconOptions write SetIconOptions;
    function  DrawsLiteralText: Boolean; override;
    procedure CancelPointerTracking; override;
    function CanDragFrom(X, Y: Integer): Boolean; override;
    /// <summary>머리글 줄의 높이(px). Report 모드가 아니면 0.</summary>
    /// <remarks>주의: <b>파생이 마우스를 가로챌 때 필요하다</b> — 「머리글을 누른 것인가」를
    ///   가릴 길이 없으면, 끌기를 얹은 파생이 <b>컬럼 폭 조절까지 삼킨다</b>(경계에서
    ///   커서는 바뀌는데 끌어도 폭이 안 변한다).</remarks>
    function  GetHeaderHeight: Integer;
    /// <summary>그 자리에 있는 <b>항목</b>의 인덱스. 머리글·빈 자리면 -1.</summary>
    /// <remarks>주의: 파생이 「진짜 줄 위인가」를 물을 수 있어야 한다(<see cref="GetHeaderHeight"/>
    ///   와 같은 이유).</remarks>
    function  IndexAt(AX, AY: Integer): Integer;

    // IAccessibleControl — UIA 리스트(Selection FragmentRoot + 항목 프래그먼트) 노출.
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
    /// <summary>지정 항목의 클라이언트 좌표 사각형(현재 ViewStyle 기준).</summary>
    function  ItemClientRect(AIndex: Integer): TRect;

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DblClick; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyPress(var AKey: Char); override;

    /// <summary>
    ///   행 번호 칸의 폭. <see cref="ShowRowNumbers"/> 가 꺼져 있으면 <c>0</c>.
    /// </summary>
    /// <remarks>
    ///   주의: <b>자릿수를 보고 넓힌다</b> — 천 줄짜리 목록에서 「1000」이 잘리면 번호를 켠
    ///   뜻이 없다. 최소 폭은 두 자리다.
    /// </remarks>
    function  RowNumberGutter: Integer;

    /// <summary>방향키는 <b>선택을 옮긴다</b> — 스크롤이 먹으면 안 된다.</summary>
    function  ArrowKeysMoveSelection: Boolean; override;

    /// <summary><c>suRow</c> 일 때 한 걸음 = 한 행.</summary>
    function  ScrollRowHeight: Integer; override;
    function  PaintsChosenColor: Boolean; override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Resize; override;
    procedure Scrolled; override;
    function  ScrollViewportRect: TRect; override;

    /// <summary>
    ///   아이템 아이콘 비트맵을 반환합니다. 기본 구현은 nil을 반환합니다.
    ///   서브클래스에서 오버라이드해 ImageIndex를 기반으로 시스템 아이콘 등을 제공합니다.
    /// </summary>
    /// <param name="AIndex">아이템 인덱스(0-based).</param>
    /// <returns>아이콘 비트맵. nil이면 아이콘을 표시하지 않습니다.</returns>
    function  ItemIconBitmap(AIndex: Integer): ID2D1Bitmap; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>항목 이름을 그 자리에서 고치기 시작한다(F2 와 같다). <see cref="AllowItemEdit"/> 가 꺼져 있으면 아무 일도 없다.</summary>
    /// <param name="AIndex">고칠 항목. 화면 밖이면 보이게 스크롤한다.</param>
    procedure BeginItemEdit(AIndex: Integer);
    /// <summary>이름 편집을 끝낸다.</summary>
    /// <param name="AAccept"><c>True</c> 면 고친 이름을 넣고, <c>False</c> 면 버린다.</param>
    procedure EndItemEdit(AAccept: Boolean);
    /// <summary>항목 이름을 고치는 중인가.</summary>
    function  IsEditing: Boolean;
    destructor Destroy; override;
    /// <summary>고치던 항목의 글을 확정한다(명령이 돌기 전). <see cref="Vcl.Base.Controls.TControl.FinishEdit"/> 참조.</summary>
    function  FinishEdit: Boolean; override;

    /// <summary>
    ///   <b>행 <paramref name="ARowCount"/> 개가 잘리지 않는</b> 컨트롤 높이를 돌려줍니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>높이를 눈으로 어림하지 말 것.</b> 머리글·행 높이는 글꼴과 DPI 를 따라가므로
    ///   96DPI 에서 맞춘 상수는 <b>150% 에서 마지막 줄을 자른다</b>. 이 함수는 지금
    ///   그리고 있는 값으로 계산한다.
    ///   주의: <c>lvsReport</c> 에서만 뜻이 있다 — 다른 모드는 행이라는 개념이 다르다.
    /// </remarks>
    function  PreferredHeightFor(ARowCount: Integer): Integer;

    /// <summary>아이템을 추가합니다.</summary>
    /// <param name="ACaption">첫 번째 컬럼에 표시할 캡션.</param>
    /// <returns>추가된 TListItem 인스턴스.</returns>
    function  AddItem(const ACaption: string): TListItem;

    /// <summary>대량 추가 시작 — EndUpdate 까지 레이아웃 재계산을 보류합니다(O(N²) 방지).</summary>
    procedure BeginUpdate;

    /// <summary>대량 추가 종료 — 보류한 레이아웃을 한 번만 재계산합니다.</summary>
    procedure EndUpdate;

    /// <summary>모든 아이템을 제거하고 선택 상태를 초기화합니다.</summary>
    procedure ClearItems;

    /// <summary>선택을 모두 해제합니다(포커스 항목은 그대로).</summary>
    procedure ClearSelection;
    /// <summary>선택된 아이템을 모두 지웁니다. 지운 개수를 돌려줍니다.</summary>
    /// <returns>지운 아이템 수.</returns>
    /// <remarks>
    ///   VCL <c>TListView.DeleteSelected</c> 대응입니다.
    ///   주의: 뒤에서부터 지웁니다 — 앞에서 지우면 남은 것의 인덱스가 밀려 어긋납니다.
    /// </remarks>
    function  DeleteSelected: Integer;
    /// <summary>
    ///   고른 아이템을 지우고 그 자리의 다음 아이템을 고릅니다. 다음 아이템이 없으면 앞 아이템입니다. 「삭제」 단추를 거듭
    ///   눌러 지워 나가는 목록에 씁니다.
    /// </summary>
    /// <returns>지운 아이템 수. 고른 것이 없으면 0 이고 아무것도 바뀌지 않습니다.</returns>
    /// <remarks>
    ///   여럿을 골랐으면 모두 지우고 첫 자리의 다음 아이템을 고릅니다.
    ///   <c>OnSelect</c> 는 새로 고른 아이템이 있을 때만 납니다 — 마지막 하나를 지운 것은 결과로 압니다.
    /// </remarks>
    function  DeleteAndSelectNext: Integer;

    /// <summary>
    ///   지정한 항목이 보이도록 세로 스크롤을 맞춥니다. 이미 보이면 아무 일도 하지 않습니다.
    /// </summary>
    /// <param name="AIndex">
    ///   보이게 할 항목의 인덱스. 범위를 벗어나면 아무 일도 하지 않습니다.
    /// </param>
    /// <remarks>
    ///   주의: <b>선택을 바꾸지 않는다</b> — 로그·수신함처럼 <b>새로 추가된 항목으로 따라 내려가야</b>
    ///   하지만 사용자가 고른 항목을 빼앗으면 안 되는 자리를 위한 것이다.
    ///   선택을 옮기면 <see cref="SelectedIndex"/> 가 알아서 이 일을 한다.
    /// </remarks>
    procedure EnsureVisible(AIndex: Integer);
    /// <summary>
    ///   항목을 캡션의 가나다(오름차순)로 한 번 정렬합니다. 델파이처럼 늘 True 입니다.
    /// </summary>
    /// <remarks>고른 항목은 항목을 따라간다. 머리글의 정렬 표시는 바꾸지 않는다.</remarks>
    function  AlphaSort: Boolean;
    /// <summary>툴바와 기본 메뉴에 내놓는 명령 목록을 채운다(<c>ICommandProvider</c>).</summary>
    procedure ListCommands(AList: TControlCommands);
    /// <summary><c>DefaultPopupMenu</c>.</summary>
    function  ShowsDefaultMenu: Boolean;

    { IPrintable — 보이는 컬럼을 표로 인쇄한다(머리글은 페이지마다 반복). }
    /// <summary>지면에 맞춰 배치를 계산하고 총 페이지 수를 돌려줍니다.</summary>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>한 페이지를 그립니다.</summary>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    /// <summary>표시 행 수 — 그룹을 켜면 머리글이 섞여 항목 수보다 많습니다.</summary>
    function  RowCount: Integer;
    /// <summary>표시 행에 대응하는 항목 인덱스. 그룹 머리글 행이면 <c>-1</c>.</summary>
    /// <param name="ARow">표시 행 인덱스.</param>
    function  RowItemIndex(ARow: Integer): Integer;
    /// <summary><c>AText</c> 로 시작하는 항목. 대소문자를 가리지 않고 <c>AStart</c> 다음부터 한 바퀴 돈다. 없으면 -1(LVM_FINDITEM).</summary>
    function  FindItem(const AText: string; AStart: Integer = -1): Integer;
    /// <summary>글자가 <c>AText</c> 와 같은 항목. 대소문자를 가리지 않고 <c>AStart</c> 다음부터 한 바퀴 돈다. 없으면 -1(LVM_FINDITEM).</summary>
    function  FindExact(const AText: string; AStart: Integer = -1): Integer;
    /// <summary><c>AText</c> 로 시작하는 항목을 찾아 고른다. 없으면 고른 것을 그대로 두고 False(LVM_FINDITEM).</summary>
    function  SelectString(const AText: string): Boolean;
    /// <summary>그 점의 항목. 없으면 -1(LVM_HITTEST).</summary>
    function  ItemAtPos(AX, AY: Integer): Integer;
    /// <summary>항목이 놓인 자리, 컨트롤 기준(LVM_GETITEMRECT).</summary>
    function  ItemRect(AIndex: Integer): TRect;
    /// <summary>한 화면에 온전히 드는 줄 수. 아이콘·목록 보기에서는 지금 보이는 항목 수(LVM_GETCOUNTPERPAGE).</summary>
    function  VisibleRowCount: Integer;
    /// <summary>맨 위에 보이는 항목. 넣으면 그 항목이 맨 위(목록 보기는 맨 왼쪽)로 오게 굴린다(LVM_GETTOPINDEX).</summary>
    property TopIndex: Integer read GetTopIndex write SetTopIndex;
    /// <summary>항목이 놓인 표시 행. 없으면 <c>-1</c>.</summary>
    /// <param name="AItemIndex">항목 인덱스.</param>
    function  ItemRow(AItemIndex: Integer): Integer;
    /// <summary>
    ///   컬럼 배치(캡션·너비)를 JSON 문자열로 뽑습니다. 앱이 설정 파일에 담아 두었다가
    ///   <see cref="LoadLayout"/> 로 되돌립니다.
    /// </summary>
    /// <returns>배치를 담은 JSON.</returns>
    /// <remarks>
    ///   주의: 컬럼은 <b>캡션</b>으로 짝을 맞춥니다 — 인덱스로 맞추면 컬럼을 하나 끼워 넣은 순간
    ///   저장해 둔 너비가 전부 옆 컬럼으로 밀립니다. 캡션이 바뀌면 그 컬럼만 기본값으로 남습니다.
    /// </remarks>
    function  SaveLayout: string;
    /// <summary>
    ///   <see cref="SaveLayout"/> 이 만든 JSON 으로 컬럼 배치를 되돌립니다.
    /// </summary>
    /// <param name="AJson">저장해 둔 JSON. 빈 문자열이면 아무 일도 하지 않습니다.</param>
    /// <remarks>
    ///   JSON 에 없는 컬럼은 <b>건드리지 않습니다</b> — 저장 이후 새로 생긴 컬럼이 0 폭으로
    ///   사라지지 않게 하기 위함입니다. 반대로 JSON 에만 있고 지금은 없는 컬럼은 조용히 무시합니다.
    /// </remarks>
    procedure LoadLayout(const AJson: string);
    /// <summary>
    ///   보이는 컬럼과 <b>현재 정렬 순서 그대로</b> CSV 파일로 내보냅니다(UTF-8 BOM).
    /// </summary>
    /// <param name="AFileName">저장할 파일 경로.</param>
    /// <param name="ADelimiter">구분자. 기본 쉼표.</param>
    /// <remarks>
    ///   주의: 엑셀이 UTF-8 을 알아보도록 <b>BOM 을 붙입니다</b> — 없으면 한글이 깨져 열립니다.
    ///   <para>값 안의 구분자·따옴표·줄바꿈은 큰따옴표로 감싸고 따옴표는 두 번 적어 피합니다(RFC 4180).</para>
    /// </remarks>
    procedure ExportToCSV(const AFileName: string; ADelimiter: Char = ',');
    /// <summary>이 형식으로 내보낼 수 있는가(IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>파일로 내보낸다(IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    /// <summary>고른 항목을 탭으로 구분해 클립보드에 넣습니다.</summary>
    /// <remarks>
    ///   주의: 탭 구분이라 스프레드시트에 그대로 붙는다. 고른 것이 없으면 아무 일도 하지 않는다
    ///   (전체를 복사하지 않는다 — 실수로 큰 것을 붙여 넣게 된다).
    /// </remarks>
    procedure CopyToClipboard;

    // IEditTarget — 목록은 읽기 전용이라 복사·전체 선택만 참을 돌려준다.
    /// <summary>항상 False — 읽기 전용 목록이다.</summary>
    function  CanCut: Boolean;
    /// <summary>고른 항목이 하나 이상이면 True.</summary>
    function  CanCopy: Boolean;
    /// <summary>항상 False — 읽기 전용 목록이다.</summary>
    function  CanPaste: Boolean;
    /// <summary>항상 False — 읽기 전용 목록이다.</summary>
    function  CanDelete: Boolean;
    /// <summary>항목이 하나 이상이면 True.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>아무 일도 하지 않는다(읽기 전용).</summary>
    procedure EditCut;
    /// <summary><see cref="CopyToClipboard"/> 를 부른다 — 고른 항목을 탭 구분 글로 복사.</summary>
    procedure EditCopy;
    /// <summary>아무 일도 하지 않는다(읽기 전용).</summary>
    procedure EditPaste;
    /// <summary>아무 일도 하지 않는다(읽기 전용).</summary>
    procedure EditDelete;
    /// <summary><see cref="SelectAll"/> 을 부른다.</summary>
    procedure EditSelectAll;

    /// <summary>보이는 컬럼을 표(&lt;table&gt;)로 HTML 파일에 내보냅니다(UTF-8).</summary>
    /// <param name="AFileName">저장할 파일 경로.</param>
    procedure ExportToHtml(const AFileName: string);
    /// <summary>모두 선택합니다. <see cref="MultiSelect"/> 가 꺼져 있으면 아무 일도 하지 않습니다.</summary>
    procedure SelectAll;
    /// <summary>선택된 항목 수.</summary>
    /// <returns>선택 개수. 단일 선택이면 0 또는 1.</returns>
    function  SelectedCount: Integer;
    /// <summary>선택된 항목의 인덱스를 오름차순으로 돌려줍니다.</summary>
    /// <returns>인덱스 배열. 없으면 빈 배열.</returns>
    function  SelectedIndices: TArray<Integer>;
    /// <summary>선택된 첫 항목의 번호. 없으면 -1. 넣으면 그 항목 하나만 선택한다.</summary>
    /// <remarks>
    ///   여럿 고르기에서도 <b>늘 선택된 항목</b>이다(LVM_GETNEXTITEM 의 LVNI_SELECTED). 글쇠가 놓인 항목은
    ///   <see cref="SelectedIndex"/> 다. 폼에는 <c>SelectedIndex</c> 하나만 저장한다.
    /// </remarks>
    property ItemIndex: Integer read GetItemIndex write SetSelectedIndex;

    /// <summary>현재 아이템 수.</summary>
    property Count: Integer read GetCount;


    /// <summary>
    ///   컬럼 하나의 너비를 <b>내용에 맞춰</b> 조정합니다(헤더 캡션과 모든 셀 중 가장 긴 것 기준).
    /// </summary>
    /// <param name="AIndex">컬럼 인덱스.</param>
    /// <remarks>
    ///   주의: 측정은 렌더와 같은 폰트로 한다 — 다른 폰트로 재면 글자가 잘리거나 여백이 남는다.
    ///   체크박스 칸과 좌우 여백도 포함해, 맞춘 뒤 말줄임이 생기지 않게 한다.
    /// </remarks>
    procedure AutoFitColumn(AIndex: Integer);

    /// <summary>모든 컬럼을 내용에 맞춰 조정합니다.</summary>
    procedure AutoFitColumns;

    /// <summary>모든 아이템의 체크 상태를 한 번에 설정합니다.</summary>
    /// <param name="AChecked">설정할 상태.</param>
    procedure CheckAll(AChecked: Boolean);

    /// <summary>체크된 아이템 수.</summary>
    function  CheckedCount: Integer;

    /// <summary>현재 1순위 정렬 컬럼(-1이면 정렬 없음).</summary>
    property SortColumn: Integer read GetSortColumn;

    /// <summary>현재 1순위 정렬 방향.</summary>
    property SortDirection: TListSortDirection read GetSortDirection;

    /// <summary>
    ///   현재 정렬 단계 목록(1순위부터). 비어 있으면 정렬이 없습니다.
    /// </summary>
    function  SortLevels: TArray<TListSortLevel>;

    /// <summary>
    ///   정렬 단계를 직접 지정하고 다시 정렬합니다. 빈 배열을 주면 정렬을 해제해
    ///   추가된 순서로 되돌립니다.
    /// </summary>
    procedure SetSortLevels(const ALevels: TArray<TListSortLevel>);
  published
    /// <summary>바탕색. 정하지 않으면 테마의 것이고 폼 파일에 적히지 않는다. <c>clDefault</c> 는 되돌린다.</summary>
    /// <remarks><c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다.</remarks>
    property Color;
    /// <summary>
    ///   헤더를 눌러 <b>정렬</b>할 수 있는지(기본 True). 끄면 헤더 클릭이 아무 일도
    ///   하지 않고 방향 화살표도 붙지 않습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>순서 자체가 뜻인 목록이 있다</b> — 우선순위, 읽힌 차례, 파일에 적힌 그대로.
    ///   거기서 헤더를 누르면 사용자가 <b>되돌릴 수 없는</b> 모양으로 줄이 섞인다
    ///   (원래 순서로 돌아가는 것은 세 번째 클릭이다).
    ///   주의: <b>클릭 자체는 여전히 헤더가 먹는다</b> — 그것까지 흘려보내면 헤더를 눌렀는데
    ///     <b>그 아래 행이 골라져</b> 더 놀랍다.
    /// </remarks>
    property HeaderSort: Boolean read FHeaderSort write FHeaderSort default True;

    /// <summary>
    ///   <b>다단계 정렬</b> 허용 여부(기본 False). 켜면 헤더를 <c>Ctrl</c> 과 함께 누를 때
    ///   기존 정렬을 유지한 채 순위가 <b>추가</b>되고, 그냥 누르면 그 컬럼 하나로 초기화됩니다.
    ///   헤더에는 순위 번호가 함께 표시됩니다.
    /// </summary>
    property MultiSort: Boolean read FMultiSort write FMultiSort default False;

    /// <summary>컬럼 컬렉션. 상세(Report) 모드에서 사용됩니다.</summary>
    property Columns: TListColumns read FColumns write SetColumns stored IsColumnsStored;

    /// <summary>항목 컬렉션. 폼 디자이너에서 항목을 만들고 편집할 수 있습니다.</summary>
    property Items: TListItems read FItems write SetItems stored IsItemsStored;

    /// <summary>
    ///   항목 아이콘을 <c>ImageIndex</c> 로 가져올 SVG 이미지 리스트.
    /// </summary>
    /// <remarks>
    ///   이 프로퍼티를 지정하면 <c>TListItem.ImageIndex</c> 의 아이콘이 상속 없이 나온다
    ///   (<c>ItemIconBitmap</c> 을 오버라이드할 필요가 없다).
    /// </remarks>
    property Images: TImageList read GetImages write SetImages;

    /// <summary>
    ///   상세(Report) 모드에서 셀 격자선을 그립니다(기본 False). <c>TListView.GridLines</c> 대응.
    /// </summary>
    property GridLines: Boolean read FGridLines write SetGridLines default False;

    /// <summary>
    ///   이 컬럼의 값이 같은 항목끼리 묶고 그 위에 <b>그룹 머리글</b>을 놓습니다.
    ///   <c>-1</c>(기본)이면 묶지 않습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 값이 <b>연달아 같은 것</b>만 한 묶음이 됩니다 — 흩어져 있으면 같은 이름의 머리글이
    ///   여러 번 나옵니다. 먼저 그 컬럼으로 정렬하십시오(탐색기와 같은 동작).
    ///   <para>주의: <c>lvsReport</c>(기본 뷰)에서만 묶습니다. 아이콘 뷰는 행 개념이 없습니다.</para>
    ///   <para>그룹을 켜면 화면의 <b>행</b> 수가 항목 수보다 많아집니다 —
    ///   <see cref="RowItemIndex"/>·<see cref="ItemRow"/> 로 변환하십시오.</para>
    /// </remarks>
    property GroupColumn: Integer read FGroupColumn write SetGroupColumn default -1;
    /// <summary>왼쪽에 <b>행 번호</b>를 매깁니다(1부터). <c>lvsReport</c> 에서만.</summary>
    /// <remarks>
    ///   주의: <b>번호가 없으면 서로 가리킬 말이 없다.</b> 줄이 열을 넘으면 「위에서
    ///   셋째」로는 통하지 않는다 — 전화로 알려 주거나 기록에 적을 때 번호가 필요하다.
    ///   주의: <b>칸을 따로 둔다</b> — 첫 컬럼에 섞으면 그 컬럼의 <b>데이터가 아닌 것</b>이
    ///   들어가 정렬·복사에 딸려 간다.
    ///   주의: 기본은 꺼짐이다 — 이미 쓰는 화면들의 폭이 말없이 달라지면 안 된다.
    /// </remarks>
    property ShowRowNumbers: Boolean read FShowRowNumbers write SetShowRowNumbers default False;

    /// <summary>표시 스타일. 기본값 lvsReport.</summary>
    property ViewStyle: TListViewStyle read FViewStyle write SetViewStyle default lvsReport;

    /// <summary>오른쪽 클릭에 기본 메뉴(복사·모두 선택·내보내기·인쇄)를 띄운다. <c>PopupMenu</c> 를 걸면 그 메뉴가 뜨고, 그 메뉴의 <c>DefaultItems</c> 를
    ///   바꾸면 기본 항목도 함께 뜬다. (기본: True)</summary>
    property DefaultPopupMenu: Boolean read FDefaultPopupMenu write FDefaultPopupMenu default True;

    /// <summary>
    ///   True(기본)면 가리키거나 포커스가 있을 때만 스크롤바를 그리고, False 면 내용이 넘치는
    ///   동안 늘 그립니다. 바는 어느 쪽이든 항목 위에 겹쳐 그려집니다.
    /// </summary>
    property ScrollBarAutoHide default True;

    /// <summary>선택된 아이템 인덱스. -1이면 선택 없음. 기본값 -1.</summary>
    /// <remarks>
    ///   주의: <see cref="MultiSelect"/> 이면 <b>글쇠가 놓인 항목</b>이다 — Ctrl 로 선택을 푼 항목이면 선택되지 않은
    ///   것이다. 지우거나 고칠 항목은 <see cref="ItemIndex"/>·<see cref="Selected"/>·<see cref="SelectedIndices"/> 로 고른다.
    /// </remarks>
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex default -1;

    /// <summary>
    ///   선택된 아이템 <b>객체</b>. 없으면 <c>nil</c>. <c>nil</c> 을 넣으면 선택이 풀립니다.
    /// </summary>
    /// <remarks>
    ///   VCL <c>TListView.Selected</c> 대응입니다 — 인덱스가 아니라 항목을 손에 쥐고
    ///   다루던 코드를 그대로 옮길 수 있게 둡니다(<see cref="ItemIndex"/> 의 항목).
    ///   주의: 여러 개가 선택된 상태에서는 <b>첫 번째 항목</b>만 돌려줍니다 —
    ///   전부 알아야 하면 <see cref="SelectedIndices"/> 를 쓰십시오.
    /// </remarks>
    property Selected: TListItem read GetSelected write SetSelected;

    /// <summary>
    ///   글쇠가 놓인 항목(점선으로 두른 것). 없으면 <c>nil</c>. 화살표와 Shift+클릭이 여기서 시작한다.
    /// </summary>
    /// <remarks>
    ///   <see cref="MultiSelect"/> 이면 델파이처럼 고른 것은 그대로 두고 글쇠만 옮긴다. 하나만 고르는 목록에서는 글쇠가 놓인
    ///   항목이 곧 고른 항목이라 <see cref="Selected"/> 도 함께 바뀐다(델파이는 여기서도 따로다).
    /// </remarks>
    property ItemFocused: TListItem read GetItemFocused write SetItemFocused;

    /// <summary>
    ///   Ctrl·Shift 로 여러 항목을 고를 수 있는지(기본 False).
    /// </summary>
    /// <remarks>
    ///   켜면 Ctrl+클릭 토글, Shift+클릭·Shift+화살표 범위, Ctrl+A 전체 선택이 동작한다.
    ///   꺼져 있으면 한 항목만 선택된다.
    /// </remarks>
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;

    /// <summary>
    ///   첫 컬럼에 체크박스를 표시합니다(기본 False). 헤더의 체크박스는 <b>전체 선택/해제</b>이며,
    ///   일부만 체크된 상태는 중간(indeterminate)으로 그려집니다.
    /// </summary>
    /// <remarks>
    ///   주의: 체크박스가 켜지면 첫 컬럼의 텍스트가 그만큼 오른쪽으로 밀린다. 히트 판정과 렌더가
    ///   같은 <c>CheckBoxWidth</c> 를 쓰므로 어긋나지 않는다.
    /// </remarks>
    property ShowCheckBoxes: Boolean read FShowCheckBoxes write SetShowCheckBoxes default False;

    property Align;
    property Anchors;

    /// <summary>
    ///   상세(Report) 모드에서 셀 글자를 직접 그리고 싶을 때 지정합니다(owner draw).
    /// </summary>
    /// <remarks>
    ///   검색어 강조처럼 셀 안에서 글자를 나눠 칠해야 할 때 씁니다 —
    ///   <see cref="TD2DCanvas.DrawHighlightedText"/> 와 짝입니다.
    ///   자세한 계약은 <see cref="TListViewDrawCellEvent"/>.
    /// </remarks>
    property OnDrawCell: TListViewDrawCellEvent read FOnDrawCell write FOnDrawCell;
    /// <summary>아이템 선택 시 발생합니다.</summary>
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;

    { 베이스(TScrollControl)가 들고 있는 빈 목록 안내를 디자이너에 노출한다. }
    property EmptyText;
    /// <summary>
    ///   끌어서 항목 순서를 바꿀 수 있게 합니다. 옮겨진 뒤 <see cref="OnItemMoved"/> 가
    ///   발생합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>보고서 보기(lvsReport)에서만</b> 동작하고, <b>그룹으로 묶인 상태에서는
    ///   동작하지 않습니다</b> — 그룹 사이로 끌면 어느 그룹에 넣으라는 것인지 정할 수
    ///   없기 때문입니다(형제 <c>TListBox</c> 와 같은 규칙).
    ///   <para>주의: <b>정렬이 걸려 있으면 끌기를 받지 않습니다</b> — 옮겨도 다시 정렬하는
    ///   순간 되돌아가므로, 옮긴 것이 제자리로 튀는 것처럼 보입니다. 사용자가 순서를
    ///   정하게 하려면 정렬을 해제하십시오(머리글을 한 번 더 눌러 <c>lsdNone</c> 으로).</para>
    /// </remarks>
    property AllowDragReorder: Boolean read FAllowDragReorder write FAllowDragReorder default False;
    /// <summary>아이템 더블클릭 시 발생합니다.</summary>
    property OnItemDblClick: TListItemEvent read FOnItemDblClick write FOnItemDblClick;
    /// <summary>
    ///   사용자가 끌어서 항목을 옮긴 <b>뒤</b> 발생합니다. 인자는 <b>놓인 자리</b>입니다.
    /// </summary>
    property OnItemMoved: TListItemEvent read FOnItemMoved write FOnItemMoved;
    /// <summary>사용자가 항목의 체크 상자를 누르거나 Space 로 상태를 바꾸었을 때(코드로 바꾼 것은 알리지 않는다).</summary>
    property OnItemChecked: TListItemEvent read FOnItemChecked write FOnItemChecked;
    /// <summary>F2 로 항목 이름(첫 칸)을 그 자리에서 고칠 수 있는지(기본 <c>False</c>).</summary>
    /// <remarks>Enter 나 다른 곳을 누르면 넣고 Esc 면 버린다. 코드에서는 <see cref="BeginItemEdit"/>.</remarks>
    property AllowItemEdit: Boolean read FAllowItemEdit write FAllowItemEdit default False;
    /// <summary>이름을 고치기 직전. 막을 수 있다.</summary>
    property OnEditing: TListViewEditingEvent read FOnEditing write FOnEditing;
    /// <summary>이름을 고친 뒤, 넣기 전. 글자를 바꿀 수 있다.</summary>
    property OnEdited: TListViewEditedEvent read FOnEdited write FOnEdited;
  end;

  [ComponentPlatforms(pfidWindows)]
  TListView = class(TCustomListView)
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.StdActns,
  System.Json,
  System.JsonHelpers,
  Vcl.Style;
{$ENDREGION}

{$REGION 'TListColumn'}

constructor TListColumn.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FAlignment := taLeftJustify;
  FWidth := 80;
end;

procedure TListColumn.SetAlignment(AValue: TAlignment);
begin
  if FAlignment = AValue then
  begin
    Exit;
  end;

  FAlignment := AValue;
  Changed(False);
end;

procedure TListColumn.SetCaption(const AValue: string);
begin
  if FCaption = AValue then
  begin
    Exit;
  end;

  FCaption := AValue;
  Changed(False);
end;

procedure TListColumn.SetWidth(AValue: Integer);
begin
  if FWidth = AValue then
  begin
    Exit;
  end;

  FWidth := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TListColumns'}

constructor TListColumns.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TListColumn);
end;

function TListColumns.Add: TListColumn;
begin
  Result := TListColumn(inherited Add);
end;

function TListColumns.Add(const ACaption: string; AWidth: Integer;
  AAlignment: TAlignment): TListColumn;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.Width := AWidth;
  Result.Alignment := AAlignment;
end;

function TListColumns.GetColumn(AIndex: Integer): TListColumn;
begin
  Result := TListColumn(Items[AIndex]);
end;

procedure TListColumns.Update(AItem: TCollectionItem);
begin
  inherited;

  { 같은 유닛 내이므로 private 멤버 UpdateLayout 에 직접 접근 가능 }
  if GetOwner is TCustomListView then
  begin
    TCustomListView(GetOwner).UpdateLayout;
  end;
end;

{$ENDREGION}

{$REGION 'TListItem'}

constructor TListItem.Create(ACollection: TCollection);
begin
  inherited;

  FImageIndex := -1;
  FSubItems := TStringList.Create;
  { 추가 순서를 기록한다 — 정렬을 해제(lsdNone)하면 이 순서로 되돌린다. }
  FSeq := Index;
end;

destructor TListItem.Destroy;
begin
  if FOwnsData then
  begin
    FreeAndNil(FData);
  end;

  FreeAndNil(FSubItems);
  inherited;
end;

function TListItem.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TListItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TListItem.SetChecked(AValue: Boolean);
begin
  if FChecked <> AValue then
  begin
    FChecked := AValue;

    if Collection is TListItems then
    begin
      if AValue then
      begin
        Inc(TListItems(Collection).FCheckedCount);
      end
      else
      begin
        Dec(TListItems(Collection).FCheckedCount);
      end;
    end;

    Changed(False);
  end;
end;

procedure TListItem.SetCollection(AValue: TCollection);
begin
  // 주의: TCollectionItem 은 생성·해제·Clear 모두 이 자리를 지난다 — 여기서 빼고 더하면
  //   체크 수가 항목 집합과 어긋날 경로가 없다.
  if FChecked and (Collection is TListItems) then
  begin
    Dec(TListItems(Collection).FCheckedCount);
  end;

  inherited;

  if FChecked and (Collection is TListItems) then
  begin
    Inc(TListItems(Collection).FCheckedCount);
  end;
end;

procedure TListItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TListItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TListItem.SetSubItems(AValue: TStrings);
begin
  FSubItems.Assign(AValue);
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TListItems'}

function TListItems.TEnumerator.GetCurrent: TListItem;
begin
  Result := FCollection[FIndex];
end;

function TListItems.TEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FCollection.Count;
end;

function TListItems.GetEnumerator: TEnumerator;
begin
  Result.FCollection := Self;
  Result.FIndex := -1;
end;

procedure TListItems.Update(AItem: TCollectionItem);
begin
  inherited;

  { 주의: 항목을 지우는 컨트롤 API 가 따로 없어 Items.Delete·Item.Free·Items.Clear 가 유일한 길이다. 그 변경을
    리스트뷰가 모르면 표시 행 목록이 옛 항목 번호를 든 채 남아, 그룹 표시 중에는 그릴 때마다 범위를 벗어난다.
    AItem 이 nil 이면 개수·순서가 바뀐 것이고, 아니면 그 항목의 속성만 바뀐 것이다. }
  if Owner is TCustomListView then
  begin
    TCustomListView(Owner).ItemsChanged(AItem = nil);
  end;
end;

constructor TListItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TListItem);
end;

function TListItems.Add: TListItem;
begin
  Result := TListItem(inherited Add);
end;

function TListItems.Add(const ACaption: string): TListItem;
begin
  Result := Add;
  Result.Caption := ACaption;
end;

function TListItems.GetItem(AIndex: Integer): TListItem;
begin
  Result := TListItem(inherited Items[AIndex]);
end;

procedure TListItems.SetItem(AIndex: Integer; AValue: TListItem);
begin
  inherited SetItem(AIndex, AValue);
end;

procedure TListItems.Sort(const AComparer: IComparer<TListItem>);
begin
  if Count <= 1 then
  begin
    Exit;
  end;

  { 주의: 항목의 Index 를 하나씩 대입해 순서를 맞추지 않는다 — 대입마다 목록에서 제 자리를 찾고 한 칸씩 밀어,
    정렬이 항목 수의 제곱이 된다(2만 항목 148ms 대 제자리 정렬 수 ms). 컬렉션이 든 목록을 제자리에서 정렬한다. }
  var LComparer := AComparer;
  inherited Sort(TComparer<TCollectionItem>.Construct(
    function(const ALeft, ARight: TCollectionItem): Integer
    begin
      Result := LComparer.Compare(TListItem(ALeft), TListItem(ARight));
    end));
end;

{$ENDREGION}

{$REGION 'TListView'}

function TCustomListView.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

function TCustomListView.IsColumnsStored: Boolean;
begin
  Result := Columns.Count > 0;
end;

procedure TIconOptions.Assign(ASource: TPersistent);
begin
  if ASource is TIconOptions then
  begin
    FArrangement := TIconOptions(ASource).FArrangement;
    FAutoArrange := TIconOptions(ASource).FAutoArrange;
    FWrapText := TIconOptions(ASource).FWrapText;
  end
  else
  begin
    inherited;
  end;
end;

constructor TIconOptions.Create;
begin
  inherited Create;

  FWrapText := True;
end;

procedure TCustomListView.SetIconOptions(AValue: TIconOptions);
begin
  FIconOptions.Assign(AValue);
end;

function TCustomListView.StandsFor: TCommonControlKind;
begin
  Result := cckListView;
end;

constructor TCustomListView.Create(AOwner: TComponent);
begin
  inherited;
  FDefaultPopupMenu := True;

  FItems := TListItems.Create(Self);
  FColumns := TListColumns.Create(Self);
  FImagesLink := TImageListLink.Create(Self);
  FIconOptions := TIconOptions.Create;
  FHideSelection := True;
  FHoverTime := -1;
  FGridLines := False;
  FViewStyle := lvsReport;
  FAllowDragReorder := False;
  FDragIndex := -1;
  FDropIndex := -1;
  FIsDragging := False;
  FGroupColumn := -1;   { 묶지 않음 — 행 = 항목 인덱스 }
  FSelectedIndex := -1;
  FHoverIndex := -1;
  FHeaderSort := True;
  FSortLevels := nil;
  FShowCheckBoxes := False;
  FResizingCol := -1;
  ScrollBarVisible := sbvBoth;
  TabStop := True;
  Width := 300;
  Height := 200;
end;

destructor TCustomListView.Destroy;
begin
  FEditItem := nil;
  FreeAndNil(FIconOptions);
  FreeAndNil(FImagesLink);
  FreeAndNil(FItems);
  FreeAndNil(FColumns);
  inherited;
end;

procedure TCustomListView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 이미지 리스트가 먼저 파괴되면 링크가 참조를 끊어 준다(dangling 방지). }
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

function TCustomListView.AddItem(const ACaption: string): TListItem;
begin
  Result := nil;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  Result := FItems.Add(ACaption);

  { 대량 추가(BeginUpdate~EndUpdate) 중에는 레이아웃 재계산을 보류한다. }
  if FUpdateCount = 0 then
  begin
    UpdateLayout;
  end;
end;

procedure TCustomListView.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TCustomListView.EndUpdate;
begin
  if FUpdateCount > 0 then
  begin
    Dec(FUpdateCount);
  end;

  if FUpdateCount = 0 then
  begin
    if FItemsStale then
    begin
      FItemsStale := False;
      ItemsChanged(True);
    end
    else
    begin
      UpdateLayout;
    end;
  end;
end;

procedure TCustomListView.ClearItems;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  FItems.Clear;
  FSelectedIndex := -1;
  FHoverIndex := -1;
  ScrollTop := 0;
  ScrollLeft := 0;
  UpdateLayout;
end;

procedure TCustomListView.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  UpdateLayout;
end;

procedure TCustomListView.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

function TCustomListView.ColAtX(AX: Integer): Integer;
begin
  Result := -1;
  { 주의: 행 번호 칸은 컬럼이 아니다 — 그 폭을 빼야 컬럼 좌표와 맞는다. }
  var LContentX := AX + ScrollLeft - RowNumberGutter;
  var LX := 0;

  for var I := 0 to FColumns.Count - 1 do
  begin
    var LColW := MulDiv(FColumns[I].Width, CurrentPPI, 96);

    if LContentX < LX + LColW then
    begin
      Result := I;
      Exit;
    end;

    LX := LX + LColW;
  end;
end;

// 헤더에서 AX(클라이언트 좌표) 근처에 '오른쪽 경계'가 있는 컬럼 인덱스를 반환(없으면 -1).
// 컬럼 너비 드래그 리사이즈의 히트테스트에 사용한다.
function TCustomListView.HeaderDividerAtX(AX: Integer): Integer;
begin
  Result := -1;
  var LGrip := MulDiv(RESIZE_GRIP_LOGICAL, CurrentPPI, 96);
  var LEdge := RowNumberGutter - ScrollLeft;

  for var I := 0 to FColumns.Count - 1 do
  begin
    LEdge := LEdge + MulDiv(FColumns[I].Width, CurrentPPI, 96);

    if Abs(AX - LEdge) <= LGrip then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

procedure TCustomListView.DblClick;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if (FSelectedIndex >= 0) and Assigned(FOnItemDblClick) then
  begin
    FOnItemDblClick(Self, FSelectedIndex);
  end;
end;

procedure TCustomListView.EnsureVisible(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  case FViewStyle of
    lvsReport:
    begin
      var LRowH := GetRowHeight;

      if LRowH <= 0 then
      begin
        Exit;
      end;

      { 그룹 머리글이 섞이면 항목 인덱스 ≠ 행이다 — 변환해서 잰다. }
      var LTop := ItemRow(AIndex) * LRowH;
      var LBottom := LTop + LRowH;
      var LViewH := ClientHeight - GetHeaderHeight;

      { 주의: <b>아직 자리를 못 잡았으면(높이가 머리글보다 작다) 건드리지 않는다.</b> 만들고 바로 고른 첫 항목이
        음수 보기 높이로 재어져 「아래에 있다」가 되고, 그만큼 내려 둔 채로 대화상자가 떴다 — 첫 줄이 머리글 밑에
        반쯤 가려졌다(컴포넌트 가져오기 목록). }
      if LViewH <= 0 then
      begin
        Exit;
      end;

      if LTop < ScrollTop then
      begin
        ScrollTop := LTop;
      end
      else
      if LBottom > ScrollTop + LViewH then
      begin
        ScrollTop := LBottom - LViewH;
      end;
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LColCount := GetCellColCount;
      var LCellH := GetCellHeight;

      if (LColCount <= 0) or (LCellH <= 0) or (ClientHeight <= 0) then
      begin
        Exit;
      end;

      var LRow := AIndex div LColCount;
      var LTop := LRow * LCellH;
      var LBottom := LTop + LCellH;

      if LTop < ScrollTop then
      begin
        ScrollTop := LTop;
      end
      else
      if LBottom > ScrollTop + ClientHeight then
      begin
        ScrollTop := LBottom - ClientHeight;
      end;
    end;
    lvsList:
    begin
      var LRowsPerCol := GetCellRowsPerCol;
      var LCellW := GetCellWidth;

      if (LRowsPerCol <= 0) or (LCellW <= 0) then
      begin
        Exit;
      end;

      var LCol := AIndex div LRowsPerCol;
      var LLeft := LCol * LCellW;
      var LRight := LLeft + LCellW;

      if LLeft < ScrollLeft then
      begin
        ScrollLeft := LLeft;
      end
      else
      if LRight > ScrollLeft + ClientWidth then
      begin
        ScrollLeft := LRight - ClientWidth;
      end;
    end;
  end;
end;

function TCustomListView.GetCellColCount: Integer;
begin
  Result := 1;

  if not HandleAllocated then
  begin
    Exit;
  end;

  case FViewStyle of
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LCellW := GetCellWidth;

      if LCellW > 0 then
      begin
        Result := Max(1, ClientWidth div LCellW);
      end;
    end;
    lvsList:
    begin
      var LRowsPerCol := GetCellRowsPerCol;

      if LRowsPerCol > 0 then
      begin
        Result := Max(1, (FItems.Count + LRowsPerCol - 1) div LRowsPerCol);
      end;
    end;
  end;
end;

function TCustomListView.GetCellHeight: Integer;
begin
  case FViewStyle of
    lvsLargeIcon:
    begin
      Result := MulDiv(LARGE_CELL_HEIGHT_LOGICAL, CurrentPPI, 96);
    end;
  else
    begin
      Result := GetRowHeight;
    end;
  end;
end;

function TCustomListView.GetCellRowsPerCol: Integer;
begin
  Result := 1;

  if not HandleAllocated then
  begin
    Exit;
  end;

  if FViewStyle = lvsList then
  begin
    var LCellH := GetCellHeight;

    if LCellH > 0 then
    begin
      Result := Max(1, ClientHeight div LCellH);
    end;
  end;
end;

function TCustomListView.GetCellWidth: Integer;
begin
  case FViewStyle of
    lvsLargeIcon:
    begin
      Result := MulDiv(LARGE_CELL_WIDTH_LOGICAL, CurrentPPI, 96);
    end;
    lvsSmallIcon, lvsList:
    begin
      Result := MulDiv(SMALL_CELL_WIDTH_LOGICAL, CurrentPPI, 96);
    end;
  else
    begin
      // lvsReport 는 셀 폭 개념 없음(컬럼 기반) — 호출되지 않음
      Result := 0;
    end;
  end;
end;

function TCustomListView.GetCount: Integer;
begin
  Result := FItems.Count;
end;

{ 체크박스 칸 폭(체크박스 + 오른쪽 여백). ShowCheckBoxes 가 꺼져 있으면 0. }
function TCustomListView.CheckBoxWidth: Integer;
begin
  if not FShowCheckBoxes then
  begin
    Exit(0);
  end;

  Result := MulDiv(ICON_SIZE_LOGICAL + ICON_GAP_LOGICAL, CurrentPPI, 96);
end;

{ 지정 행의 체크박스 사각(클라이언트 좌표). ShowCheckBoxes 가 꺼져 있으면 빈 사각. }
function TCustomListView.CheckBoxRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  if not FShowCheckBoxes or (FViewStyle <> lvsReport) then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  var LRowH := GetRowHeight;
  var LTop := GetHeaderHeight + ItemRow(AIndex) * LRowH - ScrollTop;
  var LSize := MulDiv(ICON_SIZE_LOGICAL, CurrentPPI, 96);
  var LPad := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);
  var LX := LPad - ScrollLeft;

  Result := Rect(LX, LTop + (LRowH - LSize) div 2, LX + LSize, LTop + (LRowH + LSize) div 2);
end;

{ 헤더의 전체선택 체크박스 사각. }
function TCustomListView.HeaderCheckRect: TRect;
begin
  Result := TRect.Empty;

  if not FShowCheckBoxes or (FViewStyle <> lvsReport) then
  begin
    Exit;
  end;

  var LHeaderH := GetHeaderHeight;
  var LSize := MulDiv(ICON_SIZE_LOGICAL, CurrentPPI, 96);
  var LPad := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);
  var LX := LPad - ScrollLeft;

  Result := Rect(LX, (LHeaderH - LSize) div 2, LX + LSize, (LHeaderH + LSize) div 2);
end;

function TCustomListView.AllChecked: Boolean;
begin
  Result := (FItems.Count > 0) and (FItems.FCheckedCount = FItems.Count);
end;

function TCustomListView.AnyChecked: Boolean;
begin
  Result := FItems.FCheckedCount > 0;
end;

function TCustomListView.CheckedCount: Integer;
begin
  Result := FItems.FCheckedCount;
end;

procedure TCustomListView.CheckAll(AChecked: Boolean);
begin
  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].Checked := AChecked;
  end;

  Invalidate;
end;

procedure TCustomListView.SetMultiSelect(AValue: Boolean);
begin
  if FMultiSelect = AValue then
  begin
    Exit;
  end;

  FMultiSelect := AValue;

  { 주의: 끄는 순간 여러 개가 선택된 채로 남지 않게 한다 — 값만 바꾸고 두면 화면에는
    여러 줄이 선택돼 있는데 컨트롤은 단일선택이라고 믿는 어긋난 상태가 된다
    (형제 TListBox·TThumbView 와 같은 규칙). }
  if not FMultiSelect then
  begin
    for var I := 0 to FItems.Count - 1 do
    begin
      if (I <> FSelectedIndex) and FItems[I].Selected then
      begin
        FItems[I].Selected := False;
      end;
    end;

    Invalidate;
  end;
end;

procedure TCustomListView.SetShowCheckBoxes(AValue: Boolean);
begin
  if FShowCheckBoxes <> AValue then
  begin
    FShowCheckBoxes := AValue;
    UpdateLayout;
    Invalidate;
  end;
end;

procedure TCustomListView.AutoFitColumn(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FColumns.Count) then
  begin
    Exit;
  end;

  InitD2D;
  if D2D = nil then
  begin
    Exit;
  end;

  { 주의: 렌더와 같은 폰트로 잰다 — 다른 폰트로 재면 글자가 잘리거나 여백이 남는다. }
  D2D.SetFont(Font.Name, Font.Size);

  { 주의: DrawTextRect 는 받은 사각형 안쪽으로 여백 4 를 <b>더</b> 들이고 넘치면 잘라낸다.
    잰 글자 폭만 주면 정확히 그 여백만큼 모자라 가장 긴 값이 '…' 로 끝난다 — 맞춤이
    맞지 않는 것처럼 보이던 원인이다. 양쪽 몫을 여기서 더해 둔다. }
  var LInnerPad := MulDiv(4, CurrentPPI, 96) * 2;

  var LMax := D2D.TextWidth(FColumns[AIndex].Caption) + LInnerPad;

  { 정렬 화살표가 붙는 컬럼은 그만큼 더 필요하다 — 안 그러면 맞춘 직후 캡션이 잘린다. }
  if SortLevelOf(AIndex) >= 0 then
  begin
    LMax := LMax + D2D.TextWidth(' ▲9');
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LText: string;
    if AIndex = 0 then
    begin
      LText := FItems[I].Caption;
    end
    else
    if (AIndex - 1) < FItems[I].SubItems.Count then
    begin
      LText := FItems[I].SubItems[AIndex - 1];
    end
    else
    begin
      LText := '';
    end;

    var LW := D2D.TextWidth(LText) + LInnerPad;

    { 주의: 첫 컬럼은 글자 앞에 아이콘이 붙는다 — 그 폭을 안 세면 아이콘을 가진 행의 캡션이
      맞춘 직후에도 잘린다. 행마다 아이콘 유무가 다르므로 <b>행별로</b> 더한다. }
    if AIndex = 0 then
    begin
      LW := LW + ItemIconWidth(I);
    end;

    if LW > LMax then
    begin
      LMax := LW;
    end;
  end;

  { 셀 좌우 여백 + (첫 컬럼이면) 체크박스 칸. 페인트가 자리를 비우는 것과 같은 값이다. }
  var LPad := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96) * 2;
  var LTotal := LMax + LPad;

  if AIndex = 0 then
  begin
    LTotal := LTotal + CheckBoxWidth;
  end;

  { 물리 px → 96DPI 논리값으로 되돌려 저장한다(Width 는 논리값이다). }
  var LLogical := MulDiv(LTotal, 96, CurrentPPI);
  if LLogical < MIN_COL_WIDTH_LOGICAL then
  begin
    LLogical := MIN_COL_WIDTH_LOGICAL;
  end;

  FColumns[AIndex].Width := LLogical;
end;

procedure TCustomListView.AutoFitColumns;
begin
  for var I := 0 to FColumns.Count - 1 do
  begin
    AutoFitColumn(I);
  end;
end;

function TCustomListView.GetHeaderHeight: Integer;
begin
  Result := MulDiv(HEADER_HEIGHT_LOGICAL, CurrentPPI, 96);
end;

function TCustomListView.GetItem(AIndex: Integer): TListItem;
begin
  Result := FItems[AIndex];
end;

function TCustomListView.GetLargeIconSize: Integer;
begin
  Result := MulDiv(LARGE_ICON_SIZE_LOGICAL, CurrentPPI, 96);
end;

function TCustomListView.GetRowHeight: Integer;
begin
  Result := MulDiv(ROW_HEIGHT_LOGICAL, CurrentPPI, 96);
end;

function TCustomListView.GetTotalColWidth: Integer;
begin
  Result := 0;

  for var I := 0 to FColumns.Count - 1 do
  begin
    Result := Result + MulDiv(FColumns[I].Width, CurrentPPI, 96);
  end;
end;

function TCustomListView.IndexAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  case FViewStyle of
    lvsReport:
    begin
      Result := IndexAtY(AY);
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LCellW := GetCellWidth;
      var LCellH := GetCellHeight;

      if (LCellW <= 0) or (LCellH <= 0) then
      begin
        Exit;
      end;

      var LColCount := GetCellColCount;
      var LContentX := AX + ScrollLeft;
      var LContentY := AY + ScrollTop;
      var LCol := LContentX div LCellW;
      var LRow := LContentY div LCellH;

      if (LCol < 0) or (LRow < 0) or (LCol >= LColCount) then
      begin
        Exit;
      end;

      var LIdx := LRow * LColCount + LCol;

      if (LIdx >= 0) and (LIdx < FItems.Count) then
      begin
        Result := LIdx;
      end;
    end;
    lvsList:
    begin
      var LCellW := GetCellWidth;
      var LCellH := GetCellHeight;

      if (LCellW <= 0) or (LCellH <= 0) then
      begin
        Exit;
      end;

      var LRowsPerCol := GetCellRowsPerCol;
      var LContentX := AX + ScrollLeft;
      var LContentY := AY + ScrollTop;
      var LCol := LContentX div LCellW;
      var LRow := LContentY div LCellH;

      if (LCol < 0) or (LRow < 0) or (LRow >= LRowsPerCol) then
      begin
        Exit;
      end;

      var LIdx := LCol * LRowsPerCol + LRow;

      if (LIdx >= 0) and (LIdx < FItems.Count) then
      begin
        Result := LIdx;
      end;
    end;
  end;
end;

function TCustomListView.IndexAtY(AY: Integer): Integer;
begin
  var LHeaderH := GetHeaderHeight;

  if AY < LHeaderH then
  begin
    Result := -1;
    Exit;
  end;

  var LRowH := GetRowHeight;

  if LRowH <= 0 then
  begin
    Result := -1;
    Exit;
  end;

  var LContentY := (AY - LHeaderH) + ScrollTop;

  if LContentY < 0 then
  begin
    Result := -1;
    Exit;
  end;

  var LRow := LContentY div LRowH;

  if LRow >= RowCount then
  begin
    Exit(-1);
  end;

  { 주의: 행이 아니라 <b>항목</b> 인덱스를 돌려준다 — 그룹 머리글을 누르면 -1 이 나가야
    선택·편집이 머리글을 항목으로 착각하지 않는다. }
  Result := RowItemIndex(LRow);
end;

function TCustomListView.ItemIconBitmap(AIndex: Integer): ID2D1Bitmap;
begin
  Result := nil;
end;

function TCustomListView.ItemIconWidth(AIndex: Integer): Integer;
begin
  Result := 0;
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  { 주의: DrawItemIcon 과 <b>같은 판정</b>을 쓴다(비트맵 우선, 없으면 아이콘 레지스트리) —
    재는 쪽과 그리는 쪽이 다른 규칙을 쓰면 폭 맞춤이 늘 어긋난다. 여기서는 그리지 않고
    자리만 계산한다. }
  if (ItemIconBitmap(AIndex) = nil) and
     (ItemIcon(GetImages, FItems[AIndex].ImageIndex, FItems[AIndex].IconName) = nil) then
  begin
    Exit;
  end;

  Result := MulDiv(ICON_SIZE_LOGICAL + ICON_GAP_LOGICAL, CurrentPPI, 96);
end;

function TCustomListView.DrawItemIcon(AIndex, AX, AY, ASize: Integer; AColor: TColor): Integer;
begin
  Result := 0;
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  { 서브클래스가 준 비트맵이 우선 — 시스템 아이콘(탐색기 등)을 그대로 쓰는 경로다. }
  var LBitmap := ItemIconBitmap(AIndex);
  if Assigned(LBitmap) then
  begin
    D2D.DrawBitmap(LBitmap, Rect(AX, AY, AX + ASize, AY + ASize));
    Exit(ASize);
  end;

  var LIcon := ItemIcon(GetImages, FItems[AIndex].ImageIndex, FItems[AIndex].IconName);
  if LIcon = nil then
  begin
    Exit;
  end;

  LIcon.Draw(D2D, AX, AY, ASize, AColor, 1.0);
  Result := ASize;
end;

function TCustomListView.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TCustomListView.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
  Invalidate;
end;

procedure TCustomListView.SetGridLines(AValue: Boolean);
begin
  if FGridLines = AValue then
  begin
    Exit;
  end;

  FGridLines := AValue;
  Invalidate;
end;

function TCustomListView.ArrowKeysMoveSelection: Boolean;
begin
  Result := True;
end;

function TCustomListView.ScrollRowHeight: Integer;
begin
  Result := GetRowHeight;
end;

function TCustomListView.RowNumberGutter: Integer;
begin
  Result := 0;
  if not FShowRowNumbers or (FViewStyle <> lvsReport) then
  begin
    Exit;
  end;

  { 주의: 자릿수만큼 넓힌다 — 「1000」이 잘리면 번호를 켠 뜻이 없다. }
  var LDigits := Max(2, Length(IntToStr(Max(1, FItems.Count))));
  Result := MulDiv(10 + LDigits * 8, CurrentPPI, 96);
end;

procedure TCustomListView.SetShowRowNumbers(AValue: Boolean);
begin
  if FShowRowNumbers = AValue then
  begin
    Exit;
  end;

  FShowRowNumbers := AValue;
  Invalidate;
end;

procedure TCustomListView.KeyPress(var AKey: Char);
const
  TYPEAHEAD_RESET_MS = 1000;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if (AKey < ' ') or (FItems.Count = 0) then
  begin
    Exit;
  end;

  var LNow := Winapi.Windows.GetTickCount;
  if (FTypeAhead <> '') and (LNow - FTypeAheadTick > TYPEAHEAD_RESET_MS) then
  begin
    FTypeAhead := '';
  end;

  FTypeAheadTick := LNow;

  { 같은 글자를 거듭 치면 그 글자로 시작하는 항목을 차례로 돈다(탐색기와 같다) }
  var LPrefix := FTypeAhead + AKey;
  var LStart := FSelectedIndex + 1;
  if (Length(FTypeAhead) = 1) and SameText(FTypeAhead, string(AKey)) then
  begin
    LPrefix := string(AKey);
  end
  else
  if FTypeAhead <> '' then
  begin
    LStart := Max(FSelectedIndex, 0);
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LIdx := (LStart + I) mod FItems.Count;
    if SameText(Copy(FItems[LIdx].Caption, 1, Length(LPrefix)), LPrefix) then
    begin
      FTypeAhead := LPrefix;
      SetSelectedIndex(LIdx);
      AKey := #0;

      Exit;
    end;
  end;

  if Length(LPrefix) > 1 then
  begin
    FTypeAhead := '';
  end;
end;

procedure TCustomListView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  { Enter: 고른 항목을 연다 — 더블클릭과 같은 활성화(OnItemDblClick). Windows 목록 보기와 같다. }
  if (AKey = VK_RETURN) and (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then
  begin
    if Assigned(FOnItemDblClick) then
    begin
      FOnItemDblClick(Self, FSelectedIndex);
    end;
    AKey := 0;

    Exit;
  end;

  if (AKey = VK_F2) and FAllowItemEdit and (FSelectedIndex >= 0) then
  begin
    AKey := 0;
    BeginItemEdit(FSelectedIndex);

    Exit;
  end;

  { Space: 고른 항목의 체크를 뒤집는다(상자를 보여 줄 때만) — 형제 TListBox 와 같다. 마우스로만 되면 키보드로 켜고 끌 수 없다. }
  if FShowCheckBoxes and (AKey = VK_SPACE) and (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then
  begin
    AKey := 0;
    FItems[FSelectedIndex].Checked := not FItems[FSelectedIndex].Checked;
    Invalidate;
    if Assigned(FOnItemChecked) then
    begin
      FOnItemChecked(Self, FSelectedIndex);
    end;

    Exit;
  end;

  { Ctrl+A 전체 선택 — 다중 선택일 때만. }
  if FMultiSelect and (AKey = Ord('A')) and (ssCtrl in AShift) then
  begin
    SelectAll;
    AKey := 0;

    Exit;
  end;

  var LNew := FSelectedIndex;

  case FViewStyle of
    lvsReport:
    begin
      var LRowH := GetRowHeight;
      var LViewH := ClientHeight - GetHeaderHeight;
      var LPageRows := Max(1, LViewH div Max(1, LRowH));

      case AKey of
        VK_UP:
        begin
          LNew := LNew - 1;
        end;
        VK_DOWN:
        begin
          LNew := LNew + 1;
        end;
        VK_HOME:
        begin
          LNew := 0;
        end;
        VK_END:
        begin
          LNew := FItems.Count - 1;
        end;
        VK_PRIOR:
        begin
          LNew := LNew - LPageRows;
        end;
        VK_NEXT:
        begin
          LNew := LNew + LPageRows;
        end;
      else
        begin
          Exit;
        end;
      end;
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LColCount := GetCellColCount;
      var LCellH := GetCellHeight;
      var LPageRows := Max(1, ClientHeight div Max(1, LCellH));

      case AKey of
        VK_LEFT:
        begin
          LNew := LNew - 1;
        end;
        VK_RIGHT:
        begin
          LNew := LNew + 1;
        end;
        VK_UP:
        begin
          LNew := LNew - LColCount;
        end;
        VK_DOWN:
        begin
          LNew := LNew + LColCount;
        end;
        VK_HOME:
        begin
          LNew := 0;
        end;
        VK_END:
        begin
          LNew := FItems.Count - 1;
        end;
        VK_PRIOR:
        begin
          LNew := LNew - LPageRows * LColCount;
        end;
        VK_NEXT:
        begin
          LNew := LNew + LPageRows * LColCount;
        end;
      else
        begin
          Exit;
        end;
      end;
    end;
    lvsList:
    begin
      var LRowsPerCol := GetCellRowsPerCol;
      var LCellW := GetCellWidth;
      var LPageCols := Max(1, ClientWidth div Max(1, LCellW));

      case AKey of
        VK_UP:
        begin
          LNew := LNew - 1;
        end;
        VK_DOWN:
        begin
          LNew := LNew + 1;
        end;
        VK_LEFT:
        begin
          LNew := LNew - LRowsPerCol;
        end;
        VK_RIGHT:
        begin
          LNew := LNew + LRowsPerCol;
        end;
        VK_HOME:
        begin
          LNew := 0;
        end;
        VK_END:
        begin
          LNew := FItems.Count - 1;
        end;
        VK_PRIOR:
        begin
          LNew := LNew - LPageCols * LRowsPerCol;
        end;
        VK_NEXT:
        begin
          LNew := LNew + LPageCols * LRowsPerCol;
        end;
      else
        begin
          Exit;
        end;
      end;
    end;
  else
    begin
      Exit;
    end;
  end;

  LNew := EnsureRange(LNew, 0, FItems.Count - 1);

  { Shift 를 누른 채 움직이면 앵커부터 범위를 넓힌다(탐색기와 같다). }
  if FMultiSelect and (ssShift in AShift) then
  begin
    ExtendSelectionTo(LNew);
  end
  else
  begin
    SetSelectedIndex(LNew);
  end;

  AKey := 0;
end;

procedure TCustomListView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { Report 모드: 헤더 클릭 → 컬럼 정렬 토글 }
  if FViewStyle = lvsReport then
  begin
    var LHeaderH := GetHeaderHeight;

    if AY < LHeaderH then
    begin
      { 컬럼 경계 드래그 → 너비 리사이즈 시작 }
      var LDivCol := HeaderDividerAtX(AX);

      if (LDivCol >= 0) and (LDivCol < FColumns.Count) then
      begin
        { 경계 <b>더블클릭</b>은 그 컬럼을 내용 폭에 맞춘다 — 탐색기·TListView 관행이다. }
        if ssDouble in AShift then
        begin
          AutoFitColumn(LDivCol);
          Exit;
        end;

        FResizingCol  := LDivCol;
        FResizeStartX := AX;
        FResizeStartW := FColumns[LDivCol].Width;
        MouseCapture  := True;
        Exit;
      end;

      { 전체선택 체크박스가 정렬보다 우선한다 — 같은 헤더 칸을 공유하므로
        체크박스를 눌렀는데 정렬까지 바뀌면 놀랍다. }
      if FShowCheckBoxes and PtInRect(HeaderCheckRect, Point(AX, AY)) then
      begin
        CheckAll(not AllChecked);
        if Assigned(FOnItemChecked) then
        begin
          for var I := 0 to FItems.Count - 1 do
          begin
            FOnItemChecked(Self, I);
          end;
        end;

        Exit;
      end;

      var LCol := ColAtX(AX);

      if FHeaderSort and (LCol >= 0) and (LCol < FColumns.Count) then
      begin
        { 주의: 3상태 순환 — 오름 → 내림 → <b>없음</b>.
          "없음"이 있어야 정렬 안 한 원래 순서로 돌아갈 수 있다.
          MultiSort + Ctrl 이면 기존 순위를 유지한 채 이 컬럼을 뒤에 붙인다. }
        var LAdd := FMultiSort and (ssCtrl in AShift);
        var LLevel := SortLevelOf(LCol);

        if LLevel >= 0 then
        begin
          { 이미 정렬 중인 컬럼 — 그 단계만 순환시킨다(순위는 유지). }
          case FSortLevels[LLevel].Dir of
            lsdAscending:
              FSortLevels[LLevel].Dir := lsdDescending;

            else
              begin
                { 내림 다음은 '없음' — 이 단계를 빼낸다. 뒤 단계가 한 칸씩 당겨진다. }
                Delete(FSortLevels, LLevel, 1);
              end;
          end;
        end
        else
        begin
          if not LAdd then
          begin
            FSortLevels := nil;
          end;

          var LNew := Default(TListSortLevel);
          LNew.Col := LCol;
          LNew.Dir := lsdAscending;
          FSortLevels := FSortLevels + [LNew];
        end;

        SortItems;
        Invalidate;
      end;

      Exit;
    end;
  end;

  { 아이템 클릭 → 선택 }
  var LIdx := IndexAt(AX, AY);

  { 체크박스를 눌렀으면 토글만 하고 선택은 바꾸지 않는다 —
    체크와 선택은 서로 다른 개념이라 한 번의 클릭이 둘 다 바꾸면 예측하기 어렵다. }
  if FShowCheckBoxes and (LIdx >= 0) and (LIdx < FItems.Count) and
     PtInRect(CheckBoxRect(LIdx), Point(AX, AY)) then
  begin
    FItems[LIdx].Checked := not FItems[LIdx].Checked;
    Invalidate;
    if Assigned(FOnItemChecked) then
    begin
      FOnItemChecked(Self, LIdx);
    end;

    Exit;
  end;

  if (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    SetFocus;

    { 탐색기와 같은 규칙 — Ctrl 은 토글, Shift 는 앵커부터 범위, 그냥 클릭은 하나만. }
    if FMultiSelect and (ssShift in AShift) then
    begin
      ExtendSelectionTo(LIdx);

      Exit;
    end;

    if FMultiSelect and (ssCtrl in AShift) then
    begin
      FItems[LIdx].Selected := not FItems[LIdx].Selected;
      FSelectedIndex := LIdx;
      FAnchorIndex := LIdx;

      if Assigned(FOnSelect) then
      begin
        FOnSelect(Self);
      end;

      Invalidate;

      Exit;
    end;

    { 끌기 재배치 준비 — 실제 시작은 MouseMove 에서 임계값을 넘겨야 한다.
      (클릭만 해도 끌기로 보면 선택이 흔들린다 — TListBox 와 같은 규칙) }
    if CanDragReorder then
    begin
      FDragIndex := LIdx;
      FDragStartY := AY;
      FIsDragging := False;
    end;

    SetSelectedIndex(LIdx);

    Exit;
  end;

  { 빈 자리에서 끌기 — 사각형으로 여러 항목을 고른다(탐색기와 같다). Ctrl 을 누르고 시작하면 기존 선택에 보탠다. }
  if FMultiSelect and (FItems.Count > 0) then
  begin
    SetFocus;
    SetLength(FBandBase, FItems.Count);
    for var I := 0 to FItems.Count - 1 do
    begin
      FBandBase[I] := (ssCtrl in AShift) and FItems[I].Selected;
    end;

    FBandStartX := AX + ScrollLeft;
    FBandStartY := AY + ScrollTop;
    FBandCurX := FBandStartX;
    FBandCurY := FBandStartY;
    FBandActive := True;
    MouseCapture := True;
  end;
end;

function TCustomListView.BandRect: TRect;
begin
  Result := Rect(System.Math.Min(FBandStartX, FBandCurX) - ScrollLeft,
    System.Math.Min(FBandStartY, FBandCurY) - ScrollTop,
    System.Math.Max(FBandStartX, FBandCurX) - ScrollLeft,
    System.Math.Max(FBandStartY, FBandCurY) - ScrollTop);
end;

procedure TCustomListView.UpdateBandSelection;
begin
  { 사각형 안을 일정 간격으로 짚어 닿은 항목을 모은다 — 보기 방식마다 항목 모양이 달라 한 곳에서 풀기 위함이다 }
  var LHit: TArray<Boolean> := nil;
  SetLength(LHit, FItems.Count);
  var LBand := BandRect;
  var LStep := System.Math.Max(4, MulDiv(8, CurrentPPI, 96));
  var LY := LBand.Top;
  while True do
  begin
    var LX := LBand.Left;
    while True do
    begin
      var LIdx := IndexAt(LX, LY);
      if (LIdx >= 0) and (LIdx < FItems.Count) then
      begin
        LHit[LIdx] := True;
      end;

      if LX >= LBand.Right then
      begin
        Break;
      end;

      LX := System.Math.Min(LX + LStep, LBand.Right);
    end;

    if LY >= LBand.Bottom then
    begin
      Break;
    end;

    LY := System.Math.Min(LY + LStep, LBand.Bottom);
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].Selected := LHit[I] or ((I < Length(FBandBase)) and FBandBase[I]);
  end;
end;

procedure TCustomListView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if IsScrollDragging then
  begin
    Exit;
  end;

  if FBandActive then
  begin
    FBandCurX := AX + ScrollLeft;
    FBandCurY := AY + ScrollTop;
    UpdateBandSelection;
    Invalidate;

    Exit;
  end;

  { 컬럼 너비 리사이즈 진행 중 }
  if FResizingCol >= 0 then
  begin
    var LDelta := MulDiv(AX - FResizeStartX, 96, CurrentPPI);   // 디바이스 → 논리 픽셀
    var LNewW := FResizeStartW + LDelta;

    if LNewW < MIN_COL_WIDTH_LOGICAL then
    begin
      LNewW := MIN_COL_WIDTH_LOGICAL;
    end;

    if FColumns[FResizingCol].Width <> LNewW then
    begin
      FColumns[FResizingCol].Width := LNewW;
      UpdateLayout;
      Invalidate;
    end;

    Exit;
  end;

  { 끌기 재배치 진행 — 임계값(3px)을 넘으면 시작하고 삽입 위치를 계속 갱신한다. }
  if FDragIndex >= 0 then
  begin
    if not FIsDragging and (Abs(AY - FDragStartY) > 3) then
    begin
      FIsDragging := True;
    end;

    if FIsDragging then
    begin
      var LDrop := IndexAtY(AY);

      { FDropIndex 는 「이 항목 앞에 끼운다」 다(표시선이 그 항목 위에 그려진다). 목록 아래 빈 자리로 끌면 맨 끝 —
        항목 수와 같은 값이고, 표시선은 마지막 항목 아래에 그린다. }
      if LDrop < 0 then
      begin
        LDrop := FItems.Count;
      end;

      if LDrop <> FDropIndex then
      begin
        FDropIndex := LDrop;
        Invalidate;
      end;

      Exit;
    end;
  end;

  { 헤더 컬럼 경계 위에서는 좌우 리사이즈 커서 }
  if (FViewStyle = lvsReport) and (AY < GetHeaderHeight) and (HeaderDividerAtX(AX) >= 0) then
  begin
    Cursor := crSizeWE;
  end
  else
  begin
    Cursor := crDefault;
  end;

  var LNewHover := IndexAt(AX, AY);

  if LNewHover <> FHoverIndex then
  begin
    FHoverIndex := LNewHover;
    ChangeHotPart(LNewHover);   { 행 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

{ an item, not the header or the empty place below; and not where the press already moves the item in its list }
function TCustomListView.CanDragFrom(X, Y: Integer): Boolean;
begin
  Result := inherited CanDragFrom(X, Y) and (FDragIndex < 0) and (FResizingCol < 0) and (IndexAt(X, Y) >= 0);
end;

procedure TCustomListView.CancelPointerTracking;
begin
  inherited;

  if (FDragIndex >= 0) or (FDropIndex >= 0) or (FResizingCol >= 0) or FBandActive then
  begin
    FBandActive := False;
    FIsDragging := False;
    FDragIndex := -1;
    FDropIndex := -1;
    FResizingCol := -1;
    Invalidate;
  end;
end;

procedure TCustomListView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if FBandActive then
  begin
    FBandActive := False;
    MouseCapture := False;
    if Assigned(FOnSelect) then
    begin
      FOnSelect(Self);
    end;

    Invalidate;
  end;

  if FResizingCol >= 0 then
  begin
    FResizingCol := -1;
    MouseCapture := False;
  end;

  { 자기 앞(FDragIndex)이나 자기 바로 뒤(FDragIndex + 1) 앞에 끼우는 것은 제자리다. }
  if FIsDragging and (FDragIndex >= 0) and (FDropIndex >= 0) and (FDropIndex <> FDragIndex) and
    (FDropIndex <> FDragIndex + 1) then
  begin
    { 주의: 아래로 옮기면 자기가 빠진 만큼 뒤 항목이 당겨진다 — 「D 앞」 에 놓으려면 D 의 옛 번호보다 하나 앞이다.
      그대로 넘기면 표시선보다 한 칸 아래(D 뒤)에 놓인다. }
    var LTarget := FDropIndex;
    if LTarget > FDragIndex then
    begin
      Dec(LTarget);
    end;

    MoveItem(FDragIndex, LTarget);
    SetSelectedIndex(LTarget);

    if Assigned(FOnItemMoved) then
    begin
      FOnItemMoved(Self, LTarget);
    end;
  end;

  if FDragIndex >= 0 then
  begin
    FDragIndex := -1;
    FDropIndex := -1;
    FIsDragging := False;
    Invalidate;
  end;
end;

function TCustomListView.CanDragReorder: Boolean;
begin
  { 주의: 그룹으로 묶여 있으면 끌기를 받지 않는다 — 그룹 사이로 끌었을 때 어느 그룹에
    넣으라는 뜻인지 정할 수 없다. FRows 가 비어 있지 않으면 그룹 표시 중이다.
    주의: <b>정렬 중에도 받지 않는다.</b> 처음에는 "옮길 수는 있되 다시 정렬하면
    되돌아간다" 고 문서에만 적어 두었는데, 사용자 눈에는 <b>옮긴 것이 제자리로
    튀는</b> 것으로 보인다 — 그룹을 막은 것과 같은 이유(결과가 유지되지 않는다)이므로
    같은 규칙을 적용한다. }
  Result := FAllowDragReorder and (FViewStyle = lvsReport) and
    (Length(FRows) = 0) and (Length(FSortLevels) = 0);
end;

procedure TCustomListView.MoveItem(AFrom, ATo: Integer);
begin
  if (AFrom < 0) or (AFrom >= FItems.Count) or (AFrom = ATo) then
  begin
    Exit;
  end;

  if ATo < 0 then
  begin
    ATo := 0;
  end;

  if ATo >= FItems.Count then
  begin
    ATo := FItems.Count - 1;
  end;

  { 주의: TCollection 은 Index 대입으로 재배치한다 — Remove/Insert 를 쓰면 소유 목록이
    항목을 해제해 옮기려던 것이 사라진다(TListBox 에서 겪은 함정과 같다). }
  FItems[AFrom].Index := ATo;
  UpdateLayout;
  Invalidate;
end;

function TCustomListView.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

function TCustomListView.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

function TCustomListView.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

procedure TCustomListView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. 부분(part) 스타일은 뷰 모드
    분기 밖에서 1회만 해석(핫패스) — line/altrow/item(hover·selected)/header 를 여기서
    미리 풀고, 4개 뷰 모드(report/icons/list) 가 값만 공유해 쓴다. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    D2D.Clear(Theme('bg'));
  end;

  { 빈 목록 안내 — 판정은 여기서(무엇이 "비었나"는 파생만 안다), 그리기는 베이스에서. }
  if FItems.Count = 0 then
  begin
    PaintEmptyText;
  end;

  var LLineStyle := ResolvedPartStyle('line', ssNormal);
  var LLineColor: TColor;
  ResolveStyleColor(LLineStyle.BorderColor, Theme('border'), LLineColor);

  var LAltStyle := ResolvedPartStyle('altrow', ssNormal);
  var LAltDefault: TColor;
  ResolveStyleColor(LAltStyle.Bg, Theme('grid.row.alt.bg'), LAltDefault);

  var LSelStyle := ResolvedPartStyle('item', ssSelected);
  var LSelBg: TColor;
  ResolveStyleColor(LSelStyle.Bg, Theme('accent'), LSelBg);


  { 포커스가 없을 때 선택 강조를 죽이는 배수(Windows 표준). 주의: 진하게 남겨 두면 키보드가
    지금 어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. 지우지는 않는다 —
    선택이 어디였는지는 여전히 읽혀야 한다. }
  var LSelFade: Single := 1.0;
  if not Focused then
  begin
    LSelFade := 0.45;
  end;

  var LHoverStyle := ResolvedPartStyle('item', ssHover);
  var LHoverBg: TColor;
  ResolveStyleColor(LHoverStyle.Bg, Theme('accent'), LHoverBg);

  var LItemStyle := ResolvedPartStyle('item', ssNormal);
  var LItemFg: TColor;
  if not ChosenTextColor(ssNormal, LItemFg, 'item') then
  begin
    ResolveStyleColor(LItemStyle.Fg, Theme('text'), LItemFg);
  end;
  var LSelFg: TColor;
  { the selection's back is half see-through: the item's own text color, as the list box (the inverse one, white, was not
    readable on it) }
  ResolveStyleColor(LSelStyle.Fg, LItemFg, LSelFg);

  // 아이콘 틴트 — 아이콘·목록 모드가 항목마다 쓰므로 이름 조회를 한 번으로.
  var LIconTint := Theme('text');

  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);
  var LHeaderBg: TColor;
  ResolveStyleColor(LHeaderStyle.Bg, Theme('bg.input'), LHeaderBg);
  var LHeaderFg: TColor;
  ResolveStyleColor(LHeaderStyle.Fg, Theme('text'), LHeaderFg);
  var LHeaderLine: TColor;
  ResolveStyleColor(LHeaderStyle.BorderColor, Theme('border'), LHeaderLine);

  case FViewStyle of
    lvsReport:
    begin
      var LHeaderH  := GetHeaderHeight;
      var LRowH     := GetRowHeight;
      var LIconSize := MulDiv(ICON_SIZE_LOGICAL, CurrentPPI, 96);
      var LIconGap  := MulDiv(ICON_GAP_LOGICAL, CurrentPPI, 96);
      var LTextPad  := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);

      { ---- 컬럼 헤더 (고정 상단 — 수평 스크롤만 반영) ---- }
      D2D.FillRect(Rect(0, 0, ClientWidth, LHeaderH), LHeaderBg);
      PushPartStyleFont(D2D, LHeaderStyle, Font.Name, Font.Size);

      var LHX := RowNumberGutter - ScrollLeft;

      for var I := 0 to FColumns.Count - 1 do
      begin
        var LColW := MulDiv(FColumns[I].Width, CurrentPPI, 96);

        if LHX + LColW > 0 then
        begin
          { 컬럼 구분선 }
          if I > 0 then
          begin
            var LDivPad := MulDiv(HEADER_DIV_PAD_LOGICAL, CurrentPPI, 96);
            D2D.FillRect(Rect(LHX, LDivPad, LHX + 1, LHeaderH - LDivPad), LHeaderLine);
          end;

          { 헤더 캡션 + 정렬 방향 표시 }
          var LCaption: string;

          LCaption := FColumns[I].Caption;

          var LLvl := SortLevelOf(I);
          if LLvl >= 0 then
          begin
            if FSortLevels[LLvl].Dir = lsdAscending then
            begin
              LCaption := LCaption + ' ▲';
            end
            else
            begin
              LCaption := LCaption + ' ▼';
            end;

            { 단계가 둘 이상일 때만 순위 번호를 붙인다 — 하나뿐이면 군더더기다. }
            if Length(FSortLevels) > 1 then
            begin
              LCaption := LCaption + IntToStr(LLvl + 1);
            end;
          end;

          var LHdrTextLeft := LHX + LTextPad;

          { 헤더 첫 칸의 전체선택 체크박스 — 일부만 체크면 중간 상태로 그린다. }
          if FShowCheckBoxes and (I = 0) then
          begin
            var LHdrState := cgsUnchecked;
            if AllChecked then
            begin
              LHdrState := cgsChecked;
            end
            else
            if AnyChecked then
            begin
              LHdrState := cgsIndeterminate;
            end;

            TGlyphs.DrawCheckBox(D2D, HeaderCheckRect, LHdrState, False, Enabled, CurrentPPI);
            LHdrTextLeft := LHX + LTextPad + CheckBoxWidth;
          end;

          D2D.DrawTextRect(
            Rect(LHdrTextLeft, 0, LHX + LColW - LTextPad, LHeaderH),
            LCaption, FColumns[I].Alignment, LHeaderFg);
        end;

        LHX := LHX + LColW;

        if LHX >= ClientWidth then
        begin
          Break;
        end;
      end;

      PopPartStyleFont(D2D, Font.Name, Font.Size);

      { 헤더 하단 경계선 }
      D2D.FillRect(Rect(0, LHeaderH - 1, ClientWidth, LHeaderH), LHeaderLine);

      { ---- 행 렌더 (보이는 행만) ----
        주의: 헤더 아래로 클립을 건다. 헤더를 <b>먼저</b> 그리고 행을 나중에 그리므로 클립이
        없으면 스크롤 중 첫 행(LRowY < LHeaderH)이 헤더 위를 덮어 그린다.
        축정렬 클립이라 텍스트 품질에는 영향이 없다 — PushLayer 와 달리 알파 중간 표면을
        만들지 않으므로 ClearType 이 깨지지 않는다. }
      D2D.PushClip(Rect(0, LHeaderH, ClientWidth, ClientHeight));

      var LFirst := Integer(0);
      var LLast  := Integer(0);
      VisibleRange(LFirst, LLast);

      // 테마 조회는 이름 문자열로 찾는다 — 행마다 풀지 않고 루프 밖에서 한 번만.
      var LAccent := Theme('accent');
      var LRowNumColor := Theme('text.secondary');

      for var RI := LFirst to LLast do
      begin
        var LRowY := LHeaderH + (RI * LRowH) - ScrollTop;

        { 주의: 그룹을 켜면 <b>행 ≠ 항목</b>이다 — 머리글 행은 항목이 없으므로 여기서 갈라진다.
          아래 본문은 전부 LItem(항목 인덱스)으로 읽는다. }
        var LItem := RowItemIndex(RI);
        if LItem < 0 then
        begin
          { 그룹 머리글 — 행 전체 폭에 굵은 배경 한 줄과 그룹 이름. }
          D2D.FillRect(Rect(0, LRowY, ClientWidth, LRowY + LRowH), LHeaderBg);

          var LGroupPad := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);
          D2D.DrawTextRect(Rect(LGroupPad - ScrollLeft, LRowY, ClientWidth - LGroupPad,
            LRowY + LRowH), FRows[RI].GroupText, taLeftJustify, LHeaderFg, 1.0, 0, True);

          D2D.FillRect(Rect(0, LRowY + LRowH - 1, ClientWidth, LRowY + LRowH), LHeaderLine);

          Continue;
        end;

        { 교차 행 배경(A7 공통 규격) — 선택/호버보다 <b>먼저</b> 깔아야 강조가 위에 얹힌다.
          AlternateRows.Enabled 가 False(기본)면 ColorFor 가 clNone 을 그대로 돌려주므로
          아무 것도 그리지 않는다 = 종전과 동일. }
        var LAltBg := AlternateRows.ColorFor(RI, clNone, LAltDefault);
        if LAltBg <> clNone then
        begin
          D2D.FillRect(Rect(0, LRowY, ClientWidth, LRowY + LRowH), LAltBg);
        end;

        { 행 선택/호버 배경 }
        if FItems[LItem].Selected then
        begin
          D2D.FillRect(Rect(0, LRowY, ClientWidth, LRowY + LRowH), LSelBg, 0.5 * LSelFade);
        end
        else
        begin
          { hover 배경은 진행률만큼 차오르고 빠진다 — 마우스가 빠져나간 행도 그려야 하므로
            "지금 hover 인가"가 아니라 세기로 판정한다. }
          var LHoverT := PartHoverAlpha(LItem);
          if LHoverT > 0.001 then
          begin
            D2D.FillRect(Rect(0, LRowY, ClientWidth, LRowY + LRowH), LHoverBg, 0.15 * LHoverT);
          end;
        end;

        { 행 하단 구분선 }
        D2D.FillRect(Rect(0, LRowY + LRowH - 1, ClientWidth, LRowY + LRowH),
          LLineColor, 0.2);

        { 키보드 커서 — 화살표가 옮기는 행(FSelectedIndex)을 점선으로 두른다.
          주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
        if Focused and (LItem = FSelectedIndex) then
        begin
          D2D.DrawFocusRect(Rect(1, LRowY + 1, ClientWidth - 1, LRowY + LRowH - 1),
            LItemFg, 0.55);
        end;

        { 끌기 삽입 표시선 — 놓을 자리를 알려 준다. }
        if FIsDragging and (LItem = FDropIndex) then
        begin
          D2D.FillRect(Rect(0, LRowY, ClientWidth, LRowY + MulDiv(2, CurrentPPI, 96)),
            LAccent);
        end
        else
        if FIsDragging and (FDropIndex = FItems.Count) and (LItem = FItems.Count - 1) then
        begin
          // 맨 끝 — 마지막 항목 아래에.
          D2D.FillRect(Rect(0, LRowY + LRowH - MulDiv(2, CurrentPPI, 96), ClientWidth, LRowY + LRowH), LAccent);
        end;

        { 텍스트 색: 선택 행은 대비색 }
        var LTextColor: TColor;

        if FItems[LItem].Selected then
        begin
          LTextColor := LSelFg;
        end
        else
        begin
          LTextColor := LItemFg;
        end;

        { 주의: 행 번호 — <b>스크롤과 무관하게</b> 왼쪽에 고정한다. 가로로 밀어도
          번호는 그대로 보여야 어느 줄을 보고 있는지 잃지 않는다.
          주의: <b>흐리게</b> 그린다 — 번호는 <b>내용이 아니라 표시</b>라, 진하면 칸의
            글자와 똑같은 무게로 읽힌다. }
        var LGutter := RowNumberGutter;
        if LGutter > 0 then
        begin
          D2D.DrawTextRect(Rect(0, LRowY, LGutter - MulDiv(4, CurrentPPI, 96), LRowY + LRowH),
            IntToStr(LItem + 1), taRightJustify, LRowNumColor, 0.75);
        end;

        { 각 컬럼 셀 렌더 }
        var LCX := LGutter - ScrollLeft;

        for var CI := 0 to FColumns.Count - 1 do
        begin
          var LColW := MulDiv(FColumns[CI].Width, CurrentPPI, 96);

          if LCX + LColW > 0 then
          begin
            var LCellText: string;
            var LTextLeft := LCX + LTextPad;

            if CI = 0 then
            begin
              { 체크박스(옵션) — 아이콘·텍스트보다 앞에 오고, 그만큼 뒤를 밀어낸다.
                주의: 히트 판정(CheckBoxRect)과 <b>같은 CheckBoxWidth</b> 를 써야
                  보이는 위치와 눌리는 위치가 맞는다. }
              if FShowCheckBoxes then
              begin
                { 주의: 행(RI)이 아니라 항목(LItem)으로 — 묶음을 켜면 머리글 행이 끼어 둘이 어긋난다. }
                var LChkRect := CheckBoxRect(LItem);
                var LChkState := cgsUnchecked;
                if FItems[LItem].Checked then
                begin
                  LChkState := cgsChecked;
                end;

                TGlyphs.DrawCheckBox(D2D, LChkRect, LChkState, False, Enabled, CurrentPPI);
                LTextLeft := LCX + LTextPad + CheckBoxWidth;
              end;

              { 첫 번째 컬럼: 아이콘 + 캡션 }
              var LIconX := LCX + LTextPad + CheckBoxWidth;
              var LIconY := LRowY + (LRowH - LIconSize) div 2;
              if DrawItemIcon(LItem, LIconX, LIconY, LIconSize, LTextColor) > 0 then
              begin
                LTextLeft := LIconX + LIconSize + LIconGap;
              end;

              LCellText := FItems[LItem].Caption;
            end
            else
            begin
              { 2번째 이후 컬럼: SubItems[CI-1] }
              var LSubIdx := CI - 1;

              if LSubIdx < FItems[LItem].SubItems.Count then
              begin
                LCellText := FItems[LItem].SubItems[LSubIdx];
              end
              else
              begin
                LCellText := '';
              end;
            end;

            var LCellRect := Rect(LTextLeft, LRowY, LCX + LColW - LTextPad, LRowY + LRowH);

            { 셀 오너드로 — 앱이 직접 그리겠다고 하면 글자 출력을 건너뛴다. 배경·선택
              강조·아이콘은 이미 그려져 있으므로 앱은 <b>글자만</b> 얹으면 된다
              (검색어 강조 등). 컬럼 정렬·색은 그대로 넘겨 준다. }
            var LCellHandled := False;
            if Assigned(FOnDrawCell) then
            begin
              FOnDrawCell(Self, D2D, RI, CI, LCellRect, LCellText,
                FColumns[CI].Alignment, LTextColor, LCellHandled);
            end;

            if not LCellHandled then
            begin
              D2D.DrawTextRect(LCellRect, LCellText, FColumns[CI].Alignment, LTextColor);
            end;
          end;

          LCX := LCX + LColW;

          if LCX >= ClientWidth then
          begin
            Break;
          end;
        end;
      end;

      { 격자선 — 행·열 경계. 셀 내용 위에 얹되 헤더 클립 안에서 그려 헤더를 침범하지 않는다
        (TListView.GridLines 대응). }
      if FGridLines then
      begin
        var LGridColor := LHeaderLine;

        var LGX := -ScrollLeft;
        for var I := 0 to FColumns.Count - 1 do
        begin
          LGX := LGX + MulDiv(FColumns[I].Width, CurrentPPI, 96);
          if LGX > ClientWidth then
          begin
            Break;
          end;

          D2D.FillRect(Rect(LGX - 1, LHeaderH, LGX, ClientHeight), LGridColor, 0.5);
        end;

        for var RI := LFirst to LLast do
        begin
          var LGY := LHeaderH + ((RI + 1) * LRowH) - ScrollTop;
          D2D.FillRect(Rect(0, LGY - 1, ClientWidth, LGY), LGridColor, 0.5);
        end;
      end;

      D2D.PopClip;
    end;
    lvsLargeIcon:
    begin
      var LCellW        := GetCellWidth;
      var LCellH        := GetCellHeight;
      var LColCount     := GetCellColCount;
      var LLargeIcon    := GetLargeIconSize;
      var LCellPad      := MulDiv(CELL_PAD_LOGICAL, CurrentPPI, 96);

      var LFirst := Integer(0);
      var LLast  := Integer(0);
      VisibleRange(LFirst, LLast);

      for var I := LFirst to LLast do
      begin
        var LCol   := I mod LColCount;
        var LRow   := I div LColCount;
        var LCellX := LCol * LCellW - ScrollLeft;
        var LCellY := LRow * LCellH - ScrollTop;

        { 선택/호버 배경 }
        if FItems[I].Selected then
        begin
          D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
            LSelBg, 0.5 * LSelFade);
        end
        else
        begin
          { hover 배경은 진행률만큼 차오르고 빠진다. }
          var LHoverT := PartHoverAlpha(I);
          if LHoverT > 0.001 then
          begin
            D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
              LHoverBg, 0.15 * LHoverT);
          end;
        end;

        { 키보드 커서 — 화살표가 옮기는 항목(FSelectedIndex)을 점선으로 두른다.
          주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
        if Focused and (I = FSelectedIndex) then
        begin
          D2D.DrawFocusRect(Rect(LCellX + 1, LCellY + 1,
            LCellX + LCellW - 1, LCellY + LCellH - 1), LItemFg, 0.55);
        end;

        { 아이콘 (셀 가로 중앙, 위쪽 패딩 아래) }
        var LIconX := LCellX + (LCellW - LLargeIcon) div 2;
        var LIconY := LCellY + LCellPad;
        DrawItemIcon(I, LIconX, LIconY, LLargeIcon, LIconTint);

        { 캡션 (아이콘 아래, 가로 중앙) }
        var LTextColor: TColor;

        if FItems[I].Selected then
        begin
          LTextColor := LSelFg;
        end
        else
        begin
          LTextColor := LItemFg;
        end;

        var LCaptionTop := LIconY + LLargeIcon + LCellPad;
        D2D.DrawTextRect(
          Rect(LCellX + LCellPad, LCaptionTop,
               LCellX + LCellW - LCellPad, LCellY + LCellH - LCellPad),
          FItems[I].Caption, taCenter, LTextColor, 1.0, 0);
      end;
    end;
    lvsSmallIcon:
    begin
      var LCellW     := GetCellWidth;
      var LCellH     := GetCellHeight;
      var LColCount  := GetCellColCount;
      var LIconSize  := MulDiv(ICON_SIZE_LOGICAL, CurrentPPI, 96);
      var LIconGap   := MulDiv(ICON_GAP_LOGICAL, CurrentPPI, 96);
      var LTextPad   := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);

      var LFirst := Integer(0);
      var LLast  := Integer(0);
      VisibleRange(LFirst, LLast);

      for var I := LFirst to LLast do
      begin
        { 가로 우선 흐름: col = I mod colCount, row = I div colCount }
        var LCol   := I mod LColCount;
        var LRow   := I div LColCount;
        var LCellX := LCol * LCellW - ScrollLeft;
        var LCellY := LRow * LCellH - ScrollTop;

        { 선택/호버 배경 }
        if FItems[I].Selected then
        begin
          D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
            LSelBg, 0.5 * LSelFade);
        end
        else
        begin
          { hover 배경은 진행률만큼 차오르고 빠진다. }
          var LHoverT := PartHoverAlpha(I);
          if LHoverT > 0.001 then
          begin
            D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
              LHoverBg, 0.15 * LHoverT);
          end;
        end;

        { 키보드 커서 — 화살표가 옮기는 항목(FSelectedIndex)을 점선으로 두른다.
          주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
        if Focused and (I = FSelectedIndex) then
        begin
          D2D.DrawFocusRect(Rect(LCellX + 1, LCellY + 1,
            LCellX + LCellW - 1, LCellY + LCellH - 1), LItemFg, 0.55);
        end;

        { 아이콘 (좌측, 세로 중앙) }
        var LIconY     := LCellY + (LCellH - LIconSize) div 2;
        var LTextLeft  := LCellX + LTextPad;

        if DrawItemIcon(I, LCellX + LTextPad, LIconY, LIconSize, LIconTint) > 0 then
        begin
          LTextLeft := LCellX + LTextPad + LIconSize + LIconGap;
        end;

        { 캡션 }
        var LTextColor: TColor;

        if FItems[I].Selected then
        begin
          LTextColor := LSelFg;
        end
        else
        begin
          LTextColor := LItemFg;
        end;

        D2D.DrawTextRect(
          Rect(LTextLeft, LCellY, LCellX + LCellW - LTextPad, LCellY + LCellH),
          FItems[I].Caption, taLeftJustify, LTextColor, 1.0, 0);
      end;
    end;
    lvsList:
    begin
      var LCellW      := GetCellWidth;
      var LCellH      := GetCellHeight;
      var LRowsPerCol := GetCellRowsPerCol;
      var LIconSize   := MulDiv(ICON_SIZE_LOGICAL, CurrentPPI, 96);
      var LIconGap    := MulDiv(ICON_GAP_LOGICAL, CurrentPPI, 96);
      var LTextPad    := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);

      var LFirst := Integer(0);
      var LLast  := Integer(0);
      VisibleRange(LFirst, LLast);

      for var I := LFirst to LLast do
      begin
        { 세로 우선 다열: col = I div rowsPerCol, row = I mod rowsPerCol }
        var LCol   := I div LRowsPerCol;
        var LRow   := I mod LRowsPerCol;
        var LCellX := LCol * LCellW - ScrollLeft;
        var LCellY := LRow * LCellH - ScrollTop;

        { 선택/호버 배경 }
        if FItems[I].Selected then
        begin
          D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
            LSelBg, 0.5 * LSelFade);
        end
        else
        begin
          { hover 배경은 진행률만큼 차오르고 빠진다. }
          var LHoverT := PartHoverAlpha(I);
          if LHoverT > 0.001 then
          begin
            D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
              LHoverBg, 0.15 * LHoverT);
          end;
        end;

        { 키보드 커서 — 화살표가 옮기는 항목(FSelectedIndex)을 점선으로 두른다.
          주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
        if Focused and (I = FSelectedIndex) then
        begin
          D2D.DrawFocusRect(Rect(LCellX + 1, LCellY + 1,
            LCellX + LCellW - 1, LCellY + LCellH - 1), LItemFg, 0.55);
        end;

        { 아이콘 (좌측, 세로 중앙) }
        var LIconY    := LCellY + (LCellH - LIconSize) div 2;
        var LTextLeft := LCellX + LTextPad;

        if DrawItemIcon(I, LCellX + LTextPad, LIconY, LIconSize, LIconTint) > 0 then
        begin
          LTextLeft := LCellX + LTextPad + LIconSize + LIconGap;
        end;

        { 캡션 }
        var LTextColor: TColor;

        if FItems[I].Selected then
        begin
          LTextColor := LSelFg;
        end
        else
        begin
          LTextColor := LItemFg;
        end;

        D2D.DrawTextRect(
          Rect(LTextLeft, LCellY, LCellX + LCellW - LTextPad, LCellY + LCellH),
          FItems[I].Caption, taLeftJustify, LTextColor, 1.0, 0);
      end;
    end;
  end;

  { 사각형 고르기 — 반투명 채움과 테두리 }
  if FBandActive then
  begin
    var LBand := BandRect;
    D2D.FillRect(LBand, LSelBg, 0.2);
    D2D.FillRect(Rect(LBand.Left, LBand.Top, LBand.Right, LBand.Top + 1), LSelBg, 0.8);
    D2D.FillRect(Rect(LBand.Left, LBand.Bottom - 1, LBand.Right, LBand.Bottom), LSelBg, 0.8);
    D2D.FillRect(Rect(LBand.Left, LBand.Top, LBand.Left + 1, LBand.Bottom), LSelBg, 0.8);
    D2D.FillRect(Rect(LBand.Right - 1, LBand.Top, LBand.Right, LBand.Bottom), LSelBg, 0.8);
  end;

  PaintScrollBars(D2D);

  { 주의: 베이스는 테두리를 저절로 그리지 않는다(TScrollControl 주석) — 이 호출이 없으면 <c>Border.Visible</c> 을
    켜도 아무것도 보이지 않는다. 꺼져 있으면 아무 일도 하지 않는다. }
  DrawBorder;
end;

function TCustomListView.ItemCaptionRect(AIndex: Integer): TRect;
begin
  Result := ItemClientRect(AIndex);
  var LPad := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);
  case FViewStyle of
    lvsReport:
    begin
      if FColumns.Count = 0 then
        Exit(TRect.Empty);

      var LLeft := RowNumberGutter - ScrollLeft;
      Result.Right := Min(ClientWidth, LLeft + MulDiv(FColumns[0].Width, CurrentPPI, 96));
      Result.Left := Max(0, LLeft + LPad + CheckBoxWidth + ItemIconWidth(AIndex));
    end;
    lvsLargeIcon:
      Result.Top := Result.Top + GetLargeIconSize + MulDiv(CELL_PAD_LOGICAL, CurrentPPI, 96) * 2;
  else
    Result.Left := Result.Left + LPad + ItemIconWidth(AIndex);
  end;
end;

procedure TCustomListView.BeginItemEdit(AIndex: Integer);
begin
  { 고치던 것이 있으면 먼저 넣는다 — 그 이벤트가 목록을 바꿀 수 있으므로 번호는 그 뒤에 본다 }
  EndItemEdit(True);
  if not FAllowItemEdit or (AIndex < 0) or (AIndex >= FItems.Count) then
    Exit;
  { 첫 그리기가 부르는 Resize 가 방금 연 편집을 끝내지 않게 }
  if Assigned(Parent) then
    EnsureWindowCreated;

  var LItem := FItems[AIndex];
  var LAllowed := True;
  if Assigned(FOnEditing) then
    FOnEditing(Self, LItem, LAllowed);
  if not LAllowed or (AIndex >= FItems.Count) or (FItems[AIndex] <> LItem) then
    Exit;

  EnsureVisible(AIndex);
  var LPlace := ItemCaptionRect(AIndex);
  if LPlace.IsEmpty then
    Exit;

  if FItemEditor = nil then
  begin
    FItemEditor := TEdit.Create(Self);
    FItemEditor.Visible := False;
    FItemEditor.Parent := Self;
    FItemEditor.Standalone := False;
    FItemEditor.ShowClearButton := False;
    { 폼의 기본 단추·취소 단추가 먼저 가져가지 않게 }
    FItemEditor.SpecialKeys := [eskReturn, eskEscape];
    FItemEditor.OnExit := ItemEditorExit;
    FItemEditor.OnKeyDown := ItemEditorKeyDown;
  end;

  FItemEditor.Text := LItem.Caption;
  FItemEditor.BoundsRect := LPlace;
  FItemEditor.Visible := True;
  FEditItem := LItem;
  if FItemEditor.CanFocus then
    FItemEditor.SetFocus;
  FItemEditor.SelectAll;
end;

procedure TCustomListView.EndItemEdit(AAccept: Boolean);
begin
  FinishItemEdit(AAccept, Assigned(FItemEditor) and FItemEditor.Focused);
end;

procedure TCustomListView.FinishItemEdit(AAccept, ARefocus: Boolean);
begin
  if FEditItem = nil then
    Exit;

  { 먼저 뗀다 — 편집기를 감추면 OnExit 가 여기로 다시 온다. 버릴 때는 항목이 이미 없을 수 있어 건드리지 않는다 }
  var LItem := FEditItem;
  FEditItem := nil;
  var LText := FItemEditor.Text;
  FItemEditor.Visible := False;

  if AAccept and (LText <> LItem.Caption) then
  begin
    if Assigned(FOnEdited) then
      FOnEdited(Self, LItem, LText);
    LItem.Caption := LText;
  end;

  { 다른 컨트롤로 옮겨 가는 중이면 포커스를 도로 뺏지 않는다 }
  if ARefocus and CanFocus then
    SetFocus;
end;

function TCustomListView.IsEditing: Boolean;
begin
  Result := Assigned(FEditItem);
end;

function TCustomListView.FinishEdit: Boolean;
begin
  EndItemEdit(True);
  Result := inherited FinishEdit;
end;

procedure TCustomListView.ItemEditorExit(Sender: TObject);
begin
  FinishItemEdit(True, False);
end;

procedure TCustomListView.ItemEditorKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AKey <> VK_RETURN) and (AKey <> VK_ESCAPE) then
    Exit;

  var LAccept := AKey = VK_RETURN;
  AKey := 0;
  EndItemEdit(LAccept);
end;

procedure TCustomListView.Scrolled;
begin
  inherited;
  EndItemEdit(True);
end;

procedure TCustomListView.Resize;
begin
  inherited;
  EndItemEdit(True);
  UpdateLayout;
end;

function TCustomListView.ScrollViewportRect: TRect;
begin
  if FViewStyle = lvsReport then
  begin
    Result := Rect(0, GetHeaderHeight, ClientWidth, ClientHeight);
  end
  else
  begin
    Result := Rect(0, 0, ClientWidth, ClientHeight);
  end;
end;

procedure TCustomListView.SetItems(AValue: TListItems);
begin
  FItems.Assign(AValue);
  UpdateLayout;
end;

procedure TCustomListView.SetColumns(AValue: TListColumns);
begin
  if AValue = FColumns then
  begin
    Exit;
  end;

  FColumns.Assign(AValue);
  UpdateLayout;
end;

function TCustomListView.DeleteSelected: Integer;
begin
  Result := 0;

  BeginUpdate;
  try
    { 주의: 뒤에서부터 — 앞에서 지우면 남은 것의 인덱스가 밀린다. }
    for var I := FItems.Count - 1 downto 0 do
    begin
      if GetItem(I).Selected then
      begin
        FItems.Delete(I);
        Inc(Result);
      end;
    end;
  finally
    EndUpdate;
  end;

  if Result > 0 then
  begin
    SetSelectedIndex(-1);
  end;
end;

function TCustomListView.DeleteAndSelectNext: Integer;
begin
  { the item that will be chosen: the first one left below the first that goes, else the last one left above it }
  var Neighbour: TListItem := nil;
  var Passed := False;
  for var LItem in FItems do
  begin
    if LItem.Selected then
      Passed := True
    else
    begin
      Neighbour := LItem;
      if Passed then
        Break;
    end;
  end;

  Result := DeleteSelected;
  if (Result > 0) and (Neighbour <> nil) then
    SetSelectedIndex(Neighbour.Index);
end;

procedure TCustomListView.ClearSelection;
begin
  for var LItem in FItems do
  begin
    LItem.Selected := False;
  end;

  Invalidate;
end;

procedure TCustomListView.ExtendSelectionTo(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  var LFrom := FAnchorIndex;
  if (LFrom < 0) or (LFrom >= FItems.Count) then
  begin
    LFrom := AIndex;
  end;

  var LLo := LFrom;
  var LHi := AIndex;
  if LLo > LHi then
  begin
    var LTmp := LLo;
    LLo := LHi;
    LHi := LTmp;
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].Selected := (I >= LLo) and (I <= LHi);
  end;

  { 포커스만 옮긴다 — 앵커는 범위의 기준이므로 그대로 둔다. }
  FSelectedIndex := AIndex;
  EnsureVisible(FSelectedIndex);

  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self);
  end;

  Invalidate;
end;

{ 한 항목의 ACol 번째 컬럼 텍스트. 컬럼 0 은 Caption, 그 외는 SubItems[ACol-1] —
  렌더(PaintItem)와 정렬이 쓰는 규칙과 같다. }
function ListViewCellText(AItem: TListItem; ACol: Integer): string;
begin
  if ACol <= 0 then
  begin
    Exit(AItem.Caption);
  end;

  if ACol - 1 < AItem.SubItems.Count then
  begin
    Result := AItem.SubItems[ACol - 1];
  end
  else
  begin
    Result := '';
  end;
end;

{ CSV 한 칸 — 구분자·따옴표·줄바꿈이 있으면 감싼다(RFC 4180). }
function ListViewCsvCell(const AText: string; ADelimiter: Char): string;
begin
  Result := AText;
  if (Pos(ADelimiter, Result) > 0) or (Pos('"', Result) > 0) or
    (Pos(#13, Result) > 0) or (Pos(#10, Result) > 0) then
  begin
    Result := '"' + StringReplace(Result, '"', '""', [rfReplaceAll]) + '"';
  end;
end;

{ HTML 본문에 넣을 수 있게 특수문자를 바꾼다. }
function ListViewHtmlText(const AText: string): string;
begin
  Result := StringReplace(AText, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

function TCustomListView.PreparePrint(const APage: TPrintPageInfo): Integer;
const
  { 인쇄 줄 높이·글자 크기(논리 단위). 화면 DPI 와 무관하게 종이 기준으로 잡는다. }
  PRINT_ROW_H = 18;
  PRINT_FONT_PT = 9;
begin
  FPrintRowsPerPage := 0;

  var LBodyH := APage.ContentRect.Height - PRINT_ROW_H;   { 머리글 한 줄을 뺀다 }
  if LBodyH <= 0 then
  begin
    Exit(0);
  end;

  FPrintRowsPerPage := Trunc(LBodyH / PRINT_ROW_H);
  if FPrintRowsPerPage <= 0 then
  begin
    Exit(0);
  end;

  if RowCount = 0 then
  begin
    Exit(0);
  end;

  Result := (RowCount + FPrintRowsPerPage - 1) div FPrintRowsPerPage;
end;

procedure TCustomListView.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
const
  PRINT_ROW_H = 18;
  PRINT_FONT_PT = 9;
  PRINT_PAD = 4;
begin
  if (FPrintRowsPerPage <= 0) or (FColumns.Count = 0) then
  begin
    Exit;
  end;

  ACanvas.SetFont(Font.Name, PRINT_FONT_PT);

  { 컬럼 폭은 화면 폭을 지면 폭에 <b>비례 배분</b>한다 — 화면 픽셀을 그대로 쓰면
    종이 폭을 넘거나 한쪽에 몰린다. }
  var LTotalW := 0;
  for var C := 0 to FColumns.Count - 1 do
  begin
    Inc(LTotalW, FColumns[C].Width);
  end;

  if LTotalW <= 0 then
  begin
    Exit;
  end;

  var LScale := APage.ContentRect.Width / LTotalW;
  var LY := APage.ContentRect.Top;

  { 머리글 — <b>페이지마다</b> 반복한다(두 번째 장부터 무슨 컬럼인지 알 수 없으면 표가 아니다). }
  var LX := APage.ContentRect.Left;
  for var C := 0 to FColumns.Count - 1 do
  begin
    var LW := FColumns[C].Width * LScale;
    ACanvas.DrawText(FColumns[C].Caption, LX + PRINT_PAD, LY, TColorArgb.FromColor(clBlack));
    LX := LX + LW;
  end;

  LY := LY + PRINT_ROW_H;
  ACanvas.DrawLine(APage.ContentRect.Left, LY - 2, APage.ContentRect.Right, LY - 2,
    TColorArgb.FromColor(clBlack), 0.7);

  { 본문 — 이 페이지가 맡은 구간만. }
  var LFirst := (APage.PageIndex - 1) * FPrintRowsPerPage;
  var LLast := LFirst + FPrintRowsPerPage - 1;
  if LLast >= RowCount then
  begin
    LLast := RowCount - 1;
  end;

  for var R := LFirst to LLast do
  begin
    var LItemIdx := RowItemIndex(R);

    if LItemIdx < 0 then
    begin
      { 그룹 머리글 행 — 이름만 한 줄로. }
      if (R >= 0) and (R <= High(FRows)) then
      begin
        ACanvas.DrawText(FRows[R].GroupText, APage.ContentRect.Left + PRINT_PAD, LY,
          TColorArgb.FromColor(clBlack));
      end;

      LY := LY + PRINT_ROW_H;

      Continue;
    end;

    LX := APage.ContentRect.Left;
    for var C := 0 to FColumns.Count - 1 do
    begin
      var LW := FColumns[C].Width * LScale;
      ACanvas.DrawText(ListViewCellText(FItems[LItemIdx], C), LX + PRINT_PAD, LY,
        TColorArgb.FromColor(clBlack));
      LX := LX + LW;
    end;

    LY := LY + PRINT_ROW_H;
  end;
end;

function TCustomListView.RowCount: Integer;
begin
  if Length(FRows) > 0 then
  begin
    Result := Length(FRows);
  end
  else
  begin
    Result := FItems.Count;
  end;
end;

function TCustomListView.RowItemIndex(ARow: Integer): Integer;
begin
  if Length(FRows) = 0 then
  begin
    { 묶지 않은 상태 — 행이 곧 항목이다. }
    if (ARow >= 0) and (ARow < FItems.Count) then
    begin
      Result := ARow;
    end
    else
    begin
      Result := -1;
    end;

    Exit;
  end;

  if (ARow < 0) or (ARow > High(FRows)) then
  begin
    Exit(-1);
  end;

  Result := FRows[ARow].ItemIndex;
end;

function TCustomListView.PreferredHeightFor(ARowCount: Integer): Integer;
begin
  { 주의: 테두리 몫까지 더한다 — 안 더하면 마지막 줄의 아래 선이 잘린다. }
  Result := GetHeaderHeight + Max(0, ARowCount) * GetRowHeight +
    (Height - ClientHeight) + 2;
end;

function TCustomListView.ItemRow(AItemIndex: Integer): Integer;
begin
  if Length(FRows) = 0 then
  begin
    if (AItemIndex >= 0) and (AItemIndex < FItems.Count) then
    begin
      Result := AItemIndex;
    end
    else
    begin
      Result := -1;
    end;

    Exit;
  end;

  for var I := 0 to High(FRows) do
  begin
    if FRows[I].ItemIndex = AItemIndex then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

procedure TCustomListView.RebuildRows;
begin
  FRows := nil;

  { 묶지 않거나 컬럼이 범위를 벗어나면 표시 행 목록을 두지 않는다 — 그러면 행=항목이다. }
  if (FGroupColumn < 0) or (FGroupColumn >= FColumns.Count) or (FViewStyle <> lvsReport) then
  begin
    Exit;
  end;

  var LRows: TArray<TListViewRow> := nil;
  var LPrev := '';
  var LFirst := True;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LKey := ListViewCellText(FItems[I], FGroupColumn);

    { 주의: <b>연달아 같은 것</b>만 한 묶음이다 — 흩어져 있으면 같은 이름의 머리글이 여러 번
      나온다. 먼저 그 컬럼으로 정렬하라는 뜻이고, 탐색기도 같은 동작이다. }
    if LFirst or (LKey <> LPrev) then
    begin
      SetLength(LRows, Length(LRows) + 1);
      LRows[High(LRows)].IsHeader := True;
      LRows[High(LRows)].ItemIndex := -1;
      LRows[High(LRows)].GroupText := LKey;

      LPrev := LKey;
      LFirst := False;
    end;

    SetLength(LRows, Length(LRows) + 1);
    LRows[High(LRows)].IsHeader := False;
    LRows[High(LRows)].ItemIndex := I;
    LRows[High(LRows)].GroupText := '';
  end;

  FRows := LRows;
end;

procedure TCustomListView.SetGroupColumn(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FGroupColumn = AValue then
  begin
    Exit;
  end;

  FGroupColumn := AValue;
  { UpdateLayout 이 RebuildRows 를 부른다 — 여기서 또 부르면 같은 일을 두 번 한다. }
  UpdateLayout;
  Invalidate;
end;

function TCustomListView.SaveLayout: string;
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['version'] := 1;

    var LCols := LRoot.A['columns'];
    for var C := 0 to FColumns.Count - 1 do
    begin
      var LObj := LCols.AddObject;
      LObj.S['caption'] := FColumns[C].Caption;
      LObj.I['width'] := FColumns[C].Width;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TCustomListView.LoadLayout(const AJson: string);
begin
  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  { 주의: TryParseObj 는 깨진 JSON 에 예외 대신 nil 을 준다 — 저장해 둔 레이아웃이
    망가져 있어도 화면은 기본값으로 떠야 한다. }
  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    Exit;
  end;

  try
    var LCols := LRoot.PathArr('columns');
    if LCols = nil then
    begin
      Exit;
    end;

    BeginUpdate;
    try
      for var I := 0 to LCols.Count - 1 do
      begin
        var LObj := LCols.O[I];

        var LCaption := LObj.Str('caption');
        if LCaption = '' then
        begin
          Continue;
        end;

        { 캡션으로 짝을 찾는다 — 인덱스로 맞추면 컬럼이 하나 늘어난 순간 전부 밀린다. }
        for var C := 0 to FColumns.Count - 1 do
        begin
          if SameText(FColumns[C].Caption, LCaption) then
          begin
            var LWidth := LObj.Int('width', FColumns[C].Width);
            if LWidth > 0 then
            begin
              FColumns[C].Width := LWidth;
            end;

            Break;
          end;
        end;
      end;
    finally
      EndUpdate;
    end;
  finally
    LRoot.Free;
  end;
end;

procedure TCustomListView.ExportToCSV(const AFileName: string; ADelimiter: Char);
var
  LSL: TStringList;
begin
  LSL := TStringList.Create;
  try
    { 머리글 }
    var LLine := '';
    for var C := 0 to FColumns.Count - 1 do
    begin
      if C > 0 then
      begin
        LLine := LLine + ADelimiter;
      end;

      LLine := LLine + ListViewCsvCell(FColumns[C].Caption, ADelimiter);
    end;

    LSL.Add(LLine);

    { 본문 — FItems 는 현재 정렬 순서 그대로다. }
    for var LItem in FItems do
    begin
      LLine := '';
      for var C := 0 to FColumns.Count - 1 do
      begin
        if C > 0 then
        begin
          LLine := LLine + ADelimiter;
        end;

        LLine := LLine + ListViewCsvCell(ListViewCellText(LItem, C), ADelimiter);
      end;

      LSL.Add(LLine);
    end;

    { 주의: BOM 을 붙인다 — 없으면 엑셀이 시스템 코드페이지로 읽어 한글이 깨진다. }
    LSL.SaveToFile(AFileName, TEncoding.UTF8);
  finally
    LSL.Free;
  end;
end;

procedure TCustomListView.ExportToHtml(const AFileName: string);
var
  LSB: TStringBuilder;
  LSL: TStringList;
begin
  LSB := TStringBuilder.Create;
  try
    LSB.AppendLine('<!DOCTYPE html>');
    LSB.AppendLine('<html><head><meta charset="utf-8"></head><body>');
    LSB.AppendLine('<table border="1" cellspacing="0" cellpadding="4">');

    LSB.AppendLine('<thead><tr>');
    for var C := 0 to FColumns.Count - 1 do
    begin
      LSB.AppendLine('<th>' + ListViewHtmlText(FColumns[C].Caption) + '</th>');
    end;

    LSB.AppendLine('</tr></thead><tbody>');

    for var LItem in FItems do
    begin
      LSB.AppendLine('<tr>');
      for var C := 0 to FColumns.Count - 1 do
      begin
        LSB.AppendLine('<td>' + ListViewHtmlText(ListViewCellText(LItem, C)) + '</td>');
      end;

      LSB.AppendLine('</tr>');
    end;

    LSB.AppendLine('</tbody></table></body></html>');

    LSL := TStringList.Create;
    try
      LSL.Text := LSB.ToString;
      LSL.SaveToFile(AFileName, TEncoding.UTF8);
    finally
      LSL.Free;
    end;
  finally
    LSB.Free;
  end;
end;

procedure TCustomListView.SelectAll;
begin
  if not FMultiSelect then
  begin
    Exit;
  end;

  for var LItem in FItems do
  begin
    LItem.Selected := True;
  end;

  Invalidate;
end;

function TCustomListView.SelectedCount: Integer;
begin
  Result := 0;

  for var LItem in FItems do
  begin
    if LItem.Selected then
    begin
      Inc(Result);
    end;
  end;
end;

function TCustomListView.SelectedIndices: TArray<Integer>;
begin
  // 한 번에 잡아 두고 채운다 — 하나씩 이어 붙이면 고른 수의 제곱만큼 복사한다.
  SetLength(Result, FItems.Count);
  var LCount := 0;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Selected then
    begin
      Result[LCount] := I;
      Inc(LCount);
    end;
  end;

  SetLength(Result, LCount);
end;

function TCustomListView.GetSelected: TListItem;
begin
  var LIndex := GetItemIndex;
  Result := if LIndex >= 0 then GetItem(LIndex) else nil;
end;

function TCustomListView.GetItemIndex: Integer;
begin
  if not FMultiSelect then
    Exit(if FSelectedIndex < FItems.Count then FSelectedIndex else -1);

  for var I := 0 to FItems.Count - 1 do
    if FItems[I].Selected then
      Exit(I);

  Result := -1;
end;

procedure TCustomListView.SetSelected(AValue: TListItem);
begin
  if not Assigned(AValue) then
  begin
    SetSelectedIndex(-1);

    Exit;
  end;

  SetSelectedIndex(AValue.Index);
end;

procedure TCustomListView.SetSelectedIndex(AValue: Integer);
begin
  { 범위 밖 인덱스를 그대로 저장하면 이후 DblClick/EnsureVisible/페인트가 무효 인덱스로 FItems 를
    접근해 EListError/AV. [-1, Count-1] 로 클램프한다. }
  if AValue < -1 then
    AValue := -1;
  if AValue >= FItems.Count then
    AValue := FItems.Count - 1;

  { 주의: 인덱스가 같아도 선택 플래그는 다시 맞춘다 — Ctrl 클릭으로 여러 개를 골라 둔 뒤
    같은 항목을 평범하게 클릭하면 '그것만' 남아야 하는데, 인덱스만 보고 빠져나가면
    나머지 선택이 그대로 남는다. }
  var LSame := FSelectedIndex = AValue;

  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].Selected := I = AValue;
  end;

  FAnchorIndex := AValue;

  if LSame then
  begin
    Invalidate;

    Exit;
  end;

  FSelectedIndex := AValue;
  EnsureVisible(FSelectedIndex);

  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self);
  end;

  Invalidate;
end;

procedure TCustomListView.SetViewStyle(AValue: TListViewStyle);
begin
  if FViewStyle = AValue then
  begin
    Exit;
  end;

  FViewStyle := AValue;
  ScrollTop := 0;
  ScrollLeft := 0;
  UpdateLayout;
end;

function TCustomListView.GetSortColumn: Integer;
begin
  if Length(FSortLevels) = 0 then
  begin
    Exit(-1);
  end;

  Result := FSortLevels[0].Col;
end;

function TCustomListView.GetSortDirection: TListSortDirection;
begin
  if Length(FSortLevels) = 0 then
  begin
    Exit(lsdNone);
  end;

  Result := FSortLevels[0].Dir;
end;

function TCustomListView.SortLevels: TArray<TListSortLevel>;
begin
  Result := Copy(FSortLevels);
end;

procedure TCustomListView.SetSortLevels(const ALevels: TArray<TListSortLevel>);
begin
  FSortLevels := Copy(ALevels);
  SortItems;
  Invalidate;
end;

{ ACol 이 몇 번째 정렬 순위인지(0 = 1순위). 정렬 중이 아니면 -1. }
function TCustomListView.SortLevelOf(ACol: Integer): Integer;
begin
  for var I := 0 to High(FSortLevels) do
  begin
    if FSortLevels[I].Col = ACol then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

{ 한 단계의 비교 — 컬럼 0 은 Caption, 그 외는 SubItems[col-1]. }
function ListCompareLevel(const A, B: TListItem; const ALevel: TListSortLevel): Integer;
var
  LTextA: string;
  LTextB: string;
begin
  if ALevel.Col = 0 then
  begin
    LTextA := A.Caption;
    LTextB := B.Caption;
  end
  else
  begin
    var LSubIdx := ALevel.Col - 1;

    if LSubIdx < A.SubItems.Count then
    begin
      LTextA := A.SubItems[LSubIdx];
    end
    else
    begin
      LTextA := '';
    end;

    if LSubIdx < B.SubItems.Count then
    begin
      LTextB := B.SubItems[LSubIdx];
    end
    else
    begin
      LTextB := '';
    end;
  end;

  Result := CompareStr(LTextA, LTextB);

  if ALevel.Dir = lsdDescending then
  begin
    Result := -Result;
  end;
end;

procedure TCustomListView.SortItems;
var
  LLevels: TArray<TListSortLevel>;
  LSelected: TListItem;
begin
  if FItems.Count <= 1 then
  begin
    Exit;
  end;

  { 클로저가 캡처하므로 var 블록으로 선언 }
  LLevels := FSortLevels;

  { 정렬 전 선택 아이템 참조 보존 — 정렬 후 인덱스 재동기화용 }
  LSelected := nil;

  if (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then
  begin
    LSelected := FItems[FSelectedIndex];
  end;

  // Shift 범위의 기준점도 항목으로 붙잡는다 — 번호로 두면 정렬 뒤 Shift+클릭이 엉뚱한 항목에서 시작한다.
  var LAnchor: TListItem := nil;
  if (FAnchorIndex >= 0) and (FAnchorIndex < FItems.Count) then
  begin
    LAnchor := FItems[FAnchorIndex];
  end;

  if Length(LLevels) = 0 then
  begin
    { 주의: 정렬 없음 — 추가 순서(Seq)로 되돌린다. 이것이 3상태의 세 번째 상태다. }
    FItems.Sort(TComparer<TListItem>.Construct(
      function(const A, B: TListItem): Integer
      begin
        Result := A.Seq - B.Seq;
      end));
  end
  else
  begin
    FItems.Sort(TComparer<TListItem>.Construct(
      function(const A, B: TListItem): Integer
      begin
        { 앞 단계가 같을 때만 다음 단계를 본다. }
        for var I := 0 to High(LLevels) do
        begin
          Result := ListCompareLevel(A, B, LLevels[I]);
          if Result <> 0 then
          begin
            Exit;
          end;
        end;

        { 모든 단계가 같으면 추가 순서로 — 정렬이 흔들리지 않게 한다. }
        Result := A.Seq - B.Seq;
      end));
  end;

  { 정렬 후 선택 아이템의 새 위치로 재동기화 }
  if Assigned(LSelected) then
  begin
    FSelectedIndex := LSelected.Index;
  end;

  if Assigned(LAnchor) then
  begin
    FAnchorIndex := LAnchor.Index;
  end;
end;

function TCustomListView.AlphaSort: Boolean;
begin
  var LLevels := FSortLevels;
  FSortLevels := [Default(TListSortLevel)];   // 첫 컬럼, 오름차순
  try
    SortItems;
  finally
    FSortLevels := LLevels;
  end;

  Invalidate;
  Result := True;
end;

function TListItem.MakeVisible(APartialOK: Boolean): Boolean;
begin
  if (Collection is TListItems) and (Collection.Owner is TCustomListView) then
  begin
    var LView := TCustomListView(Collection.Owner);
    if not (APartialOK and LView.ShowsPartOf(Index)) then
    begin
      LView.EnsureVisible(Index);
    end;
  end;

  Result := True;
end;

function TCustomListView.ShowsPartOf(AIndex: Integer): Boolean;
begin
  var LArea := ClientRect;
  if FViewStyle = lvsReport then
  begin
    LArea.Top := GetHeaderHeight;
  end;

  Result := not TRect.Intersect(ItemRect(AIndex), LArea).IsEmpty;
end;

function TCustomListView.GetItemFocused: TListItem;
begin
  Result := if (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then FItems[FSelectedIndex] else nil;
end;

procedure TCustomListView.SetItemFocused(AValue: TListItem);
begin
  if not FMultiSelect then
  begin
    SetSelected(AValue);
    Exit;
  end;

  FSelectedIndex := if Assigned(AValue) then AValue.Index else -1;
  FAnchorIndex := FSelectedIndex;
  Invalidate;
end;

procedure TCustomListView.ItemsChanged(AStructure: Boolean);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if not AStructure then
  begin
    Invalidate;
    Exit;
  end;

  { 항목이 늘거나 줄거나 옮겨졌다 — 편집기 자리도, 고치던 항목이 남아 있는지도 알 수 없다 }
  EndItemEdit(False);

  { 묶음 안에서는 표시만 해 두고 EndUpdate 에서 한 번 맞춘다. 선택이 없는 목록은 아래에서 항목 전체의 선택 표시를
    훑으므로, 넣을 때마다 하면 2만 개를 넣는 데 0.9초가 걸렸다(항목 수의 제곱). }
  if FUpdateCount > 0 then
  begin
    FItemsStale := True;
    Exit;
  end;

  { 주의: 현재 항목은 <b>번호</b>로 들고, 강조는 항목의 Selected 표시를 본다. 앞쪽 항목을 지우거나 끼우면 표시는 항목을
    따라가는데 번호는 그대로라, 강조는 C 에 있는데 Selected 는 D 를 돌려준다(앱의 「선택 항목 삭제」 가 D 를 지운다).
    번호가 가리키는 항목이 선택 표시를 잃었으면 표시가 있는 항목으로 다시 맞추고, 없으면 선택이 없는 것이다. }
  if (FSelectedIndex < 0) or (FSelectedIndex >= FItems.Count) or not FItems[FSelectedIndex].Selected then
  begin
    FSelectedIndex := -1;
    for var I := 0 to FItems.Count - 1 do
    begin
      if FItems[I].Selected then
      begin
        FSelectedIndex := I;

        Break;
      end;
    end;
  end;

  if FAnchorIndex >= FItems.Count then
  begin
    FAnchorIndex := FSelectedIndex;
  end;

  if FHoverIndex >= FItems.Count then
  begin
    FHoverIndex := -1;
  end;

  if FDragIndex >= FItems.Count then
  begin
    FDragIndex := -1;
  end;

  if FUpdateCount = 0 then
  begin
    UpdateLayout;
    Invalidate;
  end;
end;

procedure TCustomListView.UpdateLayout;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 주의: 그룹 표시 행 목록을 여기서 다시 만든다 — 항목 추가·삭제·정렬이 모두 이 경로를 지나므로
    한 곳에만 두면 어디선가 빠뜨릴 일이 없다. 묶지 않은 상태면 즉시 반환한다(비용 0). }
  RebuildRows;

  case FViewStyle of
    lvsReport:
    begin
      var LTotalW := GetTotalColWidth;

      if HandleAllocated and (LTotalW < ClientWidth) then
      begin
        LTotalW := ClientWidth;
      end;

      var LRowH := GetRowHeight;
      SetContentSize(LTotalW, LRowH * RowCount);
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LContentW := 0;

      if HandleAllocated then
      begin
        LContentW := ClientWidth;
      end;

      var LCellH    := GetCellHeight;
      var LColCount := GetCellColCount;
      var LRowCount := 0;

      if LColCount > 0 then
      begin
        LRowCount := (FItems.Count + LColCount - 1) div LColCount;
      end;

      SetContentSize(LContentW, LRowCount * LCellH);
    end;
    lvsList:
    begin
      var LCellW      := GetCellWidth;
      var LRowsPerCol := GetCellRowsPerCol;
      var LColCount   := 0;

      if LRowsPerCol > 0 then
      begin
        LColCount := (FItems.Count + LRowsPerCol - 1) div LRowsPerCol;
      end;

      var LContentH := 0;

      if HandleAllocated then
      begin
        LContentH := ClientHeight;
      end;

      SetContentSize(LColCount * LCellW, LContentH);
    end;
  end;

  Invalidate;
end;

procedure TCustomListView.VisibleRange(out AFirst, ALast: Integer);
begin
  AFirst := 0;
  ALast := FItems.Count - 1;

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  case FViewStyle of
    lvsReport:
    begin
      var LRowH := GetRowHeight;

      if LRowH <= 0 then
      begin
        Exit;
      end;

      AFirst := ScrollTop div LRowH;

      if AFirst < 0 then
      begin
        AFirst := 0;
      end;

      var LViewH := ClientHeight - GetHeaderHeight;
      ALast := (ScrollTop + LViewH) div LRowH;

      { 그룹 머리글이 섞이면 마지막 <b>행</b>이 항목 수보다 크다. }
      if ALast >= RowCount then
      begin
        ALast := RowCount - 1;
      end;
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LCellH    := GetCellHeight;
      var LColCount := GetCellColCount;

      if (LCellH <= 0) or (LColCount <= 0) then
      begin
        Exit;
      end;

      var LFirstRow := ScrollTop div LCellH;
      var LLastRow  := (ScrollTop + ClientHeight) div LCellH;
      AFirst := LFirstRow * LColCount;
      ALast  := Min((LLastRow + 1) * LColCount - 1, FItems.Count - 1);

      if AFirst < 0 then
      begin
        AFirst := 0;
      end;
    end;
    lvsList:
    begin
      var LCellW      := GetCellWidth;
      var LRowsPerCol := GetCellRowsPerCol;

      if (LCellW <= 0) or (LRowsPerCol <= 0) then
      begin
        Exit;
      end;

      var LFirstCol := ScrollLeft div LCellW;
      var LLastCol  := (ScrollLeft + ClientWidth) div LCellW;
      AFirst := LFirstCol * LRowsPerCol;
      ALast  := Min((LLastCol + 1) * LRowsPerCol - 1, FItems.Count - 1);

      if AFirst < 0 then
      begin
        AFirst := 0;
      end;
    end;
  end;
end;

procedure TCustomListView.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_WANTARROWS;
end;

function TCustomListView.FindItem(const AText: string; AStart: Integer): Integer;
begin
  Result := FindItemText(FItems.Count, AStart, AText, False,
    function(AIndex: Integer): string
    begin
      Result := FItems[AIndex].Caption;
    end);
end;

function TCustomListView.FindExact(const AText: string; AStart: Integer): Integer;
begin
  Result := FindItemText(FItems.Count, AStart, AText, True,
    function(AIndex: Integer): string
    begin
      Result := FItems[AIndex].Caption;
    end);
end;

function TCustomListView.SelectString(const AText: string): Boolean;
begin
  var LIndex := FindItem(AText);
  Result := LIndex >= 0;
  if Result then
  begin
    SelectedIndex := LIndex;
  end;
end;

function TCustomListView.ItemAtPos(AX, AY: Integer): Integer;
begin
  Result := IndexAt(AX, AY);
end;

function TCustomListView.ItemRect(AIndex: Integer): TRect;
begin
  Result := ItemClientRect(AIndex);
end;

function TCustomListView.VisibleRowCount: Integer;
begin
  if FViewStyle = lvsReport then
  begin
    Exit(Max(0, ClientHeight - GetHeaderHeight) div Max(1, GetRowHeight));
  end;

  var LFirst, LLast: Integer;
  VisibleRange(LFirst, LLast);
  Result := Max(0, LLast - LFirst + 1);
end;

function TCustomListView.GetTopIndex: Integer;
begin
  var LFirst, LLast: Integer;
  VisibleRange(LFirst, LLast);
  if FViewStyle <> lvsReport then
  begin
    Exit(LFirst);
  end;

  { 맨 위가 그룹 머리글이면 그 아래 첫 항목 }
  Result := RowItemIndex(LFirst);
  while (Result < 0) and (LFirst < RowCount - 1) do
  begin
    Inc(LFirst);
    Result := RowItemIndex(LFirst);
  end;
end;

procedure TCustomListView.SetTopIndex(AValue: Integer);
begin
  if (AValue < 0) or (AValue >= FItems.Count) then
  begin
    Exit;
  end;

  var LRect := ItemClientRect(AValue);
  case FViewStyle of
    lvsReport: ScrollTop := ScrollTop + LRect.Top - GetHeaderHeight;
    lvsList: ScrollLeft := ScrollLeft + LRect.Left;
  else
    ScrollTop := ScrollTop + LRect.Top;
  end;
end;

function TCustomListView.ItemClientRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  case FViewStyle of
    lvsReport:
    begin
      var LRowH := GetRowHeight;
      { 그룹 머리글이 섞이면 항목 인덱스 ≠ 행이다. }
      var LTop := GetHeaderHeight + (ItemRow(AIndex) * LRowH) - ScrollTop;
      Result := Rect(0, LTop, ClientWidth, LTop + LRowH);
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LCellW := GetCellWidth;
      var LCellH := GetCellHeight;
      var LColCount := GetCellColCount;
      if LColCount <= 0 then
      begin
        Exit;
      end;

      var LCol := AIndex mod LColCount;
      var LRow := AIndex div LColCount;
      var LCellX := LCol * LCellW - ScrollLeft;
      var LCellY := LRow * LCellH - ScrollTop;
      Result := Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH);
    end;
    lvsList:
    begin
      var LCellW := GetCellWidth;
      var LCellH := GetCellHeight;
      var LRowsPerCol := GetCellRowsPerCol;
      if LRowsPerCol <= 0 then
      begin
        Exit;
      end;

      var LCol := AIndex div LRowsPerCol;
      var LRow := AIndex mod LRowsPerCol;
      var LCellX := LCol * LCellW - ScrollLeft;
      var LCellY := LRow * LCellH - ScrollTop;
      Result := Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH);
    end;
  end;
end;

function TCustomListView.UIARole: TUIARole;
begin
  Result := urList;
end;

function TCustomListView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomListView.UIAValue: string;
begin
  // 리스트 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TCustomListView.UIASelectionKey: NativeInt;
begin
  Result := FSelectedIndex;
end;

function TCustomListView.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection, upScroll];
end;

function TCustomListView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomListView.UIAInvoke;
begin
  // 리스트 루트는 Invoke 대상 아님(no-op).
end;

function TCustomListView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomListView.UIAToggle;
begin
  // no-op.
end;

function TCustomListView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomListView.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCustomListView.UIASelectedElements: TUIAElements;
begin
  { 주의: UIAElements 는 뷰포트에 걸치는 항목만 담는다 — 선택 항목이 스크롤 밖이면
    GetSelection 이 "선택 없음"으로 읽힌다. 여기서는 화면 여부와 무관하게 낸다.
    다중 선택이므로 전부 훑되, 담는 것은 선택된 것뿐이라 비용이 작다. }
  Result := nil;

  var LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      if not FItems[I].Selected then
      begin
        Continue;
      end;

      var LClientRect := ItemClientRect(I);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.ParentId := -1;
      LElement.Role := urListItem;
      LElement.Name := FItems[I].Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := True;
      LElement.Enabled := True;
      LElement.Level := -1;
      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TCustomListView.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
  LFirst: Integer;
  LLast: Integer;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  { 주의: 항목이 적으면 <b>전부</b> 낸다 — 스크롤 밖을 빼면 "세 번째를 고르라"가 스크롤
    위치에 따라 갈리고, 선택 통지도 반쪽이 된다. 많으면 종전대로 가시 범위만
    순회한다(전체 순회 금지 — 성능). }
  if UIAEmitAll(FItems.Count) then
  begin
    LFirst := 0;
    LLast := FItems.Count - 1;
  end
  else
  begin
    LFirst := 0;
    LLast := -1;
    VisibleRange(LFirst, LLast);
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := LFirst to LLast do
    begin
      if (I < 0) or (I >= FItems.Count) then
      begin
        Continue;
      end;

      var LClientRect := ItemClientRect(I);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := FItems[I].Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := FItems[I].Selected;
      LElement.Enabled := True;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCustomListView.UIAElementInvoke(const AId: Integer);
begin
  // 항목 활성화: 선택 후 더블클릭 이벤트 경로를 발생시킨다.
  if (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  SetSelectedIndex(AId);
  if Assigned(FOnItemDblClick) then
  begin
    FOnItemDblClick(Self, AId);
  end;
end;

procedure TCustomListView.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  SetSelectedIndex(AId);
end;

procedure TCustomListView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 리스트 항목은 확장/축소 개념 없음(no-op).
end;

function TCustomListView.UIASelected: Boolean;
begin
  // 리스트 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TCustomListView.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomListView.UIAElementToggle(const AId: Integer);
begin
  // 리스트 항목은 체크 토글 개념 없음(no-op).
end;

function TCustomListView.UIARange: TUIARange;
begin
  // 리스트뷰는 RangeValue 패턴 미지원(Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TCustomListView.UIARangeSetValue(const AValue: Double);
begin
  // 리스트뷰는 RangeValue 패턴 미지원 — 무동작.
end;

function TCustomListView.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TCustomListView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}


{$REGION 'TListView (복사)'}
procedure TCustomListView.CopyToClipboard;
begin
  var LIndices := SelectedIndices;
  if Length(LIndices) = 0 then
  begin
    Exit;
  end;

  var LSB := TStringBuilder.Create;
  try
    { 머리글은 넣지 않는다 — 몇 줄을 고르든 그 줄만 나가는 것이 예상에 맞다. }
    for var LIdx in LIndices do
    begin
      if (LIdx < 0) or (LIdx >= FItems.Count) then
      begin
        Continue;
      end;

      var LItem := FItems[LIdx];

      if LSB.Length > 0 then
      begin
        LSB.AppendLine;
      end;

      LSB.Append(LItem.Caption);

      { 주의: 탭 구분 — 스프레드시트에 그대로 붙는다. 보이는 컬럼 수만큼만 낸다. }
      for var C := 0 to FColumns.Count - 2 do
      begin
        LSB.Append(#9);

        if C < LItem.SubItems.Count then
        begin
          LSB.Append(LItem.SubItems[C]);
        end;
      end;
    end;

    Clipboard.AsText := LSB.ToString;
  finally
    LSB.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TListView (IEditTarget)'}
function TCustomListView.CanCut: Boolean;
begin
  Result := False;
end;

function TCustomListView.CanCopy: Boolean;
begin
  Result := SelectedCount > 0;
end;

function TCustomListView.CanPaste: Boolean;
begin
  Result := False;
end;

function TCustomListView.CanDelete: Boolean;
begin
  Result := False;
end;

function TCustomListView.CanSelectAll: Boolean;
begin
  Result := FItems.Count > 0;
end;

procedure TCustomListView.EditCut;
begin
  { 읽기 전용 — CanCut 이 이미 False 다. }
end;

procedure TCustomListView.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomListView.EditPaste;
begin
  { 읽기 전용. }
end;

procedure TCustomListView.EditDelete;
begin
  { 읽기 전용. }
end;

procedure TCustomListView.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

{$REGION 'TListView (IExportTarget)'}
function TCustomListView.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := AFormat in [exCsv, exHtml];
end;

procedure TCustomListView.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  case AFormat of
    exCsv:
      ExportToCSV(AFileName);
    exHtml:
      ExportToHtml(AFileName);
  end;
end;
{$ENDREGION}

procedure TCustomListView.ListCommands(AList: TControlCommands);

  procedure Style(const AId, ACaption, AIcon: string; AStyle: TListViewStyle);
  begin
    AList.Add(AId, ACaption, AIcon,
      procedure
      begin
        ViewStyle := AStyle;
      end, nil,
      function: Boolean
      begin
        Result := ViewStyle = AStyle;
      end, [cpToolBar]);
  end;

  procedure Edit(const AId: string; ACommand: TEditCommand; APlaces: TCommandPlaces; const AKeys: string);
  begin
    var Action := TEditAction.Create(nil);
    Action.Command := ACommand;
    AList.Add(AId, Action, APlaces, AKeys).NeedsUser := ACommand = ecDelete;
  end;

  procedure Check(const AId, ACaption, AIcon: string; AValue: Boolean);
  begin
    AList.Add(AId, ACaption, AIcon,
      procedure
      begin
        for var I := 0 to Items.Count - 1 do
          Items[I].Checked := AValue;
      end,
      function: Boolean
      begin
        Result := ShowCheckBoxes and (Items.Count > 0);
      end, nil, [cpMenu]).HidesWhenOff := True;
  end;

begin
  Edit('Copy', ecCopy, [cpToolBar, cpMenu], 'Ctrl+C');
  Edit('SelectAll', ecSelectAll, [cpToolBar, cpMenu], 'Ctrl+A');
  Edit('Delete', ecDelete, [], 'Del');
  Check('CheckAll', SLangDef('action.list.checkall', '모두 체크'), 'field-checkbox', True);
  Check('UncheckAll', SLangDef('action.list.uncheckall', '모두 체크 해제'), 'eraser', False);
  AList.Line;
  AList.OpenFolder('ViewStyle', SLangDef('action.list.viewstyle', '보기'), 'list-bullet-outline');
  Style('LargeIcons', SLangDef('action.list.largeicons', '큰 아이콘'), 'grid', lvsLargeIcon);
  Style('SmallIcons', SLangDef('action.list.smallicons', '작은 아이콘'), 'tree', lvsSmallIcon);
  Style('List', SLangDef('action.list.list', '목록'), 'list-bullet', lvsList);
  Style('Details', SLangDef('action.list.details', '자세히'), 'table-outline', lvsReport);
  AList.CloseFolder;
  AList.Line;
  AList.AddExport([exCsv, exHtml]);
  var Print := TPrintAction.Create(nil);
  Print.Command := prPrint;
  AList.Add('Print', Print).NeedsUser := True;
end;

function TCustomListView.ShowsDefaultMenu: Boolean;
begin
  Result := FDefaultPopupMenu;
end;

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TListView]);

end.
