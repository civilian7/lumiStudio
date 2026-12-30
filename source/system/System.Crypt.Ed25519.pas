/// <summary>
///   Ed25519 signatures (RFC 8032): the same key and signature formats and the same verification rules as libsodium.
/// </summary>
/// <remarks>
///   <para>The 64-byte private key is a 32-byte seed + 32-byte public key, as in libsodium. Signatures are
///   deterministic, so the same key and message give output byte-identical to libsodium.</para>
///   <para>Verification follows libsodium's default rules: it rejects if S is L or greater, if R or the public key is
///   a small-order point, or if the public key is not canonical. The comparison is against the encoded R (cofactorless
///   verification).</para>
///   <para>Field arithmetic uses 16 16-bit limbs (Int64). One signature or verification takes a few ms, which is
///   enough for license and update checks done once at startup.</para>
///   Warning: signing uses only constant-time conditional swaps (cswap) on the secret scalar. Do not add branches or
///   table lookups that depend on the secret.
/// </remarks>
unit System.Crypt.Ed25519;

{$Q-}
{$R-}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

/// <summary>Creates the 32-byte public key from a 32-byte seed.</summary>
function Ed25519PublicKey(const ASeed: TBytes): TBytes;
/// <summary>Signs a message with the private key (64 bytes of seed + public key) and returns 64 bytes.</summary>
function Ed25519Sign(const AMsg, ASecretKey: TBytes): TBytes;
/// <summary>Verifies a signature. Returns False also when a length is wrong or the format is invalid.</summary>
function Ed25519Verify(const AMsg, ASignature, APublicKey: TBytes): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Hash.Crypto;
{$ENDREGION}

type
  TGf = array[0..15] of Int64;
  TPoint = array[0..3] of TGf;

const
  GF0: TGf = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
  GF1: TGf = (1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
  D: TGf = ($78a3, $1359, $4dca, $75eb, $d8ab, $4141, $0a4d, $0070, $e898, $7779, $4079, $8cc7, $fe73, $2b6f,
    $6cee, $5203);
  D2: TGf = ($f159, $26b2, $9b94, $ebd6, $b156, $8283, $149a, $00e0, $d130, $eef3, $80f2, $198e, $fce7, $56df,
    $d9dc, $2406);
  BX: TGf = ($d51a, $8f25, $2d60, $c956, $a7b2, $9525, $c760, $692c, $dc5c, $fdd6, $e231, $c0a4, $53fe, $cd6e,
    $36d3, $2169);
  BY: TGf = ($6658, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666, $6666,
    $6666, $6666);
  SQRTM1: TGf = ($a0b0, $4a0e, $1b27, $c4ee, $e478, $ad2f, $1806, $2f43, $d7a7, $3dfb, $0099, $2b4d, $df0b, $4fc1,
    $2480, $2b83);
  // 군의 위수 L = 2^252 + 27742317777372353535851937790883648493 (리틀 엔디언)
  L: array[0..31] of Int64 = ($ed, $d3, $f5, $5c, $1a, $63, $12, $58, $d6, $9c, $f7, $a2, $de, $f9, $de, $14,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, $10);

  // libsodium 의 작은 위수 점 목록 — 마지막 바이트는 부호 비트를 뺀 값으로 견준다
  SMALL_ORDER: array[0..6, 0..31] of Byte = (
    ($00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
     $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00),
    ($01, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
     $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00),
    ($26, $e8, $95, $8f, $c2, $b2, $27, $b0, $45, $c3, $f4, $89, $f2, $ef, $98, $f0,
     $d5, $df, $ac, $05, $d3, $c6, $33, $39, $b1, $38, $02, $88, $6d, $53, $fc, $05),
    ($c7, $17, $6a, $70, $3d, $4d, $d8, $4f, $ba, $3c, $0b, $76, $0d, $10, $67, $0f,
     $2a, $20, $53, $fa, $2c, $39, $cc, $c6, $4e, $c7, $fd, $77, $92, $ac, $03, $7a),
    ($ec, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff,
     $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $7f),
    ($ed, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff,
     $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $7f),
    ($ee, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff,
     $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $ff, $7f));

// 산술 오른쪽 이동 — 델파이의 shr 는 Int64 에도 논리 이동이라 음수 limb 의 올림수가 틀어진다.
function Sar(const AValue: Int64; const ABits: Integer): Int64; inline;
begin
  if AValue < 0 then
  begin
    Result := not ((not AValue) shr ABits);
  end
  else
  begin
    Result := AValue shr ABits;
  end;
end;

function Sha512(const AData: TBytes): TBytes;
begin
  Result := TDigest.HashBytes(daSHA512, AData);
end;

procedure Car(var O: TGf);
begin
  for var I := 0 to 15 do
  begin
    O[I] := O[I] + (Int64(1) shl 16);
    var C := Sar(O[I], 16);
    if I < 15 then
    begin
      O[I + 1] := O[I + 1] + C - 1;
    end
    else
    begin
      O[0] := O[0] + 38 * (C - 1);
    end;

    O[I] := O[I] - (C shl 16);
  end;
end;

procedure Sel(var P, Q: TGf; B: Int64);
begin
  var C := not (B - 1);
  for var I := 0 to 15 do
  begin
    var T := C and (P[I] xor Q[I]);
    P[I] := P[I] xor T;
    Q[I] := Q[I] xor T;
  end;
end;

procedure Pack(O: PByte; const N: TGf);
var
  M, T: TGf;
begin
  T := N;
  Car(T);
  Car(T);
  Car(T);
  for var J := 0 to 1 do
  begin
    M[0] := T[0] - $ffed;
    for var I := 1 to 14 do
    begin
      M[I] := T[I] - $ffff - ((M[I - 1] shr 16) and 1);
      M[I - 1] := M[I - 1] and $ffff;
    end;

    M[15] := T[15] - $7fff - ((M[14] shr 16) and 1);
    var B := (M[15] shr 16) and 1;
    M[14] := M[14] and $ffff;
    Sel(T, M, 1 - B);
  end;

  for var I := 0 to 15 do
  begin
    O[2 * I] := Byte(T[I]);
    O[2 * I + 1] := Byte(T[I] shr 8);
  end;
end;

function Neq(const A, B: TGf): Boolean;
var
  C, E: array[0..31] of Byte;
begin
  Pack(@C[0], A);
  Pack(@E[0], B);
  Result := not CompareMem(@C[0], @E[0], 32);
end;

function Parity(const A: TGf): Byte;
var
  E: array[0..31] of Byte;
begin
  Pack(@E[0], A);
  Result := E[0] and 1;
end;

procedure Unpack(var O: TGf; N: PByte);
begin
  for var I := 0 to 15 do
  begin
    O[I] := N[2 * I] + (Int64(N[2 * I + 1]) shl 8);
  end;

  O[15] := O[15] and $7fff;
end;

procedure Add(var O: TGf; const A, B: TGf);
begin
  for var I := 0 to 15 do
  begin
    O[I] := A[I] + B[I];
  end;
end;

procedure Sub(var O: TGf; const A, B: TGf);
begin
  for var I := 0 to 15 do
  begin
    O[I] := A[I] - B[I];
  end;
end;

procedure Mul(var O: TGf; const A, B: TGf);
var
  T: array[0..30] of Int64;
begin
  FillChar(T, SizeOf(T), 0);
  for var I := 0 to 15 do
  begin
    var LA := A[I];
    for var J := 0 to 15 do
    begin
      T[I + J] := T[I + J] + LA * B[J];
    end;
  end;

  for var I := 0 to 14 do
  begin
    T[I] := T[I] + 38 * T[I + 16];
  end;

  for var I := 0 to 15 do
  begin
    O[I] := T[I];
  end;

  Car(O);
  Car(O);
end;

procedure Sqr(var O: TGf; const A: TGf); inline;
begin
  Mul(O, A, A);
end;

procedure Inverse(var O: TGf; const I: TGf);
var
  C: TGf;
begin
  C := I;
  for var A := 253 downto 0 do
  begin
    Sqr(C, C);
    if (A <> 2) and (A <> 4) then
    begin
      Mul(C, C, I);
    end;
  end;

  O := C;
end;

procedure Pow2523(var O: TGf; const I: TGf);
var
  C: TGf;
begin
  C := I;
  for var A := 250 downto 0 do
  begin
    Sqr(C, C);
    if A <> 1 then
    begin
      Mul(C, C, I);
    end;
  end;

  O := C;
end;

procedure PointAdd(var P: TPoint; const Q: TPoint);
var
  A, B, C, E, F, G, H, T, DD: TGf;
begin
  Sub(A, P[1], P[0]);
  Sub(T, Q[1], Q[0]);
  Mul(A, A, T);
  Add(B, P[0], P[1]);
  Add(T, Q[0], Q[1]);
  Mul(B, B, T);
  Mul(C, P[3], Q[3]);
  Mul(C, C, D2);
  Mul(DD, P[2], Q[2]);
  Add(DD, DD, DD);
  Sub(E, B, A);
  Sub(F, DD, C);
  Add(G, DD, C);
  Add(H, B, A);
  Mul(P[0], E, F);
  Mul(P[1], H, G);
  Mul(P[2], G, F);
  Mul(P[3], E, H);
end;

procedure CSwap(var P, Q: TPoint; B: Byte);
begin
  for var I := 0 to 3 do
  begin
    Sel(P[I], Q[I], B);
  end;
end;

procedure PackPoint(R: PByte; const P: TPoint);
var
  TX, TY, ZI: TGf;
begin
  Inverse(ZI, P[2]);
  Mul(TX, P[0], ZI);
  Mul(TY, P[1], ZI);
  Pack(R, TY);
  R[31] := R[31] xor (Parity(TX) shl 7);
end;

procedure ScalarMult(var P: TPoint; var Q: TPoint; S: PByte);
begin
  P[0] := GF0;
  P[1] := GF1;
  P[2] := GF1;
  P[3] := GF0;
  for var I := 255 downto 0 do
  begin
    var B := (S[I div 8] shr (I and 7)) and 1;
    CSwap(P, Q, B);
    PointAdd(Q, P);
    PointAdd(P, P);
    CSwap(P, Q, B);
  end;
end;

procedure ScalarBase(var P: TPoint; S: PByte);
var
  Q: TPoint;
begin
  Q[0] := BX;
  Q[1] := BY;
  Q[2] := GF1;
  Mul(Q[3], BX, BY);
  ScalarMult(P, Q, S);
end;

// 64바이트 X 를 L 로 줄여 32바이트로 R 에 쓴다.
procedure ModL(R: PByte; var X: array of Int64);
var
  LCarry: Int64;
  J: Integer;
begin
  for var I := 63 downto 32 do
  begin
    LCarry := 0;
    J := I - 32;
    while J < I - 12 do
    begin
      X[J] := X[J] + LCarry - 16 * X[I] * L[J - (I - 32)];
      LCarry := Sar(X[J] + 128, 8);
      X[J] := X[J] - (LCarry shl 8);
      Inc(J);
    end;

    X[J] := X[J] + LCarry;
    X[I] := 0;
  end;

  LCarry := 0;
  for J := 0 to 31 do
  begin
    X[J] := X[J] + LCarry - Sar(X[31], 4) * L[J];
    LCarry := Sar(X[J], 8);
    X[J] := X[J] and 255;
  end;

  for J := 0 to 31 do
  begin
    X[J] := X[J] - LCarry * L[J];
  end;

  for var I := 0 to 31 do
  begin
    X[I + 1] := X[I + 1] + Sar(X[I], 8);
    R[I] := Byte(X[I] and 255);
  end;
end;

procedure Reduce(R: PByte);
var
  X: array[0..63] of Int64;
begin
  for var I := 0 to 63 do
  begin
    X[I] := R[I];
    R[I] := 0;
  end;

  ModL(R, X);
end;

// 공개키를 풀어 그 음수 점을 R 에 둔다. 곡선 위의 점이 아니면 False.
function UnpackNeg(var R: TPoint; P: PByte): Boolean;
var
  T, Chk, Num, Den, Den2, Den4, Den6: TGf;
begin
  R[2] := GF1;
  Unpack(R[1], P);
  Sqr(Num, R[1]);
  Mul(Den, Num, D);
  Sub(Num, Num, R[2]);
  Add(Den, R[2], Den);
  Sqr(Den2, Den);
  Sqr(Den4, Den2);
  Mul(Den6, Den4, Den2);
  Mul(T, Den6, Num);
  Mul(T, T, Den);
  Pow2523(T, T);
  Mul(T, T, Num);
  Mul(T, T, Den);
  Mul(T, T, Den);
  Mul(R[0], T, Den);
  Sqr(Chk, R[0]);
  Mul(Chk, Chk, Den);
  if Neq(Chk, Num) then
  begin
    Mul(R[0], R[0], SQRTM1);
  end;

  Sqr(Chk, R[0]);
  Mul(Chk, Chk, Den);
  if Neq(Chk, Num) then
  begin
    Exit(False);
  end;

  if Parity(R[0]) = (P[31] shr 7) then
  begin
    Sub(R[0], GF0, R[0]);
  end;

  Mul(R[3], R[0], R[1]);
  Result := True;
end;

// S < L (정규형 스칼라)
function IsCanonicalScalar(S: PByte): Boolean;
begin
  for var I := 31 downto 0 do
  begin
    if S[I] < L[I] then
    begin
      Exit(True);
    end;

    if S[I] > L[I] then
    begin
      Exit(False);
    end;
  end;

  Result := False;
end;

// y < p (정규형 점 인코딩)
function IsCanonicalPoint(S: PByte): Boolean;
begin
  if (S[31] and $7f) <> $7f then
  begin
    Exit(True);
  end;

  for var I := 30 downto 1 do
  begin
    if S[I] <> $ff then
    begin
      Exit(True);
    end;
  end;

  Result := S[0] < $ed;
end;

function HasSmallOrder(S: PByte): Boolean;
begin
  for var K := 0 to High(SMALL_ORDER) do
  begin
    if CompareMem(S, @SMALL_ORDER[K, 0], 31) and ((S[31] and $7f) = SMALL_ORDER[K, 31]) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

// 시드를 해시해 비밀 스칼라(앞 32)와 덧붙일 값(뒤 32)을 만든다.
function ExpandSeed(const ASeed: TBytes): TBytes;
begin
  Result := Sha512(ASeed);
  Result[0] := Result[0] and 248;
  Result[31] := Result[31] and 127;
  Result[31] := Result[31] or 64;
end;

function Ed25519PublicKey(const ASeed: TBytes): TBytes;
var
  P: TPoint;
begin
  if Length(ASeed) <> 32 then
  begin
    raise EArgumentException.Create('Ed25519 seed must be 32 bytes');
  end;

  var LD := ExpandSeed(ASeed);
  try
    ScalarBase(P, @LD[0]);
    SetLength(Result, 32);
    PackPoint(@Result[0], P);
  finally
    FillChar(LD[0], Length(LD), 0);
  end;
end;

function Ed25519Sign(const AMsg, ASecretKey: TBytes): TBytes;
var
  P: TPoint;
  X: array[0..63] of Int64;
begin
  if Length(ASecretKey) <> 64 then
  begin
    raise EArgumentException.Create('Ed25519 secret key must be 64 bytes');
  end;

  var LD := ExpandSeed(Copy(ASecretKey, 0, 32));
  try
    // r = H(덧붙일 값 || 메시지)
    var LR := Sha512(Copy(LD, 32, 32) + AMsg);
    Reduce(@LR[0]);
    ScalarBase(P, @LR[0]);
    SetLength(Result, 64);
    PackPoint(@Result[0], P);

    // h = H(R || A || 메시지)
    var LH := Sha512(Copy(Result, 0, 32) + Copy(ASecretKey, 32, 32) + AMsg);
    Reduce(@LH[0]);

    // S = r + h·a (mod L)
    FillChar(X, SizeOf(X), 0);
    for var I := 0 to 31 do
    begin
      X[I] := LR[I];
    end;

    for var I := 0 to 31 do
    begin
      for var J := 0 to 31 do
      begin
        X[I + J] := X[I + J] + Int64(LH[I]) * LD[J];
      end;
    end;

    ModL(@Result[32], X);
    FillChar(LR[0], Length(LR), 0);
  finally
    FillChar(LD[0], Length(LD), 0);
  end;
end;

function Ed25519Verify(const AMsg, ASignature, APublicKey: TBytes): Boolean;
var
  P, Q: TPoint;
  T: array[0..31] of Byte;
begin
  if (Length(ASignature) <> 64) or (Length(APublicKey) <> 32) then
  begin
    Exit(False);
  end;

  if not IsCanonicalScalar(@ASignature[32]) or HasSmallOrder(@ASignature[0]) then
  begin
    Exit(False);
  end;

  if not IsCanonicalPoint(@APublicKey[0]) or HasSmallOrder(@APublicKey[0]) then
  begin
    Exit(False);
  end;

  if not UnpackNeg(Q, @APublicKey[0]) then
  begin
    Exit(False);
  end;

  var LH := Sha512(Copy(ASignature, 0, 32) + APublicKey + AMsg);
  Reduce(@LH[0]);

  // [S]B - [h]A 가 R 과 같은가
  ScalarMult(P, Q, @LH[0]);
  ScalarBase(Q, @ASignature[32]);
  PointAdd(P, Q);
  PackPoint(@T[0], P);
  Result := CompareMem(@T[0], @ASignature[0], 32);
end;

end.
