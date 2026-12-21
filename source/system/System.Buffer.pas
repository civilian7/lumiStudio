/// <summary>
///   버퍼 프리미티브 — TByteBuffer(타입드 이진 writer/reader),
///     TRingBuffer&lt;T&gt;(고정용량 순환 FIFO), TByteArrayPool(.NET 스타일 배열 풀).
///     ByteBuffer/RingBuffer 는 단일스레드용, ArrayPool 은 스레드안전.
/// </summary>
unit System.Buffer;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.ArrayUtils;
{$ENDREGION}

resourcestring
  SByteBufferSizeLimitExceeded = 'ByteBuffer 크기 한계 초과: %d';
  SByteBufferReadBoundsExceeded = 'ByteBuffer 읽기 경계 초과: pos=%d need=%d len=%d';
  SByteBufferPositionOutOfRange = 'ByteBuffer Position 범위 초과: %d (len=%d)';
  SRingBufferCapacityMustBePositive = 'TRingBuffer 용량은 1 이상이어야 함';
  SRingBufferEmpty = 'TRingBuffer 비어있음';

type
  /// <summary>바이트 버퍼의 크기 한계·읽기 경계·커서 범위 위반과 순환 버퍼의 잘못된 용량·빈 상태 조회에 쓰는 예외.</summary>
  EBufferError = class(Exception);

  /// <summary>
  ///   바이트 순서.
  /// </summary>
  TByteOrder = (enLittle, enBig);

  /// <summary>
  ///   성장형 타입드 이진 버퍼. 끝에 append(WriteXxx), 커서로 읽기(ReadXxx).
  ///     엔디안 기본 LE(네이티브 x64), BE 명시 가능. 단일스레드용.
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

    /// <summary>저장된 전체 바이트를 복사해 스냅샷 스팬을 반환한다.</summary>
    function  AsSpan: TSpan<Byte>;
    /// <summary>저장 길이와 읽기 커서를 0 으로 되돌린다. 할당된 공간은 유지한다.</summary>
    procedure Clear;
    /// <summary>현재 커서에서 부호 없는 8비트 정수를 읽고 커서를 1바이트 전진시킨다.</summary>
    function  ReadU8: Byte;
    /// <summary>현재 커서에서 지정한 바이트 순서로 부호 없는 16비트 정수를 읽고 커서를 2바이트 전진시킨다.</summary>
    function  ReadU16(AEndian: TByteOrder = enLittle): UInt16;
    /// <summary>현재 커서에서 지정한 바이트 순서로 부호 없는 32비트 정수를 읽고 커서를 4바이트 전진시킨다.</summary>
    function  ReadU32(AEndian: TByteOrder = enLittle): UInt32;
    /// <summary>현재 커서에서 지정한 바이트 순서로 부호 없는 64비트 정수를 읽고 커서를 8바이트 전진시킨다.</summary>
    function  ReadU64(AEndian: TByteOrder = enLittle): UInt64;
    /// <summary>현재 커서에서 지정한 바이트 순서로 부호 있는 16비트 정수를 읽고 커서를 2바이트 전진시킨다.</summary>
    function  ReadI16(AEndian: TByteOrder = enLittle): Int16;
    /// <summary>현재 커서에서 지정한 바이트 순서로 부호 있는 32비트 정수를 읽고 커서를 4바이트 전진시킨다.</summary>
    function  ReadI32(AEndian: TByteOrder = enLittle): Int32;
    /// <summary>현재 커서에서 지정한 바이트 순서로 부호 있는 64비트 정수를 읽고 커서를 8바이트 전진시킨다.</summary>
    function  ReadI64(AEndian: TByteOrder = enLittle): Int64;
    /// <summary>현재 커서에서 지정한 바이트 순서로 단정밀도 실수를 읽고 커서를 4바이트 전진시킨다.</summary>
    function  ReadSingle(AEndian: TByteOrder = enLittle): Single;
    /// <summary>현재 커서에서 지정한 바이트 순서로 배정밀도 실수를 읽고 커서를 8바이트 전진시킨다.</summary>
    function  ReadDouble(AEndian: TByteOrder = enLittle): Double;
    /// <summary>현재 커서부터 ACount 바이트를 새 배열에 복사하고 커서를 그만큼 전진시킨다.</summary>
    /// <remarks>ACount 가 0 이하이면 커서를 유지하고 nil 을 반환한다. 읽을 바이트가 부족하면 EBufferError.</remarks>
    function  ReadBytes(ACount: Integer): TBytes;
    /// <summary>읽기 커서부터 저장된 데이터의 끝까지 남은 바이트 수를 반환한다.</summary>
    function  Remaining: Integer;
    /// <summary>읽기 커서 위치와 관계없이 저장된 전체 바이트를 새 배열에 복사해 반환한다.</summary>
    function  ToBytes: TBytes;
    /// <summary>배열의 바이트를 버퍼 끝에 덧붙인다.</summary>
    procedure WriteBytes(const ABytes: TBytes);
    /// <summary>스팬의 바이트를 복사해 버퍼 끝에 덧붙인다.</summary>
    procedure WriteSpan(const ASpan: TSpan<Byte>);
    /// <summary>부호 없는 8비트 정수를 1바이트로 버퍼 끝에 덧붙인다.</summary>
    procedure WriteU8(AValue: Byte);
    /// <summary>부호 없는 16비트 정수를 지정한 바이트 순서로 버퍼 끝에 덧붙인다.</summary>
    procedure WriteU16(AValue: UInt16; AEndian: TByteOrder = enLittle);
    /// <summary>부호 없는 32비트 정수를 지정한 바이트 순서로 버퍼 끝에 덧붙인다.</summary>
    procedure WriteU32(AValue: UInt32; AEndian: TByteOrder = enLittle);
    /// <summary>부호 없는 64비트 정수를 지정한 바이트 순서로 버퍼 끝에 덧붙인다.</summary>
    procedure WriteU64(AValue: UInt64; AEndian: TByteOrder = enLittle);
    /// <summary>부호 있는 16비트 정수를 지정한 바이트 순서로 버퍼 끝에 덧붙인다.</summary>
    procedure WriteI16(AValue: Int16; AEndian: TByteOrder = enLittle);
    /// <summary>부호 있는 32비트 정수를 지정한 바이트 순서로 버퍼 끝에 덧붙인다.</summary>
    procedure WriteI32(AValue: Int32; AEndian: TByteOrder = enLittle);
    /// <summary>부호 있는 64비트 정수를 지정한 바이트 순서로 버퍼 끝에 덧붙인다.</summary>
    procedure WriteI64(AValue: Int64; AEndian: TByteOrder = enLittle);
    /// <summary>단정밀도 실수의 비트 패턴을 지정한 바이트 순서로 버퍼 끝에 덧붙인다.</summary>
    procedure WriteSingle(AValue: Single; AEndian: TByteOrder = enLittle);
    /// <summary>배정밀도 실수의 비트 패턴을 지정한 바이트 순서로 버퍼 끝에 덧붙인다.</summary>
    procedure WriteDouble(AValue: Double; AEndian: TByteOrder = enLittle);
    /// <summary>문자열을 지정한 인코딩(기본 UTF-8)의 바이트로 변환해 버퍼 끝에 덧붙인다.</summary>
    /// <remarks>인코딩한 바이트만 기록한다. 길이 접두사, BOM, 종단 문자는 추가하지 않는다.</remarks>
    procedure WriteString(const AValue: string; AEncoding: TEncoding = nil);

    /// <summary>버퍼에 저장된 전체 바이트 수.</summary>
    property Length: Integer read FLength;
    /// <summary>다음에 읽을 바이트의 오프셋. 0 부터 Length 까지 설정할 수 있다.</summary>
    property Position: Integer read FReadPos write SetPosition;
  end;

  /// <summary>
  ///   고정용량 순환 FIFO. Push 는 가득 시 가장 오래된 항목을 덮어쓰고,
  ///     TryPush 는 가득 시 false 를 반환한다. 단일스레드용.
  /// </summary>
  TRingBuffer<T> = class
  strict private
    FCapacity: Integer;
    FCount: Integer;
    FHead: Integer;
    FItems: TArray<T>;
  public
    constructor Create(ACapacity: Integer);

    /// <summary>저장된 항목을 모두 제거하고 순환 버퍼를 비운다.</summary>
    procedure Clear;
    /// <summary>저장된 항목이 없으면 true 를 반환한다.</summary>
    function  IsEmpty: Boolean;
    /// <summary>저장된 항목 수가 용량에 도달하면 true 를 반환한다.</summary>
    function  IsFull: Boolean;
    /// <summary>가장 오래된 항목을 그대로 두고 반환한다. 비면 EBufferError.</summary>
    function  Peek: T;
    /// <summary>
    ///   가장 오래된 항목 제거+반환. 비면 EBufferError.
    /// </summary>
    function  Pop: T;
    /// <summary>
    ///   추가. 가득 차면 가장 오래된 항목을 덮어쓴다(항상 성공).
    /// </summary>
    procedure Push(const AItem: T);
    /// <summary>
    ///   oldest→newest 순서 배열.
    /// </summary>
    function  ToArray: TArray<T>;
    /// <summary>
    ///   가장 오래된 항목 제거+반환. 비면 false.
    /// </summary>
    function  TryPop(out AItem: T): Boolean;
    /// <summary>
    ///   추가. 가득 차면 false(덮어쓰지 않음).
    /// </summary>
    function  TryPush(const AItem: T): Boolean;

    /// <summary>순환 버퍼에 동시에 저장할 수 있는 최대 항목 수.</summary>
    property Capacity: Integer read FCapacity;
    /// <summary>순환 버퍼에 현재 저장된 항목 수.</summary>
    property Count: Integer read FCount;
  end;

  /// <summary>
  ///   .NET ArrayPool 스타일 byte 배열 풀. 2의 거듭제곱 버킷, 스레드안전.
  ///     Rent(min) 은 min 이상(2의 거듭제곱 반올림) 배열을 반환 — 요청보다 클 수 있다.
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
    ///   AMinSize 이상 크기의 배열 임대(2의 거듭제곱 반올림).
    /// </summary>
    function  Rent(AMinSize: Integer): TBytes;
    /// <summary>
    ///   배열 반환. AClear=True 면 0 으로 초기화 후 보관.
    ///     길이가 0/비-2의거듭제곱/풀 범위(16B~1MB) 밖이거나 버킷이 가득 차면 조용히 폐기된다.
    /// </summary>
    procedure Return(const ABytes: TBytes; AClear: Boolean = False);

    /// <summary>
    ///   프로세스 공용 싱글톤.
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

procedure TByteBuffer.WriteSpan(const ASpan: TSpan<Byte>);
begin
  WriteBytes(ASpan.ToArray);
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

function TByteBuffer.AsSpan: TSpan<Byte>;
begin
  // 스냅샷 복사 — 버퍼 후속 변경/성장과 분리된 안전한 뷰(라이브 뷰 아님, 설계상 안전 우선)
  Result := TSpan<Byte>.Create(ToBytes);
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
  SCRegisterResStrings('System.Buffer', BufferResStrings);

finalization
  SCUnregisterResStrings(BufferResStrings);

end.
