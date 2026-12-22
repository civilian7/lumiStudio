unit IdeGit;

{ git: the changes panel (status, diff, commit), history, branches, pull and push, blame, the changed lines' marks - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.ListBox,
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
    GitRoot: string;
    GitBranch: string;
    GitError: string;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { File > Open From Version Control: a repository cloned into a folder under AParent (its name from the URL);
      '' or git's words when it failed - AFolder the clone }
    function CloneRepository(const AUrl, AParent: string; out AFolder: string): string;
    function GitRun(const AArguments: array of string; out AOutput: string): Boolean;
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
    { git pull / git push of the current branch (the user's remote, as configured); the output into the log }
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

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Math, Vcl.TreeView, System.Lang, Vcl.InputDialog, IdeShell, IdeStrings, IdeMenus;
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
      ClickWith(BranchName, procedure(AName: string) begin GitSwitch(AName); end));
  end;
  Branching.AddSeparator;
  Branching.AddItem(SRes(@SGitNewBranch), NewBranchClick);
  APopup.AddItem(SRes(@SGitPull), procedure(ASender: TObject) begin GitPullPush(False); end);
  APopup.AddItem(SRes(@SGitPush), procedure(ASender: TObject) begin GitPullPush(True); end);
end;

procedure TIdeGit.AddBranches(APopup: TPopupMenu);
begin
  var Current := Trim(GitBranch.Split([' ', '['])[0]);
  for var BranchName in GitBranches do
    APopup.AddItem(StringReplace(BranchName, '&', '&&', [rfReplaceAll]),
      ClickWith(BranchName, procedure(AName: string) begin GitSwitch(AName); end)).Checked := SameText(BranchName, Current);
  APopup.AddSeparator;
  APopup.AddItem(SRes(@SGitNewBranch), NewBranchClick);
  APopup.AddSeparator;
  APopup.AddItem(SRes(@SGitPull), procedure(ASender: TObject) begin GitPullPush(False); end);
  APopup.AddItem(SRes(@SGitPush), procedure(ASender: TObject) begin GitPullPush(True); end);
end;

procedure TIdeGit.NewBranchClick(ASender: TObject);
begin
  var Name := '';
  if SCInputQuery(DialogCaption(SRes(@SGitNewBranch)), SRes(@SGitBranchName), Name) then
    GitSwitch(Name, True);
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
  var Output := '';
  var ExitStatus := RunToEnd('git', ['clone', '--', AUrl, AFolder], Output, AParent, True);
  if ExitStatus = 0 then
    Result := ''
  else
    Result := if Trim(Output) = '' then 'git clone ' + AUrl else Trim(Output);
end;

function TIdeGit.GitRun(const AArguments: array of string; out AOutput: string): Boolean;
begin
  AOutput := '';
  Result := False;
  if Shell.FFolder = '' then
    Exit;
  { paths with / (the process layer drops a \ before git sees it) }
  var Arguments: TArray<string> := ['-c', 'core.quotepath=off'];
  for var Argument in AArguments do
    Arguments := Arguments + [Argument];
  { the exit code decides (git writes warnings on stderr); stderr in the output }
  var Raw: string := '';
  try
    Result := RunToEnd('git', Arguments, Raw, Shell.FFolder, True) = 0;
  except
    Result := False;
  end;
  AOutput := Raw;
end;

{ "## main...origin/main [ahead 1, behind 2]" and "XY path" lines (git status --porcelain -b): the branch with
  its counts in the status bar, the changed files in the panel and beside their names in the project tree }
procedure TIdeGit.GitRefresh;
begin
  GitPaths := nil;
  GitCodes := nil;
  GitBranch := '';
  GitRoot := '';
  var Output: string;
  if GitRun(['rev-parse', '--show-toplevel'], Output) then
    GitRoot := IncludeTrailingPathDelimiter(Trim(Output).Replace('/', '\'));
  if (GitRoot <> '') and GitRun(['status', '--porcelain', '-b', '-uall', '--', '.'], Output) then
    for var Line in Output.Replace(#13, '').Split([#10]) do
    begin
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
        var Path := Copy(Line, 4, MaxInt);
        if Pos(' -> ', Path) > 0 then
          Path := Copy(Path, Pos(' -> ', Path) + 4, MaxInt);
        Path := Path.Trim(['"']);
        GitPaths := GitPaths + [GitRoot + Path.Replace('/', '\')];
        GitCodes := GitCodes + [if Copy(Line, 1, 2) = '??' then 'U' else Trim(Copy(Line, 1, 2))];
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
      GitList.Items.Add(GitCodes[Index] + '   ' + Shown).Checked := True;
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

{ the checked files added and committed (only they) }
function TIdeGit.GitCommit(const AMessage: string): Boolean;
begin
  Result := False;
  if Trim(AMessage) = '' then
    Exit;
  var Paths: TArray<string> := nil;
  for var Index := 0 to Min(GitList.Items.Count, Length(GitPaths)) - 1 do
    if GitList.Items[Index].Checked then
      Paths := Paths + [GitRelative(GitPaths[Index])];
  GitError := 'nothing checked';
  if Paths = nil then
    Exit;
  var Output: string;
  var Arguments: TArray<string> := ['add', '-A', '--'];
  if not GitRun(Arguments + Paths, Output) then
  begin
    GitError := 'add: ' + Trim(Output);
    Shell.Log(Trim(Output));
    Exit;
  end;
  Arguments := ['commit', '-q', '-m', AMessage, '--'];
  Result := GitRun(Arguments + Paths, Output);
  GitError := if Result then '' else 'commit: ' + Trim(Output);
  if Result then
  begin
    Shell.Log(SRes(@SGitCommitted, [Trim(AMessage.Split([#10])[0])]));
    EmitEvent('vcs.committed', ['message', AMessage, 'files', Length(Paths)]);
  end
  else
    Shell.Log(Trim(Output));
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
  if Trim(ABranch) = '' then
    Exit;
  var Output: string;
  Result := if ANew then GitRun(['switch', '-c', Trim(ABranch)], Output) else GitRun(['switch', Trim(ABranch)], Output);
  GitError := if Result then '' else 'switch: ' + Trim(Output);
  Shell.Log(Trim(Output));
  GitRefresh;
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
  var Output: string;
  var Done := if APush then GitRun(['push'], Output) else GitRun(['pull', '--ff-only'], Output);
  GitError := if Done then '' else Trim(Output);
  Shell.Log(Trim(Output));
  GitRefresh;
end;

procedure TIdeGit.GitListDblClick(ASender: TObject; AIndex: Integer);
begin
  GitShowDiff(AIndex);
end;

procedure TIdeGit.GitCommitClick(ASender: TObject);
begin
  var Message := '';
  if SCInputQueryMulti(SRes(@SGitCommit), SRes(@SGitMessage), Message) then
    GitCommit(Message);
end;

procedure TIdeGit.GitRefreshClick(ASender: TObject);
begin
  GitRefresh;
end;

end.
