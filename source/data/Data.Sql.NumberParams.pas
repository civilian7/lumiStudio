/// <summary>Things used to decide which type to send numeric parameters as — reading which position of the SQL a
///   parameter is in, remembering for a while the types the server inferred, and building the error text that
///   reports a position where decimals would be lost. The rules themselves differ per driver
///   (<c>Data.Sql.PostgreSQL.Connection</c>, <c>Data.Sql.Odbc.Connection</c>,
///   <c>Data.Sql.MySQL.Connection</c>).</summary>
/// <remarks>Principle: if a value with decimals could silently become an integer, it is not sent and is reported
/// as an error.</remarks>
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
  /// <summary>How to read SQL: the parameter notation (<c>$1</c>, <c>:1</c> or <c>?</c>), quotes, comments.</summary>
  TNumberDialect = (ndPostgres, ndSqlServer, ndMySql, ndOracle);

  /// <summary>The position one parameter is placed in. If it appears several times, all are combined.</summary>
  TNumberUse = record
    /// <summary>Whether it was found in the SQL. If not found, the rest is not trusted.</summary>
    Found: Boolean;
    /// <summary>A term of a calculation: arithmetic, bit operations, string concatenation (including operations
/// outside <c>coalesce</c>, <c>case</c> and parentheses).</summary>
    Arithmetic: Boolean;
    /// <summary>A term of a division — binding it as an integer loses the decimals of the quotient.</summary>
    Division: Boolean;
    /// <summary>A position where a comparison operation consumes the value (<c>=</c>, <c>between</c>, <c>in</c>,
/// <c>is null</c>) — the value does not go out.</summary>
    Compare: Boolean;
    /// <summary>Inside the statement's <c>where</c>. A value compared here is not saved even in a writing statement.
/// False if not certain.</summary>
    Filter: Boolean;
    /// <summary>A position where sending a number as text lets the server produce a different value without error:
///   <c>:a + :b</c> where text is concatenated with text, multiplication and division truncated to the other
///   side's digits, <c>greatest</c> and <c>max</c> that choose by text order.</summary>
    LosesAsText: Boolean;
    /// <summary>A value put into a column or procedure argument: <c>set n = :a</c>, <c>values (:a)</c>,
/// <c>insert ... select :a</c>, <c>exec p :a</c>.</summary>
    Assigned: Boolean;
    /// <summary>A position where only integers make sense: <c>limit</c>, <c>offset</c>, <c>top</c>, <c>fetch</c>, a
/// window's <c>rows</c>, an array subscript.</summary>
    WholeOnly: Boolean;
    /// <summary>Inside an expression that passes the value through (<c>coalesce</c>, <c>case</c>, <c>abs</c>
/// etc.).</summary>
    InValue: Boolean;
    /// <summary><c>cast(:a as ...)</c>, <c>:a::int</c> — the SQL states the type directly.</summary>
    Explicit: Boolean;
    /// <summary>Inside something that only changes the sign (<c>abs(:a)</c>, <c>+:a</c>, <c>-:a</c>). PostgreSQL reads
    ///   such a value as double precision and rounds when putting it into an integer column.</summary>
    Signed: Boolean;
    /// <summary>Whether there is a minus sign right before: <c>-:a</c>, <c>-(:a)</c>. PostgreSQL cannot change the
/// sign of a value of unknown type.</summary>
    Negated: Boolean;
    /// <summary>If it is an argument of a function not known to pass the value through, that function's name.</summary>
    FunctionName: string;
    /// <summary>Whether it is a value put in as is, through neither calculation nor function.</summary>
    function StoredAsIs: Boolean;
  end;

  /// <summary>Shape in which numeric parameters are sent: decimal (or float), text, integer.</summary>
  TNumberSending = (nsDecimal, nsText, nsWhole);

  /// <summary>One position where the parameter appeared. Not inside something that yields another value, such as a
/// comparison, a function argument, <c>cast</c> or <c>ceil</c>.</summary>
  TPassedValue = record
    /// <summary>Which parameter it is (from 0).</summary>
    Parameter: Integer;
    /// <summary>First character of the notation in the SQL.</summary>
    Position: Integer;
    /// <summary>Whether a sign or <c>abs</c> is applied.</summary>
    Signed: Boolean;
    /// <summary>Whether it is inside <c>coalesce</c>, <c>case</c> etc.</summary>
    InValue: Boolean;
    /// <summary>Whether it is calculated with another value. A sign is not a calculation.</summary>
    Calculated: Boolean;
  end;

  TNumberUses = record
    /// <summary>Whether it is a statement that only reads. False if not certain.</summary>
    Reads: Boolean;
    Places: TArray<TNumberUse>;
    /// <summary>Among the positions where the parameter appeared, those where the value goes out as the number itself
/// (even through a sign, <c>coalesce</c> or calculation).</summary>
    Passed: TArray<TPassedValue>;
  end;

  /// <summary>One set of parameter types the server inferred.</summary>
  TInferredTypes = class
  public
    /// <summary>Whether the server inferred them. If False, it is a statement it cannot infer.</summary>
    Known: Boolean;
    /// <summary>The driver's type numbers, in parameter order.</summary>
    Types: TArray<Integer>;
    /// <summary>Whether the server accepts binding as numeric: 0 not known yet, 1 accepts, 2 refuses, 3 inferred only
/// when told it is numeric.</summary>
    AcceptsNumeric: TArray<Byte>;
  end;

  /// <summary>Remembers for a while the types inferred per SQL — when the same statement is repeated, the server is
/// not asked again.</summary>
  /// <remarks>Another connection may change a column's type, so it is trusted for only 1 minute. One per
  /// connection, not shared between threads.</remarks>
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
    /// <summary>What is remembered; nil if absent or old. The cache owns it.</summary>
    function Find(const ASql: string): TInferredTypes;
    /// <summary>Remembers. Ownership passes to the cache.</summary>
    procedure Put(const ASql: string; ATypes: TInferredTypes);
    procedure Clear;
  end;

/// <summary>Reads the position of each parameter from the SQL converted to parameter notation.</summary>
function ScanNumberUses(const ASql: string; ADialect: TNumberDialect; AParamCount: Integer): TNumberUses;

/// <summary>The decimal number of a numeric parameter (pkFloat). False if not a numeric parameter or it is
/// NaN/infinity.</summary>
function TryNumberOf(const AParam: TParamValue; out ANumber: TDecimalNumber): Boolean;

/// <summary>Whether there is a non-zero fraction. 5.00 has none.</summary>
function HasFraction(const ANumber: TDecimalNumber): Boolean;

/// <summary>The text with the fraction removed (when <see cref="HasFraction"/> is False).</summary>
function WholeText(const ANumber: TDecimalNumber): string;

/// <summary>Error text saying that a value with decimals was placed in an integer position.</summary>
function FractionRefusal(const AParamName: string; const ANumber: TDecimalNumber; const ATarget: string): string;

/// <summary>Error text saying that a value inferred as an integer is a term of a division, so the quotient may
/// differ.</summary>
function DivisionRefusal(const AParamName: string; const ANumber: TDecimalNumber): string;

/// <summary>Error text saying that the server could not decide the type, so it is unknown whether decimals
/// remain.</summary>
function UnknownTypeRefusal(const AParamName: string; const ANumber: TDecimalNumber): string;

/// <summary>Adds which parameter it is to the error where the server refused decimals in an integer position. If
/// it is not such an error, the text received is returned as is.</summary>
/// <param name="AQuote">The quote mark around the value the server refused.</param>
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
