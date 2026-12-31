// =============================================================================
// System.Base64 - SSSE3 (pshufb) SIMD-accelerated Base64 encoder/decoder
//
// - Encode: SIMD (12 bytes -> 16 characters/iteration) + scalar tail. Both standard and URL-safe.
// - Decode: SIMD fast path (standard alphabet, 4-character blocks without whitespace) + authoritative scalar path.
//           The scalar path alone handles ignoring MIME whitespace / URL-safe / padding / input validation,
//           so bytes the SIMD cannot handle (or non-standard ones) are delegated to scalar at once.
// - Inline assembler provided for both x86 (32) and x64 (64). CPUs without SSSE3 fall back to pure scalar.
//
// Algorithm source: Wojciech Muła, "Base64 encoding/decoding with SIMD"
//                (pshufb-based lookup). The constant tables are taken as is from that technique.
//
// Note: since the SIMD core of this unit is hand-written assembler, before release be sure to
//   pass the bundled DUnitX tests (TestSCBase64) on the target build (Win64/Win32).
// =============================================================================
unit System.Base64;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

resourcestring
  SInvalidBase64Char = '잘못된 Base64 문자: $%.2x';

type
  /// <summary>Exception raised when invalid input is met during Base64 decoding.</summary>
  EBase64Error = class(Exception);

  /// <summary>
  /// Base64 encoder/decoder accelerated with SSSE3 SIMD. All methods are class methods and
  /// hold no state. SIMD availability is detected automatically at run time with CPUID.
  /// </summary>
  TBase64 = class
  strict private
    class var FAvx2Available: Boolean;
    class var FEnableSimd: Boolean;
    class var FSimdAvailable: Boolean;

    class constructor Create;
  public
    /// <summary>Encodes ASize bytes into ADst with SIMD (AVX2>SSSE3)+scalar dispatch. Writes exactly the encoded length
    /// into ADst (System.NetEncoding calls it per line).</summary>
    class procedure EncodeInto(ASrc: PByte; ASize: NativeInt; ADst: PByte; AUrlSafe, APadding: Boolean); static;
    /// <summary>Decodes into ADst and returns the output byte count. Warning: SIMD writes up to 16 bytes past the output
    /// end, so leave that much room in ADst. With AReserveTail=true the last 32 characters are processed by scalar so
    /// SIMD overrun does not cross a chunk boundary (safe for multithreading).</summary>
    class function DecodeInto(ASrc: PByte; ACount: NativeInt; ADst: PByte; AReserveTail: Boolean): NativeInt; static;
    /// <summary>Decodes a Base64 ASCII byte array. Whitespace/newlines are ignored (MIME).</summary>
    /// <param name="AAscii">Base64 character (ASCII) bytes</param>
    /// <returns>Decoded original bytes</returns>
    /// <exception cref="EBase64Error">Raised when a character outside the alphabet (other than whitespace) is met</exception>
    class function Decode(const AAscii: TBytes): TBytes; overload; static;

    /// <summary>Decodes a Base64 string. Whitespace/newlines are ignored (MIME).</summary>
    /// <param name="AText">Base64 string (standard or URL-safe, with or without padding)</param>
    /// <returns>Decoded original bytes</returns>
    /// <exception cref="EBase64Error">Raised when a character outside the alphabet (other than whitespace) is met</exception>
    class function Decode(const AText: string): TBytes; overload; static;

    /// <summary>Decodes Base64 ASCII bytes on multiple cores. Assumes **standard padded Base64** (no embedded
    /// whitespace, length a multiple of 4, padding only at the end). For other input use the single Decode.</summary>
    /// <param name="AAscii">Base64 ASCII bytes</param>
    /// <param name="AWorkers">Number of workers (0 means the CPU core count)</param>
    class function DecodeMT(const AAscii: TBytes; AWorkers: Integer = 0): TBytes; static;

    /// <summary>Encodes a byte array to a Base64 string.</summary>
    /// <param name="ABytes">Original bytes to encode</param>
    /// <param name="AUrlSafe">If true, uses the URL-safe alphabet (-_)</param>
    /// <param name="APadding">If true, adds '=' padding</param>
    /// <returns>Base64 string</returns>
    class function Encode(const ABytes: TBytes; AUrlSafe: Boolean = False; APadding: Boolean = True): string; static;

    /// <summary>Encodes a byte array to a Base64 ASCII byte array.</summary>
    /// <param name="ABytes">Original bytes to encode</param>
    /// <param name="AUrlSafe">If true, uses the URL-safe alphabet (-_)</param>
    /// <param name="APadding">If true, adds '=' padding</param>
    /// <returns>Byte array filled with Base64 characters (ASCII)</returns>
    class function EncodeToBytes(const ABytes: TBytes; AUrlSafe: Boolean = False; APadding: Boolean = True): TBytes; overload; static;

    /// <summary>Encodes a memory block to a Base64 ASCII byte array.</summary>
    /// <param name="AData">Start address of the original data</param>
    /// <param name="ASize">Length in bytes. 0 gives an empty result</param>
    /// <param name="AUrlSafe">If true, uses the URL-safe alphabet (-_)</param>
    /// <param name="APadding">If true, adds '=' padding</param>
    class function EncodeToBytes(const AData; ASize: NativeInt; AUrlSafe: Boolean = False; APadding: Boolean = True): TBytes; overload; static;

    /// <summary>Encodes a memory block in MIME format (CRLF line break every ACharsPerLine).</summary>
    /// <param name="AData">Start address of the original data</param>
    /// <param name="ASize">Length in bytes</param>
    /// <param name="ACharsPerLine">Base64 characters per line (0 means no line breaks). Default 76</param>
    /// <param name="AUrlSafe">If true, the URL-safe alphabet</param>
    /// <param name="APadding">If true, '=' padding</param>
    /// <returns>Base64 ASCII byte array with line breaks inserted (no line break after the last line)</returns>
    class function EncodeMimeToBytes(const AData; ASize: NativeInt; ACharsPerLine: Integer = 76; AUrlSafe: Boolean = False; APadding: Boolean = True): TBytes; overload; static;
    /// <summary>Encodes a byte array in MIME format.</summary>
    class function EncodeMimeToBytes(const ABytes: TBytes; ACharsPerLine: Integer = 76; AUrlSafe: Boolean = False; APadding: Boolean = True): TBytes; overload; static;

    /// <summary>Encodes a memory block on multiple cores (no line breaks). Faster than a single core for large input.</summary>
    /// <param name="AData">Start address of the original data</param>
    /// <param name="ASize">Length in bytes</param>
    /// <param name="AUrlSafe">If true, the URL-safe alphabet</param>
    /// <param name="APadding">If true, '=' padding</param>
    /// <param name="AWorkers">Number of workers (0 means the CPU core count). Small input takes the single path automatically</param>
    class function EncodeToBytesMT(const AData; ASize: NativeInt; AUrlSafe: Boolean = False; APadding: Boolean = True; AWorkers: Integer = 0): TBytes; overload; static;
    /// <summary>Encodes a byte array on multiple cores (no line breaks).</summary>
    class function EncodeToBytesMT(const ABytes: TBytes; AUrlSafe: Boolean = False; APadding: Boolean = True; AWorkers: Integer = 0): TBytes; overload; static;

    /// <summary>Whether the AVX2 SIMD path (256-bit) is usable on the current CPU/OS.</summary>
    class property Avx2Available: Boolean read FAvx2Available;
    /// <summary>Whether to use the SIMD path (default true). Set false to force scalar for benchmarking/debugging.</summary>
    class property EnableSimd: Boolean read FEnableSimd write FEnableSimd;
    /// <summary>Whether the SSSE3 SIMD path is usable on the current CPU.</summary>
    class property SimdAvailable: Boolean read FSimdAvailable;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Threading,
  System.Lang;
{$ENDREGION}

{$POINTERMATH ON}

{$REGION 'SIMD 상수 테이블 (16바이트, pshufb/연산용)'}
const
  // --- 인코드 ---
  // 입력 12바이트를 32비트 레인마다 [b1,b0,b2,b1] 형태로 재배치
  ENC_SHUF: array[0..15] of Byte = (1, 0, 2, 1, 4, 3, 5, 4, 7, 6, 8, 7, 10, 9, 11, 10);
  // 6비트 필드 추출용 마스크/승수 (dword 0x0FC0FC00 등을 LE 바이트로)
  ENC_MASK_A: array[0..15] of Byte = ($00, $FC, $C0, $0F, $00, $FC, $C0, $0F, $00, $FC, $C0, $0F, $00, $FC, $C0, $0F);
  ENC_MUL_A: array[0..15] of Byte  = ($40, $00, $00, $04, $40, $00, $00, $04, $40, $00, $00, $04, $40, $00, $00, $04);
  ENC_MASK_B: array[0..15] of Byte = ($F0, $03, $3F, $00, $F0, $03, $3F, $00, $F0, $03, $3F, $00, $F0, $03, $3F, $00);
  ENC_MUL_B: array[0..15] of Byte  = ($10, $00, $00, $01, $10, $00, $00, $01, $10, $00, $00, $01, $10, $00, $00, $01);
  ENC_SET51: array[0..15] of Byte  = (51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51);
  ENC_SET26: array[0..15] of Byte  = (26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26);
  ENC_SET13: array[0..15] of Byte  = (13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13);
  // 6비트값 -> ASCII 변환용 shift LUT (signed: -4=252, -19=237, -16=240, -17=239)
  ENC_LUT_STD: array[0..15] of Byte = (71, 252, 252, 252, 252, 252, 252, 252, 252, 252, 252, 237, 240, 65, 0, 0);
  ENC_LUT_URL: array[0..15] of Byte = (71, 252, 252, 252, 252, 252, 252, 252, 252, 252, 252, 239, 32, 65, 0, 0);

  // --- 디코드 ---
  DEC_MASK_0F: array[0..15] of Byte = (15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15);
  DEC_MASK_2F: array[0..15] of Byte = (47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47);
  DEC_LUT_LO: array[0..15] of Byte  = ($15, $11, $11, $11, $11, $11, $11, $11, $11, $11, $13, $1A, $1B, $1B, $1B, $1A);
  DEC_LUT_HI: array[0..15] of Byte  = ($10, $10, $01, $02, $04, $08, $04, $08, $10, $10, $10, $10, $10, $10, $10, $10);
  DEC_LUT_ROLL: array[0..15] of Byte = (0, 16, 19, 4, 191, 191, 185, 185, 0, 0, 0, 0, 0, 0, 0, 0);
  DEC_MERGE_AB: array[0..15] of Byte = ($40, $01, $40, $01, $40, $01, $40, $01, $40, $01, $40, $01, $40, $01, $40, $01);
  DEC_MERGE: array[0..15] of Byte    = ($00, $10, $01, $00, $00, $10, $01, $00, $00, $10, $01, $00, $00, $10, $01, $00);
  DEC_PACK: array[0..15] of Byte     = (2, 1, 0, 6, 5, 4, 10, 9, 8, 14, 13, 12, $80, $80, $80, $80);
{$ENDREGION}

{$REGION 'AVX2 상수 테이블 (32바이트, 16바이트 패턴을 양 레인에 복제)'}
const
  // 32바이트 로드 후 vpermd 로 lane0=바이트0..15 / lane1=바이트12..27 재배치
  PERMD_ENC: array[0..7] of Cardinal = (0, 1, 2, 3, 3, 4, 5, 6);
  // 디코드 후 양 레인의 유효 12바이트를 앞쪽 24바이트로 압축
  PERMD_DEC: array[0..7] of Cardinal = (0, 1, 2, 4, 5, 6, 7, 7);

  // --- 인코드 (16바이트 상수를 ×2 복제) ---
  ENC_SHUF32: array[0..31] of Byte = (
    1, 0, 2, 1, 4, 3, 5, 4, 7, 6, 8, 7, 10, 9, 11, 10,
    1, 0, 2, 1, 4, 3, 5, 4, 7, 6, 8, 7, 10, 9, 11, 10);
  ENC_MASK_A32: array[0..31] of Byte = (
    $00, $FC, $C0, $0F, $00, $FC, $C0, $0F, $00, $FC, $C0, $0F, $00, $FC, $C0, $0F,
    $00, $FC, $C0, $0F, $00, $FC, $C0, $0F, $00, $FC, $C0, $0F, $00, $FC, $C0, $0F);
  ENC_MUL_A32: array[0..31] of Byte = (
    $40, $00, $00, $04, $40, $00, $00, $04, $40, $00, $00, $04, $40, $00, $00, $04,
    $40, $00, $00, $04, $40, $00, $00, $04, $40, $00, $00, $04, $40, $00, $00, $04);
  ENC_MASK_B32: array[0..31] of Byte = (
    $F0, $03, $3F, $00, $F0, $03, $3F, $00, $F0, $03, $3F, $00, $F0, $03, $3F, $00,
    $F0, $03, $3F, $00, $F0, $03, $3F, $00, $F0, $03, $3F, $00, $F0, $03, $3F, $00);
  ENC_MUL_B32: array[0..31] of Byte = (
    $10, $00, $00, $01, $10, $00, $00, $01, $10, $00, $00, $01, $10, $00, $00, $01,
    $10, $00, $00, $01, $10, $00, $00, $01, $10, $00, $00, $01, $10, $00, $00, $01);
  ENC_SET51_32: array[0..31] of Byte = (
    51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51,
    51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51, 51);
  ENC_SET26_32: array[0..31] of Byte = (
    26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26,
    26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26);
  ENC_SET13_32: array[0..31] of Byte = (
    13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13,
    13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13);
  ENC_LUT_STD32: array[0..31] of Byte = (
    71, 252, 252, 252, 252, 252, 252, 252, 252, 252, 252, 237, 240, 65, 0, 0,
    71, 252, 252, 252, 252, 252, 252, 252, 252, 252, 252, 237, 240, 65, 0, 0);
  ENC_LUT_URL32: array[0..31] of Byte = (
    71, 252, 252, 252, 252, 252, 252, 252, 252, 252, 252, 239, 32, 65, 0, 0,
    71, 252, 252, 252, 252, 252, 252, 252, 252, 252, 252, 239, 32, 65, 0, 0);

  // --- 디코드 ---
  DEC_MASK0F_32: array[0..31] of Byte = (
    15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15,
    15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15);
  DEC_MASK2F_32: array[0..31] of Byte = (
    47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47,
    47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47, 47);
  DEC_LUTLO_32: array[0..31] of Byte = (
    $15, $11, $11, $11, $11, $11, $11, $11, $11, $11, $13, $1A, $1B, $1B, $1B, $1A,
    $15, $11, $11, $11, $11, $11, $11, $11, $11, $11, $13, $1A, $1B, $1B, $1B, $1A);
  DEC_LUTHI_32: array[0..31] of Byte = (
    $10, $10, $01, $02, $04, $08, $04, $08, $10, $10, $10, $10, $10, $10, $10, $10,
    $10, $10, $01, $02, $04, $08, $04, $08, $10, $10, $10, $10, $10, $10, $10, $10);
  DEC_LUTROLL_32: array[0..31] of Byte = (
    0, 16, 19, 4, 191, 191, 185, 185, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 16, 19, 4, 191, 191, 185, 185, 0, 0, 0, 0, 0, 0, 0, 0);
  DEC_MERGEAB_32: array[0..31] of Byte = (
    $40, $01, $40, $01, $40, $01, $40, $01, $40, $01, $40, $01, $40, $01, $40, $01,
    $40, $01, $40, $01, $40, $01, $40, $01, $40, $01, $40, $01, $40, $01, $40, $01);
  DEC_MERGE_32: array[0..31] of Byte = (
    $00, $10, $01, $00, $00, $10, $01, $00, $00, $10, $01, $00, $00, $10, $01, $00,
    $00, $10, $01, $00, $00, $10, $01, $00, $00, $10, $01, $00, $00, $10, $01, $00);
  DEC_PACK_32: array[0..31] of Byte = (
    2, 1, 0, 6, 5, 4, 10, 9, 8, 14, 13, 12, $80, $80, $80, $80,
    2, 1, 0, 6, 5, 4, 10, 9, 8, 14, 13, 12, $80, $80, $80, $80);
{$ENDREGION}

var
  // 스칼라 경로용 64바이트 알파벳 (init 에서 채움)
  GAlphabetStd: array[0..63] of Byte;
  GAlphabetUrl: array[0..63] of Byte;
  // 디코드 역변환 테이블: 0..63=sextet, -1=invalid, -2=공백, -3='='
  GReverse: array[0..255] of ShortInt;

const
  RV_INVALID = ShortInt(-1);
  RV_SPACE   = ShortInt(-2);
  RV_PAD     = ShortInt(-3);
  CRLF_BYTES: array[0..1] of Byte = (13, 10);

type
  // fused MIME 인코드 asm 과 공유하는 레코드. asm 이 필드 오프셋에 의존하므로 순서 고정:
  //   Win64: Src0 Dst8 Sep16 Len24 LineQuanta32 SepLen40 LineBytes48 QCount56
  //   Win32: Src0 Dst4 Sep8 Len12 LineQuanta16 SepLen20 LineBytes24 QCount28
  TFusedInfo = record
    Src: PByte;
    Dst: PByte;
    Sep: PByte;
    Len: NativeInt;
    LineQuanta: NativeInt;
    SepLen: NativeInt;
    LineBytes: NativeInt;
    QCount: NativeInt;   // 스크래치(현재 줄에 남은 quanta) — x86 에서 사용
  end;

{$REGION 'CPUID - SSSE3 판별'}
function HasSSSE3: Boolean; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$IFDEF CPUX64}
asm
  push  rbx
  mov   eax, 1
  cpuid
  shr   ecx, 9          // CPUID.01H:ECX.SSSE3[bit 9]
  mov   eax, ecx
  and   eax, 1
  pop   rbx
end;
{$ENDIF}
{$IFDEF CPUX86}
asm
  push  ebx
  mov   eax, 1
  cpuid
  shr   ecx, 9
  mov   eax, ecx
  and   eax, 1
  pop   ebx
end;
{$ENDIF}

// AVX2 + OSXSAVE + OS 의 YMM 상태 활성화까지 모두 확인 (xgetbv 는 db 바이트로 인코딩)
function HasAVX2: Boolean; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$IFDEF CPUX64}
asm
  push  rbx
  mov   eax, 1
  xor   ecx, ecx
  cpuid
  and   ecx, $18000000      // OSXSAVE(27) + AVX(28)
  cmp   ecx, $18000000
  jne   @@no
  xor   ecx, ecx
  db    $0F, $01, $D0       // xgetbv -> EDX:EAX = XCR0
  and   eax, 6              // XMM + YMM 상태 활성
  cmp   eax, 6
  jne   @@no
  mov   eax, 7
  xor   ecx, ecx
  cpuid
  test  ebx, $20            // leaf 7, EBX bit 5 = AVX2
  jz    @@no
  mov   al, 1
  jmp   @@out
@@no:
  xor   al, al
@@out:
  pop   rbx
end;
{$ENDIF}
{$IFDEF CPUX86}
asm
  push  ebx
  mov   eax, 1
  xor   ecx, ecx
  cpuid
  and   ecx, $18000000
  cmp   ecx, $18000000
  jne   @@no
  xor   ecx, ecx
  db    $0F, $01, $D0
  and   eax, 6
  cmp   eax, 6
  jne   @@no
  mov   eax, 7
  xor   ecx, ecx
  cpuid
  test  ebx, $20
  jz    @@no
  mov   al, 1
  jmp   @@out
@@no:
  xor   al, al
@@out:
  pop   ebx
end;
{$ENDIF}
{$ENDREGION}

{$REGION 'SIMD 인코드 코어'}
// 12바이트씩 소비하여 16문자씩 출력. 반환값 = 소비한 입력 바이트 수(12의 배수).
// ALut: 16바이트 shift LUT(표준 또는 URL).
function Base64EncodeSimd(ASrc: PByte; ASrcLen: NativeInt; ADst: PByte; ALut: PByte): NativeInt; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$IFDEF CPUX64}
// RCX=ASrc, RDX=ASrcLen, R8=ADst, R9=ALut, 반환 RAX
asm
  xor   rax, rax              // consumed
@@loop:
  cmp   rdx, 16
  jl    @@done
  movdqu xmm0, [rcx]          // in (16바이트 로드, 12 사용)
  movdqu xmm5, [rip + ENC_SHUF]
  pshufb xmm0, xmm5
  movdqa xmm1, xmm0
  movdqu xmm5, [rip + ENC_MASK_A]
  pand   xmm1, xmm5
  movdqu xmm5, [rip + ENC_MUL_A]
  pmulhuw xmm1, xmm5          // t1
  movdqu xmm5, [rip + ENC_MASK_B]
  pand   xmm0, xmm5
  movdqu xmm5, [rip + ENC_MUL_B]
  pmullw xmm0, xmm5           // t3
  por    xmm1, xmm0           // indices (6비트값)
  movdqa xmm2, xmm1
  movdqu xmm5, [rip + ENC_SET51]
  psubusb xmm2, xmm5          // result = subs(indices,51)
  movdqu xmm3, [rip + ENC_SET26]
  pcmpgtb xmm3, xmm1          // less = (26 > indices)
  movdqu xmm5, [rip + ENC_SET13]
  pand   xmm3, xmm5
  por    xmm2, xmm3
  movdqu xmm4, [r9]           // LUT
  pshufb xmm4, xmm2           // shift = LUT[result]
  paddb  xmm4, xmm1           // ASCII = shift + indices
  movdqu [r8], xmm4
  add   rcx, 12
  add   r8, 16
  add   rax, 12
  sub   rdx, 12
  jmp   @@loop
@@done:
end;
{$ENDIF}
{$IFDEF CPUX86}
// EAX=ASrc, EDX=ASrcLen, ECX=ADst, [stack]=ALut, 반환 EAX
asm
  push  esi
  push  edi
  push  ebx
  mov   esi, eax             // src
  mov   edi, ecx             // dst
  mov   ebx, ALut            // lut
  xor   eax, eax             // consumed (edx = remaining)
@@loop:
  cmp   edx, 16
  jl    @@done
  movdqu xmm0, [esi]
  movdqu xmm5, [ENC_SHUF]
  pshufb xmm0, xmm5
  movdqa xmm1, xmm0
  movdqu xmm5, [ENC_MASK_A]
  pand   xmm1, xmm5
  movdqu xmm5, [ENC_MUL_A]
  pmulhuw xmm1, xmm5
  movdqu xmm5, [ENC_MASK_B]
  pand   xmm0, xmm5
  movdqu xmm5, [ENC_MUL_B]
  pmullw xmm0, xmm5
  por    xmm1, xmm0
  movdqa xmm2, xmm1
  movdqu xmm5, [ENC_SET51]
  psubusb xmm2, xmm5
  movdqu xmm3, [ENC_SET26]
  pcmpgtb xmm3, xmm1
  movdqu xmm5, [ENC_SET13]
  pand   xmm3, xmm5
  por    xmm2, xmm3
  movdqu xmm4, [ebx]
  pshufb xmm4, xmm2
  paddb  xmm4, xmm1
  movdqu [edi], xmm4
  add   esi, 12
  add   edi, 16
  add   eax, 12
  sub   edx, 12
  jmp   @@loop
@@done:
  pop   ebx
  pop   edi
  pop   esi
end;
{$ENDIF}
{$ENDREGION}

{$REGION 'SIMD 디코드 코어'}
// 16문자(4그룹)씩 소비하여 12바이트씩 출력. 표준 알파벳·공백 없는 블록만 처리.
// 비표준/공백/패딩 등 이상 바이트가 한 블록에 하나라도 있으면 즉시 중단(스칼라 위임).
// 반환값 = 소비한 입력 바이트 수(16의 배수). ADst 는 출력 끝에 16바이트 여유 필요.
function Base64DecodeSimd(ASrc: PByte; ASrcLen: NativeInt; ADst: PByte): NativeInt; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$IFDEF CPUX64}
// RCX=ASrc, RDX=ASrcLen, R8=ADst, 반환 RAX
asm
  xor   rax, rax             // consumed
@@loop:
  cmp   rdx, 16
  jl    @@done
  movdqu xmm0, [rcx]
  movdqa xmm1, xmm0
  psrld  xmm1, 4
  movdqu xmm5, [rip + DEC_MASK_0F]
  pand   xmm1, xmm5          // hi_nibbles
  movdqa xmm2, xmm0
  pand   xmm2, xmm5          // lo_nibbles
  movdqu xmm3, [rip + DEC_LUT_LO]
  pshufb xmm3, xmm2          // lo
  movdqu xmm4, [rip + DEC_LUT_HI]
  pshufb xmm4, xmm1          // hi
  pand   xmm3, xmm4          // t = lo & hi  (모든 바이트가 0 이어야 유효)
  pxor   xmm4, xmm4          // zero
  pcmpeqb xmm3, xmm4         // 유효=$FF / 무효=$00 (전체 비트 비교)
  pmovmskb r10d, xmm3
  cmp   r10d, 0FFFFh
  jne   @@done               // 이상 바이트(공백/패딩/비표준) -> 스칼라 위임
  movdqa xmm5, xmm0
  movdqu xmm2, [rip + DEC_MASK_2F]
  pcmpeqb xmm5, xmm2         // eq '/'
  paddb  xmm5, xmm1          // eq2F + hi_nibbles
  movdqu xmm2, [rip + DEC_LUT_ROLL]
  pshufb xmm2, xmm5          // roll
  paddb  xmm0, xmm2          // 6비트값
  movdqu xmm5, [rip + DEC_MERGE_AB]
  pmaddubsw xmm0, xmm5
  movdqu xmm5, [rip + DEC_MERGE]
  pmaddwd xmm0, xmm5
  movdqu xmm5, [rip + DEC_PACK]
  pshufb xmm0, xmm5
  movdqu [r8], xmm0          // 16바이트 저장(12 유효)
  add   rcx, 16
  add   r8, 12
  add   rax, 16
  sub   rdx, 16
  jmp   @@loop
@@done:
end;
{$ENDIF}
{$IFDEF CPUX86}
// EAX=ASrc, EDX=ASrcLen, ECX=ADst, 반환 EAX
asm
  push  esi
  push  edi
  mov   esi, eax             // src
  mov   edi, ecx             // dst
  xor   eax, eax             // consumed (edx = remaining)
@@loop:
  cmp   edx, 16
  jl    @@done
  movdqu xmm0, [esi]
  movdqa xmm1, xmm0
  psrld  xmm1, 4
  movdqu xmm5, [DEC_MASK_0F]
  pand   xmm1, xmm5
  movdqa xmm2, xmm0
  pand   xmm2, xmm5
  movdqu xmm3, [DEC_LUT_LO]
  pshufb xmm3, xmm2
  movdqu xmm4, [DEC_LUT_HI]
  pshufb xmm4, xmm1
  pand   xmm3, xmm4          // t = lo & hi
  pxor   xmm4, xmm4          // zero
  pcmpeqb xmm3, xmm4         // 유효=$FF / 무효=$00
  pmovmskb ecx, xmm3
  cmp   ecx, 0FFFFh
  jne   @@done
  movdqa xmm5, xmm0
  movdqu xmm2, [DEC_MASK_2F]
  pcmpeqb xmm5, xmm2
  paddb  xmm5, xmm1
  movdqu xmm2, [DEC_LUT_ROLL]
  pshufb xmm2, xmm5
  paddb  xmm0, xmm2
  movdqu xmm5, [DEC_MERGE_AB]
  pmaddubsw xmm0, xmm5
  movdqu xmm5, [DEC_MERGE]
  pmaddwd xmm0, xmm5
  movdqu xmm5, [DEC_PACK]
  pshufb xmm0, xmm5
  movdqu [edi], xmm0
  add   esi, 16
  add   edi, 12
  add   eax, 16
  sub   edx, 16
  jmp   @@loop
@@done:
  pop   edi
  pop   esi
end;
{$ENDIF}
{$ENDREGION}

{$REGION 'AVX2 인코드 코어'}
// 24바이트씩 소비하여 32문자씩 출력(레인당 12->16). 반환값 = 소비한 입력 바이트 수(24의 배수).
// ALut: 32바이트 shift LUT(16바이트 LUT 를 양 레인에 복제).
// VEX 인코딩 메모리 피연산자는 정렬 불필요. 종료 전 vzeroupper 로 AVX-SSE 전이 페널티 방지.
function Base64EncodeAvx2(ASrc: PByte; ASrcLen: NativeInt; ADst: PByte; ALut: PByte): NativeInt; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$IFDEF CPUX64}
// RCX=ASrc, RDX=ASrcLen, R8=ADst, R9=ALut, 반환 RAX
asm
  xor   rax, rax
  cmp   rdx, 32
  jl    @@done
@@loop:
  vmovdqu ymm0, [rcx]               // 32바이트 로드(24 사용)
  vmovdqu ymm1, [rip + PERMD_ENC]
  vpermd  ymm0, ymm1, ymm0          // lane0=0..15, lane1=12..27
  vpshufb ymm0, ymm0, [rip + ENC_SHUF32]
  vpand   ymm1, ymm0, [rip + ENC_MASK_A32]
  vpmulhuw ymm1, ymm1, [rip + ENC_MUL_A32]
  vpand   ymm0, ymm0, [rip + ENC_MASK_B32]
  vpmullw ymm0, ymm0, [rip + ENC_MUL_B32]
  vpor    ymm1, ymm1, ymm0          // indices
  vpsubusb ymm2, ymm1, [rip + ENC_SET51_32]
  vmovdqu ymm3, [rip + ENC_SET26_32]
  vpcmpgtb ymm3, ymm3, ymm1         // 26 > indices
  vpand   ymm3, ymm3, [rip + ENC_SET13_32]
  vpor    ymm2, ymm2, ymm3
  vmovdqu ymm3, [r9]                // LUT
  vpshufb ymm3, ymm3, ymm2
  vpaddb  ymm3, ymm3, ymm1
  vmovdqu [r8], ymm3
  add   rcx, 24
  add   r8, 32
  add   rax, 24
  sub   rdx, 24
  cmp   rdx, 32
  jge   @@loop
@@done:
  vzeroupper
end;
{$ENDIF}
{$IFDEF CPUX86}
// EAX=ASrc, EDX=ASrcLen, ECX=ADst, [stack]=ALut, 반환 EAX
asm
  push  esi
  push  edi
  push  ebx
  mov   esi, eax
  mov   edi, ecx
  mov   ebx, ALut
  xor   eax, eax
  cmp   edx, 32
  jl    @@done
@@loop:
  vmovdqu ymm0, [esi]
  vmovdqu ymm1, [PERMD_ENC]
  vpermd  ymm0, ymm1, ymm0
  vpshufb ymm0, ymm0, [ENC_SHUF32]
  vpand   ymm1, ymm0, [ENC_MASK_A32]
  vpmulhuw ymm1, ymm1, [ENC_MUL_A32]
  vpand   ymm0, ymm0, [ENC_MASK_B32]
  vpmullw ymm0, ymm0, [ENC_MUL_B32]
  vpor    ymm1, ymm1, ymm0
  vpsubusb ymm2, ymm1, [ENC_SET51_32]
  vmovdqu ymm3, [ENC_SET26_32]
  vpcmpgtb ymm3, ymm3, ymm1
  vpand   ymm3, ymm3, [ENC_SET13_32]
  vpor    ymm2, ymm2, ymm3
  vmovdqu ymm3, [ebx]
  vpshufb ymm3, ymm3, ymm2
  vpaddb  ymm3, ymm3, ymm1
  vmovdqu [edi], ymm3
  add   esi, 24
  add   edi, 32
  add   eax, 24
  sub   edx, 24
  cmp   edx, 32
  jge   @@loop
@@done:
  vzeroupper
  pop   ebx
  pop   edi
  pop   esi
end;
{$ENDIF}
{$ENDREGION}

{$REGION 'AVX2 디코드 코어'}
// 32문자씩 소비하여 24바이트씩 출력. 표준 알파벳·공백 없는 블록만 처리.
// 이상 바이트가 있으면 즉시 중단(스칼라 위임). 반환 = 소비 문자 수(32의 배수).
// ADst 는 출력 끝에 8바이트 이상 여유 필요(32 저장, 24 유효).
function Base64DecodeAvx2(ASrc: PByte; ASrcLen: NativeInt; ADst: PByte): NativeInt; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$IFDEF CPUX64}
// RCX=ASrc, RDX=ASrcLen, R8=ADst, 반환 RAX
asm
  xor   rax, rax
  cmp   rdx, 32
  jl    @@done
@@loop:
  vmovdqu ymm0, [rcx]
  vpsrld  ymm1, ymm0, 4
  vpand   ymm1, ymm1, [rip + DEC_MASK0F_32]     // hi nibbles
  vpand   ymm2, ymm0, [rip + DEC_MASK0F_32]     // lo nibbles
  vmovdqu ymm3, [rip + DEC_LUTLO_32]
  vpshufb ymm3, ymm3, ymm2
  vmovdqu ymm4, [rip + DEC_LUTHI_32]
  vpshufb ymm4, ymm4, ymm1
  vpand   ymm5, ymm3, ymm4                       // lo & hi (전부 0 이어야 유효)
  vptest  ymm5, ymm5                             // ZF = (전부 0)
  jnz     @@done                                 // 이상 바이트 -> 스칼라 위임
  vpcmpeqb ymm5, ymm0, [rip + DEC_MASK2F_32]     // eq '/'
  vpaddb  ymm5, ymm5, ymm1
  vmovdqu ymm2, [rip + DEC_LUTROLL_32]
  vpshufb ymm2, ymm2, ymm5
  vpaddb  ymm0, ymm0, ymm2                       // 6비트값
  vpmaddubsw ymm0, ymm0, [rip + DEC_MERGEAB_32]
  vpmaddwd ymm0, ymm0, [rip + DEC_MERGE_32]
  vpshufb ymm0, ymm0, [rip + DEC_PACK_32]        // 레인당 12바이트 정렬
  vmovdqu ymm1, [rip + PERMD_DEC]
  vpermd  ymm0, ymm1, ymm0                       // 24바이트로 압축
  vmovdqu [r8], ymm0
  add   rcx, 32
  add   r8, 24
  add   rax, 32
  sub   rdx, 32
  cmp   rdx, 32
  jge   @@loop
@@done:
  vzeroupper
end;
{$ENDIF}
{$IFDEF CPUX86}
// EAX=ASrc, EDX=ASrcLen, ECX=ADst, 반환 EAX
asm
  push  esi
  push  edi
  mov   esi, eax
  mov   edi, ecx
  xor   eax, eax
  cmp   edx, 32
  jl    @@done
@@loop:
  vmovdqu ymm0, [esi]
  vpsrld  ymm1, ymm0, 4
  vpand   ymm1, ymm1, [DEC_MASK0F_32]
  vpand   ymm2, ymm0, [DEC_MASK0F_32]
  vmovdqu ymm3, [DEC_LUTLO_32]
  vpshufb ymm3, ymm3, ymm2
  vmovdqu ymm4, [DEC_LUTHI_32]
  vpshufb ymm4, ymm4, ymm1
  vpand   ymm5, ymm3, ymm4
  vptest  ymm5, ymm5
  jnz     @@done
  vpcmpeqb ymm5, ymm0, [DEC_MASK2F_32]
  vpaddb  ymm5, ymm5, ymm1
  vmovdqu ymm2, [DEC_LUTROLL_32]
  vpshufb ymm2, ymm2, ymm5
  vpaddb  ymm0, ymm0, ymm2
  vpmaddubsw ymm0, ymm0, [DEC_MERGEAB_32]
  vpmaddwd ymm0, ymm0, [DEC_MERGE_32]
  vpshufb ymm0, ymm0, [DEC_PACK_32]
  vmovdqu ymm1, [PERMD_DEC]
  vpermd  ymm0, ymm1, ymm0
  vmovdqu [edi], ymm0
  add   esi, 32
  add   edi, 24
  add   eax, 32
  sub   edx, 32
  cmp   edx, 32
  jge   @@loop
@@done:
  vzeroupper
  pop   edi
  pop   esi
end;
{$ENDIF}
{$ENDREGION}

{$REGION 'AVX2 fused MIME 인코드 코어 (표준 알파벳+패딩 전용)'}
// 입력을 한 번만 읽어 base64 + CRLF 를 곧바로 출력에 쓴다(2-pass 의 추가 메모리 통과 제거).
// 한 줄 안에서 AVX2(24B/iter) 로 처리하고 줄의 잔여 quanta 는 스칼라, 구분자는 인라인,
// 마지막 부분 줄은 스칼라+패딩. vzeroupper 는 종료 시 1회. RTL 줄바꿈 규칙과 동일.
procedure EncodeFusedAvx2(var AInfo: TFusedInfo); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$IFDEF CPUX64}
// RCX = @AInfo
asm
  push rsi
  push rdi
  push rbx
  push r12
  push r13
  mov  r11, rcx
  mov  rsi, [r11]            // Src
  mov  rdi, [r11 + 8]        // Dst
  mov  rcx, [r11 + 24]       // Len
  mov  r12, [r11 + 32]       // LineQuanta
  mov  r8,  [r11 + 48]       // LineBytes
  lea  rbx, [rip + GAlphabetStd]
@@fullline:
  cmp  rcx, r8
  jl   @@lastseg
  mov  r13, r12             // 이번 줄의 quanta 수
@@avx:
  cmp  r13, 11              // 32바이트 로드를 줄 안에서 안전히 하려면 >=33B(>=11 quanta)
  jl   @@linesc
  vmovdqu   ymm0, [rsi]
  vmovdqu   ymm1, [rip + PERMD_ENC]
  vpermd    ymm0, ymm1, ymm0
  vpshufb   ymm0, ymm0, [rip + ENC_SHUF32]
  vpand     ymm1, ymm0, [rip + ENC_MASK_A32]
  vpmulhuw  ymm1, ymm1, [rip + ENC_MUL_A32]
  vpand     ymm2, ymm0, [rip + ENC_MASK_B32]
  vpmullw   ymm2, ymm2, [rip + ENC_MUL_B32]
  vpor      ymm0, ymm1, ymm2
  vpsubusb  ymm1, ymm0, [rip + ENC_SET51_32]
  vmovdqu   ymm2, [rip + ENC_SET26_32]
  vpcmpgtb  ymm2, ymm2, ymm0
  vpand     ymm2, ymm2, [rip + ENC_SET13_32]
  vpor      ymm1, ymm1, ymm2
  vmovdqu   ymm3, [rip + ENC_LUT_STD32]
  vpshufb   ymm1, ymm3, ymm1
  vpaddb    ymm0, ymm1, ymm0
  vmovdqu   [rdi], ymm0
  add  rsi, 24
  add  rdi, 32
  sub  r13, 8
  jmp  @@avx
@@linesc:
  test r13, r13
  jz   @@linesep
  movzx eax, byte ptr [rsi]
  shl  eax, 16
  movzx edx, byte ptr [rsi + 1]
  shl  edx, 8
  or   eax, edx
  movzx edx, byte ptr [rsi + 2]
  or   eax, edx
  mov  edx, eax
  shr  eax, 18
  mov  al, [rbx + rax]
  mov  [rdi], al
  mov  eax, edx
  shr  eax, 12
  and  eax, 03Fh
  mov  al, [rbx + rax]
  mov  [rdi + 1], al
  mov  eax, edx
  shr  eax, 6
  and  eax, 03Fh
  mov  al, [rbx + rax]
  mov  [rdi + 2], al
  mov  eax, edx
  and  eax, 03Fh
  mov  al, [rbx + rax]
  mov  [rdi + 3], al
  add  rsi, 3
  add  rdi, 4
  dec  r13
  jmp  @@linesc
@@linesep:
  sub  rcx, r8
  mov  r10, [r11 + 16]      // Sep
  cmp  qword ptr [r11 + 40], 2
  jne  @@ls1
  mov  ax, [r10]
  mov  [rdi], ax
  add  rdi, 2
  jmp  @@fullline
@@ls1:
  mov  al, [r10]
  mov  [rdi], al
  inc  rdi
  jmp  @@fullline
@@lastseg:
@@lsloop:
  cmp  rcx, 3
  jl   @@lstail
  movzx eax, byte ptr [rsi]
  shl  eax, 16
  movzx edx, byte ptr [rsi + 1]
  shl  edx, 8
  or   eax, edx
  movzx edx, byte ptr [rsi + 2]
  or   eax, edx
  mov  edx, eax
  shr  eax, 18
  mov  al, [rbx + rax]
  mov  [rdi], al
  mov  eax, edx
  shr  eax, 12
  and  eax, 03Fh
  mov  al, [rbx + rax]
  mov  [rdi + 1], al
  mov  eax, edx
  shr  eax, 6
  and  eax, 03Fh
  mov  al, [rbx + rax]
  mov  [rdi + 2], al
  mov  eax, edx
  and  eax, 03Fh
  mov  al, [rbx + rax]
  mov  [rdi + 3], al
  add  rsi, 3
  add  rdi, 4
  sub  rcx, 3
  jmp  @@lsloop
@@lstail:
  test rcx, rcx
  jz   @@done
  movzx eax, byte ptr [rsi]
  shl  eax, 16
  cmp  rcx, 1
  je   @@lsemit
  movzx edx, byte ptr [rsi + 1]
  shl  edx, 8
  or   eax, edx
@@lsemit:
  mov  edx, eax
  shr  eax, 18
  mov  al, [rbx + rax]
  mov  [rdi], al
  inc  rdi
  mov  eax, edx
  shr  eax, 12
  and  eax, 03Fh
  mov  al, [rbx + rax]
  mov  [rdi], al
  inc  rdi
  cmp  rcx, 1
  je   @@lsp2
  mov  eax, edx
  shr  eax, 6
  and  eax, 03Fh
  mov  al, [rbx + rax]
  mov  [rdi], al
  inc  rdi
  mov  byte ptr [rdi], '='
  inc  rdi
  jmp  @@done
@@lsp2:
  mov  word ptr [rdi], '=' * 256 + '='
  add  rdi, 2
@@done:
  vzeroupper
  pop  r13
  pop  r12
  pop  rbx
  pop  rdi
  pop  rsi
end;
{$ENDIF}
{$IFDEF CPUX86}
// EAX = @AInfo
asm
  push esi
  push edi
  push ebx
  mov  ebx, eax
  mov  esi, [ebx]           // Src
  mov  edi, [ebx + 4]       // Dst
  mov  ecx, [ebx + 12]      // Len
@@fullline:
  mov  eax, [ebx + 24]      // LineBytes
  cmp  ecx, eax
  jl   @@lastseg
  mov  eax, [ebx + 16]      // LineQuanta
  mov  [ebx + 28], eax      // QCount
@@avx:
  cmp  dword ptr [ebx + 28], 11
  jl   @@linesc
  vmovdqu   ymm0, [esi]
  vmovdqu   ymm1, [PERMD_ENC]
  vpermd    ymm0, ymm1, ymm0
  vpshufb   ymm0, ymm0, [ENC_SHUF32]
  vpand     ymm1, ymm0, [ENC_MASK_A32]
  vpmulhuw  ymm1, ymm1, [ENC_MUL_A32]
  vpand     ymm2, ymm0, [ENC_MASK_B32]
  vpmullw   ymm2, ymm2, [ENC_MUL_B32]
  vpor      ymm0, ymm1, ymm2
  vpsubusb  ymm1, ymm0, [ENC_SET51_32]
  vmovdqu   ymm2, [ENC_SET26_32]
  vpcmpgtb  ymm2, ymm2, ymm0
  vpand     ymm2, ymm2, [ENC_SET13_32]
  vpor      ymm1, ymm1, ymm2
  vmovdqu   ymm3, [ENC_LUT_STD32]
  vpshufb   ymm1, ymm3, ymm1
  vpaddb    ymm0, ymm1, ymm0
  vmovdqu   [edi], ymm0
  add  esi, 24
  add  edi, 32
  sub  dword ptr [ebx + 28], 8
  jmp  @@avx
@@linesc:
  cmp  dword ptr [ebx + 28], 0
  jle  @@linesep
  movzx eax, byte ptr [esi]
  shl  eax, 16
  movzx edx, byte ptr [esi + 1]
  shl  edx, 8
  or   eax, edx
  movzx edx, byte ptr [esi + 2]
  or   eax, edx
  mov  edx, eax
  shr  eax, 18
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi], al
  mov  eax, edx
  shr  eax, 12
  and  eax, 03Fh
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi + 1], al
  mov  eax, edx
  shr  eax, 6
  and  eax, 03Fh
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi + 2], al
  mov  eax, edx
  and  eax, 03Fh
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi + 3], al
  add  esi, 3
  add  edi, 4
  dec  dword ptr [ebx + 28]
  jmp  @@linesc
@@linesep:
  sub  ecx, [ebx + 24]
  mov  eax, [ebx + 8]       // Sep
  cmp  dword ptr [ebx + 20], 2
  jne  @@ls1
  mov  dx, [eax]
  mov  [edi], dx
  add  edi, 2
  jmp  @@fullline
@@ls1:
  mov  dl, [eax]
  mov  [edi], dl
  inc  edi
  jmp  @@fullline
@@lastseg:
@@lsloop:
  cmp  ecx, 3
  jl   @@lstail
  movzx eax, byte ptr [esi]
  shl  eax, 16
  movzx edx, byte ptr [esi + 1]
  shl  edx, 8
  or   eax, edx
  movzx edx, byte ptr [esi + 2]
  or   eax, edx
  mov  edx, eax
  shr  eax, 18
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi], al
  mov  eax, edx
  shr  eax, 12
  and  eax, 03Fh
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi + 1], al
  mov  eax, edx
  shr  eax, 6
  and  eax, 03Fh
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi + 2], al
  mov  eax, edx
  and  eax, 03Fh
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi + 3], al
  add  esi, 3
  add  edi, 4
  sub  ecx, 3
  jmp  @@lsloop
@@lstail:
  test ecx, ecx
  jz   @@done
  movzx eax, byte ptr [esi]
  shl  eax, 16
  cmp  ecx, 1
  je   @@lsemit
  movzx edx, byte ptr [esi + 1]
  shl  edx, 8
  or   eax, edx
@@lsemit:
  mov  edx, eax
  shr  eax, 18
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi], al
  inc  edi
  mov  eax, edx
  shr  eax, 12
  and  eax, 03Fh
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi], al
  inc  edi
  cmp  ecx, 1
  je   @@lsp2
  mov  eax, edx
  shr  eax, 6
  and  eax, 03Fh
  mov  al, byte ptr [GAlphabetStd + eax]
  mov  [edi], al
  inc  edi
  mov  byte ptr [edi], '='
  inc  edi
  jmp  @@done
@@lsp2:
  mov  word ptr [edi], '=' * 256 + '='
  add  edi, 2
@@done:
  vzeroupper
  pop  ebx
  pop  edi
  pop  esi
end;
{$ENDIF}
{$ENDREGION}

{$REGION '스칼라 코어'}
// n 바이트를 인코딩(전체 또는 SIMD 이후 tail). 반환 = 출력 문자 수.
function ScalarEncode(ASrc: PByte; ACount: NativeInt; ADst: PByte; AAlphabet: PByte; APadding: Boolean): NativeInt;
begin
  var LOut: NativeInt := 0;
  var LPos: NativeInt := 0;

  while ACount - LPos >= 3 do
  begin
    var LB0 := ASrc[LPos];
    var LB1 := ASrc[LPos + 1];
    var LB2 := ASrc[LPos + 2];
    ADst[LOut] := AAlphabet[LB0 shr 2];
    ADst[LOut + 1] := AAlphabet[((LB0 and 3) shl 4) or (LB1 shr 4)];
    ADst[LOut + 2] := AAlphabet[((LB1 and 15) shl 2) or (LB2 shr 6)];
    ADst[LOut + 3] := AAlphabet[LB2 and 63];
    Inc(LPos, 3);
    Inc(LOut, 4);
  end;

  case ACount - LPos of
    1:
      begin
        var LB0 := ASrc[LPos];
        ADst[LOut] := AAlphabet[LB0 shr 2];
        ADst[LOut + 1] := AAlphabet[(LB0 and 3) shl 4];
        Inc(LOut, 2);
        if APadding then
        begin
          ADst[LOut] := Ord('=');
          ADst[LOut + 1] := Ord('=');
          Inc(LOut, 2);
        end;
      end;
    2:
      begin
        var LB0 := ASrc[LPos];
        var LB1 := ASrc[LPos + 1];
        ADst[LOut] := AAlphabet[LB0 shr 2];
        ADst[LOut + 1] := AAlphabet[((LB0 and 3) shl 4) or (LB1 shr 4)];
        ADst[LOut + 2] := AAlphabet[(LB1 and 15) shl 2];
        Inc(LOut, 3);
        if APadding then
        begin
          ADst[LOut] := Ord('=');
          Inc(LOut);
        end;
      end;
  end;

  Result := LOut;
end;

// quantum(4문자) 경계에서 출발해 디코딩하다가, 경계에서 공백 런을 만나면 그 런을 모두
// 소비한 뒤 호출자(SIMD)에게 제어를 돌려준다(=공백 건너뛰는 MIME 디코드의 스칼라 다리).
// AAtEnd: '=' 패딩 또는 입력 끝에 도달하면 True. 잘못된 문자는 예외.
procedure ScalarStretch(ASrc: PByte; ACount: NativeInt; ADst: PByte; out AConsumed, AWritten: NativeInt; out AAtEnd: Boolean);
begin
  var LPos: NativeInt := 0;
  var LOut: NativeInt := 0;
  var LAcc: Cardinal := 0;
  var LBits: Integer := 0;

  while LPos < ACount do
  begin
    var LCh := ASrc[LPos];
    var LVal := GReverse[LCh];

    if LVal = RV_SPACE then
    begin
      if LBits = 0 then
      begin
        // quantum 경계 — 공백 런 전체를 삼키고 반환(SIMD 가 다음 깨끗한 구간 처리)
        repeat
          Inc(LPos);
        until (LPos >= ACount) or (GReverse[ASrc[LPos]] <> RV_SPACE);

        AConsumed := LPos;
        AWritten := LOut;
        AAtEnd := LPos >= ACount;
        Exit;
      end;

      Inc(LPos);   // quantum 중간의 흩어진 공백은 건너뛰고 계속
      Continue;
    end;

    if LVal = RV_PAD then
    begin
      { 주의: 패딩은 남은 비트가 12·18 일 때만 자리가 맞고, 그 뒤에는 '=' 와 공백만 올 수 있다 — 전에는 패딩 뒤를 통째로
        버려 「QQ==!!garbage」 가 오류 없이 1바이트로 읽혔고, 엉뚱한 자리의 '=' 앞 글자가 사라졌다. }
      if (LBits <> 12) and (LBits <> 18) then
      begin
        raise EBase64Error.Create(Format(SInvalidBase64Char, [LCh]));
      end;

      var LPads := 1;
      for var LRest := LPos + 1 to ACount - 1 do
      begin
        var LTail := GReverse[ASrc[LRest]];
        if LTail = RV_SPACE then
        begin
          Continue;
        end;

        Inc(LPads);
        if (LTail <> RV_PAD) or (LPads > 2) or ((LBits = 18) and (LPads > 1)) then
        begin
          raise EBase64Error.Create(Format(SInvalidBase64Char, [ASrc[LRest]]));
        end;
      end;

      if LBits = 18 then
      begin
        ADst[LOut] := Byte(LAcc shr 10);
        ADst[LOut + 1] := Byte(LAcc shr 2);
        Inc(LOut, 2);
      end
      else
      if LBits = 12 then
      begin
        ADst[LOut] := Byte(LAcc shr 4);
        Inc(LOut);
      end;

      AConsumed := ACount;   // 패딩 이후는 무시
      AWritten := LOut;
      AAtEnd := True;
      Exit;
    end;

    if LVal = RV_INVALID then
    begin
      raise EBase64Error.Create(Format(SInvalidBase64Char, [LCh]));
    end;

    LAcc := (LAcc shl 6) or Cardinal(Byte(LVal));
    Inc(LBits, 6);
    Inc(LPos);

    if LBits = 24 then
    begin
      ADst[LOut] := Byte(LAcc shr 16);
      ADst[LOut + 1] := Byte(LAcc shr 8);
      ADst[LOut + 2] := Byte(LAcc);
      Inc(LOut, 3);
      LBits := 0;
      LAcc := 0;
    end;
  end;

  // 입력 끝(패딩 없음): 남은 비트 정리
  { 주의: 6비트만 남은 글자 하나는 한 바이트도 못 만든다 — 조용히 버리면 잘린 입력이 성공으로 보였다. }
  if LBits = 6 then
  begin
    raise EBase64Error.Create(Format(SInvalidBase64Char, [ASrc[LPos - 1]]));
  end;

  if LBits = 18 then
  begin
    ADst[LOut] := Byte(LAcc shr 10);
    ADst[LOut + 1] := Byte(LAcc shr 2);
    Inc(LOut, 2);
  end
  else
  if LBits = 12 then
  begin
    ADst[LOut] := Byte(LAcc shr 4);
    Inc(LOut);
  end;

  AConsumed := LPos;
  AWritten := LOut;
  AAtEnd := True;
end;
{$ENDREGION}

{$REGION 'TBase64'}
class constructor TBase64.Create;
begin
  // 알파벳 테이블 구성
  var LStd := 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  var LUrl := 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

  for var I := 0 to 63 do
  begin
    GAlphabetStd[I] := Byte(Ord(LStd[I + 1]));
    GAlphabetUrl[I] := Byte(Ord(LUrl[I + 1]));
  end;

  // 역변환 테이블
  for var I := 0 to 255 do
  begin
    GReverse[I] := RV_INVALID;
  end;

  for var I := 0 to 25 do
  begin
    GReverse[Ord('A') + I] := ShortInt(I);
    GReverse[Ord('a') + I] := ShortInt(26 + I);
  end;

  for var I := 0 to 9 do
  begin
    GReverse[Ord('0') + I] := ShortInt(52 + I);
  end;

  // 표준 + URL-safe 알파벳 모두 허용(관대한 디코딩)
  GReverse[Ord('+')] := 62;
  GReverse[Ord('/')] := 63;
  GReverse[Ord('-')] := 62;
  GReverse[Ord('_')] := 63;

  // 공백/개행류는 무시
  GReverse[Ord(' ')] := RV_SPACE;
  GReverse[9] := RV_SPACE;   // TAB
  GReverse[10] := RV_SPACE;  // LF
  GReverse[11] := RV_SPACE;  // VT
  GReverse[12] := RV_SPACE;  // FF
  GReverse[13] := RV_SPACE;  // CR

  GReverse[Ord('=')] := RV_PAD;

  FSimdAvailable := HasSSSE3;
  FAvx2Available := HasAVX2;
  FEnableSimd := True;
end;

class function TBase64.EncodeToBytes(const AData; ASize: NativeInt; AUrlSafe, APadding: Boolean): TBytes;
begin
  // 출력 길이 계산
  var LOutLen: NativeInt;
  if APadding then
  begin
    LOutLen := ((ASize + 2) div 3) * 4;
  end
  else
  begin
    LOutLen := (ASize div 3) * 4;
    case ASize mod 3 of
      1:
        begin
          Inc(LOutLen, 2);
        end;
      2:
        begin
          Inc(LOutLen, 3);
        end;
    end;
  end;

  SetLength(Result, LOutLen);
  if ASize <= 0 then
  begin
    Exit;
  end;

  EncodeInto(PByte(@AData), ASize, PByte(Result), AUrlSafe, APadding);
end;

// AVX2(24B/iter) > SSSE3(12B/iter) > 스칼라 tail. 두 경로 모두 소비량은 3의 배수이므로
// 출력 오프셋 공식(consumed div 3 * 4)이 동일하게 성립한다.
class procedure TBase64.EncodeInto(ASrc: PByte; ASize: NativeInt; ADst: PByte; AUrlSafe, APadding: Boolean);
begin
  if ASize <= 0 then
  begin
    Exit;
  end;

  var LShiftLut: PByte;
  var LShiftLut32: PByte;
  var LAlphabet: PByte;
  if AUrlSafe then
  begin
    LShiftLut := @ENC_LUT_URL;
    LShiftLut32 := @ENC_LUT_URL32;
    LAlphabet := @GAlphabetUrl;
  end
  else
  begin
    LShiftLut := @ENC_LUT_STD;
    LShiftLut32 := @ENC_LUT_STD32;
    LAlphabet := @GAlphabetStd;
  end;

  var LConsumed: NativeInt := 0;
  if FEnableSimd then
  begin
    if FAvx2Available and (ASize >= 32) then
    begin
      LConsumed := Base64EncodeAvx2(ASrc, ASize, ADst, LShiftLut32);
    end
    else
    if FSimdAvailable and (ASize >= 16) then
    begin
      LConsumed := Base64EncodeSimd(ASrc, ASize, ADst, LShiftLut);
    end;
  end;

  ScalarEncode(ASrc + LConsumed, ASize - LConsumed, ADst + (LConsumed div 3) * 4, LAlphabet, APadding);
end;

class function TBase64.EncodeToBytes(const ABytes: TBytes; AUrlSafe, APadding: Boolean): TBytes;
begin
  if Length(ABytes) = 0 then
  begin
    Result := EncodeToBytes(Pointer(nil)^, 0, AUrlSafe, APadding);
    Exit;
  end;

  Result := EncodeToBytes(ABytes[0], Length(ABytes), AUrlSafe, APadding);
end;

class function TBase64.Encode(const ABytes: TBytes; AUrlSafe, APadding: Boolean): string;
begin
  var LAscii := EncodeToBytes(ABytes, AUrlSafe, APadding);
  var LCount := Length(LAscii);
  SetLength(Result, LCount);
  // ASCII 바이트를 UTF-16 문자로 확장
  for var I := 0 to LCount - 1 do
  begin
    Result[I + 1] := Char(LAscii[I]);
  end;
end;

class function TBase64.Decode(const AAscii: TBytes): TBytes;
begin
  var LCount := Length(AAscii);
  // 출력 상한 + SIMD 16바이트 오버런 여유
  var LCap := (LCount div 4) * 3 + 3;
  SetLength(Result, LCap + 16);
  if LCount = 0 then
  begin
    SetLength(Result, 0);
    Exit;
  end;

  var LOut := DecodeInto(PByte(AAscii), LCount, PByte(Result), False);
  SetLength(Result, LOut);
end;

// SIMD(깨끗한 구간) 와 스칼라(공백 다리/패딩/tail) 를 번갈아 수행하는 단일 패스.
// 공백(CRLF 등)을 만나면 SIMD 가 bail → ScalarStretch 가 공백 런을 삼키고 quantum 경계에서
// 복귀 → SIMD 재개. 덕분에 MIME(76자+CRLF) 입력도 대부분 SIMD 로 디코딩된다.
// AReserveTail=true(멀티스레드 청크): SIMD 가 마지막 32문자를 남겨 스칼라가 처리하게 해,
// SIMD 블록 저장 오버런(최대 8B)이 청크 경계를 침범하지 않게 한다.
class function TBase64.DecodeInto(ASrc: PByte; ACount: NativeInt; ADst: PByte; AReserveTail: Boolean): NativeInt;
begin
  var LPos: NativeInt := 0;
  var LOut: NativeInt := 0;

  while LPos < ACount do
  begin
    // 1) SIMD 로 깨끗한 구간 처리(이상 바이트에서 즉시 bail)
    if FEnableSimd then
    begin
      var LSimdLen := ACount - LPos;
      if AReserveTail then
      begin
        // 마지막 32문자는 스칼라가 처리 — SIMD 블록의 최대 8B 저장 오버런이 청크 경계를
        // 넘어 인접 스레드 출력 영역을 침범하지 않게 한다. remaining<=32(SSE 16 포함)면 SIMD 생략.
        LSimdLen := LSimdLen - 32;
        if LSimdLen < 0 then
        begin
          LSimdLen := 0;
        end;
      end;

      var LCons: NativeInt := 0;
      if FAvx2Available and (LSimdLen >= 32) then
      begin
        LCons := Base64DecodeAvx2(ASrc + LPos, LSimdLen, ADst + LOut);
      end
      else
      if FSimdAvailable and (LSimdLen >= 16) then
      begin
        LCons := Base64DecodeSimd(ASrc + LPos, LSimdLen, ADst + LOut);
      end;

      if LCons > 0 then
      begin
        Inc(LPos, LCons);
        Inc(LOut, (LCons div 16) * 12);
        if LPos >= ACount then
        begin
          Break;
        end;
      end;
    end;

    // 2) 스칼라 다리: 더러운/tail 구간을 quantum 경계까지 처리하고 공백 런을 삼킨 뒤 복귀
    var LSc: NativeInt;
    var LSw: NativeInt;
    var LAtEnd: Boolean;
    ScalarStretch(ASrc + LPos, ACount - LPos, ADst + LOut, LSc, LSw, LAtEnd);
    Inc(LPos, LSc);
    Inc(LOut, LSw);

    if LAtEnd or (LSc = 0) then
    begin
      Break;
    end;
  end;

  Result := LOut;
end;

class function TBase64.Decode(const AText: string): TBytes;
begin
  var LCount := Length(AText);
  var LAscii: TBytes;
  SetLength(LAscii, LCount);
  for var I := 0 to LCount - 1 do
  begin
    { 주의: 비ASCII 는 하위 바이트만 남기면 유효한 글자·공백이 될 수 있다(U+0141 → 'A') — 잘못된 바이트로 바꿔
      검증에서 걸리게 한다. }
    if Ord(AText[I + 1]) > $7F then
    begin
      LAscii[I] := $FF;
    end
    else
    begin
      LAscii[I] := Byte(Ord(AText[I + 1]));
    end;
  end;

  Result := Decode(LAscii);
end;

class function TBase64.EncodeMimeToBytes(const AData; ASize: NativeInt; ACharsPerLine: Integer; AUrlSafe, APadding: Boolean): TBytes;
begin
  // fused 단일 패스 경로: AVX2 + 표준 알파벳 + 패딩 + 줄폭>=4 + 충분한 크기일 때.
  // (URL-safe/무패딩/비-AVX2/소입력은 아래 2-pass 폴백으로 정확히 처리)
  if FAvx2Available and APadding and (not AUrlSafe) and (ACharsPerLine >= 4) and (ASize >= 64) then
  begin
    var LQuanta := ACharsPerLine div 4;
    var LBreaks := (ASize div 3) div LQuanta;
    var LOutLen := ((ASize + 2) div 3) * 4 + LBreaks * 2;
    SetLength(Result, LOutLen);

    var LInfo: TFusedInfo;
    LInfo.Src := PByte(@AData);
    LInfo.Dst := PByte(Result);
    LInfo.Sep := @CRLF_BYTES[0];
    LInfo.Len := ASize;
    LInfo.LineQuanta := LQuanta;
    LInfo.SepLen := 2;
    LInfo.LineBytes := LQuanta * 3;
    LInfo.QCount := 0;
    EncodeFusedAvx2(LInfo);
    Exit;
  end;

  var LRaw := EncodeToBytes(AData, ASize, AUrlSafe, APadding);
  var LRawLen := Length(LRaw);
  if (ACharsPerLine <= 0) or (LRawLen = 0) then
  begin
    Exit(LRaw);
  end;

  // RTL TBase64Encoding 과 바이트 동일하게: 줄 길이를 4의 배수로 맞추고, 줄바꿈을 입력
  // 3바이트 그룹 단위(quanta)로 센다. 마지막 풀그룹이 줄을 꽉 채우면 그 뒤에도 CRLF 가
  // 들어가고(부분 그룹은 다음 줄), 부분 그룹이 없으면 후행 CRLF 가 남는다.
  var LLineLen := (ACharsPerLine div 4) * 4;
  if LLineLen < 4 then
  begin
    LLineLen := 4;
  end;

  var LFullGroups := ASize div 3;
  var LQuanta := LLineLen div 4;
  var LBreaks := LFullGroups div LQuanta;
  SetLength(Result, LRawLen + LBreaks * 2);

  // 줄바꿈은 raw 의 LLineLen 배수 위치에 정확히 들어가므로, 4바이트씩이 아니라
  // 한 줄(LLineLen 바이트)씩 통째로 복사한다(Move 호출 수 1/LQuanta 로 감소).
  var LSrcPos: NativeInt := 0;
  var LDstPos: NativeInt := 0;
  for var I := 1 to LBreaks do
  begin
    Move(LRaw[LSrcPos], Result[LDstPos], LLineLen);
    Inc(LSrcPos, LLineLen);
    Inc(LDstPos, LLineLen);
    Result[LDstPos] := 13;
    Result[LDstPos + 1] := 10;
    Inc(LDstPos, 2);
  end;

  // 마지막 줄(부분 그룹·패딩 포함) 잔여 문자
  var LTail := LRawLen - LSrcPos;
  if LTail > 0 then
  begin
    Move(LRaw[LSrcPos], Result[LDstPos], LTail);
  end;
end;

class function TBase64.EncodeMimeToBytes(const ABytes: TBytes; ACharsPerLine: Integer; AUrlSafe, APadding: Boolean): TBytes;
begin
  if Length(ABytes) = 0 then
  begin
    Result := EncodeMimeToBytes(Pointer(nil)^, 0, ACharsPerLine, AUrlSafe, APadding);
    Exit;
  end;

  Result := EncodeMimeToBytes(ABytes[0], Length(ABytes), ACharsPerLine, AUrlSafe, APadding);
end;

class function TBase64.EncodeToBytesMT(const AData; ASize: NativeInt; AUrlSafe, APadding: Boolean; AWorkers: Integer): TBytes;
var
  LSrc: PByte;
  LDst: PByte;
  LPer: NativeInt;
  LChunks: Integer;
  LUrl: Boolean;
  LPad: Boolean;
begin
  if AWorkers <= 0 then
  begin
    AWorkers := TThread.ProcessorCount;
  end;

  var LOutLen: NativeInt;
  if APadding then
  begin
    LOutLen := ((ASize + 2) div 3) * 4;
  end
  else
  begin
    LOutLen := (ASize div 3) * 4;
    case ASize mod 3 of
      1:
        begin
          Inc(LOutLen, 2);
        end;
      2:
        begin
          Inc(LOutLen, 3);
        end;
    end;
  end;

  SetLength(Result, LOutLen);
  if ASize <= 0 then
  begin
    Exit;
  end;

  LSrc := PByte(@AData);
  LDst := PByte(Result);
  LUrl := AUrlSafe;
  LPad := APadding;
  LChunks := AWorkers;
  LPer := (ASize div LChunks);
  LPer := (LPer div 3) * 3;   // 3의 배수로 정렬(중간 청크는 무패딩 → 이어붙이기 가능)

  // 워커 1개거나 청크가 작으면 단일 경로
  if (AWorkers <= 1) or (LPer < 768 * 1024) then
  begin
    EncodeInto(LSrc, ASize, LDst, LUrl, LPad);
    Exit;
  end;

  TParallel.For(0, LChunks - 1,
    procedure(I: Integer)
    var
      LStart: NativeInt;
      LLen: NativeInt;
    begin
      LStart := NativeInt(I) * LPer;
      if I = LChunks - 1 then
      begin
        LLen := ASize - LStart;   // 마지막 청크가 나머지 전부 + 패딩 담당
      end
      else
      begin
        LLen := LPer;
      end;

      EncodeInto(LSrc + LStart, LLen, LDst + (LStart div 3) * 4, LUrl, (I = LChunks - 1) and LPad);
    end);
end;

class function TBase64.EncodeToBytesMT(const ABytes: TBytes; AUrlSafe, APadding: Boolean; AWorkers: Integer): TBytes;
begin
  if Length(ABytes) = 0 then
  begin
    Result := EncodeToBytesMT(Pointer(nil)^, 0, AUrlSafe, APadding, AWorkers);
    Exit;
  end;

  Result := EncodeToBytesMT(ABytes[0], Length(ABytes), AUrlSafe, APadding, AWorkers);
end;

class function TBase64.DecodeMT(const AAscii: TBytes; AWorkers: Integer): TBytes;
var
  LSrc: PByte;
  LDst: PByte;
  LPer: NativeInt;
  LChunks: Integer;
  LCount: NativeInt;
begin
  LCount := Length(AAscii);
  if AWorkers <= 0 then
  begin
    AWorkers := TThread.ProcessorCount;
  end;

  LPer := 0;
  if AWorkers > 1 then
  begin
    LPer := (LCount div AWorkers);
    LPer := (LPer div 4) * 4;   // 4의 배수로 정렬
  end;

  // 워커 1 / 작은 입력 / 4의 배수 아님(임베디드 공백 등) → 안전하게 단일 경로
  if (AWorkers <= 1) or (LPer < 1024 * 1024) or ((LCount and 3) <> 0) then
  begin
    Result := Decode(AAscii);
    Exit;
  end;

  { 주의: 길이가 4의 배수여도 줄바꿈·공백이 섞일 수 있다(64열 PEM 은 줄마다 66바이트) — 조각의 출력 자리를
    「시작 div 4 * 3」 으로 셈하므로 공백이 하나라도 있으면 바이트가 어긋나고 길이도 틀렸다. 단일 경로로 보낸다. }
  { 주의: 끝 두 자리 밖의 '=' 도 단일 경로로 보낸다 — 조각 끝에 걸린 패딩은 그 조각 안에서는 올바른 끝으로 읽혀,
    오류 없이 0 바이트 구멍이 낀 결과가 나온다. 단일 경로는 그 입력을 거절한다. }
  for var I := 0 to LCount - 1 do
  begin
    if (GReverse[AAscii[I]] = RV_SPACE) or ((AAscii[I] = Ord('=')) and (I < LCount - 2)) then
    begin
      Result := Decode(AAscii);
      Exit;
    end;
  end;

  // 표준 패딩 전제: 끝의 '=' 개수로 출력 길이 산출
  var LPadN := 0;
  if (LCount >= 1) and (AAscii[LCount - 1] = Ord('=')) then
  begin
    Inc(LPadN);
  end;
  if (LCount >= 2) and (AAscii[LCount - 2] = Ord('=')) then
  begin
    Inc(LPadN);
  end;

  var LOutLen := (LCount div 4) * 3 - LPadN;
  SetLength(Result, LOutLen + 16);   // 마지막 청크 SIMD 오버런 흡수용 여유
  LSrc := PByte(AAscii);
  LDst := PByte(Result);
  LChunks := AWorkers;
  // 조각의 디코드 오류 — 병렬 루프가 EAggregateException 으로 싸지 않게 모았다가 EBase64Error 로 다시 낸다.
  var LErrors: TArray<string>;
  SetLength(LErrors, LChunks);

  TParallel.For(0, LChunks - 1,
    procedure(I: Integer)
    var
      LStart: NativeInt;
      LLen: NativeInt;
    begin
      LStart := NativeInt(I) * LPer;
      if I = LChunks - 1 then
      begin
        LLen := LCount - LStart;
      end
      else
      begin
        LLen := LPer;
      end;

      // 비-마지막 청크는 tail 예약으로 경계 침범 방지. 마지막 청크는 +16 여유가 오버런 흡수.
      try
        DecodeInto(LSrc + LStart, LLen, LDst + (LStart div 4) * 3, I < LChunks - 1);
      except
        on E: EBase64Error do
        begin
          LErrors[I] := E.Message;
        end;
      end;
    end);

  for var LError in LErrors do
  begin
    if LError <> '' then
    begin
      raise EBase64Error.Create(LError);
    end;
  end;

  SetLength(Result, LOutLen);
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  Base64ResStrings: array[0..0] of TResStringItem;

initialization
  Base64ResStrings[0].Res := @SInvalidBase64Char; Base64ResStrings[0].Name := 'SInvalidBase64Char';
  RegisterLangStrings('System.Base64', Base64ResStrings);

finalization
  UnregisterLangStrings(Base64ResStrings);

end.
