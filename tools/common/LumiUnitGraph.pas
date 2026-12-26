unit LumiUnitGraph;

{ lumi uses: a project's units and what each uses (Insight.UnitGraph) from the sources on disk, as text and as JSON,
  and why a unit is there - the shortest way to it from the program, through the platform's compiled units too. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.Json, Insight.Outline, Insight.UnitGraph,
  LumiAbi;
{$ENDREGION}

type
  { a step of the way to a unit: Name uses the next step's unit, on Line of FileName ('' and 0: a compiled unit) }
  TWhyStep = record
    Name, FileName: string;
    Line, Column: Integer;
    InImplementation: Boolean;
  end;

function UnitGraphOfFiles(const AFiles: TArray<string>): TUnitGraph;
{ a line a unit: its name, what it uses of the project; "(implementation)" after the ones used only there }
function UnitGraphText(const AGraph: TUnitGraph): string;
(* {"units": [{"name", "file", "uses": [{"name", "line", "implementation", "project", "cycle"}]}], "cycles": [[names]]} *)
function UnitGraphJson(const AGraph: TUnitGraph): TJsonObject;
{ a circle in words: A > B (implementation) > A }
function CycleText(const AGraph: TUnitGraph; const ACycle: TArray<Integer>): string;
{ the way from the program (every unit when there is none) to AUnit, both ends in it; nil: nothing leads to it.
  APpuFolders: where the compiled units are, each with its final backslash }
function WhyUnit(const AGraph: TUnitGraph; const AUnit: string; const APpuFolders: TArray<string>): TArray<TWhyStep>;

implementation

function UnitGraphOfFiles(const AFiles: TArray<string>): TUnitGraph;
begin
  var Outlines := TObjectList<TOutline>.Create(True);
  try
    var Text := autofree TStringList.Create;
    for var FileName in AFiles do
    begin
      Text.LoadFromFile(FileName, TEncoding.UTF8);
      Outlines.Add(ParseOutline(Text.Text));
    end;
    Result := BuildUnitGraph(Outlines.ToArray, AFiles);
  finally
    Outlines.Free;
  end;
end;

function UnitGraphText(const AGraph: TUnitGraph): string;
begin
  var Lines := autofree TStringList.Create;
  for var Item in AGraph.Units do
  begin
    var Used := '';
    for var Use in Item.Used do
      if Use.Target >= 0 then
        Used := Used + (if Used <> '' then ', ' else '') + AGraph.Units[Use.Target].Name +
          (if Use.InImplementation then ' (implementation)' else '');
    Lines.Add(Item.Name + (if Used <> '' then ': ' + Used else ''));
  end;
  Result := Lines.Text;
end;

function UnitGraphJson(const AGraph: TUnitGraph): TJsonObject;
begin
  Result := TJsonObject.Create;
  var UnitList := Result.A['units'];
  for var Item in AGraph.Units do
  begin
    var Entry := TJsonObject.Create;
    UnitList.Add(Entry);
    Entry.S['name'] := Item.Name;
    Entry.S['file'] := Item.FileName;
    var UseList := Entry.A['uses'];
    for var Use in Item.Used do
    begin
      var UseEntry := TJsonObject.Create;
      UseList.Add(UseEntry);
      UseEntry.S['name'] := if Use.Target >= 0 then AGraph.Units[Use.Target].Name else Use.Name;
      UseEntry.I['line'] := Use.Line;
      UseEntry.B['implementation'] := Use.InImplementation;
      UseEntry.B['project'] := Use.Target >= 0;
      UseEntry.B['cycle'] := Use.InCycle;
    end;
  end;
  var Cycles := Result.A['cycles'];
  for var Group in AGraph.Groups do
  begin
    var Names := TJsonArray.Create;
    Cycles.Add(Names);
    for var Index in Group do
      Names.Add(AGraph.Units[Index].Name);
  end;
end;

function CycleText(const AGraph: TUnitGraph; const ACycle: TArray<Integer>): string;
begin
  Result := '';
  for var I := 0 to High(ACycle) do
  begin
    var Next := ACycle[(I + 1) mod Length(ACycle)];
    var Use: TUnitUse;
    AGraph.FindUse(ACycle[I], Next, Use);
    if I = 0 then
      Result := AGraph.Units[ACycle[0]].Name;
    Result := Result + ' > ' + AGraph.Units[Next].Name + (if Use.InImplementation then ' (implementation)' else '');
  end;
end;

{ the compiled unit AName is, spelled as on disk ('' : there is none) }
function CompiledUnit(const AName: string; const AFolders: TArray<string>): string;
begin
  for var Folder in AFolders do
  begin
    var Found: TSearchRec;
    if FindFirst(Folder + AName + '.ppu', faAnyFile, Found) = 0 then
    begin
      FindClose(Found);
      Exit(Folder + Found.Name);
    end;
  end;
  Result := '';
end;

function WhyUnit(const AGraph: TUnitGraph; const AUnit: string; const APpuFolders: TArray<string>): TArray<TWhyStep>;
type
  TPlace = record
    Step: TWhyStep;
    { its unit of the graph (-1: a compiled one, Ppu its file) and the place it was reached from }
    Index, Before: Integer;
    Ppu: string;
  end;
begin
  Result := nil;
  var Places := autofree TList<TPlace>.Create;
  var Seen := autofree TDictionary<string, Boolean>.Create;

  { a unit's name as it is known: the project's, else a compiled one's, by itself or under a scope }
  var Resolve := procedure(const AName: string; var APlace: TPlace)
    begin
      APlace.Step.Name := AName;
      APlace.Ppu := '';
      APlace.Index := AGraph.IndexOf(AName);
      if APlace.Index >= 0 then
      begin
        APlace.Step.Name := AGraph.Units[APlace.Index].Name;
        Exit;
      end;
      APlace.Ppu := CompiledUnit(AName, APpuFolders);
      for var Scope in UnitScopes do
        if APlace.Ppu = '' then
          APlace.Ppu := CompiledUnit(Scope + AName, APpuFolders);
      if APlace.Ppu <> '' then
        APlace.Step.Name := ChangeFileExt(ExtractFileName(APlace.Ppu), '');
    end;

  var Wanted := Default(TPlace);
  Resolve(AUnit, Wanted);

  for var OnlyPrograms in [True, False] do
    if Places.Count = 0 then
      for var I := 0 to High(AGraph.Units) do
        if AGraph.Units[I].IsProgram or not OnlyPrograms then
        begin
          var Start := Default(TPlace);
          Start.Step.Name := AGraph.Units[I].Name;
          Start.Index := I;
          Start.Before := -1;
          Places.Add(Start);
          if not AGraph.Units[I].IsProgram then
            Seen.AddOrSetValue(LowerCase(Start.Step.Name), True);
        end;

  var Next := 0;
  while Next < Places.Count do
  begin
    var Current := Places[Next];
    if SameText(Current.Step.Name, Wanted.Step.Name) and
      ((Current.Index < 0) or not AGraph.Units[Current.Index].IsProgram) then
    begin
      var At := Next;
      { Before's step holds where it uses this one }
      while At >= 0 do
      begin
        var Step := Default(TWhyStep);
        Step.Name := Places[At].Step.Name;
        if Result <> nil then
        begin
          var After := Places[At];
          if After.Index >= 0 then
            for var Use in AGraph.Units[After.Index].Used do
            begin
              var Named := Default(TPlace);
              Resolve(Use.Name, Named);
              if SameText(Named.Step.Name, Result[0].Name) then
              begin
                Step.FileName := AGraph.Units[After.Index].FileName;
                Step.Line := Use.Line;
                Step.Column := Use.Column;
                Step.InImplementation := Use.InImplementation;
                Break;
              end;
            end;
        end;
        Result := [Step] + Result;
        At := Places[At].Before;
      end;
      Exit;
    end;

    var Names: TArray<string> := nil;
    if Current.Index >= 0 then
    begin
      for var Use in AGraph.Units[Current.Index].Used do
        Names := Names + [Use.Name];
    end
    else if Current.Ppu <> '' then
      Names := PpuUsedUnits(Current.Ppu);
    for var Name in Names do
    begin
      var Found := Default(TPlace);
      Resolve(Name, Found);
      Found.Before := Next;
      if Seen.TryAdd(LowerCase(Found.Step.Name), True) then
        Places.Add(Found);
    end;
    Inc(Next);
  end;
end;

end.
