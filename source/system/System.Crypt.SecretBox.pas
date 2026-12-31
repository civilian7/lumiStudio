/// <summary>
///   secretbox (XSalsa20-Poly1305): the same format as <c>crypto_secretbox_easy</c> of NaCl and libsodium
///   (16-byte MAC + ciphertext).
/// </summary>
/// <remarks>
///   32-byte key, 24-byte nonce. HSalsa20 derives a subkey from the first 16 bytes of the nonce, and that key with the
///   last 8 bytes of the nonce produces the Salsa20 keystream. The first 32 bytes of the stream are the one-time
///   Poly1305 key; the plaintext is mixed with what follows.
///   Warning: opening compares the MAC first in constant time and decrypts only when it matches, so forged ciphertext
///   is never decrypted and returned.
/// </remarks>
unit System.Crypt.SecretBox;

{$Q-}
{$R-}
{$POINTERMATH ON}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

/// <summary>Seals a plaintext. Result = MAC (16) + ciphertext.</summary>
function SecretBoxSeal(const APlain, AKey32, ANonce24: TBytes): TBytes;
/// <summary>Opens a sealed box. Returns False if the MAC does not match.</summary>
function SecretBoxOpen(const ABox, AKey32, ANonce24: TBytes; out APlain: TBytes): Boolean;

implementation

const
  SIGMA: array[0..3] of Cardinal = ($61707865, $3320646e, $79622d32, $6b206574);   // "expand 32-byte k"

type
  TWords = array[0..15] of Cardinal;

function Ld32(P: PByte): Cardinal; inline;
begin
  Result := Cardinal(P[0]) or (Cardinal(P[1]) shl 8) or (Cardinal(P[2]) shl 16) or (Cardinal(P[3]) shl 24);
end;

procedure St32(P: PByte; V: Cardinal); inline;
begin
  P[0] := Byte(V);
  P[1] := Byte(V shr 8);
  P[2] := Byte(V shr 16);
  P[3] := Byte(V shr 24);
end;

function Rotl(V: Cardinal; N: Integer): Cardinal; inline;
begin
  Result := (V shl N) or (V shr (32 - N));
end;

procedure Salsa20Rounds(var X: TWords);
begin
  for var I := 1 to 10 do
  begin
    X[4] := X[4] xor Rotl(X[0] + X[12], 7);
    X[8] := X[8] xor Rotl(X[4] + X[0], 9);
    X[12] := X[12] xor Rotl(X[8] + X[4], 13);
    X[0] := X[0] xor Rotl(X[12] + X[8], 18);
    X[9] := X[9] xor Rotl(X[5] + X[1], 7);
    X[13] := X[13] xor Rotl(X[9] + X[5], 9);
    X[1] := X[1] xor Rotl(X[13] + X[9], 13);
    X[5] := X[5] xor Rotl(X[1] + X[13], 18);
    X[14] := X[14] xor Rotl(X[10] + X[6], 7);
    X[2] := X[2] xor Rotl(X[14] + X[10], 9);
    X[6] := X[6] xor Rotl(X[2] + X[14], 13);
    X[10] := X[10] xor Rotl(X[6] + X[2], 18);
    X[3] := X[3] xor Rotl(X[15] + X[11], 7);
    X[7] := X[7] xor Rotl(X[3] + X[15], 9);
    X[11] := X[11] xor Rotl(X[7] + X[3], 13);
    X[15] := X[15] xor Rotl(X[11] + X[7], 18);

    X[1] := X[1] xor Rotl(X[0] + X[3], 7);
    X[2] := X[2] xor Rotl(X[1] + X[0], 9);
    X[3] := X[3] xor Rotl(X[2] + X[1], 13);
    X[0] := X[0] xor Rotl(X[3] + X[2], 18);
    X[6] := X[6] xor Rotl(X[5] + X[4], 7);
    X[7] := X[7] xor Rotl(X[6] + X[5], 9);
    X[4] := X[4] xor Rotl(X[7] + X[6], 13);
    X[5] := X[5] xor Rotl(X[4] + X[7], 18);
    X[11] := X[11] xor Rotl(X[10] + X[9], 7);
    X[8] := X[8] xor Rotl(X[11] + X[10], 9);
    X[9] := X[9] xor Rotl(X[8] + X[11], 13);
    X[10] := X[10] xor Rotl(X[9] + X[8], 18);
    X[12] := X[12] xor Rotl(X[15] + X[14], 7);
    X[13] := X[13] xor Rotl(X[12] + X[15], 9);
    X[14] := X[14] xor Rotl(X[13] + X[12], 13);
    X[15] := X[15] xor Rotl(X[14] + X[13], 18);
  end;
end;

procedure InitState(var X: TWords; AKey, AIn: PByte);
begin
  X[0] := SIGMA[0];
  X[5] := SIGMA[1];
  X[10] := SIGMA[2];
  X[15] := SIGMA[3];
  for var I := 0 to 3 do
  begin
    X[1 + I] := Ld32(AKey + 4 * I);
    X[11 + I] := Ld32(AKey + 16 + 4 * I);
    X[6 + I] := Ld32(AIn + 4 * I);
  end;
end;

procedure HSalsa20(AOut, AKey, AIn: PByte);
var
  X: TWords;
begin
  InitState(X, AKey, AIn);
  Salsa20Rounds(X);
  St32(AOut, X[0]);
  St32(AOut + 4, X[5]);
  St32(AOut + 8, X[10]);
  St32(AOut + 12, X[15]);
  St32(AOut + 16, X[6]);
  St32(AOut + 20, X[7]);
  St32(AOut + 24, X[8]);
  St32(AOut + 28, X[9]);
end;

// ALen 바이트의 키 흐름을 AData 에 xor 한다(nonce 8 + 블록 번호 8, 0 부터).
procedure Salsa20Xor(AData: PByte; ALen: NativeInt; AKey, ANonce8: PByte);
var
  LIn: array[0..15] of Byte;
  X, LInit: TWords;
  LBlock: array[0..63] of Byte;
begin
  Move(ANonce8^, LIn[0], 8);
  FillChar(LIn[8], 8, 0);
  var LPos: NativeInt := 0;
  while LPos < ALen do
  begin
    InitState(LInit, AKey, @LIn[0]);
    X := LInit;
    Salsa20Rounds(X);
    for var I := 0 to 15 do
    begin
      St32(@LBlock[4 * I], X[I] + LInit[I]);
    end;

    var N := ALen - LPos;
    if N > 64 then
    begin
      N := 64;
    end;

    for var I := 0 to N - 1 do
    begin
      AData[LPos + I] := AData[LPos + I] xor LBlock[I];
    end;

    Inc(LPos, N);
    // 블록 번호(리틀 엔디언 64비트) 증가
    var K := 8;
    repeat
      Inc(LIn[K]);
      if LIn[K] <> 0 then
      begin
        Break;
      end;

      Inc(K);
    until K = 16;
  end;

  FillChar(LBlock, SizeOf(LBlock), 0);
  FillChar(X, SizeOf(X), 0);
end;

procedure Poly1305(AOut, AMsg: PByte; ALen: NativeInt; AKey: PByte);
const
  MASK26 = $3ffffff;
var
  LBuf: array[0..15] of Byte;
begin
  var R0 := Ld32(AKey) and $3ffffff;
  var R1 := (Ld32(AKey + 3) shr 2) and $3ffff03;
  var R2 := (Ld32(AKey + 6) shr 4) and $3ffc0ff;
  var R3 := (Ld32(AKey + 9) shr 6) and $3f03fff;
  var R4 := (Ld32(AKey + 12) shr 8) and $00fffff;
  var S1 := R1 * 5;
  var S2 := R2 * 5;
  var S3 := R3 * 5;
  var S4 := R4 * 5;
  var H0: Cardinal := 0;
  var H1: Cardinal := 0;
  var H2: Cardinal := 0;
  var H3: Cardinal := 0;
  var H4: Cardinal := 0;

  var LPos: NativeInt := 0;
  while LPos < ALen do
  begin
    var M: PByte;
    var LHiBit: Cardinal;
    if ALen - LPos >= 16 then
    begin
      M := AMsg + LPos;
      LHiBit := 1 shl 24;
    end
    else
    begin
      FillChar(LBuf, SizeOf(LBuf), 0);
      Move((AMsg + LPos)^, LBuf[0], ALen - LPos);
      LBuf[ALen - LPos] := 1;
      M := @LBuf[0];
      LHiBit := 0;
    end;

    Inc(H0, Ld32(M) and MASK26);
    Inc(H1, (Ld32(M + 3) shr 2) and MASK26);
    Inc(H2, (Ld32(M + 6) shr 4) and MASK26);
    Inc(H3, (Ld32(M + 9) shr 6) and MASK26);
    Inc(H4, (Ld32(M + 12) shr 8) or LHiBit);

    var D0 := UInt64(H0) * R0 + UInt64(H1) * S4 + UInt64(H2) * S3 + UInt64(H3) * S2 + UInt64(H4) * S1;
    var D1 := UInt64(H0) * R1 + UInt64(H1) * R0 + UInt64(H2) * S4 + UInt64(H3) * S3 + UInt64(H4) * S2;
    var D2 := UInt64(H0) * R2 + UInt64(H1) * R1 + UInt64(H2) * R0 + UInt64(H3) * S4 + UInt64(H4) * S3;
    var D3 := UInt64(H0) * R3 + UInt64(H1) * R2 + UInt64(H2) * R1 + UInt64(H3) * R0 + UInt64(H4) * S4;
    var D4 := UInt64(H0) * R4 + UInt64(H1) * R3 + UInt64(H2) * R2 + UInt64(H3) * R1 + UInt64(H4) * R0;

    var C := Cardinal(D0 shr 26);
    H0 := Cardinal(D0) and MASK26;
    Inc(D1, C);
    C := Cardinal(D1 shr 26);
    H1 := Cardinal(D1) and MASK26;
    Inc(D2, C);
    C := Cardinal(D2 shr 26);
    H2 := Cardinal(D2) and MASK26;
    Inc(D3, C);
    C := Cardinal(D3 shr 26);
    H3 := Cardinal(D3) and MASK26;
    Inc(D4, C);
    C := Cardinal(D4 shr 26);
    H4 := Cardinal(D4) and MASK26;
    Inc(H0, C * 5);
    C := H0 shr 26;
    H0 := H0 and MASK26;
    Inc(H1, C);

    Inc(LPos, 16);
  end;

  // 완전히 올림하고 h - p 와 견줘 고른다
  var C := H1 shr 26;
  H1 := H1 and MASK26;
  Inc(H2, C);
  C := H2 shr 26;
  H2 := H2 and MASK26;
  Inc(H3, C);
  C := H3 shr 26;
  H3 := H3 and MASK26;
  Inc(H4, C);
  C := H4 shr 26;
  H4 := H4 and MASK26;
  Inc(H0, C * 5);
  C := H0 shr 26;
  H0 := H0 and MASK26;
  Inc(H1, C);

  var G0 := H0 + 5;
  C := G0 shr 26;
  G0 := G0 and MASK26;
  var G1 := H1 + C;
  C := G1 shr 26;
  G1 := G1 and MASK26;
  var G2 := H2 + C;
  C := G2 shr 26;
  G2 := G2 and MASK26;
  var G3 := H3 + C;
  C := G3 shr 26;
  G3 := G3 and MASK26;
  var G4 := H4 + C - (1 shl 26);

  var LMask := (G4 shr 31) - 1;
  G0 := G0 and LMask;
  G1 := G1 and LMask;
  G2 := G2 and LMask;
  G3 := G3 and LMask;
  G4 := G4 and LMask;
  LMask := not LMask;
  H0 := (H0 and LMask) or G0;
  H1 := (H1 and LMask) or G1;
  H2 := (H2 and LMask) or G2;
  H3 := (H3 and LMask) or G3;
  H4 := (H4 and LMask) or G4;

  H0 := H0 or (H1 shl 26);
  H1 := (H1 shr 6) or (H2 shl 20);
  H2 := (H2 shr 12) or (H3 shl 14);
  H3 := (H3 shr 18) or (H4 shl 8);

  var F := UInt64(H0) + Ld32(AKey + 16);
  St32(AOut, Cardinal(F));
  F := UInt64(H1) + Ld32(AKey + 20) + (F shr 32);
  St32(AOut + 4, Cardinal(F));
  F := UInt64(H2) + Ld32(AKey + 24) + (F shr 32);
  St32(AOut + 8, Cardinal(F));
  F := UInt64(H3) + Ld32(AKey + 28) + (F shr 32);
  St32(AOut + 12, Cardinal(F));
end;

// 하위 키와 Poly1305 일회용 키를 만든다.
procedure Prepare(const AKey32, ANonce24: TBytes; out ASubKey: TBytes; out APolyKey: TBytes);
begin
  if (Length(AKey32) <> 32) or (Length(ANonce24) <> 24) then
  begin
    raise EArgumentException.Create('secretbox needs key 32 bytes and nonce 24 bytes');
  end;

  SetLength(ASubKey, 32);
  HSalsa20(@ASubKey[0], @AKey32[0], @ANonce24[0]);
  SetLength(APolyKey, 32);
  FillChar(APolyKey[0], 32, 0);
  Salsa20Xor(@APolyKey[0], 32, @ASubKey[0], @ANonce24[16]);
end;

// 키 흐름 32바이트 뒤부터 평문과 섞는다 — 앞 32바이트 자리를 비워 둔 버퍼로 한 흐름에 처리한다.
procedure CryptAfterPolyKey(AData: PByte; ALen: NativeInt; const ASubKey: TBytes; ANonce8: PByte);
begin
  var LTmp: TBytes;
  SetLength(LTmp, ALen + 32);
  FillChar(LTmp[0], 32, 0);
  if ALen > 0 then
  begin
    Move(AData^, LTmp[32], ALen);
  end;

  Salsa20Xor(@LTmp[0], ALen + 32, @ASubKey[0], ANonce8);
  if ALen > 0 then
  begin
    Move(LTmp[32], AData^, ALen);
  end;

  FillChar(LTmp[0], Length(LTmp), 0);
end;

function SecretBoxSeal(const APlain, AKey32, ANonce24: TBytes): TBytes;
var
  LSubKey, LPolyKey: TBytes;
begin
  Prepare(AKey32, ANonce24, LSubKey, LPolyKey);
  try
    var N := Length(APlain);
    SetLength(Result, 16 + N);
    if N > 0 then
    begin
      Move(APlain[0], Result[16], N);
    end;

    CryptAfterPolyKey(@Result[16], N, LSubKey, @ANonce24[16]);
    Poly1305(@Result[0], @Result[16], N, @LPolyKey[0]);
  finally
    FillChar(LSubKey[0], 32, 0);
    FillChar(LPolyKey[0], 32, 0);
  end;
end;

function SecretBoxOpen(const ABox, AKey32, ANonce24: TBytes; out APlain: TBytes): Boolean;
var
  LSubKey, LPolyKey: TBytes;
  LTag: array[0..15] of Byte;
begin
  APlain := nil;
  if Length(ABox) < 16 then
  begin
    Exit(False);
  end;

  Prepare(AKey32, ANonce24, LSubKey, LPolyKey);
  try
    var N := Length(ABox) - 16;
    Poly1305(@LTag[0], @ABox[16], N, @LPolyKey[0]);
    var LDiff: Byte := 0;
    for var I := 0 to 15 do
    begin
      LDiff := LDiff or (LTag[I] xor ABox[I]);
    end;

    if LDiff <> 0 then
    begin
      Exit(False);
    end;

    APlain := Copy(ABox, 16, N);
    CryptAfterPolyKey(PByte(APlain), N, LSubKey, @ANonce24[16]);
    Result := True;
  finally
    FillChar(LSubKey[0], 32, 0);
    FillChar(LPolyKey[0], 32, 0);
  end;
end;

end.
