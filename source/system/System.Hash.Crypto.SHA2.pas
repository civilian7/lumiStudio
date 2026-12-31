/// <summary>
///   SHA-2 (FIPS 180-4): streaming calculators and one-shot functions for SHA-224, SHA-256, SHA-384, SHA-512,
///   SHA-512/224 and SHA-512/256.
/// </summary>
/// <remarks>
///   Cryptographic hashes. Picks the fastest path the CPU has: the SHA-256 family in the order SHA-NI → AVX2 →
///   unrolled Pascal, the SHA-512 family AVX2 → unrolled Pascal. Adapted from HlpSHA2_256Base, HlpSHA2_512Base,
///   HlpSHA2_256X86Backend, HlpSHA2_512X86Backend and their kernels of HashLib4Pascal (MIT,
///   source/system/LICENSE-HashLib4Pascal.txt).
/// </remarks>
unit System.Hash.Crypto.SHA2;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

type
  /// <summary>SHA-224 digest (28 bytes).</summary>
  TSHA224Digest = TDigest28;
  /// <summary>SHA-256 digest (32 bytes).</summary>
  TSHA256Digest = TDigest32;
  /// <summary>SHA-384 digest (48 bytes).</summary>
  TSHA384Digest = TDigest48;
  /// <summary>SHA-512 digest (64 bytes).</summary>
  TSHA512Digest = TDigest64;
  /// <summary>SHA-512/224 digest (28 bytes).</summary>
  TSHA512_224Digest = TDigest28;
  /// <summary>SHA-512/256 digest (32 bytes).</summary>
  TSHA512_256Digest = TDigest32;

  /// <summary>Internal state shared by SHA-224 and SHA-256. Not for direct use.</summary>
  TSHA256Core = record
  public
    State: array[0..7] of UInt32;
    Buffer: array[0..63] of Byte;
    BufLen: Integer;
    TotalLen: UInt64;
    /// <summary>Loads the initial values.</summary>
    procedure Init(const AIV: array of UInt32);
    /// <summary>Adds bytes.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Appends padding, produces the first ALen bytes and clears the state.</summary>
    procedure Finish(var ADigest; ALen: Integer);
  end;

  /// <summary>Internal state shared by SHA-384, SHA-512 and SHA-512/t. Not for direct use.</summary>
  TSHA512Core = record
  public
    State: array[0..7] of UInt64;
    Buffer: array[0..127] of Byte;
    BufLen: Integer;
    TotalLen: UInt64;
    /// <summary>Loads the initial values.</summary>
    procedure Init(const AIV: array of UInt64);
    /// <summary>Adds bytes.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Appends padding, produces the first ALen bytes and clears the state.</summary>
    procedure Finish(var ADigest; ALen: Integer);
  end;

  /// <summary>
  ///   Streaming SHA-224 calculator (value type). Init → Update (many) → Final. Assignment duplicates intermediate state.
  /// </summary>
  TSHA224 = record
  strict private
    FCore: TSHA256Core;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt); inline;
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding, produces the digest and clears the state. Init is needed before reuse.</summary>
    function Final: TSHA224Digest;
    /// <summary>SHA-224 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TSHA224Digest; static;
    /// <summary>SHA-224 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TSHA224Digest; static;
  end;

  /// <summary>
  ///   Streaming SHA-256 calculator (value type). Init → Update (many) → Final. Assignment duplicates intermediate state.
  /// </summary>
  TSHA256 = record
  strict private
    FCore: TSHA256Core;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt); inline;
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding, produces the digest and clears the state. Init is needed before reuse.</summary>
    function Final: TSHA256Digest;
    /// <summary>SHA-256 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TSHA256Digest; static;
    /// <summary>SHA-256 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TSHA256Digest; static;
  end;

  /// <summary>
  ///   Streaming SHA-384 calculator (value type). Init → Update (many) → Final. Assignment duplicates intermediate state.
  /// </summary>
  TSHA384 = record
  strict private
    FCore: TSHA512Core;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt); inline;
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding, produces the digest and clears the state. Init is needed before reuse.</summary>
    function Final: TSHA384Digest;
    /// <summary>SHA-384 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TSHA384Digest; static;
    /// <summary>SHA-384 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TSHA384Digest; static;
  end;

  /// <summary>
  ///   Streaming SHA-512 calculator (value type). Init → Update (many) → Final. Assignment duplicates intermediate state.
  /// </summary>
  TSHA512 = record
  strict private
    FCore: TSHA512Core;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt); inline;
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding, produces the digest and clears the state. Init is needed before reuse.</summary>
    function Final: TSHA512Digest;
    /// <summary>SHA-512 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TSHA512Digest; static;
    /// <summary>SHA-512 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TSHA512Digest; static;
  end;

  /// <summary>
  ///   Streaming SHA-512/224 calculator (value type). Init → Update (many) → Final. Assignment duplicates intermediate
  ///   state.
  /// </summary>
  TSHA512_224 = record
  strict private
    FCore: TSHA512Core;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt); inline;
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding, produces the digest and clears the state. Init is needed before reuse.</summary>
    function Final: TSHA512_224Digest;
    /// <summary>SHA-512/224 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TSHA512_224Digest; static;
    /// <summary>SHA-512/224 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TSHA512_224Digest; static;
  end;

  /// <summary>
  ///   Streaming SHA-512/256 calculator (value type). Init → Update (many) → Final. Assignment duplicates intermediate
  ///   state.
  /// </summary>
  TSHA512_256 = record
  strict private
    FCore: TSHA512Core;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt); inline;
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding, produces the digest and clears the state. Init is needed before reuse.</summary>
    function Final: TSHA512_256Digest;
    /// <summary>SHA-512/256 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TSHA512_256Digest; static;
    /// <summary>SHA-512/256 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TSHA512_256Digest; static;
  end;

implementation

type
  TSHA2CompressProc = procedure(AState, AData: Pointer; ANumBlocks: NativeUInt);

var
  GCompress256: TSHA2CompressProc;
  GCompress512: TSHA2CompressProc;

const
  IV224: array[0..7] of UInt32 = ($C1059ED8, $367CD507, $3070DD17, $F70E5939, $FFC00B31, $68581511, $64F98FA7, $BEFA4FA4);
  IV256: array[0..7] of UInt32 = ($6A09E667, $BB67AE85, $3C6EF372, $A54FF53A, $510E527F, $9B05688C, $1F83D9AB, $5BE0CD19);
  IV384: array[0..7] of UInt64 = (
    UInt64($CBBB9D5DC1059ED8), UInt64($629A292A367CD507), UInt64($9159015A3070DD17), UInt64($152FECD8F70E5939),
    UInt64($67332667FFC00B31), UInt64($8EB44A8768581511), UInt64($DB0C2E0D64F98FA7), UInt64($47B5481DBEFA4FA4));
  IV512: array[0..7] of UInt64 = (
    UInt64($6A09E667F3BCC908), UInt64($BB67AE8584CAA73B), UInt64($3C6EF372FE94F82B), UInt64($A54FF53A5F1D36F1),
    UInt64($510E527FADE682D1), UInt64($9B05688C2B3E6C1F), UInt64($1F83D9ABFB41BD6B), UInt64($5BE0CD19137E2179));
  IV512_224: array[0..7] of UInt64 = (
    UInt64($8C3D37C819544DA2), UInt64($73E1996689DCD4D6), UInt64($1DFAB7AE32FF9C82), UInt64($679DD514582F9FCF),
    UInt64($0F6D2B697BD44DA8), UInt64($77E36F7304C48942), UInt64($3F9D85A86A1D36C8), UInt64($1112E6AD91D692A1));
  IV512_256: array[0..7] of UInt64 = (
    UInt64($22312194FC2BF72C), UInt64($9F555FA3C84C64C2), UInt64($2393B86B6F53B151), UInt64($963877195940EABD),
    UInt64($96283EE2A88EFFE3), UInt64($BE5E1E2553863992), UInt64($2B0199FC2C85B8AA), UInt64($0EB72DDC81C52CA2));

  K512: array[0..79] of UInt64 = (
    UInt64($428A2F98D728AE22), UInt64($7137449123EF65CD),
    UInt64($B5C0FBCFEC4D3B2F), UInt64($E9B5DBA58189DBBC),
    UInt64($3956C25BF348B538), UInt64($59F111F1B605D019),
    UInt64($923F82A4AF194F9B), UInt64($AB1C5ED5DA6D8118),
    UInt64($D807AA98A3030242), UInt64($12835B0145706FBE),
    UInt64($243185BE4EE4B28C), UInt64($550C7DC3D5FFB4E2),
    UInt64($72BE5D74F27B896F), UInt64($80DEB1FE3B1696B1),
    UInt64($9BDC06A725C71235), UInt64($C19BF174CF692694),
    UInt64($E49B69C19EF14AD2), UInt64($EFBE4786384F25E3),
    UInt64($0FC19DC68B8CD5B5), UInt64($240CA1CC77AC9C65),
    UInt64($2DE92C6F592B0275), UInt64($4A7484AA6EA6E483),
    UInt64($5CB0A9DCBD41FBD4), UInt64($76F988DA831153B5),
    UInt64($983E5152EE66DFAB), UInt64($A831C66D2DB43210),
    UInt64($B00327C898FB213F), UInt64($BF597FC7BEEF0EE4),
    UInt64($C6E00BF33DA88FC2), UInt64($D5A79147930AA725),
    UInt64($06CA6351E003826F), UInt64($142929670A0E6E70),
    UInt64($27B70A8546D22FFC), UInt64($2E1B21385C26C926),
    UInt64($4D2C6DFC5AC42AED), UInt64($53380D139D95B3DF),
    UInt64($650A73548BAF63DE), UInt64($766A0ABB3C77B2A8),
    UInt64($81C2C92E47EDAEE6), UInt64($92722C851482353B),
    UInt64($A2BFE8A14CF10364), UInt64($A81A664BBC423001),
    UInt64($C24B8B70D0F89791), UInt64($C76C51A30654BE30),
    UInt64($D192E819D6EF5218), UInt64($D69906245565A910),
    UInt64($F40E35855771202A), UInt64($106AA07032BBD1B8),
    UInt64($19A4C116B8D2D0C8), UInt64($1E376C085141AB53),
    UInt64($2748774CDF8EEB99), UInt64($34B0BCB5E19B48A8),
    UInt64($391C0CB3C5C95A63), UInt64($4ED8AA4AE3418ACB),
    UInt64($5B9CCA4F7763E373), UInt64($682E6FF3D6B2B8A3),
    UInt64($748F82EE5DEFB2FC), UInt64($78A5636F43172F60),
    UInt64($84C87814A1F0AB72), UInt64($8CC702081A6439EC),
    UInt64($90BEFFFA23631E28), UInt64($A4506CEBDE82BDE9),
    UInt64($BEF9A3F7B2C67915), UInt64($C67178F2E372532B),
    UInt64($CA273ECEEA26619C), UInt64($D186B8C721C0C207),
    UInt64($EADA7DD6CDE0EB1E), UInt64($F57D4F7FEE6ED178),
    UInt64($06F067AA72176FBA), UInt64($0A637DC5A2C898A6),
    UInt64($113F9804BEF90DAE), UInt64($1B710B35131C471B),
    UInt64($28DB77F523047D84), UInt64($32CAAB7B40C72493),
    UInt64($3C9EBE0A15C9BEBC), UInt64($431D67C49C100D4C),
    UInt64($4CC5D4BECB3E42B6), UInt64($597F299CFC657E2A),
    UInt64($5FCB6FAB3AD6FAEC), UInt64($6C44198C4A475817));

// 64바이트 블록 ANumBlocks 개로 SHA-256 상태를 갱신한다. 64라운드를 펼쳐 두고 변수 이름을 돌려 쓰므로 라운드마다 레지스터를 옮기지 않는다.
procedure SHA256CompressScalar(AState, AData: Pointer; ANumBlocks: NativeUInt);
var
  LS: PUInt32;
  LP: PByte;
  W: array[0..15] of UInt32;
  A, B, C, D, E, F, G, H, T: UInt32;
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
    F := LS[5];
    G := LS[6];
    H := LS[7];
    T := H + (HashRotR32(E, 6) xor HashRotR32(E, 11) xor HashRotR32(E, 25)) + (G xor (E and (F xor G))) + $428A2F98 + W[0];
    D := D + T;
    H := T + (HashRotR32(A, 2) xor HashRotR32(A, 13) xor HashRotR32(A, 22)) + ((A and B) or (C and (A or B)));
    T := G + (HashRotR32(D, 6) xor HashRotR32(D, 11) xor HashRotR32(D, 25)) + (F xor (D and (E xor F))) + $71374491 + W[1];
    C := C + T;
    G := T + (HashRotR32(H, 2) xor HashRotR32(H, 13) xor HashRotR32(H, 22)) + ((H and A) or (B and (H or A)));
    T := F + (HashRotR32(C, 6) xor HashRotR32(C, 11) xor HashRotR32(C, 25)) + (E xor (C and (D xor E))) + $B5C0FBCF + W[2];
    B := B + T;
    F := T + (HashRotR32(G, 2) xor HashRotR32(G, 13) xor HashRotR32(G, 22)) + ((G and H) or (A and (G or H)));
    T := E + (HashRotR32(B, 6) xor HashRotR32(B, 11) xor HashRotR32(B, 25)) + (D xor (B and (C xor D))) + $E9B5DBA5 + W[3];
    A := A + T;
    E := T + (HashRotR32(F, 2) xor HashRotR32(F, 13) xor HashRotR32(F, 22)) + ((F and G) or (H and (F or G)));
    T := D + (HashRotR32(A, 6) xor HashRotR32(A, 11) xor HashRotR32(A, 25)) + (C xor (A and (B xor C))) + $3956C25B + W[4];
    H := H + T;
    D := T + (HashRotR32(E, 2) xor HashRotR32(E, 13) xor HashRotR32(E, 22)) + ((E and F) or (G and (E or F)));
    T := C + (HashRotR32(H, 6) xor HashRotR32(H, 11) xor HashRotR32(H, 25)) + (B xor (H and (A xor B))) + $59F111F1 + W[5];
    G := G + T;
    C := T + (HashRotR32(D, 2) xor HashRotR32(D, 13) xor HashRotR32(D, 22)) + ((D and E) or (F and (D or E)));
    T := B + (HashRotR32(G, 6) xor HashRotR32(G, 11) xor HashRotR32(G, 25)) + (A xor (G and (H xor A))) + $923F82A4 + W[6];
    F := F + T;
    B := T + (HashRotR32(C, 2) xor HashRotR32(C, 13) xor HashRotR32(C, 22)) + ((C and D) or (E and (C or D)));
    T := A + (HashRotR32(F, 6) xor HashRotR32(F, 11) xor HashRotR32(F, 25)) + (H xor (F and (G xor H))) + $AB1C5ED5 + W[7];
    E := E + T;
    A := T + (HashRotR32(B, 2) xor HashRotR32(B, 13) xor HashRotR32(B, 22)) + ((B and C) or (D and (B or C)));
    T := H + (HashRotR32(E, 6) xor HashRotR32(E, 11) xor HashRotR32(E, 25)) + (G xor (E and (F xor G))) + $D807AA98 + W[8];
    D := D + T;
    H := T + (HashRotR32(A, 2) xor HashRotR32(A, 13) xor HashRotR32(A, 22)) + ((A and B) or (C and (A or B)));
    T := G + (HashRotR32(D, 6) xor HashRotR32(D, 11) xor HashRotR32(D, 25)) + (F xor (D and (E xor F))) + $12835B01 + W[9];
    C := C + T;
    G := T + (HashRotR32(H, 2) xor HashRotR32(H, 13) xor HashRotR32(H, 22)) + ((H and A) or (B and (H or A)));
    T := F + (HashRotR32(C, 6) xor HashRotR32(C, 11) xor HashRotR32(C, 25)) + (E xor (C and (D xor E))) + $243185BE + W[10];
    B := B + T;
    F := T + (HashRotR32(G, 2) xor HashRotR32(G, 13) xor HashRotR32(G, 22)) + ((G and H) or (A and (G or H)));
    T := E + (HashRotR32(B, 6) xor HashRotR32(B, 11) xor HashRotR32(B, 25)) + (D xor (B and (C xor D))) + $550C7DC3 + W[11];
    A := A + T;
    E := T + (HashRotR32(F, 2) xor HashRotR32(F, 13) xor HashRotR32(F, 22)) + ((F and G) or (H and (F or G)));
    T := D + (HashRotR32(A, 6) xor HashRotR32(A, 11) xor HashRotR32(A, 25)) + (C xor (A and (B xor C))) + $72BE5D74 + W[12];
    H := H + T;
    D := T + (HashRotR32(E, 2) xor HashRotR32(E, 13) xor HashRotR32(E, 22)) + ((E and F) or (G and (E or F)));
    T := C + (HashRotR32(H, 6) xor HashRotR32(H, 11) xor HashRotR32(H, 25)) + (B xor (H and (A xor B))) + $80DEB1FE + W[13];
    G := G + T;
    C := T + (HashRotR32(D, 2) xor HashRotR32(D, 13) xor HashRotR32(D, 22)) + ((D and E) or (F and (D or E)));
    T := B + (HashRotR32(G, 6) xor HashRotR32(G, 11) xor HashRotR32(G, 25)) + (A xor (G and (H xor A))) + $9BDC06A7 + W[14];
    F := F + T;
    B := T + (HashRotR32(C, 2) xor HashRotR32(C, 13) xor HashRotR32(C, 22)) + ((C and D) or (E and (C or D)));
    T := A + (HashRotR32(F, 6) xor HashRotR32(F, 11) xor HashRotR32(F, 25)) + (H xor (F and (G xor H))) + $C19BF174 + W[15];
    E := E + T;
    A := T + (HashRotR32(B, 2) xor HashRotR32(B, 13) xor HashRotR32(B, 22)) + ((B and C) or (D and (B or C)));
    W[0] := W[0] + (HashRotR32(W[14], 17) xor HashRotR32(W[14], 19) xor (W[14] shr 10)) + W[9] + (HashRotR32(W[1], 7) xor HashRotR32(W[1], 18) xor (W[1] shr 3));
    T := H + (HashRotR32(E, 6) xor HashRotR32(E, 11) xor HashRotR32(E, 25)) + (G xor (E and (F xor G))) + $E49B69C1 + W[0];
    D := D + T;
    H := T + (HashRotR32(A, 2) xor HashRotR32(A, 13) xor HashRotR32(A, 22)) + ((A and B) or (C and (A or B)));
    W[1] := W[1] + (HashRotR32(W[15], 17) xor HashRotR32(W[15], 19) xor (W[15] shr 10)) + W[10] + (HashRotR32(W[2], 7) xor HashRotR32(W[2], 18) xor (W[2] shr 3));
    T := G + (HashRotR32(D, 6) xor HashRotR32(D, 11) xor HashRotR32(D, 25)) + (F xor (D and (E xor F))) + $EFBE4786 + W[1];
    C := C + T;
    G := T + (HashRotR32(H, 2) xor HashRotR32(H, 13) xor HashRotR32(H, 22)) + ((H and A) or (B and (H or A)));
    W[2] := W[2] + (HashRotR32(W[0], 17) xor HashRotR32(W[0], 19) xor (W[0] shr 10)) + W[11] + (HashRotR32(W[3], 7) xor HashRotR32(W[3], 18) xor (W[3] shr 3));
    T := F + (HashRotR32(C, 6) xor HashRotR32(C, 11) xor HashRotR32(C, 25)) + (E xor (C and (D xor E))) + $0FC19DC6 + W[2];
    B := B + T;
    F := T + (HashRotR32(G, 2) xor HashRotR32(G, 13) xor HashRotR32(G, 22)) + ((G and H) or (A and (G or H)));
    W[3] := W[3] + (HashRotR32(W[1], 17) xor HashRotR32(W[1], 19) xor (W[1] shr 10)) + W[12] + (HashRotR32(W[4], 7) xor HashRotR32(W[4], 18) xor (W[4] shr 3));
    T := E + (HashRotR32(B, 6) xor HashRotR32(B, 11) xor HashRotR32(B, 25)) + (D xor (B and (C xor D))) + $240CA1CC + W[3];
    A := A + T;
    E := T + (HashRotR32(F, 2) xor HashRotR32(F, 13) xor HashRotR32(F, 22)) + ((F and G) or (H and (F or G)));
    W[4] := W[4] + (HashRotR32(W[2], 17) xor HashRotR32(W[2], 19) xor (W[2] shr 10)) + W[13] + (HashRotR32(W[5], 7) xor HashRotR32(W[5], 18) xor (W[5] shr 3));
    T := D + (HashRotR32(A, 6) xor HashRotR32(A, 11) xor HashRotR32(A, 25)) + (C xor (A and (B xor C))) + $2DE92C6F + W[4];
    H := H + T;
    D := T + (HashRotR32(E, 2) xor HashRotR32(E, 13) xor HashRotR32(E, 22)) + ((E and F) or (G and (E or F)));
    W[5] := W[5] + (HashRotR32(W[3], 17) xor HashRotR32(W[3], 19) xor (W[3] shr 10)) + W[14] + (HashRotR32(W[6], 7) xor HashRotR32(W[6], 18) xor (W[6] shr 3));
    T := C + (HashRotR32(H, 6) xor HashRotR32(H, 11) xor HashRotR32(H, 25)) + (B xor (H and (A xor B))) + $4A7484AA + W[5];
    G := G + T;
    C := T + (HashRotR32(D, 2) xor HashRotR32(D, 13) xor HashRotR32(D, 22)) + ((D and E) or (F and (D or E)));
    W[6] := W[6] + (HashRotR32(W[4], 17) xor HashRotR32(W[4], 19) xor (W[4] shr 10)) + W[15] + (HashRotR32(W[7], 7) xor HashRotR32(W[7], 18) xor (W[7] shr 3));
    T := B + (HashRotR32(G, 6) xor HashRotR32(G, 11) xor HashRotR32(G, 25)) + (A xor (G and (H xor A))) + $5CB0A9DC + W[6];
    F := F + T;
    B := T + (HashRotR32(C, 2) xor HashRotR32(C, 13) xor HashRotR32(C, 22)) + ((C and D) or (E and (C or D)));
    W[7] := W[7] + (HashRotR32(W[5], 17) xor HashRotR32(W[5], 19) xor (W[5] shr 10)) + W[0] + (HashRotR32(W[8], 7) xor HashRotR32(W[8], 18) xor (W[8] shr 3));
    T := A + (HashRotR32(F, 6) xor HashRotR32(F, 11) xor HashRotR32(F, 25)) + (H xor (F and (G xor H))) + $76F988DA + W[7];
    E := E + T;
    A := T + (HashRotR32(B, 2) xor HashRotR32(B, 13) xor HashRotR32(B, 22)) + ((B and C) or (D and (B or C)));
    W[8] := W[8] + (HashRotR32(W[6], 17) xor HashRotR32(W[6], 19) xor (W[6] shr 10)) + W[1] + (HashRotR32(W[9], 7) xor HashRotR32(W[9], 18) xor (W[9] shr 3));
    T := H + (HashRotR32(E, 6) xor HashRotR32(E, 11) xor HashRotR32(E, 25)) + (G xor (E and (F xor G))) + $983E5152 + W[8];
    D := D + T;
    H := T + (HashRotR32(A, 2) xor HashRotR32(A, 13) xor HashRotR32(A, 22)) + ((A and B) or (C and (A or B)));
    W[9] := W[9] + (HashRotR32(W[7], 17) xor HashRotR32(W[7], 19) xor (W[7] shr 10)) + W[2] + (HashRotR32(W[10], 7) xor HashRotR32(W[10], 18) xor (W[10] shr 3));
    T := G + (HashRotR32(D, 6) xor HashRotR32(D, 11) xor HashRotR32(D, 25)) + (F xor (D and (E xor F))) + $A831C66D + W[9];
    C := C + T;
    G := T + (HashRotR32(H, 2) xor HashRotR32(H, 13) xor HashRotR32(H, 22)) + ((H and A) or (B and (H or A)));
    W[10] := W[10] + (HashRotR32(W[8], 17) xor HashRotR32(W[8], 19) xor (W[8] shr 10)) + W[3] + (HashRotR32(W[11], 7) xor HashRotR32(W[11], 18) xor (W[11] shr 3));
    T := F + (HashRotR32(C, 6) xor HashRotR32(C, 11) xor HashRotR32(C, 25)) + (E xor (C and (D xor E))) + $B00327C8 + W[10];
    B := B + T;
    F := T + (HashRotR32(G, 2) xor HashRotR32(G, 13) xor HashRotR32(G, 22)) + ((G and H) or (A and (G or H)));
    W[11] := W[11] + (HashRotR32(W[9], 17) xor HashRotR32(W[9], 19) xor (W[9] shr 10)) + W[4] + (HashRotR32(W[12], 7) xor HashRotR32(W[12], 18) xor (W[12] shr 3));
    T := E + (HashRotR32(B, 6) xor HashRotR32(B, 11) xor HashRotR32(B, 25)) + (D xor (B and (C xor D))) + $BF597FC7 + W[11];
    A := A + T;
    E := T + (HashRotR32(F, 2) xor HashRotR32(F, 13) xor HashRotR32(F, 22)) + ((F and G) or (H and (F or G)));
    W[12] := W[12] + (HashRotR32(W[10], 17) xor HashRotR32(W[10], 19) xor (W[10] shr 10)) + W[5] + (HashRotR32(W[13], 7) xor HashRotR32(W[13], 18) xor (W[13] shr 3));
    T := D + (HashRotR32(A, 6) xor HashRotR32(A, 11) xor HashRotR32(A, 25)) + (C xor (A and (B xor C))) + $C6E00BF3 + W[12];
    H := H + T;
    D := T + (HashRotR32(E, 2) xor HashRotR32(E, 13) xor HashRotR32(E, 22)) + ((E and F) or (G and (E or F)));
    W[13] := W[13] + (HashRotR32(W[11], 17) xor HashRotR32(W[11], 19) xor (W[11] shr 10)) + W[6] + (HashRotR32(W[14], 7) xor HashRotR32(W[14], 18) xor (W[14] shr 3));
    T := C + (HashRotR32(H, 6) xor HashRotR32(H, 11) xor HashRotR32(H, 25)) + (B xor (H and (A xor B))) + $D5A79147 + W[13];
    G := G + T;
    C := T + (HashRotR32(D, 2) xor HashRotR32(D, 13) xor HashRotR32(D, 22)) + ((D and E) or (F and (D or E)));
    W[14] := W[14] + (HashRotR32(W[12], 17) xor HashRotR32(W[12], 19) xor (W[12] shr 10)) + W[7] + (HashRotR32(W[15], 7) xor HashRotR32(W[15], 18) xor (W[15] shr 3));
    T := B + (HashRotR32(G, 6) xor HashRotR32(G, 11) xor HashRotR32(G, 25)) + (A xor (G and (H xor A))) + $06CA6351 + W[14];
    F := F + T;
    B := T + (HashRotR32(C, 2) xor HashRotR32(C, 13) xor HashRotR32(C, 22)) + ((C and D) or (E and (C or D)));
    W[15] := W[15] + (HashRotR32(W[13], 17) xor HashRotR32(W[13], 19) xor (W[13] shr 10)) + W[8] + (HashRotR32(W[0], 7) xor HashRotR32(W[0], 18) xor (W[0] shr 3));
    T := A + (HashRotR32(F, 6) xor HashRotR32(F, 11) xor HashRotR32(F, 25)) + (H xor (F and (G xor H))) + $14292967 + W[15];
    E := E + T;
    A := T + (HashRotR32(B, 2) xor HashRotR32(B, 13) xor HashRotR32(B, 22)) + ((B and C) or (D and (B or C)));
    W[0] := W[0] + (HashRotR32(W[14], 17) xor HashRotR32(W[14], 19) xor (W[14] shr 10)) + W[9] + (HashRotR32(W[1], 7) xor HashRotR32(W[1], 18) xor (W[1] shr 3));
    T := H + (HashRotR32(E, 6) xor HashRotR32(E, 11) xor HashRotR32(E, 25)) + (G xor (E and (F xor G))) + $27B70A85 + W[0];
    D := D + T;
    H := T + (HashRotR32(A, 2) xor HashRotR32(A, 13) xor HashRotR32(A, 22)) + ((A and B) or (C and (A or B)));
    W[1] := W[1] + (HashRotR32(W[15], 17) xor HashRotR32(W[15], 19) xor (W[15] shr 10)) + W[10] + (HashRotR32(W[2], 7) xor HashRotR32(W[2], 18) xor (W[2] shr 3));
    T := G + (HashRotR32(D, 6) xor HashRotR32(D, 11) xor HashRotR32(D, 25)) + (F xor (D and (E xor F))) + $2E1B2138 + W[1];
    C := C + T;
    G := T + (HashRotR32(H, 2) xor HashRotR32(H, 13) xor HashRotR32(H, 22)) + ((H and A) or (B and (H or A)));
    W[2] := W[2] + (HashRotR32(W[0], 17) xor HashRotR32(W[0], 19) xor (W[0] shr 10)) + W[11] + (HashRotR32(W[3], 7) xor HashRotR32(W[3], 18) xor (W[3] shr 3));
    T := F + (HashRotR32(C, 6) xor HashRotR32(C, 11) xor HashRotR32(C, 25)) + (E xor (C and (D xor E))) + $4D2C6DFC + W[2];
    B := B + T;
    F := T + (HashRotR32(G, 2) xor HashRotR32(G, 13) xor HashRotR32(G, 22)) + ((G and H) or (A and (G or H)));
    W[3] := W[3] + (HashRotR32(W[1], 17) xor HashRotR32(W[1], 19) xor (W[1] shr 10)) + W[12] + (HashRotR32(W[4], 7) xor HashRotR32(W[4], 18) xor (W[4] shr 3));
    T := E + (HashRotR32(B, 6) xor HashRotR32(B, 11) xor HashRotR32(B, 25)) + (D xor (B and (C xor D))) + $53380D13 + W[3];
    A := A + T;
    E := T + (HashRotR32(F, 2) xor HashRotR32(F, 13) xor HashRotR32(F, 22)) + ((F and G) or (H and (F or G)));
    W[4] := W[4] + (HashRotR32(W[2], 17) xor HashRotR32(W[2], 19) xor (W[2] shr 10)) + W[13] + (HashRotR32(W[5], 7) xor HashRotR32(W[5], 18) xor (W[5] shr 3));
    T := D + (HashRotR32(A, 6) xor HashRotR32(A, 11) xor HashRotR32(A, 25)) + (C xor (A and (B xor C))) + $650A7354 + W[4];
    H := H + T;
    D := T + (HashRotR32(E, 2) xor HashRotR32(E, 13) xor HashRotR32(E, 22)) + ((E and F) or (G and (E or F)));
    W[5] := W[5] + (HashRotR32(W[3], 17) xor HashRotR32(W[3], 19) xor (W[3] shr 10)) + W[14] + (HashRotR32(W[6], 7) xor HashRotR32(W[6], 18) xor (W[6] shr 3));
    T := C + (HashRotR32(H, 6) xor HashRotR32(H, 11) xor HashRotR32(H, 25)) + (B xor (H and (A xor B))) + $766A0ABB + W[5];
    G := G + T;
    C := T + (HashRotR32(D, 2) xor HashRotR32(D, 13) xor HashRotR32(D, 22)) + ((D and E) or (F and (D or E)));
    W[6] := W[6] + (HashRotR32(W[4], 17) xor HashRotR32(W[4], 19) xor (W[4] shr 10)) + W[15] + (HashRotR32(W[7], 7) xor HashRotR32(W[7], 18) xor (W[7] shr 3));
    T := B + (HashRotR32(G, 6) xor HashRotR32(G, 11) xor HashRotR32(G, 25)) + (A xor (G and (H xor A))) + $81C2C92E + W[6];
    F := F + T;
    B := T + (HashRotR32(C, 2) xor HashRotR32(C, 13) xor HashRotR32(C, 22)) + ((C and D) or (E and (C or D)));
    W[7] := W[7] + (HashRotR32(W[5], 17) xor HashRotR32(W[5], 19) xor (W[5] shr 10)) + W[0] + (HashRotR32(W[8], 7) xor HashRotR32(W[8], 18) xor (W[8] shr 3));
    T := A + (HashRotR32(F, 6) xor HashRotR32(F, 11) xor HashRotR32(F, 25)) + (H xor (F and (G xor H))) + $92722C85 + W[7];
    E := E + T;
    A := T + (HashRotR32(B, 2) xor HashRotR32(B, 13) xor HashRotR32(B, 22)) + ((B and C) or (D and (B or C)));
    W[8] := W[8] + (HashRotR32(W[6], 17) xor HashRotR32(W[6], 19) xor (W[6] shr 10)) + W[1] + (HashRotR32(W[9], 7) xor HashRotR32(W[9], 18) xor (W[9] shr 3));
    T := H + (HashRotR32(E, 6) xor HashRotR32(E, 11) xor HashRotR32(E, 25)) + (G xor (E and (F xor G))) + $A2BFE8A1 + W[8];
    D := D + T;
    H := T + (HashRotR32(A, 2) xor HashRotR32(A, 13) xor HashRotR32(A, 22)) + ((A and B) or (C and (A or B)));
    W[9] := W[9] + (HashRotR32(W[7], 17) xor HashRotR32(W[7], 19) xor (W[7] shr 10)) + W[2] + (HashRotR32(W[10], 7) xor HashRotR32(W[10], 18) xor (W[10] shr 3));
    T := G + (HashRotR32(D, 6) xor HashRotR32(D, 11) xor HashRotR32(D, 25)) + (F xor (D and (E xor F))) + $A81A664B + W[9];
    C := C + T;
    G := T + (HashRotR32(H, 2) xor HashRotR32(H, 13) xor HashRotR32(H, 22)) + ((H and A) or (B and (H or A)));
    W[10] := W[10] + (HashRotR32(W[8], 17) xor HashRotR32(W[8], 19) xor (W[8] shr 10)) + W[3] + (HashRotR32(W[11], 7) xor HashRotR32(W[11], 18) xor (W[11] shr 3));
    T := F + (HashRotR32(C, 6) xor HashRotR32(C, 11) xor HashRotR32(C, 25)) + (E xor (C and (D xor E))) + $C24B8B70 + W[10];
    B := B + T;
    F := T + (HashRotR32(G, 2) xor HashRotR32(G, 13) xor HashRotR32(G, 22)) + ((G and H) or (A and (G or H)));
    W[11] := W[11] + (HashRotR32(W[9], 17) xor HashRotR32(W[9], 19) xor (W[9] shr 10)) + W[4] + (HashRotR32(W[12], 7) xor HashRotR32(W[12], 18) xor (W[12] shr 3));
    T := E + (HashRotR32(B, 6) xor HashRotR32(B, 11) xor HashRotR32(B, 25)) + (D xor (B and (C xor D))) + $C76C51A3 + W[11];
    A := A + T;
    E := T + (HashRotR32(F, 2) xor HashRotR32(F, 13) xor HashRotR32(F, 22)) + ((F and G) or (H and (F or G)));
    W[12] := W[12] + (HashRotR32(W[10], 17) xor HashRotR32(W[10], 19) xor (W[10] shr 10)) + W[5] + (HashRotR32(W[13], 7) xor HashRotR32(W[13], 18) xor (W[13] shr 3));
    T := D + (HashRotR32(A, 6) xor HashRotR32(A, 11) xor HashRotR32(A, 25)) + (C xor (A and (B xor C))) + $D192E819 + W[12];
    H := H + T;
    D := T + (HashRotR32(E, 2) xor HashRotR32(E, 13) xor HashRotR32(E, 22)) + ((E and F) or (G and (E or F)));
    W[13] := W[13] + (HashRotR32(W[11], 17) xor HashRotR32(W[11], 19) xor (W[11] shr 10)) + W[6] + (HashRotR32(W[14], 7) xor HashRotR32(W[14], 18) xor (W[14] shr 3));
    T := C + (HashRotR32(H, 6) xor HashRotR32(H, 11) xor HashRotR32(H, 25)) + (B xor (H and (A xor B))) + $D6990624 + W[13];
    G := G + T;
    C := T + (HashRotR32(D, 2) xor HashRotR32(D, 13) xor HashRotR32(D, 22)) + ((D and E) or (F and (D or E)));
    W[14] := W[14] + (HashRotR32(W[12], 17) xor HashRotR32(W[12], 19) xor (W[12] shr 10)) + W[7] + (HashRotR32(W[15], 7) xor HashRotR32(W[15], 18) xor (W[15] shr 3));
    T := B + (HashRotR32(G, 6) xor HashRotR32(G, 11) xor HashRotR32(G, 25)) + (A xor (G and (H xor A))) + $F40E3585 + W[14];
    F := F + T;
    B := T + (HashRotR32(C, 2) xor HashRotR32(C, 13) xor HashRotR32(C, 22)) + ((C and D) or (E and (C or D)));
    W[15] := W[15] + (HashRotR32(W[13], 17) xor HashRotR32(W[13], 19) xor (W[13] shr 10)) + W[8] + (HashRotR32(W[0], 7) xor HashRotR32(W[0], 18) xor (W[0] shr 3));
    T := A + (HashRotR32(F, 6) xor HashRotR32(F, 11) xor HashRotR32(F, 25)) + (H xor (F and (G xor H))) + $106AA070 + W[15];
    E := E + T;
    A := T + (HashRotR32(B, 2) xor HashRotR32(B, 13) xor HashRotR32(B, 22)) + ((B and C) or (D and (B or C)));
    W[0] := W[0] + (HashRotR32(W[14], 17) xor HashRotR32(W[14], 19) xor (W[14] shr 10)) + W[9] + (HashRotR32(W[1], 7) xor HashRotR32(W[1], 18) xor (W[1] shr 3));
    T := H + (HashRotR32(E, 6) xor HashRotR32(E, 11) xor HashRotR32(E, 25)) + (G xor (E and (F xor G))) + $19A4C116 + W[0];
    D := D + T;
    H := T + (HashRotR32(A, 2) xor HashRotR32(A, 13) xor HashRotR32(A, 22)) + ((A and B) or (C and (A or B)));
    W[1] := W[1] + (HashRotR32(W[15], 17) xor HashRotR32(W[15], 19) xor (W[15] shr 10)) + W[10] + (HashRotR32(W[2], 7) xor HashRotR32(W[2], 18) xor (W[2] shr 3));
    T := G + (HashRotR32(D, 6) xor HashRotR32(D, 11) xor HashRotR32(D, 25)) + (F xor (D and (E xor F))) + $1E376C08 + W[1];
    C := C + T;
    G := T + (HashRotR32(H, 2) xor HashRotR32(H, 13) xor HashRotR32(H, 22)) + ((H and A) or (B and (H or A)));
    W[2] := W[2] + (HashRotR32(W[0], 17) xor HashRotR32(W[0], 19) xor (W[0] shr 10)) + W[11] + (HashRotR32(W[3], 7) xor HashRotR32(W[3], 18) xor (W[3] shr 3));
    T := F + (HashRotR32(C, 6) xor HashRotR32(C, 11) xor HashRotR32(C, 25)) + (E xor (C and (D xor E))) + $2748774C + W[2];
    B := B + T;
    F := T + (HashRotR32(G, 2) xor HashRotR32(G, 13) xor HashRotR32(G, 22)) + ((G and H) or (A and (G or H)));
    W[3] := W[3] + (HashRotR32(W[1], 17) xor HashRotR32(W[1], 19) xor (W[1] shr 10)) + W[12] + (HashRotR32(W[4], 7) xor HashRotR32(W[4], 18) xor (W[4] shr 3));
    T := E + (HashRotR32(B, 6) xor HashRotR32(B, 11) xor HashRotR32(B, 25)) + (D xor (B and (C xor D))) + $34B0BCB5 + W[3];
    A := A + T;
    E := T + (HashRotR32(F, 2) xor HashRotR32(F, 13) xor HashRotR32(F, 22)) + ((F and G) or (H and (F or G)));
    W[4] := W[4] + (HashRotR32(W[2], 17) xor HashRotR32(W[2], 19) xor (W[2] shr 10)) + W[13] + (HashRotR32(W[5], 7) xor HashRotR32(W[5], 18) xor (W[5] shr 3));
    T := D + (HashRotR32(A, 6) xor HashRotR32(A, 11) xor HashRotR32(A, 25)) + (C xor (A and (B xor C))) + $391C0CB3 + W[4];
    H := H + T;
    D := T + (HashRotR32(E, 2) xor HashRotR32(E, 13) xor HashRotR32(E, 22)) + ((E and F) or (G and (E or F)));
    W[5] := W[5] + (HashRotR32(W[3], 17) xor HashRotR32(W[3], 19) xor (W[3] shr 10)) + W[14] + (HashRotR32(W[6], 7) xor HashRotR32(W[6], 18) xor (W[6] shr 3));
    T := C + (HashRotR32(H, 6) xor HashRotR32(H, 11) xor HashRotR32(H, 25)) + (B xor (H and (A xor B))) + $4ED8AA4A + W[5];
    G := G + T;
    C := T + (HashRotR32(D, 2) xor HashRotR32(D, 13) xor HashRotR32(D, 22)) + ((D and E) or (F and (D or E)));
    W[6] := W[6] + (HashRotR32(W[4], 17) xor HashRotR32(W[4], 19) xor (W[4] shr 10)) + W[15] + (HashRotR32(W[7], 7) xor HashRotR32(W[7], 18) xor (W[7] shr 3));
    T := B + (HashRotR32(G, 6) xor HashRotR32(G, 11) xor HashRotR32(G, 25)) + (A xor (G and (H xor A))) + $5B9CCA4F + W[6];
    F := F + T;
    B := T + (HashRotR32(C, 2) xor HashRotR32(C, 13) xor HashRotR32(C, 22)) + ((C and D) or (E and (C or D)));
    W[7] := W[7] + (HashRotR32(W[5], 17) xor HashRotR32(W[5], 19) xor (W[5] shr 10)) + W[0] + (HashRotR32(W[8], 7) xor HashRotR32(W[8], 18) xor (W[8] shr 3));
    T := A + (HashRotR32(F, 6) xor HashRotR32(F, 11) xor HashRotR32(F, 25)) + (H xor (F and (G xor H))) + $682E6FF3 + W[7];
    E := E + T;
    A := T + (HashRotR32(B, 2) xor HashRotR32(B, 13) xor HashRotR32(B, 22)) + ((B and C) or (D and (B or C)));
    W[8] := W[8] + (HashRotR32(W[6], 17) xor HashRotR32(W[6], 19) xor (W[6] shr 10)) + W[1] + (HashRotR32(W[9], 7) xor HashRotR32(W[9], 18) xor (W[9] shr 3));
    T := H + (HashRotR32(E, 6) xor HashRotR32(E, 11) xor HashRotR32(E, 25)) + (G xor (E and (F xor G))) + $748F82EE + W[8];
    D := D + T;
    H := T + (HashRotR32(A, 2) xor HashRotR32(A, 13) xor HashRotR32(A, 22)) + ((A and B) or (C and (A or B)));
    W[9] := W[9] + (HashRotR32(W[7], 17) xor HashRotR32(W[7], 19) xor (W[7] shr 10)) + W[2] + (HashRotR32(W[10], 7) xor HashRotR32(W[10], 18) xor (W[10] shr 3));
    T := G + (HashRotR32(D, 6) xor HashRotR32(D, 11) xor HashRotR32(D, 25)) + (F xor (D and (E xor F))) + $78A5636F + W[9];
    C := C + T;
    G := T + (HashRotR32(H, 2) xor HashRotR32(H, 13) xor HashRotR32(H, 22)) + ((H and A) or (B and (H or A)));
    W[10] := W[10] + (HashRotR32(W[8], 17) xor HashRotR32(W[8], 19) xor (W[8] shr 10)) + W[3] + (HashRotR32(W[11], 7) xor HashRotR32(W[11], 18) xor (W[11] shr 3));
    T := F + (HashRotR32(C, 6) xor HashRotR32(C, 11) xor HashRotR32(C, 25)) + (E xor (C and (D xor E))) + $84C87814 + W[10];
    B := B + T;
    F := T + (HashRotR32(G, 2) xor HashRotR32(G, 13) xor HashRotR32(G, 22)) + ((G and H) or (A and (G or H)));
    W[11] := W[11] + (HashRotR32(W[9], 17) xor HashRotR32(W[9], 19) xor (W[9] shr 10)) + W[4] + (HashRotR32(W[12], 7) xor HashRotR32(W[12], 18) xor (W[12] shr 3));
    T := E + (HashRotR32(B, 6) xor HashRotR32(B, 11) xor HashRotR32(B, 25)) + (D xor (B and (C xor D))) + $8CC70208 + W[11];
    A := A + T;
    E := T + (HashRotR32(F, 2) xor HashRotR32(F, 13) xor HashRotR32(F, 22)) + ((F and G) or (H and (F or G)));
    W[12] := W[12] + (HashRotR32(W[10], 17) xor HashRotR32(W[10], 19) xor (W[10] shr 10)) + W[5] + (HashRotR32(W[13], 7) xor HashRotR32(W[13], 18) xor (W[13] shr 3));
    T := D + (HashRotR32(A, 6) xor HashRotR32(A, 11) xor HashRotR32(A, 25)) + (C xor (A and (B xor C))) + $90BEFFFA + W[12];
    H := H + T;
    D := T + (HashRotR32(E, 2) xor HashRotR32(E, 13) xor HashRotR32(E, 22)) + ((E and F) or (G and (E or F)));
    W[13] := W[13] + (HashRotR32(W[11], 17) xor HashRotR32(W[11], 19) xor (W[11] shr 10)) + W[6] + (HashRotR32(W[14], 7) xor HashRotR32(W[14], 18) xor (W[14] shr 3));
    T := C + (HashRotR32(H, 6) xor HashRotR32(H, 11) xor HashRotR32(H, 25)) + (B xor (H and (A xor B))) + $A4506CEB + W[13];
    G := G + T;
    C := T + (HashRotR32(D, 2) xor HashRotR32(D, 13) xor HashRotR32(D, 22)) + ((D and E) or (F and (D or E)));
    W[14] := W[14] + (HashRotR32(W[12], 17) xor HashRotR32(W[12], 19) xor (W[12] shr 10)) + W[7] + (HashRotR32(W[15], 7) xor HashRotR32(W[15], 18) xor (W[15] shr 3));
    T := B + (HashRotR32(G, 6) xor HashRotR32(G, 11) xor HashRotR32(G, 25)) + (A xor (G and (H xor A))) + $BEF9A3F7 + W[14];
    F := F + T;
    B := T + (HashRotR32(C, 2) xor HashRotR32(C, 13) xor HashRotR32(C, 22)) + ((C and D) or (E and (C or D)));
    W[15] := W[15] + (HashRotR32(W[13], 17) xor HashRotR32(W[13], 19) xor (W[13] shr 10)) + W[8] + (HashRotR32(W[0], 7) xor HashRotR32(W[0], 18) xor (W[0] shr 3));
    T := A + (HashRotR32(F, 6) xor HashRotR32(F, 11) xor HashRotR32(F, 25)) + (H xor (F and (G xor H))) + $C67178F2 + W[15];
    E := E + T;
    A := T + (HashRotR32(B, 2) xor HashRotR32(B, 13) xor HashRotR32(B, 22)) + ((B and C) or (D and (B or C)));
    LS[0] := LS[0] + A;
    LS[1] := LS[1] + B;
    LS[2] := LS[2] + C;
    LS[3] := LS[3] + D;
    LS[4] := LS[4] + E;
    LS[5] := LS[5] + F;
    LS[6] := LS[6] + G;
    LS[7] := LS[7] + H;
    Inc(LP, 64);
    Dec(ANumBlocks);
  end;
end;

// 128바이트 블록 ANumBlocks 개로 SHA-512 상태를 갱신한다. 80라운드를 펼쳤다.
procedure SHA512CompressScalar(AState, AData: Pointer; ANumBlocks: NativeUInt);
var
  LS: PUInt64;
  LP: PByte;
  W: array[0..15] of UInt64;
  A, B, C, D, E, F, G, H, T: UInt64;
  I: Integer;
begin
  LS := AState;
  LP := AData;
  while ANumBlocks > 0 do
  begin
    for I := 0 to 15 do
    begin
      W[I] := HashLoadBE64(LP + I * 8);
    end;

    A := LS[0];
    B := LS[1];
    C := LS[2];
    D := LS[3];
    E := LS[4];
    F := LS[5];
    G := LS[6];
    H := LS[7];
    T := H + (HashRotR64(E, 14) xor HashRotR64(E, 18) xor HashRotR64(E, 41)) + (G xor (E and (F xor G))) + K512[0] + W[0];
    D := D + T;
    H := T + (HashRotR64(A, 28) xor HashRotR64(A, 34) xor HashRotR64(A, 39)) + ((A and B) or (C and (A or B)));
    T := G + (HashRotR64(D, 14) xor HashRotR64(D, 18) xor HashRotR64(D, 41)) + (F xor (D and (E xor F))) + K512[1] + W[1];
    C := C + T;
    G := T + (HashRotR64(H, 28) xor HashRotR64(H, 34) xor HashRotR64(H, 39)) + ((H and A) or (B and (H or A)));
    T := F + (HashRotR64(C, 14) xor HashRotR64(C, 18) xor HashRotR64(C, 41)) + (E xor (C and (D xor E))) + K512[2] + W[2];
    B := B + T;
    F := T + (HashRotR64(G, 28) xor HashRotR64(G, 34) xor HashRotR64(G, 39)) + ((G and H) or (A and (G or H)));
    T := E + (HashRotR64(B, 14) xor HashRotR64(B, 18) xor HashRotR64(B, 41)) + (D xor (B and (C xor D))) + K512[3] + W[3];
    A := A + T;
    E := T + (HashRotR64(F, 28) xor HashRotR64(F, 34) xor HashRotR64(F, 39)) + ((F and G) or (H and (F or G)));
    T := D + (HashRotR64(A, 14) xor HashRotR64(A, 18) xor HashRotR64(A, 41)) + (C xor (A and (B xor C))) + K512[4] + W[4];
    H := H + T;
    D := T + (HashRotR64(E, 28) xor HashRotR64(E, 34) xor HashRotR64(E, 39)) + ((E and F) or (G and (E or F)));
    T := C + (HashRotR64(H, 14) xor HashRotR64(H, 18) xor HashRotR64(H, 41)) + (B xor (H and (A xor B))) + K512[5] + W[5];
    G := G + T;
    C := T + (HashRotR64(D, 28) xor HashRotR64(D, 34) xor HashRotR64(D, 39)) + ((D and E) or (F and (D or E)));
    T := B + (HashRotR64(G, 14) xor HashRotR64(G, 18) xor HashRotR64(G, 41)) + (A xor (G and (H xor A))) + K512[6] + W[6];
    F := F + T;
    B := T + (HashRotR64(C, 28) xor HashRotR64(C, 34) xor HashRotR64(C, 39)) + ((C and D) or (E and (C or D)));
    T := A + (HashRotR64(F, 14) xor HashRotR64(F, 18) xor HashRotR64(F, 41)) + (H xor (F and (G xor H))) + K512[7] + W[7];
    E := E + T;
    A := T + (HashRotR64(B, 28) xor HashRotR64(B, 34) xor HashRotR64(B, 39)) + ((B and C) or (D and (B or C)));
    T := H + (HashRotR64(E, 14) xor HashRotR64(E, 18) xor HashRotR64(E, 41)) + (G xor (E and (F xor G))) + K512[8] + W[8];
    D := D + T;
    H := T + (HashRotR64(A, 28) xor HashRotR64(A, 34) xor HashRotR64(A, 39)) + ((A and B) or (C and (A or B)));
    T := G + (HashRotR64(D, 14) xor HashRotR64(D, 18) xor HashRotR64(D, 41)) + (F xor (D and (E xor F))) + K512[9] + W[9];
    C := C + T;
    G := T + (HashRotR64(H, 28) xor HashRotR64(H, 34) xor HashRotR64(H, 39)) + ((H and A) or (B and (H or A)));
    T := F + (HashRotR64(C, 14) xor HashRotR64(C, 18) xor HashRotR64(C, 41)) + (E xor (C and (D xor E))) + K512[10] + W[10];
    B := B + T;
    F := T + (HashRotR64(G, 28) xor HashRotR64(G, 34) xor HashRotR64(G, 39)) + ((G and H) or (A and (G or H)));
    T := E + (HashRotR64(B, 14) xor HashRotR64(B, 18) xor HashRotR64(B, 41)) + (D xor (B and (C xor D))) + K512[11] + W[11];
    A := A + T;
    E := T + (HashRotR64(F, 28) xor HashRotR64(F, 34) xor HashRotR64(F, 39)) + ((F and G) or (H and (F or G)));
    T := D + (HashRotR64(A, 14) xor HashRotR64(A, 18) xor HashRotR64(A, 41)) + (C xor (A and (B xor C))) + K512[12] + W[12];
    H := H + T;
    D := T + (HashRotR64(E, 28) xor HashRotR64(E, 34) xor HashRotR64(E, 39)) + ((E and F) or (G and (E or F)));
    T := C + (HashRotR64(H, 14) xor HashRotR64(H, 18) xor HashRotR64(H, 41)) + (B xor (H and (A xor B))) + K512[13] + W[13];
    G := G + T;
    C := T + (HashRotR64(D, 28) xor HashRotR64(D, 34) xor HashRotR64(D, 39)) + ((D and E) or (F and (D or E)));
    T := B + (HashRotR64(G, 14) xor HashRotR64(G, 18) xor HashRotR64(G, 41)) + (A xor (G and (H xor A))) + K512[14] + W[14];
    F := F + T;
    B := T + (HashRotR64(C, 28) xor HashRotR64(C, 34) xor HashRotR64(C, 39)) + ((C and D) or (E and (C or D)));
    T := A + (HashRotR64(F, 14) xor HashRotR64(F, 18) xor HashRotR64(F, 41)) + (H xor (F and (G xor H))) + K512[15] + W[15];
    E := E + T;
    A := T + (HashRotR64(B, 28) xor HashRotR64(B, 34) xor HashRotR64(B, 39)) + ((B and C) or (D and (B or C)));
    W[0] := W[0] + (HashRotR64(W[14], 19) xor HashRotR64(W[14], 61) xor (W[14] shr 6)) + W[9] + (HashRotR64(W[1], 1) xor HashRotR64(W[1], 8) xor (W[1] shr 7));
    T := H + (HashRotR64(E, 14) xor HashRotR64(E, 18) xor HashRotR64(E, 41)) + (G xor (E and (F xor G))) + K512[16] + W[0];
    D := D + T;
    H := T + (HashRotR64(A, 28) xor HashRotR64(A, 34) xor HashRotR64(A, 39)) + ((A and B) or (C and (A or B)));
    W[1] := W[1] + (HashRotR64(W[15], 19) xor HashRotR64(W[15], 61) xor (W[15] shr 6)) + W[10] + (HashRotR64(W[2], 1) xor HashRotR64(W[2], 8) xor (W[2] shr 7));
    T := G + (HashRotR64(D, 14) xor HashRotR64(D, 18) xor HashRotR64(D, 41)) + (F xor (D and (E xor F))) + K512[17] + W[1];
    C := C + T;
    G := T + (HashRotR64(H, 28) xor HashRotR64(H, 34) xor HashRotR64(H, 39)) + ((H and A) or (B and (H or A)));
    W[2] := W[2] + (HashRotR64(W[0], 19) xor HashRotR64(W[0], 61) xor (W[0] shr 6)) + W[11] + (HashRotR64(W[3], 1) xor HashRotR64(W[3], 8) xor (W[3] shr 7));
    T := F + (HashRotR64(C, 14) xor HashRotR64(C, 18) xor HashRotR64(C, 41)) + (E xor (C and (D xor E))) + K512[18] + W[2];
    B := B + T;
    F := T + (HashRotR64(G, 28) xor HashRotR64(G, 34) xor HashRotR64(G, 39)) + ((G and H) or (A and (G or H)));
    W[3] := W[3] + (HashRotR64(W[1], 19) xor HashRotR64(W[1], 61) xor (W[1] shr 6)) + W[12] + (HashRotR64(W[4], 1) xor HashRotR64(W[4], 8) xor (W[4] shr 7));
    T := E + (HashRotR64(B, 14) xor HashRotR64(B, 18) xor HashRotR64(B, 41)) + (D xor (B and (C xor D))) + K512[19] + W[3];
    A := A + T;
    E := T + (HashRotR64(F, 28) xor HashRotR64(F, 34) xor HashRotR64(F, 39)) + ((F and G) or (H and (F or G)));
    W[4] := W[4] + (HashRotR64(W[2], 19) xor HashRotR64(W[2], 61) xor (W[2] shr 6)) + W[13] + (HashRotR64(W[5], 1) xor HashRotR64(W[5], 8) xor (W[5] shr 7));
    T := D + (HashRotR64(A, 14) xor HashRotR64(A, 18) xor HashRotR64(A, 41)) + (C xor (A and (B xor C))) + K512[20] + W[4];
    H := H + T;
    D := T + (HashRotR64(E, 28) xor HashRotR64(E, 34) xor HashRotR64(E, 39)) + ((E and F) or (G and (E or F)));
    W[5] := W[5] + (HashRotR64(W[3], 19) xor HashRotR64(W[3], 61) xor (W[3] shr 6)) + W[14] + (HashRotR64(W[6], 1) xor HashRotR64(W[6], 8) xor (W[6] shr 7));
    T := C + (HashRotR64(H, 14) xor HashRotR64(H, 18) xor HashRotR64(H, 41)) + (B xor (H and (A xor B))) + K512[21] + W[5];
    G := G + T;
    C := T + (HashRotR64(D, 28) xor HashRotR64(D, 34) xor HashRotR64(D, 39)) + ((D and E) or (F and (D or E)));
    W[6] := W[6] + (HashRotR64(W[4], 19) xor HashRotR64(W[4], 61) xor (W[4] shr 6)) + W[15] + (HashRotR64(W[7], 1) xor HashRotR64(W[7], 8) xor (W[7] shr 7));
    T := B + (HashRotR64(G, 14) xor HashRotR64(G, 18) xor HashRotR64(G, 41)) + (A xor (G and (H xor A))) + K512[22] + W[6];
    F := F + T;
    B := T + (HashRotR64(C, 28) xor HashRotR64(C, 34) xor HashRotR64(C, 39)) + ((C and D) or (E and (C or D)));
    W[7] := W[7] + (HashRotR64(W[5], 19) xor HashRotR64(W[5], 61) xor (W[5] shr 6)) + W[0] + (HashRotR64(W[8], 1) xor HashRotR64(W[8], 8) xor (W[8] shr 7));
    T := A + (HashRotR64(F, 14) xor HashRotR64(F, 18) xor HashRotR64(F, 41)) + (H xor (F and (G xor H))) + K512[23] + W[7];
    E := E + T;
    A := T + (HashRotR64(B, 28) xor HashRotR64(B, 34) xor HashRotR64(B, 39)) + ((B and C) or (D and (B or C)));
    W[8] := W[8] + (HashRotR64(W[6], 19) xor HashRotR64(W[6], 61) xor (W[6] shr 6)) + W[1] + (HashRotR64(W[9], 1) xor HashRotR64(W[9], 8) xor (W[9] shr 7));
    T := H + (HashRotR64(E, 14) xor HashRotR64(E, 18) xor HashRotR64(E, 41)) + (G xor (E and (F xor G))) + K512[24] + W[8];
    D := D + T;
    H := T + (HashRotR64(A, 28) xor HashRotR64(A, 34) xor HashRotR64(A, 39)) + ((A and B) or (C and (A or B)));
    W[9] := W[9] + (HashRotR64(W[7], 19) xor HashRotR64(W[7], 61) xor (W[7] shr 6)) + W[2] + (HashRotR64(W[10], 1) xor HashRotR64(W[10], 8) xor (W[10] shr 7));
    T := G + (HashRotR64(D, 14) xor HashRotR64(D, 18) xor HashRotR64(D, 41)) + (F xor (D and (E xor F))) + K512[25] + W[9];
    C := C + T;
    G := T + (HashRotR64(H, 28) xor HashRotR64(H, 34) xor HashRotR64(H, 39)) + ((H and A) or (B and (H or A)));
    W[10] := W[10] + (HashRotR64(W[8], 19) xor HashRotR64(W[8], 61) xor (W[8] shr 6)) + W[3] + (HashRotR64(W[11], 1) xor HashRotR64(W[11], 8) xor (W[11] shr 7));
    T := F + (HashRotR64(C, 14) xor HashRotR64(C, 18) xor HashRotR64(C, 41)) + (E xor (C and (D xor E))) + K512[26] + W[10];
    B := B + T;
    F := T + (HashRotR64(G, 28) xor HashRotR64(G, 34) xor HashRotR64(G, 39)) + ((G and H) or (A and (G or H)));
    W[11] := W[11] + (HashRotR64(W[9], 19) xor HashRotR64(W[9], 61) xor (W[9] shr 6)) + W[4] + (HashRotR64(W[12], 1) xor HashRotR64(W[12], 8) xor (W[12] shr 7));
    T := E + (HashRotR64(B, 14) xor HashRotR64(B, 18) xor HashRotR64(B, 41)) + (D xor (B and (C xor D))) + K512[27] + W[11];
    A := A + T;
    E := T + (HashRotR64(F, 28) xor HashRotR64(F, 34) xor HashRotR64(F, 39)) + ((F and G) or (H and (F or G)));
    W[12] := W[12] + (HashRotR64(W[10], 19) xor HashRotR64(W[10], 61) xor (W[10] shr 6)) + W[5] + (HashRotR64(W[13], 1) xor HashRotR64(W[13], 8) xor (W[13] shr 7));
    T := D + (HashRotR64(A, 14) xor HashRotR64(A, 18) xor HashRotR64(A, 41)) + (C xor (A and (B xor C))) + K512[28] + W[12];
    H := H + T;
    D := T + (HashRotR64(E, 28) xor HashRotR64(E, 34) xor HashRotR64(E, 39)) + ((E and F) or (G and (E or F)));
    W[13] := W[13] + (HashRotR64(W[11], 19) xor HashRotR64(W[11], 61) xor (W[11] shr 6)) + W[6] + (HashRotR64(W[14], 1) xor HashRotR64(W[14], 8) xor (W[14] shr 7));
    T := C + (HashRotR64(H, 14) xor HashRotR64(H, 18) xor HashRotR64(H, 41)) + (B xor (H and (A xor B))) + K512[29] + W[13];
    G := G + T;
    C := T + (HashRotR64(D, 28) xor HashRotR64(D, 34) xor HashRotR64(D, 39)) + ((D and E) or (F and (D or E)));
    W[14] := W[14] + (HashRotR64(W[12], 19) xor HashRotR64(W[12], 61) xor (W[12] shr 6)) + W[7] + (HashRotR64(W[15], 1) xor HashRotR64(W[15], 8) xor (W[15] shr 7));
    T := B + (HashRotR64(G, 14) xor HashRotR64(G, 18) xor HashRotR64(G, 41)) + (A xor (G and (H xor A))) + K512[30] + W[14];
    F := F + T;
    B := T + (HashRotR64(C, 28) xor HashRotR64(C, 34) xor HashRotR64(C, 39)) + ((C and D) or (E and (C or D)));
    W[15] := W[15] + (HashRotR64(W[13], 19) xor HashRotR64(W[13], 61) xor (W[13] shr 6)) + W[8] + (HashRotR64(W[0], 1) xor HashRotR64(W[0], 8) xor (W[0] shr 7));
    T := A + (HashRotR64(F, 14) xor HashRotR64(F, 18) xor HashRotR64(F, 41)) + (H xor (F and (G xor H))) + K512[31] + W[15];
    E := E + T;
    A := T + (HashRotR64(B, 28) xor HashRotR64(B, 34) xor HashRotR64(B, 39)) + ((B and C) or (D and (B or C)));
    W[0] := W[0] + (HashRotR64(W[14], 19) xor HashRotR64(W[14], 61) xor (W[14] shr 6)) + W[9] + (HashRotR64(W[1], 1) xor HashRotR64(W[1], 8) xor (W[1] shr 7));
    T := H + (HashRotR64(E, 14) xor HashRotR64(E, 18) xor HashRotR64(E, 41)) + (G xor (E and (F xor G))) + K512[32] + W[0];
    D := D + T;
    H := T + (HashRotR64(A, 28) xor HashRotR64(A, 34) xor HashRotR64(A, 39)) + ((A and B) or (C and (A or B)));
    W[1] := W[1] + (HashRotR64(W[15], 19) xor HashRotR64(W[15], 61) xor (W[15] shr 6)) + W[10] + (HashRotR64(W[2], 1) xor HashRotR64(W[2], 8) xor (W[2] shr 7));
    T := G + (HashRotR64(D, 14) xor HashRotR64(D, 18) xor HashRotR64(D, 41)) + (F xor (D and (E xor F))) + K512[33] + W[1];
    C := C + T;
    G := T + (HashRotR64(H, 28) xor HashRotR64(H, 34) xor HashRotR64(H, 39)) + ((H and A) or (B and (H or A)));
    W[2] := W[2] + (HashRotR64(W[0], 19) xor HashRotR64(W[0], 61) xor (W[0] shr 6)) + W[11] + (HashRotR64(W[3], 1) xor HashRotR64(W[3], 8) xor (W[3] shr 7));
    T := F + (HashRotR64(C, 14) xor HashRotR64(C, 18) xor HashRotR64(C, 41)) + (E xor (C and (D xor E))) + K512[34] + W[2];
    B := B + T;
    F := T + (HashRotR64(G, 28) xor HashRotR64(G, 34) xor HashRotR64(G, 39)) + ((G and H) or (A and (G or H)));
    W[3] := W[3] + (HashRotR64(W[1], 19) xor HashRotR64(W[1], 61) xor (W[1] shr 6)) + W[12] + (HashRotR64(W[4], 1) xor HashRotR64(W[4], 8) xor (W[4] shr 7));
    T := E + (HashRotR64(B, 14) xor HashRotR64(B, 18) xor HashRotR64(B, 41)) + (D xor (B and (C xor D))) + K512[35] + W[3];
    A := A + T;
    E := T + (HashRotR64(F, 28) xor HashRotR64(F, 34) xor HashRotR64(F, 39)) + ((F and G) or (H and (F or G)));
    W[4] := W[4] + (HashRotR64(W[2], 19) xor HashRotR64(W[2], 61) xor (W[2] shr 6)) + W[13] + (HashRotR64(W[5], 1) xor HashRotR64(W[5], 8) xor (W[5] shr 7));
    T := D + (HashRotR64(A, 14) xor HashRotR64(A, 18) xor HashRotR64(A, 41)) + (C xor (A and (B xor C))) + K512[36] + W[4];
    H := H + T;
    D := T + (HashRotR64(E, 28) xor HashRotR64(E, 34) xor HashRotR64(E, 39)) + ((E and F) or (G and (E or F)));
    W[5] := W[5] + (HashRotR64(W[3], 19) xor HashRotR64(W[3], 61) xor (W[3] shr 6)) + W[14] + (HashRotR64(W[6], 1) xor HashRotR64(W[6], 8) xor (W[6] shr 7));
    T := C + (HashRotR64(H, 14) xor HashRotR64(H, 18) xor HashRotR64(H, 41)) + (B xor (H and (A xor B))) + K512[37] + W[5];
    G := G + T;
    C := T + (HashRotR64(D, 28) xor HashRotR64(D, 34) xor HashRotR64(D, 39)) + ((D and E) or (F and (D or E)));
    W[6] := W[6] + (HashRotR64(W[4], 19) xor HashRotR64(W[4], 61) xor (W[4] shr 6)) + W[15] + (HashRotR64(W[7], 1) xor HashRotR64(W[7], 8) xor (W[7] shr 7));
    T := B + (HashRotR64(G, 14) xor HashRotR64(G, 18) xor HashRotR64(G, 41)) + (A xor (G and (H xor A))) + K512[38] + W[6];
    F := F + T;
    B := T + (HashRotR64(C, 28) xor HashRotR64(C, 34) xor HashRotR64(C, 39)) + ((C and D) or (E and (C or D)));
    W[7] := W[7] + (HashRotR64(W[5], 19) xor HashRotR64(W[5], 61) xor (W[5] shr 6)) + W[0] + (HashRotR64(W[8], 1) xor HashRotR64(W[8], 8) xor (W[8] shr 7));
    T := A + (HashRotR64(F, 14) xor HashRotR64(F, 18) xor HashRotR64(F, 41)) + (H xor (F and (G xor H))) + K512[39] + W[7];
    E := E + T;
    A := T + (HashRotR64(B, 28) xor HashRotR64(B, 34) xor HashRotR64(B, 39)) + ((B and C) or (D and (B or C)));
    W[8] := W[8] + (HashRotR64(W[6], 19) xor HashRotR64(W[6], 61) xor (W[6] shr 6)) + W[1] + (HashRotR64(W[9], 1) xor HashRotR64(W[9], 8) xor (W[9] shr 7));
    T := H + (HashRotR64(E, 14) xor HashRotR64(E, 18) xor HashRotR64(E, 41)) + (G xor (E and (F xor G))) + K512[40] + W[8];
    D := D + T;
    H := T + (HashRotR64(A, 28) xor HashRotR64(A, 34) xor HashRotR64(A, 39)) + ((A and B) or (C and (A or B)));
    W[9] := W[9] + (HashRotR64(W[7], 19) xor HashRotR64(W[7], 61) xor (W[7] shr 6)) + W[2] + (HashRotR64(W[10], 1) xor HashRotR64(W[10], 8) xor (W[10] shr 7));
    T := G + (HashRotR64(D, 14) xor HashRotR64(D, 18) xor HashRotR64(D, 41)) + (F xor (D and (E xor F))) + K512[41] + W[9];
    C := C + T;
    G := T + (HashRotR64(H, 28) xor HashRotR64(H, 34) xor HashRotR64(H, 39)) + ((H and A) or (B and (H or A)));
    W[10] := W[10] + (HashRotR64(W[8], 19) xor HashRotR64(W[8], 61) xor (W[8] shr 6)) + W[3] + (HashRotR64(W[11], 1) xor HashRotR64(W[11], 8) xor (W[11] shr 7));
    T := F + (HashRotR64(C, 14) xor HashRotR64(C, 18) xor HashRotR64(C, 41)) + (E xor (C and (D xor E))) + K512[42] + W[10];
    B := B + T;
    F := T + (HashRotR64(G, 28) xor HashRotR64(G, 34) xor HashRotR64(G, 39)) + ((G and H) or (A and (G or H)));
    W[11] := W[11] + (HashRotR64(W[9], 19) xor HashRotR64(W[9], 61) xor (W[9] shr 6)) + W[4] + (HashRotR64(W[12], 1) xor HashRotR64(W[12], 8) xor (W[12] shr 7));
    T := E + (HashRotR64(B, 14) xor HashRotR64(B, 18) xor HashRotR64(B, 41)) + (D xor (B and (C xor D))) + K512[43] + W[11];
    A := A + T;
    E := T + (HashRotR64(F, 28) xor HashRotR64(F, 34) xor HashRotR64(F, 39)) + ((F and G) or (H and (F or G)));
    W[12] := W[12] + (HashRotR64(W[10], 19) xor HashRotR64(W[10], 61) xor (W[10] shr 6)) + W[5] + (HashRotR64(W[13], 1) xor HashRotR64(W[13], 8) xor (W[13] shr 7));
    T := D + (HashRotR64(A, 14) xor HashRotR64(A, 18) xor HashRotR64(A, 41)) + (C xor (A and (B xor C))) + K512[44] + W[12];
    H := H + T;
    D := T + (HashRotR64(E, 28) xor HashRotR64(E, 34) xor HashRotR64(E, 39)) + ((E and F) or (G and (E or F)));
    W[13] := W[13] + (HashRotR64(W[11], 19) xor HashRotR64(W[11], 61) xor (W[11] shr 6)) + W[6] + (HashRotR64(W[14], 1) xor HashRotR64(W[14], 8) xor (W[14] shr 7));
    T := C + (HashRotR64(H, 14) xor HashRotR64(H, 18) xor HashRotR64(H, 41)) + (B xor (H and (A xor B))) + K512[45] + W[13];
    G := G + T;
    C := T + (HashRotR64(D, 28) xor HashRotR64(D, 34) xor HashRotR64(D, 39)) + ((D and E) or (F and (D or E)));
    W[14] := W[14] + (HashRotR64(W[12], 19) xor HashRotR64(W[12], 61) xor (W[12] shr 6)) + W[7] + (HashRotR64(W[15], 1) xor HashRotR64(W[15], 8) xor (W[15] shr 7));
    T := B + (HashRotR64(G, 14) xor HashRotR64(G, 18) xor HashRotR64(G, 41)) + (A xor (G and (H xor A))) + K512[46] + W[14];
    F := F + T;
    B := T + (HashRotR64(C, 28) xor HashRotR64(C, 34) xor HashRotR64(C, 39)) + ((C and D) or (E and (C or D)));
    W[15] := W[15] + (HashRotR64(W[13], 19) xor HashRotR64(W[13], 61) xor (W[13] shr 6)) + W[8] + (HashRotR64(W[0], 1) xor HashRotR64(W[0], 8) xor (W[0] shr 7));
    T := A + (HashRotR64(F, 14) xor HashRotR64(F, 18) xor HashRotR64(F, 41)) + (H xor (F and (G xor H))) + K512[47] + W[15];
    E := E + T;
    A := T + (HashRotR64(B, 28) xor HashRotR64(B, 34) xor HashRotR64(B, 39)) + ((B and C) or (D and (B or C)));
    W[0] := W[0] + (HashRotR64(W[14], 19) xor HashRotR64(W[14], 61) xor (W[14] shr 6)) + W[9] + (HashRotR64(W[1], 1) xor HashRotR64(W[1], 8) xor (W[1] shr 7));
    T := H + (HashRotR64(E, 14) xor HashRotR64(E, 18) xor HashRotR64(E, 41)) + (G xor (E and (F xor G))) + K512[48] + W[0];
    D := D + T;
    H := T + (HashRotR64(A, 28) xor HashRotR64(A, 34) xor HashRotR64(A, 39)) + ((A and B) or (C and (A or B)));
    W[1] := W[1] + (HashRotR64(W[15], 19) xor HashRotR64(W[15], 61) xor (W[15] shr 6)) + W[10] + (HashRotR64(W[2], 1) xor HashRotR64(W[2], 8) xor (W[2] shr 7));
    T := G + (HashRotR64(D, 14) xor HashRotR64(D, 18) xor HashRotR64(D, 41)) + (F xor (D and (E xor F))) + K512[49] + W[1];
    C := C + T;
    G := T + (HashRotR64(H, 28) xor HashRotR64(H, 34) xor HashRotR64(H, 39)) + ((H and A) or (B and (H or A)));
    W[2] := W[2] + (HashRotR64(W[0], 19) xor HashRotR64(W[0], 61) xor (W[0] shr 6)) + W[11] + (HashRotR64(W[3], 1) xor HashRotR64(W[3], 8) xor (W[3] shr 7));
    T := F + (HashRotR64(C, 14) xor HashRotR64(C, 18) xor HashRotR64(C, 41)) + (E xor (C and (D xor E))) + K512[50] + W[2];
    B := B + T;
    F := T + (HashRotR64(G, 28) xor HashRotR64(G, 34) xor HashRotR64(G, 39)) + ((G and H) or (A and (G or H)));
    W[3] := W[3] + (HashRotR64(W[1], 19) xor HashRotR64(W[1], 61) xor (W[1] shr 6)) + W[12] + (HashRotR64(W[4], 1) xor HashRotR64(W[4], 8) xor (W[4] shr 7));
    T := E + (HashRotR64(B, 14) xor HashRotR64(B, 18) xor HashRotR64(B, 41)) + (D xor (B and (C xor D))) + K512[51] + W[3];
    A := A + T;
    E := T + (HashRotR64(F, 28) xor HashRotR64(F, 34) xor HashRotR64(F, 39)) + ((F and G) or (H and (F or G)));
    W[4] := W[4] + (HashRotR64(W[2], 19) xor HashRotR64(W[2], 61) xor (W[2] shr 6)) + W[13] + (HashRotR64(W[5], 1) xor HashRotR64(W[5], 8) xor (W[5] shr 7));
    T := D + (HashRotR64(A, 14) xor HashRotR64(A, 18) xor HashRotR64(A, 41)) + (C xor (A and (B xor C))) + K512[52] + W[4];
    H := H + T;
    D := T + (HashRotR64(E, 28) xor HashRotR64(E, 34) xor HashRotR64(E, 39)) + ((E and F) or (G and (E or F)));
    W[5] := W[5] + (HashRotR64(W[3], 19) xor HashRotR64(W[3], 61) xor (W[3] shr 6)) + W[14] + (HashRotR64(W[6], 1) xor HashRotR64(W[6], 8) xor (W[6] shr 7));
    T := C + (HashRotR64(H, 14) xor HashRotR64(H, 18) xor HashRotR64(H, 41)) + (B xor (H and (A xor B))) + K512[53] + W[5];
    G := G + T;
    C := T + (HashRotR64(D, 28) xor HashRotR64(D, 34) xor HashRotR64(D, 39)) + ((D and E) or (F and (D or E)));
    W[6] := W[6] + (HashRotR64(W[4], 19) xor HashRotR64(W[4], 61) xor (W[4] shr 6)) + W[15] + (HashRotR64(W[7], 1) xor HashRotR64(W[7], 8) xor (W[7] shr 7));
    T := B + (HashRotR64(G, 14) xor HashRotR64(G, 18) xor HashRotR64(G, 41)) + (A xor (G and (H xor A))) + K512[54] + W[6];
    F := F + T;
    B := T + (HashRotR64(C, 28) xor HashRotR64(C, 34) xor HashRotR64(C, 39)) + ((C and D) or (E and (C or D)));
    W[7] := W[7] + (HashRotR64(W[5], 19) xor HashRotR64(W[5], 61) xor (W[5] shr 6)) + W[0] + (HashRotR64(W[8], 1) xor HashRotR64(W[8], 8) xor (W[8] shr 7));
    T := A + (HashRotR64(F, 14) xor HashRotR64(F, 18) xor HashRotR64(F, 41)) + (H xor (F and (G xor H))) + K512[55] + W[7];
    E := E + T;
    A := T + (HashRotR64(B, 28) xor HashRotR64(B, 34) xor HashRotR64(B, 39)) + ((B and C) or (D and (B or C)));
    W[8] := W[8] + (HashRotR64(W[6], 19) xor HashRotR64(W[6], 61) xor (W[6] shr 6)) + W[1] + (HashRotR64(W[9], 1) xor HashRotR64(W[9], 8) xor (W[9] shr 7));
    T := H + (HashRotR64(E, 14) xor HashRotR64(E, 18) xor HashRotR64(E, 41)) + (G xor (E and (F xor G))) + K512[56] + W[8];
    D := D + T;
    H := T + (HashRotR64(A, 28) xor HashRotR64(A, 34) xor HashRotR64(A, 39)) + ((A and B) or (C and (A or B)));
    W[9] := W[9] + (HashRotR64(W[7], 19) xor HashRotR64(W[7], 61) xor (W[7] shr 6)) + W[2] + (HashRotR64(W[10], 1) xor HashRotR64(W[10], 8) xor (W[10] shr 7));
    T := G + (HashRotR64(D, 14) xor HashRotR64(D, 18) xor HashRotR64(D, 41)) + (F xor (D and (E xor F))) + K512[57] + W[9];
    C := C + T;
    G := T + (HashRotR64(H, 28) xor HashRotR64(H, 34) xor HashRotR64(H, 39)) + ((H and A) or (B and (H or A)));
    W[10] := W[10] + (HashRotR64(W[8], 19) xor HashRotR64(W[8], 61) xor (W[8] shr 6)) + W[3] + (HashRotR64(W[11], 1) xor HashRotR64(W[11], 8) xor (W[11] shr 7));
    T := F + (HashRotR64(C, 14) xor HashRotR64(C, 18) xor HashRotR64(C, 41)) + (E xor (C and (D xor E))) + K512[58] + W[10];
    B := B + T;
    F := T + (HashRotR64(G, 28) xor HashRotR64(G, 34) xor HashRotR64(G, 39)) + ((G and H) or (A and (G or H)));
    W[11] := W[11] + (HashRotR64(W[9], 19) xor HashRotR64(W[9], 61) xor (W[9] shr 6)) + W[4] + (HashRotR64(W[12], 1) xor HashRotR64(W[12], 8) xor (W[12] shr 7));
    T := E + (HashRotR64(B, 14) xor HashRotR64(B, 18) xor HashRotR64(B, 41)) + (D xor (B and (C xor D))) + K512[59] + W[11];
    A := A + T;
    E := T + (HashRotR64(F, 28) xor HashRotR64(F, 34) xor HashRotR64(F, 39)) + ((F and G) or (H and (F or G)));
    W[12] := W[12] + (HashRotR64(W[10], 19) xor HashRotR64(W[10], 61) xor (W[10] shr 6)) + W[5] + (HashRotR64(W[13], 1) xor HashRotR64(W[13], 8) xor (W[13] shr 7));
    T := D + (HashRotR64(A, 14) xor HashRotR64(A, 18) xor HashRotR64(A, 41)) + (C xor (A and (B xor C))) + K512[60] + W[12];
    H := H + T;
    D := T + (HashRotR64(E, 28) xor HashRotR64(E, 34) xor HashRotR64(E, 39)) + ((E and F) or (G and (E or F)));
    W[13] := W[13] + (HashRotR64(W[11], 19) xor HashRotR64(W[11], 61) xor (W[11] shr 6)) + W[6] + (HashRotR64(W[14], 1) xor HashRotR64(W[14], 8) xor (W[14] shr 7));
    T := C + (HashRotR64(H, 14) xor HashRotR64(H, 18) xor HashRotR64(H, 41)) + (B xor (H and (A xor B))) + K512[61] + W[13];
    G := G + T;
    C := T + (HashRotR64(D, 28) xor HashRotR64(D, 34) xor HashRotR64(D, 39)) + ((D and E) or (F and (D or E)));
    W[14] := W[14] + (HashRotR64(W[12], 19) xor HashRotR64(W[12], 61) xor (W[12] shr 6)) + W[7] + (HashRotR64(W[15], 1) xor HashRotR64(W[15], 8) xor (W[15] shr 7));
    T := B + (HashRotR64(G, 14) xor HashRotR64(G, 18) xor HashRotR64(G, 41)) + (A xor (G and (H xor A))) + K512[62] + W[14];
    F := F + T;
    B := T + (HashRotR64(C, 28) xor HashRotR64(C, 34) xor HashRotR64(C, 39)) + ((C and D) or (E and (C or D)));
    W[15] := W[15] + (HashRotR64(W[13], 19) xor HashRotR64(W[13], 61) xor (W[13] shr 6)) + W[8] + (HashRotR64(W[0], 1) xor HashRotR64(W[0], 8) xor (W[0] shr 7));
    T := A + (HashRotR64(F, 14) xor HashRotR64(F, 18) xor HashRotR64(F, 41)) + (H xor (F and (G xor H))) + K512[63] + W[15];
    E := E + T;
    A := T + (HashRotR64(B, 28) xor HashRotR64(B, 34) xor HashRotR64(B, 39)) + ((B and C) or (D and (B or C)));
    W[0] := W[0] + (HashRotR64(W[14], 19) xor HashRotR64(W[14], 61) xor (W[14] shr 6)) + W[9] + (HashRotR64(W[1], 1) xor HashRotR64(W[1], 8) xor (W[1] shr 7));
    T := H + (HashRotR64(E, 14) xor HashRotR64(E, 18) xor HashRotR64(E, 41)) + (G xor (E and (F xor G))) + K512[64] + W[0];
    D := D + T;
    H := T + (HashRotR64(A, 28) xor HashRotR64(A, 34) xor HashRotR64(A, 39)) + ((A and B) or (C and (A or B)));
    W[1] := W[1] + (HashRotR64(W[15], 19) xor HashRotR64(W[15], 61) xor (W[15] shr 6)) + W[10] + (HashRotR64(W[2], 1) xor HashRotR64(W[2], 8) xor (W[2] shr 7));
    T := G + (HashRotR64(D, 14) xor HashRotR64(D, 18) xor HashRotR64(D, 41)) + (F xor (D and (E xor F))) + K512[65] + W[1];
    C := C + T;
    G := T + (HashRotR64(H, 28) xor HashRotR64(H, 34) xor HashRotR64(H, 39)) + ((H and A) or (B and (H or A)));
    W[2] := W[2] + (HashRotR64(W[0], 19) xor HashRotR64(W[0], 61) xor (W[0] shr 6)) + W[11] + (HashRotR64(W[3], 1) xor HashRotR64(W[3], 8) xor (W[3] shr 7));
    T := F + (HashRotR64(C, 14) xor HashRotR64(C, 18) xor HashRotR64(C, 41)) + (E xor (C and (D xor E))) + K512[66] + W[2];
    B := B + T;
    F := T + (HashRotR64(G, 28) xor HashRotR64(G, 34) xor HashRotR64(G, 39)) + ((G and H) or (A and (G or H)));
    W[3] := W[3] + (HashRotR64(W[1], 19) xor HashRotR64(W[1], 61) xor (W[1] shr 6)) + W[12] + (HashRotR64(W[4], 1) xor HashRotR64(W[4], 8) xor (W[4] shr 7));
    T := E + (HashRotR64(B, 14) xor HashRotR64(B, 18) xor HashRotR64(B, 41)) + (D xor (B and (C xor D))) + K512[67] + W[3];
    A := A + T;
    E := T + (HashRotR64(F, 28) xor HashRotR64(F, 34) xor HashRotR64(F, 39)) + ((F and G) or (H and (F or G)));
    W[4] := W[4] + (HashRotR64(W[2], 19) xor HashRotR64(W[2], 61) xor (W[2] shr 6)) + W[13] + (HashRotR64(W[5], 1) xor HashRotR64(W[5], 8) xor (W[5] shr 7));
    T := D + (HashRotR64(A, 14) xor HashRotR64(A, 18) xor HashRotR64(A, 41)) + (C xor (A and (B xor C))) + K512[68] + W[4];
    H := H + T;
    D := T + (HashRotR64(E, 28) xor HashRotR64(E, 34) xor HashRotR64(E, 39)) + ((E and F) or (G and (E or F)));
    W[5] := W[5] + (HashRotR64(W[3], 19) xor HashRotR64(W[3], 61) xor (W[3] shr 6)) + W[14] + (HashRotR64(W[6], 1) xor HashRotR64(W[6], 8) xor (W[6] shr 7));
    T := C + (HashRotR64(H, 14) xor HashRotR64(H, 18) xor HashRotR64(H, 41)) + (B xor (H and (A xor B))) + K512[69] + W[5];
    G := G + T;
    C := T + (HashRotR64(D, 28) xor HashRotR64(D, 34) xor HashRotR64(D, 39)) + ((D and E) or (F and (D or E)));
    W[6] := W[6] + (HashRotR64(W[4], 19) xor HashRotR64(W[4], 61) xor (W[4] shr 6)) + W[15] + (HashRotR64(W[7], 1) xor HashRotR64(W[7], 8) xor (W[7] shr 7));
    T := B + (HashRotR64(G, 14) xor HashRotR64(G, 18) xor HashRotR64(G, 41)) + (A xor (G and (H xor A))) + K512[70] + W[6];
    F := F + T;
    B := T + (HashRotR64(C, 28) xor HashRotR64(C, 34) xor HashRotR64(C, 39)) + ((C and D) or (E and (C or D)));
    W[7] := W[7] + (HashRotR64(W[5], 19) xor HashRotR64(W[5], 61) xor (W[5] shr 6)) + W[0] + (HashRotR64(W[8], 1) xor HashRotR64(W[8], 8) xor (W[8] shr 7));
    T := A + (HashRotR64(F, 14) xor HashRotR64(F, 18) xor HashRotR64(F, 41)) + (H xor (F and (G xor H))) + K512[71] + W[7];
    E := E + T;
    A := T + (HashRotR64(B, 28) xor HashRotR64(B, 34) xor HashRotR64(B, 39)) + ((B and C) or (D and (B or C)));
    W[8] := W[8] + (HashRotR64(W[6], 19) xor HashRotR64(W[6], 61) xor (W[6] shr 6)) + W[1] + (HashRotR64(W[9], 1) xor HashRotR64(W[9], 8) xor (W[9] shr 7));
    T := H + (HashRotR64(E, 14) xor HashRotR64(E, 18) xor HashRotR64(E, 41)) + (G xor (E and (F xor G))) + K512[72] + W[8];
    D := D + T;
    H := T + (HashRotR64(A, 28) xor HashRotR64(A, 34) xor HashRotR64(A, 39)) + ((A and B) or (C and (A or B)));
    W[9] := W[9] + (HashRotR64(W[7], 19) xor HashRotR64(W[7], 61) xor (W[7] shr 6)) + W[2] + (HashRotR64(W[10], 1) xor HashRotR64(W[10], 8) xor (W[10] shr 7));
    T := G + (HashRotR64(D, 14) xor HashRotR64(D, 18) xor HashRotR64(D, 41)) + (F xor (D and (E xor F))) + K512[73] + W[9];
    C := C + T;
    G := T + (HashRotR64(H, 28) xor HashRotR64(H, 34) xor HashRotR64(H, 39)) + ((H and A) or (B and (H or A)));
    W[10] := W[10] + (HashRotR64(W[8], 19) xor HashRotR64(W[8], 61) xor (W[8] shr 6)) + W[3] + (HashRotR64(W[11], 1) xor HashRotR64(W[11], 8) xor (W[11] shr 7));
    T := F + (HashRotR64(C, 14) xor HashRotR64(C, 18) xor HashRotR64(C, 41)) + (E xor (C and (D xor E))) + K512[74] + W[10];
    B := B + T;
    F := T + (HashRotR64(G, 28) xor HashRotR64(G, 34) xor HashRotR64(G, 39)) + ((G and H) or (A and (G or H)));
    W[11] := W[11] + (HashRotR64(W[9], 19) xor HashRotR64(W[9], 61) xor (W[9] shr 6)) + W[4] + (HashRotR64(W[12], 1) xor HashRotR64(W[12], 8) xor (W[12] shr 7));
    T := E + (HashRotR64(B, 14) xor HashRotR64(B, 18) xor HashRotR64(B, 41)) + (D xor (B and (C xor D))) + K512[75] + W[11];
    A := A + T;
    E := T + (HashRotR64(F, 28) xor HashRotR64(F, 34) xor HashRotR64(F, 39)) + ((F and G) or (H and (F or G)));
    W[12] := W[12] + (HashRotR64(W[10], 19) xor HashRotR64(W[10], 61) xor (W[10] shr 6)) + W[5] + (HashRotR64(W[13], 1) xor HashRotR64(W[13], 8) xor (W[13] shr 7));
    T := D + (HashRotR64(A, 14) xor HashRotR64(A, 18) xor HashRotR64(A, 41)) + (C xor (A and (B xor C))) + K512[76] + W[12];
    H := H + T;
    D := T + (HashRotR64(E, 28) xor HashRotR64(E, 34) xor HashRotR64(E, 39)) + ((E and F) or (G and (E or F)));
    W[13] := W[13] + (HashRotR64(W[11], 19) xor HashRotR64(W[11], 61) xor (W[11] shr 6)) + W[6] + (HashRotR64(W[14], 1) xor HashRotR64(W[14], 8) xor (W[14] shr 7));
    T := C + (HashRotR64(H, 14) xor HashRotR64(H, 18) xor HashRotR64(H, 41)) + (B xor (H and (A xor B))) + K512[77] + W[13];
    G := G + T;
    C := T + (HashRotR64(D, 28) xor HashRotR64(D, 34) xor HashRotR64(D, 39)) + ((D and E) or (F and (D or E)));
    W[14] := W[14] + (HashRotR64(W[12], 19) xor HashRotR64(W[12], 61) xor (W[12] shr 6)) + W[7] + (HashRotR64(W[15], 1) xor HashRotR64(W[15], 8) xor (W[15] shr 7));
    T := B + (HashRotR64(G, 14) xor HashRotR64(G, 18) xor HashRotR64(G, 41)) + (A xor (G and (H xor A))) + K512[78] + W[14];
    F := F + T;
    B := T + (HashRotR64(C, 28) xor HashRotR64(C, 34) xor HashRotR64(C, 39)) + ((C and D) or (E and (C or D)));
    W[15] := W[15] + (HashRotR64(W[13], 19) xor HashRotR64(W[13], 61) xor (W[13] shr 6)) + W[8] + (HashRotR64(W[0], 1) xor HashRotR64(W[0], 8) xor (W[0] shr 7));
    T := A + (HashRotR64(F, 14) xor HashRotR64(F, 18) xor HashRotR64(F, 41)) + (H xor (F and (G xor H))) + K512[79] + W[15];
    E := E + T;
    A := T + (HashRotR64(B, 28) xor HashRotR64(B, 34) xor HashRotR64(B, 39)) + ((B and C) or (D and (B or C)));
    LS[0] := LS[0] + A;
    LS[1] := LS[1] + B;
    LS[2] := LS[2] + C;
    LS[3] := LS[3] + D;
    LS[4] := LS[4] + E;
    LS[5] := LS[5] + F;
    LS[6] := LS[6] + G;
    LS[7] := LS[7] + H;
    Inc(LP, 128);
    Dec(ANumBlocks);
  end;
end;

{$IF Defined(CPUX64)}
const
  SHA256_SHANI_MASK: array[0..3] of UInt32 = ($00010203, $04050607, $08090A0B, $0C0D0E0F);
  // AVX2 커널용 — 4개씩 묶은 라운드 상수를 두 번씩(256비트 레인 양쪽), 끝에 바이트 뒤집기·일정 셔플 마스크.
  K256_DOUBLED: array[0..151] of UInt32 = (
    $428A2F98, $71374491, $B5C0FBCF, $E9B5DBA5, $428A2F98, $71374491, $B5C0FBCF, $E9B5DBA5,
    $3956C25B, $59F111F1, $923F82A4, $AB1C5ED5, $3956C25B, $59F111F1, $923F82A4, $AB1C5ED5,
    $D807AA98, $12835B01, $243185BE, $550C7DC3, $D807AA98, $12835B01, $243185BE, $550C7DC3,
    $72BE5D74, $80DEB1FE, $9BDC06A7, $C19BF174, $72BE5D74, $80DEB1FE, $9BDC06A7, $C19BF174,
    $E49B69C1, $EFBE4786, $0FC19DC6, $240CA1CC, $E49B69C1, $EFBE4786, $0FC19DC6, $240CA1CC,
    $2DE92C6F, $4A7484AA, $5CB0A9DC, $76F988DA, $2DE92C6F, $4A7484AA, $5CB0A9DC, $76F988DA,
    $983E5152, $A831C66D, $B00327C8, $BF597FC7, $983E5152, $A831C66D, $B00327C8, $BF597FC7,
    $C6E00BF3, $D5A79147, $06CA6351, $14292967, $C6E00BF3, $D5A79147, $06CA6351, $14292967,
    $27B70A85, $2E1B2138, $4D2C6DFC, $53380D13, $27B70A85, $2E1B2138, $4D2C6DFC, $53380D13,
    $650A7354, $766A0ABB, $81C2C92E, $92722C85, $650A7354, $766A0ABB, $81C2C92E, $92722C85,
    $A2BFE8A1, $A81A664B, $C24B8B70, $C76C51A3, $A2BFE8A1, $A81A664B, $C24B8B70, $C76C51A3,
    $D192E819, $D6990624, $F40E3585, $106AA070, $D192E819, $D6990624, $F40E3585, $106AA070,
    $19A4C116, $1E376C08, $2748774C, $34B0BCB5, $19A4C116, $1E376C08, $2748774C, $34B0BCB5,
    $391C0CB3, $4ED8AA4A, $5B9CCA4F, $682E6FF3, $391C0CB3, $4ED8AA4A, $5B9CCA4F, $682E6FF3,
    $748F82EE, $78A5636F, $84C87814, $8CC70208, $748F82EE, $78A5636F, $84C87814, $8CC70208,
    $90BEFFFA, $A4506CEB, $BEF9A3F7, $C67178F2, $90BEFFFA, $A4506CEB, $BEF9A3F7, $C67178F2,
    $00010203, $04050607, $08090A0B, $0C0D0E0F, $00010203, $04050607, $08090A0B, $0C0D0E0F,
    $03020100, $0B0A0908, $FFFFFFFF, $FFFFFFFF, $03020100, $0B0A0908, $FFFFFFFF, $FFFFFFFF,
    $FFFFFFFF, $FFFFFFFF, $03020100, $0B0A0908, $FFFFFFFF, $FFFFFFFF, $03020100, $0B0A0908);
  K256: array[0..63] of UInt32 = (
    $428A2F98, $71374491, $B5C0FBCF, $E9B5DBA5, $3956C25B, $59F111F1, $923F82A4, $AB1C5ED5,
    $D807AA98, $12835B01, $243185BE, $550C7DC3, $72BE5D74, $80DEB1FE, $9BDC06A7, $C19BF174,
    $E49B69C1, $EFBE4786, $0FC19DC6, $240CA1CC, $2DE92C6F, $4A7484AA, $5CB0A9DC, $76F988DA,
    $983E5152, $A831C66D, $B00327C8, $BF597FC7, $C6E00BF3, $D5A79147, $06CA6351, $14292967,
    $27B70A85, $2E1B2138, $4D2C6DFC, $53380D13, $650A7354, $766A0ABB, $81C2C92E, $92722C85,
    $A2BFE8A1, $A81A664B, $C24B8B70, $C76C51A3, $D192E819, $D6990624, $F40E3585, $106AA070,
    $19A4C116, $1E376C08, $2748774C, $34B0BCB5, $391C0CB3, $4ED8AA4A, $5B9CCA4F, $682E6FF3,
    $748F82EE, $78A5636F, $84C87814, $8CC70208, $90BEFFFA, $A4506CEB, $BEF9A3F7, $C67178F2);

  // AVX2 커널용 — 128비트 상수 쌍을 두 번씩(256비트 레인 양쪽), 끝에 바이트 뒤집기 마스크.
  K512_DOUBLED: array[0..163] of UInt64 = (
    UInt64($428A2F98D728AE22), UInt64($7137449123EF65CD), UInt64($428A2F98D728AE22), UInt64($7137449123EF65CD),
    UInt64($B5C0FBCFEC4D3B2F), UInt64($E9B5DBA58189DBBC), UInt64($B5C0FBCFEC4D3B2F), UInt64($E9B5DBA58189DBBC),
    UInt64($3956C25BF348B538), UInt64($59F111F1B605D019), UInt64($3956C25BF348B538), UInt64($59F111F1B605D019),
    UInt64($923F82A4AF194F9B), UInt64($AB1C5ED5DA6D8118), UInt64($923F82A4AF194F9B), UInt64($AB1C5ED5DA6D8118),
    UInt64($D807AA98A3030242), UInt64($12835B0145706FBE), UInt64($D807AA98A3030242), UInt64($12835B0145706FBE),
    UInt64($243185BE4EE4B28C), UInt64($550C7DC3D5FFB4E2), UInt64($243185BE4EE4B28C), UInt64($550C7DC3D5FFB4E2),
    UInt64($72BE5D74F27B896F), UInt64($80DEB1FE3B1696B1), UInt64($72BE5D74F27B896F), UInt64($80DEB1FE3B1696B1),
    UInt64($9BDC06A725C71235), UInt64($C19BF174CF692694), UInt64($9BDC06A725C71235), UInt64($C19BF174CF692694),
    UInt64($E49B69C19EF14AD2), UInt64($EFBE4786384F25E3), UInt64($E49B69C19EF14AD2), UInt64($EFBE4786384F25E3),
    UInt64($0FC19DC68B8CD5B5), UInt64($240CA1CC77AC9C65), UInt64($0FC19DC68B8CD5B5), UInt64($240CA1CC77AC9C65),
    UInt64($2DE92C6F592B0275), UInt64($4A7484AA6EA6E483), UInt64($2DE92C6F592B0275), UInt64($4A7484AA6EA6E483),
    UInt64($5CB0A9DCBD41FBD4), UInt64($76F988DA831153B5), UInt64($5CB0A9DCBD41FBD4), UInt64($76F988DA831153B5),
    UInt64($983E5152EE66DFAB), UInt64($A831C66D2DB43210), UInt64($983E5152EE66DFAB), UInt64($A831C66D2DB43210),
    UInt64($B00327C898FB213F), UInt64($BF597FC7BEEF0EE4), UInt64($B00327C898FB213F), UInt64($BF597FC7BEEF0EE4),
    UInt64($C6E00BF33DA88FC2), UInt64($D5A79147930AA725), UInt64($C6E00BF33DA88FC2), UInt64($D5A79147930AA725),
    UInt64($06CA6351E003826F), UInt64($142929670A0E6E70), UInt64($06CA6351E003826F), UInt64($142929670A0E6E70),
    UInt64($27B70A8546D22FFC), UInt64($2E1B21385C26C926), UInt64($27B70A8546D22FFC), UInt64($2E1B21385C26C926),
    UInt64($4D2C6DFC5AC42AED), UInt64($53380D139D95B3DF), UInt64($4D2C6DFC5AC42AED), UInt64($53380D139D95B3DF),
    UInt64($650A73548BAF63DE), UInt64($766A0ABB3C77B2A8), UInt64($650A73548BAF63DE), UInt64($766A0ABB3C77B2A8),
    UInt64($81C2C92E47EDAEE6), UInt64($92722C851482353B), UInt64($81C2C92E47EDAEE6), UInt64($92722C851482353B),
    UInt64($A2BFE8A14CF10364), UInt64($A81A664BBC423001), UInt64($A2BFE8A14CF10364), UInt64($A81A664BBC423001),
    UInt64($C24B8B70D0F89791), UInt64($C76C51A30654BE30), UInt64($C24B8B70D0F89791), UInt64($C76C51A30654BE30),
    UInt64($D192E819D6EF5218), UInt64($D69906245565A910), UInt64($D192E819D6EF5218), UInt64($D69906245565A910),
    UInt64($F40E35855771202A), UInt64($106AA07032BBD1B8), UInt64($F40E35855771202A), UInt64($106AA07032BBD1B8),
    UInt64($19A4C116B8D2D0C8), UInt64($1E376C085141AB53), UInt64($19A4C116B8D2D0C8), UInt64($1E376C085141AB53),
    UInt64($2748774CDF8EEB99), UInt64($34B0BCB5E19B48A8), UInt64($2748774CDF8EEB99), UInt64($34B0BCB5E19B48A8),
    UInt64($391C0CB3C5C95A63), UInt64($4ED8AA4AE3418ACB), UInt64($391C0CB3C5C95A63), UInt64($4ED8AA4AE3418ACB),
    UInt64($5B9CCA4F7763E373), UInt64($682E6FF3D6B2B8A3), UInt64($5B9CCA4F7763E373), UInt64($682E6FF3D6B2B8A3),
    UInt64($748F82EE5DEFB2FC), UInt64($78A5636F43172F60), UInt64($748F82EE5DEFB2FC), UInt64($78A5636F43172F60),
    UInt64($84C87814A1F0AB72), UInt64($8CC702081A6439EC), UInt64($84C87814A1F0AB72), UInt64($8CC702081A6439EC),
    UInt64($90BEFFFA23631E28), UInt64($A4506CEBDE82BDE9), UInt64($90BEFFFA23631E28), UInt64($A4506CEBDE82BDE9),
    UInt64($BEF9A3F7B2C67915), UInt64($C67178F2E372532B), UInt64($BEF9A3F7B2C67915), UInt64($C67178F2E372532B),
    UInt64($CA273ECEEA26619C), UInt64($D186B8C721C0C207), UInt64($CA273ECEEA26619C), UInt64($D186B8C721C0C207),
    UInt64($EADA7DD6CDE0EB1E), UInt64($F57D4F7FEE6ED178), UInt64($EADA7DD6CDE0EB1E), UInt64($F57D4F7FEE6ED178),
    UInt64($06F067AA72176FBA), UInt64($0A637DC5A2C898A6), UInt64($06F067AA72176FBA), UInt64($0A637DC5A2C898A6),
    UInt64($113F9804BEF90DAE), UInt64($1B710B35131C471B), UInt64($113F9804BEF90DAE), UInt64($1B710B35131C471B),
    UInt64($28DB77F523047D84), UInt64($32CAAB7B40C72493), UInt64($28DB77F523047D84), UInt64($32CAAB7B40C72493),
    UInt64($3C9EBE0A15C9BEBC), UInt64($431D67C49C100D4C), UInt64($3C9EBE0A15C9BEBC), UInt64($431D67C49C100D4C),
    UInt64($4CC5D4BECB3E42B6), UInt64($597F299CFC657E2A), UInt64($4CC5D4BECB3E42B6), UInt64($597F299CFC657E2A),
    UInt64($5FCB6FAB3AD6FAEC), UInt64($6C44198C4A475817), UInt64($5FCB6FAB3AD6FAEC), UInt64($6C44198C4A475817),
    UInt64($0001020304050607), UInt64($08090A0B0C0D0E0F), UInt64($0001020304050607), UInt64($08090A0B0C0D0E0F));

procedure SHA256CompressShaNiKernel(AState, AData: Pointer; ANumBlocks: UInt32; AConstants, AMask: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.SHA256.ShaNi.x64.inc}
end;

procedure SHA256CompressAvx2Kernel(AState, AData: Pointer; ANumBlocks: UInt32; AConstants: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.SHA256.Avx2.x64.inc}
end;

procedure SHA512CompressAvx2Kernel(AState, AData: Pointer; ANumBlocks: UInt32; AConstants: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.SHA512.Avx2.x64.inc}
end;

// 주의: 커널은 블록 수를 32비트로 받는다 — 아주 큰 입력은 나눠 넘긴다.
procedure SHA256CompressShaNi(AState, AData: Pointer; ANumBlocks: NativeUInt);
begin
  while ANumBlocks > $1000000 do
  begin
    SHA256CompressShaNiKernel(AState, AData, $1000000, @K256, @SHA256_SHANI_MASK);
    AData := PByte(AData) + UInt64($1000000) * 64;
    Dec(ANumBlocks, $1000000);
  end;

  SHA256CompressShaNiKernel(AState, AData, UInt32(ANumBlocks), @K256, @SHA256_SHANI_MASK);
end;

procedure SHA256CompressAvx2(AState, AData: Pointer; ANumBlocks: NativeUInt);
begin
  while ANumBlocks > $1000000 do
  begin
    SHA256CompressAvx2Kernel(AState, AData, $1000000, @K256_DOUBLED);
    AData := PByte(AData) + UInt64($1000000) * 64;
    Dec(ANumBlocks, $1000000);
  end;

  SHA256CompressAvx2Kernel(AState, AData, UInt32(ANumBlocks), @K256_DOUBLED);
end;

procedure SHA512CompressAvx2(AState, AData: Pointer; ANumBlocks: NativeUInt);
begin
  while ANumBlocks > $1000000 do
  begin
    SHA512CompressAvx2Kernel(AState, AData, $1000000, @K512_DOUBLED);
    AData := PByte(AData) + UInt64($1000000) * 128;
    Dec(ANumBlocks, $1000000);
  end;

  SHA512CompressAvx2Kernel(AState, AData, UInt32(ANumBlocks), @K512_DOUBLED);
end;
{$IFEND}

procedure SelectSHA2;
begin
  GCompress256 := SHA256CompressScalar;
  GCompress512 := SHA512CompressScalar;
{$IF Defined(CPUX64)}
  if hcSHANI in HashCpuFeatures then
  begin
    GCompress256 := SHA256CompressShaNi;
  end
  else
  begin
    if hcAVX2 in HashCpuFeatures then
    begin
      GCompress256 := SHA256CompressAvx2;
    end;
  end;

  if hcAVX2 in HashCpuFeatures then
  begin
    GCompress512 := SHA512CompressAvx2;
  end;
{$IFEND}
end;

{ TSHA256Core }

procedure TSHA256Core.Init(const AIV: array of UInt32);
var
  I: Integer;
begin
  for I := 0 to 7 do
  begin
    State[I] := AIV[I];
  end;

  BufLen := 0;
  TotalLen := 0;
end;

procedure TSHA256Core.Update(const AData; ALen: NativeInt);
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
  Inc(TotalLen, UInt64(ALen));
  if BufLen > 0 then
  begin
    LNeed := 64 - BufLen;
    if ALen < LNeed then
    begin
      Move(LSrc^, Buffer[BufLen], ALen);
      Inc(BufLen, ALen);
      Exit;
    end;

    Move(LSrc^, Buffer[BufLen], LNeed);
    GCompress256(@State[0], @Buffer[0], 1);
    Inc(LSrc, LNeed);
    Dec(ALen, LNeed);
    BufLen := 0;
  end;

  LBlocks := ALen div 64;
  if LBlocks > 0 then
  begin
    GCompress256(@State[0], LSrc, LBlocks);
    Inc(LSrc, LBlocks * 64);
    Dec(ALen, LBlocks * 64);
  end;

  if ALen > 0 then
  begin
    Move(LSrc^, Buffer[0], ALen);
    BufLen := ALen;
  end;
end;

procedure TSHA256Core.Finish(var ADigest; ALen: Integer);
var
  LBitLen: UInt64;
  LPad: array[0..71] of Byte;
  LPadLen: Integer;
  LOut: array[0..31] of Byte;
  I: Integer;
begin
  LBitLen := TotalLen * 8;
  FillChar(LPad, SizeOf(LPad), 0);
  LPad[0] := $80;
  if BufLen < 56 then
  begin
    LPadLen := 56 - BufLen;
  end
  else
  begin
    LPadLen := 120 - BufLen;
  end;

  HashStoreBE64(@LPad[LPadLen], LBitLen);
  Update(LPad[0], LPadLen + 8);
  for I := 0 to 7 do
  begin
    HashStoreBE32(@LOut[I * 4], State[I]);
  end;

  Move(LOut[0], ADigest, ALen);
  HashWipe(LOut, SizeOf(LOut));
  HashWipe(Self, SizeOf(Self));
end;

{ TSHA512Core }

procedure TSHA512Core.Init(const AIV: array of UInt64);
var
  I: Integer;
begin
  for I := 0 to 7 do
  begin
    State[I] := AIV[I];
  end;

  BufLen := 0;
  TotalLen := 0;
end;

procedure TSHA512Core.Update(const AData; ALen: NativeInt);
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
  Inc(TotalLen, UInt64(ALen));
  if BufLen > 0 then
  begin
    LNeed := 128 - BufLen;
    if ALen < LNeed then
    begin
      Move(LSrc^, Buffer[BufLen], ALen);
      Inc(BufLen, ALen);
      Exit;
    end;

    Move(LSrc^, Buffer[BufLen], LNeed);
    GCompress512(@State[0], @Buffer[0], 1);
    Inc(LSrc, LNeed);
    Dec(ALen, LNeed);
    BufLen := 0;
  end;

  LBlocks := ALen div 128;
  if LBlocks > 0 then
  begin
    GCompress512(@State[0], LSrc, LBlocks);
    Inc(LSrc, LBlocks * 128);
    Dec(ALen, LBlocks * 128);
  end;

  if ALen > 0 then
  begin
    Move(LSrc^, Buffer[0], ALen);
    BufLen := ALen;
  end;
end;

procedure TSHA512Core.Finish(var ADigest; ALen: Integer);
var
  LBitLen: UInt64;
  LPad: array[0..143] of Byte;
  LPadLen: Integer;
  LOut: array[0..63] of Byte;
  I: Integer;
begin
  // 길이 칸은 128비트다 — 위 64비트는 2^64 비트(2 EiB) 미만 입력에서 늘 0 이다.
  LBitLen := TotalLen * 8;
  FillChar(LPad, SizeOf(LPad), 0);
  LPad[0] := $80;
  if BufLen < 112 then
  begin
    LPadLen := 112 - BufLen;
  end
  else
  begin
    LPadLen := 240 - BufLen;
  end;

  HashStoreBE64(@LPad[LPadLen + 8], LBitLen);
  Update(LPad[0], LPadLen + 16);
  for I := 0 to 7 do
  begin
    HashStoreBE64(@LOut[I * 8], State[I]);
  end;

  Move(LOut[0], ADigest, ALen);
  HashWipe(LOut, SizeOf(LOut));
  HashWipe(Self, SizeOf(Self));
end;

{ TSHA224 }

procedure TSHA224.Init;
begin
  FCore.Init(IV224);
end;

procedure TSHA224.Update(const AData; ALen: NativeInt);
begin
  FCore.Update(AData, ALen);
end;

procedure TSHA224.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    FCore.Update(AData[0], Length(AData));
  end;
end;

function TSHA224.Final: TSHA224Digest;
begin
  FCore.Finish(Result, SizeOf(Result));
end;

class function TSHA224.Hash(const AData; ALen: NativeInt): TSHA224Digest;
var
  LCtx: TSHA224;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA224.HashBytes(const AData: TArray<Byte>): TSHA224Digest;
var
  LCtx: TSHA224;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ TSHA256 }

procedure TSHA256.Init;
begin
  FCore.Init(IV256);
end;

procedure TSHA256.Update(const AData; ALen: NativeInt);
begin
  FCore.Update(AData, ALen);
end;

procedure TSHA256.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    FCore.Update(AData[0], Length(AData));
  end;
end;

function TSHA256.Final: TSHA256Digest;
begin
  FCore.Finish(Result, SizeOf(Result));
end;

class function TSHA256.Hash(const AData; ALen: NativeInt): TSHA256Digest;
var
  LCtx: TSHA256;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA256.HashBytes(const AData: TArray<Byte>): TSHA256Digest;
var
  LCtx: TSHA256;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ TSHA384 }

procedure TSHA384.Init;
begin
  FCore.Init(IV384);
end;

procedure TSHA384.Update(const AData; ALen: NativeInt);
begin
  FCore.Update(AData, ALen);
end;

procedure TSHA384.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    FCore.Update(AData[0], Length(AData));
  end;
end;

function TSHA384.Final: TSHA384Digest;
begin
  FCore.Finish(Result, SizeOf(Result));
end;

class function TSHA384.Hash(const AData; ALen: NativeInt): TSHA384Digest;
var
  LCtx: TSHA384;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA384.HashBytes(const AData: TArray<Byte>): TSHA384Digest;
var
  LCtx: TSHA384;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ TSHA512 }

procedure TSHA512.Init;
begin
  FCore.Init(IV512);
end;

procedure TSHA512.Update(const AData; ALen: NativeInt);
begin
  FCore.Update(AData, ALen);
end;

procedure TSHA512.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    FCore.Update(AData[0], Length(AData));
  end;
end;

function TSHA512.Final: TSHA512Digest;
begin
  FCore.Finish(Result, SizeOf(Result));
end;

class function TSHA512.Hash(const AData; ALen: NativeInt): TSHA512Digest;
var
  LCtx: TSHA512;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA512.HashBytes(const AData: TArray<Byte>): TSHA512Digest;
var
  LCtx: TSHA512;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ TSHA512_224 }

procedure TSHA512_224.Init;
begin
  FCore.Init(IV512_224);
end;

procedure TSHA512_224.Update(const AData; ALen: NativeInt);
begin
  FCore.Update(AData, ALen);
end;

procedure TSHA512_224.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    FCore.Update(AData[0], Length(AData));
  end;
end;

function TSHA512_224.Final: TSHA512_224Digest;
begin
  FCore.Finish(Result, SizeOf(Result));
end;

class function TSHA512_224.Hash(const AData; ALen: NativeInt): TSHA512_224Digest;
var
  LCtx: TSHA512_224;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA512_224.HashBytes(const AData: TArray<Byte>): TSHA512_224Digest;
var
  LCtx: TSHA512_224;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ TSHA512_256 }

procedure TSHA512_256.Init;
begin
  FCore.Init(IV512_256);
end;

procedure TSHA512_256.Update(const AData; ALen: NativeInt);
begin
  FCore.Update(AData, ALen);
end;

procedure TSHA512_256.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    FCore.Update(AData[0], Length(AData));
  end;
end;

function TSHA512_256.Final: TSHA512_256Digest;
begin
  FCore.Finish(Result, SizeOf(Result));
end;

class function TSHA512_256.Hash(const AData; ALen: NativeInt): TSHA512_256Digest;
var
  LCtx: TSHA512_256;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA512_256.HashBytes(const AData: TArray<Byte>): TSHA512_256Digest;
var
  LCtx: TSHA512_256;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

initialization
  HashRegisterSelector(SelectSHA2);

end.
