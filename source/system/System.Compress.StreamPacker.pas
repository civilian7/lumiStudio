unit System.Compress.StreamPacker;

{ One stream packed on every core: what is around a tar (tgz, txz, tzst) or a single file (gz, xz, zst), and the folders
  of a 7z. It is cut into the blocks of System.Compress.Blocks, which are written in order. As gzip the result is one
  ordinary member, as Zstandard several frames in a row, as xz one stream with a block of its own for each segment; every
  reader takes them. LZMA2 without anything around it (7z) is one ordinary stream for each part.
  The simplest use is PackStream. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Compress.Blocks,
  System.Compress.Lzma2;
{$ENDREGION}

type
  { takes the packed data, in order, on the thread that calls the packer }
  TPackedWrite = reference to procedure(AData: Pointer; ACount: Int64);
  { what is written instead of the packed data (an encryption); ALast: the part ends with it }
  TPartFilter = reference to function(AData: Pointer; ACount: Integer; ALast: Boolean): TBytes;

  TStreamPacker = class
  private
    FOutput: TPackedWrite;
    FCodec: TBlockCodec;
    FPool: TCompressPool;
    FBlocks: TQueue<TCompressBlock>;
    FPlan: TLzma2Plan;
    { blocks of the segment that is being cut }
    FSegmentCount: Integer;
    { of an .xz }
    FFrame: TXzFrame;
    { the segment that is being written: its size goes in front of it }
    FSegment: TList<TBytes>;
    FSegmentPacked: Int64;
    { nil: nobody asks }
    FProgress: TCompressProgress;
    FOwed: Int64;
    FPartSizes: TList<Int64>;
    FFilter: TPartFilter;
    FRoom: Integer;
    FBlockSize: Integer;
    FInput: TBytes;
    FFilled: Integer;
    FDictionary: TBytes;
    FCrc: Cardinal;
    FSize: Int64;
    procedure Submit(ALast: Boolean);
    procedure WriteOldest;
    procedure WriteBytes(const AData: TBytes);
    procedure WriteLzma2(ABlock: TCompressBlock);
  public
    { ACodec: bcDeflate makes gzip, bcZstd Zstandard }
    constructor Create(const AOutput: TPackedWrite; ACodec: TBlockCodec; ALevel, AThreads: Integer);
    { ABare: without the frame of .xz }
    constructor CreateLzma2(const AOutput: TPackedWrite; const APlan: TLzma2Plan; ABare: Boolean;
      const AProgress: TCompressProgress = nil);
    destructor Destroy; override;
    procedure Write(const ABuffer; ACount: Int64);
    { LZMA2: so many bytes of the caller's count were in what was written; AProgress gets them when they are packed. LZMA2
      is slow, and reading runs far ahead of it }
    procedure CountInput(ABytes: Int64);
    { takes back the last bytes that were written; False: they are on their way already }
    function Undo(ACount: Int64): Boolean;
    { bare LZMA2: the stream ends here, the next one begins }
    procedure EndPart;
    { bare LZMA2: the packed size of each finished part; complete after Finish }
    property PartSizes: TList<Int64> read FPartSizes;
    { bare LZMA2: PartSizes are those before it }
    property Filter: TPartFilter read FFilter write FFilter;
    { what is left, and the end of the format }
    procedure Finish;
  end;

{ all of AInput from where it stands, packed onto AOutput: bcDeflate makes a .gz, bcZstd a .zst, bcLzma2 an .xz.
  AThreads 0: one for each processor. AProgress gets the bytes that were read, or for bcLzma2 those that were packed;
  its exception stops the work }
procedure PackStream(AInput, AOutput: TStream; ACodec: TBlockCodec; ALevel: Integer = 6; AThreads: Integer = 0;
  const AProgress: TCompressProgress = nil);

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

constructor TStreamPacker.Create(const AOutput: TPackedWrite; ACodec: TBlockCodec; ALevel, AThreads: Integer);
const
  { deflate, no flags, no time, system unknown }
  GzipHeader: array[0..9] of Byte = ($1F, $8B, 8, 0, 0, 0, 0, 0, 0, $FF);
begin
  inherited Create;
  FOutput := AOutput;
  FCodec := ACodec;
  FBlocks := TQueue<TCompressBlock>.Create;
  FPool := TCompressPool.Create(Max(AThreads, 1), ALevel);
  FRoom := if ACodec = bcZstd then FPool.ThreadCount + 4 else FPool.ThreadCount * 3 + 1;
  FBlockSize := if ACodec = bcZstd then ZstdBlockSize else DeflateBlockSize;
  if ACodec = bcDeflate then
    FOutput(@GzipHeader, SizeOf(GzipHeader));
end;

constructor TStreamPacker.CreateLzma2(const AOutput: TPackedWrite; const APlan: TLzma2Plan; ABare: Boolean;
  const AProgress: TCompressProgress);
begin
  inherited Create;
  FOutput := AOutput;
  FCodec := bcLzma2;
  FPlan := APlan;
  FProgress := AProgress;
  FBlocks := TQueue<TCompressBlock>.Create;
  FPool := TCompressPool.CreateLzma2(APlan);
  FRoom := APlan.Room;
  FBlockSize := APlan.BlockSize;
  if ABare then
  begin
    FPartSizes := TList<Int64>.Create;
    FPartSizes.Add(0);
  end
  else
  begin
    FFrame := TXzFrame.Create;
    FSegment := TList<TBytes>.Create;
    WriteBytes(TXzFrame.Head);
  end;
end;

destructor TStreamPacker.Destroy;
begin
  { the threads work on the blocks: they end first }
  FPool.Free;
  if FBlocks <> nil then
    while FBlocks.Count > 0 do
      FBlocks.Dequeue.Free;
  FBlocks.Free;
  FFrame.Free;
  FSegment.Free;
  FPartSizes.Free;
  inherited;
end;

procedure TStreamPacker.WriteBytes(const AData: TBytes);
begin
  if AData <> nil then
    FOutput(@AData[0], Length(AData));
end;

procedure TStreamPacker.CountInput(ABytes: Int64);
begin
  Inc(FOwed, ABytes);
end;

function TStreamPacker.Undo(ACount: Int64): Boolean;
begin
  Result := ACount <= FFilled;
  if Result then
    Dec(FFilled, ACount);
end;

procedure TStreamPacker.EndPart;
begin
  Submit(True);
end;

procedure TStreamPacker.Write(const ABuffer; ACount: Int64);
begin
  var Source := PByte(@ABuffer);
  while ACount > 0 do
  begin
    { only when more comes: the last block has to know that it is }
    if FFilled = FBlockSize then
      Submit(False);
    if FInput = nil then
      SetLength(FInput, FBlockSize);
    var Count := Integer(Min(ACount, FBlockSize - FFilled));
    Move(Source^, FInput[FFilled], Count);
    Inc(FFilled, Count);
    Inc(Source, Count);
    Dec(ACount, Count);
  end;
end;

procedure TStreamPacker.Submit(ALast: Boolean);
const
  DictionarySize = 32768;
begin
  var Block := TCompressBlock.Create;
  FBlocks.Enqueue(Block);
  Block.Codec := FCodec;
  Block.Last := ALast;
  Block.InputSize := FFilled;
  Block.Input := FInput;
  Block.Dictionary := FDictionary;
  if FCodec = bcLzma2 then
  begin
    Block.OnProgress := FProgress;
    Block.Progress := FOwed;
    FOwed := 0;
    Inc(FSegmentCount);
    var SegmentEnds := ALast or (FSegmentCount = FPlan.SegmentBlocks);
    { each segment of an .xz is a whole stream }
    Block.Last := ALast or SegmentEnds and (FFrame <> nil);
    if SegmentEnds then
    begin
      FSegmentCount := 0;
      FDictionary := nil;
    end
    else
      FDictionary := Copy(FInput, FFilled - FPlan.Overlap, FPlan.Overlap);
  end;
  if not ALast and (FCodec = bcDeflate) then
    FDictionary := Copy(FInput, FFilled - DictionarySize, DictionarySize);
  FInput := nil;
  FFilled := 0;
  FPool.Submit(Block);
  if FBlocks.Count >= FRoom then
    WriteOldest;
end;

procedure TStreamPacker.WriteLzma2(ABlock: TCompressBlock);
begin
  if FFrame = nil then
  begin
    if Assigned(FFilter) then
      WriteBytes(FFilter(@ABlock.Output[0], ABlock.OutputSize, ABlock.Last))
    else
      FOutput(@ABlock.Output[0], ABlock.OutputSize);
    FPartSizes[FPartSizes.Count - 1] := FPartSizes[FPartSizes.Count - 1] + ABlock.OutputSize;
    if ABlock.Last then
      FPartSizes.Add(0);
    Exit;
  end;
  FSegment.Add(ABlock.Output);
  Inc(FSegmentPacked, ABlock.OutputSize);
  FCrc := CombineCrc(FCrc, ABlock.Crc, ABlock.InputSize);
  Inc(FSize, ABlock.InputSize);
  if not ABlock.Last then
    Exit;
  { an empty file has no block at all }
  if FSize > 0 then
  begin
    var Head := TXzFrame.BlockHead(FPlan, FSegmentPacked, FSize);
    WriteBytes(Head);
    for var Data in FSegment do
      WriteBytes(Data);
    WriteBytes(FFrame.BlockTail(Length(Head), FSegmentPacked, FSize, FCrc));
  end;
  FSegment.Clear;
  FSegmentPacked := 0;
  FCrc := 0;
  FSize := 0;
end;

procedure TStreamPacker.WriteOldest;
begin
  var Block := FBlocks.Peek;
  FPool.Finish(Block);
  FBlocks.Dequeue;
  try
    if FCodec = bcLzma2 then
    begin
      WriteLzma2(Block);
      Exit;
    end;
    if Block.OutputSize > 0 then
      FOutput(@Block.Output[0], Block.OutputSize);
    FCrc := CombineCrc(FCrc, Block.Crc, Block.InputSize);
    Inc(FSize, Block.InputSize);
  finally
    Block.Free;
  end;
end;

procedure TStreamPacker.Finish;
begin
  { the user of bare LZMA2 ended its last part }
  if FPartSizes = nil then
    Submit(True);
  while FBlocks.Count > 0 do
    WriteOldest;
  if FCodec = bcDeflate then
  begin
    var Trailer: array[0..1] of Cardinal;
    Trailer[0] := FCrc;
    Trailer[1] := Cardinal(FSize and $FFFFFFFF);
    FOutput(@Trailer, SizeOf(Trailer));
  end;
  if FFrame <> nil then
    WriteBytes(FFrame.Tail);
end;

procedure PackStream(AInput, AOutput: TStream; ACodec: TBlockCodec; ALevel, AThreads: Integer;
  const AProgress: TCompressProgress);
begin
  var Threads := if AThreads > 0 then AThreads else TThread.ProcessorCount;
  var Output: TPackedWrite := procedure(AData: Pointer; ACount: Int64)
    begin
      AOutput.WriteBuffer(AData^, ACount);
    end;
  var Packer := if ACodec = bcLzma2 then TStreamPacker.CreateLzma2(Output,
      TLzma2Plan.Make(ALevel, Threads, AInput.Size - AInput.Position), False, AProgress)
    else TStreamPacker.Create(Output, ACodec, ALevel, Threads);
  try
    var Buffer: TBytes;
    SetLength(Buffer, 256 * 1024);
    while True do
    begin
      var Count := AInput.Read(Buffer[0], Length(Buffer));
      if Count <= 0 then
        Break;
      Packer.Write(Buffer[0], Count);
      if ACodec = bcLzma2 then
        Packer.CountInput(Count)
      else if Assigned(AProgress) then
        AProgress(Count);
    end;
    Packer.Finish;
  finally
    Packer.Free;
  end;
end;

end.
