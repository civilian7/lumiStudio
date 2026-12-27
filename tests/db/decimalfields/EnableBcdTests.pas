/// <summary><c>TDatabase.EnableBCD</c>: which columns become a <c>TFMTBCDField</c>, and what saving one keeps.</summary>
unit EnableBcdTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Decimals,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  Data.Sql.Components;
{$ENDREGION}

type
  TEnableBcdTests = class(TTestCase)
  private
    FDatabase: TDatabase;
    FQuery: TQuery;
    function ClassesOf(const AColumns: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Off_ByDefault;
    procedure On_LongAndUnknownColumns;
    procedure FieldMadeBefore_KeepsItsClass;
    procedure EditsAndSaves;
    procedure FindsAndSorts;
    procedure ReadingLoses_IsTold;
    procedure ReadingLoses_OnlyWhenTurnedOn;
    procedure ReadingLoses_ByAFieldOfFourDecimals;
    procedure Quotients_AreNoLoss;
  end;

implementation

procedure TEnableBcdTests.SetUp;
begin
  FDatabase := TDatabase.Create(nil);
  FDatabase.Driver := dbSQLite;
  FDatabase.DatabaseName := ':memory:';
  FDatabase.Pooling.Enabled := False;
  FDatabase.Connected := True;
  FDatabase.Connection.Execute('CREATE TABLE pay (id INTEGER PRIMARY KEY, big NUMERIC(25,2), small DECIMAL(15,2), ' +
    'loose NUMERIC, weight REAL, days BIGINT, rate NUMERIC(10,6))');
  FDatabase.Connection.Execute('INSERT INTO pay VALUES (1, 1234567890123456789, 12.34, 0.5, 0.1, 3, 1.234567), ' +
    '(2, 1234567890123456788, 1, 2, 3, 4, 5)');

  FQuery := TQuery.Create(nil);
  FQuery.Database := FDatabase;
  FQuery.TableName := 'pay';
  FQuery.KeyFields := 'id';
end;

procedure TEnableBcdTests.TearDown;
begin
  FreeAndNil(FQuery);
  FreeAndNil(FDatabase);
end;

function TEnableBcdTests.ClassesOf(const AColumns: string): string;
begin
  FQuery.Close;
  FQuery.SQL.Text := 'SELECT ' + AColumns + ' FROM pay';
  FQuery.Open;
  Result := '';
  for var I := 0 to FQuery.Fields.Count - 1 do
    Result := Result + (if I > 0 then ' ' else '') + FQuery.Fields[I].ClassName;
end;

procedure TEnableBcdTests.Off_ByDefault;
begin
  Chk.IsFalse(FDatabase.EnableBCD);
  Chk.AreEqual('TFloatField TFloatField TFloatField TFloatField TLargeintField', ClassesOf('big, small, loose, weight, days'));
end;

procedure TEnableBcdTests.On_LongAndUnknownColumns;
begin
  FDatabase.EnableBCD := True;
  Chk.AreEqual('TFMTBCDField TFloatField TFMTBCDField TFloatField TLargeintField', ClassesOf('big, small, loose, weight, days'));
  var Big := FQuery.FieldByName('big') as TFMTBCDField;
  Chk.AreEqual('1234567890123456789', Big.AsDecimal.ToString);
  Chk.AreEqual(25, Big.Precision);
  Chk.AreEqual(2, Big.Size);
  { the definitions tell the same: the designer lists the fields from them }
  Chk.AreEqual(ftFMTBcd, FQuery.FieldDefs.Find('big').DataType);
  Chk.AreEqual(25, FQuery.FieldDefs.Find('big').Precision);
end;

procedure TEnableBcdTests.FieldMadeBefore_KeepsItsClass;
begin
  FDatabase.EnableBCD := True;
  var Loose := TFloatField.Create(FQuery);
  Loose.FieldName := 'loose';
  Loose.DataSet := FQuery;
  FQuery.SQL.Text := 'SELECT id, loose FROM pay';
  FQuery.Open;
  Chk.IsTrue(FQuery.FieldByName('loose') = Loose);
  Chk.AreEqual('0.5', Loose.AsDecimal.ToString);
end;

procedure TEnableBcdTests.EditsAndSaves;
begin
  FDatabase.EnableBCD := True;
  FDatabase.RaiseOnDecimalLoss := True;
  FQuery.SQL.Text := 'SELECT id, big FROM pay ORDER BY id';
  FQuery.Open;
  FQuery.Edit;
  FQuery['big'] := FQuery['big'] + 1;
  FQuery.Post;
  FQuery.Close;
  FQuery.Open;
  Chk.AreEqual('1234567890123456790', FQuery.FieldByName('big').AsDecimal.ToString);
end;

procedure TEnableBcdTests.FindsAndSorts;
begin
  FDatabase.EnableBCD := True;
  FQuery.SQL.Text := 'SELECT id, big FROM pay ORDER BY id';
  FQuery.Open;
  Chk.IsTrue(FQuery.Locate('big', '1234567890123456788', []), 'found by its last digit');
  Chk.AreEqual(2, FQuery.FieldByName('id').AsInteger);
  FQuery.IndexFieldNames := 'big';
  FQuery.First;
  Chk.AreEqual(2, FQuery.FieldByName('id').AsInteger, 'sorted by its last digit');
end;

procedure TEnableBcdTests.ReadingLoses_IsTold;
begin
  FDatabase.RaiseOnDecimalLoss := True;
  FQuery.SQL.Text := 'SELECT id, big FROM pay';
  var Told := '';
  try
    FQuery.Open;
  except
    on E: EDecimalLoss do
      Told := E.Message;
  end;
  Chk.Contains(Told, 'big');
  Chk.Contains(Told, '1234567890123456789');
  Chk.Contains(Told, 'TFloatField');
  Chk.Contains(Told, 'EnableBCD');
  Chk.IsFalse(FQuery.Active);

  { and the way it names is one }
  FDatabase.EnableBCD := True;
  FQuery.Open;
  Chk.AreEqual('1234567890123456789', FQuery.FieldByName('big').AsDecimal.ToString);
end;

procedure TEnableBcdTests.ReadingLoses_OnlyWhenTurnedOn;
begin
  FQuery.SQL.Text := 'SELECT id, big FROM pay';
  FQuery.Open;
  Chk.IsTrue(FQuery.Active);
end;

procedure TEnableBcdTests.ReadingLoses_ByAFieldOfFourDecimals;
begin
  FDatabase.RaiseOnDecimalLoss := True;
  var Rate := TBCDField.Create(FQuery);
  Rate.FieldName := 'rate';
  Rate.DataSet := FQuery;
  FQuery.SQL.Text := 'SELECT id, rate FROM pay';
  Chk.WillRaise(procedure begin FQuery.Open; end, EDecimalLoss, '1.234567 in a TBCDField');
end;

procedure TEnableBcdTests.Quotients_AreNoLoss;
begin
  FDatabase.RaiseOnDecimalLoss := True;
  FDatabase.Connection.Execute('UPDATE pay SET loose = 1.0 / 3');
  FQuery.SQL.Text := 'SELECT id, loose, 1.0 / 3 AS third, weight / 3 AS part FROM pay';
  FQuery.Open;
  Chk.IsTrue(FQuery.Active);
end;

initialization
  RegisterTest(TEnableBcdTests);
end.
