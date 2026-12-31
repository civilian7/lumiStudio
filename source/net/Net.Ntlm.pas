{******************************************************************************}
{                                                                              }
{       Delphi network library                                                   }
{                                                                              }
{       NTLM v2 authentication (MS-NLMP): Type 1/2/3 messages                              }
{                                                                              }
{******************************************************************************}
unit Net.Ntlm;

{
  NTLM 3-way handshake:
    Type 1 (NEGOTIATE)     : client → server    offered capability flags
    Type 2 (CHALLENGE)     : server → client    8B challenge nonce + target info
    Type 3 (AUTHENTICATE)  : client → server    NTLMv2 response + domain/user/workstation

  NTLMv2 response = HMAC-MD5(NTOWFv2, challenge + blob)
    NTOWFv2 = HMAC-MD5(MD4(UTF16LE(password)), uppercase(user) + domain)
    blob = 0x01 0x01 0x00 0x00 0x00 0x00 0x00 0x00 + timestamp(8B) + client_nonce(8B)
           + 0x00 0x00 0x00 0x00 + target_info + 0x00 0x00 0x00 0x00

  This unit is the wire builder/parser + NTLMv2 response computation.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Hash.Crypto;
{$ENDREGION}

const
  NTLM_SIGNATURE: array[0..7] of Byte = ($4E, $54, $4C, $4D, $53, $53, $50, $00);   // "NTLMSSP" + 0
  NTLM_TYPE_NEGOTIATE    = 1;
  NTLM_TYPE_CHALLENGE    = 2;
  NTLM_TYPE_AUTHENTICATE = 3;

  // Capability flags (selected)
  NTLMSSP_NEGOTIATE_UNICODE             = $00000001;
  NTLMSSP_NEGOTIATE_OEM                 = $00000002;
  NTLMSSP_REQUEST_TARGET                = $00000004;
  NTLMSSP_NEGOTIATE_SIGN                = $00000010;
  NTLMSSP_NEGOTIATE_SEAL                = $00000020;
  NTLMSSP_NEGOTIATE_NTLM                = $00000200;
  NTLMSSP_NEGOTIATE_ALWAYS_SIGN         = $00008000;
  NTLMSSP_NEGOTIATE_EXTENDED_SECURITY   = $00080000;
  NTLMSSP_NEGOTIATE_TARGET_INFO         = $00800000;
  NTLMSSP_NEGOTIATE_VERSION             = $02000000;
  NTLMSSP_NEGOTIATE_128                 = $20000000;
  NTLMSSP_NEGOTIATE_KEY_EXCH            = $40000000;
  NTLMSSP_NEGOTIATE_56                  = $80000000;

type
  /// <summary>NTLM processing exception.</summary>
  ENtlm = class(Exception);

  /// <summary>Values extracted from the server's Type 2 CHALLENGE message.</summary>
  TNtlmChallenge = record
    TargetName: string;
    Flags: Cardinal;
    Challenge: TBytes;     // 8B nonce
    TargetInfo: TBytes;    // AV pairs (included in the NTLMv2 blob)
  end;

  /// <summary>Helper for building and parsing NTLM (NTLMSSP) messages.</summary>
  TNtlm = class
    /// <summary>Builds the Type 1 NEGOTIATE message (client → server).</summary>
    class function BuildNegotiate(const ADomain, AWorkstation: string;
      const AFlags: Cardinal = NTLMSSP_NEGOTIATE_UNICODE or NTLMSSP_NEGOTIATE_NTLM
        or NTLMSSP_REQUEST_TARGET or NTLMSSP_NEGOTIATE_ALWAYS_SIGN
        or NTLMSSP_NEGOTIATE_EXTENDED_SECURITY): TBytes; static;

    /// <summary>Parses the Type 2 CHALLENGE message (server → client).</summary>
    class function ParseChallenge(const ABuf: TBytes; out AChallenge: TNtlmChallenge): Boolean; static;

    /// <summary>NTOWFv2 = HMAC-MD5(MD4(UTF16LE(pwd)), UTF16LE(upper(user) + domain)).</summary>
    class function NtOwfV2(const AUser, ADomain, APassword: string): TBytes; static;

    /// <summary>Builds the Type 3 AUTHENTICATE message (NTLMv2 response).</summary>
    /// <remarks>
    ///   <para>The time of the blob is MsvAvTimestamp if the server gives it in TargetInfo, otherwise the current UTC
    ///   FILETIME.</para>
    ///   <para>Warning: no session key is made, so KEY_EXCH, SIGN and SEAL among the server flags are not sent back:
    ///   returning them would make the server expect signing and encryption with a key that does not exist.</para>
    /// </remarks>
    /// <exception cref="ENtlm">The client nonce or server challenge is not 8 bytes.</exception>
    class function BuildAuthenticate(const AUser, ADomain, AWorkstation, APassword: string;
      const AChallenge: TNtlmChallenge; const AClientNonce: TBytes): TBytes; static;
  end;

implementation

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ELSE}
  BaseUnix,
  Unix,
  {$ENDIF}
  Net.OpenSSL.Crypto;

function _MD4(const AData: TBytes): TBytes;
begin
  // OpenSSL EVP_md4. OpenSSL 3.0+ 환경에서는 legacy provider 활성 필요 —
  // libcrypto 옆 ossl-modules/legacy.dll 배포(없으면 EVP_md4 가 NULL → EOpenSSLCrypto raise).
  Result := TOpenSSLCrypto.Md4Bytes(AData);
end;

function _HmacMD5(const AKey, AData: TBytes): TBytes;
begin
  Result := THmac.MacBytes(daMD5, AKey, AData);
end;

const
  MSV_AV_EOL       = 0;
  MSV_AV_TIMESTAMP = 7;

/// <summary>TargetInfo(AV pair 목록)에서 MsvAvTimestamp 를 찾는다.</summary>
function _FindAvTimestamp(const ATargetInfo: TBytes; out AStamp: UInt64): Boolean;
begin
  Result := False;
  AStamp := 0;
  var LPos := 0;
  while (LPos + 4 <= Length(ATargetInfo)) do
  begin
    var LId := Word(ATargetInfo[LPos]) or (Word(ATargetInfo[LPos + 1]) shl 8);
    var LLen := Integer(Word(ATargetInfo[LPos + 2]) or (Word(ATargetInfo[LPos + 3]) shl 8));
    Inc(LPos, 4);
    if (LId = MSV_AV_EOL) or (LPos + LLen > Length(ATargetInfo)) then
    begin
      Exit;
    end;

    if (LId = MSV_AV_TIMESTAMP) and (LLen = 8) then
    begin
      for var I := 7 downto 0 do
      begin
        AStamp := (AStamp shl 8) or ATargetInfo[LPos + I];
      end;

      Exit(True);
    end;

    Inc(LPos, LLen);
  end;
end;

/// <summary>지금 시각의 UTC FILETIME(1601-01-01 부터 100ns 단위).</summary>
function _UtcFileTimeNow: UInt64;
{$IFDEF LINUX}
begin
  var Now: TTimeVal;
  fpGetTimeOfDay(@Now, nil);
  Result := (UInt64(Now.tv_sec) + 11644473600) * 10000000 + UInt64(Now.tv_usec) * 10;
end;
{$ELSE}
var
  LFt: TFileTime;
begin
  GetSystemTimeAsFileTime(LFt);
  Result := (UInt64(LFt.dwHighDateTime) shl 32) or LFt.dwLowDateTime;
end;
{$ENDIF}

function _Utf16Le(const AStr: string): TBytes;
begin
  Result := TEncoding.Unicode.GetBytes(AStr);
end;

function _WriteSecurityBuffer(var ABody: TBytesStream; const AOffset: Word; const ALen: Word): Cardinal;
var B: array[0..7] of Byte;
begin
  // length(2) + maxlen(2) + offset(4) — little endian
  B[0] := Byte(ALen); B[1] := Byte(ALen shr 8);
  B[2] := Byte(ALen); B[3] := Byte(ALen shr 8);
  B[4] := Byte(AOffset); B[5] := Byte(AOffset shr 8); B[6] := 0; B[7] := 0;
  ABody.WriteBuffer(B[0], 8);
  Result := ALen;
end;

{$REGION 'TNtlm'}
class function TNtlm.BuildNegotiate(const ADomain, AWorkstation: string;
  const AFlags: Cardinal): TBytes;
var
  Sb: TBytesStream;
  DomB, WsB: TBytes;
  HdrSize: Word;
  F: array[0..3] of Byte;
  DomOff, WsOff: Word;
begin
  // NEGOTIATE 메시지: signature(8) + type(4) + flags(4) + domain SecBuf(8) + ws SecBuf(8) + payload
  // = 32B 헤더
  HdrSize := 32;
  DomB := TEncoding.ASCII.GetBytes(UpperCase(ADomain));
  WsB := TEncoding.ASCII.GetBytes(UpperCase(AWorkstation));
  Sb := TBytesStream.Create;
  try
    Sb.WriteBuffer(NTLM_SIGNATURE[0], 8);
    F[0] := NTLM_TYPE_NEGOTIATE; F[1] := 0; F[2] := 0; F[3] := 0;
    Sb.WriteBuffer(F[0], 4);
    F[0] := Byte(AFlags); F[1] := Byte(AFlags shr 8);
    F[2] := Byte(AFlags shr 16); F[3] := Byte(AFlags shr 24);
    Sb.WriteBuffer(F[0], 4);
    DomOff := HdrSize;
    _WriteSecurityBuffer(Sb, DomOff, Word(Length(DomB)));
    WsOff := DomOff + Word(Length(DomB));
    _WriteSecurityBuffer(Sb, WsOff, Word(Length(WsB)));
    if (Length(DomB) > 0) then Sb.WriteBuffer(DomB[0], Length(DomB));
    if (Length(WsB) > 0) then Sb.WriteBuffer(WsB[0], Length(WsB));
    SetLength(Result, Sb.Size);
    if (Sb.Size > 0) then Move(Sb.Bytes[0], Result[0], Sb.Size);
  finally Sb.Free; end;
end;

class function TNtlm.ParseChallenge(const ABuf: TBytes;
  out AChallenge: TNtlmChallenge): Boolean;
var
  LMsgType: Cardinal;
  LFlags: Cardinal;
  LTargetLen: Word;
  LTargetOff: Cardinal;
  LTiLen: Word;
  LTiOff: Cardinal;
begin
  Result := False;
  AChallenge := Default(TNtlmChallenge);
  if (Length(ABuf) < 48) then Exit;
  if not CompareMem(@ABuf[0], @NTLM_SIGNATURE[0], 8) then Exit;
  LMsgType := Cardinal(ABuf[8]) or (Cardinal(ABuf[9]) shl 8)
    or (Cardinal(ABuf[10]) shl 16) or (Cardinal(ABuf[11]) shl 24);
  if (LMsgType <> NTLM_TYPE_CHALLENGE) then Exit;

  // TargetName SecurityBuffer at offset 12..19
  LTargetLen := Word(ABuf[12]) or (Word(ABuf[13]) shl 8);
  LTargetOff := Cardinal(ABuf[16]) or (Cardinal(ABuf[17]) shl 8)
    or (Cardinal(ABuf[18]) shl 16) or (Cardinal(ABuf[19]) shl 24);
  // Flags at offset 20..23
  LFlags := Cardinal(ABuf[20]) or (Cardinal(ABuf[21]) shl 8)
    or (Cardinal(ABuf[22]) shl 16) or (Cardinal(ABuf[23]) shl 24);
  AChallenge.Flags := LFlags;
  // Challenge at offset 24..31 (8B)
  SetLength(AChallenge.Challenge, 8);
  Move(ABuf[24], AChallenge.Challenge[0], 8);
  // skip Context at 32..39
  // TargetInfo SecurityBuffer at offset 40..47
  LTiLen := Word(ABuf[40]) or (Word(ABuf[41]) shl 8);
  LTiOff := Cardinal(ABuf[44]) or (Cardinal(ABuf[45]) shl 8)
    or (Cardinal(ABuf[46]) shl 16) or (Cardinal(ABuf[47]) shl 24);

  // 주의: <b>오프셋+길이를 Int64 로 더한다.</b> 오프셋은 상대가 보낸 32비트 값이라 Cardinal 덧셈은 넘쳐서 돌아온다
  //   ($FFFFFFF0 + $20 = $10) — 그러면 범위 검사를 통과하고 버퍼 밖을 읽는다.
  if (LTargetLen > 0) and (Int64(LTargetOff) + LTargetLen <= Length(ABuf)) then
  begin
    // UTF-16LE 가정.
    if (LFlags and NTLMSSP_NEGOTIATE_UNICODE) <> 0 then
      AChallenge.TargetName := TEncoding.Unicode.GetString(ABuf, Integer(LTargetOff), LTargetLen)
    else
      AChallenge.TargetName := TEncoding.ASCII.GetString(ABuf, Integer(LTargetOff), LTargetLen);
  end;
  if (LTiLen > 0) and (Int64(LTiOff) + LTiLen <= Length(ABuf)) then
  begin
    SetLength(AChallenge.TargetInfo, LTiLen);
    Move(ABuf[LTiOff], AChallenge.TargetInfo[0], LTiLen);
  end;
  Result := True;
end;

class function TNtlm.NtOwfV2(const AUser, ADomain, APassword: string): TBytes;
var
  LPwdLe, LIdLe, LMd4: TBytes;
begin
  // NTLMv2 의 핵심 = HMAC-MD5(MD4(UTF16LE(pwd)), UTF16LE(upper(user) + domain)).
  // MD4 직접 구현 안 함 — 자리표시자 _MD4 호출.
  LPwdLe := _Utf16Le(APassword);
  LMd4 := _MD4(LPwdLe);
  LIdLe := _Utf16Le(UpperCase(AUser) + ADomain);
  Result := _HmacMD5(LMd4, LIdLe);
end;

class function TNtlm.BuildAuthenticate(const AUser, ADomain, AWorkstation, APassword: string;
  const AChallenge: TNtlmChallenge; const AClientNonce: TBytes): TBytes;
var
  Sb, Blob: TBytesStream;
  LNtOwf: TBytes;
  LTimestamp: UInt64;
  LFlags: Cardinal;
  LBlob, LNtProof, LNtResp: TBytes;
  LDomB, LUserB, LWsB: TBytes;
  DomOff, UserOff, WsOff, LmOff, NtOff, SkOff: Word;
  HdrSize: Word;
  F: array[0..3] of Byte;
  I: Integer;
begin
  if (Length(AClientNonce) <> 8) then
  begin
    raise ENtlm.CreateFmt('NTLM client nonce must be 8 bytes (got %d)', [Length(AClientNonce)]);
  end;

  if (Length(AChallenge.Challenge) <> 8) then
  begin
    raise ENtlm.CreateFmt('NTLM server challenge must be 8 bytes (got %d)', [Length(AChallenge.Challenge)]);
  end;

  // Domain/User/Workstation : UTF-16LE
  LDomB := _Utf16Le(ADomain);
  LUserB := _Utf16Le(AUser);
  LWsB := _Utf16Le(AWorkstation);

  // NTLMv2 blob:
  //   01 01 00 00 00 00 00 00   (header)
  //   timestamp (8B FILETIME)
  //   client nonce (8B)
  //   00 00 00 00              (reserved)
  //   TargetInfo (AV pairs)
  //   00 00 00 00              (reserved)
  // 주의: FILETIME 은 UTC 다 — 지역 시각을 넣으면 서버가 시간대만큼 어긋난 응답으로 보고 거절한다.
  if not _FindAvTimestamp(AChallenge.TargetInfo, LTimestamp) then
  begin
    LTimestamp := _UtcFileTimeNow;
  end;

  Blob := TBytesStream.Create;
  try
    Blob.WriteData(Byte($01)); Blob.WriteData(Byte($01));
    for I := 1 to 6 do Blob.WriteData(Byte(0));
    // timestamp LE
    for I := 0 to 7 do Blob.WriteData(Byte((LTimestamp shr (I * 8)) and $FF));
    Blob.WriteBuffer(AClientNonce[0], 8);
    for I := 1 to 4 do Blob.WriteData(Byte(0));
    if (Length(AChallenge.TargetInfo) > 0) then
      Blob.WriteBuffer(AChallenge.TargetInfo[0], Length(AChallenge.TargetInfo));
    for I := 1 to 4 do Blob.WriteData(Byte(0));

    SetLength(LBlob, Blob.Size);
    if (Blob.Size > 0) then Move(Blob.Bytes[0], LBlob[0], Blob.Size);
  finally Blob.Free; end;

  LNtOwf := NtOwfV2(AUser, ADomain, APassword);
  // NtProofStr = HMAC-MD5(NtOwfV2, ServerChallenge + blob)
  var ConCat: TBytes;
  SetLength(ConCat, 8 + Length(LBlob));
  Move(AChallenge.Challenge[0], ConCat[0], 8);
  if (Length(LBlob) > 0) then Move(LBlob[0], ConCat[8], Length(LBlob));
  LNtProof := _HmacMD5(LNtOwf, ConCat);
  // NtResponse = NtProof + blob
  SetLength(LNtResp, 16 + Length(LBlob));
  Move(LNtProof[0], LNtResp[0], 16);
  if (Length(LBlob) > 0) then Move(LBlob[0], LNtResp[16], Length(LBlob));

  // AUTHENTICATE 메시지: signature(8) + type(4) + 6 SecBuf(8 each = 48) + flags(4) = 64B 헤더
  HdrSize := 64;
  Sb := TBytesStream.Create;
  try
    Sb.WriteBuffer(NTLM_SIGNATURE[0], 8);
    F[0] := NTLM_TYPE_AUTHENTICATE; F[1] := 0; F[2] := 0; F[3] := 0;
    Sb.WriteBuffer(F[0], 4);

    LmOff := HdrSize;
    _WriteSecurityBuffer(Sb, LmOff, 0);     // LM response 비움(NTLMv2 만)
    NtOff := LmOff + 0;
    _WriteSecurityBuffer(Sb, NtOff, Word(Length(LNtResp)));
    DomOff := NtOff + Word(Length(LNtResp));
    _WriteSecurityBuffer(Sb, DomOff, Word(Length(LDomB)));
    UserOff := DomOff + Word(Length(LDomB));
    _WriteSecurityBuffer(Sb, UserOff, Word(Length(LUserB)));
    WsOff := UserOff + Word(Length(LUserB));
    _WriteSecurityBuffer(Sb, WsOff, Word(Length(LWsB)));
    SkOff := WsOff + Word(Length(LWsB));
    _WriteSecurityBuffer(Sb, SkOff, 0);     // session key 비움
    // flags — 세션 키가 없으니 키 교환·서명·암호화는 빼고 돌려준다
    LFlags := AChallenge.Flags and not Cardinal(NTLMSSP_NEGOTIATE_KEY_EXCH or NTLMSSP_NEGOTIATE_SIGN
      or NTLMSSP_NEGOTIATE_SEAL);
    F[0] := Byte(LFlags); F[1] := Byte(LFlags shr 8);
    F[2] := Byte(LFlags shr 16); F[3] := Byte(LFlags shr 24);
    Sb.WriteBuffer(F[0], 4);
    // payload
    if (Length(LNtResp) > 0) then Sb.WriteBuffer(LNtResp[0], Length(LNtResp));
    if (Length(LDomB) > 0) then Sb.WriteBuffer(LDomB[0], Length(LDomB));
    if (Length(LUserB) > 0) then Sb.WriteBuffer(LUserB[0], Length(LUserB));
    if (Length(LWsB) > 0) then Sb.WriteBuffer(LWsB[0], Length(LWsB));

    SetLength(Result, Sb.Size);
    if (Sb.Size > 0) then Move(Sb.Bytes[0], Result[0], Sb.Size);
  finally Sb.Free; end;
end;
{$ENDREGION}

end.
