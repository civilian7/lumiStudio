unit IdeTaskView;

{ The task board: the tasks of the open project as cards in a column for each status, beside the list of its features with
  how far each is. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.Controls, Vcl.Forms, Vcl.Panel, Vcl.StatusBar, Vcl.Edit, Vcl.Kanban, Vcl.ListView,
  Vcl.Direct2D, Vcl.Graphics, Vcl.Labels, Vcl.AppEvnts,
  IdeTaskFiles;
{$ENDREGION}

type
  { shared with what was put off: the board is there }
  ITaskAlive = interface
    function IsAlive: Boolean;
    procedure Drop;
  end;

  TTaskKanban = class(TKanban)
  public
    { Selects the card with the key, as a click does; nothing when there is none. }
    procedure SelectKey(const AKey: string);
  end;

  { The board itself (TTaskBoardWindow holds it). It reads the files again when it is shown, or the IDE gets active, and they
    changed. }
  TTaskBoardView = class(TPanel)
  strict private
    FAlive: ITaskAlive;
    FBusy: Integer;
    FEvents: TApplicationEvents;
    FStore: TTaskStore;
    FFolder: string;
    FBoard: TTaskKanban;
    FSearch: TEdit;
    FGoal: TLabel;
    FFeatures: TListView;
    { the lines of FFeatures: the whole project first }
    FProgress: TArray<TFeatureProgress>;
    { the TFeatureProgress.Key whose tasks are shown; AllTasks: everyone's; MyTurn: those that wait for a person }
    FFeatureKey: string;
    FStatus: TStatusBar;
    FFilling: Boolean;
    FOnOpenFile: TProc<string>;
    FOnFinish: TProc<string>;
    FOnProjectFolder: TFunc<string>;
    procedure MakeFeatureList;
    procedure Fill;
    { the features as the store has them, the one that was shown selected, else the whole project }
    procedure FillFeatures;
    procedure FeatureSelected(ASender: TObject);
    { the beginning of the goal above the features }
    procedure ShowGoal;
    procedure GoalClick(ASender: TObject);
    procedure DrawProgress(ASender: TObject; AD2D: TD2DCanvas; ARow, AColumn: Integer; const ARect: TRect; const AText: string;
      AAlignment: TAlignment; AColor: TColor; var AHandled: Boolean);
    procedure FeatureKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure FeatureDblClick(ASender: TObject);
    { AWork once the board's own work is over; not at all when the board is gone by then }
    procedure Later(const AWork: TProc);
    { AWork asks the user or takes long: the tasks it holds stay, and another project waits until it is over }
    procedure Hold(const AWork: TProc);
    procedure ReadAgain;
    procedure ArchiveDraft;
    procedure ShowCounts;
    function Matches(ATask: TTask): Boolean;
    { a feature or a milestone text is shown, not one of the lines above them }
    function IsFeatureShown: Boolean;
    function SelectedTask: TTask;
    procedure Edit(ATask: TTask);
    procedure CardMoving(ASender: TObject; const AInfo: TKanbanMoveInfo; var AAllow: Boolean);
    procedure CardMoved(ASender: TObject; const AInfo: TKanbanMoveInfo);
    procedure CardDblClick(ASender: TObject; ACard: TKanbanCard);
    procedure EditRequested(ASender: TObject; ACard: TKanbanCard; var AHandled: Boolean);
    procedure AddRequested(ASender: TObject; AColumn: TKanbanColumn; const ALane: string; var AHandled: Boolean);
    procedure SearchChanged(ASender: TObject);
    procedure Activated(ASender: TObject);
    procedure BoardKey(ASender: TObject; var AKey: Word; AShift: TShiftState);
  protected
    procedure ShowingChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Shows the tasks of the project in AFolder; '' shows none. }
    procedure OpenFolder(const AFolder: string);
    { Reads the files again and keeps the selected card. }
    procedure Reload;
    { Reads them again only when they are not as they were. }
    procedure ReloadChanged;
    { Goes to the project that is open now; the same one is read again when its files changed. While a task is edited
      (IsBusy) it waits for the end of that. }
    procedure FollowProject;
    procedure NewTask(const AStatus: string = '');
    procedure EditSelected;
    { Verifies the project and finishes the selected task (OnFinish). }
    procedure FinishSelected;
    procedure EditProjectGoal;
    { Puts the working order into the project's AGENTS.md (PutAgentGuide). }
    procedure PutGuide;
    procedure NewFeature;
    { Edits the selected feature; a milestone that only tasks name becomes one. On the line of the whole project: the goal. }
    procedure EditSelectedFeature;
    { Puts the selected feature away to archive\; refused while it has unfinished tasks. }
    procedure ArchiveSelectedFeature;
    { Shows only the tasks of the feature with this key (TTaskStore.Progress); '' those without one. }
    procedure ShowFeature(const AKey: string);
    procedure ShowAllFeatures;
    { Shows only the tasks that wait for a person (TTaskStore.WaitsForAPerson), of every feature. }
    procedure ShowMyTurn;
    { Asks the user for an answer to each open question of the selected task, until one is left without. }
    procedure AnswerSelected;
    { A draft becomes work, a reviewed task is finished. }
    procedure ApproveSelected;
    { A draft is archived; a reviewed task goes back to work with a reason, which the user is asked for. }
    procedure RejectSelected;
    procedure Say(const AText: string);
    { A task is being edited or verified: the board must not be freed. }
    function IsBusy: Boolean;
    property Board: TTaskKanban read FBoard;
    property Search: TEdit read FSearch;
    { The whole project, what waits for a person, then the lines of TTaskStore.Progress. The second column says 'done/all', for
      what waits only how many. }
    property Features: TListView read FFeatures;
    { Hidden while the project has no goal. }
    property Goal: TLabel read FGoal;
    property Store: TTaskStore read FStore;
    { opens a file in the IDE's editor }
    property OnOpenFile: TProc<string> read FOnOpenFile write FOnOpenFile;
    { verifies the project and finishes the task with the id }
    property OnFinish: TProc<string> read FOnFinish write FOnFinish;
    { the folder of the project that is open now, '' none }
    property OnProjectFolder: TFunc<string> read FOnProjectFolder write FOnProjectFolder;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, System.Types, System.StrUtils, System.Math, System.Lang, Vcl.Themes, Vcl.InputDialog, Vcl.Bar, Vcl.Splitter, IdeTaskStrings, IdeTaskEdit, IdeTaskGuide;
{$ENDREGION}

const
  { no milestone text: one cannot begin with a tab }
  AllTasks = #9;
  MyTurn = #9'turn';

type
  TTaskAlive = class(TInterfacedObject, ITaskAlive)
  strict private
    FIsDropped: Boolean;
  public
    function IsAlive: Boolean;
    procedure Drop;
  end;

function TTaskAlive.IsAlive: Boolean;
begin
  Result := not FIsDropped;
end;

procedure TTaskAlive.Drop;
begin
  FIsDropped := True;
end;

procedure TTaskKanban.SelectKey(const AKey: string);
begin
  var Card := if AKey <> '' then FindCard(AKey) else nil;
  if Card <> nil then
    SetSelectedCard(Card);
end;

constructor TTaskBoardView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAlive := TTaskAlive.Create;
  BevelOuter := bvNone;
  Caption := '';
  FEvents := TApplicationEvents.Create(Self);
  FEvents.OnActivate := Activated;

  var Top := TPanel.Create(Self);
  Top.Parent := Self;
  Top.Align := alTop;
  Top.BevelOuter := bvNone;
  Top.Caption := '';
  Top.Height := ScaleValue(36);

  FSearch := TEdit.Create(Self);
  FSearch.Name := 'TaskSearch';
  FSearch.Parent := Top;
  FSearch.Align := alRight;
  FSearch.AlignWithMargins := True;
  FSearch.Width := ScaleValue(240);
  FSearch.TextHint := SRes(@SBoardSearch);
  FSearch.OnChange := SearchChanged;
  FSearch.OnKeyDown := BoardKey;

  var Tools := TToolBar.Create(Self);
  Tools.Name := 'TaskTools';
  Tools.Parent := Top;
  Tools.Align := alClient;
  Tools.AddButton('add', procedure begin NewTask; end).Hint := SRes(@SBoardNew) + ' (Ctrl+N)';
  Tools.AddButton('pen', procedure begin EditSelected; end).Hint := SRes(@SBoardEdit) + ' (Enter)';
  Tools.AddButton('file-open', procedure
    begin
      if (SelectedTask <> nil) and Assigned(FOnOpenFile) then
        FOnOpenFile(SelectedTask.FileName);
    end).Hint := SRes(@SBoardOpenFile) + ' (Ctrl+Enter)';
  Tools.AddSeparator;
  Tools.AddButton('check-outline', procedure begin FinishSelected; end).Hint := SRes(@SBoardFinish);
  Tools.AddButton('check', procedure begin ApproveSelected; end).Hint := SRes(@SBoardApprove);
  Tools.AddButton('undo', procedure begin RejectSelected; end).Hint := SRes(@SBoardReject);
  Tools.AddButton('help', procedure begin AnswerSelected; end).Hint := SRes(@SBoardAnswer);
  Tools.AddSeparator;
  Tools.AddButton('bot', procedure begin PutGuide; end).Hint := SRes(@SBoardGuide);
  Tools.AddButton('refresh', procedure begin Reload; end).Hint := SRes(@SBoardRefresh) + ' (F5)';

  FStatus := TStatusBar.Create(Self);
  FStatus.Name := 'TaskStatus';
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.SimplePanel := True;

  MakeFeatureList;

  FBoard := TTaskKanban.Create(Self);
  FBoard.Name := 'TaskBoard';
  FBoard.Parent := Self;
  FBoard.Align := alClient;
  FBoard.ColumnWidth := 220;
  FBoard.CardHeight := 72;
  FBoard.AllowCardDelete := False;
  FBoard.CardButtons := [kcbEdit];
  FBoard.OnCardMoving := CardMoving;
  FBoard.OnCardMoved := CardMoved;
  FBoard.OnCardDblClick := CardDblClick;
  FBoard.OnEditRequest := EditRequested;
  FBoard.OnAddRequest := AddRequested;
  FBoard.OnKeyDown := BoardKey;
end;

procedure TTaskBoardView.MakeFeatureList;
begin
  FFeatureKey := AllTasks;
  var Side := TPanel.Create(Self);
  Side.Parent := Self;
  Side.Align := alLeft;
  Side.BevelOuter := bvNone;
  Side.Caption := '';
  Side.Width := ScaleValue(270);

  var Tools := TToolBar.Create(Self);
  Tools.Name := 'FeatureTools';
  Tools.Parent := Side;
  Tools.Align := alTop;
  Tools.AddButton('add', procedure begin NewFeature; end).Hint := SRes(@SBoardFeatureNew) + ' (Ins)';
  Tools.AddButton('pen', procedure begin EditSelectedFeature; end).Hint := SRes(@SBoardFeatureEdit) + ' (Enter)';
  Tools.AddButton('trash', procedure begin ArchiveSelectedFeature; end).Hint := SRes(@SBoardFeatureArchive) + ' (Del)';

  Tools.AddSeparator;
  Tools.AddButton('star', procedure begin EditProjectGoal; end).Hint := SRes(@SBoardGoal);

  FGoal := TLabel.Create(Self);
  FGoal.Name := 'GoalLabel';
  FGoal.Parent := Side;
  FGoal.Top := Tools.Height + 1;
  FGoal.Align := alTop;
  FGoal.AlignWithMargins := True;
  FGoal.WordWrap := True;
  FGoal.Cursor := crHandPoint;
  FGoal.OnClick := GoalClick;

  FFeatures := TListView.Create(Self);
  FFeatures.Name := 'FeatureList';
  FFeatures.Parent := Side;
  FFeatures.Align := alClient;
  FFeatures.HeaderSort := False;
  FFeatures.Columns.Add.Caption := SRes(@SBoardFeature);
  FFeatures.Columns[0].Width := ScaleValue(150);
  FFeatures.Columns.Add.Caption := SRes(@SBoardProgress);
  FFeatures.Columns[1].Width := ScaleValue(112);
  FFeatures.OnDrawCell := DrawProgress;
  FFeatures.OnSelect := FeatureSelected;
  FFeatures.OnDblClick := FeatureDblClick;
  FFeatures.OnKeyDown := FeatureKeyDown;

  var Splitter := TSplitter.Create(Self);
  Splitter.Parent := Self;
  Splitter.Left := Side.Width + 1;
  Splitter.Align := alLeft;
end;

destructor TTaskBoardView.Destroy;
begin
  if FAlive <> nil then
    FAlive.Drop;
  { the cards hold tasks of the store }
  if FBoard <> nil then
    FBoard.Columns.Clear;
  FStore.Free;
  inherited Destroy;
end;

procedure TTaskBoardView.Say(const AText: string);
begin
  FStatus.SimpleText := AText;
end;

procedure TTaskBoardView.OpenFolder(const AFolder: string);
begin
  FFilling := True;
  try
    FBoard.Columns.Clear;
  finally
    FFilling := False;
  end;
  FreeAndNil(FStore);
  FFolder := AFolder;
  FFeatureKey := AllTasks;
  if AFolder <> '' then
    FStore := TTaskStore.Create(AFolder);
  Fill;
end;

procedure TTaskBoardView.Reload;
begin
  if FStore = nil then
    Exit;
  FFilling := True;
  try
    { before the tasks they hold are freed }
    var Selected := if FBoard.SelectedCard <> nil then FBoard.SelectedCard.Key else '';
    FBoard.Columns.Clear;
    FStore.Load;
    Fill;
    FBoard.SelectKey(Selected);
  finally
    FFilling := False;
  end;
end;

{ a card was moved whose file had been changed: the files as they are, and why the card went back }
procedure TTaskBoardView.ReadAgain;
begin
  Reload;
  Say(SRes(@SBoardFilesChanged));
end;

procedure TTaskBoardView.ReloadChanged;
begin
  if (FStore <> nil) and FStore.IsStale then
    Reload;
end;

function TTaskBoardView.IsFeatureShown: Boolean;
begin
  Result := not FFeatureKey.StartsWith(#9);
end;

function TTaskBoardView.Matches(ATask: TTask): Boolean;
begin
  if FFeatureKey = MyTurn then
    Result := FStore.WaitsForAPerson(ATask)
  else
    Result := (FFeatureKey = AllTasks) or SameText(FStore.FeatureKey(ATask), FFeatureKey);
  for var Word in Trim(FSearch.Text).Split([' ']) do
    Result := Result and ((Word = '') or ContainsText(ATask.Text, Word));
end;

procedure TTaskBoardView.Fill;
begin
  var WasFilling := FFilling;
  FFilling := True;
  try
    FBoard.Columns.Clear;
    FillFeatures;
    ShowGoal;
    if FStore = nil then
    begin
      Say(SRes(@SBoardNoProject));
      Exit;
    end;

    { a status only a file has gets a column too: its tasks must not vanish }
    var Statuses := Copy(FStore.Statuses);
    for var Task in FStore.Tasks do
      if not MatchText(Task.Status, Statuses) then
        Statuses := Statuses + [Task.Status];

    for var Status in Statuses do
    begin
      var Column := FBoard.Columns.Add(Status, Status);
      for var Task in FStore.InStatus(Status) do
      begin
        if not Matches(Task) then
          Continue;
        var Done, All: Integer;
        Task.CountChecks(Done, All);
        var Parts: TArray<string> := nil;
        for var Question in Task.Questions do
          if Question.IsOpen then
            Parts := Parts + [SRes(@SBoardQuestion, [Question.Asked.Text.Split([#10])[0]])];
        if All > 0 then
          Parts := Parts + [Format('%d/%d', [Done, All])];
        if Task.Priority <> '' then
          Parts := Parts + [Task.Priority];
        if Task.Assignees <> nil then
          Parts := Parts + [string.Join(', ', Task.Assignees)];
        if Task.Labels <> nil then
          Parts := Parts + [string.Join(', ', Task.Labels)];
        if not IsFeatureShown and (Task.Milestone <> '') then
        begin
          var Feature := FStore.FindFeature(Task.Milestone);
          Parts := Parts + [if Feature <> nil then Feature.Title else Task.Milestone];
        end;
        var Open := if SameText(Status, FStore.FinishedStatus) then nil else FStore.OpenDependencies(Task);
        if Open <> nil then
          Parts := Parts + [SRes(@SBoardWaits, [string.Join(', ', Open)])];
        var Card := Column.Cards.Add(Task.Id + ' ' + Task.Title, string.Join(' · ', Parts));
        Card.Key := Task.Id;
        Card.Data := Task;
      end;
    end;
    ShowCounts;
  finally
    FFilling := WasFilling;
  end;
end;

procedure TTaskBoardView.FillFeatures;
begin
  FFeatures.Items.BeginUpdate;
  try
    FFeatures.Items.Clear;
    FProgress := nil;
    if FStore = nil then
      Exit;
    var Whole := Default(TFeatureProgress);
    Whole.Key := AllTasks;
    Whole.Title := SRes(@SBoardAllTasks);
    var Parts := FStore.Progress;
    for var Part in Parts do
    begin
      Inc(Whole.Done, Part.Done);
      Inc(Whole.All, Part.All);
    end;
    var Mine := Default(TFeatureProgress);
    Mine.Key := MyTurn;
    Mine.Title := SRes(@SBoardMyTurn);
    for var Task in FStore.Tasks do
      if FStore.WaitsForAPerson(Task) then
        Inc(Mine.All);
    FProgress := [Whole, Mine] + Parts;
    var Selected := 0;
    for var I := 0 to High(FProgress) do
    begin
      var Item := FFeatures.Items.Add;
      Item.Caption := if FProgress[I].Key = '' then SRes(@SBoardNoFeature) else FProgress[I].Title;
      Item.SubItems.Add(if FProgress[I].Key = MyTurn then FProgress[I].All.ToString
        else Format('%d/%d', [FProgress[I].Done, FProgress[I].All]));
      if SameText(FProgress[I].Key, FFeatureKey) then
        Selected := I;
    end;
    FFeatureKey := FProgress[Selected].Key;
    FFeatures.ItemIndex := Selected;
  finally
    FFeatures.Items.EndUpdate;
  end;
end;

procedure TTaskBoardView.FeatureSelected(ASender: TObject);
begin
  var At := FFeatures.ItemIndex;
  if FFilling or (At < 0) or (At > High(FProgress)) or (FProgress[At].Key = FFeatureKey) then
    Exit;
  FFeatureKey := FProgress[At].Key;
  { not from inside the list's own event: Fill makes its lines again }
  Later(Fill);
end;

procedure TTaskBoardView.ShowFeature(const AKey: string);
begin
  FFeatureKey := AKey;
  Fill;
end;

procedure TTaskBoardView.ShowMyTurn;
begin
  ShowFeature(MyTurn);
end;

procedure TTaskBoardView.ShowAllFeatures;
begin
  ShowFeature(AllTasks);
end;

{ a bar, and the numbers beside it }
procedure TTaskBoardView.DrawProgress(ASender: TObject; AD2D: TD2DCanvas; ARow, AColumn: Integer; const ARect: TRect;
  const AText: string; AAlignment: TAlignment; AColor: TColor; var AHandled: Boolean);
begin
  if (AColumn <> 1) or (ARow < 0) or (ARow > High(FProgress)) then
    Exit;
  AHandled := True;
  if FProgress[ARow].Key = MyTurn then
  begin
    AD2D.DrawTextRect(ARect, AText, taRightJustify, AColor);
    Exit;
  end;
  var Bar := ARect;
  Bar.Right := ARect.Right - ScaleValue(44);
  Bar.Top := (ARect.Top + ARect.Bottom) div 2 - ScaleValue(3);
  Bar.Bottom := Bar.Top + ScaleValue(6);
  AD2D.FillRoundRect(Bar, ScaleValue(3), AColor, 0.18);
  if FProgress[ARow].Done > 0 then
  begin
    Bar.Right := Bar.Left + Max(ScaleValue(6), MulDiv(Bar.Width, FProgress[ARow].Done, FProgress[ARow].All));
    AD2D.FillRoundRect(Bar, ScaleValue(3), ThemeColors.Accent);
  end;
  AD2D.DrawTextRect(Rect(ARect.Right - ScaleValue(42), ARect.Top, ARect.Right, ARect.Bottom), AText, taRightJustify, AColor);
end;

procedure TTaskBoardView.ShowGoal;
const
  MostShown = 140;
begin
  var Text := '';
  if FStore <> nil then
    for var Line in FStore.Goal.Split([#10]) do
      if (Trim(Line) <> '') and not Line.StartsWith('#') then
      begin
        Text := Trim(Line);
        Break;
      end;
  if Length(Text) > MostShown then
    Text := TrimRight(Copy(Text, 1, MostShown)) + '…';
  FGoal.Caption := Text;
  FGoal.Visible := Text <> '';
end;

procedure TTaskBoardView.GoalClick(ASender: TObject);
begin
  Later(EditProjectGoal);
end;

procedure TTaskBoardView.EditProjectGoal;
begin
  if FStore = nil then
    Exit;
  ReloadChanged;
  Hold(procedure
    begin
      EditGoal(FStore);
      Reload;
    end);
end;

procedure TTaskBoardView.PutGuide;
begin
  if FStore = nil then
    Exit;
  try
    Say(if PutAgentGuide(FStore) then SRes(@SBoardGuidePut) else SRes(@SBoardGuideThere));
  except
    on E: Exception do
      Say(E.Message);
  end;
end;

procedure TTaskBoardView.NewFeature;
begin
  if FStore = nil then
    Exit;
  ReloadChanged;
  Hold(procedure
    begin
      var Id := EditFeature(FStore, nil);
      if Id <> '' then
        FFeatureKey := Id;
      Reload;
    end);
end;

procedure TTaskBoardView.EditSelectedFeature;
begin
  if FFeatureKey = AllTasks then
  begin
    EditProjectGoal;
    Exit;
  end;
  if (FStore = nil) or (FFeatureKey = '') or not IsFeatureShown then
    Exit;
  ReloadChanged;
  var Key := FFeatureKey;
  Hold(procedure
    begin
      var Feature := FStore.FindFeature(Key);
      try
        var Id := EditFeature(FStore, Feature, Key);
        if Id <> '' then
          FFeatureKey := Id;
        if (Feature = nil) and (Id <> '') then
          for var Task in FStore.Tasks do
            if SameText(Trim(Task.Milestone), Key) then
            begin
              Task.Milestone := Id;
              FStore.Save(Task);
            end;
        Reload;
      except
        on E: ETaskError do
        begin
          Reload;
          Say(ProblemText(E));
        end;
      end;
    end);
end;

procedure TTaskBoardView.ArchiveSelectedFeature;
begin
  if FStore = nil then
    Exit;
  ReloadChanged;
  var Feature := if not IsFeatureShown then nil else FStore.FindFeature(FFeatureKey);
  if Feature = nil then
    Exit;
  try
    FStore.ArchiveFeature(Feature);
    FFeatureKey := AllTasks;
    Reload;
  except
    on E: ETaskError do
      Say(ProblemText(E));
  end;
end;

procedure TTaskBoardView.FeatureDblClick(ASender: TObject);
begin
  Later(EditSelectedFeature);
end;

procedure TTaskBoardView.FeatureKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if AShift = [] then
    case AKey of
      VK_INSERT: Later(NewFeature);
      VK_RETURN: Later(EditSelectedFeature);
      VK_DELETE: Later(ArchiveSelectedFeature);
    else
      BoardKey(ASender, AKey, AShift);
      Exit;
    end
  else
  begin
    BoardKey(ASender, AKey, AShift);
    Exit;
  end;
  AKey := 0;
end;

procedure TTaskBoardView.ShowCounts;
begin
  if FStore.Problems.Count > 0 then
    Say(SRes(@SBoardProblems, [FStore.Problems.Count, FStore.Problems[0]]))
  else
    Say(SRes(@SBoardCount, [FStore.Tasks.Count, FStore.Folder]));
end;

function TTaskBoardView.SelectedTask: TTask;
begin
  Result := if FBoard.SelectedCard <> nil then TTask(FBoard.SelectedCard.Data) else nil;
end;

procedure TTaskBoardView.Edit(ATask: TTask);
begin
  { what the user edits is the file as it is now }
  var Id := ATask.Id;
  ReloadChanged;
  Hold(procedure
    begin
      var Task := FStore.Find(Id);
      if Task <> nil then
        EditTask(FStore, Task);
      { also after Cancel: an OK that was refused has changed the task here, not its file }
      Reload;
    end);
end;

procedure TTaskBoardView.EditSelected;
begin
  if SelectedTask <> nil then
    Edit(SelectedTask);
end;

procedure TTaskBoardView.NewTask(const AStatus: string);
begin
  if FStore = nil then
    Exit;
  ReloadChanged;
  Hold(procedure
    begin
      var Task := FStore.Add(SRes(@SBoardNew), AStatus);
      var Id := Task.Id;
      if IsFeatureShown then
        Task.Milestone := FFeatureKey;
      if not EditTask(FStore, Task) then
        FStore.Forget(Task);
      Reload;
      FBoard.SelectKey(Id);
    end);
end;

procedure TTaskBoardView.CardMoving(ASender: TObject; const AInfo: TKanbanMoveInfo; var AAllow: Boolean);
begin
  { a column made from a file's own status cannot take others }
  AAllow := MatchText(AInfo.ToColumn.Key, FStore.Statuses);
  if not AAllow or (AInfo.ToColumn = AInfo.FromColumn) then
    Exit;
  var Task := TTask(AInfo.Card.Data);
  { back from the review: with a reason, asked when the drag is over }
  if (Task.Status = FStore.ReviewStatus) and (AInfo.ToColumn.Key = FStore.WorkStatus) then
  begin
    AAllow := False;
    FBoard.SelectKey(Task.Id);
    Later(RejectSelected);
    Exit;
  end;
  try
    FStore.CheckMove(Task, AInfo.ToColumn.Key, taPerson);
  except
    on E: ETaskError do
    begin
      AAllow := False;
      Say(ProblemText(E));
    end;
  end;
end;

procedure TTaskBoardView.ApproveSelected;
begin
  if SelectedTask = nil then
    Exit;
  try
    { a draft becomes work }
    var Target := if SelectedTask.Status = FStore.DraftStatus then FStore.DefaultStatus else FStore.FinishedStatus;
    FStore.CheckMove(SelectedTask, Target, taPerson);
    FStore.Place(SelectedTask, Target, -1);
    Reload;
  except
    on E: ETaskError do
    begin
      Reload;
      Say(ProblemText(E));
    end;
  end;
end;

procedure TTaskBoardView.AnswerSelected;
begin
  if (SelectedTask = nil) or not SelectedTask.HasOpenQuestion then
    Exit;
  ReloadChanged;
  if SelectedTask = nil then
    Exit;
  var Id := SelectedTask.Id;
  var Open: TArray<TTaskQuestion> := nil;
  for var Question in SelectedTask.Questions do
    if Question.IsOpen then
      Open := Open + [Question];
  Hold(procedure
    begin
      for var Question in Open do
      begin
        var Answer := AskAnswer(Id + ' Q' + Question.Number.ToString, Question.Asked.Text);
        if Answer = '' then
          Break;
        try
          { the files may have changed while it was asked }
          FStore.Load;
          FStore.Need(Id).Answer(Question.Number, Answer, '');
          FStore.Save(FStore.Need(Id));
        except
          on E: ETaskError do
          begin
            Reload;
            Say(ProblemText(E));
            Exit;
          end;
        end;
      end;
      Reload;
    end);
end;

{ a draft nobody wants: out of the way, in archive\ }
procedure TTaskBoardView.ArchiveDraft;
begin
  var Id := SelectedTask.Id;
  try
    FStore.Archive(SelectedTask);
    Reload;
    Say(SRes(@SBoardArchived, [Id]));
  except
    on E: ETaskError do
      Say(ProblemText(E));
  end;
end;

procedure TTaskBoardView.RejectSelected;
begin
  if (SelectedTask <> nil) and (SelectedTask.Status <> '') and (SelectedTask.Status = FStore.DraftStatus) then
  begin
    ArchiveDraft;
    Exit;
  end;
  if (SelectedTask = nil) or (SelectedTask.Status <> FStore.ReviewStatus) then
    Exit;
  var Id := SelectedTask.Id;
  Hold(procedure
    begin
      var Reason := '';
      if not InputQuery(SRes(@SBoardReject), SRes(@SBoardReason), Reason) or (Trim(Reason) = '') then
        Exit;
      try
        { the files may have changed while it was asked }
        Reload;
        FStore.Reject(FStore.Need(Id), Reason);
        Reload;
      except
        on E: ETaskError do
        begin
          Reload;
          Say(ProblemText(E));
        end;
      end;
    end);
end;

procedure TTaskBoardView.CardMoved(ASender: TObject; const AInfo: TKanbanMoveInfo);
begin
  if FFilling then
    Exit;
  var Task := TTask(AInfo.Card.Data);
  { its place among all tasks: behind the card above it, which a search may have left far down }
  var At := 0;
  if AInfo.Card.Index > 0 then
  begin
    var Above := TTask(AInfo.ToColumn.Cards[AInfo.Card.Index - 1].Data);
    for var Other in FStore.InStatus(AInfo.ToColumn.Key) do
    begin
      if Other = Task then
        Continue;
      Inc(At);
      if Other = Above then
        Break;
    end;
  end;
  try
    FStore.Place(Task, AInfo.ToColumn.Key, At);
    FFilling := True;
    try
      FillFeatures;
    finally
      FFilling := False;
    end;
    ShowCounts;
  except
    { not from inside the board's own move }
    on E: ETaskError do
      Later(ReadAgain);
  end;
end;

procedure TTaskBoardView.CardDblClick(ASender: TObject; ACard: TKanbanCard);
begin
  if ACard <> nil then
    Edit(TTask(ACard.Data));
end;

procedure TTaskBoardView.EditRequested(ASender: TObject; ACard: TKanbanCard; var AHandled: Boolean);
begin
  AHandled := True;
  Edit(TTask(ACard.Data));
end;

procedure TTaskBoardView.AddRequested(ASender: TObject; AColumn: TKanbanColumn; const ALane: string; var AHandled: Boolean);
begin
  AHandled := True;
  if FStore <> nil then
    NewTask(if MatchText(AColumn.Key, FStore.Statuses) then AColumn.Key else '');
end;

procedure TTaskBoardView.SearchChanged(ASender: TObject);
begin
  Fill;
end;

procedure TTaskBoardView.FinishSelected;
begin
  if (SelectedTask = nil) or not Assigned(FOnFinish) then
    Exit;
  var Id := SelectedTask.Id;
  Hold(procedure begin FOnFinish(Id); end);
end;

function TTaskBoardView.IsBusy: Boolean;
begin
  Result := FBusy > 0;
end;

procedure TTaskBoardView.Hold(const AWork: TProc);
begin
  if IsBusy then
    Exit;
  Inc(FBusy);
  try
    AWork();
  finally
    Dec(FBusy);
    FollowProject;
  end;
end;

procedure TTaskBoardView.Later(const AWork: TProc);
begin
  var Alive := FAlive;
  TThread.ForceQueue(nil, procedure
    begin
      if Alive.IsAlive then
        AWork();
    end);
end;

procedure TTaskBoardView.Activated(ASender: TObject);
begin
  if Showing and not IsBusy then
    ReloadChanged;
end;

procedure TTaskBoardView.ShowingChanged;
begin
  inherited ShowingChanged;
  if Showing and not IsBusy then
    ReloadChanged;
end;

procedure TTaskBoardView.FollowProject;
begin
  if IsBusy then
    Exit;
  if Assigned(FOnProjectFolder) and not SameText(FOnProjectFolder(), FFolder) then
    OpenFolder(FOnProjectFolder())
  else
    ReloadChanged;
end;

procedure TTaskBoardView.BoardKey(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AKey = VK_F5) and (AShift = []) then
    Reload
  else if (AKey = Ord('N')) and (AShift = [ssCtrl]) then
    NewTask
  else if (AKey = Ord('F')) and (AShift = [ssCtrl]) then
    FSearch.SetFocus
  else if (AKey = VK_RETURN) and (AShift = [ssCtrl]) and (SelectedTask <> nil) and Assigned(FOnOpenFile) then
    FOnOpenFile(SelectedTask.FileName)
  else if (AKey = VK_RETURN) and (AShift = []) and (ASender = FBoard) then
    EditSelected
  else
    Exit;
  AKey := 0;
end;

end.
