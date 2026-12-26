{ DelphiGrid's columns and rows moved and sized, by the mouse and in code, seen by a grid that overrides Delphi's virtual
  methods. The mouse is messages to the test's own window. }
unit GridMovingTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  DelphiGrid;
{$ENDREGION}

type
  { writes down what it is told, with the state it is told in }
  TToldGrid = class(TStringGrid)
  private
    FTold: string;
    procedure Tell(const AText: string);
  protected
    procedure ColumnMoved(FromIndex, ToIndex: Longint); override;
    procedure RowMoved(FromIndex, ToIndex: Longint); override;
    procedure ColWidthsChanged; override;
    procedure RowHeightsChanged; override;
    procedure SizeChanged(OldColCount, OldRowCount: Longint); override;
    procedure FixedCellClick(ACol, ARow: Longint); override;
    procedure CalcSizingState(X, Y: Integer; var State: TGridState; var Index: Longint; var SizingPos, SizingOfs: Integer;
      var FixedInfo: TGridDrawInfo); override;
    function DoMouseWheelDown(Shift: TShiftState; MousePos: TPoint): Boolean; override;
    function DoMouseWheelUp(Shift: TShiftState; MousePos: TPoint): Boolean; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function SelectCell(ACol, ARow: Integer): Boolean; override;
  public
    { the column that is not sized; the state MouseDown writes, if it does }
    KeptCol, ShutCol: Integer;
    IsStopping, EatsWheel: Boolean;
    LastEdge, LastDistance: Integer;
    Info: TGridDrawInfo;
    function Told: string;
    function State: TGridState;
    procedure Write(AState: TGridState);
    procedure MoveTo(ACol, ARow: Integer; AMoveAnchor, AShow: Boolean);
    procedure Focus(ACol, ARow: Integer);
    procedure MoveTheColumn(AFrom, ATo: Integer);
    procedure TypeOver(AChar: Char);
    procedure Measure;
    function Editor: TInplaceEdit;
    function SeenWidth: Integer;
    function SeenHeight: Integer;
  end;

  TGridMovingTests = class(TTestCase)
  private
    FForm: TForm;
    FGrid: TToldGrid;
    FEvents: string;
    FStateSeen: TGridState;
    FDownState: TGridState;
    procedure Press(X, Y: Integer);
    procedure Drag(X, Y: Integer);
    procedure Release(X, Y: Integer);
    procedure Hover(X, Y: Integer);
    function At(ACol, ARow: Integer): TPoint;
    procedure NoteColumn(Sender: TObject; FromIndex, ToIndex: Integer);
    procedure NoteRow(Sender: TObject; FromIndex, ToIndex: Integer);
    procedure NoteFixed(Sender: TObject; ACol, ARow: Integer);
    procedure NoteDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure NoteUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure NoteClick(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Selecting_IsAState;
    procedure Column_IsDragged;
    procedure Column_StaysWithoutTheOption;
    procedure Column_StaysAfterTheFixedOnes;
    procedure Row_IsDragged;
    procedure Row_StaysWithoutTheOption;
    procedure Row_IsNotDroppedOnTheTitles;
    procedure Column_IsSized;
    procedure Row_IsSized;
    procedure CalcSizingState_MayRefuse;
    procedure Cursor_ShowsWhatCanBeSized;
    procedure Normal_WrittenAtThePressStopsTheDrag;
    procedure Normal_WrittenDuringTheDragDropsIt;
    procedure Another_WrittenStateStartsNothing;
    procedure Moved_InCodeIsToldToo;
    procedure Moved_KeepsTheCurrentCell;
    procedure Sizes_AreToldOnce;
    procedure Wheel_GoesThroughDownAndUp;
    procedure FocusCell_SelectsAndClicks;
    procedure MoveColRow_KeepsTheAnchor;
    procedure MoveColRow_AsksSelectCell;
    procedure FixedCell_IsClicked;
    procedure ShowEditorChar_ReplacesTheText;
    procedure DrawInfo_IsWhereTheCellsAre;
  end;

implementation

{ ---- the project's grid ---- }

function NameOf(AState: TGridState): string;
begin
  case AState of
    gsNormal: Result := 'normal';
    gsSelecting: Result := 'selecting';
    gsRowSizing: Result := 'rowsizing';
    gsColSizing: Result := 'colsizing';
    gsRowMoving: Result := 'rowmoving';
    gsColMoving: Result := 'colmoving';
  end;
end;

procedure TToldGrid.Tell(const AText: string);
begin
  FTold := FTold + AText + ' ' + NameOf(FGridState) + ';';
end;

function TToldGrid.Told: string;
begin
  Result := FTold;
  FTold := '';
end;

procedure TToldGrid.ColumnMoved(FromIndex, ToIndex: Longint);
begin
  Tell(Format('col %d>%d', [FromIndex, ToIndex]));
  inherited;
end;

procedure TToldGrid.RowMoved(FromIndex, ToIndex: Longint);
begin
  Tell(Format('row %d>%d', [FromIndex, ToIndex]));
  inherited;
end;

procedure TToldGrid.ColWidthsChanged;
begin
  Tell('widths');
  inherited;
end;

procedure TToldGrid.RowHeightsChanged;
begin
  Tell('heights');
  inherited;
end;

procedure TToldGrid.SizeChanged(OldColCount, OldRowCount: Longint);
begin
  Tell(Format('size %dx%d>%dx%d', [OldColCount, OldRowCount, ColCount, RowCount]));
  inherited;
end;

procedure TToldGrid.FixedCellClick(ACol, ARow: Longint);
begin
  Tell(Format('fixed %d,%d', [ACol, ARow]));
  inherited;
end;

procedure TToldGrid.CalcSizingState(X, Y: Integer; var State: TGridState; var Index: Longint; var SizingPos, SizingOfs: Integer;
  var FixedInfo: TGridDrawInfo);
begin
  inherited;
  LastEdge := SizingPos;
  LastDistance := SizingOfs;
  if (State = gsColSizing) and (Index = KeptCol) then
    State := gsNormal;
end;

function TToldGrid.DoMouseWheelDown(Shift: TShiftState; MousePos: TPoint): Boolean;
begin
  Tell('wheel down');
  Result := inherited or EatsWheel;
end;

function TToldGrid.DoMouseWheelUp(Shift: TShiftState; MousePos: TPoint): Boolean;
begin
  Tell('wheel up');
  Result := inherited or EatsWheel;
end;

procedure TToldGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  if IsStopping then
    FGridState := gsNormal;
end;

function TToldGrid.SelectCell(ACol, ARow: Integer): Boolean;
begin
  Result := inherited SelectCell(ACol, ARow) and (ACol <> ShutCol);
end;

function TToldGrid.State: TGridState;
begin
  Result := FGridState;
end;

procedure TToldGrid.Write(AState: TGridState);
begin
  FGridState := AState;
end;

procedure TToldGrid.MoveTo(ACol, ARow: Integer; AMoveAnchor, AShow: Boolean);
begin
  MoveColRow(ACol, ARow, AMoveAnchor, AShow);
end;

procedure TToldGrid.Focus(ACol, ARow: Integer);
begin
  FocusCell(ACol, ARow, True);
end;

procedure TToldGrid.MoveTheColumn(AFrom, ATo: Integer);
begin
  MoveColumn(AFrom, ATo);
end;

procedure TToldGrid.TypeOver(AChar: Char);
begin
  ShowEditorChar(AChar);
end;

procedure TToldGrid.Measure;
begin
  CalcDrawInfo(Info);
end;

function TToldGrid.Editor: TInplaceEdit;
begin
  Result := InplaceEditor;
end;

function TToldGrid.SeenWidth: Integer;
begin
  Result := GridWidth;
end;

function TToldGrid.SeenHeight: Integer;
begin
  Result := GridHeight;
end;

{ ---- the tests ---- }

procedure TGridMovingTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 520, 340);
  FGrid := TToldGrid.Create(FForm);
  FGrid.KeptCol := -1;
  FGrid.ShutCol := -1;
  FGrid.SetBounds(0, 0, 480, 260);
  FGrid.Parent := FForm;
  FGrid.Options := FGrid.Options + [goColMoving, goRowMoving, goColSizing, goRowSizing];
  FGrid.ColCount := 5;
  FGrid.RowCount := 6;
  for var I := 0 to 4 do
    for var J := 0 to 5 do
      FGrid.Cells[I, J] := Format('%d.%d', [I, J]);
  FGrid.Objects[2, 3] := FForm;
  FForm.Show;
  FGrid.Told;
  FEvents := '';
end;

procedure TGridMovingTests.TearDown;
begin
  FForm.Free;
end;

function TGridMovingTests.At(ACol, ARow: Integer): TPoint;
begin
  Result := FGrid.CellRect(ACol, ARow).CenterPoint;
end;

procedure TGridMovingTests.Press(X, Y: Integer);
begin
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLong(X, Y));
end;

procedure TGridMovingTests.Drag(X, Y: Integer);
begin
  SendMessage(FForm.Handle, WM_MOUSEMOVE, MK_LBUTTON, MakeLong(X, Y));
end;

procedure TGridMovingTests.Release(X, Y: Integer);
begin
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, MakeLong(X, Y));
end;

procedure TGridMovingTests.Hover(X, Y: Integer);
begin
  SendMessage(FForm.Handle, WM_MOUSEMOVE, 0, MakeLong(X, Y));
end;

procedure TGridMovingTests.NoteColumn(Sender: TObject; FromIndex, ToIndex: Integer);
begin
  FEvents := FEvents + Format('col %d>%d;', [FromIndex, ToIndex]);
end;

procedure TGridMovingTests.NoteRow(Sender: TObject; FromIndex, ToIndex: Integer);
begin
  FEvents := FEvents + Format('row %d>%d;', [FromIndex, ToIndex]);
end;

procedure TGridMovingTests.NoteFixed(Sender: TObject; ACol, ARow: Integer);
begin
  FEvents := FEvents + Format('fixed %d,%d;', [ACol, ARow]);
end;

procedure TGridMovingTests.NoteDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FDownState := FGrid.GridState;
end;

procedure TGridMovingTests.NoteUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FStateSeen := FGrid.GridState;
end;

procedure TGridMovingTests.NoteClick(Sender: TObject);
begin
  FEvents := FEvents + 'click;';
end;

procedure TGridMovingTests.Selecting_IsAState;
begin
  FGrid.OnMouseDown := NoteDown;
  FGrid.OnMouseUp := NoteUp;
  var First := At(1, 1);
  var Last := At(3, 4);
  Chk.IsTrue(FGrid.State = gsNormal, 'at rest');
  Press(First.X, First.Y);
  Chk.IsTrue(FGrid.State = gsSelecting, 'pressed on a cell');
  Chk.IsTrue(FDownState = gsSelecting, 'OnMouseDown sees it');
  Drag(Last.X, Last.Y);
  Chk.IsTrue(FGrid.State = gsSelecting, 'dragged');
  Release(Last.X, Last.Y);
  Chk.IsTrue(FStateSeen = gsSelecting, 'OnMouseUp still sees it');
  Chk.IsTrue(FGrid.State = gsNormal, 'released');
  var Range := FGrid.Selection;
  Chk.AreEqual('1,1-3,4', Format('%d,%d-%d,%d', [Range.Left, Range.Top, Range.Right, Range.Bottom]), 'goRangeSelect');
end;

procedure TGridMovingTests.Column_IsDragged;
begin
  FGrid.OnColumnMoved := NoteColumn;
  FGrid.OnMouseDown := NoteDown;
  var From := At(2, 0);
  var Target := FGrid.CellRect(4, 0);
  Press(From.X, From.Y);
  Chk.IsTrue(FGrid.State = gsColMoving, 'pressed on a title');
  Chk.IsTrue(FDownState = gsColMoving, 'OnMouseDown sees it');
  Drag(Target.Right - 10, From.Y);
  Release(Target.Right - 10, From.Y);
  Chk.IsTrue(FGrid.State = gsNormal, 'released');
  Chk.AreEqual('col 2>4 colmoving;', FGrid.Told, 'told once, while it moves');
  Chk.AreEqual('col 2>4;', FEvents, 'the event');
  Chk.AreEqual('2.0 2.3', FGrid.Cells[4, 0] + ' ' + FGrid.Cells[4, 3], 'the title and the cells');
  Chk.AreEqual('3.3', FGrid.Cells[2, 3], 'the next one took its place');
  Chk.IsTrue(FGrid.Objects[4, 3] = FForm, 'the object went along');
  Chk.IsTrue(FGrid.Objects[2, 3] = nil, 'and is not where it was');
end;

procedure TGridMovingTests.Column_StaysWithoutTheOption;
begin
  FGrid.Options := FGrid.Options - [goColMoving];
  var From := At(2, 0);
  var Target := At(4, 0);
  Press(From.X, From.Y);
  Chk.IsTrue(FGrid.State = gsNormal, 'nothing starts');
  Drag(Target.X + 20, From.Y);
  Release(Target.X + 20, From.Y);
  Chk.AreEqual('', FGrid.Told, 'nothing told');
  Chk.AreEqual('2.0', FGrid.Cells[2, 0], 'where it was');
  { moved in code all the same }
  FGrid.MoveTheColumn(2, 1);
  Chk.AreEqual('col 2>1 normal;', FGrid.Told, 'in code');
end;

procedure TGridMovingTests.Column_StaysAfterTheFixedOnes;
begin
  var From := At(3, 0);
  Press(From.X, From.Y);
  Drag(2, From.Y);
  Release(2, From.Y);
  Chk.AreEqual('col 3>1 colmoving;', FGrid.Told, 'the first place that is not fixed');
  From := At(0, 0);
  Press(From.X, From.Y);
  Chk.IsTrue(FGrid.State = gsNormal, 'a fixed column is not dragged');
  Release(From.X, From.Y);
end;

procedure TGridMovingTests.Row_IsDragged;
begin
  FGrid.OnRowMoved := NoteRow;
  var From := At(0, 3);
  var Target := At(0, 5);
  Press(From.X, From.Y);
  Chk.IsTrue(FGrid.State = gsRowMoving, 'pressed on the row''s fixed cell');
  Drag(Target.X, Target.Y);
  Release(Target.X, Target.Y);
  Chk.IsTrue(FGrid.State = gsNormal, 'released');
  Chk.AreEqual('row 3>5 rowmoving;', FGrid.Told, 'told once, with Delphi''s rows');
  Chk.AreEqual('row 3>5;', FEvents, 'the event');
  Chk.AreEqual('2.3', FGrid.Cells[2, 5], 'the cells');
  Chk.IsTrue(FGrid.Objects[2, 5] = FForm, 'the object');
  Chk.IsTrue(FGrid.Objects[2, 3] = nil, 'is not where it was');
end;

procedure TGridMovingTests.Row_StaysWithoutTheOption;
begin
  FGrid.Options := FGrid.Options - [goRowMoving];
  FGrid.Col := 2;
  FGrid.Row := 2;
  var From := At(0, 3);
  var Target := At(0, 5);
  Press(From.X, From.Y);
  Chk.IsTrue(FGrid.State = gsNormal, 'nothing starts');
  Drag(Target.X, Target.Y);
  Release(Target.X, Target.Y);
  Chk.AreEqual('', FGrid.Told, 'nothing told');
  Chk.AreEqual('2,2', Format('%d,%d', [FGrid.Col, FGrid.Row]), 'a fixed cell is not selected');
  Chk.IsTrue(FGrid.MoveRow(3, 1), 'moved in code all the same');
  Chk.AreEqual('row 3>1 normal;', FGrid.Told, 'in code');
end;

procedure TGridMovingTests.Row_IsNotDroppedOnTheTitles;
begin
  FGrid.FixedRows := 2;
  FGrid.Told;
  var From := At(0, 4);
  var Fixed := At(0, 1);
  Press(From.X, From.Y);
  Drag(Fixed.X, Fixed.Y);
  Release(Fixed.X, Fixed.Y);
  Chk.AreEqual('', FGrid.Told, 'it stays');
  try
    FGrid.MoveRow(3, 0);
    Fail('the titles are no row to move to');
  except
    on EInvalidOperation do;
  end;
end;

procedure TGridMovingTests.Column_IsSized;
begin
  var Edge := FGrid.CellRect(2, 0);
  Press(Edge.Right - 1, 5);
  Chk.IsTrue(FGrid.State = gsColSizing, 'pressed on an edge');
  Chk.AreEqual(Edge.Right, FGrid.LastEdge, 'SizingPos');
  Chk.AreEqual(1, FGrid.LastDistance, 'SizingOfs');
  Drag(Edge.Right + 19, 5);
  Release(Edge.Right + 19, 5);
  Chk.IsTrue(FGrid.State = gsNormal, 'released');
  Chk.AreEqual(84, FGrid.ColWidths[2], 'wider');
  Chk.AreEqual('widths colsizing;', FGrid.Told, 'told');
end;

procedure TGridMovingTests.Row_IsSized;
begin
  var Edge := FGrid.CellRect(0, 3);
  Press(10, Edge.Bottom);
  Chk.IsTrue(FGrid.State = gsRowSizing, 'pressed on an edge');
  Drag(10, Edge.Bottom + 12);
  Release(10, Edge.Bottom + 12);
  Chk.IsTrue(FGrid.State = gsNormal, 'released');
  Chk.AreEqual(36, FGrid.RowHeights[3], 'higher');
  Chk.AreEqual('heights rowsizing;', FGrid.Told, 'told');
end;

procedure TGridMovingTests.CalcSizingState_MayRefuse;
begin
  FGrid.Options := FGrid.Options - [goColMoving];
  FGrid.KeptCol := 2;
  var Edge := FGrid.CellRect(2, 0);
  Press(Edge.Right - 1, 5);
  Chk.IsTrue(FGrid.State = gsNormal, 'refused');
  Drag(Edge.Right + 19, 5);
  Release(Edge.Right + 19, 5);
  Chk.AreEqual(64, FGrid.ColWidths[2], 'as wide as before');
  Edge := FGrid.CellRect(3, 0);
  Press(Edge.Right - 1, 5);
  Chk.IsTrue(FGrid.State = gsColSizing, 'the next one is sized');
  Release(Edge.Right - 1, 5);
end;

procedure TGridMovingTests.Cursor_ShowsWhatCanBeSized;
begin
  FGrid.Cursor := crHandPoint;
  FGrid.KeptCol := 2;
  Hover(FGrid.CellRect(3, 0).Right, 5);
  Chk.AreEqual(Integer(crHSplit), Integer(FGrid.Cursor), 'an edge of a column');
  Hover(10, FGrid.CellRect(0, 3).Bottom);
  Chk.AreEqual(Integer(crVSplit), Integer(FGrid.Cursor), 'an edge of a row');
  Hover(FGrid.CellRect(2, 0).Right, 5);
  Chk.AreEqual(Integer(crHandPoint), Integer(FGrid.Cursor), 'one that is refused: the grid''s own');
end;

procedure TGridMovingTests.Normal_WrittenAtThePressStopsTheDrag;
begin
  FGrid.IsStopping := True;
  var From := At(2, 0);
  var Target := At(4, 0);
  Press(From.X, From.Y);
  Drag(Target.X + 20, From.Y);
  Release(Target.X + 20, From.Y);
  Chk.AreEqual('', FGrid.Told, 'no column was moved');
  From := At(1, 1);
  Target := At(3, 4);
  Press(From.X, From.Y);
  Drag(Target.X, Target.Y);
  Release(Target.X, Target.Y);
  Chk.AreEqual(1, FGrid.Selection.Right, 'nothing more was selected');
  { released at once: the same }
  From := At(0, 2);
  Target := At(0, 4);
  Press(From.X, From.Y);
  Release(Target.X, Target.Y);
  Chk.AreEqual('', FGrid.Told, 'no row was moved');
end;

procedure TGridMovingTests.Normal_WrittenDuringTheDragDropsIt;
begin
  var From := At(0, 2);
  var Target := At(0, 4);
  Press(From.X, From.Y);
  Drag(Target.X, Target.Y);
  Chk.IsTrue(FGrid.State = gsRowMoving, 'moves');
  FGrid.Write(gsNormal);
  Release(Target.X, Target.Y);
  Chk.AreEqual('', FGrid.Told, 'not dropped anywhere');
  Chk.AreEqual('1.2', FGrid.Cells[1, 2], 'where it was');
end;

procedure TGridMovingTests.Another_WrittenStateStartsNothing;
begin
  FGrid.Write(gsColMoving);
  Hover(200, 100);
  Chk.IsTrue(FGrid.State = gsNormal, 'nothing is pressed');
  var From := At(2, 0);
  Press(From.X, From.Y);
  FGrid.Write(gsSelecting);
  Drag(From.X + 10, From.Y);
  Chk.IsTrue(FGrid.State = gsColMoving, 'what the mouse does');
  Release(From.X, From.Y);
end;

procedure TGridMovingTests.Moved_InCodeIsToldToo;
begin
  FGrid.ColWidths[2] := 90;
  FGrid.RowHeights[3] := 40;
  FGrid.Told;
  FGrid.MoveTheColumn(2, 3);
  Chk.AreEqual('col 2>3 normal;widths normal;', FGrid.Told, 'the width went along');
  Chk.AreEqual(90, FGrid.ColWidths[3], 'to its place');
  Chk.IsTrue(FGrid.MoveRow(3, 1), 'moved');
  Chk.AreEqual('row 3>1 normal;heights normal;', FGrid.Told, 'the height went along');
  Chk.AreEqual(40, FGrid.RowHeights[1], 'to its place');
  Chk.IsTrue(FGrid.Objects[3, 1] = FForm, 'the object, twice moved');
  FGrid.Columns[3].Index := 2;
  Chk.AreEqual('col 3>2 normal;widths normal;', FGrid.Told, 'by the column''s Index');
end;

procedure TGridMovingTests.Moved_KeepsTheCurrentCell;
begin
  FGrid.Col := 2;
  FGrid.Row := 3;
  FGrid.MoveRow(5, 1);
  Chk.AreEqual(4, FGrid.Row, 'its row went down');
  FGrid.MoveRow(4, 2);
  Chk.AreEqual(2, FGrid.Row, 'with the row itself');
  FGrid.MoveTheColumn(4, 1);
  Chk.AreEqual(3, FGrid.Col, 'its column went right');
  Chk.AreEqual('2.3', FGrid.Cells[FGrid.Col, FGrid.Row], 'the same cell');
end;

procedure TGridMovingTests.Sizes_AreToldOnce;
begin
  FGrid.RowCount := 9;
  Chk.AreEqual('size 5x6>5x9 normal;', FGrid.Told, 'rows');
  FGrid.ColCount := 3;
  Chk.AreEqual('size 5x9>3x9 normal;', FGrid.Told, 'columns');
  FGrid.DeleteRow(4);
  Chk.AreEqual('size 3x9>3x8 normal;', FGrid.Told, 'a deleted row');
  FGrid.FixedRows := 0;
  Chk.AreEqual('', FGrid.Told, 'the counts are the same');
  FGrid.BeginUpdate;
  FGrid.RowCount := 20;
  FGrid.RowCount := 4;
  FGrid.EndUpdate;
  Chk.AreEqual('size 3x8>3x4 normal;', FGrid.Told, 'after the last EndUpdate');
  FGrid.ColWidths[1] := 70;
  FGrid.ColWidths[1] := 70;
  Chk.AreEqual('widths normal;', FGrid.Told, 'a width');
  FGrid.DefaultColWidth := 50;
  Chk.AreEqual('widths normal;', FGrid.Told, 'all of them');
  FGrid.RowHeights[2] := 30;
  FGrid.RowHeights[2] := 30;
  Chk.AreEqual('heights normal;', FGrid.Told, 'a height');
  FGrid.DefaultRowHeight := 28;
  Chk.AreEqual('heights normal;', FGrid.Told, 'the others');
end;

procedure TGridMovingTests.Wheel_GoesThroughDownAndUp;

  procedure Turn(ANotches: SmallInt);
  begin
    var Place := FForm.ClientToScreen(Point(100, 100));
    SendMessage(FForm.Handle, WM_MOUSEWHEEL, WPARAM(Cardinal(Word(ANotches * WHEEL_DELTA)) shl 16), MakeLong(Place.X, Place.Y));
  end;

begin
  FGrid.RowCount := 60;
  FGrid.Told;
  Turn(-1);
  Chk.AreEqual('wheel down normal;', FGrid.Told, 'towards the user');
  Chk.IsTrue(FGrid.TopRow > 1, 'the grid scrolls after it');
  Turn(1);
  Chk.AreEqual('wheel up normal;', FGrid.Told, 'away');
  Chk.AreEqual(1, FGrid.TopRow, 'back');
  FGrid.EatsWheel := True;
  Turn(-1);
  Chk.AreEqual(1, FGrid.TopRow, 'True: the grid does not scroll');
end;

procedure TGridMovingTests.FocusCell_SelectsAndClicks;
begin
  FGrid.RowCount := 60;
  FGrid.OnClick := NoteClick;
  FGrid.Focus(3, 40);
  Chk.AreEqual('3,40', Format('%d,%d', [FGrid.Col, FGrid.Row]), 'the current cell');
  Chk.IsTrue((FGrid.TopRow <= 40) and (FGrid.TopRow + FGrid.VisibleRowCount > 40), 'seen');
  Chk.AreEqual('click;', FEvents, 'a click');
  try
    FGrid.Focus(3, 60);
    Fail('there is no such row');
  except
    on EInvalidOperation do;
  end;
end;

procedure TGridMovingTests.MoveColRow_KeepsTheAnchor;
begin
  FGrid.RowCount := 60;
  FGrid.MoveTo(1, 2, True, True);
  FGrid.MoveTo(3, 4, False, True);
  var Range := FGrid.Selection;
  Chk.AreEqual('1,2-3,4', Format('%d,%d-%d,%d', [Range.Left, Range.Top, Range.Right, Range.Bottom]), 'from the anchor');
  FGrid.MoveTo(2, 3, False, True);
  Range := FGrid.Selection;
  Chk.AreEqual('1,2-2,3', Format('%d,%d-%d,%d', [Range.Left, Range.Top, Range.Right, Range.Bottom]), 'from the same one');
  var Top := FGrid.TopRow;
  FGrid.MoveTo(2, 50, True, False);
  Chk.AreEqual(50, FGrid.Row, 'the current row');
  Chk.AreEqual(Top, FGrid.TopRow, 'without Show it is not scrolled to');
  FGrid.Options := FGrid.Options - [goRangeSelect];
  FGrid.MoveTo(1, 2, True, True);
  FGrid.MoveTo(3, 4, False, True);
  Chk.AreEqual(3, FGrid.Selection.Left, 'one cell without goRangeSelect');
end;

procedure TGridMovingTests.MoveColRow_AsksSelectCell;
begin
  FGrid.MoveTo(1, 2, True, True);
  FGrid.ShutCol := 3;
  FGrid.MoveTo(3, 2, True, True);
  Chk.AreEqual(1, FGrid.Col, 'refused');
end;

procedure TGridMovingTests.FixedCell_IsClicked;
begin
  FGrid.Options := FGrid.Options - [goColMoving, goRowMoving] + [goFixedColClick];
  FGrid.OnFixedCellClick := NoteFixed;
  var Side := At(0, 3);
  var Title := At(2, 0);
  Press(Side.X, Side.Y);
  Release(Side.X, Side.Y);
  Chk.AreEqual('fixed 0,3 normal;', FGrid.Told, 'a fixed column');
  Chk.AreEqual('fixed 0,3;', FEvents, 'the event');
  Press(Title.X, Title.Y);
  Release(Title.X, Title.Y);
  Chk.AreEqual('', FGrid.Told, 'a title, without its option');
  FGrid.Options := FGrid.Options + [goFixedRowClick];
  Press(Title.X, Title.Y);
  Release(Title.X, Title.Y);
  Chk.AreEqual('fixed 2,0 normal;', FGrid.Told, 'a title');
  Press(Title.X, Title.Y);
  Release(Side.X, Side.Y);
  Chk.AreEqual('', FGrid.Told, 'released elsewhere');
  Title := At(2, 2);
  Press(Title.X, Title.Y);
  Release(Title.X, Title.Y);
  Chk.AreEqual('', FGrid.Told, 'not a fixed cell');
end;

procedure TGridMovingTests.ShowEditorChar_ReplacesTheText;
begin
  FGrid.Options := FGrid.Options + [goEditing];
  FGrid.Col := 2;
  FGrid.Row := 2;
  FGrid.TypeOver('x');
  Application.ProcessMessages;
  Chk.IsTrue(FGrid.EditorMode, 'edited');
  Chk.AreEqual('x', FGrid.Editor.Text, 'the character alone');
end;

procedure TGridMovingTests.DrawInfo_IsWhereTheCellsAre;
begin
  FGrid.ColWidths[1] := 100;
  FGrid.Measure;
  Chk.AreEqual(FGrid.CellRect(0, 0).Right, FGrid.Info.Horz.FixedBoundary, 'the fixed columns');
  Chk.AreEqual(FGrid.CellRect(0, 0).Bottom, FGrid.Info.Vert.FixedBoundary, 'the titles');
  Chk.AreEqual(FGrid.CellRect(4, 1).Right, FGrid.Info.Horz.GridBoundary, 'the last column');
  Chk.AreEqual(FGrid.CellRect(1, 5).Bottom, FGrid.Info.Vert.GridBoundary, 'the last row');
  Chk.AreEqual(100, FGrid.Info.Horz.GetExtent(1), 'GetExtent');
  Chk.AreEqual(4, FGrid.Info.Horz.LastFullVisibleCell, 'LastFullVisibleCell');
  Chk.AreEqual(FGrid.Info.Horz.GridBoundary, FGrid.SeenWidth, 'GridWidth');
  Chk.AreEqual(FGrid.Info.Vert.GridBoundary, FGrid.SeenHeight, 'GridHeight');
  FGrid.RowCount := 80;
  FGrid.Measure;
  Chk.AreEqual(FGrid.Info.Vert.GridExtent, FGrid.SeenHeight, 'no more than the window');
  Chk.AreEqual(FGrid.TopRow + FGrid.VisibleRowCount - 1, FGrid.Info.Vert.LastFullVisibleCell, 'the last row wholly seen');
end;

initialization
  RegisterTest(TGridMovingTests);

end.
