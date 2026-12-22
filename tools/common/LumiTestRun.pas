unit LumiTestRun;

(* A test program (LumiTests) run by lumi tests and the IDE's Test Explorer: one that says nothing for longer than the
  limit is stopped, with what it started, and the test it hung in - or died in - is an error like another's.

  The limit is the project's, in seconds without a line from the program ("a test" as long as tests write nothing):

    "testTimeout": 300        .lumiproj; 0: none; not there: DefaultTestTimeout *)

interface

const
  DefaultTestTimeout = 120;

{ the limit of the project in AFolder, in seconds (0: none) }
function TestTimeoutOf(const AFolder: string): Integer;

{ AExe run in ADir, its output whole (UTF-8, errors' too); ATimeout in seconds, 0: none. AStopped: it was stopped }
function RunLimited(const AExe: string; const AArgs: array of string; const ADir: string; ATimeout: Integer;
  out AOutput: string; out AStopped: Boolean): Integer;

{ the events of a test program's output, a line each. When its end ("done") is not there: the test that was running an
  error saying why, and a "done" with the counts and that message }
function TestEvents(const AOutput: string; AExitCode: Integer; AStopped: Boolean; ATimeout: Integer): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, LumiProjectFile, LumiRun;
{$ENDREGION}

function TestTimeoutOf(const AFolder: string): Integer;
begin
  Result := DefaultTestTimeout;
  if not HasProjectFile(AFolder) then
    Exit;
  var Text := autofree TStringList.Create;
  Text.LoadFromFile(ProjectFileOf(AFolder), TEncoding.UTF8);
  var Project := autofree ParseJsonObject(Text.Text);
  if Assigned(Project) and (Project.Types['testTimeout'] in [jdtInt, jdtLong]) and (Project.I['testTimeout'] >= 0) then
    Result := Project.I['testTimeout'];
end;

function RunLimited(const AExe: string; const AArgs: array of string; const ADir: string; ATimeout: Integer;
  out AOutput: string; out AStopped: Boolean): Integer;
begin
  var Raw: RawByteString;
  Result := Integer(RunCapture(AExe, AArgs, ADir, True, nil, Raw, Cardinal(ATimeout) * 1000, @AStopped));
  AOutput := UTF8Decode(Raw);
end;

function TestEvents(const AOutput: string; AExitCode: Integer; AStopped: Boolean; ATimeout: Integer): TArray<string>;
begin
  Result := nil;
  var Running := '';
  var RunCount := 0;
  var FailCount := 0;
  var ErrorCount := 0;
  var IgnoreCount := 0;
  for var Line in AOutput.Split([#10]) do
  begin
    if not Trim(Line).StartsWith('{') then
      Continue;
    var Event := autofree ParseJsonObject(Trim(Line));
    if Event = nil then
      Continue;
    Result := Result + [Trim(Line)];
    var Kind := Event.S['event'];
    if Kind = 'done' then
      Exit;
    if Kind = 'started' then
      Running := Trim(Line)
    else if Kind = 'test' then
    begin
      Running := '';
      Inc(RunCount);
      var Status := Event.S['status'];
      if Status = 'fail' then
        Inc(FailCount)
      else if Status = 'error' then
        Inc(ErrorCount)
      else if Status = 'ignored' then
        Inc(IgnoreCount);
    end;
  end;

  { not a test program at all }
  if (Result = nil) and not AStopped and (AExitCode = 0) then
    Exit;
  var Why := if AStopped then Format('stopped: nothing for %d seconds ("testTimeout" in .lumiproj)', [ATimeout])
    else Format('the program ended here (exit code %d)', [AExitCode]);
  if Running <> '' then
  begin
    var Event := autofree ParseJsonObject(Running);
    Event.S['event'] := 'test';
    Event.S['status'] := 'error';
    Event.I['ms'] := if AStopped then ATimeout * 1000 else 0;
    Event.S['message'] := Why;
    Result := Result + [Event.ToJSON(True)];
    Inc(RunCount);
    Inc(ErrorCount);
  end;
  var Done := autofree JsonObjectOf(['event', 'done', 'run', RunCount, 'failed', FailCount, 'errors', ErrorCount,
    'ignored', IgnoreCount, 'message', Why]);
  Result := Result + [Done.ToJSON(True)];
end;

end.
