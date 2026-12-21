/// <summary>System.Global: values shared by name and word of their changes to every consumer.</summary>
unit GlobalTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  System.Classes,
  System.SyncObjs,
  fpcunit,
  testregistry,
  TestChk,
  System.Global;
{$ENDREGION}

type
  TGlobalTests = class(TTestCase)
  private
    FIds: TArray<Integer>;
    function Watch(const AName: string; ALog: TStrings; AOnMainThread: Boolean = False): Integer;
  protected
    procedure TearDown; override;
  published
    procedure Values_ByName_CaseIgnored;
    procedure Values_Missing_IsNull;
    procedure Remove_TellsWithNull;
    procedure Change_ToldToEveryConsumer;
    procedure Subscribe_Empty_HearsEveryName;
    procedure SameValue_TellsNoOne;
    procedure Unsubscribe_StopsTelling;
    procedure Raising_Consumer_OthersStillTold;
    procedure Consumer_MaySetValues;
    procedure OnMainThread_FromWorker_QueuedToMain;
    procedure OnMainThread_Unsubscribed_NotTold;
    procedure Threads_SetAtOnce_EveryChangeTold;
  end;

implementation

{ AName := AValue on another thread; back when it is set (what it queued is not run meanwhile) }
procedure SetFromWorker(const AName: string; const AValue: Variant);
begin
  var Done := TEvent.Create(nil, True, False, '');
  try
    var Worker := TThread.CreateAnonymousThread(
      procedure
      begin
        TGlobal.Values[AName] := AValue;
        Done.SetEvent;
      end);
    Worker.Start;
    Done.WaitFor(10000);
  finally
    Done.Free;
  end;
end;

{ a thread's work, made outside the loop that starts the threads: a closure made in a loop shares its variables }
function Writer(const APrefix: string; ACount: Integer): TProc;
begin
  Result :=
    procedure
    begin
      for var J := 1 to ACount do
        TGlobal.Values[APrefix + IntToStr(J mod 10)] := J;
    end;
end;

function TGlobalTests.Watch(const AName: string; ALog: TStrings; AOnMainThread: Boolean): Integer;
begin
  Result := TGlobal.Subscribe(AName,
    procedure(const AChanged: string; const AValue: Variant)
    begin
      TMonitor.Enter(ALog);
      try
        ALog.Add(AChanged + '=' + VarToStrDef(AValue, 'null'));
      finally
        TMonitor.Exit(ALog);
      end;
    end, AOnMainThread);
  FIds := FIds + [Result];
end;

procedure TGlobalTests.TearDown;
begin
  for var Id in FIds do
    TGlobal.Unsubscribe(Id);
  FIds := nil;
  for var Name in TGlobal.Names do
    TGlobal.Remove(Name);
  CheckSynchronize;
end;

procedure TGlobalTests.Values_ByName_CaseIgnored;
begin
  TGlobal.Values['User'] := 'kim';
  TGlobal.Values['Count'] := 3;
  Chk.AreEqual('kim', VarToStr(TGlobal.Values['USER']), 'case ignored');
  Chk.AreEqual(3, Integer(TGlobal.Values['count']), 'integer');
  Chk.IsTrue(TGlobal.Has('user'), 'Has');
  Chk.AreEqual(2, Length(TGlobal.Names), 'two names');
  var Names := string.Join(',', TGlobal.Names);
  Chk.Contains(Names, 'User', 'the name as first set');
end;

procedure TGlobalTests.Values_Missing_IsNull;
begin
  Chk.IsTrue(VarIsNull(TGlobal.Values['nothing']), 'Null');
  Chk.IsFalse(TGlobal.TryGetValue('nothing', var Value), 'TryGetValue');
  Chk.IsFalse(TGlobal.Has('nothing'), 'Has');
end;

procedure TGlobalTests.Remove_TellsWithNull;
begin
  var Log := autofree TStringList.Create;
  TGlobal.Values['Theme'] := 'dark';
  Watch('theme', Log);
  TGlobal.Remove('THEME');
  TGlobal.Remove('theme');
  Chk.AreEqual('Theme=null', Log.Text.Trim, 'told once, with Null');
  Chk.IsFalse(TGlobal.Has('theme'), 'gone');
end;

procedure TGlobalTests.Change_ToldToEveryConsumer;
begin
  var First := autofree TStringList.Create;
  var Second := autofree TStringList.Create;
  var Third := autofree TStringList.Create;
  Watch('user', First);
  Watch('USER', Second);
  Watch('other', Third);
  TGlobal.Values['User'] := 'kim';
  TGlobal.Values['User'] := 'lee';
  Chk.AreEqual('User=kim|User=lee', string.Join('|', First.ToStringArray), 'first');
  Chk.AreEqual('User=kim|User=lee', string.Join('|', Second.ToStringArray), 'second');
  Chk.AreEqual(0, Third.Count, 'another name');
end;

procedure TGlobalTests.Subscribe_Empty_HearsEveryName;
begin
  var Log := autofree TStringList.Create;
  Watch('', Log);
  TGlobal.Values['a'] := 1;
  TGlobal.Values['b'] := 'x';
  Chk.AreEqual('a=1|b=x', string.Join('|', Log.ToStringArray), 'both');
end;

procedure TGlobalTests.SameValue_TellsNoOne;
begin
  var Log := autofree TStringList.Create;
  Watch('n', Log);
  TGlobal.Values['n'] := 5;
  TGlobal.Values['n'] := 5;
  TGlobal.Values['n'] := '5';   { another kind: a change }
  Chk.AreEqual(2, Log.Count, 'the same value is no change');
end;

procedure TGlobalTests.Unsubscribe_StopsTelling;
begin
  var Log := autofree TStringList.Create;
  var Id := Watch('n', Log);
  TGlobal.Values['n'] := 1;
  TGlobal.Unsubscribe(Id);
  TGlobal.Values['n'] := 2;
  Chk.AreEqual('n=1', Log.Text.Trim, 'once');
end;

procedure TGlobalTests.Raising_Consumer_OthersStillTold;
begin
  var Log := autofree TStringList.Create;
  FIds := FIds + [TGlobal.Subscribe('n',
    procedure(const AName: string; const AValue: Variant)
    begin
      raise EInvalidOpException.Create('consumer failed');
    end)];
  Watch('n', Log);
  var Raised := '';
  try
    TGlobal.Values['n'] := 1;
  except
    on E: EInvalidOpException do
      Raised := E.Message;
  end;
  Chk.AreEqual('consumer failed', Raised, 'raised again afterwards');
  Chk.AreEqual('n=1', Log.Text.Trim, 'the next one was told');
  Chk.AreEqual(1, Integer(TGlobal.Values['n']), 'the value is set');
end;

procedure TGlobalTests.Consumer_MaySetValues;
begin
  var Log := autofree TStringList.Create;
  FIds := FIds + [TGlobal.Subscribe('celsius',
    procedure(const AName: string; const AValue: Variant)
    begin
      TGlobal.Values['fahrenheit'] := Integer(AValue) * 9 div 5 + 32;
    end)];
  Watch('fahrenheit', Log);
  TGlobal.Values['celsius'] := 100;
  Chk.AreEqual('fahrenheit=212', Log.Text.Trim, 'set from a consumer, told on');
end;

procedure TGlobalTests.OnMainThread_FromWorker_QueuedToMain;
begin
  var Threads := autofree TStringList.Create;
  FIds := FIds + [TGlobal.Subscribe('job',
    procedure(const AName: string; const AValue: Variant)
    begin
      Threads.Add(BoolToStr(TThread.CurrentThread.ThreadID = MainThreadID, 'main', 'worker'));
    end, True)];
  { waited for without TThread.WaitFor: on the main thread it runs what is queued }
  SetFromWorker('job', 'done');
  Chk.AreEqual(0, Threads.Count, 'not told on the worker');
  CheckSynchronize;
  Chk.AreEqual('main', Threads.Text.Trim, 'told on the main thread');
end;

procedure TGlobalTests.OnMainThread_Unsubscribed_NotTold;
begin
  var Log := autofree TStringList.Create;
  var Id := Watch('job', Log, True);
  { waited for without TThread.WaitFor: on the main thread it runs what is queued }
  SetFromWorker('job', 'done');
  TGlobal.Unsubscribe(Id);
  CheckSynchronize;
  Chk.AreEqual(0, Log.Count, 'gone before it was told');
end;

procedure TGlobalTests.Threads_SetAtOnce_EveryChangeTold;
const
  ThreadCount = 4;
  PerThread = 500;
begin
  var Log := autofree TStringList.Create;
  Watch('', Log);
  var Workers: array[0..ThreadCount - 1] of TThread;
  for var I := 0 to ThreadCount - 1 do
  begin
    Workers[I] := TThread.CreateAnonymousThread(Writer('w' + IntToStr(I) + '.', PerThread));
    Workers[I].FreeOnTerminate := False;
  end;
  for var Worker in Workers do
    Worker.Start;
  for var Worker in Workers do
  begin
    Worker.WaitFor;
    Worker.Free;
  end;
  Chk.AreEqual(ThreadCount * PerThread, Log.Count, 'every change told');
  Chk.AreEqual(ThreadCount * 10, Length(TGlobal.Names), 'every name there');
end;

initialization
  RegisterTest(TGlobalTests);

end.
