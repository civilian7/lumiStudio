program AppTest;

{ The application services, driven by run_tests.py: folders, settings
  (layers, attributes, migration, secrets, outside changes), the command
  line, remembered window state, instances and elevated tasks.

    AppTest <command> [options] --output result.txt

  Every result is a "name=value" line in the output file. }

{$APPTYPE GUI}

uses
  SysUtils, Classes, Types, TypInfo, Win32.UI.WindowsAndMessaging,
  System.AppInfo, System.Settings, System.CommandLine, Vcl.Base.Forms,
  { with a control's theme linked in, Title and Company are still free to set (it reads no setting as it starts) }
  Vcl.Themes,
  { after Vcl.Base.Forms: its finalization comes first }
  ExitOrderProbe;

type
  TTestMode = (tmFast, tmThorough);

  { no constructor of its own: the auto-property default still applies }
  TWindowSettings = class(TPersistent)
  published
    property Width: Integer = 800;
  end;

  [Persistent('settings', 2)]
  TTestSettings = class(TPersistent)
  public
    constructor Create;
    destructor Destroy; override;
  published
    [Persistent('server_url')]
    property ServerUrl: string = 'https://localhost';
    property PageSize: Integer = 50;
    property Dark: Boolean;
    property Ratio: Double = 1.5;
    property Mode: TTestMode = tmFast;
    property Greeting: string = '안녕하세요';
    [Transient]
    property LastError: string;
    [Secret]
    property ApiToken: string;
    property Window: TWindowSettings; readonly;
  end;

  [Description('Exercises the application services.')]
  TTestOptions = class(TPersistent)
  public
    constructor Create;
    destructor Destroy; override;
  published
    [Required, Arguments('COMMAND', 'What to test, then its arguments')]
    property Commands: TStrings; readonly;
    [Option('o', 'output', 'Write the results to FILE', 'FILE')]
    property Output: string;
    [Option('v', '', 'More output')]
    property Verbose: Boolean;
    [Option('n', 'max', 'How many copies may run (instance)')]
    property Max: Integer = 1;
    property WaitMs: Integer = 0;
    property Mode: TTestMode = tmFast;
    [Option('I', 'include', 'A file to include')]
    property Includes: TStrings; readonly;
  end;

  TStateForm = class(TForm);

  { events are methods: small objects hold the handlers }
  TChangeHook = class
    Count: Integer;
    procedure Changed(Sender: TObject);
  end;


procedure TChangeHook.Changed(Sender: TObject);
begin
  Count += 1;
end;

constructor TTestSettings.Create;
begin
  inherited Create;
  FWindow := TWindowSettings.Create;
end;

destructor TTestSettings.Destroy;
begin
  FWindow.Free;
  inherited Destroy;
end;

constructor TTestOptions.Create;
begin
  inherited Create;
  FCommands := TStringList.Create;
  FIncludes := TStringList.Create;
end;

destructor TTestOptions.Destroy;
begin
  FIncludes.Free;
  FCommands.Free;
  inherited Destroy;
end;

var
  Options: TTestOptions;
  Results: TStringList;

procedure Put(const AName, AValue: string);
begin
  Results.Add($'{AName}={AValue}');
end;

function Text(AValue: Boolean): string;
begin
  Result := if AValue then 'True' else 'False';
end;

{ the command's arguments: Commands after the command itself }
function CommandArgs: TStringArray;
begin
  Result := nil;
  for var Index := 1 to Options.Commands.Count - 1 do
    Result += [Options.Commands[Index]];
end;

procedure TestPaths;
begin
  var Paths := Application.Paths;
  Put('config', Paths.Config);
  Put('data', Paths.Data);
  Put('cache', Paths.Cache);
  Put('logs', Paths.Logs);
  Put('machine', Paths.Machine);
  Put('documents', Paths.Documents);
  Put('root', Paths.Root);
  Put('appid', Application.AppUserModelID);
  Put('elevated', Text(Application.IsElevated));
end;

{ System.AppInfo is what Application shows: the same identity and folders for code below the screen }
procedure TestAppInfo;
begin
  Put('same', Text((TAppInfo.Paths = Application.Paths) and (TAppInfo.Title = Application.Title)
    and (TAppInfo.Company = Application.Company)));
  Put('resources', TAppInfo.Paths.Resources);
  Put('portable', Text(TAppInfo.Paths.Portable));
  Put('config', TAppInfo.Paths.Config);
  { the title the build put in (app.lumiproj "title"), through SysUtils.LoadStr }
  Put('resource-title', LoadStr(TAppInfo.TitleResource));
  { a new name: the folders follow it }
  TAppInfo.Title := 'Renamed';
  Put('renamed', TAppInfo.Paths.Config);
  { once settings live in those folders, Application refuses a new name (only in a test folder: the user's
    own AppData is never written) }
  if TAppInfo.Paths.Root <> '' then
  begin
    Application.Config.WriteString('Probe', 'x');
    try
      Application.Title := 'Again';
      Put('refused', 'False');
    except
      on EInvalidOperation do
        Put('refused', 'True');
    end;
  end;
end;

{ Application.Config: values by name without a class; 'write' stores, 'read' (another run) finds them }
procedure TestConfig(const ACommand: string);
begin
  var Config := Application.Config;
  if ACommand = 'config-write' then
  begin
    Config.WriteString('Server.Url', 'https://x.example/한글');
    Config.WriteInteger('Server.Port', 8443);
    Config.WriteBool('Window.Maximized', True);
    Config.WriteFloat('Ratio', 1.5);
    Config.WriteString('Gone', 'x');
    Config.Delete('Gone');
  end;
  Put('url', Config.ReadString('Server.Url', 'none'));
  Put('port', IntToStr(Config.ReadInteger('Server.Port', -1)));
  Put('maximized', Text(Config.ReadBool('Window.Maximized', False)));
  Put('ratio', Text(Config.ReadFloat('Ratio', 0) = 1.5));
  Put('missing', Config.ReadString('No.Such', 'default'));
  Put('wrongtype', IntToStr(Config.ReadInteger('Server.Url', 7)));
  Put('gone', Text(Config.Has('Gone')));
  Put('names', string.Join('|', Config.Names('Server')));
  Put('file', Config.FileName);
  Put('exename', Application.ExeName);
  Put('exepath', Application.ExePath);
  Put('full', Application.FullPath('..\x\y.db'));
  Put('fullabs', Application.FullPath('C:\a\b.txt'));
end;

{ Application.Config.WriteObject / ReadObject: an object's settings as a group of the application's values }
procedure TestConfigObject(const ACommand: string);
begin
  var Settings := autofree TTestSettings.Create;
  var Config := Application.Config;
  if ACommand = 'config-object-write' then
  begin
    Settings.ServerUrl := 'https://obj.example';
    Settings.PageSize := 99;
    Settings.Mode := tmThorough;
    Settings.LastError := 'transient';
    Settings.ApiToken := 'secret';
    Settings.Window.Width := 1024;
    Config.WriteObject(Settings);
    Config.WriteObject('copy', Settings);
  end
  else
  begin
    var Problems := autofree TStringList.Create;
    Config.WriteString('settings.PageSize', 'not a number');
    Put('found', Text(Config.ReadObject(Settings, Problems)));
    var Other := autofree TTestSettings.Create;
    Put('none', Text(Config.ReadObject('absent', Other)));
    Put('problems', IntToStr(Problems.Count));
  end;
  Put('url', Settings.ServerUrl);
  Put('page', IntToStr(Settings.PageSize));
  Put('mode', if Settings.Mode = tmThorough then 'thorough' else 'fast');
  Put('width', IntToStr(Settings.Window.Width));
  Put('error', Settings.LastError);
  Put('token', Settings.ApiToken);
end;

procedure PutSettings(ASettings: TTestSettings; AStore: TSettingsStore);
begin
  Put('server_url', ASettings.ServerUrl);
  Put('page_size', IntToStr(ASettings.PageSize));
  Put('dark', Text(ASettings.Dark));
  Put('ratio', string(FloatToStr(ASettings.Ratio)));
  Put('mode', GetEnumName(TypeInfo(TTestMode), Ord(ASettings.Mode)));
  Put('greeting', ASettings.Greeting);
  Put('api_token', ASettings.ApiToken);
  Put('window_width', IntToStr(ASettings.Window.Width));
  Put('file', AStore.FileName);
  Put('problems', string.Join(' | ', AStore.Problems.ToStringArray));
end;

function LoadTestSettings(ASettings: TTestSettings): TSettingsStore;
begin
  Result := Application.LoadSettings(ASettings,
    procedure(AFromVersion: Integer; AValues: TFlatJson)
    begin
      { version 1 called it Size }
      if AFromVersion < 2 then
        AValues.Rename('Size', 'PageSize');
    end);
end;

procedure TestSettings(const ACommand: string);
begin
  var Settings := autofree TTestSettings.Create;
  var Store := LoadTestSettings(Settings);
  if ACommand = 'settings-save' then
  begin
    { Path=json ... then save }
    for var Assignment in CommandArgs do
    begin
      var Equals := Pos('=', Assignment);
      var Json := '{"' + Copy(Assignment, 1, Equals - 1).Replace('.', '":{"') + '":' + Copy(Assignment, Equals + 1, MaxInt) +
        string(StringOfChar('}', Copy(Assignment, 1, Equals - 1).CountChar('.') + 1));
      if not JsonToObject(Json, Settings, Store.Problems) then
        Put('set_failed', Assignment);
    end;
    Application.SaveSettings(Settings);
  end
  else if ACommand = 'settings-watch' then
  begin
    { someone else writes the user's file; the next activation notices }
    var Hook := autofree TChangeHook.Create;
    Store.OnChanged := Hook.Changed;
    Put('changed_before', Text(Store.CheckForChanges));
    WriteFileAtomic(Store.FileName, CommandArgs[0]);
    Application.CheckSettingsChanged;
    Put('changed_after', Text(Hook.Count > 0));
  end
  else if ACommand = 'settings-json' then
    Put('json', ObjectToJson(Settings).Replace(LineEnding, ' '));
  PutSettings(Settings, Store);
end;

procedure TestSecrets;
begin
  var Secrets := Application.Secrets;
  Secrets.Write('test-key', '비밀 value');
  Put('read', if Secrets.Read('test-key', var Value) then Value else '<none>');
  Secrets.Delete('test-key');
  Put('after_delete', if Secrets.Read('test-key', var Gone) then Gone else '<none>');
end;

procedure TestParse;
begin
  Put('output', Options.Output);
  Put('verbose', Text(Options.Verbose));
  Put('max', IntToStr(Options.Max));
  Put('wait_ms', IntToStr(Options.WaitMs));
  Put('mode', GetEnumName(TypeInfo(TTestMode), Ord(Options.Mode)));
  Put('includes', string.Join('|', Options.Includes.ToStringArray));
  Put('commands', string.Join('|', Options.Commands.ToStringArray));
  Put('split', string.Join('|', TCommandLine.SplitArgs('a "b c" d\"e "f\\" g\\h')));
end;

function NormalBounds(AForm: TForm): TRect;
var
  Placement: WINDOWPLACEMENT;
begin
  FillChar(Placement, SizeOf(Placement), 0);
  Placement.length := SizeOf(Placement);
  GetWindowPlacement(AForm.Handle, Placement);
  Result := Placement.rcNormalPosition;
end;

procedure PlaceHidden(AForm: TForm; const ABounds: TRect);
var
  Placement: WINDOWPLACEMENT;
begin
  FillChar(Placement, SizeOf(Placement), 0);
  Placement.length := SizeOf(Placement);
  GetWindowPlacement(AForm.Handle, Placement);
  Placement.showCmd := Cardinal(SW_HIDE);
  Placement.rcNormalPosition := ABounds;
  SetWindowPlacement(AForm.Handle, Placement);
end;

function BoundsText(const ABounds: TRect): string;
begin
  Result := $'{ABounds.Left},{ABounds.Top},{ABounds.Right - ABounds.Left},{ABounds.Bottom - ABounds.Top}';
end;

procedure TestState;
begin
  { never shown: the test does not take the user's focus }
  var Form := TStateForm.Create(Application);
  Form.RememberState := True;
  Put('restore_without_state', Text(Form.RestoreState));
  Form.HandleNeeded;
  PlaceHidden(Form, Rect(120, 110, 120 + 640, 110 + 420));
  Form.SaveState;
  PlaceHidden(Form, Rect(300, 300, 500, 500));
  Put('restored', Text(Form.RestoreState));
  Put('bounds', BoundsText(NormalBounds(Form)));
  { a monitor that is gone: left where it is }
  var Gone: TWindowState;
  Gone.Left := -40000;
  Gone.Top := -40000;
  Gone.Width := 500;
  Gone.Height := 400;
  Gone.Dpi := 96;
  Gone.Maximized := False;
  WriteWindowState(Application.Paths, Form.StateKey, Gone);
  Put('restored_off_screen', Text(Form.RestoreState));
  Put('state_file', Application.Paths.Data + '\state.json');
end;

type
  TInstanceHook = class
    Received: string;
    procedure SecondInstance(Sender: TObject; const AArgs: TStringArray; const ADirectory: string);
  end;

procedure TInstanceHook.SecondInstance(Sender: TObject; const AArgs: TStringArray; const ADirectory: string);
begin
  Received := string.Join('|', AArgs) + ' in ' + ADirectory;
end;

begin
  Results := TStringList.Create;
  Options := TTestOptions.Create;
  try
    Application.Title := 'AppTest';
    Application.Company := 'Lumi Tests';
    Application.RegisterElevatedTask('echo',
      function(const AArgs: TStringArray): Integer
      begin
        WriteFileAtomic(AArgs[0], string.Join('|', Copy(AArgs, 1, MaxInt)));
        Result := Length(AArgs);
      end);
    Application.RegisterElevatedTask('fail',
      function(const AArgs: TStringArray): Integer
      begin
        Result := 1;
        raise Exception.Create('the task failed on purpose');
      end);
    Application.Initialize;
    if not Application.ParseCommandLine(Options) then
      Exit;
    var Command := Options.Commands[0];
    if Command = 'instance' then
    begin
      var Hook := autofree TInstanceHook.Create;
      Application.OnSecondInstance := Hook.SecondInstance;
      { a later start hands over here and ends }
      Application.MaxInstances := Options.Max;
      Results.Add('ready=true');
      Results.SaveToFile(Options.Output, TEncoding.UTF8);
      Application.PumpUntil(function: Boolean begin Result := Hook.Received <> ''; end, Options.WaitMs);
      Put('received', Hook.Received);
    end
    else if Command = 'paths' then
      TestPaths
    else if Command = 'appinfo' then
      TestAppInfo
    else if Command.StartsWith('config-object') then
      TestConfigObject(Command)
    else if Command.StartsWith('config-') then
      TestConfig(Command)
    else if Command.StartsWith('settings') then
      TestSettings(Command)
    else if Command = 'secrets' then
      TestSecrets
    else if Command = 'parse' then
      TestParse
    else if Command = 'state' then
      TestState
    else if Command = 'exitorder' then
      TExitProbe.Create(Application).ReportFile := Options.Output + '.exit'
    else
    begin
      Put('error', $'unknown command {Command}');
      ExitCode := 2;
    end;
    if Options.Output <> '' then
      Results.SaveToFile(Options.Output, TEncoding.UTF8);
  finally
    Options.Free;
    Results.Free;
  end;
end.
