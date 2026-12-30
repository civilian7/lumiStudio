unit Net.Text;

{ Text every network unit shares: byte/character conversion, an ordered list of name/value pairs, HTTP dates, media
  types, status phrases, HTML escaping. No state, no clock: a function that needs "now" is given it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>A name and value pair.</summary>
  TNameValue = record
    Name: string;
    Value: string;
  end;

  /// <summary>A name/value list that keeps order and duplicates. Names are kept as received, and lookup ignores ASCII case.
  ///   It is a value type: changing a copy does not change the original. An uninitialized variable is an empty list.</summary>
  TNameValues = record
  strict private
    { the only field on purpose: a counter beside it would be garbage in an uninitialised local variable }
    FItems: TArray<TNameValue>;
    function GetItem(APosition: Integer): TNameValue;
    function GetValue(const AName: string): string;
    procedure SetValue(const AName, AValue: string);
    procedure Unshare;
  public
    /// <summary>Takes the array itself as the list. Do not change the array after giving it.</summary>
    class function Wrap(const AItems: TArray<TNameValue>): TNameValues; static;
    function Count: Integer; inline;
    /// <summary>Appends to the end. Kept even if the same name exists.</summary>
    procedure Add(const AName, AValue: string);
    /// <summary>Removes all entries with the name. True if anything was removed.</summary>
    function Remove(const AName: string): Boolean;
    procedure Clear;
    /// <summary>First index from AFrom with the same name. -1 if none.</summary>
    function Find(const AName: string; AFrom: Integer = 0): Integer;
    function Has(const AName: string): Boolean;
    function CountOf(const AName: string): Integer;
    /// <summary>All values with the same name (in order).</summary>
    function ValuesOf(const AName: string): TArray<string>;
    function ToArray: TArray<TNameValue>;
    property Items[APosition: Integer]: TNameValue read GetItem;
    /// <summary>Read: the value of the first entry, empty text if none. Write: replaces the first entry and removes the other same names (adds if none).</summary>
    property Values[const AName: string]: string read GetValue write SetValue; default;
  end;

const
  /// <summary>Token characters (tchar) of RFC 9110 5.6.2.</summary>
  TokenBytes = [Ord('!'), Ord('#')..Ord(''''), Ord('*'), Ord('+'), Ord('-'), Ord('.'), Ord('0')..Ord('9'),
    Ord('A')..Ord('Z'), Ord('^')..Ord('z'), Ord('|'), Ord('~')];

/// <summary>Comparison ignoring only the case of ASCII letters. Independent of locale.</summary>
function SameAsciiText(const ALeft, ARight: string): Boolean;
/// <summary>Lower-cases only ASCII upper-case letters.</summary>
function AsciiLower(const AText: string): string;
/// <summary>Trims only leading and trailing spaces and tabs (OWS of RFC 9110).</summary>
function TrimBlanks(const AText: string): string;
/// <summary>Whether it is a token character of RFC 9110 5.6.2.</summary>
function IsTokenByte(AValue: Byte): Boolean; inline;
/// <summary>Whether it is non-empty text of token characters only (method and header names).</summary>
function IsToken(const AText: string): Boolean;
/// <summary>Whether there is no CR, LF or NUL at all.</summary>
function IsLineSafe(const AText: string): Boolean;

/// <summary>One byte to one character (Latin-1).</summary>
function Latin1ToText(AData: PByte; ACount: Integer): string;
/// <summary>UTF-8 to text. One U+FFFD per invalid part (counted as in WHATWG Encoding).</summary>
function Utf8ToText(AData: PByte; ACount: Integer): string;
/// <summary>Text to UTF-8. An unpaired surrogate is U+FFFD.</summary>
function TextToUtf8(const AText: string): TBytes;
/// <summary>Reads the code point at APosition and moves to the next position. An unpaired surrogate is U+FFFD.</summary>
function NextCodePoint(const AText: string; var APosition: Integer): Cardinal;
/// <summary>Writes a code point as UTF-8. ATarget needs room for 4 bytes. Returns the number of bytes written.</summary>
function PutUtf8(ACode: Cardinal; ATarget: PByte): Integer;

type
  /// <summary>State for turning UTF-8 received one byte at a time into characters. Start with Reset.</summary>
  TUtf8Reader = record
  strict private
    FCode: Cardinal;
    FNeeded: Integer;
    FLower: Byte;
    FUpper: Byte;
  public
    procedure Reset;
    /// <summary>Puts in one byte and writes the resulting characters to ATarget (at most two). Advances the position.</summary>
    procedure Push(AValue: Byte; var ATarget: PChar);
    /// <summary>If a broken sequence remains, writes U+FFFD.</summary>
    procedure Finish(var ATarget: PChar);
  end;

/// <summary>Writes a UTC time as IMF-fixdate (RFC 9110 5.6.7). Always 29 characters.</summary>
function HttpDateText(const AUtc: TDateTime): string;
/// <summary>Reads the three forms of HTTP date. A two-digit year more than 50 years ahead of ANowUtc is taken as the past century.</summary>
function TryParseHttpDate(const AText: string; const ANowUtc: TDateTime; out AUtc: TDateTime): Boolean;

/// <summary>Finds the media type by the last extension of a file name. application/octet-stream if unknown.</summary>
function MediaTypeOfFile(const AFileName: string): string;
/// <summary>Standard phrase of a status code. The number for an unknown code.</summary>
function StatusPhrase(ACode: Integer): string;

/// <summary>Replaces ampersand, the two angle brackets and the double quote with HTML named references.</summary>
function EscapeHtml(const AText: string): string;
/// <summary>Reverses the four that EscapeHtml replaced.</summary>
function UnescapeHtml(const AText: string): string;

implementation

const
  ReplacementChar = #$FFFD;

{ TNameValues }

class function TNameValues.Wrap(const AItems: TArray<TNameValue>): TNameValues;
begin
  Result.FItems := AItems;
end;

{ Dynamic arrays are shared by assignment and writing an element does not copy; setting the length does. }
procedure TNameValues.Unshare;
begin
  SetLength(FItems, Length(FItems));
end;

function TNameValues.Count: Integer;
begin
  Result := Length(FItems);
end;

function TNameValues.GetItem(APosition: Integer): TNameValue;
begin
  if (APosition < 0) or (APosition >= Length(FItems)) then
    raise ERangeError.CreateFmt('no item %d in a list of %d', [APosition, Length(FItems)]);
  Result := FItems[APosition];
end;

procedure TNameValues.Add(const AName, AValue: string);
var
  Item: TNameValue;
begin
  { copied first: the arguments may be strings of the array that is about to move }
  Item.Name := AName;
  Item.Value := AValue;
  SetLength(FItems, Length(FItems) + 1);
  FItems[High(FItems)] := Item;
end;

function TNameValues.Remove(const AName: string): Boolean;
begin
  var Kept := Find(AName);
  Result := Kept >= 0;
  if not Result then
    Exit;

  var Wanted := AName;
  Unshare;
  for var I := Kept to High(FItems) do
    if not SameAsciiText(FItems[I].Name, Wanted) then
    begin
      FItems[Kept] := FItems[I];
      Inc(Kept);
    end;
  SetLength(FItems, Kept);
end;

procedure TNameValues.Clear;
begin
  FItems := nil;
end;

function TNameValues.Find(const AName: string; AFrom: Integer): Integer;
begin
  for var I := AFrom to High(FItems) do
    if SameAsciiText(FItems[I].Name, AName) then
      Exit(I);
  Result := -1;
end;

function TNameValues.Has(const AName: string): Boolean;
begin
  Result := Find(AName) >= 0;
end;

function TNameValues.CountOf(const AName: string): Integer;
begin
  Result := 0;
  for var I := 0 to High(FItems) do
    if SameAsciiText(FItems[I].Name, AName) then
      Inc(Result);
end;

function TNameValues.ValuesOf(const AName: string): TArray<string>;
begin
  Result := nil;
  SetLength(Result, CountOf(AName));
  var Used := 0;
  for var I := 0 to High(FItems) do
    if SameAsciiText(FItems[I].Name, AName) then
    begin
      Result[Used] := FItems[I].Value;
      Inc(Used);
    end;
end;

function TNameValues.ToArray: TArray<TNameValue>;
begin
  Result := Copy(FItems, 0, Length(FItems));
end;

function TNameValues.GetValue(const AName: string): string;
begin
  var Position := Find(AName);
  if Position >= 0 then
    Result := FItems[Position].Value
  else
    Result := '';
end;

procedure TNameValues.SetValue(const AName, AValue: string);
begin
  var First := Find(AName);
  if First < 0 then
  begin
    Add(AName, AValue);
    Exit;
  end;

  var Wanted := AName;
  var Given := AValue;
  Unshare;
  FItems[First].Value := Given;
  var Kept := First + 1;
  for var I := First + 1 to High(FItems) do
    if not SameAsciiText(FItems[I].Name, Wanted) then
    begin
      FItems[Kept] := FItems[I];
      Inc(Kept);
    end;
  SetLength(FItems, Kept);
end;

{ characters }

function SameAsciiText(const ALeft, ARight: string): Boolean;
begin
  if Length(ALeft) <> Length(ARight) then
    Exit(False);

  for var I := 1 to Length(ALeft) do
  begin
    var Left := Ord(ALeft[I]);
    var Right := Ord(ARight[I]);
    if Left = Right then
      Continue;
    { the two cases of a letter differ in one bit }
    if ((Left xor Right) <> $20) or ((Left or $20) < Ord('a')) or ((Left or $20) > Ord('z')) then
      Exit(False);
  end;
  Result := True;
end;

function AsciiLower(const AText: string): string;
begin
  Result := AText;
  for var I := 1 to Length(AText) do
    if (AText[I] >= 'A') and (AText[I] <= 'Z') then
      Result[I] := Char(Ord(AText[I]) or $20);
end;

function TrimBlanks(const AText: string): string;
begin
  var First := 1;
  var Last := Length(AText);
  while (First <= Last) and ((AText[First] = ' ') or (AText[First] = #9)) do
    Inc(First);
  while (Last >= First) and ((AText[Last] = ' ') or (AText[Last] = #9)) do
    Dec(Last);
  Result := Copy(AText, First, Last - First + 1);
end;

function IsTokenByte(AValue: Byte): Boolean;
begin
  Result := AValue in TokenBytes;
end;

function IsToken(const AText: string): Boolean;
begin
  for var Letter in AText do
    if (Ord(Letter) > 127) or not IsTokenByte(Byte(Ord(Letter))) then
      Exit(False);
  Result := AText <> '';
end;

function IsLineSafe(const AText: string): Boolean;
begin
  for var Letter in AText do
    if (Letter = #13) or (Letter = #10) or (Letter = #0) then
      Exit(False);
  Result := True;
end;

function Latin1ToText(AData: PByte; ACount: Integer): string;
begin
  Result := '';
  if ACount <= 0 then
    Exit;

  SetLength(Result, ACount);
  var Target := PWord(Pointer(Result));
  var Done := 0;
  { four at a time: a zero is put before each byte by shifting halves apart }
  while Done + 4 <= ACount do
  begin
    var Four: UInt64 := PCardinal(AData + Done)^;
    Four := (Four or (Four shl 16)) and UInt64($0000FFFF0000FFFF);
    PUInt64(Target + Done)^ := (Four or (Four shl 8)) and UInt64($00FF00FF00FF00FF);
    Inc(Done, 4);
  end;
  while Done < ACount do
  begin
    Target[Done] := AData[Done];
    Inc(Done);
  end;
end;

{ UTF-8 }

procedure TUtf8Reader.Reset;
begin
  FCode := 0;
  FNeeded := 0;
  FLower := $80;
  FUpper := $BF;
end;

procedure TUtf8Reader.Push(AValue: Byte; var ATarget: PChar);
begin
  if FNeeded > 0 then
  begin
    if (AValue >= FLower) and (AValue <= FUpper) then
    begin
      FCode := (FCode shl 6) or (AValue and $3F);
      FLower := $80;
      FUpper := $BF;
      Dec(FNeeded);
      if FNeeded > 0 then
        Exit;

      if FCode < $10000 then
      begin
        ATarget^ := Char(FCode);
        Inc(ATarget);
      end
      else
      begin
        ATarget[0] := Char($D800 + ((FCode - $10000) shr 10));
        ATarget[1] := Char($DC00 + ((FCode - $10000) and $3FF));
        Inc(ATarget, 2);
      end;
      Exit;
    end;

    { the sequence was cut: it is one bad part, and this byte is read afresh }
    Finish(ATarget);
  end;

  case AValue of
    $00..$7F:
      begin
        ATarget^ := Char(AValue);
        Inc(ATarget);
      end;
    $C2..$DF:
      begin
        FCode := AValue and $1F;
        FNeeded := 1;
      end;
    $E0..$EF:
      begin
        FCode := AValue and $0F;
        FNeeded := 2;
        { no overlong forms, no surrogates }
        if AValue = $E0 then
          FLower := $A0
        else if AValue = $ED then
          FUpper := $9F;
      end;
    $F0..$F4:
      begin
        FCode := AValue and $07;
        FNeeded := 3;
        { no overlong forms, nothing above U+10FFFF }
        if AValue = $F0 then
          FLower := $90
        else if AValue = $F4 then
          FUpper := $8F;
      end;
  else
    ATarget^ := ReplacementChar;
    Inc(ATarget);
  end;
end;

procedure TUtf8Reader.Finish(var ATarget: PChar);
begin
  if FNeeded > 0 then
  begin
    ATarget^ := ReplacementChar;
    Inc(ATarget);
  end;
  Reset;
end;

function Utf8ToText(AData: PByte; ACount: Integer): string;
var
  Reader: TUtf8Reader;
begin
  Result := '';
  if ACount <= 0 then
    Exit;

  { N bytes never make more than N UTF-16 units, a cut end included }
  SetLength(Result, ACount);
  var Start := PChar(Pointer(Result));
  var Target := Start;
  Reader.Reset;
  for var I := 0 to ACount - 1 do
    Reader.Push(AData[I], Target);
  Reader.Finish(Target);
  SetLength(Result, Integer(Target - Start));
end;

function NextCodePoint(const AText: string; var APosition: Integer): Cardinal;
begin
  Result := Ord(AText[APosition]);
  Inc(APosition);
  if (Result < $D800) or (Result > $DFFF) then
    Exit;

  if (Result <= $DBFF) and (APosition <= Length(AText)) then
  begin
    var Second := Cardinal(Ord(AText[APosition]));
    if (Second >= $DC00) and (Second <= $DFFF) then
    begin
      Inc(APosition);
      Exit($10000 + ((Result - $D800) shl 10) + (Second - $DC00));
    end;
  end;
  Result := $FFFD;
end;

function PutUtf8(ACode: Cardinal; ATarget: PByte): Integer;
begin
  if ACode < $80 then
  begin
    ATarget[0] := Byte(ACode);
    Exit(1);
  end;
  if ACode < $800 then
  begin
    ATarget[0] := Byte($C0 or (ACode shr 6));
    ATarget[1] := Byte($80 or (ACode and $3F));
    Exit(2);
  end;
  if ACode < $10000 then
  begin
    ATarget[0] := Byte($E0 or (ACode shr 12));
    ATarget[1] := Byte($80 or ((ACode shr 6) and $3F));
    ATarget[2] := Byte($80 or (ACode and $3F));
    Exit(3);
  end;
  ATarget[0] := Byte($F0 or (ACode shr 18));
  ATarget[1] := Byte($80 or ((ACode shr 12) and $3F));
  ATarget[2] := Byte($80 or ((ACode shr 6) and $3F));
  ATarget[3] := Byte($80 or (ACode and $3F));
  Result := 4;
end;

function TextToUtf8(const AText: string): TBytes;
begin
  Result := nil;
  if AText = '' then
    Exit;

  { three bytes a unit is the most (a pair of units is four) }
  SetLength(Result, Length(AText) * 3);
  var Used := 0;
  var Position := 1;
  while Position <= Length(AText) do
    Inc(Used, PutUtf8(NextCodePoint(AText, Position), @Result[Used]));
  SetLength(Result, Used);
end;

{ dates }

const
  DayNames: array[1..7] of string = ('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat');
  LongDayNames: array[1..7] of string = ('Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday');
  MonthNames: array[1..12] of string = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov',
    'Dec');
  MillisecondsPerDay = Int64(86400000);

function Padded(AValue, AWidth: Integer): string;
begin
  Result := IntToStr(AValue);
  while Length(Result) < AWidth do
    Result := '0' + Result;
end;

function HttpDateText(const AUtc: TDateTime): string;
var
  Year, Month, Day: Word;
begin
  { whole milliseconds first: the fraction of a day is not exact, and rounding must be able to reach the next day }
  var Total := Round(AUtc * MillisecondsPerDay);
  if Total < 0 then
    Total := 0;
  var Whole := Integer(Total div MillisecondsPerDay);
  var Seconds := Integer((Total mod MillisecondsPerDay) div 1000);

  DecodeDate(Whole, Year, Month, Day);
  Result := DayNames[DayOfWeek(Whole)] + ', ' + Padded(Day, 2) + ' ' + MonthNames[Month] + ' ' + Padded(Year, 4) + ' '
    + Padded(Seconds div 3600, 2) + ':' + Padded((Seconds div 60) mod 60, 2) + ':' + Padded(Seconds mod 60, 2) + ' GMT';
end;

type
  { walks a date from left to right; every step says whether it found what it looked for }
  TDateScanner = record
    Text: string;
    Position: Integer;
    function Skip(ALetter: Char): Boolean;
    function SkipBlanks: Boolean;
    function Number(AMinDigits, AMaxDigits: Integer; out AValue, ADigits: Integer): Boolean;
    function Letters: string;
    function TimeOfDay(out ATime: TDateTime): Boolean;
  end;

function TDateScanner.Skip(ALetter: Char): Boolean;
begin
  Result := (Position <= Length(Text)) and (Text[Position] = ALetter);
  if Result then
    Inc(Position);
end;

function TDateScanner.SkipBlanks: Boolean;
begin
  Result := False;
  while Skip(' ') do
    Result := True;
end;

function TDateScanner.Number(AMinDigits, AMaxDigits: Integer; out AValue, ADigits: Integer): Boolean;
begin
  AValue := 0;
  ADigits := 0;
  while (Position <= Length(Text)) and (Text[Position] >= '0') and (Text[Position] <= '9') do
  begin
    if ADigits = AMaxDigits then
      Exit(False);
    AValue := AValue * 10 + Ord(Text[Position]) - Ord('0');
    Inc(ADigits);
    Inc(Position);
  end;
  Result := ADigits >= AMinDigits;
end;

function TDateScanner.Letters: string;
begin
  var Start := Position;
  while (Position <= Length(Text)) and ((Ord(Text[Position]) or $20) >= Ord('a'))
    and ((Ord(Text[Position]) or $20) <= Ord('z')) do
    Inc(Position);
  Result := Copy(Text, Start, Position - Start);
end;

function TDateScanner.TimeOfDay(out ATime: TDateTime): Boolean;
var
  Hour, Minute, Second, Digits: Integer;
begin
  ATime := 0;
  Result := Number(2, 2, Hour, Digits) and Skip(':') and Number(2, 2, Minute, Digits) and Skip(':')
    and Number(2, 2, Second, Digits);
  if not Result then
    Exit;

  { the grammar has a leap second, TDateTime has not }
  if Second = 60 then
    Second := 59;
  Result := TryEncodeTime(Hour, Minute, Second, 0, ATime);
end;

function NameIn(const AText: string; const ANames: array of string): Integer;
begin
  for var I := 0 to High(ANames) do
    if SameAsciiText(AText, ANames[I]) then
      Exit(I + 1);
  Result := 0;
end;

function TryParseHttpDate(const AText: string; const ANowUtc: TDateTime; out AUtc: TDateTime): Boolean;
var
  Scanner: TDateScanner;
  Day, Month, Year, Digits, YearDigits: Integer;
  Date, Time: TDateTime;
  NowYear, NowMonth, NowDay: Word;
begin
  AUtc := 0;
  Result := False;
  Scanner.Text := TrimBlanks(AText);
  Scanner.Position := 1;

  var DayName := Scanner.Letters;
  if (NameIn(DayName, DayNames) = 0) and (NameIn(DayName, LongDayNames) = 0) then
    Exit;

  if Scanner.Skip(',') then
  begin
    { 06 Nov 1994 or 06-Nov-94, the time, GMT }
    if not Scanner.SkipBlanks or not Scanner.Number(1, 2, Day, Digits) then
      Exit;
    var Separator: Char := ' ';
    if Scanner.Skip('-') then
      Separator := '-'
    else if not Scanner.Skip(' ') then
      Exit;
    Month := NameIn(Scanner.Letters, MonthNames);
    if not Scanner.Skip(Separator) or not Scanner.Number(2, 4, Year, YearDigits) or (YearDigits = 3)
      or not Scanner.SkipBlanks or not Scanner.TimeOfDay(Time) or not Scanner.SkipBlanks
      or (Scanner.Letters <> 'GMT') then
      Exit;
  end
  else
  begin
    { asctime: Nov  6 08:49:37 1994 }
    if not Scanner.SkipBlanks then
      Exit;
    Month := NameIn(Scanner.Letters, MonthNames);
    if not Scanner.SkipBlanks or not Scanner.Number(1, 2, Day, Digits) or not Scanner.SkipBlanks
      or not Scanner.TimeOfDay(Time) or not Scanner.SkipBlanks or not Scanner.Number(4, 4, Year, YearDigits) then
      Exit;
  end;

  if (Month = 0) or (Scanner.Position <= Length(Scanner.Text)) then
    Exit;

  if YearDigits = 2 then
  begin
    DecodeDate(ANowUtc, NowYear, NowMonth, NowDay);
    Inc(Year, NowYear - NowYear mod 100);
  end;
  if (Year < 1) or not TryEncodeDate(Year, Month, Day, Date) then
    Exit;

  { RFC 9110 5.6.7: more than 50 years ahead is the last year in the past with these two digits }
  if (YearDigits = 2) and (Date + Time > IncMonth(ANowUtc, 50 * 12)) then
    if not TryEncodeDate(Year - 100, Month, Day, Date) then
      Exit;

  { before 1899-12-30 a TDateTime counts its days down and its time up }
  if Date >= 0 then
    AUtc := Date + Time
  else
    AUtc := Date - Time;
  Result := True;
end;

{ media types: the IANA registry, and what the web uses for the few it has not }

type
  TMediaType = record
    Extension: string;
    MediaType: string;
  end;

const
  UnknownMediaType = 'application/octet-stream';

  { in the order of the extension: it is searched by halves }
  MediaTypes: array[0..84] of TMediaType = (
    (Extension: '7z'; MediaType: 'application/x-7z-compressed'),
    (Extension: 'aac'; MediaType: 'audio/aac'),
    (Extension: 'apng'; MediaType: 'image/apng'),
    (Extension: 'atom'; MediaType: 'application/atom+xml'),
    (Extension: 'avi'; MediaType: 'video/x-msvideo'),
    (Extension: 'avif'; MediaType: 'image/avif'),
    (Extension: 'bmp'; MediaType: 'image/bmp'),
    (Extension: 'bz2'; MediaType: 'application/x-bzip2'),
    (Extension: 'cjs'; MediaType: 'text/javascript'),
    (Extension: 'css'; MediaType: 'text/css'),
    (Extension: 'csv'; MediaType: 'text/csv'),
    (Extension: 'doc'; MediaType: 'application/msword'),
    (Extension: 'docx'; MediaType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'),
    (Extension: 'eot'; MediaType: 'application/vnd.ms-fontobject'),
    (Extension: 'epub'; MediaType: 'application/epub+zip'),
    (Extension: 'flac'; MediaType: 'audio/flac'),
    (Extension: 'geojson'; MediaType: 'application/geo+json'),
    (Extension: 'gif'; MediaType: 'image/gif'),
    (Extension: 'gz'; MediaType: 'application/gzip'),
    (Extension: 'heic'; MediaType: 'image/heic'),
    (Extension: 'htm'; MediaType: 'text/html'),
    (Extension: 'html'; MediaType: 'text/html'),
    (Extension: 'hwp'; MediaType: 'application/x-hwp'),
    (Extension: 'hwpx'; MediaType: 'application/hwp+zip'),
    (Extension: 'ico'; MediaType: 'image/vnd.microsoft.icon'),
    (Extension: 'ics'; MediaType: 'text/calendar'),
    (Extension: 'jar'; MediaType: 'application/java-archive'),
    (Extension: 'jfif'; MediaType: 'image/jpeg'),
    (Extension: 'jpeg'; MediaType: 'image/jpeg'),
    (Extension: 'jpg'; MediaType: 'image/jpeg'),
    (Extension: 'js'; MediaType: 'text/javascript'),
    (Extension: 'json'; MediaType: 'application/json'),
    (Extension: 'jsonld'; MediaType: 'application/ld+json'),
    (Extension: 'jxl'; MediaType: 'image/jxl'),
    (Extension: 'log'; MediaType: 'text/plain'),
    (Extension: 'm4a'; MediaType: 'audio/mp4'),
    (Extension: 'm4v'; MediaType: 'video/mp4'),
    (Extension: 'map'; MediaType: 'application/json'),
    (Extension: 'md'; MediaType: 'text/markdown'),
    (Extension: 'mid'; MediaType: 'audio/midi'),
    (Extension: 'midi'; MediaType: 'audio/midi'),
    (Extension: 'mjs'; MediaType: 'text/javascript'),
    (Extension: 'mkv'; MediaType: 'video/matroska'),
    (Extension: 'mov'; MediaType: 'video/quicktime'),
    (Extension: 'mp3'; MediaType: 'audio/mpeg'),
    (Extension: 'mp4'; MediaType: 'video/mp4'),
    (Extension: 'mpeg'; MediaType: 'video/mpeg'),
    (Extension: 'mpg'; MediaType: 'video/mpeg'),
    (Extension: 'odp'; MediaType: 'application/vnd.oasis.opendocument.presentation'),
    (Extension: 'ods'; MediaType: 'application/vnd.oasis.opendocument.spreadsheet'),
    (Extension: 'odt'; MediaType: 'application/vnd.oasis.opendocument.text'),
    (Extension: 'oga'; MediaType: 'audio/ogg'),
    (Extension: 'ogg'; MediaType: 'audio/ogg'),
    (Extension: 'ogv'; MediaType: 'video/ogg'),
    (Extension: 'opus'; MediaType: 'audio/ogg'),
    (Extension: 'otf'; MediaType: 'font/otf'),
    (Extension: 'pdf'; MediaType: 'application/pdf'),
    (Extension: 'png'; MediaType: 'image/png'),
    (Extension: 'ppt'; MediaType: 'application/vnd.ms-powerpoint'),
    (Extension: 'pptx'; MediaType: 'application/vnd.openxmlformats-officedocument.presentationml.presentation'),
    (Extension: 'rar'; MediaType: 'application/vnd.rar'),
    (Extension: 'rss'; MediaType: 'application/rss+xml'),
    (Extension: 'rtf'; MediaType: 'application/rtf'),
    (Extension: 'svg'; MediaType: 'image/svg+xml'),
    (Extension: 'tar'; MediaType: 'application/x-tar'),
    (Extension: 'tif'; MediaType: 'image/tiff'),
    (Extension: 'tiff'; MediaType: 'image/tiff'),
    (Extension: 'ttf'; MediaType: 'font/ttf'),
    (Extension: 'txt'; MediaType: 'text/plain'),
    (Extension: 'wasm'; MediaType: 'application/wasm'),
    (Extension: 'wav'; MediaType: 'audio/wav'),
    (Extension: 'weba'; MediaType: 'audio/webm'),
    (Extension: 'webm'; MediaType: 'video/webm'),
    (Extension: 'webmanifest'; MediaType: 'application/manifest+json'),
    (Extension: 'webp'; MediaType: 'image/webp'),
    (Extension: 'woff'; MediaType: 'font/woff'),
    (Extension: 'woff2'; MediaType: 'font/woff2'),
    (Extension: 'xhtml'; MediaType: 'application/xhtml+xml'),
    (Extension: 'xls'; MediaType: 'application/vnd.ms-excel'),
    (Extension: 'xlsx'; MediaType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
    (Extension: 'xml'; MediaType: 'application/xml'),
    (Extension: 'xz'; MediaType: 'application/x-xz'),
    (Extension: 'yaml'; MediaType: 'application/yaml'),
    (Extension: 'yml'; MediaType: 'application/yaml'),
    (Extension: 'zip'; MediaType: 'application/zip'));

function MediaTypeOfFile(const AFileName: string): string;
begin
  var Dot := Length(AFileName);
  while (Dot > 0) and (AFileName[Dot] <> '.') do
  begin
    { a dot in a folder's name is not an extension }
    if (AFileName[Dot] = '/') or (AFileName[Dot] = '\') then
      Exit(UnknownMediaType);
    Dec(Dot);
  end;
  if Dot = 0 then
    Exit(UnknownMediaType);

  var Wanted := AsciiLower(Copy(AFileName, Dot + 1, MaxInt));
  var First := 0;
  var Last := High(MediaTypes);
  while First <= Last do
  begin
    var Middle := (First + Last) div 2;
    var Order := CompareStr(Wanted, MediaTypes[Middle].Extension);
    if Order = 0 then
      Exit(MediaTypes[Middle].MediaType);
    if Order < 0 then
      Last := Middle - 1
    else
      First := Middle + 1;
  end;
  Result := UnknownMediaType;
end;

{ RFC 9110 section 15, and the IANA registry of status codes for the rest }
function StatusPhrase(ACode: Integer): string;
begin
  case ACode of
    100: Result := 'Continue';
    101: Result := 'Switching Protocols';
    102: Result := 'Processing';
    103: Result := 'Early Hints';
    200: Result := 'OK';
    201: Result := 'Created';
    202: Result := 'Accepted';
    203: Result := 'Non-Authoritative Information';
    204: Result := 'No Content';
    205: Result := 'Reset Content';
    206: Result := 'Partial Content';
    207: Result := 'Multi-Status';
    208: Result := 'Already Reported';
    226: Result := 'IM Used';
    300: Result := 'Multiple Choices';
    301: Result := 'Moved Permanently';
    302: Result := 'Found';
    303: Result := 'See Other';
    304: Result := 'Not Modified';
    305: Result := 'Use Proxy';
    307: Result := 'Temporary Redirect';
    308: Result := 'Permanent Redirect';
    400: Result := 'Bad Request';
    401: Result := 'Unauthorized';
    402: Result := 'Payment Required';
    403: Result := 'Forbidden';
    404: Result := 'Not Found';
    405: Result := 'Method Not Allowed';
    406: Result := 'Not Acceptable';
    407: Result := 'Proxy Authentication Required';
    408: Result := 'Request Timeout';
    409: Result := 'Conflict';
    410: Result := 'Gone';
    411: Result := 'Length Required';
    412: Result := 'Precondition Failed';
    413: Result := 'Content Too Large';
    414: Result := 'URI Too Long';
    415: Result := 'Unsupported Media Type';
    416: Result := 'Range Not Satisfiable';
    417: Result := 'Expectation Failed';
    421: Result := 'Misdirected Request';
    422: Result := 'Unprocessable Content';
    423: Result := 'Locked';
    424: Result := 'Failed Dependency';
    425: Result := 'Too Early';
    426: Result := 'Upgrade Required';
    428: Result := 'Precondition Required';
    429: Result := 'Too Many Requests';
    431: Result := 'Request Header Fields Too Large';
    451: Result := 'Unavailable For Legal Reasons';
    500: Result := 'Internal Server Error';
    501: Result := 'Not Implemented';
    502: Result := 'Bad Gateway';
    503: Result := 'Service Unavailable';
    504: Result := 'Gateway Timeout';
    505: Result := 'HTTP Version Not Supported';
    506: Result := 'Variant Also Negotiates';
    507: Result := 'Insufficient Storage';
    508: Result := 'Loop Detected';
    511: Result := 'Network Authentication Required';
  else
    Result := IntToStr(ACode);
  end;
end;

{ HTML }

const
  HtmlLetters: array[0..3] of Char = ('&', '<', '>', '"');
  HtmlReferences: array[0..3] of string = ('&amp;', '&lt;', '&gt;', '&quot;');

function EscapeHtml(const AText: string): string;
begin
  var Extra := 0;
  for var Letter in AText do
    for var I := 0 to 3 do
      if Letter = HtmlLetters[I] then
        Inc(Extra, Length(HtmlReferences[I]) - 1);
  if Extra = 0 then
    Exit(AText);

  SetLength(Result, Length(AText) + Extra);
  var Used := 0;
  for var Letter in AText do
  begin
    var Which := 3;
    while (Which >= 0) and (Letter <> HtmlLetters[Which]) do
      Dec(Which);
    if Which < 0 then
    begin
      Inc(Used);
      Result[Used] := Letter;
      Continue;
    end;
    for var I := 1 to Length(HtmlReferences[Which]) do
      Result[Used + I] := HtmlReferences[Which][I];
    Inc(Used, Length(HtmlReferences[Which]));
  end;
end;

function UnescapeHtml(const AText: string): string;
begin
  if Pos('&', AText) = 0 then
    Exit(AText);

  { one pass, so that an escaped reference becomes the reference and no further }
  SetLength(Result, Length(AText));
  var Used := 0;
  var Position := 1;
  while Position <= Length(AText) do
  begin
    var Letter := AText[Position];
    var Width := 1;
    if Letter = '&' then
      for var I := 0 to 3 do
        if Copy(AText, Position, Length(HtmlReferences[I])) = HtmlReferences[I] then
        begin
          Letter := HtmlLetters[I];
          Width := Length(HtmlReferences[I]);
          Break;
        end;
    Inc(Used);
    Result[Used] := Letter;
    Inc(Position, Width);
  end;
  SetLength(Result, Used);
end;

end.
