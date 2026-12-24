unit Win32NamesTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows,
  Winapi.TlHelp32,
  Winapi.ShlObj,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TWin32NamesTests = class(TTestCase)
  published
    { TProcessEntry32 was the ANSI record and Process32First was not there (2026-12-24) }
    procedure Processes;
    procedure Modules;
    { it was the ANSI block }
    procedure EnvironmentBlock;
    { the RTL's own, that reads the ANSI block }
    procedure EnvironmentOfTheRtl;
    procedure Types;
  end;

implementation

procedure TWin32NamesTests.Processes;
begin
  var Entry: TProcessEntry32;
  Chk.AreEqual(SizeOf(TProcessEntry32W), SizeOf(Entry), 'the record');
  Entry.dwSize := SizeOf(Entry);
  var Snapshot := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  try
    var Name := '';
    var More := Process32First(Snapshot, Entry);
    while More do
    begin
      if Entry.th32ProcessID = GetCurrentProcessId then
        Name := PChar(@Entry.szExeFile[0]);
      More := Process32Next(Snapshot, Entry);
    end;
    Chk.AreEqual(ExtractFileName(ParamStr(0)).ToLower, Name.ToLower, 'this process');
  finally
    CloseHandle(Snapshot);
  end;
end;

procedure TWin32NamesTests.Modules;
begin
  var Entry: TModuleEntry32;
  Chk.AreEqual(SizeOf(TModuleEntry32W), SizeOf(Entry), 'the record');
  Entry.dwSize := SizeOf(Entry);
  var Snapshot := CreateToolhelp32Snapshot(TH32CS_SNAPMODULE, GetCurrentProcessId);
  try
    Chk.IsTrue(Module32First(Snapshot, Entry), 'the first');
    Chk.AreEqual(ExtractFileName(ParamStr(0)).ToLower, string(PChar(@Entry.szModule[0])).ToLower, 'the program');
    Chk.IsTrue(Module32Next(Snapshot, Entry), 'the next');
  finally
    CloseHandle(Snapshot);
  end;
end;

procedure TWin32NamesTests.EnvironmentBlock;
begin
  SetEnvironmentVariable('LUMI_NAMES_TEST', '한글');
  var Block := GetEnvironmentStrings;
  try
    var Found := False;
    var Line: PChar := Block;
    while Line^ <> #0 do
    begin
      if string(Line) = 'LUMI_NAMES_TEST=한글' then
        Found := True;
      Inc(Line, StrLen(Line) + 1);
    end;
    Chk.IsTrue(Found, 'the variable, in Unicode');
  finally
    FreeEnvironmentStrings(Block);
  end;
end;

procedure TWin32NamesTests.EnvironmentOfTheRtl;
begin
  Chk.IsTrue(GetEnvironmentVariableCount > 5, 'the count');
  Chk.IsTrue(GetEnvironmentString(1) <> '', 'the first');
end;

procedure TWin32NamesTests.Types;
begin
  var Link: IShellLink := nil;
  var Wide: IShellLinkW := Link;
  Chk.IsTrue(Wide = nil, 'IShellLink');
  Chk.AreEqual(Integer(SHARD_PATHW), Integer(SHARD_PATH), 'SHARD_PATH');
  var Pick: FONTENUMPROC := nil;
  Chk.IsTrue(not Assigned(Pick), 'FONTENUMPROC');
end;

initialization
  RegisterTest(TWin32NamesTests);

end.
