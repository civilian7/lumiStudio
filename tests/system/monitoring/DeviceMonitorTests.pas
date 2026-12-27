unit DeviceMonitorTests;

{ TDeviceMonitor. A device cannot be plugged in by a test: the devices there are read, and the notices are played to the
  table the monitor keeps. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DeviceMonitor,
  fpcunit,
  testregistry,
  TestChk,
  MonitoringHelp;
{$ENDREGION}

type
  TDeviceMonitorTests = class(TTestCase)
  private
    FMonitor: TDeviceMonitor;
    FTable: TMonitoredDeviceTable;
    { what the played reader finds as the drive's letter }
    FLetter: string;
    FTrace: TEventTrace;
    function  Played(AKind: TMonitoredDeviceKind; const AInterfacePath: string): TMonitoredDevice;
    procedure Connected(const ADevice: TMonitoredDevice);
    procedure Disconnected(const ADevice: TMonitoredDevice);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Devices_SystemDrive;
    procedure Devices_AllKinds;
    procedure Table_ConnectAndDisconnect;
    procedure Table_KnownDevice_NoEvent;
    procedure Table_DriveWaitsForTheLetter;
    procedure Table_DriveWithoutLetter_IsTold;
    procedure Table_DriveGoneWhileWaiting;
    procedure NoKind_Raises;
    procedure OnAndOff_LeaveNothing;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

{$REGION 'TDeviceMonitorTests'}
procedure TDeviceMonitorTests.SetUp;
begin
  inherited;
  FLetter := '';
  FTrace := TEventTrace.Create;
  FTable := TMonitoredDeviceTable.Create(Played);
  FMonitor := TDeviceMonitor.Create(nil);
end;

procedure TDeviceMonitorTests.TearDown;
begin
  FreeAndNil(FMonitor);
  FreeAndNil(FTable);
  FreeAndNil(FTrace);
  inherited;
end;

function TDeviceMonitorTests.Played(AKind: TMonitoredDeviceKind; const AInterfacePath: string): TMonitoredDevice;
begin
  Result := Default(TMonitoredDevice);
  Result.Kind := AKind;
  Result.InterfacePath := AInterfacePath;
  Result.Name := AInterfacePath;
  if FLetter <> '' then
    Result.Paths := [FLetter];
end;

procedure TDeviceMonitorTests.Connected(const ADevice: TMonitoredDevice);
begin
  FTrace.Add('+' + ADevice.Name + string.Join(',', ADevice.Paths));
end;

procedure TDeviceMonitorTests.Disconnected(const ADevice: TMonitoredDevice);
begin
  FTrace.Add('-' + ADevice.Name);
end;

procedure TDeviceMonitorTests.Devices_SystemDrive;
begin
  var System := GetEnvironmentVariable('SystemDrive') + '\';
  var Found := False;
  for var Device in TDeviceMonitor.Devices([dkDrive]) do
  begin
    Chk.IsTrue(Device.Kind = dkDrive);
    for var Path in Device.Paths do
      Found := Found or SameText(Path, System);
  end;
  Chk.IsTrue(Found, System);
end;

procedure TDeviceMonitorTests.Devices_AllKinds;
begin
  for var Device in TDeviceMonitor.Devices([dkUsb, dkSerialPort, dkDrive, dkHid]) do
  begin
    Chk.AreEqual(0, Integer(Device.DetailError), Device.InterfacePath);
    Chk.IsTrue(Device.InstanceId <> '', Device.InterfacePath);
    Chk.IsTrue(Device.Name <> '', Device.InstanceId);
    if Device.Kind = dkSerialPort then
      Chk.IsTrue(Device.PortName <> '', Device.InstanceId);
    if (Device.Kind = dkUsb) and Device.InstanceId.StartsWith('USB\VID_', True) then
      Chk.AreEqual(Device.InstanceId.Substring(8, 4).ToUpper, IntToHex(Device.VendorId, 4));
  end;
end;

procedure TDeviceMonitorTests.Table_ConnectAndDisconnect;
begin
  FTable.Arrived(dkUsb, 'one', 0, Connected);
  { Windows writes the path in another case }
  FTable.Removed('ONE', Disconnected);
  Chk.AreEqual('+one|-one', FTrace.Text);
end;

procedure TDeviceMonitorTests.Table_KnownDevice_NoEvent;
begin
  FTable.Add(Played(dkUsb, 'one'));
  FTable.Arrived(dkUsb, 'ONE', 0, Connected);
  Chk.AreEqual(0, FTrace.Count);
  FTable.Removed('two', Disconnected);
  Chk.AreEqual(0, FTrace.Count);
end;

procedure TDeviceMonitorTests.Table_DriveWaitsForTheLetter;
begin
  FTable.Arrived(dkDrive, 'disk', 1000, Connected);
  Chk.AreEqual(0, FTrace.Count);
  Chk.IsTrue(FTable.CheckWaiting(1200, Connected) < 1000);
  Chk.AreEqual(0, FTrace.Count);

  FLetter := 'E:\';
  Chk.IsTrue(FTable.CheckWaiting(1400, Connected) = INFINITE);
  Chk.IsTrue(FTrace.Has('+diskE:\'), FTrace.Text);
  FTable.Removed('disk', Disconnected);
  Chk.AreEqual(2, FTrace.Count);
end;

procedure TDeviceMonitorTests.Table_DriveWithoutLetter_IsTold;
begin
  FTable.Arrived(dkDrive, 'disk', 1000, Connected);
  Chk.IsTrue(FTable.CheckWaiting(60000, Connected) = INFINITE);
  Chk.IsTrue(FTrace.Has('+disk'), FTrace.Text);
end;

procedure TDeviceMonitorTests.Table_DriveGoneWhileWaiting;
begin
  { it was never told: neither is its end }
  FTable.Arrived(dkDrive, 'disk', 1000, Connected);
  FTable.Removed('disk', Disconnected);
  Chk.IsTrue(FTable.CheckWaiting(60000, Connected) = INFINITE);
  Chk.AreEqual(0, FTrace.Count);
end;

procedure TDeviceMonitorTests.NoKind_Raises;
begin
  FMonitor.Kinds := [];
  Chk.WillRaise(
    procedure
    begin
      FMonitor.Active := True;
    end, EDeviceMonitor);
  Chk.IsFalse(FMonitor.Active);
end;

{ on and off again and again leaves no thread and no handle }
procedure TDeviceMonitorTests.OnAndOff_LeaveNothing;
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
  RegisterTest(TDeviceMonitorTests);

end.
