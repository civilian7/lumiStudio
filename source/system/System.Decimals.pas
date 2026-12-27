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
  /// <summary>나눈 몫의 합이 원래 값과 어긋날 때, 남는(모자라는) 단수를 붙일 곳.</summary>
  TAllocationRest = (
    /// <summary>한 단위씩, 단수 처리로 가장 많이 잃은 몫부터. 같으면 앞의 것이 먼저입니다.</summary>
    arSpread,
    /// <summary>첫째 몫에 모두.</summary>
    arFirst,
    /// <summary>마지막 몫에 모두.</summary>
    arLast,
    /// <summary>비율이 가장 큰 몫에 모두. 같으면 앞의 것입니다.</summary>
    arLargest
  );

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
  ///   0.100000001490116 이 된다. <c>ToDecimal</c> 은 그 자릿수로 읽는다.</para>
  ///   <para><b>반올림의 방향.</b> 환급처럼 음수가 되는 금액에서 갈리므로 방식(<c>TDecimalRounding</c>)마다 적습니다.</para>
  ///   <code>
  ///                2.4   2.5   2.6  -2.4  -2.5  -2.6
  ///   drHalfUp      2     3     3    -2    -3    -3    사사오입. 딱 절반은 0 에서 먼 쪽
  ///   drHalfDown    2     2     3    -2    -2    -3    딱 절반은 0 쪽
  ///   drHalfEven    2     2     3    -2    -2    -3    딱 절반은 짝수 쪽(은행식)
  ///   drUp          3     3     3    -3    -3    -3    올림. 0 에서 먼 쪽
  ///   drDown        2     2     2    -2    -2    -2    버림. 0 쪽
  ///   drCeiling     3     3     3    -2    -2    -2    언제나 큰 쪽
  ///   drFloor       2     2     2    -3    -3    -3    언제나 작은 쪽
  ///   </code>
  ///   <para>주의: 초기화하지 않은 값도 0 이다. 빈 값을 뜻하는 것은 없다.</para>
  /// </remarks>
  TDecimal = record
  private
    { 값 = ±FDigits × 10^FExponent. 앞뒤의 0 은 떼어 두고 0 은 빈 글이다 — 그래서 0 으로 채운 메모리도 0 이고,
      같은 값은 언제나 같은 모양이다. }
    FDigits: string;
    FExponent: Integer;
    FNegative: Boolean;

    { AValue 를 AOver 로 나눈 몫을 정수로. 나눗셈을 거쳐 반올림하면 40자리에서 한 번 더 반올림되므로 나머지로 정한다. }
    class function RoundedQuotient(const AValue, AOver: TDecimal; AMode: TDecimalRounding): TDecimal; static;
    class function Make(const ADigits: string; AExponent: Integer; ANegative: Boolean): TDecimal; static;
    class function TryParsePlain(const AText: string; out AValue: TDecimal): Boolean; static;
    class function WholeQuotient(const ALeft, ARight: TDecimal): TDecimal; static;
    { 값 = AWhole × 10^-AScale 이면 True }
    function  TryToScaled(out AWhole: Int64; out AScale: Integer): Boolean;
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

    /// <summary>0.</summary>
    class function Zero: TDecimal; static;
    /// <summary>1.</summary>
    class function One: TDecimal; static;
    /// <summary>로캘과 상관없는 글(<c>-1234.5</c>, <c>1.5E3</c>)을 읽습니다. 자리 구분 기호나 빈칸은 받지 않습니다.</summary>
    /// <exception cref="EConvertError">숫자가 아니거나 5000자리를 넘을 때.</exception>
    class function Parse(const AText: string): TDecimal; overload; static;
    /// <summary><see cref="Parse"/> 와 같고, 예외 대신 False 를 돌려줍니다.</summary>
    class function TryParse(const AText: string; out AValue: TDecimal): Boolean; overload; static;
    /// <summary>사람이 보는 글(<c>1,234.50</c>)을 <paramref name="ASettings"/> 의 소수점과 천 단위 구분 기호로 읽습니다.</summary>
    /// <remarks>
    ///   앞뒤 빈칸은 뗍니다. 구분 기호는 없어도 되지만, 있으면 세 자리마다 있어야 합니다.
    ///   <para>주의: <c>1,5</c> 를 15 로 읽지 않는다 — 소수점이 쉼표인 곳에서 온 글일 수 있다. 숫자가 아닌 것으로 본다.</para>
    /// </remarks>
    /// <exception cref="EConvertError">숫자가 아닐 때.</exception>
    class function Parse(const AText: string; const ASettings: TFormatSettings): TDecimal; overload; static;
    /// <summary>로캘의 글을 읽습니다. 숫자가 아니면 예외 대신 False.</summary>
    class function TryParse(const AText: string; out AValue: TDecimal; const ASettings: TFormatSettings): Boolean; overload; static;
    /// <summary><c>Double</c> 을 보이는 값으로 읽습니다.</summary>
    /// <param name="AValue">읽을 수.</param>
    /// <param name="ADigits">유효 숫자. 기본 15 면 <c>0.1 + 0.2</c> 가 0.3 이고, 17 이면 0.30000000000000004 입니다.</param>
    /// <exception cref="EConvertError">무한대나 NaN 일 때.</exception>
    class function FromDouble(const AValue: Double; ADigits: Integer = 15): TDecimal; static;
    /// <summary><paramref name="ALeft"/> 가 작으면 음수, 같으면 0, 크면 양수.</summary>
    class function Compare(const ALeft, ARight: TDecimal): Integer; static;
    class function Min(const ALeft, ARight: TDecimal): TDecimal; overload; static;
    class function Max(const ALeft, ARight: TDecimal): TDecimal; overload; static;
    /// <exception cref="EArgumentException">비어 있을 때.</exception>
    class function Min(const AValues: array of TDecimal): TDecimal; overload; static;
    /// <exception cref="EArgumentException">비어 있을 때.</exception>
    class function Max(const AValues: array of TDecimal): TDecimal; overload; static;
    /// <summary>합. 비어 있으면 0.</summary>
    class function Sum(const AValues: array of TDecimal): TDecimal; static;
    /// <summary>평균. 자릿수는 나누기와 같습니다(유효 숫자 40자리).</summary>
    /// <exception cref="EArgumentException">비어 있을 때.</exception>
    class function Average(const AValues: array of TDecimal): TDecimal; static;
    /// <summary>값으로 견주는 비교기. <c>TDictionary&lt;TDecimal, string&gt;.Create(TDecimal.EqualityComparer)</c> 처럼 씁니다.</summary>
    /// <remarks>주의: 넘기지 않으면 기본 비교기가 메모리를 견줘 같은 값을 다른 키로 본다.</remarks>
    class function EqualityComparer: IEqualityComparer<TDecimal>; static;

    function Abs: TDecimal;
    /// <summary>부호를 뒤집은 값.</summary>
    function Negate: TDecimal;
    /// <summary>음수면 -1, 0 이면 0, 양수면 1.</summary>
    function Sign: Integer;
    /// <summary>소수가 없는지.</summary>
    function IsInteger: Boolean;
    /// <summary><see cref="Compare"/>(Self, AOther).</summary>
    function CompareTo(const AOther: TDecimal): Integer;
    function Equals(const AOther: TDecimal): Boolean;
    /// <summary><paramref name="AMin"/> 과 <paramref name="AMax"/> 를 포함해 그 사이인지.</summary>
    function InRange(const AMin, AMax: TDecimal): Boolean;
    /// <summary>범위를 벗어나면 가까운 끝값.</summary>
    /// <exception cref="EArgumentException"><paramref name="AMin"/> 이 <paramref name="AMax"/> 보다 클 때.</exception>
    function Clamp(const AMin, AMax: TDecimal): TDecimal;

    /// <summary>값의 <paramref name="APercent"/> 퍼센트. <c>Price.Percent(10)</c> 은 값의 10% 입니다. 반올림하지 않습니다.</summary>
    function Percent(const APercent: TDecimal): TDecimal;
    /// <summary><paramref name="APercent"/> 퍼센트를 더한 값. 음수면 깎습니다: <c>Price.AddPercent(-15).Round</c>.</summary>
    function AddPercent(const APercent: TDecimal): TDecimal;
    /// <summary><paramref name="AMultiple"/> 의 배수로 반올림합니다. <c>Total.RoundToMultiple(10, drDown)</c> 은 10원 미만 절사입니다.</summary>
    /// <param name="AMultiple">0 보다 큰 수. 0.05 나 500 처럼 10 의 거듭제곱이 아니어도 됩니다.</param>
    /// <param name="AMode">반올림 방식. 기본은 사사오입.</param>
    /// <exception cref="EArgumentException"><paramref name="AMultiple"/> 이 0 이하일 때.</exception>
    function RoundToMultiple(const AMultiple: TDecimal; AMode: TDecimalRounding = drHalfUp): TDecimal;
    /// <summary>부가세가 든 합계를 공급가액과 세액으로 나눕니다. 둘을 더하면 언제나 이 값입니다.</summary>
    /// <remarks>공급가액을 셈해 반올림하고 나머지를 세액으로 둡니다: 10,000원은 9,091원과 909원.</remarks>
    /// <param name="ASupply">공급가액.</param>
    /// <param name="ATax">세액.</param>
    /// <param name="ARate">세율(퍼센트). 0 이상.</param>
    /// <param name="ADecimals">공급가액의 소수 자릿수. 원이면 0.</param>
    /// <param name="AMode">공급가액의 반올림 방식.</param>
    /// <exception cref="EArgumentException">세율이 음수일 때.</exception>
    procedure SplitVat(var ASupply, ATax: TDecimal; const ARate: TDecimal; ADecimals: Integer = 0;
      AMode: TDecimalRounding = drHalfUp); overload;
    /// <summary>세율 10% 로 나눕니다.</summary>
    procedure SplitVat(var ASupply, ATax: TDecimal); overload;
    /// <summary>똑같이 나눕니다. 합은 언제나 이 값입니다: 100 을 셋으로 나누면 34, 33, 33.</summary>
    /// <param name="ACount">몫의 개수. 1 이상.</param>
    /// <param name="ADecimals">몫의 소수 자릿수. 이 값의 소수가 더 길면 그 자릿수를 씁니다.</param>
    function Allocate(ACount: Integer; ADecimals: Integer = 0): TArray<TDecimal>; overload;
    /// <summary>비율대로 나눕니다. 합은 언제나 이 값입니다.</summary>
    /// <remarks>끝수는 버린 것이 큰 몫부터 하나씩 더합니다. 버린 것이 같으면 앞의 것이 먼저입니다.</remarks>
    /// <param name="AWeights">비율. 음수가 없고 합이 0 보다 커야 합니다. 합이 1 이나 100 일 필요는 없습니다.</param>
    /// <param name="ADecimals">몫의 소수 자릿수. 이 값의 소수가 더 길면 그 자릿수를 씁니다.</param>
    /// <exception cref="EArgumentException">비율이 없거나, 음수가 있거나, 합이 0 일 때.</exception>
    function Allocate(const AWeights: array of TDecimal; ADecimals: Integer = 0): TArray<TDecimal>; overload;
    /// <summary>비율대로 나누되, 몫마다 <paramref name="AMultiple"/> 의 배수로 단수 처리합니다. 합은 언제나 이 값입니다.</summary>
    /// <remarks>항목마다 단수 처리한 합은 원래 값과 어긋나기 마련이다. 그 차이를 <paramref name="ARest"/> 가 정한 몫에
    ///   붙인다.</remarks>
    /// <exception cref="EArgumentException">이 값이 <paramref name="AMultiple"/> 의 배수가 아닐 때(몫이 모두 배수이면서 합이
    ///   이 값일 수 없습니다), 비율이 틀렸을 때.</exception>
    function Allocate(const AWeights: array of TDecimal; const AMultiple: TDecimal; AMode: TDecimalRounding;
      ARest: TAllocationRest = arSpread): TArray<TDecimal>; overload;

    /// <summary>
    ///   DB 의 <c>NUMERIC(APrecision, ADecimals)</c> 에 그대로 들어가는지: 전체 <paramref name="APrecision"/> 자리 중 소수가
    ///   <paramref name="ADecimals"/> 자리. False 면 저장할 때 반올림되거나 넘칩니다.
    /// </summary>
    function Fits(APrecision, ADecimals: Integer): Boolean;
    /// <summary><see cref="Fits"/> 가 아니면 예외를 냅니다.</summary>
    /// <exception cref="ERangeError">들어가지 않을 때.</exception>
    procedure CheckFits(APrecision, ADecimals: Integer);
    /// <summary><paramref name="AMultiple"/> 로 나누어떨어지는지. <c>Paid.IsMultipleOf(10)</c></summary>
    /// <exception cref="EArgumentException"><paramref name="AMultiple"/> 이 0 이하일 때.</exception>
    function IsMultipleOf(const AMultiple: TDecimal): Boolean;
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
    function Round(ADecimals: Integer = 0; AMode: TDecimalRounding = drHalfUp): TDecimal; overload;
    /// <summary>유효 숫자 <paramref name="ACount"/> 자리까지 반올림합니다.</summary>
    function RoundSignificant(ACount: Integer; AMode: TDecimalRounding = drHalfUp): TDecimal;

    /// <summary>로캘과 상관없는 글: 소수점은 <c>.</c>, 자리 구분 기호와 지수는 없습니다. <see cref="Parse"/> 로 읽으면
    ///   같은 값입니다.</summary>
    function ToString: string; overload;
    /// <summary>로캘과 상관없는 글을 소수 <paramref name="ADecimals"/> 자리로(사사오입, 모자라면 0 을 채움): <c>1.5</c> 는 <c>1.50</c>.</summary>
    function ToString(ADecimals: Integer): string; overload;
    /// <summary>사람이 볼 글: 천 단위 구분 기호를 넣고 소수를 <paramref name="ADecimals"/> 자리로 맞춥니다. <c>1,234.50</c></summary>
    function Format(ADecimals: Integer): string; overload;
    /// <summary>소수 자리를 줄이지도 채우지도 않습니다. <c>1,234.5</c></summary>
    function Format: string; overload;
    /// <summary><paramref name="ASettings"/> 의 소수점과 구분 기호를 씁니다.</summary>
    function Format(ADecimals: Integer; const ASettings: TFormatSettings): string; overload;
    /// <summary><c>FormatFloat</c> 의 서식으로 쓰되 끝자리까지 그대로입니다: <c>#,##0.00;(#,##0.00);-</c>.</summary>
    /// <remarks>
    ///   세미콜론으로 나눈 구역은 양수, 음수, 0 이고, 비어 있으면 첫 구역을 씁니다. 구역은 반올림하기 전의 값으로 고릅니다.
    ///   <para>반올림은 사사오입입니다. 음수 구역이 없을 때 반올림해서 0 이 된 음수에는 부호가 없습니다: -0.004 는
    ///   <c>0.00</c>.</para>
    ///   <para>빈 서식은 모든 자리를 지수 없이 씁니다.</para>
    /// </remarks>
    function Format(const AFormat: string): string; overload;
    /// <summary><paramref name="ASettings"/> 의 소수점과 구분 기호를 씁니다.</summary>
    function Format(const AFormat: string; const ASettings: TFormatSettings): string; overload;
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
    /// <summary><c>Double</c> 의 범위를 넘으면 False.</summary>
    function TryToDouble(out AValue: Double): Boolean;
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

  /// <summary>
  ///   단수 처리 규칙 하나: 어느 단위로(<see cref="Multiple"/>), 어느 쪽으로(<see cref="Mode"/>).
  /// </summary>
  /// <remarks>
  ///   업무의 규칙에 이름을 붙여 한 곳에 두고, 셈하는 곳에서는 그 이름만 씁니다. 글로 바꿔 설정이나 DB 의 규칙 표에 둘 수
  ///   있습니다.
  ///   <code>
  ///   var TaxRule := TRoundingRule.TenWonDown;             // 10원 미만 버림
  ///   Tax := (Base * Rate).Round(TaxRule);
  ///   Settings.Values['tax'] := TaxRule.ToString;          // '10 Down'
  ///   TaxRule := TRoundingRule.Parse(Settings.Values['tax']);
  ///   </code>
  ///   <para>채우지 않은 규칙(<c>Default(TRoundingRule)</c>)은 아무것도 바꾸지 않고, 글은 <c>None</c> 입니다.</para>
  /// </remarks>
  TRoundingRule = record
  private
    FMode: TDecimalRounding;
    FMultiple: TDecimal;
  public
    /// <param name="AMultiple">단위. 0.01, 1, 10, 1000 처럼 0 보다 큰 수.</param>
    /// <param name="AMode">방식. 음수에서의 방향은 <see cref="TDecimal"/> 의 표에 있습니다.</param>
    /// <exception cref="EArgumentException">단위가 0 이하일 때.</exception>
    class function Create(const AMultiple: TDecimal; AMode: TDecimalRounding = drHalfUp): TRoundingRule; static;
    /// <summary>소수 <paramref name="ADecimals"/> 자리로. 음수면 10, 100 단위입니다.</summary>
    class function Decimals(ADecimals: Integer; AMode: TDecimalRounding = drHalfUp): TRoundingRule; static;
    /// <summary>1원 미만 버림. 음수도 0 쪽으로 버립니다.</summary>
    class function WonDown: TRoundingRule; static;
    /// <summary>10원 미만 버림. 음수도 0 쪽으로 버립니다.</summary>
    class function TenWonDown: TRoundingRule; static;

    /// <summary><c>10 Down</c> 같은 글을 읽습니다. 방식은 <c>HalfUp</c>, <c>HalfDown</c>, <c>HalfEven</c>, <c>Up</c>,
    ///   <c>Down</c>, <c>Ceiling</c>, <c>Floor</c> 입니다.</summary>
    /// <exception cref="EConvertError">규칙이 아닐 때. 빈 글도 규칙이 아닙니다.</exception>
    class function Parse(const AText: string): TRoundingRule; static;
    class function TryParse(const AText: string; out ARule: TRoundingRule): Boolean; static;

    /// <summary>규칙대로 다듬은 값.</summary>
    function Apply(const AValue: TDecimal): TDecimal;
    /// <summary>이미 규칙에 맞는 값인지(<see cref="Apply"/> 가 바꾸지 않는지).</summary>
    function Accepts(const AValue: TDecimal): Boolean;
    /// <summary>로캘과 상관없는 글: <c>10 Down</c>, <c>0.01 HalfUp</c>.</summary>
    function ToString: string;

    property Mode: TDecimalRounding read FMode;
    property Multiple: TDecimal read FMultiple;
  end;

  /// <summary>단수 처리 규칙을 받는 <see cref="TDecimal"/> 의 메서드.</summary>
  TDecimalRuleHelper = record helper for TDecimal
    /// <summary><c>ARule.Apply(Self)</c> 와 같습니다.</summary>
    function Round(const ARule: TRoundingRule): TDecimal; overload;
    /// <summary>비율대로 나누고 몫마다 규칙을 적용합니다. 합은 언제나 이 값입니다.</summary>
    /// <exception cref="EArgumentException">이 값이 규칙의 단위로 나누어떨어지지 않을 때, 비율이 틀렸을 때, 채우지 않은
    ///   규칙일 때.</exception>
    function Allocate(const AWeights: array of TDecimal; const ARule: TRoundingRule;
      ARest: TAllocationRest = arSpread): TArray<TDecimal>; overload;
  end;

  { 다른 타입에서 TDecimal 로. SysUtils 의 헬퍼를 이어받는다 — 이 유닛을 uses 한 곳에서도 'abc'.Trim 이나 I.ToString 이
    그대로 있다. }

  /// <summary>글에서 <see cref="TDecimal"/> 로.</summary>
  TDecimalStringHelper = type helper(TStringHelper) for string
    /// <summary>이 PC 의 로캘로 읽습니다: <c>'1,234.50'.ToDecimal</c>. 규칙은 <c>TDecimal.Parse</c> 와 같습니다.</summary>
    /// <exception cref="EConvertError">숫자가 아닐 때.</exception>
    function ToDecimal: TDecimal; overload;
    function ToDecimal(const ASettings: TFormatSettings): TDecimal; overload;
    /// <summary>숫자가 아니면 <paramref name="ADefault"/>.</summary>
    function ToDecimal(const ADefault: TDecimal): TDecimal; overload;
    function TryToDecimal(out AValue: TDecimal): Boolean;
  end;

  TDecimalDoubleHelper = type helper(TDoubleHelper) for Double
    /// <summary>보이는 값으로 읽습니다: 0.1 은 정확히 0.1 이고, <c>0.1 + 0.2</c> 는 0.3 입니다(<c>TDecimal.FromDouble</c>).</summary>
    function ToDecimal: TDecimal;
  end;

  TDecimalCurrencyHelper = type helper(TCurrencyHelper) for Currency
    function ToDecimal: TDecimal;
  end;

  TDecimalInt64Helper = type helper(TInt64Helper) for Int64
    function ToDecimal: TDecimal;
  end;

  TDecimalIntegerHelper = type helper(TIntegerHelper) for Integer
    function ToDecimal: TDecimal;
  end;

  TDecimalCardinalHelper = type helper(TCardinalHelper) for Cardinal
    function ToDecimal: TDecimal;
  end;

  TDecimalSmallIntHelper = type helper(TSmallIntHelper) for SmallInt
    function ToDecimal: TDecimal;
  end;

  TDecimalWordHelper = type helper(TWordHelper) for Word
    function ToDecimal: TDecimal;
  end;

  TDecimalShortIntHelper = type helper(TShortIntHelper) for ShortInt
    function ToDecimal: TDecimal;
  end;

  TDecimalByteHelper = type helper(TByteHelper) for Byte
    function ToDecimal: TDecimal;
  end;

  TDecimalNativeIntHelper = type helper(TNativeIntHelper) for NativeInt
    function ToDecimal: TDecimal;
  end;

  TDecimalUInt64Helper = type helper(TQWordHelper) for UInt64
    function ToDecimal: TDecimal;
  end;

  TDecimalSingleHelper = type helper(TSingleHelper) for Single
    /// <summary>유효 숫자 7자리로 읽습니다. 0.1 은 정확히 0.1 입니다.</summary>
    function ToDecimal: TDecimal;
  end;

  /// <summary>수를 하나씩 보태며 합계, 평균, 최솟값, 최댓값을 끝자리까지 셉니다.</summary>
  /// <remarks>
  ///   18자리 안의 수는 정수로 더하므로 만 줄의 금액을 <c>+</c> 로 더하는 것보다 훨씬 빠릅니다.
  ///   <para>주의: 레코드라 처음에 <c>Default(TDecimalTotal)</c> 로 비운다.</para>
  /// </remarks>
  TDecimalTotal = record
  strict private
    FCount: Integer;
    { 18자리 안의 수는 × 10^-FScale 의 정수로 센다: 합, 최솟값, 최댓값 }
    FWhole: Int64;
    FLow: Int64;
    FHigh: Int64;
    FScale: Integer;
    FHasWhole: Boolean;
    { 그렇게 셀 수 없는 수와, 자릿수가 바뀌거나 합이 커져 옮긴 것 }
    FHasRest: Boolean;
    FRest: TDecimal;
    FMax: TDecimal;
    FMin: TDecimal;
    procedure AddRest(const AValue: TDecimal);
    function  AddWhole(AWhole: Int64; AScale: Integer): Boolean;
    procedure Carry;
    function  GetAverage: TDecimal;
    function  GetMax: TDecimal;
    function  GetMin: TDecimal;
    function  GetSum: TDecimal;
  public
    procedure Add(const AValue: TDecimal);
    /// <summary>숫자가 적힌 글을 보탭니다. <see cref="TryReadNumber"/> 로 읽을 수 없으면 False 이고 아무것도 보태지 않습니다.</summary>
    /// <param name="AText">숫자가 적힌 글.</param>
    function  TryAdd(const AText: string): Boolean;
    /// <summary>따로 센 것을 합칩니다. 하나씩 보탠 것과 같습니다.</summary>
    procedure Merge(const AOther: TDecimalTotal);
    /// <summary>평균. 자릿수는 <see cref="TDecimal"/> 의 나누기와 같습니다.</summary>
    /// <exception cref="EZeroDivide">보탠 수가 없을 때.</exception>
    property Average: TDecimal read GetAverage;
    property Count: Integer read FCount;
    property Max: TDecimal read GetMax;
    property Min: TDecimal read GetMin;
    property Sum: TDecimal read GetSum;
  end;

  /// <summary>실수를 하나씩 보태며 합계, 평균, 최솟값, 최댓값을 셉니다.</summary>
  /// <remarks>
  ///   더할 때 떨어져 나간 끝자리를 따로 모아 돌려주므로(Neumaier) 많이 더해도 오차가 쌓이지 않습니다: 0.1 을 열 번 더하면 1 입니다.
  ///   <para>주의: 레코드라 처음에 <c>Default(TRealTotal)</c> 로 비운다.</para>
  /// </remarks>
  TRealTotal = record
  strict private
    FCount: Integer;
    FSum: Double;
    { FSum 에 담기지 못하고 떨어진 것의 합 }
    FLost: Double;
    FMax: Double;
    FMin: Double;
    procedure AddToSum(const AValue: Double);
    function  GetAverage: Double;
    function  GetSum: Double;
  public
    procedure Add(const AValue: Double);
    /// <summary>따로 센 것을 합칩니다.</summary>
    procedure Merge(const AOther: TRealTotal);
    /// <summary>평균. 보탠 수가 없으면 0.</summary>
    property Average: Double read GetAverage;
    property Count: Integer read FCount;
    property Max: Double read FMax;
    property Min: Double read FMin;
    property Sum: Double read GetSum;
  end;

{ ---- 숫자가 적힌 글 읽기 ---- }

/// <summary>숫자가 적힌 글을 읽습니다. 앱이 적은 글(<c>1234.5</c>)과 사람이 적은 글(<c>1,234.5</c>)을 모두 압니다.</summary>
/// <remarks>
///   <para>순서대로 봅니다: 구분 기호가 없는 글(소수점은 점), 이 PC 의 로캘, 쉼표로 나누고 점이 소수점인 글. 구분 기호는
///   세 자리마다 있어야 합니다. <c>1,5</c> 는 15 가 아니라 읽을 수 없는 글입니다(소수점이 쉼표인 로캘에서는 1.5).</para>
///   <para>쉼표를 지우고 <c>TryStrToFloat</c> 로 읽지 말고 이 함수를 쓰십시오.</para>
/// </remarks>
function TryReadNumber(const AText: string; out AValue: TDecimal): Boolean; overload;
function TryReadNumber(const AText: string; out AValue: Double): Boolean; overload;

implementation

resourcestring
  SDecimalInvalid = '''%s'' is not a number';
  SDecimalNotWhole = '%s does not fit a whole number (Int64)';
  SDecimalNotCurrency = '%s does not fit a Currency';
  SDecimalNotDouble = 'The number is too big for a Double';
  SDecimalTooBig = 'The number is too big';
  SDecimalNotFinite = 'Infinity and NaN are not decimal numbers';
  SDecimalZeroDivide = 'Division by zero';
  SDecimalNotRule = '"%s" is not a rounding rule';
  SDecimalDoesNotFit = '%s does not fit in NUMERIC(%d,%d)';
  SDecimalNotMultiple = '%s cannot be shared out in multiples of %s';
  SDecimalNoValues = 'There are no values';
  SDecimalBadRange = 'The lowest value is greater than the highest';
  SDecimalBadMultiple = 'The multiple must be greater than 0';
  SDecimalBadRate = 'The rate must not be negative';
  SDecimalBadCount = 'The count must be at least 1';
  SDecimalBadWeights = 'The weights must not be negative and must add up to more than 0';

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

{ 대부분의 글: 부호, 숫자, 점 하나. 그리드가 칸마다 부르므로 메모리는 숫자 글 하나만 만든다 }
class function TDecimal.TryParsePlain(const AText: string; out AValue: TDecimal): Boolean;
var
  LBuffer: array[0..63] of Char;
begin
  Result := False;
  AValue := Default(TDecimal);
  var LLength := Length(AText);
  if (LLength = 0) or (LLength > Length(LBuffer)) then
  begin
    Exit;
  end;

  var LFirst := if (AText[1] = '-') or (AText[1] = '+') then 2 else 1;
  var LSeen := False;
  var LPoint := False;
  var LCount := 0;      { 앞의 0 을 뺀 숫자 }
  var LUsed := 0;       { 끝의 0 을 뺀 숫자 }
  var LDecimals := 0;
  for var I := LFirst to LLength do
  begin
    var LChar := AText[I];
    if (LChar >= '0') and (LChar <= '9') then
    begin
      LSeen := True;
      if LPoint then
      begin
        Inc(LDecimals);
      end;

      if (LCount > 0) or (LChar <> '0') then
      begin
        LBuffer[LCount] := LChar;
        Inc(LCount);
        if LChar <> '0' then
        begin
          LUsed := LCount;
        end;
      end;
    end
    else
    if (LChar = '.') and not LPoint then
    begin
      LPoint := True;
    end
    else
    begin
      Exit;
    end;
  end;

  Result := LSeen;
  if LUsed > 0 then
  begin
    SetString(AValue.FDigits, PChar(@LBuffer[0]), LUsed);
    AValue.FExponent := LCount - LUsed - LDecimals;
    AValue.FNegative := AText[1] = '-';
  end;
end;

class function TDecimal.TryParse(const AText: string; out AValue: TDecimal): Boolean;
begin
  if TryParsePlain(AText, AValue) then
  begin
    Exit(True);
  end;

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

class function TDecimal.Zero: TDecimal;
begin
  Result := Default(TDecimal);
end;

class function TDecimal.One: TDecimal;
begin
  Result := 1;
end;

class function TDecimal.TryParse(const AText: string; out AValue: TDecimal; const ASettings: TFormatSettings): Boolean;
begin
  AValue := Default(TDecimal);
  Result := False;

  { 구분 기호를 걷고 소수점을 '.' 로 바꾼 뒤 로캘과 상관없는 글로 읽는다 }
  var LText := System.SysUtils.Trim(AText);
  var LPlain := '';
  var LGroup := 0;        { 지난 구분 기호 뒤의 숫자 수 }
  var LGrouped := False;
  var LWhole := True;     { 아직 정수 부분인지 }
  for var I := 1 to Length(LText) do
  begin
    var LChar := LText[I];
    if LWhole and (LChar = ASettings.ThousandSeparator) and (LChar <> ASettings.DecimalSeparator) then
    begin
      if (LGroup = 0) or (LGroup > 3) or (LGrouped and (LGroup <> 3)) then
      begin
        Exit;
      end;

      LGrouped := True;
      LGroup := 0;

      Continue;
    end;

    if (LChar >= '0') and (LChar <= '9') then
    begin
      Inc(LGroup);
    end
    else
    if not ((I = 1) and ((LChar = '-') or (LChar = '+'))) then
    begin
      if LWhole and LGrouped and (LGroup <> 3) then
      begin
        Exit;
      end;

      LWhole := False;
      if LChar = ASettings.DecimalSeparator then
      begin
        LChar := '.';
      end
      else
      if LChar = '.' then
      begin
        Exit;
      end;
    end;

    LPlain := LPlain + LChar;
  end;

  if LWhole and LGrouped and (LGroup <> 3) then
  begin
    Exit;
  end;

  Result := TryParse(LPlain, AValue);
end;

class function TDecimal.Parse(const AText: string; const ASettings: TFormatSettings): TDecimal;
begin
  if not TryParse(AText, Result, ASettings) then
  begin
    raise EConvertError.CreateFmt(SDecimalInvalid, [AText]);
  end;
end;

{ "1,234.5" 처럼 쉼표로 세 자리씩 나누고 점이 소수점인 글에서 쉼표를 걷는다. 다른 꼴(지수, 잘못 나눈 글)은 False }
function WithoutGroups(const AText: string; out APlain: string): Boolean; forward;

function TryReadNumber(const AText: string; out AValue: TDecimal): Boolean;
begin
  var LText := AText.Trim;
  if TDecimal.TryParse(LText, AValue) then
  begin
    Exit(True);
  end;

  var LPlain: string;
  if (FormatSettings.DecimalSeparator = '.') and (FormatSettings.ThousandSeparator = ',') and WithoutGroups(LText, LPlain) then
  begin
    Exit(TDecimal.TryParse(LPlain, AValue));
  end;

  Result := TDecimal.TryParse(LText, AValue, FormatSettings) or
    TDecimal.TryParse(LText, AValue, TFormatSettings.Invariant);
end;

function WithoutGroups(const AText: string; out APlain: string): Boolean;
begin
  APlain := '';
  var LLength := Length(AText);
  var LFirst := 1;
  if (LLength > 0) and ((AText[1] = '-') or (AText[1] = '+')) then
  begin
    LFirst := 2;
  end;

  var LPlain := '';
  SetLength(LPlain, LLength);
  var LCount := 0;
  var LGroup := 0;
  var LGrouped := False;
  var LWhole := True;
  for var I := 1 to LLength do
  begin
    var LChar := AText[I];
    if (LChar >= '0') and (LChar <= '9') then
    begin
      Inc(LGroup);
    end
    else
    if LWhole and (LChar = ',') then
    begin
      if (LGroup = 0) or (LGroup > 3) or (LGrouped and (LGroup <> 3)) then
      begin
        Exit(False);
      end;

      LGrouped := True;
      LGroup := 0;

      Continue;
    end
    else
    if LWhole and (LChar = '.') then
    begin
      if not LGrouped or (LGroup <> 3) then
      begin
        Exit(False);
      end;

      LWhole := False;
    end
    else
    if I >= LFirst then
    begin
      Exit(False);
    end;

    Inc(LCount);
    LPlain[LCount] := LChar;
  end;

  Result := LGrouped and (not LWhole or (LGroup = 3));
  if Result then
  begin
    SetLength(LPlain, LCount);
    APlain := LPlain;
  end;
end;

function TryReadNumber(const AText: string; out AValue: Double): Boolean;
begin
  { 대부분의 글은 여기서 끝난다 — 그리드가 줄마다 부른다 }
  var LText := AText.Trim;
  { 주의: TFormatSettings.Invariant 는 부를 때마다 글이 여럿 든 레코드를 만든다 — 변환보다 그것이 몇 배 비싸다. 소수점이
    점인 로캘에서는 로캘의 것이 같은 뜻이다. }
  var LPointIsDecimal := FormatSettings.DecimalSeparator = '.';
  if (if LPointIsDecimal then TryStrToFloat(LText, AValue) else TryStrToFloat(LText, AValue, TFormatSettings.Invariant)) then
  begin
    Exit(True);
  end;

  { 쉼표가 소수점인 로캘에서는 "1,234" 의 뜻이 다르다 — 그때는 아래로 }
  var LPlain: string;
  if LPointIsDecimal and (FormatSettings.ThousandSeparator = ',') and WithoutGroups(LText, LPlain) then
  begin
    Exit(TryStrToFloat(LPlain, AValue));
  end;

  var LNumber: TDecimal;
  AValue := 0;
  Result := TryReadNumber(LText, LNumber) and LNumber.TryToDouble(AValue);
end;

function TDecimal.TryToScaled(out AWhole: Int64; out AScale: Integer): Boolean;
begin
  AWhole := 0;
  AScale := if FExponent < 0 then -FExponent else 0;
  var LZeros := if FExponent > 0 then FExponent else 0;
  Result := (Length(FDigits) + LZeros <= 18) and (AScale <= 18);
  if not Result then
  begin
    Exit;
  end;

  for var I := 1 to Length(FDigits) do
  begin
    AWhole := AWhole * 10 + (Ord(FDigits[I]) - Ord('0'));
  end;

  for var I := 1 to LZeros do
  begin
    AWhole := AWhole * 10;
  end;

  if FNegative then
  begin
    AWhole := -AWhole;
  end;
end;

function ScaledDecimal(AWhole: Int64; AScale: Integer): TDecimal;
begin
  Result := AWhole;
  if AWhole <> 0 then
  begin
    Result.FExponent := Result.FExponent - AScale;
  end;
end;

{ 정수로 세던 것을 십진수로 옮긴다 }
procedure TDecimalTotal.Carry;
begin
  FMax := Max;
  FMin := Min;
  FRest := Sum;
  FHasRest := FCount > 0;
  FHasWhole := False;
  FWhole := 0;
end;

procedure TDecimalTotal.AddRest(const AValue: TDecimal);
begin
  if not FHasRest or (AValue < FMin) then
  begin
    FMin := AValue;
  end;

  if not FHasRest or (AValue > FMax) then
  begin
    FMax := AValue;
  end;

  FHasRest := True;
  FRest := FRest + AValue;
  Inc(FCount);
end;

{ AWhole × 10^-AScale 을 보탠다. 정수로 셀 수 없으면 False }
function TDecimalTotal.AddWhole(AWhole: Int64; AScale: Integer): Boolean;
const
  CLimit = Int64(4000000000000000000);
begin
  if AScale > FScale then
  begin
    { 소수가 더 긴 수가 왔다 — 지금까지의 합을 옮기고 그 자릿수로 센다 }
    Carry;
    FScale := AScale;
  end;

  while AScale < FScale do
  begin
    if System.Abs(AWhole) > CLimit div 10 then
    begin
      Exit(False);
    end;

    AWhole := AWhole * 10;
    Inc(AScale);
  end;

  if System.Abs(FWhole) > CLimit then
  begin
    Carry;
  end;

  if not FHasWhole or (AWhole < FLow) then
  begin
    FLow := AWhole;
  end;

  if not FHasWhole or (AWhole > FHigh) then
  begin
    FHigh := AWhole;
  end;

  FHasWhole := True;
  FWhole := FWhole + AWhole;
  Inc(FCount);
  Result := True;
end;

procedure TDecimalTotal.Add(const AValue: TDecimal);
begin
  var LWhole: Int64;
  var LScale: Integer;
  if not (AValue.TryToScaled(LWhole, LScale) and AddWhole(LWhole, LScale)) then
  begin
    AddRest(AValue);
  end;
end;

function TDecimalTotal.TryAdd(const AText: string): Boolean;
begin
  { 대부분의 글(부호, 숫자, 점, 숫자 사이의 쉼표가 없는 18자리까지)은 여기서 끝난다 }
  var LLength := Length(AText);
  if (LLength > 0) and (LLength <= 20) then
  begin
    var LWhole: Int64 := 0;
    var LScale := -1;
    var LDigits := 0;
    var LFirst := if (AText[1] = '-') or (AText[1] = '+') then 2 else 1;
    var LPlain := True;
    for var I := LFirst to LLength do
    begin
      var LChar := AText[I];
      if (LChar >= '0') and (LChar <= '9') and (LDigits < 18) then
      begin
        LWhole := LWhole * 10 + (Ord(LChar) - Ord('0'));
        Inc(LDigits);
        if LScale >= 0 then
        begin
          Inc(LScale);
        end;
      end
      else
      if (LChar = '.') and (LScale < 0) then
      begin
        LScale := 0;
      end
      else
      begin
        LPlain := False;
        Break;
      end;
    end;

    if LPlain and (LDigits > 0) then
    begin
      if AText[1] = '-' then
      begin
        LWhole := -LWhole;
      end;

      if AddWhole(LWhole, if LScale > 0 then LScale else 0) then
      begin
        Exit(True);
      end;
    end;
  end;

  var LValue: TDecimal;
  Result := TryReadNumber(AText, LValue);
  if Result then
  begin
    Add(LValue);
  end;
end;

procedure TDecimalTotal.Merge(const AOther: TDecimalTotal);
const
  CLimit = Int64(4000000000000000000);
begin
  if AOther.FCount = 0 then
  begin
    Exit;
  end;

  if FCount = 0 then
  begin
    Self := AOther;
    Exit;
  end;

  if not FHasRest and not AOther.FHasRest and (FScale = AOther.FScale) and (System.Abs(FWhole) <= CLimit) and
    (System.Abs(AOther.FWhole) <= CLimit) then
  begin
    if AOther.FLow < FLow then
    begin
      FLow := AOther.FLow;
    end;

    if AOther.FHigh > FHigh then
    begin
      FHigh := AOther.FHigh;
    end;

    FWhole := FWhole + AOther.FWhole;
  end
  else
  begin
    Carry;
    FMax := TDecimal.Max(FMax, AOther.GetMax);
    FMin := TDecimal.Min(FMin, AOther.GetMin);
    FRest := FRest + AOther.GetSum;
  end;

  FCount := FCount + AOther.FCount;
end;

function TDecimalTotal.GetAverage: TDecimal;
begin
  Result := Sum / FCount;
end;

function TDecimalTotal.GetMax: TDecimal;
begin
  Result := FMax;
  if FHasWhole then
  begin
    var LHigh := ScaledDecimal(FHigh, FScale);
    if not FHasRest or (LHigh > FMax) then
    begin
      Result := LHigh;
    end;
  end;
end;

function TDecimalTotal.GetMin: TDecimal;
begin
  Result := FMin;
  if FHasWhole then
  begin
    var LLow := ScaledDecimal(FLow, FScale);
    if not FHasRest or (LLow < FMin) then
    begin
      Result := LLow;
    end;
  end;
end;

function TDecimalTotal.GetSum: TDecimal;
begin
  Result := FRest + ScaledDecimal(FWhole, FScale);
end;

procedure TRealTotal.AddToSum(const AValue: Double);
begin
  var LNext: Double := FSum + AValue;
  if System.Abs(FSum) >= System.Abs(AValue) then
  begin
    FLost := FLost + ((FSum - LNext) + AValue);
  end
  else
  begin
    FLost := FLost + ((AValue - LNext) + FSum);
  end;

  FSum := LNext;
end;

procedure TRealTotal.Add(const AValue: Double);
begin
  if (FCount = 0) or (AValue < FMin) then
  begin
    FMin := AValue;
  end;

  if (FCount = 0) or (AValue > FMax) then
  begin
    FMax := AValue;
  end;

  AddToSum(AValue);
  Inc(FCount);
end;

procedure TRealTotal.Merge(const AOther: TRealTotal);
begin
  if AOther.FCount = 0 then
  begin
    Exit;
  end;

  if (FCount = 0) or (AOther.FMin < FMin) then
  begin
    FMin := AOther.FMin;
  end;

  if (FCount = 0) or (AOther.FMax > FMax) then
  begin
    FMax := AOther.FMax;
  end;

  AddToSum(AOther.FSum);
  FLost := FLost + AOther.FLost;
  Inc(FCount, AOther.FCount);
end;

function TRealTotal.GetAverage: Double;
begin
  Result := 0;
  if FCount > 0 then
  begin
    Result := GetSum / FCount;
  end;
end;

function TRealTotal.GetSum: Double;
begin
  { 합이 무한대로 넘치면 떨어진 것의 합은 수가 아니다 }
  Result := FSum;
  if (PInt64(@FLost)^ and $7FF0000000000000) <> $7FF0000000000000 then
  begin
    Result := FSum + FLost;
  end;
end;

class function TDecimal.Min(const ALeft, ARight: TDecimal): TDecimal;
begin
  Result := if ARight < ALeft then ARight else ALeft;
end;

class function TDecimal.Max(const ALeft, ARight: TDecimal): TDecimal;
begin
  Result := if ARight > ALeft then ARight else ALeft;
end;

class function TDecimal.Min(const AValues: array of TDecimal): TDecimal;
begin
  if Length(AValues) = 0 then
  begin
    raise EArgumentException.Create(SDecimalNoValues);
  end;

  Result := AValues[0];
  for var I := 1 to High(AValues) do
  begin
    Result := Min(Result, AValues[I]);
  end;
end;

class function TDecimal.Max(const AValues: array of TDecimal): TDecimal;
begin
  if Length(AValues) = 0 then
  begin
    raise EArgumentException.Create(SDecimalNoValues);
  end;

  Result := AValues[0];
  for var I := 1 to High(AValues) do
  begin
    Result := Max(Result, AValues[I]);
  end;
end;

class function TDecimal.Sum(const AValues: array of TDecimal): TDecimal;
begin
  Result := Default(TDecimal);
  for var I := 0 to High(AValues) do
  begin
    Result := Result + AValues[I];
  end;
end;

class function TDecimal.Average(const AValues: array of TDecimal): TDecimal;
begin
  if Length(AValues) = 0 then
  begin
    raise EArgumentException.Create(SDecimalNoValues);
  end;

  Result := Sum(AValues) / TDecimal(Int64(Length(AValues)));
end;

function TDecimal.Negate: TDecimal;
begin
  Result := -Self;
end;

function TDecimal.Sign: Integer;
begin
  Result := if IsZero then 0 else (if FNegative then -1 else 1);
end;

function TDecimal.IsInteger: Boolean;
begin
  Result := FExponent >= 0;
end;

function TDecimal.CompareTo(const AOther: TDecimal): Integer;
begin
  Result := Compare(Self, AOther);
end;

function TDecimal.Equals(const AOther: TDecimal): Boolean;
begin
  Result := Self = AOther;
end;

function TDecimal.InRange(const AMin, AMax: TDecimal): Boolean;
begin
  Result := (Self >= AMin) and (Self <= AMax);
end;

function TDecimal.Clamp(const AMin, AMax: TDecimal): TDecimal;
begin
  if AMin > AMax then
  begin
    raise EArgumentException.Create(SDecimalBadRange);
  end;

  Result := Max(AMin, Min(AMax, Self));
end;

function TDecimal.Percent(const APercent: TDecimal): TDecimal;
begin
  Result := Self * APercent;
  if not Result.IsZero then
  begin
    Dec(Result.FExponent, 2);
  end;
end;

function TDecimal.AddPercent(const APercent: TDecimal): TDecimal;
begin
  Result := Self + Percent(APercent);
end;

class function TDecimal.RoundedQuotient(const AValue, AOver: TDecimal; AMode: TDecimalRounding): TDecimal;
begin
  Result := AValue div AOver;
  var LRest := (AValue - Result * AOver).Abs;
  if LRest.IsZero then
  begin
    Exit;
  end;

  { 나머지를 절반과 견준 크기에 따라 0.4, 0.5, 0.6 으로 바꿔 같은 반올림 규칙에 맡긴다 }
  var LHalf := Compare(LRest + LRest, AOver.Abs);
  var LDigit := (if LHalf < 0 then 4 else (if LHalf = 0 then 5 else 6)).ToString;
  Result := (Result + Make(LDigit, -1, AValue.FNegative <> AOver.FNegative)).Round(0, AMode);
end;

function TDecimal.RoundToMultiple(const AMultiple: TDecimal; AMode: TDecimalRounding): TDecimal;
begin
  if AMultiple.Sign <= 0 then
  begin
    raise EArgumentException.Create(SDecimalBadMultiple);
  end;

  Result := RoundedQuotient(Self, AMultiple, AMode) * AMultiple;
end;

function TDecimal.IsMultipleOf(const AMultiple: TDecimal): Boolean;
begin
  if AMultiple.Sign <= 0 then
  begin
    raise EArgumentException.Create(SDecimalBadMultiple);
  end;

  Result := (Self mod AMultiple).IsZero;
end;

function TDecimal.Fits(APrecision, ADecimals: Integer): Boolean;
begin
  Result := (GetDecimals <= ADecimals) and (IsZero or (GetIntegerDigits <= APrecision - ADecimals));
end;

procedure TDecimal.CheckFits(APrecision, ADecimals: Integer);
begin
  if not Fits(APrecision, ADecimals) then
  begin
    raise ERangeError.CreateFmt(SDecimalDoesNotFit, [ToString, APrecision, ADecimals]);
  end;
end;

procedure TDecimal.SplitVat(var ASupply, ATax: TDecimal; const ARate: TDecimal; ADecimals: Integer;
  AMode: TDecimalRounding);
begin
  if ARate.IsNegative then
  begin
    raise EArgumentException.Create(SDecimalBadRate);
  end;

  { 결과를 이 값 자신에 받아도 되게 먼저 다 셈한다 }
  var LUnit := Make('1', -ADecimals, False);
  var LSupply := RoundedQuotient(Self * TDecimal(100), (ARate + TDecimal(100)) * LUnit, AMode) * LUnit;
  var LTax := Self - LSupply;

  ASupply := LSupply;
  ATax := LTax;
end;

procedure TDecimal.SplitVat(var ASupply, ATax: TDecimal);
begin
  SplitVat(ASupply, ATax, 10);
end;

function TDecimal.Allocate(ACount: Integer; ADecimals: Integer): TArray<TDecimal>;
var
  LWeights: TArray<TDecimal>;
begin
  if ACount < 1 then
  begin
    raise EArgumentException.Create(SDecimalBadCount);
  end;

  SetLength(LWeights, ACount);
  for var I := 0 to ACount - 1 do
  begin
    LWeights[I] := 1;
  end;

  Result := Allocate(LWeights, ADecimals);
end;

function TDecimal.Allocate(const AWeights: array of TDecimal; ADecimals: Integer): TArray<TDecimal>;
begin
  if GetDecimals > ADecimals then
  begin
    ADecimals := GetDecimals;
  end;

  Result := Allocate(AWeights, Make('1', -ADecimals, False), drDown, arSpread);
end;

function TDecimal.Allocate(const AWeights: array of TDecimal; const AMultiple: TDecimal; AMode: TDecimalRounding;
  ARest: TAllocationRest): TArray<TDecimal>;
var
  LLost: TArray<TDecimal>;
begin
  var LTotal := Default(TDecimal);
  var LLargest := 0;
  for var I := 0 to High(AWeights) do
  begin
    if AWeights[I].IsNegative then
    begin
      raise EArgumentException.Create(SDecimalBadWeights);
    end;

    LTotal := LTotal + AWeights[I];
    if AWeights[I] > AWeights[LLargest] then
    begin
      LLargest := I;
    end;
  end;

  if LTotal.IsZero then
  begin
    raise EArgumentException.Create(SDecimalBadWeights);
  end;

  if not IsMultipleOf(AMultiple) then
  begin
    raise EArgumentException.CreateFmt(SDecimalNotMultiple, [ToString, AMultiple.ToString]);
  end;

  { 단위(1원, 10원, 0.01달러)를 세는 정수로 나눈다. 잃은 만큼은 분모가 모두 LTotal 이라 분자끼리 견준다. }
  var LUnits := Self div AMultiple;
  var LRest := LUnits;

  Result := nil;
  SetLength(Result, Length(AWeights));
  SetLength(LLost, Length(AWeights));
  for var I := 0 to High(AWeights) do
  begin
    var LShare := LUnits * AWeights[I];
    Result[I] := RoundedQuotient(LShare, LTotal, AMode);
    LLost[I] := LShare - Result[I] * LTotal;
    LRest := LRest - Result[I];
  end;

  case ARest of
    arFirst:
      Result[0] := Result[0] + LRest;

    arLast:
      Result[High(Result)] := Result[High(Result)] + LRest;

    arLargest:
      Result[LLargest] := Result[LLargest] + LRest;
  else
    { 모자라면 가장 많이 잃은 몫에 하나 더하고, 남으면 가장 많이 얻은 몫에서 하나 뺀다 }
    var LStep: TDecimal := LRest.Sign;
    while not LRest.IsZero do
    begin
      var LPlace := 0;
      for var I := 1 to High(LLost) do
      begin
        if (LLost[I] - LLost[LPlace]).Sign = LStep.Sign then
        begin
          LPlace := I;
        end;
      end;

      Result[LPlace] := Result[LPlace] + LStep;
      LLost[LPlace] := LLost[LPlace] - LStep * LTotal;
      LRest := LRest - LStep;
    end;
  end;

  for var I := 0 to High(Result) do
  begin
    Result[I] := Result[I] * AMultiple;
  end;
end;

function TDecimal.ToString(ADecimals: Integer): string;
begin
  Result := Round(ADecimals).ToText(ADecimals, '.');
end;

function TDecimal.Format(ADecimals: Integer; const ASettings: TFormatSettings): string;
begin
  Result := Round(ADecimals).ToText(ADecimals, ASettings.DecimalSeparator, ASettings.ThousandSeparator);
end;

function TDecimal.Format(ADecimals: Integer): string;
begin
  Result := Format(ADecimals, FormatSettings);
end;

function TDecimal.Format(const AFormat: string; const ASettings: TFormatSettings): string;
begin
  Result := FormatDecimalDigits(AFormat, FDigits, FExponent, FNegative, ASettings);
end;

function TDecimal.Format(const AFormat: string): string;
begin
  Result := Format(AFormat, FormatSettings);
end;

function TDecimal.Format: string;
begin
  Result := ToText(0, FormatSettings.DecimalSeparator, FormatSettings.ThousandSeparator);
end;

function TDecimal.TryToDouble(out AValue: Double): Boolean;
const
  { 15자리 정수도 이 10 의 거듭제곱도 Double 에 그대로 담기므로, 한 번 곱하거나 나눈 값이 가장 가까운 Double 이다 }
  CExactDigits = 15;
  CPowers: array[0..22] of Double = (1E0, 1E1, 1E2, 1E3, 1E4, 1E5, 1E6, 1E7, 1E8, 1E9, 1E10, 1E11, 1E12, 1E13, 1E14, 1E15,
    1E16, 1E17, 1E18, 1E19, 1E20, 1E21, 1E22);
begin
  AValue := 0;
  if (Length(FDigits) <= CExactDigits) and (FExponent >= -High(CPowers)) and (FExponent <= High(CPowers)) then
  begin
    var LWhole: Int64 := 0;
    for var I := 1 to Length(FDigits) do
    begin
      LWhole := LWhole * 10 + Ord(FDigits[I]) - Ord('0');
    end;

    AValue := LWhole;
    if FExponent < 0 then
    begin
      AValue := AValue / CPowers[-FExponent];
    end
    else
    begin
      AValue := AValue * CPowers[FExponent];
    end;

    if FNegative then
    begin
      AValue := -AValue;
    end;

    Exit(True);
  end;

  Result := IsZero or ((GetIntegerDigits <= 309) and
    TryStrToFloat((if FNegative then '-' else '') + FDigits + 'E' + IntToStr(FExponent), AValue,
      TFormatSettings.Invariant));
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
  if not TryToDouble(Result) then
  begin
    raise ERangeError.Create(SDecimalNotDouble);
  end;
end;

{$ENDREGION}

{$REGION 'TRoundingRule'}

const
  CRoundingNames: array[TDecimalRounding] of string = ('HalfUp', 'HalfDown', 'HalfEven', 'Up', 'Down', 'Ceiling', 'Floor');
  CNoRounding = 'None';

class function TRoundingRule.Create(const AMultiple: TDecimal; AMode: TDecimalRounding): TRoundingRule;
begin
  if AMultiple.Sign <= 0 then
  begin
    raise EArgumentException.Create(SDecimalBadMultiple);
  end;

  Result.FMode := AMode;
  Result.FMultiple := AMultiple;
end;

class function TRoundingRule.Decimals(ADecimals: Integer; AMode: TDecimalRounding): TRoundingRule;
begin
  Result := Create(TDecimal.Make('1', -ADecimals, False), AMode);
end;

class function TRoundingRule.WonDown: TRoundingRule;
begin
  Result := Create(1, drDown);
end;

class function TRoundingRule.TenWonDown: TRoundingRule;
begin
  Result := Create(10, drDown);
end;

class function TRoundingRule.TryParse(const AText: string; out ARule: TRoundingRule): Boolean;
begin
  ARule := Default(TRoundingRule);

  var LText := System.SysUtils.Trim(AText);
  if SameText(LText, CNoRounding) then
  begin
    Exit(True);
  end;

  Result := False;
  var LSpace := Pos(' ', LText);
  var LMultiple: TDecimal;
  if (LSpace = 0) or not TDecimal.TryParse(Copy(LText, 1, LSpace - 1), LMultiple) or (LMultiple.Sign <= 0) then
  begin
    Exit;
  end;

  var LName := System.SysUtils.Trim(Copy(LText, LSpace + 1, MaxInt));
  for var LMode := Low(TDecimalRounding) to High(TDecimalRounding) do
  begin
    if SameText(LName, CRoundingNames[LMode]) then
    begin
      ARule := Create(LMultiple, LMode);

      Exit(True);
    end;
  end;
end;

class function TRoundingRule.Parse(const AText: string): TRoundingRule;
begin
  if not TryParse(AText, Result) then
  begin
    raise EConvertError.CreateFmt(SDecimalNotRule, [AText]);
  end;
end;

function TRoundingRule.Apply(const AValue: TDecimal): TDecimal;
begin
  Result := if FMultiple.IsZero then AValue else AValue.RoundToMultiple(FMultiple, FMode);
end;

function TRoundingRule.Accepts(const AValue: TDecimal): Boolean;
begin
  Result := FMultiple.IsZero or AValue.IsMultipleOf(FMultiple);
end;

function TRoundingRule.ToString: string;
begin
  Result := if FMultiple.IsZero then CNoRounding else FMultiple.ToString + ' ' + CRoundingNames[FMode];
end;

function TDecimalRuleHelper.Round(const ARule: TRoundingRule): TDecimal;
begin
  Result := ARule.Apply(Self);
end;

function TDecimalRuleHelper.Allocate(const AWeights: array of TDecimal; const ARule: TRoundingRule;
  ARest: TAllocationRest): TArray<TDecimal>;
begin
  Result := Allocate(AWeights, ARule.FMultiple, ARule.FMode, ARest);
end;

{$ENDREGION}

{$REGION '다른 타입에서'}

function TDecimalStringHelper.ToDecimal: TDecimal;
begin
  Result := TDecimal.Parse(Self, FormatSettings);
end;

function TDecimalStringHelper.ToDecimal(const ASettings: TFormatSettings): TDecimal;
begin
  Result := TDecimal.Parse(Self, ASettings);
end;

function TDecimalStringHelper.ToDecimal(const ADefault: TDecimal): TDecimal;
begin
  if not TDecimal.TryParse(Self, Result, FormatSettings) then
  begin
    Result := ADefault;
  end;
end;

function TDecimalStringHelper.TryToDecimal(out AValue: TDecimal): Boolean;
begin
  Result := TDecimal.TryParse(Self, AValue, FormatSettings);
end;

function TDecimalDoubleHelper.ToDecimal: TDecimal;
begin
  Result := TDecimal.FromDouble(Self);
end;

function TDecimalCurrencyHelper.ToDecimal: TDecimal;
begin
  Result := Self;
end;

function TDecimalInt64Helper.ToDecimal: TDecimal;
begin
  Result := Self;
end;

function TDecimalIntegerHelper.ToDecimal: TDecimal;
begin
  Result := Self;
end;

function TDecimalCardinalHelper.ToDecimal: TDecimal;
begin
  Result := Int64(Self);
end;

function TDecimalSmallIntHelper.ToDecimal: TDecimal;
begin
  Result := Int64(Self);
end;

function TDecimalWordHelper.ToDecimal: TDecimal;
begin
  Result := Int64(Self);
end;

function TDecimalShortIntHelper.ToDecimal: TDecimal;
begin
  Result := Int64(Self);
end;

function TDecimalByteHelper.ToDecimal: TDecimal;
begin
  Result := Int64(Self);
end;

function TDecimalNativeIntHelper.ToDecimal: TDecimal;
begin
  Result := Int64(Self);
end;

function TDecimalUInt64Helper.ToDecimal: TDecimal;
begin
  Result := Self;
end;

function TDecimalSingleHelper.ToDecimal: TDecimal;
begin
  Result := TDecimal.FromDouble(Self, 7);
end;

{$ENDREGION}

end.
