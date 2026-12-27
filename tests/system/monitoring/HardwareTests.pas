unit HardwareTests;

{ TWifi, TShares, TBluetooth, TSysInfo.UsbDevices and .AudioDevices. Everything is only read. The networks in sight and the
  Wi-Fi connection are not asked for: Windows may ask the user for the location then. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Bluetooth,
  System.Shares,
  System.SysInfo,
  System.Wifi,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  THardwareTests = class(TTestCase)
  published
    procedure Wifi_AdaptersOrTheReason;
    procedure Shares_HaveIpc;
    procedure Shares_DetailsOnlyWhenKnown;
    procedure Shares_SessionsAndFiles_OrTheReason;
    procedure Bluetooth_RadiosAndDevices;
    procedure Usb_IsATree;
    procedure Usb_AsManyAsWmi;
    procedure Audio_OneDefaultEach;
  end;

implementation

{$REGION 'uses'}
uses
  System.Wmi,
  Winapi.Windows;
{$ENDREGION}

{$REGION 'THardwareTests'}
procedure THardwareTests.Wifi_AdaptersOrTheReason;
begin
  if TWifi.Available then
  begin
    for var Item in TWifi.Adapters do
      Chk.IsTrue(Item.Description <> '');
    Exit;
  end;

  { without Wi-Fi: no adapters, or an exception that says so - when the service is not running }
  try
    Chk.AreEqual(0, Length(TWifi.Adapters));
  except
    on E: EOSError do
      Chk.Contains(E.Message, 'WLAN AutoConfig');
  end;
end;

procedure THardwareTests.Shares_HaveIpc;
begin
  var Found := False;
  for var Item in TShares.List do
  begin
    Chk.IsTrue(Item.Name <> '');
    if not SameText(Item.Name, 'IPC$') then
      Continue;
    Found := True;
    Chk.IsTrue(Item.Kind = skIpc);
    Chk.IsTrue(Item.IsSystem and Item.Hidden);
  end;
  Chk.IsTrue(Found);
end;

procedure THardwareTests.Shares_DetailsOnlyWhenKnown;
begin
  for var Item in TShares.List do
  begin
    { an administrator gets them always; others on some versions of Windows }
    if TSysInfo.Session.IsElevated then
      Chk.IsTrue(Item.DetailsKnown, Item.Name);
    if not Item.DetailsKnown then
      Chk.AreEqual('', Item.Path);
    if Item.DetailsKnown and SameText(Item.Name, 'ADMIN$') then
      Chk.AreEqual(GetEnvironmentVariable('SystemRoot').ToUpper, Item.Path.ToUpper);
  end;
end;

procedure THardwareTests.Shares_SessionsAndFiles_OrTheReason;
begin
  if TSysInfo.Session.IsElevated then
  begin
    TShares.Sessions;
    TShares.OpenFiles;
    Exit;
  end;

  { not an empty list }
  for var Files in [False, True] do
  begin
    try
      if Files then
        TShares.OpenFiles
      else
        TShares.Sessions;
      Fail('no exception');
    except
      on E: EOSError do
        Chk.AreEqual(ERROR_ACCESS_DENIED, E.ErrorCode);
    end;
  end;
end;

procedure THardwareTests.Bluetooth_RadiosAndDevices;
begin
  var Radios := TBluetooth.Radios;
  for var Item in Radios do
    Chk.AreEqual(17, Item.Address.Length, Item.Address);

  if Radios = nil then
  begin
    Chk.WillRaise(
      procedure
      begin
        TBluetooth.Devices;
      end, EOSError);
    Exit;
  end;
  for var Item in TBluetooth.Devices do
    Chk.AreEqual(17, Item.Address.Length, Item.Address);
end;

procedure THardwareTests.Usb_IsATree;
begin
  var Items := TSysInfo.UsbDevices;
  for var I := 0 to High(Items) do
  begin
    Chk.IsTrue(Items[I].Name <> '', Items[I].InstanceId);
    if Items[I].Level = 0 then
      Continue;

    { the nearest one above it with a level less is its hub }
    var Above := I - 1;
    while Items[Above].Level >= Items[I].Level do
      Dec(Above);
    Chk.AreEqual(Items[I].Level - 1, Items[Above].Level);
    Chk.IsTrue(SameText(Items[Above].InstanceId, Items[I].ParentId), Items[I].InstanceId);
    Chk.IsTrue(Items[Above].IsHub, Items[Above].Name);
  end;
end;

procedure THardwareTests.Usb_AsManyAsWmi;
begin
  var Expected := 0;
  for var Row in TWmi.Query('SELECT DeviceID FROM Win32_PnPEntity WHERE DeviceID LIKE ' + TWmi.Quote('USB\%')) do
  begin
    if not Row.Text('DeviceID').ToUpper.Contains('&MI_') then
      Inc(Expected);
  end;
  Chk.AreEqual(Expected, Length(TSysInfo.UsbDevices));
end;

procedure THardwareTests.Audio_OneDefaultEach;
begin
  for var Input in [False, True] do
  begin
    var Ready := 0;
    var Standard := 0;
    for var Item in TSysInfo.AudioDevices do
    begin
      if Item.IsInput <> Input then
        Continue;
      Chk.IsTrue(Item.Id <> '');
      if Item.State = asReady then
        Inc(Ready);
      if Item.IsDefault then
      begin
        Inc(Standard);
        Chk.IsTrue(Item.State = asReady, Item.Name);
        Chk.IsTrue(Item.Name <> '');
      end;
    end;
    Chk.AreEqual(if Ready > 0 then 1 else 0, Standard);
  end;
end;
{$ENDREGION}

initialization
  RegisterTest(THardwareTests);

end.
