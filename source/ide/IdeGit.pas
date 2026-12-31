unit IdeGit;

{ git: the changes panel (status, diff, commit), history, branches, pull and push, blame, the changed lines' marks - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Process, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.ListBox,
  Vcl.Panel, Vcl.Bar, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe;
{$ENDREGION}

type
  TIdeGit = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    { git (status, diff, commit): the changes panel (checked files are committed), the repository's root, the
      branch in the status bar; nothing when the project is not in a repository }
    GitPanel: TPanel;
    GitList: TListBox;
    { Git History: the commits (of the repository, or of a file), each "hash date author subject" }
    GitHistoryList: TListBox;
    GitHistoryHashes: TArray<string>;
    GitHistoryFile: string;
    GitPaths: TArray<string>;
    GitCodes: TArray<string>;
    { git's two letters of each (the index, the working tree), and a renamed file's old path }
    GitStates: TArray<string>;
    GitOldPaths: TArray<string>;
    GitRoot: string;
    GitBranch: string;
    GitError: string;
    { a pull or a push is running }
    GitBusy: Boolean;
    { what git last said about a folder it does not open: logged once }
    GitRefusal: string;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { File > Open From Version Control: a repository cloned into a folder under AParent (its name from the URL);
      '' or git's words when it failed - AFolder the clone }
    function CloneRepository(const AUrl, AParent: string; out AFolder: string): string;
    function GitRun(const AArguments: array of string; out AOutput: string): Boolean; overload;
    { AInput: git's standard input }
    function GitRun(const AArguments: array of string; const AInput: TBytes; out AOutput: string): Boolean; overload;
    { the open files and forms that git changed read again, then the status }
    procedure FilesChanged;
    { failed: git's words in the log and, with a person there, in a message box }
    procedure ShowFailure(const AText: string);
    procedure GitRefresh;
    function GitRelative(const APath: string): string;
    { the editor's margin: the lines that differ from the last commit (git diff -U0 HEAD; a new file: all) }
    procedure GitMarkLines(AEditor: TCodeEditor; const AFileName: string);
    procedure GitShowDiff(AIndex: Integer);
    function GitCommit(const AMessage: string): Boolean;
    { the local branches (the current one marked by GitBranch's start) }
    function GitBranches: TArray<string>;
    { on to a branch (ANew: made first, from where it is) - git switch; the status again }
    function GitSwitch(const ABranch: string; ANew: Boolean = False): Boolean;
    { on to a branch from a menu: the open files saved first, a failure shown }
    procedure SwitchBranch(const ABranch: string; ANew: Boolean = False);
    { git pull / git push of the current branch (the user's remote, as configured), as a job that can be cancelled
      while it talks to the remote; the output into the log }
    procedure GitPullPush(APush: Boolean);
    { git blame of AFile's line ALine (1-based): 'hash author date: summary' ('' when it has none - not committed) }
    function GitBlameLine(const AFile: string; ALine: Integer): string;
    procedure GitListDblClick(ASender: TObject; AIndex: Integer);
    { the commits (AFile's only when given), the newest first, 200 at most; a commit's changes in a diff tab }
    procedure RefreshGitHistory(const AFile: string = '');
    procedure GitShowCommit(AIndex: Integer);
    procedure GitHistoryDblClick(ASender: TObject; AIndex: Integer);
    procedure GitCommitClick(ASender: TObject);
    procedure GitRefreshClick(ASender: TObject);
    { the status bars' menus: the editor's line (Go to Line | Insert, Overwrite | Encoding > | zoom | wrap, minimap),
      the window's (Copy | Branches >, Pull, Push | Git History, Refresh) }
    procedure AddBranchMenu(APopup: TPopupMenu);
    { the branches themselves (the status bar's branch cell): the current one checked, New Branch, Pull, Push }
    procedure AddBranches(APopup: TPopupMenu);
    procedure NewBranchClick(ASender: TObject);
  end;

{ git run in AFolder, its output as bytes; AIndexFile: the index it works on instead of the repository's ('': the
  repository's). Never asks on a terminal }
function GitWithIndex(const AFolder, AIndexFile: string; const AArguments: array of string): TProcRawResult;
{ https://user:token@host: without the user and the token }
function WithoutCredentials(const AText: string): string;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Math, System.RegularExpressions, System.EncodingDetect, Vcl.TreeView, System.Lang, Vcl.InputDialog,
  Vcl.Base.Dialogs, Vcl.Jobs, IdeShell, IdeStrings, IdeMenus;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeGitShell = class helper for TIdeGit
    function Shell: TIdeShell; inline;
  end;

function TIdeGitShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

function WithoutCredentials(const AText: string): string;
begin
  Result := TRegEx.Replace(AText, '(https?://)[^/@\s]+@', '$1***@', [roIgnoreCase]);
end;

{ git's own words and names are UTF-8, a file's lines (a diff) as the file has them: UTF-8 or Windows' code page }
function DecodedOutput(const ABytes: TBytes): string;
begin
  if TEncodingDetector.IsValidUtf8(ABytes, False) then
    Exit(TEncoding.UTF8.GetString(ABytes));
  var Ansi := TEncoding.GetEncoding(GetACP);
  var Parts: TArray<string> := nil;
  var LineStart := 0;
  while LineStart < Length(ABytes) do
  begin
    var LineEnd := LineStart;
    while (LineEnd < High(ABytes)) and (ABytes[LineEnd] <> 10) do
      Inc(LineEnd);
    var Line := Copy(ABytes, LineStart, LineEnd - LineStart + 1);
    Parts := Parts + [if TEncodingDetector.IsValidUtf8(Line, False) then TEncoding.UTF8.GetString(Line) else Ansi.GetString(Line)];
    LineStart := LineEnd + 1;
  end;
  Result := string.Join('', Parts);
end;

{ git run in AFolder without ever asking on a terminal (its credential manager has its own window) }
function RunGit(const AFolder: string; const AArguments: array of string; const AInput: TBytes;
  const AIsCancelled: TProcCancelQuery = nil; const AIndexFile: string = ''): TProcRawResult;
begin
  var Options := TProcOptions.Create;
  Options.TimeoutMs := 0;
  Options.WorkDir := AFolder;
  Options.PutEnv('GIT_TERMINAL_PROMPT', '0');
  Options.PutEnv('GIT_EDITOR', 'true');
  Options.PutEnv('LC_ALL', 'C.UTF-8');
  if AIndexFile <> '' then
    Options.PutEnv('GIT_INDEX_FILE', AIndexFile);
  var Arguments: TArray<string> := ['-c', 'core.quotepath=off'];
  for var Argument in AArguments do
    Arguments := Arguments + [Argument];
  Result := TProcess.ExecRaw('git', Arguments, Options, AInput, AIsCancelled);
end;

function GitWithIndex(const AFolder, AIndexFile: string; const AArguments: array of string): TProcRawResult;
begin
  Result := RunGit(AFolder, AArguments, nil, nil, AIndexFile);
end;

{ what a run said: its output, and its errors when it failed or said nothing else (a switch reports there) }
function SaidBy(const ARan: TProcRawResult): string;
begin
  if ARan.SpawnFailed then
    Exit(ARan.SpawnError);
  Result := DecodedOutput(ARan.StdOut);
  if (ARan.ExitCode <> 0) or (Trim(Result) = '') then
    Result := Result + DecodedOutput(ARan.StdErr);
end;

function IsConflictState(const AState: string): Boolean;
begin
  Result := (AState = 'UU') or (AState = 'AA') or (AState = 'DD') or (AState = 'AU') or (AState = 'UA') or
    (AState = 'DU') or (AState = 'UD');
end;

{ the file still has git's marks around the two sides }
function HasConflictMarks(const AFileName: string): Boolean;
begin
  if not FileExists(AFileName) then
    Exit(False);
  var Text := #10 + DecodedOutput(TFile.ReadAllBytes(AFileName));
  Result := Text.Contains(#10'<<<<<<< ') and Text.Contains(#10'>>>>>>> ');
end;

constructor TIdeGit.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

procedure TIdeGit.AddBranchMenu(APopup: TPopupMenu);
begin
  { Branches >: the local ones (the current checked), New Branch; then Pull, Push }
  var Branching := APopup.AddSubmenu(SRes(@SGitBranches));
  var Current := Trim(GitBranch.Split([' ', '['])[0]);
  for var BranchName in GitBranches do
  begin
    Branching.AddItem((if SameText(BranchName, Current) then #$2713 + ' ' else '    ') + BranchName,
      ClickWith(BranchName, procedure(AName: string) begin SwitchBranch(AName); end));
  end;
  Branching.AddSeparator;
  Branching.AddItem(SRes(@SGitNewBranch), NewBranchClick);
  APopup.AddItem(SRes(@SGitPull), procedure(ASender: TObject) begin GitPullPush(False); end).Enabled := not GitBusy;
  APopup.AddItem(SRes(@SGitPush), procedure(ASender: TObject) begin GitPullPush(True); end).Enabled := not GitBusy;
end;

procedure TIdeGit.AddBranches(APopup: TPopupMenu);
begin
  var Current := Trim(GitBranch.Split([' ', '['])[0]);
  for var BranchName in GitBranches do
    APopup.AddItem(StringReplace(BranchName, '&', '&&', [rfReplaceAll]),
      ClickWith(BranchName, procedure(AName: string) begin SwitchBranch(AName); end)).Checked := SameText(BranchName, Current);
  APopup.AddSeparator;
  APopup.AddItem(SRes(@SGitNewBranch), NewBranchClick);
  APopup.AddSeparator;
  APopup.AddItem(SRes(@SGitPull), procedure(ASender: TObject) begin GitPullPush(False); end).Enabled := not GitBusy;
  APopup.AddItem(SRes(@SGitPush), procedure(ASender: TObject) begin GitPullPush(True); end).Enabled := not GitBusy;
end;

procedure TIdeGit.NewBranchClick(ASender: TObject);
begin
  var Name := '';
  if InputQuery(DialogCaption(SRes(@SGitNewBranch)), SRes(@SGitBranchName), Name) then
    SwitchBranch(Name, True);
end;

function TIdeGit.CloneRepository(const AUrl, AParent: string; out AFolder: string): string;
begin
  { https://host/owner/name.git, git@host:owner/name, a local path: its last part without .git }
  var Name := AUrl.TrimRight(['/', '\']);
  var Cut := Name.LastIndexOfAny(['/', '\', ':']);
  if Cut >= 0 then
    Name := Copy(Name, Cut + 2, MaxInt);
  if Name.EndsWith('.git', True) then
    Name := Copy(Name, 1, Length(Name) - 4);
  if Name = '' then
    Name := 'repository';
  AFolder := IncludeTrailingPathDelimiter(AParent) + Name;
  var Ran := RunGit(AParent, ['clone', '--', AUrl, AFolder], nil);
  if not Ran.SpawnFailed and (Ran.ExitCode = 0) then
    Exit('');
  var Output := Trim(SaidBy(Ran));
  Result := WithoutCredentials(if Output = '' then 'git clone ' + AUrl else Output);
end;

function TIdeGit.GitRun(const AArguments: array of string; out AOutput: string): Boolean;
begin
  Result := GitRun(AArguments, nil, AOutput);
end;

function TIdeGit.GitRun(const AArguments: array of string; const AInput: TBytes; out AOutput: string): Boolean;
begin
  AOutput := '';
  Result := False;
  if Shell.FFolder = '' then
    Exit;
  { paths with / (the process layer drops a \ before git sees it); the exit code decides (git writes warnings on
    stderr) }
  var Ran := RunGit(Shell.FFolder, AArguments, AInput);
  Result := not Ran.SpawnFailed and (Ran.ExitCode = 0);
  AOutput := SaidBy(Ran);
end;

procedure TIdeGit.FilesChanged;
begin
  Shell.FileSync.CheckFiles;
  Shell.FormDesigner.CheckFormFiles;
  Shell.FileSync.Notify;
  GitRefresh;
end;

procedure TIdeGit.ShowFailure(const AText: string);
begin
  var Said := WithoutCredentials(Trim(AText));
  Shell.Log(Said, okError);
  if not Vcl.Base.Forms.Application.Unattended then
    ShowMessageBox(Said, mkError);
end;

{ "## main...origin/main [ahead 1, behind 2]" and "XY path" (git status --porcelain -b -z: #0 after each, a renamed
  file's old path as the next one): the branch with its counts in the status bar, the changed files in the panel and
  beside their names in the project tree }
procedure TIdeGit.GitRefresh;
begin
  { the boxes the user cleared stay so }
  var Cleared: TArray<string> := nil;
  for var Index := 0 to Min(GitList.Items.Count, Length(GitPaths)) - 1 do
    if not GitList.Items[Index].Checked then
      Cleared := Cleared + [GitPaths[Index]];
  GitPaths := nil;
  GitCodes := nil;
  GitStates := nil;
  GitOldPaths := nil;
  GitBranch := '';
  GitRoot := '';
  var Output: string;
  if GitRun(['rev-parse', '--show-toplevel'], Output) then
    GitRoot := IncludeTrailingPathDelimiter(Trim(Output).Replace('/', '\'))
  else if Output.Contains('dubious ownership') and (Output <> GitRefusal) then
  begin
    { a repository, but another user's: git says what to do }
    GitRefusal := Output;
    Shell.Log(Trim(Output), okWarning);
  end;
  if (GitRoot <> '') and GitRun(['--no-optional-locks', 'status', '--porcelain', '-z', '-b', '-uall', '--', '.'], Output) then
  begin
    var Entries := Output.Split([#0]);
    var At := 0;
    while At <= High(Entries) do
    begin
      var Line := Entries[At];
      Inc(At);
      if Line.StartsWith('## ') then
      begin
        var Head := Copy(Line, 4, MaxInt);
        var Counts := '';
        var Bracket := Pos('[', Head);
        if Bracket > 0 then
        begin
          var Inside := Copy(Head, Bracket + 1, Pos(']', Head) - Bracket - 1);
          for var Part in Inside.Split([',']) do
          begin
            var Item := Trim(Part);
            if Item.StartsWith('ahead ') then
              Counts := Counts + ' ' + #$2191 + Copy(Item, 7, MaxInt)
            else if Item.StartsWith('behind ') then
              Counts := Counts + ' ' + #$2193 + Copy(Item, 8, MaxInt);
          end;
          Head := Trim(Copy(Head, 1, Bracket - 1));
        end;
        if Pos('...', Head) > 0 then
          Head := Copy(Head, 1, Pos('...', Head) - 1);
        if Head.StartsWith('No commits yet on ') then
          Head := Copy(Head, 19, MaxInt);
        GitBranch := Head + Counts;
      end
      else if Length(Line) > 3 then
      begin
        var State := Copy(Line, 1, 2);
        var OldPath := '';
        if State.Contains('R') or State.Contains('C') then
        begin
          if (At <= High(Entries)) and State.Contains('R') then
            OldPath := GitRoot + Entries[At].Replace('/', '\');
          Inc(At);
        end;
        GitPaths := GitPaths + [GitRoot + Copy(Line, 4, MaxInt).Replace('/', '\')];
        GitCodes := GitCodes + [if State = '??' then 'U' else Trim(State)];
        GitStates := GitStates + [State];
        GitOldPaths := GitOldPaths + [OldPath];
      end;
    end;
  end;
  { the panel: the files, checked }
  GitList.Items.BeginUpdate;
  try
    GitList.Items.Clear;
    for var Index := 0 to High(GitPaths) do
    begin
      var Shown := GitPaths[Index];
      if SameText(Copy(Shown, 1, Length(Shell.FFolder) + 1), IncludeTrailingPathDelimiter(Shell.FFolder)) then
        Shown := Copy(Shown, Length(Shell.FFolder) + 2, MaxInt);
      var Chosen := True;
      for var Path in Cleared do
        if SameText(Path, GitPaths[Index]) then
          Chosen := False;
      GitList.Items.Add(GitCodes[Index] + '   ' + Shown).Checked := Chosen;
    end;
  finally
    GitList.Items.EndUpdate;
  end;
  { the project tree: the code as the file's badge }
  { every file's node, a form under its unit too }
  var MarkNodes: TProc<TTreeNode>;
  MarkNodes := procedure(AParent: TTreeNode)
    begin
      for var Index := 0 to AParent.Children.Count - 1 do
      begin
        var Node := TTreeNode(AParent.Children.Items[Index]);
        var Code := '';
        for var Changed := 0 to High(GitPaths) do
          if SameText(GitPaths[Changed], Node.Hint) then
            Code := GitCodes[Changed];
        Node.Badge := Code;
        MarkNodes(Node);
      end;
    end;
  if Shell.Tree.RootNodes.Count > 0 then
    MarkNodes(TTreeNode(Shell.Tree.RootNodes.Items[0]));
  { the open units' margins }
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
    if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] is TCodeEditor) then
      GitMarkLines(TCodeEditor(Shell.Tabs.Pages[Index].Controls[0]), Shell.Tabs.Pages[Index].Hint);
end;

procedure TIdeGit.GitMarkLines(AEditor: TCodeEditor; const AFileName: string);
begin
  if (GitRoot = '') or (AEditor = nil) or not FileExists(AFileName) then
    Exit;
  var Code := '';
  for var Index := 0 to High(GitPaths) do
    if SameText(GitPaths[Index], AFileName) then
      Code := GitCodes[Index];
  var Count := AEditor.Lines.Count;
  var Marked: TArray<Boolean>;
  SetLength(Marked, Count);
  if (Code = 'U') or (Code = 'A') then
    for var Index := 0 to Count - 1 do
      Marked[Index] := True
  else if Code <> '' then
  begin
    var Output: string;
    if GitRun(['diff', '-U0', 'HEAD', '--', GitRelative(AFileName)], Output) then
      for var Line in Output.Replace(#13, '').Split([#10]) do
        if Line.StartsWith('@@ ') then
        begin
          { "@@ -a,b +c,d @@": d lines from c (none: removed after c) }
          var Plus := Copy(Line, Pos('+', Line) + 1, MaxInt);
          Plus := Copy(Plus, 1, Pos(' ', Plus) - 1);
          var Comma := Pos(',', Plus);
          var First := StrToIntDef(if Comma > 0 then Copy(Plus, 1, Comma - 1) else Plus, 0);
          var Lines := if Comma > 0 then StrToIntDef(Copy(Plus, Comma + 1, MaxInt), 1) else 1;
          if Lines = 0 then
          begin
            if (First >= 1) and (First <= Count) then
              Marked[First - 1] := True;
          end
          else
            for var Index := First - 1 to First + Lines - 2 do
              if (Index >= 0) and (Index < Count) then
                Marked[Index] := True;
        end;
  end;
  for var Index := 0 to Count - 1 do
  begin
    AEditor.Lines.ExcludeFlag(Index, sfLineStateNormal);
    AEditor.Lines.ExcludeFlag(Index, sfLineStateModified);
    if Marked[Index] then
      AEditor.Lines.LineState[Index] := lsModified;
  end;
  AEditor.Invalidate;
  { on the scroll bar too }
  Shell.RefreshOverviewMarks(AEditor, AFileName);
end;

{ a path as git takes it from the project folder (where it runs): relative, with / }
function TIdeGit.GitRelative(const APath: string): string;
begin
  Result := ExtractRelativePath(IncludeTrailingPathDelimiter(Shell.FFolder), APath).Replace('\', '/');
end;

procedure TIdeGit.RefreshGitHistory(const AFile: string);
begin
  GitHistoryFile := AFile;
  GitHistoryHashes := nil;
  GitHistoryList.Items.BeginUpdate;
  try
    GitHistoryList.Items.Clear;
    var Output: string;
    var Arguments: TArray<string> := ['log', '-n', '200', '--date=short', '--format=%h%x09%ad%x09%an%x09%s'];
    if AFile <> '' then
      Arguments := Arguments + ['--follow', '--', GitRelative(AFile)];
    if not GitRun(Arguments, Output) then
      Exit;
    for var Line in Output.Replace(#13#10, #10).Split([#10]) do
    begin
      var Parts := Line.Split([#9]);
      if Length(Parts) < 4 then
        Continue;
      GitHistoryHashes := GitHistoryHashes + [Parts[0]];
      GitHistoryList.Items.Add(Format('%s  %s  %s  %s', [Parts[0], Parts[1], Parts[2], Parts[3]]));
    end;
  finally
    GitHistoryList.Items.EndUpdate;
  end;
end;

procedure TIdeGit.GitShowCommit(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(GitHistoryHashes)) then
    Exit;
  var Output: string;
  var Arguments: TArray<string> := ['show', '--stat', '--patch', GitHistoryHashes[AIndex]];
  if GitHistoryFile <> '' then
    Arguments := Arguments + ['--', GitRelative(GitHistoryFile)];
  if not GitRun(Arguments, Output) then
    Exit;
  var Folder := IncludeTrailingPathDelimiter(GetEnvironmentVariable('TEMP')) + 'lumi-diff';
  ForceDirectories(Folder);
  var DiffFile := IncludeTrailingPathDelimiter(Folder) + GitHistoryHashes[AIndex] + '.diff';
  TFile.WriteAllText(DiffFile, Output, TEncoding.UTF8);
  var Editor := Shell.OpenFile(DiffFile);
  if Assigned(Editor) then
  begin
    Editor.Text := Output;
    Editor.ReadOnly := True;
  end;
end;

procedure TIdeGit.GitHistoryDblClick(ASender: TObject; AIndex: Integer);
begin
  GitShowCommit(AIndex);
end;

{ the file's change against the last commit (a new file: all of it), in a .diff tab }
procedure TIdeGit.GitShowDiff(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(GitPaths)) then
    Exit;
  var Output: string;
  if GitCodes[AIndex] = 'U' then
    GitRun(['diff', '--no-index', '--', 'NUL', GitRelative(GitPaths[AIndex])], Output)
  else
    GitRun(['diff', 'HEAD', '--', GitRelative(GitPaths[AIndex])], Output);
  var Folder := IncludeTrailingPathDelimiter(GetEnvironmentVariable('TEMP')) + 'lumi-diff';
  ForceDirectories(Folder);
  var DiffFile := Folder + ExtractFileName(GitPaths[AIndex]) + '.diff';
  TFile.WriteAllText(DiffFile, Output, TEncoding.UTF8);
  var Editor := Shell.OpenFile(DiffFile);
  if Assigned(Editor) then
  begin
    Editor.Text := Output;
    Editor.ReadOnly := True;
  end;
end;

{ the checked files added and committed (only they). A file staged in part outside the IDE is committed as it is
  staged; a merge is committed whole (git takes no choice of files there) }
function TIdeGit.GitCommit(const AMessage: string): Boolean;
begin
  Result := False;
  if Trim(AMessage) = '' then
    Exit;
  var Output: string;
  var Merging := GitRun(['rev-parse', '-q', '--verify', 'MERGE_HEAD'], Output) or
    GitRun(['rev-parse', '-q', '--verify', 'CHERRY_PICK_HEAD'], Output);
  var ToAdd: TArray<string> := nil;
  var Paths: TArray<string> := nil;
  var StagedInPart := '';
  var OthersStaged := False;
  for var Index := 0 to Min(GitList.Items.Count, Length(GitPaths)) - 1 do
  begin
    var State := GitStates[Index];
    var InConflict := IsConflictState(State);
    var Staged := not InConflict and (State <> '??') and (State[1] <> ' ');
    if not GitList.Items[Index].Checked then
    begin
      OthersStaged := OthersStaged or Staged;
      Continue;
    end;
    if InConflict and HasConflictMarks(GitPaths[Index]) then
    begin
      GitError := SRes(@SGitConflictLeft, [ExtractFileName(GitPaths[Index])]);
      Shell.Log(GitError, okError);
      Exit;
    end;
    Paths := Paths + [GitRelative(GitPaths[Index])];
    if GitOldPaths[Index] <> '' then
      Paths := Paths + [GitRelative(GitOldPaths[Index])];
    if not Staged then
      ToAdd := ToAdd + [GitRelative(GitPaths[Index])]
    else if State[2] <> ' ' then
      StagedInPart := ExtractFileName(GitPaths[Index]);
  end;
  GitError := 'nothing checked';
  if Paths = nil then
    Exit;
  if (StagedInPart <> '') and OthersStaged and not Merging then
  begin
    GitError := SRes(@SGitStagedInPart, [StagedInPart]);
    Shell.Log(GitError, okError);
    Exit;
  end;

  { the names through standard input: any number of them, and none read as a pattern }
  var NamesOf := function(const APaths: TArray<string>): TBytes
    begin
      var Text := '';
      for var Path in APaths do
        Text := Text + ':(literal)' + Path + #0;
      Result := TEncoding.UTF8.GetBytes(Text);
    end;
  if (ToAdd <> nil) and
    not GitRun(['add', '-A', '--pathspec-from-file=-', '--pathspec-file-nul'], NamesOf(ToAdd), Output) then
  begin
    GitError := 'add: ' + Trim(Output);
    Shell.Log(Trim(Output), okError);
    Exit;
  end;
  if Merging or (StagedInPart <> '') then
    Result := GitRun(['commit', '-q', '-m', AMessage], Output)
  else
    Result := GitRun(['commit', '-q', '-m', AMessage, '--pathspec-from-file=-', '--pathspec-file-nul'], NamesOf(Paths), Output);
  GitError := if Result then '' else 'commit: ' + Trim(Output);
  if Result then
  begin
    Shell.Log(SRes(@SGitCommitted, [Trim(AMessage.Split([#10])[0])]));
    EmitEvent('vcs.committed', ['message', AMessage, 'files', Length(Paths)]);
  end
  else
    Shell.Log(Trim(Output), okError);
  GitRefresh;
end;

function TIdeGit.GitBranches: TArray<string>;
begin
  Result := nil;
  var Output: string;
  if not GitRun(['branch', '--format=%(refname:short)'], Output) then
    Exit;
  for var Line in Output.Replace(#13, '').Split([#10]) do
    if Trim(Line) <> '' then
      Result := Result + [Trim(Line)];
end;

function TIdeGit.GitSwitch(const ABranch: string; ANew: Boolean): Boolean;
begin
  Result := False;
  { (a name that begins with - would be an option) }
  if (Trim(ABranch) = '') or Trim(ABranch).StartsWith('-') then
    Exit;
  var Output: string;
  Result := if ANew then GitRun(['switch', '-c', Trim(ABranch)], Output) else GitRun(['switch', Trim(ABranch)], Output);
  GitError := if Result then '' else 'switch: ' + Trim(Output);
  Shell.Log(Trim(Output), if Result then okInfo else okError);
  FilesChanged;
end;

procedure TIdeGit.SwitchBranch(const ABranch: string; ANew: Boolean);
begin
  Shell.SaveAll;
  if not GitSwitch(ABranch, ANew) and (GitError <> '') and not Vcl.Base.Forms.Application.Unattended then
    ShowMessageBox(GitError, mkError);
end;

function TIdeGit.GitBlameLine(const AFile: string; ALine: Integer): string;
begin
  Result := '';
  var Output: string;
  if not GitRun(['blame', '--porcelain', '-L', IntToStr(ALine) + ',' + IntToStr(ALine), '--', GitRelative(AFile)], Output) then
    Exit;
  var Hash := '';
  var Author := '';
  var When := '';
  var Summary := '';
  for var Line in Output.Replace(#13, '').Split([#10]) do
    if Hash = '' then
      Hash := Copy(Line, 1, 8)
    else if Line.StartsWith('author ') then
      Author := Copy(Line, 8, MaxInt)
    else if Line.StartsWith('author-time ') then
      When := FormatDateTime('yyyy-mm-dd hh:nn', EncodeDate(1970, 1, 1) + StrToInt64Def(Copy(Line, 13, MaxInt), 0) / 86400) + ' UTC'
    else if Line.StartsWith('summary ') then
      Summary := Copy(Line, 9, MaxInt);
  if (Hash = '') or Hash.StartsWith('00000000') then
    Exit;
  Result := Format('%s %s %s: %s', [Hash, Author, When, Summary]);
end;

procedure TIdeGit.GitPullPush(APush: Boolean);
begin
  if GitBusy or (GitRoot = '') then
    Exit;
  Shell.SaveAll;
  GitBusy := True;
  GitError := '';
  var Folder := Shell.FFolder;
  var Title := if APush then 'git push' else 'git pull';
  Shell.Log(Title);
  var Cancelled := False;
  var Job := StartJob('git', Title, procedure begin Cancelled := True; end);
  var Finish: TProc<TProcRawResult> := procedure(ARan: TProcRawResult)
    begin
      GitBusy := False;
      var Done := not ARan.SpawnFailed and (ARan.ExitCode = 0);
      { a pull: the remote's commits are here, now the files (nothing else runs meanwhile, and it cannot be cut off
        half way) }
      if Done and not APush then
      begin
        ARan := RunGit(Folder, ['merge', '--ff-only', '@{upstream}'], nil);
        Done := not ARan.SpawnFailed and (ARan.ExitCode = 0);
      end;
      var Said := WithoutCredentials(Trim(SaidBy(ARan)));
      FinishJob(Job, Done, 'null', ARan.Cancelled);
      if Done then
        Shell.Log(Said)
      else if not ARan.Cancelled then
      begin
        GitError := Said;
        ShowFailure(Said);
      end;
      FilesChanged;
    end;
  TThread.CreateAnonymousThread(procedure
    begin
      var Ran := RunGit(Folder, [if APush then 'push' else 'fetch'], nil, function: Boolean begin Result := Cancelled; end);
      Vcl.Base.Forms.Queue(procedure begin Finish(Ran); end);
    end).Start;
end;

procedure TIdeGit.GitListDblClick(ASender: TObject; AIndex: Integer);
begin
  GitShowDiff(AIndex);
end;

procedure TIdeGit.GitCommitClick(ASender: TObject);
begin
  Shell.SaveAll;
  { a commit that failed (a hook, no name set): what git said, and the message again }
  var Message := '';
  while InputQueryMulti(SRes(@SGitCommit), SRes(@SGitMessage), Message) do
  begin
    if (Trim(Message) = '') or GitCommit(Message) then
      Break;
    ShowMessageBox(WithoutCredentials(GitError), mkError);
  end;
end;

procedure TIdeGit.GitRefreshClick(ASender: TObject);
begin
  GitRefresh;
end;

end.
