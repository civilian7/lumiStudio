r"""The open API's answers for an agent, from outside: verify.run, run.capture, app.*, api.lookup - over the command server
(HTTP) and as MCP tools. No keyboard or mouse; lumiStudio (its bin) and the programs it starts are on a desktop nobody looks
at. The projects are made in out\agentapi:

- Broken: a unit with a wrong Format and a wrong sum, a test that fails;
- Talk: a window with an edit, a check box, a button that raises an exception and one that opens a dialog.

  python -I api_agent.py <bin folder>"""
import base64
import ctypes
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.request
from ctypes import wintypes
from pathlib import Path

bindir = Path(sys.argv[1]).resolve()
root = bindir.parent
work = root / 'out' / 'agentapi'
shutil.rmtree(work, ignore_errors=True)
broken, talk = work / 'Broken', work / 'Talk'


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding='utf-8')


write(broken / 'Broken.lumiproj', '{ "main": "Broken.fpr", "paths": ["."] }\n')
write(broken / 'Broken.fpr', '''program Broken;
{$APPTYPE CONSOLE}
uses
  SysUtils, Sums;
begin
  WriteLn(Sum(1, 2));
end.
''')
SUMS = '''unit Sums;

interface

function Sum(A, B: Integer): Integer;
function Shown(A: Integer): string;

implementation

uses
  SysUtils;

function Sum(A, B: Integer): Integer;
begin
  Result := A - B;
end;

function Shown(A: Integer): string;
begin
  Result := Format('%f', [Length('abc')]);
end;

end.
'''
write(broken / 'Sums.pas', SUMS)
write(broken / 'tests' / 'SumTests.lumiproj', '{ "main": "SumTestProgram.fpr", "paths": [".", ".."] }\n')
write(broken / 'tests' / 'SumTestProgram.fpr', '''program SumTestProgram;
{$APPTYPE CONSOLE}
uses
  LumiTests, SumTests;
begin
  RunTests;
end.
''')
write(broken / 'tests' / 'SumTests.pas', '''unit SumTests;

interface

uses
  fpcunit, testregistry, Sums;

type
  TSumTests = class(TTestCase)
  published
    procedure TestSum;
  end;

implementation

procedure TSumTests.TestSum;
begin
  CheckEquals(3, Sum(1, 2));
end;

initialization
  RegisterTest(TSumTests);
end.
''')

write(talk / 'Talk.lumiproj', '{ "main": "Talk.fpr", "paths": ["."], "debugInfo": true }\n')
write(talk / 'Talk.fpr', '''program Talk;

uses
  SysUtils, Classes, Vcl.Forms, Vcl.Edit, Vcl.CheckControls, Vcl.Buttons;

type
  TTalkForm = class(TForm)
  public
    NameEdit: TEdit;
    AgreeBox: TCheckBox;
    FailButton, DialogButton: TButton;
    procedure FailClick(ASender: TObject);
    procedure DialogClick(ASender: TObject);
  end;

var
  Main: TTalkForm;

procedure TTalkForm.FailClick(ASender: TObject);
begin
  var Asked := NameEdit.Text;
  var Number := Length(Asked) * 10;
  if Number >= 0 then
    raise EConvertError.Create('no number: ' + Asked);
end;

procedure TTalkForm.DialogClick(ASender: TObject);
begin
  var Dialog := TForm.CreateNew(nil);
  Dialog.Caption := 'Second window';
  Dialog.ShowModal;
  Dialog.Free;
end;

begin
  Application.Initialize;
  Application.CreateForm(TTalkForm, Main);
  Main.Caption := 'Talk';
  Main.SetBounds(100, 100, 480, 320);
  Main.NameEdit := TEdit.Create(Main);
  Main.NameEdit.Name := 'NameEdit';
  Main.NameEdit.Parent := Main;
  Main.NameEdit.SetBounds(20, 20, 200, 28);
  Main.AgreeBox := TCheckBox.Create(Main);
  Main.AgreeBox.Name := 'AgreeBox';
  Main.AgreeBox.Parent := Main;
  Main.AgreeBox.Caption := 'I agree';
  Main.AgreeBox.SetBounds(20, 60, 200, 28);
  Main.FailButton := TButton.Create(Main);
  Main.FailButton.Name := 'FailButton';
  Main.FailButton.Parent := Main;
  Main.FailButton.Caption := 'Fail';
  Main.FailButton.SetBounds(20, 100, 100, 32);
  Main.FailButton.OnClick := Main.FailClick;
  Main.DialogButton := TButton.Create(Main);
  Main.DialogButton.Name := 'DialogButton';
  Main.DialogButton.Parent := Main;
  Main.DialogButton.Caption := 'Dialog';
  Main.DialogButton.SetBounds(140, 100, 100, 32);
  Main.DialogButton.OnClick := Main.DialogClick;
  if ParamStr(1) = 'fail' then
    Main.FailClick(nil);
  Main.Show;
  Application.Run;
end.
''')


class STARTUPINFO(ctypes.Structure):
    _fields_ = [('cb', wintypes.DWORD), ('lpReserved', wintypes.LPWSTR), ('lpDesktop', wintypes.LPWSTR),
                ('lpTitle', wintypes.LPWSTR), ('numbers', wintypes.DWORD * 8), ('wShowWindow', wintypes.WORD),
                ('cbReserved2', wintypes.WORD), ('handles', ctypes.c_void_p * 4)]


class PROCESS_INFORMATION(ctypes.Structure):
    _fields_ = [('hProcess', wintypes.HANDLE), ('hThread', wintypes.HANDLE), ('pid', wintypes.DWORD), ('tid', wintypes.DWORD)]


user = ctypes.WinDLL('user32', use_last_error=True)
kernel = ctypes.WinDLL('kernel32', use_last_error=True)
user.CreateDesktopW.restype = wintypes.HANDLE
user.CreateDesktopW.argtypes = [wintypes.LPCWSTR, wintypes.LPCWSTR, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p]
kernel.TerminateProcess.argtypes = [wintypes.HANDLE, wintypes.UINT]
desktop_name = 'lumi-agent-%d' % os.getpid()
desktop = user.CreateDesktopW(desktop_name, None, None, 0, 0x10000000, None)
os.environ['PATH'] = str(bindir) + ';' + os.environ['PATH']
startup = STARTUPINFO(cb=ctypes.sizeof(STARTUPINFO), lpDesktop=desktop_name)
ide = PROCESS_INFORMATION()
if not kernel.CreateProcessW(None, ctypes.create_unicode_buffer('"%s"' % (bindir / 'lumiStudio.exe')), None, None, False, 0, None,
                             str(root), ctypes.byref(startup), ctypes.byref(ide)):
    raise ctypes.WinError(ctypes.get_last_error())


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % ide.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=150):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def result(command, args=None):
    answer = rpc('ide/call', {'command': command, 'args': args or {}})
    if 'error' in answer:
        raise RuntimeError('%s: %s' % (command, answer['error']['message']))
    return answer['result']


def refused(command, args=None):
    answer = rpc('ide/call', {'command': command, 'args': args or {}})
    return answer.get('error', {}).get('message', '')


checks = {}


def check(name, ok, shown=None):
    checks[name] = bool(ok)
    print('[%s] %s' % ('OK' if ok else 'FAIL', name), flush=True)
    if not ok:
        print('      ', json.dumps(shown, ensure_ascii=False)[:1800], flush=True)


def step(name, work_):
    """A part of the test: what it raises is one failure, the others go on."""
    try:
        work_()
    except Exception as error:
        check(name, False, repr(error))


def lookups():
    button = result('api.lookup', {'name': 'TButton'})
    check('api.lookup TButton', button['kind'] == 'class' and 'TControl' in button['ancestors'] and button.get('inherited'), button)
    click = result('api.lookup', {'name': 'TButton.OnClick', 'examples': 2})
    check('api.lookup TButton.OnClick: declared above, with examples',
          any('TNotifyEvent' in m.get('declaration', '') for m in click['members']) and click['examples'], click)
    check('api.lookup: an event with its parameters, no bare redeclaration', all(m.get('declaration') for m in click['members']) and
          'Sender: TObject' in click['members'][0].get('handler', ''), click)
    view = result('api.lookup', {'name': 'TListView.ViewStyle', 'examples': 0})
    check('api.lookup: the values of a choice', 'lvsReport' in view['members'][0].get('values', []), view)
    strings = result('api.lookup', {'name': 'TStringList', 'member': 'Sorted', 'examples': 1})
    check('api.lookup member', strings['unit'] == 'System.Classes' and 'Boolean' in strings['members'][0]['declaration'], strings)
    align = result('api.lookup', {'name': 'TAlign', 'examples': 0})
    check('api.lookup enumeration', 'alClient' in align.get('values', []), align)
    form = result('api.lookup', {'name': 'Format', 'examples': 1})
    check('api.lookup routine', form['kind'] == 'routine' and form['declarations'], form)
    said = refused('api.lookup', {'name': 'TNoSuchThing'})
    check('api.lookup unknown', 'TNoSuchThing' in said, said)


NARROW = """format 1

form NarrowForm: TNarrowForm {
  Height = 120
  Width = 300
  NameLabel: TLabel {
    Bounds = (16, 16, 40, 17)
    AutoSize = false
    Caption = "A caption far too long for forty pixels"
  }
  SumLabel: TLabel {
    Bounds = (16, 60, 200, 17)
    Alignment = taCenter
    Caption = "Sum"
  }
}
"""


def verify():
    result('ide.openFolder', {'path': str(broken)})
    all_ = result('verify.run', {'tests': 'all'})
    stages = {stage['name']: stage for stage in all_['stages']}
    problems = all_['problems']
    check('verify.run: the stages', not all_['ok'] and stages['forms']['state'] == 'skipped' and stages['build']['state'] == 'ok' and
          stages['tests']['state'] == 'failed' and stages['tests']['failed'] == 1, all_)
    check('verify.run: an inspection with its line and what to do',
          any(p['code'] == 'LUMI4009' and p['stage'] == 'inspections' and 'Format' in p.get('source', '') and p.get('howToFix') for p in problems), problems)
    check('verify.run: the failed test with its place',
          any(p['stage'] == 'tests' and p['severity'] == 'error' and p['file'].endswith('SumTests.pas') and p['line'] > 0 for p in problems), problems)
    write(broken / 'Sums.pas', SUMS.replace('A - B', 'A + C').replace("'%f'", "'%d'"))
    bad = result('verify.run')
    stages = {stage['name']: stage['state'] for stage in bad['stages']}
    check('verify.run: code that does not compile', stages == {'forms': 'skipped', 'build': 'failed', 'tests': 'skipped'} and
          any('C' in p['message'] and p['source'] == 'Result := A + C;' for p in bad['problems']), bad)
    write(broken / 'Sums.pas', SUMS.replace('A - B', 'A + B').replace("'%f'", "'%d'"))
    good = result('verify.run', {'tests': 'all'})
    check('verify.run: put right', good['ok'] and not any(p['severity'] == 'error' for p in good['problems']), good)
    write(broken / 'Narrow.form', NARROW)
    narrow = result('verify.run', {'tests': 'none'})
    stages = {stage['name']: stage['state'] for stage in narrow['stages']}
    check('verify.run: a text that does not fit on a form',
          not narrow['ok'] and stages['forms'] == 'ok' and stages['layout'] == 'failed' and
          any(p['stage'] == 'layout' and p['code'] == 'LUMI1101' and p['file'].endswith('Narrow.form') and p.get('howToFix')
              for p in narrow['problems']), narrow)
    check('verify.run: a centered label that AutoSize makes narrow', any(p['code'] == 'LUMI1106' and p.get('howToFix') for p in narrow['problems']), narrow)
    (broken / 'Narrow.form').unlink()


def capture():
    check('app.windows without a program', 'no program' in refused('app.windows'))
    result('ide.openFolder', {'path': str(talk)})
    result('run.setParameters', {'parameters': 'fail'})
    ran = result('run.capture', {'seconds': 6})
    stops = ran.get('stops', [])
    check('run.capture: the exception, its place and the variables there',
          stops and stops[0]['class'] == 'EConvertError' and 'no number' in stops[0]['message'] and stops[0]['file'].endswith('Talk.fpr') and
          'raise' in stops[0]['source'] and any(v['name'].upper() == 'NUMBER' for v in stops[0]['variables']) and not ran['ok'], ran)
    result('run.setParameters', {'parameters': ''})
    ran = result('run.capture', {'seconds': 2})
    check('run.capture: closed after its time, leaks told', ran['ended'] == 'closed' and 'leaks' in ran and not ran['stops'], ran)


def drive():
    ran = result('run.capture', {'seconds': 2, 'keep': True})
    check('run.capture keep', ran['ended'] == 'still running' and ran['pid'] > 0, ran)
    listed = result('app.controls')
    ids = {control['id']: control for control in listed['controls']}
    check('app.controls', listed['title'] == 'Talk' and {'NameEdit', 'AgreeBox', 'FailButton'} <= set(ids), listed)
    typed = result('app.type', {'control': 'NameEdit', 'text': '홍길동 7'})
    check('app.type', typed['value'] == '홍길동 7', typed)
    result('app.click', {'control': 'AgreeBox'})
    box = result('app.controls', {'contains': 'AgreeBox'})['controls']
    check('app.click switches a check box', box and box[0].get('checked') is True, box)
    check('app.click by ref', 'how' in result('app.click', {'ref': box[0]['ref']}))
    check('app.click: no such control', 'no control' in refused('app.click', {'control': 'Nobody'}))
    check('another program is refused', 'not a program' in refused('app.windows', {'pid': os.getpid()}))
    shot = rpc('tools/call', {'name': 'app_capture', 'arguments': {}})['result']
    pictures = [part for part in shot['content'] if part['type'] == 'image']
    check('app_capture gives a picture over MCP', pictures and base64.b64decode(pictures[0]['data'])[:4] == b'\x89PNG', str(shot)[:300])
    opened = result('app.click', {'control': 'DialogButton'})
    check('app.click opens a dialog: told', any(w['title'] == 'Second window' for w in opened['windows']), opened)
    failed = None
    for window in opened['windows']:
        if window['title'] == 'Talk':
            failed = window
    check('the window under the dialog is disabled', failed and not failed['enabled'], opened)
    result('debug.stop')


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(3)
    tools = {tool['name']: tool for tool in rpc('tools/list')['result']['tools']}
    check('MCP tools', {'verify_run', 'run_capture', 'api_lookup', 'app_windows', 'app_controls', 'app_capture', 'app_click', 'app_type'} <= set(tools),
          sorted(tools))
    step('api.lookup', lookups)
    step('verify.run', verify)
    step('run.capture', capture)
    step('app', drive)
finally:
    kernel.TerminateProcess(ide.hProcess, 1)
    user.CloseDesktop(desktop)
print('%d of %d' % (sum(checks.values()), len(checks)))
sys.exit(0 if checks and all(checks.values()) else 1)
