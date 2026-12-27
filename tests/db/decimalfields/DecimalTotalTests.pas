/// <summary>Totals of decimal fields to the last digit: the footers and groups of a grid, a pivot, a memory dataset; and the same
///   text for the same amount wherever it is shown.</summary>
unit DecimalTotalTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Decimals,
  System.Math,
  Data.DB,
  Data.FmtBcd,
  Data.MemoryDataSet,
  Vcl.Controls,
  Vcl.Grid,
  Vcl.DBGrids,
  Vcl.NumberEdit,
  Vcl.DbNumberEdit,
  Vcl.PivotDataSetSource,
  Vcl.WinForms,
  Reporting.Numbers,
  System.Pivot.Types,
  System.Pivot.Engine,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TDecimalTotalTests = class(TTestCase)
  private
    FForm: TForm;
    FTable: TMemoryDataSet;
    FSource: TDataSource;
    procedure Open(AType: TFieldType; ASize: Integer; const AValues: array of string; const AFormat: string = '');
    function  BoundGrid: TDBGrid;
    function  FooterOf(AFunction: TFooterFunction; const AValues: array of string): string;
    function  PivotOf(AAggregate: TPivotAggregate): Variant;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Total_AddsAsDecimals;
    procedure Total_ManyValues;
    procedure Grid_Footer;
    procedure Grid_Groups;
    procedure Bound_CountsValuesNotTexts;
    procedure Bound_Reals;
    procedure Bound_RealsKeepWhatIsDropped;
    procedure Bound_TotalHasTheFormatOfTheColumn;
    procedure Bound_WhileEditing;
    procedure Bound_OwnTextIsCounted;
    procedure Pivot_Amounts;
    procedure MemData_Averages;
    procedure SameAmount_SameText;
  end;

implementation

const
  Longs: array[0..2] of string = ('12345678901234567.01', '0.02', '-7.25');

procedure TDecimalTotalTests.SetUp;
begin
  FForm := TForm.Create(nil);
  FTable := TMemoryDataSet.Create(FForm);
  FSource := TDataSource.Create(FForm);
  FSource.DataSet := FTable;
end;

procedure TDecimalTotalTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TDecimalTotalTests.Open(AType: TFieldType; ASize: Integer; const AValues: array of string; const AFormat: string);
begin
  FTable.Close;
  FTable.AddField('Name', ftWideString, 10);
  FTable.AddField('Amount', AType, ASize);
  FTable.Open;
  for var Text in AValues do
  begin
    FTable.Append;
    FTable.FieldByName('Name').AsString := 'a';
    if Text <> '' then
      FTable.FieldByName('Amount').AsString := Text;
    FTable.Post;
  end;
  TNumericField(FTable.FieldByName('Amount')).DisplayFormat := AFormat;
end;

function TDecimalTotalTests.BoundGrid: TDBGrid;
begin
  Result := TDBGrid.Create(FForm);
  Result.Parent := FForm;
  Result.DataSource := FSource;
  Result.Columns[1].FooterFunction := ffSum;
end;

function TDecimalTotalTests.FooterOf(AFunction: TFooterFunction; const AValues: array of string): string;
begin
  var Grid := autofree TGrid.Create(nil);
  var Column := Grid.Columns.AddColumn('Amount', 100);
  Column.ColumnType := ctNumber;
  Column.FooterFunction := AFunction;
  Grid.RowCount := Length(AValues);
  for var I := 0 to High(AValues) do
    Grid.Cells[0, I] := AValues[I];
  Result := Grid.FooterValue(0);
end;

procedure TDecimalTotalTests.Total_AddsAsDecimals;
begin
  var Total := Default(TDecimalTotal);
  for var Text in ['0.1', '-3', '123456789012345678901234567890', '1E-20', '99999999999999999', '0.000000000000000001', '250000'] do
    Total.Add(TDecimal.Parse(Text));
  Chk.AreEqual('123456789012445678901234817886.10000000000000000101', Total.Sum.ToString);
  Chk.AreEqual('-3', Total.Min.ToString);
  Chk.AreEqual('123456789012345678901234567890', Total.Max.ToString);
  Chk.AreEqual(7, Total.Count);

  { past what an Int64 holds }
  Total := Default(TDecimalTotal);
  for var I := 1 to 1000 do
    Total.Add(TDecimal.Parse('-999999999999999.999'));
  Chk.AreEqual('-999999999999999999', Total.Sum.ToString);
  Chk.AreEqual('-999999999999999.999', Total.Average.ToString);
  Chk.AreEqual('0', Default(TDecimalTotal).Sum.ToString);
end;

{ the quick way against one number at a time }
procedure TDecimalTotalTests.Total_ManyValues;
begin
  RandSeed := 7;
  for var Round := 1 to 300 do
  begin
    var Total := Default(TDecimalTotal);
    var Texts := Default(TDecimalTotal);
    var Expected := TDecimal.Zero;
    var Least, Most: TDecimal;
    for var I := 1 to 40 do
    begin
      var Text := if Random(2) = 0 then '-' else '';
      for var J := 0 to Random(22) do
        Text := Text + IntToStr(Random(10));
      if Random(3) > 0 then
      begin
        Text := Text + '.';
        for var J := 0 to Random(if Random(8) = 0 then 24 else 4) do
          Text := Text + IntToStr(Random(10));
      end;
      var Value := TDecimal.Parse(Text);
      Total.Add(Value);
      Chk.IsTrue(Texts.TryAdd(Text), Text);
      Expected := Expected + Value;
      Least := if I = 1 then Value else TDecimal.Min(Least, Value);
      Most := if I = 1 then Value else TDecimal.Max(Most, Value);
    end;
    Chk.AreEqual(Expected.ToString, Total.Sum.ToString);
    Chk.AreEqual(Least.ToString, Total.Min.ToString);
    Chk.AreEqual(Most.ToString, Total.Max.ToString);
    Chk.AreEqual(Expected.ToString, Texts.Sum.ToString);
    Chk.AreEqual(Least.ToString, Texts.Min.ToString);
    Chk.AreEqual(Most.ToString, Texts.Max.ToString);
    Chk.AreEqual(40, Texts.Count);
    var Both := Total;
    Both.Merge(Texts);
    Both.Merge(Default(TDecimalTotal));
    Chk.AreEqual((Expected + Expected).ToString, Both.Sum.ToString);
    Chk.AreEqual(Least.ToString, Both.Min.ToString);
    Chk.AreEqual(Most.ToString, Both.Max.ToString);
    Chk.AreEqual(80, Both.Count);
    Chk.IsFalse(Texts.TryAdd('-') or Texts.TryAdd('') or Texts.TryAdd('1.2.3') or Texts.TryAdd('.') or Texts.TryAdd('12x'));
    Chk.AreEqual(40, Texts.Count);
  end;
end;

procedure TDecimalTotalTests.Grid_Footer;
begin
  Chk.AreEqual('12,345,678,901,234,559.78', FooterOf(ffSum, Longs));
  Chk.AreEqual('12,345,678,901,234,567.01', FooterOf(ffMax, Longs));
  Chk.AreEqual('-7.25', FooterOf(ffMin, Longs));
  Chk.AreEqual('4,115,226,300,411,519.93', FooterOf(ffAverage, Longs));
  Chk.AreEqual('1.01', FooterOf(ffAverage, ['1.00', '1.01']));
  { separated and plain numbers, blanks }
  Chk.AreEqual('12,345,678,901,234,569', FooterOf(ffSum, ['12,345,678,901,234,567', '', '2']));
end;

procedure TDecimalTotalTests.Grid_Groups;
begin
  var Grid := autofree TGrid.Create(nil);
  Grid.Columns.AddColumn('Name', 100);
  var Column := Grid.Columns.AddColumn('Amount', 100);
  Column.ColumnType := ctNumber;
  Column.FooterFunction := ffSum;
  Grid.RowCount := 3;
  for var I := 0 to 2 do
  begin
    Grid.Cells[0, I] := if I = 2 then 'b' else 'a';
    Grid.Cells[1, I] := Longs[I];
  end;
  Grid.GroupByColumn(0);
  Grid.ExportOptions := [geoGroupFooters];
  var FileName := ExtractFilePath(ParamStr(0)) + 'decimaltotals.csv';
  Grid.ExportToCSV(FileName, ';');
  var Lines := autofree TStringList.Create;
  Lines.LoadFromFile(FileName, TEncoding.UTF8);
  DeleteFile(FileName);
  { a file gets the number, not the text shown }
  Chk.IsTrue(Lines.Text.Contains(';12345678901234567.03'), Lines.Text);
  Chk.IsTrue(Lines.Text.Contains(';-7.25'), Lines.Text);
end;

procedure TDecimalTotalTests.Bound_CountsValuesNotTexts;
begin
  for var Kind in [ftFMTBcd, ftBCD, ftCurrency] do
  begin
    FTable.Free;
    FTable := TMemoryDataSet.Create(FForm);
    FSource.DataSet := FTable;
    { shown without decimals, with words around them, negative ones in brackets }
    Open(Kind, if Kind = ftCurrency then 0 else 2, ['1.40', '1.40', '-0.15', ''], '"₩" #,##0;(#,##0)');
    var Grid := BoundGrid;
    Chk.AreEqual('₩ 3', Grid.FooterValue(1), 'type ' + Ord(Kind).ToString);
    Chk.AreEqual(0, Grid.FooterUnreadCount(1));
    Grid.Free;
  end;

  FTable.Free;
  FTable := TMemoryDataSet.Create(FForm);
  FSource.DataSet := FTable;
  Open(ftFMTBcd, 2, Longs, '#,##0');
  Chk.AreEqual('12,345,678,901,234,560', BoundGrid.FooterValue(1));
end;

procedure TDecimalTotalTests.Bound_Reals;
begin
  for var Kind in [ftFloat, ftSingle] do
  begin
    FTable.Free;
    FTable := TMemoryDataSet.Create(FForm);
    FSource.DataSet := FTable;
    Open(Kind, 0, ['1.4', '1.4', ''], '#,##0');
    var Grid := BoundGrid;
    Chk.AreEqual('3', Grid.FooterValue(1), 'type ' + Ord(Kind).ToString);
    Grid.Columns[1].FooterFunction := ffAverage;
    Grid.Columns[1].DisplayFormat := '0.00';
    Chk.AreEqual('1.40', Grid.FooterValue(1), 'type ' + Ord(Kind).ToString);
    Grid.Columns[1].FooterFunction := ffMax;
    Chk.AreEqual('1.40', Grid.FooterValue(1), 'type ' + Ord(Kind).ToString);
    Grid.Free;
  end;
end;

procedure TDecimalTotalTests.Bound_RealsKeepWhatIsDropped;
begin
  { plain adding gives 0 }
  Open(ftFloat, 0, ['1', '1E17', '1', '-1E17']);
  Chk.AreEqual('2', BoundGrid.FooterValue(1));

  var Total := Default(TRealTotal);
  for var I := 1 to 1000000 do
    Total.Add(0.1);
  Chk.IsTrue(Total.Sum = 100000, Total.Sum.ToString);
  var Parts := Default(TRealTotal);
  for var I := 1 to 1000 do
  begin
    var Part := Default(TRealTotal);
    for var J := 1 to 1000 do
      Part.Add(0.1);
    Parts.Merge(Part);
  end;
  Chk.IsTrue(Parts.Sum = 100000, Parts.Sum.ToString);
  Chk.AreEqual(1000000, Parts.Count);
  Total.Add(1.7E308);
  Total.Add(1.7E308);
  Chk.IsTrue(IsInfinite(Total.Sum));
end;

procedure TDecimalTotalTests.Bound_TotalHasTheFormatOfTheColumn;
begin
  { the column's own format, the one of the field, none }
  Open(ftFMTBcd, 2, ['1.10', '2.20'], '0.000');
  var Grid := BoundGrid;
  Chk.AreEqual('3.300', Grid.FooterValue(1));
  Grid.Columns[1].DisplayFormat := '#,##0.0" kg"';
  Chk.AreEqual('3.3 kg', Grid.FooterValue(1));
  Grid.Columns[1].DisplayFormat := '';
  Chk.AreEqual('3.300', Grid.FooterValue(1));
  TNumericField(FTable.FieldByName('Amount')).DisplayFormat := '';
  Chk.AreEqual('3.3', BoundGrid.FooterValue(1));
end;

procedure TDecimalTotalTests.Bound_WhileEditing;
begin
  Open(ftFMTBcd, 2, ['1.10', '2.20']);
  var Grid := BoundGrid;
  FTable.First;
  FTable.Next;
  Chk.AreEqual('3.3', Grid.FooterValue(1));
  Chk.AreEqual(2, FTable.RecNo, 'where it was');
  FTable.Edit;
  FTable.FieldByName('Amount').AsString := '5.05';
  Grid.FooterValue(1);
  Chk.IsTrue(FTable.State = dsEdit, 'still being edited');
  Chk.AreEqual('5.05', FTable.FieldByName('Amount').AsString);
  FTable.Post;
  Chk.AreEqual('6.15', Grid.FooterValue(1));
end;

procedure TDecimalTotalTests.Bound_OwnTextIsCounted;
begin
  Open(ftFMTBcd, 2, ['1.10', '2.20']);
  var Grid := BoundGrid;
  Grid.OnGetCellText := procedure(ASender: TObject; ACol, ARow: Integer; var AText: string)
    begin
      { the grid asks for its new row as well }
      AText := if ARow < 2 then '10' else '';
    end;
  Chk.AreEqual('20', Grid.FooterValue(1));
end;

function TDecimalTotalTests.PivotOf(AAggregate: TPivotAggregate): Variant;
begin
  var Source: IPivotDataSource := TPivotDataSetSource.Create(FTable);
  var Engine := autofree TPivotEngine.Create(nil);
  Engine.BeginUpdate;
  Engine.Source := Source;
  var Row := Engine.Fields.Add;
  Row.FieldName := 'Name';
  Row.Area := pvaRow;
  var Amount := Engine.Fields.Add;
  Amount.FieldName := 'Amount';
  Amount.Area := pvaValue;
  Amount.Aggregate := AAggregate;
  Engine.EndUpdate;
  Engine.RebuildCube;
  Engine.RebuildLayout;
  Chk.IsTrue(Engine.IsExactMeasure(0));
  Result := Engine.GetCell(0, 0);
end;

procedure TDecimalTotalTests.Pivot_Amounts;
begin
  Open(ftBCD, 4, ['900000000000000.1234', '20000000000000.0001']);
  Chk.AreEqual('920000000000000.1235', VarToStr(PivotOf(pvgSum)));
  Chk.AreEqual('460000000000000.0618', VarToStr(PivotOf(pvgAverage)));

  { more than a Currency holds: not a negative number }
  FTable.Append;
  FTable.FieldByName('Name').AsString := 'a';
  FTable.FieldByName('Amount').AsString := '900000000000000';
  FTable.Post;
  Chk.AreEqual(1.82E15, Double(PivotOf(pvgSum)), 1);
end;

procedure TDecimalTotalTests.MemData_Averages;
begin
  Open(ftFMTBcd, 2, ['12345678901234567.01', '12345678901234567.03']);
  Chk.AreEqual('24691357802469134.04', VarToStr(FTable.Aggregate(akSum, 'Amount')));
  Chk.AreEqual('12345678901234567.02', VarToStr(FTable.Aggregate(akAvg, 'Amount')));
end;

{ a field, a column of a grid, a number edit, a report }
procedure TDecimalTotalTests.SameAmount_SameText;
const
  Mask = '#,##0.00';
  Amounts: array[0..6] of string = ('1.005', '-1.005', '2.675', '1234567.895', '-0.004', '0', '123456789012.345');
  Expected: array[0..6] of string = ('1.01', '-1.01', '2.68', '1,234,567.90', '0.00', '0.00', '123,456,789,012.35');
begin
  var Plain := TGrid.Create(FForm);
  Plain.Parent := FForm;
  var Column := Plain.Columns.AddColumn('Amount', 100);
  Column.ColumnType := ctNumber;
  Column.DisplayFormat := Mask;
  Plain.RowCount := 1;
  for var Kind in [ftBCD, ftFMTBcd] do
    for var I := 0 to High(Amounts) do
    begin
      var What := Format('%s, type %d', [Amounts[I], Ord(Kind)]);
      FTable.Free;
      FTable := TMemoryDataSet.Create(FForm);
      FSource.DataSet := FTable;
      Open(Kind, 4, [Amounts[I]], Mask);
      Chk.AreEqual(Expected[I], FTable.FieldByName('Amount').DisplayText, What + ': field');

      { a column with a format of its own, over a field without one }
      TNumericField(FTable.FieldByName('Amount')).DisplayFormat := '';
      var Bound := BoundGrid;
      Bound.Columns[1].DisplayFormat := Mask;
      Bound.FindText := Expected[I];
      Chk.IsTrue(Bound.IsFindMatch(1, 0), What + ': bound grid');
      Bound.Free;

      Plain.Cells[0, 0] := Amounts[I];
      Plain.FindText := Expected[I];
      Chk.IsTrue(Plain.IsFindMatch(0, 0), What + ': grid');

      Chk.AreEqual(Expected[I], FormatCurr(Mask, StrToCurr(Amounts[I])), What + ': FormatCurr');
      Chk.AreEqual(Expected[I], TDecimal.Parse(Amounts[I]).Format(Mask), What + ': TDecimal');

      Chk.AreEqual(Expected[I], FormatReportNumber(FTable.FieldByName('Amount').Value, Mask), What + ': report');

      var Edit := TNumberEdit.Create(FForm);
      Edit.Parent := FForm;
      Edit.NumberKind := nkDecimal;
      Edit.DecimalPlaces := 2;
      Edit.Value := TDecimal.Parse(Amounts[I]);
      Chk.AreEqual(Expected[I], Edit.Text, What + ': number edit');
      Edit.Free;

      var DbEdit := TDBNumberEdit.Create(FForm);
      DbEdit.Parent := FForm;
      DbEdit.DecimalPlaces := 2;
      DbEdit.DataSource := FSource;
      DbEdit.DataField := 'Amount';
      Chk.AreEqual(Expected[I], DbEdit.Text, What + ': TDBNumberEdit');
      DbEdit.Free;
    end;
end;

initialization
  RegisterTest(TDecimalTotalTests);
end.
