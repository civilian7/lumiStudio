r"""The open API's stage 2 from outside (ToolsAPI v2): the project, the build, running - no keyboard or mouse,
only the command server (HTTP). Starts a lumiStudio (its bin) on a small windowless program made in out\projectapi
(it sleeps, then ends with exit code 7):

- project.info (folder, configuration, files), project.option / setOption a key at a time (and null removes it),
  project.setConfiguration, project.addFile;
- ide.build {command: check} then {wait: false} (a job: ide/job/wait), build.progress events;
- run.start, run.state while it runs, run.terminate ends it, run.ended; run.setParameters / getParameters;
- project.setOption target linux64: built into out\linux64, not started, a compiler error with its place (skipped without
  the library for Linux, lib\linux64).

  python api_project.py <bin folder>"""
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

bindir = Path(sys.argv[1])
root = bindir.parent
work = root / 'out' / 'projectapi'
shutil.rmtree(work, ignore_errors=True)
work.mkdir(parents=True)
(work / 'Work.lumiproj').write_text('{ "main": "Sleeper.pas", "paths": ["."] }\n', encoding='utf-8')
(work / 'Sleeper.pas').write_text('''program Sleeper;

uses
  SysUtils;

begin
  Sleep(StrToIntDef(ParamStr(1), 20000));
  ExitCode := 7;
end.
''', encoding='utf-8')
extra = work.parent / 'projectapi-extra'
shutil.rmtree(extra, ignore_errors=True)
extra.mkdir()
(extra / 'Extra.pas').write_text('unit Extra;\n\ninterface\n\nimplementation\n\nend.\n', encoding='utf-8')

env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=60):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def call(command, args=None):
    return rpc('ide/call', {'command': command, 'args': args or {}})


def result(command, args=None):
    answer = call(command, args)
    if 'error' in answer:
        raise RuntimeError('%s: %s' % (command, answer['error']))
    return answer['result']


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    result('ide.openFolder', {'path': str(work)})
    checks = {}

    info = result('project.info')
    checks['project.info'] = Path(info['folder']).resolve() == work.resolve() and \
        any(f.lower().endswith('sleeper.pas') for f in info['files'])

    result('project.setOption', {'key': 'apiTest', 'value': '{"n": 3, "on": true}'})
    read = result('project.option', {'key': 'apiTest'})
    on_disk = json.loads((work / 'Work.lumiproj').read_text(encoding='utf-8-sig'))
    result('project.setOption', {'key': 'apiTest', 'value': 'null'})
    gone = result('project.option', {'key': 'apiTest'})
    checks['project.option / setOption'] = read['value'] == {'n': 3, 'on': True} and \
        on_disk.get('apiTest') == {'n': 3, 'on': True} and on_disk.get('main') == 'Sleeper.pas' and \
        gone['value'] is None

    configuration = result('project.setConfiguration', {'name': 'Release'})
    checks['project.setConfiguration'] = configuration == 'Release' and \
        result('project.info')['configuration'] == 'Release'
    result('project.setConfiguration', {'name': 'Debug'})

    added = result('project.addFile', {'path': str(extra / 'Extra.pas')})
    checks['project.addFile'] = added is True and (work / 'Extra.pas').exists()

    checked = result('ide.build', {'command': 'check'})
    since = rpc('ide/events', {'since': 0, 'events': ['none']})['result']['last']
    job = result('ide.build', {'wait': False})['job']
    done = rpc('ide/job/wait', {'job': job, 'timeout': 30000}, timeout=60)['result']
    while done['state'] == 'running':
        done = rpc('ide/job/wait', {'job': job, 'timeout': 30000}, timeout=60)['result']
    progress = rpc('ide/events', {'since': since, 'events': ['build.progress']})['result']['events']
    checks['ide.build check, then a build job'] = checked['ok'] and done['ok'] and len(progress) > 0
    print('build:', checked['ok'], done['ok'], len(progress), 'progress events')

    result('run.setParameters', {'parameters': '20000'})
    parameters = result('run.getParameters')
    started = result('run.start')
    time.sleep(1)
    state = result('run.state')
    since = rpc('ide/events', {'since': 0, 'events': ['none']})['result']['last']
    terminated = result('run.terminate')
    ended = rpc('ide/events', {'since': since, 'events': ['run.ended'], 'timeout': 10000}, timeout=20)['result']['events']
    after = result('run.state')
    print('run:', started, state, ended, after)
    checks['run.setParameters / getParameters'] = parameters == '20000'
    checks['run.start / state / terminate / run.ended'] = started['running'] and state['running'] and \
        state['pid'] > 0 and terminated is True and len(ended) == 1 and not after['running']

    if (root / 'lib' / 'linux64' / 'symbols.txt').exists():
        result('project.setOption', {'key': 'target', 'value': '"linux64"'})
        target = result('project.info')['target']
        built = result('ide.build')
        program = work / 'out' / 'debug' / 'linux64' / 'Sleeper'
        output = result('project.info')['output']
        refused = [str(call(command).get('error')) for command in ('run.start', 'debug.start', 'run.capture')]
        (work / 'Sleeper.pas').write_text('program Sleeper;\n\nbegin\n  Missing;\nend.\n', encoding='utf-8')
        broken = result('ide.build')
        result('project.setOption', {'key': 'target', 'value': 'null'})
        print('linux:', target, built['ok'], output, refused, broken)
        checks['a target of Linux'] = target == 'linux64' and built['ok'] and Path(output) == program and \
            program.read_bytes()[:4] == b'\x7fELF' and all('built for Linux' in error for error in refused) and not broken['ok'] and \
            any('Missing' in d['message'] and d['line'] == 4 for d in broken['diagnostics']) and \
            result('project.info')['target'] == 'win64'

    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('PROJECT API OK' if all(checks.values()) else 'PROJECT API FAILED')
finally:
    proc.kill()
