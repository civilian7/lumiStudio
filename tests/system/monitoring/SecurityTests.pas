unit SecurityTests;

{ TSecurityStatus, TFirewall, TStartupPrograms and TWindowsUpdates. Everything is only read: no rule, no startup entry
  and no setting of the computer is touched, and the search for updates does not ask a server. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Firewall,
  System.SecurityStatus,
  System.Startup,
  System.WindowsUpdates,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TSecurityTests = class(TTestCase)
  published
    procedure Health_Answers;
    procedure Products_AsManyAsWmi;
    procedure Products_OtherAreas_Raise;
    procedure Tpm_Answers;
    procedure BitLocker_SystemDrive;
    procedure BitLocker_BadDrive_Raises;
  end;

  TFirewallTests = class(TTestCase)
  published
    procedure Profiles_AsRegistrySays;
    procedure Rules_AreReadable;
    procedure RulesForPort_Fit;
    procedure CoversPort;
    procedure ProtocolText;
  end;

  TStartupTests = class(TTestCase)
  published
    procedure List_HasTheRunKey;
    procedure List_IsComplete;
    procedure FileOf_Commands;
  end;

  TWindowsUpdatesTests = class(TTestCase)
  published
    procedure RestartRequired_Answers;
    procedure History_NewestFirst;
    procedure Search_Offline;
    procedure Search_Cancelled_Aborts;
    procedure SearchAsync_TellsOnTheMainThread;
    procedure SearchAsync_Cancelled_SaysNothing;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Variants,
  System.Win.Registry,
  System.Wmi,
  Winapi.Windows,
  MonitoringHelp;
{$ENDREGION}

{$REGION 'TSecurityTests'}
procedure TSecurityTests.Health_Answers;
begin
  for var Area := Low(TSecurityArea) to High(TSecurityArea) do
  begin
    var Health := TSecurityStatus.Health(Area);
    if not TSecurityStatus.Supported then
      Chk.IsTrue(Health = shUnknown);
  end;
end;

procedure TSecurityTests.Products_AsManyAsWmi;
begin
  if not TSecurityStatus.Supported then
    Exit;
  var Items := TSecurityStatus.Products(saAntivirus);
  for var Product in Items do
  begin
    Chk.IsTrue(Product.Name <> '');
    Chk.IsTrue(Product.State <> spUnknown, Product.Name);
    Chk.IsTrue(Product.UpToDate <> sqUnknown, Product.Name);
  end;
  { as many by another way; the names there are not translated }
  Chk.AreEqual(Length(TWmi.Query('SELECT displayName FROM AntiVirusProduct', 'ROOT\SecurityCenter2')), Length(Items));
  for var Product in TSecurityStatus.Products(saFirewall) do
    Chk.IsTrue(Product.UpToDate = sqUnknown, Product.Name);
end;

procedure TSecurityTests.Products_OtherAreas_Raise;
begin
  Chk.WillRaise(
    procedure
    begin
      TSecurityStatus.Products(saAutoUpdate);
    end, EArgumentException);
end;

procedure TSecurityTests.Tpm_Answers;
begin
  var Info := TSecurityStatus.Tpm;
  Chk.IsTrue((Info.Present = sqYes) = (Info.Version <> ''), Info.Version);
end;

procedure TSecurityTests.BitLocker_SystemDrive;
begin
  var Drive := GetEnvironmentVariable('SystemDrive');
  var State := TSecurityStatus.BitLocker(Drive);
  Chk.IsTrue(State = TSecurityStatus.BitLocker(Drive + '\'));
  Chk.IsTrue(State <> blLocked, 'Windows runs from it');
end;

procedure TSecurityTests.BitLocker_BadDrive_Raises;
begin
  for var Name in ['', 'C', 'C:\Windows', '\\server\share', '1:'] do
  begin
    var Drive := Name;
    Chk.WillRaise(
      procedure
      begin
        TSecurityStatus.BitLocker(Drive);
      end, EArgumentException);
  end;
end;
{$ENDREGION}

{$REGION 'TFirewallTests'}
procedure TFirewallTests.Profiles_AsRegistrySays;
const
  { the private network is called "standard" there }
  KEYS: array[TFirewallProfile] of string = ('DomainProfile', 'StandardProfile', 'PublicProfile');
begin
  var Items := TFirewall.Profiles;
  Chk.AreEqual(3, Length(Items));
  var On := True;
  for var Item in Items do
  begin
    if Item.Active and not Item.Enabled then
      On := False;

    { a group policy goes before what is written here }
    var Registry := TRegistry.Create(KEY_READ);
    try
      Registry.RootKey := HKEY_LOCAL_MACHINE;
      if Registry.KeyExists('SOFTWARE\Policies\Microsoft\WindowsFirewall') then
        Continue;
      if Registry.OpenKeyReadOnly('SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\' + KEYS[Item.Profile]) and
        Registry.ValueExists('EnableFirewall') then
        Chk.AreEqual(Registry.ReadInteger('EnableFirewall') <> 0, Item.Enabled, KEYS[Item.Profile]);
    finally
      Registry.Free;
    end;
  end;
  Chk.AreEqual(On, TFirewall.Enabled);
end;

procedure TFirewallTests.Rules_AreReadable;
begin
  var Items := TFirewall.Rules;
  Chk.IsTrue(Length(Items) > 50, Length(Items).ToString);
  for var Item in Items do
  begin
    Chk.IsTrue(Item.Name <> '');
    Chk.IsFalse(Item.Group.StartsWith('@FirewallAPI.dll'), Item.Group);
  end;
end;

procedure TFirewallTests.RulesForPort_Fit;
begin
  for var Rule in TFirewall.RulesForPort(445) do
  begin
    Chk.IsTrue(Rule.Enabled and (Rule.Direction = fdIn), Rule.Name);
    Chk.IsTrue((Rule.Protocol = 6) or (Rule.Protocol = 256), Rule.Name);
    Chk.IsTrue(Rule.CoversPort(445), Rule.Name + ' ' + Rule.LocalPorts);
  end;
end;

procedure TFirewallTests.CoversPort;
begin
  var Rule := Default(TFirewallRule);
  Rule.Protocol := 6;
  Rule.LocalPorts := '80, 443,5000-5010,RPC';
  for var Port in [80, 443, 5000, 5005, 5010] do
    Chk.IsTrue(Rule.CoversPort(Port), Port.ToString);
  for var Port in [0, 81, 4999, 5011, 65535] do
    Chk.IsFalse(Rule.CoversPort(Port), Port.ToString);

  Rule.LocalPorts := '*';
  Chk.IsTrue(Rule.CoversPort(1));
  Rule.LocalPorts := 'RPC-EPMap';
  Chk.IsFalse(Rule.CoversPort(135));
  Rule.LocalPorts := '';
  Chk.IsFalse(Rule.CoversPort(80));
  Rule.Protocol := 256;
  Chk.IsTrue(Rule.CoversPort(80));
end;

procedure TFirewallTests.ProtocolText;
begin
  var Rule := Default(TFirewallRule);
  Rule.Protocol := 17;
  Chk.AreEqual('UDP', Rule.ProtocolText);
  Rule.Protocol := 256;
  Chk.AreEqual('*', Rule.ProtocolText);
  Rule.Protocol := 132;
  Chk.AreEqual('132', Rule.ProtocolText);
end;
{$ENDREGION}

{$REGION 'TStartupTests'}
procedure TStartupTests.List_HasTheRunKey;
begin
  var Names := TStringList.Create;
  var Registry := TRegistry.Create(KEY_READ);
  try
    Registry.RootKey := HKEY_CURRENT_USER;
    if Registry.OpenKeyReadOnly('Software\Microsoft\Windows\CurrentVersion\Run') then
      Registry.GetValueNames(Names);

    var Found := 0;
    for var Item in TStartupPrograms.List do
    begin
      if Item.Place <> spUserRun then
        Continue;
      Inc(Found);
      Chk.IsTrue(Names.IndexOf(Item.Name) >= 0, Item.Name);
      Chk.AreEqual(Registry.ReadString(Item.Name), Item.Command);
    end;
    { a value without a command is no program }
    Chk.IsTrue(Found <= Names.Count);
    if Names.Count > 0 then
      Chk.IsTrue(Found > 0);
  finally
    Registry.Free;
    Names.Free;
  end;
end;

procedure TStartupTests.List_IsComplete;
begin
  for var Item in TStartupPrograms.List do
  begin
    Chk.IsTrue(Item.Command <> '', Item.Name);
    Chk.IsFalse(Item.FileName.Contains('"') or Item.FileName.Contains('%'), Item.FileName);
    Chk.AreEqual(Item.Place in [spMachineRun, spMachineRun32, spMachineFolder], Item.ForAllUsers);
  end;
end;

procedure TStartupTests.FileOf_Commands;
begin
  var Windows := GetEnvironmentVariable('SystemRoot');
  Chk.AreEqual('C:\no such\a b.exe', TStartupPrograms.FileOf('"C:\no such\a b.exe" /min "x y"'));
  Chk.AreEqual('C:\no such\a b.exe', TStartupPrograms.FileOf('C:\no such\a b.exe /min'));
  Chk.AreEqual(Windows + '\notepad.exe', TStartupPrograms.FileOf('%SystemRoot%\notepad.exe a.txt'));
  Chk.AreEqual(Windows + '\notepad.exe', TStartupPrograms.FileOf(Windows + '\notepad a.txt'));
  Chk.AreEqual('rundll32.exe', TStartupPrograms.FileOf('rundll32.exe x.dll,Run'));
  Chk.AreEqual('', TStartupPrograms.FileOf(''));

  { a path with a blank and without quotes, as Windows takes it }
  var Folder := ScratchFolder + '\a b';
  ForceDirectories(Folder);
  TFileStream.Create(Folder + '\c d.exe', fmCreate).Free;
  Chk.AreEqual(Folder + '\c d.exe', TStartupPrograms.FileOf(Folder + '\c d.exe -x'));

  var Item := Default(TStartupProgram);
  Chk.IsFalse(Item.FileExists);
  Item.FileName := 'rundll32.exe';
  Chk.IsTrue(Item.FileExists);
  Item.FileName := Folder + '\none.exe';
  Chk.IsFalse(Item.FileExists);
end;
{$ENDREGION}

{$REGION 'TWindowsUpdatesTests'}
procedure TWindowsUpdatesTests.RestartRequired_Answers;
begin
  Chk.AreEqual(TWindowsUpdates.RestartRequired, TWindowsUpdates.RestartRequired);
end;

procedure TWindowsUpdatesTests.History_NewestFirst;
begin
  Chk.AreEqual(0, Length(TWindowsUpdates.History(0)));
  var Items := TWindowsUpdates.History(20);
  Chk.IsTrue(Length(Items) <= 20);
  for var I := 0 to High(Items) do
  begin
    Chk.IsTrue(Items[I].Title <> '');
    Chk.IsTrue(Items[I].Time < Now + 1 / 24, DateTimeToStr(Items[I].Time));
    if I > 0 then
      Chk.IsTrue(Items[I].Time <= Items[I - 1].Time);
  end;
end;

procedure TWindowsUpdatesTests.Search_Offline;
begin
  for var Item in TWindowsUpdates.Search(False) do
  begin
    Chk.IsTrue(Item.Title <> '');
    Chk.IsTrue(Item.MaxDownloadSize >= 0, Item.Title);
  end;
end;

procedure TWindowsUpdatesTests.Search_Cancelled_Aborts;
begin
  Chk.WillRaise(
    procedure
    begin
      TWindowsUpdates.Search(False,
        function: Boolean
        begin
          Result := True;
        end);
    end, EAbort);
end;

procedure TWindowsUpdatesTests.SearchAsync_TellsOnTheMainThread;
begin
  var Told := 0;
  var Thread: Cardinal := 0;
  var Search := TWindowsUpdates.SearchAsync(
    procedure(const ASearch: IUpdateSearch)
    begin
      Inc(Told);
      Thread := GetCurrentThreadId;
    end, False);
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := Told > 0;
    end, 120000));
  Chk.AreEqual(1, Told);
  Chk.AreEqual(Int64(MainThreadID), Int64(Thread));
  Chk.IsTrue(Search.State = usDone, Search.ErrorText);
end;

procedure TWindowsUpdatesTests.SearchAsync_Cancelled_SaysNothing;
begin
  var Told := 0;
  var Search := TWindowsUpdates.SearchAsync(
    procedure(const ASearch: IUpdateSearch)
    begin
      Inc(Told);
    end, False);
  Search.Cancel;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := Search.State <> usRunning;
    end, 120000));
  Chk.IsTrue(Search.State = usCancelled);
  WaitUntil(
    function: Boolean
    begin
      Result := Told > 0;
    end, 300);
  Chk.AreEqual(0, Told);
end;
{$ENDREGION}

initialization
  RegisterTest(TSecurityTests);
  RegisterTest(TFirewallTests);
  RegisterTest(TStartupTests);
  RegisterTest(TWindowsUpdatesTests);

end.
