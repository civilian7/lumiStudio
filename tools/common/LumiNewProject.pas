unit LumiNewProject;

{ A new project's files, for lumi new and the IDE's File > New alike: the settings, the program, its first form, and
  AGENTS.md, which tells an AI agent how the project is built, checked and tested. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  NewProjectKinds: array[0..2] of string = ('app', 'console', 'test');

{ a project file's text for the program AMain: ADefaults (the text of the default project's file, '' none) with what
  it leaves out - Delphi's new project: Debug and Release, Debug active }
function NewProjectSettingsText(const AMain, ADefaults: string): string;

function ApplicationSource(const AName: string): string;
function ConsoleSource(const AName: string): string;
function TestProgramSource(const AName: string): string;

{ AGENTS.md of a project of this kind ('app', 'console', 'test', '' another) into AFolder; a file there is kept }
procedure WriteAgentsFile(const AFolder, AName, AKind: string);

{ lumi new: the project of AKind in AFolder (made; it must not hold files). ABin: the platform's bin, with its
  separator: a new project's default.css and default.ico are there (the IDE's), else in source\ide\res.
  Raises with what is wrong }
procedure CreateNewProject(const AFolder, AName, AKind, ABin: string);

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.Json, LumiProjectFile;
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
    'uses' + sLineBreak + '  Vcl.Styles, Vcl.Base.Forms;' + sLineBreak + sLineBreak +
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
    Lines.Add('- `lumi tests` - build and run the tests.')
  else
    Lines.Add('- `lumi run` - build and start the program.');
  Lines.Add('- `lumi lint` - code that compiles but is likely wrong.');
  Lines.Add('- `lumi api TButton.OnClick` - the declaration and comment of a type, a member or a routine. Look it up instead of guessing.');
  if AKind = 'app' then
  begin
    Lines.Add('- `lumi form check *.form` - classes, properties and values of the form files.');
    Lines.Add('- `lumi form layout *.form` - texts that do not fit, controls outside their parent or over each other, and wrong CSS.');
    Lines.Add('- `lumi form shot MainForm.form --out=out\shots` - pictures of a form, every page, without running the program.');
    Lines.Add('- `lumi form schema TButton` - the properties and events a form file may set.');
  end;
  Lines.Add('');
  Lines.Add('With the IDE open, `lumi mcp` offers the same and more (`verify.run`, `run.capture`, `app.*`).');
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
  Result := Lines.Text;
end;

procedure WriteAgentsFile(const AFolder, AName, AKind: string);
begin
  var Target := TPath.Combine(AFolder, 'AGENTS.md');
  if not FileExists(Target) then
    TFile.WriteAllText(Target, AgentsText(AName, AKind), TEncoding.UTF8);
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

procedure CreateNewProject(const AFolder, AName, AKind, ABin: string);
begin
  if not IsValidIdent(AName) then
    raise Exception.Create(AName + ' is not a name a program can have');
  var Kind := LowerCase(AKind);
  if (Kind <> 'app') and (Kind <> 'console') and (Kind <> 'test') then
    raise Exception.Create('kind: app, console or test');
  if FileExists(AFolder) or (DirectoryExists(AFolder) and
    (Length(TDirectory.GetFileSystemEntries(AFolder)) > 0)) then
    raise Exception.Create(AFolder + ' is there already and is not empty');
  if not ForceDirectories(AFolder) then
    raise Exception.Create('cannot make ' + AFolder);

  var Main := AName + ProgramFileExtension;
  var Settings := NewProjectSettingsText(Main, '');
  var Source := '';
  if Kind = 'app' then
  begin
    Source := ApplicationSource(AName)
      .Replace('  Vcl.Styles, Vcl.Base.Forms;', '  Vcl.Styles, Vcl.Base.Forms,' + sLineBreak + '  MainUnit;')
      .Replace('  Application.Run;', '  Application.CreateForm(TMainForm, MainForm);' + sLineBreak + '  Application.Run;');
    TFile.WriteAllText(TPath.Combine(AFolder, 'MainUnit.pas'),
      'unit MainUnit;' + sLineBreak + sLineBreak + 'interface' + sLineBreak + sLineBreak +
      'uses' + sLineBreak + '  Classes,' + sLineBreak + '  Vcl.Base.Forms,' + sLineBreak + '  Vcl.Labels,' + sLineBreak +
      '  Vcl.Edit,' + sLineBreak + '  Vcl.Buttons;' + sLineBreak + sLineBreak +
      'type' + sLineBreak + '  TMainForm = class(TForm)' + sLineBreak + '  published' + sLineBreak + '  end;' + sLineBreak +
      sLineBreak + 'var' + sLineBreak + '  MainForm: TMainForm;' + sLineBreak + sLineBreak + 'implementation' + sLineBreak +
      sLineBreak + '{$R *.form}' + sLineBreak + sLineBreak + 'end.' + sLineBreak, TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(AFolder, 'MainUnit.form'),
      'format 1'#10#10'form MainForm: TMainForm {'#10'  Caption = "' + AName + '"'#10'  Width = 640'#10'  Height = 480'#10'}'#10,
      TEncoding.UTF8);
    var Style := DefaultFile(ABin, '.css');
    if Style <> '' then
      TFile.Copy(Style, TPath.Combine(AFolder, 'app.css'), True)
    else
      TFile.WriteAllText(TPath.Combine(AFolder, 'app.css'), ':root { }' + sLineBreak, TEncoding.UTF8);
  end
  else if Kind = 'console' then
    Source := ConsoleSource(AName)
  else
    Source := TestProgramSource(AName);
  TFile.WriteAllText(TPath.Combine(AFolder, Main), Source, TEncoding.UTF8);

  var Icon := DefaultFile(ABin, '.ico');
  if (Kind <> 'test') and (Icon <> '') then
  begin
    TFile.Copy(Icon, TPath.Combine(AFolder, AName + '.ico'), True);
    var Doc := autofree ParseJsonObject(Settings);
    Doc.S['icon'] := AName + '.ico';
    Settings := Doc.ToJSON(False);
  end;
  TFile.WriteAllText(NewProjectFileOf(AFolder, AName), Settings + sLineBreak, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(AFolder, '.gitignore'), '# the build (lumi build, lumi package)' + sLineBreak + 'out/' +
    sLineBreak, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(AFolder, 'README.md'), '# ' + AName + sLineBreak, TEncoding.UTF8);
  WriteAgentsFile(AFolder, AName, Kind);
end;

end.
