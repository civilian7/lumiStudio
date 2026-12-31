unit LumiDebug;

{ lumi debug: a program run under lumidbg to its breakpoints and exceptions without the IDE. Each stop's place, call
  stack, locals and asked values are collected, and the program runs on. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Json;
{$ENDREGION}

type
  TDebugRequest = record
    { lumidbg.exe, the program and its arguments }
    Debugger, Program_: string;
    Arguments: TArray<string>;
    { "File.pas:12" }
    Breaks: TArray<string>;
    { expressions evaluated at each stop, in the top frame }
    Evals: TArray<string>;
    { the program is ended after this many breakpoint stops (at least 1) }
    Hits: Integer;
    { seconds the program may run; 0: no limit }
    Timeout: Integer;
  end;

{ Runs ARequest and returns what happened: "breakpoints" (file, line, verified), "stops" (reason, file, line, stack,
  locals, values, and for an exception its class and message), "output" (the program's), "exitCode" (when it ended by
  itself), "timedOut", "ended" (stopped by the hits asked for) and "errors". The caller frees it.
  Raises when a breakpoint is not File:line or the debugger cannot start }
function DebugProgram(const ARequest: TDebugRequest): TJsonObject;

{ what DebugProgram returned, as lines for a person }
function DebugText(const AResult: TJsonObject): string;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, System.Classes, System.Generics.Collections, LumiRun;
{$ENDREGION}

const
  { stops at exceptions are counted apart from the breakpoints' }
  MostExceptions = 20;

type
  TDebuggerLink = class
  strict private
    FProcess, FInput, FOutput: THandle;
    { what came and is not a whole line yet: bytes, so that a character cut by a read stays whole }
    FPending: TBytes;
  public
    constructor Create(const AExe: string; const AArguments: TArray<string>);
    destructor Destroy; override;
    procedure Send(ACommand: TJsonObject);
    { the next event; nil when none comes within AWait milliseconds; AClosed: the debugger has ended }
    function Receive(AWait: Cardinal; out AClosed: Boolean): TJsonObject;
  end;

constructor TDebuggerLink.Create(const AExe: string; const AArguments: TArray<string>);
begin
  inherited Create;
  var Security: TSecurityAttributes;
  Security.nLength := SizeOf(Security);
  Security.lpSecurityDescriptor := nil;
  Security.bInheritHandle := True;
  var InputRead, OutputWrite: THandle;
  CreatePipe(InputRead, FInput, @Security, 0);
  CreatePipe(FOutput, OutputWrite, @Security, 0);
  SetHandleInformation(FInput, HANDLE_FLAG_INHERIT, 0);
  SetHandleInformation(FOutput, HANDLE_FLAG_INHERIT, 0);
  var Line := QuoteArgument(AExe);
  for var Argument in AArguments do
    Line := Line + ' ' + QuoteArgument(Argument);
  var Start: TStartupInfoW;
  FillChar(Start, SizeOf(Start), 0);
  Start.cb := SizeOf(Start);
  Start.dwFlags := STARTF_USESTDHANDLES;
  Start.hStdInput := InputRead;
  Start.hStdOutput := OutputWrite;
  Start.hStdError := OutputWrite;
  var Info: TProcessInformation;
  var Wide := UnicodeString(Line);
  UniqueString(Wide);
  var Started := CreateProcessW(nil, PWideChar(Wide), nil, nil, True, CREATE_NO_WINDOW, nil, nil, Start, Info);
  var Error := GetLastError;
  CloseHandle(InputRead);
  CloseHandle(OutputWrite);
  if not Started then
    raise Exception.Create('cannot start ' + AExe + ': ' + SysErrorMessage(Error));
  CloseHandle(Info.hThread);
  FProcess := Info.hProcess;
end;

destructor TDebuggerLink.Destroy;
begin
  if FInput <> 0 then
    CloseHandle(FInput);
  if FProcess <> 0 then
  begin
    { the debugger's end ends the program it started }
    if WaitForSingleObject(FProcess, 3000) <> WAIT_OBJECT_0 then
      TerminateProcess(FProcess, 1);
    CloseHandle(FProcess);
  end;
  if FOutput <> 0 then
    CloseHandle(FOutput);
  inherited;
end;

procedure TDebuggerLink.Send(ACommand: TJsonObject);
begin
  var Bytes := UTF8Encode(ACommand.ToJSON) + #10;
  ACommand.Free;
  var Written: DWORD := 0;
  WriteFile(FInput, Bytes[1], Length(Bytes), Written, nil);
end;

function TDebuggerLink.Receive(AWait: Cardinal; out AClosed: Boolean): TJsonObject;
begin
  Result := nil;
  AClosed := False;
  var Until_ := GetTickCount64 + AWait;
  repeat
    var Ending := 0;
    while (Ending < Length(FPending)) and (FPending[Ending] <> 10) do
      Inc(Ending);
    if Ending < Length(FPending) then
    begin
      var Line := Trim(TEncoding.UTF8.GetString(FPending, 0, Ending));
      Delete(FPending, 0, Ending + 1);
      Result := ParseJsonObject(Line);
      if Assigned(Result) then
        Exit;
      Continue;
    end;
    var Available: DWORD := 0;
    if not PeekNamedPipe(FOutput, nil, 0, nil, @Available, nil) then
    begin
      AClosed := True;
      Exit;
    end;
    if Available > 0 then
    begin
      var At := Length(FPending);
      SetLength(FPending, At + Integer(Available));
      var Done: DWORD := 0;
      ReadFile(FOutput, FPending[At], Available, Done, nil);
      SetLength(FPending, At + Integer(Done));
    end
    else
      Sleep(10);
  until GetTickCount64 >= Until_;
end;

function DebugProgram(const ARequest: TDebugRequest): TJsonObject;
var
  Link: TDebuggerLink;
  Stop: TJsonObject;
  Waited: Integer;
  Done: Boolean;

  procedure RunOn;
  begin
    Link.Send(JsonObjectOf(['cmd', 'continue']));
  end;

begin
  var Files: TArray<string> := nil;
  var Lines: TArray<Integer> := nil;
  for var Spec in ARequest.Breaks do
  begin
    var Colon := LastDelimiter(':', Spec);
    var Line := if Colon > 1 then StrToIntDef(Copy(Spec, Colon + 1, MaxInt), 0) else 0;
    if Line < 1 then
      raise Exception.Create('--break=File.pas:line, not ' + Spec);
    Files := Files + [Copy(Spec, 1, Colon - 1)];
    Lines := Lines + [Line];
  end;

  Result := TJsonObject.Create;
  var Breakpoints := Result.A['breakpoints'];
  var Stops := Result.A['stops'];
  var Errors := Result.A['errors'];
  var Output := '';
  var DebugStrings := Result.A['debugStrings'];
  var Hits := 0;
  var Exceptions := 0;
  var ExceptionClass := '';
  var ExceptionMessage := '';
  var TimedOut := False;
  var Ended := False;
  Stop := nil;
  Waited := 0;
  Done := False;
  Link := TDebuggerLink.Create(ARequest.Debugger, ['run', ARequest.Program_] + ARequest.Arguments);
  try
    var Deadline: UInt64 := if ARequest.Timeout > 0 then GetTickCount64 + UInt64(ARequest.Timeout) * 1000 else 0;
    while not Done do
    begin
      if (Deadline <> 0) and (GetTickCount64 >= Deadline) then
      begin
        if TimedOut then
          Break;
        TimedOut := True;
        Link.Send(JsonObjectOf(['cmd', 'stop']));
        { a moment for its last events }
        Deadline := GetTickCount64 + 3000;
      end;
      var Closed: Boolean;
      var Event := Link.Receive(100, Closed);
      if Event = nil then
      begin
        Done := Closed;
        Continue;
      end;
      try
        var Kind := Event.S['event'];
        if Kind = 'ready' then
        begin
          for var I := 0 to High(Files) do
            Link.Send(JsonObjectOf(['cmd', 'break', 'file', ExtractFileName(Files[I]), 'line', Lines[I]]));
          RunOn;
        end
        else if Kind = 'breakpoint' then
        begin
          { one without code has no line of its own: the one asked for }
          var Line := Event.I['line'];
          if not Event.B['verified'] and (Breakpoints.Count <= High(Lines)) then
            Line := Lines[Breakpoints.Count];
          Breakpoints.Add(JsonObjectOf(['file', Event.S['file'], 'line', Line, 'verified', Event.B['verified']]));
        end
        else if Kind = 'output' then
          { OutputDebugString apart from what the program writes: Windows' own libraries say much there }
          if Event.Contains('debugString') then
            DebugStrings.Add(Event.S['text'].TrimRight)
          else
            Output := Output + Event.S['text']
        else if Kind = 'error' then
          Errors.Add(Event.S['message'])
        else if Kind = 'exception' then
        begin
          ExceptionClass := Event.S['class'];
          ExceptionMessage := Event.S['message'];
          if ExceptionClass = '' then
            ExceptionClass := Event.S['code'];
        end
        else if Kind = 'stopped' then
        begin
          var Reason := Event.S['reason'];
          Stop := Stops.AddObject;
          Stop.S['reason'] := Reason;
          Stop.S['file'] := Event.S['file'];
          Stop.I['line'] := Event.I['line'];
          if Reason = 'exception' then
          begin
            Inc(Exceptions);
            Stop.S['class'] := ExceptionClass;
            Stop.S['message'] := ExceptionMessage;
          end
          else
            Inc(Hits);
          Link.Send(JsonObjectOf(['cmd', 'stack']));
          Link.Send(JsonObjectOf(['cmd', 'locals', 'frame', 0]));
          for var I := 0 to High(ARequest.Evals) do
            Link.Send(JsonObjectOf(['cmd', 'eval', 'expr', ARequest.Evals[I], 'frame', 0, 'id', IntToStr(I)]));
          Waited := 2 + Length(ARequest.Evals);
        end
        else if (Kind = 'stack') and Assigned(Stop) then
        begin
          Stop.A['stack'] := Event.A['frames'].Clone;
          { an exception is raised inside the run-time library: its place is the first frame outside it }
          if Stop.S['file'] = '' then
            for var I := 0 to Stop.A['stack'].Count - 1 do
            begin
              var Frame := Stop.A['stack'].O[I];
              if Frame.B['known'] and not Frame.S['routine'].StartsWith('system.', True) and
                not Frame.S['routine'].StartsWith('sysutils.', True) then
              begin
                Stop.S['file'] := Frame.S['file'];
                Stop.I['line'] := Frame.I['line'];
                Break;
              end;
            end;
          Dec(Waited);
        end
        else if (Kind = 'locals') and Assigned(Stop) then
        begin
          Stop.A['locals'] := Event.A['variables'].Clone;
          Dec(Waited);
        end
        else if (Kind = 'value') and Assigned(Stop) then
        begin
          var Value := Stop.A['values'].AddObject;
          Value.S['expr'] := Event.S['expr'];
          Value.B['ok'] := Event.B['ok'];
          if Event.B['ok'] then
            Value.S['value'] := Event.S['value']
          else
            Value.S['error'] := Event.S['error'];
          Dec(Waited);
        end
        else if Kind = 'exited' then
        begin
          if not Ended and not TimedOut then
            Result.I['exitCode'] := Event.I['code'];
          Done := True;
        end;
        { everything of this stop is here: run on, or end it }
        if Assigned(Stop) and (Waited = 0) then
        begin
          Stop := nil;
          if (Hits >= ARequest.Hits) and (Length(Files) > 0) or (Exceptions >= MostExceptions) then
          begin
            Ended := True;
            Link.Send(JsonObjectOf(['cmd', 'stop']));
          end
          else
            RunOn;
        end;
      finally
        Event.Free;
      end;
    end;
  finally
    Link.Free;
  end;
  Result.S['output'] := Output;
  Result.B['ended'] := Ended;
  Result.B['timedOut'] := TimedOut;
end;

function DebugText(const AResult: TJsonObject): string;
begin
  var Text := autofree TStringList.Create;
  for var I := 0 to AResult.A['breakpoints'].Count - 1 do
  begin
    var Item := AResult.A['breakpoints'].O[I];
    if not Item.B['verified'] then
      Text.Add(Format('no code at %s:%d', [Item.S['file'], Item.I['line']]));
  end;
  for var I := 0 to AResult.A['stops'].Count - 1 do
  begin
    var Stop := AResult.A['stops'].O[I];
    Text.Add(Format('stopped (%s) at %s:%d', [Stop.S['reason'], ExtractFileName(Stop.S['file']), Stop.I['line']]));
    if Stop.S['reason'] = 'exception' then
      Text.Add('  ' + Stop.S['class'] + ': ' + Stop.S['message']);
    for var J := 0 to Stop.A['stack'].Count - 1 do
    begin
      var Frame := Stop.A['stack'].O[J];
      if Frame.B['known'] then
        Text.Add(Format('  #%d %s (%s:%d)', [J, Frame.S['routine'], ExtractFileName(Frame.S['file']), Frame.I['line']]));
    end;
    for var J := 0 to Stop.A['locals'].Count - 1 do
    begin
      var Local := Stop.A['locals'].O[J];
      Text.Add('  ' + Local.S['name'] + ': ' + Local.S['type'] + ' = ' + Local.S['value']);
    end;
    for var J := 0 to Stop.A['values'].Count - 1 do
    begin
      var Value := Stop.A['values'].O[J];
      Text.Add('  ' + Value.S['expr'] + ' -> ' + (if Value.B['ok'] then Value.S['value'] else Value.S['error']));
    end;
  end;
  for var I := 0 to AResult.A['errors'].Count - 1 do
    Text.Add('error: ' + AResult.A['errors'].S[I]);
  for var I := 0 to AResult.A['debugStrings'].Count - 1 do
  begin
    var Said := AResult.A['debugStrings'].S[I];
    if not Said.Contains('.dll!') and not Said.TrimLeft.StartsWith('CallContext:') then
      Text.Add('debug string: ' + Said);
  end;
  if AResult.S['output'] <> '' then
    Text.Add('program output:' + sLineBreak + AResult.S['output'].TrimRight);
  if AResult.B['timedOut'] then
    Text.Add('the time ran out: the program was ended')
  else if AResult.B['ended'] then
    Text.Add('the program was ended after its stops')
  else if AResult.Contains('exitCode') then
    Text.Add('exit code ' + IntToStr(AResult.I['exitCode']));
  Result := Text.Text.TrimRight;
end;

end.
