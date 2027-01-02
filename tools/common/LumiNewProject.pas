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
  System.Classes, System.IOUtils, System.Json, LumiProjectFile, LumiNewUnit, LumiData, LumiNames;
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

{ AGENTS.md's template: the user's own (%LOCALAPPDATA%\Lumi\lumiStudio\AGENTS.md), else the shipped
  data\agents\AGENTS.md beside the program, else the one of the sources }
function AgentsTemplate: string;
begin
  Result := ExtractFilePath(UserTemplatesFolder) + 'AGENTS.md';
  if not FileExists(Result) then
    Result := LumiDataFile('agents\AGENTS.md');
  if Result = '' then
    raise Exception.Create('no AGENTS.md template: data\agents\AGENTS.md beside the program');
end;

{ The template for a project of AKind: $(Name) is the project's name; the lines between "<!-- only: app -->" (or
  "<!-- not: test library -->") and "<!-- end -->" are for those kinds (for the others) }
function AgentsText(const AName, AKind: string): string;
begin
  var Lines := autofree TStringList.Create;
  var Source := autofree TStringList.Create;
  Source.LoadFromFile(AgentsTemplate, TEncoding.UTF8);
  var Skipping := False;
  for var Line in Source do
    if Line.StartsWith('<!-- only:') or Line.StartsWith('<!-- not:') then
    begin
      var Words := Line.Substring(Line.IndexOf(':') + 1).Replace('-->', '').Trim.Split([' ']);
      Skipping := MatchText(AKind, Words) <> Line.StartsWith('<!-- only:');
    end
    else if Line = '<!-- end -->' then
      Skipping := False
    else if not Skipping then
      Lines.Add(Line.Replace('$(Name)', AName));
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

{ AFolder made for a new project called AName, whose units and forms will be ATaken; raises when it can not be one }
procedure MakeProjectFolder(const AFolder, AName: string; const ATaken: TArray<string>);
begin
  CheckNewName(AName);
  if MatchText(AName, ATaken) then
    raise Exception.Create('the program cannot be called ' + AName + ': the new project has a unit or a form of that name');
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

{ the names of the units ATemplate brings }
function TemplateNames(const ATemplate: TProjectTemplate; const ADetails: TNewProjectDetails): TArray<string>;
begin
  Result := nil;
  for var Target in ATemplate.FileTargets do
    if SameText(ExtractFileExt(Target), '.pas') then
      Result := Result + [ChangeFileExt(ExtractFileName(PlaceheldName(Target, ADetails).Replace('/', '\')), '')];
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

  if (Kind <> '') and MatchText(ADetails.Name, TemplateNames(ATemplate, ADetails)) then
    raise Exception.Create('the program cannot be called ' + ADetails.Name + ': the template has a unit of that name');
  if Kind <> '' then
    CreateNewProject(AFolder, ADetails.Name, Kind, ABin, ADetails.Title, ADetails.Description)
  else
    MakeProjectFolder(AFolder, ADetails.Name, TemplateNames(ATemplate, ADetails));
  CopyTemplateFiles(ATemplate, AFolder, ADetails);

  if not HasProjectFile(AFolder) then
  begin
    if ATemplate.Main = '' then
      raise Exception.Create('the template ' + ATemplate.Id + ' has no "main" and no project file');
    var Main := ExtractFileName(PlaceheldName(ATemplate.Main, ADetails).Replace('/', '\'));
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
  var Taken: TArray<string> := nil;
  match Kind of
    'app': Taken := ['MainUnit', 'MainForm'];
    'activex': Taken := ['Unit1', 'Form1'];
    'test': Taken := ['SampleTests'];
    _: ;
  end;
  MakeProjectFolder(AFolder, AName, Taken);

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
