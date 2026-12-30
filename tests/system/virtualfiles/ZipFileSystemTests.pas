unit ZipFileSystemTests;

{ What is a ZIP archive's own: other programs' archives, hostile and damaged ones, a crash in the middle of Commit, what
  reading a part costs. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Zip,
  System.VirtualFiles,
  System.VirtualFiles.Zip,
  FileSystemTests,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TZipOwnTests = class(TDiskTestCase)
  private
    function Path: string;
    function Open(AOptions: TZipFileOptions = []): IFileSystem;
    { an archive written by System.Zip }
    procedure MakeZip(const ANames: array of string; ACompression: TZipCompression = zcDeflate);
    procedure RunCrash(const AHow: string);
  published
    procedure WithoutCommitNothingChanges;
    procedure RollbackForgets;
    procedure ReadBySystemZip;
    procedure HostileEntriesAreRefusedAndKept;
    procedure TwiceTheSameName;
    procedure FileAndFolderOfOneName;
    procedure KoreanNamesOfOldPrograms;
    procedure CommentAndOrderStay;
    procedure EncryptedIsRefused;
    procedure TruncatedAnywhere;
    procedure FlippedAnywhere;
    procedure WrongChecksum;
    procedure TooLargeClaims;
    procedure CrashBeforeReplacing;
    procedure CrashWhileWriting;
    procedure FailedCommitLeavesTheOldOne;
    procedure ChangedByAnotherProgram;
    procedure ReadingGoesOnThroughCommit;
    procedure PartOfAStoredFile;
    procedure JumpsInADeflatedFile;
    procedure ArchiveInAnArchive;
    procedure ManyCommits;
  end;

function CrashAsked: Boolean;
procedure CrashInCommit;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SyncObjs;
{$ENDREGION}

type
  { a program that dies when the new archive is written and the old one still there }
  TCrashingZip = class(TZipFileSystem)
  protected
    procedure BeforeReplace; override;
  end;

  TFailingZip = class(TZipFileSystem)
  protected
    procedure BeforeReplace; override;
  end;

  { dies after so many bytes }
  TCrashingEngine = class(TBasicZipEngine)
  public
    class var
      Left: Int64;
    class function CreateArchive(ATarget: TStream; const APassword: string): IZipWriter; override;
  end;

  TCrashingStream = class(TStream)
  strict private
    FInner: TStream;
  protected
    procedure SetSize(const NewSize: Int64); override;
  public
    constructor Create(AInner: TStream);
    function Read(var Buffer; Count: Longint): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

  { counts what is read of an archive }
  TCountingSource = class(TInterfacedObject, IByteSource)
  strict private
    FInner: IByteSource;
  public
    Total: Int64;
    constructor Create(const AInner: IByteSource);
    function Size: Int64;
    function ReadAt(APosition: Int64; ABuffer: PByte; ACount: Integer): Integer;
  end;

const
  CRASH_CODE = 77;

procedure Die;
begin
  TerminateProcess(GetCurrentProcess, CRASH_CODE);
end;

procedure TCrashingZip.BeforeReplace;
begin
  Die;
end;

procedure TFailingZip.BeforeReplace;
begin
  raise EFileSystemError.Create(ffFailed, 'the disk is full');
end;

class function TCrashingEngine.CreateArchive(ATarget: TStream; const APassword: string): IZipWriter;
begin
  Result := inherited CreateArchive(TCrashingStream.Create(ATarget), APassword);
end;

constructor TCrashingStream.Create(AInner: TStream);
begin
  inherited Create;
  FInner := AInner;
end;

procedure TCrashingStream.SetSize(const NewSize: Int64);
begin
  FInner.Size := NewSize;
end;

function TCrashingStream.Read(var Buffer; Count: Longint): Longint;
begin
  Result := FInner.Read(Buffer, Count);
end;

function TCrashingStream.Write(const Buffer; Count: Longint): Longint;
begin
  Dec(TCrashingEngine.Left, Count);
  if TCrashingEngine.Left < 0 then
  begin
    Die;
  end;

  Result := FInner.Write(Buffer, Count);
end;

function TCrashingStream.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  Result := FInner.Seek(Offset, Origin);
end;

constructor TCountingSource.Create(const AInner: IByteSource);
begin
  inherited Create;
  FInner := AInner;
end;

function TCountingSource.Size: Int64;
begin
  Result := FInner.Size;
end;

function TCountingSource.ReadAt(APosition: Int64; ABuffer: PByte; ACount: Integer): Integer;
begin
  Result := FInner.ReadAt(APosition, ABuffer, ACount);
  TInterlocked.Add(Total, Result);
end;

function CrashAsked: Boolean;
begin
  Result := ParamStr(1) = '--crash';
end;

{ --crash <archive> <"replace", or the bytes to write before it> }
procedure CrashInCommit;
begin
  var LFiles: IFileSystem;
  if ParamStr(3) = 'replace' then
  begin
    LFiles := TCrashingZip.Create(ParamStr(2));
  end
  else
  begin
    TCrashingEngine.Left := StrToInt64(ParamStr(3));
    TZipFileSystem.DefaultEngine := TCrashingEngine;
    LFiles := TZipFileSystem.Create(ParamStr(2));
  end;

  LFiles.WriteBytes('/new.bin', SomeBytes(300000, 3));
  LFiles.Delete('/old.txt');
  LFiles.Commit;
  { not reached }
  Halt(0);
end;

{$REGION 'helpers'}
function TZipOwnTests.Path: string;
begin
  Result := FFolder + '\a.zip';
end;

function TZipOwnTests.Open(AOptions: TZipFileOptions): IFileSystem;
begin
  Result := TZipFileSystem.Create(Path, AOptions);
end;

procedure TZipOwnTests.MakeZip(const ANames: array of string; ACompression: TZipCompression);
begin
  var LZip := TZipFile.Create;
  try
    LZip.Open(Path, zmWrite);
    for var LName in ANames do
    begin
      LZip.Add(TEncoding.UTF8.GetBytes('in ' + LName), LName, ACompression);
    end;
  finally
    LZip.Free;
  end;
end;

function RefusedNames(const AFiles: IFileSystem): string;
begin
  Result := '';
  for var LItem in (AFiles as TObject as TZipFileSystem).Refused do
  begin
    Result := Result + '[' + LItem.Name + ']';
  end;
end;

procedure TZipOwnTests.RunCrash(const AHow: string);
begin
  var LStart := Default(TStartupInfo);
  LStart.cb := SizeOf(LStart);
  var LProcess := Default(TProcessInformation);
  var LCommand := '"' + ParamStr(0) + '" --crash "' + Path + '" ' + AHow;
  UniqueString(LCommand);
  Chk.IsTrue(CreateProcess(nil, PChar(LCommand), nil, nil, False, CREATE_NO_WINDOW, nil, nil, LStart, LProcess));
  try
    Chk.AreEqual(Int64(WAIT_OBJECT_0), Int64(WaitForSingleObject(LProcess.hProcess, 30000)));
    var LCode: DWORD;
    GetExitCodeProcess(LProcess.hProcess, LCode);
    Chk.AreEqual(CRASH_CODE, Integer(LCode), 'it died in the middle');
  finally
    CloseHandle(LProcess.hThread);
    CloseHandle(LProcess.hProcess);
  end;
end;
{$ENDREGION}

procedure TZipOwnTests.WithoutCommitNothingChanges;
begin
  MakeZip(['a.txt', 'f/b.txt']);
  var LBefore := TFile.ReadAllBytes(Path);
  var LFiles := Open;
  LFiles.WriteText('/a.txt', 'changed');
  LFiles.WriteText('/new.txt', 'new');
  LFiles.Delete('/f', True);
  Chk.IsTrue(LFiles.HasChanges);
  Chk.AreEqual(1, Length(TDirectory.GetFiles(FFolder)), 'nothing is written beside it');
  LFiles := nil;
  Chk.IsTrue(SameBytes(LBefore, TFile.ReadAllBytes(Path)));

  { a commit without changes does not write either }
  LFiles := Open;
  LFiles.Commit;
  LFiles := nil;
  Chk.IsTrue(SameBytes(LBefore, TFile.ReadAllBytes(Path)));

  Refuses(ffNotFound, procedure begin TZipFileSystem.Create(FFolder + '\none.zip'); end);
  LFiles := Open([zfoReadOnly]);
  Refuses(ffReadOnly, procedure begin LFiles.WriteText('/a.txt', 'x'); end);
  Refuses(ffReadOnly, procedure begin LFiles.Commit; end);
end;

procedure TZipOwnTests.RollbackForgets;
begin
  MakeZip(['a.txt', 'f/b.txt']);
  var LFiles := Open;
  LFiles.WriteText('/a.txt', 'changed');
  LFiles.Delete('/f', True);
  LFiles.Rollback;
  Chk.IsFalse(LFiles.HasChanges);
  Chk.AreEqual('/a.txt /f/ /f/b.txt', NamesOf(LFiles.ListAll));
  Chk.AreEqual('in a.txt', LFiles.ReadText('/a.txt'));
end;

procedure TZipOwnTests.ReadBySystemZip;
begin
  var LFiles := Open([zfoCreate]);
  LFiles.CreateFolder('/편지/빈 폴더');
  LFiles.WriteText('/편지/안녕.txt', '안녕하세요');
  LFiles.WriteBytes('/packs.txt', SomeText(500000, 1));
  LFiles.WriteBytes('/random.bin', SomeBytes(500000, 1));
  LFiles.Commit;
  LFiles := nil;

  var LZip := TZipFile.Create;
  try
    LZip.Open(Path, zmRead);
    Chk.AreEqual(5, LZip.FileCount, 'three files, two folders');
    var LBytes: TBytes;
    LZip.Read('편지/안녕.txt', LBytes);
    Chk.AreEqual('안녕하세요', TEncoding.UTF8.GetString(LBytes));
    LZip.Read('packs.txt', LBytes);
    Chk.IsTrue(SameBytes(SomeText(500000, 1), LBytes));
    Chk.AreEqual(Ord(zcDeflate), LZip.FileInfo[LZip.IndexOf('packs.txt')].CompressionMethod);
    LZip.Read('random.bin', LBytes);
    Chk.IsTrue(SameBytes(SomeBytes(500000, 1), LBytes));
    Chk.AreEqual(Ord(zcStored), LZip.FileInfo[LZip.IndexOf('random.bin')].CompressionMethod,
      'what does not get smaller is stored');
    Chk.IsTrue(LZip.IndexOf('편지/빈 폴더/') >= 0);
  finally
    LZip.Free;
  end;
end;

procedure TZipOwnTests.HostileEntriesAreRefusedAndKept;
begin
  MakeZip(['../evil.txt', 'good.txt', 'C:/evil.txt', '/abs.txt', 'f/../../evil.txt', 'f/ok.txt', 'aux.txt',
    'a:stream', 'dot.', '//server/share/x']);
  var LFiles := Open;
  Chk.AreEqual('/abs.txt /f/ /f/ok.txt /good.txt', NamesOf(LFiles.ListAll));
  var LRefused := '[../evil.txt][C:/evil.txt][f/../../evil.txt][aux.txt][a:stream][dot.][//server/share/x]';
  Chk.AreEqual(LRefused, RefusedNames(LFiles));
  LFiles.WriteText('/good.txt', 'better');
  LFiles.Commit;
  Chk.AreEqual(LRefused, RefusedNames(LFiles));
  LFiles := Open;
  Chk.AreEqual(LRefused, RefusedNames(LFiles), 'they are still in the archive');
  Chk.AreEqual('better', LFiles.ReadText('/good.txt'));
  Chk.AreEqual('in /abs.txt', LFiles.ReadText('/abs.txt'));
end;

procedure TZipOwnTests.TwiceTheSameName;
begin
  { a program that appends writes the newer one behind }
  MakeZip(['a.txt', 'b.txt', 'A.txt']);
  var LZip := TZipFile.Create;
  try
    LZip.Open(Path, zmReadWrite);
    LZip.Add(TEncoding.UTF8.GetBytes('newer'), 'a.txt');
  finally
    LZip.Free;
  end;

  var LFiles := Open;
  Chk.AreEqual('newer', LFiles.ReadText('/a.txt'));
  Chk.AreEqual('[A.txt][a.txt]', RefusedNames(LFiles));
  LFiles.WriteText('/b.txt', 'b');
  LFiles.Commit;
  LFiles := Open;
  Chk.AreEqual('newer', LFiles.ReadText('/a.txt'));
  Chk.AreEqual('[A.txt]', RefusedNames(LFiles), 'the older one is gone, the one with other letters is not');
  LFiles.Delete('/a.txt');
  LFiles.Commit;
  Chk.AreEqual('/b.txt', NamesOf(Open.ListAll), 'deleted is deleted: none comes to light');
end;

procedure TZipOwnTests.FileAndFolderOfOneName;
begin
  MakeZip(['x', 'x/y.txt', 'x/z/w.txt', 'ok.txt']);
  var LFiles := Open;
  Chk.AreEqual('/ok.txt /x', NamesOf(LFiles.ListAll));
  Chk.AreEqual('[x/y.txt][x/z/w.txt]', RefusedNames(LFiles));
end;

procedure TZipOwnTests.KoreanNamesOfOldPrograms;
begin
  if TEncoding.ANSI.CodePage <> 949 then
  begin
    Exit;
  end;

  { cp949 without the UTF-8 flag }
  MakeZip(['AAAA.txt']);
  var LBytes := TFile.ReadAllBytes(Path);
  var LName := TEncoding.ANSI.GetBytes('한글');
  for var I := 0 to Length(LBytes) - 4 do
  begin
    if CompareMem(@LBytes[I], PAnsiChar('AAAA'), 4) then
    begin
      Move(LName[0], LBytes[I], 4);
    end;
  end;

  TFile.WriteAllBytes(Path, LBytes);
  var LFiles := Open;
  Chk.AreEqual('/한글.txt', NamesOf(LFiles.List));
  LFiles.WriteText('/b.txt', 'b');
  LFiles.Commit;
  LFiles := Open;
  Chk.AreEqual('/b.txt /한글.txt', NamesOf(LFiles.List));
  LFiles.Rename('/한글.txt', '/새 한글.txt');
  LFiles.Commit;
  Chk.AreEqual('/b.txt /새 한글.txt', NamesOf(Open.List));
end;

procedure TZipOwnTests.CommentAndOrderStay;
begin
  var LZip := TZipFile.Create;
  try
    LZip.Open(Path, zmWrite);
    LZip.Comment := '설명';
    LZip.Add(TEncoding.UTF8.GetBytes('application/epub+zip'), 'mimetype', zcStored);
    LZip.Add(TEncoding.UTF8.GetBytes('b'), 'b.txt');
    LZip.Add(TEncoding.UTF8.GetBytes('a'), 'a.txt');
  finally
    LZip.Free;
  end;

  var LFiles := Open;
  LFiles.WriteText('/0.txt', 'new');
  LFiles.WriteText('/b.txt', 'changed');
  LFiles.Commit;
  LFiles := nil;
  LZip := TZipFile.Create;
  try
    LZip.Open(Path, zmRead);
    Chk.AreEqual('설명', LZip.Comment);
    Chk.AreEqual('mimetype b.txt a.txt 0.txt', string.Join(' ', LZip.FileNames));
    Chk.AreEqual(Ord(zcStored), LZip.FileInfo[0].CompressionMethod);
  finally
    LZip.Free;
  end;
end;

{ sets a bit in the flags of every header }
procedure SetFlag(const APath: string; AFlag: Byte);
begin
  var LBytes := TFile.ReadAllBytes(APath);
  for var I := 0 to Length(LBytes) - 10 do
  begin
    if PCardinal(@LBytes[I])^ = $04034B50 then
    begin
      LBytes[I + 6] := LBytes[I + 6] or AFlag;
    end
    else if PCardinal(@LBytes[I])^ = $02014B50 then
    begin
      LBytes[I + 8] := LBytes[I + 8] or AFlag;
    end;
  end;

  TFile.WriteAllBytes(APath, LBytes);
end;

procedure TZipOwnTests.EncryptedIsRefused;
begin
  MakeZip(['a.txt']);
  SetFlag(Path, 1);
  var LFiles := Open;
  Chk.IsTrue(LFiles.Info('/a.txt').IsEncrypted);
  Refuses(ffLocked, procedure begin LFiles.ReadText('/a.txt'); end);
  { the entry is carried on as it is }
  LFiles.WriteText('/b.txt', 'b');
  LFiles.Commit;
  LFiles := Open;
  Chk.IsTrue(LFiles.Info('/a.txt').IsEncrypted);

  { with a password nothing is written in the open }
  var LBefore := TFile.ReadAllBytes(Path);
  LFiles := TZipFileSystem.Create(Path, [], 'password');
  LFiles.WriteText('/secret.txt', 'secret');
  Refuses(ffUnsupported, procedure begin LFiles.Commit; end);
  LFiles := nil;
  Chk.IsTrue(SameBytes(LBefore, TFile.ReadAllBytes(Path)));
  Chk.AreEqual(1, Length(TDirectory.GetFiles(FFolder)));
end;

{ opens and reads everything: what is broken says so with the one exception. What was read }
function ReadAll(const ABytes: TBytes; out AText: string): Boolean;
begin
  AText := '';
  var LMemory: IFileSystem := TMemoryFileSystem.Create;
  LMemory.WriteBytes('/a.zip', ABytes);
  Result := True;
  try
    var LFiles: IFileSystem := TZipFileSystem.Create(LMemory, '/a.zip');
    for var LItem in LFiles.ListAll do
    begin
      if not LItem.IsFolder then
      begin
        AText := AText + LFiles.ReadText(LItem.Path);
      end;
    end;
  except
    on EFileSystemError do
      Result := False;
  end;
end;

procedure TZipOwnTests.TruncatedAnywhere;
begin
  MakeZip(['a.txt', 'f/b.txt', 'c.txt']);
  var LBytes := TFile.ReadAllBytes(Path);
  for var I := 0 to High(LBytes) do
  begin
    var LText: string;
    Chk.IsFalse(ReadAll(Copy(LBytes, 0, I), LText), 'cut at ' + I.ToString);
  end;
end;

procedure TZipOwnTests.FlippedAnywhere;
begin
  MakeZip(['a.txt', 'f/b.txt', 'c.txt']);
  var LBytes := TFile.ReadAllBytes(Path);
  for var I := 0 to High(LBytes) do
  begin
    for var LBit in [1, 16, 128, 255] do
    begin
      var LBroken := Copy(LBytes);
      LBroken[I] := LBroken[I] xor LBit;
      { fine, or the one exception; any other one, or a crash, fails the test }
      var LText: string;
      ReadAll(LBroken, LText);
    end;
  end;
end;

procedure TZipOwnTests.WrongChecksum;
begin
  for var LMethod in [zcStored, zcDeflate] do
  begin
    MakeZip(['a.txt'], LMethod);
    var LBytes := TFile.ReadAllBytes(Path);
    { the first byte of the data; the letter of the name is further ahead }
    var LAt := 30 + 5;
    LBytes[LAt + 1] := LBytes[LAt + 1] xor 4;
    TFile.WriteAllBytes(Path, LBytes);
    var LFiles := Open;
    Refuses(ffDamaged, procedure begin LFiles.ReadText('/a.txt'); end);
    LFiles := nil;
  end;

  { of a large one the end says it }
  var LFiles := Open([zfoCreate]);
  LFiles.WriteBytes('/large', SomeText(5000000, 1));
  LFiles.Commit;
  LFiles := nil;
  var LBytes := TFile.ReadAllBytes(Path);
  LBytes[Length(LBytes) div 2] := LBytes[Length(LBytes) div 2] xor 1;
  TFile.WriteAllBytes(Path, LBytes);
  LFiles := Open;
  Refuses(ffDamaged, procedure begin LFiles.ReadBytes('/large'); end);
end;

procedure TZipOwnTests.TooLargeClaims;
begin
  { 4 GB out of a few bytes }
  MakeZip(['a.txt']);
  var LBytes := TFile.ReadAllBytes(Path);
  for var I := 0 to Length(LBytes) - 46 do
  begin
    if PCardinal(@LBytes[I])^ = $02014B50 then
    begin
      PCardinal(@LBytes[I + 24])^ := $FFFFFFF0;
    end;
  end;

  TFile.WriteAllBytes(Path, LBytes);
  var LFiles := Open;
  Refuses(ffDamaged, procedure begin LFiles.OpenRead('/a.txt').Free; end);
  Refuses(ffDamaged, procedure begin LFiles.OpenWrite('/a.txt', vomEdit).Free; end);
end;

procedure TZipOwnTests.CrashBeforeReplacing;
begin
  MakeZip(['old.txt', 'other.txt']);
  var LBefore := TFile.ReadAllBytes(Path);
  RunCrash('replace');
  Chk.IsTrue(SameBytes(LBefore, TFile.ReadAllBytes(Path)), 'the old one is whole');
  { and the work can be done again }
  var LFiles := Open;
  LFiles.Delete('/old.txt');
  LFiles.Commit;
  Chk.AreEqual('/other.txt', NamesOf(Open.List));
end;

procedure TZipOwnTests.CrashWhileWriting;
begin
  MakeZip(['old.txt', 'other.txt']);
  var LBefore := TFile.ReadAllBytes(Path);
  for var LBytes in [0, 10, 100, 5000, 200000, 300300] do
  begin
    RunCrash(LBytes.ToString);
    Chk.IsTrue(SameBytes(LBefore, TFile.ReadAllBytes(Path)), 'after ' + LBytes.ToString);
  end;
end;

procedure TZipOwnTests.FailedCommitLeavesTheOldOne;
begin
  MakeZip(['a.txt']);
  var LBefore := TFile.ReadAllBytes(Path);
  var LFiles: IFileSystem := TFailingZip.Create(Path);
  LFiles.WriteText('/b.txt', 'b');
  Refuses(ffFailed, procedure begin LFiles.Commit; end);
  Chk.IsTrue(SameBytes(LBefore, TFile.ReadAllBytes(Path)));
  Chk.AreEqual(1, Length(TDirectory.GetFiles(FFolder)), 'the new one is taken away');
  Chk.AreEqual('b', LFiles.ReadText('/b.txt'), 'the changes are still there');
  Chk.IsTrue(LFiles.HasChanges);

  { a program that keeps the archive open: the replacing fails }
  LFiles := Open;
  LFiles.WriteText('/b.txt', 'b');
  var LOther := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    Refuses(ffFailed, procedure begin LFiles.Commit; end);
  finally
    LOther.Free;
  end;

  Chk.AreEqual(1, Length(TDirectory.GetFiles(FFolder)));
  LFiles.Commit;
  Chk.AreEqual('/a.txt /b.txt', NamesOf(Open.List), 'the second try');
end;

procedure TZipOwnTests.ChangedByAnotherProgram;
begin
  MakeZip(['a.txt']);
  var LFirst := Open;
  var LSecond := Open;
  LFirst.WriteText('/first.txt', '1');
  LSecond.WriteText('/second.txt', '2');
  LFirst.Commit;
  Refuses(ffConflict, procedure begin LSecond.Commit; end);
  Chk.AreEqual('/a.txt /first.txt', NamesOf(Open.List));
  Chk.AreEqual('in a.txt', LSecond.ReadText('/a.txt'), 'it still reads the old one');
  LSecond.Rollback;
  LSecond.WriteText('/second.txt', '2');
  LSecond.Commit;
  Chk.AreEqual('/a.txt /first.txt /second.txt', NamesOf(Open.List));
end;

procedure TZipOwnTests.ReadingGoesOnThroughCommit;
begin
  var LData := SomeText(6000000, 8);
  var LFiles := Open([zfoCreate]);
  LFiles.WriteBytes('/large', LData);
  LFiles.WriteText('/a.txt', 'a');
  LFiles.Commit;
  var LStream := LFiles.OpenRead('/large');
  try
    var LPart: TBytes := nil;
    SetLength(LPart, 1000);
    LStream.ReadBuffer(LPart[0], 1000);
    LFiles.Delete('/a.txt');
    LFiles.WriteText('/b.txt', 'b');
    LFiles.Commit;
    for var LAt in [5900000, 1000, 3000000] do
    begin
      LStream.Position := LAt;
      LStream.ReadBuffer(LPart[0], 1000);
      Chk.IsTrue(CompareMem(@LPart[0], @LData[LAt], 1000));
    end;
  finally
    LStream.Free;
  end;

  Chk.AreEqual('/b.txt /large', NamesOf(LFiles.List));
  Chk.IsTrue(SameBytes(LData, LFiles.ReadBytes('/large')));
end;

procedure TZipOwnTests.PartOfAStoredFile;
begin
  var LData := SomeBytes(20000000, 4);
  var LFiles := Open([zfoCreate]);
  LFiles.WriteBytes('/large', LData);
  LFiles.Commit;
  Chk.AreEqual(Ord(scDirect), Ord(LFiles.Info('/large').SeekCost));
  LFiles := nil;

  var LCounter := TCountingSource.Create(TFileByteSource.Create(Path));
  var LSource: IByteSource := LCounter;
  var LReader := TBasicZipEngine.OpenArchive(LSource, '');
  var LBefore := LCounter.Total;
  var LStream := LReader.OpenEntry(0);
  try
    var LPart: array[0..999] of Byte;
    LStream.Position := 15000000;
    LStream.ReadBuffer(LPart, 1000);
    Chk.IsTrue(CompareMem(@LPart, @LData[15000000], 1000));
  finally
    LStream.Free;
  end;

  Chk.IsTrue(LCounter.Total - LBefore < 2000, 'read for 1000 bytes: ' + (LCounter.Total - LBefore).ToString);
end;

procedure TZipOwnTests.JumpsInADeflatedFile;
begin
  var LData := SomeText(40000000, 6);
  var LFiles := Open([zfoCreate]);
  LFiles.WriteBytes('/large', LData);
  LFiles.Commit;
  Chk.AreEqual(Ord(scUnpackOnce), Ord(LFiles.Info('/large').SeekCost));
  LFiles := nil;

  var LCounter := TCountingSource.Create(TFileByteSource.Create(Path));
  var LSource: IByteSource := LCounter;
  var LReader := TBasicZipEngine.OpenArchive(LSource, '');
  var LStream := LReader.OpenEntry(0);
  try
    var LByte: Byte;
    LStream.Position := 39000000;
    LStream.ReadBuffer(LByte, 1);
    Chk.AreEqual(LData[39000000], LByte);
  finally
    LStream.Free;
  end;

  { the way was remembered, for another stream too: about a megabyte unpacked for each jump }
  RandSeed := 3;
  LStream := LReader.OpenEntry(0);
  try
    for var I := 1 to 50 do
    begin
      var LBefore := LCounter.Total;
      var LAt := Random(39000000);
      var LPart: array[0..99] of Byte;
      LStream.Position := LAt;
      LStream.ReadBuffer(LPart, 100);
      Chk.IsTrue(CompareMem(@LPart, @LData[LAt], 100), 'at ' + LAt.ToString);
      Chk.IsTrue(LCounter.Total - LBefore < 1200000, 'read: ' + (LCounter.Total - LBefore).ToString);
    end;
  finally
    LStream.Free;
  end;
end;

procedure TZipOwnTests.ArchiveInAnArchive;
begin
  var LOuter := Open([zfoCreate]);
  var LInner: IFileSystem := TZipFileSystem.Create(LOuter, '/inner.zip', [zfoCreate]);
  LInner.WriteText('/a.txt', 'deep inside');
  LInner.Commit;
  LOuter.Commit;
  LInner := TZipFileSystem.Create(Open, '/inner.zip');
  Chk.AreEqual('deep inside', LInner.ReadText('/a.txt'));
end;

procedure TZipOwnTests.ManyCommits;
begin
  var LFiles := Open([zfoCreate]);
  for var I := 1 to 60 do
  begin
    LFiles.WriteText('/' + (I mod 7).ToString, I.ToString);
    LFiles.Commit;
  end;

  Chk.AreEqual('/0 /1 /2 /3 /4 /5 /6', NamesOf(Open.List));
  Chk.AreEqual('60', Open.ReadText('/4'));
  Chk.AreEqual(1, Length(TDirectory.GetFiles(FFolder)));
end;

initialization
  RegisterTest(TZipOwnTests);

end.
