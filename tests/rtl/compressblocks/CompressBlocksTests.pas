unit CompressBlocksTests;

{ System.Compress.Codec, .Blocks, .Lzma2, .StreamPacker, .ReadAhead, .Workers and System.SafePaths: what is packed on
  every core comes back as it was and does not depend on the number of threads; damaged data, files that cannot be read
  and exceptions of the caller are told. Needs lumicompress.dll. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.SyncObjs,
  System.ZLib,
  System.SafePaths,
  System.Compress,
  System.Compress.Codec,
  System.Compress.Workers,
  System.Compress.ReadAhead,
  System.Compress.Lzma2,
  System.Compress.Blocks,
  System.Compress.StreamPacker,
  fpcunit,
  testregistry,
  Testing.Checks;
{$ENDREGION}

type
  TCompressBlocksTests = class(TTestCase)
  private
    FFolder: string;
    function FileOf(const AName: string; const AData: TBytes): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure LibraryIsThere;
    procedure GzipComesBack;
    procedure ZstdComesBack;
    procedure XzComesBack;
    procedure ThreadsMakeNoDifference;
    procedure DamagedDataIsTold;
    procedure ProgressCountsAll;
    procedure ProgressStops;
    procedure WorkersReadTheFile;
    procedure ShrunkFileIsTold;
    procedure AfterPackRunsOnWorker;
    procedure CrcOfPieces;
    procedure FilesInOrder;
    procedure LockedFileIsTold;
    procedure EachIndexOnce;
    procedure FirstExceptionComesOut;
    procedure LongPaths;
    { a Korean name in a ZIP was an access violation (2026-12-30) }
    procedure ArchiveKeepsNames;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

type
  EStopped = class(Exception);

  TNotedBlock = class(TCompressBlock)
  protected
    procedure AfterPack; override;
  public
    Thread: TThreadID;
  end;

procedure TNotedBlock.AfterPack;
begin
  Thread := GetCurrentThreadId;
end;

{ words that repeat, and some that do not: packs to about a third }
function Sample(ASize: Integer): TBytes;
begin
  SetLength(Result, ASize);
  var Seed: Cardinal := 12345;
  for var I := 0 to ASize - 1 do
  begin
    Seed := Seed * 1103515245 + 12345;
    Result[I] := if (I shr 6) and 1 = 0 then Byte(I shr 9) else 97 + (Seed shr 16) and 15;
  end;
end;

function Same(const A, B: TBytes): Boolean;
begin
  Result := (Length(A) = Length(B)) and ((A = nil) or CompareMem(@A[0], @B[0], Length(A)));
end;

function PackedWith(const AData: TBytes; ACodec: TBlockCodec; ALevel, AThreads: Integer;
  const AProgress: TCompressProgress = nil): TBytes;
begin
  var Input := TBytesStream.Create(AData);
  var Output := TBytesStream.Create;
  try
    PackStream(Input, Output, ACodec, ALevel, AThreads, AProgress);
    Result := Copy(Output.Bytes, 0, Output.Size);
  finally
    Output.Free;
    Input.Free;
  end;
end;

{ frame after frame, as a reader of any program does }
function FromZstd(const AData: TBytes; ASize: Integer): TBytes;
begin
  SetLength(Result, ASize + 1);
  var Context := OpenZstd(False);
  try
    var Taken := 0;
    var Made := 0;
    while Taken < Length(AData) do
    begin
      var Written, Used: Int64;
      if StepZstd(Context, @Result[Made], Length(Result) - Made, Written, @AData[Taken], Length(AData) - Taken, Used) < 0 then
        raise ECompressError.Create('zstd');
      Inc(Taken, Integer(Used));
      Inc(Made, Integer(Written));
      if (Used = 0) and (Written = 0) then
        Break;
    end;
    SetLength(Result, Made);
  finally
    CloseZstd(Context, False);
  end;
end;

procedure TCompressBlocksTests.SetUp;
begin
  FFolder := TPath.Combine(TPath.GetTempPath, 'compressblocks-' + IntToStr(GetCurrentProcessId));
  ForceDirectories(FFolder);
end;

procedure TCompressBlocksTests.TearDown;
begin
  TDirectory.Delete(FFolder, True);
end;

function TCompressBlocksTests.FileOf(const AName: string; const AData: TBytes): string;
begin
  Result := TPath.Combine(FFolder, AName);
  TFile.WriteAllBytes(Result, AData);
end;

procedure TCompressBlocksTests.LibraryIsThere;
begin
  TCheck.IsTrue(HasZstd);
  TCheck.IsTrue(HasLzma2);
end;

const
  Sizes: array[0..6] of Integer = (0, 1, 1000, DeflateBlockSize - 1, DeflateBlockSize, DeflateBlockSize + 1,
    5 * DeflateBlockSize + 77);

procedure TCompressBlocksTests.GzipComesBack;
begin
  for var Size in Sizes do
  begin
    var Data := Sample(Size);
    var Whole := PackedWith(Data, bcDeflate, 6, 4);
    TCheck.IsTrue(Same(Data, if Size = 0 then nil else TCompress.DecompressRaw(Whole, caGzip)), IntToStr(Size));
    { also with the reader that is not the library's }
    var Source := TBytesStream.Create(Whole);
    var Reader := TDecompressionStream.Create(Source, 31);
    try
      var Back: TBytes;
      SetLength(Back, Size + 1);
      var Count := 0;
      while True do
      begin
        var Part := Reader.Read(Back[Count], Length(Back) - Count);
        if Part <= 0 then
          Break;
        Inc(Count, Part);
      end;
      SetLength(Back, Count);
      TCheck.IsTrue(Same(Data, Back), IntToStr(Size));
    finally
      Reader.Free;
      Source.Free;
    end;
  end;
end;

procedure TCompressBlocksTests.ZstdComesBack;
begin
  for var Size in Sizes do
  begin
    var Data := Sample(Size);
    TCheck.IsTrue(Same(Data, FromZstd(PackedWith(Data, bcZstd, 5, 4), Size)), IntToStr(Size));
  end;
  { several frames }
  var Large := Sample(2 * ZstdBlockSize + 5);
  TCheck.IsTrue(Same(Large, FromZstd(PackedWith(Large, bcZstd, 1, 3), Length(Large))));
end;

procedure TCompressBlocksTests.XzComesBack;
begin
  for var Size in Sizes do
    if Size > 0 then
    begin
      var Data := Sample(Size);
      TCheck.IsTrue(Same(Data, TCompress.DecompressRaw(PackedWith(Data, bcLzma2, 2, 4), caLzma)), IntToStr(Size));
    end;
end;

procedure TCompressBlocksTests.ThreadsMakeNoDifference;
begin
  var Data := Sample(9 * DeflateBlockSize + 4321);
  for var Codec in [bcDeflate, bcZstd] do
    TCheck.IsTrue(Same(PackedWith(Data, Codec, 6, 1), PackedWith(Data, Codec, 6, 13)));

  { how LZMA2 is cut depends on the threads that were planned: the same plan makes the same }
  var Results: array[0..1] of TBytes;
  var Plan := TLzma2Plan.Make(1, 4, Length(Data));
  for var I := 0 to 1 do
  begin
    var Output := TBytesStream.Create;
    var Packer := TStreamPacker.CreateLzma2(
      procedure(AData: Pointer; ACount: Int64)
      begin
        Output.WriteBuffer(AData^, ACount);
      end, Plan, False);
    try
      Packer.Write(Data[0], Length(Data));
      Packer.Finish;
      Results[I] := Copy(Output.Bytes, 0, Output.Size);
    finally
      Packer.Free;
      Output.Free;
    end;
    Plan.Threads := 1;
    Plan.Room := 2;
  end;
  TCheck.IsTrue(Same(Results[0], Results[1]));
  TCheck.IsTrue(Same(Data, TCompress.DecompressRaw(Results[0], caLzma)));
end;

procedure TCompressBlocksTests.DamagedDataIsTold;
begin
  var Data := Sample(300000);
  for var Codec in [bcDeflate, bcZstd, bcLzma2] do
  begin
    var Whole := PackedWith(Data, Codec, 3, 2);
    for var I := 0 to 63 do
      Whole[Length(Whole) div 2 + I] := Whole[Length(Whole) div 2 + I] xor $5A;
    var Told := False;
    try
      var Back := case Codec of
        bcDeflate: TCompress.DecompressRaw(Whole, caGzip);
        bcZstd: FromZstd(Whole, Length(Data));
        else TCompress.DecompressRaw(Whole, caLzma);
      { Zstandard's frames have no checksum: other bytes are all that can be asked for }
      Told := not Same(Back, Data);
    except
      on ECompressError do
        Told := True;
    end;
    TCheck.IsTrue(Told, IntToStr(Ord(Codec)));
  end;
end;

procedure TCompressBlocksTests.ProgressCountsAll;
begin
  var Data := Sample(3 * DeflateBlockSize + 11);
  for var Codec in [bcDeflate, bcLzma2] do
  begin
    var Sum: Int64 := 0;
    PackedWith(Data, Codec, 1, 4,
      procedure(ABytes: Int64)
      begin
        TInterlocked.Add(Sum, ABytes);
      end);
    TCheck.Equal(Int64(Length(Data)), Sum);
  end;
end;

procedure TCompressBlocksTests.ProgressStops;
begin
  var Data := Sample(6 * DeflateBlockSize);
  for var Codec in [bcDeflate, bcLzma2] do
  begin
    var Kind := '';
    try
      PackedWith(Data, Codec, 1, 4,
        procedure(ABytes: Int64)
        begin
          if ABytes > 0 then
            raise EStopped.Create('stopped');
        end);
    except
      on Problem: Exception do
        Kind := Problem.ClassName + ' ' + Problem.Message;
    end;
    TCheck.Equal('EStopped stopped', Kind);
  end;
end;

procedure TCompressBlocksTests.WorkersReadTheFile;
const
  Overlap = 32768;
begin
  var Data := Sample(3 * DeflateBlockSize + 500);
  var Path := FileOf('large.bin', Data);
  var Joined: TBytes := nil;
  var Crc: Cardinal := 0;
  var Pool := TCompressPool.Create(4, 6);
  var Blocks: TArray<TCompressBlock> := nil;
  try
    var Offset := 0;
    while Offset < Length(Data) do
    begin
      var Block := TCompressBlock.Create;
      Blocks := Blocks + [Block];
      Block.Codec := bcDeflate;
      Block.SourcePath := Path;
      Block.Offset := Offset;
      Block.DictionarySize := if Offset > 0 then Overlap else 0;
      Block.InputSize := if Length(Data) - Offset > DeflateBlockSize then DeflateBlockSize else Length(Data) - Offset;
      Inc(Offset, Block.InputSize);
      Block.Last := Offset = Length(Data);
      Pool.Submit(Block);
    end;
    for var Block in Blocks do
    begin
      Pool.Finish(Block);
      Joined := Joined + Copy(Block.Output, 0, Block.OutputSize);
      Crc := CombineCrc(Crc, Block.Crc, Block.InputSize);
    end;
  finally
    Pool.Free;
    for var Block in Blocks do
      Block.Free;
  end;
  TCheck.IsTrue(Same(Data, TCompress.DecompressRaw(Joined, caDeflate)));
  TCheck.IsTrue(Crc = UpdateCrc(0, @Data[0], Length(Data)));
end;

procedure TCompressBlocksTests.ShrunkFileIsTold;
begin
  var Path := FileOf('small.bin', Sample(1000));
  var Pool := TCompressPool.Create(1, 6);
  try
    for var Name in [Path, Path + '.gone'] do
    begin
      var Block := TCompressBlock.Create;
      try
        Block.Codec := bcDeflate;
        Block.SourcePath := Name;
        Block.InputSize := 2000;
        Block.Last := True;
        Pool.Submit(Block);
        var Told := False;
        try
          Pool.Finish(Block);
        except
          on ECompressReadError do
            Told := True;
        end;
        TCheck.IsTrue(Told, Name);
      finally
        Block.Free;
      end;
    end;
  finally
    Pool.Free;
  end;
end;

procedure TCompressBlocksTests.AfterPackRunsOnWorker;
begin
  var Pool := TCompressPool.Create(2, 6);
  var Block := TNotedBlock.Create;
  try
    Block.Input := Sample(100);
    Block.InputSize := 100;
    Pool.Submit(Block);
    Pool.Finish(Block);
    TCheck.IsTrue(Block.Thread <> 0);
    TCheck.IsTrue(Block.Thread <> GetCurrentThreadId);
    TCheck.Equal(100, Block.OutputSize);
  finally
    Pool.Free;
    Block.Free;
  end;
end;

procedure TCompressBlocksTests.CrcOfPieces;
begin
  var Data := Sample(100003);
  var Whole := UpdateCrc(0, @Data[0], Length(Data));
  for var Cut in [1, 2, 4096, 65535, 100002] do
    TCheck.IsTrue(CombineCrc(UpdateCrc(0, @Data[0], Cut), UpdateCrc(0, @Data[Cut], Length(Data) - Cut),
      Length(Data) - Cut) = Whole, IntToStr(Cut));
  TCheck.IsTrue(CombineCrc(Whole, 0, 0) = Whole);
end;

procedure TCompressBlocksTests.FilesInOrder;
begin
  var Paths: TArray<string> := nil;
  for var I := 0 to 599 do
    Paths := Paths + [FileOf('f' + IntToStr(I), TEncoding.UTF8.GetBytes('file ' + IntToStr(I)))];
  Paths[100] := TPath.Combine(FFolder, 'missing');
  Paths[200] := FileOf('large', Sample(300 * 1024));
  Paths[300] := FileOf('empty', nil);
  var Files := TReadAhead.Create(Paths);
  try
    for var I := 0 to High(Paths) do
    begin
      var Content := Files.Take;
      case I of
        100: TCheck.IsTrue(Content.Failure <> '');
        200:
          begin
            TCheck.IsTrue(Content.Stream <> nil);
            TCheck.Equal(Int64(300 * 1024), Content.Stream.Size);
            Content.Stream.Free;
          end;
        300: TCheck.IsTrue((Content.Data = nil) and (Content.Failure = ''));
      else
        TCheck.Equal('file ' + IntToStr(I), TEncoding.UTF8.GetString(Content.Data));
      end;
    end;
  finally
    Files.Free;
  end;
  { nobody has to take them all }
  TReadAhead.Create(Paths).Free;
end;

procedure TCompressBlocksTests.LockedFileIsTold;
begin
  var Path := FileOf('locked', Sample(5000));
  var Owner := TFileStream.Create(Path, fmOpenReadWrite or fmShareDenyNone);
  try
    TCheck.IsTrue(LockFile(Owner.Handle, 0, 0, 5000, 0));
    var Reader := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      var Buffer: array[0..99] of Byte;
      var Told := False;
      try
        ReadPart(Reader, Buffer, SizeOf(Buffer));
      except
        on ECompressReadError do
          Told := True;
      end;
      TCheck.IsTrue(Told);
    finally
      Reader.Free;
    end;
    UnlockFile(Owner.Handle, 0, 0, 5000, 0);
  finally
    Owner.Free;
  end;
end;

procedure TCompressBlocksTests.EachIndexOnce;
begin
  for var Threads in [1, 3, 50] do
  begin
    var Counts: TArray<Integer>;
    SetLength(Counts, 1000);
    ForEachIndex(Length(Counts), Threads,
      procedure(AIndex: Integer)
      begin
        TInterlocked.Increment(Counts[AIndex]);
      end);
    for var I := 0 to High(Counts) do
      if Counts[I] <> 1 then
        TCheck.Equal(1, Counts[I]);
  end;
  ForEachIndex(0, 4,
    procedure(AIndex: Integer)
    begin
      raise EStopped.Create('nothing to do');
    end);
end;

procedure TCompressBlocksTests.FirstExceptionComesOut;
begin
  var Done := 0;
  var Kind := '';
  try
    ForEachIndex(100000, 4,
      procedure(AIndex: Integer)
      begin
        if AIndex = 10 then
          raise EStopped.Create('ten');
        TInterlocked.Increment(Done);
      end);
  except
    on Problem: Exception do
      Kind := Problem.ClassName + ' ' + Problem.Message;
  end;
  TCheck.Equal('EStopped ten', Kind);
  TCheck.IsTrue(Done < 99999);
end;

procedure TCompressBlocksTests.LongPaths;
begin
  TCheck.Equal('C:\short.txt', LongPath('C:\short.txt'));
  var Name := StringOfChar('n', 250);
  TCheck.Equal('\\?\C:\' + Name, LongPath('C:\' + Name));
  TCheck.Equal('\\?\C:\a\' + Name, LongPath('C:/a/' + Name));
  TCheck.Equal('\\?\UNC\server\share\' + Name, LongPath('\\server\share\' + Name));
  TCheck.Equal('\\?\C:\' + Name, LongPath('\\?\C:\' + Name));
  TCheck.IsTrue(LongPath(Name).StartsWith('\\?\') and LongPath(Name).EndsWith('\' + Name));

  var Folder := TPath.Combine(FFolder, StringOfChar('d', 200));
  var Path := TPath.Combine(Folder, StringOfChar('f', 100));
  ForceDirectories(LongPath(Folder));
  TFile.WriteAllBytes(LongPath(Path), Sample(10));
  var Files := TReadAhead.Create([Path]);
  try
    TCheck.Equal(10, Length(Files.Take.Data));
  finally
    Files.Free;
  end;
  System.SysUtils.DeleteFile(LongPath(Path));
end;

procedure TCompressBlocksTests.ArchiveKeepsNames;
begin
  var Path := TPath.Combine(TPath.GetTempPath, 'lumi-names-' + TPath.GetGUIDFileName(False) + '.bin');
  try
    for var Format in [safSevenZip, safZip, safTarGz] do
      for var Name in ['plain.txt', '한글 이름.txt', 'é.txt', '폴더/漢字.txt'] do
      begin
        var Writer := TArchiveWriter.Create(Path, Format);
        try
          Writer.AddBuffer(Name, [1, 2, 3]);
          Writer.Finish;
        finally
          Writer.Free;
        end;
        var Reader := TArchiveReader.CreateFromFile(Path);
        try
          var Entry: TArchiveEntry;
          CheckTrue(Reader.Next(Entry), Name);
          CheckEquals(Name, Entry.Name, IntToStr(Ord(Format)));
        finally
          Reader.Free;
        end;
      end;
  finally
    TFile.Delete(Path);
  end;
end;

initialization
  RegisterTest(TCompressBlocksTests);

end.
