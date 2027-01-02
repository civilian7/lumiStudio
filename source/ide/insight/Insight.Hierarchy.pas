unit Insight.Hierarchy;

{ What comes from a type: its descendants, the classes that implement an interface, and for a member what each of them
  makes of it. For lumi hierarchy: the sources are read as they are, nothing is compiled. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, System.Generics.Collections, Insight.Outline, Insight.ApiLookup;
{$ENDREGION}

type
  THierarchyLookup = class(TApiLookup)
  private
    { the files where a name (lower case) stands in the bases of a type or is given another name }
    FNaming: TObjectDictionary<string, TStringList>;
    FDeclaring: TDictionary<string, TArray<string>>;
    procedure ReadBases;
    function UnitsOf(const AName: string): TArray<string>;
    function Means(const ABase, AFileName: string; AOutline: TOutline; const AType: TFoundType): Boolean;
    function Direct(const AType: TFoundType; ALevel: Integer = 0): TArray<TFoundType>;
    function Helpers(const AType: TFoundType): TArray<TFoundType>;
    function CallsInherited(const AType: TFoundType; AMember: TOutlineNode; out ACalls: Boolean): Boolean;
    procedure AddMember(const AType: TFoundType; const AMember, AFor: string; AInto: TJsonArray);
  protected
    { the source files whose types are looked at: the project's and the platform's }
    function HierarchyFiles: TArray<string>; virtual;
  public
    destructor Destroy; override;
    { AName: a class or an interface (TControl), or a member of one (TControl.Paint). The answer has "ancestors", the nearest
      first, and "below", the types that come from it, each with its own "below"; for a member, "above" and "below" are the
      places that declare it. ADepth: levels below, 0 all. AMost: as many levels as have no more types than this, 0 any
      number; the first level is whole. Types without a member that are private to a unit are only counted: "emptyPrivate". A type whose own are left out says how many: "more". Raises when there is no such
      type. The caller frees the answer }
    function Hierarchy(const AName: string; ADepth, AMost: Integer): TJsonObject;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, System.StrUtils, System.RegularExpressions, System.Generics.Defaults, Insight.Lexer;
{$ENDREGION}

type
  TBranch = class
  public
    Found: TFoundType;
    Below: TObjectList<TBranch>;
    constructor Create(const AFound: TFoundType);
    destructor Destroy; override;
    { the types down to ALevels levels, 0 all }
    function Count(ALevels: Integer = 0): Integer;
    function Levels: Integer;
  end;

constructor TBranch.Create(const AFound: TFoundType);
begin
  inherited Create;
  Found := AFound;
  Below := TObjectList<TBranch>.Create(True);
end;

destructor TBranch.Destroy;
begin
  Below.Free;
  inherited;
end;

function TBranch.Count(ALevels: Integer): Integer;
begin
  Result := Below.Count;
  if ALevels <> 1 then
    for var Each in Below do
      Inc(Result, Each.Count(Max(ALevels - 1, 0)));
end;

function TBranch.Levels: Integer;
begin
  Result := 0;
  for var Each in Below do
    Result := Max(Result, Each.Levels + 1);
end;

{ the names between the brackets of class(TBase, IOther<A, B>) }
function BaseNames(ANode: TOutlineNode): TArray<string>;
begin
  Result := nil;
  var Open := Pos('(', ANode.Detail);
  if not (ANode.Kind in [okClass, okRecord, okInterface]) or (Open = 0) then
    Exit;
  var Depth := 0;
  var Start := Open + 1;
  for var I := Start to Length(ANode.Detail) do
    case ANode.Detail[I] of
      '<': Inc(Depth);
      '>': Dec(Depth);
      ',', ')':
        if Depth = 0 then
        begin
          Result := Result + [Trim(Copy(ANode.Detail, Start, I - Start))];
          Start := I + 1;
          if ANode.Detail[I] = ')' then
            Exit;
        end;
    end;
end;

function ShortName(const AName: string): string;
begin
  Result := Copy(AName, LastDot(AName) + 1, MaxInt);
end;

{ the same name and as many type parameters: TList is not TList<T> }
function IsNamed(const AName, AOther: string): Boolean;
begin
  Result := SameText(GenericBase(ShortName(AName)), GenericBase(ShortName(AOther))) and (GenericCount(AName) = GenericCount(AOther));
end;

{ a unit as another names it: Classes is System.Classes }
function IsUnit(const AWritten, AUnit: string): Boolean;
begin
  Result := SameText(AWritten, AUnit) or not AWritten.Contains('.') and SameText(AWritten, Copy(AUnit, Pos('.', AUnit) + 1, MaxInt));
end;

function IsSame(const AType, AOther: TFoundType): Boolean;
begin
  Result := (AType.Node.Line = AOther.Node.Line) and SameText(AType.FileName, AOther.FileName);
end;

{ the type an alias names: "type TBase" and "TBase" alike }
function AliasOf(ANode: TOutlineNode): string;
begin
  Result := Trim(ANode.Detail);
  if Result.StartsWith('type ', True) then
    Result := Trim(Copy(Result, 6, MaxInt));
end;

{ ---- THierarchyLookup ---- }

destructor THierarchyLookup.Destroy;
begin
  FNaming.Free;
  FDeclaring.Free;
  inherited;
end;

function THierarchyLookup.HierarchyFiles: TArray<string>;
begin
  Result := if ProjectFolder = '' then nil else SearchFiles('*.pas;*.fpr', ProjectFolder);
  for var FileName in SearchFiles('*.pas', FRoot + 'source') do
    { not the IDE's own code }
    if not FileName.ToLower.Contains('\source\ide\') then
      Result := Result + [FileName];
end;

procedure THierarchyLookup.ReadBases;
begin
  if Assigned(FNaming) then
    Exit;
  FNaming := TObjectDictionary<string, TStringList>.Create([doOwnsValues]);
  var Heads := TRegEx.Create('=\s*(?:packed\s+)?(?:class|interface|dispinterface|object|record\s+helper|type\s+helper)\b([^;()'']*\([^)]*\)|[^;()'']*\bfor\s+[\w.]+)' +
    '|=\s*(?:type\s+)?([A-Za-z_][\w.]*(?:<[^;=]*>)?)\s*;', [roIgnoreCase]);
  var Words := TRegEx.Create('[A-Za-z_]\w*');
  var Seen := autofree TDictionary<string, Boolean>.Create;
  for var FileName in HierarchyFiles do
  begin
    if Seen.ContainsKey(FileName.ToLower) then
      Continue;
    Seen.Add(FileName.ToLower, True);
    for var Head in Heads.Matches(UnitText(FileName)) do
      for var Word in Words.Matches(Head.Groups[Head.Groups.Count - 1].Value) do
      begin
        var Key := Word.Value.ToLower;
        var Files: TStringList;
        if not FNaming.TryGetValue(Key, Files) then
        begin
          Files := TStringList.Create;
          FNaming.Add(Key, Files);
        end;
        if (Files.Count = 0) or (Files[Files.Count - 1] <> FileName) then
          Files.Add(FileName);
      end;
  end;
end;

function THierarchyLookup.UnitsOf(const AName: string): TArray<string>;
begin
  if FDeclaring = nil then
    FDeclaring := TDictionary<string, TArray<string>>.Create;
  if not FDeclaring.TryGetValue(AName.ToLower, Result) then
  begin
    Result := UnitsDeclaring(AName);
    FDeclaring.Add(AName.ToLower, Result);
  end;
end;

{ ABase, as the file writes it, is AType and not another type of the name }
function THierarchyLookup.Means(const ABase, AFileName: string; AOutline: TOutline; const AType: TFoundType): Boolean;
begin
  if not IsNamed(ABase, AType.Node.Name) then
    Exit(False);
  var Dot := LastDot(ABase);
  if Dot > 0 then
  begin
    var Before := Copy(ABase, 1, Dot - 1);
    if IsUnit(Before, AType.UnitName) then
      Exit(True);
    for var Used in AOutline.UsedUnits do
      if SameText(Used, Before) then
        Exit(False);
  end;
  for var Own in AOutline.Types do
    if IsNamed(Own.Name, ABase) then
      Exit(SameText(AFileName, AType.FileName));
  var Uses_ := 0;
  var IsUsed := False;
  for var Used in AOutline.UsedUnits do
    if IsUnit(Used, AType.UnitName) then
      IsUsed := True
    else
      for var Other in UnitsOf(GenericBase(ShortName(ABase))) do
        if IsUnit(Used, Other) and not IsUnit(Other, AType.UnitName) then
          Inc(Uses_);
  if IsUsed and (Uses_ = 0) then
    Exit(True);
  var Meant: TFoundType;
  Result := FindType(ABase, AFileName, Meant) and IsSame(Meant, AType);
end;

{ the types that name AType, or another name for it, among their bases }
function THierarchyLookup.Direct(const AType: TFoundType; ALevel: Integer): TArray<TFoundType>;
begin
  Result := nil;
  ReadBases;
  var Files: TStringList;
  if (ALevel > 5) or not FNaming.TryGetValue(GenericBase(ShortName(AType.Node.Name)).ToLower, Files) then
    Exit;
  for var FileName in Files do
  begin
    var Outline := FileOutline(FileName);
    if Outline = nil then
      Continue;
    for var Node in Outline.Types do
    begin
      var Each: TFoundType;
      Each.Node := Node;
      Each.FileName := FileName;
      Each.UnitName := Outline.UnitName;
      if IsSame(Each, AType) then
        Continue;
      if Node.Kind = okTypeAlias then
      begin
        if Means(AliasOf(Node), FileName, Outline, AType) then
          Result := Result + Direct(Each, ALevel + 1);
        Continue;
      end;
      for var Base in BaseNames(Node) do
        if Means(Base, FileName, Outline, AType) then
        begin
          Result := Result + [Each];
          Break;
        end;
    end;
  end;
end;

{ the class helpers and record helpers for AType }
function THierarchyLookup.Helpers(const AType: TFoundType): TArray<TFoundType>;
begin
  Result := nil;
  ReadBases;
  var Files: TStringList;
  if not FNaming.TryGetValue(GenericBase(ShortName(AType.Node.Name)).ToLower, Files) then
    Exit;
  for var FileName in Files do
  begin
    var Outline := FileOutline(FileName);
    if Outline = nil then
      Continue;
    for var Node in Outline.Types do
    begin
      var Match := TRegEx.Match(Node.Detail, '\bhelper\b.*\bfor\s+([\w.]+)', [roIgnoreCase]);
      if not Match.Success or not Means(Match.Groups[1].Value, FileName, Outline, AType) then
        Continue;
      var Each: TFoundType;
      Each.Node := Node;
      Each.FileName := FileName;
      Each.UnitName := Outline.UnitName;
      Result := Result + [Each];
    end;
  end;
end;

{ False: the body is not found, or which of several it is }
function THierarchyLookup.CallsInherited(const AType: TFoundType; AMember: TOutlineNode; out ACalls: Boolean): Boolean;

  function Plain(const AText: string): string;
  begin
    Result := TRegEx.Replace(AText, '<[^<>]*>|\s+', '').ToLower;
  end;

begin
  Result := False;
  ACalls := False;
  var Outline := FileOutline(AType.FileName);
  if Outline = nil then
    Exit;
  var Name := AMember.Name;
  var Owner := AMember.Parent;
  while Assigned(Owner) do
  begin
    if Owner.Kind in [okClass, okRecord] then
      Name := Owner.Name + '.' + Name;
    Owner := Owner.Parent;
  end;
  Name := Plain(Name);
  var Body: TOutlineNode := nil;
  var Count := 0;
  for var I := 0 to Outline.Root.Count - 1 do
  begin
    var Each := Outline.Root[I];
    if (Each.Kind <> okRoutine) or (Plain(Each.Name) <> Name) then
      Continue;
    Inc(Count);
    if (Body = nil) or (Plain(Each.Detail) = Plain(AMember.Detail)) then
      Body := Each;
  end;
  if (Body = nil) or (Count > 1) and (Plain(Body.Detail) <> Plain(AMember.Detail)) then
    Exit;
  var Lines := UnitText(AType.FileName).Replace(#13#10, #10).Split([#10]);
  var Text := string.Join(#10, Copy(Lines, Body.Line - 1, Body.EndLine - Body.Line + 1));
  for var Token in Tokenize(Text) do
    if Token.IsWord('inherited') then
      ACalls := True;
  Result := True;
end;

{ every declaration of AMember in AType. AFor: the class that implements the interface with it, when that is another }
procedure THierarchyLookup.AddMember(const AType: TFoundType; const AMember, AFor: string; AInto: TJsonArray);
const
  Names: array[TVisibility] of string = ('', 'private', 'strict private', 'protected', 'strict protected', 'public', 'published');
begin
  for var I := 0 to AType.Node.Count - 1 do
  begin
    var Node := AType.Node[I];
    if not SameText(Node.Name, AMember) or not (Node.Kind in [okField, okMethod, okProperty]) then
      Continue;
    var Item := AInto.AddObject;
    Item.S['class'] := AType.Node.Name;
    if AFor <> '' then
      Item.S['for'] := AFor;
    Item.S['file'] := AType.FileName;
    Item.I['line'] := Node.Line;
    Item.S['declaration'] := Trim(Node.Name + (if CharInSet((Trim(Node.Detail) + ' ')[1], ['(', ':', '[', ' ']) then '' else ' ') + Trim(Node.Detail));
    if Names[Node.Visibility] <> '' then
      Item.S['visibility'] := Names[Node.Visibility];
    if Node.Directives <> '' then
      Item.S['directives'] := Node.Directives;
    var Calls: Boolean;
    if (Node.Kind = okMethod) and (AType.Node.Kind <> okInterface) and not Node.Directives.Contains('abstract') and CallsInherited(AType, Node, Calls) then
      Item.B['callsInherited'] := Calls;
  end;
end;

function THierarchyLookup.Hierarchy(const AName: string; ADepth, AMost: Integer): TJsonObject;
var
  Found: TFoundType;
  Seen: TDictionary<string, Boolean>;
  Empty: Integer;

  function KeyOf(const AType: TFoundType): string;
  begin
    Result := AType.FileName.ToLower + '|' + IntToStr(AType.Node.Line);
  end;

  { the class above; for an interface the one it extends }
  function Above(const AType: TFoundType; out AAbove: TFoundType): Boolean;
  begin
    var Bases := BaseNames(AType.Node);
    Result := (Bases <> nil) and FindType(Bases[0], AType.FileName, AAbove);
    if Result then
      AAbove := Meaning(AAbove);
    Result := Result and not IsSame(AAbove, AType) and (AAbove.Node.Kind = AType.Node.Kind);
  end;

  function AncestorsOf(const AType: TFoundType): TArray<TFoundType>;
  begin
    Result := nil;
    var Level := AType;
    var Next: TFoundType;
    while (Length(Result) < 40) and Above(Level, Next) do
    begin
      Result := Result + [Next];
      Level := Next;
    end;
  end;

  procedure Grow(ABranch: TBranch);
  begin
    var Types := Direct(ABranch.Found);
    { a class that names the interface again below one that has it: there, not twice }
    if (ABranch.Found.Node.Kind = okInterface) and (Length(Types) > 1) then
    begin
      var Here := autofree TDictionary<string, Boolean>.Create;
      for var Each in Types do
        Here.AddOrSetValue(KeyOf(Each), True);
      var Tops: TArray<TFoundType> := nil;
      for var Each in Types do
      begin
        var IsBelow := False;
        for var Ancestor in AncestorsOf(Each) do
          IsBelow := IsBelow or Here.ContainsKey(KeyOf(Ancestor));
        if not IsBelow then
          Tops := Tops + [Each];
      end;
      Types := Tops;
    end;
    for var Each in Types do
      if not Seen.ContainsKey(KeyOf(Each)) then
      begin
        Seen.Add(KeyOf(Each), True);
        ABranch.Below.Add(TBranch.Create(Each));
      end;
    ABranch.Below.Sort(TComparer<TBranch>.Construct(function(const ALeft, ARight: TBranch): Integer
      begin
        Result := CompareText(ALeft.Found.Node.Name, ARight.Found.Node.Name);
      end));
    for var I := ABranch.Below.Count - 1 downto 0 do
    begin
      var Each := ABranch.Below[I];
      Grow(Each);
      { TControlAccess = class(TControl); in an implementation: only there to reach what is protected }
      if (Each.Below.Count = 0) and (Each.Found.Node.Count = 0) and Each.Found.Node.InImplementation then
      begin
        Inc(Empty);
        ABranch.Below.Delete(I);
      end;
    end;
  end;

  procedure Describe(const AType: TFoundType; AInto: TJsonObject);
  begin
    AInto.S['name'] := AType.Node.Name;
    AInto.S['kind'] := KindName(AType.Node);
    AInto.S['unit'] := AType.UnitName;
    AInto.S['file'] := AType.FileName;
    AInto.I['line'] := AType.Node.Line;
    var Bases := BaseNames(AType.Node);
    for var I := 1 to High(Bases) do
      AInto.A['interfaces'].Add(Bases[I]);
  end;

  procedure Show(ABranch: TBranch; ALevels: Integer; AInto: TJsonObject);
  begin
    if ABranch.Below.Count = 0 then
      Exit;
    if ALevels = 0 then
    begin
      AInto.I['more'] := ABranch.Count;
      Exit;
    end;
    for var Each in ABranch.Below do
    begin
      var Item := AInto.A['below'].AddObject;
      Describe(Each.Found, Item);
      Show(Each, ALevels - 1, Item);
    end;
  end;

  procedure ShowMember(ABranch: TBranch; const AMember: string; IsInterface: Boolean; AInto: TJsonArray);
  begin
    for var Each in ABranch.Below do
    begin
      var Before := AInto.Count;
      AddMember(Each.Found, AMember, '', AInto);
      { the class has it from the one it comes from }
      if (AInto.Count = Before) and IsInterface and (Each.Found.Node.Kind = okClass) then
        for var Ancestor in AncestorsOf(Each.Found) do
          if AInto.Count = Before then
            AddMember(Ancestor, AMember, Each.Found.Node.Name, AInto);
      ShowMember(Each, AMember, IsInterface and (Each.Found.Node.Kind = okInterface), AInto);
    end;
  end;

begin
  for var Name in ['TObject', 'IInterface', 'IUnknown'] do
    if SameText(AName, Name) or AName.StartsWith(Name + '.', True) then
      raise Exception.Create(Name + ': everything comes from it. Ask for a type nearer to what you look for');
  var Member: string;
  if not FindNamed(AName, Found, Member) then
    raise Exception.Create('no type ' + AName + ' in the project or the platform');
  if not (Found.Node.Kind in [okClass, okInterface]) then
    raise Exception.Create(Found.Node.Name + ' is no class or interface: nothing comes from it');

  Seen := autofree TDictionary<string, Boolean>.Create;
  Seen.Add(KeyOf(Found), True);
  var Root := autofree TBranch.Create(Found);
  Grow(Root);

  Result := TJsonObject.Create;
  try
    Describe(Found, Result);
    for var Other in Namesakes(Found) do
      Result.A['alsoIn'].Add(Other);
    var Ancestors := AncestorsOf(Found);
    Result.A['ancestors'];
    for var Each in Ancestors do
      Describe(Each, Result.A['ancestors'].AddObject);
    Result.I['count'] := Root.Count;
    if Empty > 0 then
      Result.I['emptyPrivate'] := Empty;
    if Member <> '' then
    begin
      Result.S['member'] := Member;
      AddMember(Found, Member, '', Result.A['above']);
      for var Each in Ancestors do
        AddMember(Each, Member, '', Result.A['above']);
      ShowMember(Root, Member, Found.Node.Kind = okInterface, Result.A['below']);
      if Result.A['above'].Count + Result.A['below'].Count = 0 then
        raise Exception.Create('neither ' + Found.Node.Name + ' nor a type above or below it has a member ' + Member);
      Exit;
    end;
    for var Each in Helpers(Found) do
      Describe(Each, Result.A['helpers'].AddObject);
    var Levels := Root.Levels;
    Result.I['levels'] := Levels;
    var Shown := if ADepth > 0 then Min(ADepth, Levels) else Levels;
    if (ADepth <= 0) and (AMost > 0) then
      while (Shown > 1) and (Root.Count(Shown) > AMost) do
        Dec(Shown);
    Result.I['shown'] := Shown;
    Show(Root, Shown, Result);
  except
    Result.Free;
    raise;
  end;
end;

end.
