/// <summary>System.Cache: the LRU cache with its time to live, and memoizing a function.</summary>
unit CacheTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  System.Cache;
{$ENDREGION}

type
  TCacheTests = class(TTestCase)
  published
    procedure PutGet_AndMissing;
    procedure Capacity_EvictsLeastRecentlyUsed;
    procedure Ttl_Expires;
    procedure GetOrAdd_FactoryOncePerKey;
    procedure Remove_AndClear;
    procedure Memoize_CallsOncePerArgument;
  end;

implementation

procedure TCacheTests.PutGet_AndMissing;
begin
  var Cache := TCache<string, Integer>.Create;
  try
    Cache.Put('a', 1);
    var Value: Integer;
    Chk.IsTrue(Cache.TryGet('a', Value));
    Chk.AreEqual(1, Value);
    Chk.IsFalse(Cache.TryGet('b', Value));
    Chk.IsTrue(Cache.ContainsKey('a'));
    Chk.AreEqual(1, Cache.Count);
  finally
    Cache.Free;
  end;
end;

procedure TCacheTests.Capacity_EvictsLeastRecentlyUsed;
begin
  var Cache := TCache<Integer, string>.Create(2);
  try
    Cache.Put(1, 'one');
    Cache.Put(2, 'two');
    var Value: string;
    Cache.TryGet(1, Value);          // 1 is the most recent now
    Cache.Put(3, 'three');           // 2 goes
    Chk.IsTrue(Cache.ContainsKey(1));
    Chk.IsFalse(Cache.ContainsKey(2), 'the least recently used is evicted');
    Chk.IsTrue(Cache.ContainsKey(3));
    Chk.AreEqual(2, Cache.Count);
  finally
    Cache.Free;
  end;
end;

procedure TCacheTests.Ttl_Expires;
begin
  var Cache := TCache<string, Integer>.Create(0, 0);
  try
    Cache.Put('short', 1, 30);
    Cache.Put('long', 2);
    TThread.Sleep(80);
    var Value: Integer;
    Chk.IsFalse(Cache.TryGet('short', Value), 'past its time to live');
    Chk.IsTrue(Cache.TryGet('long', Value), 'no time to live: kept');
    Cache.Sweep;
    Chk.AreEqual(1, Cache.Count);
  finally
    Cache.Free;
  end;
end;

procedure TCacheTests.GetOrAdd_FactoryOncePerKey;
begin
  var Calls := 0;
  var Cache := TCache<Integer, Integer>.Create;
  try
    var Square: TFunc<Integer, Integer> :=
      function(AKey: Integer): Integer
      begin
        Inc(Calls);
        Result := AKey * AKey;
      end;
    Chk.AreEqual(9, Cache.GetOrAdd(3, Square));
    Chk.AreEqual(9, Cache.GetOrAdd(3, Square));
    Chk.AreEqual(16, Cache.GetOrAdd(4, Square));
    Chk.AreEqual(2, Calls);
  finally
    Cache.Free;
  end;
end;

procedure TCacheTests.Remove_AndClear;
begin
  var Cache := TCache<string, Integer>.Create;
  try
    Cache.Put('a', 1);
    Cache.Put('b', 2);
    Chk.IsTrue(Cache.Remove('a'));
    Chk.IsFalse(Cache.Remove('a'), 'already gone');
    Cache.Clear;
    Chk.AreEqual(0, Cache.Count);
  finally
    Cache.Free;
  end;
end;

procedure TCacheTests.Memoize_CallsOncePerArgument;
begin
  var Calls := 0;
  var Slow := TMemoize.Wrap<Integer, string>(
    function(AValue: Integer): string
    begin
      Inc(Calls);
      Result := IntToStr(AValue);
    end);
  Chk.AreEqual('5', Slow(5));
  Chk.AreEqual('5', Slow(5));
  Chk.AreEqual('6', Slow(6));
  Chk.AreEqual(2, Calls);
end;

initialization
  RegisterTest(TCacheTests);

end.
