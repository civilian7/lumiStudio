/// <summary>System.Resilience: retrying, the circuit breaker, the rate limiter, the debouncer and the throttler.</summary>
unit ResilienceTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  System.Resilience;
{$ENDREGION}

type
  TResilienceTests = class(TTestCase)
  published
    procedure Retry_SucceedsOnThirdAttempt;
    procedure Retry_GivesUp_RaisesLast;
    procedure Retry_ShouldRetryFalse_StopsAtOnce;
    procedure Retry_ExponentialDelay;
    procedure Breaker_OpensThenHalfOpens;
    procedure RateLimiter_TokensAndRefill;
    procedure Debouncer_RunsOnceAfterQuiet;
    procedure Throttler_FirstRunsAtOnce;
  end;

implementation

function Quick(AAttempts: Integer): TRetryPolicy;
begin
  Result := TRetryPolicy.Default;
  Result.MaxAttempts := AAttempts;
  Result.BaseDelayMs := 1;
  Result.MaxDelayMs := 5;
  Result.Jitter := False;
end;

procedure TResilienceTests.Retry_SucceedsOnThirdAttempt;
begin
  var Calls := 0;
  var Value := TRetry.Execute<Integer>(
    function: Integer
    begin
      Inc(Calls);
      if Calls < 3 then
        raise Exception.Create('not yet');
      Result := 5;
    end, Quick(5));
  Chk.AreEqual(5, Value);
  Chk.AreEqual(3, Calls);
end;

procedure TResilienceTests.Retry_GivesUp_RaisesLast;
begin
  var Calls := 0;
  var Retried := 0;
  Chk.WillRaise(
    procedure
    begin
      TRetry.Execute(
        procedure
        begin
          Inc(Calls);
          raise EInOutError.Create('down');
        end, Quick(3), nil,
        procedure(AAttempt: Integer; AException: Exception; ADelayMs: Cardinal)
        begin
          Inc(Retried);
        end);
    end, EInOutError);
  Chk.AreEqual(3, Calls, 'MaxAttempts counts the first');
  Chk.AreEqual(2, Retried, 'told before each retry');
end;

procedure TResilienceTests.Retry_ShouldRetryFalse_StopsAtOnce;
begin
  var Calls := 0;
  Chk.WillRaise(
    procedure
    begin
      TRetry.Execute(
        procedure
        begin
          Inc(Calls);
          raise EArgumentException.Create('bad input');
        end, Quick(5),
        function(AException: Exception): Boolean
        begin
          Result := not (AException is EArgumentException);
        end);
    end, EArgumentException);
  Chk.AreEqual(1, Calls);
end;

procedure TResilienceTests.Retry_ExponentialDelay;
begin
  var Policy := Quick(5);
  Policy.Backoff := boExponential;
  Policy.BaseDelayMs := 1;
  Policy.MaxDelayMs := 3;
  var Delays := '';
  try
    TRetry.Execute(
      procedure
      begin
        raise Exception.Create('down');
      end, Policy, nil,
      procedure(AAttempt: Integer; AException: Exception; ADelayMs: Cardinal)
      begin
        Delays := Delays + IntToStr(ADelayMs) + ' ';
      end);
  except
    on Exception do;
  end;
  Chk.AreEqual('1 2 3 3', Delays.Trim, 'doubling, capped at MaxDelayMs');
end;

procedure TResilienceTests.Breaker_OpensThenHalfOpens;
begin
  var Breaker := TCircuitBreaker.Create(2, 50);
  try
    var Fail: TProc :=
      procedure
      begin
        raise Exception.Create('fail');
      end;
    for var I := 1 to 2 do
      try
        Breaker.Execute(Fail);
      except
        on Exception do;
      end;
    Chk.AreEqual(Ord(csOpen), Ord(Breaker.State), 'open after the threshold');
    var Ran := False;
    Chk.WillRaise(
      procedure
      begin
        Breaker.Execute(
          procedure
          begin
            Ran := True;
          end);
      end, ECircuitOpenError);
    Chk.IsFalse(Ran, 'open: the action is not run');
    TThread.Sleep(80);
    Breaker.Execute(
      procedure
      begin
        Ran := True;
      end);
    Chk.IsTrue(Ran, 'after the timeout one trial runs');
    Chk.AreEqual(Ord(csClosed), Ord(Breaker.State), 'a trial that succeeds closes it');
  finally
    Breaker.Free;
  end;
end;

procedure TResilienceTests.RateLimiter_TokensAndRefill;
begin
  var Limiter := TRateLimiter.Create(2, 50);
  try
    Chk.IsTrue(Limiter.TryAcquire);
    Chk.IsTrue(Limiter.TryAcquire);
    Chk.IsFalse(Limiter.TryAcquire, 'the bucket is empty');
    Chk.IsTrue(Limiter.TryAcquire(1, 500), 'refilled within the timeout');
  finally
    Limiter.Free;
  end;
end;

procedure TResilienceTests.Debouncer_RunsOnceAfterQuiet;
begin
  var Runs := 0;
  var Debouncer := TDebouncer.Create(40,
    procedure
    begin
      AtomicIncrement(Runs);
    end);
  try
    for var I := 1 to 5 do
    begin
      Debouncer.Trigger;
      TThread.Sleep(5);
    end;
    Chk.AreEqual(0, Runs, 'not while triggered');
    TThread.Sleep(200);
    Chk.AreEqual(1, Runs, 'once, after the quiet');
    Debouncer.Trigger;
    Debouncer.Flush;
    Chk.AreEqual(2, Runs, 'Flush runs what is pending now');
  finally
    Debouncer.Free;
  end;
end;

procedure TResilienceTests.Throttler_FirstRunsAtOnce;
begin
  var Runs := 0;
  var Throttler := TThrottler.Create(1000,
    procedure
    begin
      AtomicIncrement(Runs);
    end);
  try
    Throttler.Trigger;
    Throttler.Trigger;
    Throttler.Trigger;
    Chk.AreEqual(1, Runs, 'leading: the first runs, the rest in the interval do not');
  finally
    Throttler.Free;
  end;
end;

initialization
  RegisterTest(TResilienceTests);

end.
