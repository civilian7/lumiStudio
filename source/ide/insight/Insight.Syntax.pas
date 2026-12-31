unit Insight.Syntax;

{ The editor's Error Insight at once (as it is typed, before lumi check has run): only the mistakes that are sure
  from the text alone - a string not closed on its line, a comment not closed by the end, a bracket without its
  pair, an end without a block or a block without its end. What needs the compiler (names, types) is lumi
  check's. Conditional compilation: as one build sees it (ActiveBranches). }

interface

uses
  SysUtils, Insight.Lexer;

type
  TSyntaxError = record
    Line, Column: Integer;
    Message: string;
  end;

{ AText's sure mistakes, in text order (the first of each kind is enough to show where) }
function QuickSyntaxErrors(const AText: string): TArray<TSyntaxError>;

{ the tokens one build compiles: the branches of $IFDEF and the like it takes (no directives) }
function ActiveBranches(const ATokens: TArray<TToken>): TArray<TToken>;

{ "(case X of ... end)": a case expression in brackets written with its end }
function BracketedCaseHasEnd(const ATokens: TArray<TToken>; AAt: Integer): Boolean;

var
  { what ActiveBranches reads a text for: a program for Linux, else one for Windows. The IDE sets it as a project opens or
    its target changes }
  IsForLinux: Boolean = False;

implementation

function SyntaxError(ALine, AColumn: Integer; const AMessage: string): TSyntaxError;
begin
  Result.Line := ALine;
  Result.Column := AColumn;
  Result.Message := AMessage;
end;

{ a string token whose last quote is not closed (a single-line string cut by the line's end) }
function StringOpen(const AText: string): Boolean;
begin
  Result := False;
  var Text := AText;
  if Text.StartsWith('$') then
    Delete(Text, 1, 1);
  { a ''' multi-line string has its own end }
  if Text.StartsWith('''''''') and (Length(Text) > 3) and CharInSet(Text[4], [#10, #13]) then
    Exit;
  var Quoted := False;
  for var Ch in Text do
    if Ch = '''' then
      Quoted := not Quoted;
  Result := Quoted;
end;

{ a comment opened and not closed by the end of the text: its place; Line 0 when none }
function OpenComment(const AText: string): TSyntaxError;
begin
  Result := SyntaxError(0, 0, '');
  var At := 1;
  var Line := 1;
  var LineStart := 1;
  while At <= Length(AText) do
  begin
    var Ch := AText[At];
    if Ch = #10 then
    begin
      Inc(Line);
      LineStart := At + 1;
      Inc(At);
      Continue;
    end;
    if (Ch = '/') and (At < Length(AText)) and (AText[At + 1] = '/') then
    begin
      while (At <= Length(AText)) and (AText[At] <> #10) do
        Inc(At);
      Continue;
    end;
    if Ch = '''' then
    begin
      { ''' to the next ''' (a multi-line string); else to the closing quote on this line }
      if (Copy(AText, At, 3) = '''''''') and (At + 3 <= Length(AText)) and CharInSet(AText[At + 3], [#10, #13]) then
      begin
        var Close := Pos('''''''', AText, At + 3);
        if Close = 0 then
          Exit;
        for var Inner := At to Close do
          if AText[Inner] = #10 then
          begin
            Inc(Line);
            LineStart := Inner + 1;
          end;
        At := Close + 3;
        Continue;
      end;
      Inc(At);
      while (At <= Length(AText)) and not CharInSet(AText[At], ['''', #10]) do
        Inc(At);
      if (At <= Length(AText)) and (AText[At] = '''') then
        Inc(At);
      Continue;
    end;
    if (Ch = '{') or ((Ch = '(') and (At < Length(AText)) and (AText[At + 1] = '*')) then
    begin
      var Opened := SyntaxError(Line, At - LineStart + 1, if Ch = '{' then 'comment not closed (})' else 'comment not closed (*))');
      var Close := if Ch = '{' then Pos('}', AText, At + 1) else Pos('*)', AText, At + 2);
      if Close = 0 then
        Exit(Opened);
      for var Inner := At to Close do
        if AText[Inner] = #10 then
        begin
          Inc(Line);
          LineStart := Inner + 1;
        end;
      At := Close + (if Ch = '{' then 1 else 2);
      Continue;
    end;
    Inc(At);
  end;
end;

{ a type with a body from the class, object or interface token at AAt: not "class of", not a forward
  "class;" or "class(TBase);" }
function TypeHasBody(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  var Ahead := AAt + 1;
  if (Ahead <= High(ATokens)) and (ATokens[Ahead].IsWord('abstract') or ATokens[Ahead].IsWord('sealed')) then
    Inc(Ahead);
  if (Ahead <= High(ATokens)) and ATokens[Ahead].IsWord('(') then
  begin
    var Depth := 0;
    while Ahead <= High(ATokens) do
    begin
      if ATokens[Ahead].IsWord('(') then
        Inc(Depth)
      else if ATokens[Ahead].IsWord(')') then
      begin
        Dec(Depth);
        if Depth = 0 then
          Break;
      end;
      Inc(Ahead);
    end;
    Inc(Ahead);
  end;
  Result := (Ahead <= High(ATokens)) and (ATokens[Ahead].Kind <> tkEnd) and not ATokens[Ahead].IsWord(';') and
    not ATokens[Ahead].IsWord('of');
end;

{ a case expression in brackets, "(case X of ... end)": the end is allowed there - True when it is written
  (the token before the closing bracket) }
{ "match X of" and not a name called Match (for var Match in ..., Match.Groups, a function's call) }
function IsMatchBlock(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  Result := False;
  for var Ahead := AAt + 1 to High(ATokens) do
    if ATokens[Ahead].IsWord('of') then
      { the subject between them: "for var Match in A do case B of" is none }
      Exit(Ahead > AAt + 1)
    else if (ATokens[Ahead].Kind = tkEnd) or ATokens[Ahead].IsWord(';') or ATokens[Ahead].IsWord('do') or
      ATokens[Ahead].IsWord('then') or ATokens[Ahead].IsWord('begin') or ATokens[Ahead].IsWord('case') or
      ATokens[Ahead].IsWord('else') or ATokens[Ahead].IsWord('until') then
      Exit;
end;

function BracketedCaseHasEnd(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  var Depth := 1;
  var Ahead := AAt;
  while (Ahead <= High(ATokens)) and (ATokens[Ahead].Kind <> tkEnd) do
  begin
    if ATokens[Ahead].IsWord('(') then
      Inc(Depth)
    else if ATokens[Ahead].IsWord(')') then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(ATokens[Ahead - 1].IsWord('end'));
    end;
    Inc(Ahead);
  end;
  Result := False;
end;

{ a directive's name, lower case: $IFDEF X -> ifdef }
function DirectiveName(const AToken: TToken): string;
begin
  var Text := AToken.Lower;
  var At := Pos('$', Text) + 1;
  Result := '';
  while (At <= Length(Text)) and CharInSet(Text[At], ['a'..'z']) do
  begin
    Result := Result + Text[At];
    Inc(At);
  end;
end;

{ a directive's first word after its name: $IFDEF DEBUG -> DEBUG (upper case) }
function DirectiveSymbol(const AToken: TToken): string;
begin
  var Words := UpperCase(AToken.Text).Replace('}', ' ').Replace('*)', ' ').Split([' '], TStringSplitOptions.ExcludeEmpty);
  Result := if Length(Words) > 1 then Words[1] else '';
end;

type
  TAnswer = (anNo, anYes, anUnknown);

const
  { what the compiler defines by itself for the programs lumi builds }
  WindowsSymbols: array of string = ['MSWINDOWS', 'WINDOWS', 'WIN64', 'CPUX64', 'CPUX86_64', 'CPUAMD64', 'CPU64'];
  LinuxSymbols: array of string = ['LINUX', 'UNIX', 'POSIX', 'CPUX64', 'CPUX86_64', 'CPUAMD64', 'CPU64'];

{ the expression of an $IF or $ELSEIF: DEFINED(X) with NOT, AND, OR and brackets. Anything else in it (a constant, a
  comparison, DECLARED) is unknown, and so is the whole when it hangs on that }
function Evaluate(const AToken: TToken; const ADefined: TArray<string>): TAnswer;
var
  Tokens: TArray<TToken>;
  At: Integer;

  function Next: string;
  begin
    Result := if At < Length(Tokens) then Tokens[At].Lower else '';
  end;

  function Either: TAnswer; forward;

  function Operand: TAnswer;
  begin
    if Next = 'not' then
    begin
      Inc(At);
      var Inner := Operand;
      Exit(if Inner = anUnknown then anUnknown else if Inner = anYes then anNo else anYes);
    end;
    Result := anUnknown;
    if Next = '(' then
    begin
      Inc(At);
      Result := Either;
      Inc(At);
    end
    else if (Next = 'defined') and (At + 3 < Length(Tokens)) and (Tokens[At + 1].Text = '(') and (Tokens[At + 3].Text = ')') then
    begin
      Result := anNo;
      for var Each in ADefined do
        if SameText(Each, Tokens[At + 2].Text) then
          Result := anYes;
      Inc(At, 4);
    end;
    { the rest of a comparison, a call; the last token is the text's end, without a text }
    var Depth := 0;
    while (Next <> '') and ((Depth > 0) or ((Next <> 'and') and (Next <> 'or') and (Next <> ')'))) do
    begin
      Result := anUnknown;
      if Next = '(' then
        Inc(Depth)
      else if Next = ')' then
        Dec(Depth);
      Inc(At);
    end;
  end;

  function Both: TAnswer;
  begin
    Result := Operand;
    while Next = 'and' do
    begin
      Inc(At);
      var Right := Operand;
      Result := if (Result = anNo) or (Right = anNo) then anNo else if (Result = anYes) and (Right = anYes) then anYes else anUnknown;
    end;
  end;

  function Either: TAnswer;
  begin
    Result := Both;
    while Next = 'or' do
    begin
      Inc(At);
      var Right := Both;
      Result := if (Result = anYes) or (Right = anYes) then anYes else if (Result = anNo) and (Right = anNo) then anNo else anUnknown;
    end;
  end;

begin
  { the directive without its brackets and its name }
  var Text := AToken.Text.Replace('(*', '').Replace('*)', '').Replace('{', '').Replace('}', '').Trim;
  Tokens := Tokenize(Copy(Text, Length(DirectiveName(AToken)) + 2, MaxInt));
  At := 0;
  Result := Either;
end;

{ conditional compilation as one build sees it: a symbol is defined by the compiler for the target (IsForLinux) or by $DEFINE in the
  text, $IFDEF, $IFNDEF and $IF go by that; an $IF that hangs on something else takes its branch. One branch may hold the
  begin (or bracket) and another the end: the branches taken are the text }
function ActiveBranches(const ATokens: TArray<TToken>): TArray<TToken>;
type
  TBranch = record
    Skip, Taken: Boolean;
  end;
begin
  Result := nil;
  var Defined: TArray<string> := if IsForLinux then LinuxSymbols else WindowsSymbols;
  var Branches: TArray<TBranch> := nil;
  var Outer := False;
  for var Token in ATokens do
  begin
    Outer := (Length(Branches) > 0) and Branches[High(Branches)].Skip;
    if Token.Kind = tkDirective then
    begin
      var Name := DirectiveName(Token);
      var Symbol := DirectiveSymbol(Token);
      var Branch := Default(TBranch);
      if (Name = 'ifdef') or (Name = 'ifndef') or (Name = 'if') or (Name = 'ifopt') then
      begin
        var IsDefined := False;
        for var Each in Defined do
          if Each = Symbol then
            IsDefined := True;
        var Holds := if Name = 'ifdef' then IsDefined else if Name = 'ifndef' then not IsDefined else
          (Name <> 'if') or (Evaluate(Token, Defined) <> anNo);
        Branch.Skip := Outer or not Holds;
        Branch.Taken := Holds;
        { an outer skipped branch: all of this one skipped }
        if Outer then
          Branch.Taken := True;
        Branches := Branches + [Branch];
      end
      else if ((Name = 'else') or (Name = 'elseif')) and (Length(Branches) > 0) then
      begin
        var Last := Branches[High(Branches)];
        var Holds := not Last.Taken and ((Name = 'else') or (Evaluate(Token, Defined) <> anNo));
        Last.Skip := not Holds;
        Last.Taken := Last.Taken or Holds;
        Branches[High(Branches)] := Last;
      end
      else if ((Name = 'endif') or (Name = 'ifend')) and (Length(Branches) > 0) then
        SetLength(Branches, Length(Branches) - 1)
      else if (Name = 'define') and not Outer then
        Defined := Defined + [Symbol]
      else if (Name = 'undef') and not Outer then
      begin
        var Left: TArray<string> := nil;
        for var Each in Defined do
          if Each <> Symbol then
            Left := Left + [Each];
        Defined := Left;
      end;
      Continue;
    end;
    if not Outer then
      Result := Result + [Token];
  end;
end;

function QuickSyntaxErrors(const AText: string): TArray<TSyntaxError>;
type
  TOpen = record
    Token: TToken;
    IsRecord: Boolean;
    { the token before it (its index) }
    Before: Integer;
  end;
begin
  Result := nil;
  var Comment := OpenComment(AText);
  if Comment.Line > 0 then
    Result := Result + [Comment];
  var Tokens := ActiveBranches(Tokenize(AText));
  { strings cut by their line's end }
  for var Token in Tokens do
    if (Token.Kind = tkString) and StringOpen(Token.Text) then
    begin
      Result := Result + [SyntaxError(Token.Line, Token.Column, 'string not closed ('')')];
      Break;
    end;
  { brackets: each closing one meets its own opening one }
  var Brackets: TArray<TToken> := nil;
  var BracketDone := False;
  for var Token in Tokens do
  begin
    if BracketDone or (Token.Kind <> tkSymbol) then
      Continue;
    if (Token.Text = '(') or (Token.Text = '[') then
      Brackets := Brackets + [Token]
    else if (Token.Text = ')') or (Token.Text = ']') then
    begin
      var Wanted: string := if Token.Text = ')' then '(' else '[';
      if (Length(Brackets) = 0) or (Brackets[High(Brackets)].Text <> Wanted) then
      begin
        Result := Result + [SyntaxError(Token.Line, Token.Column, Format('"%s" without its "%s"', [Token.Text, Wanted]))];
        BracketDone := True;
      end
      else
        SetLength(Brackets, Length(Brackets) - 1);
    end;
  end;
  if not BracketDone and (Length(Brackets) > 0) then
    Result := Result + [SyntaxError(Brackets[High(Brackets)].Line, Brackets[High(Brackets)].Column,
      Format('"%s" not closed', [Brackets[High(Brackets)].Text]))];
  var IsProgram := (Length(Tokens) > 0) and (Tokens[0].IsWord('program') or Tokens[0].IsWord('library'));
  var Opens: TArray<TOpen> := nil;
  for var Index := 0 to High(Tokens) do
  begin
    var Token := Tokens[Index];
    if Token.Kind = tkEnd then
      Break;
    var Before := if Index > 0 then Tokens[Index - 1] else Default(TToken);
    var Opened := Default(TOpen);
    Opened.Token := Token;
    Opened.Before := Index - 1;
    var IsOpen := False;
    { a keyword as a name: &End, or after a dot (TRegEx.&Match) }
    if (Token.Kind = tkIdentifier) and (((Token.Offset > 1) and (AText[Token.Offset - 1] = '&')) or (AText[Token.Offset] = '&') or Before.IsWord('.')) then
      Continue;
    { a name being declared or given a value (Match: Integer; Match := ...), a method's (function Match) -
      not "procedure begin", an anonymous one's body }
    var After := if Index < High(Tokens) then Tokens[Index + 1] else Default(TToken);
    if (Token.Kind = tkIdentifier) and not Token.IsWord('end') and not Token.IsWord('begin') and
      (After.IsWord(':') or After.IsWord(',') or After.IsWord(':=') or Before.IsWord('function') or
      Before.IsWord('procedure') or Before.IsWord('property')) then
      Continue;
    { where an expression starts: a case, match or try there is an expression (no end) }
    var InExpression := Before.IsWord(':=') or Before.IsWord('(') or Before.IsWord(',') or Before.IsWord('=') or
      Before.IsWord('exit') or Before.IsWord('not') or Before.IsWord('then') or Before.IsWord('else') or
      Before.IsWord('and') or Before.IsWord('or');
    if Token.IsWord('begin') or Token.IsWord('repeat') or Token.IsWord('asm') then
      IsOpen := True
    else if Token.IsWord('try') then
      IsOpen := not InExpression or Before.IsWord('then') or Before.IsWord('else')
    else if Token.IsWord('case') or Token.IsWord('match') and IsMatchBlock(Tokens, Index) then
      { not a record's variant part, not a case expression }
      IsOpen := not ((Length(Opens) > 0) and Opens[High(Opens)].IsRecord) and
        (not InExpression or Before.IsWord('then') or Before.IsWord('else') or
        (Before.IsWord('(') and BracketedCaseHasEnd(Tokens, Index)))
    else if Token.IsWord('record') then
    begin
      IsOpen := True;
      Opened.IsRecord := True;
    end
    else if (Token.IsWord('class') or Token.IsWord('object') or Token.IsWord('interface') or
      Token.IsWord('dispinterface')) and (Before.IsWord('=') or Before.IsWord('packed')) then
      IsOpen := TypeHasBody(Tokens, Index)
    { "type helper for T" (class and record helpers open at class and record) }
    else if Token.IsWord('helper') and Before.IsWord('type') then
      IsOpen := True
    else if Token.IsWord('end') or Token.IsWord('until') then
    begin
      var Final := Token.IsWord('end') and (Index < High(Tokens)) and Tokens[Index + 1].IsWord('.');
      if Final then
      begin
        { the last end: a program's main begin is the one block it may close - or a unit's begin after the
          last routine's "end;" (its initialization, Delphi's old form) }
        if (Length(Opens) = 1) and Opens[0].Token.IsWord('begin') and (IsProgram or (Opens[0].Before > 1) and
          Tokens[Opens[0].Before].IsWord(';') and Tokens[Opens[0].Before - 1].IsWord('end')) then
          SetLength(Opens, 0);
        if Length(Opens) > 0 then
          Result := Result + [SyntaxError(Opens[High(Opens)].Token.Line, Opens[High(Opens)].Token.Column,
            Format('"%s" without its end', [Opens[High(Opens)].Token.Lower]))];
        Exit;
      end;
      if Length(Opens) = 0 then
        Exit(Result + [SyntaxError(Token.Line, Token.Column, Format('"%s" without a block', [Token.Lower]))]);
      SetLength(Opens, Length(Opens) - 1);
    end;
    if IsOpen then
      Opens := Opens + [Opened];
  end;
  if Length(Opens) > 0 then
    Result := Result + [SyntaxError(Opens[High(Opens)].Token.Line, Opens[High(Opens)].Token.Column,
      Format('"%s" without its end', [Opens[High(Opens)].Token.Lower]))];
end;

end.
