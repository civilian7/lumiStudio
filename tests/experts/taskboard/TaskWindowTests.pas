unit TaskWindowTests;

{ The task board and its dialog (source\Experts\TaskBoard) on files of a folder made for the test. }

interface

uses
  System.SysUtils, System.Classes, fpcunit, testregistry, Vcl.Controls, Vcl.Forms, Vcl.Kanban, IdeTaskFiles, IdeTaskEdit, IdeTaskView;

type
  TTaskWindowTests = class(TTestCase)
  strict private
    FFolder: string;
    FForm: TForm;
    FWindow: TTaskBoardView;
    procedure Pump;
    procedure CloseFeatureDialog(ASender: TObject);
    procedure TypeAnswer(ASender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure CardsAreTheFiles;
    procedure AMoveIsWritten;
    procedure OpenChecksKeepATaskFromTheLastColumn;
    procedure AChangeFromOutsideIsShown;
    procedure AMoveOverAnotherProgramsChangeGoesBack;
    procedure AnUnknownStatusHasItsColumn;
    procedure TheBoardFollowsTheProject;
    procedure AProjectOpenedDuringWorkWaits;
    procedure ItsKeys;
    procedure EnterInTheDialogSaves;
    procedure ARefusedTaskKeepsTheDialogOpen;
    procedure ShownAgainItReadsWhatChanged;
    procedure TheDialogWritesWhatItShows;
    procedure AFeatureShowsItsTasks;
    procedure TheFeatureDialogMakesOne;
    procedure AMilestoneWithoutAFileBecomesAFeature;
    procedure TheGoalIsShownAboveTheFeatures;
    procedure MyTurnShowsWhatWaitsForMe;
  end;

implementation

uses
  Winapi.Windows, Winapi.Messages, System.IOUtils, System.UITypes, Vcl.ExtCtrls, Vcl.Base.Forms;

type
  TControlKeys = class(TWinControl);

procedure TTaskWindowTests.Pump;
begin
  for var Round := 1 to 3 do
    Application.ProcessMessages;
end;

procedure TTaskWindowTests.SetUp;
begin
  FFolder := TPath.Combine(TPath.GetTempPath, 'lumi-board-' + TGUID.NewGuid.ToString);
  ForceDirectories(FFolder);
  var Store := autofree TTaskStore.Create(FFolder);
  for var Title in ['one', 'two', 'three'] do
    Store.Save(Store.Add(Title));
  Store.Need('2').Checks[tsCriteria] := [TaskCheck('open')];
  Store.SetDependencies(Store.Need('3'), ['1']);
  for var Task in Store.Tasks do
    Store.Save(Task);
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 1100, 720);
  FWindow := TTaskBoardView.Create(FForm);
  FWindow.Parent := FForm;
  FWindow.Align := alClient;
  FWindow.OpenFolder(FFolder);
  FForm.Show;
  Pump;
end;

procedure TTaskWindowTests.TearDown;
begin
  FForm.Free;
  TDirectory.Delete(FFolder, True);
end;

procedure TTaskWindowTests.CardsAreTheFiles;
begin
  AssertEquals(5, FWindow.Board.Columns.Count);
  AssertEquals(3, FWindow.Board.Columns[1].Cards.Count);
  AssertEquals('TASK-1 one', FWindow.Board.Columns[1].Cards[0].Caption);
  AssertEquals('0/1', FWindow.Board.FindCard('TASK-2').Text);
  AssertTrue(FWindow.Board.FindCard('TASK-3').Text, FWindow.Board.FindCard('TASK-3').Text.Contains('TASK-1'));
  FWindow.Search.Text := 'TWO';
  Pump;
  AssertEquals(1, FWindow.Board.Columns[1].Cards.Count);
  AssertEquals('TASK-2', FWindow.Board.Columns[1].Cards[0].Key);
end;

procedure TTaskWindowTests.AMoveIsWritten;
begin
  var Board := FWindow.Board;
  AssertTrue(Board.MoveCard(Board.FindCard('TASK-1'), Board.Columns[2]));
  AssertTrue(Board.MoveCard(Board.FindCard('TASK-3'), Board.Columns[1], '', 0));
  Pump;
  var Store := autofree TTaskStore.Create(FFolder);
  AssertEquals('In Progress', Store.Need('1').Status);
  AssertEquals('TASK-3', Store.InStatus('To Do')[0].Id);
end;

procedure TTaskWindowTests.OpenChecksKeepATaskFromTheLastColumn;
begin
  var Board := FWindow.Board;
  AssertFalse(Board.MoveCard(Board.FindCard('TASK-2'), Board.Columns[4]));
  AssertTrue(Board.MoveCard(Board.FindCard('TASK-1'), Board.Columns[4]));
  Pump;
  var Store := autofree TTaskStore.Create(FFolder);
  AssertEquals('To Do', Store.Need('2').Status);
  AssertEquals('Done', Store.Need('1').Status);
end;

procedure TTaskWindowTests.AChangeFromOutsideIsShown;
begin
  FWindow.Board.SelectKey('TASK-2');
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Save(Store.Add('four'));
  FWindow.ReloadChanged;
  AssertTrue(FWindow.Board.FindCard('TASK-4') <> nil);
  AssertEquals('TASK-2', FWindow.Board.SelectedCard.Key);
end;

procedure TTaskWindowTests.AMoveOverAnotherProgramsChangeGoesBack;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Need('1').Priority := 'high';
  Store.Save(Store.Need('1'));
  var Board := FWindow.Board;
  Board.MoveCard(Board.FindCard('TASK-1'), Board.Columns[2]);
  Pump;
  AssertEquals('To Do', Board.FindCard('TASK-1').Column.Key);
  var Again := autofree TTaskStore.Create(FFolder);
  AssertEquals('high', Again.Need('1').Priority);
  AssertEquals('To Do', Again.Need('1').Status);
end;

procedure TTaskWindowTests.AnUnknownStatusHasItsColumn;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Need('1').SetStatus('Blocked', False);
  Store.Save(Store.Need('1'));
  FWindow.Reload;
  var Board := FWindow.Board;
  AssertEquals(6, Board.Columns.Count);
  AssertEquals('Blocked', Board.FindCard('TASK-1').Column.Key);
  AssertFalse('no others into it', Board.MoveCard(Board.FindCard('TASK-3'), Board.Columns[5]));
end;

procedure TTaskWindowTests.TheBoardFollowsTheProject;
begin
  var Other := FFolder + '\other';
  ForceDirectories(Other);
  var Current := FFolder;
  FWindow.OnProjectFolder := function: string begin Result := Current; end;
  FWindow.FollowProject;
  AssertEquals(3, FWindow.Store.Tasks.Count);
  Current := Other;
  FWindow.FollowProject;
  AssertEquals(0, FWindow.Store.Tasks.Count);
  Current := '';
  FWindow.FollowProject;
  AssertTrue(FWindow.Store = nil);
end;

procedure TTaskWindowTests.AProjectOpenedDuringWorkWaits;
begin
  var Other := FFolder + '\other';
  ForceDirectories(Other);
  var Current := FFolder;
  var During := -1;
  FWindow.OnProjectFolder := function: string begin Result := Current; end;
  FWindow.OnFinish := procedure(AId: string)
    begin
      AssertTrue(FWindow.IsBusy);
      Current := Other;
      FWindow.FollowProject;
      During := FWindow.Store.Tasks.Count;
    end;
  FWindow.Board.SelectKey('TASK-1');
  FWindow.FinishSelected;
  AssertEquals('the tasks it works with are kept', 3, During);
  AssertFalse(FWindow.IsBusy);
  AssertEquals('then the other project', 0, FWindow.Store.Tasks.Count);
end;

procedure TTaskWindowTests.ItsKeys;

  function Used(AControl: TControl; AKey: Word; AShift: TShiftState): Boolean;
  begin
    var Key := AKey;
    TControlKeys(AControl).KeyDown(Key, AShift);
    Result := Key = 0;
  end;

begin
  var Opened := '';
  FWindow.OnOpenFile := procedure(AFileName: string) begin Opened := ExtractFileName(AFileName); end;
  FWindow.Board.SelectKey('TASK-2');
  AssertTrue(Used(FWindow.Board, 13, [ssCtrl]));
  AssertTrue(Opened, Opened.StartsWith('task-2 '));
  AssertTrue(Used(FWindow.Board, Ord('F'), [ssCtrl]));
  AssertTrue(FWindow.Search.Focused);
  AssertFalse('Open File of the IDE', Used(FWindow.Board, Ord('O'), [ssCtrl]));
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Save(Store.Add('four'));
  AssertTrue('also in the search', Used(FWindow.Search, 116, []));
  AssertTrue(FWindow.Board.FindCard('TASK-4') <> nil);
end;

type
  { what the user does ADelay ms after the dialog of the next NewTask or edit is shown }
  TInDialog = class(TTimer)
  strict private
    FWork: TProc<TTaskEditDialog>;
    FDialog: TTaskEditDialog;
    FDelay: Integer;
    procedure Tick(ASender: TObject);
  public
    constructor CreateFor(AOwner: TComponent; ADelay: Integer; const AWork: TProc<TTaskEditDialog>);
  end;

constructor TInDialog.CreateFor(AOwner: TComponent; ADelay: Integer; const AWork: TProc<TTaskEditDialog>);
begin
  inherited Create(AOwner);
  FDelay := ADelay;
  FWork := AWork;
  Interval := 50;
  OnTimer := Tick;
  Enabled := True;
end;

procedure TInDialog.Tick(ASender: TObject);
begin
  if (FDialog = nil) and not (InnermostModalForm is TTaskEditDialog) then
    Exit;
  Enabled := False;
  if FDialog <> nil then
  begin
    FWork(FDialog);
    Exit;
  end;
  FDialog := TTaskEditDialog(InnermostModalForm);
  Interval := FDelay;
  Enabled := True;
end;

procedure TTaskWindowTests.EnterInTheDialogSaves;
begin
  TInDialog.CreateFor(FForm, 300, procedure(ADialog: TTaskEditDialog)
    begin
      ADialog.TitleEdit.Text := 'typed';
      PostMessage(ADialog.Handle, WM_KEYDOWN, VK_RETURN, 1);
    end);
  FWindow.NewTask;
  AssertTrue(FWindow.Board.FindCard('TASK-4') <> nil);
  AssertEquals('typed', FWindow.Store.Need('4').Title);
end;

procedure TTaskWindowTests.ARefusedTaskKeepsTheDialogOpen;
begin
  var StaysOpen := False;
  TInDialog.CreateFor(FForm, 300, procedure(ADialog: TTaskEditDialog)
    begin
      { done with open checks: refused }
      ADialog.Status.ItemIndex := 4;
      PostMessage(ADialog.Handle, WM_KEYDOWN, VK_RETURN, 1);
    end);
  { the message that says why }
  TInDialog.CreateFor(FForm, 900, procedure(ADialog: TTaskEditDialog)
    begin
      if InnermostModalForm <> ADialog then
        InnermostModalForm.ModalResult := mrOk;
    end);
  TInDialog.CreateFor(FForm, 1500, procedure(ADialog: TTaskEditDialog)
    begin
      StaysOpen := ADialog.Visible;
      ADialog.ModalResult := mrCancel;
    end);
  FWindow.Board.SelectKey('TASK-2');
  FWindow.EditSelected;
  AssertTrue(StaysOpen);
end;

procedure TTaskWindowTests.ShownAgainItReadsWhatChanged;
begin
  FWindow.Visible := False;
  Pump;
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Save(Store.Add('four'));
  AssertTrue(FWindow.Board.FindCard('TASK-4') = nil);
  FWindow.Visible := True;
  Pump;
  AssertTrue(FWindow.Board.FindCard('TASK-4') <> nil);
end;

procedure TTaskWindowTests.TheDialogWritesWhatItShows;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  var Dialog := autofree TTaskEditDialog.Create(nil, Store, Store.Need('2'));
  Dialog.Show;
  Pump;
  var Before := TFile.ReadAllText(Store.Need('2').FileName);
  Dialog.Apply;
  AssertEquals('OK without a change', Before, TFile.ReadAllText(Store.Need('2').FileName));
  Dialog.TitleEdit.Text := 'zwei';
  Dialog.Status.ItemIndex := 4;
  try
    Dialog.Apply;
    Fail('open checks');
  except
    on E: ETaskError do
      AssertTrue(E.Message, E.Message.Contains('TASK-2'));
  end;
  Dialog.Status.ItemIndex := 2;
  Dialog.Apply;
  var Again := autofree TTaskStore.Create(FFolder);
  AssertEquals('zwei', Again.Need('2').Title);
  AssertEquals('In Progress', Again.Need('2').Status);
end;

procedure TTaskWindowTests.AFeatureShowsItsTasks;
begin
  AssertEquals('the whole project, my turn, those without', 3, FWindow.Features.Items.Count);
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Save(Store.AddFeature('Sign in'));
  for var Id in ['1', '2'] do
  begin
    Store.SetFeature(Store.Need(Id), 'm-1');
    Store.Save(Store.Need(Id));
  end;
  FWindow.Reload;
  var List := FWindow.Features;
  AssertEquals(4, List.Items.Count);
  AssertEquals('Sign in', List.Items[2].Caption);
  AssertEquals('0/2', List.Items[2].SubItems[0]);
  AssertTrue('a card says its feature', FWindow.Board.FindCard('TASK-1').Text.Contains('Sign in'));

  { as a click does }
  List.ItemIndex := 2;
  Pump;
  AssertEquals(2, FWindow.Board.Columns[1].Cards.Count);
  AssertTrue(FWindow.Board.FindCard('TASK-3') = nil);
  FWindow.Board.MoveCard(FWindow.Board.FindCard('TASK-1'), FWindow.Board.Columns[4]);
  Pump;
  AssertEquals('1/2', List.Items[2].SubItems[0]);
  AssertEquals('1/3', List.Items[0].SubItems[0]);
  AssertEquals('stays selected', 2, List.ItemIndex);

  { a new task belongs to what is shown }
  TInDialog.CreateFor(FForm, 300, procedure(ADialog: TTaskEditDialog)
    begin
      ADialog.TitleEdit.Text := 'typed';
      PostMessage(ADialog.Handle, WM_KEYDOWN, VK_RETURN, 1);
    end);
  FWindow.NewTask;
  AssertEquals('m-1', FWindow.Store.Need('4').Milestone);

  List.ItemIndex := 3;
  Pump;
  AssertEquals(1, FWindow.Board.Columns[1].Cards.Count);
  AssertEquals('TASK-3', FWindow.Board.Columns[1].Cards[0].Key);
  List.ItemIndex := 0;
  Pump;
  AssertEquals(3, FWindow.Board.Columns[1].Cards.Count);
end;

procedure TTaskWindowTests.TheFeatureDialogMakesOne;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  var Dialog := autofree TFeatureEditDialog.Create(nil, Store, nil);
  Dialog.Show;
  Pump;
  try
    Dialog.Apply;
    Fail('no title');
  except
    on E: ETaskError do
      AssertEquals(0, Store.Features.Count);
  end;
  AssertTrue('room for the description', Dialog.Description.Height > 100);
  Dialog.TitleEdit.Text := 'Sign in';
  Dialog.Description.Text := 'one'#13#10'two';
  Dialog.Apply;
  var Again := autofree TTaskStore.Create(FFolder);
  AssertEquals('one'#10'two', Again.NeedFeature('Sign in').Description);

  { and the task's dialog lets choose it }
  var TaskDialog := autofree TTaskEditDialog.Create(nil, Again, Again.Need('1'));
  TaskDialog.Show;
  Pump;
  AssertEquals(2, TaskDialog.Feature.Items.Count);
  TaskDialog.Feature.ItemIndex := 1;
  TaskDialog.Apply;
  AssertEquals('m-1', Again.Need('1').Milestone);
end;

procedure TTaskWindowTests.AMilestoneWithoutAFileBecomesAFeature;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Need('1').Milestone := 'by hand';
  Store.Save(Store.Need('1'));
  FWindow.Reload;
  FWindow.ShowFeature('by hand');
  var Timer := TTimer.Create(FForm);
  Timer.Interval := 100;
  Timer.OnTimer := CloseFeatureDialog;
  FWindow.EditSelectedFeature;
  Timer.Enabled := False;
  AssertEquals('by hand', FWindow.Store.NeedFeature('m-1').Title);
  AssertEquals('m-1', FWindow.Store.Need('1').Milestone);
  AssertEquals(2, FWindow.Features.ItemIndex);
end;

procedure TTaskWindowTests.CloseFeatureDialog(ASender: TObject);
begin
  if not (InnermostModalForm is TFeatureEditDialog) then
    Exit;
  TTimer(ASender).Enabled := False;
  PostMessage(InnermostModalForm.Handle, WM_KEYDOWN, VK_RETURN, 1);
end;

procedure TTaskWindowTests.TheGoalIsShownAboveTheFeatures;
begin
  AssertFalse('no goal, no room', FWindow.Goal.Visible);
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Goal := '# Shop'#10#10'Orders by phone.'#10#10'More.';
  FWindow.ReloadChanged;
  Pump;
  AssertTrue(FWindow.Goal.Visible);
  AssertEquals('Orders by phone.', FWindow.Goal.Caption);
  AssertTrue('above', FWindow.Goal.Top + FWindow.Goal.Height <= FWindow.Features.Top);
  FWindow.PutGuide;
  AssertTrue(FileExists(FFolder + '\AGENTS.md'));
  var Dialog := autofree TGoalEditDialog.Create(nil, FWindow.Store);
  Dialog.Show;
  Pump;
  AssertEquals('# Shop'#13#10#13#10'Orders by phone.'#13#10#13#10'More.', Dialog.Goal.Text);
end;

{ what the user does in the answer's dialog }
procedure TTaskWindowTests.TypeAnswer(ASender: TObject);
begin
  if not (InnermostModalForm is TAnswerDialog) then
    Exit;
  TTimer(ASender).Enabled := False;
  var Dialog := TAnswerDialog(InnermostModalForm);
  AssertEquals('Which color?'#13#10'I would take blue.', Dialog.Question.Text);
  Dialog.Answer.Text := 'the blue one';
  var Key: Word := VK_RETURN;
  TControlKeys(Dialog.Answer).KeyDown(Key, [ssCtrl]);
end;

procedure TTaskWindowTests.MyTurnShowsWhatWaitsForMe;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Need('1').Ask('Which color?'#10'I would take blue.', '@claude');
  Store.Save(Store.Need('1'));
  var Draft := Store.Add('proposed', 'Draft');
  Draft.Section[tsDescription] := 'why';
  Draft.Checks[tsCriteria] := [TaskCheck('it is so')];
  Store.Save(Draft);
  Store.Save(Store.Add('unwanted', 'Draft'));
  FWindow.Reload;
  AssertEquals('3', FWindow.Features.Items[1].SubItems[0]);
  FWindow.Features.ItemIndex := 1;
  Pump;
  AssertTrue(FWindow.Board.FindCard('TASK-2') = nil);
  AssertTrue(FWindow.Board.FindCard('TASK-1').Text.Contains('Which color?'));

  { approved: it becomes work, and waits no longer }
  FWindow.Board.SelectKey('TASK-4');
  FWindow.ApproveSelected;
  AssertEquals('To Do', FWindow.Store.Need('4').Status);
  AssertTrue(FWindow.Board.FindCard('TASK-4') = nil);
  FWindow.Board.SelectKey('TASK-5');
  FWindow.RejectSelected;
  AssertTrue(FWindow.Store.Find('5') = nil);
  AssertEquals('1', FWindow.Features.Items[1].SubItems[0]);

  var Timer := TTimer.Create(FForm);
  Timer.Interval := 200;
  Timer.OnTimer := TypeAnswer;
  FWindow.Board.SelectKey('TASK-1');
  FWindow.AnswerSelected;
  Timer.Enabled := False;
  AssertEquals('the blue one', FWindow.Store.Need('1').Questions[0].Answers[0].Text);
  AssertEquals('0', FWindow.Features.Items[1].SubItems[0]);
  AssertEquals('stays there', 1, FWindow.Features.ItemIndex);
end;

initialization
  RegisterTest(TTaskWindowTests);

end.
