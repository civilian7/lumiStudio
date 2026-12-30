unit IdeModelViewer;

{ The IDE's model viewer. Three places show it:
  - View > Model View: a tab of the editor area under a bar - the active unit's classes or the whole project's, the
    units and what they use, every class's members or the classes alone, the diagram fitted to the window;
  - the Model tab of a unit's or form's own Code / Design / Model tabs: that file's classes, over its editor;
  - View > Flowchart: the routine at the caret as a flowchart with the flow of its data, beside the editor's text
    (a pane on the right of the file's page, its width the user's to move), following the caret. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Math, Vcl.WinForms, Vcl.WinControls, Vcl.PageControl, Vcl.Panel, Vcl.Buttons,
  Vcl.ComboBox, Vcl.Bar, Vcl.Splitter, Vcl.Timers, Insight.Diagram, Insight.UnitGraph, IdeModelView, IdeFlowView;
{$ENDREGION}

type
  { what the diagram covers: the unit in front, the active project (its folder), the project group }
  TModelScope = (msUnit, msProject, msGroup);

  TIdeModelViewer = class
  private
    FFlowCombo: TComboBox;
    { the editor whose text changed and whose pane is to be drawn again when the typing stops }
    FFollowEditor: TObject;
    FFollowTimer: TTimer;
    { the tab that was in front when the Model View tab was opened: closing the tab goes back to it }
    FOriginPage: TPageTabSheet;
    procedure FlowVariableChange(ASender: TObject);
    procedure Navigate(ASender: TObject; const AFileName: string; ALine: Integer);
    procedure SideNavigate(ASender: TObject; ALine: Integer);
    function SideOf(APage: TPageTabSheet): TWinControl;
    procedure UpdateSide(AEditor: TObject; AParse: Boolean);
    procedure FollowTick(ASender: TObject);
    procedure OverlayNavigate(ASender: TObject; const AFileName: string; ALine: Integer);
    function OverlayPanelOf(ASender: TObject): TWinControl;
    function OverlayViewOf(APanel: TWinControl): TModelView;
    procedure RefreshOverlay(APanel: TWinControl);
    procedure EnsureTab;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    Tab: TPageTabSheet;
    View: TModelView;
    { the units and what each uses, else the classes }
    Units: Boolean;
    Scope: TModelScope;
    { a class's members shown at most (-1 all, 0 none) }
    MemberLimit: Integer;
    { the unit the classes are of: the last one in front before this tab }
    UnitFile: string;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { the tab shown (made the first time) and drawn again }
    procedure Show;
    { the tab to go back to when the Model View tab closes (nil when it is gone) }
    function ReturnPage: TPageTabSheet;
    { the model made again from the files and the editors' text }
    procedure Refresh;
    { the flowchart pane of the file in front: shown (the routine at the caret) or hidden }
    procedure ToggleFlow;
    function FlowShowing(APage: TPageTabSheet): Boolean;
    function SideViewOf(APage: TPageTabSheet): TFlowView;
    { the caret moved / the text changed in an editor: its pane follows }
    procedure CaretMoved(AEditor: TObject);
    procedure TextChanged(AEditor: TObject);
    { a tab that is going to the front: when it is a unit or a form it is the one the classes are of }
    procedure RememberUnit(APage: TPageTabSheet);
    { the unit a tab is (a form's: its unit); '' when it is neither }
    function UnitFileOf(APage: TPageTabSheet): string;
    { what is drawn, as the diagram's model }
    function BuildModel: TDiagramModel;
    function BuildModelFor(const AUnitFile: string; AScope: TModelScope; AUnits: Boolean): TDiagramModel;
    { the Model tab of a file's own tabs: its view over the editor }
    function OverlayOf(APage: TPageTabSheet): TWinControl;
    function PageShowing(APage: TPageTabSheet): Boolean;
    function ShowInPage(APage: TPageTabSheet): Boolean;
    procedure HideInPage(APage: TPageTabSheet);
    procedure KeepOnTop(APage: TPageTabSheet);
    function Owns(APage: TPageTabSheet): Boolean;
    procedure Closed;
    { every file's Model tab again, and the model tab }
    procedure RefreshOverlays;
    procedure RefreshAll;
    { this unit / the whole project, for the Model tab in front (or the model tab) }
    procedure SetScope(AScope: TModelScope);
    procedure FitCurrent;
    { the boxes moved by hand in the view in front go back to their places }
    procedure ResetLayoutCurrent;
    { the tab's classes or units; the flowchart's data lines }
    procedure ShowClasses;
    procedure ShowUnits;
    procedure ToggleFlowData;
    { whether the pane in front shows the data lines }
    function FlowData: Boolean;
    { the variable choice of the flowchart in front: a box for the tool bar, made anew each time the bar is filled
      (the bar frees it with its items) }
    procedure AddFlowChoice(ABar: TToolBar);
    procedure ForgetFlowChoice;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, Vcl.Base.Forms, System.Lang, Insight.Outline, Insight.Flow, IdeShell, IdeStrings, IdeMenus, IdeTypes,
  Vcl.TextEditor.CodeEditor;
{$ENDREGION}

const
  OverlayName = 'ModelOverlay';
  SideName = 'FlowSide';
  SideSplitterName = 'FlowSideSplitter';
  SideWidth = 440;
  FollowDelay = 400;

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeModelViewerShell = class helper for TIdeModelViewer
    function Shell: TIdeShell; inline;
  end;

function TIdeModelViewerShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeModelViewer.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  MemberLimit := DiagramMembers;
end;

function TIdeModelViewer.Owns(APage: TPageTabSheet): Boolean;
begin
  Result := (Tab <> nil) and (APage = Tab);
end;

procedure TIdeModelViewer.Closed;
begin
  Tab := nil;
  View := nil;
  FFlowCombo := nil;
end;

procedure TIdeModelViewer.ShowClasses;
begin
  Units := False;
  Refresh;
end;

procedure TIdeModelViewer.ShowUnits;
begin
  Units := True;
  Refresh;
end;

procedure TIdeModelViewer.ToggleFlowData;
begin
  var Drawn := SideViewOf(Shell.Tabs.ActivePage);
  if Assigned(Drawn) then
    Drawn.ShowData := not Drawn.ShowData;
end;

function TIdeModelViewer.FlowData: Boolean;
begin
  var Drawn := SideViewOf(Shell.Tabs.ActivePage);
  Result := Assigned(Drawn) and Drawn.ShowData;
end;

procedure TIdeModelViewer.AddFlowChoice(ABar: TToolBar);
begin
  FFlowCombo := TComboBox.Create(ABar);
  FFlowCombo.Items.Add(SRes(@SFlowNone));
  var Drawn := SideViewOf(Shell.Tabs.ActivePage);
  var Chosen := 0;
  if Assigned(Drawn) and Assigned(Drawn.Chart) then
    for var Name in Drawn.Chart.Variables do
    begin
      FFlowCombo.Items.Add(Name);
      if SameText(Name, Drawn.Variable) then
        Chosen := FFlowCombo.Items.Count - 1;
    end;
  FFlowCombo.ItemIndex := Chosen;
  FFlowCombo.OnChange := FlowVariableChange;
  ABar.AddControlHost(FFlowCombo, 180);
end;

procedure TIdeModelViewer.ForgetFlowChoice;
begin
  FFlowCombo := nil;
end;

procedure TIdeModelViewer.FlowVariableChange(ASender: TObject);
begin
  var Drawn := SideViewOf(Shell.Tabs.ActivePage);
  if Assigned(Drawn) and Assigned(FFlowCombo) then
    Drawn.Variable := if FFlowCombo.ItemIndex <= 0 then '' else FFlowCombo.Items[FFlowCombo.ItemIndex];
end;

procedure TIdeModelViewer.Navigate(ASender: TObject; const AFileName: string; ALine: Integer);
begin
  var Place: TCodePlace;
  Place.FileName := AFileName;
  Place.Line := ALine;
  Place.Column := 1;
  Shell.GoToPlace(Place);
end;

{ a click on a box of a flowchart pane: the page's editor at the statement }
procedure TIdeModelViewer.SideNavigate(ASender: TObject; ALine: Integer);
begin
  var Control := TControl(ASender);
  while Assigned(Control) and (Control.Name <> SideName) do
    Control := Control.Parent;
  if (Control = nil) or not (Control.Parent is TPageTabSheet) then
    Exit;
  Navigate(ASender, UnitFileOf(TPageTabSheet(Control.Parent)), ALine);
  { the pane marks the box clicked at once: it does not wait for the caret's event }
  var Drawn := SideViewOf(TPageTabSheet(Control.Parent));
  if Assigned(Drawn) then
    Drawn.CurrentLine := ALine;
end;

{ a double click on a box of a file's own Model tab: back to its code, at the line }
procedure TIdeModelViewer.OverlayNavigate(ASender: TObject; const AFileName: string; ALine: Integer);
begin
  var Page := TPageTabSheet(OverlayPanelOf(ASender).Parent);
  HideInPage(Page);
  Shell.ArrangeViewTabs;
  Navigate(ASender, AFileName, ALine);
end;

procedure TIdeModelViewer.EnsureTab;
begin
  if Tab <> nil then
    Exit;
  Tab := Shell.Tabs.AddTab(SRes(@SCmdViewModelView).Replace('&', ''));
  View := TModelView.Create(Tab);
  View.Parent := Tab;
  View.Align := alClient;
  View.OnNavigate := Navigate;
end;

function TIdeModelViewer.ReturnPage: TPageTabSheet;
begin
  Result := nil;
  if (FOriginPage <> nil) and (Shell.Tabs.IndexOfTab(FOriginPage) >= 0) then
    Result := FOriginPage;
end;

procedure TIdeModelViewer.Show;
begin
  if not Owns(Shell.Tabs.ActivePage) then
    FOriginPage := Shell.Tabs.ActivePage;
  RememberUnit(Shell.Tabs.ActivePage);
  EnsureTab;
  Shell.Tabs.ActivePage := Tab;
  Shell.FormDesigner.PlaceDesigns;
  Shell.UpdateChrome;
  Refresh;
end;

function TIdeModelViewer.SideOf(APage: TPageTabSheet): TWinControl;
begin
  Result := nil;
  if APage = nil then
    Exit;
  var Found := APage.FindComponent(SideName);
  if Found is TWinControl then
    Result := TWinControl(Found);
end;

function TIdeModelViewer.SideViewOf(APage: TPageTabSheet): TFlowView;
begin
  Result := nil;
  var Panel := SideOf(APage);
  if Panel = nil then
    Exit;
  var Found := Panel.FindComponent('SideFlow');
  if Found is TFlowView then
    Result := TFlowView(Found);
end;

function TIdeModelViewer.FlowShowing(APage: TPageTabSheet): Boolean;
begin
  var Panel := SideOf(APage);
  Result := Assigned(Panel) and Panel.Visible;
end;

procedure TIdeModelViewer.ToggleFlow;
begin
  var Page := Shell.Tabs.ActivePage;
  if (Page = nil) or (UnitFileOf(Page) = '') or (Shell.ActiveEditor = nil) then
  begin
    Shell.Log(SRes(@SFlowNoRoutine));
    Exit;
  end;
  var Panel := SideOf(Page);
  var Splitter := TSplitter(Page.FindComponent(SideSplitterName));
  if Assigned(Panel) and Panel.Visible then
  begin
    Panel.Visible := False;
    Splitter.Visible := False;
    Shell.SyncCodeTools(True);
    Exit;
  end;
  if Panel = nil then
  begin
    Panel := TPanel.Create(Page);
    Panel.Name := SideName;
    Panel.Parent := Page;
    Panel.Align := alRight;
    Panel.Width := SideWidth;
    var Drawn := TFlowView.Create(Panel);
    Drawn.Name := 'SideFlow';
    Drawn.Parent := Panel;
    Drawn.Align := alClient;
    Drawn.OnNavigate := SideNavigate;
    { the width between the text and its flowchart is the user's to move }
    Splitter := TSplitter.Create(Page);
    Splitter.Name := SideSplitterName;
    Splitter.Parent := Page;
    Splitter.Align := alRight;
    Splitter.Left := Panel.Left - 1;
  end
  else
  begin
    Panel.Visible := True;
    Splitter.Visible := True;
  end;
  UpdateSide(Shell.ActiveEditor, True);
  if SideViewOf(Page).Chart = nil then
    Shell.Log(SRes(@SFlowNoRoutine));
  Shell.SyncCodeTools(True);
end;

{ the pane of an editor's page: the routine at the caret drawn (again, when AParse or the caret left the routine
  drawn), its statement marked; a place with no routine (or text that does not read now) leaves the last chart }
procedure TIdeModelViewer.UpdateSide(AEditor: TObject; AParse: Boolean);
begin
  if not (AEditor is TCodeEditor) or not (TCodeEditor(AEditor).Parent is TPageTabSheet) then
    Exit;
  var Editor := TCodeEditor(AEditor);
  var Page := TPageTabSheet(Editor.Parent);
  var Drawn := SideViewOf(Page);
  if (Drawn = nil) or not FlowShowing(Page) then
    Exit;
  var Line := Editor.TextPosition.Line + 1;
  var Current := Drawn.Chart;
  if AParse or (Current = nil) or (Line < Current.Line) or (Line > Current.EndLine) then
  begin
    var Chart := ParseFlowAt(Editor.Text.Replace(#13#10, #10).Split([#10]), Line);
    if Chart.Failed <> '' then
      Chart.Free
    else
    begin
      var SameRoutine := Assigned(Current) and SameText(Current.RoutineName, Chart.RoutineName);
      var Kept := Drawn.Variable;
      var Found := False;
      for var Name in Chart.Variables do
        if SameText(Name, Kept) then
          Found := True;
      if not Found then
        Drawn.Variable := '';
      Drawn.SetChart(Chart, SameRoutine);
      { a routine of its own variables: the bar's box is filled again }
      if not SameRoutine and (Page = Shell.Tabs.ActivePage) then
        Shell.SyncCodeTools(True);
    end;
  end;
  Drawn.CurrentLine := Line;
end;

procedure TIdeModelViewer.CaretMoved(AEditor: TObject);
begin
  { while a change waits to be drawn, the lines are not the chart's yet }
  if Assigned(FFollowTimer) and FFollowTimer.Enabled then
    Exit;
  UpdateSide(AEditor, False);
end;

procedure TIdeModelViewer.TextChanged(AEditor: TObject);
begin
  if not (AEditor is TCodeEditor) or not (TCodeEditor(AEditor).Parent is TPageTabSheet) or
    not FlowShowing(TPageTabSheet(TCodeEditor(AEditor).Parent)) then
    Exit;
  if FFollowTimer = nil then
  begin
    FFollowTimer := TTimer.Create(Shell);
    FFollowTimer.Interval := FollowDelay;
    FFollowTimer.OnTimer := FollowTick;
  end;
  FFollowEditor := AEditor;
  FFollowTimer.Enabled := False;
  FFollowTimer.Enabled := True;
end;

procedure TIdeModelViewer.FollowTick(ASender: TObject);
begin
  FFollowTimer.Enabled := False;
  var Editor := FFollowEditor;
  FFollowEditor := nil;
  { its tab may have closed since }
  for var I := 0 to Shell.Tabs.PageCount - 1 do
    for var J := 0 to Shell.Tabs.Pages[I].ControlCount - 1 do
      if Shell.Tabs.Pages[I].Controls[J] = Editor then
      begin
        UpdateSide(Editor, True);
        Exit;
      end;
end;

function TIdeModelViewer.UnitFileOf(APage: TPageTabSheet): string;
begin
  Result := '';
  if (APage = nil) or Owns(APage) then
    Exit;
  var Path := APage.Hint;
  if Path = '' then
    Exit;
  var Extension := LowerCase(ExtractFileExt(Path));
  if (Extension = '.pas') or (Extension = '.fpr') or (Extension = '.dpr') then
    Result := Path
  else if FileExists(ChangeFileExt(Path, '.pas')) then
    { a form: its unit }
    Result := ChangeFileExt(Path, '.pas');
end;

procedure TIdeModelViewer.RememberUnit(APage: TPageTabSheet);
begin
  var Found := UnitFileOf(APage);
  if Found <> '' then
    UnitFile := Found;
end;

function TIdeModelViewer.BuildModel: TDiagramModel;
begin
  Result := BuildModelFor(UnitFile, Scope, Units);
end;

function TIdeModelViewer.BuildModelFor(const AUnitFile: string; AScope: TModelScope; AUnits: Boolean): TDiagramModel;
begin
  Result := Default(TDiagramModel);
  if Shell.FFolder = '' then
    Exit;
  { the project folders the diagram covers: the group's, else the active project }
  var Folders: TArray<string> := [Shell.FFolder];
  if (AScope = msGroup) and (Length(Shell.ProjectArea.GroupProjects) > 0) then
    Folders := Shell.ProjectArea.GroupProjects;
  { a group of projects, the units view: the projects and what each needs (a package of an app) }
  if AUnits and (AScope = msGroup) and (Length(Folders) > 1) then
  begin
    var Names: TArray<string> := nil;
    for var Folder in Folders do
      Names := Names + [ExtractFileName(ExcludeTrailingPathDelimiter(Folder))];
    var Needs: TArray<TArray<string>> := nil;
    for var Folder in Folders do
    begin
      var Own: TArray<string> := nil;
      for var Needed in Shell.ProjectArea.DependenciesOf(Folder) do
        Own := Own + [ExtractFileName(ExcludeTrailingPathDelimiter(Needed))];
      Needs := Needs + [Own];
    end;
    Exit(UnitGraphModel(Names, Folders, Needs));
  end;
  var Files: TArray<string> := nil;
  for var Folder in Folders do
    Files := Files + Shell.SearchFiles('*.pas;*.fpr;*.dpr', Folder);
  var Outlines: TArray<TOutline> := nil;
  for var FileName in Files do
    Outlines := Outlines + [Shell.CodeInsight.Outlines.Outline(FileName, Shell.UnitText(FileName))];
  if AUnits then
    Exit(ProjectUnitsModel(BuildUnitGraph(Outlines, Files)));
  if (AScope = msUnit) and (AUnitFile <> '') then
    Exit(UnitDiagramModel(Shell.CodeInsight.Outlines.Outline(AUnitFile, Shell.UnitText(AUnitFile)), AUnitFile, Outlines,
      Files, MemberLimit));
  Result := ClassDiagramModel(Outlines, Files, MemberLimit);
end;

procedure TIdeModelViewer.Refresh;
begin
  if Assigned(View) then
  begin
    View.SetModel(BuildModel);
    View.FitToWindow;
  end;
end;

{ ---- a file's own Model tab: a bar (this unit or the whole application, members, fit) over the view ---- }

function TIdeModelViewer.OverlayOf(APage: TPageTabSheet): TWinControl;
begin
  Result := nil;
  if APage = nil then
    Exit;
  var Found := APage.FindComponent(OverlayName);
  if Found is TWinControl then
    Result := TWinControl(Found);
end;

function TIdeModelViewer.OverlayPanelOf(ASender: TObject): TWinControl;
begin
  Result := nil;
  var Control := TControl(ASender);
  while Assigned(Control) do
  begin
    if Control.Name = OverlayName then
      Exit(TWinControl(Control));
    Control := Control.Parent;
  end;
end;

function TIdeModelViewer.OverlayViewOf(APanel: TWinControl): TModelView;
begin
  Result := nil;
  var Found := APanel.FindComponent('OverlayView');
  if Found is TModelView then
    Result := TModelView(Found);
end;

procedure TIdeModelViewer.RefreshOverlay(APanel: TWinControl);
begin
  var View_ := OverlayViewOf(APanel);
  var Page := TPageTabSheet(APanel.Parent);
  if (View_ = nil) or (Page = nil) then
    Exit;
  View_.SetModel(BuildModelFor(UnitFileOf(Page), Scope, False));
  View_.FitToWindow;
end;

{ every file's Model tab again (the scope is the viewer's, one for all) }
procedure TIdeModelViewer.RefreshOverlays;
begin
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
  begin
    var Panel := OverlayOf(Shell.Tabs.Pages[Index]);
    if Assigned(Panel) and Panel.Visible then
      RefreshOverlay(Panel);
  end;
end;

procedure TIdeModelViewer.RefreshAll;
begin
  RefreshOverlays;
  Refresh;
end;

procedure TIdeModelViewer.SetScope(AScope: TModelScope);
begin
  Scope := AScope;
  Units := False;
  RefreshAll;
end;

{ the fit of the Model tab in front of the active file, else the model tab's }
procedure TIdeModelViewer.FitCurrent;
begin
  var Panel := OverlayOf(Shell.Tabs.ActivePage);
  if Assigned(Panel) and Panel.Visible then
  begin
    var Drawn := OverlayViewOf(Panel);
    if Assigned(Drawn) then
      Drawn.FitToWindow;
  end
  else if Assigned(View) then
    View.FitToWindow;
end;

procedure TIdeModelViewer.ResetLayoutCurrent;
begin
  var Panel := OverlayOf(Shell.Tabs.ActivePage);
  if Assigned(Panel) and Panel.Visible then
  begin
    var Drawn := OverlayViewOf(Panel);
    if Assigned(Drawn) then
      Drawn.ResetLayout;
  end
  else if Assigned(View) then
    View.ResetLayout;
end;

function TIdeModelViewer.PageShowing(APage: TPageTabSheet): Boolean;
begin
  var Panel := OverlayOf(APage);
  Result := Assigned(Panel) and Panel.Visible;
end;

function TIdeModelViewer.ShowInPage(APage: TPageTabSheet): Boolean;
begin
  var FileName := UnitFileOf(APage);
  Result := FileName <> '';
  if not Result then
    Exit;
  var Panel := OverlayOf(APage);
  if Panel = nil then
  begin
    Panel := TPanel.Create(APage);
    Panel.Name := OverlayName;
    Panel.Parent := APage;
    Panel.Align := alClient;
    var Drawn := TModelView.Create(Panel);
    Drawn.Name := 'OverlayView';
    Drawn.Parent := Panel;
    Drawn.Align := alClient;
    Drawn.OnNavigate := OverlayNavigate;
  end;
  Panel.Visible := True;
  Panel.BringToFront;
  RefreshOverlay(Panel);
end;

procedure TIdeModelViewer.HideInPage(APage: TPageTabSheet);
begin
  var Panel := OverlayOf(APage);
  if Assigned(Panel) then
    Panel.Visible := False;
end;

procedure TIdeModelViewer.KeepOnTop(APage: TPageTabSheet);
begin
  var Panel := OverlayOf(APage);
  if Assigned(Panel) and Panel.Visible then
    Panel.BringToFront;
end;

end.
