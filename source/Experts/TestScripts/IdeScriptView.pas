unit IdeScriptView;

{ Test scripts written and run in one place: the scripts of the open project with their tests, an editor that knows the
  form's components, and what the last run said, on the lines it is about. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, System.Generics.Collections, Vcl.Controls, Vcl.Forms, Vcl.Panel, Vcl.StatusBar,
  Vcl.ListView, Vcl.TreeView, Vcl.ComboBox, Vcl.Bar, Vcl.Timers, Vcl.DialogFooter, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.Types,
  IdeScriptCode, IdeScriptSite;
{$ENDREGION}

type
  { a script that is open, in its editor }
  TScriptPage = class
  public
    FileName: string;
    Editor: TCodeEditor;
    { the file as it was read or written last }
    DiskTime: TDateTime;
    { the text is not what the last results are of }
    IsChanged: Boolean;
  end;

  { Asks for the form of a new script. }
  TNewScriptDialog = class(TForm)
  strict private
    FForms: TComboBox;
  public
    constructor Create(AOwner: TComponent; const AFormClasses: TArray<string>; const AChosen: string); reintroduce;
    property Forms: TComboBox read FForms;
  end;

  { The window's content (TScriptWindow holds it). }
  TScriptView = class(TPanel)
  strict private
    FSite: TScriptSite;
    FFolder: string;
    FProjects: TArray<TScriptProject>;
    FFormClasses: TArray<string>;
    FParts: TDictionary<string, TArray<TScriptNamed>>;
    FPages: TObjectList<TScriptPage>;
    FPage: TScriptPage;
    { by ResultKey }
    FResults: TDictionary<string, TScriptResult>;
    { the tests that run now, by ResultKey; a whole script by its key with no name }
    FRunning: TArray<string>;
    FBusy, FAsking: Integer;
    FWords: TScriptWords;
    FTree: TTreeView;
    FPartList: TListView;
    FEditors: TPanel;
    FStatus: TStatusBar;
    FChangeTimer, FFollowTimer: TTimer;
    FFilling: Boolean;
    FOnProjectShown: TNotifyEvent;
    procedure MakeTools;
    function Tool(ATools: TToolBar; const AIcon, AHint: string; ATag: Integer; const AAction: TProc): TToolItem;
    procedure ToolUpdate(ASender: TObject);
    function NewEditor: TCodeEditor;
    function PageOf(const AFileName: string): TScriptPage;
    function TextOf(const AFileName: string): string;
    procedure Forget(APage: TScriptPage);
    function ScriptFiles: TArray<string>;
    procedure ReadProjects;
    { the files that are not as they were read: those without changes are read again }
    procedure ReadChangedFiles;
    procedure FillTree;
    procedure FillParts;
    procedure ShowMarks(APage: TScriptPage; AWithNotes: Boolean);
    procedure ShowTitles;
    function PartsOf(const AFormClass: string): TArray<TScriptNamed>;
    function Save(APage: TScriptPage): Boolean;
    function SaveAll: Boolean;
    { Yes saves, No leaves the changes; False: Cancel, or it could not be saved }
    function AskSave: Boolean;
    procedure Run(const AOnly: string; const AKeys: TArray<string>);
    function IsRunning(const AFileName, ATest: string): Boolean;
    procedure Take(const AResults: TScriptResults);
    procedure Follow(ASender: TObject);
    procedure TextSettled(ASender: TObject);
    procedure EditorChanged(ASender: TObject);
    procedure RunMarkClick(ASender: TObject; ALine: Integer; const AScreenPoint: TPoint);
    procedure Complete(const ASender: TObject; var AParams: TCompletionProposalParams);
    procedure NodeSelected(ANode: TTreeNode);
    procedure NodeDblClick(ANode: TTreeNode);
    procedure PartDblClick(ASender: TObject);
    procedure PartKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
  public
    { ASite is freed with the view. }
    constructor Create(AOwner: TComponent; ASite: TScriptSite); reintroduce;
    destructor Destroy; override;
    { Goes to the project that is open now, or reads again what changed in the same one. Changes that are not saved are asked
      about first. It happens a moment later, never inside the caller's event. }
    procedure FollowProject;
    { Shows a script, its cursor at a line (from 1) when one is given. }
    procedure OpenScript(const AFileName: string; ALine: Integer = 0);
    { Asks for a form and makes its script. }
    procedure NewScript;
    procedure SaveScript;
    procedure RunScript;
    { Runs the test the cursor is in; the whole script when it is above the first. }
    procedure RunTest;
    procedure RunAll;
    procedure Stop;
    { Puts the selected component's name at the cursor. }
    procedure InsertPart;
    { Shows results that came without this view's asking; nothing while it runs tests itself. }
    procedure ShowLastResults;
    { True: the key was one of this window's. }
    function HandleKey(AKey: Word; AShift: TShiftState): Boolean;
    procedure Say(const AText: string);
    { Tests run or a question is open: the view must not be freed. }
    function IsBusy: Boolean;
    { True when nothing is left to save; asks the user. }
    function CanClose: Boolean;
    property Folder: string read FFolder;
    { the script that is shown; nil none }
    property Page: TScriptPage read FPage;
    property Tree: TTreeView read FTree;
    property PartList: TListView read FPartList;
    property Status: TStatusBar read FStatus;
    { another project is shown }
    property OnProjectShown: TNotifyEvent read FOnProjectShown write FOnProjectShown;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, System.UITypes, System.IOUtils, System.Lang, Vcl.Dialogs, Vcl.Splitter, Vcl.FieldPanel,
  IdeScriptStrings;
{$ENDREGION}

const
  { ToolUpdate's }
  ToolNeedsScript = 1;
  ToolNeedsIdle = 2;
  ToolStops = 3;
  ToolNeedsProject = 4;
  { between the file and the test in a node's Hint }
  KeyMark = #9;

function ResultKey(const AFileName, ATest: string): string;
begin
  Result := AFileName.ToLower + KeyMark + ATest;
end;

function TitleOf(const AFileName: string): string;
begin
  Result := ExtractFileName(AFileName);
  if Result.ToLower.EndsWith('.test.js') then
    Result := Copy(Result, 1, Length(Result) - Length('.test.js'));
end;

{$REGION 'TNewScriptDialog'}
constructor TNewScriptDialog.Create(AOwner: TComponent; const AFormClasses: TArray<string>; const AChosen: string);
begin
  inherited CreateNew(AOwner);
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  Caption := SRes(@SScriptNew);
  ClientWidth := ScaleValue(420);
  ClientHeight := ScaleValue(140);
  var Footer := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  Footer.BtnOK.Default := True;

  var Fields := TFieldPanel.Create(Self);
  Fields.Parent := Self;
  Fields.Align := alClient;
  var Box := TFieldBox.Create(Self);
  Box.Parent := Fields;
  Box.Caption := SRes(@SScriptForm);
  Box.Size := fsFull;
  FForms := TComboBox.Create(Self);
  FForms.Name := 'FormCombo';
  FForms.Parent := Box;
  for var FormClass in AFormClasses do
    FForms.Items.Add(FormClass);
  FForms.ItemIndex := FForms.Items.IndexOf(AChosen);
  ActiveControl := FForms;
end;
{$ENDREGION}

{$REGION 'TScriptView: its parts'}
constructor TScriptView.Create(AOwner: TComponent; ASite: TScriptSite);
begin
  inherited Create(AOwner);
  FSite := ASite;
  BevelOuter := bvNone;
  Caption := '';
  FParts := TDictionary<string, TArray<TScriptNamed>>.Create;
  FPages := TObjectList<TScriptPage>.Create(True);
  FResults := TDictionary<string, TScriptResult>.Create;
  FWords := TScriptWords.Create;
  FWords.PartsOf := function(const AFormClass: string): TArray<TScriptNamed> begin Result := PartsOf(AFormClass); end;

  FChangeTimer := TTimer.Create(Self);
  FChangeTimer.Enabled := False;
  FChangeTimer.Interval := 300;
  FChangeTimer.OnTimer := TextSettled;
  FFollowTimer := TTimer.Create(Self);
  FFollowTimer.Enabled := False;
  FFollowTimer.Interval := 1;
  FFollowTimer.OnTimer := Follow;

  MakeTools;
  FStatus := TStatusBar.Create(Self);
  FStatus.Name := 'ScriptStatus';
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.SimplePanel := True;

  FTree := TTreeView.Create(Self);
  FTree.Name := 'ScriptTree';
  FTree.Parent := Self;
  FTree.Align := alLeft;
  FTree.Width := ScaleValue(280);
  FTree.ToggleOnNodeClick := False;
  FTree.OnNodeSelected := NodeSelected;
  FTree.OnNodeDblClick := NodeDblClick;
  var LeftSplitter := TSplitter.Create(Self);
  LeftSplitter.Parent := Self;
  LeftSplitter.Left := FTree.Width + 1;
  LeftSplitter.Align := alLeft;

  FPartList := TListView.Create(Self);
  FPartList.Name := 'PartList';
  FPartList.Parent := Self;
  FPartList.Align := alRight;
  FPartList.Width := ScaleValue(260);
  FPartList.Columns.Add.Caption := SRes(@SScriptPart);
  FPartList.Columns[0].Width := ScaleValue(130);
  FPartList.Columns.Add.Caption := SRes(@SScriptPartClass);
  FPartList.Columns[1].Width := ScaleValue(110);
  FPartList.OnDblClick := PartDblClick;
  FPartList.OnKeyDown := PartKeyDown;
  var RightSplitter := TSplitter.Create(Self);
  RightSplitter.Parent := Self;
  RightSplitter.Align := alRight;

  FEditors := TPanel.Create(Self);
  FEditors.Name := 'ScriptEditors';
  FEditors.Parent := Self;
  FEditors.Align := alClient;
  FEditors.BevelOuter := bvNone;
  FEditors.Caption := '';
end;

destructor TScriptView.Destroy;
begin
  { the editors tell of their last changes while they go }
  FPage := nil;
  inherited Destroy;
  FWords.Free;
  FPages.Free;
  FResults.Free;
  FParts.Free;
  FSite.Free;
end;

function TScriptView.Tool(ATools: TToolBar; const AIcon, AHint: string; ATag: Integer; const AAction: TProc): TToolItem;
begin
  Result := ATools.AddButton(AIcon, AAction);
  Result.Hint := AHint;
  Result.Tag := ATag;
  Result.OnUpdate := ToolUpdate;
end;

procedure TScriptView.MakeTools;
begin
  var Tools := TToolBar.Create(Self);
  Tools.Name := 'ScriptTools';
  Tools.Parent := Self;
  Tools.Align := alTop;
  Tool(Tools, 'add', SRes(@SScriptNew) + ' (Ctrl+N)', ToolNeedsProject, procedure begin NewScript; end);
  Tool(Tools, 'file-save', SRes(@SScriptSave) + ' (Ctrl+S)', ToolNeedsScript, procedure begin SaveScript; end);
  Tools.AddSeparator;
  Tool(Tools, 'play', SRes(@SScriptRun) + ' (F9)', ToolNeedsIdle, procedure begin RunScript; end);
  Tool(Tools, 'cursor', SRes(@SScriptRunTest) + ' (Ctrl+Alt+F10)', ToolNeedsIdle, procedure begin RunTest; end);
  Tool(Tools, 'play-all', SRes(@SScriptRunAll), ToolNeedsIdle, procedure begin RunAll; end);
  Tool(Tools, 'stop', SRes(@SScriptStop), ToolStops, procedure begin Stop; end);
  Tools.AddSeparator;
  Tool(Tools, 'refresh', SRes(@SScriptRefresh) + ' (F5)', ToolNeedsProject, procedure begin FollowProject; end);
end;

procedure TScriptView.ToolUpdate(ASender: TObject);
begin
  var Item := TToolItem(ASender);
  case Item.Tag of
    ToolNeedsScript: Item.Enabled := (FPage <> nil) and FPage.Editor.Modified;
    ToolNeedsIdle: Item.Enabled := (FPage <> nil) and (FBusy = 0);
    ToolStops: Item.Enabled := FBusy > 0;
    ToolNeedsProject: Item.Enabled := (FFolder <> '') and (FBusy = 0);
  end;
end;

function TScriptView.NewEditor: TCodeEditor;
begin
  Result := TCodeEditor.Create(Self);
  Result.Parent := FEditors;
  Result.Align := alClient;
  Result.SetLanguage('JavaScript');
  var FontName := FSite.EditorOption('editorFont');
  if FontName <> '' then
    Result.Fonts.Text.Name := FontName;
  Result.Fonts.Text.Size := StrToIntDef(FSite.EditorOption('editorFontSize'), Result.Fonts.Text.Size);
  Result.Tabs.Width := 2;
  Result.Tabs.Options := Result.Tabs.Options + [toTabsToSpaces];
  Result.MatchingPairs.AutoComplete := True;
  Result.CompletionProposal.Trigger.Active := True;
  Result.OnChange := EditorChanged;
  Result.OnRunMarkClick := RunMarkClick;
  Result.OnCompletionProposalExecute := Complete;
end;
{$ENDREGION}

{$REGION 'TScriptView: files'}
procedure TScriptView.Say(const AText: string);
begin
  FStatus.SimpleText := AText;
end;

function TScriptView.IsBusy: Boolean;
begin
  Result := (FBusy > 0) or (FAsking > 0);
end;

function TScriptView.PageOf(const AFileName: string): TScriptPage;
begin
  Result := nil;
  for var Known in FPages do
    if SameText(Known.FileName, AFileName) then
      Exit(Known);
end;

{ as it is in its editor, else on disk }
function TScriptView.TextOf(const AFileName: string): string;
begin
  var Known := PageOf(AFileName);
  if Known <> nil then
    Exit(Known.Editor.Text);
  Result := if FileExists(AFileName) then TFile.ReadAllText(AFileName, TEncoding.UTF8) else '';
end;

procedure TScriptView.Forget(APage: TScriptPage);
begin
  if APage = FPage then
    FPage := nil;
  APage.Editor.OnChange := nil;
  APage.Editor.Free;
  FPages.Remove(APage);
end;

function TScriptView.ScriptFiles: TArray<string>;
begin
  Result := nil;
  for var Project in FProjects do
    Result := Result + Project.Scripts;
end;

procedure TScriptView.ReadProjects;
begin
  FParts.Clear;
  FProjects := nil;
  FFormClasses := nil;
  if FFolder <> '' then
    FProjects := FSite.Projects(FFormClasses);
  FWords.FormClasses := FFormClasses;
end;

procedure TScriptView.ReadChangedFiles;
begin
  for var I := FPages.Count - 1 downto 0 do
  begin
    var Known := FPages[I];
    if Known.Editor.Modified then
      Continue;
    if not FileExists(Known.FileName) then
      Forget(Known)
    else if TFile.GetLastWriteTime(Known.FileName) <> Known.DiskTime then
    begin
      var Place := Known.Editor.TextPosition;
      Known.Editor.LoadFromFile(Known.FileName);
      Known.DiskTime := TFile.GetLastWriteTime(Known.FileName);
      Known.IsChanged := True;
      if Place.Line < Known.Editor.Lines.Count then
        Known.Editor.TextPosition := Place;
    end;
  end;
end;

procedure TScriptView.FollowProject;
begin
  FFollowTimer.Enabled := True;
end;

procedure TScriptView.Follow(ASender: TObject);
begin
  { a run or a question goes on: after it }
  if IsBusy then
    Exit;
  FFollowTimer.Enabled := False;
  var Folder := FSite.ProjectFolder;
  var IsOther := not SameText(Folder, FFolder);
  if IsOther then
  begin
    { kept with Cancel: what is not saved stays in sight, and its project with it }
    if not AskSave then
      Exit;
    while FPages.Count > 0 do
      Forget(FPages.Last);
    FResults.Clear;
    FFolder := Folder;
  end;
  ReadProjects;
  ReadChangedFiles;
  if IsOther then
    Take(FSite.LastResults);
  if FPage = nil then
  begin
    var Files := ScriptFiles;
    if Files <> nil then
      OpenScript(Files[0]);
  end;
  FillTree;
  FillParts;
  if FPage <> nil then
    ShowMarks(FPage, not FPage.IsChanged);
  if FFolder = '' then
    Say(SRes(@SScriptNoProject))
  else if IsOther then
    Say('');
  if IsOther and Assigned(FOnProjectShown) then
    FOnProjectShown(Self);
end;

procedure TScriptView.OpenScript(const AFileName: string; ALine: Integer);
begin
  var Known := PageOf(AFileName);
  if Known = nil then
  begin
    Known := TScriptPage.Create;
    FPages.Add(Known);
    Known.FileName := AFileName;
    Known.Editor := NewEditor;
    try
      Known.Editor.LoadFromFile(AFileName);
    except
      Forget(Known);
      raise;
    end;
    Known.DiskTime := TFile.GetLastWriteTime(AFileName);
    Known.IsChanged := False;
    ShowMarks(Known, True);
  end;
  if Known <> FPage then
  begin
    FPage := Known;
    for var Other in FPages do
      Other.Editor.Visible := Other = Known;
    FillParts;
  end;
  if ALine > 0 then
    Known.Editor.GoToLineAndSetPosition(ALine - 1);
end;

procedure TScriptView.NewScript;
begin
  if (FFolder = '') or IsBusy then
    Exit;
  ReadProjects;
  if FFormClasses = nil then
  begin
    Say(SRes(@SScriptNoForm));
    Exit;
  end;
  { the first form without one }
  var Chosen := '';
  for var FormClass in FFormClasses do
  begin
    var IsTested := False;
    for var FileName in ScriptFiles do
      IsTested := IsTested or SameText(ScriptFormClass(TextOf(FileName)), FormClass);
    if not IsTested then
    begin
      Chosen := FormClass;
      Break;
    end;
  end;
  if Chosen = '' then
    Chosen := FFormClasses[0];

  Inc(FAsking);
  try
    var Dialog := autofree TNewScriptDialog.Create(Self, FFormClasses, Chosen);
    if (Dialog.ShowModal <> mrOk) or (Dialog.Forms.ItemIndex < 0) then
      Exit;
    try
      var FileName := FSite.AddScript(Dialog.Forms.Text);
      ReadProjects;
      OpenScript(FileName);
      FillTree;
      Say('');
      if FPage.Editor.CanFocus then
        FPage.Editor.SetFocus;
    except
      on E: Exception do
        Say(E.Message);
    end;
  finally
    Dec(FAsking);
  end;
end;

function TScriptView.Save(APage: TScriptPage): Boolean;
begin
  if not APage.Editor.Modified then
    Exit(True);
  if FileExists(APage.FileName) and (TFile.GetLastWriteTime(APage.FileName) <> APage.DiskTime) then
  begin
    Inc(FAsking);
    try
      if MessageDlg(SRes(@SScriptOverwrite, [ExtractFileName(APage.FileName)]), mtWarning, [mbYes, mbNo], 0) <> mrYes then
        Exit(False);
    finally
      Dec(FAsking);
    end;
  end;
  try
    APage.Editor.SaveToFile(APage.FileName);
  except
    on E: Exception do
    begin
      { the editor takes itself for saved before the file is written }
      APage.Editor.Modified := True;
      Say(E.Message);
      Exit(False);
    end;
  end;
  APage.DiskTime := TFile.GetLastWriteTime(APage.FileName);
  Result := True;
end;

function TScriptView.SaveAll: Boolean;
begin
  for var Known in FPages do
    if not Save(Known) then
      Exit(False);
  Result := True;
  ShowTitles;
end;

procedure TScriptView.SaveScript;
begin
  if (FPage <> nil) and Save(FPage) then
    ShowTitles;
end;

function TScriptView.AskSave: Boolean;
begin
  var Names := '';
  for var Known in FPages do
    if Known.Editor.Modified then
      Names := Names + (if Names = '' then '' else ', ') + ExtractFileName(Known.FileName);
  if Names = '' then
    Exit(True);
  var Answer := mrCancel;
  Inc(FAsking);
  try
    Answer := MessageDlg(SRes(@SScriptAskSave, [Names]), mtConfirmation, [mbYes, mbNo, mbCancel], 0);
  finally
    Dec(FAsking);
  end;
  Result := (Answer = mrNo) or (Answer = mrYes) and SaveAll;
end;

function TScriptView.CanClose: Boolean;
begin
  Result := not IsBusy and AskSave;
end;
{$ENDREGION}

{$REGION 'TScriptView: what it shows'}
function TScriptView.PartsOf(const AFormClass: string): TArray<TScriptNamed>;
begin
  Result := nil;
  if (AFormClass = '') or FParts.TryGetValue(AFormClass.ToLower, Result) then
    Exit;
  Result := FSite.PartsOf(AFormClass);
  FParts.Add(AFormClass.ToLower, Result);
end;

function IconOf(const AStatus: string; AIsRunning: Boolean): string;
begin
  Result := if AIsRunning then 'clock' else if AStatus = 'pass' then 'check' else if AStatus = 'fail' then 'close'
    else if AStatus = 'error' then 'msg-error' else if AStatus = 'ignored' then 'last' else '';
end;

function TScriptView.IsRunning(const AFileName, ATest: string): Boolean;
begin
  Result := False;
  for var Key in FRunning do
    if (Key = ResultKey(AFileName, '')) or (Key = ResultKey(AFileName, ATest)) then
      Exit(True);
end;

procedure TScriptView.FillTree;
begin
  var Selected := if FTree.SelectedNode <> nil then FTree.SelectedNode.Hint else '';
  if (Selected = '') and (FPage <> nil) then
    Selected := ResultKey(FPage.FileName, '');
  var Top := FTree.ScrollTop;
  var Closed: TArray<string> := nil;
  var KeepClosed: TProc<TTreeNodes>;
  KeepClosed := procedure(ANodes: TTreeNodes)
    begin
      for var I := 0 to ANodes.Count - 1 do
      begin
        var Node := TTreeNode(ANodes[I]);
        if (Node.Children.Count > 0) and not Node.Expanded then
          Closed := Closed + [Node.Hint];
        KeepClosed(Node.Children);
      end;
    end;
  KeepClosed(FTree.RootNodes);
  KeepClosed := nil;

  FFilling := True;
  try
    FTree.Clear;
    var ToSelect: TTreeNode := nil;
    for var Project in FProjects do
    begin
      var Above: TTreeNode := nil;
      if Length(FProjects) > 1 then
      begin
        Above := TTreeNode(FTree.RootNodes.Add);
        Above.Text := ExtractFileName(Project.Folder);
        Above.Hint := Project.Folder;
        Above.Expanded := not (TArray.IndexOf<string>(Closed, Above.Hint) >= 0);
      end;
      for var FileName in Project.Scripts do
      begin
        var Known := PageOf(FileName);
        var Node := if Above = nil then TTreeNode(FTree.RootNodes.Add) else Above.AddChild('');
        Node.Text := TitleOf(FileName) + (if (Known <> nil) and Known.Editor.Modified then ' *' else '');
        Node.Hint := ResultKey(FileName, '');
        Node.Expanded := not (TArray.IndexOf<string>(Closed, Node.Hint) >= 0);
        if Node.Hint = Selected then
          ToSelect := Node;
        for var Place in ScriptTestPlaces(TextOf(FileName)) do
        begin
          var Test := Node.AddChild(Place.Name);
          Test.Hint := ResultKey(FileName, Place.Name);
          var Said := Default(TScriptResult);
          FResults.TryGetValue(Test.Hint, Said);
          Test.IconName := IconOf(Said.Status, IsRunning(FileName, Place.Name));
          if (Said.Status = 'fail') or (Said.Status = 'error') then
            Node.Bold := True;
          if Test.Hint = Selected then
            ToSelect := Test;
        end;
      end;
    end;
    FTree.BuildFlatList;
    if ToSelect <> nil then
      FTree.SelectNode(ToSelect);
    FTree.ScrollTop := Top;
  finally
    FFilling := False;
  end;
end;

procedure TScriptView.ShowTitles;
begin
  for var Project in FProjects do
    for var FileName in Project.Scripts do
    begin
      var Known := PageOf(FileName);
      if Known = nil then
        Continue;
      var Visit: TProc<TTreeNodes>;
      Visit := procedure(ANodes: TTreeNodes)
        begin
          for var I := 0 to ANodes.Count - 1 do
          begin
            var Node := TTreeNode(ANodes[I]);
            if Node.Hint = ResultKey(FileName, '') then
              Node.Text := TitleOf(FileName) + (if Known.Editor.Modified then ' *' else '')
            else if Length(FProjects) > 1 then
              Visit(Node.Children);
          end;
        end;
      Visit(FTree.RootNodes);
      Visit := nil;
    end;
  FTree.Invalidate;
end;

procedure TScriptView.FillParts;
begin
  var Parts := if FPage <> nil then PartsOf(ScriptFormClass(FPage.Editor.Text)) else nil;
  var Selected := FPartList.ItemIndex;
  FPartList.Items.BeginUpdate;
  try
    FPartList.Items.Clear;
    for var Part in Parts do
    begin
      var Item := FPartList.Items.Add;
      Item.Caption := Part.Name;
      Item.SubItems.Add(Part.TypeName);
    end;
    if Selected < FPartList.Items.Count then
      FPartList.ItemIndex := Selected;
  finally
    FPartList.Items.EndUpdate;
  end;
end;

procedure TScriptView.ShowMarks(APage: TScriptPage; AWithNotes: Boolean);
begin
  var Places := ScriptTestPlaces(APage.Editor.Text);
  var Marks: TArray<TEditorRunMark>;
  SetLength(Marks, Length(Places));
  var Notes: TArray<TEditorLineNote> := nil;
  for var I := 0 to High(Places) do
  begin
    var Said := Default(TScriptResult);
    FResults.TryGetValue(ResultKey(APage.FileName, Places[I].Name), Said);
    var HasFailed := (Said.Status = 'fail') or (Said.Status = 'error');
    Marks[I].Line := Places[I].Line - 1;
    Marks[I].Kind := if IsRunning(APage.FileName, Places[I].Name) then rmRunning else if Said.Status = 'pass' then rmPassed
      else if HasFailed then rmFailed else if Said.Status = 'ignored' then rmSkipped else rmNotRun;
    Marks[I].IsOld := (APage.IsChanged or Said.IsOld) and (Marks[I].Kind <> rmRunning);
    Marks[I].Hint := Places[I].Name + (if Said.Message <> '' then sLineBreak + Said.Message else '');
    if HasFailed then
    begin
      var Note := Default(TEditorLineNote);
      Note.Line := (if Said.Line > 0 then Said.Line else Places[I].Line) - 1;
      Note.IsOld := Said.IsOld;
      Note.Text := Said.Message.Replace(#13, '').Replace(#10, ' ');
      Notes := Notes + [Note];
    end;
  end;
  APage.Editor.RunMarks := Marks;
  if AWithNotes then
    APage.Editor.LineNotes := Notes;
end;
{$ENDREGION}

{$REGION 'TScriptView: running'}
procedure TScriptView.Take(const AResults: TScriptResults);
begin
  for var Item in AResults.Results do
    FResults.AddOrSetValue(ResultKey(Item.Script, Item.Name), Item);
end;

procedure TScriptView.Run(const AOnly: string; const AKeys: TArray<string>);
begin
  if IsBusy or (AOnly = '') or not SaveAll then
    Exit;
  Inc(FBusy);
  try
    for var Known in FPages do
      Known.IsChanged := False;
    FRunning := AKeys;
    Say(SRes(@SScriptRunning));
    FillTree;
    for var Known in FPages do
      ShowMarks(Known, False);
    var Answer := Default(TScriptResults);
    var Problem := '';
    try
      Answer := FSite.Run(AOnly);
    except
      on E: Exception do
        Problem := E.Message;
    end;

    { what was asked for and not told of has no result: it was renamed, or the run was stopped }
    var Asked := FRunning;
    FRunning := nil;
    for var Key in FResults.Keys.ToArray do
      for var Ran in Asked do
        if (Key = Ran) or Ran.EndsWith(KeyMark) and Key.StartsWith(Ran) then
          FResults.Remove(Key);
    Take(Answer);
    var Passed := 0;
    var Failed := 0;
    var Spent := 0;
    for var Pair in FResults do
      for var Ran in Asked do
        if (Pair.Key = Ran) or Ran.EndsWith(KeyMark) and Pair.Key.StartsWith(Ran) then
        begin
          Inc(Spent, Pair.Value.Milliseconds);
          if Pair.Value.Status = 'pass' then
            Inc(Passed)
          else if (Pair.Value.Status = 'fail') or (Pair.Value.Status = 'error') then
            Inc(Failed);
          Break;
        end;
    Say(if Problem <> '' then Problem else if Answer.IsBroken then SRes(@SScriptBroken)
      else SRes(@SScriptSummary, [Passed, Failed, Spent]));
    FillTree;
    for var Known in FPages do
      ShowMarks(Known, not Known.IsChanged);
  finally
    FRunning := nil;
    Dec(FBusy);
  end;
end;

procedure TScriptView.RunScript;
begin
  if FPage <> nil then
    Run(ScriptClassOf(FPage.FileName), [ResultKey(FPage.FileName, '')]);
end;

procedure TScriptView.RunTest;
begin
  if FPage = nil then
    Exit;
  var Test := ScriptTestAt(FPage.Editor.Text, FPage.Editor.TextPosition.Line + 1);
  if Test = '' then
    RunScript
  else
    Run(ScriptClassOf(FPage.FileName) + '.' + Test, [ResultKey(FPage.FileName, Test)]);
end;

procedure TScriptView.RunAll;
begin
  var Names := '';
  var Keys: TArray<string> := nil;
  for var FileName in ScriptFiles do
  begin
    Names := Names + (if Names = '' then '' else ',') + ScriptClassOf(FileName);
    Keys := Keys + [ResultKey(FileName, '')];
  end;
  Run(Names, Keys);
end;

procedure TScriptView.Stop;
begin
  if FBusy > 0 then
    FSite.Stop;
end;

procedure TScriptView.ShowLastResults;
begin
  if IsBusy or (FFolder = '') then
    Exit;
  Take(FSite.LastResults);
  FillTree;
  for var Known in FPages do
    ShowMarks(Known, not Known.IsChanged);
end;
{$ENDREGION}

{$REGION 'TScriptView: events'}
procedure TScriptView.EditorChanged(ASender: TObject);
begin
  for var Known in FPages do
    if (Known.Editor = ASender) and not Known.IsChanged then
    begin
      Known.IsChanged := True;
      Known.Editor.AgeRunMarks;
    end;
  FChangeTimer.Enabled := False;
  FChangeTimer.Enabled := True;
end;

{ typing has stopped }
procedure TScriptView.TextSettled(ASender: TObject);
begin
  FChangeTimer.Enabled := False;
  FillTree;
  FillParts;
  if FPage <> nil then
    ShowMarks(FPage, False);
end;

procedure TScriptView.RunMarkClick(ASender: TObject; ALine: Integer; const AScreenPoint: TPoint);
begin
  if FPage = nil then
    Exit;
  var Test := ScriptTestAt(FPage.Editor.Text, ALine + 1);
  if Test <> '' then
    Run(ScriptClassOf(FPage.FileName) + '.' + Test, [ResultKey(FPage.FileName, Test)]);
end;

procedure TScriptView.Complete(const ASender: TObject; var AParams: TCompletionProposalParams);
begin
  var Editor := TCodeEditor(ASender);
  var Place := Editor.TextPosition;
  var Before := '';
  for var I := 0 to Place.Line - 1 do
    Before := Before + Editor.Lines[I] + #10;
  if Place.Line < Editor.Lines.Count then
    Before := Before + Copy(Editor.Lines[Place.Line], 1, Place.Char - 1);
  var Words: TArray<TScriptWord>;
  if FWords.At(Editor.Text, Before, Words) then
  begin
    AParams.Options.ParseItemsFromText := False;
    AParams.Options.AddHighlighterKeywords := False;
    AParams.Options.AddSnippets := False;
    AParams.Items.Clear;
  end;
  AParams.Options.ShowDescription := True;
  for var Each in Words do
  begin
    var Item := Default(TTextEditorCompletionProposalItem);
    Item.SnippetIndex := -1;
    Item.Keyword := Each.Name;
    Item.Description := Each.Detail;
    AParams.Items.Add(Item);
  end;
end;

procedure TScriptView.NodeSelected(ANode: TTreeNode);
begin
  if FFilling or (ANode = nil) or not ANode.Hint.Contains(KeyMark) then
    Exit;
  var Parts := ANode.Hint.Split([KeyMark]);
  for var FileName in ScriptFiles do
    if FileName.ToLower = Parts[0] then
    begin
      var Line := 0;
      if Parts[1] <> '' then
        for var Place in ScriptTestPlaces(TextOf(FileName)) do
          if Place.Name = Parts[1] then
            Line := Place.Line;
      try
        OpenScript(FileName, Line);
      except
        on E: Exception do
          Say(E.Message);
      end;
      Exit;
    end;
end;

procedure TScriptView.NodeDblClick(ANode: TTreeNode);
begin
  NodeSelected(ANode);
  if (FPage <> nil) and FPage.Editor.CanFocus then
    FPage.Editor.SetFocus;
end;

procedure TScriptView.InsertPart;
begin
  if (FPage = nil) or (FPartList.ItemIndex < 0) then
    Exit;
  FPage.Editor.InsertText(FPartList.Items[FPartList.ItemIndex].Caption);
  if FPage.Editor.CanFocus then
    FPage.Editor.SetFocus;
end;

procedure TScriptView.PartDblClick(ASender: TObject);
begin
  InsertPart;
end;

procedure TScriptView.PartKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AKey = VK_RETURN) and (AShift = []) then
  begin
    AKey := 0;
    InsertPart;
  end;
end;

function TScriptView.HandleKey(AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := True;
  var Keys := AShift * [ssShift, ssCtrl, ssAlt];
  if (AKey = Ord('S')) and (Keys = [ssCtrl]) then
    SaveScript
  else if (AKey = Ord('N')) and (Keys = [ssCtrl]) then
    NewScript
  else if (AKey = VK_F9) and (Keys = []) then
    RunScript
  else if (AKey = VK_F10) and (Keys = [ssCtrl, ssAlt]) then
    RunTest
  else if (AKey = VK_F5) and (Keys = []) then
    FollowProject
  else if (AKey = VK_RETURN) and (Keys = []) and FTree.Focused then
    NodeDblClick(FTree.SelectedNode)
  else
    Result := False;
end;
{$ENDREGION}

end.
