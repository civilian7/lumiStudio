unit System.Compress.Blocks;

{ Deflate, Zstandard and LZMA2 on every core. The data, of one file or of many, is cut into blocks (deflate: 1 MB); worker
  threads pack them side by side and the caller takes the results back in order. A block starts with the 32 KB before it
  as its dictionary and ends on a byte boundary, so the blocks of one file, put together, are one ordinary deflate
  stream, and next to nothing is lost in size. A checksum is made per block too and put together by the caller (CombineCrc).
  A Zstandard block is a frame of its own: the format allows several in a row.
  LZMA2 blocks are cut and joined by System.Compress.StreamPacker, as System.Compress.Lzma2 plans it. Whoever wants one
  stream takes that unit; this one is for formats that put many packed files into one (ZIP). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.Compress.Lzma2;
{$ENDREGION}

const
  DeflateBlockSize = 1 shl 20;
  ZstdBlockSize = 4 shl 20;

type
  { bcStore: kept as it is, only the checksum is made }
  TBlockCodec = (bcStore, bcDeflate, bcZstd, bcLzma2);

  { bytes that were packed since the last call; from the worker's thread. An exception stops the block, and
    TCompressPool.Finish raises it }
  TCompressProgress = reference to procedure(ABytes: Int64);

  TCompressBlock = class
  private
    FReady: TEvent;
    FFailure: TObject;
  protected
    { on the worker, when the data is packed: for what takes long too and belongs to the block (a key made of a password) }
    procedure AfterPack; virtual;
  public
    Input: TBytes;
    InputSize: Integer;
    Dictionary: TBytes;
    { of a large file: the worker reads the input itself, InputSize bytes from Offset on, and what is before them for the
      dictionary. The file must not change its size until the block is finished }
    SourcePath: string;
    Offset: Int64;
    DictionarySize: Integer;
    { bcLzma2: the end mark stays behind the data }
    Last: Boolean;
    { bcLzma2, which takes long: OnProgress is told about Progress bytes, in parts, while the block is packed }
    OnProgress: TCompressProgress;
    Progress: Int64;
    Codec: TBlockCodec;
    Output: TBytes;
    OutputSize: Integer;
    Crc: Cardinal;
    { the caller's }
    Owner: TObject;
    First: Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

  TCompressPool = class
  private
    FLevel: Integer;
    FPlan: TLzma2Plan;
    FThreads: TArray<TThread>;
    FWork: TQueue<TCompressBlock>;
    FLock: TCriticalSection;
    FAvailable: TSemaphore;
    FStopping: Boolean;
    procedure Run;
    procedure PackLzma2(APacker: TLzma2Packer; ABlock: TCompressBlock);
  public
    constructor Create(AThreads, ALevel: Integer);
    constructor CreateLzma2(const APlan: TLzma2Plan);
    destructor Destroy; override;
    procedure Submit(ABlock: TCompressBlock);
    { waits for the block; raises what went wrong with it }
    procedure Finish(ABlock: TCompressBlock);
    function ThreadCount: Integer;
  end;

{ the checksum of two pieces of data, one after the other, from the checksum of each }
function CombineCrc(AFirst, ASecond: Cardinal; ASecondSize: Int64): Cardinal;

implementation

{$REGION 'uses'}
uses
  System.ZLib,
  System.Lang,
  System.SafePaths,
  System.Compress,
  System.Compress.Codec,
  System.Compress.ReadAhead;
{$ENDREGION}

type
  TCrcMatrix = array[0..31] of Cardinal;

function Multiply(const AMatrix: TCrcMatrix; AVector: Cardinal): Cardinal;
begin
  Result := 0;
  var Row := 0;
  while AVector <> 0 do
  begin
    if Odd(AVector) then
      Result := Result xor AMatrix[Row];
    AVector := AVector shr 1;
    Inc(Row);
  end;
end;

procedure Square(out AResult: TCrcMatrix; const AMatrix: TCrcMatrix);
begin
  for var I := 0 to 31 do
    AResult[I] := Multiply(AMatrix, AMatrix[I]);
end;

{ zlib's crc32_combine: AFirst taken through ASecondSize zero bytes by squaring the operator of one zero bit }
function CombineCrc(AFirst, ASecond: Cardinal; ASecondSize: Int64): Cardinal;
var
  Odds, Evens: TCrcMatrix;
begin
  if ASecondSize <= 0 then
    Exit(AFirst);
  Odds[0] := $EDB88320;
  for var I := 1 to 31 do
    Odds[I] := Cardinal(1) shl (I - 1);
  Square(Evens, Odds);
  Square(Odds, Evens);
  repeat
    Square(Evens, Odds);
    if Odd(ASecondSize) then
      AFirst := Multiply(Evens, AFirst);
    ASecondSize := ASecondSize shr 1;
    if ASecondSize = 0 then
      Break;
    Square(Odds, Evens);
    if Odd(ASecondSize) then
      AFirst := Multiply(Odds, AFirst);
    ASecondSize := ASecondSize shr 1;
  until ASecondSize = 0;
  Result := AFirst xor ASecond;
end;

{ TCompressBlock }

constructor TCompressBlock.Create;
begin
  inherited Create;
  FReady := TEvent.Create(nil, True, False, '');
end;

destructor TCompressBlock.Destroy;
begin
  FFailure.Free;
  FReady.Free;
  inherited;
end;

procedure TCompressBlock.AfterPack;
begin
end;

{ TCompressPool }

constructor TCompressPool.Create(AThreads, ALevel: Integer);
begin
  inherited Create;
  FLevel := ALevel;
  FLock := TCriticalSection.Create;
  FWork := TQueue<TCompressBlock>.Create;
  FAvailable := TSemaphore.Create(nil, 0, MaxInt, '');
  SetLength(FThreads, AThreads);
  for var I := 0 to High(FThreads) do
  begin
    FThreads[I] := TThread.CreateAnonymousThread(Run);
    FThreads[I].FreeOnTerminate := False;
    FThreads[I].Start;
  end;
end;

constructor TCompressPool.CreateLzma2(const APlan: TLzma2Plan);
begin
  FPlan := APlan;
  Create(APlan.Threads, APlan.Level);
end;

destructor TCompressPool.Destroy;
begin
  FStopping := True;
  for var I := 0 to High(FThreads) do
    FAvailable.Release;
  for var Worker in FThreads do
  begin
    Worker.WaitFor;
    Worker.Free;
  end;
  FAvailable.Free;
  FWork.Free;
  FLock.Free;
  inherited;
end;

function TCompressPool.ThreadCount: Integer;
begin
  Result := Length(FThreads);
end;

procedure TCompressPool.Submit(ABlock: TCompressBlock);
begin
  FLock.Enter;
  try
    FWork.Enqueue(ABlock);
  finally
    FLock.Leave;
  end;
  FAvailable.Release;
end;

procedure TCompressPool.Finish(ABlock: TCompressBlock);
begin
  ABlock.FReady.WaitFor(INFINITE);
  if ABlock.FFailure = nil then
    Exit;
  var Failure := ABlock.FFailure;
  ABlock.FFailure := nil;
  raise Failure;
end;

procedure TCompressPool.PackLzma2(APacker: TLzma2Packer; ABlock: TCompressBlock);
begin
  var Told: Int64 := 0;
  APacker.Pack(FPlan, ABlock.Dictionary, ABlock.Input, ABlock.InputSize, ABlock.Output, ABlock.OutputSize,
    procedure(ADone: Integer)
    begin
      if FStopping then
        raise ECompressError.Create('LZMA2');
      if not Assigned(ABlock.OnProgress) then
        Exit;
      var Reached := if ADone >= ABlock.InputSize then ABlock.Progress
        else ABlock.Progress * ADone div ABlock.InputSize;
      ABlock.OnProgress(Reached - Told);
      Told := Reached;
    end);
  if not ABlock.Last then
  begin
    Dec(ABlock.OutputSize);
    SetLength(ABlock.Output, ABlock.OutputSize);
  end;
  { large, and not needed any more }
  ABlock.Dictionary := nil;
  ABlock.Input := nil;
end;

procedure CompressBlock(var AStream: z_stream; ABlock: TCompressBlock);
const
  { a sync flush adds an empty stored block }
  FlushRoom = 64;
begin
  if ResetDeflate(AStream) <> Z_OK then
    raise ECompressError.Create('deflateReset');
  if Length(ABlock.Dictionary) > 0 then
    SetDeflateDictionary(AStream, @ABlock.Dictionary[0], Length(ABlock.Dictionary));

  SetLength(ABlock.Output, DeflateLimit(AStream, ABlock.InputSize) + FlushRoom);
  AStream.next_in := if ABlock.InputSize > 0 then @ABlock.Input[0] else nil;
  AStream.avail_in := ABlock.InputSize;
  AStream.next_out := @ABlock.Output[0];
  AStream.avail_out := Length(ABlock.Output);
  var Status := StepDeflate(AStream, if ABlock.Last then Z_FINISH else Z_SYNC_FLUSH);
  if (Status <> (if ABlock.Last then Z_STREAM_END else Z_OK)) or (AStream.avail_in <> 0) or
    (AStream.avail_out = 0) then
    raise ECompressError.CreateFmt('deflate: %d', [Status]);
  ABlock.OutputSize := Length(ABlock.Output) - Integer(AStream.avail_out);
end;

{ our 1 .. 9 as Zstandard's 1 .. 22: 9 still takes seconds, not minutes }
function ZstdLevel(ALevel: Integer): Integer;
begin
  Result := if ALevel <= 2 then 1 else if ALevel <= 4 then 3 else if ALevel = 5 then 5 else if ALevel <= 7 then 7 else 15;
end;

procedure CompressFrame(AContext: Pointer; ABlock: TCompressBlock; ALevel: Integer);
begin
  if AContext = nil then
    raise ECompressError.Create(SRes(@SCodecNotAvailable, ['Zstandard']));
  SetLength(ABlock.Output, ZstdLimit(ABlock.InputSize));
  var Size := CompressZstd(AContext, @ABlock.Output[0], Length(ABlock.Output), PByte(ABlock.Input), ABlock.InputSize,
    ZstdLevel(ALevel));
  if Size < 0 then
    raise ECompressError.Create('Zstandard');
  ABlock.OutputSize := Size;
end;

{ AReader: the file of the block before, most often the same }
procedure ReadInput(var AReader: TFileStream; var AReaderPath: string; ABlock: TCompressBlock);
begin
  if AReaderPath <> ABlock.SourcePath then
  begin
    AReaderPath := '';
    FreeAndNil(AReader);
    try
      AReader := TFileStream.Create(LongPath(ABlock.SourcePath), fmOpenRead or fmShareDenyNone);
    except
      on Problem: EStreamError do
        raise ECompressReadError.Create(Problem.Message);
    end;
    AReaderPath := ABlock.SourcePath;
  end;
  SetLength(ABlock.Dictionary, ABlock.DictionarySize);
  SetLength(ABlock.Input, ABlock.InputSize);
  AReader.Position := ABlock.Offset - ABlock.DictionarySize;
  try
    if ABlock.DictionarySize > 0 then
      AReader.ReadBuffer(ABlock.Dictionary[0], ABlock.DictionarySize);
    AReader.ReadBuffer(ABlock.Input[0], ABlock.InputSize);
  except
    on Problem: EStreamError do
      raise ECompressReadError.Create(SRes(@SCompressReadFailed, [ABlock.SourcePath + ' ' + Problem.Message]));
  end;
end;

procedure TCompressPool.Run;
var
  Stream: z_stream;
begin
  var Reader: TFileStream := nil;
  var ReaderPath := '';
  var Started := StartDeflate(Stream, FLevel) = Z_OK;
  var Zstd: Pointer := nil;
  var Lzma2: TLzma2Packer := nil;
  try
    while True do
    begin
      FAvailable.WaitFor(INFINITE);
      if FStopping then
        Break;
      var Block: TCompressBlock;
      FLock.Enter;
      try
        Block := FWork.Dequeue;
      finally
        FLock.Leave;
      end;

      try
        if Block.SourcePath <> '' then
          ReadInput(Reader, ReaderPath, Block);
        if Block.InputSize > 0 then
          Block.Crc := UpdateCrc(0, @Block.Input[0], Block.InputSize);
        case Block.Codec of
          bcDeflate:
            begin
              if not Started then
                raise ECompressError.Create('deflateInit2');
              CompressBlock(Stream, Block);
            end;
          bcZstd:
            begin
              if Zstd = nil then
                Zstd := OpenZstd(True);
              CompressFrame(Zstd, Block, FLevel);
            end;
          bcLzma2:
            begin
              if Lzma2 = nil then
                Lzma2 := TLzma2Packer.Create;
              PackLzma2(Lzma2, Block);
            end;
          bcStore:
            begin
              Block.Output := Block.Input;
              Block.OutputSize := Block.InputSize;
            end;
        end;
        Block.AfterPack;
        { given back here, side by side; the caller may store a whole file instead }
        if Block.SourcePath <> '' then
          Block.Input := nil;
      except
        on EOutOfMemory do
          Block.FFailure := ECompressError.Create(SRes(@SCompressNoMemory));
        on Exception do
          Block.FFailure := TObject(AcquireExceptionObject);
      end;
      Block.FReady.SetEvent;
    end;
  finally
    Reader.Free;
    CloseZstd(Zstd, True);
    Lzma2.Free;
    if Started then
      EndDeflate(Stream);
  end;
end;

end.
