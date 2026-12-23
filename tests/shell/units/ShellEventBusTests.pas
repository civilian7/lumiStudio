unit ShellEventBusTests;

// TEventBus 발행 — 한 핸들러의 예외가 뒤 구독자를 건너뛰게 하지 않는가.

interface

{$REGION 'uses'}
uses
  fpcunit,
  testregistry,
  ShellAssert;
{$ENDREGION}

type
  TEventBusTests = class(TTestCase)
  published
    procedure Publish_HandlerRaises_OthersStillCalled_ErrorSurfaces;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  AppShell.EventBus;
{$ENDREGION}

type
  TBusProbeEvent = record
    Value: Integer;
  end;

procedure TEventBusTests.Publish_HandlerRaises_OthersStillCalled_ErrorSurfaces;
begin
  var LBus := TEventBus.Create;
  try
    var LCalls := 0;
    var LFirst := LBus.Subscribe<TBusProbeEvent>(
      procedure(const AEvent: TBusProbeEvent)
      begin
        raise EAbort.Create('first handler fails');
      end);
    var LSecond := LBus.Subscribe<TBusProbeEvent>(
      procedure(const AEvent: TBusProbeEvent)
      begin
        Inc(LCalls);
      end);

    var LEvent: TBusProbeEvent;
    LEvent.Value := 1;
    var LRaised := False;
    try
      LBus.Publish<TBusProbeEvent>(LEvent);
    except
      on E: EAbort do
        LRaised := True;
    end;

    Assert.AreEqual(1, LCalls, '앞 핸들러의 예외로 뒤 구독자가 이벤트를 받지 못했다');
    Assert.IsTrue(LRaised, '핸들러 예외가 발행한 쪽에 알려지지 않았다');

    LFirst := nil;
    LSecond := nil;
  finally
    LBus.Free;
  end;
end;

initialization
  RegisterTest(TEventBusTests);

end.
