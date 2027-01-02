unit Insight.Outline;

{ The code insight's declaration parser: a unit's (program's, library's, package's) outline - its uses,
  types with their members (fields, methods, properties, nested types, with visibility), enumerations,
  routines (the global ones and the methods' bodies), variables, constants, resource strings - each with
  its place. Bodies are skipped, not parsed. It never fails: what it does not understand it steps over to
  the next ';' or section word, so a half-typed unit still has an outline.

  TOutlineCache keeps each file's outline until its text changes (the incremental part: an editor asks
  on every change, only a changed file is parsed again). }

interface

uses
  SysUtils, Classes, Math, StrUtils, System.Generics.Collections, Insight.Lexer;

type
  TOutlineKind = (okFile, okUses, okUsedUnit, okTypeSection, okClass, okRecord, okInterface, okEnum, okTypeAlias,
    okRoutineType, okField, okMethod, okProperty, okEnumValue, okRoutine, okVar, okConst, okResourceString);

  TVisibility = (vNone, vPrivate, vStrictPrivate, vProtected, vStrictProtected, vPublic, vPublished);

  TOutlineNode = class
  private
    FChildren: TObjectList<TOutlineNode>;
    function GetChild(AIndex: Integer): TOutlineNode;
    function GetCount: Integer;
  public
    Kind: TOutlineKind;
    Name: string;
    { what follows the name: a type's definition head (class(TBase)), a routine's parameters and result, a
      field's or variable's type, a property's type }
    Detail: string;
    Line, Column: Integer;
    EndLine: Integer;
    Visibility: TVisibility;
    IsClassMember: Boolean;
    { of a routine, in lower case: those of virtual, dynamic, abstract, override, reintroduce, final, overload, static and
      message that it has, a space between }
    Directives: string;
    { units: interface (False) or implementation (True) uses; routines and types: in the implementation }
    InImplementation: Boolean;
    Parent: TOutlineNode;
    constructor Create(AKind: TOutlineKind; const AName: string; ALine, AColumn: Integer);
    destructor Destroy; override;
    function Add(AKind: TOutlineKind; const AName: string; ALine, AColumn: Integer): TOutlineNode;
    { the first child of this kind (okClass also finds records and interfaces when AAnyType) named AName }
    function Find(const AName: string; AKind: TOutlineKind): TOutlineNode;
    property Count: Integer read GetCount;
    property Children[AIndex: Integer]: TOutlineNode read GetChild; default;
  end;

  { the unit's name and kind ('unit', 'program', 'library', 'package') are the root's Name and Detail }
  TOutline = class
  public
    Root: TOutlineNode;
    UnitName: string;
    UnitKind: string;
    { the initialization of a unit does more than set the unit's own variables (it registers something, calls something): a
      program may use the unit for that alone, without one of its names }
    ActsAtStart: Boolean;
    { the operators declared outside a type, as written: "+", "mod" }
    Operators: TArray<string>;
    constructor Create;
    destructor Destroy; override;
    { the type declared in this outline named AName (class, record, interface, enum, alias), or nil }
    function FindType(const AName: string): TOutlineNode;
    { as FindType, and a generic type by its name alone or with other names for its parameters: TList finds TList<T>
      when there is no TList, TPair<K, V> finds TPair<TKey,TValue> }
    function FindDeclared(const AName: string): TOutlineNode;
    { every type in the outline, nested ones too }
    function Types: TArray<TOutlineNode>;
    { the used units, interface then implementation }
    function UsedUnits: TArray<string>;
    { those whose names this one hands on (uses export) }
    function ExportedUnits: TArray<string>;
  end;

{ AText's outline (the caller frees it) }
function ParseOutline(const AText: string): TOutline;

{ the line (from 0) that starts with the word after a unit's last routine: initialization, finalization or the final
  "end."; -1 when there is none. AImplementation: the line of the word implementation, -1 likewise. Words in a string or a
  comment are none }
function BodiesEnd(const AText: string; out AImplementation: Integer): Integer;

{ the "case" at AAt is an expression ("X := case A of 1: B; else C;"): it has no end of its own }
function IsCaseExpression(const ATokens: TArray<TToken>; AAt: Integer): Boolean;

type
  TLocalKind = (lkParameter, lkVar, lkConst, lkInlineVar, lkLambda);

  { a parameter or local of a routine: its name, where it is declared (line and column from 1), its kind and its
    type as written ('' when an inline var takes it from its value, and for a lambda's parameter) }
  TLocalDeclaration = record
    Name: string;
    Line, Column: Integer;
    Kind: TLocalKind;
    TypeText: string;
  end;

{ the parameters and locals of the routine whose text is lines AFirst..ALast of ALines (from 1): its heading's
  parameters, the var and const sections before its begin (a nested routine's too), the inline vars and consts of
  its body, the parameters of its lambdas; in the order they are declared }
function RoutineLocals(const ALines: TArray<string>; AFirst, ALast: Integer): TArray<TLocalDeclaration>;

type
  { the outlines of files, parsed again only when their text changes; owns them }
  TOutlineCache = class
  private
    FEntries: TObjectDictionary<string, TOutline>;
    FHashes: TDictionary<string, Cardinal>;
    { files read from the disk: their time then, and that text's hash }
    FFileTimes: TDictionary<string, TDateTime>;
    FFileHashes: TDictionary<string, Cardinal>;
  public
    constructor Create;
    destructor Destroy; override;
    { AFileName's outline for AText: the kept one when the text is the same }
    function Outline(const AFileName, AText: string): TOutline;
    function Contains(const AFileName: string): Boolean;
    { AText is what the file has on the disk, written at ATime: its outline, found by FileOutline until that changes }
    function KeepFile(const AFileName, AText: string; ATime: TDateTime): TOutline;
    { the kept outline when it is of the file as written at ATime (no need to read it), nil: read it }
    function FileOutline(const AFileName: string; ATime: TDateTime): TOutline;
    procedure Forget(const AFileName: string);
    { how many times a text was parsed (tests: the incremental part) }
    var Parses: Integer;
  end;

{ the name of a generic type without its parameters: TList of TList<T>; any other name as it is }
function GenericBase(const AName: string): string;
{ how many parameters it has: 2 of TPair<K, V>, 0 when it is not generic }
function GenericCount(const AName: string): Integer;

implementation

function IsCaseExpression(const ATokens: TArray<TToken>; AAt: Integer): Boolean;
begin
  Result := (AAt > 0) and ATokens[AAt].IsWord('case') and not ChoiceHasEnd(ATokens, AAt);
end;

{ ---- TOutlineNode ---- }

constructor TOutlineNode.Create(AKind: TOutlineKind; const AName: string; ALine, AColumn: Integer);
begin
  inherited Create;
  Kind := AKind;
  Name := AName;
  Line := ALine;
  Column := AColumn;
  EndLine := ALine;
  FChildren := TObjectList<TOutlineNode>.Create(True);
end;

destructor TOutlineNode.Destroy;
begin
  FChildren.Free;
  inherited Destroy;
end;

function TOutlineNode.Add(AKind: TOutlineKind; const AName: string; ALine, AColumn: Integer): TOutlineNode;
begin
  Result := TOutlineNode.Create(AKind, AName, ALine, AColumn);
  Result.Parent := Self;
  FChildren.Add(Result);
end;

function TOutlineNode.Find(const AName: string; AKind: TOutlineKind): TOutlineNode;
begin
  for var Child in FChildren do
    if (Child.Kind = AKind) and SameText(Child.Name, AName) then
      Exit(Child);
  Result := nil;
end;

function TOutlineNode.GetChild(AIndex: Integer): TOutlineNode;
begin
  Result := FChildren[AIndex];
end;

function TOutlineNode.GetCount: Integer;
begin
  Result := FChildren.Count;
end;

{ ---- TOutline ---- }

constructor TOutline.Create;
begin
  inherited Create;
  Root := TOutlineNode.Create(okFile, '', 1, 1);
end;

destructor TOutline.Destroy;
begin
  Root.Free;
  inherited Destroy;
end;

function IsTypeKind(AKind: TOutlineKind): Boolean;
begin
  Result := AKind in [okClass, okRecord, okInterface, okEnum, okTypeAlias, okRoutineType];
end;

function TOutline.Types: TArray<TOutlineNode>;
var
  Found: TArray<TOutlineNode>;

  procedure Walk(ANode: TOutlineNode);
  begin
    for var Index := 0 to ANode.Count - 1 do
    begin
      var Child := ANode[Index];
      if IsTypeKind(Child.Kind) then
        Found := Found + [Child];
      if Child.Kind in [okTypeSection, okClass, okRecord, okInterface] then
        Walk(Child);
    end;
  end;

begin
  Found := nil;
  Walk(Root);
  Result := Found;
end;

function GenericBase(const AName: string): string;
begin
  var Open := Pos('<', AName);
  Result := if Open = 0 then Trim(AName) else Trim(Copy(AName, 1, Open - 1));
end;

function GenericCount(const AName: string): Integer;
begin
  Result := 0;
  var Depth := 0;
  for var Letter in AName do
    case Letter of
      '<':
        begin
          Inc(Depth);
          if Depth = 1 then
            Inc(Result);
        end;
      '>': Dec(Depth);
      ',', ';': if Depth = 1 then Inc(Result);
    end;
end;

function TOutline.FindType(const AName: string): TOutlineNode;
begin
  for var Node in Types do
    if SameText(Node.Name, AName) then
      Exit(Node);
  Result := nil;
end;

function TOutline.FindDeclared(const AName: string): TOutlineNode;
begin
  Result := FindType(AName.Replace(' ', ''));
  if Assigned(Result) then
    Exit;
  var Count := GenericCount(AName);
  for var Node in Types do
    if Node.Name.Contains('<') and SameText(GenericBase(Node.Name), GenericBase(AName)) and
      ((Count = 0) or (Count = GenericCount(Node.Name))) then
      Exit(Node);
end;

function TOutline.UsedUnits: TArray<string>;
begin
  Result := nil;
  for var Index := 0 to Root.Count - 1 do
    if Root[Index].Kind = okUses then
      for var Used := 0 to Root[Index].Count - 1 do
        Result := Result + [Root[Index][Used].Name];
end;

function TOutline.ExportedUnits: TArray<string>;
begin
  Result := nil;
  for var Index := 0 to Root.Count - 1 do
    if (Root[Index].Kind = okUses) and (Root[Index].Detail = 'export') then
      for var Used := 0 to Root[Index].Count - 1 do
        Result := Result + [Root[Index][Used].Name];
end;

{ ---- the parser ---- }

type
  TOutlineParser = class
  private
    Tokens: TArray<TToken>;
    Position: Integer;
    Outline: TOutline;
    InImplementation: Boolean;
    function Current: TToken;
    function Peek(AAhead: Integer = 1): TToken;
    function AtEnd: Boolean;
    procedure Advance;
    function IsWord(const AWord: string): Boolean;
    function IsAnyWord(const AWords: array of string): Boolean;
    function IsSectionWord: Boolean;
    { the text of the tokens from AFrom to before Position, spaced as words }
    function TextFrom(AFrom: Integer): string;
    { to the ';' at depth 0 (parentheses, brackets, angle brackets of generics), past it }
    procedure SkipToSemicolon(AInBody: Boolean = False);
    { [attributes] }
    procedure SkipAttributes;
    { a dotted name: A.B.C }
    function DottedName: string;
    procedure ParseUses(AParent: TOutlineNode);
    procedure ParseTypeSection(AParent: TOutlineNode);
    function ParseTypeDeclaration(AParent: TOutlineNode): Boolean;
    procedure ParseStructureBody(ANode: TOutlineNode; AIsInterface: Boolean);
    procedure ParseEnum(ANode: TOutlineNode);
    { procedure / function / constructor / destructor / operator after its word: the name, the signature,
      the directives; a body when one follows (AHasBody: in an implementation or a program) }
    function ParseRoutine(AParent: TOutlineNode; AKind: TOutlineKind; AHasBody: Boolean): TOutlineNode;
    procedure ParseDirectives;
    procedure SkipBody;
    procedure ParseVarSection(AParent: TOutlineNode; AKind: TOutlineKind);
    function StartActs: Boolean;
    procedure ParseDeclarations(AParent: TOutlineNode; AHasBodies: Boolean);
  public
    function Parse(const AText: string): TOutline;
  end;

function TOutlineParser.Current: TToken;
begin
  Result := Tokens[Position];
end;

function TOutlineParser.Peek(AAhead: Integer): TToken;
begin
  Result := Tokens[Min(Position + AAhead, High(Tokens))];
end;

function TOutlineParser.AtEnd: Boolean;
begin
  Result := Tokens[Position].Kind = tkEnd;
end;

procedure TOutlineParser.Advance;
begin
  if Position < High(Tokens) then
    Inc(Position);
end;

function TOutlineParser.IsWord(const AWord: string): Boolean;
begin
  Result := Current.IsWord(AWord);
end;

function TOutlineParser.IsAnyWord(const AWords: array of string): Boolean;
begin
  for var Word in AWords do
    if Current.IsWord(Word) then
      Exit(True);
  Result := False;
end;

function TOutlineParser.IsSectionWord: Boolean;
begin
  Result := (Current.Kind = tkIdentifier) and IsAnyWord(['interface', 'implementation', 'initialization', 'finalization',
    'uses', 'type', 'var', 'threadvar', 'const', 'resourcestring', 'label', 'exports', 'procedure', 'function',
    'constructor', 'destructor', 'operator', 'begin', 'asm', 'end']);
end;

function TOutlineParser.TextFrom(AFrom: Integer): string;
begin
  Result := '';
  for var Index := AFrom to Position - 1 do
  begin
    var Token := Tokens[Index];
    if Token.Kind = tkDirective then
      Continue;
    var Glue := (Result = '') or (Token.Kind = tkSymbol) and CharInSet(Token.Text[1], [')', ']', ';', ',', ':', '.', '>', '<', '(', '[', '?']) or
      (Result <> '') and CharInSet(Result[Length(Result)], ['(', '[', '.', '<', '^', '@']);
    { ( and [ after an operator or a keyword's space stay apart: "of (", "= (" }
    if (Token.Kind = tkSymbol) and CharInSet(Token.Text[1], ['(', '[']) and (Result <> '') and
      CharInSet(Result[Length(Result)], ['=', ',', ':', '+', '-', '*', '/']) then
      Glue := False;
    if (Token.Kind = tkSymbol) and (Token.Text = ':') then
      Glue := True;
    Result := Result + (if Glue then '' else ' ') + Token.Text;
  end;
  Result := Result.Replace(':', ': ').Replace(':  ', ': ').Replace(',', ', ').Replace(',  ', ', ').Replace(': =', ':=');
end;

procedure TOutlineParser.SkipToSemicolon(AInBody: Boolean);
begin
  var Depth := 0;
  while not AtEnd do
  begin
    var Token := Current;
    if Token.Kind = tkSymbol then
    begin
      if (Token.Text = '(') or (Token.Text = '[') then
        Inc(Depth)
      else if ((Token.Text = ')') or (Token.Text = ']')) and (Depth > 0) then
        Dec(Depth)
      else if (Token.Text = ';') and (Depth = 0) then
      begin
        Advance;
        Exit;
      end;
    end
    { AInBody: a member of a class or record, whose end comes first when the last one has no semicolon }
    else if AInBody and (Depth = 0) and IsWord('end') then
      Exit
    else if (Depth = 0) and (Token.Kind = tkIdentifier) and IsWord('record') then
    begin
      { an inline record type (var X: record .. end;): its end - a variant's case has none of its own }
      var Nest := 1;
      Advance;
      while not AtEnd and (Nest > 0) do
      begin
        if RecordHasBody(Tokens, Position) or IsUnion(Tokens, Position) then
          Inc(Nest)
        else if IsWord('end') then
          Dec(Nest);
        Advance;
      end;
      Continue;
    end;
    Advance;
  end;
end;

procedure TOutlineParser.SkipAttributes;
begin
  while Current.IsWord('[') do
  begin
    var Depth := 0;
    repeat
      if Current.IsWord('[') then
        Inc(Depth)
      else if Current.IsWord(']') then
        Dec(Depth);
      Advance;
    until AtEnd or (Depth = 0);
  end;
end;

function TOutlineParser.DottedName: string;
begin
  Result := '';
  if Current.Kind <> tkIdentifier then
    Exit;
  Result := Current.Text;
  Advance;
  while Current.IsWord('.') and (Peek.Kind = tkIdentifier) do
  begin
    Advance;
    Result := Result + '.' + Current.Text;
    Advance;
  end;
end;

procedure TOutlineParser.ParseUses(AParent: TOutlineNode);
begin
  var UsesNode := AParent.Add(okUses, 'uses', Current.Line, Current.Column);
  UsesNode.InImplementation := InImplementation;
  Advance;
  { uses export A, B; }
  if IsWord('export') then
  begin
    UsesNode.Detail := 'export';
    Advance;
  end;
  while not AtEnd and not IsWord(';') do
  begin
    if Current.Kind = tkDirective then
    begin
      Advance;
      Continue;
    end;
    if Current.Kind = tkIdentifier then
    begin
      var Line := Current.Line;
      var Column := Current.Column;
      var Name := DottedName;
      var Used := UsesNode.Add(okUsedUnit, Name, Line, Column);
      Used.InImplementation := InImplementation;
      { in 'File.pas' }
      if IsWord('in') then
      begin
        Advance;
        Used.Detail := Current.Text;
        Advance;
      end;
      Continue;
    end;
    Advance;
  end;
  UsesNode.EndLine := Current.Line;
  Advance;
end;

procedure TOutlineParser.ParseEnum(ANode: TOutlineNode);
begin
  { at '(' }
  Advance;
  while not AtEnd and not IsWord(')') do
  begin
    if Current.Kind = tkIdentifier then
    begin
      ANode.Add(okEnumValue, Current.Text, Current.Line, Current.Column);
      Advance;
      { = value }
      while not AtEnd and not IsWord(',') and not IsWord(')') do
        Advance;
    end
    else
      Advance;
  end;
  Advance;
end;

procedure TOutlineParser.ParseDirectives;
begin
  { ; virtual; override; overload; stdcall; external 'x' name 'y'; deprecated 'z'; ... }
  while not AtEnd do
  begin
    if Current.Kind = tkDirective then
    begin
      Advance;
      Continue;
    end;
    if IsAnyWord(['virtual', 'override', 'overload', 'abstract', 'dynamic', 'reintroduce', 'static', 'inline', 'stdcall',
      'cdecl', 'register', 'pascal', 'safecall', 'winapi', 'assembler', 'external', 'forward', 'message', 'deprecated',
      'platform', 'experimental', 'final', 'varargs', 'nostackframe', 'noreturn', 'public', 'export', 'dispid',
      'unimplemented', 'library', 'iocheck', 'interrupt', 'local', 'compilerproc', 'hardfloat', 'mwpascal', 'ms_abi_default',
      'sysv_abi_default', 'vectorcall', 'enumerator']) and
      { a 'public' or 'library' after the routine that is the next section, not a directive: followed by a name }
      not (IsAnyWord(['public', 'library']) and (Peek.Kind = tkIdentifier) and not Peek.IsWord('name')) then
    begin
      SkipToSemicolon;
      Continue;
    end;
    Break;
  end;
end;

procedure TOutlineParser.SkipBody;
begin
  { local declarations (nested routines with their own bodies, types, variables), then the body's
    begin (or asm) .. end; - local things are not in the outline: they go into a node thrown away }
  var Local := TOutlineNode.Create(okFile, '', 0, 0);
  try
    while not AtEnd do
    begin
      if Current.Kind = tkDirective then
        Advance
      else if IsAnyWord(['begin', 'asm']) then
      begin
        var Depth := 0;
        while not AtEnd do
        begin
          if IsAnyWord(['begin', 'asm']) or TryHasEnd(Tokens, Position) or ChoiceHasEnd(Tokens, Position) then
            Inc(Depth)
          else if IsWord('end') then
          begin
            Dec(Depth);
            if Depth <= 0 then
            begin
              Advance;
              if IsWord(';') then
                Advance;
              Exit;
            end;
          end;
          Advance;
        end;
        Exit;
      end
      else if IsWord('class') and (Peek.IsWord('procedure') or Peek.IsWord('function')) then
        Advance
      else if IsAnyWord(['procedure', 'function', 'constructor', 'destructor', 'operator']) then
      begin
        Advance;
        ParseRoutine(Local, okRoutine, True);
      end
      else if IsWord('type') then
      begin
        Advance;
        ParseTypeSection(Local);
      end
      else if IsAnyWord(['var', 'threadvar', 'const', 'resourcestring']) then
      begin
        Advance;
        ParseVarSection(Local, okVar);
      end
      else if IsWord('label') then
        SkipToSemicolon
      else if IsWord('end') and not Peek.IsWord('.') then
      begin
        { a body whose begin (asm) is in an included file }
        Advance;
        if IsWord(';') then
          Advance;
        Exit;
      end
      else if IsAnyWord(['implementation', 'initialization', 'finalization']) or (IsWord('end') and Peek.IsWord('.')) then
        { a routine without a body where one was expected: no further }
        Exit
      else
        Advance;
    end;
  finally
    Local.Free;
  end;
end;

function TOutlineParser.ParseRoutine(AParent: TOutlineNode; AKind: TOutlineKind; AHasBody: Boolean): TOutlineNode;
begin
  { at the name (the word procedure / function ... was passed) }
  var Line := Current.Line;
  var Column := Current.Column;
  var Name := '';
  if Current.Kind = tkIdentifier then
    Name := Current.Text;
  Advance;
  { TClass.Method, TGeneric<T>.Method, A.B.C }
  while True do
  begin
    if IsWord('<') then
    begin
      var Generic := Position;
      var Depth := 0;
      repeat
        if IsWord('<') then Inc(Depth) else if IsWord('>') then Dec(Depth);
        Advance;
      until AtEnd or (Depth = 0);
      Name := Name + TextFrom(Generic).Replace(' ', '');
      Continue;
    end;
    if IsWord('.') and (Peek.Kind = tkIdentifier) then
    begin
      Advance;
      Name := Name + '.' + Current.Text;
      Line := Current.Line;
      Column := Current.Column;
      Advance;
      Continue;
    end;
    Break;
  end;
  Result := AParent.Add(AKind, Name, Line, Column);
  Result.InImplementation := InImplementation;
  { the signature: (params) : Result ; }
  var Signature := Position;
  var Depth := 0;
  while not AtEnd do
  begin
    if IsWord('(') then Inc(Depth)
    else if IsWord(')') then Dec(Depth)
    else if (IsWord(';') or IsWord('=>')) and (Depth <= 0) then
      Break
    else if (Depth <= 0) and IsSectionWord and not IsAnyWord(['const', 'var']) then
      Break
    { an unclosed parenthesis: what can only start the next member or section ends it }
    else if (Depth > 0) and IsAnyWord(['property', 'procedure', 'function', 'constructor', 'destructor', 'end', 'begin',
      'implementation', 'type', 'private', 'protected', 'public', 'published', 'strict']) and not Peek.IsWord(':') then
      Break;
    Advance;
  end;
  Result.Detail := TextFrom(Signature);
  { "function F: T => Value;": the body is there }
  if IsWord('=>') then
  begin
    Position := Min(LambdaEnd(Tokens, Position) + 1, High(Tokens));
    if IsWord(';') then
      Advance;
    Result.EndLine := Tokens[Position - 1].Line;
    Exit;
  end;
  if IsWord(';') then
    Advance;
  var External := False;
  var Start := Position;
  ParseDirectives;
  for var Index := Start to Position - 1 do
    if Tokens[Index].IsWord('external') or Tokens[Index].IsWord('forward') then
      External := True
    else if IndexText(Tokens[Index].Text, ['virtual', 'dynamic', 'abstract', 'override', 'reintroduce', 'final', 'overload',
      'static', 'message']) >= 0 then
      Result.Directives := Trim(Result.Directives + ' ' + Tokens[Index].Lower);
  if AHasBody and not External then
  begin
    { a body: local declarations (nested routines are not in the outline), begin .. end; }
    SkipBody;
  end;
  Result.EndLine := Tokens[Max(0, Position - 1)].Line;
end;

{ a field's or a property's type without the value it starts with: Integer := 0, String = 'x' }
function WithoutInitialValue(const AType: string): string;
begin
  var Equals := Pos('=', AType);
  Result := AType;
  if Equals > 0 then
    Result := Copy(AType, 1, Equals - 1).TrimRight([':', ' ', #9, #13, #10]);
  Result := Trim(Result);
end;

procedure TOutlineParser.ParseStructureBody(ANode: TOutlineNode; AIsInterface: Boolean);
begin
  { members until the end that closes ANode }
  var Visibility := if AIsInterface then vPublic else vPublic;
  var Strict := False;
  { the "union ... end" and "record ... end" without a name that are open: their fields are ANode's }
  var Parts := 0;
  while not AtEnd do
  begin
    if Current.Kind = tkDirective then
    begin
      Advance;
      Continue;
    end;
    SkipAttributes;
    { what cannot be in a class or record: its end is missing (a half-typed unit) - the structure stops here }
    if IsAnyWord(['implementation', 'initialization', 'finalization', 'begin']) then
    begin
      ANode.EndLine := Current.Line;
      Exit;
    end;
    if IsWord('end') and (Parts > 0) then
    begin
      Dec(Parts);
      Advance;
      Continue;
    end;
    if (ANode.Kind = okRecord) and (IsUnion(Tokens, Position) or RecordHasBody(Tokens, Position) and not Peek.IsWord(':') and
      not Tokens[Position - 1].IsWord('=')) then
    begin
      Inc(Parts);
      Advance;
      { union size 4 }
      if IsWord('size') and not Peek.IsWord(':') and not Peek.IsWord(',') then
        while not AtEnd and (Current.Line = Tokens[Position - 1].Line) do
          Advance;
      Continue;
    end;
    if IsWord('end') then
    begin
      ANode.EndLine := Current.Line;
      Advance;
      { end; or end deprecated; }
      ParseDirectives;
      if IsWord(';') then
        Advance;
      Exit;
    end;
    if IsWord('strict') then
    begin
      Strict := True;
      Advance;
      Continue;
    end;
    if IsAnyWord(['private', 'protected', 'public', 'published', 'automated']) and not Peek.IsWord(':') and
      not Peek.IsWord(',') then
    begin
      if IsWord('private') then Visibility := if Strict then vStrictPrivate else vPrivate
      else if IsWord('protected') then Visibility := if Strict then vStrictProtected else vProtected
      else if IsWord('published') then Visibility := vPublished
      else Visibility := vPublic;
      Strict := False;
      Advance;
      Continue;
    end;
    var IsClassMember := False;
    if IsWord('class') and (Peek.Kind = tkIdentifier) then
    begin
      IsClassMember := True;
      Advance;
    end;
    if IsAnyWord(['procedure', 'function', 'constructor', 'destructor', 'operator']) then
    begin
      Advance;
      var Method := ParseRoutine(ANode, okMethod, False);
      Method.Visibility := Visibility;
      Method.IsClassMember := IsClassMember;
      Continue;
    end;
    if IsWord('property') then
    begin
      Advance;
      var Prop := ANode.Add(okProperty, Current.Text, Current.Line, Current.Column);
      Prop.Visibility := Visibility;
      Prop.IsClassMember := IsClassMember;
      Advance;
      var Start := Position;
      SkipToSemicolon(True);
      { the type: after the ':' at depth 0, to read / write / ;  }
      var Head := TextFrom(Start);
      var Colon := Pos(':', Head);
      if (Colon > 0) and not Head.StartsWith('[') or (Colon > Pos(']', Head)) then
      begin
        var TypeText := Trim(Copy(Head, Colon + 1, MaxInt));
        for var Stop in [' read', ' write', ' index', ' default', ' stored', ' implements', ' nodefault', ';'] do
          if Pos(Stop, TypeText) > 0 then
            TypeText := Trim(Copy(TypeText, 1, Pos(Stop, TypeText) - 1));
        Prop.Detail := WithoutInitialValue(TypeText);
      end
      { property Age; the one of the field FAge, when the type has it; with override; the inherited one }
      else if not Head.StartsWith('[') and not IsWord('override') then
        for var I := 0 to ANode.Count - 1 do
          if (ANode[I].Kind = okField) and SameText(ANode[I].Name, 'F' + Prop.Name) then
            Prop.Detail := ANode[I].Detail;
      { default; after an array property }
      if IsWord('default') and Peek.IsWord(';') then
      begin
        Advance;
        Advance;
      end;
      Continue;
    end;
    if IsWord('type') then
    begin
      Advance;
      ParseTypeSection(ANode);
      Continue;
    end;
    if IsAnyWord(['var', 'threadvar']) then
    begin
      Advance;
      Continue;
    end;
    if IsWord('const') then
    begin
      Advance;
      while (Current.Kind = tkIdentifier) and (Peek.IsWord('=') or Peek.IsWord(':')) do
      begin
        var Constant := ANode.Add(okConst, Current.Text, Current.Line, Current.Column);
        Constant.Visibility := Visibility;
        Constant.IsClassMember := True;
        Advance;
        SkipToSemicolon(True);
      end;
      Continue;
    end;
    { a variant part of a record: case Tag: T of ... (to the record's end) }
    if IsWord('case') then
    begin
      Advance;
      while not AtEnd and not IsWord('of') do
        Advance;
      Advance;
      Continue;
    end;
    { fields: A, B: T; (and the parenthesized fields of a variant) }
    if Current.Kind = tkIdentifier then
    begin
      var Names: TArray<TToken> := [Current];
      Advance;
      while IsWord(',') and (Peek.Kind = tkIdentifier) do
      begin
        Advance;
        Names := Names + [Current];
        Advance;
      end;
      if IsWord(':') then
      begin
        Advance;
        var Start := Position;
        SkipToSemicolon(True);
        var TypeText := TextFrom(Start);
        if TypeText.EndsWith(';') then
          TypeText := Copy(TypeText, 1, Length(TypeText) - 1);
        for var Field in Names do
        begin
          var Node := ANode.Add(okField, Field.Text, Field.Line, Field.Column);
          Node.Detail := WithoutInitialValue(TypeText);
          Node.Visibility := Visibility;
          Node.IsClassMember := IsClassMember;
        end;
        Continue;
      end;
      Continue;
    end;
    Advance;
  end;
end;

function TOutlineParser.ParseTypeDeclaration(AParent: TOutlineNode): Boolean;
begin
  { Name[<T>] = definition; }
  Result := False;
  SkipAttributes;
  if (Current.Kind <> tkIdentifier) or IsSectionWord then
    Exit;
  var NameToken := Current;
  var Name := Current.Text;
  Advance;
  if IsWord('<') then
  begin
    var Generic := Position;
    var Depth := 0;
    repeat
      if IsWord('<') then Inc(Depth) else if IsWord('>') then Dec(Depth);
      Advance;
    until AtEnd or (Depth = 0);
    Name := Name + TextFrom(Generic).Replace(' ', '');
  end;
  if not IsWord('=') then
  begin
    SkipToSemicolon;
    Exit(True);
  end;
  Advance;
  if IsWord('type') then
    Advance;
  if IsWord('packed') then
    Advance;
  Result := True;
  var HeadStart := Position;
  { class, record, interface: a body (or a forward declaration / class of) }
  if IsAnyWord(['class', 'record', 'interface', 'dispinterface', 'object']) then
  begin
    var Kind := if IsWord('record') then okRecord else if IsAnyWord(['interface', 'dispinterface']) then okInterface else okClass;
    var IsInterface := Kind = okInterface;
    Advance;
    { class of TX; class; (forward) }
    if IsWord('of') then
    begin
      SkipToSemicolon;
      var Alias := AParent.Add(okTypeAlias, Name, NameToken.Line, NameToken.Column);
      Alias.Detail := TextFrom(HeadStart);
      Exit;
    end;
    if IsWord(';') then
    begin
      Advance;
      Exit;
    end;
    if IsAnyWord(['abstract', 'sealed', 'helper']) then
    begin
      while not AtEnd and not IsWord('(') and not IsWord(';') and (Current.Kind = tkIdentifier) and
        IsAnyWord(['abstract', 'sealed', 'helper', 'for']) do
      begin
        if IsWord('for') then
        begin
          Advance;
          Advance;
        end
        else
          Advance;
      end;
    end;
    if IsWord('(') then
    begin
      var Depth := 0;
      repeat
        if IsWord('(') then Inc(Depth) else if IsWord(')') then Dec(Depth);
        Advance;
      until AtEnd or (Depth = 0);
    end;
    { helper for T after the ancestors }
    if IsWord('for') then
    begin
      Advance;
      Advance;
    end;
    var Node := AParent.Add(Kind, Name, NameToken.Line, NameToken.Column);
    Node.Detail := TextFrom(HeadStart);
    // interface ['GUID']
    SkipAttributes;
    { class(TBase); - no body }
    if IsWord(';') then
    begin
      Advance;
      Exit;
    end;
    ParseStructureBody(Node, IsInterface);
    Exit;
  end;
  { (A, B, C) }
  if IsWord('(') then
  begin
    var Node := AParent.Add(okEnum, Name, NameToken.Line, NameToken.Column);
    ParseEnum(Node);
    SkipToSemicolon;
    Node.EndLine := Tokens[Position - 1].Line;
    Exit;
  end;
  { procedure / function / reference to: a routine type }
  if IsAnyWord(['procedure', 'function', 'reference']) then
  begin
    SkipToSemicolon;
    ParseDirectives;
    var Node := AParent.Add(okRoutineType, Name, NameToken.Line, NameToken.Column);
    Node.Detail := TextFrom(HeadStart);
    if Node.Detail.EndsWith(';') then
      Node.Detail := Copy(Node.Detail, 1, Length(Node.Detail) - 1);
    Exit;
  end;
  SkipToSemicolon;
  var Node := AParent.Add(okTypeAlias, Name, NameToken.Line, NameToken.Column);
  Node.Detail := TextFrom(HeadStart);
  if Node.Detail.EndsWith(';') then
    Node.Detail := Copy(Node.Detail, 1, Length(Node.Detail) - 1);
end;

procedure TOutlineParser.ParseTypeSection(AParent: TOutlineNode);
begin
  while not AtEnd do
  begin
    if Current.Kind = tkDirective then
    begin
      Advance;
      Continue;
    end;
    SkipAttributes;
    { a section word, a visibility word (nested types in a class) or a member: the section is over }
    if IsSectionWord or IsAnyWord(['private', 'protected', 'public', 'published', 'strict', 'property', 'class']) then
      Exit;
    var Before := AParent.Count;
    var IsRead := ParseTypeDeclaration(AParent);
    for var Index := Before to AParent.Count - 1 do
      AParent[Index].InImplementation := InImplementation;
    if not IsRead then
    begin
      if AtEnd or IsSectionWord then
        Exit;
      Advance;
    end;
  end;
end;

procedure TOutlineParser.ParseVarSection(AParent: TOutlineNode; AKind: TOutlineKind);
begin
  while not AtEnd do
  begin
    if Current.Kind = tkDirective then
    begin
      Advance;
      Continue;
    end;
    SkipAttributes;
    if IsSectionWord or (Current.Kind <> tkIdentifier) then
      Exit;
    var Names: TArray<TToken> := [Current];
    Advance;
    while IsWord(',') and (Peek.Kind = tkIdentifier) do
    begin
      Advance;
      Names := Names + [Current];
      Advance;
    end;
    var Detail := '';
    if IsWord(':') then
    begin
      Advance;
      var Start := Position;
      while not AtEnd and not IsWord('=') and not IsWord(';') do
      begin
        if IsWord('(') or IsWord('[') then
        begin
          SkipToSemicolon;
          Dec(Position);
          Break;
        end;
        Advance;
      end;
      Detail := TextFrom(Start);
    end;
    SkipToSemicolon;
    for var Name in Names do
    begin
      var Node := AParent.Add(AKind, Name.Text, Name.Line, Name.Column);
      Node.Detail := Trim(Detail.TrimRight([';']));
      Node.InImplementation := InImplementation;
    end;
    { var X: Integer absolute Y; / public name 'n'; }
    ParseDirectives;
  end;
end;

{ at the initialization: one of its statements is no assignment to a variable of the unit. The registration of the unit's
  own texts for translation does not count }
function TOutlineParser.StartActs: Boolean;
begin
  Result := False;
  var At := Position + 1;
  while (At < High(Tokens)) and not Tokens[At].IsWord('finalization') and not Tokens[At].IsWord('end') do
  begin
    if Tokens[At].IsWord(';') or (Tokens[At].Kind = tkDirective) then
    begin
      Inc(At);
      Continue;
    end;
    var IsOwn := Tokens[At].IsWord('RegisterLangStrings');
    var First := Tokens[At];
    while (At < High(Tokens)) and not Tokens[At].IsWord(';') and not Tokens[At].IsWord('end') do
    begin
      if Tokens[At].IsWord(':=') then
        for var Index := 0 to Outline.Root.Count - 1 do
          IsOwn := IsOwn or (Outline.Root[Index].Kind = okVar) and First.IsWord(Outline.Root[Index].Name);
      Inc(At);
    end;
    if not IsOwn then
      Exit(True);
  end;
end;

procedure TOutlineParser.ParseDeclarations(AParent: TOutlineNode; AHasBodies: Boolean);
begin
  while not AtEnd do
  begin
    if Current.Kind = tkDirective then
    begin
      Advance;
      Continue;
    end;
    SkipAttributes;
    if IsWord('uses') then
      ParseUses(AParent)
    else if IsWord('type') then
    begin
      var Section := AParent.Add(okTypeSection, 'type', Current.Line, Current.Column);
      Advance;
      ParseTypeSection(Section);
      Section.EndLine := Tokens[Max(0, Position - 1)].Line;
    end
    else if IsAnyWord(['var', 'threadvar']) then
    begin
      Advance;
      ParseVarSection(AParent, okVar);
    end
    else if IsWord('const') then
    begin
      Advance;
      ParseVarSection(AParent, okConst);
    end
    else if IsWord('resourcestring') then
    begin
      Advance;
      ParseVarSection(AParent, okResourceString);
    end
    else if IsAnyWord(['label', 'exports']) then
      SkipToSemicolon
    else if IsWord('class') and Peek.IsWord('procedure') or IsWord('class') and Peek.IsWord('function') or
      IsWord('class') and Peek.IsWord('constructor') or IsWord('class') and Peek.IsWord('destructor') or
      IsWord('class') and Peek.IsWord('operator') then
      Advance
    else if IsAnyWord(['procedure', 'function', 'constructor', 'destructor', 'operator']) then
    begin
      if IsWord('operator') and not InImplementation then
        Outline.Operators := Outline.Operators + [Peek.Lower];
      Advance;
      ParseRoutine(AParent, okRoutine, AHasBodies);
    end
    else if IsWord('implementation') then
    begin
      InImplementation := True;
      AHasBodies := True;
      Advance;
    end
    else if IsWord('interface') then
      Advance
    else if IsAnyWord(['initialization', 'finalization', 'begin']) then
    begin
      if (Outline.UnitKind = 'unit') and not IsWord('finalization') then
        Outline.ActsAtStart := StartActs;
      { the unit's (program's) statements: to the final end. }
      while not AtEnd do
      begin
        if IsWord('end') and Peek.IsWord('.') then
          Break;
        Advance;
      end;
    end
    else if IsWord('end') and Peek.IsWord('.') then
      Exit
    else
      Advance;
  end;
end;

function TOutlineParser.Parse(const AText: string): TOutline;
begin
  Tokens := Tokenize(AText);
  Position := 0;
  InImplementation := False;
  Outline := TOutline.Create;
  Result := Outline;
  { unit X; program X; library X; package X; - a program's declarations have bodies; directives may come first }
  while not AtEnd and (Current.Kind = tkDirective) do
    Advance;
  var HasBodies := True;
  if IsAnyWord(['unit', 'program', 'library', 'package']) then
  begin
    Outline.UnitKind := Current.Lower;
    HasBodies := Outline.UnitKind <> 'unit';
    Advance;
    Outline.Root.Line := Current.Line;
    Outline.Root.Column := Current.Column;
    Outline.UnitName := DottedName;
    Outline.Root.Name := Outline.UnitName;
    Outline.Root.Detail := Outline.UnitKind;
    SkipToSemicolon;
  end;
  ParseDeclarations(Outline.Root, HasBodies);
  Outline.Root.EndLine := Current.Line;
end;

function ParseOutline(const AText: string): TOutline;
begin
  var Parser := TOutlineParser.Create;
  try
    Result := Parser.Parse(AText);
  finally
    Parser.Free;
  end;
end;

function BodiesEnd(const AText: string; out AImplementation: Integer): Integer;
begin
  AImplementation := -1;
  Result := -1;
  var Tokens := Tokenize(AText);
  for var Index := 0 to High(Tokens) do
  begin
    var Token := Tokens[Index];
    if (Index > 0) and Tokens[Index - 1].IsWord('.') then
      Continue;
    if Token.IsWord('implementation') and (AImplementation < 0) then
      AImplementation := Token.Line - 1
    else if Token.IsWord('initialization') or Token.IsWord('finalization') or Token.IsWord('end') and Tokens[Index + 1].IsWord('.') then
      Exit(Token.Line - 1);
  end;
end;

{ ---- a routine's locals ---- }

{ the token that ends the type after the ':' at AColon: the ';', ')', '=' or ':=' outside its brackets and records }
function TypeEnd(const ATokens: TArray<TToken>; AColon: Integer): Integer;
begin
  Result := AColon + 1;
  var Depth := 0;
  while Result < High(ATokens) do
  begin
    var Token := ATokens[Result];
    if (Token.Text = '(') or (Token.Text = '[') or Token.IsWord('record') then
    begin
      Inc(Depth);
    end
    else if (Token.Text = ')') or (Token.Text = ']') or Token.IsWord('end') then
    begin
      if Depth = 0 then
      begin
        Exit;
      end;

      Dec(Depth);
    end
    else if (Depth = 0) and ((Token.Text = ';') or (Token.Text = '=') or (Token.Text = ':=') or Token.IsWord('in')) then
    begin
      Exit;
    end;

    Inc(Result);
  end;
end;

{ AText between two of its tokens (after AFrom, before ATo), on one line with single spaces }
function TextBetween(const AText: string; const AFrom, ATo: TToken): string;
begin
  var Start := AFrom.Offset + Length(AFrom.Text) + 1;
  Result := Trim(Copy(AText, Start, ATo.Offset + 1 - Start).Replace(#13, ' ').Replace(#10, ' ').Replace(#9, ' '));
  while Result.Contains('  ') do
  begin
    Result := Result.Replace('  ', ' ');
  end;
end;

{ the names from ATokens[AAt] on - "A, B: T", "A := ...", "A = ...", "A in ..." - added to ALocals with the type after
  their ':'; the token after what was read (after the first name when it is not a declaration) }
function ReadLocalNames(const AText: string; const ATokens: TArray<TToken>; AAt: Integer; AKind: TLocalKind;
  AFirstLine: Integer; var ALocals: TArray<TLocalDeclaration>): Integer;
begin
  var Names: TArray<Integer> := nil;
  Result := AAt;
  while (Result < High(ATokens)) and (ATokens[Result].Kind = tkIdentifier) do
  begin
    Names := Names + [Result];
    Inc(Result);
    if ATokens[Result].Text <> ',' then
    begin
      Break;
    end;

    Inc(Result);
  end;

  var After := ATokens[Result];
  var TypeText := '';
  if (AAt > 0) and IsPatternVar(ATokens, AAt - 1) then
  begin
    SetLength(Names, 1);
    TypeText := PatternType(ATokens, AAt - 1);
    Result := AAt + 1;
  end
  else if After.Text = ':' then
  begin
    var Stop := TypeEnd(ATokens, Result);
    TypeText := TextBetween(AText, After, ATokens[Stop]);
    Result := Stop;
  end
  else if not ((After.Text = ':=') or (After.Text = '=') or After.IsWord('in')) then
  begin
    Exit(AAt + 1);
  end;

  for var At in Names do
  begin
    var Local: TLocalDeclaration;
    Local.Name := ATokens[At].Text;
    Local.Line := AFirstLine + ATokens[At].Line - 1;
    Local.Column := ATokens[At].Column;
    Local.Kind := AKind;
    Local.TypeText := TypeText;
    ALocals := ALocals + [Local];
  end;
end;

function RoutineLocals(const ALines: TArray<string>; AFirst, ALast: Integer): TArray<TLocalDeclaration>;
begin
  Result := nil;
  var FirstLine := Max(AFirst, 1);
  var Text := '';
  for var LineIndex := FirstLine - 1 to Min(ALast, Length(ALines)) - 1 do
  begin
    Text := Text + ALines[LineIndex] + #10;
  end;

  var Tokens := Tokenize(Text);
  var Last := High(Tokens);

  { the heading's parameters: (A: T; const B, C: U = 1; var D) }
  var At := 0;
  while (At < Last) and (Tokens[At].Text <> '(') and (Tokens[At].Text <> ';') and (Tokens[At].Text <> '=>') do
  begin
    Inc(At);
  end;

  if Tokens[At].Text = '(' then
  begin
    Inc(At);
    while (At < Last) and (Tokens[At].Text <> ')') do
    begin
      var Token := Tokens[At];
      if (Token.Kind = tkIdentifier) and not (Token.IsWord('const') or Token.IsWord('var') or Token.IsWord('out') or
        Token.IsWord('constref')) then
      begin
        At := ReadLocalNames(Text, Tokens, At, lkParameter, FirstLine, Result);
        { a default value: to the next parameter }
        while (At < Last) and (Tokens[At].Text <> ';') and (Tokens[At].Text <> ')') do
        begin
          Inc(At);
        end;
      end
      else
      begin
        Inc(At);
      end;
    end;
  end;

  { the var and const sections before a begin (Depth 0), the inline ones after it }
  var Depth := 0;
  var InSection := False;
  var SectionKind := lkVar;
  { the last token of a body without a begin: "function F: T => Value;" }
  var ShortEnd := -1;
  while At < Last do
  begin
    var Token := Tokens[At];
    var InBody := (Depth > 0) or (At <= ShortEnd);
    var Previous := if At > 0 then Tokens[At - 1] else Token;
    if not InBody and Token.IsWord('=>') and IsBodyArrow(Tokens, At) then
    begin
      ShortEnd := LambdaEnd(Tokens, At);
      InSection := False;
      Inc(At);
    end
    else if Token.IsWord('begin') or TryHasEnd(Tokens, At) or Token.IsWord('asm') or RecordHasBody(Tokens, At) or
      ChoiceHasEnd(Tokens, At) then
    begin
      Inc(Depth);
      InSection := False;
      Inc(At);
    end
    else if Token.IsWord('end') then
    begin
      if Depth > 0 then
      begin
        Dec(Depth);
      end;

      Inc(At);
    end
    else if InBody and (LambdaArrow(Tokens, At) > 0) then
    begin
      { a lambda's names: their types are those of what it goes to }
      for var Name := At to LambdaArrow(Tokens, At) do
        if Tokens[Name].Kind = tkIdentifier then
        begin
          var Local := Default(TLocalDeclaration);
          Local.Name := Tokens[Name].Text;
          Local.Line := FirstLine + Tokens[Name].Line - 1;
          Local.Column := Tokens[Name].Column;
          Local.Kind := lkLambda;
          Result := Result + [Local];
        end;
      At := LambdaArrow(Tokens, At) + 1;
    end
    else if InBody and (Token.IsWord('var') or Token.IsWord('const')) and (Tokens[At + 1].Kind = tkIdentifier) then
    begin
      At := ReadLocalNames(Text, Tokens, At + 1, if Token.IsWord('var') then lkInlineVar else lkConst, FirstLine, Result);
    end
    else if (Depth = 0) and (Token.IsWord('var') or Token.IsWord('threadvar') or Token.IsWord('const')) then
    begin
      InSection := True;
      SectionKind := if Token.IsWord('const') then lkConst else lkVar;
      Inc(At);
    end
    else if (Depth = 0) and (Token.IsWord('type') or Token.IsWord('label') or Token.IsWord('procedure') or
      Token.IsWord('function') or Token.IsWord('constructor') or Token.IsWord('destructor')) then
    begin
      InSection := False;
      Inc(At);
    end
    else if InSection and (Depth = 0) and (Token.Kind = tkIdentifier) and ((Previous.Text = ';') or Previous.IsWord('var') or
      Previous.IsWord('threadvar') or Previous.IsWord('const')) then
    begin
      At := ReadLocalNames(Text, Tokens, At, SectionKind, FirstLine, Result);
    end
    else
    begin
      Inc(At);
    end;
  end;
end;

{ ---- TOutlineCache ---- }

constructor TOutlineCache.Create;
begin
  inherited Create;
  FEntries := TObjectDictionary<string, TOutline>.Create([doOwnsValues]);
  FHashes := TDictionary<string, Cardinal>.Create;
  FFileTimes := TDictionary<string, TDateTime>.Create;
  FFileHashes := TDictionary<string, Cardinal>.Create;
end;

destructor TOutlineCache.Destroy;
begin
  FFileHashes.Free;
  FFileTimes.Free;
  FHashes.Free;
  FEntries.Free;
  inherited Destroy;
end;

{ FNV-1a over the characters }
function TextHash(const AText: string): Cardinal;
begin
  Result := 2166136261;
  for var Index := 1 to Length(AText) do
    Result := (Result xor Ord(AText[Index])) * 16777619;
end;

function TOutlineCache.Outline(const AFileName, AText: string): TOutline;
begin
  var Key := LowerCase(AFileName);
  var Hash := TextHash(AText) xor Cardinal(Length(AText));
  var Known: Cardinal;
  if FHashes.TryGetValue(Key, Known) and (Known = Hash) and FEntries.TryGetValue(Key, Result) then
    Exit;
  Result := ParseOutline(AText);
  Inc(Parses);
  FEntries.AddOrSetValue(Key, Result);
  FHashes.AddOrSetValue(Key, Hash);
end;

function TOutlineCache.Contains(const AFileName: string): Boolean;
begin
  Result := FEntries.ContainsKey(LowerCase(AFileName));
end;

function TOutlineCache.KeepFile(const AFileName, AText: string; ATime: TDateTime): TOutline;
begin
  Result := Outline(AFileName, AText);
  var Key := LowerCase(AFileName);
  FFileTimes.AddOrSetValue(Key, ATime);
  FFileHashes.AddOrSetValue(Key, FHashes[Key]);
end;

function TOutlineCache.FileOutline(const AFileName: string; ATime: TDateTime): TOutline;
begin
  Result := nil;
  var Key := LowerCase(AFileName);
  var Time: TDateTime;
  var FileHash, KeptHash: Cardinal;
  { the one kept may be of an editor's text since }
  if FFileTimes.TryGetValue(Key, Time) and (Time = ATime) and FFileHashes.TryGetValue(Key, FileHash) and
    FHashes.TryGetValue(Key, KeptHash) and (KeptHash = FileHash) then
    FEntries.TryGetValue(Key, Result);
end;

procedure TOutlineCache.Forget(const AFileName: string);
begin
  FFileTimes.Remove(LowerCase(AFileName));
  FFileHashes.Remove(LowerCase(AFileName));
  FEntries.Remove(LowerCase(AFileName));
  FHashes.Remove(LowerCase(AFileName));
end;

end.
