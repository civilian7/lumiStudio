/// <summary>
///   사람이 적은 수식을 계산하는 <see cref="TMathExpression"/>.
/// </summary>
/// <remarks>
///   셈은 십진(<see cref="TDecimal"/>)이라 <c>0.1 + 0.2</c> 는 정확히 0.3 입니다. <c>SQRT</c>, <c>SIN</c> 처럼 십진으로
///   끝나지 않는 함수만 <c>Double</c> 을 거쳐 유효 숫자 15자리로 돌아옵니다.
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
  /// <summary>식의 길이 한도(글자).</summary>
  MathMaxLength = 4096;
  /// <summary>괄호, 함수, 부호, <c>not</c>, <c>^</c> 가 겹치는 깊이의 한도.</summary>
  MathMaxNesting = 100;
  /// <summary><see cref="TMathFunctions.Add"/> 의 최대 인수 개수로 주면 몇 개든 받는다.</summary>
  MathAnyCount = -1;

type
  /// <summary>무엇이 잘못되었는지의 갈래.</summary>
  TMathErrorKind = (
    /// <summary>사용자 함수나 콜백이 낸 오류.</summary>
    mkOther,
    /// <summary>문법에 맞지 않는 글.</summary>
    mkSyntax,
    /// <summary>숫자의 모양이 틀렸거나 쉼표의 뜻을 정할 수 없다.</summary>
    mkNumber,
    /// <summary>없는 함수.</summary>
    mkFunction,
    /// <summary>인수의 개수.</summary>
    mkArguments,
    /// <summary>값이 없는 변수.</summary>
    mkNoValue,
    mkZeroDivide,
    /// <summary>너무 큰 값.</summary>
    mkTooBig,
    /// <summary>함수가 받을 수 없는 값: <c>SQRT(-1)</c>.</summary>
    mkDomain,
    /// <summary>길이나 깊이의 한도를 넘은 식.</summary>
    mkLimit);

  /// <summary>수식의 오류. <c>Message</c> 에 무엇이 몇 번째 글자에서 틀렸는지 들어 있습니다.</summary>
  EMathExpression = class(Exception)
  private
    FKind: TMathErrorKind;
    FPosition: Integer;
    FReason: string;
  public
    constructor CreateAt(AKind: TMathErrorKind; APosition: Integer; const AReason: string);
    property Kind: TMathErrorKind read FKind;
    /// <summary>틀린 자리(첫 글자가 1). 0 이면 자리가 없다.</summary>
    property Position: Integer read FPosition;
    /// <summary>자리를 붙이지 않은 문구.</summary>
    property Reason: string read FReason;
  end;

  /// <summary><see cref="TMathExpression.TryEvaluate"/> 가 돌려주는 오류.</summary>
  TMathError = record
    Kind: TMathErrorKind;
    /// <summary>틀린 자리(첫 글자가 1).</summary>
    Position: Integer;
    /// <summary>자리까지 적힌 문구.</summary>
    Text: string;
  end;

  TMathOption = (
    /// <summary><c>1200 + 10%</c> 를 수학대로 1200.1 로 봅니다. 없으면 계산기처럼 1320 입니다.</summary>
    moPlainPercent);
  TMathOptions = set of TMathOption;

  TMathFunction = reference to function(const AArguments: TArray<TDecimal>): TDecimal;
  /// <summary>변수의 값을 묻는 콜백. 값이 없으면 False.</summary>
  /// <param name="AName">식에 처음 적힌 그대로의 이름.</param>
  TMathVariableQuery = reference to function(const AName: string; out AValue: TDecimal): Boolean;

  TMathStepKind = (
    /// <summary>변수의 값. 처음 쓰일 때와 값이 달라졌을 때 한 번씩.</summary>
    skVariable,
    skOperator,
    skFunction,
    /// <summary>단수 처리: <c>ROUND</c>, <c>ROUNDUP</c>, <c>ROUNDDOWN</c>, <c>TRUNC</c>, <c>CEIL</c>, <c>FLOOR</c>, <c>MROUND</c> 들.</summary>
    skRounding,
    /// <summary><c>IF</c> 의 조건. 값이 0 이 아니면 참 쪽을 계산했다.</summary>
    skChoice);

  /// <summary>계산의 한 단계. <see cref="TMathExpression.Explain"/> 이 계산한 차례대로 돌려줍니다.</summary>
  TMathStep = record
  private
    function  Describe(APoint, AGroup, ASeparator: Char): string;
    function  GetDifference: TDecimal;
  public
    Kind: TMathStepKind;
    /// <summary>변수나 함수의 이름, 또는 연산자. 왼쪽 값의 비율을 더하고 빼는 것은 <c>+%</c> 와 <c>-%</c>.</summary>
    Name: string;
    /// <summary>오류의 자리와 같은 자리: 연산자나 이름의 첫 글자(1부터).</summary>
    Position: Integer;
    /// <summary>식에 적힌 그대로의 부분: <c>price * qty</c>.</summary>
    Source: string;
    /// <summary>셈에 들어간 값. 변수, <c>and</c>, <c>or</c>, <c>IF</c> 에는 없습니다.</summary>
    Arguments: TArray<TDecimal>;
    /// <summary>나온 값.</summary>
    Value: TDecimal;
    /// <summary>이 단계에서 자릿수를 잃지 않았는지. 단수 처리가 값을 바꿨거나, 나누어떨어지지 않았거나, <c>Double</c> 을
    ///   거친 함수면 False. 사용자 함수는 알 수 없어 True 입니다.</summary>
    IsExact: Boolean;
    /// <summary>단수 처리의 단위와 방식: <c>ROUNDDOWN(x, -1)</c> 은 <c>10 Down</c>. 다른 단계에서는 채우지 않은 규칙입니다.</summary>
    Rule: TRoundingRule;
    /// <summary>한 줄로: <c>price * qty = 1234.5 * 3 = 3703.5</c>. 어림값 앞에는 <c>=</c> 대신 <c>≈</c> 가 오고,
    ///   비교와 <c>IF</c> 는 <c>→</c> 로 잇습니다: <c>qty &gt; 5 → 3 &gt; 5 → 0</c>.</summary>
    function  ToString: string;
    /// <summary>값을 <paramref name="AFormat"/> 의 소수점과 천 단위 기호로 적습니다.</summary>
    function  ToText(const AFormat: TFormatSettings): string;
    /// <summary>단수 처리로 바뀐 만큼(뒤 - 앞). 다른 단계는 0.</summary>
    property Difference: TDecimal read GetDifference;
  end;

  /// <summary>애플리케이션이 더하는 함수의 모음. 식을 만들 때 넘깁니다.</summary>
  /// <remarks>식은 만들 때 필요한 함수를 가져가므로, 만든 뒤에는 모음을 해제해도 됩니다.</remarks>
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
    /// <summary>함수를 더합니다. 같은 이름이 있으면 바꿉니다.</summary>
    /// <param name="AName">이름. 대소문자를 가리지 않습니다.</param>
    /// <param name="AMinCount">인수의 최소 개수.</param>
    /// <param name="AMaxCount">최대 개수. <see cref="MathAnyCount"/> 면 한도가 없습니다.</param>
    /// <param name="AFunction">값을 구하는 코드. <c>EMathExpression.Create</c> 로 낸 예외에는 식의 자리가 붙습니다.</param>
    /// <exception cref="EMathExpression">이름으로 쓸 수 없거나 원래 있는 함수일 때, 개수가 맞지 않을 때.</exception>
    procedure Add(const AName: string; AMinCount, AMaxCount: Integer; const AFunction: TMathFunction);
  end;

  /// <summary>한 번 풀어 두고 변수만 바꿔 여러 번 계산하는 수식.</summary>
  /// <remarks>
  ///   <para><b>연산자</b>(약한 것부터): <c>or</c>, <c>and</c>, <c>not</c>, 비교(<c>= &lt;&gt; &lt; &lt;= &gt; &gt;=</c>),
  ///   <c>+ -</c>, <c>* / div mod</c>, 부호, <c>^</c>, <c>%</c>. <c>^</c> 는 오른쪽부터 묶이고 부호보다 강해
  ///   <c>-2^2</c> 는 -4 입니다. 비교의 결과는 1 이나 0 이고, 0 이 아니면 참입니다.</para>
  ///   <para><b>백분율.</b> <c>10%</c> 는 0.1 입니다. 다만 더하기·빼기의 바로 오른쪽에 혼자 오면 왼쪽 값의 비율입니다:
  ///   <c>1200 + 10%</c> 는 1320, <c>1200 + (10%)</c> 와 <c>1200 + 10% * 1</c> 은 1200.1. <c>moPlainPercent</c> 로 끕니다.</para>
  ///   <para><b>나누기.</b> 자릿수는 <see cref="TDecimal"/> 을 따릅니다. <c>div</c> 는 몫을 0 쪽으로 버리고 <c>mod</c> 의 부호는
  ///   왼쪽을 따르며, 소수에도 됩니다: <c>7.5 mod 2</c> 는 1.5.</para>
  ///   <para><b>단수 처리.</b> <c>ROUND</c>, <c>ROUNDUP</c>, <c>ROUNDDOWN</c>, <c>TRUNC</c> 의 둘째 인수는 자릿수이고 방향은
  ///   엑셀과 같습니다: 음수에서도 <c>ROUND</c> 의 0.5 와 <c>ROUNDUP</c> 은 0 에서 먼 쪽, <c>ROUNDDOWN</c> 은 0 쪽입니다.
  ///   <c>MROUND</c>, <c>MROUNDUP</c>, <c>MROUNDDOWN</c> 은 같은 방향이고 둘째 인수가 단위입니다: 10원 미만 버림은
  ///   <c>ROUNDDOWN(x, -1)</c> 이나 <c>MROUNDDOWN(x, 10)</c>. <c>CEIL</c> 과 <c>FLOOR</c> 도 단위를 받고, 음수에서 큰 쪽과
  ///   작은 쪽으로 갑니다.</para>
  ///   <para><b>숫자 글.</b> 코드에 적는 식은 로캘과 상관없이 소수점이 <c>.</c>, 인수 구분이 <c>,</c> 입니다.
  ///   <c>TFormatSettings</c> 를 넘기면 그 소수점과 천 단위 기호로 읽고, 둘 중 하나가 쉼표이면 인수는 <c>;</c> 로만
  ///   나눕니다. <c>MAX(1,234)</c> 처럼 어느 쪽인지 알 수 없으면 오류입니다.</para>
  ///   <para><b>스레드.</b> 풀어 둔 식은 계산할 때 바뀌지 않습니다. <see cref="Calculate"/> 는 여러 스레드가 한 식으로 함께
  ///   불러도 되고, <see cref="Value"/> 도 그동안 변수를 바꾸지 않으면 그렇습니다. 콜백과 사용자 함수가 여러 스레드에서
  ///   불리는 것은 그 코드의 몫입니다.</para>
  /// </remarks>
  TMathExpression = class
  private type
    TCode = (mcNumber, mcVariable, mcNegate, mcNot, mcAdd, mcSubtract, mcAddPercent, mcSubtractPercent, mcMultiply,
      mcDivide, mcIntDivide, mcModulus, mcPower, mcEqual, mcNotEqual, mcLess, mcLessEqual, mcGreater, mcGreaterEqual,
      mcTruth, mcAndTest, mcOrTest, mcJump, mcJumpIfZero, mcBuiltin, mcUser);

    TInstruction = record
      Code: TCode;
      { 상수·변수·함수의 번호, 또는 건너뛸 자리 }
      Target: Integer;
      ArgumentCount: Integer;
      { 오류가 가리킬 글자 }
      Position: Integer;
      { 이 셈에 드는 식의 부분. Explain 이 쓴다 }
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
    { 대문자로 바꾼 이름 → FVariables 의 번호 }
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
    /// <summary>식을 풉니다. 숫자는 로캘과 상관없이 <c>1234.5</c> 꼴입니다.</summary>
    /// <exception cref="EMathExpression">식이 틀렸을 때.</exception>
    constructor Create(const AText: string; AOptions: TMathOptions = []; AFunctions: TMathFunctions = nil); overload;
    /// <summary>사용자가 친 식을 풉니다. 숫자는 <paramref name="AFormat"/> 의 소수점과 천 단위 기호로 읽습니다.</summary>
    /// <exception cref="EMathExpression">식이 틀렸을 때.</exception>
    constructor Create(const AText: string; const AFormat: TFormatSettings; AOptions: TMathOptions = [];
      AFunctions: TMathFunctions = nil); overload;
    destructor Destroy; override;

    /// <summary>식 하나를 바로 계산합니다: <c>TMathExpression.Evaluate('1200*3+10%')</c>.</summary>
    /// <exception cref="EMathExpression">식이 틀렸거나 계산할 수 없을 때.</exception>
    class function Evaluate(const AText: string; AOptions: TMathOptions = []): TDecimal; overload; static;
    /// <summary>사용자가 친 식을 바로 계산합니다.</summary>
    /// <exception cref="EMathExpression">식이 틀렸거나 계산할 수 없을 때.</exception>
    class function Evaluate(const AText: string; const AFormat: TFormatSettings; AOptions: TMathOptions = []): TDecimal;
      overload; static;
    /// <summary><see cref="Evaluate"/> 와 같고, 예외 대신 False 와 오류를 돌려줍니다. 실패하면 값은 0 입니다.</summary>
    class function TryEvaluate(const AText: string; out AValue: TDecimal; out AError: string;
      AOptions: TMathOptions = []): Boolean; overload; static;
    class function TryEvaluate(const AText: string; const AFormat: TFormatSettings; out AValue: TDecimal;
      out AError: string; AOptions: TMathOptions = []): Boolean; overload; static;
    /// <summary>오류의 갈래와 자리까지 받습니다.</summary>
    class function TryEvaluate(const AText: string; const AFormat: TFormatSettings; out AValue: TDecimal;
      out AError: TMathError; AOptions: TMathOptions = []): Boolean; overload; static;

    /// <summary>변수의 값을 콜백에만 물어 계산합니다. 식에 넣어 둔 값과 <see cref="OnVariable"/> 은 보지 않습니다.</summary>
    /// <remarks>식을 고치지 않으므로 여러 스레드가 함께 부를 수 있습니다.</remarks>
    /// <exception cref="EMathExpression">계산할 수 없을 때.</exception>
    function  Calculate(const AQuery: TMathVariableQuery): TDecimal;
    /// <summary>넣어 둔 변수의 값을 모두 지웁니다.</summary>
    procedure ClearValues;
    /// <summary><see cref="Value"/> 를 구하면서 과정도 돌려줍니다: 변수의 값, 셈 하나하나, 단수 처리의 앞뒤.</summary>
    /// <param name="ASteps">계산한 차례대로. 계산이 오류로 끝나도 그때까지의 단계가 들어 있습니다. 계산하지 않은 <c>IF</c> 의
    ///   다른 쪽은 없습니다.</param>
    /// <remarks>어느 단수 처리에서 값이 갈렸는지 찾고 계산의 근거로 남기는 데 씁니다. 부르지 않으면 계산이 느려지지
    ///   않습니다.</remarks>
    /// <exception cref="EMathExpression">계산할 수 없을 때.</exception>
    function  Explain(out ASteps: TArray<TMathStep>): TDecimal; overload;
    /// <summary><see cref="Calculate"/> 와 같고 과정도 돌려줍니다. 여러 스레드가 함께 부를 수 있습니다.</summary>
    function  Explain(const AQuery: TMathVariableQuery; out ASteps: TArray<TMathStep>): TDecimal; overload;
    /// <summary>식이 이 변수를 쓰는지.</summary>
    function  HasVariable(const AName: string): Boolean;
    /// <summary>계산하고, 예외 대신 False 와 오류를 돌려줍니다.</summary>
    /// <remarks>주의: 사용자 함수나 콜백이 낸 <c>EMathExpression</c> 이 아닌 예외는 그대로 나간다.</remarks>
    function  TryGetValue(out AValue: TDecimal; out AError: string): Boolean;

    /// <summary>계산한 값을 <c>Currency</c> 로.</summary>
    /// <exception cref="ERangeError">소수가 넷째 자리를 넘거나 범위를 넘을 때. 식에서 <c>ROUND</c> 하십시오.</exception>
    property AsCurrency: Currency read GetAsCurrency;
    /// <summary>계산한 값에 가장 가까운 <c>Double</c>.</summary>
    /// <exception cref="ERangeError">범위를 넘을 때.</exception>
    property AsFloat: Double read GetAsFloat;
    /// <summary>계산한 값을 정수로.</summary>
    /// <exception cref="ERangeError">소수가 있거나 범위를 넘을 때.</exception>
    property AsInteger: Int64 read GetAsInteger;
    /// <summary>변수의 값. 이름은 대소문자를 가리지 않습니다.</summary>
    /// <remarks>식이 쓰지 않는 이름에 넣는 것은 무시합니다 — 어느 변수를 쓸지 모르는 사용자의 식에 아는 값을 모두 넣을 수
    ///   있습니다. 넣지 않은 변수를 읽으면 오류입니다.</remarks>
    property Values[const AName: string]: TDecimal read GetItem write SetItem; default;
    property Source: string read FSource;
    /// <summary>계산한 값. 읽을 때마다 계산합니다.</summary>
    /// <exception cref="EMathExpression">계산할 수 없을 때. 값이 없는 변수도 0 으로 보지 않고 오류입니다.</exception>
    property Value: TDecimal read GetValue;
    /// <summary>식이 쓰는 변수의 이름. 나온 차례대로, 처음 적힌 모양으로.</summary>
    property Variables: TArray<string> read GetVariables;
    /// <summary>값을 넣지 않은 변수를 묻습니다. 식에 나올 때마다 부릅니다.</summary>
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
