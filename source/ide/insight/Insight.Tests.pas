unit Insight.Tests;

{ Unit tests in a unit's text: where they are (the editor's marks), a new one for a routine (the text to put in and
  where, nothing that is there changed), and the rows of [TestData] as cells. Text in, text out: no editor here. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Lexer, Insight.Outline;
{$ENDREGION}

type
  TTestPlaceKind = (tpClass, tpMethod, tpRow);

  { a line that is a test: a class of them, a method - where it is declared and where its body is - or a row of its
    data. Line from 1; Row from 1, as the runner counts (Method[2]) }
  TTestPlace = record
    Kind: TTestPlaceKind;
    Line: Integer;
    TestClass, Method: string;
    Row: Integer;
    IsBody: Boolean;
    { Class, Class.Method or Class.Method[2]: what --only takes }
    function FullName: string;
  end;

{ the tests in AText. AKnown: names of test classes the text does not tell (their base class is elsewhere) }
function TestPlacesOf(const AText: string; const AKnown: TArray<string> = nil): TArray<TTestPlace>;

type
  TTestedParameter = record
    Name, TypeName: string;
    { var, out, const or '' }
    Modifier: string;
    HasDefault: Boolean;
  end;

  { a routine, as a test calls it }
  TTestedRoutine = record
    UnitName: string;
    { '' a routine of the unit }
    ClassTitle: string;
    Name: string;
    Parameters: TArray<TTestedParameter>;
    { '' a procedure }
    ResultType: string;
    { a class method; a method of a record }
    IsClassMember, IsRecord: Boolean;
    { what its class is made with }
    MadeWith: TArray<TTestedParameter>;
    { its values can stand in a row of [TestData] }
    function IsSimple: Boolean;
  end;

{ the parameters in an outline's Detail, "(A, B: Integer; const C: string = 'x'): Boolean" }
function ParametersOf(const ADetail: string; out AResultType: string): TArray<TTestedParameter>;
{ the routine declared or implemented at ALine (from 1) of a unit; False: none a test can call. AIsHidden: there is one,
  which nobody outside the unit sees }
function TestedRoutineAt(AOutline: TOutline; ALine: Integer; out ARoutine: TTestedRoutine; out AIsHidden: Boolean): Boolean;

type
  { text to put before a line (from 1) }
  TTestInsert = record
    Line: Integer;
    Text: string;
  end;

  TNewTest = record
    { from the last line to the first: each stays right when those before it are done }
    Inserts: TArray<TTestInsert>;
    TestClass, Method: string;
    { what is to be written yet, in the text with the inserts done: from 1 }
    Line, Column, Length: Integer;
  end;

{ the name of the class of tests for a routine: TPrice -> TPriceTests, the unit Prices -> TPricesTests }
function TestClassFor(const ARoutine: TTestedRoutine): string;
{ an empty unit of tests }
function TestUnitText(const AUnitName: string): string;
{ a test for ARoutine in a unit of tests; AWithData: its values in rows. The class made when it is not there }
function NewTestFor(const AText: string; const ARoutine: TTestedRoutine; AWithData: Boolean): TNewTest;
function WithInserts(const AText: string; const AInserts: TArray<TTestInsert>): string;
{ RegisterTests([AClass]) at the end of the unit's initialization, which is made when there is none }
function RegistrationFor(const AText, AClass: string): TTestInsert;

type
  { a value in a row of [TestData]: its columns, from 1, the last one not in it }
  TDataCell = record
    First, After: Integer;
  end;

{ the cells of a line that is a row of [TestData]; nil: it is none }
function DataCellsOf(const ALine: string): TArray<TDataCell>;
{ rows one under another, their cells in columns; lines that are no row stay }
function AlignedRows(const ALines: TArray<string>): TArray<string>;

{ a value a check told ("abc\n", 42, true) as Pascal has it; '' it cannot be written: an object, an array, a text cut
  short }
function PascalValue(const AValue: string; AIsText: Boolean): string;
{ the columns (from 1) of the first argument of Check.Equal or Check.Near in ALine; False: none on that line }
function ExpectedIn(const ALine: string; out AFirst, AAfter: Integer): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.Math, Insight.Syntax;
{$ENDREGION}

const
  TestMarks = '|test|testattribute|testdata|testdataattribute|testdatafrom|testdatafromattribute|testdatafile|testdatafileattribute|';
  SectionWords = '|private|protected|public|published|';

function TTestPlace.FullName: string;
begin
  Result := TestClass;
  if Method <> '' then
    Result := Result + '.' + Method;
  if Row > 0 then
    Result := Result + '[' + IntToStr(Row) + ']';
end;

function IsNameIn(const AName: string; const ANames: TArray<string>): Boolean;
begin
  Result := False;
  for var Name in ANames do
    if SameText(Name, AName) then
      Exit(True);
end;

{ ---- where the tests are ---- }

type
  TPlaceFinder = class
  private
    FTokens: TArray<TToken>;
    FPlaces: TArray<TTestPlace>;
    { the classes whose published methods are tests, whatever stands before them }
    FTestCases: TArray<string>;
    FClasses, FMethods: TArray<string>;
    function Word(AIndex: Integer; const AWord: string): Boolean;
    function Lower(AIndex: Integer): string;
    function IsTypeStart(AIndex: Integer): Boolean;
    procedure Add(AKind: TTestPlaceKind; ALine: Integer; const AClass, AMethod: string; ARow: Integer; AIsBody: Boolean);
    function TakeClass(AName, AClassWord: Integer): Integer;
    procedure TakeBodies(AFrom: Integer);
  end;

function TPlaceFinder.Word(AIndex: Integer; const AWord: string): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < Length(FTokens)) and FTokens[AIndex].IsWord(AWord);
end;

function TPlaceFinder.Lower(AIndex: Integer): string;
begin
  Result := if (AIndex >= 0) and (AIndex < Length(FTokens)) then FTokens[AIndex].Lower else '';
end;

procedure TPlaceFinder.Add(AKind: TTestPlaceKind; ALine: Integer; const AClass, AMethod: string; ARow: Integer;
  AIsBody: Boolean);
begin
  var Place: TTestPlace;
  Place.Kind := AKind;
  Place.Line := ALine;
  Place.TestClass := AClass;
  Place.Method := AMethod;
  Place.Row := ARow;
  Place.IsBody := AIsBody;
  FPlaces := FPlaces + [Place];
end;

{ a type inside the class: it has an end of its own }
function TPlaceFinder.IsTypeStart(AIndex: Integer): Boolean;
begin
  Result := Word(AIndex - 1, '=') and (Word(AIndex, 'record') or Word(AIndex, 'object') or
    ((Word(AIndex, 'class') or Word(AIndex, 'interface')) and not Word(AIndex + 1, ';') and not Word(AIndex + 1, 'of')));
end;

{ the class named at AName, its "class" at AClassWord; the token after its end }
function TPlaceFinder.TakeClass(AName, AClassWord: Integer): Integer;
begin
  var Title := FTokens[AName].Text;
  var HasMark := False;
  var Before := AName - 1;
  while Word(Before, ']') do
  begin
    while (Before >= 0) and not Word(Before, '[') do
    begin
      HasMark := HasMark or Word(Before, 'tests') or Word(Before, 'testsattribute');
      Dec(Before);
    end;
    Dec(Before);
  end;

  var Index := AClassWord + 1;
  if Word(Index, 'abstract') or Word(Index, 'sealed') then
    Inc(Index);
  var IsTestCase := IsNameIn(Title, FTestCases);
  if Word(Index, '(') then
  begin
    IsTestCase := IsTestCase or Lower(Index + 1).EndsWith('testcase') or IsNameIn(Lower(Index + 1), FTestCases);
    while (Index < Length(FTokens)) and not Word(Index, ')') do
      Inc(Index);
    Inc(Index);
    { TNew = class(TOld); }
    if Word(Index, ';') then
      Exit(Index);
  end;
  if IsTestCase then
    FTestCases := FTestCases + [Title];

  var KnownPlaces := Length(FPlaces);
  Add(tpClass, FTokens[AName].Line, Title, '', 0, False);
  var Section := 'published';
  var IsTest := False;
  var RowLines: TArray<Integer> := nil;
  while (Index < Length(FTokens)) and not Word(Index, 'end') do
  begin
    if IsTypeStart(Index) then
    begin
      while (Index < Length(FTokens)) and not Word(Index, 'end') do
        Inc(Index);
      Inc(Index);
      Continue;
    end;
    if SectionWords.Contains('|' + Lower(Index) + '|') and not Word(Index + 1, ':') and not Word(Index + 1, ',') then
      Section := Lower(Index)
    else if Word(Index, '[') and ('|;|]|)|class|' + SectionWords.Substring(1)).Contains('|' + Lower(Index - 1) + '|') then
    begin
      var Depth := 0;
      while Index < Length(FTokens) do
      begin
        if Word(Index, '[') or Word(Index, '(') then
          Inc(Depth)
        else if Word(Index, ']') or Word(Index, ')') then
          Dec(Depth);
        if (Depth = 1) and (Word(Index - 1, '[') or Word(Index - 1, ',')) and TestMarks.Contains('|' + Lower(Index) + '|') then
        begin
          IsTest := True;
          if Word(Index, 'testdata') or Word(Index, 'testdataattribute') then
            RowLines := RowLines + [FTokens[Index].Line];
        end;
        if Depth = 0 then
          Break;
        Inc(Index);
      end;
    end
    else if Word(Index, 'procedure') or Word(Index, 'function') or Word(Index, 'constructor') or Word(Index, 'destructor') then
    begin
      if not Word(Index - 1, ':') and not Word(Index - 1, '=') and not Word(Index - 1, 'to') then
      begin
        var Name := Index + 1;
        if (IsTest and (Section <> 'private') and (Section <> 'protected')) or
          (IsTestCase and (Section = 'published') and Word(Index, 'procedure') and not Word(Index - 1, 'class') and Word(Name + 1, ';')) then
        begin
          for var I := 0 to High(RowLines) do
            Add(tpRow, RowLines[I], Title, FTokens[Name].Text, I + 1, False);
          Add(tpMethod, FTokens[Name].Line, Title, FTokens[Name].Text, 0, False);
          FMethods := FMethods + [Title + '.' + FTokens[Name].Text];
        end;
        IsTest := False;
        RowLines := nil;
      end;
      { past the heading: its parameters have semicolons too }
      var Parens := 0;
      while (Index < Length(FTokens)) and not (Word(Index, ';') and (Parens = 0)) do
      begin
        if Word(Index, '(') then
          Inc(Parens)
        else if Word(Index, ')') then
          Dec(Parens);
        Inc(Index);
      end;
    end
    else if Word(Index, ';') then
    begin
      IsTest := False;
      RowLines := nil;
    end;
    Inc(Index);
  end;

  { a class of something else }
  if not HasMark and (Length(FPlaces) = KnownPlaces + 1) then
    SetLength(FPlaces, KnownPlaces)
  else
    FClasses := FClasses + [Title];
  Result := Index;
end;

{ procedure TPriceTests.Discount in the implementation }
procedure TPlaceFinder.TakeBodies(AFrom: Integer);
begin
  for var I := AFrom to High(FTokens) - 3 do
    if (Word(I, 'procedure') or Word(I, 'function')) and Word(I + 2, '.') and (FTokens[I + 1].Kind = tkIdentifier) and
      IsNameIn(FTokens[I + 1].Text + '.' + FTokens[I + 3].Text, FMethods) then
      Add(tpMethod, FTokens[I].Line, FTokens[I + 1].Text, FTokens[I + 3].Text, 0, True);
end;

function TestPlacesOf(const AText: string; const AKnown: TArray<string>): TArray<TTestPlace>;
begin
  Result := nil;
  { most units have none: not looked at any closer }
  var Small := AText.ToLower;
  if not Small.Contains('[test') and not Small.Contains('testcase') and (AKnown = nil) then
    Exit;
  var Finder := autofree TPlaceFinder.Create;
  Finder.FTokens := ActiveBranches(Tokenize(AText));
  var Count := 0;
  for var I := 0 to High(Finder.FTokens) do
    if Finder.FTokens[I].Kind <> tkDirective then
    begin
      Finder.FTokens[Count] := Finder.FTokens[I];
      Inc(Count);
    end;
  SetLength(Finder.FTokens, Count);
  Finder.FTestCases := Copy(AKnown);
  var Index := 0;
  var BodiesFrom := 0;
  while Index < Length(Finder.FTokens) do
  begin
    if Finder.Word(Index, 'implementation') then
      BodiesFrom := Index;
    if (Finder.FTokens[Index].Kind = tkIdentifier) and Finder.Word(Index + 1, '=') and Finder.Word(Index + 2, 'class') and
      not Finder.Word(Index + 3, ';') and not Finder.Word(Index + 3, 'of') then
      Index := Finder.TakeClass(Index, Index + 2)
    else
      Inc(Index);
  end;
  Finder.TakeBodies(BodiesFrom);
  Result := Finder.FPlaces;
end;

{ ---- the routine to test ---- }

{ AText cut at ASeparator, not inside brackets or quotes }
function CutAt(const AText: string; ASeparator: Char): TArray<string>;
begin
  Result := nil;
  var Depth := 0;
  var InText := False;
  var First := 1;
  for var I := 1 to Length(AText) do
  begin
    var Letter := AText[I];
    if Letter = '''' then
      InText := not InText
    else if InText then
      Continue
    else if CharInSet(Letter, ['(', '[', '<']) then
      Inc(Depth)
    else if CharInSet(Letter, [')', ']', '>']) then
      Dec(Depth)
    else if (Letter = ASeparator) and (Depth = 0) then
    begin
      Result := Result + [Copy(AText, First, I - First)];
      First := I + 1;
    end;
  end;
  if Trim(Copy(AText, First, MaxInt)) <> '' then
    Result := Result + [Copy(AText, First, MaxInt)];
end;

function ParametersOf(const ADetail: string; out AResultType: string): TArray<TTestedParameter>;
begin
  Result := nil;
  AResultType := '';
  var Rest := Trim(ADetail);
  var Inside := '';
  if Rest.StartsWith('(') then
  begin
    var Depth := 0;
    var InText := False;
    for var I := 1 to Length(Rest) do
    begin
      if Rest[I] = '''' then
        InText := not InText;
      if InText then
        Continue;
      if Rest[I] = '(' then
        Inc(Depth)
      else if Rest[I] = ')' then
        Dec(Depth);
      if Depth = 0 then
      begin
        Inside := Copy(Rest, 2, I - 2);
        Rest := Trim(Copy(Rest, I + 1, MaxInt));
        Break;
      end;
    end;
  end;
  if Rest.StartsWith(':') then
    AResultType := Trim(Trim(Copy(Rest, 2, MaxInt)).Split([';'])[0]);

  for var Group in CutAt(Inside, ';') do
  begin
    var Parameter := Default(TTestedParameter);
    var Text := Trim(Group);
    { [ref] const }
    if Text.StartsWith('[') then
      Text := Trim(Copy(Text, Pos(']', Text) + 1, MaxInt));
    for var Modifier in ['const', 'var', 'out', 'constref'] do
      if Text.ToLower.StartsWith(Modifier + ' ') then
      begin
        Parameter.Modifier := Modifier;
        Text := Trim(Copy(Text, Length(Modifier) + 2, MaxInt));
        Break;
      end;
    var Colon := Pos(':', Text);
    var Names := if Colon > 0 then Copy(Text, 1, Colon - 1) else Text;
    if Colon > 0 then
    begin
      var Parts := CutAt(Copy(Text, Colon + 1, MaxInt), '=');
      if Length(Parts) > 0 then
        Parameter.TypeName := Trim(Parts[0]);
      Parameter.HasDefault := Length(Parts) > 1;
    end;
    for var Name in Names.Split([',']) do
    begin
      Parameter.Name := Trim(Name);
      Result := Result + [Parameter];
    end;
  end;
end;

type
  TValueKind = (vkInteger, vkText, vkLogical, vkFloat, vkCurrency, vkOther);

function KindOfType(const ATypeName: string): TValueKind;
begin
  var Name := '|' + ATypeName.ToLower.Replace('system.', '') + '|';
  if '|integer|cardinal|int64|uint64|byte|word|shortint|smallint|longint|longword|nativeint|nativeuint|dword|int32|uint32|int8|uint8|int16|uint16|'.Contains(Name) then
    Result := vkInteger
  else if '|string|unicodestring|widestring|ansistring|utf8string|char|widechar|'.Contains(Name) then
    Result := vkText
  else if '|boolean|bool|'.Contains(Name) then
    Result := vkLogical
  else if '|double|single|extended|real|'.Contains(Name) then
    Result := vkFloat
  else if '|currency|'.Contains(Name) then
    Result := vkCurrency
  else
    Result := vkOther;
end;

function TTestedRoutine.IsSimple: Boolean;
begin
  Result := (ResultType <> '') and (KindOfType(ResultType) <> vkOther) and (Length(Parameters) > 0) and
    (Length(Parameters) <= 7);
  for var Parameter in Parameters do
    Result := Result and (KindOfType(Parameter.TypeName) <> vkOther) and (Parameter.Modifier <> 'var') and
      (Parameter.Modifier <> 'out');
end;

function TestedRoutineAt(AOutline: TOutline; ALine: Integer; out ARoutine: TTestedRoutine; out AIsHidden: Boolean): Boolean;
begin
  Result := False;
  AIsHidden := False;
  ARoutine := Default(TTestedRoutine);
  { the declaration, or the body the line is in }
  var Found: TOutlineNode := nil;
  for var TypeNode in AOutline.Types do
    for var I := 0 to TypeNode.Count - 1 do
      if (TypeNode[I].Kind = okMethod) and (TypeNode[I].Line = ALine) then
        Found := TypeNode[I];
  var FullName := '';
  if Found = nil then
    for var I := 0 to AOutline.Root.Count - 1 do
    begin
      var Node := AOutline.Root[I];
      if (Node.Kind = okRoutine) and (Node.Line <= ALine) and (Max(Node.EndLine, Node.Line) >= ALine) then
      begin
        Found := Node;
        FullName := Node.Name;
      end;
    end;
  if Found = nil then
    Exit;

  ARoutine.UnitName := AOutline.UnitName;
  var Owner: TOutlineNode := nil;
  var Dot := FullName.LastIndexOf('.');
  if Dot > 0 then
  begin
    Owner := AOutline.FindType(FullName.Substring(0, Dot).Split(['<'])[0]);
    if Owner = nil then
      Exit;
    { the body's heading may leave the parameters out: the declaration has them. Overloads by their parameters }
    var Body := Found;
    Found := nil;
    for var I := 0 to Owner.Count - 1 do
      if (Owner[I].Kind = okMethod) and SameText(Owner[I].Name, FullName.Substring(Dot + 1)) and
        ((Found = nil) or SameText(Owner[I].Detail.Replace(' ', ''), Body.Detail.Replace(' ', ''))) then
        Found := Owner[I];
    if Found = nil then
      Exit;
  end
  else if Found.Kind = okMethod then
    Owner := Found.Parent;

  if Assigned(Owner) then
  begin
    ARoutine.ClassTitle := Owner.Name;
    AIsHidden := not (Found.Visibility in [vNone, vPublic, vPublished]) or SameText(Found.Name, 'Create') or
      SameText(Found.Name, 'Destroy') or not (Owner.Kind in [okClass, okRecord]);
  end
  else
  begin
    { only what its interface declares }
    AIsHidden := True;
    for var I := 0 to AOutline.Root.Count - 1 do
      if (AOutline.Root[I].Kind = okRoutine) and not AOutline.Root[I].InImplementation and
        SameText(AOutline.Root[I].Name, Found.Name) then
        AIsHidden := False;
  end;
  ARoutine.Name := Found.Name;
  ARoutine.IsClassMember := Found.IsClassMember;
  ARoutine.IsRecord := Assigned(Owner) and (Owner.Kind = okRecord);
  ARoutine.Parameters := ParametersOf(Found.Detail, ARoutine.ResultType);
  if Assigned(Owner) and (Owner.Kind = okClass) then
    for var I := 0 to Owner.Count - 1 do
      if (Owner[I].Kind = okMethod) and SameText(Owner[I].Name, 'Create') then
      begin
        var Ignored: string;
        ARoutine.MadeWith := ParametersOf(Owner[I].Detail, Ignored);
        Break;
      end;
  Result := not AIsHidden;
end;

{ ---- a new test ---- }

function TestClassFor(const ARoutine: TTestedRoutine): string;
begin
  var Name := ARoutine.ClassTitle;
  if Name = '' then
    Name := 'T' + ARoutine.UnitName.Replace('.', '')
  else if not Name.StartsWith('T') then
    Name := 'T' + Name;
  Result := Name + 'Tests';
end;

function TestUnitText(const AUnitName: string): string;
begin
  Result := string.Join(sLineBreak, ['unit ' + AUnitName + ';', '', 'interface', '', 'uses', '  System.SysUtils, LumiTests;', '',
    'implementation', '', 'end.', '']);
end;

{ something of the type to begin with }
function StartValue(const ATypeName: string): string;
begin
  case KindOfType(ATypeName) of
    vkInteger, vkFloat, vkCurrency:
      Result := '0';
    vkText:
      Result := if ATypeName.ToLower.EndsWith('char') then ''' ''' else '''''';
    vkLogical:
      Result := 'False';
  else
    Result := if ATypeName.ToLower.StartsWith('tarray<') or ATypeName.ToLower.StartsWith('array of') then '[]'
      else 'Default(' + ATypeName + ')';
  end;
end;

{ AParameter as the name of a variable: AText -> Text }
function PlainName(const AParameter: string): string;
begin
  Result := AParameter;
  if (Length(Result) > 1) and (Result[1] = 'A') and CharInSet(Result[2], ['A'..'Z']) then
    Delete(Result, 1, 1);
end;

{ the arguments of a call, the variables of var and out ones declared first }
function ArgumentsOf(const AParameters: TArray<TTestedParameter>; var ALines: TArray<string>): string;
begin
  Result := '';
  for var Parameter in AParameters do
  begin
    if Parameter.HasDefault then
      Break;
    var Value := StartValue(Parameter.TypeName);
    if (Parameter.Modifier = 'var') or (Parameter.Modifier = 'out') then
    begin
      Value := PlainName(Parameter.Name);
      ALines := ALines + [Format('  var %s: %s := %s;', [Value, Parameter.TypeName, StartValue(Parameter.TypeName)])];
    end;
    Result := Result + (if Result <> '' then ', ' else '') + Value;
  end;
end;

{ AIsTestCase: a TTestCase has a method Check of its own }
function BodyOf(const ARoutine: TTestedRoutine; AWithData, AIsTestCase: Boolean): TArray<string>;
begin
  Result := nil;
  var Target := '';
  if ARoutine.IsClassMember and (ARoutine.ClassTitle <> '') then
    Target := ARoutine.ClassTitle + '.'
  else if ARoutine.IsRecord then
  begin
    Result := [Format('  var Tested := Default(%s);', [ARoutine.ClassTitle])];
    Target := 'Tested.';
  end
  else if ARoutine.ClassTitle <> '' then
  begin
    var Made := ArgumentsOf(ARoutine.MadeWith, Result);
    Result := Result + [Format('  var Tested := autofree %s.Create%s;', [ARoutine.ClassTitle, if Made <> '' then '(' + Made + ')' else ''])];
    Target := 'Tested.';
  end
  else
    { the test has the routine's name: without its unit the test would call itself }
    Target := ARoutine.UnitName + '.';

  var Arguments := '';
  if AWithData then
  begin
    for var Parameter in ARoutine.Parameters do
      Arguments := Arguments + (if Arguments <> '' then ', ' else '') + Parameter.Name;
  end
  else
    Arguments := ArgumentsOf(ARoutine.Parameters, Result);
  var Call := Target + ARoutine.Name + (if Arguments <> '' then '(' + Arguments + ')' else '');
  if ARoutine.ResultType = '' then
    Exit(Result + ['  ' + Call + ';', '  Test.NotWritten;']);
  var Checks := if AIsTestCase then 'TCheck' else 'Check';
  var Expected := if AWithData then 'AExpected' else 'ToDo';
  case KindOfType(ARoutine.ResultType) of
    vkFloat:
      Result := Result + [Format('  %s.Near(%s, %s, 0.0001);', [Checks, Expected, Call])];
    vkOther:
      Result := Result + [Format('  %s.Equal<%s>(%s, %s);', [Checks, ARoutine.ResultType, Expected, Call])];
  else
    Result := Result + [Format('  %s.Equal(%s, %s);', [Checks, Expected, Call])];
  end;
end;

function LinesOf(const AText: string): TArray<string>;
begin
  Result := AText.Replace(#13#10, #10).Split([#10]);
end;

function WithInserts(const AText: string; const AInserts: TArray<TTestInsert>): string;
begin
  var Lines := autofree TStringList.Create;
  Lines.AddStrings(LinesOf(AText));
  for var Item in AInserts do
  begin
    var Added := LinesOf(Item.Text);
    for var I := High(Added) downto 0 do
      Lines.Insert(Item.Line - 1, Added[I]);
  end;
  Result := '';
  for var I := 0 to Lines.Count - 1 do
    Result := Result + (if I > 0 then sLineBreak else '') + Lines[I];
end;

function RegistrationFor(const AText, AClass: string): TTestInsert;
begin
  var InitializationLine := 0;
  var FinalizationLine := 0;
  var EndLine := Length(LinesOf(AText));
  var Tokens := ActiveBranches(Tokenize(AText));
  for var I := 0 to High(Tokens) do
    if Tokens[I].IsWord('initialization') then
      InitializationLine := Tokens[I].Line
    else if Tokens[I].IsWord('finalization') then
      FinalizationLine := Tokens[I].Line
    else if Tokens[I].IsWord('end') and (I < High(Tokens)) and Tokens[I + 1].IsWord('.') then
      EndLine := Tokens[I].Line;
  var IsBeforeFinalization := FinalizationLine > InitializationLine;
  Result.Line := if IsBeforeFinalization then FinalizationLine else EndLine;
  Result.Text := (if InitializationLine = 0 then 'initialization' + #10 else '') + Format('  RegisterTests([%s]);', [AClass]) +
    (if IsBeforeFinalization then #10 else '');
end;

function NewTestFor(const AText: string; const ARoutine: TTestedRoutine; AWithData: Boolean): TNewTest;
begin
  Result := Default(TNewTest);
  Result.TestClass := TestClassFor(ARoutine);
  var Outline := autofree ParseOutline(AText);
  var Lines := LinesOf(AText);
  var Tokens := ActiveBranches(Tokenize(AText));

  { the class: the one of that name, else one of the unit's whose name has the tested one's }
  var Owner := Outline.FindType(Result.TestClass);
  if Owner = nil then
    Owner := Outline.FindType(Result.TestClass.Substring(0, Result.TestClass.Length - 1));
  if Assigned(Owner) then
    Result.TestClass := Owner.Name;
  { fpcunit's way: published methods named Test... }
  var IsTestCase := Assigned(Owner) and Owner.Detail.ToLower.Replace(' ', '').Contains('testcase)');
  if IsTestCase then
    AWithData := False;

  { a name that is free }
  var Name := (if IsTestCase then 'Test' else '') + ARoutine.Name;
  var Number := 1;
  while Assigned(Owner) and Assigned(Owner.Find(if Number = 1 then Name else Name + IntToStr(Number), okMethod)) do
    Inc(Number);
  if Number > 1 then
    Name := Name + IntToStr(Number);
  Result.Method := Name;

  { the lines of the unit: where its implementation, initialization and end are }
  var ImplementationLine := 0;
  var InitializationLine := 0;
  var FinalizationLine := 0;
  var EndLine := Length(Lines);
  for var I := 0 to High(Tokens) do
    if Tokens[I].IsWord('implementation') and (ImplementationLine = 0) then
      ImplementationLine := Tokens[I].Line
    else if Tokens[I].IsWord('initialization') then
      InitializationLine := Tokens[I].Line
    else if Tokens[I].IsWord('finalization') then
      FinalizationLine := Tokens[I].Line
    else if Tokens[I].IsWord('end') and (I < High(Tokens)) and Tokens[I + 1].IsWord('.') then
      EndLine := Tokens[I].Line;

  { the registration, of a class that is new }
  if Owner = nil then
    Result.Inserts := [RegistrationFor(AText, Result.TestClass)];

  { the body, after the others }
  var Heading := '';
  if AWithData then
  begin
    for var Parameter in ARoutine.Parameters do
      Heading := Heading + (if Parameter.Modifier <> '' then Parameter.Modifier + ' ' else '') + Parameter.Name + ': ' +
        Parameter.TypeName + '; ';
    Heading := '(' + Heading + (if KindOfType(ARoutine.ResultType) = vkText then 'const ' else '') + 'AExpected: ' +
      ARoutine.ResultType + ')';
  end;
  var Body := BodyOf(ARoutine, AWithData, IsTestCase);
  var BodyInsert: TTestInsert;
  BodyInsert.Line := if InitializationLine > 0 then InitializationLine else if FinalizationLine > 0 then FinalizationLine else EndLine;
  BodyInsert.Text := string.Join(#10, [Format('procedure %s.%s%s;', [Result.TestClass, Name, Heading]), 'begin'] + Body +
    ['end;', '']);
  if (BodyInsert.Line > 1) and (Trim(Lines[BodyInsert.Line - 2]) <> '') then
    BodyInsert.Text := #10 + BodyInsert.Text;
  Result.Inserts := Result.Inserts + [BodyInsert];

  { the declaration, at the end of its class }
  var Declaration: TArray<string> := nil;
  if not IsTestCase then
    Declaration := ['    [Test]'];
  if AWithData then
  begin
    var Row := '';
    for var Parameter in ARoutine.Parameters do
      Row := Row + StartValue(Parameter.TypeName) + ', ';
    Declaration := ['    [TestData(' + Row + '''ToDo'')]'];
  end;
  Declaration := Declaration + [Format('    procedure %s%s;', [Name, Heading])];
  var DeclarationInsert: TTestInsert;
  if Assigned(Owner) then
  begin
    DeclarationInsert.Line := Owner.EndLine;
    var LastSection := vNone;
    for var I := 0 to Owner.Count - 1 do
      LastSection := Owner[I].Visibility;
    if IsTestCase and (LastSection <> vPublished) and (LastSection <> vNone) then
      Declaration := ['  published'] + Declaration
    else if not IsTestCase and (LastSection in [vPrivate, vStrictPrivate, vProtected, vStrictProtected]) then
      Declaration := ['  public'] + Declaration;
  end
  else
  begin
    DeclarationInsert.Line := ImplementationLine;
    { its own type section: what is before it may be a const }
    Declaration := ['type', '  [Tests]', Format('  %s = class', [Result.TestClass])] + Declaration + ['  end;', ''];
    if (ImplementationLine > 1) and (Trim(Lines[ImplementationLine - 2]) <> '') then
      Declaration := [''] + Declaration;
  end;
  DeclarationInsert.Text := string.Join(#10, Declaration);
  Result.Inserts := Result.Inserts + [DeclarationInsert];

  { what is to be written: the row, the expected value, or Test.NotWritten }
  var Whole := LinesOf(WithInserts(AText, Result.Inserts));
  var DeclarationLines := Length(Declaration);
  var FirstLine := if AWithData then DeclarationInsert.Line else BodyInsert.Line + DeclarationLines;
  for var I := FirstLine to Length(Whole) do
    if AWithData then
    begin
      { the first value: Tab goes to the next }
      var Cells := DataCellsOf(Whole[I - 1]);
      if Cells = nil then
        Continue;
      Result.Line := I;
      Result.Column := Cells[0].First;
      Result.Length := Cells[0].After - Cells[0].First;
      Break;
    end
    else
      for var Word in ['ToDo', 'Test.NotWritten;'] do
        if (Result.Line = 0) and (Pos(Word, Whole[I - 1]) > 0) then
        begin
          Result.Line := I;
          Result.Column := Pos(Word, Whole[I - 1]);
          Result.Length := Length(Word);
        end;
end;

{ ---- rows of data ---- }

function DataCellsOf(const ALine: string): TArray<TDataCell>;
begin
  Result := nil;
  var Small := ALine.ToLower;
  var Open := Pos('[testdata(', Small);
  if (Open = 0) or (Trim(Copy(ALine, 1, Open - 1)) <> '') then
    Exit;
  var Index := Open + Length('[testdata(');
  var Depth := 0;
  var InText := False;
  var Cell: TDataCell;
  Cell.First := Index;
  while Index <= Length(ALine) do
  begin
    var Letter := ALine[Index];
    if Letter = '''' then
      InText := not InText
    else if not InText then
      if CharInSet(Letter, ['(', '[']) then
        Inc(Depth)
      else if (Depth > 0) and CharInSet(Letter, [')', ']']) then
        Dec(Depth)
      else if (Depth = 0) and CharInSet(Letter, [',', ')']) then
      begin
        { without the blanks around it }
        Cell.After := Index;
        while (Cell.First < Cell.After) and (ALine[Cell.First] = ' ') do
          Inc(Cell.First);
        while (Cell.After > Cell.First) and (ALine[Cell.After - 1] = ' ') do
          Dec(Cell.After);
        Result := Result + [Cell];
        if Letter = ')' then
          Exit;
        Cell.First := Index + 1;
      end;
    Inc(Index);
  end;
  { not closed yet }
  Result := nil;
end;

function AlignedRows(const ALines: TArray<string>): TArray<string>;
begin
  Result := Copy(ALines);
  var Widths: TArray<Integer> := nil;
  for var Line in ALines do
  begin
    var Cells := DataCellsOf(Line);
    for var I := 0 to High(Cells) do
    begin
      if I > High(Widths) then
        Widths := Widths + [0];
      Widths[I] := Max(Widths[I], Cells[I].After - Cells[I].First);
    end;
  end;
  for var Number := 0 to High(ALines) do
  begin
    var Line := ALines[Number];
    var Cells := DataCellsOf(Line);
    if Length(Cells) < 2 then
      Continue;
    var Text := Copy(Line, 1, Pos('(', Line));
    for var I := 0 to High(Cells) do
    begin
      var Value := Copy(Line, Cells[I].First, Cells[I].After - Cells[I].First);
      { numbers under numbers: their last digits }
      var Room := StringOfChar(' ', Widths[I] - Length(Value));
      var IsNumber := (Value <> '') and CharInSet(Value[1], ['0'..'9', '-', '+', '$']);
      if I = High(Cells) then
        Text := Text + (if IsNumber then Room + Value else Value)
      else
        Text := Text + (if IsNumber then Room + Value + ', ' else Value + ', ' + Room);
    end;
    var Rest := Copy(Line, Cells[High(Cells)].After, MaxInt);
    Result[Number] := Text + TrimLeft(Rest);
  end;
end;

{ ---- expected values ---- }

function PascalValue(const AValue: string; AIsText: Boolean): string;
begin
  if AIsText then
  begin
    { what is no letter as #13 }
    Result := '';
    var InText := False;
    for var Letter in AValue do
      if Letter < ' ' then
      begin
        if InText then
          Result := Result + '''';
        InText := False;
        Result := Result + '#' + IntToStr(Ord(Letter));
      end
      else
      begin
        if not InText then
          Result := Result + '''';
        InText := True;
        Result := Result + (if Letter = '''' then '''''' else string(Letter));
      end;
    if InText then
      Result := Result + '''';
    if Result = '' then
      Result := '''''';
    { longer than a line takes }
    if Length(Result) > 100 then
      Result := '';
    Exit;
  end;
  Result := '';
  var Number: Double;
  if TryStrToFloat(AValue, Number, TFormatSettings.Invariant) then
    Exit(AValue);
  if SameText(AValue, 'true') then
    Exit('True');
  if SameText(AValue, 'false') then
    Exit('False');
  { an enumeration's name }
  if IsValidIdent(AValue) then
    Exit(AValue);
end;

function ExpectedIn(const ALine: string; out AFirst, AAfter: Integer): Boolean;
begin
  Result := False;
  var Tokens := Tokenize(ALine);
  for var I := 0 to High(Tokens) - 3 do
    if Tokens[I].IsWord('check') and Tokens[I + 1].IsWord('.') and (Tokens[I + 2].IsWord('equal') or Tokens[I + 2].IsWord('near')) then
    begin
      var Index := I + 3;
      { Equal<TColor>( }
      while (Index < High(Tokens)) and not Tokens[Index].IsWord('(') do
        Inc(Index);
      Inc(Index);
      if Index >= High(Tokens) then
        Exit;
      AFirst := Tokens[Index].Column;
      var Depth := 0;
      while Index < High(Tokens) do
      begin
        if Tokens[Index].IsWord('(') or Tokens[Index].IsWord('[') then
          Inc(Depth)
        else if Tokens[Index].IsWord(')') or Tokens[Index].IsWord(']') then
          Dec(Depth);
        if Depth < 0 then
          Exit;
        if (Depth = 0) and Tokens[Index].IsWord(',') then
        begin
          AAfter := Tokens[Index].Column;
          while (AAfter > AFirst) and (ALine[AAfter - 1] = ' ') do
            Dec(AAfter);
          Exit(AAfter > AFirst);
        end;
        Inc(Index);
      end;
      Exit;
    end;
end;

end.
