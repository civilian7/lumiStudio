/// <summary>
///   Exact decimal number <see cref="TDecimal"/>.
/// </summary>
/// <remarks>
///   <c>Double</c> cannot hold 0.1 exactly and mangles integers over 15 digits, and <c>Currency</c> stops at the fourth
///   decimal place. This type keeps and computes numbers as decimals, so adding <c>0.1</c> ten times gives exactly 1.
///   <para>Warning: it holds digits as text and computes one digit at a time. It is ample for typed values, money and
///   formulas, but for computations that run millions of times <c>Int64</c> or <c>Double</c> are right.</para>
/// </remarks>
unit System.Decimals;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Defaults;
{$ENDREGION}

type
  /// <summary>Where to put the leftover (or missing) rounding unit when the sum of the shares differs from the value.</summary>
  TAllocationRest = (
    /// <summary>One unit at a time, starting with the share that lost most to rounding. On a tie the earlier one.</summary>
    arSpread,
    /// <summary>All to the first share.</summary>
    arFirst,
    /// <summary>All to the last share.</summary>
    arLast,
    /// <summary>All to the share with the largest weight. On a tie the earlier one.</summary>
    arLargest
  );

  /// <summary>One decimal number. Integers, <c>Currency</c> and <c>Double</c> can be assigned directly.</summary>
  /// <remarks>
  ///   <para>Digits. Addition, subtraction and multiplication are exact. Only when the result has more than 200
  ///   significant digits is it rounded to 200 (half up, not an exception). <see cref="Power"/> does the same. When
  ///   both numbers have at most 100 significant digits the product is always exact.</para>
  ///   <para>Division. Computes up to 40 significant digits and rounds half up below that. If the dividend or
  ///   divisor is longer than 40 digits, it computes to that many digits. A quotient that terminates within them is
  ///   exact. Integer division <c>div</c> and remainder <c>mod</c> are always exact.</para>
  ///   <para>Size. An integer part over 5000 digits raises <c>EOverflow</c>. A number so small that its first
  ///   digit is more than 5000 places below the decimal point becomes 0.</para>
  ///   <para>Equality. Only the value is held. <c>1.0</c> and <c>1.00</c> are the same value with the same hash.
  ///   How many zeros to show is decided when converting to text. When using it as a dictionary key, pass
  ///   <see cref="EqualityComparer"/>.</para>
  ///   <para>Conversion. Integers and <c>Currency</c> convert as they are, and <c>Double</c> converts implicitly
  ///   to the value you see (15 significant digits): <c>D := 0.1</c> is exactly 0.1. Going out to other types is
  ///   written explicitly, like <see cref="ToCurrency"/>. If it does not fit (a fraction when read as an integer, or
  ///   out of range), an exception is raised rather than truncating.</para>
  ///   <para>Warning: a real literal in source also goes through <c>Double</c>. Write values over 15 significant digits
  ///   as text: <c>TDecimal.Parse('1234567890.123456789')</c>. A <c>Single</c> variable is accurate to only about 7
  ///   digits, so 0.1 becomes 0.100000001490116. <c>ToDecimal</c> reads with that number of digits.</para>
  ///   <para>Rounding direction. It matters for amounts that go negative, such as refunds, so it is listed per
  ///   mode (<c>TDecimalRounding</c>).</para>
  ///   <code>
  ///                2.4   2.5   2.6  -2.4  -2.5  -2.6
  ///   drHalfUp      2     3     3    -2    -3    -3    round half up; an exact half goes away from 0
  ///   drHalfDown    2     2     3    -2    -2    -3    an exact half goes toward 0
  ///   drHalfEven    2     2     3    -2    -2    -3    an exact half goes to the even side (banker's)
  ///   drUp          3     3     3    -3    -3    -3    round up, away from 0
  ///   drDown        2     2     2    -2    -2    -2    truncate, toward 0
  ///   drCeiling     3     3     3    -2    -2    -2    always toward the larger side
  ///   drFloor       2     2     2    -3    -3    -3    always toward the smaller side
  ///   </code>
  ///   <para>Warning: an uninitialized value is also 0. Nothing means an empty value.</para>
  /// </remarks>
  TDecimal = record
  private
    { Value = ±FDigits × 10^FExponent. Leading and trailing zeros are stripped and 0 is the empty string, so zero-filled
      memory is also 0 and equal values always have the same form. }
    FDigits: string;
    FExponent: Integer;
    FNegative: Boolean;

    { The quotient of AValue by AOver as an integer. Rounding through division would round once more at 40 digits, so it
  is decided with the remainder. }
    class function RoundedQuotient(const AValue, AOver: TDecimal; AMode: TDecimalRounding): TDecimal; static;
    class function Make(const ADigits: string; AExponent: Integer; ANegative: Boolean): TDecimal; static;
    class function TryParsePlain(const AText: string; out AValue: TDecimal): Boolean; static;
    class function WholeQuotient(const ALeft, ARight: TDecimal): TDecimal; static;
    { True if value = AWhole × 10^-AScale }
    function  TryToScaled(out AWhole: Int64; out AScale: Integer): Boolean;
    function  GetDecimals: Integer;
    function  GetIntegerDigits: Integer;
    function  GetIsNegative: Boolean;
    function  GetIsZero: Boolean;
    function  GetSignificantDigits: Integer;
    { Drops the last ADrop digits and rounds. }
    function  DropDigits(ADrop: Integer; AMode: TDecimalRounding): TDecimal;
  public
    class operator Implicit(const AValue: Int64): TDecimal;
    class operator Implicit(const AValue: Integer): TDecimal;
    class operator Implicit(const AValue: UInt64): TDecimal;
    class operator Implicit(const AValue: Currency): TDecimal;
    /// <summary>Reads the value you see (15 significant digits): <c>D := 0.1</c> is exactly 0.1. Same as <see cref="FromDouble"/>.</summary>
    /// <exception cref="EConvertError">Infinity or NaN.</exception>
    class operator Implicit(const AValue: Double): TDecimal;

    class operator Add(const ALeft, ARight: TDecimal): TDecimal;
    class operator Subtract(const ALeft, ARight: TDecimal): TDecimal;
    class operator Multiply(const ALeft, ARight: TDecimal): TDecimal;
    /// <summary>Division. See the description of <see cref="TDecimal"/> for the number of digits.</summary>
    /// <exception cref="EZeroDivide">Division by 0.</exception>
    class operator Divide(const ALeft, ARight: TDecimal): TDecimal;
    /// <summary>Integer part of the quotient (truncated toward 0): <c>-7 div 2</c> is -3. Works with decimals too.</summary>
    /// <exception cref="EZeroDivide">Division by 0.</exception>
    /// <exception cref="EOverflow">The quotient exceeds 200 digits.</exception>
    class operator IntDivide(const ALeft, ARight: TDecimal): TDecimal;
    /// <summary>Remainder of integer division. The sign follows the dividend: <c>-7 mod 2</c> is -1, <c>5.5 mod 2</c> is 1.5.</summary>
    /// <exception cref="EZeroDivide">Division by 0.</exception>
    /// <exception cref="EOverflow">The quotient exceeds 200 digits.</exception>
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
    /// <summary>Reads locale-independent text (<c>-1234.5</c>, <c>1.5E3</c>). No group separators or spaces accepted.</summary>
    /// <exception cref="EConvertError">Not a number, or over 5000 digits.</exception>
    class function Parse(const AText: string): TDecimal; overload; static;
    /// <summary>Same as <see cref="Parse"/>, but returns False instead of raising.</summary>
    class function TryParse(const AText: string; out AValue: TDecimal): Boolean; overload; static;
    /// <summary>Reads human text (<c>1,234.50</c>) with the decimal and thousands separators of <paramref name="ASettings"/>.</summary>
    /// <remarks>
    ///   Leading and trailing spaces are trimmed. Separators are optional, but if present they must be every three
    ///   digits.
    ///   <para>Warning: <c>1,5</c> is not read as 15, since the text may come from a place where the decimal separator
    ///   is a comma. It is treated as not a number.</para>
    /// </remarks>
    /// <exception cref="EConvertError">Not a number.</exception>
    class function Parse(const AText: string; const ASettings: TFormatSettings): TDecimal; overload; static;
    /// <summary>Reads locale text. False instead of raising if it is not a number.</summary>
    class function TryParse(const AText: string; out AValue: TDecimal; const ASettings: TFormatSettings): Boolean; overload; static;
    /// <summary>Reads a <c>Double</c> as the value you see.</summary>
    /// <param name="AValue">Number to read.</param>
    /// <param name="ADigits">Significant digits. At the default 15, <c>0.1 + 0.2</c> is 0.3; at 17 it is 0.30000000000000004.</param>
    /// <exception cref="EConvertError">Infinity or NaN.</exception>
    class function FromDouble(const AValue: Double; ADigits: Integer = 15): TDecimal; static;
    /// <summary>Negative if <paramref name="ALeft"/> is smaller, 0 if equal, positive if larger.</summary>
    class function Compare(const ALeft, ARight: TDecimal): Integer; static;
    class function Min(const ALeft, ARight: TDecimal): TDecimal; overload; static;
    class function Max(const ALeft, ARight: TDecimal): TDecimal; overload; static;
    /// <exception cref="EArgumentException">It is empty.</exception>
    class function Min(const AValues: array of TDecimal): TDecimal; overload; static;
    /// <exception cref="EArgumentException">It is empty.</exception>
    class function Max(const AValues: array of TDecimal): TDecimal; overload; static;
    /// <summary>Sum. 0 if empty.</summary>
    class function Sum(const AValues: array of TDecimal): TDecimal; static;
    /// <summary>Average. The number of digits is as for division (40 significant digits).</summary>
    /// <exception cref="EArgumentException">It is empty.</exception>
    class function Average(const AValues: array of TDecimal): TDecimal; static;
    /// <summary>Value comparer. Used like <c>TDictionary&lt;TDecimal, string&gt;.Create(TDecimal.EqualityComparer)</c>.</summary>
    /// <remarks>Warning: without it the default comparer compares memory and sees equal values as different keys.</remarks>
    class function EqualityComparer: IEqualityComparer<TDecimal>; static;

    function Abs: TDecimal;
    /// <summary>The value with the sign flipped.</summary>
    function Negate: TDecimal;
    /// <summary>-1 if negative, 0 if 0, 1 if positive.</summary>
    function Sign: Integer;
    /// <summary>Whether it has no fraction.</summary>
    function IsInteger: Boolean;
    /// <summary><see cref="Compare"/>(Self, AOther).</summary>
    function CompareTo(const AOther: TDecimal): Integer;
    function Equals(const AOther: TDecimal): Boolean;
    /// <summary>Whether it is between <paramref name="AMin"/> and <paramref name="AMax"/>, inclusive.</summary>
    function InRange(const AMin, AMax: TDecimal): Boolean;
    /// <summary>The nearest bound if out of range.</summary>
    /// <exception cref="EArgumentException"><paramref name="AMin"/> is greater than <paramref name="AMax"/>.</exception>
    function Clamp(const AMin, AMax: TDecimal): TDecimal;

    /// <summary><paramref name="APercent"/> percent of the value. <c>Price.Percent(10)</c> is 10% of it. No rounding.</summary>
    function Percent(const APercent: TDecimal): TDecimal;
    /// <summary>The value plus <paramref name="APercent"/> percent. Negative reduces it: <c>Price.AddPercent(-15).Round</c>.</summary>
    function AddPercent(const APercent: TDecimal): TDecimal;
    /// <summary>Rounds to a multiple of <paramref name="AMultiple"/>. <c>Total.RoundToMultiple(10, drDown)</c> drops under 10 won.</summary>
    /// <param name="AMultiple">A number greater than 0. It need not be a power of 10, such as 0.05 or 500.</param>
    /// <param name="AMode">Rounding mode. Default is half up.</param>
    /// <exception cref="EArgumentException"><paramref name="AMultiple"/> is 0 or less.</exception>
    function RoundToMultiple(const AMultiple: TDecimal; AMode: TDecimalRounding = drHalfUp): TDecimal;
    /// <summary>Splits a total including VAT into supply amount and tax. The two always add up to this value.</summary>
    /// <remarks>The supply amount is computed and rounded, and the rest is the tax: 10,000 won is 9,091 won and 909 won.</remarks>
    /// <param name="ASupply">Supply amount.</param>
    /// <param name="ATax">Tax amount.</param>
    /// <param name="ARate">Tax rate (percent). 0 or more.</param>
    /// <param name="ADecimals">Decimal places of the supply amount. 0 for won.</param>
    /// <param name="AMode">Rounding mode of the supply amount.</param>
    /// <exception cref="EArgumentException">The tax rate is negative.</exception>
    procedure SplitVat(var ASupply, ATax: TDecimal; const ARate: TDecimal; ADecimals: Integer = 0;
      AMode: TDecimalRounding = drHalfUp); overload;
    /// <summary>Splits at a 10% tax rate.</summary>
    procedure SplitVat(var ASupply, ATax: TDecimal); overload;
    /// <summary>Splits equally. The sum is always this value: 100 split in three is 34, 33, 33.</summary>
    /// <param name="ACount">Number of shares. 1 or more.</param>
    /// <param name="ADecimals">Decimal places of a share. If this value has more decimals, that many are used.</param>
    function Allocate(ACount: Integer; ADecimals: Integer = 0): TArray<TDecimal>; overload;
    /// <summary>Splits by ratio. The sum is always this value.</summary>
    /// <remarks>Leftover units are added one at a time starting with the share that lost most to truncation. On a tie
    /// the earlier one comes first.</remarks>
    /// <param name="AWeights">Ratios. None may be negative and the sum must be greater than 0. The sum need not be 1
    /// or 100.</param>
    /// <param name="ADecimals">Decimal places of a share. If this value has more decimals, that many are used.</param>
    /// <exception cref="EArgumentException">No ratios, a negative one, or a sum of 0.</exception>
    function Allocate(const AWeights: array of TDecimal; ADecimals: Integer = 0): TArray<TDecimal>; overload;
    /// <summary>Splits by ratio, rounding each share to a multiple of <paramref name="AMultiple"/>. The sum is this value.</summary>
    /// <remarks>A sum of items rounded one by one tends to differ from the original value. The difference is put on the
    ///   share chosen by <paramref name="ARest"/>.</remarks>
    /// <exception cref="EArgumentException">This value is not a multiple of <paramref name="AMultiple"/> (the shares
    ///   cannot all be multiples and sum to this value), or the ratios are wrong.</exception>
    function Allocate(const AWeights: array of TDecimal; const AMultiple: TDecimal; AMode: TDecimalRounding;
      ARest: TAllocationRest = arSpread): TArray<TDecimal>; overload;

    /// <summary>
    ///   Whether it fits a DB <c>NUMERIC(APrecision, ADecimals)</c> as is: <paramref name="APrecision"/> digits in all,
    ///   of which <paramref name="ADecimals"/> are decimals. If False, saving would round it or overflow.
    /// </summary>
    function Fits(APrecision, ADecimals: Integer): Boolean;
    /// <summary>Raises an exception unless <see cref="Fits"/>.</summary>
    /// <exception cref="ERangeError">It does not fit.</exception>
    procedure CheckFits(APrecision, ADecimals: Integer);
    /// <summary>Whether it is divisible by <paramref name="AMultiple"/>. <c>Paid.IsMultipleOf(10)</c></summary>
    /// <exception cref="EArgumentException"><paramref name="AMultiple"/> is 0 or less.</exception>
    function IsMultipleOf(const AMultiple: TDecimal): Boolean;
    /// <summary>Integer part (truncated toward 0).</summary>
    function Truncate: TDecimal;
    /// <summary>The smallest integer not less than this value: -1.5 gives -1.</summary>
    function Ceil: TDecimal;
    /// <summary>The largest integer not greater than this value: -1.5 gives -2.</summary>
    function Floor: TDecimal;
    /// <summary>Integer power. A negative exponent raises to the power and then divides 1 by it. 0 to the 0 is 1.</summary>
    /// <exception cref="EZeroDivide">0 raised to a negative power.</exception>
    /// <exception cref="EOverflow">The integer part exceeds 5000 digits.</exception>
    function Power(AExponent: Integer): TDecimal;
    /// <summary>Rounds to <paramref name="ADecimals"/> decimal places. Negative means integer places (-3 = thousands).</summary>
    /// <param name="ADecimals">Number of decimal places to keep.</param>
    /// <param name="AMode">Rounding mode. Default is half up (0.5 goes away from 0).</param>
    function Round(ADecimals: Integer = 0; AMode: TDecimalRounding = drHalfUp): TDecimal; overload;
    /// <summary>Rounds to <paramref name="ACount"/> significant digits.</summary>
    function RoundSignificant(ACount: Integer; AMode: TDecimalRounding = drHalfUp): TDecimal;

    /// <summary>Locale-independent text: the decimal separator is <c>.</c>, with no group separators or exponent. Reading
    ///   it with <see cref="Parse"/> gives the same value.</summary>
    function ToString: string; overload;
    /// <summary>Locale-independent text with <paramref name="ADecimals"/> decimals (half up, zero padded): <c>1.5</c> is <c>1.50</c>.</summary>
    function ToString(ADecimals: Integer): string; overload;
    /// <summary>Text for people: thousands separators and <paramref name="ADecimals"/> decimal places. <c>1,234.50</c></summary>
    function Format(ADecimals: Integer): string; overload;
    /// <summary>Neither trims nor pads decimal places. <c>1,234.5</c></summary>
    function Format: string; overload;
    /// <summary>Uses the decimal and group separators of <paramref name="ASettings"/>.</summary>
    function Format(ADecimals: Integer; const ASettings: TFormatSettings): string; overload;
    /// <summary>Formats with a <c>FormatFloat</c> format but keeps all digits: <c>#,##0.00;(#,##0.00);-</c>.</summary>
    /// <remarks>
    ///   The semicolon-separated sections are positive, negative and 0; an empty one uses the first section. The section
    ///   is chosen by the value before rounding.
    ///   <para>Rounding is half up. Without a negative section, a negative number that rounds to 0 has no sign: -0.004
    ///   is <c>0.00</c>.</para>
    ///   <para>An empty format writes all digits without an exponent.</para>
    /// </remarks>
    function Format(const AFormat: string): string; overload;
    /// <summary>Uses the decimal and group separators of <paramref name="ASettings"/>.</summary>
    function Format(const AFormat: string; const ASettings: TFormatSettings): string; overload;
    /// <summary>Display text.</summary>
    /// <param name="AMinDecimals">Shows at least this many decimals (zero padded). The value's digits are not cut.</param>
    /// <param name="APoint">Decimal separator.</param>
    /// <param name="AGroup">Thousands separator. None is inserted if <c>#0</c>.</param>
    function ToText(AMinDecimals: Integer; APoint: Char; AGroup: Char = #0): string;

    /// <exception cref="ERangeError">It has a fraction or is out of range.</exception>
    function ToInt64: Int64;
    /// <exception cref="ERangeError">The fraction goes beyond the fourth place or it is out of range.</exception>
    function ToCurrency: Currency;
    /// <summary>The nearest <c>Double</c>. A decimal fraction is usually an approximation.</summary>
    /// <exception cref="ERangeError">Beyond the range of <c>Double</c>.</exception>
    function ToDouble: Double;
    /// <summary>False if it has a fraction or is beyond the range of <c>Int64</c>.</summary>
    function TryToInt64(out AValue: Int64): Boolean;
    /// <summary>False if the fraction goes beyond the fourth place or it is beyond the range of <c>Currency</c>.</summary>
    function TryToCurrency(out AValue: Currency): Boolean;
    /// <summary>False if beyond the range of <c>Double</c>.</summary>
    function TryToDouble(out AValue: Double): Boolean;
    /// <summary>Equal values have the same hash.</summary>
    function GetHashCode: Integer;

    /// <summary>Number of decimal places. 1.50 is 1.5, so 1.</summary>
    property Decimals: Integer read GetDecimals;
    /// <summary>Number of digits in the integer part. 0.05 gives 0.</summary>
    property IntegerDigits: Integer read GetIntegerDigits;
    property IsNegative: Boolean read GetIsNegative;
    property IsZero: Boolean read GetIsZero;
    /// <summary>Number of significant digits. 0 gives 0, 1200 gives 2.</summary>
    property SignificantDigits: Integer read GetSignificantDigits;
  end;

  /// <summary>
  ///   One rounding rule: to which unit (<see cref="Multiple"/>) and in which direction (<see cref="Mode"/>).
  /// </summary>
  /// <remarks>
  ///   Give a business rule a name in one place and use only the name where computing. It can be converted to text and
  ///   kept in settings or in a DB rule table.
  ///   <code>
  ///   var TaxRule := TRoundingRule.TenWonDown;             // drop under 10 won
  ///   Tax := (Base * Rate).Round(TaxRule);
  ///   Settings.Values['tax'] := TaxRule.ToString;          // '10 Down'
  ///   TaxRule := TRoundingRule.Parse(Settings.Values['tax']);
  ///   </code>
  ///   <para>An unfilled rule (<c>Default(TRoundingRule)</c>) changes nothing and its text is <c>None</c>.</para>
  /// </remarks>
  TRoundingRule = record
  private
    FMode: TDecimalRounding;
    FMultiple: TDecimal;
  public
    /// <param name="AMultiple">Unit. A number greater than 0, such as 0.01, 1, 10, 1000.</param>
    /// <param name="AMode">Mode. The direction for negative numbers is in the table of <see cref="TDecimal"/>.</param>
    /// <exception cref="EArgumentException">The unit is 0 or less.</exception>
    class function Create(const AMultiple: TDecimal; AMode: TDecimalRounding = drHalfUp): TRoundingRule; static;
    /// <summary>To <paramref name="ADecimals"/> decimal places. Negative means units of 10, 100.</summary>
    class function Decimals(ADecimals: Integer; AMode: TDecimalRounding = drHalfUp): TRoundingRule; static;
    /// <summary>Drops under 1 won. Negative numbers are also truncated toward 0.</summary>
    class function WonDown: TRoundingRule; static;
    /// <summary>Drops under 10 won. Negative numbers are also truncated toward 0.</summary>
    class function TenWonDown: TRoundingRule; static;

    /// <summary>Reads text such as <c>10 Down</c>. Modes are <c>HalfUp</c>, <c>HalfDown</c>, <c>HalfEven</c>, <c>Up</c>,
    ///   <c>Down</c>, <c>Ceiling</c>, <c>Floor</c>.</summary>
    /// <exception cref="EConvertError">Not a rule. Empty text is not a rule either.</exception>
    class function Parse(const AText: string): TRoundingRule; static;
    class function TryParse(const AText: string; out ARule: TRoundingRule): Boolean; static;

    /// <summary>The value adjusted by the rule.</summary>
    function Apply(const AValue: TDecimal): TDecimal;
    /// <summary>Whether the value already conforms to the rule (<see cref="Apply"/> would not change it).</summary>
    function Accepts(const AValue: TDecimal): Boolean;
    /// <summary>Locale-independent text: <c>10 Down</c>, <c>0.01 HalfUp</c>.</summary>
    function ToString: string;

    property Mode: TDecimalRounding read FMode;
    property Multiple: TDecimal read FMultiple;
  end;

  /// <summary>Methods of <see cref="TDecimal"/> that take a rounding rule.</summary>
  TDecimalRuleHelper = record helper for TDecimal
    /// <summary>Same as <c>ARule.Apply(Self)</c>.</summary>
    function Round(const ARule: TRoundingRule): TDecimal; overload;
    /// <summary>Splits by ratio and applies the rule to each share. The sum is always this value.</summary>
    /// <exception cref="EArgumentException">This value is not divisible by the rule's unit, the ratios are wrong, or
    ///   the rule is unfilled.</exception>
    function Allocate(const AWeights: array of TDecimal; const ARule: TRoundingRule;
      ARest: TAllocationRest = arSpread): TArray<TDecimal>; overload;
  end;

  { From other types to TDecimal. Inherits the SysUtils helpers, so 'abc'.Trim and I.ToString still work where this
    unit is used. }

  /// <summary>From text to <see cref="TDecimal"/>.</summary>
  TDecimalStringHelper = type helper(TStringHelper) for string
    /// <summary>Reads with this PC's locale: <c>'1,234.50'.ToDecimal</c>. Same rules as <c>TDecimal.Parse</c>.</summary>
    /// <exception cref="EConvertError">Not a number.</exception>
    function ToDecimal: TDecimal; overload;
    function ToDecimal(const ASettings: TFormatSettings): TDecimal; overload;
    /// <summary><paramref name="ADefault"/> if it is not a number.</summary>
    function ToDecimal(const ADefault: TDecimal): TDecimal; overload;
    function TryToDecimal(out AValue: TDecimal): Boolean;
  end;

  TDecimalDoubleHelper = type helper(TDoubleHelper) for Double
    /// <summary>Reads the value you see: 0.1 is exactly 0.1, and <c>0.1 + 0.2</c> is 0.3 (<c>TDecimal.FromDouble</c>).</summary>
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
    /// <summary>Reads with 7 significant digits. 0.1 is exactly 0.1.</summary>
    function ToDecimal: TDecimal;
  end;

  /// <summary>Adds numbers one at a time and computes sum, average, minimum and maximum to the last digit.</summary>
  /// <remarks>
  ///   Numbers within 18 digits are added as integers, so it is much faster than adding ten thousand rows of amounts
  ///   with <c>+</c>.
  ///   <para>Warning: it is a record, so clear it first with <c>Default(TDecimalTotal)</c>.</para>
  /// </remarks>
  TDecimalTotal = record
  strict private
    FCount: Integer;
    { Numbers within 18 digits are counted as integers × 10^-FScale: sum, minimum, maximum }
    FWhole: Int64;
    FLow: Int64;
    FHigh: Int64;
    FScale: Integer;
    FHasWhole: Boolean;
    { Numbers that cannot be counted that way, and those moved because the digit count changed or the sum grew }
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
    /// <summary>Adds text that holds a number. False, adding nothing, if <see cref="TryReadNumber"/> cannot read it.</summary>
    /// <param name="AText">Text that holds a number.</param>
    function  TryAdd(const AText: string): Boolean;
    /// <summary>Merges one counted separately. Same as adding them one by one.</summary>
    procedure Merge(const AOther: TDecimalTotal);
    /// <summary>Average. The number of digits is as for <see cref="TDecimal"/> division.</summary>
    /// <exception cref="EZeroDivide">No numbers were added.</exception>
    property Average: TDecimal read GetAverage;
    property Count: Integer read FCount;
    property Max: TDecimal read GetMax;
    property Min: TDecimal read GetMin;
    property Sum: TDecimal read GetSum;
  end;

  /// <summary>Adds real numbers one at a time and computes sum, average, minimum and maximum.</summary>
  /// <remarks>
  ///   The trailing bits lost in addition are collected separately and returned (Neumaier), so error does not build up
  ///   even over many additions: adding 0.1 ten times gives 1.
  ///   <para>Warning: it is a record, so clear it first with <c>Default(TRealTotal)</c>.</para>
  /// </remarks>
  TRealTotal = record
  strict private
    FCount: Integer;
    FSum: Double;
    { Sum of what did not fit in FSum and fell off }
    FLost: Double;
    FMax: Double;
    FMin: Double;
    procedure AddToSum(const AValue: Double);
    function  GetAverage: Double;
    function  GetSum: Double;
  public
    procedure Add(const AValue: Double);
    /// <summary>Merges one counted separately.</summary>
    procedure Merge(const AOther: TRealTotal);
    /// <summary>Average. 0 if no numbers were added.</summary>
    property Average: Double read GetAverage;
    property Count: Integer read FCount;
    property Max: Double read FMax;
    property Min: Double read FMin;
    property Sum: Double read GetSum;
  end;

{ ---- Reading text that holds a number ---- }

/// <summary>Reads text holding a number, whether written by an app (<c>1234.5</c>) or a person (<c>1,234.5</c>).</summary>
/// <remarks>
///   <para>Tried in order: text without separators (decimal point is a dot), this PC's locale, text split by commas with
///   a dot as decimal point. Separators must be every three digits. <c>1,5</c> is not 15 but unreadable text
///   (1.5 in a locale whose decimal separator is a comma).</para>
///   <para>Use this function rather than removing commas and reading with <c>TryStrToFloat</c>.</para>
/// </remarks>
function TryReadNumber(const AText: string; out AValue: TDecimal): Boolean; overload;
function TryReadNumber(const AText: string; out AValue: Double): Boolean; overload;

implementation

{$REGION 'uses'}
uses
  System.Internal.FloatText;
{$ENDREGION}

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
begin
  AValue := 0;
  if IsZero then
  begin
    Exit(True);
  end;

  Result := (GetIntegerDigits <= 309) and TextToDouble(PChar(FDigits), Length(FDigits), '.', FExponent, AValue) and
    not AValue.IsInfinity;
  if not Result then
  begin
    AValue := 0;
  end
  else
  if FNegative then
  begin
    AValue := -AValue;
  end;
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
