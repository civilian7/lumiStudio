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
    function FindType(const AName: string; const ANear: string; out AFound: TFoundType): Boolean;
    function MemberDoc(const AType: TFoundType; ANode: TOutlineNode; AIsWhole: Boolean): TJsonObject;
    function Examples(const AType, AMember: string; ACount: Integer): TJsonArray;
    function LookupRoutine(const AName: string; ACount: Integer): TJsonObject;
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
  public
    constructor Create(const ARoot: string);
    destructor Destroy; override;
    { AName: a type (TButton), its member (TButton.OnClick) or a routine (Format); the caller frees the answer. Raises
      when there is nothing of the name }
    function Lookup(const AName, AMember: string; AExamples: Integer): TJsonObject;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, System.StrUtils, System.IOUtils, Winapi.Windows;
{$ENDREGION}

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
  var Dot := LastDelimiter('.', AName);
  var Name := Copy(AName, Dot + 1, MaxInt);
  var Units: TArray<string> := nil;
  if Dot > 0 then
    Units := [Copy(AName, 1, Dot - 1)]
  else
  begin
    Units := UnitsDeclaring(Name);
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
    var Node := if Assigned(Outline) then Outline.FindType(Name) else nil;
    if Node = nil then
      Continue;
    { a class rather than another name for one; what the asking unit has or uses rather than a namesake }
    var Worth := 1 + (if IsStructured(Node) then 2 else 0) + (if SameText(FileName, ANear) then 8 else
      if Used.Contains('|' + Name_.ToLower + '|') then 4 else 0);
    { asked for by name alone: the project's own before the platform's namesake }
    if (ANear = '') and (ProjectFolder <> '') and FileName.StartsWith(IncludeTrailingPathDelimiter(ProjectFolder), True) then
      Inc(Worth, 4);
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
  for var I := 1 to Length(Result) do
    if CharInSet(Result[I], [',', ')', '<', ' ']) then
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

function TApiLookup.MemberDoc(const AType: TFoundType; ANode: TOutlineNode; AIsWhole: Boolean): TJsonObject;
begin
  Result := JsonObjectOf(['name', ANode.Name]);
  if ANode.Detail <> '' then
    Result.S['declaration'] := (if ANode.IsClassMember then 'class ' else '') + ANode.Name + (if ANode.Kind = okMethod then '' else ': ') +
      ANode.Detail.TrimLeft([':', ' ']);
  var Comment := Trim(CommentAt(AType.FileName, ANode.Line));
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
    ((AAt + Length(AWord) > Length(ALine)) or not CharInSet(ALine[AAt + Length(AWord)], WordChars));
end;

{ places that use the type (its member): the project's, the samples', the platform's own code. The files that name the type
  only: a member's name alone may be any other type's }
function TApiLookup.Examples(const AType, AMember: string; ACount: Integer): TJsonArray;
begin
  Result := TJsonArray.Create;
  if ACount <= 0 then
    Exit;
  var Root := FRoot;
  var Samples := GetEnvironmentVariable('LUMI_SAMPLES');
  if Samples = '' then
    Samples := ExpandFileName(Root + '..\samples');
  var Wanted := if AMember <> '' then '.' + AMember else AType + (if AType.StartsWith('T') then '.Create' else '');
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
      if not Text.Contains(Wanted) or not Text.Contains(AType) or Text.Contains('  ' + AType + ' = class') then
        Continue;
      var Lines := Text.Replace(#13#10, #10).Split([#10]);
      for var I := 0 to High(Lines) do
      begin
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
  for var Name in UnitsDeclaring(AName) do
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
    var Dot := LastDelimiter('.', Name);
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

  { another name for a type: the type itself }
  for var I := 1 to 5 do
  begin
    if (Found.Node.Kind <> okTypeAlias) or not IsValidIdent(Found.Node.Detail.Replace('.', '')) then
      Break;
    var Meant: TFoundType;
    if not FindType(Found.Node.Detail, Found.FileName, Meant) or (Meant.Node = Found.Node) then
      Break;
    Found := Meant;
  end;

  { it and what it comes from }
  var Chain: TArray<TFoundType> := [Found];
  while Length(Chain) < 30 do
  begin
    var Above := ParentName(Chain[High(Chain)].Node);
    var Next: TFoundType;
    if (Above = '') or not FindType(Above, Chain[High(Chain)].FileName, Next) or (Next.Node = Chain[High(Chain)].Node) then
      Break;
    Chain := Chain + [Next];
  end;

  Result := JsonObjectOf(['name', Found.Node.Name, 'kind', KindName(Found.Node), 'unit', Found.UnitName, 'file', Found.FileName, 'line',
    Found.Node.Line, 'declaration', Found.Node.Detail]);
  try
    var Comment := Trim(CommentAt(Found.FileName, Found.Node.Line));
    if Comment <> '' then
      Result.S['comment'] := Comment;
    var Ancestors := Result.A['ancestors'];
    for var I := 1 to High(Chain) do
      Ancestors.Add(Chain[I].Node.Name);

    if Member <> '' then
    begin
      { every place of the chain that has it: a published name alone (property Align;) says nothing without the one above }
      var Members := Result.A['members'];
      for var Level in Chain do
        for var I := 0 to Level.Node.Count - 1 do
          if SameText(Level.Node[I].Name, Member) and (Level.Node[I].Kind in [okField, okMethod, okProperty]) then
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

end.
