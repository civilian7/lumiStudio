/// <summary>
///   Common base of System.Hash.*: CPU feature detection, SIMD path selector registration, bit operations, hex
///   conversion, constant-time comparison. All core hash units use only this unit and System (fewer RTL dependencies
///   make porting to another compiler easy).
/// </summary>
/// <remarks>
///   CPU detection (cpuid, xgetbv) is adapted from HlpX86SimdFeatures of HashLib4Pascal (MIT,
///   source/system/LICENSE-HashLib4Pascal.txt).
/// </remarks>
unit System.Hash.Base;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

type
  /// <summary>x86 CPU features used to select hash paths.</summary>
  THashCpuFeature = (hcSSE2, hcSSSE3, hcSSE41, hcSSE42, hcAVX2, hcSHANI, hcPCLMUL, hcVPCLMUL);
  /// <summary>Set of CPU features.</summary>
  THashCpuFeatures = set of THashCpuFeature;

  /// <summary>Procedure by which an algorithm unit reselects its SIMD path. Must be a global procedure without arguments.</summary>
  THashSelector = procedure;

  /// <summary>16-byte (128-bit) digest: MD5 and so on.</summary>
  TDigest16 = array[0..15] of Byte;
  /// <summary>20-byte (160-bit) digest: SHA-1.</summary>
  TDigest20 = array[0..19] of Byte;
  /// <summary>28-byte (224-bit) digest: SHA-224, SHA-512/224, SHA3-224.</summary>
  TDigest28 = array[0..27] of Byte;
  /// <summary>32-byte (256-bit) digest: SHA-256, SHA-512/256, SHA3-256, BLAKE2s, BLAKE3.</summary>
  TDigest32 = array[0..31] of Byte;
  /// <summary>48-byte (384-bit) digest: SHA-384, SHA3-384.</summary>
  TDigest48 = array[0..47] of Byte;
  /// <summary>64-byte (512-bit) digest: SHA-512, SHA3-512, BLAKE2b.</summary>
  TDigest64 = array[0..63] of Byte;

/// <summary>CPU features usable now. Empty set when SIMD is off.</summary>
function HashCpuFeatures: THashCpuFeatures;
/// <summary>CPU features the hardware has (unchanged even when SIMD is off).</summary>
function HashCpuFeaturesDetected: THashCpuFeatures;
/// <summary>Turns SIMD paths on or off. When off, all algorithms run the scalar path.</summary>
/// <remarks>Warning: for testing and performance comparison. Changing it while another thread is hashing leaves it
///   undefined which path that call finishes on (the result is the same). Computations started after the change use
///   the new path.</remarks>
procedure HashSetSimdEnabled(AEnabled: Boolean);
/// <summary>Whether SIMD paths are on.</summary>
function HashSimdEnabled: Boolean;
/// <summary>Narrows the CPU features to use to AAllowed (intersected with the hardware). Recalls all selectors.</summary>
/// <remarks>Warning: for testing: to run the AVX2 path on a CPU with SHA-NI, remove hcSHANI.
///   To restore, use HashSetCpuFeatureMask(HashCpuFeaturesDetected).</remarks>
procedure HashSetCpuFeatureMask(const AAllowed: THashCpuFeatures);
/// <summary>Registers the path selector of an algorithm unit and calls it once right away (in unit initialization).</summary>
procedure HashRegisterSelector(ASelector: THashSelector);

/// <summary>32-bit rotate left.</summary>
function HashRotL32(AValue: UInt32; ABits: Integer): UInt32; inline;
/// <summary>32-bit rotate right.</summary>
function HashRotR32(AValue: UInt32; ABits: Integer): UInt32; inline;
/// <summary>64-bit rotate left.</summary>
function HashRotL64(AValue: UInt64; ABits: Integer): UInt64; inline;
/// <summary>64-bit rotate right.</summary>
function HashRotR64(AValue: UInt64; ABits: Integer): UInt64; inline;
/// <summary>32-bit byte order swap.</summary>
function HashBSwap32(AValue: UInt32): UInt32; inline;
/// <summary>64-bit byte order swap.</summary>
function HashBSwap64(AValue: UInt64): UInt64; inline;
/// <summary>Big-endian 32-bit read.</summary>
function HashLoadBE32(AP: PByte): UInt32; inline;
/// <summary>Big-endian 64-bit read.</summary>
function HashLoadBE64(AP: PByte): UInt64; inline;
/// <summary>Big-endian 32-bit write.</summary>
procedure HashStoreBE32(AP: PByte; AValue: UInt32); inline;
/// <summary>Big-endian 64-bit write.</summary>
procedure HashStoreBE64(AP: PByte; AValue: UInt64); inline;

/// <summary>Zeroes memory. Call before discarding secrets (keys, intermediate state).</summary>
procedure HashWipe(var ABuf; ALen: NativeInt);

/// <summary>ALen bytes as a lowercase hex string.</summary>
function HashToHex(const AData; ALen: NativeInt): string; overload;
/// <summary>A byte array as a lowercase hex string.</summary>
function HashToHex(const AData: TArray<Byte>): string; overload;
/// <summary>Hex string (case-insensitive) to bytes. False on odd length or a non-hex character.</summary>
function HashTryFromHex(const AHex: string; out AData: TArray<Byte>): Boolean;

/// <summary>Compares two memory blocks in constant time, so a MAC cannot be guessed byte by byte from timing.</summary>
function HashEqual(const A, B; ALen: NativeInt): Boolean; overload;
/// <summary>Compares two byte arrays in constant time. False at once if the lengths differ.</summary>
function HashEqual(const A, B: TArray<Byte>): Boolean; overload;

/// <summary>Copies a memory block into a new byte array.</summary>
function HashBytesOf(const AData; ALen: NativeInt): TArray<Byte>;

implementation

type
  TCpuIdResult = record
    RegEAX, RegEBX, RegECX, RegEDX: UInt32;
  end;

var
  GDetected: THashCpuFeatures;
  GSimdEnabled: Boolean = True;
  GAllowed: THashCpuFeatures = [Low(THashCpuFeature)..High(THashCpuFeature)];
  GSelectors: array[0..63] of THashSelector;
  GSelectorCount: Integer;

{$IF Defined(CPUX64)}
procedure CpuIdQuery(ALeaf, ASubLeaf: UInt32; out AResult: TCpuIdResult); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  .PUSHNV RBX
  mov eax, ecx
  mov ecx, edx
  cpuid
  mov dword ptr [r8], eax
  mov dword ptr [r8 + 4], ebx
  mov dword ptr [r8 + 8], ecx
  mov dword ptr [r8 + 12], edx
end;

procedure XGetBvQuery(out AResult: UInt64); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
asm
  .noframe
  mov r8, rcx
  xor ecx, ecx
  db $0F, $01, $D0
  mov dword ptr [r8], eax
  mov dword ptr [r8 + 4], edx
end;

function DetectFeatures: THashCpuFeatures;
var
  LId: TCpuIdResult;
  LMax: UInt32;
  LXcr0: UInt64;
  LAvxOs: Boolean;
begin
  Result := [];
  CpuIdQuery(0, 0, LId);
  LMax := LId.RegEAX;
  CpuIdQuery(1, 0, LId);
  if (LId.RegEDX and (1 shl 26)) = 0 then
  begin
    Exit;
  end;

  Include(Result, hcSSE2);
  if (LId.RegECX and (1 shl 9)) <> 0 then
  begin
    Include(Result, hcSSSE3);
  end;

  if (hcSSSE3 in Result) and ((LId.RegECX and (1 shl 19)) <> 0) then
  begin
    Include(Result, hcSSE41);
  end;

  if (hcSSE41 in Result) and ((LId.RegECX and (1 shl 20)) <> 0) then
  begin
    Include(Result, hcSSE42);
  end;

  if (LId.RegECX and (1 shl 1)) <> 0 then
  begin
    Include(Result, hcPCLMUL);
  end;

  // 주의: AVX2 는 CPU 비트만으로 부족하다 — OS 가 YMM 상태를 저장해야(OSXSAVE + XCR0 비트 1·2) 쓸 수 있다.
  LAvxOs := False;
  if (LId.RegECX and (1 shl 27)) <> 0 then
  begin
    LXcr0 := 0;
    XGetBvQuery(LXcr0);
    LAvxOs := (UInt32(LXcr0) and $06) = $06;
  end;

  if LMax >= 7 then
  begin
    CpuIdQuery(7, 0, LId);
    if LAvxOs and (hcSSE42 in Result) and ((LId.RegEBX and (1 shl 5)) <> 0) then
    begin
      Include(Result, hcAVX2);
    end;

    if (LId.RegEBX and (1 shl 29)) <> 0 then
    begin
      Include(Result, hcSHANI);
    end;

    if (hcAVX2 in Result) and ((LId.RegECX and (1 shl 10)) <> 0) then
    begin
      Include(Result, hcVPCLMUL);
    end;
  end;
end;
{$ELSE}
function DetectFeatures: THashCpuFeatures;
begin
  Result := [];
end;
{$IFEND}

function HashCpuFeatures: THashCpuFeatures;
begin
  if GSimdEnabled then
  begin
    Result := GDetected * GAllowed;
  end
  else
  begin
    Result := [];
  end;
end;

function HashCpuFeaturesDetected: THashCpuFeatures;
begin
  Result := GDetected;
end;

procedure ReselectAll;
var
  I: Integer;
begin
  for I := 0 to GSelectorCount - 1 do
  begin
    GSelectors[I]();
  end;
end;

procedure HashSetSimdEnabled(AEnabled: Boolean);
begin
  GSimdEnabled := AEnabled;
  ReselectAll;
end;

procedure HashSetCpuFeatureMask(const AAllowed: THashCpuFeatures);
begin
  GAllowed := AAllowed;
  ReselectAll;
end;

function HashSimdEnabled: Boolean;
begin
  Result := GSimdEnabled;
end;

procedure HashRegisterSelector(ASelector: THashSelector);
begin
  if GSelectorCount <= High(GSelectors) then
  begin
    GSelectors[GSelectorCount] := ASelector;
    Inc(GSelectorCount);
  end;

  ASelector();
end;

function HashRotL32(AValue: UInt32; ABits: Integer): UInt32;
begin
  Result := (AValue shl ABits) or (AValue shr (32 - ABits));
end;

function HashRotR32(AValue: UInt32; ABits: Integer): UInt32;
begin
  Result := (AValue shr ABits) or (AValue shl (32 - ABits));
end;

function HashRotL64(AValue: UInt64; ABits: Integer): UInt64;
begin
  Result := (AValue shl ABits) or (AValue shr (64 - ABits));
end;

function HashRotR64(AValue: UInt64; ABits: Integer): UInt64;
begin
  Result := (AValue shr ABits) or (AValue shl (64 - ABits));
end;

function HashBSwap32(AValue: UInt32): UInt32;
begin
  Result := (AValue shr 24) or ((AValue shr 8) and $FF00) or ((AValue shl 8) and $FF0000) or (AValue shl 24);
end;

function HashBSwap64(AValue: UInt64): UInt64;
begin
  Result := (UInt64(HashBSwap32(UInt32(AValue))) shl 32) or HashBSwap32(UInt32(AValue shr 32));
end;

function HashLoadBE32(AP: PByte): UInt32;
begin
  Result := HashBSwap32(PUInt32(AP)^);
end;

function HashLoadBE64(AP: PByte): UInt64;
begin
  Result := HashBSwap64(PUInt64(AP)^);
end;

procedure HashStoreBE32(AP: PByte; AValue: UInt32);
begin
  PUInt32(AP)^ := HashBSwap32(AValue);
end;

procedure HashStoreBE64(AP: PByte; AValue: UInt64);
begin
  PUInt64(AP)^ := HashBSwap64(AValue);
end;

procedure HashWipe(var ABuf; ALen: NativeInt);
begin
  // 주의: 별도 함수로 둔다 — 인라인으로 풀리면 곧 버릴 버퍼에 쓰는 것을 최적화기가 걷어 낼 여지가 생긴다.
  if ALen > 0 then
  begin
    FillChar(ABuf, ALen, 0);
  end;
end;

const
  HEX_DIGITS: array[0..15] of Char = ('0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f');

function HashToHex(const AData; ALen: NativeInt): string;
var
  LP: PByte;
  I: NativeInt;
begin
  SetLength(Result, ALen * 2);
  LP := @AData;
  for I := 0 to ALen - 1 do
  begin
    Result[I * 2 + 1] := HEX_DIGITS[LP[I] shr 4];
    Result[I * 2 + 2] := HEX_DIGITS[LP[I] and 15];
  end;
end;

function HashToHex(const AData: TArray<Byte>): string;
begin
  if Length(AData) = 0 then
  begin
    Result := '';
  end
  else
  begin
    Result := HashToHex(AData[0], Length(AData));
  end;
end;

function HexNibble(AChar: Char; out AValue: Byte): Boolean;
begin
  Result := True;
  case AChar of
    '0'..'9':
      AValue := Byte(Ord(AChar) - Ord('0'));
    'a'..'f':
      AValue := Byte(Ord(AChar) - Ord('a') + 10);
    'A'..'F':
      AValue := Byte(Ord(AChar) - Ord('A') + 10);
  else
    AValue := 0;
    Result := False;
  end;
end;

function HashTryFromHex(const AHex: string; out AData: TArray<Byte>): Boolean;
var
  I: Integer;
  LHi: Byte;
  LLo: Byte;
begin
  AData := nil;
  if Odd(Length(AHex)) then
  begin
    Exit(False);
  end;

  SetLength(AData, Length(AHex) div 2);
  for I := 0 to Length(AData) - 1 do
  begin
    if not HexNibble(AHex[I * 2 + 1], LHi) or not HexNibble(AHex[I * 2 + 2], LLo) then
    begin
      AData := nil;
      Exit(False);
    end;

    AData[I] := Byte((LHi shl 4) or LLo);
  end;

  Result := True;
end;

function HashEqual(const A, B; ALen: NativeInt): Boolean;
var
  LA: PByte;
  LB: PByte;
  LDiff: Byte;
  I: NativeInt;
begin
  LA := @A;
  LB := @B;
  LDiff := 0;
  for I := 0 to ALen - 1 do
  begin
    LDiff := LDiff or (LA[I] xor LB[I]);
  end;

  Result := LDiff = 0;
end;

function HashEqual(const A, B: TArray<Byte>): Boolean;
begin
  if Length(A) <> Length(B) then
  begin
    Exit(False);
  end;

  if Length(A) = 0 then
  begin
    Exit(True);
  end;

  Result := HashEqual(A[0], B[0], Length(A));
end;

function HashBytesOf(const AData; ALen: NativeInt): TArray<Byte>;
begin
  SetLength(Result, ALen);
  if ALen > 0 then
  begin
    Move(AData, Result[0], ALen);
  end;
end;

initialization
  GDetected := DetectFeatures;

end.
