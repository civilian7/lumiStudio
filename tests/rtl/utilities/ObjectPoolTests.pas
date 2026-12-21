/// <summary>System.ObjectPool: objects made once and used again.</summary>
unit ObjectPoolTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  System.ObjectPool;
{$ENDREGION}

type
  TObjectPoolTests = class(TTestCase)
  published
    procedure AcquireReturn_ReusesAndResets;
    procedure MaxSize_ExtraReturnsAreFreed;
    procedure Rent_ReturnsWhenReleased;
    procedure Prewarm_AndClear;
  end;

implementation

{ the counts by address: a var parameter cannot be captured }
function NewPool(AMade, AFreed: PInteger; AMaxSize: Integer = 0): TObjectPool<TStringList>;
begin
  Result := TObjectPool<TStringList>.Create(
    function: TStringList
    begin
      Inc(AMade^);
      Result := TStringList.Create;
    end,
    procedure(AItem: TStringList)
    begin
      AItem.Clear;
    end,
    procedure(AItem: TStringList)
    begin
      Inc(AFreed^);
      AItem.Free;              // in place of the pool's Free
    end, AMaxSize);
end;

procedure TObjectPoolTests.AcquireReturn_ReusesAndResets;
begin
  var Made := 0;
  var Freed := 0;
  var Pool := NewPool(@Made, @Freed);
  try
    var Item := Pool.Acquire;
    Item.Add('x');
    Pool.Return(Item);
    var Again := Pool.Acquire;
    Chk.IsTrue(Again = Item, 'the returned object is handed out again');
    Chk.AreEqual(0, Again.Count, 'reset before reuse');
    Chk.AreEqual(1, Made);
    Pool.Return(Again);
  finally
    Pool.Free;
  end;
  Chk.AreEqual(1, Freed, 'the pool frees what it holds');
end;

procedure TObjectPoolTests.MaxSize_ExtraReturnsAreFreed;
begin
  var Made := 0;
  var Freed := 0;
  var Pool := NewPool(@Made, @Freed, 1);
  try
    var A := Pool.Acquire;
    var B := Pool.Acquire;
    Pool.Return(A);
    Pool.Return(B);
    Chk.AreEqual(1, Pool.Count, 'holds at most MaxSize');
    Chk.AreEqual(1, Freed, 'the one past MaxSize is freed');
  finally
    Pool.Free;
  end;
end;

procedure TObjectPoolTests.Rent_ReturnsWhenReleased;
begin
  var Made := 0;
  var Freed := 0;
  var Pool := NewPool(@Made, @Freed);
  try
    var Rented := Pool.Rent;
    Rented.Item.Add('y');
    Chk.AreEqual(0, Pool.Count);
    Rented := nil;
    Chk.AreEqual(1, Pool.Count, 'back in the pool when the handle goes');
  finally
    Pool.Free;
  end;
end;

procedure TObjectPoolTests.Prewarm_AndClear;
begin
  var Made := 0;
  var Freed := 0;
  var Pool := NewPool(@Made, @Freed);
  try
    Pool.Prewarm(3);
    Chk.AreEqual(3, Pool.Count);
    Chk.AreEqual(3, Made);
    Pool.Clear;
    Chk.AreEqual(0, Pool.Count);
    Chk.AreEqual(3, Freed);
  finally
    Pool.Free;
  end;
end;

initialization
  RegisterTest(TObjectPoolTests);

end.
