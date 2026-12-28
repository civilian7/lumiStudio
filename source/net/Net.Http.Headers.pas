unit Net.Http.Headers;

{ HTTP header fields as a value, and the small grammars inside their values: a length, a chunk size line, parameters,
  token lists. The strict checks of a whole message are in Net.Http.Wire. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Text;
{$ENDREGION}

type
  /// <summary>헤더 목록: 순서와 중복을 지키고 이름의 대소문자를 무시하는 값 타입.</summary>
  THttpHeaders = TNameValues;

/// <summary>헤더 블록 글을 관대하게 읽는다: 콜론 없는 줄은 버리고, 접힌 줄은 공백 하나로 잇는다.</summary>
function ParseHeaderBlock(const AText: string): THttpHeaders;
/// <summary>헤더 블록 글을 만든다(끝의 빈 줄 포함). 이름과 값의 CR, LF, NUL 은 뺀다.</summary>
function BuildHeaderBlock(const AHeaders: THttpHeaders): string;
/// <summary>CR, LF, NUL 을 뺀다.</summary>
function StripLineBreaks(const AText: string): string;

/// <summary>Content-Length 값: 십진 숫자만, 63비트까지.</summary>
function TryParseContentLength(const AText: string; out ALength: Int64): Boolean;
/// <summary>chunk 크기 줄(CRLF 를 뺀 것): 16진수, 공백, 버리는 확장. 2,147,483,647 까지.</summary>
function TryParseChunkSize(ALine: PByte; ACount: Integer; out ASize: Integer): Boolean; overload;
function TryParseChunkSize(const ALine: string; out ASize: Integer): Boolean; overload;

type
  /// <summary>따옴표 속 역슬래시를 읽는 법. bsEscapes: 다음 글자를 그대로(RFC 9110). bsQuoteOnly: 따옴표와 역슬래시
  ///   앞에서만 — 폼의 파일 이름에는 Windows 경로가 온다.</summary>
  TBackslashRule = (bsEscapes, bsQuoteOnly);

/// <summary>값의 첫 세미콜론 앞(예: Content-Type 의 미디어 타입), 앞뒤 공백 없이.</summary>
function HeaderMainValue(const AValue: string): string;
/// <summary>값의 세미콜론 뒤 매개변수 하나를 찾는다. 이름은 대소문자를 무시하고, 닫히지 않은 따옴표는 없는 것으로 친다.</summary>
function TryGetParameter(const AValue, AName: string; out AParameter: string;
  ABackslash: TBackslashRule = bsEscapes): Boolean;
/// <summary>쉼표로 나눈 토큰 목록에 토큰이 있는가(Connection, Upgrade).</summary>
function HasListToken(const AValue, AToken: string): Boolean;
/// <summary>RFC 8187 의 확장 값(charset'lang'%XX)을 푼다. UTF-8 과 ISO-8859-1 만 안다. 깨진 이스케이프, 이스케이프해야 하는데
///   하지 않은 글자, UTF-8 이 아닌 바이트가 있으면 거짓이다: 그 값은 없는 것으로 친다.</summary>
function TryDecodeExtendedValue(const AText: string; out AValue: string): Boolean;

implementation

{$REGION 'uses'}
uses
  Net.Url;
{$ENDREGION}

function ParseHeaderBlock(const AText: string): THttpHeaders;
var
  Fields: TArray<TNameValue>;
begin
  Fields := nil;
  var Room := 1;
  for var Letter in AText do
    if (Letter = #13) or (Letter = #10) then
      Inc(Room);
  SetLength(Fields, Room);

  var Used := 0;
  { a line that continues a dropped line is dropped with it }
  var Joinable := False;
  var Position := 1;
  while Position <= Length(AText) do
  begin
    var Stop := Position;
    while (Stop <= Length(AText)) and (AText[Stop] <> #13) and (AText[Stop] <> #10) do
      Inc(Stop);

    if Stop > Position then
      if (AText[Position] = ' ') or (AText[Position] = #9) then
      begin
        if Joinable then
          Fields[Used - 1].Value := TrimBlanks(Fields[Used - 1].Value + ' '
            + TrimBlanks(Copy(AText, Position, Stop - Position)));
      end
      else
      begin
        var Colon := Position;
        while (Colon < Stop) and (AText[Colon] <> ':') do
          Inc(Colon);
        Joinable := Colon < Stop;
        if Joinable then
        begin
          Fields[Used].Name := TrimBlanks(Copy(AText, Position, Colon - Position));
          Fields[Used].Value := TrimBlanks(Copy(AText, Colon + 1, Stop - Colon - 1));
          Inc(Used);
        end;
      end;
    Position := Stop + 1;
  end;
  SetLength(Fields, Used);
  Result := THttpHeaders.Wrap(Fields);
end;

function StripLineBreaks(const AText: string): string;
begin
  if IsLineSafe(AText) then
    Exit(AText);

  Result := AText;
  var Used := 0;
  for var I := 1 to Length(AText) do
    if (AText[I] <> #13) and (AText[I] <> #10) and (AText[I] <> #0) then
    begin
      Inc(Used);
      Result[Used] := AText[I];
    end;
  SetLength(Result, Used);
end;

function BuildHeaderBlock(const AHeaders: THttpHeaders): string;
begin
  Result := '';
  for var I := 0 to AHeaders.Count - 1 do
  begin
    var Field := AHeaders.Items[I];
    Result := Result + StripLineBreaks(Field.Name) + ': ' + StripLineBreaks(Field.Value) + #13#10;
  end;
  Result := Result + #13#10;
end;

function TryParseContentLength(const AText: string; out ALength: Int64): Boolean;
begin
  ALength := 0;
  if AText = '' then
    Exit(False);

  var Value: Int64 := 0;
  for var Letter in AText do
  begin
    if (Letter < '0') or (Letter > '9') then
      Exit(False);
    var Digit := Ord(Letter) - Ord('0');
    { asked before it is multiplied: afterwards the overflow would be gone }
    if Value > (High(Int64) - Digit) div 10 then
      Exit(False);
    Value := Value * 10 + Digit;
  end;
  ALength := Value;
  Result := True;
end;

function TryParseChunkSize(ALine: PByte; ACount: Integer; out ASize: Integer): Boolean;
begin
  ASize := 0;
  Result := False;
  var Value: Int64 := 0;
  var Position := 0;
  while Position < ACount do
  begin
    var Digit: Integer;
    case ALine[Position] of
      Ord('0')..Ord('9'): Digit := ALine[Position] - Ord('0');
      Ord('A')..Ord('F'): Digit := ALine[Position] - Ord('A') + 10;
      Ord('a')..Ord('f'): Digit := ALine[Position] - Ord('a') + 10;
    else
      Break;
    end;
    Value := Value * 16 + Digit;
    if Value > High(Integer) then
      Exit;
    Inc(Position);
  end;
  if Position = 0 then
    Exit;

  while (Position < ACount) and ((ALine[Position] = 32) or (ALine[Position] = 9)) do
    Inc(Position);
  if (Position < ACount) and (ALine[Position] <> Ord(';')) then
    Exit;
  while Position < ACount do
  begin
    if ((ALine[Position] < 32) and (ALine[Position] <> 9)) or (ALine[Position] = 127) then
      Exit;
    Inc(Position);
  end;
  ASize := Integer(Value);
  Result := True;
end;

function TryParseChunkSize(const ALine: string; out ASize: Integer): Boolean;
begin
  var Encoded := TextToUtf8(ALine);
  Result := TryParseChunkSize(PByte(Pointer(Encoded)), Length(Encoded), ASize);
end;

function HeaderMainValue(const AValue: string): string;
begin
  var Mark := Pos(';', AValue);
  if Mark = 0 then
    Result := TrimBlanks(AValue)
  else
    Result := TrimBlanks(Copy(AValue, 1, Mark - 1));
end;

{ APosition is on the opening quote; afterwards it is behind the closing one }
function TryReadQuoted(const AText: string; var APosition: Integer; ABackslash: TBackslashRule;
  out AContent: string): Boolean;
begin
  SetLength(AContent, Length(AText) - APosition);
  var Used := 0;
  Inc(APosition);
  while APosition <= Length(AText) do
  begin
    var Letter := AText[APosition];
    if Letter = '"' then
    begin
      Inc(APosition);
      SetLength(AContent, Used);
      Exit(True);
    end;

    if (Letter = '\') and (APosition < Length(AText)) then
    begin
      var Following := AText[APosition + 1];
      if (ABackslash = bsEscapes) or (Following = '"') or (Following = '\') then
      begin
        Letter := Following;
        Inc(APosition);
      end;
    end;
    Inc(Used);
    AContent[Used] := Letter;
    Inc(APosition);
  end;
  AContent := '';
  Result := False;
end;

function TryGetParameter(const AValue, AName: string; out AParameter: string; ABackslash: TBackslashRule): Boolean;
begin
  AParameter := '';
  Result := False;
  var Position: Integer := Pos(';', AValue);
  while (Position > 0) and (Position <= Length(AValue)) do
  begin
    { on a semicolon here }
    Inc(Position);
    var Start := Position;
    while (Position <= Length(AValue)) and (AValue[Position] <> '=') and (AValue[Position] <> ';') do
      Inc(Position);
    var Name := TrimBlanks(Copy(AValue, Start, Position - Start));

    var Content := '';
    if (Position <= Length(AValue)) and (AValue[Position] = '=') then
    begin
      Inc(Position);
      while (Position <= Length(AValue)) and ((AValue[Position] = ' ') or (AValue[Position] = #9)) do
        Inc(Position);
      if (Position <= Length(AValue)) and (AValue[Position] = '"') then
      begin
        if not TryReadQuoted(AValue, Position, ABackslash, Content) then
          Exit;
        while (Position <= Length(AValue)) and (AValue[Position] <> ';') do
          Inc(Position);
      end
      else
      begin
        Start := Position;
        while (Position <= Length(AValue)) and (AValue[Position] <> ';') do
          Inc(Position);
        Content := TrimBlanks(Copy(AValue, Start, Position - Start));
      end;
      if SameAsciiText(Name, AName) then
      begin
        AParameter := Content;
        Exit(True);
      end;
    end;
  end;
end;

function HasListToken(const AValue, AToken: string): Boolean;
begin
  var Position := 1;
  while Position <= Length(AValue) do
  begin
    var Stop := Position;
    while (Stop <= Length(AValue)) and (AValue[Stop] <> ',') do
      Inc(Stop);
    var First := Position;
    var Last := Stop - 1;
    while (First <= Last) and ((AValue[First] = ' ') or (AValue[First] = #9)) do
      Inc(First);
    while (Last >= First) and ((AValue[Last] = ' ') or (AValue[Last] = #9)) do
      Dec(Last);
    { copied only when the length is right, which is nearly never without a match }
    if (Last - First + 1 = Length(AToken)) and SameAsciiText(Copy(AValue, First, Last - First + 1), AToken) then
      Exit(True);
    Position := Stop + 1;
  end;
  Result := False;
end;

function HexDigit(ALetter: Char): Integer;
begin
  case ALetter of
    '0'..'9': Result := Ord(ALetter) - Ord('0');
    'a'..'f': Result := Ord(ALetter) - Ord('a') + 10;
    'A'..'F': Result := Ord(ALetter) - Ord('A') + 10;
  else
    Result := -1;
  end;
end;

function TryDecodeExtendedValue(const AText: string; out AValue: string): Boolean;
begin
  AValue := '';
  Result := False;
  var First := Pos('''', AText);
  if First = 0 then
    Exit;
  var Rest := Copy(AText, First + 1, MaxInt);
  var Second := Pos('''', Rest);
  if Second = 0 then
    Exit;

  var Charset := Copy(AText, 1, First - 1);
  var IsUtf8 := SameAsciiText(Charset, 'UTF-8');
  if not IsUtf8 and not SameAsciiText(Charset, 'ISO-8859-1') then
    Exit;

  var Coded := Copy(Rest, Second + 1, MaxInt);
  var Bytes: TBytes;
  SetLength(Bytes, Length(Coded));
  var Used := 0;
  var Position := 1;
  while Position <= Length(Coded) do
  begin
    var Letter := Coded[Position];
    if Letter = '%' then
    begin
      if Position + 2 > Length(Coded) then
        Exit;
      var High := HexDigit(Coded[Position + 1]);
      var Low := HexDigit(Coded[Position + 2]);
      if (High < 0) or (Low < 0) then
        Exit;
      Bytes[Used] := High * 16 + Low;
      Inc(Position, 3);
    end
    else
    begin
      { attr-char: a token without the three that have a meaning here }
      if (Letter > '~') or not IsTokenByte(Ord(Letter)) or (Letter = '*') or (Letter = '''') then
        Exit;
      Bytes[Used] := Ord(Letter);
      Inc(Position);
    end;
    Inc(Used);
  end;
  SetLength(Bytes, Used);

  if IsUtf8 then
  begin
    var Decoded := Utf8ToText(PByte(Pointer(Bytes)), Used);
    { what was not UTF-8 has become U+FFFD and does not come back as it was }
    var Again := TextToUtf8(Decoded);
    if (Length(Again) <> Used) or ((Used > 0) and not CompareMem(@Again[0], @Bytes[0], Used)) then
      Exit;
    AValue := Decoded;
  end
  else
    AValue := Latin1ToText(PByte(Pointer(Bytes)), Used);
  Result := True;
end;

end.
