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

type
  { a line of the output, as it comes }
  TTestLine = reference to procedure(const ALine: string);

{ the same, each line given to AOnLine at once. ACancel^ set by another thread stops it (AStopped stays False) }
function RunLines(const AExe: string; const AArgs: array of string; const ADir: string; ATimeout: Integer;
  const AOnLine: TTestLine; out AStopped: Boolean; ACancel: PBoolean = nil; AHidden: Boolean = False): Integer;

type
  { the events of a test program while it runs: Feed for each line of its output, Finish when it has ended }
  TTestReader = class
  private
    FRunning, FStep, FUnhandled, FWindows: string;
    { the last lines the running test wrote that are no events }
    FSaid: TArray<string>;
    FDone: string;
    FHasEvents: Boolean;
    FRun, FFailed, FErrors, FIgnored: Integer;
  public
    { the event in a line, '' none. The program's own end ("done") is kept for Finish }
    function Feed(const ALine: string): string;
    { what is left to tell: see TestEvents }
    function Finish(AExitCode: Integer; AStopped: Boolean; ATimeout: Integer): TArray<string>;
  end;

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

{ the lines of an output that comes in pieces. A piece may end in the middle of a letter: whole lines are decoded }
type
  TLineCutter = class
  private
    FRest: RawByteString;
    FOnLine: TTestLine;
  public
    constructor Create(const AOnLine: TTestLine);
    procedure Take(const AChunk: RawByteString);
    procedure Finish;
  end;

constructor TLineCutter.Create(const AOnLine: TTestLine);
begin
  inherited Create;
  FOnLine := AOnLine;
end;

procedure TLineCutter.Take(const AChunk: RawByteString);
begin
  FRest := FRest + AChunk;
  var First := 1;
  for var I := 1 to Length(FRest) do
    if FRest[I] = #10 then
    begin
      FOnLine(UTF8Decode(Copy(FRest, First, I - First)));
      First := I + 1;
    end;
  if First > 1 then
    FRest := Copy(FRest, First, MaxInt);
end;

procedure TLineCutter.Finish;
begin
  if FRest <> '' then
    FOnLine(UTF8Decode(FRest));
  FRest := '';
end;

function RunIt(const AExe: string; const AArgs: array of string; const ADir: string; ATimeout: Integer;
  const AOnChunk: TRunChunk; out ARaw: RawByteString; out AStopped: Boolean; ACancel: PBoolean; AHidden: Boolean): Integer;
const
  { the tests' own programs look here before they start themselves again on another desktop (tests\common\OwnDesktop) }
  DesktopVariable = 'LUMI_TEST_DESKTOP';
begin
  var Windows := '';
  if not AHidden then
    Result := Integer(RunCapture(AExe, AArgs, ADir, True, AOnChunk, ARaw, Cardinal(ATimeout) * 1000, @AStopped, '',
      ACancel, @Windows))
  else
  begin
    var Desktop := autofree TOwnDesktop.Create;
    SetEnvironmentVariable(DesktopVariable, PChar(Desktop.Name));
    try
      Result := Integer(RunCapture(AExe, AArgs, ADir, True, AOnChunk, ARaw, Cardinal(ATimeout) * 1000, @AStopped,
        Desktop.Name, ACancel, @Windows));
    finally
      SetEnvironmentVariable(DesktopVariable, nil);
    end;
  end;
  { what it had open when it was stopped, told as an event of its output: whoever reads the events has it }
  if Windows <> '' then
  begin
    var Event := autofree JsonObjectOf(['event', 'windows', 'text', Windows]);
    var Line: RawByteString := #10 + UTF8Encode(Event.ToJSON(True)) + #10;
    ARaw := ARaw + Line;
    if Assigned(AOnChunk) then
      AOnChunk(Line);
  end;
end;

function RunLimited(const AExe: string; const AArgs: array of string; const ADir: string; ATimeout: Integer;
  out AOutput: string; out AStopped: Boolean; AHidden: Boolean): Integer;
begin
  var Raw: RawByteString;
  Result := RunIt(AExe, AArgs, ADir, ATimeout, nil, Raw, AStopped, nil, AHidden);
  AOutput := UTF8Decode(Raw);
end;

function RunLines(const AExe: string; const AArgs: array of string; const ADir: string; ATimeout: Integer;
  const AOnLine: TTestLine; out AStopped: Boolean; ACancel: PBoolean; AHidden: Boolean): Integer;
begin
  var Raw: RawByteString;
  var Lines := autofree TLineCutter.Create(AOnLine);
  Result := RunIt(AExe, AArgs, ADir, ATimeout, procedure(const AChunk: RawByteString)
    begin
      Lines.Take(AChunk);
    end, Raw, AStopped, ACancel, AHidden);
  Lines.Finish;
end;

{ the event in a line: a test may have written something before it on the same line. '' none }
function EventIn(const ALine: string): string;
begin
  var At := Pos('{"event":', ALine);
  Result := if At > 0 then Trim(Copy(ALine, At, MaxInt)) else if Trim(ALine).StartsWith('{') then Trim(ALine) else '';
end;

function TTestReader.Feed(const ALine: string): string;
begin
  Result := '';
  if FDone <> '' then
    Exit;
  var Text := EventIn(ALine);
  if Text = '' then
  begin
    if Trim(ALine) <> '' then
    begin
      FSaid := FSaid + [Trim(ALine)];
      if Length(FSaid) > 3 then
        Delete(FSaid, 0, 1);
    end;
    Exit;
  end;
  var Event := autofree ParseJsonObject(Text);
  if Event = nil then
    Exit;
  var Kind := Event.S['event'];
  if Kind = 'windows' then
  begin
    FWindows := Event.S['text'];
    Exit;
  end;
  FHasEvents := True;
  if Kind = 'done' then
  begin
    FDone := Text;
    Exit;
  end;
  Result := Text;
  if Kind = 'started' then
  begin
    FRunning := Text;
    FStep := '';
    FSaid := nil;
  end
  else if Kind = 'step' then
    FStep := Event.S['name']
  else if Kind = 'unhandled' then
    FUnhandled := Event.S['message']
  else if Kind = 'test' then
  begin
    FRunning := '';
    FStep := '';
    Inc(FRun);
    var Status := Event.S['status'];
    if Status = 'fail' then
      Inc(FFailed)
    else if Status = 'error' then
      Inc(FErrors)
    else if Status = 'ignored' then
      Inc(FIgnored);
  end;
end;

function TTestReader.Finish(AExitCode: Integer; AStopped: Boolean; ATimeout: Integer): TArray<string>;
begin
  { the end of the tests is not yet the program's: what it frees after them may fail }
  if FDone <> '' then
  begin
    var Event := autofree ParseJsonObject(FDone);
    var Problem := Event.S['message'];
    if (Problem = '') and (Event.I['run'] <> FRun) then
      Problem := Format('%d tests ran, the results of %d arrived', [Event.I['run'], FRun]);
    if (Problem = '') and AStopped then
      Problem := Format('stopped: the program did not end within %d seconds of its last test', [ATimeout]);
    if (Problem = '') and (AExitCode <> 0) and (Event.I['failed'] + Event.I['errors'] = 0) and (FRun > 0) then
      Problem := Format('the program ended with exit code %d after its tests', [AExitCode]);
    if (Problem <> '') and (Problem <> Event.S['message']) then
    begin
      Event.S['message'] := Problem;
      FDone := Event.ToJSON(True);
    end;
    Exit([FDone]);
  end;

  { not a test program at all }
  Result := nil;
  if not FHasEvents and not AStopped and (AExitCode = 0) then
    Exit;
  var Why := if AStopped then Format('stopped: nothing for %d seconds ("testTimeout" in .lumiproj)', [ATimeout])
    else Format('the program ended here (exit code %d)', [AExitCode]);
  if (FRunning = '') and (FStep <> '') then
    Why := FStep + ': ' + Why;
  if FUnhandled <> '' then
    Why := Why + ': ' + FUnhandled;
  { a window left open is most often a modal form or a message box nobody answers }
  if FWindows <> '' then
    Why := Why + '; open windows: ' + FWindows;
  if FSaid <> nil then
    Why := Why + '; last output: ' + string.Join(' | ', FSaid);
  if FRunning <> '' then
  begin
    var Event := autofree ParseJsonObject(FRunning);
    Event.S['event'] := 'test';
    Event.S['status'] := 'error';
    Event.I['ms'] := if AStopped then ATimeout * 1000 else 0;
    Event.S['message'] := if FStep <> '' then FStep + ': ' + Why else Why;
    Result := [Event.ToJSON(True)];
    Inc(FRun);
    Inc(FErrors);
  end;
  var Done := autofree JsonObjectOf(['event', 'done', 'run', FRun, 'failed', FFailed, 'errors', FErrors,
    'ignored', FIgnored, 'message', Why]);
  Result := Result + [Done.ToJSON(True)];
end;

function TestEvents(const AOutput: string; AExitCode: Integer; AStopped: Boolean; ATimeout: Integer): TArray<string>;
begin
  Result := nil;
  var Reader := autofree TTestReader.Create;
  for var Line in AOutput.Split([#10]) do
  begin
    var Text := Reader.Feed(Line);
    if Text <> '' then
      Result := Result + [Text];
  end;
  Result := Result + Reader.Finish(AExitCode, AStopped, ATimeout);
end;

end.
