/// <summary>System.Enumerable: queries over an array (each makes a new one).</summary>
unit EnumerableTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Defaults,
  fpcunit,
  testregistry,
  TestChk,
  System.Enumerable;
{$ENDREGION}

type
  TEnumerableTests = class(TTestCase)
  published
    procedure WhereSkipTake;
    procedure SortDistinctReverse;
    procedure AnyAllContainsCount;
    procedure First_None_Raises;
    procedure Aggregate_AndMapRange;
  end;

implementation

function Joined(const AItems: TArray<Integer>): string;
begin
  Result := '';
  for var Item in AItems do
    Result := Result + IntToStr(Item) + ' ';
  Result := Result.Trim;
end;

procedure TEnumerableTests.WhereSkipTake;
begin
  var Items := TEnumerableExt<Integer>.From([1, 2, 3, 4, 5, 6]);
  var Even := Items.Where(
    function(AValue: Integer): Boolean
    begin
      Result := not Odd(AValue);
    end);
  Chk.AreEqual('2 4 6', Joined(Even.ToArray));
  Chk.AreEqual('3 4', Joined(Items.Skip(2).Take(2).ToArray));
  Chk.AreEqual('', Joined(Items.Skip(10).ToArray), 'skipping past the end: empty');
  Chk.AreEqual(6, Items.Count, 'the source is left as it was');
end;

procedure TEnumerableTests.SortDistinctReverse;
begin
  var Items := TEnumerableExt<Integer>.From([3, 1, 3, 2, 1]);
  Chk.AreEqual('1 1 2 3 3', Joined(Items.Sort.ToArray));
  Chk.AreEqual('3 1 2', Joined(Items.Distinct.ToArray), 'the first of each, in order');
  Chk.AreEqual('1 2 3 1 3', Joined(Items.Reverse.ToArray));
  var Descending := Items.SortBy(
    function(const ALeft, ARight: Integer): Integer
    begin
      Result := ARight - ALeft;
    end);
  Chk.AreEqual('3 3 2 1 1', Joined(Descending.ToArray));
end;

procedure TEnumerableTests.AnyAllContainsCount;
begin
  var Items := TEnumerableExt<Integer>.From([2, 4, 6]);
  var IsEven: TFunc<Integer, Boolean> :=
    function(AValue: Integer): Boolean
    begin
      Result := not Odd(AValue);
    end;
  Chk.IsTrue(Items.All(IsEven));
  Chk.IsTrue(Items.Any(IsEven));
  Chk.IsTrue(Items.Contains(4));
  Chk.IsFalse(Items.Contains(5));
  Chk.IsTrue(TEnumerableExt<Integer>.From([]).IsEmpty);
  Chk.AreEqual('2 4 6 1', Joined(Items.Concat(TEnumerableExt<Integer>.From([1])).ToArray));
end;

procedure TEnumerableTests.First_None_Raises;
begin
  var Items := TEnumerableExt<Integer>.From([1, 3]);
  var IsEven: TFunc<Integer, Boolean> :=
    function(AValue: Integer): Boolean
    begin
      Result := not Odd(AValue);
    end;
  Chk.AreEqual(0, Items.FirstOrDefault(IsEven), 'none: the default');
  Chk.WillRaise(
    procedure
    begin
      Items.First(IsEven);
    end, EEnumError);
end;

procedure TEnumerableTests.Aggregate_AndMapRange;
begin
  var Sum := TEnumerableExt<Integer>.From(TEnum.Range(1, 4)).Aggregate(0,
    function(AAccumulated, AValue: Integer): Integer
    begin
      Result := AAccumulated + AValue;
    end);
  Chk.AreEqual(10, Sum, '1 + 2 + 3 + 4');
  var Texts := TEnum.Map<Integer, string>([1, 2],
    function(AValue: Integer): string
    begin
      Result := '#' + IntToStr(AValue);
    end);
  Chk.AreEqual('#2', Texts[1]);
end;

initialization
  RegisterTest(TEnumerableTests);

end.
