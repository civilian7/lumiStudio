unit LumiProjectEdit;

{ lumi remove, rename and info: what is in a project that is there, taken out, named anew and told. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Json;
{$ENDREGION}

type
  TProjectChange = record
    { files written, renamed (the new name) and deleted }
    Changed, Deleted: TArray<string>;
    { what is left for a person: a unit that still uses the removed one }
    Notes: TArray<string>;
  end;

{ Takes a unit, or the unit of a form, out of the project in AFolder: the program's uses clause and CreateForm lines, a
  package's contains. AName is the unit's or the form's name. The files stay unless ADeleteFiles, which takes only files of
  the project itself: not those of its tests or packages, nor of another project in a folder below.
  Raises, having changed nothing, when there is no such unit or form, when the uses clause has it where no edit is right
  in every case, when a file cannot be written and, with ADeleteFiles, while a test or another program uses the unit }
function RemoveFromProject(const AFolder, AName: string; ADeleteFiles: Boolean): TProjectChange;

{ Names a unit, or a form, frame or data module, of the project in AFolder anew, in every source of the project and its
  tests (a project below whose "paths" reach into AFolder) and own packages; another project below is left alone. A
  form's unit follows when it is named after it (OrderForm in OrderUnit), or AUnit names the new one; a unit's test unit (OrderUnitTests) follows its
  unit. Only identifiers change: comments and texts stay, and so does a member of a class that is called like the form or
  the unit (Notes names those). Raises, having changed nothing, when there is no such name, the new one is taken or
  cannot be one (LumiNames), or a file cannot be written }
function RenameInProject(const AFolder, AOld, ANew, AUnit: string): TProjectChange;

{ What the project in AFolder is made of: name, kind, main file, configurations, version, output folder, units and
  forms. The caller frees it }
function ProjectInfo(const AFolder: string): TJsonObject;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.StrUtils, System.RegularExpressions, System.Generics.Collections, LumiProjectFile,
  LumiNewProject, LumiProjectPackages, LumiPackageText, LumiUses, LumiAdd, LumiNames, LumiFileChange;
{$ENDREGION}

type
  TFormEntry = record
    Name, ClassName_, UnitFile, FormFile: string;
  end;

{ the folders the texts of ASettings (a project in AFolder) under AKey name }
function FoldersIn(ASettings: TJsonObject; const AFolder, AKey: string): TArray<string>;
begin
  Result := nil;
  if Assigned(ASettings) and (ASettings.Types[AKey] = jdtArray) then
    for var I := 0 to ASettings.A[AKey].Count - 1 do
      Result := Result + [ExcludeTrailingPathDelimiter(ExpandFileName(TPath.Combine(AFolder,
        ASettings.A[AKey].S[I].Replace('/', '\'))))];
end;

{ whether the project in AFolder takes units of the one in AOther, above it: its "paths" name that folder or another one
  of it, as a test project's do }
function UsesFoldersOf(const AFolder, AOther: string): Boolean;
begin
  Result := False;
  var Settings := autofree ParseJsonObject(ReadProjectText(ProjectFileOf(AFolder)));
  for var Path in FoldersIn(Settings, AFolder, 'paths') do
    if (Path + '\').StartsWith(AOther + '\', True) and not (Path + '\').StartsWith(AFolder + '\', True) then
      Exit(True);
end;

{ the sources of the project: .pas, .fpr, .fpk and .form files in AFolder and below, but for the build's output and git's,
  and for a folder below that holds another project. AUsers: those of the projects below that go with this one, its
  tests and its own packages }
function SourcesOf(const AFolder: string; out AUsers: TArray<string>): TArray<string>;
begin
  Result := nil;
  AUsers := nil;
  var Settings := autofree ParseJsonObject(ReadProjectText(ProjectFileOf(AFolder)));
  var Packages := FoldersIn(Settings, AFolder, LinkedPackagesKey) + FoldersIn(Settings, AFolder, LoadedPackagesKey);
  { the folders to read, and whether each is such a project's }
  var Folders: TArray<string> := [AFolder];
  var IsUser: TArray<Boolean> := [False];
  var Next := 0;
  while Next < Length(Folders) do
  begin
    var Folder := Folders[Next];
    var OfUser := IsUser[Next];
    Inc(Next);
    for var FileName in TDirectory.GetFiles(Folder) do
      if MatchText(ExtractFileExt(FileName), ['.pas', '.form', ProgramFileExtension, PackageFileExtension]) then
        if OfUser then
          AUsers := AUsers + [FileName]
        else
          Result := Result + [FileName];
    for var Below in TDirectory.GetDirectories(Folder) do
    begin
      var Name := ExtractFileName(Below);
      if Name.StartsWith('.') or MatchText(Name, ['out', '__history']) then
        Continue;
      var HasProject := HasProjectFile(Below);
      if HasProject and not MatchText(Below, Packages) and not UsesFoldersOf(Below, AFolder) then
        Continue;
      Folders := Folders + [Below];
      IsUser := IsUser + [OfUser or HasProject];
    end;
  end;
end;

{ the form a .form file holds; False when it names none }
function FormOf(const AFormFile: string; out AForm: TFormEntry): Boolean;
begin
  var Bom: Boolean;
  var Named := TRegEx.Match(ReadSource(AFormFile, Bom),
    '(?m)^\s*(?:form|frame|module|inherited)\s+(\w+)\s*:\s*(\w+)');
  Result := Named.Success;
  if not Result then
    Exit;
  AForm.Name := Named.Groups[1].Value;
  AForm.ClassName_ := Named.Groups[2].Value;
  AForm.FormFile := AFormFile;
  AForm.UnitFile := ChangeFileExt(AFormFile, '.pas');
end;

function FormsOf(const ASources: TArray<string>): TArray<TFormEntry>;
begin
  Result := nil;
  for var FileName in ASources do
  begin
    var Form: TFormEntry;
    if SameText(ExtractFileExt(FileName), '.form') and FormOf(FileName, Form) then
      Result := Result + [Form];
  end;
end;

{ the file of the unit AName: the project's own folder first, then the folders below it; '' none }
function UnitFileOf(const AFolder, AName: string; const ASources: TArray<string>): string;
begin
  Result := TPath.Combine(AFolder, AName + '.pas');
  if FileExists(Result) then
    Exit;
  Result := '';
  for var FileName in ASources do
    if SameText(ExtractFileName(FileName), AName + '.pas') then
      Exit(FileName);
end;

function RemoveFromProject(const AFolder, AName: string; ADeleteFiles: Boolean): TProjectChange;
begin
  Result := Default(TProjectChange);
  var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  var Main := MainOf(Folder);
  var Users: TArray<string>;
  var Sources := SourcesOf(Folder, Users);
  var UnitFile := UnitFileOf(Folder, AName, Sources);
  if UnitFile = '' then
    for var Form in FormsOf(Sources) do
      if SameText(Form.Name, AName) then
        UnitFile := Form.UnitFile;
  if (UnitFile = '') or not FileExists(UnitFile) then
    raise Exception.Create('no unit or form ' + AName + ' in ' + Folder);
  if SameText(UnitFile, Main) then
    raise Exception.Create('the main file cannot be removed');
  var UnitName := ChangeFileExt(ExtractFileName(UnitFile), '');

  var Bom: Boolean;
  var Source := ReadSource(Main, Bom);
  var Before := Source;
  if IsPackageFileName(Main) then
    Source := WithoutPackageEntry(Source, PackageContains, UnitName)
  else
  begin
    var Edit: TTextEdit;
    { more than once: in two branches of a condition }
    while RemoveUsesEdit(Source, UnitName, Edit) do
      Source := ApplyEdit(Source, Edit);
    if UsesUnit(Source, UnitName) then
      raise Exception.Create('the uses clause of ' + ExtractFileName(Main) + ' has ' + UnitName + ' beside a condition ' +
        'its comma is not in: take it out by hand');
    var FormFile := ChangeFileExt(UnitFile, '.form');
    var Form: TFormEntry;
    var UnderCondition: Boolean;
    if FileExists(FormFile) and FormOf(FormFile, Form) then
      while RemoveCreateFormEdit(Source, Form.Name, Edit, UnderCondition) do
      begin
        Source := ApplyEdit(Source, Edit);
        if UnderCondition then
          Result.Notes := Result.Notes + [ExtractFileName(Main) + ': the condition ' + Form.Name + ' was made under is ' +
            'still there, with nothing to do'];
      end;
  end;
  var InProject := Source <> Before;
  if not InProject and not ADeleteFiles then
    raise Exception.Create(UnitName + ' is not in ' + ExtractFileName(Main));

  { who still names it: a build would not find it }
  var Holders := '';
  for var FileName in Sources + Users do
  begin
    if SameText(ExtractFileExt(FileName), '.form') or SameText(FileName, UnitFile) or SameText(FileName, Main) then
      Continue;
    var OtherBom: Boolean;
    if not UsesUnit(ReadSource(FileName, OtherBom), UnitName) then
      Continue;
    var Relative := ExtractRelativePath(IncludeTrailingPathDelimiter(Folder), FileName);
    Result.Notes := Result.Notes + [Relative + ' still uses ' + UnitName];
    if MatchText(FileName, Users) or not SameText(ExtractFileExt(FileName), '.pas') then
      Holders := Holders + (if Holders = '' then '' else ', ') + Relative;
  end;
  if ADeleteFiles and (Holders <> '') then
    raise Exception.Create(Holders + ' still uses ' + UnitName + ': nothing was deleted. Take it out of there first, or ' +
      'remove without --delete');

  var Change := autofree TFileChange.Create;
  if InProject then
  begin
    Change.Write(Main, SourceBytes(Main, Source, Bom));
    Result.Changed := [Main];
  end;
  if ADeleteFiles then
    for var FileName in [UnitFile, ChangeFileExt(UnitFile, '.form')] do
      if FileExists(FileName) then
      begin
        Change.Delete(FileName);
        Result.Deleted := Result.Deleted + [FileName];
      end;
  Change.Apply;
end;

{ ACode, a part of a form file outside its texts and comments, with the names of ARenaming }
function RenameInFormCode(const ACode: string; const ARenaming: TRenaming): string;
begin
  Result := ACode;
  for var Renamed in ARenaming.Units do
    if not SameStr(Renamed.OldName, Renamed.NewName) and ACode.Contains(Renamed.OldName, True) then
      for var Name in Renamed.Declared do
        Result := TRegEx.Create('(?i)(?<![\w.])' + Renamed.OldName.Replace('.', '\.') + '(?=\.' + Name + '(?!\w))')
          .Replace(Result, Renamed.NewName);
  for var Name in ARenaming.Names do
  begin
    { the form's own header }
    Result := TRegEx.Create('(?im)^(\s*(?:form|frame|module|inherited)\s+)' + Name.Key + '(?=\s*:)').Replace(Result, '$1' + Name.Value);
    { a class or a form that is named; not a component or a property called so }
    Result := TRegEx.Create('(?i)(?<![\w.])' + Name.Key + '(?!\w)(?!\s*[:=])').Replace(Result, Name.Value);
    for var Renamed in ARenaming.Units do
      Result := TRegEx.Create('(?i)(?<![\w.])(' + Renamed.NewName.Replace('.', '\.') + '\.)' + Name.Key + '(?!\w)')
        .Replace(Result, '$1' + Name.Value);
  end;
end;

{ a form file with the names of ARenaming: its own header, the classes of its objects and "Name." of a module. Texts and
  comments stay }
function RenameInForm(const AText: string; const ARenaming: TRenaming): string;
begin
  Result := '';
  var Start := 1;
  var I := 1;
  while I <= Length(AText) do
  begin
    { what the code ends at: a text, a block of one, a comment; Stop is behind it }
    var Stop := 0;
    var Two := Copy(AText, I, 2);
    if Copy(AText, I, 3) = '"""' then
    begin
      Stop := Pos('"""', AText, I + 3);
      if Stop > 0 then
        Inc(Stop, 3);
    end
    else if AText[I] = '"' then
    begin
      Stop := I + 1;
      while (Stop <= Length(AText)) and not CharInSet(AText[Stop], ['"', #10]) do
        Inc(Stop, if AText[Stop] = '\' then 2 else 1);
      Inc(Stop);
    end
    else if Two = '//' then
      Stop := Pos(#10, AText, I)
    else if Two = '/*' then
    begin
      Stop := Pos('*/', AText, I + 2);
      if Stop > 0 then
        Inc(Stop, 2);
    end
    else
    begin
      Inc(I);
      Continue;
    end;
    if (Stop = 0) or (Stop > Length(AText)) then
      Stop := Length(AText) + 1;
    Result := Result + RenameInFormCode(Copy(AText, Start, I - Start), ARenaming) + Copy(AText, I, Stop - I);
    Start := Stop;
    I := Stop;
  end;
  Result := Result + RenameInFormCode(Copy(AText, Start, MaxInt), ARenaming);
end;

{ the unit of AFile in a renaming, with what its interface declares }
function RenamedUnit(const AFile, AOld, ANew: string): TRenamedUnit;
begin
  Result.OldName := AOld;
  Result.NewName := ANew;
  Result.Declared := nil;
  var Bom: Boolean;
  var Lines := autofree TStringList.Create;
  IndexInterface(ReadSource(AFile, Bom), AOld, Lines);
  for var Line in Lines do
    Result.Declared := Result.Declared + [Copy(Line, 1, Pos(#9, Line) - 1)];
end;

function RenameInProject(const AFolder, AOld, ANew, AUnit: string): TProjectChange;
begin
  Result := Default(TProjectChange);
  var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  var Main := MainOf(Folder);
  if SameText(AOld, ANew) then
    raise Exception.Create('the new name is the old one');
  var Users: TArray<string>;
  var Sources := SourcesOf(Folder, Users);
  Sources := Sources + Users;
  var Forms := FormsOf(Sources);

  var Renaming := Default(TRenaming);
  var OldUnit := '';
  var NewUnit := '';
  var UnitFile := UnitFileOf(Folder, AOld, Sources);
  if UnitFile <> '' then
  begin
    CheckNameIn(Main, ANew, True);
    OldUnit := ChangeFileExt(ExtractFileName(UnitFile), '');
    NewUnit := ANew;
    if AUnit <> '' then
      raise Exception.Create('--unit goes with a form''s name');
  end
  else
  begin
    CheckNameIn(Main, ANew);
    var Found := False;
    for var Form in Forms do
      if SameText(Form.Name, AOld) then
      begin
        Found := True;
        UnitFile := Form.UnitFile;
        Renaming.Names := [TPair<string, string>.Create(Form.Name, ANew),
          TPair<string, string>.Create(Form.ClassName_, 'T' + ANew)];
        OldUnit := ChangeFileExt(ExtractFileName(UnitFile), '');
        NewUnit := OldUnit;
        if AUnit <> '' then
          NewUnit := AUnit
        else if SameText(OldUnit, DefaultUnitFor(Form.Name)) then
          NewUnit := DefaultUnitFor(ANew)
        else if SameText(OldUnit, Form.Name + 'Unit') then
          NewUnit := ANew + 'Unit';
      end;
    if not Found then
      raise Exception.Create('no unit or form ' + AOld + ' in ' + Folder);
    for var Form in Forms do
      if SameText(Form.Name, ANew) then
        raise Exception.Create('there is a form ' + ANew + ' already');
    if not FileExists(UnitFile) then
      raise Exception.Create('the form has no unit beside it: ' + UnitFile);
  end;

  var Moves: TArray<TPair<string, string>> := nil;
  var AddUnit := procedure(const AFile, AFrom, ATo: string)
    begin
      CheckNameIn(Main, ATo, True);
      if UnitFileOf(Folder, ATo, Sources) <> '' then
        raise Exception.Create('there is a unit ' + ATo + ' already');
      Renaming.Units := Renaming.Units + [RenamedUnit(AFile, AFrom, ATo)];
      for var Extension in ['.pas', '.form'] do
      begin
        var Source := ChangeFileExt(AFile, Extension);
        if FileExists(Source) then
        begin
          Moves := Moves + [TPair<string, string>.Create(Source, TPath.Combine(ExtractFileDir(AFile), ATo + Extension))];
          Renaming.Files := Renaming.Files + [TPair<string, string>.Create(AFrom + Extension, ATo + Extension)];
        end;
      end;
    end;
  if not SameText(NewUnit, OldUnit) then
  begin
    AddUnit(UnitFile, OldUnit, NewUnit);
    var TestFile := UnitFileOf(Folder, OldUnit + 'Tests', Sources);
    if TestFile <> '' then
    begin
      AddUnit(TestFile, OldUnit + 'Tests', NewUnit + 'Tests');
      if not OldUnit.Contains('.') and not NewUnit.Contains('.') then
        Renaming.Names := Renaming.Names + [TPair<string, string>.Create('T' + OldUnit + 'Tests', 'T' + NewUnit + 'Tests')];
    end;
  end
  else
    { it keeps its name, and may stand before the form's }
    Renaming.Units := [RenamedUnit(UnitFile, OldUnit, OldUnit)];

  { every new text first: a file that cannot be read, or cannot hold the new name, leaves the project as it was }
  var Change := autofree TFileChange.Create;
  for var FileName in Sources do
  begin
    var Bom: Boolean;
    var Members: TArray<string> := nil;
    var Text := ReadSource(FileName, Bom);
    var NewText := if SameText(ExtractFileExt(FileName), '.form') then RenameInForm(Text, Renaming)
      else RenameIdentifiers(Text, Renaming, Members);
    for var Member in Members do
      Result.Notes := Result.Notes + [ExtractRelativePath(IncludeTrailingPathDelimiter(Folder), FileName) +
        ' has a member called ' + Member + ' in a class: the name was left as it is there'];
    if NewText = Text then
      Continue;
    Change.Write(FileName, SourceBytes(FileName, NewText, Bom));
    var Name := FileName;
    for var Move in Moves do
      if SameText(Move.Key, Name) then
        Name := Move.Value;
    Result.Changed := Result.Changed + [Name];
  end;
  for var Move in Moves do
  begin
    Change.Move(Move.Key, Move.Value);
    if not MatchText(Move.Value, Result.Changed) then
      Result.Changed := Result.Changed + [Move.Value];
  end;
  Change.Apply;
end;

function ProjectInfo(const AFolder: string): TJsonObject;
begin
  var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  var Main := MainOf(Folder);
  var Settings := autofree ParseJsonObject(TFile.ReadAllText(ProjectFileOf(Folder), TEncoding.UTF8));
  var Relative := function(const AFile: string): string
    begin
      Result := ExtractRelativePath(IncludeTrailingPathDelimiter(Folder), AFile).Replace('\', '/');
    end;

  var Active := if Settings.Types['configuration'] = jdtString then Settings.S['configuration'] else '';
  var Output := '';
  var Version := '';
  var Kind := ProjectKindOf(Folder);
  Result := TJsonObject.Create;
  Result.S['name'] := ProjectNameOf(Folder);
  Result.S['folder'] := Folder;
  Result.S['projectFile'] := ExtractFileName(ProjectFileOf(Folder));
  Result.S['main'] := Relative(Main);
  Result.S['kind'] := Kind;
  if Settings.Types['configurations'] = jdtObject then
    for var I := 0 to Settings.O['configurations'].Count - 1 do
      Result.A['configurations'].Add(Settings.O['configurations'].Names[I]);
  Result.S['configuration'] := Active;
  if Settings.Types['versionInfo'] = jdtObject then
    if Settings.O['versionInfo'].Types['version'] = jdtString then
      Version := Settings.O['versionInfo'].S['version'];
  Result.S['version'] := Version;
  if Settings.Types['outputDir'] = jdtString then
    Output := Settings.S['outputDir'].Replace('$(CONFIG)', Active).Replace('$(Config)', Active);
  Result.S['outputDir'] := if Trim(Output) = '' then 'out' else Output.Replace('\', '/');
  for var Key in ['paths', 'packages', 'loadedPackages', 'defines'] do
    if Settings.Types[Key] = jdtArray then
      Result.A[Key] := Settings.A[Key].Clone;

  var Users: TArray<string>;
  var Sources := SourcesOf(Folder, Users);
  var Bom: Boolean;
  var Program_ := ReadSource(Main, Bom);
  var Listed: TArray<string> := nil;
  if IsPackageFileName(Main) then
  begin
    for var Entry in PackageEntries(Program_, PackageContains) do
      Listed := Listed + [PackageEntryName(Entry)];
    for var Entry in PackageEntries(Program_, PackageRequires) do
      Result.A['requires'].Add(PackageEntryName(Entry));
  end
  else
  begin
    var Clause := TRegEx.Match(Program_, '(?is)^\s*uses\b([^;]*);', [roMultiLine]);
    if Clause.Success then
      for var Entry in TRegEx.Replace(Clause.Groups[1].Value, '(?s)\{.*?\}|//[^\n]*', '').Split([',']) do
      begin
        var Name := TRegEx.Match(Entry, '[\w.]+');
        if Name.Success then
          Listed := Listed + [Name.Value];
      end;
  end;
  var Forms := FormsOf(Sources);
  var Units := Result.A['units'];
  for var Name in Listed do
  begin
    var UnitFile := UnitFileOf(Folder, Name, Sources);
    { the platform's units are not the project's }
    if UnitFile = '' then
      Continue;
    var Item := Units.AddObject;
    Item.S['name'] := Name;
    Item.S['file'] := Relative(UnitFile);
    for var Form in Forms do
      if SameText(Form.UnitFile, UnitFile) then
      begin
        Item.S['form'] := Form.Name;
        Item.S['class'] := Form.ClassName_;
      end;
  end;
  var Made := Result.A['autoCreate'];
  for var Match in TRegEx.Matches(Program_, '(?i)Application\.CreateForm\(\s*\w+\s*,\s*(\w+)\s*\)') do
    Made.Add(Match.Groups[1].Value);
end;

end.
