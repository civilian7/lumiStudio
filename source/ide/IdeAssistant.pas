unit IdeAssistant;

{ View > AI Assistant: the agent CLI in a terminal panel of its own, the IDE its MCP server (lumi mcp --pid). The CLI
  is the terminal's process, so the terminal alive means the agent is up.
  "Send to AI Assistant" (editor, messages, form designer, debugger) puts one line that names the place into the
  agent's input, without Enter: the user sees what goes and sends it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms, Vcl.Terminal, Vcl.Timers;
{$ENDREGION}

type
  TIdeAssistant = class
  private
    FConfigFile: string;
    { text waiting for a just started agent to read its input }
    FPending: string;
    FStartedAt: UInt64;
    FTimer: TTimer;
    function WriteConfig: string;
    function Ready: Boolean;
    procedure TimerTick(ASender: TObject);
    procedure Deliver;
    procedure SaveIfModified(const AFileName: string);
    function PlaceName(const AFileName: string): string;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    { owned by the main window }
    Terminal: TTerminal;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { deletes this IDE's MCP configuration }
    destructor Destroy; override;
    { assistant.start, assistant.send, assistant.state }
    procedure RegisterCommands;
    { brings the panel forward and starts the agent unless it is up; False when it could not be started }
    function Start: Boolean;
    { AText into the agent's input, on one line and without Enter; the agent is started when it is not up }
    procedure Send(const AText: string);
    { the editor's selected lines, the caret's line without a selection }
    procedure SendSelection;
    { the Messages list's row }
    procedure SendDiagnostic(AIndex: Integer);
    { the form designer's selected components, the form without a selection }
    procedure SendDesignSelection;
    { where the debugged program stands: the Call Stack's chosen frame }
    procedure SendStopPlace;
    function CanSendStopPlace: Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.Json, System.Lang, Winapi.Windows, Vcl.Shell, Vcl.Commands, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.Types,
  IdeShell, IdeStrings, IdeFiles, IdeToolPaths, IdeTypes, IdeOptions, IdeFormDesigner, IdeReviewView;
{$ENDREGION}

const
  { how long a started agent gets before the text goes to it, when it does not ask for pasted text (bracketed paste)
    sooner }
  StartWait = 5000;

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeAssistantShell = class helper for TIdeAssistant
    function Shell: TIdeShell; inline;
  end;

function TIdeAssistantShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

{ without line ends and other control characters: nothing in a path or a compiler message may press Enter or end the
  terminal's bracketed paste }
function OneLine(const AText: string): string;
begin
  Result := AText;
  for var Index := 1 to Length(Result) do
    if (Result[Index] < ' ') or (Result[Index] >= #127) and (Result[Index] <= #159) or (Result[Index] = #$2028) or
      (Result[Index] = #$2029) then
      Result[Index] := ' ';
end;

constructor TIdeAssistant.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  Terminal := TTerminal.Create(Shell);
  FTimer := TTimer.Create(Shell);
  FTimer.Enabled := False;
  FTimer.Interval := 200;
  FTimer.OnTimer := TimerTick;
end;

destructor TIdeAssistant.Destroy;
begin
  FTimer.Enabled := False;
  FTimer.OnTimer := nil;
  if FConfigFile <> '' then
    System.SysUtils.DeleteFile(FConfigFile);
  inherited;
end;

{ lumi mcp bound to this IDE (its pid), one file per IDE: two IDEs do not take each other's place }
function TIdeAssistant.WriteConfig: string;
begin
  var Config := JsonObjectOf(['mcpServers', JsonObjectOf(['lumi', JsonObjectOf(['command', LumiExePath,
    'args', JsonArrayOf(['mcp', '--pid', IntToStr(GetCurrentProcessId)])])])]);
  try
    Result := ExtractFilePath(Shell.RecentFile) + 'mcp-' + IntToStr(GetCurrentProcessId) + '.json';
    ForceDirectories(ExtractFilePath(Result));
    WriteJsonFile(Result, Config);
  finally
    Config.Free;
  end;
  FConfigFile := Result;
end;

function TIdeAssistant.Start: Boolean;
begin
  Shell.ShowBottomPanel('assistant');
  if Terminal.IsAlive then
    Exit(True);
  Result := False;
  FPending := '';
  try
    var Command := Trim(OneLine(Shell.Options.AssistantCommand));
    if Command = '' then
      Command := DefaultAssistantCommand;
    Command := Command.Replace(McpPlaceholder, WriteConfig);
    { (the last run's session, whose end may not be told yet) }
    Terminal.Stop(0);
    Terminal.ShellPath := GetEnvironmentVariable('ComSpec');
    { through cmd: a CLI installed as a .cmd runs too; /s takes off the outer quotes and keeps the rest }
    Terminal.ShellArgs := '/s /c "' + Command + '"';
    Terminal.WorkingDir := Shell.FFolder;
    { what the agent changes is reviewed against the files as they are now }
    if Shell.FFolder <> '' then
      Shell.Review.Review.TryTakeBaseline;
    Terminal.Start;
    FStartedAt := GetTickCount64;
    Result := True;
  except
    on E: Exception do
      Shell.Log(SRes(@SLogTerminalMissing), okWarning);
  end;
end;

function TIdeAssistant.Ready: Boolean;
begin
  Result := (Terminal.ModeFlags and RATA_MODE_BRACKETED_PASTE <> 0) or (GetTickCount64 - FStartedAt >= StartWait);
end;

procedure TIdeAssistant.Send(const AText: string);
begin
  var Text := OneLine(AText);
  if (Text = '') or not Start then
    Exit;
  FPending := FPending + Text;
  if Ready then
    Deliver
  else
    FTimer.Enabled := True;
end;

procedure TIdeAssistant.Deliver;
begin
  FTimer.Enabled := False;
  var Text := FPending;
  FPending := '';
  Terminal.SendText(Text);
  if Terminal.CanFocus then
    Terminal.SetFocus;
end;

procedure TIdeAssistant.TimerTick(ASender: TObject);
begin
  if not Terminal.IsAlive then
  begin
    FTimer.Enabled := False;
    FPending := '';
  end
  else if Ready then
    Deliver;
end;

{ the agent reads the disk }
procedure TIdeAssistant.SaveIfModified(const AFileName: string);
begin
  var Editor := Shell.EditorForFile(AFileName);
  var Design := Shell.FormDesigner.ActiveDesign;
  var DesignChanged := Assigned(Design) and Design.Modified and
    SameText(ChangeFileExt(Design.FileName, ''), ChangeFileExt(AFileName, ''));
  if Assigned(Editor) and (Editor.Modified or DesignChanged) then
    ExecuteCommand('module.save', '{"path":' + JsonValueText(AFileName) + '}');
end;

{ the project's files by their paths in it (the agent runs there), with '/' }
function TIdeAssistant.PlaceName(const AFileName: string): string;
begin
  Result := ExpandFileName(AFileName);
  var Folder := IncludeTrailingPathDelimiter(Shell.FFolder);
  if (Shell.FFolder <> '') and Result.StartsWith(Folder, True) then
    Result := Copy(Result, Length(Folder) + 1, MaxInt);
  Result := Result.Replace('\', '/');
end;

procedure TIdeAssistant.SendSelection;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var FileName := Shell.ModuleApi.PathOf(Editor);
  SaveIfModified(FileName);
  var First := Editor.TextPosition.Line;
  var Last := First;
  if Editor.SelectionAvailable then
  begin
    First := Editor.SelectionStartPosition.Line;
    Last := Editor.SelectionEndPosition.Line;
    { a selection of whole lines ends before the next one's first character }
    if (Last > First) and (Editor.SelectionEndPosition.Char <= 1) then
      Dec(Last);
  end;
  var Lines := '#L' + IntToStr(First + 1);
  if Last > First then
    Lines := Lines + '-' + IntToStr(Last + 1);
  Send('@' + PlaceName(FileName) + Lines + ' ');
end;

procedure TIdeAssistant.SendDiagnostic(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(Shell.MessageArea.ErrorRows)) then
    Exit;
  var Diagnostic := Shell.MessageArea.ErrorRows[AIndex];
  var Place := '';
  if FileExists(Diagnostic.FileName) then
  begin
    SaveIfModified(Diagnostic.FileName);
    Place := '@' + PlaceName(Diagnostic.FileName);
    if Diagnostic.Line > 0 then
      Place := Place + '#L' + IntToStr(Diagnostic.Line);
    Place := Place + ' ';
  end;
  var Severity := if SameText(Diagnostic.Severity, 'error') then SRes(@SAssistantError)
    else if SameText(Diagnostic.Severity, 'warning') then SRes(@SAssistantWarning) else SRes(@SAssistantHint);
  if Diagnostic.Code <> '' then
    Severity := Severity + ' ' + Diagnostic.Code;
  Send(Place + Severity + ': ' + Diagnostic.Message + ' ');
end;

procedure TIdeAssistant.SendDesignSelection;
begin
  var Design := Shell.FormDesigner.ActiveDesign;
  if Design = nil then
    Exit;
  { (the form is saved with its unit) }
  SaveIfModified(ChangeFileExt(Design.FileName, '.pas'));
  var Place := '@' + PlaceName(Design.FileName);
  var Names := Shell.FormDesigner.SelectedNames;
  if Names <> nil then
    Place := SRes(@SAssistantOfForm, [Place, string.Join(', ', Names)]);
  Send(Place + ' ');
end;

function TIdeAssistant.CanSendStopPlace: Boolean;
begin
  Result := Shell.Debugging.DebugPaused and (Shell.Debugging.CallStackPlaces <> nil);
end;

procedure TIdeAssistant.SendStopPlace;
begin
  if not CanSendStopPlace then
    Exit;
  var Index := Shell.Debugging.CallStack.SelectedIndex;
  if (Index < 0) or (Index > High(Shell.Debugging.CallStackPlaces)) then
    Index := 0;
  var Place := Shell.Debugging.CallStackPlaces[Index];
  if not FileExists(Place.FileName) then
    Exit;
  Send(SRes(@SAssistantStopped, ['@' + PlaceName(Place.FileName) + '#L' + IntToStr(Place.Line)]) + ' ');
end;

procedure TIdeAssistant.RegisterCommands;
begin
  RegisterCommand('assistant.start', function: string begin Result := 'Start the AI assistant'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['running', Start]);
    end, 'view', '', '', '', Shell);
  RegisterCommand('assistant.send', function: string begin Result := 'Put text into the AI assistant''s input'; end,
    procedure(ACall: TCommandCall)
    begin
      Send(ACall.ArgText('text'));
    end, 'view', '', '', '', Shell);
  RegisterCommand('assistant.sendSelection', function: string begin Result := 'Send the selected lines to the AI assistant'; end,
    procedure(ACall: TCommandCall) begin SendSelection; end, 'view', '', '', '', Shell);
  RegisterCommand('assistant.sendMessage', function: string begin Result := 'Send a message of the list to the AI assistant'; end,
    procedure(ACall: TCommandCall)
    begin
      SendDiagnostic(ACall.ArgInt('index', Shell.MessageArea.Errors.SelectedIndex));
    end, 'view', '', '', '', Shell);
  RegisterCommand('assistant.sendDesign', function: string begin Result := 'Send the selected components to the AI assistant'; end,
    procedure(ACall: TCommandCall) begin SendDesignSelection; end, 'view', '', '', '', Shell);
  RegisterCommand('assistant.sendStop', function: string begin Result := 'Send where the program stands to the AI assistant'; end,
    procedure(ACall: TCommandCall) begin SendStopPlace; end, 'view', '', '', '', Shell);
  RegisterCommand('assistant.state', function: string begin Result := 'The AI assistant''s state'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['running', Terminal.IsAlive, 'pending', FPending <> '']);
    end, 'view', '', '', '', Shell);
end;

end.
