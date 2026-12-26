unit DelphiGrid;

{ Delphi's TStringGrid and TDrawGrid for a converted project, on the platform's TGrid. lumi migrate puts it into the
  project; it is the project's from then on.

  Delphi's grid counts its titles as rows: row 0 is the first fixed row. TGrid has a header, and its rows are the data.
  Here the rows are Delphi's: with FixedRows, row 0 is the header and row 1 the first row of data. Columns, sorting,
  export and the rest of TGrid are there as well: Columns[I], and the rows of its own events, are TGrid's.

  Not the same: OnDrawCell is not asked for the header. SetEditText is told once, when the editor closes, not at each key;
  Esc leaves the cell as it was. A column that is made a list, a number with buttons or a date (Columns[I].EditorKind,
  ColumnType) keeps TGrid's editor: InplaceEditor is for the cells that are text. }

interface

uses
  Winapi.Windows, System.Classes, System.SysUtils, System.Types, System.Generics.Collections, Vcl.Graphics, Vcl.Direct2D,
  Vcl.WinControls, Vcl.Controls, Vcl.Edit, Vcl.Mask, Vcl.Grid, Vcl.GridEditors;

type
  TGridOption = (goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRangeSelect, goDrawFocusSelected, goRowSizing,
    goColSizing, goRowMoving, goColMoving, goEditing, goTabs, goRowSelect, goAlwaysShowEditor, goThumbTracking, goFixedColClick,
    goFixedRowClick, goFixedHotTrack, goFixedRowDefAlign);
  TGridOptions = set of TGridOption;
  TGridDrawingStyle = (gdsClassic, gdsThemed, gdsGradient);
  TGridDrawStateKind = (gdSelected, gdFocused, gdFixed, gdRowSelected, gdHotTrack, gdPressed);
  TGridDrawState = set of TGridDrawStateKind;
  TGridCoord = record
    X, Y: Integer;
  end;
  TGridRect = record
    case Integer of
      0: (Left, Top, Right, Bottom: Integer);
      1: (TopLeft, BottomRight: TGridCoord);
  end;

  TDrawCellEvent = procedure(Sender: TObject; ACol, ARow: Integer; Rect: TRect; State: TGridDrawState) of object;
  TSelectCellEvent = procedure(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean) of object;
  TGetEditEvent = procedure(Sender: TObject; ACol, ARow: Integer; var Value: string) of object;
  TSetEditEvent = procedure(Sender: TObject; ACol, ARow: Integer; const Value: string) of object;
  { Delphi's name, for a handler's type: rows and columns are not moved through it here }
  TMovedEvent = procedure(Sender: TObject; FromIndex, ToIndex: Integer) of object;

  TDrawGrid = class;

  { Delphi's editor of a cell. A project's own descends from it, and its grid makes it in CreateEditor. The keys that move
    or close go to the grid's KeyDown and KeyPress first, as in Delphi }
  TInplaceEdit = class(TCustomMaskEdit, IGridInplaceEditor)
  private
    FGrid: TDrawGrid;
    procedure Place(const ALoc: TRect);
  protected
    procedure DblClick; override;
    procedure DoExit; override;
    function EditCanModify: Boolean; virtual;
    function IsReadOnly: Boolean; override;
    function ProcessChar(var AChar: Char; APos: Integer): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    { after it was placed over its cell }
    procedure BoundsChanged; reintroduce; virtual;
    { the mask, the text and the limit of the grid's cell, when the editor opens }
    procedure UpdateContents; virtual;
    property Grid: TDrawGrid read FGrid;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Deselect;
    { in the grid's client area; an empty one hides it }
    procedure Move(const Loc: TRect);
    function PosEqual(const Rect: TRect): Boolean;
    procedure UpdateLoc(const Loc: TRect);
    { TGrid's side }
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext; const AText: string);
    procedure PostActivate;
    function GetValue(out AAccepted: Boolean): string;
    procedure Deactivate;
    function IsModalActive: Boolean;
  end;

  { a grid without texts of its own: OnDrawCell draws }
  TDrawGrid = class(TGrid)
  private
    FOptions: TGridOptions;
    FFixedRows: Integer;
    FGridLineWidth: Integer;
    FDefaultDrawing: Boolean;
    FDrawn: TBitmap;
    FDrawnCol, FDrawnRow: Integer;
    FLastCol, FLastRow: Integer;
    FIsReturning: Boolean;
    FOnDrawCell: TDrawCellEvent;
    FOnSelectCell: TSelectCellEvent;
    FInplaceEdit: TInplaceEdit;
    FEditedRow: Integer;
    FEditorPassesKey: Boolean;
    FOnGetEditMask: TGetEditEvent;
    FOnGetEditText: TGetEditEvent;
    FOnSetEditText: TSetEditEvent;
    FOnTopLeftChanged: TNotifyEvent;
    procedure SetEditorMode(AValue: Boolean);
    function IsEditingNow: Boolean;
    procedure MoveFromEditor(AKey: Word; AShift: TShiftState);
    function HeaderRows: Integer;
    function DrawCellIsOverridden: Boolean;
    procedure HookDrawing;
    function MaySelect(ACol, ARow: Integer): Boolean;
    function GetCanvas: TCanvas;
    function GetCol: Integer;
    procedure SetCol(AValue: Integer);
    function GetColCount: Integer;
    procedure SetColCount(AValue: Integer);
    function GetColWidth(ACol: Integer): Integer;
    procedure SetColWidth(ACol, AValue: Integer);
    function GetDefaultColWidth: Integer;
    procedure SetDefaultColWidth(AValue: Integer);
    function GetDefaultRowHeight: Integer;
    procedure SetDefaultRowHeight(AValue: Integer);
    procedure SetFixedRows(AValue: Integer);
    function GetColor: TColor;
    procedure SetColor(AValue: TColor);
    function GetFixedColor: TColor;
    procedure SetFixedColor(AValue: TColor);
    function GetLeftCol: Integer;
    procedure SetLeftCol(AValue: Integer);
    procedure SetOptions(AValue: TGridOptions);
    procedure SetGridLineWidth(AValue: Integer);
    function GetRow: Integer;
    procedure SetRow(AValue: Integer);
    function GetRowCount: Integer;
    procedure SetRowCount(AValue: Integer);
    function GetRowHeight(ARow: Integer): Integer;
    procedure SetRowHeight(ARow, AValue: Integer);
    function GetSelection: TGridRect;
    procedure SetSelection(const AValue: TGridRect);
    function GetTopRow: Integer;
    procedure SetTopRow(AValue: Integer);
    function GetVisibleColCount: Integer;
    function GetVisibleRowCount: Integer;
    procedure DrawTheCell(Sender: TObject; AD2D: TD2DCanvas; ACol, ARow: Integer; ARect: TRect; var AHandled: Boolean);
    procedure AskText(Sender: TObject; ACol, ARow: Integer; var AHandled: Boolean);
    procedure TellText(Sender: TObject; ACol, ADataRow: Integer; const AOldValue, ANewValue: string);
    procedure SetOnDrawCell(AValue: TDrawCellEvent);
    procedure SetColWidthsText(const AValue: string);
    procedure SetRowHeightsText(const AValue: string);
  protected
    function TextOf(ACol, ARow: Integer): string; virtual;
    procedure DoSelectionChanged; override;
    procedure TopRowChanged; override;
    { Delphi's, for a grid of the project's own that overrides them. Each asks its event }
    function SelectCell(ACol, ARow: Integer): Boolean; virtual;
    procedure DrawCell(ACol, ARow: Integer; ARect: TRect; AState: TGridDrawState); virtual;
    { after the top row changed: the left column's change is not told }
    procedure TopLeftChanged; virtual;
    { Delphi's: the text the editor of a cell opens with (the cell's, then OnGetEditText's), and the text it
      was left with (OnSetEditText; the grid has stored it by then) }
    function GetEditText(ACol, ARow: Longint): string; virtual;
    procedure SetEditText(ACol, ARow: Longint; const Value: string); virtual;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    function ResolveInplaceEditor(ACol: Integer): IGridInplaceEditor; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure DblClick; override;
    { Delphi's. The editor is made once, for the first cell that is edited }
    function CreateEditor: TInplaceEdit; virtual;
    { whether the cell may be edited at all }
    function CanEditShow: Boolean; virtual;
    { False: the editor opens, its text cannot be changed }
    function CanEditModify: Boolean; virtual;
    { asked for pasted and composed text too, a character at a time }
    function CanEditAcceptKey(Key: Char): Boolean; virtual;
    { the characters a cell takes; 0: any number, -1: the text cannot be changed }
    function GetEditLimit: Integer; virtual;
    function GetEditMask(ACol, ARow: Longint): string; virtual;
    { keeps what was typed }
    procedure HideEditor; reintroduce;
    { the text of the cell again; what was typed is dropped }
    procedure InvalidateEditor;
    { nil until a cell was edited }
    property InplaceEditor: TInplaceEdit read FInplaceEdit;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function CellRect(ACol, ARow: Integer): TRect; reintroduce;
    procedure MouseToCell(X, Y: Integer; var ACol, ARow: Integer);
    function MouseCoord(X, Y: Integer): TGridCoord;
    { of the cell that is drawn, in OnDrawCell }
    property Canvas: TCanvas read GetCanvas;
    property Col: Integer read GetCol write SetCol;
    { of the cells, and of the titles }
    property Color: TColor read GetColor write SetColor;
    property EditorMode: Boolean read IsEditingNow write SetEditorMode;
    property FixedColor: TColor read GetFixedColor write SetFixedColor;
    property ColWidths[ACol: Integer]: Integer read GetColWidth write SetColWidth;
    property LeftCol: Integer read GetLeftCol write SetLeftCol;
    property Row: Integer read GetRow write SetRow;
    property RowHeights[ARow: Integer]: Integer read GetRowHeight write SetRowHeight;
    property Selection: TGridRect read GetSelection write SetSelection;
    property TopRow: Integer read GetTopRow write SetTopRow;
    { the columns and the rows wholly seen, without the fixed ones: LeftCol + VisibleColCount - 1 is the last such
      column. 1 at least when there is one, as Delphi's }
    property VisibleColCount: Integer read GetVisibleColCount;
    property VisibleRowCount: Integer read GetVisibleRowCount;
  published
    { before what follows from them }
    property DefaultColWidth: Integer read GetDefaultColWidth write SetDefaultColWidth default 64;
    property DefaultRowHeight: Integer read GetDefaultRowHeight write SetDefaultRowHeight default 24;
    property FixedRows: Integer read FFixedRows write SetFixedRows default 1;
    { 0: no lines; they are a point wide otherwise }
    property GridLineWidth: Integer read FGridLineWidth write SetGridLineWidth default 1;
    property ColCount: Integer read GetColCount write SetColCount default 5;
    property RowCount: Integer read GetRowCount write SetRowCount default 5;
    { ColWidths and RowHeights as the form keeps them: numbers, from the first on }
    property ColWidthsText: string write SetColWidthsText;
    property RowHeightsText: string write SetRowHeightsText;
    property DefaultDrawing: Boolean read FDefaultDrawing write FDefaultDrawing default True;
    property Options: TGridOptions read FOptions write SetOptions default [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRangeSelect];
    property OnDrawCell: TDrawCellEvent read FOnDrawCell write SetOnDrawCell;
    property OnSelectCell: TSelectCellEvent read FOnSelectCell write FOnSelectCell;
    property OnGetEditMask: TGetEditEvent read FOnGetEditMask write FOnGetEditMask;
    property OnGetEditText: TGetEditEvent read FOnGetEditText write FOnGetEditText;
    property OnSetEditText: TSetEditEvent read FOnSetEditText write FOnSetEditText;
    property OnTopLeftChanged: TNotifyEvent read FOnTopLeftChanged write FOnTopLeftChanged;
  end;

  TStringGrid = class(TDrawGrid)
  private
    FObjects: TDictionary<Int64, TObject>;
    FLines: TObjectDictionary<Integer, TStrings>;
    function GetCell(ACol, ARow: Integer): string;
    procedure SetCell(ACol, ARow: Integer; const AValue: string);
    function GetObject(ACol, ARow: Integer): TObject;
    procedure SetObject(ACol, ARow: Integer; AValue: TObject);
    function LinesOf(AIndex: Integer; AIsRow: Boolean): TStrings;
    function GetColLines(AIndex: Integer): TStrings;
    procedure SetColLines(AIndex: Integer; AValue: TStrings);
    function GetRowLines(AIndex: Integer): TStrings;
    procedure SetRowLines(AIndex: Integer; AValue: TStrings);
  protected
    function TextOf(ACol, ARow: Integer): string; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure DeleteRow(ARow: Integer); reintroduce;
    property Cells[ACol, ARow: Integer]: string read GetCell write SetCell;
    property Cols[AIndex: Integer]: TStrings read GetColLines write SetColLines;
    property Objects[ACol, ARow: Integer]: TObject read GetObject write SetObject;
    property Rows[AIndex: Integer]: TStrings read GetRowLines write SetRowLines;
  end;

  TCustomDrawGrid = TDrawGrid;
  TCustomGrid = TDrawGrid;

implementation

type
  { a row or a column of the grid as lines: they are the cells }
  TGridLines = class(TStrings)
  private
    FGrid: TStringGrid;
    FIndex: Integer;
    FIsRow: Boolean;
  protected
    function Get(AIndex: Integer): string; override;
    function GetCount: Integer; override;
    function GetObject(AIndex: Integer): TObject; override;
    procedure Put(AIndex: Integer; const AText: string); override;
    procedure PutObject(AIndex: Integer; AObject: TObject); override;
  public
    function Add(const AText: string): Integer; override;
    procedure Assign(ASource: TPersistent); override;
    procedure Clear; override;
    procedure Delete(AIndex: Integer); override;
    procedure Insert(AIndex: Integer; const AText: string); override;
  end;

{ ---- TInplaceEdit ---- }

constructor TInplaceEdit.Create(AOwner: TComponent);
begin
  inherited;
  TabStop := False;
  Visible := False;
  Standalone := False;
  ShowClearButton := False;
  { Enter and Esc come here, not to the form's buttons }
  SpecialKeys := [eskReturn, eskEscape];
end;

procedure TInplaceEdit.UpdateContents;
begin
  EditMask := Grid.GetEditMask(Grid.Col, Grid.FEditedRow);
  Text := Grid.GetEditText(Grid.Col, Grid.FEditedRow);
  var Limit := Grid.GetEditLimit;
  MaxLength := if Limit > 0 then Limit else 0;
end;

procedure TInplaceEdit.BoundsChanged;
begin
end;

procedure TInplaceEdit.Place(const ALoc: TRect);
begin
  if ALoc.IsEmpty then
  begin
    Hide;
    Exit;
  end;
  SetBounds(ALoc.Left, ALoc.Top, ALoc.Width, ALoc.Height);
  Visible := True;
  BoundsChanged;
end;

procedure TInplaceEdit.Move(const Loc: TRect);
begin
  Place(Loc);
  if Visible then
  begin
    BringToFront;
    Invalidate;
  end;
end;

procedure TInplaceEdit.UpdateLoc(const Loc: TRect);
begin
  Place(Loc);
end;

function TInplaceEdit.PosEqual(const Rect: TRect): Boolean;
begin
  Result := BoundsRect = Rect;
end;

procedure TInplaceEdit.Deselect;
begin
  SelStart := Length(Text);
  SelLength := 0;
end;

function TInplaceEdit.EditCanModify: Boolean;
begin
  Result := not Assigned(Grid) or Grid.CanEditModify;
end;

function TInplaceEdit.IsReadOnly: Boolean;
begin
  Result := inherited or not EditCanModify;
end;

{ typed, pasted and composed text all come through here }
function TInplaceEdit.ProcessChar(var AChar: Char; APos: Integer): Boolean;
begin
  Result := EditCanModify and (not Assigned(Grid) or Grid.CanEditAcceptKey(AChar)) and inherited ProcessChar(AChar, APos);
end;

procedure TInplaceEdit.DblClick;
begin
  inherited;
  Grid.DblClick;
end;

{ the focus went elsewhere: the text is kept }
procedure TInplaceEdit.DoExit;
begin
  inherited;
  if Assigned(Grid) and not (csDestroying in Grid.ComponentState) then
  begin
    var Host: IGridEditorHost := Grid;
    Host.EditorCommit;
  end;
end;

procedure TInplaceEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_ESCAPE, VK_TAB:
      begin
        Grid.KeyDown(Key, Shift);
        Key := 0;
        Exit;
      end;
    VK_INSERT:
      if Shift = [] then
      begin
        Grid.KeyDown(Key, Shift);
        Key := 0;
        Exit;
      end;
  end;
  if Assigned(Grid.OnKeyDown) then
    Grid.OnKeyDown(Grid, Key, Shift);
  case Key of
    0:
      Exit;
    VK_F2:
      begin
        Deselect;
        Key := 0;
        Exit;
      end;
    VK_DELETE:
      if not EditCanModify then
      begin
        Key := 0;
        Exit;
      end;
  end;
  inherited;
end;

procedure TInplaceEdit.KeyPress(var Key: Char);
begin
  Grid.FEditorPassesKey := True;
  try
    Grid.KeyPress(Key);
  finally
    Grid.FEditorPassesKey := False;
  end;
  if (Key >= #32) and (Key <> #127) and not Grid.CanEditAcceptKey(Key) then
  begin
    Key := #0;
    MessageBeep(0);
  end;
  case Key of
    #9, #13, #27:
      Key := #0;
    #8, #32..High(Char):
      if not EditCanModify then
        Key := #0;
  end;
  if Key <> #0 then
    inherited;
end;

procedure TInplaceEdit.KeyUp(var Key: Word; Shift: TShiftState);
begin
  Grid.KeyUp(Key, Shift);
end;

procedure TInplaceEdit.Activate(const ACellRect: TRect; const AContext: TInplaceEditContext; const AText: string);
begin
  Font.Assign(Grid.Font);
  BaseFontSize := Font.Size;
  Alignment := AContext.Alignment;
  UpdateContents;
  SelectAll;
  Move(Rect(ACellRect.Left, ACellRect.Top, ACellRect.Right + 1, ACellRect.Bottom + 1));
  if CanFocus then
    SetFocus;
end;

procedure TInplaceEdit.PostActivate;
begin
end;

function TInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := True;
  { of a mask nothing was typed into: its own characters are no text }
  Result := if (EditMask <> '') and (EditText = '') then '' else Text;
end;

procedure TInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TInplaceEdit.IsModalActive: Boolean;
begin
  Result := False;
end;

{ ---- TDrawGrid ---- }

constructor TDrawGrid.Create(AOwner: TComponent);
begin
  inherited;
  FDefaultDrawing := True;
  FLastCol := -1;
  inherited DefaultColWidth := 64;
  FixedCols := 1;
  FFixedRows := 1;
  AllowRowMove := False;
  HookDrawing;
  inherited OnEdit := AskText;
  inherited OnEditCommitted := TellText;
  FGridLineWidth := 1;
  SetOptions([goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRangeSelect]);
  ColCount := 5;
  RowCount := 5;
end;

destructor TDrawGrid.Destroy;
begin
  FDrawn.Free;
  inherited;
end;

{ the rows of Delphi's that are the header here }
function TDrawGrid.HeaderRows: Integer;
begin
  Result := if FFixedRows > 0 then 1 else 0;
end;

{ a cell set in code is asked about too }
function TDrawGrid.MaySelect(ACol, ARow: Integer): Boolean;
begin
  Result := True;
  if (csLoading in ComponentState) or ((ACol = Col) and (ARow = Row)) or (ACol < 0) or (ACol >= Columns.Count) or (ARow < HeaderRows) or (ARow >= RowCount) then
    Exit;
  Result := SelectCell(ACol, ARow);
  if Result then
  begin
    FLastCol := ACol;
    FLastRow := ARow - HeaderRows;
  end;
end;

function TDrawGrid.GetCanvas: TCanvas;
begin
  Result := if Assigned(FDrawn) and (FDrawnRow >= 0) then FDrawn.Canvas else inherited Canvas;
end;

function TDrawGrid.GetCol: Integer;
begin
  Result := inherited Col;
end;

procedure TDrawGrid.SetCol(AValue: Integer);
begin
  if MaySelect(AValue, Row) then
    inherited Col := AValue;
end;

function TDrawGrid.GetColCount: Integer;
begin
  Result := Columns.Count;
end;

procedure TDrawGrid.SetColCount(AValue: Integer);
begin
  if AValue < 1 then
    AValue := 1;
  BeginUpdate;
  try
    while Columns.Count > AValue do
      Columns.Delete(Columns.Count - 1);
    while Columns.Count < AValue do
    begin
      var Column := Columns.Add as TGridColumn;
      Column.MinWidth := 0;
      Column.Width := DefaultColWidth;
    end;
  finally
    EndUpdate;
  end;
end;

{ a column of no width, or of -1, is one that is not seen }
function TDrawGrid.GetColWidth(ACol: Integer): Integer;
begin
  Result := if Columns[ACol].Visible then Columns[ACol].Width else 0;
end;

procedure TDrawGrid.SetColWidth(ACol, AValue: Integer);
begin
  if (ACol < 0) or (ACol >= Columns.Count) then
    Exit;
  Columns[ACol].Visible := AValue > 0;
  if AValue > 0 then
    Columns[ACol].Width := AValue;
end;

function TDrawGrid.GetDefaultColWidth: Integer;
begin
  Result := inherited DefaultColWidth;
end;

procedure TDrawGrid.SetDefaultColWidth(AValue: Integer);
begin
  inherited DefaultColWidth := AValue;
  for var I := 0 to Columns.Count - 1 do
    ColWidths[I] := AValue;
end;

function TDrawGrid.GetDefaultRowHeight: Integer;
begin
  Result := inherited DefaultRowHeight;
end;

procedure TDrawGrid.SetDefaultRowHeight(AValue: Integer);
begin
  inherited DefaultRowHeight := AValue;
  HeaderHeight := AValue;
end;

procedure TDrawGrid.SetFixedRows(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  if AValue = FFixedRows then
    Exit;
  { the count stays: a row more or less of it is the header }
  var Count := RowCount;
  FFixedRows := AValue;
  ShowHeader := AValue > 0;
  inherited FixedRows := if AValue > 0 then AValue - 1 else 0;
  RowCount := Count;
end;

function TDrawGrid.GetColor: TColor;
begin
  Result := Colors.Background;
end;

procedure TDrawGrid.SetColor(AValue: TColor);
begin
  var Changed := Colors;
  Changed.Background := AValue;
  Colors := Changed;
end;

function TDrawGrid.GetFixedColor: TColor;
begin
  Result := Colors.HeaderBg;
end;

procedure TDrawGrid.SetFixedColor(AValue: TColor);
begin
  var Changed := Colors;
  Changed.HeaderBg := AValue;
  Colors := Changed;
end;

function TDrawGrid.GetLeftCol: Integer;
begin
  Result := GetColAt(IndicatorOffset + 1);
  for var I := 0 to Columns.Count - 1 do
    if ColLeft(I) >= ScrollLeft then
      Exit(I + FixedCols);
end;

procedure TDrawGrid.SetLeftCol(AValue: Integer);
begin
  if (AValue - FixedCols >= 0) and (AValue - FixedCols < Columns.Count) then
    ScrollLeft := ColLeft(AValue - FixedCols);
end;

procedure TDrawGrid.SetOptions(AValue: TGridOptions);
begin
  FOptions := AValue;
  var Ours: Vcl.Grid.TGridOptions := [];
  if not (goEditing in AValue) then
    Include(Ours, goReadOnly);
  if goColSizing in AValue then
    Include(Ours, goColResize);
  if goRangeSelect in AValue then
    Include(Ours, goMultiSelect);
  if (FGridLineWidth > 0) and (AValue * [goVertLine, goHorzLine] <> []) then
    Include(Ours, goGridLines);
  if (FGridLineWidth > 0) and (AValue * [goVertLine, goHorzLine] = [goHorzLine]) then
    Include(Ours, goGridLinesHorzOnly);
  inherited Options := Ours;
  RowResizable := goRowSizing in AValue;
  SelectionMode := if goRowSelect in AValue then smRow else smCell;
end;

procedure TDrawGrid.SetGridLineWidth(AValue: Integer);
begin
  FGridLineWidth := AValue;
  SetOptions(FOptions);
end;

function TDrawGrid.GetRow: Integer;
begin
  Result := inherited Row + HeaderRows;
end;

procedure TDrawGrid.SetRow(AValue: Integer);
begin
  if MaySelect(Col, AValue) then
    inherited Row := AValue - HeaderRows;
end;

function TDrawGrid.GetRowCount: Integer;
begin
  Result := inherited RowCount + HeaderRows;
end;

procedure TDrawGrid.SetRowCount(AValue: Integer);
begin
  inherited RowCount := AValue - HeaderRows;
end;

function TDrawGrid.GetRowHeight(ARow: Integer): Integer;
begin
  Result := if ARow < HeaderRows then HeaderHeight else ActualRowHeight[ARow - HeaderRows];
end;

procedure TDrawGrid.SetRowHeight(ARow, AValue: Integer);
begin
  if ARow < HeaderRows then
    HeaderHeight := AValue
  else
    ActualRowHeight[ARow - HeaderRows] := AValue;
end;

function TDrawGrid.GetSelection: TGridRect;
begin
  var Range := inherited Selection;
  if Range.Right < Range.Left then
    Range := TGridRange.Cell(inherited Col, inherited Row);
  Result.Left := Range.Left;
  Result.Right := Range.Right;
  Result.Top := Range.Top + HeaderRows;
  Result.Bottom := Range.Bottom + HeaderRows;
end;

{ Delphi's way to select nothing is a range of -1 }
procedure TDrawGrid.SetSelection(const AValue: TGridRect);
begin
  if (AValue.Left < 0) or (AValue.Top < HeaderRows) then
  begin
    HideSelection := True;
    SelectRange(inherited Col, inherited Row, inherited Col, inherited Row);
    Exit;
  end;
  HideSelection := False;
  inherited Col := AValue.Right;
  inherited Row := AValue.Bottom - HeaderRows;
  SelectRange(AValue.Left, AValue.Top - HeaderRows, AValue.Right, AValue.Bottom - HeaderRows);
end;

function TDrawGrid.GetTopRow: Integer;
begin
  Result := inherited TopRow + HeaderRows;
end;

procedure TDrawGrid.SetTopRow(AValue: Integer);
begin
  inherited TopRow := AValue - HeaderRows;
end;

function TDrawGrid.GetVisibleColCount: Integer;
begin
  Result := 0;
  var First := LeftCol;
  if First < FixedCols then
    First := FixedCols;
  if First >= Columns.Count then
    Exit;
  var SeenRight := ScrollLeft + GetDataRight - IndicatorOffset;
  for var I := First to Columns.Count - 1 do
  begin
    if ColLeft(I + 1) > SeenRight then
      Break;
    Inc(Result);
  end;
  if Result = 0 then
    Result := 1;
end;

function TDrawGrid.GetVisibleRowCount: Integer;
begin
  Result := inherited VisibleRowCount;
  if (Result = 0) and (inherited RowCount > inherited FixedRows) then
    Result := 1;
end;

function TDrawGrid.CellRect(ACol, ARow: Integer): TRect;
begin
  { while the cell is drawn it is the whole of its canvas }
  if Assigned(FDrawn) and (FDrawnCol = ACol) and (FDrawnRow = ARow) then
    Exit(Rect(0, 0, FDrawn.Width, FDrawn.Height));
  if (ACol < 0) or (ACol >= Columns.Count) or (ARow < 0) or (ARow >= RowCount) then
    Exit(Rect(0, 0, 0, 0));
  if ARow >= HeaderRows then
    Exit(inherited CellRect(ACol, ARow - HeaderRows));
  { the header: over the first row, whether there is one or not }
  var Left := IndicatorOffset + ColLeft(ACol) - ScrollLeft;
  Result := Rect(Left, FixedRowsTop - ScaleValue(HeaderHeight), Left + ScaleValue(Columns[ACol].Width), FixedRowsTop);
end;

procedure TDrawGrid.MouseToCell(X, Y: Integer; var ACol, ARow: Integer);
begin
  ACol := GetColAt(X);
  ARow := -1;
  if (HeaderRows > 0) and (Y >= 0) and (Y < FixedRowsTop) then
    ARow := 0
  else
  begin
    var Found := GetRowAt(Y);
    if (Found >= 0) and (Found < inherited RowCount) then
      ARow := Found + HeaderRows;
  end;
  { outside of either it is no cell }
  if (ACol < 0) or (ARow < 0) then
  begin
    ACol := -1;
    ARow := -1;
  end;
end;

function TDrawGrid.MouseCoord(X, Y: Integer): TGridCoord;
begin
  MouseToCell(X, Y, Result.X, Result.Y);
end;

function TDrawGrid.TextOf(ACol, ARow: Integer): string;
begin
  Result := '';
end;

function NumbersIn(const AText: string): TArray<Integer>;
begin
  Result := nil;
  for var Part in AText.Split([#10, #13, ' ', ',']) do
    if Part <> '' then
      Result := Result + [StrToIntDef(Part, 0)];
end;

procedure TDrawGrid.SetColWidthsText(const AValue: string);
begin
  var Numbers := NumbersIn(AValue);
  for var I := 0 to High(Numbers) do
    ColWidths[I] := Numbers[I];
end;

procedure TDrawGrid.SetRowHeightsText(const AValue: string);
begin
  var Numbers := NumbersIn(AValue);
  for var I := 0 to High(Numbers) do
    if I < RowCount then
      RowHeights[I] := Numbers[I];
end;

procedure TDrawGrid.SetOnDrawCell(AValue: TDrawCellEvent);
begin
  FOnDrawCell := AValue;
  HookDrawing;
  Invalidate;
end;

{ a grid of the project's own that draws in DrawCell has no handler }
function TDrawGrid.DrawCellIsOverridden: Boolean;
type
  TDrawCellMethod = procedure(ACol, ARow: Integer; ARect: TRect; AState: TGridDrawState) of object;
begin
  var Drawing: TDrawCellMethod := DrawCell;
  Result := TMethod(Drawing).Code <> @TDrawGrid.DrawCell;
end;

{ asked for each cell only when someone draws }
procedure TDrawGrid.HookDrawing;
begin
  if Assigned(FOnDrawCell) or DrawCellIsOverridden then
    inherited OnDrawCell := DrawTheCell
  else
    inherited OnDrawCell := nil;
end;

function TDrawGrid.SelectCell(ACol, ARow: Integer): Boolean;
begin
  Result := True;
  if Assigned(FOnSelectCell) then
    FOnSelectCell(Self, ACol, ARow, Result);
end;

procedure TDrawGrid.DrawCell(ACol, ARow: Integer; ARect: TRect; AState: TGridDrawState);
begin
  if Assigned(FOnDrawCell) then
    FOnDrawCell(Self, ACol, ARow, ARect, AState);
end;

procedure TDrawGrid.TopLeftChanged;
begin
  if Assigned(FOnTopLeftChanged) then
    FOnTopLeftChanged(Self);
end;

procedure TDrawGrid.TopRowChanged;
begin
  inherited;
  if not (csLoading in ComponentState) then
    TopLeftChanged;
end;

{ Delphi's handlers draw on the grid's Canvas: here on a picture of the cell, which goes to the window }
procedure TDrawGrid.DrawTheCell(Sender: TObject; AD2D: TD2DCanvas; ACol, ARow: Integer; ARect: TRect; var AHandled: Boolean);
begin
  if ARect.IsEmpty then
    Exit;
  var State: TGridDrawState := [];
  for var I := 0 to SelectedRangeCount - 1 do
    if SelectedRanges[I].Contains(ACol, ARow) or ((SelectionMode = smRow) and SelectedRanges[I].IntersectsRow(ARow)) then
      Include(State, gdSelected);
  if (ACol = inherited Col) and (ARow = inherited Row) and not HideSelection then
    Include(State, gdSelected);
  if Focused and (ACol = inherited Col) and (ARow = inherited Row) then
    Include(State, gdFocused);
  if (ACol < FixedCols) or (ARow < inherited FixedRows) then
    Include(State, gdFixed);
  if (gdSelected in State) and (goRowSelect in FOptions) then
    Include(State, gdRowSelected);

  if FDrawn = nil then
    FDrawn := TBitmap.Create;
  FDrawn.SetSize(ARect.Width, ARect.Height);
  FDrawnCol := ACol;
  FDrawnRow := ARow + HeaderRows;
  try
    var Place := Rect(0, 0, ARect.Width, ARect.Height);
    var Target := FDrawn.Canvas;
    Target.Font.Assign(Font);
    Target.Font.Color := if gdSelected in State then Colors.SelectionFont else Colors.FontColor;
    Target.Brush.Color := if gdFixed in State then Colors.HeaderBg else if gdSelected in State then Colors.Selection else Colors.Background;
    Target.FillRect(Place);
    if FDefaultDrawing then
      Target.TextRect(Place, 2, 2, TextOf(ACol, FDrawnRow));
    DrawCell(ACol, FDrawnRow, Place, State);
    AD2D.DrawBitmap(FDrawn, ARect);
  finally
    FDrawnRow := -1;
  end;
  AHandled := True;
end;

procedure TDrawGrid.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FInplaceEdit) then
    FInplaceEdit := nil;
end;

function TDrawGrid.CreateEditor: TInplaceEdit;
begin
  Result := TInplaceEdit.Create(Self);
end;

{ a cell that is text: the editor is CreateEditor's. The others keep TGrid's }
function TDrawGrid.ResolveInplaceEditor(ACol: Integer): IGridInplaceEditor;
begin
  Result := inherited ResolveInplaceEditor(ACol);
  if not Assigned(Result) or not ((Result as TObject) is TGridTextEdit) or (Columns[ACol].ColumnType = ctDate) then
    Exit;
  if not Assigned(FInplaceEdit) then
  begin
    FInplaceEdit := CreateEditor;
    if not Assigned(FInplaceEdit) then
      Exit;
    FInplaceEdit.FreeNotification(Self);
    FInplaceEdit.FGrid := Self;
    FInplaceEdit.Visible := False;
    FInplaceEdit.Parent := Self;
  end;
  Result := FInplaceEdit;
end;

function TDrawGrid.CanEditShow: Boolean;
begin
  Result := ([goRowSelect, goEditing] * FOptions = [goEditing]) and not (csDesigning in ComponentState);
end;

function TDrawGrid.CanEditModify: Boolean;
begin
  Result := GetEditLimit <> -1;
end;

function TDrawGrid.CanEditAcceptKey(Key: Char): Boolean;
begin
  Result := (Col < 0) or (Col >= Columns.Count) or (Columns[Col].ColumnType <> ctNumber) or CharInSet(Key, ['0'..'9', '-', '.', ',']);
end;

function TDrawGrid.GetEditLimit: Integer;
begin
  Result := 0;
end;

function TDrawGrid.GetEditMask(ACol, ARow: Longint): string;
begin
  Result := Columns[ACol].EditMask;
  if Assigned(FOnGetEditMask) then
    FOnGetEditMask(Self, ACol, ARow, Result);
end;

function TDrawGrid.IsEditingNow: Boolean;
begin
  Result := IsEditing;
end;

procedure TDrawGrid.SetEditorMode(AValue: Boolean);
begin
  if not AValue then
    HideEditor
  else
  begin
    ShowEditor;
    if IsEditing and Assigned(FInplaceEdit) and FInplaceEdit.Visible then
      FInplaceEdit.Deselect;
  end;
end;

procedure TDrawGrid.HideEditor;
begin
  inherited HideEditor(True);
end;

procedure TDrawGrid.InvalidateEditor;
begin
  if not IsEditing or not Assigned(FInplaceEdit) or not FInplaceEdit.Visible then
    Exit;
  FInplaceEdit.UpdateContents;
  FInplaceEdit.SelectAll;
  EditorTextWasSet;
end;

{ while a cell is edited the keys come from its editor: OnKeyDown first, then the text is kept and the cell changes }
procedure TDrawGrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  var WasEditing := IsEditing;
  inherited;
  if WasEditing and IsEditing and (Key <> 0) then
  begin
    MoveFromEditor(Key, Shift);
    Key := 0;
  end;
end;

procedure TDrawGrid.MoveFromEditor(AKey: Word; AShift: TShiftState);
begin
  if AKey = VK_ESCAPE then
  begin
    inherited HideEditor(False);
    Exit;
  end;
  if not (AKey in [VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_TAB]) then
    Exit;
  HideEditor;
  { the text was refused, or a handler has opened another cell }
  if IsEditing then
    Exit;
  var First := HeaderRows + inherited FixedRows;
  var NewRow := Row;
  case AKey of
    VK_UP:
      Dec(NewRow);
    VK_DOWN:
      Inc(NewRow);
    VK_PRIOR:
      Dec(NewRow, VisibleRowCount);
    VK_NEXT:
      Inc(NewRow, VisibleRowCount);
    VK_TAB:
      begin
        { the next cell that is seen, on the next row after the last }
        var Step := if ssShift in AShift then -1 else 1;
        var NewCol := Col + Step;
        for var I := 0 to Columns.Count * 2 do
        begin
          if (NewCol < FixedCols) or (NewCol >= Columns.Count) then
          begin
            Inc(NewRow, Step);
            NewCol := if Step > 0 then FixedCols else Columns.Count - 1;
          end;
          if Columns[NewCol].Visible then
            Break;
          Inc(NewCol, Step);
        end;
        if (NewRow < First) or (NewRow >= RowCount) then
          Exit;
        Col := NewCol;
      end;
  end;
  if NewRow >= RowCount then
    NewRow := RowCount - 1;
  if NewRow < First then
    NewRow := First;
  if NewRow <> Row then
    Row := NewRow;
end;

{ Enter in the editor keeps the text and stays on the cell }
procedure TDrawGrid.KeyPress(var Key: Char);
begin
  inherited;
  if FEditorPassesKey and (Key = #13) then
  begin
    if IsEditing then
      HideEditor;
    Key := #0;
  end;
end;

{ TGrid looks for the cell under the click, and the editor was clicked }
procedure TDrawGrid.DblClick;
begin
  if not IsEditing then
    inherited
  else
  if Assigned(OnDblClick) then
    OnDblClick(Self);
end;

{ a cell is about to be edited. TInplaceEdit asks for its text itself, and the cell stays as it is until it was changed }
procedure TDrawGrid.AskText(Sender: TObject; ACol, ARow: Integer; var AHandled: Boolean);
begin
  if not CanEditShow then
  begin
    AHandled := True;
    Exit;
  end;
  FEditedRow := ARow + HeaderRows;
  var Editor := ResolveInplaceEditor(ACol);
  if Assigned(Editor) and ((Editor as TObject) is TInplaceEdit) then
    Exit;
  var Value := GetEditText(ACol, ARow + HeaderRows);
  if Value <> TextOf(ACol, ARow + HeaderRows) then
    inherited Cells[ACol, ARow] := Value;
end;

function TDrawGrid.GetEditText(ACol, ARow: Longint): string;
begin
  Result := TextOf(ACol, ARow);
  if Assigned(FOnGetEditText) then
    FOnGetEditText(Self, ACol, ARow, Result);
end;

procedure TDrawGrid.SetEditText(ACol, ARow: Longint; const Value: string);
begin
  if Assigned(FOnSetEditText) then
    FOnSetEditText(Self, ACol, ARow, Value);
end;

procedure TDrawGrid.TellText(Sender: TObject; ACol, ADataRow: Integer; const AOldValue, ANewValue: string);
begin
  SetEditText(ACol, ADataRow + HeaderRows, ANewValue);
end;

{ OnSelectCell is asked before in Delphi: here the cell goes back when the answer is no }
procedure TDrawGrid.DoSelectionChanged;
begin
  inherited;
  if FIsReturning or (csLoading in ComponentState) or ((inherited Col = FLastCol) and (inherited Row = FLastRow)) then
    Exit;
  var MaySelect := True;
  if inherited Row < inherited RowCount then
    MaySelect := SelectCell(inherited Col, inherited Row + HeaderRows);
  if not MaySelect and (FLastCol >= 0) then
  begin
    FIsReturning := True;
    try
      inherited Col := FLastCol;
      inherited Row := FLastRow;
    finally
      FIsReturning := False;
    end;
    Exit;
  end;
  FLastCol := inherited Col;
  FLastRow := inherited Row;
end;

{ ---- TStringGrid ---- }

function KeyOf(ACol, ARow: Integer): Int64;
begin
  Result := (Int64(ACol) shl 32) or Cardinal(ARow);
end;

constructor TStringGrid.Create(AOwner: TComponent);
begin
  FObjects := TDictionary<Int64, TObject>.Create;
  FLines := TObjectDictionary<Integer, TStrings>.Create([doOwnsValues]);
  inherited;
end;

destructor TStringGrid.Destroy;
begin
  inherited;
  FLines.Free;
  FObjects.Free;
end;

function TStringGrid.GetCell(ACol, ARow: Integer): string;
begin
  Result := '';
  if (ACol < 0) or (ACol >= Columns.Count) then
    Exit;
  Result := if ARow < HeaderRows then Columns[ACol].Title else inherited Cells[ACol, ARow - HeaderRows];
end;

procedure TStringGrid.SetCell(ACol, ARow: Integer; const AValue: string);
begin
  if (ACol < 0) or (ACol >= Columns.Count) or (ARow < 0) then
    Exit;
  if ARow < HeaderRows then
    Columns[ACol].Title := AValue
  else
  begin
    inherited Cells[ACol, ARow - HeaderRows] := AValue;
    { the cell that is being edited: its editor has the new text, or it would write the old one back }
    if IsEditing and (ACol = Col) and (ARow = FEditedRow) then
      InvalidateEditor;
  end;
end;

function TStringGrid.GetObject(ACol, ARow: Integer): TObject;
begin
  if not FObjects.TryGetValue(KeyOf(ACol, ARow), Result) then
    Result := nil;
end;

procedure TStringGrid.SetObject(ACol, ARow: Integer; AValue: TObject);
begin
  if AValue = nil then
    FObjects.Remove(KeyOf(ACol, ARow))
  else
    FObjects.AddOrSetValue(KeyOf(ACol, ARow), AValue);
end;

function TStringGrid.TextOf(ACol, ARow: Integer): string;
begin
  Result := GetCell(ACol, ARow);
end;

procedure TStringGrid.DeleteRow(ARow: Integer);
begin
  if (ARow < HeaderRows) or (ARow >= RowCount) then
    Exit;
  inherited DeleteRow(ARow - HeaderRows);
  { the objects of the rows below move up }
  for var I := ARow to RowCount do
    for var J := 0 to Columns.Count - 1 do
      SetObject(J, I, GetObject(J, I + 1));
end;

function TStringGrid.LinesOf(AIndex: Integer; AIsRow: Boolean): TStrings;
begin
  var Key := AIndex * 2 + Ord(AIsRow);
  if FLines.TryGetValue(Key, Result) then
    Exit;
  var Made := TGridLines.Create;
  Made.FGrid := Self;
  Made.FIndex := AIndex;
  Made.FIsRow := AIsRow;
  FLines.Add(Key, Made);
  Result := Made;
end;

function TStringGrid.GetColLines(AIndex: Integer): TStrings;
begin
  Result := LinesOf(AIndex, False);
end;

procedure TStringGrid.SetColLines(AIndex: Integer; AValue: TStrings);
begin
  LinesOf(AIndex, False).Assign(AValue);
end;

function TStringGrid.GetRowLines(AIndex: Integer): TStrings;
begin
  Result := LinesOf(AIndex, True);
end;

procedure TStringGrid.SetRowLines(AIndex: Integer; AValue: TStrings);
begin
  LinesOf(AIndex, True).Assign(AValue);
end;

{ ---- TGridLines ---- }

function TGridLines.Get(AIndex: Integer): string;
begin
  Result := if FIsRow then FGrid.Cells[AIndex, FIndex] else FGrid.Cells[FIndex, AIndex];
end;

function TGridLines.GetCount: Integer;
begin
  Result := if FIsRow then FGrid.ColCount else FGrid.RowCount;
end;

function TGridLines.GetObject(AIndex: Integer): TObject;
begin
  Result := if FIsRow then FGrid.Objects[AIndex, FIndex] else FGrid.Objects[FIndex, AIndex];
end;

procedure TGridLines.Put(AIndex: Integer; const AText: string);
begin
  if FIsRow then
    FGrid.Cells[AIndex, FIndex] := AText
  else
    FGrid.Cells[FIndex, AIndex] := AText;
end;

procedure TGridLines.PutObject(AIndex: Integer; AObject: TObject);
begin
  if FIsRow then
    FGrid.Objects[AIndex, FIndex] := AObject
  else
    FGrid.Objects[FIndex, AIndex] := AObject;
end;

{ into the first empty cell, as Delphi does }
function TGridLines.Add(const AText: string): Integer;
begin
  for var I := 0 to GetCount - 1 do
    if Get(I) = '' then
    begin
      Put(I, AText);
      Exit(I);
    end;
  Result := -1;
end;

{ the cells in their order, the rest empty; empty ones of the source too }
procedure TGridLines.Assign(ASource: TPersistent);
begin
  if not (ASource is TStrings) then
  begin
    inherited;
    Exit;
  end;
  var Source := TStrings(ASource);
  FGrid.BeginUpdate;
  try
    for var I := 0 to GetCount - 1 do
    begin
      Put(I, if I < Source.Count then Source[I] else '');
      PutObject(I, if I < Source.Count then Source.Objects[I] else nil);
    end;
  finally
    FGrid.EndUpdate;
  end;
end;

procedure TGridLines.Clear;
begin
  FGrid.BeginUpdate;
  try
    for var I := 0 to GetCount - 1 do
    begin
      Put(I, '');
      PutObject(I, nil);
    end;
  finally
    FGrid.EndUpdate;
  end;
end;

procedure TGridLines.Delete(AIndex: Integer);
begin
  raise EInvalidOperation.Create('a row or column of a grid: its cells cannot be deleted');
end;

procedure TGridLines.Insert(AIndex: Integer; const AText: string);
begin
  raise EInvalidOperation.Create('a row or column of a grid: no cell can be inserted');
end;

initialization
  RegisterClasses([TStringGrid, TDrawGrid]);

end.
