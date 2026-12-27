unit DecimalsTests;

{ System.Decimals. The random cases are Python's (gen_cases.py). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Decimals,
  System.ValidationRules,
  Data.Excel.Transform,
  fpcunit,
  testregistry;
{$ENDREGION}

type
  TDecimalsTests = class(TTestCase)
  published
    procedure ATenthAddedTenTimesIsOne;
    procedure TheEndsOfInt64AndCurrency;
    procedure WhatDoesNotFitIsAnError;
    procedure TextThereAndBack;
    procedure TextThatIsNotANumber;
    procedure TextToShow;
    procedure FromDouble;
    procedure WhatConvertsByItself;
    procedure TheLastDigitOfAQuotient;
    procedure WholeQuotientAndRemainder;
    procedure Powers;
    procedure RoundingModes;
    procedure Limits;
    procedure EqualValuesAreOneKey;
    procedure AsPythonDoes;
  end;

  { what makes work with amounts short: texts of a locale, percentages, VAT, multiples, shares, lists, and the
    helpers of the other types }
  TDecimalUseTests = class(TTestCase)
  published
    procedure TextsOfALocale;
    procedure GroupsMustBeOfThree;
    procedure ANumberInAText;
    procedure ARuleOfANumber;
    procedure AnAmountOfASheet;
    procedure TextsToShow;
    procedure ComparedByName;
    procedure Percentages;
    procedure RoundedToAMultiple;
    procedure VatAddsUp;
    procedure SharesAddUp;
    procedure SharesByWeight;
    procedure WhichWayARoundingGoes;
    procedure ARuleIsAValue;
    procedure SharesByARule;
    procedure RoundingEachIsNotRoundingTheSum;
    procedure WhatAColumnHolds;
    procedure Lists;
    procedure OtherTypesHaveToDecimal;
    procedure TheOtherHelpersStay;
    procedure TheOtherHelpersStayOneAtATime;
  end;

implementation

const
  {$I DecimalCases.inc}

function D(const AText: string): TDecimal;
begin
  Result := TDecimal.Parse(AText);
end;

function RaisedBy(const AProc: TProc): string;
begin
  Result := '';
  try
    AProc();
  except
    on E: Exception do
      Result := E.ClassName;
  end;
end;

procedure Chk(const AWhat: string; ACondition: Boolean);
begin
  TAssert.AssertTrue(AWhat, ACondition);
end;

procedure Same(const AWhat: string; const AValue: TDecimal; const AExpected: string);
begin
  Chk(AWhat + ' = ' + AValue.ToString + ', expected ' + AExpected, AValue.ToString = AExpected);
end;

procedure TDecimalsTests.ATenthAddedTenTimesIsOne;
begin
  var Sum: TDecimal := 0;
  for var I := 1 to 10 do
    Sum := Sum + D('0.1');
  Chk('ten tenths', Sum = 1);

  for var I := 1 to 9990 do
    Sum := Sum + D('0.1');
  Same('10000 tenths', Sum, '1000');

  var Unset := Default(TDecimal);
  Chk('nothing set is 0', Unset.IsZero and (Unset = 0) and (Unset.ToString = '0'));
end;

procedure TDecimalsTests.TheEndsOfInt64AndCurrency;
begin
  var Whole: TDecimal := High(Int64);
  Same('the largest Int64', Whole, '9223372036854775807');
  Chk('and back', Whole.ToInt64 = High(Int64));
  Whole := Low(Int64);
  Same('the smallest Int64', Whole, '-9223372036854775808');
  Chk('and back', Whole.ToInt64 = Low(Int64));

  var Amount: Currency;
  PInt64(@Amount)^ := High(Int64);
  var Value: TDecimal := Amount;
  Same('the largest Currency', Value, '922337203685477.5807');
  Amount := 0;
  Chk('the same bits back', Value.TryToCurrency(Amount) and (PInt64(@Amount)^ = High(Int64)));
  PInt64(@Amount)^ := Low(Int64);
  Value := Amount;
  Same('the smallest Currency', Value, '-922337203685477.5808');
  Amount := 0;
  Chk('the same bits back', Value.TryToCurrency(Amount) and (PInt64(@Amount)^ = Low(Int64)));
  Amount := 0;
  Value := Amount;
  Chk('0', Value = 0);
end;

procedure TDecimalsTests.WhatDoesNotFitIsAnError;
begin
  Chk('a fraction as a whole number', RaisedBy(procedure begin D('1.5').ToInt64; end) = 'ERangeError');
  Chk('past Int64', RaisedBy(procedure begin D('9223372036854775808').ToInt64; end) = 'ERangeError');
  Chk('a fifth decimal as Currency', RaisedBy(procedure begin D('0.00001').ToCurrency; end) = 'ERangeError');
  Chk('past Currency', RaisedBy(procedure begin D('922337203685477.5808').ToCurrency; end) = 'ERangeError');
  Chk('past Double', RaisedBy(procedure begin D('1E400').ToDouble; end) = 'ERangeError');
  Chk('0 divides nothing', RaisedBy(procedure begin D((D('1') / D('0')).ToString); end) = 'EZeroDivide');

  var Whole: Int64;
  Chk('asked first', not D('0.5').TryToInt64(Whole) and D('-12').TryToInt64(Whole) and (Whole = -12));
end;

procedure TDecimalsTests.TextThereAndBack;
begin
  Same('leading and trailing zeros', D('00120.500'), '120.5');
  Same('no digit before the point', D('.5'), '0.5');
  Same('none after it', D('5.'), '5');
  Same('an exponent', D('-1.25E3'), '-1250');
  Same('a negative one', D('1e-7'), '0.0000001');
  Same('minus zero', D('-0.00'), '0');
  Same('a plus', D('+7'), '7');
  Chk('decimals', (D('1.50').Decimals = 1) and (D('100').Decimals = 0));
  Chk('whole digits', (D('100.25').IntegerDigits = 3) and (D('0.05').IntegerDigits = 0));
  Chk('significant digits', (D('1200').SignificantDigits = 2) and (D('0').SignificantDigits = 0));
end;

procedure TDecimalsTests.TextThatIsNotANumber;
const
  Wrong: array[0..10] of string = ('', '-', '.', 'E5', '1E', '1E+', '1 ', '1,000', '1.2.3', '0x10', '1E9999999');
begin
  for var Text in Wrong do
  begin
    var Value: TDecimal;
    Chk('''' + Text + '''', not TDecimal.TryParse(Text, Value) and Value.IsZero);
  end;
  Chk('Parse raises', RaisedBy(procedure begin D('abc'); end) = 'EConvertError');
end;

procedure TDecimalsTests.TextToShow;
begin
  Chk('groups', D('1234567.5').ToText(2, '.', ',') = '1,234,567.50');
  Chk('three digits', D('-123').ToText(0, '.', ',') = '-123');
  Chk('German', D('-1234.5').ToText(0, ',', '.') = '-1.234,5');
  Chk('no digit is dropped', D('1.23456').ToText(2, '.') = '1.23456');
  Chk('0', D('0').ToText(2, '.', ',') = '0.00');
end;

procedure TDecimalsTests.FromDouble;
begin
  var Sum: Double := 0.1;
  Sum := Sum + 0.2;
  Same('as it shows', TDecimal.FromDouble(Sum), '0.3');
  Same('all of it', TDecimal.FromDouble(Sum, 17), '0.30000000000000004');
  Same('a large one', TDecimal.FromDouble(1E20), '100000000000000000000');
  Same('a small one', TDecimal.FromDouble(-1.5E-9), '-0.0000000015');
  Same('0', TDecimal.FromDouble(0), '0');
  Chk('infinite', RaisedBy(procedure
    begin
      var Bits: UInt64 := $7FF0000000000000;
      TDecimal.FromDouble(PDouble(@Bits)^);
    end) = 'EConvertError');

  var Tenth: Double := 0.1;
  var Large: Double := 1E300;
  Chk('and back', (D('0.1').ToDouble = Tenth) and (D('-1234.5').ToDouble = -1234.5) and (D('1E300').ToDouble = Large));
end;

type
  TPriced = class
  private
    FPrice: TDecimal;
  public
    property Price: TDecimal read FPrice write FPrice;
  end;

function Shown(const AValue: TDecimal): string;
begin
  Result := AValue.ToString;
end;

procedure TDecimalsTests.WhatConvertsByItself;
const
  Rate = 0.12345;
  TypedRate: Double = 0.12345;
  Whole = 1.0;
begin
  { real literals: 15 digits, not the four decimals of Currency }
  var Value: TDecimal := 0.12345;
  Same('0.12345', Value, '0.12345');
  Value := 0.123456789012345;
  Same('15 digits', Value, '0.123456789012345');
  Value := 1e-10;
  Same('1e-10', Value, '0.0000000001');
  Value := 1234567890.123456;
  Same('16 digits are rounded to 15', Value, '1234567890.12346');
  Value := -0.123456;
  Same('negative', Value, '-0.123456');
  Value := 1.0;
  Same('1.0', Value, '1');
  Value := 0.5;
  Same('0.5', Value, '0.5');
  Value := 16777217.0;
  Same('past a Single', Value, '16777217');
  Value := 1234567.8125;
  Same('exact in binary', Value, '1234567.8125');
  Value := Rate;
  Same('a constant', Value, '0.12345');
  Value := TypedRate;
  Same('a typed constant', Value, '0.12345');
  Value := Whole;
  Same('the constant 1.0', Value, '1');

  Value := 2;
  Same('in a product', Value * 0.123456, '0.246912');
  Same('on the left', 0.123456 * Value, '0.246912');
  Same('in a sum', 0.1 + Value, '2.1');
  Same('in a quotient', Value / 0.00001, '200000');
  Chk('compared', (Value > 1.99999) and (Value < 2.00001) and (Value = 2.0) and (Value <> 2.00001));
  Chk('a parameter', Shown(0.123456) = '0.123456');
  Chk('a whole one', Shown(3) = '3');
  var Item := autofree(TPriced.Create);
  Item.Price := 0.123456;
  Same('a property', Item.Price, '0.123456');

  var Inferred := 1.0;
  Value := Inferred;
  Same('an inferred variable', Value, '1');
  var InferredTenth := 0.1;
  Value := InferredTenth;
  Same('0.1 inferred', Value, '0.1');

  { Currency stays Currency, whole numbers whole }
  var Amount: Currency := 0.0001;
  Value := Amount;
  Same('Currency', Value, '0.0001');
  PInt64(@Amount)^ := High(Int64);
  Value := Amount;
  Same('the largest', Value, '922337203685477.5807');
  Value := Amount - 0.0001;
  Same('an expression of Currency', Value, '922337203685477.5806');
  Value := TDecimal(0) + Amount;
  Same('as an operand', Value, '922337203685477.5807');
  Value := High(Int64);
  Same('High(Int64)', Value, '9223372036854775807');
  Value := Value + Low(Int64);
  Same('Low(Int64) as an operand', Value, '-1');
  Value := High(UInt64);
  Same('High(UInt64)', Value, '18446744073709551615');
  var Unsigned: UInt64 := 10000000000000000001;
  Value := Unsigned;
  Same('a large UInt64', Value, '10000000000000000001');
  Same('as an operand', TDecimal(1) + Unsigned, '10000000000000000002');
  var Small: Byte := 200;
  var Card: Cardinal := High(Cardinal);
  var Native: NativeInt := -5;
  Value := Small;
  Same('Byte', Value, '200');
  Value := Card;
  Same('Cardinal', Value, '4294967295');
  Value := Native;
  Same('NativeInt', Value, '-5');
  Value := Value * Card;
  Same('Cardinal as an operand', Value, '-21474836475');

  { the other real types, and what an expression mixes }
  var Half: Single := 0.5;
  Value := Half;
  Same('Single', Value, '0.5');
  Half := 0.1;
  Value := Half;
  Same('a Single has only seven digits', Value, '0.100000001490116');
  var Long: Extended := 0.1;
  Value := Long;
  Same('Extended', Value, '0.1');
  Value := 1 / 8;
  Same('a quotient of literals', Value, '0.125');
  Value := if Value > 0 then 0.123456 else 2;
  Same('if then else', Value, '0.123456');
  Value := (Value + 1) * 10 - 0.23456 / 2;
  Same('all together', Value, '11.11728');
  Value := Amount * 0 + 7;
  Same('Currency and whole numbers', Value, '7');
  var Several: TArray<TDecimal> := [1, 0.123456, Amount];
  Chk('in an array', (Several[0] = 1) and (Several[1] = 0.123456) and (Several[2] = Amount));

  Chk('NaN', RaisedBy(procedure begin Shown(Double.NaN); end) = 'EConvertError');
  Chk('infinity', RaisedBy(procedure begin Shown(Double.PositiveInfinity); end) = 'EConvertError');
end;

procedure TDecimalsTests.TheLastDigitOfAQuotient;
begin
  Same('1 / 3', D('1') / D('3'), '0.' + StringOfChar('3', 40));
  Same('2 / 3 rounds up', D('2') / D('3'), '0.' + StringOfChar('6', 39) + '7');
  Same('1 / 8 is exact', D('1') / D('8'), '0.125');
  Same('1 / 3 * 3', (D('1') / D('3') * D('3')).RoundSignificant(28), '1');
  { an operand of 45 digits: as many digits }
  Same('a long number by 1', D(StringOfChar('7', 45)) / D('1'), StringOfChar('7', 45));
end;

procedure TDecimalsTests.WholeQuotientAndRemainder;
begin
  Same('7 div 2', D('7') div D('2'), '3');
  Same('-7 div 2', D('-7') div D('2'), '-3');
  Same('-7 mod 2', D('-7') mod D('2'), '-1');
  Same('7 mod -2', D('7') mod D('-2'), '1');
  Same('5.5 mod 2', D('5.5') mod D('2'), '1.5');
  Same('0.3 mod 0.1', D('0.3') mod D('0.1'), '0');
  Same('1E30 mod 7', D('1E30') mod D('7'), '1');
  Chk('by 0', RaisedBy(procedure begin D((D('1') mod D('0')).ToString); end) = 'EZeroDivide');
  Chk('a quotient that is too long', RaisedBy(procedure begin D((D('1E300') div D('3')).ToString); end) = 'EOverflow');
end;

procedure TDecimalsTests.Powers;
begin
  Same('2^64', D('2').Power(64), '18446744073709551616');
  Same('1.1^3', D('1.1').Power(3), '1.331');
  Same('-2^3', D('-2').Power(3), '-8');
  Same('2^-2', D('2').Power(-2), '0.25');
  Same('5^0', D('5').Power(0), '1');
  Same('0^0', D('0').Power(0), '1');
  Same('0^2', D('0').Power(2), '0');
  Chk('0^-1', RaisedBy(procedure begin D('0').Power(-1); end) = 'EZeroDivide');
  Chk('too big', RaisedBy(procedure begin D('10').Power(5000); end) = 'EOverflow');
  Same('small to nothing', D('0.1').Power(High(Integer)), '0');
end;

procedure TDecimalsTests.RoundingModes;
const
  { 2.5, -2.5, 2.51, -0.4 to a whole number }
  Expected: array[TDecimalRounding] of string = (
    '3 -3 3 0', '2 -2 3 0', '2 -2 3 0', '3 -3 3 -1', '2 -2 2 0', '3 -2 3 0', '2 -3 2 -1');
begin
  for var Mode := Low(TDecimalRounding) to High(TDecimalRounding) do
  begin
    var Got := D('2.5').Round(0, Mode).ToString + ' ' + D('-2.5').Round(0, Mode).ToString + ' ' +
      D('2.51').Round(0, Mode).ToString + ' ' + D('-0.4').Round(0, Mode).ToString;
    Chk(Got + ', expected ' + Expected[Mode], Got = Expected[Mode]);
  end;

  Same('1.005', D('1.005').Round(2), '1.01');
  Same('thousands', D('1500').Round(-3), '2000');
  Same('9.99', D('9.99').Round(1), '10');
  Same('nothing to drop', D('1.5').Round(4), '1.5');
  Same('Truncate', D('-1.5').Truncate, '-1');
  Same('Ceil', D('-1.5').Ceil, '-1');
  Same('Floor', D('-1.5').Floor, '-2');
  Same('Abs', D('-1.5').Abs, '1.5');
end;

procedure TDecimalsTests.Limits;
begin
  { 201 digits are rounded to 200 }
  Same('past 200 digits', D(StringOfChar('9', 201)), '1' + StringOfChar('0', 201));
  Chk('1E4999', D('1E4999').IntegerDigits = 5000);
  Chk('1E5000 is no number', RaisedBy(procedure begin D('1E5000'); end) = 'EConvertError');
  Chk('a product past the limit', RaisedBy(procedure begin D((D('1E3000') * D('1E3000')).ToString); end) = 'EOverflow');
  Same('too small', D('1E-5000') * D('0.1'), '0');
end;

procedure TDecimalsTests.EqualValuesAreOneKey;
begin
  Chk('1.0 = 1.00', (D('1.0') = D('1.00')) and (D('1.0').GetHashCode = D('1.00').GetHashCode));
  Chk('100 = 1E2', (D('100') = D('1E2')) and (D('100').GetHashCode = D('1E2').GetHashCode));
  Chk('0 = -0', (D('0') = D('-0')) and (D('0').GetHashCode = D('-0.0').GetHashCode));
  Chk('1 <> 10', (D('1') <> D('10')) and (D('1').GetHashCode <> D('10').GetHashCode));
  Chk('1 <> -1', D('1') <> D('-1'));

  var Names := autofree(TDictionary<TDecimal, string>.Create(TDecimal.EqualityComparer));
  Names.Add(D('1.50'), 'one and a half');
  var Name: string;
  Chk('found by an equal value', Names.TryGetValue(D('3') / D('2'), Name) and (Name = 'one and a half'));
end;

function Worked(const AOperation: string; const ALeft, ARight: TDecimal): TDecimal;
begin
  if AOperation = '+' then
    Result := ALeft + ARight
  else if AOperation = '-' then
    Result := ALeft - ARight
  else if AOperation = '*' then
    Result := ALeft * ARight
  else if AOperation = '/' then
    Result := ALeft / ARight
  else if AOperation = 'div' then
    Result := ALeft div ARight
  else if AOperation = 'mod' then
    Result := ALeft mod ARight
  else if AOperation = 'pow' then
    Result := ALeft.Power(Integer(ARight.ToInt64))
  else if AOperation.StartsWith('round') then
    Result := ALeft.Round(Integer(ARight.ToInt64), TDecimalRounding(StrToInt(AOperation.Substring(5))))
  else if ALeft < ARight then
    Result := -1
  else if ALeft > ARight then
    Result := 1
  else
    Result := 0;
end;

procedure TDecimalsTests.AsPythonDoes;

  procedure CheckCase(const ALine: string);
  begin
    var Parts := ALine.Split(['|']);
    var Got: string;
    try
      Got := Worked(Parts[0], D(Parts[1]), D(Parts[2])).ToString;
    except
      on E: Exception do
        Got := E.ClassName + ' ' + E.Message;
    end;
    if Got <> Parts[3] then
      Fail(ALine + ': ' + Got);
  end;

begin
  for var Line in DecimalCases do
    CheckCase(Line);

  var MoreFile := GetEnvironmentVariable('LUMI_DECIMAL_CASES');
  if MoreFile = '' then
    Exit;
  var Lines := autofree(TStringList.Create);
  Lines.LoadFromFile(MoreFile);
  for var I := 0 to Lines.Count - 1 do
    CheckCase(Lines[I]);
  Writeln(Lines.Count, ' more cases');
end;

function German: TFormatSettings;
begin
  Result := TFormatSettings.Invariant;
  Result.DecimalSeparator := ',';
  Result.ThousandSeparator := '.';
end;

function French: TFormatSettings;
begin
  Result := TFormatSettings.Invariant;
  Result.DecimalSeparator := ',';
  Result.ThousandSeparator := #$00A0;
end;

function Texts(const AValues: array of TDecimal): string;
begin
  Result := '';
  for var I := 0 to High(AValues) do
    Result := Result + (if I = 0 then '' else ' ') + AValues[I].ToString;
end;

procedure TDecimalUseTests.TextsOfALocale;
begin
  var Plain := TFormatSettings.Invariant;
  Same('groups', TDecimal.Parse('1,234,567.50', Plain), '1234567.5');
  Same('without groups', TDecimal.Parse('1234567.5', Plain), '1234567.5');
  Same('spaces around', TDecimal.Parse(#9' -1,234 '#13#10, Plain), '-1234');
  Same('German', TDecimal.Parse('-1.234,5', German), '-1234.5');
  Same('French', TDecimal.Parse('1'#$00A0'234'#$00A0'567,25', French), '1234567.25');
  Same('an exponent', TDecimal.Parse('1,5E3', German), '1500');
end;

procedure TDecimalUseTests.GroupsMustBeOfThree;
const
  Wrong: array[0..9] of string = ('1,5', '1,23', '12,34', ',123', '1,,234', '1,234,5', '1234,567', '1,234.5,6', '1.2.3', '1,');
begin
  for var Text in Wrong do
  begin
    var Value: TDecimal;
    Chk(Text, not TDecimal.TryParse(Text, Value, TFormatSettings.Invariant));
  end;
  { a text of another locale is no number, not another number }
  var Other: TDecimal;
  Chk('1.5 in German', not TDecimal.TryParse('1.5', Other, German));
  Chk('1234.5 in French', not TDecimal.TryParse('1234.5', Other, French));
end;

{ TryReadNumber: what a program or a person wrote }
procedure TDecimalUseTests.ANumberInAText;

  procedure Reads(const AText, AExpected: string);
  begin
    var Exact: TDecimal;
    var Real: Double;
    var Read := TryReadNumber(AText, Exact);
    Chk(AText + ': the two agree', TryReadNumber(AText, Real) = Read);
    if AExpected = '' then
      Chk(AText + ' is no number', not Read)
    else
    begin
      Chk(AText + ' is a number', Read);
      Same(AText, Exact, AExpected);
      Chk(AText + ' as a Double', Real = Exact.ToDouble);
    end;
  end;

begin
  var Saved := FormatSettings;
  try
    FormatSettings := TFormatSettings.Invariant;
    Reads('1234.5', '1234.5');
    Reads(' -1,234.50 ', '-1234.5');
    Reads('1,234', '1234');
    Reads('+12,345,678.901234567', '12345678.901234567');
    Reads('1,234.', '1234');
    Reads('0,001.5E3', '1500');
    for var Text in ['1,5', '12,34', '1,234,5', '1.234,5', '12-5', '1.2.3', '', 'n/a', ',123', '1234,567', '1,234.5,6', '1,,234', '1,', '-,', '1-,234'] do
      Reads(Text, '');
    FormatSettings := German;
    Reads('1234.5', '1234.5');
    Reads('1,5', '1.5');
    Reads('1.234,5', '1234.5');
    Reads('1,234.5', '1234.5');
    Reads('1.2.3', '');
  finally
    FormatSettings := Saved;
  end;
end;

procedure TDecimalUseTests.ARuleOfANumber;
begin
  var Saved := FormatSettings;
  try
    FormatSettings := TFormatSettings.Invariant;
    var Error: string;
    for var Text in ['1,234', '1234', '-1,234,567'] do
      for var Rule in ['number', 'integer'] do
        Chk(Rule + ' ' + Text, TValidationRules.Check(Rule, Text, Error));
    Chk('number 1,234.5', TValidationRules.Check('number', '1,234.5', Error));
    for var Rule in ['number', 'integer'] do
      Chk(Rule + ' 1,5', not TValidationRules.Check(Rule, '1,5', Error));
    Chk('integer 1.5', not TValidationRules.Check('integer', '1.5', Error));
    Chk('a range', TValidationRules.Check('number:1..2000', '1,234', Error) and
      not TValidationRules.Check('number:1..1000', '1,234', Error));
  finally
    FormatSettings := Saved;
  end;
end;

procedure TDecimalUseTests.AnAmountOfASheet;

  procedure Gives(const ARule, AText, AExpected: string);
  begin
    var Found := TExcelTransform.Apply(AText, ARule);
    Chk(Format('%s of %s = %s, expected %s', [ARule, AText, Found, AExpected]), Found = AExpected);
  end;

begin
  Gives('currency_strip', '₩1,234.50원', '1234.50');
  Gives('currency_strip', '-₩1,234', '-1234');
  Gives('currency_strip', '(1,234)', '-1234');
  Gives('currency_strip', '-', '');
  Gives('cast_int', '1,234개', '1234');
  Gives('cast_int', '12.00', '12');
  Gives('cast_float', '$ 1 234.5', '1234.5');
  Gives('cast_float', '.5', '0.5');
  { not another number }
  Gives('cast_int', '12.50', '12.50');
  for var Rule in ['currency_strip', 'cast_int', 'cast_float'] do
    for var Text in ['1,5', '12-5', '1234-', '3층 12호', '△1,234'] do
      Gives(Rule, Text, Text);
end;

procedure TDecimalUseTests.TextsToShow;
begin
  var Plain := TFormatSettings.Invariant;
  Chk('two decimals', D('1234.5').Format(2, Plain) = '1,234.50');
  Chk('rounded', D('-1234.567').Format(1, Plain) = '-1,234.6');
  Chk('German', D('1234567.891').Format(2, German) = '1.234.567,89');
  Chk('no groups', D('1234.5').ToString(2) = '1234.50');
  Chk('rounded without groups', D('0.005').ToString(2) = '0.01');
  Chk('there and back', TDecimal.Parse(D('-9876543.21').Format, FormatSettings) = D('-9876543.21'));
end;

procedure TDecimalUseTests.ComparedByName;
begin
  Chk('Zero, One', TDecimal.Zero.IsZero and (TDecimal.One = 1));
  Chk('Sign', (D('-2').Sign = -1) and (D('0').Sign = 0) and (D('0.1').Sign = 1));
  Same('Negate', D('2').Negate, '-2');
  Same('Negate 0', D('0').Negate, '0');
  Chk('IsInteger', D('2.0').IsInteger and D('100').IsInteger and D('0').IsInteger and not D('2.5').IsInteger);
  Chk('CompareTo', (D('1').CompareTo(2) < 0) and (D('2').CompareTo(2) = 0) and (D('10').CompareTo(9) > 0) and
    (D('-10').CompareTo(-9) < 0));
  Chk('Equals', D('1.50').Equals(D('1.5')));
  Chk('InRange', D('1').InRange(1, 2) and D('2').InRange(1, 2) and not D('2.1').InRange(1, 2));
  Same('Clamp up', D('0').Clamp(1, 2), '1');
  Same('Clamp down', D('3').Clamp(1, 2), '2');
  Same('Clamp within', D('1.5').Clamp(1, 2), '1.5');
  Chk('a range the wrong way round', RaisedBy(procedure begin D('1').Clamp(2, 1); end) = 'EArgumentException');
  Same('Min', TDecimal.Min(2, D('1.5')), '1.5');
  Same('Max', TDecimal.Max(2, D('1.5')), '2');
end;

procedure TDecimalUseTests.Percentages;
begin
  Same('10% of 1200', D('1200').Percent(10), '120');
  Same('12.5% of 99', D('99').Percent(12.5), '12.375');
  Same('1200 + 10%', D('1200').AddPercent(10), '1320');
  Same('15% off 9900', D('9900').AddPercent(-15), '8415');
  Same('of 0', D('0').Percent(10), '0');
end;

procedure TDecimalUseTests.RoundedToAMultiple;
begin
  Same('tens', D('12345').RoundToMultiple(10), '12350');
  Same('tens, cut', D('12349').RoundToMultiple(10, drDown), '12340');
  Same('hundreds, up', D('12301').RoundToMultiple(100, drUp), '12400');
  Same('0.05', D('1.23').RoundToMultiple(0.05), '1.25');
  Same('500', D('1750').RoundToMultiple(500), '2000');
  Same('500, halves to even', D('1250').RoundToMultiple(500, drHalfEven), '1000');
  Same('negative', D('-12345').RoundToMultiple(10), '-12350');
  Same('negative, floor', D('-12341').RoundToMultiple(10, drFloor), '-12350');
  Same('less than one', D('-4').RoundToMultiple(10), '0');
  Same('less than one, up', D('-4').RoundToMultiple(10, drUp), '-10');
  { a third: the quotient has no end }
  Same('threes', D('4.5').RoundToMultiple(3), '6');
  Same('just below a half', (D('4.5') - D('1E-60')).RoundToMultiple(3), '3');
  Same('a multiple stays', D('120').RoundToMultiple(10, drUp), '120');
  Chk('0', RaisedBy(procedure begin D('1').RoundToMultiple(0); end) = 'EArgumentException');
end;

procedure TDecimalUseTests.VatAddsUp;
begin
  var Supply, Tax: TDecimal;
  D('10000').SplitVat(Supply, Tax);
  Chk('10000', (Supply = 9091) and (Tax = 909));
  D('11000').SplitVat(Supply, Tax);
  Chk('11000', (Supply = 10000) and (Tax = 1000));
  D('119').SplitVat(Supply, Tax, 19, 2);
  Chk('19%', (Supply = 100) and (Tax = 19));
  D('100').SplitVat(Supply, Tax, 0);
  Chk('0%', (Supply = 100) and (Tax = 0));
  D('10000').SplitVat(Supply, Tax, 10, 0, drDown);
  Chk('the supply cut', (Supply = 9090) and (Tax = 910));

  for var I := -2000 to 2000 do
  begin
    var Total: TDecimal := I * 7;
    Total.SplitVat(Supply, Tax);
    if (Supply + Tax <> Total) or not Supply.IsInteger or not Tax.IsInteger then
      Fail(Total.ToString + ': ' + Supply.ToString + ' + ' + Tax.ToString);
  end;

  { the value itself as one of the two }
  var Reused := D('11000');
  Reused.SplitVat(Reused, Tax);
  Chk('into itself', (Reused = 10000) and (Tax = 1000));
  Chk('a negative rate', RaisedBy(procedure
    begin
      var OneOf, Other: TDecimal;
      D('1').SplitVat(OneOf, Other, -1);
    end) = 'EArgumentException');
end;

procedure TDecimalUseTests.SharesAddUp;
begin
  Chk('100 in 3: ' + Texts(D('100').Allocate(3)), Texts(D('100').Allocate(3)) = '34 33 33');
  Chk('-100 in 3', Texts(D('-100').Allocate(3)) = '-34 -33 -33');
  Chk('cents', Texts(D('100').Allocate(3, 2)) = '33.34 33.33 33.33');
  Chk('decimals of its own', Texts(D('0.05').Allocate(2)) = '0.03 0.02');
  Chk('fewer than the shares', Texts(D('2').Allocate(5)) = '1 1 0 0 0');
  Chk('nothing', Texts(D('0').Allocate(2)) = '0 0');
  Chk('one', Texts(D('7').Allocate(1)) = '7');
  Chk('none', RaisedBy(procedure begin D('1').Allocate(0); end) = 'EArgumentException');

  for var I := 1 to 60 do
    if TDecimal.Sum(D('99999999999999.99').Allocate(I)) <> D('99999999999999.99') then
      Fail('in ' + IntToStr(I));
end;

procedure TDecimalUseTests.SharesByWeight;
begin
  Chk('5 : 3 : 2', Texts(D('1000').Allocate([5, 3, 2])) = '500 300 200');
  Chk('1 : 1 : 1', Texts(D('100').Allocate([1, 1, 1])) = '34 33 33');
  { 33.33, 66.67: the share that lost the most gets the rest }
  Chk('1 : 2', Texts(D('100').Allocate([1, 2])) = '33 67');
  Chk('a weight of 0', Texts(D('101').Allocate([0, 1, 1])) = '0 51 50');
  Chk('fractions', Texts(D('10').Allocate([0.25, 0.75], 1)) = '2.5 7.5');
  Chk('no weights', RaisedBy(procedure begin D('1').Allocate([]); end) = 'EArgumentException');
  Chk('all 0', RaisedBy(procedure begin D('1').Allocate([0, 0]); end) = 'EArgumentException');
  Chk('a negative one', RaisedBy(procedure begin D('1').Allocate([2, -1]); end) = 'EArgumentException');

  for var I := 1 to 300 do
  begin
    var Total: TDecimal := I * 37 - 5000;
    var Shares := Total.Allocate([I, 7, 13, 0, 29]);
    if TDecimal.Sum(Shares) <> Total then
      Fail(Total.ToString + ': ' + Texts(Shares));
  end;
end;

{ the table in the documentation of TDecimal }
procedure TDecimalUseTests.WhichWayARoundingGoes;
const
  Values: array[0..5] of string = ('2.4', '2.5', '2.6', '-2.4', '-2.5', '-2.6');
  Expected: array[TDecimalRounding] of string = (
    '2 3 3 -2 -3 -3', '2 2 3 -2 -2 -3', '2 2 3 -2 -2 -3', '3 3 3 -3 -3 -3', '2 2 2 -2 -2 -2', '3 3 3 -2 -2 -2',
    '2 2 2 -3 -3 -3');
begin
  for var Mode := Low(TDecimalRounding) to High(TDecimalRounding) do
  begin
    var Rounded, Tens: TArray<TDecimal>;
    for var Text in Values do
    begin
      Rounded := Rounded + [D(Text).Round(0, Mode)];
      Tens := Tens + [(D(Text) * 10).RoundToMultiple(10, Mode) / 10];
    end;
    Chk(IntToStr(Ord(Mode)) + ': ' + Texts(Rounded), Texts(Rounded) = Expected[Mode]);
    Chk(IntToStr(Ord(Mode)) + ' in tens: ' + Texts(Tens), Texts(Tens) = Expected[Mode]);
  end;
end;

procedure TDecimalUseTests.ARuleIsAValue;
begin
  Same('10 won', D('12349').Round(TRoundingRule.TenWonDown), '12340');
  Same('10 won back', D('-12349').Round(TRoundingRule.TenWonDown), '-12340');
  Same('1 won', TRoundingRule.WonDown.Apply(D('123.9')), '123');
  Same('decimals', D('1.005').Round(TRoundingRule.Decimals(2)), '1.01');
  Same('thousands', D('1500').Round(TRoundingRule.Decimals(-3, drHalfEven)), '2000');
  Same('0.05', D('1.23').Round(TRoundingRule.Create(0.05)), '1.25');
  Same('Round of its own still there', D('1.5').Round, '2');
  Chk('Accepts', TRoundingRule.TenWonDown.Accepts(120) and not TRoundingRule.TenWonDown.Accepts(125));

  for var Mode := Low(TDecimalRounding) to High(TDecimalRounding) do
  begin
    var Rule := TRoundingRule.Create(0.01, Mode);
    var Back := TRoundingRule.Parse(Rule.ToString);
    Chk(Rule.ToString, (Back.Mode = Mode) and (Back.Multiple = 0.01));
  end;
  Chk('10 Down', TRoundingRule.TenWonDown.ToString = '10 Down');
  Chk('read', TRoundingRule.Parse(' 100  halfup ').Multiple = 100);

  var Nothing := Default(TRoundingRule);
  Chk('None', (Nothing.ToString = 'None') and (Nothing.Apply(D('1.234')) = D('1.234')) and
    (TRoundingRule.Parse('None').Multiple = 0));
  for var Text in ['', '10', 'Down', '0 Down', '-1 Down', '10 Sideways'] do
    Chk('"' + Text + '"', not TRoundingRule.TryParse(Text, Nothing));
  Chk('0', RaisedBy(procedure begin TRoundingRule.Create(0); end) = 'EArgumentException');
end;

procedure TDecimalUseTests.SharesByARule;
begin
  var TenDown := TRoundingRule.TenWonDown;
  Chk('spread', Texts(D('100').Allocate([1, 1, 1], TenDown)) = '40 30 30');
  Chk('first', Texts(D('200').Allocate([1, 1, 1], TenDown, arFirst)) = '80 60 60');
  Chk('last', Texts(D('200').Allocate([1, 1, 1], TenDown, arLast)) = '60 60 80');
  Chk('largest', Texts(D('1000').Allocate([1, 1.5, 1.2], TenDown, arLargest)) = '270 410 320');
  { rounded up they come to more than there is: the ones that gained most give it back }
  Chk('up', Texts(D('100').Allocate([1, 1, 1], TRoundingRule.Create(10, drUp))) = '30 30 40');
  Chk('up, last', Texts(D('100').Allocate([1, 1, 1], TRoundingRule.Create(10, drUp), arLast)) = '40 40 20');
  Chk('not in tens', RaisedBy(procedure begin D('105').Allocate([1, 2], TRoundingRule.TenWonDown); end) = 'EArgumentException');
  Chk('no rule', RaisedBy(procedure begin D('105').Allocate([1, 2], Default(TRoundingRule)); end) = 'EArgumentException');

  for var I := -150 to 150 do
    for var Mode := Low(TDecimalRounding) to High(TDecimalRounding) do
      for var Rest := Low(TAllocationRest) to High(TAllocationRest) do
      begin
        var Total: TDecimal := I * 10;
        var Shares := Total.Allocate([3, 7, 0, 11.5], TRoundingRule.Create(10, Mode), Rest);
        if TDecimal.Sum(Shares) <> Total then
          Fail(Total.ToString + ': ' + Texts(Shares));
        for var Share in Shares do
          if not Share.IsMultipleOf(10) then
            Fail(Total.ToString + ': ' + Texts(Shares));
      end;
end;

{ the trouble Allocate is for }
procedure TDecimalUseTests.RoundingEachIsNotRoundingTheSum;
begin
  var Each: TDecimal := 0;
  for var I := 1 to 3 do
    Each := Each + (D('1000') / 3).Round(TRoundingRule.WonDown);
  Same('each', Each, '999');
  Same('shared out', TDecimal.Sum(D('1000').Allocate([1, 1, 1], TRoundingRule.WonDown)), '1000');

  { a rate in a Currency loses its fifth decimal; dividing first loses digits too }
  var RateAsCurrency: Currency := 0.12345;
  Same('the rate in a Currency', D('10000000') * RateAsCurrency, '1235000');
  Same('the rate', D('10000000') * 0.12345, '1234500');
  Same('divided last', D('100') * 7 / 7, '100');
end;

procedure TDecimalUseTests.WhatAColumnHolds;
begin
  Chk('NUMERIC(15,2)', D('9999999999999.99').Fits(15, 2) and not D('10000000000000').Fits(15, 2) and
    not D('0.001').Fits(15, 2) and D('-9999999999999.99').Fits(15, 2));
  Chk('NUMERIC(2,2)', D('0.99').Fits(2, 2) and not D('1').Fits(2, 2) and D('0').Fits(2, 2));
  Chk('NUMERIC(5,0)', D('99999').Fits(5, 0) and not D('100000').Fits(5, 0));
  D('1.25').CheckFits(5, 2);
  Chk('CheckFits', RaisedBy(procedure begin D('1.255').CheckFits(5, 2); end) = 'ERangeError');
  Chk('IsMultipleOf', D('120').IsMultipleOf(10) and not D('125').IsMultipleOf(10) and D('0.15').IsMultipleOf(0.05) and
    D('-20').IsMultipleOf(10) and D('0').IsMultipleOf(10));
end;

procedure TDecimalUseTests.Lists;
begin
  var Values: TArray<TDecimal> := [D('1.5'), D('-2'), D('4')];
  Same('Sum', TDecimal.Sum(Values), '3.5');
  Same('Min', TDecimal.Min(Values), '-2');
  Same('Max', TDecimal.Max(Values), '4');
  Same('Average', TDecimal.Average([1, 2]), '1.5');
  Same('no values', TDecimal.Sum([]), '0');
  Chk('no average', RaisedBy(procedure begin TDecimal.Average([]); end) = 'EArgumentException');
end;

procedure TDecimalUseTests.OtherTypesHaveToDecimal;
begin
  Same('a text', TDecimal.Parse('1,234.50', TFormatSettings.Invariant), '1234.5');
  Same('of this PC''s locale', D('1234.5').Format(2).ToDecimal, '1234.5');
  Same('of another', '1.234,5'.ToDecimal(German), '1234.5');
  Same('or else', 'abc'.ToDecimal(TDecimal(7)), '7');
  var Value: TDecimal;
  Chk('asked', not 'abc'.TryToDecimal(Value) and '12'.TryToDecimal(Value) and (Value = 12));
  Chk('no number', RaisedBy(procedure begin 'abc'.ToDecimal; end) = 'EConvertError');

  Same('a literal', (1200).ToDecimal, '1200');
  Same('a small one', (7).ToDecimal, '7');
  Same('a negative one', (-7).ToDecimal, '-7');
  var Count := 70000;
  Same('Integer', Count.ToDecimal, '70000');
  var Big := High(Int64);
  Same('Int64', Big.ToDecimal, '9223372036854775807');
  var Handle: NativeInt := 5;
  Same('NativeInt', Handle.ToDecimal, '5');
  var Amount: Currency := 1234.5678;
  Same('Currency', Amount.ToDecimal, '1234.5678');
  var Short: Single := 0.1;
  Same('Single', Short.ToDecimal, '0.1');
  var Unsigned := High(UInt64);
  Same('UInt64', Unsigned.ToDecimal, '18446744073709551615');
  var Sum: Double := 0.1;
  Sum := Sum + 0.2;
  Same('Double', Sum.ToDecimal, '0.3');
  Same('chained', Amount.ToDecimal.Percent(10).Round(2), '123.46');
end;

{ What System.SysUtils gives the other types is still there in a unit that uses System.Decimals. }
procedure CheckSysUtilsHelpers;
begin
  var Text := ' abc ';
  Chk('string', (Text.Trim = 'abc') and (Text.Length = 5) and Text.Contains('b') and (Length('a,b'.Split([','])) = 2) and
    ('12'.ToInteger = 12) and (string.Join('-', ['a', 'b']) = 'a-b') and string.IsNullOrEmpty('') and
    (Text.Chars[1] = 'a') and (string.Empty = ''));
  var Count := 12;
  Chk('Integer', (Count.ToString = '12') and (Integer.Parse('7') = 7) and (Count.ToHexString(4) = '000C') and
    (Integer.MaxValue = 2147483647));
  var Big: Int64 := 12;
  Chk('Int64', (Big.ToString = '12') and (Int64.Parse('7') = 7));
  var Amount: Currency := 1.5;
  Chk('Currency', (Amount.Trunc = 1) and (Currency.MaxValue > 1) and (Amount.ToString <> ''));
  var Real: Double := 1.5;
  Chk('Double', (Real.ToString <> '') and not Real.IsNan and (Double.MaxValue > 1));
  var Small: Byte := 9;
  Chk('Byte', Small.ToString = '9');
end;

procedure TDecimalUseTests.TheOtherHelpersStay;
begin
  CheckSysUtilsHelpers;
end;

{ Delphi's rule, one helper for a type: the last one, which inherits the one before }
{$push}{$modeswitch multihelpers-}
procedure TDecimalUseTests.TheOtherHelpersStayOneAtATime;
begin
  var Text := ' abc ';
  Chk('string', (Text.Trim = 'abc') and (Text.Length = 5) and ('12'.ToInteger = 12) and
    (string.Join('-', ['a', 'b']) = 'a-b') and string.IsNullOrEmpty('') and (Text.Chars[1] = 'a'));
  var Count := 12;
  Chk('Integer', (Count.ToString = '12') and (Integer.Parse('7') = 7) and (Count.ToDecimal = 12));
  var Amount: Currency := 1.5;
  Chk('Currency', (Amount.Trunc = 1) and (Amount.ToDecimal = 1.5));
  var Real: Double := 1.5;
  Chk('Double', (Real.ToString <> '') and (Real.ToDecimal = 1.5) and not Real.IsNan);
end;
{$pop}

initialization
  RegisterTest(TDecimalUseTests);
  RegisterTest(TDecimalsTests);

end.
