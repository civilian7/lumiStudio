r"""Long jobs from outside (ToolsAPI v2, stage 0): no keyboard or mouse - only the command server (HTTP).
Starts a lumiStudio (its bin) on a copy of ..\samples\database\customers in out\jobsapi, then
- ide.build {wait: false} gives a job at once; ide/job/wait waits for it: finished, ok, its diagnostics;
- a second build, cancelled once its first job.progress is seen: finished, cancelled;
- ide/jobs lists both; ide/job/cancel of a finished job says it was not.

  python jobs_api.py <bin folder>"""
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
work = root / 'out' / 'jobsapi'
shutil.rmtree(work, ignore_errors=True)
shutil.copytree(root.parent / 'samples' / 'database' / 'customers', work, ignore=shutil.ignore_patterns('out'))
env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=40):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def call(command, args=None):
    return rpc('ide/call', {'command': command, 'args': args or {}})


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    call('ide.openFolder', {'path': str(work)})

    started = time.time()
    first = call('ide.build', {'wait': False})['result']['job']
    answered = time.time() - started
    done = rpc('ide/job/wait', {'job': first, 'timeout': 30000}, timeout=60)['result']
    while done['state'] == 'running':
        done = rpc('ide/job/wait', {'job': first, 'timeout': 30000}, timeout=60)['result']
    print('first: answered in %.1fs' % answered, {k: done[k] for k in ('state', 'ok', 'cancelled', 'done', 'total')})

    since = rpc('ide/events', {'since': 0, 'events': ['none']})['result']['last']
    second = call('ide.build', {'wait': False})['result']['job']
    progressed = rpc('ide/events', {'since': since, 'events': ['job.progress'], 'timeout': 20000}, timeout=30)['result']
    cancel = rpc('ide/job/cancel', {'job': second})['result']
    stopped = rpc('ide/job/wait', {'job': second, 'timeout': 30000}, timeout=60)['result']
    print('second:', cancel, {k: stopped[k] for k in ('state', 'ok', 'cancelled')}, len(progressed['events']))

    listed = [job['job'] for job in rpc('ide/jobs')['result']]
    late = rpc('ide/job/cancel', {'job': first})['result']
    checks = {
        'ide.build wait=false answers at once': answered < 3,
        'ide/job/wait: the build finished ok': done['state'] == 'finished' and done['ok'] and
        isinstance(done['result'].get('diagnostics'), list),
        'progress events while building': len(progressed['events']) > 0,
        'ide/job/cancel stops the build': cancel['cancelled'] and stopped['state'] == 'finished' and
        stopped['cancelled'] and not stopped['ok'],
        'ide/jobs lists both': first in listed and second in listed,
        'a finished job is not cancelled': not late['cancelled'],
    }
    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('JOBS API OK' if all(checks.values()) else 'JOBS API FAILED')
finally:
    proc.kill()
