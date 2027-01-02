program InsightTest;

{ The code insight's lexer and outline parser on samples in the platform dialect: each check prints
  "ok   <name>" or "FAIL <name>: <detail>"; the exit code is the number of failures. }

uses
  SysUtils, Classes, System.IOUtils, System.Generics.Collections, Insight.Format, Insight.Lexer, Insight.Outline, Insight.Scopes, Insight.Syntax,
  System.JsonMapper, Insight.JsonTypes, Insight.SqlId, Insight.PropertyWords, JsonSample;

var
  Failures: Integer = 0;

procedure Check(const AName: string; ACondition: Boolean; const ADetail: string = '');
begin
  if ACondition then
    WriteLn('ok   ', AName)
  else
  begin
    WriteLn('FAIL ', AName, ': ', ADetail);
    Inc(Failures);
  end;
end;

const
  SampleUnit =
    'unit Sample.Customers;' + sLineBreak +
    '' + sLineBreak +
    '{ a sample: (* nested *) comment }' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'uses' + sLineBreak +
    '  SysUtils, Classes, {$IFDEF X} Extra, {$ENDIF} Data.Window;' + sLineBreak +
    '' + sLineBreak +
    'type' + sLineBreak +
    '  TKind = (kNone, kPerson, kCompany = 5);' + sLineBreak +
    '  TCallback = reference to procedure(const AName: string);' + sLineBreak +
    '  TIds = TArray<Integer>;' + sLineBreak +
    '' + sLineBreak +
    '  [Table(''customers'')]' + sLineBreak +
    '  TCustomer = class(TPersistent)' + sLineBreak +
    '  strict private' + sLineBreak +
    '    FName: string;' + sLineBreak +
    '    FAge, FScore: Integer;' + sLineBreak +
    '  private' + sLineBreak +
    '    type' + sLineBreak +
    '      TNote = record' + sLineBreak +
    '        Text: string;' + sLineBreak +
    '      end;' + sLineBreak +
    '    function GetLabel: string;' + sLineBreak +
    '  public' + sLineBreak +
    '    constructor Create(const AName: string; AAge: Integer = 0);' + sLineBreak +
    '    destructor Destroy; override;' + sLineBreak +
    '    class function Make: TCustomer; static;' + sLineBreak +
    '    procedure Save(AStream: TStream); virtual; abstract;' + sLineBreak +
    '    property Name: string read FName write FName;' + sLineBreak +
    '    property Labels[AIndex: Integer]: string read GetLabel; default;' + sLineBreak +
    '  published' + sLineBreak +
    '    property Age: Integer read FAge write FAge default 0;' + sLineBreak +
    '  end;' + sLineBreak +
    '' + sLineBreak +
    '  TPoint3 = packed record' + sLineBreak +
    '    X, Y, Z: Single;' + sLineBreak +
    '    case Integer of' + sLineBreak +
    '      0: (Raw: array[0..2] of Single);' + sLineBreak +
    '  end;' + sLineBreak +
    '' + sLineBreak +
    '  IStore = interface' + sLineBreak +
    '    [''{0B0A2E63-0000-4000-8000-000000000001}'']' + sLineBreak +
    '    function Count: Integer;' + sLineBreak +
    '  end;' + sLineBreak +
    '' + sLineBreak +
    '  TList<T> = class' + sLineBreak +
    '    procedure Add(const AItem: T);' + sLineBreak +
    '  end;' + sLineBreak +
    '' + sLineBreak +
    'const' + sLineBreak +
    '  MaxAge = 150;' + sLineBreak +
    '  Names: array[0..1] of string = (''a'', ''b'');' + sLineBreak +
    '' + sLineBreak +
    'resourcestring' + sLineBreak +
    '  SHello = ''안녕 '''' 하세요'';' + sLineBreak +
    '' + sLineBreak +
    'var' + sLineBreak +
    '  Default: TCustomer;' + sLineBreak +
    '' + sLineBreak +
    'function Greeting(const AName: string): string;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'uses' + sLineBreak +
    '  Math;' + sLineBreak +
    '' + sLineBreak +
    'constructor TCustomer.Create(const AName: string; AAge: Integer);' + sLineBreak +
    'begin' + sLineBreak +
    '  inherited Create;' + sLineBreak +
    '  FName := AName;' + sLineBreak +
    '  case AAge of' + sLineBreak +
    '    0: FAge := 1;' + sLineBreak +
    '  else' + sLineBreak +
    '    FAge := AAge;' + sLineBreak +
    '  end;' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'destructor TCustomer.Destroy;' + sLineBreak +
    'begin' + sLineBreak +
    '  try' + sLineBreak +
    '    var Text := $''hello {FName}'';' + sLineBreak +
    '    var Block := ''''''' + sLineBreak +
    '      multi end; begin' + sLineBreak +
    '      ''''''; ' + sLineBreak +
    '  finally' + sLineBreak +
    '    inherited Destroy;' + sLineBreak +
    '  end;' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'class function TCustomer.Make: TCustomer;' + sLineBreak +
    'begin' + sLineBreak +
    '  Result := TCustomer.Create(''x'');' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'function TCustomer.GetLabel: string;' + sLineBreak +
    '' + sLineBreak +
    '  procedure Nested;' + sLineBreak +
    '  begin' + sLineBreak +
    '  end;' + sLineBreak +
    '' + sLineBreak +
    'var' + sLineBreak +
    '  Local: Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  Result := IntToStr(Local);' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'function Greeting(const AName: string): string;' + sLineBreak +
    'begin' + sLineBreak +
    '  Result := ''Hello '' + AName;' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'procedure TList<T>.Add(const AItem: T);' + sLineBreak +
    'begin' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'initialization' + sLineBreak +
    '  Default := nil;' + sLineBreak +
    'end.';

function KindsOf(ANode: TOutlineNode): string;
begin
  Result := '';
  for var Index := 0 to ANode.Count - 1 do
    Result := Result + ANode[Index].Name + ' ';
  Result := Trim(Result);
end;

{ --scan <folder>: every .pas under it parsed - the time, the files, the types; a file whose classes, records and
  interfaces counted plainly ("= class", "= record", "= interface" heads) differ from the outline's is named }
{ each X of AText and the line its declaration is on: "use>declaration", 0 when no routine declares it }
function ScopesOfX(const AText: string): string;
begin
  Result := '';
  var Tokens := Tokenize(AText);
  var Outline := ParseOutline(AText);
  try
    var Scopes := NameScopes(Tokens, Outline);
    for var Index := 0 to High(Tokens) do
      if Tokens[Index].IsWord('X') and not Tokens[Index - 1].IsWord('.') then
      begin
        var Found := ScopeAt(Scopes, Tokens, Index);
        Result := Result + Format('%d>%d ', [Tokens[Index].Line, if Found >= 0 then Tokens[Scopes[Found].NameAt].Line else 0]);
      end;
    Result := Trim(Result);
  finally
    Outline.Free;
  end;
end;

{ the words of the null operators, the types of pattern variables, and which match closes with an end }
procedure CheckNewSyntax;
begin
  var Words := '';
  for var Token in Tokenize('A?.B ?? C?[1]; D ??= E') do
    Words := Words + Token.Text + ' ';
  { | marks the word; the lines before the empty one use it as a keyword }
  var IsKeyword := True;
  for var Marked in ['  |yield X;', '|yield (A + B) * 2;', '|yield [1, 2];', 'X := |match A of', 'return |match Shape of', 'var L := |autofree [1];',
    'var L := |autofree TFoo.Create;', '|defer Close;', 'on E: EFoo |when E.Code = 1 do', '|lock Foo do', 'X := |match ''a'' of', '',
    'Regex.|Match(S);', '|Match := 1;', 'if |Match then', '|Yield;', 'A := |Match + 1;', 'var |When: TDateTime;', 'X := |Match(A);', 'while |Lock and B do',
    '// |match the name', 'S := ''|yield 1'';', 'FList.|Lock;', 'procedure |Yield;'] do
    if Marked = '' then
      IsKeyword := False
    else
      Check('keyword or name: ' + Marked, IsContextKeyword(Marked.Replace('|', ''), Pos('|', Marked)) = IsKeyword);
  Check('null operators', Trim(Words) = 'A ? . B ?? C ? [ 1 ] ; D ??= E', Words);
  var Lines: TArray<string> := ['procedure Q(A: TObject);', 'begin', '  if A is Vcl.Buttons.TButton var B then', '    B.Click;',
    '  match A of', '    TList<Integer> var L: L.Clear;', '  end;', '  var N := 1;', '  Read(var M);', 'end;'];
  var Found := '';
  for var Local in RoutineLocals(Lines, 1, Length(Lines)) do
    Found := Found + Local.Name + ':' + Local.TypeText + ' ';
  Check('locals of type patterns', Trim(Found) = 'A:TObject B:Vcl.Buttons.TButton L:TList<Integer> N:', Found);
  var Body := function(const AText: string): string
    begin
      Result := '';
      for var Each in QuickSyntaxErrors('program A;'#10'begin'#10 + AText + #10'end.') do
        Result := Result + Each.Message + ' ';
    end;
  for var Text in ['X := match A of 1: 2; _: 3; end;', 'X := match A of 1: 2; else 3;', 'X := Y + match A of clRed: 1; clBlue: if B then 1 else 2; end;',
    'match A > 1: B; _: begin end; end;', 'match A of >= 1: B; TFoo var F when F.Ok: begin end; else C; end;', 'Match(1); if Match(A) then B;',
    'for var Match in A do case B of 1: C; end;', 'F(match A of 1: 2; _: 3; end, 4);', 'F((case A of 1: 2; else 3; end));',
    'X := A?.B ?? match C of 1: 2; _: D?[1]; end;'] do
    Check('blocks: ' + Text, Body(Text) = '', Body(Text));
  for var Text in ['F(X => X + 1);', 'F((A, B) => begin A := B; end, 1);', 'F := X => case X of 1: 2; else 3;', 'F(X => match X of 1: 2; _: 3; end);',
    'F(() => try A except B);', 'try A; except on E: TA when E.Code in [1, 2] do B; on E: TB do begin end; end;', 'F(B := 1, A := X => X);'] do
    Check('blocks: ' + Text, Body(Text) = '', Body(Text));
  { where a lambda ends }
  for var Text in ['X := A > 1 ? B : C;', 'case A of 1: B := C ? 1 : 2; 3: D; end;', 'match A of 1: B ? C : D; _: E; end;',
    'F(X => X > 1 ? case X of 2: 1; else 3 : 4, 5);', 'X := A ? 1 : case X of 1: 2; else 3;', 'case A of 1: case B of 2: C; end; end;', 'if A is TFoo ? B : C then D;',
    'F(() => { A; });', 'F(X => { if X then begin A; end; { } note } B; }, 1);'.Replace('{ } note }', '{ note }'), 'F := () => {};',
    'F(X => { case X of 1: A; end; G(() => { B; }); });', 'F(X => begin G(() => { B; }); end);'] do
    Check('blocks: ' + Text, Body(Text) = '', Body(Text));
  for var Text in ['X => X > 1 ? A : B|, 1', 'X => X + 1|, 2', '(A, B) => F(A, B)|) + 1', 'X => begin if A then B; end|, 1', 'X => if A then B else C|; D', '() => X|',
    'X => case X of 1: 2; else 3|) + 1', 'X => match X of 1: 2; _: 3; end|; A', 'X => Y => X + Y|; Z', 'X => X > 1| then', 'X => A[X, 1]|]',
    'X => { A; B }|, 1', '() => { if A then begin B; end; F(Y => { C; }); }|) + 1', 'X => { case X of 1: A; end; }|; D'] do
  begin
    var Bar := Pos('|', Text);
    var Tokens := Tokenize(Text.Replace('|', ' '));
    var Arrow := LambdaArrow(Tokens, 0);
    var Last := if Arrow > 0 then LambdaEnd(Tokens, Arrow) else 0;
    Check('lambda: ' + Text, (Arrow > 0) and (LambdaStart(Tokens, Arrow) = 0) and (Tokens[Last].Offset + Length(Tokens[Last].Text) = Bar - 1),
      Format('%d %d', [Arrow, Last]));
  end;
  { a brace is the body on the line of its arrow only, and never a directive }
  Check('body brace', (Length(Tokenize('X => { A }')) = 6) and (Length(Tokenize('X =>'#10'{ A } B')) = 4) and
    (Length(Tokenize('X => {$R+} B')) = 5) and (Length(Tokenize('{ A } B')) = 2), '');
  Check('unclosed body', Body('F(() => { A; );') <> '', '');
  { the braces are spaced and set in as begin and end are, the comments between them stay }
  var Braces := FormatPascal('procedure Q;'#10'begin'#10'F(() => {'#10'A:=1; { a,b }'#10'if A then'#10'begin'#10'B(1,2);'#10'end;'#10'});'#10'C;'#10'end;');
  Check('format braces', Trim(Braces.Replace(#13, '')) = 'procedure Q;'#10'begin'#10'  F(() => {'#10'    A := 1; { a,b }'#10'    if A then'#10'    begin'#10'      B(1, 2);'#10'    end;'#10'  });'#10'  C;'#10'end;', Braces);
  Lines := ['procedure Q;', 'begin', '  F((A, B) => {', '    var C := A;', '  });', '  var D := 1;', 'end;'];
  Found := '';
  for var Local in RoutineLocals(Lines, 1, Length(Lines)) do
    Found := Found + Local.Name + ' ';
  Check('locals of braces', Found.Contains('A ') and Found.Contains('C ') and Found.Contains('D '), Found);
  Lines := ['procedure Q;', 'begin', '  var F := 1;', '  A.Where(P => P.B).Map((X, _) => X);', '  F(P, (1));', 'end;'];
  Found := '';
  for var Local in RoutineLocals(Lines, 1, Length(Lines)) do
    Found := Found + Format('%s:%d,%d ', [Local.Name, Local.Line, Local.Column]);
  Check('locals of lambdas', Found = 'F:3,7 P:4,11 X:4,26 _:4,29 ', Found);
  { nullable types }
  Lines := ['function Q(const A: Integer?; B: TList<string?> = nil; C: Integer? = 5): TPoint?;', 'var', '  D, E: System.Integer?;',
    'begin', '  var F: TArray<Integer?> := nil;', '  var G: string?;', '  for var H: Integer? in F do;', 'end;'];
  Found := '';
  for var Local in RoutineLocals(Lines, 1, Length(Lines)) do
    Found := Found + Local.Name + ':' + Local.TypeText + ' ';
  Check('locals of nullable types', Trim(Found) =
    'A:Integer? B:TList<string?> C:Integer? D:System.Integer? E:System.Integer? F:TArray<Integer?> G:string? H:Integer?', Found);
  for var Text in ['var A: Integer? := nil; A := Integer?(5);', 'var A: TArray<Integer?> := [1, nil];', 'if A.Value > B ?? 0 then C;',
    'F(A => A ?? 0);', 'X := if A then nil else 5;'] do
    Check('blocks: ' + Text, Body(Text) = '', Body(Text));
  var Nullables := ParseOutline('unit U;'#10'interface'#10'type'#10'  TA = record'#10'    X: Integer?;'#10'    function G(A: Integer?): TPoint?;'#10 +
      '    property Y: Integer? read X;'#10'  end;'#10'  TB = string?;'#10'var'#10'  V: TA?;'#10'implementation'#10'end.');
  try
    var Node := Nullables.FindType('TA');
    Check('outline of nullable types', Assigned(Node) and (Node.Count = 3) and (Node[0].Detail = 'Integer?') and
      (Node[1].Detail = '(A: Integer?): TPoint?') and (Node[2].Detail = 'Integer?') and Assigned(Nullables.FindType('TB')),
      if Assigned(Node) and (Node.Count = 3) then Node[0].Detail + ' / ' + Node[1].Detail + ' / ' + Node[2].Detail else '');
  finally
    Nullables.Free;
  end;
  Check('blocks: a match without its end', Body('match A of 1: B;') <> '');

  { members of a value, members of a pattern, expression bodies, iterators }
  for var Text in ['A := TFoo.Create(Self) with (B := 1, C.D := 2, E(3), F := () => { G; });', 'X := if A is TFoo (B: > 1, C: var D) var E then D else 0;',
    'match A of TFoo (B: 1..3): C; (D: 1, E: 2) when F: G; else H; end;', 'try A; except on B, C do D; on E: F, G do H; end;',
    'X := try A except on B, C do 1; on E: F do 2; else 3; Y;', 'X := try A except B; Y;', 'L := [0, ..A, 9]; M := A[1..^2] + A[^1];', 'D := [''a'': 1];',
    'yield match A of 1: B; else C; D;', 'yield case A of 1: B; else C; D;'] do
    Check('blocks: ' + Text, Body(Text) = '', Body(Text));
  for var Text in ['X => try A except 0|, 1', 'X => A with (B := X, C := 2)|, 1', 'X => X is TFoo (B: 1, C: 2)|) + 1'] do
  begin
    var Bar := Pos('|', Text);
    var Tokens := Tokenize(Text.Replace('|', ' '));
    var Last := LambdaEnd(Tokens, LambdaArrow(Tokens, 0));
    Check('lambda: ' + Text, Tokens[Last].Offset + Length(Tokens[Last].Text) = Bar - 1, IntToStr(Last));
  end;
  var Source := 'unit U;'#10'interface'#10'function A: Integer;'#10'implementation'#10'function A: Integer => 1;'#10 +
    'function TFoo.B(X: Integer): TFunc<Integer, Integer> => Y => X + Y;'#10'procedure C(const S: string) => try D(S); finally E; end;'#10 +
    'constructor TFoo.Create => FItems := TList.Create;'#10'procedure F(X: Integer) => case X of 1: D; else E; end;'#10 +
    'function G: Integer => try D except on E1, E2 do 1; on E: E3 do 2; else 3;'#10'operator =(const A, B: TFoo): Boolean => A.X = B.X;'#10 +
    'function H: Integer;'#10'  function I: Integer => 2;'#10'begin'#10'  Result := try I except 0;'#10'end;'#10'procedure J => { D; E; };'#10'function K: Integer => 5;'#10'end.';
  Check('blocks: expression bodies', Length(QuickSyntaxErrors(Source)) = 0, if Length(QuickSyntaxErrors(Source)) > 0 then QuickSyntaxErrors(Source)[0].Message else '');
  var Bodies := ParseOutline(Source);
  try
    Found := '';
    for var I := 0 to Bodies.Root.Count - 1 do
      if Bodies.Root[I].Kind = okRoutine then
        Found := Found + Format('%s%s:%d-%d ', [Bodies.Root[I].Name, Bodies.Root[I].Detail, Bodies.Root[I].Line, Bodies.Root[I].EndLine]);
    Check('outline of expression bodies', Trim(Found) = 'A: Integer:3-3 A: Integer:5-5 TFoo.B(X: Integer): TFunc<Integer, Integer>:6-6 ' +
      'C(const S: string):7-7 TFoo.Create:8-8 F(X: Integer):9-9 G: Integer:10-10 (const A, B: TFoo): Boolean:11-11 H: Integer:12-16 J:17-17 K: Integer:18-18', Found);
  finally
    Bodies.Free;
  end;
  Lines := ['function Q(A: TObject): Integer => match A of', '  TFoo (N: var X, M: 1) var F: X;', '  (L: var Z) when Z > 1: Z;', '  else B(Y => Y + 1);'];
  Found := '';
  for var Local in RoutineLocals(Lines, 1, Length(Lines)) do
    Found := Found + Local.Name + ':' + Local.TypeText + ' ';
  Check('locals of patterns', Trim(Found) = 'A:TObject X: F:TFoo Z: Y:', Found);
  var Plain := 'function A: Integer => try B except C;'#13#10#13#10'procedure D =>'#13#10'  try'#13#10'    E;'#13#10'  finally'#13#10'    F;'#13#10'  end;'#13#10#13#10 +
    'procedure G;'#13#10'begin'#13#10'  X := try B except C;'#13#10'  P with (Q := 1, R := 2);'#13#10'  L := [0, ..A];'#13#10'  yield A[^1];'#13#10'end;'#13#10;
  Check('format of expression bodies', FormatPascal(Plain) = Plain, FormatPascal(Plain));

  { fields with an initial value and the properties named after them }
  var ClassText := 'unit A;'#10'interface'#10'type'#10'  TA = class'#10'  private'#10'    FAge: Integer := 0;'#10'    FA, FB: string = ''x = y'';'#10 +
    '    FList: TList<Integer>;'#10'  public'#10'    property Age;'#10'    property B write SetB;'#10'    property List; readonly;'#10 +
    '    property Align;'#10'    property A; override;'#10'    property Port: Integer = 80;'#10'  end;'#10'implementation'#10'end.';
  var Members := '';
  var Outline := ParseOutline(ClassText);
  try
    for var Node in Outline.Types do
      for var I := 0 to Node.Count - 1 do
        Members := Members + Node[I].Name + ':' + Node[I].Detail + ' ';
  finally
    Outline.Free;
  end;
  Check('short properties', Members =
    'FAge:Integer FA:string FB:string FList:TList<Integer> Age:Integer B:string List:TList<Integer> Align: A: Port:Integer ', Members);
  var Errors := '';
  for var Each in QuickSyntaxErrors(ClassText) do
    Errors := Errors + Each.Message + ' ';
  Check('short properties: no syntax errors', Errors = '', Errors);
end;

{ the words offered inside a property's declaration, the caret at the | }
procedure CheckPropertyWords;
const
  Head = 'unit A;'#10'interface'#10'type'#10'  TA = class'#10'  private'#10'    FAge: Integer := 0;'#10'    FOpen: Boolean;'#10 +
    '    function IsAgeStored: Boolean;'#10'    function Has(A: Integer): Boolean;'#10'  public'#10'    property Other: Integer;'#10;
  Tail = #10'    procedure P;'#10'  end;'#10'implementation'#10'end.';

  function Offered(const ALine: string): string;
  begin
    var Place: TPropertyWordsPlace;
    var TypeName: string;
    Result := '';
    for var Each in PropertyWords(Head + ALine.Replace('|', '') + Tail, 11, Pos('|', ALine) - 1, Place, TypeName) do
      Result := Result + Each.Split(['|'])[0] + ' ';
    if Place = pwValues then
      Result := Result + '<' + TypeName + '>';
  end;

begin
  for var Each in [
    'property Age |=read write stored default nodefault ', 'property Age d|=read write stored default nodefault ',
    'property Age: Integer |=read write stored default nodefault ', 'property Age: TList<Integer> |=read write stored default nodefault ',
    'property Age: Integer read FAge |=write stored default nodefault ', 'property Age: Integer read FAge write FAge st|=stored default nodefault ',
    'property Age stored IsAgeStored |=default nodefault ', 'property Age default 5 |=',
    'property Age stored |=IsAgeStored FOpen False True ', 'property Open stored I|=FOpen IsAgeStored False True ',
    'property Age default |=<Integer>', 'property Open default |=True False <Boolean>', 'property Kind: TKind default k|=<TKind>',
    'property Age; |=readonly writeonly override ', 'property Age: Integer; |=readonly writeonly ', 'property Age read GetAge; o|=override ', 'property Age: Integer read FAge; |=', 'property Items[I: Integer]: T read Get; |=default ',
    'property Items[I: Integer]: T |=read write stored ', 'property |=', 'property A|=', 'property Age: |=', 'property Age: Integer read |=',
    'property Items[I: Integer; |=', 'property Age: Sys.|=', 'procedure Q; |=', '|='] do
  begin
    var Parts := Each.Split(['=']);
    Check('property words: ' + Parts[0], Offered('    ' + Parts[0]) = Parts[1], Offered('    ' + Parts[0]));
  end;
end;

procedure CheckScopes;
const
  Head = 'unit S;'#10'interface'#10'var X: Integer;'#10'procedure P(X: Integer);'#10'implementation'#10;
begin
  { the body's lines are from 6 }
  var Expect := procedure(const AName, ABody, AUses: string)
    begin
      var Found := ScopesOfX(Head + ABody + #10'end.');
      Check('scopes: ' + AName, Found = '3>0 4>4 ' + AUses, Found);
    end;
  Expect('parameter, var section', 'procedure P(X: Integer);'#10'begin'#10'  X := 1;'#10'end;'#10'procedure Q;'#10'var'#10'  A, X: Integer;'#10 +
    'begin'#10'  X := A;'#10'end;'#10'procedure R;'#10'begin'#10'  X := 2;'#10'end;', '6>6 8>6 12>12 14>12 18>0');
  Expect('sibling blocks', 'procedure Q;'#10'begin'#10'  if A then'#10'  begin'#10'    var X := 1;'#10'    B(X);'#10'  end'#10'  else'#10 +
    '  begin'#10'    var X := 2;'#10'    B(X);'#10'  end;'#10'  B(X);'#10'end;', '10>10 11>10 15>15 16>15 18>0');
  Expect('for', 'procedure Q;'#10'begin'#10'  for var X := 0 to 3 do'#10'    if A then B(X) else C(X);'#10'  B(X);'#10 +
    '  if A then'#10'    for var X in L do B(X)'#10'  else'#10'    B(X);'#10'end;', '8>8 9>8 9>8 10>0 12>12 12>12 14>0');
  Expect('expression body', 'procedure P(X: Integer) => B(X);'#10'function Q: T => X;'#10'procedure R(X: T) => C(X, Y => X);', '6>6 6>6 7>0 8>8 8>8 8>8');
  Expect('members', 'procedure Q;'#10'var'#10'  X: Integer;'#10'begin'#10'  P with (X := X, X.Y := 1, X(2));'#10'  if A is TFoo (X: 1, B: var X) then'#10 +
    '    C(X);'#10'  C(X);'#10'end;', '8>8 10>0 10>8 10>0 10>0 11>0 11>11 12>11 13>8');
  Expect('nested routine', 'procedure Q;'#10'var X: Integer;'#10'  procedure N(X: string);'#10'  begin'#10'    B(X);'#10'  end;'#10 +
    '  function M: Integer;'#10'  begin'#10'    Result := X;'#10'  end;'#10'begin'#10'  B(X);'#10'end;', '7>7 8>8 10>8 14>7 17>7');
  Expect('anonymous method', 'procedure Q;'#10'begin'#10'  var X := 1;'#10'  Run(procedure(X: Integer)'#10'    begin'#10'      B(X);'#10 +
    '    end, X);'#10'  Run(function: Integer'#10'    var X: Integer;'#10'    begin'#10'      Result := X;'#10'    end);'#10'  B(X);'#10'end;',
    '8>8 9>9 11>9 12>8 14>14 16>14 18>8');
  Expect('procedural types', 'procedure Q;'#10'var'#10'  F: procedure(X: Integer; Y: string) of object;'#10'  G: reference to function(X: Integer): Integer;'#10 +
    'begin'#10'  F(X);'#10'end;', '8>8 9>9 11>0');
  Expect('exception, try', 'procedure Q;'#10'begin'#10'  try'#10'    var X := 1;'#10'    B(X);'#10'  except'#10'    on X: Exception do'#10'      B(X);'#10 +
    '  end;'#10'  B(X);'#10'end;', '9>9 10>9 12>12 13>12 15>0');
  Expect('case, repeat, with', 'procedure Q;'#10'begin'#10'  case A of'#10'    1: begin var X := 1; B(X); end;'#10'  else'#10'    B(X);'#10'  end;'#10 +
    '  repeat'#10'    var X := 2;'#10'  until X > 1;'#10'  B(X);'#10'  var X, Y: Integer;'#10'  B(X);'#10'end;',
    '9>9 9>9 11>0 14>14 15>14 16>0 17>17 18>17');
  Expect('record, const, type', 'procedure Q;'#10'type'#10'  X = record A: Integer; end;'#10'const'#10'  C: array[0..1] of X = ((A: 1), (A: 2));'#10 +
    'var'#10'  R: record case Integer of 0: (L: X); end;'#10'begin'#10'  B(X(R));'#10'end;', '8>8 10>8 12>8 14>8');
  Expect('initialization', 'procedure Q; forward;'#10'procedure Q;'#10'begin'#10'end;'#10'initialization'#10'  var X := 1;'#10'  B(X);'#10 +
    'finalization'#10'  B(X);', '11>11 12>11 14>0');
  Expect('type patterns', 'procedure Q;'#10'begin'#10'  if A is TB var X then'#10'    B(X)'#10'  else if A is TC var X then'#10'    B(X)'#10 +
    '  else'#10'    B(X);'#10'  B(X);'#10'  match A of'#10'    TB var X when X.Ok: B(X);'#10'    TC var X: B(X);'#10'    _: B(X);'#10'  end;'#10 +
    '  B(X);'#10'end;', '8>8 9>8 10>10 11>10 13>10 14>0 16>16 16>16 16>16 17>17 17>17 18>0 20>0');
  Expect('lambdas', 'procedure Q;'#10'begin'#10'  var X := 1;'#10'  F(X => X + 1, X);'#10'  F((A, X) =>'#10'    begin'#10'      B(X);'#10 +
    '    end, X);'#10'  F(A => X,'#10'    X => G(X => X,'#10'      X));'#10'end;', '8>8 9>9 9>9 9>8 10>10 12>10 13>8 14>8 15>15 15>15 15>15 16>15');
  Expect('named arguments, when', 'procedure Q(X: Integer);'#10'begin'#10'  F(X := 1, Y := X);'#10'  X := 2;'#10'  try'#10'  except'#10 +
    '    on X: TA when X.Code = 1 do B(X);'#10'    on E: TB do B(X);'#10'  end;'#10'end;',
    '6>6 8>0 8>6 9>6 12>12 12>12 12>12 13>6');
  Expect('match with an end', 'procedure Q;'#10'begin'#10'  var X := match A of'#10'    1: 2;'#10'    _: 3;'#10'  end;'#10'  B(X);'#10 +
    '  Y := match A of 1: X; else X;'#10'  B(X);'#10'end;', '8>8 12>8 13>8 13>8 14>8');

  var Tokens := Tokenize(Head + 'procedure P(X: Integer);'#10'begin'#10'  B(X);'#10'end;'#10'end.');
  var Outline := ParseOutline(Head + 'procedure P(X: Integer);'#10'begin'#10'  B(X);'#10'end;'#10'end.');
  try
    var Scopes := NameScopes(Tokens, Outline);
    Check('scopes: a parameter in both headings', (Length(Scopes) = 2) and (Scopes[0].NameAt <> Scopes[1].NameAt) and
      SameScope(Scopes[0], Scopes[1]) and (Scopes[0].TypeText = 'Integer'), Length(Scopes).ToString);
  finally
    Outline.Free;
  end;
end;

{ every parameter and local RoutineLocals finds in a folder's sources has a scope }
procedure ScanScopes(const AFolder: string);
begin
  var Locals := 0;
  var Unscoped := 0;
  for var FileName in TDirectory.GetFiles(AFolder, '*.pas', TSearchOption.soAllDirectories) do
  begin
    var TextLines := TFile.ReadAllText(FileName, TEncoding.UTF8).Replace(#13#10, #10).Split([#10]);
    var Text := string.Join(#10, TextLines);
    var Tokens := Tokenize(Text);
    var Outline := ParseOutline(Text);
    var Declared := TDictionary<Int64, Boolean>.Create;
    try
      for var Scope in NameScopes(Tokens, Outline) do
        Declared.AddOrSetValue(Int64(Tokens[Scope.NameAt].Line) * 100000 + Tokens[Scope.NameAt].Column, True);
      for var Index := 0 to Outline.Root.Count - 1 do
        if Outline.Root[Index].Kind = okRoutine then
          for var Local in RoutineLocals(TextLines, Outline.Root[Index].Line, Outline.Root[Index].EndLine) do
          begin
            Inc(Locals);
            { a field of a record constant's value is not a local: "(Name: 'a'; Value: 1)" }
            var Before := Copy(TextLines[Local.Line - 1], 1, Local.Column - 1).TrimRight;
            if Declared.ContainsKey(Int64(Local.Line) * 100000 + Local.Column) or Before.EndsWith('(') or Before.Contains('(') then
              Continue;
            Inc(Unscoped);
            WriteLn('  no scope: ', ExtractFileName(FileName), '(', Local.Line, ') ', Local.Name);
          end;
    finally
      Declared.Free;
      Outline.Free;
    end;
  end;
  WriteLn(Format('scopes: %d parameters and locals, %d without a scope', [Locals, Unscoped]));
end;

procedure Scan(const AFolder: string);
begin
  var Files := 0;
  var TypeCount := 0;
  var Differ := 0;
  var Started := Now;
  var Lines := 0;
  for var FileName in TDirectory.GetFiles(AFolder, '*.pas', TSearchOption.soAllDirectories) do
  begin
    var Text := TFile.ReadAllText(FileName, TEncoding.UTF8);
    Inc(Lines, Text.CountChar(#10));
    var Outline := ParseOutline(Text);
    try
      Inc(Files);
      var Structures := 0;
      for var Node in Outline.Types do
        if Node.Kind in [okClass, okRecord, okInterface] then
          Inc(Structures);
      Inc(TypeCount, Length(Outline.Types));
      { the plain count: lines "Name = class(" / "= class" / "= record" / "= packed record" / "= interface" with a body }
      var Plain := 0;
      for var Line in Text.Split([#10]) do
      begin
        var Code := LowerCase(Trim(Line));
        if (Pos('//', Code) = 1) or (Pos('{', Code) = 1) then
          Continue;
        var At := Pos('= ', Code);
        if At = 0 then
          Continue;
        var Rest := Trim(Copy(Code, At + 2, MaxInt));
        if (Rest = 'class') or Rest.StartsWith('class(') and Rest.EndsWith(')') or (Rest = 'record') or (Rest = 'packed record') or
          (Rest = 'interface') or Rest.StartsWith('interface(') and Rest.EndsWith(')') or Rest.StartsWith('class abstract') or
          Rest.StartsWith('class sealed') then
          Inc(Plain);
      end;
      if Plain <> Structures then
      begin
        Inc(Differ);
        if Differ <= 12 then
          WriteLn('  differs: ', ExtractFileName(FileName), ' plain=', Plain, ' outline=', Structures);
      end;
    finally
      Outline.Free;
    end;
  end;
  WriteLn(Format('scan: %d files, %d lines, %d types, %d differ, %.0f ms', [Files, Lines, TypeCount, Differ, (Now - Started) * MSecsPerDay]));
end;


{ JsonSample.pas holds the types made of SampleJson: the text is compared with the unit, the unit reads the JSON }
{ | is the caret }
procedure CheckSqlId;

  function Put(const ASource: string; APascal: Boolean): string;
  begin
    var Caret := Pos('|', ASource);
    var Text := ASource.Replace('|', '');
    var First: Integer := 1;
    var Count: Integer := Length(Text);
    var At, Size: Integer;
    var Made: string;
    if APascal and not SqlInPascal(Text, Caret, First, Count) then
      Exit('no SQL');
    if not SqlIdPlace(Copy(Text, First, Count), Caret - First + 1, 'x', At, Size, Made) then
      Exit('no statement');
    Result := Copy(Text, 1, First + At - 2) + Made + Copy(Text, First + At - 1 + Size, MaxInt);
  end;

  procedure Sql(const ASource, AExpected: string; APascal: Boolean = False);
  begin
    var Got := Put(ASource, APascal);
    Check('sql-id: ' + ASource.Replace(#10, ' '), Got = AExpected, Got);
  end;

begin
  Sql('SELECT 1 |FROM a', 'SELECT /* sql-id: x */ 1 FROM a');
  Sql('|select'#10'  1', 'select /* sql-id: x */'#10'  1');
  Sql('SELECT* FROM a|', 'SELECT /* sql-id: x */ * FROM a');
  Sql('SELECT /*+ INDEX(a i) */ 1| FROM a', 'SELECT /*+ INDEX(a i) */ /* sql-id: x */ 1 FROM a');
  Sql('SELECT /* sql-id: old */ 1| FROM a', 'SELECT /* sql-id: x */ 1 FROM a');
  Sql('-- why; so'#10'/* goods */ UPDATE a SET b = '';''|', '-- why; so'#10'/* goods */ UPDATE /* sql-id: x */ a SET b = '';''');
  Sql('SELECT 1; DELETE |FROM a; SELECT 2', 'SELECT 1; DELETE /* sql-id: x */ FROM a; SELECT 2');
  Sql('SELECT 1; SELECT 2;|'#10, 'SELECT 1; SELECT /* sql-id: x */ 2;'#10);
  Sql('SELECT 1; SELECT 2;'#10'|', 'SELECT 1; SELECT /* sql-id: x */ 2;'#10);
  Sql('(|SELECT 1)', '(SELECT /* sql-id: x */ 1)');
  Sql('-- only this|', 'no statement');

  Sql('  Q.SQL.Text := ''''''|'#10'    SELECT 1'#10'    '''''';', '  Q.SQL.Text := '''''''#10'    SELECT /* sql-id: x */ 1'#10'    '''''';', True);
  Sql('  Q := {sql} '''''''#10'    MERGE INTO a|'#10'    '''''';', '  Q := {sql} '''''''#10'    MERGE /* sql-id: x */ INTO a'#10'    '''''';', True);
  Sql('  Q := '''''''#10'    SELECT 1'#10'    ''''''|;', '  Q := '''''''#10'    SELECT /* sql-id: x */ 1'#10'    '''''';', True);
  Sql('  |Q.SQL.Text := ''SELECT a FROM b WHERE c = ''''d'''''';', '  Q.SQL.Text := ''SELECT /* sql-id: x */ a FROM b WHERE c = ''''d'''''';', True);
  Sql('A(''SELECT 1'', ''SELECT |2'');', 'A(''SELECT 1'', ''SELECT /* sql-id: x */ 2'');', True);
  Sql('  { it''s } Q := ''SELECT 1''|;', '  { it''s } Q := ''SELECT /* sql-id: x */ 1'';', True);
  Sql('  Q := '''''''#10'    CREATE TABLE a|'#10'    '''''';', '  Q := '''''''#10'    CREATE /* sql-id: x */ TABLE a'#10'    '''''';', True);
  Sql('  Q := '''''''#10'    -- goods'#10'    /* a */'#10'    SELECT 1|'#10'    '''''';', '  Q := '''''''#10'    -- goods'#10'    /* a */'#10'    SELECT /* sql-id: x */ 1'#10'    '''''';', True);
  Sql('  Caption := ''Create a table|'';', 'no SQL', True);
  Sql('  IFoo = interface|', 'no SQL', True);
  Sql('  Caption := ''Update the list|'';', 'no SQL', True);
  Sql('  Caption := {text} ''SELECT a |color'';', 'no SQL', True);
  Sql('  Q := ''SELECT 1'';'#10'  IFoo = interface|', 'no SQL', True);
  Sql('  // Q := ''SELECT 1'';|', 'no SQL', True);

  { Oracle's form: 13 digits, none twice }
  var Seen := TStringList.Create;
  try
    Seen.Sorted := True;
    Seen.CaseSensitive := True;
    var Good := True;
    for var I := 1 to 2000 do
    begin
      var Id := NewSqlId;
      Good := Good and (Length(Id) = 13) and (Seen.IndexOf(Id) < 0);
      for var Digit in Id do
        Good := Good and CharInSet(Digit, ['0'..'9', 'a'..'d', 'f'..'h', 'j', 'k', 'm', 'n', 'p'..'z']);
      Seen.Add(Id);
    end;
    Check('sql-id: the form', Good, Seen[0]);
  finally
    Seen.Free;
  end;
end;

procedure CheckJsonTypes;
const
  SampleJson =
    '{"id":3000000000,"order_no":"A-1","type":"web","total":12,"paid":true,"created":"2026-12-23T10:20:30+09:00",' +
    '"due":"2026-12-31","memo":null,"tags":[],"주소":"서울","image":{"url":"a.png","size":[1,2]},"grid":[[1],[2,3]],' +
    '"customer":{"name":"Kim","address":{"city":"Seoul"}},"supplier":{"name":"Lee","address":{"zip":"1"}},' +
    '"items":[{"sku":"x","price":1},{"sku":null,"price":2.5,"shipped":""},{"shipped":"2026-12-24T00:00:00Z"}],' +
    '"odd":[1,{"a":1}],"any":[1,"b"]}';

  function Error(const AJson, AName: string): string;
  begin
    Result := '';
    try
      JsonToTypes(AJson, AName);
    except
      on E: Exception do
        Result := E.ClassName;
    end;
  end;

begin
  var Made := JsonToTypes(SampleJson, 'TOrder');
  var UnitText := TFile.ReadAllText(ExtractFilePath(ParamStr(0)) + '..\..\..\tests\insight\JsonSample.pas',
    TEncoding.UTF8).Replace(#13#10, #10);
  Check('json types: the sample unit', UnitText.Contains('type' + #10 + Made.Text.Replace(#13#10, #10) + #10 + 'implementation'),
    Made.Text);
  Check('json types: names', (string.Join(' ', Made.Names) = 'TOrderImage TOrderAddress TOrderCustomer TOrderSupplierAddress ' +
    'TOrderSupplier TOrderItem TOrder') and Made.HasAttributes and not Made.RootIsArray, string.Join(' ', Made.Names));

  var Order := TJsonMapper.FromJson<TOrder>(SampleJson);
  Check('json types: read', (Order.Id = 3000000000) and (Order.OrderType = 'web') and (Order.Field10 = '서울') and
    (Order.Memo = '') and (Order.Image.Size[1] = 2) and (Order.Grid[1][1] = 3) and (Order.Supplier.Address.Zip = '1') and
    (Length(Order.Items) = 3) and (Order.Items[1].Price = 2.5) and (Order.Items[1].Shipped = 0) and
    (Order.Items[2].Shipped > 0) and (Order.Any[1] = 'b'));
  var Again := TJsonMapper.FromJson<TOrder>(TJsonMapper.ToJsonString<TOrder>(Order));
  Check('json types: written and read', (Again.Created = Order.Created) and (Again.Due = '2026-12-31') and
    (Again.Customer.Address.City = 'Seoul') and (Again.Grid[1][0] = 2));

  var Rows := JsonToTypes('[{"Id":1},{"Id":2,"Index":"x"}]', 'TRow');
  Check('json types: an array of objects', Rows.RootIsArray and Rows.HasAttributes and
    (Rows.Text = '  TRow = record' + sLineBreak + '    Id: Integer;' + sLineBreak +
    '    [JsonName(''Index'')] RowIndex: string;' + sLineBreak + '  end;' + sLineBreak), Rows.Text);
  Check('json types: refused', (Error('[1,2]', 'TRow') = 'EJsonTypes') and (Error('{}', 'TRow') = 'EJsonTypes') and
    (Error('{"a":1', 'TRow') = 'EJsonParserException') and (Error('{"a":1}', 'my row') = 'EJsonTypes'),
    Error('[1,2]', 'TRow') + ' ' + Error('{}', 'TRow') + ' ' + Error('{"a":1', 'TRow') + ' ' + Error('{"a":1}', 'my row'));

  { is the word type needed at a line }
  const Places = 'unit U;'#10'interface'#10'type'#10'  TA = class;'#10'  TB = class(TObject)'#10'    procedure Go;'#10'  end;'#10 +
    '  TC = reference to procedure;'#10'  TD = procedure of object;'#10'const'#10'  X = 1;'#10'implementation'#10'end.';
  var Found := '';
  for var Line := 1 to 13 do
    if InTypeSection(Places, Line) then
      Found := Found + IntToStr(Line) + ' ';
  Check('json types: in a type section', Found = '4 5 8 9 10 ', Found);
end;

{ the branches of $IFDEF and $IF that a build for Windows takes }
procedure TestActiveBranches;
begin
  var Taken := function(const AText: string): string
    begin
      Result := '';
      for var Token in ActiveBranches(Tokenize(AText)) do
        if Token.Kind = tkIdentifier then
          Result := Result + Token.Text;
    end;
  var Holds := procedure(const ACondition, AExpected: string)
    begin
      var Found := Taken('{$IF ' + ACondition + '} a {$ELSE} b {$ENDIF} c');
      Check('$IF ' + ACondition, Found = AExpected + 'c', Found);
    end;
  Holds('DEFINED(WINDOWS)', 'a');
  Holds('DEFINED(LINUX)', 'b');
  Holds('defined(MSWINDOWS) and not defined(LINUX)', 'a');
  Holds('DEFINED(LINUX) OR DEFINED(WINDOWS)', 'a');
  Holds('not (defined(LINUX) or defined(WIN64))', 'b');
  Holds('not defined(LINUX) and defined(LINUX)', 'b');
  Holds('defined(WINDOWS) or defined(LINUX) and defined(LINUX)', 'a');
  { what the text does not tell: its branch, unless the rest decides }
  Holds('CompilerVersion >= 35', 'a');
  Holds('not declared(Something)', 'a');
  Holds('defined(LINUX) and (CompilerVersion >= 35.0)', 'b');
  Holds('(CompilerVersion >= 35.0) and defined(LINUX)', 'b');
  Holds('', 'a');

  Check('$ELSEIF', Taken('{$IF DEFINED(LINUX)} a {$ELSEIF DEFINED(ANDROID)} b {$ELSEIF DEFINED(WINDOWS)} c {$ELSE} d {$IFEND} e') = 'ce');
  Check('$ELSEIF after the one taken', Taken('{$IF DEFINED(WINDOWS)} a {$ELSEIF DEFINED(MSWINDOWS)} b {$ELSE} d {$ENDIF} e') = 'ae');
  Check('$IFDEF of the system', Taken('{$IFDEF MSWINDOWS} a {$ELSE} b {$ENDIF}{$IFNDEF LINUX} c {$ENDIF}{$ifdef Linux} d {$endif}') = 'ac');
  Check('$DEFINE and $UNDEF', Taken('{$DEFINE X}{$IF defined(x)} a {$ENDIF}{$UNDEF X}{$IF DEFINED(X)} b {$ELSE} c {$ENDIF}') = 'ac');
  Check('one within a branch not taken', Taken('{$IFDEF LINUX}{$IF DEFINED(WINDOWS)} a {$ELSE} b {$ENDIF} c {$ELSE} d {$ENDIF}') = 'd');
end;

{ the strings with values in braces: where they end, what is in them, and that the formatter leaves them as they are }
procedure TestInterpolated;
const
  { each is one string of a program that compiles }
  Strings: array[0..23] of string = ('$''a {B} c''', '$''{F(''a,b'')}''', '$''{F(''k:=v'',A,B)}''', '$''{F(''{'')}''',
    '$''{Url.Replace(''http://'','''')}''', '$''It''''s {''it''''s''} {{ }} ''''{A}''''''', '$''in {$''in {A:000} {''q}''} }}''} out''',
    '$''{Now:yyyy''-''mm}''', '$''{Now:"it''s" yyyy}''', '$''{A > 3 ? ''x:y'' : ''z}''}''', '$''{A > 3 ? A : B:000}''',
    '$''{case A of 5: ''five''; else ''other''}''', '$''{(case A of 5: 7; else 8):000}''', '$''{Run(() => { Result := 3; })}''',
    '$''{if A > 3 then ''p'' else ''q''}''', '$''{match A of 5: ''m''; else ''n''}''', '$''{A { a comment with '' } + B (* '' *)}''',
    '$''{A // '' }'#10'    + B} b''', '$''{A'#10'    + F(1,2)}''', '$''{A}{B}''', '$''''', '$''{F(Name:=''a,b'')}''',
    '$''{try F except on E: Exception do ''x,y''}''', '$''{A?.B}, {C ?? D:000}''');
begin
  for var Text in Strings do
  begin
    var Name := Text.Replace(#10, '|');
    var Tokens := Tokenize('X := ' + Text + '; // '' }');
    Check('interpolated: one token ' + Name, (Length(Tokens) = 5) and (Tokens[2].Text = Text) and (Tokens[2].Kind = tkString),
      if Length(Tokens) > 2 then Tokens[2].Text else '');
    var Source := 'program P;'#10#10'begin'#10'  X := ' + Text + ';'#10'  Y(1, 2);'#10'end.'#10;
    var Errors := QuickSyntaxErrors(Source);
    Check('interpolated: no syntax error ' + Name, Errors = nil, if Errors <> nil then Errors[0].Message else '');
    var Formatted := FormatPascal(Source.Replace('Y(1, 2)', 'Y(1,2)')).Replace(#13#10, #10);
    Check('interpolated: formatted ' + Name, Formatted = Source, Formatted);
  end;
  Check('a changed string is changed code', not SameTokens('X := $''{F(''a,b'')}'';', 'X := $''{F(''a, b'')}'';'));

  { one being typed takes no more than another string without its end }
  var Typed := ParseOutline('unit U;'#10'interface'#10'implementation'#10'procedure A;'#10'begin'#10'  X := $''a {'#10'end;'#10 +
    'procedure B;'#10'begin'#10'  Y := $''b {C}''; { } }'#10'end;'#10'end.');
  try
    Check('interpolated: without its end', KindsOf(Typed.Root) = 'A B', KindsOf(Typed.Root));
  finally
    Typed.Free;
  end;
  var Errors := QuickSyntaxErrors('program P;'#10'begin'#10'  X := $''a {B'';'#10'end.');
  Check('interpolated: not closed', (Length(Errors) = 1) and (Errors[0].Line = 3) and Errors[0].Message.StartsWith('string'),
    Length(Errors).ToString);
  { endless nesting ends }
  var Deep := '';
  for var I := 1 to 20000 do
    Deep := Deep + '$''{';
  Check('interpolated: nested without an end', Tokenize(Deep) <> nil);
{$IFNDEF OLDREADER}
  { the parts, each at its place }
  const Whole = 'X := $''a {Name} {{ {F(''}'', $''{Inner:0.0}'')}''; Y';
  var Parts := '';
  var InPlace := True;
  for var Token in Tokenize(Whole, True) do
  begin
    if Token.Kind = tkEnd then
      Break;
    Parts := Parts + Token.Text + '|';
    var There := Copy(Whole, Token.Offset + 1, Length(Token.Text));
    InPlace := InPlace and (Token.Column = Token.Offset + 1) and ((There = Token.Text) or (There = '{') and (Token.Text = '(') or
      (There = '}') and (Token.Text = ')'));
  end;
  Check('interpolated: its parts', Parts = 'X|:=|$''a |(|Name|)| {{ |(|F|(|''}''|,|$''|(|Inner|:0.0|)|''|)|)|''|;|Y|', Parts);
  Check('interpolated: the places of its parts', InPlace);
  var Lines := Tokenize('X := $''{A'#10'  + B} c'' + D', True);
  Check('interpolated: parts over lines', (Lines[6].Text = 'B') and (Lines[6].Line = 2) and (Lines[6].Column = 5) and
    (Lines[10].Text = 'D') and (Lines[10].Line = 2) and (Lines[10].Column = 13), Lines[6].Text + Lines[10].Text);

  Check('blocks closed', BlocksClosed('unit U;'#10'interface'#10'type'#10'  EOne = class(Exception);'#10'  TBox<T: record> = class'#10 +
    '  end;'#10'implementation'#10'function F: Integer;'#10'begin'#10'  Result := if A then B else try C except 1;'#10 +
    '  Result := case A of 1: 2; else 3;'#10'end;'#10'end.'));
  Check('blocks closed: one is not', not BlocksClosed('unit U;'#10'interface'#10'implementation'#10'procedure P;'#10'begin'#10 +
    '  if A then'#10'  begin'#10'end;'#10'end.'));
  Check('blocks closed: an end too many leaves none open', BlocksClosed('program P;'#10'begin'#10'end;'#10'end;'#10'end.'));
{$ENDIF}
end;

{ sources that compile and were once told as mistakes: expressions with no end in a branch, types }
procedure TestBlocks;
begin
  var InBody := procedure(const AStatements: string)
    begin
      var Source := 'program P;'#10'begin'#10'  ' + AStatements + #10'end.';
      var Errors := QuickSyntaxErrors(Source);
      Check('blocks: ' + AStatements, Errors = nil, if Errors <> nil then Format('%d %s', [Errors[0].Line, Errors[0].Message]) else '');
    end;
  InBody('X := if A then B else case C of 1: 2; else 3;');
  InBody('X := if A then case C of 1: 2; else 3 else 4;');
  InBody('X := if A then B else if D then 1 else case C of 1: 2; else 3;');
  InBody('X := if A then B else try C except D;');
  InBody('X := if A then try C except D else 1;');
  InBody('X := case A of 1: case B of 1: 2; else 3; else 4;');
  InBody('X := case A of 1: 2; else case B of 1: 2; else 3;');
  InBody('X := try A except case B of 1: 2; else 3;');
  InBody('F(if A then B else case C of 1: 2; else 3);');
  { statements with their own end, in the same places }
  InBody('if A then B else case C of 1: D; else E; end;');
  InBody('if A then case C of 1: D; end else if B then case C of 1: D; end else case C of 1: D; else E; end;');
  InBody('if A then X := 1 else try B; finally C; end;');
  InBody('case A of 1: case B of 1: C; end; 2: try D; except E; end; else case B of 1: C; end; end;');
  InBody('if A then X := case C of 1: 2; else 3 else case C of 1: D; end;');
  InBody('try case A of 1: B; end; finally C; end;');
  InBody('X := 1; Union := 2; if Union = 3 then Union.Go;');
  for var Heading in ['program $(Name);', 'program A.B;', 'program P(Input, Output);', '{$APPTYPE GUI}'#10'program A.B;', 'Typed program P;', 'type'#10'  TA = class'#10'  end;'#10'var'#10'  A: TA;'] do
  begin
    var Errors := QuickSyntaxErrors(Heading + #10'begin'#10'  Go;'#10'end.');
    Check('blocks: ' + Heading.Replace(#10, ' '), Errors = nil, if Errors <> nil then Errors[0].Message else '');
  end;

  const Types = 'unit U;'#10#10'interface'#10#10'type'#10'  TBox<T: record> = class'#10'    Value: T;'#10'  end;'#10#10 +
    '  TTwo<T: record; U: class> = class'#10'  end;'#10#10'  TPair<A>=class'#10'    Left: A;'#10'  end;'#10#10 +
    '  TSealed = class sealed(TObject)'#10'  end;'#10#10'  TMixed = record'#10'    Kind: Integer;'#10'    union'#10 +
    '      Whole: Cardinal;'#10'      record'#10'        Low, High: Word;'#10'      end;'#10'    end;'#10'    Last: Byte;'#10'  end;'#10#10 +
    'implementation'#10#10'procedure Go;'#10'begin'#10'  A;'#10'end;'#10#10'end.'#10;
  var Errors := QuickSyntaxErrors(Types);
  Check('blocks: types', Errors = nil, if Errors <> nil then Format('%d %s', [Errors[0].Line, Errors[0].Message]) else '');
  var Formatted := FormatPascal(Types).Replace(#13#10, #10);
  Check('blocks: types formatted', Formatted = Types, Formatted);
  var Outline := ParseOutline(Types);
  try
    var Found := '';
    for var Node in Outline.Types do
      Found := Found + Node.Name + '(' + KindsOf(Node) + ')';
    Check('outline: type parameters, union', Found = 'TBox<T:record>(Value)TTwo<T:record;U:class>()TPair<A>(Left)TSealed()TMixed(Kind Whole Low High Last)', Found);
  finally
    Outline.Free;
  end;
  { the last field without its semicolon }
  Outline := ParseOutline('unit U; interface type TOne = record A: Integer; B: Integer end; TTwo = record C: Integer; end; ' +
    'TThree = record case Integer of 0: (D: Byte) end; TFour = class E: Byte end; implementation end.');
  try
    var Found := '';
    for var Node in Outline.Types do
      Found := Found + Node.Name + '(' + KindsOf(Node) + ')';
    Check('outline: a last field without a semicolon', Found = 'TOne(A B)TTwo(C)TThree(D)TFour(E)', Found);
  finally
    Outline.Free;
  end;
  { a comparison stays one }
  var Tokens := Tokenize('if A>=B then');
  Check('lexer: >=', Tokens[2].Text = '>=', Tokens[2].Text);
end;

begin
  TestActiveBranches;
  if (ParamCount = 2) and (ParamStr(1) = '--scopes') then
  begin
    ScanScopes(ParamStr(2));
    Exit;
  end;
  { --types <file>: the outline's types with their lines }
  if (ParamCount = 2) and (ParamStr(1) = '--types') then
  begin
    var One := ParseOutline(TFile.ReadAllText(ParamStr(2), TEncoding.UTF8));
    try
      for var Node in One.Types do
        WriteLn(Node.Line, ': ', Node.Name, ' ', Ord(Node.Kind), ' ', Node.Detail);
    finally
      One.Free;
    end;
    Exit;
  end;
  if (ParamCount = 2) and (ParamStr(1) = '--scan') then
  begin
    Scan(ParamStr(2));
    Exit;
  end;
  { the lexer }
  var Tokens := Tokenize('x := $''a {b} c'' + #13#10''d'' + 1.5e-3 + $FF + %101 + &17 + 1..2; // c' + sLineBreak +
    '{$IFDEF A} (* c *) &begin');
  var Kinds := '';
  for var Token in Tokens do
    Kinds := Kinds + Ord(Token.Kind).ToString;
  Check('lexer: kinds', Kinds = '032323131313131313405', Kinds);
  Check('lexer: interpolated string', Tokens[2].Text = '$''a {b} c''', Tokens[2].Text);
  Check('lexer: char codes joined', Tokens[4].Text = '#13#10''d''', Tokens[4].Text);
  Check('lexer: a range is not a fraction', (Tokens[14].Text = '1') and (Tokens[15].Text = '..'), Tokens[14].Text + Tokens[15].Text);
  Check('lexer: &keyword, places', (Tokens[High(Tokens) - 1].Text = 'begin') and (Tokens[High(Tokens) - 1].Line = 2) and
    (Tokens[0].Column = 1) and (Tokens[1].Column = 3), Format('%s %d', [Tokens[High(Tokens) - 1].Text, Tokens[High(Tokens) - 1].Line]));

  { the outline }
  var Outline := ParseOutline(SampleUnit);
  try
    Check('unit name', (Outline.UnitName = 'Sample.Customers') and (Outline.UnitKind = 'unit'), Outline.UnitName);
    Check('uses', string.Join(',', Outline.UsedUnits) = 'SysUtils,Classes,Extra,Data.Window,Math', string.Join(',', Outline.UsedUnits));
    var Kind := Outline.FindType('TKind');
    Check('enum', Assigned(Kind) and (Kind.Kind = okEnum) and (KindsOf(Kind) = 'kNone kPerson kCompany'),
      if Assigned(Kind) then KindsOf(Kind) else 'missing');
    var Callback := Outline.FindType('TCallback');
    Check('routine type', Assigned(Callback) and (Callback.Kind = okRoutineType), '');
    var Ids := Outline.FindType('TIds');
    Check('alias', Assigned(Ids) and (Ids.Kind = okTypeAlias) and (Ids.Detail = 'TArray<Integer>'), if Assigned(Ids) then Ids.Detail else '');
    var Customer := Outline.FindType('TCustomer');
    Check('class', Assigned(Customer) and (Customer.Kind = okClass) and (Customer.Detail = 'class(TPersistent)') and
      (Customer.Line = 15), if Assigned(Customer) then Customer.Detail + ' ' + Customer.Line.ToString else 'missing');
    if Assigned(Customer) then
    begin
      Check('class members', KindsOf(Customer) = 'FName FAge FScore TNote GetLabel Create Destroy Make Save Name Labels Age',
        KindsOf(Customer));
      var Age := Customer.Find('FAge', okField);
      Check('field, visibility', Assigned(Age) and (Age.Detail = 'Integer') and (Age.Visibility = vStrictPrivate), '');
      var Create := Customer.Find('Create', okMethod);
      Check('method signature', Assigned(Create) and (Create.Detail = '(const AName: string; AAge: Integer = 0)') and
        (Create.Visibility = vPublic), if Assigned(Create) then Create.Detail else '');
      var Make := Customer.Find('Make', okMethod);
      Check('class method', Assigned(Make) and Make.IsClassMember and (Make.Detail = ': TCustomer'), if Assigned(Make) then Make.Detail else '');
      var NameProperty := Customer.Find('Name', okProperty);
      var AgeProperty := Customer.Find('Age', okProperty);
      Check('properties', Assigned(NameProperty) and (NameProperty.Detail = 'string') and Assigned(AgeProperty) and
        (AgeProperty.Visibility = vPublished) and (AgeProperty.Detail = 'Integer'),
        if Assigned(NameProperty) then NameProperty.Detail else '');
      Check('class end', Customer.EndLine = 34, Customer.EndLine.ToString);
    end;
    var Note := Outline.FindType('TNote');
    Check('nested type', Assigned(Note) and (Note.Kind = okRecord) and (KindsOf(Note) = 'Text'), '');
    var Point := Outline.FindType('TPoint3');
    Check('packed record with a variant', Assigned(Point) and (KindsOf(Point) = 'X Y Z Raw'), if Assigned(Point) then KindsOf(Point) else '');
    var Store := Outline.FindType('IStore');
    Check('interface', Assigned(Store) and (Store.Kind = okInterface) and (KindsOf(Store) = 'Count'), '');
    var List := Outline.FindType('TList<T>');
    Check('generic by its name', (Outline.FindDeclared('TList') = List) and (Outline.FindDeclared('tlist<Integer>') = List) and
      (Outline.FindDeclared('TList<K, V>') = nil) and (Outline.FindType('TList') = nil), 'FindDeclared');
    Check('generic class', Assigned(List) and (KindsOf(List) = 'Add'), '');
    var Declarations := '';
    var Routines := '';
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Node := Outline.Root[Index];
      if Node.Kind in [okConst, okVar, okResourceString] then
        Declarations := Declarations + Node.Name + ' ';
      if Node.Kind = okRoutine then
        Routines := Routines + Node.Name + (if Node.InImplementation then '* ' else ' ');
    end;
    Check('const, resourcestring, var', Trim(Declarations) = 'MaxAge Names SHello Default', Declarations);
    Check('routines and bodies', Trim(Routines) = 'Greeting TCustomer.Create* TCustomer.Destroy* TCustomer.Make* TCustomer.GetLabel* Greeting* TList<T>.Add*',
      Routines);
  finally
    Outline.Free;
  end;

  { a half-typed unit still has an outline }
  var Broken := ParseOutline('unit B; interface type TA = class procedure X( ; property ; TB = record F: Integer; end;' +
    ' implementation procedure Y; begin if then end;');
  try
    var BrokenRoutines := '';
    for var Index := 0 to Broken.Root.Count - 1 do
      if Broken.Root[Index].Kind = okRoutine then
        BrokenRoutines := BrokenRoutines + Broken.Root[Index].Name;
    var Dump := '';
    for var Index := 0 to Broken.Root.Count - 1 do
      Dump := Dump + Ord(Broken.Root[Index].Kind).ToString + ':' + Broken.Root[Index].Name + '[' + KindsOf(Broken.Root[Index]) + '] ';
    Check('broken text', Assigned(Broken.FindType('TA')) and (BrokenRoutines = 'Y'), Dump);
  finally
    Broken.Free;
  end;

  { a case expression has no end, a body's begin may be in an included file, directives may come before "unit" }
  var Ends := ParseOutline('{$H+}'#10'unit E;'#10'interface'#10'function D: Integer; inline;'#10'implementation'#10 +
    'function A: Integer;'#10'begin'#10'  Result := case B of 1: 2; else 3;'#10'end;'#10'function C: Integer;'#10'{$I c.inc}'#10'end;'#10 +
    'function D: Integer;'#10'begin'#10'  case B of 1: Exit(case C of 1: 2; else 3); end;'#10'end;'#10'end.');
  try
    var Ranges := '';
    for var Index := 0 to Ends.Root.Count - 1 do
      if Ends.Root[Index].Kind = okRoutine then
        Ranges := Ranges + Format('%s %d-%d ', [Ends.Root[Index].Name, Ends.Root[Index].Line, Ends.Root[Index].EndLine]);
    Check('routines end where they end', Trim(Ranges) = 'D 4-4 A 6-9 C 10-12 D 13-16', Ranges);
  finally
    Ends.Free;
  end;

  { the cache: the same text is parsed once }
  var Cache := TOutlineCache.Create;
  try
    Cache.Outline('a.pas', SampleUnit);
    Cache.Outline('A.PAS', SampleUnit);
    Cache.Outline('a.pas', SampleUnit + ' ');
    Check('cache', Cache.Parses = 2, Cache.Parses.ToString);
  finally
    Cache.Free;
  end;

  { speed: a big text }
  var Big := TStringBuilder.Create;
  try
    for var Copy := 1 to 50 do
      Big.Append(SampleUnit.Replace('unit Sample.Customers;', '').Replace('end.', ''));
    var Started := Now;
    var Large := ParseOutline('unit Big;' + Big.ToString + 'end.');
    var Elapsed := (Now - Started) * MSecsPerDay;
    try
      Check(Format('speed: %d lines in %.0f ms', [Big.ToString.CountChar(#10), Elapsed]), Elapsed < 2000, '');
    finally
      Large.Free;
    end;
  finally
    Big.Free;
  end;
  CheckNewSyntax;
  TestInterpolated;
  TestBlocks;
  CheckPropertyWords;
  CheckScopes;
  CheckJsonTypes;
  CheckSqlId;
  ExitCode := Failures;
end.
