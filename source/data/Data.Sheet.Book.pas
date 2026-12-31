unit Data.Sheet.Book;

{ A workbook: its sheets with their cells, styles and sizes, the calculation of what depends on what, and the steps that
  can be taken back. No screen: a service can fill one in, work it out and write it (Data.Sheet.Xlsx). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Lang,
  Data.Sheet.Types,
  Data.Sheet.Formulas,
  Data.Sheet.Tables,
  Data.Sheet.TableStyles,
  Data.Sheet.Filters,
  Data.Sheet.Calc;
{$ENDREGION}

resourcestring
  SSheetBadFormula = '수식이 올바르지 않습니다.';
  SSheetPartOfArray = '배열 수식의 일부만 바꿀 수 없습니다.';
  SSheetBadName = '시트 이름으로 쓸 수 없습니다: %s';
  SSheetNameTaken = '같은 이름의 시트가 있습니다: %s';
  SSheetLast = '시트가 하나는 있어야 합니다.';
  SSheetFull = '시트의 끝에 있는 셀이 밀려나 넣을 수 없습니다.';
  SSheetTableName = '표';
  SSheetTableColumn = '열';
  SSheetTableBadName = '표 이름으로 쓸 수 없습니다: %s';
  SSheetTableHeader = '표의 머리글 행만 지울 수 없습니다.';
  SSheetTableTotal = '요약';
  SSheetTableMeets = '표가 다른 표나 병합된 셀과 겹칩니다.';
  SSheetNothingToFilter = '선택한 범위에는 적용할 수 없습니다. 데이터가 있는 셀을 고르고 다시 시도하세요.';
  SSheetMergeCut = '병합된 셀의 일부만 옮길 수 없습니다.';
  SSheetLosses = '저장하면 이 파일의 다음 내용이 없어집니다: %s. 다른 이름으로 저장하십시오.';
  SSheetLossChart = '차트';
  SSheetLossPicture = '그림';
  SSheetLossConditional = '조건부 서식';
  SSheetLossValidation = '데이터 유효성 검사';
  SSheetLossLink = '하이퍼링크';
  SSheetLossProtection = '시트 보호';
  SSheetLossMacros = '매크로';
  SSheetLossComments = '메모';
  SSheetLossPivot = '피벗 테이블';
  SSheetLossSlicer = '슬라이서';
  SSheetLossSparkline = '스파크라인';
  SSheetLossOther = '그 밖의 내용';

type
  { with the row of the formula, -1 when it has none }
  TPlacedTableMap = reference to procedure(var AReference: TTableReference; ARow: Integer);

  { what the looks of a table are made of }
  TShownTable = record
    HasStyle: Boolean;
    Style: TTableStyle;
    Options: TTableOptions;
    { which of the rows to be seen each row of the data is }
    SeenRows: TArray<Integer>;
  end;

  { the filter of a table, or the one a sheet can have besides }
  TSheetFilter = record
    { which one of the sheet; -1 none }
    Table: Integer;
    { with the row of the buttons, without totals }
    Area: TSheetArea;
    Columns: TArray<TFilterColumn>;
    { the column of the sheet that was sorted by; -1 none }
    SortedBy: Integer;
    IsFalling: Boolean;
    { it lets only some rows through }
    function IsOn: Boolean;
    { of a column of the sheet; False when there is none }
    function Find(ACol: Integer; out AColumn: TFilterColumn): Boolean;
    function HasButton(ACol: Integer): Boolean;
  end;

  TSheet = class;
  TSheetBook = class;

  TFormulaState = (fsReady, fsWaiting, fsWorking);

  TSheetPlace = record
    Sheet: TSheet;
    Area: TSheetArea;
  end;

  { the formula of a cell, or of all the cells of an array formula }
  TSheetFormula = class
  public
    { without '=' }
    Text: string;
    { nil when it is of a kind that is not known here: the value the file had stays }
    Tree: TFormulaTree;
    IsForeign: Boolean;
    Sheet: TSheet;
    { its first cell, and those of an array formula }
    Area: TSheetArea;
    IsArray: Boolean;
    { worked out item by item for one value }
    IsByItem: Boolean;
    IsVolatile: Boolean;
    IsSubtotal: Boolean;
    IsAlive: Boolean;
    { it reads itself, through others or not }
    IsCircle: Boolean;
    State: TFormulaState;
    { it stands among those to be worked out next }
    IsPending: Boolean;
    { what it asked for on the way led back to it: only what it cannot do without goes before it }
    IsStrict: Boolean;
    Sources: TArray<TSheetPlace>;
    ListAt: Integer;
    destructor Destroy; override;
  end;

  TSheetCell = class
  public
    Value: TSheetValue;
    Formula: TSheetFormula;
    Style: Integer;
  end;

  { how a row or a column looks }
  TSheetLine = record
    { in pixels of 96 dpi; 0 the usual }
    Size: Integer;
    IsHidden: Boolean;
    { of cells that are not there yet; 0 none }
    Style: Integer;
    { of a row without a Size: as tall as its texts made it when it was last seen; 0 the usual }
    Seen: Integer;
  end;

  TSheetLayout = record
    Rows: TArray<TSheetLine>;
    Columns: TArray<TSheetLine>;
    Merges: TArray<TSheetArea>;
    FrozenRows: Integer;
    FrozenCols: Integer;
    HidesGrid: Boolean;
    Tables: TArray<TSheetTable>;
    { the filter that is not of a table: its place, the conditions and the sorting as a file has them }
    HasFilter: Boolean;
    FilterArea: TSheetArea;
    FilterXml: string;
    SortXml: string;
    function Copied: TSheetLayout;
  end;

  { a named style of a file, for the cells and tables that speak of it }
  TNamedStyle = record
    Name: string;
    Style: Integer;
    { of a file, as they stand there }
    Attributes: string;
    { which parts of its look it is for }
    Applies: string;
  end;

  { a cell apart from its sheet }
  TCellState = record
    IsThere: Boolean;
    Value: TSheetValue;
    HasFormula: Boolean;
    Formula: string;
    { rows and columns of an array formula; 0 it is none }
    ArrayRows: Integer;
    ArrayCols: Integer;
    IsForeign: Boolean;
    Style: Integer;
  end;

  TSheetWatch = class;

  TSheet = class(TSheetCells)
  strict private
    FBook: TSheetBook;
    FName: string;
    FRows: TArray<TArray<TSheetCell>>;
    FRowCount: Integer;
    FColCount: Integer;
    FNothing: TSheetValue;
    FTabColor: Integer;
    FPageXml: string;
    FDefaultRowHeight: Integer;
    FDefaultColWidth: Integer;
    function GetText(ARow, ACol: Integer): string;
    procedure SetText(ARow, ACol: Integer; const AText: string);
    function GetValue(ARow, ACol: Integer): TSheetValue;
    procedure SetValue(ARow, ACol: Integer; const AValue: TSheetValue);
    function GetFormula(ARow, ACol: Integer): string;
    procedure SetFormula(ARow, ACol: Integer; const AText: string);
    function GetStyle(ARow, ACol: Integer): TSheetStyle;
  private
    FLayout: TSheetLayout;
    { how each table looks; made anew when the layout has changed }
    FShownTables: TArray<TShownTable>;
    FFilters: TArray<TSheetFilter>;
    FHasFilters: Boolean;
    FWatch: TSheetWatch;
    { the raw cells: nothing is remembered or worked out }
    function Need(ARow, ACol: Integer): TSheetCell;
    procedure Drop(ARow, ACol: Integer);
    procedure Shift(AIsRows: Boolean; AAt, ACount: Integer);
    procedure CountUsed;
    procedure SetTitle(const AName: string);
    procedure SetSeenHeight(ARow, AHeight: Integer);
    procedure ShowTable(ATable: Integer);
    procedure SetLayout(const ALayout: TSheetLayout);
  public
    constructor Create(ABook: TSheetBook; const AName: string);
    destructor Destroy; override;

    function ValueAt(ARow, ACol: Integer): PSheetValue; override;
    function UsedRows: Integer; override;
    function UsedCols: Integer; override;
    function IsSubtotal(ARow, ACol: Integer): Boolean; override;
    function IsHiddenRow(ARow: Integer): Boolean; override;
    function IsFiltered: Boolean; override;
    function HasFormula(ARow, ACol: Integer): Boolean; override;
    function IsReady(ARow, ACol: Integer): Boolean; override;

    { nil where nothing is }
    function CellAt(ARow, ACol: Integer): TSheetCell;
    function StyleIndexAt(ARow, ACol: Integer): Integer;
    { as the cell shows it }
    { its style over that of the table it is in }
    function LookAt(ARow, ACol: Integer): TSheetStyle;
    { False when it looks as every empty cell does }
    function HasLook(ARow, ACol: Integer): Boolean;
    function ShownText(ARow, ACol: Integer): string; overload;
    function ShownText(ARow, ACol: Integer; out AColor: Integer): string; overload;
    { the merged cells around it, or itself }
    function MergeAt(ARow, ACol: Integer): TSheetArea;
    { AArea with all the merged cells it touches }
    function WidenedArea(const AArea: TSheetArea): TSheetArea;
    { the cells around it with something in them, up to the next empty row and column }
    function RegionAt(ARow, ACol: Integer): TSheetArea;
    function Filters: TArray<TSheetFilter>;
    { the one with a button in the cell }
    function FilterAt(ARow, ACol: Integer; out AFilter: TSheetFilter): Boolean;
    { the parts of AArea that are to be seen while a filter is on; all of it when none is }
    function SeenParts(const AArea: TSheetArea): TArray<TSheetArea>;
    { from A1 to the last cell with something in it }
    function UsedArea: TSheetArea;

    { as it is typed: '=A1*2', '1,234', '12%', '2026-12-26'. A wrong formula raises ESpreadsheet }
    property Text[ARow, ACol: Integer]: string read GetText write SetText;
    property Value[ARow, ACol: Integer]: TSheetValue read GetValue write SetValue;
    { without '=' ; '' none }
    property Formula[ARow, ACol: Integer]: string read GetFormula write SetFormula;
    property Style[ARow, ACol: Integer]: TSheetStyle read GetStyle;
    property Name: string read FName;
    property Book: TSheetBook read FBook;
    property Layout: TSheetLayout read FLayout;
    { the color of its tab }
    property TabColor: Integer read FTabColor write FTabColor;
    { how a file has it printed: margins, paper, headings }
    property PageXml: string read FPageXml write FPageXml;

    function RowHeight(ARow: Integer): Integer;
    function ColWidth(ACol: Integer): Integer;
    function IsHiddenCol(ACol: Integer): Boolean;
    property SeenHeight[ARow: Integer]: Integer write SetSeenHeight;
    property DefaultRowHeight: Integer read FDefaultRowHeight write FDefaultRowHeight;
    property DefaultColWidth: Integer read FDefaultColWidth write FDefaultColWidth;
  end;

  { a place of many cells and all the formulas that read it }
  TWatchedArea = class
  public
    Area: TSheetArea;
    Formulas: TList<TSheetFormula>;
    { the round in which its formulas were found }
    Round: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  { the places in a column; those whose formulas were found in this round are left out }
  TWatchedColumn = class
  public
    Areas: TList<TWatchedArea>;
    Left: TArray<TWatchedArea>;
    LeftCount: Integer;
    Round: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  { which formulas read which cells of a sheet }
  TSheetWatch = class
  strict private
    FCells: TObjectDictionary<Int64, TList<TSheetFormula>>;
    { places of more cells: each once, and by column }
    FAreas: TObjectDictionary<string, TWatchedArea>;
    FColumns: TObjectList<TWatchedColumn>;
    FWide: TWatchedColumn;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(AFormula: TSheetFormula; const AArea: TSheetArea);
    { the formulas that read the cell and do not wait. The formulas of a place come once in a round: they wait then until
      it is over }
    procedure Collect(ARow, ACol, ARound: Integer; AFound: TList<TSheetFormula>);
  end;

  TSheetName = record
    Name: string;
    Text: string;
    { nil the whole workbook's }
    Sheet: TSheet;
    IsHidden: Boolean;
  end;

  TCellRecord = record
    Sheet: TSheet;
    Row: Integer;
    Col: Integer;
    Before: TCellState;
    After: TCellState;
  end;

  TChangeKind = (ckCell, ckLayout, ckShift, ckNames);

  TSheetChange = class
  public
    Kind: TChangeKind;
    Sheet: TSheet;
    Cell: TCellRecord;
    LayoutBefore: TSheetLayout;
    LayoutAfter: TSheetLayout;
    { of a shift: rows or columns that came or went, the cells that went with them, the formulas that changed }
    IsRows: Boolean;
    At: Integer;
    Count: Integer;
    Lost: TArray<TCellRecord>;
    Formulas: TArray<TCellRecord>;
    NamesBefore: TArray<TSheetName>;
    NamesAfter: TArray<TSheetName>;
  end;

  TChangeStep = class
  public
    Changes: TObjectList<TSheetChange>;
    { where it happened }
    Sheet: TSheet;
    Area: TSheetArea;
    constructor Create;
    destructor Destroy; override;
  end;

  { a part of a file that goes into the next one as it is }
  TSheetFilePart = record
    Name: string;
    Data: TBytes;
  end;

  TStyleChange = reference to procedure(var AStyle: TSheetStyle);
  TLineChange = reference to procedure(var ALine: TSheetLine);
  TBorderPlace = (bpAll, bpOutline, bpInside, bpTop, bpBottom, bpLeft, bpRight, bpNone);
  { the lines around cells and those between them }
  TSheetEdge = (seTop, seBottom, seLeft, seRight, seInnerRows, seInnerCols);
  TPasteKind = (pkAll, pkValues, pkFormulas, pkStyles);

  { copied cells, as they were }
  TSheetClip = class
  public
    Sheet: TSheet;
    Area: TSheetArea;
    { those of the sheet its cells are of }
    Rows: TArray<Integer>;
    Cells: TArray<TCellState>;
    Merges: TArray<TSheetArea>;
    IsCut: Boolean;
    { as it goes to the clipboard: rows of texts with tabs between them }
    Text: string;
  end;

  TPendingFormula = record
    Formula: TSheetFormula;
    { the one begun before it cannot do without it; else it stands near one that is wanted }
    IsWanted: Boolean;
  end;

  TSheetBook = class
  strict private type
    THost = class(TFormulaHost)
    public
      Book: TSheetBook;
      function FindSheet(const AName: string): TSheetCells; override;
      function SheetNameOf(ACells: TSheetCells): string; override;
      function FindName(const AName: string; ACells: TSheetCells): TFormulaTree; override;
      function FindTable(const AReference: TTableReference; ACells: TSheetCells; ARow: Integer; out AFound: TSheetCells;
        out AArea: TSheetArea): string; override;
      function CurrentTime: TDateTime; override;
    end;
  strict private
    FSheets: TObjectList<TSheet>;
    FStyles: TList<TSheetStyle>;
    FStyleKeys: TDictionary<string, Integer>;
    FNames: TArray<TSheetName>;
    FNameTrees: TObjectDictionary<string, TFormulaTree>;
    { by the sheet that asks and the name; nil for one that is not there }
    FKnownNames: TDictionary<string, TFormulaTree>;
    { by its name in capitals, the sheet and which of its tables }
    FKnownTables: TDictionary<string, TPair<TSheet, Integer>>;
    FGrowsTables: Boolean;
    FFileStyles: string;
    FNamedStyles: TArray<TNamedStyle>;
    FThemeColors: TThemeColors;
    { by name in capitals: those of the file, and the built-in ones that were asked for }
    FTableStyles: TDictionary<string, TTableStyle>;
    FHost: THost;
    FCalculator: TFormulaCalculator;
    FFormulas: TList<TSheetFormula>;
    FDead: TObjectList<TSheetFormula>;
    FWaiting: TList<TSheetFormula>;
    { goes up with each calculation }
    FRound: Integer;
    { those to be worked out next, the last first, and where among them those stand that have been begun }
    FPending: TArray<TPendingFormula>;
    FPendingCount: Integer;
    FBegun: TArray<Integer>;
    FBegunCount: Integer;
    { the formula at work, the first cell it asked for that was not ready, and the others }
    FReader: TSheetFormula;
    FMissed: TSheetFormula;
    FNearby: TList<TSheetFormula>;
    FCircles: TList<TSheetFormula>;
    FIsIterating: Boolean;
    FMaxIterations: Integer;
    FMaxChange: Double;
    FTime: TDateTime;
    FUndo: TObjectList<TChangeStep>;
    FRedo: TObjectList<TChangeStep>;
    FStep: TChangeStep;
    FDepth: Integer;
    FLoading: Integer;
    FIsModified: Boolean;
    FHasCircle: Boolean;
    FNeedsRelink: Boolean;
    FActiveAt: Integer;
    FLosses: TArray<string>;
    FLossesOf: string;
    FDropsLosses: Boolean;
    FTheme: TArray<TSheetFilePart>;
    FThemeFonts: array[Boolean] of string;
    FOnChange: TNotifyEvent;
    function GetThemeFont(AIsMajor: Boolean): string;
    procedure SetThemeFont(AIsMajor: Boolean; const AName: string);
    procedure Bury(AFormula: TSheetFormula);
    procedure FindSources(AFormula: TSheetFormula);
    procedure Watch(AFormula: TSheetFormula);
    procedure RelinkAll;
    procedure Await(AFormula: TSheetFormula);
    procedure Spread;
    procedure Touch(ASheet: TSheet; ARow, ACol: Integer);
    procedure WorkOut(AFormula: TSheetFormula);
    function WorkOne(AFormula: TSheetFormula): Boolean;
    procedure AddPending(AFormula: TSheetFormula; AIsWanted: Boolean);
    procedure DropPending(ADownTo: Integer; AIsCircle: Boolean);
    procedure LeadBack(ATo: TSheetFormula);
    procedure Iterate;
    procedure Recalculate;
    procedure Put(ASheet: TSheet; ARow, ACol: Integer; const AState: TCellState);
    procedure Write(ASheet: TSheet; ARow, ACol: Integer; const AState: TCellState);
    procedure WriteLayout(ASheet: TSheet; const ALayout: TSheetLayout);
    { gives it the layout; what leaves out hidden rows is worked out anew when others are hidden }
    procedure PutLayout(ASheet: TSheet; const ALayout: TSheetLayout);
    { hides the rows the filter does not let through and shows the others }
    procedure Sift(ASheet: TSheet; var ALayout: TSheetLayout; ATable: Integer);
    procedure ShowFiltered(var ALayout: TSheetLayout; const AArea: TSheetArea);
    procedure DropFilter(var ALayout: TSheetLayout);
    function ShiftBelow(ASheet: TSheet; ARow, ALeft, ARight: Integer; AIsDown: Boolean): Boolean;
    function IsFree(ASheet: TSheet; const AArea: TSheetArea): Boolean;
    function TotalOf(const ATable: TSheetTable; ACol, AWay: Integer): string;
    procedure TypeTotal(ASheet: TSheet; ARow, ACol: Integer; const AText: string);
    { what is written below a filter belongs to it }
    procedure GrowFilter(ASheet: TSheet; var ALayout: TSheetLayout);
    procedure CheckArrays(ASheet: TSheet; const AArea: TSheetArea);
    procedure ShiftCells(ASheet: TSheet; AIsRows: Boolean; AAt, ACount: Integer);
    procedure ShiftLines(ASheet: TSheet; AIsRows: Boolean; AAt, ACount: Integer);
    procedure Replay(AStep: TChangeStep; AIsBack: Boolean);
    procedure ChangeLines(ASheet: TSheet; AIsRows: Boolean; AFirst, ALast: Integer; const AChange: TLineChange);
    procedure CheckSheetName(const AName: string; AExcept: TSheet);
    procedure SetFormulaText(ASheet: TSheet; ARow, ACol: Integer; const AText: string);
    procedure MapFormulas(const AMap: TFunc<TSheetFormula, string>);
    function UsualFormat(AFormula: TSheetFormula): string;
    procedure NamesChanged;
    procedure SetThemeColors(const AColors: TThemeColors);
    procedure TablesChanged(const ABefore, AAfter: TSheetLayout);
    function PlaceOfTable(const AReference: TTableReference; ASheet: TSheet; ARow: Integer; out APlace: TSheetPlace): string;
    { with the names of the tables as they are; False when it speaks of one that is not there }
    function OwnTables(var AText: string; ASheet: TSheet; ARow, ACol: Integer): Boolean;
    { the formulas, the names and the columns that speak of the table AName }
    procedure ChangeTableFormulas(const AName: string; const AMap: TTableMap);
    procedure ChangePlacedFormulas(const AName: string; const AMap: TPlacedTableMap);
    { the formulas of the columns of all tables: AMap gets the text, the name of the sheet and the row }
    procedure ChangeColumnFormulas(const AMap: TFunc<string, string, Integer, string>; AIsStep: Boolean);
    { the tables that lie in AArea go; IsLost: what speaks of them has lost them }
    function TakeTables(ASheet: TSheet; const AArea: TSheetArea; AIsLost: Boolean): TArray<TSheetTable>;
    procedure FollowHeaders;
    procedure GrowTable(ASheet: TSheet; ARow, ACol: Integer);
    { nil: the whole table is gone }
    procedure LoseColumns(const ATable: string; const AColumns: TArray<string>);
    function FreeTableName(const AName: string): string;
  private
    { a value was asked for that is not ready; False when no formula did }
    function Miss(AFormula: TSheetFormula): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    { without a sheet; for a reader }
    procedure Clear;
    { one empty sheet }
    procedure StartNew;

    { ---- sheets ---- }
    function SheetCount: Integer;
    function Sheet(AAt: Integer): TSheet;
    function IndexOf(ASheet: TSheet): Integer;
    { nil when there is none }
    function FindSheet(const AName: string): TSheet;
    { '' gives it the next free name }
    function AddSheet(const AName: string = ''; AAt: Integer = -1): TSheet;
    procedure DeleteSheet(ASheet: TSheet);
    procedure RenameSheet(ASheet: TSheet; const AName: string);
    procedure MoveSheet(ASheet: TSheet; AAt: Integer);
    function CopySheet(ASheet: TSheet): TSheet;

    { ---- styles ---- }
    function StyleAt(AIndex: Integer): TSheetStyle;
    function StyleCount: Integer;
    { of a style like this, a new one when there is none }
    function StyleIndex(const AStyle: TSheetStyle): Integer;

    property NamedStyles: TArray<TNamedStyle> read FNamedStyles write FNamedStyles;

    { the theme the file had and what belongs to it, for the one that is written }
    property Theme: TArray<TSheetFilePart> read FTheme write FTheme;
    property ThemeFont[AIsMajor: Boolean]: string read GetThemeFont write SetThemeFont;
    { its font is still that of the theme }
    function HasThemeFont(const AStyle: TSheetStyle): Boolean;

    { ---- names ---- }
    procedure SetName(const AName, AText: string; ASheet: TSheet = nil; AIsHidden: Boolean = False);
    procedure DeleteName(const AName: string);
    property Names: TArray<TSheetName> read FNames;
    function FindNameTree(const AName: string; ASheet: TSheet): TFormulaTree;

    { ---- tables; their columns have the names that stand in their header cells ---- }
    { nil in ASheet when there is none }
    function FindTable(const AName: string; out ASheet: TSheet; out ATable: TSheetTable): Boolean;
    { a first row of texts, over something else or bolder }
    function HasHeading(ASheet: TSheet; const AArea: TSheetArea): Boolean;
    { the last row of a table, with what it had before or else a total of the last column; below it the cells make room }
    procedure ShowTotals(ASheet: TSheet; ATable: Integer; AIsShown: Boolean = True; ASumsOnly: Boolean = False);
    { the sum of a column in the last row, which comes when it is not there }
    procedure SumBelowTable(ASheet: TSheet; ATable, ACol: Integer);
    { the formula of a cell goes to its whole column of a table, when nothing else is there; False when it does not }
    function FillTableColumn(ASheet: TSheet; ARow, ACol: Integer): Boolean;
    { '' gives it the next free name; without AHasHeader a row of names comes above }
    procedure AddTable(ASheet: TSheet; const AArea: TSheetArea; const AName: string = ''; AHasTotals: Boolean = False; AHasHeader: Boolean = True);
    { the cells stay as they are and look, with the style of the table as their own; what speaks of it speaks of its cells }
    procedure ConvertToRange(ASheet: TSheet; ATable: Integer);
    { what is typed right below or beside a table becomes a part of it }
    property GrowsTables: Boolean read FGrowsTables write FGrowsTables;
    { what the style part of the file had for its tables, as it stands there }
    property FileStyles: string read FFileStyles write FFileStyles;
    property ThemeColors: TThemeColors read FThemeColors write SetThemeColors;
    function FindTableStyle(const AName: string; out AStyle: TTableStyle): Boolean;
    procedure AddTableStyle(const AName: string; const AStyle: TTableStyle);

    { ---- filters; ATable is one of the sheet, -1 the filter of the sheet itself ---- }
    { over AArea, or the cells around it when it is one; that of a table when it is in one }
    procedure AddFilter(ASheet: TSheet; const AArea: TSheetArea);
    { all rows are to be seen again }
    procedure DeleteFilter(ASheet: TSheet; ATable: Integer = -1);
    { in the place of the one the column has; with fkNone it has none then }
    procedure SetFilterColumn(ASheet: TSheet; ATable: Integer; const AColumn: TFilterColumn);
    { the buttons stay }
    procedure ClearFilter(ASheet: TSheet; ATable: Integer = -1);
    { once more, over what is in the cells now }
    procedure ApplyFilter(ASheet: TSheet; ATable: Integer = -1);
    { what can be chosen in a column of the sheet: of the rows the other columns let through }
    function FilterItems(ASheet: TSheet; ATable, ACol: Integer): TArray<TFilterItem>;
    procedure SortFilter(ASheet: TSheet; ATable, ACol: Integer; AIsFalling: Boolean);

    { ---- changes; all of them between BeginChange and EndChange are one step ---- }
    procedure BeginChange;
    procedure EndChange;
    function CellState(ASheet: TSheet; ARow, ACol: Integer): TCellState;
    { as it is typed; False when the formula is wrong }
    function TypeIn(ASheet: TSheet; ARow, ACol: Integer; const AText: string): Boolean;
    { the formula of all the cells of AArea together }
    procedure SetArrayFormula(ASheet: TSheet; const AArea: TSheetArea; const AText: string);
    { what stands in an editor for the cell }
    function EditText(ASheet: TSheet; ARow, ACol: Integer): string;
    procedure SetCellValue(ASheet: TSheet; ARow, ACol: Integer; const AValue: TSheetValue);
    procedure ClearContents(ASheet: TSheet; const AArea: TSheetArea);
    { their styles too }
    procedure ClearAll(ASheet: TSheet; const AArea: TSheetArea);
    procedure ChangeStyle(ASheet: TSheet; const AArea: TSheetArea; const AChange: TStyleChange);
    { without the rows a filter hides }
    procedure ChangeSeenStyle(ASheet: TSheet; const AArea: TSheetArea; const AChange: TStyleChange);
    procedure SetBorders(ASheet: TSheet; const AArea: TSheetArea; APlace: TBorderPlace; ABorder: TSheetBorderStyle = slThin;
      AColor: Integer = 0);
    procedure SetEdge(ASheet: TSheet; const AArea: TSheetArea; AEdge: TSheetEdge; const ABorder: TSheetBorder);
    { False when it is not the same all along }
    function EdgeOf(ASheet: TSheet; const AArea: TSheetArea; AEdge: TSheetEdge; out ABorder: TSheetBorder): Boolean;
    { of the cells of AArea, each once }
    function StylesIn(ASheet: TSheet; const AArea: TSheetArea): TArray<Integer>;
    procedure SetRowHeight(ASheet: TSheet; AFirst, ALast, AHeight: Integer);
    procedure SetColWidth(ASheet: TSheet; AFirst, ALast, AWidth: Integer);
    procedure HideRows(ASheet: TSheet; AFirst, ALast: Integer; AIsHidden: Boolean = True);
    procedure HideCols(ASheet: TSheet; AFirst, ALast: Integer; AIsHidden: Boolean = True);
    procedure Freeze(ASheet: TSheet; ARows, ACols: Integer);
    procedure ShowGrid(ASheet: TSheet; AIsShown: Boolean);
    procedure Merge(ASheet: TSheet; const AArea: TSheetArea);
    procedure Unmerge(ASheet: TSheet; const AArea: TSheetArea);
    procedure InsertRows(ASheet: TSheet; AAt, ACount: Integer);
    procedure DeleteRows(ASheet: TSheet; AAt, ACount: Integer);
    procedure InsertCols(ASheet: TSheet; AAt, ACount: Integer);
    procedure DeleteCols(ASheet: TSheet; AAt, ACount: Integer);
    { the formulas that speak of these cells follow them }
    procedure MoveCells(ASheet: TSheet; const AArea: TSheetArea; ATarget: TSheet; ARow, ACol: Integer);
    { AIsSeenOnly: without the rows a filter hides }
    function CopyCells(ASheet: TSheet; const AArea: TSheetArea; AIsCut: Boolean = False; AIsSeenOnly: Boolean = False): TSheetClip;
    { as often as it goes into ATarget. What it has written to }
    function Paste(AClip: TSheetClip; ATarget: TSheet; const AArea: TSheetArea; AKind: TPasteKind = pkAll): TSheetArea;
    { rows of texts with tabs between them, each as if typed }
    function PasteText(ASheet: TSheet; ARow, ACol: Integer; const AText: string): TSheetArea;
    { goes on with ASource over ATarget, which holds it: 1 2 3, days, '월 화 수', formulas. AIsOther is with Ctrl: what
      goes on is repeated and a number alone goes on }
    procedure Fill(ASheet: TSheet; const ASource, ATarget: TSheetArea; AIsOther: Boolean = False);
    { hidden rows stay as and where they are }
    procedure Sort(ASheet: TSheet; const AArea: TSheetArea; ACol: Integer; AIsFalling: Boolean; AHasHeader: Boolean = False);

    procedure Undo;
    procedure Redo;
    function CanUndo: Boolean;
    function CanRedo: Boolean;
    procedure ForgetChanges;
    { where the last step taken back or again was }
    function LastPlace(out ASheet: TSheet; out AArea: TSheetArea): Boolean;

    { everything anew }
    procedure Calculate;

    { ---- for a reader: cells as they come, worked out at the end where the file had no value ---- }
    procedure BeginLoad;
    { AIsAll: the file wants all of it worked out, whatever values it has }
    procedure EndLoad(AIsAll: Boolean = False);
    procedure LoadCell(ASheet: TSheet; ARow, ACol: Integer; const AState: TCellState);
    procedure LoadLayout(ASheet: TSheet; const ALayout: TSheetLayout);

    { the sheet a file opens with }
    property ActiveAt: Integer read FActiveAt write FActiveAt;
    { what the file had that is not known here, and that is not written again: 'chart', 'conditionalFormatting' }
    property Losses: TArray<string> read FLosses write FLosses;
    { the losses as a user reads them: '차트, 조건부 서식' }
    function LossesText: string;
    { for a writer: ESheetLosses when AFileName is the file with the losses, unless DropsLosses }
    procedure CheckLosses(const AFileName: string);
    { the file the losses are of; for a reader }
    property LossesOf: string read FLossesOf write FLossesOf;
    { the user knows and wants it: the file is written over itself without them }
    property DropsLosses: Boolean read FDropsLosses write FDropsLosses;
    property IsModified: Boolean read FIsModified write FIsModified;
    { the last change led a formula to itself: such cells show 0 }
    property HasCircle: Boolean read FHasCircle;
    { formulas that lead to themselves are worked out again and again instead, up to MaxIterations times and until no
      value changes by MaxChange }
    property IsIterating: Boolean read FIsIterating write FIsIterating;
    property MaxIterations: Integer read FMaxIterations write FMaxIterations;
    property MaxChange: Double read FMaxChange write FMaxChange;
    { a step was made, taken back or made again }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

function SheetNameProblem(const AName: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.DateUtils,
  System.StrUtils,
  System.Generics.Defaults,
  Data.Sheet.Formats,
  Data.Sheet.Functions;
{$ENDREGION}

const
  { more cells than these are watched by column }
  WatchedCells = 32;
  UndoSteps = 200;

destructor TSheetFormula.Destroy;
begin
  Tree.Free;
  inherited Destroy;
end;

function TSheetLayout.Copied: TSheetLayout;
begin
  Result := Self;
  Result.Rows := Copy(Rows);
  Result.Columns := Copy(Columns);
  Result.Merges := Copy(Merges);
  Result.Tables := Copy(Tables);
  for var I := 0 to High(Tables) do
    Result.Tables[I] := Tables[I].Copied;
end;

function TSheetFilter.IsOn: Boolean;
begin
  Result := False;
  for var Column in Columns do
    Result := Result or (Column.Kind <> fkNone);
end;

function TSheetFilter.Find(ACol: Integer; out AColumn: TFilterColumn): Boolean;
begin
  for var Column in Columns do
    if Column.Col = ACol - Area.Left then
    begin
      AColumn := Column;
      Exit(True);
    end;
  Result := False;
end;

function TSheetFilter.HasButton(ACol: Integer): Boolean;
begin
  var Column: TFilterColumn;
  Result := (ACol >= Area.Left) and (ACol <= Area.Right) and not (Find(ACol, Column) and Column.HidesButton);
end;

constructor TChangeStep.Create;
begin
  inherited Create;
  Changes := TObjectList<TSheetChange>.Create(True);
end;

destructor TChangeStep.Destroy;
begin
  Changes.Free;
  inherited Destroy;
end;

{ ---- watching ---- }

constructor TWatchedArea.Create;
begin
  inherited Create;
  Formulas := TList<TSheetFormula>.Create;
end;

destructor TWatchedArea.Destroy;
begin
  Formulas.Free;
  inherited Destroy;
end;

constructor TWatchedColumn.Create;
begin
  inherited Create;
  Areas := TList<TWatchedArea>.Create;
end;

destructor TWatchedColumn.Destroy;
begin
  Areas.Free;
  inherited Destroy;
end;

constructor TSheetWatch.Create;
begin
  inherited Create;
  FCells := TObjectDictionary<Int64, TList<TSheetFormula>>.Create([doOwnsValues]);
  FAreas := TObjectDictionary<string, TWatchedArea>.Create([doOwnsValues]);
  FColumns := TObjectList<TWatchedColumn>.Create(True);
  FWide := TWatchedColumn.Create;
end;

destructor TSheetWatch.Destroy;
begin
  FCells.Free;
  FColumns.Free;
  FWide.Free;
  FAreas.Free;
  inherited Destroy;
end;

procedure TSheetWatch.Add(AFormula: TSheetFormula; const AArea: TSheetArea);
begin
  if Int64(AArea.RowCount) * AArea.ColCount <= WatchedCells then
  begin
    for var I := AArea.Top to AArea.Bottom do
      for var J := AArea.Left to AArea.Right do
      begin
        var Key := Int64(I) shl 14 or J;
        var List: TList<TSheetFormula>;
        if not FCells.TryGetValue(Key, List) then
        begin
          List := TList<TSheetFormula>.Create;
          FCells.Add(Key, List);
        end;
        List.Add(AFormula);
      end;
    Exit;
  end;

  var Key := IntToStr(Int64(AArea.Top) shl 34 or Int64(AArea.Bottom) shl 14 or AArea.Right) + ',' + IntToStr(AArea.Left);
  var Watched: TWatchedArea;
  if FAreas.TryGetValue(Key, Watched) then
  begin
    { a formula may speak of a place twice }
    if Watched.Formulas[Watched.Formulas.Count - 1] <> AFormula then
      Watched.Formulas.Add(AFormula);
    Exit;
  end;
  Watched := TWatchedArea.Create;
  Watched.Area := AArea;
  Watched.Formulas.Add(AFormula);
  FAreas.Add(Key, Watched);
  if AArea.ColCount > 16 then
  begin
    FWide.Areas.Add(Watched);
    Exit;
  end;
  while FColumns.Count <= AArea.Right do
    FColumns.Add(TWatchedColumn.Create);
  for var I := AArea.Left to AArea.Right do
    FColumns[I].Areas.Add(Watched);
end;

procedure TSheetWatch.Collect(ARow, ACol, ARound: Integer; AFound: TList<TSheetFormula>);

  procedure Take(AFormulas: TList<TSheetFormula>);
  begin
    for var Formula in AFormulas do
      if Formula.IsAlive and (Formula.State = fsReady) then
        AFound.Add(Formula);
  end;

  procedure Look(AColumn: TWatchedColumn);
  begin
    { a place that came later in the round is of a formula that waits already }
    if AColumn.Round <> ARound then
    begin
      AColumn.Round := ARound;
      AColumn.Left := AColumn.Areas.ToArray;
      AColumn.LeftCount := Length(AColumn.Left);
    end;
    var I := 0;
    while I < AColumn.LeftCount do
    begin
      var Watched := AColumn.Left[I];
      if (Watched.Round <> ARound) and not Watched.Area.Contains(ARow, ACol) then
      begin
        Inc(I);
        Continue;
      end;
      if Watched.Round <> ARound then
      begin
        Watched.Round := ARound;
        Take(Watched.Formulas);
      end;
      Dec(AColumn.LeftCount);
      AColumn.Left[I] := AColumn.Left[AColumn.LeftCount];
    end;
  end;

begin
  var List: TList<TSheetFormula>;
  if FCells.TryGetValue(Int64(ARow) shl 14 or ACol, List) then
    Take(List);
  if ACol < FColumns.Count then
    Look(FColumns[ACol]);
  Look(FWide);
end;

{ ---- a sheet ---- }

constructor TSheet.Create(ABook: TSheetBook; const AName: string);
begin
  inherited Create;
  FBook := ABook;
  FName := AName;
  FTabColor := NoColor;
  FDefaultRowHeight := 22;
  FDefaultColWidth := 72;
  FWatch := TSheetWatch.Create;
end;

destructor TSheet.Destroy;
begin
  for var I := 0 to High(FRows) do
    for var Cell in FRows[I] do
      Cell.Free;
  FWatch.Free;
  inherited Destroy;
end;

function TSheet.CellAt(ARow, ACol: Integer): TSheetCell;
begin
  Result := nil;
  if (ARow >= 0) and (ARow < FRowCount) and (ACol >= 0) and (ACol < Length(FRows[ARow])) then
    Result := FRows[ARow][ACol];
end;

function TSheet.Need(ARow, ACol: Integer): TSheetCell;
begin
  if ARow >= Length(FRows) then
    SetLength(FRows, Min(SheetRowLimit, Max(ARow + 1, Length(FRows) * 3 div 2 + 16)));
  FRowCount := Max(FRowCount, ARow + 1);
  FColCount := Max(FColCount, ACol + 1);
  if ACol >= Length(FRows[ARow]) then
    SetLength(FRows[ARow], Min(SheetColLimit, (ACol div 8 + 1) * 8));
  Result := FRows[ARow][ACol];
  if Result = nil then
  begin
    Result := TSheetCell.Create;
    Result.Value := TSheetValue.Empty;
    Result.Style := StyleIndexAt(ARow, ACol);
    FRows[ARow][ACol] := Result;
  end;
end;

procedure TSheet.Drop(ARow, ACol: Integer);
begin
  if CellAt(ARow, ACol) <> nil then
    FreeAndNil(FRows[ARow][ACol]);
end;

procedure TSheet.CountUsed;
begin
  FColCount := 0;
  var LastRow := -1;
  for var I := 0 to FRowCount - 1 do
    for var J := High(FRows[I]) downto 0 do
      if FRows[I][J] <> nil then
      begin
        LastRow := I;
        FColCount := Max(FColCount, J + 1);
        Break;
      end;
  FRowCount := LastRow + 1;
end;

{ the cells of rows or columns that go must be dropped before }
procedure TSheet.Shift(AIsRows: Boolean; AAt, ACount: Integer);
begin
  if AIsRows then
  begin
    if ACount > 0 then
    begin
      if AAt >= FRowCount then
        Exit;
      if FRowCount + ACount > Length(FRows) then
        SetLength(FRows, FRowCount + ACount);
      for var I := FRowCount - 1 downto AAt do
      begin
        FRows[I + ACount] := FRows[I];
        FRows[I] := nil;
      end;
      Inc(FRowCount, ACount);
    end
    else
      for var I := AAt to FRowCount - 1 do
        FRows[I] := if I - ACount < FRowCount then FRows[I - ACount] else nil;
  end
  else
    for var I := 0 to FRowCount - 1 do
    begin
      var Width := Length(FRows[I]);
      if Width <= AAt then
        Continue;
      if ACount > 0 then
      begin
        SetLength(FRows[I], Width + ACount);
        for var J := Width - 1 downto AAt do
        begin
          FRows[I][J + ACount] := FRows[I][J];
          FRows[I][J] := nil;
        end;
      end
      else
        for var J := AAt to Width - 1 do
          FRows[I][J] := if J - ACount < Width then FRows[I][J - ACount] else nil;
    end;
  CountUsed;
end;

function TSheet.ValueAt(ARow, ACol: Integer): PSheetValue;
begin
  if (ARow < FRowCount) and (ACol < Length(FRows[ARow])) then
  begin
    var Cell := FRows[ARow][ACol];
    if (Cell <> nil) and ((Cell.Formula = nil) or (Cell.Formula.State = fsReady) or not FBook.Miss(Cell.Formula)) then
      Exit(@Cell.Value);
  end;
  Result := @FNothing;
end;

function TSheet.UsedRows: Integer;
begin
  Result := FRowCount;
end;

function TSheet.UsedCols: Integer;
begin
  Result := FColCount;
end;

function TSheet.IsSubtotal(ARow, ACol: Integer): Boolean;
begin
  var Cell := CellAt(ARow, ACol);
  Result := (Cell <> nil) and (Cell.Formula <> nil) and Cell.Formula.IsSubtotal;
end;

function TSheet.IsHiddenRow(ARow: Integer): Boolean;
begin
  Result := (ARow < Length(FLayout.Rows)) and FLayout.Rows[ARow].IsHidden;
end;

function TSheet.IsFiltered: Boolean;
begin
  Result := False;
  for var Filter in Filters do
    Result := Result or Filter.IsOn;
end;

function TSheet.Filters: TArray<TSheetFilter>;
begin
  if FHasFilters then
    Exit(FFilters);
  FFilters := nil;
  for var I := -1 to High(FLayout.Tables) do
  begin
    var Filter := Default(TSheetFilter);
    Filter.Table := I;
    var Rest: string;
    if I >= 0 then
    begin
      if not FLayout.Tables[I].HasFilter or not FLayout.Tables[I].HasHeader then
        Continue;
      Filter.Area := FLayout.Tables[I].Area;
      Filter.Area.Bottom := FLayout.Tables[I].DataArea.Bottom;
      Filter.Columns := ReadFilterColumns(FLayout.Tables[I].FilterXml, Rest);
      Filter.SortedBy := SortColumnOf(FLayout.Tables[I].SortXml, Filter.IsFalling);
    end
    else
    begin
      if not FLayout.HasFilter then
        Continue;
      Filter.Area := FLayout.FilterArea;
      Filter.Columns := ReadFilterColumns(FLayout.FilterXml, Rest);
      Filter.SortedBy := SortColumnOf(FLayout.SortXml, Filter.IsFalling);
    end;
    FFilters := FFilters + [Filter];
  end;
  FHasFilters := True;
  Result := FFilters;
end;

function TSheet.FilterAt(ARow, ACol: Integer; out AFilter: TSheetFilter): Boolean;
begin
  for var Filter in Filters do
    if (Filter.Area.Top = ARow) and Filter.HasButton(ACol) then
    begin
      AFilter := Filter;
      Exit(True);
    end;
  Result := False;
end;

function TSheet.SeenParts(const AArea: TSheetArea): TArray<TSheetArea>;
begin
  if (AArea.RowCount = 1) or not IsFiltered then
    Exit([AArea]);
  Result := nil;
  var First := AArea.Top;
  for var I := AArea.Top to Min(AArea.Bottom, High(FLayout.Rows)) do
    if FLayout.Rows[I].IsHidden then
    begin
      if First < I then
        Result := Result + [TSheetArea.Make(First, AArea.Left, I - 1, AArea.Right)];
      First := I + 1;
    end;
  if First <= AArea.Bottom then
    Result := Result + [TSheetArea.Make(First, AArea.Left, AArea.Bottom, AArea.Right)];
end;

function TSheet.RegionAt(ARow, ACol: Integer): TSheetArea;

  function IsEmptyLine(AIsRow: Boolean; AAt, AFirst, ALast: Integer): Boolean;
  begin
    for var I := Max(0, AFirst) to ALast do
    begin
      var Cell := if AIsRow then CellAt(AAt, I) else CellAt(I, AAt);
      if (Cell <> nil) and (not Cell.Value.IsEmpty or (Cell.Formula <> nil)) then
        Exit(False);
    end;
    Result := True;
  end;

begin
  Result := MergeAt(ARow, ACol);
  var IsGrowing := True;
  while IsGrowing do
  begin
    IsGrowing := False;
    if (Result.Top > 0) and not IsEmptyLine(True, Result.Top - 1, Result.Left - 1, Result.Right + 1) then
    begin
      Dec(Result.Top);
      IsGrowing := True;
    end;
    if not IsEmptyLine(True, Result.Bottom + 1, Result.Left - 1, Result.Right + 1) then
    begin
      Inc(Result.Bottom);
      IsGrowing := True;
    end;
    if (Result.Left > 0) and not IsEmptyLine(False, Result.Left - 1, Result.Top - 1, Result.Bottom + 1) then
    begin
      Dec(Result.Left);
      IsGrowing := True;
    end;
    if not IsEmptyLine(False, Result.Right + 1, Result.Top - 1, Result.Bottom + 1) then
    begin
      Inc(Result.Right);
      IsGrowing := True;
    end;
  end;
end;

function TSheet.IsHiddenCol(ACol: Integer): Boolean;
begin
  Result := (ACol < Length(FLayout.Columns)) and FLayout.Columns[ACol].IsHidden;
end;

function TSheet.HasFormula(ARow, ACol: Integer): Boolean;
begin
  var Cell := CellAt(ARow, ACol);
  Result := (Cell <> nil) and (Cell.Formula <> nil);
end;

function TSheet.IsReady(ARow, ACol: Integer): Boolean;
begin
  var Cell := CellAt(ARow, ACol);
  Result := (Cell = nil) or (Cell.Formula = nil) or (Cell.Formula.State = fsReady);
end;

function TSheet.StyleIndexAt(ARow, ACol: Integer): Integer;
begin
  var Cell := CellAt(ARow, ACol);
  if Cell <> nil then
    Exit(Cell.Style);
  Result := 0;
  if ARow < Length(FLayout.Rows) then
    Result := FLayout.Rows[ARow].Style;
  if (Result = 0) and (ACol < Length(FLayout.Columns)) then
    Result := FLayout.Columns[ACol].Style;
end;

function TSheet.GetStyle(ARow, ACol: Integer): TSheetStyle;
begin
  Result := FBook.StyleAt(StyleIndexAt(ARow, ACol));
end;

procedure TSheet.SetLayout(const ALayout: TSheetLayout);
begin
  FLayout := ALayout;
  FShownTables := nil;
  FHasFilters := False;
end;

procedure TSheet.ShowTable(ATable: Integer);
begin
  if Length(FShownTables) <> Length(FLayout.Tables) then
    SetLength(FShownTables, Length(FLayout.Tables));
  if FShownTables[ATable].SeenRows <> nil then
    Exit;
  FShownTables[ATable].HasStyle := FBook.FindTableStyle(FLayout.Tables[ATable].StyleName, FShownTables[ATable].Style);
  FShownTables[ATable].Options := FLayout.Tables[ATable].StyleOptions;
  { the last one is how many there are }
  var Data := FLayout.Tables[ATable].DataArea;
  var Seen := 0;
  SetLength(FShownTables[ATable].SeenRows, Data.RowCount + 1);
  for var I := 0 to Data.RowCount do
  begin
    FShownTables[ATable].SeenRows[I] := Seen;
    if not IsHiddenRow(Data.Top + I) then
      Inc(Seen);
  end;
end;

function TSheet.HasLook(ARow, ACol: Integer): Boolean;
begin
  Result := StyleIndexAt(ARow, ACol) > 0;
  if not Result then
    for var I := 0 to High(FLayout.Tables) do
      if FLayout.Tables[I].Area.Contains(ARow, ACol) then
        Exit(True);
end;

function TSheet.LookAt(ARow, ACol: Integer): TSheetStyle;
const
  Lines: array[TSheetSide] of TLookLine = (llLeft, llTop, llRight, llBottom);
begin
  Result := GetStyle(ARow, ACol);
  for var I := 0 to High(FLayout.Tables) do
  begin
    if not FLayout.Tables[I].Area.Contains(ARow, ACol) then
      Continue;
    ShowTable(I);
    if not FShownTables[I].HasStyle then
      Exit;
    var Table := FLayout.Tables[I].Area;
    var Data := FLayout.Tables[I].DataArea;
    var Spot: TTableSpot;
    Spot.Row := ARow - Table.Top;
    Spot.Col := ACol - Table.Left;
    Spot.RowCount := Table.RowCount;
    Spot.ColCount := Table.ColCount;
    Spot.SeenRow := if (ARow >= Data.Top) and (ARow <= Data.Bottom) then FShownTables[I].SeenRows[ARow - Data.Top] else 0;
    Spot.SeenCount := FShownTables[I].SeenRows[Data.RowCount];
    var Look := LookOfSpot(FShownTables[I].Style, FShownTables[I].Options, Spot);
    if Result.Fill = NoColor then
      Result.Fill := Look.Fill;
    { black where nothing is filled is the usual color, whatever the screen makes of that }
    if Result.Fill = NoColor then
    begin
      if Look.FontColor = 0 then
        Look.FontColor := NoColor;
      for var Line := Low(TLookLine) to High(TLookLine) do
        if Look.Lines[Line].Color = 0 then
          Look.Lines[Line].Color := NoColor;
    end;
    if Result.FontColor = NoColor then
      Result.FontColor := Look.FontColor;
    if Look.Bold <> lsUnsaid then
      Result.Bold := Result.Bold or (Look.Bold = lsOn);
    if Look.Italic <> lsUnsaid then
      Result.Italic := Result.Italic or (Look.Italic = lsOn);
    if Look.Underline <> lsUnsaid then
      Result.Underline := Result.Underline or (Look.Underline = lsOn);
    if Look.Strike <> lsUnsaid then
      Result.Strike := Result.Strike or (Look.Strike = lsOn);
    for var Side := sdLeft to sdBottom do
      if Result.Borders[Side].Style = slNone then
        Result.Borders[Side] := Look.Lines[Lines[Side]];
    Exit;
  end;
end;

function TSheet.ShownText(ARow, ACol: Integer; out AColor: Integer): string;
begin
  AColor := NoColor;
  var Cell := CellAt(ARow, ACol);
  Result := if Cell = nil then '' else ShowValue(Cell.Value, FBook.StyleAt(Cell.Style).NumberFormat, AColor);
end;

function TSheet.ShownText(ARow, ACol: Integer): string;
begin
  var Color: Integer;
  Result := ShownText(ARow, ACol, Color);
end;

function TSheet.MergeAt(ARow, ACol: Integer): TSheetArea;
begin
  for var Area in FLayout.Merges do
    if Area.Contains(ARow, ACol) then
      Exit(Area);
  Result := TSheetArea.Cell(ARow, ACol);
end;

function TSheet.WidenedArea(const AArea: TSheetArea): TSheetArea;
begin
  Result := AArea;
  var IsWider := True;
  while IsWider do
  begin
    IsWider := False;
    for var Area in FLayout.Merges do
      if Area.Meets(Result) and not (Result.Contains(Area.Top, Area.Left) and Result.Contains(Area.Bottom, Area.Right)) then
      begin
        Result := TSheetArea.Make(Min(Result.Top, Area.Top), Min(Result.Left, Area.Left), Max(Result.Bottom, Area.Bottom),
          Max(Result.Right, Area.Right));
        IsWider := True;
      end;
  end;
end;

function TSheet.UsedArea: TSheetArea;
begin
  Result := TSheetArea.Cell(0, 0);
  for var I := 0 to FRowCount - 1 do
    for var J := High(FRows[I]) downto 0 do
      if (FRows[I][J] <> nil) and (not FRows[I][J].Value.IsEmpty or (FRows[I][J].Formula <> nil)) then
      begin
        Result.Bottom := I;
        Result.Right := Max(Result.Right, J);
        Break;
      end;
end;

procedure TSheet.SetSeenHeight(ARow, AHeight: Integer);
begin
  if AHeight = FDefaultRowHeight then
    AHeight := 0;
  if ARow >= Length(FLayout.Rows) then
  begin
    if AHeight = 0 then
      Exit;
    SetLength(FLayout.Rows, ARow + 1);
  end;
  FLayout.Rows[ARow].Seen := AHeight;
end;

function TSheet.RowHeight(ARow: Integer): Integer;
begin
  Result := FDefaultRowHeight;
  if ARow < Length(FLayout.Rows) then
    if FLayout.Rows[ARow].IsHidden then
      Result := 0
    else if FLayout.Rows[ARow].Size > 0 then
      Result := FLayout.Rows[ARow].Size
    else if FLayout.Rows[ARow].Seen > 0 then
      Result := FLayout.Rows[ARow].Seen;
end;

function TSheet.ColWidth(ACol: Integer): Integer;
begin
  Result := FDefaultColWidth;
  if ACol < Length(FLayout.Columns) then
    if FLayout.Columns[ACol].IsHidden then
      Result := 0
    else if FLayout.Columns[ACol].Size > 0 then
      Result := FLayout.Columns[ACol].Size;
end;

procedure TSheet.SetTitle(const AName: string);
begin
  FName := AName;
end;

function TSheet.GetText(ARow, ACol: Integer): string;
begin
  Result := FBook.EditText(Self, ARow, ACol);
end;

procedure TSheet.SetText(ARow, ACol: Integer; const AText: string);
begin
  if not FBook.TypeIn(Self, ARow, ACol, AText) then
    raise ESpreadsheet.Create(SRes(@SSheetBadFormula));
end;

function TSheet.GetValue(ARow, ACol: Integer): TSheetValue;
begin
  Result := ValueAt(ARow, ACol)^;
end;

procedure TSheet.SetValue(ARow, ACol: Integer; const AValue: TSheetValue);
begin
  FBook.SetCellValue(Self, ARow, ACol, AValue);
end;

function TSheet.GetFormula(ARow, ACol: Integer): string;
begin
  var Cell := CellAt(ARow, ACol);
  Result := if (Cell = nil) or (Cell.Formula = nil) then '' else Cell.Formula.Text;
end;

procedure TSheet.SetFormula(ARow, ACol: Integer; const AText: string);
begin
  SetText(ARow, ACol, if AText = '' then '' else '=' + AText);
end;

{ ---- the host of the calculation ---- }

function TSheetBook.THost.FindSheet(const AName: string): TSheetCells;
begin
  Result := Book.FindSheet(AName);
end;

function TSheetBook.THost.SheetNameOf(ACells: TSheetCells): string;
begin
  Result := (ACells as TSheet).Name;
end;

function TSheetBook.THost.FindName(const AName: string; ACells: TSheetCells): TFormulaTree;
begin
  Result := Book.FindNameTree(AName, ACells as TSheet);
end;

function TSheetBook.THost.FindTable(const AReference: TTableReference; ACells: TSheetCells; ARow: Integer; out AFound: TSheetCells;
  out AArea: TSheetArea): string;
begin
  var Place: TSheetPlace;
  Result := Book.PlaceOfTable(AReference, ACells as TSheet, ARow, Place);
  AFound := Place.Sheet;
  AArea := Place.Area;
end;

function TSheetBook.THost.CurrentTime: TDateTime;
begin
  Result := Book.FTime;
end;

{ ---- the workbook ---- }

constructor TSheetBook.Create;
begin
  inherited Create;
  FSheets := TObjectList<TSheet>.Create(True);
  FStyles := TList<TSheetStyle>.Create;
  FStyleKeys := TDictionary<string, Integer>.Create;
  FNameTrees := TObjectDictionary<string, TFormulaTree>.Create([doOwnsValues]);
  FHost := THost.Create;
  FHost.Book := Self;
  FCalculator := TFormulaCalculator.Create(FHost);
  FFormulas := TList<TSheetFormula>.Create;
  FDead := TObjectList<TSheetFormula>.Create(True);
  FWaiting := TList<TSheetFormula>.Create;
  FNearby := TList<TSheetFormula>.Create;
  FCircles := TList<TSheetFormula>.Create;
  FKnownNames := TDictionary<string, TFormulaTree>.Create;
  FKnownTables := TDictionary<string, TPair<TSheet, Integer>>.Create;
  FGrowsTables := True;
  FThemeColors := OfficeColors;
  FTableStyles := TDictionary<string, TTableStyle>.Create;
  FRound := 1;
  FUndo := TObjectList<TChangeStep>.Create(True);
  FRedo := TObjectList<TChangeStep>.Create(True);
  StartNew;
end;

destructor TSheetBook.Destroy;
begin
  Clear;
  FRedo.Free;
  FUndo.Free;
  FTableStyles.Free;
  FKnownTables.Free;
  FKnownNames.Free;
  FCircles.Free;
  FNearby.Free;
  FWaiting.Free;
  FDead.Free;
  FFormulas.Free;
  FCalculator.Free;
  FHost.Free;
  FNameTrees.Free;
  FStyleKeys.Free;
  FStyles.Free;
  FSheets.Free;
  inherited Destroy;
end;

procedure TSheetBook.Clear;
begin
  ForgetChanges;
  FWaiting.Clear;
  for var Formula in FFormulas do
    Formula.Free;
  FFormulas.Clear;
  FDead.Clear;
  FSheets.Clear;
  FNames := nil;
  FKnownNames.Clear;
  FKnownTables.Clear;
  FFileStyles := '';
  FNamedStyles := nil;
  ThemeColors := OfficeColors;
  FNameTrees.Clear;
  FIsIterating := False;
  FMaxIterations := 100;
  FMaxChange := 0.001;
  FActiveAt := 0;
  FLosses := nil;
  FLossesOf := '';
  FDropsLosses := False;
  FTheme := nil;
  FThemeFonts[False] := '';
  FThemeFonts[True] := '';
  FStyles.Clear;
  FStyleKeys.Clear;
  StyleIndex(TSheetStyle.Standard);
  FIsModified := False;
end;

function TSheetBook.LossesText: string;
begin
  Result := '';
  for var Loss in FLosses do
  begin
    var Name := case Loss of
      'chart', 'chartsheet': SSheetLossChart;
      'picture', 'drawing': SSheetLossPicture;
      'conditionalFormatting': SSheetLossConditional;
      'dataValidations': SSheetLossValidation;
      'hyperlinks': SSheetLossLink;
      'sheetProtection': SSheetLossProtection;
      'macros': SSheetLossMacros;
      'comments', 'legacyDrawing': SSheetLossComments;
      'pivotTable': SSheetLossPivot;
      'slicer', 'timeline': SSheetLossSlicer;
      'sparkline': SSheetLossSparkline;
    else
      SSheetLossOther;
    if Pos(', ' + Name + ',', ', ' + Result + ',') = 0 then
      Result := if Result = '' then Name else Result + ', ' + Name;
  end;
end;

procedure TSheetBook.CheckLosses(const AFileName: string);
begin
  if (FLosses <> nil) and not FDropsLosses and (FLossesOf <> '') and SameFileName(ExpandFileName(AFileName), FLossesOf) then
    raise ESheetLosses.CreateFmt(SSheetLosses, [LossesText]);
end;

procedure TSheetBook.StartNew;
begin
  Clear;
  AddSheet;
  FIsModified := False;
end;

{ ---- sheets ---- }

function TSheetBook.SheetCount: Integer;
begin
  Result := FSheets.Count;
end;

function TSheetBook.Sheet(AAt: Integer): TSheet;
begin
  Result := FSheets[AAt];
end;

function TSheetBook.IndexOf(ASheet: TSheet): Integer;
begin
  Result := FSheets.IndexOf(ASheet);
end;

function TSheetBook.FindSheet(const AName: string): TSheet;
begin
  for var Candidate in FSheets do
    if SameSheet(Candidate.Name, AName) then
      Exit(Candidate);
  Result := nil;
end;

function SheetNameProblem(const AName: string): Boolean;
begin
  Result := (Trim(AName) = '') or (Length(AName) > 31) or (AName.IndexOfAny([':', '\', '/', '?', '*', '[', ']']) >= 0) or
    AName.StartsWith('''') or AName.EndsWith('''');
end;

procedure TSheetBook.CheckSheetName(const AName: string; AExcept: TSheet);
begin
  if SheetNameProblem(AName) then
    raise ESpreadsheet.CreateFmt(SRes(@SSheetBadName), [AName]);
  var Other := FindSheet(AName);
  if (Other <> nil) and (Other <> AExcept) then
    raise ESpreadsheet.CreateFmt(SRes(@SSheetNameTaken), [AName]);
end;

function TSheetBook.AddSheet(const AName: string; AAt: Integer): TSheet;
begin
  var Name := AName;
  if Name = '' then
  begin
    var Number := FSheets.Count + 1;
    while FindSheet('Sheet' + IntToStr(Number)) <> nil do
      Inc(Number);
    Name := 'Sheet' + IntToStr(Number);
  end;
  CheckSheetName(Name, nil);
  Result := TSheet.Create(Self, Name);
  if (AAt < 0) or (AAt > FSheets.Count) then
    AAt := FSheets.Count;
  FSheets.Insert(AAt, Result);
  if FLoading > 0 then
    Exit;
  ForgetChanges;
  { a formula may have waited for this name }
  if FFormulas.Count > 0 then
    FNeedsRelink := True;
  BeginChange;
  FIsModified := True;
  EndChange;
end;

procedure TSheetBook.DeleteSheet(ASheet: TSheet);
begin
  if FSheets.Count = 1 then
    raise ESpreadsheet.Create(SRes(@SSheetLast));
  ForgetChanges;
  BeginChange;
  try
    for var I := FFormulas.Count - 1 downto 0 do
      if FFormulas[I].Sheet = ASheet then
        Bury(FFormulas[I]);
    var Name := ASheet.Name;
    for var Table in ASheet.FLayout.Tables do
      ChangeTableFormulas(Table.Name,
        procedure(var AReference: TTableReference)
        begin
          AReference.IsLost := True;
        end);
    var Kept: TArray<TSheetName> := nil;
    for var Item in FNames do
      if Item.Sheet <> ASheet then
      begin
        var Changed := Item;
        Changed.Text := MapReferences(Item.Text,
          procedure(var AReference: TSheetReference)
          begin
            if SameSheet(AReference.SheetName, Name) then
            begin
              AReference.SheetName := '';
              AReference.IsLost := True;
            end;
          end);
        Kept := Kept + [Changed];
      end;
    FNames := Kept;
    FKnownTables.Clear;
    FSheets.Remove(ASheet);
    ChangeColumnFormulas(
      function(AText, AOwn: string; ARow: Integer): string
      begin
        Result := MapReferences(AText,
          procedure(var AReference: TSheetReference)
          begin
            if (AReference.SheetName <> '') and SameSheet(AReference.SheetName, Name) then
            begin
              AReference.SheetName := '';
              AReference.IsLost := True;
            end;
          end);
      end, False);
    { this cannot be taken back }
    FStep.Changes.Clear;
    MapFormulas(
      function(AFormula: TSheetFormula): string
      begin
        Result := MapReferences(AFormula.Text,
          procedure(var AReference: TSheetReference)
          begin
            if (AReference.SheetName <> '') and SameSheet(AReference.SheetName, Name) then
            begin
              AReference.SheetName := '';
              AReference.IsLost := True;
            end;
          end);
      end);
    NamesChanged;
    FIsModified := True;
  finally
    EndChange;
  end;
end;

procedure TSheetBook.RenameSheet(ASheet: TSheet; const AName: string);
begin
  CheckSheetName(AName, ASheet);
  var Old := ASheet.Name;
  if AName = Old then
    Exit;
  ForgetChanges;
  BeginChange;
  try
    ASheet.SetTitle(AName);
    MapFormulas(
      function(AFormula: TSheetFormula): string
      begin
        Result := RenamedFormula(AFormula.Text, Old, AName);
      end);
    for var I := 0 to High(FNames) do
      FNames[I].Text := RenamedFormula(FNames[I].Text, Old, AName);
    ChangeColumnFormulas(
      function(AText, AOwn: string; ARow: Integer): string
      begin
        Result := RenamedFormula(AText, Old, AName);
      end, False);
    NamesChanged;
    FIsModified := True;
  finally
    EndChange;
  end;
end;

procedure TSheetBook.MoveSheet(ASheet: TSheet; AAt: Integer);
begin
  FSheets.Move(FSheets.IndexOf(ASheet), EnsureRange(AAt, 0, FSheets.Count - 1));
  FIsModified := True;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TSheetBook.CopySheet(ASheet: TSheet): TSheet;
begin
  var Number := 2;
  var Base := Copy(ASheet.Name, 1, 26);
  while FindSheet(Base + ' (' + IntToStr(Number) + ')') <> nil do
    Inc(Number);
  Result := AddSheet(Base + ' (' + IntToStr(Number) + ')', IndexOf(ASheet) + 1);
  Result.DefaultRowHeight := ASheet.DefaultRowHeight;
  Result.DefaultColWidth := ASheet.DefaultColWidth;
  BeginChange;
  try
    { its tables are others, and its own formulas speak of them }
    var Layout := ASheet.FLayout.Copied;
    var Fresh := autofree TDictionary<string, string>.Create;
    for var I := 0 to High(Layout.Tables) do
    begin
      var Name := FreeTableName(Layout.Tables[I].Name);
      while Fresh.ContainsValue(Name) do
        Name := FreeTableName(Name);
      Fresh.Add(Layout.Tables[I].Name, Name);
      Layout.Tables[I].Name := Name;
      Layout.Tables[I].FileName := '';
    end;
    var Rename: TTableMap :=
      procedure(var AReference: TTableReference)
      begin
        var Name: string;
        if Fresh.TryGetValue(AReference.TableName, Name) then
          AReference.TableName := Name;
      end;
    for var I := 0 to High(Layout.Tables) do
      for var J := 0 to High(Layout.Tables[I].Columns) do
        if Layout.Tables[I].Columns[J].Formula <> '' then
          Layout.Tables[I].Columns[J].Formula := MapTables(Layout.Tables[I].Columns[J].Formula, Rename);
    { hidden totals are not taken along: they speak of the first one }
    for var I := 0 to High(Layout.Tables) do
      Layout.Tables[I].KnowsTotals := False;
    TablesChanged(Result.FLayout, Layout);
    Result.SetLayout(Layout);
    for var I := 0 to ASheet.UsedRows - 1 do
      for var J := 0 to ASheet.UsedCols - 1 do
      begin
        var State := CellState(ASheet, I, J);
        if State.HasFormula and (Fresh.Count > 0) then
          State.Formula := MapTables(State.Formula, Rename);
        if State.IsThere then
          Put(Result, I, J, State);
      end;
  finally
    EndChange;
  end;
end;

{ ---- styles ---- }

function TSheetBook.StyleAt(AIndex: Integer): TSheetStyle;
begin
  Result := FStyles[if (AIndex >= 0) and (AIndex < FStyles.Count) then AIndex else 0];
end;

function TSheetBook.StyleCount: Integer;
begin
  Result := FStyles.Count;
end;

function TSheetBook.StyleIndex(const AStyle: TSheetStyle): Integer;
begin
  var Key := AStyle.Key;
  if not FStyleKeys.TryGetValue(Key, Result) then
  begin
    Result := FStyles.Add(AStyle);
    FStyleKeys.Add(Key, Result);
  end;
end;

function TSheetBook.GetThemeFont(AIsMajor: Boolean): string;
begin
  Result := FThemeFonts[AIsMajor];
end;

procedure TSheetBook.SetThemeFont(AIsMajor: Boolean; const AName: string);
begin
  FThemeFonts[AIsMajor] := AName;
end;

function TSheetBook.HasThemeFont(const AStyle: TSheetStyle): Boolean;
begin
  Result := (AStyle.FontScheme <> '') and SameText(AStyle.FontName, FThemeFonts[AStyle.FontScheme = 'major']);
end;

{ ---- names ---- }

procedure TSheetBook.NamesChanged;
begin
  FKnownNames.Clear;
  FNameTrees.Clear;
  if FFormulas.Count > 0 then
    FNeedsRelink := True;
end;

procedure TSheetBook.SetName(const AName, AText: string; ASheet: TSheet; AIsHidden: Boolean);
begin
  var Item: TSheetName;
  Item.Name := AName;
  Item.Text := AText;
  Item.Sheet := ASheet;
  Item.IsHidden := AIsHidden;
  for var I := 0 to High(FNames) do
    if SameText(FNames[I].Name, AName) and (FNames[I].Sheet = ASheet) then
    begin
      Delete(FNames, I, 1);
      Break;
    end;
  FNames := FNames + [Item];
  if FLoading > 0 then
    Exit;
  ForgetChanges;
  BeginChange;
  NamesChanged;
  FIsModified := True;
  EndChange;
end;

procedure TSheetBook.DeleteName(const AName: string);
begin
  var Kept: TArray<TSheetName> := nil;
  for var Item in FNames do
    if not SameText(Item.Name, AName) then
      Kept := Kept + [Item];
  FNames := Kept;
  ForgetChanges;
  BeginChange;
  NamesChanged;
  FIsModified := True;
  EndChange;
end;

function TSheetBook.FindNameTree(const AName: string; ASheet: TSheet): TFormulaTree;
begin
  var Asked := IntToHex(NativeInt(ASheet), 1) + '!' + AName;
  if FKnownNames.TryGetValue(Asked, Result) then
    Exit;
  Result := nil;
  var Best := -1;
  for var I := 0 to High(FNames) do
    if AnsiSameText(FNames[I].Name, AName) and ((FNames[I].Sheet = nil) and (Best < 0) or (FNames[I].Sheet = ASheet)) then
      Best := I;
  if Best >= 0 then
  begin
    var Key := IntToStr(Best);
    if not FNameTrees.TryGetValue(Key, Result) then
    begin
      Result := TFormulaTree.Parse(FNames[Best].Text);
      FNameTrees.Add(Key, Result);
    end;
  end;
  FKnownNames.Add(Asked, Result);
end;

{ ---- tables ---- }

{ before the styles of the file, which come with their colors }
procedure TSheetBook.SetThemeColors(const AColors: TThemeColors);
begin
  FThemeColors := AColors;
  FTableStyles.Clear;
end;

function TSheetBook.FindTableStyle(const AName: string; out AStyle: TTableStyle): Boolean;
begin
  if AName = '' then
    Exit(False);
  Result := FTableStyles.TryGetValue(AnsiUpperCase(AName), AStyle);
  if Result then
    Exit;
  Result := BuiltInTableStyle(AName, FThemeColors, AStyle);
  if Result then
    FTableStyles.Add(AnsiUpperCase(AName), AStyle);
end;

procedure TSheetBook.AddTableStyle(const AName: string; const AStyle: TTableStyle);
begin
  FTableStyles.AddOrSetValue(AnsiUpperCase(AName), AStyle);
end;

procedure TSheetBook.TablesChanged(const ABefore, AAfter: TSheetLayout);
begin
  var IsSame := Length(ABefore.Tables) = Length(AAfter.Tables);
  if IsSame then
    for var I := 0 to High(ABefore.Tables) do
      IsSame := IsSame and ABefore.Tables[I].IsLike(AAfter.Tables[I]);
  if IsSame then
    Exit;
  FKnownTables.Clear;
  if (FLoading = 0) and (FFormulas.Count > 0) then
    FNeedsRelink := True;
end;

function TSheetBook.FindTable(const AName: string; out ASheet: TSheet; out ATable: TSheetTable): Boolean;
begin
  if FKnownTables.Count = 0 then
    for var Item in FSheets do
      for var I := 0 to High(Item.FLayout.Tables) do
        FKnownTables.AddOrSetValue(AnsiUpperCase(Item.FLayout.Tables[I].Name), TPair<TSheet, Integer>.Create(Item, I));
  var Place: TPair<TSheet, Integer>;
  Result := (FKnownTables.Count > 0) and FKnownTables.TryGetValue(AnsiUpperCase(AName), Place);
  ASheet := nil;
  if not Result then
    Exit;
  ASheet := Place.Key;
  ATable := Place.Key.FLayout.Tables[Place.Value];
end;

function TSheetBook.PlaceOfTable(const AReference: TTableReference; ASheet: TSheet; ARow: Integer; out APlace: TSheetPlace): string;
begin
  APlace := Default(TSheetPlace);
  var Table: TSheetTable;
  if AReference.IsLost or not FindTable(AReference.TableName, APlace.Sheet, Table) then
    Result := ErrorRef
  else
    Result := Table.Find(AReference, ARow, APlace.Area);
end;

function TSheetBook.OwnTables(var AText: string; ASheet: TSheet; ARow, ACol: Integer): Boolean;
var
  IsKnown: Boolean;
begin
  if (FKnownTables.Count = 0) and (Pos('[', AText) = 0) then
    Exit(True);
  IsKnown := True;
  AText := MapTables(AText,
    procedure(var AReference: TTableReference)
    begin
      var Home: TSheet;
      var Table: TSheetTable;
      if AReference.TableName = '' then
        for var Item in ASheet.FLayout.Tables do
          if Item.Area.Contains(ARow, ACol) then
            AReference.TableName := Item.Name;
      if not FindTable(AReference.TableName, Home, Table) then
      begin
        IsKnown := IsKnown and AReference.IsBare;
        Exit;
      end;
      if AReference.IsBare and (FindNameTree(UpperCase(AReference.TableName), ASheet) <> nil) then
        Exit;
      AReference.TableName := Table.Name;
      for var IsLast := False to True do
      begin
        var Column := if IsLast then AReference.Last else AReference.First;
        if Column = '' then
          Continue;
        var At := Table.ColumnAt(Column);
        if At < 0 then
          IsKnown := False
        else if IsLast then
          AReference.Last := Table.Columns[At].Name
        else
          AReference.First := Table.Columns[At].Name;
      end;
    end);
  Result := IsKnown;
end;

procedure TSheetBook.ChangeColumnFormulas(const AMap: TFunc<string, string, Integer, string>; AIsStep: Boolean);
begin
  for var Item in FSheets do
  begin
    var Layout := Item.FLayout;
    var IsChanged := False;
    for var I := 0 to High(Layout.Tables) do
      for var J := 0 to High(Layout.Tables[I].Columns) do
      begin
        var Old := Layout.Tables[I].Columns[J].Formula;
        var Text := if Old = '' then '' else AMap(Old, Item.Name, Layout.Tables[I].DataArea.Top);
        var OldTotal := Layout.Tables[I].Columns[J].Total;
        var Total := if OldTotal.StartsWith('=') then '=' + AMap(Copy(OldTotal, 2, MaxInt), Item.Name, Layout.Tables[I].DataArea.Bottom + 1) else OldTotal;
        if (Text = Old) and (Total = OldTotal) then
          Continue;
        if not IsChanged then
          Layout := Layout.Copied;
        IsChanged := True;
        Layout.Tables[I].Columns[J].Formula := Text;
        Layout.Tables[I].Columns[J].Total := Total;
      end;
    if IsChanged then
      if AIsStep then
        WriteLayout(Item, Layout)
      else
        Item.SetLayout(Layout);
  end;
end;

procedure TSheetBook.ChangeTableFormulas(const AName: string; const AMap: TTableMap);
begin
  ChangePlacedFormulas(AName,
    procedure(var AReference: TTableReference; ARow: Integer)
    begin
      AMap(AReference);
    end);
end;

procedure TSheetBook.ChangePlacedFormulas(const AName: string; const AMap: TPlacedTableMap);
begin
  var Changed: TFunc<string, Integer, string> :=
    function(AText: string; ARow: Integer): string
    begin
      Result := AText;
      if ContainsText(AText, AName) then
        Result := MapTables(AText,
          procedure(var AReference: TTableReference)
          begin
            if AnsiSameText(AReference.TableName, AName) then
              AMap(AReference, ARow);
          end);
    end;
  var Found: TArray<TSheetFormula> := nil;
  for var Formula in FFormulas do
    if Changed(Formula.Text, Formula.Area.Top) <> Formula.Text then
      Found := Found + [Formula];
  for var Formula in Found do
  begin
    var State := CellState(Formula.Sheet, Formula.Area.Top, Formula.Area.Left);
    State.Formula := Changed(State.Formula, Formula.Area.Top);
    Write(Formula.Sheet, Formula.Area.Top, Formula.Area.Left, State);
  end;
  ChangeColumnFormulas(
    function(AText, AOwn: string; ARow: Integer): string
    begin
      Result := Changed(AText, ARow);
    end, True);

  var Names := Copy(FNames);
  var IsOther := False;
  for var I := 0 to High(Names) do
  begin
    Names[I].Text := Changed(Names[I].Text, -1);
    IsOther := IsOther or (Names[I].Text <> FNames[I].Text);
  end;
  if not IsOther then
    Exit;
  var Change := TSheetChange.Create;
  Change.Kind := ckNames;
  Change.NamesBefore := FNames;
  Change.NamesAfter := Names;
  FStep.Changes.Add(Change);
  FNames := Copy(Names);
  NamesChanged;
end;

function TSheetBook.TakeTables(ASheet: TSheet; const AArea: TSheetArea; AIsLost: Boolean): TArray<TSheetTable>;
begin
  Result := nil;
  if ASheet.FLayout.Tables = nil then
    Exit;
  var Layout := ASheet.FLayout.Copied;
  Layout.Tables := nil;
  for var Table in ASheet.FLayout.Tables do
    if AArea.Contains(Table.Area.Top, Table.Area.Left) and AArea.Contains(Table.Area.Bottom, Table.Area.Right) then
    begin
      Result := Result + [Table.Copied];
      if Table.FilterXml <> '' then
        ShowFiltered(Layout, Table.Area);
    end
    else
      Layout.Tables := Layout.Tables + [Table.Copied];
  if Result = nil then
    Exit;
  WriteLayout(ASheet, Layout);
  if AIsLost then
    for var Table in Result do
      ChangeTableFormulas(Table.Name,
        procedure(var AReference: TTableReference)
        begin
          AReference.IsLost := True;
        end);
end;

procedure TSheetBook.LoseColumns(const ATable: string; const AColumns: TArray<string>);
begin
  ChangeTableFormulas(ATable,
    procedure(var AReference: TTableReference)
    begin
      AReference.IsLost := AReference.IsLost or (AColumns = nil);
      for var Column in AColumns do
        AReference.IsLost := AReference.IsLost or AnsiSameText(Column, AReference.First) or AnsiSameText(Column, AReference.Last);
    end);
end;

{ the first free one: 표1, 표2; 매출2 when there is 매출 }
function TSheetBook.FreeTableName(const AName: string): string;
begin
  var Home: TSheet;
  var Table: TSheetTable;
  var Stem := if AName = '' then SRes(@SSheetTableName) else AName;
  if (AName <> '') and CharInSet(AName[Length(AName)], ['0'..'9']) then
    Stem := Stem + '_';
  var Number := if AName = '' then 1 else 2;
  while FindTable(Stem + IntToStr(Number), Home, Table) or (FindNameTree(UpperCase(Stem + IntToStr(Number)), nil) <> nil) do
    Inc(Number);
  Result := Stem + IntToStr(Number);
end;

{ the cells below ARow in some columns go down by one, or up over ARow; False when something is in the way }
function TSheetBook.ShiftBelow(ASheet: TSheet; ARow, ALeft, ARight: Integer; AIsDown: Boolean): Boolean;
begin
  var Area := TSheetArea.Make(if AIsDown then ARow else ARow + 1, ALeft, Max(ASheet.UsedRows - 1, ARow + 1), ARight);
  for var Item in ASheet.FLayout.Tables do
    if Item.Area.Meets(Area) then
    begin
      if not Area.Contains(Item.Area.Top, Item.Area.Left) or not Area.Contains(Item.Area.Bottom, Item.Area.Right) then
        Exit(False);
      Area.Bottom := Max(Area.Bottom, Item.Area.Bottom);
    end;
  if ASheet.WidenedArea(Area).Address <> Area.Address then
    Exit(False);
  { what ends in the empty cells below goes with them; far below it would only cost time }
  var Lowest := Area.Bottom;
  var Farthest := Min(SheetRowLimit - 2, Lowest + 5000);
  for var Formula in FFormulas do
    if Pos(':', Formula.Text) > 0 then
    begin
      var Own := Formula.Sheet.Name;
      MapReferences(Formula.Text,
        procedure(var AReference: TSheetReference)
        begin
          if not AReference.IsLost and SameText(if AReference.SheetName = '' then Own else AReference.SheetName, ASheet.Name) and
            (AReference.Area.Bottom <= Farthest) then
            Lowest := Max(Lowest, AReference.Area.Bottom);
        end);
    end;
  Area.Bottom := Lowest;
  for var Formula in FFormulas do
    if Formula.IsArray and (Formula.Sheet = ASheet) and Formula.Area.Meets(Area) and
      not (Area.Contains(Formula.Area.Top, Formula.Area.Left) and Area.Contains(Formula.Area.Bottom, Formula.Area.Right)) then
      Exit(False);
  if AIsDown and (Area.Bottom >= SheetRowLimit - 1) then
    raise ESpreadsheet.Create(SRes(@SSheetFull));
  MoveCells(ASheet, Area, ASheet, if AIsDown then ARow + 1 else ARow, ALeft);
  Result := True;
end;

function TSheetBook.IsFree(ASheet: TSheet; const AArea: TSheetArea): Boolean;
begin
  for var Item in ASheet.FLayout.Tables do
    if Item.Area.Meets(AArea) then
      Exit(False);
  for var I := AArea.Top to AArea.Bottom do
    for var J := AArea.Left to AArea.Right do
      if not ASheet.ValueAt(I, J)^.IsEmpty or ASheet.HasFormula(I, J) then
        Exit(False);
  Result := True;
end;

function TSheetBook.HasHeading(ASheet: TSheet; const AArea: TSheetArea): Boolean;
begin
  if AArea.RowCount < 2 then
    Exit(False);
  Result := False;
  for var J := AArea.Left to AArea.Right do
  begin
    if ASheet.ValueAt(AArea.Top, J)^.Kind <> svText then
      Exit(False);
    Result := Result or not (ASheet.ValueAt(AArea.Top + 1, J)^.Kind in [svText, svEmpty]) or
      (ASheet.Style[AArea.Top, J].Bold and not ASheet.Style[AArea.Top + 1, J].Bold);
  end;
end;

procedure TSheetBook.ShowTotals(ASheet: TSheet; ATable: Integer; AIsShown, ASumsOnly: Boolean);
begin
  var Table := ASheet.FLayout.Tables[ATable];
  if Table.HasTotals = AIsShown then
    Exit;
  BeginChange;
  try
    if not AIsShown then
    begin
      var Layout := ASheet.FLayout.Copied;
      Layout.Tables[ATable].HasTotals := False;
      Layout.Tables[ATable].KnowsTotals := True;
      for var I := 0 to High(Table.Columns) do
      begin
        { with the name of the table, which may change meanwhile }
        var State := CellState(ASheet, Table.Area.Bottom, Table.Area.Left + I);
        Layout.Tables[ATable].Columns[I].Total := if State.HasFormula then '=' + State.Formula
          else EditText(ASheet, Table.Area.Bottom, Table.Area.Left + I);
      end;
      Dec(Layout.Tables[ATable].Area.Bottom);
      { a formula there speaks of the table it goes from }
      ClearAll(ASheet, TSheetArea.Make(Table.Area.Bottom, Table.Area.Left, Table.Area.Bottom, Table.Area.Right));
      WriteLayout(ASheet, Layout);
      ShiftBelow(ASheet, Table.Area.Bottom, Table.Area.Left, Table.Area.Right, False);
      Exit;
    end;

    var Added := TSheetArea.Make(Table.Area.Bottom + 1, Table.Area.Left, Table.Area.Bottom + 1, Table.Area.Right);
    if not ShiftBelow(ASheet, Added.Top, Added.Left, Added.Right, True) and not IsFree(ASheet, Added) then
      raise ESpreadsheet.Create(SRes(@SSheetTableMeets));
    { a table that went down is another one now }
    var Layout := ASheet.FLayout.Copied;
    var At := -1;
    for var I := 0 to High(Layout.Tables) do
      if Layout.Tables[I].Name = Table.Name then
        At := I;
    Layout.Tables[At].HasTotals := True;
    Inc(Layout.Tables[At].Area.Bottom);
    WriteLayout(ASheet, Layout);
    if ASumsOnly then
      Exit;
    var Data := Table.DataArea;
    for var I := 0 to High(Table.Columns) do
    begin
      var Col := Data.Left + I;
      var Text := if Table.KnowsTotals then Table.Columns[I].Total else '';
      if not Table.KnowsTotals and (I = 0) and (Length(Table.Columns) > 1) then
        Text := SRes(@SSheetTableTotal);
      if not Table.KnowsTotals and (I = High(Table.Columns)) then
      begin
        { a sum of numbers, a count of anything else }
        var IsSum := False;
        for var Row := Data.Top to Data.Bottom do
        begin
          var Value := ASheet.ValueAt(Row, Col);
          if Value^.IsEmpty then
            Continue;
          IsSum := Value^.IsNumber and not IsDateFormat(ASheet.Style[Row, Col].NumberFormat);
          if not IsSum then
            Break;
        end;
        Text := TotalOf(Table, I, if IsSum then 109 else 103);
      end;
      if Text <> '' then
        TypeTotal(ASheet, Data.Bottom + 1, Col, Text);
    end;
  finally
    EndChange;
  end;
end;

function TSheetBook.TotalOf(const ATable: TSheetTable; ACol, AWay: Integer): string;
begin
  var Own := Default(TTableReference);
  Own.TableName := ATable.Name;
  Own.First := ATable.Columns[ACol].Name;
  Result := '=SUBTOTAL(' + IntToStr(AWay) + ',' + Own.AsText + ')';
end;

{ a sum looks like the numbers above it }
procedure TSheetBook.TypeTotal(ASheet: TSheet; ARow, ACol: Integer; const AText: string);
begin
  TypeIn(ASheet, ARow, ACol, AText);
  var Format := ASheet.Style[ARow - 1, ACol].NumberFormat;
  if AText.StartsWith('=') and not StartsText('=SUBTOTAL(103,', AText) and not StartsText('=SUBTOTAL(102,', AText) and
    (Format <> '@') and (ASheet.Style[ARow, ACol].NumberFormat = 'General') then
    ChangeStyle(ASheet, TSheetArea.Cell(ARow, ACol),
      procedure(var AStyle: TSheetStyle)
      begin
        AStyle.NumberFormat := Format;
      end);
end;

procedure TSheetBook.SumBelowTable(ASheet: TSheet; ATable, ACol: Integer);
begin
  BeginChange;
  try
    var Table := ASheet.FLayout.Tables[ATable];
    if not Table.HasTotals then
    begin
      ShowTotals(ASheet, ATable, True, True);
      Inc(Table.Area.Bottom);
    end;
    TypeTotal(ASheet, Table.Area.Bottom, ACol, TotalOf(Table, ACol - Table.Area.Left, 109));
  finally
    EndChange;
  end;
end;

function TSheetBook.FillTableColumn(ASheet: TSheet; ARow, ACol: Integer): Boolean;
begin
  Result := False;
  var State := CellState(ASheet, ARow, ACol);
  if not FGrowsTables or not State.HasFormula or (State.ArrayRows > 0) then
    Exit;
  var At := -1;
  for var I := 0 to High(ASheet.FLayout.Tables) do
    if ASheet.FLayout.Tables[I].DataArea.Contains(ARow, ACol) then
      At := I;
  if At < 0 then
    Exit;
  var Table := ASheet.FLayout.Tables[At];
  var Data := Table.DataArea;
  var Old := Table.Columns[ACol - Data.Left].Formula;
  { everything else is empty, or has the formula the column had }
  for var I := Data.Top to Data.Bottom do
  begin
    if I = ARow then
      Continue;
    var Other := CellState(ASheet, I, ACol);
    if Old = '' then
    begin
      if Other.HasFormula or not Other.Value.IsEmpty or ASheet.HasFormula(I, ACol) then
        Exit;
    end
    else if not Other.HasFormula or not SameText(Other.Formula, CopiedFormula(Old, I - Data.Top, 0)) then
      Exit;
  end;
  { a place above the first row is none }
  var Fresh := CopiedFormula(State.Formula, Data.Top - ARow, 0);
  if (Pos(ErrorRef, Fresh) > 0) or not SameText(CopiedFormula(Fresh, ARow - Data.Top, 0), State.Formula) then
    Exit;
  if (Old <> '') and SameText(Old, Fresh) then
    Exit;
  var Format := ASheet.Style[ARow, ACol].NumberFormat;
  BeginChange;
  try
    for var I := Data.Top to Data.Bottom do
    begin
      if I = ARow then
        Continue;
      var Filled := CellState(ASheet, I, ACol);
      Filled.IsThere := True;
      Filled.HasFormula := True;
      Filled.Formula := CopiedFormula(Fresh, I - Data.Top, 0);
      Filled.Value := TSheetValue.OfNumber(0);
      var Style := StyleAt(ASheet.StyleIndexAt(I, ACol));
      if Style.NumberFormat = 'General' then
        Style.NumberFormat := Format;
      Filled.Style := StyleIndex(Style);
      Write(ASheet, I, ACol, Filled);
    end;
    var Layout := ASheet.FLayout.Copied;
    Layout.Tables[At].Columns[ACol - Data.Left].Formula := Fresh;
    Layout.Tables[At].Columns[ACol - Data.Left].IsArray := False;
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
  Result := True;
end;

procedure TSheetBook.AddTable(ASheet: TSheet; const AArea: TSheetArea; const AName: string; AHasTotals, AHasHeader: Boolean);
begin
  var Table := Default(TSheetTable);
  { merged cells are taken whole, and part }
  var Whole := ASheet.WidenedArea(AArea);
  Table.Area := Whole;
  if AHasHeader and (Whole.RowCount = 1) or not AHasHeader then
  begin
    for var Item in ASheet.FLayout.Tables do
      if Item.Area.Meets(Whole) then
        raise ESpreadsheet.Create(SRes(@SSheetTableMeets));
    BeginChange;
    try
      { a row for the names, or for the first data }
      var Added := Whole;
      if AHasHeader then
        Inc(Added.Top);
      Added.Bottom := Added.Top;
      if not ShiftBelow(ASheet, Added.Top, Added.Left, Added.Right, True) and not IsFree(ASheet, Added) then
        raise ESpreadsheet.Create(SRes(@SSheetTableMeets));
      Inc(Table.Area.Bottom);
      AddTable(ASheet, Table.Area, AName, AHasTotals);
    finally
      EndChange;
    end;
    Exit;
  end;
  if Table.Area.IsCell or (Table.Area.RowCount < (if AHasTotals then 3 else 2)) then
  begin
    Table.Area.Bottom := Table.Area.Top + (if AHasTotals then 2 else 1);
    Table.Area := ASheet.WidenedArea(Table.Area);
  end;
  Table.Name := if AName = '' then FreeTableName('') else AName;
  Table.HasHeader := True;
  Table.HasTotals := AHasTotals;
  Table.HasFilter := True;
  Table.StyleXml := UsualTableStyle;
  SetLength(Table.Columns, Table.Area.ColCount);
  var Home: TSheet;
  var Other: TSheetTable;
  var Tokens := FormulaTokens(Table.Name);
  if (Length(Tokens) <> 2) or (Tokens[0].Kind <> tkIdentifier) or FindTable(Table.Name, Home, Other) or
    (FindNameTree(UpperCase(Table.Name), nil) <> nil) then
    raise ESpreadsheet.CreateFmt(SRes(@SSheetTableBadName), [Table.Name]);
  for var Item in ASheet.FLayout.Tables do
    if Item.Area.Meets(Table.Area) then
      raise ESpreadsheet.Create(SRes(@SSheetTableMeets));
  BeginChange;
  try
    Unmerge(ASheet, Table.Area);
    var Layout := ASheet.FLayout.Copied;
    if Layout.HasFilter and Layout.FilterArea.Meets(Table.Area) then
      DropFilter(Layout);
    Layout.Tables := Layout.Tables + [Table];
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.ConvertToRange(ASheet: TSheet; ATable: Integer);
var
  Table: TSheetTable;

  procedure SetLook(ARow, ACol: Integer);
  begin
    var Look := ASheet.LookAt(ARow, ACol);
    ChangeStyle(ASheet, TSheetArea.Cell(ARow, ACol),
      procedure(var AStyle: TSheetStyle)
      begin
        AStyle := Look;
      end);
  end;

begin
  Table := ASheet.FLayout.Tables[ATable].Copied;
  BeginChange;
  try
    { all rows are to be seen, and then have the stripes }
    if Table.HasFilter then
      DeleteFilter(ASheet, ATable);
    for var I := Table.Area.Top to Table.Area.Bottom do
      for var J := Table.Area.Left to Table.Area.Right do
        SetLook(I, J);
    ChangePlacedFormulas(Table.Name,
      procedure(var AReference: TTableReference; ARow: Integer)
      begin
        var Place := Default(TSheetReference);
        var Problem := Table.Find(AReference, ARow, Place.Area);
        if Problem <> '' then
        begin
          AReference.Instead := Problem;
          Exit;
        end;
        Place.SheetName := ASheet.Name;
        Place.IsRange := not Place.Area.IsCell;
        Place.LeftFixed := True;
        Place.RightFixed := True;
        Place.TopFixed := not (tpThisRow in AReference.Parts);
        Place.BottomFixed := Place.TopFixed;
        AReference.Instead := Place.AsText;
      end);
    var Layout := ASheet.FLayout.Copied;
    Delete(Layout.Tables, ATable, 1);
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

{ The columns take the names of their header cells, which are texts, each only once; what speaks of the columns follows.
  Excel holds a file for broken in which they differ. }
procedure TSheetBook.FollowHeaders;
begin
  for var Item in FSheets do
    for var At := 0 to High(Item.FLayout.Tables) do
    begin
      var Table := Item.FLayout.Tables[At];
      if not Table.HasHeader then
        Continue;
      var IsSame := True;
      for var I := 0 to High(Table.Columns) do
      begin
        var Cell := Item.CellAt(Table.Area.Top, Table.Area.Left + I);
        IsSame := IsSame and (Cell <> nil) and (Cell.Formula = nil) and (Cell.Value.Kind = svText) and
          (Cell.Value.Text = Table.Columns[I].Name);
      end;
      if IsSame then
        Continue;

      { of two that are alike the first one keeps its name }
      var Fresh: TArray<string>;
      SetLength(Fresh, Length(Table.Columns));
      var Taken := autofree TDictionary<string, Boolean>.Create;
      var Wanted := autofree TDictionary<string, Boolean>.Create;
      for var I := 0 to High(Fresh) do
      begin
        var Cell := Item.CellAt(Table.Area.Top, Table.Area.Left + I);
        Fresh[I] := if (Cell <> nil) and (Cell.Value.Kind = svText) then Cell.Value.Text else Item.ShownText(Table.Area.Top, Table.Area.Left + I);
        Wanted.AddOrSetValue(AnsiUpperCase(Fresh[I]), True);
      end;
      for var I := 0 to High(Fresh) do
      begin
        var Stem := if Fresh[I] = '' then SRes(@SSheetTableColumn) else Fresh[I];
        var Number := if Fresh[I] = '' then 1 else 2;
        while (Fresh[I] = '') or Taken.ContainsKey(AnsiUpperCase(Fresh[I])) do
        begin
          var Name := Stem + IntToStr(Number);
          Inc(Number);
          if not Wanted.ContainsKey(AnsiUpperCase(Name)) then
            Fresh[I] := Name;
        end;
        Taken.AddOrSetValue(AnsiUpperCase(Fresh[I]), True);
        Wanted.AddOrSetValue(AnsiUpperCase(Fresh[I]), True);
        var Cell := Item.CellAt(Table.Area.Top, Table.Area.Left + I);
        if (Cell <> nil) and (Cell.Formula = nil) and (Cell.Value.Kind = svText) and (Cell.Value.Text = Fresh[I]) then
          Continue;
        var State := Default(TCellState);
        State.IsThere := True;
        State.Style := Item.StyleIndexAt(Table.Area.Top, Table.Area.Left + I);
        State.Value := TSheetValue.OfText(Fresh[I]);
        Write(Item, Table.Area.Top, Table.Area.Left + I, State);
      end;
      IsSame := True;
      for var I := 0 to High(Fresh) do
        IsSame := IsSame and (Fresh[I] = Table.Columns[I].Name);
      if IsSame then
        Continue;

      var Layout := Item.FLayout.Copied;
      for var I := 0 to High(Fresh) do
        Layout.Tables[At].Columns[I].Name := Fresh[I];
      WriteLayout(Item, Layout);
      ChangeTableFormulas(Table.Name,
        procedure(var AReference: TTableReference)
        begin
          var First := if AReference.First = '' then -1 else Table.ColumnAt(AReference.First);
          var Last := if AReference.Last = '' then -1 else Table.ColumnAt(AReference.Last);
          if First >= 0 then
            AReference.First := Fresh[First];
          if Last >= 0 then
            AReference.Last := Fresh[Last];
        end);
    end;
end;

procedure TSheetBook.GrowTable(ASheet: TSheet; ARow, ACol: Integer);
begin
  if not FGrowsTables then
    Exit;
  for var At := 0 to High(ASheet.FLayout.Tables) do
  begin
    var Table := ASheet.FLayout.Tables[At];
    var Area := Table.Area;
    var IsBelow := not Table.HasTotals and (ARow = Area.Bottom + 1) and (ACol >= Area.Left) and (ACol <= Area.Right);
    if not IsBelow and not ((ACol = Area.Right + 1) and (ARow >= Area.Top) and (ARow <= Area.Bottom)) then
      Continue;
    var Added := if IsBelow then TSheetArea.Make(ARow, Area.Left, ARow, Area.Right) else TSheetArea.Make(Area.Top, ACol, Area.Bottom, ACol);
    var IsFree := True;
    for var I := Added.Top to Added.Bottom do
      for var J := Added.Left to Added.Right do
        IsFree := IsFree and ((I = ARow) and (J = ACol) or (ASheet.ValueAt(I, J)^.IsEmpty and not ASheet.HasFormula(I, J)));
    for var Item in ASheet.FLayout.Merges do
      IsFree := IsFree and not Item.Meets(Added);
    for var Item in ASheet.FLayout.Tables do
      IsFree := IsFree and not Item.Area.Meets(Added);
    { what speaks of the table by its name would speak of itself in there }
    if not IsFree or (ASheet.HasFormula(ARow, ACol) and ContainsText(CellState(ASheet, ARow, ACol).Formula, Table.Name)) then
      Exit;

    var Layout := ASheet.FLayout.Copied;
    Layout.Tables[At].SortXml := '';
    if IsBelow then
      Inc(Layout.Tables[At].Area.Bottom)
    else
    begin
      Inc(Layout.Tables[At].Area.Right);
      SetLength(Layout.Tables[At].Columns, Length(Table.Columns) + 1);
    end;
    WriteLayout(ASheet, Layout);
    { what speaks of all its rows speaks of this one too }
    if IsBelow then
    begin
      var Data := Table.DataArea;
      var Changed: TArray<TCellRecord> := nil;
      for var Formula in FFormulas do
      begin
        { a sum just below the table keeps to what was above it }
        if (Pos(':', Formula.Text) = 0) or (Formula.Sheet = ASheet) and (Formula.Area.Top = ARow) and (Formula.Area.Left = ACol) then
          Continue;
        var Text := AdjustedFormula(Formula.Text, Formula.Sheet.Name, ASheet.Name, True, SheetRowLimit, 1, [Data]);
        if Text = Formula.Text then
          Continue;
        var Item := Default(TCellRecord);
        Item.Sheet := Formula.Sheet;
        Item.Row := Formula.Area.Top;
        Item.Col := Formula.Area.Left;
        Item.After := CellState(Formula.Sheet, Item.Row, Item.Col);
        Item.After.Formula := Text;
        Changed := Changed + [Item];
      end;
      for var Item in Changed do
        Write(Item.Sheet, Item.Row, Item.Col, Item.After);
    end;
    { like the row above it }
    if IsBelow then
      for var I := 0 to High(Table.Columns) do
      begin
        var State := CellState(ASheet, ARow, Area.Left + I);
        if State.Style = 0 then
          State.Style := ASheet.StyleIndexAt(ARow - 1, Area.Left + I);
        if (Table.Columns[I].Formula <> '') and (Area.Left + I <> ACol) then
        begin
          State.HasFormula := True;
          State.Formula := CopiedFormula(Table.Columns[I].Formula, ARow - Table.DataArea.Top, 0);
        end;
        State.IsThere := State.HasFormula or not State.Value.IsEmpty or (State.Style <> 0);
        if State.IsThere then
          Write(ASheet, ARow, Area.Left + I, State);
      end;
    Exit;
  end;
end;

{ ---- filters ---- }

procedure TSheetBook.ShowFiltered(var ALayout: TSheetLayout; const AArea: TSheetArea);
begin
  for var I := AArea.Top to Min(AArea.Bottom, High(ALayout.Rows)) do
    ALayout.Rows[I].IsHidden := False;
end;

procedure TSheetBook.DropFilter(var ALayout: TSheetLayout);
begin
  var Rest: string;
  var IsOn := False;
  for var Column in ReadFilterColumns(ALayout.FilterXml, Rest) do
    IsOn := IsOn or (Column.Kind <> fkNone);
  if IsOn then
    ShowFiltered(ALayout, ALayout.FilterArea);
  ALayout.HasFilter := False;
  ALayout.FilterXml := '';
  ALayout.SortXml := '';
end;

procedure TSheetBook.GrowFilter(ASheet: TSheet; var ALayout: TSheetLayout);
begin
  while ALayout.FilterArea.Bottom < ASheet.UsedRows - 1 do
  begin
    var Next := TSheetArea.Make(ALayout.FilterArea.Bottom + 1, ALayout.FilterArea.Left, ALayout.FilterArea.Bottom + 1,
      ALayout.FilterArea.Right);
    var IsEmpty := True;
    for var I := Next.Left to Next.Right do
      IsEmpty := IsEmpty and ASheet.ValueAt(Next.Top, I)^.IsEmpty and not ASheet.HasFormula(Next.Top, I);
    for var Table in ALayout.Tables do
      IsEmpty := IsEmpty or Table.Area.Meets(Next);
    if IsEmpty then
      Exit;
    ALayout.FilterArea.Bottom := Next.Top;
  end;
end;

{ the numbers of a column, for a condition that needs them all }
function ColumnNumbers(ASheet: TSheet; const AColumn: TFilterColumn; const AData: TSheetArea): TArray<Double>;
begin
  Result := nil;
  if not (AColumn.Kind in [fkTop, fkDynamic]) then
    Exit;
  SetLength(Result, AData.RowCount);
  var Count := 0;
  for var I := AData.Top to AData.Bottom do
  begin
    var Value := ASheet.ValueAt(I, AData.Left + AColumn.Col);
    if Value^.IsNumber or Value^.IsError then
    begin
      Result[Count] := if Value^.IsError then Double(NaN) else Value^.Number;
      Inc(Count);
    end;
  end;
  SetLength(Result, Count);
end;

function FitsCell(AJudge: TFilterJudge; const AColumn: TFilterColumn; ASheet: TSheet; ARow, ACol: Integer): Boolean;
begin
  Result := AJudge.Fits(ASheet.ValueAt(ARow, ACol)^, if AColumn.Kind in [fkValues, fkRules] then ASheet.ShownText(ARow, ACol) else '',
    ((AColumn.Kind = fkDynamic) or (AColumn.Dates <> nil)) and IsDateFormat(ASheet.Style[ARow, ACol].NumberFormat));
end;

procedure TSheetBook.Sift(ASheet: TSheet; var ALayout: TSheetLayout; ATable: Integer);
begin
  if ATable < 0 then
    GrowFilter(ASheet, ALayout);
  var Data := if ATable < 0 then ALayout.FilterArea else ALayout.Tables[ATable].DataArea;
  if ATable < 0 then
    Inc(Data.Top);
  var Rest: string;
  var Columns := ReadFilterColumns(if ATable < 0 then ALayout.FilterXml else ALayout.Tables[ATable].FilterXml, Rest);
  var Judges := autofree TObjectList<TFilterJudge>.Create;
  var IsKnown := True;
  for var Column in Columns do
  begin
    Judges.Add(TFilterJudge.Create(Column, ColumnNumbers(ASheet, Column, Data), Now));
    IsKnown := IsKnown and Judges[Judges.Count - 1].IsKnown;
  end;
  if Length(ALayout.Rows) <= Data.Bottom then
    SetLength(ALayout.Rows, Data.Bottom + 1);
  for var I := Data.Top to Data.Bottom do
  begin
    { where this cannot tell, a row that was hidden stays so }
    var IsSeen := IsKnown or not ALayout.Rows[I].IsHidden;
    for var J := 0 to High(Columns) do
      if IsSeen then
        IsSeen := FitsCell(Judges[J], Columns[J], ASheet, I, Data.Left + Columns[J].Col);
    ALayout.Rows[I].IsHidden := not IsSeen;
  end;
end;

procedure TSheetBook.AddFilter(ASheet: TSheet; const AArea: TSheetArea);
begin
  var Layout := ASheet.FLayout.Copied;
  var IsOfTable := False;
  for var I := 0 to High(Layout.Tables) do
    if Layout.Tables[I].Area.Contains(AArea.Top, AArea.Left) then
    begin
      IsOfTable := True;
      Layout.Tables[I].HasFilter := True;
    end;
  if not IsOfTable then
  begin
    { of some cells it goes down as far as there is something }
    var Area := ASheet.RegionAt(AArea.Top, AArea.Left);
    if not AArea.IsCell then
      Area := TSheetArea.Make(AArea.Top, AArea.Left, Max(AArea.Top, Min(AArea.Bottom, ASheet.UsedRows - 1)),
        Max(AArea.Left, Min(AArea.Right, ASheet.UsedCols - 1)));
    var IsEmpty := True;
    for var I := Area.Top to Area.Bottom do
      for var J := Area.Left to Area.Right do
        IsEmpty := IsEmpty and ASheet.ValueAt(I, J)^.IsEmpty;
    for var Table in Layout.Tables do
      if Table.Area.Meets(Area) then
        raise ESpreadsheet.Create(SRes(@SSheetTableMeets));
    if IsEmpty then
      raise ESpreadsheet.Create(SRes(@SSheetNothingToFilter));
    if Layout.HasFilter then
      DropFilter(Layout);
    Layout.HasFilter := True;
    Layout.FilterArea := Area;
    GrowFilter(ASheet, Layout);
  end;
  BeginChange;
  try
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.DeleteFilter(ASheet: TSheet; ATable: Integer);
begin
  var Layout := ASheet.FLayout.Copied;
  if ATable < 0 then
    DropFilter(Layout)
  else
  begin
    if ASheet.FLayout.Tables[ATable].FilterXml <> '' then
      ShowFiltered(Layout, Layout.Tables[ATable].DataArea);
    Layout.Tables[ATable].HasFilter := False;
    Layout.Tables[ATable].FilterXml := '';
  end;
  BeginChange;
  try
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.SetFilterColumn(ASheet: TSheet; ATable: Integer; const AColumn: TFilterColumn);
begin
  var Layout := ASheet.FLayout.Copied;
  var Rest: string;
  var Columns: TArray<TFilterColumn> := nil;
  var Fresh := AColumn;
  for var Column in ReadFilterColumns(if ATable < 0 then Layout.FilterXml else Layout.Tables[ATable].FilterXml, Rest) do
    if Column.Col <> AColumn.Col then
      Columns := Columns + [Column]
    else
      Fresh.HidesButton := Column.HidesButton;
  var Xml := FilterColumnsXml(Columns + [Fresh], Rest);
  if ATable < 0 then
    Layout.FilterXml := Xml
  else
    Layout.Tables[ATable].FilterXml := Xml;
  Sift(ASheet, Layout, ATable);
  BeginChange;
  try
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.ClearFilter(ASheet: TSheet; ATable: Integer);
begin
  var Layout := ASheet.FLayout.Copied;
  var Rest: string;
  var Columns := ReadFilterColumns(if ATable < 0 then Layout.FilterXml else Layout.Tables[ATable].FilterXml, Rest);
  for var I := 0 to High(Columns) do
    Columns[I].Xml := '';
  if ATable < 0 then
    Layout.FilterXml := FilterColumnsXml(Columns, Rest)
  else
    Layout.Tables[ATable].FilterXml := FilterColumnsXml(Columns, Rest);
  Sift(ASheet, Layout, ATable);
  BeginChange;
  try
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.ApplyFilter(ASheet: TSheet; ATable: Integer);
begin
  var Layout := ASheet.FLayout.Copied;
  Sift(ASheet, Layout, ATable);
  BeginChange;
  try
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

function TSheetBook.FilterItems(ASheet: TSheet; ATable, ACol: Integer): TArray<TFilterItem>;
begin
  Result := nil;
  var Layout := ASheet.FLayout;
  if ATable < 0 then
    GrowFilter(ASheet, Layout);
  var Data := if ATable < 0 then Layout.FilterArea else Layout.Tables[ATable].DataArea;
  if ATable < 0 then
    Inc(Data.Top);
  var Rest: string;
  var Columns := ReadFilterColumns(if ATable < 0 then Layout.FilterXml else Layout.Tables[ATable].FilterXml, Rest);
  var Judges := autofree TObjectList<TFilterJudge>.Create;
  for var Column in Columns do
    Judges.Add(TFilterJudge.Create(Column, ColumnNumbers(ASheet, Column, Data), Now));
  var Places := autofree TDictionary<string, Integer>.Create;
  var Items := autofree TList<TFilterItem>.Create;
  for var I := Data.Top to Data.Bottom do
  begin
    var Item := Default(TFilterItem);
    Item.Value := ASheet.ValueAt(I, ACol)^;
    Item.Text := Trim(ASheet.ShownText(I, ACol));
    Item.IsSeen := True;
    var IsWanted := True;
    for var J := 0 to High(Columns) do
      if Columns[J].Col <> ACol - Data.Left then
        IsWanted := IsWanted and FitsCell(Judges[J], Columns[J], ASheet, I, Data.Left + Columns[J].Col)
      else if Judges[J].IsKnown then
        Item.IsSeen := FitsCell(Judges[J], Columns[J], ASheet, I, ACol)
      else
        Item.IsSeen := not ASheet.IsHiddenRow(I);
    if not IsWanted then
      Continue;
    Item.IsDate := Item.Value.IsNumber and IsFilterDate(Item.Value.Number) and IsDateFormat(ASheet.Style[I, ACol].NumberFormat);
    var Key := if Item.IsDate then #1 + IntToStr(Round(Item.Value.Number * 86400)) else AnsiUpperCase(Item.Text);
    var At: Integer;
    if Places.TryGetValue(Key, At) then
    begin
      if Item.IsSeen and not Items[At].IsSeen then
      begin
        var Known := Items[At];
        Known.IsSeen := True;
        Items[At] := Known;
      end;
      Continue;
    end;
    Places.Add(Key, Items.Add(Item));
  end;
  Result := Items.ToArray;
  TArray.Sort<TFilterItem>(Result, TComparer<TFilterItem>.Construct(
    function(const ALeft, ARight: TFilterItem): Integer
    begin
      { the dates are first, from the last year on; the empty ones are last }
      if ALeft.IsDate and ARight.IsDate then
        Result := FilterDateOf(ARight.Value.Number).Year - FilterDateOf(ALeft.Value.Number).Year
      else
        Result := Ord(ARight.IsDate) - Ord(ALeft.IsDate);
      if Result <> 0 then
        Exit;
      if (ALeft.Text = '') <> (ARight.Text = '') then
        Result := if ALeft.Text = '' then 1 else -1
      else
        Result := CompareValues(ALeft.Value, ARight.Value);
      if Result = 0 then
        Result := AnsiCompareText(ALeft.Text, ARight.Text);
    end));
end;

procedure TSheetBook.SortFilter(ASheet: TSheet; ATable, ACol: Integer; AIsFalling: Boolean);
begin
  BeginChange;
  try
    var Layout := ASheet.FLayout.Copied;
    if ATable < 0 then
      GrowFilter(ASheet, Layout);
    var Data := if ATable < 0 then Layout.FilterArea else Layout.Tables[ATable].DataArea;
    if ATable < 0 then
      Inc(Data.Top);
    Sort(ASheet, Data, ACol, AIsFalling);
    if ATable < 0 then
      Layout.SortXml := SortXmlOf(Data, ACol, AIsFalling)
    else
      Layout.Tables[ATable].SortXml := SortXmlOf(Data, ACol, AIsFalling);
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

{ ---- what depends on what ---- }

procedure TSheetBook.Bury(AFormula: TSheetFormula);
begin
  AFormula.IsAlive := False;
  { the last one takes its place in the list }
  var Last := FFormulas.Count - 1;
  FFormulas[AFormula.ListAt] := FFormulas[Last];
  FFormulas[AFormula.ListAt].ListAt := AFormula.ListAt;
  FFormulas.Delete(Last);
  FDead.Add(AFormula);
end;

procedure TSheetBook.FindSources(AFormula: TSheetFormula);
var
  Found: TArray<TSheetPlace>;
  Seen: TArray<TFormulaTree>;

  procedure Look(ATree: TFormulaTree);
  begin
    for var Node in ATree.Nodes do
      case Node.Kind of
        nkReference:
          if not Node.Reference.IsLost then
          begin
            var Place: TSheetPlace;
            Place.Sheet := if Node.Reference.SheetName = '' then AFormula.Sheet else FindSheet(Node.Reference.SheetName);
            Place.Area := Node.Reference.Area;
            if Place.Sheet <> nil then
              Found := Found + [Place];
          end;
        nkTable, nkName:
          begin
            var Tree := if Node.Kind = nkTable then nil else FindNameTree(Node.Text, AFormula.Sheet);
            if Tree = nil then
            begin
              var Reference := Node.Table;
              if Node.Kind = nkName then
                Reference.TableName := Node.Text;
              var Place: TSheetPlace;
              if PlaceOfTable(Reference, AFormula.Sheet, AFormula.Area.Top, Place) = '' then
                Found := Found + [Place];
            end;
            var IsNew := Tree <> nil;
            for var Other in Seen do
              IsNew := IsNew and (Other <> Tree);
            if IsNew then
            begin
              Seen := Seen + [Tree];
              Look(Tree);
            end;
          end;
        nkCall:
          begin
            var Info := FindSheetFunction(Node.Text);
            if Info <> nil then
              AFormula.IsVolatile := AFormula.IsVolatile or Info^.IsVolatile;
          end;
      end;
  end;

begin
  Found := nil;
  Seen := nil;
  AFormula.IsVolatile := False;
  AFormula.IsSubtotal := False;
  if (AFormula.Tree <> nil) and not AFormula.IsForeign then
  begin
    Look(AFormula.Tree);
    for var Node in AFormula.Tree.Nodes do
      AFormula.IsSubtotal := AFormula.IsSubtotal or ((Node.Kind = nkCall) and ((Node.Text = 'SUBTOTAL') or (Node.Text = 'AGGREGATE')));
  end;
  AFormula.Sources := Found;
end;

procedure TSheetBook.Watch(AFormula: TSheetFormula);
begin
  for var Source in AFormula.Sources do
    Source.Sheet.FWatch.Add(AFormula, Source.Area);
end;

{ every formula anew: what they read, who watches whom. All of them are worked out again }
procedure TSheetBook.RelinkAll;
begin
  FNeedsRelink := False;
  FDead.Clear;
  for var Item in FSheets do
  begin
    Item.FWatch.Free;
    Item.FWatch := TSheetWatch.Create;
  end;
  for var Formula in FFormulas do
  begin
    FindSources(Formula);
    Watch(Formula);
  end;
end;

procedure TSheetBook.Await(AFormula: TSheetFormula);
begin
  if AFormula.IsForeign or (AFormula.State <> fsReady) then
    Exit;
  AFormula.State := fsWaiting;
  FWaiting.Add(AFormula);
end;

procedure TSheetBook.Touch(ASheet: TSheet; ARow, ACol: Integer);
begin
  { all will be worked out }
  if (FLoading > 0) or FNeedsRelink then
    Exit;
  var Found := autofree TList<TSheetFormula>.Create;
  ASheet.FWatch.Collect(ARow, ACol, FRound, Found);
  for var Formula in Found do
    Await(Formula);
end;

{ all that depends on what waits waits too }
procedure TSheetBook.Spread;
begin
  var Found := autofree TList<TSheetFormula>.Create;
  var At := 0;
  while At < FWaiting.Count do
  begin
    var Formula := FWaiting[At];
    Inc(At);
    if not Formula.IsAlive then
      Continue;
    Found.Clear;
    for var I := Formula.Area.Top to Formula.Area.Bottom do
      for var J := Formula.Area.Left to Formula.Area.Right do
        Formula.Sheet.FWatch.Collect(I, J, FRound, Found);
    for var Dependent in Found do
      Await(Dependent);
  end;
end;

function TSheetBook.Miss(AFormula: TSheetFormula): Boolean;
begin
  Result := FReader <> nil;
  if not Result then
    Exit;
  { what is asked for after the first one may be asked for only because that was empty }
  if FMissed = nil then
    FMissed := AFormula
  else if (AFormula.State = fsWaiting) and not AFormula.IsPending and not FReader.IsStrict then
  begin
    AFormula.IsPending := True;
    FNearby.Add(AFormula);
  end;
end;

{ False when it asked for a cell that is not ready: that is FMissed then, and nothing is written }
function TSheetBook.WorkOne(AFormula: TSheetFormula): Boolean;
begin
  var Area := AFormula.Area;
  FReader := AFormula;
  FMissed := nil;
  FNearby.Clear;
  try
    var Output := FCalculator.Calculate(AFormula.Tree, AFormula.Sheet, Area.Top, Area.Left, AFormula.IsArray or AFormula.IsByItem);
    var Rows := Output.RowCount;
    var Cols := Output.ColCount;
    var Values: TArray<TSheetValue>;
    SetLength(Values, Area.RowCount * Area.ColCount);
    for var I := 0 to Area.RowCount - 1 do
      for var J := 0 to Area.ColCount - 1 do
      begin
        var Row := if Rows = 1 then 0 else I;
        var Col := if Cols = 1 then 0 else J;
        var Value := if (Row >= Rows) or (Col >= Cols) then TSheetValue.OfError(ErrorMissing) else Output.At(Row, Col)^;
        if Value.IsEmpty then
          Value := TSheetValue.OfNumber(0);
        Values[I * Area.ColCount + J] := Value;
      end;
    Result := FMissed = nil;
    if Result then
      for var I := 0 to Area.RowCount - 1 do
        for var J := 0 to Area.ColCount - 1 do
          AFormula.Sheet.Need(Area.Top + I, Area.Left + J).Value := Values[I * Area.ColCount + J];
  finally
    FReader := nil;
  end;
end;

procedure TSheetBook.AddPending(AFormula: TSheetFormula; AIsWanted: Boolean);
begin
  if FPendingCount = Length(FPending) then
    SetLength(FPending, FPendingCount * 2 + 64);
  FPending[FPendingCount].Formula := AFormula;
  FPending[FPendingCount].IsWanted := AIsWanted;
  Inc(FPendingCount);
  AFormula.IsPending := True;
end;

{ those from ADownTo on go. Of a circle they are done; else they wait for their next turn }
procedure TSheetBook.DropPending(ADownTo: Integer; AIsCircle: Boolean);
begin
  while (FBegunCount > 0) and (FBegun[FBegunCount - 1] >= ADownTo) do
  begin
    Dec(FBegunCount);
    var Formula := FPending[FBegun[FBegunCount]].Formula;
    Formula.State := if AIsCircle then fsReady else fsWaiting;
    if not AIsCircle then
      Continue;
    Formula.IsCircle := True;
    if FIsIterating then
      { goes on from the values it has }
      FCircles.Add(Formula)
    else
    begin
      FHasCircle := True;
      for var I := Formula.Area.Top to Formula.Area.Bottom do
        for var J := Formula.Area.Left to Formula.Area.Right do
          Formula.Sheet.Need(I, J).Value := TSheetValue.OfNumber(0);
    end;
  end;
  while FPendingCount > ADownTo do
  begin
    Dec(FPendingCount);
    FPending[FPendingCount].Formula.IsPending := False;
  end;
end;

{ the last one begun asks for one that was begun before it, or for itself }
procedure TSheetBook.LeadBack(ATo: TSheetFormula);
begin
  for var I := FBegunCount - 1 downto 0 do
  begin
    var At := FBegun[I];
    if FPending[At].Formula = ATo then
    begin
      DropPending(At, True);
      Exit;
    end;
    if not FPending[At].IsWanted then
    begin
      { no circle: nobody has asked for this one yet. It comes after the one before it }
      DropPending(At, False);
      FPending[FBegun[I - 1]].Formula.IsStrict := True;
      Exit;
    end;
  end;
end;

{ A formula is begun; when it asks for a cell that is not ready, that one goes first and the formula is begun again. So
  only what is really read counts: not the other branch of an IF, not a range of which one row is meant. Nothing here
  calls itself: a chain may be a hundred thousand long }
procedure TSheetBook.WorkOut(AFormula: TSheetFormula);
begin
  FPendingCount := 0;
  FBegunCount := 0;
  AddPending(AFormula, True);
  while FPendingCount > 0 do
  begin
    var At := FPendingCount - 1;
    var Formula := FPending[At].Formula;
    if (Formula.State = fsReady) or
      ((Formula.State = fsWaiting) and not FPending[At].IsWanted and FPending[FBegun[FBegunCount - 1]].Formula.IsStrict) then
    begin
      Formula.IsPending := False;
      Dec(FPendingCount);
      Continue;
    end;
    if Formula.State = fsWaiting then
    begin
      Formula.State := fsWorking;
      Formula.IsStrict := False;
      if FBegunCount = Length(FBegun) then
        SetLength(FBegun, FBegunCount * 2 + 64);
      FBegun[FBegunCount] := At;
      Inc(FBegunCount);
    end;

    if WorkOne(Formula) then
    begin
      Formula.State := fsReady;
      Formula.IsCircle := False;
      Formula.IsPending := False;
      Dec(FBegunCount);
      Dec(FPendingCount);
    end
    else if FMissed.State = fsWaiting then
    begin
      { the first of the others is worked out first }
      for var I := FNearby.Count - 1 downto 0 do
        AddPending(FNearby[I], False);
      AddPending(FMissed, True);
    end
    else
    begin
      for var Other in FNearby do
        Other.IsPending := False;
      LeadBack(FMissed);
    end;
  end;
end;

{ the circles, and all that reads them, from the top of each sheet down, again and again }
procedure TSheetBook.Iterate;
begin
  FWaiting.Clear;
  Inc(FRound);
  for var Formula in FCircles do
    Await(Formula);
  FCircles.Clear;
  Spread;
  var Order := FWaiting.ToArray;
  FWaiting.Clear;
  for var Formula in Order do
    Formula.State := fsReady;
  TArray.Sort<TSheetFormula>(Order, TComparer<TSheetFormula>.Construct(
    function(const ALeft, ARight: TSheetFormula): Integer
    begin
      Result := if ALeft.Sheet = ARight.Sheet then 0 else Sign(IndexOf(ALeft.Sheet) - IndexOf(ARight.Sheet));
      if Result = 0 then
        Result := Sign(ALeft.Area.Top - ARight.Area.Top);
      if Result = 0 then
        Result := Sign(ALeft.Area.Left - ARight.Area.Left);
    end));
  for var Turn := 1 to FMaxIterations do
  begin
    var HasChanged := False;
    for var Formula in Order do
    begin
      if not Formula.IsAlive then
        Continue;
      var Before := Formula.Sheet.ValueAt(Formula.Area.Top, Formula.Area.Left)^;
      WorkOne(Formula);
      var After := Formula.Sheet.ValueAt(Formula.Area.Top, Formula.Area.Left);
      HasChanged := HasChanged or (Before.Kind <> After^.Kind) or (Before.Text <> After^.Text) or
        (Abs(Before.Number - After^.Number) >= FMaxChange);
    end;
    if not HasChanged then
      Break;
  end;
end;

procedure TSheetBook.Recalculate;
begin
  FTime := Now;
  FHasCircle := False;
  var IsAll := FNeedsRelink or (FDead.Count > FFormulas.Count + 1000);
  if IsAll then
  begin
    RelinkAll;
    FWaiting.Clear;
    for var Formula in FFormulas do
    begin
      Formula.State := fsReady;
      Await(Formula);
    end;
  end;
  if FWaiting.Count = 0 then
    Exit;
  if not IsAll then
    Spread;
  { WorkOut never adds to the list }
  FCalculator.Remember(True);
  try
    for var Formula in FWaiting do
      if Formula.IsAlive and (Formula.State = fsWaiting) then
        WorkOut(Formula);
  finally
    { while circles go round, values change }
    FCalculator.Remember(False);
  end;
  for var Formula in FWaiting do
    Formula.State := fsReady;
  FWaiting.Clear;
  if FCircles.Count > 0 then
    Iterate;
  Inc(FRound);
end;

procedure TSheetBook.Calculate;
begin
  FNeedsRelink := True;
  Recalculate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

{ ---- cells ---- }

function TSheetBook.CellState(ASheet: TSheet; ARow, ACol: Integer): TCellState;
begin
  Result := Default(TCellState);
  var Cell := ASheet.CellAt(ARow, ACol);
  if Cell = nil then
    Exit;
  Result.IsThere := True;
  Result.Value := Cell.Value;
  Result.Style := Cell.Style;
  if (Cell.Formula <> nil) and (Cell.Formula.Area.Top = ARow) and (Cell.Formula.Area.Left = ACol) then
  begin
    Result.HasFormula := True;
    Result.Formula := Cell.Formula.Text;
    Result.IsForeign := Cell.Formula.IsForeign;
    if Cell.Formula.IsArray then
    begin
      Result.ArrayRows := Cell.Formula.Area.RowCount;
      Result.ArrayCols := Cell.Formula.Area.ColCount;
    end;
  end;
end;

procedure TSheetBook.Put(ASheet: TSheet; ARow, ACol: Integer; const AState: TCellState);
begin
  var Cell := ASheet.CellAt(ARow, ACol);
  if (Cell <> nil) and (Cell.Formula <> nil) then
  begin
    var Old := Cell.Formula;
    if (Old.Area.Top = ARow) and (Old.Area.Left = ACol) then
    begin
      for var I := Old.Area.Top to Old.Area.Bottom do
        for var J := Old.Area.Left to Old.Area.Right do
          if (ASheet.CellAt(I, J) <> nil) and (ASheet.CellAt(I, J).Formula = Old) then
            ASheet.CellAt(I, J).Formula := nil;
      Bury(Old);
    end
    else if FLoading > 0 then
    begin
      { a file has the values of the other cells of an array formula after it }
      Cell.Style := AState.Style;
      Cell.Value := AState.Value;
      Exit;
    end
    else
      Cell.Formula := nil;
  end;
  if not AState.IsThere then
  begin
    ASheet.Drop(ARow, ACol);
    Touch(ASheet, ARow, ACol);
    Exit;
  end;
  Cell := ASheet.Need(ARow, ACol);
  Cell.Style := AState.Style;
  Cell.Value := AState.Value;
  if AState.HasFormula then
  begin
    var Formula := TSheetFormula.Create;
    Formula.Text := AState.Formula;
    Formula.Sheet := ASheet;
    Formula.IsArray := AState.ArrayRows > 0;
    Formula.Area := TSheetArea.Make(ARow, ACol, ARow + Max(AState.ArrayRows, 1) - 1, ACol + Max(AState.ArrayCols, 1) - 1);
    Formula.Tree := TFormulaTree.Parse(AState.Formula);
    Formula.IsForeign := AState.IsForeign or (Formula.Tree = nil);
    Formula.IsAlive := True;
    Formula.ListAt := FFormulas.Add(Formula);
    if not Formula.IsArray and (Formula.Tree <> nil) and (Pos('{', Formula.Text) > 0) then
      Formula.IsByItem := NeedsArray(Formula.Tree);
    for var I := Formula.Area.Top to Formula.Area.Bottom do
      for var J := Formula.Area.Left to Formula.Area.Right do
        ASheet.Need(I, J).Formula := Formula;
    if FLoading = 0 then
    begin
      FindSources(Formula);
      Watch(Formula);
      Await(Formula);
    end;
  end;
  Touch(ASheet, ARow, ACol);
end;

procedure TSheetBook.Write(ASheet: TSheet; ARow, ACol: Integer; const AState: TCellState);
begin
  var Before := CellState(ASheet, ARow, ACol);
  if not Before.IsThere and not AState.IsThere then
    Exit;
  var Change := TSheetChange.Create;
  Change.Kind := ckCell;
  Change.Sheet := ASheet;
  Change.Cell.Row := ARow;
  Change.Cell.Col := ACol;
  Change.Cell.Before := Before;
  Change.Cell.After := AState;
  { a change of the layout before it has no place }
  if (FStep.Changes.Count = 0) or ((FStep.Sheet = ASheet) and (FStep.Area.Top < 0)) then
  begin
    FStep.Sheet := ASheet;
    FStep.Area := TSheetArea.Cell(ARow, ACol);
  end
  else if FStep.Sheet = ASheet then
    FStep.Area := TSheetArea.Make(Min(FStep.Area.Top, ARow), Min(FStep.Area.Left, ACol), Max(FStep.Area.Bottom, ARow),
      Max(FStep.Area.Right, ACol));
  FStep.Changes.Add(Change);
  Put(ASheet, ARow, ACol, AState);
end;

procedure TSheetBook.WriteLayout(ASheet: TSheet; const ALayout: TSheetLayout);
begin
  var Change := TSheetChange.Create;
  Change.Kind := ckLayout;
  Change.Sheet := ASheet;
  Change.LayoutBefore := ASheet.FLayout;
  Change.LayoutAfter := ALayout;
  if FStep.Sheet = nil then
  begin
    FStep.Sheet := ASheet;
    FStep.Area := TSheetArea.Cell(-1, -1);
  end;
  FStep.Changes.Add(Change);
  PutLayout(ASheet, ALayout);
end;

procedure TSheetBook.PutLayout(ASheet: TSheet; const ALayout: TSheetLayout);
begin
  var Before := ASheet.FLayout.Rows;
  var WasFiltered := ASheet.IsFiltered;
  TablesChanged(ASheet.FLayout, ALayout);
  ASheet.SetLayout(ALayout);
  var IsSame := WasFiltered = ASheet.IsFiltered;
  for var I := 0 to Max(Length(Before), Length(ALayout.Rows)) - 1 do
    IsSame := IsSame and (((I < Length(Before)) and Before[I].IsHidden) = ((I < Length(ALayout.Rows)) and ALayout.Rows[I].IsHidden));
  if IsSame or (FLoading > 0) then
    Exit;
  for var Formula in FFormulas do
    if Formula.IsSubtotal then
      Await(Formula);
end;

procedure TSheetBook.CheckArrays(ASheet: TSheet; const AArea: TSheetArea);
begin
  for var Formula in FFormulas do
    if Formula.IsArray and (Formula.Sheet = ASheet) and Formula.Area.Meets(AArea) and
      not (AArea.Contains(Formula.Area.Top, Formula.Area.Left) and AArea.Contains(Formula.Area.Bottom, Formula.Area.Right)) then
      raise ESpreadsheet.Create(SRes(@SSheetPartOfArray));
end;

{ ---- steps ---- }

procedure TSheetBook.BeginChange;
begin
  if FDepth = 0 then
    FStep := TChangeStep.Create;
  Inc(FDepth);
end;

procedure TSheetBook.EndChange;
begin
  if FDepth > 1 then
  begin
    Dec(FDepth);
    Exit;
  end;
  if FStep.Changes.Count > 0 then
    FollowHeaders;
  if FStep.Changes.Count > 0 then
  begin
    { the time and random numbers are new after each change }
    for var Formula in FFormulas do
      if Formula.IsVolatile then
        Await(Formula);
    FIsModified := True;
    FRedo.Clear;
    FUndo.Add(FStep);
    if FUndo.Count > UndoSteps then
      FUndo.Delete(0);
  end
  else
    FStep.Free;
  FStep := nil;
  FDepth := 0;
  Recalculate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TSheetBook.SetFormulaText(ASheet: TSheet; ARow, ACol: Integer; const AText: string);
begin
  var Cell := ASheet.CellAt(ARow, ACol);
  if (Cell = nil) or (Cell.Formula = nil) then
    Exit;
  Cell.Formula.Text := AText;
  FreeAndNil(Cell.Formula.Tree);
  Cell.Formula.Tree := TFormulaTree.Parse(AText);
  if Cell.Formula.Tree = nil then
    Cell.Formula.IsForeign := True;
end;

procedure TSheetBook.Replay(AStep: TChangeStep; AIsBack: Boolean);
begin
  for var Turn := 0 to AStep.Changes.Count - 1 do
  begin
    var Change := AStep.Changes[if AIsBack then AStep.Changes.Count - 1 - Turn else Turn];
    case Change.Kind of
      ckCell:
        Put(Change.Sheet, Change.Cell.Row, Change.Cell.Col, if AIsBack then Change.Cell.Before else Change.Cell.After);
      ckLayout:
        begin
          var Layout := (if AIsBack then Change.LayoutBefore else Change.LayoutAfter).Copied;
          PutLayout(Change.Sheet, Layout);
        end;
      ckNames:
        begin
          FNames := Copy(if AIsBack then Change.NamesBefore else Change.NamesAfter);
          NamesChanged;
        end;
      ckShift:
        begin
          FNeedsRelink := True;
          if AIsBack then
          begin
            Change.Sheet.Shift(Change.IsRows, Change.At, -Change.Count);
            ShiftLines(Change.Sheet, Change.IsRows, Change.At, -Change.Count);
            for var Item in Change.Lost do
              Put(Change.Sheet, Item.Row, Item.Col, Item.Before);
            for var Item in Change.Formulas do
              SetFormulaText(Item.Sheet, Item.Row, Item.Col, Item.Before.Formula);
            FNames := Copy(Change.NamesBefore);
          end
          else
          begin
            for var Item in Change.Formulas do
              SetFormulaText(Item.Sheet, Item.Row, Item.Col, Item.After.Formula);
            for var Item in Change.Lost do
              Put(Change.Sheet, Item.Row, Item.Col, Default(TCellState));
            Change.Sheet.Shift(Change.IsRows, Change.At, Change.Count);
            ShiftLines(Change.Sheet, Change.IsRows, Change.At, Change.Count);
            FNames := Copy(Change.NamesAfter);
          end;
          NamesChanged;
        end;
    end;
  end;
  FIsModified := True;
  for var Formula in FFormulas do
    if Formula.IsVolatile then
      Await(Formula);
  Recalculate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TSheetBook.Undo;
begin
  if not CanUndo then
    Exit;
  var Step := FUndo.Extract(FUndo[FUndo.Count - 1]);
  FRedo.Add(Step);
  Replay(Step, True);
end;

procedure TSheetBook.Redo;
begin
  if not CanRedo then
    Exit;
  var Step := FRedo.Extract(FRedo[FRedo.Count - 1]);
  FUndo.Add(Step);
  Replay(Step, False);
end;

function TSheetBook.CanUndo: Boolean;
begin
  Result := (FUndo.Count > 0) and (FDepth = 0);
end;

function TSheetBook.CanRedo: Boolean;
begin
  Result := (FRedo.Count > 0) and (FDepth = 0);
end;

procedure TSheetBook.ForgetChanges;
begin
  FUndo.Clear;
  FRedo.Clear;
end;

function TSheetBook.LastPlace(out ASheet: TSheet; out AArea: TSheetArea): Boolean;
begin
  { after an undo it is the first to do again }
  var Step: TChangeStep := nil;
  if FRedo.Count > 0 then
    Step := FRedo[FRedo.Count - 1]
  else if FUndo.Count > 0 then
    Step := FUndo[FUndo.Count - 1];
  Result := (Step <> nil) and (Step.Sheet <> nil);
  if Result then
  begin
    ASheet := Step.Sheet;
    AArea := Step.Area;
  end;
end;

{ ---- typing ---- }

{ What a formula in a cell without a format looks like, as Excel has it: like the first it adds up, a day for TODAY, money
  for PMT. A product and any other function have no look of their own. }
function TSheetBook.UsualFormat(AFormula: TSheetFormula): string;

  { False: it is a plain number whatever it reads }
  function Look(ANode: TFormulaNode; out AFormat: string): Boolean;
  begin
    AFormat := '';
    Result := True;
    case ANode.Kind of
      nkReference:
        if not ANode.Reference.IsLost then
        begin
          var Source := if ANode.Reference.SheetName = '' then AFormula.Sheet else FindSheet(ANode.Reference.SheetName);
          if Source <> nil then
            AFormat := Source.Style[ANode.Reference.Area.Top, ANode.Reference.Area.Left].NumberFormat;
          if (AFormat = 'General') or (AFormat = '@') then
            AFormat := '';
        end;
      nkTable:
        begin
          var Place: TSheetPlace;
          if PlaceOfTable(ANode.Table, AFormula.Sheet, AFormula.Area.Top, Place) = '' then
            AFormat := Place.Sheet.Style[Place.Area.Top, Place.Area.Left].NumberFormat;
          if (AFormat = 'General') or (AFormat = '@') then
            AFormat := '';
        end;
      nkNegative:
        Result := Look(ANode.Items[0], AFormat);
      nkBinary:
        begin
          if (ANode.Text <> '+') and (ANode.Text <> '-') then
            Exit(False);
          var Other: string;
          if not Look(ANode.Items[0], AFormat) or not Look(ANode.Items[1], Other) then
          begin
            AFormat := '';
            Exit(False);
          end;
          { days between two days }
          if (ANode.Text = '-') and (Pos('d', AFormat) > 0) and (Pos('d', Other) > 0) and IsDateFormat(AFormat) and IsDateFormat(Other) then
          begin
            AFormat := '';
            Exit(False);
          end;
          if AFormat = '' then
            AFormat := Other;
        end;
      nkCall:
        case ANode.Text of
          'TODAY', 'DATE': AFormat := 'yyyy-mm-dd';
          'NOW': AFormat := 'yyyy-mm-dd h:mm';
          'TIME': AFormat := 'h:mm AM/PM';
          'PMT', 'IPMT', 'PPMT', 'FV', 'PV', 'NPV', 'SLN', 'SYD', 'DB', 'DDB': AFormat := '"₩"#,##0;[Red]-"₩"#,##0';
          'IRR', 'RATE', 'MIRR': AFormat := '0%';
          'SUM', 'AVERAGE', 'MAX', 'MIN', 'ROUND', 'ROUNDUP', 'ROUNDDOWN', 'TRUNC', 'INT', 'MOD', 'MEDIAN':
            for var Item in ANode.Items do
              if Look(Item, AFormat) and (AFormat <> '') then
                Break;
        else
          Result := False;
        end;
    end;
  end;

begin
  if not Look(AFormula.Tree.Root, Result) then
    Result := '';
end;

function TSheetBook.TypeIn(ASheet: TSheet; ARow, ACol: Integer; const AText: string): Boolean;
begin
  Result := True;
  var State := CellState(ASheet, ARow, ACol);
  var Style := StyleAt(ASheet.StyleIndexAt(ARow, ACol));
  State.Style := ASheet.StyleIndexAt(ARow, ACol);
  State.HasFormula := False;
  State.ArrayRows := 0;
  State.ArrayCols := 0;
  State.IsForeign := False;
  State.IsThere := True;
  if (Length(AText) > 1) and (AText[1] = '=') and (Style.NumberFormat <> '@') then
  begin
    var Text := Trim(Copy(AText, 2, MaxInt));
    var Tree := TFormulaTree.Parse(Text);
    if Tree = nil then
    begin
      { =SUM(A1:A3 }
      Tree := TFormulaTree.Parse(Text + ')');
      if Tree = nil then
        Exit(False);
      Text := Text + ')';
    end;
    var IsByItem := NeedsArray(Tree);
    Tree.Free;
    Text := TidyFormula(Text);
    if not OwnTables(Text, ASheet, ARow, ACol) then
      Exit(False);
    CheckArrays(ASheet, TSheetArea.Cell(ARow, ACol));
    BeginChange;
    try
      State.HasFormula := True;
      State.Formula := Text;
      State.Value := TSheetValue.OfNumber(0);
      if IsByItem then
      begin
        State.ArrayRows := 1;
        State.ArrayCols := 1;
      end;
      Write(ASheet, ARow, ACol, State);
      GrowTable(ASheet, ARow, ACol);
      if Style.NumberFormat = 'General' then
      begin
        var Usual := UsualFormat(ASheet.CellAt(ARow, ACol).Formula);
        if Usual <> '' then
          ChangeStyle(ASheet, TSheetArea.Cell(ARow, ACol),
            procedure(var AStyle: TSheetStyle)
            begin
              AStyle.NumberFormat := Usual;
            end);
      end;
    finally
      EndChange;
    end;
    Exit;
  end;

  var Shown := '';
  State.Value := if Style.NumberFormat = '@' then TSheetValue.OfText(AText) else ReadTyped(AText, Shown);
  if AText = '' then
    State.Value := TSheetValue.Empty;
  if State.Value.IsNumber and (Shown = '') and (Pos('%', Style.NumberFormat) > 0) then
    State.Value.Number := State.Value.Number / 100;
  if (Shown <> '') and ((Style.NumberFormat = 'General') or (IsDateFormat(Shown) <> IsDateFormat(Style.NumberFormat))) then
  begin
    Style.NumberFormat := Shown;
    State.Style := StyleIndex(Style);
  end;
  { a text of several lines needs them }
  if (State.Value.Kind = svText) and (Pos(#10, State.Value.Text) > 0) and not Style.Wrap then
  begin
    Style.Wrap := True;
    State.Style := StyleIndex(Style);
  end;
  State.IsThere := not State.Value.IsEmpty or (State.Style <> 0);
  CheckArrays(ASheet, TSheetArea.Cell(ARow, ACol));
  BeginChange;
  try
    Write(ASheet, ARow, ACol, State);
    if not State.Value.IsEmpty then
      GrowTable(ASheet, ARow, ACol);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.SetArrayFormula(ASheet: TSheet; const AArea: TSheetArea; const AText: string);
begin
  var Text := if AText.StartsWith('=') then Copy(AText, 2, MaxInt) else AText;
  var Tree := TFormulaTree.Parse(Text);
  if Tree = nil then
    raise ESpreadsheet.Create(SRes(@SSheetBadFormula));
  Tree.Free;
  Text := TidyFormula(Text);
  if not OwnTables(Text, ASheet, AArea.Top, AArea.Left) then
    raise ESpreadsheet.Create(SRes(@SSheetBadFormula));
  CheckArrays(ASheet, AArea);
  BeginChange;
  try
    ClearContents(ASheet, AArea);
    var State := CellState(ASheet, AArea.Top, AArea.Left);
    State.IsThere := True;
    State.Style := ASheet.StyleIndexAt(AArea.Top, AArea.Left);
    State.HasFormula := True;
    State.Formula := Text;
    State.ArrayRows := AArea.RowCount;
    State.ArrayCols := AArea.ColCount;
    Write(ASheet, AArea.Top, AArea.Left, State);
  finally
    EndChange;
  end;
end;

function TSheetBook.EditText(ASheet: TSheet; ARow, ACol: Integer): string;
begin
  var Cell := ASheet.CellAt(ARow, ACol);
  if Cell = nil then
    Exit('');
  if Cell.Formula <> nil then
  begin
    Result := '=' + Cell.Formula.Text;
    { a table is not named in itself }
    for var Table in ASheet.FLayout.Tables do
      if Table.Area.Contains(ARow, ACol) then
        Exit('=' + MapTables(Cell.Formula.Text,
          procedure(var AReference: TTableReference)
          begin
            if not AReference.IsBare and (AReference.TableName = Table.Name) and (AReference.AsText <> Table.Name) then
              AReference.TableName := '';
          end));
    Exit;
  end;
  var Format := StyleAt(Cell.Style).NumberFormat;
  case Cell.Value.Kind of
    svNumber:
      if IsDateFormat(Format) and (Cell.Value.Number >= 0) then
      begin
        { a day and a time have two spaces between them }
        var HasTime := Frac(Cell.Value.Number) <> 0;
        Result := ShowValue(Cell.Value, if HasTime or (Cell.Value.Number < 1) then
          (if Cell.Value.Number < 1 then '' else 'yyyy-mm-dd  ') + 'h:mm:ss AM/PM' else 'yyyy-mm-dd');
      end
      else if Pos('%', Format) > 0 then
        Result := PlainNumber(Cell.Value.Number * 100) + '%'
      else
        Result := PlainNumber(Cell.Value.Number);
    svText:
      begin
        Result := Cell.Value.Text;
        var Shown: string;
        if (Format <> '@') and ((ReadTyped(Result, Shown).Kind <> svText) or Result.StartsWith('=') or Result.StartsWith('''')) then
          Result := '''' + Result;
      end;
  else
    Result := Cell.Value.AsText;
  end;
end;

procedure TSheetBook.SetCellValue(ASheet: TSheet; ARow, ACol: Integer; const AValue: TSheetValue);
begin
  CheckArrays(ASheet, TSheetArea.Cell(ARow, ACol));
  BeginChange;
  try
    var State := Default(TCellState);
    State.IsThere := True;
    State.Style := ASheet.StyleIndexAt(ARow, ACol);
    State.Value := AValue;
    Write(ASheet, ARow, ACol, State);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.ClearContents(ASheet: TSheet; const AArea: TSheetArea);
begin
  CheckArrays(ASheet, AArea);
  BeginChange;
  try
    for var I := AArea.Top to Min(AArea.Bottom, ASheet.UsedRows - 1) do
      for var J := AArea.Left to Min(AArea.Right, ASheet.UsedCols - 1) do
      begin
        var State := CellState(ASheet, I, J);
        if not State.IsThere or (State.Value.IsEmpty and not State.HasFormula) then
          Continue;
        var Emptied := Default(TCellState);
        Emptied.Style := State.Style;
        Emptied.IsThere := State.Style <> 0;
        Write(ASheet, I, J, Emptied);
      end;
    { a column without anything has no formula of its own any more }
    for var I := 0 to High(ASheet.FLayout.Tables) do
      for var J := 0 to High(ASheet.FLayout.Tables[I].Columns) do
      begin
        if ASheet.FLayout.Tables[I].Columns[J].Formula = '' then
          Continue;
        var Data := ASheet.FLayout.Tables[I].DataArea;
        Data.Left := Data.Left + J;
        Data.Right := Data.Left;
        if not Data.Meets(AArea) then
          Continue;
        var IsEmpty := True;
        for var Row := Data.Top to Data.Bottom do
          IsEmpty := IsEmpty and ASheet.ValueAt(Row, Data.Left)^.IsEmpty and not ASheet.HasFormula(Row, Data.Left);
        if not IsEmpty then
          Continue;
        var Layout := ASheet.FLayout.Copied;
        Layout.Tables[I].Columns[J].Formula := '';
        WriteLayout(ASheet, Layout);
      end;
  finally
    EndChange;
  end;
end;

procedure TSheetBook.ClearAll(ASheet: TSheet; const AArea: TSheetArea);
begin
  BeginChange;
  try
    TakeTables(ASheet, AArea, True);
    ClearContents(ASheet, AArea);
    Unmerge(ASheet, AArea);
    ChangeStyle(ASheet, AArea,
      procedure(var AStyle: TSheetStyle)
      begin
        AStyle := TSheetStyle.Standard;
      end);
  finally
    EndChange;
  end;
end;

{ ---- looks ---- }

procedure TSheetBook.ChangeLines(ASheet: TSheet; AIsRows: Boolean; AFirst, ALast: Integer; const AChange: TLineChange);
begin
  BeginChange;
  try
    var Layout := ASheet.FLayout.Copied;
    if AIsRows then
    begin
      if Length(Layout.Rows) <= ALast then
        SetLength(Layout.Rows, ALast + 1);
      for var I := AFirst to ALast do
        AChange(Layout.Rows[I]);
    end
    else
    begin
      if Length(Layout.Columns) <= ALast then
        SetLength(Layout.Columns, ALast + 1);
      for var I := AFirst to ALast do
        AChange(Layout.Columns[I]);
    end;
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.ChangeStyle(ASheet: TSheet; const AArea: TSheetArea; const AChange: TStyleChange);

  { the same change of the same style again and again }
  var
    Known: TDictionary<Integer, Integer>;

  function Changed(AIndex: Integer): Integer;
  begin
    if Known.TryGetValue(AIndex, Result) then
      Exit;
    var Style := StyleAt(AIndex);
    AChange(Style);
    Result := StyleIndex(Style);
    Known.Add(AIndex, Result);
  end;

begin
  var IsColumns := AArea.RowCount = SheetRowLimit;
  var IsRows := not IsColumns and (AArea.ColCount = SheetColLimit);
  Known := TDictionary<Integer, Integer>.Create;
  BeginChange;
  try
    if IsColumns or IsRows then
    begin
      var Layout := ASheet.FLayout.Copied;
      if IsColumns then
      begin
        if Length(Layout.Columns) <= AArea.Right then
          SetLength(Layout.Columns, AArea.Right + 1);
        for var I := AArea.Left to AArea.Right do
          Layout.Columns[I].Style := Changed(Layout.Columns[I].Style);
        { where a row has a style of its own }
        for var I := 0 to High(Layout.Rows) do
          if Layout.Rows[I].Style <> 0 then
            if AArea.ColCount = SheetColLimit then
              Layout.Rows[I].Style := Changed(Layout.Rows[I].Style);
      end
      else
      begin
        if Length(Layout.Rows) <= AArea.Bottom then
          SetLength(Layout.Rows, AArea.Bottom + 1);
        for var I := AArea.Top to AArea.Bottom do
          Layout.Rows[I].Style := Changed(Layout.Rows[I].Style);
      end;
      for var I := AArea.Top to Min(AArea.Bottom, ASheet.UsedRows - 1) do
        for var J := AArea.Left to Min(AArea.Right, ASheet.UsedCols - 1) do
        begin
          var State := CellState(ASheet, I, J);
          if not State.IsThere then
            Continue;
          State.Style := Changed(State.Style);
          Write(ASheet, I, J, State);
        end;
      WriteLayout(ASheet, Layout);
      Exit;
    end;
    for var I := AArea.Top to AArea.Bottom do
      for var J := AArea.Left to AArea.Right do
      begin
        var State := CellState(ASheet, I, J);
        var Old := ASheet.StyleIndexAt(I, J);
        State.Style := Changed(Old);
        if State.Style = Old then
          Continue;
        var Cell := ASheet.CellAt(I, J);
        { a part of an array formula: only its look changes }
        State.IsThere := State.HasFormula or not State.Value.IsEmpty or (State.Style <> 0);
        if (Cell <> nil) and (Cell.Formula <> nil) and not State.HasFormula then
        begin
          Cell.Style := State.Style;
          Continue;
        end;
        Write(ASheet, I, J, State);
      end;
  finally
    Known.Free;
    EndChange;
  end;
end;

procedure TSheetBook.ChangeSeenStyle(ASheet: TSheet; const AArea: TSheetArea; const AChange: TStyleChange);
begin
  var Parts := ASheet.SeenParts(AArea);
  BeginChange;
  try
    if (Length(Parts) < 2) or (AArea.RowCount < SheetRowLimit) then
    begin
      for var Part in Parts do
        ChangeStyle(ASheet, Part, AChange);
      Exit;
    end;
    { whole columns stay whole: what is hidden gets back the style it had }
    var Right := Min(AArea.Right, ASheet.UsedCols - 1);
    var Kept: TArray<TCellState> := nil;
    for var I := 0 to High(ASheet.Layout.Rows) do
      if ASheet.IsHiddenRow(I) then
        for var J := AArea.Left to Right do
        begin
          var State := CellState(ASheet, I, J);
          State.IsThere := True;
          State.Style := ASheet.StyleIndexAt(I, J);
          Kept := Kept + [State];
        end;
    ChangeStyle(ASheet, AArea, AChange);
    var At := 0;
    for var I := 0 to High(ASheet.Layout.Rows) do
      if ASheet.IsHiddenRow(I) then
        for var J := AArea.Left to Right do
        begin
          if ASheet.StyleIndexAt(I, J) <> Kept[At].Style then
          begin
            var Cell := ASheet.CellAt(I, J);
            { a part of an array formula: only its look changes }
            if (Cell <> nil) and (Cell.Formula <> nil) and not Kept[At].HasFormula then
              Cell.Style := Kept[At].Style
            else
              Write(ASheet, I, J, Kept[At]);
          end;
          Inc(At);
        end;
  finally
    EndChange;
  end;
end;

{ lines around whole columns end with what is used }
function UsedPart(ASheet: TSheet; const AArea: TSheetArea): TSheetArea;
begin
  Result := AArea;
  if Result.RowCount = SheetRowLimit then
    Result.Bottom := Max(0, ASheet.UsedRows - 1);
  if Result.ColCount = SheetColLimit then
    Result.Right := Max(0, ASheet.UsedCols - 1);
end;

procedure TSheetBook.SetEdge(ASheet: TSheet; const AArea: TSheetArea; AEdge: TSheetEdge; const ABorder: TSheetBorder);

  procedure Side(ATop, ALeft, ABottom, ARight: Integer; ASide: TSheetSide; const ALine: TSheetBorder);
  begin
    if (ATop < 0) or (ALeft < 0) or (ABottom >= SheetRowLimit) or (ARight >= SheetColLimit) or (ABottom < ATop) or
      (ARight < ALeft) then
      Exit;
    ChangeStyle(ASheet, TSheetArea.Make(ATop, ALeft, ABottom, ARight),
      procedure(var AChanged: TSheetStyle)
      begin
        AChanged.Borders[ASide] := ALine;
      end);
  end;

begin
  var Area := UsedPart(ASheet, AArea);
  var Line := ABorder;
  if Line.Style = slNone then
    Line.Color := NoColor;
  var Nothing: TSheetBorder;
  Nothing.Style := slNone;
  Nothing.Color := NoColor;
  BeginChange;
  try
    { a line between two cells belongs to both: around AArea the neighbour's goes, or it would still be seen }
    case AEdge of
      seTop:
        begin
          Side(Area.Top, Area.Left, Area.Top, Area.Right, sdTop, Line);
          Side(Area.Top - 1, Area.Left, Area.Top - 1, Area.Right, sdBottom, Nothing);
        end;
      seBottom:
        begin
          Side(Area.Bottom, Area.Left, Area.Bottom, Area.Right, sdBottom, Line);
          Side(Area.Bottom + 1, Area.Left, Area.Bottom + 1, Area.Right, sdTop, Nothing);
        end;
      seLeft:
        begin
          Side(Area.Top, Area.Left, Area.Bottom, Area.Left, sdLeft, Line);
          Side(Area.Top, Area.Left - 1, Area.Bottom, Area.Left - 1, sdRight, Nothing);
        end;
      seRight:
        begin
          Side(Area.Top, Area.Right, Area.Bottom, Area.Right, sdRight, Line);
          Side(Area.Top, Area.Right + 1, Area.Bottom, Area.Right + 1, sdLeft, Nothing);
        end;
      seInnerRows:
        begin
          Side(Area.Top + 1, Area.Left, Area.Bottom, Area.Right, sdTop, Line);
          Side(Area.Top, Area.Left, Area.Bottom - 1, Area.Right, sdBottom, Line);
        end;
      seInnerCols:
        begin
          Side(Area.Top, Area.Left + 1, Area.Bottom, Area.Right, sdLeft, Line);
          Side(Area.Top, Area.Left, Area.Bottom, Area.Right - 1, sdRight, Line);
        end;
    end;
  finally
    EndChange;
  end;
end;

procedure TSheetBook.SetBorders(ASheet: TSheet; const AArea: TSheetArea; APlace: TBorderPlace; ABorder: TSheetBorderStyle;
  AColor: Integer);
begin
  var Line: TSheetBorder;
  Line.Style := if APlace = bpNone then slNone else ABorder;
  Line.Color := AColor;
  BeginChange;
  try
    if APlace in [bpAll, bpInside, bpNone] then
    begin
      SetEdge(ASheet, AArea, seInnerRows, Line);
      SetEdge(ASheet, AArea, seInnerCols, Line);
    end;
    if APlace in [bpAll, bpOutline, bpTop, bpNone] then
      SetEdge(ASheet, AArea, seTop, Line);
    if APlace in [bpAll, bpOutline, bpBottom, bpNone] then
      SetEdge(ASheet, AArea, seBottom, Line);
    if APlace in [bpAll, bpOutline, bpLeft, bpNone] then
      SetEdge(ASheet, AArea, seLeft, Line);
    if APlace in [bpAll, bpOutline, bpRight, bpNone] then
      SetEdge(ASheet, AArea, seRight, Line);
  finally
    EndChange;
  end;
end;

function TSheetBook.EdgeOf(ASheet: TSheet; const AArea: TSheetArea; AEdge: TSheetEdge; out ABorder: TSheetBorder): Boolean;
var
  Seen: TSheetBorder;
  IsFirst, IsSame: Boolean;

  { between two cells: the line of the one, or of the other }
  procedure Look(ARow, ACol: Integer; ASide: TSheetSide; AOtherRow, AOtherCol: Integer; AOtherSide: TSheetSide);
  begin
    var Line := StyleAt(ASheet.StyleIndexAt(ARow, ACol)).Borders[ASide];
    if (Line.Style = slNone) and (AOtherRow >= 0) and (AOtherCol >= 0) and (AOtherRow < SheetRowLimit) and
      (AOtherCol < SheetColLimit) then
      Line := StyleAt(ASheet.StyleIndexAt(AOtherRow, AOtherCol)).Borders[AOtherSide];
    if IsFirst then
      Seen := Line
    else
      IsSame := IsSame and (Line.Style = Seen.Style) and ((Line.Style = slNone) or (Line.Color = Seen.Color));
    IsFirst := False;
  end;

begin
  Seen.Style := slNone;
  Seen.Color := NoColor;
  IsFirst := True;
  IsSame := True;
  var Area := UsedPart(ASheet, AArea);
  case AEdge of
    seTop, seBottom:
      for var J := Area.Left to Area.Right do
        if AEdge = seTop then
          Look(Area.Top, J, sdTop, Area.Top - 1, J, sdBottom)
        else
          Look(Area.Bottom, J, sdBottom, Area.Bottom + 1, J, sdTop);
    seLeft, seRight:
      for var I := Area.Top to Area.Bottom do
        if AEdge = seLeft then
          Look(I, Area.Left, sdLeft, I, Area.Left - 1, sdRight)
        else
          Look(I, Area.Right, sdRight, I, Area.Right + 1, sdLeft);
  else
    for var I := Area.Top to Area.Bottom do
    begin
      for var J := Area.Left to Area.Right do
      begin
        if (AEdge = seInnerRows) and (I < Area.Bottom) then
          Look(I, J, sdBottom, I + 1, J, sdTop);
        if (AEdge = seInnerCols) and (J < Area.Right) then
          Look(I, J, sdRight, I, J + 1, sdLeft);
      end;
      if not IsSame then
        Break;
    end;
  end;
  ABorder := Seen;
  Result := IsSame;
end;

function TSheetBook.StylesIn(ASheet: TSheet; const AArea: TSheetArea): TArray<Integer>;
begin
  var Known := autofree TDictionary<Integer, Boolean>.Create;
  { behind what is used the cells of a line are all alike }
  for var I := AArea.Top to Min(AArea.Bottom, Max(AArea.Top, Max(ASheet.UsedRows, Length(ASheet.FLayout.Rows)))) do
    for var J := AArea.Left to Min(AArea.Right, Max(AArea.Left, Max(ASheet.UsedCols, Length(ASheet.FLayout.Columns)))) do
      Known.AddOrSetValue(ASheet.StyleIndexAt(I, J), True);
  Result := Known.Keys.ToArray;
end;

procedure TSheetBook.SetRowHeight(ASheet: TSheet; AFirst, ALast, AHeight: Integer);
begin
  ChangeLines(ASheet, True, AFirst, ALast,
    procedure(var ALine: TSheetLine)
    begin
      ALine.Size := EnsureRange(AHeight, 0, 545);
      ALine.IsHidden := False;
    end);
end;

procedure TSheetBook.SetColWidth(ASheet: TSheet; AFirst, ALast, AWidth: Integer);
begin
  ChangeLines(ASheet, False, AFirst, ALast,
    procedure(var ALine: TSheetLine)
    begin
      ALine.Size := EnsureRange(AWidth, 0, 2045);
      ALine.IsHidden := False;
    end);
end;

procedure TSheetBook.HideRows(ASheet: TSheet; AFirst, ALast: Integer; AIsHidden: Boolean);
begin
  ChangeLines(ASheet, True, AFirst, ALast,
    procedure(var ALine: TSheetLine)
    begin
      ALine.IsHidden := AIsHidden;
    end);
end;

procedure TSheetBook.HideCols(ASheet: TSheet; AFirst, ALast: Integer; AIsHidden: Boolean);
begin
  ChangeLines(ASheet, False, AFirst, ALast,
    procedure(var ALine: TSheetLine)
    begin
      ALine.IsHidden := AIsHidden;
    end);
end;

procedure TSheetBook.Freeze(ASheet: TSheet; ARows, ACols: Integer);
begin
  BeginChange;
  try
    var Layout := ASheet.FLayout.Copied;
    Layout.FrozenRows := Max(0, ARows);
    Layout.FrozenCols := Max(0, ACols);
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.ShowGrid(ASheet: TSheet; AIsShown: Boolean);
begin
  BeginChange;
  try
    var Layout := ASheet.FLayout.Copied;
    Layout.HidesGrid := not AIsShown;
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.Merge(ASheet: TSheet; const AArea: TSheetArea);
begin
  var Area := ASheet.WidenedArea(AArea);
  if Area.IsCell then
    Exit;
  for var Table in ASheet.FLayout.Tables do
    if Table.Area.Meets(Area) then
      raise ESpreadsheet.Create(SRes(@SSheetTableMeets));
  BeginChange;
  try
    Unmerge(ASheet, Area);
    { the first that has something stays }
    var Kept := Default(TCellState);
    for var I := Area.Top to Min(Area.Bottom, ASheet.UsedRows - 1) do
      for var J := Area.Left to Min(Area.Right, ASheet.UsedCols - 1) do
        if not Kept.IsThere and not ASheet.ValueAt(I, J)^.IsEmpty then
        begin
          Kept := CellState(ASheet, I, J);
          if Kept.HasFormula then
            Kept.Formula := CopiedFormula(Kept.Formula, 0, 0);
        end;
    if Kept.IsThere and (Area.RowCount * Area.ColCount > 1) then
    begin
      ClearContents(ASheet, Area);
      Write(ASheet, Area.Top, Area.Left, Kept);
    end;
    var Layout := ASheet.FLayout.Copied;
    Layout.Merges := Layout.Merges + [Area];
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

procedure TSheetBook.Unmerge(ASheet: TSheet; const AArea: TSheetArea);
begin
  var Layout := ASheet.FLayout.Copied;
  Layout.Merges := nil;
  for var Area in ASheet.FLayout.Merges do
    if not Area.Meets(AArea) then
      Layout.Merges := Layout.Merges + [Area];
  if Length(Layout.Merges) = Length(ASheet.FLayout.Merges) then
    Exit;
  BeginChange;
  try
    WriteLayout(ASheet, Layout);
  finally
    EndChange;
  end;
end;

{ ---- rows and columns that come and go ---- }

{ the places of the formulas of a sheet after its cells have moved }
procedure TSheetBook.ShiftLines(ASheet: TSheet; AIsRows: Boolean; AAt, ACount: Integer);
begin
  for var Formula in FFormulas do
    if Formula.Sheet = ASheet then
      if AIsRows then
        AdjustSpan(Formula.Area.Top, Formula.Area.Bottom, AAt, ACount, SheetRowLimit)
      else
        AdjustSpan(Formula.Area.Left, Formula.Area.Right, AAt, ACount, SheetColLimit);
end;

procedure TSheetBook.MapFormulas(const AMap: TFunc<TSheetFormula, string>);
begin
  for var Formula in FFormulas do
  begin
    var Text := AMap(Formula);
    if Text <> Formula.Text then
      SetFormulaText(Formula.Sheet, Formula.Area.Top, Formula.Area.Left, Text);
  end;
  FNeedsRelink := True;
end;

procedure TSheetBook.InsertRows(ASheet: TSheet; AAt, ACount: Integer);
begin
  ShiftCells(ASheet, True, AAt, ACount);
end;

procedure TSheetBook.DeleteRows(ASheet: TSheet; AAt, ACount: Integer);
begin
  ShiftCells(ASheet, True, AAt, -ACount);
end;

procedure TSheetBook.InsertCols(ASheet: TSheet; AAt, ACount: Integer);
begin
  ShiftCells(ASheet, False, AAt, ACount);
end;

procedure TSheetBook.DeleteCols(ASheet: TSheet; AAt, ACount: Integer);
begin
  ShiftCells(ASheet, False, AAt, -ACount);
end;

procedure TSheetBook.ShiftCells(ASheet: TSheet; AIsRows: Boolean; AAt, ACount: Integer);
begin
  if ACount = 0 then
    Exit;
  var Last := AAt + Abs(ACount) - 1;
  if (ACount > 0) and ((if AIsRows then ASheet.UsedRows else ASheet.UsedCols) + ACount >
    (if AIsRows then SheetRowLimit else SheetColLimit)) then
    raise ESpreadsheet.Create(SRes(@SSheetFull));
  { an array formula goes whole or stays whole }
  for var Formula in FFormulas do
    if Formula.IsArray and (Formula.Sheet = ASheet) then
    begin
      var First := if AIsRows then Formula.Area.Top else Formula.Area.Left;
      var Final := if AIsRows then Formula.Area.Bottom else Formula.Area.Right;
      if (ACount > 0) and (First < AAt) and (Final >= AAt) or
        ((ACount < 0) and (First <= Last) and (Final >= AAt) and ((First < AAt) or (Final > Last))) then
        raise ESpreadsheet.Create(SRes(@SSheetPartOfArray));
    end;
  if AIsRows and (ACount < 0) then
    for var Table in ASheet.FLayout.Tables do
    begin
      if (AAt <= Table.Area.Top) and (Last >= Table.Area.Bottom) then
        Continue;
      if Table.HasHeader and (AAt <= Table.Area.Top) and (Last >= Table.Area.Top) then
        raise ESpreadsheet.Create(SRes(@SSheetTableHeader));
      { as Excel does: one row of data stays, the last }
      var Data := Table.DataArea;
      if (AAt > Data.Top) or (Last < Data.Bottom) then
        Continue;
      BeginChange;
      try
        if Last > Data.Bottom then
          ShiftCells(ASheet, True, Data.Bottom + 1, Data.Bottom - Last);
        if AAt < Data.Bottom then
          ShiftCells(ASheet, True, AAt, AAt - Data.Bottom);
        if Table.HasTotals then
          ClearContents(ASheet, TSheetArea.Make(AAt, Data.Left, AAt, Data.Right));
      finally
        EndChange;
      end;
      Exit;
    end;

  BeginChange;
  try
    var Change := TSheetChange.Create;
    Change.Kind := ckShift;
    Change.Sheet := ASheet;
    Change.IsRows := AIsRows;
    Change.At := AAt;
    Change.Count := ACount;
    Change.NamesBefore := Copy(FNames);
    FNeedsRelink := True;
    var Records := autofree TList<TCellRecord>.Create;
    if ACount < 0 then
    begin
      { what goes, the last first: an array formula is put back after its cells }
      for var I := (if AIsRows then Min(Last, ASheet.UsedRows - 1) else ASheet.UsedRows - 1) downto (if AIsRows then AAt else 0) do
        for var J := (if AIsRows then ASheet.UsedCols - 1 else Min(Last, ASheet.UsedCols - 1)) downto (if AIsRows then 0 else AAt) do
          if ASheet.CellAt(I, J) <> nil then
          begin
            var Item := Default(TCellRecord);
            Item.Sheet := ASheet;
            Item.Row := I;
            Item.Col := J;
            Item.Before := CellState(ASheet, I, J);
            Records.Add(Item);
          end;
      Change.Lost := Records.ToArray;
      Records.Clear;
      for var Item in Change.Lost do
        Put(ASheet, Item.Row, Item.Col, Default(TCellState));
    end;
    { what speaks of all the data of a table speaks of its new rows too }
    var Growing: TArray<TSheetArea> := nil;
    if AIsRows and (ACount > 0) then
      for var Table in ASheet.FLayout.Tables do
        if Table.HasHeader and (AAt = Table.DataArea.Top) or (Table.HasTotals and (AAt = Table.Area.Bottom)) then
          Growing := Growing + [Table.DataArea];
    for var Formula in FFormulas do
    begin
      var Text := AdjustedFormula(Formula.Text, Formula.Sheet.Name, ASheet.Name, AIsRows, AAt, ACount, Growing);
      if Text = Formula.Text then
        Continue;
      var Item := Default(TCellRecord);
      Item.Sheet := Formula.Sheet;
      Item.Row := Formula.Area.Top;
      Item.Col := Formula.Area.Left;
      Item.Before.Formula := Formula.Text;
      Item.After.Formula := Text;
      Records.Add(Item);
    end;
    Change.Formulas := Records.ToArray;
    for var Item in Change.Formulas do
      SetFormulaText(Item.Sheet, Item.Row, Item.Col, Item.After.Formula);
    for var I := 0 to High(FNames) do
      FNames[I].Text := AdjustedFormula(FNames[I].Text, '', ASheet.Name, AIsRows, AAt, ACount, Growing);
    Change.NamesAfter := Copy(FNames);
    ASheet.Shift(AIsRows, AAt, ACount);
    ShiftLines(ASheet, AIsRows, AAt, ACount);
    if FStep.Sheet = nil then
    begin
      FStep.Sheet := ASheet;
      FStep.Area := if AIsRows then TSheetArea.Make(AAt, 0, Last, SheetColLimit - 1) else TSheetArea.Make(0, AAt, SheetRowLimit - 1, Last);
    end;
    FStep.Changes.Add(Change);
    NamesChanged;

    var Layout := ASheet.FLayout.Copied;
    var Lines := if AIsRows then Layout.Rows else Layout.Columns;
    if AAt < Length(Lines) then
      if ACount > 0 then
      begin
        { new ones look like the one before }
        var Added: TArray<TSheetLine>;
        SetLength(Added, ACount);
        if AAt > 0 then
          for var I := 0 to ACount - 1 do
          begin
            Added[I] := Lines[AAt - 1];
            Added[I].IsHidden := False;
          end;
        Lines := Copy(Lines, 0, AAt) + Added + Copy(Lines, AAt, MaxInt);
      end
      else
        Lines := Copy(Lines, 0, AAt) + Copy(Lines, AAt - ACount, MaxInt);
    if AIsRows then
      Layout.Rows := Lines
    else
      Layout.Columns := Lines;
    var Merges: TArray<TSheetArea> := nil;
    for var Area in Layout.Merges do
    begin
      var Moved := Area;
      var IsThere := if AIsRows then AdjustSpan(Moved.Top, Moved.Bottom, AAt, ACount, SheetRowLimit)
        else AdjustSpan(Moved.Left, Moved.Right, AAt, ACount, SheetColLimit);
      if IsThere and not Moved.IsCell then
        Merges := Merges + [Moved];
    end;
    Layout.Merges := Merges;
    if Layout.HasFilter then
    begin
      var Old := Layout.FilterArea;
      var HasLost := False;
      var IsThere := if AIsRows then AdjustSpan(Layout.FilterArea.Top, Layout.FilterArea.Bottom, AAt, ACount, SheetRowLimit)
        else AdjustSpan(Layout.FilterArea.Left, Layout.FilterArea.Right, AAt, ACount, SheetColLimit);
      if AIsRows and (ACount < 0) and (AAt <= Old.Top) and (Last >= Old.Top) or not IsThere then
      begin
        if AIsRows then
          Old := Layout.FilterArea;
        Layout.FilterArea := Old;
        DropFilter(Layout);
      end
      else if not AIsRows then
        Layout.FilterXml := ShiftFilter(Layout.FilterXml, Old, AAt, ACount, HasLost);
      if Old.Address <> Layout.FilterArea.Address then
        Layout.SortXml := '';
      if HasLost then
        Sift(ASheet, Layout, -1);
    end;
    var Tables := Layout.Tables;
    Layout.Tables := nil;
    var LostTables: TArray<string> := nil;
    var LostColumns: TArray<TArray<string>> := nil;
    for var I := 0 to High(Tables) do
    begin
      var Lost: TArray<string>;
      var HasLostFilter: Boolean;
      var OldArea := Tables[I].Area;
      var OldTop := Tables[I].DataArea.Top;
      var IsThere := Tables[I].Shift(AIsRows, AAt, ACount, Lost, HasLostFilter);
      { the formula of a column is that of its first row: of the first that stays, and where that one is now }
      if IsThere and AIsRows then
      begin
        var Kept := if (ACount < 0) and (AAt <= OldTop) and (OldTop < AAt - ACount) then AAt - ACount else OldTop;
        var Now := Kept;
        var Same := Kept;
        AdjustSpan(Now, Same, AAt, ACount, SheetRowLimit);
        for var J := 0 to High(Tables[I].Columns) do
          if Tables[I].Columns[J].Formula <> '' then
            Tables[I].Columns[J].Formula := CopiedFormula(AdjustedFormula(CopiedFormula(Tables[I].Columns[J].Formula, Kept - OldTop, 0),
              ASheet.Name, ASheet.Name, True, AAt, ACount, Growing), Tables[I].DataArea.Top - Now, 0);
      end;
      if IsThere then
        Layout.Tables := Layout.Tables + [Tables[I]];
      if IsThere and HasLostFilter then
        Sift(ASheet, Layout, High(Layout.Tables))
      else if not IsThere and not AIsRows and (Tables[I].FilterXml <> '') then
        ShowFiltered(Layout, OldArea);
      if IsThere and (Lost = nil) then
        Continue;
      LostTables := LostTables + [Tables[I].Name];
      LostColumns := LostColumns + [if IsThere then Lost else nil];
    end;
    WriteLayout(ASheet, Layout);
    ChangeColumnFormulas(
      function(AText, AOwn: string; ARow: Integer): string
      begin
        Result := if AIsRows and SameSheet(AOwn, ASheet.Name) then AText
          else AdjustedFormula(AText, AOwn, ASheet.Name, AIsRows, AAt, ACount, Growing);
      end, True);
    for var I := 0 to High(LostTables) do
      LoseColumns(LostTables[I], LostColumns[I]);

    { and their cells like the cells before them }
    if (ACount > 0) and (AAt > 0) then
      for var I := 0 to (if AIsRows then ASheet.UsedCols else ASheet.UsedRows) - 1 do
      begin
        var Before := if AIsRows then ASheet.CellAt(AAt - 1, I) else ASheet.CellAt(I, AAt - 1);
        if (Before = nil) or (Before.Style = 0) then
          Continue;
        var State := Default(TCellState);
        State.IsThere := True;
        State.Style := Before.Style;
        for var J := AAt to Last do
          if AIsRows then
            Write(ASheet, J, I, State)
          else
            Write(ASheet, I, J, State);
      end;
    { new rows of a table have the formulas of its columns }
    if AIsRows and (ACount > 0) then
      for var Table in ASheet.FLayout.Tables do
      begin
        var Data := Table.DataArea;
        if (AAt < Data.Top) or (Last > Data.Bottom) then
          Continue;
        for var I := 0 to High(Table.Columns) do
          if Table.Columns[I].Formula <> '' then
            for var J := AAt to Last do
            begin
              var State := CellState(ASheet, J, Data.Left + I);
              State.IsThere := True;
              State.HasFormula := True;
              State.Formula := CopiedFormula(Table.Columns[I].Formula, J - Data.Top, 0);
              Write(ASheet, J, Data.Left + I, State);
            end;
      end;
  finally
    EndChange;
  end;
end;

{ ---- copying and moving ---- }

procedure TSheetBook.MoveCells(ASheet: TSheet; const AArea: TSheetArea; ATarget: TSheet; ARow, ACol: Integer);
begin
  var Rows := ARow - AArea.Top;
  var Cols := ACol - AArea.Left;
  if (Rows = 0) and (Cols = 0) and (ASheet = ATarget) then
    Exit;
  var Target := TSheetArea.Make(ARow, ACol, Min(SheetRowLimit, ARow + AArea.RowCount) - 1, Min(SheetColLimit, ACol + AArea.ColCount) - 1);
  CheckArrays(ASheet, AArea);
  if ASheet.WidenedArea(AArea).Address <> AArea.Address then
    raise ESpreadsheet.Create(SRes(@SSheetMergeCut));
  for var Table in ATarget.FLayout.Tables do
    if Table.Area.Meets(Target) and not (Target.Contains(Table.Area.Top, Table.Area.Left) and
      Target.Contains(Table.Area.Bottom, Table.Area.Right)) then
      for var Moving in ASheet.FLayout.Tables do
        if AArea.Contains(Moving.Area.Top, Moving.Area.Left) and AArea.Contains(Moving.Area.Bottom, Moving.Area.Right) and
          (Moving.Name <> Table.Name) then
          raise ESpreadsheet.Create(SRes(@SSheetTableMeets));
  BeginChange;
  try
    var Clip := autofree CopyCells(ASheet, AArea);
    var Tables := TakeTables(ASheet, AArea, False);
    ClearAll(ASheet, AArea);
    CheckArrays(ATarget, Target);
    ClearAll(ATarget, Target);
    { those that stay speak of the new places }
    var Changed: TArray<TCellRecord> := nil;
    for var Formula in FFormulas do
    begin
      var Text := MovedFormula(Formula.Text, Formula.Sheet.Name, ASheet.Name, AArea, ATarget.Name, Rows, Cols);
      if Text = Formula.Text then
        Continue;
      var Item := Default(TCellRecord);
      Item.Sheet := Formula.Sheet;
      Item.Row := Formula.Area.Top;
      Item.Col := Formula.Area.Left;
      Item.After := CellState(Formula.Sheet, Item.Row, Item.Col);
      Item.After.Formula := Text;
      Changed := Changed + [Item];
    end;
    for var Item in Changed do
      Write(Item.Sheet, Item.Row, Item.Col, Item.After);
    var Width := AArea.ColCount;
    for var I := High(Clip.Cells) downto 0 do
    begin
      var State := Clip.Cells[I];
      var Row := ARow + I div Width;
      var Col := ACol + I mod Width;
      if not State.IsThere or (Row >= SheetRowLimit) or (Col >= SheetColLimit) then
        Continue;
      if State.HasFormula then
      begin
        State.Formula := MovedFormula(State.Formula, ASheet.Name, ASheet.Name, AArea, ATarget.Name, Rows, Cols);
        if ASheet <> ATarget then
        begin
          var Source := ASheet.Name;
          var Own := ATarget.Name;
          State.Formula := MapReferences(State.Formula,
            procedure(var AReference: TSheetReference)
            begin
              if AReference.SheetName = '' then
                AReference.SheetName := Source
              else if SameSheet(AReference.SheetName, Own) then
                AReference.SheetName := '';
            end);
        end;
      end;
      Write(ATarget, Row, Col, State);
    end;
    if Length(Clip.Merges) > 0 then
    begin
      var Layout := ATarget.FLayout.Copied;
      for var Area in Clip.Merges do
        Layout.Merges := Layout.Merges + [TSheetArea.Make(Area.Top + Rows, Area.Left + Cols, Area.Bottom + Rows, Area.Right + Cols)];
      WriteLayout(ATarget, Layout);
    end;
    if Tables <> nil then
    begin
      var Layout := ATarget.FLayout.Copied;
      for var Table in Tables do
      begin
        var Moved := Table;
        Moved.Area := TSheetArea.Make(Table.Area.Top + Rows, Table.Area.Left + Cols, Table.Area.Bottom + Rows, Table.Area.Right + Cols);
        Moved.SortXml := '';
        { all its rows are to be seen where it goes }
        Moved.FilterXml := '';
        Layout.Tables := Layout.Tables + [Moved];
      end;
      WriteLayout(ATarget, Layout);
    end;
    ChangeColumnFormulas(
      function(AText, AOwn: string; ARow: Integer): string
      begin
        Result := MovedFormula(AText, AOwn, ASheet.Name, AArea, ATarget.Name, Rows, Cols);
      end, True);
  finally
    EndChange;
  end;
end;

function QuotedField(const AText: string): string;
begin
  Result := AText;
  if AText.IndexOfAny([#9, #10, #13, '"']) >= 0 then
    Result := '"' + StringReplace(AText, '"', '""', [rfReplaceAll]) + '"';
end;

function TSheetBook.CopyCells(ASheet: TSheet; const AArea: TSheetArea; AIsCut, AIsSeenOnly: Boolean): TSheetClip;
begin
  Result := TSheetClip.Create;
  Result.Sheet := ASheet;
  { whole columns as far as they are used }
  Result.Area := AArea;
  if AArea.RowCount = SheetRowLimit then
    Result.Area.Bottom := Max(AArea.Top, ASheet.UsedRows - 1);
  if AArea.ColCount = SheetColLimit then
    Result.Area.Right := Max(AArea.Left, ASheet.UsedCols - 1);
  Result.IsCut := AIsCut;
  var Area := Result.Area;
  for var Part in (if AIsSeenOnly then ASheet.SeenParts(Area) else [Area]) do
    for var I := Part.Top to Part.Bottom do
      Result.Rows := Result.Rows + [I];
  var IsWhole := Length(Result.Rows) = Area.RowCount;
  SetLength(Result.Cells, Length(Result.Rows) * Area.ColCount);
  var Lines := autofree TStringBuilder.Create;
  for var At := 0 to High(Result.Rows) do
  begin
    var I := Result.Rows[At];
    for var J := Area.Left to Area.Right do
    begin
      var State := CellState(ASheet, I, J);
      State.Style := ASheet.StyleIndexAt(I, J);
      State.IsThere := State.IsThere or (State.Style <> 0);
      { a part of an array formula is its value }
      if State.HasFormula and (not IsWhole and (State.ArrayRows > 1) or (I + State.ArrayRows - 1 > Area.Bottom) or (J + State.ArrayCols - 1 > Area.Right)) then
        State.HasFormula := False;
      Result.Cells[At * Area.ColCount + J - Area.Left] := State;
      if J > Area.Left then
        Lines.Append(#9);
      Lines.Append(QuotedField(ASheet.ShownText(I, J)));
    end;
    if At < High(Result.Rows) then
      Lines.Append(#13#10);
  end;
  Result.Text := Lines.ToString;
  for var Merged in ASheet.FLayout.Merges do
    if IsWhole and Area.Contains(Merged.Top, Merged.Left) and Area.Contains(Merged.Bottom, Merged.Right) then
      Result.Merges := Result.Merges + [Merged];
end;

function TSheetBook.Paste(AClip: TSheetClip; ATarget: TSheet; const AArea: TSheetArea; AKind: TPasteKind): TSheetArea;
begin
  var Rows := Length(AClip.Rows);
  var Cols := AClip.Area.ColCount;
  if AClip.IsCut then
  begin
    Result := TSheetArea.Make(AArea.Top, AArea.Left, AArea.Top + Rows - 1, AArea.Left + Cols - 1);
    MoveCells(AClip.Sheet, AClip.Area, ATarget, AArea.Top, AArea.Left);
    Exit;
  end;
  { more than once when the target is so many times as large }
  var Down := if AArea.RowCount mod Rows = 0 then AArea.RowCount div Rows else 1;
  var Across := if AArea.ColCount mod Cols = 0 then AArea.ColCount div Cols else 1;
  if Int64(Down) * Rows * Across * Cols > 5000000 then
  begin
    Down := 1;
    Across := 1;
  end;
  Result := TSheetArea.Make(AArea.Top, AArea.Left, Min(SheetRowLimit, AArea.Top + Down * Rows) - 1,
    Min(SheetColLimit, AArea.Left + Across * Cols) - 1);
  CheckArrays(ATarget, Result);
  BeginChange;
  try
    if AKind = pkAll then
      Unmerge(ATarget, Result);
    { from the end, so that the first cell of an array formula comes last }
    for var I := Result.Bottom downto Result.Top do
      for var J := Result.Right downto Result.Left do
      begin
        var Source := AClip.Cells[(I - Result.Top) mod Rows * Cols + (J - Result.Left) mod Cols];
        var FromRow := AClip.Rows[(I - Result.Top) mod Rows];
        var FromCol := AClip.Area.Left + (J - Result.Left) mod Cols;
        if Source.HasFormula then
          Source.Formula := CopiedFormula(Source.Formula, I - FromRow, J - FromCol);
        var Own := ATarget.StyleIndexAt(I, J);
        case AKind of
          pkValues:
            begin
              Source.HasFormula := False;
              Source.Style := Own;
            end;
          pkFormulas:
            Source.Style := Own;
          pkStyles:
            begin
              var Style := Source.Style;
              Source := CellState(ATarget, I, J);
              Source.Style := Style;
            end;
        end;
        Source.IsThere := Source.HasFormula or not Source.Value.IsEmpty or (Source.Style <> 0);
        Write(ATarget, I, J, Source);
      end;
    if (AKind = pkAll) and (Length(AClip.Merges) > 0) then
    begin
      var Layout := ATarget.FLayout.Copied;
      for var I := 0 to Down - 1 do
        for var J := 0 to Across - 1 do
          for var Merged in AClip.Merges do
          begin
            var Row := Result.Top + I * Rows - AClip.Area.Top;
            var Col := Result.Left + J * Cols - AClip.Area.Left;
            Layout.Merges := Layout.Merges + [TSheetArea.Make(Merged.Top + Row, Merged.Left + Col, Merged.Bottom + Row, Merged.Right + Col)];
          end;
      WriteLayout(ATarget, Layout);
    end;
  finally
    EndChange;
  end;
end;

function SplitFields(const AText: string): TArray<TArray<string>>;
begin
  Result := nil;
  var Row: TArray<string> := nil;
  var Field := '';
  var IsQuoted := False;
  var I := 1;
  while I <= Length(AText) do
  begin
    var Letter := AText[I];
    if IsQuoted then
    begin
      if Letter <> '"' then
        Field := Field + Letter
      else if (I < Length(AText)) and (AText[I + 1] = '"') then
      begin
        Field := Field + '"';
        Inc(I);
      end
      else
        IsQuoted := False;
    end
    else
      case Letter of
        '"':
          if Field = '' then
            IsQuoted := True
          else
            Field := Field + Letter;
        #9:
          begin
            Row := Row + [Field];
            Field := '';
          end;
        #13, #10:
          begin
            if (Letter = #13) and (I < Length(AText)) and (AText[I + 1] = #10) then
              Inc(I);
            Result := Result + [Row + [Field]];
            Row := nil;
            Field := '';
          end;
      else
        Field := Field + Letter;
      end;
    Inc(I);
  end;
  if (Field <> '') or (Row <> nil) then
    Result := Result + [Row + [Field]];
end;

function TSheetBook.PasteText(ASheet: TSheet; ARow, ACol: Integer; const AText: string): TSheetArea;
begin
  Result := TSheetArea.Cell(ARow, ACol);
  var Fields := SplitFields(AText);
  BeginChange;
  try
    for var I := 0 to High(Fields) do
      for var J := 0 to High(Fields[I]) do
      begin
        if (ARow + I >= SheetRowLimit) or (ACol + J >= SheetColLimit) then
          Continue;
        if not TypeIn(ASheet, ARow + I, ACol + J, Fields[I][J]) then
          SetCellValue(ASheet, ARow + I, ACol + J, TSheetValue.OfText(Fields[I][J]));
        Result.Bottom := Max(Result.Bottom, ARow + I);
        Result.Right := Max(Result.Right, ACol + J);
      end;
  finally
    EndChange;
  end;
end;

{ ---- filling ---- }

const
  Series: array[0..14] of string = ('Sun,Mon,Tue,Wed,Thu,Fri,Sat', 'Sunday,Monday,Tuesday,Wednesday,Thursday,Friday,Saturday',
    'Jan,Feb,Mar,Apr,May,Jun,Jul,Aug,Sep,Oct,Nov,Dec',
    'January,February,March,April,May,June,July,August,September,October,November,December', '일,월,화,수,목,금,토',
    '일요일,월요일,화요일,수요일,목요일,금요일,토요일', '1월,2월,3월,4월,5월,6월,7월,8월,9월,10월,11월,12월',
    '1사분기,2사분기,3사분기,4사분기', '일월,이월,삼월,사월,오월,유월,칠월,팔월,구월,시월,십일월,십이월',
    '자,축,인,묘,진,사,오,미,신,유,술,해', '갑,을,병,정,무,기,경,신,임,계', 'Q1,Q2,Q3,Q4',
    '1月,2月,3月,4月,5月,6月,7月,8月,9月,10月,11月,12月', '1四分期,2四分期,3四分期,4四分期',
    '갑자,을축,병인,정묘,무진,기사,경오,신미,임신,계유,갑술,을해,병자,정축,무인,기묘,경진,신사,임오,계미,' +
    '갑신,을유,병술,정해,무자,기축,경인,신묘,임진,계사,갑오,을미,병신,정유,무술,기해,경자,신축,임인,계묘,' +
    '갑진,을사,병오,정미,무신,기유,경술,신해,임자,계축,갑인,을묘,병진,정사,무오,기미,경신,신유,임술,계해');

type
  TFillKind = (fkCopy, fkNumber, fkDay, fkTime, fkList, fkNumbered);

  { neighbours along the way that go on together: 1 2, 월 화, 품목 1 품목 2 }
  TFillRun = record
    Kind: TFillKind;
    { where they are in the source }
    Places: TArray<Integer>;
    Values: TArray<Double>;
    Words: TArray<string>;
    Before: string;
    After: string;
    Width: Integer;
  end;

{ '품목 09' is '품목 ', 9 and '' }
function SplitNumbered(const AText: string; out ABefore, AAfter: string; out ANumber: Double; out AWidth: Integer): Boolean;
begin
  var Last := Length(AText);
  while (Last > 0) and not CharInSet(AText[Last], ['0'..'9']) do
    Dec(Last);
  var First := Last;
  while (First > 1) and CharInSet(AText[First - 1], ['0'..'9']) and (Last - First < 14) do
    Dec(First);
  Result := Last > 0;
  if not Result then
    Exit;
  var Digits := Copy(AText, First, Last - First + 1);
  ABefore := Copy(AText, 1, First - 1);
  AAfter := Copy(AText, Last + 1, MaxInt);
  ANumber := StrToInt64(Digits);
  AWidth := if Digits.StartsWith('0') then Length(Digits) else 0;
end;

function ListPlace(const AWords: TArray<string>; const AText: string): Integer;
begin
  for var I := 0 to High(AWords) do
    if SameText(AWords[I], AText) then
      Exit(I);
  Result := -1;
end;

function MonthsOf(AValue: Double): Integer;
begin
  Result := YearOf(AValue) * 12 + MonthOf(AValue) - 1;
end;

function DayInMonth(AMonths, ADay: Integer): Double;
begin
  Result := EncodeDate(AMonths div 12, AMonths mod 12 + 1, Min(ADay, DaysInAMonth(AMonths div 12, AMonths mod 12 + 1)));
end;

{ the AAt-th of a run; below 0 before its first. False: it repeats }
function NextOfRun(const ARun: TFillRun; AAt: Integer; AIsStepped: Boolean; out ANumber: Double; out AText: string): Boolean;
begin
  Result := False;
  ANumber := 0;
  AText := '';
  var Count := Length(ARun.Values);
  if ARun.Kind = fkCopy then
    Exit;
  var Step := 1.0;
  var Start := ARun.Values[0];
  if Count = 1 then
  begin
    if ARun.Kind = fkTime then
      Step := 1 / 24
    else if (ARun.Kind = fkNumber) and not AIsStepped then
      Exit;
  end
  else if ARun.Kind = fkNumber then
  begin
    { the line that fits best }
    var MeanX := (Count - 1) / 2;
    var MeanY := 0.0;
    for var Value in ARun.Values do
      MeanY := MeanY + Value / Count;
    var Above := 0.0;
    var Below := 0.0;
    for var I := 0 to Count - 1 do
    begin
      Above := Above + (I - MeanX) * (ARun.Values[I] - MeanY);
      Below := Below + Sqr(I - MeanX);
    end;
    Step := Above / Below;
    Start := MeanY - Step * MeanX;
  end
  else
  begin
    Step := ARun.Values[1] - ARun.Values[0];
    if (ARun.Kind = fkDay) and (ARun.Values[0] >= 1) then
    begin
      { the same day of each month, or the last }
      var Months := MonthsOf(ARun.Values[1]) - MonthsOf(ARun.Values[0]);
      var IsLast := True;
      var IsSame := Months <> 0;
      for var I := 0 to Count - 1 do
      begin
        IsLast := IsLast and (DayOf(ARun.Values[I]) = DaysInMonth(ARun.Values[I]));
        IsSame := IsSame and (Frac(ARun.Values[I]) = Frac(ARun.Values[0])) and
          (MonthsOf(ARun.Values[I]) = MonthsOf(ARun.Values[0]) + Months * I);
      end;
      if IsSame then
      begin
        for var Value in ARun.Values do
          IsSame := IsSame and (IsLast or (DayOf(Value) = DayOf(ARun.Values[0])));
        if IsSame then
        begin
          var Target := MonthsOf(ARun.Values[0]) + Months * AAt;
          if Target < 1900 * 12 then
            Exit;
          ANumber := DayInMonth(Target, if IsLast then 31 else DayOf(ARun.Values[0])) + Frac(ARun.Values[0]);
          Exit(True);
        end;
      end;
    end;
    var Circle := Length(ARun.Words);
    for var I := 1 to Count - 1 do
    begin
      var Here := ARun.Values[I] - ARun.Values[I - 1];
      if Circle > 0 then
      begin
        if Frac((Here - Step) / Circle) <> 0 then
          Exit;
      end
      else if Abs(Here - Step) > 1E-9 then
        Exit;
    end;
  end;
  ANumber := StrToFloat(PlainNumber(Start + Step * AAt), TFormatSettings.Invariant);
  case ARun.Kind of
    fkTime:
      { before midnight comes the evening }
      if ANumber < 0 then
        ANumber := ANumber - Floor(ANumber);
    fkDay:
      if ANumber < 0 then
        Exit;
    fkList:
      begin
        var Circle := Length(ARun.Words);
        AText := ARun.Words[(Round(ANumber) mod Circle + Circle) mod Circle];
      end;
    fkNumbered:
      begin
        AText := IntToStr(Abs(Round(ANumber)));
        AText := ARun.Before + AText.PadLeft(ARun.Width, '0') + ARun.After;
      end;
  end;
  Result := True;
end;

procedure TSheetBook.Fill(ASheet: TSheet; const ASource, ATarget: TSheetArea; AIsOther: Boolean);
begin
  CheckArrays(ASheet, ATarget);
  var IsDown := (ATarget.Top < ASource.Top) or (ATarget.Bottom > ASource.Bottom);
  var Count := if IsDown then ASource.RowCount else ASource.ColCount;
  BeginChange;
  try
    { line by line along the way it goes }
    for var Line := (if IsDown then ASource.Left else ASource.Top) to (if IsDown then ASource.Right else ASource.Bottom) do
    begin
      var Cells: TArray<TCellState>;
      SetLength(Cells, Count);
      var Runs: TArray<TFillRun> := nil;
      { which run and the how manyth of it; -1 none }
      var RunOf: TArray<Integer>;
      var PlaceIn: TArray<Integer>;
      SetLength(RunOf, Count);
      SetLength(PlaceIn, Count);
      for var I := 0 to Count - 1 do
      begin
        var Row := if IsDown then ASource.Top + I else Line;
        var Col := if IsDown then Line else ASource.Left + I;
        Cells[I] := CellState(ASheet, Row, Col);
        Cells[I].Style := ASheet.StyleIndexAt(Row, Col);
        RunOf[I] := -1;
        if not Cells[I].HasFormula and Cells[I].Value.IsEmpty then
          Continue;

        var Found := Default(TFillRun);
        var Number := 0.0;
        var Text := Cells[I].Value.Text;
        if Cells[I].HasFormula then
          Found.Kind := fkCopy
        else if Cells[I].Value.IsNumber then
        begin
          Number := Cells[I].Value.Number;
          var Shown := StyleAt(Cells[I].Style).NumberFormat;
          Found.Kind := if not IsDateFormat(Shown) then fkNumber else (if Number < 1 then fkTime else fkDay);
        end
        else if Cells[I].Value.Kind = svText then
        begin
          { the list all before it are of }
          if (Runs <> nil) and (Runs[High(Runs)].Kind = fkList) and (ListPlace(Runs[High(Runs)].Words, Text) >= 0) then
            Found.Words := Runs[High(Runs)].Words
          else
            for var List in Series do
              if ListPlace(List.Split([',']), Text) >= 0 then
              begin
                Found.Words := List.Split([',']);
                { 신 is of two lists: the next one tells }
                if (I + 1 < Count) and (Cells[I].Value.Kind = svText) then
                begin
                  var Next := ASheet.ValueAt(if IsDown then Row + 1 else Row, if IsDown then Col else Col + 1);
                  if (Next^.Kind = svText) and (ListPlace(Found.Words, Next^.Text) < 0) then
                    Continue;
                end;
                Break;
              end;
          if Found.Words <> nil then
          begin
            Found.Kind := fkList;
            Number := ListPlace(Found.Words, Text);
          end
          else if SplitNumbered(Text, Found.Before, Found.After, Number, Found.Width) then
            Found.Kind := fkNumbered;
        end;

        var IsNew := Runs = nil;
        if not IsNew then
        begin
          var Last := Runs[High(Runs)];
          IsNew := (Last.Kind <> Found.Kind) or (Found.Kind = fkCopy) or (Last.Before <> Found.Before) or (Last.After <> Found.After) or
            ((Found.Kind = fkList) and (Last.Words[0] <> Found.Words[0]));
        end;
        if IsNew then
          Runs := Runs + [Found];
        RunOf[I] := High(Runs);
        PlaceIn[I] := Length(Runs[High(Runs)].Values);
        Runs[High(Runs)].Values := Runs[High(Runs)].Values + [Number];
        Runs[High(Runs)].Places := Runs[High(Runs)].Places + [I];
      end;

      { a number alone is repeated; with Ctrl it is the other way round }
      var IsAlone := (Count = 1) and (Runs <> nil) and (Runs[0].Kind = fkNumber);
      var First := if IsDown then ATarget.Top - ASource.Top else ATarget.Left - ASource.Left;
      var Last := if IsDown then ATarget.Bottom - ASource.Top else ATarget.Right - ASource.Left;
      for var I := First to Last do
      begin
        if (I >= 0) and (I < Count) then
          Continue;
        var From := (I mod Count + Count) mod Count;
        var Turn := (I - From) div Count;
        var State := Cells[From];
        State.ArrayRows := Min(State.ArrayRows, 1);
        State.ArrayCols := Min(State.ArrayCols, 1);
        if State.HasFormula then
          State.Formula := CopiedFormula(State.Formula, if IsDown then I - From else 0, if IsDown then 0 else I - From)
        else if (RunOf[From] >= 0) and (IsAlone or not AIsOther) then
        begin
          var Run := Runs[RunOf[From]];
          var Number: Double;
          var Text: string;
          if NextOfRun(Run, Turn * Length(Run.Values) + PlaceIn[From], AIsOther or not IsAlone, Number, Text) then
            State.Value := if Text <> '' then TSheetValue.OfText(Text) else TSheetValue.OfNumber(Number);
        end;
        State.IsThere := State.HasFormula or not State.Value.IsEmpty or (State.Style <> 0);
        if IsDown then
          Write(ASheet, ASource.Top + I, Line, State)
        else
          Write(ASheet, Line, ASource.Left + I, State);
      end;
    end;
  finally
    EndChange;
  end;
end;

procedure TSheetBook.Sort(ASheet: TSheet; const AArea: TSheetArea; ACol: Integer; AIsFalling: Boolean; AHasHeader: Boolean);
begin
  var Area := AArea;
  if AHasHeader then
    Inc(Area.Top);
  Area.Bottom := Min(Area.Bottom, ASheet.UsedRows - 1);
  Area.Right := Min(Area.Right, ASheet.UsedCols - 1);
  if (Area.Bottom <= Area.Top) or (Area.Right < Area.Left) then
    Exit;
  for var Merged in ASheet.FLayout.Merges do
    if Merged.Meets(Area) then
      raise ESpreadsheet.Create(SRes(@SSheetMergeCut));
  CheckArrays(ASheet, Area);
  var Order: TArray<Integer>;
  SetLength(Order, Area.RowCount);
  var Count := 0;
  for var I := Area.Top to Area.Bottom do
    if not ASheet.IsHiddenRow(I) then
    begin
      Order[Count] := I;
      Inc(Count);
    end;
  SetLength(Order, Count);
  var Places := Copy(Order);
  TArray.Sort<Integer>(Order, TComparer<Integer>.Construct(
    function(const ALeft, ARight: Integer): Integer
    begin
      var Left := ASheet.ValueAt(ALeft, ACol);
      var Right := ASheet.ValueAt(ARight, ACol);
      { empty ones are last either way }
      if Left^.IsEmpty <> Right^.IsEmpty then
        Result := if Left^.IsEmpty then 1 else -1
      else
      begin
        Result := if Left^.IsEmpty then 0 else CompareValues(Left^, Right^);
        if AIsFalling then
          Result := -Result;
      end;
      if Result = 0 then
        Result := ALeft - ARight;
    end));
  BeginChange;
  try
    var Clip := autofree CopyCells(ASheet, Area);
    for var I := 0 to High(Order) do
      if Order[I] <> Places[I] then
        for var J := 0 to Area.ColCount - 1 do
        begin
          var State := Clip.Cells[(Order[I] - Area.Top) * Area.ColCount + J];
          if State.HasFormula then
            State.Formula := CopiedFormula(State.Formula, Places[I] - Order[I], 0);
          Write(ASheet, Places[I], Area.Left + J, State);
        end;
  finally
    EndChange;
  end;
end;

{ ---- reading ---- }

procedure TSheetBook.BeginLoad;
begin
  Inc(FLoading);
end;

procedure TSheetBook.LoadCell(ASheet: TSheet; ARow, ACol: Integer; const AState: TCellState);
begin
  if not AState.HasFormula or (Pos('[', AState.Formula) = 0) then
  begin
    Put(ASheet, ARow, ACol, AState);
    Exit;
  end;
  var State := AState;
  { of a table that is not there: it keeps what the file says }
  State.IsForeign := not OwnTables(State.Formula, ASheet, ARow, ACol);
  Put(ASheet, ARow, ACol, State);
end;

procedure TSheetBook.LoadLayout(ASheet: TSheet; const ALayout: TSheetLayout);
begin
  TablesChanged(ASheet.FLayout, ALayout);
  ASheet.SetLayout(ALayout.Copied);
  FKnownTables.Clear;
end;

procedure TSheetBook.EndLoad(AIsAll: Boolean);
begin
  Dec(FLoading);
  if FLoading > 0 then
    Exit;
  var Home: TSheet;
  var Table: TSheetTable;
  { a function that is not known keeps what the file says }
  for var Formula in FFormulas do
    if Formula.Tree <> nil then
      for var Node in Formula.Tree.Nodes do
        if (Node.Kind = nkCall) and (FindSheetFunction(Node.Text) = nil) or
          ((Node.Kind = nkName) and (FindNameTree(Node.Text, Formula.Sheet) = nil) and not FindTable(Node.Text, Home, Table)) then
          Formula.IsForeign := True;
  { and says that there is something when the file has no value for it }
  for var Formula in FFormulas do
    if Formula.IsForeign and Formula.Sheet.ValueAt(Formula.Area.Top, Formula.Area.Left)^.IsEmpty then
      for var I := Formula.Area.Top to Formula.Area.Bottom do
        for var J := Formula.Area.Left to Formula.Area.Right do
          Formula.Sheet.Need(I, J).Value := TSheetValue.OfError(if Pos('[', Formula.Text) > 0 then ErrorRef else ErrorName);
  if AIsAll then
    FNeedsRelink := True
  else
    RelinkAll;
  for var Formula in FFormulas do
    if Formula.IsVolatile or Formula.Sheet.ValueAt(Formula.Area.Top, Formula.Area.Left)^.IsEmpty then
      Await(Formula);
  Recalculate;
  FIsModified := False;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

var
  SheetBookStrings: array[0..13] of TResStringItem;

initialization
  SheetBookStrings[0].Res := @SSheetBadFormula; SheetBookStrings[0].Name := 'SSheetBadFormula';
  SheetBookStrings[1].Res := @SSheetPartOfArray; SheetBookStrings[1].Name := 'SSheetPartOfArray';
  SheetBookStrings[2].Res := @SSheetBadName; SheetBookStrings[2].Name := 'SSheetBadName';
  SheetBookStrings[3].Res := @SSheetNameTaken; SheetBookStrings[3].Name := 'SSheetNameTaken';
  SheetBookStrings[4].Res := @SSheetLast; SheetBookStrings[4].Name := 'SSheetLast';
  SheetBookStrings[5].Res := @SSheetFull; SheetBookStrings[5].Name := 'SSheetFull';
  SheetBookStrings[6].Res := @SSheetTableName; SheetBookStrings[6].Name := 'SSheetTableName';
  SheetBookStrings[7].Res := @SSheetTableColumn; SheetBookStrings[7].Name := 'SSheetTableColumn';
  SheetBookStrings[8].Res := @SSheetTableBadName; SheetBookStrings[8].Name := 'SSheetTableBadName';
  SheetBookStrings[9].Res := @SSheetTableHeader; SheetBookStrings[9].Name := 'SSheetTableHeader';
  SheetBookStrings[10].Res := @SSheetTableTotal; SheetBookStrings[10].Name := 'SSheetTableTotal';
  SheetBookStrings[11].Res := @SSheetTableMeets; SheetBookStrings[11].Name := 'SSheetTableMeets';
  SheetBookStrings[12].Res := @SSheetNothingToFilter; SheetBookStrings[12].Name := 'SSheetNothingToFilter';
  SheetBookStrings[13].Res := @SSheetMergeCut; SheetBookStrings[13].Name := 'SSheetMergeCut';
  RegisterLangStrings('Data.Sheet.Book', SheetBookStrings);

finalization
  UnregisterLangStrings(SheetBookStrings);

end.
