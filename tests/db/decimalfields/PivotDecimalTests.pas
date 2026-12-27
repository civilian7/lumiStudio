/// <summary>Totals of a decimal field in a pivot table: every digit, as the database would give them.</summary>
unit PivotDecimalTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  System.Decimals,
  Data.DB,
  Data.FmtBcd,
  Data.MemoryDataSet,
  System.Pivot.Types,
  System.Pivot.Engine,
  Vcl.PivotDataSetSource,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TPivotDecimalTests = class(TTestCase)
  private
    /// <summary>The values of the lines, the grand total last. Null is '-'.</summary>
    function Lines(AAggregate: TPivotAggregate; AShowAs: TPivotShowAs = psNormal;
      ASort: TPivotSortKind = pskLabelAsc): string;
  published
    procedure Sums;
    procedure Averages;
    procedure LeastAndMost;
    procedure RunningTotals;
    procedure Ranks;
    procedure SortsByValue;
  end;

implementation

function TPivotDecimalTests.Lines(AAggregate: TPivotAggregate; AShowAs: TPivotShowAs; ASort: TPivotSortKind): string;
begin
  var Table := TMemoryDataSet.Create(nil);
  var Engine: TPivotEngine := nil;
  try
    Table.AddField('Shop', ftWideString, 10);
    Table.AddField('Amount', ftFMTBcd, 8);
    Table.Open;

    var Add := procedure(const AShop, AAmount: string)
      begin
        Table.Append;
        Table.FieldByName('Shop').AsString := AShop;
        if AAmount <> '' then
          Table.FieldByName('Amount').AsDecimal := TDecimal.Parse(AAmount);
        Table.Post;
      end;

    { the totals differ in the 18th digit }
    Add('a', '12345678901234567.01');
    Add('a', '0.02');
    Add('b', '12345678901234567.04');
    Add('c', '');
    Add('d', '1');
    Add('d', '1');
    Add('d', '0');

    Engine := TPivotEngine.Create(nil);
    Engine.Source := TPivotDataSetSource.Create(Table);
    var Shop := Engine.Fields.Add;
    Shop.FieldName := 'Shop';
    Shop.Area := pvaRow;
    Shop.SortKind := ASort;
    var Amount := Engine.Fields.Add;
    Amount.FieldName := 'Amount';
    Amount.Area := pvaValue;
    Amount.Aggregate := AAggregate;
    Amount.ShowAs := AShowAs;
    Engine.RebuildCube;
    Engine.RebuildLayout;

    Result := '';
    for var I := 0 to Engine.RowLineCount - 1 do
    begin
      var Value := Engine.GetDisplayValue(I, 0);
      Result := Result + (if I > 0 then ' ' else '') + (if VarIsNull(Value) then '-' else VarToStr(Value));
    end;
  finally
    Engine.Free;
    Table.Free;
  end;
end;

procedure TPivotDecimalTests.Sums;
begin
  Chk.AreEqual('12345678901234567.03 12345678901234567.04 - 2 24691357802469136.07', Lines(pvgSum));
end;

procedure TPivotDecimalTests.Averages;
begin
  { as many decimals as the values have, and no fewer than 15 digits }
  Chk.AreEqual('6172839450617283.52 12345678901234567.04 - 0.666666666666667 4115226300411522.68', Lines(pvgAverage));
end;

procedure TPivotDecimalTests.LeastAndMost;
begin
  Chk.AreEqual('0.02 12345678901234567.04 - 0 0', Lines(pvgMin));
  Chk.AreEqual('12345678901234567.01 12345678901234567.04 - 1 12345678901234567.04', Lines(pvgMax));
end;

procedure TPivotDecimalTests.RunningTotals;
begin
  Chk.AreEqual('12345678901234567.03 24691357802469134.07 24691357802469134.07 24691357802469136.07 24691357802469136.07',
    Lines(pvgSum, psRunningTotal));
end;

procedure TPivotDecimalTests.Ranks;
begin
  Chk.AreEqual('2 1 - 3 -', Lines(pvgSum, psRank));
end;

procedure TPivotDecimalTests.SortsByValue;
begin
  Chk.AreEqual('12345678901234567.04 12345678901234567.03 2 - 24691357802469136.07', Lines(pvgSum, psNormal, pskValueDesc));
  Chk.AreEqual('2 12345678901234567.03 12345678901234567.04 - 24691357802469136.07', Lines(pvgSum, psNormal, pskValueAsc));
end;

initialization
  RegisterTest(TPivotDecimalTests);
end.
