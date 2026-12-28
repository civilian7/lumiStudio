{ What an OnDrawColumnCell handler draws on the grid's Canvas, read from the picture of the grid. }
unit GridDrawTests;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Data.DB,
  testregistry,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.CanvasFrame,
  Vcl.Grid,
  Vcl.DBGrids,
  GridEventCase;
{$ENDREGION}

type
  TDrawing = reference to procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState);

  TGridDrawTests = class(TGridEventCase)
  private
    FShot: TBitmap;
    FDrawing: TDrawing;
    FSaid: string;
    FScrolls: Integer;
    procedure DrawCell(Sender: TObject; const Rect: TRect; DataCol: Integer; Column: TColumn; State: TGridDrawState);
    procedure Scrolled(DataSet: TDataSet);
    procedure Shoot;
    { the pixel in the corner of a cell, where no text is }
    function  Corner(ACol, ARow: Integer): TColor;
    procedure CheckColor(AExpected, AFound: TColor; const AWhat: string);
    { pixels of a cell that are AColor }
    function  Count(ACol, ARow: Integer; AColor: TColor): Integer;
    { pixels of a cell that are not its corner's }
    function  Ink(ACol, ARow: Integer): Integer;
    procedure CalcTwice(DataSet: TDataSet);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Canvas_ShowsInThatCell;
    procedure EachRow_HasItsRecord;
    procedure Painting_MovesNothing;
    procedure Arguments_AreDelphis;
    procedure DefaultDrawing_IsUnderTheHandler;
    procedure DefaultDrawingOff_LeavesTheCellToTheHandler;
    procedure DefaultDraw_TakesBrushAndFont;
    procedure DefaultDraw_SelectedCell_KeepsItsColors;
    procedure DefaultDraw_CheckBox;
    procedure FixedColumn_IsNotDrawnOver;
    procedure OutsideTheCell_IsCutOff;
    procedure HiddenColumn_IsNotAsked;
    procedure BlankRow_IsNotAsked;
    procedure WhileEditing_OtherRowsHaveTheirOwn;
    procedure WhileInserting_OtherRowsHaveTheirOwn;
    procedure CalculatedField_IsTheRows;
    procedure OtherCells_CanBeRead;
    procedure HandlerThatFails_LeavesTheTableAsItWas;
    procedure Designer_IsNotAsked;
  end;

implementation

procedure TGridDrawTests.SetUp;
begin
  inherited;
  FSaid := '';
  FScrolls := 0;
  Grid.OnDrawColumnCell := DrawCell;
  Table.AfterScroll := Scrolled;
end;

procedure TGridDrawTests.TearDown;
begin
  FDrawing := nil;
  FreeAndNil(FShot);
  inherited;
  CheckEquals(0, CanvasFramesPending, 'canvases left ahead of a frame');
end;

procedure TGridDrawTests.DrawCell(Sender: TObject; const Rect: TRect; DataCol: Integer; Column: TColumn;
  State: TGridDrawState);
begin
  CheckTrue(Sender = Grid, 'Sender');
  if Assigned(FDrawing) then
    FDrawing(Rect, DataCol, Column, State);
end;

procedure TGridDrawTests.Scrolled(DataSet: TDataSet);
begin
  Inc(FScrolls);
end;

procedure TGridDrawTests.CalcTwice(DataSet: TDataSet);
begin
  DataSet.FieldByName('TWICE').AsInteger := DataSet.FieldByName('AMOUNT').AsInteger * 2;
end;

procedure TGridDrawTests.Shoot;
begin
  FreeAndNil(FShot);
  FShot := TBitmap.Create;
  FShot.PixelFormat := pf32bit;
  FShot.SetSize(Grid.Width, Grid.Height);
  Grid.PaintTo(FShot.Canvas, 0, 0);
end;

function TGridDrawTests.Corner(ACol, ARow: Integer): TColor;
begin
  var Cell := Grid.CellRect(ACol, ARow);
  Result := FShot.Canvas.Pixels[Cell.Right - 5, Cell.Top + 3];
end;

procedure TGridDrawTests.CheckColor(AExpected, AFound: TColor; const AWhat: string);
begin
  CheckEquals(IntToHex(ColorToRGB(AExpected) and $FFFFFF, 6), IntToHex(ColorToRGB(AFound) and $FFFFFF, 6), AWhat);
end;

function TGridDrawTests.Count(ACol, ARow: Integer; AColor: TColor): Integer;
begin
  Result := 0;
  var Cell := Grid.CellRect(ACol, ARow);
  for var Y := Cell.Top to Cell.Bottom - 1 do
    for var X := Cell.Left to Cell.Right - 1 do
      if FShot.Canvas.Pixels[X, Y] = AColor then
        Inc(Result);
end;

function TGridDrawTests.Ink(ACol, ARow: Integer): Integer;
begin
  Result := 0;
  var Cell := Grid.CellRect(ACol, ARow);
  var Ground := Corner(ACol, ARow);
  for var Y := Cell.Top + 3 to Cell.Bottom - 4 do
    for var X := Cell.Left + 3 to Cell.Right - 4 do
      if FShot.Canvas.Pixels[X, Y] <> Ground then
        Inc(Result);
end;

procedure TGridDrawTests.Canvas_ShowsInThatCell;
begin
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if (AColumn.FieldName = 'NAME') and (AColumn.Field.AsString = 'name3') then
      begin
        Grid.Canvas.Brush.Color := clRed;
        Grid.Canvas.FillRect(ARect);
      end;
    end;
  Shoot;
  CheckColor(clRed, Corner(1, 2), 'the cell');
  CheckTrue(Corner(1, 1) <> clRed, 'above');
  CheckTrue(Corner(1, 3) <> clRed, 'below');
  CheckTrue(Corner(0, 2) <> clRed, 'left');
  CheckTrue(Corner(2, 2) <> clRed, 'right');
  { all but the lines right of it and under it }
  var Cell := Grid.CellRect(1, 2);
  CheckEquals((Cell.Width - 1) * (Cell.Height - 1), Count(1, 2, clRed), 'all of it, without the lines');
end;

procedure TGridDrawTests.EachRow_HasItsRecord;
begin
  { the field, RecNo and the bookmark; stripes by RecNo are written everywhere }
  Table.RecNo := 3;
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if ACol = 0 then
        FSaid := FSaid + Format('%d:%s:%s ', [Table.RecNo, AColumn.Field.AsString, Table.FieldByName('NAME').AsString]);
      if Odd(Table.RecNo) then
        Grid.Canvas.Brush.Color := clAqua;
      Grid.DefaultDrawColumnCell(ARect, ACol, AColumn, AState);
    end;
  Shoot;
  CheckEquals('1:1:name1 2:2:name2 3:3:name3 4:4:name4', Trim(FSaid));
  CheckColor(clAqua, Corner(2, 0), 'first');
  CheckTrue(Corner(2, 1) <> clAqua, 'second');
  CheckColor(clAqua, Corner(2, 2), 'third');
  CheckEquals(3, Table.RecNo, 'the table is where it was');
end;

procedure TGridDrawTests.Painting_MovesNothing;
begin
  Table.RecNo := 2;
  FScrolls := 0;
  Shoot;
  Shoot;
  CheckEquals(0, FScrolls, 'AfterScroll');
  CheckEquals('name2', Table.FieldByName('NAME').AsString, 'the record');
  CheckEquals(1, Grid.Row, 'the grid');
end;

procedure TGridDrawTests.Arguments_AreDelphis;
begin
  Table.RecNo := 2;
  Grid.Col := 1;
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      CheckEquals(AColumn.Index, ACol, 'DataCol');
      var Cell := Grid.CellRect(ACol, Table.RecNo - 1);
      CheckTrue((ARect.Left = Cell.Left) and (ARect.Top = Cell.Top) and (ARect.Right = Cell.Right - 1) and
        (ARect.Bottom = Cell.Bottom - 1), 'Rect is the cell without its lines');
      if AState <> [] then
        FSaid := FSaid + Format('%d,%d ', [ACol, Table.RecNo]);
      if gdSelected in AState then
      begin
        CheckTrue(AState = [gdSelected, gdFocused], 'State');
        CheckColor(Grid.Colors.Selection, Grid.Canvas.Brush.Color, 'Brush');
        CheckColor(Grid.Colors.SelectionFont, Grid.Canvas.Font.Color, 'Font');
      end
      else
        CheckColor(Grid.Colors.FontColor, Grid.Canvas.Font.Color, 'Font of the others');
    end;
  Shoot;
  CheckEquals('1,2', Trim(FSaid), 'the current cell alone has a state');
end;

procedure TGridDrawTests.DefaultDrawing_IsUnderTheHandler;
begin
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      Grid.Canvas.Pen.Color := clRed;
      Grid.Canvas.MoveTo(ARect.Left, ARect.Bottom - 1);
      Grid.Canvas.LineTo(ARect.Right, ARect.Bottom - 1);
    end;
  Shoot;
  CheckTrue(Ink(1, 1) > 10, 'the text');
  CheckEquals(Grid.CellRect(1, 1).Width - 1, Count(1, 1, clRed), 'the line over it');
end;

procedure TGridDrawTests.DefaultDrawingOff_LeavesTheCellToTheHandler;
begin
  Grid.DefaultDrawing := False;
  Table.RecNo := 2;
  Grid.Col := 1;
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if gdSelected in AState then
        FSaid := FSaid + Format('%d,%d ', [ACol, Table.RecNo]);
      CheckColor(Grid.Colors.FontColor, Grid.Canvas.Font.Color, 'Font, the selected cell''s too');
      if ACol = 2 then
        Grid.DefaultDrawColumnCell(ARect, ACol, AColumn, AState);
    end;
  Shoot;
  CheckEquals('1,2', Trim(FSaid), 'the selected cell');
  CheckEquals(0, Ink(1, 2), 'nothing was drawn');
  CheckTrue(Corner(1, 1) <> Grid.Colors.Selection, 'nor the selection');
  CheckTrue(Ink(2, 2) > 10, 'what the handler asked for');
end;

procedure TGridDrawTests.DefaultDraw_TakesBrushAndFont;
begin
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if AColumn.FieldName = 'AMOUNT' then
      begin
        Grid.Canvas.Brush.Color := clYellow;
        Grid.Canvas.Font.Color := clBlue;
        Grid.Canvas.Font.Size := 14;
      end;
      Grid.DefaultDrawColumnCell(ARect, ACol, AColumn, AState);
    end;
  Shoot;
  CheckColor(clYellow, Corner(2, 1), 'Brush');
  CheckTrue(Count(2, 1, clBlue) > 5, 'Font');
  CheckTrue(Corner(1, 1) <> clYellow, 'the next cell begins anew');
  CheckEquals(0, Count(0, 2, clBlue), 'the next row too');
end;

procedure TGridDrawTests.DefaultDraw_SelectedCell_KeepsItsColors;
begin
  Table.RecNo := 2;
  Grid.Col := 1;
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      Grid.DefaultDrawColumnCell(ARect, ACol, AColumn, AState);
    end;
  Shoot;
  CheckColor(Grid.Colors.Selection, Corner(1, 1), 'the selected cell');
  CheckColor(Grid.Colors.AltRow, Corner(2, 1), 'its row');
  CheckColor(Grid.Colors.Background, Corner(2, 2), 'the next row');
end;

procedure TGridDrawTests.DefaultDraw_CheckBox;
begin
  AddColumn('PAID', 'Paid');
  Grid.Columns[3].EditorKind := ekCheckBox;
  Shoot;
  var Box := Ink(3, 1);
  CheckTrue(Box > 10, 'the box');
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      Grid.Canvas.Brush.Color := clYellow;
      Grid.DefaultDrawColumnCell(ARect, ACol, AColumn, AState);
    end;
  Shoot;
  CheckColor(clYellow, Corner(3, 1), 'Brush');
  CheckTrue(Ink(3, 1) > 10, 'the box is there again');
  CheckColor(clYellow, Corner(0, 2), 'what is drawn after it shows too');
end;

procedure TGridDrawTests.FixedColumn_IsNotDrawnOver;
begin
  for var I := 0 to 2 do
    Grid.Columns[I].Width := 300;
  Grid.FixedCols := 1;
  ScrollTo(100);
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      Grid.Canvas.Brush.Color := if ACol = 0 then clLime else clRed;
      Grid.Canvas.FillRect(ARect);
    end;
  Shoot;
  var Fixed := Grid.CellRect(0, 1);
  CheckColor(clLime, FShot.Canvas.Pixels[Fixed.Right - 5, Fixed.Top + 3], 'the fixed column');
  CheckColor(clRed, FShot.Canvas.Pixels[Fixed.Right + 5, Fixed.Top + 3], 'beside it');
end;

procedure TGridDrawTests.OutsideTheCell_IsCutOff;
begin
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if (ACol = 1) and (Table.RecNo = 2) then
      begin
        Grid.Canvas.Brush.Color := clRed;
        Grid.Canvas.FillRect(Rect(ARect.Left - 50, ARect.Top - 50, ARect.Right + 50, ARect.Bottom + 50));
      end;
    end;
  Shoot;
  CheckColor(clRed, Corner(1, 1), 'the cell');
  CheckEquals(0, Count(0, 1, clRed) + Count(2, 1, clRed) + Count(1, 0, clRed) + Count(1, 2, clRed), 'the others');
end;

procedure TGridDrawTests.HiddenColumn_IsNotAsked;
begin
  Grid.Columns[1].Visible := False;
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if Table.RecNo = 1 then
        FSaid := FSaid + Format('%d:%s ', [ACol, AColumn.FieldName]);
    end;
  Shoot;
  CheckEquals('0:ID 2:AMOUNT', Trim(FSaid));
end;

procedure TGridDrawTests.BlankRow_IsNotAsked;
begin
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      FSaid := FSaid + AColumn.Field.AsString + ' ';
    end;
  Table.Filter := 'ID = 2';
  Table.Filtered := True;
  Shoot;
  CheckEquals('2 name2 200', Trim(FSaid), 'one record');
  FSaid := '';
  Table.Filter := 'ID = 99';
  Shoot;
  CheckEquals('', FSaid, 'none');
end;

procedure TGridDrawTests.WhileEditing_OtherRowsHaveTheirOwn;
begin
  Table.RecNo := 2;
  Table.Edit;
  Table.FieldByName('NAME').AsString := 'changed';
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if ACol = 1 then
        FSaid := FSaid + AColumn.Field.AsString + ' ';
    end;
  Shoot;
  CheckEquals('name1 changed name3 name4', Trim(FSaid));
  CheckTrue(Table.State = dsEdit, 'the edit goes on');
  CheckTrue(Table.Modified, 'and what was typed is there');
  Table.Post;
  CheckEquals('changed', Table.FieldByName('NAME').AsString, 'posted');
  CheckEquals(2, Table.RecNo, 'to its record');
end;

procedure TGridDrawTests.WhileInserting_OtherRowsHaveTheirOwn;
begin
  Table.Append;
  Table.FieldByName('NAME').AsString := 'new';
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if ACol = 1 then
        FSaid := FSaid + AColumn.Field.AsString + ' ';
      if Table.RecNo <= 4 then
        CheckTrue((Table.State = dsInsert) or (Table.UpdateStatus = usInserted) or (Table.UpdateStatus = usUnmodified));
    end;
  Shoot;
  CheckEquals('name1 name2 name3 name4 new', Trim(FSaid));
  CheckTrue(Table.State = dsInsert, 'the insert goes on');
  Table.Post;
  CheckEquals('new', Table.FieldByName('NAME').AsString, 'posted');
  CheckEquals(5, Table.RecordCount, 'as a record of its own');
end;

procedure TGridDrawTests.CalculatedField_IsTheRows;
begin
  Table.Close;
  for var I := 0 to 3 do
    Table.FieldDefs[I].CreateField(Table);
  var Twice := TIntegerField.Create(Table);
  Twice.FieldName := 'TWICE';
  Twice.FieldKind := fkCalculated;
  Twice.DataSet := Table;
  Table.OnCalcFields := CalcTwice;
  Table.CreateDataSet;
  for var I := 1 to 3 do
    Table.AppendRecord([I, 'n' + IntToStr(I), I * 10]);
  Table.First;
  Table.Edit;
  Table.FieldByName('AMOUNT').AsInteger := 7;
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if ACol = 0 then
        FSaid := FSaid + Twice.AsString + ' ';
    end;
  Shoot;
  CheckEquals('14 40 60', Trim(FSaid));
  CheckEquals(14, Twice.AsInteger, 'the edited row''s is back');
end;

procedure TGridDrawTests.OtherCells_CanBeRead;
begin
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if (ACol = 0) and (Table.RecNo = 2) then
      begin
        { nothing of these is on the screen before: it is read now }
        Table.FieldByName('NAME').Tag := 1;
        FSaid := Grid.Cells[1, 3] + ' ' + Grid.Cells[1, 1] + ' ' + AColumn.Field.AsString;
      end;
    end;
  Shoot;
  CheckEquals('name4 name2 2', FSaid);
  CheckEquals(1, Table.RecNo);
end;

procedure TGridDrawTests.HandlerThatFails_LeavesTheTableAsItWas;
begin
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      if Table.RecNo = 3 then
        raise EAbort.Create('on purpose');
    end;
  Table.Edit;
  Table.FieldByName('NAME').AsString := 'changed';
  try
    Shoot;
  except
    on E: EAbort do
      FSaid := 'raised';
  end;
  CheckTrue(Table.State = dsEdit, 'still edited');
  CheckEquals('changed', Table.FieldByName('NAME').AsString, 'the record');
  CheckEquals(1, Table.RecNo);
  Table.Cancel;
  FDrawing := nil;
  Shoot;
  CheckTrue(Ink(1, 2) > 10, 'the next painting is whole');
end;

procedure TGridDrawTests.Designer_IsNotAsked;
begin
  Grid.DefaultDrawing := False;
  Design(True);
  FDrawing := procedure(const ARect: TRect; ACol: Integer; AColumn: TColumn; AState: TGridDrawState)
    begin
      FSaid := 'asked';
    end;
  Shoot;
  Design(False);
  CheckEquals('', FSaid);
  CheckTrue(Ink(1, 2) > 10, 'the designer shows the data');
end;

initialization
  RegisterTest(TGridDrawTests);

end.
