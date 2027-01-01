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
{ True if no block of AText (begin, case, record, class ...) is left without its end, as QuickSyntaxErrors finds it }
function BlocksClosed(const AText: string): Boolean;

{ the tokens one build compiles: the branches of $IFDEF and the like it takes (no directives) }
function ActiveBranches(const ATokens: TArray<TToken>): TArray<TToken>;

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

{ the first block of ATokens (one build's, ActiveBranches of AText's) without its end, or the first end or until without a
  block: False when there is none. AIsOpen: it is a block without its end }
function FindBlockError(const AText: string; const ATokens: TArray<TToken>; out AError: TSyntaxError; out AIsOpen: Boolean): Boolean;
type
  TOpen = record
    Token: TToken;
    Kind: TBlockKind;
    { the token before it (its index) }
    Before: Integer;
  end;
begin
  AIsOpen := False;
  { a program, which may have no heading: no "unit" as the first word or, below what is typed above it, "unit X;" or "unit X." }
  var First := 0;
  while (First < High(ATokens)) and (ATokens[First].Kind = tkDirective) do
    Inc(First);
  var IsProgram := not ATokens[First].IsWord('unit');
  for var Index := 0 to High(ATokens) - 2 do
    IsProgram := IsProgram and not (ATokens[Index].IsWord('unit') and (ATokens[Index + 1].Kind = tkIdentifier) and
      (ATokens[Index + 2].IsWord(';') or ATokens[Index + 2].IsWord('.')));
  var Opens: TArray<TOpen> := nil;
  for var Index := 0 to High(ATokens) do
  begin
    var Token := ATokens[Index];
    if Token.Kind = tkEnd then
      Break;
    var Before := if Index > 0 then ATokens[Index - 1] else Default(TToken);
    { a keyword as a name: &End, or after a dot (TRegEx.&Match) }
    if (Token.Kind = tkIdentifier) and (((Token.Offset > 1) and (AText[Token.Offset - 1] = '&')) or (AText[Token.Offset] = '&') or Before.IsWord('.')) then
      Continue;
    { a name being declared or given a value (Match: Integer; Match := ...), a method's (function Match) -
      not "procedure begin", an anonymous one's body }
    var After := if Index < High(ATokens) then ATokens[Index + 1] else Default(TToken);
    if (Token.Kind = tkIdentifier) and not Token.IsWord('end') and not Token.IsWord('begin') and
      (After.IsWord(':') or After.IsWord(',') or After.IsWord(':=') or Before.IsWord('function') or
      Before.IsWord('procedure') or Before.IsWord('property')) then
      Continue;
    if Token.IsWord('end') or Token.IsWord('until') then
    begin
      if Token.IsWord('end') and After.IsWord('.') then
      begin
        { the last end: a program's main begin is the one block it may close - or a unit's begin after the
          last routine's "end;" (its initialization, Delphi's old form) }
        if (Length(Opens) = 1) and Opens[0].Token.IsWord('begin') and (IsProgram or (Opens[0].Before > 1) and
          ATokens[Opens[0].Before].IsWord(';') and ATokens[Opens[0].Before - 1].IsWord('end')) then
          Opens := nil;
        Break;
      end;
      if Opens = nil then
      begin
        AError := SyntaxError(Token.Line, Token.Column, Format('"%s" without a block', [Token.Lower]));
        Exit(True);
      end;
      SetLength(Opens, Length(Opens) - 1);
      Continue;
    end;
    var Opened: TOpen;
    Opened.Token := Token;
    Opened.Before := Index - 1;
    Opened.Kind := BlockAt(ATokens, Index, (Opens <> nil) and (Opens[High(Opens)].Kind = bkRecord));
    if Opened.Kind <> bkNone then
      Opens := Opens + [Opened];
  end;
  AIsOpen := Opens <> nil;
  Result := AIsOpen;
  if AIsOpen then
    AError := SyntaxError(Opens[High(Opens)].Token.Line, Opens[High(Opens)].Token.Column,
      Format('"%s" without its end', [Opens[High(Opens)].Token.Lower]));
end;

function BlocksClosed(const AText: string): Boolean;
begin
  var Error: TSyntaxError;
  var IsOpen: Boolean;
  FindBlockError(AText, ActiveBranches(Tokenize(AText)), Error, IsOpen);
  Result := not IsOpen;
end;

function QuickSyntaxErrors(const AText: string): TArray<TSyntaxError>;
begin
  Result := nil;
  var Comment: TToken;
  if FindOpenComment(AText, Comment) then
    Result := Result + [SyntaxError(Comment.Line, Comment.Column, if Comment.Text = '{' then 'comment not closed (})' else 'comment not closed (*))')];
  var Tokens := ActiveBranches(Tokenize(AText));
  { strings cut by their line's end }
  for var Token in Tokens do
    if (Token.Kind = tkString) and not IsStringClosed(Token.Text) then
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
  var Error: TSyntaxError;
  var IsOpen: Boolean;
  if FindBlockError(AText, Tokens, Error, IsOpen) then
    Result := Result + [Error];
end;

end.
