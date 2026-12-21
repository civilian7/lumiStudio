/// <summary>
///   xlsx 부품을 읽는 가벼운 순차 XML 판독기. UTF-8 바이트를 그대로 훑고, 이름·속성·글자는 물을 때만 문자열로 만든다.
/// </summary>
/// <remarks>
///   DTD·외부 엔터티는 풀지 않는다(xlsx 부품에는 없다). 이름공간은 접두어를 떼고 지역 이름으로만 맞춘다.
///   토큰마다 원본 바이트 범위(<c>TokenStart</c>·<c>TokenEnd</c>)를 알려 주어, 고치지 않은 요소는 저장 때 그대로 옮길 수 있다.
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
  /// <summary>XML 이 깨져 읽을 수 없을 때.</summary>
  EXlsxXmlError = class(Exception);

  TXmlToken = (xtNone, xtStart, xtEnd, xtText, xtEof);

  /// <summary>순차 XML 판독기.</summary>
  /// <remarks>
  ///   <c>&lt;a/&gt;</c> 는 시작(<c>SelfClosing</c> 참) 다음에 끝 토큰을 한 번 더 낸다 — 부르는 쪽은 두 꼴을 가리지 않아도 된다.
  ///   <c>Depth</c> 는 시작·끝 토큰에서 그 요소의 깊이다(뿌리 1).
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

    /// <summary>다음 토큰으로 간다.</summary>
    function Next: TXmlToken;
    /// <summary>시작·끝 토큰의 지역 이름이 이것인가(ASCII 이름만).</summary>
    function NameIs(const ALocal: string): Boolean;
    /// <summary>시작·끝 토큰의 지역 이름.</summary>
    function LocalName: string;
    /// <summary>시작·끝 토큰의 접두어와 ':'(없으면 빈 글자).</summary>
    function Prefix: string;
    /// <summary>시작 토큰의 속성 값(지역 이름으로 찾는다). 없으면 False.</summary>
    function TryAttr(const ALocal: string; out AValue: string): Boolean;
    /// <summary>시작 토큰의 속성 값. 없으면 빈 글자.</summary>
    function Attr(const ALocal: string): string;
    /// <summary>시작 토큰의 속성 부분 원문(이스케이프된 그대로, 앞 공백 포함).</summary>
    function AttrSource: string;
    /// <summary>글자 토큰의 값(엔터티를 풀고 줄바꿈을 LF 로 맞춘 것).</summary>
    function Text: string;
    /// <summary>시작 토큰에서 불러, 짝이 되는 끝 토큰까지의 글자를 모두 이어 돌려준다. 끝 토큰에 멈춘다.</summary>
    function ElementText: string;
    /// <summary>시작 토큰에서 불러, 짝이 되는 끝 토큰까지 건너뛴다.</summary>
    procedure Skip;

    property Token: TXmlToken read FToken;
    /// <summary>현재 토큰의 첫 바이트 위치.</summary>
    property TokenStart: Integer read FTokStart;
    /// <summary>현재 토큰 바로 다음 바이트 위치.</summary>
    property TokenEnd: Integer read FTokEnd;
    property SelfClosing: Boolean read FSelfClosing;
    property Depth: Integer read FDepth;
    /// <summary>읽는 바이트(BOM·UTF-16 은 UTF-8 로 바꾼 뒤).</summary>
    property Data: TBytes read FData;
  end;

/// <summary>XML 글자의 엔터티를 푼다(&amp;lt; &amp;gt; &amp;amp; &amp;quot; &amp;apos; &amp;#n; &amp;#xh;).</summary>
function XmlUnescape(const AText: string): string;

/// <summary>글자 내용·속성 값에 쓸 수 있게 이스케이프한다.</summary>
/// <remarks>XML 1.0 이 받지 않는 제어 문자는 OOXML 의 _xHHHH_ 꼴로 바꾼다(엑셀이 쓰는 방식).</remarks>
function XmlEscape(const AText: string; AForAttr: Boolean = False): string;

/// <summary>OOXML 글자의 _xHHHH_ 꼴을 문자로 푼다.</summary>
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
  SCRegisterResStrings('Data.Excel.Xlsx.Xml', XmlResStrings);

finalization
  SCUnregisterResStrings(XmlResStrings);

end.
