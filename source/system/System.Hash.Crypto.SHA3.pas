/// <summary>
///   SHA-3 (SHA3-224/256/384/512) and SHAKE128/256: FIPS 202. Cryptographic.
/// </summary>
/// <remarks>
///   Adapted from HlpSHA3 (unrolled scalar Keccak-f[1600]) and the x86-64 kernels of HlpSHA3X86Backend (GPR and AVX2,
///   OpenSSL CRYPTOGAMS family) of HashLib4Pascal (MIT, source/system/LICENSE-HashLib4Pascal.txt).
///   x64 runs the permutation in GPR assembler. The HashLib AVX2 kernel is slower than GPR and was not brought over.
/// </remarks>
unit System.Hash.Crypto.SHA3;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

type
  /// <summary>Keccak sponge state (internal). Do not use directly; use TSHA3_* and TSHAKE*.</summary>
  /// <remarks>Has no managed fields, so assignment or Move duplicates it as is.</remarks>
  TKeccakState = record
    /// <summary>25-lane state (output in little-endian byte order as is).</summary>
    State: array[0..24] of UInt64;
    /// <summary>Buffer of the partial block (while absorbing); not used while squeezing.</summary>
    Buffer: array[0..167] of Byte;
    /// <summary>Bytes in the buffer while absorbing; bytes already output from the current block while squeezing.</summary>
    BufLen: Integer;
    /// <summary>Block size (rate, bytes).</summary>
    Rate: Integer;
    /// <summary>Whether padding was applied and it moved on to squeezing.</summary>
    Squeezing: Boolean;
    /// <summary>Clears with block size ARate.</summary>
    procedure Init(ARate: Integer);
    /// <summary>Absorbs input.</summary>
    procedure Absorb(AData: PByte; ALen: NativeInt);
    /// <summary>Closes absorption by appending the domain suffix bits ASuffix and pad10*1.</summary>
    procedure Finish(ASuffix: Byte);
    /// <summary>Squeezes out ALen bytes.</summary>
    procedure Squeeze(AOut: PByte; ALen: NativeInt);
  end;

  /// <summary>SHA3-224 (FIPS 202) streaming calculator (value type). Init → Update (many) → Final.</summary>
  TSHA3_224 = record
  strict private
    FCore: TKeccakState;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding and produces the digest. Init is needed before reuse.</summary>
    function Final: TDigest28;
    /// <summary>SHA3-224 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TDigest28; static;
    /// <summary>SHA3-224 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TDigest28; static;
  end;
  /// <summary>SHA3-256 (FIPS 202) streaming calculator (value type). Init → Update (many) → Final.</summary>
  TSHA3_256 = record
  strict private
    FCore: TKeccakState;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding and produces the digest. Init is needed before reuse.</summary>
    function Final: TDigest32;
    /// <summary>SHA3-256 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TDigest32; static;
    /// <summary>SHA3-256 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TDigest32; static;
  end;
  /// <summary>SHA3-384 (FIPS 202) streaming calculator (value type). Init → Update (many) → Final.</summary>
  TSHA3_384 = record
  strict private
    FCore: TKeccakState;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding and produces the digest. Init is needed before reuse.</summary>
    function Final: TDigest48;
    /// <summary>SHA3-384 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TDigest48; static;
    /// <summary>SHA3-384 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TDigest48; static;
  end;
  /// <summary>SHA3-512 (FIPS 202) streaming calculator (value type). Init → Update (many) → Final.</summary>
  TSHA3_512 = record
  strict private
    FCore: TKeccakState;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Can be called several times.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Appends padding and produces the digest. Init is needed before reuse.</summary>
    function Final: TDigest64;
    /// <summary>SHA3-512 of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt): TDigest64; static;
    /// <summary>SHA3-512 of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>): TDigest64; static;
  end;
  /// <summary>SHAKE128 (FIPS 202) extendable-output function (XOF). Init → Update (many) → Squeeze (many).</summary>
  TSHAKE128 = record
  strict private
    FCore: TKeccakState;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Ignored after Squeeze has been called.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Squeezes out ALen bytes. Repeated calls give continuing output.</summary>
    /// <remarks>Warning: the first Squeeze closes the input; later Updates do not go into the result.</remarks>
    procedure Squeeze(var AOut; ALen: NativeInt);
    /// <summary>Clears the state. Call after squeezing is done so no secret remains.</summary>
    procedure Clear;
    /// <summary>AOutLen bytes of SHAKE128 output of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt; AOutLen: Integer): TArray<Byte>; static;
    /// <summary>AOutLen bytes of SHAKE128 output of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>; AOutLen: Integer): TArray<Byte>; static;
  end;
  /// <summary>SHAKE256 (FIPS 202) extendable-output function (XOF). Init → Update (many) → Squeeze (many).</summary>
  TSHAKE256 = record
  strict private
    FCore: TKeccakState;
  public
    /// <summary>Resets to the initial state. Must be called before use.</summary>
    procedure Init;
    /// <summary>Adds ALen bytes. Ignored after Squeeze has been called.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Squeezes out ALen bytes. Repeated calls give continuing output.</summary>
    /// <remarks>Warning: the first Squeeze closes the input; later Updates do not go into the result.</remarks>
    procedure Squeeze(var AOut; ALen: NativeInt);
    /// <summary>Clears the state. Call after squeezing is done so no secret remains.</summary>
    procedure Clear;
    /// <summary>AOutLen bytes of SHAKE256 output of a memory block.</summary>
    class function Hash(const AData; ALen: NativeInt; AOutLen: Integer): TArray<Byte>; static;
    /// <summary>AOutLen bytes of SHAKE256 output of a byte array.</summary>
    class function HashBytes(const AData: TArray<Byte>; AOutLen: Integer): TArray<Byte>; static;
  end;

implementation

type
  TKeccakPermuteProc = procedure(AState: Pointer);
  TKeccakAbsorbProc = procedure(AState: Pointer; AData: PByte; ABlockCount: Int32; ABlockSize: Int32);

const
  SHA3_SUFFIX = $06;
  SHAKE_SUFFIX = $1F;

  KECCAK_RC: array[0..23] of UInt64 = (
    UInt64($0000000000000001), UInt64($0000000000008082),
    UInt64($800000000000808A), UInt64($8000000080008000),
    UInt64($000000000000808B), UInt64($0000000080000001),
    UInt64($8000000080008081), UInt64($8000000000008009),
    UInt64($000000000000008A), UInt64($0000000000000088),
    UInt64($0000000080008009), UInt64($000000008000000A),
    UInt64($000000008000808B), UInt64($800000000000008B),
    UInt64($8000000000008089), UInt64($8000000000008003),
    UInt64($8000000000008002), UInt64($8000000000000080),
    UInt64($000000000000800A), UInt64($800000008000000A),
    UInt64($8000000080008081), UInt64($8000000000008080),
    UInt64($0000000080000001), UInt64($8000000080008008));

var
  GPermute: TKeccakPermuteProc;
  GAbsorb: TKeccakAbsorbProc;

procedure KeccakPermuteScalar(AState: Pointer);
var
  LPState: PUInt64;
  LDa, LDe, LDi, LDo, LDu: UInt64;
  Aba, Abe, Abi, Abo, Abu, Aga, Age, Agi, Ago, Agu, Aka, Ake, Aki, Ako, Aku,
    Ama, Ame, Ami, Amo, Amu, Asa, Ase, Asi, Aso, Asu, BCa, BCe, BCi, BCo, BCu,
    Eba, Ebe, Ebi, Ebo, Ebu, Ega, Ege, Egi, Ego, Egu, Eka, Eke, Eki, Eko, Eku,
    Ema, Eme, Emi, Emo, Emu, Esa, Ese, Esi, Eso, Esu: UInt64;
  LRound: Integer;
begin
  LPState := PUInt64(AState);
  Aba := LPState[0];
  Abe := LPState[1];
  Abi := LPState[2];
  Abo := LPState[3];
  Abu := LPState[4];
  Aga := LPState[5];
  Age := LPState[6];
  Agi := LPState[7];
  Ago := LPState[8];
  Agu := LPState[9];
  Aka := LPState[10];
  Ake := LPState[11];
  Aki := LPState[12];
  Ako := LPState[13];
  Aku := LPState[14];
  Ama := LPState[15];
  Ame := LPState[16];
  Ami := LPState[17];
  Amo := LPState[18];
  Amu := LPState[19];
  Asa := LPState[20];
  Ase := LPState[21];
  Asi := LPState[22];
  Aso := LPState[23];
  Asu := LPState[24];

  LRound := 0;
  while LRound < 24 do
  begin
    BCa := Aba xor Aga xor Aka xor Ama xor Asa;
    BCe := Abe xor Age xor Ake xor Ame xor Ase;
    BCi := Abi xor Agi xor Aki xor Ami xor Asi;
    BCo := Abo xor Ago xor Ako xor Amo xor Aso;
    BCu := Abu xor Agu xor Aku xor Amu xor Asu;

    LDa := BCu xor HashRotL64(BCe, 1);
    LDe := BCa xor HashRotL64(BCi, 1);
    LDi := BCe xor HashRotL64(BCo, 1);
    LDo := BCi xor HashRotL64(BCu, 1);
    LDu := BCo xor HashRotL64(BCa, 1);

    Aba := Aba xor LDa;
    BCa := Aba;
    Age := Age xor LDe;
    BCe := HashRotL64(Age, 44);
    Aki := Aki xor LDi;
    BCi := HashRotL64(Aki, 43);
    Amo := Amo xor LDo;
    BCo := HashRotL64(Amo, 21);
    Asu := Asu xor LDu;
    BCu := HashRotL64(Asu, 14);
    Eba := BCa xor ((not BCe) and BCi);
    Eba := Eba xor KECCAK_RC[LRound];
    Ebe := BCe xor ((not BCi) and BCo);
    Ebi := BCi xor ((not BCo) and BCu);
    Ebo := BCo xor ((not BCu) and BCa);
    Ebu := BCu xor ((not BCa) and BCe);

    Abo := Abo xor LDo;
    BCa := HashRotL64(Abo, 28);
    Agu := Agu xor LDu;
    BCe := HashRotL64(Agu, 20);
    Aka := Aka xor LDa;
    BCi := HashRotL64(Aka, 3);
    Ame := Ame xor LDe;
    BCo := HashRotL64(Ame, 45);
    Asi := Asi xor LDi;
    BCu := HashRotL64(Asi, 61);
    Ega := BCa xor ((not BCe) and BCi);
    Ege := BCe xor ((not BCi) and BCo);
    Egi := BCi xor ((not BCo) and BCu);
    Ego := BCo xor ((not BCu) and BCa);
    Egu := BCu xor ((not BCa) and BCe);

    Abe := Abe xor LDe;
    BCa := HashRotL64(Abe, 1);
    Agi := Agi xor LDi;
    BCe := HashRotL64(Agi, 6);
    Ako := Ako xor LDo;
    BCi := HashRotL64(Ako, 25);
    Amu := Amu xor LDu;
    BCo := HashRotL64(Amu, 8);
    Asa := Asa xor LDa;
    BCu := HashRotL64(Asa, 18);
    Eka := BCa xor ((not BCe) and BCi);
    Eke := BCe xor ((not BCi) and BCo);
    Eki := BCi xor ((not BCo) and BCu);
    Eko := BCo xor ((not BCu) and BCa);
    Eku := BCu xor ((not BCa) and BCe);

    Abu := Abu xor LDu;
    BCa := HashRotL64(Abu, 27);
    Aga := Aga xor LDa;
    BCe := HashRotL64(Aga, 36);
    Ake := Ake xor LDe;
    BCi := HashRotL64(Ake, 10);
    Ami := Ami xor LDi;
    BCo := HashRotL64(Ami, 15);
    Aso := Aso xor LDo;
    BCu := HashRotL64(Aso, 56);
    Ema := BCa xor ((not BCe) and BCi);
    Eme := BCe xor ((not BCi) and BCo);
    Emi := BCi xor ((not BCo) and BCu);
    Emo := BCo xor ((not BCu) and BCa);
    Emu := BCu xor ((not BCa) and BCe);

    Abi := Abi xor LDi;
    BCa := HashRotL64(Abi, 62);
    Ago := Ago xor LDo;
    BCe := HashRotL64(Ago, 55);
    Aku := Aku xor LDu;
    BCi := HashRotL64(Aku, 39);
    Ama := Ama xor LDa;
    BCo := HashRotL64(Ama, 41);
    Ase := Ase xor LDe;
    BCu := HashRotL64(Ase, 2);
    Esa := BCa xor ((not BCe) and BCi);
    Ese := BCe xor ((not BCi) and BCo);
    Esi := BCi xor ((not BCo) and BCu);
    Eso := BCo xor ((not BCu) and BCa);
    Esu := BCu xor ((not BCa) and BCe);

    BCa := Eba xor Ega xor Eka xor Ema xor Esa;
    BCe := Ebe xor Ege xor Eke xor Eme xor Ese;
    BCi := Ebi xor Egi xor Eki xor Emi xor Esi;
    BCo := Ebo xor Ego xor Eko xor Emo xor Eso;
    BCu := Ebu xor Egu xor Eku xor Emu xor Esu;

    LDa := BCu xor HashRotL64(BCe, 1);
    LDe := BCa xor HashRotL64(BCi, 1);
    LDi := BCe xor HashRotL64(BCo, 1);
    LDo := BCi xor HashRotL64(BCu, 1);
    LDu := BCo xor HashRotL64(BCa, 1);

    Eba := Eba xor LDa;
    BCa := Eba;
    Ege := Ege xor LDe;
    BCe := HashRotL64(Ege, 44);
    Eki := Eki xor LDi;
    BCi := HashRotL64(Eki, 43);
    Emo := Emo xor LDo;
    BCo := HashRotL64(Emo, 21);
    Esu := Esu xor LDu;
    BCu := HashRotL64(Esu, 14);
    Aba := BCa xor ((not BCe) and BCi);
    Aba := Aba xor KECCAK_RC[LRound + 1];
    Abe := BCe xor ((not BCi) and BCo);
    Abi := BCi xor ((not BCo) and BCu);
    Abo := BCo xor ((not BCu) and BCa);
    Abu := BCu xor ((not BCa) and BCe);

    Ebo := Ebo xor LDo;
    BCa := HashRotL64(Ebo, 28);
    Egu := Egu xor LDu;
    BCe := HashRotL64(Egu, 20);
    Eka := Eka xor LDa;
    BCi := HashRotL64(Eka, 3);
    Eme := Eme xor LDe;
    BCo := HashRotL64(Eme, 45);
    Esi := Esi xor LDi;
    BCu := HashRotL64(Esi, 61);
    Aga := BCa xor ((not BCe) and BCi);
    Age := BCe xor ((not BCi) and BCo);
    Agi := BCi xor ((not BCo) and BCu);
    Ago := BCo xor ((not BCu) and BCa);
    Agu := BCu xor ((not BCa) and BCe);

    Ebe := Ebe xor LDe;
    BCa := HashRotL64(Ebe, 1);
    Egi := Egi xor LDi;
    BCe := HashRotL64(Egi, 6);
    Eko := Eko xor LDo;
    BCi := HashRotL64(Eko, 25);
    Emu := Emu xor LDu;
    BCo := HashRotL64(Emu, 8);
    Esa := Esa xor LDa;
    BCu := HashRotL64(Esa, 18);
    Aka := BCa xor ((not BCe) and BCi);
    Ake := BCe xor ((not BCi) and BCo);
    Aki := BCi xor ((not BCo) and BCu);
    Ako := BCo xor ((not BCu) and BCa);
    Aku := BCu xor ((not BCa) and BCe);

    Ebu := Ebu xor LDu;
    BCa := HashRotL64(Ebu, 27);
    Ega := Ega xor LDa;
    BCe := HashRotL64(Ega, 36);
    Eke := Eke xor LDe;
    BCi := HashRotL64(Eke, 10);
    Emi := Emi xor LDi;
    BCo := HashRotL64(Emi, 15);
    Eso := Eso xor LDo;
    BCu := HashRotL64(Eso, 56);
    Ama := BCa xor ((not BCe) and BCi);
    Ame := BCe xor ((not BCi) and BCo);
    Ami := BCi xor ((not BCo) and BCu);
    Amo := BCo xor ((not BCu) and BCa);
    Amu := BCu xor ((not BCa) and BCe);

    Ebi := Ebi xor LDi;
    BCa := HashRotL64(Ebi, 62);
    Ego := Ego xor LDo;
    BCe := HashRotL64(Ego, 55);
    Eku := Eku xor LDu;
    BCi := HashRotL64(Eku, 39);
    Ema := Ema xor LDa;
    BCo := HashRotL64(Ema, 41);
    Ese := Ese xor LDe;
    BCu := HashRotL64(Ese, 2);
    Asa := BCa xor ((not BCe) and BCi);
    Ase := BCe xor ((not BCi) and BCo);
    Asi := BCi xor ((not BCo) and BCu);
    Aso := BCo xor ((not BCu) and BCa);
    Asu := BCu xor ((not BCa) and BCe);

    Inc(LRound, 2);
  end;

  LPState[0] := Aba;
  LPState[1] := Abe;
  LPState[2] := Abi;
  LPState[3] := Abo;
  LPState[4] := Abu;
  LPState[5] := Aga;
  LPState[6] := Age;
  LPState[7] := Agi;
  LPState[8] := Ago;
  LPState[9] := Agu;
  LPState[10] := Aka;
  LPState[11] := Ake;
  LPState[12] := Aki;
  LPState[13] := Ako;
  LPState[14] := Aku;
  LPState[15] := Ama;
  LPState[16] := Ame;
  LPState[17] := Ami;
  LPState[18] := Amo;
  LPState[19] := Amu;
  LPState[20] := Asa;
  LPState[21] := Ase;
  LPState[22] := Asi;
  LPState[23] := Aso;
  LPState[24] := Asu;
end;

procedure KeccakAbsorbScalar(AState: Pointer; AData: PByte; ABlockCount: Int32; ABlockSize: Int32);
var
  LPState: PUInt64;
  LWords: Integer;
  I: Integer;
  J: Integer;
begin
  LPState := PUInt64(AState);
  LWords := ABlockSize shr 3;
  for I := 0 to ABlockCount - 1 do
  begin
    for J := 0 to LWords - 1 do
    begin
      LPState[J] := LPState[J] xor PUInt64(AData + J * 8)^;
    end;

    KeccakPermuteScalar(AState);
    Inc(AData, ABlockSize);
  end;
end;

{$IF Defined(CPUX64)}
procedure KeccakF1600Gpr(AState: Pointer; AConstants: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.Keccak.Gpr.x64.inc}
end;

procedure KeccakF1600GprAbsorb(AState: Pointer; AData: PByte; ABlockCount: Int32; ABlockSize: Int32;
  AConstants: Pointer); {$IFNDEF MSWINDOWS}ms_abi_default;{$ENDIF}
{$I asm\System.Hash.Keccak.GprAbsorb.x64.inc}
end;

procedure KeccakPermuteGpr(AState: Pointer);
begin
  KeccakF1600Gpr(AState, @KECCAK_RC);
end;

procedure KeccakAbsorbGpr(AState: Pointer; AData: PByte; ABlockCount: Int32; ABlockSize: Int32);
begin
  KeccakF1600GprAbsorb(AState, AData, ABlockCount, ABlockSize, @KECCAK_RC);
end;
{$IFEND}

procedure SelectKeccak;
begin
  GPermute := KeccakPermuteScalar;
  GAbsorb := KeccakAbsorbScalar;
{$IF Defined(CPUX64)}
  if hcSSE2 in HashCpuFeatures then
  begin
    GPermute := KeccakPermuteGpr;
    GAbsorb := KeccakAbsorbGpr;
  end;
{$IFEND}
end;

{ TKeccakState }

procedure TKeccakState.Init(ARate: Integer);
begin
  FillChar(Self, SizeOf(Self), 0);
  Rate := ARate;
end;

procedure TKeccakState.Absorb(AData: PByte; ALen: NativeInt);
var
  LNeed: NativeInt;
  LBlocks: NativeInt;
begin
  if ALen <= 0 then
  begin
    Exit;
  end;

  if BufLen > 0 then
  begin
    LNeed := Rate - BufLen;
    if ALen < LNeed then
    begin
      Move(AData^, Buffer[BufLen], ALen);
      Inc(BufLen, ALen);
      Exit;
    end;

    Move(AData^, Buffer[BufLen], LNeed);
    GAbsorb(@State[0], @Buffer[0], 1, Rate);
    Inc(AData, LNeed);
    Dec(ALen, LNeed);
    BufLen := 0;
  end;

  // 주의: 커널의 블록 수 인자가 Int32 라 아주 큰 입력은 나눠 넘긴다.
  while ALen >= Rate do
  begin
    LBlocks := ALen div Rate;
    if LBlocks > $10000 then
    begin
      LBlocks := $10000;
    end;

    GAbsorb(@State[0], AData, Int32(LBlocks), Rate);
    Inc(AData, LBlocks * Rate);
    Dec(ALen, LBlocks * Rate);
  end;

  if ALen > 0 then
  begin
    Move(AData^, Buffer[0], ALen);
    BufLen := Integer(ALen);
  end;
end;

procedure TKeccakState.Finish(ASuffix: Byte);
begin
  FillChar(Buffer[BufLen], Rate - BufLen, 0);
  Buffer[BufLen] := ASuffix;
  Buffer[Rate - 1] := Buffer[Rate - 1] or $80;
  GAbsorb(@State[0], @Buffer[0], 1, Rate);
  FillChar(Buffer, SizeOf(Buffer), 0);
  BufLen := 0;
  Squeezing := True;
end;

procedure TKeccakState.Squeeze(AOut: PByte; ALen: NativeInt);
var
  LTake: NativeInt;
begin
  while ALen > 0 do
  begin
    if BufLen = Rate then
    begin
      GPermute(@State[0]);
      BufLen := 0;
    end;

    LTake := Rate - BufLen;
    if LTake > ALen then
    begin
      LTake := ALen;
    end;

    Move(PByte(@State[0])[BufLen], AOut^, LTake);
    Inc(BufLen, LTake);
    Inc(AOut, LTake);
    Dec(ALen, LTake);
  end;
end;

{ TSHA3_224 }

procedure TSHA3_224.Init;
begin
  FCore.Init(144);
end;

procedure TSHA3_224.Update(const AData; ALen: NativeInt);
begin
  FCore.Absorb(@AData, ALen);
end;

procedure TSHA3_224.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    FCore.Absorb(@AData[0], Length(AData));
  end;
end;

function TSHA3_224.Final: TDigest28;
begin
  FCore.Finish(SHA3_SUFFIX);
  Move(FCore.State[0], Result[0], 28);
  HashWipe(Self, SizeOf(Self));
end;

class function TSHA3_224.Hash(const AData; ALen: NativeInt): TDigest28;
var
  LCtx: TSHA3_224;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA3_224.HashBytes(const AData: TArray<Byte>): TDigest28;
var
  LCtx: TSHA3_224;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ TSHA3_256 }

procedure TSHA3_256.Init;
begin
  FCore.Init(136);
end;

procedure TSHA3_256.Update(const AData; ALen: NativeInt);
begin
  FCore.Absorb(@AData, ALen);
end;

procedure TSHA3_256.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    FCore.Absorb(@AData[0], Length(AData));
  end;
end;

function TSHA3_256.Final: TDigest32;
begin
  FCore.Finish(SHA3_SUFFIX);
  Move(FCore.State[0], Result[0], 32);
  HashWipe(Self, SizeOf(Self));
end;

class function TSHA3_256.Hash(const AData; ALen: NativeInt): TDigest32;
var
  LCtx: TSHA3_256;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA3_256.HashBytes(const AData: TArray<Byte>): TDigest32;
var
  LCtx: TSHA3_256;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ TSHA3_384 }

procedure TSHA3_384.Init;
begin
  FCore.Init(104);
end;

procedure TSHA3_384.Update(const AData; ALen: NativeInt);
begin
  FCore.Absorb(@AData, ALen);
end;

procedure TSHA3_384.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    FCore.Absorb(@AData[0], Length(AData));
  end;
end;

function TSHA3_384.Final: TDigest48;
begin
  FCore.Finish(SHA3_SUFFIX);
  Move(FCore.State[0], Result[0], 48);
  HashWipe(Self, SizeOf(Self));
end;

class function TSHA3_384.Hash(const AData; ALen: NativeInt): TDigest48;
var
  LCtx: TSHA3_384;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA3_384.HashBytes(const AData: TArray<Byte>): TDigest48;
var
  LCtx: TSHA3_384;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ TSHA3_512 }

procedure TSHA3_512.Init;
begin
  FCore.Init(72);
end;

procedure TSHA3_512.Update(const AData; ALen: NativeInt);
begin
  FCore.Absorb(@AData, ALen);
end;

procedure TSHA3_512.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    FCore.Absorb(@AData[0], Length(AData));
  end;
end;

function TSHA3_512.Final: TDigest64;
begin
  FCore.Finish(SHA3_SUFFIX);
  Move(FCore.State[0], Result[0], 64);
  HashWipe(Self, SizeOf(Self));
end;

class function TSHA3_512.Hash(const AData; ALen: NativeInt): TDigest64;
var
  LCtx: TSHA3_512;
begin
  LCtx.Init;
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TSHA3_512.HashBytes(const AData: TArray<Byte>): TDigest64;
var
  LCtx: TSHA3_512;
begin
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ TSHAKE128 }

procedure TSHAKE128.Init;
begin
  FCore.Init(168);
end;

procedure TSHAKE128.Update(const AData; ALen: NativeInt);
begin
  if not FCore.Squeezing then
  begin
    FCore.Absorb(@AData, ALen);
  end;
end;

procedure TSHAKE128.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

procedure TSHAKE128.Squeeze(var AOut; ALen: NativeInt);
begin
  if not FCore.Squeezing then
  begin
    FCore.Finish(SHAKE_SUFFIX);
  end;

  FCore.Squeeze(@AOut, ALen);
end;

procedure TSHAKE128.Clear;
begin
  HashWipe(Self, SizeOf(Self));
end;

class function TSHAKE128.Hash(const AData; ALen: NativeInt; AOutLen: Integer): TArray<Byte>;
var
  LCtx: TSHAKE128;
begin
  SetLength(Result, AOutLen);
  LCtx.Init;
  LCtx.Update(AData, ALen);
  if AOutLen > 0 then
  begin
    LCtx.Squeeze(Result[0], AOutLen);
  end;

  LCtx.Clear;
end;

class function TSHAKE128.HashBytes(const AData: TArray<Byte>; AOutLen: Integer): TArray<Byte>;
var
  LCtx: TSHAKE128;
begin
  SetLength(Result, AOutLen);
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  if AOutLen > 0 then
  begin
    LCtx.Squeeze(Result[0], AOutLen);
  end;

  LCtx.Clear;
end;

{ TSHAKE256 }

procedure TSHAKE256.Init;
begin
  FCore.Init(136);
end;

procedure TSHAKE256.Update(const AData; ALen: NativeInt);
begin
  if not FCore.Squeezing then
  begin
    FCore.Absorb(@AData, ALen);
  end;
end;

procedure TSHAKE256.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

procedure TSHAKE256.Squeeze(var AOut; ALen: NativeInt);
begin
  if not FCore.Squeezing then
  begin
    FCore.Finish(SHAKE_SUFFIX);
  end;

  FCore.Squeeze(@AOut, ALen);
end;

procedure TSHAKE256.Clear;
begin
  HashWipe(Self, SizeOf(Self));
end;

class function TSHAKE256.Hash(const AData; ALen: NativeInt; AOutLen: Integer): TArray<Byte>;
var
  LCtx: TSHAKE256;
begin
  SetLength(Result, AOutLen);
  LCtx.Init;
  LCtx.Update(AData, ALen);
  if AOutLen > 0 then
  begin
    LCtx.Squeeze(Result[0], AOutLen);
  end;

  LCtx.Clear;
end;

class function TSHAKE256.HashBytes(const AData: TArray<Byte>; AOutLen: Integer): TArray<Byte>;
var
  LCtx: TSHAKE256;
begin
  SetLength(Result, AOutLen);
  LCtx.Init;
  LCtx.UpdateBytes(AData);
  if AOutLen > 0 then
  begin
    LCtx.Squeeze(Result[0], AOutLen);
  end;

  LCtx.Clear;
end;

initialization
  HashRegisterSelector(SelectKeccak);

end.
