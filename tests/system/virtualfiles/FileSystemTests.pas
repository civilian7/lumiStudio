unit FileSystemTests;

{ One set of tests, run against every file system that can be written: the disk, the memory, a ZIP archive on the disk
  and one inside another file system, a mounted one, and overlays. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.VirtualFiles,
  System.VirtualFiles.Folder,
  System.VirtualFiles.Zip,
  System.VirtualFiles.Mount,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  { a folder of its own for each test, taken away afterwards }
  TDiskTestCase = class(TTestCase)
  protected
    FFolder: string;
    procedure SetUp; override;
    procedure TearDown; override;
    { AProc has to raise the file systems' exception with this fault }
    procedure Refuses(AFault: TFileSystemFault; const AProc: TProc; const AMessage: string = '');
  end;

  TFileSystemTestCase = class abstract(TDiskTestCase)
  protected
    FFiles: IFileSystem;
    function MakeFiles: IFileSystem; virtual; abstract;
    { what was written is read by a new one; nil: there is no other }
    function OpenAgain: IFileSystem; virtual;
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure WrittenIsRead;
    procedure TextsAndNamesInAnyLetters;
    procedure ListIsSortedAndComplete;
    procedure CaseMakesNoDifference;
    procedure FoldersComeAndGo;
    procedure RenameFilesAndFolders;
    procedure WaysToOpen;
    procedure PositionsAndGaps;
    procedure OneWriterOrManyReaders;
    procedure HostileNames;
    procedure ManyThreadsRead;
    procedure TimesStay;
    procedure CopiedTree;
    procedure StreamKeepsItsFileSystem;
    procedure RandomPlacesOfALargeFile;
    procedure CommittedIsThereAgain;
  end;

  TMemoryTests = class(TFileSystemTestCase)
  protected
    function MakeFiles: IFileSystem; override;
  end;

  TFolderTests = class(TFileSystemTestCase)
  protected
    function MakeFiles: IFileSystem; override;
    function OpenAgain: IFileSystem; override;
  published
    procedure LinksAreNotFollowed;
    procedure LongPaths;
    procedure ReadOnlyFolder;
  end;

  TZipTests = class(TFileSystemTestCase)
  protected
    function MakeFiles: IFileSystem; override;
    function OpenAgain: IFileSystem; override;
  end;

  TZipInMemoryTests = class(TFileSystemTestCase)
  protected
    FOuter: IFileSystem;
    function MakeFiles: IFileSystem; override;
    function OpenAgain: IFileSystem; override;
    procedure TearDown; override;
  end;

  TMountedTests = class(TFileSystemTestCase)
  protected
    function MakeFiles: IFileSystem; override;
  published
    procedure SeveralInOneTree;
    procedure RootOnlyOfMountPoints;
  end;

  TOverlayTests = class(TFileSystemTestCase)
  protected
    FBase, FChanges: IFileSystem;
    function MakeFiles: IFileSystem; override;
    function OpenAgain: IFileSystem; override;
    procedure TearDown; override;
  published
    procedure BaseStaysAsItIs;
    procedure DeletedStaysDeleted;
    procedure RenamedFolderOfTheBase;
  end;

  { the changes in an archive }
  TOverlayInZipTests = class(TOverlayTests)
  protected
    function MakeFiles: IFileSystem; override;
    function OpenAgain: IFileSystem; override;
  end;

function SomeBytes(ACount, ASeed: Integer): TBytes;
{ text-like: deflate makes it smaller, and not to nothing }
function SomeText(ACount, ASeed: Integer): TBytes;
function SameBytes(const ALeft, ARight: TBytes): Boolean;
function NamesOf(const AItems: TArray<TVirtualFileInfo>): string;

implementation

function SomeBytes(ACount, ASeed: Integer): TBytes;
begin
  Result := nil;
  SetLength(Result, ACount);
  var LState := UInt32(ASeed) * 2654435761 + 12345;
  for var I := 0 to ACount - 1 do
  begin
    LState := LState xor (LState shl 13);
    LState := LState xor (LState shr 17);
    LState := LState xor (LState shl 5);
    Result[I] := Byte(LState shr 11);
  end;
end;

function SomeText(ACount, ASeed: Integer): TBytes;
begin
  Result := SomeBytes(ACount, ASeed);
  for var I := 0 to ACount - 1 do
  begin
    Result[I] := Ord('a') + (Result[I] and (3 + 4 * Byte((I shr 14) and 3)));
  end;
end;

function SameBytes(const ALeft, ARight: TBytes): Boolean;
begin
  Result := (Length(ALeft) = Length(ARight)) and
    ((Length(ALeft) = 0) or CompareMem(@ALeft[0], @ARight[0], Length(ALeft)));
end;

function NamesOf(const AItems: TArray<TVirtualFileInfo>): string;
begin
  Result := '';
  for var LItem in AItems do
  begin
    if Result <> '' then
    begin
      Result := Result + ' ';
    end;

    Result := Result + LItem.Path;
    if LItem.IsFolder then
    begin
      Result := Result + '/';
    end;
  end;
end;

{$REGION 'TDiskTestCase'}
procedure TDiskTestCase.SetUp;
begin
  inherited;
  FFolder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'work\' + Copy(TPath.GetGUIDFileName(False), 1, 12));
  ForceDirectories(FFolder);
end;

procedure TDiskTestCase.TearDown;
begin
  if TDirectory.Exists(FFolder) then
  begin
    TDirectory.Delete(FFolder, True);
  end;

  inherited;
end;

procedure TDiskTestCase.Refuses(AFault: TFileSystemFault; const AProc: TProc; const AMessage: string);
begin
  var LFault := -1;
  var LText := '';
  try
    AProc();
  except
    on E: EFileSystemError do
    begin
      LFault := Ord(E.Fault);
      LText := E.Message;
    end;
  end;

  Chk.AreEqual(Ord(AFault), LFault, AMessage + ' ' + LText);
end;
{$ENDREGION}

{$REGION 'TFileSystemTestCase'}
procedure TFileSystemTestCase.SetUp;
begin
  inherited;
  FFiles := MakeFiles;
end;

procedure TFileSystemTestCase.TearDown;
begin
  FFiles := nil;
  inherited;
end;

function TFileSystemTestCase.OpenAgain: IFileSystem;
begin
  Result := nil;
end;

procedure TFileSystemTestCase.WrittenIsRead;
begin
  for var LSize in [0, 1, 255, 256, 257, 65536, 1048575, 1048576, 1048577, 3000000] do
  begin
    var LData := SomeBytes(LSize, LSize + 1);
    FFiles.WriteBytes('/a.bin', LData);
    Chk.IsTrue(SameBytes(LData, FFiles.ReadBytes('a.bin')), 'size ' + LSize.ToString);
    Chk.AreEqual(Int64(LSize), FFiles.Info('/a.bin').Size);
  end;
end;

procedure TFileSystemTestCase.TextsAndNamesInAnyLetters;
begin
  FFiles.CreateFolder('/편지/2026년');
  FFiles.WriteText('/편지/2026년/안녕 하세요.txt', '가나다 äöü 😀');
  FFiles.WriteText('/편지/😀.txt', '웃음');
  Chk.AreEqual('가나다 äöü 😀', FFiles.ReadText('\편지\2026년\안녕 하세요.txt'));
  Chk.AreEqual('/편지/2026년/ /편지/2026년/안녕 하세요.txt /편지/😀.txt', NamesOf(FFiles.ListAll('/편지')));
end;

procedure TFileSystemTestCase.ListIsSortedAndComplete;
begin
  FFiles.CreateFolder('/m');
  for var LName in ['b', 'C', 'a', '10', '9', '가'] do
  begin
    FFiles.WriteText('/m/' + LName, LName);
  end;

  FFiles.CreateFolder('/m/B2');
  Chk.AreEqual('/m/10 /m/9 /m/a /m/b /m/B2/ /m/C /m/가', NamesOf(FFiles.List('/m')));
  Chk.AreEqual('/m/', NamesOf(FFiles.List));
  Refuses(ffNotFound, procedure begin FFiles.List('/none'); end);
  Refuses(ffNotFound, procedure begin FFiles.List('/m/a'); end);
end;

procedure TFileSystemTestCase.CaseMakesNoDifference;
begin
  FFiles.CreateFolder('/Letters');
  FFiles.WriteText('/Letters/Ärger.TXT', 'one');
  Chk.AreEqual('one', FFiles.ReadText('/LETTERS/ärger.txt'));
  FFiles.WriteText('/letters/äRGER.txt', 'two');
  Chk.AreEqual(1, Length(FFiles.List('/letters')));
  Chk.AreEqual('/Letters/Ärger.TXT', FFiles.Info('/letters/ärger.txt').Path, 'the letters it was made with');
  Refuses(ffExists, procedure begin FFiles.OpenWrite('/LETTERS/ÄRGER.TXT', vomCreateNew).Free; end);
end;

procedure TFileSystemTestCase.FoldersComeAndGo;
begin
  Chk.IsTrue(FFiles.FolderExists('/'));
  FFiles.CreateFolder('/a/b/c');
  FFiles.CreateFolder('/a/b/c');
  FFiles.WriteText('/a/b/c/x.txt', 'x');
  Chk.IsTrue(FFiles.FolderExists('/a/b'));
  Chk.IsFalse(FFiles.FileExists('/a/b'));
  Chk.IsFalse(FFiles.FolderExists('/a/b/c/x.txt'));
  Refuses(ffExists, procedure begin FFiles.Delete('/a'); end, 'not empty');
  Refuses(ffExists, procedure begin FFiles.CreateFolder('/a/b/c/x.txt'); end, 'a file of this name');
  Refuses(ffExists, procedure begin FFiles.CreateFolder('/a/b/c/x.txt/d'); end, 'a file above');
  Refuses(ffNotFound, procedure begin FFiles.WriteText('/none/x.txt', 'x'); end, 'no folder');
  Refuses(ffNotFound, procedure begin FFiles.Delete('/none'); end);
  Refuses(ffUnsupported, procedure begin FFiles.Delete('/', True); end);
  FFiles.Delete('/a/b/c/x.txt');
  FFiles.Delete('/a/b/c');
  FFiles.WriteText('/a/b/y.txt', 'y');
  FFiles.Delete('/a', True);
  Chk.AreEqual('', NamesOf(FFiles.ListAll));
end;

procedure TFileSystemTestCase.RenameFilesAndFolders;
begin
  FFiles.CreateFolder('/a/sub');
  FFiles.CreateFolder('/b');
  FFiles.WriteText('/a/1.txt', 'one');
  FFiles.WriteText('/a/sub/2.txt', 'two');
  FFiles.WriteText('/b/3.txt', 'three');

  FFiles.Rename('/a/1.txt', '/b/1.txt');
  Chk.AreEqual('one', FFiles.ReadText('/b/1.txt'));
  Chk.IsFalse(FFiles.FileExists('/a/1.txt'));
  Refuses(ffExists, procedure begin FFiles.Rename('/b/1.txt', '/b/3.txt'); end);
  FFiles.Rename('/b/1.txt', '/b/3.txt', True);
  Chk.AreEqual('one', FFiles.ReadText('/b/3.txt'));
  Chk.AreEqual(1, Length(FFiles.List('/b')));

  FFiles.Rename('/a', '/b/moved');
  Chk.AreEqual('two', FFiles.ReadText('/b/moved/sub/2.txt'));
  Chk.AreEqual('/b/', NamesOf(FFiles.List));
  Refuses(ffName, procedure begin FFiles.Rename('/b', '/b/moved/b'); end, 'into itself');
  Refuses(ffExists, procedure begin FFiles.Rename('/b/moved', '/b/3.txt', True); end, 'a folder over a file');
  Refuses(ffNotFound, procedure begin FFiles.Rename('/b/3.txt', '/none/3.txt'); end);

  FFiles.Rename('/b/3.txt', '/b/3.TXT');
  Chk.AreEqual('/b/3.TXT /b/moved/', NamesOf(FFiles.List('/b')), 'only the letters');
end;

procedure TFileSystemTestCase.WaysToOpen;
begin
  Refuses(ffNotFound, procedure begin FFiles.OpenRead('/a.txt').Free; end);
  Refuses(ffNotFound, procedure begin FFiles.OpenWrite('/a.txt', vomEdit).Free; end);
  FFiles.OpenWrite('/a.txt', vomCreateNew).Free;
  Chk.AreEqual(Int64(0), FFiles.Info('/a.txt').Size);
  FFiles.WriteText('/a.txt', 'abcdef');
  var LStream := FFiles.OpenWrite('/a.txt', vomEdit);
  try
    var LByte: Byte;
    LStream.ReadBuffer(LByte, 1);
    Chk.AreEqual(Ord('a'), LByte);
    LByte := Ord('X');
    LStream.WriteBuffer(LByte, 1);
  finally
    LStream.Free;
  end;

  Chk.AreEqual('aXcdef', FFiles.ReadText('/a.txt'));
  LStream := FFiles.OpenWrite('/a.txt', vomAppend);
  try
    var LByte: Byte := Ord('!');
    LStream.WriteBuffer(LByte, 1);
  finally
    LStream.Free;
  end;

  Chk.AreEqual('aXcdef!', FFiles.ReadText('/a.txt'));
  LStream := FFiles.OpenWrite('/a.txt', vomEdit);
  try
    LStream.Size := 3;
  finally
    LStream.Free;
  end;

  Chk.AreEqual('aXc', FFiles.ReadText('/a.txt'));
  LStream := FFiles.OpenRead('/a.txt');
  try
    Refuses(ffReadOnly, procedure begin LStream.WriteBuffer(FFolder[1], 2); end);
  finally
    LStream.Free;
  end;

  FFiles.CreateFolder('/f');
  Refuses(ffNotFound, procedure begin FFiles.OpenRead('/f').Free; end, 'a folder');
  Refuses(ffExists, procedure begin FFiles.OpenWrite('/f').Free; end, 'a folder');
end;

procedure TFileSystemTestCase.PositionsAndGaps;
begin
  var LStream := FFiles.OpenWrite('/gap.bin');
  try
    var LByte: Byte := 7;
    LStream.WriteBuffer(LByte, 1);
    LStream.Position := 2500000;
    LStream.WriteBuffer(LByte, 1);
    Chk.AreEqual(Int64(2500001), LStream.Size);
    LStream.Position := 1234567;
    LStream.ReadBuffer(LByte, 1);
    Chk.AreEqual(0, LByte, 'a gap has zeros');
  finally
    LStream.Free;
  end;

  LStream := FFiles.OpenRead('/gap.bin');
  try
    var LByte: Byte := 0;
    LStream.Seek(-1, soEnd);
    LStream.ReadBuffer(LByte, 1);
    Chk.AreEqual(7, LByte);
    Chk.AreEqual(0, LStream.Read(LByte, 1), 'the end');
    LStream.Position := 9999999;
    Chk.AreEqual(0, LStream.Read(LByte, 1), 'behind the end');
  finally
    LStream.Free;
  end;
end;

procedure TFileSystemTestCase.OneWriterOrManyReaders;
begin
  FFiles.WriteText('/a.txt', 'a');
  FFiles.WriteText('/b.txt', 'b');
  var LFirst := FFiles.OpenRead('/a.txt');
  try
    FFiles.OpenRead('/a.txt').Free;
    Refuses(ffBusy, procedure begin FFiles.OpenWrite('/a.txt').Free; end, 'write');
    Refuses(ffBusy, procedure begin FFiles.Delete('/a.txt'); end, 'delete');
    Refuses(ffBusy, procedure begin FFiles.Rename('/a.txt', '/c.txt'); end, 'rename');
    Refuses(ffBusy, procedure begin FFiles.Rename('/b.txt', '/a.txt', True); end, 'rename over it');
  finally
    LFirst.Free;
  end;

  var LWriter := FFiles.OpenWrite('/a.txt', vomEdit);
  try
    Refuses(ffBusy, procedure begin FFiles.OpenRead('/a.txt').Free; end, 'read');
    Refuses(ffBusy, procedure begin FFiles.OpenWrite('/a.txt').Free; end, 'write twice');
  finally
    LWriter.Free;
  end;

  FFiles.Delete('/a.txt');
  Chk.AreEqual('/b.txt', NamesOf(FFiles.List));
end;

procedure TFileSystemTestCase.HostileNames;
begin
  FFiles.CreateFolder('/f');
  for var LName in ['../x', '/f/../../x', '..\x', 'C:\x', 'c:x', '\\server\share\x', '//server/x', '\\?\C:\x', 'f/..',
    '/f/a:b', 'x.txt.', 'x ', '/f./x', 'CON', 'con.txt', 'f/NUL', 'aux.tar.gz', 'COM1', 'lpt9.log', 'COM'#$00B9,
    'CONIN$', 'nul .txt', 'a<b', 'a>b', 'a"b', 'a|b', 'a?b', 'a*b', 'a'#0'b', 'a'#31, StringOfChar('n', 256),
    '...', 'f/. .'] do
  begin
    Refuses(ffName, procedure begin FFiles.WriteText(LName, 'x'); end, 'write ' + LName);
    Refuses(ffName, procedure begin FFiles.OpenRead(LName).Free; end, 'read ' + LName);
    Refuses(ffName, procedure begin FFiles.CreateFolder(LName); end, 'folder ' + LName);
    Refuses(ffName, procedure begin FFiles.Delete(LName); end, 'delete ' + LName);
    Refuses(ffName, procedure begin FFiles.Rename('/f', LName); end, 'rename ' + LName);
    Refuses(ffName, procedure begin FFiles.FileExists(LName); end, 'ask for ' + LName);
  end;

  { these are none of them }
  for var LName in ['.a', '..a', 'a..b', 'CONSOLE', 'com', 'COM10', './f/./b.txt', 'f//c.txt', 'null'] do
  begin
    FFiles.WriteText(LName, LName);
    Chk.AreEqual(LName, FFiles.ReadText(LName));
  end;

  Chk.AreEqual('/f/b.txt /f/c.txt', NamesOf(FFiles.List('f/')));
end;

type
  TReadThread = class(TThread)
  strict private
    FFiles: IFileSystem;
    FSeed: Integer;
  protected
    procedure Execute; override;
  public
    Problem: string;
    constructor Create(const AFiles: IFileSystem; ASeed: Integer);
  end;

constructor TReadThread.Create(const AFiles: IFileSystem; ASeed: Integer);
begin
  FFiles := AFiles;
  FSeed := ASeed;
  inherited Create(False);
end;

procedure TReadThread.Execute;
begin
  try
    var LLarge := SomeText(2000000, 99);
    for var I := 1 to 60 do
    begin
      var LFile := (I * 7 + FSeed) mod 20;
      if not SameBytes(SomeText(5000 + LFile, LFile), FFiles.ReadBytes('/f' + LFile.ToString)) then
      begin
        Problem := 'file ' + LFile.ToString;
        Exit;
      end;

      FFiles.ListAll;
      var LStream := FFiles.OpenRead('/large');
      try
        var LAt := (I * 7919 * (FSeed + 13)) mod 1990000;
        LStream.Position := LAt;
        var LPart: array[0..99] of Byte;
        LStream.ReadBuffer(LPart, 100);
        if not CompareMem(@LPart, @LLarge[LAt], 100) then
        begin
          Problem := 'large at ' + LAt.ToString;
          Exit;
        end;
      finally
        LStream.Free;
      end;
    end;
  except
    on E: Exception do
      Problem := E.ClassName + ': ' + E.Message;
  end;
end;

procedure TFileSystemTestCase.ManyThreadsRead;
begin
  for var I := 0 to 19 do
  begin
    FFiles.WriteBytes('/f' + I.ToString, SomeText(5000 + I, I));
  end;

  FFiles.WriteBytes('/large', SomeText(2000000, 99));
  { of an archive: from the archive, not from the memory }
  FFiles.Commit;
  var LThreads: TArray<TReadThread> := nil;
  for var I := 1 to 8 do
  begin
    LThreads := LThreads + [TReadThread.Create(FFiles, I)];
  end;

  var LProblem := '';
  for var LThread in LThreads do
  begin
    LThread.WaitFor;
    LProblem := LProblem + LThread.Problem;
    LThread.Free;
  end;

  Chk.AreEqual('', LProblem);
end;

procedure TFileSystemTestCase.TimesStay;
begin
  var LBefore := NowUTC;
  FFiles.WriteText('/a.txt', 'a');
  Chk.AreEqual(LBefore, FFiles.Info('/a.txt').Modified, 3 / SecsPerDay, 'now, in UTC');
  var LTime := EncodeDate(2024, 2, 29) + EncodeTime(23, 59, 58, 123);
  FFiles.SetModified('/a.txt', LTime);
  FFiles.CreateFolder('/f');
  FFiles.SetModified('/f', LTime);
  FFiles.Commit;
  Chk.AreEqual(LTime, FFiles.Info('/a.txt').Modified, 2 / MSecsPerDay);
  Chk.AreEqual(LTime, FFiles.Info('/f').Modified, 2 / MSecsPerDay);
  FFiles.Rename('/a.txt', '/b.txt');
  Chk.AreEqual(LTime, FFiles.Info('/b.txt').Modified, 2 / MSecsPerDay, 'renamed');
end;

procedure TFileSystemTestCase.CopiedTree;
begin
  FFiles.CreateFolder('/a/b/empty');
  FFiles.WriteText('/a/1.txt', 'one');
  FFiles.WriteText('/a/b/2.txt', 'two');
  var LTime := EncodeDate(2020, 5, 6);
  FFiles.SetModified('/a/b/2.txt', LTime);
  FFiles.SetModified('/a/b', LTime);

  var LMemory: IFileSystem := TMemoryFileSystem.Create;
  TVirtualFiles.Copy(FFiles, '/a', LMemory, '/copy');
  Chk.AreEqual('/copy/ /copy/1.txt /copy/b/ /copy/b/2.txt /copy/b/empty/', NamesOf(LMemory.ListAll));
  Chk.AreEqual('two', LMemory.ReadText('/copy/b/2.txt'));
  Chk.AreEqual(LTime, LMemory.Info('/copy/b/2.txt').Modified, 2 / MSecsPerDay);
  Chk.AreEqual(LTime, LMemory.Info('/copy/b').Modified, 2 / MSecsPerDay);

  TVirtualFiles.Copy(LMemory, '/', FFiles, '/back');
  Chk.AreEqual('two', FFiles.ReadText('/back/copy/b/2.txt'));
  Refuses(ffName, procedure begin TVirtualFiles.Copy(FFiles, '/a', FFiles, '/a/b/c'); end, 'into itself');
end;

procedure TFileSystemTestCase.StreamKeepsItsFileSystem;
begin
  FFiles.WriteText('/a.txt', 'still here');
  var LStream := FFiles.OpenRead('/a.txt');
  try
    FFiles := nil;
    var LBytes: TBytes := nil;
    SetLength(LBytes, LStream.Size);
    LStream.ReadBuffer(LBytes[0], Length(LBytes));
    Chk.AreEqual('still here', TEncoding.UTF8.GetString(LBytes));
  finally
    LStream.Free;
  end;
end;

procedure TFileSystemTestCase.RandomPlacesOfALargeFile;
begin
  var LData := SomeText(12000000, 5);
  FFiles.WriteBytes('/large.txt', LData);
  FFiles.Commit;
  RandSeed := 11;
  var LStream := FFiles.OpenRead('/large.txt');
  try
    var LPart: TBytes := nil;
    SetLength(LPart, 70000);
    for var I := 1 to 150 do
    begin
      var LAt := Random(Length(LData));
      var LCount := 1 + Random(Length(LPart));
      LStream.Position := LAt;
      var LExpected := Length(LData) - LAt;
      if LExpected > LCount then
      begin
        LExpected := LCount;
      end;

      Chk.AreEqual(LExpected, LStream.Read(LPart[0], LCount), 'at ' + LAt.ToString);
      Chk.IsTrue(CompareMem(@LPart[0], @LData[LAt], LExpected), 'the bytes at ' + LAt.ToString);
    end;
  finally
    LStream.Free;
  end;
end;

procedure TFileSystemTestCase.CommittedIsThereAgain;
begin
  FFiles.CreateFolder('/a/empty');
  FFiles.WriteText('/a/1.txt', 'one');
  FFiles.WriteBytes('/a/2.bin', SomeText(100000, 2));
  FFiles.Commit;
  Chk.IsFalse(FFiles.HasChanges);
  FFiles.WriteText('/3.txt', 'three');
  FFiles.Delete('/a/1.txt');
  FFiles.Commit;

  var LAgain := OpenAgain;
  if LAgain = nil then
  begin
    LAgain := FFiles;
  end;

  Chk.AreEqual('/3.txt /a/ /a/2.bin /a/empty/', NamesOf(LAgain.ListAll));
  Chk.AreEqual('three', LAgain.ReadText('/3.txt'));
  Chk.IsTrue(SameBytes(SomeText(100000, 2), LAgain.ReadBytes('/a/2.bin')));
end;
{$ENDREGION}

{$REGION 'the kinds'}
function TMemoryTests.MakeFiles: IFileSystem;
begin
  Result := TMemoryFileSystem.Create;
end;

function TFolderTests.MakeFiles: IFileSystem;
begin
  Result := TFolderFileSystem.Create(FFolder + '\root', [ffoCreate]);
end;

function TFolderTests.OpenAgain: IFileSystem;
begin
  Result := TFolderFileSystem.Create(FFolder + '\root');
end;

procedure TFolderTests.LinksAreNotFollowed;
begin
  { a junction needs no rights }
  var LOutside := FFolder + '\outside';
  ForceDirectories(LOutside);
  TFile.WriteAllText(LOutside + '\secret.txt', 'secret');
  FFiles.CreateFolder('/in');
  ExecuteProcess(GetEnvironmentVariable('ComSpec'),
    '/c mklink /J "' + FFolder + '\root\in\link" "' + LOutside + '" >nul');
  Chk.IsTrue(TFile.Exists(FFolder + '\root\in\link\secret.txt'), 'the junction is there');

  Chk.AreEqual('/in/', NamesOf(FFiles.ListAll));
  Chk.IsFalse(FFiles.FileExists('/in/link/secret.txt'));
  Refuses(ffNotFound, procedure begin FFiles.ReadText('/in/link/secret.txt'); end);
  Refuses(ffNotFound, procedure begin FFiles.WriteText('/in/link/new.txt', 'x'); end);
  Refuses(ffExists, procedure begin FFiles.WriteText('/in/link', 'x'); end, 'the name is taken');
  Refuses(ffFailed, procedure begin FFiles.Delete('/in'); end, 'it is not empty after all');

  var LFollowing: IFileSystem := TFolderFileSystem.Create(FFolder + '\root', [ffoFollowLinks]);
  Chk.AreEqual('secret', LFollowing.ReadText('/in/link/secret.txt'));

  FFiles.Delete('/in', True);
  Chk.IsTrue(TFile.Exists(LOutside + '\secret.txt'), 'what the link leads to stays');
end;

procedure TFolderTests.LongPaths;
begin
  var LPath := '';
  for var I := 1 to 8 do
  begin
    LPath := LPath + '/' + StringOfChar(Chr(Ord('a') + I), 60);
  end;

  FFiles.CreateFolder(LPath);
  FFiles.WriteText(LPath + '/x.txt', 'deep');
  Chk.AreEqual('deep', FFiles.ReadText(LPath + '/x.txt'));
  Chk.AreEqual(9, Length(FFiles.ListAll));
  FFiles.Delete('/' + StringOfChar('b', 60), True);
end;

procedure TFolderTests.ReadOnlyFolder;
begin
  FFiles.WriteText('/a.txt', 'a');
  var LFiles: IFileSystem := TFolderFileSystem.Create(FFolder + '\root', [ffoReadOnly]);
  Chk.IsTrue(LFiles.ReadOnly);
  Chk.AreEqual('a', LFiles.ReadText('/a.txt'));
  Refuses(ffReadOnly, procedure begin LFiles.WriteText('/a.txt', 'b'); end);
  Refuses(ffReadOnly, procedure begin LFiles.Delete('/a.txt'); end);
  Refuses(ffReadOnly, procedure begin LFiles.Rename('/a.txt', '/b.txt'); end);
  Refuses(ffReadOnly, procedure begin LFiles.CreateFolder('/f'); end);
  Refuses(ffNotFound, procedure begin TFolderFileSystem.Create(FFolder + '\none'); end);
end;

function TZipTests.MakeFiles: IFileSystem;
begin
  Result := TZipFileSystem.Create(FFolder + '\a.zip', [zfoCreate]);
end;

function TZipTests.OpenAgain: IFileSystem;
begin
  Result := TZipFileSystem.Create(FFolder + '\a.zip');
end;

function TZipInMemoryTests.MakeFiles: IFileSystem;
begin
  FOuter := TMemoryFileSystem.Create;
  Result := TZipFileSystem.Create(FOuter, '/a.zip', [zfoCreate]);
end;

function TZipInMemoryTests.OpenAgain: IFileSystem;
begin
  Chk.AreEqual('/a.zip', NamesOf(FOuter.List), 'nothing is left beside it');
  Result := TZipFileSystem.Create(FOuter, '/a.zip', [zfoReadOnly]);
end;

procedure TZipInMemoryTests.TearDown;
begin
  FOuter := nil;
  inherited;
end;

function TMountedTests.MakeFiles: IFileSystem;
begin
  var LTable: IMountTable := TMountFileSystem.Create;
  LTable.Mount('/', TMemoryFileSystem.Create);
  Result := LTable;
end;

procedure TMountedTests.SeveralInOneTree;
begin
  var LTable := FFiles as IMountTable;
  var LZip: IFileSystem := TZipFileSystem.Create(FFolder + '\a.zip', [zfoCreate]);
  var LFixed: IFileSystem := TMemoryFileSystem.Create;
  LFixed.WriteText('/readme.txt', 'fixed');
  FFiles.CreateFolder('/data');
  FFiles.WriteText('/data/hidden.txt', 'hidden while something is mounted here');
  LTable.Mount('/data', LZip);
  LTable.Mount('/data/deep/fixed', LFixed, True);
  FFiles.WriteText('/data/a.txt', 'a');
  FFiles.WriteText('/top.txt', 'top');

  Chk.AreEqual('/data/ /data/a.txt /data/deep/ /data/deep/fixed/ /data/deep/fixed/readme.txt /top.txt',
    NamesOf(FFiles.ListAll));
  Chk.AreEqual('a', LZip.ReadText('/a.txt'));
  Chk.AreEqual('fixed', FFiles.ReadText('/DATA/Deep/FIXED/readme.txt'));
  Refuses(ffReadOnly, procedure begin FFiles.WriteText('/data/deep/fixed/x', 'x'); end);
  Refuses(ffUnsupported, procedure begin FFiles.Rename('/top.txt', '/data/top.txt'); end, 'to another one');
  Refuses(ffBusy, procedure begin FFiles.Delete('/data', True); end, 'a mounted folder');
  Refuses(ffBusy, procedure begin FFiles.Delete('/data/deep', True); end, 'above a mounted folder');
  Refuses(ffExists, procedure begin LTable.Mount('/DATA', LFixed); end, 'twice');

  Chk.IsTrue(FFiles.HasChanges);
  FFiles.Commit;
  Chk.IsFalse(FFiles.HasChanges);
  Chk.IsTrue(TFile.Exists(FFolder + '\a.zip'));

  LTable.Unmount('/data');
  { and the way to what is still mounted deeper }
  Chk.AreEqual('/data/deep/ /data/hidden.txt', NamesOf(FFiles.List('/data')));
  Refuses(ffNotFound, procedure begin LTable.Unmount('/data'); end);
end;

procedure TMountedTests.RootOnlyOfMountPoints;
begin
  var LTable: IMountTable := TMountFileSystem.Create;
  Chk.AreEqual('', NamesOf(LTable.List));
  LTable.Mount('/user/files', TMemoryFileSystem.Create);
  Chk.AreEqual('/user/ /user/files/', NamesOf(LTable.ListAll));
  Refuses(ffReadOnly, procedure begin LTable.WriteText('/x', 'x'); end);
  Refuses(ffReadOnly, procedure begin LTable.WriteText('/user/x', 'x'); end);
  LTable.WriteText('/user/files/x', 'x');
  Refuses(ffNotFound, procedure begin LTable.ReadText('/user/x'); end);
end;

function TOverlayTests.MakeFiles: IFileSystem;
begin
  FBase := TMemoryFileSystem.Create;
  FChanges := TMemoryFileSystem.Create;
  Result := TOverlayFileSystem.Create(FBase, FChanges);
end;

function TOverlayTests.OpenAgain: IFileSystem;
begin
  Result := TOverlayFileSystem.Create(FBase, FChanges);
end;

procedure TOverlayTests.TearDown;
begin
  FBase := nil;
  FChanges := nil;
  inherited;
end;

procedure TOverlayTests.BaseStaysAsItIs;
begin
  FBase.CreateFolder('/Docs');
  FBase.WriteText('/Docs/a.txt', 'base a');
  FBase.WriteText('/Docs/b.txt', 'base b');
  Chk.AreEqual('base a', FFiles.ReadText('/docs/a.txt'));
  var LStream := FFiles.OpenWrite('/docs/A.TXT', vomAppend);
  try
    LStream.WriteBuffer(TEncoding.UTF8.GetBytes('+')[0], 1);
  finally
    LStream.Free;
  end;

  FFiles.WriteText('/docs/c.txt', 'new');
  Chk.AreEqual('base a+', FFiles.ReadText('/Docs/a.txt'));
  Chk.AreEqual('/Docs/ /Docs/a.txt /Docs/b.txt /Docs/c.txt', NamesOf(FFiles.ListAll));
  Chk.AreEqual('base a', FBase.ReadText('/Docs/a.txt'));
  Chk.AreEqual('/Docs/ /Docs/a.txt /Docs/c.txt', NamesOf(FChanges.ListAll));
end;

procedure TOverlayTests.DeletedStaysDeleted;
begin
  FBase.CreateFolder('/d/e');
  FBase.WriteText('/d/1.txt', '1');
  FBase.WriteText('/d/e/2.txt', '2');
  FFiles.Delete('/d/1.txt');
  Chk.AreEqual('/d/ /d/e/ /d/e/2.txt', NamesOf(FFiles.ListAll));
  FFiles.Delete('/d', True);
  Chk.AreEqual('', NamesOf(FFiles.ListAll));
  { a new folder of the name does not bring the old files back }
  FFiles.CreateFolder('/d');
  FFiles.WriteText('/d/3.txt', '3');
  Chk.AreEqual('/d/ /d/3.txt', NamesOf(FFiles.ListAll));
  FFiles.Commit;
  Chk.AreEqual('/d/ /d/3.txt', NamesOf(OpenAgain.ListAll), 'with the same changes again');
  Chk.AreEqual('/d/ /d/1.txt /d/e/ /d/e/2.txt', NamesOf(FBase.ListAll));
  Refuses(ffName, procedure begin FFiles.WriteText('/' + TOverlayFileSystem.DeletedName, ''); end);
end;

procedure TOverlayTests.RenamedFolderOfTheBase;
begin
  FBase.CreateFolder('/d/e');
  FBase.WriteText('/d/1.txt', '1');
  FBase.WriteText('/d/e/2.txt', '2');
  FFiles.WriteText('/d/1.txt', 'newer');
  FFiles.Rename('/d', '/x');
  Chk.AreEqual('/x/ /x/1.txt /x/e/ /x/e/2.txt', NamesOf(FFiles.ListAll));
  Chk.AreEqual('newer', FFiles.ReadText('/x/1.txt'));
  FFiles.Rename('/x/e/2.txt', '/x/e/two.txt');
  Chk.AreEqual('/x/ /x/1.txt /x/e/ /x/e/two.txt', NamesOf(FFiles.ListAll));
end;

function TOverlayInZipTests.MakeFiles: IFileSystem;
begin
  FBase := TMemoryFileSystem.Create;
  FChanges := TZipFileSystem.Create(FFolder + '\changes.zip', [zfoCreate]);
  Result := TOverlayFileSystem.Create(FBase, FChanges);
end;

function TOverlayInZipTests.OpenAgain: IFileSystem;
begin
  Result := TOverlayFileSystem.Create(FBase, TZipFileSystem.Create(FFolder + '\changes.zip'));
end;
{$ENDREGION}

initialization
  RegisterTest(TMemoryTests);
  RegisterTest(TFolderTests);
  RegisterTest(TZipTests);
  RegisterTest(TZipInMemoryTests);
  RegisterTest(TMountedTests);
  RegisterTest(TOverlayTests);
  RegisterTest(TOverlayInZipTests);

end.
