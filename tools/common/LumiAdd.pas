unit LumiAdd;

{ lumi add: a form, frame, data module, dialog, unit or test unit into a project that is there - the files, and the program's
  uses clause, so that nothing has to be put together by hand. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  AddKinds: array[0..5] of string = ('form', 'frame', 'datamodule', 'dialog', 'unit', 'test');

{ Adds AName of AKind (AddKinds) to the project in AFolder and returns the files written and changed.
  "form", "frame", "datamodule": AName is the form's name (OrderForm: class TOrderForm in OrderUnit.pas and .form; an
  AUnit of its own takes the unit's name). A data module is made as the program starts; a form only with ACreate.
  "unit": AName is the unit's name.
  "test": AName is the unit to test (OrderUnit: OrderUnitTests.pas, its one test marked not written), added to the
  test program in ATests, else the folder's tests\ (made with a program when there is none).
  "dialog": AName is the form's name (OrderDialog in OrderDialogUnit), made from the repository item ATemplate:
  ok (StandardDialog, the one when ''), login, about, duallist, or an item's own name; ARepositories are searched
  in turn; its texts are in ALanguage ('ko', 'en').
  Raises, having written nothing, when there is no program or package project, a name is no identifier or a file is there }
function AddToProject(const AFolder, AKind, AName, AUnit, ATests: string; ACreate: Boolean): TArray<string>;
function AddDialog(const AFolder, AName, AUnit, ATemplate, ALanguage: string;
  const ARepositories: TArray<string>): TArray<string>;
{ A test project in ATests ('' AFolder\tests) for the project in AFolder, which is on its unit path: the project file,
  the program and AGENTS.md; with ASample a first test unit too. The files written. Raises when the folder holds
  something else }
function AddTestProject(const AFolder, ATests: string; ASample: Boolean): TArray<string>;

{ the program or package file of the project in AFolder; raises when it holds neither }
function MainOf(const AFolder: string): string;
{ the unit "lumi add" gives a form, frame or data module: OrderForm -> OrderUnit }
function DefaultUnitFor(const AName: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.Json, System.RegularExpressions, LumiProjectFile, LumiNewProject, LumiPackageText, LumiTemplates, LumiUses;
{$ENDREGION}

function MainOf(const AFolder: string): string;
begin
  if not HasProjectFile(AFolder) then
    raise Exception.Create('no project file (*' + ProjectFileExtension + ') in ' + AFolder);
  var Doc := ParseJsonObject(TFile.ReadAllText(ProjectFileOf(AFolder), TEncoding.UTF8));
  if Doc = nil then
    raise Exception.Create(ProjectFileOf(AFolder) + ' is not a JSON object');
  try
    Result := TPath.Combine(AFolder, Doc.S['main'].Replace('/', '\'));
  finally
    Doc.Free;
  end;
  if not FileExists(Result) then
    raise Exception.Create('the project''s main file is not there: ' + Result);
  if not IsProgramFileName(Result) and not IsPackageFileName(Result) then
    raise Exception.Create(ExtractFileName(Result) + ' is neither a program nor a package');
end;

procedure CheckName(const AName: string);
begin
  if not IsValidIdent(AName) then
    raise Exception.Create(AName + ' is not a name a unit or a form can have');
end;

procedure CheckNew(const AFile: string);
begin
  if FileExists(AFile) then
    raise Exception.Create(AFile + ' is there already');
end;

{ AUnit in the program's uses clause (a package's contains), and ACreate (class, variable) made before
  Application.Run; True when the text changed }
function IntoProgram(const AProgram, AUnit, ACreate: string): Boolean;
begin
  var Bom: Boolean;
  var Source := ReadSource(AProgram, Bom);
  var Before := Source;
  var Edit: TTextEdit;
  if IsPackageFileName(AProgram) then
  begin
    if ACreate <> '' then
      raise Exception.Create('a package makes no forms: it has no program to start');
    var Listed := False;
    for var Entry in PackageEntries(Source, PackageContains) do
      Listed := Listed or SameText(PackageEntryName(Entry), AUnit);
    if not Listed then
      Source := WithPackageEntry(Source, PackageContains, AUnit);
  end
  else if AddUsesEdit(Source, AUnit, Edit) then
    Source := ApplyEdit(Source, Edit);
  if ACreate <> '' then
  begin
    var Run := TRegEx.Match(Source, '(?im)^([ \t]*)Application\.Run\b');
    if not Run.Success then
      raise Exception.Create(ExtractFileName(AProgram) + ' has no Application.Run to make ' + ACreate + ' before');
    var Break := if Source.Contains(#13#10) then #13#10 else #10;
    Source := Source.Insert(Run.Index - 1, Run.Groups[1].Value + 'Application.CreateForm(' + ACreate + ');' + Break);
  end;
  Result := Source <> Before;
  if Result then
    WriteSource(AProgram, Source, Bom);
end;

function UnitText(const AUnit, AUses, ATypes: string): string;
begin
  var Lines := autofree TStringList.Create;
  Lines.Add('unit ' + AUnit + ';');
  Lines.Add('');
  Lines.Add('interface');
  Lines.Add('');
  if AUses <> '' then
  begin
    Lines.Add('uses');
    Lines.Add('  ' + AUses + ';');
    Lines.Add('');
  end;
  if ATypes <> '' then
  begin
    Lines.Add(ATypes);
    Lines.Add('');
  end;
  Lines.Add('implementation');
  Lines.Add('');
  if ATypes <> '' then
  begin
    Lines.Add('{$R *.form}');
    Lines.Add('');
  end;
  Lines.Add('end.');
  Result := Lines.Text;
end;

function DefaultUnitFor(const AName: string): string;
begin
  { as the new program's MainForm is in MainUnit }
  var Stem := AName;
  for var Suffix in ['DataModule', 'Form', 'Frame'] do
    if (Length(Stem) > Length(Suffix)) and Stem.EndsWith(Suffix, True) then
    begin
      Stem := Copy(Stem, 1, Length(Stem) - Length(Suffix));
      Break;
    end;
  Result := Stem + 'Unit';
end;

function AddFormUnit(const AFolder, AKind, AName, AUnit: string; ACreate: Boolean): TArray<string>;
begin
  var Main := MainOf(AFolder);
  CheckName(AName);
  var UnitName := if AUnit <> '' then AUnit else DefaultUnitFor(AName);
  CheckName(UnitName);
  if SameText(UnitName, AName) then
    raise Exception.Create('the form and its unit need different names: ' + AName);
  var UnitFile := TPath.Combine(AFolder, UnitName + '.pas');
  var FormFile := TPath.Combine(AFolder, UnitName + '.form');
  CheckNew(UnitFile);
  CheckNew(FormFile);

  var Ancestor := if AKind = 'form' then 'TForm' else if AKind = 'frame' then 'TFrame' else 'TDataModule';
  var Used := if AKind = 'form' then 'Classes, Vcl.Forms, Vcl.Labels, Vcl.Edit, Vcl.Buttons'
    else if AKind = 'frame' then 'Classes, Vcl.Base.ExtCtrls, Vcl.Labels, Vcl.Edit, Vcl.Buttons'
    else 'Classes, Vcl.Base.ExtCtrls';
  var Types := 'type' + sLineBreak + '  T' + AName + ' = class(' + Ancestor + ')' + sLineBreak + '  published' + sLineBreak +
    '  end;';
  { a frame is placed on forms: it has no variable of its own }
  if AKind <> 'frame' then
    Types := Types + sLineBreak + sLineBreak + 'var' + sLineBreak + '  ' + AName + ': T' + AName + ';';

  var Form := 'format 1'#10#10'form ' + AName + ': T' + AName + ' {'#10;
  if AKind = 'form' then
    Form := Form + '  Caption = "' + AName + '"'#10'  Width = 640'#10'  Height = 480'#10
  else
    Form := Form + '  Width = 320'#10'  Height = 240'#10;

  { a program makes its data modules as it starts; a package has nothing to start }
  var Create := if ((AKind = 'datamodule') and not IsPackageFileName(Main)) or (ACreate and (AKind <> 'frame')) then
    'T' + AName + ', ' + AName else '';
  { the program first: what is wrong with it is told before a file is written }
  var Changed := IntoProgram(Main, UnitName, Create);
  TFile.WriteAllText(UnitFile, UnitText(UnitName, Used, Types), TEncoding.UTF8);
  TFile.WriteAllText(FormFile, Form + '}'#10, TEncoding.UTF8);
  Result := [UnitFile, FormFile];
  if Changed then
    Result := Result + [Main];
end;

function RepositoryItem(const ATemplate: string; const ARepositories: TArray<string>): string;
begin
  var Name := ATemplate;
  if (Name = '') or SameText(Name, 'ok') then
    Name := 'StandardDialog'
  else if SameText(Name, 'login') then
    Name := 'LoginDialog'
  else if SameText(Name, 'about') then
    Name := 'AboutBox'
  else if SameText(Name, 'duallist') then
    Name := 'DualListDialog';
  if IsValidIdent(Name) then
    for var Repository in ARepositories do
    begin
      var Folder := TPath.Combine(Repository, Name);
      if DirectoryExists(Folder) and (Length(TDirectory.GetFiles(Folder, '*.form')) > 0) then
        Exit(Folder);
    end;
  raise Exception.Create('no dialog template ' + ATemplate + ': ok, login, about, duallist or a repository item');
end;

function AddDialog(const AFolder, AName, AUnit, ATemplate, ALanguage: string;
  const ARepositories: TArray<string>): TArray<string>;
begin
  var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  var Main := MainOf(Folder);
  CheckName(AName);
  var UnitName := if AUnit <> '' then AUnit else AName + 'Unit';
  CheckName(UnitName);
  if SameText(UnitName, AName) then
    raise Exception.Create('the form and its unit need different names: ' + AName);
  var Item := RepositoryItem(ATemplate, ARepositories);
  var Source := TDirectory.GetFiles(Item, '*.form')[0];
  if not FileExists(ChangeFileExt(Source, '.pas')) then
    raise Exception.Create('the template has no unit beside its form: ' + Item);
  var UnitFile := TPath.Combine(Folder, UnitName + '.pas');
  var FormFile := TPath.Combine(Folder, UnitName + '.form');
  CheckNew(UnitFile);
  CheckNew(FormFile);

  var Form := TFile.ReadAllText(Source, TEncoding.UTF8);
  var Code := TFile.ReadAllText(ChangeFileExt(Source, '.pas'), TEncoding.UTF8);
  var InfoFile := TPath.Combine(Item, 'item.json');
  if FileExists(InfoFile) then
  begin
    var Info := ParseJsonObject(TFile.ReadAllText(InfoFile, TEncoding.UTF8));
    if Assigned(Info) then
      try
        if Info.Types['texts'] = jdtObject then
          for var I := 0 to Info.O['texts'].Count - 1 do
          begin
            var Key := Info.O['texts'].Names[I];
            var Text := LocalText(Info.O['texts'], Key, ALanguage);
            Form := Form.Replace('$(' + Key + ')', Text);
            Code := Code.Replace('$(' + Key + ')', Text);
          end;
      finally
        Info.Free;
      end;
  end;

  { as the IDE's repository does: the form's name and what is named after it, then the unit's }
  var Named := TRegEx.Match(Form, '(?m)^\s*form\s+(\w+)\s*:');
  if not Named.Success then
    raise Exception.Create('the template''s form has no name: ' + Source);
  var OldName := Named.Groups[1].Value;
  var OldUnit := ChangeFileExt(ExtractFileName(Source), '');
  var Renamer := TRegEx.Create('\b(T?)' + OldName + '([^0-9]|$)');
  if not SameText(OldUnit, OldName) then
    Code := TRegEx.Create('\b' + OldUnit + '\b').Replace(Code, UnitName);
  Code := Renamer.Replace(Code, '$1' + AName + '$2');
  Form := Renamer.Replace(Form, '$1' + AName + '$2');
  if SameText(OldUnit, OldName) then
    Code := Code.Replace('unit ' + AName + ';', 'unit ' + UnitName + ';');

  var Changed := IntoProgram(Main, UnitName, '');
  { (one blank line at most, as lumi format keeps it) }
  while Code.Contains(#13#10#13#10#13#10) do
    Code := Code.Replace(#13#10#13#10#13#10, #13#10#13#10);
  TFile.WriteAllText(UnitFile, Code, TEncoding.UTF8);
  TFile.WriteAllText(FormFile, Form, TEncoding.UTF8);
  Result := [UnitFile, FormFile];
  if Changed then
    Result := Result + [Main];
end;

function AddTestProject(const AFolder, ATests: string; ASample: Boolean): TArray<string>;
begin
  var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  var Tests := if ATests <> '' then ExpandFileName(ATests) else TPath.Combine(Folder, 'tests');
  if DirectoryExists(Tests) and (Length(TDirectory.GetFileSystemEntries(Tests)) > 0) then
    raise Exception.Create(Tests + ' is there already and holds no project');
  ForceDirectories(Tests);
  var ProjectName := ProjectNameOf(Folder) + 'Tests';
  var Main := TPath.Combine(Tests, ProjectName + ProgramFileExtension);
  var Source := TestProgramSource(ProjectName);
  if ASample then
  begin
    Source := Source.Replace('  LumiTests;', '  LumiTests,' + sLineBreak + '  SampleTests;');
    TFile.WriteAllText(TPath.Combine(Tests, 'SampleTests.pas'), SampleTestSource, TEncoding.UTF8);
  end;
  TFile.WriteAllText(Main, Source, TEncoding.UTF8);
  var Path := ExcludeTrailingPathDelimiter(ExtractRelativePath(IncludeTrailingPathDelimiter(Tests),
    IncludeTrailingPathDelimiter(Folder))).Replace('\', '/');
  var Doc := ParseJsonObject(NewProjectSettingsText(ProjectName + ProgramFileExtension, ''));
  try
    Doc.A['paths'].Add(if Path = '' then '.' else Path);
    TFile.WriteAllText(NewProjectFileOf(Tests, ProjectName), Doc.ToJSON(False) + sLineBreak, TEncoding.UTF8);
  finally
    Doc.Free;
  end;
  WriteAgentsFile(Tests, ProjectName, 'test');
  Result := [NewProjectFileOf(Tests, ProjectName), Main];
  if ASample then
    Result := Result + [TPath.Combine(Tests, 'SampleTests.pas')];
end;

function AddTest(const AFolder, AName, ATests: string): TArray<string>;
begin
  MainOf(AFolder);
  CheckName(AName);
  var Tested := TPath.Combine(AFolder, AName + '.pas');
  if not FileExists(Tested) then
    raise Exception.Create('no unit ' + AName + '.pas in ' + AFolder);
  var Tests := if ATests <> '' then ExpandFileName(ATests) else TPath.Combine(AFolder, 'tests');
  var TestUnit := AName + 'Tests';
  var TestFile := TPath.Combine(Tests, TestUnit + '.pas');
  CheckNew(TestFile);
  Result := nil;
  if not HasProjectFile(Tests) then
    Result := AddTestProject(AFolder, Tests, False);

  var Lines := autofree TStringList.Create;
  Lines.Add('unit ' + TestUnit + ';');
  Lines.Add('');
  Lines.Add('interface');
  Lines.Add('');
  Lines.Add('uses');
  Lines.Add('  LumiTests, ' + AName + ';');
  Lines.Add('');
  Lines.Add('type');
  Lines.Add('  [Tests]');
  Lines.Add('  T' + TestUnit + ' = class');
  Lines.Add('  public');
  Lines.Add('    [Test]');
  Lines.Add('    procedure NotWrittenYet;');
  Lines.Add('  end;');
  Lines.Add('');
  Lines.Add('implementation');
  Lines.Add('');
  Lines.Add('procedure T' + TestUnit + '.NotWrittenYet;');
  Lines.Add('begin');
  Lines.Add('  Test.NotWritten;');
  Lines.Add('end;');
  Lines.Add('');
  Lines.Add('initialization');
  Lines.Add('  RegisterTests([T' + TestUnit + ']);');
  Lines.Add('end.');
  TFile.WriteAllText(TestFile, Lines.Text, TEncoding.UTF8);
  Result := Result + [TestFile];

  var TestProgram := MainOf(Tests);
  if IntoProgram(TestProgram, TestUnit, '') and (Length(Result) < 3) then
    Result := Result + [TestProgram];
end;

function AddToProject(const AFolder, AKind, AName, AUnit, ATests: string; ACreate: Boolean): TArray<string>;
begin
  var Kind := LowerCase(AKind);
  var Folder := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  if (Kind = 'form') or (Kind = 'frame') or (Kind = 'datamodule') then
    Result := AddFormUnit(Folder, Kind, AName, AUnit, ACreate)
  else if Kind = 'unit' then
  begin
    var Main := MainOf(Folder);
    CheckName(AName);
    var UnitFile := TPath.Combine(Folder, AName + '.pas');
    CheckNew(UnitFile);
    var Changed := IntoProgram(Main, AName, '');
    TFile.WriteAllText(UnitFile, UnitText(AName, '', ''), TEncoding.UTF8);
    Result := [UnitFile];
    if Changed then
      Result := Result + [Main];
  end
  else if Kind = 'test' then
    Result := AddTest(Folder, AName, ATests)
  else
    raise Exception.Create('add form, frame, datamodule, dialog, unit or test');
end;

end.
