program timertest;
uses
  SysUtils, System.Classes, System.SyncObjs, System.TimerQueue;

var
  Hits, Once, Slow, SlowDone, SelfHits, Failures: Integer;

procedure Check(const AName: string; AOk: Boolean);
begin
  if AOk then WriteLn('ok   ', AName)
  else
  begin
    WriteLn('FAIL ', AName);
    Inc(Failures);
  end;
end;

var
  Self_: PTimer;
begin
  var Periodic := TTimerQueue.New(20, procedure begin TInterlocked.Increment(Hits); end);
  Sleep(250);
  Check('periodic fires again and again', Hits >= 8);
  TTimerQueue.Remove(Periodic);
  var After := Hits;
  Sleep(100);
  Check('no firing after Remove', (Hits = After) and (Periodic = nil));

  TTimerQueue.Once(30, procedure begin TInterlocked.Increment(Once); end);
  Sleep(150);
  Check('once fires once', Once = 1);
  Check('once is gone', TTimerQueue.Count = 0);

  var Long := TTimerQueue.New(1000, procedure
    begin
      TInterlocked.Increment(Slow);
      Sleep(200);
      TInterlocked.Increment(SlowDone);
    end);
  Sleep(50);
  TTimerQueue.Remove(Long);
  Check('Remove waits for the running callback', (Slow = 1) and (SlowDone = 1));

  Self_ := TTimerQueue.New(10, procedure
    begin
      TInterlocked.Increment(SelfHits);
      var Mine := Self_;
      TTimerQueue.Remove(Mine);
    end, 30);
  Sleep(150);
  Check('a callback removes its own timer', (SelfHits = 1) and (TTimerQueue.Count = 0));

  var Changed := TTimerQueue.New(10000, procedure begin TInterlocked.Increment(Hits); end, 10000);
  After := Hits;
  TTimerQueue.SetInterval(Changed, 20);
  Sleep(150);
  Check('SetInterval takes effect', Hits - After >= 4);
  TTimerQueue.Remove(Changed);

  for var I := 1 to 500 do
    TTimerQueue.Once(I mod 7, procedure begin TInterlocked.Increment(Once); end);
  Sleep(500);
  Check('500 one-shots', (Once = 501) and (TTimerQueue.Count = 0));
  Halt(Failures);
end.
