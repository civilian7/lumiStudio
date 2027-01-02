unit Vcl.SheetGrid;

{ The cells of a spreadsheet on the screen: the grid of Vcl.Grid with one sheet of a TSheetBook in it. It paints the cells
  itself (fills, borders, texts that run over empty neighbours, merged cells), and its keys and its mouse do what they do
  in Excel. TSpreadsheet (Vcl.Sheet) puts it together with the formula bar and the tabs of the sheets. }

interface

{$REGION 'uses'}
uses
  Vcl.ControlCommands,
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Vcl.Base.Controls,
  Vcl.Controls,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.Memo,
  Vcl.Bar,
  Vcl.Grid,
  Vcl.SheetFilters,
  Vcl.EditTarget,
  Vcl.ActionTargets,
  Data.Sheet.Types,
  Data.Sheet.Formulas,
  Data.Sheet.Filters,
  Data.Sheet.Book,
  Data.Sheet.Search;
{$ENDREGION}

type
  TSheetGrid = class;

  { how the arrows work while a cell is edited: typed over, they leave the cell; after F2 they move the caret }
  TSheetEditMode = (emNone, emEnter, emEdit);

  { where the text of a cell is typed: in the cell, or in the formula bar }
  TSheetInput = class(TMemo)
  strict private
    FGrid: TSheetGrid;
    { Esc gives up the cell's edit, before a dialog's cancel button }
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
  protected
    procedure WndProc(var AMessage: TMessage); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure DoChange; override;
    procedure DoExit; override;
    procedure DoEnter; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetWhole(const AText: string);
    property Grid: TSheetGrid read FGrid write FGrid;
  end;

  { what is on the screen of a sheet that is not shown now }
  TSheetView = record
    Areas: TArray<TSheetArea>;
    ActiveRow: Integer;
    ActiveCol: Integer;
    TopRow: Integer;
    ScrollLeft: Integer;
  end;

  TSheetDrag = (sdgNone, sdgCells, sdgRows, sdgCols, sdgColSize, sdgRowSize, sdgFill, sdgMove, sdgPoint);
  TSheetDirection = (sgUp, sgDown, sgLeft, sgRight);
  TSheetProblem = procedure(Sender: TObject; const AText: string) of object;

  { the grid's own Copy, Delete, Undo and Export know nothing of the workbook: the contracts are answered anew }
  TSheetGrid = class(TGrid, IEditTarget, IUndoTarget, IExportTarget, IViewTarget, IFormatTarget)
  strict private
    FBook: TSheetBook;
    FSheet: TSheet;
    FViews: TDictionary<TSheet, TSheetView>;
    FAreas: TArray<TSheetArea>;
    FActiveRow: Integer;
    FActiveCol: Integer;
    { the corner that moves }
    FEndRow: Integer;
    FEndCol: Integer;
    { Enter after Tabs goes back to where they began }
    FTabCol: Integer;
    FZoom: Integer;
    FIsReadOnly: Boolean;
    FIsMirroring: Boolean;
    FIsSyncing: Boolean;
    { where each column begins, and where the last one ends }
    FLefts: TArray<Integer>;
    { the heights rows without one of their own take from what is in them }
    FAutoHeights: TDictionary<Integer, Integer>;
    FStyleHeights: TDictionary<Integer, Integer>;

    FDrag: TSheetDrag;
    FDragLine: Integer;
    FDragStart: TPoint;
    FDragSize: Integer;
    FDragTarget: TSheetArea;
    FDragGrip: TPoint;
    FDragTimer: Boolean;

    FIsChoosing: Boolean;
    FFilterMenu: TPopupMenu;
    FClip: TSheetClip;
    FClipSequence: Cardinal;

    FMode: TSheetEditMode;
    FEditor: TSheetInput;
    FBar: TSheetInput;
    FEditSheet: TSheet;
    FIsFilling: Boolean;
    FIsClosing: Boolean;
    { the reference that was put in with the mouse or the arrows last }
    FPointStart: Integer;
    FPointSize: Integer;
    FPointRow: Integer;
    FPointCol: Integer;
    FPointEndRow: Integer;
    FPointEndCol: Integer;

    FOnSelect: TNotifyEvent;
    FOnBookChange: TNotifyEvent;
    FOnEditing: TNotifyEvent;
    FOnProblem: TSheetProblem;
    FOnMenu: TNotifyEvent;
    FOnSheetKey: TKeyEvent;
    FOnZoom: TNotifyEvent;

    procedure SetZoom(AValue: Integer);
    procedure SetBar(AValue: TSheetInput);
    procedure CellTextWanted(Sender: TObject; ACol, ARow: Integer; var AText: string);
    procedure RowHeightWanted(Sender: TObject; ARow: Integer; var AHeight: Integer);
    procedure CellDrawn(Sender: TObject; AD2D: TD2DCanvas; ACol, ARow: Integer; ARect: TRect; var AHandled: Boolean);
    procedure GridEdits(Sender: TObject; ACol, ARow: Integer; var AHandled: Boolean);

    { ---- where things are ---- }
    function Scaled(ASize: Integer): Integer;
    function RowPixels(ARow: Integer): Integer;
    function AutoHeight(ARow: Integer): Integer;
    function StyleHeight(AStyle: Integer): Integer;
    function DataBottomEdge: Integer;
    function ColX(ACol: Integer): Integer;
    function RowY(ARow: Integer): Integer;
    function ColUnder(AX: Integer): Integer;
    function RowUnder(AY: Integer): Integer;
    { the column or row whose far edge is at the point, in the headers; -1 }
    function ColEdgeAt(AX: Integer): Integer;
    function RowEdgeAt(AY: Integer): Integer;
    procedure NeedLines(ARow, ACol: Integer);

    { ---- painting ---- }
    procedure UseFont(const AStyle: TSheetStyle);
    function WrappedLines(const AText: string; AWidth: Integer; AWraps: Boolean): TArray<string>;
    function FittingText(ARow, ACol, AWidth: Integer; const AText: string): string;
    procedure PaintText(ARow, ACol: Integer; const ABounds, ASpan, AClip: TRect; const AText: string; AColor: Integer);
    procedure PaintPane(AFirstRow, ALastRow, AFirstCol, ALastCol: Integer; const AClip: TRect);
    procedure PaintBorders(ARow, ACol: Integer; const AArea: TSheetArea);
    function MarkColor: TColor;
    procedure PaintSelection(const AClip: TRect);
    procedure PaintReferences;
    procedure PaintHeaders;
    { of the button of a filter in a cell }
    function FilterButtonRect(ARow, ACol: Integer): TRect;
    procedure PaintFilterButtons(AFirstRow, ALastRow, AFirstCol, ALastCol: Integer);
    procedure PaintOutline(const AArea: TSheetArea; AColor: TColor; AIsDashed: Boolean; AWidth: Integer);
    function HandleRect: TRect;

    { ---- selecting ---- }
    procedure Mirror;
    procedure Selected;
    procedure StepTo(ARow, ACol: Integer; AIsExtending: Boolean);
    function Neighbour(ARow, ACol: Integer; ADirection: TSheetDirection; ACount: Integer): TPoint;
    function EdgeFrom(ARow, ACol: Integer; ADirection: TSheetDirection): TPoint;
    function NextVisible(AAt, AStep: Integer; AIsRow: Boolean): Integer;
    procedure Walk(AForward, AByRow: Boolean);
    procedure DragTo(AX, AY: Integer; AShift: TShiftState);
    procedure StopDrag;

    { ---- editing ---- }
    procedure OpenEditor(AMode: TSheetEditMode; const AText: string; AFocusBar: Boolean);
    procedure PlaceEditor;
    procedure CloseEditor;
    function ActiveInput: TSheetInput;
    function IsFormulaText: Boolean;
    function CanPoint: Boolean;
    procedure PutPoint(ARow, ACol, AEndRow, AEndCol: Integer);
    procedure CycleReference;
    { AIsAlone: into no other cells }
    function TypeCell(const AText: string; AIsAlone: Boolean = True): Boolean;
    procedure Attempt(const AAction: TProc);
    procedure InsertCells(AIsRows: Boolean);
    procedure DeleteCells(AIsRows: Boolean);
    { what a command changes: the rows a filter hides are none of it }
    function SeenAreas: TArray<TSheetArea>;
    { the same for lines, which end with what is used }
    function LinedAreas: TArray<TSheetArea>;
    procedure FillSeen(const ASource, ATarget: TSheetArea; AIsOther: Boolean);
    { the values of the column and the ways to sort it }
    procedure ChooseFilter(const AFilter: TSheetFilter; ARow, ACol: Integer);
    { the conditions of such a column, under the list that has closed }
    procedure ChooseCondition(const ASubject: TSheetFilterSubject; ATable: Integer; const ASpot: TPoint);
  protected
    procedure DoPaintExtraBottom; override;
    procedure DoSelectionChanged; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DblClick; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure WndProc(var Message: TMessage); override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function WantKeys: TWantKeys; override;
    function UIACellEditable(const ARow, ACol: Integer): Boolean; override;
    function TakesGridCommands: Boolean; override;
    procedure ListCommands(AList: TControlCommands); override;

    { ---- what the standard actions ask ---- }
    function CanCut: Boolean;
    function CanCopy: Boolean;
    function CanPaste: Boolean;
    function CanDelete: Boolean;
    function CanSelectAll: Boolean;
    procedure EditCut;
    procedure EditCopy;
    procedure EditPaste;
    procedure EditDelete;
    procedure EditSelectAll;
    function CanUndo: Boolean;
    function CanRedo: Boolean;
    procedure EditUndo;
    procedure EditRedo;
    function CanExport(AFormat: TExportFormat): Boolean;
    { a copy: the workbook's own file name stays }
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    function CanView(ACommand: TViewCommand): Boolean;
    procedure ExecuteView(ACommand: TViewCommand);
    function CanFormat(ACommand: TFormatCommand): Boolean;
    function HasFormat(ACommand: TFormatCommand): Boolean;
    procedure ExecuteFormat(ACommand: TFormatCommand);

    { AWorkbook stays the caller's }
    procedure MeasureRows;
    procedure ShowBook(AWorkbook: TSheetBook);
    procedure ShowSheet(ASheet: TSheet);
    { the workbook has changed: sizes, texts }
    procedure BookChanged;
    procedure ForgetSheet(ASheet: TSheet);

    { ---- the selection; the last area is the one that is being made ---- }
    procedure SelectArea(const AArea: TSheetArea); overload;
    procedure SelectArea(const AArea: TSheetArea; AActiveRow, AActiveCol: Integer); overload;
    procedure SelectAllCells;
    function CurrentArea: TSheetArea;
    { the cells around the active one with something in them }
    function RegionAround(ARow, ACol: Integer): TSheetArea;
    procedure ShowCell(ARow, ACol: Integer);
    property Areas: TArray<TSheetArea> read FAreas;
    property ActiveRow: Integer read FActiveRow;
    property ActiveCol: Integer read FActiveCol;

    { ---- commands on the selection ---- }
    procedure CopySelection(AIsCut: Boolean = False);
    procedure PasteHere(AKind: TPasteKind = pkAll);
    procedure ForgetClip;
    procedure ClearSelected;
    procedure StyleSelected(const AChange: TStyleChange);
    procedure BorderSelected(APlace: TBorderPlace; ABorder: TSheetBorderStyle = slThin);
    procedure EdgeSelected(AEdge: TSheetEdge; const ALine: TSheetBorder);
    procedure ToggleMerge(ACenters: Boolean = True);
    procedure InsertRowsHere;
    procedure InsertColsHere;
    procedure DeleteRowsHere;
    procedure DeleteColsHere;
    procedure HideHere(AIsRows, AIsHidden: Boolean);
    procedure FitRows;
    procedure FitCols;
    procedure FillHere(ADirection: TSheetDirection);
    procedure SortHere(AIsFalling: Boolean);
    { a formula for the numbers above or at the left of the active cell }
    procedure AutoSum(const AFunction: string = 'SUM');
    procedure FreezeHere;
    { the table of the active cell; -1 none }
    function TableHere: Integer;
    { of the selection, or of the cells around the active one }
    function AreaForTable: TSheetArea;
    { False when it cannot be }
    function MakeTable(const AArea: TSheetArea; AHasHeader: Boolean): Boolean;
    { the last row of the table comes or goes }
    procedure ToggleTotals;
    { that of the active cell }
    procedure ConvertTableToRange;
    { the filter the active cell belongs to: that of its table, or that of the sheet; False when there is none }
    function FilterHere(out AFilter: TSheetFilter): Boolean;
    { puts one there, or takes it away }
    procedure ToggleFilter;
    { all rows are seen again, the buttons stay }
    procedure ClearFilterHere;
    { once more, over what the cells have now }
    procedure ApplyFilterHere;
    { the list of the button in the active cell; False when it has none }
    function OpenFilter: Boolean;
    procedure UndoLast;
    procedure RedoLast;
    { makes it the active cell; the selection stays when the cell is in it }
    procedure ActivateCell(ASheet: TSheet; ARow, ACol: Integer);
    { the selection when it is more than a cell, else nil }
    function SearchedAreas: TArray<TSheetArea>;
    { the next cell with what is searched becomes the active one; False when there is none }
    function FindNext(const ASearch: TSheetSearch; AIsBack: Boolean = False): Boolean;
    { the active cell, when it has what is searched }
    function ReplaceHere(const ASearch: TSheetSearch): Boolean;
    { how many cells }
    function ReplaceAll(const ASearch: TSheetSearch): Integer;

    { ---- editing ---- }
    procedure StartEdit(AIsInBar: Boolean = False);
    { False: the formula is wrong and stays open }
    function EndEdit(AIsKept: Boolean): Boolean;
    function IsEditing: Boolean;
    { of the inputs }
    function InputKey(AInput: TSheetInput; var AKey: Word; AShift: TShiftState): Boolean;
    procedure InputChanged(AInput: TSheetInput);
    procedure InputLeft(AInput: TSheetInput);
    procedure EndEditIfLeft;
    procedure InputEntered(AInput: TSheetInput);
    property EditMode: TSheetEditMode read FMode;
    { the formula bar }
    property Bar: TSheetInput read FBar write SetBar;

    property Book: TSheetBook read FBook;
    property Sheet: TSheet read FSheet;
    { in percent }
    property Zoom: Integer read FZoom write SetZoom;
    property IsReadOnly: Boolean read FIsReadOnly write FIsReadOnly;
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
    property OnBookChange: TNotifyEvent read FOnBookChange write FOnBookChange;
    { an edit began, went on or ended }
    property OnEditing: TNotifyEvent read FOnEditing write FOnEditing;
    property OnProblem: TSheetProblem read FOnProblem write FOnProblem;
    { the menu of the cells or the headers is wanted; the mouse is where it goes }
    property OnMenu: TNotifyEvent read FOnMenu write FOnMenu;
    { a key this has no use for }
    property OnSheetKey: TKeyEvent read FOnSheetKey write FOnSheetKey;
    property OnZoom: TNotifyEvent read FOnZoom write FOnZoom;
  end;

{ $RRGGBB as a TColor; ANone for NoColor }
function ColorOfSheet(AColor: Integer; ANone: TColor): TColor;
function SheetColorOf(AColor: TColor): Integer;
{ how many times as thick as a thin one }
function SheetLineWidth(AStyle: TSheetBorderStyle): Integer;
{ ALine is as thick as the border; it runs along its longer side }
procedure DrawSheetLine(ACanvas: TD2DCanvas; const ALine: TRect; AStyle: TSheetBorderStyle; AColor: TColor; AThick: Integer);

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  System.DateUtils,
  System.Lang,
  Vcl.Canvas,
  Vcl.Clipbrd,
  Vcl.GridFilter,
  Vcl.ScrollBarRenderer,
  Data.Excel.Xlsx.Widths,
  Data.Sheet.Formats,
  Data.Sheet.Xlsx;
{$ENDREGION}

resourcestring
  SSheetWrongFormula = '수식에 문제가 있습니다.';
  SSheetCircle = '순환 참조가 있습니다. 수식이 자기 셀을 직접 또는 간접으로 참조하고 있습니다.';
  SSheetManyAreas = '여러 범위를 고른 채로는 할 수 없습니다.';
  SSheetSortTextUp = '텍스트 오름차순 정렬';
  SSheetSortTextDown = '텍스트 내림차순 정렬';
  SSheetSortNumberUp = '숫자 오름차순 정렬';
  SSheetSortNumberDown = '숫자 내림차순 정렬';
  SSheetSortDateUp = '날짜/시간 오름차순 정렬';
  SSheetSortDateDown = '날짜/시간 내림차순 정렬';
  SSheetNoFieldValue = '(필드 값 없음)';

const
  MinRows = 200;
  MinCols = 26;
  DragTimerId = 7301;
  { of the references in a formula that is typed }
  ReferenceColors: array[0..6] of TColor = (TColor($00C07000), TColor($003C14DC), TColor($00A03070), TColor($00378020),
    TColor($00B00090), TColor($00005AC8), TColor($00808000));

function ColorOfSheet(AColor: Integer; ANone: TColor): TColor;
begin
  if AColor = NoColor then
    Exit(ANone);
  Result := TColor(((AColor and $FF) shl 16) or (AColor and $FF00) or ((AColor shr 16) and $FF));
end;

function SheetColorOf(AColor: TColor): Integer;
begin
  if AColor = clNone then
    Exit(NoColor);
  var Shown := ColorToRGB(AColor);
  Result := ((Shown and $FF) shl 16) or (Shown and $FF00) or ((Shown shr 16) and $FF);
end;

function SheetLineWidth(AStyle: TSheetBorderStyle): Integer;
begin
  case AStyle of
    slMedium: Result := 2;
    slThick, slDouble: Result := 3;
  else
    Result := 1;
  end;
end;

procedure DrawSheetLine(ACanvas: TD2DCanvas; const ALine: TRect; AStyle: TSheetBorderStyle; AColor: TColor; AThick: Integer);
begin
  var IsUpright := ALine.Height > ALine.Width;
  case AStyle of
    slNone: ;
    slDashed, slDotted, slHair:
      begin
        var Dash := AThick * (if AStyle = slDashed then 3 else 1);
        var Gap := AThick * (if AStyle = slDotted then 2 else 1);
        var At := if IsUpright then ALine.Top else ALine.Left;
        var Last := if IsUpright then ALine.Bottom else ALine.Right;
        while At < Last do
        begin
          var Next := Min(Last, At + Dash);
          ACanvas.FillRect(if IsUpright then Rect(ALine.Left, At, ALine.Right, Next) else Rect(At, ALine.Top, Next, ALine.Bottom), AColor);
          At := Next + Gap;
        end;
      end;
    slDouble:
      if IsUpright then
      begin
        ACanvas.FillRect(Rect(ALine.Left, ALine.Top, ALine.Left + AThick, ALine.Bottom), AColor);
        ACanvas.FillRect(Rect(ALine.Right - AThick, ALine.Top, ALine.Right, ALine.Bottom), AColor);
      end
      else
      begin
        ACanvas.FillRect(Rect(ALine.Left, ALine.Top, ALine.Right, ALine.Top + AThick), AColor);
        ACanvas.FillRect(Rect(ALine.Left, ALine.Bottom - AThick, ALine.Right, ALine.Bottom), AColor);
      end;
  else
    ACanvas.FillRect(ALine, AColor);
  end;
end;

{ ---- TSheetInput ---- }

constructor TSheetInput.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  WantTabs := True;
  WantReturns := True;
end;

procedure TSheetInput.SetWhole(const AText: string);
begin
  Text := AText;
  SelStart := Length(Text);
end;

procedure TSheetInput.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;
  if AMsg.CharCode = VK_ESCAPE then
    AMsg.Result := 1;
end;

procedure TSheetInput.WndProc(var AMessage: TMessage);
begin
  { Alt+Enter comes as a system key }
  if (AMessage.Msg = WM_SYSKEYDOWN) and (AMessage.WParam = VK_RETURN) and (FGrid <> nil) and FGrid.IsEditing then
  begin
    InsertText(#13#10);
    AMessage.Result := 0;
    Exit;
  end;
  if (AMessage.Msg = WM_SYSCHAR) and (AMessage.WParam = VK_RETURN) then
  begin
    AMessage.Result := 0;
    Exit;
  end;
  inherited;
end;

procedure TSheetInput.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (FGrid <> nil) and FGrid.InputKey(Self, Key, Shift) then
  begin
    Key := 0;
    Exit;
  end;
  inherited;
end;

procedure TSheetInput.KeyPress(var Key: Char);
begin
  { these went by KeyDown }
  if CharInSet(Key, [#9, #10, #13, #27]) then
  begin
    Key := #0;
    Exit;
  end;
  inherited;
end;

procedure TSheetInput.DoChange;
begin
  inherited;
  if FGrid <> nil then
    FGrid.InputChanged(Self);
end;

procedure TSheetInput.DoExit;
begin
  inherited;
  if FGrid <> nil then
    FGrid.InputLeft(Self);
end;

procedure TSheetInput.DoEnter;
begin
  inherited;
  if FGrid <> nil then
    FGrid.InputEntered(Self);
end;

{ ---- TSheetGrid ---- }

constructor TSheetGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FViews := TDictionary<TSheet, TSheetView>.Create;
  FAutoHeights := TDictionary<Integer, Integer>.Create;
  FStyleHeights := TDictionary<Integer, Integer>.Create;
  FAreas := [TSheetArea.Cell(0, 0)];
  FTabCol := -1;
  FZoom := 100;
  FPointStart := -1;
  DataMode := gdmVirtual;
  HeaderStyle := ghsLetter;
  SelectionMode := smRange;
  Indicator.Mode := imRowNumber;
  Options := [goGridLines, goIndicator];
  ShowEmptyText := False;
  DefaultPopupMenus := False;
  HScrollBarStyle := sbsAlways;
  VScrollBarStyle := sbsAlways;
  HeaderHeight := 22;
  ShowHint := False;
  OnGetCellText := CellTextWanted;
  OnGetRowHeight := RowHeightWanted;
  OnDrawCell := CellDrawn;
  OnEdit := GridEdits;
end;

destructor TSheetGrid.Destroy;
begin
  TThread.RemoveQueuedEvents(EndEditIfLeft);
  FBook := nil;
  FSheet := nil;
  FClip.Free;
  FViews.Free;
  FAutoHeights.Free;
  FStyleHeights.Free;
  inherited;
end;

function TSheetGrid.WantKeys: TWantKeys;
begin
  Result := inherited WantKeys + [wkArrows, wkTab, wkEnter];
  if (FClip <> nil) or IsEditing then
    Include(Result, wkEscape)
  else
    Exclude(Result, wkEscape);
end;

function TSheetGrid.UIACellEditable(const ARow, ACol: Integer): Boolean;
begin
  Result := False;
end;

procedure TSheetGrid.CellTextWanted(Sender: TObject; ACol, ARow: Integer; var AText: string);
begin
  AText := if FSheet = nil then '' else FSheet.ShownText(ARow, ACol);
end;

procedure TSheetGrid.RowHeightWanted(Sender: TObject; ARow: Integer; var AHeight: Integer);
begin
  AHeight := RowPixels(ARow);
end;

procedure TSheetGrid.CellDrawn(Sender: TObject; AD2D: TD2DCanvas; ACol, ARow: Integer; ARect: TRect; var AHandled: Boolean);
begin
  { DoPaintExtraBottom paints them all }
  AHandled := True;
end;

procedure TSheetGrid.GridEdits(Sender: TObject; ACol, ARow: Integer; var AHandled: Boolean);
begin
  AHandled := True;
end;

procedure TSheetGrid.DoSelectionChanged;
begin
  if not FIsMirroring then
    inherited;
end;

{ ---- the workbook ---- }

procedure TSheetGrid.ShowBook(AWorkbook: TSheetBook);
begin
  if IsEditing then
    CloseEditor;
  ForgetClip;
  FViews.Clear;
  FSheet := nil;
  FBook := AWorkbook;
  FStyleHeights.Clear;
  if (FBook <> nil) and (FBook.SheetCount > 0) then
    ShowSheet(FBook.Sheet(EnsureRange(FBook.ActiveAt, 0, FBook.SheetCount - 1)));
end;

procedure TSheetGrid.ShowSheet(ASheet: TSheet);
begin
  if ASheet = FSheet then
    Exit;
  if FSheet <> nil then
  begin
    var View: TSheetView;
    View.Areas := Copy(FAreas);
    View.ActiveRow := FActiveRow;
    View.ActiveCol := FActiveCol;
    View.TopRow := TopRow;
    View.ScrollLeft := ScrollLeft;
    FViews.AddOrSetValue(FSheet, View);
  end;
  FSheet := ASheet;
  FAutoHeights.Clear;
  FTabCol := -1;
  FPointStart := -1;
  var View := Default(TSheetView);
  if (ASheet = nil) or not FViews.TryGetValue(ASheet, View) then
    View.Areas := [TSheetArea.Cell(0, 0)];
  FAreas := View.Areas;
  FActiveRow := View.ActiveRow;
  FActiveCol := View.ActiveCol;
  FEndRow := FAreas[High(FAreas)].Bottom;
  FEndCol := FAreas[High(FAreas)].Right;
  BookChanged;
  FIsMirroring := True;
  try
    TopRow := View.TopRow;
    ScrollLeft := View.ScrollLeft;
  finally
    FIsMirroring := False;
  end;
  PlaceEditor;
  Selected;
end;

procedure TSheetGrid.ForgetSheet(ASheet: TSheet);
begin
  FViews.Remove(ASheet);
  if (FClip <> nil) and (FClip.Sheet = ASheet) then
    ForgetClip;
  if FSheet = ASheet then
    FSheet := nil;
end;

procedure TSheetGrid.BookChanged;
begin
  if (FSheet = nil) or FIsSyncing then
    Exit;
  FIsSyncing := True;
  try
    FAutoHeights.Clear;
    BeginUpdate;
    try
      var Rows := Max(Max(MinRows, FSheet.UsedRows + 50), Max(FEndRow, TopRow + VisibleRowCount) + 50);
      var Cols := Max(Max(MinCols, FSheet.UsedCols + 5), FEndCol + 5);
      Rows := Min(Rows, SheetRowLimit);
      Cols := Min(Cols, SheetColLimit);
      if RowCount <> Rows then
        RowCount := Rows;
      while Columns.Count > Cols do
        Columns.Delete(Columns.Count - 1);
      while Columns.Count < Cols do
        Columns.Add.MinWidth := 0;
      for var I := 0 to Cols - 1 do
      begin
        var Column := Columns[I];
        var IsShown := not FSheet.IsHiddenCol(I) and (FSheet.ColWidth(I) > 0);
        if Column.Visible <> IsShown then
          Column.Visible := IsShown;
        var Wide := Max(1, Round(FSheet.ColWidth(I) * FZoom / 100));
        if Column.Width <> Wide then
          Column.Width := Wide;
      end;
      FixedRows := FSheet.Layout.FrozenRows;
      FixedCols := Min(FSheet.Layout.FrozenCols, Cols);
      var Digits := Max(3, Length(IntToStr(Rows)));
      Indicator.Width := 14 + Digits * 7;
    finally
      EndUpdate;
    end;
    SetLength(FLefts, Columns.Count + 1);
    FLefts[0] := 0;
    for var I := 0 to Columns.Count - 1 do
      FLefts[I + 1] := FLefts[I] + (if Columns[I].Visible then MulDiv(Columns[I].Width, CurrentPPI, 96) else 0);
  finally
    FIsSyncing := False;
  end;
  PlaceEditor;
  Invalidate;
  if Assigned(FOnBookChange) then
    FOnBookChange(Self);
end;

procedure TSheetGrid.NeedLines(ARow, ACol: Integer);
begin
  if (ARow >= RowCount) or (ACol >= Columns.Count) then
    BookChanged;
end;

procedure TSheetGrid.SetZoom(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 10, 400);
  if AValue = FZoom then
    Exit;
  FZoom := AValue;
  BookChanged;
  ShowCell(FActiveRow, FActiveCol);
  if Assigned(FOnZoom) then
    FOnZoom(Self);
end;

procedure TSheetGrid.SetBar(AValue: TSheetInput);
begin
  FBar := AValue;
  if FBar <> nil then
    FBar.Grid := Self;
end;

procedure TSheetGrid.Resize;
begin
  inherited;
  PlaceEditor;
end;

{ ---- where things are ---- }

function TSheetGrid.Scaled(ASize: Integer): Integer;
begin
  Result := MulDiv(ASize, CurrentPPI, 96);
end;

function TSheetGrid.RowPixels(ARow: Integer): Integer;
begin
  if (FSheet = nil) or (ARow < 0) then
    Exit(Scaled(22));
  if FSheet.IsHiddenRow(ARow) then
    Exit(0);
  var Tall := FSheet.RowHeight(ARow);
  var Lines := FSheet.Layout.Rows;
  if (ARow >= Length(Lines)) or (Lines[ARow].Size = 0) then
    Tall := AutoHeight(ARow);
  Result := Max(1, MulDiv(Round(Tall * FZoom / 100), CurrentPPI, 96));
end;

{ a row of one line in the font of a style, as Excel has it; in pixels of 96 dpi without the zoom }
function TSheetGrid.StyleHeight(AStyle: Integer): Integer;
begin
  if FStyleHeights.TryGetValue(AStyle, Result) then
    Exit;
  var Style := FBook.StyleAt(AStyle);
  Result := XlsxRowPixels(TXlsxFont.Create(Style.FontName, Style.FontSize));
  { a font that is not here }
  if Result = 0 then
    Result := Ceil(Style.FontSize * 96 / 72 * 1.36);
  FStyleHeights.Add(AStyle, Result);
end;

{ in pixels of 96 dpi without the zoom }
function TSheetGrid.AutoHeight(ARow: Integer): Integer;
begin
  if FAutoHeights.TryGetValue(ARow, Result) then
    Exit;
  Result := FSheet.DefaultRowHeight;
  var Lines := FSheet.Layout.Rows;
  if (ARow < Length(Lines)) and (Lines[ARow].Style <> 0) then
    Result := Max(Result, StyleHeight(Lines[ARow].Style));
  if ARow < FSheet.UsedRows then
    for var I := 0 to FSheet.UsedCols - 1 do
    begin
      var Cell := FSheet.CellAt(ARow, I);
      if Cell = nil then
        Continue;
      var Style := FBook.StyleAt(Cell.Style);
      var HasLines := (Cell.Value.Kind = svText) and Style.Wrap;
      if (Cell.Style = 0) and not HasLines then
        Continue;
      { a merged cell has no say }
      if not FSheet.MergeAt(ARow, I).IsCell then
        Continue;
      var Count := 1;
      if HasLines and (D2D <> nil) then
      begin
        UseFont(FSheet.LookAt(ARow, I));
        Count := Length(WrappedLines(Cell.Value.Text, Scaled(Round(FSheet.ColWidth(I) * FZoom / 100)) - Scaled(5), True));
      end;
      Result := Max(Result, Min(546, StyleHeight(Cell.Style) * Count));
    end;
  FAutoHeights.Add(ARow, Result);
end;

{ a file has the heights the texts give their rows }
procedure TSheetGrid.MeasureRows;
begin
  if FSheet = nil then
    Exit;
  for var I := 0 to FSheet.UsedRows - 1 do
    FSheet.SeenHeight[I] := AutoHeight(I);
  { the empty ones below that have a style or a height of the file }
  for var I := FSheet.UsedRows to High(FSheet.Layout.Rows) do
    if (FSheet.Layout.Rows[I].Style <> 0) or (FSheet.Layout.Rows[I].Seen > 0) then
      FSheet.SeenHeight[I] := AutoHeight(I);
end;

function TSheetGrid.DataBottomEdge: Integer;
begin
  Result := ClientHeight - TScrollBarRenderer.BarThickness(CurrentPPI);
end;

function TSheetGrid.ColX(ACol: Integer): Integer;
begin
  Result := IndicatorOffset + FLefts[EnsureRange(ACol, 0, High(FLefts))];
  if ACol >= FixedCols then
    Dec(Result, ScrollLeft);
end;

function TSheetGrid.RowY(ARow: Integer): Integer;
const
  Far = 30000;
begin
  if ARow < EffectiveFixedRows then
  begin
    Result := FixedRowsTop;
    for var I := 0 to ARow - 1 do
      Inc(Result, RowPixels(I));
    Exit;
  end;
  Result := ContentTop;
  var First := FirstScrollRow;
  if ARow >= First then
  begin
    for var I := First to ARow - 1 do
    begin
      Inc(Result, RowPixels(I));
      if Result > Far then
        Exit;
    end;
  end
  else
    for var I := First - 1 downto ARow do
    begin
      Dec(Result, RowPixels(I));
      if Result < -Far then
        Exit;
    end;
end;

function TSheetGrid.ColUnder(AX: Integer): Integer;
begin
  var Inside := AX - IndicatorOffset;
  if (FixedCols > 0) and (Inside < FLefts[Min(FixedCols, High(FLefts))]) then
    Inside := Max(0, Inside)
  else
    Inside := Max(0, Inside + ScrollLeft);
  { the last one that begins before it and has a width }
  var Low := 0;
  var High := Length(FLefts) - 2;
  while Low < High do
  begin
    var Middle := (Low + High + 1) div 2;
    if FLefts[Middle] <= Inside then
      Low := Middle
    else
      High := Middle - 1;
  end;
  Result := Low;
end;

function TSheetGrid.RowUnder(AY: Integer): Integer;
begin
  if AY < FixedRowsTop then
    Exit(if EffectiveFixedRows > 0 then 0 else FirstScrollRow);
  Result := GetRowAt(AY);
  if Result >= 0 then
    Exit;
  Result := FirstScrollRow;
  var Y := ContentTop;
  while Result < RowCount - 1 do
  begin
    Inc(Y, RowPixels(Result));
    if (Y > AY) or (Y >= DataBottomEdge) then
      Break;
    Inc(Result);
  end;
end;

function TSheetGrid.ColEdgeAt(AX: Integer): Integer;
begin
  Result := -1;
  var Col := ColUnder(AX);
  if Abs(ColX(Col + 1) - AX) <= Scaled(4) then
    Result := Col
  else if Abs(AX - ColX(Col)) <= Scaled(4) then
  begin
    { just behind hidden ones it is the last of them that is made wide again }
    Result := Col - 1;
  end;
end;

function TSheetGrid.RowEdgeAt(AY: Integer): Integer;
begin
  Result := -1;
  var Row := RowUnder(AY);
  var Y := RowY(Row);
  if Abs(Y + RowPixels(Row) - AY) <= Scaled(3) then
    Result := Row
  else if Abs(AY - Y) <= Scaled(3) then
    Result := Row - 1;
end;

{ ---- painting ---- }

procedure TSheetGrid.UseFont(const AStyle: TSheetStyle);
begin
  { the cell's own font comes before the style sheet's }
  var Size := AStyle.FontSize * FZoom / 100;
  D2D.PushStyleFont(AStyle.FontName, Size, Ord(AStyle.Bold), Ord(AStyle.Italic));
  { at the size of the control the pushed size counts as it is }
  D2D.SetFont(AStyle.FontName, Font.Size, AStyle.Bold, AStyle.Italic);
  D2D.PopStyleFont;
end;

function TSheetGrid.WrappedLines(const AText: string; AWidth: Integer; AWraps: Boolean): TArray<string>;
begin
  Result := nil;
  var Text := StringReplace(AText, #13#10, #10, [rfReplaceAll]);
  if not AWraps then
    Exit([StringReplace(Text, #10, '', [rfReplaceAll])]);
  for var Line in Text.Split([#10]) do
  begin
    var Rest := Line;
    while (Rest <> '') and (D2D.TextWidth(Rest) > AWidth) do
    begin
      { as many letters as go in, at least one }
      var Low := 1;
      var High := Length(Rest) - 1;
      while Low < High do
      begin
        var Middle := (Low + High + 1) div 2;
        if D2D.TextWidth(Copy(Rest, 1, Middle)) <= AWidth then
          Low := Middle
        else
          High := Middle - 1;
      end;
      if High < 1 then
        Break;
      var Cut := Low;
      { back to the last space, unless a word is longer than the line; between Korean letters it may break }
      if (Rest[Cut + 1] <> ' ') and (Rest[Cut + 1] < #$1100) then
      begin
        var Space := Cut;
        while (Space > 0) and (Rest[Space] <> ' ') and (Rest[Space] < #$1100) do
          Dec(Space);
        if Space > 0 then
          Cut := Space;
      end;
      Result := Result + [TrimRight(Copy(Rest, 1, Cut))];
      Rest := TrimLeft(Copy(Rest, Cut + 1, MaxInt));
    end;
    Result := Result + [Rest];
  end;
end;

{ a number that does not go into its cell: fewer digits when its format allows, else #### }
function TSheetGrid.FittingText(ARow, ACol, AWidth: Integer; const AText: string): string;
begin
  Result := AText;
  var Format := FBook.StyleAt(FSheet.StyleIndexAt(ARow, ACol)).NumberFormat;
  if (Format = '') or SameText(Format, 'General') then
  begin
    { the room is counted in digits, and what is wider than those has to go in as well }
    var Digit := Max(1, Round(D2D.TextWidth('0000000000') / 10));
    Result := FitGeneral(FSheet.ValueAt(ARow, ACol)^.Number, AWidth div Digit);
    if (Result <> '') and (D2D.TextWidth(Result) <= AWidth) then
      Exit;
  end
  else if D2D.TextWidth(Result) <= AWidth then
    Exit;
  Result := StringOfChar('#', Max(1, AWidth div Max(1, D2D.TextWidth('#'))));
end;

procedure TSheetGrid.PaintText(ARow, ACol: Integer; const ABounds, ASpan, AClip: TRect; const AText: string; AColor: Integer);
begin
  var Style := FSheet.LookAt(ARow, ACol);
  var Value := FSheet.ValueAt(ARow, ACol);
  UseFont(Style);
  var Pad := Scaled(2);
  var Wide := ABounds.Width - 1 - Pad * 2;
  var Side := Style.HAlign;
  if Side = haGeneral then
    Side := if Value^.Kind = svNumber then haRight else (if Value^.Kind in [svBoolean, svError] then haCenter else haLeft);
  var Indent := if Side in [haLeft, haRight] then Style.Indent * Scaled(Round(9 * FZoom / 100)) else 0;
  var Lines: TArray<string>;
  if Value^.Kind = svNumber then
    Lines := [FittingText(ARow, ACol, Wide - Indent, AText)]
  else
    Lines := WrappedLines(AText, Wide - Indent, Style.Wrap or (Side = haJustify));
  var LineHeight := D2D.TextHeight('Wg');
  var Tall := LineHeight * Length(Lines);
  var Y := 0;
  case Style.VAlign of
    vaTop: Y := ABounds.Top;
    vaMiddle: Y := ABounds.Top + (ABounds.Height - 1 - Tall) div 2;
  else
    Y := ABounds.Bottom - 1 - Tall;
  end;
  { what is too tall keeps its first line in sight }
  if Tall > ABounds.Height then
    Y := ABounds.Top;
  var Color := if AColor <> NoColor then AColor else Style.FontColor;
  var Shown := ColorOfSheet(Color, Colors.FontColor);
  var Clip := TRect.Intersect(ASpan, AClip);
  if Clip.IsEmpty then
    Exit;
  D2D.PushClip(Clip);
  try
    for var Line in Lines do
    begin
      if (Line <> '') and (Y + LineHeight > Clip.Top) and (Y < Clip.Bottom) then
      begin
        var Size := D2D.TextWidth(Line);
        var X := ABounds.Left + Pad + Indent;
        if Side = haRight then
          X := ABounds.Right - 1 - Pad - Indent - Size
        else if Side = haCenter then
          X := ABounds.Left + (ABounds.Width - 1 - Size) div 2;
        D2D.DrawTextRect(Rect(X, Y, X + Size + Scaled(20), Y + LineHeight), Line, taLeftJustify, Shown, 1.0, 0, True, Style.Underline,
          Style.Strike);
      end;
      Inc(Y, LineHeight);
    end;
  finally
    D2D.PopClip;
  end;
end;

procedure TSheetGrid.PaintBorders(ARow, ACol: Integer; const AArea: TSheetArea);
const
  Beyond: array[TSheetSide] of TSheetSide = (sdRight, sdBottom, sdLeft, sdTop);
begin
  var Style := FSheet.LookAt(ARow, ACol);
  var Bounds := Rect(ColX(ACol) - 1, RowY(ARow) - 1, ColX(ACol + 1) - 1, 0);
  Bounds.Bottom := Bounds.Top + RowPixels(ARow);
  if (Bounds.Width <= 0) or (Bounds.Height <= 0) then
    Exit;
  for var Side := sdLeft to sdBottom do
  begin
    var Border := Style.Borders[Side];
    if Border.Style = slNone then
      Continue;
    { inside a merged cell there are none }
    if ((Side = sdLeft) and (ACol > AArea.Left)) or ((Side = sdRight) and (ACol < AArea.Right)) or
      ((Side = sdTop) and (ARow > AArea.Top)) or ((Side = sdBottom) and (ARow < AArea.Bottom)) then
      Continue;
    { the cell beyond it may have another one at the same place }
    var Row := ARow;
    var Col := ACol;
    repeat
      case Side of
        sdLeft: Dec(Col);
        sdRight: Inc(Col);
        sdTop: Dec(Row);
      else
        Inc(Row);
      end;
    until (Row < 0) or (Col < 0) or (Row >= SheetRowLimit) or (Col >= Columns.Count) or
      ((RowPixels(Row) > 0) and (FLefts[Col + 1] > FLefts[Col]));
    if (Row >= 0) and (Col >= 0) and (Row < SheetRowLimit) and (Col < Columns.Count) and FSheet.HasLook(Row, Col) and
      not IsStronger(Border, FSheet.LookAt(Row, Col).Borders[Beyond[Side]]) then
      Continue;
    var Color := ColorOfSheet(Border.Color, Colors.FontColor);
    var Thick := Max(1, Scaled(1));
    var Widths := Thick * SheetLineWidth(Border.Style);
    var Before := (Widths - 1) div 2;
    var Line: TRect;
    case Side of
      sdLeft: Line := Rect(Bounds.Left - Before, Bounds.Top, Bounds.Left - Before + Widths, Bounds.Bottom + 1);
      sdRight: Line := Rect(Bounds.Right - Before, Bounds.Top, Bounds.Right - Before + Widths, Bounds.Bottom + 1);
      sdTop: Line := Rect(Bounds.Left, Bounds.Top - Before, Bounds.Right + 1, Bounds.Top - Before + Widths);
    else
      Line := Rect(Bounds.Left, Bounds.Bottom - Before, Bounds.Right + 1, Bounds.Bottom - Before + Widths);
    end;
    DrawSheetLine(D2D, Line, Border.Style, Color, Thick);
  end;
end;

{ the cells of the rows and columns that are to be seen in AClip }
procedure TSheetGrid.PaintPane(AFirstRow, ALastRow, AFirstCol, ALastCol: Integer; const AClip: TRect);
begin
  if AClip.IsEmpty or (ALastRow < AFirstRow) or (ALastCol < AFirstCol) then
    Exit;
  var HasLines := not FSheet.Layout.HidesGrid;
  D2D.PushClip(AClip);
  try
    D2D.FillRect(AClip, Colors.Background);
    var Merges: TArray<TSheetArea> := nil;
    var View := TSheetArea.Make(AFirstRow, AFirstCol, ALastRow, ALastCol);
    for var Merge in FSheet.Layout.Merges do
      if Merge.Meets(View) then
        Merges := Merges + [Merge];

    var Tops: TArray<Integer>;
    SetLength(Tops, ALastRow - AFirstRow + 2);
    Tops[0] := RowY(AFirstRow);
    for var I := AFirstRow to ALastRow do
      Tops[I - AFirstRow + 1] := Tops[I - AFirstRow] + RowPixels(I);

    { lines, then fills over them }
    if HasLines then
    begin
      for var I := 1 to High(Tops) do
        if Tops[I] > Tops[I - 1] then
          D2D.DrawHLine(AClip.Left, AClip.Right, Tops[I] - 1, Colors.GridLine);
      for var J := AFirstCol to ALastCol do
        if FLefts[J + 1] > FLefts[J] then
          D2D.DrawVLine(ColX(J + 1) - 1, AClip.Top, AClip.Bottom, Colors.GridLine);
    end;
    for var I := AFirstRow to ALastRow do
      for var J := AFirstCol to ALastCol do
      begin
        if not FSheet.HasLook(I, J) then
          Continue;
        var Fill := FSheet.LookAt(I, J).Fill;
        if (Fill <> NoColor) and (Tops[I - AFirstRow + 1] > Tops[I - AFirstRow]) and (FLefts[J + 1] > FLefts[J]) then
          D2D.FillRect(Rect(ColX(J) - 1, Tops[I - AFirstRow] - 1, ColX(J + 1), Tops[I - AFirstRow + 1]), ColorOfSheet(Fill, clWhite));
      end;

    for var Merge in Merges do
    begin
      var Bounds := Rect(ColX(Merge.Left) - 1, RowY(Merge.Top) - 1, ColX(Merge.Right + 1), RowY(Merge.Bottom) + RowPixels(Merge.Bottom));
      if (Merge.Left < FixedCols) and (Merge.Right >= FixedCols) and (AFirstCol >= FixedCols) then
        Bounds.Left := ColX(FixedCols) - (FLefts[FixedCols] - FLefts[Merge.Left]);
      var Fill := FSheet.LookAt(Merge.Top, Merge.Left).Fill;
      if HasLines and (Fill = NoColor) then
        D2D.FillRect(Bounds, Colors.GridLine);
      if HasLines and (Fill = NoColor) then
        Bounds := Rect(Bounds.Left + 1, Bounds.Top + 1, Bounds.Right - 1, Bounds.Bottom - 1);
      D2D.FillRect(Bounds, ColorOfSheet(Fill, Colors.Background));
    end;

    { texts; one that is too wide runs over the empty cells beside it, also from outside into the view }
    for var I := AFirstRow to ALastRow do
    begin
      var Top := Tops[I - AFirstRow];
      var Bottom := Tops[I - AFirstRow + 1];
      if (Bottom = Top) or (I >= FSheet.UsedRows) then
        Continue;
      var First := AFirstCol;
      while (First > 0) and (First > AFirstCol - 60) and FSheet.ValueAt(I, First)^.IsEmpty do
        Dec(First);
      var Last := ALastCol;
      while (Last < Min(FSheet.UsedCols, Columns.Count) - 1) and (Last < ALastCol + 60) and FSheet.ValueAt(I, Last)^.IsEmpty do
        Inc(Last);
      for var J := First to Min(Last, Columns.Count - 1) do
      begin
        var Value := FSheet.ValueAt(I, J);
        if Value^.IsEmpty or (FLefts[J + 1] = FLefts[J]) then
          Continue;
        if (Merges <> nil) and not FSheet.MergeAt(I, J).IsCell then
          Continue;
        var Color: Integer;
        var Text := FSheet.ShownText(I, J, Color);
        if Text = '' then
          Continue;
        var Bounds := Rect(ColX(J), Top, ColX(J + 1), Bottom);
        var Span := Rect(Bounds.Left, Bounds.Top, Bounds.Right - 1, Bounds.Bottom);
        var Style := FSheet.LookAt(I, J);
        if (Value^.Kind = svText) and not Style.Wrap and (Style.HAlign <> haJustify) then
        begin
          UseFont(Style);
          var Extra := D2D.TextWidth(Text) + Scaled(4) + Style.Indent * Scaled(9) - (Bounds.Width - 1);
          if Extra > 0 then
          begin
            var OnLeft := if Style.HAlign = haRight then Extra else (if Style.HAlign = haCenter then (Extra + 1) div 2 else 0);
            var OnRight := if Style.HAlign = haRight then 0 else (if Style.HAlign = haCenter then (Extra + 1) div 2 else Extra);
            var K := J + 1;
            while (OnRight > 0) and (K < Columns.Count) and FSheet.ValueAt(I, K)^.IsEmpty and FSheet.MergeAt(I, K).IsCell do
            begin
              Dec(OnRight, FLefts[K + 1] - FLefts[K]);
              { the line it crosses }
              if HasLines and (K > AFirstCol) and (FSheet.LookAt(I, K - 1).Fill = NoColor) and
                (FSheet.LookAt(I, K).Fill = NoColor) then
                D2D.FillRect(Rect(ColX(K) - 1, Top, ColX(K), Bottom - 1), Colors.Background);
              Span.Right := ColX(K + 1) - 1;
              Inc(K);
            end;
            K := J - 1;
            while (OnLeft > 0) and (K >= 0) and FSheet.ValueAt(I, K)^.IsEmpty and FSheet.MergeAt(I, K).IsCell do
            begin
              Dec(OnLeft, FLefts[K + 1] - FLefts[K]);
              if HasLines and (FSheet.LookAt(I, K).Fill = NoColor) and
                (FSheet.LookAt(I, K + 1).Fill = NoColor) then
                D2D.FillRect(Rect(ColX(K + 1) - 1, Top, ColX(K + 1), Bottom - 1), Colors.Background);
              Span.Left := ColX(K);
              Dec(K);
            end;
          end;
        end;
        PaintText(I, J, Bounds, Span, AClip, Text, Color);
      end;
    end;
    for var Merge in Merges do
    begin
      var Color: Integer;
      var Text := FSheet.ShownText(Merge.Top, Merge.Left, Color);
      if Text = '' then
        Continue;
      var Bounds := Rect(ColX(Merge.Left), RowY(Merge.Top), ColX(Merge.Right + 1), RowY(Merge.Bottom) + RowPixels(Merge.Bottom));
      PaintText(Merge.Top, Merge.Left, Bounds, Bounds, AClip, Text, Color);
    end;

    { borders lie on the lines, half in the neighbour }
    for var I := Max(0, AFirstRow - 1) to ALastRow + 1 do
      for var J := Max(0, AFirstCol - 1) to Min(ALastCol + 1, Columns.Count - 1) do
        if FSheet.HasLook(I, J) then
          PaintBorders(I, J, if Merges = nil then TSheetArea.Cell(I, J) else FSheet.MergeAt(I, J));
    PaintFilterButtons(AFirstRow, ALastRow, AFirstCol, ALastCol);
    PaintSelection(AClip);
  finally
    D2D.PopClip;
  end;
end;

procedure TSheetGrid.PaintOutline(const AArea: TSheetArea; AColor: TColor; AIsDashed: Boolean; AWidth: Integer);
begin
  var Right := Min(AArea.Right, Columns.Count - 1);
  var Bottom := Min(AArea.Bottom, RowCount - 1);
  var Bounds := Rect(ColX(AArea.Left) - 1, RowY(AArea.Top) - 1, ColX(Right + 1), RowY(Bottom) + RowPixels(Bottom));
  { what lies far outside would only cost time }
  Bounds := Rect(Max(Bounds.Left, -100), Max(Bounds.Top, -100), Min(Bounds.Right, ClientWidth + 100), Min(Bounds.Bottom, ClientHeight + 100));
  if (Bounds.Width <= 1) or (Bounds.Height <= 1) then
    Exit;
  if AIsDashed then
  begin
    D2D.DrawDashedRect(Bounds, AColor, Scaled(4), 1.0, AWidth);
    Exit;
  end;
  D2D.FillRect(Rect(Bounds.Left, Bounds.Top, Bounds.Right, Bounds.Top + AWidth), AColor);
  D2D.FillRect(Rect(Bounds.Left, Bounds.Bottom - AWidth, Bounds.Right, Bounds.Bottom), AColor);
  D2D.FillRect(Rect(Bounds.Left, Bounds.Top, Bounds.Left + AWidth, Bounds.Bottom), AColor);
  D2D.FillRect(Rect(Bounds.Right - AWidth, Bounds.Top, Bounds.Right, Bounds.Bottom), AColor);
end;

function TSheetGrid.HandleRect: TRect;
begin
  Result := TRect.Empty;
  if FIsReadOnly or (Length(FAreas) <> 1) or IsEditing or (FSheet = nil) then
    Exit;
  var Area := FAreas[0];
  if (Area.Bottom >= SheetRowLimit - 1) and (Area.Right >= SheetColLimit - 1) then
    Exit;
  { of whole rows or columns it is at their beginning }
  var X := if Area.Right >= SheetColLimit - 1 then IndicatorOffset else ColX(Area.Right + 1) - 1;
  var Y := if Area.Bottom >= SheetRowLimit - 1 then FixedRowsTop else RowY(Area.Bottom) + RowPixels(Area.Bottom) - 1;
  if (X < IndicatorOffset) or (Y < FixedRowsTop) then
    Exit;
  var Half := Scaled(3);
  Result := Rect(X - Half, Y - Half, X + Half + 1, Y + Half + 1);
end;

{ of what is selected: the grid's own would be too pale for a line }
function TSheetGrid.MarkColor: TColor;
begin
  Result := ThemeColorOr('accent', Colors.Selection);
end;

procedure TSheetGrid.PaintSelection(const AClip: TRect);
begin
  if (FSheet = nil) or (IsEditing and (FEditSheet <> FSheet)) then
    Exit;
  var Thick := Max(1, Scaled(1));
  var Active := FSheet.MergeAt(FActiveRow, FActiveCol);
  var ActiveRect := Rect(ColX(Active.Left), RowY(Active.Top), ColX(Active.Right + 1) - 1, RowY(Active.Bottom) + RowPixels(Active.Bottom) - 1);
  for var Area in FAreas do
  begin
    if (Length(FAreas) = 1) and (FSheet.MergeAt(Area.Top, Area.Left).Address = Area.Address) then
      Continue;
    var Right := Min(Area.Right, Columns.Count - 1);
    var Bottom := Min(Area.Bottom, RowCount - 1);
    var Bounds := TRect.Intersect(Rect(ColX(Area.Left), RowY(Area.Top), ColX(Right + 1) - 1, RowY(Bottom) + RowPixels(Bottom) - 1), AClip);
    if Bounds.IsEmpty then
      Continue;
    { all but the active cell }
    var Hole := TRect.Intersect(Bounds, ActiveRect);
    if Hole.IsEmpty or not Area.Contains(FActiveRow, FActiveCol) then
      D2D.FillRect(Bounds, MarkColor, 0.12)
    else
    begin
      D2D.FillRect(Rect(Bounds.Left, Bounds.Top, Bounds.Right, Hole.Top), MarkColor, 0.12);
      D2D.FillRect(Rect(Bounds.Left, Hole.Bottom, Bounds.Right, Bounds.Bottom), MarkColor, 0.12);
      D2D.FillRect(Rect(Bounds.Left, Hole.Top, Hole.Left, Hole.Bottom), MarkColor, 0.12);
      D2D.FillRect(Rect(Hole.Right, Hole.Top, Bounds.Right, Hole.Bottom), MarkColor, 0.12);
    end;
  end;
  if Length(FAreas) = 1 then
    PaintOutline(FAreas[0], MarkColor, False, Thick * 2)
  else
    PaintOutline(Active, MarkColor, False, Thick);
  if (FClip <> nil) and (FClip.Sheet = FSheet) then
    PaintOutline(FClip.Area, MarkColor, True, Thick * 2);
  if FDrag in [sdgFill, sdgMove] then
    PaintOutline(FDragTarget, Colors.HeaderFont, FDrag = sdgFill, Thick * 2);
  var Handle := HandleRect;
  if not Handle.IsEmpty then
  begin
    D2D.FillRect(Handle, Colors.Background);
    D2D.FillRect(Rect(Handle.Left + Thick, Handle.Top + Thick, Handle.Right - Thick, Handle.Bottom - Thick), MarkColor);
  end;
end;

{ the places a formula speaks of, while it is typed }
procedure TSheetGrid.PaintReferences;
begin
  if not IsEditing or not IsFormulaText then
    Exit;
  var Seen: TArray<string> := nil;
  var Text := Copy(ActiveInput.Text, 2, MaxInt);
  var Found: TArray<TSheetReference> := nil;
  MapReferences(Text,
    procedure(var AReference: TSheetReference)
    begin
      Found := Found + [AReference];
    end);
  for var Reference in Found do
  begin
    if Reference.IsLost then
      Continue;
    var Key := Reference.SheetName + '!' + Reference.Area.Address;
    var At := -1;
    for var I := 0 to High(Seen) do
      if SameText(Seen[I], Key) then
        At := I;
    if At < 0 then
    begin
      Seen := Seen + [Key];
      At := High(Seen);
    end;
    var Source := if Reference.SheetName = '' then FEditSheet else FBook.FindSheet(Reference.SheetName);
    if Source <> FSheet then
      Continue;
    var Color := ReferenceColors[At mod Length(ReferenceColors)];
    PaintOutline(Reference.Area, Color, False, Max(1, Scaled(1)) * 2);
  end;
end;

procedure TSheetGrid.PaintHeaders;
begin
  var Edge := IndicatorOffset;
  var Top := FixedRowsTop - Scaled(HeaderHeight);
  var Bottom := DataBottomEdge;
  var Right := GetDataRight;
  var Filters := FSheet.Filters;
  D2D.SetFont(Font.Name, Font.Size);
  D2D.PushClip(Rect(0, Top, Right, Bottom));
  try
    D2D.FillRect(Rect(0, Top, Right, FixedRowsTop), Colors.HeaderBg);
    D2D.FillRect(Rect(0, Top, Edge, Bottom), Colors.HeaderBg);

    for var Pane := 0 to 1 do
    begin
      var First := if Pane = 0 then 0 else Max(FixedCols, ColUnder(ColX(FixedCols) + ScrollLeft));
      var Last := if Pane = 0 then FixedCols - 1 else Columns.Count - 1;
      var Clip := if Pane = 0 then Rect(Edge, Top, ColX(0) + FLefts[FixedCols], FixedRowsTop)
        else Rect(Edge + FLefts[FixedCols], Top, Right, FixedRowsTop);
      if (Last < First) or Clip.IsEmpty then
        Continue;
      D2D.PushClip(Clip);
      for var J := First to Last do
      begin
        var X := ColX(J);
        if X > Right then
          Break;
        if FLefts[J + 1] = FLefts[J] then
          Continue;
        var IsIn := False;
        var IsWhole := False;
        for var Area in FAreas do
          if (J >= Area.Left) and (J <= Area.Right) then
          begin
            IsIn := True;
            IsWhole := IsWhole or (Area.RowCount >= SheetRowLimit);
          end;
        var Bounds := Rect(X, Top, ColX(J + 1), FixedRowsTop);
        if IsIn then
          D2D.FillRect(Bounds, MarkColor, if IsWhole then 0.4 else 0.14);
        D2D.DrawVLine(Bounds.Right - 1, Bounds.Top, Bounds.Bottom, Colors.HeaderLine);
        D2D.DrawTextRect(Bounds, ColumnName(J), taCenter, Colors.HeaderFont, 1.0, 0);
      end;
      D2D.PopClip;
    end;

    for var Pane := 0 to 1 do
    begin
      var First := if Pane = 0 then 0 else FirstScrollRow;
      var Last := if Pane = 0 then EffectiveFixedRows - 1 else RowCount - 1;
      if Last < First then
        Continue;
      var Y := RowY(First);
      for var I := First to Last do
      begin
        if Y >= Bottom then
          Break;
        var Tall := RowPixels(I);
        if Tall = 0 then
          Continue;
        var IsIn := False;
        var IsWhole := False;
        for var Area in FAreas do
          if (I >= Area.Top) and (I <= Area.Bottom) then
          begin
            IsIn := True;
            IsWhole := IsWhole or (Area.ColCount >= SheetColLimit);
          end;
        var Bounds := Rect(0, Y, Edge, Y + Tall);
        if IsIn then
          D2D.FillRect(Bounds, MarkColor, if IsWhole then 0.4 else 0.14);
        D2D.DrawHLine(0, Edge, Bounds.Bottom - 1, Colors.HeaderLine);
        var IsSifted := False;
        for var Filter in Filters do
          IsSifted := IsSifted or (Filter.IsOn and (I > Filter.Area.Top) and (I <= Filter.Area.Bottom));
        D2D.DrawTextRect(Bounds, IntToStr(I + 1), taCenter, if IsSifted then MarkColor else Colors.HeaderFont, 1.0, 0);
        Inc(Y, Tall);
      end;
    end;

    D2D.DrawHLine(0, Right, FixedRowsTop - 1, Colors.HeaderLine);
    D2D.DrawVLine(Edge - 1, Top, Bottom, Colors.HeaderLine);
    { the corner selects all }
    var Corner := Scaled(4);
    D2D.FillTriangle(Point(Edge - Corner, FixedRowsTop - Corner - Scaled(9)), Point(Edge - Corner, FixedRowsTop - Corner),
      Point(Edge - Corner - Scaled(9), FixedRowsTop - Corner), Colors.HeaderFont, 0.4);
  finally
    D2D.PopClip;
  end;
end;

function TSheetGrid.FilterButtonRect(ARow, ACol: Integer): TRect;
begin
  var Cell := Rect(ColX(ACol), RowY(ARow), ColX(ACol + 1) - 1, RowY(ARow) + RowPixels(ARow) - 1);
  var Size := Scaled(17);
  Result := Rect(Max(Cell.Left, Cell.Right - Size), Max(Cell.Top, Cell.Bottom - Size), Cell.Right, Cell.Bottom);
end;

procedure TSheetGrid.PaintFilterButtons(AFirstRow, ALastRow, AFirstCol, ALastCol: Integer);
begin
  for var Filter in FSheet.Filters do
  begin
    var Row := Filter.Area.Top;
    if (Row < AFirstRow) or (Row > ALastRow) or (RowPixels(Row) = 0) then
      Continue;
    for var J := Max(AFirstCol, Filter.Area.Left) to Min(ALastCol, Filter.Area.Right) do
    begin
      if not Filter.HasButton(J) or (FLefts[J + 1] = FLefts[J]) then
        Continue;
      var Button := FilterButtonRect(Row, J);
      if Button.IsEmpty then
        Continue;
      D2D.FillRect(Button, Colors.HeaderBg);
      D2D.DrawRect(Button, Colors.HeaderLine);
      var Middle := Button.CenterPoint;
      var Column: TFilterColumn;
      var IsSorted := Filter.SortedBy = J;
      if Filter.Find(J, Column) then
      begin
        { a funnel }
        if IsSorted then
          Inc(Middle.X, Scaled(2));
        D2D.FillPolygon([Point(Middle.X - Scaled(5), Middle.Y - Scaled(4)), Point(Middle.X + Scaled(5), Middle.Y - Scaled(4)),
          Point(Middle.X + Scaled(1), Middle.Y + Scaled(1)), Point(Middle.X + Scaled(1), Middle.Y + Scaled(5)),
          Point(Middle.X - Scaled(1), Middle.Y + Scaled(4)), Point(Middle.X - Scaled(1), Middle.Y + Scaled(1))], Colors.HeaderFont);
        Middle.X := Button.Left + Scaled(4);
      end
      else if not IsSorted then
        D2D.FillTriangle(Point(Middle.X - Scaled(4), Middle.Y - Scaled(2)), Point(Middle.X + Scaled(4), Middle.Y - Scaled(2)),
          Point(Middle.X, Middle.Y + Scaled(2)), Colors.HeaderFont);
      if IsSorted then
      begin
        { up when the smallest is first }
        var Way := if Filter.IsFalling then 1 else -1;
        var Tip := Middle.Y + Way * Scaled(5);
        D2D.DrawLine(Middle.X, Middle.Y - Way * Scaled(4), Middle.X, Tip, Colors.HeaderFont, 1.0, Max(1, Scaled(1)));
        D2D.FillTriangle(Point(Middle.X - Scaled(3), Tip - Way * Scaled(3)), Point(Middle.X + Scaled(3), Tip - Way * Scaled(3)),
          Point(Middle.X, Tip), Colors.HeaderFont);
      end;
    end;
  end;
end;

procedure TSheetGrid.DoPaintExtraBottom;
begin
  inherited;
  if (FSheet = nil) or (D2D = nil) or (Length(FLefts) <> Columns.Count + 1) then
    Exit;
  var Left := IndicatorOffset;
  var Right := GetDataRight;
  var Bottom := DataBottomEdge;
  var FixedX := Left + FLefts[Min(FixedCols, Columns.Count)];
  var FixedY := ContentTop;
  var FixedLast := EffectiveFixedRows - 1;

  var LastCol := Columns.Count - 1;
  var FirstCol := FixedCols;
  while (FirstCol < LastCol) and (ColX(FirstCol + 1) <= FixedX) do
    Inc(FirstCol);
  var SeenCol := FirstCol;
  while (SeenCol < LastCol) and (ColX(SeenCol + 1) < Right) do
    Inc(SeenCol);
  var FirstRow := FirstScrollRow;
  var SeenRow := FirstRow;
  var Y := FixedY + RowPixels(FirstRow);
  while (SeenRow < RowCount - 1) and (Y < Bottom) do
  begin
    Inc(SeenRow);
    Inc(Y, RowPixels(SeenRow));
  end;

  PaintPane(FirstRow, SeenRow, FirstCol, SeenCol, Rect(FixedX, FixedY, Right, Bottom));
  if FixedLast >= 0 then
    PaintPane(0, FixedLast, FirstCol, SeenCol, Rect(FixedX, FixedRowsTop, Right, FixedY));
  if FixedCols > 0 then
    PaintPane(FirstRow, SeenRow, 0, FixedCols - 1, Rect(Left, FixedY, FixedX, Bottom));
  if (FixedLast >= 0) and (FixedCols > 0) then
    PaintPane(0, FixedLast, 0, FixedCols - 1, Rect(Left, FixedRowsTop, FixedX, FixedY));

  if FixedLast >= 0 then
    D2D.DrawHLine(Left, Right, FixedY - 1, Colors.HeaderFont, 0.6);
  if FixedCols > 0 then
    D2D.DrawVLine(FixedX - 1, FixedRowsTop, Bottom, Colors.HeaderFont, 0.6);
  D2D.PushClip(Rect(Left, FixedRowsTop, Right, Bottom));
  try
    PaintReferences;
  finally
    D2D.PopClip;
  end;
  PaintHeaders;
end;

{ ---- selecting ---- }

{ the grid knows of the selection too: UI Automation reads it there }
procedure TSheetGrid.Mirror;
begin
  if FSheet = nil then
    Exit;
  FIsMirroring := True;
  try
    var Area := CurrentArea;
    if Row <> FActiveRow then
      Row := FActiveRow;
    if Col <> FActiveCol then
      Col := FActiveCol;
    SelectRange(Area.Left, Area.Top, Min(Area.Right, Columns.Count - 1), Min(Area.Bottom, RowCount - 1));
  finally
    FIsMirroring := False;
  end;
end;

procedure TSheetGrid.Selected;
begin
  Mirror;
  Invalidate;
  DoSelectionChanged;
  if Assigned(FOnSelect) then
    FOnSelect(Self);
end;

function TSheetGrid.CurrentArea: TSheetArea;
begin
  Result := FAreas[High(FAreas)];
end;

procedure TSheetGrid.SelectArea(const AArea: TSheetArea);
begin
  SelectArea(AArea, AArea.Top, AArea.Left);
end;

procedure TSheetGrid.SelectArea(const AArea: TSheetArea; AActiveRow, AActiveCol: Integer);
begin
  var Area := if FSheet = nil then AArea else FSheet.WidenedArea(AArea);
  FAreas := [Area];
  FActiveRow := AActiveRow;
  FActiveCol := AActiveCol;
  FEndRow := if AActiveRow = Area.Top then Area.Bottom else Area.Top;
  FEndCol := if AActiveCol = Area.Left then Area.Right else Area.Left;
  { whole rows and columns do not make the grid as large as they are }
  if Area.RowCount >= SheetRowLimit then
    FEndRow := AActiveRow;
  if Area.ColCount >= SheetColLimit then
    FEndCol := AActiveCol;
  NeedLines(Max(FEndRow, FActiveRow), Max(FEndCol, FActiveCol));
  Selected;
end;

procedure TSheetGrid.SelectAllCells;
begin
  SelectArea(TSheetArea.Make(0, 0, SheetRowLimit - 1, SheetColLimit - 1), FActiveRow, FActiveCol);
end;

procedure TSheetGrid.ShowCell(ARow, ACol: Integer);
begin
  if FSheet = nil then
    Exit;
  FIsMirroring := True;
  try
    MakeCellVisible(Min(ACol, Columns.Count - 1), Min(ARow, RowCount - 1));
    { MakeCellVisible does not count the frozen columns in }
    if (ACol >= FixedCols) and (FixedCols > 0) and (FLefts[ACol] - ScrollLeft < FLefts[FixedCols]) then
      ScrollLeft := Max(0, FLefts[ACol] - FLefts[FixedCols]);
  finally
    FIsMirroring := False;
  end;
  PlaceEditor;
  Invalidate;
end;

{ from the active cell, or the corner that moves when AIsExtending }
procedure TSheetGrid.StepTo(ARow, ACol: Integer; AIsExtending: Boolean);
begin
  ARow := EnsureRange(ARow, 0, SheetRowLimit - 1);
  ACol := EnsureRange(ACol, 0, SheetColLimit - 1);
  if AIsExtending then
  begin
    var Old := CurrentArea;
    FEndRow := ARow;
    FEndCol := ACol;
    var Area := TSheetArea.Make(Min(FActiveRow, ARow), Min(FActiveCol, ACol), Max(FActiveRow, ARow), Max(FActiveCol, ACol));
    { whole rows and columns stay whole }
    if Old.RowCount >= SheetRowLimit then
    begin
      Area.Top := 0;
      Area.Bottom := SheetRowLimit - 1;
    end;
    if Old.ColCount >= SheetColLimit then
    begin
      Area.Left := 0;
      Area.Right := SheetColLimit - 1;
    end;
    FAreas[High(FAreas)] := FSheet.WidenedArea(Area);
  end
  else
  begin
    var Merge := FSheet.MergeAt(ARow, ACol);
    FActiveRow := Merge.Top;
    FActiveCol := Merge.Left;
    FEndRow := ARow;
    FEndCol := ACol;
    FAreas := [Merge];
  end;
  NeedLines(ARow, ACol);
  Selected;
  ShowCell(ARow, ACol);
end;

function TSheetGrid.NextVisible(AAt, AStep: Integer; AIsRow: Boolean): Integer;
begin
  var Limit := if AIsRow then SheetRowLimit else SheetColLimit;
  Result := AAt + AStep;
  while (Result >= 0) and (Result < Limit) and (if AIsRow then FSheet.IsHiddenRow(Result) else FSheet.IsHiddenCol(Result)) do
    Inc(Result, AStep);
  if (Result < 0) or (Result >= Limit) then
    Result := AAt;
end;

function TSheetGrid.Neighbour(ARow, ACol: Integer; ADirection: TSheetDirection; ACount: Integer): TPoint;
begin
  Result := Point(ACol, ARow);
  for var I := 1 to ACount do
  begin
    { past the whole of a merged cell }
    var Merge := FSheet.MergeAt(Result.Y, Result.X);
    case ADirection of
      sgUp: Result.Y := NextVisible(Merge.Top, -1, True);
      sgDown: Result.Y := NextVisible(Merge.Bottom, 1, True);
      sgLeft: Result.X := NextVisible(Merge.Left, -1, False);
    else
      Result.X := NextVisible(Merge.Right, 1, False);
    end;
  end;
end;

{ Ctrl with an arrow: the end of the block, the beginning of the next one, or the end of the sheet }
function TSheetGrid.EdgeFrom(ARow, ACol: Integer; ADirection: TSheetDirection): TPoint;
begin
  var IsRow := ADirection in [sgUp, sgDown];
  var Step := if ADirection in [sgUp, sgLeft] then -1 else 1;
  var Last := if Step < 0 then 0 else (if IsRow then SheetRowLimit else SheetColLimit) - 1;
  var Used := if IsRow then FSheet.UsedRows else FSheet.UsedCols;

  var IsFull := function(AAt: Integer): Boolean
    begin
      Result := not (if IsRow then FSheet.ValueAt(AAt, ACol)^.IsEmpty else FSheet.ValueAt(ARow, AAt)^.IsEmpty);
    end;

  var At := if IsRow then ARow else ACol;
  if At <> Last then
  begin
    var Next := NextVisible(At, Step, IsRow);
    if IsFull(At) and IsFull(Next) then
    begin
      while (Next <> Last) and IsFull(Next + Step) do
        Inc(Next, Step);
      At := Next;
    end
    else
    begin
      while (Next <> Last) and not IsFull(Next) do
      begin
        Inc(Next, Step);
        { nothing more this way }
        if (Step > 0) and (Next >= Used) then
          Next := Last;
      end;
      At := Next;
    end;
  end;
  Result := if IsRow then Point(ACol, At) else Point(At, ARow);
end;

{ Enter and Tab: within a selection of several cells round and round, else one on }
procedure TSheetGrid.Walk(AForward, AByRow: Boolean);
begin
  var Count := Length(FAreas);
  if (Count = 1) and (FSheet.MergeAt(FActiveRow, FActiveCol).Address = FAreas[0].Address) then
  begin
    if AByRow then
    begin
      var Target := Neighbour(FActiveRow, FActiveCol, if AForward then sgDown else sgUp, 1);
      var Col := if AForward and (FTabCol >= 0) then FTabCol else Target.X;
      FTabCol := -1;
      StepTo(Target.Y, Col, False);
    end
    else
    begin
      var Back := if FTabCol >= 0 then FTabCol else FActiveCol;
      var Target := Neighbour(FActiveRow, FActiveCol, if AForward then sgRight else sgLeft, 1);
      StepTo(Target.Y, Target.X, False);
      FTabCol := Back;
    end;
    Exit;
  end;

  var At := High(FAreas);
  while (At > 0) and not FAreas[At].Contains(FActiveRow, FActiveCol) do
    Dec(At);
  var Row := FActiveRow;
  var Col := FActiveCol;
  var Step := if AForward then 1 else -1;
  for var Guard := 1 to 100000 do
  begin
    if AByRow then
      Inc(Row, Step)
    else
      Inc(Col, Step);
    var Area := FAreas[At];
    if AByRow and ((Row > Area.Bottom) or (Row < Area.Top)) then
    begin
      Row := if AForward then Area.Top else Area.Bottom;
      Inc(Col, Step);
    end
    else if not AByRow and ((Col > Area.Right) or (Col < Area.Left)) then
    begin
      Col := if AForward then Area.Left else Area.Right;
      Inc(Row, Step);
    end;
    if not Area.Contains(Row, Col) then
    begin
      At := (At + Step + Count) mod Count;
      Area := FAreas[At];
      Row := if AForward then Area.Top else Area.Bottom;
      Col := if AForward then Area.Left else Area.Right;
    end;
    var Merge := FSheet.MergeAt(Row, Col);
    if (Merge.Top = Row) and (Merge.Left = Col) and not FSheet.IsHiddenRow(Row) and not FSheet.IsHiddenCol(Col) then
      Break;
  end;
  FActiveRow := Row;
  FActiveCol := Col;
  NeedLines(Row, Col);
  Selected;
  ShowCell(Row, Col);
end;

function TSheetGrid.RegionAround(ARow, ACol: Integer): TSheetArea;
begin
  Result := FSheet.RegionAt(ARow, ACol);
end;

{ ---- commands ---- }

{ what the workbook refuses is said, not raised }
procedure TSheetGrid.Attempt(const AAction: TProc);
begin
  if (FSheet = nil) or FIsReadOnly then
    Exit;
  try
    AAction();
  except
    on E: ESpreadsheet do
      if Assigned(FOnProblem) then
        FOnProblem(Self, E.Message)
      else
        raise;
  end;
end;

function TSheetGrid.SeenAreas: TArray<TSheetArea>;
begin
  Result := nil;
  for var Area in FAreas do
    Result := Result + FSheet.SeenParts(Area);
end;

function TSheetGrid.LinedAreas: TArray<TSheetArea>;
begin
  if not FSheet.IsFiltered then
    Exit(FAreas);
  Result := nil;
  for var Area in FAreas do
  begin
    var Lined := Area;
    if Lined.RowCount = SheetRowLimit then
      Lined.Bottom := Max(0, FSheet.UsedRows - 1);
    Result := Result + FSheet.SeenParts(Lined);
  end;
end;

procedure TSheetGrid.ForgetClip;
begin
  if FClip = nil then
    Exit;
  FreeAndNil(FClip);
  Invalidate;
end;

procedure TSheetGrid.CopySelection(AIsCut: Boolean);
begin
  if FSheet = nil then
    Exit;
  if Length(FAreas) > 1 then
  begin
    if Assigned(FOnProblem) then
      FOnProblem(Self, SRes(@SSheetManyAreas));
    Exit;
  end;
  if AIsCut and FIsReadOnly then
    Exit;
  ForgetClip;
  FClip := FBook.CopyCells(FSheet, FAreas[0], AIsCut, not AIsCut);
  Clipboard.AsText := FClip.Text;
  FClipSequence := GetClipboardSequenceNumber;
  Invalidate;
end;

procedure TSheetGrid.PasteHere(AKind: TPasteKind);
begin
  Attempt(
    procedure
    begin
      var Area := CurrentArea;
      if (FClip <> nil) and (FClipSequence = GetClipboardSequenceNumber) then
      begin
        var IsCut := FClip.IsCut;
        Area := FBook.Paste(FClip, FSheet, Area, AKind);
        if IsCut then
          ForgetClip;
      end
      else
      begin
        ForgetClip;
        var Text := Clipboard.AsText;
        if Text = '' then
          Exit;
        Area := FBook.PasteText(FSheet, Area.Top, Area.Left, Text);
      end;
      SelectArea(Area);
    end);
end;

procedure TSheetGrid.ClearSelected;
begin
  Attempt(
    procedure
    begin
      FBook.BeginChange;
      try
        for var Area in SeenAreas do
          FBook.ClearContents(FSheet, Area);
      finally
        FBook.EndChange;
      end;
      ForgetClip;
    end);
end;

procedure TSheetGrid.StyleSelected(const AChange: TStyleChange);
begin
  var Change := AChange;
  Attempt(
    procedure
    begin
      FBook.BeginChange;
      try
        for var Area in FAreas do
          FBook.ChangeSeenStyle(FSheet, Area, Change);
      finally
        FBook.EndChange;
      end;
    end);
end;

procedure TSheetGrid.BorderSelected(APlace: TBorderPlace; ABorder: TSheetBorderStyle);
begin
  var Place := APlace;
  var Border := ABorder;
  Attempt(
    procedure
    begin
      FBook.BeginChange;
      try
        for var Area in LinedAreas do
          FBook.SetBorders(FSheet, Area, Place, Border);
      finally
        FBook.EndChange;
      end;
    end);
end;

procedure TSheetGrid.EdgeSelected(AEdge: TSheetEdge; const ALine: TSheetBorder);
begin
  var Edge := AEdge;
  var Line := ALine;
  Attempt(
    procedure
    begin
      for var Area in LinedAreas do
        FBook.SetEdge(FSheet, Area, Edge, Line);
    end);
end;

procedure TSheetGrid.ToggleMerge(ACenters: Boolean);
begin
  var IsCentered := ACenters;
  Attempt(
    procedure
    begin
      var Area := CurrentArea;
      var IsMerged := False;
      for var Merge in FSheet.Layout.Merges do
        IsMerged := IsMerged or Merge.Meets(Area);
      FBook.BeginChange;
      try
        if IsMerged then
          FBook.Unmerge(FSheet, Area)
        else if not Area.IsCell then
        begin
          FBook.Merge(FSheet, Area);
          if IsCentered then
            FBook.ChangeStyle(FSheet, Area,
              procedure(var AStyle: TSheetStyle)
              begin
                AStyle.HAlign := haCenter;
              end);
        end;
      finally
        FBook.EndChange;
      end;
      SelectArea(Area);
    end);
end;

procedure TSheetGrid.InsertCells(AIsRows: Boolean);
begin
  var IsRows := AIsRows;
  Attempt(
    procedure
    begin
      var Area := CurrentArea;
      if IsRows then
        FBook.InsertRows(FSheet, Area.Top, Area.RowCount)
      else
        FBook.InsertCols(FSheet, Area.Left, Area.ColCount);
      ForgetClip;
    end);
end;

procedure TSheetGrid.DeleteCells(AIsRows: Boolean);
begin
  var IsRows := AIsRows;
  Attempt(
    procedure
    begin
      var Area := CurrentArea;
      if IsRows then
      begin
        var Parts := FSheet.SeenParts(Area);
        FBook.BeginChange;
        try
          for var I := High(Parts) downto 0 do
            FBook.DeleteRows(FSheet, Parts[I].Top, Parts[I].RowCount);
        finally
          FBook.EndChange;
        end;
      end
      else
        FBook.DeleteCols(FSheet, Area.Left, Area.ColCount);
      ForgetClip;
      Selected;
    end);
end;

procedure TSheetGrid.InsertRowsHere;
begin
  InsertCells(True);
end;

procedure TSheetGrid.InsertColsHere;
begin
  InsertCells(False);
end;

procedure TSheetGrid.DeleteRowsHere;
begin
  DeleteCells(True);
end;

procedure TSheetGrid.DeleteColsHere;
begin
  DeleteCells(False);
end;

procedure TSheetGrid.HideHere(AIsRows, AIsHidden: Boolean);
begin
  var IsRows := AIsRows;
  var IsHidden := AIsHidden;
  Attempt(
    procedure
    begin
      var Area := CurrentArea;
      if IsRows then
        FBook.HideRows(FSheet, Area.Top, Area.Bottom, IsHidden)
      else
        FBook.HideCols(FSheet, Area.Left, Area.Right, IsHidden);
    end);
end;

procedure TSheetGrid.FitRows;
begin
  Attempt(
    procedure
    begin
      var Area := CurrentArea;
      FBook.SetRowHeight(FSheet, Area.Top, Min(Area.Bottom, Max(Area.Top, FSheet.UsedRows)), 0);
    end);
end;

procedure TSheetGrid.FitCols;
begin
  Attempt(
    procedure
    begin
      if D2D = nil then
        Exit;
      FBook.BeginChange;
      try
        for var Area in FAreas do
          for var J := Area.Left to Min(Area.Right, FSheet.UsedCols - 1) do
          begin
            var Wide := 0;
            for var I := Area.Top to Min(Area.Bottom, FSheet.UsedRows - 1) do
            begin
              var Text := FSheet.ShownText(I, J);
              if (Text = '') or not FSheet.MergeAt(I, J).IsCell then
                Continue;
              var Style := FSheet.LookAt(I, J);
              UseFont(Style);
              for var Line in WrappedLines(Text, MaxInt, Style.Wrap) do
                Wide := Max(Wide, Ceil(D2D.TextWidth(Line) * 9600 / FZoom / CurrentPPI) + Style.Indent * 9);
            end;
            if Wide > 0 then
              FBook.SetColWidth(FSheet, J, J, Min(1790, Wide + 7));
          end;
      finally
        FBook.EndChange;
      end;
    end);
end;

{ Ctrl+D and Ctrl+R: the first row or column of the selection over the rest, or the neighbour over a single one }
procedure TSheetGrid.FillHere(ADirection: TSheetDirection);
begin
  var IsDown := ADirection = sgDown;
  Attempt(
    procedure
    begin
      var Area := CurrentArea;
      if IsDown and (Area.RowCount = 1) and (Area.Top > 0) then
        repeat
          Dec(Area.Top);
        until (Area.Top = 0) or not FSheet.IsFiltered or not FSheet.IsHiddenRow(Area.Top)
      else if not IsDown and (Area.ColCount = 1) and (Area.Left > 0) then
        Dec(Area.Left);
      if IsDown then
        Area.Top := FSheet.SeenParts(Area)[0].Top;
      var Source := Area;
      if IsDown then
        Source.Bottom := Source.Top
      else
        Source.Right := Source.Left;
      if Source.Address = Area.Address then
        Exit;
      { copied, not gone on with }
      if IsDown then
        Inc(Area.Top)
      else
        Inc(Area.Left);
      var Clip := autofree FBook.CopyCells(FSheet, Source);
      FBook.BeginChange;
      try
        for var Part in FSheet.SeenParts(Area) do
          if IsDown then
            FBook.Paste(Clip, FSheet, Part)
          else
          begin
            var Beside := autofree FBook.CopyCells(FSheet, TSheetArea.Make(Part.Top, Source.Left, Part.Bottom, Source.Left));
            FBook.Paste(Beside, FSheet, Part);
          end;
      finally
        FBook.EndChange;
      end;
    end);
end;

{ pulled with the mouse over rows a filter hides: what is seen is copied to what is seen, nothing is gone on with }
procedure TSheetGrid.FillSeen(const ASource, ATarget: TSheetArea; AIsOther: Boolean);
begin
  if (ATarget.Top = ASource.Top) and (ATarget.Bottom = ASource.Bottom) then
  begin
    for var Part in FSheet.SeenParts(ATarget) do
      FBook.Fill(FSheet, TSheetArea.Make(Part.Top, ASource.Left, Part.Bottom, ASource.Right), Part, AIsOther);
    Exit;
  end;
  var Rows: TArray<Integer> := nil;
  for var Part in FSheet.SeenParts(ASource) do
    for var I := Part.Top to Part.Bottom do
      Rows := Rows + [I];
  if Rows = nil then
    Exit;
  var Clips := autofree TObjectList<TSheetClip>.Create;
  for var Row in Rows do
    Clips.Add(FBook.CopyCells(FSheet, TSheetArea.Make(Row, ASource.Left, Row, ASource.Right)));
  var IsDown := ATarget.Bottom > ASource.Bottom;
  var At := if IsDown then 0 else High(Rows);
  var Row := if IsDown then ASource.Bottom + 1 else ASource.Top - 1;
  while (Row >= ATarget.Top) and (Row <= ATarget.Bottom) do
  begin
    if not FSheet.IsHiddenRow(Row) then
    begin
      FBook.Paste(Clips[At], FSheet, TSheetArea.Make(Row, ATarget.Left, Row, ATarget.Right));
      At := if IsDown then (At + 1) mod Length(Rows) else (At + High(Rows)) mod Length(Rows);
    end;
    Inc(Row, if IsDown then 1 else -1);
  end;
end;

{ ---- tables ---- }

function TSheetGrid.TableHere: Integer;
begin
  Result := -1;
  if FSheet <> nil then
    for var I := 0 to High(FSheet.Layout.Tables) do
      if FSheet.Layout.Tables[I].Area.Contains(FActiveRow, FActiveCol) then
        Result := I;
end;

function TSheetGrid.AreaForTable: TSheetArea;
begin
  Result := CurrentArea;
  if FSheet.MergeAt(Result.Top, Result.Left).Address = Result.Address then
    Result := RegionAround(FActiveRow, FActiveCol);
  if Result.RowCount = SheetRowLimit then
    Result.Bottom := Max(Result.Top, FSheet.UsedRows - 1);
  if Result.ColCount = SheetColLimit then
    Result.Right := Max(Result.Left, FSheet.UsedCols - 1);
end;

function TSheetGrid.MakeTable(const AArea: TSheetArea; AHasHeader: Boolean): Boolean;
begin
  var Area := AArea;
  var HasHeader := AHasHeader;
  var IsMade := False;
  Attempt(
    procedure
    begin
      FBook.AddTable(FSheet, Area, '', False, HasHeader);
      IsMade := True;
      ForgetClip;
      SelectArea(FSheet.Layout.Tables[High(FSheet.Layout.Tables)].Area);
    end);
  Result := IsMade;
end;

procedure TSheetGrid.ToggleTotals;
begin
  Attempt(
    procedure
    begin
      var Table := TableHere;
      if Table < 0 then
        Exit;
      var Area := FSheet.Layout.Tables[Table].Area;
      var IsShown := FSheet.Layout.Tables[Table].HasTotals;
      FBook.ShowTotals(FSheet, Table, not IsShown);
      ForgetClip;
      { the row the cell was in is gone }
      if IsShown and (FActiveRow = Area.Bottom) then
        SelectArea(TSheetArea.Cell(FActiveRow - 1, FActiveCol));
    end);
end;

procedure TSheetGrid.ConvertTableToRange;
begin
  Attempt(
    procedure
    begin
      var Table := TableHere;
      if Table < 0 then
        Exit;
      FBook.ConvertToRange(FSheet, Table);
      ForgetClip;
    end);
end;

{ ---- filters ---- }

function TSheetGrid.FilterHere(out AFilter: TSheetFilter): Boolean;
begin
  AFilter := Default(TSheetFilter);
  if FSheet = nil then
    Exit(False);
  var Table := TableHere;
  for var Filter in FSheet.Filters do
    if Filter.Table = Table then
    begin
      AFilter := Filter;
      Exit(True);
    end;
  Result := False;
end;

procedure TSheetGrid.ToggleFilter;
begin
  Attempt(
    procedure
    begin
      var Filter: TSheetFilter;
      if FilterHere(Filter) then
        FBook.DeleteFilter(FSheet, Filter.Table)
      else
        FBook.AddFilter(FSheet, if CurrentArea.Contains(FActiveRow, FActiveCol) then CurrentArea
          else TSheetArea.Cell(FActiveRow, FActiveCol));
    end);
end;

procedure TSheetGrid.ClearFilterHere;
begin
  Attempt(
    procedure
    begin
      var Filter: TSheetFilter;
      if FilterHere(Filter) then
        FBook.ClearFilter(FSheet, Filter.Table);
    end);
end;

procedure TSheetGrid.ApplyFilterHere;
begin
  Attempt(
    procedure
    begin
      var Filter: TSheetFilter;
      if FilterHere(Filter) then
        FBook.ApplyFilter(FSheet, Filter.Table);
    end);
end;

function TSheetGrid.OpenFilter: Boolean;
begin
  var Filter: TSheetFilter;
  Result := (FSheet <> nil) and not FIsReadOnly and FSheet.FilterAt(FActiveRow, FActiveCol, Filter);
  if Result then
  begin
    ShowCell(FActiveRow, FActiveCol);
    ChooseFilter(Filter, FActiveRow, FActiveCol);
  end;
end;

procedure TSheetGrid.ChooseCondition(const ASubject: TSheetFilterSubject; ATable: Integer; const ASpot: TPoint);
begin
  var Table := ATable;
  { its window can stay a while behind the choice }
  if FFilterMenu = nil then
    FFilterMenu := TPopupMenu.Create(Self);
  FillFilterMenu(FFilterMenu, ASubject,
    procedure(const AColumn: TFilterColumn)
    begin
      var Column := AColumn;
      Attempt(
        procedure
        begin
          FBook.SetFilterColumn(FSheet, Table, Column);
        end);
    end);
  if Assigned(FilterMenuDriver) then
    FilterMenuDriver(FFilterMenu)
  else
    FFilterMenu.Popup(ASpot.X, ASpot.Y);
end;

procedure TSheetGrid.ChooseFilter(const AFilter: TSheetFilter; ARow, ACol: Integer);
begin
  if FIsChoosing then
    Exit;
  FIsChoosing := True;
  try
    var Table := AFilter.Table;
    var First := AFilter.Area.Left;
    var Items := FBook.FilterItems(FSheet, Table, ACol);
    { a date goes by what it is: two can look the same }
    var Keys: TArray<string> := nil;
    var Hidden: TArray<string> := nil;
    var Places: TArray<TFilterPlace> := nil;
    SetLength(Keys, Length(Items));
    SetLength(Places, Length(Items));
    var Subject := Default(TSheetFilterSubject);
    Subject.Current.Col := ACol - First;
    for var Column in AFilter.Columns do
      if Column.Col = ACol - First then
        Subject.Current := Column;
    var DateCount := 0;
    var HasTime := False;
    for var Item in Items do
      if Item.IsDate then
      begin
        Inc(DateCount);
        HasTime := HasTime or (Round(Frac(Item.Value.Number) * 86400) mod 86400 <> 0);
      end;
    var Numbers := 0;
    var Dates := 0;
    var Letters := 0;
    for var I := 0 to High(Items) do
    begin
      Keys[I] := Items[I].Text;
      if Items[I].Text <> '' then
        Subject.Values := Subject.Values + [Items[I].Text];
      if Items[I].IsDate then
      begin
        Keys[I] := #1 + IntToStr(Round(Items[I].Value.Number * 86400));
        var Names := FilterDateNames(FilterDateOf(Items[I].Value.Number), HasTime);
        Places[I].Branches := Copy(Names, 0, High(Names));
        Places[I].Caption := Names[High(Names)];
        Places[I].SearchText := Items[I].Text;
      end;
      if not Items[I].IsSeen then
        Hidden := Hidden + [Keys[I]];
      if Items[I].IsDate then
        Inc(Dates)
      else if Items[I].Value.IsNumber then
        Inc(Numbers)
      else if Items[I].Text <> '' then
        Inc(Letters);
    end;

    Subject.Kind := if (Dates > 0) and (Dates >= Max(Numbers, Letters)) then colDates
      else (if (Numbers > 0) and (Numbers >= Letters) then colNumbers else colTexts);
    Subject.Heading := FilterHeading(FSheet.ShownText(AFilter.Area.Top, ACol), ColumnName(ACol));
    if Subject.Kind = colDates then
      for var I := AFilter.Area.Top + 1 to Min(AFilter.Area.Bottom, FSheet.UsedRows - 1) do
      begin
        var Value := FSheet.ValueAt(I, ACol);
        if Value^.IsNumber and IsDateFormat(FSheet.Style[I, ACol].NumberFormat) then
        begin
          Subject.DateFormat := FSheet.Style[I, ACol].NumberFormat;
          Break;
        end;
      end;

    { done when the list is gone: the workbook may have something to say }
    var Choice := 0;
    var Chosen: TFilterColumn;
    var List := autofree TGridFilterPopup.Create;
    var UpNames: TArray<string> := [SRes(@SSheetSortTextUp), SRes(@SSheetSortNumberUp), SRes(@SSheetSortDateUp)];
    var DownNames: TArray<string> := [SRes(@SSheetSortTextDown), SRes(@SSheetSortNumberDown), SRes(@SSheetSortDateDown)];
    List.Content.Commands := [UpNames[Ord(Subject.Kind)], DownNames[Ord(Subject.Kind)], FilterMenuName(Subject.Kind)];
    List.Content.MenuCommand := 2;
    var Asked := autofree TPopupMenu.Create(nil);
    List.Content.IsMenuChecked := FillFilterMenu(Asked, Subject, nil);
    if DateCount > 0 then
      List.Content.Places := Places;
    List.Content.EmptyText := SRes(@SSheetNoFieldValue);
    List.Content.SearchChooses := True;
    List.OnCommand :=
      procedure(ACommand: Integer)
      begin
        Choice := ACommand + 1;
      end;
    var Button := FilterButtonRect(ARow, ACol);
    var Spot := ClientToScreen(Point(Button.Left, Button.Bottom));
    List.Show(ACol, Keys, Hidden, Spot.X, Spot.Y,
      procedure(AAt: Integer; const AExcluded: TArray<string>)
      begin
        Choice := 4;
        var Left := autofree TDictionary<string, Boolean>.Create;
        for var Key in AExcluded do
          Left.AddOrSetValue(Key, True);
        var IsChosen: TArray<Boolean> := nil;
        SetLength(IsChosen, Length(Keys));
        for var I := 0 to High(Keys) do
          IsChosen[I] := not Left.ContainsKey(Keys[I]);
        Chosen := ChosenFilter(ACol - First, Items, IsChosen);
      end,
      procedure(AAt: Integer)
      begin
        Choice := 4;
        Chosen := Default(TFilterColumn);
        Chosen.Col := ACol - First;
      end);
    if (Choice = 0) or (csDestroying in ComponentState) then
      Exit;
    if Choice = 3 then
    begin
      ChooseCondition(Subject, Table, Point(List.CommandSpot.X + List.Content.Width, List.CommandSpot.Y));
      Exit;
    end;
    Attempt(
      procedure
      begin
        if Choice = 4 then
          FBook.SetFilterColumn(FSheet, Table, Chosen)
        else
          FBook.SortFilter(FSheet, Table, ACol, Choice = 2);
      end);
  finally
    FIsChoosing := False;
  end;
end;

procedure TSheetGrid.SortHere(AIsFalling: Boolean);
begin
  var IsFalling := AIsFalling;
  Attempt(
    procedure
    begin
      var Area := CurrentArea;
      var IsOne := FSheet.MergeAt(Area.Top, Area.Left).Address = Area.Address;
      if IsOne then
        Area := RegionAround(FActiveRow, FActiveCol);
      Area.Bottom := Min(Area.Bottom, FSheet.UsedRows - 1);
      Area.Right := Min(Area.Right, FSheet.UsedCols - 1);
      if Area.Bottom <= Area.Top then
        Exit;
      { a first row of texts over numbers, or in bold, is a heading }
      var HasHeader := IsOne;
      if HasHeader then
      begin
        var IsDifferent := False;
        for var J := Area.Left to Area.Right do
        begin
          var Head := FSheet.ValueAt(Area.Top, J);
          HasHeader := HasHeader and (Head^.Kind in [svText, svEmpty]);
          IsDifferent := IsDifferent or (FSheet.ValueAt(Area.Top + 1, J)^.Kind = svNumber) or
            (FSheet.Style[Area.Top, J].Bold and not FSheet.Style[Area.Top + 1, J].Bold);
        end;
        HasHeader := HasHeader and IsDifferent;
      end;
      FBook.Sort(FSheet, Area, FActiveCol, IsFalling, HasHeader);
      SelectArea(Area, FActiveRow, FActiveCol);
    end);
end;

procedure TSheetGrid.AutoSum(const AFunction: string);
begin
  if (FSheet = nil) or FIsReadOnly or IsEditing then
    Exit;
  var IsNumber := function(ARow, ACol: Integer): Boolean
    begin
      Result := (ARow >= 0) and (ACol >= 0) and (FSheet.ValueAt(ARow, ACol)^.Kind = svNumber);
    end;
  { the sum of what a filter shows }
  var Start := '=' + (if SameText(AFunction, 'SUM') and FSheet.IsFiltered then 'SUBTOTAL(9,' else AFunction + '(');
  var Area := CurrentArea;
  if not FSheet.MergeAt(Area.Top, Area.Left).IsCell or not Area.IsCell then
  begin
    { below each column of the selection, or into its empty last row }
    Attempt(
      procedure
      begin
        FBook.BeginChange;
        try
          var Last := Min(Area.Bottom, Max(FSheet.UsedRows - 1, Area.Top));
          for var J := Area.Left to Min(Area.Right, Max(FSheet.UsedCols - 1, Area.Left)) do
          begin
            var HasRoom := FSheet.ValueAt(Last, J)^.IsEmpty and (Last > Area.Top);
            var Bottom := if HasRoom then Last - 1 else Last;
            FBook.TypeIn(FSheet, Bottom + 1, J, Start + TSheetArea.Make(Area.Top, J, Bottom, J).Address + ')');
          end;
        finally
          FBook.EndChange;
        end;
      end);
    Exit;
  end;
  { right below a table its last row comes, with the sum }
  if SameText(AFunction, 'SUM') then
    for var I := 0 to High(FSheet.Layout.Tables) do
    begin
      var Table := FSheet.Layout.Tables[I];
      if Table.HasTotals or (Table.Area.Bottom <> FActiveRow - 1) or (FActiveCol < Table.Area.Left) or (FActiveCol > Table.Area.Right) or
        not FSheet.ValueAt(FActiveRow, FActiveCol)^.IsEmpty then
        Continue;
      var At := I;
      Attempt(
        procedure
        begin
          FBook.SumBelowTable(FSheet, At, FActiveCol);
        end);
      Exit;
    end;
  { the numbers above come first, then those at the left; the formula is shown before it counts }
  var Text := Start + ')';
  var Row := FActiveRow - 1;
  while (Row >= 0) and FSheet.ValueAt(Row, FActiveCol)^.IsEmpty do
    Dec(Row);
  if IsNumber(Row, FActiveCol) then
  begin
    var First := Row;
    while IsNumber(First - 1, FActiveCol) do
      Dec(First);
    Text := Start + TSheetArea.Make(First, FActiveCol, FActiveRow - 1, FActiveCol).Address + ')';
  end
  else
  begin
    var Col := FActiveCol - 1;
    while (Col >= 0) and FSheet.ValueAt(FActiveRow, Col)^.IsEmpty do
      Dec(Col);
    if IsNumber(FActiveRow, Col) then
    begin
      var First := Col;
      while IsNumber(FActiveRow, First - 1) do
        Dec(First);
      Text := Start + TSheetArea.Make(FActiveRow, First, FActiveRow, FActiveCol - 1).Address + ')';
    end;
  end;
  OpenEditor(emEnter, Text, False);
  if FEditor <> nil then
    FEditor.SelStart := Length(Text) - 1;
end;

procedure TSheetGrid.FreezeHere;
begin
  Attempt(
    procedure
    begin
      if (FSheet.Layout.FrozenRows > 0) or (FSheet.Layout.FrozenCols > 0) then
        FBook.Freeze(FSheet, 0, 0)
      else
        FBook.Freeze(FSheet, FActiveRow, FActiveCol);
    end);
end;

{ ---- what the standard actions ask ---- }
function TSheetGrid.TakesGridCommands: Boolean;
begin
  Result := False;
end;

function TSheetGrid.CanCut: Boolean;
begin
  Result := CanCopy and not FIsReadOnly;
end;

function TSheetGrid.CanCopy: Boolean;
begin
  Result := FSheet <> nil;
end;

function TSheetGrid.CanPaste: Boolean;
begin
  Result := (FSheet <> nil) and not FIsReadOnly and
    (((FClip <> nil) and (FClipSequence = GetClipboardSequenceNumber)) or Clipboard.HasFormat(CF_UNICODETEXT));
end;

function TSheetGrid.CanDelete: Boolean;
begin
  Result := CanCut;
end;

function TSheetGrid.CanSelectAll: Boolean;
begin
  Result := FSheet <> nil;
end;

procedure TSheetGrid.EditCut;
begin
  if CanCut and EndEdit(True) then
    CopySelection(True);
end;

procedure TSheetGrid.EditCopy;
begin
  if CanCopy and EndEdit(True) then
    CopySelection;
end;

procedure TSheetGrid.EditPaste;
begin
  if EndEdit(True) then
    PasteHere;
end;

procedure TSheetGrid.EditDelete;
begin
  if EndEdit(True) then
    ClearSelected;
end;

procedure TSheetGrid.EditSelectAll;
begin
  if CanSelectAll and EndEdit(True) then
    SelectAllCells;
end;

function TSheetGrid.CanUndo: Boolean;
begin
  Result := (FBook <> nil) and FBook.CanUndo and not FIsReadOnly;
end;

function TSheetGrid.CanRedo: Boolean;
begin
  Result := (FBook <> nil) and FBook.CanRedo and not FIsReadOnly;
end;

procedure TSheetGrid.EditUndo;
begin
  if EndEdit(True) then
    UndoLast;
end;

procedure TSheetGrid.EditRedo;
begin
  if EndEdit(True) then
    RedoLast;
end;

function TSheetGrid.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := (AFormat = exXlsx) and (FBook <> nil);
end;

procedure TSheetGrid.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  if not CanExport(AFormat) or not EndEdit(True) then
    Exit;
  FBook.ActiveAt := FBook.IndexOf(FSheet);
  MeasureRows;
  SaveXlsx(FBook, AFileName);
end;

function TSheetGrid.CanView(ACommand: TViewCommand): Boolean;
begin
  case ACommand of
    vwZoomIn: Result := FZoom < 400;
    vwZoomOut: Result := FZoom > 10;
    vwZoomReset: Result := FZoom <> 100;
  else
    Result := False;
  end;
end;

procedure TSheetGrid.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwZoomIn: Zoom := (FZoom div 10 + 1) * 10;
    vwZoomOut: Zoom := ((FZoom + 9) div 10 - 1) * 10;
    vwZoomReset: Zoom := 100;
  end;
end;

function TSheetGrid.CanFormat(ACommand: TFormatCommand): Boolean;
begin
  Result := (FSheet <> nil) and not FIsReadOnly and
    (ACommand in [fmBold, fmItalic, fmUnderline, fmStrikeOut, fmAlignLeft, fmAlignCenter, fmAlignRight]);
end;

function TSheetGrid.HasFormat(ACommand: TFormatCommand): Boolean;
begin
  if FSheet = nil then
    Exit(False);
  var Style := FSheet.Style[FActiveRow, FActiveCol];
  case ACommand of
    fmBold: Result := Style.Bold;
    fmItalic: Result := Style.Italic;
    fmUnderline: Result := Style.Underline;
    fmStrikeOut: Result := Style.Strike;
    fmAlignLeft: Result := Style.HAlign = haLeft;
    fmAlignCenter: Result := Style.HAlign = haCenter;
    fmAlignRight: Result := Style.HAlign = haRight;
  else
    Result := False;
  end;
end;

procedure TSheetGrid.ExecuteFormat(ACommand: TFormatCommand);
begin
  if not CanFormat(ACommand) or not EndEdit(True) then
    Exit;
  var Command := ACommand;
  { once more takes it back }
  var IsOn := not HasFormat(ACommand);
  StyleSelected(
    procedure(var AStyle: TSheetStyle)
    begin
      case Command of
        fmBold: AStyle.Bold := IsOn;
        fmItalic: AStyle.Italic := IsOn;
        fmUnderline: AStyle.Underline := IsOn;
        fmStrikeOut: AStyle.Strike := IsOn;
        fmAlignLeft: AStyle.HAlign := if IsOn then haLeft else haGeneral;
        fmAlignCenter: AStyle.HAlign := if IsOn then haCenter else haGeneral;
        fmAlignRight: AStyle.HAlign := if IsOn then haRight else haGeneral;
      end;
    end);
end;

procedure TSheetGrid.UndoLast;
begin
  if (FBook = nil) or not FBook.CanUndo or FIsReadOnly then
    Exit;
  ForgetClip;
  FBook.Undo;
  var Place: TSheet;
  var Area: TSheetArea;
  if FBook.LastPlace(Place, Area) then
  begin
    ShowSheet(Place);
    { a filter or a size alone has no cells }
    if Area.Top < 0 then
      Exit;
    SelectArea(Area);
    ShowCell(Area.Top, Area.Left);
  end;
end;

procedure TSheetGrid.RedoLast;
begin
  if (FBook = nil) or not FBook.CanRedo or FIsReadOnly then
    Exit;
  ForgetClip;
  FBook.Redo;
  var Place: TSheet;
  var Area: TSheetArea;
  if FBook.LastPlace(Place, Area) then
  begin
    ShowSheet(Place);
    { a filter or a size alone has no cells }
    if Area.Top < 0 then
      Exit;
    SelectArea(Area);
    ShowCell(Area.Top, Area.Left);
  end;
end;

procedure TSheetGrid.ActivateCell(ASheet: TSheet; ARow, ACol: Integer);
begin
  if ASheet <> FSheet then
    ShowSheet(ASheet);
  if SearchedAreas <> nil then
    for var I := High(FAreas) downto 0 do
      if FAreas[I].Contains(ARow, ACol) then
      begin
        FActiveRow := ARow;
        FActiveCol := ACol;
        NeedLines(ARow, ACol);
        Selected;
        ShowCell(ARow, ACol);
        Exit;
      end;
  StepTo(ARow, ACol, False);
end;

function TSheetGrid.SearchedAreas: TArray<TSheetArea>;
begin
  Result := nil;
  if (Length(FAreas) > 1) or (FSheet.MergeAt(FActiveRow, FActiveCol).Address <> FAreas[0].Address) then
    Result := Copy(FAreas);
end;

function TSheetGrid.FindNext(const ASearch: TSheetSearch; AIsBack: Boolean): Boolean;
begin
  if (FSheet = nil) or not EndEdit(True) then
    Exit(False);
  var From: TSheetHit;
  From.Sheet := FSheet;
  From.Row := FActiveRow;
  From.Col := FActiveCol;
  var Hit: TSheetHit;
  Result := FindNextHit(FBook, ASearch, From, AIsBack, Hit);
  if Result then
    ActivateCell(Hit.Sheet, Hit.Row, Hit.Col);
end;

function TSheetGrid.ReplaceHere(const ASearch: TSheetSearch): Boolean;
begin
  if (FSheet = nil) or not EndEdit(True) then
    Exit(False);
  var Search := ASearch;
  var IsDone := False;
  Attempt(
    procedure
    begin
      var Hit: TSheetHit;
      Hit.Sheet := FSheet;
      Hit.Row := FActiveRow;
      Hit.Col := FActiveCol;
      IsDone := ReplaceInCell(FBook, Search, Hit);
    end);
  Result := IsDone;
end;

function TSheetGrid.ReplaceAll(const ASearch: TSheetSearch): Integer;
begin
  Result := 0;
  if (FSheet = nil) or FIsReadOnly or not EndEdit(True) then
    Exit;
  ForgetClip;
  var Problem: string;
  Result := ReplaceAllHits(FBook, ASearch, FSheet, Problem);
  if (Problem <> '') and Assigned(FOnProblem) then
    FOnProblem(Self, Problem);
end;

{ ---- the mouse ---- }

procedure TSheetGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  var IsOnBars := (X >= GetDataRight) or (Y >= DataBottomEdge);
  if (FSheet = nil) or IsOnBars or (csDesigning in ComponentState) then
  begin
    if IsEditing and IsOnBars then
      Exit;
    inherited;
    Exit;
  end;
  if Assigned(OnMouseDown) then
    OnMouseDown(Self, Button, Shift, X, Y);
  if Button = mbMiddle then
    Exit;

  var IsHead := Y < FixedRowsTop;
  var IsSide := X < IndicatorOffset;
  var Row := RowUnder(Y);
  var Col := ColUnder(X);
  FDragStart := Point(X, Y);
  FTabCol := -1;

  { a reference for the formula that is typed }
  if IsEditing and (Button = mbLeft) and CanPoint and not (IsHead and IsSide) then
  begin
    if IsHead then
      PutPoint(0, Col, SheetRowLimit - 1, Col)
    else if IsSide then
      PutPoint(Row, 0, Row, SheetColLimit - 1)
    else if (ssShift in Shift) and (FPointStart >= 0) then
      PutPoint(FPointRow, FPointCol, Row, Col)
    else
      PutPoint(Row, Col, Row, Col);
    if not IsHead and not IsSide then
    begin
      FDrag := sdgPoint;
      MouseCapture := True;
    end;
    Exit;
  end;
  if IsEditing and not EndEdit(True) then
    Exit;
  if CanFocus and not Focused then
    SetFocus;

  if Button = mbLeft then
  begin
    if IsHead and not IsSide then
    begin
      var Edge := ColEdgeAt(X);
      if (Edge >= 0) and not FIsReadOnly then
      begin
        FDrag := sdgColSize;
        FDragLine := Edge;
        FDragSize := FLefts[Edge + 1] - FLefts[Edge];
        MouseCapture := True;
        Exit;
      end;
    end;
    if IsSide and not IsHead then
    begin
      var Edge := RowEdgeAt(Y);
      if (Edge >= 0) and not FIsReadOnly then
      begin
        FDrag := sdgRowSize;
        FDragLine := Edge;
        FDragSize := RowPixels(Edge);
        MouseCapture := True;
        Exit;
      end;
    end;
    var Filter: TSheetFilter;
    if not IsHead and not IsSide and not FIsReadOnly and FSheet.FilterAt(Row, Col, Filter) and
      FilterButtonRect(Row, Col).Contains(Point(X, Y)) then
    begin
      ChooseFilter(Filter, Row, Col);
      Exit;
    end;
    var Knob := HandleRect;
    if not Knob.IsEmpty and Knob.Contains(Point(X, Y)) then
    begin
      FDrag := sdgFill;
      FDragTarget := FAreas[0];
      MouseCapture := True;
      Exit;
    end;
    if (Cursor = crSizeAll) and not IsHead and not IsSide then
    begin
      FDrag := sdgMove;
      FDragTarget := FAreas[0];
      FDragGrip := Point(EnsureRange(Col, FAreas[0].Left, FAreas[0].Right), EnsureRange(Row, FAreas[0].Top, FAreas[0].Bottom));
      MouseCapture := True;
      Exit;
    end;
  end;

  if IsHead and IsSide then
  begin
    SelectAllCells;
    Exit;
  end;
  var Area := TSheetArea.Cell(Row, Col);
  if IsHead then
    Area := TSheetArea.Make(0, Col, SheetRowLimit - 1, Col)
  else if IsSide then
    Area := TSheetArea.Make(Row, 0, Row, SheetColLimit - 1);

  if Button = mbRight then
  begin
    { inside the selection it stays }
    var IsInside := False;
    for var Item in FAreas do
      IsInside := IsInside or (Item.Contains(Area.Top, Area.Left) and Item.Contains(Area.Bottom, Area.Right));
    if not IsInside then
    begin
      SelectArea(Area, if IsHead then FirstScrollRow else Row, if IsSide then ColUnder(IndicatorOffset + 1) else Col);
      Update;
    end;
    if Assigned(FOnMenu) then
      FOnMenu(Self);
    Exit;
  end;

  FDrag := if IsHead then sdgCols else (if IsSide then sdgRows else sdgCells);
  MouseCapture := True;
  if (ssShift in Shift) and not (ssCtrl in Shift) then
  begin
    if IsHead or IsSide then
    begin
      var Old := CurrentArea;
      if IsHead then
        FAreas[High(FAreas)] := TSheetArea.Make(0, Min(FActiveCol, Col), SheetRowLimit - 1, Max(FActiveCol, Col))
      else
        FAreas[High(FAreas)] := TSheetArea.Make(Min(FActiveRow, Row), 0, Max(FActiveRow, Row), SheetColLimit - 1);
      if Old.Address <> CurrentArea.Address then
        Selected;
    end
    else
      DragTo(X, Y, Shift);
    Exit;
  end;
  var Merge := FSheet.WidenedArea(Area);
  FActiveRow := if IsHead then FirstScrollRow else Merge.Top;
  FActiveCol := if IsSide then Max(0, ColUnder(IndicatorOffset + 1)) else Merge.Left;
  FEndRow := if IsHead then FActiveRow else Row;
  FEndCol := if IsSide then FActiveCol else Col;
  if (ssCtrl in Shift) and (Length(FAreas) < 256) then
    FAreas := FAreas + [Merge]
  else
    FAreas := [Merge];
  Selected;
end;

procedure TSheetGrid.DragTo(AX, AY: Integer; AShift: TShiftState);
begin
  var Row := RowUnder(AY);
  var Col := ColUnder(AX);
  { over the edge it scrolls }
  var IsOut := (AY >= DataBottomEdge) or (AY < ContentTop) or (AX >= GetDataRight) or (AX < IndicatorOffset);
  if IsOut and (FDrag in [sdgCells, sdgRows, sdgCols, sdgFill, sdgMove, sdgPoint]) then
  begin
    if AY >= DataBottomEdge then
      Row := Min(SheetRowLimit - 1, Row + 1)
    else if (AY < FixedRowsTop) and (FDrag <> sdgCols) then
      Row := Max(0, FirstScrollRow - 1);
    if AX >= GetDataRight then
      Col := Min(SheetColLimit - 1, Col + 1)
    else if (AX < IndicatorOffset) and (FDrag <> sdgRows) then
      Col := Max(0, Col - 1);
    NeedLines(Row, Col);
    if not FDragTimer then
    begin
      FDragTimer := True;
      SetTimer(Handle, DragTimerId, 60, nil);
    end;
  end
  else if FDragTimer then
  begin
    FDragTimer := False;
    KillTimer(Handle, DragTimerId);
  end;

  case FDrag of
    sdgCells:
      if (Row <> FEndRow) or (Col <> FEndCol) then
        StepTo(Row, Col, True);
    sdgCols:
      begin
        FEndCol := Col;
        FAreas[High(FAreas)] := FSheet.WidenedArea(TSheetArea.Make(0, Min(FActiveCol, Col), SheetRowLimit - 1, Max(FActiveCol, Col)));
        Selected;
        if IsOut and (AX >= GetDataRight) then
          ShowCell(FirstScrollRow, Col);
      end;
    sdgRows:
      begin
        FEndRow := Row;
        FAreas[High(FAreas)] := FSheet.WidenedArea(TSheetArea.Make(Min(FActiveRow, Row), 0, Max(FActiveRow, Row), SheetColLimit - 1));
        Selected;
        if IsOut then
          ShowCell(Row, ColUnder(IndicatorOffset + 1));
      end;
    sdgPoint:
      PutPoint(FPointRow, FPointCol, Row, Col);
    sdgFill:
      begin
        var Source := FAreas[0];
        { the way it was pulled farthest }
        var Down := Max(0, Row - Source.Bottom);
        var Up := Max(0, Source.Top - Row);
        var Right := Max(0, Col - Source.Right);
        var Left := Max(0, Source.Left - Col);
        FDragTarget := Source;
        if Max(Down, Up) * 3 >= Max(Right, Left) then
        begin
          Inc(FDragTarget.Bottom, Down);
          Dec(FDragTarget.Top, Up);
        end
        else
        begin
          Inc(FDragTarget.Right, Right);
          Dec(FDragTarget.Left, Left);
        end;
        if IsOut then
          ShowCell(Row, Col);
        Invalidate;
      end;
    sdgMove:
      begin
        var Source := FAreas[0];
        var Top := EnsureRange(Source.Top + Row - FDragGrip.Y, 0, SheetRowLimit - Source.RowCount);
        var Left := EnsureRange(Source.Left + Col - FDragGrip.X, 0, SheetColLimit - Source.ColCount);
        FDragTarget := TSheetArea.Make(Top, Left, Top + Source.RowCount - 1, Left + Source.ColCount - 1);
        if IsOut then
          ShowCell(Row, Col);
        Invalidate;
      end;
    sdgColSize:
      Invalidate;
    sdgRowSize:
      Invalidate;
  end;
end;

procedure TSheetGrid.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  if FSheet = nil then
  begin
    inherited;
    Exit;
  end;
  if FDrag <> sdgNone then
  begin
    if Assigned(OnMouseMove) then
      OnMouseMove(Self, Shift, X, Y);
    case FDrag of
      sdgColSize:
        begin
          { seen at once, remembered when it is let go }
          var Wide := Max(0, FDragSize + X - FDragStart.X);
          var Column := Columns[FDragLine];
          Column.Visible := Wide > 0;
          Column.Width := Max(1, MulDiv(Wide, 96, CurrentPPI));
          for var I := FDragLine to Columns.Count - 1 do
            FLefts[I + 1] := FLefts[I] + (if Columns[I].Visible then MulDiv(Columns[I].Width, CurrentPPI, 96) else 0);
          Invalidate;
        end;
      sdgRowSize:
        Invalidate;
    else
      DragTo(X, Y, Shift);
    end;
    Exit;
  end;
  inherited;
  var IsOnBars := (X >= GetDataRight) or (Y >= DataBottomEdge);
  var Wanted := crDefault;
  if not IsOnBars and not FIsReadOnly and not IsEditing then
  begin
    var IsHead := Y < FixedRowsTop;
    var IsSide := X < IndicatorOffset;
    var Knob := HandleRect;
    var Filter: TSheetFilter;
    if IsHead and not IsSide then
      Wanted := if ColEdgeAt(X) >= 0 then crHSplit else crDefault
    else if IsSide and not IsHead then
      Wanted := if RowEdgeAt(Y) >= 0 then crVSplit else crDefault
    else if not IsHead and not IsSide and FSheet.FilterAt(RowUnder(Y), ColUnder(X), Filter) and
      FilterButtonRect(RowUnder(Y), ColUnder(X)).Contains(Point(X, Y)) then
      Wanted := crDefault
    else if not Knob.IsEmpty and Knob.Contains(Point(X, Y)) then
      Wanted := crCross
    else if not IsHead and (Length(FAreas) = 1) and (FAreas[0].RowCount < SheetRowLimit) and (FAreas[0].ColCount < SheetColLimit) then
    begin
      { on the edge of the selection it is to be moved }
      var Area := FAreas[0];
      var Outer := Rect(ColX(Area.Left), RowY(Area.Top), ColX(Area.Right + 1), RowY(Area.Bottom) + RowPixels(Area.Bottom));
      var Near := Scaled(2);
      var Inner := Rect(Outer.Left + Near, Outer.Top + Near, Outer.Right - Near, Outer.Bottom - Near);
      Outer.Inflate(Near, Near);
      if Outer.Contains(Point(X, Y)) and not Inner.Contains(Point(X, Y)) then
        Wanted := crSizeAll;
    end;
  end;
  if Cursor <> Wanted then
    Cursor := Wanted;
end;

procedure TSheetGrid.StopDrag;
begin
  FDrag := sdgNone;
  if FDragTimer then
  begin
    FDragTimer := False;
    KillTimer(Handle, DragTimerId);
  end;
  MouseCapture := False;
  Invalidate;
end;

procedure TSheetGrid.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FDrag = sdgNone then
  begin
    inherited;
    Exit;
  end;
  if Assigned(OnMouseUp) then
    OnMouseUp(Self, Button, Shift, X, Y);
  var Ended := FDrag;
  var Target := FDragTarget;
  var Source := FAreas[0];
  StopDrag;
  var IsCopy := ssCtrl in Shift;
  case Ended of
    sdgFill:
      if Target.Address <> Source.Address then
        Attempt(
          procedure
          begin
            FBook.BeginChange;
            try
              if Length(FSheet.SeenParts(Target)) > 1 then
                FillSeen(Source, Target, IsCopy)
              else
                FBook.Fill(FSheet, Source, Target, IsCopy);
            finally
              FBook.EndChange;
            end;
            SelectArea(Target);
          end);
    sdgMove:
      if Target.Address <> Source.Address then
        Attempt(
          procedure
          begin
            if IsCopy then
            begin
              var Clip := autofree FBook.CopyCells(FSheet, Source);
              FBook.Paste(Clip, FSheet, Target);
            end
            else
              FBook.MoveCells(FSheet, Source, FSheet, Target.Top, Target.Left);
            SelectArea(Target);
          end);
    sdgColSize:
      begin
        var Wide := Max(0, FDragSize + X - FDragStart.X);
        if X = FDragStart.X then
        begin
          BookChanged;
          Exit;
        end;
        var Size := Round(MulDiv(Wide, 96, CurrentPPI) * 100 / FZoom);
        var First := FDragLine;
        var Last := FDragLine;
        { all the whole columns that are selected with it }
        for var Area in FAreas do
          if (Area.RowCount >= SheetRowLimit) and (FDragLine >= Area.Left) and (FDragLine <= Area.Right) then
          begin
            First := Area.Left;
            Last := Area.Right;
          end;
        Attempt(
          procedure
          begin
            FBook.BeginChange;
            try
              if Size = 0 then
                FBook.HideCols(FSheet, First, Last)
              else
              begin
                FBook.HideCols(FSheet, First, Last, False);
                FBook.SetColWidth(FSheet, First, Last, Size);
              end;
            finally
              FBook.EndChange;
            end;
          end);
      end;
    sdgRowSize:
      if Y <> FDragStart.Y then
      begin
        var Size := Round(MulDiv(Max(0, FDragSize + Y - FDragStart.Y), 96, CurrentPPI) * 100 / FZoom);
        var First := FDragLine;
        var Last := FDragLine;
        for var Area in FAreas do
          if (Area.ColCount >= SheetColLimit) and (FDragLine >= Area.Top) and (FDragLine <= Area.Bottom) then
          begin
            First := Area.Top;
            Last := Min(Area.Bottom, Max(FSheet.UsedRows, FDragLine));
          end;
        Attempt(
          procedure
          begin
            FBook.BeginChange;
            try
              if Size = 0 then
                FBook.HideRows(FSheet, First, Last)
              else
              begin
                FBook.HideRows(FSheet, First, Last, False);
                FBook.SetRowHeight(FSheet, First, Last, Size);
              end;
            finally
              FBook.EndChange;
            end;
          end);
      end;
  end;
end;

procedure TSheetGrid.DblClick;
begin
  if FSheet = nil then
  begin
    inherited;
    Exit;
  end;
  var Spot := ScreenToClient(Mouse.CursorPos);
  if (Spot.X >= GetDataRight) or (Spot.Y >= DataBottomEdge) then
    Exit;
  StopDrag;
  if Assigned(OnDblClick) then
    OnDblClick(Self);
  if FIsReadOnly then
    Exit;
  if Spot.Y < FixedRowsTop then
  begin
    var Edge := ColEdgeAt(Spot.X);
    if (Edge < 0) or (Spot.X < IndicatorOffset) then
      Exit;
    { the width of what is in it }
    var IsIn := (CurrentArea.RowCount >= SheetRowLimit) and (Edge >= CurrentArea.Left) and (Edge <= CurrentArea.Right);
    var Old := FAreas;
    if not IsIn then
      FAreas := [TSheetArea.Make(0, Edge, SheetRowLimit - 1, Edge)];
    FitCols;
    FAreas := Old;
    Invalidate;
    Exit;
  end;
  if Spot.X < IndicatorOffset then
  begin
    var Edge := RowEdgeAt(Spot.Y);
    if Edge < 0 then
      Exit;
    var Line := Edge;
    Attempt(
      procedure
      begin
        FBook.SetRowHeight(FSheet, Line, Line, 0);
      end);
    Exit;
  end;
  var Knob := HandleRect;
  if not Knob.IsEmpty and Knob.Contains(Spot) then
  begin
    { down as far as the neighbour goes }
    var Source := FAreas[0];
    var Last := Source.Bottom;
    for var Beside in TArray<Integer>([Source.Left - 1, Source.Right + 1]) do
      if (Last = Source.Bottom) and (Beside >= 0) and not FSheet.ValueAt(Source.Bottom, Beside)^.IsEmpty then
        while not FSheet.ValueAt(Last + 1, Beside)^.IsEmpty do
          Inc(Last);
    if Last = Source.Bottom then
      Exit;
    var Target := TSheetArea.Make(Source.Top, Source.Left, Last, Source.Right);
    Attempt(
      procedure
      begin
        FBook.Fill(FSheet, Source, Target);
        SelectArea(Target);
      end);
    Exit;
  end;
  StartEdit;
end;

function TSheetGrid.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  if FSheet = nil then
    Exit(inherited DoMouseWheel(Shift, WheelDelta, MousePos));
  if ssCtrl in Shift then
  begin
    Zoom := (Zoom + (if WheelDelta > 0 then 10 else -10)) div 10 * 10;
    Exit(True);
  end;
  { the sheet goes on below what is in it }
  if (WheelDelta < 0) and (RowCount < SheetRowLimit) and (TopRow + VisibleRowCount + 10 >= RowCount) and not (ssShift in Shift) then
  begin
    var Old := TopRow;
    RowCount := Min(SheetRowLimit, RowCount + 100);
    TopRow := Old;
  end;
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  PlaceEditor;
end;

{ ---- the keys ---- }

procedure TSheetGrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if Assigned(OnKeyDown) then
    OnKeyDown(Self, Key, Shift);
  if (Key = 0) or (FSheet = nil) then
    Exit;
  var IsShift := ssShift in Shift;
  var IsCtrl := ssCtrl in Shift;
  var IsAlt := ssAlt in Shift;
  var Pressed := Key;
  if IsEditing then
  begin
    if InputKey(ActiveInput, Key, Shift) then
      Key := 0;
    Exit;
  end;
  var FromRow := if IsShift then FEndRow else FActiveRow;
  var FromCol := if IsShift then FEndCol else FActiveCol;
  if not (Pressed in [VK_TAB, VK_RETURN, VK_SHIFT, VK_CONTROL, VK_MENU]) then
    FTabCol := -1;

  if IsAlt then
  begin
    case Pressed of
      VK_NEXT, VK_PRIOR:
        begin
          { a screen to the side }
          var Wide := GetDataRight - IndicatorOffset;
          var Target := if Pressed = VK_NEXT then ColUnder(ColX(FromCol) + Wide) else ColUnder(Max(IndicatorOffset, ColX(FromCol) - Wide));
          if (Pressed = VK_NEXT) and (Target <= FromCol) then
            Target := FromCol + 10;
          StepTo(FromRow, Target, IsShift);
        end;
      VK_OEM_PLUS: AutoSum;
      VK_BACK: UndoLast;
      VK_DOWN:
        if not OpenFilter then
          Exit;
    else
      if Assigned(FOnSheetKey) then
        FOnSheetKey(Self, Key, Shift);
      Exit;
    end;
    Key := 0;
    Exit;
  end;

  case Pressed of
    VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT:
      begin
        var Way := if Pressed = VK_UP then sgUp else (if Pressed = VK_DOWN then sgDown else (if Pressed = VK_LEFT then sgLeft else sgRight));
        var Target := if IsCtrl then EdgeFrom(FromRow, FromCol, Way) else Neighbour(FromRow, FromCol, Way, 1);
        StepTo(Target.Y, Target.X, IsShift);
      end;
    VK_HOME:
      if IsCtrl then
        StepTo(FSheet.Layout.FrozenRows, FSheet.Layout.FrozenCols, IsShift)
      else
        StepTo(FromRow, FSheet.Layout.FrozenCols, IsShift);
    VK_END:
      if IsCtrl then
        StepTo(Max(0, FSheet.UsedRows - 1), Max(0, FSheet.UsedCols - 1), IsShift)
      else
        StepTo(FromRow, EdgeFrom(FromRow, FromCol, sgRight).X, IsShift);
    VK_PRIOR, VK_NEXT:
      if IsCtrl then
      begin
        if Assigned(FOnSheetKey) then
          FOnSheetKey(Self, Key, Shift);
      end
      else
      begin
        var Count := Max(1, VisibleRowCount);
        var Top := TopRow;
        var Way := if Pressed = VK_NEXT then 1 else -1;
        var Target := EnsureRange(FromRow + Way * Count, 0, SheetRowLimit - 1);
        NeedLines(Target + Count, FromCol);
        TopRow := Max(0, Top + Way * Count);
        StepTo(Target, FromCol, IsShift);
      end;
    VK_TAB:
      if not IsCtrl then
        Walk(not IsShift, False)
      else
        { Tab is the next cell; with Ctrl it leaves the sheet, as every grid }
        WindowControl.FocusNext(IsShift);
    VK_RETURN:
      if (FClip <> nil) and not IsCtrl then
      begin
        PasteHere;
        ForgetClip;
      end
      else
        Walk(not IsShift, True);
    VK_ESCAPE:
      ForgetClip;
    VK_DELETE:
      ClearSelected;
    VK_BACK:
      if IsCtrl then
        ShowCell(FActiveRow, FActiveCol)
      else if not FIsReadOnly then
        OpenEditor(emEnter, '', False);
    VK_F2:
      StartEdit;
    VK_F4:
      RedoLast;
    VK_F9:
      if FBook <> nil then
        FBook.Calculate;
    VK_SPACE:
      if IsCtrl and IsShift then
        SelectAllCells
      else if IsCtrl then
        SelectArea(TSheetArea.Make(0, CurrentArea.Left, SheetRowLimit - 1, CurrentArea.Right), FActiveRow, FActiveCol)
      else if IsShift then
        SelectArea(TSheetArea.Make(CurrentArea.Top, 0, CurrentArea.Bottom, SheetColLimit - 1), FActiveRow, FActiveCol)
      else
        Exit;
  else
    if not IsCtrl then
    begin
      if Assigned(FOnSheetKey) then
        FOnSheetKey(Self, Key, Shift);
      Exit;
    end;
    var IsRowWise := CurrentArea.ColCount >= SheetColLimit;
    var IsColWise := CurrentArea.RowCount >= SheetRowLimit;
    var Style := FSheet.Style[FActiveRow, FActiveCol];
    var IsOn := False;
    case Pressed of
      Ord('A'):
        begin
          var Region := RegionAround(FActiveRow, FActiveCol);
          if Region.IsCell or (Region.Address = CurrentArea.Address) then
            SelectAllCells
          else
            SelectArea(Region, FActiveRow, FActiveCol);
        end;
      Ord('C'), VK_INSERT: CopySelection;
      Ord('X'): CopySelection(True);
      Ord('V'): PasteHere(if IsShift then pkValues else pkAll);
      Ord('Z'):
        if IsShift then
          RedoLast
        else
          UndoLast;
      Ord('Y'): RedoLast;
      Ord('D'): FillHere(sgDown);
      Ord('R'): FillHere(sgRight);
      Ord('B'), Ord('2'):
        if (Pressed = Ord('2')) and IsShift then
          StyleSelected(
            procedure(var AStyle: TSheetStyle)
            begin
              AStyle.NumberFormat := 'h:mm AM/PM';
            end)
        else
        begin
          IsOn := not Style.Bold;
          StyleSelected(
            procedure(var AStyle: TSheetStyle)
            begin
              AStyle.Bold := IsOn;
            end);
        end;
      Ord('I'), Ord('U'), Ord('3'), Ord('4'), Ord('5'), Ord('1'), Ord('6'), VK_OEM_3:
        if IsShift and not (Pressed in [Ord('I'), Ord('U')]) then
        begin
          var Format := '';
          case Pressed of
            Ord('1'): Format := '#,##0.00';
            Ord('3'): Format := 'yyyy-mm-dd';
            Ord('4'): Format := '"₩"#,##0.00;[Red]-"₩"#,##0.00';
            Ord('5'): Format := '0%';
            Ord('6'): Format := '0.00E+00';
          else
            Format := 'General';
          end;
          StyleSelected(
            procedure(var AStyle: TSheetStyle)
            begin
              AStyle.NumberFormat := Format;
            end);
        end
        else if Pressed in [Ord('I'), Ord('3')] then
        begin
          IsOn := not Style.Italic;
          StyleSelected(
            procedure(var AStyle: TSheetStyle)
            begin
              AStyle.Italic := IsOn;
            end);
        end
        else if Pressed in [Ord('U'), Ord('4')] then
        begin
          IsOn := not Style.Underline;
          StyleSelected(
            procedure(var AStyle: TSheetStyle)
            begin
              AStyle.Underline := IsOn;
            end);
        end
        else if Pressed = Ord('5') then
        begin
          IsOn := not Style.Strike;
          StyleSelected(
            procedure(var AStyle: TSheetStyle)
            begin
              AStyle.Strike := IsOn;
            end);
        end
        else if Assigned(FOnSheetKey) then
        begin
          FOnSheetKey(Self, Key, Shift);
          Exit;
        end;
      Ord('7'):
        if IsShift then
          BorderSelected(bpOutline);
      Ord('9'): HideHere(True, not IsShift);
      Ord('0'): HideHere(False, not IsShift);
      Ord('8'):
        if IsShift then
          SelectArea(RegionAround(FActiveRow, FActiveCol), FActiveRow, FActiveCol);
      VK_OEM_MINUS, VK_SUBTRACT:
        if IsShift and (Pressed = VK_OEM_MINUS) then
          BorderSelected(bpNone)
        else if IsColWise then
          DeleteColsHere
        else
          DeleteRowsHere;
      VK_OEM_PLUS, VK_ADD:
        if IsColWise and not IsRowWise then
          InsertColsHere
        else
          InsertRowsHere;
      VK_OEM_1:
        { today, or the time }
        if not FIsReadOnly then
          OpenEditor(emEnter, if IsShift then FormatDateTime('hh:nn', Now) else FormatDateTime('yyyy-mm-dd', Date), False);
      VK_OEM_7:
        if not FIsReadOnly and (FActiveRow > 0) then
          OpenEditor(emEdit, if IsShift then FSheet.ShownText(FActiveRow - 1, FActiveCol) else FBook.EditText(FSheet, FActiveRow - 1, FActiveCol), False);
    else
      if Assigned(FOnSheetKey) then
        FOnSheetKey(Self, Key, Shift);
      Exit;
    end;
  end;
  Key := 0;
end;

procedure TSheetGrid.WndProc(var Message: TMessage);
begin
  case Message.Msg of
    WM_TIMER:
      if Message.WParam = DragTimerId then
      begin
        if FDrag <> sdgNone then
        begin
          var Spot := ScreenToClient(Mouse.CursorPos);
          DragTo(Spot.X, Spot.Y, []);
        end;
        Exit;
      end;
    WM_CHAR:
      if FSheet <> nil then
      begin
        if (Message.WParam >= 32) and (Message.WParam <> 127) and not FIsReadOnly then
        begin
          if not IsEditing then
            OpenEditor(emEnter, '', False);
          if IsEditing then
            SendMessage(ActiveInput.Handle, WM_CHAR, Message.WParam, Message.LParam);
        end;
        Message.Result := 0;
        Exit;
      end;
    WM_IME_STARTCOMPOSITION:
      if (FSheet <> nil) and not FIsReadOnly then
      begin
        if not IsEditing then
          OpenEditor(emEnter, '', False);
        if IsEditing then
        begin
          Message.Result := SendMessage(ActiveInput.Handle, Message.Msg, Message.WParam, Message.LParam);
          Exit;
        end;
      end;
    WM_CAPTURECHANGED:
      if (FDrag <> sdgNone) and (HWND(Message.LParam) <> Handle) and not FIsClosing then
      begin
        var Ended := FDrag;
        FDrag := sdgNone;
        if Ended = sdgColSize then
          BookChanged;
        Invalidate;
      end;
  end;
  inherited;
end;

{ ---- editing ---- }

function TSheetGrid.IsEditing: Boolean;
begin
  Result := FMode <> emNone;
end;

function TSheetGrid.ActiveInput: TSheetInput;
begin
  Result := if (FBar <> nil) and FBar.Focused then FBar else FEditor;
end;

procedure TSheetGrid.StartEdit(AIsInBar: Boolean);
begin
  if (FSheet = nil) or FIsReadOnly or IsEditing then
    Exit;
  OpenEditor(emEdit, FBook.EditText(FSheet, FActiveRow, FActiveCol), AIsInBar);
end;

procedure TSheetGrid.OpenEditor(AMode: TSheetEditMode; const AText: string; AFocusBar: Boolean);
begin
  if (FSheet = nil) or FIsReadOnly then
    Exit;
  if FEditor = nil then
  begin
    FEditor := TSheetInput.Create(Self);
    FEditor.Visible := False;
    FEditor.Parent := Self;
    { its text stands where that of the cell does }
    FEditor.ContentPadding.SetBounds(2, 1, 2, 1);
    FEditor.Grid := Self;
    FEditor.ScrollBars := ssNone;
    FEditor.Border.Visible := False;
  end;
  ForgetClip;
  FEditSheet := FSheet;
  FMode := AMode;
  FPointStart := -1;
  var Style := FSheet.Style[FActiveRow, FActiveCol];
  FEditor.ParentFont := False;
  FEditor.Font.Name := Style.FontName;
  FEditor.Font.Size := Max(6, Round(Style.FontSize * FZoom / 100));
  FEditor.Font.Style := [];
  if Style.Bold then
    FEditor.Font.Style := FEditor.Font.Style + [fsBold];
  if Style.Italic then
    FEditor.Font.Style := FEditor.Font.Style + [fsItalic];
  FIsFilling := True;
  try
    FEditor.SetWhole(AText);
    if FBar <> nil then
      FBar.SetWhole(AText);
  finally
    FIsFilling := False;
  end;
  ShowCell(FActiveRow, FActiveCol);
  PlaceEditor;
  FEditor.Visible := True;
  if AFocusBar and (FBar <> nil) then
  begin
    if not FBar.Focused then
      FBar.SetFocus;
  end
  else
    FEditor.SetFocus;
  Invalidate;
  if Assigned(FOnEditing) then
    FOnEditing(Self);
end;

{ over its cell, wider and taller as the text grows }
procedure TSheetGrid.PlaceEditor;
begin
  if not IsEditing or (FEditor = nil) or (FSheet = nil) or (Length(FLefts) = 0) then
    Exit;
  if FEditSheet <> FSheet then
  begin
    FEditor.Visible := False;
    Exit;
  end;
  var Merge := FSheet.MergeAt(FActiveRow, FActiveCol);
  var Bounds := Rect(ColX(Merge.Left), RowY(Merge.Top), ColX(Merge.Right + 1) - 1, RowY(Merge.Bottom) + RowPixels(Merge.Bottom) - 1);
  var Style := FSheet.LookAt(FActiveRow, FActiveCol);
  if D2D <> nil then
  begin
    UseFont(Style);
    var Lines := FEditor.Text.Split([#10]);
    var Wide := 0;
    for var Line in Lines do
      Wide := Max(Wide, D2D.TextWidth(Line));
    if not Style.Wrap then
      Bounds.Right := Max(Bounds.Right, Min(GetDataRight - 2, Bounds.Left + Wide + Scaled(12)));
    var Count := 0;
    for var Line in WrappedLines(FEditor.Text, Max(10, Bounds.Width - Scaled(12)), True) do
      Inc(Count);
    Bounds.Bottom := Max(Bounds.Bottom, Min(DataBottomEdge, Bounds.Top + Count * (D2D.TextHeight('Wg') + 2) + Scaled(4)));
  end;
  { a cell that has been scrolled away takes it along }
  FEditor.SetBounds(Bounds.Left + 1, Bounds.Top + 1, Max(8, Bounds.Width - 2), Max(8, Bounds.Height - 2));
  FEditor.Visible := True;
end;

procedure TSheetGrid.CloseEditor;
begin
  if not IsEditing then
    Exit;
  FIsClosing := True;
  try
    var HadFocus := ((FEditor <> nil) and FEditor.Focused) or ((FBar <> nil) and FBar.Focused);
    FMode := emNone;
    FPointStart := -1;
    if HadFocus and CanFocus then
      SetFocus;
    if FEditor <> nil then
      FEditor.Visible := False;
  finally
    FIsClosing := False;
  end;
  Invalidate;
  if Assigned(FOnEditing) then
    FOnEditing(Self);
end;

function TSheetGrid.TypeCell(const AText: string; AIsAlone: Boolean): Boolean;
begin
  Result := False;
  try
    Result := FBook.TypeIn(FEditSheet, FActiveRow, FActiveCol, AText);
    { a step of its own: undone, the formula stays where it was typed }
    if Result and AIsAlone then
      FBook.FillTableColumn(FEditSheet, FActiveRow, FActiveCol);
  except
    on E: ESpreadsheet do
    begin
      if Assigned(FOnProblem) then
        FOnProblem(Self, E.Message);
      Exit;
    end;
  end;
  if Assigned(FOnProblem) then
    if not Result then
      FOnProblem(Self, SRes(@SSheetWrongFormula))
    else if FBook.HasCircle and AText.StartsWith('=') then
      FOnProblem(Self, SRes(@SSheetCircle));
end;

function TSheetGrid.EndEdit(AIsKept: Boolean): Boolean;
begin
  Result := True;
  if not IsEditing or FIsClosing then
    Exit;
  if AIsKept then
  begin
    { a syllable still being composed is a part of it }
    ActiveInput.FinishEdit;
    var Text := StringReplace(ActiveInput.Text, #13#10, #10, [rfReplaceAll]);
    if Text <> StringReplace(FBook.EditText(FEditSheet, FActiveRow, FActiveCol), #13#10, #10, [rfReplaceAll]) then
    begin
      FIsClosing := True;
      try
        Result := TypeCell(Text);
      finally
        FIsClosing := False;
      end;
      if not Result then
      begin
        ActiveInput.SetFocus;
        Exit;
      end;
    end;
  end;
  var Home := FEditSheet;
  CloseEditor;
  if Home <> FSheet then
    ShowSheet(Home);
  Selected;
end;

function TSheetGrid.IsFormulaText: Boolean;
begin
  var Input := ActiveInput;
  Result := (Input <> nil) and Input.Text.StartsWith('=');
end;

{ a reference may stand where the caret is }
function TSheetGrid.CanPoint: Boolean;
begin
  Result := False;
  if not IsFormulaText then
    Exit;
  var Input := ActiveInput;
  var Text := Input.Text;
  var Caret := Input.SelStart;
  if (FPointStart >= 0) and (Caret = FPointStart + FPointSize) then
    Exit(True);
  if Caret < 1 then
    Exit;
  { not within a text in quotation marks }
  var Quotes := 0;
  for var I := 1 to Caret do
    if Text[I] = '"' then
      Inc(Quotes);
  if Odd(Quotes) then
    Exit;
  while (Caret > 0) and (Text[Caret] = ' ') do
    Dec(Caret);
  Result := (Caret > 0) and CharInSet(Text[Caret], ['=', '+', '-', '*', '/', '^', '&', '(', ',', '<', '>', ':', ';', '{']);
end;

procedure TSheetGrid.PutPoint(ARow, ACol, AEndRow, AEndCol: Integer);
begin
  FPointRow := ARow;
  FPointCol := ACol;
  FPointEndRow := AEndRow;
  FPointEndCol := AEndCol;
  var Area := TSheetArea.Make(Min(ARow, AEndRow), Min(ACol, AEndCol), Max(ARow, AEndRow), Max(ACol, AEndCol));
  var Name := '';
  if Area.RowCount >= SheetRowLimit then
    Name := ColumnName(Area.Left) + ':' + ColumnName(Area.Right)
  else if Area.ColCount >= SheetColLimit then
    Name := IntToStr(Area.Top + 1) + ':' + IntToStr(Area.Bottom + 1)
  else
  begin
    Area := FSheet.WidenedArea(Area);
    { a merged cell is spoken of by its first }
    Name := if FSheet.MergeAt(Area.Top, Area.Left).Address = Area.Address then CellName(Area.Top, Area.Left) else Area.Address;
  end;
  if FSheet <> FEditSheet then
    Name := QuotedSheet(FSheet.Name) + '!' + Name;
  var Input := ActiveInput;
  var Text := Input.Text;
  if FPointStart < 0 then
  begin
    FPointStart := Input.SelStart;
    FPointSize := Input.SelLength;
  end;
  var Whole := Copy(Text, 1, FPointStart) + Name + Copy(Text, FPointStart + FPointSize + 1, MaxInt);
  FPointSize := Length(Name);
  FIsFilling := True;
  try
    for var Other in TArray<TSheetInput>([FEditor, FBar]) do
      if Other <> nil then
      begin
        Other.Text := Whole;
        Other.SelStart := FPointStart + FPointSize;
      end;
  finally
    FIsFilling := False;
  end;
  if (AEndRow < SheetRowLimit - 1) and (AEndCol < SheetColLimit - 1) then
  begin
    NeedLines(AEndRow, AEndCol);
    ShowCell(AEndRow, AEndCol);
  end;
  PlaceEditor;
  if Input.CanFocus and not Input.Focused then
    Input.SetFocus;
  Invalidate;
  if Assigned(FOnEditing) then
    FOnEditing(Self);
end;

{ F4: A1, $A$1, A$1, $A1 and round again }
procedure TSheetGrid.CycleReference;
begin
  var Input := ActiveInput;
  if not IsFormulaText then
    Exit;
  var Text := Input.Text;
  var Caret := Input.SelStart;
  for var Token in FormulaTokens(Copy(Text, 2, MaxInt)) do
  begin
    if (Token.Kind <> tkReference) or (Caret < Token.Start) or (Caret > Token.Start + Token.Size) then
      Continue;
    var Old := Copy(Text, Token.Start + 1, Token.Size);
    var Mark := Old.LastIndexOf('!') + 1;
    var Parts := Copy(Old, Mark + 1, MaxInt).Split([':']);
    var IsColFixed := Parts[0].StartsWith('$');
    var IsRowFixed := Parts[0].LastIndexOf('$') > 0;
    var Turn := (if IsColFixed and IsRowFixed then 1 else (if IsRowFixed then 2 else (if IsColFixed then 3 else 0)));
    var Fresh := '';
    for var Part in Parts do
    begin
      var Plain := StringReplace(Part, '$', '', [rfReplaceAll]);
      var Digit := 1;
      while (Digit <= Length(Plain)) and not CharInSet(Plain[Digit], ['0'..'9']) do
        Inc(Digit);
      var ColPart := Copy(Plain, 1, Digit - 1);
      var RowPart := Copy(Plain, Digit, MaxInt);
      if (ColPart <> '') and (Turn in [0, 2]) then
        ColPart := '$' + ColPart;
      if (RowPart <> '') and (Turn in [0, 1]) then
        RowPart := '$' + RowPart;
      Fresh := Fresh + (if Fresh = '' then '' else ':') + ColPart + RowPart;
    end;
    Input.Text := Copy(Text, 1, Token.Start) + Copy(Old, 1, Mark) + Fresh + Copy(Text, Token.Start + Token.Size + 1, MaxInt);
    Input.SelStart := Token.Start + Mark + Length(Fresh);
    Exit;
  end;
end;

procedure TSheetGrid.InputChanged(AInput: TSheetInput);
begin
  if FIsFilling or not IsEditing then
    Exit;
  FPointStart := -1;
  var Other := if AInput = FBar then FEditor else FBar;
  if Other <> nil then
  begin
    FIsFilling := True;
    try
      Other.Text := AInput.Text;
    finally
      FIsFilling := False;
    end;
  end;
  PlaceEditor;
  Invalidate;
  if Assigned(FOnEditing) then
    FOnEditing(Self);
end;

procedure TSheetGrid.InputEntered(AInput: TSheetInput);
begin
  { a click into the formula bar begins to edit }
  if (AInput = FBar) and not IsEditing and not FIsClosing then
    StartEdit(True)
  else if IsEditing and (AInput = FBar) then
    FMode := emEdit;
end;

procedure TSheetGrid.InputLeft(AInput: TSheetInput);
begin
  if not IsEditing or FIsClosing or (csDestroying in ComponentState) then
    Exit;
  { where the focus goes is known a moment later }
  TThread.ForceQueue(nil, EndEditIfLeft);
end;

procedure TSheetGrid.EndEditIfLeft;
begin
  if IsEditing and not FIsClosing and not Focused and not FEditor.Focused and ((FBar = nil) or not FBar.Focused) and
    (GetForegroundWindow = GetAncestor(Handle, GA_ROOT)) and (FEditSheet = FSheet) then
    EndEdit(True);
end;

function TSheetGrid.InputKey(AInput: TSheetInput; var AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := False;
  if not IsEditing then
    Exit;
  var IsShift := ssShift in AShift;
  var IsCtrl := ssCtrl in AShift;
  case AKey of
    VK_RETURN:
      begin
        Result := True;
        if ssAlt in AShift then
          AInput.InsertText(#13#10)
        else if IsCtrl and IsShift then
        begin
          { one formula for all the selected cells }
          var Text := AInput.Text;
          var Area := CurrentArea;
          var IsDone := False;
          if Text.StartsWith('=') then
            Attempt(
              procedure
              begin
                FBook.SetArrayFormula(FEditSheet, Area, Copy(Text, 2, MaxInt));
                IsDone := True;
              end);
          if IsDone then
            EndEdit(False);
        end
        else if IsCtrl then
        begin
          { into all the selected cells }
          var Text := AInput.Text;
          var Chosen := FAreas;
          var Row := FActiveRow;
          var Col := FActiveCol;
          if not TypeCell(Text, False) then
            Exit;
          EndEdit(False);
          Attempt(
            procedure
            begin
              FBook.BeginChange;
              try
                for var Area in Chosen do
                  for var I := Area.Top to Min(Area.Bottom, Max(Area.Top + 9999, FSheet.UsedRows)) do
                    for var J := Area.Left to Min(Area.Right, Max(Area.Left + 255, FSheet.UsedCols)) do
                      if (I <> Row) or (J <> Col) then
                        FBook.TypeIn(FSheet, I, J, if Text.StartsWith('=') then '=' + CopiedFormula(Copy(Text, 2, MaxInt), I - Row, J - Col) else Text);
              finally
                FBook.EndChange;
              end;
            end);
        end
        else if EndEdit(True) then
          Walk(not IsShift, True);
      end;
    VK_TAB:
      begin
        Result := True;
        if EndEdit(True) then
          if IsCtrl then
            WindowControl.FocusNext(IsShift)
          else
            Walk(not IsShift, False);
      end;
    VK_ESCAPE:
      begin
        Result := True;
        EndEdit(False);
      end;
    VK_F2:
      begin
        Result := True;
        FMode := if FMode = emEdit then emEnter else emEdit;
        if Assigned(FOnEditing) then
          FOnEditing(Self);
      end;
    VK_F4:
      begin
        Result := True;
        CycleReference;
      end;
    VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT, VK_PRIOR, VK_NEXT, VK_HOME, VK_END:
      begin
        if FMode = emEdit then
          Exit;
        Result := True;
        var Way := if AKey in [VK_UP, VK_PRIOR] then sgUp else (if AKey in [VK_DOWN, VK_NEXT] then sgDown
          else (if AKey in [VK_LEFT, VK_HOME] then sgLeft else sgRight));
        if CanPoint then
        begin
          var Row := FActiveRow;
          var Col := FActiveCol;
          if FPointStart >= 0 then
          begin
            Row := FPointEndRow;
            Col := FPointEndCol;
          end;
          var Target := if IsCtrl then EdgeFrom(Row, Col, Way) else Neighbour(Row, Col, Way, 1);
          if IsShift and (FPointStart >= 0) then
            PutPoint(FPointRow, FPointCol, Target.Y, Target.X)
          else
            PutPoint(Target.Y, Target.X, Target.Y, Target.X);
        end
        else if EndEdit(True) then
        begin
          var Pressed := AKey;
          KeyDown(Pressed, AShift);
        end;
      end;
  end;
end;

var
  SheetGridStrings: array[0..9] of TResStringItem;

procedure TSheetGrid.ListCommands(AList: TControlCommands);
begin
  AList.AddStandard;
end;

initialization
  SheetGridStrings[0].Res := @SSheetWrongFormula; SheetGridStrings[0].Name := 'SSheetWrongFormula';
  SheetGridStrings[1].Res := @SSheetCircle; SheetGridStrings[1].Name := 'SSheetCircle';
  SheetGridStrings[2].Res := @SSheetManyAreas; SheetGridStrings[2].Name := 'SSheetManyAreas';
  SheetGridStrings[3].Res := @SSheetSortTextUp; SheetGridStrings[3].Name := 'SSheetSortTextUp';
  SheetGridStrings[4].Res := @SSheetSortTextDown; SheetGridStrings[4].Name := 'SSheetSortTextDown';
  SheetGridStrings[5].Res := @SSheetSortNumberUp; SheetGridStrings[5].Name := 'SSheetSortNumberUp';
  SheetGridStrings[6].Res := @SSheetSortNumberDown; SheetGridStrings[6].Name := 'SSheetSortNumberDown';
  SheetGridStrings[7].Res := @SSheetSortDateUp; SheetGridStrings[7].Name := 'SSheetSortDateUp';
  SheetGridStrings[8].Res := @SSheetSortDateDown; SheetGridStrings[8].Name := 'SSheetSortDateDown';
  SheetGridStrings[9].Res := @SSheetNoFieldValue; SheetGridStrings[9].Name := 'SSheetNoFieldValue';
  RegisterLangStrings('Vcl.SheetGrid', SheetGridStrings);

finalization
  UnregisterLangStrings(SheetGridStrings);

end.
