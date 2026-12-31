/// <summary>
///   Argon2 (RFC 9106, version 0x13). The BLAKE2b (RFC 7693) used inside is the one of System.Hash.*.
/// </summary>
/// <remarks>
///   <para>Produces all of argon2d, argon2i and argon2id. Use argon2id for password hashing; i is kept so that argon2i
///   hashes made by libsodium can also be verified.</para>
///   <para>The string format is PHC (<c>$argon2id$v=19$m=…,t=…,p=…$salt$hash</c>, unpadded Base64), so results of
///   libsodium's <c>crypto_pwhash_str</c> are verified as is.</para>
///   Warning: even with several lanes (p), one thread fills them in turn: the result is the same, and libsodium's default
///   is p=1.
/// </remarks>
unit System.Crypt.Argon2;

{$Q-}
{$R-}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Argon2 kind. The value is y of the standard.</summary>
  TArgon2Type = (atArgon2d = 0, atArgon2i = 1, atArgon2id = 2);

/// <summary>BLAKE2b (no key). AOutLen is 1 to 64.</summary>
function Blake2b(const AData: TBytes; AOutLen: Integer): TBytes;

/// <summary>Produces an Argon2 tag. AMemKiB is memory in KiB units (block count), at least 8·p.</summary>
function Argon2(AType: TArgon2Type; AIterations, AMemKiB, AParallelism: Integer;
  const APassword, ASalt: TBytes; ATagLen: Integer; const ASecret: TBytes = nil; const AData: TBytes = nil): TBytes;

/// <summary>Hashes into a PHC string (the caller supplies the salt).</summary>
function Argon2HashString(AType: TArgon2Type; AIterations, AMemKiB, AParallelism: Integer;
  const APassword, ASalt: TBytes; ATagLen: Integer = 32): string;

/// <summary>Verifies a password against a PHC string (<c>$argon2id$</c>, <c>$argon2i$</c>, <c>$argon2d$</c>).
/// False if the format is wrong or a parameter is out of range.</summary>
function Argon2VerifyString(const AHash: string; const APassword: TBytes): Boolean;

implementation

{$REGION 'uses'}
uses
  System.NetEncoding,
  System.Hash.Crypto.BLAKE2;
{$ENDREGION}

{$REGION 'BLAKE2b'}
type
  // BLAKE2b 자체는 System.Hash.Crypto.BLAKE2에 있다 — 여기는 Argon2 가 쓰는 꼴(LE32 길이 접두)만 잇는다.
  TArgonBlake2b = record
    Ctx: TBLAKE2b;
    procedure Init(AOutLen: Integer);
    procedure Update(P: PByte; ALen: NativeInt);
    procedure UpdateLE32(AValue: Cardinal);
    function Final: TBytes;
  end;

procedure TArgonBlake2b.Init(AOutLen: Integer);
begin
  Ctx.Init(AOutLen);
end;

procedure TArgonBlake2b.Update(P: PByte; ALen: NativeInt);
begin
  if ALen > 0 then
  begin
    Ctx.Update(P^, ALen);
  end;
end;

procedure TArgonBlake2b.UpdateLE32(AValue: Cardinal);
var
  B: array[0..3] of Byte;
begin
  B[0] := Byte(AValue);
  B[1] := Byte(AValue shr 8);
  B[2] := Byte(AValue shr 16);
  B[3] := Byte(AValue shr 24);
  Update(@B[0], 4);
end;

function TArgonBlake2b.Final: TBytes;
begin
  Result := Ctx.Final;
end;

function Blake2b(const AData: TBytes; AOutLen: Integer): TBytes;
var
  LCtx: TArgonBlake2b;
begin
  if (AOutLen < 1) or (AOutLen > 64) then
  begin
    raise EArgumentException.Create('BLAKE2b output length must be 1..64');
  end;

  LCtx.Init(AOutLen);
  LCtx.Update(PByte(AData), Length(AData));
  Result := LCtx.Final;
end;
{$ENDREGION}

{$REGION 'Argon2'}
const
  BLOCK_WORDS = 128;   // 1024바이트
  SYNC_POINTS = 4;

type
  TBlock = array[0..BLOCK_WORDS - 1] of UInt64;
  PBlock = ^TBlock;

// 가변 길이 해시 H'(RFC 9106 3.3)
function HashLong(ALen: Integer; const AInput: TBytes): TBytes;
var
  LCtx: TArgonBlake2b;
begin
  SetLength(Result, ALen);
  if ALen <= 64 then
  begin
    LCtx.Init(ALen);
    LCtx.UpdateLE32(ALen);
    LCtx.Update(PByte(AInput), Length(AInput));
    var LOut := LCtx.Final;
    Move(LOut[0], Result[0], ALen);
    Exit;
  end;

  LCtx.Init(64);
  LCtx.UpdateLE32(ALen);
  LCtx.Update(PByte(AInput), Length(AInput));
  var V := LCtx.Final;
  Move(V[0], Result[0], 32);
  var LPos := 32;
  while ALen - LPos > 64 do
  begin
    V := Blake2b(V, 64);
    Move(V[0], Result[LPos], 32);
    Inc(LPos, 32);
  end;

  V := Blake2b(V, ALen - LPos);
  Move(V[0], Result[LPos], ALen - LPos);
end;

// BLAKE2b 라운드(메시지 없음, 덧셈 대신 BlaMka)를 16워드에 — 행은 이어진 16워드, 열은 2워드씩 16칸 건너.
// 주의: 루프·함수 호출 없이 펼쳐 둔 것은 속도 때문이다(펼치기 전 약 6배 느렸다).
procedure PermuteRow(R: PUInt64);
var
  V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14, V15: UInt64;
begin
  V0 := R[0];
  V1 := R[1];
  V2 := R[2];
  V3 := R[3];
  V4 := R[4];
  V5 := R[5];
  V6 := R[6];
  V7 := R[7];
  V8 := R[8];
  V9 := R[9];
  V10 := R[10];
  V11 := R[11];
  V12 := R[12];
  V13 := R[13];
  V14 := R[14];
  V15 := R[15];
  V0 := V0 + V4 + 2 * (UInt64(Cardinal(V0)) * Cardinal(V4));
  V12 := V12 xor V0;
  V12 := (V12 shr 32) or (V12 shl 32);
  V8 := V8 + V12 + 2 * (UInt64(Cardinal(V8)) * Cardinal(V12));
  V4 := V4 xor V8;
  V4 := (V4 shr 24) or (V4 shl 40);
  V0 := V0 + V4 + 2 * (UInt64(Cardinal(V0)) * Cardinal(V4));
  V12 := V12 xor V0;
  V12 := (V12 shr 16) or (V12 shl 48);
  V8 := V8 + V12 + 2 * (UInt64(Cardinal(V8)) * Cardinal(V12));
  V4 := V4 xor V8;
  V4 := (V4 shr 63) or (V4 shl 1);
  V1 := V1 + V5 + 2 * (UInt64(Cardinal(V1)) * Cardinal(V5));
  V13 := V13 xor V1;
  V13 := (V13 shr 32) or (V13 shl 32);
  V9 := V9 + V13 + 2 * (UInt64(Cardinal(V9)) * Cardinal(V13));
  V5 := V5 xor V9;
  V5 := (V5 shr 24) or (V5 shl 40);
  V1 := V1 + V5 + 2 * (UInt64(Cardinal(V1)) * Cardinal(V5));
  V13 := V13 xor V1;
  V13 := (V13 shr 16) or (V13 shl 48);
  V9 := V9 + V13 + 2 * (UInt64(Cardinal(V9)) * Cardinal(V13));
  V5 := V5 xor V9;
  V5 := (V5 shr 63) or (V5 shl 1);
  V2 := V2 + V6 + 2 * (UInt64(Cardinal(V2)) * Cardinal(V6));
  V14 := V14 xor V2;
  V14 := (V14 shr 32) or (V14 shl 32);
  V10 := V10 + V14 + 2 * (UInt64(Cardinal(V10)) * Cardinal(V14));
  V6 := V6 xor V10;
  V6 := (V6 shr 24) or (V6 shl 40);
  V2 := V2 + V6 + 2 * (UInt64(Cardinal(V2)) * Cardinal(V6));
  V14 := V14 xor V2;
  V14 := (V14 shr 16) or (V14 shl 48);
  V10 := V10 + V14 + 2 * (UInt64(Cardinal(V10)) * Cardinal(V14));
  V6 := V6 xor V10;
  V6 := (V6 shr 63) or (V6 shl 1);
  V3 := V3 + V7 + 2 * (UInt64(Cardinal(V3)) * Cardinal(V7));
  V15 := V15 xor V3;
  V15 := (V15 shr 32) or (V15 shl 32);
  V11 := V11 + V15 + 2 * (UInt64(Cardinal(V11)) * Cardinal(V15));
  V7 := V7 xor V11;
  V7 := (V7 shr 24) or (V7 shl 40);
  V3 := V3 + V7 + 2 * (UInt64(Cardinal(V3)) * Cardinal(V7));
  V15 := V15 xor V3;
  V15 := (V15 shr 16) or (V15 shl 48);
  V11 := V11 + V15 + 2 * (UInt64(Cardinal(V11)) * Cardinal(V15));
  V7 := V7 xor V11;
  V7 := (V7 shr 63) or (V7 shl 1);
  V0 := V0 + V5 + 2 * (UInt64(Cardinal(V0)) * Cardinal(V5));
  V15 := V15 xor V0;
  V15 := (V15 shr 32) or (V15 shl 32);
  V10 := V10 + V15 + 2 * (UInt64(Cardinal(V10)) * Cardinal(V15));
  V5 := V5 xor V10;
  V5 := (V5 shr 24) or (V5 shl 40);
  V0 := V0 + V5 + 2 * (UInt64(Cardinal(V0)) * Cardinal(V5));
  V15 := V15 xor V0;
  V15 := (V15 shr 16) or (V15 shl 48);
  V10 := V10 + V15 + 2 * (UInt64(Cardinal(V10)) * Cardinal(V15));
  V5 := V5 xor V10;
  V5 := (V5 shr 63) or (V5 shl 1);
  V1 := V1 + V6 + 2 * (UInt64(Cardinal(V1)) * Cardinal(V6));
  V12 := V12 xor V1;
  V12 := (V12 shr 32) or (V12 shl 32);
  V11 := V11 + V12 + 2 * (UInt64(Cardinal(V11)) * Cardinal(V12));
  V6 := V6 xor V11;
  V6 := (V6 shr 24) or (V6 shl 40);
  V1 := V1 + V6 + 2 * (UInt64(Cardinal(V1)) * Cardinal(V6));
  V12 := V12 xor V1;
  V12 := (V12 shr 16) or (V12 shl 48);
  V11 := V11 + V12 + 2 * (UInt64(Cardinal(V11)) * Cardinal(V12));
  V6 := V6 xor V11;
  V6 := (V6 shr 63) or (V6 shl 1);
  V2 := V2 + V7 + 2 * (UInt64(Cardinal(V2)) * Cardinal(V7));
  V13 := V13 xor V2;
  V13 := (V13 shr 32) or (V13 shl 32);
  V8 := V8 + V13 + 2 * (UInt64(Cardinal(V8)) * Cardinal(V13));
  V7 := V7 xor V8;
  V7 := (V7 shr 24) or (V7 shl 40);
  V2 := V2 + V7 + 2 * (UInt64(Cardinal(V2)) * Cardinal(V7));
  V13 := V13 xor V2;
  V13 := (V13 shr 16) or (V13 shl 48);
  V8 := V8 + V13 + 2 * (UInt64(Cardinal(V8)) * Cardinal(V13));
  V7 := V7 xor V8;
  V7 := (V7 shr 63) or (V7 shl 1);
  V3 := V3 + V4 + 2 * (UInt64(Cardinal(V3)) * Cardinal(V4));
  V14 := V14 xor V3;
  V14 := (V14 shr 32) or (V14 shl 32);
  V9 := V9 + V14 + 2 * (UInt64(Cardinal(V9)) * Cardinal(V14));
  V4 := V4 xor V9;
  V4 := (V4 shr 24) or (V4 shl 40);
  V3 := V3 + V4 + 2 * (UInt64(Cardinal(V3)) * Cardinal(V4));
  V14 := V14 xor V3;
  V14 := (V14 shr 16) or (V14 shl 48);
  V9 := V9 + V14 + 2 * (UInt64(Cardinal(V9)) * Cardinal(V14));
  V4 := V4 xor V9;
  V4 := (V4 shr 63) or (V4 shl 1);
  R[0] := V0;
  R[1] := V1;
  R[2] := V2;
  R[3] := V3;
  R[4] := V4;
  R[5] := V5;
  R[6] := V6;
  R[7] := V7;
  R[8] := V8;
  R[9] := V9;
  R[10] := V10;
  R[11] := V11;
  R[12] := V12;
  R[13] := V13;
  R[14] := V14;
  R[15] := V15;
end;

procedure PermuteColumn(R: PUInt64);
var
  V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14, V15: UInt64;
begin
  V0 := R[0];
  V1 := R[1];
  V2 := R[16];
  V3 := R[17];
  V4 := R[32];
  V5 := R[33];
  V6 := R[48];
  V7 := R[49];
  V8 := R[64];
  V9 := R[65];
  V10 := R[80];
  V11 := R[81];
  V12 := R[96];
  V13 := R[97];
  V14 := R[112];
  V15 := R[113];
  V0 := V0 + V4 + 2 * (UInt64(Cardinal(V0)) * Cardinal(V4));
  V12 := V12 xor V0;
  V12 := (V12 shr 32) or (V12 shl 32);
  V8 := V8 + V12 + 2 * (UInt64(Cardinal(V8)) * Cardinal(V12));
  V4 := V4 xor V8;
  V4 := (V4 shr 24) or (V4 shl 40);
  V0 := V0 + V4 + 2 * (UInt64(Cardinal(V0)) * Cardinal(V4));
  V12 := V12 xor V0;
  V12 := (V12 shr 16) or (V12 shl 48);
  V8 := V8 + V12 + 2 * (UInt64(Cardinal(V8)) * Cardinal(V12));
  V4 := V4 xor V8;
  V4 := (V4 shr 63) or (V4 shl 1);
  V1 := V1 + V5 + 2 * (UInt64(Cardinal(V1)) * Cardinal(V5));
  V13 := V13 xor V1;
  V13 := (V13 shr 32) or (V13 shl 32);
  V9 := V9 + V13 + 2 * (UInt64(Cardinal(V9)) * Cardinal(V13));
  V5 := V5 xor V9;
  V5 := (V5 shr 24) or (V5 shl 40);
  V1 := V1 + V5 + 2 * (UInt64(Cardinal(V1)) * Cardinal(V5));
  V13 := V13 xor V1;
  V13 := (V13 shr 16) or (V13 shl 48);
  V9 := V9 + V13 + 2 * (UInt64(Cardinal(V9)) * Cardinal(V13));
  V5 := V5 xor V9;
  V5 := (V5 shr 63) or (V5 shl 1);
  V2 := V2 + V6 + 2 * (UInt64(Cardinal(V2)) * Cardinal(V6));
  V14 := V14 xor V2;
  V14 := (V14 shr 32) or (V14 shl 32);
  V10 := V10 + V14 + 2 * (UInt64(Cardinal(V10)) * Cardinal(V14));
  V6 := V6 xor V10;
  V6 := (V6 shr 24) or (V6 shl 40);
  V2 := V2 + V6 + 2 * (UInt64(Cardinal(V2)) * Cardinal(V6));
  V14 := V14 xor V2;
  V14 := (V14 shr 16) or (V14 shl 48);
  V10 := V10 + V14 + 2 * (UInt64(Cardinal(V10)) * Cardinal(V14));
  V6 := V6 xor V10;
  V6 := (V6 shr 63) or (V6 shl 1);
  V3 := V3 + V7 + 2 * (UInt64(Cardinal(V3)) * Cardinal(V7));
  V15 := V15 xor V3;
  V15 := (V15 shr 32) or (V15 shl 32);
  V11 := V11 + V15 + 2 * (UInt64(Cardinal(V11)) * Cardinal(V15));
  V7 := V7 xor V11;
  V7 := (V7 shr 24) or (V7 shl 40);
  V3 := V3 + V7 + 2 * (UInt64(Cardinal(V3)) * Cardinal(V7));
  V15 := V15 xor V3;
  V15 := (V15 shr 16) or (V15 shl 48);
  V11 := V11 + V15 + 2 * (UInt64(Cardinal(V11)) * Cardinal(V15));
  V7 := V7 xor V11;
  V7 := (V7 shr 63) or (V7 shl 1);
  V0 := V0 + V5 + 2 * (UInt64(Cardinal(V0)) * Cardinal(V5));
  V15 := V15 xor V0;
  V15 := (V15 shr 32) or (V15 shl 32);
  V10 := V10 + V15 + 2 * (UInt64(Cardinal(V10)) * Cardinal(V15));
  V5 := V5 xor V10;
  V5 := (V5 shr 24) or (V5 shl 40);
  V0 := V0 + V5 + 2 * (UInt64(Cardinal(V0)) * Cardinal(V5));
  V15 := V15 xor V0;
  V15 := (V15 shr 16) or (V15 shl 48);
  V10 := V10 + V15 + 2 * (UInt64(Cardinal(V10)) * Cardinal(V15));
  V5 := V5 xor V10;
  V5 := (V5 shr 63) or (V5 shl 1);
  V1 := V1 + V6 + 2 * (UInt64(Cardinal(V1)) * Cardinal(V6));
  V12 := V12 xor V1;
  V12 := (V12 shr 32) or (V12 shl 32);
  V11 := V11 + V12 + 2 * (UInt64(Cardinal(V11)) * Cardinal(V12));
  V6 := V6 xor V11;
  V6 := (V6 shr 24) or (V6 shl 40);
  V1 := V1 + V6 + 2 * (UInt64(Cardinal(V1)) * Cardinal(V6));
  V12 := V12 xor V1;
  V12 := (V12 shr 16) or (V12 shl 48);
  V11 := V11 + V12 + 2 * (UInt64(Cardinal(V11)) * Cardinal(V12));
  V6 := V6 xor V11;
  V6 := (V6 shr 63) or (V6 shl 1);
  V2 := V2 + V7 + 2 * (UInt64(Cardinal(V2)) * Cardinal(V7));
  V13 := V13 xor V2;
  V13 := (V13 shr 32) or (V13 shl 32);
  V8 := V8 + V13 + 2 * (UInt64(Cardinal(V8)) * Cardinal(V13));
  V7 := V7 xor V8;
  V7 := (V7 shr 24) or (V7 shl 40);
  V2 := V2 + V7 + 2 * (UInt64(Cardinal(V2)) * Cardinal(V7));
  V13 := V13 xor V2;
  V13 := (V13 shr 16) or (V13 shl 48);
  V8 := V8 + V13 + 2 * (UInt64(Cardinal(V8)) * Cardinal(V13));
  V7 := V7 xor V8;
  V7 := (V7 shr 63) or (V7 shl 1);
  V3 := V3 + V4 + 2 * (UInt64(Cardinal(V3)) * Cardinal(V4));
  V14 := V14 xor V3;
  V14 := (V14 shr 32) or (V14 shl 32);
  V9 := V9 + V14 + 2 * (UInt64(Cardinal(V9)) * Cardinal(V14));
  V4 := V4 xor V9;
  V4 := (V4 shr 24) or (V4 shl 40);
  V3 := V3 + V4 + 2 * (UInt64(Cardinal(V3)) * Cardinal(V4));
  V14 := V14 xor V3;
  V14 := (V14 shr 16) or (V14 shl 48);
  V9 := V9 + V14 + 2 * (UInt64(Cardinal(V9)) * Cardinal(V14));
  V4 := V4 xor V9;
  V4 := (V4 shr 63) or (V4 shl 1);
  R[0] := V0;
  R[1] := V1;
  R[16] := V2;
  R[17] := V3;
  R[32] := V4;
  R[33] := V5;
  R[48] := V6;
  R[49] := V7;
  R[64] := V8;
  R[65] := V9;
  R[80] := V10;
  R[81] := V11;
  R[96] := V12;
  R[97] := V13;
  R[112] := V14;
  R[113] := V15;
end;

// ANext := G(APrev, ARef) (AWithXor 면 기존 ANext 와 xor)
procedure FillBlock(APrev, ARef, ANext: PBlock; AWithXor: Boolean);
var
  R, Tmp: TBlock;
begin
  for var I := 0 to BLOCK_WORDS - 1 do
  begin
    R[I] := ARef[I] xor APrev[I];
  end;

  Tmp := R;
  if AWithXor then
  begin
    for var I := 0 to BLOCK_WORDS - 1 do
    begin
      Tmp[I] := Tmp[I] xor ANext[I];
    end;
  end;

  for var I := 0 to 7 do
  begin
    PermuteRow(@R[16 * I]);
  end;

  for var I := 0 to 7 do
  begin
    PermuteColumn(@R[2 * I]);
  end;

  for var I := 0 to BLOCK_WORDS - 1 do
  begin
    ANext[I] := Tmp[I] xor R[I];
  end;
end;

function Argon2(AType: TArgon2Type; AIterations, AMemKiB, AParallelism: Integer;
  const APassword, ASalt: TBytes; ATagLen: Integer; const ASecret: TBytes; const AData: TBytes): TBytes;
var
  LCtx: TArgonBlake2b;
  LZero, LInput, LAddress: TBlock;
begin
  if (AIterations < 1) or (AParallelism < 1) or (ATagLen < 4) or (AMemKiB < 8 * AParallelism) then
  begin
    raise EArgumentException.Create('Argon2 parameters out of range');
  end;

  // H0
  LCtx.Init(64);
  LCtx.UpdateLE32(AParallelism);
  LCtx.UpdateLE32(ATagLen);
  LCtx.UpdateLE32(AMemKiB);
  LCtx.UpdateLE32(AIterations);
  LCtx.UpdateLE32($13);
  LCtx.UpdateLE32(Ord(AType));
  LCtx.UpdateLE32(Length(APassword));
  LCtx.Update(PByte(APassword), Length(APassword));
  LCtx.UpdateLE32(Length(ASalt));
  LCtx.Update(PByte(ASalt), Length(ASalt));
  LCtx.UpdateLE32(Length(ASecret));
  LCtx.Update(PByte(ASecret), Length(ASecret));
  LCtx.UpdateLE32(Length(AData));
  LCtx.Update(PByte(AData), Length(AData));
  var LH0 := LCtx.Final;

  var LSegment := AMemKiB div (SYNC_POINTS * AParallelism);
  var LLaneLen := LSegment * SYNC_POINTS;
  var LBlocks := LLaneLen * AParallelism;
  var LMem: TArray<TBlock>;
  SetLength(LMem, LBlocks);
  try
    // 레인마다 첫 두 블록
    var LSeed: TBytes;
    SetLength(LSeed, 72);
    Move(LH0[0], LSeed[0], 64);
    for var LLane := 0 to AParallelism - 1 do
    begin
      for var K := 0 to 1 do
      begin
        PCardinal(@LSeed[64])^ := K;
        PCardinal(@LSeed[68])^ := LLane;
        var LB := HashLong(1024, LSeed);
        Move(LB[0], LMem[LLane * LLaneLen + K][0], 1024);
      end;
    end;

    FillChar(LSeed[0], Length(LSeed), 0);
    FillChar(LZero, SizeOf(LZero), 0);

    for var LPass := 0 to AIterations - 1 do
    begin
      for var LSlice := 0 to SYNC_POINTS - 1 do
      begin
        for var LLane := 0 to AParallelism - 1 do
        begin
          var LIndependent := (AType = atArgon2i) or ((AType = atArgon2id) and (LPass = 0) and
            (LSlice < SYNC_POINTS div 2));
          if LIndependent then
          begin
            FillChar(LInput, SizeOf(LInput), 0);
            LInput[0] := LPass;
            LInput[1] := LLane;
            LInput[2] := LSlice;
            LInput[3] := LBlocks;
            LInput[4] := AIterations;
            LInput[5] := Ord(AType);
          end;

          var LStart := 0;
          if (LPass = 0) and (LSlice = 0) then
          begin
            LStart := 2;
            if LIndependent then
            begin
              Inc(LInput[6]);
              FillBlock(@LZero, @LInput, @LAddress, False);
              FillBlock(@LZero, @LAddress, @LAddress, False);
            end;
          end;

          var LCur := LLane * LLaneLen + LSlice * LSegment + LStart;
          var LPrev: Integer;
          if LCur mod LLaneLen = 0 then
          begin
            LPrev := LCur + LLaneLen - 1;
          end
          else
          begin
            LPrev := LCur - 1;
          end;

          for var I := LStart to LSegment - 1 do
          begin
            if LCur mod LLaneLen = 1 then
            begin
              LPrev := LCur - 1;
            end;

            var LRand: UInt64;
            if LIndependent then
            begin
              if I mod BLOCK_WORDS = 0 then
              begin
                Inc(LInput[6]);
                FillBlock(@LZero, @LInput, @LAddress, False);
                FillBlock(@LZero, @LAddress, @LAddress, False);
              end;

              LRand := LAddress[I mod BLOCK_WORDS];
            end
            else
            begin
              LRand := LMem[LPrev][0];
            end;

            var LRefLane := Integer((LRand shr 32) mod UInt64(AParallelism));
            if (LPass = 0) and (LSlice = 0) then
            begin
              LRefLane := LLane;
            end;

            // 참조할 블록 위치(RFC 9106 3.4.1.2)
            var LSameLane := LRefLane = LLane;
            var LArea: UInt64;
            if LPass = 0 then
            begin
              if LSlice = 0 then
              begin
                LArea := I - 1;
              end
              else
              begin
                if LSameLane then
                begin
                  LArea := UInt64(LSlice * LSegment + I - 1);
                end
                else
                begin
                  LArea := UInt64(LSlice * LSegment);
                  if I = 0 then
                  begin
                    Dec(LArea);
                  end;
                end;
              end;
            end
            else
            begin
              if LSameLane then
              begin
                LArea := UInt64(LLaneLen - LSegment + I - 1);
              end
              else
              begin
                LArea := UInt64(LLaneLen - LSegment);
                if I = 0 then
                begin
                  Dec(LArea);
                end;
              end;
            end;

            var LRel := UInt64(Cardinal(LRand));
            LRel := (LRel * LRel) shr 32;
            LRel := LArea - 1 - ((LArea * LRel) shr 32);
            var LStartPos: UInt64 := 0;
            if (LPass <> 0) and (LSlice <> SYNC_POINTS - 1) then
            begin
              LStartPos := UInt64((LSlice + 1) * LSegment);
            end;

            var LRefIndex := Integer((LStartPos + LRel) mod UInt64(LLaneLen));
            FillBlock(@LMem[LPrev], @LMem[LRefLane * LLaneLen + LRefIndex], @LMem[LCur], LPass > 0);
            Inc(LCur);
            Inc(LPrev);
          end;
        end;
      end;
    end;

    // 레인마다 마지막 블록을 xor 해 태그를 낸다
    var LFinal := LMem[LLaneLen - 1];
    for var LLane := 1 to AParallelism - 1 do
    begin
      for var I := 0 to BLOCK_WORDS - 1 do
      begin
        LFinal[I] := LFinal[I] xor LMem[LLane * LLaneLen + LLaneLen - 1][I];
      end;
    end;

    var LBytes: TBytes;
    SetLength(LBytes, 1024);
    Move(LFinal[0], LBytes[0], 1024);
    Result := HashLong(ATagLen, LBytes);
    FillChar(LBytes[0], 1024, 0);
    FillChar(LFinal, SizeOf(LFinal), 0);
  finally
    // 비밀번호에서 나온 메모리다 — 돌려주기 전에 지운다
    if LBlocks > 0 then
    begin
      FillChar(LMem[0], LBlocks * SizeOf(TBlock), 0);
    end;

    FillChar(LH0[0], Length(LH0), 0);
  end;
end;
{$ENDREGION}

{$REGION 'PHC 문자열'}
const
  TYPE_NAMES: array[TArgon2Type] of string = ('argon2d', 'argon2i', 'argon2id');
  // 확인할 때 받아들이는 상한 — 남이 만든 해시 문자열 하나로 메모리·시간을 무한히 쓰게 하지 않는다
  MAX_MEM_KIB = 4 * 1024 * 1024;
  MAX_ITERATIONS = 1000;
  MAX_LANES = 64;

function B64Encode(const AData: TBytes): string;
begin
  Result := TNetEncoding.Base64String.EncodeBytesToString(AData);
  Result := StringReplace(StringReplace(Result, #13#10, '', [rfReplaceAll]), '=', '', [rfReplaceAll]);
end;

function B64Decode(const AText: string; out AData: TBytes): Boolean;
begin
  AData := nil;
  if AText = '' then
  begin
    Exit(False);
  end;

  for var C in AText do
  begin
    if not CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '+', '/']) then
    begin
      Exit(False);
    end;
  end;

  if Length(AText) mod 4 = 1 then
  begin
    Exit(False);
  end;

  var LText := AText;
  while Length(LText) mod 4 <> 0 do
  begin
    LText := LText + '=';
  end;

  AData := TNetEncoding.Base64String.DecodeStringToBytes(LText);
  Result := Length(AData) > 0;
end;

function Argon2HashString(AType: TArgon2Type; AIterations, AMemKiB, AParallelism: Integer;
  const APassword, ASalt: TBytes; ATagLen: Integer): string;
begin
  var LTag := Argon2(AType, AIterations, AMemKiB, AParallelism, APassword, ASalt, ATagLen);
  Result := Format('$%s$v=19$m=%d,t=%d,p=%d$%s$%s', [TYPE_NAMES[AType], AMemKiB, AIterations, AParallelism,
    B64Encode(ASalt), B64Encode(LTag)]);
end;

function TryParam(const AText, AName: string; AMax: Integer; out AValue: Integer): Boolean;
begin
  Result := AText.StartsWith(AName + '=') and TryStrToInt(Copy(AText, Length(AName) + 2, MaxInt), AValue) and
    (AValue >= 1) and (AValue <= AMax);
end;

function Argon2VerifyString(const AHash: string; const APassword: TBytes): Boolean;
begin
  Result := False;
  // ['', 종류, v=19, m=..,t=..,p=.., 솔트, 해시]
  var LParts := AHash.Split(['$']);
  if (Length(LParts) <> 6) or (LParts[0] <> '') or (LParts[2] <> 'v=19') then
  begin
    Exit;
  end;

  var LType: TArgon2Type;
  var LFound := False;
  for var T := Low(TArgon2Type) to High(TArgon2Type) do
  begin
    if LParts[1] = TYPE_NAMES[T] then
    begin
      LType := T;
      LFound := True;
    end;
  end;

  if not LFound then
  begin
    Exit;
  end;

  var LParams := LParts[3].Split([',']);
  var LMem, LIter, LLanes: Integer;
  if (Length(LParams) <> 3) or not TryParam(LParams[0], 'm', MAX_MEM_KIB, LMem) or
    not TryParam(LParams[1], 't', MAX_ITERATIONS, LIter) or not TryParam(LParams[2], 'p', MAX_LANES, LLanes) or
    (LMem < 8 * LLanes) then
  begin
    Exit;
  end;

  var LSalt, LExpected: TBytes;
  if not B64Decode(LParts[4], LSalt) or not B64Decode(LParts[5], LExpected) or (Length(LExpected) < 4) then
  begin
    Exit;
  end;

  var LActual := Argon2(LType, LIter, LMem, LLanes, APassword, LSalt, Length(LExpected));
  var LDiff: Byte := 0;
  for var I := 0 to High(LActual) do
  begin
    LDiff := LDiff or (LActual[I] xor LExpected[I]);
  end;

  FillChar(LActual[0], Length(LActual), 0);
  Result := LDiff = 0;
end;
{$ENDREGION}

end.
