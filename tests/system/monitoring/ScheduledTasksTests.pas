unit ScheduledTasksTests;

{ TScheduledTasks. Everything is registered under \LumiMonitoringTest\<process>, for the user who runs the test, and is
  deleted after each test; what a killed run left is deleted by the next one. The program the tasks run is a copy of this
  test without a console window (TaskTool). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TimeSpan,
  System.EventLog,
  System.ScheduledTasks,
  fpcunit,
  testregistry,
  TestChk,
  MonitoringHelp;
{$ENDREGION}

type
  TScheduledTasksTests = class(TTestCase)
  private
    function  NewTask(const AName: string): TScheduledTask;
    function  Reread(const ATask: TScheduledTask): TScheduledTaskInfo;
    procedure SaveFails(const ATask: TScheduledTask; const AReason: string);
    function  SavedTrigger(const ATrigger: TTaskTrigger): TTaskTrigger;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Defaults_AreOurs;
    procedure Options_ReadBack;
    procedure Description_ReadsBack;
    procedure Trigger_Once;
    procedure Trigger_Daily;
    procedure Trigger_Weekly;
    procedure Trigger_Monthly;
    procedure Trigger_MonthlyWeekday;
    procedure Trigger_Logon;
    procedure Trigger_Event;
    procedure Trigger_Interval_NextRun;
    procedure Trigger_Several;
    procedure Trigger_TimeOnly_StartsNext;
    procedure Trigger_Incomplete_Raises;
    procedure Save_SameName_Replaces;
    procedure Save_NeedsAdministrator_SaysWhy;
    procedure Save_Password;
    procedure Save_BadNames;
    procedure NotRunYet_IsNoFailure;
    procedure Run_PathAndArgumentsWithSpaces;
    procedure Run_ExitCode;
    procedure Run_MissingFile_NotStarted;
    procedure Run_TimeoutThenStop;
    procedure Stop_NotRunning;
    procedure Disabled_IsNotRun;
    procedure Delete_LeavesNoFolder;
    procedure Delete_Missing;
    procedure OtherFolders_AreReadOnly;
    procedure List_MissingFolder;
    procedure List_Everything;
    procedure Folder_Refused;
    procedure AnyThread;
    procedure Result_Meanings;
  end;

{ True when this process is the program of a task: it wrote what it was given, and ends with the code }
function TaskTool: Boolean;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.IOUtils,
  System.Process,
  Winapi.Windows,
  Winapi.ActiveX;
{$ENDREGION}

const
  PARENT = '\LumiMonitoringTest';
  TOOL_SWITCH = '--task-tool';

var
  ToolPath: string;

function TaskTool: Boolean;
begin
  Result := ParamStr(1) = TOOL_SWITCH;
  if not Result then
    Exit;

  { --task-tool <file> <text> <exit code> <ms> }
  TFile.WriteAllText(ParamStr(2), ParamStr(3) + '|' + GetCurrentDir);
  Sleep(StrToInt(ParamStr(5)));
  ExitCode := StrToInt(ParamStr(4));
end;

{ a copy of this program that opens no console window (the subsystem in its PE header), in a folder with a space }
function PrepareTool: string;
begin
  var Folder := ScratchFolder + '\task tool';
  ForceDirectories(Folder);
  Result := Folder + '\my tool ' + GetCurrentProcessId.ToString + '.exe';

  var Image := TFile.ReadAllBytes(ParamStr(0));
  var Header := PInteger(@Image[$3C])^;
  PWord(@Image[Header + $5C])^ := IMAGE_SUBSYSTEM_WINDOWS_GUI;
  TFile.WriteAllBytes(Result, Image);
end;

procedure DeleteAll(const AFolder: string);
begin
  TScheduledTasks.Folder := AFolder;
  for var Item in TScheduledTasks.List('', True) do
  begin
    TScheduledTasks.Stop(Item.Path);
    TScheduledTasks.Delete(Item.Path);
  end;
end;

{ folders of runs that did not end }
procedure Sweep;
begin
  TScheduledTasks.Folder := PARENT;
  for var Item in TScheduledTasks.List('', True) do
  begin
    var Pid := StrToIntDef(Item.Path.Split(['\'])[2], 0);
    if (Pid <> 0) and not TProcess.IsRunning(Cardinal(Pid)) then
      DeleteAll(PARENT + '\' + Pid.ToString);
  end;
end;

{$REGION 'TScheduledTasksTests'}
procedure TScheduledTasksTests.SetUp;
begin
  inherited;
  if ToolPath = '' then
  begin
    Sweep;
    ToolPath := PrepareTool;
  end;
  TScheduledTasks.Folder := PARENT + '\' + GetCurrentProcessId.ToString;
end;

procedure TScheduledTasksTests.TearDown;
begin
  DeleteAll(PARENT + '\' + GetCurrentProcessId.ToString);
  TScheduledTasks.Folder := '';
  inherited;
end;

function TScheduledTasksTests.NewTask(const AName: string): TScheduledTask;
begin
  Result := TScheduledTask.Create(AName, ToolPath);
end;

function TScheduledTasksTests.Reread(const ATask: TScheduledTask): TScheduledTaskInfo;
begin
  TScheduledTasks.Save(ATask);
  Chk.IsTrue(TScheduledTasks.Find(ATask.Name, Result));
  Chk.AreEqual(0, Integer(Result.DefinitionError));
  Chk.AreEqual('', string.Join(',', Result.NotShown));
end;

function TScheduledTasksTests.SavedTrigger(const ATrigger: TTaskTrigger): TTaskTrigger;
begin
  var Task := NewTask('trigger');
  Task.AddTrigger(ATrigger);
  var Info := Reread(Task);
  Chk.AreEqual(1, Length(Info.Task.Triggers));
  Result := Info.Task.Triggers[0];
  Chk.IsTrue(Result.Kind = ATrigger.Kind);
  Chk.AreEqual(ATrigger.Enabled, Result.Enabled);
  Chk.AreEqual(DateTimeToStr(ATrigger.StartAt), DateTimeToStr(Result.StartAt));
  Chk.AreEqual(DateTimeToStr(ATrigger.EndAt), DateTimeToStr(Result.EndAt));
  Chk.AreEqual(ATrigger.Every, Result.Every);
  Chk.IsTrue(ATrigger.Weekdays = Result.Weekdays, 'weekdays');
  Chk.IsTrue(ATrigger.Weeks = Result.Weeks, 'weeks');
  Chk.IsTrue(ATrigger.Days = Result.Days, 'days');
  Chk.AreEqual(ATrigger.LastDay, Result.LastDay);
  Chk.IsTrue(ATrigger.Months = Result.Months, 'months');
  Chk.AreEqual(ATrigger.User, Result.User);
  Chk.AreEqual(ATrigger.EventQuery, Result.EventQuery);
  Chk.AreEqual(ATrigger.Delay.Ticks, Result.Delay.Ticks, 'delay');
  Chk.AreEqual(ATrigger.RandomDelay.Ticks, Result.RandomDelay.Ticks, 'random delay');
  Chk.AreEqual(ATrigger.RepeatEvery.Ticks, Result.RepeatEvery.Ticks, 'repeat');
  Chk.AreEqual(ATrigger.RepeatFor.Ticks, Result.RepeatFor.Ticks, 'repeat for');
  Chk.AreEqual(ATrigger.StopAfterRepeat, Result.StopAfterRepeat);
end;

procedure TScheduledTasksTests.Defaults_AreOurs;
begin
  var Task := Reread(NewTask('defaults')).Task;
  Chk.IsTrue(Task.StartOnBattery);
  Chk.IsTrue(Task.KeepOnBattery);
  Chk.IsTrue(Task.RunMissed);
  Chk.AreEqual(Int64(0), Task.TimeLimit.Ticks);
  Chk.AreEqual(5, Task.Priority);
  Chk.IsTrue(Task.Overlap = toSkipNew);
  Chk.IsTrue(Task.Logon = tlInteractive);
  Chk.AreEqual('', Task.User);
  Chk.IsTrue(Task.Enabled);
  Chk.IsFalse(Task.Hidden);
  Chk.IsFalse(Task.Highest);
end;

procedure TScheduledTasksTests.Options_ReadBack;
begin
  var Task := NewTask('options');
  Task.StartOnBattery := False;
  Task.KeepOnBattery := False;
  Task.RunMissed := False;
  Task.Hidden := True;
  Task.Enabled := False;
  Task.Priority := 8;
  Task.TimeLimit := TTimeSpan.Create(1, 2, 3, 4);
  for var Overlap := Low(TTaskOverlap) to High(TTaskOverlap) do
  begin
    Task.Overlap := Overlap;
    Chk.IsTrue(Reread(Task).Task.Overlap = Overlap);
  end;

  var Info: TScheduledTaskInfo;
  TScheduledTasks.Find('options', Info);
  Chk.IsFalse(Info.Task.StartOnBattery);
  Chk.IsFalse(Info.Task.KeepOnBattery);
  Chk.IsFalse(Info.Task.RunMissed);
  Chk.IsTrue(Info.Task.Hidden);
  Chk.IsFalse(Info.Task.Enabled);
  Chk.IsTrue(Info.State = tsDisabled);
  Chk.AreEqual(8, Info.Task.Priority);
  Chk.AreEqual(Task.TimeLimit.Ticks, Info.Task.TimeLimit.Ticks);

  { a hidden task is listed }
  Chk.AreEqual(1, Length(TScheduledTasks.List));
end;

procedure TScheduledTasksTests.Description_ReadsBack;
begin
  var Task := NewTask('한글 이름 v1.2');
  Task.Description := '밤마다 <백업> & "정리"';
  Task.Arguments := '--all "C:\a b\c" & <x>';
  Task.WorkFolder := 'C:\Program Files';
  var Info := Reread(Task);
  Chk.AreEqual(Task.Name, Info.Task.Name);
  Chk.AreEqual(TScheduledTasks.Folder + '\' + Task.Name, Info.Path);
  Chk.AreEqual(Task.Description, Info.Task.Description);
  Chk.AreEqual(Task.FileName, Info.Task.FileName);
  Chk.AreEqual(Task.Arguments, Info.Task.Arguments);
  Chk.AreEqual(Task.WorkFolder, Info.Task.WorkFolder);
end;

procedure TScheduledTasksTests.Trigger_Once;
begin
  var Trigger := TTaskTrigger.Once(EncodeDateTime(2099, 12, 31, 23, 59, 58, 0));
  Trigger.RandomDelay := TTimeSpan.FromMinutes(90);
  SavedTrigger(Trigger);

  Chk.WillRaise(
    procedure
    begin
      TTaskTrigger.Once(EncodeDate(2020, 1, 1));
    end, EArgumentException);
end;

procedure TScheduledTasksTests.Trigger_Daily;
begin
  var Trigger := TTaskTrigger.Daily(EncodeDateTime(2099, 1, 2, 3, 4, 5, 0), 3);
  Trigger.EndAt := EncodeDateTime(2099, 6, 7, 8, 9, 10, 0);
  Trigger.RandomDelay := TTimeSpan.FromSeconds(45);
  Trigger.RepeatEvery := TTimeSpan.FromMinutes(15);
  Trigger.RepeatFor := TTimeSpan.FromHours(10);
  Trigger.StopAfterRepeat := True;
  Trigger.Enabled := False;
  SavedTrigger(Trigger);
end;

procedure TScheduledTasksTests.Trigger_Weekly;
begin
  SavedTrigger(TTaskTrigger.Weekly(EncodeDateTime(2099, 1, 2, 9, 0, 0, 0), [twSunday, twWednesday, twSaturday], 2));
end;

procedure TScheduledTasksTests.Trigger_Monthly;
begin
  var Trigger := TTaskTrigger.Monthly(EncodeDateTime(2099, 1, 2, 9, 0, 0, 0), [1, 15, 31], True);
  Trigger.Months := [1, 6, 12];
  SavedTrigger(Trigger);
  SavedTrigger(TTaskTrigger.MonthEnd(EncodeTime(18, 0, 0, 0)));
end;

procedure TScheduledTasksTests.Trigger_MonthlyWeekday;
begin
  SavedTrigger(TTaskTrigger.MonthlyWeekday(EncodeTime(7, 30, 0, 0), [tnSecond, tnLast], [twTuesday]));
end;

procedure TScheduledTasksTests.Trigger_Logon;
begin
  var Trigger := TTaskTrigger.Logon;
  Trigger.Delay := TTimeSpan.FromSeconds(30);
  Chk.IsFalse(SavedTrigger(Trigger).AnyUser);
end;

procedure TScheduledTasksTests.Trigger_Event;
begin
  var Query := TEventQuery.Create('Application');
  Query.Sources := ['Lumi & "Test"'];
  Query.EventIds := [77, 78];
  Query.Levels := [elError];
  var Trigger := TTaskTrigger.OnEvent(Query);
  Trigger.Delay := TTimeSpan.FromMinutes(1);
  SavedTrigger(Trigger);

  Trigger.EventQuery := 'nonsense';
  try
    SavedTrigger(Trigger);
    Fail('no exception');
  except
    on E: EScheduledTask do
      Chk.Contains(E.Message, 'Subscription');
  end;
end;

procedure TScheduledTasksTests.Trigger_Interval_NextRun;
begin
  var Task := NewTask('interval');
  Task.AddTrigger(TTaskTrigger.Interval(TTimeSpan.FromMinutes(30)));
  var Info := Reread(Task);
  Chk.IsTrue(Info.State = tsReady);
  Chk.IsTrue(Abs(Info.NextRun - (Now + 30 / MinsPerDay)) < 1 / MinsPerDay, DateTimeToStr(Info.NextRun));

  Task.Triggers := [TTaskTrigger.Interval(TTimeSpan.FromSeconds(10))];
  Chk.WillRaise(
    procedure
    begin
      TScheduledTasks.Save(Task);
    end, EArgumentException);
end;

procedure TScheduledTasksTests.Trigger_Several;
begin
  var Task := NewTask('several');
  Task.AddTrigger(TTaskTrigger.Daily(EncodeTime(1, 0, 0, 0)));
  Task.AddTrigger(TTaskTrigger.Logon);
  Task.AddTrigger(TTaskTrigger.MonthEnd(EncodeTime(2, 0, 0, 0)));
  var Info := Reread(Task);
  Chk.AreEqual(3, Length(Info.Task.Triggers));
  Chk.IsTrue(Info.Task.Triggers[1].Kind = tkLogon);
  Chk.IsTrue(Info.Task.Triggers[2].LastDay);
end;

procedure TScheduledTasksTests.Trigger_TimeOnly_StartsNext;
begin
  { a time that has passed today is tomorrow's }
  var Passed := TTaskTrigger.Daily(Frac(IncSecond(Now, -5)));
  Chk.IsTrue((Passed.StartAt > Now) and (Passed.StartAt < Now + 1), DateTimeToStr(Passed.StartAt));
end;

procedure TScheduledTasksTests.Trigger_Incomplete_Raises;
begin
  for var Trigger in [TTaskTrigger.Weekly(EncodeTime(1, 0, 0, 0), []), TTaskTrigger.Monthly(EncodeTime(1, 0, 0, 0), []),
    TTaskTrigger.MonthlyWeekday(EncodeTime(1, 0, 0, 0), [tnFirst], [])] do
  begin
    var Task := NewTask('incomplete');
    Task.AddTrigger(Trigger);
    Chk.WillRaise(
      procedure
      begin
        TScheduledTasks.Save(Task);
      end, EArgumentException);
  end;
  Chk.IsFalse(TScheduledTasks.Exists('incomplete'));
end;

procedure TScheduledTasksTests.Save_SameName_Replaces;
begin
  var Task := NewTask('same');
  Task.AddTrigger(TTaskTrigger.Logon);
  TScheduledTasks.Save(Task);

  Task := NewTask('SAME');
  Task.Description := 'second';
  var Info := Reread(Task);
  Chk.AreEqual('second', Info.Task.Description);
  Chk.AreEqual(0, Length(Info.Task.Triggers));
  Chk.AreEqual(1, Length(TScheduledTasks.List));
end;

procedure TScheduledTasksTests.SaveFails(const ATask: TScheduledTask; const AReason: string);
begin
  try
    TScheduledTasks.Save(ATask);
    { an administrator may }
    Chk.IsTrue(TScheduledTasks.Exists(ATask.Name));
  except
    on E: EScheduledTask do
    begin
      Chk.AreEqual(ERROR_ACCESS_DENIED, E.ErrorCode);
      Chk.Contains(E.Message, AReason);
    end;
  end;
end;

procedure TScheduledTasksTests.Save_NeedsAdministrator_SaysWhy;
begin
  var Task := NewTask('startup');
  Task.AddTrigger(TTaskTrigger.Startup);
  SaveFails(Task, STasksReasonStartup);

  Task := NewTask('any logon');
  Task.AddTrigger(TTaskTrigger.AnyLogon);
  SaveFails(Task, STasksReasonAnyLogon);

  Task := NewTask('highest');
  Task.Highest := True;
  SaveFails(Task, STasksReasonHighest);

  Task := NewTask('without password');
  Task.Logon := tlWithoutPassword;
  SaveFails(Task, STasksReasonWithoutLogon);

  Task := NewTask('service');
  Task.Logon := tlService;
  Task.User := 'LOCAL SERVICE';
  SaveFails(Task, STasksReasonService);
end;

procedure TScheduledTasksTests.Save_Password;
begin
  { the password's own check comes before Windows is asked }
  var Task := NewTask('password');
  Task.Logon := tlPassword;
  Chk.WillRaise(
    procedure
    begin
      TScheduledTasks.Save(Task);
    end, EArgumentException);

  Task.Logon := tlInteractive;
  Chk.WillRaise(
    procedure
    begin
      TScheduledTasks.Save(Task, 'unused');
    end, EArgumentException);
end;

procedure TScheduledTasksTests.Save_BadNames;
begin
  for var BadName in ['', ' ', 'a/b', 'a:b', 'a*b', '..', 'a\..\b', '..\x', 'a\\b', 'a"b'] do
  begin
    var Task := NewTask(BadName);
    Chk.WillRaise(
      procedure
      begin
        TScheduledTasks.Save(Task);
      end, EArgumentException, BadName);
  end;
end;

procedure TScheduledTasksTests.NotRunYet_IsNoFailure;
begin
  var Info := Reread(NewTask('new'));
  Chk.IsTrue(Info.LastResult.Outcome = roNotRun);
  Chk.AreEqual(STaskResultNotRun, Info.LastResult.Text);
  Chk.IsTrue(Info.LastRun = 0);
  Chk.IsTrue(Info.NextRun = 0);
  Chk.IsTrue(Info.State = tsReady);
end;

procedure TScheduledTasksTests.Run_PathAndArgumentsWithSpaces;
begin
  var Folder := ExtractFileDir(ToolPath);
  var OutputFile := Folder + '\what it got.txt';
  if TFile.Exists(OutputFile) then
    TFile.Delete(OutputFile);

  var Task := NewTask('spaces');
  Task.Arguments := string.Join(' ', [TOOL_SWITCH, QuoteArg(OutputFile), QuoteArg('가 "나" 다'), '0', '0']);
  Task.WorkFolder := Folder;
  TScheduledTasks.Save(Task);

  var Outcome := TScheduledTasks.Run('spaces', 30000);
  Chk.IsTrue(Outcome.Outcome = roSucceeded, Outcome.Text);
  Chk.AreEqual('가 "나" 다|' + Folder, TFile.ReadAllText(OutputFile));

  var Info: TScheduledTaskInfo;
  TScheduledTasks.Find('spaces', Info);
  Chk.IsTrue(Info.LastResult.Outcome = roSucceeded);
  Chk.IsTrue(Abs(Info.LastRun - Now) < 2 / MinsPerDay, DateTimeToStr(Info.LastRun));
end;

procedure TScheduledTasksTests.Run_ExitCode;
begin
  var Task := NewTask('exit code');
  Task.Arguments := string.Join(' ', [TOOL_SWITCH, QuoteArg(ExtractFileDir(ToolPath) + '\code.txt'), 'x', '7', '0']);
  TScheduledTasks.Save(Task);
  var Outcome := TScheduledTasks.Run('exit code', 30000);
  Chk.IsTrue(Outcome.Outcome = roExitCode, Outcome.Text);
  Chk.AreEqual(7, Integer(Outcome.Code));
end;

procedure TScheduledTasksTests.Run_MissingFile_NotStarted;
begin
  TScheduledTasks.Save(TScheduledTask.Create('missing file', 'C:\no such folder\no such file.exe'));
  var Outcome := TScheduledTasks.Run('missing file', 30000);
  Chk.IsTrue(Outcome.Outcome = roNotStarted, Outcome.Text);
end;

procedure TScheduledTasksTests.Run_TimeoutThenStop;
begin
  var Task := NewTask('long');
  Task.Arguments := string.Join(' ', [TOOL_SWITCH, QuoteArg(ExtractFileDir(ToolPath) + '\long.txt'), 'x', '0', '60000']);
  TScheduledTasks.Save(Task);
  Chk.IsTrue(TScheduledTasks.Run('long', 1000).Outcome = roRunning);

  var Info: TScheduledTaskInfo;
  TScheduledTasks.Find('long', Info);
  Chk.IsTrue(Info.State = tsRunning);

  TScheduledTasks.Stop('long');
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := TScheduledTasks.Find('long', Info) and (Info.LastResult.Outcome = roStopped);
    end), Info.LastResult.Text);
  Chk.IsTrue(Info.State = tsReady);
end;

procedure TScheduledTasksTests.Stop_NotRunning;
begin
  TScheduledTasks.Save(NewTask('idle'));
  TScheduledTasks.Stop('idle');
end;

procedure TScheduledTasksTests.Disabled_IsNotRun;
begin
  TScheduledTasks.Save(NewTask('off'));
  TScheduledTasks.Enable('off', False);
  var Info: TScheduledTaskInfo;
  TScheduledTasks.Find('off', Info);
  Chk.IsTrue(Info.State = tsDisabled);
  Chk.WillRaise(
    procedure
    begin
      TScheduledTasks.Run('off');
    end, EScheduledTask);

  TScheduledTasks.Enable('off');
  TScheduledTasks.Find('off', Info);
  Chk.IsTrue(Info.State = tsReady);
end;

procedure TScheduledTasksTests.Delete_LeavesNoFolder;
begin
  TScheduledTasks.Save(NewTask('one'));
  TScheduledTasks.Save(NewTask('two'));
  Chk.IsTrue(TScheduledTasks.Delete('one'));
  Chk.IsTrue(TScheduledTasks.Exists('two'));
  Chk.IsTrue(TScheduledTasks.Delete('two'));

  { the folder itself is gone: read as another program's }
  var Mine := TScheduledTasks.Folder;
  TScheduledTasks.Folder := '\LumiMonitoringTestOther';
  Chk.WillRaise(
    procedure
    begin
      TScheduledTasks.List(Mine);
    end, EScheduledTask);
end;

procedure TScheduledTasksTests.Delete_Missing;
begin
  Chk.IsFalse(TScheduledTasks.Delete('nothing'));
  Chk.WillRaise(
    procedure
    begin
      TScheduledTasks.Run('nothing');
    end, EScheduledTask);
end;

procedure TScheduledTasksTests.OtherFolders_AreReadOnly;
begin
  var Mine := TScheduledTasks.Folder;
  TScheduledTasks.Save(NewTask('mine'));
  TScheduledTasks.Folder := Mine + 'x';
  Chk.IsTrue(TScheduledTasks.Exists(Mine + '\mine'));

  var Tries: TArray<TProc> := [
    procedure
    begin
      TScheduledTasks.Delete(Mine + '\mine');
    end,
    procedure
    begin
      TScheduledTasks.Run(Mine + '\mine');
    end,
    procedure
    begin
      TScheduledTasks.Stop(Mine + '\mine');
    end,
    procedure
    begin
      TScheduledTasks.Enable(Mine + '\mine', False);
    end,
    procedure
    begin
      TScheduledTasks.Save(NewTask(Mine + '\mine'));
    end];
  for var Attempt in Tries do
    Chk.WillRaise(Attempt, EScheduledTask);

  TScheduledTasks.Folder := Mine;
  var Info: TScheduledTaskInfo;
  Chk.IsTrue(TScheduledTasks.Find('mine', Info));
  Chk.IsTrue(Info.State = tsReady);
end;

procedure TScheduledTasksTests.List_MissingFolder;
begin
  Chk.AreEqual(0, Length(TScheduledTasks.List));
  Chk.WillRaise(
    procedure
    begin
      TScheduledTasks.List('\LumiNoSuchFolder');
    end, EScheduledTask);
end;

procedure TScheduledTasksTests.List_Everything;
begin
  var Items := TScheduledTasks.List('\', True);
  Chk.IsTrue(Length(Items) > 30, Length(Items).ToString);
  var Shown := 0;
  for var Item in Items do
  begin
    Chk.IsTrue(Item.Path.StartsWith('\'), Item.Path);
    Chk.AreEqual(0, Integer(Item.DefinitionError), Item.Path);
    { nothing is empty without saying so }
    if Item.Task.FileName <> '' then
      Inc(Shown)
    else
      Chk.IsTrue(Length(Item.NotShown) > 0, Item.Path);
  end;
  Chk.IsTrue(Shown > 5, Shown.ToString);
end;

procedure TScheduledTasksTests.Folder_Refused;
begin
  for var Bad in ['\', 'x', '\Microsoft', '\microsoft\Windows', '\a\..\Microsoft', '\a\'] do
    Chk.WillRaise(
      procedure
      begin
        TScheduledTasks.Folder := Bad;
      end, EArgumentException, Bad);

  TScheduledTasks.Folder := '';
  Chk.IsTrue(TScheduledTasks.Folder.EndsWith('\MonitoringTest', True), TScheduledTasks.Folder);
end;

procedure TScheduledTasksTests.AnyThread;
begin
  TScheduledTasks.Save(NewTask('thread'));
  for var Model in [COINIT_APARTMENTTHREADED, COINIT_MULTITHREADED, -1] do
  begin
    var Found := False;
    var Worker := TThread.CreateAnonymousThread(
      procedure
      begin
        if Model >= 0 then
          CoInitializeEx(nil, Model);
        Found := TScheduledTasks.Exists('thread');
        if Model >= 0 then
          CoUninitialize;
      end);
    Worker.FreeOnTerminate := False;
    try
      Worker.Start;
      Worker.WaitFor;
      Chk.IsTrue(Found, Model.ToString);
    finally
      Worker.Free;
    end;
  end;
end;

procedure TScheduledTasksTests.Result_Meanings;
begin
  Chk.IsTrue(TTaskResult.Decode(0).Outcome = roSucceeded);
  Chk.IsTrue(TTaskResult.Decode(1).Outcome = roExitCode);
  Chk.IsTrue(TTaskResult.Decode($C0000005).Outcome = roExitCode);
  Chk.IsTrue(TTaskResult.Decode($00041303).Outcome = roNotRun);
  Chk.IsTrue(TTaskResult.Decode($00041301).Outcome = roRunning);
  Chk.IsTrue(TTaskResult.Decode($00041325).Outcome = roQueued);
  Chk.IsTrue(TTaskResult.Decode($00041306).Outcome = roStopped);
  Chk.IsTrue(TTaskResult.Decode($80070002).Outcome = roNotStarted);
  Chk.IsTrue(TTaskResult.Decode($80041326).Outcome = roNotStarted);
  Chk.Contains(TTaskResult.Decode(7).Text, '7');
end;
{$ENDREGION}

initialization
  RegisterTest(TScheduledTasksTests);

finalization
  if ToolPath <> '' then
    TFile.Delete(ToolPath);

end.
