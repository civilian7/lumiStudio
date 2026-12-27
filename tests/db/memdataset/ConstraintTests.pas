/// <summary>CustomConstraint of a field and Constraints of a data set.</summary>
unit ConstraintTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  Data.MemoryDataSet,
  Data.JsonDataSet,
  Data.Sql.Components;
{$ENDREGION}

type
  TConstraintTests = class(TTestCase)
  private
    FRows: TMemoryDataSet;
    { the message of the error, or '' }
    function Told(const AWork: TProc): string;
    procedure Demand(const AField, AExpression: string; const AMessage: string = '');
    { what putting AValue into the field says }
    function Put(const AField: string; const AValue: Variant): string;
    function Has(const APart, AText: string): Boolean;
    procedure RoundUp(Sender: TField);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Field_AskedWhenAValueIsPut;
    procedure Field_RefusedValueIsTakenBack;
    procedure Field_AnyNameIsItsValue;
    procedure Field_MayNameAnother_AndIsAskedAtPost;
    procedure Field_NullIsNotRefused;
    procedure Field_NotOverNullIsNotRefused;
    procedure Field_DefaultMessageNamesIt;
    procedure Field_OnValidateMayMendIt;
    procedure Field_EveryType;
    procedure Operators_BothWays;
    procedure Unreadable_IsAnError;
    procedure WrongType_IsAnError;
    procedure Row_AskedAtPost;
    procedure Row_UnknownNameIsAnError;
    procedure Row_CollectionIsKept;
    procedure Defaults_AreAskedAtPost;
    procedure LoadedRows_AreNotAsked;
    procedure Imported_IsNotAsked;
    procedure Json_Asks;
    procedure Query_AsksBeforeItSends;
  end;

implementation

procedure TConstraintTests.SetUp;
begin
  FRows := TMemoryDataSet.Create(nil);
  FRows.AddField('id', ftInteger);
  FRows.AddField('quantity', ftInteger);
  FRows.AddField('price', ftCurrency);
  FRows.AddField('name', ftWideString, 20);
  FRows.AddField('first', ftDate);
  FRows.AddField('last', ftDate);
  FRows.AddField('paid', ftBoolean);
  FRows.AddField('rate', ftFloat);
  FRows.AddField('exact', ftFMTBcd, 4);
  FRows.AddField('note', ftWideMemo);
  FRows.AddField('picture', ftBlob);
  FRows.Open;
  FRows.AppendRecord([1, 10, 5, 'one']);
end;

procedure TConstraintTests.TearDown;
begin
  FreeAndNil(FRows);
end;

function TConstraintTests.Told(const AWork: TProc): string;
begin
  Result := '';
  try
    AWork();
  except
    on E: EDatabaseError do
      Result := E.Message;
  end;
end;

procedure TConstraintTests.Demand(const AField, AExpression, AMessage: string);
begin
  FRows.FieldByName(AField).CustomConstraint := AExpression;
  FRows.FieldByName(AField).ConstraintErrorMessage := AMessage;
end;

function TConstraintTests.Put(const AField: string; const AValue: Variant): string;
begin
  if not (FRows.State in [dsEdit, dsInsert]) then
    FRows.Edit;
  Result := Told(procedure begin FRows.FieldByName(AField).Value := AValue end);
end;

function TConstraintTests.Has(const APart, AText: string): Boolean;
begin
  Result := Pos(APart, AText) > 0;
end;

procedure TConstraintTests.RoundUp(Sender: TField);
begin
  if Sender.AsInteger < 1 then
    Sender.AsInteger := 1;
end;

procedure TConstraintTests.Field_AskedWhenAValueIsPut;
begin
  Demand('quantity', 'x > 0 and x < 100', '1 to 99');
  Chk.AreEqual('1 to 99', Put('quantity', 0));
  Chk.AreEqual('1 to 99', Put('quantity', 100));
  Chk.AreEqual('', Put('quantity', 99));
  FRows.Post;
  Chk.AreEqual(99, FRows.FieldByName('quantity').AsInteger);
end;

procedure TConstraintTests.Field_RefusedValueIsTakenBack;
begin
  Demand('quantity', 'quantity > 0');
  Put('quantity', 7);
  Put('quantity', -1);
  Chk.IsTrue(FRows.State = dsEdit, 'still edited');
  Chk.AreEqual(7, FRows.FieldByName('quantity').AsInteger);
  FRows.Post;
  Chk.AreEqual(7, FRows.FieldByName('quantity').AsInteger);
end;

procedure TConstraintTests.Field_AnyNameIsItsValue;
begin
  Demand('quantity', 'value between 1 and 9 or VALUE = 20', 'no');
  Chk.AreEqual('', Put('quantity', 9));
  Chk.AreEqual('', Put('quantity', 20));
  Chk.AreEqual('no', Put('quantity', 10));

  Demand('quantity', 'x > 0 and y < 5');
  Chk.IsTrue(Has('"y"', Put('quantity', 3)), 'two names');
  // a field named wrong is not taken for the value
  Demand('quantity', 'quantity < pricee');
  Chk.IsTrue(Has('"pricee"', Put('quantity', 3)), 'a slip');
end;

procedure TConstraintTests.Field_MayNameAnother_AndIsAskedAtPost;
begin
  Demand('last', 'last >= first', 'ends before it begins');
  Chk.AreEqual('', Put('last', EncodeDate(2026, 12, 1)), 'first is not known yet');
  Chk.AreEqual('', Put('first', EncodeDate(2026, 12, 20)));
  Chk.AreEqual('ends before it begins', Told(procedure begin FRows.Post end));
  Chk.IsTrue(FRows.State = dsEdit);
  Chk.AreEqual('', Put('last', EncodeDate(2026, 12, 20)));
  FRows.Post;
end;

procedure TConstraintTests.Field_NullIsNotRefused;
begin
  Demand('quantity', 'x > 0');
  Chk.AreEqual('', Put('quantity', Null));
  FRows.Post;
  Demand('quantity', 'x is not null', 'give one');
  FRows.Edit;
  Chk.AreEqual('give one', Told(procedure begin FRows.Post end));
end;

procedure TConstraintTests.Field_NotOverNullIsNotRefused;
begin
  // as CHECK in SQL: not known is not refused, whichever way it is written
  for var Expression in ['not (x > 5)', 'x in (1, 2)', 'x not in (1, 2)', 'not (x between 1 and 3)', 'x > 5 and x < 3',
    'not (x > 5 or x < 3)', 'not not (x = 1)'] do
  begin
    Demand('quantity', Expression);
    Chk.AreEqual('', Put('quantity', Null), Expression);
  end;

  Demand('name', 'not (x like ''a%'')', 'no');
  Chk.AreEqual('', Put('name', Null));
  Chk.AreEqual('no', Put('name', 'abc'));
end;

procedure TConstraintTests.Field_DefaultMessageNamesIt;
begin
  FRows.FieldByName('quantity').DisplayLabel := '수량';
  Demand('quantity', 'x > 0');
  var Message := Put('quantity', 0);
  Chk.IsTrue(Has('수량', Message) and Has('x > 0', Message), Message);
end;

procedure TConstraintTests.Field_OnValidateMayMendIt;
begin
  Demand('quantity', 'x > 0', 'no');
  FRows.FieldByName('quantity').OnValidate := RoundUp;
  Chk.AreEqual('', Put('quantity', -5));
  Chk.AreEqual(1, FRows.FieldByName('quantity').AsInteger);
end;

procedure TConstraintTests.Field_EveryType;

  procedure Ask(const AField, AExpression: string; const AGood, ABad: Variant);
  begin
    Demand(AField, AExpression, 'no');
    Chk.AreEqual('', Put(AField, AGood), AExpression + ' good');
    Chk.AreEqual('no', Put(AField, ABad), AExpression + ' bad');
    Demand(AField, '');
  end;

begin
  var Largest: Currency := StrToCurr('900000000000000.0001');
  var Over: Currency := StrToCurr('900000000000000.0002');
  Ask('price', 'x <= 900000000000000.0001', Largest, Over);
  Ask('price', 'x = 0.1 + 0.2', 0.3, 0.31);
  Ask('name', 'x in (''Kim'', ''Lee'')', 'Lee', 'lee');
  Ask('name', 'length(x) > 2', 'abc', 'ab');
  Ask('name', 'x <> ''a*''', 'ab', 'a*');
  Ask('first', 'x >= ''2026-12-27''', EncodeDate(2026, 12, 27), EncodeDate(2026, 12, 26));
  Ask('first', 'year(x) = 2026', EncodeDate(2026, 1, 1), EncodeDate(2025, 1, 1));
  Ask('first', 'x < NOW', EncodeDate(2000, 1, 1), EncodeDate(2999, 1, 1));
  Ask('paid', 'x = 1', True, False);
  Ask('paid', 'x <> true', False, True);
  Ask('rate', 'x < 0.5', 0.49, 0.5);
  Ask('exact', 'x > 12345678901234.5677', '12345678901234.5678', '12345678901234.5677');
  Ask('note', 'x like ''%ok%''', 'it is ok', 'it is not');

  Demand('picture', 'x is null', 'no');
  Chk.AreEqual('no', Told(procedure begin FRows.FieldByName('picture').AsBytes := [1] end));
end;

procedure TConstraintTests.Operators_BothWays;
begin
  // each comparison holds or not; written with NOT it is the other way round
  for var Known in ['5 =', '4 <>', '6 <', '5 <=', '6 <=', '4 >', '5 >=', '4 >='] do
  begin
    var Parts := Known.Split([' ']);
    Demand('quantity', 'x ' + Parts[1] + ' ' + Parts[0], 'no');
    Chk.AreEqual('', Put('quantity', 5), Known);
    Demand('quantity', 'not (x ' + Parts[1] + ' ' + Parts[0] + ')', 'no');
    Chk.AreEqual('no', Put('quantity', 5), 'not ' + Known);
  end;

  Demand('quantity', 'x < price', 'no');
  Put('price', 5);
  Chk.AreEqual('no', Put('quantity', 5));
  Chk.AreEqual('', Put('quantity', 4));
end;

procedure TConstraintTests.Unreadable_IsAnError;
begin
  for var Expression in ['x >', 'x > 0 and', 'x + 1', 'x > 0 garbage', 'x ~ 3', 'nofunction(x) = 1', 'exists (select 1)'] do
  begin
    Demand('quantity', Expression, 'the message of the rule');
    var Message := Put('quantity', 3);
    Chk.IsTrue(Has('quantity', Message) and Has(Expression, Message), Expression + ': ' + Message);
    FRows.Cancel;
    // the field nobody touched too
    FRows.Edit;
    FRows.FieldByName('id').AsInteger := 1;
    Chk.IsTrue(Has(Expression, Told(procedure begin FRows.Post end)), 'at Post: ' + Expression);
    FRows.Cancel;
  end;
end;

procedure TConstraintTests.WrongType_IsAnError;
begin
  Demand('quantity', 'x > ''abc''');
  Chk.IsTrue(Has('abc', Put('quantity', 3)), 'not a number');
  Demand('quantity', '');
  Demand('name', 'x > 3');
  Chk.IsTrue(Put('name', '5') <> '', 'letters and a number');
end;

procedure TConstraintTests.Row_AskedAtPost;
begin
  var Rule := FRows.Constraints.Add;
  Rule.CustomConstraint := 'price * quantity <= 100';
  Rule.ErrorMessage := 'too much';
  Chk.AreEqual('', Put('quantity', 1000), 'the field is free');
  Chk.AreEqual('too much', Told(procedure begin FRows.Post end));
  Chk.IsTrue(FRows.State = dsEdit);
  Put('quantity', 20);
  FRows.Post;
  FRows.Append;
  Chk.AreEqual('', Told(procedure begin FRows.Post end), 'nothing known yet');
  Rule.ErrorMessage := '';
  Put('quantity', 1000);
  Put('price', 1);
  Chk.IsTrue(Has(Rule.CustomConstraint, Told(procedure begin FRows.Post end)), 'its own words');
end;

procedure TConstraintTests.Row_UnknownNameIsAnError;
begin
  FRows.Constraints.Add.CustomConstraint := 'x > 0';
  FRows.Edit;
  Chk.IsTrue(Has('"x"', Told(procedure begin FRows.Post end)));
end;

procedure TConstraintTests.Row_CollectionIsKept;
begin
  var Rule := FRows.Constraints.Add;
  Rule.CustomConstraint := 'quantity > 0';
  Rule.ErrorMessage := 'no';
  Rule.ImportedConstraint := 'a';
  Rule.FromDictionary := True;
  Chk.IsTrue(FRows.Constraints[0] = Rule, 'the item');
  Chk.AreEqual('quantity > 0', Rule.DisplayName);
  Chk.IsTrue(Rule.GetNamePath <> '');

  var Other := autofree TMemoryDataSet.Create(nil);
  Other.Constraints := FRows.Constraints;
  Chk.AreEqual(1, Other.Constraints.Count);
  Chk.AreEqual('quantity > 0,no,a', Other.Constraints[0].CustomConstraint + ',' + Other.Constraints[0].ErrorMessage + ',' +
    Other.Constraints[0].ImportedConstraint);
  Chk.IsTrue(Other.Constraints[0].FromDictionary);

  // the form file
  var Stream := autofree TMemoryStream.Create;
  Stream.WriteComponent(Other);
  Stream.Position := 0;
  var Read := autofree TMemoryDataSet.Create(nil);
  Stream.ReadComponent(Read);
  Chk.AreEqual(1, Read.Constraints.Count, 'read back');
  Chk.AreEqual('no', Read.Constraints[0].ErrorMessage);
end;

procedure TConstraintTests.Defaults_AreAskedAtPost;
begin
  Demand('quantity', 'x > 0', 'no');
  FRows.FieldByName('quantity').DefaultExpression := '0';
  FRows.Append;
  Chk.AreEqual(0, FRows.FieldByName('quantity').AsInteger, 'the row is there');
  Chk.AreEqual('no', Told(procedure begin FRows.Post end));
end;

procedure TConstraintTests.LoadedRows_AreNotAsked;
begin
  Demand('quantity', 'x > 0', 'no');
  FRows.Constraints.Add.CustomConstraint := 'price > 0';
  FRows.AppendRow([2, -1, -1, '', Null, Null, Null, Null, Null, Null, Null]);
  Chk.AreEqual(2, FRows.RecordCount);
  FRows.Last;
  FRows.Edit;
  FRows.FieldByName('name').AsString := 'x';
  Chk.AreEqual('no', Told(procedure begin FRows.Post end), 'once it is changed');
end;

procedure TConstraintTests.Imported_IsNotAsked;
begin
  var Quantity := FRows.FieldByName('quantity');
  Chk.IsFalse(Quantity.HasConstraints);
  Quantity.ImportedConstraint := 'quantity > (SELECT MIN(low) FROM limits)';
  FRows.Constraints.Add.ImportedConstraint := 'something(quantity)';
  Chk.IsTrue(Quantity.HasConstraints);
  Chk.AreEqual('', Put('quantity', 3));
  FRows.Post;
end;

procedure TConstraintTests.Json_Asks;
begin
  var Json := autofree TJsonDataSet.Create(nil);
  Json.AttachJson('[{"id":1,"name":"Kim"}]');
  Json.Open;
  Json.FieldByName('id').CustomConstraint := 'x < 10';
  Json.FieldByName('id').ConstraintErrorMessage := 'no';
  Json.Constraints.Add.CustomConstraint := 'id <> 5 or name is not null';
  Json.Constraints[0].ErrorMessage := 'row';
  Json.Edit;
  Chk.AreEqual('no', Told(procedure begin Json.FieldByName('id').AsInteger := 10 end));
  Chk.AreEqual(1, Json.FieldByName('id').AsInteger);
  Json.FieldByName('id').AsInteger := 5;
  Json.FieldByName('name').Clear;
  Chk.AreEqual('row', Told(procedure begin Json.Post end));
  Json.FieldByName('name').AsString := 'Lee';
  Json.Post;
  Chk.AreEqual(5, Json.FieldByName('id').AsInteger);
end;

procedure TConstraintTests.Query_AsksBeforeItSends;
begin
  var Database := autofree TDatabase.Create(nil);
  Database.Driver := dbSQLite;
  Database.DatabaseName := ':memory:';
  Database.Pooling.Enabled := False;
  var Query := autofree TQuery.Create(nil);
  Query.Database := Database;
  Query.SQL.Text := 'CREATE TABLE item(id INTEGER PRIMARY KEY, price DECIMAL(12,2))';
  Query.ExecSQL;
  Query.SQL.Text := 'SELECT * FROM item';
  Query.TableName := 'item';
  Query.KeyFields := 'id';
  Query.Open;
  Query.Constraints.Add.CustomConstraint := 'price > 0';
  Query.Append;
  Query.FieldByName('price').AsInteger := -1;
  Chk.IsTrue(Told(procedure begin Query.Post end) <> '');
  Query.Cancel;
  Query.Refresh;
  Chk.AreEqual(0, Query.RecordCount, 'nothing was sent');
end;

initialization
  RegisterTest(TConstraintTests);

end.
