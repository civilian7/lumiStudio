/// <summary>A grid works with the values of the fields, not with the texts it shows: sorting, filters, conditional formats, copies
///   and files. The formats here round, so the texts lose what is compared.</summary>
unit CellValueTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.DateUtils,
  System.Zip,
  System.Decimals,
  Data.DB,
  Data.MemoryDataSet,
  Data.Export.Html,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Grid,
  Vcl.GridFilterBuilder,
  Vcl.GridStyleRules,
  Vcl.TreeList,
  Vcl.VerticalGrid,
  Vcl.PivotGrid,
  Vcl.PivotDataSetSource,
  Vcl.DBGrids,
  Vcl.WinForms,
  System.Pivot.Types,
  System.Pivot.Engine,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TCellValueTests = class(TTestCase)
  private
    FForm: TForm;
    FTable: TMemoryDataSet;
    FSource: TDataSource;
    { Id 1.., and a Value with that format }
    procedure Open(AType: TFieldType; ASize: Integer; const AValues: array of string; const AFormat: string);
    function  BoundGrid: TDBGrid;
    { the Ids of the rows, top to bottom }
    function  Order(AGrid: TCustomGrid): string;
    { the Ids the filter row leaves, and the filter builder }
    function  Filtered(AGrid: TDBGrid; const AExpression: string): string;
    function  Built(AGrid: TDBGrid; AOp: TFilterOp; const AValue: string; const AValue2: string = ''): string;
    procedure GiveState(ASender: TField; var AText: string; ADisplayText: Boolean);
    function  FileText(const AExtension: string): string;
    function  PivotOf(const AValues: array of Variant; AAggregate: TPivotAggregate; ARunning: Boolean = False): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Sort_ByValue;
    procedure Sort_LongNumbers;
    procedure Sort_TextColumnOfANumberField;
    procedure Sort_Dates;
    procedure Sort_OwnText;
    procedure Filter_ByValue;
    procedure Filter_LongNumbers;
    procedure Filter_Dates;
    procedure Rules_ByValue;
    procedure Copy_GivesTheValue;
    procedure Files_GetTheValue;
    procedure Column_FormatOverAFormattedField;
    procedure Tree_SortsAndAddsValues;
    procedure Tree_UnboundNumbers;
    procedure Vertical_Format;
    procedure Vertical_OfAField;
    procedure Pivot_LongWholes;
    procedure Pivot_FileGetsNumbers;
  end;

implementation

type
  TOpenGrid = class(TDBGrid);
  TOpenTree = class(TDBTreeList);
  TOpenVertical = class(TVerticalGrid);

procedure TCellValueTests.SetUp;
begin
  FForm := TForm.Create(nil);
  FSource := TDataSource.Create(FForm);
end;

procedure TCellValueTests.TearDown;
begin
  FreeAndNil(FForm);
  FTable := nil;
end;

procedure TCellValueTests.Open(AType: TFieldType; ASize: Integer; const AValues: array of string; const AFormat: string);
begin
  FTable.Free;
  FTable := TMemoryDataSet.Create(FForm);
  FTable.AddField('Id', ftInteger);
  FTable.AddField('Parent', ftInteger);
  FTable.AddField('Value', AType, ASize);
  FTable.Open;
  for var I := 0 to High(AValues) do
  begin
    FTable.Append;
    FTable.Fields[0].AsInteger := I + 1;
    if AValues[I] <> '' then
    begin
      if AType in [ftDate, ftDateTime] then
        FTable.Fields[2].AsDateTime := ISO8601ToDate(AValues[I])
      else
        FTable.Fields[2].AsString := AValues[I];
    end;
    FTable.Post;
  end;
  if FTable.Fields[2] is TDateTimeField then
    TDateTimeField(FTable.Fields[2]).DisplayFormat := AFormat
  else
    TNumericField(FTable.Fields[2]).DisplayFormat := AFormat;
  FSource.DataSet := FTable;
end;

function TCellValueTests.BoundGrid: TDBGrid;
begin
  Result := TDBGrid.Create(FForm);
  Result.Parent := FForm;
  Result.DataSource := FSource;
end;

function TCellValueTests.Order(AGrid: TCustomGrid): string;
begin
  Result := '';
  for var I := 0 to AGrid.RowCount - 1 do
  begin
    var Row := AGrid.VisualToDataRow(I);
    if (Row >= 0) and (Row < FTable.RecordCount) then
      Result := Result + AGrid.Cells[0, Row];
  end;
end;

function TCellValueTests.Filtered(AGrid: TDBGrid; const AExpression: string): string;
begin
  Result := '';
  var Grid := TOpenGrid(AGrid);
  for var I := 0 to FTable.RecordCount - 1 do
  begin
    var Value: TGridCellValue;
    Grid.ReadCellValue(2, I, Value);
    if Grid.MatchesFilterExpr(Grid.Cells[2, I], Value.PlainText, AExpression, Grid.Columns[2].ColumnType) then
      Result := Result + Grid.Cells[0, I];
  end;
end;

function TCellValueTests.Built(AGrid: TDBGrid; AOp: TFilterOp; const AValue, AValue2: string): string;
begin
  var Tree := autofree TFilterNode.Create(fnkGroup);
  var Condition := Tree.AddCondition(2, AOp);
  Condition.Value1 := AValue;
  Condition.Value2 := AValue2;
  AGrid.LoadFilterTree(FilterNodeToJson(Tree));
  Result := Order(AGrid);
  AGrid.ClearFilterTree;
end;

procedure TCellValueTests.GiveState(ASender: TField; var AText: string; ADisplayText: Boolean);
begin
  AText := if ASender.AsInteger = 1 then 'open' else if ASender.AsInteger = 2 then 'closed' else 'lost';
end;

function TCellValueTests.FileText(const AExtension: string): string;
begin
  var FileName := ExtractFilePath(ParamStr(0)) + 'cellvalues.' + AExtension;
  if AExtension = 'xlsx' then
  begin
    var Zip := autofree TZipFile.Create;
    Zip.Open(FileName, zmRead);
    var Bytes: TBytes;
    Zip.Read('xl/worksheets/sheet1.xml', Bytes);
    Result := TEncoding.UTF8.GetString(Bytes);
    Zip.Close;
  end
  else
  begin
    var Lines := autofree TStringList.Create;
    Lines.LoadFromFile(FileName, TEncoding.UTF8);
    Result := Lines.Text;
  end;
  DeleteFile(FileName);
end;

procedure TCellValueTests.Sort_ByValue;
begin
  { 10 before 9 as texts, 1.4 and 1.1 the same as shown, words around them }
  for var Kind in [ftFloat, ftSingle, ftFMTBcd, ftBCD, ftCurrency] do
  begin
    Open(Kind, if Kind in [ftFMTBcd, ftBCD] then 2 else 0, ['1.4', '10', '', '1.1', '9'], '"No." #,##0');
    var Grid := BoundGrid;
    Grid.SortByColumn(2, soAscending);
    Chk.AreEqual('34152', Order(Grid), 'type ' + Ord(Kind).ToString);
    Grid.SortByColumn(2, soDescending);
    Chk.AreEqual('25143', Order(Grid), 'type ' + Ord(Kind).ToString);
    Grid.Free;
  end;
end;

procedure TCellValueTests.Sort_LongNumbers;
begin
  { these are one Double }
  Open(ftFMTBcd, 2, ['12345678901234567.03', '12345678901234567.01', '12345678901234567.02'], '');
  var Grid := BoundGrid;
  Grid.SortByColumn(2, soAscending);
  Chk.AreEqual('231', Order(Grid));

  { and without a dataset, one written shorter }
  var Plain := autofree TGrid.Create(nil);
  Plain.Columns.AddColumn('Id', 100);
  Plain.Columns.AddColumn('Value', ctNumber);
  Plain.RowCount := 3;
  var Values: TArray<string> := ['9,007,199,254,740,993', '9007199254740992', '9007199254740992.5'];
  for var I := 0 to 2 do
  begin
    Plain.Cells[0, I] := (I + 1).ToString;
    Plain.Cells[1, I] := Values[I];
  end;
  Plain.SortByColumn(1, soAscending);
  Chk.AreEqual('231', Order(Plain));
end;

procedure TCellValueTests.Sort_TextColumnOfANumberField;
begin
  Open(ftInteger, 0, ['10', '9', '100'], '');
  var Grid := TDBGrid.Create(FForm);
  Grid.Parent := FForm;
  { a column laid out by hand is of text }
  Grid.Columns.AddColumn('Id', 50).DataField := 'Id';
  Grid.Columns.AddColumn('Value', 50).DataField := 'Value';
  Grid.DataSource := FSource;
  Chk.IsTrue(Grid.Columns[1].ColumnType = ctText);
  Grid.SortByColumn(1, soAscending);
  Chk.AreEqual('213', Order(Grid));
end;

procedure TCellValueTests.Sort_Dates;
begin
  { the day comes first in the text }
  Open(ftDateTime, 0, ['2026-02-01T10:00:00', '2025-12-31T00:00:00', '', '2026-02-01T09:00:00'], 'dd.mm.yy');
  var Grid := BoundGrid;
  Grid.SortByColumn(2, soAscending);
  Chk.AreEqual('3241', Order(Grid));
end;

{ a number shown by name: the name is what is sorted, copied and written }
procedure TCellValueTests.Sort_OwnText;
begin
  Open(ftInteger, 0, ['1', '2', '3'], '');
  FTable.Fields[2].OnGetText := GiveState;
  var Grid := BoundGrid;
  Grid.SortByColumn(2, soAscending);
  Chk.AreEqual('231', Order(Grid));
  Chk.AreEqual('closed', Grid.CellCopyText(2, 1));
  { a total is of the numbers }
  Grid.Columns[2].FooterFunction := ffSum;
  Chk.AreEqual('6', Grid.FooterValue(2));
end;

procedure TCellValueTests.Filter_ByValue;
begin
  for var Kind in [ftFloat, ftFMTBcd] do
  begin
    Open(Kind, if Kind = ftFMTBcd then 2 else 0, ['1.4', '1', '1234.5', ''], '#,##0" kg"');
    var Grid := BoundGrid;
    Chk.AreEqual('13', Filtered(Grid, '>1'));
    Chk.AreEqual('1', Filtered(Grid, '=1.4'));
    Chk.AreEqual('1', Filtered(Grid, '1.1..1.5'));
    Chk.AreEqual('234', Filtered(Grid, '<>1.4'));
    Chk.AreEqual('3', Filtered(Grid, '>=1,234.5'));
    { words are looked for in what is shown }
    Chk.AreEqual('123', Filtered(Grid, 'kg'));
    Chk.AreEqual('13', Built(Grid, foGreater, '1'));
    Chk.AreEqual('1', Built(Grid, foBetween, '1.5', '1.1'));
    Chk.AreEqual('4', Built(Grid, foIsEmpty, ''));
    Grid.Free;
  end;

  { 0.1 + 0.2 is 0.3 to who types it }
  Open(ftFloat, 0, ['0.1'], '');
  FTable.Edit;
  FTable.Fields[2].AsFloat := Double(0.1) + Double(0.2);
  FTable.Post;
  Chk.AreEqual('1', Filtered(BoundGrid, '=0.3'));
end;

procedure TCellValueTests.Filter_LongNumbers;
begin
  Open(ftLargeint, 0, ['9007199254740993', '9007199254740992'], '');
  var Grid := BoundGrid;
  Chk.AreEqual('1', Filtered(Grid, '=9007199254740993'));
  Chk.AreEqual('1', Filtered(Grid, '>9007199254740992'));
  Chk.AreEqual('2', Built(Grid, foEqual, '9007199254740992'));
  Chk.AreEqual('1', Built(Grid, foNotEqual, '9007199254740992'));
end;

procedure TCellValueTests.Filter_Dates;
begin
  { no year in the text }
  Open(ftDateTime, 0, ['2026-02-01T10:00:00', '2025-02-01T00:00:00', '2026-02-02T00:00:00.250'], 'mm-dd');
  var Grid := BoundGrid;
  Chk.AreEqual('1', Filtered(Grid, '=2026-02-01'));
  Chk.AreEqual('13', Filtered(Grid, '>2025-12-31'));
  Chk.AreEqual('2', Built(Grid, foLess, '2026-01-01'));
end;

procedure TCellValueTests.Rules_ByValue;
begin
  Open(ftFloat, 0, ['1.4', '1.1', '0.6'], '#,##0');
  var Grid := TOpenGrid(BoundGrid);
  var Rule := Grid.ConditionalFormats.Add(gcoGreater, clRed);
  Rule.TestColumn := 2;
  Rule.Value1 := '1.2';
  var Seen := '';
  for var I := 0 to 2 do
  begin
    var Back, Ink: TColor;
    var Style: TFontStyles;
    Seen := Seen + (if Grid.EvalCellStyle(2, I, Back, Ink, Style) then 'y' else 'n');
  end;
  Chk.AreEqual('ynn', Seen);

  { all of them show 1: the largest is one of them }
  Rule.RuleType := grtTopBottom;
  Rule.TopBottomCount := 1;
  Seen := '';
  for var I := 0 to 2 do
  begin
    var Back, Ink: TColor;
    var Style: TFontStyles;
    Seen := Seen + (if Grid.EvalCellStyle(2, I, Back, Ink, Style) then 'y' else 'n');
  end;
  Chk.AreEqual('ynn', Seen);
end;

procedure TCellValueTests.Copy_GivesTheValue;
begin
  Open(ftFloat, 0, ['1234567.25', ''], '#,##0" kg"');
  var Grid := BoundGrid;
  Chk.AreEqual('1234567.25', Grid.CellCopyText(2, 0));
  Chk.AreEqual('', Grid.CellCopyText(2, 1));
  Open(ftFMTBcd, 2, ['12345678901234567.05'], '#,##0');
  Chk.AreEqual('12345678901234567.05', BoundGrid.CellCopyText(2, 0));
  Open(ftDateTime, 0, ['2026-02-01T10:00:00'], 'dd.mm.yy');
  Chk.AreEqual('2026-02-01 10:00:00', BoundGrid.CellCopyText(2, 0));

  { with the texts of the app }
  var Grid2 := BoundGrid;
  Grid2.OnGetCellText := procedure(ASender: TObject; ACol, ARow: Integer; var AText: string)
    begin
      AText := 'mine';
    end;
  Chk.AreEqual('mine', Grid2.CellCopyText(2, 0));
end;

procedure TCellValueTests.Files_GetTheValue;
begin
  var Folder := ExtractFilePath(ParamStr(0));
  for var Kind in [ftFloat, ftBCD] do
  begin
    Open(Kind, if Kind = ftBCD then 2 else 0, ['1234.4', '1.4', ''], '#,##0');
    var Grid := BoundGrid;
    Grid.Columns[2].FooterFunction := ffSum;
    Grid.ExportOptions := [geoTotals];
    Grid.ExportToCSV(Folder + 'cellvalues.csv', ';');
    var Text := FileText('csv');
    Chk.IsTrue(Text.Contains('1;;1234.4'), Text);
    Chk.IsTrue(Text.Contains('2;;1.4'), Text);
    Chk.IsTrue(Text.Contains(';1235.8'), Text);

    Grid.ExportToXlsx(Folder + 'cellvalues.xlsx');
    Text := FileText('xlsx');
    Chk.IsTrue(Text.Contains('<v>1234.4</v>') and Text.Contains('<v>1.4</v>') and Text.Contains('<v>1235.8</v>'), Text);

    { a page to read keeps the texts }
    Grid.ExportToHtml(Folder + 'cellvalues.html');
    Text := FileText('html');
    Chk.IsTrue(Text.Contains('1,234') and not Text.Contains('1234.4'), Text);
    Grid.Free;
  end;

  { a date is a date cell: 46054 days }
  Open(ftDate, 0, ['2026-02-01'], 'mm-dd');
  BoundGrid.ExportToXlsx(Folder + 'cellvalues.xlsx');
  var Text := FileText('xlsx');
  Chk.IsTrue(Text.Contains('<v>46054'), Text);
end;

procedure TCellValueTests.Column_FormatOverAFormattedField;
begin
  Open(ftFloat, 0, ['1.44'], '#,##0');
  var Grid := BoundGrid;
  Grid.Columns[2].DisplayFormat := '0.00';
  Grid.FindText := '1.44';
  Chk.IsTrue(Grid.IsFindMatch(2, 0));
end;

procedure TCellValueTests.Tree_SortsAndAddsValues;
begin
  for var Kind in [ftFloat, ftFMTBcd] do
  begin
    Open(Kind, if Kind = ftFMTBcd then 2 else 0, ['1.4', '10', '', '1.1', '9'], '#,##0');
    var Tree := TOpenTree(TDBTreeList.Create(FForm));
    Tree.Parent := FForm;
    Tree.KeyField := 'Id';
    Tree.ParentField := 'Parent';
    Tree.DataSource := FSource;
    var Column := -1;
    for var I := 0 to Tree.Columns.Count - 1 do
      if SameText(Tree.Columns[I].DataField, 'Value') then
        Column := I;
    Tree.SortByColumn(Column, soAscending);
    Chk.AreEqual('34152', Order(Tree), 'type ' + Ord(Kind).ToString);
    Tree.SortByColumn(Column, soDescending);
    Chk.AreEqual('25143', Order(Tree));
    Tree.Columns[Column].FooterFunction := ffSum;
    { 21.5, with the format of the field }
    Chk.AreEqual('22', Tree.FooterValue(Column));

    { a changed record is counted as it is now }
    FTable.First;
    FTable.Edit;
    FTable.Fields[2].AsFloat := 2.4;
    FTable.Post;
    Tree.NotifyDataChanged;
    Tree.Columns[Column].DisplayFormat := '0.0';
    Tree.Columns[Column].ColumnType := ctNumber;
    Chk.AreEqual('22.5', Tree.FooterValue(Column));
    Tree.Free;
  end;
end;

procedure TCellValueTests.Tree_UnboundNumbers;
begin
  var Tree := autofree TTreeList.Create(nil);
  Tree.Columns.AddColumn('Id', 100);
  Tree.Columns.AddColumn('Value', ctNumber);
  Tree.Nodes.Add(['1', '1,000']);
  Tree.Nodes.Add(['2', '9']);
  Tree.Nodes.Add(['3', 'soon']);
  Tree.Nodes.Add(['4', '10']);
  Tree.Nodes.Add(['5', '']);
  var Seen := procedure(const AExpected: string)
    begin
      var Ids := '';
      for var Node in Tree.Nodes.Roots do
        Ids := Ids + Node.Cells[0];
      Chk.AreEqual(AExpected, Ids);
    end;
  Tree.SortByColumn(1, soAscending);
  Seen('52413');
  { a column of text stays in the order of letters }
  Tree.Columns[1].ColumnType := ctText;
  Tree.SortByColumn(1, soAscending);
  Seen('51423');
end;

procedure TCellValueTests.Vertical_Format;
begin
  var Grid := TOpenVertical(TVerticalGrid.Create(FForm));
  Grid.Parent := FForm;
  var Amount := Grid.Rows.AddRow('Amount', '');
  Amount.ColumnType := ctNumber;
  Amount.DisplayFormat := '#,##0.00';
  Grid.Cells[0, 0] := '1234567.895';
  Chk.AreEqual('1,234,567.90', Grid.GetDisplayText(0, 0));
  Chk.AreEqual('1234567.895', Grid.Cells[0, 0]);
  Chk.AreEqual('1234567.895', Grid.GetValueText(0, 0));
  Grid.Cells[0, 0] := 'soon';
  Chk.AreEqual('soon', Grid.GetDisplayText(0, 0));
  Grid.Cells[0, 0] := '';
  Chk.AreEqual('', Grid.GetDisplayText(0, 0));

  Amount.ColumnType := ctDate;
  Amount.DisplayFormat := 'dd.mm.yyyy';
  Grid.Cells[0, 0] := '2026-02-01';
  Chk.AreEqual('01.02.2026', Grid.GetDisplayText(0, 0));

  { a text column has no use for it }
  Amount.ColumnType := ctText;
  Chk.AreEqual('2026-02-01', Grid.GetDisplayText(0, 0));

  Amount.ColumnType := ctNumber;
  Amount.DisplayFormat := '0.0';
  Amount.LookupList.Values['1'] := 'one';
  Grid.Cells[0, 0] := '1';
  Chk.AreEqual('one', Grid.GetDisplayText(0, 0));
end;

procedure TCellValueTests.Vertical_OfAField;
begin
  Open(ftFloat, 0, ['1234.44', '1.4', ''], '#,##0');
  var Grid := TOpenVertical(TDBVerticalGrid.Create(FForm));
  Grid.Parent := FForm;
  Grid.LayoutStyle := vlsMultiRecord;
  TDBVerticalGrid(Grid).DataSource := FSource;
  FTable.First;
  Chk.AreEqual('1,234', Grid.GetDisplayText(2, 0));
  Chk.AreEqual('1234.44', Grid.GetValueText(2, 0));
  Chk.AreEqual('1.4', Grid.GetValueText(2, 1));
  { a format of the row over the one of the field: from the value, not from 1,234 }
  Grid.Rows[2].DisplayFormat := '0.00';
  Chk.AreEqual('1234.44', Grid.GetDisplayText(2, 0));
  Chk.AreEqual('1.40', Grid.GetDisplayText(2, 1));
  Chk.AreEqual('', Grid.GetDisplayText(2, 2));
  Chk.AreEqual(1, FTable.RecNo, 'where it was');

  var Folder := ExtractFilePath(ParamStr(0));
  Grid.ExportToCSV(Folder + 'cellvalues.csv');
  var Text := FileText('csv');
  Chk.IsTrue(Text.Contains('1234.44') and Text.Contains('1.4') and not Text.Contains('1.40'), Text);
end;

function TCellValueTests.PivotOf(const AValues: array of Variant; AAggregate: TPivotAggregate; ARunning: Boolean): string;
begin
  var Table := autofree TMemoryDataSet.Create(nil);
  Table.AddField('Name', ftWideString, 10);
  Table.AddField('Amount', ftLargeint);
  Table.Open;
  for var I := 0 to High(AValues) do
    Table.AppendRecord([if ARunning then 'n' + I.ToString else 'a', AValues[I]]);
  var Engine := autofree TPivotEngine.Create(nil);
  Engine.Source := TPivotDataSetSource.Create(Table);
  var Name := Engine.Fields.Add;
  Name.FieldName := 'Name';
  Name.Area := pvaRow;
  var Amount := Engine.Fields.Add;
  Amount.FieldName := 'Amount';
  Amount.Area := pvaValue;
  Amount.Aggregate := AAggregate;
  if ARunning then
    Amount.ShowAs := psRunningTotal;
  Engine.RebuildCube;
  Engine.RebuildLayout;
  var Value := Engine.GetDisplayValue(if ARunning then High(AValues) else 0, 0);
  Result := VarToStr(Value);
  { small ones stay what they were }
  if (Abs(Double(Value)) < 1E15) and not VarIsType(Value, varDouble) then
    Result := Result + ' of type ' + VarType(Value).ToString;
end;

procedure TCellValueTests.Pivot_LongWholes;
begin
  var Long: Int64 := 9007199254740993;
  Chk.AreEqual('9007199254740994', PivotOf([Long, 1], pvgSum));
  Chk.AreEqual('9007199254740995', PivotOf([Long, 1, 1], pvgSum));
  Chk.AreEqual('9007199254740993', PivotOf([Long, 1], pvgMax));
  Chk.AreEqual('-9007199254740993', PivotOf([-Long, 1], pvgMin));
  Chk.AreEqual('9007199254740993', PivotOf([Long, Long, Long], pvgAverage));
  Chk.AreEqual('4503599627370497', PivotOf([Long, 1], pvgAverage));
  Chk.AreEqual('9007199254740996', PivotOf([Long, 1, 2], pvgSum, True));
  Chk.AreEqual('9223372036854775', PivotOf([Int64(9223372036854775)], pvgSum));
  Chk.AreEqual('1234567890123456', PivotOf([Int64(1234567890123455), 1], pvgSum));
  Chk.AreEqual('3', PivotOf([1, 2], pvgSum));
  Chk.AreEqual('1.5', PivotOf([1, 2], pvgAverage));
  { more than an Int64 holds: about right, not a negative number }
  Chk.AreEqual(1.8E19, Double(StrToFloat(PivotOf([Int64(9000000000000000000), Int64(9000000000000000000)], pvgSum))), 1E5);
end;

procedure TCellValueTests.Pivot_FileGetsNumbers;
begin
  Open(ftFloat, 0, ['1234.4', '1.4'], '');
  var Pivot := TPivotGrid.Create(FForm);
  Pivot.Parent := FForm;
  Pivot.Engine.Source := TPivotDataSetSource.Create(FTable);
  var Id := Pivot.Engine.Fields.Add;
  Id.FieldName := 'Id';
  Id.Area := pvaRow;
  var Amount := Pivot.Engine.Fields.Add;
  Amount.FieldName := 'Value';
  Amount.Area := pvaValue;
  Amount.DisplayFormat := '#,##0';
  Pivot.Engine.RebuildCube;
  Pivot.Engine.RebuildLayout;
  var Folder := ExtractFilePath(ParamStr(0));
  Pivot.ExportToXlsx(Folder + 'cellvalues.xlsx');
  var Text := FileText('xlsx');
  Chk.IsTrue(Text.Contains('<v>1234.4</v>') and Text.Contains('<v>1235.8</v>'), Text);
  Pivot.ExportToHtml(Folder + 'cellvalues.html');
  Text := FileText('html');
  Chk.IsTrue(Text.Contains('1,234') and not Text.Contains('1234.4'), Text);
end;

initialization
  RegisterTest(TCellValueTests);
end.
