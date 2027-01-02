unit TaskFileTests;

{ The task files (source\Experts\TaskBoard\IdeTaskFiles): what is read, and that a change leaves the rest as it was. }

interface

uses
  System.SysUtils, System.Classes, fpcunit, testregistry, IdeTaskFiles;

type
  TTaskFileTests = class(TTestCase)
  strict private
    FFolder: string;
    function TaskFile(const AName: string): string;
    procedure Put(const AName, AText: string);
    function Get(const AName: string): string;
    procedure ExpectError(const APart: string; const AProc: TProc);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ReadsABacklogFile;
    procedure ChangesOnlyWhatIsSet;
    procedure KeepsLineEndsAndUnknownParts;
    procedure AddsSectionsInOrder;
    procedure ReadsAndWritesOldFilesWithoutMarkers;
    procedure RefusesMarkerLines;
    procedure QuotesWhatYamlWouldMisread;
    procedure MakesNewTasks;
    procedure NeverGivesAnIdTwice;
    procedure RenamesWithTheTitle;
    procedure DoesNotOverwriteAnotherProgramsChange;
    procedure EachProjectHasItsOwnTasks;
    procedure ReadsTheConfiguration;
    procedure PlacesAndNumbers;
    procedure DependenciesDoNotLeadBack;
    procedure SaysWhichFilesItCannotRead;
    procedure AnAgentDoesNotPassItsOwnWork;
    procedure APersonApprovesAndSendsBack;
    procedure AProjectWithoutAReviewNeedsNone;
    procedure FeaturesAreMilestoneFiles;
    procedure FeaturesAreFoundByIdAndTitle;
    procedure ProgressCountsTheTasksOfEachFeature;
    procedure AFeatureWithUnfinishedTasksStays;
    procedure TheGoalIsADocument;
    procedure TheGuideIsABlockOfAgentsMd;
    procedure QuestionsAreAskedAndAnswered;
    procedure QuestionsOfBacklogMdAreKept;
    procedure WhatWaitsForAPerson;
  end;

implementation

uses
  System.IOUtils, IdeTaskGuide;

const
  Sample =
    '---'#10'id: BACK-7'#10'title: Keep the MCP block'#10'status: In Progress'#10'assignee:'#10'  - ''@claude'''#10 +
    'created_date: ''2026-12-15T21:52:14Z'''#10'updated_date: ''2026-12-15T23:02:17Z'''#10'field_updated_at:'#10 +
    '  status: ''2026-12-15T22:09:02.760Z'''#10'  content: ''2026-12-15T23:02:17.659Z'''#10'labels: []'#10 +
    'dependencies:'#10'- BACK-1'#10'- BACK-2'#10'references:'#10'  - src/a.ts'#10'type: bug'#10'ordinal: 579000'#10 +
    'workflow_history:'#10'  - at: ''2026-12-15T21:52:15Z'''#10'    status: To Do'#10'---'#10#10 +
    '## Description'#10#10'<!-- SECTION:DESCRIPTION:BEGIN -->'#10'Why.'#10#10'## Acceptance Criteria in the text'#10 +
    '<!-- SECTION:DESCRIPTION:END -->'#10#10'## Acceptance Criteria'#10'<!-- AC:BEGIN -->'#10 +
    '- [x] #1 First'#10'- [ ] #3 Third, in'#10'  two lines'#10'<!-- AC:END -->'#10#10 +
    '## Something of mine'#10#10'stays'#10#10'## Final Summary'#10#10'<!-- SECTION:FINAL_SUMMARY:BEGIN -->'#10 +
    '<!-- SECTION:FINAL_SUMMARY:END -->'#10;

procedure TTaskFileTests.SetUp;
begin
  FFolder := TPath.Combine(TPath.GetTempPath, 'lumi-tasks-' + TGUID.NewGuid.ToString);
  for var Sub in ['tasks', 'milestones', 'completed'] do
    ForceDirectories(FFolder + '\backlog\' + Sub);
end;

procedure TTaskFileTests.TearDown;
begin
  TDirectory.Delete(FFolder, True);
end;

function TTaskFileTests.TaskFile(const AName: string): string;
begin
  Result := FFolder + '\backlog\tasks\' + AName + '.md';
end;

procedure TTaskFileTests.Put(const AName, AText: string);
begin
  TFile.WriteAllBytes(TaskFile(AName), TEncoding.UTF8.GetBytes(AText));
end;

function TTaskFileTests.Get(const AName: string): string;
begin
  Result := TEncoding.UTF8.GetString(TFile.ReadAllBytes(TaskFile(AName)));
end;

procedure TTaskFileTests.ExpectError(const APart: string; const AProc: TProc);
begin
  try
    AProc();
  except
    on E: ETaskError do
    begin
      AssertTrue(E.Message + ' has ' + APart, E.Message.Contains(APart));
      Exit;
    end;
  end;
  Fail('no error: ' + APart);
end;

procedure TTaskFileTests.ReadsABacklogFile;
begin
  var Task := autofree TTask.Create('a.md', Sample);
  AssertEquals('BACK-7', Task.Id);
  AssertEquals('Keep the MCP block', Task.Title);
  AssertEquals('In Progress', Task.Status);
  AssertEquals('@claude', string.Join('|', Task.Assignees));
  AssertEquals('a list beside its key', 'BACK-1|BACK-2', string.Join('|', Task.Dependencies));
  AssertEquals(0, Length(Task.Labels));
  AssertEquals(579000, Round(Task.Ordinal));
  AssertEquals('Why.'#10#10'## Acceptance Criteria in the text', Task.Section[tsDescription]);
  var Checks := Task.Checks[tsCriteria];
  AssertEquals(2, Length(Checks));
  AssertTrue(Checks[0].Done);
  AssertFalse(Checks[1].Done);
  AssertEquals('the number is the file''s', 3, Checks[1].Number);
  AssertEquals('Third, in'#10'two lines', Checks[1].Text);
  AssertEquals('', Task.Section[tsPlan]);
  AssertFalse('reading changes nothing', Task.IsChanged);
end;

procedure TTaskFileTests.ChangesOnlyWhatIsSet;
begin
  var Task := autofree TTask.Create('a.md', Sample);
  { the same values again }
  Task.Title := 'Keep the MCP block';
  Task.Section[tsDescription] := Task.Section[tsDescription];
  Task.Checks[tsCriteria] := Task.Checks[tsCriteria];
  Task.Labels := [];
  Task.SetStatus('In Progress', False);
  AssertFalse('the same values', Task.IsChanged);

  var Checks := Task.Checks[tsCriteria];
  Checks[1].Done := True;
  Task.Checks[tsCriteria] := Checks;
  var Before := Sample.Split([#10]);
  var After := Task.Text.Split([#10]);
  AssertEquals(Length(Before), Length(After));
  var Changed := '';
  for var I := 0 to High(Before) do
    if Before[I] <> After[I] then
      Changed := Changed + Before[I].Split([':'])[0] + ';';
  AssertEquals('updated_date;  content;- [ ] #3 Third, in;', Changed);

  Task.SetStatus('Done', True);
  AssertTrue(Task.Text, Task.Text.Contains(#10'    from: In Progress'#10'    status: Done'#10'    checked: {ac: [1, 3], dod: []}'#10'---'));
end;

procedure TTaskFileTests.KeepsLineEndsAndUnknownParts;
begin
  var Task := autofree TTask.Create('a.md', #$FEFF + Sample.Replace(#10, #13#10));
  Task.Title := 'Other';
  Task.Labels := ['ui', 'a: b'];
  Task.Section[tsPlan] := '1. one'#13#10'2. two';
  var Text := Task.Text;
  AssertTrue('the mark at the start', Text.StartsWith(#$FEFF'---'#13#10));
  AssertEquals('no bare line feed', 0, Pos(#10, Text.Replace(#13#10, '')));
  AssertTrue(Text.Contains('## Something of mine'#13#10#13#10'stays'));
  AssertTrue(Text.Contains('references:'#13#10'  - src/a.ts'#13#10'type: bug'));
  AssertEquals('1. one'#10'2. two', Task.Section[tsPlan]);
  AssertEquals('ui|a: b', string.Join('|', Task.Labels));
end;

procedure TTaskFileTests.AddsSectionsInOrder;
begin
  var Task := autofree TTask.Create('a.md', Sample);
  Task.Append(tsNotes, 'first');
  Task.Append(tsNotes, 'second');
  Task.Section[tsPlan] := 'plan';
  AssertEquals('first'#10#10'second', Task.Section[tsNotes]);
  var Text := Task.Text;
  AssertTrue(Text, (Pos('## Implementation Plan', Text) < Pos('## Implementation Notes', Text))
    and (Pos('## Implementation Notes', Text) < Pos('## Final Summary', Text)));
end;

procedure TTaskFileTests.ReadsAndWritesOldFilesWithoutMarkers;
begin
  var Task := autofree TTask.Create('a.md', '---'#10'id: task-1'#10'title: "Old"'#10'status: "Done"'#10'assignee: "@me"'#10 +
    'labels: ["a", "b"]'#10'---'#10'## Description'#10#10'Text'#10'```'#10'## no heading'#10'```'#10#10 +
    '## Acceptance Criteria (Optional)'#10#10'- [x] one'#10'- [ ] two'#10);
  AssertEquals('@me', string.Join('|', Task.Assignees));
  AssertEquals('a|b', string.Join('|', Task.Labels));
  AssertEquals('Text'#10'```'#10'## no heading'#10'```', Task.Section[tsDescription]);
  var Checks := Task.Checks[tsCriteria];
  AssertEquals(2, Length(Checks));
  Checks[1].Done := True;
  Task.Checks[tsCriteria] := Checks;
  AssertTrue(Task.Text, Task.Text.Contains('- [x] #2 two'));
  AssertEquals(2, Length(Task.Checks[tsCriteria]));
end;

procedure TTaskFileTests.RefusesMarkerLines;
begin
  var Task := autofree TTask.Create('a.md', Sample);
  ExpectError('SECTION:DESCRIPTION:END', procedure begin Task.Section[tsDescription] := 'a'#10'<!-- SECTION:DESCRIPTION:END -->'#10'b'; end);
  ExpectError('AC:END', procedure begin Task.Checks[tsCriteria] := [TaskCheck('a'#10'<!-- AC:END -->')]; end);
  AssertFalse(Task.IsChanged);
end;

procedure TTaskFileTests.QuotesWhatYamlWouldMisread;
begin
  var Task := autofree TTask.Create('a.md', Sample);
  for var Title in ['a: b', 'true', '12', 'it''s # one', '- x', '[x]', '"q"', '한글 제목', '2026-01-01', 'a'#9'b', 'null', '@x', '50%'] do
  begin
    Task.Title := Title;
    AssertEquals(Title, Task.Title);
  end;
end;

procedure TTaskFileTests.MakesNewTasks;
begin
  TDirectory.Delete(FFolder + '\backlog', True);
  var Store := autofree TTaskStore.Create(FFolder);
  AssertEquals(0, Store.Tasks.Count);
  var Task := Store.Add('새 기능: 보드/창');
  AssertFalse('nothing written yet', DirectoryExists(FFolder + '\backlog'));
  Task.Checks[tsCriteria] := [TaskCheck('열린다')];
  Store.Save(Task);
  AssertEquals('TASK-1', Task.Id);
  AssertEquals('task-1 - 새-기능-보드-창.md', ExtractFileName(Task.FileName));
  AssertTrue(FileExists(Task.FileName));

  var Again := autofree TTaskStore.Create(FFolder);
  AssertEquals('Draft|To Do|In Progress|Review|Done', string.Join('|', Again.Statuses));
  AssertEquals('To Do', Again.Need('1').Status);
  AssertEquals('새 기능: 보드/창', Again.Need('1').Title);
  AssertEquals('열린다', Again.Need('task-1').Checks[tsCriteria][0].Text);
  AssertFalse(Again.IsStale);
end;

procedure TTaskFileTests.NeverGivesAnIdTwice;
begin
  Put('task-3 - c', Sample.Replace('BACK-7', 'TASK-3'));
  Put('task-5 - broken', 'no header');
  ForceDirectories(FFolder + '\backlog\completed');
  TFile.WriteAllText(FFolder + '\backlog\completed\task-9 - gone.md', 'x');
  TFile.WriteAllText(FFolder + '\backlog\completed\task-11.2 - part.md', 'x');
  var Store := autofree TTaskStore.Create(FFolder);
  AssertEquals('TASK-12', Store.Add('next').Id);
  { one put away counts as finished }
  Store.Need('3').Dependencies := ['TASK-9', 'TASK-4'];
  AssertEquals('TASK-4', string.Join('|', Store.OpenDependencies(Store.Need('3'))));
end;

procedure TTaskFileTests.RenamesWithTheTitle;
begin
  Put('task-3 - Keep-the-MCP-block', Sample.Replace('BACK-7', 'TASK-3'));
  Put('my own name', Sample.Replace('BACK-7', 'TASK-4'));
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Need('3').Title := 'Better';
  Store.Save(Store.Need('3'));
  AssertTrue(FileExists(TaskFile('task-3 - Better')));
  AssertFalse(FileExists(TaskFile('task-3 - Keep-the-MCP-block')));
  Store.Need('4').Priority := 'high';
  Store.Save(Store.Need('4'));
  AssertTrue('only a new title renames', FileExists(TaskFile('my own name')));
  AssertFalse(Store.IsStale);
end;

procedure TTaskFileTests.DoesNotOverwriteAnotherProgramsChange;
begin
  Put('a', Sample);
  var Store := autofree TTaskStore.Create(FFolder);
  var Theirs := Sample + 'theirs'#10;
  Put('a', Theirs);
  AssertTrue(Store.IsStale);
  Store.Need('BACK-7').Priority := 'high';
  ExpectError('another program', procedure begin Store.Save(Store.Need('BACK-7')); end);
  AssertEquals(Theirs, Get('a'));
end;

procedure TTaskFileTests.EachProjectHasItsOwnTasks;
begin
  Put('a', Sample);
  ForceDirectories(FFolder + '\apps\one');
  var Inner := autofree TTaskStore.Create(FFolder + '\apps\one\');
  AssertEquals('not those of the folder above', 0, Inner.Tasks.Count);
  Inner.Save(Inner.Add('mine'));
  AssertTrue(FileExists(FFolder + '\apps\one\backlog\tasks\task-1 - mine.md'));
  var Outer := autofree TTaskStore.Create(FFolder);
  AssertEquals(1, Outer.Tasks.Count);
  AssertEquals('BACK-7', Outer.Tasks[0].Id);
end;

procedure TTaskFileTests.ReadsTheConfiguration;
begin
  TFile.WriteAllText(FFolder + '\backlog\config.yml', 'statuses: ["할 일", "하는 중", "끝"]'#10'default_status: "할 일"'#10 +
    'definition_of_done: ["tests pass", "help written"]'#10'task_prefix: "erp"'#10'zero_padded_ids: 3'#10);
  var Store := autofree TTaskStore.Create(FFolder);
  var Task := Store.Add('x');
  AssertEquals('ERP-001', Task.Id);
  AssertEquals('할 일', Task.Status);
  AssertEquals('끝', Store.FinishedStatus);
  AssertEquals(2, Length(Task.Checks[tsDoneDefinition]));
  AssertEquals('help written', Task.Checks[tsDoneDefinition][1].Text);
  ExpectError('하는 중', procedure begin Store.StatusNamed('Done'); end);

  TFile.WriteAllText(FFolder + '\backlog.config.yml', 'backlog_directory: ../elsewhere'#10);
  ExpectError('inside the project', procedure begin TTaskStore.Create(FFolder).Free; end);
end;

procedure TTaskFileTests.PlacesAndNumbers;

  function Order(AStore: TTaskStore; const AStatus: string): string;
  begin
    Result := '';
    for var Task in AStore.InStatus(AStatus) do
      Result := Result + Task.Title;
  end;

begin
  var Store := autofree TTaskStore.Create(FFolder);
  for var Title in ['a', 'b', 'c'] do
    Store.Save(Store.Add(Title));
  Store.Place(Store.Need('3'), 'To Do', 0);
  AssertEquals('cab', Order(Store, 'To Do'));
  Store.Place(Store.Need('3'), 'to do', 1);
  AssertEquals('acb', Order(Store, 'To Do'));
  Store.Place(Store.Need('1'), 'In Progress', -1);
  AssertEquals('cb', Order(Store, 'To Do'));
  AssertEquals('a', Order(Store, 'In Progress'));

  { files without a number, and two with the same one }
  for var Task in Store.Tasks do
  begin
    Task.SetStatus('To Do', False);
    Task.Ordinal := 0;
  end;
  Store.Place(Store.Need('1'), 'To Do', -1);
  AssertEquals('bca', Order(Store, 'To Do'));
  for var Task in Store.Tasks do
    Task.Ordinal := 5;
  Store.Place(Store.Need('3'), 'To Do', 1);
  AssertEquals('acb', Order(Store, 'To Do'));

  var Again := autofree TTaskStore.Create(FFolder);
  AssertEquals('written', 'acb', Order(Again, 'To Do'));
end;

procedure TTaskFileTests.DependenciesDoNotLeadBack;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  for var Title in ['a', 'b', 'c'] do
    Store.Save(Store.Add(Title));
  Store.SetDependencies(Store.Need('2'), ['1']);
  Store.SetDependencies(Store.Need('3'), ['task-2', 'TASK-2']);
  AssertEquals('TASK-2', string.Join('|', Store.Need('3').Dependencies));
  ExpectError('depends on it', procedure begin Store.SetDependencies(Store.Need('1'), ['3']); end);
  ExpectError('depends on it', procedure begin Store.SetDependencies(Store.Need('1'), ['1']); end);
  ExpectError('no task 8', procedure begin Store.SetDependencies(Store.Need('1'), ['8']); end);
end;

procedure TTaskFileTests.SaysWhichFilesItCannotRead;
begin
  Put('a', Sample);
  Put('b', Sample);
  Put('c', 'text');
  Put('readme', 'text');
  var Store := autofree TTaskStore.Create(FFolder);
  AssertEquals(1, Store.Tasks.Count);
  AssertEquals(Store.Problems.Text, 2, Store.Problems.Count);
end;

procedure TTaskFileTests.AnAgentDoesNotPassItsOwnWork;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  var Task := Store.Add('a', 'Draft');
  Store.Save(Task);
  ExpectError('a person looks at it', procedure begin Store.CheckMove(Task, 'To Do', taAgent); end);
  ExpectError('needs a description', procedure begin Store.CheckMove(Task, 'To Do', taPerson); end);
  Task.Section[tsDescription] := 'why';
  Task.Checks[tsCriteria] := [TaskCheck('it is so')];
  Store.CheckMove(Task, 'To Do', taPerson);
  Store.Place(Task, 'To Do', -1);

  Store.CheckMove(Task, 'In Progress', taAgent);
  Store.Place(Task, 'In Progress', -1);
  ExpectError('tasks.finish sets Review', procedure begin Store.CheckMove(Task, 'Review', taAgent); end);
  ExpectError('AC #1 it is so', procedure begin Store.CheckMove(Task, 'Review', taAgent, True); end);
  Task.Checks[tsCriteria] := [TaskCheck('it is so', True, 1)];
  ExpectError('a person approves', procedure begin Store.CheckMove(Task, 'Done', taAgent, True); end);
  Store.CheckMove(Task, 'Review', taAgent, True);
  Store.Place(Task, 'Review', -1);
  ExpectError('only a person', procedure begin Store.CheckMove(Task, 'In Progress', taAgent); end);
  Store.Place(Task, 'Done', -1);
  ExpectError('only a person', procedure begin Store.CheckMove(Task, 'To Do', taAgent); end);

  { work without a criterion is not begun by an agent, but by a person }
  var Plain := Store.Add('b');
  ExpectError('needs a description', procedure begin Store.CheckMove(Plain, 'In Progress', taAgent); end);
  Store.CheckMove(Plain, 'In Progress', taPerson);
  var Waiting := Store.Add('c');
  Store.SetDependencies(Waiting, [Plain.Id]);
  ExpectError('waits for ' + Plain.Id, procedure begin Store.CheckMove(Waiting, 'In Progress', taPerson); end);
end;

procedure TTaskFileTests.APersonApprovesAndSendsBack;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  var Task := Store.Add('a');
  ExpectError('not in review', procedure begin Store.Reject(Task, 'x'); end);
  Store.Place(Task, 'Review', -1);
  ExpectError('reason', procedure begin Store.Reject(Task, ' '); end);
  Store.Reject(Task, 'the title is cut');
  var Again := autofree TTaskStore.Create(FFolder);
  AssertEquals('In Progress', Again.Need('1').Status);
  AssertEquals('Rejected: the title is cut', Again.Need('1').Section[tsNotes]);
  Again.Place(Again.Need('1'), 'Review', -1);
  Again.CheckMove(Again.Need('1'), 'Done', taPerson);
end;

procedure TTaskFileTests.AProjectWithoutAReviewNeedsNone;
begin
  TFile.WriteAllText(FFolder + '\backlog\config.yml', 'statuses: ["To Do", "In Progress", "Done"]'#10);
  var Store := autofree TTaskStore.Create(FFolder);
  AssertEquals('', Store.ReviewStatus + Store.DraftStatus);
  var Task := Store.Add('a');
  ExpectError('tasks.finish sets Done', procedure begin Store.CheckMove(Task, 'Done', taAgent); end);
  Store.CheckMove(Task, 'Done', taAgent, True);
end;

procedure TTaskFileTests.FeaturesAreMilestoneFiles;
begin
  { as Backlog.md writes one }
  Put('..\milestones\m-3 - sign-in', '---'#10'id: m-3'#10'title: "Sign in"'#10'due_date: "2027-03-01"'#10'---'#10#10 +
    '## Description'#10#10'Milestone: Sign in'#10);
  var Store := autofree TTaskStore.Create(FFolder);
  var Feature := Store.NeedFeature('m-3');
  AssertEquals('Sign in', Feature.Title);
  AssertEquals('Milestone: Sign in', Feature.Description);
  Feature.Description := 'With a password.'#13#10'## Later'#13#10'a key';
  Store.Save(Feature);
  AssertEquals('---'#10'id: m-3'#10'title: "Sign in"'#10'due_date: "2027-03-01"'#10'---'#10#10'## Description'#10#10 +
    'With a password.'#10'### Later'#10'a key'#10, TFile.ReadAllText(Feature.FileName).TrimRight + #10);

  Store.RenameFeature(Feature, 'Log in');
  Store.Save(Feature);
  AssertEquals('m-3 - log-in.md', ExtractFileName(Feature.FileName));
  var Made := Store.AddFeature('보고서', '월별 합계');
  Store.Save(Made);
  AssertFalse('our own writing', Store.IsStale);
  var Again := autofree TTaskStore.Create(FFolder);
  AssertEquals(0, Again.Problems.Count);
  AssertEquals(2, Again.Features.Count);
  AssertEquals('m-4', Again.Features[1].Id);
  AssertEquals('보고서', Again.Features[1].Title);
  AssertEquals('월별 합계', Again.Features[1].Description);
  AssertEquals('Log in', Again.Features[0].Title);
end;

procedure TTaskFileTests.FeaturesAreFoundByIdAndTitle;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Save(Store.AddFeature('Sign in'));
  var Task := Store.Add('one');
  Store.SetFeature(Task, 'sign IN');
  AssertEquals('m-1', Task.Milestone);
  Store.SetFeature(Task, '1');
  AssertEquals('m-1', Task.Milestone);
  ExpectError('no feature Other: the project has m-1 Sign in', procedure begin Store.SetFeature(Task, 'Other'); end);
  ExpectError('already goes by', procedure begin Store.AddFeature('SIGN in'); end);
  ExpectError('already goes by', procedure begin Store.AddFeature('m-1'); end);
  ExpectError('needs a title', procedure begin Store.AddFeature(' '); end);
  Store.SetFeature(Task, '');
  AssertEquals('', Task.Milestone);

  { another tool may write the title: renamed, the task stays with it }
  Task.Milestone := 'Sign in';
  Store.Save(Task);
  var Feature := Store.NeedFeature('1');
  Store.RenameFeature(Feature, 'Log in');
  Store.Save(Feature);
  AssertEquals('m-1', Task.Milestone);
end;

procedure TTaskFileTests.ProgressCountsTheTasksOfEachFeature;

  procedure AddTask(AStore: TTaskStore; const AStatus, AMilestone: string);
  begin
    var Task := AStore.Add('a task', AStatus);
    Task.Milestone := AMilestone;
    AStore.Save(Task);
  end;

begin
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Save(Store.AddFeature('Sign in'));
  Store.Save(Store.AddFeature('Reports'));
  AddTask(Store, 'Done', 'm-1');
  AddTask(Store, 'Review', 'Sign in');
  AddTask(Store, 'To Do', '1');
  AddTask(Store, 'Draft', 'm-1');
  AddTask(Store, 'To Do', 'by hand');
  Put('..\completed\task-90 - old', '---'#10'id: TASK-90'#10'title: old'#10'status: Done'#10'milestone: m-1'#10'---'#10);
  Store.Load;
  var Parts := Store.Progress;
  AssertEquals(3, Length(Parts));
  AssertEquals('m-1', Parts[0].Key);
  AssertEquals('2 of 4', Format('%d of %d', [Parts[0].Done, Parts[0].All]));
  AssertEquals(1, Parts[0].InReview);
  AssertEquals(1, Parts[0].Drafts);
  AssertEquals('none yet', 0, Parts[1].All);
  AssertEquals('by hand', Parts[2].Key);
  AssertTrue(Parts[2].Feature = nil);

  AddTask(Store, 'Done', '');
  Parts := Store.Progress;
  AssertEquals('', Parts[3].Key);
  AssertEquals(1, Parts[3].Done);
end;

procedure TTaskFileTests.AFeatureWithUnfinishedTasksStays;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  Store.Save(Store.AddFeature('Sign in'));
  var Task := Store.Add('one');
  Store.SetFeature(Task, '1');
  Store.Save(Task);
  ExpectError('m-1 has unfinished tasks: TASK-1', procedure begin Store.ArchiveFeature(Store.NeedFeature('1')); end);
  Store.Place(Task, 'Done', -1);
  Store.ArchiveFeature(Store.NeedFeature('1'));
  AssertTrue(FileExists(FFolder + '\backlog\archive\milestones\m-1 - sign-in.md'));
  Store.Load;
  AssertEquals('its tasks are history', 0, Length(Store.Progress));
  AssertEquals('no id twice', 'm-2', Store.AddFeature('Sign in').Id);
end;

procedure TTaskFileTests.TheGoalIsADocument;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  AssertEquals('', Store.Goal);
  Store.Goal := '# Shop'#13#10#13#10'Orders by phone.'#13#10;
  AssertFalse('our own writing', Store.IsStale);
  AssertEquals('# Shop'#10#10'Orders by phone.'#10, TFile.ReadAllText(FFolder + '\backlog\docs\goal.md'));
  var Other := autofree TTaskStore.Create(FFolder);
  AssertEquals('# Shop'#10#10'Orders by phone.', Other.Goal);
  Other.Goal := 'Another.';
  AssertTrue(Store.IsStale);
  ExpectError('changed by another program', procedure begin Store.Goal := 'Mine.'; end);
  AssertEquals('Another.'#10, TFile.ReadAllText(Store.GoalFile));
end;

procedure TTaskFileTests.TheGuideIsABlockOfAgentsMd;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  var Name := FFolder + '\AGENTS.md';
  AssertTrue('made', PutAgentGuide(Store));
  AssertFalse('once', PutAgentGuide(Store));
  AssertTrue(TFile.ReadAllText(Name).Contains('status="In Progress"'));

  { the user's own text around an older block stays, with its line ends }
  TFile.WriteAllText(Name, '# Mine'#10#10'<!-- LUMI TASK BOARD BEGIN -->'#10'old'#10'<!-- LUMI TASK BOARD END -->'#10'한글 뒤'#10);
  AssertTrue(PutAgentGuide(Store));
  var Text := TFile.ReadAllText(Name);
  AssertTrue(Text, Text.StartsWith('# Mine'#10#10'<!-- LUMI TASK BOARD BEGIN -->'#10'## Task board'));
  AssertTrue(Text, Text.EndsWith('<!-- LUMI TASK BOARD END -->'#10'한글 뒤'#10));
  AssertFalse(Text.Contains(#13) or Text.Contains(#10'old'#10));

  TFile.WriteAllText(Name, '# Mine'#13#10);
  AssertTrue(PutAgentGuide(Store));
  AssertTrue(TFile.ReadAllText(Name).StartsWith('# Mine'#13#10#13#10'<!-- LUMI TASK BOARD BEGIN -->'#13#10));

  TFile.WriteAllText(Name, 'x'#10'<!-- LUMI TASK BOARD BEGIN -->'#10'y');
  ExpectError('only one of the lines', procedure begin PutAgentGuide(Store); end);
  TFile.WriteAllBytes(Name, [$C7, $D1, $0A]);
  ExpectError('not UTF-8', procedure begin PutAgentGuide(Store); end);
  AssertEquals('left alone', 3, Length(TFile.ReadAllBytes(Name)));
end;

procedure TTaskFileTests.QuestionsAreAskedAndAnswered;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  var Task := Store.Add('one');
  AssertEquals(1, Task.Ask('Which one?'#13#10#13#10'A or B', '@claude'));
  AssertEquals(2, Task.Ask('And then?', ''));
  ExpectError('cannot be empty', procedure begin Task.Ask(' ', ''); end);
  Task.Answer(1, '## B'#10'<!-- SECTION:QUESTIONS:END -->', '');
  ExpectError('no question Q7', procedure begin Task.Answer(7, 'x', ''); end);
  { a section written later does not disturb them }
  Task.Section[tsNotes] := 'noted';
  Store.Save(Task);

  Store.Load;
  Task := Store.Need('1');
  var Questions := Task.Questions;
  AssertEquals(2, Length(Questions));
  AssertEquals('Which one?'#10#10'A or B', Questions[0].Asked.Text);
  AssertEquals('@claude', Questions[0].Asked.Author);
  AssertEquals('## B'#10'<!-- SECTION:QUESTIONS:END -->', Questions[0].Answers[0].Text);
  AssertFalse(Questions[0].IsOpen);
  AssertTrue(Questions[1].IsOpen and Task.HasOpenQuestion);
  AssertEquals('noted', Task.Section[tsNotes]);
  Task.Answer(2, 'done', '');
  AssertFalse(Task.HasOpenQuestion);
end;

procedure TTaskFileTests.QuestionsOfBacklogMdAreKept;
const
  Head = '---'#10'id: TASK-5'#10'title: five'#10'status: To Do'#10'---'#10#10'## Questions & answers'#10#10 +
    '<!-- SECTION:QUESTIONS:BEGIN -->'#10'### Q1'#10#10'Asked 2026-12-01T10:00:00Z by Ann Lee'#10#10'> Why?'#10#10 +
    'Answered 2026-12-02T10:00:00Z'#10#10'> Because.'#10;
  Tail = #10'Decision: decision-4'#10#10'### Q3'#10#10'Asked 2026-12-03T10:00:00Z'#10#10'> When?'#10 +
    '<!-- SECTION:QUESTIONS:END -->'#10;
begin
  var Task := autofree TTask.Create('x.md', Head + Tail);
  AssertEquals('Ann Lee', Task.Questions[0].Asked.Author);
  AssertEquals('2026-12-02T10:00:00Z', Task.Questions[0].Answers[0].Date);
  AssertEquals(3, Task.Questions[1].Number);
  Task.Answer(1, 'Also.', '');
  AssertEquals(2, Length(Task.Questions[0].Answers));
  AssertTrue(Task.Text, Task.Text.Contains('> Because.'#10#10'Answered '));
  AssertTrue(Task.Text, Task.Text.Contains('> Also.'#10#10'Decision: decision-4'#10#10'### Q3'));
  AssertEquals(4, Task.Ask('Where?', ''));
  AssertTrue(Task.Text, Task.Text.Contains('> When?'#10#10'### Q4'#10#10'Asked '));
  AssertTrue(Task.Text, Task.Text.EndsWith('> Where?'#10'<!-- SECTION:QUESTIONS:END -->'#10));
end;

procedure TTaskFileTests.WhatWaitsForAPerson;
begin
  var Store := autofree TTaskStore.Create(FFolder);
  for var Status in ['Draft', 'To Do', 'Review', 'Done'] do
    Store.Save(Store.Add('a task', Status));
  AssertTrue(Store.WaitsForAPerson(Store.Need('1')));
  AssertFalse(Store.WaitsForAPerson(Store.Need('2')));
  AssertTrue(Store.WaitsForAPerson(Store.Need('3')));
  AssertFalse(Store.WaitsForAPerson(Store.Need('4')));
  Store.Need('2').Ask('Which?', '');
  Store.Need('4').Ask('Which?', '');
  AssertTrue(Store.WaitsForAPerson(Store.Need('2')));
  AssertFalse('finished', Store.WaitsForAPerson(Store.Need('4')));

  Store.SetDependencies(Store.Need('2'), ['1']);
  ExpectError('TASK-1 is needed by TASK-2', procedure begin Store.Archive(Store.Need('1')); end);
  Store.SetDependencies(Store.Need('2'), nil);
  Store.Archive(Store.Need('1'));
  AssertTrue(FileExists(FFolder + '\backlog\archive\tasks\task-1 - a-task.md'));
  AssertTrue(Store.Find('1') = nil);
  AssertEquals('TASK-5', Store.Add('next').Id);
end;

initialization
  RegisterTest(TTaskFileTests);

end.
