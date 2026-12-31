/// <summary>
///   SipHash-2-4 (Aumasson, Bernstein): a keyed PRF to defend hash tables against flooding. Not for MAC or
///   signatures (the 64-bit output is too weak against forgery; use HMAC of System.Hash.Crypto for message
///   authentication). Use it with a random key per process when putting externally supplied keys (HTTP headers, JSON
///   keys etc.) in a table.
/// </summary>
/// <remarks>
///   Gives the same values as the 64 entries of vectors.h of the reference implementation (github.com/veorq/SipHash).
///   Adapted from HlpSipHash of HashLib4Pascal (MIT, source/system/LICENSE-HashLib4Pascal.txt).
/// </remarks>
unit System.Hash.NonCrypto.SipHash;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

/// <summary>SipHash-2-4 of ALen bytes of AData with 16-byte key AKey (64-bit; little-endian output as integer).</summary>
function HashSipHash24(const AKey: TDigest16; const AData; ALen: NativeInt): UInt64;

implementation

function HashSipHash24(const AKey: TDigest16; const AData; ALen: NativeInt): UInt64;
var
  V0, V1, V2, V3: UInt64;
  K0, K1: UInt64;
  M: UInt64;
  LP: PByte;
  LBlocks: NativeInt;
  I: NativeInt;
  LTail: array[0..7] of Byte;

begin
  // 주의: 라운드를 풀어 적는다 — var 인자 인라인 절차로 두면 상태가 레지스터에 남지 않아 4배 느리다.
  K0 := PUInt64(@AKey[0])^;
  K1 := PUInt64(@AKey[8])^;
  V0 := K0 xor UInt64($736F6D6570736575);
  V1 := K1 xor UInt64($646F72616E646F6D);
  V2 := K0 xor UInt64($6C7967656E657261);
  V3 := K1 xor UInt64($7465646279746573);
  LP := @AData;
  LBlocks := ALen div 8;
  for I := 0 to LBlocks - 1 do
  begin
    M := PUInt64(LP + I * 8)^;
    V3 := V3 xor M;
    V0 := V0 + V1;
    V1 := (V1 shl 13) or (V1 shr 51);
    V1 := V1 xor V0;
    V0 := (V0 shl 32) or (V0 shr 32);
    V2 := V2 + V3;
    V3 := (V3 shl 16) or (V3 shr 48);
    V3 := V3 xor V2;
    V0 := V0 + V3;
    V3 := (V3 shl 21) or (V3 shr 43);
    V3 := V3 xor V0;
    V2 := V2 + V1;
    V1 := (V1 shl 17) or (V1 shr 47);
    V1 := V1 xor V2;
    V2 := (V2 shl 32) or (V2 shr 32);
    V0 := V0 + V1;
    V1 := (V1 shl 13) or (V1 shr 51);
    V1 := V1 xor V0;
    V0 := (V0 shl 32) or (V0 shr 32);
    V2 := V2 + V3;
    V3 := (V3 shl 16) or (V3 shr 48);
    V3 := V3 xor V2;
    V0 := V0 + V3;
    V3 := (V3 shl 21) or (V3 shr 43);
    V3 := V3 xor V0;
    V2 := V2 + V1;
    V1 := (V1 shl 17) or (V1 shr 47);
    V1 := V1 xor V2;
    V2 := (V2 shl 32) or (V2 shr 32);
    V0 := V0 xor M;
  end;

  // 마지막 블록: 남은 0..7 바이트 + 맨 위 바이트에 길이(mod 256).
  FillChar(LTail, SizeOf(LTail), 0);
  Move((LP + LBlocks * 8)^, LTail[0], ALen and 7);
  LTail[7] := Byte(ALen);
  M := PUInt64(@LTail[0])^;
  V3 := V3 xor M;
  V0 := V0 + V1;
  V1 := (V1 shl 13) or (V1 shr 51);
  V1 := V1 xor V0;
  V0 := (V0 shl 32) or (V0 shr 32);
  V2 := V2 + V3;
  V3 := (V3 shl 16) or (V3 shr 48);
  V3 := V3 xor V2;
  V0 := V0 + V3;
  V3 := (V3 shl 21) or (V3 shr 43);
  V3 := V3 xor V0;
  V2 := V2 + V1;
  V1 := (V1 shl 17) or (V1 shr 47);
  V1 := V1 xor V2;
  V2 := (V2 shl 32) or (V2 shr 32);
  V0 := V0 + V1;
  V1 := (V1 shl 13) or (V1 shr 51);
  V1 := V1 xor V0;
  V0 := (V0 shl 32) or (V0 shr 32);
  V2 := V2 + V3;
  V3 := (V3 shl 16) or (V3 shr 48);
  V3 := V3 xor V2;
  V0 := V0 + V3;
  V3 := (V3 shl 21) or (V3 shr 43);
  V3 := V3 xor V0;
  V2 := V2 + V1;
  V1 := (V1 shl 17) or (V1 shr 47);
  V1 := V1 xor V2;
  V2 := (V2 shl 32) or (V2 shr 32);
  V0 := V0 xor M;
  V2 := V2 xor $FF;
  V0 := V0 + V1;
  V1 := (V1 shl 13) or (V1 shr 51);
  V1 := V1 xor V0;
  V0 := (V0 shl 32) or (V0 shr 32);
  V2 := V2 + V3;
  V3 := (V3 shl 16) or (V3 shr 48);
  V3 := V3 xor V2;
  V0 := V0 + V3;
  V3 := (V3 shl 21) or (V3 shr 43);
  V3 := V3 xor V0;
  V2 := V2 + V1;
  V1 := (V1 shl 17) or (V1 shr 47);
  V1 := V1 xor V2;
  V2 := (V2 shl 32) or (V2 shr 32);
  V0 := V0 + V1;
  V1 := (V1 shl 13) or (V1 shr 51);
  V1 := V1 xor V0;
  V0 := (V0 shl 32) or (V0 shr 32);
  V2 := V2 + V3;
  V3 := (V3 shl 16) or (V3 shr 48);
  V3 := V3 xor V2;
  V0 := V0 + V3;
  V3 := (V3 shl 21) or (V3 shr 43);
  V3 := V3 xor V0;
  V2 := V2 + V1;
  V1 := (V1 shl 17) or (V1 shr 47);
  V1 := V1 xor V2;
  V2 := (V2 shl 32) or (V2 shr 32);
  V0 := V0 + V1;
  V1 := (V1 shl 13) or (V1 shr 51);
  V1 := V1 xor V0;
  V0 := (V0 shl 32) or (V0 shr 32);
  V2 := V2 + V3;
  V3 := (V3 shl 16) or (V3 shr 48);
  V3 := V3 xor V2;
  V0 := V0 + V3;
  V3 := (V3 shl 21) or (V3 shr 43);
  V3 := V3 xor V0;
  V2 := V2 + V1;
  V1 := (V1 shl 17) or (V1 shr 47);
  V1 := V1 xor V2;
  V2 := (V2 shl 32) or (V2 shr 32);
  V0 := V0 + V1;
  V1 := (V1 shl 13) or (V1 shr 51);
  V1 := V1 xor V0;
  V0 := (V0 shl 32) or (V0 shr 32);
  V2 := V2 + V3;
  V3 := (V3 shl 16) or (V3 shr 48);
  V3 := V3 xor V2;
  V0 := V0 + V3;
  V3 := (V3 shl 21) or (V3 shr 43);
  V3 := V3 xor V0;
  V2 := V2 + V1;
  V1 := (V1 shl 17) or (V1 shr 47);
  V1 := V1 xor V2;
  V2 := (V2 shl 32) or (V2 shr 32);

  Result := V0 xor V1 xor V2 xor V3;
end;

end.
