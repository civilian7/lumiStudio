/// <summary>
///   <see cref="TMathExpression"/>, which computes formulas written by people.
/// </summary>
/// <remarks>
///   Computation is decimal (<see cref="TDecimal"/>), so <c>0.1 + 0.2</c> is exactly 0.3. Only functions that do not
///   terminate in decimals, such as <c>SQRT</c> and <c>SIN</c>, go through <c>Double</c> and come back with 15
///   significant digits.
/// </remarks>
unit System.MathExpression;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Decimals;
{$ENDREGION}

const
  /// <summary>Expression length limit (characters).</summary>
  MathMaxLength = 4096;
  /// <summary>Limit of the nesting depth of parentheses, functions, signs, <c>not</c> and <c>^</c>.</summary>
  MathMaxNesting = 100;
  /// <summary>Given as the maximum argument count of <see cref="TMathFunctions.Add"/>, any number is accepted.</summary>
  MathAnyCount = -1;

type
  /// <summary>Kind of what went wrong.</summary>
  TMathErrorKind = (
    /// <summary>Error raised by a user function or callback.</summary>
    mkOther,
    /// <summary>Text that does not fit the grammar.</summary>
    mkSyntax,
    /// <summary>The form of a number is wrong or the meaning of a comma cannot be decided.</summary>
    mkNumber,
    /// <summary>Nonexistent function.</summary>
    mkFunction,
    /// <summary>Number of arguments.</summary>
    mkArguments,
    /// <summary>Variable without a value.</summary>
    mkNoValue,
    mkZeroDivide,
    /// <summary>Value too large.</summary>
    mkTooBig,
    /// <summary>A value the function cannot take: <c>SQRT(-1)</c>.</summary>
    mkDomain,
    /// <summary>Expression exceeding the length or depth limit.</summary>
    mkLimit);

  /// <summary>Formula error. <c>Message</c> says what is wrong at which character.</summary>
  EMathExpression = class(Exception)
  private
    FKind: TMathErrorKind;
    FPosition: Integer;
    FReason: string;
  public
    constructor CreateAt(AKind: TMathErrorKind; APosition: Integer; const AReason: string);
    property Kind: TMathErrorKind read FKind;
    /// <summary>Wrong position (first character is 1). 0 means no position.</summary>
    property Position: Integer read FPosition;
    /// <summary>Text without the position.</summary>
    property Reason: string read FReason;
  end;

  /// <summary>Error returned by <see cref="TMathExpression.TryEvaluate"/>.</summary>
  TMathError = record
    Kind: TMathErrorKind;
    /// <summary>Wrong position (first character is 1).</summary>
    Position: Integer;
    /// <summary>Text including the position.</summary>
    Text: string;
  end;

  TMathOption = (
    /// <summary>Treats <c>1200 + 10%</c> mathematically as 1200.1. Without it, like a calculator, 1320.</summary>
    moPlainPercent);
  TMathOptions = set of TMathOption;

  TMathFunction = reference to function(const AArguments: TArray<TDecimal>): TDecimal;
  /// <summary>Callback asking for a variable's value. False if there is no value.</summary>
  /// <param name="AName">The name as first written in the expression.</param>
  TMathVariableQuery = reference to function(const AName: string; out AValue: TDecimal): Boolean;

  TMathStepKind = (
    /// <summary>Value of a variable. Once when first used and once each time the value changed.</summary>
    skVariable,
    skOperator,
    skFunction,
    /// <summary>Rounding: <c>ROUND</c>, <c>ROUNDUP</c>, <c>ROUNDDOWN</c>, <c>TRUNC</c>, <c>CEIL</c>, <c>FLOOR</c>, <c>MROUND</c> and the like.</summary>
    skRounding,
    /// <summary>Condition of <c>IF</c>. If the value is not 0, the true side was computed.</summary>
    skChoice);

  /// <summary>One step of a computation. <see cref="TMathExpression.Explain"/> returns them in the order computed.</summary>
  TMathStep = record
  private
    function  Describe(APoint, AGroup, ASeparator: Char): string;
    function  GetDifference: TDecimal;
  public
    Kind: TMathStepKind;
    /// <summary>Name of the variable or function, or the operator. Adding or subtracting a ratio of the left value is <c>+%</c> and <c>-%</c>.</summary>
    Name: string;
    /// <summary>Same position as that of errors: the first character of the operator or name (from 1).</summary>
    Position: Integer;
    /// <summary>The part as written in the expression: <c>price * qty</c>.</summary>
    Source: string;
    /// <summary>Values that went into the computation. None for variables, <c>and</c>, <c>or</c>, <c>IF</c>.</summary>
    Arguments: TArray<TDecimal>;
    /// <summary>Resulting value.</summary>
    Value: TDecimal;
    /// <summary>Whether no digits were lost in this step. False if rounding changed the value, the division did not
    ///   terminate, or a function went through <c>Double</c>. User functions are unknown, so True.</summary>
    IsExact: Boolean;
    /// <summary>Unit and mode of rounding: <c>ROUNDDOWN(x, -1)</c> is <c>10 Down</c>. An unfilled rule in other steps.</summary>
    Rule: TRoundingRule;
    /// <summary>In one line: <c>price * qty = 1234.5 * 3 = 3703.5</c>. Before an approximate value <c>≈</c> comes instead of
    ///   <c>=</c>, and comparisons and <c>IF</c> are joined with <c>→</c>: <c>qty &gt; 5 → 3 &gt; 5 → 0</c>.</summary>
    function  ToString: string;
    /// <summary>Writes a value with the decimal and thousands symbols of <paramref name="AFormat"/>.</summary>
    function  ToText(const AFormat: TFormatSettings): string;
    /// <summary>Amount changed by rounding (after - before). 0 for other steps.</summary>
    property Difference: TDecimal read GetDifference;
  end;

  /// <summary>Set of functions the application adds. Passed when creating an expression.</summary>
  /// <remarks>An expression takes the functions it needs when created, so the set may be freed afterwards.</remarks>
  TMathFunctions = class
  private type
    TItem = record
      MinCount: Integer;
      MaxCount: Integer;
      Call: TMathFunction;
    end;
  private
    FItems: TDictionary<string, TItem>;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Adds a function. Replaces one of the same name.</summary>
    /// <param name="AName">Name. Case-insensitive.</param>
    /// <param name="AMinCount">Minimum number of arguments.</param>
    /// <param name="AMaxCount">Maximum number. No limit if <see cref="MathAnyCount"/>.</param>
    /// <param name="AFunction">Code computing the value. Exceptions from <c>EMathExpression.Create</c> get the position in the expression attached.</param>
    /// <exception cref="EMathExpression">Not usable as a name or a built-in function, or the counts do not fit.</exception>
    procedure Add(const AName: string; AMinCount, AMaxCount: Integer; const AFunction: TMathFunction);
  end;

  /// <summary>A formula parsed once and computed many times by changing only the variables.</summary>
  /// <remarks>
  ///   <para>Operators (weakest first): <c>or</c>, <c>and</c>, <c>not</c>, comparison
  ///   (<c>= &lt;&gt; &lt; &lt;= &gt; &gt;=</c>), <c>+ -</c>, <c>* / div mod</c>, sign, <c>^</c>, <c>%</c>.
  ///   <c>^</c> groups from the right and is stronger than sign, so <c>-2^2</c> is -4. A comparison results in 1 or 0,
  ///   and non-zero is true.</para>
  ///   <para>Percent. <c>10%</c> is 0.1. But when it stands alone immediately right of an addition or
  ///   subtraction it is a ratio of the left value: <c>1200 + 10%</c> is 1320, <c>1200 + (10%)</c> and
  ///   <c>1200 + 10% * 1</c> are 1200.1. Turn off with <c>moPlainPercent</c>.</para>
  ///   <para>Division. Digits follow <see cref="TDecimal"/>. <c>div</c> truncates the quotient toward 0 and the
  ///   sign of <c>mod</c> follows the left side; they work on decimals too: <c>7.5 mod 2</c> is 1.5.</para>
  ///   <para>Rounding. The second argument of <c>ROUND</c>, <c>ROUNDUP</c>, <c>ROUNDDOWN</c>, <c>TRUNC</c> is
  ///   the number of digits, and directions are as in Excel: for negatives too, the 0.5 of <c>ROUND</c> and
  ///   <c>ROUNDUP</c> go away from 0 and <c>ROUNDDOWN</c> toward 0. <c>MROUND</c>, <c>MROUNDUP</c>,
  ///   <c>MROUNDDOWN</c> have the same directions with a unit as second argument: dropping under 10 won is
  ///   <c>ROUNDDOWN(x, -1)</c> or <c>MROUNDDOWN(x, 10)</c>. <c>CEIL</c> and <c>FLOOR</c> take a unit too, and go to the
  ///   larger and smaller side for negatives.</para>
  ///   <para>Number text. An expression written in code uses <c>.</c> as decimal point and <c>,</c> as argument
  ///   separator regardless of locale. When <c>TFormatSettings</c> is passed, its decimal and thousands symbols are
  ///   used, and if either is a comma, arguments are separated only with <c>;</c>. If it cannot be told which is which,
  ///   as in <c>MAX(1,234)</c>, it is an error.</para>
  ///   <para>Threads. A parsed expression does not change when computed. <see cref="Calculate"/> may be called
  ///   by several threads together on one expression, and so may <see cref="Value"/> while no variables are changed.
  ///   Callbacks and user functions being called from several threads are the business of that code.</para>
  /// </remarks>
  TMathExpression = class
  private type
    TCode = (mcNumber, mcVariable, mcNegate, mcNot, mcAdd, mcSubtract, mcAddPercent, mcSubtractPercent, mcMultiply,
      mcDivide, mcIntDivide, mcModulus, mcPower, mcEqual, mcNotEqual, mcLess, mcLessEqual, mcGreater, mcGreaterEqual,
      mcTruth, mcAndTest, mcOrTest, mcJump, mcJumpIfZero, mcBuiltin, mcUser);

    TInstruction = record
      Code: TCode;
      { Number of a constant, variable or function, or the place to jump to }
      Target: Integer;
      ArgumentCount: Integer;
      { Character the error points to }
      Position: Integer;
      { Part of the expression this computation takes. Used by Explain }
      SourceStart: Integer;
      SourceEnd: Integer;
    end;

    TVariable = record
      Name: string;
      Value: TDecimal;
      HasValue: Boolean;
    end;

    TUserFunction = record
      Name: string;
      Call: TMathFunction;
    end;
  private
    FSource: string;
    FCode: TArray<TInstruction>;
    FConstants: TArray<TDecimal>;
    FFunctions: TArray<TUserFunction>;
    FStackSize: Integer;
    FVariables: TArray<TVariable>;
    { Uppercased name → number in FVariables }
    FVariableMap: TDictionary<string, Integer>;
    FOnVariable: TMathVariableQuery;

    procedure Build(const AText: string; const AFormat: TFormatSettings; AIsLocal: Boolean; AOptions: TMathOptions;
      AFunctions: TMathFunctions);
    function  Run(const AQuery: TMathVariableQuery; AUseValues: Boolean; ATracer: TObject = nil): TDecimal;
    function  RunWithSteps(const AQuery: TMathVariableQuery; AUseValues: Boolean; out ASteps: TArray<TMathStep>): TDecimal;
    function  GetAsCurrency: Currency;
    function  GetAsFloat: Double;
    function  GetAsInteger: Int64;
    function  GetItem(const AName: string): TDecimal;
    function  GetValue: TDecimal;
    function  GetVariables: TArray<string>;
    procedure SetItem(const AName: string; const AValue: TDecimal);
  public
    /// <summary>Parses an expression. Numbers are in <c>1234.5</c> form regardless of locale.</summary>
    /// <exception cref="EMathExpression">The expression is wrong.</exception>
    constructor Create(const AText: string; AOptions: TMathOptions = []; AFunctions: TMathFunctions = nil); overload;
    /// <summary>Parses a user-typed expression. Numbers use the decimal and thousands symbols of <paramref name="AFormat"/>.</summary>
    /// <exception cref="EMathExpression">The expression is wrong.</exception>
    constructor Create(const AText: string; const AFormat: TFormatSettings; AOptions: TMathOptions = [];
      AFunctions: TMathFunctions = nil); overload;
    destructor Destroy; override;

    /// <summary>Computes one expression at once: <c>TMathExpression.Evaluate('1200*3+10%')</c>.</summary>
    /// <exception cref="EMathExpression">The expression is wrong or cannot be computed.</exception>
    class function Evaluate(const AText: string; AOptions: TMathOptions = []): TDecimal; overload; static;
    /// <summary>Computes a user-typed expression at once.</summary>
    /// <exception cref="EMathExpression">The expression is wrong or cannot be computed.</exception>
    class function Evaluate(const AText: string; const AFormat: TFormatSettings; AOptions: TMathOptions = []): TDecimal;
      overload; static;
    /// <summary>Like <see cref="Evaluate"/>, but returns False and the error instead of raising. The value is 0 on failure.</summary>
    class function TryEvaluate(const AText: string; out AValue: TDecimal; out AError: string;
      AOptions: TMathOptions = []): Boolean; overload; static;
    class function TryEvaluate(const AText: string; const AFormat: TFormatSettings; out AValue: TDecimal;
      out AError: string; AOptions: TMathOptions = []): Boolean; overload; static;
    /// <summary>Also receives the error's kind and position.</summary>
    class function TryEvaluate(const AText: string; const AFormat: TFormatSettings; out AValue: TDecimal;
      out AError: TMathError; AOptions: TMathOptions = []): Boolean; overload; static;

    /// <summary>Computes asking only the callback for variable values. Stored values and <see cref="OnVariable"/> are ignored.</summary>
    /// <remarks>The expression is not changed, so several threads may call it together.</remarks>
    /// <exception cref="EMathExpression">It cannot be computed.</exception>
    function  Calculate(const AQuery: TMathVariableQuery): TDecimal;
    /// <summary>Clears all stored variable values.</summary>
    procedure ClearValues;
    /// <summary>Gets <see cref="Value"/> and returns the process too: variable values, each operation, before and after rounding.</summary>
    /// <param name="ASteps">In the order computed. Even if computation ends in an error, the steps up to then are there.
    ///   The other side of an <c>IF</c> that was not computed is not there.</param>
    /// <remarks>Used to find which rounding made the value differ and to keep the basis of a computation. Computation
    ///   is not slowed unless called.</remarks>
    /// <exception cref="EMathExpression">It cannot be computed.</exception>
    function  Explain(out ASteps: TArray<TMathStep>): TDecimal; overload;
    /// <summary>Like <see cref="Calculate"/> and returns the process too. Several threads may call it together.</summary>
    function  Explain(const AQuery: TMathVariableQuery; out ASteps: TArray<TMathStep>): TDecimal; overload;
    /// <summary>Whether the expression uses this variable.</summary>
    function  HasVariable(const AName: string): Boolean;
    /// <summary>Computes, returning False and the error instead of raising.</summary>
    /// <remarks>Warning: exceptions from user functions or callbacks that are not <c>EMathExpression</c> go out as
    /// they are.</remarks>
    function  TryGetValue(out AValue: TDecimal; out AError: string): Boolean;

    /// <summary>The computed value as <c>Currency</c>.</summary>
    /// <exception cref="ERangeError">The fraction goes beyond the fourth place or it is out of range. <c>ROUND</c> in the expression.</exception>
    property AsCurrency: Currency read GetAsCurrency;
    /// <summary>The <c>Double</c> nearest the computed value.</summary>
    /// <exception cref="ERangeError">Out of range.</exception>
    property AsFloat: Double read GetAsFloat;
    /// <summary>The computed value as an integer.</summary>
    /// <exception cref="ERangeError">It has a fraction or is out of range.</exception>
    property AsInteger: Int64 read GetAsInteger;
    /// <summary>Value of a variable. Names are case-insensitive.</summary>
    /// <remarks>Setting a name the expression does not use is ignored: you can set all known values into a user's
    ///   expression without knowing which variables it uses. Reading a variable never set is an error.</remarks>
    property Values[const AName: string]: TDecimal read GetItem write SetItem; default;
    property Source: string read FSource;
    /// <summary>Computed value. Computed every time it is read.</summary>
    /// <exception cref="EMathExpression">It cannot be computed. A variable without a value is an error, not 0.</exception>
    property Value: TDecimal read GetValue;
    /// <summary>Names of the variables the expression uses, in order of appearance, as first written.</summary>
    property Variables: TArray<string> read GetVariables;
    /// <summary>Asks for a variable with no value set. Called every time it appears in the expression.</summary>
    property OnVariable: TMathVariableQuery read FOnVariable write FOnVariable;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Character,
  System.Lang;
{$ENDREGION}

resourcestring
  SMathAmbiguousComma = '쉼표가 숫자의 일부인지 인수를 나누는 것인지 알 수 없습니다. 인수는 ";" 로 나누세요';
  SMathArgumentsExact = '%s 함수는 인수가 %d개여야 합니다. 지금은 %d개입니다';
  SMathArgumentsLeast = '%s 함수는 인수가 %d개 이상이어야 합니다. 지금은 %d개입니다';
  SMathArgumentsRange = '%s 함수는 인수가 %d~%d개여야 합니다. 지금은 %d개입니다';
  SMathAt = '%s (%d번째 글자)';
  SMathBadFunction = '함수로 등록할 수 없습니다: %s';
  SMathBadNumber = '숫자를 읽을 수 없습니다: %s';
  SMathChainedComparison = '비교를 이어서 쓸 수 없습니다. and 로 나누어 쓰세요';
  SMathCloseMissing = '이 괄호를 닫는 ")" 가 없습니다';
  SMathDigitsNotWhole = '%s 함수의 자릿수는 정수여야 합니다';
  SMathDomain = '%s 함수가 받을 수 없는 값입니다: %s';
  SMathEmpty = '식이 비어 있습니다';
  SMathEndsEarly = '식이 중간에 끝났습니다';
  SMathGrouping = '천 단위 기호의 위치가 맞지 않습니다: %s';
  SMathNoValue = '값이 없습니다: %s';
  SMathOperatorExpected = '연산자가 있어야 합니다: %s';
  SMathPowerDomain = '음수는 정수로만 거듭제곱할 수 있습니다';
  SMathTooBig = '값이 너무 큽니다';
  SMathTooDeep = '괄호가 너무 깊습니다. %d겹까지 쓸 수 있습니다';
  SMathTooLong = '식이 너무 깁니다. %d자까지 쓸 수 있습니다';
  SMathTooManyDigits = '숫자가 너무 깁니다. 유효 숫자 %d자리까지 쓸 수 있습니다';
  SMathUnexpected = '여기에 쓸 수 없습니다: %s';
  SMathUnknownFunction = '알 수 없는 함수: %s';
  SMathUseSemicolon = '인수는 ";" 로 나누세요';
  SMathZeroDivide = '0 으로 나눌 수 없습니다';

type
  TBuiltin = (bfAbs, bfAcos, bfAsin, bfAtan, bfAvg, bfCeil, bfCeiling, bfCos, bfExp, bfFloor, bfLn, bfLog, bfMax, bfMin,
    bfMRound, bfMRoundDown, bfMRoundUp, bfPi, bfPower, bfRound, bfRoundDown, bfRoundUp, bfSign, bfSin, bfSqrt, bfSum, bfTan, bfTrunc, bfIf);

  TBuiltinInfo = record
    Name: string;
    MinCount: Integer;
    MaxCount: Integer;
  end;

const
  CBuiltins: array[TBuiltin] of TBuiltinInfo = (
    (Name: 'ABS'; MinCount: 1; MaxCount: 1),
    (Name: 'ACOS'; MinCount: 1; MaxCount: 1),
    (Name: 'ASIN'; MinCount: 1; MaxCount: 1),
    (Name: 'ATAN'; MinCount: 1; MaxCount: 1),
    (Name: 'AVG'; MinCount: 1; MaxCount: MathAnyCount),
    (Name: 'CEIL'; MinCount: 1; MaxCount: 2),
    (Name: 'CEILING'; MinCount: 1; MaxCount: 2),
    (Name: 'COS'; MinCount: 1; MaxCount: 1),
    (Name: 'EXP'; MinCount: 1; MaxCount: 1),
    (Name: 'FLOOR'; MinCount: 1; MaxCount: 2),
    (Name: 'LN'; MinCount: 1; MaxCount: 1),
    (Name: 'LOG'; MinCount: 1; MaxCount: 2),
    (Name: 'MAX'; MinCount: 1; MaxCount: MathAnyCount),
    (Name: 'MIN'; MinCount: 1; MaxCount: MathAnyCount),
    (Name: 'MROUND'; MinCount: 2; MaxCount: 2),
    (Name: 'MROUNDDOWN'; MinCount: 2; MaxCount: 2),
    (Name: 'MROUNDUP'; MinCount: 2; MaxCount: 2),
    (Name: 'PI'; MinCount: 0; MaxCount: 0),
    (Name: 'POWER'; MinCount: 2; MaxCount: 2),
    (Name: 'ROUND'; MinCount: 1; MaxCount: 2),
    (Name: 'ROUNDDOWN'; MinCount: 1; MaxCount: 2),
    (Name: 'ROUNDUP'; MinCount: 1; MaxCount: 2),
    (Name: 'SIGN'; MinCount: 1; MaxCount: 1),
    (Name: 'SIN'; MinCount: 1; MaxCount: 1),
    (Name: 'SQRT'; MinCount: 1; MaxCount: 1),
    (Name: 'SUM'; MinCount: 1; MaxCount: MathAnyCount),
    (Name: 'TAN'; MinCount: 1; MaxCount: 1),
    (Name: 'TRUNC'; MinCount: 1; MaxCount: 2),
    (Name: 'IF'; MinCount: 3; MaxCount: 3));

  { 둘째 인수가 자릿수인 단수 처리와 단위인 것 }
  CDigitRoundings = [bfRound, bfRoundDown, bfRoundUp, bfTrunc];
  CRoundings = CDigitRoundings + [bfCeil, bfCeiling, bfFloor, bfMRound, bfMRoundDown, bfMRoundUp];
  CMaxRoundDigits = 1000;
  { 십진으로 끝나지 않아 Double 을 거친다 }
  CFloats = [bfAcos, bfAsin, bfAtan, bfCos, bfExp, bfLn, bfLog, bfSin, bfSqrt, bfTan];

  CPi = '3.141592653589793238462643383279502884197';
  { TDecimal 이 반올림하지 않고 담는 자릿수 }
  CMaxNumberDigits = 200;
  { 이보다 큰 각도는 Double 의 간격이 한 바퀴에 가까워 값이 뜻을 잃는다 }
  CMaxAngle = 1E9;
  CMaxExponential = 709.78;

{$REGION '오류 문구'}

var
  MathResStrings: array[0..24] of TResStringItem;
  MathStringsRegistered: Boolean = False;

{ 유닛의 initialization 이 아니라 첫 오류 때 등록한다: 나중에 적재한 패키지가 쓰는 rtl 유닛의 initialization 은 돌지
  않을 수 있다. 두 번 등록해도 된다(여러 스레드의 첫 오류가 겹칠 때) }
procedure RegisterMathStrings;

  procedure Put(AIndex: Integer; ARes: PResStringRec; const AName: string);
  begin
    MathResStrings[AIndex].Res := ARes;
    MathResStrings[AIndex].Name := AName;
  end;

begin
  Put(0, @SMathAmbiguousComma, 'SMathAmbiguousComma');
  Put(1, @SMathArgumentsExact, 'SMathArgumentsExact');
  Put(2, @SMathArgumentsLeast, 'SMathArgumentsLeast');
  Put(3, @SMathArgumentsRange, 'SMathArgumentsRange');
  Put(4, @SMathAt, 'SMathAt');
  Put(5, @SMathBadFunction, 'SMathBadFunction');
  Put(6, @SMathBadNumber, 'SMathBadNumber');
  Put(7, @SMathChainedComparison, 'SMathChainedComparison');
  Put(8, @SMathCloseMissing, 'SMathCloseMissing');
  Put(9, @SMathDigitsNotWhole, 'SMathDigitsNotWhole');
  Put(10, @SMathDomain, 'SMathDomain');
  Put(11, @SMathEmpty, 'SMathEmpty');
  Put(12, @SMathEndsEarly, 'SMathEndsEarly');
  Put(13, @SMathGrouping, 'SMathGrouping');
  Put(14, @SMathNoValue, 'SMathNoValue');
  Put(15, @SMathOperatorExpected, 'SMathOperatorExpected');
  Put(16, @SMathPowerDomain, 'SMathPowerDomain');
  Put(17, @SMathTooBig, 'SMathTooBig');
  Put(18, @SMathTooDeep, 'SMathTooDeep');
  Put(19, @SMathTooLong, 'SMathTooLong');
  Put(20, @SMathTooManyDigits, 'SMathTooManyDigits');
  Put(21, @SMathUnexpected, 'SMathUnexpected');
  Put(22, @SMathUnknownFunction, 'SMathUnknownFunction');
  Put(23, @SMathUseSemicolon, 'SMathUseSemicolon');
  Put(24, @SMathZeroDivide, 'SMathZeroDivide');
  RegisterLangStrings('System.MathExpression', MathResStrings);
end;

function MathText(ARes: PResStringRec): string; overload;
begin
  if not MathStringsRegistered then
  begin
    RegisterMathStrings;
    MathStringsRegistered := True;
  end;

  Result := SRes(ARes);
end;

function MathText(ARes: PResStringRec; const AArguments: array of const): string; overload;
begin
  Result := Format(MathText(ARes), AArguments);
end;

constructor EMathExpression.CreateAt(AKind: TMathErrorKind; APosition: Integer; const AReason: string);
begin
  inherited Create(if APosition > 0 then MathText(@SMathAt, [AReason, APosition]) else AReason);

  FKind := AKind;
  FPosition := APosition;
  FReason := AReason;
end;

{ 오류 문구에 넣을 글: 길면 앞부분만 }
function Snippet(const AText: string): string;
const
  CMaxSnippet = 24;
begin
  Result := if Length(AText) > CMaxSnippet then Copy(AText, 1, CMaxSnippet) + '...' else AText;
end;

{$ENDREGION}

{$REGION '글자'}

{ 전각 글자와 ×, ÷, − 를 ASCII 로. 한 글자는 한 글자로 남아 오류의 자리가 어긋나지 않는다. }
function FoldChar(AChar: Char): Char;
begin
  case Ord(AChar) of
    $FF01..$FF5E:
      Result := Char(Ord(AChar) - $FEE0);

    $00D7:
      Result := '*';

    $00F7:
      Result := '/';

    $2212:
      Result := '-';
  else
    Result := AChar;
  end;
end;

function IsSpace(AChar: Char): Boolean;
begin
  case Ord(AChar) of
    9, 10, 13, 32, $00A0, $2009, $202F, $3000:
      Result := True;
  else
    Result := False;
  end;
end;

function IsDigit(AChar: Char): Boolean;
begin
  Result := (AChar >= '0') and (AChar <= '9');
end;

function IsNameStart(AChar: Char): Boolean;
begin
  if Ord(AChar) < 128 then
  begin
    Exit(CharInSet(AChar, ['A'..'Z', 'a'..'z', '_']));
  end;

  Result := TCharacter.IsLetter(AChar);
end;

function IsNamePart(AChar: Char): Boolean;
begin
  Result := IsDigit(AChar) or IsNameStart(AChar);
end;

function FoldName(const AName: string): string;
begin
  SetLength(Result, Length(AName));

  for var I := 1 to Length(AName) do
  begin
    Result[I] := FoldChar(AName[I]);
  end;

  Result := TCharacter.ToUpper(Trim(Result));
end;

{ 천 단위 기호로 볼 글자인지. 로캘은 좁은 빈칸(U+202F)이나 ’ 를 말하지만 사람은 스페이스와 ' 를 친다. }
function IsGroupChar(AChar, AGroup: Char): Boolean;
begin
  if AGroup = #0 then
  begin
    Exit(False);
  end;

  if IsSpace(AGroup) then
  begin
    Exit(IsSpace(AChar) and (Ord(AChar) >= 32));
  end;

  if (AGroup = '''') or (AGroup = #$2019) then
  begin
    Exit((AChar = '''') or (AChar = #$2019));
  end;

  Result := AChar = AGroup;
end;

function FindBuiltin(const AUpperName: string; out ABuiltin: TBuiltin): Boolean;
begin
  for var LBuiltin := Low(TBuiltin) to High(TBuiltin) do
  begin
    if CBuiltins[LBuiltin].Name = AUpperName then
    begin
      ABuiltin := LBuiltin;
      Exit(True);
    end;
  end;

  Result := False;
end;

{$ENDREGION}

{$REGION 'TMathFunctions'}

constructor TMathFunctions.Create;
begin
  inherited Create;
  FItems := TDictionary<string, TItem>.Create;
end;

destructor TMathFunctions.Destroy;
begin
  FItems.Free;
  inherited;
end;

procedure TMathFunctions.Add(const AName: string; AMinCount, AMaxCount: Integer; const AFunction: TMathFunction);
var
  LBuiltin: TBuiltin;
  LItem: TItem;
begin
  var LUpper := FoldName(AName);

  var LIsName := (LUpper <> '') and IsNameStart(LUpper[1]);
  for var I := 1 to Length(LUpper) do
  begin
    LIsName := LIsName and IsNamePart(LUpper[I]);
  end;

  if not LIsName or (LUpper = 'AND') or (LUpper = 'OR') or (LUpper = 'NOT') or (LUpper = 'DIV') or (LUpper = 'MOD')
    or FindBuiltin(LUpper, LBuiltin) or not Assigned(AFunction) or (AMinCount < 0)
    or ((AMaxCount <> MathAnyCount) and (AMaxCount < AMinCount)) then
  begin
    raise EMathExpression.CreateAt(mkFunction, 0, MathText(@SMathBadFunction, [AName]));
  end;

  LItem.MinCount := AMinCount;
  LItem.MaxCount := AMaxCount;
  LItem.Call := AFunction;
  FItems.AddOrSetValue(LUpper, LItem);
end;

{$ENDREGION}

{$REGION '풀기'}

type
  TTokenKind = (tkEnd, tkNumber, tkName, tkOperator, tkPercent, tkOpen, tkClose, tkSeparator, tkUnknown);

  { 연산자의 세기. 큰 것이 먼저 묶인다 }
  TPrecedence = (prNone, prOr, prAnd, prNot, prCompare, prAdd, prMultiply, prSign, prPower);

  TMathParser = class
  private type
    TCode = TMathExpression.TCode;

    TToken = record
      Kind: TTokenKind;
      Start: Integer;
      { 이름과 연산자는 대문자로 }
      Text: string;
      Number: TDecimal;
      { 숫자 안에 쉼표(천 단위나 소수점)가 있다 }
      HasComma: Boolean;
    end;
  private
    FTarget: TMathExpression;
    FFunctions: TMathFunctions;
    FOptions: TMathOptions;
    FText: string;
    FNext: Integer;
    { 마지막으로 지나간 토큰의 끝 }
    FPassed: Integer;
    FToken: TToken;
    FPoint: Char;
    FGroup: Char;
    { 쉼표가 숫자의 일부인 로캘: 인수는 ; 로만 나눈다 }
    FCommaInNumbers: Boolean;
    FTakesSemicolon: Boolean;
    { 지금 있는 괄호가 함수의 것인지, 그 안에서 처음 나온 쉼표 든 숫자의 자리 }
    FInCall: Boolean;
    FCommaAt: Integer;
    FNesting: Integer;
    FCodeCount: Integer;
    FConstantCount: Integer;
    FStack: Integer;
    FUserMap: TDictionary<string, Integer>;

    procedure Fail(AKind: TMathErrorKind; APosition: Integer; const AReason: string);
    procedure FailUnexpected;
    procedure Enter(APosition: Integer);
    procedure Leave;

    function  CharAt(APosition: Integer): Char;
    procedure NextToken;
    procedure ScanNumber;
    procedure ScanOperator;

    procedure Emit(ACode: TCode; APosition: Integer; ATarget: Integer = 0; AArgumentCount: Integer = 0);
    { 마지막 명령이 AStart 부터 지금까지의 글을 셈한다 }
    procedure Cover(AStart: Integer);
    procedure EmitNumber(const AValue: TDecimal; APosition: Integer);
    { 마지막 명령이 AFrom 부터의 전부이고 숫자이면 그 숫자. 부호와 % 를 미리 셈한다 }
    function  LastIsNumber(AFrom: Integer): Boolean;
    function  EmitJump(ACode: TCode; APosition: Integer): Integer;
    procedure LandHere(AJump: Integer);

    function  BinaryPrecedence: TPrecedence;
    { True: 혼자 온 백분율(10%, -10%, 비율%) }
    function  ParseExpression(ALeast: TPrecedence): Boolean;
    function  ParseOperand: Boolean;
    procedure ParseVariable;
    procedure ParseCall(const AName: string; APosition: Integer);
    procedure CheckCount(const AName: string; APosition, ACount, AMin, AMax: Integer);
    procedure CloseBracket(AOpenAt: Integer);
  public
    constructor Create(ATarget: TMathExpression; const AText: string; const AFormat: TFormatSettings; AIsLocal: Boolean;
      AOptions: TMathOptions; AFunctions: TMathFunctions);
    destructor Destroy; override;
    procedure Parse;
  end;

constructor TMathParser.Create(ATarget: TMathExpression; const AText: string; const AFormat: TFormatSettings;
  AIsLocal: Boolean; AOptions: TMathOptions; AFunctions: TMathFunctions);
begin
  inherited Create;
  FTarget := ATarget;
  FOptions := AOptions;
  FFunctions := AFunctions;
  FUserMap := TDictionary<string, Integer>.Create;

  FPoint := '.';
  FGroup := #0;
  if AIsLocal then
  begin
    FPoint := AFormat.DecimalSeparator;
    FGroup := if AFormat.ThousandSeparator = FPoint then #0 else AFormat.ThousandSeparator;
    FTakesSemicolon := True;
    FCommaInNumbers := (FPoint = ',') or (FGroup = ',');
  end;

  if Length(AText) > MathMaxLength then
  begin
    Fail(mkLimit, MathMaxLength + 1, MathText(@SMathTooLong, [MathMaxLength]));
  end;

  SetLength(FText, Length(AText));
  for var I := 1 to Length(AText) do
  begin
    FText[I] := FoldChar(AText[I]);
  end;

  FNext := 1;
end;

destructor TMathParser.Destroy;
begin
  FUserMap.Free;
  inherited;
end;

procedure TMathParser.Fail(AKind: TMathErrorKind; APosition: Integer; const AReason: string);
begin
  raise EMathExpression.CreateAt(AKind, APosition, AReason);
end;

procedure TMathParser.FailUnexpected;
begin
  if FToken.Kind = tkEnd then
  begin
    Fail(mkSyntax, FToken.Start, MathText(@SMathEndsEarly));
  end;

  if FInCall and FCommaInNumbers and (FToken.Text = ',') then
  begin
    Fail(mkSyntax, FToken.Start, MathText(@SMathUseSemicolon));
  end;

  Fail(mkSyntax, FToken.Start, MathText(@SMathUnexpected, [Snippet(FToken.Text)]));
end;

procedure TMathParser.Enter(APosition: Integer);
begin
  Inc(FNesting);

  if FNesting > MathMaxNesting then
  begin
    Fail(mkLimit, APosition, MathText(@SMathTooDeep, [MathMaxNesting]));
  end;
end;

procedure TMathParser.Leave;
begin
  Dec(FNesting);
end;

function TMathParser.CharAt(APosition: Integer): Char;
begin
  Result := if APosition <= Length(FText) then FText[APosition] else #0;
end;

procedure TMathParser.NextToken;
begin
  FPassed := FNext - 1;

  while (FNext <= Length(FText)) and IsSpace(FText[FNext]) do
  begin
    Inc(FNext);
  end;

  FToken.Start := FNext;
  FToken.Text := '';
  FToken.HasComma := False;

  if FNext > Length(FText) then
  begin
    FToken.Kind := tkEnd;
    Exit;
  end;

  var LChar := FText[FNext];

  if IsDigit(LChar) or ((LChar = FPoint) and IsDigit(CharAt(FNext + 1))) then
  begin
    ScanNumber;
    Exit;
  end;

  if IsNameStart(LChar) then
  begin
    while IsNamePart(CharAt(FNext)) do
    begin
      Inc(FNext);
    end;

    FToken.Text := TCharacter.ToUpper(Copy(FText, FToken.Start, FNext - FToken.Start));
    FToken.Kind := tkName;
    if (FToken.Text = 'AND') or (FToken.Text = 'OR') or (FToken.Text = 'NOT') or (FToken.Text = 'DIV')
      or (FToken.Text = 'MOD') then
    begin
      FToken.Kind := tkOperator;
    end;

    Exit;
  end;

  ScanOperator;
end;

procedure TMathParser.ScanOperator;
begin
  var LChar := FText[FNext];
  Inc(FNext);
  FToken.Text := LChar;
  FToken.Kind := tkUnknown;

  case LChar of
    '+', '-', '*', '/', '^', '=':
      FToken.Kind := tkOperator;

    '<', '>':
      begin
        FToken.Kind := tkOperator;
        if (CharAt(FNext) = '=') or ((LChar = '<') and (CharAt(FNext) = '>')) then
        begin
          FToken.Text := LChar + CharAt(FNext);
          Inc(FNext);
        end;
      end;

    #$2264:
      begin
        FToken.Kind := tkOperator;
        FToken.Text := '<=';
      end;

    #$2265:
      begin
        FToken.Kind := tkOperator;
        FToken.Text := '>=';
      end;

    #$2260:
      begin
        FToken.Kind := tkOperator;
        FToken.Text := '<>';
      end;

    '%':
      FToken.Kind := tkPercent;

    '(':
      FToken.Kind := tkOpen;

    ')':
      FToken.Kind := tkClose;

    ',':
      if not FCommaInNumbers then
      begin
        FToken.Kind := tkSeparator;
      end;

    ';':
      if FTakesSemicolon then
      begin
        FToken.Kind := tkSeparator;
      end;
  end;
end;

procedure TMathParser.ScanNumber;
var
  LClean: string;
begin
  var LStart := FNext;
  LClean := '';
  var LGroupLength := 0;
  var LGrouped := False;
  var LMisplaced := False;

  while True do
  begin
    var LChar := CharAt(FNext);

    if IsDigit(LChar) then
    begin
      LClean := LClean + LChar;
      Inc(LGroupLength);
      Inc(FNext);
      Continue;
    end;

    if not (IsGroupChar(LChar, FGroup) and IsDigit(CharAt(FNext + 1))) then
    begin
      Break;
    end;

    { 첫 묶음은 한 자리에서 세 자리, 그다음부터는 꼭 세 자리 }
    LMisplaced := LMisplaced or (LGroupLength = 0) or (LGroupLength > 3) or (LGrouped and (LGroupLength <> 3));
    LGrouped := True;
    LGroupLength := 0;
    FToken.HasComma := FToken.HasComma or (LChar = ',');
    Inc(FNext);
  end;

  if LMisplaced or (LGrouped and (LGroupLength <> 3)) then
  begin
    { MAX(1,2): 묶음이 아니라 인수를 나누려던 쉼표다 }
    if FInCall and FToken.HasComma then
    begin
      Fail(mkSyntax, LStart, MathText(@SMathUseSemicolon));
    end;

    Fail(mkNumber, LStart, MathText(@SMathGrouping, [Snippet(Copy(FText, LStart, FNext - LStart))]));
  end;

  { "5." 은 5 이다. 다만 함수 안의 "5," 는 인수를 나누려던 것일 수 있어 숫자에 넣지 않는다 }
  if (CharAt(FNext) = FPoint) and (IsDigit(CharAt(FNext + 1)) or (FPoint <> ',') or not FInCall) then
  begin
    FToken.HasComma := FToken.HasComma or (FPoint = ',');
    LClean := LClean + '.';
    Inc(FNext);

    while IsDigit(CharAt(FNext)) do
    begin
      LClean := LClean + CharAt(FNext);
      Inc(FNext);
    end;
  end;

  if LClean.StartsWith('.') then
  begin
    LClean := '0' + LClean;
  end;

  if LClean.EndsWith('.') then
  begin
    LClean := LClean + '0';
  end;

  { 앞뒤의 0 을 뺀 자릿수가 유효 숫자다 }
  var LDigits := LClean.Replace('.', '').TrimLeft(['0']).TrimRight(['0']);
  if Length(LDigits) > CMaxNumberDigits then
  begin
    Fail(mkNumber, LStart, MathText(@SMathTooManyDigits, [CMaxNumberDigits]));
  end;

  if CharInSet(CharAt(FNext), ['e', 'E']) then
  begin
    var LDigitAt := FNext + 1;
    if CharInSet(CharAt(LDigitAt), ['+', '-']) then
    begin
      Inc(LDigitAt);
    end;

    if IsDigit(CharAt(LDigitAt)) then
    begin
      while IsDigit(CharAt(LDigitAt)) do
      begin
        Inc(LDigitAt);
      end;

      LClean := LClean + Copy(FText, FNext, LDigitAt - FNext);
      FNext := LDigitAt;
    end;
  end;

  FToken.Kind := tkNumber;
  FToken.Text := Copy(FText, LStart, FNext - LStart);

  if not TDecimal.TryParse(LClean, FToken.Number) then
  begin
    Fail(mkNumber, LStart, MathText(@SMathBadNumber, [Snippet(FToken.Text)]));
  end;
end;

procedure TMathParser.Emit(ACode: TCode; APosition: Integer; ATarget: Integer; AArgumentCount: Integer);
begin
  if FCodeCount = Length(FTarget.FCode) then
  begin
    SetLength(FTarget.FCode, FCodeCount * 2 + 8);
  end;

  FTarget.FCode[FCodeCount].Code := ACode;
  FTarget.FCode[FCodeCount].Position := APosition;
  FTarget.FCode[FCodeCount].Target := ATarget;
  FTarget.FCode[FCodeCount].ArgumentCount := AArgumentCount;
  Inc(FCodeCount);

  case ACode of
    TCode.mcNumber, TCode.mcVariable:
      Inc(FStack);

    TCode.mcNegate, TCode.mcNot, TCode.mcTruth, TCode.mcJump: ;

    TCode.mcBuiltin, TCode.mcUser:
      FStack := FStack - AArgumentCount + 1;
  else
    Dec(FStack);
  end;

  FTarget.FStackSize := Max(FTarget.FStackSize, FStack);
end;

procedure TMathParser.Cover(AStart: Integer);
begin
  FTarget.FCode[FCodeCount - 1].SourceStart := AStart;
  FTarget.FCode[FCodeCount - 1].SourceEnd := FPassed;
end;

procedure TMathParser.EmitNumber(const AValue: TDecimal; APosition: Integer);
begin
  if FConstantCount = Length(FTarget.FConstants) then
  begin
    SetLength(FTarget.FConstants, FConstantCount * 2 + 4);
  end;

  FTarget.FConstants[FConstantCount] := AValue;
  Inc(FConstantCount);
  Emit(TCode.mcNumber, APosition, FConstantCount - 1);
end;

function TMathParser.LastIsNumber(AFrom: Integer): Boolean;
begin
  Result := (FCodeCount = AFrom + 1) and (FTarget.FCode[AFrom].Code = TCode.mcNumber);
end;

function TMathParser.EmitJump(ACode: TCode; APosition: Integer): Integer;
begin
  Emit(ACode, APosition);
  Result := FCodeCount - 1;
end;

procedure TMathParser.LandHere(AJump: Integer);
begin
  FTarget.FCode[AJump].Target := FCodeCount;
end;

function TMathParser.BinaryPrecedence: TPrecedence;
begin
  if FToken.Kind <> tkOperator then
  begin
    Exit(prNone);
  end;

  var LText := FToken.Text;
  if LText = 'OR' then
  begin
    Result := prOr;
  end
  else if LText = 'AND' then
  begin
    Result := prAnd;
  end
  else if LText = 'NOT' then
  begin
    Result := prNone;
  end
  else if (LText = '+') or (LText = '-') then
  begin
    Result := prAdd;
  end
  else if (LText = '*') or (LText = '/') or (LText = 'DIV') or (LText = 'MOD') then
  begin
    Result := prMultiply;
  end
  else if LText = '^' then
  begin
    Result := prPower;
  end
  else
  begin
    Result := prCompare;
  end;
end;

function TMathParser.ParseExpression(ALeast: TPrecedence): Boolean;
begin
  var LStart := FCodeCount;
  var LPosition := FToken.Start;
  var LFrom := LPosition;

  if (FToken.Kind = tkOperator) and (FToken.Text = 'NOT') and (ALeast <= prNot) then
  begin
    Enter(LPosition);
    NextToken;
    ParseExpression(prNot);
    Emit(TCode.mcNot, LPosition);
    Cover(LFrom);
    Leave;
    Result := False;
  end
  else if (FToken.Kind = tkOperator) and ((FToken.Text = '-') or (FToken.Text = '+')) then
  begin
    var LIsMinus := FToken.Text = '-';
    Enter(LPosition);
    NextToken;
    Result := ParseExpression(prPower);

    if LIsMinus and LastIsNumber(LStart) then
    begin
      FTarget.FConstants[FConstantCount - 1] := -FTarget.FConstants[FConstantCount - 1];
    end
    else if LIsMinus then
    begin
      Emit(TCode.mcNegate, LPosition);
      Cover(LFrom);
    end;

    Leave;
  end
  else
  begin
    Result := ParseOperand;
  end;

  while True do
  begin
    var LPrecedence := BinaryPrecedence;
    if (LPrecedence = prNone) or (LPrecedence < ALeast) then
    begin
      Break;
    end;

    var LOperator := FToken.Text;
    LPosition := FToken.Start;
    Result := False;
    NextToken;

    case LPrecedence of
      prOr, prAnd:
        begin
          { 왼쪽으로 정해지면 오른쪽은 계산하지 않는다 }
          var LJump := EmitJump(if LPrecedence = prOr then TCode.mcOrTest else TCode.mcAndTest, LPosition);
          ParseExpression(Succ(LPrecedence));
          Emit(TCode.mcTruth, LPosition, Ord(LPrecedence));
          FTarget.FCode[LJump].SourceStart := LFrom;
          FTarget.FCode[LJump].SourceEnd := FPassed;
          LandHere(LJump);
        end;

      prCompare:
        begin
          ParseExpression(prAdd);

          if LOperator = '=' then
          begin
            Emit(TCode.mcEqual, LPosition);
          end
          else if LOperator = '<>' then
          begin
            Emit(TCode.mcNotEqual, LPosition);
          end
          else if LOperator = '<' then
          begin
            Emit(TCode.mcLess, LPosition);
          end
          else if LOperator = '<=' then
          begin
            Emit(TCode.mcLessEqual, LPosition);
          end
          else if LOperator = '>' then
          begin
            Emit(TCode.mcGreater, LPosition);
          end
          else
          begin
            Emit(TCode.mcGreaterEqual, LPosition);
          end;

          if BinaryPrecedence = prCompare then
          begin
            Fail(mkSyntax, FToken.Start, MathText(@SMathChainedComparison));
          end;
        end;

      prAdd:
        begin
          var LOfLeft := ParseExpression(prMultiply) and not (moPlainPercent in FOptions);

          if LOperator = '+' then
          begin
            Emit(if LOfLeft then TCode.mcAddPercent else TCode.mcAdd, LPosition);
          end
          else
          begin
            Emit(if LOfLeft then TCode.mcSubtractPercent else TCode.mcSubtract, LPosition);
          end;
        end;

      prMultiply:
        begin
          ParseExpression(prSign);

          if LOperator = '*' then
          begin
            Emit(TCode.mcMultiply, LPosition);
          end
          else if LOperator = '/' then
          begin
            Emit(TCode.mcDivide, LPosition);
          end
          else if LOperator = 'DIV' then
          begin
            Emit(TCode.mcIntDivide, LPosition);
          end
          else
          begin
            Emit(TCode.mcModulus, LPosition);
          end;
        end;

      prPower:
        begin
          { 오른쪽부터 묶는다: 2^3^2 = 2^9. 지수에는 부호가 올 수 있다 }
          Enter(LPosition);
          ParseExpression(prPower);
          Leave;
          Emit(TCode.mcPower, LPosition);
        end;
    end;

    Cover(LFrom);
  end;
end;

function TMathParser.ParseOperand: Boolean;
begin
  var LStart := FCodeCount;
  var LPosition := FToken.Start;

  case FToken.Kind of
    tkNumber:
      begin
        if FInCall and FToken.HasComma and (FCommaAt = 0) then
        begin
          FCommaAt := LPosition;
        end;

        EmitNumber(FToken.Number, LPosition);
        NextToken;
      end;

    tkName:
      ParseVariable;

    tkOpen:
      begin
        { 그냥 괄호 안의 쉼표는 인수를 나누는 것일 수 없다 }
        var LInCall := FInCall;
        FInCall := False;
        Enter(LPosition);
        NextToken;
        ParseExpression(prOr);
        FInCall := LInCall;
        CloseBracket(LPosition);
        Leave;
      end;
  else
    FailUnexpected;
  end;

  Result := False;
  while FToken.Kind = tkPercent do
  begin
    Result := True;
    var LHundredth := TDecimal.Parse('0.01');

    if LastIsNumber(LStart) then
    begin
      FTarget.FConstants[FConstantCount - 1] := FTarget.FConstants[FConstantCount - 1] * LHundredth;
    end
    else
    begin
      EmitNumber(LHundredth, FToken.Start);
      Emit(TCode.mcMultiply, FToken.Start);
    end;

    NextToken;
    Cover(LPosition);
  end;

  if FToken.Kind in [tkNumber, tkName, tkOpen] then
  begin
    Fail(mkSyntax, FToken.Start, MathText(@SMathOperatorExpected, [Snippet(if FToken.Kind = tkOpen then '(' else FToken.Text)]));
  end;
end;

procedure TMathParser.CloseBracket(AOpenAt: Integer);
begin
  if FToken.Kind = tkEnd then
  begin
    Fail(mkSyntax, AOpenAt, MathText(@SMathCloseMissing));
  end;

  if FToken.Kind <> tkClose then
  begin
    FailUnexpected;
  end;

  NextToken;
end;

procedure TMathParser.ParseVariable;
begin
  var LUpper := FToken.Text;
  var LPosition := FToken.Start;
  var LWritten := Copy(FText, LPosition, Length(LUpper));
  NextToken;

  if FToken.Kind = tkOpen then
  begin
    ParseCall(LUpper, LPosition);
    Exit;
  end;

  if LUpper = CBuiltins[bfPi].Name then
  begin
    EmitNumber(TDecimal.Parse(CPi), LPosition);
    Exit;
  end;

  var LSlot := 0;
  if not FTarget.FVariableMap.TryGetValue(LUpper, LSlot) then
  begin
    LSlot := Length(FTarget.FVariables);
    SetLength(FTarget.FVariables, LSlot + 1);
    FTarget.FVariables[LSlot].Name := LWritten;
    FTarget.FVariableMap.Add(LUpper, LSlot);
  end;

  Emit(TCode.mcVariable, LPosition, LSlot);
end;

procedure TMathParser.CheckCount(const AName: string; APosition, ACount, AMin, AMax: Integer);
begin
  if (ACount >= AMin) and ((AMax = MathAnyCount) or (ACount <= AMax)) then
  begin
    Exit;
  end;

  if AMax = MathAnyCount then
  begin
    Fail(mkArguments, APosition, MathText(@SMathArgumentsLeast, [AName, AMin, ACount]));
  end;

  if AMin = AMax then
  begin
    Fail(mkArguments, APosition, MathText(@SMathArgumentsExact, [AName, AMin, ACount]));
  end;

  Fail(mkArguments, APosition, MathText(@SMathArgumentsRange, [AName, AMin, AMax, ACount]));
end;

procedure TMathParser.ParseCall(const AName: string; APosition: Integer);
var
  LBuiltin: TBuiltin;
  LItem: TMathFunctions.TItem;
begin
  LItem := Default(TMathFunctions.TItem);
  var LIsBuiltin := FindBuiltin(AName, LBuiltin);

  if LIsBuiltin then
  begin
    LItem.MinCount := CBuiltins[LBuiltin].MinCount;
    LItem.MaxCount := CBuiltins[LBuiltin].MaxCount;
  end
  else if (FFunctions = nil) or not FFunctions.FItems.TryGetValue(AName, LItem) then
  begin
    Fail(mkFunction, APosition, MathText(@SMathUnknownFunction, [Snippet(AName)]));
  end;

  var LOpenAt := FToken.Start;
  var LInCall := FInCall;
  var LCommaAt := FCommaAt;
  FInCall := True;
  FCommaAt := 0;
  Enter(LOpenAt);
  NextToken;

  var LCount := 0;
  if FToken.Kind <> tkClose then
  begin
    { IF 의 뛰어넘기: 거짓일 때 갈 곳, 참 쪽을 마치고 갈 곳 }
    var LSkipTrue := -1;
    var LSkipFalse := -1;

    while True do
    begin
      ParseExpression(prOr);
      Inc(LCount);

      if FToken.Kind <> tkSeparator then
      begin
        Break;
      end;

      if LIsBuiltin and (LBuiltin = bfIf) then
      begin
        if LCount = 1 then
        begin
          LSkipTrue := EmitJump(TCode.mcJumpIfZero, APosition);
          Cover(APosition);
        end
        else if LCount = 2 then
        begin
          LSkipFalse := EmitJump(TCode.mcJump, APosition);
          LandHere(LSkipTrue);
          { 두 쪽 가운데 하나만 쌓인다 }
          Dec(FStack);
        end;
      end;

      NextToken;
    end;

    if LSkipFalse >= 0 then
    begin
      LandHere(LSkipFalse);
    end;
  end;

  if FToken.Kind = tkClose then
  begin
    { MAX(1,234): 인수 하나인지 둘인지 알 수 없다. 인수를 하나만 받는 함수라면 숫자다 }
    if (LCount = 1) and (FCommaAt > 0) and (LItem.MaxCount <> 1) then
    begin
      Fail(mkNumber, FCommaAt, MathText(@SMathAmbiguousComma));
    end;

    CheckCount(AName, APosition, LCount, LItem.MinCount, LItem.MaxCount);
  end;

  if FToken.Kind = tkClose then
  begin
    FInCall := LInCall;
  end;

  FCommaAt := LCommaAt;
  CloseBracket(LOpenAt);
  Leave;

  if not LIsBuiltin then
  begin
    var LSlot := 0;
    if not FUserMap.TryGetValue(AName, LSlot) then
    begin
      LSlot := Length(FTarget.FFunctions);
      SetLength(FTarget.FFunctions, LSlot + 1);
      FTarget.FFunctions[LSlot].Name := AName;
      FTarget.FFunctions[LSlot].Call := LItem.Call;
      FUserMap.Add(AName, LSlot);
    end;

    Emit(TCode.mcUser, APosition, LSlot, LCount);
    Cover(APosition);
  end
  else if LBuiltin = bfPi then
  begin
    EmitNumber(TDecimal.Parse(CPi), APosition);
  end
  else if LBuiltin <> bfIf then
  begin
    Emit(TCode.mcBuiltin, APosition, Ord(LBuiltin), LCount);
    Cover(APosition);
  end;
end;

procedure TMathParser.Parse;
begin
  NextToken;
  if FToken.Kind = tkEnd then
  begin
    Fail(mkSyntax, 1, MathText(@SMathEmpty));
  end;

  ParseExpression(prOr);
  if FToken.Kind <> tkEnd then
  begin
    FailUnexpected;
  end;

  SetLength(FTarget.FCode, FCodeCount);
  SetLength(FTarget.FConstants, FConstantCount);
end;

{$ENDREGION}

{$REGION '계산'}

function OfBoolean(AValue: Boolean): TDecimal;
begin
  Result := if AValue then 1 else 0;
end;

procedure FailDomain(APosition: Integer; const AName: string; const AValue: TDecimal);
begin
  raise EMathExpression.CreateAt(mkDomain, APosition, MathText(@SMathDomain, [AName, Snippet(AValue.ToString)]));
end;

procedure FailTooBig(APosition: Integer);
begin
  raise EMathExpression.CreateAt(mkTooBig, APosition, MathText(@SMathTooBig));
end;

procedure FailZeroDivide(APosition: Integer);
begin
  raise EMathExpression.CreateAt(mkZeroDivide, APosition, MathText(@SMathZeroDivide));
end;

function RaisePower(const ABase, AExponent: TDecimal; APosition: Integer): TDecimal;
var
  LWhole: Int64;
begin
  if ABase.IsZero and AExponent.IsNegative then
  begin
    FailZeroDivide(APosition);
  end;

  if AExponent.TryToInt64(LWhole) and (Abs(LWhole) <= MaxInt) then
  begin
    Exit(ABase.Power(Integer(LWhole)));
  end;

  if ABase.IsZero then
  begin
    Exit(0);
  end;

  if AExponent.Decimals = 0 then
  begin
    FailTooBig(APosition);
  end;

  if ABase.IsNegative then
  begin
    raise EMathExpression.CreateAt(mkDomain, APosition, MathText(@SMathPowerDomain));
  end;

  var LPower := AExponent.ToDouble * Ln(ABase.ToDouble);
  if LPower > CMaxExponential then
  begin
    FailTooBig(APosition);
  end;

  Result := TDecimal.FromDouble(System.Math.Power(ABase.ToDouble, AExponent.ToDouble));
end;

{ e 의 거듭제곱. System.Exp 는 유효 숫자 11~14자리까지만 맞는 값이 있어(Exp(-3.3) 의 상대 오차 3.5E-12) 15자리를
  지키지 못한다. System.Math.Power 는 마지막 자리까지 맞으므로 그것으로 구하고, e 를 Double 로 줄인 오차를 되돌린다 }
function Exponential(AValue: Double): Double;
const
  CEuler = 2.718281828459045;
  CEulerError = 5.3189E-17;
begin
  Result := System.Math.Power(CEuler, AValue) * (1 + AValue * CEulerError);
end;

{ Double 을 거치는 함수 }
function CallFloat(ABuiltin: TBuiltin; const AArgument: TDecimal; APosition: Integer): TDecimal;
begin
  var LName := CBuiltins[ABuiltin].Name;
  var LInput := AArgument.ToDouble;
  var LOutput := 0.0;

  case ABuiltin of
    bfSqrt:
      begin
        if AArgument.IsNegative then
        begin
          FailDomain(APosition, LName, AArgument);
        end;

        LOutput := Sqrt(LInput);
      end;

    bfExp:
      begin
        if LInput > CMaxExponential then
        begin
          FailTooBig(APosition);
        end;

        LOutput := if LInput < -CMaxExponential then 0.0 else Exponential(LInput);
      end;

    bfLn, bfLog:
      begin
        { ToDouble 은 아주 작은 값을 0 으로 만든다 }
        if LInput <= 0 then
        begin
          FailDomain(APosition, LName, AArgument);
        end;

        LOutput := if ABuiltin = bfLn then Ln(LInput) else Log10(LInput);
      end;

    bfAsin, bfAcos:
      begin
        if Abs(LInput) > 1 then
        begin
          FailDomain(APosition, LName, AArgument);
        end;

        LOutput := if ABuiltin = bfAsin then ArcSin(LInput) else ArcCos(LInput);
      end;

    bfAtan:
      LOutput := ArcTan(LInput);
  else
    if Abs(LInput) > CMaxAngle then
    begin
      FailDomain(APosition, LName, AArgument);
    end;

    case ABuiltin of
      bfSin:
        LOutput := Sin(LInput);

      bfCos:
        LOutput := Cos(LInput);

      bfTan:
        LOutput := Tan(LInput);
    end;
  end;

  Result := TDecimal.FromDouble(LOutput);
end;

{ 단수 처리의 방식. 셈은 TDecimal.Round 와 RoundToMultiple 이, 과정의 규칙(TMathStep.Rule)은 TRoundingRule 이 이것으로 한다 }
function RoundingMode(ABuiltin: TBuiltin): TDecimalRounding;
begin
  case ABuiltin of
    bfRoundUp, bfMRoundUp:
      Result := drUp;

    bfRoundDown, bfMRoundDown, bfTrunc:
      Result := drDown;

    bfCeil, bfCeiling:
      Result := drCeiling;

    bfFloor:
      Result := drFloor;
  else
    Result := drHalfUp;
  end;
end;

function RoundingRule(ABuiltin: TBuiltin; const AArguments: TArray<TDecimal>): TRoundingRule;
begin
  var LGiven := Length(AArguments) > 1;

  if ABuiltin in CDigitRoundings then
  begin
    Exit(TRoundingRule.Decimals(if LGiven then Integer(AArguments[1].ToInt64) else 0, RoundingMode(ABuiltin)));
  end;

  Result := TRoundingRule.Create(if LGiven then AArguments[1] else TDecimal(1), RoundingMode(ABuiltin));
end;

function CallBuiltin(ABuiltin: TBuiltin; const AStack: TArray<TDecimal>; AFirst, ACount, APosition: Integer): TDecimal;

  function RoundToDigits: TDecimal;
  var
    LDigits: Int64;
  begin
    LDigits := 0;
    if (ACount = 2) and (AStack[AFirst + 1].Decimals > 0) then
    begin
      raise EMathExpression.CreateAt(mkDomain, APosition, MathText(@SMathDigitsNotWhole, [CBuiltins[ABuiltin].Name]));
    end;

    if (ACount = 2) and (not AStack[AFirst + 1].TryToInt64(LDigits) or (Abs(LDigits) > CMaxRoundDigits)) then
    begin
      FailDomain(APosition, CBuiltins[ABuiltin].Name, AStack[AFirst + 1]);
    end;

    Result := AStack[AFirst].Round(Integer(LDigits), RoundingMode(ABuiltin));
  end;

  function RoundToUnit: TDecimal;
  begin
    var LUnit: TDecimal := 1;
    if ACount = 2 then
    begin
      LUnit := AStack[AFirst + 1];
    end;

    if LUnit.IsZero or LUnit.IsNegative then
    begin
      FailDomain(APosition, CBuiltins[ABuiltin].Name, LUnit);
    end;

    Result := AStack[AFirst].RoundToMultiple(LUnit, RoundingMode(ABuiltin));
  end;

begin
  Result := AStack[AFirst];

  case ABuiltin of
    bfAbs:
      Result := Result.Abs;

    bfSign:
      Result := TDecimal.Compare(Result, 0);

    bfRound, bfRoundUp, bfRoundDown, bfTrunc:
      Result := RoundToDigits;

    bfMRound, bfMRoundUp, bfMRoundDown, bfCeil, bfCeiling, bfFloor:
      Result := RoundToUnit;

    bfSum, bfAvg:
      begin
        for var I := 1 to ACount - 1 do
        begin
          Result := Result + AStack[AFirst + I];
        end;

        if ABuiltin = bfAvg then
        begin
          Result := Result / ACount;
        end;
      end;

    bfMin, bfMax:
      for var I := 1 to ACount - 1 do
      begin
        if (TDecimal.Compare(AStack[AFirst + I], Result) < 0) = (ABuiltin = bfMin) then
        begin
          Result := AStack[AFirst + I];
        end;
      end;

    bfPower:
      Result := RaisePower(Result, AStack[AFirst + 1], APosition);

    bfLog:
      if ACount = 1 then
      begin
        Result := CallFloat(bfLog, Result, APosition);
      end
      else
      begin
        var LBase := AStack[AFirst + 1].ToDouble;
        if (LBase <= 0) or (LBase = 1) then
        begin
          FailDomain(APosition, CBuiltins[bfLog].Name, AStack[AFirst + 1]);
        end;

        if Result.ToDouble <= 0 then
        begin
          FailDomain(APosition, CBuiltins[bfLog].Name, Result);
        end;

        Result := TDecimal.FromDouble(Ln(Result.ToDouble) / Ln(LBase));
      end;
  else
    Result := CallFloat(ABuiltin, Result, APosition);
  end;
end;

type
  { 계산의 단계를 모은다. Explain 만 만든다 }
  TMathTracer = class
  private type
    TCode = TMathExpression.TCode;
  private
    FOwner: TMathExpression;
    FSteps: TArray<TMathStep>;
    FCount: Integer;
    { 변수마다 마지막으로 적은 단계의 번호 + 1 }
    FSeen: TArray<Integer>;
    FPending: TMathStep;

    procedure Add(const AStep: TMathStep);
    function  IsExact(const AInstruction: TMathExpression.TInstruction): Boolean;
    function  NewStep(const AInstruction: TMathExpression.TInstruction): TMathStep;
  public
    constructor Create(AOwner: TMathExpression);
    { 셈하기 전에: 들어갈 값을 떠 둔다 }
    procedure Prepare(const AInstruction: TMathExpression.TInstruction; const AStack: TArray<TDecimal>; ATop: Integer);
    procedure Finish(const AInstruction: TMathExpression.TInstruction; const AValue: TDecimal);
    { and, or, IF 의 갈림: 결과만 }
    procedure Decide(const AInstruction: TMathExpression.TInstruction; const AValue: TDecimal);
    function  Steps: TArray<TMathStep>;
  end;

constructor TMathTracer.Create(AOwner: TMathExpression);
begin
  inherited Create;
  FOwner := AOwner;
  SetLength(FSeen, Length(AOwner.FVariables));
end;

procedure TMathTracer.Add(const AStep: TMathStep);
begin
  if FCount = Length(FSteps) then
  begin
    SetLength(FSteps, FCount * 2 + 16);
  end;

  FSteps[FCount] := AStep;
  Inc(FCount);
end;

function TMathTracer.Steps: TArray<TMathStep>;
begin
  Result := Copy(FSteps, 0, FCount);
end;

function TMathTracer.NewStep(const AInstruction: TMathExpression.TInstruction): TMathStep;
const
  CNames: array[TCode] of string = ('', '', '-', 'not', '+', '-', '+%', '-%', '*', '/', 'div', 'mod', '^',
    '=', '<>', '<', '<=', '>', '>=', '', 'and', 'or', '', 'IF', '', '');
begin
  Result := Default(TMathStep);
  Result.Kind := skOperator;
  Result.Name := CNames[AInstruction.Code];
  Result.Position := AInstruction.Position;
  Result.Source := Copy(FOwner.FSource, AInstruction.SourceStart, AInstruction.SourceEnd - AInstruction.SourceStart + 1);
  Result.IsExact := True;

  case AInstruction.Code of
    TCode.mcVariable:
      begin
        Result.Kind := skVariable;
        Result.Name := FOwner.FVariables[AInstruction.Target].Name;
        Result.Source := Result.Name;
      end;

    TCode.mcBuiltin:
      begin
        Result.Kind := if TBuiltin(AInstruction.Target) in CRoundings then skRounding else skFunction;
        Result.Name := CBuiltins[TBuiltin(AInstruction.Target)].Name;
      end;

    TCode.mcUser:
      begin
        Result.Kind := skFunction;
        Result.Name := FOwner.FFunctions[AInstruction.Target].Name;
      end;

    TCode.mcTruth:
      Result.Name := if AInstruction.Target = Ord(prOr) then 'or' else 'and';

    TCode.mcJumpIfZero:
      begin
        Result.Kind := skChoice;
        Result.Source := Result.Source + ')';
      end;
  end;
end;

procedure TMathTracer.Prepare(const AInstruction: TMathExpression.TInstruction; const AStack: TArray<TDecimal>;
  ATop: Integer);
begin
  var LCount := 0;

  case AInstruction.Code of
    TCode.mcNumber, TCode.mcVariable, TCode.mcTruth, TCode.mcAndTest, TCode.mcOrTest, TCode.mcJump, TCode.mcJumpIfZero:
      Exit;

    TCode.mcNegate, TCode.mcNot:
      LCount := 1;

    TCode.mcBuiltin, TCode.mcUser:
      LCount := AInstruction.ArgumentCount;
  else
    LCount := 2;
  end;

  FPending := NewStep(AInstruction);
  FPending.Arguments := Copy(AStack, ATop - LCount + 1, LCount);
end;

function TMathTracer.IsExact(const AInstruction: TMathExpression.TInstruction): Boolean;
begin
  var LValue := FPending.Value;
  Result := True;

  { 유효 숫자 200자리를 채운 값은 반올림한 것일 수 있다 }
  if LValue.SignificantDigits >= CMaxNumberDigits then
  begin
    Exit(False);
  end;

  if FPending.Kind = skRounding then
  begin
    Exit(LValue = FPending.Arguments[0]);
  end;

  if AInstruction.Code = TCode.mcDivide then
  begin
    Exit(LValue * FPending.Arguments[1] = FPending.Arguments[0]);
  end;

  if (AInstruction.Code = TCode.mcPower)
    or ((AInstruction.Code = TCode.mcBuiltin) and (TBuiltin(AInstruction.Target) = bfPower)) then
  begin
    var LExponent := FPending.Arguments[1];
    if LExponent.Decimals > 0 then
    begin
      Exit(False);
    end;

    Exit(not LExponent.IsNegative
      or (FPending.Arguments[0].Power(-Integer(LExponent.ToInt64)) * LValue = 1));
  end;

  if AInstruction.Code <> TCode.mcBuiltin then
  begin
    Exit;
  end;

  if TBuiltin(AInstruction.Target) = bfAvg then
  begin
    var LSum: TDecimal := 0;
    for var LArgument in FPending.Arguments do
    begin
      LSum := LSum + LArgument;
    end;

    Exit(LValue * Length(FPending.Arguments) = LSum);
  end;

  Result := not (TBuiltin(AInstruction.Target) in CFloats);
end;

procedure TMathTracer.Finish(const AInstruction: TMathExpression.TInstruction; const AValue: TDecimal);
begin
  case AInstruction.Code of
    TCode.mcNumber, TCode.mcAndTest, TCode.mcOrTest, TCode.mcJump, TCode.mcJumpIfZero:
      Exit;

    TCode.mcTruth:
      begin
        Decide(AInstruction, AValue);
        Exit;
      end;

    TCode.mcVariable:
      begin
        var LSeen := FSeen[AInstruction.Target];
        if (LSeen > 0) and (FSteps[LSeen - 1].Value = AValue) then
        begin
          Exit;
        end;

        FPending := NewStep(AInstruction);
        FSeen[AInstruction.Target] := FCount + 1;
      end;
  end;

  FPending.Value := AValue;
  if FPending.Kind = skRounding then
  begin
    FPending.Rule := RoundingRule(TBuiltin(AInstruction.Target), FPending.Arguments);
  end;

  FPending.IsExact := (AInstruction.Code = TCode.mcVariable) or IsExact(AInstruction);
  Add(FPending);
end;

procedure TMathTracer.Decide(const AInstruction: TMathExpression.TInstruction; const AValue: TDecimal);
begin
  var LStep := NewStep(AInstruction);
  LStep.Value := AValue;
  Add(LStep);
end;

function TMathStep.GetDifference: TDecimal;
begin
  Result := 0;
  if Kind = skRounding then
  begin
    Result := Value - Arguments[0];
  end;
end;

function TMathStep.Describe(APoint, AGroup, ASeparator: Char): string;

  function Number(const AValue: TDecimal): string;
  begin
    Result := AValue.ToText(0, APoint, AGroup);
  end;

  function IsLogical: Boolean;
  begin
    Result := (Kind = skChoice) or ((Kind = skOperator) and ((Name = '=') or (Name = '<>') or (Name = '<') or (Name = '<=')
      or (Name = '>') or (Name = '>=') or (Name = 'and') or (Name = 'or') or (Name = 'not')));
  end;

  { 연산자 옆의 값: 음수는 괄호에 }
  function Operand(AIndex: Integer): string;
  begin
    Result := Number(Arguments[AIndex]);
    if Arguments[AIndex].IsNegative then
    begin
      Result := '(' + Result + ')';
    end;
  end;

begin
  var LFilled := '';

  if Kind in [skFunction, skRounding] then
  begin
    for var LArgument in Arguments do
    begin
      LFilled := LFilled + (if LFilled = '' then '' else ASeparator + ' ') + Number(LArgument);
    end;

    LFilled := Name + '(' + LFilled + ')';
  end
  else if Length(Arguments) = 1 then
  begin
    LFilled := (if Name = '-' then '-' else Name + ' ') + Operand(0);
  end
  else if (Name = '+%') or (Name = '-%') then
  begin
    LFilled := Operand(0) + ' ' + Name[1] + ' ' + Operand(0) + ' * ' + Operand(1);
  end
  else if Length(Arguments) = 2 then
  begin
    LFilled := Operand(0) + ' ' + Name + ' ' + Operand(1);
  end;

  { 비교에 든 = 와 헷갈리지 않게, 참거짓의 단계는 화살표로 잇는다 }
  var LEqual := if IsLogical then ' → ' else ' = ';

  Result := Source;
  if (LFilled <> '') and (LFilled.Replace(' ', '') <> Source.Replace(' ', '')) and (LFilled <> Number(Value)) then
  begin
    Result := Result + LEqual + LFilled;
  end;

  { 단수 처리는 일부러 바꾼 값이라 어림값이 아니다 }
  Result := Result + (if IsExact or (Kind = skRounding) then LEqual else ' ≈ ') + Number(Value);
end;

function TMathStep.ToString: string;
begin
  Result := Describe('.', #0, ',');
end;

function TMathStep.ToText(const AFormat: TFormatSettings): string;
begin
  var LGroup := if AFormat.ThousandSeparator = AFormat.DecimalSeparator then #0 else AFormat.ThousandSeparator;
  Result := Describe(AFormat.DecimalSeparator, LGroup,
    if (LGroup = ',') or (AFormat.DecimalSeparator = ',') then ';' else ',');
end;

function TMathExpression.Run(const AQuery: TMathVariableQuery; AUseValues: Boolean; ATracer: TObject): TDecimal;
var
  LTracer: TMathTracer absolute ATracer;
  LStack: TArray<TDecimal>;
begin
  { 계산하는 상태는 모두 여기에 있다. 식 객체는 읽기만 한다 }
  SetLength(LStack, FStackSize);
  var LTop := -1;
  var LAt := 0;
  { 애플리케이션의 코드가 낸 예외는 바꾸지 않는다 }
  var LInUserCode := False;

  try
    while LAt < Length(FCode) do
    begin
      var LCode := FCode[LAt].Code;
      var LTarget := FCode[LAt].Target;

      if LTracer <> nil then
      begin
        LTracer.Prepare(FCode[LAt], LStack, LTop);
      end;

      case LCode of
        mcNumber:
          begin
            Inc(LTop);
            LStack[LTop] := FConstants[LTarget];
          end;

        mcVariable:
          begin
            Inc(LTop);

            if AUseValues and FVariables[LTarget].HasValue then
            begin
              LStack[LTop] := FVariables[LTarget].Value;
            end
            else
            begin
              LInUserCode := True;
              var LFound := Assigned(AQuery) and AQuery(FVariables[LTarget].Name, LStack[LTop]);
              LInUserCode := False;

              if not LFound then
              begin
                raise EMathExpression.CreateAt(mkNoValue, FCode[LAt].Position,
                  MathText(@SMathNoValue, [Snippet(FVariables[LTarget].Name)]));
              end;
            end;
          end;

        mcNegate:
          LStack[LTop] := -LStack[LTop];

        mcNot:
          LStack[LTop] := OfBoolean(LStack[LTop].IsZero);

        mcTruth:
          LStack[LTop] := OfBoolean(not LStack[LTop].IsZero);

        mcAndTest, mcOrTest:
          if LStack[LTop].IsZero = (LCode = mcAndTest) then
          begin
            LStack[LTop] := OfBoolean(LCode = mcOrTest);
            if LTracer <> nil then
            begin
              LTracer.Decide(FCode[LAt], LStack[LTop]);
            end;

            LAt := LTarget;
            Continue;
          end
          else
          begin
            Dec(LTop);
          end;

        mcJump:
          begin
            LAt := LTarget;
            Continue;
          end;

        mcJumpIfZero:
          begin
            Dec(LTop);
            if LTracer <> nil then
            begin
              LTracer.Decide(FCode[LAt], LStack[LTop + 1]);
            end;

            if LStack[LTop + 1].IsZero then
            begin
              LAt := LTarget;
              Continue;
            end;
          end;

        mcBuiltin:
          begin
            LTop := LTop - FCode[LAt].ArgumentCount + 1;
            LStack[LTop] := CallBuiltin(TBuiltin(LTarget), LStack, LTop, FCode[LAt].ArgumentCount, FCode[LAt].Position);
          end;

        mcUser:
          begin
            var LArguments := Copy(LStack, LTop - FCode[LAt].ArgumentCount + 1, FCode[LAt].ArgumentCount);
            LTop := LTop - FCode[LAt].ArgumentCount + 1;
            LInUserCode := True;
            LStack[LTop] := FFunctions[LTarget].Call(LArguments);
            LInUserCode := False;
          end;
      else
        Dec(LTop);

        case LCode of
          mcAdd:
            LStack[LTop] := LStack[LTop] + LStack[LTop + 1];

          mcSubtract:
            LStack[LTop] := LStack[LTop] - LStack[LTop + 1];

          mcAddPercent:
            LStack[LTop] := LStack[LTop] + LStack[LTop] * LStack[LTop + 1];

          mcSubtractPercent:
            LStack[LTop] := LStack[LTop] - LStack[LTop] * LStack[LTop + 1];

          mcMultiply:
            LStack[LTop] := LStack[LTop] * LStack[LTop + 1];

          mcDivide:
            LStack[LTop] := LStack[LTop] / LStack[LTop + 1];

          mcIntDivide:
            LStack[LTop] := LStack[LTop] div LStack[LTop + 1];

          mcModulus:
            LStack[LTop] := LStack[LTop] mod LStack[LTop + 1];

          mcPower:
            LStack[LTop] := RaisePower(LStack[LTop], LStack[LTop + 1], FCode[LAt].Position);

          mcEqual:
            LStack[LTop] := OfBoolean(LStack[LTop] = LStack[LTop + 1]);

          mcNotEqual:
            LStack[LTop] := OfBoolean(LStack[LTop] <> LStack[LTop + 1]);

          mcLess:
            LStack[LTop] := OfBoolean(LStack[LTop] < LStack[LTop + 1]);

          mcLessEqual:
            LStack[LTop] := OfBoolean(LStack[LTop] <= LStack[LTop + 1]);

          mcGreater:
            LStack[LTop] := OfBoolean(LStack[LTop] > LStack[LTop + 1]);

          mcGreaterEqual:
            LStack[LTop] := OfBoolean(LStack[LTop] >= LStack[LTop + 1]);
        end;
      end;

      if (LTracer <> nil) and (LTop >= 0) then
      begin
        LTracer.Finish(FCode[LAt], LStack[LTop]);
      end;

      Inc(LAt);
    end;
  except
    on E: EMathExpression do
    begin
      { 자리를 모르는 오류는 사용자 함수나 콜백의 것이다 }
      if E.Position > 0 then
      begin
        raise;
      end;

      raise EMathExpression.CreateAt(E.Kind, FCode[LAt].Position, E.Message);
    end;

    on E: Exception do
    begin
      if LInUserCode then
      begin
        raise;
      end;

      if E is EZeroDivide then
      begin
        FailZeroDivide(FCode[LAt].Position);
      end;

      if (E is EMathError) or (E is ERangeError) then
      begin
        FailTooBig(FCode[LAt].Position);
      end;

      raise;
    end;
  end;

  Result := LStack[0];
end;

{$ENDREGION}

{$REGION 'TMathExpression'}

constructor TMathExpression.Create(const AText: string; AOptions: TMathOptions; AFunctions: TMathFunctions);
begin
  inherited Create;
  Build(AText, Default(TFormatSettings), False, AOptions, AFunctions);
end;

constructor TMathExpression.Create(const AText: string; const AFormat: TFormatSettings; AOptions: TMathOptions;
  AFunctions: TMathFunctions);
begin
  inherited Create;
  Build(AText, AFormat, True, AOptions, AFunctions);
end;

destructor TMathExpression.Destroy;
begin
  FVariableMap.Free;
  inherited;
end;

procedure TMathExpression.Build(const AText: string; const AFormat: TFormatSettings; AIsLocal: Boolean;
  AOptions: TMathOptions; AFunctions: TMathFunctions);
begin
  FSource := AText;
  FVariableMap := TDictionary<string, Integer>.Create;

  var LParser := TMathParser.Create(Self, AText, AFormat, AIsLocal, AOptions, AFunctions);
  try
    LParser.Parse;
  finally
    LParser.Free;
  end;
end;

function TMathExpression.Calculate(const AQuery: TMathVariableQuery): TDecimal;
begin
  Result := Run(AQuery, False);
end;

function TMathExpression.RunWithSteps(const AQuery: TMathVariableQuery; AUseValues: Boolean;
  out ASteps: TArray<TMathStep>): TDecimal;
begin
  ASteps := nil;

  var LTracer := TMathTracer.Create(Self);
  try
    Result := Run(AQuery, AUseValues, LTracer);
  finally
    ASteps := LTracer.Steps;
    LTracer.Free;
  end;
end;

function TMathExpression.Explain(out ASteps: TArray<TMathStep>): TDecimal;
begin
  Result := RunWithSteps(FOnVariable, True, ASteps);
end;

function TMathExpression.Explain(const AQuery: TMathVariableQuery; out ASteps: TArray<TMathStep>): TDecimal;
begin
  Result := RunWithSteps(AQuery, False, ASteps);
end;

procedure TMathExpression.ClearValues;
begin
  for var I := 0 to High(FVariables) do
  begin
    FVariables[I].HasValue := False;
    FVariables[I].Value := 0;
  end;
end;

class function TMathExpression.Evaluate(const AText: string; AOptions: TMathOptions): TDecimal;
begin
  var LExpression := TMathExpression.Create(AText, AOptions);
  try
    Result := LExpression.Value;
  finally
    LExpression.Free;
  end;
end;

class function TMathExpression.Evaluate(const AText: string; const AFormat: TFormatSettings;
  AOptions: TMathOptions): TDecimal;
begin
  var LExpression := TMathExpression.Create(AText, AFormat, AOptions);
  try
    Result := LExpression.Value;
  finally
    LExpression.Free;
  end;
end;

class function TMathExpression.TryEvaluate(const AText: string; out AValue: TDecimal; out AError: string;
  AOptions: TMathOptions): Boolean;
begin
  AValue := 0;
  AError := '';

  try
    AValue := Evaluate(AText, AOptions);
    Result := True;
  except
    on E: EMathExpression do
    begin
      AError := E.Message;
      Result := False;
    end;
  end;
end;

class function TMathExpression.TryEvaluate(const AText: string; const AFormat: TFormatSettings; out AValue: TDecimal;
  out AError: string; AOptions: TMathOptions): Boolean;
var
  LError: TMathError;
begin
  Result := TryEvaluate(AText, AFormat, AValue, LError, AOptions);
  AError := LError.Text;
end;

class function TMathExpression.TryEvaluate(const AText: string; const AFormat: TFormatSettings; out AValue: TDecimal;
  out AError: TMathError; AOptions: TMathOptions): Boolean;
begin
  AValue := 0;
  AError := Default(TMathError);

  try
    AValue := Evaluate(AText, AFormat, AOptions);
    Result := True;
  except
    on E: EMathExpression do
    begin
      AError.Kind := E.Kind;
      AError.Position := E.Position;
      AError.Text := E.Message;
      Result := False;
    end;
  end;
end;

function TMathExpression.TryGetValue(out AValue: TDecimal; out AError: string): Boolean;
begin
  AValue := 0;
  AError := '';

  try
    AValue := Value;
    Result := True;
  except
    on E: EMathExpression do
    begin
      AError := E.Message;
      Result := False;
    end;
  end;
end;

function TMathExpression.GetAsCurrency: Currency;
begin
  Result := Value.ToCurrency;
end;

function TMathExpression.GetAsFloat: Double;
begin
  Result := Value.ToDouble;
end;

function TMathExpression.GetAsInteger: Int64;
begin
  Result := Value.ToInt64;
end;

function TMathExpression.GetItem(const AName: string): TDecimal;
begin
  var LSlot := 0;
  if not FVariableMap.TryGetValue(FoldName(AName), LSlot) or not FVariables[LSlot].HasValue then
  begin
    raise EMathExpression.CreateAt(mkNoValue, 0, MathText(@SMathNoValue, [AName]));
  end;

  Result := FVariables[LSlot].Value;
end;

procedure TMathExpression.SetItem(const AName: string; const AValue: TDecimal);
begin
  var LSlot := 0;
  if FVariableMap.TryGetValue(FoldName(AName), LSlot) then
  begin
    FVariables[LSlot].Value := AValue;
    FVariables[LSlot].HasValue := True;
  end;
end;

function TMathExpression.GetValue: TDecimal;
begin
  Result := Run(FOnVariable, True);
end;

function TMathExpression.GetVariables: TArray<string>;
begin
  SetLength(Result, Length(FVariables));

  for var I := 0 to High(FVariables) do
  begin
    Result[I] := FVariables[I].Name;
  end;
end;

function TMathExpression.HasVariable(const AName: string): Boolean;
begin
  Result := FVariableMap.ContainsKey(FoldName(AName));
end;

{$ENDREGION}

initialization

finalization
  if MathStringsRegistered then
  begin
    UnregisterLangStrings(MathResStrings);
  end;

end.
