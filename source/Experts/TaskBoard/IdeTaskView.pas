unit IdeTaskView;

{ The task board: the tasks of the open project as cards in a column for each status. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.Controls, Vcl.Forms, Vcl.Panel, Vcl.StatusBar, Vcl.Edit, Vcl.Kanban, Vcl.AppEvnts,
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
    FStatus: TStatusBar;
    FFilling: Boolean;
    FOnOpenFile: TProc<string>;
    FOnFinish: TProc<string>;
    FOnProjectFolder: TFunc<string>;
    procedure Fill;
    { AWork once the board's own work is over; not at all when the board is gone by then }
    procedure Later(const AWork: TProc);
    { AWork asks the user or takes long: the tasks it holds stay, and another project waits until it is over }
    procedure Hold(const AWork: TProc);
    procedure ReadAgain;
    procedure ApproveSelected;
    procedure RejectSelected;
    procedure ShowCounts;
    function Matches(ATask: TTask): Boolean;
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
    procedure Say(const AText: string);
    { A task is being edited or verified: the board must not be freed. }
    function IsBusy: Boolean;
    property Board: TTaskKanban read FBoard;
    property Search: TEdit read FSearch;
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
  Winapi.Windows, System.StrUtils, System.Lang, Vcl.InputDialog, Vcl.Bar, IdeTaskStrings, IdeTaskEdit;
{$ENDREGION}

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
  Tools.AddSeparator;
  Tools.AddButton('refresh', procedure begin Reload; end).Hint := SRes(@SBoardRefresh) + ' (F5)';

  FStatus := TStatusBar.Create(Self);
  FStatus.Name := 'TaskStatus';
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.SimplePanel := True;

  FBoard := TTaskKanban.Create(Self);
  FBoard.Name := 'TaskBoard';
  FBoard.Parent := Self;
  FBoard.Align := alClient;
  FBoard.ColumnWidth := 280;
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

function TTaskBoardView.Matches(ATask: TTask): Boolean;
begin
  Result := True;
  for var Word in Trim(FSearch.Text).Split([' ']) do
    Result := Result and ((Word = '') or ContainsText(ATask.Text, Word));
end;

procedure TTaskBoardView.Fill;
begin
  var WasFilling := FFilling;
  FFilling := True;
  try
    FBoard.Columns.Clear;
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
        if All > 0 then
          Parts := Parts + [Format('%d/%d', [Done, All])];
        if Task.Priority <> '' then
          Parts := Parts + [Task.Priority];
        if Task.Assignees <> nil then
          Parts := Parts + [string.Join(', ', Task.Assignees)];
        if Task.Labels <> nil then
          Parts := Parts + [string.Join(', ', Task.Labels)];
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
    FStore.CheckMove(SelectedTask, FStore.FinishedStatus, taPerson);
    FStore.Place(SelectedTask, FStore.FinishedStatus, -1);
    Reload;
  except
    on E: ETaskError do
    begin
      Reload;
      Say(ProblemText(E));
    end;
  end;
end;

procedure TTaskBoardView.RejectSelected;
begin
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
