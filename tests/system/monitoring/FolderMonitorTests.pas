unit FolderMonitorTests;

{ TFolderMonitor, on folders under out\scratch\monitoring-test }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Monitoring,
  System.FolderMonitor,
  fpcunit,
  testregistry,
  TestChk,
  MonitoringHelp;
{$ENDREGION}

type
  TFolderMonitorTests = class(TTestCase)
  private
    FFolder: string;
    FMonitor: TFolderMonitor;
    FSlow: Boolean;
    FTrace: TEventTrace;
    procedure Changed(ASender: TObject; const AChange: TFolderChange);
    procedure Failed(ASender: TObject; ACode: Cardinal; const AMessage: string);
    procedure Overflowed(ASender: TObject);
    procedure Restored(ASender: TObject);
    procedure Expect(const ALines: string);
    procedure ExpectLine(const ALine: string; ATimeoutMs: Cardinal = 5000);
    procedure WriteText(const ARelative: string; const AText: string = 'text');
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure CreateChangeDelete;
    procedure ManyWrites_OneChange;
    procedure Rename_PairsTheNames;
    procedure RenameChainAndSaveThroughATemporary;
    procedure CreatedAndDeleted_SaysNothing;
    procedure WithoutDelay_EachChange;
    procedure Subfolders_OnAndOff;
    procedure RenamedFolder_MovesWhatWaits;
    procedure Filter_SeveralMasks;
    procedure Overflow_IsTold;
    procedure LongPath;
    procedure FolderDeletedAndMadeAgain;
    procedure FolderRenamed_IsLost;
    procedure MissingFolder_Raises;
    procedure ConsoleWithoutALoop;
    procedure OnAndOff_LeavesNoHandleOrThread;
    procedure FormFile_StartsWhenLoaded;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Winapi.Windows;
{$ENDREGION}

{ the \\?\ paths, past what the runtime's own calls take }
function MakeLongFolder(const APath: string): Boolean;
begin
  for var I := 5 to APath.Length do
  begin
    if APath[I] = '\' then
      CreateDirectoryW(PWideChar(APath.Substring(0, I - 1)), nil);
  end;
  Result := GetFileAttributesW(PWideChar(APath)) <> INVALID_FILE_ATTRIBUTES;
end;

procedure WriteLong(const APath: string);
begin
  var Handle := CreateFileW(PWideChar(APath), GENERIC_WRITE, 0, nil, CREATE_ALWAYS, 0, 0);
  if Handle = INVALID_HANDLE_VALUE then
    RaiseLastOSError;
  CloseHandle(Handle);
end;

procedure DeleteTree(const APath: string);
begin
  var Data: TWin32FindDataW;
  var Search := FindFirstFileW(PWideChar(APath + '\*'), Data);
  if Search = INVALID_HANDLE_VALUE then
    Exit;

  repeat
    var Entry := string(PWideChar(@Data.cFileName[0]));
    if (Entry = '.') or (Entry = '..') then
      Continue;
    if Data.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY <> 0 then
      DeleteTree(APath + '\' + Entry)
    else
      DeleteFileW(PWideChar(APath + '\' + Entry));
  until not FindNextFileW(Search, Data);
  Winapi.Windows.FindClose(Search);
  RemoveDirectoryW(PWideChar(APath));
end;

procedure TFolderMonitorTests.SetUp;
begin
  inherited;
  FTrace := TEventTrace.Create;
  FFolder := ScratchFolder + '\folder';
  DeleteTree('\\?\' + ScratchFolder);
  ForceDirectories(FFolder);

  FMonitor := TFolderMonitor.Create(nil);
  FMonitor.Folder := FFolder;
  FMonitor.DelayMs := 100;
  FMonitor.RetryMs := 100;
  FMonitor.OnChange := Changed;
  FMonitor.OnError := Failed;
  FMonitor.OnOverflow := Overflowed;
  FMonitor.OnRestored := Restored;
end;

procedure TFolderMonitorTests.TearDown;
begin
  FreeAndNil(FMonitor);
  FreeAndNil(FTrace);
  DeleteTree('\\?\' + ScratchFolder);
  inherited;
end;

procedure TFolderMonitorTests.Changed(ASender: TObject; const AChange: TFolderChange);
const
  Kinds: array[TFolderChangeKind] of string = ('created ', 'modified ', 'deleted ', 'renamed ');
begin
  if FSlow then
    Sleep(1);

  var Line := Kinds[AChange.Kind];
  if AChange.Kind = fcRenamed then
    Line := Line + AChange.OldPath.Substring(FFolder.Length + 1) + ' > ';
  FTrace.Add(Line + AChange.Path.Substring(FFolder.Length + 1));
end;

procedure TFolderMonitorTests.Failed(ASender: TObject; ACode: Cardinal; const AMessage: string);
begin
  FTrace.Add('error');
end;

procedure TFolderMonitorTests.Overflowed(ASender: TObject);
begin
  FTrace.Add('overflow');
end;

procedure TFolderMonitorTests.Restored(ASender: TObject);
begin
  FTrace.Add('restored');
end;

{ all of what comes, in its order }
procedure TFolderMonitorTests.Expect(const ALines: string);
begin
  WaitUntil(
    function: Boolean
    begin
      Result := FTrace.Text = ALines;
    end, 3000);
  Pause(200);
  Chk.AreEqual(ALines, FTrace.Text);
  FTrace.Clear;
end;

procedure TFolderMonitorTests.ExpectLine(const ALine: string; ATimeoutMs: Cardinal);
begin
  var Wanted := ALine;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FTrace.Has(Wanted);
    end, ATimeoutMs), ALine + ' in ' + FTrace.Text.Substring(0, 300));
end;

procedure TFolderMonitorTests.WriteText(const ARelative, AText: string);
begin
  TFile.WriteAllText(FFolder + '\' + ARelative, AText);
end;

procedure TFolderMonitorTests.CreateChangeDelete;
begin
  FMonitor.Active := True;
  WriteText('a.txt');
  Expect('created a.txt');
  WriteText('a.txt', 'longer text');
  Expect('modified a.txt');
  TFile.Delete(FFolder + '\a.txt');
  Expect('deleted a.txt');
end;

procedure TFolderMonitorTests.ManyWrites_OneChange;
begin
  WriteText('a.txt', '');
  FMonitor.Active := True;
  for var I := 1 to 20 do
    WriteText('a.txt', StringOfChar('x', I * 100));
  Expect('modified a.txt');
end;

procedure TFolderMonitorTests.Rename_PairsTheNames;
begin
  WriteText('old.txt');
  FMonitor.Active := True;
  TFile.Move(FFolder + '\old.txt', FFolder + '\new.txt');
  Expect('renamed old.txt > new.txt');
end;

procedure TFolderMonitorTests.RenameChainAndSaveThroughATemporary;
begin
  WriteText('a.txt');
  FMonitor.Active := True;
  TFile.Move(FFolder + '\a.txt', FFolder + '\b.txt');
  TFile.Move(FFolder + '\b.txt', FFolder + '\c.txt');
  Expect('renamed a.txt > c.txt');

  { how an editor saves: the text in a new file, the old one away, the new one in its name }
  WriteText('c.tmp', 'new');
  TFile.Delete(FFolder + '\c.txt');
  TFile.Move(FFolder + '\c.tmp', FFolder + '\c.txt');
  Expect('modified c.txt');
end;

procedure TFolderMonitorTests.CreatedAndDeleted_SaysNothing;
begin
  FMonitor.Active := True;
  WriteText('gone.txt');
  TFile.Delete(FFolder + '\gone.txt');
  WriteText('stays.txt');
  Expect('created stays.txt');
end;

procedure TFolderMonitorTests.WithoutDelay_EachChange;
begin
  FMonitor.DelayMs := 0;
  FMonitor.Active := True;
  WriteText('a.txt');
  TFile.Delete(FFolder + '\a.txt');
  ExpectLine('created a.txt');
  ExpectLine('deleted a.txt');
end;

procedure TFolderMonitorTests.Subfolders_OnAndOff;
begin
  ForceDirectories(FFolder + '\sub\deep');
  FMonitor.Active := True;
  WriteText('sub\deep\a.txt');
  Expect('created sub\deep\a.txt');

  FMonitor.Subfolders := False;
  WriteText('sub\deep\b.txt');
  WriteText('top.txt');
  Expect('created top.txt');
end;

procedure TFolderMonitorTests.RenamedFolder_MovesWhatWaits;
begin
  ForceDirectories(FFolder + '\old');
  FMonitor.DelayMs := 300;
  FMonitor.Active := True;
  WriteText('old\a.txt');
  { a rename: TDirectory.Move copies }
  Chk.IsTrue(MoveFileW(PWideChar(FFolder + '\old'), PWideChar(FFolder + '\new')));
  Expect('created new\a.txt|renamed old > new');
end;

procedure TFolderMonitorTests.Filter_SeveralMasks;
begin
  FMonitor.Filter := '*.csv; *.TXT';
  FMonitor.Active := True;
  WriteText('a.csv');
  WriteText('b.log');
  WriteText('c.txt');
  Expect('created a.csv|created c.txt');

  { either name }
  TFile.Move(FFolder + '\b.log', FFolder + '\b.csv');
  Expect('renamed b.log > b.csv');
  TFile.Move(FFolder + '\b.csv', FFolder + '\b.log');
  Expect('renamed b.csv > b.log');

  FMonitor.Filter := '*.*';
  WriteText('noextension');
  Expect('created noextension');
end;

procedure TFolderMonitorTests.Overflow_IsTold;
begin
  FMonitor.BufferSize := 1024;
  FMonitor.EventThread := etWorker;
  FMonitor.DelayMs := 0;
  FSlow := True;
  FMonitor.Active := True;

  { the worker is in its events while the files are made }
  for var I := 1 to 60 do
  begin
    for var J := 1 to 20 do
      WriteText(Format('a file with a name of some length %d-%d.txt', [I, J]));
    if FTrace.Has('overflow') then
      Break;
  end;
  ExpectLine('overflow', 10000);
  FSlow := False;

  { and it goes on }
  WaitUntil(
    function: Boolean
    begin
      var Before := FTrace.Count;
      Pause(200);
      Result := FTrace.Count = Before;
    end, 10000);
  FTrace.Clear;
  WriteText('after.txt');
  ExpectLine('created after.txt');
end;

procedure TFolderMonitorTests.LongPath;
begin
  var Long := '';
  for var I := 1 to 6 do
    Long := Long + StringOfChar(Chr(Ord('a') + I), 60) + '\';
  Chk.IsTrue(MakeLongFolder('\\?\' + FFolder + '\' + Long), 'the long folder');

  FMonitor.Active := True;
  WriteLong('\\?\' + FFolder + '\' + Long + 'file.txt');
  Expect('created ' + Long + 'file.txt');

  { the monitored folder itself is long }
  FMonitor.Folder := FFolder + '\' + Long;
  WriteLong('\\?\' + FFolder + '\' + Long + 'two.txt');
  Expect('created ' + Long + 'two.txt');
end;

procedure TFolderMonitorTests.FolderDeletedAndMadeAgain;
begin
  FMonitor.Active := True;
  TDirectory.Delete(FFolder);
  Expect('error');

  ForceDirectories(FFolder);
  Expect('restored');
  WriteText('a.txt');
  Expect('created a.txt');
end;

procedure TFolderMonitorTests.FolderRenamed_IsLost;
begin
  FMonitor.Active := True;
  TDirectory.Move(FFolder, FFolder + '-elsewhere');
  Expect('error');
  TDirectory.Move(FFolder + '-elsewhere', FFolder);
  Expect('restored');
end;

procedure TFolderMonitorTests.MissingFolder_Raises;
begin
  FMonitor.Folder := FFolder + '\none';
  try
    FMonitor.Active := True;
    Fail('no exception');
  except
    on E: EFolderMonitor do
    begin
      Chk.AreEqual(2, E.ErrorCode);
      Chk.Contains(E.Message, 'none');
    end;
  end;

  FMonitor.Folder := '';
  Chk.WillRaise(
    procedure
    begin
      FMonitor.Active := True;
    end, EFolderMonitor);

  { a file is no folder }
  WriteText('a.txt');
  FMonitor.Folder := FFolder + '\a.txt';
  Chk.WillRaise(
    procedure
    begin
      FMonitor.Active := True;
    end, EFolderMonitor);
end;

procedure TFolderMonitorTests.ConsoleWithoutALoop;
begin
  FMonitor.EventThread := etWorker;
  FMonitor.Active := True;
  WriteText('a.txt');
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FTrace.Has('created a.txt');
    end, 5000, False));
end;

procedure TFolderMonitorTests.OnAndOff_LeavesNoHandleOrThread;
begin
  var Handles := 0;
  var Threads := 0;
  for var I := 1 to 110 do
  begin
    FMonitor.Active := True;
    if I mod 10 = 0 then
      WriteText('a.txt');
    FMonitor.Active := False;
    if I = 10 then
    begin
      Handles := HandleCount;
      Threads := ThreadCount;
    end;
  end;
  Chk.IsTrue(HandleCount <= Handles + 3, Format('handles %d, then %d', [Handles, HandleCount]));
  Chk.IsTrue(ThreadCount <= Threads + 1, Format('threads %d, then %d', [Threads, ThreadCount]));
end;

procedure TFolderMonitorTests.FormFile_StartsWhenLoaded;
begin
  FMonitor.Filter := '*.csv';
  FMonitor.OnChange := nil;
  FMonitor.OnError := nil;
  FMonitor.OnOverflow := nil;
  FMonitor.OnRestored := nil;
  FMonitor.Active := True;

  var Stream := TMemoryStream.Create;
  try
    Stream.WriteComponent(FMonitor);
    FMonitor.Active := False;
    Stream.Position := 0;
    var Again := Stream.ReadComponent(nil) as TFolderMonitor;
    try
      Chk.IsTrue(Again.Active);
      Chk.AreEqual('*.csv', Again.Filter);
      Again.OnChange := Changed;
      WriteText('a.csv');
      Expect('created a.csv');
    finally
      Again.Free;
    end;
  finally
    Stream.Free;
  end;
end;

initialization
  RegisterTest(TFolderMonitorTests);
  System.Classes.RegisterClass(TFolderMonitor);

end.
