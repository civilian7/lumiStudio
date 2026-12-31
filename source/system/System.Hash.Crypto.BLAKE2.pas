/// <summary>
///   BLAKE2b and BLAKE2s (RFC 7693), including the keyed MAC mode. Cryptographic.
/// </summary>
/// <remarks>
///   Adapted from HlpBlake2B and HlpBlake2S (compression functions) and the x86-64 kernels of
///   HlpBlake2BX86Backend and HlpBlake2SX86Backend of HashLib4Pascal (MIT,
///   source/system/LICENSE-HashLib4Pascal.txt). The scalar compression unrolls the rounds into local variables. Which
///   kernel is used is explained, with the figures behind it, in the comment of SelectBlake2.
/// </remarks>
unit System.Hash.Crypto.BLAKE2;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

type
  /// <summary>BLAKE2b (RFC 7693) streaming calculator (value type). Init or InitKeyed → Update (many) → Final.</summary>
  /// <remarks>Digest length is 1..64 bytes, key 0..64 bytes. With a key it becomes a MAC (keyed hash).</remarks>
  TBLAKE2b = record
  strict private
    FState: array[0..7] of UInt64;
    FBuffer: array[0..127] of Byte;
    FBufLen: Integer;
    FT0: UInt64;
    FT1: UInt64;
    FDigestLen: Integer;
    procedure Compress(ABlock: PByte; ALast: Boolean);
  public
    /// <summary>Initializes without a key. ADigestLen is 1..64.</summary>
    /// <exception cref="ERangeError">The length is out of range</exception>
    procedure Init(ADigestLen: Integer = 64);
    /// <summary>Initializes with a key (0..64 bytes). An empty key is the same as Init.</summary>
    /// <exception cref="ERangeError">The key or digest length is out of range</exception>
    procedure InitKeyed(const AKey; AKeyLen: Integer; ADigestLen: Integer = 64);
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Writes DigestLen bytes of the digest to ADigest. Init is needed before reuse.</summary>
    procedure FinalTo(var ADigest);
    /// <summary>Returns the digest (DigestLen bytes) as a new array.</summary>
    function Final: TArray<Byte>;
    /// <summary>Digest length (bytes) given to Init.</summary>
    function DigestLen: Integer;
    /// <summary>BLAKE2b of a memory block (no key).</summary>
    class function Hash(const AData; ALen: NativeInt; ADigestLen: Integer = 64): TArray<Byte>; static;
    /// <summary>BLAKE2b of a byte array (no key).</summary>
    class function HashBytes(const AData: TArray<Byte>; ADigestLen: Integer = 64): TArray<Byte>; static;
    /// <summary>Keyed BLAKE2b (MAC).</summary>
    class function HashKeyed(const AKey: TArray<Byte>; const AData: TArray<Byte>; ADigestLen: Integer = 64): TArray<Byte>; static;
  end;

  /// <summary>BLAKE2s (RFC 7693) streaming calculator (value type). Init or InitKeyed → Update (many) → Final.</summary>
  /// <remarks>Digest length is 1..32 bytes, key 0..32 bytes. With a key it becomes a MAC (keyed hash).</remarks>
  TBLAKE2s = record
  strict private
    FState: array[0..7] of UInt32;
    FBuffer: array[0..63] of Byte;
    FBufLen: Integer;
    FT0: UInt32;
    FT1: UInt32;
    FDigestLen: Integer;
    procedure Compress(ABlock: PByte; ALast: Boolean);
  public
    /// <summary>Initializes without a key. ADigestLen is 1..32.</summary>
    /// <exception cref="ERangeError">The length is out of range</exception>
    procedure Init(ADigestLen: Integer = 32);
    /// <summary>Initializes with a key (0..32 bytes). An empty key is the same as Init.</summary>
    /// <exception cref="ERangeError">The key or digest length is out of range</exception>
    procedure InitKeyed(const AKey; AKeyLen: Integer; ADigestLen: Integer = 32);
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Writes DigestLen bytes of the digest to ADigest. Init is needed before reuse.</summary>
    procedure FinalTo(var ADigest);
    /// <summary>Returns the digest (DigestLen bytes) as a new array.</summary>
    function Final: TArray<Byte>;
    /// <summary>Digest length (bytes) given to Init.</summary>
    function DigestLen: Integer;
    /// <summary>BLAKE2s of a memory block (no key).</summary>
    class function Hash(const AData; ALen: NativeInt; ADigestLen: Integer = 32): TArray<Byte>; static;
    /// <summary>BLAKE2s of a byte array (no key).</summary>
    class function HashBytes(const AData: TArray<Byte>; ADigestLen: Integer = 32): TArray<Byte>; static;
    /// <summary>Keyed BLAKE2s (MAC).</summary>
    class function HashKeyed(const AKey: TArray<Byte>; const AData: TArray<Byte>; ADigestLen: Integer = 32): TArray<Byte>; static;
  end;

implementation

type
  TBlake2CompressProc = procedure(AState, AMsg, ACounterFlags, AIV: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}

const
  BLAKE2B_IV: array[0..7] of UInt64 = (
    UInt64($6A09E667F3BCC908), UInt64($BB67AE8584CAA73B), UInt64($3C6EF372FE94F82B), UInt64($A54FF53A5F1D36F1),
    UInt64($510E527FADE682D1), UInt64($9B05688C2B3E6C1F), UInt64($1F83D9ABFB41BD6B), UInt64($5BE0CD19137E2179));
  BLAKE2S_IV: array[0..7] of UInt32 = (
    $6A09E667, $BB67AE85, $3C6EF372, $A54FF53A, $510E527F, $9B05688C, $1F83D9AB, $5BE0CD19);

{$IF Defined(CPUX64)}
  // 회전을 바이트 셔플 하나로 하는 pshufb 마스크(공식 BLAKE2 SSSE3/AVX2 구현과 같은 상수).
  BLAKE2B_ROT_MASKS: array[0..7] of UInt64 = (
    UInt64($0201000706050403), UInt64($0A09080F0E0D0C0B),
    UInt64($0201000706050403), UInt64($0A09080F0E0D0C0B),
    UInt64($0100070605040302), UInt64($09080F0E0D0C0B0A),
    UInt64($0100070605040302), UInt64($09080F0E0D0C0B0A));
  BLAKE2S_ROT_MASKS: array[0..3] of UInt64 = (
    UInt64($0504070601000302), UInt64($0D0C0F0E09080B0A),
    UInt64($0407060500030201), UInt64($0C0F0E0D080B0A09));
{$IFEND}

var
  GCompressB: TBlake2CompressProc;
  GCompressS: TBlake2CompressProc;

procedure IncCounterB(var AT0, AT1: UInt64; AInc: NativeInt); inline;
begin
  AT0 := AT0 + UInt64(AInc);
  if AT0 < UInt64(AInc) then
  begin
    Inc(AT1);
  end;
end;

procedure IncCounterS(var AT0, AT1: UInt32; AInc: NativeInt); inline;
begin
  AT0 := AT0 + UInt32(AInc);
  if AT0 < UInt32(AInc) then
  begin
    Inc(AT1);
  end;
end;

procedure Blake2bCompressScalar(AState, AMsg, ACounterFlags, AIV: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
var
  LS: PUInt64;
  LM: PUInt64;
  LC: PUInt64;
  LI: PUInt64;
  V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14, V15: UInt64;
  M0, M1, M2, M3, M4, M5, M6, M7, M8, M9, M10, M11, M12, M13, M14, M15: UInt64;
begin
  LS := PUInt64(AState);
  LM := PUInt64(AMsg);
  LC := PUInt64(ACounterFlags);
  LI := PUInt64(AIV);
  M0 := LM[0];
  M1 := LM[1];
  M2 := LM[2];
  M3 := LM[3];
  M4 := LM[4];
  M5 := LM[5];
  M6 := LM[6];
  M7 := LM[7];
  M8 := LM[8];
  M9 := LM[9];
  M10 := LM[10];
  M11 := LM[11];
  M12 := LM[12];
  M13 := LM[13];
  M14 := LM[14];
  M15 := LM[15];
  V0 := LS[0];
  V1 := LS[1];
  V2 := LS[2];
  V3 := LS[3];
  V4 := LS[4];
  V5 := LS[5];
  V6 := LS[6];
  V7 := LS[7];
  V8 := LI[0];
  V9 := LI[1];
  V10 := LI[2];
  V11 := LI[3];
  V12 := LI[4] xor LC[0];
  V13 := LI[5] xor LC[1];
  V14 := LI[6] xor LC[2];
  V15 := LI[7] xor LC[3];
  // 라운드 0
  V0 := V0 + V4 + M0;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M1;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M2;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M3;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M4;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M5;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M6;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M7;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M8;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M9;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M10;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M11;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M12;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M13;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M14;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M15;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 1
  V0 := V0 + V4 + M14;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M10;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M4;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M8;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M9;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M15;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M13;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M6;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M1;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M12;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M0;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M2;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M11;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M7;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M5;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M3;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 2
  V0 := V0 + V4 + M11;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M8;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M12;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M0;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M5;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M2;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M15;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M13;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M10;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M14;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M3;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M6;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M7;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M1;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M9;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M4;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 3
  V0 := V0 + V4 + M7;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M9;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M3;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M1;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M13;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M12;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M11;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M14;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M2;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M6;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M5;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M10;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M4;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M0;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M15;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M8;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 4
  V0 := V0 + V4 + M9;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M0;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M5;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M7;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M2;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M4;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M10;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M15;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M14;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M1;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M11;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M12;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M6;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M8;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M3;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M13;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 5
  V0 := V0 + V4 + M2;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M12;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M6;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M10;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M0;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M11;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M8;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M3;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M4;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M13;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M7;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M5;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M15;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M14;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M1;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M9;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 6
  V0 := V0 + V4 + M12;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M5;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M1;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M15;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M14;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M13;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M4;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M10;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M0;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M7;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M6;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M3;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M9;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M2;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M8;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M11;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 7
  V0 := V0 + V4 + M13;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M11;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M7;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M14;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M12;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M1;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M3;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M9;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M5;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M0;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M15;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M4;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M8;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M6;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M2;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M10;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 8
  V0 := V0 + V4 + M6;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M15;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M14;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M9;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M11;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M3;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M0;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M8;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M12;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M2;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M13;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M7;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M1;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M4;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M10;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M5;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 9
  V0 := V0 + V4 + M10;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M2;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M8;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M4;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M7;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M6;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M1;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M5;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M15;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M11;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M9;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M14;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M3;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M12;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M13;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M0;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 10
  V0 := V0 + V4 + M0;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M1;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M2;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M3;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M4;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M5;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M6;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M7;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M8;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M9;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M10;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M11;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M12;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M13;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M14;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M15;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  // 라운드 11
  V0 := V0 + V4 + M14;
  V12 := HashRotR64(V12 xor V0, 32);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 24);
  V0 := V0 + V4 + M10;
  V12 := HashRotR64(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR64(V4 xor V8, 63);
  V1 := V1 + V5 + M4;
  V13 := HashRotR64(V13 xor V1, 32);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 24);
  V1 := V1 + V5 + M8;
  V13 := HashRotR64(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR64(V5 xor V9, 63);
  V2 := V2 + V6 + M9;
  V14 := HashRotR64(V14 xor V2, 32);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 24);
  V2 := V2 + V6 + M15;
  V14 := HashRotR64(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR64(V6 xor V10, 63);
  V3 := V3 + V7 + M13;
  V15 := HashRotR64(V15 xor V3, 32);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 24);
  V3 := V3 + V7 + M6;
  V15 := HashRotR64(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR64(V7 xor V11, 63);
  V0 := V0 + V5 + M1;
  V15 := HashRotR64(V15 xor V0, 32);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 24);
  V0 := V0 + V5 + M12;
  V15 := HashRotR64(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR64(V5 xor V10, 63);
  V1 := V1 + V6 + M0;
  V12 := HashRotR64(V12 xor V1, 32);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 24);
  V1 := V1 + V6 + M2;
  V12 := HashRotR64(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR64(V6 xor V11, 63);
  V2 := V2 + V7 + M11;
  V13 := HashRotR64(V13 xor V2, 32);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 24);
  V2 := V2 + V7 + M7;
  V13 := HashRotR64(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR64(V7 xor V8, 63);
  V3 := V3 + V4 + M5;
  V14 := HashRotR64(V14 xor V3, 32);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 24);
  V3 := V3 + V4 + M3;
  V14 := HashRotR64(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR64(V4 xor V9, 63);
  LS[0] := LS[0] xor V0 xor V8;
  LS[1] := LS[1] xor V1 xor V9;
  LS[2] := LS[2] xor V2 xor V10;
  LS[3] := LS[3] xor V3 xor V11;
  LS[4] := LS[4] xor V4 xor V12;
  LS[5] := LS[5] xor V5 xor V13;
  LS[6] := LS[6] xor V6 xor V14;
  LS[7] := LS[7] xor V7 xor V15;
end;

procedure Blake2sCompressScalar(AState, AMsg, ACounterFlags, AIV: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
var
  LS: PUInt32;
  LM: PUInt32;
  LC: PUInt32;
  LI: PUInt32;
  V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14, V15: UInt32;
  M0, M1, M2, M3, M4, M5, M6, M7, M8, M9, M10, M11, M12, M13, M14, M15: UInt32;
begin
  LS := PUInt32(AState);
  LM := PUInt32(AMsg);
  LC := PUInt32(ACounterFlags);
  LI := PUInt32(AIV);
  M0 := LM[0];
  M1 := LM[1];
  M2 := LM[2];
  M3 := LM[3];
  M4 := LM[4];
  M5 := LM[5];
  M6 := LM[6];
  M7 := LM[7];
  M8 := LM[8];
  M9 := LM[9];
  M10 := LM[10];
  M11 := LM[11];
  M12 := LM[12];
  M13 := LM[13];
  M14 := LM[14];
  M15 := LM[15];
  V0 := LS[0];
  V1 := LS[1];
  V2 := LS[2];
  V3 := LS[3];
  V4 := LS[4];
  V5 := LS[5];
  V6 := LS[6];
  V7 := LS[7];
  V8 := LI[0];
  V9 := LI[1];
  V10 := LI[2];
  V11 := LI[3];
  V12 := LI[4] xor LC[0];
  V13 := LI[5] xor LC[1];
  V14 := LI[6] xor LC[2];
  V15 := LI[7] xor LC[3];
  // 라운드 0
  V0 := V0 + V4 + M0;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M1;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M2;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M3;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M4;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M5;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M6;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M7;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M8;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M9;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M10;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M11;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M12;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M13;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M14;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M15;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 1
  V0 := V0 + V4 + M14;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M10;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M4;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M8;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M9;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M15;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M13;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M6;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M1;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M12;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M0;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M2;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M11;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M7;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M5;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M3;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 2
  V0 := V0 + V4 + M11;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M8;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M12;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M0;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M5;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M2;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M15;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M13;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M10;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M14;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M3;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M6;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M7;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M1;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M9;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M4;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 3
  V0 := V0 + V4 + M7;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M9;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M3;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M1;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M13;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M12;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M11;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M14;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M2;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M6;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M5;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M10;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M4;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M0;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M15;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M8;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 4
  V0 := V0 + V4 + M9;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M0;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M5;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M7;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M2;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M4;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M10;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M15;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M14;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M1;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M11;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M12;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M6;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M8;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M3;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M13;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 5
  V0 := V0 + V4 + M2;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M12;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M6;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M10;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M0;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M11;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M8;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M3;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M4;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M13;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M7;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M5;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M15;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M14;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M1;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M9;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 6
  V0 := V0 + V4 + M12;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M5;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M1;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M15;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M14;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M13;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M4;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M10;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M0;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M7;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M6;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M3;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M9;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M2;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M8;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M11;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 7
  V0 := V0 + V4 + M13;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M11;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M7;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M14;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M12;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M1;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M3;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M9;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M5;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M0;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M15;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M4;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M8;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M6;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M2;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M10;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 8
  V0 := V0 + V4 + M6;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M15;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M14;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M9;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M11;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M3;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M0;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M8;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M12;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M2;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M13;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M7;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M1;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M4;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M10;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M5;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 9
  V0 := V0 + V4 + M10;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M2;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M8;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M4;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M7;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M6;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M1;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M5;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M15;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M11;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M9;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M14;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M3;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M12;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M13;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M0;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  LS[0] := LS[0] xor V0 xor V8;
  LS[1] := LS[1] xor V1 xor V9;
  LS[2] := LS[2] xor V2 xor V10;
  LS[3] := LS[3] xor V3 xor V11;
  LS[4] := LS[4] xor V4 xor V12;
  LS[5] := LS[5] xor V5 xor V13;
  LS[6] := LS[6] xor V6 xor V14;
  LS[7] := LS[7] xor V7 xor V15;
end;

{$IF Defined(CPUX64)}
procedure Blake2bCompressSse2(AState, AMsg, ACounterFlags, AIV: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE2b.Sse2.x64.inc}
end;

procedure Blake2bCompressSsse3K(AState, AMsg, ACounterFlags, AIV, AMasks: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE2b.Ssse3.x64.inc}
end;

procedure Blake2bCompressAvx2K(AState, AMsg, ACounterFlags, AIV, AMasks: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE2b.Avx2.x64.inc}
end;

procedure Blake2bCompressSsse3(AState, AMsg, ACounterFlags, AIV: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
begin
  Blake2bCompressSsse3K(AState, AMsg, ACounterFlags, AIV, @BLAKE2B_ROT_MASKS);
end;

procedure Blake2bCompressAvx2(AState, AMsg, ACounterFlags, AIV: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
begin
  Blake2bCompressAvx2K(AState, AMsg, ACounterFlags, AIV, @BLAKE2B_ROT_MASKS);
end;

procedure Blake2sCompressSse2(AState, AMsg, ACounterFlags, AIV: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE2s.Sse2.x64.inc}
end;

procedure Blake2sCompressSsse3K(AState, AMsg, ACounterFlags, AIV, AMasks: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE2s.Ssse3.x64.inc}
end;

procedure Blake2sCompressSsse3(AState, AMsg, ACounterFlags, AIV: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
begin
  Blake2sCompressSsse3K(AState, AMsg, ACounterFlags, AIV, @BLAKE2S_ROT_MASKS);
end;
{$IFEND}

// 커널 선택(64MB, Zen3): BLAKE2b 스칼라 420·SSE2 970·SSSE3 1220·AVX2 1290 MB/s, BLAKE2s 스칼라 278·SSE2 656·SSSE3 800 MB/s.
// BLAKE2s 의 AVX 커널은 SSSE3 와 같아(800) 가져오지 않았다.
procedure SelectBlake2;
{$IF Defined(CPUX64)}
var
  LF: THashCpuFeatures;
{$IFEND}
begin
  GCompressB := Blake2bCompressScalar;
  GCompressS := Blake2sCompressScalar;
{$IF Defined(CPUX64)}
  LF := HashCpuFeatures;
  if hcSSSE3 in LF then
  begin
    GCompressB := Blake2bCompressSsse3;
    GCompressS := Blake2sCompressSsse3;
    if hcAVX2 in LF then
    begin
      GCompressB := Blake2bCompressAvx2;
    end;
  end
  else
  begin
    if hcSSE2 in LF then
    begin
      GCompressB := Blake2bCompressSse2;
      GCompressS := Blake2sCompressSse2;
    end;
  end;
{$IFEND}
end;

{ TBLAKE2b }

procedure TBLAKE2b.Init(ADigestLen: Integer);
begin
  InitKeyed(Self, 0, ADigestLen);
end;

procedure TBLAKE2b.InitKeyed(const AKey; AKeyLen: Integer; ADigestLen: Integer);
var
  LBlock: array[0..127] of Byte;
  I: Integer;
begin
  if (ADigestLen < 1) or (ADigestLen > 64) or (AKeyLen < 0) or (AKeyLen > 64) then
  begin
    Error(reRangeError);
  end;

  for I := 0 to 7 do
  begin
    FState[I] := BLAKE2B_IV[I];
  end;

  // 매개변수 블록의 첫 워드: 다이제스트 길이 | 키 길이 << 8 | fanout 1 | depth 1
  FState[0] := FState[0] xor UInt64($01010000 or (Cardinal(AKeyLen) shl 8) or Cardinal(ADigestLen));
  FT0 := 0;
  FT1 := 0;
  FBufLen := 0;
  FDigestLen := ADigestLen;
  FillChar(FBuffer, SizeOf(FBuffer), 0);
  if AKeyLen > 0 then
  begin
    // 키는 0 으로 채운 첫 블록 하나로 들어간다.
    FillChar(LBlock, SizeOf(LBlock), 0);
    Move(AKey, LBlock[0], AKeyLen);
    Update(LBlock[0], 128);
    HashWipe(LBlock, SizeOf(LBlock));
  end;
end;

procedure TBLAKE2b.Compress(ABlock: PByte; ALast: Boolean);
var
  LCounterFlags: array[0..3] of UInt64;
begin
  LCounterFlags[0] := FT0;
  LCounterFlags[1] := FT1;
  if ALast then
  begin
    LCounterFlags[2] := UInt64(not UInt64(0));
  end
  else
  begin
    LCounterFlags[2] := 0;
  end;

  LCounterFlags[3] := 0;
  GCompressB(@FState[0], ABlock, @LCounterFlags[0], @BLAKE2B_IV[0]);
end;

procedure TBLAKE2b.Update(const AData; ALen: NativeInt);
var
  LSrc: PByte;
  LNeed: NativeInt;
begin
  if ALen <= 0 then
  begin
    Exit;
  end;

  LSrc := @AData;
  // 주의: 마지막 블록은 종료 플래그와 함께 압축해야 하므로 꽉 찬 블록도 다음 입력이 올 때까지 버퍼에 남긴다.
  if FBufLen + ALen <= 128 then
  begin
    Move(LSrc^, FBuffer[FBufLen], ALen);
    Inc(FBufLen, ALen);
    Exit;
  end;

  if FBufLen > 0 then
  begin
    LNeed := 128 - FBufLen;
    Move(LSrc^, FBuffer[FBufLen], LNeed);
    Inc(LSrc, LNeed);
    Dec(ALen, LNeed);
    IncCounterB(FT0, FT1, 128);
    Compress(@FBuffer[0], False);
    FBufLen := 0;
  end;

  while ALen > 128 do
  begin
    IncCounterB(FT0, FT1, 128);
    Compress(LSrc, False);
    Inc(LSrc, 128);
    Dec(ALen, 128);
  end;

  Move(LSrc^, FBuffer[0], ALen);
  FBufLen := Integer(ALen);
end;

procedure TBLAKE2b.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

procedure TBLAKE2b.FinalTo(var ADigest);
begin
  IncCounterB(FT0, FT1, FBufLen);
  FillChar(FBuffer[FBufLen], 128 - FBufLen, 0);
  Compress(@FBuffer[0], True);
  Move(FState[0], ADigest, FDigestLen);
  HashWipe(Self, SizeOf(Self));
end;

function TBLAKE2b.Final: TArray<Byte>;
begin
  SetLength(Result, FDigestLen);
  FinalTo(Result[0]);
end;

function TBLAKE2b.DigestLen: Integer;
begin
  Result := FDigestLen;
end;

class function TBLAKE2b.Hash(const AData; ALen: NativeInt; ADigestLen: Integer): TArray<Byte>;
var
  LCtx: TBLAKE2b;
begin
  LCtx.Init(ADigestLen);
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TBLAKE2b.HashBytes(const AData: TArray<Byte>; ADigestLen: Integer): TArray<Byte>;
var
  LCtx: TBLAKE2b;
begin
  LCtx.Init(ADigestLen);
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

class function TBLAKE2b.HashKeyed(const AKey: TArray<Byte>; const AData: TArray<Byte>; ADigestLen: Integer): TArray<Byte>;
var
  LCtx: TBLAKE2b;
begin
  if Length(AKey) = 0 then
  begin
    LCtx.Init(ADigestLen);
  end
  else
  begin
    LCtx.InitKeyed(AKey[0], Integer(Length(AKey)), ADigestLen);
  end;

  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ TBLAKE2s }

procedure TBLAKE2s.Init(ADigestLen: Integer);
begin
  InitKeyed(Self, 0, ADigestLen);
end;

procedure TBLAKE2s.InitKeyed(const AKey; AKeyLen: Integer; ADigestLen: Integer);
var
  LBlock: array[0..63] of Byte;
  I: Integer;
begin
  if (ADigestLen < 1) or (ADigestLen > 32) or (AKeyLen < 0) or (AKeyLen > 32) then
  begin
    Error(reRangeError);
  end;

  for I := 0 to 7 do
  begin
    FState[I] := BLAKE2S_IV[I];
  end;

  // 매개변수 블록의 첫 워드: 다이제스트 길이 | 키 길이 << 8 | fanout 1 | depth 1
  FState[0] := FState[0] xor UInt32($01010000 or (Cardinal(AKeyLen) shl 8) or Cardinal(ADigestLen));
  FT0 := 0;
  FT1 := 0;
  FBufLen := 0;
  FDigestLen := ADigestLen;
  FillChar(FBuffer, SizeOf(FBuffer), 0);
  if AKeyLen > 0 then
  begin
    // 키는 0 으로 채운 첫 블록 하나로 들어간다.
    FillChar(LBlock, SizeOf(LBlock), 0);
    Move(AKey, LBlock[0], AKeyLen);
    Update(LBlock[0], 64);
    HashWipe(LBlock, SizeOf(LBlock));
  end;
end;

procedure TBLAKE2s.Compress(ABlock: PByte; ALast: Boolean);
var
  LCounterFlags: array[0..3] of UInt32;
begin
  LCounterFlags[0] := FT0;
  LCounterFlags[1] := FT1;
  if ALast then
  begin
    LCounterFlags[2] := UInt32(not UInt32(0));
  end
  else
  begin
    LCounterFlags[2] := 0;
  end;

  LCounterFlags[3] := 0;
  GCompressS(@FState[0], ABlock, @LCounterFlags[0], @BLAKE2S_IV[0]);
end;

procedure TBLAKE2s.Update(const AData; ALen: NativeInt);
var
  LSrc: PByte;
  LNeed: NativeInt;
begin
  if ALen <= 0 then
  begin
    Exit;
  end;

  LSrc := @AData;
  // 주의: 마지막 블록은 종료 플래그와 함께 압축해야 하므로 꽉 찬 블록도 다음 입력이 올 때까지 버퍼에 남긴다.
  if FBufLen + ALen <= 64 then
  begin
    Move(LSrc^, FBuffer[FBufLen], ALen);
    Inc(FBufLen, ALen);
    Exit;
  end;

  if FBufLen > 0 then
  begin
    LNeed := 64 - FBufLen;
    Move(LSrc^, FBuffer[FBufLen], LNeed);
    Inc(LSrc, LNeed);
    Dec(ALen, LNeed);
    IncCounterS(FT0, FT1, 64);
    Compress(@FBuffer[0], False);
    FBufLen := 0;
  end;

  while ALen > 64 do
  begin
    IncCounterS(FT0, FT1, 64);
    Compress(LSrc, False);
    Inc(LSrc, 64);
    Dec(ALen, 64);
  end;

  Move(LSrc^, FBuffer[0], ALen);
  FBufLen := Integer(ALen);
end;

procedure TBLAKE2s.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

procedure TBLAKE2s.FinalTo(var ADigest);
begin
  IncCounterS(FT0, FT1, FBufLen);
  FillChar(FBuffer[FBufLen], 64 - FBufLen, 0);
  Compress(@FBuffer[0], True);
  Move(FState[0], ADigest, FDigestLen);
  HashWipe(Self, SizeOf(Self));
end;

function TBLAKE2s.Final: TArray<Byte>;
begin
  SetLength(Result, FDigestLen);
  FinalTo(Result[0]);
end;

function TBLAKE2s.DigestLen: Integer;
begin
  Result := FDigestLen;
end;

class function TBLAKE2s.Hash(const AData; ALen: NativeInt; ADigestLen: Integer): TArray<Byte>;
var
  LCtx: TBLAKE2s;
begin
  LCtx.Init(ADigestLen);
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TBLAKE2s.HashBytes(const AData: TArray<Byte>; ADigestLen: Integer): TArray<Byte>;
var
  LCtx: TBLAKE2s;
begin
  LCtx.Init(ADigestLen);
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

class function TBLAKE2s.HashKeyed(const AKey: TArray<Byte>; const AData: TArray<Byte>; ADigestLen: Integer): TArray<Byte>;
var
  LCtx: TBLAKE2s;
begin
  if Length(AKey) = 0 then
  begin
    LCtx.Init(ADigestLen);
  end
  else
  begin
    LCtx.InitKeyed(AKey[0], Integer(Length(AKey)), ADigestLen);
  end;

  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

initialization
  HashRegisterSelector(SelectBlake2);

end.
