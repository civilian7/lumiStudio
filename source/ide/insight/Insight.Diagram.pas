unit Insight.Diagram;

{ The project as diagrams: its classes, records and interfaces with their members and what ties them (who inherits
  from whom, which field is of which type), and its units with the ones each uses. A model first (TDiagramModel:
  boxes and lines - View > Model View lays it out and draws it itself), and the same in Mermaid's words for tools
  and tests (classDiagram, flowchart). }

interface

uses
  SysUtils, Classes, Insight.Outline, Insight.UnitGraph;

const
  { a type's members shown at most (a long class is cut, "..." the last line) }
  DiagramMembers = 12;

type
  TDiagramNodeKind = (dnClass, dnRecord, dnInterface, dnUnit);

  { the groups a class's members are shown in, one under the other: fields, methods, properties, events }
  TDiagramMemberKind = (dmField, dmMethod, dmProperty, dmEvent);

  TDiagramMember = record
    Kind: TDiagramMemberKind;
    { as it is shown: the visibility mark (+ public, # protected, - private), the name, the parameters or the type }
    Text: string;
    { where it is declared (from 1) }
    Line: Integer;
  end;

  TDiagramNode = record
    Name: string;
    Kind: TDiagramNodeKind;
    Members: TArray<TDiagramMember>;
    { members left out (the limit): a "..." closes the list }
    Truncated: Boolean;
    { only named: a type of another unit one step out, or an ancestor the project does not have }
    Brief: Boolean;
    { where it is declared ('' and 0 for an ancestor that is not in the project) }
    FileName: string;
    Line: Integer;
    { a unit that others use in a circle with it }
    InCycle: Boolean;
  end;

  { deInherits: From is the ancestor, Target the descendant; deImplements: From the interface, Target the class;
    deAssociation: From has a field or property of Target's type (Caption: its name); deUses: From uses Target }
  TDiagramEdgeKind = (deInherits, deImplements, deAssociation, deUses);

  TDiagramEdge = record
    From, Target: Integer;
    Kind: TDiagramEdgeKind;
    Caption: string;
    { a use: by the implementation, and part of a circle }
    InImplementation, InCycle: Boolean;
  end;

  TDiagramModel = record
    Nodes: TArray<TDiagramNode>;
    Edges: TArray<TDiagramEdge>;
    { the index of the node named AName (-1: none) }
    function IndexOf(const AName: string): Integer;
  end;

{ the classes, records and interfaces of these outlines (AFileNames[i]: the file of AOutlines[i]); an ancestor that is
  not among them is shown too, without members. AMemberLimit: a type's members shown at most (-1 all of them, 0 none) }
function ClassDiagramModel(const AOutlines: TArray<TOutline>; const AFileNames: TArray<string>;
  AMemberLimit: Integer = DiagramMembers): TDiagramModel;
{ one unit's classes with their members, and what they are tied to: the ancestors and the types of its fields and
  properties that are in this unit or in AProject (another unit of the project - one step out, named only, without
  members). AFocus is the unit (AFocusFile its file); AProject the outlines of the project's units, AFileNames their
  files (it may hold AFocus). }
function UnitDiagramModel(AFocus: TOutline; const AFocusFile: string; const AProject: TArray<TOutline>;
  const AFileNames: TArray<string>; AMemberLimit: Integer = DiagramMembers): TDiagramModel;
{ the units (their names; AFileNames[i] the file) and what each uses among them: AUses[i] the names unit i uses }
function UnitGraphModel(const AUnits: TArray<string>; const AFileNames: TArray<string>;
  const AUses: TArray<TArray<string>>): TDiagramModel;
{ a project's units and what each uses of them: from where, and what is in a circle }
function ProjectUnitsModel(const AGraph: TUnitGraph): TDiagramModel;

{ the same in Mermaid's words }
function ClassDiagramSource(const AOutlines: TArray<TOutline>; AMemberLimit: Integer = DiagramMembers): string;
function UnitDiagramSource(AFocus: TOutline; const AProject: TArray<TOutline>; AMemberLimit: Integer = DiagramMembers): string;
function UnitGraphSource(const AUnits: TArray<string>; const AUses: TArray<TArray<string>>): string;
function ModelSource(const AModel: TDiagramModel): string;

implementation

{ a name Mermaid takes: letters, digits, _ (a generic's <T> as ~T~, Mermaid's own way) }
function DiagramName(const AName: string): string;
begin
  Result := '';
  for var Ch in AName do
    if CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      Result := Result + Ch
    else if (Ch = '<') or (Ch = '>') then
      Result := Result + '~'
    else if (Ch = '.') or (Ch = ',') then
      Result := Result + '_';
  if Result = '' then
    Result := '_';
end;

{ text inside a member line: no braces, no quotes (they end the class body) }
function DiagramText(const AText: string): string;
begin
  Result := AText.Replace('{', '(').Replace('}', ')').Replace('"', '''').Replace('<', '~').Replace('>', '~');
end;

function VisibilityMark(AVisibility: TVisibility): string;
begin
  Result := case AVisibility of
    vPrivate, vStrictPrivate: '-';
    vProtected, vStrictProtected: '#';
    vPublic, vPublished: '+'
  else '';
end;

{ a type's ancestors from its head: class(TBase, IOne) -> TBase, IOne }
function Ancestors(const ADetail: string): TArray<string>;
begin
  Result := nil;
  var Open := Pos('(', ADetail);
  var Close := Pos(')', ADetail);
  if (Open = 0) or (Close < Open) then
    Exit;
  for var Part in Copy(ADetail, Open + 1, Close - Open - 1).Split([',']) do
    if Trim(Part) <> '' then
      Result := Result + [Trim(Part)];
end;

{ AName is one of the type's ancestors (the inheritance line already says it) }
function IsAncestor(ANode: TOutlineNode; const AName: string): Boolean;
begin
  Result := False;
  for var Ancestor in Ancestors(ANode.Detail) do
    if SameText(Ancestor, AName) then
      Exit(True);
end;

{ the names a type text mentions: 'TList<TItem>' -> TList, TItem; 'array of TItem' -> TItem }
function MentionedTypes(const AText: string): TArray<string>;
begin
  Result := nil;
  var Word := '';
  for var Index := 1 to Length(AText) + 1 do
  begin
    var Ch := if Index <= Length(AText) then AText[Index] else ' ';
    if CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) then
      Word := Word + Ch
    else
    begin
      if (Word <> '') and not SameText(Word, 'array') and not SameText(Word, 'of') and not SameText(Word, 'set') and
        not SameText(Word, 'reference') and not SameText(Word, 'to') then
        Result := Result + [Word];
      Word := '';
    end;
  end;
end;

{ a member as it is shown: +Draw(A: Integer) Boolean, -FItem : TItem }
function MemberText(AMember: TOutlineNode): string;
begin
  Result := VisibilityMark(AMember.Visibility) + AMember.Name;
  if AMember.Kind = okMethod then
  begin
    { Name(A: Integer): Boolean -> Name(A: Integer) Boolean }
    var Detail := AMember.Detail;
    var Close := Detail.LastIndexOf(')');
    if Detail.StartsWith('(') and (Close > 0) then
      Result := Result + Copy(Detail, 1, Close + 1) + StringReplace(Copy(Detail, Close + 2, MaxInt), ':', ' ', [])
    else
      Result := Result + '()' + StringReplace(Detail, ':', ' ', []);
  end
  else if AMember.Detail <> '' then
    Result := Result + ' : ' + AMember.Detail;
  Result := TrimRight(Result);
end;

{ a property named On... (OnClick) or of a ...Event / ...Handler type is an event }
function MemberKindOf(AMember: TOutlineNode): TDiagramMemberKind;
begin
  case AMember.Kind of
    okMethod: Result := dmMethod;
    okProperty:
      if ((Length(AMember.Name) > 2) and (Copy(AMember.Name, 1, 2) = 'On') and CharInSet(AMember.Name[3], ['A'..'Z'])) or
        AMember.Detail.EndsWith('Event', True) or AMember.Detail.EndsWith('Handler', True) then
        Result := dmEvent
      else
        Result := dmProperty;
  else
    Result := dmField;
  end;
end;

function KindOf(ANode: TOutlineNode): TDiagramNodeKind;
begin
  Result := case ANode.Kind of
    okInterface: dnInterface;
    okRecord: dnRecord
  else dnClass;
end;

function IsInterfaceName(const AName: string): Boolean;
begin
  Result := (Length(AName) > 1) and (AName[1] = 'I') and CharInSet(AName[2], ['A'..'Z']);
end;

function TDiagramModel.IndexOf(const AName: string): Integer;
begin
  for var Index := 0 to High(Nodes) do
    if SameText(Nodes[Index].Name, AName) then
      Exit(Index);
  Result := -1;
end;

{ AType as a node, its members up to ALimit (Brief: none) }
function NodeOf(AType: TOutlineNode; const AFileName: string; ALimit: Integer; ABrief: Boolean): TDiagramNode;
begin
  Result := Default(TDiagramNode);
  Result.Name := AType.Name;
  Result.Kind := KindOf(AType);
  Result.Brief := ABrief;
  Result.FileName := AFileName;
  Result.Line := AType.Line;
  if ABrief then
    Exit;
  { by group: the members of each kind in the order they are declared }
  for var Group := Low(TDiagramMemberKind) to High(TDiagramMemberKind) do
    for var Index := 0 to AType.Count - 1 do
    begin
      var Member := AType[Index];
      if not (Member.Kind in [okField, okMethod, okProperty]) then
        Continue;
      { the class's face: what is public or published (a private or protected member is its inside) }
      if not (Member.Visibility in [vNone, vPublic, vPublished]) then
        Continue;
      var Kind := MemberKindOf(Member);
      if Kind <> Group then
        Continue;
      if Length(Result.Members) = ALimit then
      begin
        Result.Truncated := ALimit > 0;
        Exit;
      end;
      var Item: TDiagramMember;
      Item.Kind := Kind;
      Item.Text := MemberText(Member);
      Item.Line := Member.Line;
      Result.Members := Result.Members + [Item];
    end;
end;

procedure AddEdge(var AModel: TDiagramModel; AFrom, ATarget: Integer; AKind: TDiagramEdgeKind; const ACaption: string);
begin
  var Edge: TDiagramEdge;
  Edge.From := AFrom;
  Edge.Target := ATarget;
  Edge.Kind := AKind;
  Edge.Caption := ACaption;
  AModel.Edges := AModel.Edges + [Edge];
end;

{ the lines of the types AFull[0..AFullCount-1] of the model: their ancestors (an ancestor not in the model is added,
  named only) and, AAssociations, their fields and properties of another model type's type }
procedure AddRelations(var AModel: TDiagramModel; const ATypes: TArray<TOutlineNode>; AAssociations: Boolean);
begin
  for var Position := 0 to High(ATypes) do
  begin
    var Node := ATypes[Position];
    var Own := AModel.IndexOf(Node.Name);
    var First := True;
    for var Ancestor in Ancestors(Node.Detail) do
    begin
      var From := AModel.IndexOf(Ancestor);
      if From < 0 then
      begin
        var Outside := Default(TDiagramNode);
        Outside.Name := Ancestor;
        Outside.Kind := if IsInterfaceName(Ancestor) then dnInterface else dnClass;
        Outside.Brief := True;
        AModel.Nodes := AModel.Nodes + [Outside];
        From := High(AModel.Nodes);
      end;
      var IsInterface := not First or IsInterfaceName(Ancestor);
      AddEdge(AModel, From, Own, if IsInterface then deImplements else deInherits, '');
      First := False;
    end;
  end;
  if not AAssociations then
    Exit;
  for var Position := 0 to High(ATypes) do
  begin
    var Node := ATypes[Position];
    var Own := AModel.IndexOf(Node.Name);
    var Tied := TStringList.Create;
    try
      Tied.CaseSensitive := False;
      for var Index := 0 to Node.Count - 1 do
      begin
        var Member := Node[Index];
        if not (Member.Kind in [okField, okProperty]) then
          Continue;
        for var Mentioned in MentionedTypes(Member.Detail) do
        begin
          var Target := AModel.IndexOf(Mentioned);
          if (Target >= 0) and (Target <> Own) and (Tied.IndexOf(Mentioned + '|' + Member.Name) < 0) and
            not IsAncestor(Node, Mentioned) then
          begin
            Tied.Add(Mentioned + '|' + Member.Name);
            AddEdge(AModel, Own, Target, deAssociation, Member.Name);
          end;
        end;
      end;
    finally
      Tied.Free;
    end;
  end;
end;

function ClassDiagramModel(const AOutlines: TArray<TOutline>; const AFileNames: TArray<string>;
  AMemberLimit: Integer): TDiagramModel;
begin
  Result := Default(TDiagramModel);
  var Types: TArray<TOutlineNode> := nil;
  for var Index := 0 to High(AOutlines) do
    for var Node in AOutlines[Index].Types do
      if (Node.Kind in [okClass, okRecord, okInterface]) and (Result.IndexOf(Node.Name) < 0) then
      begin
        Types := Types + [Node];
        Result.Nodes := Result.Nodes + [NodeOf(Node, if Index <= High(AFileNames) then AFileNames[Index] else '',
          AMemberLimit, False)];
      end;
  AddRelations(Result, Types, False);
end;

function UnitDiagramModel(AFocus: TOutline; const AFocusFile: string; const AProject: TArray<TOutline>;
  const AFileNames: TArray<string>; AMemberLimit: Integer): TDiagramModel;
begin
  Result := Default(TDiagramModel);
  var Full: TArray<TOutlineNode> := nil;
  for var Node in AFocus.Types do
    if (Node.Kind in [okClass, okRecord, okInterface]) and (Result.IndexOf(Node.Name) < 0) then
    begin
      Full := Full + [Node];
      Result.Nodes := Result.Nodes + [NodeOf(Node, AFocusFile, AMemberLimit, False)];
    end;
  { one step out: a type of another unit that an own type inherits from or has a field or property of }
  for var Node in Full do
  begin
    var Wanted: TArray<string> := Ancestors(Node.Detail);
    for var Index := 0 to Node.Count - 1 do
      if Node[Index].Kind in [okField, okProperty] then
        Wanted := Wanted + MentionedTypes(Node[Index].Detail);
    for var Name in Wanted do
    begin
      if Result.IndexOf(Name) >= 0 then
        Continue;
      for var Index := 0 to High(AProject) do
      begin
        if AProject[Index] = AFocus then
          Continue;
        var Found := AProject[Index].FindType(Name);
        if Assigned(Found) and (Found.Kind in [okClass, okRecord, okInterface]) then
        begin
          Result.Nodes := Result.Nodes + [NodeOf(Found, if Index <= High(AFileNames) then AFileNames[Index] else '',
            0, True)];
          Break;
        end;
      end;
    end;
  end;
  AddRelations(Result, Full, True);
end;

function UnitGraphModel(const AUnits: TArray<string>; const AFileNames: TArray<string>;
  const AUses: TArray<TArray<string>>): TDiagramModel;
begin
  Result := Default(TDiagramModel);
  for var Index := 0 to High(AUnits) do
  begin
    var Node := Default(TDiagramNode);
    Node.Name := AUnits[Index];
    Node.Kind := dnUnit;
    Node.Line := 1;
    if Index <= High(AFileNames) then
      Node.FileName := AFileNames[Index];
    Result.Nodes := Result.Nodes + [Node];
  end;
  for var Index := 0 to High(AUnits) do
    if Index <= High(AUses) then
      for var Used in AUses[Index] do
      begin
        var Target := Result.IndexOf(Used);
        if Target >= 0 then
          AddEdge(Result, Index, Target, deUses, '');
      end;
end;

function ProjectUnitsModel(const AGraph: TUnitGraph): TDiagramModel;
begin
  Result := Default(TDiagramModel);
  SetLength(Result.Nodes, Length(AGraph.Units));
  for var I := 0 to High(AGraph.Units) do
  begin
    Result.Nodes[I].Name := AGraph.Units[I].Name;
    Result.Nodes[I].Kind := dnUnit;
    Result.Nodes[I].FileName := AGraph.Units[I].FileName;
    Result.Nodes[I].Line := 1;
    Result.Nodes[I].InCycle := AGraph.Units[I].Group >= 0;
    for var Use in AGraph.Units[I].Used do
    begin
      if Use.Target < 0 then
        Continue;
      var Edge := Default(TDiagramEdge);
      Edge.From := I;
      Edge.Target := Use.Target;
      Edge.Kind := deUses;
      Edge.InImplementation := Use.InImplementation;
      Edge.InCycle := Use.InCycle;
      Result.Edges := Result.Edges + [Edge];
    end;
  end;
end;

function ModelSource(const AModel: TDiagramModel): string;
begin
  var Lines := TStringList.Create;
  try
    Lines.Add('classDiagram');
    for var Node in AModel.Nodes do
    begin
      var Name := DiagramName(Node.Name);
      Lines.Add('  class ' + Name + ' {');
      if Node.Kind = dnInterface then
        Lines.Add('    <<interface>>')
      else if Node.Kind = dnRecord then
        Lines.Add('    <<record>>');
      for var Member in Node.Members do
        Lines.Add('    ' + DiagramText(Member.Text));
      if Node.Truncated then
        Lines.Add('    ...');
      { nothing in it (no members shown, no stereotype): the class alone, no empty braces }
      if Lines[Lines.Count - 1] = '  class ' + Name + ' {' then
        Lines[Lines.Count - 1] := '  class ' + Name
      else
        Lines.Add('  }');
    end;
    for var Edge in AModel.Edges do
    begin
      var From := DiagramName(AModel.Nodes[Edge.From].Name);
      var Target := DiagramName(AModel.Nodes[Edge.Target].Name);
      case Edge.Kind of
        deInherits: Lines.Add('  ' + From + ' <|-- ' + Target);
        deImplements: Lines.Add('  ' + From + ' <|.. ' + Target);
        deAssociation: Lines.Add('  ' + From + ' --> ' + Target + ' : ' + DiagramName(Edge.Caption));
      end;
    end;
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

function ClassDiagramSource(const AOutlines: TArray<TOutline>; AMemberLimit: Integer): string;
begin
  Result := ModelSource(ClassDiagramModel(AOutlines, nil, AMemberLimit));
end;

function UnitDiagramSource(AFocus: TOutline; const AProject: TArray<TOutline>; AMemberLimit: Integer): string;
begin
  Result := ModelSource(UnitDiagramModel(AFocus, '', AProject, nil, AMemberLimit));
end;

function UnitGraphSource(const AUnits: TArray<string>; const AUses: TArray<TArray<string>>): string;
begin
  var Lines := TStringList.Create;
  try
    Lines.Add('flowchart LR');
    for var Index := 0 to High(AUnits) do
    begin
      Lines.Add(Format('  %s["%s"]', [DiagramName(AUnits[Index]), AUnits[Index]]));
      if Index <= High(AUses) then
        for var Used in AUses[Index] do
          Lines.Add('  ' + DiagramName(AUnits[Index]) + ' --> ' + DiagramName(Used));
    end;
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

end.
