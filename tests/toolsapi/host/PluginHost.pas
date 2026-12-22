program PluginHost;

{ PluginHost <plugin.dll>: an IDE's side of Ide.ToolsApi, checked - load the plugin, its command (title in the
  language, the IDE's command it calls back, its error), its menu item and message, the services (each method its
  command, optional arguments left out), its notifier, a library that is no plugin refused; unload it and its
  commands and notifier go. One line per check, "ok" or "FAIL". }

{$APPTYPE CONSOLE}

uses
  SysUtils, Classes, System.Json, Ide.ToolsApi, Vcl.Commands, Vcl.Events, Vcl.IdeServices;

var
  Failed: Integer;
  Messages, Menus: TStringList;

procedure Check(AOk: Boolean; const AName, ADetail: string);
begin
  WriteLn(if AOk then 'ok   ' else 'FAIL ', AName, ': ', ADetail);
  Flush(Output);
  if not AOk then
    Inc(Failed);
end;

begin
  Messages := TStringList.Create;
  Menus := TStringList.Create;
  IdeLanguage := function: string begin Result := 'ko'; end;
  RegisterCommand('menu.addItem', function: string begin Result := 'Add'; end,
    procedure(ACall: TCommandCall) begin Menus.Add(ACall.ArgText('menu') + '=' + ACall.ArgText('command')); end);
  RegisterCommand('menu.addContextItem', function: string begin Result := 'Add'; end,
    procedure(ACall: TCommandCall) begin Menus.Add(ACall.ArgText('context') + ':' + ACall.ArgText('command')); end);
  RegisterCommand('ide.state', function: string begin Result := 'State'; end,
    procedure(ACall: TCommandCall) begin ACall.Result := 'pong'; end);

  RegisterCommand('messages.add', function: string begin Result := 'Add'; end,
    procedure(ACall: TCommandCall) begin Messages.Add(ACall.ArgText('text')); end);

  { the IDE commands the services stand on (as the IDE registers them) }
  var Inserted := '';
  RegisterCommand('editor.insertText', function: string begin Result := 'Insert'; end,
    procedure(ACall: TCommandCall)
    begin
      Inserted := Inserted + ACall.Args.ToJSON(True) + ' ';
      ACall.ResultDoc := JsonObjectOf(['line', 1]);
    end);
  var EditorText := 'unit a;';
  RegisterCommand('editor.text', function: string begin Result := 'Text'; end,
    procedure(ACall: TCommandCall) begin ACall.ResultDoc := JsonObjectOf(['text', EditorText]); end);
  RegisterCommand('editor.setText', function: string begin Result := 'Set text'; end,
    procedure(ACall: TCommandCall) begin EditorText := ACall.ArgText('text'); end);
  RegisterCommand('ide.build', function: string begin Result := 'Build'; end,
    procedure(ACall: TCommandCall) begin ACall.ResultDoc := JsonObjectOf(['ok', True, 'diagnostics', JsonArrayOf([])]); end);

  var Caption := '';
  RegisterCommand('designer.add', function: string begin Result := 'Add'; end,
    procedure(ACall: TCommandCall) begin ACall.Result := 'Label1'; end);
  RegisterCommand('designer.setProperty', function: string begin Result := 'Set'; end,
    procedure(ACall: TCommandCall) begin Caption := ACall.ArgText('component') + '.' + ACall.ArgText('property') + '=' + ACall.ArgText('value'); end);
  RegisterCommand('designer.formText', function: string begin Result := 'Text'; end,
    procedure(ACall: TCommandCall) begin ACall.Result := Caption; end);

  var Refused := '';
  try
    LoadIdePlugin('kernel32.dll');
  except
    on E: Exception do
      Refused := E.Message;
  end;
  Check(Pos('not an IDE plugin', Refused) > 0, 'load: a library that is no plugin is refused', Refused);

  var Module := LoadIdePlugin(ParamStr(1));
  var Greet := FindCommand('hello.greet');
  Check(Assigned(Greet) and (Greet.Caption = '인사') and (Greet.Shortcut = 'Ctrl+Alt+H'), 'register: the command, its title in the language',
    if Assigned(Greet) then Greet.Caption else 'none');
  Check((Menus.CommaText = 'tools=hello.greet,editor:hello.upper') and (Messages.Count = 1) and (Pos('API ' + IntToStr(IdeApiVersion) + ')', Messages[0]) > 0),
    'register: menu items and a message', Menus.CommaText + ' / ' + Messages.Text.Trim);
  var Answer := ExecuteCommand('hello.greet', '{"name":"한글"}');
  Check((Pos('"name":"한글"', Answer) > 0) and (Pos('"host":"pong"', Answer) > 0) and (Pos('"language":"ko"', Answer) > 0),
    'run: arguments in, the IDE called back, a result out', Answer);
  var Error := '';
  try
    ExecuteCommand('hello.fail');
  except
    on E: Exception do
      Error := E.Message;
  end;
  Check(Error <> '', 'run: a plugin''s failure is the command''s error', Error);
  var Upper := ExecuteCommand('hello.upper');
  Check((EditorText = 'UNIT A;') and (Upper = '{"ok":true,"diagnostics":[]}'), 'services: editor text and a build', EditorText + ' ' + Upper);
  var Designed := ExecuteCommand('hello.design');
  Check(Designed = '{"name":"Label1","formText":"Label1.Caption=플러그인"}', 'services: the form editor', Designed);
  var InsertAnswer := ExecuteCommand('hello.insert');
  Check((Inserted = '{"path":"a.pas","line":2,"column":3,"text":"x"} {"text":"y"} ') and (InsertAnswer = '{"line":1}'),
    'services: arguments in order, the optional ones left out, the result', Inserted + InsertAnswer);
  PublishEvent('module.saved', '{"path":"a.pas"}');
  PublishEvent('build.finished', '{}');
  var Heard := ExecuteCommand('hello.heard');
  Check(Heard = '"module.saved "', 'notifier: the events it asked for', Heard);
  var Shown, Other: string;
  var Visualized := PluginVisualizedValue('tpoint', '(X:1; Y:2)', Shown);
  Check(Visualized and (Shown = 'point (X:1; Y:2)') and not PluginVisualizedValue('TRect', '()', Other),
    'visualizer: its types shown its way, the others not', Shown);
  var Completed := string.Join(' ', PluginCompletions('a.HELLO', 3, 1, 'he'));
  var Hovered := string.Join(' ', PluginHover('a.hello', 1, 1, 'word'));
  var Problems := string.Join(' ', PluginDiagnostics('a.hello', 'good' + #10 + 'so bad'));
  Check((Completed = '[{"text":"hello","description":"greeting"},{"text":"help","description":"line 3"}]') and
    (Hovered = 'hello: word') and (Pos('"line":2,"column":4', Problems) > 0) and
    (Length(PluginHover('a.pas', 1, 1, 'x')) = 0), 'insight provider: its files'' completions, hint, problems', Completed);
  var Failures := '';
  var FailureListener := AddEventListener('plugin.providerFailed',
    procedure(const AName, ADataJson: string) begin Failures := Failures + ADataJson; end, nil);
  var BoomFirst := Length(PluginHover('b.boom', 1, 1, 'x'));
  var BoomGone := not HasInsightProvider('b.boom');
  RemoveEventListener(FailureListener);
  Check((BoomFirst = 0) and BoomGone and (Pos('boom', Failures) > 0), 'insight provider: one that fails is turned off',
    Failures);
  Check(Pos('"id":"hello.greet"', CommandsJson) > 0, 'list: the plugin''s commands are the IDE''s', '');
  UnloadIdePlugin(Module);
  { its notifier gone with it: an event now reaches no freed code }
  PublishEvent('module.saved', '{}');
  var AfterUnload: string;
  Check(not PluginVisualizedValue('TPoint', '()', AfterUnload) and not HasInsightProvider('a.hello'),
    'unload: its visualizer and providers go', AfterUnload);
  Check((FindCommand('hello.greet') = nil) and (FindCommand('hello.upper') = nil) and (FindCommand('hello.fail') = nil) and (FindCommand('ide.state') <> nil),
    'unload: its commands go, the IDE''s stay', '');
  ExitCode := if Failed > 0 then 1 else 0;
end.