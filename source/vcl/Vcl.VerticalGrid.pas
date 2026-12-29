/// <summary>
///   행이 <b>필드</b>, 열이 <b>레코드</b>인 그리드. 레코드가 늘어날수록 가로로 번진다.
/// </summary>
/// <remarks>
///   주의: <b>가로 그리드를 상속하지 않는다.</b> <c>TCustomGrid</c> 는 "행 = 레코드" 전제가
///   정렬·그룹핑·필터·집계 푸터 전체에 박혀 있어, 축을 뒤집으면 상속으로 얻는 것보다 막아야
///   할 것이 많아진다. 오브젝트 인스펙터가 같은 판단으로 <c>TScrollControl</c> 위에 자체
///   구현한 선례를 따른다.
///
///   <para>대신 <b>재사용할 것은 그대로 재사용한다</b> — 인플레이스 편집기 5종
///   (<c>IGridInplaceEditor</c>), D2D 캔버스, 테마 토큰, 스크롤 컨트롤.</para>
///
///   <para>쓰임은 둘이다. <c>vlsSingleRecord</c> 는 필드가 많아 가로 그리드로 한 화면에 못
///   담는 레코드를 세로로 펼치고, <c>vlsMultiRecord</c> 는 적은 수의 레코드를 나란히 놓고
///   필드끼리 비교한다.</para>
/// </remarks>
unit Vcl.VerticalGrid;

interface

{$REGION 'uses'}
uses
  Vcl.ControlCommands,
  Vcl.Base.Controls,
  Vcl.EditTarget,
  Vcl.ActionTargets,
  System.Types,
  System.Classes,
  System.SysUtils,
  System.Math,
  System.UITypes,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Glyphs,
  Vcl.ScrollControl,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Grid,
  Vcl.Color;
{$ENDREGION}

type
  TCustomVerticalGrid = class;

  /// <summary>값 열을 몇 개 보여 줄지.</summary>
  TVertLayoutStyle = (
    /// <summary>값 열 1개 — 현재 레코드 상세.</summary>
    vlsSingleRecord,
    /// <summary>값 열 N개 — 레코드를 나란히 비교.</summary>
    vlsMultiRecord
  );

  /// <summary>셀 값을 어디서 가져오는지.</summary>
  TVertDataMode = (
    /// <summary>컨트롤이 내부 배열에 들고 있다(<c>Cells</c>).</summary>
    vdmManual,
    /// <summary>그릴 때마다 <c>OnGetCellText</c> 로 물어본다.</summary>
    vdmVirtual
  );

  TGetVertCellTextEvent = procedure(ASender: TObject; ARow, ARecord: Integer;
    var AText: string) of object;
  TSetVertCellTextEvent = procedure(ASender: TObject; ARow, ARecord: Integer;
    const AText: string) of object;
  TGetRecordCaptionEvent = procedure(ASender: TObject; ARecord: Integer;
    var ACaption: string) of object;

  /// <summary>세로 그리드의 행 하나 — 가로 그리드의 <b>컬럼</b>에 해당한다.</summary>
  /// <remarks>
  ///   속성 이름을 <see cref="TGridColumn"/> 과 일부러 똑같이 맞췄다. 가로 그리드를 쓰던
  ///   사람이 같은 개념을 다른 이름으로 다시 배우지 않게 하려는 것이다.
  /// </remarks>
  TVertGridRow = class(TCollectionItem)
  private
    FAlignment: TAlignment;
    FCategory: string;
    FColumnType: TColumnType;
    FDataField: string;
    FDisplayFormat: string;
    FEditMask: string;
    FEditorKind: TEditorKind;
    FHeight: Integer;
    FIncrement: Double;
    FLookupList: TStrings;
    FLimits: TCellLimits;
    FPickList: TStrings;
    FReadOnly: Boolean;
    FTitle: string;
    FVisible: Boolean;
    function  GetMaxValue: Double;
    function  GetMinValue: Double;
    function  IsMaxValueStored: Boolean;
    function  IsMinValueStored: Boolean;
    procedure SetMaxValue(AValue: Double);
    procedure SetMinValue(AValue: Double);
    procedure SetCategory(const AValue: string);
    procedure SetDisplayFormat(const AValue: string);
    procedure SetHeight(AValue: Integer);
    procedure SetLookupList(AValue: TStrings);
    procedure SetPickList(AValue: TStrings);
    procedure SetTitle(const AValue: string);
    procedure SetVisible(AValue: Boolean);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;
    procedure SetIndex(AValue: Integer); override;
    /// <summary>이 행을 인플레이스 편집기용 컨텍스트로 옮긴다.</summary>
    /// <returns>편집기가 읽는 속성만 담은 값 묶음.</returns>
    function  ToEditContext: TInplaceEditContext;
  published
    /// <summary>값 셀의 가로 정렬.</summary>
    property Alignment: TAlignment read FAlignment write FAlignment default taLeftJustify;
    /// <summary>이 행이 속한 범주. 같은 문자열끼리 한 그룹으로 묶인다. 비우면 무범주.</summary>
    property Category: string read FCategory write SetCategory;
    /// <summary>표시·편집에 쓸 논리 타입.</summary>
    property ColumnType: TColumnType read FColumnType write FColumnType default ctText;
    /// <summary>바인딩할 데이터셋 필드명(<c>TDBVerticalGrid</c> 전용).</summary>
    property DataField: string read FDataField write FDataField;
    /// <summary>표시 형식(FormatFloat/FormatDateTime 패턴). 비어 있으면 원본 텍스트.</summary>
    /// <remarks><see cref="ColumnType"/> 이 <c>ctNumber</c> 나 <c>ctDate</c> 일 때 쓴다. 복사와 파일에는 서식 없는 값이 간다.</remarks>
    property DisplayFormat: string read FDisplayFormat write SetDisplayFormat;
    /// <summary>편집 마스크(TMaskEdit 형식). 비어 있으면 자유 입력.</summary>
    property EditMask: string read FEditMask write FEditMask;
    /// <summary>셀 편집기 종류.</summary>
    property EditorKind: TEditorKind read FEditorKind write FEditorKind default ekText;
    /// <summary>이 행의 높이(96DPI 논리값). 0 이면 <c>DefaultRowHeight</c> 를 쓴다.</summary>
    property Height: Integer read FHeight write SetHeight default 0;
    /// <summary>ekSpin 증감 단계.</summary>
    property Increment: Double read FIncrement write FIncrement;
    /// <summary>저장값 → 표시값 대응표(<c>코드=명칭</c> 한 줄에 하나).</summary>
    property LookupList: TStrings read FLookupList write SetLookupList;
    /// <summary>ekSpin 최댓값. 정한 때에만 막는다(<see cref="TGridColumn.MaxValue"/> 와 같다).</summary>
    property MaxValue: Double read GetMaxValue write SetMaxValue stored IsMaxValueStored;
    /// <summary>ekSpin 최솟값. 정한 때에만 막는다.</summary>
    property MinValue: Double read GetMinValue write SetMinValue stored IsMinValueStored;
    /// <summary>ekCombo/ekDropDown 선택 목록.</summary>
    property PickList: TStrings read FPickList write SetPickList;
    /// <summary>편집 금지 여부.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    /// <summary>좌측 고정 열에 표시할 행 이름.</summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>화면에 표시할지 여부.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>세로 그리드의 행 컬렉션.</summary>
  TVertGridRows = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TVertGridRow;
    procedure SetItem(AIndex: Integer; AValue: TVertGridRow);
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>컬렉션을 만든다.</summary>
    /// <param name="AOwner">소유 그리드.</param>
    constructor Create(AOwner: TCustomVerticalGrid);

    /// <summary>빈 행을 추가한다.</summary>
    function Add: TVertGridRow;
    /// <summary>행을 추가한다.</summary>
    /// <param name="ATitle">행 이름.</param>
    /// <param name="ADataField">바인딩할 필드명(선택).</param>
    /// <returns>추가된 행.</returns>
    function AddRow(const ATitle: string; const ADataField: string = ''): TVertGridRow;

    /// <summary>인덱스로 행에 접근합니다.</summary>
    property Items[AIndex: Integer]: TVertGridRow read GetItem write SetItem; default;
  end;

  /// <summary>세로 그리드의 구현 본체.</summary>
  TCustomVerticalGrid = class(TScrollControl, IAccessibleControl, IEditTarget, IExportTarget, ICommandProvider)
  strict private
    FDefaultPopupMenu: Boolean;
    /// <summary>
    ///   접혀 있는 범주 이름들.
    /// </summary>
    /// <remarks>
    ///   주의: 행이 아니라 <b>컨트롤</b>이 들고 있어야 한다. 행에 두면 같은 범주에 속한 행끼리
    ///   접힘 상태가 갈려, 절반만 접힌 범주가 생긴다.
    /// </remarks>
    FCollapsed: TStringList;
    /// <summary>표시 순서대로 만난 범주 이름들. 음수 표시 줄이 여기를 가리킨다.</summary>
    FCategoryNames: TStringList;
    FActiveEditor: IGridInplaceEditor;
    FDataMode: TVertDataMode;
    FDefaultRowHeight: Integer;
    /// <summary>편집 중인 레코드 열. 편집 중이 아니면 -1.</summary>
    FEditRecord: Integer;
    { 다음 EndEdit(True) 는 값만 쓰고 편집기를 열어 둔다(FinishEdit 를 제자리에서) }
    FEditorStays: Boolean;
    { 값을 쓰는 사이 누가 편집을 끝내려 했다 }
    FEditEnded: Boolean;
    FTypedKeptBack: Boolean;   // 취소로 포커스가 떠나는 중 — 고치던 칸을 그대로 둔다
    FEditInitial: string;      // 열 때 편집기가 보인 값
    /// <summary>편집 중인 행 인덱스. 편집 중이 아니면 -1.</summary>
    FEditRow: Integer;
    FInplaceEditors: array[TEditorKind] of IGridInplaceEditor;
    FHeaderWidth: Integer;
    FLayoutStyle: TVertLayoutStyle;
    FRecordCount: Integer;
    FRecordHeaderHeight: Integer;
    FRecordIndex: Integer;
    { 마지막으로 누른 자리가 값 칸이었는지 — 두 번 누르기가 그 칸의 편집을 열지 정한다. }
    FClickedCell: Boolean;
    FRecordWidth: Integer;
    FRow: Integer;
    FReadOnly: Boolean;
    FRows: TVertGridRows;
    FShowCategories: Boolean;
    FShowRecordHeader: Boolean;
    /// <summary>수동 모드 값 저장. <c>[행 인덱스][레코드]</c> 순서.</summary>
    FValues: TArray<TArray<string>>;
    /// <summary>화면에 그릴 줄 목록. 0 이상이면 행 인덱스, 음수는 범주 줄(다음 태스크).</summary>
    FVisibleRows: TArray<Integer>;
    FVisibleValid: Boolean;

    FOnGetCellText: TGetVertCellTextEvent;
    FOnGetRecordCaption: TGetRecordCaptionEvent;
    FOnSetCellText: TSetVertCellTextEvent;
    /// <summary>편집기 5종을 만들어 둔다(종류당 하나를 재사용).</summary>
    procedure CreateInplaceEditors;
    procedure EditorExit(ASender: TObject);
    function  FinishEditor: Boolean;
    { 넣고 닫는다. 넣을 수 없으면 버리고 닫는다 }
    procedure CloseEdit;
    procedure EditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    function  GetCells(ARow, ARecord: Integer): string;
    procedure SetCells(ARow, ARecord: Integer; const AValue: string);
    procedure SetDefaultRowHeight(AValue: Integer);
    procedure SetHeaderWidth(AValue: Integer);
    procedure SetLayoutStyle(AValue: TVertLayoutStyle);
    procedure SetRecordCount(AValue: Integer);
    procedure SetRecordHeaderHeight(AValue: Integer);
    procedure SetRecordIndex(AValue: Integer);
    { 룩업 행 — 저장값(코드)과 화면에 보이는 명칭 사이를 오간다. 대응표에 없으면 받은 글 그대로다. }
    function  LookupDisplayOf(ARow: TVertGridRow; const ACode: string): string;
    function  LookupCodeOf(ARow: TVertGridRow; const AEditor: IGridInplaceEditor; const AText: string): string;
    { 현재 행을 보이는 행 가운데 ADelta 만큼 옮긴다(범주 줄은 건너뛴다). }
    procedure MoveCurrentRow(ADelta: Integer);
    procedure SetRecordWidth(AValue: Integer);
    procedure SetRow(AValue: Integer);
    procedure SetRows(AValue: TVertGridRows);
    procedure SetShowCategories(AValue: Boolean);
    procedure SetShowRecordHeader(AValue: Boolean);
  protected
    { 폼 파일에 행을 적는가 }
    function  IsRowsStored: Boolean; virtual;
    { 이 행의 셀을 여는 편집기에 줄 것. 데이터 그리드는 필드의 범위를 더한다 }
    function  EditContext(ARow: Integer): TInplaceEditContext; virtual;
    /// <summary>디자인 중 그 점의 행.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>96DPI 논리값을 현재 DPI 로 스케일한다.</summary>
    /// <param name="AValue">96DPI 기준 값.</param>
    /// <returns>디바이스 픽셀 값.</returns>
    function  Scaled96(AValue: Integer): Integer;
    /// <summary>좌측 고정 열 너비(디바이스 픽셀).</summary>
    function  ScaledHeaderWidth: Integer;
    /// <summary>값 열 하나의 너비(디바이스 픽셀).</summary>
    function  ScaledRecordWidth: Integer;
    /// <summary>레코드 헤더 높이(디바이스 픽셀). 표시하지 않으면 0.</summary>
    function  ScaledRecordHeaderHeight: Integer;
    /// <summary>값 영역이 시작하는 Y(레코드 헤더 아래).</summary>
    function  ContentTop: Integer;

    /// <summary>표시 줄 목록을 다시 만든다(숨김 행 반영).</summary>
    procedure RebuildVisible; virtual;
    /// <summary>표시 줄 목록을 무효화한다 — 다음 접근에서 다시 만들어진다.</summary>
    procedure InvalidateVisible;
    /// <summary>표시 줄 목록이 유효함을 보장한다.</summary>
    procedure EnsureVisible;
    /// <summary>화면에 보이는 순서로 몇 줄인지.</summary>
    function  VisibleRowCount: Integer;
    /// <summary>표시 순서 <paramref name="AIndex"/> 번째 줄의 행 객체. 없으면 nil.</summary>
    /// <param name="AIndex">0-based 표시 순서.</param>
    function  VisibleRow(AIndex: Integer): TVertGridRow;
    /// <summary>표시 순서 <paramref name="AIndex"/> 번째 줄의 높이(디바이스 픽셀).</summary>
    /// <param name="AIndex">0-based 표시 순서.</param>
    function  VisibleRowHeight(AIndex: Integer): Integer;
    /// <summary>표시 순서 <paramref name="AIndex"/> 번째 줄의 상단 Y(스크롤 반영).</summary>
    /// <param name="AIndex">0-based 표시 순서.</param>
    function  VisibleRowTop(AIndex: Integer): Integer;
    /// <summary>Y 좌표에 있는 표시 줄 번호. 없으면 -1.</summary>
    /// <param name="AY">컨트롤 좌표 Y.</param>
    function  VisibleRowAt(AY: Integer): Integer;
    /// <summary>행 컬렉션 인덱스로 행을 얻는다. 범위를 벗어나면 nil.</summary>
    /// <param name="AIndex">0-based 행 인덱스.</param>
    function  RowAt(AIndex: Integer): TVertGridRow;
    /// <summary>표시 순서 <paramref name="AIndex"/> 번째 줄이 범주 줄인지.</summary>
    /// <param name="AIndex">0-based 표시 순서.</param>
    function  IsCategoryRow(AIndex: Integer): Boolean;
    /// <summary>표시 순서 <paramref name="AIndex"/> 번째 범주 줄의 이름. 범주 줄이 아니면 빈 문자열.</summary>
    /// <param name="AIndex">0-based 표시 순서.</param>
    function  CategoryNameAt(AIndex: Integer): string;
    /// <summary>범주 줄의 접기 글리프 영역.</summary>
    /// <param name="ARect">범주 줄 전체 영역.</param>
    function  CategoryGlyphRect(const ARect: TRect): TRect;
    /// <summary>X 좌표에 있는 레코드 열 번호. 고정 열이거나 없으면 -1.</summary>
    /// <param name="AX">컨트롤 좌표 X.</param>
    function  RecordAt(AX: Integer): Integer;
    /// <summary>레코드 열의 좌측 X(가로 스크롤 반영).</summary>
    /// <param name="ARecord">0-based 레코드 열.</param>
    function  RecordLeft(ARecord: Integer): Integer;
    /// <summary>실제로 그릴 값 열 개수 — 단일 모드면 1.</summary>
    function  EffectiveRecordCount: Integer;
    /// <summary>셀 하나의 영역. 그릴 수 없으면 빈 사각형.</summary>
    /// <param name="ARow">0-based 행 인덱스(표시 순서가 아니다).</param>
    /// <param name="ARecord">0-based 레코드 열.</param>
    function  CellRect(ARow, ARecord: Integer): TRect;

    /// <summary>셀 텍스트를 얻는다. 파생 클래스가 소스에서 읽도록 재정의한다.</summary>
    /// <param name="ARow">0-based 행 인덱스.</param>
    /// <param name="ARecord">0-based 레코드 열.</param>
    function  GetCellText(ARow, ARecord: Integer): string; virtual;
    /// <summary>칸이 보이는 필드의 값을 읽는다.</summary>
    /// <param name="ARow">0-based 행 인덱스.</param>
    /// <param name="ARecord">0-based 레코드 열.</param>
    /// <param name="AValue">읽은 값.</param>
    /// <returns>False 면(기본) 칸의 글이 곧 값이다.</returns>
    function  ReadCellValue(ARow, ARecord: Integer; out AValue: TGridCellValue): Boolean; virtual;
    /// <summary>칸의 글에 이미 입혀진 서식. 데이터 그리드는 필드의 <c>DisplayFormat</c>.</summary>
    /// <param name="ARow">0-based 행 인덱스.</param>
    function  ShownFormat(ARow: Integer): string; virtual;
    /// <summary>화면에 그리는 글: 룩업은 명칭으로, 수와 날짜는 행의 <c>DisplayFormat</c> 으로.</summary>
    /// <param name="ARow">0-based 행 인덱스.</param>
    /// <param name="ARecord">0-based 레코드 열.</param>
    function  GetDisplayText(ARow, ARecord: Integer): string;
    /// <summary>복사하거나 파일에 쓸 글: 수와 날짜의 필드는 서식 없는 값, 그 밖은 칸의 글.</summary>
    /// <param name="ARow">0-based 행 인덱스.</param>
    /// <param name="ARecord">0-based 레코드 열.</param>
    /// <param name="ADecimalPoint">소수점.</param>
    function  GetValueText(ARow, ARecord: Integer; ADecimalPoint: Char = '.'): string;
    /// <summary>셀 텍스트를 쓴다. 파생 클래스가 소스에 반영하도록 재정의한다.</summary>
    /// <param name="ARow">0-based 행 인덱스.</param>
    /// <param name="ARecord">0-based 레코드 열.</param>
    /// <param name="AText">쓸 값.</param>
    procedure SetCellText(ARow, ARecord: Integer; const AText: string); virtual;
    /// <summary>레코드 열의 캡션.</summary>
    /// <param name="ARecord">0-based 레코드 열.</param>
    function  GetRecordCaption(ARecord: Integer): string; virtual;
    /// <summary>스크롤 컨트롤에 내용 크기를 알린다.</summary>
    procedure UpdateContentSize;

    procedure PaintCategoryRow(AIndex: Integer; const ARect: TRect); virtual;
    procedure PaintCaptionCell(ARow: TVertGridRow; const ARect: TRect); virtual;
    procedure PaintValueCell(ARow: TVertGridRow; ARowIndex, ARecord: Integer;
      const ARect: TRect); virtual;
    procedure PaintRecordHeader; virtual;
    procedure PaintVisibleRow(AIndex, AY, AHeight: Integer); virtual;

    { IAccessibleControl — 셀 하나가 요소 하나다. 다른 D2D 컨트롤 ~73종과 같은 규약을 따른다. }
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIAPatterns: TUIAPatterns; virtual;
    function  UIAEnabled: Boolean; virtual;
    procedure UIAInvoke; virtual;
    function  UIAToggleState: TUIAToggle; virtual;
    procedure UIAToggle; virtual;
    function  UIAReadOnly: Boolean; virtual;
    procedure UIASetValue(const AValue: string); virtual;
    function  UIAElements: TUIAElements; virtual;
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); virtual;
    function  UIASelected: Boolean; virtual;
    procedure UIASelectSelf; virtual;
    procedure UIAElementToggle(const AId: Integer); virtual;
    function  UIARange: TUIARange; virtual;
    procedure UIARangeSetValue(const AValue: Double); virtual;
    function  UIAExpanded: Boolean; virtual;
    procedure UIAExpandSelf(const AExpand: Boolean); virtual;
    /// <summary>
    ///   행·레코드를 요소 Id 하나로 엮는다.
    /// </summary>
    /// <remarks>
    ///   주의: 한쪽만 쓰면 열이 여럿일 때 <b>RuntimeId 가 충돌</b>해 스크린리더가 서로 다른 셀을
    ///   같은 요소로 본다. 범주 줄은 레코드가 없으므로 <c>ARecord</c> 에 -1 을 준다.
    /// </remarks>
    /// <param name="AVisibleIndex">0-based 표시 순서.</param>
    /// <param name="ARecord">0-based 레코드 열. 범주 줄이면 -1.</param>
    /// <returns>요소 Id.</returns>
    function  CellElementId(AVisibleIndex, ARecord: Integer): Integer;

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DblClick; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function  ScrollViewportRect: TRect; override;
    function  ArrowKeysMoveSelection: Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Resize; override;
    procedure Scrolled; override;
    function  TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean; override;
  public
    function  HoldsTyped: Boolean; override;
    procedure KeepBackTyped(AOn: Boolean); override;
    procedure DropTyped; override;
    { 편집기의 글이 열 때와 다른가 }
    function  EditorChanged: Boolean;
    { 레코드를 취소했다 — 고치던 칸도 버린다 }
    procedure RecordCancelled;
    /// <summary>고치던 칸을 확정한다. False 면 치던 것이 값이 되지 않아 편집기가 남았다.</summary>
    function  FinishEdit: Boolean; override;
    /// <summary><see cref="Vcl.Base.Controls.TControl.InputUnread"/> 참조.</summary>
    function InputUnread(out AReason: string): Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   지정한 셀의 편집을 시작한다.
    /// </summary>
    /// <param name="ARow">0-based 행 인덱스.</param>
    /// <param name="ARecord">0-based 레코드 열.</param>
    /// <returns>편집기가 떴으면 True. 읽기전용이거나 편집기가 없으면 False.</returns>
    function  BeginEdit(ARow, ARecord: Integer): Boolean;
    /// <summary>
    ///   편집을 끝낸다.
    /// </summary>
    /// <param name="AAccept">True 면 편집기의 값을 셀에 반영한다.</param>
    procedure EndEdit(AAccept: Boolean);
    /// <summary>행이 지워지려 한다 — 그 행의 값을 함께 빼고 편집 중이면 거둔다. 행 컬렉션이 부른다.</summary>
    /// <param name="ARow">지워질 행의 인덱스.</param>
    procedure RowRemoving(ARow: Integer);
    /// <summary>행의 자리가 바뀔 때 행 번호가 열쇠인 값과 현재 행을 함께 맞춘다. 행이 부른다.</summary>
    /// <param name="AFrom">바뀌기 전 인덱스.</param>
    /// <param name="ATo">바뀐 뒤 인덱스.</param>
    procedure RowMoved(AFrom, ATo: Integer);
    /// <summary>
    ///   지금 고른 셀 값 하나를 클립보드에 담습니다. <c>Ctrl+C</c> 와 같습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 형제(<c>TGrid</c>·<c>TListView</c>·<c>TTreeList</c>)에는 모두 있는데
    ///   이 컨트롤에만 없어서 <b>값 하나도 복사할 수 없었다</b>.
    ///   <para>표 전체를 담으려면 <see cref="CopyAllToClipboard"/>.</para>
    /// </remarks>
    procedure CopyToClipboard;
    // IEditTarget — 복사만.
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
    /// <summary>이 형식으로 내보낼 수 있는가(IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>파일로 내보낸다(IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    /// <summary>
    ///   표 전체를 탭 구분 텍스트로 클립보드에 담습니다(엑셀에 그대로 붙습니다).
    /// </summary>
    /// <remarks>
    ///   첫 열은 행 제목이고, 그다음 열이 레코드다(<c>vlsMultiRecord</c> 면 여러 개).
    ///   주의: <b>접힌 분류의 행과 숨긴 행은 담지 않는다</b> — 화면에 없는 값이 붙어 나오면
    ///   무엇을 복사한 것인지 알 수 없다.
    ///   <para>주의: 분류 머리글 줄은 담지 않는다 — 값이 없는 줄이라 표를 어긋나게 만든다.</para>
    /// </remarks>
    procedure CopyAllToClipboard;
    /// <summary>
    ///   지금 보이는 표를 파일로 내보냅니다. 담기는 범위는
    ///   <see cref="CopyAllToClipboard"/> 와 같습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>축이 뒤집혀 있으므로 "무엇이 열인가"를 정해야 한다</b> — 여기서는
    ///   <b>행 제목이 첫 열</b>이고 레코드가 그 뒤의 열이다. 화면과 같은 모양이라
    ///   내보낸 파일을 보고 무엇을 뽑았는지 바로 알 수 있다.
    ///   <para>형식은 등록된 이름을 쓴다(csv·tsv·html·json·markdown·sql·xlsx).</para>
    ///   주의: <c>'sql'</c> 은 연결을 모르므로 ANSI 기본값(<c>"</c> 인용, 역슬래시 그대로, BLOB 은 <c>X'..'</c>)으로 낸다.
    ///   MySQL·MariaDB 로 넣을 파일이면 <c>BackslashEscape</c> 를 켠 옵션으로 <c>TDataExport</c> 를 직접 부른다 —
    ///   그대로 넣으면 <c>\</c> 로 끝나는 값이 닫는 따옴표를 먹는다.
    /// </remarks>
    /// <param name="AFormat">형식 이름.</param>
    /// <param name="AFileName">저장할 파일 경로.</param>
    procedure ExportTo(const AFormat, AFileName: string);
    /// <summary>지금 보이는 표를 CSV 로 내보냅니다.</summary>
    procedure ExportToCSV(const AFileName: string);
    /// <summary>지금 보이는 표를 HTML 표로 내보냅니다.</summary>
    procedure ExportToHtml(const AFileName: string);
    /// <summary>지금 보이는 표를 엑셀(.xlsx) 한 장으로 내보냅니다.</summary>
    procedure ExportToXlsx(const AFileName: string);
    /// <summary>지금 편집 중인지.</summary>
    function  IsEditing: Boolean;

    /// <summary>범주가 접혀 있는지.</summary>
    /// <param name="ACategory">범주 이름(대소문자 무시).</param>
    /// <returns>접혀 있으면 True.</returns>
    function  IsCategoryCollapsed(const ACategory: string): Boolean;
    /// <summary>툴바와 기본 메뉴에 내놓는 명령 목록을 채운다(<c>ICommandProvider</c>).</summary>
    procedure ListCommands(AList: TControlCommands);
    /// <summary><c>DefaultPopupMenu</c>.</summary>
    function  ShowsDefaultMenu: Boolean;
    /// <summary>범주를 접거나 편다.</summary>
    /// <param name="ACategory">범주 이름(대소문자 무시).</param>
    /// <param name="AValue">True 면 접는다.</param>
    procedure SetCategoryCollapsed(const ACategory: string; AValue: Boolean);

    /// <summary>수동 모드의 셀 값. 가상 모드에서는 이벤트가 답한다.</summary>
    property Cells[ARow, ARecord: Integer]: string read GetCells write SetCells;
    /// <summary>선택된 행(행 컬렉션 인덱스). 없으면 -1.</summary>
    property Row: Integer read FRow write SetRow;
    /// <summary>선택된 레코드 열. 단일 모드면 항상 0.</summary>
    property RecordIndex: Integer read FRecordIndex write SetRecordIndex;
  published
    /// <summary>셀 값을 내부 배열에서 읽을지, 이벤트로 물어볼지.</summary>
    property DataMode: TVertDataMode read FDataMode write FDataMode default vdmManual;
    /// <summary>행 기본 높이(96DPI 논리값).</summary>
    property DefaultRowHeight: Integer read FDefaultRowHeight write SetDefaultRowHeight default 24;
    /// <summary>좌측 고정 열의 너비(96DPI 논리값).</summary>
    property HeaderWidth: Integer read FHeaderWidth write SetHeaderWidth default 120;
    /// <summary>값 열을 하나만 둘지, 레코드마다 둘지.</summary>
    property LayoutStyle: TVertLayoutStyle read FLayoutStyle write SetLayoutStyle default vlsSingleRecord;

    /// <summary>오른쪽 클릭에 기본 메뉴(복사·펼치기·내보내기)를 띄운다. <c>PopupMenu</c> 를 걸면 그 메뉴가 뜨고, 그 메뉴의 <c>DefaultItems</c> 를
    ///   바꾸면 기본 항목도 함께 뜬다. (기본: True)</summary>
    property DefaultPopupMenu: Boolean read FDefaultPopupMenu write FDefaultPopupMenu default True;
    /// <summary>값 열 개수(다중 모드에서만 의미가 있다).</summary>
    property RecordCount: Integer read FRecordCount write SetRecordCount default 1;
    /// <summary>레코드 헤더의 높이(96DPI 논리값).</summary>
    property RecordHeaderHeight: Integer read FRecordHeaderHeight write SetRecordHeaderHeight default 24;
    /// <summary>전체 편집 금지. 개별 행은 <c>TVertGridRow.ReadOnly</c> 로 막는다.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    /// <summary>값 열 하나의 너비(96DPI 논리값).</summary>
    property RecordWidth: Integer read FRecordWidth write SetRecordWidth default 120;
    /// <summary>행 정의 컬렉션.</summary>
    property Rows: TVertGridRows read FRows write SetRows stored IsRowsStored;
    /// <summary><c>Category</c> 가 채워진 행들을 범주 줄로 묶어 접을 수 있게 할지.</summary>
    property ShowCategories: Boolean read FShowCategories write SetShowCategories default True;
    /// <summary>레코드 열 캡션 줄을 표시할지.</summary>
    property ShowRecordHeader: Boolean read FShowRecordHeader write SetShowRecordHeader default True;

    /// <summary>가상 모드에서 셀 텍스트를 물어본다.</summary>
    property OnGetCellText: TGetVertCellTextEvent read FOnGetCellText write FOnGetCellText;
    /// <summary>레코드 열의 캡션을 물어본다.</summary>
    property OnGetRecordCaption: TGetRecordCaptionEvent read FOnGetRecordCaption write FOnGetRecordCaption;
    /// <summary>가상 모드에서 편집 결과를 알린다.</summary>
    property OnSetCellText: TSetVertCellTextEvent read FOnSetCellText write FOnSetCellText;
  end;

  /// <summary>행이 필드, 열이 레코드인 그리드.</summary>
  [ComponentPlatforms(pfidWindows)]
  TVerticalGrid = class(TCustomVerticalGrid)
  published
    property Align;
    property AlternateRows;
    property Anchors;
    property Color;
    property Enabled;
    property Font;
    property ParentFont;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop default True;
    property Visible;

    property OnClick;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.StdActns,
  Vcl.VerticalGridActions,
  System.Lang,
  System.Decimals,
  Vcl.GridFilterBuilder,   { TryParseFilterDate }
  Vcl.Clipbrd,          { CopyToClipboard }
  Data.Export.Types,       { IExportSource }
  Data.Export.Manager,     { TDataExport — 형식 이름으로 내보내기 }
  Data.Export.AllFormats,  { 그 형식들을 등록한다 }
  Vcl.Edit,
  { 편집기 5종의 구상 타입은 여기서만 필요하다 — interface 는 IGridInplaceEditor 만 안다.
    Vcl.GridEditors 의 interface 가 Vcl.Grid 를 use 하므로 이쪽은 implementation 에 둔다. }
  Vcl.GridEditors;
{$ENDREGION}

const
  { 96DPI 기준 논리 메트릭. 사용 시점에 Scaled96 으로 스케일한다. }
  TEXT_PAD_96 = 4;
  GLYPH_SIZE_96 = 14;

{$REGION 'TVertGridRow'}

constructor TVertGridRow.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FAlignment := taLeftJustify;
  FColumnType := ctText;
  FEditorKind := ekText;
  FHeight := 0;
  FIncrement := 1;
  FLookupList := TStringList.Create;
  FLimits.Reset;
  FPickList := TStringList.Create;
  FVisible := True;
end;

destructor TVertGridRow.Destroy;
begin
  FreeAndNil(FLookupList);
  FreeAndNil(FPickList);

  inherited;
end;

procedure TVertGridRow.Assign(ASource: TPersistent);
begin
  if ASource is TVertGridRow then
  begin
    var LSrc := TVertGridRow(ASource);

    FAlignment := LSrc.FAlignment;
    FCategory := LSrc.FCategory;
    FColumnType := LSrc.FColumnType;
    FDataField := LSrc.FDataField;
    FDisplayFormat := LSrc.FDisplayFormat;
    FEditMask := LSrc.FEditMask;
    FEditorKind := LSrc.FEditorKind;
    FHeight := LSrc.FHeight;
    FIncrement := LSrc.FIncrement;
    FLookupList.Assign(LSrc.FLookupList);
    FLimits := LSrc.FLimits;
    FPickList.Assign(LSrc.FPickList);
    FReadOnly := LSrc.FReadOnly;
    FTitle := LSrc.FTitle;
    FVisible := LSrc.FVisible;

    Changed(False);

    Exit;
  end;

  inherited;
end;

function TVertGridRow.GetDisplayName: string;
begin
  if FTitle <> '' then
  begin
    Exit(FTitle);
  end;

  Result := inherited GetDisplayName;
end;

function TVertGridRow.ToEditContext: TInplaceEditContext;
begin
  Result := Default(TInplaceEditContext);

  Result.Alignment := FAlignment;
  Result.ColumnType := FColumnType;
  Result.DisplayFormat := FDisplayFormat;
  Result.EditMask := FEditMask;
  Result.EditorKind := FEditorKind;
  Result.Increment := FIncrement;
  Result.LookupList := FLookupList;
  FLimits.PutInto(Result);
  Result.PickList := FPickList;
end;

function TVertGridRow.GetMaxValue: Double;
begin
  Result := FLimits.Max;
end;

function TVertGridRow.GetMinValue: Double;
begin
  Result := FLimits.Min;
end;

function TVertGridRow.IsMaxValueStored: Boolean;
begin
  Result := FLimits.MaxGiven;
end;

function TVertGridRow.IsMinValueStored: Boolean;
begin
  Result := FLimits.MinGiven;
end;

procedure TVertGridRow.SetMaxValue(AValue: Double);
begin
  FLimits.Max := AValue;
end;

procedure TVertGridRow.SetMinValue(AValue: Double);
begin
  FLimits.Min := AValue;
end;

procedure TVertGridRow.SetCategory(const AValue: string);
begin
  if FCategory = AValue then
  begin
    Exit;
  end;

  FCategory := AValue;
  Changed(True);
end;

procedure TVertGridRow.SetHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeight = AValue then
  begin
    Exit;
  end;

  FHeight := AValue;
  Changed(True);
end;

procedure TVertGridRow.SetLookupList(AValue: TStrings);
begin
  FLookupList.Assign(AValue);
  Changed(False);
end;

procedure TVertGridRow.SetPickList(AValue: TStrings);
begin
  FPickList.Assign(AValue);
  Changed(False);
end;

procedure TVertGridRow.SetDisplayFormat(const AValue: string);
begin
  if FDisplayFormat = AValue then
  begin
    Exit;
  end;

  FDisplayFormat := AValue;
  Changed(False);
end;

procedure TVertGridRow.SetTitle(const AValue: string);
begin
  if FTitle = AValue then
  begin
    Exit;
  end;

  FTitle := AValue;
  Changed(False);
end;

procedure TVertGridRow.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then
  begin
    Exit;
  end;

  FVisible := AValue;
  Changed(True);
end;

{$ENDREGION}

{$REGION 'TVertGridRows'}

constructor TVertGridRows.Create(AOwner: TCustomVerticalGrid);
begin
  inherited Create(AOwner, TVertGridRow);
end;

function TVertGridRows.Add: TVertGridRow;
begin
  Result := TVertGridRow(inherited Add);
end;

function TVertGridRows.AddRow(const ATitle: string; const ADataField: string): TVertGridRow;
begin
  Result := Add;
  Result.Title := ATitle;
  Result.DataField := ADataField;
end;

function TVertGridRows.GetItem(AIndex: Integer): TVertGridRow;
begin
  Result := TVertGridRow(inherited Items[AIndex]);
end;

procedure TVertGridRows.SetItem(AIndex: Integer; AValue: TVertGridRow);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TVertGridRow.SetIndex(AValue: Integer);
begin
  { 주의: 수동 모드의 값은 행 번호를 열쇠로 든다. 행의 자리를 바꾸면(Index 대입, Insert) 통지가 오지 않아 값이
    옛 번호에 남고, 제목과 값이 어긋난다 — 자리가 실제로 바뀌었으면 값도 같이 옮긴다. }
  var LOld := Index;

  inherited;

  if (Index <> LOld) and (Collection <> nil) and (Collection.Owner is TCustomVerticalGrid) then
  begin
    TCustomVerticalGrid(Collection.Owner).RowMoved(LOld, Index);
  end;
end;

procedure TVertGridRows.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  { 주의: 수동 모드의 값은 <b>행 번호</b>를 열쇠로 든 배열에 있다. 행이 빠질 때 그 칸을 함께 빼지 않으면
    남은 행들이 한 칸씩 밀린 값을 보이고, 행을 비우고 다른 대상의 행을 다시 넣으면 앞 대상의 값이 보인다.
    컬렉션에서 빠지는 것은 어느 길이든 cnExtracting 을 지난다(그때 번호는 아직 유효하다). }
  if (AAction = cnExtracting) and (Owner is TCustomVerticalGrid) then
  begin
    TCustomVerticalGrid(Owner).RowRemoving(AItem.Index);
  end;

  inherited;
end;

procedure TVertGridRows.Update(AItem: TCollectionItem);
begin
  inherited;

  if Owner is TCustomVerticalGrid then
  begin
    var LGrid := TCustomVerticalGrid(Owner);

    { 행이 하나라도 바뀌면 표시 목록과 내용 크기가 함께 흔들린다 — 셋을 늘 같이 한다. }
    LGrid.InvalidateVisible;
    LGrid.UpdateContentSize;
    LGrid.Invalidate;
  end;
end;

{$ENDREGION}

{$REGION 'TCustomVerticalGrid'}

function TCustomVerticalGrid.IsRowsStored: Boolean;
begin
  Result := Rows.Count > 0;
end;

constructor TCustomVerticalGrid.Create(AOwner: TComponent);
begin
  inherited;
  FDefaultPopupMenu := True;

  FCategoryNames := TStringList.Create;
  FCollapsed := TStringList.Create;
  FCollapsed.CaseSensitive := False;
  FDataMode := vdmManual;
  FDefaultRowHeight := 24;
  FHeaderWidth := 120;
  FLayoutStyle := vlsSingleRecord;
  FRecordCount := 1;
  FRecordHeaderHeight := 24;
  FRecordIndex := 0;
  FRecordWidth := 120;
  FRow := -1;
  FRows := TVertGridRows.Create(Self);
  FShowCategories := True;
  FShowRecordHeader := True;
  FEditRow := -1;
  FEditRecord := -1;

  TabStop := True;
  Width := 300;
  Height := 200;

  { 주의: 기본값이 sbvVertical 이라 그냥 두면 <b>가로 스크롤바가 아예 그려지지 않는다</b>.
    세로 그리드는 레코드가 늘수록 가로로 번지는 것이 본질이라 양축을 모두 켠다
    (Vcl.HexViewer·Vcl.ListView 와 같은 처리). 실제 표시 여부는 내용이 뷰포트를 넘는지로
    컨트롤러가 판단하므로, 단일 모드에서 가로바가 헛되이 나오지는 않는다. }
  ScrollBarVisible := sbvBoth;

  CreateInplaceEditors;
end;

destructor TCustomVerticalGrid.Destroy;
begin
  { 편집기는 Owner=Self 라 VCL 이 해제한다 — 인터페이스 참조만 먼저 놓아, 해제된
    컨트롤을 가리키는 참조가 남지 않게 한다. }
  FActiveEditor := nil;
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    FInplaceEditors[LKind] := nil;
  end;

  FreeAndNil(FRows);
  FreeAndNil(FCollapsed);
  FreeAndNil(FCategoryNames);

  inherited;
end;

function TCustomVerticalGrid.CellElementId(AVisibleIndex, ARecord: Integer): Integer;
begin
  { 레코드 열이 65535 를 넘으면 화면에 그릴 수도 없는 규모다 — 하위 16비트로 충분하다.
    범주 줄(-1)은 $FFFF 로 접혀 행 요소와 겹치지 않는다. }
  Result := (AVisibleIndex + 1) shl 16 or (ARecord and $FFFF);
end;

function TCustomVerticalGrid.UIARole: TUIARole;
begin
  Result := urTable;
end;

function TCustomVerticalGrid.UIAName: string;
begin
  Result := Name;
end;

function TCustomVerticalGrid.UIAValue: string;
begin
  Result := '';
end;

function TCustomVerticalGrid.UIAPatterns: TUIAPatterns;
begin
  Result := [upGrid];
end;

function TCustomVerticalGrid.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomVerticalGrid.UIAInvoke;
begin
end;

function TCustomVerticalGrid.UIAToggleState: TUIAToggle;
begin
  Result := utIndeterminate;
end;

procedure TCustomVerticalGrid.UIAToggle;
begin
end;

function TCustomVerticalGrid.UIAReadOnly: Boolean;
begin
  Result := FReadOnly;
end;

procedure TCustomVerticalGrid.UIASetValue(const AValue: string);
begin
end;

function TCustomVerticalGrid.UIAElements: TUIAElements;
begin
  Result := nil;

  var LCount := VisibleRowCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LRecords := EffectiveRecordCount;

  for var I := 0 to LCount - 1 do
  begin
    var LTop := VisibleRowTop(I);
    var LHeight := VisibleRowHeight(I);

    { 범주 줄은 값이 없는 한 덩어리다 — 접기 상태를 ExpandCollapse 로 노출한다. }
    if IsCategoryRow(I) then
    begin
      var LCategory := Default(TUIAElement);
      LCategory.Id := CellElementId(I, -1);
      LCategory.Role := urGroup;
      LCategory.Name := CategoryNameAt(I);
      LCategory.Bounds := Rect(0, LTop, ClientWidth, LTop + LHeight);
      LCategory.Row := I;
      LCategory.Col := -1;
      LCategory.Enabled := Enabled;   // 주의: 제로필 False 방지 — 명시 설정 필수
      LCategory.ParentId := -1;       // 주의: 기본 0 은 "0번 요소가 부모" 로 오해석된다
      LCategory.Expandable := True;
      LCategory.Expanded := not IsCategoryCollapsed(CategoryNameAt(I));
      LCategory.Patterns := [upExpandCollapse];

      Result := Result + [LCategory];

      Continue;
    end;

    var LRow := VisibleRow(I);
    if LRow = nil then
    begin
      Continue;
    end;

    for var J := 0 to LRecords - 1 do
    begin
      var LLeft := RecordLeft(J);

      var LElement := Default(TUIAElement);
      LElement.Id := CellElementId(I, J);
      LElement.Role := urCell;

      { 주의: 이름은 "행 캡션 · 레코드 캡션" — 열이 여럿이면 행 이름만으로는 어느 셀인지 알 수 없다. }
      var LCaption := GetRecordCaption(J);
      if LCaption <> '' then
      begin
        LElement.Name := LRow.Title + ' · ' + LCaption;
      end
      else
      begin
        LElement.Name := LRow.Title;
      end;

      LElement.Value := GetDisplayText(FVisibleRows[I], J);
      LElement.Bounds := Rect(LLeft, LTop, LLeft + ScaledRecordWidth, LTop + LHeight);
      LElement.Row := I;
      LElement.Col := J;
      LElement.Selected := (FRow = FVisibleRows[I]) and (FRecordIndex = J);
      LElement.Focused := LElement.Selected and Focused;
      LElement.Enabled := Enabled;
      LElement.ParentId := -1;
      LElement.Editable := not FReadOnly and not LRow.ReadOnly and
        (FInplaceEditors[LRow.EditorKind] <> nil);
      LElement.Patterns := [upSelectionItem, upValue];

      Result := Result + [LElement];
    end;
  end;
end;

procedure TCustomVerticalGrid.UIAElementInvoke(const AId: Integer);
begin
  UIAElementSelect(AId);
end;

procedure TCustomVerticalGrid.UIAElementSelect(const AId: Integer);
begin
  var LVisibleIndex := (AId shr 16) - 1;
  if (LVisibleIndex < 0) or (LVisibleIndex >= VisibleRowCount) then
  begin
    Exit;
  end;

  if IsCategoryRow(LVisibleIndex) then
  begin
    Exit;
  end;

  Row := FVisibleRows[LVisibleIndex];
  RecordIndex := SmallInt(AId and $FFFF);
end;

procedure TCustomVerticalGrid.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  var LVisibleIndex := (AId shr 16) - 1;
  if not IsCategoryRow(LVisibleIndex) then
  begin
    Exit;
  end;

  SetCategoryCollapsed(CategoryNameAt(LVisibleIndex), not AExpand);
end;

function TCustomVerticalGrid.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCustomVerticalGrid.UIASelectSelf;
begin
end;

procedure TCustomVerticalGrid.UIAElementToggle(const AId: Integer);
begin
end;

function TCustomVerticalGrid.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCustomVerticalGrid.UIARangeSetValue(const AValue: Double);
begin
end;

function TCustomVerticalGrid.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCustomVerticalGrid.UIAExpandSelf(const AExpand: Boolean);
begin
end;

procedure TCustomVerticalGrid.CreateInplaceEditors;

  procedure Wire(AEditor: TCustomEdit);
  begin
    { 주의: Parent 를 가장 먼저 준다 — 이후 설정과 SetFocus 가 윈도우 핸들을 요구한다. }
    AEditor.Parent := Self;
    AEditor.Visible := False;
    AEditor.Standalone := False;      // 테두리 없음 + 사각 + 좁은 패딩(embedded)
    AEditor.ShowClearButton := False; // 셀에서 X 버튼 숨김
    AEditor.OnExit := EditorExit;
    AEditor.OnKeyDown := EditorKeyDown;
  end;

begin
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    FInplaceEditors[LKind] := nil;
  end;

  var LText := TGridTextEdit.Create(Self);
  Wire(LText);
  FInplaceEditors[ekText] := LText;

  var LSpin := TGridSpinInplaceEdit.Create(Self);
  Wire(LSpin);
  FInplaceEditors[ekSpin] := LSpin;

  var LCombo := TGridComboInplaceEdit.Create(Self);
  Wire(LCombo);
  LCombo.SelectionOnly := False;
  LCombo.AutoFilter := False;   // 기존값으로 자동 필터링되면 전체 목록을 못 본다
  FInplaceEditors[ekCombo] := LCombo;

  var LDrop := TGridComboInplaceEdit.Create(Self);
  Wire(LDrop);
  LDrop.SelectionOnly := True;
  LDrop.AutoFilter := False;    // 선택 전용에서 일치 항목만 남으면 변경이 불가능해진다
  FInplaceEditors[ekDropDown] := LDrop;

  var LDate := TGridDateInplaceEdit.Create(Self);
  LDate.Parent := Self;
  LDate.Visible := False;
  LDate.ShowBorder := False;
  LDate.ShowSpinButtons := False;
  LDate.OnExit := EditorExit;
  LDate.OnKeyDown := EditorKeyDown;
  FInplaceEditors[ekDate] := LDate;

  var LMemo := TGridMemoInplaceEdit.Create(Self);
  LMemo.Parent := Self;
  LMemo.Visible := False;
  LMemo.OnExit := EditorExit;
  LMemo.OnKeyDown := EditorKeyDown;
  FInplaceEditors[ekMemo] := LMemo;

  { 주의: 디자인 화면에서는 Visible = False 여도 컨트롤이 보인다(VCL 은 csNoDesignVisible 이 없으면 숨김을 무시한다) —
    칸 편집기는 셀을 편집할 때만 쓰는 부품이라 폼 디자이너에 빈 상자·▾ 로 드러나지 않게 한다. }
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    if Assigned(FInplaceEditors[LKind]) and ((FInplaceEditors[LKind] as TObject) is TControl) then
    begin
      var LCtl := TControl(FInplaceEditors[LKind] as TObject);
      LCtl.ControlStyle := LCtl.ControlStyle + [csNoDesignVisible];
    end;
  end;
end;

procedure TCustomVerticalGrid.EditorExit(ASender: TObject);
begin
  if IsEditing then
  begin
    EndEdit(True);
  end;
end;

function TCustomVerticalGrid.TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean;
begin
  { 편집기가 Enter·Esc 를 스스로 받지 않는 종류(날짜·체크)도 다른 칸처럼 확정·취소다 — 폼의 단추보다 먼저. }
  Result := False;
  if not IsEditing or FActiveEditor.IsModalActive then
  begin
    Exit;
  end;

  var LEditor := FActiveEditor as TObject;
  if (LEditor is Vcl.Base.Controls.TControl) and Vcl.Base.Controls.TControl(LEditor).HoldsControl(AFrom) then
  begin
    var LKey := AKey;
    EditorKeyDown(AFrom, LKey, AShift);
    Result := LKey = 0;
  end;
end;

function TCustomVerticalGrid.FinishEditor: Boolean;
begin
  var LEditor := FActiveEditor as TObject;
  Result := not (LEditor is Vcl.Base.Controls.TControl) or Vcl.Base.Controls.TControl(LEditor).FinishEdit;
end;

function TCustomVerticalGrid.InputUnread(out AReason: string): Boolean;
begin
  Result := IsEditing and not FActiveEditor.IsModalActive and not FinishEdit;
  AReason := if Result then SLangDef('grid.edit.invalid', '값이 올바르지 않습니다') else '';
end;

function TCustomVerticalGrid.HoldsTyped: Boolean;
begin
  Result := IsEditing and not (csDestroying in ComponentState);
end;

function TCustomVerticalGrid.EditorChanged: Boolean;
begin
  Result := IsEditing;
  if Result then
  begin
    var LAccepted := True;
    var LText := FActiveEditor.GetValue(LAccepted);
    Result := not LAccepted or (LText <> FEditInitial);
  end;
end;

procedure TCustomVerticalGrid.RecordCancelled;
begin
  if HoldsTyped and not FActiveEditor.IsModalActive then
  begin
    EndEdit(False);
  end;
end;

procedure TCustomVerticalGrid.KeepBackTyped(AOn: Boolean);
begin
  FTypedKeptBack := AOn;
end;

procedure TCustomVerticalGrid.DropTyped;
begin
  if HoldsTyped then
  begin
    EndEdit(False);
  end;
end;

function TCustomVerticalGrid.FinishEdit: Boolean;
begin
  if IsEditing and not FActiveEditor.IsModalActive then
  begin
    if not FinishEditor then
    begin
      Exit(False);
    end;

    var LStays := Vcl.Base.Controls.FinishingInPlace;
    FEditorStays := LStays;
    EndEdit(True);
    if IsEditing and (not LStays or EditorChanged) then
    begin
      Exit(False);
    end;
  end;

  Result := inherited FinishEdit;
end;

procedure TCustomVerticalGrid.EditorKeyDown(ASender: TObject; var AKey: Word;
  AShift: TShiftState);
begin
  case AKey of
    VK_RETURN:
    begin
      AKey := 0;
      { 치던 것이 값이 되지 않으면(연도를 두 자리만 친 날짜) 닫지 않는다 }
      if FinishEditor then
      begin
        EndEdit(True);
      end;
    end;

    VK_ESCAPE:
    begin
      AKey := 0;
      EndEdit(False);
    end;
  end;
end;

function TCustomVerticalGrid.IsEditing: Boolean;
begin
  Result := FActiveEditor <> nil;
end;

function TCustomVerticalGrid.EditContext(ARow: Integer): TInplaceEditContext;
begin
  Result := RowAt(ARow).ToEditContext;
end;

function TCustomVerticalGrid.BeginEdit(ARow, ARecord: Integer): Boolean;
begin
  Result := False;
  if FReadOnly then
  begin
    Exit;
  end;

  if IsEditing then
  begin
    EndEdit(True);
    if IsEditing then
    begin
      Exit;
    end;
  end;

  var LRow := RowAt(ARow);
  if (LRow = nil) or LRow.ReadOnly then
  begin
    Exit;
  end;

  { 표시 전용 종류는 편집기가 없다 — 여기서 걸러야 UI 가 "열릴 것처럼" 굴지 않는다. }
  var LEditor := FInplaceEditors[LRow.EditorKind];
  if LEditor = nil then
  begin
    Exit;
  end;

  var LRect := CellRect(ARow, ARecord);
  if LRect.IsEmpty then
  begin
    Exit;
  end;

  FActiveEditor := LEditor;
  FEditRow := ARow;
  FEditRecord := ARecord;

  // 룩업 행은 저장값(코드)이 아니라 명칭으로 편집한다 — 목록에도 명칭이 뜬다.
  FActiveEditor.Activate(LRect, EditContext(ARow), LookupDisplayOf(LRow, GetCellText(ARow, ARecord)));
  var LAccepted := False;
  FEditInitial := FActiveEditor.GetValue(LAccepted);
  FActiveEditor.PostActivate;

  Result := True;
end;

{ 세로 그리드의 내보내기 소스 — 만들 때 <b>보이는 행만</b> 훑어 담아 둔다.
  주의: 엔진을 붙들지 않으므로 내보내는 도중 사용자가 접거나 레코드를 옮겨도 결과가 흔들리지
  않는다(그리드의 내보내기 소스와 같은 규칙). }
type
  TVertGridExportSource = class(TInterfacedObject, IExportSource)
  private
    FColNames: TArray<string>;
    FRows: TArray<TArray<string>>;
    FCursor: Integer;
  public
    { AShown: 화면에 보이는 글로(읽을 문서). False 면 값으로 }
    constructor Create(AGrid: TCustomVerticalGrid; AShown: Boolean);
    function  ColumnCount: Integer;
    function  ColumnName(AIndex: Integer): string;
    function  ColumnType(AIndex: Integer): TExportColType;
    function  MoveNext: Boolean;
    function  Value(AIndex: Integer): string;
    function  IsNull(AIndex: Integer): Boolean;
    procedure Reset;
  end;

constructor TVertGridExportSource.Create(AGrid: TCustomVerticalGrid; AShown: Boolean);
begin
  inherited Create;

  FCursor := -1;

  var LRecCount := AGrid.EffectiveRecordCount;
  FColNames := ['']; { 첫 열 = 행 제목 }
  for var R := 0 to LRecCount - 1 do
  begin
    FColNames := FColNames + [AGrid.GetRecordCaption(R)];
  end;

  { 주의: FVisibleRows 는 strict private 이라 같은 유닛에서도 못 본다 — 공개 접근자를 쓴다. }
  for var I := 0 to AGrid.VisibleRowCount - 1 do
  begin
    if AGrid.IsCategoryRow(I) then
    begin
      Continue;
    end;

    var LRow := AGrid.VisibleRow(I);
    if not Assigned(LRow) then
    begin
      Continue;
    end;

    var LRowIndex := LRow.Index;
    var LLine: TArray<string> := [LRow.Title];
    for var R := 0 to LRecCount - 1 do
    begin
      LLine := LLine + [if AShown then AGrid.GetDisplayText(LRowIndex, R) else AGrid.GetValueText(LRowIndex, R)];
    end;

    FRows := FRows + [LLine];
  end;
end;

function TVertGridExportSource.ColumnCount: Integer;
begin
  Result := Length(FColNames);
end;

function TVertGridExportSource.ColumnName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex <= High(FColNames)) then
  begin
    Result := FColNames[AIndex];
  end
  else
  begin
    Result := '';
  end;
end;

function TVertGridExportSource.ColumnType(AIndex: Integer): TExportColType;
begin
  { 값이 행마다 다른 뜻이라(한 열에 금액·날짜·글자가 섞인다) 타입을 단정하지 않는다. }
  Result := ectText;
end;

function TVertGridExportSource.MoveNext: Boolean;
begin
  Inc(FCursor);
  Result := FCursor <= High(FRows);
end;

function TVertGridExportSource.Value(AIndex: Integer): string;
begin
  Result := '';
  if (FCursor < 0) or (FCursor > High(FRows)) then
  begin
    Exit;
  end;

  if (AIndex >= 0) and (AIndex <= High(FRows[FCursor])) then
  begin
    Result := FRows[FCursor][AIndex];
  end;
end;

function TVertGridExportSource.IsNull(AIndex: Integer): Boolean;
begin
  Result := Value(AIndex) = '';
end;

procedure TVertGridExportSource.Reset;
begin
  FCursor := -1;
end;

procedure TCustomVerticalGrid.ExportTo(const AFormat, AFileName: string);
begin
  TDataExport.ExportFile(TVertGridExportSource.Create(Self, SameText(AFormat, 'html')), AFormat, AFileName,
    TExportOptions.Default);
end;

procedure TCustomVerticalGrid.ExportToCSV(const AFileName: string);
begin
  ExportTo('csv', AFileName);
end;

procedure TCustomVerticalGrid.ExportToHtml(const AFileName: string);
begin
  ExportTo('html', AFileName);
end;

procedure TCustomVerticalGrid.ExportToXlsx(const AFileName: string);
begin
  ExportTo('xlsx', AFileName);
end;

procedure TCustomVerticalGrid.CopyToClipboard;
begin
  if (FRow < 0) or (FRow >= FRows.Count) then
  begin
    Exit;
  end;

  Clipboard.AsText := GetValueText(FRow, FRecordIndex, FormatSettings.DecimalSeparator);
end;

procedure TCustomVerticalGrid.CopyAllToClipboard;
begin
  var LSB := TStringBuilder.Create;
  try
    var LRecCount := EffectiveRecordCount;

    { 머리글 줄 — 첫 칸은 비우고(행 제목 열) 레코드 이름을 늘어놓는다. }
    if FLayoutStyle = vlsMultiRecord then
    begin
      for var R := 0 to LRecCount - 1 do
      begin
        LSB.Append(#9);
        LSB.Append(GetRecordCaption(R));
      end;

      LSB.AppendLine;
    end;

    for var I := 0 to High(FVisibleRows) do
    begin
      { 주의: 분류 머리글 줄은 값이 없다 — 담으면 표가 어긋난다. }
      if IsCategoryRow(I) then
      begin
        Continue;
      end;

      var LRowIndex := FVisibleRows[I];
      if (LRowIndex < 0) or (LRowIndex >= FRows.Count) then
      begin
        Continue;
      end;

      LSB.Append(FRows[LRowIndex].Title);

      for var R := 0 to LRecCount - 1 do
      begin
        LSB.Append(#9);
        LSB.Append(GetValueText(LRowIndex, R, FormatSettings.DecimalSeparator));
      end;

      LSB.AppendLine;
    end;

    Clipboard.AsText := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TCustomVerticalGrid.RowRemoving(ARow: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 편집 중인 행 번호가 낡는다 — 받아들이지 않고 닫는다.
  if FEditRow >= 0 then
  begin
    EndEdit(False);
  end;

  if (ARow >= 0) and (ARow <= High(FValues)) then
  begin
    Delete(FValues, ARow, 1);
  end;

  // 현재 행 번호도 따라간다 — 그대로 두면 선택이 아래 행으로 옮겨 간 것처럼 보인다.
  if FRow = ARow then
  begin
    FRow := -1;
  end
  else
  if FRow > ARow then
  begin
    Dec(FRow);
  end;
end;

procedure TCustomVerticalGrid.RowMoved(AFrom, ATo: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 편집 중인 행 번호가 낡는다 — 받아들이지 않고 닫는다.
  if FEditRow >= 0 then
  begin
    EndEdit(False);
  end;

  var LNeeded := Max(AFrom, ATo) + 1;
  if Length(FValues) < LNeeded then
  begin
    SetLength(FValues, LNeeded);
  end;

  var LMoved := FValues[AFrom];
  Delete(FValues, AFrom, 1);
  Insert(LMoved, FValues, ATo);

  // 현재 행도 같은 규칙으로 따라간다.
  if FRow = AFrom then
  begin
    FRow := ATo;
  end
  else
  if (AFrom < FRow) and (FRow <= ATo) then
  begin
    Dec(FRow);
  end
  else
  if (ATo <= FRow) and (FRow < AFrom) then
  begin
    Inc(FRow);
  end;

  InvalidateVisible;
  Invalidate;
end;

function TCustomVerticalGrid.LookupDisplayOf(ARow: TVertGridRow; const ACode: string): string;
begin
  Result := ACode;

  if (ARow = nil) or (ARow.LookupList.Count = 0) then
  begin
    Exit;
  end;

  var LIndex := ARow.LookupList.IndexOfName(ACode);
  if LIndex >= 0 then
  begin
    Result := ARow.LookupList.ValueFromIndex[LIndex];
  end;
end;

function TCustomVerticalGrid.LookupCodeOf(ARow: TVertGridRow; const AEditor: IGridInplaceEditor;
  const AText: string): string;
begin
  Result := AText;

  if (ARow = nil) or (ARow.LookupList.Count = 0) then
  begin
    Exit;
  end;

  { 주의: 편집기 목록에는 명칭이 실린다 — 고른 명칭을 코드로 되돌려 저장한다. 명칭이 같은 코드가 둘일 수 있어
    목록에서 고른 자리를 먼저 본다(목록은 대응표의 차례 그대로다). 대응표에 없는 글은 그대로 저장한다. }
  var LList := ARow.LookupList;
  var LPicked := -1;
  var LEditorObject := AEditor as TObject;
  if LEditorObject is TGridComboInplaceEdit then
  begin
    LPicked := TGridComboInplaceEdit(LEditorObject).ItemIndex;
  end;

  if (LPicked >= 0) and (LPicked < LList.Count) and (LList.ValueFromIndex[LPicked] = AText) then
  begin
    Exit(LList.Names[LPicked]);
  end;

  for var I := 0 to LList.Count - 1 do
  begin
    if SameText(LList.ValueFromIndex[I], AText) then
    begin
      Exit(LList.Names[I]);
    end;
  end;
end;

procedure TCustomVerticalGrid.CloseEdit;
begin
  { 셀이 자리를 옮긴다: 넣을 수 없는 것이 남았어도 닫는다 }
  if IsEditing then
  begin
    EndEdit(True);
    EndEdit(False);
  end;
end;

procedure TCustomVerticalGrid.EndEdit(AAccept: Boolean);
begin
  var LStays := FEditorStays;
  FEditorStays := False;
  if (FActiveEditor = nil) or (AAccept and FTypedKeptBack) then
  begin
    FEditEnded := FEditEnded or (FActiveEditor = nil);
    Exit;
  end;

  FEditEnded := False;

  var LEditor := FActiveEditor;
  var LRow := FEditRow;
  var LRecord := FEditRecord;

  { 주의: 상태를 먼저 비운다 — SetCellText 가 통지를 돌리며 EditorExit 로 다시 들어올 수 있다. }
  FActiveEditor := nil;
  FEditRow := -1;
  FEditRecord := -1;

  { 편집기가 까닭을 대며 값을 내놓지 않으면 열어 둔다 — 닫으면 친 것이 말없이 사라지고 옛 값이 남는다 }
  var LAccepted := False;
  var LText := '';
  if AAccept then
  begin
    LText := LEditor.GetValue(LAccepted);
    var LState: IErrorState;
    if not LAccepted and not (csDestroying in ComponentState) and Supports(LEditor, IErrorState, LState) and
      (LState.GetErrorText <> '') then
    begin
      FActiveEditor := LEditor;
      FEditRow := LRow;
      FEditRecord := LRecord;

      var LObject := LEditor as TObject;
      if (LObject is TWinControl) and TWinControl(LObject).CanFocus and not TWinControl(LObject).Focused then
      begin
        TWinControl(LObject).SetFocus;
      end;

      Exit;
    end;
  end;

  var LWritten := False;
  try
    if AAccept then
    begin
      if LAccepted then
      begin
        var LRowItem := RowAt(LRow);
        var LCode := LookupCodeOf(LRowItem, LEditor, LText);
        { 손대지 않고 닫은 편집은 아무것도 쓰지 않는다(그리드와 같다) — 새 행의 칸을 지나가기만 해도 NULL 을 넣은
          것이 되어 데이터베이스의 기본값이 들어가지 못한다. 룩업은 명칭이 같은 다른 코드를 골랐을 수 있다. }
        if (LText <> FEditInitial) or (LRowItem <> nil) and (LRowItem.LookupList.Count > 0) and (LCode <> GetCellText(LRow, LRecord)) then
        begin
          SetCellText(LRow, LRecord, LCode);
        end;

        LWritten := True;
      end;
    end;
  finally
    { 제자리에서 확정했거나 받지 않았다: 치던 칸은 그대로다 }
    if LStays and not FEditEnded and (FActiveEditor = nil) and not (csDestroying in ComponentState) then
    begin
      FActiveEditor := LEditor;
      FEditRow := LRow;
      FEditRecord := LRecord;
      if LWritten then
      begin
        FEditInitial := LText;
      end;
    end
    else
    if FActiveEditor <> LEditor then
    begin
      LEditor.Deactivate;
    end;
  end;

  Invalidate;
end;

function TCustomVerticalGrid.Scaled96(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, FCurrentPPI, 96);
end;

function TCustomVerticalGrid.ScaledHeaderWidth: Integer;
begin
  Result := Scaled96(FHeaderWidth);
end;

function TCustomVerticalGrid.ScaledRecordWidth: Integer;
begin
  Result := Scaled96(FRecordWidth);
end;

function TCustomVerticalGrid.ScaledRecordHeaderHeight: Integer;
begin
  if not FShowRecordHeader then
  begin
    Exit(0);
  end;

  Result := Scaled96(FRecordHeaderHeight);
end;

function TCustomVerticalGrid.ContentTop: Integer;
begin
  Result := ScaledRecordHeaderHeight;
end;

procedure TCustomVerticalGrid.RebuildVisible;
begin
  FVisibleRows := nil;
  FCategoryNames.Clear;

  var LCurrent := '';
  for var I := 0 to FRows.Count - 1 do
  begin
    var LRow := FRows[I];
    if not LRow.Visible then
    begin
      Continue;
    end;

    var LGrouped := FShowCategories and (LRow.Category <> '');

    { 범주가 바뀌는 지점마다 범주 줄을 하나 끼운다. 표시 목록의 음수 원소가 그것이고,
      -(순번+1) 로 담아 FCategoryNames 를 가리킨다. }
    if LGrouped and not SameText(LRow.Category, LCurrent) then
    begin
      LCurrent := LRow.Category;
      FCategoryNames.Add(LCurrent);
      FVisibleRows := FVisibleRows + [-FCategoryNames.Count];
    end;

    if LGrouped and IsCategoryCollapsed(LRow.Category) then
    begin
      Continue;
    end;

    FVisibleRows := FVisibleRows + [I];
  end;

  FVisibleValid := True;
end;

function TCustomVerticalGrid.IsCategoryRow(AIndex: Integer): Boolean;
begin
  EnsureVisible;

  Result := (AIndex >= 0) and (AIndex <= High(FVisibleRows)) and (FVisibleRows[AIndex] < 0);
end;

function TCustomVerticalGrid.CategoryNameAt(AIndex: Integer): string;
begin
  Result := '';
  if not IsCategoryRow(AIndex) then
  begin
    Exit;
  end;

  var LPos := -FVisibleRows[AIndex] - 1;
  if (LPos < 0) or (LPos >= FCategoryNames.Count) then
  begin
    Exit;
  end;

  Result := FCategoryNames[LPos];
end;

function TCustomVerticalGrid.IsCategoryCollapsed(const ACategory: string): Boolean;
begin
  Result := FCollapsed.IndexOf(ACategory) >= 0;
end;

procedure TCustomVerticalGrid.SetCategoryCollapsed(const ACategory: string; AValue: Boolean);
begin
  if ACategory = '' then
  begin
    Exit;
  end;

  var LIndex := FCollapsed.IndexOf(ACategory);
  if AValue = (LIndex >= 0) then
  begin
    Exit;
  end;

  { 주의: 접으면 편집 중인 행이 화면에서 사라질 수 있다 — 편집기가 허공에 떠 있다가
    보이지 않는 셀에 쓴다. 스크롤 경로와 같은 규칙으로 확정하고 닫는다. }
  CloseEdit;

  if AValue then
  begin
    FCollapsed.Add(ACategory);
  end
  else
  begin
    FCollapsed.Delete(LIndex);
  end;

  { 주의: 셋을 늘 같이 한다 — 표시 목록만 다시 만들고 내용 크기를 두면 접었는데도
    스크롤 범위가 그대로 남는다. }
  InvalidateVisible;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.InvalidateVisible;
begin
  FVisibleValid := False;
end;

procedure TCustomVerticalGrid.EnsureVisible;
begin
  if not FVisibleValid then
  begin
    RebuildVisible;
  end;
end;

function TCustomVerticalGrid.VisibleRowCount: Integer;
begin
  EnsureVisible;

  Result := Length(FVisibleRows);
end;

function TCustomVerticalGrid.VisibleRow(AIndex: Integer): TVertGridRow;
begin
  EnsureVisible;

  if (AIndex < 0) or (AIndex > High(FVisibleRows)) then
  begin
    Exit(nil);
  end;

  Result := RowAt(FVisibleRows[AIndex]);
end;

function TCustomVerticalGrid.VisibleRowHeight(AIndex: Integer): Integer;
begin
  { 범주 줄은 행 객체가 없다 — 기본 높이를 쓴다. 0 을 돌려주면 줄이 겹쳐 그려진다. }
  if IsCategoryRow(AIndex) then
  begin
    Exit(Scaled96(FDefaultRowHeight));
  end;

  var LRow := VisibleRow(AIndex);
  if LRow = nil then
  begin
    Exit(0);
  end;

  var LLogical := LRow.Height;
  if LLogical <= 0 then
  begin
    LLogical := FDefaultRowHeight;
  end;

  Result := Scaled96(LLogical);
end;

function TCustomVerticalGrid.VisibleRowTop(AIndex: Integer): Integer;
begin
  Result := ContentTop - ScrollTop;

  for var I := 0 to AIndex - 1 do
  begin
    Result := Result + VisibleRowHeight(I);
  end;
end;

function TCustomVerticalGrid.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  var LIndex := VisibleRowAt(AY);
  if LIndex >= 0 then
  begin
    Result := VisibleRow(LIndex);
  end;
end;

function TCustomVerticalGrid.VisibleRowAt(AY: Integer): Integer;
begin
  Result := -1;
  if AY < ContentTop then
  begin
    Exit;
  end;

  var LTop := ContentTop - ScrollTop;
  for var I := 0 to VisibleRowCount - 1 do
  begin
    var LHeight := VisibleRowHeight(I);
    if (AY >= LTop) and (AY < LTop + LHeight) then
    begin
      Exit(I);
    end;

    LTop := LTop + LHeight;
    if LTop > AY then
    begin
      Exit;
    end;
  end;
end;

function TCustomVerticalGrid.RowAt(AIndex: Integer): TVertGridRow;
begin
  if (AIndex < 0) or (AIndex >= FRows.Count) then
  begin
    Exit(nil);
  end;

  Result := FRows[AIndex];
end;

function TCustomVerticalGrid.EffectiveRecordCount: Integer;
begin
  if FLayoutStyle = vlsSingleRecord then
  begin
    Exit(1);
  end;

  Result := Max(0, FRecordCount);
end;

function TCustomVerticalGrid.RecordLeft(ARecord: Integer): Integer;
begin
  { 주의: 고정 열은 가로 스크롤에서 빠진다 — 값 열만 밀린다. }
  Result := ScaledHeaderWidth + ARecord * ScaledRecordWidth - ScrollLeft;
end;

function TCustomVerticalGrid.RecordAt(AX: Integer): Integer;
begin
  Result := -1;
  if AX < ScaledHeaderWidth then
  begin
    Exit;
  end;

  var LWidth := ScaledRecordWidth;
  if LWidth <= 0 then
  begin
    Exit;
  end;

  var LIndex := (AX - ScaledHeaderWidth + ScrollLeft) div LWidth;
  if (LIndex < 0) or (LIndex >= EffectiveRecordCount) then
  begin
    Exit;
  end;

  Result := LIndex;
end;

function TCustomVerticalGrid.CellRect(ARow, ARecord: Integer): TRect;
begin
  Result := TRect.Empty;

  EnsureVisible;

  { 행 인덱스를 표시 순서로 되짚는다 — 숨은 행은 화면에 자리가 없다. }
  var LVisibleIndex := -1;
  for var I := 0 to High(FVisibleRows) do
  begin
    if FVisibleRows[I] = ARow then
    begin
      LVisibleIndex := I;

      Break;
    end;
  end;

  if LVisibleIndex < 0 then
  begin
    Exit;
  end;

  if (ARecord < 0) or (ARecord >= EffectiveRecordCount) then
  begin
    Exit;
  end;

  var LTop := VisibleRowTop(LVisibleIndex);
  var LLeft := RecordLeft(ARecord);

  Result := Rect(LLeft, LTop, LLeft + ScaledRecordWidth, LTop + VisibleRowHeight(LVisibleIndex));
end;

function TCustomVerticalGrid.GetCellText(ARow, ARecord: Integer): string;
begin
  Result := '';

  if FDataMode = vdmVirtual then
  begin
    if Assigned(FOnGetCellText) then
    begin
      FOnGetCellText(Self, ARow, ARecord, Result);
    end;

    Exit;
  end;

  if (ARow < 0) or (ARow > High(FValues)) then
  begin
    Exit;
  end;

  if (ARecord < 0) or (ARecord > High(FValues[ARow])) then
  begin
    Exit;
  end;

  Result := FValues[ARow][ARecord];
end;

function TCustomVerticalGrid.ReadCellValue(ARow, ARecord: Integer; out AValue: TGridCellValue): Boolean;
begin
  AValue := Default(TGridCellValue);
  Result := False;
end;

function TCustomVerticalGrid.ShownFormat(ARow: Integer): string;
begin
  Result := '';
end;

function TCustomVerticalGrid.GetValueText(ARow, ARecord: Integer; ADecimalPoint: Char): string;
begin
  var LValue: TGridCellValue;
  Result := if ReadCellValue(ARow, ARecord, LValue) then LValue.PlainText(ADecimalPoint) else GetCellText(ARow, ARecord);
end;

function TCustomVerticalGrid.GetDisplayText(ARow, ARecord: Integer): string;
begin
  Result := GetCellText(ARow, ARecord);
  var LRow := RowAt(ARow);
  if (LRow = nil) or (Result = '') then
  begin
    Exit;
  end;

  { 룩업이 서식보다 먼저다 — 명칭에는 서식을 입힐 것이 없다 }
  if LRow.LookupList.Count > 0 then
  begin
    Exit(LookupDisplayOf(LRow, Result));
  end;

  var LFormat := LRow.DisplayFormat;
  if (LFormat = '') or not (LRow.ColumnType in [ctNumber, ctDate]) or (ShownFormat(ARow) = LFormat) then
  begin
    Exit;
  end;

  var LValue: TGridCellValue;
  if ReadCellValue(ARow, ARecord, LValue) then
  begin
    if (LValue.Kind = gvkDate) = (LRow.ColumnType = ctDate) then
    begin
      Result := LValue.Format(LFormat);
    end;

    Exit;
  end;

  var LNumber: TDecimal;
  var LDate: TDateTime;
  if (LRow.ColumnType = ctNumber) and TryReadNumber(Result, LNumber) then
  begin
    Result := LNumber.Format(LFormat);
  end
  else
  if (LRow.ColumnType = ctDate) and TryParseFilterDate(Result, LDate) then
  begin
    Result := FormatDateTime(LFormat, LDate);
  end;
end;

procedure TCustomVerticalGrid.SetCellText(ARow, ARecord: Integer; const AText: string);
begin
  if FDataMode = vdmVirtual then
  begin
    { 주의: 가상 모드에도 범위를 검사한다 — 여기서 넘기는 인덱스는 <b>앱 코드</b>가 그대로 받는다.
      편집 도중 RecordCount 가 줄거나 행이 빠지면 EndEdit 가 없는 자리를 가리킬 수 있는데,
      그때 없는 인덱스를 콜백에 넘기면 앱이 배열 밖을 짚는다(우리 쪽에서 막는 것이 맞다). }
    if (ARow >= 0) and (ARow < FRows.Count) and
       (ARecord >= 0) and (ARecord < EffectiveRecordCount) and
       Assigned(FOnSetCellText) then
    begin
      FOnSetCellText(Self, ARow, ARecord, AText);
    end;

    Exit;
  end;

  if (ARow < 0) or (ARecord < 0) then
  begin
    Exit;
  end;

  { 값 배열은 쓰는 시점에 필요한 만큼만 늘린다 — 행·레코드 수가 자주 바뀌므로
    미리 잡아 두면 오히려 어긋난다. }
  if ARow > High(FValues) then
  begin
    SetLength(FValues, ARow + 1);
  end;

  if ARecord > High(FValues[ARow]) then
  begin
    SetLength(FValues[ARow], ARecord + 1);
  end;

  FValues[ARow][ARecord] := AText;
end;

function TCustomVerticalGrid.GetRecordCaption(ARecord: Integer): string;
begin
  Result := '';

  if Assigned(FOnGetRecordCaption) then
  begin
    FOnGetRecordCaption(Self, ARecord, Result);
  end;
end;

function TCustomVerticalGrid.GetCells(ARow, ARecord: Integer): string;
begin
  Result := GetCellText(ARow, ARecord);
end;

procedure TCustomVerticalGrid.SetCells(ARow, ARecord: Integer; const AValue: string);
begin
  SetCellText(ARow, ARecord, AValue);
  Invalidate;
end;

procedure TCustomVerticalGrid.UpdateContentSize;
begin
  var LHeight := 0;
  for var I := 0 to VisibleRowCount - 1 do
  begin
    LHeight := LHeight + VisibleRowHeight(I);
  end;

  { 주의: 가로 내용 크기에 고정 열을 넣지 않는다 — 스크롤되지 않는 폭을 포함시키면
    끝까지 밀었을 때 그 폭만큼 빈 자리가 남는다. }
  SetContentSize(EffectiveRecordCount * ScaledRecordWidth, LHeight);
end;

procedure TCustomVerticalGrid.PaintCaptionCell(ARow: TVertGridRow; const ARect: TRect);
begin
  D2D.FillRect(ARect, ThemeColorOr('grid.header.bg', Theme('bg.secondary')));
  D2D.DrawVLine(ARect.Right - 1, ARect.Top, ARect.Bottom,
    ThemeColorOr('grid.line', Theme('border')));
  D2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1,
    ThemeColorOr('grid.line', Theme('border')));

  var LPad := Scaled96(TEXT_PAD_96);
  D2D.DrawTextRect(Rect(ARect.Left + LPad, ARect.Top, ARect.Right - LPad, ARect.Bottom),
    ARow.Title, taLeftJustify, ThemeColorOr('grid.header.fg', Theme('text')), 1.0, 0);
end;

procedure TCustomVerticalGrid.PaintValueCell(ARow: TVertGridRow; ARowIndex, ARecord: Integer;
  const ARect: TRect);
begin
  var LBg := ThemeColorOr('grid.bg', PlainColor);
  LBg := AlternateRows.ColorFor(ARowIndex, LBg, ThemeColorOr('grid.row.alt.bg', LBg));

  var LIsCurrent := (FRow = FVisibleRows[ARowIndex]) and (ARecord = FRecordIndex);

  D2D.FillRect(ARect, LBg);

  { 현재 칸 강조 — 주의: 포커스가 없으면 죽인다(Windows 표준). 그대로 진하면 키보드가 지금
    어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. 지우지는 않는다.
    바탕을 먼저 깔고 <b>덧칠</b>하는 것은 알파로 흐리게 하기 위해서다 — 포커스가 있을 때는
    알파 1.0 이라 원래 색 그대로다. }
  { 주의: 인플레이스 편집기가 포커스를 가져가면 그리드 자신은 <c>Focused</c> 가 아니다 — 그것을
    빼면 <b>칸을 고치는 동안 강조가 흐려진다</b>. }
  var LHasFocus := Focused or (FActiveEditor <> nil);

  if LIsCurrent then
  begin
    var LSelAlpha: Single := 1.0;
    if not LHasFocus then
    begin
      LSelAlpha := 0.45;
    end;

    D2D.FillRect(ARect, ThemeColorOr('grid.selection', Theme('accent')), LSelAlpha);
  end;

  D2D.DrawVLine(ARect.Right - 1, ARect.Top, ARect.Bottom,
    ThemeColorOr('grid.line', Theme('border')));
  D2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1,
    ThemeColorOr('grid.line', Theme('border')));

  var LPad := Scaled96(TEXT_PAD_96);
  D2D.DrawTextRect(Rect(ARect.Left + LPad, ARect.Top, ARect.Right - LPad, ARect.Bottom),
    GetDisplayText(FVisibleRows[ARowIndex], ARecord), ARow.Alignment,
    ThemeColorOr('grid.cell.fg', Theme('text')), 1.0, 0);

  { 키보드 커서 — 화살표가 옮기는 칸을 점선으로 두른다. Focused 일 때만. }
  if LIsCurrent and LHasFocus then
  begin
    D2D.DrawFocusRect(Rect(ARect.Left + 1, ARect.Top + 1, ARect.Right - 2, ARect.Bottom - 2),
      ThemeColorOr('grid.cell.fg', Theme('text')), 0.55);
  end;
end;

procedure TCustomVerticalGrid.PaintRecordHeader;
begin
  var LHeight := ScaledRecordHeaderHeight;
  if LHeight <= 0 then
  begin
    Exit;
  end;

  var LBg := ThemeColorOr('grid.header.bg', Theme('bg.secondary'));
  var LFg := ThemeColorOr('grid.header.fg', Theme('text'));
  var LLine := ThemeColorOr('grid.line', Theme('border'));

  { 좌상단 모서리 — 행 캡션 열과 레코드 헤더가 만나는 빈 칸. }
  D2D.FillRect(Rect(0, 0, ScaledHeaderWidth, LHeight), LBg);

  var LPad := Scaled96(TEXT_PAD_96);
  for var I := 0 to EffectiveRecordCount - 1 do
  begin
    var LLeft := RecordLeft(I);
    if LLeft > ClientWidth then
    begin
      Break;
    end;

    var LRight := LLeft + ScaledRecordWidth;
    if LRight < ScaledHeaderWidth then
    begin
      Continue;
    end;

    D2D.FillRect(Rect(LLeft, 0, LRight, LHeight), LBg);
    D2D.DrawVLine(LRight - 1, 0, LHeight, LLine);
    D2D.DrawTextRect(Rect(LLeft + LPad, 0, LRight - LPad, LHeight),
      GetRecordCaption(I), taCenter, LFg, 1.0, 0);
  end;

  D2D.DrawHLine(0, ClientWidth, LHeight - 1, LLine);
end;

function TCustomVerticalGrid.CategoryGlyphRect(const ARect: TRect): TRect;
begin
  var LPad := Scaled96(TEXT_PAD_96);
  var LSize := Min(ARect.Height - LPad, Scaled96(GLYPH_SIZE_96));
  if LSize < 1 then
  begin
    LSize := 1;
  end;

  var LTop := ARect.Top + (ARect.Height - LSize) div 2;

  Result := Rect(ARect.Left + LPad, LTop, ARect.Left + LPad + LSize, LTop + LSize);
end;

procedure TCustomVerticalGrid.PaintCategoryRow(AIndex: Integer; const ARect: TRect);
begin
  var LName := CategoryNameAt(AIndex);

  D2D.FillRect(ARect, ThemeColorOr('grid.group.bg', Theme('bg.tertiary')));
  D2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1,
    ThemeColorOr('grid.line', Theme('border')));

  var LGlyph := CategoryGlyphRect(ARect);

  { 주의: 글리프는 공용 렌더러로 그린다 — 손으로 그리면 DPI 스케일이 빠지고 다른 컨트롤과
    모양이 갈린다. }
  TGlyphs.DrawExpand(D2D, LGlyph, not IsCategoryCollapsed(LName), False, FCurrentPPI);

  var LPad := Scaled96(TEXT_PAD_96);
  D2D.DrawTextRect(Rect(LGlyph.Right + LPad, ARect.Top, ARect.Right - LPad, ARect.Bottom),
    LName, taLeftJustify, ThemeColorOr('grid.group.fg', Theme('text')), 1.0, 0);
end;

procedure TCustomVerticalGrid.PaintVisibleRow(AIndex, AY, AHeight: Integer);
begin
  { 범주 줄은 폭을 통째로 쓴다 — 값 열로 나누지 않는다. }
  if IsCategoryRow(AIndex) then
  begin
    PaintCategoryRow(AIndex, Rect(0, AY, ClientWidth, AY + AHeight));

    Exit;
  end;

  var LRow := VisibleRow(AIndex);
  if LRow = nil then
  begin
    Exit;
  end;

  for var I := 0 to EffectiveRecordCount - 1 do
  begin
    var LLeft := RecordLeft(I);
    if LLeft > ClientWidth then
    begin
      Break;
    end;

    var LRight := LLeft + ScaledRecordWidth;
    if LRight < ScaledHeaderWidth then
    begin
      Continue;
    end;

    PaintValueCell(LRow, AIndex, I, Rect(LLeft, AY, LRight, AY + AHeight));
  end;

  { 주의: 캡션 셀을 값 셀보다 <b>나중에</b> 그린다 — 가로로 밀린 값이 고정 열 밑으로 들어가야 한다. }
  PaintCaptionCell(LRow, Rect(0, AY, ScaledHeaderWidth, AY + AHeight));
end;

procedure TCustomVerticalGrid.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  EnsureVisible;

  D2D.FillRect(ClientRect, ThemeColorOr('grid.bg', PlainColor));

  var LContentTop := ContentTop;
  D2D.PushClip(Rect(0, LContentTop, ClientWidth, ClientHeight));
  try
    for var I := 0 to VisibleRowCount - 1 do
    begin
      var LTop := VisibleRowTop(I);
      if LTop > ClientHeight then
      begin
        Break;
      end;

      var LHeight := VisibleRowHeight(I);
      if LTop + LHeight >= LContentTop then
      begin
        PaintVisibleRow(I, LTop, LHeight);
      end;
    end;
  finally
    D2D.PopClip;
  end;

  PaintRecordHeader;

  { 주의: 파생이 직접 부르지 않으면 스크롤바가 보이지 않는다. }
  PaintScrollBars(D2D);
end;

procedure TCustomVerticalGrid.DblClick;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 주의: 값 칸을 눌렀을 때만 편집을 연다. 범주 줄·레코드 머리글·스크롤바를 빠르게 두 번 눌러도 두 번 누르기가
    온다 — 자리를 보지 않으면 누른 곳과 무관한 현재 칸의 편집기가 떴다가 확정된다. }
  if FClickedCell then
  begin
    BeginEdit(FRow, FRecordIndex);
  end;
end;

function TCustomVerticalGrid.ScrollViewportRect: TRect;
begin
  { 주의: 굴러가는 것은 값 영역뿐이다 — 왼쪽의 제목 열과 위의 레코드 머리글은 고정이다. 뷰포트를 전체로 두면
    굴릴 수 있는 범위가 그 고정 폭·높이만큼 모자라, 마지막 레코드 열과 마지막 행에 닿지 못한다. }
  Result := ClientRect;
  Result.Left := Min(Result.Right, Result.Left + ScaledHeaderWidth);
  Result.Top := Min(Result.Bottom, Result.Top + ContentTop);
end;

function TCustomVerticalGrid.ArrowKeysMoveSelection: Boolean;
begin
  // 방향키는 현재 칸을 옮긴다 — 스크롤 기반이 먼저 먹으면 키보드로 칸을 고를 수 없다.
  Result := True;
end;

procedure TCustomVerticalGrid.MoveCurrentRow(ADelta: Integer);
begin
  EnsureVisible;

  // 지금 행의 화면 자리. 없으면(-1) 첫 값 행에서 시작한다.
  var LAt := -1;
  for var I := 0 to High(FVisibleRows) do
  begin
    if (not IsCategoryRow(I)) and (FVisibleRows[I] = FRow) then
    begin
      LAt := I;
    end;
  end;

  var LStep := 1;
  if ADelta < 0 then
  begin
    LStep := -1;
  end;

  var LTarget := LAt;
  var LLeft := Abs(ADelta);
  var LCursor := LAt;
  if LAt < 0 then
  begin
    // 선택이 없으면 방향과 무관하게 맨 위의 값 행부터.
    LCursor := -1;
    LStep := 1;
    LLeft := 1;
  end;

  while LLeft > 0 do
  begin
    Inc(LCursor, LStep);
    if (LCursor < 0) or (LCursor > High(FVisibleRows)) then
    begin
      Break;
    end;

    if not IsCategoryRow(LCursor) then
    begin
      LTarget := LCursor;
      Dec(LLeft);
    end;
  end;

  if (LTarget < 0) or (LTarget = LAt) then
  begin
    Exit;
  end;

  Row := FVisibleRows[LTarget];

  // 옮겨 간 행이 보이게 굴린다(값 영역 기준).
  var LTop := VisibleRowTop(LTarget);
  var LBottom := LTop + VisibleRowHeight(LTarget);
  var LViewHeight := ScrollViewportRect.Height;
  if LTop < ScrollTop then
  begin
    ScrollTop := LTop;
  end
  else
  if LBottom > ScrollTop + LViewHeight then
  begin
    ScrollTop := LBottom - LViewHeight;
  end;
end;

procedure TCustomVerticalGrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 앱의 OnKeyDown 이 먼저다(TCustomGrid.KeyDown 과 같다). }
  var LHadFocus := Focused;
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if (Key = 0) or (LHadFocus and not Focused) then
  begin
    Exit;
  end;

  { 편집 중 키는 편집기가 먼저 받는다 — 여기 오는 것은 편집기 밖의 키다. }
  if (Key = Ord('C')) and (ssCtrl in Shift) then
  begin
    { 주의: Ctrl+Shift+C 는 표 전체 — 형제 그리드의 관례(선택 복사 / 전체 복사)와 같다. }
    if ssShift in Shift then
    begin
      CopyAllToClipboard;
    end
    else
    begin
      CopyToClipboard;
    end;

    Key := 0;

    Exit;
  end;

  case Key of
    VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END:
    begin
      case Key of
        VK_UP: MoveCurrentRow(-1);
        VK_DOWN: MoveCurrentRow(1);
        VK_PRIOR: MoveCurrentRow(-10);
        VK_NEXT: MoveCurrentRow(10);
        VK_HOME: MoveCurrentRow(-MaxInt div 2);
        VK_END: MoveCurrentRow(MaxInt div 2);
      end;

      Key := 0;

      Exit;
    end;

    VK_LEFT, VK_RIGHT:
    begin
      if Key = VK_LEFT then
      begin
        RecordIndex := Max(0, FRecordIndex - 1);
      end
      else
      begin
        RecordIndex := Min(EffectiveRecordCount - 1, FRecordIndex + 1);
      end;

      Key := 0;

      Exit;
    end;

    VK_F2:
    begin
      Key := 0;
      BeginEdit(FRow, FRecordIndex);

      Exit;
    end;

    VK_RETURN:
    begin
      Key := 0;
      BeginEdit(FRow, FRecordIndex);
    end;
  end;
end;

procedure TCustomVerticalGrid.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  FClickedCell := False;

  { 스크롤바를 맞은 클릭은 기반 컨트롤이 처리한다 — 여기서 선택까지 바꾸면
    스크롤할 때마다 선택이 튄다. }
  if IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  var LIndex := VisibleRowAt(AY);
  if LIndex < 0 then
  begin
    Exit;
  end;

  if IsCategoryRow(LIndex) then
  begin
    var LName := CategoryNameAt(LIndex);
    SetCategoryCollapsed(LName, not IsCategoryCollapsed(LName));

    Exit;
  end;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  Row := FVisibleRows[LIndex];

  var LRecord := RecordAt(AX);
  if LRecord >= 0 then
  begin
    RecordIndex := LRecord;
    FClickedCell := True;
  end;
end;

procedure TCustomVerticalGrid.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 논리 메트릭은 전부 96DPI 기준으로 보관하고 그릴 때 스케일하므로 여기서 고칠 필드가 없다.
    내용 크기만 새 배율로 다시 계산한다. }
  inherited;

  UpdateContentSize;
end;

procedure TCustomVerticalGrid.Resize;
begin
  inherited;

  UpdateContentSize;
end;

procedure TCustomVerticalGrid.Scrolled;
begin
  inherited;

  { 주의: 스크롤하면 편집기가 셀을 벗어난다. 따라 움직이게 하는 대신 확정하고 닫는다 —
    화면 밖으로 나간 편집기에 계속 타이핑되는 편이 더 나쁘다. }
  CloseEdit;

  Invalidate;
end;

procedure TCustomVerticalGrid.SetDefaultRowHeight(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FDefaultRowHeight = AValue then
  begin
    Exit;
  end;

  FDefaultRowHeight := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetHeaderWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeaderWidth = AValue then
  begin
    Exit;
  end;

  FHeaderWidth := AValue;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetLayoutStyle(AValue: TVertLayoutStyle);
begin
  if FLayoutStyle = AValue then
  begin
    Exit;
  end;

  { 주의: 배치가 통째로 달라진다 — 편집기가 가리키던 자리가 남아 있다는 보장이 없다. }
  CloseEdit;

  FLayoutStyle := AValue;

  { 단일 모드로 돌아오면 선택 열이 범위를 벗어날 수 있다. }
  if (FLayoutStyle = vlsSingleRecord) and (FRecordIndex <> 0) then
  begin
    FRecordIndex := 0;
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRecordCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FRecordCount = AValue then
  begin
    Exit;
  end;

  { 주의: 편집 중이면 버리고 끝낸다 — 줄어든 뒤에는 편집하던 레코드가 없을 수 있고, 그대로
    커밋하면 사라진 자리에 쓴다. 치던 값을 잃는 편이 낫다. }
  EndEdit(False);

  FRecordCount := AValue;

  if FRecordIndex >= EffectiveRecordCount then
  begin
    FRecordIndex := Max(0, EffectiveRecordCount - 1);
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRecordHeaderHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FRecordHeaderHeight = AValue then
  begin
    Exit;
  end;

  FRecordHeaderHeight := AValue;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRecordIndex(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if AValue >= EffectiveRecordCount then
  begin
    AValue := Max(0, EffectiveRecordCount - 1);
  end;

  if FRecordIndex = AValue then
  begin
    Exit;
  end;

  { 주의: 편집 중이면 <b>지금 레코드에</b> 확정하고 닫는다. 이걸 빠뜨리면 편집기가 그대로
    떠 있다가 옮겨간 레코드에 값을 쓴다 — A 에 치던 값이 B 에 저장된다.
    자매 세터(SetRecordCount·스크롤)는 이미 챙기고 있었는데 여기만 빠져 있었다. }
  if IsEditing then
  begin
    EndEdit(True);
    if IsEditing then
    begin
      Exit;
    end;
  end;

  FRecordIndex := AValue;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRecordWidth(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FRecordWidth = AValue then
  begin
    Exit;
  end;

  FRecordWidth := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRow(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if AValue >= FRows.Count then
  begin
    AValue := FRows.Count - 1;
  end;

  if FRow = AValue then
  begin
    Exit;
  end;

  FRow := AValue;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRows(AValue: TVertGridRows);
begin
  FRows.Assign(AValue);
end;

procedure TCustomVerticalGrid.SetShowCategories(AValue: Boolean);
begin
  if FShowCategories = AValue then
  begin
    Exit;
  end;

  FShowCategories := AValue;
  InvalidateVisible;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetShowRecordHeader(AValue: Boolean);
begin
  if FShowRecordHeader = AValue then
  begin
    Exit;
  end;

  FShowRecordHeader := AValue;
  UpdateContentSize;
  Invalidate;
end;

{$ENDREGION}

{$REGION 'TCustomVerticalGrid (복사·내보내기)'}
function TCustomVerticalGrid.CanCut: Boolean;
begin
  Result := False;
end;

function TCustomVerticalGrid.CanCopy: Boolean;
begin
  Result := True;
end;

function TCustomVerticalGrid.CanPaste: Boolean;
begin
  Result := False;
end;

function TCustomVerticalGrid.CanDelete: Boolean;
begin
  Result := False;
end;

function TCustomVerticalGrid.CanSelectAll: Boolean;
begin
  Result := False;
end;

procedure TCustomVerticalGrid.EditCut;
begin
end;

procedure TCustomVerticalGrid.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomVerticalGrid.EditPaste;
begin
end;

procedure TCustomVerticalGrid.EditDelete;
begin
end;

procedure TCustomVerticalGrid.EditSelectAll;
begin
end;

function TCustomVerticalGrid.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := AFormat in [exCsv, exHtml, exXlsx];
end;

procedure TCustomVerticalGrid.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  case AFormat of
    exCsv:
      ExportToCSV(AFileName);
    exHtml:
      ExportToHtml(AFileName);
    exXlsx:
      ExportToXlsx(AFileName);
  end;
end;
{$ENDREGION}

procedure TCustomVerticalGrid.ListCommands(AList: TControlCommands);

  procedure Edit(const AId: string; ACommand: TEditCommand; const AKeys: string);
  begin
    var Action := TEditAction.Create(nil);
    Action.Command := ACommand;
    AList.Add(AId, Action, [cpToolBar, cpMenu], AKeys).HidesWhenOff := ACommand <> ecCopy;
  end;

  procedure Add(const AId: string; ACommand: TVerticalGridCommand; APlaces: TCommandPlaces);
  begin
    var Action := TVerticalGridAction.Create(nil);
    Action.Command := ACommand;
    var Item := AList.Add(AId, Action, APlaces);
    Item.HidesWhenOff := True;
    Item.NeedsUser := ACommand = vgEdit;
  end;

begin
  Add('Edit', vgEdit, [cpMenu]);
  Edit('Copy', ecCopy, 'Ctrl+C');
  Edit('Paste', ecPaste, 'Ctrl+V');
  Add('CopyAll', vgCopyAll, [cpMenu]);
  AList.Line;
  Add('CollapseCategory', vgCollapseCategory, []);
  Add('ExpandAll', vgExpandAll, [cpToolBar, cpMenu]);
  Add('CollapseAll', vgCollapseAll, [cpToolBar, cpMenu]);
  Add('ShowCategories', vgShowCategories, [cpToolBar, cpMenu]);
  AList.Line;
  Add('FirstRecord', vgFirstRecord, []);
  Add('PriorRecord', vgPriorRecord, []);
  Add('NextRecord', vgNextRecord, []);
  Add('LastRecord', vgLastRecord, []);
  AList.AddExport([exCsv, exXlsx, exHtml]);
end;

function TCustomVerticalGrid.ShowsDefaultMenu: Boolean;
begin
  Result := FDefaultPopupMenu;
end;

end.
