unit DelphiGrid;

{ Delphi's TStringGrid and TDrawGrid for a converted project, on the platform's TGrid. lumi migrate puts it into the
  project; it is the project's from then on.

  Delphi's grid counts its titles as rows: row 0 is the first fixed row. TGrid has a header, and its rows are the data.
  Here the rows are Delphi's: with FixedRows, row 0 is the header and row 1 the first row of data. Columns, sorting,
  export and the rest of TGrid are there as well: Columns[I], and the rows of its own events, are TGrid's.

  Not the same: OnDrawCell is not asked for the header. SetEditText is told once, when the editor closes, not at each key;
  Esc leaves the cell as it was. A column that is made a list, a number with buttons or a date (Columns[I].EditorKind,
  ColumnType) keeps TGrid's editor: InplaceEditor is for the cells that are text.

  The mouse: the fixed cells are not selected. goColMoving and goRowMoving let the user drag columns by their title and rows
  by their fixed cells, goColSizing and goRowSizing let them be sized there; they are sized while the mouse moves, so
  ColWidthsChanged and RowHeightsChanged come more than once. With goRowMoving, Alt+Up and Alt+Down move the row as well.
  Rows are not moved while the grid is sorted, filtered or grouped.

  FGridState is what the pressed mouse does. A grid of the project's own may write gsNormal into it: the drag that goes on
  is dropped at the next mouse message, before it does anything more. Anything else that is written starts nothing, and is
  what the mouse does again at the next message. }

interface

uses
  Winapi.Windows, System.Classes, System.SysUtils, System.Types, System.UITypes, System.Generics.Collections, Vcl.Graphics, Vcl.Direct2D,
  Winapi.Messages, Vcl.WinControls, Vcl.WinForms, Vcl.Controls, Vcl.Edit, Vcl.Mask, Vcl.Grid, Vcl.GridEditors;

type
  TGridOption = (goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRangeSelect, goDrawFocusSelected, goRowSizing,
    goColSizing, goRowMoving, goColMoving, goEditing, goTabs, goRowSelect, goAlwaysShowEditor, goThumbTracking, goFixedColClick,
    goFixedRowClick, goFixedHotTrack, goFixedRowDefAlign);
  TGridOptions = set of TGridOption;
  TGridDrawingStyle = (gdsClassic, gdsThemed, gdsGradient);
  { the platform's: TDBGrid.OnDrawColumnCell has it too }
  TGridDrawStateKind = Vcl.Grid.TGridDrawStateKind;
  TGridDrawState = Vcl.Grid.TGridDrawState;
  { what the pressed mouse does }
  TGridState = (gsNormal, gsSelecting, gsRowSizing, gsColSizing, gsRowMoving, gsColMoving);
  TGridCoord = record
    X, Y: Integer;
  end;
  TGetExtentsFunc = function(Index: Longint): Integer of object;
  { where the columns, or the rows, are on the window, in its pixels. The lines are within the cells here:
    EffectiveLineWidth is 0 }
  TGridAxisDrawInfo = record
    EffectiveLineWidth: Integer;
    { the end of the fixed cells, of those that are seen, and of the window for them }
    FixedBoundary: Integer;
    GridBoundary: Integer;
    GridExtent: Integer;
    LastFullVisibleCell: Longint;
    FullVisBoundary: Integer;
    FixedCellCount: Integer;
    FirstGridCell: Integer;
    GridCellCount: Integer;
    GetExtent: TGetExtentsFunc;
  end;
  TGridDrawInfo = record
    Horz, Vert: TGridAxisDrawInfo;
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
  TFixedCellClickEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;
  TMovedEvent = procedure(Sender: TObject; FromIndex, ToIndex: Integer) of object;

  TDrawGrid = class;

const
  MaxShortInt = High(ShortInt);

type
  { Delphi's editor of a cell. A project's own descends from it, and its grid makes it in CreateEditor. The keys that move
    or close go to the grid's KeyDown and KeyPress first, as in Delphi }
  TInplaceEdit = class(TCustomMaskEdit, IGridInplaceEditor)
  private
    FGrid: TDrawGrid;
    procedure Place(const ALoc: TRect);
    function GetTyped: string;
    procedure SetTyped(const AValue: string);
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
    { written while a cell is edited, it is what was typed: the cell has it when the editor closes, and SetEditText is told }
    property EditText: string read GetTyped write SetTyped;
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
    FDrawingStyle: TGridDrawingStyle;
    FOptions: TGridOptions;
    FBorderStyle: TBorderStyle;
    FFixedRows: Integer;
    FGridLineWidth: Integer;
    FDefaultDrawing: Boolean;
    FDrawn: TBitmap;
    { what the cells look like so far: Paint of a class may call the inherited one again to draw over the first time }
    FPainted: TBitmap;
    FPaintCount: Integer;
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
    FOnColumnMoved, FOnRowMoved: TMovedEvent;
    FOnFixedCellClick: TFixedCellClickEvent;
    { False while the grid under this one is made or taken apart: a descendant's WndProc asks in between, and as Delphi's
      the grid answers with zeros }
    FIsMade: Boolean;
    FAreSizesKnown: Boolean;
    FKnownRowCount: Integer;
    FKnownWidths: TArray<Integer>;
    FIsMovingColumn, FAreHeightsHeld: Boolean;
    FIsFixedPressed: Boolean;
    FPressedCell: TGridCoord;
    FShowsSizing: Boolean;
    FCursorBefore: TCursor;
    procedure SettleState;
    function ColExtent(AIndex: Longint): Integer;
    function RowExtent(AIndex: Longint): Integer;
    procedure CheckMoved(AIndex, AFirst, ACount: Integer);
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
    function GetFixedCols: Integer;
    procedure SetFixedCols(AValue: Integer);
    procedure SetFixedRows(AValue: Integer);
    function GetColor: TColor;
    procedure SetColor(AValue: TColor);
    function GetFixedColor: TColor;
    procedure SetFixedColor(AValue: TColor);
    function GetLeftCol: Integer;
    procedure SetLeftCol(AValue: Integer);
    procedure SetOptions(AValue: TGridOptions);
    procedure SetBorderStyle(AValue: TBorderStyle);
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
    function GetScrollBars: TScrollStyle;
    procedure SetScrollBars(AValue: TScrollStyle);
    procedure TellText(Sender: TObject; ACol, ADataRow: Integer; const AOldValue, ANewValue: string);
    procedure SetOnDrawCell(AValue: TDrawCellEvent);
    procedure SetDefaultDrawing(AValue: Boolean);
    procedure SetColWidthsText(const AValue: string);
    procedure SetRowHeightsText(const AValue: string);
  protected
    { see above }
    FGridState: TGridState;
    function TextOf(ACol, ARow: Integer): string; virtual;
    { what is kept beside the cells moves with them }
    procedure CellsMoved(AIsRow: Boolean; AFrom, ATo: Integer); virtual;
    procedure PointerActionStarted; override;
    procedure CancelPointerTracking; override;
    function DoExtraMouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer): Boolean; override;
    function DoExtraMouseMove(AShift: TShiftState; AX, AY: Integer): Boolean; override;
    procedure DoExtraMouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function CanMoveColumn(ACol: Integer): Boolean; override;
    function FindInsertCol(AX: Integer): Integer; override;
    procedure MoveColumn(FromIndex, ToIndex: Integer); override;
    procedure RowWasMoved(AFrom, ATo: Integer); override;
    procedure RowHeightWasSet(ARow: Integer); override;
    procedure LayoutMayHaveChanged; override;
    { Delphi's. After a column or a row was moved, by the user or in code: the current cell and Objects went along }
    procedure ColumnMoved(FromIndex, ToIndex: Longint); virtual;
    procedure RowMoved(FromIndex, ToIndex: Longint); virtual;
    { after widths, heights or counts are others than before; once for all of a BeginUpdate }
    procedure ColWidthsChanged; virtual;
    procedure RowHeightsChanged; virtual;
    procedure SizeChanged(OldColCount, OldRowCount: Longint); virtual;
    procedure FixedCellClick(ACol, ARow: Longint); virtual;
    { what a press at X, Y would size: State is gsColSizing or gsRowSizing, and Index the column or the row. Asked when the
      mouse is pressed, and for the cursor when it moves. SizingPos is the edge and SizingOfs its distance from the mouse;
      changing these two does nothing }
    procedure CalcSizingState(X, Y: Integer; var State: TGridState; var Index: Longint; var SizingPos, SizingOfs: Integer;
      var FixedInfo: TGridDrawInfo); virtual;
    procedure CalcDrawInfo(var DrawInfo: TGridDrawInfo);
    { makes the cell the current one if SelectCell lets it. Without MoveAnchor the selection reaches from where it began to
      the cell (goRangeSelect); without Show the grid does not scroll to it }
    procedure MoveColRow(ACol, ARow: Longint; MoveAnchor, Show: Boolean);
    { the same, seen, and a click }
    procedure FocusCell(ACol, ARow: Longint; MoveAnchor: Boolean);
    { opens the editor with a character in place of the text }
    procedure ShowEditorChar(Ch: Char);
    procedure InvalidateCol(ACol: Longint);
    { of the columns and the rows that are seen, within the window }
    function GetGridWidth: Integer;
    function GetGridHeight: Integer;
    property GridWidth: Integer read GetGridWidth;
    property GridHeight: Integer read GetGridHeight;
    procedure DoSelectionChanged; override;
    procedure TopRowChanged; override;
    { Delphi's, for a grid of the project's own that overrides them. Each asks its event }
    function SelectCell(ACol, ARow: Integer): Boolean; virtual;
    procedure DrawCell(ACol, ARow: Integer; ARect: TRect; AState: TGridDrawState); virtual;
    procedure PaintWindow(DC: HDC); override;
    procedure Paint; override;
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
    { Delphi turns the axes round with it while it draws from right to left. TGrid does not draw that way: with True or
      False, nothing happens }
    procedure ChangeGridOrientation(RightToLeftOrientation: Boolean);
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
    { False while the grid is sorted, filtered or grouped. The titles are no row that can be moved }
    function MoveRow(FromIndex, ToIndex: Longint): Boolean; reintroduce;
    procedure InvalidateCell(ACol, ARow: Integer); reintroduce;
    procedure InvalidateRow(ARow: Integer); reintroduce;
    property GridState: TGridState read FGridState;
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
    { a bar is there when there is something to scroll; without it the keys and the wheel still do }
    property ScrollBars: TScrollStyle read GetScrollBars write SetScrollBars default ssBoth;
    { a line around the grid, over the edge of its cells: they stay where they are without it }
    property BorderStyle: TBorderStyle read FBorderStyle write SetBorderStyle default bsSingle;
    { before what follows from them }
    property DefaultColWidth: Integer read GetDefaultColWidth write SetDefaultColWidth default 64;
    property DefaultRowHeight: Integer read GetDefaultRowHeight write SetDefaultRowHeight default 24;
    property FixedCols: Integer read GetFixedCols write SetFixedCols default 1;
    property FixedRows: Integer read FFixedRows write SetFixedRows default 1;
    { 0: no lines; they are a point wide otherwise }
    property GridLineWidth: Integer read FGridLineWidth write SetGridLineWidth default 1;
    property ColCount: Integer read GetColCount write SetColCount default 5;
    property RowCount: Integer read GetRowCount write SetRowCount default 5;
    { ColWidths and RowHeights as the form keeps them: numbers, from the first on }
    property ColWidthsText: string write SetColWidthsText;
    property RowHeightsText: string write SetRowHeightsText;
    property DefaultDrawing: Boolean read FDefaultDrawing write SetDefaultDrawing default True;
    { kept: the grid is drawn in the style of the platform whatever it says }
    property DrawingStyle: TGridDrawingStyle read FDrawingStyle write FDrawingStyle default gdsThemed;
    property Options: TGridOptions read FOptions write SetOptions default [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRangeSelect];
    property OnDrawCell: TDrawCellEvent read FOnDrawCell write SetOnDrawCell;
    property OnSelectCell: TSelectCellEvent read FOnSelectCell write FOnSelectCell;
    property OnGetEditMask: TGetEditEvent read FOnGetEditMask write FOnGetEditMask;
    property OnGetEditText: TGetEditEvent read FOnGetEditText write FOnGetEditText;
    property OnSetEditText: TSetEditEvent read FOnSetEditText write FOnSetEditText;
    property OnTopLeftChanged: TNotifyEvent read FOnTopLeftChanged write FOnTopLeftChanged;
    property OnColumnMoved: TMovedEvent read FOnColumnMoved write FOnColumnMoved;
    property OnRowMoved: TMovedEvent read FOnRowMoved write FOnRowMoved;
    { with goFixedColClick for the fixed columns, goFixedRowClick for the titles; a press that drags is no click }
    property OnFixedCellClick: TFixedCellClickEvent read FOnFixedCellClick write FOnFixedCellClick;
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
    procedure CellsMoved(AIsRow: Boolean; AFrom, ATo: Integer); override;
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

function TInplaceEdit.GetTyped: string;
begin
  Result := inherited EditText;
end;

procedure TInplaceEdit.SetTyped(const AValue: string);
begin
  Text := AValue;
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
  FIsMade := True;
  FDefaultDrawing := True;
  FBorderStyle := bsSingle;
  FLastCol := -1;
  inherited DefaultColWidth := 64;
  FixedCols := 1;
  FFixedRows := 1;
  Indicator.SelectColumnOnHeaderClick := False;
  HookDrawing;
  inherited OnEdit := AskText;
  inherited OnEditCommitted := TellText;
  FGridLineWidth := 1;
  SetOptions([goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRangeSelect]);
  ColCount := 5;
  RowCount := 5;
  inherited Col := 1;
  LayoutMayHaveChanged;
  FAreSizesKnown := True;
end;

destructor TDrawGrid.Destroy;
begin
  FIsMade := False;
  FDrawn.Free;
  FPainted.Free;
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
  if not FIsMade then
    Exit(0);
  Result := inherited Col;
end;

procedure TDrawGrid.SetCol(AValue: Integer);
begin
  if MaySelect(AValue, Row) then
    inherited Col := AValue;
end;

function TDrawGrid.GetColCount: Integer;
begin
  if not FIsMade then
    Exit(0);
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

{ a column of no width, or of -1, is one that is not seen; behind the last one Delphi answers with the default }
function TDrawGrid.GetColWidth(ACol: Integer): Integer;
begin
  if not FIsMade then
    Exit(0);
  if (ACol < 0) or (ACol >= Columns.Count) then
    Exit(DefaultColWidth);
  Result := if Columns[ACol].Visible then Columns[ACol].Width else 0;
end;

procedure TDrawGrid.SetColWidth(ACol, AValue: Integer);
begin
  if (ACol < 0) or (ACol >= Columns.Count) then
    Exit;
  BeginUpdate;
  try
    Columns[ACol].Visible := AValue > 0;
    if AValue > 0 then
      Columns[ACol].Width := AValue;
  finally
    EndUpdate;
  end;
end;

function TDrawGrid.GetDefaultColWidth: Integer;
begin
  if not FIsMade then
    Exit(0);
  Result := inherited DefaultColWidth;
end;

procedure TDrawGrid.SetDefaultColWidth(AValue: Integer);
begin
  inherited DefaultColWidth := AValue;
  BeginUpdate;
  try
    for var I := 0 to Columns.Count - 1 do
      ColWidths[I] := AValue;
  finally
    EndUpdate;
  end;
end;

function TDrawGrid.GetDefaultRowHeight: Integer;
begin
  if not FIsMade then
    Exit(0);
  Result := inherited DefaultRowHeight;
end;

procedure TDrawGrid.SetDefaultRowHeight(AValue: Integer);
begin
  if (AValue = DefaultRowHeight) and (AValue = HeaderHeight) then
    Exit;
  inherited DefaultRowHeight := AValue;
  HeaderHeight := AValue;
  if FAreSizesKnown then
    RowHeightsChanged;
end;

function TDrawGrid.GetFixedCols: Integer;
begin
  Result := if FIsMade then inherited FixedCols else 0;
end;

{ the current cell is the first one that is not fixed, as after Delphi's }
procedure TDrawGrid.SetFixedCols(AValue: Integer);
begin
  if AValue = FixedCols then
    Exit;
  inherited FixedCols := AValue;
  if (AValue >= 0) and (AValue < Columns.Count) then
    inherited Col := AValue;
end;

procedure TDrawGrid.SetFixedRows(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  if AValue = FFixedRows then
    Exit;
  { the count stays: a row more or less of it is the header }
  var Count := RowCount;
  BeginUpdate;
  try
    FFixedRows := AValue;
    ShowHeader := AValue > 0;
    inherited FixedRows := if AValue > 0 then AValue - 1 else 0;
    RowCount := Count;
  finally
    EndUpdate;
  end;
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
  if not FIsMade then
    Exit(0);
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

procedure TDrawGrid.SetBorderStyle(AValue: TBorderStyle);
begin
  if FBorderStyle = AValue then
    Exit;
  FBorderStyle := AValue;
  SetOptions(FOptions);
end;

procedure TDrawGrid.SetOptions(AValue: TGridOptions);
begin
  FDrawingStyle := gdsThemed;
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
  if FBorderStyle = bsSingle then
    Include(Ours, goBorder);
  if not FDefaultDrawing then
    Include(Ours, goHideFocusRect);
  inherited Options := Ours;
  RowResizable := goRowSizing in AValue;
  AllowRowMove := goRowMoving in AValue;
  SelectionMode := if goRowSelect in AValue then smRow else if goRangeSelect in AValue then smRange else smCell;
end;

procedure TDrawGrid.SetGridLineWidth(AValue: Integer);
begin
  FGridLineWidth := AValue;
  SetOptions(FOptions);
end;

function TDrawGrid.GetRow: Integer;
begin
  if not FIsMade then
    Exit(0);
  Result := inherited Row + HeaderRows;
end;

procedure TDrawGrid.SetRow(AValue: Integer);
begin
  if MaySelect(Col, AValue) then
    inherited Row := AValue - HeaderRows;
end;

function TDrawGrid.GetRowCount: Integer;
begin
  if not FIsMade then
    Exit(0);
  Result := inherited RowCount + HeaderRows;
end;

procedure TDrawGrid.SetRowCount(AValue: Integer);
begin
  inherited RowCount := AValue - HeaderRows;
end;

function TDrawGrid.GetRowHeight(ARow: Integer): Integer;
begin
  if not FIsMade then
    Exit(0);
  Result := if ARow < HeaderRows then HeaderHeight else ActualRowHeight[ARow - HeaderRows];
end;

procedure TDrawGrid.SetRowHeight(ARow, AValue: Integer);
begin
  if ARow >= HeaderRows then
    ActualRowHeight[ARow - HeaderRows] := AValue
  else
  if AValue <> HeaderHeight then
  begin
    HeaderHeight := AValue;
    RowHeightWasSet(-1);
  end;
end;

function TDrawGrid.GetSelection: TGridRect;
begin
  if not FIsMade then
    Exit(Default(TGridRect));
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
  if not FIsMade then
    Exit(0);
  Result := inherited TopRow + HeaderRows;
end;

procedure TDrawGrid.SetTopRow(AValue: Integer);
begin
  inherited TopRow := AValue - HeaderRows;
end;

function TDrawGrid.GetVisibleColCount: Integer;
begin
  if not FIsMade then
    Exit(0);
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
  if not FIsMade then
    Exit(0);
  Result := inherited VisibleRowCount;
  if (Result = 0) and (inherited RowCount > inherited FixedRows) then
    Result := 1;
end;

function TDrawGrid.CellRect(ACol, ARow: Integer): TRect;
begin
  if not FIsMade then
    Exit(Default(TRect));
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
  if not FIsMade then
  begin
    ACol := -1;
    ARow := -1;
    Exit;
  end;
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
  if not FIsMade then
    Exit(Default(TGridCoord));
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
  BeginUpdate;
  try
    for var I := 0 to High(Numbers) do
      ColWidths[I] := Numbers[I];
  finally
    EndUpdate;
  end;
end;

procedure TDrawGrid.SetRowHeightsText(const AValue: string);
begin
  var Numbers := NumbersIn(AValue);
  if Numbers = nil then
    Exit;
  FAreHeightsHeld := True;
  try
    for var I := 0 to High(Numbers) do
      if I < RowCount then
        RowHeights[I] := Numbers[I];
  finally
    FAreHeightsHeld := False;
  end;
  RowHeightsChanged;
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

{ ---- moving, sizing and the pressed mouse ---- }

function MovedIndex(AIndex, AFrom, ATo: Integer): Integer;
begin
  Result := AIndex;
  if AIndex = AFrom then
    Result := ATo
  else
  if (AIndex > AFrom) and (AIndex <= ATo) then
    Dec(Result)
  else
  if (AIndex < AFrom) and (AIndex >= ATo) then
    Inc(Result);
end;

procedure TDrawGrid.CellsMoved(AIsRow: Boolean; AFrom, ATo: Integer);
begin
end;

procedure TDrawGrid.CheckMoved(AIndex, AFirst, ACount: Integer);
begin
  if (AIndex < AFirst) or (AIndex >= ACount) then
    raise EInvalidOperation.CreateFmt('%s: %d is no column or row that can be moved to or from', [Name, AIndex]);
end;

procedure TDrawGrid.ColumnMoved(FromIndex, ToIndex: Longint);
begin
  if Assigned(FOnColumnMoved) then
    FOnColumnMoved(Self, FromIndex, ToIndex);
end;

procedure TDrawGrid.RowMoved(FromIndex, ToIndex: Longint);
begin
  if Assigned(FOnRowMoved) then
    FOnRowMoved(Self, FromIndex, ToIndex);
end;

procedure TDrawGrid.ColWidthsChanged;
begin
end;

procedure TDrawGrid.RowHeightsChanged;
begin
end;

procedure TDrawGrid.SizeChanged(OldColCount, OldRowCount: Longint);
begin
end;

procedure TDrawGrid.FixedCellClick(ACol, ARow: Longint);
begin
  if Assigned(FOnFixedCellClick) then
    FOnFixedCellClick(Self, ACol, ARow);
end;

{ dragged, moved in code, or undone: all of it comes here }
procedure TDrawGrid.MoveColumn(FromIndex, ToIndex: Integer);
begin
  if FromIndex = ToIndex then
    Exit;
  CheckMoved(FromIndex, 0, Columns.Count);
  CheckMoved(ToIndex, 0, Columns.Count);
  var Column := Columns[FromIndex];
  FIsMovingColumn := True;
  try
    inherited;
  finally
    FIsMovingColumn := False;
  end;
  { the text that is being edited was refused: nothing was moved }
  if Columns[ToIndex] <> Column then
    Exit;
  FLastCol := MovedIndex(FLastCol, FromIndex, ToIndex);
  CellsMoved(False, FromIndex, ToIndex);
  ColumnMoved(FromIndex, ToIndex);
  LayoutMayHaveChanged;
end;

function TDrawGrid.MoveRow(FromIndex, ToIndex: Longint): Boolean;
begin
  Result := FromIndex = ToIndex;
  if Result then
    Exit;
  CheckMoved(FromIndex, HeaderRows, RowCount);
  CheckMoved(ToIndex, HeaderRows, RowCount);
  HideEditor;
  if IsEditing then
    Exit;
  AllowRowMove := True;
  try
    Result := inherited MoveRow(FromIndex - HeaderRows, ToIndex - HeaderRows);
  finally
    AllowRowMove := goRowMoving in FOptions;
  end;
end;

{ TGrid makes the moved row the current one: here the current cell stays on its row }
procedure TDrawGrid.RowWasMoved(AFrom, ATo: Integer);
begin
  inherited;
  FLastRow := MovedIndex(FLastRow, AFrom, ATo);
  if FLastRow < inherited RowCount then
    MoveCurrentTo(inherited Col, FLastRow, False, False);
  CellsMoved(True, AFrom + HeaderRows, ATo + HeaderRows);
  RowMoved(AFrom + HeaderRows, ATo + HeaderRows);
  { they went with the rows }
  var First := if AFrom < ATo then AFrom else ATo;
  var Last := if AFrom < ATo then ATo else AFrom;
  for var I := First + 1 to Last do
    if ActualRowHeight[I] <> ActualRowHeight[First] then
    begin
      RowHeightsChanged;
      Break;
    end;
end;

procedure TDrawGrid.RowHeightWasSet(ARow: Integer);
begin
  inherited;
  if FAreSizesKnown and not FAreHeightsHeld then
    RowHeightsChanged;
end;

procedure TDrawGrid.LayoutMayHaveChanged;
begin
  inherited;
  if FIsMovingColumn or (csDestroying in ComponentState) then
    Exit;
  var OldColCount := Length(FKnownWidths);
  var OldRowCount := FKnownRowCount;
  var AreWidthsOther := False;
  for var I := 0 to Columns.Count - 1 do
    if (I < OldColCount) and (FKnownWidths[I] <> ColWidths[I]) then
    begin
      AreWidthsOther := True;
      Break;
    end;
  var IsSizeOther := (OldColCount <> Columns.Count) or (OldRowCount <> RowCount);
  if not AreWidthsOther and not IsSizeOther then
    Exit;
  { known before it is told: a method that changes them again is told of its own change only }
  FKnownRowCount := RowCount;
  SetLength(FKnownWidths, Columns.Count);
  for var I := 0 to Columns.Count - 1 do
    FKnownWidths[I] := ColWidths[I];
  if not FAreSizesKnown then
    Exit;
  if IsSizeOther then
    SizeChanged(OldColCount, OldRowCount);
  if AreWidthsOther then
    ColWidthsChanged;
end;

function StateOf(AAction: TGridPointerAction): TGridState;
begin
  case AAction of
    gpaSelectCells:
      Result := gsSelecting;
    gpaSizeColumn:
      Result := gsColSizing;
    gpaSizeRow:
      Result := gsRowSizing;
    gpaMoveColumn:
      Result := gsColMoving;
    gpaMoveRow:
      Result := gsRowMoving;
  else
    Result := gsNormal;
  end;
end;

procedure TDrawGrid.PointerActionStarted;
begin
  inherited;
  FGridState := StateOf(PointerAction);
end;

procedure TDrawGrid.CancelPointerTracking;
begin
  if PointerAction <> gpaNone then
    Cursor := crDefault;
  inherited;
  FGridState := gsNormal;
  FIsFixedPressed := False;
end;

{ gsNormal, written by a grid of the project's own while the mouse drags: the drag ends here }
procedure TDrawGrid.SettleState;
begin
  if (FGridState = gsNormal) and (PointerAction <> gpaNone) then
    CancelPointerTracking;
  FGridState := StateOf(PointerAction);
end;

function TDrawGrid.ColExtent(AIndex: Longint): Integer;
begin
  Result := ScaleValue(ColWidths[AIndex]);
end;

function TDrawGrid.RowExtent(AIndex: Longint): Integer;
begin
  Result := if AIndex < HeaderRows then ScaleValue(HeaderHeight) else inherited CellRect(0, AIndex - HeaderRows).Height;
  { a row that is not seen has no rectangle }
  if Result = 0 then
    Result := ScaleValue(RowHeights[AIndex]);
end;

procedure TDrawGrid.CalcDrawInfo(var DrawInfo: TGridDrawInfo);

  procedure Fill(var AAxis: TGridAxisDrawInfo);
  begin
    AAxis.EffectiveLineWidth := 0;
    AAxis.GridBoundary := AAxis.FixedBoundary;
    AAxis.FullVisBoundary := AAxis.FixedBoundary;
    AAxis.LastFullVisibleCell := AAxis.FirstGridCell;
    for var I := AAxis.FirstGridCell to AAxis.GridCellCount - 1 do
    begin
      var CellEnd := AAxis.GridBoundary + AAxis.GetExtent(I);
      if CellEnd > AAxis.GridExtent then
      begin
        AAxis.GridBoundary := AAxis.GridExtent;
        Break;
      end;
      AAxis.GridBoundary := CellEnd;
      AAxis.FullVisBoundary := CellEnd;
      AAxis.LastFullVisibleCell := I;
    end;
  end;

begin
  DrawInfo.Horz.GetExtent := ColExtent;
  DrawInfo.Horz.FixedCellCount := FixedCols;
  DrawInfo.Horz.FirstGridCell := LeftCol;
  DrawInfo.Horz.GridCellCount := ColCount;
  DrawInfo.Horz.GridExtent := GetDataRight;
  DrawInfo.Horz.FixedBoundary := IndicatorOffset;
  for var I := 0 to FixedCols - 1 do
    if I < ColCount then
      Inc(DrawInfo.Horz.FixedBoundary, ColExtent(I));
  Fill(DrawInfo.Horz);

  DrawInfo.Vert.GetExtent := RowExtent;
  DrawInfo.Vert.FixedCellCount := FFixedRows;
  DrawInfo.Vert.FirstGridCell := TopRow;
  DrawInfo.Vert.GridCellCount := RowCount;
  DrawInfo.Vert.GridExtent := DataBottom;
  DrawInfo.Vert.FixedBoundary := FixedRowsTop;
  for var I := HeaderRows to FFixedRows - 1 do
    if I < RowCount then
      Inc(DrawInfo.Vert.FixedBoundary, RowExtent(I));
  Fill(DrawInfo.Vert);
end;

function TDrawGrid.GetGridWidth: Integer;
begin
  if not FIsMade then
    Exit(0);
  var Info: TGridDrawInfo;
  CalcDrawInfo(Info);
  Result := Info.Horz.GridBoundary;
end;

function TDrawGrid.GetGridHeight: Integer;
begin
  if not FIsMade then
    Exit(0);
  var Info: TGridDrawInfo;
  CalcDrawInfo(Info);
  Result := Info.Vert.GridBoundary;
end;

procedure TDrawGrid.CalcSizingState(X, Y: Integer; var State: TGridState; var Index: Longint; var SizingPos, SizingOfs: Integer;
  var FixedInfo: TGridDrawInfo);
begin
  State := gsNormal;
  Index := -1;
  SizingPos := 0;
  SizingOfs := 0;
  if (goColSizing in FOptions) and (HeaderRows > 0) and (X > FixedInfo.Horz.FixedBoundary) and (Y < FixedInfo.Vert.FixedBoundary) then
  begin
    { the fixed rows below the titles are no header of TGrid's, their edges are the same }
    var Found := ColResizeEdgeAt(X, if Y < FixedRowsTop then Y else FixedRowsTop - 1);
    if Found < FixedCols then
      Exit;
    State := gsColSizing;
    Index := Found;
    SizingPos := CellRect(Found, 0).Right;
    SizingOfs := SizingPos - X;
  end
  else
  if (goRowSizing in FOptions) and (X < FixedInfo.Horz.FixedBoundary) and (Y > FixedInfo.Vert.FixedBoundary) and (Y < FixedInfo.Vert.GridExtent) then
  begin
    var RowEnd := FixedInfo.Vert.FixedBoundary;
    for var I := FixedInfo.Vert.FirstGridCell to FixedInfo.Vert.GridCellCount - 1 do
    begin
      Inc(RowEnd, FixedInfo.Vert.GetExtent(I));
      if RowEnd > Y + ScaleValue(4) then
        Exit;
      if RowEnd < Y - ScaleValue(4) then
        Continue;
      State := gsRowSizing;
      Index := I;
      SizingPos := RowEnd;
      SizingOfs := RowEnd - Y;
      Exit;
    end;
  end;
end;

{ the fixed cells are what the user sizes and moves columns and rows by. The titles that nothing is done to here are TGrid's
  header: it sorts and filters if the project turned that on }
function TDrawGrid.DoExtraMouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer): Boolean;
begin
  FIsFixedPressed := False;
  Result := inherited;
  if Result or (AButton <> mbLeft) or (csDesigning in ComponentState) or (AX >= GetDataRight) or (AY >= DataBottom) then
    Exit;

  var Info: TGridDrawInfo;
  CalcDrawInfo(Info);
  var State := gsNormal;
  var Index, EdgePos, EdgeDistance: Integer;
  CalcSizingState(AX, AY, State, Index, EdgePos, EdgeDistance, Info);
  if (State = gsColSizing) and (Index >= 0) and (Index < Columns.Count) then
  begin
    StartSizingColumn(Index, AX);
    Exit(True);
  end;
  if (State = gsRowSizing) and (Index >= HeaderRows) and (Index < RowCount) then
  begin
    StartSizingRow(Index - HeaderRows, AY);
    Exit(True);
  end;

  var Cell := MouseCoord(AX, AY);
  if (Cell.X < 0) or ((Cell.X >= FixedCols) and (Cell.Y >= FFixedRows)) then
    Exit;
  { one that is checked or pushed is no title }
  if (Cell.Y >= HeaderRows) and (Columns[Cell.X].EditorKind in [ekCheckBox, ekButton]) then
    Exit;
  FIsFixedPressed := True;
  FPressedCell := Cell;
  if Cell.Y >= FFixedRows then
  begin
    if (goRowMoving in FOptions) and CanMoveRows then
      StartMovingRow(Cell.Y - HeaderRows);
    Exit(True);
  end;
  { TGrid would size a column here that is not to be sized }
  if (Cell.Y >= HeaderRows) or (ColResizeEdgeAt(AX, AY) >= 0) then
  begin
    if CanMoveColumn(Cell.X) then
      StartMovingColumn(Cell.X, AX, AY);
    Result := True;
  end;
end;

function TDrawGrid.DoExtraMouseMove(AShift: TShiftState; AX, AY: Integer): Boolean;
begin
  SettleState;
  Result := inherited;
  if Result or (csDesigning in ComponentState) then
    Exit;
  case PointerAction of
    gpaMoveRow:
      begin
        { not among the fixed rows }
        var Cell := MouseCoord(AX, AY);
        Result := (Cell.Y >= 0) and (Cell.Y < FFixedRows);
      end;
    gpaNone:
      begin
        var Info: TGridDrawInfo;
        CalcDrawInfo(Info);
        var State := gsNormal;
        var Index, EdgePos, EdgeDistance: Integer;
        CalcSizingState(AX, AY, State, Index, EdgePos, EdgeDistance, Info);
        if State in [gsColSizing, gsRowSizing] then
        begin
          if not FShowsSizing then
            FCursorBefore := Cursor;
          FShowsSizing := True;
          Cursor := if State = gsColSizing then crHSplit else crVSplit;
          Exit(True);
        end;
        if FShowsSizing then
        begin
          FShowsSizing := False;
          Cursor := FCursorBefore;
        end;
        { TGrid would show that a column can be sized here }
        Result := ColResizeEdgeAt(AX, AY) >= 0;
      end;
  end;
end;

procedure TDrawGrid.DoExtraMouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  SettleState;
  inherited;
end;

procedure TDrawGrid.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  var IsClick := FIsFixedPressed and (Button = mbLeft) and (PointerAction = gpaNone);
  FIsFixedPressed := False;
  try
    if IsClick then
    begin
      var Cell := MouseCoord(X, Y);
      if (Cell.X = FPressedCell.X) and (Cell.Y = FPressedCell.Y) and
         (((goFixedColClick in FOptions) and (Cell.X < FixedCols)) or ((goFixedRowClick in FOptions) and (Cell.Y < FFixedRows))) then
        FixedCellClick(Cell.X, Cell.Y);
    end;
    inherited;
  finally
    FGridState := gsNormal;
  end;
end;

function TDrawGrid.CanMoveColumn(ACol: Integer): Boolean;
begin
  Result := inherited CanMoveColumn(ACol) and (goColMoving in FOptions) and (ACol >= FixedCols);
end;

{ not among the fixed columns }
function TDrawGrid.FindInsertCol(AX: Integer): Integer;
begin
  Result := inherited FindInsertCol(AX);
  if Result < FixedCols then
    Result := FixedCols;
end;

procedure TDrawGrid.MoveColRow(ACol, ARow: Longint; MoveAnchor, Show: Boolean);
begin
  if (ACol < 0) or (ACol >= ColCount) or (ARow < 0) or (ARow >= RowCount) then
    raise EInvalidOperation.CreateFmt('%s: there is no cell %d, %d', [Name, ACol, ARow]);
  { the titles are no cells of TGrid's }
  if (ARow < HeaderRows) or not MaySelect(ACol, ARow) then
    Exit;
  MoveCurrentTo(if goRowSelect in FOptions then FixedCols else ACol, ARow - HeaderRows, not MoveAnchor, Show);
  FLastCol := inherited Col;
  FLastRow := inherited Row;
end;

procedure TDrawGrid.FocusCell(ACol, ARow: Longint; MoveAnchor: Boolean);
begin
  MoveColRow(ACol, ARow, MoveAnchor, True);
  Click;
end;

procedure TDrawGrid.ShowEditorChar(Ch: Char);
begin
  ShowEditor;
  if IsEditing and Assigned(FInplaceEdit) and FInplaceEdit.Visible then
  begin
    FInplaceEdit.SelectAll;
    PostMessage(FInplaceEdit.Handle, WM_CHAR, Ord(Ch), 0);
  end;
end;

procedure TDrawGrid.InvalidateCell(ACol, ARow: Integer);
begin
  if ARow < HeaderRows then
    Invalidate
  else
    inherited InvalidateCell(ACol, ARow - HeaderRows);
end;

procedure TDrawGrid.InvalidateRow(ARow: Integer);
begin
  if ARow < HeaderRows then
    Invalidate
  else
    inherited InvalidateRow(ARow - HeaderRows);
end;

{ the window is drawn as a whole }
procedure TDrawGrid.InvalidateCol(ACol: Longint);
begin
  if (ACol >= 0) and (ACol < Columns.Count) and Columns[ACol].Visible then
    Invalidate;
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

procedure TDrawGrid.SetDefaultDrawing(AValue: Boolean);
begin
  if FDefaultDrawing = AValue then
    Exit;
  FDefaultDrawing := AValue;
  SetOptions(FOptions);
  Invalidate;
end;

procedure TDrawGrid.PaintWindow(DC: HDC);
begin
  FPaintCount := 0;
  inherited;
end;

procedure TDrawGrid.Paint;
begin
  Inc(FPaintCount);
  inherited;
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
    if FDefaultDrawing then
    begin
      Target.Font.Color := if gdSelected in State then Colors.SelectionFont else Colors.FontColor;
      Target.Brush.Color := if gdFixed in State then Colors.HeaderBg else if gdSelected in State then Colors.Selection else Colors.Background;
      Target.FillRect(Place);
      Target.TextRect(Place, 2, 2, TextOf(ACol, FDrawnRow));
    end
    else
    begin
      { nothing of a cell is the grid's, as in Delphi }
      Target.Font.Color := Colors.FontColor;
      Target.Brush.Color := Colors.Background;
      if (FPaintCount > 1) and Assigned(FPainted) then
        Target.CopyRect(Place, FPainted.Canvas, ARect)
      else
        Target.FillRect(Place);
    end;
    DrawCell(ACol, FDrawnRow, Place, State);
    if not FDefaultDrawing and DrawCellIsOverridden then
    begin
      if FPainted = nil then
        FPainted := TBitmap.Create;
      if (FPainted.Width < ClientWidth) or (FPainted.Height < ClientHeight) then
        FPainted.SetSize(Max(FPainted.Width, ClientWidth), Max(FPainted.Height, ClientHeight));
      FPainted.Canvas.CopyRect(ARect, Target, Place);
    end;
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
  if not FIsMade then
    Exit(False);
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

function TDrawGrid.GetScrollBars: TScrollStyle;
begin
  if HScrollBarStyle = blsNone then
    Result := if VScrollBarStyle = blsNone then ssNone else ssVertical
  else
    Result := if VScrollBarStyle = blsNone then ssHorizontal else ssBoth;
end;

{ a bar that is there keeps the style it was given }
procedure TDrawGrid.SetScrollBars(AValue: TScrollStyle);
begin
  if not (AValue in [ssHorizontal, ssBoth]) then
    HScrollBarStyle := blsNone
  else if HScrollBarStyle = blsNone then
    HScrollBarStyle := sbsAuto;
  if not (AValue in [ssVertical, ssBoth]) then
    VScrollBarStyle := blsNone
  else if VScrollBarStyle = blsNone then
    VScrollBarStyle := sbsAuto;
end;

procedure TDrawGrid.ChangeGridOrientation(RightToLeftOrientation: Boolean);
begin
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

procedure TStringGrid.CellsMoved(AIsRow: Boolean; AFrom, ATo: Integer);
begin
  inherited;
  var Pairs := FObjects.ToArray;
  FObjects.Clear;
  for var Pair in Pairs do
  begin
    var ObjectCol := Integer(Pair.Key shr 32);
    var ObjectRow := Integer(Pair.Key and $FFFFFFFF);
    if AIsRow then
      ObjectRow := MovedIndex(ObjectRow, AFrom, ATo)
    else
      ObjectCol := MovedIndex(ObjectCol, AFrom, ATo);
    FObjects.Add(KeyOf(ObjectCol, ObjectRow), Pair.Value);
  end;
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
