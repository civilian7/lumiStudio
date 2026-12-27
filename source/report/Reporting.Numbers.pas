unit Reporting.Numbers;

{ Numbers of more digits than a Double keeps. An amount of a NUMERIC column is a Currency or a TBcd, and stays one
  through the sums, the rounding and the words of a report; a Double is fifteen digits. Reporting.Expressions and its
  functions calculate with these, and what writes values (Excel, a file of pages) asks here how many digits there are. }

interface

{$REGION 'uses'}
uses
  Data.FmtBcd;
{$ENDREGION}

type
  { half away from zero; away from zero; towards zero; to the higher number; to the lower number }
  TReportRounding = (rrHalfUp, rrUp, rrDown, rrCeiling, rrFloor);

{ A number whose digits all count: Currency, TBcd, and a whole number a Double could not keep }
function ReportValueIsExact(const AValue: Variant): Boolean;
{ An exact number that has more than fifteen digits: a Double, a script and a cell of Excel would change the last ones }
function ReportValueIsLong(const AValue: Variant): Boolean;
{ With all its digits and a point, without zeros at the end: 12345678901234567.8 }
function ReportNumberText(const AValue: Variant): string;
function ReportDecimalOf(const AValue: Variant): TBcd;
{ The number as a TBcd in a Variant }
function ReportExactOf(const AValue: Variant): Variant;
{ A text's number; one of more than fifteen digits keeps them }
function TryReportNumber(const AText: string; out ANumber: Variant): Boolean;
{ FormatFloat with all the digits; an exact number's halves go up, as ROUND's do: 1.005 is 1.01 }
function FormatReportNumber(const AValue: Variant; const AFormat: string): string;
{ The whole part; raises when it is more than an Int64 }
function ReportWholeOf(const AValue: Variant): Int64;
{ ADigits after the point, before it when negative: -3 is thousands }
function ReportRounded(const AValue: Variant; ADigits: Integer; ARounding: TReportRounding): Variant;
{ A Double where that is right to four places, else an exact number of ten }
function ReportDivided(const ALeft, ARight: Variant): Variant;
{ The whole quotient of two numbers of which one is exact }
function ReportQuotient(const ALeft, ARight: Variant; ARounding: TReportRounding): Variant;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants;
{$ENDREGION}

const
  { every number of so many digits is a Double's }
  DoubleDigits = 15;

{ from the first that is not zero to the last }
function DigitsOf(const AText: string): Integer;
begin
  var Digits := '';
  for var Letter in AText do
    if CharInSet(Letter, ['1'..'9']) or (Letter = '0') and (Digits <> '') then
      Digits := Digits + Letter;
  Result := Length(Digits.TrimRight(['0']));
end;

function ReportValueIsExact(const AValue: Variant): Boolean;
begin
  if VarIsFMTBcd(AValue) or (VarType(AValue) = varCurrency) then
    Exit(True);
  Result := VarIsOrdinal(AValue) and (VarType(AValue) <> varBoolean) and (Abs(Double(AValue)) >= 1E15);
end;

function ReportValueIsLong(const AValue: Variant): Boolean;
begin
  Result := ReportValueIsExact(AValue) and (DigitsOf(ReportNumberText(AValue)) > DoubleDigits);
end;

function ReportNumberText(const AValue: Variant): string;
begin
  if VarIsOrdinal(AValue) then
    Exit(IntToStr(Int64(AValue)));

  if VarIsFMTBcd(AValue) then
    Result := BcdToStr(VarToBcd(AValue), TFormatSettings.Invariant)
  else if VarType(AValue) = varCurrency then
    Result := CurrToStr(Currency(AValue), TFormatSettings.Invariant)
  else
    Exit(FloatToStr(Double(AValue), TFormatSettings.Invariant));

  if Result.Contains('.') then
    Result := Result.TrimRight(['0']).TrimRight(['.']);
  if (Result = '') or (Result = '-') or (Result = '-0') then
    Result := '0';
end;

function ReportDecimalOf(const AValue: Variant): TBcd;
begin
  if VarIsFMTBcd(AValue) then
    Result := VarToBcd(AValue)
  else if VarIsOrdinal(AValue) or (VarType(AValue) = varCurrency) then
    Result := StrToBcd(ReportNumberText(AValue), TFormatSettings.Invariant)
  else
    { by its digits: DoubleToBcd and VarToBcd take 1.1 for 1.100000000000000088 }
    Result := StrToBcd(FloatToStr(Double(AValue), TFormatSettings.Invariant), TFormatSettings.Invariant);
end;

function ReportExactOf(const AValue: Variant): Variant;
begin
  Result := if VarIsFMTBcd(AValue) then AValue else VarFMTBcdCreate(ReportDecimalOf(AValue));
end;

function TryReportNumber(const AText: string; out ANumber: Variant): Boolean;
begin
  var Text := Trim(AText);
  var Rough: Double;
  Result := TryStrToFloat(Text, Rough, TFormatSettings.Invariant);
  if not Result then
    Exit;

  ANumber := Rough;
  var Exact: TBcd;
  if (DigitsOf(Text) > DoubleDigits) and not Text.ToUpper.Contains('E') and
    TryStrToBcd(Text, Exact, TFormatSettings.Invariant) then
    ANumber := VarFMTBcdCreate(Exact);
end;

function FormatReportNumber(const AValue: Variant; const AFormat: string): string;
begin
  Result := if ReportValueIsExact(AValue) then FormatBcd(AFormat, ReportDecimalOf(AValue)) else
    FormatFloat(AFormat, Double(AValue));
end;

function ReportWholeOf(const AValue: Variant): Int64;
begin
  if VarIsOrdinal(AValue) then
    Exit(Int64(AValue));
  if not ReportValueIsExact(AValue) then
    Exit(Trunc(Double(AValue)));

  var Text := ReportNumberText(AValue);
  var Point := Pos('.', Text);
  if Point > 0 then
    Text := Copy(Text, 1, Point - 1);
  Result := if (Text = '') or (Text = '-') then 0 else StrToInt64(Text);
end;

function ReportRounded(const AValue: Variant; ADigits: Integer; ARounding: TReportRounding): Variant;
begin
  { by the digits themselves: no factor that a number of many digits would not fit with }
  var Text := ReportNumberText(ReportExactOf(AValue));
  var IsBelowZero := Text.StartsWith('-');
  if IsBelowZero then
    Delete(Text, 1, 1);
  var Point := Pos('.', Text);
  var WholeLength := if Point > 0 then Point - 1 else Length(Text);
  if Point > 0 then
    Delete(Text, Point, 1);

  { fewer digits than are dropped: 7 to hundreds is 007 }
  var KeptLength := WholeLength + ADigits;
  if KeptLength < 0 then
  begin
    Text := StringOfChar('0', -KeptLength) + Text;
    KeptLength := 0;
  end;
  if KeptLength >= Length(Text) then
    Exit(AValue);

  var Kept := '0' + Copy(Text, 1, KeptLength);
  var Dropped := Copy(Text, KeptLength + 1);
  var IsMore := DigitsOf(Dropped) > 0;
  var IsAway := False;
  case ARounding of
    rrHalfUp: IsAway := Dropped[1] >= '5';
    rrUp: IsAway := IsMore;
    rrCeiling: IsAway := IsMore and not IsBelowZero;
    rrFloor: IsAway := IsMore and IsBelowZero;
  end;

  if IsAway then
  begin
    var Place := Length(Kept);
    while Kept[Place] = '9' do
    begin
      Kept[Place] := '0';
      Dec(Place);
    end;
    Kept[Place] := Succ(Kept[Place]);
  end;

  if ADigits < 0 then
    Kept := Kept + StringOfChar('0', -ADigits)
  else if ADigits > 0 then
  begin
    Kept := StringOfChar('0', ADigits + 1 - Length(Kept)) + Kept;
    Insert('.', Kept, Length(Kept) - ADigits + 1);
  end;
  if IsBelowZero then
    Kept := '-' + Kept;
  Result := VarFMTBcdCreate(StrToBcd(Kept, TFormatSettings.Invariant));
end;

function ReportDivided(const ALeft, ARight: Variant): Variant;
begin
  var Rough: Double := Double(ALeft) / Double(ARight);
  if not (ReportValueIsExact(ALeft) or ReportValueIsExact(ARight)) or (Abs(Rough) < 1E11) then
    Exit(Rough);
  Result := ReportRounded(ReportExactOf(ALeft) / ReportExactOf(ARight), 10, rrHalfUp);
end;

function ReportQuotient(const ALeft, ARight: Variant; ARounding: TReportRounding): Variant;
begin
  Result := ReportRounded(ReportExactOf(ALeft) / ReportExactOf(ARight), 0, ARounding);
end;

end.
