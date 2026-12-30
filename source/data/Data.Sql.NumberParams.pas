/// <summary>숫자 파라미터를 어떤 타입으로 보낼지 정하는 데 쓰는 것들 — 파라미터가 SQL 의 어느 자리에 있는지 읽고, 서버가 추론한
///   타입을 잠시 기억하고, 소수를 잃을 자리면 알리는 오류 글을 만듭니다. 규칙 자체는 드라이버마다 다릅니다
///   (<c>Data.Sql.PostgreSQL.Connection</c>, <c>Data.Sql.Odbc.Connection</c>, <c>Data.Sql.MySQL.Connection</c>).</summary>
/// <remarks>원칙: 소수가 있는 값이 정수로 조용히 바뀔 수 있으면 보내지 않고 오류로 알립니다.</remarks>
unit Data.Sql.NumberParams;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Sql.Numbers;
{$ENDREGION}

type
  /// <summary>SQL 을 읽는 방식: 파라미터의 표기(<c>$1</c>, <c>:1</c> 또는 <c>?</c>), 따옴표, 주석.</summary>
  TNumberDialect = (ndPostgres, ndSqlServer, ndMySql, ndOracle);

  /// <summary>파라미터 하나가 놓인 자리. 여러 번 나오면 모두 합친 것입니다.</summary>
  TNumberUse = record
    /// <summary>SQL 에서 찾았는지. 못 찾았으면 나머지는 믿지 않습니다.</summary>
    Found: Boolean;
    /// <summary>계산의 항: 사칙연산, 비트 연산, 글자 잇기(<c>coalesce</c>·<c>case</c>·괄호 바깥의 연산까지).</summary>
    Arithmetic: Boolean;
    /// <summary>나눗셈의 항 — 정수로 묶으면 몫의 소수가 없어집니다.</summary>
    Division: Boolean;
    /// <summary>비교 연산이 값을 써 버리는 자리(<c>=</c>, <c>between</c>, <c>in</c>, <c>is null</c>) — 값이 밖으로 나가지 않습니다.</summary>
    Compare: Boolean;
    /// <summary>문장의 <c>where</c> 안. 여기서 비교하는 값은 쓰는 문장에서도 저장되지 않습니다. 확실하지 않으면 False.</summary>
    Filter: Boolean;
    /// <summary>숫자를 글자로 보내면 서버가 오류 없이 다른 값을 낼 수 있는 자리: 글자끼리 이어 붙는 <c>:a + :b</c>, 상대의
    ///   자릿수로 잘리는 곱셈·나눗셈, 글자 순서로 고르는 <c>greatest</c>·<c>max</c>.</summary>
    LosesAsText: Boolean;
    /// <summary>열이나 프로시저 인자에 넣는 값: <c>set n = :a</c>, <c>values (:a)</c>, <c>insert ... select :a</c>, <c>exec p :a</c>.</summary>
    Assigned: Boolean;
    /// <summary>정수만 뜻이 있는 자리: <c>limit</c>·<c>offset</c>·<c>top</c>·<c>fetch</c>, 창의 <c>rows</c>, 배열 첨자.</summary>
    WholeOnly: Boolean;
    /// <summary>값을 그대로 내주는 식의 안(<c>coalesce</c>, <c>case</c>, <c>abs</c> 등).</summary>
    InValue: Boolean;
    /// <summary><c>cast(:a as ...)</c>·<c>:a::int</c> — 타입을 SQL 이 직접 말했습니다.</summary>
    Explicit: Boolean;
    /// <summary>부호만 바꾸는 것(<c>abs(:a)</c>, <c>+:a</c>, <c>-:a</c>)의 안. PostgreSQL 은 이런 값을 double precision 으로
    ///   읽고 정수 열에 넣으며 반올림한다.</summary>
    Signed: Boolean;
    /// <summary>바로 앞에 빼기 부호가 있는지: <c>-:a</c>, <c>-(:a)</c>. PostgreSQL 은 타입을 모르는 값의 부호를 바꾸지 못한다.</summary>
    Negated: Boolean;
    /// <summary>값을 그대로 내준다고 알려지지 않은 함수의 인자이면 그 이름.</summary>
    FunctionName: string;
    /// <summary>계산도 함수도 거치지 않고 그대로 넣는 값인지.</summary>
    function StoredAsIs: Boolean;
  end;

  /// <summary>숫자 파라미터를 보내는 모양: 십진수(또는 float), 글자, 정수.</summary>
  TNumberSending = (nsDecimal, nsText, nsWhole);

  /// <summary>파라미터가 나온 자리 하나. 비교, 함수의 인자, <c>cast</c>, <c>ceil</c> 처럼 다른 값을 내는 것의 안은 아닙니다.</summary>
  TPassedValue = record
    /// <summary>몇째 파라미터인지(0부터).</summary>
    Parameter: Integer;
    /// <summary>SQL 에서 표기의 첫 글자.</summary>
    Position: Integer;
    /// <summary>부호나 <c>abs</c> 가 붙었는지.</summary>
    Signed: Boolean;
    /// <summary><c>coalesce</c>, <c>case</c> 등의 안인지.</summary>
    InValue: Boolean;
    /// <summary>다른 값과 계산하는지. 부호는 계산이 아닙니다.</summary>
    Calculated: Boolean;
  end;

  TNumberUses = record
    /// <summary>읽기만 하는 문장인지. 확실하지 않으면 False.</summary>
    Reads: Boolean;
    Places: TArray<TNumberUse>;
    /// <summary>파라미터가 나온 자리 가운데 값이 숫자 그대로(부호, <c>coalesce</c>, 계산을 거쳐도) 밖으로 나가는 것.</summary>
    Passed: TArray<TPassedValue>;
  end;

  /// <summary>서버가 추론한 파라미터 타입 한 벌.</summary>
  TInferredTypes = class
  public
    /// <summary>서버가 추론했는지. False 면 추론하지 못하는 문장입니다.</summary>
    Known: Boolean;
    /// <summary>드라이버의 타입 번호, 파라미터 순서대로.</summary>
    Types: TArray<Integer>;
    /// <summary>numeric 으로 묶어도 서버가 받는지: 0 아직 모름, 1 받음, 2 거절, 3 numeric 이라고 알려야만 추론됨.</summary>
    AcceptsNumeric: TArray<Byte>;
  end;

  /// <summary>SQL 마다 추론한 타입을 잠시 기억합니다 — 같은 문장을 되풀이할 때 서버에 다시 묻지 않습니다.</summary>
  /// <remarks>다른 연결이 열의 타입을 바꿀 수 있어 1분만 믿습니다. 연결 하나에 하나이고 스레드 사이에 나눠 쓰지 않습니다.</remarks>
  TInferredTypeCache = class
  strict private
    const
      MaxStatements = 256;
      LifetimeMs = 60000;
  strict private
    FStatements: TObjectDictionary<string, TInferredTypes>;
    FTimes: TDictionary<string, UInt64>;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>기억한 것, 없거나 오래됐으면 nil. 캐시가 소유합니다.</summary>
    function Find(const ASql: string): TInferredTypes;
    /// <summary>기억합니다. 소유권이 캐시로 넘어갑니다.</summary>
    procedure Put(const ASql: string; ATypes: TInferredTypes);
    procedure Clear;
  end;

/// <summary>파라미터 표기로 바뀐 SQL 에서 각 파라미터의 자리를 읽습니다.</summary>
function ScanNumberUses(const ASql: string; ADialect: TNumberDialect; AParamCount: Integer): TNumberUses;

/// <summary>숫자 파라미터(pkFloat)의 십진수. 숫자 파라미터가 아니거나 NaN·무한대면 False.</summary>
function TryNumberOf(const AParam: TParamValue; out ANumber: TDecimalNumber): Boolean;

/// <summary>0 이 아닌 소수부가 있는지. 5.00 은 없습니다.</summary>
function HasFraction(const ANumber: TDecimalNumber): Boolean;

/// <summary>소수부를 뗀 글자(<see cref="HasFraction"/> 이 False 일 때).</summary>
function WholeText(const ANumber: TDecimalNumber): string;

/// <summary>소수가 있는 값이 정수 자리에 놓였다는 오류 글.</summary>
function FractionRefusal(const AParamName: string; const ANumber: TDecimalNumber; const ATarget: string): string;

/// <summary>정수로 추론된 값이 나눗셈의 항이라 몫이 달라질 수 있다는 오류 글.</summary>
function DivisionRefusal(const AParamName: string; const ANumber: TDecimalNumber): string;

/// <summary>서버가 타입을 정하지 못해 소수가 남는지 알 수 없다는 오류 글.</summary>
function UnknownTypeRefusal(const AParamName: string; const ANumber: TDecimalNumber): string;

/// <summary>서버가 정수 자리의 소수를 거절한 오류에 어느 파라미터인지 덧붙입니다. 그런 오류가 아니면 받은 글 그대로입니다.</summary>
/// <param name="AQuote">서버가 거절한 값을 감싸는 따옴표.</param>
function ExplainFractionError(const AMessage: string; AQuote: Char; const AParams: TArray<TParamValue>): string;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.StrUtils;
{$ENDREGION}

{$REGION 'numbers and messages'}
function TNumberUse.StoredAsIs: Boolean;
begin
  Result := Assigned and not (Arithmetic or InValue or Compare or WholeOnly or Explicit) and (FunctionName = '');
end;

function TryNumberOf(const AParam: TParamValue; out ANumber: TDecimalNumber): Boolean;
begin
  if AParam.Kind <> pkFloat then
    Exit(False);
  if AParam.IsDecimal then
    Exit(TryParseDecimal(AParam.Value, ANumber));
  Result := IsFiniteNumber(AParam.FloatValue) and TryParseDecimal(ShortestDoubleText(AParam.FloatValue), ANumber);
end;

function HasFraction(const ANumber: TDecimalNumber): Boolean;
begin
  var Point := Pos('.', ANumber.Text);
  Result := (Point > 0) and (Copy(ANumber.Text, Point + 1, MaxInt).Trim(['0']) <> '');
end;

function WholeText(const ANumber: TDecimalNumber): string;
begin
  Result := ANumber.Text;
  var Point := Pos('.', Result);
  if Point > 0 then
    SetLength(Result, Point - 1);
  if Result = '-0' then
    Result := '0';
end;

function FractionRefusal(const AParamName: string; const ANumber: TDecimalNumber; const ATarget: string): string;
begin
  Result := Format('Parameter "%s" is %s, but the statement takes a whole number there (%s): its fraction would be lost. ' +
    'The statement was not run. If a whole number is meant, round the value first or write cast(:%0:s as integer); ' +
    'to calculate with the fraction, write cast(:%0:s as decimal(19,4)).', [AParamName, ANumber.Text, ATarget]);
end;

function DivisionRefusal(const AParamName: string; const ANumber: TDecimalNumber): string;
begin
  Result := Format('Parameter "%s" is %s and part of a division the server would do in whole numbers: the fraction of the ' +
    'quotient would be lost. The statement was not run. Write cast(:%0:s as decimal(19,4)) to keep it, or ' +
    'cast(:%0:s as integer) if a whole division is meant.', [AParamName, ANumber.Text]);
end;

function UnknownTypeRefusal(const AParamName: string; const ANumber: TDecimalNumber): string;
begin
  Result := Format('Parameter "%s" is %s, and the server cannot tell the type the statement takes there: its fraction could ' +
    'be lost if that is a whole number. The statement was not run. Write the type in the SQL, such as ' +
    'cast(:%0:s as decimal(19,4)).', [AParamName, ANumber.Text]);
end;

function ExplainFractionError(const AMessage: string; AQuote: Char; const AParams: TArray<TParamValue>): string;
begin
  Result := AMessage;
  for var Target in ['bigint', 'smallint', 'tinyint', 'integer', 'int', 'bit'] do
    { "type integer:", "type int.", not "type interval" }
    if AMessage.Contains('type ' + Target + ':') or AMessage.Contains('type ' + Target + '.') then
      for var Param in AParams do
      begin
        var Number: TDecimalNumber;
        if TryNumberOf(Param, Number) and HasFraction(Number) and AMessage.Contains(AQuote + Number.Text + AQuote) then
          Exit(Format('Parameter "%s" is %s, but the statement takes a whole number there (%s): its fraction would be lost. ' +
            'The server refused the statement, and may have ended the transaction it was in. If a whole number is meant, ' +
            'round the value first or write cast(:%0:s as integer); to calculate with the fraction, write ' +
            'cast(:%0:s as decimal(19,4)).', [Param.Name, Number.Text, Target]) + sLineBreak + AMessage);
      end;
end;
{$ENDREGION}

{$REGION 'TInferredTypeCache'}
constructor TInferredTypeCache.Create;
begin
  inherited Create;
  FStatements := TObjectDictionary<string, TInferredTypes>.Create([doOwnsValues]);
  FTimes := TDictionary<string, UInt64>.Create;
end;

destructor TInferredTypeCache.Destroy;
begin
  FTimes.Free;
  FStatements.Free;
  inherited;
end;

function TInferredTypeCache.Find(const ASql: string): TInferredTypes;
begin
  if not FStatements.TryGetValue(ASql, Result) then
    Exit(nil);
  if GetTickCount64 - FTimes[ASql] > LifetimeMs then
  begin
    FStatements.Remove(ASql);
    FTimes.Remove(ASql);
    Result := nil;
  end;
end;

procedure TInferredTypeCache.Put(const ASql: string; ATypes: TInferredTypes);
begin
  if (FStatements.Count >= MaxStatements) and not FStatements.ContainsKey(ASql) then
    Clear;
  FStatements.AddOrSetValue(ASql, ATypes);
  FTimes.AddOrSetValue(ASql, GetTickCount64);
end;

procedure TInferredTypeCache.Clear;
begin
  FStatements.Clear;
  FTimes.Clear;
end;
{$ENDREGION}

{$REGION 'the places of the parameters'}
type
  { what stands around a part of the SQL }
  TPlaceKind = (
    { nothing that changes the value: the statement, a parenthesis, coalesce, case }
    pkPlain,
    pkValue,
    pkCast,
    pkFunction,
    { the subscript of an array }
    pkSubscript);

  { a run of the SQL between two boundaries (a comma, a keyword, a comparison): what an operator in it touches }
  TPlace = record
    Parent: Integer;
    Kind: TPlaceKind;
    FunctionName: string;
    Arithmetic, Division, Compare, Assigned, WholeOnly, Filter, Signed: Boolean;
    { an operator between two values }
    Calculated: Boolean;
    { what CASE or WHEN tests: it chooses a value and is none }
    Tested: Boolean;
    { of a parameter: a minus stands before it, and where it begins }
    Negated: Boolean;
    Position: Integer;
    { an operator that gives a number of other digits than its operands, or that no text has }
    Scaling: Boolean;
    { the parameters read before the place began; whether one stands left of its first operator }
    Before: Integer;
    StartsWithParameter: Boolean;
  end;

  { the part of the statement at its outermost level, as far as values go into something there }
  TClause = (ccOther, ccSelect, ccSet, ccValues, ccInsertSelect, ccExecute);

  { an open parenthesis, bracket or case }
  TFrame = record
    Closer: Char;
    Kind: TPlaceKind;
    FunctionName: string;
    Outer: Integer;
    Argument: Integer;
    { in (...): every item is compared }
    Compare: Boolean;
    { values (...): every item is stored }
    Assigned: Boolean;
    WholeOnly: Boolean;
    { after WHERE, until something that may store }
    Filter: Boolean;
    { after SET in a statement inside the parentheses }
    Sets: Boolean;
    { between x and y: the next "and" does not end the comparison }
    Between: Boolean;
  end;

  TNumberScanner = class
  strict private
    const
      CaseCloser = 'E';
  strict private
    FSql: string;
    FDialect: TNumberDialect;
    FPosition: Integer;
    FPlaces: TArray<TPlace>;
    FFrames: TArray<TFrame>;
    FPlace: Integer;
    { the word before the current token, in capitals; '' when something else stood there }
    FWord: string;
    { a value stood before the current token: a name, a closing bracket, a parameter }
    FAfterValue: Boolean;
    FAfterDot: Boolean;
    FFirstWord: string;
    FWrites: Boolean;
    FInserts: Boolean;
    FClause: TClause;
    FEnded: Boolean;
    FNextQuestion: Integer;
    { the parameters read so far }
    FRead: Integer;
    { a number with a decimal point stands in the statement }
    FDecimalLiteral: Boolean;
    FUses: TArray<TNumberUse>;
    { a minus stands before the current token, or before the parentheses it begins }
    FMinusBefore: Boolean;
    FMinusOutside: Boolean;
    FTokenStart: Integer;
    function PlaceKindOf(const AName: string; AArgument: Integer): TPlaceKind;
    procedure NewPlace(ACompare: Boolean = False; AWholeOnly: Boolean = False);
    procedure Open(ACloser: Char; AKind: TPlaceKind; const AName: string);
    procedure Close(ACloser: Char);
    procedure SkipQuoted(AQuote: Char; ABackslash: Boolean);
    procedure TakeWord;
    procedure TakeOperator;
    procedure MarkOperator(const AOperation: string);
    procedure TakeParameter(ANumber: Integer);
    procedure Token;
    function PeekText(const AText: string): Boolean;
    function FollowedByCast: Boolean;
  public
    function Run(const ASql: string; ADialect: TNumberDialect; AParamCount: Integer): TNumberUses;
  end;

function TNumberScanner.PlaceKindOf(const AName: string; AArgument: Integer): TPlaceKind;
begin
  if AName = '' then
    Exit(pkPlain);
  if MatchStr(AName, ['CAST', 'TRY_CAST', 'CONVERT', 'TRY_CONVERT']) then
    Exit(pkCast);
  if MatchStr(AName, ['COALESCE', 'NULLIF', 'GREATEST', 'LEAST', 'ABS', 'SUM', 'MIN', 'MAX', 'AVG', 'CEIL', 'CEILING',
    'FLOOR', 'SIGN', 'IIF', 'CASE']) or ((FDialect = ndOracle) and MatchStr(AName, ['NVL', 'NVL2'])) then
    Exit(pkValue);
  if (AName = 'ROW') and (FDialect = ndPostgres) then
    Exit(pkPlain);
  { the second argument is a number of digits, or takes the type of the first }
  if MatchStr(AName, ['ROUND', 'POWER', 'ISNULL']) and (AArgument = 0) then
    Exit(pkValue);
  Result := pkFunction;
end;

{ a boundary: what follows belongs to the same frame, but no operator before it touches it }
procedure TNumberScanner.NewPlace(ACompare, AWholeOnly: Boolean);
begin
  var Place := Default(TPlace);
  var Frame := FFrames[High(FFrames)];
  Place.Parent := Frame.Outer;
  Place.Kind := Frame.Kind;
  Place.FunctionName := Frame.FunctionName;
  if (Frame.Kind in [pkValue, pkFunction]) and (Frame.FunctionName <> '') then
    Place.Kind := PlaceKindOf(Frame.FunctionName, Frame.Argument);
  Place.Compare := ACompare or Frame.Compare;
  Place.Assigned := Frame.Assigned or ((Length(FFrames) = 1) and (FClause in [ccInsertSelect, ccExecute]));
  Place.WholeOnly := AWholeOnly or Frame.WholeOnly;
  Place.Filter := Frame.Filter;
  Place.Before := FRead;
  FPlaces := FPlaces + [Place];
  FPlace := High(FPlaces);
end;

procedure TNumberScanner.Open(ACloser: Char; AKind: TPlaceKind; const AName: string);
begin
  var Frame := Default(TFrame);
  Frame.Closer := ACloser;
  Frame.Kind := AKind;
  Frame.FunctionName := AName;
  Frame.Outer := FPlace;
  Frame.Compare := FWord = 'IN';
  Frame.Assigned := (Length(FFrames) = 1) and (FClause = ccValues);
  Frame.WholeOnly := FWord = 'TOP';
  Frame.Filter := FPlaces[FPlace].Filter;
  FFrames := FFrames + [Frame];
  NewPlace;
end;

procedure TNumberScanner.Close(ACloser: Char);
begin
  for var I := High(FFrames) downto 1 do
    if FFrames[I].Closer = ACloser then
    begin
      FPlace := FFrames[I].Outer;
      SetLength(FFrames, I);
      Break;
    end;
end;

function TNumberScanner.PeekText(const AText: string): Boolean;
begin
  Result := Copy(FSql, FPosition, Length(AText)) = AText;
end;

{ past a quoted text or name; the position is on its first quote }
procedure TNumberScanner.SkipQuoted(AQuote: Char; ABackslash: Boolean);
begin
  Inc(FPosition);
  while FPosition <= Length(FSql) do
  begin
    if ABackslash and (FSql[FPosition] = '\') then
      Inc(FPosition)
    else
    if FSql[FPosition] = AQuote then
    begin
      if Copy(FSql, FPosition + 1, 1) <> AQuote then
      begin
        Inc(FPosition);
        Exit;
      end;
      Inc(FPosition);
    end;
    Inc(FPosition);
  end;
end;

function TNumberScanner.FollowedByCast: Boolean;
begin
  var Position := FPosition;
  while (Position <= Length(FSql)) and (FSql[Position] <= ' ') do
    Inc(Position);
  Result := (FDialect = ndPostgres) and (Copy(FSql, Position, 2) = '::');
end;

procedure TNumberScanner.TakeParameter(ANumber: Integer);
begin
  if (ANumber >= 1) and (ANumber <= Length(FUses)) then
  begin
    { the flags of a place are complete only at the end: remember where the parameter stands as a place of its own }
    var Place := Default(TPlace);
    Place.Parent := FPlace;
    Place.Kind := if FollowedByCast then pkCast else pkPlain;
    Place.WholeOnly := FWord = 'TOP';
    Place.FunctionName := '$' + IntToStr(ANumber);
    { -($1 + i) takes its type from i }
    Place.Negated := FMinusBefore and (not FMinusOutside or Copy(FSql, FPosition, MaxInt).TrimLeft.StartsWith(')'));
    Place.Position := FTokenStart;
    FPlaces := FPlaces + [Place];
  end;
  Inc(FRead);
  FWord := '';
  FAfterValue := True;
  FAfterDot := False;
end;

procedure TNumberScanner.TakeWord;
begin
  var Start := FPosition;
  while (FPosition <= Length(FSql)) and
    (CharInSet(FSql[FPosition], ['A'..'Z', 'a'..'z', '0'..'9', '_', '#', '@', '$']) or (FSql[FPosition] > #127)) do
    Inc(FPosition);
  var Word := UpperCase(Copy(FSql, Start, FPosition - Start));
  var Previous := FWord;

  if FAfterDot then
  begin
    { t.offset, dbo.f: a name; a function of that name is one nobody knows here }
    FWord := '.' + Word;
    FAfterValue := True;
    FAfterDot := False;
    Exit;
  end;

  FWord := Word;
  FAfterValue := True;
  if FFirstWord = '' then
    FFirstWord := Word;
  if FEnded or MatchStr(Word, ['INSERT', 'DELETE', 'MERGE', 'REPLACE', 'EXEC', 'EXECUTE', 'CALL', 'DO', 'SET', 'DECLARE']) or
    ((Word = 'UPDATE') and not MatchStr(Previous, ['FOR', 'KEY'])) then
  begin
    { replace(...) is a function too }
    if not ((Word = 'REPLACE') and (FFirstWord <> 'REPLACE')) then
      FWrites := True;
  end;

  if Length(FFrames) = 1 then
  begin
    if Word = 'INSERT' then
      FInserts := True;
    if Word = 'SET' then
      FClause := ccSet
    else
    if Word = 'VALUES' then
      FClause := ccValues
    else
    if Word = 'SELECT' then
      FClause := if FInserts then ccInsertSelect else ccSelect
    else
    if MatchStr(Word, ['EXEC', 'EXECUTE']) then
      FClause := ccExecute
    else
    if MatchStr(Word, ['FROM', 'WHERE', 'ON', 'WHEN', 'OUTPUT', 'RETURNING', 'GROUP', 'HAVING', 'ORDER', 'OPTION', 'WITH']) then
      FClause := ccOther;
  end
  else
  if Word = 'SET' then
    FFrames[High(FFrames)].Sets := True
  else
  if MatchStr(Word, ['FROM', 'WHERE', 'OUTPUT', 'RETURNING']) then
    FFrames[High(FFrames)].Sets := False;

  if Word = 'WHERE' then
    FFrames[High(FFrames)].Filter := True
  else
  if MatchStr(Word, ['SET', 'DO', 'ON', 'SELECT', 'VALUES', 'RETURNING', 'OUTPUT', 'INSERT', 'UPDATE', 'DELETE', 'MERGE']) then
    FFrames[High(FFrames)].Filter := False;

  if Word = 'CASE' then
  begin
    Open(CaseCloser, pkValue, 'CASE');
    FPlaces[FPlace].Tested := True;
    FAfterValue := False;
  end
  else
  if Word = 'END' then
  begin
    if FFrames[High(FFrames)].Closer = CaseCloser then
      Close(CaseCloser);
    FWord := '';
  end
  else
  if (Word = 'DIV') and (FDialect = ndMySql) then
  begin
    FPlaces[FPlace].Arithmetic := True;
    FPlaces[FPlace].Division := True;
    FAfterValue := False;
  end
  else
  if MatchStr(Word, ['LIMIT', 'OFFSET', 'FETCH']) then
  begin
    NewPlace(False, True);
    FAfterValue := False;
  end
  else
  if MatchStr(Word, ['ROWS', 'GROUPS']) then
    { the frame of a window: rows 5 preceding, rows between 5 preceding and ... }
    NewPlace(False, FFrames[High(FFrames)].FunctionName = 'OVER')
  else
  if Word = 'BETWEEN' then
  begin
    var Whole := FPlaces[FPlace].WholeOnly;
    FPlaces[FPlace].Compare := True;
    NewPlace(True, Whole);
    FFrames[High(FFrames)].Between := True;
    FAfterValue := False;
  end
  else
  if Word = 'AND' then
  begin
    NewPlace(FFrames[High(FFrames)].Between, FFrames[High(FFrames)].Between and FPlaces[FPlace].WholeOnly);
    FFrames[High(FFrames)].Between := False;
    FAfterValue := False;
  end
  else
  if MatchStr(Word, ['IN', 'LIKE', 'ILIKE', 'IS']) then
  begin
    FPlaces[FPlace].Compare := True;
    if Word <> 'IN' then
      NewPlace(True);
    FAfterValue := False;
  end
  else
  if MatchStr(Word, ['SELECT', 'DISTINCT', 'FROM', 'WHERE', 'SET', 'OR', 'NOT', 'ON', 'HAVING', 'GROUP', 'ORDER', 'BY',
    'VALUES', 'AS', 'WHEN', 'THEN', 'ELSE', 'UNION', 'EXCEPT', 'INTERSECT', 'ALL', 'RETURNING', 'OUTPUT', 'USING',
    'JOIN', 'WITH', 'FOR', 'OVER', 'EXEC', 'EXECUTE']) then
  begin
    { an alias or a type follows AS inside a cast: the same place }
    if Word <> 'OVER' then
      NewPlace;
    if Word = 'WHEN' then
      FPlaces[FPlace].Tested := True;
    FAfterValue := False;
  end;
end;

{ an operator between values, noted at the place it stands in }
procedure TNumberScanner.MarkOperator(const AOperation: string);
begin
  if not FPlaces[FPlace].Arithmetic then
    FPlaces[FPlace].StartsWithParameter := FRead > FPlaces[FPlace].Before;
  FPlaces[FPlace].Arithmetic := True;
  if AOperation = '/' then
    FPlaces[FPlace].Division := True;
  if FAfterValue or not MatchStr(AOperation, ['+', '-']) then
    FPlaces[FPlace].Calculated := True
  else
  { -5 is a number }
  if not CharInSet((Copy(FSql, FPosition, 1) + ' ')[1], ['0'..'9', '.']) then
    FPlaces[FPlace].Signed := True;
  { "-" with nothing before it is a sign }
  if not MatchStr(AOperation, ['+', '-']) or ((AOperation = '-') and not FAfterValue) then
    FPlaces[FPlace].Scaling := True;
end;

procedure TNumberScanner.TakeOperator;
const
  { longest first; what is not here is taken a letter at a time }
  Operators: array[0..27] of string = ('+=', '-=', '*=', '/=', '%=', '->>', '#>>', '<=>', '!~*', '<=', '>=', '<>', '!=', '||', '&&', '->', '#>', '@>', '<@',
    '::', ':=', '~*', '!~', '=', '<', '>', '~', '|');
begin
  var Operation: string := FSql[FPosition];
  for var Candidate in Operators do
    if PeekText(Candidate) then
    begin
      Operation := Candidate;
      Break;
    end;
  Inc(FPosition, Length(Operation));

  if MatchStr(Operation, ['=', '+=', '-=', '*=', '/=', '%=']) and (FFrames[High(FFrames)].Sets or
    ((Length(FFrames) = 1) and ((FClause in [ccSet, ccExecute]) or ((FClause = ccSelect) and FWord.StartsWith('@'))))) then
  begin
    { set n = ..., set n *= ..., select @n = ... }
    NewPlace;
    FPlaces[FPlace].Assigned := True;
    FPlaces[FPlace].Arithmetic := Operation <> '=';
    FPlaces[FPlace].Division := Operation = '/=';
    FPlaces[FPlace].Scaling := MatchStr(Operation, ['*=', '/=', '%=']);
  end
  else
  if MatchStr(Operation, ['=', '<', '>', '<=', '>=', '<>', '!=', '<=>']) then
  begin
    FPlaces[FPlace].Compare := True;
    NewPlace(True);
  end
  else
  if MatchStr(Operation, ['+', '-', '*', '/', '%', '^', '&', '|', '||']) then
    MarkOperator(Operation);
  FMinusBefore := (Operation = '-') and not FAfterValue;
  FMinusOutside := False;
  FWord := '';
  FAfterValue := False;
  FAfterDot := False;
end;

procedure TNumberScanner.Token;
const
  { words a parenthesis may follow without being their arguments }
  Keywords: array[0..34] of string = ('SELECT', 'DISTINCT', 'FROM', 'WHERE', 'SET', 'OR', 'NOT', 'AND', 'ON', 'HAVING', 'BY',
    'VALUES', 'AS', 'WHEN', 'THEN', 'ELSE', 'IN', 'EXISTS', 'ANY', 'SOME', 'ALL', 'UNION', 'EXCEPT', 'INTERSECT', 'BETWEEN',
    'LIKE', 'LIMIT', 'OFFSET', 'FETCH', 'NEXT', 'FIRST', 'TOP', 'RETURNING', 'USING', 'CASE');
begin
  var Letter := FSql[FPosition];
  FTokenStart := FPosition;
  if not CharInSet(Letter, ['(', '$', ':', '?']) then
    FMinusBefore := False;
  case Letter of
    '''':
      begin
        SkipQuoted('''', (FDialect = ndMySql) or ((FDialect = ndPostgres) and (FWord = 'E')));
        FWord := '';
        FAfterValue := True;
      end;
    '"', '`':
      begin
        SkipQuoted(Letter, (FDialect = ndMySql) and (Letter = '"'));
        FWord := '"';
        FAfterValue := True;
        FAfterDot := False;
      end;
    '[':
      if FDialect = ndSqlServer then
      begin
        SkipQuoted(']', False);
        FWord := '"';
        FAfterValue := True;
        FAfterDot := False;
      end
      else
      begin
        Inc(FPosition);
        Open(']', if FAfterValue and (FWord <> 'ARRAY') then pkSubscript else pkPlain, '');
        FWord := '';
        FAfterValue := False;
      end;
    ']':
      begin
        Inc(FPosition);
        Close(']');
        FWord := '';
        FAfterValue := True;
      end;
    '(':
      begin
        Inc(FPosition);
        FMinusOutside := FMinusBefore;
        var Name := FWord;
        if MatchStr(Name, Keywords) then
          Name := '';
        Open(')', PlaceKindOf(Name, 0), Name);
        FWord := '';
        FAfterValue := False;
      end;
    ')':
      begin
        Inc(FPosition);
        Close(')');
        FWord := '';
        FAfterValue := True;
      end;
    ',':
      begin
        Inc(FPosition);
        Inc(FFrames[High(FFrames)].Argument);
        { limit 10, 20 }
        NewPlace(False, FPlaces[FPlace].WholeOnly and (FDialect = ndMySql));
        FWord := '';
        FAfterValue := False;
      end;
    ';':
      begin
        Inc(FPosition);
        SetLength(FFrames, 1);
        FFrames[0].Filter := False;
        FClause := ccOther;
        FInserts := False;
        NewPlace;
        FEnded := True;
        FWord := '';
        FAfterValue := False;
      end;
    '.':
      begin
        Inc(FPosition);
        { .5 }
        FDecimalLiteral := FDecimalLiteral or not FAfterValue;
        FAfterDot := FAfterValue;
      end;
    '0'..'9':
      begin
        while (FPosition <= Length(FSql)) and CharInSet(FSql[FPosition], ['0'..'9', '.', 'A'..'Z', 'a'..'z', '_']) do
        begin
          FDecimalLiteral := FDecimalLiteral or (FSql[FPosition] = '.');
          Inc(FPosition);
        end;
        FWord := '';
        FAfterValue := True;
        FAfterDot := False;
      end;
    '?':
      begin
        Inc(FPosition);
        if FDialect in [ndPostgres, ndOracle] then
          Exit;
        Inc(FNextQuestion);
        TakeParameter(FNextQuestion);
      end;
    '$':
      begin
        var Finish := FPosition + 1;
        while (Finish <= Length(FSql)) and CharInSet(FSql[Finish], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
          Inc(Finish);
        var Tag := Copy(FSql, FPosition, Finish - FPosition);
        var Number: Integer;
        if (FDialect = ndPostgres) and TryStrToInt(Copy(Tag, 2, MaxInt), Number) then
        begin
          FPosition := Finish;
          TakeParameter(Number);
        end
        else
        if (FDialect = ndPostgres) and (Copy(FSql, Finish, 1) = '$') then
        begin
          { $tag$ ... $tag$ }
          Tag := Tag + '$';
          Finish := Pos(Tag, FSql, Finish + 1);
          FPosition := if Finish > 0 then Finish + Length(Tag) else Length(FSql) + 1;
          FWord := '';
          FAfterValue := True;
        end
        else
          FPosition := Finish;
      end;
    'A'..'Z', 'a'..'z', '_', '@', #128..#$FFFF:
      TakeWord;
    '#':
      if FDialect = ndSqlServer then
        TakeWord
      else
        TakeOperator;
  else
    begin
      { :1 }
      var Finish := FPosition + 1;
      while (Finish <= Length(FSql)) and CharInSet(FSql[Finish], ['0'..'9']) do
        Inc(Finish);
      if (FDialect = ndOracle) and (Letter = ':') and (Finish > FPosition + 1) then
      begin
        var Number := StrToInt(Copy(FSql, FPosition + 1, Finish - FPosition - 1));
        FPosition := Finish;
        TakeParameter(Number);
      end
      else
        TakeOperator;
    end;
  end;
end;

function TNumberScanner.Run(const ASql: string; ADialect: TNumberDialect; AParamCount: Integer): TNumberUses;
begin
  FSql := ASql;
  FDialect := ADialect;
  FPosition := 1;
  SetLength(FUses, AParamCount);
  var Bottom := Default(TFrame);
  Bottom.Outer := -1;
  FFrames := [Bottom];
  NewPlace;

  while FPosition <= Length(FSql) do
  begin
    if FSql[FPosition] <= ' ' then
      Inc(FPosition)
    else
    if PeekText('--') or ((FSql[FPosition] = '#') and (FDialect = ndMySql)) then
      while (FPosition <= Length(FSql)) and not CharInSet(FSql[FPosition], [#10, #13]) do
        Inc(FPosition)
    else
    if PeekText('/*') then
    begin
      var Finish := Pos('*/', FSql, FPosition + 2);
      FPosition := if Finish > 0 then Finish + 2 else Length(FSql) + 1;
    end
    else
      Token;
  end;

  Result := Default(TNumberUses);
  { how many parameters reach each place with their value }
  var Reached: TArray<Integer>;
  SetLength(Reached, Length(FPlaces));
  for var Mark in FPlaces do
    if Mark.FunctionName.StartsWith('$') then
    begin
      var Current := Mark.Parent;
      while Current >= 0 do
      begin
        Inc(Reached[Current]);
        if FPlaces[Current].Compare or (FPlaces[Current].Kind = pkFunction) then
          Break;
        Current := FPlaces[Current].Parent;
      end;
    end;

  { from each parameter outwards, until something that takes the value and gives another }
  var Seen: TArray<Integer>;
  SetLength(Seen, AParamCount);
  for var Mark in FPlaces do
  begin
    if not Mark.FunctionName.StartsWith('$') then
      Continue;

    var Use := Default(TNumberUse);
    Use.Explicit := Mark.Kind = pkCast;
    Use.WholeOnly := Mark.WholeOnly;
    Use.Filter := FPlaces[Mark.Parent].Filter;
    Use.LosesAsText := FDecimalLiteral;
    Use.Negated := Mark.Negated;
    var Passed := Default(TPassedValue);
    var Kept := not Mark.WholeOnly;
    var Current := Mark.Parent;
    while (Current >= 0) and not Use.Explicit do
    begin
      var Place := FPlaces[Current];
      Use.Arithmetic := Use.Arithmetic or Place.Arithmetic;
      Use.Division := Use.Division or Place.Division;
      Use.WholeOnly := Use.WholeOnly or Place.WholeOnly or (Place.Kind = pkSubscript);
      Use.Assigned := Use.Assigned or Place.Assigned;
      Use.Signed := Use.Signed or Place.Signed or (Place.FunctionName = 'ABS');
      Passed.Calculated := Passed.Calculated or Place.Calculated;
      { ceil gives a whole number, round what it is asked for }
      Kept := Kept and not (Place.Tested or Place.WholeOnly or MatchStr(Place.FunctionName, ['CEIL', 'CEILING', 'FLOOR', 'ROUND', 'SIGN']));
      { q + :a - :b is a number from its first operator on; :a + :b joins two texts }
      Use.LosesAsText := Use.LosesAsText or Place.Scaling or (Place.StartsWithParameter and (Reached[Current] > 1)) or
        MatchStr(Place.FunctionName, ['GREATEST', 'LEAST', 'NULLIF', 'MIN', 'MAX']);
      if Place.Compare then
      begin
        { the comparison takes the value: what stands around it gets a yes or a no }
        Use.Compare := True;
        Break;
      end;
      case Place.Kind of
        pkCast:
          Use.Explicit := True;
        pkValue:
          Use.InValue := True;
        pkFunction:
          begin
            Use.FunctionName := Place.FunctionName;
            Break;
          end;
        pkSubscript:
          Break;
      end;
      Current := Place.Parent;
    end;

    var Number := StrToInt(Copy(Mark.FunctionName, 2, MaxInt)) - 1;
    if Kept and not (Use.Explicit or Use.Compare) and (Use.FunctionName = '') then
    begin
      Passed.Parameter := Number;
      Passed.Position := Mark.Position;
      Passed.Signed := Use.Signed;
      Passed.InValue := Use.InValue;
      Result.Passed := Result.Passed + [Passed];
    end;
    Inc(Seen[Number]);
    if Seen[Number] = 1 then
      FUses[Number] := Use
    else
    begin
      FUses[Number].Arithmetic := FUses[Number].Arithmetic or Use.Arithmetic;
      FUses[Number].Division := FUses[Number].Division or Use.Division;
      FUses[Number].Compare := FUses[Number].Compare and Use.Compare;
      FUses[Number].Assigned := FUses[Number].Assigned or Use.Assigned;
      FUses[Number].Filter := FUses[Number].Filter and Use.Filter;
      FUses[Number].Signed := FUses[Number].Signed or Use.Signed;
      FUses[Number].Negated := FUses[Number].Negated or Use.Negated;
      FUses[Number].LosesAsText := FUses[Number].LosesAsText or Use.LosesAsText;
      FUses[Number].WholeOnly := FUses[Number].WholeOnly or Use.WholeOnly;
      FUses[Number].InValue := FUses[Number].InValue or Use.InValue;
      FUses[Number].Explicit := FUses[Number].Explicit and Use.Explicit;
      if FUses[Number].FunctionName = '' then
        FUses[Number].FunctionName := Use.FunctionName;
    end;
    FUses[Number].Found := True;
  end;

  Result.Reads := MatchStr(FFirstWord, ['SELECT', 'WITH', 'VALUES', 'TABLE', 'EXPLAIN']) and not FWrites;
  { the marks did not come out even: a text the scanner reads otherwise than the driver; nothing is known }
  if (ADialect in [ndSqlServer, ndMySql]) and (FNextQuestion <> AParamCount) then
  begin
    Result.Reads := False;
    for var I := 0 to High(FUses) do
      FUses[I] := Default(TNumberUse);
    Result.Passed := nil;
  end;
  Result.Places := FUses;
end;

function ScanNumberUses(const ASql: string; ADialect: TNumberDialect; AParamCount: Integer): TNumberUses;
begin
  var Scanner := TNumberScanner.Create;
  try
    Result := Scanner.Run(ASql, ADialect, AParamCount);
  finally
    Scanner.Free;
  end;
end;
{$ENDREGION}

end.
