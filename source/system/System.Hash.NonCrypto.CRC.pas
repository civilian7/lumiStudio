/// <summary>
///   CRC — <b>비암호용</b> 오류 검출 부호. 폭 3~64비트의 아무 다항식이나 계산하는 일반 엔진과, 자주 쓰는 변형의
///   빠른 고정 함수(CRC-32·CRC-32C·CRC-64/XZ·CRC-64/ECMA-182).
/// </summary>
/// <remarks>
///   <para>전송·저장 중 우연한 손상을 잡는 용도다. 일부러 바꾼 데이터는 막지 못한다(CRC 를 맞추는 수정은 쉽다) —
///   위변조 검출에는 System.Hash.Crypto 의 HMAC 을 쓴다.</para>
///   <para>HashLib4Pascal(MIT, source/system/LICENSE-HashLib4Pascal.txt)의 HlpCRC·HlpCRCCore 를 다듬은 것이다 —
///   GF(2) 접기 상수 생성(리눅스 커널 gen-crc-consts.py 방식), slicing-by-16 표, PCLMULQDQ·VPCLMULQDQ 접기 커널.
///   매개변수 이름·check 값은 reveng CRC 카탈로그(https://reveng.sourceforge.io/crc-catalogue/)를 따른다.</para>
/// </remarks>
unit System.Hash.NonCrypto.CRC;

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
  ///   CRC 매개변수(reveng 카탈로그 표기). Poly 는 최상위 x^Width 항을 뺀 MSB-우선 표기다.
  /// </summary>
  TCrcModel = record
    /// <summary>CRC 비트 폭(3~64).</summary>
    Width: Integer;
    /// <summary>생성 다항식(MSB-우선, 최상위 항 제외).</summary>
    Poly: UInt64;
    /// <summary>레지스터 초기값(MSB-우선 표기).</summary>
    Init: UInt64;
    /// <summary>마지막에 XOR 하는 값.</summary>
    XorOut: UInt64;
    /// <summary>ASCII "123456789" 의 CRC — 매개변수가 맞는지 확인하는 값.</summary>
    Check: UInt64;
    /// <summary>입력 바이트를 LSB 부터 넣는가.</summary>
    RefIn: Boolean;
    /// <summary>결과를 비트 반전해 내는가.</summary>
    RefOut: Boolean;
  end;

  /// <summary>
  ///   일반 CRC 계산기(값 타입). Init(매개변수) → Update(여러 번) → Final.
  /// </summary>
  /// <remarks>
  ///   표(32KB)와 접기 상수는 (다항식·폭·반사) 마다 한 번 만들어 프로세스 끝까지 공유한다 — 계산기는 그 포인터만
  ///   든다. 관리형 필드가 없어 대입으로 복사·분기할 수 있다.
  /// </remarks>
  TCrcEngine = record
  strict private
    FEntry: Pointer;
    FState: UInt64;
    FMask: UInt64;
    FXorOut: UInt64;
    FWidth: Integer;
    FShift: Integer;
    FRefIn: Boolean;
    FRefOut: Boolean;
  public
    /// <summary>매개변수로 초기화한다. 폭이 3~64 밖이면 ERangeError.</summary>
    procedure Init(const AParams: TCrcModel);
    /// <summary>ALen 바이트를 더한다.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>바이트 배열 전체를 더한다.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>CRC 값(하위 Width 비트). 상태는 그대로 두므로 Update 를 이어 갈 수 있다.</summary>
    function Final: UInt64;
    /// <summary>메모리 블록의 CRC 를 한 번에 계산한다.</summary>
    class function Compute(const AParams: TCrcModel; const AData; ALen: NativeInt): UInt64; static;
  end;

const
  /// <summary>CRC-8/SMBUS.</summary>
  CRC8_SMBUS: TCrcModel = (Width: 8; Poly: $07; Init: $00; XorOut: $00; Check: $F4; RefIn: False; RefOut: False);
  /// <summary>CRC-8/MAXIM-DOW(1-Wire).</summary>
  CRC8_MAXIM_DOW: TCrcModel = (Width: 8; Poly: $31; Init: $00; XorOut: $00; Check: $A1; RefIn: True; RefOut: True);
  /// <summary>CRC-8/I-CODE.</summary>
  CRC8_I_CODE: TCrcModel = (Width: 8; Poly: $1D; Init: $FD; XorOut: $00; Check: $7E; RefIn: False; RefOut: False);
  /// <summary>CRC-8/ROHC.</summary>
  CRC8_ROHC: TCrcModel = (Width: 8; Poly: $07; Init: $FF; XorOut: $00; Check: $D0; RefIn: True; RefOut: True);
  /// <summary>CRC-8/I-432-1(흔히 CRC-8/CCITT, ITU).</summary>
  CRC8_I_432_1: TCrcModel = (Width: 8; Poly: $07; Init: $00; XorOut: $55; Check: $A1; RefIn: False; RefOut: False);
  /// <summary>CRC-16/ARC(CRC-16, LHA).</summary>
  CRC16_ARC: TCrcModel = (Width: 16; Poly: $8005; Init: $0000; XorOut: $0000; Check: $BB3D; RefIn: True; RefOut: True);
  /// <summary>CRC-16/IBM-3740(흔히 CCITT-FALSE).</summary>
  CRC16_IBM_3740: TCrcModel = (Width: 16; Poly: $1021; Init: $FFFF; XorOut: $0000; Check: $29B1; RefIn: False; RefOut: False);
  /// <summary>CRC-16/XMODEM(ZMODEM).</summary>
  CRC16_XMODEM: TCrcModel = (Width: 16; Poly: $1021; Init: $0000; XorOut: $0000; Check: $31C3; RefIn: False; RefOut: False);
  /// <summary>CRC-16/KERMIT(CCITT-TRUE).</summary>
  CRC16_KERMIT: TCrcModel = (Width: 16; Poly: $1021; Init: $0000; XorOut: $0000; Check: $2189; RefIn: True; RefOut: True);
  /// <summary>CRC-16/MODBUS.</summary>
  CRC16_MODBUS: TCrcModel = (Width: 16; Poly: $8005; Init: $FFFF; XorOut: $0000; Check: $4B37; RefIn: True; RefOut: True);
  /// <summary>CRC-16/IBM-SDLC(X-25, ISO-HDLC).</summary>
  CRC16_IBM_SDLC: TCrcModel = (Width: 16; Poly: $1021; Init: $FFFF; XorOut: $FFFF; Check: $906E; RefIn: True; RefOut: True);
  /// <summary>CRC-16/USB.</summary>
  CRC16_USB: TCrcModel = (Width: 16; Poly: $8005; Init: $FFFF; XorOut: $FFFF; Check: $B4C8; RefIn: True; RefOut: True);
  /// <summary>CRC-16/GENIBUS(EPC, DARC).</summary>
  CRC16_GENIBUS: TCrcModel = (Width: 16; Poly: $1021; Init: $FFFF; XorOut: $FFFF; Check: $D64E; RefIn: False; RefOut: False);
  /// <summary>CRC-16/MAXIM-DOW.</summary>
  CRC16_MAXIM_DOW: TCrcModel = (Width: 16; Poly: $8005; Init: $0000; XorOut: $FFFF; Check: $44C2; RefIn: True; RefOut: True);
  /// <summary>CRC-16/DNP.</summary>
  CRC16_DNP: TCrcModel = (Width: 16; Poly: $3D65; Init: $0000; XorOut: $FFFF; Check: $EA82; RefIn: True; RefOut: True);
  /// <summary>CRC-16/MCRF4XX.</summary>
  CRC16_MCRF4XX: TCrcModel = (Width: 16; Poly: $1021; Init: $FFFF; XorOut: $0000; Check: $6F91; RefIn: True; RefOut: True);
  /// <summary>CRC-16/SPI-FUJITSU(AUG-CCITT).</summary>
  CRC16_SPI_FUJITSU: TCrcModel = (Width: 16; Poly: $1021; Init: $1D0F; XorOut: $0000; Check: $E5CC; RefIn: False; RefOut: False);
  /// <summary>CRC-16/UMTS(BUYPASS).</summary>
  CRC16_UMTS: TCrcModel = (Width: 16; Poly: $8005; Init: $0000; XorOut: $0000; Check: $FEE8; RefIn: False; RefOut: False);
  /// <summary>CRC-24/OPENPGP.</summary>
  CRC24_OPENPGP: TCrcModel = (Width: 24; Poly: $864CFB; Init: $B704CE; XorOut: $000000; Check: $21CF02; RefIn: False; RefOut: False);
  /// <summary>CRC-32/ISO-HDLC(zlib·PKZIP·이더넷의 CRC-32).</summary>
  CRC32_ISO_HDLC: TCrcModel = (Width: 32; Poly: $04C11DB7; Init: $FFFFFFFF; XorOut: $FFFFFFFF; Check: $CBF43926; RefIn: True; RefOut: True);
  /// <summary>CRC-32/ISCSI(CRC-32C, Castagnoli).</summary>
  CRC32_ISCSI: TCrcModel = (Width: 32; Poly: $1EDC6F41; Init: $FFFFFFFF; XorOut: $FFFFFFFF; Check: $E3069283; RefIn: True; RefOut: True);
  /// <summary>CRC-32/BZIP2.</summary>
  CRC32_BZIP2: TCrcModel = (Width: 32; Poly: $04C11DB7; Init: $FFFFFFFF; XorOut: $FFFFFFFF; Check: $FC891918; RefIn: False; RefOut: False);
  /// <summary>CRC-32/MPEG-2.</summary>
  CRC32_MPEG2: TCrcModel = (Width: 32; Poly: $04C11DB7; Init: $FFFFFFFF; XorOut: $00000000; Check: $0376E6E7; RefIn: False; RefOut: False);
  /// <summary>CRC-32/CKSUM(POSIX cksum 의 CRC 부분 — 길이 덧붙이기는 하지 않는다).</summary>
  CRC32_CKSUM: TCrcModel = (Width: 32; Poly: $04C11DB7; Init: $00000000; XorOut: $FFFFFFFF; Check: $765E7680; RefIn: False; RefOut: False);
  /// <summary>CRC-32/JAMCRC.</summary>
  CRC32_JAMCRC: TCrcModel = (Width: 32; Poly: $04C11DB7; Init: $FFFFFFFF; XorOut: $00000000; Check: $340BC6D9; RefIn: True; RefOut: True);
  /// <summary>CRC-32/AIXM(CRC-32Q).</summary>
  CRC32_AIXM: TCrcModel = (Width: 32; Poly: $814141AB; Init: $00000000; XorOut: $00000000; Check: $3010BF7F; RefIn: False; RefOut: False);
  /// <summary>CRC-32/AUTOSAR.</summary>
  CRC32_AUTOSAR: TCrcModel = (Width: 32; Poly: $F4ACFB13; Init: $FFFFFFFF; XorOut: $FFFFFFFF; Check: $1697D06A; RefIn: True; RefOut: True);
  /// <summary>CRC-64/ECMA-182.</summary>
  CRC64_ECMA_182: TCrcModel = (Width: 64; Poly: $42F0E1EBA9EA3693; Init: 0; XorOut: 0; Check: $6C40DF5F0B497347; RefIn: False; RefOut: False);
  /// <summary>CRC-64/XZ(GO-ECMA).</summary>
  CRC64_XZ: TCrcModel = (Width: 64; Poly: $42F0E1EBA9EA3693; Init: UInt64($FFFFFFFFFFFFFFFF); XorOut: UInt64($FFFFFFFFFFFFFFFF); Check: UInt64($995DC9BBDF1939FA); RefIn: True; RefOut: True);
  /// <summary>CRC-64/GO-ISO.</summary>
  CRC64_GO_ISO: TCrcModel = (Width: 64; Poly: $000000000000001B; Init: UInt64($FFFFFFFFFFFFFFFF); XorOut: UInt64($FFFFFFFFFFFFFFFF); Check: UInt64($B90956C775A41001); RefIn: True; RefOut: True);
  /// <summary>CRC-64/WE.</summary>
  CRC64_WE: TCrcModel = (Width: 64; Poly: $42F0E1EBA9EA3693; Init: UInt64($FFFFFFFFFFFFFFFF); XorOut: UInt64($FFFFFFFFFFFFFFFF); Check: $62EC59E3F1A4F00A; RefIn: False; RefOut: False);
  /// <summary>CRC-64/NVME.</summary>
  CRC64_NVME: TCrcModel = (Width: 64; Poly: UInt64($AD93D23594C93659); Init: UInt64($FFFFFFFFFFFFFFFF); XorOut: UInt64($FFFFFFFFFFFFFFFF); Check: UInt64($AE8B14860A799888); RefIn: True; RefOut: True);

/// <summary>
///   CRC-32/ISO-HDLC(zlib crc32 와 같다). AInit 에 직전 결과를 주면 이어서 계산한다(처음은 0).
/// </summary>
function HashCrc32(const AData; ALen: NativeInt; AInit: UInt32 = 0): UInt32;
/// <summary>
///   CRC-32C(Castagnoli, iSCSI·SCTP·Kafka·ext4). AInit 에 직전 결과를 주면 이어서 계산한다(처음은 0).
/// </summary>
function HashCrc32C(const AData; ALen: NativeInt; AInit: UInt32 = 0): UInt32;
/// <summary>
///   CRC-64/XZ(xz·Go crc64.ECMA 표). AInit 에 직전 결과를 주면 이어서 계산한다(처음은 0).
/// </summary>
function HashCrc64Xz(const AData; ALen: NativeInt; AInit: UInt64 = 0): UInt64;
/// <summary>
///   CRC-64/ECMA-182(반사 없음, init·xorout 0). AInit 에 직전 결과를 주면 이어서 계산한다(처음은 0).
/// </summary>
function HashCrc64Ecma(const AData; ALen: NativeInt; AInit: UInt64 = 0): UInt64;

/// <summary>
///   카탈로그 이름(reveng 표기 또는 널리 쓰는 별칭, 대소문자 무관)으로 모델을 찾는다.
/// </summary>
/// <returns>찾으면 True. 모르는 이름이면 False 이고 AModel 은 0 으로 채운다.</returns>
function HashCrcModelByName(const AName: string; out AModel: TCrcModel): Boolean;
/// <summary>HashCrcModelByName 이 아는 이름 전부 — reveng 이름이 먼저, 별칭(CRC-16/CCITT-FALSE 등)이 뒤에 온다.</summary>
function HashCrcCatalog: TArray<string>;

/// <summary>
///   VPCLMULQDQ(256비트) 커널을 건너뛰고 PCLMULQDQ(128비트) 커널을 쓰게 한다. 시험·성능 비교용이다 —
///   VPCLMULQDQ 가 있는 PC 에서도 그것이 없는 CPU 의 경로를 돌려 볼 수 있게.
/// </summary>
/// <remarks>주의: 다른 스레드가 계산하는 중에 바꾸면 그 호출이 어느 커널로 끝날지 정해지지 않는다(결과는 같다).</remarks>
procedure HashCrcPreferPclmul(AValue: Boolean);

implementation

type
  // 접기 커널이 읽는 상수 배치 — 커널(.inc)의 고정 오프셋과 맞아야 한다(96바이트).
  TCrcFoldConstants = packed record
    Fold4x128: array[0..1] of UInt64;
    Fold1x128: array[0..1] of UInt64;
    Barrett: array[0..1] of UInt64;
    Fold8x128: array[0..1] of UInt64;
    BswapMask: array[0..15] of Byte;
    CrcBits: UInt64;
    BarrettShift: UInt64;
  end;

  TCrcTable = array[0..15, 0..255] of UInt64;

  PCrcEntry = ^TCrcEntry;
  TCrcEntry = record
    Next: PCrcEntry;
    Poly: UInt64;
    Width: Integer;
    Reflected: Boolean;
    Fold: TCrcFoldConstants;
    Table: TCrcTable;
  end;

  TCrcFoldFunc = function(AData: PByte; ALength: UInt32; AState: Pointer; AConstants: Pointer): UInt64; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}

  TUInt128 = record
    Lo, Hi: UInt64;
  end;

const
  // 접기 커널의 최소 입력. 16바이트부터 커널이 바이트 표·slicing 보다 빠르거나 같다(16바이트 약 10ns 대 20ns).
  FOLD_MIN_BYTES = 16;
  // 커널의 길이 인자는 UInt32 다 — 한 번에 이만큼씩 넘긴다(16의 배수).
  FOLD_MAX_CHUNK = 1024 * 1024 * 1024;

var
  GHead: PCrcEntry;
  GPreferPclmul: Boolean;
  GFoldReflected: TCrcFoldFunc;
  GFoldForward: TCrcFoldFunc;
  GCrc32: PCrcEntry;
  GCrc32C: PCrcEntry;
  GCrc64Ecma: PCrcEntry;
  GCrc64Xz: PCrcEntry;

{$REGION 'GF(2) 접기 상수'}
function BitLength64(A: UInt64): Integer;
begin
  Result := 0;
  while A <> 0 do
  begin
    Inc(Result);
    A := A shr 1;
  end;
end;

function BitLength128(const A: TUInt128): Integer;
begin
  if A.Hi <> 0 then
  begin
    Result := 64 + BitLength64(A.Hi);
  end
  else
  begin
    Result := BitLength64(A.Lo);
  end;
end;

function CLMul(A, B: UInt64): TUInt128;
var
  I: Integer;
begin
  Result.Lo := 0;
  Result.Hi := 0;
  for I := 0 to 63 do
  begin
    if (B and (UInt64(1) shl I)) <> 0 then
    begin
      Result.Lo := Result.Lo xor (A shl I);
      if I > 0 then
      begin
        Result.Hi := Result.Hi xor (A shr (64 - I));
      end;
    end;
  end;
end;

// AVal 에 G·x^AShift 를 XOR 한다(G = x^ABits + APoly).
procedure XorShiftedG(var AVal: TUInt128; APoly: UInt64; ABits, AShift: Integer);
var
  LGLo: UInt64;
  LGHi: UInt64;
  LLead: Integer;
begin
  LGLo := 0;
  LGHi := 0;
  LLead := ABits + AShift;
  if AShift < 64 then
  begin
    LGLo := APoly shl AShift;
    if AShift > 0 then
    begin
      LGHi := APoly shr (64 - AShift);
    end;
  end
  else
  begin
    LGHi := APoly shl (AShift - 64);
  end;

  if LLead < 64 then
  begin
    LGLo := LGLo xor (UInt64(1) shl LLead);
  end
  else
  begin
    LGHi := LGHi xor (UInt64(1) shl (LLead - 64));
  end;

  AVal.Lo := AVal.Lo xor LGLo;
  AVal.Hi := AVal.Hi xor LGHi;
end;

function PolyReduce(const A: TUInt128; APoly: UInt64; ABits: Integer): UInt64;
var
  LVal: TUInt128;
  LDeg: Integer;
begin
  LVal := A;
  while True do
  begin
    LDeg := BitLength128(LVal) - 1;
    if LDeg < ABits then
    begin
      Break;
    end;

    XorShiftedG(LVal, APoly, ABits, LDeg - ABits);
  end;

  Result := LVal.Lo;
end;

function PolyDiv(const A: TUInt128; APoly: UInt64; ABits: Integer): UInt64;
var
  LVal: TUInt128;
  LDeg: Integer;
begin
  LVal := A;
  Result := 0;
  while True do
  begin
    LDeg := BitLength128(LVal) - 1;
    if LDeg < ABits then
    begin
      Break;
    end;

    Result := Result xor (UInt64(1) shl (LDeg - ABits));
    XorShiftedG(LVal, APoly, ABits, LDeg - ABits);
  end;
end;

// x^N mod G — 제곱을 거듭해 계산한다.
function PowerMod(N: Integer; APoly: UInt64; ABits: Integer): UInt64;
var
  LBase: UInt64;
begin
  Result := 1;
  if N = 0 then
  begin
    Exit;
  end;

  LBase := 2;
  while N > 0 do
  begin
    if (N and 1) <> 0 then
    begin
      Result := PolyReduce(CLMul(Result, LBase), APoly, ABits);
    end;

    N := N shr 1;
    if N > 0 then
    begin
      LBase := PolyReduce(CLMul(LBase, LBase), APoly, ABits);
    end;
  end;
end;

function BitReverse(AValue: UInt64; ABits: Integer): UInt64;
begin
  // 64비트를 통째로 뒤집은 뒤 아래 ABits 만 남긴다.
  AValue := ((AValue shr 1) and $5555555555555555) or ((AValue and $5555555555555555) shl 1);
  AValue := ((AValue shr 2) and $3333333333333333) or ((AValue and $3333333333333333) shl 2);
  AValue := ((AValue shr 4) and $0F0F0F0F0F0F0F0F) or ((AValue and $0F0F0F0F0F0F0F0F) shl 4);
  AValue := HashBSwap64(AValue);
  Result := AValue shr (64 - ABits);
end;

procedure FoldConstPair(AStride: Integer; APoly: UInt64; ABits, AK: Integer; AReflected: Boolean;
  var APair: array of UInt64);
var
  LHi: UInt64;
  LLo: UInt64;
begin
  LHi := PowerMod(AStride + 64 + AK, APoly, ABits);
  LLo := PowerMod(AStride + AK, APoly, ABits);
  if AReflected then
  begin
    APair[0] := BitReverse(LHi shl (64 - ABits), 64);
    APair[1] := BitReverse(LLo shl (64 - ABits), 64);
  end
  else
  begin
    APair[0] := LLo;
    APair[1] := LHi;
  end;
end;

procedure GenerateFoldConstants(APoly: UInt64; ABits: Integer; AReflected: Boolean; out AConst: TCrcFoldConstants);
var
  LK: Integer;
  LDiv: TUInt128;
  I: Integer;
begin
  if AReflected then
  begin
    LK := ABits - 65;
  end
  else
  begin
    LK := 0;
  end;

  FoldConstPair(512, APoly, ABits, LK, AReflected, AConst.Fold4x128);
  FoldConstPair(128, APoly, ABits, LK, AReflected, AConst.Fold1x128);
  FoldConstPair(1024, APoly, ABits, LK, AReflected, AConst.Fold8x128);

  if AReflected then
  begin
    // LSB-우선: Barrett[0] = reflect(floor(x^(63+n) / G), 64), Barrett[1] = reflect(G, n+1)
    LDiv.Lo := 0;
    LDiv.Hi := 0;
    if 63 + ABits < 64 then
    begin
      LDiv.Lo := UInt64(1) shl (63 + ABits);
    end
    else
    begin
      LDiv.Hi := UInt64(1) shl (63 + ABits - 64);
    end;

    AConst.Barrett[0] := BitReverse(PolyDiv(LDiv, APoly, ABits), 64);
    if ABits < 64 then
    begin
      AConst.Barrett[1] := BitReverse(APoly shl (64 - ABits - 1), 64);
    end
    else
    begin
      AConst.Barrett[1] := BitReverse(APoly shr 1, 64);
    end;

    FillChar(AConst.BswapMask[0], 16, 0);
  end
  else
  begin
    // MSB-우선: Barrett[0] = floor(APoly·x^64 / G), Barrett[1] = G
    LDiv.Hi := APoly;
    LDiv.Lo := 0;
    AConst.Barrett[0] := PolyDiv(LDiv, APoly, ABits);
    if ABits < 64 then
    begin
      AConst.Barrett[1] := (UInt64(1) shl ABits) or APoly;
    end
    else
    begin
      AConst.Barrett[1] := APoly;
    end;

    for I := 0 to 15 do
    begin
      AConst.BswapMask[I] := Byte(15 - I);
    end;
  end;

  AConst.CrcBits := UInt64(ABits);
  if ABits < 64 then
  begin
    AConst.BarrettShift := UInt64(64 - ABits);
  end
  else
  begin
    AConst.BarrettShift := 0;
  end;
end;
{$ENDREGION}

{$REGION '표·캐시'}
function WidthMask(AWidth: Integer): UInt64; inline;
begin
  Result := (((UInt64(1) shl (AWidth - 1)) - 1) shl 1) or 1;
end;

procedure GenerateTable(AEntry: PCrcEntry);
var
  LCrc: UInt64;
  LPoly: UInt64;
  LHigh: UInt64;
  LMask: UInt64;
  LIdx: Integer;
  LRow: Integer;
  LBit: Integer;
begin
  if AEntry.Reflected then
  begin
    LPoly := BitReverse(AEntry.Poly, AEntry.Width);
    for LIdx := 0 to 255 do
    begin
      LCrc := UInt64(LIdx);
      for LRow := 0 to 15 do
      begin
        for LBit := 0 to 7 do
        begin
          LCrc := (LCrc shr 1) xor (UInt64(-Int64(LCrc and 1)) and LPoly);
        end;

        AEntry.Table[LRow, LIdx] := LCrc;
      end;
    end;
  end
  else
  begin
    LHigh := UInt64(1) shl (AEntry.Width - 1);
    LMask := WidthMask(AEntry.Width);
    for LIdx := 0 to 255 do
    begin
      LCrc := UInt64(LIdx) shl (AEntry.Width - 8);
      for LRow := 0 to 15 do
      begin
        for LBit := 0 to 7 do
        begin
          if (LCrc and LHigh) <> 0 then
          begin
            LCrc := ((LCrc shl 1) xor AEntry.Poly) and LMask;
          end
          else
          begin
            LCrc := (LCrc shl 1) and LMask;
          end;
        end;

        AEntry.Table[LRow, LIdx] := LCrc;
      end;
    end;
  end;
end;

function FindEntry(APoly: UInt64; AWidth: Integer; AReflected: Boolean): PCrcEntry;
begin
  Result := GHead;
  while Result <> nil do
  begin
    if (Result.Poly = APoly) and (Result.Width = AWidth) and (Result.Reflected = AReflected) then
    begin
      Exit;
    end;

    Result := Result.Next;
  end;
end;

// 표는 (다항식·엔진 폭·반사) 마다 하나를 만들어 끝까지 공유한다. 잠그지 않는다 — 항목은 다 채운 뒤 비교·교환으로만
// 머리에 걸고 그 뒤로 바꾸지 않는다. 경합에서 지면 남이 건 것을 쓰고 내 것은 버린다.
function GetEntry(APoly: UInt64; AWidth: Integer; AReflected: Boolean): PCrcEntry;
var
  LNew: PCrcEntry;
  LHead: PCrcEntry;
begin
  Result := FindEntry(APoly, AWidth, AReflected);
  if Result <> nil then
  begin
    Exit;
  end;

  New(LNew);
  LNew.Poly := APoly;
  LNew.Width := AWidth;
  LNew.Reflected := AReflected;
  GenerateTable(LNew);
  GenerateFoldConstants(APoly, AWidth, AReflected, LNew.Fold);
  repeat
    LHead := GHead;
    Result := FindEntry(APoly, AWidth, AReflected);
    if Result <> nil then
    begin
      Dispose(LNew);
      Exit;
    end;

    LNew.Next := LHead;
  until AtomicCmpExchange(Pointer(GHead), Pointer(LNew), Pointer(LHead)) = Pointer(LHead);

  Result := LNew;
end;

procedure FreeEntries;
var
  LNext: PCrcEntry;
begin
  while GHead <> nil do
  begin
    LNext := GHead.Next;
    Dispose(GHead);
    GHead := LNext;
  end;
end;
{$ENDREGION}

{$REGION '스칼라 경로'}
// 반사(LSB-우선) slicing-by-16 — 16바이트씩.
function FoldReflectedScalar(AEntry: PCrcEntry; AState: UInt64; AP: PByte; ALen: NativeInt): UInt64;
var
  T: ^TCrcTable;
begin
  T := @AEntry.Table;
  while ALen >= 16 do
  begin
    AState := T[15, AP[0] xor Byte(AState)]
      xor T[14, AP[1] xor Byte(AState shr 8)]
      xor T[13, AP[2] xor Byte(AState shr 16)]
      xor T[12, AP[3] xor Byte(AState shr 24)]
      xor T[11, AP[4] xor Byte(AState shr 32)]
      xor T[10, AP[5] xor Byte(AState shr 40)]
      xor T[9, AP[6] xor Byte(AState shr 48)]
      xor T[8, AP[7] xor Byte(AState shr 56)]
      xor T[7, AP[8]]
      xor T[6, AP[9]]
      xor T[5, AP[10]]
      xor T[4, AP[11]]
      xor T[3, AP[12]]
      xor T[2, AP[13]]
      xor T[1, AP[14]]
      xor T[0, AP[15]];
    Inc(AP, 16);
    Dec(ALen, 16);
  end;

  Result := AState;
end;

// 비반사(MSB-우선) slicing-by-16. AState 는 엔진 폭 안의 값이다.
function FoldForwardScalar(AEntry: PCrcEntry; AState: UInt64; AP: PByte; ALen: NativeInt): UInt64;
var
  T: ^TCrcTable;
  LWidth: Integer;
  LMask: UInt64;
  LBytes: Integer;
  LNew: UInt64;
  LCopy: UInt64;
  I: Integer;
begin
  T := @AEntry.Table;
  LWidth := AEntry.Width;
  LMask := WidthMask(LWidth);
  LBytes := (LWidth + 7) shr 3;
  while ALen >= 16 do
  begin
    LNew := 0;
    LCopy := AState;
    I := 0;
    while I < LBytes do
    begin
      LNew := LNew xor T[15 - I, AP[I] xor Byte(LCopy shr (LWidth - 8))];
      LCopy := (LCopy shl 8) and LMask;
      Inc(I);
    end;

    while I < 16 do
    begin
      LNew := LNew xor T[15 - I, AP[I]];
      Inc(I);
    end;

    AState := LNew;
    Inc(AP, 16);
    Dec(ALen, 16);
  end;

  Result := AState;
end;

function BytesReflected(AEntry: PCrcEntry; AState: UInt64; AP: PByte; ALen: NativeInt): UInt64;
var
  T: PUInt64;
begin
  T := @AEntry.Table[0, 0];
  while ALen > 0 do
  begin
    AState := (AState shr 8) xor T[Byte(AState xor AP^)];
    Inc(AP);
    Dec(ALen);
  end;

  Result := AState;
end;

function BytesForward(AEntry: PCrcEntry; AState: UInt64; AP: PByte; ALen: NativeInt): UInt64;
var
  T: PUInt64;
  LShift: Integer;
begin
  T := @AEntry.Table[0, 0];
  LShift := AEntry.Width - 8;
  while ALen > 0 do
  begin
    AState := (AState shl 8) xor T[Byte((AState shr LShift) xor AP^)];
    Inc(AP);
    Dec(ALen);
  end;

  Result := AState and WidthMask(AEntry.Width);
end;
{$ENDREGION}

{$REGION 'SIMD 커널'}
{$IF Defined(CPUX64)}
function FoldReflectedPclmul(AData: PByte; ALength: UInt32; AState: Pointer; AConstants: Pointer): UInt64; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.CRC.FoldReflectedPclmul.x64.inc}
end;

function FoldReflectedVpclmul(AData: PByte; ALength: UInt32; AState: Pointer; AConstants: Pointer): UInt64; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.CRC.FoldReflectedVpclmul.x64.inc}
end;

function FoldForwardPclmul(AData: PByte; ALength: UInt32; AState: Pointer; AConstants: Pointer): UInt64; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.CRC.FoldForwardPclmul.x64.inc}
end;

function FoldForwardVpclmul(AData: PByte; ALength: UInt32; AState: Pointer; AConstants: Pointer): UInt64; {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.CRC.FoldForwardVpclmul.x64.inc}
end;
{$IFEND}

procedure SelectCrc;
var
  LFeatures: THashCpuFeatures;
begin
  GFoldReflected := nil;
  GFoldForward := nil;
  LFeatures := HashCpuFeatures;
{$IF Defined(CPUX64)}
  if (hcVPCLMUL in LFeatures) and not GPreferPclmul then
  begin
    GFoldReflected := FoldReflectedVpclmul;
    GFoldForward := FoldForwardVpclmul;
  end
  else
  begin
    if hcPCLMUL in LFeatures then
    begin
      GFoldReflected := FoldReflectedPclmul;
      GFoldForward := FoldForwardPclmul;
    end;
  end;
{$IFEND}
end;
procedure HashCrcPreferPclmul(AValue: Boolean);
begin
  GPreferPclmul := AValue;
  SelectCrc;
end;
{$ENDREGION}

{$REGION '엔진'}
// 엔진 상태(반사면 반사 영역, 비반사면 엔진 폭 정렬)에 ALen 바이트를 더한다.
function CrcProcess(AEntry: PCrcEntry; AState: UInt64; AP: PByte; ALen: NativeInt): UInt64;
var
  LFold: TCrcFoldFunc;
  LChunk: NativeInt;
  LState: UInt64;
  LMask: UInt64;
begin
  LMask := WidthMask(AEntry.Width);
  // 주의: 접기 커널은 폭 8 이상만 받는다 — 더 좁은 반사 CRC 는 스칼라 표로 돈다.
  if (ALen >= FOLD_MIN_BYTES) and (AEntry.Width >= 8) then
  begin
    if AEntry.Reflected then
    begin
      LFold := GFoldReflected;
    end
    else
    begin
      LFold := GFoldForward;
    end;

    if @LFold <> nil then
    begin
      while ALen >= 16 do
      begin
        LChunk := ALen and not NativeInt(15);
        if LChunk > FOLD_MAX_CHUNK then
        begin
          LChunk := FOLD_MAX_CHUNK;
        end;

        if AEntry.Reflected then
        begin
          LState := AState;
        end
        else
        begin
          // 비반사 커널은 상태를 64비트 위쪽에 붙여 받는다.
          LState := AState shl (64 - AEntry.Width);
        end;

        AState := LFold(AP, UInt32(LChunk), @LState, @AEntry.Fold) and LMask;
        Inc(AP, LChunk);
        Dec(ALen, LChunk);
      end;
    end;
  end;

  if ALen >= 16 then
  begin
    if AEntry.Reflected then
    begin
      AState := FoldReflectedScalar(AEntry, AState, AP, ALen);
    end
    else
    begin
      AState := FoldForwardScalar(AEntry, AState, AP, ALen);
    end;

    Inc(AP, ALen and not NativeInt(15));
    ALen := ALen and 15;
  end;

  if AEntry.Reflected then
  begin
    Result := BytesReflected(AEntry, AState, AP, ALen);
  end
  else
  begin
    Result := BytesForward(AEntry, AState, AP, ALen);
  end;
end;
{$ENDREGION}

{ TCrcEngine }

procedure TCrcEngine.Init(const AParams: TCrcModel);
var
  LEngineWidth: Integer;
begin
  if (AParams.Width < 3) or (AParams.Width > 64) then
  begin
    System.Error(reRangeError);
  end;

  FWidth := AParams.Width;
  FRefIn := AParams.RefIn;
  FRefOut := AParams.RefOut;
  FXorOut := AParams.XorOut;
  // 8비트보다 좁은 비반사 CRC 는 폭 8 에 왼쪽 정렬해 돌리고 끝에서 되돌린다 — 바이트 표가 폭 8 이상을 전제한다.
  if (FWidth < 8) and not FRefIn then
  begin
    FShift := 8 - FWidth;
  end
  else
  begin
    FShift := 0;
  end;

  LEngineWidth := FWidth + FShift;
  FMask := WidthMask(LEngineWidth);
  FEntry := GetEntry((AParams.Poly and WidthMask(FWidth)) shl FShift, LEngineWidth, FRefIn);
  if FRefIn then
  begin
    FState := BitReverse(AParams.Init and WidthMask(FWidth), FWidth);
  end
  else
  begin
    FState := (AParams.Init and WidthMask(FWidth)) shl FShift;
  end;
end;

procedure TCrcEngine.Update(const AData; ALen: NativeInt);
begin
  if ALen > 0 then
  begin
    FState := CrcProcess(PCrcEntry(FEntry), FState, @AData, ALen) and FMask;
  end;
end;

procedure TCrcEngine.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

function TCrcEngine.Final: UInt64;
begin
  Result := FState shr FShift;
  if FRefIn xor FRefOut then
  begin
    Result := BitReverse(Result, FWidth);
  end;

  Result := (Result xor FXorOut) and WidthMask(FWidth);
end;

class function TCrcEngine.Compute(const AParams: TCrcModel; const AData; ALen: NativeInt): UInt64;
var
  LCrc: TCrcEngine;
begin
  LCrc.Init(AParams);
  LCrc.Update(AData, ALen);
  Result := LCrc.Final;
end;

function HashCrc32(const AData; ALen: NativeInt; AInit: UInt32): UInt32;
begin
  Result := AInit;
  if ALen > 0 then
  begin
    Result := UInt32(CrcProcess(GCrc32, UInt64(not AInit), @AData, ALen)) xor $FFFFFFFF;
  end;
end;

function HashCrc32C(const AData; ALen: NativeInt; AInit: UInt32): UInt32;
begin
  Result := AInit;
  if ALen > 0 then
  begin
    Result := UInt32(CrcProcess(GCrc32C, UInt64(not AInit), @AData, ALen)) xor $FFFFFFFF;
  end;
end;

function HashCrc64Xz(const AData; ALen: NativeInt; AInit: UInt64): UInt64;
begin
  Result := AInit;
  if ALen > 0 then
  begin
    Result := not CrcProcess(GCrc64Xz, not AInit, @AData, ALen);
  end;
end;

function HashCrc64Ecma(const AData; ALen: NativeInt; AInit: UInt64): UInt64;
begin
  Result := AInit;
  if ALen > 0 then
  begin
    Result := CrcProcess(GCrc64Ecma, AInit, @AData, ALen);
  end;
end;

type
  TCrcNamed = record
    Name: string;
    Model: TCrcModel;
  end;

const
  // reveng 이름, 그다음 별칭. 이름 비교는 ASCII 대소문자만 무시한다.
  CRC_CATALOG: array[0..36] of TCrcNamed = (
    (Name: 'CRC-8/SMBUS'; Model: (Width: 8; Poly: $07; Init: $00; XorOut: $00; Check: $F4; RefIn: False; RefOut: False)),
    (Name: 'CRC-8/MAXIM-DOW'; Model: (Width: 8; Poly: $31; Init: $00; XorOut: $00; Check: $A1; RefIn: True; RefOut: True)),
    (Name: 'CRC-8/I-CODE'; Model: (Width: 8; Poly: $1D; Init: $FD; XorOut: $00; Check: $7E; RefIn: False; RefOut: False)),
    (Name: 'CRC-8/ROHC'; Model: (Width: 8; Poly: $07; Init: $FF; XorOut: $00; Check: $D0; RefIn: True; RefOut: True)),
    (Name: 'CRC-8/I-432-1'; Model: (Width: 8; Poly: $07; Init: $00; XorOut: $55; Check: $A1; RefIn: False; RefOut: False)),
    (Name: 'CRC-16/ARC'; Model: (Width: 16; Poly: $8005; Init: $0000; XorOut: $0000; Check: $BB3D; RefIn: True; RefOut: True)),
    (Name: 'CRC-16/IBM-3740'; Model: (Width: 16; Poly: $1021; Init: $FFFF; XorOut: $0000; Check: $29B1; RefIn: False; RefOut: False)),
    (Name: 'CRC-16/XMODEM'; Model: (Width: 16; Poly: $1021; Init: $0000; XorOut: $0000; Check: $31C3; RefIn: False; RefOut: False)),
    (Name: 'CRC-16/KERMIT'; Model: (Width: 16; Poly: $1021; Init: $0000; XorOut: $0000; Check: $2189; RefIn: True; RefOut: True)),
    (Name: 'CRC-16/MODBUS'; Model: (Width: 16; Poly: $8005; Init: $FFFF; XorOut: $0000; Check: $4B37; RefIn: True; RefOut: True)),
    (Name: 'CRC-16/IBM-SDLC'; Model: (Width: 16; Poly: $1021; Init: $FFFF; XorOut: $FFFF; Check: $906E; RefIn: True; RefOut: True)),
    (Name: 'CRC-16/USB'; Model: (Width: 16; Poly: $8005; Init: $FFFF; XorOut: $FFFF; Check: $B4C8; RefIn: True; RefOut: True)),
    (Name: 'CRC-16/GENIBUS'; Model: (Width: 16; Poly: $1021; Init: $FFFF; XorOut: $FFFF; Check: $D64E; RefIn: False; RefOut: False)),
    (Name: 'CRC-16/MAXIM-DOW'; Model: (Width: 16; Poly: $8005; Init: $0000; XorOut: $FFFF; Check: $44C2; RefIn: True; RefOut: True)),
    (Name: 'CRC-16/DNP'; Model: (Width: 16; Poly: $3D65; Init: $0000; XorOut: $FFFF; Check: $EA82; RefIn: True; RefOut: True)),
    (Name: 'CRC-16/MCRF4XX'; Model: (Width: 16; Poly: $1021; Init: $FFFF; XorOut: $0000; Check: $6F91; RefIn: True; RefOut: True)),
    (Name: 'CRC-16/SPI-FUJITSU'; Model: (Width: 16; Poly: $1021; Init: $1D0F; XorOut: $0000; Check: $E5CC; RefIn: False; RefOut: False)),
    (Name: 'CRC-16/UMTS'; Model: (Width: 16; Poly: $8005; Init: $0000; XorOut: $0000; Check: $FEE8; RefIn: False; RefOut: False)),
    (Name: 'CRC-24/OPENPGP'; Model: (Width: 24; Poly: $864CFB; Init: $B704CE; XorOut: $000000; Check: $21CF02; RefIn: False; RefOut: False)),
    (Name: 'CRC-32/ISO-HDLC'; Model: (Width: 32; Poly: $04C11DB7; Init: $FFFFFFFF; XorOut: $FFFFFFFF; Check: $CBF43926; RefIn: True; RefOut: True)),
    (Name: 'CRC-32/ISCSI'; Model: (Width: 32; Poly: $1EDC6F41; Init: $FFFFFFFF; XorOut: $FFFFFFFF; Check: $E3069283; RefIn: True; RefOut: True)),
    (Name: 'CRC-32/BZIP2'; Model: (Width: 32; Poly: $04C11DB7; Init: $FFFFFFFF; XorOut: $FFFFFFFF; Check: $FC891918; RefIn: False; RefOut: False)),
    (Name: 'CRC-32/MPEG-2'; Model: (Width: 32; Poly: $04C11DB7; Init: $FFFFFFFF; XorOut: $00000000; Check: $0376E6E7; RefIn: False; RefOut: False)),
    (Name: 'CRC-32/CKSUM'; Model: (Width: 32; Poly: $04C11DB7; Init: $00000000; XorOut: $FFFFFFFF; Check: $765E7680; RefIn: False; RefOut: False)),
    (Name: 'CRC-32/JAMCRC'; Model: (Width: 32; Poly: $04C11DB7; Init: $FFFFFFFF; XorOut: $00000000; Check: $340BC6D9; RefIn: True; RefOut: True)),
    (Name: 'CRC-32/AIXM'; Model: (Width: 32; Poly: $814141AB; Init: $00000000; XorOut: $00000000; Check: $3010BF7F; RefIn: False; RefOut: False)),
    (Name: 'CRC-32/AUTOSAR'; Model: (Width: 32; Poly: $F4ACFB13; Init: $FFFFFFFF; XorOut: $FFFFFFFF; Check: $1697D06A; RefIn: True; RefOut: True)),
    (Name: 'CRC-64/ECMA-182'; Model: (Width: 64; Poly: $42F0E1EBA9EA3693; Init: 0; XorOut: 0; Check: $6C40DF5F0B497347; RefIn: False; RefOut: False)),
    (Name: 'CRC-64/XZ'; Model: (Width: 64; Poly: $42F0E1EBA9EA3693; Init: UInt64($FFFFFFFFFFFFFFFF); XorOut: UInt64($FFFFFFFFFFFFFFFF); Check: UInt64($995DC9BBDF1939FA); RefIn: True; RefOut: True)),
    (Name: 'CRC-64/GO-ISO'; Model: (Width: 64; Poly: $000000000000001B; Init: UInt64($FFFFFFFFFFFFFFFF); XorOut: UInt64($FFFFFFFFFFFFFFFF); Check: UInt64($B90956C775A41001); RefIn: True; RefOut: True)),
    (Name: 'CRC-64/WE'; Model: (Width: 64; Poly: $42F0E1EBA9EA3693; Init: UInt64($FFFFFFFFFFFFFFFF); XorOut: UInt64($FFFFFFFFFFFFFFFF); Check: $62EC59E3F1A4F00A; RefIn: False; RefOut: False)),
    (Name: 'CRC-64/NVME'; Model: (Width: 64; Poly: UInt64($AD93D23594C93659); Init: UInt64($FFFFFFFFFFFFFFFF); XorOut: UInt64($FFFFFFFFFFFFFFFF); Check: UInt64($AE8B14860A799888); RefIn: True; RefOut: True)),
    (Name: 'CRC-8/CCITT'; Model: (Width: 8; Poly: $07; Init: $00; XorOut: $55; Check: $A1; RefIn: False; RefOut: False)),
    (Name: 'CRC-16/CCITT-FALSE'; Model: (Width: 16; Poly: $1021; Init: $FFFF; XorOut: $0000; Check: $29B1; RefIn: False; RefOut: False)),
    (Name: 'CRC-16/X-25'; Model: (Width: 16; Poly: $1021; Init: $FFFF; XorOut: $FFFF; Check: $906E; RefIn: True; RefOut: True)),
    (Name: 'CRC-32/POSIX'; Model: (Width: 32; Poly: $04C11DB7; Init: $00000000; XorOut: $FFFFFFFF; Check: $765E7680; RefIn: False; RefOut: False)),
    (Name: 'CRC-32C'; Model: (Width: 32; Poly: $1EDC6F41; Init: $FFFFFFFF; XorOut: $FFFFFFFF; Check: $E3069283; RefIn: True; RefOut: True)));

function SameAsciiText(const A, B: string): Boolean;
var
  I: Integer;
  LA: Char;
  LB: Char;
begin
  if Length(A) <> Length(B) then
  begin
    Exit(False);
  end;

  for I := 1 to Length(A) do
  begin
    LA := A[I];
    LB := B[I];
    if (LA >= 'a') and (LA <= 'z') then
    begin
      Dec(LA, 32);
    end;

    if (LB >= 'a') and (LB <= 'z') then
    begin
      Dec(LB, 32);
    end;

    if LA <> LB then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

function HashCrcModelByName(const AName: string; out AModel: TCrcModel): Boolean;
var
  I: Integer;
begin
  for I := Low(CRC_CATALOG) to High(CRC_CATALOG) do
  begin
    if SameAsciiText(CRC_CATALOG[I].Name, AName) then
    begin
      AModel := CRC_CATALOG[I].Model;
      Exit(True);
    end;
  end;

  FillChar(AModel, SizeOf(AModel), 0);
  Result := False;
end;

function HashCrcCatalog: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(CRC_CATALOG));
  for I := 0 to High(CRC_CATALOG) do
  begin
    Result[I] := CRC_CATALOG[I].Name;
  end;
end;

initialization
  GCrc32 := GetEntry(CRC32_ISO_HDLC.Poly, 32, True);
  GCrc32C := GetEntry(CRC32_ISCSI.Poly, 32, True);
  GCrc64Xz := GetEntry(CRC64_XZ.Poly, 64, True);
  GCrc64Ecma := GetEntry(CRC64_ECMA_182.Poly, 64, False);
  HashRegisterSelector(SelectCrc);

finalization
  FreeEntries;

end.
