/// <summary>A decimal field whose <c>Size</c> is 0 because nobody knows the decimals of its column (<c>sum(amount)</c>, a
///   <c>NUMBER</c> of Oracle): 0 is not "no decimals", and none is lost.</summary>
unit UnknownDecimalsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Decimals,
  Data.DB,
  Data.FmtBcd,
  Data.MemoryDataSet,
  Data.Sql.Components,
  Data.Excel.XLReport.Engine,
  Vcl.Grid,
  Vcl.DBGrids,
  Vcl.DbNumberEdit,
  Vcl.WinForms,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TUnknownDecimalsTests = class(TTestCase)
  private
    FTable: TMemoryDataSet;
    function Amount: TField;
    procedure Holds(ATable: TDataSet; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Texts;
    procedure EveryWayOfSetting;
    procedure Copies;
    procedure FilesAndDelta;
    procedure Excel;
    procedure NumberEdit_TakesDecimals;
    procedure NumberEdit_KnownDecimals;
    procedure Grid_KeepsWhatIsTyped;
    procedure VerticalGrid_KeepsWhatIsTyped;
    procedure Query_FieldOfAForm;
  end;

implementation

const
  LongNumber = '12345678901234567890.123456789';

procedure TUnknownDecimalsTests.SetUp;
begin
  FTable := TMemoryDataSet.Create(nil);
  FTable.AddField('Id', ftInteger);
  FTable.AddField('Amount', ftFMTBcd, 0);
  FTable.Open;
  FTable.Append;
  FTable.FieldByName('Id').AsInteger := 1;
  Amount.AsDecimal := TDecimal.Parse(LongNumber);
  FTable.Post;
end;

procedure TUnknownDecimalsTests.TearDown;
begin
  FreeAndNil(FTable);
end;

function TUnknownDecimalsTests.Amount: TField;
begin
  Result := FTable.FieldByName('Amount');
end;

procedure TUnknownDecimalsTests.Holds(ATable: TDataSet; const AWhat: string);
begin
  ATable.Open;
  ATable.First;
  Chk.AreEqual(LongNumber, ATable.FieldByName('Amount').AsDecimal.ToString, AWhat);
end;

procedure TUnknownDecimalsTests.Texts;
begin
  { -1 and 16 are what the servers' drivers say of such a column }
  for var Digits in TArray<Integer>.Create(-1, 0, 16, 42) do
  begin
    (Amount as TFMTBCDField).Precision := Digits;
    Chk.AreEqual(0, Amount.Size);
    Chk.AreEqual(-1, Amount.DecimalLimit, 'not known');
    Chk.AreEqual(LongNumber, Amount.AsString);
    Chk.AreEqual(LongNumber, Amount.DisplayText);
    Chk.AreEqual(LongNumber, Amount.Text);
    Chk.AreEqual(LongNumber, VarToStr(Amount.Value));
  end;
end;

procedure TUnknownDecimalsTests.EveryWayOfSetting;

  procedure Sets(const AExpected, AWhat: string; const AWay: TProc);
  begin
    FTable.Edit;
    AWay();
    FTable.Post;
    Chk.AreEqual(AExpected, Amount.AsDecimal.ToString, AWhat);
  end;

begin
  for var Checked in TArray<Boolean>.Create(False, True) do
  begin
    FTable.RaiseOnDecimalLoss := Checked;
    Sets('0.123456789', 'AsString', procedure begin Amount.AsString := '0.123456789'; end);
    Sets('1.2345', 'AsCurrency', procedure begin Amount.AsCurrency := 1.2345; end);
    Sets('0.375', 'AsFloat', procedure begin Amount.AsFloat := 0.375; end);
    Sets('2.5', 'Value', procedure begin Amount.Value := 2.5; end);
    Sets(LongNumber, 'AsBCD', procedure begin Amount.AsBCD := StrToBCD(LongNumber, TFormatSettings.Invariant); end);
    Sets('0.5', 'Text', procedure begin Amount.Text := '0.5'; end);
  end;
end;

procedure TUnknownDecimalsTests.Copies;
begin
  var Copied := TMemoryDataSet.Create(nil);
  try
    Copied.LoadFromDataSet(FTable);
    Holds(Copied, 'LoadFromDataSet');

    { made of the field definitions, then filled field by field }
    Copied.Close;
    Copied.FieldDefs.Assign(FTable.FieldDefs);
    Copied.CreateDataSet;
    Copied.Open;
    Copied.Append;
    Copied.FieldByName('Amount').Assign(Amount);
    Copied.Post;
    Holds(Copied, 'FieldDefs and Assign');
  finally
    Copied.Free;
  end;
end;

procedure TUnknownDecimalsTests.FilesAndDelta;
begin
  var Copied := TMemoryDataSet.Create(nil);
  var Stream := TMemoryStream.Create;
  try
    for var I := 1 to 4 do
    begin
      Stream.Clear;
      case I of
        1: FTable.SaveToStream(Stream);
        2: FTable.SaveToXMLStream(Stream);
        3: FTable.SaveToJSONStream(Stream);
        4: FTable.SaveToCSVStream(Stream);
      end;
      Stream.Position := 0;
      Copied.Close;
      { a CSV has no types: into the fields that are there }
      case I of
        1: Copied.LoadFromStream(Stream);
        2: Copied.LoadFromXMLStream(Stream);
        3: Copied.LoadFromJSONStream(Stream);
        4: Copied.LoadFromCSVStream(Stream);
      end;
      Holds(Copied, 'file ' + I.ToString);
    end;

    { the changes alone }
    Copied.Close;
    Copied.LoadFromJSONText(FTable.DeltaToJSON);
    Holds(Copied, 'DeltaToJSON');
  finally
    Stream.Free;
    Copied.Free;
  end;
end;

procedure TUnknownDecimalsTests.Excel;
begin
  Chk.AreEqual(LongNumber, XLFieldValue(Amount).Str);
end;

procedure TUnknownDecimalsTests.NumberEdit_TakesDecimals;
begin
  var Form := TForm.Create(nil);
  try
    var Source := TDataSource.Create(Form);
    Source.DataSet := FTable;
    var Edit := TDBNumberEdit.Create(Form);
    Edit.Parent := Form;
    Edit.ThousandSeparator := False;
    Edit.DataSource := Source;
    Edit.DataField := 'Amount';
    Chk.AreEqual(LongNumber, Edit.Text);
    Chk.AreEqual(LongNumber, Edit.Value.ToString);

    Form.Show;
    Edit.SetFocus;
    Edit.SelectAll;
    Edit.InsertText('0.125');
    Chk.AreEqual('0.125', Edit.Text);
    FTable.Post;
    Chk.AreEqual('0.125', Amount.AsDecimal.ToString);
  finally
    Form.Free;
  end;
end;

{ the database said that the column has none }
procedure TUnknownDecimalsTests.NumberEdit_KnownDecimals;
begin
  var Form := TForm.Create(nil);
  try
    var Source := TDataSource.Create(Form);
    Source.DataSet := FTable;
    Amount.ColumnDecimals := 0;
    var Edit := TDBNumberEdit.Create(Form);
    Edit.Parent := Form;
    Edit.DataSource := Source;
    Edit.DataField := 'Amount';
    FTable.Edit;
    Edit.Value := TDecimal.Parse('7.5');
    Chk.AreEqual('8', Edit.Text);
    Amount.ColumnDecimals := 2;
    Edit.Value := TDecimal.Parse('7.5');
    Chk.AreEqual('7.50', Edit.Text);
    FTable.Cancel;
  finally
    Form.Free;
  end;
end;

procedure TUnknownDecimalsTests.Grid_KeepsWhatIsTyped;
begin
  var Form := TForm.Create(nil);
  try
    var Source := TDataSource.Create(Form);
    Source.DataSet := FTable;
    var Grid := TDBGrid.Create(Form);
    Grid.Parent := Form;
    Grid.DataSource := Source;
    Chk.AreEqual(LongNumber, Grid.Cells[1, 0]);

    Grid.Cells[1, 0] := '98765432109876543210.987654321';
    if FTable.State in dsEditModes then
      FTable.Post;
    Chk.AreEqual('98765432109876543210.987654321', Amount.AsDecimal.ToString);
    Grid.Cells[1, 0] := '';
    Chk.IsTrue(Amount.IsNull);
  finally
    Form.Free;
  end;
end;

type
  TOpenVerticalGrid = class(TDBVerticalGrid);

procedure TUnknownDecimalsTests.VerticalGrid_KeepsWhatIsTyped;
begin
  var Form := TForm.Create(nil);
  try
    var Source := TDataSource.Create(Form);
    Source.DataSet := FTable;
    var Grid := TOpenVerticalGrid(TDBVerticalGrid.Create(Form));
    Grid.Parent := Form;
    Grid.DataSource := Source;
    Grid.SetCellText(1, 0, '98765432109876543210.987654321');
    if FTable.State in dsEditModes then
      FTable.Post;
    Chk.AreEqual('98765432109876543210.987654321', Amount.AsDecimal.ToString);
  finally
    Form.Free;
  end;
end;

{ sum() of a query, its field kept in a form file: Size 0 is written and read back, and a value is stored whole }
procedure TUnknownDecimalsTests.Query_FieldOfAForm;
begin
  var Database := TDatabase.Create(nil);
  var Query := TQuery.Create(nil);
  var Stream := TMemoryStream.Create;
  try
    Database.Driver := dbSQLite;
    Database.DatabaseName := ':memory:';
    Database.Pooling.Enabled := False;
    Database.EnableBCD := True;
    Database.RaiseOnDecimalLoss := True;
    Database.Connected := True;
    Database.Connection.Execute('CREATE TABLE pay (id INTEGER PRIMARY KEY, loose NUMERIC)');
    Database.Connection.Execute('INSERT INTO pay VALUES (1, 0.123456789)');
    Query.Database := Database;
    Query.TableName := 'pay';
    Query.KeyFields := 'id';
    Query.SQL.Text := 'SELECT id, loose FROM pay';
    Query.Open;
    var Made := Query.FieldByName('loose') as TFMTBCDField;
    Chk.AreEqual(0, Made.Size);
    Chk.AreEqual(-1, Made.DecimalLimit);

    Stream.WriteComponent(Made);
    Query.Close;
    Stream.Position := 0;
    var Kept := TFMTBCDField.Create(Query);
    Stream.ReadComponent(Kept);
    Chk.AreEqual(0, Kept.Size, 'read back');
    Kept.FieldName := 'loose';
    Kept.DataSet := Query;
    Query.Open;
    Chk.AreEqual('0.123456789', Kept.AsDecimal.ToString);
    Query.Close;
    Query.SQL.Text := 'SELECT 1 AS id, sum(loose) AS loose FROM pay';
    Query.Open;
    Chk.AreEqual('0.123456789', Kept.AsDecimal.ToString, 'sum');
    Chk.AreEqual('0.123456789', Kept.DisplayText);
    Query.Edit;
    Kept.AsString := '2.718281828';
    Query.Post;
    Chk.AreEqual('2.718281828', Kept.AsDecimal.ToString);
  finally
    Stream.Free;
    Query.Free;
    Database.Free;
  end;
end;

initialization
  RegisterTest(TUnknownDecimalsTests);
end.
