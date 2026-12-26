unit ServicesTests;

{ TServices and TServiceMonitor. Services are only looked at: starting and stopping are tried on one that refuses, as a
  program that is not elevated is refused. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Monitoring,
  System.Services,
  fpcunit,
  testregistry,
  TestChk,
  MonitoringHelp;
{$ENDREGION}

type
  TServicesTests = class(TTestCase)
  published
    procedure List_HasTheEventLog;
    procedure List_WithoutConfig_SaysItWasNotAsked;
    procedure List_NothingUnknownIsSilent;
    procedure Find_ReadsTheConfiguration;
    procedure Find_Missing;
    procedure Dependents_AllAndRunning;
    procedure WaitFor_TheStateItIsIn;
    procedure Stop_WithDependents_ChangesNothing;
    procedure Wait_EndsAtTheTimeout;
    procedure Wait_ProgressExtends;
    procedure Wait_HasAnEnd;
    procedure Wait_Pause;
    procedure Monitor_MissingService_Raises;
    procedure Monitor_NoService_Raises;
    procedure Monitor_OnAndOff_LeavesNoHandleOrThread;
  end;

implementation

const
  { runs on every Windows, cannot be stopped by anybody and has many dependents }
  RPC = 'RpcSs';

procedure TServicesTests.List_HasTheEventLog;
begin
  var Found := False;
  for var Item in TServices.List(False) do
  begin
    if SameText(Item.ServiceName, 'EventLog') then
    begin
      Found := True;
      Chk.IsTrue(Item.IsRunning);
      Chk.IsTrue(Item.Status.ProcessId <> 0);
      Chk.IsTrue(Item.DisplayName <> '');
    end;
  end;
  Chk.IsTrue(Found);
end;

procedure TServicesTests.List_WithoutConfig_SaysItWasNotAsked;
begin
  var Items := TServices.List(False);
  Chk.IsFalse(Items[0].ConfigKnown);
  Chk.IsTrue(Items[0].StartType = ssUnknown);
  Chk.IsTrue(Items[0].ConfigError = SERVICE_CONFIG_NOT_ASKED);
end;

procedure TServicesTests.List_NothingUnknownIsSilent;
begin
  var Known := 0;
  for var Item in TServices.List do
  begin
    Chk.IsTrue(Item.State <> svUnknown, Item.ServiceName);
    if Item.ConfigKnown then
    begin
      Inc(Known);
      Chk.IsTrue(Item.StartType <> ssUnknown, Item.ServiceName);
      Chk.IsTrue(Item.CommandLine <> '', Item.ServiceName);
      { the description comes from a resource file, which may be gone }
      Chk.IsTrue((Item.DescriptionError = 0) or (Item.Description = ''), Item.ServiceName);
    end
    else
      Chk.IsTrue(Item.StartType = ssUnknown, Item.ServiceName);
  end;
  Chk.IsTrue(Known > 50, Known.ToString);
end;

procedure TServicesTests.Find_ReadsTheConfiguration;
begin
  var Info: TServiceInfo;
  Chk.IsTrue(TServices.Find('lanmanworkstation', Info));
  Chk.IsTrue(Info.ConfigKnown);
  Chk.IsTrue(Info.StartType in [ssAutomatic, ssAutomaticDelayed, ssManual, ssDisabled]);
  Chk.Contains(Info.Account.ToUpper, 'NETWORKSERVICE');
  Chk.Contains(Info.CommandLine.ToLower, 'svchost.exe');
  Chk.IsTrue(Info.Description <> '');
  Chk.IsTrue(Length(Info.Dependencies) > 0);
end;

procedure TServicesTests.Find_Missing;
begin
  var Info: TServiceInfo;
  Chk.IsFalse(TServices.Find('LumiNoSuchService', Info));
  Chk.IsFalse(TServices.Exists('LumiNoSuchService'));
  Chk.IsTrue(TServices.Exists(RPC));

  try
    TServices.Status('LumiNoSuchService');
    Fail('no exception');
  except
    on E: EServiceError do
    begin
      Chk.AreEqual(1060, E.ErrorCode);
      Chk.Contains(E.Message, 'LumiNoSuchService');
    end;
  end;
end;

procedure TServicesTests.Dependents_AllAndRunning;
begin
  var All := TServices.Dependents('nsi');
  var Running := TServices.Dependents('nsi', True);
  Chk.IsTrue(Length(All) > 0);
  Chk.IsTrue(Length(Running) > 0);
  Chk.IsTrue(Length(Running) <= Length(All));
end;

procedure TServicesTests.WaitFor_TheStateItIsIn;
begin
  Chk.IsTrue(TServices.WaitFor(RPC, svRunning, 0));
  Chk.IsFalse(TServices.WaitFor(RPC, svStopped, 150));
end;

procedure TServicesTests.Stop_WithDependents_ChangesNothing;
begin
  { Windows gives nobody the right to stop this one, an administrator included }
  try
    TServices.Stop(RPC);
    Fail('no exception');
  except
    on E: EServiceError do
      Chk.AreEqual(5, E.ErrorCode);
  end;
  Chk.IsTrue(TServices.Status(RPC).State = svRunning);
end;

procedure TServicesTests.Wait_EndsAtTheTimeout;
begin
  var Waiting := TServiceWait.Start(1000, 5000);
  Chk.IsTrue(Waiting.Continues(0, 0, 5000));
  Chk.IsTrue(Waiting.Continues(0, 0, 5999));
  Chk.IsFalse(Waiting.Continues(0, 0, 6000));
end;

procedure TServicesTests.Wait_ProgressExtends;
begin
  var Waiting := TServiceWait.Start(1000, 0);
  Chk.IsTrue(Waiting.Continues(1, 3000, 0));
  Chk.IsTrue(Waiting.Continues(1, 3000, 2900));
  { the service said it goes on }
  Chk.IsTrue(Waiting.Continues(2, 3000, 2950));
  Chk.IsTrue(Waiting.Continues(2, 3000, 5900));
  { and then nothing any more }
  Chk.IsFalse(Waiting.Continues(2, 3000, 5950));
end;

procedure TServicesTests.Wait_HasAnEnd;
begin
  var Waiting := TServiceWait.Start(1000, 0);
  Chk.IsTrue(Waiting.Continues(1, 60000, 0));
  Chk.IsTrue(Waiting.Continues(2, 60000, 9999));
  Chk.IsFalse(Waiting.Continues(3, 60000, 10000));

  var Endless := TServiceWait.Start(Cardinal(-1), 0);
  Chk.IsTrue(Endless.Continues(0, 0, UInt64(1) shl 40));
end;

procedure TServicesTests.Wait_Pause;
begin
  Chk.AreEqual(100, Integer(TServiceWait.PauseMs(0)));
  Chk.AreEqual(300, Integer(TServiceWait.PauseMs(3000)));
  Chk.AreEqual(1000, Integer(TServiceWait.PauseMs(60000)));
end;

procedure TServicesTests.Monitor_MissingService_Raises;
begin
  var Monitor := TServiceMonitor.Create(nil);
  try
    Monitor.Services.Text := RPC + sLineBreak + 'LumiNoSuchService';
    Chk.WillRaise(
      procedure
      begin
        Monitor.Active := True;
      end, EServiceError);
    Chk.IsFalse(Monitor.Active);
  finally
    Monitor.Free;
  end;
end;

procedure TServicesTests.Monitor_NoService_Raises;
begin
  var Monitor := TServiceMonitor.Create(nil);
  try
    Chk.WillRaise(
      procedure
      begin
        Monitor.Active := True;
      end, EServiceError);
  finally
    Monitor.Free;
  end;
end;

procedure TServicesTests.Monitor_OnAndOff_LeavesNoHandleOrThread;
begin
  var Monitor := TServiceMonitor.Create(nil);
  try
    Monitor.Services.Text := RPC + sLineBreak + 'EventLog';
    var Handles := 0;
    var Threads := 0;
    for var I := 1 to 60 do
    begin
      Monitor.Active := True;
      Monitor.Active := False;
      if I = 10 then
      begin
        Handles := HandleCount;
        Threads := ThreadCount;
      end;
    end;
    { Windows keeps threads of its own for the callbacks }
    Chk.IsTrue(HandleCount <= Handles + 10, Format('handles %d, then %d', [Handles, HandleCount]));
    Chk.IsTrue(ThreadCount <= Threads + 4, Format('threads %d, then %d', [Threads, ThreadCount]));
  finally
    Monitor.Free;
  end;
end;

initialization
  RegisterTest(TServicesTests);

end.
