unit IdeAssistant;

{ View > AI Assistant: the agent CLI in a terminal panel of its own, the IDE its MCP server (lumi mcp --pid). The CLI
  is the terminal's process, so the terminal alive means the agent is up. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, Vcl.WinForms, Vcl.Terminal;
{$ENDREGION}

type
  TIdeAssistant = class
  private
    FConfigFile: string;
    function WriteConfig: string;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    { owned by the main window }
    Terminal: TTerminal;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { deletes this IDE's MCP configuration }
    destructor Destroy; override;
    { brings the panel forward and starts the agent unless it is up }
    procedure Start;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.Json, System.Lang, Winapi.Windows, IdeShell, IdeStrings, IdeFiles, IdeToolPaths;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeAssistantShell = class helper for TIdeAssistant
    function Shell: TIdeShell; inline;
  end;

function TIdeAssistantShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeAssistant.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  Terminal := TTerminal.Create(Shell);
end;

destructor TIdeAssistant.Destroy;
begin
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

procedure TIdeAssistant.Start;
begin
  Shell.ShowBottomPanel('assistant');
  if Terminal.IsAlive then
    Exit;
  try
    var ConfigFile := WriteConfig;
    { (the last run's session, whose end may not be told yet) }
    Terminal.Stop(0);
    Terminal.ShellPath := GetEnvironmentVariable('ComSpec');
    { through cmd: a CLI installed as a .cmd runs too; /s takes off the outer quotes and keeps the rest }
    Terminal.ShellArgs := '/s /c "claude --mcp-config "' + ConfigFile + '""';
    Terminal.WorkingDir := Shell.FFolder;
    Terminal.Start;
  except
    on E: Exception do
      Shell.Log(SRes(@SLogTerminalMissing), okWarning);
  end;
end;

end.
