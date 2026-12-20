unit IdeDebugApi;

{ The open API's third stage (ToolsAPI v2): the debugger - start (the project built for debugging and run under
  lumidbg), continue, pause, step (into, over, out), run to a line, stop; source breakpoints by file and line
  (set, taken away, on or off, a condition); the call stack, the threads, the locals - commands (api\debug.json),
  the plugins' IDebuggerServices on them. What the program does comes as events: debug.started, debug.paused
  (file, line, reason), debug.resumed, debug.exception, debug.output, debug.moduleLoaded, debug.thread,
  debug.ended. The stack and the locals are asked for at each stop: read them after debug.paused (they follow it
  within a moment). }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms;
{$ENDREGION}

type
  TIdeDebugApi = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    procedure RegisterCommands;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, System.DateUtils, System.Json, Vcl.Commands, System.Lang, IdeTypes, IdeStrings, IdeMenus,
  IdeDebugger, IdeShell;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeDebugApiShell = class helper for TIdeDebugApi
    function Shell: TIdeShell; inline;
  end;

function TIdeDebugApiShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeDebugApi.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

{ a breakpoint key ("file|line", the file lower case) as a JSON object }
function BreakpointDoc(ADebugger: TIdeDebugger; const AKey: string): TJsonObject;
begin
  var Bar := LastDelimiter('|', AKey);
  Result := JsonObjectOf(['file', Copy(AKey, 1, Bar - 1), 'line', StrToIntDef(Copy(AKey, Bar + 1, MaxInt), 0),
    'enabled', ADebugger.BreakpointEnabled(AKey), 'condition', ADebugger.BreakpointConditions.Values[AKey]]);
end;

procedure TIdeDebugApi.RegisterCommands;
begin
  var Shell := Self.Shell;
  var Debugger := Shell.Debugging;

  var Paused := procedure
    begin
      if not (Debugger.DebugRunning and Debugger.DebugPaused) then
        raise Exception.Create('no program paused in the debugger');
    end;

  RegisterCommand('debug.start', function: string begin Result := 'Start debugging'; end,
    procedure(ACall: TCommandCall)
    begin
      if Debugger.DebugRunning then
        raise Exception.Create('a program is being debugged already');
      Debugger.DebugRun;
      ACall.Result := Debugger.DebugRunning;
    end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.continue', function: string begin Result := 'Continue'; end,
    procedure(ACall: TCommandCall)
    begin
      Paused();
      Debugger.DebugRun;
    end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.pause', function: string begin Result := 'Pause'; end,
    procedure(ACall: TCommandCall)
    begin
      if not Debugger.DebugRunning or Debugger.DebugPaused then
        raise Exception.Create('no program running in the debugger');
      Debugger.DebugSend('{"cmd":"pause"}');
    end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.step', function: string begin Result := 'Step'; end,
    procedure(ACall: TCommandCall)
    begin
      Paused();
      var Kind := ACall.ArgText('kind', 'over');
      if Kind = 'out' then
      begin
        Debugger.DebugPaused := False;
        Debugger.ExecutionFile := '';
        Debugger.DebugSend('{"cmd":"out"}');
      end
      else if (Kind = 'into') or (Kind = 'over') then
        Debugger.DebugStep(Kind = 'into')
      else
        raise Exception.Create('kind: into, over or out');
    end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.runTo', function: string begin Result := 'Run to a line'; end,
    procedure(ACall: TCommandCall)
    begin
      Paused();
      Debugger.DebugPaused := False;
      Debugger.ExecutionFile := '';
      Debugger.DebugSend('{"cmd":"runto","file":' + JsonValueText(ExtractFileName(ACall.ArgText('path'))) +
        ',"line":' + IntToStr(ACall.ArgInt('line', 1)) + '}');
    end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.stop', function: string begin Result := 'Stop debugging'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.Result := Debugger.DebugRunning;
      Debugger.DebugStop;
    end, 'debug', '', '', '', Shell);

  RegisterCommand('debug.breakpoints', function: string begin Result := 'Breakpoints'; end,
    procedure(ACall: TCommandCall)
    begin
      var Points := TJsonArray.Create;
      for var Key in Debugger.DebugBreakpoints do
        Points.Add(BreakpointDoc(Debugger, Key));
      ACall.ResultDoc := JsonObjectOf(['breakpoints', Points]);
    end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.setBreakpoint', function: string begin Result := 'Set a breakpoint'; end,
    procedure(ACall: TCommandCall)
    begin
      var Path := ExpandFileName(ACall.ArgText('path'));
      if not FileExists(Path) then
        raise Exception.Create('no such file: ' + Path);
      Debugger.SetBreakpoint(Path, ACall.ArgInt('line', 1), True, ACall.ArgText('condition'));
      var Key := LowerCase(Path) + '|' + IntToStr(ACall.ArgInt('line', 1));
      if ACall.HasArg('enabled') then
        Debugger.SetBreakpointEnabled(Key, not SameText(ACall.ArgText('enabled'), 'false'));
      ACall.ResultDoc := BreakpointDoc(Debugger, Key);
    end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.removeBreakpoint', function: string begin Result := 'Remove a breakpoint'; end,
    procedure(ACall: TCommandCall)
    begin
      var Path := ExpandFileName(ACall.ArgText('path'));
      var Had := Debugger.HasBreakpoint(Path, ACall.ArgInt('line', 1));
      Debugger.SetBreakpoint(Path, ACall.ArgInt('line', 1), False);
      ACall.Result := Had;
    end, 'debug', '', '', '', Shell);

  RegisterCommand('debug.callStack', function: string begin Result := 'Call stack'; end,
    procedure(ACall: TCommandCall)
    begin
      Paused();
      var Frames := TJsonArray.Create;
      for var Index := 0 to Debugger.CallStack.Items.Count - 1 do
      begin
        var Place: TCodePlace := Default(TCodePlace);
        if Index <= High(Debugger.CallStackPlaces) then
          Place := Debugger.CallStackPlaces[Index];
        Frames.Add(JsonObjectOf(['frame', Index, 'text', Debugger.CallStack.Items[Index].Caption, 'file', Place.FileName,
          'line', Place.Line]));
      end;
      ACall.ResultDoc := JsonObjectOf(['frames', Frames, 'current', Debugger.DebugFrame]);
    end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.threads', function: string begin Result := 'Threads'; end,
    procedure(ACall: TCommandCall)
    begin
      var Threads := TJsonArray.Create;
      for var Index := 0 to Debugger.ThreadList.Items.Count - 1 do
        Threads.Add(Debugger.ThreadList.Items[Index].Caption);
      ACall.ResultDoc := JsonObjectOf(['threads', Threads]);
    end, 'debug', '', '', '', Shell);
  { the project's exception rules (.lumi debug.json): not to stop at a class, a message, or both }
  RegisterCommand('debug.exceptionRules', function: string begin Result := SRes(@SExceptionRules); end,
    procedure(ACall: TCommandCall)
    begin
      if Shell.FFolder = '' then
        raise Exception.Create('no project open');
      var Rules := TJsonArray.Create;
      for var Rule in ProjectExceptionRules(Shell.FFolder) do
        Rules.Add(JsonObjectOf(['class', Rule.ClassName, 'message', Rule.Message]));
      ACall.ResultDoc := JsonObjectOf(['rules', Rules]);
    end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.ignoreException', function: string begin Result := SRes(@SExceptionIgnoreType); end,
    procedure(ACall: TCommandCall)
    begin
      if Shell.FFolder = '' then
        raise Exception.Create('no project open');
      var Rule: TExceptionRule;
      Rule.ClassName := ACall.ArgText('class');
      Rule.Message := ACall.ArgText('message');
      if (Rule.ClassName = '') and (Rule.Message = '') then
        raise Exception.Create('a class, a message pattern or both');
      AddExceptionRule(Shell.FFolder, Rule);
      ACall.Result := True;
    end, 'debug', '', '', '', Shell);
  { the program's log (TLogRelay): the entries from since on, a level and up, a tag, a text in them }
  RegisterCommand('debug.log', function: string begin Result := PlainCaption(SRes(@SCmdViewDebugProgramLog)); end,
    procedure(ACall: TCommandCall)
    begin
      Shell.ProgramLog.TakePending;
      var Entries := Shell.ProgramLog.Entries;
      var MinLevel := ACall.ArgInt('level', 0);
      var Tag := ACall.ArgText('tag');
      var Contains := ACall.ArgText('text');
      var List := TJsonArray.Create;
      for var Index := Max(0, ACall.ArgInt('since', 0)) to Entries.Count - 1 do
      begin
        var Entry := Entries[Index];
        if (Ord(Entry.Level) < MinLevel) or ((Tag <> '') and not SameText(Entry.Tag, Tag)) or
          ((Contains <> '') and not Entry.Text.Contains(Contains)) then
          Continue;
        var Item := JsonObjectOf(['index', Index, 'time', DateToISO8601(Entry.Timestamp, False), 'level', Ord(Entry.Level),
          'tag', Entry.Tag, 'text', Entry.Text]);
        if Entry.Detail <> '' then
        begin
          Item.S['detail'] := Entry.Detail;
          Item.S['detailType'] := Entry.DetailType;
        end;
        List.Add(Item);
      end;
      ACall.ResultDoc := JsonObjectOf(['entries', List, 'count', Entries.Count, 'pipe', Shell.ProgramLog.PipeName]);
    end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.logClear', function: string begin Result := 'Clear the program log'; end,
    procedure(ACall: TCommandCall) begin Shell.ProgramLog.Clear; end, 'debug', '', '', '', Shell);
  RegisterCommand('debug.locals', function: string begin Result := 'Local variables'; end,
    procedure(ACall: TCommandCall)
    begin
      Paused();
      var Locals := TJsonArray.Create;
      for var Index := 0 to Debugger.LocalVariables.RootNodes.Count - 1 do
      begin
        var Text := Debugger.LocalVariables.RootNodes[Index].Text;
        var Equals := Pos(' = ', Text);
        Locals.Add(JsonObjectOf(['name', if Equals > 0 then Copy(Text, 1, Equals - 1) else Text, 'value',
          if Equals > 0 then Copy(Text, Equals + 3, MaxInt) else '']));
      end;
      ACall.ResultDoc := JsonObjectOf(['locals', Locals]);
    end, 'debug', '', '', '', Shell);
end;

end.
