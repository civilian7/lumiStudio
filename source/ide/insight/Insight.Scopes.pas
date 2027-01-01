unit Insight.Scopes;

{ Where the names a routine declares hold: parameters, the var, const and type sections, inline vars and consts,
  a for's variable, an exception's name - through nested routines, anonymous methods and blocks. A name's use is
  then the innermost of its declarations around it, or none of them (a member, a global). }

interface

uses
  SysUtils, Math, Insight.Lexer, Insight.Outline;

type
  { one declared name: its token and the tokens it holds in (First..Last) }
  TNameScope = record
    Name: string;
    NameAt, First, Last: Integer;
    IsParameter: Boolean;
    { the routine whose heading has it (its name and parameters): the same in the declaration and in the body }
    Heading: string;
    TypeText: string;
    { the variable of a type pattern ("X is TFoo var Foo"): it holds in its if, while or branch of match }
    IsPattern: Boolean;
  end;

{ the scopes of every routine of a file: its tokens and its outline }
function NameScopes(const ATokens: TArray<TToken>; AOutline: TOutline): TArray<TNameScope>;
{ the declaration the name at token AIndex is or refers to: its index in AScopes, -1 when none of them }
function ScopeAt(const AScopes: TArray<TNameScope>; const ATokens: TArray<TToken>; AIndex: Integer): Integer;
{ the same scope, or the parameter's in the routine's other heading }
function SameScope(const ALeft, ARight: TNameScope): Boolean;
{ the token at a place (line and column from 1; at its end too), -1 }
function TokenIndexAt(const ATokens: TArray<TToken>; ALine, AColumn: Integer): Integer;

implementation

type
  TScopeReader = class
  private
    FTokens: TArray<TToken>;
    FScopes: TArray<TNameScope>;
    FCount: Integer;
    { no token from here on is read: the next routine's }
    FStop: Integer;
    function IsAny(AAt: Integer; const AWords: array of string): Boolean;
    function IsProceduralType(AAt: Integer): Boolean;
    procedure AddName(AAt: Integer; AIsParameter: Boolean);
    procedure ClosePatterns(AMark, ALast: Integer);
    procedure Close(AMark, ALast: Integer);
    procedure ReadParameters(var AAt: Integer; const ARoutine: string);
    procedure ReadProceduralType(var AAt: Integer);
    procedure SkipDeclaration(var AAt: Integer);
    procedure ReadSection(var AAt: Integer);
    procedure ReadRoutine(var AAt: Integer; const ARoutine: string);
    procedure ReadBlock(var AAt: Integer);
    procedure ReadStatement(var AAt: Integer);
    procedure ReadLambda(var AAt: Integer; AArrow: Integer);
    procedure ReadStep(var AAt: Integer);
  end;

function TScopeReader.IsAny(AAt: Integer; const AWords: array of string): Boolean;
begin
  Result := False;
  if (AAt >= 0) and (AAt <= High(FTokens)) then
    for var Word in AWords do
      if FTokens[AAt].IsWord(Word) then
        Exit(True);
end;

{ "procedure" and "function" of a type (X: procedure, = function, reference to procedure), not of a routine }
function TScopeReader.IsProceduralType(AAt: Integer): Boolean;
begin
  Result := IsAny(AAt - 1, [':', '=', 'to']);
end;

procedure TScopeReader.AddName(AAt: Integer; AIsParameter: Boolean);
begin
  if FCount > High(FScopes) then
    SetLength(FScopes, FCount * 2 + 16);
  var Scope := Default(TNameScope);
  Scope.Name := FTokens[AAt].Text;
  Scope.NameAt := AAt;
  Scope.First := AAt;
  Scope.Last := -1;
  Scope.IsParameter := AIsParameter;

  { its type, after the names declared with it }
  var After := AAt + 1;
  while (After < FStop - 1) and IsAny(After, [',']) do
    Inc(After, 2);
  if (AAt > 0) and IsPatternVar(FTokens, AAt - 1) then
  begin
    Scope.TypeText := PatternType(FTokens, AAt - 1);
    Scope.IsPattern := True;
  end
  else if IsAny(After, [':']) then
  begin
    Inc(After);
    var Depth := 0;
    while After < FStop do
    begin
      if IsAny(After, ['(', '[', '<']) then
        Inc(Depth)
      else if IsAny(After, [')', ']', '>']) and (Depth > 0) then
        Dec(Depth)
      else if (Depth = 0) and IsAny(After, [';', ')', '=', ':=', 'in', 'do']) then
        Break;
      if (Scope.TypeText <> '') and (FTokens[After].Offset > FTokens[After - 1].Offset + Length(FTokens[After - 1].Text)) then
        Scope.TypeText := Scope.TypeText + ' ';
      Scope.TypeText := Scope.TypeText + FTokens[After].Text;
      Inc(After);
    end;
  end;
  FScopes[FCount] := Scope;
  Inc(FCount);
end;

{ the variables of type patterns declared since AMark hold up to ALast }
procedure TScopeReader.ClosePatterns(AMark, ALast: Integer);
begin
  for var Index := AMark to FCount - 1 do
    if FScopes[Index].IsPattern and (FScopes[Index].Last < 0) then
      FScopes[Index].Last := ALast;
end;

{ the names declared since AMark hold up to ALast }
procedure TScopeReader.Close(AMark, ALast: Integer);
begin
  for var Index := AMark to FCount - 1 do
    if FScopes[Index].Last < 0 then
      FScopes[Index].Last := ALast;
end;

{ at "(": the names; after its ")" }
procedure TScopeReader.ReadParameters(var AAt: Integer; const ARoutine: string);
begin
  var Mark := FCount;
  var Heading := '';
  var Depth := 0;
  var InDefault := False;
  var Expected := False;
  while AAt < FStop do
  begin
    if IsAny(AAt, ['(', '[']) then
    begin
      Inc(Depth);
      Expected := (Depth = 1) or Expected;
    end
    else if IsAny(AAt, [')', ']']) then
    begin
      Dec(Depth);
      if Depth = 0 then
        Break;
    end
    else if (Depth = 1) and IsAny(AAt, [';']) then
    begin
      Expected := True;
      InDefault := False;
    end
    else if (Depth = 1) and IsAny(AAt, ['=']) then
      InDefault := True
    else if (Depth = 1) and Expected and (FTokens[AAt].Kind = tkIdentifier) and
      not (IsAny(AAt, ['const', 'var', 'out', 'constref']) and (FTokens[AAt + 1].Kind in [tkIdentifier, tkSymbol]) and
        not IsAny(AAt + 1, [':', ',', ';', ')'])) then
    begin
      AddName(AAt, True);
      Expected := IsAny(AAt + 1, [',']);
    end;
    if not InDefault then
      Heading := Heading + FTokens[AAt].Lower + ' ';
    Inc(AAt);
  end;
  Inc(AAt);
  if ARoutine <> '' then
    for var Index := Mark to FCount - 1 do
      FScopes[Index].Heading := ARoutine + ' ' + Heading;
end;

{ at the "procedure" of a type: its parameters' names hold only there }
procedure TScopeReader.ReadProceduralType(var AAt: Integer);
begin
  Inc(AAt);
  if not IsAny(AAt, ['(']) then
    Exit;
  var Mark := FCount;
  ReadParameters(AAt, '');
  Close(Mark, AAt - 1);
end;

{ from a declaration's ":" or "=" to past its ";" }
procedure TScopeReader.SkipDeclaration(var AAt: Integer);
begin
  var Depth := 0;
  while AAt < FStop do
  begin
    if IsAny(AAt, ['procedure', 'function']) and IsProceduralType(AAt) then
    begin
      ReadProceduralType(AAt);
      Continue;
    end;
    if IsAny(AAt, ['(', '[', 'record']) then
      Inc(Depth)
    else if IsAny(AAt, [')', ']', 'end']) then
      Dec(Depth)
    else if (Depth <= 0) and IsAny(AAt, [';']) then
    begin
      Inc(AAt);
      Break;
    end;
    Inc(AAt);
  end;
end;

{ at var, const or type of a routine's declarations: the names up to what is not one }
procedure TScopeReader.ReadSection(var AAt: Integer);
begin
  Inc(AAt);
  while (AAt < FStop - 1) and (FTokens[AAt].Kind = tkIdentifier) and IsAny(AAt + 1, [',', ':', '=', '<']) do
  begin
    while (AAt < FStop - 1) and (FTokens[AAt].Kind = tkIdentifier) do
    begin
      AddName(AAt, False);
      Inc(AAt);
      if not IsAny(AAt, [',']) then
        Break;
      Inc(AAt);
    end;
    SkipDeclaration(AAt);
    { a procedural type's calling convention: "...; stdcall;" }
    while (AAt < FStop - 1) and IsAny(AAt, ['stdcall', 'cdecl', 'safecall', 'register', 'pascal']) and IsAny(AAt + 1, [';']) do
      Inc(AAt, 2);
  end;
end;

{ at the word (procedure, function...) of a routine, nested one or anonymous method; past its end }
procedure TScopeReader.ReadRoutine(var AAt: Integer; const ARoutine: string);
begin
  var Mark := FCount;
  Inc(AAt);
  while (AAt < FStop) and not IsAny(AAt, ['(', ';', ':', '=', '=>', 'begin', 'var', 'const', 'type', 'asm']) do
    Inc(AAt);
  if IsAny(AAt, ['(']) then
    ReadParameters(AAt, ARoutine);

  while AAt < FStop do
  begin
    if IsAny(AAt, ['begin', 'asm']) then
    begin
      ReadBlock(AAt);
      Break;
    end
    { "function F: T => Value;" }
    else if IsAny(AAt, ['=>']) and IsBodyArrow(FTokens, AAt) then
    begin
      var Last := Min(LambdaEnd(FTokens, AAt), FStop - 1);
      Inc(AAt);
      while AAt <= Last do
        ReadStep(AAt);
      Break;
    end
    else if IsAny(AAt, ['var', 'const', 'type', 'threadvar']) then
      ReadSection(AAt)
    else if IsAny(AAt, ['procedure', 'function', 'constructor', 'destructor']) then
      ReadRoutine(AAt, '')
    else if IsAny(AAt, ['forward', 'external']) and IsAny(AAt - 1, [';']) then
    begin
      while (AAt < FStop) and not IsAny(AAt, [';']) do
        Inc(AAt);
      Break;
    end
    else if IsAny(AAt, ['end']) then
      Break
    else
      Inc(AAt);
  end;
  Close(Mark, AAt - 1);
end;

{ at begin, try, case, repeat, asm or initialization; past its end }
procedure TScopeReader.ReadBlock(var AAt: Integer);
begin
  var Mark := FCount;
  var Opener := FTokens[AAt].Lower;
  Inc(AAt);
  while AAt < FStop do
  begin
    if Opener = 'asm' then
    begin
      Inc(AAt);
      if IsAny(AAt - 1, ['end']) then
        Break;
    end
    else if IsAny(AAt, ['end']) then
    begin
      { a repeat without its until: the end is the block's around it }
      if Opener <> 'repeat' then
        Inc(AAt);
      Break;
    end
    else if IsAny(AAt, ['except', 'finally', 'finalization']) then
    begin
      Close(Mark, AAt - 1);
      Mark := FCount;
      Inc(AAt);
    end
    else if (Opener = 'repeat') and IsAny(AAt, ['until']) then
    begin
      { the condition sees the block's names }
      Inc(AAt);
      ReadStatement(AAt);
      Break;
    end
    else
      ReadStep(AAt);
  end;
  Close(Mark, AAt - 1);
end;

{ to the end of the statement AAt is in (its ";", else or the end of the block around it), not past it }
procedure TScopeReader.ReadStatement(var AAt: Integer);
begin
  while (AAt < FStop) and not IsAny(AAt, [';', 'end', 'until', 'except', 'finally', 'finalization']) do
  begin
    { an if reads its own else }
    if IsAny(AAt, ['else']) then
      Break;
    ReadStep(AAt);
  end;
end;

{ at the parameters of a lambda ("X => ...", "(A, B) => ..."); past its body, where they hold }
procedure TScopeReader.ReadLambda(var AAt: Integer; AArrow: Integer);
begin
  var Mark := FCount;
  while AAt < AArrow do
  begin
    if FTokens[AAt].Kind = tkIdentifier then
      AddName(AAt, True);
    Inc(AAt);
  end;
  var Last := Min(LambdaEnd(FTokens, AArrow), FStop - 1);
  Inc(AAt);
  while AAt <= Last do
    ReadStep(AAt);
  Close(Mark, AAt - 1);
end;

{ what is at AAt inside a body: a token, or the whole of a block, a loop, an anonymous method }
procedure TScopeReader.ReadStep(var AAt: Integer);
begin
  var Arrow := LambdaArrow(FTokens, AAt);
  if Arrow > 0 then
    ReadLambda(AAt, Arrow)
  else if IsAny(AAt - 1, ['.']) then
    Inc(AAt)
  else if IsAny(AAt, ['begin', 'repeat', 'asm']) or TryHasEnd(FTokens, AAt) or ChoiceHasEnd(FTokens, AAt) then
    ReadBlock(AAt)
  { "try A except B": its except is no block's }
  else if IsAny(AAt, ['try']) then
  begin
    Inc(AAt);
    while (AAt < FStop) and not IsAny(AAt, ['except', ';', 'end']) do
      ReadStep(AAt);
    if IsAny(AAt, ['except']) then
      Inc(AAt);
  end
  else if IsAny(AAt, ['procedure', 'function']) then
  begin
    if IsProceduralType(AAt) then
      ReadProceduralType(AAt)
    else
      ReadRoutine(AAt, '');
  end
  else if IsAny(AAt, ['if', 'while']) then
  begin
    var Mark := FCount;
    var HasElse := IsAny(AAt, ['if']);
    Inc(AAt);
    ReadStatement(AAt);
    if HasElse and IsAny(AAt, ['else']) then
    begin
      Inc(AAt);
      ReadStatement(AAt);
    end;
    ClosePatterns(Mark, AAt - 1);
  end
  else if (IsAny(AAt, ['for']) and IsAny(AAt + 1, ['var'])) or (IsAny(AAt, ['on']) and IsAny(AAt + 2, [':'])) then
  begin
    { the variable holds in the loop, the exception's name in its handler }
    var Mark := FCount;
    Inc(AAt, if IsAny(AAt, ['for']) then 2 else 1);
    AddName(AAt, False);
    Inc(AAt);
    ReadStatement(AAt);
    Close(Mark, AAt - 1);
  end
  else if IsPatternVar(FTokens, AAt) then
  begin
    { in a branch of match: to the end of the branch }
    var After := AAt + 2;
    var Open := OpenBracket(FTokens, AAt);
    while IsPatternBracket(FTokens, Open) do
    begin
      After := CloseBracket(FTokens, Open) + 1;
      if IsAny(After, ['var']) then
        Inc(After, 2);
      Open := OpenBracket(FTokens, Open);
    end;
    var IsBranch := not IsAny(After, ['then', 'do', 'and', 'or', ')', ';', 'else']);
    var Mark := FCount;
    Inc(AAt);
    AddName(AAt, False);
    Inc(AAt);
    if IsBranch then
    begin
      ReadStatement(AAt);
      ClosePatterns(Mark, AAt - 1);
    end;
  end
  else if IsAny(AAt, ['var', 'const']) and (FTokens[AAt + 1].Kind = tkIdentifier) then
  begin
    Inc(AAt);
    while (AAt < FStop) and (FTokens[AAt].Kind = tkIdentifier) do
    begin
      AddName(AAt, False);
      Inc(AAt);
      if not IsAny(AAt, [',']) then
        Break;
      Inc(AAt);
    end;
  end
  else
    Inc(AAt);
end;

function TokenIndexAt(const ATokens: TArray<TToken>; ALine, AColumn: Integer): Integer;
begin
  Result := -1;
  for var Index := 0 to High(ATokens) do
  begin
    var Token := ATokens[Index];
    if Token.Line > ALine then
      Break;
    if (Token.Line = ALine) and (Token.Column <= AColumn) and (AColumn <= Token.Column + Length(Token.Text)) and
      ((Result < 0) or (Token.Kind = tkIdentifier)) then
      Result := Index;
  end;
end;

function NameScopes(const ATokens: TArray<TToken>; AOutline: TOutline): TArray<TNameScope>;
begin
  Result := nil;
  if Length(ATokens) < 2 then
    Exit;
  var Reader := TScopeReader.Create;
  try
    Reader.FTokens := ATokens;
    { the last token is the text's end }
    var TextEnd := High(ATokens);
    var ReadHeading := procedure(ANode: TOutlineNode; const AName: string)
      begin
        var At := TokenIndexAt(ATokens, ANode.Line, ANode.Column);
        if At < 0 then
          Exit;
        Reader.FStop := TextEnd;
        while (At < TextEnd) and not Reader.IsAny(At, ['(', ';', ':', '=>']) do
          Inc(At);
        if not Reader.IsAny(At, ['(']) then
          Exit;
        var Mark := Reader.FCount;
        Reader.ReadParameters(At, LowerCase(AName));
        Reader.Close(Mark, At - 1);
      end;

    { the methods' declarations }
    for var TypeNode in AOutline.Types do
      if TypeNode.Kind in [okClass, okRecord, okInterface] then
      begin
        var Owner := '';
        var Around := TypeNode;
        while Assigned(Around) and (Around.Kind in [okClass, okRecord, okInterface]) do
        begin
          Owner := Around.Name + '.' + Owner;
          Around := Around.Parent;
        end;
        for var Index := 0 to TypeNode.Count - 1 do
          if TypeNode[Index].Kind = okMethod then
            ReadHeading(TypeNode[Index], Owner + TypeNode[Index].Name);
      end;

    { the routines: a declaration's heading, or the whole of one with its body }
    var Bodies: TArray<TOutlineNode> := nil;
    for var Index := 0 to AOutline.Root.Count - 1 do
    begin
      var Node := AOutline.Root[Index];
      if Node.Kind <> okRoutine then
        Continue;
      if Node.InImplementation or not SameText(AOutline.UnitKind, 'unit') then
        Bodies := Bodies + [Node]
      else
        ReadHeading(Node, Node.Name);
    end;
    var After := 0;
    for var Index := 0 to High(Bodies) do
    begin
      var At := TokenIndexAt(ATokens, Bodies[Index].Line, Bodies[Index].Column);
      if At < After then
        Continue;
      Reader.FStop := TextEnd;
      if Index < High(Bodies) then
        Reader.FStop := Max(TokenIndexAt(ATokens, Bodies[Index + 1].Line, Bodies[Index + 1].Column), At + 1);
      { from its name: the heading is read the same as from its word }
      Dec(At);
      Reader.ReadRoutine(At, LowerCase(Bodies[Index].Name));
      After := At;
    end;

    { the program's own block, the unit's initialization }
    Reader.FStop := TextEnd;
    while (After < TextEnd) and not Reader.IsAny(After, ['initialization']) and
      (SameText(AOutline.UnitKind, 'unit') or not Reader.IsAny(After, ['begin'])) do
      Inc(After);
    if After < TextEnd then
      Reader.ReadBlock(After);

    SetLength(Reader.FScopes, Reader.FCount);
    Result := Reader.FScopes;
  finally
    Reader.Free;
  end;
end;

function ScopeAt(const AScopes: TArray<TNameScope>; const ATokens: TArray<TToken>; AIndex: Integer): Integer;
begin
  Result := -1;
  if (AIndex < 0) or (ATokens[AIndex].Kind <> tkIdentifier) or ((AIndex > 0) and ATokens[AIndex - 1].IsWord('.')) then
    Exit;
  { a named argument: the parameter of what is called; a member set or tested in brackets }
  if IsArgumentName(ATokens, AIndex) or IsMemberName(ATokens, AIndex) then
    Exit;
  for var Index := 0 to High(AScopes) do
    if (AScopes[Index].First <= AIndex) and (AIndex <= AScopes[Index].Last) and SameText(AScopes[Index].Name, ATokens[AIndex].Text) and
      ((Result < 0) or (AScopes[Index].First > AScopes[Result].First)) then
      Result := Index;
end;

function SameScope(const ALeft, ARight: TNameScope): Boolean;
begin
  Result := (ALeft.NameAt = ARight.NameAt) or (ALeft.IsParameter and ARight.IsParameter and (ALeft.Heading <> '') and
    (ALeft.Heading = ARight.Heading) and SameText(ALeft.Name, ARight.Name));
end;

end.
