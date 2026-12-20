"""TSC merge step 6 (2026-12-06): one command class.
Vcl.Commands had the registry's TCommand (id, title function, JSON handler, schema: what menus, the command
palette, MCP and the IDE's API run); Vcl.Command had TSCCommand (caption, check/visible state, shortcuts,
execute procs, async, update) kept by TCommandManager. TSCCommand moves into Vcl.Commands as TCommand and takes
the registry's members; the manager keeps its part (TCommandManager on TCustomCommandManager, the list and the
before/after hooks the command calls). Vcl.Command -> Vcl.CommandManager."""
import re
from merge_lib import *

cmd_path = unit('Vcl.Command')
cmd, cmd_bom = read(cmd_path)
nl = '\r\n' if '\r\n' in cmd else '\n'
cmd = cmd.replace('\r\n', '\n')


def cut(pattern, flags=re.S | re.M):
    global cmd
    m = re.search(pattern, cmd, flags)
    assert m, pattern[:60]
    cmd = cmd[:m.start()] + cmd[m.end():]
    return m.group(0)


# ---- the declarations that move
freed = cut(r'  /// <summary>명령이 해제되기 직전에.*?TCommandFreedEvent = procedure\(ACommand: TSCCommand\) of object;\n\n')
update = cut(r'  /// <summary>\n  ///   명령 상태 갱신 콜백\n  /// </summary>\n  TCommandUpdateProc = reference to procedure\(ACmd: TSCCommand\);\n\n')
async_ = cut(r'  /// <summary>\n  ///   오래 걸리는 명령의 본문\. 워커 스레드에서 돈다\..*?const ACancelled: TFunc<Boolean>\);\n\n')
klass = cut(r'  /// <summary>\n  ///   통합 명령\. 메뉴/툴바/단축키에서 공유됩니다\.\n  /// </summary>\n  TSCCommand = class\n.*?^  end;\n\n')
impl = cut(r"\{\$REGION 'TSCCommand'\}\n.*?\{\$ENDREGION\}\n\n")
cut(r"  SCommandAsyncOnDisposedFailedFormat = [^\n]*\n  SCommandExecuteFailedFormat = [^\n]*\n")
cmd = cmd.replace('type\n  TSCCommand = class;\n  TCommandManager = class;\n', 'type\n  TCommandManager = class;\n', 1)

# ---- the manager: its list and hooks are the base class's
for a, b in [
    ('    FItems: TObjectDictionary<string, TSCCommand>;\n', ''),
    ('    FOnBeforeExecute: TCommandUpdateProc;\n', ''),
    ('    FOnAfterExecute: TCommandUpdateProc;\n', ''),
    ('  TCommandManager = class\n', '  TCommandManager = class(TCustomCommandManager)\n'),
]:
    assert cmd.count(a) == 1, a
    cmd = cmd.replace(a, b)
for prop in (r'    property OnBeforeExecute: TCommandUpdateProc read FOnBeforeExecute write FOnBeforeExecute;\n',
             r'    property OnAfterExecute: TCommandUpdateProc read FOnAfterExecute write FOnAfterExecute;\n',
             r'    property Items: TObjectDictionary<string, TSCCommand> read FItems;\n'):
    # with the doc comment above it
    cmd, n = re.subn(r'(    ///[^\n]*\n)*' + prop.replace('<', '<').replace('(', r'\(').replace(')', r'\)'), '', cmd, count=1)
    assert n == 1, prop

# ---- the command's private fields the manager used: through properties now
for a, b in [('.FHotkeyAllowed', '.HotkeyAllowed'), ('.FShim', '.Shim'), ('.FDefaultShortcut', '.DefaultShortcut'),
             ('.FManager', '.Manager'), ('.FCaption', '.Caption'), ('.FDescription', '.Description'),
             ('.FEnabled', '.Enabled'), ('.FIconName', '.IconName'), ('.FOnExecute', '.OnExecute'),
             ('.FShortcut', '.Shortcut'), ('.FVisible', '.Visible')]:
    cmd = re.sub(r'\b(LCmd|ACommand|FCommand|LCommand|LPair\.Value)' + re.escape(a) + r'\b', r'\1' + b, cmd)
write(cmd_path, cmd.replace('\n', nl), cmd_bom)

# ---- the class, in its new place
klass = klass.replace('  TSCCommand = class\n  private\n', '''  TCommand = class
  private
    { the registry's: a title asked each time (the language may change), the JSON handler and schema, the owner }
    FTitle: TCommandText;
    FSchema: string;
    FHandler: TCommandHandler;
    FOwner: Pointer;
''', 1)
klass = klass.replace('    FManager: TCommandManager;', '    FManager: TCustomCommandManager;', 1)
klass = klass.replace('    procedure SetChecked(AValue: Boolean);\n', '    procedure SetChecked(AValue: Boolean);\n    function GetCaption: string;\n', 1)
assert 'function GetCaption' in klass
klass = klass.replace('    property Caption: string read FCaption write FCaption;', '    property Caption: string read GetCaption write FCaption;', 1)
klass = klass.replace('    property Name: string read FName;\n', '''    property Name: string read FName;
    /// <summary>제목을 그때그때 돌려주는 함수(언어가 바뀌어도 따로 할 일이 없다). 있으면 <see cref="Caption"/> 이 이것을 쓴다.</summary>
    property Title: TCommandText read FTitle write FTitle;
    /// <summary>인자의 JSON 스키마(인자를 받지 않으면 빈 문자열).</summary>
    property Schema: string read FSchema write FSchema;
    /// <summary>
    ///   <see cref="ExecuteCommand"/> 가 부르는 본문: 인자(JSON)를 읽고 결과를 둔다. 없으면 <see cref="Execute"/> 가 돈다.
    /// </summary>
    property Handler: TCommandHandler read FHandler write FHandler;
    /// <summary>등록한 쪽(패키지 핸들 등). <see cref="UnregisterCommands"/> 가 이것으로 한꺼번에 내린다.</summary>
    property Owner: Pointer read FOwner write FOwner;
    /// <summary>이 명령을 가진 매니저(라디오 그룹 형제를 찾고 실행 전후를 알린다). 레지스트리 명령은 nil.</summary>
    property Manager: TCustomCommandManager read FManager write FManager;
    /// <summary>매니저가 단축키용으로 만든 VCL 액션. 명령이 해제될 때 함께 풀린다.</summary>
    property Shim: TObject read FShim write FShim;
    /// <summary>매니저의 Add 가 받은 단축키 — 키맵에 없는 명령을 되돌릴 자리.</summary>
    property DefaultShortcut: string read FDefaultShortcut write FDefaultShortcut;
    /// <summary>매니저의 Add 의 ARegisterHotkey — 나중에 받은 키에도 단축키 액션을 만들지.</summary>
    property HotkeyAllowed: Boolean read FHotkeyAllowed write FHotkeyAllowed;
    /// <summary>지금 실행할 수 있는지: <see cref="Enabled"/> 이고, 조건자가 있으면 그것도 참.</summary>
    function IsEnabled: Boolean;
''', 1)
assert 'property Handler' in klass
klass = klass.replace('TSCCommand', 'TCommand')
freed = freed.replace('TSCCommand', 'TCommand')
update = update.replace('TSCCommand', 'TCommand')
async_ = async_.replace('TSCCommand', 'TCommand')

impl = impl.replace("{$REGION 'TSCCommand'}", "{$REGION 'TCommand'}").replace('TSCCommand', 'TCommand')
shim_old = re.search(r'  if FShim is TActionShim then\n  begin\n.*?\n  end;\n', impl, re.S)
assert shim_old
impl = impl.replace(shim_old.group(0), '''  if Assigned(FShim) then
  begin
    var LShim := FShim;
    FShim := nil;
    LShim.Free;
  end;
''')
impl = impl.replace('procedure TCommand.SetChecked(AValue: Boolean);', '''function TCommand.GetCaption: string;
begin
  if Assigned(FTitle) then
  begin
    Exit(FTitle());
  end;

  Result := if FCaption <> '' then FCaption else FName;
end;

function TCommand.IsEnabled: Boolean;
begin
  Result := FEnabled and (not Assigned(FEnabledPredicate) or FEnabledPredicate());
end;

procedure TCommand.SetChecked(AValue: Boolean);''', 1)

base = '''  /// <summary>
  ///   이름으로 찾는 명령 모음의 바탕 — 명령이 자기 매니저에게 바라는 것(형제 목록, 실행 전후 알림)만 둔다.
  ///   단축키·키맵·유휴 갱신은 <c>Vcl.CommandManager.TCommandManager</c> 가 한다.
  /// </summary>
  TCustomCommandManager = class
  protected
    FItems: TObjectDictionary<string, TCommand>;
    FOnBeforeExecute: TCommandUpdateProc;
    FOnAfterExecute: TCommandUpdateProc;
  public
    /// <summary>이름 → 명령. 매니저가 소유한다.</summary>
    property Items: TObjectDictionary<string, TCommand> read FItems;
    /// <summary>명령이 실행되기 직전에 불린다.</summary>
    property OnBeforeExecute: TCommandUpdateProc read FOnBeforeExecute write FOnBeforeExecute;
    /// <summary>명령이 끝난 뒤(예외로 빠져나가도) 불린다.</summary>
    property OnAfterExecute: TCommandUpdateProc read FOnAfterExecute write FOnAfterExecute;
  end;

'''

# ---- Vcl.Commands
p = unit('Vcl.Commands')
t, bom = read(p)
nl2 = '\r\n' if '\r\n' in t else '\n'
t = t.replace('\r\n', '\n')
old_cls = re.search(r'  TCommandText = reference to function: string;\n  TCommandEnabled = reference to function: Boolean;\n\n  TCommand = class\n.*?^  end;\n', t, re.S | re.M)
assert old_cls, 'registry class'
t = t.replace(old_cls.group(0), '  TCommandText = reference to function: string;\n  TCommand = class;\n  TCustomCommandManager = class;\n\n'
              + freed + update + async_ + klass + base, 1)
t = t.replace('uses\n  SysUtils, Classes, Variants, System.Json;\n', '''uses
  SysUtils, Classes, Variants, System.Generics.Collections, System.Json,
  System.Async,       { ICancellationToken · IAliveToken · TAsync.Run — 오래 걸리는 명령 }
  System.Value,       { IValue — 파라미터 있는 명령 }
  Vcl.ControlEvents;  { TNotifyProc — 호출자를 받는 실행 본문 }

resourcestring
  SCommandAsyncOnDisposedFailedFormat = '이미 해제된 명령의 비동기 실행이 실패했습니다 (%s: %s)';
  SCommandExecuteFailedFormat = '명령 실행 실패 — %s (%s: %s)';
''', 1)
assert 'System.Async' in t
old_impl = re.search(r'\{ TCommand \}\n\nfunction TCommand\.TitleText: string;.*?\nfunction TCommand\.IsEnabled: Boolean;\nbegin\n.*?\nend;\n', t, re.S)
assert old_impl, 'registry impl'
t = t.replace(old_impl.group(0), impl, 1)
t = t.replace('''  Result := TCommand.Create;
  Result.Id := AId;
  Result.Title := ATitle;''', '''  Result := TCommand.Create(AId);
  Result.Title := ATitle;''', 1)
t = t.replace('  Result.Icon := AIcon;', '  Result.IconName := AIcon;', 1)
t = t.replace('''    try
      Command.Handler(Call);
    except''', '''    try
      if Assigned(Command.Handler) then
        Command.Handler(Call)
      else
        Command.Execute;
    except''', 1)
m = re.search(r'^implementation\n\nvar\n', t, re.M)
assert m
t = t[:m.end() - len('var\n')] + 'uses\n  System.Log,\n  System.Lang;\n\nvar\n' + t[m.end():]
write(p, t.replace('\n', nl2), bom)

# ---- the language keys of the two strings that moved, and their registration
for lang in ('source/vcl/lang/ko.lang', 'source/vcl/lang/en.lang'):
    edit(lang, [('Vcl.Command.SCommandAsyncOnDisposedFailedFormat=', 'Vcl.Commands.SCommandAsyncOnDisposedFailedFormat='),
                ('Vcl.Command.SCommandExecuteFailedFormat=', 'Vcl.Commands.SCommandExecuteFailedFormat=')])
