unit LumiNewProject;

{ A new project's files, for lumi new and the IDE's File > New alike: the settings, the program, its first form, and
  AGENTS.md, which tells an AI agent how the project is built, checked and tested. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.StrUtils, LumiTemplates;
{$ENDREGION}

const
  NewProjectKinds: array[0..5] of string = ('app', 'console', 'test', 'library', 'activex', 'package');

{ a project file's text for the program AMain: ADefaults (the text of the default project's file, '' none) with what
  it leaves out - Delphi's new project: Debug and Release, Debug active }
function NewProjectSettingsText(const AMain, ADefaults: string): string;

function ApplicationSource(const AName: string): string;
function ConsoleSource(const AName: string): string;
function TestProgramSource(const AName: string): string;
{ the test unit a new test project starts with }
function SampleTestSource: string;
function LibrarySource(const AName: string): string;
{ an ActiveX library (.ocx) whose one active form is in Unit1: the program, the unit and its form file }
function ActiveXSource(const AName: string): string;
function ActiveXUnitSource(const AName: string): string;
function ActiveXFormText: string;
function PackageSource(const AName: string): string;

{ AGENTS.md of a project of this kind ('app', 'console', 'test', 'library', 'package', '' another) into AFolder; a file there is kept }
procedure WriteAgentsFile(const AFolder, AName, AKind: string);
{ lumi agents: AGENTS.md into the project of AFolder, its kind told by what is there (form files: an application;
  LumiTests: tests; else a console program). One that is there stays unless AForce. What it did, in a line.
  Raises when AFolder holds no project }
function AddAgentsFile(const AFolder: string; AForce: Boolean): string;
{ the kind of the project in AFolder by what is there: app, console, test, library or package }
function ProjectKindOf(const AFolder: string): string;

{ lumi new: the project of AKind in AFolder (made; it must not hold files). ABin: the platform's bin, with its
  separator: a new project's default.css and default.ico are there (the IDE's), else in source\ide\res.
  Raises with what is wrong }
procedure CreateNewProject(const AFolder, AName, AKind, ABin: string; const ATitle: string = '';
  const ADescription: string = '');
{ What a new project holds beside its sources, for the IDE and lumi new alike: README.md (ATitle, then
  ADescription when there is one), .gitignore for the build's out\ and an empty docs\. Files there are replaced }
procedure WriteProjectLayout(const AFolder, ATitle, ADescription: string);
{ ASettings (a test project's .lumiproj text) with the tested project added to "paths": ATestedFolder and the folders
  its own project file lists, each relative to ATestFolder }
function WithTestedPaths(const ASettings, ATestFolder, ATestedFolder: string): string;

{ The templates lumi new can use, in ALanguage: the shipped ones (ABin's data\projects, else source\ide\data\projects)
  and the user's, which take the place of a shipped one with the same id }
function ProjectTemplates(const ABin, ALanguage: string): TArray<TProjectTemplate>;
{ lumi new --template: the project of ATemplate in AFolder (made; it must not hold files), with its project file, icon
  and AGENTS.md when the template brings none. ADetails.Name is the program's name. Raises with what is wrong }
procedure CreateFromTemplate(const AFolder: string; const ATemplate: TProjectTemplate; const ADetails: TNewProjectDetails;
  const ABin: string; ALanguageId: Integer);

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.Json, LumiProjectFile, LumiNewUnit;
{$ENDREGION}

const
  Utf8 = 65001;

function NewProjectSettingsText(const AMain, ADefaults: string): string;
begin
  var Doc: TJsonObject := nil;
  if ADefaults <> '' then
    Doc := ParseJsonObject(ADefaults);
  if Doc = nil then
    Doc := TJsonObject.Create;
  try
    Doc.S['main'] := AMain;
    if not Doc.Contains('paths') then
      Doc.A['paths'].Add('.');
    if not Doc.Contains('configurations') then
    begin
      var Debug := Doc.O['configurations'].O['Debug'];
      Debug.A['defines'].Add('DEBUG');
      Debug.I['optimization'] := 0;
      Debug.B['optimize'] := False;
      Debug.B['debugInfo'] := True;
      Debug.B['assertions'] := True;
      { on the run-time packages (bin, on the IDE's PATH): the build links far less (a small form program
        2026-12-07: 3.0 s -> 1.75 s, 47 MB -> 1.2 MB); Release is one .exe }
      Debug.B['runtimePackages'] := True;
      var Release := Doc.O['configurations'].O['Release'];
      Release.A['defines'].Add('RELEASE');
      Release.I['optimization'] := 2;
      Release.B['optimize'] := True;
      Release.B['debugInfo'] := False;
      Release.B['assertions'] := False;
      Release.B['runtimePackages'] := False;
      Doc.S['configuration'] := 'Debug';
    end;
    Result := Doc.ToJSON(False);
  finally
    Doc.Free;
  end;
end;

function ApplicationSource(const AName: string): string;
begin
  Result := 'program ' + AName + ';' + sLineBreak + sLineBreak + '{$APPTYPE GUI}' + sLineBreak + sLineBreak +
    'uses' + sLineBreak + '  Vcl.Styles, Vcl.Forms;' + sLineBreak + sLineBreak +
    '{$embedstr AppStyle ''app.css''}' + sLineBreak + sLineBreak +
    'begin' + sLineBreak + '  Application.Initialize;' + sLineBreak +
    '  Application.KeyEntry := True;' + sLineBreak + '  RegisterAppStyle(AppStyle, ''app.css'');' + sLineBreak +
    '  Application.Run;' + sLineBreak + 'end.' + sLineBreak;
end;

function ConsoleSource(const AName: string): string;
begin
  Result := 'program ' + AName + ';' + sLineBreak + sLineBreak + '{$APPTYPE CONSOLE}' + sLineBreak + sLineBreak +
    'uses' + sLineBreak + '  SysUtils;' + sLineBreak + sLineBreak +
    'begin' + sLineBreak + '  try' + sLineBreak + sLineBreak + '  except' + sLineBreak + '    on E: Exception do' + sLineBreak +
    '      Writeln(E.ClassName, '': '', E.Message);' + sLineBreak + '  end;' + sLineBreak + 'end.' + sLineBreak;
end;

function TestProgramSource(const AName: string): string;
begin
  Result := 'program ' + AName + ';' + sLineBreak + sLineBreak + '{$APPTYPE CONSOLE}' + sLineBreak + sLineBreak +
    'uses' + sLineBreak + '  LumiTests;' + sLineBreak + sLineBreak + 'begin' + sLineBreak + '  RunTests;' + sLineBreak +
    'end.' + sLineBreak;
end;

function LibrarySource(const AName: string): string;
begin
  Result := 'library ' + AName + ';' + sLineBreak + sLineBreak + 'uses' + sLineBreak + '  SysUtils, Classes;' +
    sLineBreak + sLineBreak + 'begin' + sLineBreak + 'end.' + sLineBreak;
end;

function ActiveXSource(const AName: string): string;
begin
  Result := 'library ' + AName + ';' + sLineBreak + sLineBreak + '{$E ocx}' + sLineBreak + sLineBreak +
    'uses' + sLineBreak + '  Vcl.Styles, System.Win.ComServ, Unit1;' + sLineBreak + sLineBreak +
    'exports' + sLineBreak + '  DllGetClassObject, DllCanUnloadNow, DllRegisterServer, DllUnregisterServer, DllInstall;' +
    sLineBreak + sLineBreak + 'begin' + sLineBreak + 'end.' + sLineBreak;
end;

function ActiveXUnitSource(const AName: string): string;
begin
  Result := 'unit Unit1;' + sLineBreak + sLineBreak + 'interface' + sLineBreak + sLineBreak +
    'uses' + sLineBreak + '  Classes,' + sLineBreak + '  Vcl.Base.Forms,' + sLineBreak + '  Vcl.AxCtrls,' + sLineBreak +
    '  Vcl.Labels,' + sLineBreak + '  Vcl.Edit,' + sLineBreak + '  Vcl.Buttons;' + sLineBreak + sLineBreak +
    'type' + sLineBreak + '  TForm1 = class(TForm)' + sLineBreak + '  published' + sLineBreak + '  end;' + sLineBreak + sLineBreak +
    'implementation' + sLineBreak + sLineBreak + '{$R *.form}' + sLineBreak + sLineBreak +
    'initialization' + sLineBreak +
    '  RegisterActiveForm(TForm1, ''' + GUIDToString(TGUID.NewGuid) + ''', ''' + AName + ''');' + sLineBreak + sLineBreak +
    'end.' + sLineBreak;
end;

function ActiveXFormText: string;
begin
  Result := 'format 1'#10#10'form Form1: TForm1 {'#10'  Caption = "Form1"'#10'  Width = 480'#10'  Height = 320'#10'}'#10;
end;

function PackageSource(const AName: string): string;
begin
  Result := 'package ' + AName + ';' + sLineBreak + sLineBreak + '{$I package.inc}' + sLineBreak + sLineBreak +
    'requires' + sLineBreak + '  rtl,' + sLineBreak + '  rtlwin,' + sLineBreak + '  vcl;' + sLineBreak + sLineBreak +
    'end.' + sLineBreak;
end;

function AgentsText(const AName, AKind: string): string;
begin
  var Lines := autofree TStringList.Create;
  Lines.Add('# ' + AName);
  Lines.Add('');
  Lines.Add('A lumiStudio project: Delphi''s Object Pascal and VCL names, built with the `lumi` command.');
  Lines.Add('');
  Lines.Add('## Commands');
  Lines.Add('');
  Lines.Add('Run them in this folder. Add `--json` to read a result.');
  Lines.Add('');
  Lines.Add('- `lumi build` - compile; `lumi build --fix` also puts the `uses` clauses right.');
  if AKind = 'test' then
    Lines.Add('- `lumi tests .` - build and run the tests.')
  else if (AKind <> 'library') and (AKind <> 'package') then
    Lines.Add('- `lumi run` - build and start the program; `lumi run --shot` saves a picture of its windows and ends it.');
  Lines.Add('- `lumi lint` - code that compiles but is likely wrong.');
  if AKind <> 'test' then
    Lines.Add('- `lumi add form OrderForm` - a new form into the program (also `frame`, `datamodule`, `dialog`, `unit`, `test <Unit>`). Use it rather than writing the files and the `uses` by hand.');
  if AKind <> 'test' then
    Lines.Add('- `lumi rename OrderForm SalesForm`, `lumi remove SalesForm [--delete]` - a unit or a form named anew or taken out, in all sources.');
  Lines.Add('- `lumi info --json` - kind, main file, configurations, units and forms.');
  if (AKind <> 'library') and (AKind <> 'package') then
    Lines.Add('- `lumi debug --break=MainUnit.pas:20 --eval=Total` - run under the debugger: call stack, locals and values at each stop; an exception''s class, message and place.');
  Lines.Add('- `lumi doctor` - what is missing or old, when a build fails for no reason in the code.');
  Lines.Add('- `lumi api TButton.OnClick` - the declaration and comment of a type, a member or a routine. Look it up instead of guessing.');
  Lines.Add('  `--brief` shortens a type''s answer; `lumi api --search data folder` finds names by words.');
  if AKind = 'app' then
  begin
    Lines.Add('- `lumi form check *.form` - classes, properties and values of the form files.');
    Lines.Add('- `lumi form layout *.form` - texts that do not fit, controls outside their parent or over each other, and wrong CSS.');
    Lines.Add('- `lumi form shot MainUnit.form --out=out\shots` - pictures of a form, every page, without running the program.');
    Lines.Add('- `lumi form schema TButton` - the properties and events a form file may set (`--brief`, `TButton.Default`).');
  end;
  Lines.Add('');
  Lines.Add('`lumi mcp` offers these as tools (`lumi_build`, `lumi_run_shot`, ...); with the IDE open, also `verify.run`, `run.capture` and `app.*`.');
  Lines.Add('');
  Lines.Add('## Rules');
  Lines.Add('');
  Lines.Add('- Sources are UTF-8. No `{$MODE}` directive.');
  if AKind = 'app' then
  begin
    Lines.Add('- A form is a `.form` file beside its unit (`{$R *.form}`), not a `.dfm`. Its controls are published fields of the form class.');
    Lines.Add('- Looks come from `app.css` and form style sheets, not from color properties in code.');
    Lines.Add('- A form is one window: a control has no window handle to send messages to.');
    Lines.Add('- After changing a form or a style sheet, run `lumi form layout` and look at the pictures.');
  end;
  Lines.Add('- After a change, `lumi build` and `lumi lint` must pass.');
  if AKind = 'app' then
  begin
    Lines.Add('- `Application.KeyEntry` is on: in a form Enter goes to the next field, not to the default button.');
    Lines.Add('');
    Lines.Add('## Form files');
    Lines.Add('');
    Lines.Add('```');
    Lines.Add('format 1');
    Lines.Add('');
    Lines.Add('form MainForm: TMainForm {');
    Lines.Add('  Caption = "Orders"');
    Lines.Add('  ClientSize = (720, 480)');
    Lines.Add('  Grid: TListView {');
    Lines.Add('    Align = alClient');
    Lines.Add('    ViewStyle = vsReport');
    Lines.Add('    Columns = [ { Caption = "Name"  Width = 200 } { Caption = "Phone" } ]');
    Lines.Add('  }');
    Lines.Add('  SaveButton: TButton {');
    Lines.Add('    Bounds = (8, 8, 90, 28)');
    Lines.Add('    Anchors = [akLeft, akTop]');
    Lines.Add('    Caption = "Save"');
    Lines.Add('    Default = true');
    Lines.Add('    OnClick = SaveButtonClick');
    Lines.Add('  }');
    Lines.Add('}');
    Lines.Add('```');
    Lines.Add('');
    Lines.Add('One property a line, except in a collection item. `true` and `false` are written in lower case.');
    Lines.Add('`lumi form fmt File.form --write` puts a file in order.');
    Lines.Add('');
    Lines.Add('## Tests');
    Lines.Add('');
    Lines.Add('Logic that needs no screen goes in its own unit, with a test project: `lumi new ' + AName + 'Tests --kind=test`');
    Lines.Add('beside this folder, and add this folder to `paths` in its `.lumiproj`.');
  end;
  if AKind = 'test' then
  begin
    Lines.Add('');
    Lines.Add('## Writing tests');
    Lines.Add('');
    Lines.Add('`SampleTests.pas` shows the form: a class marked `[Tests]`, its public methods marked `[Test]`, registered with');
    Lines.Add('`RegisterTests` in `initialization`, and the unit named in the program''s `uses`. `uses LumiTests` alone gives the');
    Lines.Add('attributes (`[Test]`, `[TestData(...)]`, `[Setup]`, `[TearDown]`) and `Check.Equal`, `Check.IsTrue`, `Check.Raises<E>`.');
    Lines.Add('`lumi tests . --only=TClass.Method` runs one.');
    Lines.Add('');
    Lines.Add('## Testing forms');
    Lines.Add('');
    Lines.Add('A test can drive the real forms of an application (its folder in `paths`): set `Application.Unattended := True`,');
    Lines.Add('create the form, `Show` it, call `Button.Click` and read the controls. A click that opens a modal dialog does');
    Lines.Add('not return until the dialog closes: before it, start a `TTimer` (`Vcl.ExtCtrls`) whose `OnTimer` finds the open');
    Lines.Add('dialog, fills it and clicks its OK or Cancel button. A test that hangs is stopped after `testTimeout` seconds');
    Lines.Add('(`.lumiproj`, or `--timeout=`), and the message names the windows that were open.');
  end;
  Result := Lines.Text;
end;

{ a test project's first unit: how a test is written }
function SampleTestSource: string;
begin
  var Lines := autofree TStringList.Create;
  Lines.Add('unit SampleTests;');
  Lines.Add('');
  Lines.Add('interface');
  Lines.Add('');
  Lines.Add('uses');
  Lines.Add('  LumiTests;');
  Lines.Add('');
  Lines.Add('type');
  Lines.Add('  [Tests]');
  Lines.Add('  TSampleTests = class');
  Lines.Add('  public');
  Lines.Add('    [Test]');
  Lines.Add('    procedure Adds;');
  Lines.Add('  end;');
  Lines.Add('');
  Lines.Add('implementation');
  Lines.Add('');
  Lines.Add('procedure TSampleTests.Adds;');
  Lines.Add('begin');
  Lines.Add('  Check.Equal(4, 2 + 2);');
  Lines.Add('end;');
  Lines.Add('');
  Lines.Add('initialization');
  Lines.Add('  RegisterTests([TSampleTests]);');
  Lines.Add('end.');
  Result := Lines.Text;
end;

procedure WriteAgentsFile(const AFolder, AName, AKind: string);
begin
  var Target := TPath.Combine(AFolder, 'AGENTS.md');
  if not FileExists(Target) then
    TFile.WriteAllText(Target, AgentsText(AName, AKind), TEncoding.UTF8);
end;

function ProjectKindOf(const AFolder: string): string;
begin
  var Kind := 'console';
  var Build := IncludeTrailingPathDelimiter(AFolder) + 'out' + PathDelim;
  for var Form in TDirectory.GetFiles(AFolder, '*.form', TSearchOption.soAllDirectories) do
    if not Form.StartsWith(Build, True) then
      Kind := 'app';
  for var Source in TDirectory.GetFiles(AFolder, '*.fpr') do
  begin
    var Text := TFile.ReadAllText(Source, TEncoding.UTF8).ToLower;
    if Text.TrimLeft.StartsWith('library ') then
      Kind := 'library'
    else if (Kind = 'console') and Text.Contains('lumitests') then
      Kind := 'test';
  end;
  if Length(TDirectory.GetFiles(AFolder, '*' + PackageFileExtension)) > 0 then
    Kind := 'package';
  Result := Kind;
end;

function AddAgentsFile(const AFolder: string; AForce: Boolean): string;
begin
  var Projects := TDirectory.GetFiles(AFolder, '*.lumiproj');
  if Length(Projects) = 0 then
    raise Exception.Create('no project file (*.lumiproj) in ' + AFolder);
  var Target := TPath.Combine(AFolder, 'AGENTS.md');
  if FileExists(Target) and not AForce then
    Exit('AGENTS.md is there already (--force writes it again): ' + Target);
  var Kind := ProjectKindOf(AFolder);
  TFile.WriteAllText(Target, AgentsText(ChangeFileExt(ExtractFileName(Projects[0]), ''), Kind), TEncoding.UTF8);
  Result := 'written (' + Kind + '): ' + Target;
end;

{ a new project's default.<ext>, '' none }
function DefaultFile(const ABin, AExtension: string): string;
begin
  Result := ABin + 'default' + AExtension;
  if not FileExists(Result) then
    Result := ExpandFileName(ABin + '..\source\ide\res\default-app' + AExtension);
  if not FileExists(Result) then
    Result := '';
end;

{ AFolder made for a new project called AName; raises when it can not be one }
procedure MakeProjectFolder(const AFolder, AName: string);
begin
  if not IsValidIdent(AName) then
    raise Exception.Create(AName + ' is not a name a program can have');
  if FileExists(AFolder) or (DirectoryExists(AFolder) and
    (Length(TDirectory.GetFileSystemEntries(AFolder)) > 0)) then
    raise Exception.Create(AFolder + ' is there already and is not empty');
  if not ForceDirectories(AFolder) then
    raise Exception.Create('cannot make ' + AFolder);
end;

function ProjectTemplates(const ABin, ALanguage: string): TArray<TProjectTemplate>;
begin
  var Shipped := ABin + 'data\projects';
  if not DirectoryExists(Shipped) then
    Shipped := ExpandFileName(ABin + '..\source\ide\data\projects');
  Result := FindTemplates([Shipped, UserTemplatesFolder], ALanguage);
end;

procedure CreateFromTemplate(const AFolder: string; const ATemplate: TProjectTemplate; const ADetails: TNewProjectDetails;
  const ABin: string; ALanguageId: Integer);
begin
  var Generator := LowerCase(ATemplate.Generator);
  var Kind := '';
  if Generator = 'vclapp' then
    Kind := 'app'
  else if Generator = 'consoleapp' then
    Kind := 'console'
  else if Generator = 'testproject' then
    Kind := 'test'
  else if MatchStr(Generator, ['library', 'activex', 'package']) then
    Kind := Generator
  else if Generator <> '' then
    raise Exception.Create('the template ' + ATemplate.Id + ' has an unknown generator: ' + ATemplate.Generator);

  if Kind <> '' then
    CreateNewProject(AFolder, ADetails.Name, Kind, ABin, ADetails.Title, ADetails.Description)
  else
    MakeProjectFolder(AFolder, ADetails.Name);
  CopyTemplateFiles(ATemplate, AFolder, ADetails);

  if not HasProjectFile(AFolder) then
  begin
    if ATemplate.Main = '' then
      raise Exception.Create('the template ' + ATemplate.Id + ' has no "main" and no project file');
    var Main := ExtractFileName(Placeheld(ATemplate.Main, ADetails).Replace('/', '\'));
    TFile.WriteAllText(NewProjectFileOf(AFolder, ADetails.Name), NewProjectSettingsText(Main, '') + sLineBreak, TEncoding.UTF8);
  end;

  { every new program has an icon: a template that names none, or one that is not there, gets the default one }
  var ProjectFile := ProjectFileFor(AFolder);
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  var Icon := DefaultFile(ABin, '.ico');
  if Assigned(Doc) then
    try
      if not MatchStr(Kind, ['test', 'library', 'activex', 'package']) and (Icon <> '') and SameText(ExtractFileExt(Doc.S['main']), ProgramFileExtension) and
        ((Doc.S['icon'] = '') or not FileExists(TPath.Combine(AFolder, Doc.S['icon'].Replace('/', '\')))) then
      begin
        var IconFile := ADetails.Name + '.ico';
        if not FileExists(TPath.Combine(AFolder, IconFile)) then
          TFile.Copy(Icon, TPath.Combine(AFolder, IconFile), False);
        Doc.S['icon'] := IconFile;
        TFile.WriteAllText(ProjectFile, Doc.ToJSON(False) + sLineBreak, TEncoding.UTF8);
      end;
    finally
      Doc.Free;
    end;

  WriteProjectDetails(AFolder, ADetails, ALanguageId);
  WriteAgentsFile(AFolder, ADetails.Name, TemplateProjectKind(AFolder, ATemplate.Generator));
end;

procedure WriteProjectLayout(const AFolder, ATitle, ADescription: string);
begin
  TFile.WriteAllText(TPath.Combine(AFolder, 'README.md'), '# ' + ATitle + sLineBreak +
    (if ADescription <> '' then sLineBreak + ADescription + sLineBreak else ''), TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(AFolder, '.gitignore'), '# the build (lumi build, lumi package)' + sLineBreak + 'out/' +
    sLineBreak, TEncoding.UTF8);
  ForceDirectories(TPath.Combine(AFolder, 'docs'));
end;

function WithTestedPaths(const ASettings, ATestFolder, ATestedFolder: string): string;
begin
  var Tested := ExcludeTrailingPathDelimiter(ExpandFileName(ATestedFolder));
  var Folders: TArray<string> := [Tested];
  if HasProjectFile(Tested) then
  begin
    var Config := autofree ParseJsonObject(ReadProjectText(ProjectFileFor(Tested)));
    if Assigned(Config) and (Config.Types['paths'] = jdtArray) then
      for var I := 0 to Config.A['paths'].Count - 1 do
      begin
        var Path := ExcludeTrailingPathDelimiter(ExpandFileName(TPath.Combine(Tested, Config.A['paths'].S[I].Replace('/', '\'))));
        if DirectoryExists(Path) and not MatchText(Path, Folders) then
          Folders := Folders + [Path];
      end;
  end;
  var Doc := autofree ParseJsonObject(ASettings);
  var From := IncludeTrailingPathDelimiter(ExpandFileName(ATestFolder));
  for var Folder in Folders do
  begin
    var Path := ExcludeTrailingPathDelimiter(ExtractRelativePath(From, IncludeTrailingPathDelimiter(Folder))).Replace('\', '/');
    Doc.A['paths'].Add(if Path = '' then '.' else Path);
  end;
  Result := Doc.ToJSON(False);
end;

procedure CreateNewProject(const AFolder, AName, AKind, ABin, ATitle, ADescription: string);
begin
  var Kind := LowerCase(AKind);
  if not MatchStr(Kind, NewProjectKinds) then
    raise Exception.Create('kind: ' + string.Join(', ', NewProjectKinds));
  MakeProjectFolder(AFolder, AName);

  var Main := AName + (if Kind = 'package' then PackageFileExtension else ProgramFileExtension);
  var Settings := NewProjectSettingsText(Main, '');
  var Source := '';
  if Kind = 'app' then
  begin
    Source := ApplicationSource(AName)
      .Replace('  Vcl.Styles, Vcl.Forms;', '  Vcl.Styles, Vcl.Forms,' + sLineBreak + '  MainUnit;')
      .Replace('  Application.Run;', '  Application.CreateForm(TMainForm, MainForm);' + sLineBreak + '  Application.Run;');
    TFile.WriteAllText(TPath.Combine(AFolder, 'MainUnit.pas'), NewModuleUnitText(nmForm, 'MainUnit', 'MainForm'), TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(AFolder, 'MainUnit.form'),
      { as the designer writes it (a width of 640 is the default), so that lumi check has nothing to say of it }
      'format 1'#10#10'form MainForm: TMainForm {'#10'  Height = 480'#10'  Caption = "' + AName + '"'#10'}'#10,
      TEncoding.UTF8);
    var Style := DefaultFile(ABin, '.css');
    if Style <> '' then
      TFile.Copy(Style, TPath.Combine(AFolder, 'app.css'), True)
    else
      TFile.WriteAllText(TPath.Combine(AFolder, 'app.css'), ':root { }' + sLineBreak, TEncoding.UTF8);
  end
  else if Kind = 'console' then
    Source := ConsoleSource(AName)
  else if Kind = 'library' then
    Source := LibrarySource(AName)
  else if Kind = 'activex' then
  begin
    Source := ActiveXSource(AName);
    TFile.WriteAllText(TPath.Combine(AFolder, 'Unit1.pas'), ActiveXUnitSource(AName), TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(AFolder, 'Unit1.form'), ActiveXFormText, TEncoding.UTF8);
  end
  else if Kind = 'package' then
    Source := PackageSource(AName)
  else
  begin
    Source := TestProgramSource(AName).Replace('  LumiTests;', '  LumiTests,' + sLineBreak + '  SampleTests;');
    TFile.WriteAllText(TPath.Combine(AFolder, 'SampleTests.pas'), SampleTestSource, TEncoding.UTF8);
  end;
  TFile.WriteAllText(TPath.Combine(AFolder, Main), Source, TEncoding.UTF8);

  var Icon := DefaultFile(ABin, '.ico');
  if ((Kind = 'app') or (Kind = 'console')) and (Icon <> '') then
  begin
    TFile.Copy(Icon, TPath.Combine(AFolder, AName + '.ico'), True);
    var Doc := autofree ParseJsonObject(Settings);
    Doc.S['icon'] := AName + '.ico';
    Settings := Doc.ToJSON(False);
  end;
  TFile.WriteAllText(NewProjectFileOf(AFolder, AName), Settings + sLineBreak, TEncoding.UTF8);
  WriteProjectLayout(AFolder, if ATitle <> '' then ATitle else AName, ADescription);
  WriteAgentsFile(AFolder, AName, Kind);
end;

end.
