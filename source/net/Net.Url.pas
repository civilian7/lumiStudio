unit Net.Url;

{ URLs: percent coding (RFC 3986), splitting, dot segments, query strings, and whether a relative path may be used as
  a file name. Bad input is answered with False, never with an exception. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Text;
{$ENDREGION}

type
  /// <summary>A split URL. Host keeps the brackets for an IPv6 literal; Target is a path and query always starting with '/'.</summary>
  TUrlParts = record
    Scheme: string;
    Host: string;
    Port: Word;
    Target: string;
    /// <summary>Whether the scheme is https or wss.</summary>
    function IsSecure: Boolean;
    /// <summary>Text for the Host header: the port is left out if it is the scheme's default.</summary>
    function HostHeader: string;
  end;

/// <summary>Keeps only unreserved characters (RFC 3986 2.3) and writes each UTF-8 byte of the rest as %XX.</summary>
function EncodeUrlText(const AText: string): string;
/// <summary>Decodes %XX. A wrong % stays literal, and parts that are not UTF-8 become U+FFFD.</summary>
function DecodeUrlText(const AText: string; APlusIsSpace: Boolean): string;
/// <summary>In an already built path and query, writes only unsendable characters (space, control, non-ASCII) as %XX.</summary>
function EncodeUrlTarget(const ATarget: string): string;

/// <summary>Default port of a scheme. 0 for an unknown scheme.</summary>
function DefaultPortOf(const AScheme: string): Word;
/// <summary>Splits a URL. http if there is no scheme. The fragment is discarded; userinfo makes it fail.</summary>
function TrySplitUrl(const AUrl: string; out AParts: TUrlParts): Boolean;

/// <summary>Removes dot segments and empty segments. Fails if it leaves the root or contains a backslash or NUL. Unchanged if it does not start with '/'.</summary>
function TryNormalizePath(const APath: string; var ANormal: string): Boolean;
/// <summary>Whether a relative path may be appended to a disk path. Gives the same answer on both OSes.</summary>
function IsSafeRelativeFilePath(const APath: string): Boolean;

/// <summary>Reads a query string (form body). Keeps order and duplicates.</summary>
function ParseQuery(const AText: string): TNameValues;
/// <summary>Encodes names and values into a query string. A space is %20.</summary>
function BuildQuery(const APairs: TNameValues): string;

implementation

type
  TByteSet = set of Byte;

const
  HexDigits: array[0..15] of Char = ('0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'A', 'B', 'C', 'D', 'E', 'F');

  UnreservedBytes: TByteSet = [Ord('A')..Ord('Z'), Ord('a')..Ord('z'), Ord('0')..Ord('9'), Ord('-'), Ord('_'),
    Ord('.'), Ord('~')];
  VisibleBytes: TByteSet = [$21..$7E];

{ percent coding }

function PercentEncode(const AText: string; const AKept: TByteSet): string;
var
  Encoded: array[0..3] of Byte;
begin
  Result := '';
  if AText = '' then
    Exit;

  { a UTF-16 unit is three bytes at most, so nine letters }
  SetLength(Result, Length(AText) * 9);
  var Used := 0;
  var Position := 1;
  while Position <= Length(AText) do
  begin
    var Count := PutUtf8(NextCodePoint(AText, Position), @Encoded[0]);
    for var I := 0 to Count - 1 do
      if Encoded[I] in AKept then
      begin
        Inc(Used);
        Result[Used] := Char(Encoded[I]);
      end
      else
      begin
        Result[Used + 1] := '%';
        Result[Used + 2] := HexDigits[Encoded[I] shr 4];
        Result[Used + 3] := HexDigits[Encoded[I] and 15];
        Inc(Used, 3);
      end;
  end;
  SetLength(Result, Used);
end;

function EncodeUrlText(const AText: string): string;
begin
  Result := PercentEncode(AText, UnreservedBytes);
end;

function EncodeUrlTarget(const ATarget: string): string;
begin
  Result := PercentEncode(ATarget, VisibleBytes);
end;

function HexValue(ALetter: Char): Integer;
begin
  case ALetter of
    '0'..'9': Result := Ord(ALetter) - Ord('0');
    'A'..'F': Result := Ord(ALetter) - Ord('A') + 10;
    'a'..'f': Result := Ord(ALetter) - Ord('a') + 10;
  else
    Result := -1;
  end;
end;

function DecodeUrlText(const AText: string; APlusIsSpace: Boolean): string;
var
  Reader: TUtf8Reader;
begin
  if (Pos('%', AText) = 0) and (not APlusIsSpace or (Pos('+', AText) = 0)) then
    Exit(AText);

  { what comes out is never longer: an escape is three letters and makes one at most }
  SetLength(Result, Length(AText));
  var Start := PChar(Pointer(Result));
  var Target := Start;
  Reader.Reset;
  var Position := 1;
  while Position <= Length(AText) do
  begin
    var Letter := AText[Position];
    if (Letter = '%') and (Position + 2 <= Length(AText)) then
    begin
      var First := HexValue(AText[Position + 1]);
      var Second := HexValue(AText[Position + 2]);
      if (First >= 0) and (Second >= 0) then
      begin
        Reader.Push(Byte(First * 16 + Second), Target);
        Inc(Position, 3);
        Continue;
      end;
    end;

    { a letter that was not escaped ends a sequence of bytes that was }
    Reader.Finish(Target);
    if (Letter = '+') and APlusIsSpace then
      Letter := ' ';
    Target^ := Letter;
    Inc(Target);
    Inc(Position);
  end;
  Reader.Finish(Target);
  SetLength(Result, Integer(Target - Start));
end;

{ splitting }

function TUrlParts.IsSecure: Boolean;
begin
  Result := (Scheme = 'https') or (Scheme = 'wss');
end;

function TUrlParts.HostHeader: string;
begin
  Result := Host;
  if Port <> DefaultPortOf(Scheme) then
    Result := Result + ':' + IntToStr(Port);
end;

function DefaultPortOf(const AScheme: string): Word;
begin
  if SameAsciiText(AScheme, 'http') or SameAsciiText(AScheme, 'ws') then
    Result := 80
  else if SameAsciiText(AScheme, 'https') or SameAsciiText(AScheme, 'wss') then
    Result := 443
  else
    Result := 0;
end;

function IsScheme(const AText: string): Boolean;
begin
  if AText = '' then
    Exit(False);

  for var I := 1 to Length(AText) do
    case AText[I] of
      'A'..'Z', 'a'..'z': ;
      '0'..'9', '+', '-', '.':
        if I = 1 then
          Exit(False);
    else
      Exit(False);
    end;
  Result := True;
end;

function TryParsePort(const AText: string; out APort: Word): Boolean;
begin
  APort := 0;
  var Value := 0;
  for var Digit in AText do
  begin
    if (Digit < '0') or (Digit > '9') then
      Exit(False);
    Value := Value * 10 + Ord(Digit) - Ord('0');
    if Value > 65535 then
      Exit(False);
  end;
  APort := Word(Value);
  Result := Value > 0;
end;

function TrySplitUrl(const AUrl: string; out AParts: TUrlParts): Boolean;
begin
  AParts := Default(TUrlParts);
  Result := False;

  var Rest := AUrl;
  var Hash := Pos('#', Rest);
  if Hash > 0 then
    SetLength(Rest, Hash - 1);

  { nothing invisible anywhere: a line end here would become one in the request }
  for var Letter in Rest do
    if (Letter < ' ') or (Letter = #127) then
      Exit;

  { what stands before "://" is a scheme only if it looks like one: in "h/p?u=http://x" it does not }
  var Scheme := 'http';
  var Mark := Pos('://', Rest);
  if (Mark > 0) and IsScheme(Copy(Rest, 1, Mark - 1)) then
  begin
    Scheme := AsciiLower(Copy(Rest, 1, Mark - 1));
    Rest := Copy(Rest, Mark + 3, MaxInt);
  end;

  var Stop := 1;
  while (Stop <= Length(Rest)) and (Rest[Stop] <> '/') and (Rest[Stop] <> '?') do
    Inc(Stop);
  var Authority := Copy(Rest, 1, Stop - 1);
  var Target := Copy(Rest, Stop, MaxInt);
  if (Target = '') or (Target[1] = '?') then
    Target := '/' + Target;

  { "@" would be a userinfo; a backslash is a slash to some readers and a letter to others }
  for var Letter in Authority do
    if (Letter = ' ') or (Letter = '@') or (Letter = '\') or (Letter = '"') or (Letter = '<') or (Letter = '>') then
      Exit;

  var HostEnd := Length(Authority);
  if (Authority <> '') and (Authority[1] = '[') then
  begin
    HostEnd := Pos(']', Authority);
    if HostEnd < 3 then
      Exit;
  end
  else if Pos(':', Authority) > 0 then
    HostEnd := Pos(':', Authority) - 1;
  if HostEnd = 0 then
    Exit;

  var Port := DefaultPortOf(Scheme);
  if HostEnd < Length(Authority) then
  begin
    if (Authority[HostEnd + 1] <> ':') or not TryParsePort(Copy(Authority, HostEnd + 2, MaxInt), Port) then
      Exit;
  end
  else if Port = 0 then
    Exit;

  AParts.Scheme := Scheme;
  AParts.Host := Copy(Authority, 1, HostEnd);
  AParts.Port := Port;
  AParts.Target := Target;
  Result := True;
end;

{ paths }

function TryNormalizePath(const APath: string; var ANormal: string): Boolean;
begin
  { var and a local, because the caller may pass the same variable for both: an out string is emptied before the call }
  var Normal := APath;
  ANormal := '';
  if (Normal = '') or (Normal[1] <> '/') then
  begin
    ANormal := Normal;
    Exit(True);
  end;

  for var Letter in Normal do
    if (Letter = '\') or (Letter = #0) then
      Exit(False);

  { written over itself: what is kept never gets ahead of what is read, and always ends with a slash in between }
  var Used := 1;
  var Position := 2;
  var Size := Length(Normal);
  while Position <= Size do
  begin
    var Stop := Position;
    while (Stop <= Size) and (Normal[Stop] <> '/') do
      Inc(Stop);
    var Count := Stop - Position;

    if (Count = 2) and (Normal[Position] = '.') and (Normal[Position + 1] = '.') then
    begin
      if Used = 1 then
        Exit(False);
      Dec(Used);
      while Normal[Used] <> '/' do
        Dec(Used);
    end
    else if (Count > 0) and not ((Count = 1) and (Normal[Position] = '.')) then
    begin
      for var I := 0 to Count - 1 do
        Normal[Used + 1 + I] := Normal[Position + I];
      Inc(Used, Count);
      if Stop <= Size then
      begin
        Inc(Used);
        Normal[Used] := '/';
      end;
    end;
    Position := Stop + 1;
  end;
  ANormal := Copy(Normal, 1, Used);
  Result := True;
end;

function IsDeviceName(const ASegment: string): Boolean;
begin
  { Windows looks at what is before the first dot, without the spaces at its end }
  var Base := ASegment;
  var Dot := Pos('.', Base);
  if Dot > 0 then
    SetLength(Base, Dot - 1);
  Base := TrimBlanks(Base);

  if (Length(Base) = 4) and (SameAsciiText(Copy(Base, 1, 3), 'COM') or SameAsciiText(Copy(Base, 1, 3), 'LPT')) then
    case Ord(Base[4]) of
      { the superscript digits one to three are the same devices }
      Ord('1')..Ord('9'), $B9, $B2, $B3: Exit(True);
    end;

  Result := SameAsciiText(Base, 'CON') or SameAsciiText(Base, 'PRN') or SameAsciiText(Base, 'AUX')
    or SameAsciiText(Base, 'NUL') or SameAsciiText(Base, 'CONIN$') or SameAsciiText(Base, 'CONOUT$');
end;

function IsSafeSegment(const ASegment: string): Boolean;
begin
  Result := False;
  { this covers "." and ".." too }
  var Last := ASegment[Length(ASegment)];
  if (Last = '.') or (Last = ' ') then
    Exit;

  for var I := 1 to Length(ASegment) do
    case ASegment[I] of
      #0..#31, ':', '*', '?', '"', '<', '>', '|', '\':
        Exit;
      '~':
        if (I < Length(ASegment)) and (ASegment[I + 1] >= '0') and (ASegment[I + 1] <= '9') then
          Exit;
    end;
  Result := not IsDeviceName(ASegment);
end;

function IsSafeRelativeFilePath(const APath: string): Boolean;
begin
  { an empty path names no file, and one that begins with a slash is not relative }
  if (APath = '') or (APath[1] = '/') then
    Exit(False);

  for var Segment in APath.Split(['/']) do
    if (Segment <> '') and not IsSafeSegment(Segment) then
      Exit(False);
  Result := True;
end;

{ query strings }

function ParseQuery(const AText: string): TNameValues;
var
  Pairs: TArray<TNameValue>;
begin
  Pairs := nil;
  var Room := 1;
  for var Letter in AText do
    if Letter = '&' then
      Inc(Room);
  SetLength(Pairs, Room);

  var Used := 0;
  var Position := 1;
  while Position <= Length(AText) do
  begin
    var Stop := Position;
    var Equal := 0;
    while (Stop <= Length(AText)) and (AText[Stop] <> '&') do
    begin
      if (Equal = 0) and (AText[Stop] = '=') then
        Equal := Stop;
      Inc(Stop);
    end;

    if Stop > Position then
    begin
      if Equal = 0 then
        Equal := Stop;
      Pairs[Used].Name := DecodeUrlText(Copy(AText, Position, Equal - Position), True);
      Pairs[Used].Value := DecodeUrlText(Copy(AText, Equal + 1, Stop - Equal - 1), True);
      Inc(Used);
    end;
    Position := Stop + 1;
  end;
  SetLength(Pairs, Used);
  Result := TNameValues.Wrap(Pairs);
end;

function BuildQuery(const APairs: TNameValues): string;
begin
  Result := '';
  for var I := 0 to APairs.Count - 1 do
  begin
    var Pair := APairs.Items[I];
    if I > 0 then
      Result := Result + '&';
    Result := Result + EncodeUrlText(Pair.Name) + '=' + EncodeUrlText(Pair.Value);
  end;
end;

end.
