r"""The open API's stage 4 from outside (ToolsAPI v2): tests, version control, desktops, searching - no keyboard or
mouse, only the command server (HTTP). Starts a lumiStudio (its bin) on a test project made in out\areasapi (a
git repository, LumiTests with a pass, a failure and an error), then:

- test.list {refresh}, test.run: the three results; test.result and test.finished events;
- git.status, git.diff of a changed file, git.commit (vcs.committed), git.history, git.blame, git.branches,
  git.switch {create} (vcs.branchChanged);
- desktop.save / list / load / delete (a name of its own, deleted at the end);
- search.inFiles.

  python api_areas.py <bin folder>"""
import json
import os
import shutil
import stat
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

bindir = Path(sys.argv[1])
root = bindir.parent
work = root / 'out' / 'areasapi'


def writable_again(function, path, _):
    """git keeps its objects read-only: made writable, then removed."""
    os.chmod(path, stat.S_IWRITE)
    function(path)


if work.exists():
    shutil.rmtree(work, onerror=writable_again)
work.mkdir(parents=True)
(work / 'Work.lumiproj').write_text('{ "main": "CalcTestProject.fpr", "paths": ["."] }\n', encoding='utf-8')
(work / 'CalcTestProject.fpr').write_text('program CalcTestProject;\n{$APPTYPE CONSOLE}\nuses\n  LumiTests, CalcTests;\n'
                                          'begin\n  RunTests;\nend.\n', encoding='utf-8')
(work / 'CalcTests.pas').write_text('''unit CalcTests;

interface

uses
  SysUtils, fpcunit, testregistry;

type
  TCalcTests = class(TTestCase)
  published
    procedure TestAdd;
    procedure TestWrong;
    procedure TestRaises;
  end;

implementation

procedure TCalcTests.TestAdd;
begin
  CheckEquals(4, 2 + 2);
end;

procedure TCalcTests.TestWrong;
begin
  CheckEquals(3, 2 + 2);
end;

procedure TCalcTests.TestRaises;
begin
  raise Exception.Create('boom');
end;

initialization
  RegisterTest(TCalcTests);
end.
''', encoding='utf-8')
(work / '.gitignore').write_text('out/\n', encoding='utf-8')
quiet = {'capture_output': True, 'cwd': str(work)}
subprocess.run(['git', 'init', '-q', '-b', 'main'], **quiet)
subprocess.run(['git', 'add', '.'], **quiet)
subprocess.run(['git', '-c', 'user.name=api test', '-c', 'user.email=api@test.invalid', 'commit', '-q', '-m', 'first'],
               **quiet)

env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
env['LUMI_ALLOW_OUTSIDE'] = '1'
env['GIT_AUTHOR_NAME'] = env['GIT_COMMITTER_NAME'] = 'api test'
env['GIT_AUTHOR_EMAIL'] = env['GIT_COMMITTER_EMAIL'] = 'api@test.invalid'
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=300):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def result(command, args=None):
    answer = rpc('ide/call', {'command': command, 'args': args or {}})
    if 'error' in answer:
        raise RuntimeError('%s: %s' % (command, answer['error']))
    return answer['result']


def events_since(since, names):
    return rpc('ide/events', {'since': since, 'events': names})['result']['events']


desktop_name = 'api-test-%d' % os.getpid()
try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    result('ide.openFolder', {'path': str(work)})
    checks = {}

    since = rpc('ide/events', {'since': 0, 'events': ['none']})['result']['last']
    listed = result('test.list', {'refresh': True})
    ran = result('test.run')
    statuses = {test['method']: test['status'] for test in ran['tests']}
    test_events = events_since(since, ['test.*'])
    print('tests:', statuses, len(test_events), 'events')
    checks['test.list / run: three results, events'] = len(listed['tests']) == 3 and \
        statuses.get('TestAdd') == 'pass' and statuses.get('TestWrong') not in ('', 'pass', None) and \
        sum(1 for e in test_events if e['name'] == 'test.result') == 3 and \
        any(e['name'] == 'test.finished' for e in test_events)

    unit = work / 'CalcTests.pas'
    unit.write_text(unit.read_text(encoding='utf-8').replace('CheckEquals(3, 2 + 2)', 'CheckEquals(4, 2 + 2)'),
                    encoding='utf-8')
    status = result('git.status')
    diff = result('git.diff', {'path': str(unit)})
    checks['git.status / diff'] = any(f['path'].lower().endswith('calctests.pas') for f in status['files']) and \
        '+  CheckEquals(4, 2 + 2);' in diff
    since = rpc('ide/events', {'since': 0, 'events': ['none']})['result']['last']
    result('git.commit', {'message': 'fixed the wrong test'})
    history = result('git.history', {'count': 5})['commits']
    committed = events_since(since, ['vcs.committed'])
    checks['git.commit / history / vcs.committed'] = [c['subject'] for c in history][:2] == \
        ['fixed the wrong test', 'first'] and len(committed) == 1
    blame = result('git.blame', {'path': str(unit), 'line': 1})
    checks['git.blame'] = 'api test' in blame
    switched = result('git.switch', {'branch': 'feature', 'create': True})
    branches = result('git.branches')
    changed = events_since(since, ['vcs.branchChanged'])
    print('blame:', blame, '| switched:', switched, branches)
    checks['git.switch / branches / vcs.branchChanged'] = branches['current'].startswith('feature') and \
        'main' in branches['branches'] and len(changed) == 1

    result('desktop.save', {'name': desktop_name})
    saved = desktop_name in result('desktop.list')['desktops']
    result('desktop.load', {'name': desktop_name})
    result('desktop.delete', {'name': desktop_name})
    checks['desktop.save / list / load / delete'] = saved and desktop_name not in result('desktop.list')['desktops']

    matches = result('search.inFiles', {'text': 'RegisterTest'})['matches']
    checks['search.inFiles'] = len(matches) == 1 and matches[0]['file'].lower().endswith('calctests.pas') and \
        matches[0]['text'] == 'RegisterTest(TCalcTests);'

    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('AREAS API OK' if all(checks.values()) else 'AREAS API FAILED')
finally:
    try:
        rpc('ide/call', {'command': 'desktop.delete', 'args': {'name': desktop_name}}, timeout=10)
    except OSError:
        pass
    proc.kill()
