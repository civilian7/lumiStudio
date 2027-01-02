unit IdeTaskEdit;

{ The dialogs that edit one task and one feature of the task board. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.Controls, Vcl.Forms, Vcl.Edit, Vcl.Memo, Vcl.ComboBox, Vcl.ListView, Vcl.PageControl,
  Vcl.FieldPanel, Vcl.DialogFooter, IdeTaskFiles;
{$ENDREGION}

type
  { One check list: the list under its tool bar. Space checks, F2 edits, Insert adds, Delete removes. }
  TTaskCheckList = class(TComponent)
  strict private
    FList: TListView;
    procedure ListKey(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure AddCheck;
    procedure EditCheck;
    procedure DeleteCheck;
  public
    constructor Create(AOwner: TComponent; AParent: TWinControl; const AName: string); reintroduce;
    procedure Show(const AChecks: TArray<TTaskCheck>);
    { The list as it stands, lines without a text left out. A text still being typed is taken. }
    function Checks: TArray<TTaskCheck>;
    property List: TListView read FList;
  end;

  { Shows a task of a store and writes it when OK is pressed. A task another program changed meanwhile is not overwritten:
    the dialog says so and stays. }
  TTaskEditDialog = class(TForm)
  strict private
    FStore: TTaskStore;
    FTask: TTask;
    FTitle, FAssignees, FLabels, FDependencies: TEdit;
    FStatus, FPriority, FFeature: TComboBox;
    { what each line of FFeature stands for (TTaskStore.FeatureKey) }
    FFeatureKeys: TArray<string>;
    FPages: TPageControl;
    FTexts: array[TTaskSection] of TMemo;
    FChecks: array[TTaskSection] of TTaskCheckList;
    procedure AddPage(ASection: TTaskSection; const ACaption: string);
    { to read only: the board's answer button writes an answer }
    procedure AddQuestions;
    procedure FooterClick(AButton: TDialogButton);
  public
    constructor Create(AOwner: TComponent; AStore: TTaskStore; ATask: TTask); reintroduce;
    { Writes what the dialog shows into the task and its file. Raises ETaskError when that is not possible. }
    procedure Apply;
    property TitleEdit: TEdit read FTitle;
    property Status: TComboBox read FStatus;
    property Feature: TComboBox read FFeature;
    property Pages: TPageControl read FPages;
  end;

  { Shows the project's goal and writes it when OK is pressed. }
  TGoalEditDialog = class(TForm)
  strict private
    FStore: TTaskStore;
    FGoal: TMemo;
    procedure FooterClick(AButton: TDialogButton);
  public
    constructor Create(AOwner: TComponent; AStore: TTaskStore); reintroduce;
    property Goal: TMemo read FGoal;
  end;

  { Shows a whole question above the answer to type. Ctrl+Enter is OK: Enter makes a line. }
  TAnswerDialog = class(TForm)
  strict private
    FQuestion, FAnswer: TMemo;
    procedure AnswerKey(ASender: TObject; var AKey: Word; AShift: TShiftState);
  public
    constructor Create(AOwner: TComponent; const ACaption, AQuestion: string); reintroduce;
    property Question: TMemo read FQuestion;
    property Answer: TMemo read FAnswer;
  end;

  { Shows a feature of a store and writes it when OK is pressed; a refused one keeps the dialog open. }
  TFeatureEditDialog = class(TForm)
  strict private
    FStore: TTaskStore;
    FFeature: TFeature;
    FTitle: TEdit;
    FDescription: TMemo;
    procedure FooterClick(AButton: TDialogButton);
  public
    constructor Create(AOwner: TComponent; AStore: TTaskStore; AFeature: TFeature); reintroduce;
    { Writes what the dialog shows; nil at Create made a new feature. Raises ETaskError when that is not possible. }
    procedure Apply;
    property TitleEdit: TEdit read FTitle;
    property Description: TMemo read FDescription;
    { the one it shows, or has made }
    property Feature: TFeature read FFeature;
  end;

{ Lets the user edit ATask (one of AStore's). True: written. }
function EditTask(AStore: TTaskStore; ATask: TTask): Boolean;
{ Asks the user for an answer; '' after Cancel, or when nothing was typed. }
function AskAnswer(const ACaption, AQuestion: string): string;
{ Lets the user edit the project's goal. True: written. }
function EditGoal(AStore: TTaskStore): Boolean;
{ Lets the user edit AFeature (one of AStore's) or, when it is nil, make one; the dialog suggests ATitle for it. The id of the written
  one, '' after Cancel. }
function EditFeature(AStore: TTaskStore; AFeature: TFeature; const ATitle: string = ''): string;
{ Why a change was refused, in the user's language. }
function ProblemText(AError: ETaskError): string;
{ The parts of 'a, b' without the blanks. }
function SplitNames(const AText: string): TArray<string>;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, System.StrUtils, System.Lang, Vcl.Dialogs, Vcl.Bar, IdeTaskStrings;
{$ENDREGION}

const
  TextSections = [tsDescription, tsPlan, tsNotes, tsSummary];
  Priorities: TArray<string> = ['', 'high', 'medium', 'low'];

function SplitNames(const AText: string): TArray<string>;
begin
  Result := nil;
  for var Part in AText.Split([',']) do
    if Trim(Part) <> '' then
      Result := Result + [Trim(Part)];
end;

function ProblemText(AError: ETaskError): string;
begin
  case AError.Problem of
    tpNeedsTitle: Result := SRes(@SProblemNeedsTitle);
    tpNeedsSpec: Result := SRes(@SProblemNeedsSpec, [AError.Id]);
    tpWaits: Result := SRes(@SProblemWaits, [AError.Id, AError.Detail]);
    tpOpenChecks: Result := SRes(@SProblemOpenChecks, [AError.Id, AError.Detail]);
    tpChangedOutside: Result := SRes(@SProblemChangedOutside, [AError.Id]);
    tpUnknownTask: Result := SRes(@SProblemUnknownTask, [AError.Detail]);
    tpCircle: Result := SRes(@SProblemCircle, [AError.Id, AError.Detail]);
    tpUnknownFeature: Result := SRes(@SProblemUnknownFeature, [AError.Detail]);
    tpFeatureThere: Result := SRes(@SProblemFeatureThere, [AError.Detail]);
    tpNeededByOthers: Result := SRes(@SProblemNeededByOthers, [AError.Id, AError.Detail]);
    tpFeatureInUse: Result := SRes(@SProblemFeatureInUse, [AError.Id, AError.Detail]);
  else
    Result := AError.Message;
  end;
end;

function EditTask(AStore: TTaskStore; ATask: TTask): Boolean;
begin
  var Dialog := autofree TTaskEditDialog.Create(nil, AStore, ATask);
  Result := Dialog.ShowModal = mrOk;
end;

function AskAnswer(const ACaption, AQuestion: string): string;
begin
  var Dialog := autofree TAnswerDialog.Create(nil, ACaption, AQuestion);
  Result := if Dialog.ShowModal = mrOk then Trim(Dialog.Answer.Text) else '';
end;

function EditGoal(AStore: TTaskStore): Boolean;
begin
  var Dialog := autofree TGoalEditDialog.Create(nil, AStore);
  Result := Dialog.ShowModal = mrOk;
end;

function EditFeature(AStore: TTaskStore; AFeature: TFeature; const ATitle: string): string;
begin
  var Dialog := autofree TFeatureEditDialog.Create(nil, AStore, AFeature);
  if AFeature = nil then
    Dialog.TitleEdit.Text := ATitle;
  Result := if Dialog.ShowModal = mrOk then Dialog.Feature.Id else '';
end;

{$REGION 'TTaskCheckList'}
constructor TTaskCheckList.Create(AOwner: TComponent; AParent: TWinControl; const AName: string);
begin
  inherited Create(AOwner);
  var Tools := TToolBar.Create(AOwner);
  Tools.Name := AName + 'Tools';
  Tools.Parent := AParent;
  Tools.Align := alTop;
  Tools.AddButton('add', procedure begin AddCheck; end).Hint := SRes(@STaskCheckAdd) + ' (Ins)';
  Tools.AddButton('pen', procedure begin EditCheck; end).Hint := SRes(@STaskCheckEdit) + ' (F2)';
  Tools.AddButton('trash', procedure begin DeleteCheck; end).Hint := SRes(@STaskCheckDelete) + ' (Del)';

  FList := TListView.Create(AOwner);
  FList.Name := AName;
  FList.Parent := AParent;
  FList.Align := alClient;
  FList.ShowCheckBoxes := True;
  FList.HeaderSort := False;
  FList.AllowItemEdit := True;
  FList.Columns.Add.Caption := SRes(@STaskCriteria);
  FList.Columns[0].Width := FList.ScaleValue(640);
  FList.OnKeyDown := ListKey;
end;

procedure TTaskCheckList.Show(const AChecks: TArray<TTaskCheck>);
begin
  FList.Items.Clear;
  for var Check in AChecks do
  begin
    var Item := FList.Items.Add;
    Item.Caption := Check.Text.Replace(#10, ' ');
    Item.Checked := Check.Done;
    { the number, and the text as the file has it: one that was not edited keeps its lines }
    Item.SubItems.Add(Check.Number.ToString);
    Item.SubItems.Add(Check.Text);
  end;
end;

function TTaskCheckList.Checks: TArray<TTaskCheck>;
begin
  FList.EndItemEdit(True);
  Result := nil;
  for var I := 0 to FList.Items.Count - 1 do
  begin
    var Item := FList.Items[I];
    if Trim(Item.Caption) = '' then
      Continue;
    var Text := if Item.SubItems[1].Replace(#10, ' ') = Item.Caption then Item.SubItems[1] else Trim(Item.Caption);
    Result := Result + [TaskCheck(Text, Item.Checked, StrToInt(Item.SubItems[0]))];
  end;
end;

procedure TTaskCheckList.AddCheck;
begin
  FList.EndItemEdit(True);
  var Item := FList.Items.Add;
  Item.SubItems.Add('0');
  Item.SubItems.Add('');
  FList.ItemIndex := FList.Items.Count - 1;
  FList.BeginItemEdit(FList.ItemIndex);
end;

procedure TTaskCheckList.EditCheck;
begin
  if FList.ItemIndex >= 0 then
    FList.BeginItemEdit(FList.ItemIndex);
end;

procedure TTaskCheckList.DeleteCheck;
begin
  var At := FList.ItemIndex;
  if At < 0 then
    Exit;
  FList.EndItemEdit(False);
  FList.Items.Delete(At);
  if FList.Items.Count > 0 then
    FList.ItemIndex := if At < FList.Items.Count then At else At - 1;
end;

procedure TTaskCheckList.ListKey(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AShift <> []) or FList.IsEditing then
    Exit;
  case AKey of
    VK_INSERT: AddCheck;
    VK_DELETE: DeleteCheck;
  else
    Exit;
  end;
  AKey := 0;
end;
{$ENDREGION}

{$REGION 'TTaskEditDialog'}
constructor TTaskEditDialog.Create(AOwner: TComponent; AStore: TTaskStore; ATask: TTask);

  function NewBox(APanel: TFieldPanel; const ACaption: string; ASize: TFieldSize = fsHalf): TFieldBox;
  begin
    Result := TFieldBox.Create(Self);
    Result.Parent := APanel;
    Result.Caption := ACaption;
    Result.Size := ASize;
  end;

  function NewEdit(ABox: TFieldBox; const AName, AText: string): TEdit;
  begin
    Result := TEdit.Create(Self);
    Result.Name := AName;
    Result.Parent := ABox;
    Result.Text := AText;
  end;

  function NewCombo(ABox: TFieldBox; const AName: string; const AItems: TArray<string>; const AValue: string): TComboBox;
  begin
    Result := TComboBox.Create(Self);
    Result.Name := AName;
    Result.Parent := ABox;
    for var Item in AItems do
      Result.Items.Add(Item);
    { a value the list does not have is kept }
    if Result.Items.IndexOf(AValue) < 0 then
      Result.Items.Add(AValue);
    Result.ItemIndex := Result.Items.IndexOf(AValue);
  end;

begin
  inherited CreateNew(AOwner);
  FStore := AStore;
  FTask := ATask;
  BorderStyle := bsSizeable;
  BorderIcons := [biSystemMenu];
  Position := poOwnerFormCenter;
  Caption := ATask.Id;
  ClientWidth := ScaleValue(720);
  ClientHeight := ScaleValue(580);

  var Footer := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  Footer.OnClick := FooterClick;
  { the footer's default is Cancel: Enter in a field threw away what was typed }
  Footer.BtnOK.Default := True;

  var Fields := TFieldPanel.Create(Self);
  Fields.Parent := Self;
  Fields.Align := alTop;
  FTitle := NewEdit(NewBox(Fields, SRes(@STaskTitle), fsFull), 'TitleEdit', ATask.Title);
  FTitle.Required := True;
  FStatus := NewCombo(NewBox(Fields, SRes(@STaskStatus)), 'StatusCombo', AStore.Statuses, ATask.Status);
  FPriority := NewCombo(NewBox(Fields, SRes(@STaskPriority)), 'PriorityCombo', Priorities, ATask.Priority);
  FAssignees := NewEdit(NewBox(Fields, SRes(@STaskAssignees)), 'AssigneesEdit', string.Join(', ', ATask.Assignees));
  FLabels := NewEdit(NewBox(Fields, SRes(@STaskLabels)), 'LabelsEdit', string.Join(', ', ATask.Labels));
  var Titles := [''];
  FFeatureKeys := [''];
  for var Feature in AStore.Features do
  begin
    Titles := Titles + [Feature.Title];
    FFeatureKeys := FFeatureKeys + [Feature.Id];
  end;
  var Key := AStore.FeatureKey(ATask);
  { a milestone no file is there for is kept }
  if IndexText(Key, FFeatureKeys) < 0 then
  begin
    Titles := Titles + [Key];
    FFeatureKeys := FFeatureKeys + [Key];
  end;
  FFeature := NewCombo(NewBox(Fields, SRes(@SBoardFeature)), 'FeatureCombo', Titles, Titles[IndexText(Key, FFeatureKeys)]);
  FDependencies := NewEdit(NewBox(Fields, SRes(@STaskDependencies)), 'DependenciesEdit', string.Join(', ', ATask.Dependencies));

  FPages := TPageControl.Create(Self);
  FPages.Name := 'Pages';
  FPages.Parent := Self;
  FPages.Align := alClient;
  AddPage(tsDescription, SRes(@STaskDescription));
  AddPage(tsCriteria, SRes(@STaskCriteria));
  AddPage(tsDoneDefinition, SRes(@STaskDoneDefinition));
  AddPage(tsPlan, SRes(@STaskPlan));
  AddPage(tsNotes, SRes(@STaskNotes));
  AddPage(tsSummary, SRes(@STaskSummary));
  if ATask.Questions <> nil then
    AddQuestions;
  FPages.TabIndex := 0;
  ActiveControl := FTitle;
end;

procedure TTaskEditDialog.AddPage(ASection: TTaskSection; const ACaption: string);
begin
  var Page := FPages.AddTab(ACaption);
  if ASection in TextSections then
  begin
    var Memo := TMemo.Create(Self);
    Memo.Parent := Page;
    Memo.Align := alClient;
    Memo.WordWrap := True;
    Memo.Text := FTask.Section[ASection].Replace(#10, #13#10);
    FTexts[ASection] := Memo;
  end
  else
  begin
    FChecks[ASection] := TTaskCheckList.Create(Self, Page, if ASection = tsCriteria then 'CriteriaList' else 'DoneList');
    FChecks[ASection].Show(FTask.Checks[ASection]);
  end;
end;

procedure TTaskEditDialog.AddQuestions;

  function Shown(const AName: string; const AMessage: TTaskMessage): string;
  begin
    Result := AName + '  ' + Copy(AMessage.Date, 1, 10) + (if AMessage.Author = '' then '' else '  ' + AMessage.Author) + #13#10
      + AMessage.Text.Replace(#10, #13#10) + #13#10#13#10;
  end;

begin
  var Text := '';
  for var Question in FTask.Questions do
  begin
    Text := Text + Shown('Q' + Question.Number.ToString, Question.Asked);
    for var Answer in Question.Answers do
      Text := Text + Shown('A' + Question.Number.ToString, Answer);
  end;
  var Memo := TMemo.Create(Self);
  Memo.Name := 'QuestionsMemo';
  Memo.Parent := FPages.AddTab(SRes(@STaskQuestions));
  Memo.Align := alClient;
  Memo.WordWrap := True;
  Memo.ReadOnly := True;
  Memo.Text := Text.TrimRight;
end;

procedure TTaskEditDialog.Apply;
begin
  FTask.Title := FTitle.Text;
  FTask.Priority := FPriority.Text;
  FTask.Assignees := SplitNames(FAssignees.Text);
  FTask.Labels := SplitNames(FLabels.Text);
  { one named by its title stays as the file has it }
  if not SameText(FFeatureKeys[FFeature.ItemIndex], FStore.FeatureKey(FTask)) then
    FTask.Milestone := FFeatureKeys[FFeature.ItemIndex];
  FStore.SetDependencies(FTask, SplitNames(FDependencies.Text));
  for var Section := Low(TTaskSection) to High(TTaskSection) do
    if Section in TextSections then
      FTask.Section[Section] := FTexts[Section].Text
    else
      FTask.Checks[Section] := FChecks[Section].Checks;

  if FStatus.Text <> FTask.Status then
  begin
    FStore.CheckMove(FTask, FStatus.Text, taPerson);
    FStore.Place(FTask, FStatus.Text, -1);
  end
  else
    FStore.Save(FTask);
end;

procedure TTaskEditDialog.FooterClick(AButton: TDialogButton);
begin
  if AButton = dbOK then
    try
      Apply;
      ModalResult := mrOk;
    except
      { refused: the dialog stays with what was typed, the button has set mrOk already }
      on E: ETaskError do
      begin
        ModalResult := mrNone;
        ShowMessage(ProblemText(E));
      end;
    end
  else
    ModalResult := mrCancel;
end;
{$ENDREGION}

{$REGION 'TGoalEditDialog'}
constructor TGoalEditDialog.Create(AOwner: TComponent; AStore: TTaskStore);
begin
  inherited CreateNew(AOwner);
  FStore := AStore;
  BorderStyle := bsSizeable;
  BorderIcons := [biSystemMenu];
  Position := poOwnerFormCenter;
  Caption := SRes(@SBoardGoal);
  ClientWidth := ScaleValue(640);
  ClientHeight := ScaleValue(440);

  { Enter makes a line here, so OK is not the default }
  var Footer := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  Footer.OnClick := FooterClick;
  FGoal := TMemo.Create(Self);
  FGoal.Name := 'GoalMemo';
  FGoal.Parent := Self;
  FGoal.Align := alClient;
  FGoal.AlignWithMargins := True;
  FGoal.WordWrap := True;
  FGoal.Text := AStore.Goal.Replace(#10, #13#10);
  ActiveControl := FGoal;
end;

procedure TGoalEditDialog.FooterClick(AButton: TDialogButton);
begin
  if AButton = dbOK then
    try
      FStore.Goal := FGoal.Text;
      ModalResult := mrOk;
    except
      on E: ETaskError do
      begin
        ModalResult := mrNone;
        ShowMessage(ProblemText(E));
      end;
    end
  else
    ModalResult := mrCancel;
end;
{$ENDREGION}

{$REGION 'TAnswerDialog'}
constructor TAnswerDialog.Create(AOwner: TComponent; const ACaption, AQuestion: string);
begin
  inherited CreateNew(AOwner);
  BorderStyle := bsSizeable;
  BorderIcons := [biSystemMenu];
  Position := poOwnerFormCenter;
  Caption := ACaption;
  ClientWidth := ScaleValue(560);
  ClientHeight := ScaleValue(380);
  TDialogFooter.Create(Self, [dbOK, dbCancel]);

  FQuestion := TMemo.Create(Self);
  FQuestion.Name := 'QuestionMemo';
  FQuestion.Parent := Self;
  FQuestion.Align := alTop;
  FQuestion.AlignWithMargins := True;
  FQuestion.Height := ScaleValue(150);
  FQuestion.WordWrap := True;
  FQuestion.ReadOnly := True;
  FQuestion.TabStop := False;
  FQuestion.Text := AQuestion.Replace(#10, #13#10);

  FAnswer := TMemo.Create(Self);
  FAnswer.Name := 'AnswerMemo';
  FAnswer.Parent := Self;
  FAnswer.Align := alClient;
  FAnswer.AlignWithMargins := True;
  FAnswer.WordWrap := True;
  FAnswer.OnKeyDown := AnswerKey;
  ActiveControl := FAnswer;
end;

procedure TAnswerDialog.AnswerKey(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AKey <> VK_RETURN) or (AShift <> [ssCtrl]) then
    Exit;
  AKey := 0;
  ModalResult := mrOk;
end;
{$ENDREGION}

{$REGION 'TFeatureEditDialog'}
constructor TFeatureEditDialog.Create(AOwner: TComponent; AStore: TTaskStore; AFeature: TFeature);

  function NewBox(APanel: TFieldPanel; const ACaption: string): TFieldBox;
  begin
    Result := TFieldBox.Create(Self);
    Result.Parent := APanel;
    Result.Caption := ACaption;
    Result.Size := fsFull;
  end;

begin
  inherited CreateNew(AOwner);
  FStore := AStore;
  FFeature := AFeature;
  BorderStyle := bsSizeable;
  BorderIcons := [biSystemMenu];
  Position := poOwnerFormCenter;
  Caption := if AFeature = nil then SRes(@SBoardFeatureNew) else SRes(@SBoardFeatureEdit);
  ClientWidth := ScaleValue(560);
  ClientHeight := ScaleValue(360);

  var Footer := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  Footer.OnClick := FooterClick;
  Footer.BtnOK.Default := True;

  var Fields := TFieldPanel.Create(Self);
  Fields.Parent := Self;
  Fields.Align := alClient;
  FTitle := TEdit.Create(Self);
  FTitle.Name := 'FeatureTitleEdit';
  FTitle.Parent := NewBox(Fields, SRes(@STaskTitle));
  FTitle.Required := True;
  var Box := NewBox(Fields, SRes(@STaskDescription));
  Box.FillHeight := True;
  FDescription := TMemo.Create(Self);
  FDescription.Name := 'FeatureDescriptionMemo';
  FDescription.Parent := Box;
  FDescription.WordWrap := True;
  if AFeature <> nil then
  begin
    FTitle.Text := AFeature.Title;
    FDescription.Text := AFeature.Description.Replace(#10, #13#10);
  end;
  ActiveControl := FTitle;
end;

procedure TFeatureEditDialog.Apply;
begin
  if FFeature = nil then
  begin
    var Made := FStore.AddFeature(FTitle.Text, FDescription.Text);
    try
      FStore.Save(Made);
    except
      FStore.Forget(Made);
      raise;
    end;
    FFeature := Made;
    Exit;
  end;
  FStore.RenameFeature(FFeature, FTitle.Text);
  FFeature.Description := FDescription.Text;
  FStore.Save(FFeature);
end;

procedure TFeatureEditDialog.FooterClick(AButton: TDialogButton);
begin
  if AButton = dbOK then
    try
      Apply;
      ModalResult := mrOk;
    except
      { as in the task's dialog }
      on E: ETaskError do
      begin
        ModalResult := mrNone;
        ShowMessage(ProblemText(E));
      end;
    end
  else
    ModalResult := mrCancel;
end;
{$ENDREGION}

end.
