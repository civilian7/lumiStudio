/// <summary>
///   오차 없는 십진수 <see cref="TDecimal"/>.
/// </summary>
/// <remarks>
///   <c>Double</c> 은 0.1 을 정확히 담지 못하고 15자리를 넘는 정수가 뭉개지며, <c>Currency</c> 는 소수 넷째 자리에서
///   끝납니다. 이 타입은 숫자를 십진 그대로 들고 셈하므로 <c>0.1</c> 을 열 번 더하면 정확히 1 입니다.
///   <para>주의: 숫자를 글로 들고 한 자리씩 셈한다. 사람이 치는 값, 금액, 수식에는 넉넉하지만 수백만 번 도는
///   셈에는 <c>Int64</c> 나 <c>Double</c> 이 맞다.</para>
/// </remarks>
unit System.Decimals;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Defaults;
{$ENDREGION}

type
  /// <summary>십진수 하나. 정수, <c>Currency</c>, <c>Double</c> 을 그대로 대입할 수 있습니다.</summary>
  /// <remarks>
  ///   <para><b>자릿수.</b> 더하기·빼기·곱하기는 정확합니다. 결과의 유효 숫자가 200자리를 넘을 때만 200자리로
  ///   반올림합니다(사사오입, 예외 아님). <see cref="Power"/> 도 같습니다. 두 수의 유효 숫자가 100자리 안이면 곱은
  ///   언제나 정확합니다.</para>
  ///   <para><b>나누기.</b> 유효 숫자 40자리까지 구하고 그 아래를 사사오입합니다. 나뉘는 수나 나누는 수가 40자리보다 길면
  ///   그 자릿수까지 구합니다. 나누어떨어지는 몫이 그 안에 들면 정확합니다. 정수 나눗셈 <c>div</c> 와 나머지 <c>mod</c> 는
  ///   언제나 정확합니다.</para>
  ///   <para><b>크기.</b> 정수 부분이 5000자리를 넘으면 <c>EOverflow</c> 입니다. 첫 숫자가 소수점 아래 5000자리보다 더
  ///   아래에 있을 만큼 작으면 0 이 됩니다.</para>
  ///   <para><b>같음.</b> 값만 담습니다. <c>1.0</c> 과 <c>1.00</c> 은 같은 값이고 해시도 같습니다. 0 을 몇 개 보일지는 글로 바꿀 때
  ///   정합니다. 사전의 키로 쓸 때는 <see cref="EqualityComparer"/> 를 넘깁니다.</para>
  ///   <para><b>변환.</b> 정수와 <c>Currency</c> 는 그대로, <c>Double</c> 은 보이는 값(유효 숫자 15자리)으로 저절로 바뀝니다:
  ///   <c>D := 0.1</c> 은 정확히 0.1 입니다. 다른 타입으로 나가는 것은 <see cref="ToCurrency"/> 처럼 직접 적습니다. 담을 수
  ///   없으면(정수로 읽는데 소수가 있거나 범위를 넘으면) 잘라 내지 않고 예외를 냅니다.</para>
  ///   <para>주의: 소스에 적은 실수도 <c>Double</c> 을 거친다. 유효 숫자가 15자리를 넘는 값은 글로 적는다:
  ///   <c>TDecimal.Parse('1234567890.123456789')</c>. <c>Single</c> 변수는 7자리 남짓만 맞으므로 0.1 이
  ///   0.100000001490116 이 된다.</para>
  ///   <para>주의: 초기화하지 않은 값도 0 이다. 빈 값을 뜻하는 것은 없다.</para>
  /// </remarks>
  TDecimal = record
  private
    { 값 = ±FDigits × 10^FExponent. 앞뒤의 0 은 떼어 두고 0 은 빈 글이다 — 그래서 0 으로 채운 메모리도 0 이고,
      같은 값은 언제나 같은 모양이다. }
    FDigits: string;
    FExponent: Integer;
    FNegative: Boolean;

    class function Make(const ADigits: string; AExponent: Integer; ANegative: Boolean): TDecimal; static;
    class function WholeQuotient(const ALeft, ARight: TDecimal): TDecimal; static;
    function  GetDecimals: Integer;
    function  GetIntegerDigits: Integer;
    function  GetIsNegative: Boolean;
    function  GetIsZero: Boolean;
    function  GetSignificantDigits: Integer;
    { 끝의 ADrop 자리를 버리며 반올림한다. }
    function  DropDigits(ADrop: Integer; AMode: TDecimalRounding): TDecimal;
  public
    class operator Implicit(const AValue: Int64): TDecimal;
    class operator Implicit(const AValue: Integer): TDecimal;
    class operator Implicit(const AValue: UInt64): TDecimal;
    class operator Implicit(const AValue: Currency): TDecimal;
    /// <summary>보이는 값(유효 숫자 15자리)으로 읽습니다: <c>D := 0.1</c> 은 정확히 0.1 입니다. <see cref="FromDouble"/> 과 같습니다.</summary>
    /// <exception cref="EConvertError">무한대나 NaN 일 때.</exception>
    class operator Implicit(const AValue: Double): TDecimal;

    class operator Add(const ALeft, ARight: TDecimal): TDecimal;
    class operator Subtract(const ALeft, ARight: TDecimal): TDecimal;
    class operator Multiply(const ALeft, ARight: TDecimal): TDecimal;
    /// <summary>나누기. 자릿수는 <see cref="TDecimal"/> 의 설명을 보십시오.</summary>
    /// <exception cref="EZeroDivide">0 으로 나눌 때.</exception>
    class operator Divide(const ALeft, ARight: TDecimal): TDecimal;
    /// <summary>몫의 정수 부분(0 쪽으로 버림): <c>-7 div 2</c> 는 -3. 소수끼리도 됩니다.</summary>
    /// <exception cref="EZeroDivide">0 으로 나눌 때.</exception>
    /// <exception cref="EOverflow">몫이 200자리를 넘을 때.</exception>
    class operator IntDivide(const ALeft, ARight: TDecimal): TDecimal;
    /// <summary>정수 나눗셈의 나머지. 부호는 나뉘는 수를 따릅니다: <c>-7 mod 2</c> 는 -1, <c>5.5 mod 2</c> 는 1.5.</summary>
    /// <exception cref="EZeroDivide">0 으로 나눌 때.</exception>
    /// <exception cref="EOverflow">몫이 200자리를 넘을 때.</exception>
    class operator Modulus(const ALeft, ARight: TDecimal): TDecimal;
    class operator Negative(const AValue: TDecimal): TDecimal;

    class operator Equal(const ALeft, ARight: TDecimal): Boolean;
    class operator NotEqual(const ALeft, ARight: TDecimal): Boolean;
    class operator LessThan(const ALeft, ARight: TDecimal): Boolean;
    class operator LessThanOrEqual(const ALeft, ARight: TDecimal): Boolean;
    class operator GreaterThan(const ALeft, ARight: TDecimal): Boolean;
    class operator GreaterThanOrEqual(const ALeft, ARight: TDecimal): Boolean;

    /// <summary>로캘과 상관없는 글(<c>-1234.5</c>, <c>1.5E3</c>)을 읽습니다. 자리 구분 기호나 빈칸은 받지 않습니다.</summary>
    /// <exception cref="EConvertError">숫자가 아니거나 5000자리를 넘을 때.</exception>
    class function Parse(const AText: string): TDecimal; static;
    /// <summary><see cref="Parse"/> 와 같고, 예외 대신 False 를 돌려줍니다.</summary>
    class function TryParse(const AText: string; out AValue: TDecimal): Boolean; static;
    /// <summary><c>Double</c> 을 보이는 값으로 읽습니다.</summary>
    /// <param name="AValue">읽을 수.</param>
    /// <param name="ADigits">유효 숫자. 기본 15 면 <c>0.1 + 0.2</c> 가 0.3 이고, 17 이면 0.30000000000000004 입니다.</param>
    /// <exception cref="EConvertError">무한대나 NaN 일 때.</exception>
    class function FromDouble(const AValue: Double; ADigits: Integer = 15): TDecimal; static;
    /// <summary><paramref name="ALeft"/> 가 작으면 음수, 같으면 0, 크면 양수.</summary>
    class function Compare(const ALeft, ARight: TDecimal): Integer; static;
    /// <summary>값으로 견주는 비교기. <c>TDictionary&lt;TDecimal, string&gt;.Create(TDecimal.EqualityComparer)</c> 처럼 씁니다.</summary>
    /// <remarks>주의: 넘기지 않으면 기본 비교기가 메모리를 견줘 같은 값을 다른 키로 본다.</remarks>
    class function EqualityComparer: IEqualityComparer<TDecimal>; static;

    function Abs: TDecimal;
    /// <summary>정수 부분(0 쪽으로 버림).</summary>
    function Truncate: TDecimal;
    /// <summary>이 값보다 작지 않은 가장 작은 정수: -1.5 는 -1.</summary>
    function Ceil: TDecimal;
    /// <summary>이 값보다 크지 않은 가장 큰 정수: -1.5 는 -2.</summary>
    function Floor: TDecimal;
    /// <summary>정수 거듭제곱. 음수 지수는 거듭제곱한 뒤 1 을 나눕니다. 0 의 0 제곱은 1 입니다.</summary>
    /// <exception cref="EZeroDivide">0 을 음수로 거듭제곱할 때.</exception>
    /// <exception cref="EOverflow">정수 부분이 5000자리를 넘을 때.</exception>
    function Power(AExponent: Integer): TDecimal;
    /// <summary>소수점 아래 <paramref name="ADecimals"/> 자리까지 반올림합니다. 음수면 정수 자리(-3 은 천 단위)입니다.</summary>
    /// <param name="ADecimals">남길 소수 자릿수.</param>
    /// <param name="AMode">반올림 방식. 기본은 사사오입(0.5 는 0 에서 먼 쪽).</param>
    function Round(ADecimals: Integer = 0; AMode: TDecimalRounding = drHalfUp): TDecimal;
    /// <summary>유효 숫자 <paramref name="ACount"/> 자리까지 반올림합니다.</summary>
    function RoundSignificant(ACount: Integer; AMode: TDecimalRounding = drHalfUp): TDecimal;

    /// <summary>로캘과 상관없는 글: 소수점은 <c>.</c>, 자리 구분 기호와 지수는 없습니다. <see cref="Parse"/> 로 읽으면
    ///   같은 값입니다.</summary>
    function ToString: string;
    /// <summary>보일 글.</summary>
    /// <param name="AMinDecimals">소수를 적어도 이만큼 보입니다(모자라면 0 을 채움). 값의 자리는 줄이지 않습니다.</param>
    /// <param name="APoint">소수점.</param>
    /// <param name="AGroup">천 단위 구분 기호. <c>#0</c> 이면 넣지 않습니다.</param>
    function ToText(AMinDecimals: Integer; APoint: Char; AGroup: Char = #0): string;

    /// <exception cref="ERangeError">소수가 있거나 범위를 넘을 때.</exception>
    function ToInt64: Int64;
    /// <exception cref="ERangeError">소수가 넷째 자리를 넘거나 범위를 넘을 때.</exception>
    function ToCurrency: Currency;
    /// <summary>가장 가까운 <c>Double</c>. 십진 소수는 대개 어림값이 됩니다.</summary>
    /// <exception cref="ERangeError"><c>Double</c> 의 범위를 넘을 때.</exception>
    function ToDouble: Double;
    /// <summary>소수가 있거나 <c>Int64</c> 의 범위를 넘으면 False.</summary>
    function TryToInt64(out AValue: Int64): Boolean;
    /// <summary>소수가 넷째 자리를 넘거나 <c>Currency</c> 의 범위를 넘으면 False.</summary>
    function TryToCurrency(out AValue: Currency): Boolean;
    /// <summary>같은 값은 같은 해시입니다.</summary>
    function GetHashCode: Integer;

    /// <summary>소수점 아래 자릿수. 1.50 은 1.5 이므로 1 입니다.</summary>
    property Decimals: Integer read GetDecimals;
    /// <summary>정수 부분의 자릿수. 0.05 는 0 입니다.</summary>
    property IntegerDigits: Integer read GetIntegerDigits;
    property IsNegative: Boolean read GetIsNegative;
    property IsZero: Boolean read GetIsZero;
    /// <summary>유효 숫자의 개수. 0 은 0, 1200 은 2 입니다.</summary>
    property SignificantDigits: Integer read GetSignificantDigits;
  end;

implementation

resourcestring
  SDecimalInvalid = '''%s'' is not a number';
  SDecimalNotWhole = '%s does not fit a whole number (Int64)';
  SDecimalNotCurrency = '%s does not fit a Currency';
  SDecimalNotDouble = 'The number is too big for a Double';
  SDecimalTooBig = 'The number is too big';
  SDecimalNotFinite = 'Infinity and NaN are not decimal numbers';
  SDecimalZeroDivide = 'Division by zero';

const
  CMaxDigits = 200;
  { 첫 자리의 크기(10 의 거듭제곱) }
  CMaxMagnitude = 5000;
  CDivideDigits = 40;
  CCurrencyDecimals = 4;

{$REGION '숫자 글의 셈 — 부호 없는 정수. 앞의 0 은 있어도 된다'}

function StripLeft(const ADigits: string): string;
begin
  var LCount := 0;
  while (LCount < Length(ADigits)) and (ADigits[LCount + 1] = '0') do
  begin
    Inc(LCount);
  end;

  Result := if LCount = 0 then ADigits else Copy(ADigits, LCount + 1, MaxInt);
end;

function CompareDigits(const ALeft, ARight: string): Integer;
begin
  var LLeft := StripLeft(ALeft);
  var LRight := StripLeft(ARight);

  Result := Length(LLeft) - Length(LRight);
  if Result = 0 then
  begin
    Result := CompareStr(LLeft, LRight);
  end;
end;

function AddDigits(const ALeft, ARight: string): string;
begin
  var LLength := (if Length(ALeft) > Length(ARight) then Length(ALeft) else Length(ARight)) + 1;
  SetLength(Result, LLength);

  var LCarry := 0;
  for var I := 0 to LLength - 1 do
  begin
    var LSum := LCarry;
    if I < Length(ALeft) then
    begin
      LSum := LSum + Ord(ALeft[Length(ALeft) - I]) - Ord('0');
    end;

    if I < Length(ARight) then
    begin
      LSum := LSum + Ord(ARight[Length(ARight) - I]) - Ord('0');
    end;

    Result[LLength - I] := Char(Ord('0') + LSum mod 10);
    LCarry := LSum div 10;
  end;

  Result := StripLeft(Result);
end;

{ ALeft >= ARight }
function SubtractDigits(const ALeft, ARight: string): string;
begin
  SetLength(Result, Length(ALeft));

  var LBorrow := 0;
  for var I := 0 to Length(ALeft) - 1 do
  begin
    var LDigit := Ord(ALeft[Length(ALeft) - I]) - Ord('0') - LBorrow;
    if I < Length(ARight) then
    begin
      LDigit := LDigit - (Ord(ARight[Length(ARight) - I]) - Ord('0'));
    end;

    LBorrow := if LDigit < 0 then 1 else 0;
    Result[Length(ALeft) - I] := Char(Ord('0') + LDigit + LBorrow * 10);
  end;

  Result := StripLeft(Result);
end;

function MultiplyDigits(const ALeft, ARight: string): string;
var
  LCells: TArray<Integer>;
begin
  SetLength(LCells, Length(ALeft) + Length(ARight));

  for var I := Length(ALeft) downto 1 do
  begin
    for var J := Length(ARight) downto 1 do
    begin
      LCells[I + J - 1] := LCells[I + J - 1] + (Ord(ALeft[I]) - Ord('0')) * (Ord(ARight[J]) - Ord('0'));
    end;
  end;

  SetLength(Result, Length(LCells));
  var LCarry := 0;
  for var I := High(LCells) downto 0 do
  begin
    LCarry := LCarry + LCells[I];
    Result[I + 1] := Char(Ord('0') + LCarry mod 10);
    LCarry := LCarry div 10;
  end;

  Result := StripLeft(Result);
end;

{ 세로 나눗셈의 한 걸음: 나머지에 ADigit 을 이어 붙이고 몫의 숫자 하나를 구한다. }
function DivideStep(var ARemainder: string; ADigit: Char; const ADivisor: string): Char;
begin
  ARemainder := StripLeft(ARemainder + ADigit);

  Result := '0';
  while CompareDigits(ARemainder, ADivisor) >= 0 do
  begin
    ARemainder := SubtractDigits(ARemainder, ADivisor);
    Inc(Result);
  end;
end;

{$ENDREGION}

function SameDecimal(const ALeft, ARight: TDecimal): Boolean;
begin
  Result := ALeft = ARight;
end;

function HashDecimal(const AValue: TDecimal): Integer;
begin
  Result := AValue.GetHashCode;
end;

{$REGION 'TDecimal'}

class function TDecimal.Make(const ADigits: string; AExponent: Integer; ANegative: Boolean): TDecimal;
begin
  var LDigits := StripLeft(ADigits);

  var LZeros := 0;
  while (LZeros < Length(LDigits)) and (LDigits[Length(LDigits) - LZeros] = '0') do
  begin
    Inc(LZeros);
  end;

  Result := Default(TDecimal);
  if LZeros = Length(LDigits) then
  begin
    Exit;
  end;

  Result.FDigits := if LZeros = 0 then LDigits else Copy(LDigits, 1, Length(LDigits) - LZeros);
  Result.FExponent := AExponent + LZeros;
  Result.FNegative := ANegative;

  if Length(Result.FDigits) > CMaxDigits then
  begin
    Exit(Result.RoundSignificant(CMaxDigits));
  end;

  var LMagnitude := Length(Result.FDigits) + Result.FExponent;
  if LMagnitude > CMaxMagnitude then
  begin
    raise EOverflow.Create(SDecimalTooBig);
  end;

  if LMagnitude <= -CMaxMagnitude then
  begin
    Result := Default(TDecimal);
  end;
end;

function TDecimal.DropDigits(ADrop: Integer; AMode: TDecimalRounding): TDecimal;
begin
  if (ADrop <= 0) or IsZero then
  begin
    Exit(Self);
  end;

  { 버리는 것의 첫 숫자와 그 뒤에 0 아닌 것이 있는지. FDigits 의 끝은 0 이 아니므로 뒤에 숫자가 있으면 있는 것이다. }
  var LKept := '';
  var LFirst: Char := '0';
  var LMore := True;
  if ADrop <= Length(FDigits) then
  begin
    LKept := Copy(FDigits, 1, Length(FDigits) - ADrop);
    LFirst := FDigits[Length(FDigits) - ADrop + 1];
    LMore := ADrop > 1;
  end;

  { 반보다 작은지(음수)·같은지·큰지 }
  var LHalf := Ord(LFirst) - Ord('5');
  if (LHalf = 0) and LMore then
  begin
    LHalf := 1;
  end;

  var LUp := False;
  case AMode of
    drHalfUp:
      LUp := LHalf >= 0;

    drHalfDown:
      LUp := LHalf > 0;

    drHalfEven:
      LUp := (LHalf > 0) or ((LHalf = 0) and (LKept <> '') and Odd(Ord(LKept[Length(LKept)]) - Ord('0')));

    drUp:
      LUp := True;

    drDown:
      LUp := False;

    drCeiling:
      LUp := not FNegative;

    drFloor:
      LUp := FNegative;
  end;

  if LUp then
  begin
    LKept := AddDigits(LKept, '1');
  end;

  Result := Make(LKept, FExponent + ADrop, FNegative);
end;

class operator TDecimal.Implicit(const AValue: Int64): TDecimal;
begin
  var LText := IntToStr(AValue);
  Result := if AValue < 0 then Make(Copy(LText, 2, MaxInt), 0, True) else Make(LText, 0, False);
end;

class operator TDecimal.Implicit(const AValue: Integer): TDecimal;
begin
  Result := Int64(AValue);
end;

class operator TDecimal.Implicit(const AValue: UInt64): TDecimal;
begin
  Result := Make(UIntToStr(AValue), 0, False);
end;

class operator TDecimal.Implicit(const AValue: Double): TDecimal;
begin
  Result := FromDouble(AValue);
end;

class operator TDecimal.Implicit(const AValue: Currency): TDecimal;
begin
  { Currency 는 만분의 일을 세는 Int64 다 — 그 정수를 그대로 읽는다. }
  Result := PInt64(@AValue)^;
  if not Result.IsZero then
  begin
    Dec(Result.FExponent, CCurrencyDecimals);
  end;
end;

class function TDecimal.FromDouble(const AValue: Double; ADigits: Integer): TDecimal;
begin
  if not TryParse(FloatToStrF(AValue, ffExponent, ADigits, 0, TFormatSettings.Invariant), Result) then
  begin
    raise EConvertError.Create(SDecimalNotFinite);
  end;
end;

class operator TDecimal.Add(const ALeft, ARight: TDecimal): TDecimal;
begin
  if ALeft.IsZero then
  begin
    Exit(ARight);
  end;

  if ARight.IsZero then
  begin
    Exit(ALeft);
  end;

  { 소수점을 맞춘다 }
  var LExponent := if ALeft.FExponent < ARight.FExponent then ALeft.FExponent else ARight.FExponent;
  var LLeft := ALeft.FDigits + StringOfChar('0', ALeft.FExponent - LExponent);
  var LRight := ARight.FDigits + StringOfChar('0', ARight.FExponent - LExponent);

  if ALeft.FNegative = ARight.FNegative then
  begin
    Exit(Make(AddDigits(LLeft, LRight), LExponent, ALeft.FNegative));
  end;

  Result := if CompareDigits(LLeft, LRight) >= 0
    then Make(SubtractDigits(LLeft, LRight), LExponent, ALeft.FNegative)
    else Make(SubtractDigits(LRight, LLeft), LExponent, ARight.FNegative);
end;

class operator TDecimal.Subtract(const ALeft, ARight: TDecimal): TDecimal;
begin
  Result := ALeft + (-ARight);
end;

class operator TDecimal.Multiply(const ALeft, ARight: TDecimal): TDecimal;
begin
  if ALeft.IsZero or ARight.IsZero then
  begin
    Exit(Default(TDecimal));
  end;

  Result := Make(MultiplyDigits(ALeft.FDigits, ARight.FDigits), ALeft.FExponent + ARight.FExponent,
    ALeft.FNegative <> ARight.FNegative);
end;

class operator TDecimal.Divide(const ALeft, ARight: TDecimal): TDecimal;
begin
  if ARight.IsZero then
  begin
    raise EZeroDivide.Create(SDecimalZeroDivide);
  end;

  if ALeft.IsZero then
  begin
    Exit(Default(TDecimal));
  end;

  var LPrecision := CDivideDigits;
  if ALeft.SignificantDigits > LPrecision then
  begin
    LPrecision := ALeft.SignificantDigits;
  end;

  if ARight.SignificantDigits > LPrecision then
  begin
    LPrecision := ARight.SignificantDigits;
  end;

  { 나누어떨어지거나 한 자리를 더 구할 때까지 }
  var LRemainder := '';
  var LQuotient := '';
  var LTaken := 0;
  while (LTaken < Length(ALeft.FDigits)) or ((LRemainder <> '') and (Length(LQuotient) <= LPrecision)) do
  begin
    Inc(LTaken);
    LQuotient := StripLeft(LQuotient + DivideStep(LRemainder,
      (if LTaken <= Length(ALeft.FDigits) then ALeft.FDigits[LTaken] else '0'), ARight.FDigits));
  end;

  { 나머지가 남았으면 끝에 1 을 붙여 둔다 — 정확히 반인 것과 반을 넘는 것을 가르는 표시다. }
  var LExponent := ALeft.FExponent - ARight.FExponent - (LTaken - Length(ALeft.FDigits));
  if LRemainder <> '' then
  begin
    LQuotient := LQuotient + '1';
    Dec(LExponent);
  end;

  var LNegative := ALeft.FNegative <> ARight.FNegative;
  var LDrop := Length(LQuotient) - LPrecision;
  if LDrop <= 0 then
  begin
    Exit(Make(LQuotient, LExponent, LNegative));
  end;

  { Make 를 거치지 않는다 — 200자리에서 한 번 더 반올림하지 않게. 끝의 0 은 DropDigits 가 숫자로 여기므로 뗀다. }
  while (LDrop > 0) and (LQuotient[Length(LQuotient)] = '0') do
  begin
    SetLength(LQuotient, Length(LQuotient) - 1);
    Inc(LExponent);
    Dec(LDrop);
  end;

  Result := Default(TDecimal);
  Result.FDigits := LQuotient;
  Result.FExponent := LExponent;
  Result.FNegative := LNegative;
  Result := if LDrop > 0 then Result.DropDigits(LDrop, drHalfUp) else Make(LQuotient, LExponent, LNegative);
end;

class function TDecimal.WholeQuotient(const ALeft, ARight: TDecimal): TDecimal;
begin
  if ARight.IsZero then
  begin
    raise EZeroDivide.Create(SDecimalZeroDivide);
  end;

  if ALeft.IsZero then
  begin
    Exit(Default(TDecimal));
  end;

  { 지수를 맞추면 정수끼리의 나눗셈이다 }
  var LDividend := ALeft.FDigits;
  var LDivisor := ARight.FDigits;
  var LShift := ALeft.FExponent - ARight.FExponent;
  if LShift >= 0 then
  begin
    LDividend := LDividend + StringOfChar('0', LShift);
  end
  else
  begin
    LDivisor := LDivisor + StringOfChar('0', -LShift);
  end;

  if Length(LDividend) - Length(LDivisor) > CMaxDigits then
  begin
    raise EOverflow.Create(SDecimalTooBig);
  end;

  var LRemainder := '';
  var LQuotient := '';
  for var I := 1 to Length(LDividend) do
  begin
    LQuotient := StripLeft(LQuotient + DivideStep(LRemainder, LDividend[I], LDivisor));
  end;

  if Length(LQuotient) > CMaxDigits then
  begin
    raise EOverflow.Create(SDecimalTooBig);
  end;

  Result := Make(LQuotient, 0, ALeft.FNegative <> ARight.FNegative);
end;

class operator TDecimal.IntDivide(const ALeft, ARight: TDecimal): TDecimal;
begin
  Result := WholeQuotient(ALeft, ARight);
end;

class operator TDecimal.Modulus(const ALeft, ARight: TDecimal): TDecimal;
begin
  var LQuotient := WholeQuotient(ALeft, ARight);
  if LQuotient.IsZero then
  begin
    Exit(ALeft);
  end;

  { 몫 × 나누는 수가 200자리를 넘으면 반올림되어 나머지가 틀린다. 숫자 그대로 셈한다. }
  var LProduct := MultiplyDigits(LQuotient.FDigits, ARight.FDigits);
  var LProductExponent := LQuotient.FExponent + ARight.FExponent;
  var LExponent := if ALeft.FExponent < LProductExponent then ALeft.FExponent else LProductExponent;

  Result := Make(SubtractDigits(
    ALeft.FDigits + StringOfChar('0', ALeft.FExponent - LExponent),
    LProduct + StringOfChar('0', LProductExponent - LExponent)), LExponent, ALeft.FNegative);
end;

class operator TDecimal.Negative(const AValue: TDecimal): TDecimal;
begin
  Result := AValue;
  Result.FNegative := not AValue.IsZero and not AValue.FNegative;
end;

class function TDecimal.Compare(const ALeft, ARight: TDecimal): Integer;
begin
  { 부호가 다르면 부호가, 같으면 첫 숫자의 자리가, 그것도 같으면 숫자들이 가른다. }
  var LLeftSign := if ALeft.IsZero then 0 else (if ALeft.FNegative then -1 else 1);
  var LRightSign := if ARight.IsZero then 0 else (if ARight.FNegative then -1 else 1);
  if (LLeftSign <> LRightSign) or (LLeftSign = 0) then
  begin
    Exit(LLeftSign - LRightSign);
  end;

  Result := (Length(ALeft.FDigits) + ALeft.FExponent) - (Length(ARight.FDigits) + ARight.FExponent);
  if Result = 0 then
  begin
    Result := CompareStr(ALeft.FDigits, ARight.FDigits);
  end;

  Result := Result * LLeftSign;
end;

class operator TDecimal.Equal(const ALeft, ARight: TDecimal): Boolean;
begin
  Result := (ALeft.FDigits = ARight.FDigits) and (ALeft.FExponent = ARight.FExponent) and
    (ALeft.FNegative = ARight.FNegative);
end;

class operator TDecimal.NotEqual(const ALeft, ARight: TDecimal): Boolean;
begin
  Result := not (ALeft = ARight);
end;

class operator TDecimal.LessThan(const ALeft, ARight: TDecimal): Boolean;
begin
  Result := Compare(ALeft, ARight) < 0;
end;

class operator TDecimal.LessThanOrEqual(const ALeft, ARight: TDecimal): Boolean;
begin
  Result := Compare(ALeft, ARight) <= 0;
end;

class operator TDecimal.GreaterThan(const ALeft, ARight: TDecimal): Boolean;
begin
  Result := Compare(ALeft, ARight) > 0;
end;

class operator TDecimal.GreaterThanOrEqual(const ALeft, ARight: TDecimal): Boolean;
begin
  Result := Compare(ALeft, ARight) >= 0;
end;

class function TDecimal.EqualityComparer: IEqualityComparer<TDecimal>;
begin
  Result := TEqualityComparer<TDecimal>.Construct(SameDecimal, HashDecimal);
end;

function TDecimal.GetHashCode: Integer;
begin
  { FNV-1a. 넘침은 뜻한 것이라 64비트로 셈하고 자른다. }
  var LHash: UInt64 := 2166136261;
  for var I := 1 to Length(FDigits) do
  begin
    LHash := ((LHash xor Ord(FDigits[I])) * 16777619) and $FFFFFFFF;
  end;

  LHash := ((LHash xor UInt64(FExponent and $FFFF)) * 16777619) and $FFFFFFFF;
  if FNegative then
  begin
    LHash := LHash xor $55555555;
  end;

  Result := Integer(LHash and $7FFFFFFF);
end;

class function TDecimal.TryParse(const AText: string; out AValue: TDecimal): Boolean;
begin
  AValue := Default(TDecimal);
  Result := False;

  var LPos := 1;
  var LNegative := False;
  if (AText <> '') and ((AText[1] = '-') or (AText[1] = '+')) then
  begin
    LNegative := AText[1] = '-';
    Inc(LPos);
  end;

  var LDigits := '';
  var LExponent := 0;
  var LPointSeen := False;
  while LPos <= Length(AText) do
  begin
    var LChar := AText[LPos];
    if (LChar >= '0') and (LChar <= '9') then
    begin
      LDigits := LDigits + LChar;
      if LPointSeen then
      begin
        Dec(LExponent);
      end;
    end
    else
    if (LChar = '.') and not LPointSeen then
    begin
      LPointSeen := True;
    end
    else
    begin
      Break;
    end;

    Inc(LPos);
  end;

  if LDigits = '' then
  begin
    Exit;
  end;

  if LPos <= Length(AText) then
  begin
    { 남은 것은 지수뿐이어야 한다: E, 부호, 숫자 1~6개 }
    if (AText[LPos] <> 'E') and (AText[LPos] <> 'e') then
    begin
      Exit;
    end;

    Inc(LPos);
    var LPowerSign := 1;
    if (LPos <= Length(AText)) and ((AText[LPos] = '-') or (AText[LPos] = '+')) then
    begin
      LPowerSign := if AText[LPos] = '-' then -1 else 1;
      Inc(LPos);
    end;

    var LCount := Length(AText) - LPos + 1;
    if (LCount < 1) or (LCount > 6) then
    begin
      Exit;
    end;

    var LPower := 0;
    for var I := LPos to Length(AText) do
    begin
      if (AText[I] < '0') or (AText[I] > '9') then
      begin
        Exit;
      end;

      LPower := LPower * 10 + Ord(AText[I]) - Ord('0');
    end;

    LExponent := LExponent + LPowerSign * LPower;
  end;

  LDigits := StripLeft(LDigits);
  if (LDigits <> '') and (Length(LDigits) + LExponent > CMaxMagnitude) then
  begin
    Exit;
  end;

  AValue := Make(LDigits, LExponent, LNegative);
  Result := True;
end;

class function TDecimal.Parse(const AText: string): TDecimal;
begin
  if not TryParse(AText, Result) then
  begin
    raise EConvertError.CreateFmt(SDecimalInvalid, [AText]);
  end;
end;

function TDecimal.Abs: TDecimal;
begin
  Result := Self;
  Result.FNegative := False;
end;

function TDecimal.Truncate: TDecimal;
begin
  Result := Round(0, drDown);
end;

function TDecimal.Ceil: TDecimal;
begin
  Result := Round(0, drCeiling);
end;

function TDecimal.Floor: TDecimal;
begin
  Result := Round(0, drFloor);
end;

function TDecimal.Power(AExponent: Integer): TDecimal;
begin
  Result := 1;
  var LLeft: Int64 := AExponent;
  if LLeft = 0 then
  begin
    Exit;
  end;

  if IsZero then
  begin
    if AExponent < 0 then
    begin
      raise EZeroDivide.Create(SDecimalZeroDivide);
    end;

    Exit(Self);
  end;

  if LLeft < 0 then
  begin
    LLeft := -LLeft;
  end;

  var LSquare := Self;
  while True do
  begin
    if Odd(LLeft) then
    begin
      Result := Result * LSquare;
    end;

    LLeft := LLeft div 2;
    if LLeft = 0 then
    begin
      Break;
    end;

    LSquare := LSquare * LSquare;
  end;

  if AExponent < 0 then
  begin
    Result := TDecimal(1) / Result;
  end;
end;

function TDecimal.GetDecimals: Integer;
begin
  Result := if FExponent < 0 then -FExponent else 0;
end;

function TDecimal.GetIntegerDigits: Integer;
begin
  Result := Length(FDigits) + FExponent;
  if (Result < 0) or (FDigits = '') then
  begin
    Result := 0;
  end;
end;

function TDecimal.GetIsNegative: Boolean;
begin
  Result := FNegative;
end;

function TDecimal.GetIsZero: Boolean;
begin
  Result := FDigits = '';
end;

function TDecimal.GetSignificantDigits: Integer;
begin
  Result := Length(FDigits);
end;

function TDecimal.Round(ADecimals: Integer; AMode: TDecimalRounding): TDecimal;
begin
  Result := DropDigits(-ADecimals - FExponent, AMode);
end;

function TDecimal.RoundSignificant(ACount: Integer; AMode: TDecimalRounding): TDecimal;
begin
  Result := DropDigits(Length(FDigits) - ACount, AMode);
end;

function TDecimal.ToString: string;
begin
  Result := ToText(0, '.');
end;

function TDecimal.ToText(AMinDecimals: Integer; APoint: Char; AGroup: Char): string;
begin
  var LWhole := FDigits;
  var LFraction := '';

  if FExponent >= 0 then
  begin
    LWhole := LWhole + StringOfChar('0', FExponent);
  end
  else
  begin
    if Length(LWhole) < -FExponent then
    begin
      LWhole := StringOfChar('0', -FExponent - Length(LWhole)) + LWhole;
    end;

    LFraction := Copy(LWhole, Length(LWhole) + FExponent + 1, MaxInt);
    SetLength(LWhole, Length(LWhole) + FExponent);
  end;

  if LWhole = '' then
  begin
    LWhole := '0';
  end;

  if Length(LFraction) < AMinDecimals then
  begin
    LFraction := LFraction + StringOfChar('0', AMinDecimals - Length(LFraction));
  end;

  if AGroup <> #0 then
  begin
    var LPos := Length(LWhole) - 2;
    while LPos > 1 do
    begin
      Insert(AGroup, LWhole, LPos);
      Dec(LPos, 3);
    end;
  end;

  Result := LWhole;
  if LFraction <> '' then
  begin
    Result := Result + APoint + LFraction;
  end;

  if FNegative then
  begin
    Result := '-' + Result;
  end;
end;

function TDecimal.TryToInt64(out AValue: Int64): Boolean;
begin
  AValue := 0;
  Result := (FExponent >= 0) and (GetIntegerDigits <= 19) and TryStrToInt64(ToString, AValue);
end;

function TDecimal.TryToCurrency(out AValue: Currency): Boolean;
begin
  AValue := 0;

  var LScaled := Self;
  if not IsZero then
  begin
    Inc(LScaled.FExponent, CCurrencyDecimals);
  end;

  var LCount: Int64;
  Result := LScaled.TryToInt64(LCount);
  if Result then
  begin
    PInt64(@AValue)^ := LCount;
  end;
end;

function TDecimal.ToInt64: Int64;
begin
  if not TryToInt64(Result) then
  begin
    raise ERangeError.CreateFmt(SDecimalNotWhole, [ToString]);
  end;
end;

function TDecimal.ToCurrency: Currency;
begin
  if not TryToCurrency(Result) then
  begin
    raise ERangeError.CreateFmt(SDecimalNotCurrency, [ToString]);
  end;
end;

function TDecimal.ToDouble: Double;
begin
  if IsZero then
  begin
    Exit(0);
  end;

  if (GetIntegerDigits > 309) or
     not TryStrToFloat((if FNegative then '-' else '') + FDigits + 'E' + IntToStr(FExponent), Result,
       TFormatSettings.Invariant) then
  begin
    raise ERangeError.Create(SDecimalNotDouble);
  end;
end;

{$ENDREGION}

end.
