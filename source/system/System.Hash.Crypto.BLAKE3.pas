/// <summary>
///   BLAKE3: hash, keyed hash (MAC), key derivation (derive_key) and arbitrary-length output (XOF). Cryptographic.
/// </summary>
/// <remarks>
///   Adapted from HlpBlake3 (tree and chunk state) and the x86-64 kernels of HlpBlake3X86Backend of HashLib4Pascal
///   (MIT, source/system/LICENSE-HashLib4Pascal.txt): compression SSE2/SSSE3/AVX, and many chunks at once Hash4
///   SSE2/SSSE3 and Hash8 AVX2. The scalar compression unrolls the rounds and message permutation into local
///   variables.
/// </remarks>
unit System.Hash.Crypto.BLAKE3;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

type
  /// <summary>
  ///   BLAKE3 streaming calculator (value type). One of Init, InitKeyed, InitDeriveKey → Update (many) → Final or
  ///   FinalTo.
  /// </summary>
  /// <remarks>Has no managed fields, so assignment or Move duplicates it as is (about 1.9KB).</remarks>
  TBLAKE3 = record
  strict private
    FKey: array[0..7] of UInt32;
    FFlags: UInt32;
    FCV: array[0..7] of UInt32;
    FBlock: array[0..63] of Byte;
    FBlockLen: Integer;
    FBlocksCompressed: Integer;
    FChunkCounter: UInt64;
    FStack: array[0..53, 0..7] of UInt32;
    FStackLen: Integer;
    procedure Start(const AKey; AFlags: UInt32);
    procedure ChunkUpdate(AData: PByte; ALen: Integer);
    function ChunkLen: Integer;
    procedure PushChunkCV(ACV: PUInt32; ATotalChunks: UInt64);
    procedure FinishChunkCV(ACV: PUInt32);
  public
    /// <summary>Initializes as an unkeyed hash.</summary>
    procedure Init;
    /// <summary>Initializes as a hash keyed with a 32-byte key (MAC).</summary>
    procedure InitKeyed(const AKey: TDigest32);
    /// <summary>Initializes in key derivation mode. AContext is a fixed string naming the application and purpose (UTF-8
    ///   bytes); then feed the key material with Update.</summary>
    procedure InitDeriveKey(const AContext; AContextLen: NativeInt);
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Produces a 32-byte digest. Init is needed before reuse.</summary>
    function Final: TDigest32;
    /// <summary>Writes ALen output bytes (any length, XOF) to AOut. The first 32 equal Final. Init is needed to reuse.</summary>
    procedure FinalTo(var AOut; ALen: NativeInt);
    /// <summary>BLAKE3 of a memory block (no key, 32 bytes).</summary>
    class function Hash(const AData; ALen: NativeInt): TDigest32; static;
    /// <summary>BLAKE3 of a byte array (no key, 32 bytes).</summary>
    class function HashBytes(const AData: TArray<Byte>): TDigest32; static;
  end;

implementation

type
  TBlake3CompressProc = procedure(AState, AMsg, ACV, ACounterFlags: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
  TBlake3HashManyProc = procedure(AInput, AKey, AOut: Pointer; ANumChunks: Int32; ACounter: UInt64; AFlags: UInt32);

const
  BLAKE3_IV: array[0..7] of UInt32 = ($6A09E667, $BB67AE85, $3C6EF372, $A54FF53A, $510E527F, $9B05688C, $1F83D9AB, $5BE0CD19);
  CHUNK_LEN = 1024;
  FLAG_CHUNK_START = 1;
  FLAG_CHUNK_END = 2;
  FLAG_PARENT = 4;
  FLAG_ROOT = 8;
  FLAG_KEYED_HASH = 16;
  FLAG_DERIVE_KEY_CONTEXT = 32;
  FLAG_DERIVE_KEY_MATERIAL = 64;
  // 한 번에 HashMany 로 넘기는 최대 청크 수(AVX2 커널 폭).
  MAX_PARALLEL = 8;

{$IF Defined(CPUX64)}
  // 회전을 바이트 셔플 하나로 하는 pshufb 마스크(공식 BLAKE3 구현의 ROT16/ROT8 과 같은 상수).
  BLAKE3_ROT_MASKS: array[0..7] of UInt64 = (
    UInt64($0504070601000302), UInt64($0D0C0F0E09080B0A),
    UInt64($0504070601000302), UInt64($0D0C0F0E09080B0A),
    UInt64($0407060500030201), UInt64($0C0F0E0D080B0A09),
    UInt64($0407060500030201), UInt64($0C0F0E0D080B0A09));
{$IFEND}

var
  GCompress: TBlake3CompressProc;
  GHashMany: TBlake3HashManyProc;
  GParallel: Integer;

procedure Blake3CompressScalar(AState, AMsg, ACV, ACounterFlags: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
var
  LS: PUInt32;
  LM: PUInt32;
  LC: PUInt32;
  LF: PUInt32;
  V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14, V15: UInt32;
  M0, M1, M2, M3, M4, M5, M6, M7, M8, M9, M10, M11, M12, M13, M14, M15: UInt32;
begin
  LS := PUInt32(AState);
  LM := PUInt32(AMsg);
  LC := PUInt32(ACV);
  LF := PUInt32(ACounterFlags);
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
  V0 := LC[0];
  V1 := LC[1];
  V2 := LC[2];
  V3 := LC[3];
  V4 := LC[4];
  V5 := LC[5];
  V6 := LC[6];
  V7 := LC[7];
  V8 := BLAKE3_IV[0];
  V9 := BLAKE3_IV[1];
  V10 := BLAKE3_IV[2];
  V11 := BLAKE3_IV[3];
  V12 := LF[0];
  V13 := LF[1];
  V14 := LF[2];
  V15 := LF[3];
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
  V0 := V0 + V4 + M2;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M6;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M3;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M10;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M7;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M0;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M4;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M13;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M1;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M11;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M12;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M5;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M9;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M14;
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
  // 라운드 2
  V0 := V0 + V4 + M3;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M4;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M10;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M12;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M13;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M2;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M7;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M14;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M6;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M5;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M9;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M0;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M11;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M15;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M8;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M1;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 3
  V0 := V0 + V4 + M10;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M7;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M12;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M9;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M14;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M3;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M13;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M15;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M4;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M0;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M11;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M2;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M5;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M8;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M1;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M6;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 4
  V0 := V0 + V4 + M12;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M13;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M9;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M11;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M15;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M10;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M14;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M8;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M7;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M2;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M5;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M3;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M0;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M1;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M6;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M4;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 5
  V0 := V0 + V4 + M9;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M14;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M11;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M5;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M8;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M12;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M15;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M1;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M13;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M3;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M0;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M10;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M2;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M6;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M4;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M7;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  // 라운드 6
  V0 := V0 + V4 + M11;
  V12 := HashRotR32(V12 xor V0, 16);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 12);
  V0 := V0 + V4 + M15;
  V12 := HashRotR32(V12 xor V0, 8);
  V8 := V8 + V12;
  V4 := HashRotR32(V4 xor V8, 7);
  V1 := V1 + V5 + M5;
  V13 := HashRotR32(V13 xor V1, 16);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 12);
  V1 := V1 + V5 + M0;
  V13 := HashRotR32(V13 xor V1, 8);
  V9 := V9 + V13;
  V5 := HashRotR32(V5 xor V9, 7);
  V2 := V2 + V6 + M1;
  V14 := HashRotR32(V14 xor V2, 16);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 12);
  V2 := V2 + V6 + M9;
  V14 := HashRotR32(V14 xor V2, 8);
  V10 := V10 + V14;
  V6 := HashRotR32(V6 xor V10, 7);
  V3 := V3 + V7 + M8;
  V15 := HashRotR32(V15 xor V3, 16);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 12);
  V3 := V3 + V7 + M6;
  V15 := HashRotR32(V15 xor V3, 8);
  V11 := V11 + V15;
  V7 := HashRotR32(V7 xor V11, 7);
  V0 := V0 + V5 + M14;
  V15 := HashRotR32(V15 xor V0, 16);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 12);
  V0 := V0 + V5 + M10;
  V15 := HashRotR32(V15 xor V0, 8);
  V10 := V10 + V15;
  V5 := HashRotR32(V5 xor V10, 7);
  V1 := V1 + V6 + M2;
  V12 := HashRotR32(V12 xor V1, 16);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 12);
  V1 := V1 + V6 + M12;
  V12 := HashRotR32(V12 xor V1, 8);
  V11 := V11 + V12;
  V6 := HashRotR32(V6 xor V11, 7);
  V2 := V2 + V7 + M3;
  V13 := HashRotR32(V13 xor V2, 16);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 12);
  V2 := V2 + V7 + M4;
  V13 := HashRotR32(V13 xor V2, 8);
  V8 := V8 + V13;
  V7 := HashRotR32(V7 xor V8, 7);
  V3 := V3 + V4 + M7;
  V14 := HashRotR32(V14 xor V3, 16);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 12);
  V3 := V3 + V4 + M13;
  V14 := HashRotR32(V14 xor V3, 8);
  V9 := V9 + V14;
  V4 := HashRotR32(V4 xor V9, 7);
  LS[0] := V0 xor V8;
  LS[1] := V1 xor V9;
  LS[2] := V2 xor V10;
  LS[3] := V3 xor V11;
  LS[4] := V4 xor V12;
  LS[5] := V5 xor V13;
  LS[6] := V6 xor V14;
  LS[7] := V7 xor V15;
  LS[8] := V8 xor LC[0];
  LS[9] := V9 xor LC[1];
  LS[10] := V10 xor LC[2];
  LS[11] := V11 xor LC[3];
  LS[12] := V12 xor LC[4];
  LS[13] := V13 xor LC[5];
  LS[14] := V14 xor LC[6];
  LS[15] := V15 xor LC[7];
end;

procedure Blake3HashManyScalar(AInput, AKey, AOut: Pointer; ANumChunks: Int32; ACounter: UInt64; AFlags: UInt32);
var
  LChunk: Integer;
  LBlock: Integer;
  LCV: array[0..7] of UInt32;
  LState: array[0..15] of UInt32;
  LCounterFlags: array[0..3] of UInt32;
  LIn: PByte;
  LOut: PByte;
begin
  LIn := AInput;
  LOut := AOut;
  for LChunk := 0 to ANumChunks - 1 do
  begin
    Move(AKey^, LCV[0], 32);
    for LBlock := 0 to 15 do
    begin
      LCounterFlags[0] := UInt32(ACounter);
      LCounterFlags[1] := UInt32(ACounter shr 32);
      LCounterFlags[2] := 64;
      LCounterFlags[3] := AFlags;
      if LBlock = 0 then
      begin
        LCounterFlags[3] := LCounterFlags[3] or FLAG_CHUNK_START;
      end;

      if LBlock = 15 then
      begin
        LCounterFlags[3] := LCounterFlags[3] or FLAG_CHUNK_END;
      end;

      GCompress(@LState[0], LIn, @LCV[0], @LCounterFlags[0]);
      Move(LState[0], LCV[0], 32);
      Inc(LIn, 64);
    end;

    Move(LCV[0], LOut^, 32);
    Inc(LOut, 32);
    Inc(ACounter);
  end;
end;

{$IF Defined(CPUX64)}
procedure Blake3CompressSse2(AState, AMsg, ACV, ACounterFlags: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE3.CompressSse2.x64.inc}
end;

procedure Blake3CompressSsse3K(AState, AMsg, ACV, ACounterFlags, AMasks: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE3.CompressSsse3.x64.inc}
end;

procedure Blake3CompressAvxK(AState, AMsg, ACV, ACounterFlags, AMasks: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE3.CompressAvx.x64.inc}
end;

procedure Blake3Hash4Sse2(AInput, AKey, AOut: Pointer; ANumChunks: Int32; ACounter: UInt64; AFlags: UInt32); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE3.Hash4Sse2.x64.inc}
end;

procedure Blake3Hash4Ssse3(AInput, AKey, AOut: Pointer; ANumChunks: Int32; ACounter: UInt64; AFlags: UInt32;
  AMasks: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE3.Hash4Ssse3.x64.inc}
end;

procedure Blake3Hash8Avx2(AInput, AKey, AOut: Pointer; ANumChunks: Int32; ACounter: UInt64; AFlags: UInt32;
  AMasks: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.BLAKE3.Hash8Avx2.x64.inc}
end;

procedure Blake3CompressSsse3(AState, AMsg, ACV, ACounterFlags: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
begin
  Blake3CompressSsse3K(AState, AMsg, ACV, ACounterFlags, @BLAKE3_ROT_MASKS);
end;

procedure Blake3CompressAvx(AState, AMsg, ACV, ACounterFlags: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
begin
  Blake3CompressAvxK(AState, AMsg, ACV, ACounterFlags, @BLAKE3_ROT_MASKS);
end;

procedure Blake3HashManySse2(AInput, AKey, AOut: Pointer; ANumChunks: Int32; ACounter: UInt64; AFlags: UInt32);
var
  LIn: PByte;
  LOut: PByte;
begin
  LIn := AInput;
  LOut := AOut;
  while ANumChunks >= 4 do
  begin
    Blake3Hash4Sse2(LIn, AKey, LOut, 4, ACounter, AFlags);
    Inc(LIn, 4 * CHUNK_LEN);
    Inc(LOut, 4 * 32);
    Inc(ACounter, 4);
    Dec(ANumChunks, 4);
  end;

  if ANumChunks > 0 then
  begin
    Blake3HashManyScalar(LIn, AKey, LOut, ANumChunks, ACounter, AFlags);
  end;
end;

procedure Blake3HashManySsse3(AInput, AKey, AOut: Pointer; ANumChunks: Int32; ACounter: UInt64; AFlags: UInt32);
var
  LIn: PByte;
  LOut: PByte;
begin
  LIn := AInput;
  LOut := AOut;
  while ANumChunks >= 4 do
  begin
    Blake3Hash4Ssse3(LIn, AKey, LOut, 4, ACounter, AFlags, @BLAKE3_ROT_MASKS);
    Inc(LIn, 4 * CHUNK_LEN);
    Inc(LOut, 4 * 32);
    Inc(ACounter, 4);
    Dec(ANumChunks, 4);
  end;

  if ANumChunks > 0 then
  begin
    Blake3HashManyScalar(LIn, AKey, LOut, ANumChunks, ACounter, AFlags);
  end;
end;

procedure Blake3HashManyAvx2(AInput, AKey, AOut: Pointer; ANumChunks: Int32; ACounter: UInt64; AFlags: UInt32);
var
  LIn: PByte;
  LOut: PByte;
begin
  LIn := AInput;
  LOut := AOut;
  while ANumChunks >= 8 do
  begin
    Blake3Hash8Avx2(LIn, AKey, LOut, 8, ACounter, AFlags, @BLAKE3_ROT_MASKS);
    Inc(LIn, 8 * CHUNK_LEN);
    Inc(LOut, 8 * 32);
    Inc(ACounter, 8);
    Dec(ANumChunks, 8);
  end;

  if ANumChunks > 0 then
  begin
    Blake3HashManySsse3(LIn, AKey, LOut, ANumChunks, ACounter, AFlags);
  end;
end;
{$IFEND}

// 64MB, Zen3: 스칼라 363·SSE2 1700·SSSE3 1990·AVX2(Hash8) 3250 MB/s.
procedure SelectBlake3;
{$IF Defined(CPUX64)}
var
  LF: THashCpuFeatures;
{$IFEND}
begin
  GCompress := Blake3CompressScalar;
  GHashMany := Blake3HashManyScalar;
  GParallel := 1;
{$IF Defined(CPUX64)}
  LF := HashCpuFeatures;
  if hcAVX2 in LF then
  begin
    GCompress := Blake3CompressAvx;
    GHashMany := Blake3HashManyAvx2;
    GParallel := 8;
  end
  else
  begin
    if hcSSSE3 in LF then
    begin
      GCompress := Blake3CompressSsse3;
      GHashMany := Blake3HashManySsse3;
      GParallel := 4;
    end
    else
    begin
      if hcSSE2 in LF then
      begin
        GCompress := Blake3CompressSse2;
        GHashMany := Blake3HashManySse2;
        GParallel := 4;
      end;
    end;
  end;
{$IFEND}
end;

// 부모 노드(왼쪽·오른쪽 자식 CV 를 한 블록으로)의 CV.
procedure ParentCV(ALeft, ARight, AKey: PUInt32; AFlags: UInt32; AOut: PUInt32);
var
  LBlock: array[0..15] of UInt32;
  LState: array[0..15] of UInt32;
  LCounterFlags: array[0..3] of UInt32;
begin
  Move(ALeft^, LBlock[0], 32);
  Move(ARight^, LBlock[8], 32);
  LCounterFlags[0] := 0;
  LCounterFlags[1] := 0;
  LCounterFlags[2] := 64;
  LCounterFlags[3] := AFlags or FLAG_PARENT;
  GCompress(@LState[0], @LBlock[0], AKey, @LCounterFlags[0]);
  Move(LState[0], AOut^, 32);
end;

{ TBLAKE3 }

procedure TBLAKE3.Start(const AKey; AFlags: UInt32);
begin
  FillChar(Self, SizeOf(Self), 0);
  Move(AKey, FKey[0], 32);
  Move(FKey[0], FCV[0], 32);
  FFlags := AFlags;
end;

procedure TBLAKE3.Init;
begin
  Start(BLAKE3_IV, 0);
end;

procedure TBLAKE3.InitKeyed(const AKey: TDigest32);
begin
  Start(AKey, FLAG_KEYED_HASH);
end;

procedure TBLAKE3.InitDeriveKey(const AContext; AContextLen: NativeInt);
var
  LContextKey: TDigest32;
begin
  // 1단계: 문맥 문자열을 DERIVE_KEY_CONTEXT 로 해시해 문맥 키를 얻는다. 2단계: 그 키로 키 재료를 해시한다.
  Start(BLAKE3_IV, FLAG_DERIVE_KEY_CONTEXT);
  Update(AContext, AContextLen);
  FinalTo(LContextKey, 32);
  Start(LContextKey, FLAG_DERIVE_KEY_MATERIAL);
  HashWipe(LContextKey, SizeOf(LContextKey));
end;

function TBLAKE3.ChunkLen: Integer;
begin
  Result := FBlocksCompressed * 64 + FBlockLen;
end;

procedure TBLAKE3.ChunkUpdate(AData: PByte; ALen: Integer);
var
  LTake: Integer;
  LState: array[0..15] of UInt32;
  LCounterFlags: array[0..3] of UInt32;
begin
  while ALen > 0 do
  begin
    // 꽉 찬 블록은 뒤에 입력이 더 있을 때만 압축한다 — 청크의 마지막 블록은 CHUNK_END 와 함께 나중에 압축한다.
    if FBlockLen = 64 then
    begin
      LCounterFlags[0] := UInt32(FChunkCounter);
      LCounterFlags[1] := UInt32(FChunkCounter shr 32);
      LCounterFlags[2] := 64;
      LCounterFlags[3] := FFlags;
      if FBlocksCompressed = 0 then
      begin
        LCounterFlags[3] := LCounterFlags[3] or FLAG_CHUNK_START;
      end;

      GCompress(@LState[0], @FBlock[0], @FCV[0], @LCounterFlags[0]);
      Move(LState[0], FCV[0], 32);
      Inc(FBlocksCompressed);
      FBlockLen := 0;
    end;

    LTake := 64 - FBlockLen;
    if LTake > ALen then
    begin
      LTake := ALen;
    end;

    Move(AData^, FBlock[FBlockLen], LTake);
    Inc(FBlockLen, LTake);
    Inc(AData, LTake);
    Dec(ALen, LTake);
  end;
end;

procedure TBLAKE3.FinishChunkCV(ACV: PUInt32);
var
  LState: array[0..15] of UInt32;
  LCounterFlags: array[0..3] of UInt32;
begin
  FillChar(FBlock[FBlockLen], 64 - FBlockLen, 0);
  LCounterFlags[0] := UInt32(FChunkCounter);
  LCounterFlags[1] := UInt32(FChunkCounter shr 32);
  LCounterFlags[2] := UInt32(FBlockLen);
  LCounterFlags[3] := FFlags or FLAG_CHUNK_END;
  if FBlocksCompressed = 0 then
  begin
    LCounterFlags[3] := LCounterFlags[3] or FLAG_CHUNK_START;
  end;

  GCompress(@LState[0], @FBlock[0], @FCV[0], @LCounterFlags[0]);
  Move(LState[0], ACV^, 32);
end;

procedure TBLAKE3.PushChunkCV(ACV: PUInt32; ATotalChunks: UInt64);
var
  LCV: array[0..7] of UInt32;
begin
  // 지금까지 끝난 청크 수(ATotalChunks)의 아래쪽 0 비트 수만큼 부모로 합친다(공식 구현의 게으른 병합).
  Move(ACV^, LCV[0], 32);
  while (ATotalChunks and 1) = 0 do
  begin
    Dec(FStackLen);
    ParentCV(@FStack[FStackLen, 0], @LCV[0], @FKey[0], FFlags, @LCV[0]);
    ATotalChunks := ATotalChunks shr 1;
  end;

  Move(LCV[0], FStack[FStackLen, 0], 32);
  Inc(FStackLen);
end;

procedure TBLAKE3.Update(const AData; ALen: NativeInt);
var
  LIn: PByte;
  LTake: NativeInt;
  LCV: array[0..7] of UInt32;
  LCVs: array[0..MAX_PARALLEL - 1, 0..7] of UInt32;
  LCount: Integer;
  I: Integer;
begin
  LIn := @AData;
  while ALen > 0 do
  begin
    // 청크가 꽉 찼고 입력이 더 있으면 그 청크를 닫아 트리에 넣는다.
    if ChunkLen = CHUNK_LEN then
    begin
      FinishChunkCV(@LCV[0]);
      Inc(FChunkCounter);
      PushChunkCV(@LCV[0], FChunkCounter);
      Move(FKey[0], FCV[0], 32);
      FBlockLen := 0;
      FBlocksCompressed := 0;
    end;

    // 청크 경계에서는 여러 청크를 한 번에 해시한다. 주의: 마지막 청크는 반드시 남긴다 — 그것이 루트 후보다.
    if (ChunkLen = 0) and (ALen > CHUNK_LEN) then
    begin
      if (ALen - 1) div CHUNK_LEN >= GParallel then
      begin
        LCount := GParallel;
      end
      else
      begin
        LCount := Integer((ALen - 1) div CHUNK_LEN);
      end;

      if LCount > 1 then
      begin
        GHashMany(LIn, @FKey[0], @LCVs[0, 0], LCount, FChunkCounter, FFlags);
        for I := 0 to LCount - 1 do
        begin
          Inc(FChunkCounter);
          PushChunkCV(@LCVs[I, 0], FChunkCounter);
        end;

        Inc(LIn, LCount * CHUNK_LEN);
        Dec(ALen, LCount * CHUNK_LEN);
        Continue;
      end;
    end;

    LTake := CHUNK_LEN - ChunkLen;
    if LTake > ALen then
    begin
      LTake := ALen;
    end;

    ChunkUpdate(LIn, Integer(LTake));
    Inc(LIn, LTake);
    Dec(ALen, LTake);
  end;
end;

procedure TBLAKE3.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

procedure TBLAKE3.FinalTo(var AOut; ALen: NativeInt);
var
  LRootCV: array[0..7] of UInt32;
  LRootBlock: array[0..15] of UInt32;
  LCounterFlags: array[0..3] of UInt32;
  LState: array[0..15] of UInt32;
  LCV: array[0..7] of UInt32;
  LOut: PByte;
  LTake: NativeInt;
  LCounter: UInt64;
  LIdx: Integer;
begin
  // 루트 노드를 정한다: 스택이 비었으면 지금 청크가 루트, 아니면 위로 부모를 합쳐 간다.
  FillChar(FBlock[FBlockLen], 64 - FBlockLen, 0);
  Move(FCV[0], LRootCV[0], 32);
  Move(FBlock[0], LRootBlock[0], 64);
  LCounterFlags[0] := UInt32(FChunkCounter);
  LCounterFlags[1] := UInt32(FChunkCounter shr 32);
  LCounterFlags[2] := UInt32(FBlockLen);
  LCounterFlags[3] := FFlags or FLAG_CHUNK_END;
  if FBlocksCompressed = 0 then
  begin
    LCounterFlags[3] := LCounterFlags[3] or FLAG_CHUNK_START;
  end;

  LIdx := FStackLen;
  while LIdx > 0 do
  begin
    Dec(LIdx);
    GCompress(@LState[0], @LRootBlock[0], @LRootCV[0], @LCounterFlags[0]);
    Move(LState[0], LCV[0], 32);
    Move(FStack[LIdx, 0], LRootBlock[0], 32);
    Move(LCV[0], LRootBlock[8], 32);
    Move(FKey[0], LRootCV[0], 32);
    LCounterFlags[0] := 0;
    LCounterFlags[1] := 0;
    LCounterFlags[2] := 64;
    LCounterFlags[3] := FFlags or FLAG_PARENT;
  end;

  LCounterFlags[3] := LCounterFlags[3] or FLAG_ROOT;
  LOut := @AOut;
  LCounter := 0;
  while ALen > 0 do
  begin
    LCounterFlags[0] := UInt32(LCounter);
    LCounterFlags[1] := UInt32(LCounter shr 32);
    GCompress(@LState[0], @LRootBlock[0], @LRootCV[0], @LCounterFlags[0]);
    LTake := 64;
    if LTake > ALen then
    begin
      LTake := ALen;
    end;

    Move(LState[0], LOut^, LTake);
    Inc(LOut, LTake);
    Dec(ALen, LTake);
    Inc(LCounter);
  end;

  HashWipe(LState, SizeOf(LState));
  HashWipe(LRootCV, SizeOf(LRootCV));
  HashWipe(LRootBlock, SizeOf(LRootBlock));
  HashWipe(Self, SizeOf(Self));
end;

function TBLAKE3.Final: TDigest32;
begin
  FinalTo(Result, 32);
end;

class function TBLAKE3.Hash(const AData; ALen: NativeInt): TDigest32;
var
  LCtx: TBLAKE3;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TBLAKE3.HashBytes(const AData: TArray<Byte>): TDigest32;
var
  LCtx: TBLAKE3;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

initialization
  HashRegisterSelector(SelectBlake3);

end.
