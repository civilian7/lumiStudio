unit GridNumberTests;

{ Numbers written with thousands separators in the cells of a grid: counted, sorted, tested and grouped by value }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Decimals,
  System.Diagnostics,
  System.Pivot.Types,
  System.Pivot.Engine,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Grid,
  Vcl.GridStyleRules;
{$ENDREGION}

type
  TGridNumberTests = class(TTestCase)
  private
    FGrid: TGrid;
    procedure Fill(const AAmounts: array of string);
    { the cells of the amounts, top to bottom }
    function  Amounts: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Footer_CountsSeparatedNumbers;
    procedure Footer_TellsWhatItLeftOut;
    procedure Footer_IsOfEveryRow_WithGroupsCollapsed;
    procedure Groups_CountSeparatedNumbers;
    procedure Sort_IsByValue_WordsLast;
    procedure Rules_CompareValues;
    procedure Pivot_SumsSeparatedNumbers;
    procedure ManyRows_AreFast;
  end;

implementation

type
  TGridRules = class(TGrid);

procedure TGridNumberTests.SetUp;
begin
  FGrid := TGrid.Create(nil);
  FGrid.Columns.AddColumn('Name', ctText);
  FGrid.Columns.AddColumn('Amount', ctNumber).FooterFunction := ffSum;
end;

procedure TGridNumberTests.TearDown;
begin
  FreeAndNil(FGrid);
end;

procedure TGridNumberTests.Fill(const AAmounts: array of string);
begin
  FGrid.RowCount := Length(AAmounts);
  for var I := 0 to High(AAmounts) do
  begin
    FGrid.Cells[0, I] := if I mod 2 = 0 then 'even' else 'odd';
    FGrid.Cells[1, I] := AAmounts[I];
  end;
end;

function TGridNumberTests.Amounts: string;
begin
  Result := '';
  for var I := 0 to FGrid.RowCount - 1 do
    Result := Result + (if I > 0 then '|' else '') + FGrid.Cells[1, FGrid.VisualToDataRow(I)];
end;

procedure TGridNumberTests.Footer_CountsSeparatedNumbers;
begin
  Fill(['1,234', '1000', '-1,000,000.5', ' 7 ']);
  Chk.AreEqual('-997,759.5', FGrid.FooterValue(1));
  FGrid.Columns[1].FooterFunction := ffMax;
  Chk.AreEqual('1,234', FGrid.FooterValue(1));
  FGrid.Columns[1].FooterFunction := ffMin;
  Chk.AreEqual('-1,000,000.5', FGrid.FooterValue(1));
  FGrid.Columns[1].FooterFunction := ffAverage;
  Chk.AreEqual('-249,439.88', FGrid.FooterValue(1));
  FGrid.Columns[1].FooterFunction := ffCount;
  Chk.AreEqual('4', FGrid.FooterValue(1));
end;

procedure TGridNumberTests.Footer_TellsWhatItLeftOut;
begin
  Fill(['1,234', '', '12,34', 'soon', '  ', NullMarker]);
  Chk.AreEqual('1,234', FGrid.FooterValue(1));
  Chk.AreEqual(2, FGrid.FooterUnreadCount(1));
  FGrid.Cells[1, 3] := '1';
  Chk.AreEqual(1, FGrid.FooterUnreadCount(1));
  Chk.AreEqual('1,235', FGrid.FooterValue(1));
  Chk.AreEqual(0, FGrid.FooterUnreadCount(0), 'a column without a function');
end;

procedure TGridNumberTests.Footer_IsOfEveryRow_WithGroupsCollapsed;
begin
  Fill(['1,000', '2,000', '3,000', '4,000']);
  FGrid.GroupByColumn(0);
  Chk.AreEqual('10,000', FGrid.FooterValue(1), 'expanded');
  FGrid.CollapseAllGroups;
  Chk.AreEqual('10,000', FGrid.FooterValue(1), 'collapsed');
end;

procedure TGridNumberTests.Groups_CountSeparatedNumbers;
begin
  Fill(['1,000', '2,000', '3,000', '4,000']);
  FGrid.GroupByColumn(0);
  FGrid.ExportOptions := [geoGroupFooters];
  var FileName := ExtractFilePath(ParamStr(0)) + 'gridnumbers.csv';
  FGrid.ExportToCSV(FileName, ';');
  var Lines := autofree TStringList.Create;
  Lines.LoadFromFile(FileName, TEncoding.UTF8);
  DeleteFile(FileName);
  var Text := Lines.Text;
  { a file gets a total as a number }
  Chk.IsTrue(Text.Contains(';4000') and Text.Contains(';6000'), Text);
end;

procedure TGridNumberTests.Sort_IsByValue_WordsLast;
begin
  Fill(['1,234', '9', 'soon', '10', '', '1a', '200']);
  FGrid.SortByColumn(1, soAscending);
  Chk.AreEqual('|9|10|200|1,234|1a|soon', Amounts);
  FGrid.SortByColumn(1, soDescending);
  Chk.AreEqual('soon|1a|1,234|200|10|9|', Amounts);
end;

procedure TGridNumberTests.Rules_CompareValues;
begin
  Fill(['1,234', '999', '1,000']);
  var Rule := FGrid.ConditionalFormats.Add(gcoGreaterEqual, clRed);
  Rule.TestColumn := 1;
  Rule.Value1 := '1,000';
  var Seen := '';
  for var I := 0 to 2 do
  begin
    var Back, Ink: TColor;
    var Style: TFontStyles;
    Seen := Seen + (if TGridRules(FGrid).EvalCellStyle(1, I, Back, Ink, Style) then 'y' else 'n');
  end;
  Chk.AreEqual('yny', Seen);
end;

procedure TGridNumberTests.Pivot_SumsSeparatedNumbers;
begin
  for var Kind in [pfkNumber, pfkCurrency] do
  begin
    var Source := NewPivotArraySource([PivotField('Name', pfkText), PivotField('Amount', Kind)]);
    Source.AddRow(['a', '1,234.5']);
    Source.AddRow(['a', '1000']);
    Source.AddRow(['a', 'soon']);
    var Engine := autofree TPivotEngine.Create(nil);
    Engine.BeginUpdate;
    Engine.Source := Source;
    var Row := Engine.Fields.Add;
    Row.FieldName := 'Name';
    Row.Area := pvaRow;
    var Amount := Engine.Fields.Add;
    Amount.FieldName := 'Amount';
    Amount.Area := pvaValue;
    Engine.EndUpdate;
    Engine.RebuildCube;
    Engine.RebuildLayout;
    Chk.AreEqual('2234.5', VarToStr(Engine.GetCell(0, 0)), Format('%d lines, %d columns, %d measures', [Engine.RowLineCount, Engine.ColLineCount,
      Engine.MeasureCount]));
  end;
end;

procedure TGridNumberTests.ManyRows_AreFast;
const
  CRows = 100000;
begin
  for var Separated in [False, True] do
  begin
    FGrid.BeginUpdate;
    FGrid.RowCount := CRows;
    for var I := 0 to CRows - 1 do
    begin
      FGrid.Cells[0, I] := IntToStr(I mod 100);
      var Value: Double := (I * 7919) mod 9999991 + 0.25;
      FGrid.Cells[1, I] := FormatFloat(if Separated then '#,##0.00' else '0.00', Value);
    end;
    FGrid.EndUpdate;
    var Watch := TStopwatch.StartNew;
    var Sum := FGrid.FooterValue(1);
    var FooterTime := Watch.ElapsedMilliseconds;
    Watch := TStopwatch.StartNew;
    FGrid.SortByColumn(1, soAscending);
    var SortTime := Watch.ElapsedMilliseconds;
    Watch := TStopwatch.StartNew;
    FGrid.GroupByColumn(0);
    var GroupTime := Watch.ElapsedMilliseconds;
    FGrid.ClearGrouping;
    { what a cell cost before (TryStrToFloat) and costs now }
    var Number: Double;
    Watch := TStopwatch.StartNew;
    for var I := 0 to CRows - 1 do
      TryStrToFloat(FGrid.Cells[1, I], Number);
    var OldTime := Watch.ElapsedMilliseconds;
    Watch := TStopwatch.StartNew;
    for var I := 0 to CRows - 1 do
      TryReadNumber(FGrid.Cells[1, I], Number);
    WriteLn(ErrOutput, Format('reading only: %d ms with TryStrToFloat, %d ms now', [OldTime, Watch.ElapsedMilliseconds]));
    WriteLn(ErrOutput, Format('%d rows, separated %s: footer %d ms, sort %d ms, group %d ms (%s)', [CRows, BoolToStr(Separated, True),
      FooterTime, SortTime, GroupTime, Sum]));
    Chk.IsTrue(FooterTime < 1000, 'footer: ' + FooterTime.ToString + ' ms');
  end;
end;

initialization
  RegisterTest(TGridNumberTests.Suite);

end.
