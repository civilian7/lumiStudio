/// <summary>
///   The xxHash family: XXH32, XXH64, XXH3 (64-bit). Non-cryptographic fast hashes.
///   For hash table keys, cache keys, deduplication and checksums. There is no preimage or collision resistance, so do
///   not use them for integrity verification, signatures or passwords (that is the job of System.Hash.Crypto.*).
/// </summary>
/// <remarks>
///   XXH3 is adapted from HlpXXHash3 and HlpXXHash3X86Backend of HashLib4Pascal (MIT,
///   source/system/LICENSE-HashLib4Pascal.txt), including the SSE2/AVX2 kernels of Acc512 and Scramble. XXH64 is moved
///   from the existing System.HashExt implementation, and XXH32 is written to the specification.
///   All three algorithms give the same values as the official xxHash sanity vectors.
/// </remarks>
unit System.Hash.NonCrypto.XXHash;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

type
  /// <summary>Streaming XXH32 calculator (value type). Init → Update (many) → Final.</summary>
  TXXH32 = record
  strict private
    FV: array[0..3] of UInt32;
    FBuffer: array[0..15] of Byte;
    FBufLen: Integer;
    FTotalLen: UInt64;
    FSeed: UInt32;
  public
    /// <summary>Initializes with seed ASeed. Must be called before use.</summary>
    procedure Init(ASeed: UInt32 = 0);
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>XXH32 of the input added so far. Does not change the state, so Update can continue.</summary>
    function Final: UInt32;
  end;

  /// <summary>Streaming XXH64 calculator (value type). Init → Update (many) → Final.</summary>
  TXXH64 = record
  strict private
    FV: array[0..3] of UInt64;
    FBuffer: array[0..31] of Byte;
    FBufLen: Integer;
    FTotalLen: UInt64;
    FSeed: UInt64;
  public
    /// <summary>Initializes with seed ASeed. Must be called before use.</summary>
    procedure Init(ASeed: UInt64 = 0);
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>XXH64 of the input added so far. Does not change the state, so Update can continue.</summary>
    function Final: UInt64;
  end;

  /// <summary>Streaming XXH3-64 calculator (value type, about 600 bytes). Init → Update (many) → Final.</summary>
  TXXH3_64 = record
  strict private
    FAcc: array[0..7] of UInt64;
    FSecret: array[0..191] of Byte;
    FBuffer: array[0..255] of Byte;
    FBufLen: Integer;
    FStripesSoFar: Integer;
    FTotalLen: UInt64;
    FSeed: UInt64;
    procedure DigestLong(var AAcc: array of UInt64);
  public
    /// <summary>Initializes with seed ASeed. Must be called before use.</summary>
    procedure Init(ASeed: UInt64 = 0);
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>XXH3-64 of the input added so far. Does not change the state, so Update can continue.</summary>
    function Final: UInt64;
  end;

/// <summary>XXH32 of ALen bytes of AData with seed ASeed.</summary>
function HashXXH32(const AData; ALen: NativeInt; ASeed: UInt32 = 0): UInt32;
/// <summary>XXH64 of ALen bytes of AData with seed ASeed. Same value as the existing THashExt.XXHash64.</summary>
function HashXXH64(const AData; ALen: NativeInt; ASeed: UInt64 = 0): UInt64;
/// <summary>XXH3 64-bit of ALen bytes of AData with seed ASeed (XXH3_64bits_withSeed).</summary>
/// <remarks>Faster than XXH64 on short keys (16 bytes or less), and several times XXH64 on long input with SIMD.</remarks>
function HashXXH3_64(const AData; ALen: NativeInt; ASeed: UInt64 = 0): UInt64;

implementation

const
  P32_1 = UInt32($9E3779B1);
  P32_2 = UInt32($85EBCA77);
  P32_3 = UInt32($C2B2AE3D);
  P32_4 = UInt32($27D4EB2F);
  P32_5 = UInt32($165667B1);
  P64_1 = UInt64($9E3779B185EBCA87);
  P64_2 = UInt64($C2B2AE3D27D4EB4F);
  P64_3 = UInt64($165667B19E3779F9);
  P64_4 = UInt64($85EBCA77C2B2AE63);
  P64_5 = UInt64($27D4EB2F165667C5);

  STRIPE_LEN = 64;
  SECRET_CONSUME_RATE = 8;
  SECRET_DEFAULT_SIZE = 192;
  SECRET_SIZE_MIN = 136;
  SECRET_MERGEACCS_START = 11;
  SECRET_LASTACC_START = 7;
  MIDSIZE_MAX = 240;
  MIDSIZE_STARTOFFSET = 3;
  MIDSIZE_LASTOFFSET = 17;
  INTERNALBUFFER_SIZE = 256;
  INTERNALBUFFER_STRIPES = INTERNALBUFFER_SIZE div STRIPE_LEN;
  STRIPES_PER_BLOCK = (SECRET_DEFAULT_SIZE - STRIPE_LEN) div SECRET_CONSUME_RATE;
  SECRET_LIMIT = SECRET_DEFAULT_SIZE - STRIPE_LEN;

  XXH3_SECRET: array[0..191] of Byte = (
    $B8, $FE, $6C, $39, $23, $A4, $4B, $BE, $7C, $01, $81, $2C, $F7, $21, $AD, $1C,
    $DE, $D4, $6D, $E9, $83, $90, $97, $DB, $72, $40, $A4, $A4, $B7, $B3, $67, $1F,
    $CB, $79, $E6, $4E, $CC, $C0, $E5, $78, $82, $5A, $D0, $7D, $CC, $FF, $72, $21,
    $B8, $08, $46, $74, $F7, $43, $24, $8E, $E0, $35, $90, $E6, $81, $3A, $26, $4C,
    $3C, $28, $52, $BB, $91, $C3, $00, $CB, $88, $D0, $65, $8B, $1B, $53, $2E, $A3,
    $71, $64, $48, $97, $A2, $0D, $F9, $4E, $38, $19, $EF, $46, $A9, $DE, $AC, $D8,
    $A8, $FA, $76, $3F, $E3, $9C, $34, $3F, $F9, $DC, $BB, $C7, $C7, $0B, $4F, $1D,
    $8A, $51, $E0, $4B, $CD, $B4, $59, $31, $C8, $9F, $7E, $C9, $D9, $78, $73, $64,
    $EA, $C5, $AC, $83, $34, $D3, $EB, $C3, $C5, $81, $A0, $FF, $FA, $13, $63, $EB,
    $17, $0D, $DD, $51, $B7, $F0, $DA, $49, $D3, $16, $55, $26, $29, $D4, $68, $9E,
    $2B, $16, $BE, $58, $7D, $47, $A1, $FC, $8F, $F8, $B8, $D1, $7A, $D0, $31, $CE,
    $45, $CB, $3A, $8F, $95, $16, $04, $28, $AF, $D7, $FB, $CA, $BB, $4B, $40, $7E);

  XXH3_INIT_ACC: array[0..7] of UInt64 = (
    UInt64($C2B2AE3D), UInt64($9E3779B185EBCA87), UInt64($C2B2AE3D27D4EB4F), UInt64($165667B19E3779F9),
    UInt64($85EBCA77C2B2AE63), UInt64($85EBCA77), UInt64($27D4EB2F165667C5), UInt64($9E3779B1));

type
  /// <summary>64바이트 스트라이프 ANbStripes 개를 누산기 8개에 더한다(스트라이프마다 비밀을 8바이트씩 민다).</summary>
  TXXH3AccumulateProc = procedure(AAcc: PUInt64; AInput, ASecret: PByte; ANbStripes: NativeInt);
  /// <summary>누산기를 비밀 64바이트로 뒤섞는다.</summary>
  TXXH3ScrambleProc = procedure(AAcc: PUInt64; ASecret: PByte); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}

var
  GAccumulate: TXXH3AccumulateProc;
  GScramble: TXXH3ScrambleProc;

{$REGION 'XXH32'}
function XXH32Round(AAcc, AInput: UInt32): UInt32; inline;
begin
  Result := HashRotL32(AAcc + AInput * P32_2, 13) * P32_1;
end;

function XXH32Finalize(AHash: UInt32; AP: PByte; ALen: NativeInt): UInt32;
begin
  while ALen >= 4 do
  begin
    AHash := HashRotL32(AHash + PUInt32(AP)^ * P32_3, 17) * P32_4;
    Inc(AP, 4);
    Dec(ALen, 4);
  end;

  while ALen > 0 do
  begin
    AHash := HashRotL32(AHash + AP^ * P32_5, 11) * P32_1;
    Inc(AP);
    Dec(ALen);
  end;

  AHash := AHash xor (AHash shr 15);
  AHash := AHash * P32_2;
  AHash := AHash xor (AHash shr 13);
  AHash := AHash * P32_3;
  Result := AHash xor (AHash shr 16);
end;

function HashXXH32(const AData; ALen: NativeInt; ASeed: UInt32): UInt32;
var
  LP: PByte;
  LLimit: PByte;
  V1, V2, V3, V4: UInt32;
  LHash: UInt32;
begin
  LP := @AData;
  if ALen >= 16 then
  begin
    V1 := ASeed + P32_1 + P32_2;
    V2 := ASeed + P32_2;
    V3 := ASeed;
    V4 := ASeed - P32_1;
    LLimit := LP + ALen - 16;
    repeat
      V1 := P32_1 * HashRotL32(V1 + P32_2 * PUInt32(LP)[0], 13);
      V2 := P32_1 * HashRotL32(V2 + P32_2 * PUInt32(LP)[1], 13);
      V3 := P32_1 * HashRotL32(V3 + P32_2 * PUInt32(LP)[2], 13);
      V4 := P32_1 * HashRotL32(V4 + P32_2 * PUInt32(LP)[3], 13);
      Inc(LP, 16);
    until NativeUInt(LP) > NativeUInt(LLimit);

    LHash := HashRotL32(V1, 1) + HashRotL32(V2, 7) + HashRotL32(V3, 12) + HashRotL32(V4, 18);
  end
  else
  begin
    LHash := ASeed + P32_5;
  end;

  LHash := LHash + UInt32(ALen);
  Result := XXH32Finalize(LHash, LP, PByte(@AData) + ALen - LP);
end;

procedure TXXH32.Init(ASeed: UInt32);
begin
  FV[0] := ASeed + P32_1 + P32_2;
  FV[1] := ASeed + P32_2;
  FV[2] := ASeed;
  FV[3] := ASeed - P32_1;
  FBufLen := 0;
  FTotalLen := 0;
  FSeed := ASeed;
end;

procedure TXXH32.Update(const AData; ALen: NativeInt);
var
  LP: PByte;
  LEnd: PByte;
  LNeed: Integer;
begin
  if ALen <= 0 then
  begin
    Exit;
  end;

  LP := @AData;
  LEnd := LP + ALen;
  Inc(FTotalLen, UInt64(ALen));
  if FBufLen + ALen < 16 then
  begin
    Move(LP^, FBuffer[FBufLen], ALen);
    Inc(FBufLen, ALen);
    Exit;
  end;

  if FBufLen > 0 then
  begin
    LNeed := 16 - FBufLen;
    Move(LP^, FBuffer[FBufLen], LNeed);
    Inc(LP, LNeed);
    FV[0] := XXH32Round(FV[0], PUInt32(@FBuffer[0])^);
    FV[1] := XXH32Round(FV[1], PUInt32(@FBuffer[4])^);
    FV[2] := XXH32Round(FV[2], PUInt32(@FBuffer[8])^);
    FV[3] := XXH32Round(FV[3], PUInt32(@FBuffer[12])^);
    FBufLen := 0;
  end;

  while LEnd - LP >= 16 do
  begin
    FV[0] := XXH32Round(FV[0], PUInt32(LP)^);
    FV[1] := XXH32Round(FV[1], PUInt32(LP + 4)^);
    FV[2] := XXH32Round(FV[2], PUInt32(LP + 8)^);
    FV[3] := XXH32Round(FV[3], PUInt32(LP + 12)^);
    Inc(LP, 16);
  end;

  if LP < LEnd then
  begin
    FBufLen := LEnd - LP;
    Move(LP^, FBuffer[0], FBufLen);
  end;
end;

procedure TXXH32.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

function TXXH32.Final: UInt32;
var
  LHash: UInt32;
begin
  if FTotalLen >= 16 then
  begin
    LHash := HashRotL32(FV[0], 1) + HashRotL32(FV[1], 7) + HashRotL32(FV[2], 12) + HashRotL32(FV[3], 18);
  end
  else
  begin
    LHash := FSeed + P32_5;
  end;

  // 주의: XXH32 는 길이를 32비트로 잘라 더한다(명세 그대로 — 4GiB 를 넘어도 같은 값이 나와야 한다).
  LHash := LHash + UInt32(FTotalLen);
  Result := XXH32Finalize(LHash, @FBuffer[0], FBufLen);
end;
{$ENDREGION}

{$REGION 'XXH64'}
function XXH64Round(AAcc, AInput: UInt64): UInt64; inline;
begin
  Result := HashRotL64(AAcc + AInput * P64_2, 31) * P64_1;
end;

function XXH64MergeRound(AAcc, AVal: UInt64): UInt64; inline;
begin
  Result := (AAcc xor XXH64Round(0, AVal)) * P64_1 + P64_4;
end;

function XXH64Avalanche(AHash: UInt64): UInt64; inline;
begin
  AHash := AHash xor (AHash shr 33);
  AHash := AHash * P64_2;
  AHash := AHash xor (AHash shr 29);
  AHash := AHash * P64_3;
  Result := AHash xor (AHash shr 32);
end;

function XXH64Finalize(AHash: UInt64; AP: PByte; ALen: NativeInt): UInt64;
begin
  while ALen >= 8 do
  begin
    AHash := AHash xor XXH64Round(0, PUInt64(AP)^);
    AHash := HashRotL64(AHash, 27) * P64_1 + P64_4;
    Inc(AP, 8);
    Dec(ALen, 8);
  end;

  if ALen >= 4 then
  begin
    AHash := AHash xor (UInt64(PUInt32(AP)^) * P64_1);
    AHash := HashRotL64(AHash, 23) * P64_2 + P64_3;
    Inc(AP, 4);
    Dec(ALen, 4);
  end;

  while ALen > 0 do
  begin
    AHash := AHash xor (UInt64(AP^) * P64_5);
    AHash := HashRotL64(AHash, 11) * P64_1;
    Inc(AP);
    Dec(ALen);
  end;

  Result := XXH64Avalanche(AHash);
end;

function XXH64Merge(V1, V2, V3, V4: UInt64): UInt64; inline;
begin
  Result := HashRotL64(V1, 1) + HashRotL64(V2, 7) + HashRotL64(V3, 12) + HashRotL64(V4, 18);
  Result := XXH64MergeRound(Result, V1);
  Result := XXH64MergeRound(Result, V2);
  Result := XXH64MergeRound(Result, V3);
  Result := XXH64MergeRound(Result, V4);
end;

function HashXXH64(const AData; ALen: NativeInt; ASeed: UInt64): UInt64;
var
  LP: PByte;
  LLimit: PByte;
  V1, V2, V3, V4: UInt64;
  LHash: UInt64;
begin
  LP := @AData;
  if ALen >= 32 then
  begin
    V1 := ASeed + P64_1 + P64_2;
    V2 := ASeed + P64_2;
    V3 := ASeed;
    V4 := ASeed - P64_1;
    LLimit := LP + ALen - 32;
    repeat
      V1 := XXH64Round(V1, PUInt64(LP)^);
      Inc(LP, 8);
      V2 := XXH64Round(V2, PUInt64(LP)^);
      Inc(LP, 8);
      V3 := XXH64Round(V3, PUInt64(LP)^);
      Inc(LP, 8);
      V4 := XXH64Round(V4, PUInt64(LP)^);
      Inc(LP, 8);
    until NativeUInt(LP) > NativeUInt(LLimit);

    LHash := XXH64Merge(V1, V2, V3, V4);
  end
  else
  begin
    LHash := ASeed + P64_5;
  end;

  LHash := LHash + UInt64(ALen);
  Result := XXH64Finalize(LHash, LP, PByte(@AData) + ALen - LP);
end;

procedure TXXH64.Init(ASeed: UInt64);
begin
  FV[0] := ASeed + P64_1 + P64_2;
  FV[1] := ASeed + P64_2;
  FV[2] := ASeed;
  FV[3] := ASeed - P64_1;
  FBufLen := 0;
  FTotalLen := 0;
  FSeed := ASeed;
end;

procedure TXXH64.Update(const AData; ALen: NativeInt);
var
  LP: PByte;
  LEnd: PByte;
  LNeed: Integer;
  V1, V2, V3, V4: UInt64;
begin
  if ALen <= 0 then
  begin
    Exit;
  end;

  LP := @AData;
  LEnd := LP + ALen;
  Inc(FTotalLen, UInt64(ALen));
  if FBufLen + ALen < 32 then
  begin
    Move(LP^, FBuffer[FBufLen], ALen);
    Inc(FBufLen, ALen);
    Exit;
  end;

  if FBufLen > 0 then
  begin
    LNeed := 32 - FBufLen;
    Move(LP^, FBuffer[FBufLen], LNeed);
    Inc(LP, LNeed);
    FV[0] := XXH64Round(FV[0], PUInt64(@FBuffer[0])^);
    FV[1] := XXH64Round(FV[1], PUInt64(@FBuffer[8])^);
    FV[2] := XXH64Round(FV[2], PUInt64(@FBuffer[16])^);
    FV[3] := XXH64Round(FV[3], PUInt64(@FBuffer[24])^);
    FBufLen := 0;
  end;

  // 상태를 지역 변수로 옮겨 돌린다 — 필드에 바로 쓰면 반복마다 메모리를 오가서 느리다.
  V1 := FV[0];
  V2 := FV[1];
  V3 := FV[2];
  V4 := FV[3];
  while LEnd - LP >= 32 do
  begin
    V1 := XXH64Round(V1, PUInt64(LP)^);
    V2 := XXH64Round(V2, PUInt64(LP + 8)^);
    V3 := XXH64Round(V3, PUInt64(LP + 16)^);
    V4 := XXH64Round(V4, PUInt64(LP + 24)^);
    Inc(LP, 32);
  end;

  FV[0] := V1;
  FV[1] := V2;
  FV[2] := V3;
  FV[3] := V4;
  if LP < LEnd then
  begin
    FBufLen := LEnd - LP;
    Move(LP^, FBuffer[0], FBufLen);
  end;
end;

procedure TXXH64.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

function TXXH64.Final: UInt64;
var
  LHash: UInt64;
begin
  if FTotalLen >= 32 then
  begin
    LHash := XXH64Merge(FV[0], FV[1], FV[2], FV[3]);
  end
  else
  begin
    LHash := FSeed + P64_5;
  end;

  LHash := LHash + FTotalLen;
  Result := XXH64Finalize(LHash, @FBuffer[0], FBufLen);
end;
{$ENDREGION}

{$REGION 'XXH3 기본 연산'}
{$IF Defined(CPUX64)}
// 64x64→128 곱의 위·아래를 xor 한다. MUL 한 번이면 된다(Pascal 로는 32비트 곱 넷).
function Mul128Fold64(ALhs, ARhs: UInt64): UInt64; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  .noframe
  mov rax, rcx
  mul rdx
  xor rax, rdx
end;
{$ELSE}
function Mul128Fold64(ALhs, ARhs: UInt64): UInt64; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
var
  LLoLo, LHiLo, LLoHi, LHiHi, LCross: UInt64;
begin
  LLoLo := UInt64(UInt32(ALhs)) * UInt32(ARhs);
  LHiLo := UInt64(UInt32(ALhs shr 32)) * UInt32(ARhs);
  LLoHi := UInt64(UInt32(ALhs)) * UInt32(ARhs shr 32);
  LHiHi := UInt64(UInt32(ALhs shr 32)) * UInt32(ARhs shr 32);
  LCross := (LLoLo shr 32) + (LHiLo and $FFFFFFFF) + LLoHi;
  Result := ((LCross shl 32) or (LLoLo and $FFFFFFFF)) xor ((LHiLo shr 32) + (LCross shr 32) + LHiHi);
end;
{$IFEND}

function XXH3Avalanche(AHash: UInt64): UInt64; inline;
begin
  AHash := AHash xor (AHash shr 37);
  AHash := AHash * UInt64($165667919E3779F9);
  Result := AHash xor (AHash shr 32);
end;

function XXH3Rrmxmx(AHash: UInt64; ALen: NativeInt): UInt64; inline;
begin
  AHash := AHash xor (HashRotL64(AHash, 49) xor HashRotL64(AHash, 24));
  AHash := AHash * UInt64($9FB21C651E98DF25);
  AHash := AHash xor ((AHash shr 35) + UInt64(ALen));
  AHash := AHash * UInt64($9FB21C651E98DF25);
  Result := AHash xor (AHash shr 28);
end;

function XXH3Mix16B(AInput, ASecret: PByte; ASeed: UInt64): UInt64; inline;
begin
  Result := Mul128Fold64(PUInt64(AInput)^ xor (PUInt64(ASecret)^ + ASeed),
    PUInt64(AInput + 8)^ xor (PUInt64(ASecret + 8)^ - ASeed));
end;

function XXH3MergeAccs(AAcc: PUInt64; ASecret: PByte; AStart: UInt64): UInt64;
var
  I: Integer;
begin
  Result := AStart;
  for I := 0 to 3 do
  begin
    Result := Result + Mul128Fold64(AAcc[2 * I] xor PUInt64(ASecret + 16 * I)^,
      AAcc[2 * I + 1] xor PUInt64(ASecret + 16 * I + 8)^);
  end;

  Result := XXH3Avalanche(Result);
end;

procedure XXH3AccumulateScalar(AAcc: PUInt64; AInput, ASecret: PByte; ANbStripes: NativeInt);
var
  N: NativeInt;
  I: Integer;
  LVal: UInt64;
  LKey: UInt64;
begin
  for N := 0 to ANbStripes - 1 do
  begin
    for I := 0 to 7 do
    begin
      LVal := PUInt64(AInput + I * 8)^;
      LKey := LVal xor PUInt64(ASecret + I * 8)^;
      AAcc[I xor 1] := AAcc[I xor 1] + LVal;
      AAcc[I] := AAcc[I] + UInt64(UInt32(LKey)) * UInt32(LKey shr 32);
    end;

    Inc(AInput, STRIPE_LEN);
    Inc(ASecret, SECRET_CONSUME_RATE);
  end;
end;

procedure XXH3ScrambleScalar(AAcc: PUInt64; ASecret: PByte); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
var
  I: Integer;
  LAcc: UInt64;
begin
  for I := 0 to 7 do
  begin
    LAcc := AAcc[I];
    LAcc := LAcc xor (LAcc shr 47);
    LAcc := LAcc xor PUInt64(ASecret + I * 8)^;
    AAcc[I] := LAcc * P32_1;
  end;
end;

{$IF Defined(CPUX64)}
procedure XXH3Acc512Avx2(AAcc: PUInt64; AInput, ASecret: PByte); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.XXH3.Acc512Avx2.x64.inc}
end;

procedure XXH3Acc512Sse2(AAcc: PUInt64; AInput, ASecret: PByte); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.XXH3.Acc512Sse2.x64.inc}
end;

procedure XXH3ScrambleAvx2(AAcc: PUInt64; ASecret: PByte); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.XXH3.ScrambleAvx2.x64.inc}
end;

procedure XXH3ScrambleSse2(AAcc: PUInt64; ASecret: PByte); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.XXH3.ScrambleSse2.x64.inc}
end;

procedure XXH3AccumulateAvx2(AAcc: PUInt64; AInput, ASecret: PByte; ANbStripes: NativeInt);
var
  N: NativeInt;
begin
  for N := 0 to ANbStripes - 1 do
  begin
    XXH3Acc512Avx2(AAcc, AInput, ASecret);
    Inc(AInput, STRIPE_LEN);
    Inc(ASecret, SECRET_CONSUME_RATE);
  end;
end;

procedure XXH3AccumulateSse2(AAcc: PUInt64; AInput, ASecret: PByte; ANbStripes: NativeInt);
var
  N: NativeInt;
begin
  for N := 0 to ANbStripes - 1 do
  begin
    XXH3Acc512Sse2(AAcc, AInput, ASecret);
    Inc(AInput, STRIPE_LEN);
    Inc(ASecret, SECRET_CONSUME_RATE);
  end;
end;
{$IFEND}

procedure SelectXXH3;
var
  LFeatures: THashCpuFeatures;
begin
  LFeatures := HashCpuFeatures;
  GAccumulate := XXH3AccumulateScalar;
  GScramble := XXH3ScrambleScalar;
{$IF Defined(CPUX64)}
  if hcAVX2 in LFeatures then
  begin
    GAccumulate := XXH3AccumulateAvx2;
    GScramble := XXH3ScrambleAvx2;
  end
  else
  begin
    if hcSSE2 in LFeatures then
    begin
      GAccumulate := XXH3AccumulateSse2;
      GScramble := XXH3ScrambleSse2;
    end;
  end;
{$IFEND}
end;

procedure XXH3InitSecret(ADest: PByte; ASeed: UInt64);
var
  I: Integer;
begin
  for I := 0 to (SECRET_DEFAULT_SIZE div 16) - 1 do
  begin
    PUInt64(ADest + 16 * I)^ := PUInt64(@XXH3_SECRET[16 * I])^ + ASeed;
    PUInt64(ADest + 16 * I + 8)^ := PUInt64(@XXH3_SECRET[16 * I + 8])^ - ASeed;
  end;
end;

// 스트라이프를 블록 경계에 맞춰 소비한다 — 블록이 차면 누산기를 뒤섞고 비밀 오프셋을 처음으로 돌린다.
procedure XXH3ConsumeStripes(AAcc: PUInt64; var AStripesSoFar: Integer; AInput, ASecret: PByte; ANbStripes: NativeInt);
var
  LToEnd: NativeInt;
begin
  if STRIPES_PER_BLOCK - AStripesSoFar <= ANbStripes then
  begin
    LToEnd := STRIPES_PER_BLOCK - AStripesSoFar;
    GAccumulate(AAcc, AInput, ASecret + AStripesSoFar * SECRET_CONSUME_RATE, LToEnd);
    GScramble(AAcc, ASecret + SECRET_LIMIT);
    Inc(AInput, LToEnd * STRIPE_LEN);
    Dec(ANbStripes, LToEnd);
    while ANbStripes >= STRIPES_PER_BLOCK do
    begin
      GAccumulate(AAcc, AInput, ASecret, STRIPES_PER_BLOCK);
      GScramble(AAcc, ASecret + SECRET_LIMIT);
      Inc(AInput, STRIPES_PER_BLOCK * STRIPE_LEN);
      Dec(ANbStripes, STRIPES_PER_BLOCK);
    end;

    GAccumulate(AAcc, AInput, ASecret, ANbStripes);
    AStripesSoFar := ANbStripes;
  end
  else
  begin
    GAccumulate(AAcc, AInput, ASecret + AStripesSoFar * SECRET_CONSUME_RATE, ANbStripes);
    Inc(AStripesSoFar, ANbStripes);
  end;
end;
{$ENDREGION}

{$REGION 'XXH3 한 번에'}
function XXH3Len1To3(AInput, ASecret: PByte; ALen: NativeInt; ASeed: UInt64): UInt64; inline;
var
  LCombined: UInt32;
  LBitflip: UInt64;
begin
  LCombined := (UInt32(AInput[0]) shl 16) or (UInt32(AInput[ALen shr 1]) shl 24) or UInt32(AInput[ALen - 1]) or
    (UInt32(ALen) shl 8);
  LBitflip := UInt64(PUInt32(ASecret)^ xor PUInt32(ASecret + 4)^) + ASeed;
  Result := XXH64Avalanche(UInt64(LCombined) xor LBitflip);
end;

function XXH3Len4To8(AInput, ASecret: PByte; ALen: NativeInt; ASeed: UInt64): UInt64; inline;
var
  LBitflip: UInt64;
  LInput64: UInt64;
begin
  ASeed := ASeed xor (UInt64(HashBSwap32(UInt32(ASeed))) shl 32);
  LBitflip := (PUInt64(ASecret + 8)^ xor PUInt64(ASecret + 16)^) - ASeed;
  LInput64 := UInt64(PUInt32(AInput + ALen - 4)^) + (UInt64(PUInt32(AInput)^) shl 32);
  Result := XXH3Rrmxmx(LInput64 xor LBitflip, ALen);
end;

function XXH3Len9To16(AInput, ASecret: PByte; ALen: NativeInt; ASeed: UInt64): UInt64; inline;
var
  LLo: UInt64;
  LHi: UInt64;
begin
  LLo := PUInt64(AInput)^ xor ((PUInt64(ASecret + 24)^ xor PUInt64(ASecret + 32)^) + ASeed);
  LHi := PUInt64(AInput + ALen - 8)^ xor ((PUInt64(ASecret + 40)^ xor PUInt64(ASecret + 48)^) - ASeed);
  Result := XXH3Avalanche(UInt64(ALen) + HashBSwap64(LLo) + LHi + Mul128Fold64(LLo, LHi));
end;

function XXH3Len17To128(AInput, ASecret: PByte; ALen: NativeInt; ASeed: UInt64): UInt64;
var
  LAcc: UInt64;
begin
  LAcc := UInt64(ALen) * P64_1;
  if ALen > 32 then
  begin
    if ALen > 64 then
    begin
      if ALen > 96 then
      begin
        LAcc := LAcc + XXH3Mix16B(AInput + 48, ASecret + 96, ASeed);
        LAcc := LAcc + XXH3Mix16B(AInput + ALen - 64, ASecret + 112, ASeed);
      end;

      LAcc := LAcc + XXH3Mix16B(AInput + 32, ASecret + 64, ASeed);
      LAcc := LAcc + XXH3Mix16B(AInput + ALen - 48, ASecret + 80, ASeed);
    end;

    LAcc := LAcc + XXH3Mix16B(AInput + 16, ASecret + 32, ASeed);
    LAcc := LAcc + XXH3Mix16B(AInput + ALen - 32, ASecret + 48, ASeed);
  end;

  LAcc := LAcc + XXH3Mix16B(AInput, ASecret, ASeed);
  LAcc := LAcc + XXH3Mix16B(AInput + ALen - 16, ASecret + 16, ASeed);
  Result := XXH3Avalanche(LAcc);
end;

function XXH3Len129To240(AInput, ASecret: PByte; ALen: NativeInt; ASeed: UInt64): UInt64;
var
  LAcc: UInt64;
  I: Integer;
begin
  LAcc := UInt64(ALen) * P64_1;
  for I := 0 to 7 do
  begin
    LAcc := LAcc + XXH3Mix16B(AInput + 16 * I, ASecret + 16 * I, ASeed);
  end;

  LAcc := XXH3Avalanche(LAcc);
  for I := 8 to Integer(ALen div 16) - 1 do
  begin
    LAcc := LAcc + XXH3Mix16B(AInput + 16 * I, ASecret + 16 * (I - 8) + MIDSIZE_STARTOFFSET, ASeed);
  end;

  LAcc := LAcc + XXH3Mix16B(AInput + ALen - 16, ASecret + SECRET_SIZE_MIN - MIDSIZE_LASTOFFSET, ASeed);
  Result := XXH3Avalanche(LAcc);
end;

function XXH3Short(AInput: PByte; ALen: NativeInt; ASeed: UInt64): UInt64; inline;
var
  LSecret: PByte;
begin
  LSecret := @XXH3_SECRET[0];
  if ALen <= 16 then
  begin
    if ALen > 8 then
    begin
      Result := XXH3Len9To16(AInput, LSecret, ALen, ASeed);
    end
    else
    begin
      if ALen >= 4 then
      begin
        Result := XXH3Len4To8(AInput, LSecret, ALen, ASeed);
      end
      else
      begin
        if ALen > 0 then
        begin
          Result := XXH3Len1To3(AInput, LSecret, ALen, ASeed);
        end
        else
        begin
          Result := XXH64Avalanche(ASeed xor (PUInt64(LSecret + 56)^ xor PUInt64(LSecret + 64)^));
        end;
      end;
    end;
  end
  else
  begin
    if ALen <= 128 then
    begin
      Result := XXH3Len17To128(AInput, LSecret, ALen, ASeed);
    end
    else
    begin
      Result := XXH3Len129To240(AInput, LSecret, ALen, ASeed);
    end;
  end;
end;

function XXH3Long(AInput: PByte; ALen: NativeInt; ASeed: UInt64): UInt64;
var
  LAcc: array[0..7] of UInt64;
  LCustom: array[0..191] of Byte;
  LSecret: PByte;
  LBlockLen: NativeInt;
  LNbBlocks: NativeInt;
  LNbStripes: NativeInt;
  N: NativeInt;
begin
  if ASeed = 0 then
  begin
    LSecret := @XXH3_SECRET[0];
  end
  else
  begin
    XXH3InitSecret(@LCustom[0], ASeed);
    LSecret := @LCustom[0];
  end;

  Move(XXH3_INIT_ACC, LAcc, SizeOf(LAcc));
  LBlockLen := STRIPE_LEN * STRIPES_PER_BLOCK;
  LNbBlocks := (ALen - 1) div LBlockLen;
  for N := 0 to LNbBlocks - 1 do
  begin
    GAccumulate(@LAcc[0], AInput + N * LBlockLen, LSecret, STRIPES_PER_BLOCK);
    GScramble(@LAcc[0], LSecret + SECRET_LIMIT);
  end;

  LNbStripes := ((ALen - 1) - LBlockLen * LNbBlocks) div STRIPE_LEN;
  GAccumulate(@LAcc[0], AInput + LNbBlocks * LBlockLen, LSecret, LNbStripes);
  GAccumulate(@LAcc[0], AInput + ALen - STRIPE_LEN, LSecret + SECRET_LIMIT - SECRET_LASTACC_START, 1);
  Result := XXH3MergeAccs(@LAcc[0], LSecret + SECRET_MERGEACCS_START, UInt64(ALen) * P64_1);
end;

function HashXXH3_64(const AData; ALen: NativeInt; ASeed: UInt64): UInt64;
begin
  if ALen <= MIDSIZE_MAX then
  begin
    Result := XXH3Short(@AData, ALen, ASeed);
  end
  else
  begin
    Result := XXH3Long(@AData, ALen, ASeed);
  end;
end;
{$ENDREGION}

{$REGION 'TXXH3_64'}
procedure TXXH3_64.Init(ASeed: UInt64);
begin
  Move(XXH3_INIT_ACC, FAcc, SizeOf(FAcc));
  if ASeed = 0 then
  begin
    Move(XXH3_SECRET, FSecret, SizeOf(FSecret));
  end
  else
  begin
    XXH3InitSecret(@FSecret[0], ASeed);
  end;

  FBufLen := 0;
  FStripesSoFar := 0;
  FTotalLen := 0;
  FSeed := ASeed;
end;

procedure TXXH3_64.Update(const AData; ALen: NativeInt);
var
  LP: PByte;
  LEnd: PByte;
  LLoad: NativeInt;
begin
  if ALen <= 0 then
  begin
    Exit;
  end;

  LP := @AData;
  LEnd := LP + ALen;
  Inc(FTotalLen, UInt64(ALen));
  if FBufLen + ALen <= INTERNALBUFFER_SIZE then
  begin
    Move(LP^, FBuffer[FBufLen], ALen);
    Inc(FBufLen, ALen);
    Exit;
  end;

  // 주의: 버퍼를 비우는 것은 뒤에 입력이 더 있을 때뿐이다 — 마지막 스트라이프는 Final 이 「마지막」으로 따로
  //   처리해야 하므로, 버퍼가 꽉 차도 남은 입력이 없으면 그대로 둔다.
  if FBufLen > 0 then
  begin
    LLoad := INTERNALBUFFER_SIZE - FBufLen;
    Move(LP^, FBuffer[FBufLen], LLoad);
    Inc(LP, LLoad);
    XXH3ConsumeStripes(@FAcc[0], FStripesSoFar, @FBuffer[0], @FSecret[0], INTERNALBUFFER_STRIPES);
    FBufLen := 0;
  end;

  if LEnd - LP > INTERNALBUFFER_SIZE then
  begin
    repeat
      XXH3ConsumeStripes(@FAcc[0], FStripesSoFar, LP, @FSecret[0], INTERNALBUFFER_STRIPES);
      Inc(LP, INTERNALBUFFER_SIZE);
    until LEnd - LP <= INTERNALBUFFER_SIZE;

    // 마지막 스트라이프 계산이 버퍼 앞의 64바이트를 다시 읽을 수 있게 보관한다.
    Move((LP - STRIPE_LEN)^, FBuffer[INTERNALBUFFER_SIZE - STRIPE_LEN], STRIPE_LEN);
  end;

  FBufLen := LEnd - LP;
  Move(LP^, FBuffer[0], FBufLen);
end;

procedure TXXH3_64.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

procedure TXXH3_64.DigestLong(var AAcc: array of UInt64);
var
  LStripes: NativeInt;
  LSoFar: Integer;
  LLast: array[0..63] of Byte;
  LCatchup: Integer;
begin
  if FBufLen >= STRIPE_LEN then
  begin
    LStripes := (FBufLen - 1) div STRIPE_LEN;
    LSoFar := FStripesSoFar;
    XXH3ConsumeStripes(@AAcc[0], LSoFar, @FBuffer[0], @FSecret[0], LStripes);
    GAccumulate(@AAcc[0], @FBuffer[FBufLen - STRIPE_LEN], @FSecret[SECRET_LIMIT - SECRET_LASTACC_START], 1);
  end
  else
  begin
    LCatchup := STRIPE_LEN - FBufLen;
    Move(FBuffer[INTERNALBUFFER_SIZE - LCatchup], LLast[0], LCatchup);
    Move(FBuffer[0], LLast[LCatchup], FBufLen);
    GAccumulate(@AAcc[0], @LLast[0], @FSecret[SECRET_LIMIT - SECRET_LASTACC_START], 1);
  end;
end;

function TXXH3_64.Final: UInt64;
var
  LAcc: array[0..7] of UInt64;
begin
  if FTotalLen > MIDSIZE_MAX then
  begin
    Move(FAcc, LAcc, SizeOf(LAcc));
    DigestLong(LAcc);
    Result := XXH3MergeAccs(@LAcc[0], @FSecret[SECRET_MERGEACCS_START], FTotalLen * P64_1);
  end
  else
  begin
    Result := XXH3Short(@FBuffer[0], FTotalLen, FSeed);
  end;
end;
{$ENDREGION}

initialization
  HashRegisterSelector(SelectXXH3);

end.
