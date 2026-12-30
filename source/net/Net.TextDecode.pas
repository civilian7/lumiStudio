{******************************************************************************}
{                                                                              }
{       Delphi network library                                                 }
{                                                                              }
{       UTF-8 decoding of network bytes: strict/lenient decoding without exceptions         }
{                                                                              }
{******************************************************************************}
unit Net.TextDecode;

{
  Warning: TEncoding.UTF8.GetString raises EEncodingError on an invalid byte sequence. If data the peer sent
  (datagrams, headers, records) is decoded with it, a single byte kills the receiving thread or makes the parser raise.
  Decode bytes from the network with this unit.

  - TryUtf8Decode : strict. False (no exception) for an invalid sequence. For places where the value must be exact
                    (authentication names etc.).
  - Utf8Lenient   : lenient. Invalid sequences become U+FFFD (WHATWG "maximal subpart" rule). For places that must go
                    on, such as display, logs and header parsing.

  Warning: surrogates (ED A0..BF), overlong forms (C0/C1, E0 80..9F, F0 80..8F) and above U+10FFFF are invalid
  sequences.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

/// <summary>Strictly decodes a UTF-8 byte sequence. Returns False for an invalid sequence, without raising.</summary>
/// <param name="ABuf">Source buffer</param>
/// <param name="AOffset">Start position</param>
/// <param name="ALen">Length. False if the range leaves the buffer</param>
/// <param name="AText">Decoded string (empty on failure)</param>
function TryUtf8Decode(const ABuf: TBytes; const AOffset, ALen: Integer; out AText: string): Boolean; overload;
/// <summary>Strictly decodes the whole buffer. False for an invalid sequence.</summary>
function TryUtf8Decode(const ABuf: TBytes; out AText: string): Boolean; overload;

/// <summary>Leniently decodes a UTF-8 byte sequence. Invalid sequences become U+FFFD, without raising.</summary>
/// <remarks>If the range leaves the buffer, only the part inside the buffer is decoded.</remarks>
function Utf8Lenient(const ABuf: TBytes; const AOffset, ALen: Integer): string; overload;
/// <summary>Leniently decodes the whole buffer.</summary>
function Utf8Lenient(const ABuf: TBytes): string; overload;

implementation

const
  REPLACEMENT_CHAR = #$FFFD;

// AStrict 이면 첫 잘못된 열에서 False 로 끝낸다. 아니면 U+FFFD 를 넣고 계속한다.
function _Decode(const ABuf: TBytes; AOffset, ALen: Integer; const AStrict: Boolean; out AText: string): Boolean;
var
  LSB: TStringBuilder;
  LPos: Integer;
  LEnd: Integer;
  B: Byte;
  LNeed: Integer;
  LLower: Byte;
  LUpper: Byte;
  LCode: Cardinal;
  LOk: Boolean;
begin
  AText := '';
  Result := True;

  if (AOffset < 0) or (ALen <= 0) or (AOffset >= Length(ABuf)) then
  begin
    Result := (ALen = 0) or (not AStrict);
    Exit;
  end;

  if (ALen > Length(ABuf) - AOffset) then
  begin
    if AStrict then
    begin
      Exit(False);
    end;
    ALen := Length(ABuf) - AOffset;
  end;

  LSB := TStringBuilder.Create(ALen);
  try
    LPos := AOffset;
    LEnd := AOffset + ALen;

    while (LPos < LEnd) do
    begin
      B := ABuf[LPos];
      Inc(LPos);

      if (B < $80) then
      begin
        LSB.Append(Char(B));
        Continue;
      end;

      LLower := $80;
      LUpper := $BF;

      case B of
        $C2..$DF:
          begin
            LNeed := 1;
            LCode := B and $1F;
          end;
        $E0..$EF:
          begin
            LNeed := 2;
            LCode := B and $0F;
            if (B = $E0) then
            begin
              LLower := $A0;
            end
            else if (B = $ED) then
            begin
              LUpper := $9F;
            end;
          end;
        $F0..$F4:
          begin
            LNeed := 3;
            LCode := B and $07;
            if (B = $F0) then
            begin
              LLower := $90;
            end
            else if (B = $F4) then
            begin
              LUpper := $8F;
            end;
          end;
      else
        begin
          if AStrict then
          begin
            Exit(False);
          end;
          LSB.Append(REPLACEMENT_CHAR);
          Continue;
        end;
      end;

      LOk := True;
      while (LNeed > 0) do
      begin
        // 주의: 맞지 않는 이음 바이트는 소비하지 않는다 — 다음 글자의 첫 바이트일 수 있다.
        if (LPos >= LEnd) or (ABuf[LPos] < LLower) or (ABuf[LPos] > LUpper) then
        begin
          LOk := False;
          Break;
        end;
        LCode := (LCode shl 6) or (ABuf[LPos] and $3F);
        Inc(LPos);
        Dec(LNeed);
        LLower := $80;
        LUpper := $BF;
      end;

      if not LOk then
      begin
        if AStrict then
        begin
          Exit(False);
        end;
        LSB.Append(REPLACEMENT_CHAR);
        Continue;
      end;

      if (LCode >= $10000) then
      begin
        Dec(LCode, $10000);
        LSB.Append(Char($D800 + (LCode shr 10)));
        LSB.Append(Char($DC00 + (LCode and $3FF)));
      end
      else
      begin
        LSB.Append(Char(LCode));
      end;
    end;

    AText := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function TryUtf8Decode(const ABuf: TBytes; const AOffset, ALen: Integer; out AText: string): Boolean;
begin
  Result := _Decode(ABuf, AOffset, ALen, True, AText);
  if not Result then
  begin
    AText := '';
  end;
end;

function TryUtf8Decode(const ABuf: TBytes; out AText: string): Boolean;
begin
  Result := TryUtf8Decode(ABuf, 0, Length(ABuf), AText);
end;

function Utf8Lenient(const ABuf: TBytes; const AOffset, ALen: Integer): string;
begin
  _Decode(ABuf, AOffset, ALen, False, Result);
end;

function Utf8Lenient(const ABuf: TBytes): string;
begin
  Result := Utf8Lenient(ABuf, 0, Length(ABuf));
end;

end.
