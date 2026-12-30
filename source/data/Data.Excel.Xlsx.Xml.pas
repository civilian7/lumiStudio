/// <summary>
///   Light sequential XML reader for reading xlsx parts. Scans the UTF-8 bytes as they are and makes strings of
///   names, attributes and text only when asked.
/// </summary>
/// <remarks>
///   DTDs and external entities are not expanded (xlsx parts have none). Namespaces are matched by local name
///   only, with the prefix removed.
///   Each token reports its original byte range (<c>TokenStart</c>, <c>TokenEnd</c>), so that an element that was
///   not edited can be carried over as is on save.
/// </remarks>
unit Data.Excel.Xlsx.Xml;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

resourcestring
  SXmlBroken = 'XML 이 깨졌습니다: %s (위치 %d)';

type
  /// <summary>When the XML is broken and cannot be read.</summary>
  EXlsxXmlError = class(Exception);

  TXmlToken = (xtNone, xtStart, xtEnd, xtText, xtEof);

  /// <summary>Sequential XML reader.</summary>
  /// <remarks>
  ///   <c>&lt;a/&gt;</c> yields a start (<c>SelfClosing</c> true) followed by one more end token — the caller does
  ///   not need to distinguish the two forms.
  ///   <c>Depth</c> is the depth of the element on start and end tokens (root 1).
  /// </remarks>
  TXmlReader = class
  strict private
    FData: TBytes;
    FLen: Integer;
    FPos: Integer;
    FToken: TXmlToken;
    FTokStart: Integer;
    FTokEnd: Integer;
    FQStart: Integer;
    FNameStart: Integer;
    FNameEnd: Integer;
    FAttrStart: Integer;
    FAttrEnd: Integer;
    FTextStart: Integer;
    FTextEnd: Integer;
    FTextCData: Boolean;
    FSelfClosing: Boolean;
    FPendingEnd: Boolean;
    FDecPending: Boolean;
    FDepth: Integer;
    procedure Fail(const AWhat: string);
    function IndexOfSeq(const ASeq: RawByteString; AFrom: Integer): Integer;
    procedure ParseName(var APos: Integer);
    function LocalEquals(AStart, AEnd: Integer; const ALocal: string): Boolean;
  public
    constructor Create(const AData: TBytes);

    /// <summary>Moves to the next token.</summary>
    function Next: TXmlToken;
    /// <summary>Whether the local name of a start or end token is this one (ASCII names only).</summary>
    function NameIs(const ALocal: string): Boolean;
    /// <summary>Local name of a start or end token.</summary>
    function LocalName: string;
    /// <summary>Prefix and ':' of a start or end token (empty string if none).</summary>
    function Prefix: string;
    /// <summary>Attribute value of a start token (found by local name). False if absent.</summary>
    function TryAttr(const ALocal: string; out AValue: string): Boolean;
    /// <summary>Attribute value of a start token. An empty string if absent.</summary>
    function Attr(const ALocal: string): string;
    /// <summary>Raw text of the attribute part of a start token (still escaped, leading space included).</summary>
    function AttrSource: string;
    /// <summary>Value of a text token (entities expanded and line breaks normalized to LF).</summary>
    function Text: string;
    /// <summary>Called on a start token, returns all text up to the matching end token concatenated. Stops on the end
/// token.</summary>
    function ElementText: string;
    /// <summary>Called on a start token, skips to the matching end token.</summary>
    procedure Skip;

    property Token: TXmlToken read FToken;
    /// <summary>Position of the first byte of the current token.</summary>
    property TokenStart: Integer read FTokStart;
    /// <summary>Position of the byte right after the current token.</summary>
    property TokenEnd: Integer read FTokEnd;
    property SelfClosing: Boolean read FSelfClosing;
    property Depth: Integer read FDepth;
    /// <summary>The bytes being read (after BOM and UTF-16 are converted to UTF-8).</summary>
    property Data: TBytes read FData;
  end;

/// <summary>Expands the entities of XML text (&amp;lt; &amp;gt; &amp;amp; &amp;quot; &amp;apos; &amp;#n;
/// &amp;#xh;).</summary>
function XmlUnescape(const AText: string): string;

/// <summary>Escapes so that it can be used in text content and attribute values.</summary>
/// <remarks>Control characters XML 1.0 does not accept are changed to OOXML's _xHHHH_ form (the way Excel
/// does).</remarks>
function XmlEscape(const AText: string; AForAttr: Boolean = False): string;

/// <summary>Expands the _xHHHH_ form of OOXML text into characters.</summary>
function XmlDecodeOoxml(const AText: string): string;

implementation

uses
  System.Lang;

function IsSpace(AByte: Byte): Boolean; inline;
begin
  Result := (AByte = $20) or (AByte = $09) or (AByte = $0A) or (AByte = $0D);
end;

function XmlUnescape(const AText: string): string;
begin
  if Pos('&', AText) = 0 then
  begin
    Exit(AText);
  end;

  var LSb := TStringBuilder.Create(Length(AText));
  try
    var I := 1;
    var LLen := Length(AText);
    while I <= LLen do
    begin
      var LCh := AText[I];
      if LCh <> '&' then
      begin
        LSb.Append(LCh);
        Inc(I);
        Continue;
      end;

      var LSemi := I + 1;
      while (LSemi <= LLen) and (LSemi - I <= 12) and (AText[LSemi] <> ';') do
      begin
        Inc(LSemi);
      end;

      if (LSemi > LLen) or (AText[LSemi] <> ';') then
      begin
        LSb.Append(LCh);
        Inc(I);
        Continue;
      end;

      var LName := Copy(AText, I + 1, LSemi - I - 1);
      var LCode := -1;
      if LName = 'lt' then
      begin
        LCode := Ord('<');
      end
      else
      begin
        if LName = 'gt' then
        begin
          LCode := Ord('>');
        end
        else
        begin
          if LName = 'amp' then
          begin
            LCode := Ord('&');
          end
          else
          begin
            if LName = 'quot' then
            begin
              LCode := Ord('"');
            end
            else
            begin
              if LName = 'apos' then
              begin
                LCode := Ord('''');
              end
              else
              begin
                if (Length(LName) >= 2) and (LName[1] = '#') then
                begin
                  if (LName[2] = 'x') or (LName[2] = 'X') then
                  begin
                    LCode := StrToIntDef('$' + Copy(LName, 3, MaxInt), -1);
                  end
                  else
                  begin
                    LCode := StrToIntDef(Copy(LName, 2, MaxInt), -1);
                  end;
                end;
              end;
            end;
          end;
        end;
      end;

      if (LCode < 0) or (LCode > $10FFFF) then
      begin
        LSb.Append(LCh);
        Inc(I);
        Continue;
      end;

      if LCode > $FFFF then
      begin
        LSb.Append(Char($D800 + ((LCode - $10000) shr 10)));
        LSb.Append(Char($DC00 + ((LCode - $10000) and $3FF)));
      end
      else
      begin
        LSb.Append(Char(LCode));
      end;

      I := LSemi + 1;
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

function IsXmlChar(ACh: Char): Boolean; inline;
begin
  Result := (ACh >= #$20) or (ACh = #9) or (ACh = #10) or (ACh = #13);
end;

function IsHexDigit(ACh: Char): Boolean; inline;
begin
  Result := CharInSet(ACh, ['0'..'9', 'a'..'f', 'A'..'F']);
end;

// _xHHHH_ 꼴인가(I 는 '_' 자리).
function IsOoxmlEscapeAt(const AText: string; I: Integer): Boolean;
begin
  Result := (I + 6 <= Length(AText)) and (AText[I] = '_') and (AText[I + 1] = 'x') and IsHexDigit(AText[I + 2]) and
    IsHexDigit(AText[I + 3]) and IsHexDigit(AText[I + 4]) and IsHexDigit(AText[I + 5]) and (AText[I + 6] = '_');
end;

function XmlEscape(const AText: string; AForAttr: Boolean): string;
begin
  var LSb := TStringBuilder.Create(Length(AText) + 8);
  try
    for var I := 1 to Length(AText) do
    begin
      var LCh := AText[I];
      case LCh of
        '&':
          begin
            LSb.Append('&amp;');
          end;
        '<':
          begin
            LSb.Append('&lt;');
          end;
        '>':
          begin
            LSb.Append('&gt;');
          end;
        '"':
          begin
            if AForAttr then
            begin
              LSb.Append('&quot;');
            end
            else
            begin
              LSb.Append(LCh);
            end;
          end;
        '_':
          begin
            // 글자 그대로의 _xHHHH_ 가 읽을 때 문자로 풀리지 않게 '_' 를 _x005F_ 로 쓴다.
            if IsOoxmlEscapeAt(AText, I) then
            begin
              LSb.Append('_x005F_');
            end
            else
            begin
              LSb.Append(LCh);
            end;
          end;
      else
        if not IsXmlChar(LCh) then
        begin
          LSb.Append('_x').Append(IntToHex(Ord(LCh), 4)).Append('_');
        end
        else
        begin
          if AForAttr and ((LCh = #9) or (LCh = #10) or (LCh = #13)) then
          begin
            LSb.Append('&#').Append(Ord(LCh)).Append(';');
          end
          else
          begin
            LSb.Append(LCh);
          end;
        end;
      end;
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

function XmlDecodeOoxml(const AText: string): string;
begin
  if Pos('_x', AText) = 0 then
  begin
    Exit(AText);
  end;

  var LSb := TStringBuilder.Create(Length(AText));
  try
    var I := 1;
    while I <= Length(AText) do
    begin
      if IsOoxmlEscapeAt(AText, I) then
      begin
        LSb.Append(Char(StrToInt('$' + Copy(AText, I + 2, 4))));
        Inc(I, 7);
        Continue;
      end;

      LSb.Append(AText[I]);
      Inc(I);
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

{ TXmlReader }

constructor TXmlReader.Create(const AData: TBytes);
begin
  inherited Create;
  FData := AData;
  FLen := Length(FData);

  if (FLen >= 2) and (FData[0] = $FF) and (FData[1] = $FE) then
  begin
    FData := TEncoding.UTF8.GetBytes(TEncoding.Unicode.GetString(AData, 2, FLen - 2));
  end
  else
  begin
    if (FLen >= 2) and (FData[0] = $FE) and (FData[1] = $FF) then
    begin
      FData := TEncoding.UTF8.GetBytes(TEncoding.BigEndianUnicode.GetString(AData, 2, FLen - 2));
    end
    else
    begin
      if (FLen >= 2) and (FData[0] = Ord('<')) and (FData[1] = 0) then
      begin
        FData := TEncoding.UTF8.GetBytes(TEncoding.Unicode.GetString(AData));
      end;
    end;
  end;

  FLen := Length(FData);
  if (FLen >= 3) and (FData[0] = $EF) and (FData[1] = $BB) and (FData[2] = $BF) then
  begin
    FPos := 3;
  end;
end;

procedure TXmlReader.Fail(const AWhat: string);
begin
  raise EXlsxXmlError.CreateResFmt(@SXmlBroken, [AWhat, FPos]);
end;

function TXmlReader.IndexOfSeq(const ASeq: RawByteString; AFrom: Integer): Integer;
begin
  var LSeqLen := Length(ASeq);
  var I := AFrom;
  while I + LSeqLen <= FLen do
  begin
    if FData[I] = Byte(ASeq[1]) then
    begin
      var J := 2;
      while (J <= LSeqLen) and (FData[I + J - 1] = Byte(ASeq[J])) do
      begin
        Inc(J);
      end;

      if J > LSeqLen then
      begin
        Exit(I);
      end;
    end;

    Inc(I);
  end;

  Result := -1;
end;

procedure TXmlReader.ParseName(var APos: Integer);
begin
  FQStart := APos;
  FNameStart := APos;
  while (APos < FLen) and not IsSpace(FData[APos]) and (FData[APos] <> Ord('>')) and (FData[APos] <> Ord('/')) do
  begin
    if FData[APos] = Ord(':') then
    begin
      FNameStart := APos + 1;
    end;

    Inc(APos);
  end;

  FNameEnd := APos;
  if FNameEnd = FNameStart then
  begin
    Fail('name');
  end;
end;

function TXmlReader.Next: TXmlToken;
begin
  if FPendingEnd then
  begin
    FPendingEnd := False;
    FToken := xtEnd;
    FTokStart := FTokEnd;
    FSelfClosing := False;
    FDecPending := True;
    Exit(FToken);
  end;

  if FDecPending then
  begin
    Dec(FDepth);
    FDecPending := False;
  end;

  while True do
  begin
    if FPos >= FLen then
    begin
      FToken := xtEof;
      FTokStart := FLen;
      FTokEnd := FLen;
      Exit(FToken);
    end;

    FTokStart := FPos;

    if FData[FPos] <> Ord('<') then
    begin
      while (FPos < FLen) and (FData[FPos] <> Ord('<')) do
      begin
        Inc(FPos);
      end;

      FTextStart := FTokStart;
      FTextEnd := FPos;
      FTextCData := False;
      FTokEnd := FPos;
      FToken := xtText;
      Exit(FToken);
    end;

    if (FPos + 1 < FLen) and (FData[FPos + 1] = Ord('?')) then
    begin
      var LEnd := IndexOfSeq('?>', FPos + 2);
      if LEnd < 0 then
      begin
        Fail('<?');
      end;

      FPos := LEnd + 2;
      Continue;
    end;

    if (FPos + 1 < FLen) and (FData[FPos + 1] = Ord('!')) then
    begin
      if IndexOfSeq('<!--', FPos) = FPos then
      begin
        var LEnd := IndexOfSeq('-->', FPos + 4);
        if LEnd < 0 then
        begin
          Fail('<!--');
        end;

        FPos := LEnd + 3;
        Continue;
      end;

      if IndexOfSeq('<![CDATA[', FPos) = FPos then
      begin
        var LEnd := IndexOfSeq(']]>', FPos + 9);
        if LEnd < 0 then
        begin
          Fail('CDATA');
        end;

        FTextStart := FPos + 9;
        FTextEnd := LEnd;
        FTextCData := True;
        FPos := LEnd + 3;
        FTokEnd := FPos;
        FToken := xtText;
        Exit(FToken);
      end;

      // <!DOCTYPE ...> — 안쪽 [ ] 묶음을 건너뛴다.
      var LBracket := 0;
      Inc(FPos, 2);
      while FPos < FLen do
      begin
        if FData[FPos] = Ord('[') then
        begin
          Inc(LBracket);
        end
        else
        begin
          if FData[FPos] = Ord(']') then
          begin
            Dec(LBracket);
          end
          else
          begin
            if (FData[FPos] = Ord('>')) and (LBracket <= 0) then
            begin
              Break;
            end;
          end;
        end;

        Inc(FPos);
      end;

      Inc(FPos);
      Continue;
    end;

    if (FPos + 1 < FLen) and (FData[FPos + 1] = Ord('/')) then
    begin
      var P := FPos + 2;
      ParseName(P);
      while (P < FLen) and (FData[P] <> Ord('>')) do
      begin
        Inc(P);
      end;

      if P >= FLen then
      begin
        Fail('</');
      end;

      FPos := P + 1;
      FTokEnd := FPos;
      FSelfClosing := False;
      FDecPending := True;
      FToken := xtEnd;
      Exit(FToken);
    end;

    // 시작 태그 — 따옴표 안의 '>' 는 건너뛴다.
    var P := FPos + 1;
    ParseName(P);
    FAttrStart := P;
    var LQuote: Byte := 0;
    while P < FLen do
    begin
      var B := FData[P];
      if LQuote <> 0 then
      begin
        if B = LQuote then
        begin
          LQuote := 0;
        end;
      end
      else
      begin
        if (B = Ord('"')) or (B = Ord('''')) then
        begin
          LQuote := B;
        end
        else
        begin
          if B = Ord('>') then
          begin
            Break;
          end;
        end;
      end;

      Inc(P);
    end;

    if P >= FLen then
    begin
      Fail('<');
    end;

    FSelfClosing := FData[P - 1] = Ord('/');
    if FSelfClosing then
    begin
      FAttrEnd := P - 1;
    end
    else
    begin
      FAttrEnd := P;
    end;

    FPos := P + 1;
    FTokEnd := FPos;
    Inc(FDepth);
    FPendingEnd := FSelfClosing;
    FToken := xtStart;
    Exit(FToken);
  end;
end;

function TXmlReader.LocalEquals(AStart, AEnd: Integer; const ALocal: string): Boolean;
begin
  if AEnd - AStart <> Length(ALocal) then
  begin
    Exit(False);
  end;

  for var I := 0 to AEnd - AStart - 1 do
  begin
    if FData[AStart + I] <> Ord(ALocal[I + 1]) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

function TXmlReader.NameIs(const ALocal: string): Boolean;
begin
  Result := (FToken in [xtStart, xtEnd]) and LocalEquals(FNameStart, FNameEnd, ALocal);
end;

function TXmlReader.LocalName: string;
begin
  Result := TEncoding.UTF8.GetString(FData, FNameStart, FNameEnd - FNameStart);
end;

function TXmlReader.Prefix: string;
begin
  Result := TEncoding.UTF8.GetString(FData, FQStart, FNameStart - FQStart);
end;

function TXmlReader.TryAttr(const ALocal: string; out AValue: string): Boolean;
begin
  AValue := '';
  if FToken <> xtStart then
  begin
    Exit(False);
  end;

  var P := FAttrStart;
  while P < FAttrEnd do
  begin
    while (P < FAttrEnd) and IsSpace(FData[P]) do
    begin
      Inc(P);
    end;

    if P >= FAttrEnd then
    begin
      Break;
    end;

    var LQStart := P;
    var LLocalStart := P;
    while (P < FAttrEnd) and (FData[P] <> Ord('=')) and not IsSpace(FData[P]) do
    begin
      if FData[P] = Ord(':') then
      begin
        LLocalStart := P + 1;
      end;

      Inc(P);
    end;

    var LNameEnd := P;
    while (P < FAttrEnd) and (IsSpace(FData[P]) or (FData[P] = Ord('='))) do
    begin
      Inc(P);
    end;

    if (P >= FAttrEnd) or ((FData[P] <> Ord('"')) and (FData[P] <> Ord(''''))) then
    begin
      Fail('attribute');
    end;

    var LQuote := FData[P];
    Inc(P);
    var LValStart := P;
    while (P < FAttrEnd) and (FData[P] <> LQuote) do
    begin
      Inc(P);
    end;

    var LValEnd := P;
    Inc(P);

    // xmlns·xmlns:x 는 이름공간 선언이지 속성이 아니다.
    var LIsNs := (LLocalStart - LQStart = 6) and LocalEquals(LQStart, LQStart + 5, 'xmlns');
    if not LIsNs then
    begin
      LIsNs := (LLocalStart = LQStart) and LocalEquals(LQStart, LNameEnd, 'xmlns');
    end;

    if not LIsNs and LocalEquals(LLocalStart, LNameEnd, ALocal) then
    begin
      AValue := XmlUnescape(TEncoding.UTF8.GetString(FData, LValStart, LValEnd - LValStart));
      Exit(True);
    end;
  end;

  Result := False;
end;

function TXmlReader.Attr(const ALocal: string): string;
begin
  TryAttr(ALocal, Result);
end;

function TXmlReader.AttrSource: string;
begin
  Result := TEncoding.UTF8.GetString(FData, FAttrStart, FAttrEnd - FAttrStart);
end;

function TXmlReader.Text: string;
begin
  Result := TEncoding.UTF8.GetString(FData, FTextStart, FTextEnd - FTextStart);
  if not FTextCData then
  begin
    Result := XmlUnescape(Result);
  end;

  if Pos(#13, Result) > 0 then
  begin
    Result := StringReplace(Result, #13#10, #10, [rfReplaceAll]);
    Result := StringReplace(Result, #13, #10, [rfReplaceAll]);
  end;
end;

function TXmlReader.ElementText: string;
begin
  Result := '';
  if FToken <> xtStart then
  begin
    Exit;
  end;

  var LDepth := FDepth;
  while Next <> xtEof do
  begin
    if FToken = xtText then
    begin
      Result := Result + Text;
    end
    else
    begin
      if (FToken = xtEnd) and (FDepth = LDepth) then
      begin
        Exit;
      end;
    end;
  end;

  Fail('end of element');
end;

procedure TXmlReader.Skip;
begin
  if FToken <> xtStart then
  begin
    Exit;
  end;

  var LDepth := FDepth;
  while Next <> xtEof do
  begin
    if (FToken = xtEnd) and (FDepth = LDepth) then
    begin
      Exit;
    end;
  end;

  Fail('end of element');
end;

var
  XmlResStrings: array[0..0] of TResStringItem;

initialization
  XmlResStrings[0].Res := @SXmlBroken; XmlResStrings[0].Name := 'SXmlBroken';
  RegisterLangStrings('Data.Excel.Xlsx.Xml', XmlResStrings);

finalization
  UnregisterLangStrings(XmlResStrings);

end.
