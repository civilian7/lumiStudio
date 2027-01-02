unit Insight.ApiLookup;

{ A type, a member or a routine of the platform or a project, looked up in the sources: the declaration, its comment,
  what is inherited, places that use it. For the IDE's api.lookup and lumi api alike: how units are found, outlined and
  read is the host's (a descendant). }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, System.Generics.Collections, Insight.Outline;
{$ENDREGION}

type
  { a type found by its name: its outline's node is the cache's, used at once }
  TFoundType = record
    Node: TOutlineNode;
    UnitName, FileName: string;
  end;

  TApiLookup = class
  private
    FPlatformUnits: TDictionary<string, string>;
    function UnitSource(const AUnit: string): string;
    function MemberDoc(const AType: TFoundType; ANode: TOutlineNode; AIsWhole: Boolean): TJsonObject;
    function Examples(const AType, AMember: string; ACount: Integer): TJsonArray;
    function LookupRoutine(const AName: string; ACount: Integer): TJsonObject;
    function Declaring(const AName: string): TArray<string>;
    function HasMember(const AType: TFoundType; const AMember: string): Boolean;
  protected
    { the platform's folder, with its trailing delimiter (source\ is in it) }
    FRoot: string;
    { the units, of the project and the platform, that declare a type or a routine AName }
    function UnitsDeclaring(const AName: string): TArray<string>; virtual; abstract;
    function FileOutline(const AFileName: string): TOutline; virtual; abstract;
    { the comment of the declaration at this line }
    function CommentAt(const AFileName: string; ALine: Integer): string; virtual; abstract;
    function UnitText(const AFileName: string): string; virtual; abstract;
    { AMask: patterns separated by ; }
    function SearchFiles(const AMask, AFolder: string): TArray<string>; virtual; abstract;
    { the project's folder, '' none }
    function ProjectFolder: string; virtual; abstract;
    { the unit being written, '' none: its own types are found too }
    function CurrentUnit: string; virtual;
    function FindType(const AName: string; const ANear: string; out AFound: TFoundType): Boolean;
    function Namesakes(const AFound: TFoundType): TArray<string>;
    { the type another name for it (TFoo = TBar) stands for; any other type as it is }
    function Meaning(const AFound: TFoundType): TFoundType;
    { AName: a type or a type's member, whose name is AMember then, '' otherwise. Of namesakes the one with the member }
    function FindNamed(const AName: string; out AFound: TFoundType; out AMember: string): Boolean;
  public
    constructor Create(const ARoot: string);
    destructor Destroy; override;
    { AName: a type (TButton), its member (TButton.OnClick) or a routine (Format); the caller frees the answer. Raises
      when there is nothing of the name }
    function Lookup(const AName, AMember: string; AExamples: Integer): TJsonObject;
    { the types, members and routines whose name or first comment paragraph has every word of AWords, those whose
      names have them first: for when the name is not known. The caller frees the answer }
    function Search(const AWords: TArray<string>): TJsonObject;
  end;

{ the last dot that is not between < and >: TList<System.Byte>.Add }
function LastDot(const AName: string): Integer;
function KindName(ANode: TOutlineNode): string;

implementation

{$REGION 'uses'}
uses
  System.Math, System.StrUtils, System.IOUtils, System.RegularExpressions, Winapi.Windows, Insight.Docs;
{$ENDREGION}

{ a name with what follows it in its declaration: parameters, a result's or a field's type }
function Declared(const AName, ADetail: string): string;
begin
  var Tail := ADetail.Trim;
  if (Tail = '') or Tail.StartsWith('(') or Tail.StartsWith(':') or Tail.StartsWith('[') or Tail.StartsWith(';') then
    Result := AName + Tail
  else
    Result := AName + ': ' + Tail;
end;

{ a comment's text without its markup: <see cref="X"/> says X, the other tags are dropped (not what is in angle
  brackets for Pascal, such as TList<string>) }
function PlainComment(const AComment: string): string;
begin
  Result := TRegEx.Replace(AComment, '<(?:see|seealso|paramref|typeparamref)\s+(?:cref|name|langword)="([^"]*)"\s*/?>', '$1');
  Result := TRegEx.Replace(Result, '</?(?:b|i|u|c|code|para|summary|remarks|example|returns|value|param|typeparam|exception|list|item|term|description|see|seealso)(?:\s+[\w:]+="[^"]*")*\s*/?>', '');
  Result := Trim(Result);
end;

{ the units that may declare AName: the host's, and the testing framework's, which the library's symbol list does not
  have (they are looked into last) }
function TApiLookup.Declaring(const AName: string): TArray<string>;
begin
  Result := UnitsDeclaring(AName) + ['Testing.Checks', 'Testing.Cases', 'LumiTests'];
end;

constructor TApiLookup.Create(const ARoot: string);
begin
  inherited Create;
  FRoot := IncludeTrailingPathDelimiter(ARoot);
end;

destructor TApiLookup.Destroy;
begin
  FPlatformUnits.Free;
  inherited;
end;

function TApiLookup.CurrentUnit: string;
begin
  Result := '';
end;

function LastDot(const AName: string): Integer;
begin
  Result := 0;
  var Depth := 0;
  for var I := 1 to Length(AName) do
    case AName[I] of
      '<': Inc(Depth);
      '>': Dec(Depth);
      '.': if Depth = 0 then Result := I;
    end;
end;

{ the source file of a unit of the project or the platform; '' when there is none }
function TApiLookup.UnitSource(const AUnit: string): string;
begin
  Result := '';
  if FPlatformUnits = nil then
  begin
    FPlatformUnits := TDictionary<string, string>.Create;
    var Folder := ExpandFileName(FRoot + 'source');
    if DirectoryExists(Folder) then
      for var FileName in TDirectory.GetFiles(Folder, '*.pas', TSearchOption.soAllDirectories) do
        FPlatformUnits.AddOrSetValue(ChangeFileExt(ExtractFileName(FileName), '').ToLower, FileName);
  end;
  if ProjectFolder <> '' then
    for var FileName in SearchFiles(AUnit + '.pas', ProjectFolder) do
      Exit(FileName);
  { Classes and System.Classes are one unit: the symbol index has the short name, the source file the long one }
  if not FPlatformUnits.TryGetValue(AUnit.ToLower, Result) and not FPlatformUnits.TryGetValue('system.' + AUnit.ToLower, Result) then
    Result := '';
end;

function IsStructured(ANode: TOutlineNode): Boolean;
begin
  Result := ANode.Kind in [okClass, okRecord, okInterface];
end;

{ the type AName, a unit's name before it taken (Vcl.Buttons.TButton). ANear: the file that names it - its own types, then
  those of the units it uses come first }
function TApiLookup.FindType(const AName: string; const ANear: string; out AFound: TFoundType): Boolean;
begin
  AFound := Default(TFoundType);
  var Dot := LastDot(AName);
  var Name := Copy(AName, Dot + 1, MaxInt);
  var Units: TArray<string> := nil;
  if Dot > 0 then
    Units := [Copy(AName, 1, Dot - 1)]
  else
  begin
    Units := Declaring(GenericBase(Name));
    { which leaves out the editor's own }
    if (ANear = '') and (CurrentUnit <> '') then
      Units := Units + [CurrentUnit];
  end;
  var Used := '';
  if ANear <> '' then
  begin
    var Outline := FileOutline(ANear);
    if Assigned(Outline) then
    begin
      Used := ('|' + string.Join('|', Outline.UsedUnits) + '|').ToLower;
      if Dot = 0 then
        Units := [Outline.UnitName] + Units;
    end;
  end;

  var Best := 0;
  for var Name_ in Units do
  begin
    var FileName := if (ANear <> '') and SameText(ChangeFileExt(ExtractFileName(ANear), ''), Name_) then ANear else UnitSource(Name_);
    if FileName = '' then
      Continue;
    var Outline := FileOutline(FileName);
    var Node := if Assigned(Outline) then Outline.FindDeclared(Name) else nil;
    if Node = nil then
      Continue;
    { a class rather than another name for one; what the asking unit has or uses rather than a namesake }
    var Worth := 1 + (if IsStructured(Node) then 2 else 0) + (if SameText(FileName, ANear) then 8 else
      if Used.Contains('|' + Name_.ToLower + '|') then 4 else 0);
    { TList is the one without parameters, where there are both }
    Worth := Worth * 2 + Ord(Node.Name.Contains('<') = Name.Contains('<'));
    { asked for by name alone: the project's own before the platform's namesake }
    if (ANear = '') and (ProjectFolder <> '') and FileName.StartsWith(IncludeTrailingPathDelimiter(ProjectFolder), True) then
      Inc(Worth, 8);
    if Worth <= Best then
      Continue;
    Best := Worth;
    AFound.Node := Node;
    AFound.UnitName := Outline.UnitName;
    AFound.FileName := FileName;
  end;
  Result := Best > 0;
end;

{ the name of what a class comes from: 'class(TBase, IOther)' }
function ParentName(ANode: TOutlineNode): string;
begin
  Result := '';
  var Open := Pos('(', ANode.Detail);
  if not IsStructured(ANode) or (Open = 0) then
    Exit;
  Result := Copy(ANode.Detail, Open + 1, MaxInt);
  var Depth := 0;
  for var I := 1 to Length(Result) do
    if Result[I] = '<' then
      Inc(Depth)
    else if Result[I] = '>' then
      Dec(Depth)
    else if (Depth = 0) and CharInSet(Result[I], [',', ')', ' ']) then
      Exit(Copy(Result, 1, I - 1));
end;

function IsMember(ANode: TOutlineNode): Boolean;
begin
  Result := (ANode.Kind in [okField, okMethod, okProperty]) and (ANode.Visibility in [vNone, vPublic, vPublished]) and
    not SameText(ANode.Name, 'Destroy');
end;

function IsEvent(ANode: TOutlineNode): Boolean;
begin
  Result := (ANode.Kind = okProperty) and (Length(ANode.Name) > 2) and ANode.Name.StartsWith('On') and CharInSet(ANode.Name[3], ['A'..'Z']);
end;

{ the other units that declare a type of this name, as Unit.Name }
function TApiLookup.Namesakes(const AFound: TFoundType): TArray<string>;
begin
  Result := nil;
  var Name := GenericBase(AFound.Node.Name);
  for var Unit_ in UnitsDeclaring(Name) do
  begin
    var FileName := UnitSource(Unit_);
    if (FileName = '') or SameText(FileName, AFound.FileName) then
      Continue;
    var Outline := FileOutline(FileName);
    var Node := if Assigned(Outline) then Outline.FindDeclared(Name) else nil;
    if Assigned(Node) and (Node.Kind <> okTypeAlias) then
      Result := Result + [Outline.UnitName + '.' + Node.Name];
  end;
end;

{ AType, or a type it comes from, has the member }
function TApiLookup.HasMember(const AType: TFoundType; const AMember: string): Boolean;
begin
  var Level := AType;
  for var Step := 1 to 30 do
  begin
    for var I := 0 to Level.Node.Count - 1 do
      if SameText(Level.Node[I].Name, AMember) and (Level.Node[I].Kind in [okField, okMethod, okProperty]) then
        Exit(True);
    var Above := ParentName(Level.Node);
    var Next: TFoundType;
    if (Above = '') or not FindType(Above, Level.FileName, Next) or (Next.Node = Level.Node) then
      Break;
    Level := Next;
  end;
  Result := False;
end;

function TApiLookup.MemberDoc(const AType: TFoundType; ANode: TOutlineNode; AIsWhole: Boolean): TJsonObject;
begin
  Result := JsonObjectOf(['name', ANode.Name]);
  if ANode.Detail <> '' then
    Result.S['declaration'] := (if ANode.IsClassMember then 'class ' else '') + Declared(ANode.Name, ANode.Detail);
  { an event's parameters, a choice's values: what one needs to write it, and would look up next }
  if AIsWhole and (ANode.Kind = okProperty) then
  begin
    var TypeName := Trim(Copy(ANode.Detail, ANode.Detail.LastIndexOf(':') + 2, MaxInt));
    var Meant: TFoundType;
    if IsValidIdent(TypeName.Replace('.', '')) and FindType(TypeName, AType.FileName, Meant) then
      if Meant.Node.Kind = okRoutineType then
        Result.S['handler'] := Meant.Node.Detail
      else if Meant.Node.Kind = okEnum then
        for var I := 0 to Meant.Node.Count - 1 do
          Result.A['values'].Add(Meant.Node[I].Name);
  end;
  var Comment := PlainComment(CommentAt(AType.FileName, ANode.Line));
  if not AIsWhole then
  begin
    { the first paragraph }
    Comment := Comment.Replace(#13#10, #10);
    var Blank := Pos(#10#10, Comment);
    if Blank > 0 then
      Comment := Copy(Comment, 1, Blank - 1);
    Comment := Comment.Replace(#10, ' ');
    if Length(Comment) > 240 then
      Comment := Copy(Comment, 1, 240) + '...';
  end;
  if Comment <> '' then
    Result.S['comment'] := Comment;
  if AIsWhole then
  begin
    Result.S['file'] := AType.FileName;
    Result.I['line'] := ANode.Line;
  end;
end;

function IsWordAt(const ALine, AWord: string; AAt: Integer): Boolean;
const
  WordChars = ['A'..'Z', 'a'..'z', '0'..'9', '_'];
begin
  Result := ((AAt = 1) or not CharInSet(ALine[AAt - 1], WordChars) or not CharInSet(AWord[1], WordChars)) and
    (not CharInSet(AWord[Length(AWord)], WordChars) or (AAt + Length(AWord) > Length(ALine)) or not CharInSet(ALine[AAt + Length(AWord)], WordChars));
end;

{ places that use the type (its member): the project's, the samples', the platform's own code. The files that name the type
  only: a member's name alone may be any other type's }
{ the names AText declares with the type AType, or makes one of it for (Button := TButton.Create) }
function NamesOfType(const AText, AType: string): TArray<string>;
begin
  Result := nil;
  var Name := TRegEx.Escape(AType) + '(?:<[^;=()]*>)?';
  for var Match in TRegEx.Matches(AText, '\b(\w+(?:\s*,\s*\w+)*)\s*:\s*' + Name + '(?!\w)\s*(?=[;)=]|$)', [roIgnoreCase, roMultiLine]) do
    for var Each in Match.Groups[1].Value.Split([',']) do
      Result := Result + [Trim(Each)];
  for var Match in TRegEx.Matches(AText, '\b(\w+)\s*:=\s*' + Name + '\.Create', [roIgnoreCase]) do
    Result := Result + [Match.Groups[1].Value];
end;

function UsesMember(const ALine: string; const ANames: TArray<string>; const AMember: string): Boolean;
begin
  for var Name in ANames do
    if TRegEx.IsMatch(ALine, '(?<![\w.])(?:Self\.)?' + Name + '\.' + AMember + '\b', [roIgnoreCase]) then
      Exit(True);
  Result := False;
end;

function TApiLookup.Examples(const AType, AMember: string; ACount: Integer): TJsonArray;
begin
  Result := TJsonArray.Create;
  if ACount <= 0 then
    Exit;
  var Root := FRoot;
  var Samples := GetEnvironmentVariable('LUMI_SAMPLES');
  if Samples = '' then
    Samples := ExpandFileName(Root + '..\samples');
  var IsGeneric := AType.Contains('<');
  var Base := GenericBase(AType);
  var Wanted := if AMember <> '' then '.' + AMember else Base + (if IsGeneric then '<' else if Base.StartsWith('T') then '.Create' else '');
  var Until_ := GetTickCount64 + 4000;
  for var Folder in [ProjectFolder, Samples, Root + 'source'] do
  begin
    if (Folder = '') or not DirectoryExists(Folder) then
      Continue;
    for var FileName in SearchFiles('*.pas;*.fpr', Folder) do
    begin
      if GetTickCount64 > Until_ then
        Exit;
      { not the unit that declares it, nor the IDE's own code }
      if FileName.ToLower.Contains('\source\ide\') then
        Continue;
      var Text := UnitText(FileName);
      if not Text.Contains(Wanted) or not Text.Contains(Base) or Text.Replace(' ', '').Contains(#10 + AType + '=class') then
        Continue;
      var Lines := Text.Replace(#13#10, #10).Split([#10]);
      { a member: of an object of this type, not another's of the same name }
      var Receivers := if AMember <> '' then NamesOfType(Text, Base) else nil;
      for var I := 0 to High(Lines) do
      begin
        if (AMember <> '') and not UsesMember(Lines[I], Receivers, AMember) then
          Continue;
        { a declaration or a Create, not a comment that names it }
        if IsGeneric and (AMember = '') and not TRegEx.IsMatch(Lines[I], '[:=(]\s*' + Base + '<', [roIgnoreCase]) then
          Continue;
        var At := Pos(Wanted, Lines[I]);
        if (At = 0) or not IsWordAt(Lines[I], Wanted, At) or Trim(Lines[I]).StartsWith('//') or Trim(Lines[I]).StartsWith('{') then
          Continue;
        var First := Max(0, I - 2);
        Result.Add(JsonObjectOf(['file', FileName, 'line', I + 1, 'code', string.Join(#10, Copy(Lines, First, 6))]));
        { one of each file }
        Break;
      end;
      if Result.Count >= ACount then
        Exit;
    end;
  end;
end;

function KindName(ANode: TOutlineNode): string;
begin
  Result := case ANode.Kind of
    okClass: 'class';
    okRecord: 'record';
    okInterface: 'interface';
    okEnum: 'enumeration';
    okRoutineType: 'routine type';
    okRoutine: 'routine';
    okVar: 'variable';
    okConst: 'constant';
  else
    'type';
end;

{ a routine, a variable or a constant of a unit; nil when there is none }
function TApiLookup.LookupRoutine(const AName: string; ACount: Integer): TJsonObject;
begin
  Result := nil;
  for var Name in Declaring(AName) do
  begin
    var Source := Default(TFoundType);
    Source.FileName := UnitSource(Name);
    var Outline := if Source.FileName <> '' then FileOutline(Source.FileName) else nil;
    if Outline = nil then
      Continue;
    for var I := 0 to Outline.Root.Count - 1 do
    begin
      var Node := Outline.Root[I];
      if not (Node.Kind in [okRoutine, okVar, okConst]) or Node.InImplementation or not SameText(Node.Name, AName) then
        Continue;
      if Result = nil then
        Result := JsonObjectOf(['name', Node.Name, 'kind', KindName(Node)]);
      var Doc := MemberDoc(Source, Node, True);
      Doc.S['unit'] := Outline.UnitName;
      Result.A['declarations'].Add(Doc);
    end;
  end;
  if Assigned(Result) then
    Result.A['examples'] := Examples(AName, '', ACount);
end;

function TApiLookup.Meaning(const AFound: TFoundType): TFoundType;
begin
  Result := AFound;
  for var I := 1 to 5 do
  begin
    if (Result.Node.Kind <> okTypeAlias) or not IsValidIdent(Result.Node.Detail.Replace('.', '')) then
      Break;
    var Meant: TFoundType;
    if not FindType(Result.Node.Detail, Result.FileName, Meant) or (Meant.Node = Result.Node) then
      Break;
    Result := Meant;
  end;
end;

function TApiLookup.FindNamed(const AName: string; out AFound: TFoundType; out AMember: string): Boolean;
begin
  var Name := Trim(AName);
  AMember := '';
  Result := FindType(Name, '', AFound);
  if not Result and Name.Contains('.') then
  begin
    AMember := Copy(Name, LastDot(Name) + 1, MaxInt);
    Result := FindType(Copy(Name, 1, LastDot(Name) - 1), '', AFound);
  end;
  if not Result then
    Exit;
  AFound := Meaning(AFound);
  if (AMember <> '') and not HasMember(AFound, AMember) then
    for var Other in Namesakes(AFound) do
    begin
      var Meant: TFoundType;
      if FindType(Other, '', Meant) and HasMember(Meant, AMember) then
      begin
        AFound := Meant;
        Break;
      end;
    end;
end;

function TApiLookup.Lookup(const AName, AMember: string; AExamples: Integer): TJsonObject;
begin
  var Name := Trim(AName);
  if Name = '' then
    raise Exception.Create('name: a type (TButton), its member (TButton.OnClick) or a routine (Format)');
  var Member := Trim(AMember);
  var Count := EnsureRange(AExamples, 0, 10);
  var Found: TFoundType;
  var IsFound := FindType(Name, '', Found);
  if not IsFound and (Member = '') and Name.Contains('.') then
  begin
    var Dot := LastDot(Name);
    Member := Copy(Name, Dot + 1, MaxInt);
    Name := Copy(Name, 1, Dot - 1);
    IsFound := FindType(Name, '', Found);
  end;
  if not IsFound then
  begin
    Result := nil;
    if Member = '' then
      Result := LookupRoutine(Name, Count);
    if Result = nil then
      raise Exception.Create('nothing called ' + Name + ' in the project or the platform');
    Exit;
  end;

  Found := Meaning(Found);

  { a type of the same name elsewhere: said, and taken when it is the one with the member asked for }
  var Others := Namesakes(Found);
  if (Member <> '') and not HasMember(Found, Member) then
    for var Other in Others do
    begin
      var Meant: TFoundType;
      if FindType(Other, '', Meant) and HasMember(Meant, Member) then
      begin
        Found := Meant;
        Others := Namesakes(Found);
        Break;
      end;
    end;

  { it and what it comes from }
  var Chain: TArray<TFoundType> := [Found];
  while Length(Chain) < 30 do
  begin
    var Above := ParentName(Chain[High(Chain)].Node);
    var Next: TFoundType;
    if (Above = '') or not FindType(Above, Chain[High(Chain)].FileName, Next) or (Next.Node = Chain[High(Chain)].Node) then
      Break;
    Chain := Chain + [Meaning(Next)];
  end;

  Result := JsonObjectOf(['name', Found.Node.Name, 'kind', KindName(Found.Node), 'unit', Found.UnitName, 'file', Found.FileName, 'line',
    Found.Node.Line, 'declaration', Found.Node.Detail]);
  try
    var Comment := PlainComment(CommentAt(Found.FileName, Found.Node.Line));
    { a member asked for: the class's comment would be most of the answer }
    if (Comment <> '') and (Member = '') then
      Result.S['comment'] := Comment;
    for var Other in Others do
      Result.A['alsoIn'].Add(Other);
    var Ancestors := Result.A['ancestors'];
    for var I := 1 to High(Chain) do
      Ancestors.Add(Chain[I].Node.Name);

    if Member <> '' then
    begin
      { every place of the chain that declares it. A published name alone (property Align;) says nothing: only when there is
        no more }
      var Members := Result.A['members'];
      for var IsBareToo in [False, True] do
      if Members.Count = 0 then
      for var Level in Chain do
        for var I := 0 to Level.Node.Count - 1 do
          if SameText(Level.Node[I].Name, Member) and (Level.Node[I].Kind in [okField, okMethod, okProperty])
            and (IsBareToo or (Level.Node[I].Kind <> okProperty) or (Level.Node[I].Detail <> '')) then
          begin
            var Doc := MemberDoc(Level, Level.Node[I], True);
            Doc.S['class'] := Level.Node.Name;
            Members.Add(Doc);
          end;
      if Members.Count = 0 then
        raise Exception.Create(Found.Node.Name + ' has no member ' + Member);
      Result.A['examples'] := Examples(Found.Node.Name, Member, Count);
      Exit;
    end;

    if Found.Node.Kind = okEnum then
    begin
      var Values := Result.A['values'];
      for var I := 0 to Found.Node.Count - 1 do
        Values.Add(Found.Node[I].Name);
    end
    else
    begin
      { its own in full, what it inherits by name }
      var Known := autofree TDictionary<string, Boolean>.Create;
      for var LevelIndex := 0 to High(Chain) do
      begin
        var Level := Chain[LevelIndex];
        var Names: TArray<string> := nil;
        for var I := 0 to Level.Node.Count - 1 do
        begin
          var Node := Level.Node[I];
          if not IsMember(Node) or (Known.ContainsKey(Node.Name.ToLower) and (LevelIndex > 0)) then
            Continue;
          Known.AddOrSetValue(Node.Name.ToLower, True);
          if LevelIndex > 0 then
            Names := Names + [Node.Name]
          else
            Result.A[if IsEvent(Node) then 'events' else if Node.Kind = okProperty then 'properties' else
              if Node.Kind = okField then 'fields' else 'methods'].Add(MemberDoc(Level, Node, False));
        end;
        if Names <> nil then
          Result.A['inherited'].Add(JsonObjectOf(['class', Level.Node.Name, 'members', string.Join(', ', Names)]));
      end;
    end;
    Result.A['examples'] := Examples(Found.Node.Name, '', Count);
  except
    Result.Free;
    raise;
  end;
end;

function TApiLookup.Search(const AWords: TArray<string>): TJsonObject;
const
  Most = 30;
  { words of a question that say nothing of what is looked for }
  Filler: array[0..11] of string = ('a', 'an', 'the', 'of', 'to', 'in', 'on', 'for', 'with', 'how', 'do', 'is');
  Endings: array[0..4] of string = ('ation', 'ing', 'ate', 'ion', 's');
var
  Words: TArray<string>;
  { "rank|length|name" to sort by, with what is said of it }
  Found: TStringList;

  { without the ending, four letters at least: "validate" and "validation" find "valid" }
  function Stem(const AWord: string): string;
  begin
    for var Ending in Endings do
      if AWord.EndsWith(Ending) and (Length(AWord) - Length(Ending) >= 4) then
        Exit(Copy(AWord, 1, Length(AWord) - Length(Ending)));
    Result := AWord;
  end;

  { in a name (CamelCase) a word begins where a part of the name does: "valid" is in "TValidator", not in
    "SInvalidFormat" }
  function InName(const AWord, AName: string): Boolean;
  begin
    var Low := AName.ToLower;
    var At := Pos(AWord, Low);
    while At > 0 do
    begin
      { a part begins with a capital, or after the dot; the first letter and the one after T or I begin one too }
      if (At <= 2) or (AName[At] <> Low[At]) or CharInSet(AName[At - 1], ['.', '_']) then
        Exit(True);
      At := Pos(AWord, Low, At + 1);
    end;
    Result := False;
  end;

  { how many of the words the name has, or (ACommented) the name or the comment: in a comment a word has to begin
    one, "lent" is not in "equivalent" }
  function Had(const AName: string; const ACommented: string = ''): Integer;
  begin
    Result := 0;
    for var Word in Words do
      if InName(Word, AName) or (ACommented <> '') and TRegEx.IsMatch(ACommented, '\b' + TRegEx.Escape(Word)) then
        Inc(Result);
  end;

  function HasAll(const AName: string; const ACommented: string = ''): Boolean;
  begin
    Result := Had(AName, ACommented) = Length(Words);
  end;

  procedure Take(const AFullName, AShort, AUnit: string; const ALines: TArray<string>; ANode: TOutlineNode);
  begin
    var Comment := PlainComment(DeclarationComment(ALines, ANode.Line)).Replace(#13, '');
    var Blank := Pos(#10#10, Comment);
    if Blank > 0 then
      Comment := Copy(Comment, 1, Blank - 1);
    Comment := Comment.Replace(#10, ' ');
    var Rank := if HasAll(AShort) then 1 else if HasAll(AFullName) then 2 else
      if HasAll(AFullName, Comment.ToLower) then 3 else 0;
    { a sentence seldom has every word in one declaration: of three words or more, half of them or more, after those
      that have all. The more are missing, the later }
    if (Rank = 0) and (Length(Words) > 2) then
    begin
      var Count := Had(AFullName, Comment.ToLower);
      if Count * 2 >= Length(Words) then
        Rank := 20 + Length(Words) - Count;
    end;
    if Rank = 0 then
      Exit;
    { Windows' own declarations and the internal units are seldom what is looked for: after all the others }
    var Low := AUnit.ToLower;
    if Low.StartsWith('win32.') or Low.StartsWith('winapi.') or Low.Contains('.internal.') then
      Inc(Rank, if Rank >= 20 then 30 else 5);
    var Line := AFullName + (if ANode.Detail = '' then '' else Declared('', ANode.Detail)) + '  (' + AUnit + ')';
    if Comment <> '' then
      Line := Line + ' - ' + (if Length(Comment) > 160 then Copy(Comment, 1, 160) + '...' else Comment);
    Found.Add(Format('%.2d|%.4d|%s'#9'%s', [Rank, Length(AFullName), AFullName, Line]));
  end;

begin
  Words := nil;
  for var Word in AWords do
    if (Trim(Word) <> '') and (IndexStr(Trim(Word).ToLower, Filler) < 0) then
      Words := Words + [Stem(Trim(Word).ToLower)];
  if Words = nil then
    raise Exception.Create('search: a word or more');
  Found := autofree TStringList.Create;
  var Files: TArray<string> := nil;
  if ProjectFolder <> '' then
    Files := SearchFiles('*.pas', ProjectFolder);
  for var FileName in SearchFiles('*.pas', FRoot + 'source') do
    { not the IDE's own code }
    if not FileName.ToLower.Contains('\source\ide\') then
      Files := Files + [FileName];
  for var FileName in Files do
  begin
    var Text := UnitText(FileName);
    var Lower := Text.ToLower;
    var Present := 0;
    for var Word in Words do
      if Lower.Contains(Word) then
        Inc(Present);
    if (Present * 2 < Length(Words)) or (Present < Min(2, Length(Words))) then
      Continue;
    var Outline := FileOutline(FileName);
    if Outline = nil then
      Continue;
    var Lines := Text.Replace(#13#10, #10).Split([#10]);
    for var Type_ in Outline.Types do
    begin
      if Type_.InImplementation then
        Continue;
      Take(Type_.Name, Type_.Name, Outline.UnitName, Lines, Type_);
      for var I := 0 to Type_.Count - 1 do
        if IsMember(Type_[I]) then
          Take(Type_.Name + '.' + Type_[I].Name, Type_[I].Name, Outline.UnitName, Lines, Type_[I]);
    end;
    for var I := 0 to Outline.Root.Count - 1 do
      if (Outline.Root[I].Kind in [okRoutine, okVar, okConst]) and not Outline.Root[I].InImplementation then
        Take(Outline.Root[I].Name, Outline.Root[I].Name, Outline.UnitName, Lines, Outline.Root[I]);
  end;
  Found.Sort;
  Result := JsonObjectOf(['found', Found.Count]);
  var List := Result.A['results'];
  for var I := 0 to Min(Most, Found.Count) - 1 do
    List.Add(Copy(Found[I], Pos(#9, Found[I]) + 1, MaxInt));
  if Found.Count > Most then
    Result.S['note'] := 'the first ' + IntToStr(Most) + ': add a word to narrow it';
end;

end.
