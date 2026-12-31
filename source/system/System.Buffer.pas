/// <summary>
///   Buffer primitives: TByteBuffer (typed binary writer/reader),
///     TRingBuffer&lt;T&gt; (fixed-capacity circular FIFO), TByteArrayPool (.NET style array pool).
///     ByteBuffer/RingBuffer are single-threaded, ArrayPool is thread-safe.
/// </summary>
unit System.Buffer;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

resourcestring
  SByteBufferSizeLimitExceeded = 'ByteBuffer 크기 한계 초과: %d';
  SByteBufferReadBoundsExceeded = 'ByteBuffer 읽기 경계 초과: pos=%d need=%d len=%d';
  SByteBufferPositionOutOfRange = 'ByteBuffer Position 범위 초과: %d (len=%d)';
  SRingBufferCapacityMustBePositive = 'TRingBuffer 용량은 1 이상이어야 함';
  SRingBufferEmpty = 'TRingBuffer 비어있음';

type
  /// <summary>Exception used for size limit, read boundary and cursor range violations of the byte buffer, and for an invalid capacity or querying an empty circular buffer.</summary>
  EBufferError = class(Exception);

  /// <summary>
  ///   Byte order.
  /// </summary>
  TByteOrder = (enLittle, enBig);

  /// <summary>
  ///   Growable typed binary buffer. Appends at the end (WriteXxx), reads with a cursor (ReadXxx).
  ///     Endianness defaults to LE (native x64), BE can be specified. Single-threaded.
  /// </summary>
  TByteBuffer = class
  strict private
    FBytes: TBytes;
    FLength: Integer;
    FReadPos: Integer;

    procedure EnsureCapacity(AExtra: Integer);
    procedure NeedRead(ACount: Integer);
    procedure ReadRaw(var ADest; ASize: Integer);
    procedure SetPosition(AValue: Integer);
    procedure WriteRaw(const ASource; ASize: Integer);
  public
    constructor Create(ACapacity: Integer = 0);

    /// <summary>Resets the stored length and read cursor to 0. The allocated space is kept.</summary>
    procedure Clear;
    /// <summary>Reads an unsigned 8-bit integer at the current cursor and advances the cursor by 1 byte.</summary>
    function  ReadU8: Byte;
    /// <summary>Reads an unsigned 16-bit integer in the given byte order at the current cursor and advances the cursor by 2 bytes.</summary>
    function  ReadU16(AEndian: TByteOrder = enLittle): UInt16;
    /// <summary>Reads an unsigned 32-bit integer in the given byte order at the current cursor and advances the cursor by 4 bytes.</summary>
    function  ReadU32(AEndian: TByteOrder = enLittle): UInt32;
    /// <summary>Reads an unsigned 64-bit integer in the given byte order at the current cursor and advances the cursor by 8 bytes.</summary>
    function  ReadU64(AEndian: TByteOrder = enLittle): UInt64;
    /// <summary>Reads a signed 16-bit integer in the given byte order at the current cursor and advances the cursor by 2 bytes.</summary>
    function  ReadI16(AEndian: TByteOrder = enLittle): Int16;
    /// <summary>Reads a signed 32-bit integer in the given byte order at the current cursor and advances the cursor by 4 bytes.</summary>
    function  ReadI32(AEndian: TByteOrder = enLittle): Int32;
    /// <summary>Reads a signed 64-bit integer in the given byte order at the current cursor and advances the cursor by 8 bytes.</summary>
    function  ReadI64(AEndian: TByteOrder = enLittle): Int64;
    /// <summary>Reads a single-precision real in the given byte order at the current cursor and advances the cursor by 4 bytes.</summary>
    function  ReadSingle(AEndian: TByteOrder = enLittle): Single;
    /// <summary>Reads a double-precision real in the given byte order at the current cursor and advances the cursor by 8 bytes.</summary>
    function  ReadDouble(AEndian: TByteOrder = enLittle): Double;
    /// <summary>Copies ACount bytes from the current cursor into a new array and advances the cursor by that much.</summary>
    /// <remarks>If ACount is 0 or less, keeps the cursor and returns nil. EBufferError if not enough bytes to read.</remarks>
    function  ReadBytes(ACount: Integer): TBytes;
    /// <summary>Returns the number of bytes remaining from the read cursor to the end of the stored data.</summary>
    function  Remaining: Integer;
    /// <summary>Returns a new array copy of all stored bytes regardless of the read cursor position.</summary>
    function  ToBytes: TBytes;
    /// <summary>Appends the bytes of an array to the end of the buffer.</summary>
    procedure WriteBytes(const ABytes: TBytes);
    /// <summary>Appends an unsigned 8-bit integer as 1 byte to the end of the buffer.</summary>
    procedure WriteU8(AValue: Byte);
    /// <summary>Appends an unsigned 16-bit integer in the given byte order to the end of the buffer.</summary>
    procedure WriteU16(AValue: UInt16; AEndian: TByteOrder = enLittle);
    /// <summary>Appends an unsigned 32-bit integer in the given byte order to the end of the buffer.</summary>
    procedure WriteU32(AValue: UInt32; AEndian: TByteOrder = enLittle);
    /// <summary>Appends an unsigned 64-bit integer in the given byte order to the end of the buffer.</summary>
    procedure WriteU64(AValue: UInt64; AEndian: TByteOrder = enLittle);
    /// <summary>Appends a signed 16-bit integer in the given byte order to the end of the buffer.</summary>
    procedure WriteI16(AValue: Int16; AEndian: TByteOrder = enLittle);
    /// <summary>Appends a signed 32-bit integer in the given byte order to the end of the buffer.</summary>
    procedure WriteI32(AValue: Int32; AEndian: TByteOrder = enLittle);
    /// <summary>Appends a signed 64-bit integer in the given byte order to the end of the buffer.</summary>
    procedure WriteI64(AValue: Int64; AEndian: TByteOrder = enLittle);
    /// <summary>Appends the bit pattern of a single-precision real in the given byte order to the end of the buffer.</summary>
    procedure WriteSingle(AValue: Single; AEndian: TByteOrder = enLittle);
    /// <summary>Appends the bit pattern of a double-precision real in the given byte order to the end of the buffer.</summary>
    procedure WriteDouble(AValue: Double; AEndian: TByteOrder = enLittle);
    /// <summary>Converts a string to bytes of the given encoding (default UTF-8) and appends them to the end of the buffer.</summary>
    /// <remarks>Writes only the encoded bytes. No length prefix, BOM or terminator is added.</remarks>
    procedure WriteString(const AValue: string; AEncoding: TEncoding = nil);

    /// <summary>Total number of bytes stored in the buffer.</summary>
    property Length: Integer read FLength;
    /// <summary>Offset of the next byte to read. Can be set from 0 to Length.</summary>
    property Position: Integer read FReadPos write SetPosition;
  end;

  /// <summary>
  ///   Fixed-capacity circular FIFO. Push overwrites the oldest item when full,
  ///     TryPush returns false when full. Single-threaded.
  /// </summary>
  TRingBuffer<T> = class
  strict private
    FCapacity: Integer;
    FCount: Integer;
    FHead: Integer;
    FItems: TArray<T>;
  public
    constructor Create(ACapacity: Integer);

    /// <summary>Removes all stored items and empties the circular buffer.</summary>
    procedure Clear;
    /// <summary>Returns true if no item is stored.</summary>
    function  IsEmpty: Boolean;
    /// <summary>Returns true if the stored item count has reached capacity.</summary>
    function  IsFull: Boolean;
    /// <summary>Returns the oldest item while leaving it in place. EBufferError if empty.</summary>
    function  Peek: T;
    /// <summary>
    ///   Removes and returns the oldest item. EBufferError if empty.
    /// </summary>
    function  Pop: T;
    /// <summary>
    ///   Adds. If full, overwrites the oldest item (always succeeds).
    /// </summary>
    procedure Push(const AItem: T);
    /// <summary>
    ///   Array in oldest→newest order.
    /// </summary>
    function  ToArray: TArray<T>;
    /// <summary>
    ///   Removes and returns the oldest item. false if empty.
    /// </summary>
    function  TryPop(out AItem: T): Boolean;
    /// <summary>
    ///   Adds. false if full (does not overwrite).
    /// </summary>
    function  TryPush(const AItem: T): Boolean;

    /// <summary>Maximum number of items that can be stored in the circular buffer at once.</summary>
    property Capacity: Integer read FCapacity;
    /// <summary>Number of items currently stored in the circular buffer.</summary>
    property Count: Integer read FCount;
  end;

  /// <summary>
  ///   .NET ArrayPool style byte array pool. Power-of-2 buckets, thread-safe.
  ///     Rent(min) returns an array of at least min (rounded up to a power of 2): it may be larger than requested.
  /// </summary>
  TByteArrayPool = class
  strict private
    class var FShared: TByteArrayPool;

    class destructor Destroy;
    class function GetShared: TByteArrayPool; static;
  private
    FBucketCount: array of Integer;
    FBuckets: array of TArray<TBytes>;
    FLock: TRTLCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   Rents an array of at least AMinSize (rounded up to a power of 2).
    /// </summary>
    function  Rent(AMinSize: Integer): TBytes;
    /// <summary>
    ///   Returns an array. If AClear=True, zeroes it before keeping it.
    ///     Silently discarded if the length is 0, not a power of 2, outside the pool range (16B to 1MB), or the bucket is full.
    /// </summary>
    procedure Return(const ABytes: TBytes; AClear: Boolean = False);

    /// <summary>
    ///   Process-wide singleton.
    /// </summary>
    class property Shared: TByteArrayPool read GetShared;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'endian swap'}
function Swap16(AValue: UInt16): UInt16; inline;
begin
  Result := (AValue shr 8) or (AValue shl 8);
end;

function Swap32(AValue: UInt32): UInt32; inline;
begin
  Result := ((AValue and $000000FF) shl 24) or ((AValue and $0000FF00) shl 8) or
            ((AValue and $00FF0000) shr 8) or ((AValue and $FF000000) shr 24);
end;

function Swap64(AValue: UInt64): UInt64; inline;
begin
  Result := (UInt64(Swap32(UInt32(AValue))) shl 32) or UInt64(Swap32(UInt32(AValue shr 32)));
end;
{$ENDREGION}

{$REGION 'TByteBuffer'}
constructor TByteBuffer.Create(ACapacity: Integer);
begin
  inherited Create;

  if ACapacity > 0 then
    SetLength(FBytes, ACapacity);

  FLength := 0;
  FReadPos := 0;
end;

procedure TByteBuffer.EnsureCapacity(AExtra: Integer);
begin
  if AExtra <= 0 then
    Exit;

  if Int64(FLength) + AExtra <= System.Length(FBytes) then
    Exit;

  var LRequired := Int64(FLength) + AExtra;
  var LNew := Int64(System.Length(FBytes)) * 2;
  if LNew = 0 then
    LNew := 16;

  while LNew < LRequired do
    LNew := LNew * 2;

  if LNew > High(Integer) then
    raise EBufferError.Create(SRes(@SByteBufferSizeLimitExceeded, [LRequired]));

  SetLength(FBytes, Integer(LNew));
end;

procedure TByteBuffer.WriteRaw(const ASource; ASize: Integer);
begin
  EnsureCapacity(ASize);
  Move(ASource, FBytes[FLength], ASize);
  Inc(FLength, ASize);
end;

procedure TByteBuffer.NeedRead(ACount: Integer);
begin
  // 주의: `FReadPos + ACount` 로 더하면 밖에서 온 큰 길이에서 합이 음수로 넘쳐 검사를 통과한다.
  if (ACount < 0) or (ACount > FLength - FReadPos) then
    raise EBufferError.Create(SRes(@SByteBufferReadBoundsExceeded, [FReadPos, ACount, FLength]));
end;

procedure TByteBuffer.ReadRaw(var ADest; ASize: Integer);
begin
  NeedRead(ASize);
  Move(FBytes[FReadPos], ADest, ASize);
  Inc(FReadPos, ASize);
end;

procedure TByteBuffer.SetPosition(AValue: Integer);
begin
  if (AValue < 0) or (AValue > FLength) then
    raise EBufferError.Create(SRes(@SByteBufferPositionOutOfRange, [AValue, FLength]));
  FReadPos := AValue;
end;

procedure TByteBuffer.WriteBytes(const ABytes: TBytes);
begin
  if System.Length(ABytes) > 0 then
    WriteRaw(ABytes[0], System.Length(ABytes));
end;

procedure TByteBuffer.WriteU8(AValue: Byte);
begin
  WriteRaw(AValue, 1);
end;

procedure TByteBuffer.WriteU16(AValue: UInt16; AEndian: TByteOrder);
begin
  if AEndian = enBig then
    AValue := Swap16(AValue);

  WriteRaw(AValue, 2);
end;

procedure TByteBuffer.WriteU32(AValue: UInt32; AEndian: TByteOrder);
begin
  if AEndian = enBig then
    AValue := Swap32(AValue);

  WriteRaw(AValue, 4);
end;

procedure TByteBuffer.WriteU64(AValue: UInt64; AEndian: TByteOrder);
begin
  if AEndian = enBig then
    AValue := Swap64(AValue);

  WriteRaw(AValue, 8);
end;

procedure TByteBuffer.WriteI16(AValue: Int16; AEndian: TByteOrder);
begin
  WriteU16(UInt16(AValue), AEndian);
end;

procedure TByteBuffer.WriteI32(AValue: Int32; AEndian: TByteOrder);
begin
  WriteU32(UInt32(AValue), AEndian);
end;

procedure TByteBuffer.WriteI64(AValue: Int64; AEndian: TByteOrder);
begin
  WriteU64(UInt64(AValue), AEndian);
end;

procedure TByteBuffer.WriteSingle(AValue: Single; AEndian: TByteOrder);
begin
  WriteU32(PUInt32(@AValue)^, AEndian);
end;

procedure TByteBuffer.WriteDouble(AValue: Double; AEndian: TByteOrder);
begin
  WriteU64(PUInt64(@AValue)^, AEndian);
end;

procedure TByteBuffer.WriteString(const AValue: string; AEncoding: TEncoding);
begin
  if AEncoding = nil then
    AEncoding := TEncoding.UTF8;

  WriteBytes(AEncoding.GetBytes(AValue));
end;

function TByteBuffer.ReadU8: Byte;
begin
  ReadRaw(Result, 1);
end;

function TByteBuffer.ReadU16(AEndian: TByteOrder): UInt16;
begin
  ReadRaw(Result, 2);
  if AEndian = enBig then
    Result := Swap16(Result);
end;

function TByteBuffer.ReadU32(AEndian: TByteOrder): UInt32;
begin
  ReadRaw(Result, 4);
  if AEndian = enBig then
    Result := Swap32(Result);
end;

function TByteBuffer.ReadU64(AEndian: TByteOrder): UInt64;
begin
  ReadRaw(Result, 8);
  if AEndian = enBig then
    Result := Swap64(Result);
end;

function TByteBuffer.ReadI16(AEndian: TByteOrder): Int16;
begin
  Result := Int16(ReadU16(AEndian));
end;

function TByteBuffer.ReadI32(AEndian: TByteOrder): Int32;
begin
  Result := Int32(ReadU32(AEndian));
end;

function TByteBuffer.ReadI64(AEndian: TByteOrder): Int64;
begin
  Result := Int64(ReadU64(AEndian));
end;

function TByteBuffer.ReadSingle(AEndian: TByteOrder): Single;
begin
  var LU := ReadU32(AEndian);
  Result := PSingle(@LU)^;
end;

function TByteBuffer.ReadDouble(AEndian: TByteOrder): Double;
begin
  var LU := ReadU64(AEndian);
  Result := PDouble(@LU)^;
end;

function TByteBuffer.ReadBytes(ACount: Integer): TBytes;
begin
  if ACount <= 0 then
    Exit(nil);

  NeedRead(ACount);
  SetLength(Result, ACount);
  if ACount > 0 then
    Move(FBytes[FReadPos], Result[0], ACount);

  Inc(FReadPos, ACount);
end;

function TByteBuffer.Remaining: Integer;
begin
  Result := FLength - FReadPos;
end;

function TByteBuffer.ToBytes: TBytes;
begin
  SetLength(Result, FLength);
  if FLength > 0 then
    Move(FBytes[0], Result[0], FLength);
end;

procedure TByteBuffer.Clear;
begin
  FLength := 0;
  FReadPos := 0;
end;
{$ENDREGION}

{$REGION 'TRingBuffer<T>'}
constructor TRingBuffer<T>.Create(ACapacity: Integer);
begin
  inherited Create;

  if ACapacity <= 0 then
    raise EBufferError.Create(SRes(@SRingBufferCapacityMustBePositive));

  FCapacity := ACapacity;
  SetLength(FItems, ACapacity);
  FHead := 0;
  FCount := 0;
end;

procedure TRingBuffer<T>.Push(const AItem: T);
begin
  FItems[(FHead + FCount) mod FCapacity] := AItem;
  if FCount = FCapacity then
    FHead := (FHead + 1) mod FCapacity    // 가득 → 가장 오래된 것 밀어냄
  else
    Inc(FCount);
end;

function TRingBuffer<T>.TryPush(const AItem: T): Boolean;
begin
  if FCount = FCapacity then
    Exit(False);

  FItems[(FHead + FCount) mod FCapacity] := AItem;
  Inc(FCount);
  Result := True;
end;

function TRingBuffer<T>.Pop: T;
begin
  if FCount = 0 then
    raise EBufferError.Create(SRes(@SRingBufferEmpty));

  Result := FItems[FHead];
  FItems[FHead] := Default(T);
  FHead := (FHead + 1) mod FCapacity;
  Dec(FCount);
end;

function TRingBuffer<T>.TryPop(out AItem: T): Boolean;
begin
  if FCount = 0 then
    Exit(False);

  AItem := FItems[FHead];
  FItems[FHead] := Default(T);
  FHead := (FHead + 1) mod FCapacity;
  Dec(FCount);
  Result := True;
end;

function TRingBuffer<T>.Peek: T;
begin
  if FCount = 0 then
    raise EBufferError.Create(SRes(@SRingBufferEmpty));

  Result := FItems[FHead];
end;

function TRingBuffer<T>.IsEmpty: Boolean;
begin
  Result := FCount = 0;
end;

function TRingBuffer<T>.IsFull: Boolean;
begin
  Result := FCount = FCapacity;
end;

procedure TRingBuffer<T>.Clear;
begin
  for var I := 0 to FCapacity - 1 do
    FItems[I] := Default(T);
  FHead := 0;
  FCount := 0;
end;

function TRingBuffer<T>.ToArray: TArray<T>;
begin
  SetLength(Result, FCount);
  for var I := 0 to FCount - 1 do
    Result[I] := FItems[(FHead + I) mod FCapacity];
end;
{$ENDREGION}

{$REGION 'TByteArrayPool'}
const
  CMinPow = 4;          // 16 bytes
  CMaxPow = 20;         // 1 MB
  CMaxPerBucket = 32;

constructor TByteArrayPool.Create;
begin
  inherited Create;

  InitCriticalSection(FLock);
  SetLength(FBuckets, CMaxPow - CMinPow + 1);
  SetLength(FBucketCount, CMaxPow - CMinPow + 1);
  for var I := 0 to System.Length(FBuckets) - 1 do
    SetLength(FBuckets[I], CMaxPerBucket);
end;

destructor TByteArrayPool.Destroy;
begin
  DoneCriticalSection(FLock);
  inherited;
end;

class destructor TByteArrayPool.Destroy;
begin
  FShared.Free;
end;

class function TByteArrayPool.GetShared: TByteArrayPool;
begin
  if FShared = nil then
  begin
    var LNew := TByteArrayPool.Create;
    if AtomicCmpExchange(Pointer(FShared), Pointer(LNew), nil) <> nil then
      LNew.Free;   // 경쟁에서 진 스레드: 자기 인스턴스 폐기(누수 방지)
  end;

  Result := FShared;
end;

function TByteArrayPool.Rent(AMinSize: Integer): TBytes;
begin
  if AMinSize <= 0 then
    Exit(nil);

  if AMinSize > (1 shl CMaxPow) then
  begin
    SetLength(Result, AMinSize);   // 너무 커서 풀링 안 함
    Exit;
  end;

  var LPow := CMinPow;
  while (1 shl LPow) < AMinSize do
    Inc(LPow);

  var LIdx := LPow - CMinPow;

  Result := nil;
  EnterCriticalSection(FLock);
  try
    if FBucketCount[LIdx] > 0 then
    begin
      Dec(FBucketCount[LIdx]);
      Result := FBuckets[LIdx][FBucketCount[LIdx]];
      FBuckets[LIdx][FBucketCount[LIdx]] := nil;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;

  if Result = nil then
    SetLength(Result, 1 shl LPow);
end;

procedure TByteArrayPool.Return(const ABytes: TBytes; AClear: Boolean);
begin
  var LLen := System.Length(ABytes);
  if LLen = 0 then
    Exit;

  if (LLen and (LLen - 1)) <> 0 then
    Exit;                          // 2의 거듭제곱 아님 → 버림

  var LPow := 0;
  var LV := LLen;
  while LV > 1 do
  begin
    LV := LV shr 1;
    Inc(LPow);
  end;

  if (LPow < CMinPow) or (LPow > CMaxPow) then
    Exit;

  if AClear then
    FillChar(ABytes[0], LLen, 0);

  var LIdx := LPow - CMinPow;
  EnterCriticalSection(FLock);
  try
    if FBucketCount[LIdx] < CMaxPerBucket then
    begin
      FBuckets[LIdx][FBucketCount[LIdx]] := ABytes;
      Inc(FBucketCount[LIdx]);
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  BufferResStrings: array[0..4] of TResStringItem;

initialization
  BufferResStrings[0].Res := @SByteBufferSizeLimitExceeded; BufferResStrings[0].Name := 'SByteBufferSizeLimitExceeded';
  BufferResStrings[1].Res := @SByteBufferReadBoundsExceeded; BufferResStrings[1].Name := 'SByteBufferReadBoundsExceeded';
  BufferResStrings[2].Res := @SByteBufferPositionOutOfRange; BufferResStrings[2].Name := 'SByteBufferPositionOutOfRange';
  BufferResStrings[3].Res := @SRingBufferCapacityMustBePositive; BufferResStrings[3].Name := 'SRingBufferCapacityMustBePositive';
  BufferResStrings[4].Res := @SRingBufferEmpty; BufferResStrings[4].Name := 'SRingBufferEmpty';
  RegisterLangStrings('System.Buffer', BufferResStrings);

finalization
  UnregisterLangStrings(BufferResStrings);

end.
