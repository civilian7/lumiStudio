/// <summary>System.TimerQueue: one-shot timers are given back without a message loop.</summary>
unit TimerQueueTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  fpcunit,
  testregistry,
  TestChk,
  System.TimerQueue;
{$ENDREGION}

type
  TTimerQueueTests = class(TTestCase)
  published
    procedure Once_ReclaimedWithoutAMessageLoop;
  end;

implementation

var
  Fired: Integer;

{ A one-shot timer was taken back by a call queued to the main thread: a program whose main thread does not run that
  queue (a service, a console server) kept every one - the record, the Win32 timer, what its procedure captured. }
procedure TTimerQueueTests.Once_ReclaimedWithoutAMessageLoop;
const
  Timers = 300;
begin
  var Before := TTimerQueue.Count;
  Fired := 0;
  for var I := 1 to Timers do
    TTimerQueue.Once(1 + I mod 20,
      procedure
      begin
        TInterlocked.Increment(Fired);
      end);

  { the main thread only sleeps: nothing queued to it runs }
  var Waited := 0;
  while ((Fired < Timers) or (TTimerQueue.Count > Before)) and (Waited < 5000) do
  begin
    Sleep(20);
    Inc(Waited, 20);
  end;

  Chk.AreEqual(Timers, Fired, 'all ran');
  Chk.AreEqual(Before, TTimerQueue.Count, 'and none is left');
end;

initialization
  RegisterTest(TTimerQueueTests);

end.
