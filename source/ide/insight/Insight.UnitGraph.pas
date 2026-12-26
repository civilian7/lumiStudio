unit Insight.UnitGraph;

{ What the units of a project use of each other: from the interface or from the implementation, which ones use each
  other in a circle, and the way from one unit to another. The IDE's unit graph and Unit Dependencies are drawn from
  it, and lumi uses tells it on the command line. From the sources alone: nothing is compiled, and both branches of a
  conditional directive in a uses clause count. }

interface

uses
  SysUtils, Classes, System.Generics.Collections, Insight.Outline;

type
  { a unit named in a uses clause }
  TUnitUse = record
    { as it is written there }
    Name: string;
    { the unit of the graph it is (-1: not one of the project's) }
    Target: Integer;
    InImplementation: Boolean;
    { the used unit uses this one too, straight or through others }
    InCycle: Boolean;
    { where it is named (from 1) }
    Line, Column: Integer;
  end;

  TGraphUnit = record
    Name, FileName: string;
    { a program, library or package: no unit can use it }
    IsProgram: Boolean;
    Used: TArray<TUnitUse>;
    { the group in TUnitGraph.Groups it is in (-1: in no circle) }
    Group: Integer;
  end;

  TUnitGraph = record
    Units: TArray<TGraphUnit>;
    { the units that all reach each other, group by group (two units or more each) }
    Groups: TArray<TArray<Integer>>;
    { the unit named AName, or found under one of the compiler's unit scopes (SysUtils: System.SysUtils); -1: none }
    function IndexOf(const AName: string): Integer;
    { the shortest circle in a group: each unit uses the next, and the last one the first }
    function ShortestCycle(AGroup: Integer): TArray<Integer>;
    { AUnit's use of ATarget, the interface's first; False: it does not use it }
    function FindUse(AUnit, ATarget: Integer; out AUse: TUnitUse): Boolean;
  end;

{ AFileNames[i] is the file of AOutlines[i]; a unit is named as its file is }
function BuildUnitGraph(const AOutlines: TArray<TOutline>; const AFileNames: TArray<string>): TUnitGraph;

{ the graph in Graphviz's words: an implementation's use dashed, what is in a circle red }
function UnitGraphDot(const AGraph: TUnitGraph): string;

const
  { the scopes a bare unit name is looked for under, in this order (platform.cfg, -FN) }
  UnitScopes: array[0..3] of string = ('Winapi.', 'System.Win.', 'System.', 'Data.');

implementation

function TUnitGraph.IndexOf(const AName: string): Integer;
begin
  for var I := 0 to High(Units) do
    if not Units[I].IsProgram and SameText(Units[I].Name, AName) then
      Exit(I);
  for var Scope in UnitScopes do
    for var I := 0 to High(Units) do
      if not Units[I].IsProgram and SameText(Units[I].Name, Scope + AName) then
        Exit(I);
  Result := -1;
end;

function TUnitGraph.FindUse(AUnit, ATarget: Integer; out AUse: TUnitUse): Boolean;
begin
  for var Use in Units[AUnit].Used do
    if Use.Target = ATarget then
    begin
      AUse := Use;
      Exit(True);
    end;
  AUse := Default(TUnitUse);
  Result := False;
end;

function TUnitGraph.ShortestCycle(AGroup: Integer): TArray<Integer>;
begin
  Result := nil;
  var From: TArray<Integer>;
  SetLength(From, Length(Units));
  for var Start in Groups[AGroup] do
  begin
    { breadth first from Start until something uses it }
    for var I := 0 to High(From) do
      From[I] := -1;
    var Queue: TArray<Integer> := [Start];
    var Next := 0;
    var Last := -1;
    while (Next < Length(Queue)) and (Last < 0) do
    begin
      var Current := Queue[Next];
      Inc(Next);
      for var Use in Units[Current].Used do
      begin
        if not Use.InCycle then
          Continue;
        if Use.Target = Start then
        begin
          Last := Current;
          Break;
        end;
        if From[Use.Target] < 0 then
        begin
          From[Use.Target] := Current;
          Queue := Queue + [Use.Target];
        end;
      end;
    end;
    var Circle: TArray<Integer> := nil;
    while Last >= 0 do
    begin
      Circle := [Last] + Circle;
      Last := if Last = Start then -1 else From[Last];
    end;
    if (Circle <> nil) and ((Result = nil) or (Length(Circle) < Length(Result))) then
      Result := Circle;
    { no circle is shorter }
    if Length(Result) = 2 then
      Exit;
  end;
end;

type
  { Tarjan's strongly connected components, with a stack of its own: a chain of uses can be long }
  TGroupFinder = class
  private
    Order, Low, NextUse: TArray<Integer>;
    OnStack: TArray<Boolean>;
    Stack, Path: TList<Integer>;
    Counter: Integer;
    procedure Enter(AUnit: Integer);
  public
    constructor Create(ACount: Integer);
    destructor Destroy; override;
    procedure Visit(var AGraph: TUnitGraph; AStart: Integer);
  end;

constructor TGroupFinder.Create(ACount: Integer);
begin
  inherited Create;
  SetLength(Order, ACount);
  SetLength(Low, ACount);
  SetLength(NextUse, ACount);
  SetLength(OnStack, ACount);
  Stack := TList<Integer>.Create;
  Path := TList<Integer>.Create;
end;

destructor TGroupFinder.Destroy;
begin
  Path.Free;
  Stack.Free;
  inherited;
end;

procedure TGroupFinder.Enter(AUnit: Integer);
begin
  Inc(Counter);
  Order[AUnit] := Counter;
  Low[AUnit] := Counter;
  OnStack[AUnit] := True;
  Stack.Add(AUnit);
  Path.Add(AUnit);
end;

procedure TGroupFinder.Visit(var AGraph: TUnitGraph; AStart: Integer);
begin
  if Order[AStart] > 0 then
    Exit;
  Enter(AStart);
  while Path.Count > 0 do
  begin
    var Current := Path[Path.Count - 1];
    if NextUse[Current] < Length(AGraph.Units[Current].Used) then
    begin
      var Target := AGraph.Units[Current].Used[NextUse[Current]].Target;
      Inc(NextUse[Current]);
      if Target < 0 then
        Continue;
      if Order[Target] = 0 then
        Enter(Target)
      else if OnStack[Target] and (Order[Target] < Low[Current]) then
        Low[Current] := Order[Target];
      Continue;
    end;

    Path.Delete(Path.Count - 1);
    if Path.Count > 0 then
    begin
      var Before := Path[Path.Count - 1];
      if Low[Current] < Low[Before] then
        Low[Before] := Low[Current];
    end;
    if Low[Current] <> Order[Current] then
      Continue;
    { Current is the first of its group: the group is what is above it on the stack }
    var Members: TArray<Integer> := nil;
    var Member: Integer;
    repeat
      Member := Stack[Stack.Count - 1];
      Stack.Delete(Stack.Count - 1);
      OnStack[Member] := False;
      Members := [Member] + Members;
    until Member = Current;
    if Length(Members) > 1 then
    begin
      for var Index in Members do
        AGraph.Units[Index].Group := Length(AGraph.Groups);
      AGraph.Groups := AGraph.Groups + [Members];
    end;
  end;
end;

function BuildUnitGraph(const AOutlines: TArray<TOutline>; const AFileNames: TArray<string>): TUnitGraph;
begin
  Result := Default(TUnitGraph);
  var Count := Length(AOutlines);
  SetLength(Result.Units, Count);
  { the units by name; the first of two files of one name is meant }
  var Places := TDictionary<string, Integer>.Create;
  try
    for var I := 0 to Count - 1 do
    begin
      Result.Units[I].Name := ChangeFileExt(ExtractFileName(AFileNames[I]), '');
      Result.Units[I].FileName := AFileNames[I];
      Result.Units[I].Group := -1;
      var Kind := AOutlines[I].UnitKind;
      Result.Units[I].IsProgram := SameText(Kind, 'program') or SameText(Kind, 'library') or SameText(Kind, 'package');
      if not Result.Units[I].IsProgram then
        Places.TryAdd(LowerCase(Result.Units[I].Name), I);
    end;

    for var I := 0 to Count - 1 do
    begin
      var Root := AOutlines[I].Root;
      for var J := 0 to Root.Count - 1 do
        if Root[J].Kind = okUses then
          for var K := 0 to Root[J].Count - 1 do
          begin
            var Node := Root[J][K];
            var Use := Default(TUnitUse);
            Use.Name := Node.Name;
            Use.InImplementation := Node.InImplementation;
            Use.Line := Node.Line;
            Use.Column := Node.Column;
            Use.Target := -1;
            var Place: Integer;
            if Places.TryGetValue(LowerCase(Node.Name), Place) then
              Use.Target := Place
            else
              for var Scope in UnitScopes do
                if Places.TryGetValue(LowerCase(Scope + Node.Name), Place) then
                begin
                  Use.Target := Place;
                  Break;
                end;
            if Use.Target <> I then
              Result.Units[I].Used := Result.Units[I].Used + [Use];
          end;
    end;
  finally
    Places.Free;
  end;

  var Finder := TGroupFinder.Create(Count);
  try
    for var I := 0 to Count - 1 do
      Finder.Visit(Result, I);
  finally
    Finder.Free;
  end;
  for var I := 0 to Count - 1 do
    if Result.Units[I].Group >= 0 then
      for var J := 0 to High(Result.Units[I].Used) do
      begin
        var Target := Result.Units[I].Used[J].Target;
        Result.Units[I].Used[J].InCycle := (Target >= 0) and (Result.Units[Target].Group = Result.Units[I].Group);
      end;
end;

function UnitGraphDot(const AGraph: TUnitGraph): string;
begin
  var Lines := TStringList.Create;
  try
    Lines.Add('digraph uses {');
    Lines.Add('  node [shape=box];');
    for var Item in AGraph.Units do
      Lines.Add('  "' + Item.Name + '"' + (if Item.Group >= 0 then ' [color=red]' else '') + ';');
    for var Item in AGraph.Units do
      for var Use in Item.Used do
      begin
        if Use.Target < 0 then
          Continue;
        var Look := if Use.InImplementation then 'style=dashed' else '';
        if Use.InCycle then
          Look := Look + (if Look <> '' then ', ' else '') + 'color=red';
        Lines.Add('  "' + Item.Name + '" -> "' + AGraph.Units[Use.Target].Name + '"' +
          (if Look <> '' then ' [' + Look + ']' else '') + ';');
      end;
    Lines.Add('}');
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

end.
