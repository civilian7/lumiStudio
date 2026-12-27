unit MathExpressionTests;

{ System.MathExpression. cases.txt holds random expressions with Python's answers (make_cases.py); the timing test
  writes what it measured to bench.txt beside the program. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Diagnostics,
  System.Threading,
  System.SyncObjs,
  System.Decimals,
  System.Lang,
  System.MathExpression,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TMathExpressionTests = class(TTestCase)
  private
    procedure Same(const AExpected, AText: string; AOptions: TMathOptions = []);
    procedure SameLocal(const AExpected, AText: string; const AFormat: TFormatSettings);
    procedure Wrong(const AText: string; AKind: TMathErrorKind; APosition: Integer);
    procedure WrongLocal(const AText: string; const AFormat: TFormatSettings; AKind: TMathErrorKind; APosition: Integer);
    procedure CheckError(E: EMathExpression; const AText: string; AKind: TMathErrorKind; APosition: Integer);
  published
    procedure Precedence;
    procedure PowersAndSigns;
    procedure Percent;
    procedure PlainPercent;
    procedure WholeDivision;
    procedure Logic;
    procedure Functions;
    procedure RoundingFunctions;
    procedure RoundingMatchesDecimals;
    procedure FloatFunctions;
    procedure WideCharacters;
    procedure ExactTenths;
    procedure ExactWholeNumbers;
    procedure CurrencyEnds;
    procedure Conversions;
    procedure Division;
    procedure PythonCases;
    procedure Korea;
    procedure Germany;
    procedure France;
    procedure CodeIgnoresLocale;
    procedure SyntaxErrors;
    procedure NumberErrors;
    procedure ValueErrors;
    procedure TryEvaluateReports;
    procedure Limits;
    procedure NothingRunsForever;
    procedure Variables;
    procedure RealLiteral;
    procedure MissingValues;
    procedure AskedVariables;
    procedure UserFunctions;
    procedure UserFunctionErrors;
    procedure OnlyTheChosenSide;
    procedure ManyThreads;
    procedure EnglishTexts;
    procedure ExplainSteps;
    procedure ExplainRounding;
    procedure ExplainChoices;
    procedure ExplainStopsAtError;
    procedure ExplainMatchesValue;
    procedure Speed;
  end;

implementation

{$embedstr CasesText 'cases.txt'}

function LocalFormat(APoint, AGroup: Char): TFormatSettings;
begin
  Result := FormatSettings;
  Result.DecimalSeparator := APoint;
  Result.ThousandSeparator := AGroup;
end;

function Korean: TFormatSettings;
begin
  Result := LocalFormat('.', ',');
end;

function German: TFormatSettings;
begin
  Result := LocalFormat(',', '.');
end;

function French: TFormatSettings;
begin
  Result := LocalFormat(',', #$202F);
end;

procedure TMathExpressionTests.Same(const AExpected, AText: string; AOptions: TMathOptions);
begin
  Chk.AreEqual(AExpected, TMathExpression.Evaluate(AText, AOptions).ToString, AText);
end;

procedure TMathExpressionTests.SameLocal(const AExpected, AText: string; const AFormat: TFormatSettings);
begin
  Chk.AreEqual(AExpected, TMathExpression.Evaluate(AText, AFormat).ToString, AText);
end;

procedure TMathExpressionTests.CheckError(E: EMathExpression; const AText: string; AKind: TMathErrorKind;
  APosition: Integer);
begin
  Chk.AreEqual(Ord(AKind), Ord(E.Kind), AText + ' kind: ' + E.Message);
  Chk.AreEqual(APosition, E.Position, AText + ' position: ' + E.Message);
end;

procedure TMathExpressionTests.Wrong(const AText: string; AKind: TMathErrorKind; APosition: Integer);
begin
  try
    TMathExpression.Evaluate(AText);
  except
    on E: EMathExpression do
    begin
      CheckError(E, AText, AKind, APosition);
      Exit;
    end;
  end;

  Fail(AText + ': no error');
end;

procedure TMathExpressionTests.WrongLocal(const AText: string; const AFormat: TFormatSettings; AKind: TMathErrorKind;
  APosition: Integer);
begin
  try
    TMathExpression.Evaluate(AText, AFormat);
  except
    on E: EMathExpression do
    begin
      CheckError(E, AText, AKind, APosition);
      Exit;
    end;
  end;

  Fail(AText + ': no error');
end;

procedure TMathExpressionTests.Precedence;
begin
  Same('7', '1+2*3');
  Same('9', '(1+2)*3');
  Same('2', '10-5-3');
  Same('5', '20/2/2');
  Same('14', '2*3+4*2');
  Same('1', '1+2 = 3');
  Same('1', '1 = 1 and 2 = 2 or 1 = 2');
  Same('1', '1 = 1 or 1 = 1 and 1 = 2');
  Same('1', 'not 1 = 2');
  Same('0', 'not 1 = 2 and 0');
  Same('0.5', '.5');
  Same('5', '5.');
  Same('1500', '1.5e3');
  Same('0.015', '1.5E-2');
end;

procedure TMathExpressionTests.PowersAndSigns;
begin
  Same('-4', '-2^2');
  Same('4', '(-2)^2');
  Same('512', '2^3^2');
  Same('0.125', '2^-3');
  Same('-6', '2*-3');
  Same('6', '-2*-3');
  Same('3', '--3');
  Same('3', '+3');
  Same('-1', '2-+3');
  Same('1', '0^0');
  Same('2', '4^0.5');
  Same('0', '0^0.5');
  Same('1.21', '1.1^2');
  Same('1267650600228229401496703205376', '2^100');
end;

procedure TMathExpressionTests.Percent;
begin
  Same('0.1', '10%');
  Same('1320', '1200+10%');
  Same('1080', '1200-10%');
  Same('120', '1200*10%');
  Same('12000', '1200/10%');
  Same('3960', '1200*3+10%');
  Same('115.5', '100+5+10%');
  Same('95', '100-10%+5');
  Same('90', '100+-10%');
  Same('1200.1', '1200+(10%)');
  Same('1200.2', '1200+10%*2');
  Same('1200.01', '1200+10%^2');
  Same('1320', '1200+(4+6)%');
  Same('0.105', '10%+5%');
  Same('100.1', 'sum(100, 10%)');
  Same('1', '100 > 50%');

  var LExpression := TMathExpression.Create('price + rate%');
  try
    LExpression['price'] := 200;
    LExpression['rate'] := 15;
    Chk.AreEqual('230', LExpression.Value.ToString, 'a variable percentage');
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.PlainPercent;
begin
  Same('1200.1', '1200+10%', [moPlainPercent]);
  Same('1199.9', '1200-10%', [moPlainPercent]);
  Same('0.15', '10%+5%', [moPlainPercent]);
  Same('94.5', '100+5-10%');
  Same('104.9', '100+5-10%', [moPlainPercent]);
  Same('120', '1200*10%', [moPlainPercent]);
end;

procedure TMathExpressionTests.WholeDivision;
begin
  Same('3', '7 div 2');
  Same('1', '7 mod 2');
  Same('-3', '-7 div 2');
  Same('-1', '-7 mod 2');
  Same('1', '7 mod -2');
  Same('3', '7.5 div 2');
  Same('1.5', '7.5 MOD 2');
  Same('0.1', '1 mod 0.3');
end;

procedure TMathExpressionTests.Logic;
begin
  Same('1', '1 < 2');
  Same('0', '2 <= 1');
  Same('1', '2 <> 1');
  Same('1', '2 ≥ 2 and 1 ≤ 2 and 1 ≠ 2');
  Same('1', '5 and 3');
  Same('1', '0 or 7');
  Same('1', 'not 0');
  Same('1', '1.50 = 1.5');
  Same('0', '0 and 1/0');
  Same('1', '1 or 1/0');
end;

procedure TMathExpressionTests.Functions;
begin
  Same('1.5', 'abs(-1.5)');
  Same('-1', 'SIGN(-20)');
  Same('3', 'ROUND(2.5)');
  Same('-3', 'ROUND(-2.5)');
  Same('1.01', 'round(1.005, 2)');
  Same('1200', 'ROUND(1234, -2)');
  Same('-1', 'TRUNC(-1.9)');
  Same('1.23', 'TRUNC(1.239, 2)');
  Same('-1', 'CEIL(-1.9)');
  Same('1300', 'CEIL(1201, 100)');
  Same('-2', 'FLOOR(-1.1)');
  Same('1', 'MIN(3, 1, 2)');
  Same('3', 'MAX(3, 1, 2)');
  Same('0.6', 'SUM(0.1, 0.2, 0.3)');
  Same('2', 'AVG(1, 2, 3)');
  Same('1024', 'POWER(2, 10)');
  Same('10', 'IF(1 > 2, 5, 10)');
  Same('11', '1 + IF(2 > 1, 10, 20)');
end;

procedure TMathExpressionTests.RoundingFunctions;
begin
  { names and directions as in Excel }
  Same('3', 'ROUND(2.5, 0)');
  Same('-3', 'ROUND(-2.5, 0)');
  Same('12340', 'ROUNDDOWN(12345.6, -1)');
  Same('-12340', 'ROUNDDOWN(-12345.6, -1)');
  Same('12350', 'ROUNDUP(12341, -1)');
  Same('-12350', 'ROUNDUP(-12341, -1)');
  Same('0.13', 'ROUNDUP(0.121, 2)');
  Same('-1.23', 'TRUNC(-1.239, 2)');

  { the same directions, to a unit }
  Same('12340', 'MROUNDDOWN(12345.6, 10)');
  Same('-12340', 'MROUNDDOWN(-12345.6, 10)');
  Same('12500', 'MROUNDUP(12001, 500)');
  Same('-12500', 'MROUNDUP(-12001, 500)');
  Same('1.25', 'MROUND(1.225, 0.05)');
  Same('-1.25', 'MROUND(-1.225, 0.05)');
  Same('1.2', 'MROUND(1.2249, 0.05)');
  Same('500', 'MROUNDUP(500, 500)');

  { toward the larger and the smaller number }
  Same('-12340', 'CEIL(-12345, 10)');
  Same('-12350', 'FLOOR(-12345, 10)');
  Same('12350', 'CEILING(12345, 10)');
  Same('12340', 'FLOOR(12345, 10)');

  Wrong('MROUND(5, 0)', mkDomain, 1);
  Wrong('FLOOR(5, -10)', mkDomain, 1);
  Wrong('MROUND(5)', mkArguments, 1);
end;

procedure TMathExpressionTests.RoundingMatchesDecimals;
const
  { the function to a digit, the one to a unit, and TDecimal's way }
  CDigits: array[0..2] of string = ('ROUND', 'ROUNDUP', 'ROUNDDOWN');
  CUnits: array[0..2] of string = ('MROUND', 'MROUNDUP', 'MROUNDDOWN');
  CModes: array[0..2] of TDecimalRounding = (drHalfUp, drUp, drDown);
begin
  for var LValue in ['1234.5', '-1234.5', '1235', '-1235', '0.05', '-0.05', '0', '1244.999', '-1245'] do
  begin
    for var I := 0 to High(CModes) do
    begin
      for var J := -3 to 3 do
      begin
        var LRule := TRoundingRule.Decimals(J, CModes[I]);
        var LExpected := LRule.Apply(TDecimal.Parse(LValue)).ToString;
        Same(LExpected, Format('%s(%s, %d)', [CDigits[I], LValue, J]));
        Same(LExpected, Format('%s(%s, %s)', [CUnits[I], LValue, LRule.Multiple.ToString]));
      end;
    end;
  end;
end;

procedure TMathExpressionTests.FloatFunctions;
begin
  Same('4', 'SQRT(16)');
  Same('0.1', 'SQRT(0.01)');
  Same('1.4142135623731', 'SQRT(2)');
  Same('1', 'EXP(0)');
  Same('0', 'EXP(-5000)');
  Same('2.71828182845905', 'EXP(1)');
  Same('0.03688316740124', 'EXP(-3.3)');
  Same('1.014232054735', 'EXP(700) / 1E304');
  Same('1', 'LN(EXP(1))');
  Same('3', 'LOG(1000)');
  Same('3', 'LOG(8, 2)');
  Same('0', 'SIN(0)');
  Same('0.5', 'SIN(PI/6)');
  Same('-1', 'COS(pi())');
  Same('1', 'TAN(PI/4)');
  Same('0', 'ROUND(4*ATAN(1)-PI, 13)');
  Same('0', 'ACOS(1)');
end;

procedure TMathExpressionTests.WideCharacters;
begin
  Same('42', '２×(３＋１８)');
  Same('-2.5', '１０÷−４');
  Same('8', '２＾３');
  Wrong('１２＋￦', mkSyntax, 4);
end;

procedure TMathExpressionTests.ExactTenths;
begin
  Same('0.3', '0.1+0.2');

  var LText := '0.1';
  for var I := 2 to 1000 do
  begin
    LText := LText + '+.1';
  end;

  Same('100', LText);
end;

procedure TMathExpressionTests.ExactWholeNumbers;
begin
  Same('9223372036854775807', '9223372036854775806+1');
  Same('9223372036854775808', '9223372036854775807+1');
  Same('99999999999999999980000000000000000001', '9999999999999999999*9999999999999999999');
  Chk.IsTrue(TMathExpression.Evaluate('9223372036854775806+1').ToInt64 = High(Int64));
end;

procedure TMathExpressionTests.CurrencyEnds;
begin
  Chk.IsTrue(TMathExpression.Evaluate('922337203685477.5806+0.0001').ToCurrency = High(Int64) / 10000, 'the largest');

  var LLargest: Currency;
  PInt64(@LLargest)^ := High(Int64);
  var LSmallest: Currency;
  PInt64(@LSmallest)^ := Low(Int64);

  var LExpression := TMathExpression.Create('a+b-b');
  try
    LExpression['b'] := 1;
    LExpression['a'] := LLargest;
    Chk.IsTrue(LExpression.AsCurrency = LLargest, 'the largest there and back');
    LExpression['a'] := LSmallest;
    Chk.IsTrue(LExpression.AsCurrency = LSmallest, 'the smallest there and back');
  finally
    LExpression.Free;
  end;

  Chk.WillRaise(procedure begin TMathExpression.Evaluate('922337203685477.5807+0.0001').ToCurrency; end, ERangeError,
    'past the largest');
end;

procedure TMathExpressionTests.Conversions;
begin
  var LExpression := TMathExpression.Create('a/b');
  try
    LExpression['a'] := 5;
    LExpression['b'] := 2;
    Chk.IsTrue(LExpression.AsCurrency = 2.5);
    Chk.IsTrue(LExpression.AsFloat = 2.5);
    Chk.WillRaise(procedure begin LExpression.AsInteger; end, ERangeError, '2.5 is no integer');

    LExpression['a'] := 6;
    Chk.IsTrue(LExpression.AsInteger = 3);

    LExpression['b'] := 9;
    Chk.WillRaise(procedure begin LExpression.AsCurrency; end, ERangeError, 'a third is no Currency');
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.Division;
begin
  Same('0.3333333333333333333333333333333333333333', '1/3');
  Same('0.6666666666666666666666666666666666666667', '2/3');
  Same('0.2', '1/5');
  Same('1', 'ROUND(1/3*3, 30)');
end;

procedure TMathExpressionTests.PythonCases;
begin
  var LLines := TStringList.Create;
  try
    LLines.Text := CasesText;
    Chk.IsTrue(LLines.Count >= 500, 'cases');

    for var I := 0 to LLines.Count - 1 do
    begin
      var LBar := Pos('|', LLines[I]);
      Same(Copy(LLines[I], LBar + 1, MaxInt), Copy(LLines[I], 1, LBar - 1));
    end;
  finally
    LLines.Free;
  end;
end;

procedure TMathExpressionTests.Korea;
begin
  SameLocal('2469', '1,234.5*2', Korean);
  SameLocal('1234567.89', '1,234,567.89', Korean);
  SameLocal('1234', '1234', Korean);
  SameLocal('5678', 'MAX(1,234; 5,678)', Korean);
  SameLocal('1234', 'ABS(-1,234)', Korean);
  SameLocal('1234', 'MAX((1,234))', Korean);
  SameLocal('1235', 'ROUND(1,234.5; 0)', Korean);
  SameLocal('2', 'IF(1,000 > 999; 2; 3)', Korean);

  WrongLocal('MAX(1,234)', Korean, mkNumber, 5);
  WrongLocal('ROUND(1,234.5)', Korean, mkNumber, 7);
  WrongLocal('SUM(1; MAX(2,345))', Korean, mkNumber, 12);
  WrongLocal('MAX(1,2)', Korean, mkSyntax, 5);
  WrongLocal('MAX(1, 2)', Korean, mkSyntax, 6);
  WrongLocal('1,23', Korean, mkNumber, 1);
  WrongLocal('1+1234,567', Korean, mkNumber, 3);
  WrongLocal('1,234,56', Korean, mkNumber, 1);
end;

procedure TMathExpressionTests.Germany;
begin
  SameLocal('2469', '1.234,5*2', German);
  SameLocal('1.5', '1,5', German);
  SameLocal('1234', '1.234', German);
  SameLocal('2.5', 'MAX(1,5; 2,5)', German);
  SameLocal('2.5', 'ABS(-2,5)', German);
  SameLocal('5', '5,', German);

  WrongLocal('1.5', German, mkNumber, 1);
  WrongLocal('MAX(1,5)', German, mkNumber, 5);
  WrongLocal('MAX(5, 6)', German, mkSyntax, 6);
end;

procedure TMathExpressionTests.France;
begin
  { what help\platform-reference.md promises for each of the three }
  WrongLocal('1,234.5*2', German, mkSyntax, 6);
  WrongLocal('1,234.5*2', French, mkSyntax, 6);
  WrongLocal('1.234,5*2', Korean, mkSyntax, 6);
  WrongLocal('1.234,5*2', French, mkSyntax, 2);
  SameLocal('2', 'MAX(1; 2)', French);
  WrongLocal('MAX(1, 2)', French, mkSyntax, 6);
  WrongLocal('MAX(1,234)', French, mkNumber, 5);

  SameLocal('2469', '1'#$202F'234,5*2', French);
  SameLocal('2469', '1 234,5 * 2', French);
  SameLocal('1234567', '1'#$00A0'234'#$00A0'567', French);
  SameLocal('1235', '1 234 + 1', French);

  WrongLocal('12 34', French, mkNumber, 1);
  WrongLocal('1.5', French, mkSyntax, 2);
end;

procedure TMathExpressionTests.CodeIgnoresLocale;
begin
  var LKept := FormatSettings;
  try
    FormatSettings := German;
    Same('3', '1.5*2');
    Same('234', 'MAX(1,234)');
    Wrong('1,234', mkSyntax, 2);
    Wrong('MAX(1;2)', mkSyntax, 6);
    Wrong('SQRT(-1.5)', mkDomain, 1);
  finally
    FormatSettings := LKept;
  end;
end;

procedure TMathExpressionTests.SyntaxErrors;
begin
  Wrong('', mkSyntax, 1);
  Wrong('   ', mkSyntax, 1);
  Wrong('1+', mkSyntax, 3);
  Wrong('1+*2', mkSyntax, 3);
  Wrong('*2', mkSyntax, 1);
  Wrong('1 2', mkSyntax, 3);
  Wrong('2x', mkSyntax, 2);
  Wrong('2(3)', mkSyntax, 2);
  Wrong('(1)(2)', mkSyntax, 4);
  Wrong('10%3', mkSyntax, 4);
  Wrong('1.2.3', mkSyntax, 4);
  Wrong('(1+2', mkSyntax, 1);
  Wrong('1+MAX(1,2', mkSyntax, 6);
  Wrong('1+2)', mkSyntax, 4);
  Wrong('()', mkSyntax, 2);
  Wrong('1 & 2', mkSyntax, 3);
  Wrong('1 < 2 < 3', mkSyntax, 7);
  Wrong('1 + not 2', mkSyntax, 5);
  Wrong('MAX(1,)', mkSyntax, 7);
  Wrong('MAX(,1)', mkSyntax, 5);
  Wrong('NOPE(1)', mkFunction, 1);
  Wrong('1+없음(1)', mkFunction, 3);
  Wrong('SQRT()', mkArguments, 1);
  Wrong('ROUND(1,2,3)', mkArguments, 1);
  Wrong('IF(1,2)', mkArguments, 1);
  Wrong('IF(1,2,3,4)', mkArguments, 1);
  Wrong('PI(1)', mkArguments, 1);
end;

procedure TMathExpressionTests.NumberErrors;
begin
  Same('1' + StringOfChar('0', 300), '1' + StringOfChar('0', 300));
  Same(StringOfChar('9', 200), StringOfChar('9', 200));
  Wrong('1+' + StringOfChar('9', 201), mkNumber, 3);
  Wrong('1E999999', mkNumber, 1);
  Wrong('2e', mkSyntax, 2);
end;

procedure TMathExpressionTests.ValueErrors;
begin
  Wrong('1+5/0', mkZeroDivide, 4);
  Wrong('5/(1-1)', mkZeroDivide, 2);
  Wrong('5 div 0', mkZeroDivide, 3);
  Wrong('5 mod 0', mkZeroDivide, 3);
  Wrong('0^-1', mkZeroDivide, 2);
  Wrong('SQRT(-1)', mkDomain, 1);
  Wrong('1+LN(0)', mkDomain, 3);
  Wrong('LOG(5, 1)', mkDomain, 1);
  Wrong('ASIN(2)', mkDomain, 1);
  Wrong('SIN(1E300)', mkDomain, 1);
  Wrong('(-8)^0.5', mkDomain, 5);
  Wrong('ROUND(1, 0.5)', mkDomain, 1);
  Wrong('ROUND(1, 1E9)', mkDomain, 1);
  Wrong('EXP(1000)', mkTooBig, 1);
end;

procedure TMathExpressionTests.TryEvaluateReports;
var
  LValue: TDecimal;
  LText: string;
  LError: TMathError;
begin
  Chk.IsTrue(TMathExpression.TryEvaluate('1200*3+10%', LValue, LText));
  Chk.AreEqual('3960', LValue.ToString);
  Chk.AreEqual('', LText);

  Chk.IsFalse(TMathExpression.TryEvaluate('5/0', LValue, LText));
  Chk.IsTrue(LValue.IsZero);
  Chk.AreEqual('0 으로 나눌 수 없습니다 (2번째 글자)', LText);

  Chk.IsFalse(TMathExpression.TryEvaluate('1,2', Korean, LValue, LText));
  Chk.Contains(LText, '천 단위');

  Chk.IsFalse(TMathExpression.TryEvaluate('1+x', Korean, LValue, LError));
  Chk.IsTrue(LError.Kind = mkNoValue);
  Chk.AreEqual(3, LError.Position);
  Chk.AreEqual('값이 없습니다: x (3번째 글자)', LError.Text);
end;

procedure TMathExpressionTests.Limits;
begin
  Same('1', StringOfChar('(', MathMaxNesting) + '1' + StringOfChar(')', MathMaxNesting));
  Wrong(StringOfChar('(', MathMaxNesting + 1) + '1' + StringOfChar(')', MathMaxNesting + 1), mkLimit,
    MathMaxNesting + 1);
  Wrong(StringOfChar('(', 4000), mkLimit, MathMaxNesting + 1);
  Wrong(StringOfChar('-', 4000) + '1', mkLimit, MathMaxNesting + 1);
  Wrong(StringOfChar('1', 5000), mkLimit, MathMaxLength + 1);
  Wrong(StringOfChar(' ', MathMaxLength + 1), mkLimit, MathMaxLength + 1);
end;

procedure TMathExpressionTests.NothingRunsForever;

  function Timed(const AText: string): Int64;
  var
    LValue: TDecimal;
    LError: string;
  begin
    var LWatch := TStopwatch.StartNew;
    TMathExpression.TryEvaluate(AText, LValue, LError);
    Result := LWatch.ElapsedMilliseconds;
  end;

  { the text as often as it fits }
  function Filled(const AFirst, ARepeated: string): string;
  begin
    Result := AFirst;
    while Length(Result) + Length(ARepeated) <= MathMaxLength do
    begin
      Result := Result + ARepeated;
    end;
  end;

begin
  Wrong('9^9^9^9', mkTooBig, 4);
  Wrong('9^9^9', mkTooBig, 2);

  var LLong := StringOfChar('7', 199);
  var LReport := TStringList.Create;
  try
    var LTexts: TArray<string> := ['9^9^9^9', Filled('1', '+1.000000001^2000000000'), Filled('1', '+1.1^2E9'),
      Filled(LLong, '/3'), Filled(LLong, '*7'), Filled('1', '+' + LLong + '/.' + LLong), Filled('1', '+1E199 mod 7'),
      Filled('1E4999', '/7'), Filled('3', '^1.1'), Filled('1', '+1E-4999')];

    for var LText in LTexts do
    begin
      var LTime := Timed(LText);
      LReport.Add(Format('%5d ms  %s', [LTime, Copy(LText, 1, 40)]));
      Chk.IsTrue(LTime < 10000, Copy(LText, 1, 40) + ': ' + IntToStr(LTime) + ' ms');
    end;
  finally
    LReport.SaveToFile(ExtractFilePath(ParamStr(0)) + 'worst.txt');
    LReport.Free;
  end;
end;

procedure TMathExpressionTests.Variables;
begin
  var LExpression := TMathExpression.Create('Price * qty * (1 + vat) + 할인 - PRICE');
  try
    Chk.AreEqual('Price,qty,vat,할인', string.Join(',', LExpression.Variables));
    Chk.IsTrue(LExpression.HasVariable('QTY'));
    Chk.IsFalse(LExpression.HasVariable('other'));

    LExpression['price'] := 1000;
    LExpression['QTY'] := 3;
    LExpression['vat'] := TDecimal.Parse('0.1');
    LExpression['할인'] := -50;
    LExpression['other'] := 5;     // not in the expression: nothing happens
    Chk.AreEqual('2250', LExpression.Value.ToString);

    LExpression['qty'] := 1;
    Chk.AreEqual('50', LExpression.Value.ToString);
    Chk.AreEqual('1', LExpression['Qty'].ToString);

    LExpression.ClearValues;
    Chk.WillRaise(procedure begin LExpression.Value; end, EMathExpression, 'cleared');
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.RealLiteral;
begin
  { not by way of Currency, which would keep four decimals }
  var LExpression := TMathExpression.Create('a');
  try
    LExpression['a'] := 0.1;
    Chk.AreEqual('0.1', LExpression.Value.ToString);
    LExpression['a'] := 0.123456;
    Chk.AreEqual('0.123456', LExpression.Value.ToString);
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.MissingValues;
begin
  Wrong('1+price', mkNoValue, 3);

  var LExpression := TMathExpression.Create('a+b');
  try
    LExpression['a'] := 1;
    var LValue: TDecimal;
    var LError: string;
    Chk.IsFalse(LExpression.TryGetValue(LValue, LError));
    Chk.Contains(LError, 'b');
    Chk.WillRaise(procedure begin LExpression['b']; end, EMathExpression, 'read before it is set');
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.AskedVariables;
begin
  var LAsked := '';
  var LExpression := TMathExpression.Create('IF(a > 0, b, c) + d');
  try
    LExpression['d'] := 100;
    LExpression.OnVariable :=
      function(const AName: string; out AValue: TDecimal): Boolean
      begin
        LAsked := LAsked + AName;
        AValue := 5;
        Result := AName <> 'c';
      end;

    Chk.AreEqual('105', LExpression.Value.ToString);
    Chk.AreEqual('ab', LAsked, 'only what is needed, not what has a value');

    LAsked := '';
    Chk.AreEqual('10', LExpression.Calculate(LExpression.OnVariable).ToString, 'Calculate asks for all');
    Chk.AreEqual('abd', LAsked);
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.UserFunctions;
begin
  var LExpression: TMathExpression := nil;
  var LFunctions := TMathFunctions.Create;
  try
    LFunctions.Add('Vat', 1, 1,
      function(const AArguments: TArray<TDecimal>): TDecimal
      begin
        Result := (AArguments[0] / 11).Round(0);
      end);
    LFunctions.Add('개수', 0, MathAnyCount,
      function(const AArguments: TArray<TDecimal>): TDecimal
      begin
        Result := Length(AArguments);
      end);
    LExpression := TMathExpression.Create('vat(11000) + 개수() + 개수(5, 6, 7) * 10', [], LFunctions);
  finally
    LFunctions.Free;
  end;

  try
    Chk.AreEqual('1030', LExpression.Value.ToString, 'after its functions were freed');
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.UserFunctionErrors;
begin
  var LFunctions := TMathFunctions.Create;
  try
    var LCall: TMathFunction :=
      function(const AArguments: TArray<TDecimal>): TDecimal
      begin
        if AArguments[0].IsZero then
        begin
          raise EConvertError.Create('its own');
        end;

        raise EMathExpression.Create('no rate');
      end;
    LFunctions.Add('RATE', 1, 2, LCall);

    Chk.WillRaise(procedure begin LFunctions.Add('MAX', 1, 1, LCall); end, EMathExpression, 'a built-in name');
    Chk.WillRaise(procedure begin LFunctions.Add('and', 1, 1, LCall); end, EMathExpression, 'an operator');
    Chk.WillRaise(procedure begin LFunctions.Add('a b', 1, 1, LCall); end, EMathExpression, 'not a name');
    Chk.WillRaise(procedure begin LFunctions.Add('F', 2, 1, LCall); end, EMathExpression, 'the counts');

    try
      TMathExpression.Create('1+rate(1,2,3)', [], LFunctions).Free;
      Fail('three arguments');
    except
      on E: EMathExpression do
      begin
        CheckError(E, 'rate', mkArguments, 3);
      end;
    end;

    var LExpression := TMathExpression.Create('1+rate(a)', [], LFunctions);
    try
      LExpression['a'] := 1;
      try
        LExpression.Value;
        Fail('its error');
      except
        on E: EMathExpression do
        begin
          CheckError(E, 'rate', mkOther, 3);
          Chk.AreEqual('no rate', E.Reason);
        end;
      end;

      LExpression['a'] := 0;
      Chk.WillRaise(procedure begin LExpression.Value; end, EConvertError, 'another exception stays what it is');
    finally
      LExpression.Free;
    end;
  finally
    LFunctions.Free;
  end;
end;

procedure TMathExpressionTests.OnlyTheChosenSide;
begin
  Same('1', 'IF(1, 1, 1/0)');
  Same('2', 'IF(0, 1/0, 2)');
  Same('3', 'IF(0, 1/0, IF(1, 3, 1/0))');
  Wrong('IF(1, 1/0, 2)', mkZeroDivide, 8);

  var LExpression := TMathExpression.Create('IF(qty = 0, 0, total / qty)');
  try
    LExpression['qty'] := 0;
    Chk.AreEqual('0', LExpression.Value.ToString, 'total has no value and is not asked for');
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.ManyThreads;
begin
  var LWrong := 0;
  var LExpression := TMathExpression.Create('SUM(a, a*2, IF(a mod 2 = 0, 1/3, 0.5)) + 10%');
  try
    TParallel.&For(0, 7,
      procedure(ATask: Integer)
      begin
        for var I := 1 to 2000 do
        begin
          var LNumber := ATask * 10000 + I;
          var LGot := LExpression.Calculate(
            function(const AName: string; out AValue: TDecimal): Boolean
            begin
              AValue := LNumber;
              Result := True;
            end);

          var LSum: TDecimal := LNumber * 3;
          LSum := LSum + (if LNumber mod 2 = 0 then TDecimal.Parse('1') / 3 else TDecimal.Parse('0.5'));
          if LGot <> LSum + LSum * TDecimal.Parse('0.1') then
          begin
            TInterlocked.Increment(LWrong);
          end;
        end;
      end);

    Chk.AreEqual(0, LWrong);
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.EnglishTexts;
begin
  { the program is somewhere under the checkout's out }
  var LFolder := ExtractFileDir(ParamStr(0));
  while not FileExists(LFolder + '\source\vcl\lang\en.lang') and (LFolder <> ExtractFileDir(LFolder)) do
  begin
    LFolder := ExtractFileDir(LFolder);
  end;

  var LFile := LFolder + '\source\vcl\lang\en.lang';
  Chk.IsTrue(FileExists(LFile), LFile);
  LoadLangFile(LFile);

  var LValue: TDecimal;
  var LError: string;
  Chk.IsFalse(TMathExpression.TryEvaluate('5/0', LValue, LError));
  Chk.AreEqual('Division by zero (character 2)', LError);
  Chk.IsFalse(TMathExpression.TryEvaluate('ROUND()', LValue, LError));
  Chk.AreEqual('ROUND takes 1 to 2 arguments, not 0 (character 1)', LError);
end;

function StepsText(const ASteps: TArray<TMathStep>): string;
begin
  Result := '';
  for var LStep in ASteps do
  begin
    Result := Result + (if Result = '' then '' else ' | ') + LStep.ToString;
  end;
end;

function Explained(const AText: string): string;
begin
  var LSteps: TArray<TMathStep>;
  var LExpression := TMathExpression.Create(AText);
  try
    LExpression['price'] := 1234.5;
    LExpression['qty'] := 3;
    LExpression['minus'] := -2;
    LExpression.Explain(LSteps);
    Result := StepsText(LSteps);
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.ExplainSteps;
begin
  Chk.AreEqual('price = 1234.5 | qty = 3 | price * qty = 1234.5 * 3 = 3703.5 | '
    + 'ROUND(price * qty, 0) = ROUND(3703.5, 0) = 3704', Explained('ROUND(price * qty, 0)'));
  Chk.AreEqual('2 * 3 = 6 | 1+2 * 3 = 1 + 6 = 7', Explained('1+2 * 3'));
  Chk.AreEqual('1+2 = 3 | (1+2)*3 = 3 * 3 = 9', Explained('(1+2)*3'));
  Chk.AreEqual('qty = 3 | qty + qty = 3 + 3 = 6', Explained('qty + qty'), 'a variable once');
  Chk.AreEqual('minus = -2 | 5 - minus = 5 - (-2) = 7', Explained('5 - minus'));
  Chk.AreEqual('qty = 3 | qty^2 = 3 ^ 2 = 9 | -qty^2 = -9', Explained('-qty^2'));
  Chk.AreEqual('1200+10% = 1200 + 1200 * 0.1 = 1320', Explained('1200+10%'));
  Chk.AreEqual('1/3 ≈ 0.3333333333333333333333333333333333333333', Explained('1/3'));
  Chk.AreEqual('1/8 = 0.125', Explained('1/8'));
  Chk.AreEqual('SQRT(2) ≈ 1.4142135623731', Explained('SQRT(2)'));
  Chk.AreEqual('', Explained('5'));

  var LSteps: TArray<TMathStep>;
  var LExpression := TMathExpression.Create('1.000,5 * 2 + MAX(1; 2)', German);
  try
    LExpression.Explain(LSteps);
    Chk.AreEqual('1.000,5 * 2 = 2.001', LSteps[0].ToText(German));
    Chk.AreEqual('MAX(1; 2) = 2', LSteps[1].ToText(German));
    Chk.AreEqual(1, LSteps[0].Position - 8);
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.ExplainRounding;
begin
  { where a won went: each item rounded, or their sum }
  var LSteps: TArray<TMathStep>;
  var LExpression := TMathExpression.Create('ROUNDDOWN(a, -1) + MROUNDDOWN(b, 10) + ROUND(c, 0)');
  try
    LExpression['a'] := 12345.6;
    LExpression['b'] := -12345.6;
    LExpression['c'] := 7;
    Chk.AreEqual('7', LExpression.Explain(LSteps).ToString);
  finally
    LExpression.Free;
  end;

  var LFound := '';
  for var LStep in LSteps do
  begin
    if LStep.Kind = skRounding then
    begin
      LFound := LFound + Format('%s [%s] %s %s %s;', [LStep.Name, LStep.Rule.ToString, LStep.Arguments[0].ToString, LStep.Difference.ToString,
        BoolToStr(LStep.IsExact, True)]);
    end;
  end;

  Chk.AreEqual('ROUNDDOWN [10 Down] 12345.6 -5.6 False;MROUNDDOWN [10 Down] -12345.6 5.6 False;'
    + 'ROUND [1 HalfUp] 7 0 True;', LFound);
end;

procedure TMathExpressionTests.ExplainChoices;
begin
  Chk.AreEqual('qty = 3 | qty > 5 → 3 > 5 → 0 | IF(qty > 5) → 0 | qty * 2 = 3 * 2 = 6',
    Explained('IF(qty > 5, qty / 0, qty * 2)'), 'only the side it takes');
  Chk.AreEqual('qty = 3 | qty = 4 → 3 = 4 → 0 | qty = 4 and 1/0 → 0', Explained('qty = 4 and 1/0'));
  Chk.AreEqual('1 or 0 → 1', Explained('1 or 0'));
  Chk.AreEqual('0 or 5 → 1', Explained('0 or 5'));
end;

procedure TMathExpressionTests.ExplainStopsAtError;
begin
  var LSteps: TArray<TMathStep>;
  var LExpression := TMathExpression.Create('2 * 3 + 1 / (2 - 2)');
  try
    Chk.WillRaise(procedure begin LExpression.Explain(LSteps); end, EMathExpression, 'a zero divisor');
    Chk.AreEqual('2 * 3 = 6 | 2 - 2 = 0', StepsText(LSteps));
  finally
    LExpression.Free;
  end;
end;

procedure TMathExpressionTests.ExplainMatchesValue;
begin
  var LLines := TStringList.Create;
  try
    LLines.Text := CasesText;

    for var I := 0 to LLines.Count - 1 do
    begin
      var LBar := Pos('|', LLines[I]);
      var LSteps: TArray<TMathStep>;
      var LExpression := TMathExpression.Create(Copy(LLines[I], 1, LBar - 1));
      try
        Chk.AreEqual(Copy(LLines[I], LBar + 1, MaxInt), LExpression.Explain(LSteps).ToString, LLines[I]);
        StepsText(LSteps);
      finally
        LExpression.Free;
      end;
    end;
  finally
    LLines.Free;
  end;
end;

procedure TMathExpressionTests.Speed;
const
  CCount = 1000000;
begin
  var LReport := TStringList.Create;
  var LExpression := TMathExpression.Create('price * qty * (1 + vat)');
  try
    LExpression['price'] := 12500;
    LExpression['vat'] := TDecimal.Parse('0.1');

    var LWatch := TStopwatch.StartNew;
    for var I := 1 to CCount do
    begin
      LExpression['qty'] := I;
      LExpression.Value;
    end;
    LReport.Add(Format('price * qty * (1 + vat), qty set each time: %d ms for %d', [LWatch.ElapsedMilliseconds, CCount]));
    Chk.AreEqual('13750000000', LExpression.Value.ToString, 'the last of them');

    LWatch := TStopwatch.StartNew;
    for var I := 1 to CCount do
    begin
      LExpression['qty'] := I;
    end;
    LReport.Add(Format('  of it setting qty: %d ms', [LWatch.ElapsedMilliseconds]));

    LWatch := TStopwatch.StartNew;
    for var I := 1 to CCount div 10 do
    begin
      var LSteps: TArray<TMathStep>;
      LExpression.Explain(LSteps);
    end;
    LReport.Add(Format('Explain of it: %d ms for %d', [LWatch.ElapsedMilliseconds, CCount div 10]));

    LWatch := TStopwatch.StartNew;
    for var I := 1 to CCount div 10 do
    begin
      TMathExpression.Evaluate('1200*3+10%');
    end;
    LReport.Add(Format('Evaluate(''1200*3+10%%''): %d ms for %d', [LWatch.ElapsedMilliseconds, CCount div 10]));
  finally
    LExpression.Free;
    LReport.SaveToFile(ExtractFilePath(ParamStr(0)) + 'bench.txt');
    LReport.Free;
  end;
end;

initialization
  RegisterTest(TMathExpressionTests);
end.
