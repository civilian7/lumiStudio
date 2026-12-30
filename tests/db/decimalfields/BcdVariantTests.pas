/// <summary>
///   The Variant of a decimal field (<c>Field.Value</c> of an <c>ftFMTBcd</c>) in arithmetic: the digits are kept whatever the
///   other operand is, and what a Double does with dates, Null and whole numbers is done here too.
/// </summary>
unit BcdVariantTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
  System.Variants,
  System.Decimals,
  Data.FmtBcd,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TBcdVariantTests = class(TTestCase)
  private
    /// <summary>The value is a decimal Variant of these digits.</summary>
    procedure IsDecimal(const AExpected: string; const AValue: Variant; const AName: string);
  published
    procedure WithWholeNumbers;
    procedure WithRealNumbers;
    procedure WithTexts;
    procedure WithNull;
    procedure WithDates;
    procedure Signs;
    procedure WholeNumberOperators;
    procedure Compares;
    procedure IsANumber;
    /// <summary>Assigned to a whole number a fraction is rounded as Double's is: the half goes to the even number.</summary>
    procedure ToWholeNumbers;
    procedure ToWholeNumbers_TooLong;
    procedure ToOtherTypes;
    procedure Divides;
    procedure Divides_ByZero;
    procedure Divides_ToTheLastPlace;
  end;

implementation

const
  Long = '12345678901234567890.123456';

function Dec(const AText: string): Variant;
begin
  Result := VarFMTBcdCreate(StrToBCD(AText, TFormatSettings.Invariant));
end;

function Quotient(const ALeft, ARight: string): string;
begin
  var Answer: TBcd;
  BCDDivide(StrToBCD(ALeft, TFormatSettings.Invariant), StrToBCD(ARight, TFormatSettings.Invariant), Answer);
  Result := string(BCDToStr(Answer, TFormatSettings.Invariant));
end;

procedure TBcdVariantTests.IsDecimal(const AExpected: string; const AValue: Variant; const AName: string);
begin
  Chk.IsTrue(VarIsFMTBcd(AValue), AName + ' is a ' + VarTypeAsText(VarType(AValue)));
  Chk.AreEqual(AExpected, string(BCDToStr(VarToBCD(AValue), TFormatSettings.Invariant)), AName);
end;

procedure TBcdVariantTests.WithWholeNumbers;
begin
  var Value := Dec(Long);
  IsDecimal('24691357802469135780.246912', 2 * Value, '2 * Value');
  IsDecimal('24691357802469135780.246912', Value * 2, 'Value * 2');
  IsDecimal('12345678901234567891.123456', 1 + Value, '1 + Value');
  IsDecimal('-12345678901234567889.123456', 1 - Value, '1 - Value');
  IsDecimal('0.5', 1 / Dec('2'), '1 / Value');
  var Whole: Int64 := 9007199254740993;
  IsDecimal('9007199254740994.5', Variant(Whole) + Dec('1.5'), 'Int64 + Value');
end;

procedure TBcdVariantTests.WithRealNumbers;
begin
  var Real: Double := 1.1;
  IsDecimal('13580246791358024679.1358016', Real * Dec(Long), 'Double * Value');
  IsDecimal('13580246791358024679.1358016', Dec(Long) * Real, 'Value * Double');
  { a Single assigned to a Variant becomes a Double there: this one is made a Single }
  IsDecimal('2.2', VarAsType(1.1, varSingle) * Dec('2'), 'Single * Value');
  var Money: Currency := 1.25;
  IsDecimal('12345678901234567891.373456', Variant(Money) + Dec(Long), 'Currency + Value');
  IsDecimal('12345678901234567891.373456', Dec(Long) + Variant(Money), 'Value + Currency');
  { an amount of 19 digits, which a Double does not hold }
  Money := 900000000000000.0001;
  IsDecimal('900000000000001.0001', Variant(Money) + Dec('1'), 'a long Currency + Value');
end;

procedure TBcdVariantTests.WithTexts;
begin
  IsDecimal('3.1', '2' + Dec('1.1'), 'text + Value');
  IsDecimal('3.1', Dec('1.1') + '2', 'Value + text');
  Chk.WillRaise(procedure begin var Sum: Variant := 'a' + Dec('1.1'); end, EVariantError, 'a text that is no number');
end;

procedure TBcdVariantTests.WithNull;
begin
  Chk.IsTrue(VarIsNull(Dec('1.1') + Null), 'Value + Null');
  Chk.IsTrue(VarIsNull(Null + Dec('1.1')), 'Null + Value');
  Chk.IsTrue(VarIsNull(Null * Dec('1.1')), 'Null * Value');
  Chk.IsTrue(VarIsNull(Dec('1.1') / Null), 'Value / Null');
end;

procedure TBcdVariantTests.WithDates;
begin
  var Day: TDateTime := EncodeDate(2026, 12, 27);
  var Later: Variant := Variant(Day) + Dec('2');
  Chk.IsTrue(VarIsType(Later, varDate), 'a date and a number of days is a date');
  Chk.AreEqual('2026-12-29', FormatDateTime('yyyy"-"mm"-"dd', Later));
  Later := Dec('2') + Variant(Day);
  Chk.AreEqual('2026-12-29', FormatDateTime('yyyy"-"mm"-"dd', Later));
end;

procedure TBcdVariantTests.Signs;
begin
  IsDecimal('-' + Long, -Dec(Long), '-Value');
  IsDecimal(Long, -(-Dec(Long)), '-(-Value)');
  IsDecimal('0', -Dec('0'), '-0');
  IsDecimal(Long, +Dec(Long), '+Value');
end;

procedure TBcdVariantTests.WholeNumberOperators;
begin
  var Value := Dec('7');
  Chk.AreEqual(3, Integer(Value div 2), 'div');
  Chk.AreEqual(1, Integer(Value mod 2), 'mod');
  Chk.AreEqual(2, Integer(15 div Value), 'whole div Value');
  Chk.AreEqual(3, Integer(Value and 3), 'and');
  Chk.AreEqual(-8, Integer(not Value), 'not');
  Chk.AreEqual(28, Integer(Value shl 2), 'shl');
  { 2.5 is 2 first, as a Double's is }
  Chk.AreEqual(1, Integer(Dec('2.5') div 2), 'a fraction');
  Chk.WillRaise(procedure begin var Sum: Variant := Dec(Long) div 2; end, EVariantOverflowError, 'more than an Int64 holds');
end;

procedure TBcdVariantTests.Compares;
begin
  var Real: Double := 1.1;
  Chk.IsTrue(Dec('1.1') = Real, 'Value = Double');
  Chk.IsTrue(Real = Dec('1.10'), 'Double = Value');
  Chk.IsTrue(2 > Dec('1.1'), 'whole > Value');
  Chk.IsTrue(Dec(Long) > Dec('12345678901234567890.123455'), 'the last digit counts');
  Chk.IsTrue(Dec(Long) <> Dec('12345678901234567890.123455'), 'the last digit differs');
  Chk.IsTrue(Dec('1.1') = '1.1', 'Value = text');
end;

procedure TBcdVariantTests.IsANumber;
begin
  Chk.IsTrue(VarIsNumeric(Dec('1.1')), 'VarIsNumeric');
  Chk.IsFalse(VarIsFloat(Dec('1.1')), 'it is no real number');
  Chk.IsFalse(VarIsOrdinal(Dec('1')), 'nor a whole one');
  Chk.IsFalse(VarIsNumeric('1'), 'a text is not');
  Chk.IsFalse(VarIsNumeric(Null), 'Null is not');
end;

procedure TBcdVariantTests.ToWholeNumbers;
const
  Samples: array of string = ['0', '1.4', '1.5', '1.6', '2.5', '3.5', '-1.5', '-2.5', '-0.5', '0.5', '2147483646.5'];
begin
  for var Text in Samples do
  begin
    var Real: Variant := StrToFloat(Text, TFormatSettings.Invariant);
    var FromReal: Integer := Real;
    var FromDecimal: Integer := Dec(Text);
    Chk.AreEqual(FromReal, FromDecimal, Text);
    var LongReal: Int64 := Real;
    var LongDecimal: Int64 := Dec(Text);
    Chk.AreEqual(LongReal, LongDecimal, Text + ' as an Int64');
  end;

  { all the digits decide, not the first 15 }
  var Whole: Int64 := Dec('2.50000000000000000001');
  Chk.AreEqual(Int64(3), Whole, 'a little more than the half');
  Whole := Dec('9223372036854775807.4');
  Chk.AreEqual(High(Int64), Whole, 'the largest Int64');
  Whole := Dec('9007199254740993');
  Chk.AreEqual(Int64(9007199254740993), Whole, 'a whole number a Double does not hold');
  var Unsigned: UInt64 := Dec('18446744073709551615');
  Chk.IsTrue(Unsigned = High(UInt64), 'the largest UInt64');
end;

procedure TBcdVariantTests.ToWholeNumbers_TooLong;
begin
  Chk.WillRaise(procedure begin var Whole: Integer := Dec('2147483648'); end, EVariantError, 'Integer');
  Chk.WillRaise(procedure begin var Whole: Integer := Dec('2147483647.5'); end, EVariantError, 'Integer, by rounding');
  Chk.WillRaise(procedure begin var Whole: Int64 := Dec('9223372036854775808'); end, EVariantError, 'Int64');
  Chk.WillRaise(procedure begin var Whole: UInt64 := Dec('-1'); end, EVariantError, 'UInt64');
  Chk.WillRaise(procedure begin var Money: Currency := Dec(Long); end, EVariantError, 'Currency');
end;

procedure TBcdVariantTests.ToOtherTypes;
begin
  var Real: Double := Dec('1.1');
  { Double(): a bare constant has 80 bits where Extended has them }
  Chk.IsTrue(Real = Double(1.1), 'Double');
  var Money: Currency := Dec('900000000000000.0001');
  Chk.AreEqual('900000000000000.0001', CurrToStr(Money, TFormatSettings.Invariant), 'Currency');
  Chk.AreEqual(Long, VarToStr(Dec(Long)).Replace(FormatSettings.DecimalSeparator, '.'), 'text');
end;

procedure TBcdVariantTests.Divides;
begin
  { these were 909091, 909.1 and 91 }
  Chk.AreEqual('909090.' + DupeString('90', 28) + '91', Quotient('1000000', '1.1'));
  Chk.AreEqual('909.090909090909090909090909090909090909090909090909090909090909', Quotient('1000', '1.1').Substring(0, 64));
  Chk.AreEqual('2.5', Quotient('10', '4'));
  Chk.AreEqual('25', Quotient('100', '4'));
  Chk.AreEqual('-2.5', Quotient('-10', '4'));
  Chk.AreEqual('2.5', Quotient('-10', '-4'));
  Chk.AreEqual('0', Quotient('0', '-4'));
  Chk.AreEqual('1000000000000000000000', Quotient('1', '0.000000000000000000001'));
  Chk.AreEqual('12345678901234567890.123456', Quotient('24691357802469135780.246912', '2'));
  Chk.AreEqual('2', Quotient('24691357802469135780.246912', '12345678901234567890.123456'));
end;

procedure TBcdVariantTests.Divides_ByZero;
begin
  Chk.WillRaise(procedure begin Quotient('1', '0'); end, eBCDException, 'the function');
  { a zero that came from a whole number is written with a digit: the division never ended }
  Chk.WillRaise(procedure begin var Answer: Variant := Dec('1.1') / 0; end, eBCDException, 'the operator');
end;

procedure TBcdVariantTests.Divides_ToTheLastPlace;
begin
  Chk.AreEqual('0.' + StringOfChar('6', 62) + '7', Quotient('2', '3'), 'rounded, half up');
  Chk.AreEqual('0.' + StringOfChar('3', 63), Quotient('1', '3'));
  Chk.WillRaise(procedure begin Quotient('1' + StringOfChar('0', 60), '0.00001'); end, eBCDOverflowException,
    'more than 64 digits before the point');
end;

initialization
  RegisterTest(TBcdVariantTests);
end.
