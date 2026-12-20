unit Vcl.Jobs;

(* Long work (a build, a test run, a search through files): a job, numbered, that a command starts and returns
  at once ({"job": n}); its progress and its end are events (Vcl.Events):

    job.started  {job, kind, title}
    job.progress {job, done, total, text}
    job.finished {job, kind, ok, cancelled, result}

  The command server's ide/job/wait {job, timeout} waits for the end, ide/job/cancel {job} asks the job to stop
  (its cancel procedure, on the UI thread), ide/jobs lists them. The finished ones are kept (the last JobKeep)
  so a late wait still gets the result. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes;
{$ENDREGION}

const
  JobKeep = 100;

{ a new job; ACancel: how to stop it (nil: it cannot be) - called on the UI thread }
function StartJob(const AKind, ATitle: string; const ACancel: TProc = nil): Integer;
procedure JobProgress(AJob, ADone, ATotal: Integer; const AText: string = '');
{ AResultJson: a JSON value ('null' when none) }
procedure FinishJob(AJob: Integer; AOk: Boolean; const AResultJson: string = 'null'; ACancelled: Boolean = False);
{ the job's cancel procedure run (on the calling thread: the UI's); False when there is no such running job or it
  cannot be cancelled }
function CancelJob(AJob: Integer): Boolean;
(* the job as JSON: {"job", "kind", "title", "state": running|finished, "ok", "cancelled", "done", "total", "text",
  "result"}; 'null' for no such job *)
function JobJson(AJob: Integer): string;
function JobsJson: string;
function JobFinished(AJob: Integer): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Json, Vcl.Events;
{$ENDREGION}

type
  TJob = class
  public
    Id: Integer;
    Kind, Title, Text, Outcome: string;
    Done, Total: Integer;
    Finished, Ok, Cancelled: Boolean;
    Cancel: TProc;
    function AsJson: string;
  end;

var
  GLock: TObject;
  GJobs: TList;
  GNextJob: Integer;

function TJob.AsJson: string;
begin
  Result := Format('{"job":%d,"kind":%s,"title":%s,"state":%s,"ok":%s,"cancelled":%s,"done":%d,"total":%d,' +
    '"text":%s,"result":%s}', [Id, JsonValueText(Kind), JsonValueText(Title),
    JsonValueText(if Finished then 'finished' else 'running'), BoolToStr(Ok, 'true', 'false'),
    BoolToStr(Cancelled, 'true', 'false'), Done, Total, JsonValueText(Text), if Outcome = '' then 'null' else Outcome]);
end;

{ the job by number (under the lock) }
function FindJob(AJob: Integer): TJob;
begin
  for var Index := 0 to GJobs.Count - 1 do
    if TJob(GJobs[Index]).Id = AJob then
      Exit(TJob(GJobs[Index]));
  Result := nil;
end;

function StartJob(const AKind, ATitle: string; const ACancel: TProc): Integer;
begin
  var Job := TJob.Create;
  Job.Kind := AKind;
  Job.Title := ATitle;
  Job.Cancel := ACancel;
  System.TMonitor.Enter(GLock);
  try
    Inc(GNextJob);
    Job.Id := GNextJob;
    GJobs.Add(Job);

    { the finished ones beyond JobKeep go, oldest first }
    var FinishedCount := 0;
    for var Index := GJobs.Count - 1 downto 0 do
      if TJob(GJobs[Index]).Finished then
      begin
        Inc(FinishedCount);
        if FinishedCount > JobKeep then
        begin
          TJob(GJobs[Index]).Free;
          GJobs.Delete(Index);
        end;
      end;
  finally
    System.TMonitor.Exit(GLock);
  end;

  Result := Job.Id;
  PublishEvent('job.started', Format('{"job":%d,"kind":%s,"title":%s}', [Result, JsonValueText(AKind), JsonValueText(ATitle)]));
end;

procedure JobProgress(AJob, ADone, ATotal: Integer; const AText: string);
begin
  System.TMonitor.Enter(GLock);
  try
    var Job := FindJob(AJob);
    if (Job = nil) or Job.Finished then
      Exit;
    Job.Done := ADone;
    Job.Total := ATotal;
    Job.Text := AText;
  finally
    System.TMonitor.Exit(GLock);
  end;
  PublishEvent('job.progress', Format('{"job":%d,"done":%d,"total":%d,"text":%s}', [AJob, ADone, ATotal, JsonValueText(AText)]));
end;

procedure FinishJob(AJob: Integer; AOk: Boolean; const AResultJson: string; ACancelled: Boolean);
begin
  var Kind := '';
  System.TMonitor.Enter(GLock);
  try
    var Job := FindJob(AJob);
    if (Job = nil) or Job.Finished then
      Exit;
    Job.Finished := True;
    Job.Ok := AOk;
    Job.Cancelled := ACancelled;
    Job.Outcome := if AResultJson.Trim = '' then 'null' else AResultJson;
    Job.Cancel := nil;
    Kind := Job.Kind;
  finally
    System.TMonitor.Exit(GLock);
  end;
  PublishEvent('job.finished', Format('{"job":%d,"kind":%s,"ok":%s,"cancelled":%s,"result":%s}', [AJob, JsonValueText(Kind),
    BoolToStr(AOk, 'true', 'false'), BoolToStr(ACancelled, 'true', 'false'), if AResultJson.Trim = '' then 'null' else AResultJson]));
end;

function CancelJob(AJob: Integer): Boolean;
begin
  var Cancel: TProc := nil;
  System.TMonitor.Enter(GLock);
  try
    var Job := FindJob(AJob);
    if Assigned(Job) and not Job.Finished then
      Cancel := Job.Cancel;
  finally
    System.TMonitor.Exit(GLock);
  end;

  Result := Assigned(Cancel);
  if Result then
    Cancel();
end;

function JobJson(AJob: Integer): string;
begin
  System.TMonitor.Enter(GLock);
  try
    var Job := FindJob(AJob);
    Result := if Assigned(Job) then Job.AsJson else 'null';
  finally
    System.TMonitor.Exit(GLock);
  end;
end;

function JobsJson: string;
begin
  System.TMonitor.Enter(GLock);
  try
    Result := '';
    for var Index := 0 to GJobs.Count - 1 do
      Result := Result + (if Result = '' then '' else ',') + TJob(GJobs[Index]).AsJson;
    Result := '[' + Result + ']';
  finally
    System.TMonitor.Exit(GLock);
  end;
end;

function JobFinished(AJob: Integer): Boolean;
begin
  System.TMonitor.Enter(GLock);
  try
    var Job := FindJob(AJob);
    Result := (Job = nil) or Job.Finished;
  finally
    System.TMonitor.Exit(GLock);
  end;
end;

initialization
  GLock := TObject.Create;
  GJobs := TList.Create;

finalization
  for var Index := 0 to GJobs.Count - 1 do
    TJob(GJobs[Index]).Free;
  GJobs.Free;
  GLock.Free;

end.
