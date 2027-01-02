unit IdeTaskExpert;

{ The task board as an expert of the IDE: Project > Task Board, and the commands an AI agent works on the tasks with
  (lumi ide call tasks.list, or the call tool of lumi mcp). An agent proposes tasks and brings them to the review; a person
  lets them begin and approves them (TTaskStore.CheckMove). The tasks are files in the folder of the
  project that is open (IdeTaskFiles): each project of a group has its own. }

interface

procedure Register;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.StrUtils, System.Json, System.Lang, Vcl.Commands, Vcl.Events,
  Vcl.IdeServices, IdeTaskFiles, IdeTaskEdit, IdeTaskWindow, IdeTaskStrings;
{$ENDREGION}

type
  TTaskBoardExpert = class(TIdeExpert)
  strict private
    FWindow: TTaskBoardWindow;
    FListener: Integer;
    { the folder of the project that is open, '' none }
    function ProjectFolder: string;
    { the tasks as the files are now; the caller frees it. Raises without a project. }
    function OpenStore: TTaskStore;
    procedure WindowDestroyed(ASender: TObject);
    procedure ShowBoard;
    { the board shows what a command wrote }
    procedure Written;
    function Finish(const AId, ASummary, ATests: string; AActor: TTaskActor): TJsonObject;
    procedure FinishFromBoard(const AId: string);
    procedure AddCommands;
  public
    constructor Create; override;
    destructor Destroy; override;
    function CanClose: Boolean; override;
  end;

const
  TextKeys: array[TTaskSection] of string = ('description', 'criteria', 'definitionOfDone', 'plan', 'notes', 'summary');
  FieldsSchema = '"description":{"type":"string","description":"why and what, Markdown"},' +
    '"priority":{"type":"string","description":"high, medium or low"},' +
    '"feature":{"type":"string","description":"the id (m-2) or title of a feature of tasks.overview; empty for none"},' +
    '"labels":{"type":"array","items":{"type":"string"}},' +
    '"assignees":{"type":"array","items":{"type":"string"},"description":"an agent writes its own name with @, as @claude"},' +
    '"dependencies":{"type":"array","items":{"type":"string"},"description":"ids of the tasks to be finished first"},' +
    '"plan":{"type":"string","description":"how it will be done, written before the code"}';
  IdSchema = '"id":{"type":"string","description":"TASK-3, or 3"}';

{ an argument that is a list; a single text is a list of one }
function ArgList(ACall: TCommandCall; const AName: string): TArray<string>;
begin
  Result := nil;
  if not ACall.HasArg(AName) then
    Exit;
  if ACall.Args.Types[AName] <> jdtArray then
    Exit([ACall.ArgText(AName)]);
  var Values := ACall.Args.A[AName];
  for var I := 0 to Values.Count - 1 do
    Result := Result + [Values.S[I]];
end;

function JsonTexts(const AValues: TArray<string>): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Value in AValues do
    Result.Add(Value);
end;

function TaskDoc(AStore: TTaskStore; ATask: TTask; AWhole: Boolean): TJsonObject;
begin
  var Done, All: Integer;
  ATask.CountChecks(Done, All);
  Result := JsonObjectOf(['id', ATask.Id, 'title', ATask.Title, 'status', ATask.Status, 'priority', ATask.Priority,
    'feature', AStore.FeatureKey(ATask), 'labels', JsonTexts(ATask.Labels), 'assignees', JsonTexts(ATask.Assignees), 'checksDone', Done, 'checks', All,
    'waitsFor', JsonTexts(AStore.OpenDependencies(ATask)), 'openQuestion', ATask.HasOpenQuestion, 'file', ATask.FileName]);
  if not AWhole then
    Exit;
  Result.A['dependencies'] := JsonTexts(ATask.Dependencies);
  var Questions := Result.A['questions'];
  for var Question in ATask.Questions do
  begin
    var Answers := TJsonArray.Create;
    for var Answer in Question.Answers do
      Answers.Add(Answer.Text);
    Questions.Add(JsonObjectOf(['number', Question.Number, 'question', Question.Asked.Text, 'answers', Answers]));
  end;
  for var Section := Low(TTaskSection) to High(TTaskSection) do
    if Section in [tsCriteria, tsDoneDefinition] then
    begin
      var List := Result.A[TextKeys[Section]];
      for var Check in ATask.Checks[Section] do
        List.Add(JsonObjectOf(['number', Check.Number, 'text', Check.Text, 'done', Check.Done]));
    end
    else
      Result.S[TextKeys[Section]] := ATask.Section[Section];
end;

{ the fields both tasks.create and tasks.update take; one that is not given stays }
procedure TakeFields(ACall: TCommandCall; AStore: TTaskStore; ATask: TTask);
begin
  if ACall.HasArg('priority') then
    ATask.Priority := ACall.ArgText('priority');
  if ACall.HasArg('feature') then
    AStore.SetFeature(ATask, ACall.ArgText('feature'));
  if ACall.HasArg('labels') then
    ATask.Labels := ArgList(ACall, 'labels');
  if ACall.HasArg('assignees') then
    ATask.Assignees := ArgList(ACall, 'assignees');
  if ACall.HasArg('dependencies') then
    AStore.SetDependencies(ATask, ArgList(ACall, 'dependencies'));
  for var Section in [tsDescription, tsPlan, tsNotes, tsSummary] do
    if ACall.HasArg(TextKeys[Section]) then
      ATask.Section[Section] := ACall.ArgText(TextKeys[Section]);
  var Added := ArgList(ACall, 'addCriteria') + ArgList(ACall, 'criteria');
  if Added <> nil then
  begin
    var Checks := ATask.Checks[tsCriteria];
    for var Text in Added do
      Checks := Checks + [TaskCheck(Text)];
    ATask.Checks[tsCriteria] := Checks;
  end;
end;

function ProgressDoc(const AProgress: TFeatureProgress): TJsonObject;
begin
  Result := JsonObjectOf(['done', AProgress.Done, 'all', AProgress.All, 'inReview', AProgress.InReview, 'drafts', AProgress.Drafts]);
end;

{ a feature with how far it is }
function FeatureDoc(AStore: TTaskStore; AFeature: TFeature): TJsonObject;
begin
  for var Part in AStore.Progress do
    if Part.Feature = AFeature then
    begin
      Result := ProgressDoc(Part);
      Result.S['id'] := AFeature.Id;
      Result.S['title'] := AFeature.Title;
      Result.S['description'] := AFeature.Description;
      Result.S['file'] := AFeature.FileName;
      Exit;
    end;
  Result := nil;
end;

{ the checks with the numbers of the argument set or cleared; raises for a number that is not there }
procedure TakeChecks(ACall: TCommandCall; ATask: TTask; const AArg: string; ASection: TTaskSection; ADone: Boolean);
begin
  for var Number in ArgList(ACall, AArg) do
  begin
    var Checks := ATask.Checks[ASection];
    var IsFound := False;
    for var I := 0 to High(Checks) do
      if Checks[I].Number.ToString = Number then
      begin
        Checks[I].Done := ADone;
        IsFound := True;
      end;
    if not IsFound then
      raise ECommandError.CreateFmt('%s: %s has no check number %s', [AArg, ATask.Id, Number]);
    ATask.Checks[ASection] := Checks;
  end;
end;

{ what was seen that shows the criteria of an argument are met, into the notes }
procedure TakeEvidence(ACall: TCommandCall; ATask: TTask);
begin
  if not ACall.HasArg('evidence') then
    Exit;
  var Numbers := ArgList(ACall, 'check');
  if Numbers = nil then
    raise ECommandError.Create('evidence goes with check: the numbers of the criteria it is for');
  ATask.Append(tsNotes, 'AC #' + string.Join(', #', Numbers) + ': ' + ACall.ArgText('evidence'));
end;

function ActorOf(ACall: TCommandCall): TTaskActor;
begin
  Result := if ACall.FromOutside then taAgent else taPerson;
end;

constructor TTaskBoardExpert.Create;
begin
  inherited Create;
  AddCommands;
  Services.Menus.AddItem('project', 'tasks.show', 'project.information');
  { another project is open: its tasks }
  FListener := AddEventListener('project.opened', procedure(const AName, ADataJson: string) begin Written; end);
end;

destructor TTaskBoardExpert.Destroy;
begin
  RemoveEventListener(FListener);
  FWindow.Free;
  inherited Destroy;
end;

function TTaskBoardExpert.CanClose: Boolean;
begin
  Result := (FWindow = nil) or not FWindow.View.IsBusy;
end;

function TTaskBoardExpert.ProjectFolder: string;
begin
  { project.info raises when none is open }
  try
    var Doc := autofree ParseJsonObject(string(Services.Project.Info));
    Result := if Doc <> nil then Doc.S['folder'] else '';
  except
    Result := '';
  end;
end;

function TTaskBoardExpert.OpenStore: TTaskStore;
begin
  var Folder := ProjectFolder;
  if Folder = '' then
    raise ECommandError.Create('no project open: ide.openFolder first');
  Result := TTaskStore.Create(Folder);
end;

procedure TTaskBoardExpert.WindowDestroyed(ASender: TObject);
begin
  FWindow := nil;
end;

procedure TTaskBoardExpert.ShowBoard;
begin
  { a call with arguments does not ask the command's ContextPredicate }
  if ProjectFolder = '' then
    raise ECommandError.Create('no project open: ide.openFolder first');
  if FWindow = nil then
  begin
    FWindow := TTaskBoardWindow.Create(nil);
    FWindow.OnDestroy := WindowDestroyed;
    FWindow.View.OnProjectFolder := function: string begin Result := ProjectFolder; end;
    FWindow.View.OnOpenFile := procedure(AFileName: string) begin Services.Modules.OpenFile(WideString(AFileName)); end;
    FWindow.View.OnFinish := procedure(AId: string) begin FinishFromBoard(AId); end;
  end;
  FWindow.Present;
end;

procedure TTaskBoardExpert.Written;
begin
  if FWindow <> nil then
    FWindow.FollowProject;
end;

{ "12 tests" and so on, of verify.run's answer, for the notes }
function VerifiedText(AVerified: TJsonObject): string;
begin
  Result := 'Verified ' + FormatDateTime('yyyy"-"mm"-"dd hh":"nn', Now);
  var Stages := AVerified.A['stages'];
  for var I := 0 to Stages.Count - 1 do
    Result := Result + (if I = 0 then ': ' else ', ') + Stages.O[I].S['name'] + ' ' + Stages.O[I].S['state']
      + (if Stages.O[I].S['name'] = 'tests' then ' (' + Stages.O[I].I['run'].ToString + ' run)' else '');
end;

{ verify.run, and the task moved on only when it went well: a person's to the end, an agent's to the review }
function TTaskBoardExpert.Finish(const AId, ASummary, ATests: string; AActor: TTaskActor): TJsonObject;

  function Target(AStore: TTaskStore): string;
  begin
    Result := if (AActor = taAgent) and (AStore.ReviewStatus <> '') then AStore.ReviewStatus else AStore.FinishedStatus;
  end;

begin
  var Store := autofree OpenStore;
  var Task := Store.Need(AId);
  { before the long work }
  Store.CheckMove(Task, Target(Store), AActor, True);

  var Answer := string(Services.Verify.Run(WideString(ATests), False));
  var Verified := ParseJsonObject(Answer);
  if Verified = nil then
    raise ECommandError.Create('verify.run gave no answer: ' + Answer);
  Result := JsonObjectOf(['ok', Verified.B['ok'], 'verify', Verified]);
  try
    if Result.B['ok'] then
    begin
      { it took a while: the files as they are now }
      Store.Load;
      Task := Store.Need(AId);
      Store.CheckMove(Task, Target(Store), AActor, True);
      if ASummary <> '' then
        Task.Section[tsSummary] := ASummary;
      Task.Append(tsNotes, VerifiedText(Verified));
      Store.Place(Task, Target(Store), -1);
    end;
    Result.O['task'] := TaskDoc(Store, Task, False);
  except
    Result.Free;
    raise;
  end;
end;

procedure TTaskBoardExpert.FinishFromBoard(const AId: string);
begin
  try
    var Answer := autofree Finish(AId, '', 'related', taPerson);
    FWindow.View.Reload;
    FWindow.View.Say(if Answer.B['ok'] then SRes(@SBoardFinished, [AId])
      else SRes(@SBoardNotVerified, [AId, Answer.O['verify'].A['problems'].Count]));
  except
    on E: ETaskError do
      FWindow.View.Say(ProblemText(E));
    on E: Exception do
      FWindow.View.Say(E.Message);
  end;
end;

procedure TTaskBoardExpert.AddCommands;
begin
  var Show := AddCommand('tasks.show', 'Task Board', '작업 보드(&X)', 'check-outline',
    procedure(ACall: TCommandCall)
    begin
      ShowBoard;
    end);
  { as the IDE's own project commands. Not project.info: it goes through the project's files, and a menu asks this each time
    it opens }
  Show.ContextPredicate := function: Boolean
    begin
      var Information := FindCommand('project.information');
      Result := (Information = nil) or Information.IsAvailable;
    end;

  AddCommand('tasks.overview', 'Tasks: Overview', '작업: 개요', '',
    procedure(ACall: TCommandCall)
    begin
      var Store := autofree OpenStore;
      var Features := TJsonArray.Create;
      var Waiting := TJsonArray.Create;
      var Answer := JsonObjectOf(['folder', Store.Folder, 'goal', Store.Goal, 'features', Features, 'waitingForAPerson', Waiting,
        'problems', JsonTexts(Store.Problems.ToStringArray)]);
      ACall.ResultDoc := Answer;
      var Whole := Default(TFeatureProgress);
      for var Part in Store.Progress do
      begin
        Inc(Whole.Done, Part.Done);
        Inc(Whole.All, Part.All);
        Inc(Whole.InReview, Part.InReview);
        Inc(Whole.Drafts, Part.Drafts);
        if Part.Feature <> nil then
          Features.Add(FeatureDoc(Store, Part.Feature))
        else if Part.Key = '' then
          Answer.O['withoutFeature'] := ProgressDoc(Part)
        else
        begin
          { a milestone the tasks name and no file describes }
          var Loose := ProgressDoc(Part);
          Loose.S['id'] := '';
          Loose.S['title'] := Part.Title;
          Features.Add(Loose);
        end;
      end;
      Answer.O['whole'] := ProgressDoc(Whole);
      var Going := TJsonArray.Create;
      Answer.A['inProgress'] := Going;
      for var Task in Store.Tasks do
      begin
        if Store.WaitsForAPerson(Task) then
          Waiting.Add(JsonObjectOf(['id', Task.Id, 'title', Task.Title, 'status', Task.Status, 'openQuestion', Task.HasOpenQuestion]));
        if Task.Status = Store.WorkStatus then
          Going.Add(JsonObjectOf(['id', Task.Id, 'title', Task.Title, 'openQuestion', Task.HasOpenQuestion]));
      end;
    end, '{"type":"object","properties":{}}');

  AddCommand('tasks.setGoal', 'Tasks: Set Goal', '작업: 목표 쓰기', '',
    procedure(ACall: TCommandCall)
    begin
      var Store := autofree OpenStore;
      Store.Goal := ACall.ArgText('text');
      ACall.ResultDoc := JsonObjectOf(['goal', Store.Goal, 'file', Store.GoalFile]);
      Written;
    end, '{"type":"object","properties":{"text":{"type":"string","description":"the whole goal, Markdown: what the program is for, ' +
      'who uses it, and what it will not do if the user said so. Only from what the user said"}},"required":["text"]}');

  AddCommand('tasks.addFeature', 'Tasks: Add Feature', '작업: 기능 추가', '',
    procedure(ACall: TCommandCall)
    begin
      var Store := autofree OpenStore;
      var Feature := Store.AddFeature(ACall.ArgText('title'), ACall.ArgText('description'));
      Store.Save(Feature);
      ACall.ResultDoc := FeatureDoc(Store, Feature);
      Written;
    end, '{"type":"object","properties":{"title":{"type":"string","description":"what the user can do with it, short"},' +
      '"description":{"type":"string","description":"what it is for and what belongs to it, Markdown"}},"required":["title"]}');

  AddCommand('tasks.updateFeature', 'Tasks: Update Feature', '작업: 기능 변경', '',
    procedure(ACall: TCommandCall)
    begin
      var Store := autofree OpenStore;
      var Feature := Store.NeedFeature(ACall.ArgText('id'));
      if ACall.HasArg('title') then
        Store.RenameFeature(Feature, ACall.ArgText('title'));
      if ACall.HasArg('description') then
        Feature.Description := ACall.ArgText('description');
      Store.Save(Feature);
      ACall.ResultDoc := FeatureDoc(Store, Feature);
      Written;
    end, '{"type":"object","properties":{"id":{"type":"string","description":"m-2, or the title"},' +
      '"title":{"type":"string"},"description":{"type":"string","description":"replaces it"}},"required":["id"]}');

  AddCommand('tasks.list', 'Tasks: List', '작업: 목록', '',
    procedure(ACall: TCommandCall)
    begin
      var Store := autofree OpenStore;
      var Wanted := ACall.ArgText('status');
      if Wanted <> '' then
        Wanted := Store.StatusNamed(Wanted);
      var Tasks := TJsonArray.Create;
      ACall.ResultDoc := JsonObjectOf(['folder', Store.Folder, 'statuses', JsonTexts(Store.Statuses), 'tasks', Tasks,
        'problems', JsonTexts(Store.Problems.ToStringArray)]);
      var Key := #0;
      if ACall.HasArg('feature') then
        Key := if ACall.ArgText('feature') = '' then '' else Store.NeedFeature(ACall.ArgText('feature')).Id;
      if ACall.ArgText('ready', 'false') = 'true' then
      begin
        { what can be begun, the most urgent first, then as on the board }
        for var Priority in ['high', 'medium', '', 'low'] do
          for var Status in Store.Statuses do
            if not MatchStr(Status, [Store.DraftStatus, Store.WorkStatus, Store.ReviewStatus, Store.FinishedStatus]) then
              for var Task in Store.InStatus(Status) do
                if SameText(Task.Priority, Priority) and (Store.OpenDependencies(Task) = nil) and not Task.HasOpenQuestion
                  and ((Key = #0) or SameText(Store.FeatureKey(Task), Key)) then
                  Tasks.Add(TaskDoc(Store, Task, False));
        Exit;
      end;
      { one a file has but not the configuration: last }
      var Statuses := Copy(Store.Statuses);
      for var Task in Store.Tasks do
        if not MatchText(Task.Status, Statuses) then
          Statuses := Statuses + [Task.Status];
      for var Status in Statuses do
        if (Wanted = '') or (Status = Wanted) then
          for var Task in Store.InStatus(Status) do
            if (Key = #0) or SameText(Store.FeatureKey(Task), Key) then
              Tasks.Add(TaskDoc(Store, Task, False));
    end, '{"type":"object","properties":{"status":{"type":"string","description":"only those in this status"},' +
      '"feature":{"type":"string","description":"only those of this feature: its id or title; empty: those without one"},' +
      '"ready":{"type":"boolean","description":"only those that can be begun now, the most urgent first"}}}');

  AddCommand('tasks.get', 'Tasks: Get', '작업: 읽기', '',
    procedure(ACall: TCommandCall)
    begin
      var Store := autofree OpenStore;
      ACall.ResultDoc := TaskDoc(Store, Store.Need(ACall.ArgText('id')), True);
    end, '{"type":"object","properties":{' + IdSchema + '},"required":["id"]}');

  AddCommand('tasks.create', 'Tasks: Create', '작업: 만들기', '',
    procedure(ACall: TCommandCall)
    begin
      var Store := autofree OpenStore;
      { an agent proposes; a person makes work of it }
      var IsProposal := ACall.FromOutside and (Store.DraftStatus <> '');
      var Task := Store.Add(ACall.ArgText('title'), if IsProposal then Store.DraftStatus else '');
      TakeFields(ACall, Store, Task);
      Store.Save(Task);
      ACall.ResultDoc := TaskDoc(Store, Task, True);
      Written;
    end, '{"type":"object","properties":{"title":{"type":"string"},' +
      '"criteria":{"type":"array","items":{"type":"string"},"description":"what has to be true when it is done, each one checkable"},' +
      FieldsSchema + '},"required":["title"]}');

  AddCommand('tasks.update', 'Tasks: Update', '작업: 변경', '',
    procedure(ACall: TCommandCall)
    begin
      var Store := autofree OpenStore;
      var Task := Store.Need(ACall.ArgText('id'));
      if ACall.HasArg('title') then
        Task.Title := ACall.ArgText('title');
      TakeFields(ACall, Store, Task);
      if ACall.HasArg('appendNotes') then
        Task.Append(tsNotes, ACall.ArgText('appendNotes'));
      TakeChecks(ACall, Task, 'check', tsCriteria, True);
      TakeEvidence(ACall, Task);
      TakeChecks(ACall, Task, 'uncheck', tsCriteria, False);
      TakeChecks(ACall, Task, 'checkDone', tsDoneDefinition, True);
      TakeChecks(ACall, Task, 'uncheckDone', tsDoneDefinition, False);
      var Status := if ACall.HasArg('status') then Store.StatusNamed(ACall.ArgText('status')) else Task.Status;
      if Status <> Task.Status then
      begin
        Store.CheckMove(Task, Status, ActorOf(ACall));
        Store.Place(Task, Status, -1);
      end
      else
        Store.Save(Task);
      ACall.ResultDoc := TaskDoc(Store, Task, True);
      Written;
    end, '{"type":"object","properties":{' + IdSchema + ',"title":{"type":"string"},' +
      '"status":{"type":"string","description":"In Progress to begin; tasks.finish sets Review"},' + FieldsSchema +
      ',"notes":{"type":"string","description":"replaces the notes"},"appendNotes":{"type":"string","description":"adds a paragraph"},' +
      '"summary":{"type":"string","description":"what was done, for the reviewer"},' +
      '"addCriteria":{"type":"array","items":{"type":"string"}},' +
      '"check":{"type":"array","items":{"type":"integer"},"description":"numbers of the criteria that are met now"},' +
      '"evidence":{"type":"string","description":"what shows that the checked ones are met: a test, a file and line, a picture"},' +
      '"uncheck":{"type":"array","items":{"type":"integer"}},' +
      '"checkDone":{"type":"array","items":{"type":"integer"},"description":"numbers of the definition of done"},' +
      '"uncheckDone":{"type":"array","items":{"type":"integer"}}},"required":["id"]}');

  AddCommand('tasks.ask', 'Tasks: Ask', '작업: 질문', '',
    procedure(ACall: TCommandCall)
    begin
      var Store := autofree OpenStore;
      var Task := Store.Need(ACall.ArgText('id'));
      var Number := Task.Ask(ACall.ArgText('question'), ACall.ArgText('author', if ACall.FromOutside then '@agent' else ''));
      Store.Save(Task);
      ACall.ResultDoc := JsonObjectOf(['id', Task.Id, 'number', Number]);
      Written;
    end, '{"type":"object","properties":{' + IdSchema + ',"question":{"type":"string","description":"what only the user can ' +
      'decide, with the choices and what you would do; the user sees it on the board and answers there"},' +
      '"author":{"type":"string","description":"your name with @, as @claude"}},"required":["id","question"]}');

  AddCommand('tasks.answer', 'Tasks: Answer', '작업: 답', '',
    procedure(ACall: TCommandCall)
    begin
      var Store := autofree OpenStore;
      var Task := Store.Need(ACall.ArgText('id'));
      Task.Answer(StrToIntDef(ACall.ArgText('number', '1'), 0), ACall.ArgText('answer'),
        if ACall.FromOutside then 'the user, in a conversation' else '');
      Store.Save(Task);
      ACall.ResultDoc := TaskDoc(Store, Task, True);
      Written;
    end, '{"type":"object","properties":{' + IdSchema + ',"number":{"type":"integer","description":"of the question; 1 when not given"},' +
      '"answer":{"type":"string","description":"what the user answered in the conversation, never an answer of your own"}},' +
      '"required":["id","answer"]}');

  AddCommand('tasks.finish', 'Tasks: Verify and Finish', '작업: 검증하고 완료', '',
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := Finish(ACall.ArgText('id'), ACall.ArgText('summary'), ACall.ArgText('tests', 'related'), ActorOf(ACall));
      Written;
    end, '{"type":"object","properties":{' + IdSchema + ',"summary":{"type":"string","description":"what was done, for the reviewer"},' +
      '"tests":{"type":"string","enum":["related","all","none"],"description":"as in verify.run"}},"required":["id"]}');
end;

procedure Register;
begin
  RegisterIdeExpert(TTaskBoardExpert.Create);
end;

end.
