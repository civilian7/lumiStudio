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
  package's contains. AName is the unit's or the form's name. The files stay unless ADeleteFiles.
  Raises, having written nothing, when there is no such unit or form }
function RemoveFromProject(const AFolder, AName: string; ADeleteFiles: Boolean): TProjectChange;

{ Names a unit, or a form, frame or data module, of the project in AFolder anew, in every source of the project (its
  tests folder too). A form's unit follows when it is named after it (OrderForm in OrderUnit), or AUnit names the new
  one; a unit's test unit (OrderUnitTests) follows its unit. Only identifiers change: comments and texts stay.
  Raises, having written nothing, when there is no such name or the new one is taken }
function RenameInProject(const AFolder, AOld, ANew, AUnit: string): TProjectChange;

{ What the project in AFolder is made of: name, kind, main file, configurations, version, output folder, units and
  forms. The caller frees it }
function ProjectInfo(const AFolder: string): TJsonObject;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.RegularExpressions, System.Generics.Collections, LumiProjectFile,
  LumiNewProject, LumiPackageText, LumiUses, LumiAdd;
{$ENDREGION}

type
  TFormEntry = record
    Name, ClassName_, UnitFile, FormFile: string;
  end;

{ the sources of the project: .pas, .fpr, .fpk and .form files below AFolder, but for the build's output and git's }
function SourcesOf(const AFolder: string): TArray<string>;
begin
  Result := nil;
  var Base := IncludeTrailingPathDelimiter(AFolder);
  for var FileName in TDirectory.GetFiles(AFolder, '*', TSearchOption.soAllDirectories) do
  begin
    var Extension := LowerCase(ExtractFileExt(FileName));
    if (Extension <> '.pas') and (Extension <> '.form') and (Extension <> ProgramFileExtension) and
      (Extension <> PackageFileExtension) then
      Continue;
    var Relative := '\' + LowerCase(Copy(FileName, Length(Base) + 1, MaxInt));
    if Relative.Contains('\out\') or Relative.Contains('\.git\') or Relative.Contains('\__history\') then
      Continue;
    Result := Result + [FileName];
  end;
end;

{ the form a .form file holds; False when it names none }
function FormOf(const AFormFile: string; out AForm: TFormEntry): Boolean;
begin
  var Named := TRegEx.Match(TFile.ReadAllText(AFormFile, TEncoding.UTF8),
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
  var Sources := SourcesOf(Folder);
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
    if RemoveUsesEdit(Source, UnitName, Edit) then
      Source := ApplyEdit(Source, Edit);
    var FormFile := ChangeFileExt(UnitFile, '.form');
    var Form: TFormEntry;
    if FileExists(FormFile) and FormOf(FormFile, Form) then
      Source := TRegEx.Create('(?im)^[ \t]*Application\.CreateForm\(\s*\w+\s*,\s*' + Form.Name +
        '\s*\)\s*;[ \t]*\r?\n').Replace(Source, '');
  end;
  var InProject := Source <> Before;
  if InProject then
  begin
    WriteSource(Main, Source, Bom);
    Result.Changed := [Main];
  end
  else if not ADeleteFiles then
    raise Exception.Create(UnitName + ' is not in ' + ExtractFileName(Main));

  { who still names it: a build would not find it }
  for var FileName in Sources do
    if SameText(ExtractFileExt(FileName), '.pas') and not SameText(FileName, UnitFile) then
    begin
      var OtherBom: Boolean;
      var Edit: TTextEdit;
      var Text := ReadSource(FileName, OtherBom);
      var Uses_ := RemoveUsesEdit(Text, UnitName, Edit);
      { the implementation's clause too }
      var At := TRegEx.Match(Text, '(?im)^\s*implementation\b');
      if not Uses_ and At.Success then
        Uses_ := TRegEx.IsMatch(Copy(Text, At.Index, MaxInt), '(?is)\buses\b[^;]*\b' + UnitName + '\b[^;]*;');
      if Uses_ then
        Result.Notes := Result.Notes + [ExtractRelativePath(IncludeTrailingPathDelimiter(Folder), FileName) +
          ' still uses ' + UnitName];
    end;

  if ADeleteFiles then
    for var FileName in [UnitFile, ChangeFileExt(UnitFile, '.form')] do
      if FileExists(FileName) then
      begin
        TFile.Delete(FileName);
        Result.Deleted := Result.Deleted + [FileName];
      end;
end;

{ a form file with the names of ANames: the object's own header, the types of its objects and "Name." of a module,
  outside its texts }
function RenameInForm(const AText: string; const ANames: TArray<TPair<string, string>>): string;
begin
  var Parts := AText.Split(['"']);
  { the odd parts are inside quotes; \" stays inside }
  var Inside := False;
  for var I := 0 to High(Parts) do
  begin
    if not Inside then
      for var Name in ANames do
        Parts[I] := TRegEx.Create('(?i)(?<![\w.])' + Name.Key + '(?!\w)').Replace(Parts[I], Name.Value);
    if not (Inside and Parts[I].EndsWith('\')) then
      Inside := not Inside;
  end;
  Result := string.Join('"', Parts);
end;

function RenameInProject(const AFolder, AOld, ANew, AUnit: string): TProjectChange;
begin
  Result := Default(TProjectChange);
  var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  var Main := MainOf(Folder);
  if not IsValidIdent(ANew) then
    raise Exception.Create(ANew + ' is not a name a unit or a form can have');
  if SameText(AOld, ANew) then
    raise Exception.Create('the new name is the old one');
  var Sources := SourcesOf(Folder);
  var Forms := FormsOf(Sources);

  var Names: TArray<TPair<string, string>> := nil;
  var OldUnit := '';
  var NewUnit := '';
  var UnitFile := UnitFileOf(Folder, AOld, Sources);
  if UnitFile <> '' then
  begin
    OldUnit := ChangeFileExt(ExtractFileName(UnitFile), '');
    NewUnit := ANew;
    if AUnit <> '' then
      raise Exception.Create('--unit goes with a form''s name');
  end
  else
  begin
    var Found := False;
    for var Form in Forms do
      if SameText(Form.Name, AOld) then
      begin
        Found := True;
        UnitFile := Form.UnitFile;
        Names := [TPair<string, string>.Create(Form.Name, ANew),
          TPair<string, string>.Create(Form.ClassName_, 'T' + ANew)];
        OldUnit := ChangeFileExt(ExtractFileName(UnitFile), '');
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
  end;

  var Moves: TArray<TPair<string, string>> := nil;
  var FileNames: TArray<TPair<string, string>> := nil;
  var AddUnit := procedure(const AFile, AFrom, ATo: string)
    begin
      if not IsValidIdent(ATo) then
        raise Exception.Create(ATo + ' is not a name a unit can have');
      if UnitFileOf(Folder, ATo, Sources) <> '' then
        raise Exception.Create('there is a unit ' + ATo + ' already');
      Names := Names + [TPair<string, string>.Create(AFrom, ATo)];
      for var Extension in ['.pas', '.form'] do
      begin
        var Source := ChangeFileExt(AFile, Extension);
        if FileExists(Source) then
        begin
          var Target := TPath.Combine(ExtractFileDir(AFile), ATo + Extension);
          Moves := Moves + [TPair<string, string>.Create(Source, Target)];
          FileNames := FileNames + [TPair<string, string>.Create(AFrom + Extension, ATo + Extension)];
        end;
      end;
    end;
  if (NewUnit <> '') and not SameText(NewUnit, OldUnit) then
  begin
    AddUnit(UnitFile, OldUnit, NewUnit);
    var TestFile := UnitFileOf(Folder, OldUnit + 'Tests', Sources);
    if TestFile <> '' then
    begin
      AddUnit(TestFile, OldUnit + 'Tests', NewUnit + 'Tests');
      Names := Names + [TPair<string, string>.Create('T' + OldUnit + 'Tests', 'T' + NewUnit + 'Tests')];
    end;
  end;

  { every new text first, then they are written: a file that cannot be read leaves the project as it was }
  var Texts: TArray<TPair<string, string>> := nil;
  var Boms: TArray<Boolean> := nil;
  for var FileName in Sources do
  begin
    var Bom: Boolean;
    var Text := ReadSource(FileName, Bom);
    var NewText := if SameText(ExtractFileExt(FileName), '.form') then RenameInForm(Text, Names)
      else RenameIdentifiers(Text, Names, FileNames);
    if NewText <> Text then
    begin
      Texts := Texts + [TPair<string, string>.Create(FileName, NewText)];
      Boms := Boms + [Bom];
    end;
  end;
  for var I := 0 to High(Texts) do
    WriteSource(Texts[I].Key, Texts[I].Value, Boms[I]);
  for var Move in Moves do
    TFile.Move(Move.Key, Move.Value);

  for var Text in Texts do
  begin
    var Name := Text.Key;
    for var Move in Moves do
      if SameText(Move.Key, Name) then
        Name := Move.Value;
    Result.Changed := Result.Changed + [Name];
  end;
  for var Move in Moves do
  begin
    var Listed := False;
    for var Name in Result.Changed do
      Listed := Listed or SameText(Name, Move.Value);
    if not Listed then
      Result.Changed := Result.Changed + [Move.Value];
  end;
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

  var Sources := SourcesOf(Folder);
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
