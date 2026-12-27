/// <summary>System.SysInfo: the machine's facts read without WMI - each read answers and makes sense.</summary>
unit SysInfoTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Json,
  fpcunit,
  testregistry,
  TestChk,
  System.SysInfo;
{$ENDREGION}

type
  TSysInfoTests = class(TTestCase)
  published
    procedure GetFileVersion_WithoutVersionInfo_IsMinusOne;
    procedure DelayedImport_Missing_NamesWhatIsMissing;
    procedure Os_Windows10OrLater;
    procedure Cpu_HasCores;
    procedure Memory_Consistent;
    procedure Drives_SystemDriveReady;
    procedure Session_HasComputerAndUser;
    procedure EveryList_Answers;
    procedure ToJson_LeavesOutWhoItIs;
    procedure ToJson_PersonalAndParts;
  end;

implementation

{$REGION 'uses'}
uses
  Win32.System.Threading;
{$ENDREGION}

procedure TSysInfoTests.Os_Windows10OrLater;
begin
  var Os := TSysInfo.OS;
  Chk.IsTrue(Os.MajorVersion >= 10, 'Windows 10 or later: ' + Os.VersionText);
  Chk.IsTrue(Os.BuildNumber > 10000, 'build ' + IntToStr(Os.BuildNumber));
  Chk.IsTrue(Os.Is64Bit);
  Chk.IsTrue(Os.ProductName <> '', 'the product name');
end;

procedure TSysInfoTests.Cpu_HasCores;
begin
  var Cpu := TSysInfo.Cpu;
  Chk.IsTrue(Cpu.LogicalCount >= 1);
  Chk.IsTrue(Cpu.PhysicalCores >= 1);
  Chk.IsTrue(Cpu.LogicalCount >= Cpu.PhysicalCores, 'logical processors are at least the cores');
  Chk.IsTrue(Cpu.Name <> '', 'the processor''s name');
end;

procedure TSysInfoTests.Memory_Consistent;
begin
  var Memory := TSysInfo.Memory;
  Chk.IsTrue(Memory.TotalPhysical > 0);
  Chk.IsTrue(Memory.AvailPhysical <= Memory.TotalPhysical);
  Chk.IsTrue(Memory.LoadPercent <= 100);
end;

procedure TSysInfoTests.Drives_SystemDriveReady;
begin
  var SystemRoot := IncludeTrailingPathDelimiter(ExtractFileDrive(GetEnvironmentVariable('SystemRoot')));
  var Found := False;
  for var Drive in TSysInfo.Drives do
    if SameText(Drive.Root, SystemRoot) then
    begin
      Found := True;
      Chk.IsTrue(Drive.IsReady, SystemRoot + ' ready');
      Chk.IsTrue(Drive.TotalBytes > Drive.FreeBytes, 'free below the total');
      Chk.IsTrue(Drive.FileSystem <> '', 'its file system');
    end;
  Chk.IsTrue(Found, 'the system drive ' + SystemRoot + ' is listed');
end;

procedure TSysInfoTests.Session_HasComputerAndUser;
begin
  var Session := TSysInfo.Session;
  Chk.IsTrue(Session.ComputerName <> '');
  Chk.IsTrue(Session.UserName <> '');
end;

procedure TSysInfoTests.EveryList_Answers;
begin
  { each read returns without raising; most machines have one of each }
  TSysInfo.Machine;
  TSysInfo.Displays;
  TSysInfo.Gpus;
  TSysInfo.Monitors;
  TSysInfo.StorageDevices;
  TSysInfo.Printers;
  TSysInfo.Power;
  TSysInfo.Performance;
  Chk.IsTrue(Length(TSysInfo.NetAdapters) > 0, 'a network adapter (the loopback at least)');
  Chk.IsTrue(Length(TSysInfo.Devices) > 0, 'devices');
  Chk.IsTrue(Length(TSysInfo.InstalledPrograms) > 0, 'installed programs');
end;

procedure MissingLibrary; stdcall; external 'lumi-no-such-library.dll' delayed;
procedure MissingFunction; stdcall; external 'kernel32.dll' name 'LumiNoSuchFunction' delayed;

{ was "External exception C06D007E" alone }
procedure TSysInfoTests.DelayedImport_Missing_NamesWhatIsMissing;
begin
  var Said := '';
  try
    MissingLibrary;
  except
    on E: EExternalException do
      Said := E.Message;
  end;
  Chk.IsTrue(Said.Contains('lumi-no-such-library.dll') and Said.Contains('MissingLibrary'), 'the library: ' + Said);
  { rtlwinx.fpl's own declaration, of a DLL no Windows has: called in the package, it does not keep that from loading }
  Said := '';
  try
    GetCurrentThreadEffectiveToken;
  except
    on E: EExternalException do
      Said := E.Message;
  end;
  Chk.IsTrue(Said.Contains('forceinline.dll') and Said.Contains('GetCurrentThreadEffectiveToken'), 'a package''s: ' + Said);
  Said := '';
  try
    MissingFunction;
  except
    on E: EExternalException do
      Said := E.Message;
  end;
  Chk.IsTrue(Said.Contains('LumiNoSuchFunction') and Said.Contains('kernel32.dll'), 'the function: ' + Said);
end;

{ was $FFFFFFF: read as version 4095.65535 (2026-12-22) }
procedure TSysInfoTests.GetFileVersion_WithoutVersionInfo_IsMinusOne;
begin
  var Missing: string := ExtractFilePath(ParamStr(0)) + 'no-such-file.exe';
  Chk.IsTrue(GetFileVersion(Missing) = Cardinal(-1), 'a Unicode name');
  Chk.IsTrue(GetFileVersion(AnsiString(Missing)) = Cardinal(-1), 'an Ansi name');
end;

procedure TSysInfoTests.ToJson_LeavesOutWhoItIs;
begin
  var Text := TSysInfo.ToJson;
  var Json := TJsonObject.Parse(Text) as TJsonObject;
  try
    Chk.AreEqual(Integer(TSysInfo.OS.BuildNumber), StrToInt(Json.O['os'].S['version'].Split(['.'])[2]));
    Chk.IsTrue(Json.A['omitted'].Count > 10);
    Chk.IsFalse(Json.O['session'].Contains('user'));
    Chk.IsTrue(Json.A['programs'].Count > 0);
  finally
    Json.Free;
  end;

  { not anywhere in it, whatever the field }
  var Session := TSysInfo.Session;
  var Machine := TSysInfo.Machine;
  var Secrets: TArray<string> := [Session.ComputerName, Machine.Uuid];
  for var Adapter in TSysInfo.NetAdapters do
    Secrets := Secrets + [Adapter.MacAddress] + Adapter.IpAddresses;
  for var Disk in TSysInfo.StorageDevices do
    Secrets := Secrets + [Disk.SerialNumber];
  for var Secret in Secrets do
  begin
    if Secret.Length > 5 then
      Chk.IsFalse(Text.ToUpper.Contains('"' + Secret.ToUpper + '"'), Secret);
  end;
  Chk.IsFalse(Text.ToUpper.Contains('\\USERS\\'), 'a folder of the user');
end;

procedure TSysInfoTests.ToJson_PersonalAndParts;
begin
  var Json := TJsonObject.Parse(TSysInfo.ToJson([sipSession, sipNetwork], True)) as TJsonObject;
  try
    Chk.AreEqual(TSysInfo.Session.UserName, Json.O['session'].S['user']);
    Chk.IsFalse(Json.Contains('omitted'));
    Chk.IsFalse(Json.Contains('os'));
    Chk.IsTrue(Json.A['network'].Count > 0);
  finally
    Json.Free;
  end;
end;

initialization
  RegisterTest(TSysInfoTests);

end.
