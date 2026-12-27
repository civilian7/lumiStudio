unit NetworkMonitorTests;

{ TNetworkMonitor. The network of this computer is only read: a change is played by the reader the monitor asks: it reads
  once more right after it has started. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Monitoring,
  System.NetworkMonitor,
  fpcunit,
  testregistry,
  TestChk,
  MonitoringHelp;
{$ENDREGION}

type
  TNetworkMonitorTests = class(TTestCase)
  private
    FChange: TNetworkChange;
    FCount: Integer;
    FEventThread: TThreadID;
    FMonitor: TNetworkMonitor;
    FReads: Integer;
    FSecond: TNetworkState;
    procedure Changed(Sender: TObject; const AChange: TNetworkChange);
    procedure ChangedThenOff(Sender: TObject; const AChange: TNetworkChange);
    { offline first, then FSecond }
    procedure Play;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Between_Lost;
    procedure Between_Restored;
    procedure Between_Addresses;
    procedure Between_Nothing;
    procedure State_UnknownConnectivity;
    procedure Current_Reads;
    procedure Change_OnTheMainThread;
    procedure Change_OnTheWorker;
    procedure SameState_NoEvent;
    procedure OffInsideTheEvent;
    procedure OnAndOff_LeaveNothing;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

function StateOf(AConnectivity: TNetworkConnectivity; const AAddresses: array of string): TNetworkState;
begin
  Result := Default(TNetworkState);
  Result.Connectivity := AConnectivity;
  for var Text in AAddresses do
  begin
    var Item := Default(TNetworkAddress);
    Item.Adapter := 'Ethernet';
    Item.Address := Text;
    Result.Addresses := Result.Addresses + [Item];
  end;
end;

{$REGION 'TNetworkMonitorTests'}
procedure TNetworkMonitorTests.SetUp;
begin
  inherited;
  FCount := 0;
  FReads := 0;
  FMonitor := TNetworkMonitor.Create(nil);
  FMonitor.DelayMs := 20;
  FMonitor.OnChange := Changed;
end;

procedure TNetworkMonitorTests.TearDown;
begin
  FreeAndNil(FMonitor);
  inherited;
end;

procedure TNetworkMonitorTests.Changed(Sender: TObject; const AChange: TNetworkChange);
begin
  FChange := AChange;
  FEventThread := GetCurrentThreadId;
  Inc(FCount);
end;

procedure TNetworkMonitorTests.ChangedThenOff(Sender: TObject; const AChange: TNetworkChange);
begin
  FMonitor.Active := False;
  Inc(FCount);
end;

procedure TNetworkMonitorTests.Play;
begin
  FMonitor.Reader :=
    function: TNetworkState
    begin
      Inc(FReads);
      Result := if FReads = 1 then StateOf(ncNone, []) else FSecond;
    end;
end;

procedure TNetworkMonitorTests.Between_Lost;
begin
  var Change := TNetworkChange.Between(StateOf(ncInternet, ['10.0.0.2']), StateOf(ncNone, []));
  Chk.IsTrue(Change.Lost);
  Chk.IsFalse(Change.Restored);
  Chk.IsTrue(Change.ConnectivityChanged);
  Chk.IsTrue(Change.AddressesChanged);
end;

procedure TNetworkMonitorTests.Between_Restored;
begin
  var Change := TNetworkChange.Between(StateOf(ncNone, []), StateOf(ncLocal, ['10.0.0.2']));
  Chk.IsTrue(Change.Restored);
  Chk.IsFalse(Change.Lost);

  { local to internet is a change, but nothing came back }
  Change := TNetworkChange.Between(StateOf(ncLocal, []), StateOf(ncInternet, []));
  Chk.IsFalse(Change.Restored);
  Chk.IsTrue(Change.Any);
end;

procedure TNetworkMonitorTests.Between_Addresses;
begin
  var Change := TNetworkChange.Between(StateOf(ncInternet, ['10.0.0.2']), StateOf(ncInternet, ['10.0.0.3']));
  Chk.IsTrue(Change.AddressesChanged);
  Chk.IsFalse(Change.ConnectivityChanged);
  Chk.IsTrue(Change.Any);
end;

procedure TNetworkMonitorTests.Between_Nothing;
begin
  Chk.IsFalse(TNetworkChange.Between(StateOf(ncInternet, ['10.0.0.2']), StateOf(ncInternet, ['10.0.0.2'])).Any);
end;

procedure TNetworkMonitorTests.State_UnknownConnectivity;
begin
  Chk.IsTrue(StateOf(ncUnknown, ['10.0.0.2']).HasNetwork);
  Chk.IsFalse(StateOf(ncUnknown, []).HasNetwork);
end;

procedure TNetworkMonitorTests.Current_Reads;
begin
  var State := TNetworkMonitor.Current;
  { no address without a network, and no loopback or link-local among them }
  Chk.IsTrue(State.HasNetwork or (State.Connectivity = ncNone));
  for var Item in State.Addresses do
  begin
    Chk.IsTrue(Item.Adapter <> '');
    Chk.IsFalse(Item.Address.StartsWith('127.') or Item.Address.StartsWith('169.254.') or (Item.Address = '::1'), Item.Address);
  end;
  Chk.IsTrue(State.SameAddresses(TNetworkMonitor.Current));
end;

procedure TNetworkMonitorTests.Change_OnTheMainThread;
begin
  FSecond := StateOf(ncInternet, ['10.0.0.2']);
  Play;
  FMonitor.Active := True;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FCount > 0;
    end));
  Chk.IsTrue(FEventThread = MainThreadID);
  Chk.IsTrue(FChange.Restored);
  Chk.AreEqual('10.0.0.2', FChange.State.Addresses[0].Address);
  Pause(200);
  Chk.AreEqual(1, FCount);
end;

procedure TNetworkMonitorTests.Change_OnTheWorker;
begin
  FSecond := StateOf(ncInternet, []);
  Play;
  FMonitor.EventThread := etWorker;
  FMonitor.Active := True;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FCount > 0;
    end, 5000, False));
  Chk.IsFalse(FEventThread = MainThreadID);
end;

procedure TNetworkMonitorTests.SameState_NoEvent;
begin
  FSecond := StateOf(ncNone, []);
  Play;
  FMonitor.Active := True;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FReads > 1;
    end));
  Pause(100);
  Chk.AreEqual(0, FCount);
end;

procedure TNetworkMonitorTests.OffInsideTheEvent;
begin
  FSecond := StateOf(ncInternet, []);
  Play;
  FMonitor.OnChange := ChangedThenOff;
  FMonitor.EventThread := etWorker;
  FMonitor.Active := True;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FCount > 0;
    end));
  Chk.IsFalse(FMonitor.Active);
end;

{ on and off again and again leaves no thread and no handle }
procedure TNetworkMonitorTests.OnAndOff_LeaveNothing;
begin
  FMonitor.Active := True;
  FMonitor.Active := False;
  Sleep(200);
  var Handles := HandleCount;
  var Threads := ThreadCount;
  for var I := 1 to 20 do
  begin
    FMonitor.Active := True;
    FMonitor.Active := False;
  end;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := (HandleCount <= Handles + 6) and (ThreadCount <= Threads + 2);
    end), Format('handles %d, then %d; threads %d, then %d', [Handles, HandleCount, Threads, ThreadCount]));
end;
{$ENDREGION}

initialization
  RegisterTest(TNetworkMonitorTests);

end.
