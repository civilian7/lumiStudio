unit IdeStatusLine;

{ The main window's status bar: at the left the git branch, the last build's errors and warnings, what the IDE is
  doing (building, running, debugging, the build's result) and the message; at the right the project, its build
  configuration and platform. A cell with nothing to say is not there; one that can be clicked has its menu or goes
  to what it tells. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls,
  Vcl.Graphics, Vcl.StatusBar, Vcl.Bar, IdeTypes;
{$ENDREGION}

type
  { what the message is: its icon }
  TIdeMessageKind = (imPlain, imWarning, imError);

  TIdeStatusLine = class
  private
    ShellForm: Vcl.WinForms.TWinForm;
    BranchCell, ErrorsCell, WarningsCell, WorkCell, ProgressCell, MessageCell, ProjectCell, ConfigurationCell, PlatformCell: TStatusPanel;
    Popup: TPopupMenu;
    { when the message and a good build's result go: 0 they stay }
    MessageUntil, ResultUntil: UInt64;
    { the last build's result, when there is one to show: its time, or its errors }
    HasResult, ResultOk: Boolean;
    ResultSeconds: Double;
    ResultErrors: Integer;
    { a build going on: the unit compiled, how many of how many }
    Building: Boolean;
    BuildUnit: string;
    BuildDone, BuildTotal: Integer;
    BuildStarted: UInt64;
    { the project file is read every second or so, or when another project is opened }
    ProjectFolder: string;
    ProjectReadAt: UInt64;
    procedure Show(APanel: TStatusPanel; const AText: string; const AIcon: string = ''; const AIconToken: string = '');
    procedure ShowPopup(APanel: TStatusPanel);
    procedure UpdateWork;
    procedure UpdateProject;
    procedure BranchClick(Sender: TObject);
    procedure ProblemsClick(Sender: TObject);
    procedure WorkClick(Sender: TObject);
    procedure ProjectClick(Sender: TObject);
    procedure ConfigurationClick(Sender: TObject);
    procedure PlatformClick(Sender: TObject);
  public
    Bar: TStatusBar;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    { the cells as things are now (the shell's status timer) }
    procedure Update;
    { a notice goes after a while; an error stays until the next message }
    procedure ShowMessage(const AText: string; AKind: TIdeMessageKind = imPlain);
    function MessageText: string;
    procedure BuildStarting;
    procedure BuildProgress(const AUnit: string; ADone, ATotal: Integer);
    procedure BuildFinished(AOk, ACancelled: Boolean);
    { the menus behind the cells }
    function BranchMenu: TPopupMenu;
    function ProjectMenu: TPopupMenu;
    function ConfigurationMenu: TPopupMenu;
    { the systems a project can be built for, its own checked }
    function PlatformMenu: TPopupMenu;
  end;

const
  { the IDE's own cells: the open API's status.set makes others }
  StatusCellNames: array[0..8] of string = ('branch', 'errors', 'warnings', 'work', 'progress', 'message', 'project',
    'configuration', 'platform');

{ how many of each a build reported }
procedure CountDiagnostics(const ADiagnostics: TArray<TDiagnostic>; out AErrors, AWarnings, AHints: Integer);

implementation

{$REGION 'uses'}
uses
  System.Lang, System.IOUtils, Vcl.Themes, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiProjectFile, LumiTarget, IdeShell, IdeProject, IdeStrings;
{$ENDREGION}

const
  { how long a notice and a good build's result are shown }
  NoticeTime = 8000;
  ProjectReadInterval = 1500;

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeStatusLineShell = class helper for TIdeStatusLine
    function Shell: TIdeShell; inline;
  end;

function TIdeStatusLineShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

procedure CountDiagnostics(const ADiagnostics: TArray<TDiagnostic>; out AErrors, AWarnings, AHints: Integer);
begin
  AErrors := 0;
  AWarnings := 0;
  AHints := 0;
  for var Diagnostic in ADiagnostics do
    { the compiler's closing "There were N errors" is not one more }
    if Diagnostic.Message.StartsWith('(10026)') then
      Continue
    else if SameText(Diagnostic.Severity, 'error') or SameText(Diagnostic.Severity, 'fatal') then
      Inc(AErrors)
    else if SameText(Diagnostic.Severity, 'warning') then
      Inc(AWarnings)
    else
      Inc(AHints);
end;

constructor TIdeStatusLine.Create(AShell: Vcl.WinForms.TWinForm);

  function NewCell(const AName: string; AClick: TNotifyEvent = nil): TStatusPanel;
  begin
    Result := Bar.Panels.Add(AName);
    Result.AutoSizeToText := True;
    Result.MinWidth := 0;
    Result.ShowSeparator := False;
    Result.OnClick := AClick;
    Result.Visible := False;
  end;

begin
  inherited Create;
  ShellForm := AShell;
  Bar := TStatusBar.Create(AShell);
  Bar.Name := 'MainStatus';
  Bar.Parent := AShell;
  Bar.Align := alBottom;
  Bar.LeftPadding := 4;
  { nothing to say: nothing }
  Bar.IdleText := ' ';

  BranchCell := NewCell('branch', BranchClick);
  BranchCell.DropDown := True;
  ErrorsCell := NewCell('errors', ProblemsClick);
  WarningsCell := NewCell('warnings', ProblemsClick);
  ProgressCell := NewCell('progress');
  ProgressCell.AutoSizeToText := False;
  ProgressCell.Width := 140;
  ProgressCell.Kind := spkProgress;
  ProgressCell.Progress.Height := 6;
  WorkCell := NewCell('work');
  MessageCell := NewCell('message');
  MessageCell.Kind := spkMessage;
  MessageCell.AutoSizeToText := False;
  MessageCell.AutoWidth := True;
  MessageCell.Visible := True;

  ProjectCell := NewCell('project', ProjectClick);
  ProjectCell.DropDown := True;
  ConfigurationCell := NewCell('configuration', ConfigurationClick);
  ConfigurationCell.DropDown := True;
  PlatformCell := NewCell('platform', PlatformClick);
  PlatformCell.DropDown := True;
  for var Cell in [ProjectCell, ConfigurationCell, PlatformCell] do
    Cell.PanelAlign := spaRight;
end;

destructor TIdeStatusLine.Destroy;
begin
  Popup.Free;
  inherited Destroy;
end;

procedure TIdeStatusLine.Show(APanel: TStatusPanel; const AText: string; const AIcon: string; const AIconToken: string);
begin
  APanel.IconName := AIcon;
  APanel.IconColor := if AIconToken = '' then clNone else Theme(AIconToken);
  APanel.Text := AText;
  APanel.Visible := AText <> '';
end;

procedure TIdeStatusLine.Update;
begin
  Show(BranchCell, if Shell.Git.GitRoot = '' then '' else Shell.Git.GitBranch, 'git-branch');

  { the last build's, of the project that is open }
  var ErrorCount, WarningCount, HintCount: Integer;
  CountDiagnostics(Shell.FDiagnostics, ErrorCount, WarningCount, HintCount);
  var Built := (Shell.FFolder <> '') and
    SameText(Shell.ProjectArea.LastBuildFolder, ExcludeTrailingPathDelimiter(Shell.FFolder));
  Show(ErrorsCell, if Built then IntToStr(ErrorCount) else '', 'msg-error', if ErrorCount > 0 then 'status.danger' else 'text.secondary');
  Show(WarningsCell, if Built then IntToStr(WarningCount) else '', 'msg-warning',
    if WarningCount > 0 then 'status.warning' else 'text.secondary');
  ErrorsCell.Hint := SRes(@SStatusErrors, [ErrorCount]);
  WarningsCell.Hint := SRes(@SStatusWarnings, [WarningCount]);

  if (MessageUntil <> 0) and (GetTickCount64 >= MessageUntil) then
    ShowMessage('');
  UpdateWork;
  UpdateProject;
end;

procedure TIdeStatusLine.UpdateWork;
begin
  if (ResultUntil <> 0) and (GetTickCount64 >= ResultUntil) then
  begin
    ResultUntil := 0;
    HasResult := False;
  end;

  ProgressCell.Visible := Building;
  WorkCell.OnClick := nil;
  if Building then
  begin
    if Assigned(ProgressCell.Progress) then
    begin
      { no unit told yet (or a build that tells none): it moves without a value }
      ProgressCell.Progress.Indeterminate := BuildUnit = '';
      ProgressCell.Progress.Max := if BuildTotal > 0 then BuildTotal else 1;
      ProgressCell.Progress.Position := if BuildDone < BuildTotal then BuildDone else BuildTotal;
    end;
    Show(WorkCell, if BuildUnit = '' then SRes(@SBuildCompiling) else
      SRes(@SBuildCurrent, [BuildUnit]) + Format('   %d / %d', [BuildDone, BuildTotal]));
  end
  else if Shell.Debugging.DebugRunning and Shell.Debugging.DebugPaused then
  begin
    var Place := '';
    if Shell.Debugging.ExecutionFile <> '' then
      Place := Format(' · %s:%d', [ExtractFileName(Shell.Debugging.ExecutionFile), Shell.Debugging.ExecutionLine]);
    Show(WorkCell, SRes(@SStatusDebugPaused) + Place, 'pause', 'status.warning');
    if Place <> '' then
      WorkCell.OnClick := WorkClick;
  end
  else if Shell.Debugging.DebugRunning then
    Show(WorkCell, SRes(@SStatusDebugging), 'bug', 'status.success')
  else if Assigned(Shell.Runner.Running) and Shell.Runner.Running.Running then
    Show(WorkCell, SRes(@SStatusRunning), 'play', 'status.success')
  else if HasResult then
  begin
    Show(WorkCell, if ResultOk then SRes(@SStatusBuildOk, [FormatFloat('0.0', ResultSeconds)]) else
      SRes(@SStatusBuildFailed, [ResultErrors]), if ResultOk then 'check' else 'msg-error', if ResultOk then 'status.success' else 'status.danger');
    if not ResultOk then
      WorkCell.OnClick := ProblemsClick;
  end
  else
    Show(WorkCell, '');
end;

procedure TIdeStatusLine.UpdateProject;
begin
  if (Shell.FFolder = ProjectFolder) and (GetTickCount64 < ProjectReadAt) then
    Exit;
  { another project: the last one's result says nothing about it }
  if Shell.FFolder <> ProjectFolder then
    HasResult := False;
  ProjectFolder := Shell.FFolder;
  ProjectReadAt := GetTickCount64 + ProjectReadInterval;

  Show(ProjectCell, if ProjectFolder = '' then '' else ExtractFileName(ExcludeTrailingPathDelimiter(ProjectFolder)));
  ProjectCell.Hint := ProjectFolder;
  var HasSettings := (ProjectFolder <> '') and FileExists(ProjectFileFor(ProjectFolder));
  var Active := '';
  if HasSettings then
  begin
    Active := Shell.ProjectArea.ActiveConfiguration(ProjectFolder);
    if Active = '' then
      Active := Shell.ProjectArea.ConfigurationNames(ProjectFolder)[0];
  end;
  Show(ConfigurationCell, Active);
  Show(PlatformCell, if HasSettings then TargetCaption(Shell.ProjectArea.ProjectTarget(ProjectFolder)) else '');
end;

procedure TIdeStatusLine.ShowMessage(const AText: string; AKind: TIdeMessageKind);
begin
  MessageCell.Text := AText;
  MessageCell.IconName := if AText = '' then '' else case AKind of
    imWarning: 'msg-warning';
    imError: 'msg-error';
    else '';
  MessageCell.IconColor := case AKind of
    imWarning: Theme('status.warning');
    imError: Theme('status.danger');
    else clNone;
  MessageUntil := if (AText = '') or (AKind = imError) then 0 else GetTickCount64 + NoticeTime;
end;

function TIdeStatusLine.MessageText: string;
begin
  Result := MessageCell.Text;
end;

procedure TIdeStatusLine.BuildStarting;
begin
  Building := True;
  BuildUnit := '';
  BuildDone := 0;
  BuildTotal := 0;
  BuildStarted := GetTickCount64;
  HasResult := False;
  ResultUntil := 0;
  { the log's line of the start: the cells say it }
  ShowMessage('');
  Update;
end;

procedure TIdeStatusLine.BuildProgress(const AUnit: string; ADone, ATotal: Integer);
begin
  BuildUnit := AUnit;
  BuildDone := ADone;
  { the platform's units compiled along are more than the project's own }
  BuildTotal := if ATotal < ADone then ADone else ATotal;
  UpdateWork;
end;

procedure TIdeStatusLine.BuildFinished(AOk, ACancelled: Boolean);
begin
  Building := False;
  ResultOk := AOk;
  HasResult := not ACancelled;
  ResultUntil := 0;
  if AOk then
  begin
    ResultSeconds := (GetTickCount64 - BuildStarted) / 1000;
    ResultUntil := GetTickCount64 + NoticeTime;
  end
  else
  begin
    var WarningCount, HintCount: Integer;
    CountDiagnostics(Shell.FDiagnostics, ResultErrors, WarningCount, HintCount);
  end;
  { the log's line of the result says the same again }
  if not ACancelled then
    ShowMessage('');
  Update;
end;

procedure TIdeStatusLine.ShowPopup(APanel: TStatusPanel);
begin
  var At := Bar.ClientToScreen(Point(APanel.Bounds.Left, 0));
  Popup.Popup(At.X, At.Y);
end;

function TIdeStatusLine.BranchMenu: TPopupMenu;
begin
  Result := TPopupMenu.Create(ShellForm);
  Shell.Git.AddBranches(Result);
end;

function TIdeStatusLine.ProjectMenu: TPopupMenu;
begin
  Result := TPopupMenu.Create(ShellForm);
  for var Folder in Shell.ProjectArea.RecentProjects do
    Result.AddItem(StringReplace(Folder, '&', '&&', [rfReplaceAll]), ClickWith(Folder, procedure(AFolder: string)
      begin
        if DirectoryExists(AFolder) or FileExists(AFolder) then
          Shell.OpenProject(AFolder);
      end)).Checked := SameText(ExcludeTrailingPathDelimiter(Folder), ExcludeTrailingPathDelimiter(Shell.FFolder));
  if Result.Items.Count > 0 then
    Result.AddSeparator;
  Shell.AddCommandItems(Result, ['file.openProject', '-', 'project.options']);
end;

function TIdeStatusLine.ConfigurationMenu: TPopupMenu;
begin
  Result := TPopupMenu.Create(ShellForm);
  var Folder := Shell.FFolder;
  for var Name in Shell.ProjectArea.ConfigurationNames(Folder) do
    Result.AddItem(StringReplace(Name, '&', '&&', [rfReplaceAll]), ClickWith(Name, procedure(AName: string)
      begin
        Shell.ProjectArea.SetActiveConfiguration(Folder, AName);
        Shell.FillProjectTree;
        ProjectReadAt := 0;
        Update;
      end)).Checked := SameText(Name, ConfigurationCell.Text);
end;

function TIdeStatusLine.PlatformMenu: TPopupMenu;
begin
  Result := TPopupMenu.Create(ShellForm);
  var Folder := Shell.FFolder;
  for var Target := Low(TBuildTarget) to High(TBuildTarget) do
    Result.AddItem(TargetCaption(Target), ClickWith(TargetNames[Target], procedure(AName: string)
      begin
        var Chosen: TBuildTarget;
        if not TryTarget(AName, Chosen) then
          Exit;
        Shell.ProjectArea.SetProjectTarget(Folder, Chosen);
        Shell.FillProjectTree;
        ProjectReadAt := 0;
        Update;
      end)).Checked := TargetCaption(Target) = PlatformCell.Text;
end;

procedure TIdeStatusLine.BranchClick(Sender: TObject);
begin
  FreeAndNil(Popup);
  Popup := BranchMenu;
  ShowPopup(BranchCell);
end;

procedure TIdeStatusLine.ProjectClick(Sender: TObject);
begin
  FreeAndNil(Popup);
  Popup := ProjectMenu;
  ShowPopup(ProjectCell);
end;

procedure TIdeStatusLine.ConfigurationClick(Sender: TObject);
begin
  FreeAndNil(Popup);
  Popup := ConfigurationMenu;
  ShowPopup(ConfigurationCell);
end;

procedure TIdeStatusLine.PlatformClick(Sender: TObject);
begin
  FreeAndNil(Popup);
  Popup := PlatformMenu;
  ShowPopup(PlatformCell);
end;

procedure TIdeStatusLine.ProblemsClick(Sender: TObject);
begin
  Shell.ViewPanel('errors');
end;

{ the line the program is stopped at }
procedure TIdeStatusLine.WorkClick(Sender: TObject);
begin
  var Stopped := Shell.Debugging.ExecutionFile;
  if not FileExists(Stopped) then
    Exit;
  var Editor := Shell.OpenFile(Stopped);
  if not Assigned(Editor) then
    Exit;
  Editor.TextPosition := GetPosition(1, Shell.Debugging.ExecutionLine - 1);
  Editor.SetFocus;
end;

end.
