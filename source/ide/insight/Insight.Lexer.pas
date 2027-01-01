unit Insight.Lexer;

{ The code insight's lexer: Pascal source (the platform dialect - Delphi's plus inline var, interpolated
  $'...' strings with expressions in braces, triple-quoted multi-line strings) into tokens with their place (line and column
  from 1, offset from 0). Comments go; compiler directives stay as tokens the parser can skip. It never
  fails: what it does not know is a one-character symbol. }

interface

uses
  SysUtils;

type
  TTokenKind = (tkIdentifier, tkNumber, tkString, tkSymbol, tkDirective, tkEnd);

  TToken = record
    Kind: TTokenKind;
    Text: string;
    Line: Integer;
    Column: Integer;
    Offset: Integer;
    { lower case of an identifier (keywords and directives are compared on it); begin and end for the braces of a lambda's body }
    function Lower: string;
    function IsWord(const AWord: string): Boolean;
    { whether an operand has to follow (+, <>, in, mod, [ ...): a case, match or try after it is an expression, without an end }
    function IsOperator: Boolean;
  end;

{ the brace at AAt (1-based) of AText is the begin of a lambda's body and no comment: it follows the => on
  its line }
function IsBodyBrace(const AText: string; AAt: Integer): Boolean;
{ AText's tokens; the last one is tkEnd at the end of the text. The braces of a lambda's body are symbols that IsWord takes
  for begin and end }
function Tokenize(const AText: string): TArray<TToken>;
{ the case or match at AAt is a block its own end closes: a statement, or an expression without an else ("X := case A of
  1: B; else C;" has no end, "X := match A of 1: B; _: C; end;" has). False for a name called Match }
function ChoiceHasEnd(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ True if the try at AAt is a statement, which its own end closes. "X := try A except B;" has no end }
function TryHasEnd(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ the type before the var at AVar of a type pattern ("X is TFoo var Foo", "TFoo var Foo:" in match); '' when it declares
  something else }
function PatternType(const ATokens: TArray<TToken>; AVar: Integer): string;
{ True if the var at AVar names a value in a pattern: where PatternType knows the type, and "TFoo (Size: var Size)" }
function IsPatternVar(const ATokens: TArray<TToken>; AVar: Integer): Boolean;
{ the "(" or "[" that directly holds AAt in the same statement, -1 when there is none }
function OpenBracket(const ATokens: TArray<TToken>; AAt: Integer): Integer;
{ the bracket that closes the one at AOpen, the last token when it is not closed }
function CloseBracket(const ATokens: TArray<TToken>; AOpen: Integer): Integer;
{ True if the "(" at AOpen holds the members of a pattern: "X is TFoo (Size: > 3)", in match "(X: 0): ..." }
function IsPatternBracket(const ATokens: TArray<TToken>; AOpen: Integer): Boolean;
{ the type a pattern names before the "(" at AOpen, '' when it names none: "(X: 0)", "Owner: (Name: 'a')" }
function PatternBracketType(const ATokens: TArray<TToken>; AOpen: Integer): string;
{ the subject of the match the pattern at AAt is a branch of: its first token, -1 when there is none. ALast: its last token }
function MatchSubject(const ATokens: TArray<TToken>; AAt: Integer; out ALast: Integer): Integer;
{ True if the "(" at AOpen holds the members set by "Value with (Name := 1)", not the object of a with statement }
function IsWithBracket(const ATokens: TArray<TToken>; AOpen: Integer): Boolean;
{ True if the name at AAt is a member of the value before its bracket: one a pattern tests or "with (...)" sets }
function IsMemberName(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ True if the "=>" at AArrow starts the body of a routine ("function F: T => Value;"), not of a lambda. AHasResult: the
  body is a value, False for a statement }
function IsBodyArrow(const ATokens: TArray<TToken>; AArrow: Integer; out AHasResult: Boolean): Boolean; overload;
function IsBodyArrow(const ATokens: TArray<TToken>; AArrow: Integer): Boolean; overload;
{ the token at AAt is the "?" of "A ? B : C", not that of "A?.B", "A?[1]" or of a type (Integer?) }
function IsQuestion(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ the name at AAt is the one of a named argument: "Draw('a', Height := 5)" }
function IsArgumentName(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ the "=>" of the lambda whose parameters start at AAt ("X => ...", "(A, B) => ...", "() => ..."), -1 when none starts there }
function LambdaArrow(const ATokens: TArray<TToken>; AAt: Integer): Integer;
{ the first token of the lambda with the "=>" at AArrow: its name, or the "(" of its names }
function LambdaStart(const ATokens: TArray<TToken>; AArrow: Integer): Integer;
{ the last token of the body after the "=>" at AArrow, a lambda's or a routine's: the end of its begin, or of its expression }
function LambdaEnd(const ATokens: TArray<TToken>; AArrow: Integer): Integer;
{ True for the keywords that may also be names, without regard to where AWord stands: see IsContextKeyword }
function IsContextWord(const AWord: string): Boolean;
{ True if the word at AAt (1-based) of the line ALine is used as one of the keywords that may also be names: yield, match,
  autofree, defer, when, lock, trylock. "yield X" is one, "Regex.Match(S)" and "Match := 1" are not }
function IsContextKeyword(const ALine: string; AAt: Integer): Boolean;
{ how many ' there are from AAt on (1-based) }
function QuoteRun(const AText: string; AAt: Integer): Integer;

implementation

function IsMatchWord(const ATokens: TArray<TToken>; AAt: Integer): Boolean; forward;
function IsConditionColon(const ATokens: TArray<TToken>; AColon: Integer): Boolean; forward;

function OpenBracket(const ATokens: TArray<TToken>; AAt: Integer): Integer;
begin
  var Depth := 0;
  for var I := AAt - 1 downto 0 do
  begin
    var Token := ATokens[I];
    if Token.IsWord(')') or Token.IsWord(']') or Token.IsWord('end') then
      Inc(Depth)
    else if Token.IsWord('(') or Token.IsWord('[') then
    begin
      if Depth = 0 then
        Exit(I);
      Dec(Depth);
    end
    else if Depth = 0 then
    begin
      if Token.IsWord(';') or Token.IsWord('begin') then
        Break;
    end
    else if Token.IsWord('begin') or Token.IsWord('asm') or Token.IsWord('try') and TryHasEnd(ATokens, I) or ChoiceHasEnd(ATokens, I) then
      Dec(Depth);
  end;
  Result := -1;
end;

function CloseBracket(const ATokens: TArray<TToken>; AOpen: Integer): Integer;
begin
  var Depth := 0;
  for var I := AOpen to High(ATokens) do
    if ATokens[I].IsWord('(') or ATokens[I].IsWord('[') then
      Inc(Depth)
    else if ATokens[I].IsWord(')') or ATokens[I].IsWord(']') then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(I);
    end;
  Result := High(ATokens);
end;

{ the first token of the type name that ends at ALast ("A.B<C>"), -1 when none does }
function TypeNameStart(const ATokens: TArray<TToken>; ALast: Integer): Integer;
const
  NoTypes = '|of|is|end|begin|for|try|repeat|else|then|do|finally|except|initialization|finalization|with|and|or|not|';
begin
  Result := ALast;
  if (Result > 0) and ATokens[Result].IsWord('>') then
  begin
    var Depth := 0;
    repeat
      if ATokens[Result].IsWord('>') then
        Inc(Depth)
      else if ATokens[Result].IsWord('<') then
        Dec(Depth);
      Dec(Result);
    until (Depth = 0) or (Result < 1);
  end;
  if (Result < 1) or (ATokens[Result].Kind <> tkIdentifier) or NoTypes.Contains('|' + ATokens[Result].Lower + '|') then
    Exit(-1);
  while (Result > 2) and ATokens[Result - 1].IsWord('.') and (ATokens[Result - 2].Kind = tkIdentifier) do
    Dec(Result, 2);
end;

{ a pattern can start at AFirst as the label of a match's branch, and AAfter is what follows it there }
function IsBranchPlace(const ATokens: TArray<TToken>; AFirst, AAfter: Integer): Boolean;
begin
  if (AFirst < 1) or (AAfter > High(ATokens)) then
    Exit(False);
  var Before := ATokens[AFirst - 1];
  var After := ATokens[AAfter];
  Result := (Before.IsWord('of') or Before.IsWord(';') or Before.IsWord(',') or Before.IsWord('end')) and
    (After.IsWord(':') or After.IsWord('when') or After.IsWord(','));
end;

function IsPatternBracket(const ATokens: TArray<TToken>; AOpen: Integer): Boolean;
begin
  if (AOpen < 1) or not ATokens[AOpen].IsWord('(') then
    Exit(False);
  var First := TypeNameStart(ATokens, AOpen - 1);
  if First < 0 then
    First := AOpen;
  if First < 1 then
    Exit(False);
  var Before := ATokens[First - 1];
  if Before.IsWord('is') then
    Exit(True);
  { a member's own members }
  if Before.IsWord(':') then
    Exit(IsPatternBracket(ATokens, OpenBracket(ATokens, First - 1)));
  var After := CloseBracket(ATokens, AOpen) + 1;
  { still being written: nothing behind it tells a branch from a call, so only the place where a branch begins counts }
  if not ATokens[After - 1].IsWord(')') then
  begin
    var Last: Integer;
    Exit((Before.IsWord('of') or Before.IsWord(';') or Before.IsWord('end')) and (MatchSubject(ATokens, First, Last) >= 0));
  end;
  if (After < High(ATokens)) and ATokens[After].IsWord('var') then
    Inc(After, 2);
  Result := IsBranchPlace(ATokens, First, After);
end;

function PatternBracketType(const ATokens: TArray<TToken>; AOpen: Integer): string;
begin
  Result := '';
  var First := TypeNameStart(ATokens, AOpen - 1);
  if First >= 0 then
    for var I := First to AOpen - 1 do
      Result := Result + ATokens[I].Text;
end;

function MatchSubject(const ATokens: TArray<TToken>; AAt: Integer; out ALast: Integer): Integer;
begin
  ALast := -1;
  var Depth := 0;
  for var I := AAt - 1 downto 0 do
  begin
    var Token := ATokens[I];
    if Token.IsWord('end') then
      Inc(Depth)
    else if Token.IsWord('begin') or Token.IsWord('try') and TryHasEnd(ATokens, I) then
    begin
      if Depth = 0 then
        Exit(-1);
      Dec(Depth);
    end
    else if Token.IsWord('case') or Token.IsWord('match') and IsMatchWord(ATokens, I) then
    begin
      if (Depth > 0) or Token.IsWord('case') then
      begin
        Dec(Depth, Ord((Depth > 0) and ChoiceHasEnd(ATokens, I)));
        Continue;
      end;
      ALast := I + 1;
      while (ALast < AAt) and not ATokens[ALast].IsWord('of') do
        Inc(ALast);
      if ALast = AAt then
        Exit(-1);
      Dec(ALast);
      Exit(I + 1);
    end;
  end;
  Result := -1;
end;

function IsWithBracket(const ATokens: TArray<TToken>; AOpen: Integer): Boolean;
begin
  if (AOpen < 2) or not ATokens[AOpen].IsWord('(') or not ATokens[AOpen - 1].IsWord('with') then
    Exit(False);
  var Before := ATokens[AOpen - 2];
  Result := Before.IsWord(')') or Before.IsWord(']') or Before.IsWord('>') or Before.IsWord('^') or (Before.Kind = tkIdentifier) and
    not '|begin|then|else|do|of|repeat|try|finally|except|end|initialization|finalization|'.Contains('|' + Before.Lower + '|');
end;

function IsMemberName(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  if (AAt < 1) or (ATokens[AAt].Kind <> tkIdentifier) or not (ATokens[AAt - 1].IsWord('(') or ATokens[AAt - 1].IsWord(',')) then
    Exit(False);
  var Open := OpenBracket(ATokens, AAt);
  if IsWithBracket(ATokens, Open) then
    Exit(True);
  var After := AAt + 1;
  while (After + 1 < High(ATokens)) and ATokens[After].IsWord('.') do
    Inc(After, 2);
  Result := ATokens[After].IsWord(':') and IsPatternBracket(ATokens, Open);
end;

function IsBodyArrow(const ATokens: TArray<TToken>; AArrow: Integer; out AHasResult: Boolean): Boolean;
begin
  AHasResult := False;
  var Depth := 0;
  for var I := AArrow - 1 downto 0 do
  begin
    var Token := ATokens[I];
    if Token.IsWord(')') or Token.IsWord(']') then
      Inc(Depth)
    else if Token.IsWord('(') or Token.IsWord('[') then
    begin
      if Depth = 0 then
        Exit(False);
      Dec(Depth);
    end
    else if Depth > 0 then
      Continue
    else if Token.IsWord('operator') then
    begin
      AHasResult := True;
      Exit(True);
    end
    else if Token.IsWord('function') or Token.IsWord('procedure') or Token.IsWord('constructor') or Token.IsWord('destructor') then
      Exit(True)
    else if Token.IsWord(':') then
      AHasResult := True
    else if Token.IsWord(';') or Token.IsWord('=>') or Token.IsWord('begin') or Token.IsWord('then') or Token.IsWord('else') or
      Token.IsWord('do') or Token.IsWord('of') and not ATokens[I - 1].IsWord('array') and not ATokens[I - 1].IsWord(']') then
      Exit(False)
    { an assignment or an initial value, not the name of an operator }
    else if (Token.IsWord(':=') or Token.IsWord('=')) and (I > 0) and not ATokens[I - 1].IsWord('operator') and not ATokens[I - 1].IsWord('.') then
      Exit(False);
  end;
  Result := False;
end;

function IsBodyArrow(const ATokens: TArray<TToken>; AArrow: Integer): Boolean;
begin
  var HasResult: Boolean;
  Result := IsBodyArrow(ATokens, AArrow, HasResult);
end;

{ the statement or value that starts at AAt is the body of a routine whose body is a statement }
function IsStatementBody(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  var HasResult := False;
  Result := (AAt > 0) and ATokens[AAt - 1].IsWord('=>') and IsBodyArrow(ATokens, AAt - 1, HasResult) and not HasResult;
end;

function TryHasEnd(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  if not ATokens[AAt].IsWord('try') then
    Exit(False);
  if (AAt = 0) or IsStatementBody(ATokens, AAt) then
    Exit(True);
  var Before := ATokens[AAt - 1];
  Result := not (Before.IsWord('.') or Before.IsOperator or Before.IsWord('(') or Before.IsWord(',') or Before.IsWord('exit') or
    Before.IsWord('yield') or Before.IsWord('?') or Before.IsWord(':') and IsConditionColon(ATokens, AAt - 1));
end;

function TToken.Lower: string;
begin
  Result := if (Kind = tkSymbol) and (Text = '{') then 'begin' else if (Kind = tkSymbol) and (Text = '}') then 'end' else LowerCase(Text);
end;

{ an identifier or a symbol is AWord (identifiers without regard to case) }
function TToken.IsOperator: Boolean;
begin
  if Kind = tkSymbol then
    Exit((Text <> '') and ('|+|-|*|/|**|=|<|>|<=|>=|<>|:=|+=|-=|*=|/=|[|??|??=|=>|').Contains('|' + Text + '|'));
  Result := (Kind = tkIdentifier) and ('|and|or|xor|not|in|div|mod|shl|shr|').Contains('|' + LowerCase(Text) + '|');
end;

function TToken.IsWord(const AWord: string): Boolean;
begin
  Result := ((Kind = tkIdentifier) and SameText(Text, AWord)) or ((Kind = tkSymbol) and ((Text = AWord) or
    (Text = '{') and (AWord = 'begin') or (Text = '}') and (AWord = 'end')));
end;

{ the "?" of "A ? B : C", not that of "A?.B", "A?[1]" or a type }
function IsContextWord(const AWord: string): Boolean;
begin
  Result := (AWord.Length in [4..8]) and '|yield|match|autofree|defer|when|lock|trylock|'.Contains('|' + AWord.ToLower + '|');
end;

function IsContextKeyword(const ALine: string; AAt: Integer): Boolean;
const
  { what goes on behind a name, and so not behind a keyword }
  Followers = '|and|or|xor|not|div|mod|shl|shr|in|is|as|then|do|of|to|downto|else|end|until|except|finally|';
begin
  var Tokens := Tokenize(ALine);
  for var I := 0 to High(Tokens) - 1 do
  begin
    if Tokens[I].Offset <> AAt - 1 then
      Continue;
    if (Tokens[I].Kind <> tkIdentifier) or not IsContextWord(Tokens[I].Text) or
      (I > 0) and (Tokens[I - 1].IsWord('.') or Tokens[I - 1].IsWord('&')) then
      Exit(False);
    var Next := Tokens[I + 1];
    if Next.Kind = tkIdentifier then
      Exit(not Followers.Contains('|' + Next.Lower + '|') or Next.IsWord('not') or Tokens[I].IsWord('lock') and Next.IsWord('do'));
    if Next.Kind in [tkNumber, tkString] then
      Exit(True);
    { "yield (A + B) * 2", "yield [1, 2]", "autofree [1, 2]" }
    Exit(Tokens[I].IsWord('yield') and (Next.IsWord('(') or Next.IsWord('[') or Next.IsWord('-')) or
      Tokens[I].IsWord('autofree') and Next.IsWord('['));
  end;
  Result := False;
end;

function IsQuestion(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  Result := False;
  if not ATokens[AAt].IsWord('?') or (AAt = High(ATokens)) then
    Exit;
  var After := ATokens[AAt + 1];
  if After.IsWord('.') or (After.IsWord('[') or After.IsWord('(')) and (After.Offset = ATokens[AAt].Offset + 1) then
    Exit;
  for var Word in [')', ']', '>', ',', ';', '=', ':='] do
    if After.IsWord(Word) then
      Exit;
  Result := True;
end;

{ "match X of", "match A > 1: ...": not a name called Match (for var Match in ..., Match.Groups, a function's call) }
function IsMatchWord(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  Result := False;
  var Depth := 0;
  for var Ahead := AAt + 1 to High(ATokens) do
  begin
    var Token := ATokens[Ahead];
    if Token.IsWord('(') or Token.IsWord('[') then
      Inc(Depth)
    else if Token.IsWord(')') or Token.IsWord(']') then
    begin
      Dec(Depth);
      if Depth < 0 then
        Exit;
    end
    else if (Depth = 0) and (Token.IsWord('of') or Token.IsWord(':')) then
      { the subject or the condition between them }
      Exit((Ahead > AAt + 1) and not ATokens[AAt + 1].IsWord('.'))
    else if (Token.Kind = tkEnd) or Token.IsWord(';') or Token.IsWord(':=') or (Depth = 0) and (Token.IsWord('do') or
      Token.IsWord('then') or Token.IsWord('begin') or Token.IsWord('case') or Token.IsWord('else') or Token.IsWord('until')) then
      Exit;
  end;
end;

{ past the case or match expression at AAt: after its end, or at what follows the value of its else }
function AfterChoice(const ATokens: TArray<TToken>; AAt: Integer; out AHasEnd: Boolean): Integer;
begin
  AHasEnd := False;
  var Depth := 0;
  var Ifs := 0;
  var Questions := 0;
  var InElse := False;
  Result := AAt + 1;
  while (Result < High(ATokens)) do
  begin
    var Token := ATokens[Result];
    if ATokens[Result - 1].IsWord('.') then
      Inc(Result)
    else if (Token.IsWord('case') or Token.IsWord('match') and IsMatchWord(ATokens, Result)) then
    begin
      var InnerEnds: Boolean;
      Result := AfterChoice(ATokens, Result, InnerEnds);
    end
    else
    begin
      if Token.IsWord('(') or Token.IsWord('[') or Token.IsWord('begin') or TryHasEnd(ATokens, Result) or Token.IsWord('asm') or
        Token.IsWord('record') then
        Inc(Depth)
      else if Token.IsWord('end') and (Depth = 0) then
      begin
        { after an else the end is the block's around it }
        if InElse then
          Exit;
        AHasEnd := True;
        Exit(Result + 1);
      end
      else if Token.IsWord(')') or Token.IsWord(']') or Token.IsWord('end') then
      begin
        if Depth = 0 then
          Exit;
        Dec(Depth);
      end
      else if Depth = 0 then
      begin
        if InElse and (Token.IsWord(';') or Token.IsWord(',')) then
          Exit;
        { "A ? case X of 1: 2; else 3 : 4" }
        if InElse and IsQuestion(ATokens, Result) then
          Inc(Questions)
        else if InElse and Token.IsWord(':') then
        begin
          if Questions = 0 then
            Exit;
          Dec(Questions);
        end;
        if Token.IsWord('if') then
          Inc(Ifs)
        else if Token.IsWord('otherwise') or Token.IsWord('else') then
        begin
          if Ifs > 0 then
            Dec(Ifs)
          else if InElse then
            Exit
          else
            InElse := True;
        end;
      end;
      Inc(Result);
    end;
  end;
end;

{ the ":" at AColon is the one of "A ? B : C" }
function IsConditionColon(const ATokens: TArray<TToken>; AColon: Integer): Boolean;
begin
  Result := False;
  var Depth := 0;
  for var I := AColon - 1 downto 0 do
  begin
    var Token := ATokens[I];
    if Token.IsWord(')') or Token.IsWord(']') then
      Inc(Depth)
    else if Token.IsWord('(') or Token.IsWord('[') then
    begin
      if Depth = 0 then
        Exit;
      Dec(Depth);
    end
    else if Depth = 0 then
    begin
      if Token.IsWord(';') or Token.IsWord(':') or Token.IsWord('of') or Token.IsWord('begin') or Token.IsWord('then') or Token.IsWord('do') then
        Exit;
      if IsQuestion(ATokens, I) then
        Exit(True);
    end;
  end;
end;

function ChoiceHasEnd(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  if not ATokens[AAt].IsWord('case') and not (ATokens[AAt].IsWord('match') and IsMatchWord(ATokens, AAt)) then
    Exit(False);
  if AAt = 0 then
    Exit(True);
  var Before := ATokens[AAt - 1];
  if Before.IsWord('.') then
    Exit(False);
  if IsStatementBody(ATokens, AAt) then
    Exit(True);
  var InExpression := Before.IsOperator or Before.IsWord('(') or Before.IsWord(',') or Before.IsWord('exit') or Before.IsWord('yield') or
    Before.IsWord('?') or Before.IsWord(':') and IsConditionColon(ATokens, AAt - 1);
  for var Word in ['to', 'downto', 'if', 'while', 'until', 'case', 'match', 'when'] do
    InExpression := InExpression or Before.IsWord(Word);
  if not InExpression then
    Exit(True);
  AfterChoice(ATokens, AAt, Result);
  { "(case X of 1: B; else C; end)": the end is allowed in brackets }
  if not Result and Before.IsWord('(') then
  begin
    var Depth := 1;
    var Ahead := AAt;
    while (Ahead < High(ATokens)) and (Depth > 0) do
    begin
      if ATokens[Ahead].IsWord('(') then
        Inc(Depth)
      else if ATokens[Ahead].IsWord(')') then
        Dec(Depth);
      Inc(Ahead);
    end;
    Result := (Depth = 0) and ATokens[Ahead - 2].IsWord('end');
  end;
end;

function PatternType(const ATokens: TArray<TToken>; AVar: Integer): string;
begin
  Result := '';
  if (AVar < 2) or (AVar + 1 > High(ATokens)) or not ATokens[AVar].IsWord('var') or (ATokens[AVar + 1].Kind <> tkIdentifier) then
    Exit;
  { before the members it tests: "TFoo (Size: 3) var Foo" }
  var Last := AVar - 1;
  if ATokens[Last].IsWord(')') then
  begin
    Last := OpenBracket(ATokens, Last);
    if not IsPatternBracket(ATokens, Last) then
      Exit;
    Dec(Last);
  end;
  { a declaration ("; begin var A: T", "; for var A: T in") has no type there }
  var First := TypeNameStart(ATokens, Last);
  if First < 1 then
    Exit;
  { a match's branch: the name and its ":" or its guard }
  if not ATokens[First - 1].IsWord('is') and not IsBranchPlace(ATokens, First, AVar + 2) then
    Exit;
  for var Index := First to Last do
    Result := Result + ATokens[Index].Text;
end;

function IsArgumentName(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  Result := (AAt > 0) and (AAt < High(ATokens)) and (ATokens[AAt].Kind = tkIdentifier) and ATokens[AAt + 1].IsWord(':=') and
    (ATokens[AAt - 1].IsWord('(') or ATokens[AAt - 1].IsWord(','));
end;

function IsPatternVar(const ATokens: TArray<TToken>; AVar: Integer): Boolean;
begin
  if (AVar < 2) or (AVar + 1 > High(ATokens)) or not ATokens[AVar].IsWord('var') or (ATokens[AVar + 1].Kind <> tkIdentifier) then
    Exit(False);
  Result := ATokens[AVar - 1].IsWord(':') and IsPatternBracket(ATokens, OpenBracket(ATokens, AVar)) or
    ATokens[AVar - 1].IsWord(')') and IsPatternBracket(ATokens, OpenBracket(ATokens, AVar - 1)) or (PatternType(ATokens, AVar) <> '');
end;

function LambdaArrow(const ATokens: TArray<TToken>; AAt: Integer): Integer;
begin
  Result := -1;
  if (AAt < 0) or (AAt + 1 > High(ATokens)) or ((AAt > 0) and ATokens[AAt - 1].IsWord('.')) then
    Exit;
  var After := AAt + 1;
  if ATokens[AAt].IsWord('(') then
  begin
    while (After < High(ATokens)) and ((ATokens[After].Kind = tkIdentifier) or ATokens[After].IsWord(',')) do
      Inc(After);
    if not ATokens[After].IsWord(')') then
      Exit;
    Inc(After);
  end
  else if ATokens[AAt].Kind <> tkIdentifier then
    Exit;
  if (After <= High(ATokens)) and ATokens[After].IsWord('=>') and not IsBodyArrow(ATokens, After) then
    Result := After;
end;

function LambdaStart(const ATokens: TArray<TToken>; AArrow: Integer): Integer;
begin
  Result := AArrow - 1;
  if (Result > 0) and ATokens[Result].IsWord(')') then
    while (Result > 0) and not ATokens[Result].IsWord('(') do
      Dec(Result);
end;

function LambdaEnd(const ATokens: TArray<TToken>; AArrow: Integer): Integer;
begin
  var IsRoutine := IsBodyArrow(ATokens, AArrow);
  var Brackets := 0;
  var Blocks := 0;
  var Ifs := 0;
  { the try expressions whose handlers follow: "try A except on E: T do B; on ...; else C" }
  var Tries := 0;
  var InHandler := False;
  var Index := AArrow + 1;
  while Index < High(ATokens) do
  begin
    var Token := ATokens[Index];
    if ATokens[Index - 1].IsWord('.') then
    begin
      Inc(Index);
      Continue;
    end;
    if Token.IsWord('begin') or Token.IsWord('repeat') or Token.IsWord('asm') or TryHasEnd(ATokens, Index) or
      ChoiceHasEnd(ATokens, Index) then
      Inc(Blocks)
    else if Token.IsWord('case') or Token.IsWord('match') and IsMatchWord(ATokens, Index) then
    begin
      { an expression without an end: to what follows the value of its else }
      var HasEnd: Boolean;
      Index := AfterChoice(ATokens, Index, HasEnd);
      Continue;
    end
    else if (Blocks > 0) and (Token.IsWord('end') or Token.IsWord('until')) then
    begin
      Dec(Blocks);
      if (Blocks = 0) and (Brackets = 0) and ATokens[AArrow + 1].IsWord('begin') then
        Exit(Index);
    end
    else if Blocks = 0 then
    begin
      if Token.IsWord('(') or Token.IsWord('[') then
        Inc(Brackets)
      else if (Token.IsWord(')') or Token.IsWord(']')) and (Brackets > 0) then
        Dec(Brackets)
      else if (Tries > 0) and (Brackets = 0) and Token.IsWord(';') and (ATokens[Index + 1].IsWord('on') or ATokens[Index + 1].IsWord('else')) then
        Inc(Index)
      else if Token.IsWord(')') or Token.IsWord(']') or Token.IsWord(';') and (Brackets = 0) or Token.IsWord('end') or Token.IsWord('until') then
        Break
      else if Brackets = 0 then
      begin
        if Token.IsWord('if') then
          Inc(Ifs)
        else if Token.IsWord('else') and (Ifs > 0) then
          Dec(Ifs)
        else if Token.IsWord('try') then
          Inc(Tries)
        else if (Tries > 0) and Token.IsWord('on') then
          InHandler := True
        else if InHandler then
          InHandler := not Token.IsWord('do')
        { in a routine's body these belong to its statement }
        else if not IsRoutine and (Token.IsWord(',') or Token.IsWord('else') or Token.IsWord('do') or Token.IsWord('of') or Token.IsWord('to') or
          Token.IsWord('downto') or Token.IsWord('then') and (Ifs = 0)) then
          Break;
      end;
    end;
    Inc(Index);
  end;
  Result := Index - 1;
end;

function QuoteRun(const AText: string; AAt: Integer): Integer;
begin
  Result := 0;
  while (AAt + Result <= Length(AText)) and (AText[AAt + Result] = '''') do
    Inc(Result);
end;

function IsBodyBrace(const AText: string; AAt: Integer): Boolean;
begin
  if (Copy(AText, AAt, 1) <> '{') or (Copy(AText, AAt + 1, 1) = '$') then
    Exit(False);
  Dec(AAt);
  while (AAt > 0) and CharInSet(AText[AAt], [' ', #9]) do
    Dec(AAt);
  Result := (AAt > 1) and (AText[AAt] = '>') and (AText[AAt - 1] = '=');
end;

function Tokenize(const AText: string): TArray<TToken>;
var
  Tokens: TArray<TToken>;
  Count: Integer;
  Position: Integer;   { 1-based index into AText }
  Line, LineStart: Integer;

  procedure Add(AKind: TTokenKind; AStart, AStop: Integer; ALine, AColumn: Integer);
  begin
    if Count = Length(Tokens) then
      SetLength(Tokens, Count * 2 + 64);
    Tokens[Count].Kind := AKind;
    Tokens[Count].Text := Copy(AText, AStart, AStop - AStart);
    Tokens[Count].Line := ALine;
    Tokens[Count].Column := AColumn;
    Tokens[Count].Offset := AStart - 1;
    Inc(Count);
  end;

  function Current: Char;
  begin
    Result := if Position <= Length(AText) then AText[Position] else #0;
  end;

  function Next(AAhead: Integer = 1): Char;
  begin
    Result := if Position + AAhead <= Length(AText) then AText[Position + AAhead] else #0;
  end;

  { one character on, counting lines (CR LF, LF, CR) }
  procedure Step;
  begin
    if Current = #10 then
    begin
      Inc(Line);
      LineStart := Position + 1;
    end
    else if (Current = #13) and (Next <> #10) then
    begin
      Inc(Line);
      LineStart := Position + 1;
    end;
    Inc(Position);
  end;

  function IsIdentStart(AChar: Char): Boolean;
  begin
    Result := CharInSet(AChar, ['A'..'Z', 'a'..'z', '_']) or (Ord(AChar) > 127);
  end;

  function IsIdentPart(AChar: Char): Boolean;
  begin
    Result := IsIdentStart(AChar) or CharInSet(AChar, ['0'..'9']);
  end;

  { a quoted string from the quote at Position (doubled quotes inside), and #13 / #$0D codes joined to it }
  procedure QuotedTail;
  begin
    while True do
    begin
      if Current = '''' then
      begin
        Step;
        while (Position <= Length(AText)) and not CharInSet(Current, [#10, #13]) do
        begin
          if Current = '''' then
          begin
            if Next = '''' then
            begin
              Step;
              Step;
              Continue;
            end;
            Break;
          end;
          Step;
        end;
        if Current = '''' then
          Step;
      end
      else if Current = '#' then
      begin
        Step;
        if Current = '$' then
          Step;
        while CharInSet(Current, ['0'..'9', 'A'..'F', 'a'..'f']) do
          Step;
      end
      else
        Break;
    end;
  end;

begin
  Tokens := nil;
  Count := 0;
  Position := 1;
  Line := 1;
  LineStart := 1;
  while Position <= Length(AText) do
  begin
    var Ch := Current;
    var Start := Position;
    var StartLine := Line;
    var StartColumn := Position - LineStart + 1;
    { white space }
    if CharInSet(Ch, [' ', #9, #10, #13, #12]) or (Ch = #$FEFF) then
    begin
      Step;
      Continue;
    end;
    { // comment }
    if (Ch = '/') and (Next = '/') then
    begin
      while (Position <= Length(AText)) and not CharInSet(Current, [#10, #13]) do
        Step;
      Continue;
    end;
    // a brace comment, or a directive in braces
    if (Ch = '{') and not IsBodyBrace(AText, Position) then
    begin
      var IsDirective := Next = '$';
      while (Position <= Length(AText)) and (Current <> '}') do
        Step;
      Step;
      if IsDirective then
        Add(tkDirective, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { (* comment *) or (*$directive*) }
    if (Ch = '(') and (Next = '*') then
    begin
      var IsDirective := Next(2) = '$';
      Step;
      Step;
      while (Position <= Length(AText)) and not ((Current = '*') and (Next = ')')) do
        Step;
      Step;
      Step;
      if IsDirective then
        Add(tkDirective, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { ''' multi-line string ''' (the closing quotes first on their line; ''''' and so on: as many close it) }
    var Quotes := QuoteRun(AText, Position);
    if (Quotes >= 3) and Odd(Quotes) and CharInSet(Next(Quotes), [#10, #13]) then
    begin
      for var Quote := 1 to Quotes do
        Step;
      var LineBlank := False;
      while Position <= Length(AText) do
      begin
        if LineBlank and (Current = '''') and (QuoteRun(AText, Position) = Quotes) then
        begin
          for var Quote := 1 to Quotes do
            Step;
          Break;
        end;
        LineBlank := CharInSet(Current, [#10, #13]) or LineBlank and CharInSet(Current, [' ', #9]);
        Step;
      end;
      Add(tkString, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { `a string, over lines too` (`` inside it is a `) }
    if Ch = '`' then
    begin
      Step;
      while Position <= Length(AText) do
      begin
        if Current = '`' then
        begin
          if Next <> '`' then
            Break;
          Step;
        end;
        Step;
      end;
      Step;
      Add(tkString, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { $'interpolated' - a string; the expressions in it are not looked into }
    if (Ch = '$') and (Next = '''') then
    begin
      Step;
      QuotedTail;
      Add(tkString, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { 'string', #13, #$0D and their joins }
    if (Ch = '''') or ((Ch = '#') and CharInSet(Next, ['0'..'9', '$'])) then
    begin
      QuotedTail;
      Add(tkString, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { &keyword as an identifier }
    if (Ch = '&') and IsIdentStart(Next) then
    begin
      Step;
      while IsIdentPart(Current) do
        Step;
      Add(tkIdentifier, Start + 1, Position, StartLine, StartColumn);
      Continue;
    end;
    if IsIdentStart(Ch) then
    begin
      while IsIdentPart(Current) do
        Step;
      Add(tkIdentifier, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { numbers: 12, 1.5e-3, $FF, %1010, &17, 1_000 }
    if CharInSet(Ch, ['0'..'9']) or ((Ch = '$') and CharInSet(Next, ['0'..'9', 'A'..'F', 'a'..'f'])) or
      ((Ch = '%') and CharInSet(Next, ['0', '1'])) or ((Ch = '&') and CharInSet(Next, ['0'..'7'])) then
    begin
      if CharInSet(Ch, ['$', '%', '&']) then
        Step;
      while CharInSet(Current, ['0'..'9', 'A'..'F', 'a'..'f', '_']) do
        Step;
      { a fraction (not the .. of a range) and an exponent }
      if (Current = '.') and CharInSet(Next, ['0'..'9']) then
      begin
        Step;
        while CharInSet(Current, ['0'..'9', '_']) do
          Step;
      end;
      if CharInSet(Current, ['e', 'E']) and (CharInSet(Next, ['0'..'9']) or (CharInSet(Next, ['+', '-']) and
        CharInSet(Next(2), ['0'..'9']))) then
      begin
        Step;
        if CharInSet(Current, ['+', '-']) then
          Step;
        while CharInSet(Current, ['0'..'9']) do
          Step;
      end;
      Add(tkNumber, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    { symbols: the longer ones first. "?." and "?[" are a "?" before the dot or the bracket }
    if (Ch = '?') and (Next = '?') and (Next(2) = '=') then
    begin
      Step;
      Step;
      Step;
      Add(tkSymbol, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    var Pair := Ch + Next;
    if (Pair = ':=') or (Pair = '..') or (Pair = '<=') or (Pair = '>=') or (Pair = '<>') or (Pair = '+=') or
      (Pair = '-=') or (Pair = '*=') or (Pair = '/=') or (Pair = '**') or (Pair = '(.') or (Pair = '.)') or (Pair = '??') or
      (Pair = '=>') then
    begin
      Step;
      Step;
      Add(tkSymbol, Start, Position, StartLine, StartColumn);
      Continue;
    end;
    Step;
    Add(tkSymbol, Start, Position, StartLine, StartColumn);
  end;
  Add(tkEnd, Position, Position, Line, Position - LineStart + 1);
  SetLength(Tokens, Count);
  Result := Tokens;
end;

end.
