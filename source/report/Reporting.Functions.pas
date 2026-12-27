unit Reporting.Functions;

{ The functions of an expression beyond the first few (Reporting.Expressions has IF, ROUND, SUBSTR, DATE and their
  like): what other report tools give their users - choosing, arithmetic, text, dates, formatting, conversion.
  A null argument gives null, as in a database, unless the function is there to deal with nulls.
  Reporting.Expressions registers them with its own; nothing else calls this unit. }

interface

procedure RegisterMoreReportFunctions;

{ 12345 -> "twelve thousand three hundred forty-five" }
function NumberInEnglish(AValue: Int64): string;
{ 12345 -> 壹萬貳阡參佰肆拾伍: the numerals of a formal amount }
function NumberInHanja(AValue: Int64): string;
{ 1994 -> MCMXCIV; outside 1..3999 an empty text }
function NumberInRoman(AValue: Integer): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  System.Math,
  System.DateUtils,
  Reporting.Numbers,
  Reporting.Expressions;
{$ENDREGION}

function NumberInEnglish(AValue: Int64): string;
const
  Small: array[0..19] of string = ('zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine',
    'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen');
  Tens: array[2..9] of string = ('twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety');
  Groups: array[0..6] of string = ('', ' thousand', ' million', ' billion', ' trillion', ' quadrillion',
    ' quintillion');

  function Hundreds(APart: Integer): string;
  begin
    Result := '';
    if APart >= 100 then
    begin
      Result := Small[APart div 100] + ' hundred';
      APart := APart mod 100;
      if APart > 0 then
        Result := Result + ' ';
    end;
    if APart >= 20 then
    begin
      Result := Result + Tens[APart div 10];
      if APart mod 10 > 0 then
        Result := Result + '-' + Small[APart mod 10];
    end
    else if (APart > 0) or (Result = '') then
      Result := Result + Small[APart];
  end;

begin
  if AValue = 0 then
    Exit(Small[0]);
  if AValue < 0 then
    Exit('minus ' + NumberInEnglish(-AValue));

  Result := '';
  var Group := 0;
  while AValue > 0 do
  begin
    var Part := Integer(AValue mod 1000);
    if Part > 0 then
      Result := Hundreds(Part) + Groups[Group] + (if Result = '' then '' else ' ' + Result);
    AValue := AValue div 1000;
    Inc(Group);
  end;
end;

function NumberInHanja(AValue: Int64): string;
const
  Digits: array[1..9] of string = ('壹', '貳', '參', '肆', '伍', '陸', '柒', '捌', '玖');
  Places: array[0..3] of string = ('', '拾', '佰', '阡');
  Groups: array[0..4] of string = ('', '萬', '億', '兆', '京');
begin
  if AValue = 0 then
    Exit('零');
  if AValue < 0 then
    Exit('');

  Result := '';
  var Group := 0;
  while (AValue > 0) and (Group <= High(Groups)) do
  begin
    var Part := Integer(AValue mod 10000);
    var PartText := '';
    for var I := 0 to 3 do
    begin
      var Digit := Part mod 10;
      if Digit > 0 then
        PartText := Digits[Digit] + Places[I] + PartText;
      Part := Part div 10;
    end;
    if PartText <> '' then
      Result := PartText + Groups[Group] + Result;
    AValue := AValue div 10000;
    Inc(Group);
  end;
end;

function NumberInRoman(AValue: Integer): string;
const
  Values: array[0..12] of Integer = (1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1);
  Letters: array[0..12] of string = ('M', 'CM', 'D', 'CD', 'C', 'XC', 'L', 'XL', 'X', 'IX', 'V', 'IV', 'I');
begin
  Result := '';
  if (AValue < 1) or (AValue > 3999) then
    Exit;
  for var I := 0 to High(Values) do
    while AValue >= Values[I] do
    begin
      Result := Result + Letters[I];
      Dec(AValue, Values[I]);
    end;
end;

{ 123456789 -> 1억2345만6789: the figures with the names of the ten-thousands, without gaps or commas - nothing
  can be written in }
function NumberInKoreanUnits(AValue: Int64): string;
const
  Groups: array[0..4] of string = ('', '만', '억', '조', '경');
begin
  if AValue = 0 then
    Exit('0');
  if AValue < 0 then
    Exit('-' + NumberInKoreanUnits(-AValue));

  Result := '';
  var Group := 0;
  while (AValue > 0) and (Group <= High(Groups)) do
  begin
    var Part := Integer(AValue mod 10000);
    if Part > 0 then
      Result := IntToStr(Part) + Groups[Group] + Result;
    AValue := AValue div 10000;
    Inc(Group);
  end;
end;

{ 1234.5 -> one thousand two hundred thirty-four dollars and fifty cents; the units as given, in the singular }
function MoneyInEnglish(const AValue: Variant; const AMajor, AMinor: string): string;

  function Counted(ACount: Int64; const AUnit: string): string;
  begin
    Result := NumberInEnglish(ACount) + ' ' + AUnit + (if (ACount = 1) or (AUnit = '') then '' else 's');
  end;

begin
  var Cents: Int64 := if ReportValueIsExact(AValue) then
    Abs(ReportWholeOf(ReportRounded(ReportExactOf(AValue) * 100, 0, rrHalfUp))) else Round(Abs(Double(AValue)) * 100);
  Result := Counted(Cents div 100, AMajor);
  if (Cents mod 100 > 0) and (AMinor <> '') then
    Result := Result + ' and ' + Counted(Cents mod 100, AMinor);
  if AValue < 0 then
    Result := 'minus ' + Result;
end;

{ 1 -> A, 26 -> Z, 27 -> AA }
function NumberInLetters(AValue: Integer): string;
begin
  Result := '';
  while AValue > 0 do
  begin
    Dec(AValue);
    Result := Chr(Ord('A') + AValue mod 26) + Result;
    AValue := AValue div 26;
  end;
end;

function AnyNull(const AArguments: TArray<Variant>): Boolean;
begin
  Result := False;
  for var Argument in AArguments do
    Result := Result or ReportValueIsNull(Argument);
end;

function NumberAt(const AArguments: TArray<Variant>; APlace: Integer; ADefault: Double = 0): Double;
begin
  Result := if (APlace < Length(AArguments)) and not ReportValueIsNull(AArguments[APlace]) then
    Double(ReportNumberOf(AArguments[APlace])) else ADefault;
end;

{ with all its digits; null is 0 }
function ValueAt(const AArguments: TArray<Variant>; APlace: Integer): Variant;
begin
  Result := ReportNumberOf(AArguments[APlace]);
  if ReportValueIsNull(Result) then
    Result := 0;
end;

function IsExactAt(const AArguments: TArray<Variant>; APlace: Integer): Boolean;
begin
  Result := ReportValueIsExact(ValueAt(AArguments, APlace));
end;

function WholeAt(const AArguments: TArray<Variant>; APlace: Integer; ADefault: Integer = 0): Integer;
begin
  Result := Trunc(NumberAt(AArguments, APlace, ADefault));
end;

function TextAt(const AArguments: TArray<Variant>; APlace: Integer; const ADefault: string = ''): string;
begin
  Result := if APlace < Length(AArguments) then VarToStr(AArguments[APlace]) else ADefault;
end;

{ a whole number stays one: 3 and not 3.0 in a text }
function NumberValue(AValue: Double): Variant;
begin
  Result := if (Frac(AValue) = 0) and (Abs(AValue) < 9.0e18) then Variant(Int64(Trunc(AValue))) else Variant(AValue);
end;

function IsNumberText(const AValue: Variant): Boolean;
begin
  if ReportValueIsNull(AValue) then
    Exit(False);
  if VarIsStr(AValue) then
  begin
    var Number: Variant;
    Exit(TryReportNumber(VarToStr(AValue), Number));
  end;
  Result := VarIsNumeric(AValue);
end;

function IsDateText(const AValue: Variant): Boolean;
begin
  if ReportValueIsNull(AValue) then
    Exit(False);
  if VarType(AValue) = varDate then
    Exit(True);
  if not VarIsStr(AValue) then
    Exit(False);
  try
    ReportDateOf(AValue);
    Result := True;
  except
    on Exception do
      Result := False;
  end;
end;

{ by the calendar: the 24th to the 24th is a month, to the 23rd is not yet. (The run-time library's MonthsBetween
  divides the days by an average month and is a month short on the very day) }
function WholeMonths(const AFirst, ALast: TDateTime): Int64;
begin
  Result := (YearOf(ALast) - YearOf(AFirst)) * 12 + MonthOf(ALast) - MonthOf(AFirst);
  if (DayOf(ALast) < DayOf(AFirst)) or (DayOf(ALast) = DayOf(AFirst)) and (Frac(ALast) < Frac(AFirst)) then
    Dec(Result);
end;

{ whole units from AFrom to ATo: y m d h n s, w for weeks }
function DateDistance(const AFrom, ATo: TDateTime; const AUnit: string): Int64;
begin
  var Sign: Int64 := if ATo >= AFrom then 1 else -1;
  var First := if Sign > 0 then AFrom else ATo;
  var Last := if Sign > 0 then ATo else AFrom;
  var Letter: Char := if AUnit = '' then 'd' else LowerCase(AUnit)[1];
  case Letter of
    'y': Result := WholeMonths(First, Last) div 12;
    'm': Result := WholeMonths(First, Last);
    'w': Result := WeeksBetween(First, Last);
    'h': Result := HoursBetween(First, Last);
    'n': Result := MinutesBetween(First, Last);
    's': Result := SecondsBetween(First, Last);
  else
    { days by the calendar, not by 24 hours: yesterday evening to this morning is one }
    Result := Trunc(Last) - Trunc(First);
  end;
  Result := Result * Sign;
end;

function PadText(const AText: string; ALength: Integer; const AFill: string; ALeft: Boolean): string;
begin
  Result := AText;
  var Fill := if AFill = '' then ' ' else AFill;
  while Length(Result) < ALength do
    Result := if ALeft then Fill + Result else Result + Fill;
  { a fill of several letters may have gone past }
  if (Length(Result) > ALength) and (Length(AText) < ALength) then
    Result := if ALeft then Copy(Result, Length(Result) - ALength + 1, ALength) else Copy(Result, 1, ALength);
end;

function TitleCase(const AText: string): string;
begin
  Result := AText.ToLower;
  var AtStart := True;
  for var I := 1 to Length(Result) do
  begin
    if AtStart then
      Result[I] := UpCase(Result[I]);
    AtStart := CharInSet(Result[I], [' ', #9, #10, #13, '-', '(', '/']);
  end;
end;

function Grouped(const AValue: Variant; ADigits: Integer): string;
begin
  Result := FormatReportNumber(AValue, '#,##0' + (if ADigits > 0 then '.' + StringOfChar('0', ADigits) else ''));
end;

type
  TNumberFunction = reference to function(AValue: Double): Double;
  TDateFunction = reference to function(const AValue: TDateTime): Variant;
  TTextFunction = reference to function(const AText: string): Variant;

{ one argument of a kind, null for null }
procedure Number(const AName: string; const ABody: TNumberFunction);
begin
  RegisterReportFunction(AName, 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then Null else NumberValue(ABody(Double(ReportNumberOf(A[0]))));
    end, fkNumber, AName + '(number)');
end;

procedure DatePart(const AName: string; const ABody: TDateFunction);
begin
  RegisterReportFunction(AName, 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then Null else ABody(ReportDateOf(A[0]));
    end, fkDate, AName + '(date)');
end;

procedure TextPart(const AName: string; const ABody: TTextFunction);
begin
  RegisterReportFunction(AName, 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := ABody(VarToStr(A[0]));
    end, fkText, AName + '(text)');
end;

procedure DateAdd(const AName, AUnit: string; const ABody: TFunc<TDateTime, Integer, TDateTime>);
begin
  RegisterReportFunction(AName, 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if AnyNull(A) then Null else VarFromDateTime(ABody(ReportDateOf(A[0]), WholeAt(A, 1)));
    end, fkDate, AName + '(date, ' + AUnit + ')');
end;

procedure RegisterLogic;
begin
  { CHOOSE(2, 'a', 'b', 'c') -> b }
  RegisterReportFunction('CHOOSE', 2, 255,
    function(const A: TArray<Variant>): Variant
    begin
      var Place := WholeAt(A, 0);
      Result := if (Place >= 1) and (Place < Length(A)) then A[Place] else Null;
    end, fkLogic, 'CHOOSE(index, value1, value2, ...)');
  { the value after the first condition that holds; a last one without a condition is the default }
  RegisterReportFunction('SWITCH', 2, 255,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Null;
      var Place := 0;
      while Place + 1 < Length(A) do
      begin
        if ReportValueIsTrue(A[Place]) then
          Exit(A[Place + 1]);
        Inc(Place, 2);
      end;
      if Place < Length(A) then
        Result := A[Place];
    end, fkLogic, 'SWITCH(condition1, value1, condition2, value2, ..., default)');
  { DECODE(code, 1, 'one', 2, 'two', 'other') }
  RegisterReportFunction('DECODE', 3, 255,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Null;
      var Place := 1;
      while Place + 1 < Length(A) do
      begin
        if CompareReportValues(A[0], A[Place]) = 0 then
          Exit(A[Place + 1]);
        Inc(Place, 2);
      end;
      if Place < Length(A) then
        Result := A[Place];
    end, fkLogic, 'DECODE(value, key1, result1, key2, result2, ..., default)');
  RegisterReportFunction('COALESCE', 1, 255,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Null;
      for var Argument in A do
        if not ReportValueIsNull(Argument) then
          Exit(Argument);
    end, fkLogic, 'COALESCE(value1, value2, ...)');
  RegisterReportFunction('NULLIF', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if CompareReportValues(A[0], A[1]) = 0 then Null else A[0];
    end, fkLogic, 'NULLIF(value, other)');
  RegisterReportFunction('BETWEEN', 3, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := not AnyNull(A) and (CompareReportValues(A[0], A[1]) >= 0) and (CompareReportValues(A[0], A[2]) <= 0);
    end, fkLogic, 'BETWEEN(value, low, high)');
  RegisterReportFunction('INLIST', 2, 255,
    function(const A: TArray<Variant>): Variant
    begin
      Result := False;
      for var I := 1 to High(A) do
        if CompareReportValues(A[0], A[I]) = 0 then
          Exit(True);
    end, fkLogic, 'INLIST(value, item1, item2, ...)');
  { null, or a text of nothing but spaces }
  RegisterReportFunction('ISEMPTY', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := ReportValueIsNull(A[0]) or (Trim(VarToStr(A[0])) = '');
    end, fkLogic, 'ISEMPTY(value)');
  RegisterReportFunction('ISNUMBER', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := IsNumberText(A[0]);
    end, fkLogic, 'ISNUMBER(value)');
  RegisterReportFunction('ISDATE', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := IsDateText(A[0]);
    end, fkLogic, 'ISDATE(value)');
  RegisterReportFunction('ALLOF', 1, 255,
    function(const A: TArray<Variant>): Variant
    begin
      Result := True;
      for var Argument in A do
        if not ReportValueIsTrue(Argument) then
          Exit(False);
    end, fkLogic, 'ALLOF(condition1, condition2, ...)');
  RegisterReportFunction('ANYOF', 1, 255,
    function(const A: TArray<Variant>): Variant
    begin
      Result := False;
      for var Argument in A do
        if ReportValueIsTrue(Argument) then
          Exit(True);
    end, fkLogic, 'ANYOF(condition1, condition2, ...)');
end;

procedure RegisterNumbers;

  procedure Scaled(const AName: string; ARounding: TReportRounding; const ABody: TNumberFunction);
  begin
    RegisterReportFunction(AName, 1, 2,
      function(const A: TArray<Variant>): Variant
      begin
        if ReportValueIsNull(A[0]) then
          Exit(Null);
        if IsExactAt(A, 0) then
          Exit(ReportRounded(ValueAt(A, 0), WholeAt(A, 1), ARounding));
        var Factor: Double := Power(10, WholeAt(A, 1));
        { through 12 digits: 1.1 * 100 is not 110.00000000000001 }
        Result := NumberValue(ABody(RoundTo(NumberAt(A, 0) * Factor, -9)) / Factor);
      end, fkNumber, AName + '(number, digits)');
  end;

begin
  Scaled('CEILING', rrCeiling, function(AValue: Double): Double begin Result := Ceil(AValue); end);
  Scaled('FLOOR', rrFloor, function(AValue: Double): Double begin Result := Floor(AValue); end);
  { away from zero and towards it, as a spreadsheet's }
  Scaled('ROUNDUP', rrUp,
    function(AValue: Double): Double
    begin
      Result := if AValue >= 0 then Ceil(AValue) else Floor(AValue);
    end);
  Scaled('ROUNDDOWN', rrDown, function(AValue: Double): Double begin Result := Int(AValue); end);

  RegisterReportFunction('INT', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then Null else
        (if IsExactAt(A, 0) then ReportRounded(ValueAt(A, 0), 0, rrFloor) else NumberValue(Floor(NumberAt(A, 0))));
    end, fkNumber, 'INT(number)');
  Number('SIGN', function(AValue: Double): Double begin Result := Sign(AValue); end);
  Number('SQRT', function(AValue: Double): Double begin Result := Sqrt(AValue); end);
  Number('EXP', function(AValue: Double): Double begin Result := Exp(AValue); end);
  Number('LN', function(AValue: Double): Double begin Result := Ln(AValue); end);
  Number('LOG10', function(AValue: Double): Double begin Result := Log10(AValue); end);
  Number('SIN', function(AValue: Double): Double begin Result := Sin(AValue); end);
  Number('COS', function(AValue: Double): Double begin Result := Cos(AValue); end);
  Number('TAN', function(AValue: Double): Double begin Result := Tan(AValue); end);
  Number('ASIN', function(AValue: Double): Double begin Result := ArcSin(AValue); end);
  Number('ACOS', function(AValue: Double): Double begin Result := ArcCos(AValue); end);
  Number('ATAN', function(AValue: Double): Double begin Result := ArcTan(AValue); end);
  Number('DEGREES', function(AValue: Double): Double begin Result := RadToDeg(AValue); end);
  Number('RADIANS', function(AValue: Double): Double begin Result := DegToRad(AValue); end);

  RegisterReportFunction('PI', 0, 0,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Double(Pi);
    end, fkNumber, 'PI()');
  RegisterReportFunction('POWER', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if AnyNull(A) then Null else NumberValue(Power(NumberAt(A, 0), NumberAt(A, 1)));
    end, fkNumber, 'POWER(number, exponent)');
  RegisterReportFunction('LOG', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if AnyNull(A) then Null else NumberValue(LogN(NumberAt(A, 1, 10), NumberAt(A, 0)));
    end, fkNumber, 'LOG(number, base)');
  { the remainder has the divisor's sign, as a spreadsheet's; by zero: null }
  RegisterReportFunction('MOD', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      if AnyNull(A) or (NumberAt(A, 1) = 0) then
        Exit(Null);
      if IsExactAt(A, 0) or IsExactAt(A, 1) then
        Exit(ValueAt(A, 0) - ValueAt(A, 1) * ReportQuotient(ValueAt(A, 0), ValueAt(A, 1), rrFloor));
      var Divisor := NumberAt(A, 1);
      Result := NumberValue(NumberAt(A, 0) - Divisor * Floor(NumberAt(A, 0) / Divisor));
    end, fkNumber, 'MOD(number, divisor)');
  RegisterReportFunction('DIV', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      if AnyNull(A) or (NumberAt(A, 1) = 0) then
        Exit(Null);
      Result := if IsExactAt(A, 0) or IsExactAt(A, 1) then ReportQuotient(ValueAt(A, 0), ValueAt(A, 1), rrDown) else
        NumberValue(Int(NumberAt(A, 0) / NumberAt(A, 1)));
    end, fkNumber, 'DIV(number, divisor)');
  { a division that does not stop the report: by zero or by null the default (null without one) }
  RegisterReportFunction('SAFEDIV', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      if ReportValueIsNull(A[0]) or ReportValueIsNull(A[1]) or (NumberAt(A, 1) = 0) then
        Exit(if Length(A) > 2 then A[2] else Null);
      Result := ReportDivided(ValueAt(A, 0), ValueAt(A, 1));
    end, fkNumber, 'SAFEDIV(number, divisor, default)');
  { PERCENT(30, 120) -> 25 }
  RegisterReportFunction('PERCENT', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      if ReportValueIsNull(A[0]) or ReportValueIsNull(A[1]) or (NumberAt(A, 1) = 0) then
        Exit(Null);
      Result := NumberValue(RoundTo(NumberAt(A, 0) / NumberAt(A, 1) * 100, -WholeAt(A, 2, 2)));
    end, fkNumber, 'PERCENT(part, whole, digits)');
  { of the arguments: MAX and MIN are the totals of rows }
  RegisterReportFunction('MAXIMUM', 1, 255,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Null;
      for var Argument in A do
        if not ReportValueIsNull(Argument) and (ReportValueIsNull(Result) or
          (CompareReportValues(Argument, Result) > 0)) then
          Result := Argument;
    end, fkNumber, 'MAXIMUM(value1, value2, ...)');
  RegisterReportFunction('MINIMUM', 1, 255,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Null;
      for var Argument in A do
        if not ReportValueIsNull(Argument) and (ReportValueIsNull(Result) or
          (CompareReportValues(Argument, Result) < 0)) then
          Result := Argument;
    end, fkNumber, 'MINIMUM(value1, value2, ...)');
end;

procedure RegisterTexts;
begin
  TextPart('LTRIM', function(const AText: string): Variant begin Result := TrimLeft(AText); end);
  TextPart('RTRIM', function(const AText: string): Variant begin Result := TrimRight(AText); end);
  TextPart('PROPER', function(const AText: string): Variant begin Result := TitleCase(AText); end);
  TextPart('REVERSE',
    function(const AText: string): Variant
    begin
      var Turned := '';
      for var Letter in AText do
        Turned := Letter + Turned;
      Result := Turned;
    end);
  { the code of the first letter; of no text: null }
  TextPart('ASC',
    function(const AText: string): Variant
    begin
      Result := if AText = '' then Null else Variant(Int64(Ord(AText[1])));
    end);

  RegisterReportFunction('LEFT', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Copy(TextAt(A, 0), 1, WholeAt(A, 1));
    end, fkText, 'LEFT(text, count)');
  RegisterReportFunction('RIGHT', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      var Text := TextAt(A, 0);
      var Count := Min(Max(WholeAt(A, 1), 0), Length(Text));
      Result := Copy(Text, Length(Text) - Count + 1, Count);
    end, fkText, 'RIGHT(text, count)');
  RegisterReportFunction('MID', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Copy(TextAt(A, 0), WholeAt(A, 1), if Length(A) > 2 then WholeAt(A, 2) else MaxInt);
    end, fkText, 'MID(text, first, count)');
  { where the part begins, from 1; 0: not there }
  RegisterReportFunction('INSTR', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Int64(Pos(TextAt(A, 1), TextAt(A, 0), Max(WholeAt(A, 2, 1), 1)));
    end, fkText, 'INSTR(text, part, from)');
  RegisterReportFunction('STARTSWITH', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := TextAt(A, 0).StartsWith(TextAt(A, 1));
    end, fkText, 'STARTSWITH(text, part)');
  RegisterReportFunction('ENDSWITH', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := TextAt(A, 0).EndsWith(TextAt(A, 1));
    end, fkText, 'ENDSWITH(text, part)');
  RegisterReportFunction('LPAD', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := PadText(TextAt(A, 0), WholeAt(A, 1), TextAt(A, 2, ' '), True);
    end, fkText, 'LPAD(text, length, fill)');
  RegisterReportFunction('RPAD', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := PadText(TextAt(A, 0), WholeAt(A, 1), TextAt(A, 2, ' '), False);
    end, fkText, 'RPAD(text, length, fill)');
  RegisterReportFunction('REPEAT', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      var Text := '';
      { no report needs a text of millions }
      for var I := 1 to Min(WholeAt(A, 1), 10000) do
        Text := Text + TextAt(A, 0);
      Result := Text;
    end, fkText, 'REPEAT(text, count)');
  RegisterReportFunction('SPACE', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := StringOfChar(' ', Min(Max(WholeAt(A, 0), 0), 10000));
    end, fkText, 'SPACE(count)');
  RegisterReportFunction('CONCAT', 1, 255,
    function(const A: TArray<Variant>): Variant
    begin
      var Text := '';
      for var Argument in A do
        Text := Text + VarToStr(Argument);
      Result := Text;
    end, fkText, 'CONCAT(text1, text2, ...)');
  { the parts that are not empty with the separator between them: an address of parts that may be missing }
  RegisterReportFunction('JOIN', 2, 255,
    function(const A: TArray<Variant>): Variant
    begin
      var Text := '';
      for var I := 1 to High(A) do
      begin
        var Part := Trim(VarToStr(A[I]));
        if Part = '' then
          Continue;
        if Text <> '' then
          Text := Text + TextAt(A, 0);
        Text := Text + Part;
      end;
      Result := Text;
    end, fkText, 'JOIN(separator, text1, text2, ...)');
  RegisterReportFunction('INSERT', 3, 3,
    function(const A: TArray<Variant>): Variant
    begin
      var Text := TextAt(A, 0);
      Insert(TextAt(A, 2), Text, Max(WholeAt(A, 1), 1));
      Result := Text;
    end, fkText, 'INSERT(text, at, part)');
  RegisterReportFunction('REMOVE', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      var Text := TextAt(A, 0);
      Delete(Text, Max(WholeAt(A, 1), 1), if Length(A) > 2 then WholeAt(A, 2) else MaxInt);
      Result := Text;
    end, fkText, 'REMOVE(text, first, count)');
  { MASK('900101-1234567', 9) -> 900101-1******: the letters from a place on are hidden }
  RegisterReportFunction('MASK', 2, 4,
    function(const A: TArray<Variant>): Variant
    begin
      var Text := TextAt(A, 0);
      var First := Max(WholeAt(A, 1), 1);
      var Last := if (Length(A) > 2) and not ReportValueIsNull(A[2]) then First + WholeAt(A, 2) - 1 else MaxInt;
      var Cover := TextAt(A, 3, '*');
      if Cover = '' then
        Cover := '*';
      for var I := First to Min(Last, Length(Text)) do
        Text[I] := Cover[1];
      Result := Text;
    end, fkText, 'MASK(text, first, count, letter)');
  RegisterReportFunction('CHR', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else string(Chr(WholeAt(A, 0)));
    end, fkText, 'CHR(code)');
  RegisterReportFunction('NEWLINE', 0, 0,
    function(const A: TArray<Variant>): Variant
    begin
      Result := string(#10);
    end, fkText, 'NEWLINE()');
  { how often the part is in the text }
  RegisterReportFunction('OCCURS', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      var Count: Int64 := 0;
      var Part := TextAt(A, 1);
      if Part <> '' then
      begin
        var Place := Pos(Part, TextAt(A, 0));
        while Place > 0 do
        begin
          Inc(Count);
          Place := Pos(Part, TextAt(A, 0), Place + Length(Part));
        end;
      end;
      Result := Count;
    end, fkText, 'OCCURS(text, part)');
  { WORD('a,b,c', 2, ',') -> b }
  RegisterReportFunction('WORD', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      var Parts := TextAt(A, 0).Split([TextAt(A, 2, ' ')]);
      var Place := WholeAt(A, 1);
      Result := if (Place >= 1) and (Place <= Length(Parts)) then Parts[Place - 1] else '';
    end, fkText, 'WORD(text, index, separator)');
end;

procedure RegisterDates;
const
  KoreanDays: array[1..7] of string = ('일', '월', '화', '수', '목', '금', '토');
begin
  DateAdd('ADDMONTHS', 'months', function(ADate: TDateTime; ACount: Integer): TDateTime begin Result := IncMonth(ADate, ACount); end);
  DateAdd('ADDYEARS', 'years', function(ADate: TDateTime; ACount: Integer): TDateTime begin Result := IncMonth(ADate, ACount * 12); end);
  DateAdd('ADDWEEKS', 'weeks', function(ADate: TDateTime; ACount: Integer): TDateTime begin Result := ADate + ACount * 7; end);
  DateAdd('ADDHOURS', 'hours', function(ADate: TDateTime; ACount: Integer): TDateTime begin Result := IncHour(ADate, ACount); end);
  DateAdd('ADDMINUTES', 'minutes', function(ADate: TDateTime; ACount: Integer): TDateTime begin Result := IncMinute(ADate, ACount); end);
  DateAdd('ADDSECONDS', 'seconds', function(ADate: TDateTime; ACount: Integer): TDateTime begin Result := IncSecond(ADate, ACount); end);

  DatePart('HOUR', function(const ADate: TDateTime): Variant begin Result := Int64(HourOf(ADate)); end);
  DatePart('MINUTE', function(const ADate: TDateTime): Variant begin Result := Int64(MinuteOf(ADate)); end);
  DatePart('SECOND', function(const ADate: TDateTime): Variant begin Result := Int64(SecondOf(ADate)); end);
  { 1 Sunday .. 7 Saturday }
  DatePart('DAYOFWEEK', function(const ADate: TDateTime): Variant begin Result := Int64(DayOfWeek(ADate)); end);
  DatePart('DAYOFYEAR', function(const ADate: TDateTime): Variant begin Result := Int64(DayOfTheYear(ADate)); end);
  { ISO 8601: the week of the year's first Thursday is 1 }
  DatePart('WEEK', function(const ADate: TDateTime): Variant begin Result := Int64(WeekOfTheYear(ADate)); end);
  DatePart('QUARTER', function(const ADate: TDateTime): Variant begin Result := Int64((MonthOf(ADate) + 2) div 3); end);
  DatePart('DAYSINMONTH', function(const ADate: TDateTime): Variant begin Result := Int64(DaysInMonth(ADate)); end);
  DatePart('ISLEAPYEAR', function(const ADate: TDateTime): Variant begin Result := IsLeapYear(YearOf(ADate)); end);
  DatePart('FIRSTDAY', function(const ADate: TDateTime): Variant begin Result := VarFromDateTime(StartOfTheMonth(ADate)); end);
  DatePart('LASTDAY', function(const ADate: TDateTime): Variant begin Result := VarFromDateTime(Trunc(EndOfTheMonth(ADate))); end);
  DatePart('FIRSTDAYOFYEAR', function(const ADate: TDateTime): Variant begin Result := VarFromDateTime(StartOfTheYear(ADate)); end);
  DatePart('LASTDAYOFYEAR', function(const ADate: TDateTime): Variant begin Result := VarFromDateTime(Trunc(EndOfTheYear(ADate))); end);
  DatePart('DATEONLY', function(const ADate: TDateTime): Variant begin Result := VarFromDateTime(Trunc(ADate)); end);
  DatePart('TIMEONLY', function(const ADate: TDateTime): Variant begin Result := VarFromDateTime(Frac(ADate)); end);
  { as the machine names them }
  DatePart('MONTHNAME', function(const ADate: TDateTime): Variant begin Result := FormatSettings.LongMonthNames[MonthOf(ADate)]; end);
  DatePart('DAYNAME', function(const ADate: TDateTime): Variant begin Result := FormatSettings.LongDayNames[DayOfWeek(ADate)]; end);
  { 월 화 수: the day of the week in one letter }
  DatePart('KOREANDAY', function(const ADate: TDateTime): Variant begin Result := KoreanDays[DayOfWeek(ADate)]; end);

  { DATEDIFF(from, to, 'm'): whole units, y m w d h n s; days without one }
  RegisterReportFunction('DATEDIFF', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) or ReportValueIsNull(A[1]) then Null else
        Variant(DateDistance(ReportDateOf(A[0]), ReportDateOf(A[1]), TextAt(A, 2, 'd')));
    end, fkDate, 'DATEDIFF(from, to, unit)');
  RegisterReportFunction('DAYSBETWEEN', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if AnyNull(A) then Null else Variant(DateDistance(ReportDateOf(A[0]), ReportDateOf(A[1]), 'd'));
    end, fkDate, 'DAYSBETWEEN(from, to)');
  RegisterReportFunction('MONTHSBETWEEN', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if AnyNull(A) then Null else Variant(DateDistance(ReportDateOf(A[0]), ReportDateOf(A[1]), 'm'));
    end, fkDate, 'MONTHSBETWEEN(from, to)');
  RegisterReportFunction('YEARSBETWEEN', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if AnyNull(A) then Null else Variant(DateDistance(ReportDateOf(A[0]), ReportDateOf(A[1]), 'y'));
    end, fkDate, 'YEARSBETWEEN(from, to)');
  { full years since the birthday, on a day (today without one) }
  RegisterReportFunction('AGE', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      if ReportValueIsNull(A[0]) then
        Exit(Null);
      var Birth := Trunc(ReportDateOf(A[0]));
      var Day: TDateTime := if (Length(A) > 1) and not ReportValueIsNull(A[1]) then Trunc(ReportDateOf(A[1])) else
        Date;
      var Years: Int64 := YearOf(Day) - YearOf(Birth);
      if (MonthOf(Day) < MonthOf(Birth)) or (MonthOf(Day) = MonthOf(Birth)) and (DayOf(Day) < DayOf(Birth)) then
        Dec(Years);
      Result := Years;
    end, fkDate, 'AGE(birthday, on)');
  RegisterReportFunction('TIME', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if AnyNull(A) then Null else VarFromDateTime(EncodeTime(WholeAt(A, 0), WholeAt(A, 1), WholeAt(A, 2), 0));
    end, fkDate, 'TIME(hour, minute, second)');
  { the last day of the month so many months on: EOMONTH(day, 0) is this month's }
  RegisterReportFunction('EOMONTH', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then Null else
        VarFromDateTime(Trunc(EndOfTheMonth(IncMonth(ReportDateOf(A[0]), WholeAt(A, 1)))));
    end, fkDate, 'EOMONTH(date, months)');
end;

procedure RegisterFormats;
begin
  RegisterReportFunction('FORMATNUMBER', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else Grouped(ValueAt(A, 0), WholeAt(A, 1));
    end, fkFormat, 'FORMATNUMBER(number, digits)');
  { with the machine's sign of money }
  RegisterReportFunction('FORMATCURRENCY', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else
        FormatSettings.CurrencyString + Grouped(ValueAt(A, 0), WholeAt(A, 1, FormatSettings.CurrencyDecimals));
    end, fkFormat, 'FORMATCURRENCY(number, digits)');
  { 0.256 -> 25.6% }
  RegisterReportFunction('FORMATPERCENT', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else Grouped(ValueAt(A, 0) * 100, WholeAt(A, 1)) + '%';
    end, fkFormat, 'FORMATPERCENT(number, digits)');
  RegisterReportFunction('FORMATDATE', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else
        FormatReportValue(VarFromDateTime(ReportDateOf(A[0])), TextAt(A, 1, 'yyyy-mm-dd'));
    end, fkFormat, 'FORMATDATE(date, format)');
end;

procedure RegisterConversions;
begin
  { a text's number; what is none is null, not an error }
  RegisterReportFunction('TONUMBER', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      if IsNumberText(A[0]) then
        Exit(ReportNumberOf(A[0]));
      { "1,234.50" as people write it }
      var Text := StringReplace(Trim(VarToStr(A[0])), ',', '', [rfReplaceAll]);
      var Number: Variant;
      Result := if TryReportNumber(Text, Number) then (if ReportValueIsExact(Number) then Number else NumberValue(Number))
        else (if Length(A) > 1 then A[1] else Null);
    end, fkConvert, 'TONUMBER(value, default)');
  RegisterReportFunction('TOINT', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if IsNumberText(A[0]) then Variant(ReportWholeOf(ReportNumberOf(A[0]))) else Null;
    end, fkConvert, 'TOINT(value)');
  RegisterReportFunction('TOTEXT', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if Length(A) > 1 then FormatReportValue(A[0], TextAt(A, 1)) else VarToStr(A[0]);
    end, fkConvert, 'TOTEXT(value, format)');
  RegisterReportFunction('TOBOOL', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := ReportValueIsTrue(A[0]);
    end, fkConvert, 'TOBOOL(value)');
  { what is no date is null }
  RegisterReportFunction('TODATE', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if IsDateText(A[0]) then VarFromDateTime(ReportDateOf(A[0])) else Null;
    end, fkConvert, 'TODATE(value)');
  RegisterReportFunction('TOROMAN', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else NumberInRoman(WholeAt(A, 0));
    end, fkConvert, 'TOROMAN(number)');
  RegisterReportFunction('TOLETTERS', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else NumberInLetters(WholeAt(A, 0));
    end, fkConvert, 'TOLETTERS(number)');
  RegisterReportFunction('TOWORDS', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else NumberInEnglish(ReportWholeOf(ValueAt(A, 0)));
    end, fkConvert, 'TOWORDS(number)');
  RegisterReportFunction('HEX', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else IntToHex(ReportWholeOf(ValueAt(A, 0)), Max(WholeAt(A, 1, 1), 1));
    end, fkConvert, 'HEX(number, digits)');
  { 금일만이천원: without a gap, so that nothing can be written in }
  RegisterReportFunction('KOREANWON', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else '금' + NumberInKorean(ReportWholeOf(ValueAt(A, 0))) + '원';
    end, fkConvert, 'KOREANWON(number)');
  { 일금일만이천원정: as a receipt or a contract writes it, without a gap a figure could be written into. The words
    before and after may be given }
  RegisterReportFunction('KOREANMONEY', 1, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else
        TextAt(A, 1, '일금') + NumberInKorean(ReportWholeOf(ValueAt(A, 0))) + TextAt(A, 2, '원정');
    end, fkConvert, 'KOREANMONEY(number, before, after)');
  { 金壹萬貳阡원整 }
  RegisterReportFunction('HANJAMONEY', 1, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else
        TextAt(A, 1, '金') + NumberInHanja(ReportWholeOf(ValueAt(A, 0))) + TextAt(A, 2, '원整');
    end, fkConvert, 'HANJAMONEY(number, before, after)');
  { 1억2345만6789 }
  RegisterReportFunction('KOREANUNIT', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else NumberInKoreanUnits(ReportWholeOf(ValueAt(A, 0)));
    end, fkConvert, 'KOREANUNIT(number)');
  { 12,000원 }
  RegisterReportFunction('WON', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else Grouped(ValueAt(A, 0), 0) + TextAt(A, 1, '원');
    end, fkConvert, 'WON(number, unit)');
  { ₩1,230,000.-: the sign before and the stroke after close the figure on both sides }
  RegisterReportFunction('WONSIGN', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else TextAt(A, 1, #$20A9) + Grouped(ValueAt(A, 0), 0) + '.-';
    end, fkConvert, 'WONSIGN(number, sign)');
  { twelve dollars and fifty cents; the units in the singular, dollar and cent without them }
  RegisterReportFunction('MONEYWORDS', 1, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else
        MoneyInEnglish(ValueAt(A, 0), TextAt(A, 1, 'dollar'), TextAt(A, 2, 'cent'));
    end, fkConvert, 'MONEYWORDS(number, major, minor)');
  RegisterReportFunction('HANJA', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else NumberInHanja(ReportWholeOf(ValueAt(A, 0)));
    end, fkConvert, 'HANJA(number)');
end;

procedure RegisterMoreReportFunctions;
begin
  RegisterLogic;
  RegisterNumbers;
  RegisterTexts;
  RegisterDates;
  RegisterFormats;
  RegisterConversions;
end;

end.
