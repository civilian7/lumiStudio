program CommandsApp;

{ Vcl.Commands: register, run with JSON arguments, results, titles in the
  current language, shortcuts, enabled, owners, listeners, the list as JSON.
  One line per check, "ok" or "FAIL". }

{$APPTYPE CONSOLE}

uses
  SysUtils, Variants, System.Json, Vcl.Commands;

var
  Failed, Changes: Integer;
  Language: string = 'ko';
  CanPaste: Boolean;

procedure Check(AOk: Boolean; const AName, ADetail: string);
begin
  WriteLn(if AOk then 'ok   ' else 'FAIL ', AName, ': ', ADetail);
  if not AOk then
    Inc(Failed);
end;

procedure CountChange;
begin
  Inc(Changes);
end;

function Raises(const AId, AArgs: string): string;
begin
  Result := '';
  try
    ExecuteCommand(AId, AArgs);
  except
    on E: ECommandError do
      Result := E.Message;
  end;
end;

begin
  AddCommandsListener(CountChange);
  var Saved := '';
  var Package: Pointer := Pointer(42);
  RegisterCommand('file.save', function: string begin Result := if Language = 'ko' then '저장' else 'Save'; end,
    procedure(ACall: TCommandCall) begin Saved := ACall.ArgText('path', '(active)'); end, 'file', 'Ctrl+S', 'file-save');
  RegisterCommand('math.add', function: string begin Result := 'Add'; end,
    procedure(ACall: TCommandCall) begin ACall.Result := ACall.ArgInt('a') + ACall.ArgInt('b'); end, 'test', '', '',
    '{"type":"object","properties":{"a":{"type":"integer"},"b":{"type":"integer"}}}');
  RegisterCommand('editor.selection', function: string begin Result := 'Selection'; end,
    procedure(ACall: TCommandCall) begin ACall.ResultDoc := JsonObjectOf(['line', 3, 'text', '한글']); end);
  RegisterCommand('edit.paste', function: string begin Result := 'Paste'; end,
    procedure(ACall: TCommandCall) begin end).EnabledPredicate := function: Boolean begin Result := CanPaste; end;
  RegisterCommand('plugin.hello', function: string begin Result := 'Hello'; end,
    procedure(ACall: TCommandCall) begin ACall.Result := 'hi'; end, 'plugin', 'F12', '', '', Package);
  RegisterCommand('fail.always', function: string begin Result := 'Fail'; end,
    procedure(ACall: TCommandCall) begin raise Exception.Create('broken'); end);
  Check(Changes = 6, 'listener: each registration', IntToStr(Changes));

  Check((ExecuteCommand('file.save', '{"path":"a.pas"}') = 'null') and (Saved = 'a.pas'), 'run: arguments reach the handler', Saved);
  ExecuteCommand('file.save', '{"path":"한글.pas"}');
  Check(Saved = '한글.pas', 'run: a Korean argument arrives whole', Saved);
  ExecuteCommand('file.save');
  Check(Saved = '(active)', 'run: no arguments, the default', Saved);
  Check(ExecuteCommand('math.add', '{"a":2,"b":40}') = '42', 'result: a value as JSON', ExecuteCommand('math.add', '{"a":2,"b":40}'));
  var Selection := ExecuteCommand('editor.selection');
  Check(Selection = '{"line":3,"text":"한글"}', 'result: a document as JSON', Selection);

  Check(Pos('no command', Raises('nope.nothing', '')) > 0, 'error: an unknown command', Raises('nope.nothing', ''));
  Check(Pos('not a JSON object', Raises('math.add', '[1,2]')) > 0, 'error: arguments that are not an object', Raises('math.add', '[1,2]'));
  Check(Pos('cannot run now', Raises('edit.paste', '')) > 0, 'error: not enabled', Raises('edit.paste', ''));
  CanPaste := True;
  Check(Raises('edit.paste', '') = '', 'enabled: now it runs', '');
  Check(Raises('fail.always', '') = 'fail.always: broken', 'error: what the handler raised, with the id', Raises('fail.always', ''));

  Check((FindCommand('FILE.SAVE') <> nil) and (FindCommand('file.save').Caption = '저장'), 'title: in the current language',
    FindCommand('file.save').Caption);
  Language := 'en';
  Check(FindCommand('file.save').Caption = 'Save', 'title: follows a language change', FindCommand('file.save').Caption);
  Check((CommandForShortcut('ctrl+s') = FindCommand('file.save')) and (CommandForShortcut('Ctrl+Q') = nil),
    'shortcut: finds its command', '');

  var List := CommandsJson;
  Check((Pos('"id":"math.add"', List) > 0) and (Pos('"schema":{"type":"object"', List) > 0) and
    (Pos('"title":"Save","category":"file","shortcut":"Ctrl+S","icon":"file-save","enabled":true', List) > 0),
    'list: id, title, category, shortcut, icon, enabled, schema', Copy(List, 1, 200));

  var Before := Changes;
  RegisterCommand('math.add', function: string begin Result := 'Add'; end,
    procedure(ACall: TCommandCall) begin ACall.Result := 0; end);
  Check((ExecuteCommand('math.add', '{"a":2,"b":40}') = '0') and (Length(CommandIds) = 6), 'register again: replaces',
    IntToStr(Length(CommandIds)));
  UnregisterCommands(Package);
  Check((FindCommand('plugin.hello') = nil) and (Length(CommandIds) = 5) and (Changes = Before + 2),
    'owner: its commands go together', IntToStr(Changes - Before));
  RemoveCommandsListener(CountChange);
  ExitCode := if Failed > 0 then 1 else 0;
end.