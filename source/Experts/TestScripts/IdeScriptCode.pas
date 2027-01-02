unit IdeScriptCode;

{ What a test script (*.test.js: Testing.Scripts) says, read from its text while it is written: its tests, its form, and the
  names that can stand at a place. Nothing of it runs the script. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Generics.Collections;
{$ENDREGION}

type
  { a test('name', ...) of a script; Line from 1 }
  TScriptTestPlace = record
    Name: string;
    Line: Integer;
  end;

  { a name that can be typed: what it is stands beside it (a class, a type) }
  TScriptWord = record
    Name, Detail: string;
  end;

  { a component of a form, or a form and its class }
  TScriptNamed = record
    Name, TypeName: string;
  end;

  { the components of the form of a class, nil when there is no such form }
  TScriptPartsOf = reference to function(const AFormClass: string): TArray<TScriptNamed>;

  { Gives the names at a place of a script. The published properties and public methods come from the component classes
    that are registered (GetClass), so a class only the project has gives none. }
  TScriptWords = class
  strict private
    FMembers: TDictionary<TClass, TArray<TScriptWord>>;
    FPartsOf: TScriptPartsOf;
    FFormClasses: TArray<string>;
    { the class an expression as edtName or form.Font has; nil not known. FormClass: the form it is, '' none }
    function ClassOf(const AChain, AText, ABefore: string; out AFormClass: string): TClass;
    function MembersOf(AClass: TClass): TArray<TScriptWord>;
  public
    constructor Create;
    destructor Destroy; override;
    { What can stand at the end of ABefore, the whole text before the caret; AText is the whole script. True: only these
      (after a dot, inside a text); False: other words of the text may go with them. }
    function At(const AText, ABefore: string; out AWords: TArray<TScriptWord>): Boolean;
    property PartsOf: TScriptPartsOf read FPartsOf write FPartsOf;
    property FormClasses: TArray<string> read FFormClasses write FFormClasses;
  end;

{ The tests of a script in their order. Only a name written as one text is seen, and one that is commented out is not. }
function ScriptTestPlaces(const AText: string): TArray<TScriptTestPlace>;
{ The test a line (from 1) is in: the last that begins at it or above; '' before the first. }
function ScriptTestAt(const AText: string; ALine: Integer): string;
{ The class of useForm('TOrderForm'), '' none. }
function ScriptFormClass(const AText: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.Rtti, System.TypInfo, System.RegularExpressions, System.Generics.Defaults;
{$ENDREGION}

const
  CheckWords: TArray<string> = ['Equal|(expected, actual)', 'NotEqual|(unexpected, actual)', 'Near|(expected, actual, delta)',
    'IsTrue|(condition)', 'IsFalse|(condition)', 'Contains|(part, text)', 'Raises|(action, part)', 'Fail|(message)'];
  ModalWords: TArray<string> = ['Answer|(window, answer)', 'AnswerFile|(path)'];
  ConsoleWords: TArray<string> = ['log|(...)', 'warn|(...)', 'error|(...)'];
  GlobalWords: TArray<string> = ['test|(name, function)', 'useForm|(class)', 'Check|', 'Modal|', 'Eventually|(condition, milliseconds)',
    'form|', 'console|'];
  AnswerWords: TArray<string> = ['ok', 'cancel', 'yes', 'no', 'retry', 'abort', 'ignore', 'close', 'all', 'tryagain', 'continue'];

function WordsOf(const AItems: TArray<string>): TArray<TScriptWord>;
begin
  Result := nil;
  SetLength(Result, Length(AItems));
  for var I := 0 to High(AItems) do
  begin
    var Parts := AItems[I].Split(['|']);
    Result[I].Name := Parts[0];
    Result[I].Detail := if Length(Parts) > 1 then Parts[1] else '';
  end;
end;

{ AText with the inside of its comments blank, lines and places kept; the texts ('...') stay }
function WithoutComments(const AText: string): string;
begin
  Result := AText;
  var I := 1;
  while I <= Length(Result) do
  begin
    var C := Result[I];
    if CharInSet(C, ['''', '"', '`']) then
    begin
      Inc(I);
      while (I <= Length(Result)) and (Result[I] <> C) and ((C = '`') or (Result[I] <> #10)) do
        Inc(I, if Result[I] = '\' then 2 else 1);
    end
    else if (C = '/') and (Copy(Result, I + 1, 1) = '/') then
      while (I <= Length(Result)) and not CharInSet(Result[I], [#13, #10]) do
      begin
        Result[I] := ' ';
        Inc(I);
      end
    else if (C = '/') and (Copy(Result, I + 1, 1) = '*') then
    begin
      var Ends := Pos('*/', Result, I + 2);
      var Last := if Ends = 0 then Length(Result) else Ends + 1;
      for var J := I to Last do
        if not CharInSet(Result[J], [#13, #10]) then
          Result[J] := ' ';
      I := Last;
    end;
    Inc(I);
  end;
end;

{ 'it\'s' as the script has it: it's }
function Unescaped(const AText: string): string;
begin
  Result := TRegEx.Replace(AText, '\\(.)', '$1');
end;

function ScriptTestPlaces(const AText: string): TArray<TScriptTestPlace>;
begin
  Result := nil;
  var Code := WithoutComments(AText);
  var Line := 1;
  var Seen := 1;
  for var Found in TRegEx.Matches(Code, '(?<![\w.$])test\s*\(\s*([''"`])((?:\\.|(?!\1)[^\\\r\n])*)\1') do
  begin
    while Seen < Found.Index do
    begin
      if Code[Seen] = #10 then
        Inc(Line);
      Inc(Seen);
    end;
    var Place: TScriptTestPlace;
    Place.Name := Unescaped(Found.Groups[2].Value);
    Place.Line := Line;
    Result := Result + [Place];
  end;
end;

function ScriptTestAt(const AText: string; ALine: Integer): string;
begin
  Result := '';
  for var Place in ScriptTestPlaces(AText) do
    if Place.Line <= ALine then
      Result := Place.Name;
end;

function ScriptFormClass(const AText: string): string;
begin
  var Found := TRegEx.Match(WithoutComments(AText), '(?<![\w.$])useForm\s*\(\s*([''"`])(\w+)\1');
  Result := if Found.Success then Found.Groups[2].Value else '';
end;

constructor TScriptWords.Create;
begin
  inherited Create;
  FMembers := TDictionary<TClass, TArray<TScriptWord>>.Create;
end;

destructor TScriptWords.Destroy;
begin
  FMembers.Free;
  inherited Destroy;
end;

function TScriptWords.MembersOf(AClass: TClass): TArray<TScriptWord>;
begin
  if FMembers.TryGetValue(AClass, Result) then
    Exit;
  Result := nil;
  var Context := TRttiContext.Create;
  var RttiType := Context.GetType(AClass);
  var Names := autofree TDictionary<string, Boolean>.Create;
  for var Member in RttiType.GetProperties do
    if (Member.Visibility = mvPublished) and Names.TryAdd(Member.Name, True) then
    begin
      var Item: TScriptWord;
      Item.Name := Member.Name;
      Item.Detail := if Member.PropertyType <> nil then Member.PropertyType.Name else '';
      Result := Result + [Item];
    end;
  for var Method in RttiType.GetMethods do
  begin
    { what every component has is no use to a test }
    if not (Method.Visibility in [mvPublic, mvPublished]) or not (Method.MethodKind in [mkProcedure, mkFunction]) or
      not (Method.Parent is TRttiInstanceType) or TComponent.InheritsFrom(TRttiInstanceType(Method.Parent).MetaclassType) then
      Continue;
    { a script writes a method as its own: click() }
    var Item: TScriptWord;
    Item.Name := LowerCase(Copy(Method.Name, 1, 1)) + Copy(Method.Name, 2, MaxInt);
    Item.Detail := '()';
    if Names.TryAdd(Item.Name, True) then
      Result := Result + [Item];
  end;
  TArray.Sort<TScriptWord>(Result, TComparer<TScriptWord>.Construct(
    function(const ALeft, ARight: TScriptWord): Integer
    begin
      Result := CompareText(ALeft.Name, ARight.Name);
    end));
  FMembers.Add(AClass, Result);
end;

function TScriptWords.ClassOf(const AChain, AText, ABefore: string; out AFormClass: string): TClass;
begin
  Result := nil;
  AFormClass := '';
  var Names := AChain.Split(['.']);
  if Names[0] = 'form' then
  begin
    AFormClass := ScriptFormClass(AText);
    Result := GetClass('TForm');
  end
  else
  begin
    { the window of an answer: Modal.Answer('TCustomerDialog', dialog => ... }
    var Windows := TRegEx.Matches(ABefore, 'Modal\s*\.\s*Answer\s*\(\s*([''"`])((?:\\.|(?!\1)[^\\])*)\1\s*,\s*(?:\(\s*(\w+)\s*\)|(\w+))\s*=>');
    for var I := Windows.Count - 1 downto 0 do
      if (Windows[I].Groups[3].Value = Names[0]) or (Windows[I].Groups.Count > 4) and (Windows[I].Groups[4].Value = Names[0]) then
      begin
        AFormClass := Windows[I].Groups[2].Value;
        Result := GetClass('TForm');
        Break;
      end;
    if (Result = nil) and Assigned(FPartsOf) then
      for var Part in FPartsOf(ScriptFormClass(AText)) do
        if Part.Name = Names[0] then
          Result := GetClass(Part.TypeName);
  end;

  var Context := TRttiContext.Create;
  for var I := 1 to High(Names) do
  begin
    if Result = nil then
      Exit;
    { a component of a window: dialog.edtName }
    var Inner: TClass := nil;
    if (AFormClass <> '') and Assigned(FPartsOf) then
      for var Part in FPartsOf(AFormClass) do
        if Part.Name = Names[I] then
          Inner := GetClass(Part.TypeName);
    AFormClass := '';
    if Inner = nil then
    begin
      var Member := Context.GetType(Result).GetProperty(Names[I]);
      if (Member <> nil) and (Member.PropertyType is TRttiInstanceType) then
        Inner := TRttiInstanceType(Member.PropertyType).MetaclassType;
    end;
    Result := Inner;
  end;
end;

{ the quote an unfinished text at the end of ALine began with, #0 when the end is in no text }
function OpenQuote(const ALine: string): Char;
begin
  Result := #0;
  var I := 1;
  while I <= Length(ALine) do
  begin
    if (Result <> #0) and (ALine[I] = '\') then
      Inc(I)
    else if ALine[I] = Result then
      Result := #0
    else if (Result = #0) and CharInSet(ALine[I], ['''', '"', '`']) then
      Result := ALine[I];
    Inc(I);
  end;
end;

function TScriptWords.At(const AText, ABefore: string; out AWords: TArray<TScriptWord>): Boolean;

  procedure Take(const AName, ADetail: string);
  begin
    var Item: TScriptWord;
    Item.Name := AName;
    Item.Detail := ADetail;
    AWords := AWords + [Item];
  end;

begin
  AWords := nil;
  Result := True;
  var Line := Copy(ABefore, ABefore.LastIndexOf(#10) + 2, MaxInt);
  if OpenQuote(Line) <> #0 then
  begin
    if TRegEx.IsMatch(Line, '(useForm|Modal\s*\.\s*Answer)\s*\(\s*[''"`]\w*$') then
      for var FormClass in FFormClasses do
        Take(FormClass, '')
    else if TRegEx.IsMatch(Line, 'Modal\s*\.\s*Answer\s*\(\s*([''"`])(?:\\.|(?!\1).)*\1\s*,\s*[''"`]\w*$') then
      AWords := WordsOf(AnswerWords);
    Exit;
  end;
  { a comment to the line's end }
  if TRegEx.IsMatch(WithoutComments(Line + '|'), '\s$') then
    Exit;

  var Chain := TRegEx.Match(Line, '(?<![\w$.)\]])([A-Za-z_$][\w$]*(?:\s*\.\s*[A-Za-z_$][\w$]*)*)\s*\.\s*\w*$');
  if Chain.Success then
  begin
    var Names := TRegEx.Replace(Chain.Groups[1].Value, '\s', '');
    if Names = 'Check' then
      AWords := WordsOf(CheckWords)
    else if Names = 'Modal' then
      AWords := WordsOf(ModalWords)
    else if Names = 'console' then
      AWords := WordsOf(ConsoleWords)
    else
    begin
      var FormClass: string;
      var Found := ClassOf(Names, AText, ABefore, FormClass);
      if (FormClass <> '') and Assigned(FPartsOf) then
        for var Part in FPartsOf(FormClass) do
          Take(Part.Name, Part.TypeName);
      if Found <> nil then
        AWords := AWords + MembersOf(Found);
      { not known: the words of the text are better than none }
      Result := AWords <> nil;
    end;
    Exit;
  end;
  if TRegEx.IsMatch(Line, '\.\s*\w*$') then
    Exit(False);

  Result := False;
  AWords := WordsOf(GlobalWords);
  if Assigned(FPartsOf) then
    for var Part in FPartsOf(ScriptFormClass(AText)) do
      Take(Part.Name, Part.TypeName);
end;

end.
