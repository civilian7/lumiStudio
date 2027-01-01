unit Insight.Metrics;

{ Code metrics of a routine's text, as RAD Studio's QA Metrics count them: its lines (code and comment), parameters,
  cyclomatic complexity, nesting depth, Halstead's measures (operators: reserved words and symbols; operands: names,
  numbers and strings) and the maintainability index on Visual Studio's 0..100 scale. Pure: text in, numbers out. }

interface

uses
  SysUtils, Math, System.Generics.Collections, Insight.Lexer, Insight.Format;

type
  TRoutineMetrics = record
    Lines, CodeLines, CommentLines, Parameters, Complexity, Nesting: Integer;
    { Halstead: n1, n2 (distinct), N1, N2 (all) }
    DistinctOperators, DistinctOperands, Operators, Operands: Integer;
    function Vocabulary: Integer;
    function Length: Integer;
    function Volume: Double;
    function Difficulty: Double;
    function Effort: Double;
    { 0 (hard) .. 100 (easy): (171 - 5.2 ln V - 0.23 CC - 16.2 ln LOC) * 100 / 171 }
    function Maintainability: Integer;
  end;

  { the limits a routine's value is outside of (RAD Studio's defaults where it has them) }
  TMetricLimits = record
    MaxComplexity, MaxNesting, MaxLines, MaxParameters, MinMaintainability: Integer;
    class function Default: TMetricLimits; static;
  end;

function MeasureRoutine(const AText: string): TRoutineMetrics;
function OutsideLimits(const AMetrics: TRoutineMetrics; const ALimits: TMetricLimits): Boolean;

implementation

function TRoutineMetrics.Vocabulary: Integer;
begin
  Result := DistinctOperators + DistinctOperands;
end;

function TRoutineMetrics.Length: Integer;
begin
  Result := Operators + Operands;
end;

function TRoutineMetrics.Volume: Double;
begin
  Result := if Vocabulary >= 2 then Length * Log2(Vocabulary) else 0;
end;

function TRoutineMetrics.Difficulty: Double;
begin
  Result := if DistinctOperands > 0 then (DistinctOperators / 2) * (Operands / DistinctOperands) else 0;
end;

function TRoutineMetrics.Effort: Double;
begin
  Result := Difficulty * Volume;
end;

function TRoutineMetrics.Maintainability: Integer;
begin
  var Value := 171.0 - 0.23 * Complexity;
  if Volume > 0 then
    Value := Value - 5.2 * Ln(Volume);
  if CodeLines > 0 then
    Value := Value - 16.2 * Ln(CodeLines);
  Result := EnsureRange(Round(Value * 100 / 171), 0, 100);
end;

class function TMetricLimits.Default: TMetricLimits;
begin
  Result.MaxComplexity := 10;
  Result.MaxNesting := 5;
  Result.MaxLines := 100;
  Result.MaxParameters := 7;
  Result.MinMaintainability := 20;
end;

function OutsideLimits(const AMetrics: TRoutineMetrics; const ALimits: TMetricLimits): Boolean;
begin
  Result := (AMetrics.Complexity > ALimits.MaxComplexity) or (AMetrics.Nesting > ALimits.MaxNesting) or
    (AMetrics.Lines > ALimits.MaxLines) or (AMetrics.Parameters > ALimits.MaxParameters) or
    (AMetrics.Maintainability < ALimits.MinMaintainability);
end;

{ a line with a comment on it: //, (* or a brace that is not a directive (a brace in a string counts too - rare) }
function HasComment(const ALine: string): Boolean;
begin
  Result := ALine.Contains('//') or ALine.Contains('(*');
  if Result then
    Exit;
  var At := ALine.IndexOf('{');
  while (At >= 0) and IsBodyBrace(ALine, At + 1) do
    At := ALine.IndexOf('{', At + 1);
  Result := (At >= 0) and ((At + 1 >= ALine.Length) or (ALine.Chars[At + 1] <> '$'));
end;

function MeasureRoutine(const AText: string): TRoutineMetrics;
begin
  Result := Default(TRoutineMetrics);
  var Lines := AText.Replace(#13#10, #10).TrimRight.Split([#10]);
  Result.Lines := System.Length(Lines);
  for var Line in Lines do
    if HasComment(Line) then
      Inc(Result.CommentLines);
  var Tokens := Tokenize(AText);
  { code lines: the lines a token is on }
  var LastLine := 0;
  for var Token in Tokens do
    if (Token.Kind <> tkEnd) and (Token.Line <> LastLine) then
    begin
      Inc(Result.CodeLines);
      LastLine := Token.Line;
    end;
  { parameters: the names in the header's brackets (before its first ';' outside them) }
  var Index := 0;
  while (Index < High(Tokens)) and not Tokens[Index].IsWord('(') and not Tokens[Index].IsWord(';') and not Tokens[Index].IsWord('=>') do
    Inc(Index);
  if (Index < High(Tokens)) and Tokens[Index].IsWord('(') then
  begin
    var Depth := 0;
    var Names := True;
    while Index < High(Tokens) do
    begin
      var Token := Tokens[Index];
      if Token.IsWord('(') then
        Inc(Depth)
      else if Token.IsWord(')') then
      begin
        Dec(Depth);
        if Depth = 0 then
          Break;
      end
      else if (Depth = 1) and Token.IsWord(':') then
        Names := False
      else if (Depth = 1) and Token.IsWord(';') then
        Names := True
      else if Names and (Depth = 1) and (Token.Kind = tkIdentifier) and not Token.IsWord('const') and
        not Token.IsWord('var') and not Token.IsWord('out') and not Token.IsWord('constref') then
        Inc(Result.Parameters);
      Inc(Index);
    end;
  end;
  { complexity, nesting and Halstead's counts }
  Result.Complexity := 1;
  var Depth := 0;
  var Deepest := 0;
  var OperatorSet := TDictionary<string, Byte>.Create;
  var OperandSet := TDictionary<string, Byte>.Create;
  try
    for var Token in Tokens do
    begin
      if Token.IsWord('if') or Token.IsWord('case') or Token.IsWord('while') or Token.IsWord('for') or
        Token.IsWord('repeat') or Token.IsWord('and') or Token.IsWord('or') or Token.IsWord('on') then
        Inc(Result.Complexity);
      if Token.IsWord('begin') or Token.IsWord('try') or Token.IsWord('case') or Token.IsWord('repeat') or
        Token.IsWord('record') or Token.IsWord('asm') then
      begin
        Inc(Depth);
        Deepest := Max(Deepest, Depth);
      end
      else if (Token.IsWord('end') or Token.IsWord('until')) and (Depth > 0) then
        Dec(Depth);
      case Token.Kind of
        tkIdentifier:
          if IsReservedWord(Token.Text) then
          begin
            { begin .. end is one operator }
            if not Token.IsWord('end') then
            begin
              Inc(Result.Operators);
              OperatorSet.AddOrSetValue(Token.Lower, 0);
            end;
          end
          else
          begin
            Inc(Result.Operands);
            OperandSet.AddOrSetValue(Token.Lower, 0);
          end;
        tkNumber, tkString:
          begin
            Inc(Result.Operands);
            OperandSet.AddOrSetValue(Token.Text, 0);
          end;
        tkSymbol:
          { a bracket pair is one operator }
          if (Token.Text <> ')') and (Token.Text <> ']') then
          begin
            Inc(Result.Operators);
            OperatorSet.AddOrSetValue(Token.Text, 0);
          end;
      end;
    end;
    Result.DistinctOperators := OperatorSet.Count;
    Result.DistinctOperands := OperandSet.Count;
  finally
    OperatorSet.Free;
    OperandSet.Free;
  end;
  { the routine's own begin is not nesting }
  Result.Nesting := Max(0, Deepest - 1);
end;

end.
