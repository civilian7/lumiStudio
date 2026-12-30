/// <summary>
///   MurmurHash3 (Austin Appleby, SMHasher): x86_32 and x64_128. A non-cryptographic hash for hash tables and
///   bloom filters. Collisions can be made if the seed is known, so for flood defense of tables that take external
///   input use SipHash.
/// </summary>
/// <remarks>
///   Output equals the SMHasher reference implementation: x64_128 gives h1 and h2 in turn as 16 little-endian bytes.
///   Adapted from HlpMurmurHash3_x86_32 and HlpMurmurHash3_x64_128 of HashLib4Pascal (MIT,
///   source/system/LICENSE-HashLib4Pascal.txt).
/// </remarks>
unit System.Hash.NonCrypto.Murmur;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

/// <summary>MurmurHash3_x86_32 of ALen bytes of AData with seed ASeed.</summary>
function HashMurmur3_32(const AData; ALen: NativeInt; ASeed: UInt32 = 0): UInt32;
/// <summary>MurmurHash3_x64_128 of ALen bytes of AData with seed ASeed (h1 and h2 little-endian).</summary>
function HashMurmur3_128(const AData; ALen: NativeInt; ASeed: UInt32 = 0): TDigest16;

implementation

function FMix32(H: UInt32): UInt32; inline;
begin
  H := H xor (H shr 16);
  H := H * UInt32($85EBCA6B);
  H := H xor (H shr 13);
  H := H * UInt32($C2B2AE35);
  Result := H xor (H shr 16);
end;

function FMix64(K: UInt64): UInt64; inline;
begin
  K := K xor (K shr 33);
  K := K * UInt64($FF51AFD7ED558CCD);
  K := K xor (K shr 33);
  K := K * UInt64($C4CEB9FE1A85EC53);
  Result := K xor (K shr 33);
end;

function HashMurmur3_32(const AData; ALen: NativeInt; ASeed: UInt32): UInt32;
const
  C1 = UInt32($CC9E2D51);
  C2 = UInt32($1B873593);
var
  LP: PByte;
  LBlocks: NativeInt;
  I: NativeInt;
  H1: UInt32;
  K1: UInt32;
  LTail: PByte;
begin
  LP := @AData;
  H1 := ASeed;
  LBlocks := ALen div 4;
  for I := 0 to LBlocks - 1 do
  begin
    K1 := PUInt32(LP + I * 4)^;
    K1 := HashRotL32(K1 * C1, 15) * C2;
    H1 := H1 xor K1;
    H1 := HashRotL32(H1, 13) * 5 + UInt32($E6546B64);
  end;

  LTail := LP + LBlocks * 4;
  K1 := 0;
  case ALen and 3 of
    3:
      begin
        K1 := (UInt32(LTail[2]) shl 16) or (UInt32(LTail[1]) shl 8) or LTail[0];
      end;
    2:
      begin
        K1 := (UInt32(LTail[1]) shl 8) or LTail[0];
      end;
    1:
      begin
        K1 := LTail[0];
      end;
  end;

  if (ALen and 3) <> 0 then
  begin
    H1 := H1 xor (HashRotL32(K1 * C1, 15) * C2);
  end;

  Result := FMix32(H1 xor UInt32(ALen));
end;

function HashMurmur3_128(const AData; ALen: NativeInt; ASeed: UInt32): TDigest16;
const
  C1 = UInt64($87C37B91114253D5);
  C2 = UInt64($4CF5AD432745937F);
var
  LP: PByte;
  LBlocks: NativeInt;
  I: NativeInt;
  H1, H2, K1, K2: UInt64;
  LTail: array[0..15] of Byte;
  LRest: NativeInt;
begin
  LP := @AData;
  H1 := ASeed;
  H2 := ASeed;
  LBlocks := ALen div 16;
  for I := 0 to LBlocks - 1 do
  begin
    K1 := PUInt64(LP + I * 16)^;
    K2 := PUInt64(LP + I * 16 + 8)^;
    H1 := H1 xor (HashRotL64(K1 * C1, 31) * C2);
    H1 := (HashRotL64(H1, 27) + H2) * 5 + UInt64($52DCE729);
    H2 := H2 xor (HashRotL64(K2 * C2, 33) * C1);
    H2 := (HashRotL64(H2, 31) + H1) * 5 + UInt64($38495AB5);
  end;

  // 남은 1..15 바이트는 0 으로 채운 16바이트로 읽는다 — 참조 구현의 길이별 분기와 같은 값이다.
  LRest := ALen and 15;
  if LRest > 0 then
  begin
    FillChar(LTail, SizeOf(LTail), 0);
    Move((LP + LBlocks * 16)^, LTail[0], LRest);
    K1 := PUInt64(@LTail[0])^;
    K2 := PUInt64(@LTail[8])^;
    if LRest > 8 then
    begin
      H2 := H2 xor (HashRotL64(K2 * C2, 33) * C1);
    end;

    H1 := H1 xor (HashRotL64(K1 * C1, 31) * C2);
  end;

  H1 := H1 xor UInt64(ALen);
  H2 := H2 xor UInt64(ALen);
  H1 := H1 + H2;
  H2 := H2 + H1;
  H1 := FMix64(H1);
  H2 := FMix64(H2);
  H1 := H1 + H2;
  H2 := H2 + H1;
  PUInt64(@Result[0])^ := H1;
  PUInt64(@Result[8])^ := H2;
end;

end.
