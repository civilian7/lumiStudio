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
  /// <summary>Header list: a value type that keeps order and duplicates and ignores the case of names.</summary>
  THttpHeaders = TNameValues;

/// <summary>Reads header block text leniently: lines without a colon are dropped, and folded lines are joined with one
/// space.</summary>
function ParseHeaderBlock(const AText: string): THttpHeaders;
/// <summary>Builds header block text (including the trailing blank line). CR, LF and NUL are removed from names and
/// values.</summary>
function BuildHeaderBlock(const AHeaders: THttpHeaders): string;
/// <summary>Removes CR, LF and NUL.</summary>
function StripLineBreaks(const AText: string): string;

/// <summary>Content-Length value: decimal digits only, up to 63 bits.</summary>
function TryParseContentLength(const AText: string; out ALength: Int64): Boolean;
/// <summary>Chunk size line (without CRLF): hexadecimal, white space, an extension that is discarded. Up to
/// 2,147,483,647.</summary>
function TryParseChunkSize(ALine: PByte; ACount: Integer; out ASize: Integer): Boolean; overload;
function TryParseChunkSize(const ALine: string; out ASize: Integer): Boolean; overload;

type
  /// <summary>How to read a backslash inside quotes. bsEscapes: take the next character as is (RFC 9110). bsQuoteOnly:
  /// only before a quote or backslash, because file names of forms carry Windows paths.</summary>
  TBackslashRule = (bsEscapes, bsQuoteOnly);

/// <summary>The part of a value before the first semicolon (e.g. the media type of Content-Type), without surrounding
/// spaces.</summary>
function HeaderMainValue(const AValue: string): string;
/// <summary>Finds one parameter after a semicolon of a value. The name is case-insensitive, and an unclosed quote is
/// treated as absent.</summary>
function TryGetParameter(const AValue, AName: string; out AParameter: string;
  ABackslash: TBackslashRule = bsEscapes): Boolean;
/// <summary>Whether the token is in a comma-separated token list (Connection, Upgrade).</summary>
function HasListToken(const AValue, AToken: string): Boolean;
/// <summary>Decodes an RFC 8187 extended value (charset'lang'%XX). Only UTF-8 and ISO-8859-1 are known. False for a
/// broken escape, a character that should have been escaped but was not, or bytes that are not UTF-8: the value is
/// treated as absent.</summary>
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
