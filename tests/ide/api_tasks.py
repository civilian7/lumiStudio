r"""The task board expert (source\\Experts\\TaskBoard) in the IDE itself, over the command server: tasks made, changed and
finished the way an agent does it. lumiStudio (its bin) runs on a desktop nobody looks at, without keyboard or mouse.
The two projects are made in out\\taskapi; Sums has a wrong sum and a test that fails.

  python -I api_tasks.py <bin folder>"""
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
work = root / 'out' / 'taskapi'
shutil.rmtree(work, ignore_errors=True)
sums, other = work / 'Sums', work / 'Other'


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding='utf-8')


write(sums / 'Calc.lumiproj', '{ "main": "Calc.fpr", "paths": ["."] }\n')
write(sums / 'Calc.fpr', '''program Calc;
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
  Result := Format('%d', [Length('abc')]);
end;

end.
'''
write(sums / 'Sums.pas', SUMS)
write(sums / 'tests' / 'SumTests.lumiproj', '{ "main": "SumTestProgram.fpr", "paths": [".", ".."] }\n')
write(sums / 'tests' / 'SumTestProgram.fpr', '''program SumTestProgram;
{$APPTYPE CONSOLE}
uses
  LumiTests, SumTests;
begin
  RunTests;
end.
''')
write(sums / 'tests' / 'SumTests.pas', '''unit SumTests;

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

write(other / 'Other.lumiproj', '{ "main": "Other.fpr", "paths": ["."] }\n')
write(other / 'Other.fpr', 'program Other;\nbegin\nend.\n')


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
desktop_name = 'lumi-tasks-%d' % os.getpid()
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


def piped(command, args):
    request = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': 'ide/call', 'params': {'command': command, 'args': args}}, ensure_ascii=False)
    with open(instance()['pipe'], 'r+b', 0) as pipe:
        pipe.write(request.encode('utf-8') + b'\n')
        answer = b''
        while not answer.endswith(b'\n'):
            answer += pipe.read(65536)
    return json.loads(answer.decode('utf-8'))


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


def tasks_of(**args):
    return [task['id'] for task in result('tasks.list', args)['tasks']]


def release(*ids):
    """What the user does on the board: the drafts become work."""
    for file in (sums / 'backlog' / 'tasks').glob('*.md'):
        text = file.read_text(encoding='utf-8')
        if any('id: TASK-%s\n' % number in text for number in ids):
            file.write_bytes(text.replace('status: Draft\n', 'status: To Do\n', 1).encode('utf-8'))


def in_menu(name='project'):
    items = result('menu.items', {'menu': name})['items']
    return next((i for i in items if isinstance(i, dict) and i.get('command') == 'tasks.show'), None)


def windows():
    """The visible windows of the IDE, by handle: their titles."""
    found = {}

    def one(handle, _):
        owner = wintypes.DWORD()
        user.GetWindowThreadProcessId(wintypes.HWND(handle), ctypes.byref(owner))
        if owner.value == ide.pid and user.IsWindowVisible(wintypes.HWND(handle)):
            text = ctypes.create_unicode_buffer(300)
            user.GetWindowTextW(wintypes.HWND(handle), text, 300)
            found[handle] = text.value
        return True

    user.EnumDesktopWindows(wintypes.HANDLE(desktop), ctypes.WINFUNCTYPE(wintypes.BOOL, ctypes.c_void_p, wintypes.LPARAM)(one), 0)
    return found


def work_through():
    # the IDE may have opened the project of the last time
    result('file.closeAll')
    check('the menu: in Project, off without a project', in_menu('tools') is None and in_menu() and not in_menu()['enabled'], in_menu())
    check('the board does not open without a project', refused('tasks.show') != '')
    said = refused('tasks.list')
    check('without a project', 'no project open' in said, said)
    result('ide.openFolder', {'path': str(sums)})
    check('the menu: on with a project', in_menu()['enabled'], in_menu())
    check('no tasks yet, no folder made', tasks_of() == [] and not (sums / 'backlog').exists())
    made = result('tasks.create', {'title': 'Sum adds', 'description': 'It subtracts.', 'priority': 'high', 'labels': ['bug'],
                                   'criteria': ['1 + 2 is 3', 'its test passes']})
    path = Path(made['file'])
    check('tasks.create: a file of the project', made['id'] == 'TASK-1' and path.parent == sums / 'backlog' / 'tasks' and path.exists(), made)
    check('... as a draft', made['status'] == 'Draft', made)
    said = refused('tasks.update', {'id': '1', 'status': 'To Do'})
    check('an agent does not release its own draft', 'a person' in said, said)
    result('tasks.create', {'title': 'Use it', 'dependencies': ['1'], 'description': 'So.', 'criteria': ['used']})
    release('1', '2')
    check('tasks.list: what can be started', tasks_of() == ['TASK-1', 'TASK-2'] and tasks_of(ready=True) == ['TASK-1'], tasks_of(ready=True))

    goal = result('tasks.setGoal', {'text': '# Sums\n\nAdds two numbers.'})
    check('tasks.setGoal', Path(goal['file']) == sums / 'backlog' / 'docs' / 'goal.md' and
          result('tasks.overview')['goal'] == '# Sums\n\nAdds two numbers.', goal)
    feature = result('tasks.addFeature', {'title': 'Adding', 'description': 'Sums of two.'})
    check('tasks.addFeature', feature['id'] == 'm-1' and Path(feature['file']).parent == sums / 'backlog' / 'milestones', feature)
    said = refused('tasks.update', {'id': '1', 'feature': 'Nothing'})
    check('a feature that is not there', 'no feature Nothing: the project has m-1 Adding' in said, said)
    result('tasks.update', {'id': '1', 'feature': 'adding'})
    check('tasks.list of a feature', tasks_of(feature='m-1') == ['TASK-1'] and tasks_of(feature='') == ['TASK-2'], tasks_of(feature='m-1'))
    renamed = result('tasks.updateFeature', {'id': 'Adding', 'title': 'Sums'})
    check('tasks.updateFeature', renamed['title'] == 'Sums' and renamed['description'] == 'Sums of two.' and
          Path(renamed['file']).name == 'm-1 - sums.md', renamed)

    changed = result('tasks.update', {'id': '1', 'status': 'in progress', 'assignees': ['@agent'], 'plan': 'Plus, not minus.',
                                      'appendNotes': 'found it', 'check': [1], 'evidence': 'SumTests.TestSum'})
    check('tasks.update', changed['status'] == 'In Progress' and changed['plan'] == 'Plus, not minus.' and changed['notes'] == 'found it\n\nAC #1: SumTests.TestSum' and
          [c['done'] for c in changed['criteria']] == [True, False], changed)
    check('tasks.update: no such check', 'no check number 9' in refused('tasks.update', {'id': '1', 'check': [9]}))
    check('tasks.update does not finish', 'a person approves' in refused('tasks.update', {'id': '1', 'status': 'Done'}))
    said = refused('tasks.finish', {'id': '1'})
    check('tasks.finish: an open check', 'AC #2 its test passes' in said, said)
    said = refused('tasks.finish', {'id': '2'})
    check('tasks.finish: it waits for another', 'waits for TASK-1' in said, said)

    named = piped('tasks.list', {'feature': '가나다 é'})
    check('the pipe takes UTF-8', '가나다 é' in named.get('error', {}).get('message', ''), named)
    spoken = subprocess.run([str(bindir / 'lumi.exe'), 'mcp', '--pid', str(ide.pid)], capture_output=True, timeout=60,
                            input=json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/call', 'params': {
                                'name': 'call', 'arguments': {'command': 'tasks.list', 'args': {'feature': '가é😀'}}}},
                                ensure_ascii=False).encode('utf-8') + b'\n').stdout.decode('utf-8', 'replace')
    check('lumi mcp takes UTF-8', 'no feature 가é😀' in spoken, spoken)
    called = subprocess.run([str(bindir / 'lumi.exe'), 'ide', 'call', 'tasks.list', 'feature=가é😀'], capture_output=True, timeout=60,
                            env=dict(os.environ)).stderr.decode('utf-8', 'replace')
    check('lumi ide call takes UTF-8', 'no feature 가é😀' in called, called)
    asked = result('tasks.ask', {'id': '1', 'question': 'Negative numbers too?', 'author': '@agent'})
    seen = result('tasks.overview')
    check('tasks.ask: it waits for the user', asked['number'] == 1 and seen['inProgress'] == [{'id': 'TASK-1', 'title': 'Sum adds', 'openQuestion': True}]
          and any(t['id'] == 'TASK-1' for t in seen['waitingForAPerson']), seen)
    answered = result('tasks.answer', {'id': '1', 'number': 1, 'answer': 'Yes.'})
    check('tasks.answer', answered['questions'] == [{'number': 1, 'question': 'Negative numbers too?', 'answers': ['Yes.']}] and
          not answered['openQuestion'], answered)
    result('tasks.update', {'id': '1', 'check': [2]})
    bad = result('tasks.finish', {'id': '1', 'tests': 'all'})
    check('tasks.finish: a failed test keeps it open', not bad['ok'] and bad['task']['status'] == 'In Progress' and
          any(p['stage'] == 'tests' for p in bad['verify']['problems']) and 'status: In Progress' in path.read_text(encoding='utf-8'), bad)
    write(sums / 'Sums.pas', SUMS.replace('A - B', 'A + B').replace("'%f'", "'%d'"))
    good = result('tasks.finish', {'id': '1', 'tests': 'all', 'summary': 'It adds.'})
    text = path.read_text(encoding='utf-8')
    check('tasks.finish: verified, waits for a person', good['ok'] and good['task']['status'] == 'Review' and 'status: Review' in text and
          'It adds.' in text and 'tests ok (1 run)' in text, (good, text))
    check('an agent does not approve', 'only a person' in refused('tasks.update', {'id': '1', 'status': 'Done'}))
    seen = result('tasks.overview')
    check('tasks.overview', seen['features'][0]['all'] == 1 and seen['features'][0]['inReview'] == 1 and seen['whole']['all'] == 2 and
          seen['withoutFeature']['all'] == 1 and [t['id'] for t in seen['waitingForAPerson']] == ['TASK-1'], seen)
    path.write_bytes(text.replace('status: Review\n', 'status: Done\n', 1).encode('utf-8'))
    check('the feature is done', result('tasks.overview')['features'][0]['done'] == 1)
    check('the next can be started', tasks_of(ready=True) == ['TASK-2'])

    before = windows()
    result('tasks.show')
    time.sleep(1)
    board = [handle for handle, title in windows().items() if handle not in before and title.startswith('Sums - ')]
    check('the board is a window of its own, named after the project', len(board) == 1, windows())
    result('tasks.show')
    check('... one of them', len([h for h in windows() if h not in before]) == 1, windows())
    result('ide.openFolder', {'path': str(other)})
    time.sleep(1)
    check('... and goes to the project that is opened', board and windows().get(board[0], '').startswith('Other - '), windows())
    check('another project has its own tasks', tasks_of() == [])
    result('tasks.create', {'title': 'Of the other'})
    check('... in its own folder', (other / 'backlog' / 'tasks' / 'task-1 - Of-the-other.md').exists())
    result('ide.openFolder', {'path': str(sums)})
    # in the order of the board: what is to do before what is done
    back = tasks_of()
    check('and back', back == ['TASK-2', 'TASK-1'], back)
    result('file.closeAll')
    check('closed with its project', 'no project open' in refused('tasks.list'))


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(3)
    step('tasks', work_through)
finally:
    kernel.TerminateProcess(ide.hProcess, 1)
    user.CloseDesktop(desktop)
print('%d of %d' % (sum(checks.values()), len(checks)))
sys.exit(0 if checks and all(checks.values()) else 1)
