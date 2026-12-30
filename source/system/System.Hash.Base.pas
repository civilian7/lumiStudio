/// <summary>
///   System.Hash.* 공통 기반 — CPU 기능 판별, SIMD 경로 선택기 등록, 비트 연산, 16진 변환, 상수 시간 비교.
///   해시 핵심 유닛은 모두 이 유닛과 System 만 쓴다(RTL 의존을 줄여 다른 컴파일러로 옮기기 쉽게).
/// </summary>
/// <remarks>
///   CPU 판별(cpuid·xgetbv)은 HashLib4Pascal(MIT, source/system/LICENSE-HashLib4Pascal.txt)의 HlpX86SimdFeatures 를
///   다듬은 것이다.
/// </remarks>
unit System.Hash.Base;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

type
  /// <summary>해시 경로 선택에 쓰는 x86 CPU 기능.</summary>
  THashCpuFeature = (hcSSE2, hcSSSE3, hcSSE41, hcSSE42, hcAVX2, hcSHANI, hcPCLMUL, hcVPCLMUL);
  /// <summary>CPU 기능 집합.</summary>
  THashCpuFeatures = set of THashCpuFeature;

  /// <summary>알고리즘 유닛이 SIMD 경로를 다시 고르는 절차. 인자 없는 전역 절차여야 한다.</summary>
  THashSelector = procedure;

  /// <summary>16바이트(128비트) 다이제스트 — MD5 등.</summary>
  TDigest16 = array[0..15] of Byte;
  /// <summary>20바이트(160비트) 다이제스트 — SHA-1.</summary>
  TDigest20 = array[0..19] of Byte;
  /// <summary>28바이트(224비트) 다이제스트 — SHA-224·SHA-512/224·SHA3-224.</summary>
  TDigest28 = array[0..27] of Byte;
  /// <summary>32바이트(256비트) 다이제스트 — SHA-256·SHA-512/256·SHA3-256·BLAKE2s·BLAKE3.</summary>
  TDigest32 = array[0..31] of Byte;
  /// <summary>48바이트(384비트) 다이제스트 — SHA-384·SHA3-384.</summary>
  TDigest48 = array[0..47] of Byte;
  /// <summary>64바이트(512비트) 다이제스트 — SHA-512·SHA3-512·BLAKE2b.</summary>
  TDigest64 = array[0..63] of Byte;

/// <summary>지금 쓸 수 있는 CPU 기능. SIMD 를 끈 상태면 빈 집합이다.</summary>
function HashCpuFeatures: THashCpuFeatures;
/// <summary>하드웨어가 가진 CPU 기능(SIMD 를 꺼도 그대로다).</summary>
function HashCpuFeaturesDetected: THashCpuFeatures;
/// <summary>SIMD 경로를 켜거나 끈다. 끄면 모든 알고리즘이 스칼라 경로로 돈다.</summary>
/// <remarks>주의: 시험·성능 비교용이다. 다른 스레드가 해시하는 중에 바꾸면 그 호출은 어느 경로로 끝날지
///   정해지지 않는다(결과는 같다). 바꾼 뒤 새로 시작한 계산부터 새 경로를 쓴다.</remarks>
procedure HashSetSimdEnabled(AEnabled: Boolean);
/// <summary>SIMD 경로가 켜져 있는가.</summary>
function HashSimdEnabled: Boolean;
/// <summary>쓸 CPU 기능을 AAllowed 로 좁힌다(하드웨어가 가진 것과의 교집합). 모든 선택기를 다시 부른다.</summary>
/// <remarks>주의: 시험용이다 — SHA-NI 가 있는 CPU 에서 AVX2 경로를 돌려 보려면 hcSHANI 를 뺀다.
///   되돌릴 때는 HashSetCpuFeatureMask(HashCpuFeaturesDetected).</remarks>
procedure HashSetCpuFeatureMask(const AAllowed: THashCpuFeatures);
/// <summary>알고리즘 유닛의 경로 선택기를 등록하고 곧바로 한 번 부른다(유닛 initialization 에서).</summary>
procedure HashRegisterSelector(ASelector: THashSelector);

/// <summary>32비트 왼쪽 회전.</summary>
function HashRotL32(AValue: UInt32; ABits: Integer): UInt32; inline;
/// <summary>32비트 오른쪽 회전.</summary>
function HashRotR32(AValue: UInt32; ABits: Integer): UInt32; inline;
/// <summary>64비트 왼쪽 회전.</summary>
function HashRotL64(AValue: UInt64; ABits: Integer): UInt64; inline;
/// <summary>64비트 오른쪽 회전.</summary>
function HashRotR64(AValue: UInt64; ABits: Integer): UInt64; inline;
/// <summary>32비트 바이트 순서 뒤집기.</summary>
function HashBSwap32(AValue: UInt32): UInt32; inline;
/// <summary>64비트 바이트 순서 뒤집기.</summary>
function HashBSwap64(AValue: UInt64): UInt64; inline;
/// <summary>빅엔디언 32비트 읽기.</summary>
function HashLoadBE32(AP: PByte): UInt32; inline;
/// <summary>빅엔디언 64비트 읽기.</summary>
function HashLoadBE64(AP: PByte): UInt64; inline;
/// <summary>빅엔디언 32비트 쓰기.</summary>
procedure HashStoreBE32(AP: PByte; AValue: UInt32); inline;
/// <summary>빅엔디언 64비트 쓰기.</summary>
procedure HashStoreBE64(AP: PByte; AValue: UInt64); inline;

/// <summary>메모리를 0 으로 지운다. 비밀(키·중간 상태)을 버리기 전에 부른다.</summary>
procedure HashWipe(var ABuf; ALen: NativeInt);

/// <summary>ALen 바이트를 소문자 16진 문자열로.</summary>
function HashToHex(const AData; ALen: NativeInt): string; overload;
/// <summary>바이트 배열을 소문자 16진 문자열로.</summary>
function HashToHex(const AData: TArray<Byte>): string; overload;
/// <summary>16진 문자열(대소문자 무관)을 바이트로. 홀수 길이·16진이 아닌 문자가 있으면 False.</summary>
function HashTryFromHex(const AHex: string; out AData: TArray<Byte>): Boolean;

/// <summary>두 메모리 블록을 상수 시간에 비교한다 — 비교 시간으로 MAC 을 한 바이트씩 맞혀 가지 못하게.</summary>
function HashEqual(const A, B; ALen: NativeInt): Boolean; overload;
/// <summary>두 바이트 배열을 상수 시간에 비교한다. 길이가 다르면 곧바로 False.</summary>
function HashEqual(const A, B: TArray<Byte>): Boolean; overload;

/// <summary>메모리 블록을 새 바이트 배열로 복사한다.</summary>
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
