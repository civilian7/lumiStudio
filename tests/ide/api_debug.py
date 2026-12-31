r"""The open API's stage 3 from outside (ToolsAPI v2): the debugger - no keyboard or mouse, only the command server
(HTTP). Starts a lumiStudio (its bin) on a small windowless program made in out\debugapi, then:

- debug.setBreakpoint / breakpoints, debug.start: debug.started, then debug.paused at the breakpoint;
- debug.state, debug.evaluate, debug.locals, debug.step into: the call stack has the called routine;
- debug.step out, debug.removeBreakpoint, debug.continue: debug.resumed, then debug.ended with the exit code.

--wsl=<distribution>: the program is built for Linux and debugged there (needs lumi lib --target=linux64); also run.start and
run.terminate, and no Linux program left behind.

  python api_debug.py <bin folder> [--wsl=<distribution>]"""
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

bindir = Path(sys.argv[1])
WSL = next((a.split('=', 1)[1] for a in sys.argv[2:] if a.startswith('--wsl=')), '')
root = bindir.parent
work = root / 'out' / ('debugapi 한글' if WSL else 'debugapi')
shutil.rmtree(work, ignore_errors=True)
work.mkdir(parents=True)
(work / 'Work.lumiproj').write_text('{ "main": "Target.pas", "paths": ["."], "debugInfo": true%s }\n' %
                                    (', "target": "linux64", "runParameters": "\\"a b\\" 한글"' if WSL else ''), encoding='utf-8')
TARGET = '''program Target;

uses
  SysUtils;

function Twice(AValue: Integer): Integer;
begin
  Result := AValue * 2;
end;

var
  Total: Integer;

begin
  Total := 1;
  Total := Twice(Total);
  Total := Total + 5;
  WriteLn('said ', ParamStr(1), ' ', ParamStr(2));
  if ParamStr(1) = 'wait' then
    Sleep(60000);
  ExitCode := Total;
end.
'''
(work / 'Target.pas').write_text(TARGET, encoding='utf-8')
lines = TARGET.splitlines()
TWICE_LINE = lines.index('  Result := AValue * 2;') + 1
CALL_LINE = lines.index('  Total := Twice(Total);') + 1

env = dict(os.environ)
if WSL:
    env['LUMI_WSL'] = WSL
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=120):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def result(command, args=None):
    answer = rpc('ide/call', {'command': command, 'args': args or {}})
    if 'error' in answer:
        raise RuntimeError('%s: %s' % (command, answer['error']))
    return answer['result']


def last():
    return rpc('ide/events', {'since': 0, 'events': ['none']})['result']['last']


def wait_event(since, name, seconds=60):
    """The first event called name after since (None when the time is up), and the number to go on from."""
    deadline = time.time() + seconds
    while time.time() < deadline:
        answer = rpc('ide/events', {'since': since, 'events': [name], 'timeout': 5000}, timeout=30)['result']
        if answer['events']:
            return answer['events'][0], answer['events'][0]['seq']
    return None, since


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    result('ide.openFolder', {'path': str(work)})
    target = str(work / 'Target.pas')
    checks = {}

    point = result('debug.setBreakpoint', {'path': target, 'line': CALL_LINE})
    listed = result('debug.breakpoints')['breakpoints']
    checks['debug.setBreakpoint / breakpoints'] = point['line'] == CALL_LINE and point['enabled'] and \
        any(b['line'] == CALL_LINE for b in listed)

    since = last()
    started = result('debug.start')
    began, _ = wait_event(since, 'debug.started')
    paused, since = wait_event(since, 'debug.paused')
    state = result('debug.state')
    print('paused:', paused and paused['data'], '| state:', state['paused'], state['line'])
    checks['debug.start: started, paused at the breakpoint'] = started is True and began is not None and \
        paused is not None and state['paused'] and state['line'] == CALL_LINE

    total = result('debug.evaluate', {'expr': 'Total'})['value']
    time.sleep(1)
    local_names = [variable['name'] for variable in result('debug.locals')['locals']]
    print('Total =', total, '| locals:', local_names)
    checks['debug.evaluate'] = total.strip() == '1'

    result('debug.step', {'kind': 'into'})
    inside, since = wait_event(since, 'debug.paused')
    time.sleep(1)
    stack = result('debug.callStack')['frames']
    print('stack:', [frame['text'] for frame in stack][:4])
    checks['debug.step into: in Twice, on the call stack'] = inside is not None and \
        result('debug.state')['line'] in (TWICE_LINE - 1, TWICE_LINE) and any('twice' in frame['text'].lower() for frame in stack)

    result('debug.step', {'kind': 'out'})
    back, since = wait_event(since, 'debug.paused')
    checks['debug.step out'] = back is not None and result('debug.state')['line'] in (CALL_LINE, CALL_LINE + 1)

    removed = result('debug.removeBreakpoint', {'path': target, 'line': CALL_LINE})
    resumed_since = since
    result('debug.continue')
    resumed, _ = wait_event(resumed_since, 'debug.resumed', 10)
    ended, _ = wait_event(resumed_since, 'debug.ended')
    print('ended:', ended and ended['data'])
    checks['debug.removeBreakpoint / continue: resumed, ended'] = removed is True and resumed is not None and \
        ended is not None and not result('debug.state')['running']

    if WSL:
        def left():
            return subprocess.run(['wsl', '-d', WSL, '--exec', 'pgrep', '-x', 'Target|lumidbg'], capture_output=True, text=True).stdout.split()

        said = [e['data'].get('text', '') for e in rpc('ide/events', {'since': 0, 'events': ['debug.output'], 'timeout': 1})['result']['events']]
        print('output:', said)
        checks['linux: its output and its arguments'] = 'said a b 한글' in ''.join(said)
        checks['linux: its exit code'] = ended['data'].get('code') == 7
        checks['linux: nothing left after debugging'] = left() == []
        since = last()
        state = result('run.start')
        done, _ = wait_event(since, 'run.ended')
        print('run:', state, done and done['data'])
        checks['linux: run.start, run.ended'] = done is not None and done['data']['exitCode'] == 7
        project = work / 'Work.lumiproj'
        result('run.setParameters', {'parameters': 'wait'})
        result('run.start')
        time.sleep(2)
        running = left()
        result('run.terminate')
        time.sleep(1)
        checks['linux: run.terminate ends it in Linux too'] = len(running) == 1 and left() == []

    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('DEBUG API OK' if all(checks.values()) else 'DEBUG API FAILED')
finally:
    proc.kill()
