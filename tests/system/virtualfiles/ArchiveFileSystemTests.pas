unit ArchiveFileSystemTests;

{ The archives libarchive reads, as read only file systems. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Compress,
  System.Zip,
  System.VirtualFiles,
  System.VirtualFiles.Archive,
  FileSystemTests,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TArchiveTests = class(TDiskTestCase)
  published
    procedure EveryFormat;
    procedure HostileNamesAreRefused;
    procedure Damaged;
    procedure ManyThreads;
  end;

implementation

function MakeArchive(const APath: string; AFormat: TArchiveFormat): string;
begin
  Result := APath;
  if AFormat = safZip then
  begin
    { libarchive's own writer fails at names like these in a ZIP archive }
    var LZip := TZipFile.Create;
    try
      LZip.Open(APath, zmWrite);
      LZip.Add(SomeText(300000, 2), 'f/b.bin');
      LZip.Add(TEncoding.UTF8.GetBytes('안녕'), './a.txt');
      LZip.Add(TEncoding.UTF8.GetBytes('가'), '편지/가.txt');
      LZip.Add(TEncoding.UTF8.GetBytes('evil'), '../evil.txt');
    finally
      LZip.Free;
    end;

    Exit;
  end;

  var LWriter := TArchiveWriter.Create(APath, AFormat);
  try
    LWriter.AddBuffer('f/b.bin', SomeText(300000, 2));
    LWriter.AddBuffer('./a.txt', TEncoding.UTF8.GetBytes('안녕'));
    LWriter.AddBuffer('편지/가.txt', TEncoding.UTF8.GetBytes('가'));
    LWriter.AddBuffer('../evil.txt', TEncoding.UTF8.GetBytes('evil'));
    LWriter.Finish;
  finally
    LWriter.Free;
  end;
end;

procedure TArchiveTests.EveryFormat;
begin
  for var LFormat in [safSevenZip, safZip, safTar, safTarGz, safTarZst, safTarXz] do
  begin
    var LPath := MakeArchive(FFolder + '\a' + Ord(LFormat).ToString, LFormat);
    var LFiles: IFileSystem := TArchiveFileSystem.Create(LPath);
    var LNote := 'format ' + Ord(LFormat).ToString;
    Chk.AreEqual('/a.txt /f/ /f/b.bin /편지/ /편지/가.txt', NamesOf(LFiles.ListAll), LNote);
    { forth and back }
    Chk.AreEqual('가', LFiles.ReadText('/편지/가.txt'), LNote);
    Chk.IsTrue(SameBytes(SomeText(300000, 2), LFiles.ReadBytes('/F/B.bin')), LNote);
    Chk.AreEqual('안녕', LFiles.ReadText('/a.txt'), LNote);
    Chk.AreEqual(Int64(300000), LFiles.Info('/f/b.bin').Size, LNote);
    Chk.IsTrue(LFiles.ReadOnly);
    Refuses(ffReadOnly, procedure begin LFiles.WriteText('/a.txt', 'x'); end);
    Refuses(ffReadOnly, procedure begin LFiles.Delete('/a.txt'); end);
  end;
end;

procedure TArchiveTests.HostileNamesAreRefused;
begin
  var LFiles := TArchiveFileSystem.Create(MakeArchive(FFolder + '\a.tar', safTar));
  var LKeep: IFileSystem := LFiles;
  Chk.AreEqual(1, Length(LFiles.Refused));
  Chk.AreEqual('../evil.txt', LFiles.Refused[0].Name);
  Chk.AreEqual('/f/b.bin /a.txt /편지/가.txt', string.Join(' ', LFiles.ArchiveOrder));
end;

procedure TArchiveTests.Damaged;
begin
  Refuses(ffNotFound, procedure begin TArchiveFileSystem.Create(FFolder + '\none.7z'); end);
  var LMemory := TBytesStream.Create(SomeBytes(10000, 1));
  try
    LMemory.SaveToFile(FFolder + '\noise.7z');
  finally
    LMemory.Free;
  end;

  Refuses(ffDamaged, procedure begin TArchiveFileSystem.Create(FFolder + '\noise.7z'); end);
end;

procedure TArchiveTests.ManyThreads;
begin
  var LFiles: IFileSystem := TArchiveFileSystem.Create(MakeArchive(FFolder + '\a.7z', safSevenZip));
  var LProblems: Integer := 0;
  var LThreads: TArray<TThread> := nil;
  for var I := 1 to 6 do
  begin
    var LThread := TThread.CreateAnonymousThread(
      procedure
      begin
        for var J := 1 to 20 do
        begin
          if (LFiles.ReadText('/a.txt') <> '안녕') or (Length(LFiles.ReadBytes('/f/b.bin')) <> 300000) then
          begin
            AtomicIncrement(LProblems);
          end;
        end;
      end);
    LThread.FreeOnTerminate := False;
    LThreads := LThreads + [LThread];
    LThread.Start;
  end;

  for var LThread in LThreads do
  begin
    LThread.WaitFor;
    if LThread.FatalException <> nil then
    begin
      Inc(LProblems);
    end;

    LThread.Free;
  end;

  Chk.AreEqual(0, LProblems);
end;

initialization
  RegisterTest(TArchiveTests);

end.
