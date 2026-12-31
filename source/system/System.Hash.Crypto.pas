/// <summary>
///   Facade that selects a cryptographic hash by one algorithm value: digest (TDigest), HMAC (THmac, RFC 2104),
///   PBKDF2-HMAC (RFC 8018), HKDF (RFC 5869).
/// </summary>
/// <remarks>
///   Non-cryptographic hashes (CRC, Adler, xxHash, FNV, Murmur, SipHash, lookup3) are not in this unit but in
///   <c>System.Hash.NonCrypto.*</c>.
///   Warning: MD5 and SHA-1 have broken collision resistance. Use SHA-256 or higher for signatures and integrity in
///   new designs. They can still be used for old protocol compatibility (HTTP Digest, NTLM, TOTP, WebSocket handshake
///   etc.) and inside HMAC.
///   This unit raises no exceptions (it uses no RTL outside System): invalid arguments give an empty array.
/// </remarks>
unit System.Hash.Crypto;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.Hash.Base,
  System.Hash.Crypto.MD5,
  System.Hash.Crypto.SHA1,
  System.Hash.Crypto.SHA2,
  System.Hash.Crypto.SHA3,
  System.Hash.Crypto.BLAKE2,
  System.Hash.Crypto.BLAKE3;
{$ENDREGION}

type
  /// <summary>Digest algorithm.</summary>
  TDigestAlgo = (
    daMD5, daSHA1,
    daSHA224, daSHA256, daSHA384, daSHA512, daSHA512_224, daSHA512_256,
    daSHA3_224, daSHA3_256, daSHA3_384, daSHA3_512,
    daBLAKE2b_256, daBLAKE2b_512, daBLAKE2s_256, daBLAKE3);

  /// <summary>
  ///   Streaming digest whose algorithm is chosen at run time. Init → Update (many) → Final.
  /// </summary>
  /// <remarks>A value type without managed fields, so assignment duplicates the state (to reuse the same prefix several
  ///   times). It is a large record (about 2KB), so for frequent copies <see cref="CopyTo"/> is faster since it moves
  ///   only the used part.</remarks>
  TDigest = record
  strict private
    FAlgo: TDigestAlgo;
    FCtx: record
      case Integer of
        0: (MD5: TMD5Value);
        1: (SHA1: TSHA1);
        2: (SHA224: TSHA224);
        3: (SHA256: TSHA256);
        4: (SHA384: TSHA384);
        5: (SHA512: TSHA512);
        6: (SHA512_224: TSHA512_224);
        7: (SHA512_256: TSHA512_256);
        8: (SHA3_224: TSHA3_224);
        9: (SHA3_256: TSHA3_256);
        10: (SHA3_384: TSHA3_384);
        11: (SHA3_512: TSHA3_512);
        12: (BLAKE2b: TBLAKE2b);
        13: (BLAKE2s: TBLAKE2s);
        14: (BLAKE3: TBLAKE3);
    end;
    function ActiveSize: NativeInt;
  public
    /// <summary>Starts a new computation with AAlgo.</summary>
    procedure Init(AAlgo: TDigestAlgo);
    /// <summary>Adds ALen bytes.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a whole byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Writes DigestSize bytes of the digest to ADigest. Init is needed before reuse.</summary>
    procedure FinalTo(var ADigest);
    /// <summary>Returns the digest as a new array.</summary>
    function Final: TArray<Byte>;
    /// <summary>Duplicates the current state into ADest, moving only the used part.</summary>
    procedure CopyTo(var ADest: TDigest);
    /// <summary>Algorithm given to Init.</summary>
    function Algo: TDigestAlgo;
    /// <summary>Digest length of the algorithm (bytes).</summary>
    class function DigestSize(AAlgo: TDigestAlgo): Integer; static;
    /// <summary>Block length of the algorithm (bytes): the length HMAC pads the key to. For SHA-3 it is the rate.</summary>
    class function BlockSize(AAlgo: TDigestAlgo): Integer; static;
    /// <summary>Digest of a memory block.</summary>
    class function Hash(AAlgo: TDigestAlgo; const AData; ALen: NativeInt): TArray<Byte>; static;
    /// <summary>Digest of a byte array.</summary>
    class function HashBytes(AAlgo: TDigestAlgo; const AData: TArray<Byte>): TArray<Byte>; static;
  end;

  /// <summary>
  ///   HMAC (RFC 2104), used with every <see cref="TDigestAlgo"/>. Init (key) → Update → Final.
  /// </summary>
  /// <remarks>Holds the inner and outer states right after the key, so to MAC several messages with the same key,
  ///   duplicate the value after Init by assignment and the key processing is not repeated.</remarks>
  THmac = record
  strict private
    FInner: TDigest;
    FOuter: TDigest;
  public
    /// <summary>Starts with AAlgo and a key. A key longer than the block is hashed first (RFC 2104).</summary>
    procedure Init(AAlgo: TDigestAlgo; const AKey; AKeyLen: NativeInt);
    /// <summary>Starts with a byte array key.</summary>
    procedure InitBytes(AAlgo: TDigestAlgo; const AKey: TArray<Byte>);
    /// <summary>Adds ALen message bytes.</summary>
    procedure Update(const AData; ALen: NativeInt);
    /// <summary>Adds a message byte array.</summary>
    procedure UpdateBytes(const AData: TArray<Byte>);
    /// <summary>Writes DigestSize bytes of the MAC to AMac.</summary>
    procedure FinalTo(var AMac);
    /// <summary>Returns the MAC as a new array.</summary>
    function Final: TArray<Byte>;
    /// <summary>Duplicates the current state into ADest: faster than assignment (moves only the used part).</summary>
    procedure CopyTo(var ADest: THmac);
    /// <summary>Computes in one shot.</summary>
    class function Mac(AAlgo: TDigestAlgo; const AKey: TArray<Byte>; const AData; ALen: NativeInt): TArray<Byte>; static;
    /// <summary>Computes in one shot (byte array).</summary>
    class function MacBytes(AAlgo: TDigestAlgo; const AKey, AData: TArray<Byte>): TArray<Byte>; static;
  end;

/// <summary>
///   PBKDF2-HMAC (RFC 8018 §5.2): writes AOutLen bytes to AOut.
/// </summary>
/// <returns>False if AIterations is 0 or AOutLen is negative (nothing is written).</returns>
function Pbkdf2Hmac(AAlgo: TDigestAlgo; const APassword; APasswordLen: NativeInt; const ASalt; ASaltLen: NativeInt;
  AIterations: Cardinal; var AOut; AOutLen: NativeInt): Boolean; overload;
/// <summary>PBKDF2-HMAC (byte array). Empty array if the arguments are invalid.</summary>
function Pbkdf2Hmac(AAlgo: TDigestAlgo; const APassword, ASalt: TArray<Byte>; AIterations: Cardinal;
  AOutLen: Integer): TArray<Byte>; overload;

/// <summary>HKDF-Extract (RFC 5869 §2.2). If the salt is empty, zeros of the digest length are used.</summary>
function HkdfExtract(AAlgo: TDigestAlgo; const ASalt, AIkm: TArray<Byte>): TArray<Byte>;
/// <summary>HKDF-Expand (RFC 5869 §2.3). Empty array if ALen exceeds 255 × the digest length or is negative.</summary>
function HkdfExpand(AAlgo: TDigestAlgo; const APrk, AInfo: TArray<Byte>; ALen: Integer): TArray<Byte>;
/// <summary>HKDF (Extract then Expand).</summary>
function Hkdf(AAlgo: TDigestAlgo; const AIkm, ASalt, AInfo: TArray<Byte>; ALen: Integer): TArray<Byte>;

implementation

const
  DIGEST_SIZES: array[TDigestAlgo] of Integer = (
    16, 20,
    28, 32, 48, 64, 28, 32,
    28, 32, 48, 64,
    32, 64, 32, 32);

  BLOCK_SIZES: array[TDigestAlgo] of Integer = (
    64, 64,
    64, 64, 128, 128, 128, 128,
    144, 136, 104, 72,
    128, 128, 64, 64);

  MAX_DIGEST = 64;
  MAX_BLOCK = 144;

{ TDigest }

function TDigest.ActiveSize: NativeInt;
var
  LCtx: NativeInt;
begin
  case FAlgo of
    daMD5:
      LCtx := SizeOf(TMD5Value);
    daSHA1:
      LCtx := SizeOf(TSHA1);
    daSHA224:
      LCtx := SizeOf(TSHA224);
    daSHA256:
      LCtx := SizeOf(TSHA256);
    daSHA384:
      LCtx := SizeOf(TSHA384);
    daSHA512:
      LCtx := SizeOf(TSHA512);
    daSHA512_224:
      LCtx := SizeOf(TSHA512_224);
    daSHA512_256:
      LCtx := SizeOf(TSHA512_256);
    daSHA3_224:
      LCtx := SizeOf(TSHA3_224);
    daSHA3_256:
      LCtx := SizeOf(TSHA3_256);
    daSHA3_384:
      LCtx := SizeOf(TSHA3_384);
    daSHA3_512:
      LCtx := SizeOf(TSHA3_512);
    daBLAKE2b_256, daBLAKE2b_512:
      LCtx := SizeOf(TBLAKE2b);
    daBLAKE2s_256:
      LCtx := SizeOf(TBLAKE2s);
  else
    LCtx := SizeOf(TBLAKE3);
  end;

  Result := (PByte(@FCtx) - PByte(@Self)) + LCtx;
end;

procedure TDigest.Init(AAlgo: TDigestAlgo);
begin
  FAlgo := AAlgo;
  case AAlgo of
    daMD5:
      FCtx.MD5.Init;
    daSHA1:
      FCtx.SHA1.Init;
    daSHA224:
      FCtx.SHA224.Init;
    daSHA256:
      FCtx.SHA256.Init;
    daSHA384:
      FCtx.SHA384.Init;
    daSHA512:
      FCtx.SHA512.Init;
    daSHA512_224:
      FCtx.SHA512_224.Init;
    daSHA512_256:
      FCtx.SHA512_256.Init;
    daSHA3_224:
      FCtx.SHA3_224.Init;
    daSHA3_256:
      FCtx.SHA3_256.Init;
    daSHA3_384:
      FCtx.SHA3_384.Init;
    daSHA3_512:
      FCtx.SHA3_512.Init;
    daBLAKE2b_256:
      FCtx.BLAKE2b.Init(32);
    daBLAKE2b_512:
      FCtx.BLAKE2b.Init(64);
    daBLAKE2s_256:
      FCtx.BLAKE2s.Init(32);
    daBLAKE3:
      FCtx.BLAKE3.Init;
  end;
end;

procedure TDigest.Update(const AData; ALen: NativeInt);
begin
  case FAlgo of
    daMD5:
      FCtx.MD5.Update(AData, ALen);
    daSHA1:
      FCtx.SHA1.Update(AData, ALen);
    daSHA224:
      FCtx.SHA224.Update(AData, ALen);
    daSHA256:
      FCtx.SHA256.Update(AData, ALen);
    daSHA384:
      FCtx.SHA384.Update(AData, ALen);
    daSHA512:
      FCtx.SHA512.Update(AData, ALen);
    daSHA512_224:
      FCtx.SHA512_224.Update(AData, ALen);
    daSHA512_256:
      FCtx.SHA512_256.Update(AData, ALen);
    daSHA3_224:
      FCtx.SHA3_224.Update(AData, ALen);
    daSHA3_256:
      FCtx.SHA3_256.Update(AData, ALen);
    daSHA3_384:
      FCtx.SHA3_384.Update(AData, ALen);
    daSHA3_512:
      FCtx.SHA3_512.Update(AData, ALen);
    daBLAKE2b_256, daBLAKE2b_512:
      FCtx.BLAKE2b.Update(AData, ALen);
    daBLAKE2s_256:
      FCtx.BLAKE2s.Update(AData, ALen);
    daBLAKE3:
      FCtx.BLAKE3.Update(AData, ALen);
  end;
end;

procedure TDigest.UpdateBytes(const AData: TArray<Byte>);
begin
  if Length(AData) > 0 then
  begin
    Update(AData[0], Length(AData));
  end;
end;

procedure TDigest.FinalTo(var ADigest);
begin
  case FAlgo of
    daMD5:
      TDigest16(ADigest) := FCtx.MD5.Final;
    daSHA1:
      TDigest20(ADigest) := FCtx.SHA1.Final;
    daSHA224:
      TDigest28(ADigest) := FCtx.SHA224.Final;
    daSHA256:
      TDigest32(ADigest) := FCtx.SHA256.Final;
    daSHA384:
      TDigest48(ADigest) := FCtx.SHA384.Final;
    daSHA512:
      TDigest64(ADigest) := FCtx.SHA512.Final;
    daSHA512_224:
      TDigest28(ADigest) := FCtx.SHA512_224.Final;
    daSHA512_256:
      TDigest32(ADigest) := FCtx.SHA512_256.Final;
    daSHA3_224:
      TDigest28(ADigest) := FCtx.SHA3_224.Final;
    daSHA3_256:
      TDigest32(ADigest) := FCtx.SHA3_256.Final;
    daSHA3_384:
      TDigest48(ADigest) := FCtx.SHA3_384.Final;
    daSHA3_512:
      TDigest64(ADigest) := FCtx.SHA3_512.Final;
    daBLAKE2b_256, daBLAKE2b_512:
      FCtx.BLAKE2b.FinalTo(ADigest);
    daBLAKE2s_256:
      FCtx.BLAKE2s.FinalTo(ADigest);
    daBLAKE3:
      TDigest32(ADigest) := FCtx.BLAKE3.Final;
  end;
end;

function TDigest.Final: TArray<Byte>;
begin
  SetLength(Result, DIGEST_SIZES[FAlgo]);
  FinalTo(Result[0]);
end;

procedure TDigest.CopyTo(var ADest: TDigest);
begin
  Move(Self, ADest, ActiveSize);
end;

function TDigest.Algo: TDigestAlgo;
begin
  Result := FAlgo;
end;

class function TDigest.DigestSize(AAlgo: TDigestAlgo): Integer;
begin
  Result := DIGEST_SIZES[AAlgo];
end;

class function TDigest.BlockSize(AAlgo: TDigestAlgo): Integer;
begin
  Result := BLOCK_SIZES[AAlgo];
end;

class function TDigest.Hash(AAlgo: TDigestAlgo; const AData; ALen: NativeInt): TArray<Byte>;
var
  LCtx: TDigest;
begin
  LCtx.Init(AAlgo);
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function TDigest.HashBytes(AAlgo: TDigestAlgo; const AData: TArray<Byte>): TArray<Byte>;
var
  LCtx: TDigest;
begin
  LCtx.Init(AAlgo);
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ THmac }

procedure THmac.Init(AAlgo: TDigestAlgo; const AKey; AKeyLen: NativeInt);
var
  LBlock: array[0..MAX_BLOCK - 1] of Byte;
  LPad: array[0..MAX_BLOCK - 1] of Byte;
  LBlockSize: Integer;
  I: Integer;
begin
  LBlockSize := BLOCK_SIZES[AAlgo];
  FillChar(LBlock, SizeOf(LBlock), 0);
  if AKeyLen > LBlockSize then
  begin
    FInner.Init(AAlgo);
    FInner.Update(AKey, AKeyLen);
    FInner.FinalTo(LBlock[0]);
  end
  else
  begin
    if AKeyLen > 0 then
    begin
      Move(AKey, LBlock[0], AKeyLen);
    end;
  end;

  for I := 0 to LBlockSize - 1 do
  begin
    LPad[I] := LBlock[I] xor $36;
  end;

  FInner.Init(AAlgo);
  FInner.Update(LPad[0], LBlockSize);
  for I := 0 to LBlockSize - 1 do
  begin
    LPad[I] := LBlock[I] xor $5C;
  end;

  FOuter.Init(AAlgo);
  FOuter.Update(LPad[0], LBlockSize);
  HashWipe(LBlock, SizeOf(LBlock));
  HashWipe(LPad, SizeOf(LPad));
end;

procedure THmac.InitBytes(AAlgo: TDigestAlgo; const AKey: TArray<Byte>);
var
  LDummy: Byte;
begin
  if Length(AKey) = 0 then
  begin
    LDummy := 0;
    Init(AAlgo, LDummy, 0);
  end
  else
  begin
    Init(AAlgo, AKey[0], Length(AKey));
  end;
end;

procedure THmac.Update(const AData; ALen: NativeInt);
begin
  FInner.Update(AData, ALen);
end;

procedure THmac.UpdateBytes(const AData: TArray<Byte>);
begin
  FInner.UpdateBytes(AData);
end;

procedure THmac.FinalTo(var AMac);
var
  LInner: array[0..MAX_DIGEST - 1] of Byte;
begin
  FInner.FinalTo(LInner[0]);
  FOuter.Update(LInner[0], TDigest.DigestSize(FOuter.Algo));
  FOuter.FinalTo(AMac);
  HashWipe(LInner, SizeOf(LInner));
end;

function THmac.Final: TArray<Byte>;
begin
  SetLength(Result, TDigest.DigestSize(FOuter.Algo));
  FinalTo(Result[0]);
end;

procedure THmac.CopyTo(var ADest: THmac);
begin
  FInner.CopyTo(ADest.FInner);
  FOuter.CopyTo(ADest.FOuter);
end;

class function THmac.Mac(AAlgo: TDigestAlgo; const AKey: TArray<Byte>; const AData; ALen: NativeInt): TArray<Byte>;
var
  LCtx: THmac;
begin
  LCtx.InitBytes(AAlgo, AKey);
  LCtx.Update(AData, ALen);
  Result := LCtx.Final;
end;

class function THmac.MacBytes(AAlgo: TDigestAlgo; const AKey, AData: TArray<Byte>): TArray<Byte>;
var
  LCtx: THmac;
begin
  LCtx.InitBytes(AAlgo, AKey);
  LCtx.UpdateBytes(AData);
  Result := LCtx.Final;
end;

{ PBKDF2 }

function Pbkdf2Hmac(AAlgo: TDigestAlgo; const APassword; APasswordLen: NativeInt; const ASalt; ASaltLen: NativeInt;
  AIterations: Cardinal; var AOut; AOutLen: NativeInt): Boolean;
var
  LKeyed: THmac;
  LWork: THmac;
  LU: array[0..MAX_DIGEST - 1] of Byte;
  LT: array[0..MAX_DIGEST - 1] of Byte;
  LCounter: array[0..3] of Byte;
  LHashLen: Integer;
  LBlock: Cardinal;
  LDone: NativeInt;
  LTake: NativeInt;
  LIter: Cardinal;
  I: Integer;
  LOut: PByte;
begin
  if (AIterations = 0) or (AOutLen < 0) then
  begin
    Exit(False);
  end;

  Result := True;
  if AOutLen = 0 then
  begin
    Exit;
  end;

  LHashLen := TDigest.DigestSize(AAlgo);
  LKeyed.Init(AAlgo, APassword, APasswordLen);
  LOut := @AOut;
  LDone := 0;
  LBlock := 1;
  while LDone < AOutLen do
  begin
    // U1 = PRF(P, S || INT(i)) — 키를 넣은 상태를 복제해 키 처리를 블록·반복마다 되풀이하지 않는다.
    LKeyed.CopyTo(LWork);
    LWork.Update(ASalt, ASaltLen);
    HashStoreBE32(@LCounter[0], LBlock);
    LWork.Update(LCounter[0], 4);
    LWork.FinalTo(LU[0]);
    Move(LU[0], LT[0], LHashLen);
    LIter := 1;
    while LIter < AIterations do
    begin
      LKeyed.CopyTo(LWork);
      LWork.Update(LU[0], LHashLen);
      LWork.FinalTo(LU[0]);
      for I := 0 to LHashLen - 1 do
      begin
        LT[I] := LT[I] xor LU[I];
      end;

      Inc(LIter);
    end;

    LTake := AOutLen - LDone;
    if LTake > LHashLen then
    begin
      LTake := LHashLen;
    end;

    Move(LT[0], LOut[LDone], LTake);
    Inc(LDone, LTake);
    Inc(LBlock);
  end;

  HashWipe(LKeyed, SizeOf(LKeyed));
  HashWipe(LWork, SizeOf(LWork));
  HashWipe(LU, SizeOf(LU));
  HashWipe(LT, SizeOf(LT));
end;

function Pbkdf2Hmac(AAlgo: TDigestAlgo; const APassword, ASalt: TArray<Byte>; AIterations: Cardinal;
  AOutLen: Integer): TArray<Byte>;
var
  LDummy: Byte;
  LPass: PByte;
  LSalt: PByte;
begin
  Result := nil;
  if (AIterations = 0) or (AOutLen <= 0) then
  begin
    Exit;
  end;

  LDummy := 0;
  LPass := @LDummy;
  LSalt := @LDummy;
  if Length(APassword) > 0 then
  begin
    LPass := @APassword[0];
  end;

  if Length(ASalt) > 0 then
  begin
    LSalt := @ASalt[0];
  end;

  SetLength(Result, AOutLen);
  Pbkdf2Hmac(AAlgo, LPass^, Length(APassword), LSalt^, Length(ASalt), AIterations, Result[0], AOutLen);
end;

{ HKDF }

function HkdfExtract(AAlgo: TDigestAlgo; const ASalt, AIkm: TArray<Byte>): TArray<Byte>;
var
  LSalt: TArray<Byte>;
begin
  LSalt := ASalt;
  if Length(LSalt) = 0 then
  begin
    SetLength(LSalt, TDigest.DigestSize(AAlgo));
    FillChar(LSalt[0], Length(LSalt), 0);
  end;

  Result := THmac.MacBytes(AAlgo, LSalt, AIkm);
end;

function HkdfExpand(AAlgo: TDigestAlgo; const APrk, AInfo: TArray<Byte>; ALen: Integer): TArray<Byte>;
var
  LKeyed: THmac;
  LWork: THmac;
  LT: array[0..MAX_DIGEST - 1] of Byte;
  LHashLen: Integer;
  LCounter: Byte;
  LDone: Integer;
  LTake: Integer;
begin
  Result := nil;
  LHashLen := TDigest.DigestSize(AAlgo);
  if (ALen < 0) or (ALen > 255 * LHashLen) then
  begin
    Exit;
  end;

  if ALen = 0 then
  begin
    Exit;
  end;

  SetLength(Result, ALen);
  LKeyed.InitBytes(AAlgo, APrk);
  LDone := 0;
  LCounter := 1;
  while LDone < ALen do
  begin
    // T(i) = HMAC(PRK, T(i-1) || info || i), T(0) 은 빈 문자열
    LKeyed.CopyTo(LWork);
    if LCounter > 1 then
    begin
      LWork.Update(LT[0], LHashLen);
    end;

    LWork.UpdateBytes(AInfo);
    LWork.Update(LCounter, 1);
    LWork.FinalTo(LT[0]);
    LTake := ALen - LDone;
    if LTake > LHashLen then
    begin
      LTake := LHashLen;
    end;

    Move(LT[0], Result[LDone], LTake);
    Inc(LDone, LTake);
    Inc(LCounter);
  end;

  HashWipe(LKeyed, SizeOf(LKeyed));
  HashWipe(LWork, SizeOf(LWork));
  HashWipe(LT, SizeOf(LT));
end;

function Hkdf(AAlgo: TDigestAlgo; const AIkm, ASalt, AInfo: TArray<Byte>; ALen: Integer): TArray<Byte>;
var
  LPrk: TArray<Byte>;
begin
  LPrk := HkdfExtract(AAlgo, ASalt, AIkm);
  Result := HkdfExpand(AAlgo, LPrk, AInfo, ALen);
  if Length(LPrk) > 0 then
  begin
    HashWipe(LPrk[0], Length(LPrk));
  end;
end;

end.
