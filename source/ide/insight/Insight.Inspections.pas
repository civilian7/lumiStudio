unit Insight.Inspections;

{ Code inspections: code that compiles but is likely wrong or unclear, from the text alone. The editor marks it as it
  is typed (Tools > Options > Editor: Code inspections), lumi lint, build and check report it (LUMI4001..). In the
  bodies of routines, the main block and initialization/finalization:

    with          a with statement (what its names qualify is not plain)
    except        an empty except block (the exception is lost)
    finallyExit   Exit in a finally block
    destroy       Destroy called (Free checks nil)
    boolean       a Boolean compared with True or False
    self          a name assigned to itself
    empty         an empty statement after then, do or else (not while .. do ; - it waits)
    raiseCast     raise of a typecast (EError(X)) instead of a new exception (.Create)
    format        Format's arguments not those of its format (a literal one): how many, and of another type (%d of a text)
    result        a function that never sets its Result
    inherited     a destructor Destroy or a Loaded without inherited
    loopCapture   an anonymous method kept from a loop uses the loop's variable, declared before it: all of them see its last value
    sameCondition a condition of an else if that an if before it had
    sameBranches  then and else are the same
    notRaised     an exception created, not raised
    raiseAgain    raise E in on E: ... (raise alone keeps where it came from)
    unguarded     a lock (Enter, Lock, Acquire ...) whose release is not in a finally
    freedUse      an object used after its Free or FreeAndNil
    unreachable   a statement after Exit, Break, Continue or raise
    josa          a Korean particle that depends on the value before it, written one way: Name + '을 ', Format('%s을')
    loopEnd       a loop that reads past the end: for I := 0 to List.Count do List[I]; the character 0 of a string
    loopChange    a loop that takes items out of the list it goes through (upwards, or for .. in)
    createInTry   created in the try whose finally frees it: when Create raises, the variable holds anything
    ownProperty   a property's getter that reads the property, or its setter that sets it: calls itself without end
    sqlName       ParamByName, FieldByName of a name the query's literal SQL does not have
    notFreed      an object created in a routine, used there alone and not freed
    ignore        a "lumi:ignore" that ignores nothing

  A comment "// lumi:ignore LUMI4012 why" (codes or kinds, commas between) on the line, or alone on the line above,
  leaves them out.

  Only what is sure from the text; the compiler stays the judge. Conditional compilation: as one build sees it. }

interface

uses
  SysUtils, System.Generics.Collections, System.Hangul, Insight.Lexer, Insight.Syntax, Insight.Format;

type
  TInspection = record
    Line, Column: Integer;
    { the kind (the list above) and what to say }
    Kind, Message: string;
  end;

  { a kind: its code (lumi's diagnostics); Style: unclear rather than wrong - lumi build and check leave it out }
  TInspectionKind = record
    Kind, Code: string;
    Style: Boolean;
  end;

function CodeInspections(const AText: string): TArray<TInspection>;
{ the kinds, by code }
function InspectionKinds: TArray<TInspectionKind>;
{ the kind a name means: its own, or its code; '' for neither }
function InspectionKindOf(const AName: string): string;
{ a kind's code }
function InspectionCode(const AKind: string): string;

implementation

const
  KindNames: array[0..28] of string = ('ignore', 'with', 'except', 'finallyExit', 'destroy', 'boolean', 'self', 'empty',
    'raiseCast', 'format', 'result', 'inherited', 'loopCapture', 'sameCondition', 'sameBranches', 'notRaised', 'raiseAgain',
    'unguarded', 'freedUse', 'unreachable', 'josa', 'testNotRun', 'testData', 'loopEnd', 'loopChange',
    'createInTry', 'ownProperty', 'sqlName', 'notFreed');
  FirstCode = 4000;
  StyleKinds = '|with|destroy|boolean|';
  IgnoreMark = 'lumi:ignore';

type
  TInspector = class
  private
    FText: string;
    FTokens: TArray<TToken>;
    FFound: TArray<TInspection>;
    { the routine whose body is looked at: its first token (-1: none, a main block), past its heading, its last token }
    FRoutine, FHeader, FLast: Integer;
    { what it declares: name and place (LocalAt); of which routine }
    FLocals: TDictionary<string, Integer>;
    FLocalsOf: Integer;
    function At(AIndex: Integer): TToken;
    function Word(AIndex: Integer; const AWord: string): Boolean;
    procedure Add(AIndex: Integer; const AKind, AMessage: string);
    function HeaderEnd(AIndex: Integer): Integer;
    function MatchingEnd(AIndex: Integer): Integer;
    function OpensBlock(AIndex: Integer): Boolean;
    function SkipType(AIndex: Integer): Integer;
    function IsTypeStart(AIndex: Integer): Boolean;
    function Routine(AIndex: Integer): Integer;
    procedure Body(AFirst, ALast: Integer);
    function WaitsAt(ADo: Integer): Boolean;
    procedure CheckFormat(AIndex: Integer);
    procedure CheckJosa;
    procedure CheckTests;
    procedure CheckTestRow(AMark, AMethod: Integer);
    procedure CheckTestClass(AName, AClassWord: Integer; AHasTests: Boolean; const ARegistered: string);
    { the statements as a tree. An index of -1: not understood, what is around it is not looked at }
    function SameTokens(AFirst, ALast, BFirst, BLast: Integer): Boolean;
    function HasDirective(AFirst, ALast: Integer): Boolean;
    function WordAhead(AIndex, ALast: Integer; const AWord: string): Integer;
    function SimpleEnd(AIndex, ALast: Integer): Integer;
    function Statement(AIndex, ALast: Integer): Integer;
    function StatementList(AFirst, ALast: Integer): Integer;
    function IfStatement(AIndex, ALast: Integer): Integer;
    procedure TryStatement(AIndex, AEnd: Integer);
    procedure CaseStatement(AIndex, AEnd: Integer);
    procedure SimpleStatement(AFirst, ALast: Integer);
    function AnonymousBegin(AIndex, ALast: Integer): Integer;
    function NameEnd(AIndex, ALast: Integer): Integer;
    procedure CheckLoop(ALoop, AFirst, ALast: Integer);
    function KeepsMethod(AMethod, AFirst: Integer; const ALocals: string): Boolean;
    procedure CheckGuard(AStarts, AEnds: TArray<Integer>; AAt: Integer);
    procedure CheckFreed(AStarts, AEnds: TArray<Integer>; AAt: Integer);
    { what fails when it runs }
    function IsVariable(AIndex: Integer): Boolean;
    procedure ReadLocals;
    function LocalAt(const AName: string): Integer;
    function LocalType(const AName: string): string;
    function IsNullableFlag(AIndex: Integer): Boolean;
    function ValueKind(AFirst, ALast: Integer): Char;
    function LeavesAfter(AIndex, ALast: Integer): Boolean;
    function IsDeferred(AFirst, AIndex: Integer): Boolean;
    procedure CheckFor(AFor, ADo, ALast: Integer);
    procedure CheckCreateInTry(ATry, AFinally, AEnd: Integer);
    procedure CheckNotFreed(AFirst, ALast: Integer);
    procedure CheckSql(AFirst, ALast: Integer);
    function SqlLiteral(var AIndex: Integer; out ASql: string): Boolean;
    procedure CheckOwnProperties;
    procedure CheckAccessor(const AHeadings: TArray<Integer>; const AClass, AMethod, AProperty: string; ASets: Boolean);
  public
    constructor Create(const AText: string);
    destructor Destroy; override;
    procedure Run;
    { leaves out what "lumi:ignore" comments name }
    procedure Ignore;
    property Found: TArray<TInspection> read FFound;
  end;

constructor TInspector.Create(const AText: string);
begin
  inherited Create;
  FText := AText;
  var Active := ActiveBranches(Tokenize(AText));
  var Count := 0;
  SetLength(FTokens, Length(Active));
  for var Token in Active do
    if Token.Kind <> tkDirective then
    begin
      FTokens[Count] := Token;
      Inc(Count);
    end;
  SetLength(FTokens, Count);
  FRoutine := -1;
  FLocalsOf := -1;
  FLocals := TDictionary<string, Integer>.Create;
end;

destructor TInspector.Destroy;
begin
  FLocals.Free;
  inherited;
end;

function TInspector.At(AIndex: Integer): TToken;
begin
  if (AIndex >= 0) and (AIndex < Length(FTokens)) then
    Result := FTokens[AIndex]
  else
  begin
    Result := Default(TToken);
    Result.Kind := tkEnd;
  end;
end;

function TInspector.Word(AIndex: Integer; const AWord: string): Boolean;
begin
  { asked for every token many times over: without a copy of it }
  Result := (AIndex >= 0) and (AIndex < Length(FTokens)) and FTokens[AIndex].IsWord(AWord);
end;

procedure TInspector.Add(AIndex: Integer; const AKind, AMessage: string);
begin
  var Item: TInspection;
  Item.Line := At(AIndex).Line;
  Item.Column := At(AIndex).Column;
  Item.Kind := AKind;
  Item.Message := AMessage;
  FFound := FFound + [Item];
end;

{ a type that has an end of its own: class (not "class;", "class of", class methods), record, object, interface (not
  "interface;") }
function TInspector.IsTypeStart(AIndex: Integer): Boolean;
begin
  var Token := At(AIndex);
  if Token.IsWord('record') then
    Exit(RecordHasBody(FTokens, AIndex));
  if Token.IsWord('object') then
    Exit(True);
  if Token.IsWord('class') or Token.IsWord('interface') or Token.IsWord('dispinterface') then
  begin
    var Next := At(AIndex + 1);
    Result := not Next.IsWord(';') and not Next.IsWord('of') and not Next.IsWord('function') and
      not Next.IsWord('procedure') and not Next.IsWord('var') and not Next.IsWord('operator') and not Next.IsWord('property') and
      not Next.IsWord('constructor') and not Next.IsWord('destructor') and not Next.IsWord('threadvar');
    { "class(TBase);" - a class declared in one line, without members }
    if Result and Next.IsWord('(') then
    begin
      var Index := AIndex + 1;
      while (Index < Length(FTokens)) and not At(Index).IsWord(')') do
        Inc(Index);
      Result := not At(Index + 1).IsWord(';');
    end;
    Exit;
  end;
  Result := False;
end;

{ past a type with an end: the token after its end }
function TInspector.SkipType(AIndex: Integer): Integer;
begin
  var Depth := 0;
  var Index := AIndex;
  while Index < Length(FTokens) do
  begin
    if IsTypeStart(Index) then
      Inc(Depth)
    else if Word(Index, 'end') then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(Index + 1);
    end;
    Inc(Index);
  end;
  Result := Index;
end;

{ a routine's heading: the token after its ";" and its directives (overload; virtual; ...) }
function TInspector.HeaderEnd(AIndex: Integer): Integer;
begin
  var Index := AIndex;
  var Parens := 0;
  while Index < Length(FTokens) do
  begin
    if Word(Index, '(') or Word(Index, '[') then
      Inc(Parens)
    else if Word(Index, ')') or Word(Index, ']') then
      Dec(Parens)
    else if (Parens = 0) and Word(Index, ';') then
      Break
    { "function F: T => Value;" }
    else if (Parens = 0) and Word(Index, '=>') and IsBodyArrow(FTokens, Index) then
      Exit(Index);
    Inc(Index);
  end;
  Inc(Index);
  { the directives, each with its ";" (an external's name too) }
  while (Index < Length(FTokens)) and (At(Index).Kind = tkIdentifier) and
    ('|overload|override|virtual|dynamic|abstract|reintroduce|inline|static|stdcall|cdecl|register|pascal|safecall|' +
     'winapi|assembler|deprecated|platform|experimental|forward|external|message|final|noreturn|unimplemented|')
    .Contains('|' + At(Index).Lower + '|') do
  begin
    while (Index < Length(FTokens)) and not Word(Index, ';') do
      Inc(Index);
    Inc(Index);
  end;
  Result := Index;
end;

{ a word that opens a block its end closes: begin, asm, record; try, case and match as statements - as expressions
  (after :=, (, a comma ...) they have no end (Insight.Syntax's rule) }
function TInspector.OpensBlock(AIndex: Integer): Boolean;
begin
  var Token := At(AIndex);
  var Before := At(AIndex - 1);
  if Before.IsWord('.') then
    Exit(False);
  if Token.IsWord('begin') or Token.IsWord('asm') or RecordHasBody(FTokens, AIndex) then
    Exit(True);
  if Token.IsWord('case') or Token.IsWord('match') then
    Exit(ChoiceHasEnd(FTokens, AIndex));
  Result := TryHasEnd(FTokens, AIndex);
end;

{ the end of the block that begins at AIndex (begin, try, case, asm, record) }
function TInspector.MatchingEnd(AIndex: Integer): Integer;
begin
  var Depth := 0;
  var Index := AIndex;
  while Index < Length(FTokens) do
  begin
    var Token := At(Index);
    if OpensBlock(Index) then
      Inc(Depth)
    else if Token.IsWord('end') then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(Index);
    end;
    Inc(Index);
  end;
  Result := Length(FTokens) - 1;
end;

{ a routine from its procedure/function/constructor/destructor: its nested routines and its body; the token after it }
function TInspector.Routine(AIndex: Integer): Integer;
begin
  var Kind := At(AIndex).Lower;
  if Word(AIndex - 1, 'class') then
    Kind := 'class ' + Kind;
  { its name: the last of Name, TClass.Name, before its parameters or result }
  var Index := AIndex + 1;
  var Name := '';
  while (Index < Length(FTokens)) and ((At(Index).Kind = tkIdentifier) or Word(Index, '.')) do
  begin
    if At(Index).Kind = tkIdentifier then
      Name := At(Index).Text;
    Inc(Index);
  end;
  var NameAfter := Index;
  var External := False;
  var Header := HeaderEnd(AIndex);
  for var Scan := AIndex to Header - 1 do
    if Word(Scan, 'forward') or Word(Scan, 'external') or Word(Scan, 'abstract') then
      External := True;
  if External then
    Exit(Header);
  { "function F: T => Value;" sets its result; its body is checked as a statement }
  if Word(Header, '=>') then
  begin
    var Last := LambdaEnd(FTokens, Header);
    FRoutine := AIndex;
    FHeader := Header;
    FLast := Last;
    var First := if Word(Header + 1, 'begin') then Header + 2 else Header + 1;
    var Stop := if Word(Header + 1, 'begin') then Last - 1 else Last;
    Body(First, Stop);
    CheckNotFreed(First, Stop);
    FRoutine := -1;
    if (Kind = 'destructor') and SameText(Name, 'Destroy') then
    begin
      var Inherits := False;
      for var Scan := First to Stop do
        Inherits := Inherits or Word(Scan, 'inherited');
      if not Inherits then
        Add(AIndex, 'inherited', Format('%s without inherited', [Name]));
    end;
    Exit(Last + 1);
  end;
  { its declarations: nested routines, types with an end; then the body }
  Index := Header;
  while Index < Length(FTokens) do
  begin
    var Token := At(Index);
    if Token.IsWord('procedure') or Token.IsWord('function') or Token.IsWord('constructor') or Token.IsWord('destructor') then
    begin
      if Word(Index - 1, '=') or Word(Index - 1, ':') or Word(Index - 1, 'to') then
        Inc(Index)
      else
        Index := Routine(Index);
      Continue;
    end;
    if IsTypeStart(Index) and (Word(Index - 1, '=') or Word(Index - 1, 'packed')) then
    begin
      Index := SkipType(Index);
      Continue;
    end;
    if Token.IsWord('begin') or Token.IsWord('asm') then
    begin
      var Last := MatchingEnd(Index);
      if Token.IsWord('begin') then
      begin
        FRoutine := AIndex;
        FHeader := Header;
        FLast := Last;
        Body(Index + 1, Last - 1);
        CheckNotFreed(Index + 1, Last - 1);
        FRoutine := -1;
        var Sets := False;
        var Inherits := False;
        { set by a nested routine, or a variable absolute Result }
        for var Scan := Header to Index do
          Sets := Sets or Word(Scan, 'result');
        for var Scan := Index + 1 to Last - 1 do
        begin
          if Word(Scan, 'result') or Word(Scan, 'raise') or Word(Scan, 'yield') or (Word(Scan, 'exit') and Word(Scan + 1, '(')) or
            (Word(Scan, Name) and (Word(Scan + 1, ':=') or Word(Scan + 1, '.') or Word(Scan + 1, '['))) or
            Word(Scan, 'asm') then
            Sets := True;
          if Word(Scan, 'inherited') then
            Inherits := True;
        end;
        if (Kind = 'function') or (Kind = 'class function') then
        begin
          if not Sets then
            Add(AIndex, 'result', Format('function %s never sets its Result', [Name]));
        end
        else if ((Kind = 'destructor') and SameText(Name, 'Destroy')) or ((Kind = 'procedure') and SameText(Name, 'Loaded') and Word(NameAfter, ';')) then
        begin
          if not Inherits then
            Add(AIndex, 'inherited', Format('%s without inherited', [Name]));
        end;
      end;
      Exit(Last + 1);
    end;
    Inc(Index);
  end;
  Result := Index;
end;

{ Format('literal', [A, B]): the format's arguments (%d, %s ... not %%) and the array's elements }
procedure TInspector.CheckFormat(AIndex: Integer);
begin
  if not Word(AIndex + 1, '(') then
    Exit;
  var Index := AIndex + 2;
  var Pattern := '';
  while True do
  begin
    var Token := At(Index);
    if (Token.Kind <> tkString) or not Token.Text.StartsWith('''') or Token.Text.StartsWith('''''''') then
      Exit;
    Pattern := Pattern + Copy(Token.Text, 2, Length(Token.Text) - 2).Replace('''''', '''');
    Inc(Index);
    if Word(Index, '+') then
      Inc(Index)
    else
      Break;
  end;
  if not Word(Index, ',') or not Word(Index + 1, '[') then
    Exit;
  { the elements: commas at the array's own level }
  Index := Index + 2;
  var Depth := 0;
  var Elements := 0;
  var Empty := True;
  var Firsts: TArray<Integer> := [Index];
  while Index < Length(FTokens) do
  begin
    var Token := At(Index);
    if Token.IsWord('(') or Token.IsWord('[') then
      Inc(Depth)
    else if Token.IsWord(')') or Token.IsWord(']') then
    begin
      if Depth = 0 then
        Break;
      Dec(Depth);
    end
    else if (Depth = 0) and Token.IsWord(',') then
    begin
      Inc(Elements);
      Firsts := Firsts + [Index + 1];
    end;
    Empty := False;
    Inc(Index);
  end;
  if not Word(Index, ']') then
    Exit;
  if not Empty then
    Inc(Elements);
  Firsts := Firsts + [Index + 1];
  { the format's: an index (%0:s) or a width from the arguments (*) - not counted, not checked }
  var Wanted := 0;
  var Specs := '';
  var Position := 1;
  while Position <= Length(Pattern) do
  begin
    if Pattern[Position] <> '%' then
    begin
      Inc(Position);
      Continue;
    end;
    Inc(Position);
    if (Position <= Length(Pattern)) and (Pattern[Position] = '%') then
    begin
      Inc(Position);
      Continue;
    end;
    var Spec := Position;
    while (Position <= Length(Pattern)) and CharInSet(Pattern[Position], ['0'..'9', '-', '.', ':', '*']) do
      Inc(Position);
    var Flags := Copy(Pattern, Spec, Position - Spec);
    if Flags.Contains(':') or Flags.Contains('*') then
      Exit;
    if (Position <= Length(Pattern)) and CharInSet(UpCase(Pattern[Position]), ['D', 'U', 'E', 'F', 'G', 'N', 'M', 'P', 'S', 'X']) then
    begin
      Inc(Wanted);
      Specs := Specs + UpCase(Pattern[Position]);
    end
    else
      Exit;
    Inc(Position);
  end;
  if Wanted <> Elements then
  begin
    Add(AIndex, 'format', Format('Format: %d arguments for %d in its format', [Elements, Wanted]));
    Exit;
  end;
  { a value of another type raises EConvertError: an integer for %f too }
  for var I := 0 to Elements - 1 do
  begin
    var Kind := ValueKind(Firsts[I], Firsts[I + 1] - 2);
    var Takes := case Specs[I + 1] of 'D', 'U', 'X': 'i'; 'E', 'F', 'G', 'N', 'M': 'f'; 'S': 's' else '?';
    if (Kind = '?') or (Takes = '?') or (Kind = Takes) then
      Continue;
    var Names: array of string := ['an integer', 'a floating-point number', 'a text', 'a Boolean'];
    Add(Firsts[I], 'format', Format('Format: %%%s takes %s, this is %s: EConvertError when it runs',
      [LowerCase(Specs[I + 1]), Names[Pos(Takes, 'ifsb') - 1], Names[Pos(Kind, 'ifsb') - 1]]));
  end;
end;

{ 을 or 를, 이 or 가 ... after a value: right for some values only. Name + '을 ', and a place of a Format's literal }
procedure TInspector.CheckJosa;
const
  Advice = '%s after a value fits some values only: JosaFormat or JosaBind (System.Hangul) chooses';
var
  Text: string;

  { both written, 을(를): JosaFix may be around it }
  function OneWay(APlace: Integer): Boolean;
  begin
    Result := JosaFollows(Text, APlace) and not Copy(Text, APlace, 8).Contains('(') and not Copy(Text, APlace, 8).Contains('|');
  end;

  { a new line: "이 파일" at its start is no particle }
  function AfterBreak(AIndex: Integer): Boolean;
  begin
    Result := Word(AIndex - 2, 'sLineBreak') or (Word(AIndex - 2, ')') and Word(AIndex - 3, 'sLineBreak'));
  end;

begin
  for var I := 1 to High(FTokens) do
  begin
    var Token := At(I);
    if (Token.Kind <> tkString) or not Token.Text.StartsWith('''') then
      Continue;
    Text := Copy(Token.Text, 2, Length(Token.Text) - 2).Replace('''''', '''');

    { a value and then the text; not a literal, and not a particle chosen already }
    if Word(I - 1, '+') and (I > 1) and (At(I - 2).Kind <> tkString) and OneWay(1) and not AfterBreak(I) then
    begin
      Add(I, 'josa', Format(Advice, [Token.Text]));
      Continue;
    end;

    if not Word(I - 1, '(') or not Word(I - 2, 'Format') then
      Continue;
    var Place := 1;
    while Place < Length(Text) do
    begin
      if Text[Place] <> '%' then
      begin
        Inc(Place);
        Continue;
      end;
      Inc(Place);
      if Text[Place] = '%' then
      begin
        Inc(Place);
        Continue;
      end;
      while (Place < Length(Text)) and CharInSet(Text[Place], ['0'..'9', '-', '.', ':', '*']) do
        Inc(Place);
      Inc(Place);
      if OneWay(Place) then
      begin
        Add(I, 'josa', Format(Advice, [Token.Text]));
        Break;
      end;
    end;
  end;
end;

{ "while Condition do ;" waits for it: meant, but not when a block follows }
function TInspector.WaitsAt(ADo: Integer): Boolean;
begin
  if not Word(ADo, 'do') or Word(ADo + 2, 'begin') then
    Exit(False);
  var Index := ADo - 1;
  while (Index > 0) and not Word(Index, ';') and not Word(Index, 'for') and not Word(Index, 'with') and not Word(Index, 'on') do
  begin
    if Word(Index, 'while') then
      Exit(True);
    Dec(Index);
  end;
  Result := False;
end;

{ the statements' checks, AFirst..ALast (a block's inside) }
procedure TInspector.Body(AFirst, ALast: Integer);
type
  TOpen = record
    Word: string;
    InFinally: Boolean;
  end;
begin
  var Opens: TArray<TOpen> := nil;
  var Index := AFirst;
  while Index <= ALast do
  begin
    var Token := At(Index);
    if OpensBlock(Index) then
    begin
      var Open: TOpen;
      Open.Word := Token.Lower;
      Open.InFinally := False;
      Opens := Opens + [Open];
    end
    else if Token.IsWord('end') then
    begin
      if Length(Opens) > 0 then
        SetLength(Opens, Length(Opens) - 1);
    end
    else if Token.IsWord('finally') then
    begin
      if (Length(Opens) > 0) and (Opens[High(Opens)].Word = 'try') then
        Opens[High(Opens)].InFinally := True;
    end
    else if Token.IsWord('with') and not IsWithBracket(FTokens, Index + 1) then
      Add(Index, 'with', 'with statement: what its names qualify is not plain')
    else if Token.IsWord('except') and Word(Index + 1, 'end') then
    begin
      { a comment there says why: meant }
      var Between := Copy(FText, Token.Offset + Length(Token.Text) + 1, At(Index + 1).Offset - Token.Offset - Length(Token.Text));
      if not (Between.Contains('{') or Between.Contains('//') or Between.Contains('(*')) then
        Add(Index, 'except', 'empty except block: the exception is lost');
    end
    else if Token.IsWord('exit') and not Word(Index - 1, '.') then
    begin
      for var Open in Opens do
        if Open.InFinally then
        begin
          Add(Index, 'finallyExit', 'Exit in a finally block');
          Break;
        end;
    end
    else if Token.IsWord('.') and Word(Index + 1, 'destroy') and (Word(Index + 2, ';') or Word(Index + 2, 'end')) then
      Add(Index + 1, 'destroy', 'Destroy called: Free it')
    else if (Token.IsWord('=') or Token.IsWord('<>')) and (Word(Index + 1, 'true') or Word(Index + 1, 'false')) and
      not IsNullableFlag(Index - 1) then
      Add(Index, 'boolean', Format('a Boolean compared with %s', [At(Index + 1).Text]))
    else if (Token.IsWord('true') or Token.IsWord('false')) and (Word(Index + 1, '=') or Word(Index + 1, '<>')) and
      not Word(Index - 1, ':') and not IsNullableFlag(Index + 2) then
      Add(Index, 'boolean', Format('a Boolean compared with %s', [Token.Text]))
    else if (Token.IsWord('then') or Token.IsWord('do') or Token.IsWord('else')) and Word(Index + 1, ';') and
      not WaitsAt(Index) then
      Add(Index + 1, 'empty', Format('empty statement after %s', [Token.Lower]))
    else if Token.IsWord('raise') and (At(Index + 1).Kind = tkIdentifier) and Word(Index + 2, '(') then
    begin
      var Name := At(Index + 1).Text;
      if (Length(Name) > 1) and (Name[1] = 'E') and CharInSet(Name[2], ['A'..'Z']) then
      begin
        var Close := Index + 3;
        var Depth := 0;
        while (Close <= ALast) and not ((Depth = 0) and Word(Close, ')')) do
        begin
          if Word(Close, '(') then
            Inc(Depth)
          else if Word(Close, ')') then
            Dec(Depth);
          Inc(Close);
        end;
        if Word(Close + 1, ';') or Word(Close + 1, 'end') or Word(Close + 1, 'at') then
          Add(Index + 1, 'raiseCast', Format('raise of a typecast: raise %s.Create', [Name]));
      end;
    end
    else if Token.IsWord('format') and not Word(Index - 1, '.') then
      CheckFormat(Index)
    else if (Token.Kind = tkIdentifier) and (Word(Index - 1, ';') or Word(Index - 1, 'begin') or Word(Index - 1, 'then') or
      Word(Index - 1, 'do') or Word(Index - 1, 'else') or Word(Index - 1, 'try') or Word(Index - 1, 'finally') or
      Word(Index - 1, 'repeat') or (Index = AFirst)) then
    begin
      { Name := Name; (a dotted name) }
      var Target := '';
      var Scan := Index;
      while (Scan <= ALast) and ((At(Scan).Kind = tkIdentifier) or Word(Scan, '.')) do
      begin
        Target := Target + At(Scan).Lower;
        Inc(Scan);
      end;
      if Word(Scan, ':=') then
      begin
        var Source := '';
        var From := Scan + 1;
        Scan := From;
        while (Scan <= ALast) and ((At(Scan).Kind = tkIdentifier) or Word(Scan, '.')) do
        begin
          Source := Source + At(Scan).Lower;
          Inc(Scan);
        end;
        if (Source = Target) and (Word(Scan, ';') or Word(Scan, 'end') or Word(Scan, 'else')) then
          Add(Index, 'self', Format('%s assigned to itself', [Copy(At(Index).Text, 1, MaxInt)]));
      end;
    end;
    Inc(Index);
  end;
  StatementList(AFirst, ALast);
  CheckSql(AFirst, ALast);
end;

{ ---- the statements ---- }

function TInspector.SameTokens(AFirst, ALast, BFirst, BLast: Integer): Boolean;
begin
  if (ALast - AFirst) <> (BLast - BFirst) then
    Exit(False);
  for var I := 0 to ALast - AFirst do
  begin
    var Left := At(AFirst + I);
    var Right := At(BFirst + I);
    if Left.Kind <> Right.Kind then
      Exit(False);
    if (if Left.Kind = tkIdentifier then not SameText(Left.Text, Right.Text) else Left.Text <> Right.Text) then
      Exit(False);
  end;
  Result := True;
end;

{ a compiler directive between: another build may see other code there }
function TInspector.HasDirective(AFirst, ALast: Integer): Boolean;
begin
  var Between := Copy(FText, At(AFirst).Offset + 1, At(ALast).Offset - At(AFirst).Offset);
  Result := Between.Contains('{$') or Between.Contains('(*$');
end;

{ AWord (then, do, of) of the statement whose condition starts at AIndex }
function TInspector.WordAhead(AIndex, ALast: Integer; const AWord: string): Integer;
begin
  var Depth := 0;
  var Ifs := 0;
  var Index := AIndex;
  while Index <= ALast do
  begin
    var Token := At(Index);
    if Token.IsWord('(') or Token.IsWord('[') then
      Inc(Depth)
    else if Token.IsWord(')') or Token.IsWord(']') then
      Dec(Depth)
    else if OpensBlock(Index) then
      Index := MatchingEnd(Index)
    else if (Depth = 0) and Token.IsWord(';') then
      Exit(-1)
    else if (Depth = 0) and Token.IsWord('if') then
      Inc(Ifs)
    else if (Depth = 0) and Token.IsWord(AWord) and not Word(Index - 1, '.') then
      Exit(if Ifs = 0 then Index else -1);
    Inc(Index);
  end;
  Result := -1;
end;

{ the last token of a statement without statements of its own (an anonymous method's apart) }
function TInspector.SimpleEnd(AIndex, ALast: Integer): Integer;
begin
  var Depth := 0;
  var Ifs := 0;
  var Index := AIndex;
  while Index <= ALast do
  begin
    var Token := At(Index);
    if Token.IsWord('(') or Token.IsWord('[') then
      Inc(Depth)
    else if Token.IsWord(')') or Token.IsWord(']') then
      Dec(Depth)
    else if OpensBlock(Index) then
      Index := MatchingEnd(Index)
    { try, case and match as expressions }
    else if (Token.IsWord('try') or Token.IsWord('case') or Token.IsWord('match')) and not Word(Index - 1, '.') then
      Exit(-1)
    else if Depth = 0 then
    begin
      if Token.IsWord('if') then
        Inc(Ifs)
      else if Token.IsWord('else') and (Ifs > 0) then
        Dec(Ifs)
      else if Token.IsWord(';') or Token.IsWord('else') or
        ((Token.IsWord('end') or Token.IsWord('until') or Token.IsWord('except') or Token.IsWord('finally')) and
        not Word(Index - 1, '.')) then
        Exit(Index - 1);
    end;
    Inc(Index);
  end;
  Result := ALast;
end;

{ past a name, dotted: the token after it }
function TInspector.NameEnd(AIndex, ALast: Integer): Integer;
begin
  Result := AIndex;
  while (Result <= ALast) and (At(Result).Kind = tkIdentifier) do
  begin
    Inc(Result);
    if not Word(Result, '.') then
      Break;
    Inc(Result);
  end;
end;

{ the begin of the anonymous method at AIndex (procedure, function, the => of a lambda with a block), -1 when it is none }
function TInspector.AnonymousBegin(AIndex, ALast: Integer): Integer;
begin
  if Word(AIndex, '=>') and Word(AIndex + 1, 'begin') then
    Exit(AIndex + 1);
  if not (Word(AIndex, 'procedure') or Word(AIndex, 'function')) or Word(AIndex - 1, ':') or Word(AIndex - 1, '=') or
    Word(AIndex - 1, 'to') or Word(AIndex - 1, '.') then
    Exit(-1);
  for var Index := AIndex + 1 to ALast do
    if Word(Index, 'begin') then
      Exit(Index);
  Result := -1;
end;

{ the statement at AIndex: its last token }
function TInspector.Statement(AIndex, ALast: Integer): Integer;
begin
  var Token := At(AIndex);
  if AIndex > ALast then
    Exit(-1);
  if (Token.Kind = tkIdentifier) and Word(AIndex + 1, ':') then
    Exit(Statement(AIndex + 2, ALast));
  if Token.IsWord('if') then
    Exit(IfStatement(AIndex, ALast));
  if Token.IsWord('begin') or Token.IsWord('asm') or Token.IsWord('try') or Token.IsWord('case') or Token.IsWord('match') then
  begin
    if not OpensBlock(AIndex) then
      Exit(-1);
    Result := MatchingEnd(AIndex);
    if Token.IsWord('begin') then
      StatementList(AIndex + 1, Result - 1)
    else if Token.IsWord('try') then
      TryStatement(AIndex, Result)
    else if Token.IsWord('case') then
      CaseStatement(AIndex, Result);
    Exit;
  end;
  if Token.IsWord('repeat') then
  begin
    var Last := StatementList(AIndex + 1, ALast);
    if (Last < 0) or not Word(Last, 'until') then
      Exit(-1);
    CheckLoop(AIndex, AIndex + 1, Last - 1);
    Exit(SimpleEnd(Last + 1, ALast));
  end;
  if Token.IsWord('for') or Token.IsWord('while') or Token.IsWord('with') then
  begin
    var DoAt := WordAhead(AIndex + 1, ALast, 'do');
    if DoAt < 0 then
      Exit(-1);
    { "do ;" }
    if Word(DoAt + 1, ';') then
      Exit(DoAt);
    Result := Statement(DoAt + 1, ALast);
    if (Result > 0) and not Token.IsWord('with') then
      CheckLoop(AIndex, DoAt + 1, Result);
    if (Result > 0) and Token.IsWord('for') then
      CheckFor(AIndex, DoAt, Result);
    Exit;
  end;
  Result := SimpleEnd(AIndex, ALast);
  if Result >= AIndex then
    SimpleStatement(AIndex, Result);
end;

{ statements up to ALast, or the until that ends them: where that is, -1 when one was not understood }
function TInspector.StatementList(AFirst, ALast: Integer): Integer;
begin
  var Starts: TArray<Integer> := nil;
  var Ends: TArray<Integer> := nil;
  var Index := AFirst;
  while Index <= ALast do
  begin
    if Word(Index, ';') then
    begin
      Inc(Index);
      Continue;
    end;
    if Word(Index, 'until') then
      Break;
    var Last := Statement(Index, ALast);
    if Last < Index then
    begin
      Index := -1;
      Break;
    end;
    Starts := Starts + [Index];
    Ends := Ends + [Last];
    Index := Last + 1;
    if (Index <= ALast) and not Word(Index, ';') and not Word(Index, 'until') then
    begin
      Index := -1;
      Break;
    end;
  end;
  for var I := 0 to High(Starts) do
  begin
    if (I < High(Starts)) and (Word(Starts[I], 'exit') or Word(Starts[I], 'raise') or Word(Starts[I], 'break') or
      Word(Starts[I], 'continue')) and not Word(Starts[I] + 1, '.') and not Word(Starts[I] + 1, ':=') and
      not Word(Starts[I + 1] + 1, ':') and not HasDirective(Starts[I], Starts[I + 1]) then
      Add(Starts[I + 1], 'unreachable', Format('never runs: after the %s of line %d', [At(Starts[I]).Lower, At(Starts[I]).Line]));
    CheckGuard(Starts, Ends, I);
    CheckFreed(Starts, Ends, I);
  end;
  Result := Index;
end;

{ if .. then .. else if .. else }
function TInspector.IfStatement(AIndex, ALast: Integer): Integer;
begin
  var Firsts: TArray<Integer> := nil;
  var Lasts: TArray<Integer> := nil;
  var Index := AIndex;
  while True do
  begin
    var ThenAt := WordAhead(Index + 1, ALast, 'then');
    if ThenAt < 0 then
      Exit(-1);
    for var I := 0 to High(Firsts) do
      if (ThenAt - Index > 2) and SameTokens(Firsts[I], Lasts[I], Index + 1, ThenAt - 1) and not HasDirective(AIndex, ThenAt) then
      begin
        Add(Index, 'sameCondition', Format('the condition of line %d again: this branch never runs', [At(Firsts[I]).Line]));
        Break;
      end;
    Firsts := Firsts + [Index + 1];
    Lasts := Lasts + [ThenAt - 1];
    var ThenEnd := ThenAt;
    if not Word(ThenAt + 1, ';') and not Word(ThenAt + 1, 'else') then
      ThenEnd := Statement(ThenAt + 1, ALast);
    if ThenEnd < 0 then
      Exit(-1);
    if (ThenEnd + 1 > ALast) or not Word(ThenEnd + 1, 'else') then
      Exit(ThenEnd);
    var ElseAt := ThenEnd + 1;
    if Word(ElseAt + 1, 'if') then
    begin
      Index := ElseAt + 1;
      Continue;
    end;
    if (ElseAt = ALast) or Word(ElseAt + 1, ';') then
      Exit(ElseAt);
    Result := Statement(ElseAt + 1, ALast);
    { begin end twice: comments, perhaps }
    if (Result > 0) and (ThenEnd > ThenAt) and SameTokens(ThenAt + 1, ThenEnd, ElseAt + 1, Result) and
      not (Word(ThenAt + 1, 'begin') and Word(ThenAt + 2, 'end')) and not HasDirective(ThenAt, Result + 1) then
      Add(Index, 'sameBranches', 'then and else are the same');
    Exit;
  end;
end;

{ try .. except/finally .. end }
procedure TInspector.TryStatement(AIndex, AEnd: Integer);
begin
  var Middle := AIndex + 1;
  while (Middle < AEnd) and not ((Word(Middle, 'except') or Word(Middle, 'finally')) and not Word(Middle - 1, '.')) do
    if OpensBlock(Middle) then
      Middle := MatchingEnd(Middle) + 1
    else
      Inc(Middle);
  StatementList(AIndex + 1, Middle - 1);
  if Middle >= AEnd then
    Exit;
  if Word(Middle, 'finally') then
    CheckCreateInTry(AIndex, Middle, AEnd);
  if not Word(Middle + 1, 'on') then
  begin
    StatementList(Middle + 1, AEnd - 1);
    Exit;
  end;
  var Index := Middle + 1;
  while Index < AEnd do
  begin
    if Word(Index, ';') then
    begin
      Inc(Index);
      Continue;
    end;
    if Word(Index, 'else') then
    begin
      StatementList(Index + 1, AEnd - 1);
      Exit;
    end;
    var DoAt := if Word(Index, 'on') then WordAhead(Index + 1, AEnd - 1, 'do') else -1;
    if DoAt < 0 then
      Exit;
    if Word(DoAt + 1, ';') or Word(DoAt + 1, 'end') or Word(DoAt + 1, 'else') then
    begin
      Index := DoAt + 1;
      Continue;
    end;
    var Last := Statement(DoAt + 1, AEnd - 1);
    if Last < 0 then
      Exit;
    if Word(Index + 2, ':') then
      for var Scan := DoAt + 1 to Last do
        if Word(Scan, 'raise') and Word(Scan + 1, At(Index + 1).Text) and
          (Word(Scan + 2, ';') or Word(Scan + 2, 'end') or Word(Scan + 2, 'else')) then
          Add(Scan, 'raiseAgain', Format('raise %s frees it and raises it as new: raise alone', [At(Index + 1).Text]));
    Index := Last + 1;
  end;
end;

{ case .. of labels: statement; .. else .. end }
procedure TInspector.CaseStatement(AIndex, AEnd: Integer);
begin
  var Index := WordAhead(AIndex + 1, AEnd - 1, 'of');
  if Index < 0 then
    Exit;
  Inc(Index);
  while Index < AEnd do
  begin
    if Word(Index, ';') then
    begin
      Inc(Index);
      Continue;
    end;
    if Word(Index, 'else') then
    begin
      StatementList(Index + 1, AEnd - 1);
      Exit;
    end;
    var Depth := 0;
    while (Index < AEnd) and not ((Depth = 0) and Word(Index, ':')) do
    begin
      if Word(Index, '(') or Word(Index, '[') then
        Inc(Depth)
      else if Word(Index, ')') or Word(Index, ']') then
        Dec(Depth)
      else if Word(Index, ';') or Word(Index, 'begin') then
        Exit;
      Inc(Index);
    end;
    Inc(Index);
    if (Index >= AEnd) or Word(Index, ';') then
      Continue;
    Index := Statement(Index, AEnd - 1);
    if Index < 0 then
      Exit;
    Inc(Index);
  end;
end;

procedure TInspector.SimpleStatement(AFirst, ALast: Integer);
begin
  { EName.Create(...) alone }
  var Name := At(AFirst).Text;
  if (At(AFirst).Kind = tkIdentifier) and (Length(Name) > 2) and (Name[1] = 'E') and CharInSet(Name[2], ['A'..'Z']) and
    Word(AFirst + 1, '.') and At(AFirst + 2).Lower.StartsWith('create') then
  begin
    var Close := AFirst + 3;
    if Word(Close, '(') then
    begin
      var Depth := 0;
      while Close <= ALast do
      begin
        if Word(Close, '(') then
          Inc(Depth)
        else if Word(Close, ')') then
        begin
          Dec(Depth);
          if Depth = 0 then
            Break;
        end;
        Inc(Close);
      end;
      Inc(Close);
    end;
    if Close > ALast then
      Add(AFirst, 'notRaised', Format('%s created, not raised', [Name]));
  end;
  { the bodies of its anonymous methods }
  var Index := AFirst;
  while Index <= ALast do
  begin
    var Start := AnonymousBegin(Index, ALast);
    if Start > 0 then
    begin
      var Last := MatchingEnd(Start);
      StatementList(Start + 1, Last - 1);
      Index := Last;
    end;
    Inc(Index);
  end;
end;

{ the anonymous method at AMethod outlives the pass of the loop whose body begins at AFirst: it is assigned, put in an
  array, or handed to a routine that keeps what it gets (Add..., Queue ...). ALocals: the loop's variables, |a|b| }
function TInspector.KeepsMethod(AMethod, AFirst: Integer; const ALocals: string): Boolean;
begin
  var Depth := 0;
  var Index := AMethod - 1;
  while Index >= AFirst do
  begin
    var Token := At(Index);
    if Token.IsWord(')') or Token.IsWord(']') then
      Inc(Depth)
    else if Token.IsWord('[') then
      Dec(Depth, Ord(Depth > 0))
    else if Token.IsWord('(') then
    begin
      if Depth = 0 then
      begin
        { "X with (OnClick := ...)": the object keeps it }
        if IsWithBracket(FTokens, Index) then
          Exit(True);
        var Callee := '|' + At(Index - 1).Lower + '|';
        if At(Index - 1).Kind <> tkIdentifier then
          Exit(False);
        if '|queue|forcequeue|createanonymousthread|run|start|post|enqueue|'.Contains(Callee) then
          Exit(True);
        for var Prefix in ['add', 'insert', 'append', 'push', 'register', 'subscribe'] do
          if At(Index - 1).Lower.StartsWith(Prefix) then
            Exit(True);
        Exit(False);
      end;
      Dec(Depth);
    end
    else if (Depth = 0) and Token.IsWord(':=') and not IsArgumentName(FTokens, Index - 1) then
    begin
      { what it is assigned to: a variable of the loop's own ends with the pass }
      var Target := Index - 1;
      while (Target > AFirst) and ((At(Target).Kind = tkIdentifier) or Word(Target, '.')) and
        not Word(Target, 'begin') and not Word(Target, 'then') and not Word(Target, 'do') and not Word(Target, 'else') do
        Dec(Target);
      var Statement := Target;
      if not Word(Statement, 'var') and (At(Statement).Kind <> tkIdentifier) then
        Inc(Statement);
      while Word(Statement, 'begin') or Word(Statement, 'then') or Word(Statement, 'do') or Word(Statement, 'else') do
        Inc(Statement);
      { "var X: T := ", "X[I] := " and the like: not sure }
      Exit((At(Statement).Kind = tkIdentifier) and not Word(Statement, 'var') and not Word(Target, ':') and
        not Word(Target, ']') and (Word(Statement + 1, '.') or not ALocals.Contains('|' + At(Statement).Lower + '|')));
    end
    else if (Depth = 0) and (Token.IsWord(';') or Token.IsWord('begin') or Token.IsWord('then') or Token.IsWord('do')) then
      Exit(False);
    Dec(Index);
  end;
  Result := False;
end;

{ a loop (at ALoop: for, while, repeat) and its body: anonymous methods and lambdas kept from it that use the variable of
  a for declared before it. The inline variables of a loop are others in each pass (not in Delphi) }
procedure TInspector.CheckLoop(ALoop, AFirst, ALast: Integer);
begin
  if not Word(ALoop, 'for') or Word(ALoop + 1, 'var') then
    Exit;
  var Locals := '|' + At(ALoop + 1).Lower + '|';
  var Index := AFirst;
  while Index <= ALast do
  begin
    var Arrow := LambdaArrow(FTokens, Index);
    var Start := if Arrow > 0 then Arrow else AnonymousBegin(Index, ALast);
    if Start < 0 then
    begin
      Inc(Index);
      Continue;
    end;
    var Last := if Arrow > 0 then LambdaEnd(FTokens, Arrow) else MatchingEnd(Start);
    { its own names hide the loop's }
    var Own := '|';
    for var Scan := (if Arrow > 0 then Index else Index + 1) to Last do
      if (At(Scan).Kind = tkIdentifier) and ((Arrow > Scan) or Word(Scan + 1, ':') or Word(Scan + 1, ',') or Word(Scan - 1, 'var')) and
        ((Scan < Start) or Word(Scan - 1, 'var')) then
        Own := Own + At(Scan).Lower + '|';
    var Used := '';
    for var Scan := Start + 1 to Last do
      if (At(Scan).Kind = tkIdentifier) and not Word(Scan - 1, '.') and Locals.Contains('|' + At(Scan).Lower + '|') and
        not Own.Contains('|' + At(Scan).Lower + '|') then
      begin
        Used := At(Scan).Text;
        Break;
      end;
    if (Used <> '') and KeepsMethod(Index, AFirst, Locals) then
    begin
      { the loop ends with it: Add(...); ... Exit }
      var Ends := False;
      var After := Last + 1;
      while (After <= ALast) and not Word(After, 'end') do
        if OpensBlock(After) then
          After := MatchingEnd(After) + 1
        else
        begin
          if Word(After - 1, ';') and (Word(After, 'exit') or Word(After, 'break') or Word(After, 'raise')) then
            Ends := True;
          Inc(After);
        end;
      var Known := False;
      for var Found in FFound do
        if (Found.Kind = 'loopCapture') and (Found.Line = At(Index).Line) and (Found.Column = At(Index).Column) then
          Known := True;
      if not Known and not Ends then
        Add(Index, 'loopCapture', Format('kept from a loop, it uses %s, one variable for all passes: every one sees the last value ' +
          '(for var %0:s: another in each pass)', [Used]));
    end;
    Index := Last + 1;
  end;
end;

{ statement AAt opens a lock and a statement after it, in the same list, releases it: what is between may raise }
procedure TInspector.CheckGuard(AStarts, AEnds: TArray<Integer>; AAt: Integer);
const
  Openers: array[0..5] of string = ('enter', 'lock', 'acquire', 'beginread', 'beginwrite', 'entercriticalsection');
  Closers: array[0..5] of string = ('leave', 'unlock', 'release', 'endread', 'endwrite', 'leavecriticalsection');
begin
  var First := AStarts[AAt];
  var After := NameEnd(First, AEnds[AAt]);
  if (After = First) or ((After <= AEnds[AAt]) and not (Word(After, '(') and Word(AEnds[AAt], ')'))) then
    Exit;
  var Closer := '';
  for var I := 0 to High(Openers) do
    if Word(After - 1, Openers[I]) then
      Closer := Closers[I];
  if (Closer = 'leave') and (At(First).IsWord('TMonitor') or Word(After - 3, 'TMonitor')) then
    Closer := 'exit';
  { a routine of the class's own (Lock;) may be anything }
  if (Closer = '') or ((After - 1 = First) and (Closer <> 'leavecriticalsection')) then
    Exit;
  var Risky := False;
  for var I := AAt + 1 to High(AStarts) do
  begin
    var Start := AStarts[I];
    if Word(Start, 'try') or Word(Start, 'defer') then
      Exit;
    var Last := NameEnd(Start, AEnds[I]);
    if (Last > Start) and Word(Last - 1, Closer) and (Last - Start = After - First) and
      SameTokens(First, After - 2, Start, Last - 2) and SameTokens(After, AEnds[AAt], Last, AEnds[I]) then
    begin
      if Risky and not HasDirective(First, Start) then
        Add(After - 1, 'unguarded', Format('%s, and %s not in a finally: what is between may raise', [At(After - 1).Text, At(Last - 1).Text]));
      Exit;
    end;
    { plain assignments do not raise }
    var Calls := not Word(Last, ':=');
    for var Scan := Start to AEnds[I] do
      Calls := Calls or Word(Scan, '(');
    Risky := Risky or Calls;
  end;
end;

{ statement AAt is Name.Free or FreeAndNil(Name): Name used after it, in the same list }
procedure TInspector.CheckFreed(AStarts, AEnds: TArray<Integer>; AAt: Integer);
begin
  var First := AStarts[AAt];
  var After := NameEnd(First, AEnds[AAt]);
  var Name := After - 3;
  var IsNil := Word(First, 'freeandnil') and (After = First + 1) and Word(After, '(') and Word(AEnds[AAt], ')') and
    (NameEnd(First + 2, AEnds[AAt] - 1) = AEnds[AAt]);
  if IsNil then
  begin
    First := First + 2;
    Name := AEnds[AAt] - 1;
    { a field: a routine called between may set it }
    if LocalAt(At(First).Text) < 0 then
      Exit;
  end
  else if (After <= AEnds[AAt]) or (After - First < 3) or not Word(After - 1, 'free') or
    Word(First, 'inherited') or Word(First, 'result') then
    Exit;
  for var I := AAt + 1 to High(AStarts) do
  begin
    if Word(AStarts[I], 'exit') and Word(AStarts[I] + 1, ';') then
      Exit;
    for var Scan := AStarts[I] to AEnds[I] do
    begin
      if Word(Scan - 1, '.') or not SameTokens(First, Name, Scan, Scan + Name - First) then
        Continue;
      var Next := Scan + Name - First + 1;
      { set again, perhaps in a branch }
      if Word(Next, ':=') then
        Exit;
      { Free of nil does nothing }
      if IsNil and Word(Next, '.') and (Word(Next + 1, 'free') or Word(Next + 1, 'disposeof')) then
        Exit;
      if Word(Next, '.') and not HasDirective(First, Next) then
        Add(Scan, 'freedUse', Format('%s used after its %s (line %d)', [At(Scan + Name - First).Text,
          if IsNil then 'FreeAndNil' else 'Free', At(First).Line]));
      { a use, or handed to a routine that may set it, or a new declaration }
      Exit;
    end;
  end;
end;

{ ---- what fails when it runs ---- }

{ the name at AIndex is a variable's own, not a member's after a dot }
function TInspector.IsVariable(AIndex: Integer): Boolean;
begin
  Result := (At(AIndex).Kind = tkIdentifier) and not Word(AIndex - 1, '.');
end;

{ what the routine declares, its parameters too, by name: the place, -1 for a name declared in several places (a nested
  routine's, another block's). Read once for each routine }
procedure TInspector.ReadLocals;
begin
  FLocals.Clear;
  FLocalsOf := FRoutine;
  for var I := FRoutine to FLast do
  begin
    { a lambda's names: their types are not known here }
    if Word(I, '=>') and not IsBodyArrow(FTokens, I) then
      for var Name := LambdaStart(FTokens, I) to I - 1 do
        if At(Name).Kind = tkIdentifier then
          FLocals.AddOrSetValue(At(Name).Lower, -1);
    { "A, B: T" and "var A :=": from the sign back to the names }
    if (FTokens[I].Kind <> tkSymbol) or not (Word(I, ':') or (Word(I, ':=') and Word(I - 2, 'var'))) then
      Continue;
    var First := I - 1;
    if (At(First).Kind <> tkIdentifier) or IsMemberName(FTokens, First) then
      Continue;
    while Word(First - 1, ',') and (At(First - 2).Kind = tkIdentifier) do
      Dec(First, 2);
    if not (Word(First - 1, 'var') or (Word(I, ':') and (Word(First - 1, '(') or Word(First - 1, ';') or Word(First - 1, 'const') or
      Word(First - 1, 'out') or Word(First - 1, 'threadvar')))) then
      Continue;
    var Place := First;
    while Place < I do
    begin
      var Name := At(Place).Lower;
      FLocals.AddOrSetValue(Name, if FLocals.ContainsKey(Name) then -1 else Place);
      Inc(Place, 2);
    end;
  end;
end;

function TInspector.LocalAt(const AName: string): Integer;
begin
  if FRoutine < 0 then
    Exit(-1);
  if FLocalsOf <> FRoutine then
    ReadLocals;
  if not FLocals.TryGetValue(LowerCase(AName), Result) then
    Result := -1;
end;

{ the type a local variable or parameter is declared with, in lower case: a plain name; '' for another, or not known }
function TInspector.LocalType(const AName: string): string;
begin
  Result := '';
  var Place := LocalAt(AName);
  if Place < 0 then
    Exit;
  while not Word(Place, ':') and not Word(Place, ':=') do
    Inc(Place);
  if Word(Place, ':') and (Word(Place + 2, ';') or Word(Place + 2, ')') or Word(Place + 2, '=') or Word(Place + 2, ':=') or
    Word(Place + 1, 'array') or Word(Place + 1, 'tarray')) then
    Result := At(Place + 1).Lower;
end;

{ the value that ends or starts at AIndex is a name this file declares as a Boolean?, or an expression in brackets with
  one, "(F and True)": "= True" is no more than it says there }
function TInspector.IsNullableFlag(AIndex: Integer): Boolean;
begin
  Result := False;
  var Open := -1;
  if Word(AIndex, '(') then
    Open := AIndex
  else if Word(AIndex, ')') then
    Open := OpenBracket(FTokens, AIndex);
  { behind a name it is a call's: its result's type counts, not its arguments' }
  if (Open >= 0) and ((At(Open - 1).Kind <> tkIdentifier) or At(Open - 1).IsOperator or IsReservedWord(At(Open - 1).Text)) then
  begin
    var Inside := Open + 1;
    while (Inside < High(FTokens)) and not Word(Inside, ')') do
    begin
      if IsNullableFlag(Inside) then
        Exit(True);
      if Word(Inside, '(') or Word(Inside, '[') then
        Inside := CloseBracket(FTokens, Inside);
      Inc(Inside);
    end;
    Exit;
  end;
  { a call's or an element's name }
  if Word(AIndex, ')') or Word(AIndex, ']') then
  begin
    var Depth := 0;
    repeat
      if Word(AIndex, ')') or Word(AIndex, ']') then
        Inc(Depth)
      else if Word(AIndex, '(') or Word(AIndex, '[') then
        Dec(Depth);
      Dec(AIndex);
    until (Depth = 0) or (AIndex < 0);
  end;
  while Word(AIndex + 1, '.') and (At(AIndex + 2).Kind = tkIdentifier) do
    Inc(AIndex, 2);
  if At(AIndex).Kind <> tkIdentifier then
    Exit;
  var Name := At(AIndex).Text;
  for var I := 3 to High(FTokens) do
  begin
    if not (Word(I, '?') and Word(I - 1, 'boolean') and Word(I - 2, ':')) then
      Continue;
    { the names before the ":", or the routine's before its parameters }
    var Place := I - 3;
    if Word(Place, ')') then
      while (Place > 0) and not Word(Place, '(') do
        Dec(Place);
    if Word(Place, '(') then
      Dec(Place);
    while At(Place).Kind = tkIdentifier do
    begin
      if SameText(At(Place).Text, Name) then
        Exit(True);
      if not Word(Place - 1, ',') then
        Break;
      Dec(Place, 2);
    end;
  end;
end;

{ a value as Format sees it: i an integer, f a floating-point number, s a text, b a Boolean, ? not known }
function TInspector.ValueKind(AFirst, ALast: Integer): Char;
const
  Integers = '|integer|cardinal|int64|uint64|nativeint|nativeuint|byte|shortint|word|smallint|longint|longword|';
  Reals = '|double|single|extended|currency|real|tdatetime|tdate|ttime|';
  Texts = '|string|char|unicodestring|ansistring|widestring|widechar|ansichar|pchar|';
begin
  Result := '?';
  var Token := At(AFirst);
  if AFirst = ALast then
  begin
    if Token.Kind = tkString then
      Exit('s');
    if Token.Kind = tkNumber then
      Exit(if Token.Text.Contains('.') or (CharInSet(Token.Text[1], ['0'..'9']) and Token.Lower.Contains('e')) then 'f' else 'i');
    if Token.IsWord('true') or Token.IsWord('false') then
      Exit('b');
    if Token.Kind <> tkIdentifier then
      Exit;
    var Name := '|' + LocalType(Token.Text) + '|';
    if Name = '||' then
      Exit;
    if Integers.Contains(Name) then
      Exit('i');
    if Reals.Contains(Name) then
      Exit('f');
    if Texts.Contains(Name) then
      Exit('s');
    if Name = '|boolean|' then
      Exit('b');
    Exit;
  end;
  { List.Count }
  if (NameEnd(AFirst, ALast) > ALast) and Word(ALast, 'count') then
    Exit('i');
  { Length(X), IntToStr(X): one call, nothing after it }
  if not Word(AFirst + 1, '(') or not Word(ALast, ')') then
    Exit;
  var Depth := 0;
  for var I := AFirst + 1 to ALast - 1 do
  begin
    if Word(I, '(') then
      Inc(Depth)
    else if Word(I, ')') then
      Dec(Depth);
    if Depth = 0 then
      Exit;
  end;
  if Token.IsWord('length') or Token.IsWord('strtoint') then
    Result := 'i'
  else if Token.IsWord('inttostr') or Token.IsWord('floattostr') or Token.IsWord('datetostr') or Token.IsWord('datetimetostr') then
    Result := 's';
end;

{ the loop is left after AIndex }
function TInspector.LeavesAfter(AIndex, ALast: Integer): Boolean;
begin
  for var I := AIndex to ALast do
    if (Word(I, 'exit') or Word(I, 'break') or Word(I, 'raise') or Word(I, 'abort') or Word(I, 'goto')) and not Word(I - 1, '.') then
      Exit(True);
  Result := False;
end;

{ AIndex is in an anonymous method begun after AFirst: it may run another time }
function TInspector.IsDeferred(AFirst, AIndex: Integer): Boolean;
begin
  for var I := AFirst to AIndex - 1 do
    if Word(I, 'procedure') or Word(I, 'function') or Word(I, '=>') then
      Exit(True);
  Result := False;
end;

{ for I := 0 to List.Count do .. List[I]; for I := 0 to List.Count - 1 do .. List.Delete(I); for X in List do .. List.Remove(X) }
procedure TInspector.CheckFor(AFor, ADo, ALast: Integer);
begin
  var Variable := if Word(AFor + 1, 'var') then AFor + 2 else AFor + 1;
  var Name := At(Variable).Text;
  if At(Variable).Kind <> tkIdentifier then
    Exit;

  if Word(Variable + 1, 'in') then
  begin
    var First := Variable + 2;
    if (NameEnd(First, ADo - 1) <> ADo) or (At(First).Kind <> tkIdentifier) then
      Exit;
    for var I := ADo + 1 to ALast do
    begin
      if not IsVariable(I) or not SameTokens(First, ADo - 1, I, I + ADo - 1 - First) then
        Continue;
      var After := I + ADo - First;
      if Word(After, ':=') then
        Exit;
      if not Word(After, '.') or (NameEnd(I, ALast) <> After + 2) then
        Continue;
      if '|add|addrange|insert|delete|remove|removeat|extract|clear|deleterange|'.Contains('|' + At(After + 1).Lower + '|') and
        not LeavesAfter(After, ALast) and not IsDeferred(ADo, I) then
      begin
        Add(After + 1, 'loopChange', Format('%s changes %s while the loop of line %d goes through it: go through %1:s.ToArray, ' +
          'or downwards by index', [At(After + 1).Text, At(ADo - 1).Text, At(AFor).Line]));
        Exit;
      end;
    end;
    Exit;
  end;

  if not Word(Variable + 1, ':=') then
    Exit;
  var ToAt := WordAhead(Variable + 2, ADo - 1, 'to');
  if ToAt < 0 then
    Exit;
  { what the end is taken from: List of List.Count, Values of Length(Values); one less is right }
  var EndLast := ADo - 1;
  var IsLess := Word(EndLast - 1, '-') and (At(EndLast).Text = '1');
  if IsLess then
    Dec(EndLast, 2);
  var First := ToAt + 1;
  var Last := EndLast - 2;
  var IsLength := Word(First, 'length') and Word(First + 1, '(') and Word(EndLast, ')');
  if IsLength then
  begin
    Inc(First, 2);
    Last := EndLast - 1;
    if (Last < First) or (NameEnd(First, Last) <> Last + 1) then
      Exit;
  end
  else if (Last < First) or not Word(EndLast, 'count') or (NameEnd(First, EndLast) <> EndLast + 1) then
    Exit;
  var FromZero := (ToAt = Variable + 3) and (At(Variable + 2).Text = '0');
  var IsText := IsLength and (First = Last) and
    '|string|unicodestring|ansistring|widestring|'.Contains('|' + LocalType(At(First).Text) + '|') and
    not UpperCase(FText).Contains('ZEROBASEDSTRINGS');

  { the variable compared, or the index changed: the loop looks after its end itself }
  var IsCompared := False;
  for var I := ADo + 1 to ALast do
    if Word(I, Name) and not Word(I - 1, '.') then
      for var Sign in ['<', '>', '=', '<>', '<=', '>='] do
        IsCompared := IsCompared or Word(I + 1, Sign) or Word(I - 1, Sign);

  for var I := ADo + 1 to ALast do
  begin
    if not IsVariable(I) or not SameTokens(First, Last, I, I + Last - First) then
      Continue;
    var After := I + Last - First + 1;
    { List.Items[I], List.Strings[I] }
    var Bracket := if Word(After, '.') and (Word(After + 1, 'items') or Word(After + 1, 'strings') or Word(After + 1, 'objects')) then
      After + 2 else After;
    if FromZero and (not IsLess or IsText) and not IsCompared and Word(Bracket, '[') and Word(Bracket + 1, Name) and Word(Bracket + 2, ']') then
    begin
      if IsText then
        Add(I, 'loopEnd', Format('%s[%s] with %1:s from 0: the first character of a string is 1', [At(Last).Text, Name]))
      else
        Add(I, 'loopEnd', Format('%s[%s] reads past the end when %1:s is %2:s: the last is one less', [At(Last).Text, Name,
          if IsLength then 'Length(' + At(Last).Text + ')' else At(Last).Text + '.Count']));
      Exit;
    end;
    if not IsLength and Word(After, '.') and Word(After + 1, 'delete') and Word(After + 2, '(') and Word(After + 3, Name) and
      Word(After + 4, ')') and not LeavesAfter(After, ALast) and not IsDeferred(ADo, I) then
    begin
      Add(After + 1, 'loopChange', Format('Delete in a loop upwards passes over the next item and reads past the end: ' +
        'for %s := %s.Count - 1 downto 0', [Name, At(Last).Text]));
      Exit;
    end;
  end;
end;

{ try X := T.Create; .. finally X.Free; end - X a local variable nothing set before: Create (or what is before it) raises,
  and Free is called on whatever the variable holds }
procedure TInspector.CheckCreateInTry(ATry, AFinally, AEnd: Integer);
begin
  if FRoutine < 0 then
    Exit;
  for var I := AFinally + 1 to AEnd - 1 do
  begin
    var Freed := -1;
    if IsVariable(I) and Word(I + 1, '.') and Word(I + 2, 'free') then
      Freed := I
    else if Word(I, 'freeandnil') and Word(I + 1, '(') and Word(I + 3, ')') then
      Freed := I + 2;
    if Freed < 0 then
      Continue;
    var Name := At(Freed).Text;
    var Place := LocalAt(Name);
    if (Place < FHeader) or (Place > ATry) then
      Continue;
    { set where it is declared }
    var After := Place;
    while not Word(After, ';') and not Word(After, '=') and not Word(After, ':=') and (After < ATry) do
      Inc(After);
    if not Word(After, ';') then
      Continue;
    var IsTouched := False;
    for var Scan := After to ATry do
      IsTouched := IsTouched or (Word(Scan, Name) and not Word(Scan - 1, '.'));
    if IsTouched then
      Continue;
    for var Scan := ATry + 1 to AFinally - 1 do
      if Word(Scan, Name) and not Word(Scan - 1, '.') then
      begin
        if Word(Scan + 1, ':=') then
          Add(Scan, 'createInTry', Format('%s is set in the try whose finally frees it: when something raises before, it holds ' +
            'anything and Free fails (create it before the try, or set it to nil there)', [Name]));
        Break;
      end;
  end;
end;

{ X := T.Create; and X only used through its members after that, in this routine: nobody frees it }
procedure TInspector.CheckNotFreed(AFirst, ALast: Integer);
const
  { what frees it, or gives it an owner }
  { a record has a Create too (TRttiContext, THashMD5): the usual classes, and those the file declares }
  Classes = '|tstringlist|tlist|tobjectlist|tdictionary|tobjectdictionary|tqueue|tobjectqueue|tstack|tobjectstack|tthreadlist|' +
    'tmemorystream|tbytesstream|tstringstream|tstringbuilder|tbitmap|tpicture|tcriticalsection|';
  Handled = '|free|destroy|disposeof|release|parent|freeonterminate|show|showmodal|start|resume|close|action|_addref|';
begin
  for var I := AFirst to ALast do
  begin
    if not IsVariable(I) or not (Word(I + 1, ':=') or Word(I + 1, ':') and Word(I - 1, 'var')) then
      Continue;
    { where its type is declared, and its value }
    var Declared := LocalAt(At(I).Text);
    while (Declared >= 0) and (Declared < ALast) and not Word(Declared, ':') and not Word(Declared, ':=') do
      Inc(Declared);
    var Index := I + 1;
    while (Index < ALast) and not Word(Index, ':=') and not Word(Index, ';') and not Word(Index, 'in') do
      Inc(Index);
    if not Word(Index, ':=') then
      Continue;
    Inc(Index);
    { TName.Create, TName<..>.Create, with nothing or nil: no owner; [1, 2] for a TList<Integer> creates one too }
    var IsCollection := Word(Index, '[') and (Declared >= 0) and Word(Declared, ':');
    var TypeName := At(if IsCollection then Declared + 1 else Index).Text;
    if (Length(TypeName) < 2) or (TypeName[1] <> 'T') or not CharInSet(TypeName[2], ['A'..'Z']) then
      Continue;
    if not Classes.Contains('|' + LowerCase(TypeName) + '|') then
    begin
      var IsClass := False;
      for var Scan := 0 to High(FTokens) - 2 do
        if Word(Scan, TypeName) and Word(Scan + 1, '=') and Word(Scan + 2, 'class') then
          IsClass := True;
      if not IsClass then
        Continue;
    end;
    if IsCollection then
      Index := CloseBracket(FTokens, Index) + 1
    else
    begin
      Inc(Index);
      if Word(Index, '<') then
      begin
        while (Index < ALast) and not Word(Index, ';') and not Word(Index, '.') do
          Inc(Index);
      end;
      if not Word(Index, '.') or not Word(Index + 1, 'create') then
        Continue;
      Inc(Index, 2);
      if Word(Index, '(') then
        Index := if Word(Index + 1, ')') then Index + 2 else if Word(Index + 1, 'nil') and Word(Index + 2, ')') then Index + 3 else -1;
      if (Index > 0) and Word(Index, 'with') and IsWithBracket(FTokens, Index + 1) then
        Index := CloseBracket(FTokens, Index + 1) + 1;
    end;
    if (Index < 0) or not Word(Index, ';') then
      Continue;
    var Name := At(I).Text;
    var Place := LocalAt(Name);
    if Place < FHeader then
      Continue;
    { an interface frees it }
    if Place <> I then
    begin
      var Colon := Place;
      while not Word(Colon, ':') and not Word(Colon, ';') do
        Inc(Colon);
      if not At(Colon + 1).Text.StartsWith('T') then
        Continue;
    end
    else if Word(I + 1, ':') and not At(I + 2).Text.StartsWith('T') then
      Continue;
    var IsKept := True;
    for var Scan := FRoutine to FLast do
      if Word(Scan, Name) and not Word(Scan - 1, '.') and (Scan <> Place) and (Scan <> I) then
        if not Word(Scan + 1, '.') or Handled.Contains('|' + At(Scan + 2).Lower + '|') then
          IsKept := False;
    if IsKept then
      Add(I, 'notFreed', Format('%s is created here and never freed: try .. finally %0:s.Free', [Name]));
  end;
end;

{ a text of literals alone ('..' + '..' + sLineBreak), from AIndex on; AIndex: the token after it }
function TInspector.SqlLiteral(var AIndex: Integer; out ASql: string): Boolean;
begin
  ASql := '';
  while True do
  begin
    var Token := At(AIndex);
    if Token.IsWord('sLineBreak') then
      ASql := ASql + ' '
    else if (Token.Kind <> tkString) or not Token.Text.StartsWith('''') then
      Exit(False)
    else if Token.Text.StartsWith('''''''') and Token.Text.Contains(#10) then
      ASql := ASql + Copy(Token.Text, 4, Length(Token.Text) - 6)
    else
      ASql := ASql + Copy(Token.Text, 2, Length(Token.Text) - 2).Replace('''''', '''');
    Inc(AIndex);
    if not Word(AIndex, '+') then
      Exit(True);
    Inc(AIndex);
  end;
end;

{ an SQL text without its comments; what is in quotes a ? for each character }
function PlainSql(const ASql: string): string;
begin
  Result := ASql;
  var I := 1;
  while I <= Length(Result) do
  begin
    var Ending := '';
    var Next := if I < Length(Result) then Result[I + 1] else #0;
    case Result[I] of
      '''': Ending := '''';
      '-': if Next = '-' then Ending := #10;
      '/': if Next = '*' then Ending := '*/';
    end;
    if Ending <> '' then
    begin
      var Blank: Char := if Ending = '''' then '?' else ' ';
      var Stop := Pos(Ending, Result, I + (if Ending = '*/' then 2 else 1));
      if Stop = 0 then
        Stop := Length(Result)
      else
        Stop := Stop + Length(Ending) - 1;
      for var Place := I to Stop do
        Result[Place] := Blank;
      I := Stop;
    end;
    Inc(I);
  end;
end;

{ the parameters :Name of a plain SQL text, |a|b| in lower case }
function SqlParameters(const ASql: string): string;
begin
  Result := '|';
  var I := 1;
  while I < Length(ASql) do
  begin
    if ASql[I] <> ':' then
    begin
      Inc(I);
      Continue;
    end;
    { ::type, := }
    if ASql[I + 1] = ':' then
    begin
      Inc(I, 2);
      Continue;
    end;
    var Start := I + 1;
    Inc(I);
    if ASql[I] = '"' then
      Exit('');
    while (I <= Length(ASql)) and (CharInSet(ASql[I], ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (ASql[I] > #127)) do
      Inc(I);
    if I > Start then
      Result := Result + LowerCase(Copy(ASql, Start, I - Start)) + '|';
  end;
end;

{ the columns of a plain "select A, B.C, Expression as D from", |a|c|d| in lower case; '' when one has no plain name }
function SqlColumns(const ASql: string): string;
begin
  Result := '';
  var Text := Trim(ASql.Replace(#13, ' ').Replace(#10, ' ').Replace(#9, ' '));
  if not Text.StartsWith('select ', True) then
    Exit;
  var Columns := '|';
  var Depth := 0;
  var Item := '';
  for var I := 8 to Length(Text) do
  begin
    var IsEnd := (Depth = 0) and (Text[I] = ' ') and SameText(Copy(Text, I, 6), ' from ');
    if IsEnd or ((Depth = 0) and (Text[I] = ',')) then
    begin
      Item := Trim(Item);
      var Start := Length(Item);
      while (Start > 0) and (CharInSet(Item[Start], ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (Item[Start] > #127)) do
        Dec(Start);
      var Name := LowerCase(Copy(Item, Start + 1, MaxInt));
      { a star, a call, T-SQL's Name = Expression, a number: the name is the server's matter }
      if (Name = '') or CharInSet(Name[1], ['0'..'9']) or (Name = 'end') or (Name = 'null') or Item.Contains('=') or
        ((Start > 0) and not CharInSet(Item[Start], [' ', '.', ')'])) then
        Exit;
      Columns := Columns + Name + '|';
      if IsEnd then
        Exit(Columns);
      Item := '';
      Continue;
    end;
    if Text[I] = '(' then
      Inc(Depth)
    else if Text[I] = ')' then
      Dec(Depth);
    Item := Item + Text[I];
  end;
end;

{ Query.SQL.Text := '..'; and after it, in the same block, Query.ParamByName('..'), Query.FieldByName('..') of a name the
  text does not have }
procedure TInspector.CheckSql(AFirst, ALast: Integer);
begin
  for var I := AFirst to ALast do
  begin
    if not IsVariable(I) or not (Word(I - 1, ';') or Word(I - 1, 'begin') or Word(I - 1, 'try') or (I = AFirst)) then
      Continue;
    var Colon := NameEnd(I, ALast);
    if not Word(Colon, ':=') or (Colon - I < 5) or not Word(Colon - 1, 'text') or not Word(Colon - 3, 'sql') then
      Continue;
    var Query := Colon - 5;    { the last token of the query's name }
    var Index := Colon + 1;
    var Sql: string;
    if not SqlLiteral(Index, Sql) or not (Word(Index, ';') or Word(Index, 'end')) then
      Continue;

    { the uses first, then the names: SQL.Add may add to the text between }
    var Uses_: TArray<Integer> := nil;
    var Depth := 0;
    while Index <= ALast do
    begin
      if OpensBlock(Index) then
        Inc(Depth)
      else if Word(Index, 'end') then
        Dec(Depth);
      if (Depth < 0) or ((Depth = 0) and (Word(Index, 'except') or Word(Index, 'finally') or Word(Index, 'until'))) then
        Break;
      if not IsVariable(Index) or not SameTokens(I, Query, Index, Index + Query - I) then
      begin
        Inc(Index);
        Continue;
      end;
      Index := Index + Query - I + 1;
      { handed to another routine, or another query }
      if not Word(Index, '.') then
        Break;
      if Word(Index + 1, 'paramcheck') then
      begin
        Uses_ := nil;
        Break;
      end;
      if Word(Index + 1, 'sql') then
      begin
        var Added: string;
        Index := Index + 5;
        if not Word(Index - 2, 'add') or not Word(Index - 1, '(') or not SqlLiteral(Index, Added) or not Word(Index, ')') then
          Break;
        Sql := Sql + ' ' + Added;
        Continue;
      end;
      var Call := if Word(Index + 1, 'params') and Word(Index + 2, '.') then Index + 3 else Index + 1;
      if (Word(Call, 'parambyname') or (Word(Call, 'fieldbyname') and (Query = I) and (LocalAt(At(I).Text) >= FHeader) and (FRoutine >= 0))) and
        Word(Call + 1, '(') and (At(Call + 2).Kind = tkString) and Word(Call + 3, ')') then
        Uses_ := Uses_ + [Call];
      Index := Call;
    end;

    { a mapper's or a macro's text is not the one sent }
    if (Uses_ = nil) or Sql.Contains('#{') or Sql.Contains('${') or Sql.Contains('&') or Sql.Contains('%') and Sql.Contains('%s') then
      Continue;
    var Plain := PlainSql(Sql);
    var Parameters := SqlParameters(Plain);
    var Columns := SqlColumns(Plain);
    for var Call in Uses_ do
    begin
      var Name := At(Call + 2).Text.Trim(['''']);
      var IsParameter := Word(Call, 'parambyname');
      var Names := if IsParameter then Parameters else Columns;
      if (Names <> '') and not Names.Contains('|' + LowerCase(Name) + '|') then
        Add(Call + 2, 'sqlName', Format('the SQL of line %d has no %s %s: %s raises when it runs', [At(I).Line,
          if IsParameter then 'parameter' else 'column', if IsParameter then ':' + Name else Name, At(Call).Text]));
    end;
  end;
end;

{ property Name: T read GetName write SetName, and GetName reads Name }
procedure TInspector.CheckOwnProperties;
begin
  { the methods' headings, function TClass.Name: looked through for each property }
  var Headings: TArray<Integer> := nil;
  for var I := 1 to High(FTokens) - 2 do
    if (FTokens[I].Kind = tkIdentifier) and (FTokens[I + 1].Text = '.') and (Word(I - 1, 'function') or Word(I - 1, 'procedure')) then
      Headings := Headings + [I];
  if Headings = nil then
    Exit;
  for var I := 0 to High(FTokens) do
  begin
    if not Word(I + 1, '=') or not Word(I + 2, 'class') or not IsTypeStart(I + 2) then
      Continue;
    var Last := SkipType(I + 2) - 1;
    var Index := I + 3;
    while Index < Last do
    begin
      if IsTypeStart(Index) and Word(Index - 1, '=') then
      begin
        Index := SkipType(Index);
        Continue;
      end;
      if Word(Index, 'property') and Word(Index + 2, ':') then
      begin
        var Name := At(Index + 1).Text;
        Inc(Index, 3);
        while (Index < Last) and not Word(Index, ';') do
        begin
          if (Word(Index, 'read') or Word(Index, 'write')) and not Word(Index + 2, '.') then
            CheckAccessor(Headings, At(I).Text, At(Index + 1).Text, Name, Word(Index, 'write'));
          Inc(Index);
        end;
      end;
      Inc(Index);
    end;
  end;
end;

procedure TInspector.CheckAccessor(const AHeadings: TArray<Integer>; const AClass, AMethod, AProperty: string; ASets: Boolean);
begin
  for var I in AHeadings do
  begin
    if not Word(I, AClass) or not Word(I + 2, AMethod) then
      Continue;
    { its own name for something else: a parameter, a variable, a nested routine's }
    var First := I + 3;
    while (First < Length(FTokens)) and not Word(First, 'begin') do
    begin
      if Word(First, AProperty) or Word(First, 'function') or Word(First, 'procedure') or Word(First, 'asm') then
        Exit;
      Inc(First);
    end;
    for var Scan := First + 1 to MatchingEnd(First) - 1 do
    begin
      if not Word(Scan, AProperty) then
        Continue;
      if Word(Scan - 1, 'var') then
        Exit;
      if Word(Scan - 1, 'inherited') or (Word(Scan - 1, '.') and not (Word(Scan - 2, 'self') and not Word(Scan - 3, '.'))) or
        Word(Scan + 1, ':') or (Word(Scan + 1, ':=') <> ASets) or IsDeferred(First, Scan) then
        Continue;
      Add(Scan, 'ownProperty', Format('%s %s the property it is the %s of: it calls itself until the stack is full', [AMethod,
        if ASets then 'sets' else 'reads', if ASets then 'setter' else 'getter']));
      Exit;
    end;
    Exit;
  end;
end;

{ "// lumi:ignore LUMI4012, with why": the findings of its line, or of the next line with code when it is alone }
procedure TInspector.Ignore;
begin
  if Pos(IgnoreMark, FText) = 0 then
    Exit;
  var Lines := FText.Replace(#13, '').Split([#10]);
  var Tokens := Tokenize(FText);
  var Kept := FFound;
  for var I := 0 to High(Lines) do
  begin
    var Line := Lines[I];
    var Mark := Pos(IgnoreMark, Line);
    var Comment := if Mark > 0 then Pos('//', Line) else 0;
    if (Comment = 0) or (Comment > Mark) or (Trim(Copy(Line, Comment + 2, Mark - Comment - 2)) <> '') then
      Continue;
    { in a string (Tokenize gives no comments): not a comment }
    var Inside := False;
    var FirstOnLine := False;
    var LastColumn := 0;
    var Next := MaxInt;
    for var Token in Tokens do
    begin
      var LastLine := Token.Line;
      if Token.Kind = tkString then
        for var Ch in Token.Text do
          if Ch = #10 then
            Inc(LastLine);
      if (Token.Line = I + 1) and (Token.Column <= Mark) then
      begin
        FirstOnLine := True;
        LastColumn := Token.Column + Length(Token.Text) - 1;
        if Token.Column + Length(Token.Text) > Mark then
          Inside := True;
      end;
      if (Token.Line < I + 1) and (LastLine >= I + 1) then
        Inside := True;
      if (Token.Line > I + 1) and (Token.Line < Next) and (Token.Kind <> tkEnd) then
        Next := Token.Line;
    end;
    { nor in the text of another comment }
    if Inside or (Trim(Copy(Line, LastColumn + 1, Comment - LastColumn - 1)) <> '') then
      Continue;
    var Target := if FirstOnLine then I + 1 else Next;
    { the names, up to the first word that is none; the glossary's (LUMI4100) are not found here }
    var Names := '|';
    var IsForTerms := False;
    for var Item in Copy(Line, Mark + Length(IgnoreMark), MaxInt).Split([' ', ',', #9]) do
    begin
      if Item = '' then
        Continue;
      if UpperCase(Item).StartsWith('LUMI41') then
      begin
        IsForTerms := True;
        Continue;
      end;
      var Kind := InspectionKindOf(Item);
      if Kind = '' then
        Break;
      Names := Names + Kind + '|';
    end;
    if IsForTerms and (Names = '|') then
      Continue;
    var Ignored := False;
    var Rest: TArray<TInspection> := nil;
    for var Found in Kept do
      if (Found.Line = Target) and Names.Contains('|' + Found.Kind + '|') then
        Ignored := True
      else
        Rest := Rest + [Found];
    Kept := Rest;
    if Ignored then
      Continue;
    { code another build sees (IFDEF): nothing is known of it }
    var Active := False;
    for var Token in FTokens do
      if Token.Line = Target then
        Active := True;
    if not Active then
      Continue;
    var Item: TInspection;
    Item.Line := I + 1;
    Item.Column := Comment;
    Item.Kind := 'ignore';
    Item.Message := if Names = '|' then 'lumi:ignore without a code (lumi:ignore LUMI4012 why)' else 'lumi:ignore: nothing to ignore here';
    Kept := Kept + [Item];
  end;
  FFound := Kept;
end;

{ tests (LumiTests) that never run: a class of them the unit does not register, a test method the runner does not see.
  One registered in another unit is left out with "lumi:ignore" }
procedure TInspector.CheckTests;
begin
  { the classes the unit registers: every name in the parentheses }
  var Registered := '|';
  for var I := 0 to High(FTokens) do
    if (Word(I, 'registertest') or Word(I, 'registertests')) and Word(I + 1, '(') then
    begin
      var Scan := I + 2;
      var Parens := 1;
      while (Scan < Length(FTokens)) and (Parens > 0) do
      begin
        if Word(Scan, '(') then
          Inc(Parens)
        else if Word(Scan, ')') then
          Dec(Parens)
        else if At(Scan).Kind = tkIdentifier then
          Registered := Registered + At(Scan).Lower + '|';
        Inc(Scan);
      end;
    end;

  { a class others descend from: its tests run as theirs }
  for var I := 0 to High(FTokens) do
    if Word(I, '=') and Word(I + 1, 'class') and Word(I + 2, '(') then
      Registered := Registered + At(I + 3).Lower + '|';

  for var I := 0 to High(FTokens) do
    if (At(I).Kind = tkIdentifier) and Word(I + 1, '=') and Word(I + 2, 'class') and IsTypeStart(I + 2) then
    begin
      { its attributes: [Tests], [Tests, Ignore('...')] }
      var HasTests := False;
      var Before := I - 1;
      while Word(Before, ']') do
      begin
        while (Before >= 0) and not Word(Before, '[') do
        begin
          if (Word(Before, 'tests') or Word(Before, 'testsattribute')) and (Word(Before - 1, '[') or Word(Before - 1, ',')) then
            HasTests := True;
          Dec(Before);
        end;
        Dec(Before);
      end;
      CheckTestClass(I, I + 2, HasTests, Registered);
    end;
end;

{ a row [TestData(...)] that does not fit its method: how many values, and a value that is plainly of another type }
procedure TInspector.CheckTestRow(AMark, AMethod: Integer);
const
  Numbers = '|integer|cardinal|int64|uint64|nativeint|nativeuint|byte|shortint|word|smallint|double|single|extended|currency|';
begin
  if not Word(AMark + 1, '(') then
    Exit;
  { the values: the token of one that is a token alone, -1 of another }
  var Values: TArray<Integer> := nil;
  var Depth := 0;
  var First := AMark + 2;
  var Index := AMark + 1;
  while Index < Length(FTokens) do
  begin
    if Word(Index, '(') or Word(Index, '[') then
      Inc(Depth)
    else if Word(Index, ')') or Word(Index, ']') then
      Dec(Depth);
    if (Depth = 0) or ((Depth = 1) and Word(Index, ',')) then
    begin
      if Index > First then
        Values := Values + [if Index = First + 1 then First else -1];
      First := Index + 1;
    end;
    if Depth = 0 then
      Break;
    Inc(Index);
  end;

  { the parameters' types }
  var Types: TArray<string> := nil;
  Index := AMethod + 1;
  if Word(Index, '(') then
  begin
    var Names := 0;
    Depth := 0;
    while Index < Length(FTokens) do
    begin
      if Word(Index, '(') or Word(Index, '[') then
        Inc(Depth)
      else if Word(Index, ')') or Word(Index, ']') then
        Dec(Depth);
      if Depth = 0 then
        Break;
      if Depth = 1 then
        if Word(Index, ',') then
          Inc(Names)
        else if Word(Index, ':') then
        begin
          for var I := 0 to Names do
            Types := Types + [At(Index + 1).Lower];
          Names := 0;
        end;
      Inc(Index);
    end;
  end;

  { one text for several parameters is the whole row }
  if (Length(Values) = 1) and (Length(Types) > 1) and (Values[0] >= 0) and (At(Values[0]).Kind = tkString) then
    Exit;
  if Length(Values) <> Length(Types) then
  begin
    Add(AMark, 'testData', Format('the row has %d values, %s takes %d', [Length(Values), At(AMethod).Text, Length(Types)]));
    Exit;
  end;
  for var I := 0 to High(Values) do
  begin
    if Values[I] < 0 then
      Continue;
    var Value := At(Values[I]);
    if (Value.Kind = tkNumber) and ((Types[I] = 'string') or (Types[I] = 'boolean')) then
      Add(Values[I], 'testData', Format('%s is not a %s', [Value.Text, Types[I]]))
    { a text a number can be read from is one; ToDo is what is not written yet }
    else if (Value.Kind = tkString) and Numbers.Contains('|' + Types[I] + '|') and not SameText(Value.Text, #39'ToDo'#39) then
    begin
      var Number: Double;
      if not TryStrToFloat(Value.Text.Trim([#39]), Number, TFormatSettings.Invariant) then
        Add(Values[I], 'testData', Format('%s is not a number', [Value.Text]));
    end;
  end;
end;

procedure TInspector.CheckTestClass(AName, AClassWord: Integer; AHasTests: Boolean; const ARegistered: string);
const
  { what makes a method a test, and what gives it another part }
  TestMarks = '|test|testattribute|testdata|testdataattribute|testdatafrom|testdatafromattribute|testdatafile|testdatafileattribute|';
  OtherMarks = '|setup|setupattribute|teardown|teardownattribute|setupall|setupallattribute|teardownall|teardownallattribute|';
begin
  var Last := SkipType(AClassWord) - 1;
  var Index := AClassWord + 1;
  if Word(Index, 'abstract') then
    Exit;
  { a TTestCase's tests are its published methods, whatever their names }
  var IsTestCase := False;
  if Word(Index, '(') then
  begin
    IsTestCase := At(Index + 1).Lower.EndsWith('testcase');
    while (Index < Last) and not Word(Index, ')') do
      Inc(Index);
    Inc(Index);
  end;

  { without a section word: published for a class with type information, seen as well }
  var Section := 'published';
  var IsTest := False;
  var HasPart := False;
  var TestCount := 0;
  var Hidden: TArray<Integer> := nil;
  var Unmarked: TArray<Integer> := nil;
  var Rows: TArray<Integer> := nil;
  while Index < Last do
  begin
    var Token := At(Index);
    if IsTypeStart(Index) and Word(Index - 1, '=') then
    begin
      Index := SkipType(Index);
      Continue;
    end;
    if (Token.IsWord('private') or Token.IsWord('protected') or Token.IsWord('public') or Token.IsWord('published')) and
      not Word(Index + 1, ':') and not Word(Index + 1, ',') then
      Section := Token.Lower
    { attributes: where a member begins }
    else if Token.IsWord('[') and '|;|]|)|class|private|protected|public|published|'.Contains('|' + At(Index - 1).Lower + '|') then
    begin
      var Depth := 0;
      while Index < Last do
      begin
        if Word(Index, '[') or Word(Index, '(') then
          Inc(Depth)
        else if Word(Index, ']') or Word(Index, ')') then
          Dec(Depth);
        if (Depth = 1) and (Word(Index - 1, '[') or Word(Index - 1, ',')) and (At(Index).Kind = tkIdentifier) then
        begin
          IsTest := IsTest or TestMarks.Contains('|' + At(Index).Lower + '|');
          if Word(Index, 'testdata') or Word(Index, 'testdataattribute') then
            Rows := Rows + [Index];
          HasPart := HasPart or OtherMarks.Contains('|' + At(Index).Lower + '|');
        end;
        if Depth = 0 then
          Break;
        Inc(Index);
      end;
    end
    else if Token.IsWord('procedure') or Token.IsWord('function') or Token.IsWord('constructor') or Token.IsWord('destructor') then
    begin
      { a field or a parameter of a method type is no method }
      if not Word(Index - 1, ':') and not Word(Index - 1, '=') and not Word(Index - 1, 'to') then
      begin
        var Name := Index + 1;
        for var Row in Rows do
          CheckTestRow(Row, Name);
        if IsTest then
        begin
          Inc(TestCount);
          if (Section = 'private') or (Section = 'protected') or (IsTestCase and (Section <> 'published')) then
            Hidden := Hidden + [Name];
        end
        else if At(Name).Lower.StartsWith('test') and Token.IsWord('procedure') and not HasPart and not Word(Index - 1, 'class') then
          if IsTestCase then
          begin
            if Section = 'published' then
              Inc(TestCount);
          end
          else if (Section = 'public') or (Section = 'published') then
            Unmarked := Unmarked + [Name];
        IsTest := False;
        HasPart := False;
        Rows := nil;
      end;
      Index := HeaderEnd(Index);
      Continue;
    end
    else if Token.IsWord(';') then
    begin
      IsTest := False;
      HasPart := False;
    end;
    Inc(Index);
  end;

  if not AHasTests and (TestCount = 0) then
    Exit;
  if not ARegistered.Contains('|' + At(AName).Lower + '|') then
    Add(AName, 'testNotRun', Format('the tests of %s do not run: RegisterTests([%0:s]) is missing', [At(AName).Text]));
  for var Name in Hidden do
    Add(Name, 'testNotRun', Format('the test %s does not run: it is not %s', [At(Name).Text,
      if IsTestCase then 'published' else 'public']));
  for var Name in Unmarked do
    Add(Name, 'testNotRun', Format('%s has no [Test]: it does not run', [At(Name).Text]));
end;

procedure TInspector.Run;
begin
  { a unit's implementation (its interface has headings alone); a program or library all of it }
  var Index := 0;
  var InImplementation := not Word(0, 'unit');
  while Index < Length(FTokens) do
  begin
    var Token := At(Index);
    if Token.IsWord('implementation') then
      InImplementation := True
    else if IsTypeStart(Index) and (Word(Index - 1, '=') or Word(Index - 1, 'packed')) then
    begin
      Index := SkipType(Index);
      Continue;
    end
    else if InImplementation and (Token.IsWord('procedure') or Token.IsWord('function') or Token.IsWord('constructor') or
      Token.IsWord('destructor')) and not Word(Index - 1, '=') and not Word(Index - 1, ':') and not Word(Index - 1, 'to') then
    begin
      Index := Routine(Index);
      Continue;
    end
    else if Token.IsWord('begin') then
    begin
      { the main block }
      var Last := MatchingEnd(Index);
      Body(Index + 1, Last - 1);
      Index := Last + 1;
      Continue;
    end
    else if Token.IsWord('initialization') or Token.IsWord('finalization') then
    begin
      { up to the next section or the unit's end. }
      var Last := Index + 1;
      while (Last < Length(FTokens)) and not Word(Last, 'finalization') and not (Word(Last, 'end') and Word(Last + 1, '.')) do
        Inc(Last);
      Body(Index + 1, Last - 1);
      Index := Last;
      Continue;
    end;
    Inc(Index);
  end;
end;

function CodeInspections(const AText: string): TArray<TInspection>;
begin
  var Inspector := TInspector.Create(AText);
  try
    Inspector.Run;
    Inspector.CheckJosa;
    Inspector.CheckTests;
    Inspector.CheckOwnProperties;
    Inspector.Ignore;
    Result := Inspector.Found;
  finally
    Inspector.Free;
  end;
end;

function InspectionKinds: TArray<TInspectionKind>;
begin
  SetLength(Result, Length(KindNames));
  for var I := 0 to High(KindNames) do
  begin
    Result[I].Kind := KindNames[I];
    Result[I].Code := 'LUMI' + IntToStr(FirstCode + I);
    Result[I].Style := StyleKinds.Contains('|' + KindNames[I] + '|');
  end;
end;

function InspectionKindOf(const AName: string): string;
begin
  Result := '';
  for var Known in InspectionKinds do
    if SameText(AName, Known.Kind) or SameText(AName, Known.Code) then
      Exit(Known.Kind);
end;

function InspectionCode(const AKind: string): string;
begin
  Result := '';
  for var Known in InspectionKinds do
    if SameText(AKind, Known.Kind) then
      Exit(Known.Code);
end;

end.
