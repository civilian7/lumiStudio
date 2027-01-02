unit IdeAreaApi;

{ The open API's fourth stage (ToolsAPI v2): the areas split out of the shell - tests (the Test Explorer's: list,
  run, results), version control (git: status, a file's diff, branches, switch, history, blame, commit), desktops
  (saved layouts: list, save, load, delete) and searching (Find in Files) - commands (api\test.json, git.json,
  desktop.json, search.json), the plugins' ITestServices, IVersionControlServices, IDesktopServices and
  ISearchServices on them. Events: test.started, test.result, test.finished, vcs.committed, vcs.branchChanged. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms;
{$ENDREGION}

type
  TIdeAreaApi = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    procedure RegisterCommands;
  end;

implementation

{$REGION 'uses'}
uses
  System.Json, LumiAdd, LumiTestScripts, Winapi.Windows, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, Vcl.Base.Forms, Vcl.Base.Dialogs, Vcl.Commands, System.Lang, IdeTypes, IdeStrings, IdeShell;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeAreaApiShell = class helper for TIdeAreaApi
    function Shell: TIdeShell; inline;
  end;

function TIdeAreaApiShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeAreaApi.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

procedure TIdeAreaApi.RegisterCommands;
begin
  var Shell := Self.Shell;

  { tests: what the Test Explorer knows }
  RegisterCommand('test.list', function: string begin Result := 'Tests and their last results'; end,
    procedure(ACall: TCommandCall)
    begin
      if ACall.ArgText('refresh', 'false') = 'true' then
      begin
        Shell.Testing.RefreshTests;
        Shell.Testing.Wait;
      end;
      ACall.ResultDoc := Shell.Testing.ResultsDoc;
    end, 'run', '', '', '', Shell);
  RegisterCommand('test.run', function: string begin Result := 'Run tests'; end,
    procedure(ACall: TCommandCall)
    begin
      if Shell.Testing.TestProjectFolder = '' then
        raise Exception.Create('no test project (a program of the group that uses LumiTests)');
      Shell.Testing.RunTests(ACall.ArgText('only'));
      Shell.Testing.Wait;
      ACall.ResultDoc := Shell.Testing.ResultsDoc;
    end, 'run', '', '', '', Shell);
  RegisterCommand('test.runFailed', function: string begin Result := 'Run the tests that failed'; end,
    procedure(ACall: TCommandCall)
    begin
      Shell.Testing.RunFailed;
      Shell.Testing.Wait;
      ACall.ResultDoc := Shell.Testing.ResultsDoc;
    end, 'run', '', '', '', Shell);
  RegisterCommand('test.stop', function: string begin Result := 'Stop the tests'; end,
    procedure(ACall: TCommandCall) begin Shell.Testing.Stop; end, 'run', '', '', '', Shell);
  { form tests in JavaScript: the scripts of the test projects, the forms of them and of the open project }
  var FormsThere := function: TArray<TScriptForm>
    begin
      Result := nil;
      var Seen: TArray<string> := nil;
      for var Folder in Shell.Testing.TestProjects + [Shell.FFolder] do
        if Folder <> '' then
          for var Form in ScriptForms(Folder) do
            if not IsListed(Form.FileName, Seen) then
            begin
              Seen := Seen + [Form.FileName];
              Result := Result + [Form];
            end;
    end;
  RegisterCommand('test.scripts', function: string begin Result := 'The form tests in JavaScript'; end,
    procedure(ACall: TCommandCall)
    begin
      var Projects := TJsonArray.Create;
      var Forms := TJsonArray.Create;
      ACall.ResultDoc := JsonObjectOf(['projects', Projects, 'forms', Forms]);
      for var Folder in Shell.Testing.TestProjects do
      begin
        var Scripts := TJsonArray.Create;
        for var FileName in ProjectTestScripts(Folder) do
          Scripts.Add(FileName);
        Projects.Add(JsonObjectOf(['folder', Folder, 'scripts', Scripts]));
      end;
      for var Form in FormsThere() do
        Forms.Add(JsonObjectOf(['class', Form.TypeName, 'name', Form.Name, 'file', Form.FileName]));
    end, 'run', '', '', '', Shell);
  RegisterCommand('test.addScript', function: string begin Result := 'Make a form test in JavaScript'; end,
    procedure(ACall: TCommandCall)
    begin
      if Shell.FFolder = '' then
        raise Exception.Create('no project open: ide.openFolder first');
      var Tests := ACall.ArgText('project');
      if Tests = '' then
        Tests := Shell.Testing.TestProjectFolder;
      { the forms a test project can reach are those of its own folders }
      var Files := AddToProject(if Tests <> '' then Tests else Shell.FFolder, 'testscript', ACall.ArgText('form'), '', Tests, False);
      Shell.Testing.ProjectsChanged;
      var Written := TJsonArray.Create;
      var Script := '';
      for var FileName in Files do
      begin
        Written.Add(FileName);
        if FileName.ToLower.EndsWith('.test.js') then
          Script := FileName;
      end;
      ACall.ResultDoc := JsonObjectOf(['path', Script, 'files', Written]);
    end, 'run', '', '', '', Shell);
  RegisterCommand('test.formParts', function: string begin Result := 'The components of a form a script reaches'; end,
    procedure(ACall: TCommandCall)
    begin
      var Wanted := ACall.ArgText('form');
      for var Form in FormsThere() do
        if SameText(Form.TypeName, Wanted) or SameText(Form.Name, Wanted) then
        begin
          var Parts := TJsonArray.Create;
          for var Part in ScriptParts(Form.FileName) do
            Parts.Add(JsonObjectOf(['name', Part.Name, 'class', Part.TypeName]));
          ACall.ResultDoc := JsonObjectOf(['class', Form.TypeName, 'parts', Parts]);
          Exit;
        end;
      raise Exception.Create('no form ' + Wanted + ' in the project');
    end, 'run', '', '', '', Shell);
  { from a routine to its test, made when there is none; from a test to what it tests: the place it went to }
  RegisterCommand('test.create', function: string begin Result := 'Go to a routine''s test, make it'; end,
    procedure(ACall: TCommandCall)
    begin
      var Path := ACall.ArgText('path');
      var Editor := if Path <> '' then Shell.OpenFile(Path) else Shell.ActiveEditor;
      if Editor = nil then
        raise Exception.Create('no source to test');
      var Line := StrToIntDef(ACall.ArgText('line'), 0);
      if Line > 0 then
        Editor.TextPosition := GetPosition(1, Line - 1);
      var Why := Shell.Testing.GoToTest(Editor, if ACall.ArgText('data', 'false') = 'true' then 2 else 1);
      if Why <> '' then
        raise Exception.Create(Why);
      Editor := Shell.ActiveEditor;
      ACall.ResultDoc := JsonObjectOf(['path', Shell.ModuleApi.PathOf(Editor), 'line', Editor.TextPosition.Line + 1, 'column',
        Editor.TextPosition.Char]);
    end, 'run', '', '', '', Shell);

  { version control (git) }
  var GitText := function(const AArguments: array of string): string
    begin
      if Shell.Git.GitRoot = '' then
        Shell.Git.GitRefresh;
      if not Shell.Git.GitRun(AArguments, Result) then
        raise Exception.Create('git: ' + Trim(Result));
    end;
  RegisterCommand('git.diff', function: string begin Result := 'A file''s changes'; end,
    procedure(ACall: TCommandCall)
    begin
      var Path := ACall.ArgText('path');
      ACall.Result := GitText(['diff', 'HEAD', '--', Shell.Git.GitRelative(Path)]);
    end, 'git', '', '', '', Shell);
  RegisterCommand('git.branches', function: string begin Result := 'Branches'; end,
    procedure(ACall: TCommandCall)
    begin
      Shell.Git.GitRefresh;
      var Branches := TJsonArray.Create;
      for var Branch in Shell.Git.GitBranches do
        Branches.Add(Branch);
      ACall.ResultDoc := JsonObjectOf(['current', Shell.Git.GitBranch, 'branches', Branches]);
    end, 'git', '', '', '', Shell);
  RegisterCommand('git.switch', function: string begin Result := 'Switch branch'; end,
    procedure(ACall: TCommandCall)
    begin
      var Branch := ACall.ArgText('branch');
      Shell.SaveAll;
      Shell.Git.GitRefresh;
      if not Shell.Git.GitSwitch(Branch, ACall.ArgText('create', 'false') = 'true') then
        raise Exception.Create('not switched to ' + Branch);
      EmitEvent('vcs.branchChanged', ['branch', Shell.Git.GitBranch]);
      ACall.Result := Shell.Git.GitBranch;
    end, 'git', '', '', '', Shell);
  RegisterCommand('git.history', function: string begin Result := 'Commits'; end,
    procedure(ACall: TCommandCall)
    begin
      var Arguments: TArray<string> := ['log', '--format=%H%x09%an%x09%ad%x09%s', '--date=iso', '-n',
        IntToStr(ACall.ArgInt('count', 20))];
      if ACall.ArgText('path') <> '' then
        Arguments := Arguments + ['--', Shell.Git.GitRelative(ACall.ArgText('path'))];
      var Commits := TJsonArray.Create;
      for var Line in GitText(Arguments).Split([#10]) do
      begin
        var Parts := Line.TrimRight([#13]).Split([#9]);
        if Length(Parts) >= 4 then
          Commits.Add(JsonObjectOf(['hash', Parts[0], 'author', Parts[1], 'date', Parts[2], 'subject', Parts[3]]));
      end;
      ACall.ResultDoc := JsonObjectOf(['commits', Commits]);
    end, 'git', '', '', '', Shell);
  RegisterCommand('git.blame', function: string begin Result := 'Who changed a line'; end,
    procedure(ACall: TCommandCall)
    begin
      Shell.Git.GitRefresh;
      ACall.Result := Shell.Git.GitBlameLine(ACall.ArgText('path'), ACall.ArgInt('line', 1));
    end, 'git', '', '', '', Shell);

  { desktops: the saved layouts }
  RegisterCommand('desktop.list', function: string begin Result := 'Saved desktops'; end,
    procedure(ACall: TCommandCall)
    begin
      var Names := TJsonArray.Create;
      for var Name in Shell.Desktops.SavedDesktops do
        Names.Add(Name);
      ACall.ResultDoc := JsonObjectOf(['desktops', Names]);
    end, 'view', '', '', '', Shell);
  RegisterCommand('desktop.save', function: string begin Result := 'Save the desktop'; end,
    procedure(ACall: TCommandCall)
    begin
      var Name := Trim(ACall.ArgText('name'));
      if Name = '' then
        raise Exception.Create('needs a name');
      Shell.Desktops.SaveDesktop(Name);
    end, 'view', '', '', '', Shell);
  RegisterCommand('desktop.load', function: string begin Result := 'Load a desktop'; end,
    procedure(ACall: TCommandCall)
    begin
      if not Shell.Desktops.LoadDesktop(ACall.ArgText('name')) then
        raise Exception.Create('no desktop ' + ACall.ArgText('name'));
    end, 'view', '', '', '', Shell);
  RegisterCommand('desktop.delete', function: string begin Result := 'Delete a desktop'; end,
    procedure(ACall: TCommandCall) begin Shell.Desktops.DeleteDesktop(ACall.ArgText('name')); end, 'view', '', '',
    '', Shell);

  { searching }
  RegisterCommand('search.inFiles', function: string begin Result := 'Find in files'; end,
    procedure(ACall: TCommandCall)
    begin
      var Folder := ACall.ArgText('folder', Shell.FFolder);
      if Folder = '' then
        raise Exception.Create('no folder: open a project or pass folder');
      Shell.FindInFiles(ACall.ArgText('text'), ACall.ArgText('masks', '*.pas;*.fpr;*.dpr;*.form;*.inc'), Folder,
        ACall.ArgText('caseSensitive', 'false') = 'true', ACall.ArgText('regex', 'false') = 'true',
        ACall.ArgText('skipComments', 'false') = 'true', ACall.ArgText('skipStrings', 'false') = 'true');
      var Found := TJsonArray.Create;
      for var Place in Shell.FoundAt do
        Found.Add(JsonObjectOf(['file', Place.FileName, 'line', Place.Line, 'column', Place.Column, 'text',
          Place.Message]));
      ACall.ResultDoc := JsonObjectOf(['matches', Found]);
    end, 'search', '', '', '', Shell);

  { the earlier Find in Files (the newest first), one shown again }
  RegisterCommand('search.history', function: string begin Result := SRes(@SSearchEarlier); end,
    procedure(ACall: TCommandCall)
    begin
      var Runs := TJsonArray.Create;
      for var Index := 0 to High(Shell.SearchRuns) do
        Runs.Add(JsonObjectOf(['index', Index, 'text', Shell.SearchRuns[Index].Text, 'masks', Shell.SearchRuns[Index].Masks,
          'folder', Shell.SearchRuns[Index].Folder, 'count', Length(Shell.SearchRuns[Index].Found)]));
      ACall.ResultDoc := JsonObjectOf(['runs', Runs]);
    end, 'search', '', '', '', Shell);
  RegisterCommand('search.showResults', function: string begin Result := SRes(@SSearchShowEarlier); end,
    procedure(ACall: TCommandCall)
    begin
      var Index := ACall.ArgInt('index', 0);
      if (Index < 0) or (Index > High(Shell.SearchRuns)) then
        raise Exception.Create('no such search: ' + IntToStr(Index));
      Shell.ShowSearchRun(Index);
      var Found := TJsonArray.Create;
      for var Place in Shell.FoundAt do
        Found.Add(JsonObjectOf(['file', Place.FileName, 'line', Place.Line, 'column', Place.Column, 'text', Place.Message]));
      ACall.ResultDoc := JsonObjectOf(['text', Shell.SearchRuns[Index].Text, 'matches', Found]);
    end, 'search', '', '', '', Shell);
end;

end.
