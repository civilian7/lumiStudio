unit FolderHostTests;

{ A file system shown to other programs. Everything lies in the test's own folder, and each test ends with a look at
  whether anything stayed behind. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.VirtualFiles,
  System.VirtualFiles.Folder,
  System.VirtualFiles.Zip,
  System.VirtualFiles.Host,
  FileSystemTests,
  testregistry,
  TestChk;
{$ENDREGION}

type
  THostTests = class(TDiskTestCase)
  private
    FMemory: IFileSystem;
    function Place: string;
    { what cmd prints }
    function Cmd(const ALine: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure OtherProgramsRead;
    procedure NamesOnDemand;
    procedure ReadOnlyForAll;
    procedure AsADrive;
    procedure AZipArchive;
    procedure ManyFiles;
    procedure FailsWithAnError;
    procedure InUseAtTheEnd;
    procedure Refusals;
    procedure EncryptedOnlyWhenAllowed;
    procedure AfterACrash;
  end;

function HostAsked: Boolean;
procedure HostAndDie;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

function HostAsked: Boolean;
begin
  Result := ParamStr(1) = '--host';
end;

{ --host <folder> <drive>: shows a file system, reads one file through it and is gone without a word }
procedure HostAndDie;
begin
  var LFiles: IFileSystem := TMemoryFileSystem.Create;
  LFiles.CreateFolder('/f');
  LFiles.WriteText('/f/a.txt', 'from the one that died');
  LFiles.WriteText('/b.txt', 'b');
  TFolderHost.Create(LFiles, ParamStr(2), ParamStr(3));
  ExecuteProcess(GetEnvironmentVariable('ComSpec'), '/c type "' + ParamStr(2) + '\f\a.txt" >nul');
  TerminateProcess(GetCurrentProcess, 78);
end;

function RunHidden(const ACommand: string): Cardinal;
begin
  var LStart := Default(TStartupInfo);
  LStart.cb := SizeOf(LStart);
  var LProcess := Default(TProcessInformation);
  var LCommand := ACommand;
  UniqueString(LCommand);
  Chk.IsTrue(CreateProcess(nil, PChar(LCommand), nil, nil, False, CREATE_NO_WINDOW, nil, nil, LStart, LProcess));
  try
    Chk.AreEqual(Int64(WAIT_OBJECT_0), Int64(WaitForSingleObject(LProcess.hProcess, 60000)));
    GetExitCodeProcess(LProcess.hProcess, Result);
  finally
    CloseHandle(LProcess.hThread);
    CloseHandle(LProcess.hProcess);
  end;
end;

function THostTests.Place: string;
begin
  Result := FFolder + '\shown';
end;

function THostTests.Cmd(const ALine: string): string;
begin
  { /u: what cmd's own commands print is UTF-16; so is type's, for a file in the code page }
  RunHidden('"' + GetEnvironmentVariable('ComSpec') + '" /u /c "(' + ALine + ') >"' + FFolder + '\out.txt" 2>&1"');
  Result := TFile.ReadAllText(FFolder + '\out.txt', TEncoding.Unicode).Trim;
end;

procedure THostTests.SetUp;
begin
  inherited;
  FMemory := TMemoryFileSystem.Create;
  FMemory.CreateFolder('/편지/빈 폴더');
  FMemory.WriteBytes('/a.txt', TEncoding.UTF8.GetBytes('hello'));
  FMemory.WriteBytes('/편지/b.txt', TEncoding.UTF8.GetBytes('below'));
  FMemory.WriteBytes('/large.bin', SomeBytes(5000001, 1));
  FMemory.WriteBytes('/none.txt', nil);
end;

procedure THostTests.TearDown;
begin
  FMemory := nil;
  TFolderHost.CleanUp(Place);
  inherited;
end;

procedure THostTests.OtherProgramsRead;
begin
  var LHost := TFolderHost.Create(FMemory, Place);
  try
    Chk.AreEqual('hello', Cmd('type "' + Place + '\a.txt"'));
    Chk.AreEqual('below', Cmd('type "' + Place + '\편지\b.txt"'));
    Chk.AreEqual('a.txt'#13#10'large.bin'#13#10'none.txt'#13#10'편지', Cmd('dir /b "' + Place + '"'));
    Chk.AreEqual('', Cmd('copy /b "' + Place + '\large.bin" "' + FFolder + '\copy.bin" >nul'));
    Chk.IsTrue(SameBytes(SomeBytes(5000001, 1), TFile.ReadAllBytes(FFolder + '\copy.bin')));
    Chk.AreEqual('', Cmd('type "' + Place + '\none.txt"'));
    { this program itself }
    Chk.IsTrue(SameBytes(SomeBytes(5000001, 1), TFile.ReadAllBytes(Place + '\large.bin')));
    var LShown: IFileSystem := TFolderFileSystem.Create(Place, [ffoReadOnly]);
    Chk.AreEqual(NamesOf(FMemory.ListAll), NamesOf(LShown.ListAll));
    Chk.AreEqual(FMemory.Info('/a.txt').Modified, LShown.Info('/a.txt').Modified, 0.01 / SecsPerDay);
    Chk.AreEqual('', LHost.LastProblem);
    Chk.IsTrue(LHost.Close);
    Chk.IsFalse(TDirectory.Exists(Place));
  finally
    LHost.Free;
  end;
end;

procedure THostTests.NamesOnDemand;
begin
  var LHost := TFolderHost.Create(FMemory, Place, '', [hoNamesOnDemand]);
  try
    Chk.AreEqual('below', Cmd('type "' + Place + '\편지\b.txt"'));
    Chk.AreEqual('b.txt'#13#10'빈 폴더', Cmd('dir /b "' + Place + '\편지"'));
    Chk.AreEqual('hello', Cmd('type "' + Place + '\a.txt"'));
    Cmd('echo x>"' + Place + '\편지\빈 폴더\new.txt"');
    Chk.AreEqual('', Cmd('dir /b "' + Place + '\편지\빈 폴더"'));
  finally
    LHost.Free;
  end;

  Chk.IsFalse(TDirectory.Exists(Place));
end;

procedure THostTests.ReadOnlyForAll;
begin
  var LHost := TFolderHost.Create(FMemory, Place);
  try
    Cmd('del /f "' + Place + '\a.txt" & del /f /q "' + Place + '\편지\*"');
    Cmd('ren "' + Place + '\a.txt" z.txt');
    Cmd('move "' + Place + '\a.txt" "' + FFolder + '\a.txt"');
    Cmd('attrib -r "' + Place + '\a.txt" & echo x>"' + Place + '\a.txt"');
    Cmd('echo x>"' + Place + '\new.txt" & echo x>"' + Place + '\편지\new.txt" & md "' + Place + '\newdir"');
    Cmd('rd /s /q "' + Place + '\편지"');
    Chk.AreEqual('a.txt'#13#10'large.bin'#13#10'none.txt'#13#10'편지', Cmd('dir /b "' + Place + '"'));
    Chk.AreEqual('b.txt'#13#10'빈 폴더', Cmd('dir /b "' + Place + '\편지"'));
    Chk.AreEqual('hello', Cmd('type "' + Place + '\a.txt"'));
  finally
    LHost.Free;
  end;

  Chk.IsFalse(TDirectory.Exists(Place));
end;

procedure THostTests.AsADrive;
begin
  var LDrives := GetLogicalDrives;
  var LHost := TFolderHost.Create(FMemory, Place, TFolderHost.FreeDrive);
  try
    Chk.AreEqual(2, Length(LHost.Drive));
    Chk.AreEqual('hello', Cmd('type ' + LHost.Drive + '\a.txt'));
    Chk.AreEqual('below', Cmd('cd /d ' + LHost.Drive + '\편지 && type b.txt'));
    Refuses(ffExists, procedure begin TFolderHost.Create(FMemory, FFolder + '\other', LHost.Drive).Free; end, 'taken');
    Chk.IsFalse(TDirectory.Exists(FFolder + '\other'));
  finally
    LHost.Free;
  end;

  Chk.AreEqual(Int64(LDrives), Int64(GetLogicalDrives));
  Chk.IsFalse(TDirectory.Exists(Place));
end;

procedure THostTests.AZipArchive;
begin
  var LZip: IFileSystem := TZipFileSystem.Create(FFolder + '\a.zip', [zfoCreate]);
  LZip.WriteBytes('/text.txt', SomeText(3000000, 3));
  LZip.Commit;
  LZip := nil;
  var LHost := TFolderHost.Create(TZipFileSystem.Create(FFolder + '\a.zip', [zfoReadOnly]), Place);
  try
    Cmd('copy /b "' + Place + '\text.txt" "' + FFolder + '\copy.txt" >nul');
    Chk.IsTrue(SameBytes(SomeText(3000000, 3), TFile.ReadAllBytes(FFolder + '\copy.txt')));
  finally
    LHost.Free;
  end;

  Chk.AreEqual(3, Length(TDirectory.GetFiles(FFolder)), 'the archive, the copy and what cmd printed');
end;

procedure THostTests.ManyFiles;
begin
  FMemory.CreateFolder('/many');
  { deeper than 260 letters }
  var LDeep := '/' + StringOfChar('d', 100) + '/' + StringOfChar('e', 100) + '/' + StringOfChar('f', 100);
  FMemory.CreateFolder(LDeep);
  FMemory.WriteText(LDeep + '/x.txt', 'deep');
  for var I := 1 to 3000 do
  begin
    FMemory.WriteText('/many/' + I.ToString + '.txt', I.ToString);
  end;

  var LHost := TFolderHost.Create(FMemory, Place);
  try
    Chk.AreEqual(3000, Length(TDirectory.GetFiles(Place + '\many')));
    Chk.AreEqual('deep', TFile.ReadAllText('\\?\' + Place + LDeep.Replace('/', '\') + '\x.txt'));
    Chk.AreEqual('2999', TFile.ReadAllText(Place + '\many\2999.txt'));
  finally
    LHost.Free;
  end;

  Chk.IsFalse(TDirectory.Exists(Place));
end;

procedure THostTests.FailsWithAnError;
begin
  { a damaged file: the program gets an error, soon, and nothing false }
  var LZip: IFileSystem := TZipFileSystem.Create(FFolder + '\a.zip', [zfoCreate]);
  LZip.WriteBytes('/bad.bin', SomeBytes(100000, 3));
  LZip.WriteText('/good.txt', 'good');
  LZip.Commit;
  LZip := nil;
  var LBytes := TFile.ReadAllBytes(FFolder + '\a.zip');
  LBytes[50000] := LBytes[50000] xor 1;
  TFile.WriteAllBytes(FFolder + '\a.zip', LBytes);

  var LHost := TFolderHost.Create(TZipFileSystem.Create(FFolder + '\a.zip'), Place);
  try
    var LStart := GetTickCount64;
    Chk.WillRaise(procedure begin TFile.ReadAllBytes(Place + '\bad.bin'); end, Exception);
    Chk.IsTrue(GetTickCount64 - LStart < 20000);
    Chk.IsTrue(LHost.LastProblem <> '');
    Chk.AreEqual('good', TFile.ReadAllText(Place + '\good.txt'));
  finally
    LHost.Free;
  end;

  Chk.IsFalse(TDirectory.Exists(Place));
end;

procedure THostTests.InUseAtTheEnd;
begin
  var LHost := TFolderHost.Create(FMemory, Place);
  try
    Cmd('type "' + Place + '\a.txt"');
    { shared with readers, not with one that deletes }
    var LStream := TFileStream.Create(Place + '\a.txt', fmOpenRead or fmShareDenyWrite);
    try
      Chk.IsFalse(LHost.Close);
      Chk.IsFalse(TFolderHost.CleanUp(Place), 'still open');
    finally
      LStream.Free;
    end;

    Chk.IsTrue(TFolderHost.CleanUp(Place));
    Chk.IsFalse(TDirectory.Exists(Place));
  finally
    LHost.Free;
  end;
end;

procedure THostTests.Refusals;
begin
  ForceDirectories(Place);
  TFile.WriteAllText(Place + '\mine.txt', 'mine');
  Refuses(ffExists, procedure begin TFolderHost.Create(FMemory, Place).Free; end, 'not empty');
  Chk.IsFalse(TFolderHost.CleanUp(Place), 'not a host''s');
  Chk.AreEqual('mine', TFile.ReadAllText(Place + '\mine.txt'));
  TDirectory.Delete(Place, True);
  Refuses(ffNotFound, procedure begin TFolderHost.Create(FMemory, Place + '\a\b').Free; end, 'nothing above');
  Refuses(ffName, procedure begin TFolderHost.Create(FMemory, Place, '1').Free; end, 'drive');
  Refuses(ffExists, procedure begin TFolderHost.Create(FMemory, Place, Copy(FFolder, 1, 1)).Free; end, 'drive in use');
  Chk.IsFalse(TDirectory.Exists(Place));

  var LHost := TFolderHost.Create(FMemory, Place);
  try
    Refuses(ffBusy, procedure begin TFolderHost.Create(FMemory, Place).Free; end, 'twice');
    Refuses(ffUnsupported, procedure begin TFolderHost.Create(FMemory, Place + '\편지\x').Free; end, 'inside another');
    Chk.IsFalse(TFolderHost.CleanUp(Place), 'it is running');
    Chk.AreEqual('hello', Cmd('type "' + Place + '\a.txt"'));
  finally
    LHost.Free;
  end;
end;

procedure THostTests.EncryptedOnlyWhenAllowed;
begin
  var LZip: IFileSystem := TZipFileSystem.Create(FFolder + '\a.zip', [zfoCreate]);
  LZip.WriteText('/a.txt', 'a');
  LZip.Commit;
  LZip := nil;
  { the flag of the entry }
  var LBytes := TFile.ReadAllBytes(FFolder + '\a.zip');
  for var I := 0 to Length(LBytes) - 10 do
  begin
    if PCardinal(@LBytes[I])^ = $04034B50 then
    begin
      LBytes[I + 6] := LBytes[I + 6] or 1;
    end
    else if PCardinal(@LBytes[I])^ = $02014B50 then
    begin
      LBytes[I + 8] := LBytes[I + 8] or 1;
    end;
  end;

  TFile.WriteAllBytes(FFolder + '\a.zip', LBytes);
  Refuses(ffLocked, procedure begin TFolderHost.Create(TZipFileSystem.Create(FFolder + '\a.zip'), Place).Free; end);
  Chk.IsFalse(TDirectory.Exists(Place));
  TFolderHost.Create(TZipFileSystem.Create(FFolder + '\a.zip'), Place, '', [hoAllowDecrypted]).Free;
end;

procedure THostTests.AfterACrash;
begin
  var LDrive := TFolderHost.FreeDrive;
  Chk.AreEqual(78, Integer(RunHidden('"' + ParamStr(0) + '" --host "' + Place + '" ' + LDrive)));
  Chk.IsTrue(TDirectory.Exists(Place), 'it is still there');
  Chk.IsTrue(TFolderHost.CleanUp(Place));
  Chk.IsFalse(TDirectory.Exists(Place));
  Chk.AreEqual(LDrive, TFolderHost.FreeDrive, 'the letter is free again');

  { the next host clears it away itself }
  RunHidden('"' + ParamStr(0) + '" --host "' + Place + '" ' + LDrive);
  var LHost := TFolderHost.Create(FMemory, Place, LDrive);
  try
    Chk.AreEqual('hello', Cmd('type ' + LDrive + '\a.txt'));
  finally
    LHost.Free;
  end;

  Chk.AreEqual(LDrive, TFolderHost.FreeDrive);
  Chk.IsFalse(TDirectory.Exists(Place));
end;

initialization
  RegisterTest(THostTests);

end.
