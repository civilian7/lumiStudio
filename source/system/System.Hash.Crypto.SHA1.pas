/// <summary>
///   SHA-1 (FIPS 180-4, RFC 3174): a streaming calculator and one-shot functions.
/// </summary>
/// <remarks>
///   Not for new designs. Collisions can be made (SHAttered). Use it only for compatibility with old protocols
///   (WebSocket handshake, TOTP, Git objects etc.) and for HMAC-SHA1. Runs SHA-NI instructions if present, otherwise
///   the AVX2 kernel if AVX2 is present, otherwise unrolled Pascal.
///   Adapted from HlpSHA1, HlpSHA1X86Backend and the SHA-NI and AVX2 kernels of HashLib4Pascal (MIT,
///   source/system/LICENSE-HashLib4Pascal.txt).
/// </remarks>
unit System.Hash.Crypto.SHA1;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

type
  /// <summary>20-byte SHA-1 digest.</summary>
  TSHA1Digest = TDigest20;

  /// <summary>
  ///   Streaming SHA-1 calculator (value type). Init → Update (many) → Final. Assignment duplicates intermediate state.
  /// </summary>
  TSHA1 = record
  strict private
    FState: array[0..4] of UInt32;
    FBuffer: array[0..63] of Byte;
    FBufLen: Integer;
    FTotalLen: UInt64;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding, produces the digest and clears the state. Init is needed before reuse.</summary>
    function Final: TSHA1Digest;
    /// <summary>SHA-1 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TSHA1Digest; static;
    /// <summary>SHA-1 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TSHA1Digest; static;
  end;

implementation

type
  TSHA1CompressProc = procedure(AState, AData: Pointer; ANumBlocks: NativeUInt);

var
  GCompress: TSHA1CompressProc;

// 64바이트 블록 ANumBlocks 개로 5워드 상태를 갱신한다. 80라운드를 펼쳐 두고 변수 이름을 돌려 쓰므로 라운드마다 레지스터를 옮기지 않는다.
procedure SHA1CompressScalar(AState, AData: Pointer; ANumBlocks: NativeUInt);
var
  LS: PUInt32;
  LP: PByte;
  W: array[0..15] of UInt32;
  A, B, C, D, E: UInt32;
  I: Integer;
begin
  LS := AState;
  LP := AData;
  while ANumBlocks > 0 do
  begin
    for I := 0 to 15 do
    begin
      W[I] := HashLoadBE32(LP + I * 4);
    end;

    A := LS[0];
    B := LS[1];
    C := LS[2];
    D := LS[3];
    E := LS[4];
    E := E + HashRotL32(A, 5) + (D xor (B and (C xor D))) + $5A827999 + W[0];
    B := HashRotL32(B, 30);
    D := D + HashRotL32(E, 5) + (C xor (A and (B xor C))) + $5A827999 + W[1];
    A := HashRotL32(A, 30);
    C := C + HashRotL32(D, 5) + (B xor (E and (A xor B))) + $5A827999 + W[2];
    E := HashRotL32(E, 30);
    B := B + HashRotL32(C, 5) + (A xor (D and (E xor A))) + $5A827999 + W[3];
    D := HashRotL32(D, 30);
    A := A + HashRotL32(B, 5) + (E xor (C and (D xor E))) + $5A827999 + W[4];
    C := HashRotL32(C, 30);
    E := E + HashRotL32(A, 5) + (D xor (B and (C xor D))) + $5A827999 + W[5];
    B := HashRotL32(B, 30);
    D := D + HashRotL32(E, 5) + (C xor (A and (B xor C))) + $5A827999 + W[6];
    A := HashRotL32(A, 30);
    C := C + HashRotL32(D, 5) + (B xor (E and (A xor B))) + $5A827999 + W[7];
    E := HashRotL32(E, 30);
    B := B + HashRotL32(C, 5) + (A xor (D and (E xor A))) + $5A827999 + W[8];
    D := HashRotL32(D, 30);
    A := A + HashRotL32(B, 5) + (E xor (C and (D xor E))) + $5A827999 + W[9];
    C := HashRotL32(C, 30);
    E := E + HashRotL32(A, 5) + (D xor (B and (C xor D))) + $5A827999 + W[10];
    B := HashRotL32(B, 30);
    D := D + HashRotL32(E, 5) + (C xor (A and (B xor C))) + $5A827999 + W[11];
    A := HashRotL32(A, 30);
    C := C + HashRotL32(D, 5) + (B xor (E and (A xor B))) + $5A827999 + W[12];
    E := HashRotL32(E, 30);
    B := B + HashRotL32(C, 5) + (A xor (D and (E xor A))) + $5A827999 + W[13];
    D := HashRotL32(D, 30);
    A := A + HashRotL32(B, 5) + (E xor (C and (D xor E))) + $5A827999 + W[14];
    C := HashRotL32(C, 30);
    E := E + HashRotL32(A, 5) + (D xor (B and (C xor D))) + $5A827999 + W[15];
    B := HashRotL32(B, 30);
    W[0] := HashRotL32(W[13] xor W[8] xor W[2] xor W[0], 1);
    D := D + HashRotL32(E, 5) + (C xor (A and (B xor C))) + $5A827999 + W[0];
    A := HashRotL32(A, 30);
    W[1] := HashRotL32(W[14] xor W[9] xor W[3] xor W[1], 1);
    C := C + HashRotL32(D, 5) + (B xor (E and (A xor B))) + $5A827999 + W[1];
    E := HashRotL32(E, 30);
    W[2] := HashRotL32(W[15] xor W[10] xor W[4] xor W[2], 1);
    B := B + HashRotL32(C, 5) + (A xor (D and (E xor A))) + $5A827999 + W[2];
    D := HashRotL32(D, 30);
    W[3] := HashRotL32(W[0] xor W[11] xor W[5] xor W[3], 1);
    A := A + HashRotL32(B, 5) + (E xor (C and (D xor E))) + $5A827999 + W[3];
    C := HashRotL32(C, 30);
    W[4] := HashRotL32(W[1] xor W[12] xor W[6] xor W[4], 1);
    E := E + HashRotL32(A, 5) + (B xor C xor D) + $6ED9EBA1 + W[4];
    B := HashRotL32(B, 30);
    W[5] := HashRotL32(W[2] xor W[13] xor W[7] xor W[5], 1);
    D := D + HashRotL32(E, 5) + (A xor B xor C) + $6ED9EBA1 + W[5];
    A := HashRotL32(A, 30);
    W[6] := HashRotL32(W[3] xor W[14] xor W[8] xor W[6], 1);
    C := C + HashRotL32(D, 5) + (E xor A xor B) + $6ED9EBA1 + W[6];
    E := HashRotL32(E, 30);
    W[7] := HashRotL32(W[4] xor W[15] xor W[9] xor W[7], 1);
    B := B + HashRotL32(C, 5) + (D xor E xor A) + $6ED9EBA1 + W[7];
    D := HashRotL32(D, 30);
    W[8] := HashRotL32(W[5] xor W[0] xor W[10] xor W[8], 1);
    A := A + HashRotL32(B, 5) + (C xor D xor E) + $6ED9EBA1 + W[8];
    C := HashRotL32(C, 30);
    W[9] := HashRotL32(W[6] xor W[1] xor W[11] xor W[9], 1);
    E := E + HashRotL32(A, 5) + (B xor C xor D) + $6ED9EBA1 + W[9];
    B := HashRotL32(B, 30);
    W[10] := HashRotL32(W[7] xor W[2] xor W[12] xor W[10], 1);
    D := D + HashRotL32(E, 5) + (A xor B xor C) + $6ED9EBA1 + W[10];
    A := HashRotL32(A, 30);
    W[11] := HashRotL32(W[8] xor W[3] xor W[13] xor W[11], 1);
    C := C + HashRotL32(D, 5) + (E xor A xor B) + $6ED9EBA1 + W[11];
    E := HashRotL32(E, 30);
    W[12] := HashRotL32(W[9] xor W[4] xor W[14] xor W[12], 1);
    B := B + HashRotL32(C, 5) + (D xor E xor A) + $6ED9EBA1 + W[12];
    D := HashRotL32(D, 30);
    W[13] := HashRotL32(W[10] xor W[5] xor W[15] xor W[13], 1);
    A := A + HashRotL32(B, 5) + (C xor D xor E) + $6ED9EBA1 + W[13];
    C := HashRotL32(C, 30);
    W[14] := HashRotL32(W[11] xor W[6] xor W[0] xor W[14], 1);
    E := E + HashRotL32(A, 5) + (B xor C xor D) + $6ED9EBA1 + W[14];
    B := HashRotL32(B, 30);
    W[15] := HashRotL32(W[12] xor W[7] xor W[1] xor W[15], 1);
    D := D + HashRotL32(E, 5) + (A xor B xor C) + $6ED9EBA1 + W[15];
    A := HashRotL32(A, 30);
    W[0] := HashRotL32(W[13] xor W[8] xor W[2] xor W[0], 1);
    C := C + HashRotL32(D, 5) + (E xor A xor B) + $6ED9EBA1 + W[0];
    E := HashRotL32(E, 30);
    W[1] := HashRotL32(W[14] xor W[9] xor W[3] xor W[1], 1);
    B := B + HashRotL32(C, 5) + (D xor E xor A) + $6ED9EBA1 + W[1];
    D := HashRotL32(D, 30);
    W[2] := HashRotL32(W[15] xor W[10] xor W[4] xor W[2], 1);
    A := A + HashRotL32(B, 5) + (C xor D xor E) + $6ED9EBA1 + W[2];
    C := HashRotL32(C, 30);
    W[3] := HashRotL32(W[0] xor W[11] xor W[5] xor W[3], 1);
    E := E + HashRotL32(A, 5) + (B xor C xor D) + $6ED9EBA1 + W[3];
    B := HashRotL32(B, 30);
    W[4] := HashRotL32(W[1] xor W[12] xor W[6] xor W[4], 1);
    D := D + HashRotL32(E, 5) + (A xor B xor C) + $6ED9EBA1 + W[4];
    A := HashRotL32(A, 30);
    W[5] := HashRotL32(W[2] xor W[13] xor W[7] xor W[5], 1);
    C := C + HashRotL32(D, 5) + (E xor A xor B) + $6ED9EBA1 + W[5];
    E := HashRotL32(E, 30);
    W[6] := HashRotL32(W[3] xor W[14] xor W[8] xor W[6], 1);
    B := B + HashRotL32(C, 5) + (D xor E xor A) + $6ED9EBA1 + W[6];
    D := HashRotL32(D, 30);
    W[7] := HashRotL32(W[4] xor W[15] xor W[9] xor W[7], 1);
    A := A + HashRotL32(B, 5) + (C xor D xor E) + $6ED9EBA1 + W[7];
    C := HashRotL32(C, 30);
    W[8] := HashRotL32(W[5] xor W[0] xor W[10] xor W[8], 1);
    E := E + HashRotL32(A, 5) + ((B and C) or (D and (B or C))) + $8F1BBCDC + W[8];
    B := HashRotL32(B, 30);
    W[9] := HashRotL32(W[6] xor W[1] xor W[11] xor W[9], 1);
    D := D + HashRotL32(E, 5) + ((A and B) or (C and (A or B))) + $8F1BBCDC + W[9];
    A := HashRotL32(A, 30);
    W[10] := HashRotL32(W[7] xor W[2] xor W[12] xor W[10], 1);
    C := C + HashRotL32(D, 5) + ((E and A) or (B and (E or A))) + $8F1BBCDC + W[10];
    E := HashRotL32(E, 30);
    W[11] := HashRotL32(W[8] xor W[3] xor W[13] xor W[11], 1);
    B := B + HashRotL32(C, 5) + ((D and E) or (A and (D or E))) + $8F1BBCDC + W[11];
    D := HashRotL32(D, 30);
    W[12] := HashRotL32(W[9] xor W[4] xor W[14] xor W[12], 1);
    A := A + HashRotL32(B, 5) + ((C and D) or (E and (C or D))) + $8F1BBCDC + W[12];
    C := HashRotL32(C, 30);
    W[13] := HashRotL32(W[10] xor W[5] xor W[15] xor W[13], 1);
    E := E + HashRotL32(A, 5) + ((B and C) or (D and (B or C))) + $8F1BBCDC + W[13];
    B := HashRotL32(B, 30);
    W[14] := HashRotL32(W[11] xor W[6] xor W[0] xor W[14], 1);
    D := D + HashRotL32(E, 5) + ((A and B) or (C and (A or B))) + $8F1BBCDC + W[14];
    A := HashRotL32(A, 30);
    W[15] := HashRotL32(W[12] xor W[7] xor W[1] xor W[15], 1);
    C := C + HashRotL32(D, 5) + ((E and A) or (B and (E or A))) + $8F1BBCDC + W[15];
    E := HashRotL32(E, 30);
    W[0] := HashRotL32(W[13] xor W[8] xor W[2] xor W[0], 1);
    B := B + HashRotL32(C, 5) + ((D and E) or (A and (D or E))) + $8F1BBCDC + W[0];
    D := HashRotL32(D, 30);
    W[1] := HashRotL32(W[14] xor W[9] xor W[3] xor W[1], 1);
    A := A + HashRotL32(B, 5) + ((C and D) or (E and (C or D))) + $8F1BBCDC + W[1];
    C := HashRotL32(C, 30);
    W[2] := HashRotL32(W[15] xor W[10] xor W[4] xor W[2], 1);
    E := E + HashRotL32(A, 5) + ((B and C) or (D and (B or C))) + $8F1BBCDC + W[2];
    B := HashRotL32(B, 30);
    W[3] := HashRotL32(W[0] xor W[11] xor W[5] xor W[3], 1);
    D := D + HashRotL32(E, 5) + ((A and B) or (C and (A or B))) + $8F1BBCDC + W[3];
    A := HashRotL32(A, 30);
    W[4] := HashRotL32(W[1] xor W[12] xor W[6] xor W[4], 1);
    C := C + HashRotL32(D, 5) + ((E and A) or (B and (E or A))) + $8F1BBCDC + W[4];
    E := HashRotL32(E, 30);
    W[5] := HashRotL32(W[2] xor W[13] xor W[7] xor W[5], 1);
    B := B + HashRotL32(C, 5) + ((D and E) or (A and (D or E))) + $8F1BBCDC + W[5];
    D := HashRotL32(D, 30);
    W[6] := HashRotL32(W[3] xor W[14] xor W[8] xor W[6], 1);
    A := A + HashRotL32(B, 5) + ((C and D) or (E and (C or D))) + $8F1BBCDC + W[6];
    C := HashRotL32(C, 30);
    W[7] := HashRotL32(W[4] xor W[15] xor W[9] xor W[7], 1);
    E := E + HashRotL32(A, 5) + ((B and C) or (D and (B or C))) + $8F1BBCDC + W[7];
    B := HashRotL32(B, 30);
    W[8] := HashRotL32(W[5] xor W[0] xor W[10] xor W[8], 1);
    D := D + HashRotL32(E, 5) + ((A and B) or (C and (A or B))) + $8F1BBCDC + W[8];
    A := HashRotL32(A, 30);
    W[9] := HashRotL32(W[6] xor W[1] xor W[11] xor W[9], 1);
    C := C + HashRotL32(D, 5) + ((E and A) or (B and (E or A))) + $8F1BBCDC + W[9];
    E := HashRotL32(E, 30);
    W[10] := HashRotL32(W[7] xor W[2] xor W[12] xor W[10], 1);
    B := B + HashRotL32(C, 5) + ((D and E) or (A and (D or E))) + $8F1BBCDC + W[10];
    D := HashRotL32(D, 30);
    W[11] := HashRotL32(W[8] xor W[3] xor W[13] xor W[11], 1);
    A := A + HashRotL32(B, 5) + ((C and D) or (E and (C or D))) + $8F1BBCDC + W[11];
    C := HashRotL32(C, 30);
    W[12] := HashRotL32(W[9] xor W[4] xor W[14] xor W[12], 1);
    E := E + HashRotL32(A, 5) + (B xor C xor D) + $CA62C1D6 + W[12];
    B := HashRotL32(B, 30);
    W[13] := HashRotL32(W[10] xor W[5] xor W[15] xor W[13], 1);
    D := D + HashRotL32(E, 5) + (A xor B xor C) + $CA62C1D6 + W[13];
    A := HashRotL32(A, 30);
    W[14] := HashRotL32(W[11] xor W[6] xor W[0] xor W[14], 1);
    C := C + HashRotL32(D, 5) + (E xor A xor B) + $CA62C1D6 + W[14];
    E := HashRotL32(E, 30);
    W[15] := HashRotL32(W[12] xor W[7] xor W[1] xor W[15], 1);
    B := B + HashRotL32(C, 5) + (D xor E xor A) + $CA62C1D6 + W[15];
    D := HashRotL32(D, 30);
    W[0] := HashRotL32(W[13] xor W[8] xor W[2] xor W[0], 1);
    A := A + HashRotL32(B, 5) + (C xor D xor E) + $CA62C1D6 + W[0];
    C := HashRotL32(C, 30);
    W[1] := HashRotL32(W[14] xor W[9] xor W[3] xor W[1], 1);
    E := E + HashRotL32(A, 5) + (B xor C xor D) + $CA62C1D6 + W[1];
    B := HashRotL32(B, 30);
    W[2] := HashRotL32(W[15] xor W[10] xor W[4] xor W[2], 1);
    D := D + HashRotL32(E, 5) + (A xor B xor C) + $CA62C1D6 + W[2];
    A := HashRotL32(A, 30);
    W[3] := HashRotL32(W[0] xor W[11] xor W[5] xor W[3], 1);
    C := C + HashRotL32(D, 5) + (E xor A xor B) + $CA62C1D6 + W[3];
    E := HashRotL32(E, 30);
    W[4] := HashRotL32(W[1] xor W[12] xor W[6] xor W[4], 1);
    B := B + HashRotL32(C, 5) + (D xor E xor A) + $CA62C1D6 + W[4];
    D := HashRotL32(D, 30);
    W[5] := HashRotL32(W[2] xor W[13] xor W[7] xor W[5], 1);
    A := A + HashRotL32(B, 5) + (C xor D xor E) + $CA62C1D6 + W[5];
    C := HashRotL32(C, 30);
    W[6] := HashRotL32(W[3] xor W[14] xor W[8] xor W[6], 1);
    E := E + HashRotL32(A, 5) + (B xor C xor D) + $CA62C1D6 + W[6];
    B := HashRotL32(B, 30);
    W[7] := HashRotL32(W[4] xor W[15] xor W[9] xor W[7], 1);
    D := D + HashRotL32(E, 5) + (A xor B xor C) + $CA62C1D6 + W[7];
    A := HashRotL32(A, 30);
    W[8] := HashRotL32(W[5] xor W[0] xor W[10] xor W[8], 1);
    C := C + HashRotL32(D, 5) + (E xor A xor B) + $CA62C1D6 + W[8];
    E := HashRotL32(E, 30);
    W[9] := HashRotL32(W[6] xor W[1] xor W[11] xor W[9], 1);
    B := B + HashRotL32(C, 5) + (D xor E xor A) + $CA62C1D6 + W[9];
    D := HashRotL32(D, 30);
    W[10] := HashRotL32(W[7] xor W[2] xor W[12] xor W[10], 1);
    A := A + HashRotL32(B, 5) + (C xor D xor E) + $CA62C1D6 + W[10];
    C := HashRotL32(C, 30);
    W[11] := HashRotL32(W[8] xor W[3] xor W[13] xor W[11], 1);
    E := E + HashRotL32(A, 5) + (B xor C xor D) + $CA62C1D6 + W[11];
    B := HashRotL32(B, 30);
    W[12] := HashRotL32(W[9] xor W[4] xor W[14] xor W[12], 1);
    D := D + HashRotL32(E, 5) + (A xor B xor C) + $CA62C1D6 + W[12];
    A := HashRotL32(A, 30);
    W[13] := HashRotL32(W[10] xor W[5] xor W[15] xor W[13], 1);
    C := C + HashRotL32(D, 5) + (E xor A xor B) + $CA62C1D6 + W[13];
    E := HashRotL32(E, 30);
    W[14] := HashRotL32(W[11] xor W[6] xor W[0] xor W[14], 1);
    B := B + HashRotL32(C, 5) + (D xor E xor A) + $CA62C1D6 + W[14];
    D := HashRotL32(D, 30);
    W[15] := HashRotL32(W[12] xor W[7] xor W[1] xor W[15], 1);
    A := A + HashRotL32(B, 5) + (C xor D xor E) + $CA62C1D6 + W[15];
    C := HashRotL32(C, 30);
    LS[0] := LS[0] + A;
    LS[1] := LS[1] + B;
    LS[2] := LS[2] + C;
    LS[3] := LS[3] + D;
    LS[4] := LS[4] + E;
    Inc(LP, 64);
    Dec(ANumBlocks);
  end;
end;

{$IF Defined(CPUX64)}
const
  // pshufb 마스크 — 바이트 뒤집기와 워드 순서 뒤집기를 한 번에(sha1rnds4 는 워드를 거꾸로 읽는다).
  SHA1_SHANI_MASK: array[0..3] of UInt32 = ($0C0D0E0F, $08090A0B, $04050607, $00010203);
  SHA1_SHANI_K: array[0..15] of UInt32 = (
    $5A827999, $5A827999, $5A827999, $5A827999, $6ED9EBA1, $6ED9EBA1, $6ED9EBA1, $6ED9EBA1,
    $8F1BBCDC, $8F1BBCDC, $8F1BBCDC, $8F1BBCDC, $CA62C1D6, $CA62C1D6, $CA62C1D6, $CA62C1D6);
  // AVX2 커널용 — 라운드 상수를 128비트 레인에 채워 두 번씩, 끝에 바이트 뒤집기·벡터 뒤집기 마스크.
  SHA1_AVX2_K: array[0..43] of UInt32 = (
    $5A827999, $5A827999, $5A827999, $5A827999, $5A827999, $5A827999, $5A827999, $5A827999,
    $6ED9EBA1, $6ED9EBA1, $6ED9EBA1, $6ED9EBA1, $6ED9EBA1, $6ED9EBA1, $6ED9EBA1, $6ED9EBA1,
    $8F1BBCDC, $8F1BBCDC, $8F1BBCDC, $8F1BBCDC, $8F1BBCDC, $8F1BBCDC, $8F1BBCDC, $8F1BBCDC,
    $CA62C1D6, $CA62C1D6, $CA62C1D6, $CA62C1D6, $CA62C1D6, $CA62C1D6, $CA62C1D6, $CA62C1D6,
    $00010203, $04050607, $08090A0B, $0C0D0E0F, $00010203, $04050607, $08090A0B, $0C0D0E0F,
    $0C0D0E0F, $08090A0B, $04050607, $00010203);

procedure SHA1CompressShaNiKernel(AState, AData: Pointer; ANumBlocks: UInt32; AConstants, AMask: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.SHA1.ShaNi.x64.inc}
end;

procedure SHA1CompressAvx2Kernel(AState, AData: Pointer; ANumBlocks: UInt32; AConstants: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.SHA1.Avx2.x64.inc}
end;

// 주의: 커널은 블록 수를 32비트로 받는다 — 아주 큰 입력은 나눠 넘긴다.
procedure SHA1CompressShaNi(AState, AData: Pointer; ANumBlocks: NativeUInt);
begin
  while ANumBlocks > $1000000 do
  begin
    SHA1CompressShaNiKernel(AState, AData, $1000000, @SHA1_SHANI_K, @SHA1_SHANI_MASK);
    AData := PByte(AData) + UInt64($1000000) * 64;
    Dec(ANumBlocks, $1000000);
  end;

  SHA1CompressShaNiKernel(AState, AData, UInt32(ANumBlocks), @SHA1_SHANI_K, @SHA1_SHANI_MASK);
end;

procedure SHA1CompressAvx2(AState, AData: Pointer; ANumBlocks: NativeUInt);
begin
  while ANumBlocks > $1000000 do
  begin
    SHA1CompressAvx2Kernel(AState, AData, $1000000, @SHA1_AVX2_K);
    AData := PByte(AData) + UInt64($1000000) * 64;
    Dec(ANumBlocks, $1000000);
  end;

  SHA1CompressAvx2Kernel(AState, AData, UInt32(ANumBlocks), @SHA1_AVX2_K);
end;
{$IFEND}

procedure SelectSHA1;
begin
  GCompress := SHA1CompressScalar;
{$IF Defined(CPUX64)}
  if hcSHANI in HashCpuFeatures then
  begin
    GCompress := SHA1CompressShaNi;
  end
  else
  begin
    if hcAVX2 in HashCpuFeatures then
    begin
      GCompress := SHA1CompressAvx2;
    end;
  end;
{$IFEND}
end;

{ TSHA1 }

procedure TSHA1.Init;
begin
  FState[0] := $67452301;
  FState[1] := $EFCDAB89;
  FState[2] := $98BADCFE;
  FState[3] := $10325476;
  FState[4] := $C3D2E1F0;
  FBufLen := 0;
  FTotalLen := 0;
end;

procedure TSHA1.Update(const AData; ALen: NativeInt);
var
  LSrc: PByte;
  LNeed: NativeInt;
  LBlocks: NativeInt;
begin
  if ALen <= 0 then
  begin
    Exit;
  end;

  LSrc := @AData;
  Inc(FTotalLen, UInt64(ALen));
  if FBufLen > 0 then
  begin
    LNeed := 64 - FBufLen;
    if ALen < LNeed then
    begin
      Move(LSrc^, FBuffer[FBufLen], ALen);
      Inc(FBufLen, ALen);
      Exit;
    end;

    Move(LSrc^, FBuffer[FBufLen], LNeed);
    GCompress(@FState[0], @FBuffer[0], 1);
    Inc(LSrc, LNeed);
    Dec(ALen, LNeed);
    FBufLen := 0;
  end;

  LBlocks := ALen div 64;
  if LBlocks > 0 then
  begin
    GCompress(@FState[0], LSrc, LBlocks);
    Inc(LSrc, LBlocks * 64);
    Dec(ALen, LBlocks * 64);
  end;

  if ALen > 0 then
  begin
    Move(LSrc^, FBuffer[0], ALen);
    FBufLen := ALen;
  end;
end;

procedure TSHA1.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

function TSHA1.Final: TSHA1Digest;
var
  LBitLen: UInt64;
  LPad: array[0..71] of Byte;
  LPadLen: Integer;
  I: Integer;
begin
  LBitLen := FTotalLen * 8;
  FillChar(LPad, SizeOf(LPad), 0);
  LPad[0] := $80;
  if FBufLen < 56 then
  begin
    LPadLen := 56 - FBufLen;
  end
  else
  begin
    LPadLen := 120 - FBufLen;
  end;

  HashStoreBE64(@LPad[LPadLen], LBitLen);
  Update(LPad[0], LPadLen + 8);
  for I := 0 to 4 do
  begin
    HashStoreBE32(@Result[I * 4], FState[I]);
  end;

  HashWipe(Self, SizeOf(Self));
end;

class function TSHA1.Hash(const AData; ALen: NativeInt): TSHA1Digest;
var
  LCtx: TSHA1;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA1.HashBytes(const AData: TArray<Byte>): TSHA1Digest;
var
  LCtx: TSHA1;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

initialization
  HashRegisterSelector(SelectSHA1);

end.
