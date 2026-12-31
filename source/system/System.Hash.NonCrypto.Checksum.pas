/// <summary>
///   Adler-32 (RFC 1950, zlib): a non-cryptographic checksum.
/// </summary>
/// <remarks>
///   <para>The value appended at the end of a zlib stream. Faster than CRC-32 but weaker at detecting errors in short
///   input; for new formats CRC-32C of System.Hash.NonCrypto.CRC is recommended. Not for tamper detection.</para>
///   <para>Adapted from HlpAdler32 of HashLib4Pascal (MIT, source/system/LICENSE-HashLib4Pascal.txt) and its AVX2
///   block kernel.</para>
/// </remarks>
unit System.Hash.NonCrypto.Checksum;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

/// <summary>
///   Adler-32. Pass the previous result in AInit to continue (1 at first, same as zlib adler32).
/// </summary>
function HashAdler32(const AData; ALen: NativeInt; AInit: UInt32 = 1): UInt32;

implementation

type
  TAdlerBlocksProc = procedure(AData: PByte; ANumBlocks: UInt32; ASums, AConstants: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}

const
  ADLER_MOD = 65521;
  // 32비트 합이 넘치지 않고 mod 를 미룰 수 있는 최대 바이트 수(zlib NMAX).
  ADLER_NMAX = 5552;
  ADLER_BLOCK = 32;

  // 블록 커널 상수: 0..31 = 가중치 32..1, 32..63 = 16비트 1 의 반복.
  ADLER_CONSTANTS: array[0..63] of Byte = (
    32, 31, 30, 29, 28, 27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17,
    16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1,
    1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0,
    1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0);

var
  GBlocks: TAdlerBlocksProc;

{$IF Defined(CPUX64)}
procedure AdlerBlocksAvx2(AData: PByte; ANumBlocks: UInt32; ASums, AConstants: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.Adler32.BlocksAvx2.x64.inc}
end;
{$IFEND}

procedure SelectAdler;
var
  LFeatures: THashCpuFeatures;
begin
  GBlocks := nil;
  LFeatures := HashCpuFeatures;
{$IF Defined(CPUX64)}
  // AVX2 가 없으면 스칼라로 돈다(zlib 의 절반쯤) — SSSE3 커널은 시험할 PC 가 없어 두지 않는다.
  if hcAVX2 in LFeatures then
  begin
    GBlocks := AdlerBlocksAvx2;
  end;
{$IFEND}
end;

function HashAdler32(const AData; ALen: NativeInt; AInit: UInt32): UInt32;
var
  LP: PByte;
  LSums: array[0..1] of UInt32;
  LChunk: NativeInt;
  LBlocks: NativeInt;
  LBlocksProc: TAdlerBlocksProc;
begin
  LP := @AData;
  LSums[0] := AInit and $FFFF;
  LSums[1] := AInit shr 16;
  LBlocksProc := GBlocks;
  while ALen > 0 do
  begin
    LChunk := ALen;
    if LChunk > ADLER_NMAX then
    begin
      LChunk := ADLER_NMAX;
    end;

    Dec(ALen, LChunk);
    if @LBlocksProc <> nil then
    begin
      LBlocks := LChunk div ADLER_BLOCK;
      if LBlocks > 0 then
      begin
        LBlocksProc(LP, UInt32(LBlocks), @LSums[0], @ADLER_CONSTANTS[0]);
        Inc(LP, LBlocks * ADLER_BLOCK);
        Dec(LChunk, LBlocks * ADLER_BLOCK);
      end;
    end;

    while LChunk >= 8 do
    begin
      Inc(LSums[0], LP[0]);
      Inc(LSums[1], LSums[0]);
      Inc(LSums[0], LP[1]);
      Inc(LSums[1], LSums[0]);
      Inc(LSums[0], LP[2]);
      Inc(LSums[1], LSums[0]);
      Inc(LSums[0], LP[3]);
      Inc(LSums[1], LSums[0]);
      Inc(LSums[0], LP[4]);
      Inc(LSums[1], LSums[0]);
      Inc(LSums[0], LP[5]);
      Inc(LSums[1], LSums[0]);
      Inc(LSums[0], LP[6]);
      Inc(LSums[1], LSums[0]);
      Inc(LSums[0], LP[7]);
      Inc(LSums[1], LSums[0]);
      Inc(LP, 8);
      Dec(LChunk, 8);
    end;

    while LChunk > 0 do
    begin
      Inc(LSums[0], LP^);
      Inc(LSums[1], LSums[0]);
      Inc(LP);
      Dec(LChunk);
    end;

    LSums[0] := LSums[0] mod ADLER_MOD;
    LSums[1] := LSums[1] mod ADLER_MOD;
  end;

  Result := (LSums[1] shl 16) or LSums[0];
end;

initialization
  HashRegisterSelector(SelectAdler);

end.
