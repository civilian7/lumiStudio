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
{ the type before the var at AVar of a type pattern ("X is TFoo var Foo", "TFoo var Foo:" in match); '' when it declares
  something else }
function PatternType(const ATokens: TArray<TToken>; AVar: Integer): string;
{ the token at AAt is the "?" of "A ? B : C", not that of "A?.B", "A?[1]" or of a type (Integer?) }
function IsQuestion(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ the name at AAt is the one of a named argument: "Draw('a', Height := 5)" }
function IsArgumentName(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
{ the "=>" of the lambda whose parameters start at AAt ("X => ...", "(A, B) => ...", "() => ..."), -1 when none starts there }
function LambdaArrow(const ATokens: TArray<TToken>; AAt: Integer): Integer;
{ the first token of the lambda with the "=>" at AArrow: its name, or the "(" of its names }
function LambdaStart(const ATokens: TArray<TToken>; AArrow: Integer): Integer;
{ the last token of the body after the "=>" at AArrow: the end of its begin, or of its expression }
function LambdaEnd(const ATokens: TArray<TToken>; AArrow: Integer): Integer;
{ how many ' there are from AAt on (1-based) }
function QuoteRun(const AText: string; AAt: Integer): Integer;

implementation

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
      if Token.IsWord('(') or Token.IsWord('[') or Token.IsWord('begin') or Token.IsWord('try') or Token.IsWord('asm') or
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
  var InExpression := Before.IsOperator or Before.IsWord('(') or Before.IsWord(',') or Before.IsWord('exit') or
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
  var First := AVar - 1;
  { the arguments of a generic type }
  if ATokens[First].IsWord('>') then
  begin
    while (First > 0) and not ATokens[First].IsWord('<') do
      Dec(First);
    Dec(First);
  end;
  if (First < 1) or (ATokens[First].Kind <> tkIdentifier) then
    Exit;
  { a declaration: "; begin var A: T", "; for var A: T in" }
  if ATokens[First].IsWord('begin') or ATokens[First].IsWord('for') or ATokens[First].IsWord('try') or ATokens[First].IsWord('repeat') or
    ATokens[First].IsWord('else') or ATokens[First].IsWord('finally') or ATokens[First].IsWord('except') or ATokens[First].IsWord('initialization') or
    ATokens[First].IsWord('finalization') then
    Exit;
  while (First > 2) and ATokens[First - 1].IsWord('.') and (ATokens[First - 2].Kind = tkIdentifier) do
    Dec(First, 2);
  var Before := ATokens[First - 1];
  { a match's branch: the name and its ":" or its guard }
  var After := ATokens[AVar + 2];
  if not Before.IsWord('is') and not ((Before.IsWord('of') or Before.IsWord(';') or Before.IsWord(',') or Before.IsWord('end')) and
    (After.IsWord(':') or After.IsWord('when') or After.IsWord(','))) then
    Exit;
  for var Index := First to AVar - 1 do
    Result := Result + ATokens[Index].Text;
end;

function IsArgumentName(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  Result := (AAt > 0) and (AAt < High(ATokens)) and (ATokens[AAt].Kind = tkIdentifier) and ATokens[AAt + 1].IsWord(':=') and
    (ATokens[AAt - 1].IsWord('(') or ATokens[AAt - 1].IsWord(','));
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
  if (After <= High(ATokens)) and ATokens[After].IsWord('=>') then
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
  var Brackets := 0;
  var Blocks := 0;
  var Ifs := 0;
  var Index := AArrow + 1;
  while Index < High(ATokens) do
  begin
    var Token := ATokens[Index];
    if ATokens[Index - 1].IsWord('.') then
    begin
      Inc(Index);
      Continue;
    end;
    if Token.IsWord('begin') or Token.IsWord('repeat') or Token.IsWord('asm') or (Blocks > 0) and Token.IsWord('try') or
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
      else if Token.IsWord(')') or Token.IsWord(']') or Token.IsWord(';') or Token.IsWord('end') or Token.IsWord('until') then
        Break
      else if Brackets = 0 then
      begin
        if Token.IsWord('if') then
          Inc(Ifs)
        else if Token.IsWord('else') and (Ifs > 0) then
          Dec(Ifs)
        else if Token.IsWord(',') or Token.IsWord('else') or Token.IsWord('do') or Token.IsWord('of') or Token.IsWord('to') or
          Token.IsWord('downto') or Token.IsWord('then') and (Ifs = 0) then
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
