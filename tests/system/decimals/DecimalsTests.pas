unit DecimalsTests;

{ System.Decimals. The random cases are Python's (gen_cases.py). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Decimals,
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

initialization
  RegisterTest(TDecimalsTests);

end.
