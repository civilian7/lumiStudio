{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       DNS message codec (RFC 1035): encoding/decoding, record types, name compression         }
{                                                                              }
{******************************************************************************}
unit Net.DnsTypes;

{
  Wire encoding/decoding of DNS messages (12-byte header + Question + RR).
  All integers are big-endian (network byte order). A name is a label sequence (len+bytes, 0-terminated), and
  compression pointers (0xC0) are followed when parsing (building does not compress).
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,

  Net.Endian;
{$ENDREGION}

const
  // Record types
  DNS_TYPE_A     = Word(1);
  DNS_TYPE_NS    = Word(2);
  DNS_TYPE_CNAME = Word(5);
  DNS_TYPE_SOA   = Word(6);
  DNS_TYPE_PTR   = Word(12);
  DNS_TYPE_MX    = Word(15);
  DNS_TYPE_TXT   = Word(16);
  DNS_TYPE_AAAA  = Word(28);

  DNS_CLASS_IN   = Word(1);

  // Header Flags bits
  DNS_FLAG_QR    = Word($8000);   // 0=query 1=response
  DNS_FLAG_AA    = Word($0400);   // authoritative answer
  DNS_FLAG_TC    = Word($0200);   // truncated
  DNS_FLAG_RD    = Word($0100);   // recursion desired
  DNS_FLAG_RA    = Word($0080);   // recursion available
  DNS_RCODE_MASK = Word($000F);

  // RCODE
  DNS_RCODE_NOERROR  = 0;
  DNS_RCODE_FORMERR  = 1;
  DNS_RCODE_SERVFAIL = 2;
  DNS_RCODE_NXDOMAIN = 3;
  DNS_RCODE_NOTIMP   = 4;
  DNS_RCODE_REFUSED  = 5;

  // Parse sanity: minimum wire size of one record (defense against count-based over-allocation)
  DNS_MIN_QUESTION_SIZE = 5;    // root name(1) + type(2) + class(2)
  DNS_MIN_RR_SIZE       = 11;   // root name(1) + type(2) + class(2) + ttl(4) + rdlen(2)

type
  /// <summary>A DNS Question entry (query name, type, class).</summary>
  TDnsQuestion = record
    Name: string;
    RType: Word;
    RClass: Word;
  end;

  /// <summary>A DNS resource record (Answer/Authority/Additional entry).</summary>
  TDnsResourceRecord = record
    Name: string;        // [Domain name] FQDN the record belongs to (e.g. "www.example.com" or "@")
    RType: Word;         // [Record type] 16-bit integer giving the kind of data (1=A, 2=NS, 5=CNAME, 15=MX, 16=TXT, 28=AAAA etc.)
    RClass: Word;        // [Class] network/class kind (the Internet standard is always 1 = IN, Internet)
    TTL: Cardinal;       // [Cache lifetime] Time-To-Live (seconds). How long the client/DNS caches this record
    Data: string;        // A/AAAA=IP, CNAME/NS/PTR=name, TXT=the strings concatenated, MX=exchange, SOA=mname
    Preference: Word;    // MX preference (valid only when RType=MX)
    /// <summary>Each character-string of a TXT (RFC 1035 §3.3.14). Filled on receive.</summary>
    /// <remarks>
    ///   Data is these concatenated (RFC 7208 §3.3: SPF and DKIM over 255 bytes are split this way).
    ///   Look here when each string has its own meaning, as in DNS-SD (RFC 6763 §6).
    ///   If empty when sending, Data is split into 255-byte pieces.
    /// </remarks>
    Texts: TArray<string>;
  end;

  /// <summary>A DNS message (header + Question + Answer/Authority/Additional).</summary>
  TDnsMessage = record
    ID: Word;
    Flags: Word;
    Questions: TArray<TDnsQuestion>;
    Answers: TArray<TDnsResourceRecord>;
    Authorities: TArray<TDnsResourceRecord>;
    Additionals: TArray<TDnsResourceRecord>;

    /// <summary>Header QR bit. True for a response message.</summary>
    function IsResponse: Boolean;
    /// <summary>Response code (RCODE) in the low 4 bits of the header.</summary>
    function RCode: Byte;
    /// <summary>Serializes to wire bytes (building does not compress names).</summary>
    function ToBytes: TBytes;
    /// <summary>Header TC bit (whether the message was truncated). True if set.</summary>
    function Truncated: Boolean;
    /// <summary>Parses wire bytes (resolves name compression pointers). False on failure.</summary>
    class function TryParse(const ABytes: TBytes; out AMsg: TDnsMessage): Boolean; static;
  end;

  /// <summary>Converts the Unicode labels of a name to A-labels (xn-- of RFC 5890). ASCII labels stay as they are.</summary>
  /// <remarks>
  ///   Unicast DNS carries names as A-labels. mDNS (RFC 6762 §16) carries plain UTF-8, so EncodeName does not convert.
  ///   Labels that IDNA rejects stay as they are.
  /// </remarks>
  function DnsNameToAscii(const AName: string): string;

  /// <summary>Creates a standard recursive query message (RD set, single question).</summary>
  function DnsBuildQuery(const AID: Word; const AName: string; const AType: Word): TDnsMessage;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows, // IdnToAscii
  Win32.Networking.WinSock,
  {$ELSE}
  Net.IpText.Linux,
  {$ENDIF}
  Net.TextDecode;
{$ENDREGION}

{$REGION 'big-endian put/get (Put*=Net.Endian Write*, Get*=바운드체크 후 read)'}

// 직렬화는 Net.Endian.Write* 로 통합. Get* 는 DNS 파서 안전을 위해 바운드 체크 Boolean 계약 유지.
function GetWord(const ABuf: TBytes; var APos: Integer; out AValue: Word): Boolean;
begin
  Result := (APos + 2 <= Length(ABuf));
  if Result then
    AValue := ReadU16BE(ABuf, APos);   // 인바운드일 때만 호출 → APos 정확히 +2
end;

function GetCardinal(const ABuf: TBytes; var APos: Integer; out AValue: Cardinal): Boolean;
begin
  Result := (APos + 4 <= Length(ABuf));
  if Result then
    AValue := ReadU32BE(ABuf, APos);   // 인바운드일 때만 호출 → APos 정확히 +4
end;

{$ENDREGION}

{$REGION 'name encode/decode'}

function EncodeName(const AName: string): TBytes;
begin
  Result := nil;

  for var LLabel in AName.Split(['.']) do
  begin
    if (LLabel = '') then
      Continue;

    // 주의: 라벨은 UTF-8 로 싣는다(mDNS·DNS-SD 이름, RFC 6762 §16). 일반 DNS 이름은 ASCII 라 결과가 같다.
    var LBytes := TEncoding.UTF8.GetBytes(LLabel);
    // RFC 1035 §2.3.4: 라벨은 63옥텟까지다. 길이 바이트의 상위 두 비트는 압축 포인터 등의 표식이라 64 이상은 실을 수 없다.
    if (Length(LBytes) > 63) then
      raise EArgumentException.CreateFmt('DNS label longer than 63 octets: %s', [LLabel]);
    WriteU8(Result, Byte(Length(LBytes)));
    WriteBytes(Result, LBytes);
  end;

  WriteU8(Result, 0);   // 루트(종료)
  if (Length(Result) > 255) then
    raise EArgumentException.Create('DNS name longer than 255 octets');
end;

// 라벨 하나를 글자로. UTF-8 이면 그대로, 아니면 인쇄 가능한 ASCII 밖의 옥텟과 '.'·'\' 를 \DDD 로.
function _LabelText(const ABuf: TBytes; const APos, ALen: Integer): string;
var
  B: Byte;
begin
  if TryUtf8Decode(ABuf, APos, ALen, Result) then
  begin
    Exit;
  end;
  Result := '';
  for var I := APos to APos + ALen - 1 do
  begin
    B := ABuf[I];
    if (B > $20) and (B < $7F) and (B <> Ord('.')) and (B <> Ord('\')) then
    begin
      Result := Result + Char(B);
    end
    else
    begin
      Result := Result + '\' + Format('%.3d', [B]);
    end;
  end;
end;

// 압축 포인터를 따라 name 을 디코드. APos 는 다음 필드 위치로 진행(포인터 점프는 APos 에 미반영).
// 잘렸거나 규칙에 어긋난 이름(예약 라벨 형식 0x40·0x80, 앞쪽이 아닌 포인터, 255옥텟 초과)이면 False.
function TryDecodeName(const ABuf: TBytes; var APos: Integer; out AName: string): Boolean;
const
  MAX_NAME = 255;    // RFC 1035 §3.1: 도메인명 최대 255옥텟 — 압축폭주/CPU 증폭 방지
  MAX_HOPS = 16;     // 포인터 점프 상한(루프/증폭 방지) — 32 → 16 으로 보수적.
var
  LPos, LLen, LHops: Integer;
  LJumped: Boolean;
  LPtr, LMinAllowed: Integer;
  LOctets: Integer;
begin
  LPos := APos;
  LOctets := 1;   // 루트 라벨
  LJumped := False;
  LHops := 0;
  LMinAllowed := Length(ABuf);   // 첫 점프 시 현재 위치 미만으로만 가능(과거 참조 강제).
  Result := False;

  var LSB := TStringBuilder.Create;   // O(n) 누적(이전 Result+ 는 O(n^2))
  try
    while (LPos < Length(ABuf)) do
    begin
      LLen := ABuf[LPos];

      if (LLen = 0) then
      begin
        Inc(LPos);
        if not LJumped then
          APos := LPos;

        Result := True;
        Break;
      end;

      // 상위 비트 01·10 은 예약된 라벨 형식이다(RFC 6891 §5 — 확장 라벨은 폐기). 길이로 읽으면 64~191 바이트를 건너뛴다.
      if ((LLen and $C0) = $40) or ((LLen and $C0) = $80) then
        Break;

      if ((LLen and $C0) = $C0) then
      begin
        // 압축 포인터(2바이트): 상위 2비트 제외 14비트 오프셋
        if (LPos + 2 > Length(ABuf)) then
          Break;

        LPtr := ((LLen and $3F) shl 8) or ABuf[LPos + 1];

        // RFC 1035 §4.1.4 의미상 포인터는 "메시지 내 더 이른 위치" 를 가리켜야 함.
        // 첫 점프 직전 LPos 를 한도로 기록 → 이후 점프는 점진적으로 작아져야 함.
        if not LJumped then
          LMinAllowed := LPos;

        if (LPtr < 0) or (LPtr >= LMinAllowed) or (LPtr >= Length(ABuf)) then
          Break;

        LMinAllowed := LPtr;   // 이후 점프는 더 이른 위치만.
        if not LJumped then
          APos := LPos + 2;   // 포인터 다음으로 진행

        LJumped := True;
        LPos := LPtr;

        Inc(LHops);
        if (LHops > MAX_HOPS) then
          Break;       // 포인터 루프/증폭 방지

        Continue;
      end;

      // 일반 라벨
      Inc(LPos);
      if (LPos + LLen > Length(ABuf)) then
        Break;

      if (LSB.Length > 0) then
        LSB.Append('.');

      // EncodeName 과 같은 UTF-8. 주의: 라벨은 옥텟열이다(RFC 2181 §11) — UTF-8 이 아니면 예외 대신
      //   RFC 4343 §2.1 의 \DDD 로 적는다(인쇄 가능한 ASCII 는 그대로).
      LSB.Append(_LabelText(ABuf, LPos, LLen));
      Inc(LPos, LLen);
      Inc(LOctets, 1 + LLen);

      // 상한은 와이어 옥텟으로 잰다 — 글자 수는 UTF-8(줄어듦)·\DDD(늘어남) 때문에 옥텟과 다르다.
      if (LOctets > MAX_NAME) then
        Break;     // 길이 상한 초과 → 중단(악성 증폭 차단)
    end;

    if not LJumped then
      APos := LPos;

    AName := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

// 관대한 판 — 해석하다 멈춘 데까지를 돌려준다(RDATA 안의 이름).
function DecodeName(const ABuf: TBytes; var APos: Integer): string;
begin
  TryDecodeName(ABuf, APos, Result);
end;

{$ENDREGION}

{$REGION 'RDATA'}

function Ipv4ToStr(const ABuf: TBytes; const AOffset: Integer): string;
begin
  Result := Format('%d.%d.%d.%d', [ABuf[AOffset], ABuf[AOffset + 1], ABuf[AOffset + 2], ABuf[AOffset + 3]]);
end;

function Ipv6ToStr(const ABuf: TBytes; const AOffset: Integer): string;
var
  LAddr: array[0..15] of Byte;
  LStr: array[0..63] of WideChar;
begin
  Result := '';

  Move(ABuf[AOffset], LAddr, 16);
  FillChar(LStr, SizeOf(LStr), 0);
  if (InetNtopW(Integer(AF_INET6), @LAddr, @LStr[0], Length(LStr)) <> nil) then
    Result := string(PWideChar(@LStr[0]));
end;

function StrToIpv4Bytes(const AIp: string): TBytes;
var
  LParts: TArray<string>;
begin
  SetLength(Result, 4);
  LParts := AIp.Split(['.']);
  for var I := 0 to 3 do
    if (I <= High(LParts)) then
      Result[I] := Byte(StrToIntDef(LParts[I], 0));
end;

function StrToIpv6Bytes(const AIp: string): TBytes;
var
  LAddr: array[0..15] of Byte;
begin
  SetLength(Result, 16);
  FillChar(LAddr, 16, 0);
  if InetPtonW(Integer(AF_INET6), PWideChar(AIp), @LAddr) = 1 then
    Move(LAddr, Result[0], 16);
end;

{$ENDREGION}

{$REGION 'TDnsMessage'}

function TDnsMessage.RCode: Byte;
begin
  Result := Byte(Flags and DNS_RCODE_MASK);
end;

function TDnsMessage.IsResponse: Boolean;
begin
  Result := (Flags and DNS_FLAG_QR) <> 0;
end;

function TDnsMessage.Truncated: Boolean;
begin
  Result := (Flags and DNS_FLAG_TC) <> 0;
end;

function BuildRData(const ARec: TDnsResourceRecord): TBytes;
begin
  Result := nil;
  case ARec.RType of
    DNS_TYPE_A:
      Result := StrToIpv4Bytes(ARec.Data);
    DNS_TYPE_AAAA:
      Result := StrToIpv6Bytes(ARec.Data);
    DNS_TYPE_CNAME, DNS_TYPE_NS, DNS_TYPE_PTR, DNS_TYPE_SOA:
      Result := EncodeName(ARec.Data);
    DNS_TYPE_MX:
      begin
        WriteU16BE(Result, ARec.Preference);
        WriteBytes(Result, EncodeName(ARec.Data));
      end;
    DNS_TYPE_TXT:
      if (Length(ARec.Texts) > 0) then
      begin
        for var LText in ARec.Texts do
        begin
          var LTxt := TEncoding.UTF8.GetBytes(LText);
          if (Length(LTxt) > 255) then
            SetLength(LTxt, 255);
          WriteU8(Result, Byte(Length(LTxt)));
          WriteBytes(Result, LTxt);
        end;
      end
      else
      begin
        // 주의: character-string 하나는 255바이트까지다. 넘으면 자르지 않고 여러 문자열로 나눈다 — 받는 쪽이 이어 붙인다.
        var LTxt := TEncoding.UTF8.GetBytes(ARec.Data);
        var LOff := 0;
        repeat
          var LLen := Length(LTxt) - LOff;
          if (LLen > 255) then
            LLen := 255;
          WriteU8(Result, Byte(LLen));
          WriteBytes(Result, Copy(LTxt, LOff, LLen));
          Inc(LOff, LLen);
        until LOff >= Length(LTxt);
      end;
  else
    // 미지원 타입: Data 를 UTF-8 raw 로
    Result := TEncoding.UTF8.GetBytes(ARec.Data);
  end;
end;

procedure PutRecord(var ABuf: TBytes; const ARec: TDnsResourceRecord);
begin
  WriteBytes(ABuf, EncodeName(ARec.Name));
  WriteU16BE(ABuf, ARec.RType);
  WriteU16BE(ABuf, ARec.RClass);
  WriteU32BE(ABuf, ARec.TTL);

  var LRData := BuildRData(ARec);
  WriteU16BE(ABuf, Word(Length(LRData)));
  WriteBytes(ABuf, LRData);
end;

function TDnsMessage.ToBytes: TBytes;
begin
  Result := nil;
  WriteU16BE(Result, ID);
  WriteU16BE(Result, Flags);
  WriteU16BE(Result, Word(Length(Questions)));
  WriteU16BE(Result, Word(Length(Answers)));
  WriteU16BE(Result, Word(Length(Authorities)));
  WriteU16BE(Result, Word(Length(Additionals)));

  for var LQ in Questions do
  begin
    WriteBytes(Result, EncodeName(LQ.Name));
    WriteU16BE(Result, LQ.RType);
    WriteU16BE(Result, LQ.RClass);
  end;

  for var LR in Answers do
    PutRecord(Result, LR);

  for var LR in Authorities do
    PutRecord(Result, LR);

  for var LR in Additionals do
    PutRecord(Result, LR);
end;

function ParseRData(const ABuf: TBytes; const AType: Word; const ARDataPos, ARDLen: Integer; out APreference: Word;
  out ATexts: TArray<string>): string;
var
  LPos: Integer;
begin
  Result := '';
  APreference := 0;
  ATexts := nil;

  case AType of
    DNS_TYPE_A:
      if (ARDLen >= 4) then
        Result := Ipv4ToStr(ABuf, ARDataPos);
    DNS_TYPE_AAAA:
      if (ARDLen >= 16) then
        Result := Ipv6ToStr(ABuf, ARDataPos);
    DNS_TYPE_CNAME, DNS_TYPE_NS, DNS_TYPE_PTR, DNS_TYPE_SOA:
      begin
        LPos := ARDataPos;
        Result := DecodeName(ABuf, LPos);
      end;
    DNS_TYPE_MX:
      begin
        LPos := ARDataPos;
        GetWord(ABuf, LPos, APreference);
        Result := DecodeName(ABuf, LPos);
      end;
    DNS_TYPE_TXT:
      begin
        // RDATA 는 <character-string> 이 하나 이상 이어진 것이다. 이어 붙인 바이트를 한 번에 UTF-8 로 푼다 —
        // 255바이트 경계가 멀티바이트 글자 가운데를 자를 수 있어서다.
        //   주의: 상대가 보낸 옥텟열이다 — 잘못된 UTF-8 은 예외가 아니라 U+FFFD 로 푼다.
        var LAll: TBytes;
        var LAllLen := 0;
        var LCount := 0;
        SetLength(LAll, ARDLen);
        LPos := ARDataPos;
        while (LPos < ARDataPos + ARDLen) do
        begin
          var LTxtLen := ABuf[LPos];
          if (LPos + 1 + LTxtLen > ARDataPos + ARDLen) then
            Break;
          if (LCount = Length(ATexts)) then
          begin
            SetLength(ATexts, LCount * 2 + 4);
          end;
          ATexts[LCount] := Utf8Lenient(ABuf, LPos + 1, LTxtLen);
          Inc(LCount);
          if (LTxtLen > 0) then
          begin
            Move(ABuf[LPos + 1], LAll[LAllLen], LTxtLen);
          end;
          Inc(LAllLen, LTxtLen);
          Inc(LPos, 1 + LTxtLen);
        end;
        SetLength(ATexts, LCount);
        Result := Utf8Lenient(LAll, 0, LAllLen);
      end;
  end;
end;

function ParseRecord(const ABuf: TBytes; var APos: Integer; out ARec: TDnsResourceRecord): Boolean;
var
  LRDLen: Word;
begin
  Result := False;
  ARec := Default(TDnsResourceRecord);

  if not TryDecodeName(ABuf, APos, ARec.Name) then
    Exit;

  if not GetWord(ABuf, APos, ARec.RType) then
    Exit;

  if not GetWord(ABuf, APos, ARec.RClass) then
    Exit;

  if not GetCardinal(ABuf, APos, ARec.TTL) then
    Exit;

  if not GetWord(ABuf, APos, LRDLen) then
    Exit;

  if (APos + LRDLen > Length(ABuf)) then
    Exit;

  ARec.Data := ParseRData(ABuf, ARec.RType, APos, LRDLen, ARec.Preference, ARec.Texts);
  Inc(APos, LRDLen);   // RDATA 는 고정 길이만큼 진행(내부 압축 포인터와 무관)
  Result := True;
end;

class function TDnsMessage.TryParse(const ABytes: TBytes; out AMsg: TDnsMessage): Boolean;
var
  LPos: Integer;
  LQD, LAN, LNS, LAR: Word;
begin
  Result := False;
  AMsg := Default(TDnsMessage);
  if (Length(ABytes) < 12) then
    Exit;

  LPos := 0;
  GetWord(ABytes, LPos, AMsg.ID);
  GetWord(ABytes, LPos, AMsg.Flags);
  GetWord(ABytes, LPos, LQD);
  GetWord(ABytes, LPos, LAN);
  GetWord(ABytes, LPos, LNS);
  GetWord(ABytes, LPos, LAR);

  // 카운트 새너티: 선언된 레코드 수가 데이터그램이 담을 수 있는 최소 바이트를 초과하면 거부.
  // (Word 카운트 최대 65535 → SetLength 할당 폭탄 방어. 질문 최소 5B, RR 최소 11B)
  if (LQD > (Length(ABytes) - 12) div DNS_MIN_QUESTION_SIZE) then Exit;
  if (LAN + LNS + LAR > (Length(ABytes) - 12) div DNS_MIN_RR_SIZE) then Exit;

  // Questions
  SetLength(AMsg.Questions, LQD);
  for var I := 0 to LQD - 1 do
  begin
    if not TryDecodeName(ABytes, LPos, AMsg.Questions[I].Name) then
      Exit;

    if not GetWord(ABytes, LPos, AMsg.Questions[I].RType) then
      Exit;

    if not GetWord(ABytes, LPos, AMsg.Questions[I].RClass) then
      Exit;
  end;

  // Answers / Authorities / Additionals
  SetLength(AMsg.Answers, LAN);
  for var I := 0 to LAN - 1 do
    if not ParseRecord(ABytes, LPos, AMsg.Answers[I]) then
      Exit;

  SetLength(AMsg.Authorities, LNS);
  for var I := 0 to LNS - 1 do
    if not ParseRecord(ABytes, LPos, AMsg.Authorities[I]) then
      Exit;

  SetLength(AMsg.Additionals, LAR);
  for var I := 0 to LAR - 1 do
    if not ParseRecord(ABytes, LPos, AMsg.Additionals[I]) then
      Exit;

  Result := True;
end;

{$ENDREGION}

function DnsNameToAscii(const AName: string): string;
var
  LBuf: array[0..255] of Char;
begin
  var LLabels := AName.Split(['.']);
  for var I := 0 to High(LLabels) do
  begin
    var LAscii := True;
    for var C in LLabels[I] do
    begin
      if (Ord(C) > 127) then
      begin
        LAscii := False;
        Break;
      end;
    end;
    if LAscii then
      Continue;
    var LLen := IdnToAscii(0, PChar(LLabels[I]), Length(LLabels[I]), @LBuf[0], Length(LBuf));
    if (LLen > 0) then
      SetString(LLabels[I], PChar(@LBuf[0]), LLen);
  end;
  Result := string.Join('.', LLabels);
end;

function DnsBuildQuery(const AID: Word; const AName: string; const AType: Word): TDnsMessage;
begin
  Result := Default(TDnsMessage);
  Result.ID := AID;
  Result.Flags := DNS_FLAG_RD;   // recursion desired
  SetLength(Result.Questions, 1);
  Result.Questions[0].Name := AName;
  Result.Questions[0].RType := AType;
  Result.Questions[0].RClass := DNS_CLASS_IN;
end;

end.
