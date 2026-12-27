/// <summary>A number typed in a cell of a <c>TDBTreeList</c>: the digits typed are the digits of the field.</summary>
unit TreeCellTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Decimals,
  Data.DB,
  Data.MemoryDataSet,
  Vcl.Grid,
  Vcl.TreeList,
  Vcl.DBGrids,
  Vcl.WinForms,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TTreeCellTests = class(TTestCase)
  published
    procedure Number_KeepsItsDigits;
  end;

implementation

type
  TOpenTree = class(TDBTreeList);

procedure TTreeCellTests.Number_KeepsItsDigits;
begin
  var Table := TMemoryDataSet.Create(nil);
  var Source := TDataSource.Create(nil);
  var Form := TForm.Create(nil);
  try
    Table.AddField('Id', ftInteger);
    Table.AddField('Parent', ftInteger);
    Table.AddField('Amount', ftFMTBcd, 4);
    Table.AddField('Weight', ftFloat);
    Table.Open;
    Table.AppendRecord([1, Null, 5, 5]);
    Source.DataSet := Table;

    var Tree := TOpenTree(TDBTreeList.Create(Form));
    Tree.Parent := Form;
    Tree.KeyField := 'Id';
    Tree.ParentField := 'Parent';
    Tree.DataSource := Source;
    Tree.DbOptions := Tree.DbOptions + [dtEditing];
    var Column := -1;
    var WeightColumn := -1;
    for var I := 0 to Tree.Columns.Count - 1 do
    begin
      if SameText(Tree.Columns[I].DataField, 'Amount') then
        Column := I;
      if SameText(Tree.Columns[I].DataField, 'Weight') then
        WeightColumn := I;
    end;
    Tree.Columns[Column].ColumnType := ctNumber;
    Tree.Columns[WeightColumn].ColumnType := ctNumber;

    Tree.WriteCell(Tree.VisibleNode(0), Column, '12345678901234567890.1234');
    Chk.AreEqual('12345678901234567890.1234', Table.FieldByName('Amount').AsDecimal.ToString);
    Tree.WriteCell(Tree.VisibleNode(0), WeightColumn, '0.1');
    Chk.AreEqual('0.1', Table.FieldByName('Weight').AsDecimal.ToString);
    { a number of 20 digits is none a Double holds: told, and the value stays }
    Chk.WillRaise(procedure begin Tree.WriteCell(Tree.VisibleNode(0), WeightColumn, '12345678901234567890.1234'); end, Exception);
    Chk.AreEqual('0.1', Table.FieldByName('Weight').AsDecimal.ToString);
    Tree.WriteCell(Tree.VisibleNode(0), Column, '');
    Chk.IsTrue(Table.FieldByName('Amount').IsNull);
  finally
    Form.Free;
    Source.Free;
    Table.Free;
  end;
end;

initialization
  RegisterTest(TTreeCellTests);
end.
