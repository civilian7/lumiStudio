unit WmiTests;

{ TWmi: queries every Windows answers. Nothing is changed: WQL only reads. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Wmi,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TWmiTests = class(TTestCase)
  private
    procedure Fails(const AWql, ANamespace, AText: string);
  published
    procedure System_MatchesSysInfo;
    procedure Values_AreTyped;
    procedure Values_KeepNames;
    procedure ManyRows;
    procedure NothingFound_IsEmpty;
    procedure Arrays;
    procedure Errors_SayWhat;
    procedure Timeout;
    procedure FromAnyApartment;
    procedure Quoted;
    procedure MissingName_Raises;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Process,
  System.SysInfo,
  System.Variants,
  Winapi.ActiveX,
  Winapi.Windows;
{$ENDREGION}

{$REGION 'TWmiTests'}
procedure TWmiTests.System_MatchesSysInfo;
begin
  var Rows := TWmi.Query('SELECT BuildNumber, Caption FROM Win32_OperatingSystem');
  Chk.AreEqual(1, Length(Rows));
  Chk.AreEqual(Integer(TSysInfo.OS.BuildNumber), StrToInt(Rows[0].Text('BuildNumber')));
  Chk.IsTrue(Rows[0].Text('caption').StartsWith('Microsoft'), Rows[0].Text('Caption'));
end;

procedure TWmiTests.Values_AreTyped;
begin
  var Row := TWmi.Query('SELECT LastBootUpTime, TotalVisibleMemorySize, Primary, PlusProductID FROM Win32_OperatingSystem')[0];
  { this computer's time, as the uptime tells }
  var Booted: TDateTime := Row['LastBootUpTime'];
  Chk.IsTrue((Booted < Now) and (Booted > Now - 400), DateTimeToStr(Booted));
  Chk.IsTrue(VarType(Row['LastBootUpTime']) = varDate);

  Chk.IsTrue(VarType(Row['TotalVisibleMemorySize']) in [varUInt64, varInt64], VarTypeAsText(VarType(Row['TotalVisibleMemorySize'])));
  Chk.IsTrue(Abs(UInt64(Row['TotalVisibleMemorySize']) / 1024 - TSysInfo.Memory.TotalPhysical / 1024 / 1024) < 2);
  Chk.IsTrue(Boolean(Row['Primary']));

  Chk.IsTrue(Row.IsNull('PlusProductID'));
  Chk.AreEqual('', Row.Text('PlusProductID'));

  { a process's start in the time of this computer }
  Row := TWmi.Query('SELECT CreationDate, ProcessId FROM Win32_Process WHERE ProcessId = ' + GetCurrentProcessId.ToString)[0];
  Booted := Row['CreationDate'];
  Chk.IsTrue(Abs(Booted - Now) < 1 / 24, DateTimeToStr(Booted));
  Chk.AreEqual(Int64(GetCurrentProcessId), Int64(Row['ProcessId']));
end;

procedure TWmiTests.Values_KeepNames;
begin
  var Row := TWmi.Query('SELECT * FROM Win32_ComputerSystem')[0];
  Chk.IsTrue(Length(Row.Values) > 20, Length(Row.Values).ToString);
  for var Item in Row.Values do
    Chk.IsFalse(Item.Name.StartsWith('__'), Item.Name);
end;

procedure TWmiTests.ManyRows;
begin
  Chk.IsTrue(Abs(Length(TWmi.Query('SELECT Handle FROM Win32_Process')) - Length(TProcess.ListBasic)) < 40);
end;

procedure TWmiTests.NothingFound_IsEmpty;
begin
  Chk.AreEqual(0, Length(TWmi.Query('SELECT Name FROM Win32_Process WHERE Name = ' + TWmi.Quote('no such.exe'))));
end;

procedure TWmiTests.Arrays;
begin
  var Row := TWmi.Query('SELECT BiosCharacteristics, Version FROM Win32_BIOS')[0];
  Chk.IsTrue(VarIsArray(Row['BiosCharacteristics']) or Row.IsNull('BiosCharacteristics'));
  if VarIsArray(Row['BiosCharacteristics']) then
    Chk.IsTrue(Row.Text('BiosCharacteristics').Contains(', '), Row.Text('BiosCharacteristics'));
end;

procedure TWmiTests.Fails(const AWql, ANamespace, AText: string);
begin
  try
    TWmi.Query(AWql, ANamespace);
    Fail('no exception: ' + AWql);
  except
    on E: EWmi do
    begin
      Chk.IsTrue(E.ErrorCode <> 0);
      Chk.Contains(E.Message, AText);
    end;
  end;
end;

procedure TWmiTests.Errors_SayWhat;
begin
  Fails('SELECT FROM WHERE', WMI_NAMESPACE, 'SELECT FROM WHERE');
  Fails('SELECT * FROM No_Such_Class', WMI_NAMESPACE, 'No_Such_Class');
  Fails('SELECT NoSuchProperty FROM Win32_BIOS', WMI_NAMESPACE, 'NoSuchProperty');
  Fails('SELECT * FROM Win32_BIOS', 'ROOT\NoSuchNamespace', 'NoSuchNamespace');
  Fails('', WMI_NAMESPACE, 'WQL');
end;

procedure TWmiTests.Timeout;
begin
  try
    TWmi.Query('SELECT * FROM CIM_DataFile', WMI_NAMESPACE, 100);
    Fail('no exception');
  except
    on E: EWmi do
      Chk.AreEqual(ERROR_TIMEOUT, E.ErrorCode);
  end;
  { the next one is not held up }
  Chk.AreEqual(1, Length(TWmi.Query('SELECT Version FROM Win32_OperatingSystem')));
end;

procedure TWmiTests.FromAnyApartment;
begin
  for var Model in [COINIT_APARTMENTTHREADED, COINIT_MULTITHREADED, -1] do
  begin
    var Count := 0;
    var Worker := TThread.CreateAnonymousThread(
      procedure
      begin
        if Model >= 0 then
          CoInitializeEx(nil, Model);
        Count := Length(TWmi.Query('SELECT Version FROM Win32_OperatingSystem'));
        if Model >= 0 then
          CoUninitialize;
      end);
    Worker.FreeOnTerminate := False;
    try
      Worker.Start;
      Worker.WaitFor;
      Chk.AreEqual(1, Count, Model.ToString);
    finally
      Worker.Free;
    end;
  end;
end;

procedure TWmiTests.Quoted;
begin
  Chk.AreEqual('''C:\\a\''b''', TWmi.Quote('C:\a''b'));
  Chk.AreEqual(1, Length(TWmi.Query('SELECT Name FROM Win32_Directory WHERE Name = ' +
    TWmi.Quote(GetEnvironmentVariable('SystemRoot')))));
end;

procedure TWmiTests.MissingName_Raises;
begin
  var Row := TWmi.Query('SELECT Version FROM Win32_OperatingSystem')[0];
  Chk.WillRaise(
    procedure
    begin
      Row.Text('Versoin');
    end, EArgumentException);
end;
{$ENDREGION}

initialization
  RegisterTest(TWmiTests);

end.
