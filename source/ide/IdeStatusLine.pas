unit IdeStatusLine;

{ The main window's status bar, the only one: at the left the git branch, the errors and warnings of the code as it is
  now, what the IDE is doing (building, running, debugging, the build's result) and the message; at the right what is
  in front (the caret and the selection, or the chosen control), what its file has that is not usual (overwriting, the
  encoding, the line ends), the zoom, and the project with its configuration and platform. A cell with nothing to say
  is not there; one that can be clicked has its menu or goes to what it tells. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls,
  Vcl.Graphics, Vcl.StatusBar, Vcl.Bar, Vcl.TextEditor.Types, Vcl.TextEditor.CodeEditor, IdeTypes;
{$ENDREGION}

type
  { what the message is: its icon }
  TIdeMessageKind = (imPlain, imWarning, imError);

  TIdeStatusLine = class
  private
    ShellForm: Vcl.WinForms.TWinForm;
    BranchCell, ErrorsCell, WarningsCell, WorkCell, ProgressCell, MessageCell, PositionCell, InsertCell, EncodingCell, LineEndingCell, ZoomCell,
      ProjectCell: TStatusPanel;
    Popup: TPopupMenu;
    { when the message and a good build's result go: 0 they stay }
    MessageUntil, ResultUntil: UInt64;
    { the last build's result, when there is one to show: its time, or its errors }
    HasResult, ResultOk: Boolean;
    ResultSeconds: Double;
    ResultErrors, ResultWarnings: Integer;
    { a build going on: the unit compiled, how many of how many }
    Building: Boolean;
    BuildUnit: string;
    BuildDone, BuildTotal: Integer;
    BuildStarted: UInt64;
    { the project file is read every second or so, or when another project is opened }
    ProjectFolder: string;
    ProjectReadAt: UInt64;
    { the project cell's parts }
    Configuration, Platform: string;
    { the selection measured last, and its text for the position cell }
    SelectionFrom, SelectionTo: TTextEditorTextPosition;
    SelectionText: string;
    procedure Show(APanel: TStatusPanel; const AText: string; const AIcon: string = ''; const AIconToken: string = '');
    procedure ShowPopup(APanel: TStatusPanel);
    procedure UpdateWork;
    procedure UpdateProject;
    { the cells of what is in front }
    procedure UpdateFront;
    function SelectionOf(AEditor: TCodeEditor): string;
    function IsPartShown(const AName: string): Boolean;
    procedure AddZoom(AMenu: TPopupMenu; APercent: Integer);
    procedure BranchClick(Sender: TObject);
    procedure ProblemsClick(Sender: TObject);
    procedure WorkClick(Sender: TObject);
    procedure ProjectClick(Sender: TObject);
    procedure PositionClick(Sender: TObject);
    procedure InsertClick(Sender: TObject);
    procedure EncodingClick(Sender: TObject);
    procedure LineEndingClick(Sender: TObject);
    procedure ZoomClick(Sender: TObject);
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
    { a cell's text; also of 'configuration' and 'platform', which the project's cell shows }
    function CellText(const AName: string): string;
    { whether the place is on a cell of the editor in front (its menu is the editor's) }
    function IsEditorCellAt(AX, AY: Integer): Boolean;
    { the menus behind the cells }
    function BranchMenu: TPopupMenu;
    { the configurations and the systems a project can be built for, its own checked; the recent projects }
    function ProjectMenu: TPopupMenu;
    function ZoomMenu: TPopupMenu;
  end;

const
  { the IDE's own cells: the open API's status.set makes others }
  StatusCellNames: array[0..13] of string = ('branch', 'errors', 'warnings', 'work', 'progress', 'message', 'position',
    'insert', 'encoding', 'lineEnding', 'zoom', 'project', 'configuration', 'platform');

{ how many of each a build reported }
procedure CountDiagnostics(const ADiagnostics: TArray<TDiagnostic>; out AErrors, AWarnings, AHints: Integer);

implementation

{$REGION 'uses'}
uses
  System.Lang, System.IOUtils, Vcl.Commands, Vcl.Themes, Vcl.TextEditor.Utils, LumiProjectFile, LumiTarget, IdeMenus, IdeShell, IdeProject, IdeStrings;
{$ENDREGION}

const
  { how long a notice and a good build's result are shown }
  NoticeTime = 8000;
  ProjectReadInterval = 1500;
  ZoomSteps: array[0..5] of Integer = (50, 75, 100, 125, 150, 200);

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
  Bar.Height := 24;
  { the window is sized by its edges }
  Bar.SizeGrip := False;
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

  PositionCell := NewCell('position', PositionClick);
  InsertCell := NewCell('insert', InsertClick);
  EncodingCell := NewCell('encoding', EncodingClick);
  LineEndingCell := NewCell('lineEnding', LineEndingClick);
  ZoomCell := NewCell('zoom', ZoomClick);
  ProjectCell := NewCell('project', ProjectClick);
  ProjectCell.DropDown := True;
  for var Cell in [PositionCell, InsertCell, EncodingCell, LineEndingCell, ZoomCell, ProjectCell] do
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

  { the code's as it is now: what the editors mark }
  var ErrorCount := Shell.Diagnostics.InsightErrors;
  var WarningCount := Shell.Diagnostics.InsightWarnings;
  var Counted := (Shell.FFolder <> '') and IsPartShown('errors');
  Show(ErrorsCell, if Counted then IntToStr(ErrorCount) else '', 'msg-error', if ErrorCount > 0 then 'status.danger' else 'text.secondary');
  Show(WarningsCell, if Counted then IntToStr(WarningCount) else '', 'msg-warning',
    if WarningCount > 0 then 'status.warning' else 'text.secondary');
  ErrorsCell.Hint := SRes(@SStatusErrors, [ErrorCount]);
  WarningsCell.Hint := SRes(@SStatusWarnings, [WarningCount]);

  if (MessageUntil <> 0) and (GetTickCount64 >= MessageUntil) then
    ShowMessage('');
  UpdateWork;
  UpdateFront;
  UpdateProject;
end;

{ a part the options leave out (Tools > Options > Status Bar) }
function TIdeStatusLine.IsPartShown(const AName: string): Boolean;
begin
  Result := Pos(',' + AName + ',', ',' + Shell.Options.HiddenStatusParts + ',') = 0;
end;

{ measured again only when it is another one: this runs several times a second }
function TIdeStatusLine.SelectionOf(AEditor: TCodeEditor): string;
begin
  if not AEditor.SelectionAvailable then
    Exit('');
  var From := AEditor.SelectionStartPosition;
  var Till := AEditor.SelectionEndPosition;
  if (SelectionText = '') or (From.Line <> SelectionFrom.Line) or (From.Char <> SelectionFrom.Char) or
    (Till.Line <> SelectionTo.Line) or (Till.Char <> SelectionTo.Char) then
  begin
    SelectionFrom := From;
    SelectionTo := Till;
    var LineCount := Abs(Till.Line - From.Line) + 1;
    SelectionText := if LineCount > 1 then SRes(@SStatusSelectedLines, [LineCount, AEditor.SelectionLength]) else
      SRes(@SStatusSelectedText, [AEditor.SelectionLength]);
  end;
  Result := SelectionText;
end;

procedure TIdeStatusLine.UpdateFront;
begin
  var Where := '';
  var Zoom := 0;
  var Encoding := '';
  var LineEnding := '';
  var Overwriting := False;
  var Design := Shell.FormDesigner.ActiveDesign;
  { a file's model or preview over its text: no caret to tell of }
  var Editor := if Assigned(Design) or not Shell.IsTextInFront then nil else Shell.ActiveEditor;
  if Assigned(Design) then
  begin
    Where := Shell.DesignSelectionStatus;
    Zoom := Round(Design.Surface.Zoom * 100);
  end
  else if Shell.FormDesigner.FormTextShowing then
  begin
    { the form file's text: the unit's editor is under it }
    var Text := Shell.FormDesigner.DesignOnPage(Shell.Tabs.ActivePage).TextEditor;
    Where := Format('%d:%d', [Text.TextPosition.Line + 1, Text.TextPosition.Char]);
  end
  else if Assigned(Editor) then
  begin
    Where := Format('%d:%d', [Editor.TextPosition.Line + 1, Editor.TextPosition.Char]);
    var Selected := SelectionOf(Editor);
    if Selected <> '' then
      Where := Where + ' (' + Selected + ')';
    Zoom := Editor.ZoomPercentage;
    Overwriting := Editor.OvertypeMode = omOverwrite;
    { what nearly every file is goes without saying, unless the options want it said }
    Encoding := EncodingName(Editor.Lines.Encoding);
    if (Encoding = 'UTF-8') and not Shell.Options.ShowFileFormat then
      Encoding := '';
    var Mixed, Any: Boolean;
    var Ending := LineEndingOf(Editor, Mixed, Any);
    LineEnding := LineEndingName(Ending) + (if Mixed then '*' else '');
    if not Mixed and not Shell.Options.ShowFileFormat and
      (LineEnding = (if Shell.Options.NewLineEnding = 'lf' then 'LF' else 'CRLF')) then
      LineEnding := '';
  end;
  Show(PositionCell, if IsPartShown('position') then Where else '');
  PositionCell.OnClick := if Shell.FormDesigner.FormTextShowing then nil else PositionClick;
  Show(InsertCell, if Overwriting then SRes(@SStatusOverwrite) else '');
  Show(EncodingCell, Encoding);
  EncodingCell.Hint := PlainCaption(SRes(@SMenuEncoding));
  Show(LineEndingCell, LineEnding);
  LineEndingCell.Hint := PlainCaption(SRes(@SMenuLineEnding));
  Show(ZoomCell, if (Zoom > 0) and IsPartShown('zoom') then IntToStr(Zoom) + '%' else '');
  ZoomCell.Hint := SRes(@SStatusPartZoom);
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
    var Good := SRes(@SStatusBuildOk, [FormatFloat('0.0', ResultSeconds)]);
    if ResultWarnings > 0 then
      Good := Good + ' · ' + SRes(@SStatusWarnings, [ResultWarnings]);
    Show(WorkCell, if ResultOk then Good else SRes(@SStatusBuildFailed, [ResultErrors]), if ResultOk then 'check' else 'msg-error', if ResultOk then 'status.success' else 'status.danger');
    if not ResultOk or (ResultWarnings > 0) then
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

  var HasSettings := (ProjectFolder <> '') and FileExists(ProjectFileFor(ProjectFolder));
  Configuration := '';
  Platform := '';
  var Parts: TArray<string> := nil;
  if ProjectFolder <> '' then
    Parts := [ExtractFileName(ExcludeTrailingPathDelimiter(ProjectFolder))];
  if HasSettings then
  begin
    Configuration := Shell.ProjectArea.ActiveConfiguration(ProjectFolder);
    if Configuration = '' then
      Configuration := Shell.ProjectArea.ConfigurationNames(ProjectFolder)[0];
    var Target := Shell.ProjectArea.ProjectTarget(ProjectFolder);
    Platform := TargetCaption(Target);
    Parts := Parts + [Configuration, TargetPlatforms[Target]];
  end;
  Show(ProjectCell, string.Join(' · ', Parts));
  ProjectCell.Hint := ProjectFolder;
end;

function TIdeStatusLine.CellText(const AName: string): string;
begin
  if SameText(AName, 'configuration') then
    Exit(Configuration);
  if SameText(AName, 'platform') then
    Exit(Platform);
  var Cell := Bar.Panels.Find(AName);
  Result := if Assigned(Cell) then Cell.Text else '';
end;

function TIdeStatusLine.IsEditorCellAt(AX, AY: Integer): Boolean;
begin
  Result := False;
  for var Cell in [PositionCell, InsertCell, EncodingCell, LineEndingCell, ZoomCell] do
    if Cell.Visible and Cell.Bounds.Contains(Point(AX, AY)) then
      Exit(Assigned(Shell.ActiveEditor) and (Shell.FormDesigner.ActiveDesign = nil));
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
  var HintCount: Integer;
  CountDiagnostics(Shell.FDiagnostics, ResultErrors, ResultWarnings, HintCount);
  if AOk then
  begin
    ResultSeconds := (GetTickCount64 - BuildStarted) / 1000;
    ResultUntil := GetTickCount64 + NoticeTime;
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
  var Folder := Shell.FFolder;
  if Configuration <> '' then
  begin
    for var Name in Shell.ProjectArea.ConfigurationNames(Folder) do
    begin
      var Item := Result.AddItem(StringReplace(Name, '&', '&&', [rfReplaceAll]), ClickWith(Name, procedure(AName: string)
        begin
          Shell.ProjectArea.SetActiveConfiguration(Folder, AName);
          Shell.FillProjectTree;
          ProjectReadAt := 0;
          Update;
        end));
      Item.RadioItem := True;
      Item.Checked := SameText(Name, Configuration);
    end;
    Result.AddSeparator;
    for var Target in Shell.ProjectArea.ProjectTargets(Folder) do
    begin
      var Item := Result.AddItem(TargetCaption(Target), ClickWith(TargetNames[Target], procedure(AName: string)
        begin
          var Chosen: TBuildTarget;
          if not TryTarget(AName, Chosen) then
            Exit;
          Shell.ProjectArea.SetProjectTarget(Folder, Chosen);
          Shell.FillProjectTree;
          ProjectReadAt := 0;
          Update;
        end));
      { a choice of its own beside the configurations': one group would leave one check for both }
      Item.GroupIndex := 2;
      Item.Checked := TargetCaption(Target) = Platform;
    end;
    Result.AddSeparator;
  end;
  if Length(Shell.ProjectArea.RecentProjects) > 0 then
  begin
    var Recent := Result.AddSubmenu(SRes(@SWelcomeRecent));
    for var Project in Shell.ProjectArea.RecentProjects do
      Recent.AddItem(StringReplace(Project, '&', '&&', [rfReplaceAll]), ClickWith(Project, procedure(AFolder: string)
        begin
          if DirectoryExists(AFolder) or FileExists(AFolder) then
            Shell.OpenProject(AFolder);
        end)).Checked := SameText(ExcludeTrailingPathDelimiter(Project), ExcludeTrailingPathDelimiter(Folder));
  end;
  Shell.AddCommandItems(Result, ['file.openProject', '-', 'project.options']);
end;

{ one step of the zoom menu (made here, not in its loop: each its own percentage) }
procedure TIdeStatusLine.AddZoom(AMenu: TPopupMenu; APercent: Integer);
begin
  var Item := AMenu.AddItem(IntToStr(APercent) + '%', procedure(ASender: TObject)
    begin
      var Design := Shell.FormDesigner.ActiveDesign;
      if Assigned(Design) then
      begin
        Design.Surface.Zoom := APercent / 100;
        Shell.FormDesigner.PlaceDesigns;
      end
      else if Assigned(Shell.ActiveEditor) then
        Shell.ActiveEditor.Zoom(APercent);
      Update;
    end);
  Item.RadioItem := True;
  Item.Checked := ZoomCell.Text = IntToStr(APercent) + '%';
end;

function TIdeStatusLine.ZoomMenu: TPopupMenu;
begin
  Result := TPopupMenu.Create(ShellForm);
  for var Percent in ZoomSteps do
    AddZoom(Result, Percent);
  Result.AddSeparator;
  Shell.AddCommandItems(Result, ['view.zoomIn', 'view.zoomOut']);
  if Assigned(Shell.FormDesigner.ActiveDesign) then
    Shell.AddCommandItems(Result, ['view.zoomFit']);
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

{ the code: to a line by its number; a form: the chosen control's properties }
procedure TIdeStatusLine.PositionClick(Sender: TObject);
begin
  if Assigned(Shell.FormDesigner.ActiveDesign) then
    Shell.ViewPanel('inspector')
  else
    ExecuteCommand('search.goToLine');
end;

procedure TIdeStatusLine.InsertClick(Sender: TObject);
begin
  if Assigned(Shell.ActiveEditor) then
    Shell.ActiveEditor.OvertypeMode := omInsert;
  Update;
end;

procedure TIdeStatusLine.EncodingClick(Sender: TObject);
begin
  FreeAndNil(Popup);
  Popup := TPopupMenu.Create(ShellForm);
  Shell.AddCommandItems(Popup, ['editor.encoding.utf8', 'editor.encoding.utf8bom', '-', 'editor.encoding.utf16le',
    'editor.encoding.utf16be', '-', 'editor.encoding.ansi']);
  ShowPopup(EncodingCell);
end;

procedure TIdeStatusLine.LineEndingClick(Sender: TObject);
begin
  FreeAndNil(Popup);
  Popup := TPopupMenu.Create(ShellForm);
  Shell.AddCommandItems(Popup, ['editor.lineEnding.crlf', 'editor.lineEnding.lf']);
  ShowPopup(LineEndingCell);
end;

procedure TIdeStatusLine.ZoomClick(Sender: TObject);
begin
  FreeAndNil(Popup);
  Popup := ZoomMenu;
  ShowPopup(ZoomCell);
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
