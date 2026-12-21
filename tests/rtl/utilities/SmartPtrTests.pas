/// <summary>System.SmartPtr: the scope guard, the owned and shared pointers, the lazy value.</summary>
unit SmartPtrTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  fpcunit,
  testregistry,
  TestChk,
  System.SmartPtr;
{$ENDREGION}

type
  TSmartPtrTests = class(TTestCase)
  published
    procedure ScopeGuard_RunsAtScopeEnd;
    procedure ScopeGuard_Dismissed_DoesNotRun;
    procedure Owned_FreesAtScopeEnd;
    procedure Owned_Release_HandsOver;
    procedure Shared_FreesWithLastReference;
    procedure Lazy_FactoryOnce;
    procedure Lazy_FactoryRaises_TriesAgain;
    procedure Lazy_Threads_FactoryOnce;
  end;

implementation

type
  TCounted = class
  public
    class var Freed: Integer;
    destructor Destroy; override;
  end;

destructor TCounted.Destroy;
begin
  Inc(Freed);
  inherited;
end;

{ a var parameter cannot be captured: its address is }
procedure GuardScope(ARan: PBoolean; ADismiss: Boolean);
begin
  var Guard := TScopeGuard.Create(
    procedure
    begin
      ARan^ := True;
    end);
  if ADismiss then
    Guard.Dismiss;
  Chk.IsFalse(ARan^, 'not before the scope ends');
end;

procedure TSmartPtrTests.ScopeGuard_RunsAtScopeEnd;
begin
  var Ran := False;
  GuardScope(@Ran, False);
  Chk.IsTrue(Ran);
end;

procedure TSmartPtrTests.ScopeGuard_Dismissed_DoesNotRun;
begin
  var Ran := False;
  GuardScope(@Ran, True);
  Chk.IsFalse(Ran);
end;

procedure OwnedScope;
begin
  var Owned := TOwned<TCounted>.Create(TCounted.Create);
  Chk.IsNotNull(Owned.Value);
end;

procedure TSmartPtrTests.Owned_FreesAtScopeEnd;
begin
  TCounted.Freed := 0;
  OwnedScope;
  Chk.AreEqual(1, TCounted.Freed);
end;

function ReleasedFromScope: TCounted;
begin
  var Owned := TOwned<TCounted>.Create(TCounted.Create);
  Result := Owned.Release;
end;

procedure TSmartPtrTests.Owned_Release_HandsOver;
begin
  TCounted.Freed := 0;
  var Released := ReleasedFromScope;
  Chk.AreEqual(0, TCounted.Freed, 'released: the scope does not free it');
  Released.Free;
  Chk.AreEqual(1, TCounted.Freed);
end;

procedure TSmartPtrTests.Shared_FreesWithLastReference;
begin
  TCounted.Freed := 0;
  var First := TShared<TCounted>.Make(TCounted.Create);
  var Second := First;
  First := nil;
  Chk.AreEqual(0, TCounted.Freed, 'a reference is left');
  Chk.IsNotNull(Second.Value);
  Second := nil;
  Chk.AreEqual(1, TCounted.Freed);
end;

procedure TSmartPtrTests.Lazy_FactoryOnce;
begin
  var Calls := 0;
  var Lazy := TLazy<Integer>.Create(
    function: Integer
    begin
      Inc(Calls);
      Result := 42;
    end);
  Chk.IsFalse(Lazy.HasValue);
  Chk.AreEqual(42, Lazy.Value);
  Chk.AreEqual(42, Lazy.Value);
  Chk.AreEqual(1, Calls);
  Chk.IsTrue(Lazy.HasValue);
end;

procedure TSmartPtrTests.Lazy_FactoryRaises_TriesAgain;
begin
  var Calls := 0;
  var Lazy := TLazy<Integer>.Create(
    function: Integer
    begin
      Inc(Calls);
      if Calls = 1 then
        raise Exception.Create('first');
      Result := 7;
    end);
  Chk.WillRaise(
    procedure
    begin
      Chk.AreEqual(0, Lazy.Value);
    end, Exception);
  Chk.AreEqual(7, Lazy.Value, 'the next read runs the factory again');
end;

{ a thread reading the lazy value; made outside the loop (closures in a loop share their variables) }
function Reader(ALazy: Pointer; ADone: TCountdownEvent; AResults: PInteger): TProc;
begin
  Result :=
    procedure
    begin
      AResults^ := TLazy<Integer>(ALazy^).Value;
      ADone.Signal;
    end;
end;

procedure TSmartPtrTests.Lazy_Threads_FactoryOnce;
const
  Threads = 8;
var
  Results: array[0..Threads - 1] of Integer;
begin
  var Calls := 0;
  var Lazy := TLazy<Integer>.Create(
    function: Integer
    begin
      AtomicIncrement(Calls);
      TThread.Sleep(20);
      Result := 9;
    end);
  var Done := TCountdownEvent.Create(Threads);
  try
    for var I := 0 to Threads - 1 do
      TThread.CreateAnonymousThread(Reader(@Lazy, Done, @Results[I])).Start;
    Chk.IsTrue(Done.WaitFor(10000) = wrSignaled, 'the readers end');
  finally
    Done.Free;
  end;
  Chk.AreEqual(1, Calls, 'one factory call for every thread');
  for var I := 0 to Threads - 1 do
    Chk.AreEqual(9, Results[I]);
end;

initialization
  RegisterTest(TSmartPtrTests);

end.
