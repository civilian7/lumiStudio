/// <summary>
///   <c>TDataSource</c> 바인딩 <b>밴드</b> 그리드. 컬럼을 밴드로 묶으면서 데이터셋을 붙인다.
/// </summary>
/// <remarks>
///   주의: <c>TDBGrid</c> 와 이 클래스는 상속 계보가 갈라져 있다 — 각각 <c>TGrid</c>·
///   <c>TBandGrid</c> 를 상속한다. 단일 상속으로는 DB 배선을 나눠 가질 수 없으므로
///   배선을 <c>TGridDataBinder</c> 로 떼어 두 그리드가 <b>가지고</b> 쓴다.
///   두 클래스의 재정의가 서로 베낀 것처럼 보이는 이유이며, 실제 규칙은 바인더 한 곳에만 있다.
/// </remarks>
unit Vcl.DBGrids;

{ merged (tools\vclport\merge_units.py): SCDbBandGrid, SCDbGrid, SCDbTreeList, SCDbVerticalGrid }


interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Decimals,
  System.SysUtils,
  System.Types,
  Winapi.Windows,
  Vcl.Graphics,
  Vcl.WinControls,
  Data.DB,
  Vcl.BandGrid,
  Vcl.Grid,
  Vcl.GridDataBinder,
  System.Variants,
  System.Generics.Collections,
  Vcl.TreeList,
  System.DataBinding,
  Vcl.VerticalGrid;
{$ENDREGION}

{ ---- SCDbBandGrid ---- }


type
  /// <summary>TDataSource 바인딩 밴드 그리드.</summary>
  /// <remarks>
  ///   주의: <b>헤더 정렬(<c>goSorting</c>)의 함정은 <see cref="TDBGrid"/> 와 같다</b> —
  ///   재정의가 없어 켜면 <b>페치된 버퍼만</b> 문자열로 정렬된다. 정렬은
  ///   <see cref="TCustomGrid.OnSortRows"/> 로 데이터셋에 넘긴다. 예제는 그쪽 문서에.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBBandGrid = class(TBandGrid)
  strict private
    FBinder: TGridDataBinder;
    FOnConfirmSaveRows: TGridConfirmSaveRowsEvent;
    function  GetDataSource: TDataSource;
    function  GetDbOptions: TDBGridOptions;
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbOptions(AValue: TDBGridOptions);
  protected
    procedure TakeGridKey(var Key: Word; Shift: TShiftState); override;
    { dgEditing 을 끈 그리드에서 편집기가 열리면 친 것이 어디에도 들어가지 않는다 }
    function CanEdit: Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Paint; override;
    procedure SetRow(AValue: Integer); override;
    procedure BeforeGiveUp; override;
    function  UIACellEditable(const ARow, ACol: Integer): Boolean; override;
    function  IsRealColumn(ACol: Integer): Boolean; override;
    function  EditContext(ACol: Integer): TInplaceEditContext; override;
    function  RowWriteError(ADataRow: Integer): string; override;
    function  SavesRecords: Boolean; override;
    function  IsAppendRow(ADataRow: Integer): Boolean; override;
    function  WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
      AAsk: Boolean; out AChanged: Integer): Boolean; override;
    function  ColumnValueKind(ACol: Integer): TGridValueKind; override;
    function  ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean; override;
    function  ShownFormat(ACol: Integer): string; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>데이터 배선. 커서 접근 등 세부가 필요할 때 쓴다.</summary>
    property Binder: TGridDataBinder read FBinder;
  published
    /// <summary>바인딩할 TDataSource. 설정 시 데이터셋 레코드가 격자에 표시됩니다.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>data-aware 동작 옵션.</summary>
    property DbOptions: TDBGridOptions read GetDbOptions write SetDbOptions
      default [dgEditing, dgConfirmDelete];
    /// <summary>데이터 배선이 가상 모드로 둔다(<see cref="TGridDataBinder"/>).</summary>
    property DataMode default gdmVirtual;
    /// <summary>붙여넣기, 잘라내기, 머리글의 전체 체크가 둘 이상의 행을 고쳐 저장하기 전에 묻는다. 처리기가 있으면 확인 창 대신 이것에 묻는다.</summary>
    /// <remarks>
    ///   <c>ASave</c> 를 True 로 두면 모든 행을 트랜잭션 하나로 저장하고, 실패하면 모두 되돌린 뒤 <c>EGridRowsNotSaved</c> 를 낸다.
    ///   False(처음 값)면 아무것도 바꾸지 않는다. 처리기가 없으면 사용자의 붙여넣기는 확인 창으로 묻고,
    ///   코드가 부른 <c>PasteFromClipboard</c> 는 저장하지 않고 예외를 낸다.
    /// </remarks>
    property OnConfirmSaveRows: TGridConfirmSaveRowsEvent read FOnConfirmSaveRows write FOnConfirmSaveRows;
  end;


{ ---- SCDbGrid ---- }


type
  /// <summary>data-aware 그리드 동작 옵션. 정의는 <c>Vcl.GridDataBinder</c> 에 있다.</summary>
  TDBGridOption = Vcl.GridDataBinder.TDBGridOption;
  TDBGridOptions = Vcl.GridDataBinder.TDBGridOptions;

  { 델파이의 Vcl.Grids 에 있는 타입 — 처리기의 매개변수라 TDBGrid 와 함께 보이게 한다 }
  TGridDrawState = Vcl.Grid.TGridDrawState;
const
  gdSelected = Vcl.Grid.gdSelected;
  gdFocused = Vcl.Grid.gdFocused;
  gdFixed = Vcl.Grid.gdFixed;
  gdRowSelected = Vcl.Grid.gdRowSelected;
  gdHotTrack = Vcl.Grid.gdHotTrack;
  gdPressed = Vcl.Grid.gdPressed;

type
  TCustomDBGrid = class;
  TColumn = class;

  /// <summary><see cref="TColumn"/> 의 머리글(델파이의 <c>TColumnTitle</c>).</summary>
  TColumnTitle = class(TPersistent)
  strict private
    FColumn: TColumn;
    function  GetCaption: string;
    procedure SetCaption(const AValue: string);
  public
    constructor Create(AColumn: TColumn);
    property Caption: string read GetCaption write SetCaption;
  end;

  /// <summary>
  ///   <see cref="TDBGrid"/> 의 컬럼. 델파이의 이름(<c>Field</c>·<c>FieldName</c>·<c>Title.Caption</c>)으로도 쓸 수 있다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>Grid.Columns[0]</c> 의 타입은 <see cref="TGridColumn"/> 이고 그 <c>Title</c> 은 글이다.
  ///   여기의 <c>Title.Caption</c> 은 이벤트가 준 <c>Column</c> 이나 <c>TColumn(Grid.Columns[0])</c> 에서 쓴다.
  /// </remarks>
  TColumn = class(TGridColumn)
  strict private
    FTitleView: TColumnTitle;
    function  GetField: TField;
    function  GetFieldName: string;
    function  GetTitle: TColumnTitle;
    procedure SetFieldName(const AValue: string);
  public
    destructor Destroy; override;
    /// <summary>이 컬럼이 보이는 필드. 데이터셋이 없거나 그런 필드가 없으면 nil.</summary>
    property Field: TField read GetField;
    /// <summary><c>DataField</c> 의 델파이 이름.</summary>
    property FieldName: string read GetFieldName write SetFieldName;
    /// <summary>머리글. 글은 <c>Title.Caption</c>.</summary>
    property Title: TColumnTitle read GetTitle;
  end;

  TDBGridClickEvent = procedure(Column: TColumn) of object;
  TDrawColumnCellEvent = procedure(Sender: TObject; const Rect: TRect; DataCol: Integer; Column: TColumn;
    State: TGridDrawState) of object;

  /// <summary>TDataSource 바인딩 data-aware 그리드.</summary>
  /// <remarks>
  ///   주의: <b>헤더 정렬(<c>goSorting</c>)을 켜기 전에 읽을 것.</b> 이 클래스는
  ///   <c>SortByColumn</c> 을 재정의하지 <b>않는다</b>. 그래서 그냥 켜면 기반 그리드가
  ///   <b>지금 페치된 버퍼만</b> <c>GetCell</c> 문자열 비교로 정렬한다 — 큰 데이터셋에서는
  ///   <b>전체가 아닌 일부만</b> 정렬된 결과가 나오고, 숫자·날짜 열도 텍스트로 비교된다
  ///   (1, 10, 2, 20, 3 …).
  ///   <para>정렬은 <b>데이터를 들고 있는 쪽</b>이 해야 한다. 기반의
  ///   <see cref="TCustomGrid.OnSortRows"/> 로 통째로 넘기면 그리드는 다시 그리기만 한다 —
  ///   <c>OnSortCompare</c>(쌍 단위)와 달리 그리드가 <c>GetCell</c> 을 한 번도 부르지 않는다.</para>
  ///   <para>주의: 어떤 방법으로 넘길지는 <b>앱이 정한다</b>. 클라이언트 데이터셋이면
  ///   <c>IndexFieldNames</c> 한 줄이면 되고, 서버 질의면 <c>ORDER BY</c> 를 바꿔 다시
  ///   가져와야 한다. 컴포넌트가 어느 한쪽을 고르면 다른 쪽이 막히므로 고르지 않는다.</para>
  /// </remarks>
  /// <example>
  ///   <code>
  ///   grid.Options := grid.Options + [goSorting];
  ///   grid.OnSortRows := GridSortRows;
  ///
  ///   procedure TForm1.GridSortRows(Sender: TObject; const AKeys: TArray&lt;TSortKey&gt;;
  ///     var AMap: TArray&lt;Integer&gt;; var AHandled: Boolean);
  ///   begin
  ///     if Length(AKeys) = 0 then
  ///       Exit;
  ///
  ///     var LField := grid.Columns[AKeys[0].ColIndex].FieldName;
  ///     if AKeys[0].Order = soDescending then
  ///       LField := LField + ':D';
  ///
  ///     ClientDataSet1.IndexFieldNames := LField;
  ///
  ///     { 데이터셋이 순서를 바꿨으므로 그리드는 원래 순서 그대로 그리면 된다. }
  ///     AHandled := True;
  ///   end;
  ///   </code>
  /// </example>
  TCustomDBGrid = class(TGrid)
  strict private
    FBinder: TGridDataBinder;
    FDefaultDrawing: Boolean;
    { 이번 그리기에서 OnDrawColumnCell 이 그릴 칸 }
    FHandledCells: TList<TGridHandledCell>;
    { 처리기가 지금 그리는 칸. Row 가 -1 이면 그리는 중이 아니다 }
    FHandledCell: TGridHandledCell;
    { 그리는 동안의 Canvas 원래 클립(0 = 없음) }
    FCanvasClip: HRGN;
    { 왼쪽 단추로 누른 칸이나 머리글의 컬럼. 놓을 때 클릭인지 정한다 }
    FPressedColumn: TColumn;
    FPressedTitle: Boolean;
    FPressedRow: Integer;
    FPressedAt: TPoint;
    FOnConfirmSaveRows: TGridConfirmSaveRowsEvent;
    FOnCellClick: TDBGridClickEvent;
    FOnDrawColumnCell: TDrawColumnCellEvent;
    FOnTitleClick: TDBGridClickEvent;
    procedure ClipToHandledCell;
    procedure DrawHandledCell;
    { 누른 자리에서 놓았는지 }
    function  ReleasedOnPressed(AX, AY: Integer): Boolean;
    procedure SetDefaultDrawing(AValue: Boolean);
    function  GetDataSource: TDataSource;
    function  GetDbOptions: TDBGridOptions;
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbOptions(AValue: TDBGridOptions);
  protected
    procedure TakeGridKey(var Key: Word; Shift: TShiftState); override;
    { dgEditing 을 끈 그리드에서 편집기가 열리면 친 것이 어디에도 들어가지 않는다 }
    function CanEdit: Boolean; override;
    function  ColumnClass: TGridColumnClass; override;
    procedure CellPressed(ACol, ADataRow: Integer; AOnColumn: Boolean); override;
    procedure HeaderPressed(ACol: Integer); override;
    function  CellPainter(ADataRow: Integer): TGridCellPainter; override;
    procedure QueueHandledCell(const ACell: TGridHandledCell); override;
    procedure PaintHandledCells; override;
    /// <summary>
    ///   클릭·키 입력으로 선택이 바뀐 뒤 데이터셋 커서를 그 행으로 맞춘다.
    /// </summary>
    /// <remarks>
    ///   주의: 기반 그리드는 마우스·키보드 경로에서 <c>FRow</c> 를 <b>직접</b> 대입하므로
    ///   <c>SetRow</c> 오버라이드만으로는 사용자 입력을 잡지 못한다.
    ///   그래서 입력 처리 뒤에 한 번 더 맞춘다.
    /// </remarks>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Paint; override;
    procedure SetRow(AValue: Integer); override;
    procedure BeforeGiveUp; override;
    function  UIACellEditable(const ARow, ACol: Integer): Boolean; override;
    function  IsRealColumn(ACol: Integer): Boolean; override;
    function  EditContext(ACol: Integer): TInplaceEditContext; override;
    function  RowWriteError(ADataRow: Integer): string; override;
    function  SavesRecords: Boolean; override;
    function  IsAppendRow(ADataRow: Integer): Boolean; override;
    function  WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
      AAsk: Boolean; out AChanged: Integer): Boolean; override;
    function  ColumnValueKind(ACol: Integer): TGridValueKind; override;
    function  ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean; override;
    function  ShownFormat(ACol: Integer): string; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>컬럼의 룩업 목록을 데이터셋에서 공급하도록 물립니다.</summary>
    /// <param name="ACol">대상 컬럼 인덱스.</param>
    /// <param name="ADataSource">목록이 들어 있는 데이터셋. nil 이면 룩업을 풉니다.</param>
    /// <param name="AKeyField">저장할 값의 필드명.</param>
    /// <param name="ADisplayField">보여줄 값의 필드명. 비우면 키 필드를 씁니다.</param>
    /// <remarks>
    ///   주의: 프로퍼티가 아니라 메서드인 이유는 룩업 소스가 <b>컬럼마다 다르기</b> 때문이다
    ///   (부서 컬럼은 부서 테이블, 등급 컬럼은 등급 테이블). 그리드에 프로퍼티 하나를 두면
    ///   컬럼 중 하나만 룩업을 쓸 수 있어 쓸모가 없다.
    ///   주의: 명령형 호출이다 — 대상 컬럼에 <c>LookupList</c> 가 이미 채워져 있어도 지우고
    ///   다시 물린다(그러지 않으면 우선순위상 그 목록이 이겨 커서를 영영 읽지 않는다).
    ///   주의: 목록은 처음 필요할 때 한 번만 읽는다 — 데이터셋이라면 <b>Open 한 뒤에</b> 이
    ///   메서드를 부르거나, 나중에 열었다면 <see cref="TCustomGrid.RefreshLookup"/> 을 불러야 한다.
    /// </remarks>
    procedure BindLookup(ACol: Integer; ADataSource: TDataSource;
      const AKeyField: string; const ADisplayField: string = '');

    /// <summary>
    ///   <see cref="OnDrawColumnCell"/> 안에서 칸의 내용을 그리드가 그리게 한다. 바탕은 지금의
    ///   <c>Canvas.Brush</c>, 글은 <c>Canvas.Font</c> 로 그리므로, 색만 바꾸려면 그 둘을 바꾸고 부른다.
    /// </summary>
    /// <param name="Rect">처리기가 받은 칸.</param>
    /// <param name="DataCol">처리기가 받은 컬럼 번호.</param>
    /// <param name="Column">처리기가 받은 컬럼.</param>
    /// <param name="State">처리기가 받은 상태.</param>
    procedure DefaultDrawColumnCell(const Rect: TRect; DataCol: Integer; Column: TColumn; State: TGridDrawState);

    /// <summary>데이터 배선. 커서 접근 등 세부가 필요할 때 쓴다.</summary>
    property Binder: TGridDataBinder read FBinder;
  published
    /// <summary>바인딩할 TDataSource. 설정 시 데이터셋 레코드가 격자에 표시됩니다.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>data-aware 동작 옵션. (상속된 TGrid.Options 렌더링 옵션과 이름 충돌을
    ///   피하기 위해 DbOptions 로 명명.)</summary>
    property DbOptions: TDBGridOptions read GetDbOptions write SetDbOptions
      default [dgEditing, dgConfirmDelete];
    /// <summary>행을 데이터셋에서 읽으므로 기본이 가상 모드다.</summary>
    property DataMode default gdmVirtual;
    /// <summary>
    ///   <see cref="OnDrawColumnCell"/> 앞에 그리드가 칸을 그리는지. <c>False</c> 면 바탕만 칠한다 — 선택
    ///   표시도 처리기의 몫이고, 처리기가 없으면 칸이 비어 보인다.
    /// </summary>
    property DefaultDrawing: Boolean read FDefaultDrawing write SetDefaultDrawing default True;
    /// <summary>
    ///   칸을 클릭했을 때 — 누른 칸에서 단추를 놓았을 때 발생합니다. 데이터셋은 이미 그 행에 있습니다.
    /// </summary>
    /// <remarks>인디케이터·머리글·필터 행·빈자리, 키보드 이동, 끌어서 범위를 고른 것에는 오지 않습니다.</remarks>
    property OnCellClick: TDBGridClickEvent read FOnCellClick write FOnCellClick;
    /// <summary>
    ///   칸을 그릴 때 발생합니다. <c>Canvas</c> 에 그린 것이 그 칸에 나옵니다. 처리기 안에서 필드의 값과
    ///   <c>RecNo</c> 는 그 행의 것입니다.
    /// </summary>
    /// <remarks>
    ///   <c>DefaultDrawing</c> 이 True 면 그리드가 이미 그린 위에 그립니다. 색만 바꾸려면 <c>Canvas.Brush.Color</c>·
    ///   <c>Canvas.Font.Color</c> 를 바꾸고 <see cref="DefaultDrawColumnCell"/> 을 부르십시오.
    ///   주의: 처리기 안에서 데이터셋을 옮기거나 닫으면 안 됩니다. 칸 밖에 그린 것은 잘립니다.
    /// </remarks>
    property OnDrawColumnCell: TDrawColumnCellEvent read FOnDrawColumnCell write FOnDrawColumnCell;
    /// <summary>
    ///   컬럼 머리글을 클릭했을 때 — 누른 머리글에서 단추를 놓았을 때 발생합니다. 정렬 단추를 눌러도 옵니다.
    /// </summary>
    /// <remarks>컬럼을 끌어 옮기거나 폭을 바꾼 것, 필터 단추, 인디케이터 머리글에는 오지 않습니다.</remarks>
    property OnTitleClick: TDBGridClickEvent read FOnTitleClick write FOnTitleClick;
    /// <summary>붙여넣기, 잘라내기, 머리글의 전체 체크가 둘 이상의 행을 고쳐 저장하기 전에 묻는다. 처리기가 있으면 확인 창 대신 이것에 묻는다.</summary>
    /// <remarks>
    ///   <c>ASave</c> 를 True 로 두면 모든 행을 트랜잭션 하나로 저장하고, 실패하면 모두 되돌린 뒤 <c>EGridRowsNotSaved</c> 를 낸다.
    ///   False(처음 값)면 아무것도 바꾸지 않는다. 처리기가 없으면 사용자의 붙여넣기는 확인 창으로 묻고,
    ///   코드가 부른 <c>PasteFromClipboard</c> 는 저장하지 않고 예외를 낸다.
    /// </remarks>
    property OnConfirmSaveRows: TGridConfirmSaveRowsEvent read FOnConfirmSaveRows write FOnConfirmSaveRows;
  end;

  [ComponentPlatforms(pfidWindows)]
  TDBGrid = class(TCustomDBGrid)
  published
    /// <summary>바탕색. 정하지 않으면 테마의 것이고 폼 파일에 적히지 않는다. <c>clDefault</c> 는 되돌린다.</summary>
    /// <remarks><c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다.</remarks>
    property Color;
  end;


{ ---- SCDbTreeList ---- }


type
  TDBTreeList = class;

  /// <summary>계층 판별 방식.</summary>
  TTreeListHierarchyMode = (
    hmSelfRef,   // KeyField/ParentField 자기참조
    hmLevel      // LevelField 깊이 기반(데이터셋 순서 신뢰)
  );

  /// <summary>data-aware 트리 리스트 동작 옵션.</summary>
  TDBTreeListOption = (
    dtEditing,
    dtConfirmDelete
  );
  /// <summary><see cref="TDBTreeListOption"/> 의 집합.</summary>
  TDBTreeListOptions = set of TDBTreeListOption;

  /// <summary>데이터셋 이벤트를 TDBTreeList 로 위임하는 내부 TDataLink.</summary>
  TDBTreeListDataLink = class(TDataLink)
  strict private
    FTreeList: TDBTreeList;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure EditingChanged; override;
    procedure LayoutChanged; override;
    procedure UpdateData; override;
  public
    constructor Create(ATreeList: TDBTreeList);
  end;

  /// <summary>한 레코드에서 읽은 컬럼별 표시 글자와 필드의 값.</summary>
  TTreeListRecord = record
    Texts: TArray<string>;
    Values: TArray<TGridCellValue>;
  end;

  /// <summary>TDataSource 바인딩 data-aware 트리 리스트.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBTreeList = class(TTreeList)
  strict private
    FAutoColumns: Boolean;
    { 마지막 구축 때의 레코드 수(-1 = 구축 안 됨) — 달라지면 추가·삭제·필터로 구조가 바뀐 것이다. }
    FBuiltCount: Integer;
    FDataLink: TDBTreeListDataLink;
    /// <summary>편집(삽입이 아니라) 중인 레코드가 있다 — 끝났을 때 치던 셀의 것인지 본다.</summary>
    FEditsRecord: Boolean;
    FHierarchyMode: TTreeListHierarchyMode;
    FKeyField: string;
    FLevelField: string;
    FNodeKeys: TDictionary<TTreeListNode, string>;   // 노드 → KeyField 값(재구축 시 상태 복원의 열쇠)
    FOptions: TDBTreeListOptions;
    FParentField: string;
    /// <summary>데이터셋이 그 레코드를 Post 하는 중에 치던 셀을 넣는다 — 필드에만 쓴다.</summary>
    FPosting: Boolean;
    FRootValue: Variant;
    /// <summary>트리 스스로 레코드를 옮기거나 고치는 중 — 그 통지는 치던 셀을 건드리지 않는다.</summary>
    FWriting: Boolean;
    /// <summary>노드 하나를 만들어 Tag(RecNo)와 키(FNodeKeys)를 적는다.</summary>
    function  AddNodeWithValues(AParent: TTreeListNode; const ARecord: TTreeListRecord; ARecNo: Integer;
      AHasKey: Boolean; const ANodeKey: string): TTreeListNode;
    /// <summary>모든 노드를 전위 순서로 모은다 — 재귀가 아니라 깊은 사슬에서도 스택이 넘치지 않는다.</summary>
    function  AllNodes: TArray<TTreeListNode>;
    procedure AssignFieldFromText(AField: TField; AColumnType: TColumnType; const AText: string);
    procedure AutoCreateColumns;
    procedure BuildTree;
    /// <summary>데이터셋의 현재 레코드가 그 노드의 것인가. 커서를 옮기지 않는다.</summary>
    function  IsNodeRecord(ANode: TTreeListNode): Boolean;
    /// <summary>데이터셋 커서를 그 노드의 레코드로 옮긴다. 찾지 못하면 False.</summary>
    function  SeekNodeRecord(ANode: TTreeListNode): Boolean;
    procedure BuildTreeLevel;
    procedure BuildTreeSelfRef;
    /// <summary>펼쳐진(자식이 있는) 노드의 <see cref="KeyField"/> 값을 모은다.</summary>
    function  CaptureExpandedKeys: TArray<string>;
    /// <summary>현재 트리에서 체크(또는 선택)된 노드의 <see cref="KeyField"/> 값을 모은다.</summary>
    /// <param name="AChecked">True=체크된 노드, False=선택된 노드.</param>
    /// <returns>키 값 배열. 키 필드가 없거나 해당 노드가 없으면 빈 배열.</returns>
    function  CaptureKeys(AChecked: Boolean): TArray<string>;

    function  GetDataSource: TDataSource;
    /// <summary>현재 레코드의 컬럼별 표시 글자와 값을 미리 찾아 둔 필드에서 읽는다.</summary>
    function  ReadRowValues(const AFields: TArray<TField>): TTreeListRecord;
    /// <summary>컬럼의 필드. 없으면 nil.</summary>
    function  FieldOfColumn(ACol: Integer): TField;
    /// <summary>현재 레코드의 노드 셀을 라이브 필드 값으로 고쳐 쓴다. 커서는 옮기지 않는다.</summary>
    procedure RefreshCurrentNode;
    /// <summary>컬럼마다 DataField 에 해당하는 필드를 한 번 찾는다(없으면 nil).</summary>
    function  ResolveColumnFields: TArray<TField>;
    /// <summary>재구축이 끝난 트리에 <see cref="CaptureKeys"/> 로 떠 둔 체크·선택을 되돌린다.</summary>
    procedure RestoreKeys(const ACheckedKeys, ASelectedKeys, AExpandedKeys: TArray<string>);
    procedure SetDataSource(AValue: TDataSource);
    function  IsRootValueStored: Boolean;
    procedure SetKeyField(const AValue: string);
    procedure SetLevelField(const AValue: string);
    procedure SetParentField(const AValue: string);
    /// <summary>노드의 레코드 한 필드를 고쳐 저장한다.</summary>
    procedure WriteRecord(ANode: TTreeListNode; const AFieldName: string; AColumnType: TColumnType; const AText: string);
  protected
    procedure BeforeGiveUp; override;
    procedure DataLinkActiveChanged; virtual;
    procedure DataLinkChanged; virtual;
    procedure DataLinkEditingChanged; virtual;
    procedure DataLinkLayoutChanged; virtual;
    procedure DataLinkUpdateData; virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function  ColumnValueKind(ACol: Integer): TGridValueKind; override;
    function  IsRealColumn(ACol: Integer): Boolean; override;
    function  EditContext(ACol: Integer): TInplaceEditContext; override;
    function  ReadCell(ANode: TTreeListNode; ACol: Integer): string; override;
    function  ReadNodeValue(ANode: TTreeListNode; ACol: Integer; out AValue: TGridCellValue): Boolean; override;
    function  ShownFormat(ACol: Integer): string; override;
    procedure WriteCell(ANode: TTreeListNode; ACol: Integer; const AText: string); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   체크된 노드의 <see cref="KeyField"/> 값 목록.
    /// </summary>
    /// <returns>키 값 배열. 체크된 것이 없거나 키 필드가 비어 있으면 빈 배열.</returns>
    /// <remarks>
    ///   주의: <c>hmLevel</c> 모드에는 키 필드가 없어 <b>늘 빈 배열</b>이다. 그 모드에서는
    ///   데이터셋이 갱신될 때 체크 상태도 보존되지 않는다(노드를 다시 만들면서 어느 레코드가
    ///   어느 노드였는지 알 방법이 없다) — 체크를 쓸 거면 <c>hmSelfRef</c> 로 둔다.
    /// </remarks>
    function  CheckedKeys: TArray<string>;
  published
    /// <summary>바인딩할 TDataSource.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>고유 키 필드명(hmSelfRef).</summary>
    property KeyField: string read FKeyField write SetKeyField;
    /// <summary>부모 키 필드명(hmSelfRef).</summary>
    property ParentField: string read FParentField write SetParentField;
    /// <summary>최상위 노드로 취급할 부모값(기본 Null).</summary>
    property RootValue: Variant read FRootValue write FRootValue stored IsRootValueStored;
    /// <summary>깊이 필드명(hmLevel).</summary>
    property LevelField: string read FLevelField write SetLevelField;
    /// <summary>계층 판별 방식.</summary>
    property HierarchyMode: TTreeListHierarchyMode read FHierarchyMode write FHierarchyMode default hmSelfRef;
    /// <summary>data-aware 동작 옵션(상속 Options 렌더 옵션과 이름 충돌 회피).</summary>
    property DbOptions: TDBTreeListOptions read FOptions write FOptions default [dtEditing, dtConfirmDelete];
  end;


{ ---- SCDbVerticalGrid ---- }


type
  TDBVerticalGrid = class;

  /// <summary>데이터셋 이벤트를 <see cref="TDBVerticalGrid"/> 로 위임하는 내부 링크.</summary>
  TDBVertGridDataLink = class(TDataLink)
  strict private
    FGrid: TDBVerticalGrid;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure EditingChanged; override;
    procedure LayoutChanged; override;
    procedure RecordChanged(AField: TField); override;
    procedure UpdateData; override;
  public
    /// <summary>링크를 만든다.</summary>
    /// <param name="AGrid">통지를 받을 그리드.</param>
    constructor Create(AGrid: TDBVerticalGrid);
  end;

  /// <summary>데이터셋에 바인딩되는 세로 그리드.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBVerticalGrid = class(TVerticalGrid)
  strict private
    FAutoRows: Boolean;
    { 디자이너에서 자동으로 만든 직후의 행들. 달라졌으면 사용자가 고친 것이다 }
    FAutoRowsAsMade: TBytes;
    FCursor: IDataCursor;
    /// 커서가 만들어질 때의 데이터셋(바뀌면 커서를 다시 만든다)
    FCursorDataSet: TDataSet;
    FDataLink: TDBVertGridDataLink;
    /// <summary>
    ///   셀을 읽으려고 커서를 옮기는 중인지.
    /// </summary>
    /// <remarks>
    ///   주의: <b>재도색 루프를 끊는 가드다.</b> <c>EndScan</c> 의 <c>EnableControls</c> 가
    ///   데이터셋 변경 통지를 쏘고, 그것을 그대로 <c>Invalidate</c> 하면 페인트가 다음
    ///   페인트를 예약해 화면이 멈추지 않고 다시 그려진다. 스캔 중에 들어오는 통지는
    ///   <b>이 컨트롤 자신이 만든 것</b>이라 무시해도 된다.
    /// </remarks>
    FReadingCells: Boolean;
    procedure AutoCreateRows;
    /// <summary>현재 데이터셋에 대한 커서. 없으면 nil.</summary>
    function  Cursor: IDataCursor;
    /// <summary>행의 <c>DataField</c> 에 대응하는 커서 필드 인덱스. 없으면 -1.</summary>
    function  FieldIndexOfRow(ARow: Integer): Integer;
    { 행 모두를 적은 것(견주려고) }
    function  RowsWritten: TBytes;
    { 디자이너에서 고친 자동 행은 사용자의 것이 된다 }
    procedure KeepChangedRows;
    { 행의 필드가 보이는 글을 앱이 정하는지(OnGetText) }
    function  HasOwnText(ARow: Integer): Boolean;
    function  GetDataSource: TDataSource;
    /// <summary>다중 모드의 값 열 개수를 데이터셋 레코드 수에 맞춘다.</summary>
    procedure RefreshRecordCount;
    procedure ReleaseCursor;
    procedure SetDataSource(AValue: TDataSource);
  protected
    procedure DataLinkActiveChanged; virtual;
    procedure DataLinkChanged; virtual;
    procedure DataLinkLayoutChanged; virtual;
    procedure DataLinkRecordChanged(AField: TField); virtual;
    procedure DataLinkUpdateData; virtual;
    procedure DataLinkScrolled; virtual;
    { 편집이 끝났다. Post 는 그 앞에서 칸을 확정하므로 열린 칸이 있으면 취소한 것이다 }
    procedure DataLinkCancelled;
    procedure BeforeGiveUp; override;

    function  IsRowsStored: Boolean; override;
    function  GetCellText(ARow, ARecord: Integer): string; override;
    function  ReadCellValue(ARow, ARecord: Integer; out AValue: TGridCellValue): Boolean; override;
    function  ShownFormat(ARow: Integer): string; override;
    function  EditContext(ARow: Integer): TInplaceEditContext; override;
    procedure SetCellText(ARow, ARecord: Integer; const AText: string); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>
    ///   한 번의 그리기를 <b>하나의 스캔 구간</b>으로 묶는다.
    /// </summary>
    /// <remarks>
    ///   주의: 스캔은 페인트 진입/이탈에 건다 — 셀마다 걸면 열고 닫기만 반복해 의미가 없다.
    ///   보이는 셀을 훑는 동안 커서가 옮겨 다니지만 이탈 시점에 원래 위치로 돌아온다.
    /// </remarks>
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    /// <summary>바인딩할 <c>TDataSource</c>. 설정하면 필드가 행으로 자동 생성됩니다.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;


implementation

{$REGION 'uses'}
uses
  Vcl.GridRowSaver,
  { TDataSetCursor — 룩업 소스로 데이터셋을 감싸는 커서. }
  Vcl.DataSetBinding,
  Data.MemoryDataSet,
  Vcl.Glyphs,
  // cgsChecked — 노드 체크 상태 판정(TCheckGlyphState)
  System.Lang,
  System.Log,
  Vcl.Base.Forms,
  Vcl.WinForms,
  Vcl.DbMapping;
{$ENDREGION}

{ ---- SCDbBandGrid ---- }


{$REGION 'TDBBandGrid'}

constructor TDBBandGrid.Create(AOwner: TComponent);
begin
  inherited;

  FBinder := TGridDataBinder.Create(Self);
end;

destructor TDBBandGrid.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

function TDBBandGrid.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDBBandGrid.GetDbOptions: TDBGridOptions;
begin
  Result := FBinder.Options;
end;

function TDBBandGrid.CanEdit: Boolean;
begin
  Result := (dgEditing in FBinder.Options) and inherited CanEdit;
end;

procedure TDBBandGrid.TakeGridKey(var Key: Word; Shift: TShiftState);
begin
  if FBinder.HandleKeyDown(Key, Shift) then
  begin
    Exit;
  end;

  inherited;

  FBinder.SyncDataSetToRow;
end;

procedure TDBBandGrid.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FBinder.SyncDataSetToRow;
end;

procedure TDBBandGrid.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FBinder.SyncDataSetToRow;
end;

procedure TDBBandGrid.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if FBinder <> nil then
  begin
    FBinder.Notification(AComponent, AOperation);
  end;
end;

procedure TDBBandGrid.Paint;
begin
  var LWasReading: Boolean;

  if not FBinder.BeginPaintScan(LWasReading) then
  begin
    inherited;

    Exit;
  end;

  try
    inherited;
  finally
    FBinder.EndPaintScan(LWasReading);
  end;
end;

procedure TDBBandGrid.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDBBandGrid.SetDbOptions(AValue: TDBGridOptions);
begin
  FBinder.Options := AValue;
end;

procedure TDBBandGrid.BeforeGiveUp;
begin
  FBinder.EditBeforeGiveUp;
end;

procedure TDBBandGrid.SetRow(AValue: Integer);
begin
  FBinder.BeforeRowChange;

  inherited;

  FBinder.SyncDataSetToRow;
end;

function TDBBandGrid.RowWriteError(ADataRow: Integer): string;
begin
  Result := FBinder.RowWriteError(ADataRow);
end;

function TDBBandGrid.SavesRecords: Boolean;
begin
  Result := FBinder.Cursor <> nil;
end;

function TDBBandGrid.IsAppendRow(ADataRow: Integer): Boolean;
begin
  Result := FBinder.IsAppendRow(ADataRow);
end;

function TDBBandGrid.WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
  AAsk: Boolean; out AChanged: Integer): Boolean;
begin
  Result := SaveGridRows(Self, FBinder, FOnConfirmSaveRows, ACells, ARefused, ADroppedLines, AAsk, AChanged);
end;

function TDBBandGrid.EditContext(ACol: Integer): TInplaceEditContext;
begin
  Result := inherited EditContext(ACol);
  FBinder.AddLimits(ACol, Result);
end;

function TDBBandGrid.IsRealColumn(ACol: Integer): Boolean;
begin
  Result := FBinder.IsRealColumn(ACol);
end;

function TDBBandGrid.ColumnValueKind(ACol: Integer): TGridValueKind;
begin
  Result := FBinder.ColumnValueKind(ACol);
end;

function TDBBandGrid.ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean;
begin
  Result := FBinder.ReadValue(ACol, ADataRow, AValue);
end;

function TDBBandGrid.ShownFormat(ACol: Integer): string;
begin
  Result := FBinder.ShownFormat(ACol);
end;

function TDBBandGrid.UIACellEditable(const ARow, ACol: Integer): Boolean;
begin
  Result := inherited UIACellEditable(ARow, ACol);

  if not Result then
  begin
    Exit;
  end;

  Result := FBinder.IsCellEditable(ARow, ACol);
end;

{$ENDREGION}


{ ---- SCDbGrid ---- }
   // TMemoryDataSet - registered with the grid (the form file's Data Access)
{$ENDREGION}

{$REGION 'TDBGrid'}

const
  { 칸 테두리와 글 사이 — TD2DCanvas.DrawTextRect 의 기본 여백과 같게 }
  CellTextPadding = 4;

constructor TColumnTitle.Create(AColumn: TColumn);
begin
  inherited Create;

  FColumn := AColumn;
end;

function TColumnTitle.GetCaption: string;
begin
  Result := TGridColumn(FColumn).Title;
end;

procedure TColumnTitle.SetCaption(const AValue: string);
begin
  TGridColumn(FColumn).Title := AValue;
end;

destructor TColumn.Destroy;
begin
  FreeAndNil(FTitleView);

  inherited;
end;

function TColumn.GetField: TField;
begin
  var LGrid := Grid;
  Result := nil;
  if (LGrid is TCustomDBGrid) and (TCustomDBGrid(LGrid).DataSource <> nil) and
     (TCustomDBGrid(LGrid).DataSource.DataSet <> nil) and (DataField <> '') then
  begin
    Result := TCustomDBGrid(LGrid).DataSource.DataSet.FindField(DataField);
  end;
end;

function TColumn.GetFieldName: string;
begin
  Result := DataField;
end;

procedure TColumn.SetFieldName(const AValue: string);
begin
  DataField := AValue;
end;

function TColumn.GetTitle: TColumnTitle;
begin
  if FTitleView = nil then
  begin
    FTitleView := TColumnTitle.Create(Self);
  end;

  Result := FTitleView;
end;

constructor TCustomDBGrid.Create(AOwner: TComponent);
begin
  inherited;

  FDefaultDrawing := True;
  FHandledCell.Row := -1;
  FHandledCells := TList<TGridHandledCell>.Create;
  FBinder := TGridDataBinder.Create(Self);
end;

destructor TCustomDBGrid.Destroy;
begin
  FreeAndNil(FBinder);
  FreeAndNil(FHandledCells);

  inherited;
end;

function TCustomDBGrid.ColumnClass: TGridColumnClass;
begin
  Result := TColumn;
end;

procedure TCustomDBGrid.BindLookup(ACol: Integer; ADataSource: TDataSource;
  const AKeyField: string; const ADisplayField: string);
begin
  if (ACol < 0) or (ACol >= Columns.Count) then
  begin
    Exit;
  end;

  var LColumn := Columns[ACol];

  if not Assigned(ADataSource) or not Assigned(ADataSource.DataSet) then
  begin
    { 주의: 세 속성이 각자 Changed 를 내보내면 TGridColumns.Update 가 세 번 돈다. 묶어서 한 번으로. }
    Columns.BeginUpdate;
    try
      LColumn.LookupCursor := nil;
      LColumn.LookupKeyField := '';
      LColumn.LookupDisplayField := '';
    finally
      Columns.EndUpdate;
    end;

    Exit;
  end;

  { 주의: 명령형 호출이므로 기존 목록을 비우고 물린다 — 그러지 않으면 우선순위 ①(앱이 직접 채운
    목록이 이긴다)에 막혀 커서를 영영 읽지 않고, 실패 신호도 남지 않는다. }
  LColumn.LookupList.Clear;

  { 주의: 세 속성이 각자 Changed 를 내보내면 TGridColumns.Update 가 세 번 돈다. 묶어서 한 번으로. }
  Columns.BeginUpdate;
  try
    { 커서는 인터페이스라 컬럼이 붙들고 있는 동안 살아 있다 — 여기서 수명을 따로 관리하지 않는다. }
    LColumn.LookupCursor := TDataSetCursor.Create(ADataSource.DataSet);
    LColumn.LookupKeyField := AKeyField;
    LColumn.LookupDisplayField := ADisplayField;
  finally
    Columns.EndUpdate;
  end;
end;

function TCustomDBGrid.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TCustomDBGrid.GetDbOptions: TDBGridOptions;
begin
  Result := FBinder.Options;
end;

function TCustomDBGrid.CanEdit: Boolean;
begin
  Result := (dgEditing in FBinder.Options) and inherited CanEdit;
end;

procedure TCustomDBGrid.TakeGridKey(var Key: Word; Shift: TShiftState);
begin
  if FBinder.HandleKeyDown(Key, Shift) then
  begin
    Exit;
  end;

  inherited;

  { 방향키로 선택을 옮겼으면 데이터셋 커서도 따라간다(MouseDown 과 같은 사정). }
  FBinder.SyncDataSetToRow;
end;

procedure TCustomDBGrid.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FPressedColumn := nil;
  FPressedAt := Point(AX, AY);

  inherited;

  FBinder.SyncDataSetToRow;
end;

procedure TCustomDBGrid.CellPressed(ACol, ADataRow: Integer; AOnColumn: Boolean);
begin
  inherited;

  if AOnColumn and (ACol >= 0) and (ACol < Columns.Count) then
  begin
    FPressedColumn := Columns[ACol] as TColumn;
    FPressedTitle := False;
    FPressedRow := ADataRow;
  end;
end;

procedure TCustomDBGrid.HeaderPressed(ACol: Integer);
begin
  inherited;

  FPressedColumn := Columns[ACol] as TColumn;
  FPressedTitle := True;
end;

function TCustomDBGrid.ReleasedOnPressed(AX, AY: Integer): Boolean;
begin
  { 누르는 동안 컬럼이 다시 만들어졌을 수 있다 — 사라진 것을 건드리지 않게 목록에서 찾는다 }
  var LCol := -1;
  for var I := 0 to Columns.Count - 1 do
  begin
    if Columns[I] = FPressedColumn then
    begin
      LCol := I;
      Break;
    end;
  end;

  if LCol < 0 then
  begin
    Exit(False);
  end;

  if FPressedTitle then
  begin
    Exit(HeaderColAtPos(AX, AY) = LCol);
  end;

  { 반쯤 가린 칸을 누르면 그 칸이 다 보이게 밀린다 — 마우스가 그대로면 클릭이다 }
  Result := (Abs(AX - FPressedAt.X) <= Mouse.DragThreshold) and (Abs(AY - FPressedAt.Y) <= Mouse.DragThreshold) or
    (CellColAtPos(AX, AY) = LCol) and (MapRow(RowAtPos(AX, AY)) = FPressedRow);
end;

procedure TCustomDBGrid.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 기반이 컬럼을 옮기기 전의 자리로 본다 — 옮긴 뒤에는 늘 누른 컬럼이 마우스 밑에 있다 }
  var LClicked := (AButton = mbLeft) and (FPressedColumn <> nil) and ReleasedOnPressed(AX, AY);
  var LColumn := FPressedColumn;
  FPressedColumn := nil;

  inherited;

  { 드래그로 선택을 끌고 다닌 경우 놓는 시점의 행이 최종이다. }
  FBinder.SyncDataSetToRow;

  if not LClicked then
  begin
    Exit;
  end;

  { 처리기가 그리드를 없앨 수 있다 — 부른 뒤에는 아무것도 하지 않는다 }
  if FPressedTitle then
  begin
    if Assigned(FOnTitleClick) then
    begin
      FOnTitleClick(LColumn);
    end;
  end
  else
  if Assigned(FOnCellClick) and (DataSource <> nil) and (DataSetCurrentRow(DataSource.DataSet) = FPressedRow) then
  begin
    { 레코드가 없는 줄(맨 아래 추가 행)이면 데이터셋은 다른 행에 있다 — 그 행을 클릭한 것으로 알리지 않는다 }
    FOnCellClick(LColumn);
  end;
end;

procedure TCustomDBGrid.SetDefaultDrawing(AValue: Boolean);
begin
  if FDefaultDrawing <> AValue then
  begin
    FDefaultDrawing := AValue;
    Invalidate;
  end;
end;

function TCustomDBGrid.CellPainter(ADataRow: Integer): TGridCellPainter;
begin
  if (csDesigning in ComponentState) or (FDefaultDrawing and not Assigned(FOnDrawColumnCell)) or
     not FBinder.CanStandOnRow(ADataRow) then
  begin
    Exit(gcpGrid);
  end;

  Result := if FDefaultDrawing then gcpGridThenHandler else gcpHandler;
end;

procedure TCustomDBGrid.QueueHandledCell(const ACell: TGridHandledCell);
begin
  if Assigned(FOnDrawColumnCell) and not ACell.Clip.IsEmpty then
  begin
    FHandledCells.Add(ACell);
  end;
end;

procedure TCustomDBGrid.PaintHandledCells;
begin
  if FHandledCells.Count = 0 then
  begin
    Exit;
  end;

  var LRegion := CreateRectRgn(0, 0, 0, 0);
  FCanvasClip := if GetClipRgn(Canvas.Handle, LRegion) = 1 then LRegion else 0;
  try
    for var I := 0 to FHandledCells.Count - 1 do
    begin
      FHandledCell := FHandledCells[I];
      if ((I > 0) and (FHandledCells[I - 1].DataRow = FHandledCell.DataRow)) or
         FBinder.StandOnRow(FHandledCell.DataRow) then
      begin
        DrawHandledCell;
      end;
    end;
  finally
    FHandledCells.Clear;
    FHandledCell.Row := -1;
    FBinder.StepBack;
    SelectClipRgn(Canvas.Handle, FCanvasClip);
    FCanvasClip := 0;
    DeleteObject(LRegion);
    Canvas.Font.Assign(Font);
  end;
end;

procedure TCustomDBGrid.ClipToHandledCell;
begin
  SelectClipRgn(Canvas.Handle, FCanvasClip);
  IntersectClipRect(Canvas.Handle, FHandledCell.Clip.Left, FHandledCell.Clip.Top, FHandledCell.Clip.Right,
    FHandledCell.Clip.Bottom);
end;

procedure TCustomDBGrid.DrawHandledCell;
begin
  if FHandledCell.Col >= Columns.Count then
  begin
    Exit;   // 앞 칸의 처리기가 컬럼을 지웠다
  end;

  ClipToHandledCell;
  AssignItemFont(Canvas.Font);
  Canvas.Font.Color := FHandledCell.FontColor;
  Canvas.Font.Style := Canvas.Font.Style + FHandledCell.FontStyle;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := FHandledCell.Ground;

  var LState: TGridDrawState := [];
  if FHandledCell.Selected then
  begin
    Include(LState, gdSelected);
  end;

  if FHandledCell.RowSelected then
  begin
    Include(LState, gdRowSelected);
  end;

  if (FHandledCell.Row = Row) and (FHandledCell.Col = Col) then
  begin
    Include(LState, gdFocused);
  end;

  FOnDrawColumnCell(Self, FHandledCell.Bounds, FHandledCell.Col, Columns[FHandledCell.Col] as TColumn, LState);
end;

procedure TCustomDBGrid.DefaultDrawColumnCell(const Rect: TRect; DataCol: Integer; Column: TColumn; State: TGridDrawState);
begin
  if Column = nil then
  begin
    Exit;
  end;

  Canvas.FillRect(Rect);

  var LPainting := FHandledCell.Row >= 0;
  var LDataRow := -1;
  if LPainting then
  begin
    LDataRow := FHandledCell.DataRow;
  end
  else
  if DataSource <> nil then
  begin
    LDataRow := DataSetCurrentRow(DataSource.DataSet);
  end;

  if LDataRow < 0 then
  begin
    Exit;
  end;

  var LText: string;
  if PlainCellText(Column.Index, LDataRow, LText) then
  begin
    if LText = '' then
    begin
      Exit;
    end;

    var LArea := Rect;
    LArea.Inflate(-CellTextPadding, 0);
    var LFormat: TTextFormat := [tfSingleLine, tfVerticalCenter, tfEndEllipsis, tfNoPrefix];
    case CellAlignment(Column.Index, LDataRow) of
      taRightJustify:
        Include(LFormat, tfRight);
      taCenter:
        Include(LFormat, tfCenter);
    end;

    Canvas.TextRect(LArea, LText, LFormat);
  end
  else
  if LPainting then
  begin
    { 체크·진행바·그림 같은 것은 그리드가 Direct2D 로 그린다 }
    PaintCellAgain(Column.Index, FHandledCell.Row, Rect, FHandledCell.Clip);
    ClipToHandledCell;
  end;
end;

procedure TCustomDBGrid.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if FBinder <> nil then
  begin
    FBinder.Notification(AComponent, AOperation);
  end;
end;

procedure TCustomDBGrid.Paint;
begin
  var LWasReading: Boolean;

  if not FBinder.BeginPaintScan(LWasReading) then
  begin
    inherited;

    Exit;
  end;

  try
    inherited;
  finally
    FBinder.EndPaintScan(LWasReading);
  end;
end;

procedure TCustomDBGrid.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TCustomDBGrid.SetDbOptions(AValue: TDBGridOptions);
begin
  FBinder.Options := AValue;
end;

procedure TCustomDBGrid.BeforeGiveUp;
begin
  FBinder.EditBeforeGiveUp;
end;

procedure TCustomDBGrid.SetRow(AValue: Integer);
begin
  FBinder.BeforeRowChange;

  inherited;

  { 선택 행을 데이터셋의 현재 레코드로 만든다 — 같은 DataSource 에 붙은 편집 컨트롤이
    그리드 선택을 따라오게 하는 지점이다(SyncDataSetToRow 의 remarks 참조). }
  FBinder.SyncDataSetToRow;
end;

function TCustomDBGrid.RowWriteError(ADataRow: Integer): string;
begin
  Result := FBinder.RowWriteError(ADataRow);
end;

function TCustomDBGrid.SavesRecords: Boolean;
begin
  Result := FBinder.Cursor <> nil;
end;

function TCustomDBGrid.IsAppendRow(ADataRow: Integer): Boolean;
begin
  Result := FBinder.IsAppendRow(ADataRow);
end;

function TCustomDBGrid.WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
  AAsk: Boolean; out AChanged: Integer): Boolean;
begin
  Result := SaveGridRows(Self, FBinder, FOnConfirmSaveRows, ACells, ARefused, ADroppedLines, AAsk, AChanged);
end;

function TCustomDBGrid.EditContext(ACol: Integer): TInplaceEditContext;
begin
  Result := inherited EditContext(ACol);
  FBinder.AddLimits(ACol, Result);
end;

function TCustomDBGrid.IsRealColumn(ACol: Integer): Boolean;
begin
  Result := FBinder.IsRealColumn(ACol);
end;

function TCustomDBGrid.ColumnValueKind(ACol: Integer): TGridValueKind;
begin
  Result := FBinder.ColumnValueKind(ACol);
end;

function TCustomDBGrid.ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean;
begin
  Result := FBinder.ReadValue(ACol, ADataRow, AValue);
end;

function TCustomDBGrid.ShownFormat(ACol: Integer): string;
begin
  Result := FBinder.ShownFormat(ACol);
end;

function TCustomDBGrid.UIACellEditable(const ARow, ACol: Integer): Boolean;
begin
  // 그리드 공통 판정(goReadOnly·컬럼 ReadOnly·BLOB·삭제행 등)이 먼저.
  Result := inherited UIACellEditable(ARow, ACol);

  if not Result then
  begin
    Exit;
  end;

  Result := FBinder.IsCellEditable(ARow, ACol);
end;

{$ENDREGION}


{ ---- SCDbTreeList ---- }


{$REGION 'field mapping'}

// 필드 타입 → 컬럼 타입/에디터 종류 매핑(자립 구현 — db 패키지 비의존, Vcl.DBGrids.pas 와 동일).
procedure MapFieldToColumn(const AField: TField; const AColumn: TGridColumn);
begin
  case AField.DataType of
    ftShortint, ftByte, ftSmallint, ftWord, ftInteger, ftLongWord, ftLargeint:
      begin
        AColumn.ColumnType := ctNumber;
        AColumn.EditorKind := ekSpin;
      end;

    ftSingle, ftFloat, ftCurrency, ftBCD, ftFMTBcd, ftExtended:
      begin
        AColumn.ColumnType := ctNumber;
        AColumn.EditorKind := ekText;
      end;

    ftBoolean:
      begin
        AColumn.ColumnType := ctBoolean;
        AColumn.EditorKind := ekCheckBox;
      end;

    ftDate, ftTime, ftDateTime, ftTimeStamp:
      begin
        AColumn.ColumnType := ctDate;
        AColumn.EditorKind := ekDate;
      end;

    ftBlob, ftGraphic:
      begin
        AColumn.ColumnType := ctBlob;
        AColumn.EditorKind := ekImage;
      end;
  else
    begin
      AColumn.ColumnType := ctText;
      AColumn.EditorKind := ekText;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TDBTreeListDataLink'}

constructor TDBTreeListDataLink.Create(ATreeList: TDBTreeList);
begin
  inherited Create;

  FTreeList := ATreeList;
end;

procedure TDBTreeListDataLink.ActiveChanged;
begin
  FTreeList.DataLinkActiveChanged;
end;

procedure TDBTreeListDataLink.DataSetChanged;
begin
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FTreeList.DataLinkChanged;
end;

procedure TDBTreeListDataLink.DataSetScrolled(ADistance: Integer);
begin
  // 주의: 조상은 스크롤을 DataSetChanged 로 넘긴다 — 트리는 현재 레코드를 표시하지 않으므로
  //   커서가 움직였다고 다시 읽거나 그릴 것이 없다. 다른 그리드가 스크롤할 때마다 트리 전체를 그렸다.
end;

procedure TDBTreeListDataLink.EditingChanged;
begin
  FTreeList.DataLinkEditingChanged;
end;

procedure TDBTreeListDataLink.LayoutChanged;
begin
  FTreeList.DataLinkLayoutChanged;
end;

procedure TDBTreeListDataLink.UpdateData;
begin
  FTreeList.DataLinkUpdateData;
end;

{$ENDREGION}

{$REGION 'TDBTreeList'}

constructor TDBTreeList.Create(AOwner: TComponent);
begin
  inherited;

  FHierarchyMode := hmSelfRef;
  FOptions := [dtEditing, dtConfirmDelete];
  FRootValue := Null;
  FBuiltCount := -1;
  FNodeKeys := TDictionary<TTreeListNode, string>.Create;

  FDataLink := TDBTreeListDataLink.Create(Self);
end;

destructor TDBTreeList.Destroy;
begin
  FreeAndNil(FDataLink);
  FreeAndNil(FNodeKeys);

  inherited;
end;

function TDBTreeList.AddNodeWithValues(AParent: TTreeListNode; const ARecord: TTreeListRecord;
  ARecNo: Integer; AHasKey: Boolean; const ANodeKey: string): TTreeListNode;
begin
  if AParent = nil then
  begin
    Result := Nodes.Add(ARecord.Texts);
  end
  else
  begin
    Result := AParent.AddChild(ARecord.Texts);
  end;

  Result.Values := ARecord.Values;
  Result.Tag := ARecNo;

  { 노드의 <b>정체</b>를 키 값으로 적어 둔다 — Tag(RecNo)는 레코드가 추가·삭제되면 다른
    레코드를 가리키므로 재구축 후 체크·선택을 되돌리는 근거로 쓸 수 없다. }
  if AHasKey then
  begin
    FNodeKeys.AddOrSetValue(Result, ANodeKey);
  end;
end;

function TDBTreeList.AllNodes: TArray<TTreeListNode>;
begin
  var LResult := TList<TTreeListNode>.Create;
  var LStack := TList<TTreeListNode>.Create;
  try
    for var I := Nodes.Roots.Count - 1 downto 0 do
    begin
      LStack.Add(Nodes.Roots[I]);
    end;

    while LStack.Count > 0 do
    begin
      var LNode := LStack.Last;
      LStack.Delete(LStack.Count - 1);
      LResult.Add(LNode);
      for var I := LNode.Children.Count - 1 downto 0 do
      begin
        LStack.Add(LNode.Children[I]);
      end;
    end;

    Result := LResult.ToArray;
  finally
    LStack.Free;
    LResult.Free;
  end;
end;

function TDBTreeList.ResolveColumnFields: TArray<TField>;
begin
  var LDs := FDataLink.DataSet;
  SetLength(Result, Columns.Count);
  for var I := 0 to Columns.Count - 1 do
  begin
    var LFld := Columns[I].DataField;
    if LFld <> '' then
    begin
      Result[I] := LDs.FindField(LFld);
    end;
  end;
end;

function TDBTreeList.ReadRowValues(const AFields: TArray<TField>): TTreeListRecord;
begin
  SetLength(Result.Texts, Length(AFields));
  SetLength(Result.Values, Length(AFields));
  var LCursor: IDataCursor := TDataSetCursor.Create(FDataLink.DataSet);
  for var I := 0 to High(AFields) do
  begin
    Result.Values[I] := Default(TGridCellValue);
    if AFields[I] <> nil then
    begin
      Result.Texts[I] := AFields[I].DisplayText;
      { 앱이 글을 정하는 필드는 그 글로 정렬한다 }
      if not Assigned(AFields[I].OnGetText) then
      begin
        Result.Values[I] := CursorCellValue(LCursor, AFields[I].Index);
      end;
    end;
  end;
end;

function TDBTreeList.FieldOfColumn(ACol: Integer): TField;
begin
  Result := nil;
  if FDataLink.Active and (ACol >= 0) and (ACol < Columns.Count) and (Columns[ACol].DataField <> '') then
  begin
    Result := FDataLink.DataSet.FindField(Columns[ACol].DataField);
  end;
end;

function TDBTreeList.ColumnValueKind(ACol: Integer): TGridValueKind;
begin
  Result := gvkText;
  var LField := FieldOfColumn(ACol);
  if (LField <> nil) and not Assigned(LField.OnGetText) and not Assigned(OnGetCellText) then
  begin
    var LCursor: IDataCursor := TDataSetCursor.Create(FDataLink.DataSet);
    Result := CursorValueKind(LCursor, LField.Index);
  end;
end;

function TDBTreeList.EditContext(ACol: Integer): TInplaceEditContext;
begin
  Result := inherited EditContext(ACol);
  AddFieldLimits(FieldOfColumn(ACol), Result);
end;

function TDBTreeList.IsRealColumn(ACol: Integer): Boolean;
begin
  Result := ColumnValueKind(ACol) = gvkReal;
end;

function TDBTreeList.ShownFormat(ACol: Integer): string;
begin
  Result := if Assigned(OnGetCellText) then '' else FieldDisplayFormat(FieldOfColumn(ACol));
end;

function TDBTreeList.ReadNodeValue(ANode: TTreeListNode; ACol: Integer; out AValue: TGridCellValue): Boolean;
begin
  { 편집 중인 레코드는 라이브 필드에서 — ReadCell 과 같다 }
  var LField := FieldOfColumn(ACol);
  if (ANode <> nil) and (LField <> nil) and not Assigned(LField.OnGetText) and
    (LField.DataSet.State in [dsEdit, dsInsert]) and (LField.DataSet.RecNo = ANode.Tag) then
  begin
    var LCursor: IDataCursor := TDataSetCursor.Create(LField.DataSet);
    AValue := CursorCellValue(LCursor, LField.Index);
    Exit(AValue.Kind <> gvkText);
  end;

  Result := inherited ReadNodeValue(ANode, ACol, AValue);
end;

function TDBTreeList.CaptureKeys(AChecked: Boolean): TArray<string>;
begin
  Result := nil;
  if FNodeKeys.Count = 0 then
  begin
    Exit;
  end;

  var LResult := TList<string>.Create;
  try
    for var LNode in AllNodes do
    begin
      var LWanted: Boolean;
      if AChecked then
      begin
        LWanted := LNode.CheckState = cgsChecked;
      end
      else
      begin
        LWanted := LNode.Selected;
      end;

      var LKey: string;
      if LWanted and FNodeKeys.TryGetValue(LNode, LKey) then
      begin
        LResult.Add(LKey);
      end;
    end;

    Result := LResult.ToArray;
  finally
    LResult.Free;
  end;
end;

function TDBTreeList.CaptureExpandedKeys: TArray<string>;
begin
  Result := nil;
  if FNodeKeys.Count = 0 then
  begin
    Exit;
  end;

  var LResult := TList<string>.Create;
  try
    for var LNode in AllNodes do
    begin
      var LKey: string;
      if LNode.Expanded and LNode.HasChildren and FNodeKeys.TryGetValue(LNode, LKey) then
      begin
        LResult.Add(LKey);
      end;
    end;

    Result := LResult.ToArray;
  finally
    LResult.Free;
  end;
end;

function TDBTreeList.CheckedKeys: TArray<string>;
begin
  Result := CaptureKeys(True);
end;

procedure TDBTreeList.RestoreKeys(const ACheckedKeys, ASelectedKeys, AExpandedKeys: TArray<string>);
begin
  if (Length(ACheckedKeys) = 0) and (Length(ASelectedKeys) = 0) and (Length(AExpandedKeys) = 0) then
  begin
    Exit;
  end;

  var LChecked := TDictionary<string, Boolean>.Create;
  var LSelected := TDictionary<string, Boolean>.Create;
  var LExpanded := TDictionary<string, Boolean>.Create;
  // 주의: 펼침은 노드마다 가시 목록을 다시 짓는다 — 묶지 않으면 펼친 노드 수 × 전체 노드가 된다.
  BeginUpdate;
  try
    for var LKey in ACheckedKeys do
    begin
      LChecked.AddOrSetValue(LKey, True);
    end;

    for var LKey in ASelectedKeys do
    begin
      LSelected.AddOrSetValue(LKey, True);
    end;

    for var LKey in AExpandedKeys do
    begin
      LExpanded.AddOrSetValue(LKey, True);
    end;

    for var LNode in AllNodes do
    begin
      var LKey: string;
      if FNodeKeys.TryGetValue(LNode, LKey) then
      begin
        if LChecked.ContainsKey(LKey) then
        begin
          { 잎만 세운다 — 부모는 자손 집계라 자식이 서면 따라 선다. 부모에 먼저 쓰면
            그 시점에 아직 서지 않은 자식까지 덮어써 체크가 번진다. }
          if not LNode.HasChildren then
          begin
            LNode.Checked := True;
          end;
        end;

        LNode.Selected := LSelected.ContainsKey(LKey);

        if LNode.HasChildren and LExpanded.ContainsKey(LKey) then
        begin
          LNode.Expanded := True;
        end;
      end;
    end;
  finally
    EndUpdate;
    LExpanded.Free;
    LSelected.Free;
    LChecked.Free;
  end;

  { 노드에 되돌린 선택을 화면(그리드의 행 선택 집합)에도 반영한다 — 재구축 중에 돌아간
    RebuildVisible 은 아직 복원 전의 상태(전부 해제)를 보고 갔다. }
  if MultiSelect then
  begin
    for var I := 0 to RowCount - 1 do
    begin
      var LNode := VisibleNode(I);
      SetRowSelected(I, Assigned(LNode) and LNode.Selected);
    end;
  end;

  Invalidate;
end;

procedure TDBTreeList.AssignFieldFromText(AField: TField; AColumnType: TColumnType; const AText: string);
begin
  // ctBoolean 은 빈값을 NULL 이 아니라 False 로 저장(체크박스 미체크 = False).
  if AColumnType = ctBoolean then
  begin
    FieldSetBoolean(AField, SameText(AText, 'True') or (AText = '1') or SameText(AText, 'Y'));
    Exit;
  end;

  if AText = '' then
  begin
    AField.Clear;
    Exit;
  end;

  case AColumnType of
    ctNumber:
    begin
      { Double 은 15자리까지만 담는다 — 적힌 자릿수를 필드에 그대로 준다. 필드가 담지 못하는 수는 예외다. }
      var LNumber: TDecimal;
      if (AField is TNumericField) and TDecimal.TryParse(AText, LNumber, FormatSettings) then
      begin
        AField.AsDecimal := LNumber;
      end
      else
      begin
        AField.AsFloat := StrToFloat(AText, FormatSettings);
      end;
    end;

    ctDate:
    begin
      AField.AsDateTime := StrToDateTime(AText, FormatSettings);
    end;
  else
    begin
      AField.AsString := AText;
    end;
  end;
end;

procedure TDBTreeList.AutoCreateColumns;
begin
  var LDs := FDataLink.DataSet;
  if LDs = nil then
  begin
    Exit;
  end;

  // 사용자가 직접 정의한 컬럼(자동생성 아님)이 있으면 건드리지 않는다.
  if (Columns.Count > 0) and (not FAutoColumns) then
  begin
    Exit;
  end;

  // 이전 자동생성분은 비우고 현재 필드로 재생성한다.
  Columns.Clear;
  FAutoColumns := True;

  for var I := 0 to LDs.FieldCount - 1 do
  begin
    var LField := LDs.Fields[I];
    if not LField.Visible then
    begin
      Continue;
    end;

    var LCol := Columns.AddColumn(LField.DisplayLabel, AutoColumnWidth(LField));
    LCol.DataField := LField.FieldName;
    LCol.ReadOnly := LField.ReadOnly;
    MapFieldToColumn(LField, LCol);

    // 필드 마스크/서식을 컬럼에 반영(에디터·표시에 사용됨).
    if LField.EditMask <> '' then
    begin
      LCol.EditMask := LField.EditMask;
    end;

    if (LField is TNumericField) and (TNumericField(LField).DisplayFormat <> '') then
    begin
      LCol.DisplayFormat := TNumericField(LField).DisplayFormat;
    end
    else
    if (LField is TDateTimeField) and (TDateTimeField(LField).DisplayFormat <> '') then
    begin
      LCol.DisplayFormat := TDateTimeField(LField).DisplayFormat;
    end;
  end;
end;

procedure TDBTreeList.BuildTree;
begin
  FBuiltCount := -1;

  { 주의: 데이터셋이 바뀔 때마다 노드를 <b>통째로 다시 만든다</b> — 그대로 두면 사용자가 켠
    체크와 다중 선택이 매번 조용히 사라진다(레코드는 그대로인데 화면만 초기화되므로 버그로
    보이지도 않는다). 노드가 파괴되기 전에 <b>키 값</b>으로 떠 두고, 새 노드에 되돌린다.
    주의: 캡처는 반드시 FNodeKeys 를 비우기 <b>전에</b> — 비운 뒤에는 어느 노드가 어느 레코드였는지
    알 수 없다. }
  var LCheckedKeys := CaptureKeys(True);
  var LSelectedKeys := CaptureKeys(False);
  // 추가·삭제·필터로 다시 지을 때 펼쳐 둔 가지가 접히지 않게 한다.
  var LExpandedKeys := CaptureExpandedKeys;

  { 아래 경로들이 노드를 해제한다 — 해제된 포인터를 키로 든 항목을 남기지 않는다. }
  FNodeKeys.Clear;

  var LDs := FDataLink.DataSet;
  if (LDs = nil) or (not LDs.Active) then
  begin
    Nodes.Clear;
    Exit;
  end;

  // 모드별 필수 필드명이 아직 설정되지 않았으면(디자인타임 배선 도중 등) 구축을 시도하지 않는다.
  // 설정 미완료는 정상 상태이므로 별도 로깅 없이 조용히 스킵한다.
  if FHierarchyMode = hmLevel then
  begin
    if FLevelField = '' then
    begin
      Nodes.Clear;
      Exit;
    end;
  end
  else
  begin
    if (FKeyField = '') or (FParentField = '') then
    begin
      Nodes.Clear;
      Exit;
    end;
  end;

  LDs.DisableControls;
  try
    var LBm := LDs.GetBookmark;
    try
      if FHierarchyMode = hmLevel then
      begin
        BuildTreeLevel;
      end
      else
      begin
        BuildTreeSelfRef;
      end;

      { EnableControls 가 곧바로 DataSetChanged 를 보낸다 — 그 전에 적어 둬야 재구축이 되풀이되지 않는다. }
      FBuiltCount := LDs.RecordCount;
    finally
      if LDs.BookmarkValid(LBm) then
      begin
        LDs.GotoBookmark(LBm);
      end;

      LDs.FreeBookmark(LBm);
    end;
  finally
    LDs.EnableControls;
  end;

  { 새 노드가 다 만들어진 뒤에 되돌린다(FNodeKeys 가 다시 채워져 있어야 짝을 찾는다). }
  RestoreKeys(LCheckedKeys, LSelectedKeys, LExpandedKeys);
end;

procedure TDBTreeList.BuildTreeLevel;
begin
  var LDs := FDataLink.DataSet;

  // 필드가 없으면(오타 등) 예외 대신 경고 로그 후 조용히 종료한다.
  var LLevelFld := LDs.FindField(FLevelField);
  if LLevelFld = nil then
  begin
    TLog.Instance.Warn(Format('트리 구축: 필드 %s 를 찾을 수 없음', [FLevelField]), 'TreeList');
    Nodes.Clear;
    Exit;
  end;

  // 컬럼·키 필드는 레코드마다가 아니라 한 번만 찾는다.
  var LFields := ResolveColumnFields;
  var LKeyFld: TField := nil;
  if FKeyField <> '' then
  begin
    LKeyFld := LDs.FindField(FKeyField);
  end;

  var LStack := TList<TTreeListNode>.Create;   // index = level
  try
    BeginUpdate;
    try
      Nodes.Clear;
      LStack.Clear;

      LDs.First;
      while not LDs.Eof do
      begin
        var LLevel := LLevelFld.AsInteger;
        if LLevel < 0 then
        begin
          LLevel := 0;
        end;

        var LParent: TTreeListNode := nil;
        if (LLevel > 0) and (LLevel - 1 < LStack.Count) then
        begin
          LParent := LStack[LLevel - 1];
        end;

        var LNodeKey := '';
        if LKeyFld <> nil then
        begin
          LNodeKey := LKeyFld.AsString;
        end;

        var LNode := AddNodeWithValues(LParent, ReadRowValues(LFields), LDs.RecNo, LKeyFld <> nil, LNodeKey);

        // 스택을 현재 레벨까지 맞춘다.
        while LStack.Count > LLevel do
        begin
          LStack.Delete(LStack.Count - 1);
        end;

        if LStack.Count = LLevel then
        begin
          LStack.Add(LNode);
        end
        else
        begin
          LStack[LLevel] := LNode;
        end;

        LDs.Next;
      end;
    finally
      EndUpdate;
    end;
  finally
    LStack.Free;
  end;
end;

procedure TDBTreeList.BuildTreeSelfRef;
begin
  var LDs := FDataLink.DataSet;

  // 필드가 없으면(오타 등) 예외 대신 경고 로그 후 조용히 종료한다.
  var LKeyFld := LDs.FindField(FKeyField);
  if LKeyFld = nil then
  begin
    TLog.Instance.Warn(Format('트리 구축: 필드 %s 를 찾을 수 없음', [FKeyField]), 'TreeList');
    Nodes.Clear;
    Exit;
  end;

  var LParFld := LDs.FindField(FParentField);
  if LParFld = nil then
  begin
    TLog.Instance.Warn(Format('트리 구축: 필드 %s 를 찾을 수 없음', [FParentField]), 'TreeList');
    Nodes.Clear;
    Exit;
  end;

  { 주의: 레코드를 한 번만 읽어(필드는 한 번 찾아 둔다) 부모 → 자식 목록을 만들고, 루트에서
    내려가며 노드를 만든다. 전체 O(n). 「부모가 준비된 레코드를 붙인다」를 반복하면 패스
    수만큼 O(n) 이 되풀이된다.
    형제 순서는 <b>데이터셋 순서</b>다. 사전(TDictionary) 열거 순서를 쓰면 해시에 따라
    갈려 같은 데이터도 레코드 수가 바뀌면 순서가 달라진다.
    같은 키가 둘 이상이면 자식은 뒤의 레코드 밑으로 간다(키 → 레코드 사전이 마지막 것을 남긴다). }
  var LFields := ResolveColumnFields;
  var LRootText := VarToStr(FRootValue);

  var LRecNos := TList<Integer>.Create;
  var LKeys := TList<string>.Create;
  // FNodeKeys 에는 AsString 을 적는다 — 부모 판정용 LKeys(VarToStr(Value))와 갈리는 타입이 있다.
  var LNodeKeys := TList<string>.Create;
  var LParents := TList<string>.Create;
  var LValues := TList<TTreeListRecord>.Create;
  var LKeyToRec := TDictionary<string, Integer>.Create;
  try
    LDs.First;
    while not LDs.Eof do
    begin
      var LKey := VarToStr(LKeyFld.Value);
      LKeyToRec.AddOrSetValue(LKey, LKeys.Count);
      LRecNos.Add(LDs.RecNo);
      LKeys.Add(LKey);
      LNodeKeys.Add(LKeyFld.AsString);
      LParents.Add(VarToStr(LParFld.Value));
      LValues.Add(ReadRowValues(LFields));
      LDs.Next;
    end;

    var LCount := LKeys.Count;

    { 자식 목록 — 레코드 순서를 지키는 연결 목록(첫 자식·다음 형제·마지막 자식). }
    var LFirstChild: TArray<Integer>;
    var LLastChild: TArray<Integer>;
    var LNextSibling: TArray<Integer>;
    SetLength(LFirstChild, LCount);
    SetLength(LLastChild, LCount);
    SetLength(LNextSibling, LCount);
    for var I := 0 to LCount - 1 do
    begin
      LFirstChild[I] := -1;
      LLastChild[I] := -1;
      LNextSibling[I] := -1;
    end;

    var LRoots := TList<Integer>.Create;
    try
      for var I := 0 to LCount - 1 do
      begin
        var LPar := LParents[I];
        var LParIdx := -1;

        // RootValue 판정: 부모값이 비었거나 RootValue 와 같거나 Key맵에 없으면 루트.
        if (LPar = '') or SameText(LPar, LRootText) or (not LKeyToRec.TryGetValue(LPar, LParIdx)) then
        begin
          LRoots.Add(I);
          Continue;
        end;

        if LLastChild[LParIdx] < 0 then
        begin
          LFirstChild[LParIdx] := I;
        end
        else
        begin
          LNextSibling[LLastChild[LParIdx]] := I;
        end;

        LLastChild[LParIdx] := I;
      end;

      var LBuilt: TArray<Boolean>;
      SetLength(LBuilt, LCount);

      BeginUpdate;
      try
        Nodes.Clear;

        { 루트마다 너비 우선으로 내려간다 — 재귀가 아니라 깊은 사슬에서도 스택이 넘치지 않는다. }
        var LQueueIdx := TList<Integer>.Create;
        var LQueueNode := TList<TTreeListNode>.Create;
        try
          for var LRoot in LRoots do
          begin
            LQueueIdx.Clear;
            LQueueNode.Clear;
            LBuilt[LRoot] := True;
            LQueueIdx.Add(LRoot);
            LQueueNode.Add(AddNodeWithValues(nil, LValues[LRoot], LRecNos[LRoot], True, LNodeKeys[LRoot]));

            var LHead := 0;
            while LHead < LQueueIdx.Count do
            begin
              var LIdx := LQueueIdx[LHead];
              var LNode := LQueueNode[LHead];
              Inc(LHead);

              var LChild := LFirstChild[LIdx];
              while LChild >= 0 do
              begin
                if not LBuilt[LChild] then
                begin
                  LBuilt[LChild] := True;
                  LQueueIdx.Add(LChild);
                  LQueueNode.Add(AddNodeWithValues(LNode, LValues[LChild], LRecNos[LChild], True, LNodeKeys[LChild]));
                end;

                LChild := LNextSibling[LChild];
              end;
            end;
          end;
        finally
          LQueueNode.Free;
          LQueueIdx.Free;
        end;

        // 순환/미아: 루트에서 닿지 않은 레코드는 루트로 폴백 + 로깅.
        for var I := 0 to LCount - 1 do
        begin
          if LBuilt[I] then
          begin
            Continue;
          end;

          AddNodeWithValues(nil, LValues[I], LRecNos[I], True, LNodeKeys[I]);
          TLog.Instance.Warn(Format('트리 구축: 부모 미해결 레코드 RecNo=%d 를 루트로 폴백', [LRecNos[I]]), 'TreeList');
        end;
      finally
        EndUpdate;
      end;
    finally
      LRoots.Free;
    end;
  finally
    LKeyToRec.Free;
    LValues.Free;
    LParents.Free;
    LNodeKeys.Free;
    LKeys.Free;
    LRecNos.Free;
  end;
end;

procedure TDBTreeList.DataLinkActiveChanged;
begin
  if FDataLink.Active then
  begin
    AutoCreateColumns;
    BuildTree;
  end
  else
  begin
    if FAutoColumns then
    begin
      Columns.Clear;
      FAutoColumns := False;
    end;

    Nodes.Clear;
    FBuiltCount := -1;
  end;

  Invalidate;
end;

function TDBTreeList.SeekNodeRecord(ANode: TTreeListNode): Boolean;
begin
  Result := False;

  var LDs := FDataLink.DataSet;
  if (LDs = nil) or not LDs.Active or (ANode = nil) then
  begin
    Exit;
  end;

  LDs.RecNo := ANode.Tag;

  { 주의: 노드는 지을 때의 <b>레코드 번호</b>를 들고 있다. 그 뒤로 데이터셋의 순서가 달라지면(정렬 변경, 건수가 같은
    재조회·필터 교체, 정렬 키 수정) 그 번호는 다른 레코드다 — 그대로 쓰면 다른 레코드를 고치거나 지운다.
    키 필드가 있으면 그 값으로 확인하고, 어긋났으면 키로 다시 찾는다. 다음 통지에서 트리를 다시 짓게 표시해 둔다. }
  var LKey: string;
  if (FKeyField = '') or not FNodeKeys.TryGetValue(ANode, LKey) then
  begin
    Exit(LDs.RecNo = ANode.Tag);
  end;

  var LKeyFld := LDs.FindField(FKeyField);
  if LKeyFld = nil then
  begin
    Exit(LDs.RecNo = ANode.Tag);
  end;

  if LKeyFld.AsString = LKey then
  begin
    Exit(True);
  end;

  FBuiltCount := -1;
  Result := LDs.Locate(FKeyField, LKey, []);
  if Result then
  begin
    ANode.Tag := LDs.RecNo;
  end;
end;

procedure TDBTreeList.DataLinkChanged;
begin
  var LDs := FDataLink.DataSet;

  { 편집·삽입 중에는 손대지 않는다 — 재구축은 커서를 옮겨 조기 Post 를 부르고, 편집 중인
    값은 ReadCell 이 라이브 필드에서 읽는다. }
  if (LDs <> nil) and LDs.Active and (LDs.State = dsBrowse) then
  begin
    { 레코드 수가 바뀌었으면 추가·삭제·필터다 — 노드의 Tag(RecNo)가 전부 어긋났으므로 다시 짓는다.
      같으면 값만 바뀐 것이고, Post·Cancel 뒤의 커서는 바로 그 레코드 위에 있다. }
    if (LDs.RecordCount >= 0) and (LDs.RecordCount <> FBuiltCount) then
    begin
      BuildTree;
    end
    else
    begin
      RefreshCurrentNode;
    end;
  end;

  Invalidate;
end;

function TDBTreeList.IsNodeRecord(ANode: TTreeListNode): Boolean;
begin
  var LDs := FDataLink.DataSet;
  if (ANode = nil) or (LDs = nil) or not LDs.Active then
  begin
    Exit(False);
  end;

  { SeekNodeRecord 와 같은 까닭으로 키가 있으면 키로 본다 }
  var LKey: string;
  var LKeyFld: TField := if FKeyField <> '' then LDs.FindField(FKeyField) else nil;
  if (LKeyFld <> nil) and FNodeKeys.TryGetValue(ANode, LKey) then
  begin
    Exit(LKeyFld.AsString = LKey);
  end;

  Result := LDs.RecNo = ANode.Tag;
end;

procedure TDBTreeList.DataLinkEditingChanged;
begin
  if FDataLink.Editing then
  begin
    FEditsRecord := FDataLink.DataSet.State = dsEdit;
    Exit;
  end;

  { 취소했다(Post 는 DataLinkUpdateData 가 먼저 셀을 넣는다). 남겨 두면 셀을 떠날 때 취소한 값이 들어간다. 다른 레코드의
    편집이 끝난 것이면 치던 셀은 그대로 둔다 — 트리는 현재 레코드가 아닌 노드도 고친다. }
  var LEdited := FEditsRecord;
  FEditsRecord := False;
  if LEdited and not FWriting and HoldsTyped and IsNodeRecord(VisibleNode(Row)) then
  begin
    RecordCancelled;
  end;
end;

procedure TDBTreeList.DataLinkUpdateData;
begin
  { Post 직전이다 — TGridDataBinder.DataLinkUpdateData 와 같다. 치던 셀이 다른 레코드의 것이면 이 Post 와 상관없다 }
  if FWriting or FPosting or not HoldsTyped or not IsNodeRecord(VisibleNode(Row)) then
  begin
    Exit;
  end;

  FPosting := True;
  try
    var LReason: string;
    if InputUnread(LReason) then
    begin
      DatabaseError(LReason);
    end;
  finally
    FPosting := False;
  end;
end;

procedure TDBTreeList.BeforeGiveUp;
begin
  { TGridDataBinder.EditBeforeGiveUp 와 같다: 셀은 떠날 때에야 레코드를 고치기 시작하므로, 먼저 편집 상태로 두어야
    취소 처리기의 DataSet.Cancel 이 할 일이 있다. 고치던 노드의 레코드로 옮긴다 }
  var LDs := FDataLink.DataSet;
  if not (dtEditing in FOptions) or (LDs = nil) or (LDs.State <> dsBrowse) or not EditorChanged then
  begin
    Exit;
  end;

  FWriting := True;
  try
    if SeekNodeRecord(VisibleNode(Row)) then
    begin
      FDataLink.Edit;
    end;
  finally
    FWriting := False;
  end;
end;

procedure TDBTreeList.DataLinkLayoutChanged;
begin
  if FDataLink.Active then
  begin
    AutoCreateColumns;
    BuildTree;
  end;

  Invalidate;
end;

function TDBTreeList.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;


procedure TDBTreeList.KeyDown(var Key: Word; Shift: TShiftState);
begin
  var LDs := FDataLink.DataSet;

  if (Key = VK_DELETE) and (ssCtrl in Shift) and (dtEditing in FOptions)
    and (LDs <> nil) and LDs.Active and (not LDs.IsEmpty) then
  begin
    var LConfirm := True;
    if dtConfirmDelete in FOptions then
    begin
      LConfirm := Vcl.Base.Forms.Application.MessageBox(PChar(SLang('dbtreelist.delete.confirm')),
        PChar(SLang('dbtreelist.delete.title')), MB_YESNO or MB_ICONQUESTION) = IDYES;
    end;

    if LConfirm then
    begin
      var LSel := Selected;
      if LSel <> nil then
      begin
        // 고른 노드의 레코드를 확실히 찾았을 때만 지운다 — 못 찾으면 다른 레코드를 지우게 된다.
        if SeekNodeRecord(LSel) then
        begin
          LDs.Delete;   // 레코드 수가 줄어 DataLinkChanged 가 재구축한다
        end;
      end;
    end;

    Key := 0;
    Exit;
  end;

  inherited;
end;

procedure TDBTreeList.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FDataLink <> nil) and (AComponent = DataSource) then
  begin
    DataSource := nil;
  end;
end;

function TDBTreeList.ReadCell(ANode: TTreeListNode; ACol: Integer): string;
begin
  // ANode 가 nil 이면 inherited(ANode.Cells 접근)로 위임 시 AV 이므로 즉시 빈 문자열 반환.
  if ANode = nil then
  begin
    Result := '';
    Exit;
  end;

  var LDs := FDataLink.DataSet;
  if (LDs = nil) or (not FDataLink.Active) then
  begin
    Result := inherited ReadCell(ANode, ACol);   // 노드 Cells 폴백
    Exit;
  end;

  // 편집/삽입 중인 현재 레코드는 RecNo 이동 없이 라이브 필드에서 읽는다
  // (이동하면 CheckBrowseMode 로 조기 Post 가 유발되므로 — Vcl.DBGrids.HandleGetCellText 참고).
  if (LDs.State in [dsEdit, dsInsert]) and (LDs.RecNo = ANode.Tag) then
  begin
    Result := '';
    if (ACol >= 0) and (ACol < Columns.Count) then
    begin
      var LFld := Columns[ACol].DataField;
      if LFld <> '' then
      begin
        var LF := LDs.FindField(LFld);
        if LF <> nil then
        begin
          Result := LF.DisplayText;
        end;
      end;
    end;

    Exit;
  end;

  { 주의: 그리기 중에 커서를 옮기지 않는다 — 셀 값은 구축 때 노드에 담아 두었고 바뀌면
    DataLinkChanged 가 고쳐 쓴다. 셀마다 RecNo 를 옮겨 읽으면 그린 뒤 데이터셋의
    현재 레코드가 마지막에 그린 행으로 가 있고(같은 데이터셋을 쓰는 다른 컨트롤이 따라
    움직인다), 그 이동의 통지가 다시 그리기를 불러 끝없이 돌 수도 있다. }
  Result := inherited ReadCell(ANode, ACol);
end;

procedure TDBTreeList.RefreshCurrentNode;
begin
  var LDs := FDataLink.DataSet;
  if LDs.IsEmpty then
  begin
    Exit;
  end;

  var LRecNo := LDs.RecNo;
  for var LNode in AllNodes do
  begin
    if LNode.Tag = LRecNo then
    begin
      var LValues := ReadRowValues(ResolveColumnFields);
      for var I := 0 to High(LValues.Texts) do
      begin
        LNode.Cells[I] := LValues.Texts[I];
      end;

      LNode.Values := LValues.Values;

      Exit;
    end;
  end;
end;

function TDBTreeList.IsRootValueStored: Boolean;
begin
  Result := not VarIsNull(FRootValue);
end;

procedure TDBTreeList.SetDataSource(AValue: TDataSource);
begin
  FDataLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDBTreeList.SetLevelField(const AValue: string);
begin
  if FLevelField = AValue then
  begin
    Exit;
  end;

  FLevelField := AValue;

  // 깊이 필드가 바뀌면 계층이 달라진다 — 키·부모 필드와 같이 다시 짓는다.
  if FDataLink.Active then
  begin
    BuildTree;
  end;
end;

procedure TDBTreeList.SetKeyField(const AValue: string);
begin
  if FKeyField = AValue then
  begin
    Exit;
  end;

  FKeyField := AValue;

  if FDataLink.Active then
  begin
    BuildTree;
  end;
end;

procedure TDBTreeList.SetParentField(const AValue: string);
begin
  if FParentField = AValue then
  begin
    Exit;
  end;

  FParentField := AValue;

  if FDataLink.Active then
  begin
    BuildTree;
  end;
end;

procedure TDBTreeList.WriteCell(ANode: TTreeListNode; ACol: Integer; const AText: string);
begin
  if not (dtEditing in FOptions) then
  begin
    Exit;
  end;

  var LDs := FDataLink.DataSet;
  if (LDs = nil) or (not LDs.Active) or (ANode = nil) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= Columns.Count) then
  begin
    Exit;
  end;

  var LFldName := Columns[ACol].DataField;
  if LFldName = '' then
  begin
    Exit;
  end;

  { 데이터셋이 Post 하며 묻는다: 그 Post 가 값을 넣고, 거부되면 그 Post 가 멈춘다 }
  if FPosting then
  begin
    var LPosted := LDs.FindField(LFldName);
    if LPosted <> nil then
    begin
      AssignFieldFromText(LPosted, Columns[ACol].ColumnType, AText);
    end;

    Exit;
  end;

  FWriting := True;
  try
    WriteRecord(ANode, LFldName, Columns[ACol].ColumnType, AText);
  finally
    FWriting := False;
  end;
end;

procedure TDBTreeList.WriteRecord(ANode: TTreeListNode; const AFieldName: string; AColumnType: TColumnType;
  const AText: string);
begin
  var LDs := FDataLink.DataSet;
  if not SeekNodeRecord(ANode) then
  begin
    Exit;
  end;

  if not FDataLink.Edit then
  begin
    Exit;
  end;

  { 주의: 글자를 필드 형으로 바꾸다 실패하거나(숫자 칸에 글자) Post 가 거부되면 편집을 거둔다. 남겨 두면 다음 셀을
    쓸 때의 커서 이동이 이 반쯤 고친 레코드를 확정해 버린다. }
  try
    var LField := LDs.FindField(AFieldName);
    if LField <> nil then
    begin
      AssignFieldFromText(LField, AColumnType, AText);
    end;

    // 노드 셀은 Post 의 통지(DataLinkChanged → RefreshCurrentNode)가 필드의 표시 글자로 고쳐 쓴다.
    LDs.Post;
  except
    LDs.Cancel;
    raise;
  end;
end;

{$ENDREGION}


{ ---- SCDbVerticalGrid ---- }


{$REGION 'TDBVertGridDataLink'}

constructor TDBVertGridDataLink.Create(AGrid: TDBVerticalGrid);
begin
  inherited Create;

  FGrid := AGrid;
end;

procedure TDBVertGridDataLink.ActiveChanged;
begin
  FGrid.DataLinkActiveChanged;
end;

procedure TDBVertGridDataLink.DataSetChanged;
begin
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FGrid.DataLinkChanged;
end;

procedure TDBVertGridDataLink.DataSetScrolled(ADistance: Integer);
begin
  FGrid.DataLinkScrolled;
end;

procedure TDBVertGridDataLink.EditingChanged;
begin
  if not Editing then
  begin
    FGrid.DataLinkCancelled;
  end;
end;

procedure TDBVertGridDataLink.LayoutChanged;
begin
  FGrid.DataLinkLayoutChanged;
end;

procedure TDBVertGridDataLink.UpdateData;
begin
  FGrid.DataLinkUpdateData;
end;

procedure TDBVertGridDataLink.RecordChanged(AField: TField);
begin
  FGrid.DataLinkRecordChanged(AField);
end;

{$ENDREGION}

{$REGION 'TDBVerticalGrid'}

constructor TDBVerticalGrid.Create(AOwner: TComponent);
begin
  inherited;

  FDataLink := TDBVertGridDataLink.Create(Self);
end;

destructor TDBVerticalGrid.Destroy;
begin
  { 커서를 먼저 놓는다 — 링크가 사라진 뒤에 커서가 데이터셋을 만지는 일이 없게. }
  ReleaseCursor;

  FreeAndNil(FDataLink);

  inherited;
end;

procedure TDBVerticalGrid.ReleaseCursor;
begin
  FCursor := nil;
  FCursorDataSet := nil;
end;

function TDBVerticalGrid.Cursor: IDataCursor;
begin
  var LDs := FDataLink.DataSet;
  if (LDs = nil) or not FDataLink.Active then
  begin
    Exit(nil);
  end;

  { 같은 DataSource 라도 DataSet 이 갈릴 수 있다 — 어댑터는 생성 시점의 데이터셋을
    붙들고 있으므로 바뀌었으면 새로 만든다. }
  if (FCursor = nil) or (FCursorDataSet <> LDs) then
  begin
    FCursor := TDataSetCursor.Create(LDs);
    FCursorDataSet := LDs;
  end;

  Result := FCursor;
end;

function TDBVerticalGrid.FieldIndexOfRow(ARow: Integer): Integer;
begin
  Result := -1;

  var LRow := RowAt(ARow);
  if (LRow = nil) or (LRow.DataField = '') then
  begin
    Exit;
  end;

  var LCursor := Cursor;
  if LCursor = nil then
  begin
    Exit;
  end;

  Result := LCursor.IndexOfField(LRow.DataField);
end;

function TDBVerticalGrid.RowsWritten: TBytes;
begin
  var Stream := TBytesStream.Create;
  try
    var Writer := TWriter.Create(Stream, 4096);
    try
      Writer.WriteCollection(Rows);
    finally
      Writer.Free;
    end;
    Result := Copy(Stream.Bytes, 0, Stream.Size);
  finally
    Stream.Free;
  end;
end;

procedure TDBVerticalGrid.KeepChangedRows;
begin
  if not FAutoRows or not (csDesigning in ComponentState) then
    Exit;
  var Now := RowsWritten;
  if (Length(Now) <> Length(FAutoRowsAsMade)) or not CompareMem(Pointer(Now), Pointer(FAutoRowsAsMade), Length(Now)) then
    FAutoRows := False;
end;

{ 필드에서 저절로 나온 행은 적지 않는다. 적으면 다음에 열 때 정해 둔 행이 되어, 필드가 바뀌어도 따라가지 않는다 }
function TDBVerticalGrid.IsRowsStored: Boolean;
begin
  KeepChangedRows;
  Result := inherited and not (FAutoRows and (csDesigning in ComponentState));
end;

procedure TDBVerticalGrid.AutoCreateRows;
begin
  var LDs := FDataLink.DataSet;
  if LDs = nil then
  begin
    Exit;
  end;

  KeepChangedRows;
  // 사용자가 직접 정의한 행(자동생성 아님)이 있으면 건드리지 않는다.
  if (Rows.Count > 0) and not FAutoRows then
  begin
    Exit;
  end;

  Rows.Clear;
  FAutoRows := True;

  for var I := 0 to LDs.FieldCount - 1 do
  begin
    var LField := LDs.Fields[I];
    if not LField.Visible then
    begin
      Continue;
    end;

    var LRow := Rows.AddRow(LField.DisplayLabel, LField.FieldName);
    LRow.ReadOnly := LField.ReadOnly;

    var LColumnType: TColumnType;
    var LEditorKind: TEditorKind;
    MapFieldToEditor(LField, LColumnType, LEditorKind);
    LRow.ColumnType := LColumnType;
    LRow.EditorKind := LEditorKind;

    if LField.EditMask <> '' then
    begin
      LRow.EditMask := LField.EditMask;
    end;

    if (LField is TNumericField) and (TNumericField(LField).DisplayFormat <> '') then
    begin
      LRow.DisplayFormat := TNumericField(LField).DisplayFormat;
    end
    else
    if (LField is TDateTimeField) and (TDateTimeField(LField).DisplayFormat <> '') then
    begin
      LRow.DisplayFormat := TDateTimeField(LField).DisplayFormat;
    end;
  end;

  if csDesigning in ComponentState then
    FAutoRowsAsMade := RowsWritten;
end;

procedure TDBVerticalGrid.RefreshRecordCount;
begin
  { 단일 모드는 값 열이 언제나 하나다 — 레코드 수를 따라갈 이유가 없다. }
  if LayoutStyle = vlsSingleRecord then
  begin
    Exit;
  end;

  var LCursor := Cursor;
  if LCursor = nil then
  begin
    RecordCount := 0;

    Exit;
  end;

  RecordCount := LCursor.RecordCount;
end;

function TDBVerticalGrid.GetCellText(ARow, ARecord: Integer): string;
begin
  var LCursor := Cursor;
  if LCursor = nil then
  begin
    { 데이터셋이 없으면 수동/가상 모드로 동작한다 — 디자인타임에도 모양을 볼 수 있어야 한다. }
    Exit(inherited GetCellText(ARow, ARecord));
  end;

  Result := '';

  var LFieldIndex := FieldIndexOfRow(ARow);
  if LFieldIndex < 0 then
  begin
    Exit;
  end;

  { 단일 모드는 언제나 현재 레코드를 본다. }
  if LayoutStyle = vlsSingleRecord then
  begin
    Exit(LCursor.GetAsString(LFieldIndex));
  end;

  if (ARecord < 0) or (ARecord >= LCursor.RecordCount) then
  begin
    Exit;
  end;

  { 주의: 편집·삽입 중인 <b>현재</b> 레코드는 이동 없이 라이브 값에서 읽는다. 사용자가 친 값은
    아직 확정되지 않아 임의 행 접근으로는 보이지 않는다. }
  if (LCursor.State in [dstEdit, dstInsert]) and (LCursor.RecNo = ARecord) then
  begin
    Exit(LCursor.GetAsString(LFieldIndex));
  end;

  { 페인트 중이면 바깥 스캔이 이미 열려 있어 여기 호출은 카운트만 올린다. 페인트 밖
    (편집기 시작 등)에서 들어온 경우에만 실제로 열고 닫힌다.
    주의: 위험한 이동(편집 중 다른 레코드)은 어댑터가 거부하므로 여기서 상태를 다시 보지 않는다. }
  LCursor.BeginScan;
  try
    Result := LCursor.GetAsStringAt(ARecord, LFieldIndex);
  finally
    LCursor.EndScan;
  end;
end;

function TDBVerticalGrid.HasOwnText(ARow: Integer): Boolean;
begin
  var LField := FieldIndexOfRow(ARow);
  Result := (LField >= 0) and Assigned(FDataLink.DataSet.Fields[LField].OnGetText);
end;

function TDBVerticalGrid.EditContext(ARow: Integer): TInplaceEditContext;
begin
  Result := inherited EditContext(ARow);

  var LField := FieldIndexOfRow(ARow);
  if LField >= 0 then
  begin
    AddFieldLimits(FDataLink.DataSet.Fields[LField], Result);
  end;
end;

function TDBVerticalGrid.ShownFormat(ARow: Integer): string;
begin
  var LField := FieldIndexOfRow(ARow);
  Result := if LField >= 0 then FieldDisplayFormat(FDataLink.DataSet.Fields[LField]) else '';
end;

function TDBVerticalGrid.ReadCellValue(ARow, ARecord: Integer; out AValue: TGridCellValue): Boolean;
begin
  AValue := Default(TGridCellValue);
  var LCursor := Cursor;
  var LField := FieldIndexOfRow(ARow);
  Result := (CursorValueKind(LCursor, LField) <> gvkText) and not HasOwnText(ARow);
  if not Result then
  begin
    Exit;
  end;

  { 현재 레코드와 편집 중인 레코드는 옮기지 않고 읽는다 — GetCellText 와 같다 }
  if (LayoutStyle = vlsSingleRecord) or
    ((LCursor.State in [dstEdit, dstInsert]) and (LCursor.RecNo = ARecord)) then
  begin
    AValue := CursorCellValue(LCursor, LField);
    Exit;
  end;

  AValue.Kind := gvkEmpty;
  if (ARecord < 0) or (ARecord >= LCursor.RecordCount) then
  begin
    Exit;
  end;

  LCursor.BeginScan;
  try
    AValue := CursorCellValue(LCursor, LField, ARecord);
  finally
    LCursor.EndScan;
  end;
end;

procedure TDBVerticalGrid.SetCellText(ARow, ARecord: Integer; const AText: string);
begin
  var LCursor := Cursor;
  if LCursor = nil then
  begin
    inherited SetCellText(ARow, ARecord, AText);

    Exit;
  end;

  if ReadOnly then
  begin
    Exit;
  end;

  var LRow := RowAt(ARow);
  if (LRow = nil) or LRow.ReadOnly then
  begin
    Exit;
  end;

  var LFieldIndex := FieldIndexOfRow(ARow);
  if LFieldIndex < 0 then
  begin
    Exit;
  end;

  { 단일 모드에서 고칠 대상은 화면에 보이는 그 레코드 — 곧 현재 레코드다. }
  var LTarget := ARecord;
  if LayoutStyle = vlsSingleRecord then
  begin
    LTarget := LCursor.RecNo;
  end;

  { 주의: 셀마다 새 바인딩을 만든다 — 하나를 캐시해 대상만 갈아 끼우면 들고 있던 참조가
    조용히 다른 셀을 가리킨다. 쓰기는 사용자가 셀을 확정할 때 한 번이라 부담이 없다. }
  var LBinding := LCursor.BindFieldAt(LTarget, LFieldIndex);
  if not LBinding.BeginEdit then
  begin
    { 계산·조회 필드나 읽기전용 소스 — 조용히 삼키면 "입력이 사라지는" 것으로 보인다. }
    TLog.Instance.Warn(System.SysUtils.Format('셀을 편집할 수 없어 입력을 버렸다: %s (레코드 %d)',
      [LRow.DataField, LTarget]), 'DBVGRID');

    Exit;
  end;

  try
    AssignBindingFromText(LBinding, LRow.ColumnType, AText, FormatSettings);

    { 값은 이미 레코드에 들어갔다. 여기서 Post 하지 않는 것이 요점 — 행을 옮길 때마다
      확정되면 여러 필드를 채우는 삽입 레코드가 첫 입력만으로 나간다. }
    LBinding.CommitRecord;
  except
    on E: Exception do
    begin
      TLog.Instance.Error(System.SysUtils.Format('셀 편집 반영 실패: %s = "%s" (%s: %s)',
        [LRow.DataField, AText, E.ClassName, E.Message]), 'DBVGRID');
      raise;
    end;
  end;
end;

procedure TDBVerticalGrid.Paint;
begin
  var LCursor := Cursor;
  if LCursor = nil then
  begin
    inherited;

    Exit;
  end;

  var LWasReading := FReadingCells;

  FReadingCells := True;
  LCursor.BeginScan;
  try
    inherited;
  finally
    LCursor.EndScan;
    FReadingCells := LWasReading;
  end;
end;

procedure TDBVerticalGrid.DataLinkActiveChanged;
begin
  if FDataLink.Active then
  begin
    AutoCreateRows;
  end
  else
  begin
    { 닫힌 데이터셋을 붙든 커서를 남겨 두지 않는다. }
    ReleaseCursor;

    KeepChangedRows;
    if FAutoRows then
    begin
      Rows.Clear;
      FAutoRows := False;
    end;
  end;

  RefreshRecordCount;
  Invalidate;
end;

procedure TDBVerticalGrid.DataLinkChanged;
begin
  if FReadingCells then
  begin
    Exit;
  end;

  RefreshRecordCount;
  Invalidate;
end;

procedure TDBVerticalGrid.DataLinkLayoutChanged;
begin
  if FReadingCells then
  begin
    Exit;
  end;

  if FDataLink.Active then
  begin
    AutoCreateRows;
  end;

  RefreshRecordCount;
  Invalidate;
end;

procedure TDBVerticalGrid.DataLinkUpdateData;
begin
  if FReadingCells then
  begin
    Exit;
  end;

  { Post 직전이다 — TGridDataBinder.DataLinkUpdateData 와 같다 }
  var LReason: string;
  if InputUnread(LReason) then
  begin
    DatabaseError(LReason);
  end;
end;

procedure TDBVerticalGrid.DataLinkCancelled;
begin
  if not FReadingCells then
  begin
    RecordCancelled;
  end;
end;

procedure TDBVerticalGrid.BeforeGiveUp;
begin
  { TGridDataBinder.EditBeforeGiveUp 와 같다. 여러 레코드를 펼친 그리드는 고치는 열이 현재 레코드가 아닐 수 있어 그대로 둔다 }
  if (LayoutStyle = vlsSingleRecord) and FDataLink.Active and not FDataLink.Editing and EditorChanged then
  begin
    FDataLink.Edit;
  end;
end;

procedure TDBVerticalGrid.DataLinkRecordChanged(AField: TField);
begin
  if FReadingCells then
  begin
    Exit;
  end;

  Invalidate;
end;

procedure TDBVerticalGrid.DataLinkScrolled;
begin
  if FReadingCells then
  begin
    Exit;
  end;

  { 단일 모드는 현재 레코드가 곧 화면 내용이라 이동만으로 전부 다시 그려야 한다. }
  Invalidate;
end;

procedure TDBVerticalGrid.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FDataLink <> nil) and (AComponent = DataSource) then
  begin
    DataSource := nil;
  end;
end;

function TDBVerticalGrid.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

procedure TDBVerticalGrid.SetDataSource(AValue: TDataSource);
begin
  { 소스가 갈리면 커서를 먼저 놓는다 — 어댑터가 옛 데이터셋을 붙들고 있게 두지 않는다. }
  ReleaseCursor;

  FDataLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;

  RefreshRecordCount;
  Invalidate;
end;

{$ENDREGION}


initialization
  { Vcl.DBGrids }

  { the form file finds them by name (the palette's Data Controls page; the data source and the in-memory dataset
    they are bound to: Data Access) }
  RegisterClasses([TDataSource, TMemoryDataSet, TDBGrid]);


end.
