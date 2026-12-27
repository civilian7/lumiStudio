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

{ AExe run in ADir, its output whole (UTF-8, errors' too); ATimeout in seconds, 0: none. AStopped: it was stopped.
  AHidden: its windows on a desktop of its own, not the user's screen (nothing is painted there: a test that reads
  pixels finds none) }
function RunLimited(const AExe: string; const AArgs: array of string; const ADir: string; ATimeout: Integer;
  out AOutput: string; out AStopped: Boolean; AHidden: Boolean = False): Integer;

{ the events of a test program's output, a line each. When its end ("done") is not there: the test that was running an
  error saying why, and a "done" with the counts and that message. A program that ended badly after "done", or whose
  results did not all arrive, has the message too: it is not taken for a success }
function TestEvents(const AOutput: string; AExitCode: Integer; AStopped: Boolean; ATimeout: Integer): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, Winapi.Windows, LumiProjectFile, LumiRun;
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
  out AOutput: string; out AStopped: Boolean; AHidden: Boolean): Integer;
const
  { the tests' own programs look here before they start themselves again on another desktop (tests\common\OwnDesktop) }
  DesktopVariable = 'LUMI_TEST_DESKTOP';
begin
  var Raw: RawByteString;
  if not AHidden then
    Result := Integer(RunCapture(AExe, AArgs, ADir, True, nil, Raw, Cardinal(ATimeout) * 1000, @AStopped))
  else
  begin
    var Desktop := autofree TOwnDesktop.Create;
    SetEnvironmentVariable(DesktopVariable, PChar(Desktop.Name));
    try
      Result := Integer(RunCapture(AExe, AArgs, ADir, True, nil, Raw, Cardinal(ATimeout) * 1000, @AStopped, Desktop.Name));
    finally
      SetEnvironmentVariable(DesktopVariable, nil);
    end;
  end;
  AOutput := UTF8Decode(Raw);
end;

{ the event in a line: a test may have written something before it on the same line. '' none }
function EventIn(const ALine: string): string;
begin
  var At := Pos('{"event":', ALine);
  Result := if At > 0 then Trim(Copy(ALine, At, MaxInt)) else if Trim(ALine).StartsWith('{') then Trim(ALine) else '';
end;

function TestEvents(const AOutput: string; AExitCode: Integer; AStopped: Boolean; ATimeout: Integer): TArray<string>;
begin
  Result := nil;
  var Running := '';
  var Step := '';
  var Unhandled := '';
  var RunCount := 0;
  var FailCount := 0;
  var ErrorCount := 0;
  var IgnoreCount := 0;
  for var Line in AOutput.Split([#10]) do
  begin
    var Text := EventIn(Line);
    if Text = '' then
      Continue;
    var Event := autofree ParseJsonObject(Text);
    if Event = nil then
      Continue;
    var Kind := Event.S['event'];
    if Kind = 'done' then
    begin
      { the end of the tests is not yet the program's: what it frees after them may fail }
      var Problem := Event.S['message'];
      if (Problem = '') and (Event.I['run'] <> RunCount) then
        Problem := Format('%d tests ran, the results of %d arrived', [Event.I['run'], RunCount]);
      if (Problem = '') and AStopped then
        Problem := Format('stopped: the program did not end within %d seconds of its last test', [ATimeout]);
      if (Problem = '') and (AExitCode <> 0) and (Event.I['failed'] + Event.I['errors'] = 0) and (RunCount > 0) then
        Problem := Format('the program ended with exit code %d after its tests', [AExitCode]);
      if (Problem <> '') and (Problem <> Event.S['message']) then
      begin
        Event.S['message'] := Problem;
        Text := Event.ToJSON(True);
      end;
      Result := Result + [Text];
      Exit;
    end;
    Result := Result + [Text];
    if Kind = 'started' then
    begin
      Running := Text;
      Step := '';
    end
    else if Kind = 'step' then
      Step := Event.S['name']
    else if Kind = 'unhandled' then
      Unhandled := Event.S['message']
    else if Kind = 'test' then
    begin
      Running := '';
      Step := '';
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
  if (Running = '') and (Step <> '') then
    Why := Step + ': ' + Why;
  if Unhandled <> '' then
    Why := Why + ': ' + Unhandled;
  if Running <> '' then
  begin
    var Event := autofree ParseJsonObject(Running);
    Event.S['event'] := 'test';
    Event.S['status'] := 'error';
    Event.I['ms'] := if AStopped then ATimeout * 1000 else 0;
    Event.S['message'] := if Step <> '' then Step + ': ' + Why else Why;
    Result := Result + [Event.ToJSON(True)];
    Inc(RunCount);
    Inc(ErrorCount);
  end;
  var Done := autofree JsonObjectOf(['event', 'done', 'run', RunCount, 'failed', FailCount, 'errors', ErrorCount,
    'ignored', IgnoreCount, 'message', Why]);
  Result := Result + [Done.ToJSON(True)];
end;

end.
