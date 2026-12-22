/// <summary>System.SysInfo: the machine's facts read without WMI - each read answers and makes sense.</summary>
unit SysInfoTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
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
  end;

implementation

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
  Chk.IsTrue(Said.Contains('lumi-no-such-library.dll'), 'the library: ' + Said);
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

initialization
  RegisterTest(TSysInfoTests);

end.
