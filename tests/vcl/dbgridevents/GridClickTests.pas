unit GridClickTests;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Data.DB,
  testregistry,
  Vcl.Controls,
  Vcl.Grid,
  Vcl.DBGrids,
  GridEventCase;
{$ENDREGION}

type
  TGridClickTests = class(TGridEventCase)
  private
    FSaid: string;
    procedure CellClicked(Column: TColumn);
    procedure TitleClicked(Column: TColumn);
    procedure OldCellClicked(Sender: TObject; ACol, ARow: Integer);
    procedure CheckSaid(const AExpected, AWhat: string);
  protected
    procedure SetUp; override;
  published
    procedure Cell_TellsTheColumnOnItsRecord;
    procedure Cell_ComesWhenTheButtonIsReleased;
    procedure Cell_ReleasedElsewhere_IsNoClick;
    procedure Cell_RightButton_IsNoClick;
    procedure Cell_BesideTheCells_IsNoClick;
    procedure Cell_BlankRowBelow_IsNoClick;
    procedure Cell_Keyboard_IsNoClick;
    procedure Cell_HiddenColumn;
    procedure Cell_MovedColumn;
    procedure Cell_FixedColumnOverScrolledOnes;
    procedure Cell_WithoutIndicator_AndWithFilterRow;
    procedure Cell_WhileEditingTheRow;
    procedure Cell_LeavingAnEditedRow_PostsFirst;
    procedure Cell_RowSelection;
    procedure Cell_HandlerMayFreeTheGrid;
    procedure Title_TellsTheColumn;
    procedure Title_Dragged_IsNoClick;
    procedure Title_Resized_IsNoClick;
    procedure Title_SortButton_IsAClick;
    procedure Title_IndicatorAndRightButton_AreNoClicks;
    procedure Title_HiddenColumn;
    procedure Column_HasDelphisNames;
    procedure PlainGrid_KeepsItsOwnEvent;
  end;

implementation

procedure TGridClickTests.SetUp;
begin
  inherited;
  FSaid := '';
  Grid.OnCellClick := CellClicked;
  Grid.OnTitleClick := TitleClicked;
end;

procedure TGridClickTests.CellClicked(Column: TColumn);
begin
  FSaid := FSaid + Format('cell %s=%s ', [Column.FieldName, Column.Field.AsString]);
end;

procedure TGridClickTests.TitleClicked(Column: TColumn);
begin
  FSaid := FSaid + Format('title %s ', [Column.Title.Caption]);
end;

procedure TGridClickTests.OldCellClicked(Sender: TObject; ACol, ARow: Integer);
begin
  FSaid := FSaid + Format('old %d,%d ', [ACol, ARow]);
end;

procedure TGridClickTests.CheckSaid(const AExpected, AWhat: string);
begin
  CheckEquals(AExpected, Trim(FSaid), AWhat);
  FSaid := '';
end;

procedure TGridClickTests.Cell_TellsTheColumnOnItsRecord;
begin
  Click(CellPoint(1, 2));
  CheckSaid('cell NAME=name3', 'third row');
  Click(CellPoint(2, 0));
  CheckSaid('cell AMOUNT=100', 'first row');
end;

procedure TGridClickTests.Cell_ComesWhenTheButtonIsReleased;
begin
  Press(CellPoint(1, 1));
  CheckSaid('', 'pressed');
  Release(CellPoint(1, 1));
  CheckSaid('cell NAME=name2', 'released');
end;

procedure TGridClickTests.Cell_ReleasedElsewhere_IsNoClick;
begin
  Press(CellPoint(0, 0));
  MoveTo(CellPoint(2, 2));
  Release(CellPoint(2, 2));
  CheckSaid('', 'a range was dragged');
end;

procedure TGridClickTests.Cell_RightButton_IsNoClick;
begin
  Click(CellPoint(1, 1), mbRight);
  CheckSaid('', 'right button');
end;

procedure TGridClickTests.Cell_BesideTheCells_IsNoClick;
begin
  var Cell := CellPoint(0, 1);
  Click(Point(3, Cell.Y));
  CheckSaid('', 'indicator');
  Click(Point(Grid.CellRect(2, 1).Right + 40, Cell.Y));
  CheckSaid('', 'right of the columns');
  Click(Point(Cell.X, 350));
  CheckSaid('', 'below the rows');
end;

procedure TGridClickTests.Cell_BlankRowBelow_IsNoClick;
begin
  CheckEquals(5, Grid.RowCount, 'four records and the row to add one in');
  Click(CellPoint(1, 4));
  CheckSaid('', 'no record there');
end;

procedure TGridClickTests.Cell_Keyboard_IsNoClick;
begin
  for var Step in [VK_DOWN, VK_DOWN, VK_RIGHT, VK_END, VK_UP] do
    Key(Step);
  CheckSaid('', 'keys');
  CheckTrue(Table.RecNo > 1, 'the keys moved');
end;

procedure TGridClickTests.Cell_HiddenColumn;
begin
  Grid.Columns[0].Visible := False;
  Click(CellPoint(1, 1));
  CheckSaid('cell NAME=name2', 'the first that is shown');
end;

procedure TGridClickTests.Cell_MovedColumn;
begin
  Grid.Columns[2].Index := 0;
  Click(CellPoint(0, 1));
  CheckSaid('cell AMOUNT=200', 'moved to the front');
end;

procedure TGridClickTests.Cell_FixedColumnOverScrolledOnes;
begin
  for var I := 0 to 2 do
    Grid.Columns[I].Width := 300;
  Grid.FixedCols := 1;
  ScrollTo(200);
  Click(CellPoint(0, 1));
  CheckSaid('cell ID=2', 'the fixed one');
  { half under the fixed one: pressing it scrolls it into view }
  var Visible := Grid.CellRect(0, 1).Right + 20;
  Click(Point(Visible, CellPoint(0, 1).Y));
  CheckSaid('cell NAME=name2', 'the one under it');
end;

procedure TGridClickTests.Cell_WithoutIndicator_AndWithFilterRow;
begin
  Grid.Options := Grid.Options - [goIndicator];
  Grid.ShowFilterRow := True;
  Click(CellPoint(0, 0));
  CheckSaid('cell ID=1', 'first cell');
  Click(Point(CellPoint(0, 0).X, Grid.CellRect(0, 0).Top - 8));
  CheckSaid('', 'the filter row');
end;

procedure TGridClickTests.Cell_WhileEditingTheRow;
begin
  Table.Edit;
  Table.FieldByName('NAME').AsString := 'changed';
  Click(CellPoint(1, 0));
  CheckSaid('cell NAME=changed', 'the row that is edited');
  CheckTrue(Table.State = dsEdit, 'still edited');
end;

procedure TGridClickTests.Cell_LeavingAnEditedRow_PostsFirst;
begin
  Table.Edit;
  Table.FieldByName('NAME').AsString := 'changed';
  Click(CellPoint(1, 2));
  CheckSaid('cell NAME=name3', 'the other row');
  CheckTrue(Table.State = dsBrowse, 'posted');
end;

procedure TGridClickTests.Cell_RowSelection;
begin
  Grid.SelectionMode := smRow;
  Click(CellPoint(2, 1));
  CheckSaid('cell AMOUNT=200', 'the column under the pointer');
end;

type
  TFreer = class
    Grid: TObject;
    procedure Clicked(Column: TColumn);
  end;

procedure TFreer.Clicked(Column: TColumn);
begin
  FreeAndNil(Grid);
end;

procedure TGridClickTests.Cell_HandlerMayFreeTheGrid;
begin
  var Freer := autofree TFreer.Create;
  Freer.Grid := Grid;
  Grid.OnCellClick := Freer.Clicked;
  Click(CellPoint(1, 1));
  Grid := nil;
  CheckNull(Freer.Grid, 'freed');
end;

procedure TGridClickTests.Title_TellsTheColumn;
begin
  Press(TitlePoint(1));
  CheckSaid('', 'pressed');
  Release(TitlePoint(1));
  CheckSaid('title Name', 'released');
end;

procedure TGridClickTests.Title_Dragged_IsNoClick;
begin
  Press(TitlePoint(0));
  MoveTo(Point(TitlePoint(0).X + 30, TitlePoint(0).Y));
  MoveTo(TitlePoint(2));
  Release(TitlePoint(2));
  CheckSaid('', 'moved');
  CheckTrue(Grid.Columns[0].DataField <> 'ID', 'the column has moved');
  Click(TitlePoint(0));
  CheckSaid('title Name', 'the first one now');
end;

procedure TGridClickTests.Title_Resized_IsNoClick;
begin
  var Edge := Point(TitleRect(0).Right, TitlePoint(0).Y);
  Press(Edge);
  MoveTo(Point(Edge.X + 40, Edge.Y));
  Release(Point(Edge.X + 40, Edge.Y));
  CheckSaid('', 'resized');
  CheckTrue(Grid.Columns[0].Width > 120, 'wider');
end;

procedure TGridClickTests.Title_SortButton_IsAClick;
begin
  Grid.Options := Grid.Options + [goSorting];
  Grid.Columns[1].Filterable := False;
  var Place := TitleRect(1);
  Click(Point(Place.Right - 8, TitlePoint(1).Y));
  CheckSaid('title Name', 'the sort button');
end;

procedure TGridClickTests.Title_IndicatorAndRightButton_AreNoClicks;
begin
  Click(Point(3, TitlePoint(0).Y));
  CheckSaid('', 'above the indicator');
  Click(TitlePoint(0), mbRight);
  CheckSaid('', 'right button');
  Click(Point(TitleRect(2).Right + 60, TitlePoint(0).Y));
  CheckSaid('', 'right of the columns');
end;

procedure TGridClickTests.Title_HiddenColumn;
begin
  Grid.Columns[0].Visible := False;
  Click(TitlePoint(1));
  CheckSaid('title Name', 'the first that is shown');
end;

procedure TGridClickTests.Column_HasDelphisNames;
begin
  var Column := Grid.Columns[1] as TColumn;
  CheckTrue(Column.Field = Table.FieldByName('NAME'), 'Field');
  CheckEquals('NAME', Column.FieldName, 'FieldName');
  CheckEquals(1, Column.Index, 'Index');
  CheckEquals(100, Column.Width, 'Width');
  Column.Title.Caption := 'Called';
  CheckEquals('Called', Grid.Columns[1].Title, 'Title.Caption is the title');
  Column.FieldName := 'AMOUNT';
  CheckEquals('AMOUNT', Grid.Columns[1].DataField, 'FieldName is the DataField');
  Grid.DataSource := nil;
  CheckNull(Column.Field, 'no data set');
end;

procedure TGridClickTests.PlainGrid_KeepsItsOwnEvent;
begin
  TGrid(Grid).OnCellClick := OldCellClicked;
  Click(CellPoint(1, 2));
  CheckSaid('old 1,2 cell NAME=name3', 'TGrid''s event has its own shape');
end;

initialization
  RegisterTest(TGridClickTests);

end.
