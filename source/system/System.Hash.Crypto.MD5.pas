/// <summary>
///   MD5 (RFC 1321): a streaming calculator and one-shot functions.
/// </summary>
/// <remarks>
///   Not for cryptography. Collisions can be made. Use it only for file fingerprints, change detection,
///   deduplication and compatibility with old protocols (HTTP Digest, NTLM etc.). The block transform is fully
///   unrolled assembler on x64/x86 (about 4 times faster than RTL THashMD5); other CPUs run Pascal.
/// </remarks>
unit System.Hash.Crypto.MD5;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

type
  /// <summary>16-byte MD5 digest.</summary>
  TMD5Digest = TDigest16;

  /// <summary>
  ///   Streaming MD5 calculator (value type). Init → Update (many) → Final.
  /// </summary>
  TMD5Value = record
  strict private
    FState: array[0..3] of Cardinal;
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
    /// <summary>Appends padding and produces the digest. Init is needed before reuse.</summary>
    function Final: TMD5Digest;
    /// <summary>MD5 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TMD5Digest; static;
    /// <summary>MD5 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TMD5Digest; static;
  end;

implementation

const
  // K[i] = floor(2^32 * abs(sin(i+1)))
  MD5_K: array[0..63] of Cardinal = (
    $d76aa478, $e8c7b756, $242070db, $c1bdceee, $f57c0faf, $4787c62a, $a8304613, $fd469501,
    $698098d8, $8b44f7af, $ffff5bb1, $895cd7be, $6b901122, $fd987193, $a679438e, $49b40821,
    $f61e2562, $c040b340, $265e5a51, $e9b6c7aa, $d62f105d, $02441453, $d8a1e681, $e7d3fbc8,
    $21e1cde6, $c33707d6, $f4d50d87, $455a14ed, $a9e3e905, $fcefa3f8, $676f02d9, $8d2a4c8a,
    $fffa3942, $8771f681, $6d9d6122, $fde5380c, $a4beea44, $4bdecfa9, $f6bb4b60, $bebfbc70,
    $289b7ec6, $eaa127fa, $d4ef3085, $04881d05, $d9d4d039, $e6db99e5, $1fa27cf8, $c4ac5665,
    $f4292244, $432aff97, $ab9423a7, $fc93a039, $655b59c3, $8f0ccc92, $ffeff47d, $85845dd1,
    $6fa87e4f, $fe2ce6e0, $a3014314, $4e0811a1, $f7537e82, $bd3af235, $2ad7d2bb, $eb86d391);

{$IF not Defined(CPUX64) and not Defined(CPUX86)}
  MD5_S: array[0..63] of Byte = (
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21);
  MD5_G: array[0..63] of Byte = (
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
    1, 6, 11, 0, 5, 10, 15, 4, 9, 14, 3, 8, 13, 2, 7, 12,
    5, 8, 11, 14, 1, 4, 7, 10, 13, 0, 3, 6, 9, 12, 15, 2,
    0, 7, 14, 5, 12, 3, 10, 1, 8, 15, 6, 13, 4, 11, 2, 9);
{$IFEND}

// 64바이트 블록 ABlocks 개로 4워드 상태(AState[0..3])를 갱신한다. 입력은 리틀엔디언 워드다.
// CPUX64/CPUX86 은 완전 언롤 어셈블러(즉시 회전 + 상수 표 직접 참조)다.
procedure MD5TransformBlocks(AState: PCardinal; ABlock: PByte; ABlocks: NativeInt); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$IF Defined(CPUX64)}
asm
  // Win64: RCX=AState, RDX=ABlock, R8=ABlocks
  // a=r8d b=r10d c=r11d d=ebx tmp=eax,edx msg=rsi cnt=r9 state=rcx
  // each step adds its constant (immediate) and message word first: they do not wait for the previous step, so
  // they run beside the round function, which does (the 64 steps were written by a script from MD5's
  // definition: K[i] = floor(abs(sin(i + 1)) * 2^32), the shifts and the message order)
  push rbx
  push rsi
  test r8, r8
  jz   @@done
  mov  rsi, rdx
  mov  r9,  r8
@@blk:
  mov  r8d,  [rcx]
  mov  r10d, [rcx+4]
  mov  r11d, [rcx+8]
  mov  ebx,  [rcx+12]

  // -- Round 1: F = D xor (B and (C xor D)) --
  add r8d,$d76aa478; add r8d,[rsi]; mov eax,r11d; xor eax,ebx; and eax,r10d; xor eax,ebx; add r8d,eax; rol r8d,7; add r8d,r10d
  add ebx,$e8c7b756; add ebx,[rsi+4]; mov eax,r10d; xor eax,r11d; and eax,r8d; xor eax,r11d; add ebx,eax; rol ebx,12; add ebx,r8d
  add r11d,$242070db; add r11d,[rsi+8]; mov eax,r8d; xor eax,r10d; and eax,ebx; xor eax,r10d; add r11d,eax; rol r11d,17; add r11d,ebx
  add r10d,$c1bdceee; add r10d,[rsi+12]; mov eax,ebx; xor eax,r8d; and eax,r11d; xor eax,r8d; add r10d,eax; rol r10d,22; add r10d,r11d
  add r8d,$f57c0faf; add r8d,[rsi+16]; mov eax,r11d; xor eax,ebx; and eax,r10d; xor eax,ebx; add r8d,eax; rol r8d,7; add r8d,r10d
  add ebx,$4787c62a; add ebx,[rsi+20]; mov eax,r10d; xor eax,r11d; and eax,r8d; xor eax,r11d; add ebx,eax; rol ebx,12; add ebx,r8d
  add r11d,$a8304613; add r11d,[rsi+24]; mov eax,r8d; xor eax,r10d; and eax,ebx; xor eax,r10d; add r11d,eax; rol r11d,17; add r11d,ebx
  add r10d,$fd469501; add r10d,[rsi+28]; mov eax,ebx; xor eax,r8d; and eax,r11d; xor eax,r8d; add r10d,eax; rol r10d,22; add r10d,r11d
  add r8d,$698098d8; add r8d,[rsi+32]; mov eax,r11d; xor eax,ebx; and eax,r10d; xor eax,ebx; add r8d,eax; rol r8d,7; add r8d,r10d
  add ebx,$8b44f7af; add ebx,[rsi+36]; mov eax,r10d; xor eax,r11d; and eax,r8d; xor eax,r11d; add ebx,eax; rol ebx,12; add ebx,r8d
  add r11d,$ffff5bb1; add r11d,[rsi+40]; mov eax,r8d; xor eax,r10d; and eax,ebx; xor eax,r10d; add r11d,eax; rol r11d,17; add r11d,ebx
  add r10d,$895cd7be; add r10d,[rsi+44]; mov eax,ebx; xor eax,r8d; and eax,r11d; xor eax,r8d; add r10d,eax; rol r10d,22; add r10d,r11d
  add r8d,$6b901122; add r8d,[rsi+48]; mov eax,r11d; xor eax,ebx; and eax,r10d; xor eax,ebx; add r8d,eax; rol r8d,7; add r8d,r10d
  add ebx,$fd987193; add ebx,[rsi+52]; mov eax,r10d; xor eax,r11d; and eax,r8d; xor eax,r11d; add ebx,eax; rol ebx,12; add ebx,r8d
  add r11d,$a679438e; add r11d,[rsi+56]; mov eax,r8d; xor eax,r10d; and eax,ebx; xor eax,r10d; add r11d,eax; rol r11d,17; add r11d,ebx
  add r10d,$49b40821; add r10d,[rsi+60]; mov eax,ebx; xor eax,r8d; and eax,r11d; xor eax,r8d; add r10d,eax; rol r10d,22; add r10d,r11d
  // -- Round 2: G = (B and D) + (C and not D), disjoint bits --
  add r8d,$f61e2562; add r8d,[rsi+4]; mov eax,ebx; not eax; and eax,r11d; mov edx,ebx; and edx,r10d; add r8d,eax; add r8d,edx; rol r8d,5; add r8d,r10d
  add ebx,$c040b340; add ebx,[rsi+24]; mov eax,r11d; not eax; and eax,r10d; mov edx,r11d; and edx,r8d; add ebx,eax; add ebx,edx; rol ebx,9; add ebx,r8d
  add r11d,$265e5a51; add r11d,[rsi+44]; mov eax,r10d; not eax; and eax,r8d; mov edx,r10d; and edx,ebx; add r11d,eax; add r11d,edx; rol r11d,14; add r11d,ebx
  add r10d,$e9b6c7aa; add r10d,[rsi]; mov eax,r8d; not eax; and eax,ebx; mov edx,r8d; and edx,r11d; add r10d,eax; add r10d,edx; rol r10d,20; add r10d,r11d
  add r8d,$d62f105d; add r8d,[rsi+20]; mov eax,ebx; not eax; and eax,r11d; mov edx,ebx; and edx,r10d; add r8d,eax; add r8d,edx; rol r8d,5; add r8d,r10d
  add ebx,$02441453; add ebx,[rsi+40]; mov eax,r11d; not eax; and eax,r10d; mov edx,r11d; and edx,r8d; add ebx,eax; add ebx,edx; rol ebx,9; add ebx,r8d
  add r11d,$d8a1e681; add r11d,[rsi+60]; mov eax,r10d; not eax; and eax,r8d; mov edx,r10d; and edx,ebx; add r11d,eax; add r11d,edx; rol r11d,14; add r11d,ebx
  add r10d,$e7d3fbc8; add r10d,[rsi+16]; mov eax,r8d; not eax; and eax,ebx; mov edx,r8d; and edx,r11d; add r10d,eax; add r10d,edx; rol r10d,20; add r10d,r11d
  add r8d,$21e1cde6; add r8d,[rsi+36]; mov eax,ebx; not eax; and eax,r11d; mov edx,ebx; and edx,r10d; add r8d,eax; add r8d,edx; rol r8d,5; add r8d,r10d
  add ebx,$c33707d6; add ebx,[rsi+56]; mov eax,r11d; not eax; and eax,r10d; mov edx,r11d; and edx,r8d; add ebx,eax; add ebx,edx; rol ebx,9; add ebx,r8d
  add r11d,$f4d50d87; add r11d,[rsi+12]; mov eax,r10d; not eax; and eax,r8d; mov edx,r10d; and edx,ebx; add r11d,eax; add r11d,edx; rol r11d,14; add r11d,ebx
  add r10d,$455a14ed; add r10d,[rsi+32]; mov eax,r8d; not eax; and eax,ebx; mov edx,r8d; and edx,r11d; add r10d,eax; add r10d,edx; rol r10d,20; add r10d,r11d
  add r8d,$a9e3e905; add r8d,[rsi+52]; mov eax,ebx; not eax; and eax,r11d; mov edx,ebx; and edx,r10d; add r8d,eax; add r8d,edx; rol r8d,5; add r8d,r10d
  add ebx,$fcefa3f8; add ebx,[rsi+8]; mov eax,r11d; not eax; and eax,r10d; mov edx,r11d; and edx,r8d; add ebx,eax; add ebx,edx; rol ebx,9; add ebx,r8d
  add r11d,$676f02d9; add r11d,[rsi+28]; mov eax,r10d; not eax; and eax,r8d; mov edx,r10d; and edx,ebx; add r11d,eax; add r11d,edx; rol r11d,14; add r11d,ebx
  add r10d,$8d2a4c8a; add r10d,[rsi+48]; mov eax,r8d; not eax; and eax,ebx; mov edx,r8d; and edx,r11d; add r10d,eax; add r10d,edx; rol r10d,20; add r10d,r11d
  // -- Round 3: H = B xor C xor D --
  add r8d,$fffa3942; add r8d,[rsi+20]; mov eax,r11d; xor eax,ebx; xor eax,r10d; add r8d,eax; rol r8d,4; add r8d,r10d
  add ebx,$8771f681; add ebx,[rsi+32]; mov eax,r10d; xor eax,r11d; xor eax,r8d; add ebx,eax; rol ebx,11; add ebx,r8d
  add r11d,$6d9d6122; add r11d,[rsi+44]; mov eax,r8d; xor eax,r10d; xor eax,ebx; add r11d,eax; rol r11d,16; add r11d,ebx
  add r10d,$fde5380c; add r10d,[rsi+56]; mov eax,ebx; xor eax,r8d; xor eax,r11d; add r10d,eax; rol r10d,23; add r10d,r11d
  add r8d,$a4beea44; add r8d,[rsi+4]; mov eax,r11d; xor eax,ebx; xor eax,r10d; add r8d,eax; rol r8d,4; add r8d,r10d
  add ebx,$4bdecfa9; add ebx,[rsi+16]; mov eax,r10d; xor eax,r11d; xor eax,r8d; add ebx,eax; rol ebx,11; add ebx,r8d
  add r11d,$f6bb4b60; add r11d,[rsi+28]; mov eax,r8d; xor eax,r10d; xor eax,ebx; add r11d,eax; rol r11d,16; add r11d,ebx
  add r10d,$bebfbc70; add r10d,[rsi+40]; mov eax,ebx; xor eax,r8d; xor eax,r11d; add r10d,eax; rol r10d,23; add r10d,r11d
  add r8d,$289b7ec6; add r8d,[rsi+52]; mov eax,r11d; xor eax,ebx; xor eax,r10d; add r8d,eax; rol r8d,4; add r8d,r10d
  add ebx,$eaa127fa; add ebx,[rsi]; mov eax,r10d; xor eax,r11d; xor eax,r8d; add ebx,eax; rol ebx,11; add ebx,r8d
  add r11d,$d4ef3085; add r11d,[rsi+12]; mov eax,r8d; xor eax,r10d; xor eax,ebx; add r11d,eax; rol r11d,16; add r11d,ebx
  add r10d,$04881d05; add r10d,[rsi+24]; mov eax,ebx; xor eax,r8d; xor eax,r11d; add r10d,eax; rol r10d,23; add r10d,r11d
  add r8d,$d9d4d039; add r8d,[rsi+36]; mov eax,r11d; xor eax,ebx; xor eax,r10d; add r8d,eax; rol r8d,4; add r8d,r10d
  add ebx,$e6db99e5; add ebx,[rsi+48]; mov eax,r10d; xor eax,r11d; xor eax,r8d; add ebx,eax; rol ebx,11; add ebx,r8d
  add r11d,$1fa27cf8; add r11d,[rsi+60]; mov eax,r8d; xor eax,r10d; xor eax,ebx; add r11d,eax; rol r11d,16; add r11d,ebx
  add r10d,$c4ac5665; add r10d,[rsi+8]; mov eax,ebx; xor eax,r8d; xor eax,r11d; add r10d,eax; rol r10d,23; add r10d,r11d
  // -- Round 4: I = C xor (B or not D) --
  add r8d,$f4292244; add r8d,[rsi]; mov eax,ebx; not eax; or eax,r10d; xor eax,r11d; add r8d,eax; rol r8d,6; add r8d,r10d
  add ebx,$432aff97; add ebx,[rsi+28]; mov eax,r11d; not eax; or eax,r8d; xor eax,r10d; add ebx,eax; rol ebx,10; add ebx,r8d
  add r11d,$ab9423a7; add r11d,[rsi+56]; mov eax,r10d; not eax; or eax,ebx; xor eax,r8d; add r11d,eax; rol r11d,15; add r11d,ebx
  add r10d,$fc93a039; add r10d,[rsi+20]; mov eax,r8d; not eax; or eax,r11d; xor eax,ebx; add r10d,eax; rol r10d,21; add r10d,r11d
  add r8d,$655b59c3; add r8d,[rsi+48]; mov eax,ebx; not eax; or eax,r10d; xor eax,r11d; add r8d,eax; rol r8d,6; add r8d,r10d
  add ebx,$8f0ccc92; add ebx,[rsi+12]; mov eax,r11d; not eax; or eax,r8d; xor eax,r10d; add ebx,eax; rol ebx,10; add ebx,r8d
  add r11d,$ffeff47d; add r11d,[rsi+40]; mov eax,r10d; not eax; or eax,ebx; xor eax,r8d; add r11d,eax; rol r11d,15; add r11d,ebx
  add r10d,$85845dd1; add r10d,[rsi+4]; mov eax,r8d; not eax; or eax,r11d; xor eax,ebx; add r10d,eax; rol r10d,21; add r10d,r11d
  add r8d,$6fa87e4f; add r8d,[rsi+32]; mov eax,ebx; not eax; or eax,r10d; xor eax,r11d; add r8d,eax; rol r8d,6; add r8d,r10d
  add ebx,$fe2ce6e0; add ebx,[rsi+60]; mov eax,r11d; not eax; or eax,r8d; xor eax,r10d; add ebx,eax; rol ebx,10; add ebx,r8d
  add r11d,$a3014314; add r11d,[rsi+24]; mov eax,r10d; not eax; or eax,ebx; xor eax,r8d; add r11d,eax; rol r11d,15; add r11d,ebx
  add r10d,$4e0811a1; add r10d,[rsi+52]; mov eax,r8d; not eax; or eax,r11d; xor eax,ebx; add r10d,eax; rol r10d,21; add r10d,r11d
  add r8d,$f7537e82; add r8d,[rsi+16]; mov eax,ebx; not eax; or eax,r10d; xor eax,r11d; add r8d,eax; rol r8d,6; add r8d,r10d
  add ebx,$bd3af235; add ebx,[rsi+44]; mov eax,r11d; not eax; or eax,r8d; xor eax,r10d; add ebx,eax; rol ebx,10; add ebx,r8d
  add r11d,$2ad7d2bb; add r11d,[rsi+8]; mov eax,r10d; not eax; or eax,ebx; xor eax,r8d; add r11d,eax; rol r11d,15; add r11d,ebx
  add r10d,$eb86d391; add r10d,[rsi+36]; mov eax,r8d; not eax; or eax,r11d; xor eax,ebx; add r10d,eax; rol r10d,21; add r10d,r11d

  add [rcx],    r8d
  add [rcx+4],  r10d
  add [rcx+8],  r11d
  add [rcx+12], ebx
  add rsi, 64
  dec r9
  jnz @@blk
@@done:
  pop rsi
  pop rbx
end;
{$ELSEIF Defined(CPUX86)}
asm
  // Win32 register conv: EAX=AState, EDX=ABlock, ECX=ABlocks
  // a=eax b=ebx c=ecx d=edx tmp=esi msg=edi state=ebp cnt=[esp]
  push ebx
  push esi
  push edi
  push ebp
  test ecx, ecx
  jz   @@done
  push ecx
  mov  ebp, eax
  mov  edi, edx
@@blk:
  mov  eax, [ebp]
  mov  ebx, [ebp+4]
  mov  ecx, [ebp+8]
  mov  edx, [ebp+12]

  // ── Round 1: F = D xor (B and (C xor D)) ──
  mov esi,ecx; xor esi,edx; and esi,ebx; xor esi,edx
  add eax,esi; add eax,[edi];     add eax,dword ptr [MD5_K];     rol eax,7;  add eax,ebx
  mov esi,ebx; xor esi,ecx; and esi,eax; xor esi,ecx
  add edx,esi; add edx,[edi+4];   add edx,dword ptr [MD5_K+4];   rol edx,12; add edx,eax
  mov esi,eax; xor esi,ebx; and esi,edx; xor esi,ebx
  add ecx,esi; add ecx,[edi+8];   add ecx,dword ptr [MD5_K+8];   rol ecx,17; add ecx,edx
  mov esi,edx; xor esi,eax; and esi,ecx; xor esi,eax
  add ebx,esi; add ebx,[edi+12];  add ebx,dword ptr [MD5_K+12];  rol ebx,22; add ebx,ecx
  mov esi,ecx; xor esi,edx; and esi,ebx; xor esi,edx
  add eax,esi; add eax,[edi+16];  add eax,dword ptr [MD5_K+16];  rol eax,7;  add eax,ebx
  mov esi,ebx; xor esi,ecx; and esi,eax; xor esi,ecx
  add edx,esi; add edx,[edi+20];  add edx,dword ptr [MD5_K+20];  rol edx,12; add edx,eax
  mov esi,eax; xor esi,ebx; and esi,edx; xor esi,ebx
  add ecx,esi; add ecx,[edi+24];  add ecx,dword ptr [MD5_K+24];  rol ecx,17; add ecx,edx
  mov esi,edx; xor esi,eax; and esi,ecx; xor esi,eax
  add ebx,esi; add ebx,[edi+28];  add ebx,dword ptr [MD5_K+28];  rol ebx,22; add ebx,ecx
  mov esi,ecx; xor esi,edx; and esi,ebx; xor esi,edx
  add eax,esi; add eax,[edi+32];  add eax,dword ptr [MD5_K+32];  rol eax,7;  add eax,ebx
  mov esi,ebx; xor esi,ecx; and esi,eax; xor esi,ecx
  add edx,esi; add edx,[edi+36];  add edx,dword ptr [MD5_K+36];  rol edx,12; add edx,eax
  mov esi,eax; xor esi,ebx; and esi,edx; xor esi,ebx
  add ecx,esi; add ecx,[edi+40];  add ecx,dword ptr [MD5_K+40];  rol ecx,17; add ecx,edx
  mov esi,edx; xor esi,eax; and esi,ecx; xor esi,eax
  add ebx,esi; add ebx,[edi+44];  add ebx,dword ptr [MD5_K+44];  rol ebx,22; add ebx,ecx
  mov esi,ecx; xor esi,edx; and esi,ebx; xor esi,edx
  add eax,esi; add eax,[edi+48];  add eax,dword ptr [MD5_K+48];  rol eax,7;  add eax,ebx
  mov esi,ebx; xor esi,ecx; and esi,eax; xor esi,ecx
  add edx,esi; add edx,[edi+52];  add edx,dword ptr [MD5_K+52];  rol edx,12; add edx,eax
  mov esi,eax; xor esi,ebx; and esi,edx; xor esi,ebx
  add ecx,esi; add ecx,[edi+56];  add ecx,dword ptr [MD5_K+56];  rol ecx,17; add ecx,edx
  mov esi,edx; xor esi,eax; and esi,ecx; xor esi,eax
  add ebx,esi; add ebx,[edi+60];  add ebx,dword ptr [MD5_K+60];  rol ebx,22; add ebx,ecx

  // ── Round 2: F = C xor (D and (B xor C)) ──
  mov esi,ebx; xor esi,ecx; and esi,edx; xor esi,ecx
  add eax,esi; add eax,[edi+4];   add eax,dword ptr [MD5_K+64];  rol eax,5;  add eax,ebx
  mov esi,eax; xor esi,ebx; and esi,ecx; xor esi,ebx
  add edx,esi; add edx,[edi+24];  add edx,dword ptr [MD5_K+68];  rol edx,9;  add edx,eax
  mov esi,edx; xor esi,eax; and esi,ebx; xor esi,eax
  add ecx,esi; add ecx,[edi+44];  add ecx,dword ptr [MD5_K+72];  rol ecx,14; add ecx,edx
  mov esi,ecx; xor esi,edx; and esi,eax; xor esi,edx
  add ebx,esi; add ebx,[edi];     add ebx,dword ptr [MD5_K+76];  rol ebx,20; add ebx,ecx
  mov esi,ebx; xor esi,ecx; and esi,edx; xor esi,ecx
  add eax,esi; add eax,[edi+20];  add eax,dword ptr [MD5_K+80];  rol eax,5;  add eax,ebx
  mov esi,eax; xor esi,ebx; and esi,ecx; xor esi,ebx
  add edx,esi; add edx,[edi+40];  add edx,dword ptr [MD5_K+84];  rol edx,9;  add edx,eax
  mov esi,edx; xor esi,eax; and esi,ebx; xor esi,eax
  add ecx,esi; add ecx,[edi+60];  add ecx,dword ptr [MD5_K+88];  rol ecx,14; add ecx,edx
  mov esi,ecx; xor esi,edx; and esi,eax; xor esi,edx
  add ebx,esi; add ebx,[edi+16];  add ebx,dword ptr [MD5_K+92];  rol ebx,20; add ebx,ecx
  mov esi,ebx; xor esi,ecx; and esi,edx; xor esi,ecx
  add eax,esi; add eax,[edi+36];  add eax,dword ptr [MD5_K+96];  rol eax,5;  add eax,ebx
  mov esi,eax; xor esi,ebx; and esi,ecx; xor esi,ebx
  add edx,esi; add edx,[edi+56];  add edx,dword ptr [MD5_K+100]; rol edx,9;  add edx,eax
  mov esi,edx; xor esi,eax; and esi,ebx; xor esi,eax
  add ecx,esi; add ecx,[edi+12];  add ecx,dword ptr [MD5_K+104]; rol ecx,14; add ecx,edx
  mov esi,ecx; xor esi,edx; and esi,eax; xor esi,edx
  add ebx,esi; add ebx,[edi+32];  add ebx,dword ptr [MD5_K+108]; rol ebx,20; add ebx,ecx
  mov esi,ebx; xor esi,ecx; and esi,edx; xor esi,ecx
  add eax,esi; add eax,[edi+52];  add eax,dword ptr [MD5_K+112]; rol eax,5;  add eax,ebx
  mov esi,eax; xor esi,ebx; and esi,ecx; xor esi,ebx
  add edx,esi; add edx,[edi+8];   add edx,dword ptr [MD5_K+116]; rol edx,9;  add edx,eax
  mov esi,edx; xor esi,eax; and esi,ebx; xor esi,eax
  add ecx,esi; add ecx,[edi+28];  add ecx,dword ptr [MD5_K+120]; rol ecx,14; add ecx,edx
  mov esi,ecx; xor esi,edx; and esi,eax; xor esi,edx
  add ebx,esi; add ebx,[edi+48];  add ebx,dword ptr [MD5_K+124]; rol ebx,20; add ebx,ecx

  // ── Round 3: F = B xor C xor D ──
  mov esi,ebx; xor esi,ecx; xor esi,edx
  add eax,esi; add eax,[edi+20];  add eax,dword ptr [MD5_K+128]; rol eax,4;  add eax,ebx
  mov esi,eax; xor esi,ebx; xor esi,ecx
  add edx,esi; add edx,[edi+32];  add edx,dword ptr [MD5_K+132]; rol edx,11; add edx,eax
  mov esi,edx; xor esi,eax; xor esi,ebx
  add ecx,esi; add ecx,[edi+44];  add ecx,dword ptr [MD5_K+136]; rol ecx,16; add ecx,edx
  mov esi,ecx; xor esi,edx; xor esi,eax
  add ebx,esi; add ebx,[edi+56];  add ebx,dword ptr [MD5_K+140]; rol ebx,23; add ebx,ecx
  mov esi,ebx; xor esi,ecx; xor esi,edx
  add eax,esi; add eax,[edi+4];   add eax,dword ptr [MD5_K+144]; rol eax,4;  add eax,ebx
  mov esi,eax; xor esi,ebx; xor esi,ecx
  add edx,esi; add edx,[edi+16];  add edx,dword ptr [MD5_K+148]; rol edx,11; add edx,eax
  mov esi,edx; xor esi,eax; xor esi,ebx
  add ecx,esi; add ecx,[edi+28];  add ecx,dword ptr [MD5_K+152]; rol ecx,16; add ecx,edx
  mov esi,ecx; xor esi,edx; xor esi,eax
  add ebx,esi; add ebx,[edi+40];  add ebx,dword ptr [MD5_K+156]; rol ebx,23; add ebx,ecx
  mov esi,ebx; xor esi,ecx; xor esi,edx
  add eax,esi; add eax,[edi+52];  add eax,dword ptr [MD5_K+160]; rol eax,4;  add eax,ebx
  mov esi,eax; xor esi,ebx; xor esi,ecx
  add edx,esi; add edx,[edi];     add edx,dword ptr [MD5_K+164]; rol edx,11; add edx,eax
  mov esi,edx; xor esi,eax; xor esi,ebx
  add ecx,esi; add ecx,[edi+12];  add ecx,dword ptr [MD5_K+168]; rol ecx,16; add ecx,edx
  mov esi,ecx; xor esi,edx; xor esi,eax
  add ebx,esi; add ebx,[edi+24];  add ebx,dword ptr [MD5_K+172]; rol ebx,23; add ebx,ecx
  mov esi,ebx; xor esi,ecx; xor esi,edx
  add eax,esi; add eax,[edi+36];  add eax,dword ptr [MD5_K+176]; rol eax,4;  add eax,ebx
  mov esi,eax; xor esi,ebx; xor esi,ecx
  add edx,esi; add edx,[edi+48];  add edx,dword ptr [MD5_K+180]; rol edx,11; add edx,eax
  mov esi,edx; xor esi,eax; xor esi,ebx
  add ecx,esi; add ecx,[edi+60];  add ecx,dword ptr [MD5_K+184]; rol ecx,16; add ecx,edx
  mov esi,ecx; xor esi,edx; xor esi,eax
  add ebx,esi; add ebx,[edi+8];   add ebx,dword ptr [MD5_K+188]; rol ebx,23; add ebx,ecx

  // ── Round 4: F = C xor (B or (not D)) ──
  mov esi,edx; not esi; or esi,ebx; xor esi,ecx
  add eax,esi; add eax,[edi];     add eax,dword ptr [MD5_K+192]; rol eax,6;  add eax,ebx
  mov esi,ecx; not esi; or esi,eax; xor esi,ebx
  add edx,esi; add edx,[edi+28];  add edx,dword ptr [MD5_K+196]; rol edx,10; add edx,eax
  mov esi,ebx; not esi; or esi,edx; xor esi,eax
  add ecx,esi; add ecx,[edi+56];  add ecx,dword ptr [MD5_K+200]; rol ecx,15; add ecx,edx
  mov esi,eax; not esi; or esi,ecx; xor esi,edx
  add ebx,esi; add ebx,[edi+20];  add ebx,dword ptr [MD5_K+204]; rol ebx,21; add ebx,ecx
  mov esi,edx; not esi; or esi,ebx; xor esi,ecx
  add eax,esi; add eax,[edi+48];  add eax,dword ptr [MD5_K+208]; rol eax,6;  add eax,ebx
  mov esi,ecx; not esi; or esi,eax; xor esi,ebx
  add edx,esi; add edx,[edi+12];  add edx,dword ptr [MD5_K+212]; rol edx,10; add edx,eax
  mov esi,ebx; not esi; or esi,edx; xor esi,eax
  add ecx,esi; add ecx,[edi+40];  add ecx,dword ptr [MD5_K+216]; rol ecx,15; add ecx,edx
  mov esi,eax; not esi; or esi,ecx; xor esi,edx
  add ebx,esi; add ebx,[edi+4];   add ebx,dword ptr [MD5_K+220]; rol ebx,21; add ebx,ecx
  mov esi,edx; not esi; or esi,ebx; xor esi,ecx
  add eax,esi; add eax,[edi+32];  add eax,dword ptr [MD5_K+224]; rol eax,6;  add eax,ebx
  mov esi,ecx; not esi; or esi,eax; xor esi,ebx
  add edx,esi; add edx,[edi+60];  add edx,dword ptr [MD5_K+228]; rol edx,10; add edx,eax
  mov esi,ebx; not esi; or esi,edx; xor esi,eax
  add ecx,esi; add ecx,[edi+24];  add ecx,dword ptr [MD5_K+232]; rol ecx,15; add ecx,edx
  mov esi,eax; not esi; or esi,ecx; xor esi,edx
  add ebx,esi; add ebx,[edi+52];  add ebx,dword ptr [MD5_K+236]; rol ebx,21; add ebx,ecx
  mov esi,edx; not esi; or esi,ebx; xor esi,ecx
  add eax,esi; add eax,[edi+16];  add eax,dword ptr [MD5_K+240]; rol eax,6;  add eax,ebx
  mov esi,ecx; not esi; or esi,eax; xor esi,ebx
  add edx,esi; add edx,[edi+44];  add edx,dword ptr [MD5_K+244]; rol edx,10; add edx,eax
  mov esi,ebx; not esi; or esi,edx; xor esi,eax
  add ecx,esi; add ecx,[edi+8];   add ecx,dword ptr [MD5_K+248]; rol ecx,15; add ecx,edx
  mov esi,eax; not esi; or esi,ecx; xor esi,edx
  add ebx,esi; add ebx,[edi+36];  add ebx,dword ptr [MD5_K+252]; rol ebx,21; add ebx,ecx

  add [ebp],    eax
  add [ebp+4],  ebx
  add [ebp+8],  ecx
  add [ebp+12], edx
  add edi, 64
  dec dword ptr [esp]
  jnz @@blk
  pop ecx
@@done:
  pop ebp
  pop edi
  pop esi
  pop ebx
end;
{$ELSE}
var
  LM: PCardinal;
  LBlk: NativeInt;
  I: Integer;
  A, B, C, D, LF, LTmp: Cardinal;
begin
  // 순수 Pascal 경로(CPUX64/CPUX86 밖)
  LM := PCardinal(ABlock);
  for LBlk := 0 to ABlocks - 1 do
  begin
    A := AState[0];
    B := AState[1];
    C := AState[2];
    D := AState[3];
    for I := 0 to 63 do
    begin
      case I shr 4 of
        0:
          LF := (B and C) or ((not B) and D);
        1:
          LF := (B and D) or (C and (not D));
        2:
          LF := B xor C xor D;
      else
        LF := C xor (B or (not D));
      end;

      LTmp := D;
      D := C;
      C := B;
      B := B + HashRotL32(A + LF + LM[MD5_G[I]] + MD5_K[I], MD5_S[I]);
      A := LTmp;
    end;

    Inc(AState[0], A);
    Inc(AState[1], B);
    Inc(AState[2], C);
    Inc(AState[3], D);
    Inc(LM, 16);
  end;
end;
{$IFEND}

{ TMD5Value }

procedure TMD5Value.Init;
begin
  FState[0] := $67452301;
  FState[1] := $efcdab89;
  FState[2] := $98badcfe;
  FState[3] := $10325476;
  FBufLen := 0;
  FTotalLen := 0;
end;

procedure TMD5Value.Update(const AData; ALen: NativeInt);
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
    MD5TransformBlocks(@FState[0], @FBuffer[0], 1);
    Inc(LSrc, LNeed);
    Dec(ALen, LNeed);
    FBufLen := 0;
  end;

  // 꽉 찬 블록은 복사 없이 원본에서 바로 처리한다.
  LBlocks := ALen div 64;
  if LBlocks > 0 then
  begin
    MD5TransformBlocks(@FState[0], LSrc, LBlocks);
    Inc(LSrc, LBlocks * 64);
    Dec(ALen, LBlocks * 64);
  end;

  if ALen > 0 then
  begin
    Move(LSrc^, FBuffer[0], ALen);
    FBufLen := ALen;
  end;
end;

procedure TMD5Value.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

function TMD5Value.Final: TMD5Digest;
var
  LBitLen: UInt64;
  LPad: array[0..71] of Byte;
  LPadLen: Integer;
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

  PUInt64(@LPad[LPadLen])^ := LBitLen;
  Update(LPad[0], LPadLen + 8);
  Move(FState[0], Result[0], 16);
  HashWipe(Self, SizeOf(Self));
end;

class function TMD5Value.Hash(const AData; ALen: NativeInt): TMD5Digest;
var
  LCtx: TMD5Value;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TMD5Value.HashBytes(const AData: TArray<Byte>): TMD5Digest;
var
  LCtx: TMD5Value;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

end.
