unit Data.Sheet.Formats;

{ The number formats of Excel: '#,##0', '0.0%', 'yyyy-mm-dd', '[Red]-0;0', '000-0000-0000'. What a cell shows is made
  here, and what is typed into one is understood here. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sheet.Types;
{$ENDREGION}

{ AColor is that of the format ([Red]), or NoColor }
function ShowValue(const AValue: TSheetValue; const AFormat: string; out AColor: Integer): string; overload;
function ShowValue(const AValue: TSheetValue; const AFormat: string): string; overload;
{ it shows a date or a time }
function PlainFormat(const AFormat: string): string;
function FitGeneral(AValue: Double; ARoom: Integer): string;
function IsDateFormat(const AFormat: string): Boolean;
{ what is typed: a number with its commas, a percentage, a date, a time, TRUE, or a text. AFormat is the one that shows
  it as it was typed, '' when the cell keeps its own. A text that begins with ' stays a text }
function ReadTyped(const AText: string; out AFormat: string): TSheetValue;
{ that of a numFmtId below 164 }
function BuiltInFormat(AId: Integer): string;
{ -1 when it has no number of its own }
function BuiltInFormatId(const AFormat: string): Integer;
{ one decimal more or less }
function WithDecimals(const AFormat: string; AChange: Integer): string;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.DateUtils;
{$ENDREGION}

type
  TPartKind = (pkLiteral, pkDigit, pkPoint, pkComma, pkPercent, pkExponent, pkGeneral, pkText, pkDate, pkElapsed, pkHalfDay,
    pkFraction);

  TPart = record
    Kind: TPartKind;
    { a digit is '0', '#' or '?'; of a date its letters }
    Text: string;
  end;

  TSection = record
    Parts: TArray<TPart>;
    Color: Integer;
    { '' none }
    Condition: string;
    Limit: Double;
    IsDate: Boolean;
    IsKorean: Boolean;
    { 1 to 4, of [DBNum]; 0 the usual digits }
    Words: Integer;
  end;

const
  ColorNames: array[0..7] of string = ('BLACK', 'BLUE', 'CYAN', 'GREEN', 'MAGENTA', 'RED', 'WHITE', 'YELLOW');
  ColorValues: array[0..7] of Integer = ($000000, $0000FF, $00FFFF, $00FF00, $FF00FF, $FF0000, $FFFFFF, $FFFF00);
  MonthNames: array[1..12] of string = ('January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
    'September', 'October', 'November', 'December');
  DayNames: array[1..7] of string = ('Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday');
  KoreanDays: array[1..7] of string = ('일', '월', '화', '수', '목', '금', '토');

{ ---- a format in its parts ---- }

function SplitSections(const AFormat: string): TArray<string>;
begin
  Result := nil;
  var Part := '';
  var Quoted := False;
  var Bracketed := False;
  var I := 1;
  while I <= Length(AFormat) do
  begin
    var Letter := AFormat[I];
    if Letter = '"' then
      Quoted := not Quoted
    else if not Quoted and (Letter = '[') then
      Bracketed := True
    else if not Quoted and (Letter = ']') then
      Bracketed := False
    else if not Quoted and (Letter = '\') and (I < Length(AFormat)) then
    begin
      Part := Part + Letter;
      Inc(I);
      Letter := AFormat[I];
    end
    else if not Quoted and not Bracketed and (Letter = ';') then
    begin
      Result := Result + [Part];
      Part := '';
      Inc(I);
      Continue;
    end;
    Part := Part + Letter;
    Inc(I);
  end;
  Result := Result + [Part];
end;

function ReadSection(const AText: string): TSection;
var
  Section: TSection;

  procedure Add(AKind: TPartKind; const APart: string);
  begin
    var Last := High(Section.Parts);
    if (AKind = pkLiteral) and (Last >= 0) and (Section.Parts[Last].Kind = pkLiteral) then
    begin
      Section.Parts[Last].Text := Section.Parts[Last].Text + APart;
      Exit;
    end;
    var Part: TPart;
    Part.Kind := AKind;
    Part.Text := APart;
    Section.Parts := Section.Parts + [Part];
    if AKind in [pkDate, pkElapsed, pkHalfDay] then
      Section.IsDate := True;
  end;

  procedure ReadBracket(const AInside: string);
  begin
    var Upper := UpperCase(AInside);
    if (Length(Upper) = 6) and Upper.StartsWith('DBNUM') and CharInSet(Upper[6], ['1'..'4']) then
    begin
      Section.Words := Ord(Upper[6]) - 48;
      Exit;
    end;
    for var I := 0 to High(ColorNames) do
      if Upper = ColorNames[I] then
      begin
        Section.Color := ColorValues[I];
        Exit;
      end;
    if (Upper <> '') and (Upper = StringOfChar(Upper[1], Length(Upper))) and CharInSet(Upper[1], ['H', 'M', 'S']) then
      Add(pkElapsed, LowerCase(Upper))
    else if (Upper <> '') and CharInSet(Upper[1], ['<', '>', '=']) then
    begin
      var Taken := if (Length(Upper) > 1) and CharInSet(Upper[2], ['=', '>']) then 2 else 1;
      Section.Condition := Copy(Upper, 1, Taken);
      if not TryPlainNumber(Copy(Upper, Taken + 1, MaxInt), Section.Limit) then
        Section.Condition := '';
    end
    else if (Upper <> '') and (Upper[1] = '$') then
    begin
      { [$₩-412]: the sign of the money, and the language }
      var Dash := Pos('-', AInside);
      if Dash = 0 then
        Dash := Length(AInside) + 1;
      if Dash > 2 then
        Add(pkLiteral, Copy(AInside, 2, Dash - 2));
      Section.IsKorean := Section.IsKorean or Upper.EndsWith('412');
    end;
  end;

begin
  Section.Parts := nil;
  Section.Color := NoColor;
  Section.Condition := '';
  Section.Limit := 0;
  Section.IsDate := False;
  Section.IsKorean := False;
  Section.Words := 0;
  var Upper := UpperCase(AText);
  var I := 1;
  while I <= Length(AText) do
  begin
    var Letter := AText[I];
    case Letter of
      '"':
        begin
          var Close := Pos('"', AText, I + 1);
          if Close = 0 then
            Close := Length(AText) + 1;
          Add(pkLiteral, Copy(AText, I + 1, Close - I - 1));
          I := Close;
        end;
      '\':
        begin
          Inc(I);
          Add(pkLiteral, Copy(AText, I, 1));
        end;
      { the width of a letter, and a filling: neither has a place in a text }
      '_':
        begin
          Inc(I);
          Add(pkLiteral, ' ');
        end;
      '*':
        Inc(I);
      '[':
        begin
          var Close := Pos(']', AText, I);
          if Close = 0 then
            Close := Length(AText) + 1;
          ReadBracket(Copy(AText, I + 1, Close - I - 1));
          I := Close;
        end;
      '0', '#', '?':
        Add(pkDigit, Letter);
      '.':
        Add(pkPoint, '.');
      ',':
        Add(pkComma, ',');
      '%':
        Add(pkPercent, '%');
      '@':
        Add(pkText, '@');
      '/':
        if Section.IsDate then
          Add(pkLiteral, '/')
        else
          Add(pkFraction, '/');
      'E', 'e':
        if (I < Length(AText)) and CharInSet(AText[I + 1], ['+', '-']) then
        begin
          Add(pkExponent, AText[I + 1]);
          Inc(I);
        end
        else
          Add(pkDate, 'yyyy');
      'G', 'g':
        if Copy(Upper, I, 7) = 'GENERAL' then
        begin
          Add(pkGeneral, '');
          Inc(I, 6);
        end;
      'A', 'a', 'Y', 'y', 'M', 'm', 'D', 'd', 'H', 'h', 'S', 's':
        if Copy(Upper, I, 5) = 'AM/PM' then
        begin
          Add(pkHalfDay, 'AM/PM');
          Inc(I, 4);
        end
        else if Copy(Upper, I, 3) = 'A/P' then
        begin
          Add(pkHalfDay, 'A/P');
          Inc(I, 2);
        end
        else
        begin
          var Last := I;
          while (Last < Length(AText)) and (Upper[Last + 1] = Upper[I]) do
            Inc(Last);
          Add(pkDate, LowerCase(Copy(AText, I, Last - I + 1)));
          I := Last;
        end;
    else
      Add(pkLiteral, Letter);
    end;
    Inc(I);
  end;
  Result := Section;
end;

{ ---- numbers ---- }

{ the digits before and behind the point, rounded to that many behind it }
procedure RoundedDigits(AValue: Double; ADecimals: Integer; out AWhole, ABehind: string);
var
  Digits: string;
  Exponent: Integer;
begin
  { 15 digits are what Excel counts with: 1.005 is that, and not the double a little below }
  SplitNumber(AValue, 15, Digits, Exponent);
  var Kept := Exponent + ADecimals;
  if Kept < 0 then
    Digits := ''
  else if Kept < Length(Digits) then
  begin
    var Up := Digits[Kept + 1] >= '5';
    SetLength(Digits, Kept);
    if Up then
    begin
      var I := Kept;
      while (I > 0) and (Digits[I] = '9') do
      begin
        Digits[I] := '0';
        Dec(I);
      end;
      if I > 0 then
        Digits[I] := Succ(Digits[I])
      else
      begin
        Digits := '1' + Digits;
        Inc(Exponent);
      end;
    end;
  end;
  if Digits = '' then
    Exponent := 0;
  if Exponent <= 0 then
  begin
    AWhole := '';
    ABehind := (if Digits = '' then '' else StringOfChar('0', -Exponent)) + Digits;
  end
  else
  begin
    if Length(Digits) < Exponent then
      Digits := Digits + StringOfChar('0', Exponent - Length(Digits));
    AWhole := Copy(Digits, 1, Exponent);
    ABehind := Copy(Digits, Exponent + 1, MaxInt);
  end;
  if Length(ABehind) < ADecimals then
    ABehind := ABehind + StringOfChar('0', ADecimals - Length(ABehind));
  SetLength(ABehind, ADecimals);
end;

{ in as many letters as there is room for, as Excel shortens it; '' when nothing goes in }
function FitGeneral(AValue: Double; ARoom: Integer): string;
var
  Digits, Whole, Behind: string;
  Exponent: Integer;
begin
  if AValue = 0 then
    Exit('0');
  var Sign := if AValue < 0 then '-' else '';
  var Room := Min(ARoom - Length(Sign), 11);
  var Number := Abs(AValue);
  SplitNumber(Number, 15, Digits, Exponent);

  { as it is, below one only down to the fourth place unless all of it goes in }
  var Decimals := Max(0, if Exponent > 0 then Room - Exponent - 1 else Room - 2);
  if (Exponent >= -3) and (Exponent <= Room) and (Decimals >= 1 - Exponent) or
    (Exponent <= 0) and (2 + Length(Digits) - Exponent <= Room) then
  begin
    RoundedDigits(Number, Decimals, Whole, Behind);
    Behind := Behind.TrimRight(['0']);
    Result := (if Whole = '' then '0' else Whole) + (if Behind = '' then '' else '.' + Behind);
    if Length(Result) <= Room then
      Exit(Sign + Result);
  end;

  if Room >= 5 then
  begin
    var Places := EnsureRange(Room - 6, 0, 5);
    var Power10 := Exponent - 1;
    RoundedDigits(StrToFloat('0.' + Digits, TFormatSettings.Invariant) * 10, Places, Whole, Behind);
    if Length(Whole) > 1 then
    begin
      Whole := '1';
      Behind := '';
      Inc(Power10);
    end;
    Behind := Behind.TrimRight(['0']);
    Result := Whole + (if Behind = '' then '' else '.' + Behind) + 'E' + (if Power10 < 0 then '-' else '+') +
      Format('%.2d', [Abs(Power10)]);
    if Length(Result) <= Room then
      Exit(Sign + Result);
  end;
  if (Exponent > 0) or (Room < 1) then
    Exit('');
  RoundedDigits(Number, Decimals, Whole, Behind);
  Behind := Behind.TrimRight(['0']);
  Result := Sign + (if Whole = '' then '0' else Whole) + (if Behind = '' then '' else '.' + Behind);
end;

{ as wide as a cell of any width shows it }
function ShowGeneral(AValue: Double): string;
begin
  Result := FitGeneral(AValue, if AValue < 0 then 12 else 11);
end;

function ShowFraction(AValue: Double; const ASection: TSection): string;
begin
  { the parts of the continued fraction with a denominator of as many digits as there are behind the line; ?/8 has its own }
  var Places := 0;
  var Before := 0;
  var Blanks := 0;
  var Fixed := 0;
  var Behind := False;
  var HasWhole := False;
  var ShowsZero := False;
  var ShowsAbove := False;
  for var Part in ASection.Parts do
    if Part.Kind = pkFraction then
      Behind := True
    else if Part.Kind = pkDigit then
    begin
      if Behind then
        Inc(Places)
      else
        Inc(Before);
      if Part.Text = '?' then
        Inc(Blanks)
      else if (Part.Text = '0') and not Behind then
        ShowsAbove := True;
    end
    else if Behind and (Places = 0) and (Part.Kind = pkLiteral) then
      Fixed := StrToIntDef(Trim(Part.Text), 0)
    else if not Behind and (Before > 0) then
    begin
      { the digits up to a space are of the whole number }
      HasWhole := True;
      ShowsZero := ShowsAbove;
      ShowsAbove := False;
      Before := 0;
      Blanks := 0;
    end;
  var BlanksAbove := 0;
  for var Part in ASection.Parts do
    if Part.Kind = pkFraction then
      Break
    else if Part.Kind = pkDigit then
      BlanksAbove := BlanksAbove + (if Part.Text = '?' then 1 else 0)
    else
      BlanksAbove := 0;

  var Whole := if HasWhole then Int(AValue) else 0;
  var Rest := AValue - Whole;
  var Best: Int64 := 1;
  var Above: Int64 := Round(Rest);
  if Fixed > 0 then
  begin
    Best := Fixed;
    Above := Round(Rest * Fixed);
  end
  else
  begin
    var Largest := Round(IntPower(10, EnsureRange(Places, 1, 7))) - 1;
    var LastAbove: Int64 := 1;
    var LastBelow: Int64 := 0;
    var Left := Rest;
    Above := Trunc(Left);
    for var Guard := 1 to 30 do
    begin
      if Abs(Rest - Above / Best) < 1E-9 * Max(1, Rest) then
        Break;
      Left := 1 / (Left - Int(Left));
      var Times := Trunc(Left);
      var NextBelow := Times * Best + LastBelow;
      if NextBelow > Largest then
        Break;
      var NextAbove := Times * Above + LastAbove;
      LastAbove := Above;
      LastBelow := Best;
      Above := NextAbove;
      Best := NextBelow;
    end;
  end;
  if HasWhole and (Above = Best) then
  begin
    Whole := Whole + 1;
    Above := 0;
  end;
  { as wide as the places are, so that the lines stand under each other }
  if HasWhole and (Above = 0) and not ShowsAbove then
    Exit(PlainNumber(Whole) + (if Blanks = 0 then '' else StringOfChar(' ', Blanks + 2 + (if Fixed > 0 then Length(IntToStr(Fixed)) + 1 else 0))));
  Result := (if HasWhole then (if (Whole = 0) and not ShowsZero then '' else PlainNumber(Whole)) + ' ' else '') +
    IntToStr(Above).PadLeft(BlanksAbove) + '/' + IntToStr(Best).PadRight(Blanks - BlanksAbove);
end;

{ ---- 일천이백, 壹阡貳百: [DBNum1] to [DBNum4] ---- }

const
  WordDigits: array[1..4] of array[0..9] of Char = (
    ('０', '一', '二', '三', '四', '五', #$F9D1, '七', '八', '九'), (#$F9B2, '壹', '貳', #$F96B, '四', '伍', #$F9D1, '七', '八', '九'),
    ('０', '１', '２', '３', '４', '５', '６', '７', '８', '９'), ('영', '일', '이', '삼', '사', '오', '육', '칠', '팔', '구'));
  WordPlaces: array[1..4] of array[1..3] of string = (('十', '百', '千'), (#$F973, '百', '阡'), ('十', '百', '千'), ('십', '백', '천'));
  WordGroups: array[1..4] of array[0..4] of string = (('', '万', '億', '兆', '京'), ('', '萬', '億', '兆', '京'),
    ('', '万', '億', '兆', '京'), ('', '만', '억', '조', '경'));

function InWords(const ADigits: string; AKind: Integer): string;
begin
  Result := '';
  if AKind = 0 then
    Exit(ADigits);
  for var Letter in ADigits do
    Result := Result + (if CharInSet(Letter, ['0'..'9']) then WordDigits[AKind][Ord(Letter) - 48] else Letter);
end;

{ of a number without a format of its own: with the names of the places }
function ShowWords(AValue: Double; AKind: Integer): string;
var
  Whole, Behind: string;
begin
  var Plain := PlainNumber(AValue, 15);
  if (Pos('E', Plain) > 0) or (AValue >= 1E20) then
    Exit(InWords(Plain, AKind));
  var Point := Pos('.', Plain);
  Whole := if Point > 0 then Copy(Plain, 1, Point - 1) else Plain;
  Behind := if Point > 0 then '.' + InWords(Copy(Plain, Point + 1, MaxInt), AKind) else '';
  Result := '';
  var InGroup := False;
  for var I := 1 to Length(Whole) do
  begin
    var Place := Length(Whole) - I;
    if Whole[I] <> '0' then
    begin
      InGroup := True;
      if (AKind <> 3) or (Whole[I] <> '1') or (Place mod 4 = 0) then
        Result := Result + InWords(Whole[I], AKind);
      if Place mod 4 > 0 then
        Result := Result + WordPlaces[AKind][Place mod 4];
    end;
    if (Place mod 4 = 0) and InGroup then
    begin
      Result := Result + WordGroups[AKind][Place div 4];
      InGroup := False;
    end;
  end;
  if Result = '' then
    Result := WordDigits[AKind][0];
  Result := Result + Behind;
end;

function ShowNumber(AValue: Double; const ASection: TSection): string;
var
  Whole, Behind: string;
begin
  var Parts := ASection.Parts;
  var PointAt := Length(Parts);
  var ExponentAt := Length(Parts);
  var LastDigit := -1;
  var FirstDigit := -1;
  var Decimals := 0;
  var Value := AValue;
  for var I := 0 to High(Parts) do
    case Parts[I].Kind of
      pkPoint:
        if PointAt = Length(Parts) then
          PointAt := I;
      pkExponent:
        ExponentAt := I;
      pkFraction:
        Exit(ShowFraction(AValue, ASection));
      pkPercent:
        Value := Value * 100;
      pkDigit:
        if I < ExponentAt then
        begin
          LastDigit := I;
          if FirstDigit < 0 then
            FirstDigit := I;
          if I > PointAt then
            Inc(Decimals);
        end;
    end;
  { a comma among the digits groups them, and one behind them divides by a thousand }
  var Groups := False;
  for var I := 0 to High(Parts) do
    if Parts[I].Kind = pkComma then
      if (I > FirstDigit) and (I < Min(LastDigit, PointAt)) then
        Groups := True
      else if (FirstDigit >= 0) and (I > FirstDigit) then
        Value := Value / 1000;

  { the exponent goes in steps of as many as there are places before the point }
  var Exponent := 0;
  var Step := 0;
  for var I := 0 to Min(PointAt, ExponentAt) - 1 do
    if Parts[I].Kind = pkDigit then
      Inc(Step);
  Step := Max(1, Step);
  if (ExponentAt < Length(Parts)) and (Value <> 0) then
  begin
    var Digits: string;
    SplitNumber(Value, 15, Digits, Exponent);
    Exponent := Floor((Exponent - 1) / Step) * Step;
    Value := Value / Power(10, Exponent);
    RoundedDigits(Value, Decimals, Whole, Behind);
    if Length(Whole) > Step then
    begin
      Value := Value / Power(10, Step);
      Inc(Exponent, Step);
    end;
  end;
  RoundedDigits(Value, Decimals, Whole, Behind);

  { the whole number from the right, and all that is left of it at its first place }
  var Before := '';
  var Next := Length(Whole);
  var Count := 0;
  for var I := PointAt - 1 downto 0 do
    case Parts[I].Kind of
      pkDigit:
        if I < ExponentAt then
          repeat
            var Digit := '';
            if Next > 0 then
            begin
              Digit := Whole[Next];
              Dec(Next);
            end
            else if Parts[I].Text = '0' then
              Digit := '0'
            else if Parts[I].Text = '?' then
              Digit := ' ';
            if Digit <> '' then
            begin
              if Groups and (Count > 0) and (Count mod 3 = 0) then
                Before := (if Digit = ' ' then ' ' else ',') + Before;
              Before := InWords(Digit, ASection.Words) + Before;
              Inc(Count);
            end;
          until (I <> FirstDigit) or (Next = 0);
      pkLiteral:
        if I < ExponentAt then
          Before := Parts[I].Text + Before;
      pkPercent:
        Before := '%' + Before;
      pkGeneral:
        Before := (if ASection.Words > 0 then ShowWords(Value, ASection.Words) else ShowGeneral(Value)) + Before;
    end;
  { a format without a place before the point }
  if (FirstDigit > PointAt) and (Whole <> '') then
    Before := Before + Whole;

  Result := Before;
  if (PointAt < Length(Parts)) and (ExponentAt = Length(Parts)) or (PointAt < ExponentAt) then
  begin
    Result := Result + '.';
    var Place := 0;
    for var I := PointAt + 1 to High(Parts) do
      case Parts[I].Kind of
        pkDigit:
          if I < ExponentAt then
          begin
            Inc(Place);
            var IsRest := StringReplace(Copy(Behind, Place, MaxInt), '0', '', [rfReplaceAll]) = '';
            if not IsRest or (Parts[I].Text = '0') then
              Result := Result + InWords(Behind[Place], ASection.Words)
            else if Parts[I].Text = '?' then
              Result := Result + ' ';
          end;
        pkLiteral:
          if I < ExponentAt then
            Result := Result + Parts[I].Text;
        pkPercent:
          Result := Result + '%';
      end;
  end;
  if ExponentAt < Length(Parts) then
  begin
    var Zeros := 0;
    var Tail := '';
    for var I := ExponentAt + 1 to High(Parts) do
      if Parts[I].Kind = pkDigit then
        Inc(Zeros)
      else
        Tail := Tail + Parts[I].Text;
    Result := Result + 'E' + (if Exponent < 0 then '-' else (if Parts[ExponentAt].Text = '+' then '+' else '')) +
      Format('%.' + IntToStr(Max(1, Zeros)) + 'd', [Abs(Exponent)]) + Tail;
  end;
end;

{ ---- dates ---- }

function Padded(AValue: Int64; ACount: Integer): string;
begin
  Result := Format('%.' + IntToStr(ACount) + 'd', [AValue]);
end;

function ShowDate(AValue: Double; const ASection: TSection): string;
begin
  if (AValue < 0) or (AValue >= 2958466) then
    Exit('########');
  var Parts := ASection.Parts;
  { the seconds with their decimals: '.00' behind an s }
  var Places := 0;
  var HasHalves := False;
  for var I := 0 to High(Parts) do
  begin
    HasHalves := HasHalves or (Parts[I].Kind = pkHalfDay);
    if (Parts[I].Kind = pkPoint) and (I < High(Parts)) and (Parts[I + 1].Kind = pkDigit) then
      for var J := I + 1 to High(Parts) do
        if Parts[J].Kind = pkDigit then
          Inc(Places)
        else
          Break;
  end;
  Places := Min(Places, 3);
  var PerSecond := Round(IntPower(10, Places));
  var Ticks := Round(Frac(AValue) * 86400 * PerSecond);
  var Day := Trunc(AValue);
  if Ticks >= Int64(86400) * PerSecond then
  begin
    Inc(Day);
    Ticks := 0;
  end;
  var Seconds := Ticks div PerSecond;
  var Year, Month, DayOfMonth: Word;
  DatePartsOf(Day, Year, Month, DayOfMonth);
  var Hour := Seconds div 3600;
  var Minute := (Seconds div 60) mod 60;
  var Second := Seconds mod 60;

  Result := '';
  for var I := 0 to High(Parts) do
  begin
    var Text := Parts[I].Text;
    var Count := Length(Text);
    case Parts[I].Kind of
      pkLiteral:
        Result := Result + Text;
      pkComma, pkFraction, pkPercent:
        Result := Result + Text;
      pkPoint:
        Result := Result + '.';
      pkDigit:
        if (I > 0) and (Parts[I - 1].Kind = pkPoint) and (Places > 0) then
          Result := Result + Padded(Ticks mod PerSecond, Places);
      pkHalfDay:
        if ASection.IsKorean then
          Result := Result + (if Hour < 12 then '오전' else '오후')
        else if Text = 'A/P' then
          Result := Result + (if Hour < 12 then 'A' else 'P')
        else
          Result := Result + (if Hour < 12 then 'AM' else 'PM');
      pkElapsed:
        begin
          var Whole := Int64(Day) * 86400 + Seconds;
          case Text[1] of
            'h': Whole := Whole div 3600;
            'm': Whole := Whole div 60;
          end;
          Result := Result + Padded(Whole, Count);
        end;
      pkDate:
        case Text[1] of
          'y':
            Result := Result + (if Count <= 2 then Padded(Year mod 100, 2) else Padded(Year, 4));
          'd':
            case Count of
              1, 2: Result := Result + Padded(DayOfMonth, Count);
              3: Result := Result + Copy(DayNames[DayOfWeek(Day)], 1, 3);
            else
              Result := Result + DayNames[DayOfWeek(Day)];
            end;
          'a':
            Result := Result + KoreanDays[DayOfWeek(Day)] + (if Count > 3 then '요일' else '');
          'h':
            begin
              var Shown := if HasHalves then (Hour + 11) mod 12 + 1 else Hour;
              Result := Result + Padded(Shown, Min(Count, 2));
            end;
          's':
            Result := Result + Padded(Second, Min(Count, 2));
          'm':
            begin
              { the minutes behind an hour or before the seconds }
              var IsMinute := False;
              for var J := I - 1 downto 0 do
                if Parts[J].Kind in [pkDate, pkElapsed] then
                begin
                  IsMinute := Parts[J].Text[1] = 'h';
                  Break;
                end;
              for var J := I + 1 to High(Parts) do
                if Parts[J].Kind in [pkDate, pkElapsed] then
                begin
                  IsMinute := IsMinute or (Parts[J].Text[1] = 's');
                  Break;
                end;
              if IsMinute and (Count <= 2) then
                Result := Result + Padded(Minute, Count)
              else
                case Count of
                  1, 2: Result := Result + Padded(Month, Count);
                  3: Result := Result + Copy(MonthNames[Month], 1, 3);
                  5: Result := Result + MonthNames[Month][1];
                else
                  Result := Result + MonthNames[Month];
                end;
            end;
        end;
    end;
  end;
end;

{ ---- a value ---- }

function ShowText(const AText: string; const ASection: TSection): string;
begin
  Result := '';
  for var Part in ASection.Parts do
    case Part.Kind of
      pkText, pkGeneral: Result := Result + AText;
      pkLiteral: Result := Result + Part.Text;
    end;
end;

function Fits(AValue: Double; const ASection: TSection): Boolean;
begin
  case ASection.Condition of
    '<': Result := AValue < ASection.Limit;
    '<=': Result := AValue <= ASection.Limit;
    '>': Result := AValue > ASection.Limit;
    '>=': Result := AValue >= ASection.Limit;
    '=': Result := AValue = ASection.Limit;
    '<>': Result := AValue <> ASection.Limit;
  else
    Result := False;
  end;
end;

function ShowValue(const AValue: TSheetValue; const AFormat: string; out AColor: Integer): string;
begin
  AColor := NoColor;
  if AValue.Kind in [svEmpty, svBoolean, svError] then
    Exit(AValue.AsText);
  if (AFormat = '') or SameText(AFormat, 'General') or (AFormat = 'G/표준') then
    Exit(if AValue.IsNumber then ShowGeneral(AValue.Number) else AValue.Text);
  var Texts := SplitSections(PlainFormat(AFormat));
  if AValue.Kind = svText then
  begin
    { the fourth is of a text, and one with an @ alone }
    var Chosen := if Length(Texts) >= 4 then Texts[3] else (if Pos('@', Texts[High(Texts)]) > 0 then Texts[High(Texts)] else '');
    if Chosen = '' then
      Exit(AValue.Text);
    var Section := ReadSection(Chosen);
    AColor := Section.Color;
    Exit(ShowText(AValue.Text, Section));
  end;

  var Value := AValue.Number;
  var Sections: TArray<TSection> := nil;
  for var I := 0 to Min(High(Texts), 2) do
    Sections := Sections + [ReadSection(Texts[I])];
  var Chosen := -1;
  if Sections[0].Condition <> '' then
  begin
    for var I := 0 to High(Sections) do
      if (Sections[I].Condition = '') or Fits(Value, Sections[I]) then
      begin
        Chosen := I;
        Break;
      end;
    if Chosen < 0 then
      Exit('########');
  end
  else if (Length(Sections) >= 2) and (Value < 0) then
    Chosen := 1
  else if (Length(Sections) >= 3) and (Value = 0) then
    Chosen := 2
  else
    Chosen := 0;

  var Section := Sections[Chosen];
  AColor := Section.Color;
  if Length(Section.Parts) = 0 then
    Exit('');
  if Section.IsDate then
    Exit(ShowDate(Value, Section));
  for var Part in Section.Parts do
    if Part.Kind = pkText then
      Exit(ShowText(PlainNumber(Value), Section));
  Result := ShowNumber(Abs(Value), Section);
  { the second says itself how it shows what is below zero }
  if (Value < 0) and ((Chosen = 0) or (Section.Condition <> '')) and ((Section.Words > 0) or (Result.IndexOfAny(['1', '2', '3', '4', '5', '6', '7', '8',
    '9']) >= 0)) then
    Result := '-' + Result;
end;

function ShowValue(const AValue: TSheetValue; const AFormat: string): string;
begin
  var Color: Integer;
  Result := ShowValue(AValue, AFormat, Color);
end;

{ as a file has it: a Korean Excel says G/표준 and [빨강] }
function PlainFormat(const AFormat: string): string;
const
  Colors: array[0..7] of string = ('[검정]', '[파랑]', '[녹청]', '[녹색]', '[자홍]', '[빨강]', '[흰색]', '[노랑]');
  Plain: array[0..7] of string = ('[Black]', '[Blue]', '[Cyan]', '[Green]', '[Magenta]', '[Red]', '[White]', '[Yellow]');
begin
  Result := StringReplace(AFormat, 'G/표준', 'General', [rfReplaceAll]);
  for var I := 0 to High(Colors) do
    Result := StringReplace(Result, Colors[I], Plain[I], [rfReplaceAll]);
end;

function IsDateFormat(const AFormat: string): Boolean;
begin
  Result := (AFormat <> '') and not SameText(AFormat, 'General') and ReadSection(SplitSections(AFormat)[0]).IsDate;
end;

{ ---- what is typed ---- }

const
  EnglishMonths: array[1..12] of string = ('January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
    'September', 'October', 'November', 'December');
  WonFormat = '"₩"#,##0;[Red]-"₩"#,##0';
  WonDecimals = '"₩"#,##0.00;[Red]-"₩"#,##0.00';

{ 13:30, 1:30 PM, 25:00, 12:30.5 (minutes and seconds) }
function TryTime(const AText: string; out AValue: Double; out AFormat: string): Boolean;
begin
  Result := False;
  AValue := 0;
  var Text := UpperCase(Trim(AText));
  var Half := '';
  for var Mark in TArray<string>(['AM', 'PM', 'A', 'P']) do
    if Text.EndsWith(' ' + Mark) then
    begin
      Half := Mark[1];
      Text := Trim(Copy(Text, 1, Length(Text) - Length(Mark)));
      Break;
    end;
  var Fraction := 0.0;
  var Point := Pos('.', Text);
  var HasFraction := Point > 0;
  if HasFraction then
  begin
    if (Pos(':', Text) = 0) or not TryPlainNumber('0' + Copy(Text, Point, MaxInt), Fraction) then
      Exit;
    Text := Copy(Text, 1, Point - 1);
  end;
  var Parts := Text.Split([':']);
  if (Length(Parts) > 3) or ((Length(Parts) < 2) and (Half = '')) then
    Exit;
  var Scale := if HasFraction and (Length(Parts) = 2) then 60 else 3600;
  var First := 0;
  for var I := 0 to High(Parts) do
  begin
    var Number: Integer;
    if (Parts[I] = '') or (Length(Parts[I]) > 4) or not TryStrToInt(Trim(Parts[I]), Number) or (Number < 0) or
      ((I > 0) and (Number > 59)) then
      Exit;
    if I = 0 then
      First := Number;
    AValue := AValue + Number * Scale;
    Scale := Scale div 60;
  end;
  if Half <> '' then
  begin
    if HasFraction or (First > 12) then
      Exit;
    if (Half = 'P') and (First < 12) then
      AValue := AValue + 43200
    else if (Half = 'A') and (First = 12) then
      AValue := AValue - 43200;
    AFormat := if Length(Parts) = 3 then 'h:mm:ss AM/PM' else 'h:mm AM/PM';
  end
  else if HasFraction then
    AFormat := 'mm:ss.0'
  else if First >= 24 then
    AFormat := '[h]:mm:ss'
  else
    AFormat := if Length(Parts) = 3 then 'h:mm:ss' else 'h:mm';
  AValue := (AValue + Fraction) / 86400;
  Result := True;
end;

function MonthOf(const AText: string): Integer;
begin
  for var I := 1 to 12 do
    if SameText(AText, EnglishMonths[I]) or SameText(AText, Copy(EnglishMonths[I], 1, 3)) then
      Exit(I);
  Result := 0;
end;

{ 2026-12-26, 12/25, 2026-12, 26-Dec-2026, Dec 26, 2026년 12월 26일 }
function TryDay(const AText: string; out AValue: Double; out AFormat: string): Boolean;
begin
  Result := False;
  var Text := Trim(AText);
  var IsKorean := (Pos('년', Text) > 0) and Text.EndsWith('일');
  if IsKorean then
  begin
    Text := StringReplace(Copy(Text, 1, Length(Text) - 1), ' ', '', [rfReplaceAll]);
    Text := StringReplace(StringReplace(Text, '년', '-', []), '월', '-', []);
  end;
  var Parts := StringReplace(Text, '/', '-', [rfReplaceAll]).Split(['-']);
  if (Length(Parts) = 1) and (Pos(' ', Text) > 0) then
    Parts := StringReplace(Text, ',', '', []).Split([' ']);
  if (Length(Parts) < 2) or (Length(Parts) > 3) then
    Exit;
  var Numbers: TArray<Integer> := nil;
  var NameAt := -1;
  for var I := 0 to High(Parts) do
  begin
    var Number := MonthOf(Trim(Parts[I]));
    if Number > 0 then
    begin
      if NameAt >= 0 then
        Exit;
      NameAt := I;
    end
    else if (Length(Trim(Parts[I])) > 4) or not TryStrToInt(Trim(Parts[I]), Number) or (Number < 0) then
      Exit;
    Numbers := Numbers + [Number];
  end;
  if (Pos('-', Text) = 0) and (Pos('/', Text) = 0) and (NameAt < 0) then
    Exit;
  AFormat := if IsKorean then 'yyyy"년" mm"월" dd"일"' else 'yyyy-mm-dd';
  if NameAt > 1 then
    Exit;
  if NameAt >= 0 then
  begin
    { the month's name: 26-Dec, Dec 26, 26-Dec-2026, Dec-2026 }
    var Month := Numbers[NameAt];
    var Other := Numbers[1 - NameAt];
    if Length(Numbers) = 3 then
    begin
      Numbers := [Numbers[2], Month, Other];
      AFormat := 'dd-mmm-yy';
    end
    else if Other > 31 then
    begin
      Numbers := [Other, Month, 1];
      AFormat := 'mmm-yy';
    end
    else
    begin
      Numbers := [YearOf(Date), Month, Other];
      AFormat := 'dd-mmm';
    end;
  end
  else if Length(Numbers) = 2 then
    if Numbers[0] > 1900 then
    begin
      Numbers := Numbers + [1];
      AFormat := 'mmm-yy';
    end
    else
    begin
      Numbers := [YearOf(Date), Numbers[0], Numbers[1]];
      AFormat := 'mm"월" dd"일"';
    end;
  if Numbers[0] < 100 then
    Numbers[0] := Numbers[0] + (if Numbers[0] < 30 then 2000 else 1900);
  var Day: TDateTime;
  if (Numbers[0] < 1900) or not TryEncodeDate(Numbers[0], Numbers[1], Numbers[2], Day) then
    Exit;
  AValue := SerialOf(Day);
  Result := True;
end;

{ 1 1/2, 0 3/4 }
function TryFraction(const AText: string; out AValue: Double; out AFormat: string): Boolean;
begin
  Result := False;
  var Parts := AText.Split([' ', '/']);
  if (Length(Parts) <> 3) or (Pos(' ', AText) = 0) or (Pos('/', AText) < Pos(' ', AText)) then
    Exit;
  var Whole, Above, Below: Integer;
  if not TryStrToInt(Parts[0], Whole) or not TryStrToInt(Parts[1], Above) or not TryStrToInt(Parts[2], Below) or (Whole < 0) or
    (Above < 0) or (Below <= 0) then
    Exit;
  AValue := Whole + Above / Below;
  AFormat := if Length(Parts[2]) > 1 then '# ??/??' else '# ?/?';
  Result := True;
end;

{ only 15 digits count, the others are 0 }
function CutDigits(const AText: string): string;
begin
  Result := AText;
  var Count := 0;
  for var I := 1 to Length(AText) do
  begin
    if CharInSet(AText[I], ['E', 'e']) then
      Break;
    if not CharInSet(AText[I], ['0'..'9']) or ((Count = 0) and (AText[I] = '0')) then
      Continue;
    Inc(Count);
    if Count > 15 then
      Result[I] := '0';
  end;
end;

function ReadTyped(const AText: string; out AFormat: string): TSheetValue;
begin
  AFormat := '';
  var Text := Trim(AText);
  if AText = '' then
    Exit(TSheetValue.Empty);
  if AText[1] = '''' then
    Exit(TSheetValue.OfText(Copy(AText, 2, MaxInt)));
  if SameText(Text, 'TRUE') or SameText(Text, 'FALSE') then
    Exit(TSheetValue.OfBoolean(SameText(Text, 'TRUE')));
  for var Code in [ErrorNull, ErrorDiv, ErrorValue, ErrorRef, ErrorName, ErrorNumber, ErrorMissing] do
    if SameText(Text, Code) then
      Exit(TSheetValue.OfError(Code));

  { a number: -1,234.5 (1,234) 12% ₩1,000 ₩-500 1E5 }
  var Body := Text;
  var IsNegative := False;
  var Sign := '';
  if (Length(Body) > 2) and (Body[1] = '(') and (Body[Length(Body)] = ')') then
  begin
    IsNegative := True;
    Body := Trim(Copy(Body, 2, Length(Body) - 2));
  end;
  for var Turn := 1 to 2 do
    if Body = '' then
      Break
    else if CharInSet(Body[1], ['-', '+']) and not IsNegative then
    begin
      IsNegative := Body[1] = '-';
      Body := Trim(Copy(Body, 2, MaxInt));
    end
    else if ((Body[1] = '₩') or (Body[1] = '$')) and (Sign = '') then
    begin
      Sign := Body[1];
      Body := Trim(Copy(Body, 2, MaxInt));
    end;
  var IsPercent := Body.EndsWith('%');
  if IsPercent then
    Body := Trim(Copy(Body, 1, Length(Body) - 1));
  if (Body <> '') and CharInSet(Body[1], ['0'..'9', '.']) then
  begin
    var Whole := if Pos('.', Body) = 0 then Body else Copy(Body, 1, Pos('.', Body) - 1);
    var Groups := Whole.Split([',']);
    var IsWell := True;
    for var I := 1 to High(Groups) do
      IsWell := IsWell and (Length(Groups[I]) >= 3);
    var Number: Double;
    if IsWell and TryPlainNumber(CutDigits(StringReplace(Body, ',', '', [rfReplaceAll])), Number) then
    begin
      if IsNegative then
        Number := -Number;
      { some decimals are always two }
      var HasDecimals := (Pos('.', Body) > 0) and (Pos('.', Body) < Length(Body));
      if IsPercent then
      begin
        Number := StrToFloat(PlainNumber(Number / 100), TFormatSettings.Invariant);
        AFormat := if HasDecimals then '0.00%' else '0%';
      end
      else if Sign = '$' then
        AFormat := if HasDecimals then '$#,##0.00_);[Red]($#,##0.00)' else '$#,##0_);[Red]($#,##0)'
      else if Sign <> '' then
        AFormat := if HasDecimals then WonDecimals else WonFormat
      else if Length(Groups) > 1 then
        AFormat := if HasDecimals then '#,##0.00' else '#,##0'
      else if Pos('E', UpperCase(Body)) > 0 then
        AFormat := '0.00E+00';
      Exit(TSheetValue.OfNumber(Number));
    end;
  end;

  var Day, Time: Double;
  if TryFraction(Text, Day, AFormat) or TryTime(Text, Day, AFormat) or TryDay(Text, Day, AFormat) then
    Exit(TSheetValue.OfNumber(Day));
  var Space := Pos(' ', Text);
  while Space > 0 do
  begin
    var Shown: string;
    if TryDay(Copy(Text, 1, Space - 1), Day, AFormat) and TryTime(Copy(Text, Space + 1, MaxInt), Time, Shown) and (Time < 1) then
    begin
      AFormat := 'yyyy-mm-dd h:mm';
      Exit(TSheetValue.OfNumber(Day + Time));
    end;
    Space := Pos(' ', Text, Space + 1);
  end;
  AFormat := '';
  Result := TSheetValue.OfText(AText);
end;

{ ---- the formats a file has numbers for ---- }

function BuiltInFormat(AId: Integer): string;
begin
  case AId of
    1: Result := '0';
    2: Result := '0.00';
    3: Result := '#,##0';
    4: Result := '#,##0.00';
    5: Result := '"₩"#,##0;-"₩"#,##0';
    6: Result := '"₩"#,##0;[Red]-"₩"#,##0';
    7: Result := '"₩"#,##0.00;-"₩"#,##0.00';
    8: Result := '"₩"#,##0.00;[Red]-"₩"#,##0.00';
    9: Result := '0%';
    10: Result := '0.00%';
    11: Result := '0.00E+00';
    12: Result := '# ?/?';
    13: Result := '# ??/??';
    { as Excel shows it in Korean }
    14, 27..30, 36, 50, 52, 55, 57: Result := 'yyyy-mm-dd';
    15: Result := 'd-mmm-yy';
    16: Result := 'd-mmm';
    17: Result := 'mmm-yy';
    18: Result := 'h:mm AM/PM';
    19: Result := 'h:mm:ss AM/PM';
    20: Result := 'h:mm';
    21: Result := 'h:mm:ss';
    22: Result := 'yyyy-mm-dd h:mm';
    31, 58: Result := 'yyyy"년" m"월" d"일"';
    32: Result := 'h"시" mm"분"';
    33: Result := 'h"시" mm"분" ss"초"';
    37: Result := '#,##0_);(#,##0)';
    38: Result := '#,##0_);[Red](#,##0)';
    39: Result := '#,##0.00_);(#,##0.00)';
    40: Result := '#,##0.00_);[Red](#,##0.00)';
    41: Result := '_-* #,##0_-;-* #,##0_-;_-* "-"_-;_-@_-';
    42: Result := '_-"₩"* #,##0_-;-"₩"* #,##0_-;_-"₩"* "-"_-;_-@_-';
    43: Result := '_-* #,##0.00_-;-* #,##0.00_-;_-* "-"??_-;_-@_-';
    44: Result := '_-"₩"* #,##0.00_-;-"₩"* #,##0.00_-;_-"₩"* "-"??_-;_-@_-';
    45: Result := 'mm:ss';
    46: Result := '[h]:mm:ss';
    47: Result := 'mm:ss.0';
    48: Result := '##0.0E+0';
    49: Result := '@';
  else
    Result := 'General';
  end;
end;

function BuiltInFormatId(const AFormat: string): Integer;
begin
  if (AFormat = '') or SameText(AFormat, 'General') then
    Exit(0);
  { those that are the same in every language }
  for var Id in [1, 2, 3, 4, 9, 10, 11, 12, 13, 20, 21, 45, 46, 47, 48, 49] do
    if BuiltInFormat(Id) = AFormat then
      Exit(Id);
  Result := -1;
end;

function WithDecimals(const AFormat: string; AChange: Integer): string;
begin
  var Source := if (AFormat = '') or SameText(AFormat, 'General') then '0' else AFormat;
  if IsDateFormat(Source) then
    Exit(AFormat);
  var Sections := SplitSections(Source);
  for var I := 0 to High(Sections) do
  begin
    var Text := Sections[I];
    var Quoted := False;
    var LastDigit := 0;
    var Point := 0;
    for var J := 1 to Length(Text) do
      if Text[J] = '"' then
        Quoted := not Quoted
      else if not Quoted and CharInSet(Text[J], ['0', '#', '?']) then
        LastDigit := J
      else if not Quoted and (Text[J] = '.') then
        Point := J;
    if LastDigit = 0 then
      Continue;
    if AChange > 0 then
      Insert(if Point = 0 then '.0' else '0', Text, LastDigit + 1)
    else if (Point > 0) and (LastDigit > Point) then
    begin
      Delete(Text, LastDigit, 1);
      if LastDigit - 1 = Point then
        Delete(Text, Point, 1);
    end;
    Sections[I] := Text;
  end;
  Result := string.Join(';', Sections);
end;

end.
