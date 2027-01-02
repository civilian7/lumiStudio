/// <summary>Currency mixed with a real number. Every expected value was measured on Delphi 13 Win64 (dcc64 37.0);
/// a Currency is compared as its Int64 (the value times 10000), so that no rounding of the test's own hides a digit.</summary>
unit CurrencyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  System.Classes,
  System.TypInfo,
  System.Rtti,
  fpcunit,
  testregistry,
  MoneySamples;
{$ENDREGION}

type
  /// <summary>Typed operands: the compiler computes with the real number and rounds once, to even, when the result
  /// becomes a Currency.</summary>
  TCurrencyStaticTests = class(TTestCase)
  published
    procedure Multiply_RealIsNotCutToFourDecimals;
    procedure Multiply_RoundsHalfToEven;
    procedure Add_ComputesAsReal;
    procedure Divide_ByReal;
    procedure Compare_AsReal;
  end;

  /// <summary>Variant operands: adding, subtracting and comparing make the real a Currency first, and that conversion
  /// rounds the exact value.</summary>
  TCurrencyVariantTests = class(TTestCase)
  published
    procedure RealToCurrency_ExactValueHalfToEven;
    procedure RealToCurrency_SingleAndDate;
    procedure RealToCurrency_LargeValues;
    procedure ToCurrency_OutOfRangeIsOverflow;
    procedure AddSubtract_RealBecomesCurrencyFirst;
    procedure Multiply_ComputesAsReal;
    procedure Divide_CurrencyByReal;
    procedure Divide_RealByCurrencyIsDouble;
    procedure Divide_ByZeroCurrency;
    procedure Compare_RealBecomesCurrencyFirst;
    procedure Integers;
    procedure Dates;
  end;

  /// <summary>Digits of a Double: 15 unless more are asked for, up to the 17 that read back as the same value.</summary>
  TFloatDigitsTests = class(TTestCase)
  published
    procedure Format_General;
    procedure Format_Exponent;
    procedure Format_DefaultsUnchanged;
    procedure FloatToStr_Unchanged;
    procedure FloatToStrF_Precision;
    procedure Number_Digits;
    procedure SingleAndCurrency_Digits;
  end;

  /// <summary>A Double, an Int64 or a text that becomes a Currency in the library, not in an assignment.</summary>
  TCurrencyConversionTests = class(TTestCase)
  published
    procedure FloatToCurr_WholeAmounts;
    procedure FloatToCurr_OutOfRange;
    procedure CurrToFloat_NearestDouble;
    procedure CurrBeyondFloat_OnlyLostAmounts;
    procedure FloatToAmount_TheShortest;
    procedure Value_FloatAndInteger;
    procedure Property_FromDouble;
  end;

  /// <summary>SetPropValue takes what GetPropValue gave: an enumeration's or a set's name is a UnicodeString.</summary>
  TPropValueTests = class(TTestCase)
  published
    procedure SetPropValue_TakesNamesAsUnicodeStrings;
  end;

implementation

type
  TPropSample = class(TPersistent)
  private
    FAlignment: TAlignment;
    FAnchors: TShiftState;
    FActive: Boolean;
    FPrice: Currency;
  published
    property Alignment: TAlignment read FAlignment write FAlignment;
    property Shift: TShiftState read FAnchors write FAnchors;
    property Active: Boolean read FActive write FActive;
    property Price: Currency read FPrice write FPrice;
  end;

procedure TPropValueTests.SetPropValue_TakesNamesAsUnicodeStrings;
begin
  var Sample := TPropSample.Create;
  try
    Sample.Alignment := taCenter;
    Sample.Shift := [ssShift, ssCtrl];
    Sample.Active := True;

    var Names: TArray<string> := ['Alignment', 'Shift', 'Active'];
    for var I := 0 to High(Names) do
    begin
      var Kept := GetPropValue(Sample, Names[I]);
      SetPropValue(Sample, Names[I], Kept);
    end;

    AssertTrue('the enumeration as it was', Sample.Alignment = taCenter);
    AssertTrue('the set as it was', Sample.Shift = [ssShift, ssCtrl]);
    AssertTrue('the boolean as it was', Sample.Active);

    var Name: string := 'taRightJustify';
    SetPropValue(Sample, 'Alignment', Name);
    AssertTrue('a name in a UnicodeString', Sample.Alignment = taRightJustify);

    var Flag: string := 'False';
    SetPropValue(Sample, 'Active', Flag);
    AssertFalse('a boolean''s name', Sample.Active);
  finally
    Sample.Free;
  end;
end;

function Scaled(const AValue: Currency): Int64;
begin
  Result := PInt64(@AValue)^;
end;

function CurrencyOf(AScaled: Int64): Currency;
begin
  PInt64(@Result)^ := AScaled;
end;

{ a Variant that holds a Double, whatever type the compiler gives a literal }
function RealVariant(const AValue: Double): Variant;
begin
  Result := AValue;
end;

{ a Variant that holds a Single: assigning one gives a Double here, a Single in Delphi }
function SingleVariant(const AValue: Single): Variant;
begin
  Result := Unassigned;
  TVarData(Result).VType := varSingle;
  TVarData(Result).VSingle := AValue;
end;

function CurrencyVariant(AScaled: Int64): Variant;
begin
  Result := CurrencyOf(AScaled);
end;

{ the Currency in a Variant, times 10000; Low(Int64) when it holds another type }
function ScaledOf(const AValue: Variant): Int64;
begin
  if VarType(AValue) <> varCurrency then
    Exit(Low(Int64));
  Result := Scaled(TVarData(AValue).VCurrency);
end;

function Invariant: TFormatSettings;
begin
  Result := TFormatSettings.Invariant;
end;

const
  { whole amounts a Double holds, whose product with 10000 it does not }
  WholeAmounts: array[0..4] of Int64 = (14411518807587, -14411518807587, 100000000000001, 900000000000001,
    -922337203685477);

procedure TCurrencyConversionTests.FloatToCurr_WholeAmounts;
begin
  for var Amount in WholeAmounts do
  begin
    var Real: Double := Amount;
    AssertEquals(IntToStr(Amount), Amount * 10000, Scaled(FloatToCurr(Real)));
  end;
end;

procedure TCurrencyConversionTests.FloatToCurr_OutOfRange;
begin
  var Amount: Currency := 7;
  for var Real: Double in TArray<Double>.Create(922337203685478.0, -922337203685478.0, 1e300) do
    AssertFalse(FloatToStr(Real), TryFloatToCurr(Real, Amount));
end;

procedure TCurrencyConversionTests.CurrToFloat_NearestDouble;
begin
  for var Text in MoneyTexts do
    AssertTrue(Text, CurrToFloat(MoneyOf(Text)) = StrToFloat(Text, Invariant));

  { every amount below 2^39 comes back }
  RandSeed := 20261226;
  for var I := 1 to 100000 do
  begin
    var Raw := Int64(Random(Int64(5497558138880000)));
    if Odd(I) then
      Raw := -Raw;
    if Scaled(FloatToCurr(CurrToFloat(CurrencyOf(Raw)))) <> Raw then
      Fail(IntToStr(Raw));
  end;

  { above it the Double is still the one its text reads as }
  for var I := 1 to 20000 do
  begin
    var Amount := CurrencyOf(Random(High(Int64)));
    if CurrToFloat(Amount) <> StrToFloat(CurrToStr(Amount, Invariant), Invariant) then
      Fail(CurrToStr(Amount, Invariant));
  end;
end;

procedure TCurrencyConversionTests.CurrBeyondFloat_OnlyLostAmounts;

  function Beyond(const AText: string): Boolean;
  begin
    var Amount: Currency;
    Result := TryCurrBeyondFloat(AText, StrToFloat(AText, Invariant), Amount, Invariant);
    if Result then
      AssertEquals(AText, RawOf(MoneyOf(AText)), Scaled(Amount));
  end;

begin
  AssertTrue('largest', Beyond('922337203685477.5807'));
  AssertTrue('smallest', Beyond('-922337203685477.5807'));
  AssertTrue('zeros after it', Beyond('922337203685477.580700'));
  AssertFalse('a small amount', Beyond('1234.5678'));
  AssertFalse('a whole amount', Beyond('900000000000001'));
  AssertFalse('five decimals are no amount', Beyond('922337203685477.12345'));
  AssertFalse('out of range', Beyond('922337203685477.5808'));
  AssertFalse('an exponent', Beyond('1e14'));
end;

procedure TCurrencyConversionTests.FloatToAmount_TheShortest;
begin
  for var Text in ['8069863259336.4', '-8069863259336.4', '549755813888.1', '12345678901234.56', '123456789012345.67', '0.0001',
    '1234.5678', '900000000000001', '-922337203685477', '0'] do
    AssertEquals(Text, RawOf(MoneyOf(Text)), Scaled(FloatToAmount(StrToFloat(Text, Invariant))));
  AssertEquals('no amount: the nearest', 3333, Scaled(FloatToAmount(1 / 3)));
  AssertFalse('a longer amount of the same Double', CurrFitsFloat(MoneyOf('8069863259336.4004')));
  AssertTrue(CurrFitsFloat(MoneyOf('8069863259336.4')));

  { every amount that fits comes back, and no Double gives one it does not have }
  for var I := 1 to 100000 do
  begin
    var Amount: Currency;
    PInt64(@Amount)^ := Int64(I) * 92233720368547 - I * 7919;
    var Real := CurrToFloat(Amount);
    AssertTrue('the same Double', CurrToFloat(FloatToAmount(Real)) = Real);
    AssertEquals('fits', CurrFitsFloat(Amount), Scaled(FloatToAmount(Real)) = Scaled(Amount));
  end;

  var IsRefused := False;
  try
    FloatToAmount(1e16);
  except
    on E: EConvertError do
      IsRefused := True;
  end;
  AssertTrue('out of range', IsRefused);
end;

procedure TCurrencyConversionTests.Value_FloatAndInteger;
begin
  for var Amount in WholeAmounts do
  begin
    var Real: Double := Amount;
    AssertEquals('Double ' + IntToStr(Amount), Amount * 10000, Scaled(TValue.From<Double>(Real).AsType<Currency>));
    AssertEquals('Int64 ' + IntToStr(Amount), Amount * 10000, Scaled(TValue.From<Int64>(Amount).AsType<Currency>));
  end;

  for var Text in MoneyTexts do
    AssertEquals(Text, RawOf(MoneyOf(Text)), Scaled(TValue.From<Currency>(MoneyOf(Text)).AsType<Currency>));
end;

procedure TCurrencyConversionTests.Property_FromDouble;
begin
  var Sample := TPropSample.Create;
  try
    for var Amount in WholeAmounts do
    begin
      SetFloatProp(Sample, 'Price', Amount);
      AssertEquals('SetFloatProp ' + IntToStr(Amount), Amount * 10000, Scaled(Sample.Price));
    end;
  finally
    Sample.Free;
  end;
end;

{ TCurrencyStaticTests }

procedure TCurrencyStaticTests.Multiply_RealIsNotCutToFourDecimals;
begin
  var Amount: Currency := 1000000;
  var Rate: Double := 0.03545;

  var Product: Currency := Amount * Rate;
  AssertEquals('1000000 * 0.03545', Int64(354500000), Scaled(Product));
  AssertEquals('Round(C * A)', Int64(35450), Round(Amount * Rate));
  AssertTrue('C * A = 35450', Amount * Rate = 35450);

  Product := Rate * Amount;
  AssertEquals('0.03545 * 1000000', Int64(354500000), Scaled(Product));
end;

procedure TCurrencyStaticTests.Multiply_RoundsHalfToEven;
begin
  var Half: Double := 0.5;

  var Product: Currency := CurrencyOf(5) * Half;
  AssertEquals('0.0005 * 0.5', Int64(2), Scaled(Product));
  Product := CurrencyOf(15) * Half;
  AssertEquals('0.0015 * 0.5', Int64(8), Scaled(Product));
  Product := CurrencyOf(25) * Half;
  AssertEquals('0.0025 * 0.5', Int64(12), Scaled(Product));
  Product := CurrencyOf(-15) * Half;
  AssertEquals('-0.0015 * 0.5', Int64(-8), Scaled(Product));
end;

procedure TCurrencyStaticTests.Add_ComputesAsReal;
begin
  var Amount: Currency := 1000000;
  var Rate: Double := 0.03545;

  { the sum is rounded, not the real: a Variant gives 1000000.0355 }
  var Sum: Currency := Amount + Rate;
  AssertEquals('1000000 + 0.03545', Int64(10000000354), Scaled(Sum));

  var Small: Double := 0.00005;
  Sum := CurrencyOf(1000000) + Small;
  AssertEquals('100 + 0.00005', Int64(1000000), Scaled(Sum));
end;

procedure TCurrencyStaticTests.Divide_ByReal;
begin
  var Ten: Currency := 10;
  var Three: Double := 3;

  var Quotient: Currency := Ten / Three;
  AssertEquals('10 / 3', Int64(33333), Scaled(Quotient));

  var Rate: Double := 0.03545;
  Quotient := CurrencyOf(10000000000) / Rate;
  AssertEquals('1000000 / 0.03545', Int64(282087447109), Scaled(Quotient));
end;

procedure TCurrencyStaticTests.Compare_AsReal;
begin
  var Amount: Currency := 1.5;
  var Near: Double := 1.50004;

  AssertFalse('1.5 = 1.50004', Amount = Near);
  AssertTrue('1.5 < 1.50004', Amount < Near);
end;

{ TCurrencyVariantTests }

procedure TCurrencyVariantTests.RealToCurrency_ExactValueHalfToEven;
const
  Reals: array[0..11] of Double = (0.00005, 0.00015, 0.00025, 0.00035, 0.00045, -0.00005, -0.00025, 0.03545, 0.03555,
    1.00025, 123456789.12355, 0.00004);
  { what the Double product rounded to even gives is 0, 1, 2, 4, 4, 0, -2, 354, 356, 10002, ...236, 0 }
  Expected: array[0..11] of Int64 = (1, 1, 3, 3, 4, -1, -3, 355, 355, 10003, 1234567891235, 0);
  { the product is exactly half: these have a tie and go to the even one }
  Ties: array[0..5] of Double = (0.03125, 0.09375, 0.15625, 0.21875, -0.03125, -0.09375);
  TieExpected: array[0..5] of Int64 = (312, 938, 1562, 2188, -312, -938);
begin
  for var I := 0 to High(Reals) do
  begin
    var Source := RealVariant(Reals[I]);
    var Assigned: Currency := Source;
    AssertEquals('C := V of ' + FloatToStr(Reals[I]), Expected[I], Scaled(Assigned));
    AssertEquals('VarAsType of ' + FloatToStr(Reals[I]), Expected[I], ScaledOf(VarAsType(Source, varCurrency)));
  end;

  for var I := 0 to High(Ties) do
  begin
    var Assigned: Currency := RealVariant(Ties[I]);
    AssertEquals('a tie: ' + FloatToStr(Ties[I]), TieExpected[I], Scaled(Assigned));
  end;
end;

procedure TCurrencyVariantTests.RealToCurrency_SingleAndDate;
begin
  var Small: Single := 0.00015;
  var Source := SingleVariant(Small);
  AssertEquals(varSingle, VarType(Source));
  var Assigned: Currency := Source;
  AssertEquals('Single 0.00015 is above the half', Int64(2), Scaled(Assigned));

  Small := 0.00005;
  Source := SingleVariant(Small);
  Assigned := Source;
  AssertEquals('Single 0.00005 is below the half', Int64(0), Scaled(Assigned));

  Assigned := VarFromDateTime(0.09375);
  AssertEquals('a date', Int64(938), Scaled(Assigned));
end;

procedure TCurrencyVariantTests.RealToCurrency_LargeValues;
begin
  var Assigned: Currency := RealVariant(922337203685477.0);
  AssertEquals('the largest whole number', Int64(9223372036854770000), Scaled(Assigned));

  Assigned := RealVariant(-922337203685477.0);
  AssertEquals(Int64(-9223372036854770000), Scaled(Assigned));

  Assigned := RealVariant(900000000000000.0);
  AssertEquals(Int64(9000000000000000000), Scaled(Assigned));

  Assigned := RealVariant(1000000.03545);
  AssertEquals(Int64(10000000354), Scaled(Assigned));
end;

procedure TCurrencyVariantTests.ToCurrency_OutOfRangeIsOverflow;

  procedure Overflows(const AName: string; const ASource: Variant);
  begin
    var Raised := '';
    try
      var Assigned: Currency := ASource;
      Raised := 'nothing, the value is ' + IntToStr(Scaled(Assigned));
    except
      on E: Exception do
        Raised := string(E.ClassName);
    end;
    AssertEquals(AName, 'EVariantOverflowError', Raised);
  end;

begin
  Overflows('1E15', RealVariant(1e15));
  Overflows('-1E15', RealVariant(-1e15));
  Overflows('1E19', RealVariant(1e19));

  var Wide: Int64 := 1000000000000000;
  Overflows('Int64 1E15', Wide);
  var Unsigned: UInt64 := 1000000000000000;
  Overflows('UInt64 1E15', Unsigned);

  Wide := 900000000000000;
  var Assigned: Currency := Variant(Wide);
  AssertEquals('Int64 9E14', Int64(9000000000000000000), Scaled(Assigned));

  var Raised := '';
  try
    var Sum := CurrencyVariant(10000) + RealVariant(1e19);
    Raised := 'nothing';
  except
    on E: Exception do
      Raised := string(E.ClassName);
  end;
  AssertEquals('adding 1E19', 'EVariantOverflowError', Raised);
end;

procedure TCurrencyVariantTests.AddSubtract_RealBecomesCurrencyFirst;
begin
  var Million := CurrencyVariant(10000000000);
  var Rate := RealVariant(0.03545);

  { 0.03545 is 0.0355 as a Currency; in code the sum is 1000000.0354 }
  AssertEquals('1000000 + 0.03545', Int64(10000000355), ScaledOf(Million + Rate));
  AssertEquals('0.03545 + 1000000', Int64(10000000355), ScaledOf(Rate + Million));
  AssertEquals('1000000 - 0.03545', Int64(9999999645), ScaledOf(Million - Rate));
  AssertEquals('0.03545 - 1000000', Int64(-9999999645), ScaledOf(Rate - Million));

  var Amount := CurrencyVariant(15000);
  AssertEquals('1.5 + 0.00004', Int64(15000), ScaledOf(Amount + RealVariant(0.00004)));
  AssertEquals('1.5 + 0.00005', Int64(15001), ScaledOf(Amount + RealVariant(0.00005)));
  AssertEquals('1.5 - 0.00005', Int64(14999), ScaledOf(Amount - RealVariant(0.00005)));
  AssertEquals('0.00005 - 1.5', Int64(-14999), ScaledOf(RealVariant(0.00005) - Amount));
  AssertEquals('-1.5 + 0.00005', Int64(-14999), ScaledOf(CurrencyVariant(-15000) + RealVariant(0.00005)));
  AssertEquals('0.0001 + 0.00006', Int64(2), ScaledOf(CurrencyVariant(1) + RealVariant(0.00006)));
  AssertEquals('0.0002 - 0.00005', Int64(1), ScaledOf(CurrencyVariant(2) - RealVariant(0.00005)));

  var Tenth: Single := 0.1;
  AssertEquals('1.5 + Single 0.1', Int64(16000), ScaledOf(Amount + SingleVariant(Tenth)));
end;

procedure TCurrencyVariantTests.Multiply_ComputesAsReal;
begin
  var Million := CurrencyVariant(10000000000);
  var Rate := RealVariant(0.03545);

  AssertEquals('1000000 * 0.03545', Int64(354500000), ScaledOf(Million * Rate));
  AssertEquals('0.03545 * 1000000', Int64(354500000), ScaledOf(Rate * Million));

  { the real is not a Currency first: 0.00004 would be 0 }
  AssertEquals('1.5 * 0.00004', Int64(1), ScaledOf(CurrencyVariant(15000) * RealVariant(0.00004)));
  AssertEquals('100 * 0.00005', Int64(50), ScaledOf(CurrencyVariant(1000000) * RealVariant(0.00005)));

  var Half := RealVariant(0.5);
  AssertEquals('0.0005 * 0.5', Int64(2), ScaledOf(CurrencyVariant(5) * Half));
  AssertEquals('0.0015 * 0.5', Int64(8), ScaledOf(CurrencyVariant(15) * Half));
  AssertEquals('0.5 * 0.0025', Int64(12), ScaledOf(Half * CurrencyVariant(25)));
  AssertEquals('-0.0015 * 0.5', Int64(-8), ScaledOf(CurrencyVariant(-15) * Half));
end;

procedure TCurrencyVariantTests.Divide_CurrencyByReal;
begin
  AssertEquals('1000000 / 0.03545', Int64(282087447109),
    ScaledOf(CurrencyVariant(10000000000) / RealVariant(0.03545)));
  AssertEquals('1.5 / 0.00004', Int64(375000000), ScaledOf(CurrencyVariant(15000) / RealVariant(0.00004)));
  AssertEquals('1 / 3', Int64(3333), ScaledOf(CurrencyVariant(10000) / RealVariant(3)));
  AssertEquals('2 / 3', Int64(6667), ScaledOf(CurrencyVariant(20000) / RealVariant(3)));
  AssertEquals('0.0003 / 2', Int64(2), ScaledOf(CurrencyVariant(3) / RealVariant(2)));
  AssertEquals('0.0001 / 2', Int64(0), ScaledOf(CurrencyVariant(1) / RealVariant(2)));
end;

procedure TCurrencyVariantTests.Divide_RealByCurrencyIsDouble;

  procedure Gives(const AName: string; const ADividend, ADivisor: Variant; ADividendScaled, ADivisorScaled: Int64);
  begin
    var Quotient := ADividend / ADivisor;
    AssertEquals(AName + ': a Double', varDouble, VarType(Quotient));

    var Expected: Double := ADividendScaled;
    Expected := Expected / ADivisorScaled;
    AssertTrue(AName + ': ' + FloatToStr(TVarData(Quotient).VDouble), TVarData(Quotient).VDouble = Expected);
  end;

begin
  { above 2^53 the two scaled values are not Doubles: the quotient is rounded once, not three times }
  var Large: Double := 922337203685477.0;
  var Divisor: Currency := 1.5;
  var Exact: Variant := Large;
  var Rate: Variant := Divisor;
  var Ratio := Exact / Rate;
  AssertTrue('a large dividend: ' + FloatToStr(TVarData(Ratio).VDouble), TVarData(Ratio).VDouble = 614891469123651.375);
  var NotANumber: Double := 0;
  PInt64(@NotANumber)^ := Int64($7FF8000000000000);
  var Odd: Variant := NotANumber;
  var AsCurrency: Currency := Odd;
  AssertTrue('not a number: the lowest Currency, no error', PInt64(@AsCurrency)^ = Low(Int64));
  { the dividend is a Currency first (0.0355), the quotient is not rounded: 3.55E-8 and not 3.545E-8 or 0 }
  Gives('0.03545 / 1000000', RealVariant(0.03545), CurrencyVariant(10000000000), 355, 10000000000);
  Gives('0.00005 / 1.5', RealVariant(0.00005), CurrencyVariant(15000), 1, 15000);
  Gives('0.00004 / 1.5', RealVariant(0.00004), CurrencyVariant(15000), 0, 15000);
  Gives('0.5 / 0.0015', RealVariant(0.5), CurrencyVariant(15), 5000, 15);
  Gives('0.5 / 0.0003', RealVariant(0.5), CurrencyVariant(3), 5000, 3);
  Gives('2 / 900000000000000', RealVariant(2), CurrencyVariant(9000000000000000000), 20000, 9000000000000000000);

  var Count: Integer := 3;
  Gives('3 / 10.5', Count, CurrencyVariant(105000), 30000, 105000);
end;

procedure TCurrencyVariantTests.Divide_ByZeroCurrency;
begin
  var Raised := '';
  try
    var Quotient := RealVariant(2) / CurrencyVariant(0);
    Raised := 'nothing';
  except
    on E: Exception do
      Raised := string(E.ClassName);
  end;
  AssertEquals('EZeroDivide', Raised);
end;

procedure TCurrencyVariantTests.Compare_RealBecomesCurrencyFirst;
begin
  var Amount := CurrencyVariant(15000);
  var Near := RealVariant(1.50004);

  AssertTrue('1.5 = 1.50004', Amount = Near);
  AssertTrue('1.50004 = 1.5', Near = Amount);
  AssertFalse('1.5 <> 1.50004', Amount <> Near);
  AssertFalse('1.5 < 1.50004', Amount < Near);
  AssertTrue('1.5 >= 1.50004', Amount >= Near);

  var Above := RealVariant(1.5001);
  AssertTrue('1.5 < 1.5001', Amount < Above);
  AssertTrue('1.5001 > 1.5', Above > Amount);
  AssertTrue('1.5 <> 1.5001', Amount <> Above);

  AssertTrue('0.0001 = 0.00006', CurrencyVariant(1) = RealVariant(0.00006));
  AssertTrue('0.0001 = 0.00005', CurrencyVariant(1) = RealVariant(0.00005));
  AssertTrue('0.1 = 0.1', CurrencyVariant(1000) = RealVariant(0.1));
  AssertTrue('1000000 > 0.03545', CurrencyVariant(10000000000) > RealVariant(0.03545));
  AssertTrue('0.03545 < 1000000', RealVariant(0.03545) < CurrencyVariant(10000000000));
end;

procedure TCurrencyVariantTests.Integers;
begin
  var Amount := CurrencyVariant(105000);
  var Count: Integer := 3;
  var Three: Variant := Count;

  AssertEquals('10.5 + 3', Int64(135000), ScaledOf(Amount + Three));
  AssertEquals('3 - 10.5', Int64(-75000), ScaledOf(Three - Amount));
  AssertEquals('10.5 * 3', Int64(315000), ScaledOf(Amount * Three));
  AssertEquals('10.5 / 3', Int64(35000), ScaledOf(Amount / Three));
  AssertEquals('2 / 3', Int64(6667), ScaledOf(CurrencyVariant(20000) / Three));
  AssertTrue('3 = 3', CurrencyVariant(30000) = Three);
  AssertTrue('10.5 > 3', Amount > Three);
  AssertEquals('-10.5', Int64(-105000), ScaledOf(-Amount));
end;

procedure TCurrencyVariantTests.Dates;
begin
  var Amount := CurrencyVariant(105000);
  var Day := VarFromDateTime(2.25);

  var Sum := Amount + Day;
  AssertEquals('10.5 + a date is a date', varDate, VarType(Sum));
  AssertTrue(TVarData(Sum).VDate = 12.75);

  var Product := Amount * Day;
  AssertEquals('10.5 * a date is a Double', varDouble, VarType(Product));
  AssertTrue(TVarData(Product).VDouble = 23.625);
end;

{ TFloatDigitsTests }

procedure TFloatDigitsTests.Format_General;
begin
  var Third: Double := 1 / 3;
  AssertEquals('0.33333333333333331', Format('%.17g', [Third], Invariant));
  AssertEquals('0.3333333333333333', Format('%.16g', [Third], Invariant));
  AssertEquals('0.333333333333333', Format('%.15g', [Third], Invariant));
  AssertEquals('18 is 17 of a Double', '0.33333333333333331', Format('%.18g', [Third], Invariant));
  AssertEquals('more than 18 is the default', '0.333333333333333', Format('%.19g', [Third], Invariant));
  AssertEquals('0.333333333333333', Format('%.20g', [Third], Invariant));
  AssertEquals(' 0.33333333333333331', Format('%20.17g', [Third], Invariant));

  { the digits are the correctly rounded ones. Delphi's own 17th digit is not always: it gives ...62 here, and 0.1
    where the 17 digits are 0.10000000000000001 }
  var TwoThirds: Double := -2 / 3;
  AssertEquals('-0.66666666666666663', Format('%.17g', [TwoThirds], Invariant));
  var Tenth: Double := 0.1;
  AssertEquals('0.10000000000000001', Format('%.17g', [Tenth], Invariant));
  AssertEquals('0.1', Format('%.16g', [Tenth], Invariant));

  var Whole: Double := 9007199254740992.0;
  AssertEquals('16 digits fit', '9007199254740992', Format('%.16g', [Whole], Invariant));
  AssertEquals('9007199254740992', Format('%.17g', [Whole], Invariant));

  var Exact: Double := 1234567.125;
  AssertEquals('1234567.125', Format('%.17g', [Exact], Invariant));
  var Half: Double := 0.5;
  AssertEquals('0.5', Format('%.17g', [Half], Invariant));
end;

procedure TFloatDigitsTests.Format_Exponent;
begin
  var Third: Double := 1 / 3;
  AssertEquals('3.3333333333333331E-001', Format('%.17e', [Third], Invariant));
  AssertEquals('3.333333333333333E-001', Format('%.16e', [Third], Invariant));
  AssertEquals('3.33333333333333E-001', Format('%.15e', [Third], Invariant));
  AssertEquals('3.33333333333333E-001', Format('%.20e', [Third], Invariant));

  var Large: Double := 1e22;
  AssertEquals('1.0000000000000000E+022', Format('%.17e', [Large], Invariant));
end;

procedure TFloatDigitsTests.Format_DefaultsUnchanged;
begin
  var Third: Double := 1 / 3;
  AssertEquals('0.333333333333333', Format('%g', [Third], Invariant));
  AssertEquals('3.33333333333333E-001', Format('%e', [Third], Invariant));
  AssertEquals('0.33', Format('%f', [Third], Invariant));
  AssertEquals('0.33', Format('%n', [Third], Invariant));
  AssertEquals('0.333', Format('%.3g', [Third], Invariant));
  AssertEquals('0.333333333333333', Format('%.15f', [Third], Invariant));

  var Tenth: Double := 0.1;
  AssertEquals('0.1', Format('%g', [Tenth], Invariant));
  AssertEquals('0.1', Format('%.15g', [Tenth], Invariant));

  var Large: Double := 123456789012345678.0;
  AssertEquals('1.23456789012346E17', Format('%g', [Large], Invariant));
end;

procedure TFloatDigitsTests.FloatToStr_Unchanged;
begin
  var Third: Double := 1 / 3;
  var Tenth: Double := 0.1;
  var Large: Double := 123456789012345678.0;
  var Whole: Double := 9007199254740993.0;

  AssertEquals('0.333333333333333', FloatToStr(Third, Invariant));
  AssertEquals('0.1', FloatToStr(Tenth, Invariant));
  AssertEquals('1.23456789012346E17', FloatToStr(Large, Invariant));
  AssertEquals('9.00719925474099E15', FloatToStr(Whole, Invariant));
  AssertEquals('-0.666666666666667', FloatToStr(-2 * Third, Invariant));
  AssertEquals('1E22', FloatToStr(1e22, Invariant));
  AssertEquals('the default precision', '0.333333333333333', FloatToStrF(Third, ffGeneral, -1, 0, Invariant));
  AssertEquals('0.333333333333333', VarToStr(RealVariant(Third)).Replace(FormatSettings.DecimalSeparator, '.'));
end;

procedure TFloatDigitsTests.FloatToStrF_Precision;
begin
  var Third: Double := 1 / 3;
  AssertEquals('0.33333333333333', FloatToStrF(Third, ffGeneral, 14, 0, Invariant));
  AssertEquals('0.333333333333333', FloatToStrF(Third, ffGeneral, 15, 0, Invariant));
  AssertEquals('0.3333333333333333', FloatToStrF(Third, ffGeneral, 16, 0, Invariant));
  AssertEquals('0.33333333333333331', FloatToStrF(Third, ffGeneral, 17, 0, Invariant));
  AssertEquals('no more than 17', '0.33333333333333331', FloatToStrF(Third, ffGeneral, 19, 0, Invariant));

  AssertEquals('3.33333333333333E-01', FloatToStrF(Third, ffExponent, 15, 2, Invariant));
  AssertEquals('3.3333333333333331E-01', FloatToStrF(Third, ffExponent, 17, 2, Invariant));
  AssertEquals('3.3333333333333331E-01', FloatToStrF(Third, ffExponent, 19, 2, Invariant));

  var Large: Double := 123456789012345678.0;
  AssertEquals('1.234567890123457E17', FloatToStrF(Large, ffGeneral, 16, 0, Invariant));
  AssertEquals('1.2345678901234568E17', FloatToStrF(Large, ffGeneral, 17, 0, Invariant));
  AssertEquals('1.2345678901234568E+17', FloatToStrF(Large, ffExponent, 17, 2, Invariant));

  { what reads back is the value itself }
  var Back: Double := StrToFloat(FloatToStrF(Third, ffGeneral, 17, 0, Invariant), Invariant);
  AssertTrue('17 digits read back', Back = Third);
  Back := StrToFloat(FloatToStrF(Third, ffGeneral, 15, 0, Invariant), Invariant);
  AssertFalse('15 digits do not', Back = Third);
end;

procedure TFloatDigitsTests.Number_Digits;
begin
  var Third: Double := 1 / 3;
  AssertEquals('0.333333333333333', FloatToStrF(Third, ffNumber, 18, 15, Invariant));
  AssertEquals('0.3333333333333333', FloatToStrF(Third, ffNumber, 18, 16, Invariant));
  AssertEquals('0.33333333333333331', FloatToStrF(Third, ffNumber, 18, 17, Invariant));
  AssertEquals('0.33333333333333331', Format('%.17n', [Third], Invariant));
  AssertEquals('0.33333333333333331', Format('%.17f', [Third], Invariant));

  var Amount: Double := 1234567.125;
  AssertEquals('1,234,567.13', Format('%n', [Amount], Invariant));
  AssertEquals('1,234,567.1250000000000000', Format('%.16n', [Amount], Invariant));
end;

procedure TFloatDigitsTests.SingleAndCurrency_Digits;
begin
  var Amount: Currency := 1234567.8901;
  AssertEquals('1234567.8901', Format('%.17g', [Amount], Invariant));
  AssertEquals('1234567.8901', Format('%g', [Amount], Invariant));
  AssertEquals('1234567.8901', CurrToStr(Amount, Invariant));
  AssertEquals('1234567.890', Format('%.3f', [Amount], Invariant));

  var Third: Single := 1 / 3;
  AssertEquals('a Single in Format is a Double', '0.333333343267441', Format('%g', [Third], Invariant));
  AssertEquals('0.3333333', FloatToStrF(Third, ffGeneral, 7, 0, Invariant));
  { its own eight digits: they read back as the Single }
  AssertEquals('0.33333334', FloatToStrF(Third, ffGeneral, 9, 0, Invariant));
  AssertEquals('0.333333343267441', FloatToStrF(Third, ffGeneral, 15, 0, Invariant));
end;

initialization
  RegisterTest(TCurrencyStaticTests);
  RegisterTest(TCurrencyVariantTests);
  RegisterTest(TFloatDigitsTests);
  RegisterTest(TCurrencyConversionTests);
  RegisterTest(TPropValueTests);
end.
