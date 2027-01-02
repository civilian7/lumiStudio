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

  { bkRecord: a union too; bkType: class, object, interface, type helper }
  TBlockKind = (bkNone, bkStatement, bkChoice, bkRepeat, bkRecord, bkType);

{ the brace at AAt (1-based) of AText is the begin of a lambda's body and no comment: it follows the => on
  its line }
function IsBodyBrace(const AText: string; AAt: Integer): Boolean;
{ AText's tokens; the last one is tkEnd at the end of the text. The braces of a lambda's body are symbols that IsWord takes
  for begin and end. An interpolated $'...' is one tkString, or with AIntoStrings its parts: a tkString for each piece of
  text (and for a value's format), and the code of each value between a "(" and a ")" that stand for its braces }
function Tokenize(const AText: string; AIntoStrings: Boolean = False): TArray<TToken>;
{ True if the string AText (a tkString's Text) has its closing quote, False for one cut by the line's end }
function IsStringClosed(const AText: string): Boolean;
{ True if a comment of AText is not closed by the text's end. AComment: its opening bracket and where it is }
function FindOpenComment(const AText: string; out AComment: TToken): Boolean;
{ the case or match at AAt is a block its own end closes: a statement, or an expression without an else ("X := case A of
  1: B; else C;" has no end, "X := match A of 1: B; _: C; end;" has). False for a name called Match }
function ChoiceHasEnd(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ True if the try at AAt is a statement, which its own end closes. "X := try A except B;" has no end }
function TryHasEnd(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ True if the class, object or interface at AAt has members and an end: not "class of", a forward "class;" or "class(TBase);" }
function TypeHasBody(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ True if the record at AAt has members and an end, False for the constraint of a type parameter: "<T: record>" }
function RecordHasBody(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ True if the word at AAt opens a "union ... end" of a record, False for a name called Union }
function IsUnion(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ the block the token at AAt opens, which an end (an until for bkRepeat) closes; bkNone when it opens none.
  AInRecord: the innermost open block is a bkRecord, whose variant part (case) has no end of its own }
function BlockAt(const ATokens: TArray<TToken>; AAt: Integer; AInRecord: Boolean): TBlockKind;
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
function IsValuePlace(const ATokens: TArray<TToken>; AAt: Integer): Boolean; forward;

const
  { what goes on behind a name, and so not behind a keyword }
  Followers = '|and|or|xor|not|div|mod|shl|shr|in|is|as|then|do|of|to|downto|else|end|until|except|finally|';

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
  Result := (AAt = 0) or not ATokens[AAt - 1].IsWord('.') and not IsValuePlace(ATokens, AAt);
end;

function TypeHasBody(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  var Ahead := AAt + 1;
  if (Ahead <= High(ATokens)) and (ATokens[Ahead].IsWord('abstract') or ATokens[Ahead].IsWord('sealed')) then
    Inc(Ahead);
  if (Ahead <= High(ATokens)) and ATokens[Ahead].IsWord('(') then
    Ahead := CloseBracket(ATokens, Ahead) + 1;
  Result := (Ahead <= High(ATokens)) and (ATokens[Ahead].Kind <> tkEnd) and not ATokens[Ahead].IsWord(';') and
    not ATokens[Ahead].IsWord('of');
end;

function RecordHasBody(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  Result := ATokens[AAt].IsWord('record');
  if Result and (AAt < High(ATokens)) then
    for var Word in ['>', ',', ';'] do
      if ATokens[AAt + 1].IsWord(Word) then
        Exit(False);
end;

function IsUnion(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  Result := ATokens[AAt].IsWord('union') and (AAt > 0) and not ATokens[AAt - 1].IsWord('.') and (AAt < High(ATokens)) and
    (ATokens[AAt + 1].Kind = tkIdentifier) and not Followers.Contains('|' + ATokens[AAt + 1].Lower + '|');
end;

function BlockAt(const ATokens: TArray<TToken>; AAt: Integer; AInRecord: Boolean): TBlockKind;
begin
  var Token := ATokens[AAt];
  var Before := if AAt > 0 then ATokens[AAt - 1] else Default(TToken);
  Result := bkNone;
  if Before.IsWord('.') then
    Exit;
  if Token.IsWord('begin') or Token.IsWord('asm') or TryHasEnd(ATokens, AAt) then
    Result := bkStatement
  else if Token.IsWord('repeat') then
    Result := bkRepeat
  else if not AInRecord and ChoiceHasEnd(ATokens, AAt) then
    Result := bkChoice
  else if RecordHasBody(ATokens, AAt) or AInRecord and IsUnion(ATokens, AAt) then
    Result := bkRecord
  else if (Token.IsWord('class') or Token.IsWord('object') or Token.IsWord('interface') or Token.IsWord('dispinterface')) and
    (Before.IsWord('=') or Before.IsWord('packed')) and TypeHasBody(ATokens, AAt) then
    Result := bkType
  { class and record helpers open at class and record }
  else if Token.IsWord('helper') and Before.IsWord('type') then
    Result := bkType;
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

{ the if, case, match or try that the "then", "else", "except" or label's ":" at AAt belongs to, -1 when none is found
  without going over a block: that is a statement's, as an expression has none outside brackets }
function ExpressionOwner(const ATokens: TArray<TToken>; AAt: Integer): Integer;
begin
  Result := -1;
  var Part := ATokens[AAt];
  var Depth := 0;
  { the if, case or try to pass or find }
  var Waiting := 1;
  for var I := AAt - 1 downto 0 do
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
    else if (Depth > 0) or (I > 0) and ATokens[I - 1].IsWord('.') then
      Continue
    else if Token.IsWord('end') or Token.IsWord('begin') or Token.IsWord('do') or Token.IsWord('until') or Token.IsWord('repeat') or
      Token.IsWord('finally') or Token.IsWord(';') and (Part.IsWord('then') or Part.IsWord('except')) then
      Exit
    else if Part.IsWord('except') then
    begin
      if Token.IsWord('except') then
        Inc(Waiting)
      else if Token.IsWord('try') then
        Dec(Waiting);
    end
    else if Part.IsWord('then') then
    begin
      if Token.IsWord('then') then
        Inc(Waiting)
      else if Token.IsWord('if') then
        Dec(Waiting);
    end
    else if Token.IsWord('else') then
      Inc(Waiting)
    else if Token.IsWord('if') or Token.IsWord('case') or Token.IsWord('match') and IsMatchWord(ATokens, I) then
      Dec(Waiting);
    if Waiting = 0 then
      Exit(I);
  end;
end;

{ a value has to follow where AAt is, so what stands there is an expression: after an operator, a bracket or a comma, and in
  a branch of an if, case, match or try that is an expression itself }
function IsValuePlace(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  while AAt > 0 do
  begin
    if IsStatementBody(ATokens, AAt) then
      Exit(False);
    var Before := ATokens[AAt - 1];
    if Before.IsOperator then
      Exit(True);
    for var Word in ['(', ',', 'exit', 'yield', '?', 'to', 'downto', 'if', 'while', 'until', 'case', 'match', 'when'] do
      if Before.IsWord(Word) then
        Exit(True);
    if Before.IsWord(':') and IsConditionColon(ATokens, AAt - 1) then
      Exit(True);
    if Before.IsWord('try') then
      Dec(AAt)
    else if Before.IsWord('then') or Before.IsWord('else') or Before.IsWord('except') or Before.IsWord(':') then
      AAt := ExpressionOwner(ATokens, AAt - 1)
    else
      Exit(False);
  end;
  Result := False;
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
  if not IsValuePlace(ATokens, AAt) then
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

type
  { what was not closed: IsStringOpen an interpolated string, Comment a comment (tkEnd when none) }
  TUnclosed = record
    IsStringOpen: Boolean;
    Comment: TToken;
  end;

{ the tokens of AText and what was not closed in it; Tokenize, IsStringClosed and FindOpenComment are made from it }
function ReadTokens(const AText: string; AIntoStrings: Boolean; out AUnclosed: TUnclosed): TArray<TToken>;
var
  Tokens: TArray<TToken>;
  Count: Integer;
  Position: Integer;   { 1-based index into AText }
  Line, LineStart: Integer;
  { the interpolated strings Position is in }
  Nesting: Integer;
  { the interpolated string being read has no end; its values may go over lines (not once one of them had no end: what is
    behind it is code again) }
  IsCut, OverLines: Boolean;
  Unclosed: TUnclosed;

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

  { a word at AAt that starts a type, and no value }
  function IsTypeWordAt(AAt: Integer): Boolean;
  begin
    while (AAt <= Length(AText)) and CharInSet(AText[AAt], [' ', #9]) do
      Inc(AAt);
    var Stop := AAt;
    while (Stop <= Length(AText)) and IsIdentPart(AText[Stop]) do
      Inc(Stop);
    Result := '|class|record|interface|dispinterface|object|packed|array|set|procedure|function|reference|type|'.Contains(
      '|' + LowerCase(Copy(AText, AAt, Stop - AAt)) + '|') and (Stop > AAt);
  end;

  procedure ReadInterpolated; forward;

  { one token on, or the white space or comment at Position }
  procedure ReadToken;

    { the comment that starts where the token does is not closed }
    procedure NoteComment(const AOpening: string; AStart, ALine, AColumn: Integer);
    begin
      Unclosed.Comment.Kind := tkSymbol;
      Unclosed.Comment.Text := AOpening;
      Unclosed.Comment.Line := ALine;
      Unclosed.Comment.Column := AColumn;
      Unclosed.Comment.Offset := AStart - 1;
    end;

  begin
    var Ch := Current;
    var Start := Position;
    var StartLine := Line;
    var StartColumn := Position - LineStart + 1;
    { white space }
    if CharInSet(Ch, [' ', #9, #10, #13, #12]) or (Ch = #$FEFF) then
    begin
      Step;
      Exit;
    end;
    { // comment }
    if (Ch = '/') and (Next = '/') then
    begin
      while (Position <= Length(AText)) and not CharInSet(Current, [#10, #13]) do
        Step;
      Exit;
    end;
    // a brace comment, or a directive in braces
    if (Ch = '{') and not IsBodyBrace(AText, Position) then
    begin
      var IsDirective := Next = '$';
      while (Position <= Length(AText)) and (Current <> '}') do
        Step;
      if Position > Length(AText) then
        NoteComment('{', Start, StartLine, StartColumn);
      Step;
      if IsDirective then
        Add(tkDirective, Start, Position, StartLine, StartColumn);
      Exit;
    end;
    { (* comment *) or (*$directive*) }
    if (Ch = '(') and (Next = '*') then
    begin
      var IsDirective := Next(2) = '$';
      Step;
      Step;
      while (Position <= Length(AText)) and not ((Current = '*') and (Next = ')')) do
        Step;
      if Position > Length(AText) then
        NoteComment('(*', Start, StartLine, StartColumn);
      Step;
      Step;
      if IsDirective then
        Add(tkDirective, Start, Position, StartLine, StartColumn);
      Exit;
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
      Exit;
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
      Exit;
    end;
    // $'text {Value}'
    if (Ch = '$') and (Next = '''') then
    begin
      ReadInterpolated;
      Exit;
    end;
    { 'string', #13, #$0D and their joins }
    if (Ch = '''') or ((Ch = '#') and CharInSet(Next, ['0'..'9', '$'])) then
    begin
      QuotedTail;
      Add(tkString, Start, Position, StartLine, StartColumn);
      Exit;
    end;
    { &keyword as an identifier }
    if (Ch = '&') and IsIdentStart(Next) then
    begin
      Step;
      while IsIdentPart(Current) do
        Step;
      Add(tkIdentifier, Start + 1, Position, StartLine, StartColumn);
      Exit;
    end;
    if IsIdentStart(Ch) then
    begin
      while IsIdentPart(Current) do
        Step;
      Add(tkIdentifier, Start, Position, StartLine, StartColumn);
      Exit;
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
      Exit;
    end;
    { symbols: the longer ones first. "?." and "?[" are a "?" before the dot or the bracket }
    if (Ch = '?') and (Next = '?') and (Next(2) = '=') then
    begin
      Step;
      Step;
      Step;
      Add(tkSymbol, Start, Position, StartLine, StartColumn);
      Exit;
    end;
    var Pair := Ch + Next;
    { "TPair<A>=class": the end of the type parameters }
    if (Pair = '>=') and IsTypeWordAt(Position + 2) then
      Pair := '';
    if (Pair = ':=') or (Pair = '..') or (Pair = '<=') or (Pair = '>=') or (Pair = '<>') or (Pair = '+=') or
      (Pair = '-=') or (Pair = '*=') or (Pair = '/=') or (Pair = '**') or (Pair = '(.') or (Pair = '.)') or (Pair = '??') or
      (Pair = '=>') then
    begin
      Step;
      Step;
      Add(tkSymbol, Start, Position, StartLine, StartColumn);
      Exit;
    end;
    Step;
    Add(tkSymbol, Start, Position, StartLine, StartColumn);
  end;

  { the code of a value from Position on, to the brace that closes it or the ":" of its format; IsCut when neither comes.
    As the compiler reads it: a comment, a string or a lambda's body in it has braces of its own, and the ":" of a case's
    label, of "A ? B : C" or of "on E: T" is the expression's }
  procedure ReadValue;
  var
    { what waits for its other part: ( a bracket, the brace of a lambda's body, b a begin, c a case or match, i an if, t a try, o an
      "on E: T", ? a condition }
    Waiting: string;

    function Last: Char;
    begin
      Result := if Waiting = '' then #0 else Waiting[Length(Waiting)];
    end;

    procedure Drop;
    begin
      SetLength(Waiting, Length(Waiting) - 1);
    end;

    { at a closing bracket or brace: what was left open in it goes too }
    procedure CloseTo(AOpening: Char);
    begin
      if Waiting.Contains(AOpening) then
        Waiting := Copy(Waiting, 1, Waiting.LastIndexOf(AOpening));
    end;

    { the first character from Position on that is no blank }
    function Ahead: Char;
    begin
      var At := Position;
      while (At <= Length(AText)) and CharInSet(AText[At], [' ', #9, #10, #13]) do
        Inc(At);
      Result := if At <= Length(AText) then AText[At] else #0;
    end;

  begin
    Waiting := '';
    var FirstLine := Line;
    var First := Count;

    while not IsCut do
    begin
      if (Position > Length(AText)) or not OverLines and (Line > FirstLine) then
      begin
        IsCut := True;
        Exit;
      end;
      if (Current = '}') and not Waiting.Contains('{') then
        Exit;
      var IsOutside := not (Waiting.Contains('(') or Waiting.Contains('{') or Waiting.Contains('b'));
      if IsOutside and (Current = ':') and (Next <> '=') then
      begin
        if not CharInSet(Last, ['?', 'o', 'c']) then
          Exit;
        if Last <> 'c' then
          Drop;
      end
      else if IsOutside and (Current = ';') then
      begin
        { an expression has one after a branch only }
        if not Waiting.Contains('c') and not Waiting.Contains('t') then
        begin
          IsCut := True;
          Exit;
        end;
        while not CharInSet(Last, ['c', 't']) do
          Drop;
      end;

      var Before := Count;
      var Start := Position;
      ReadToken;
      if IsCut or (Count <> Before + 1) then
        Continue;
      var Token := Tokens[Before];
      if Token.Kind = tkSymbol then
      begin
        if (Token.Text = '(') or (Token.Text = '[') then
          Waiting := Waiting + '('
        else if (Token.Text = ')') or (Token.Text = ']') then
          CloseTo('(')
        else if Token.Text = '{' then
          Waiting := Waiting + '{'
        else if Token.Text = '}' then
          CloseTo('{')
        { not "A?.B", "A?[1]" or a type's }
        else if (Token.Text = '?') and not CharInSet(Current, ['.', '[', '(']) and
          not CharInSet(Ahead, [')', ']', '}', '>', ',', ';', '=', ':']) then
          Waiting := Waiting + '?';
        Continue;
      end;
      if (Token.Kind <> tkIdentifier) or (AText[Start] = '&') or (Before > First) and Tokens[Before - 1].IsWord('.') then
        Continue;
      if Token.IsWord('case') then
        Waiting := Waiting + 'c'
      { not a name or a call }
      else if Token.IsWord('match') then
      begin
        if not CharInSet(Ahead, ['.', ')', ']', '}', ':', ',', ';', '=', '[', #0]) and (Current <> '(') then
          Waiting := Waiting + 'c';
      end
      else if Token.IsWord('if') then
        Waiting := Waiting + 'i'
      else if Token.IsWord('begin') then
        Waiting := Waiting + 'b'
      else if Token.IsWord('try') then
        Waiting := Waiting + 't'
      else if Token.IsWord('on') and (Last = 't') then
        Waiting := Waiting + 'o'
      else if Token.IsWord('do') and (Last = 'o') then
        Drop
      else if Token.IsWord('else') and CharInSet(Last, ['i', 'c']) then
        Drop
      else if Token.IsWord('end') and CharInSet(Last, ['b', 'c', 't']) then
        Drop;
    end;
  end;

  { an interpolated string from its "$" at Position to its closing quote. One without an end goes to the next quote, or to
    the end of the line, as any other string }
  procedure ReadInterpolated;
  var
    { the piece of text being read starts there }
    Piece: Integer;

    { the piece up to Position }
    procedure AddPiece;
    begin
      if Position > Piece then
        Add(tkString, Piece, Position, Line, Piece - LineStart + 1);
    end;

    { the brace at Position, as the bracket ABracket }
    procedure AddBrace(const ABracket: string);
    begin
      AddPiece;
      Add(tkSymbol, Position, Position + 1, Line, Position - LineStart + 1);
      Tokens[Count - 1].Text := ABracket;
      Step;
      Piece := Position;
    end;

  begin
    var First := Count;
    var Start := Position;
    var StartLine := Line;
    var StartOfLine := LineStart;
    var Comment := Unclosed.Comment;
    Piece := Start;
    Inc(Nesting);
    { no program's: the reader calls itself for each }
    if Nesting > 50 then
      IsCut := True;
    Step;
    Step;
    while not IsCut do
    begin
      if (Position > Length(AText)) or CharInSet(Current, [#10, #13]) then
        IsCut := True
      else if (Next = Current) and CharInSet(Current, ['''', '{', '}']) then
      begin
        Step;
        Step;
      end
      else if Current = '''' then
      begin
        Step;
        Break;
      end
      else if Current = '{' then
      begin
        AddBrace('(');
        ReadValue;
        if IsCut then
          Break;
        { the format: all up to the brace }
        Piece := Position;
        while (Position <= Length(AText)) and not CharInSet(Current, ['}', #10, #13]) do
          Step;
        if Current = '}' then
          AddBrace(')')
        else
          IsCut := True;
      end
      else
        Step;
    end;
    Dec(Nesting);

    if IsCut and (Nesting > 0) then
      Exit;
    if IsCut then
    begin
      IsCut := False;
      OverLines := False;
      Unclosed.IsStringOpen := True;
      Unclosed.Comment := Comment;
      Count := First;
      Position := Start + 1;
      Line := StartLine;
      LineStart := StartOfLine;
      QuotedTail;
      Add(tkString, Start, Position, StartLine, Start - LineStart + 1);
    end
    else if AIntoStrings then
      AddPiece
    else
    begin
      Count := First;
      Add(tkString, Start, Position, StartLine, Start - StartOfLine + 1);
    end;
  end;

begin
  Tokens := nil;
  Count := 0;
  Position := 1;
  Line := 1;
  LineStart := 1;
  Nesting := 0;
  IsCut := False;
  OverLines := True;
  Unclosed := Default(TUnclosed);
  Unclosed.Comment.Kind := tkEnd;
  while Position <= Length(AText) do
    ReadToken;
  Add(tkEnd, Position, Position, Line, Position - LineStart + 1);
  SetLength(Tokens, Count);
  AUnclosed := Unclosed;
  Result := Tokens;
end;

function Tokenize(const AText: string; AIntoStrings: Boolean): TArray<TToken>;
begin
  var Unclosed: TUnclosed;
  Result := ReadTokens(AText, AIntoStrings, Unclosed);
end;

function IsStringClosed(const AText: string): Boolean;
begin
  if AText.StartsWith('$') then
  begin
    var Unclosed: TUnclosed;
    ReadTokens(AText, False, Unclosed);
    Exit(not Unclosed.IsStringOpen);
  end;
  { a multi-line string has its own end }
  var Quotes := QuoteRun(AText, 1);
  if (Quotes >= 3) and Odd(Quotes) and (Quotes < Length(AText)) and CharInSet(AText[Quotes + 1], [#10, #13]) then
    Exit(True);
  Result := True;
  for var Ch in AText do
    if Ch = '''' then
      Result := not Result;
end;

function FindOpenComment(const AText: string; out AComment: TToken): Boolean;
begin
  var Unclosed: TUnclosed;
  ReadTokens(AText, False, Unclosed);
  AComment := Unclosed.Comment;
  Result := AComment.Kind <> tkEnd;
end;

end.
