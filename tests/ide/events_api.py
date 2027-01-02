r"""The IDE's events from outside (ToolsAPI v2, stage 0): no keyboard or mouse - only the command server.
Starts a lumiStudio (its bin) on a copy of ..\samples\database\customers in out\eventsapi, then
- over its pipe: ide/subscribe {events: ["module.*"]}, a file opened (over HTTP), the module.opened notification
  read from the pipe;
- over HTTP: ide/events {since, events, timeout} waits for the next module.closed (the file closed meanwhile from
  another thread) and gets it.

  python events_api.py <bin folder>"""
import ctypes
import json
import msvcrt
import os
import shutil
import subprocess
import sys
import threading
import time
import urllib.request
from ctypes import wintypes
from pathlib import Path

bindir = Path(sys.argv[1])
root = bindir.parent
work = root / 'out' / 'eventsapi'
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
    unit = str(work / 'CustomerSelfTest.pas')

    # the pipe: subscribed, then a file opened over HTTP; the notification comes on the pipe. The client reads only
    # what is there (PeekNamedPipe): a handle without overlapping lets one call at a time, a blocked read would hold
    # up the writes
    pipe = open(instance()['pipe'], 'r+b', buffering=0)
    handle = msvcrt.get_osfhandle(pipe.fileno())
    lines = []
    pending = [b'']
    NEWLINE = bytes([10])

    def read_available(seconds):
        until = time.time() + seconds
        while time.time() < until:
            available = wintypes.DWORD()
            if ctypes.windll.kernel32.PeekNamedPipe(wintypes.HANDLE(handle), None, 0, None, ctypes.byref(available),
                                                    None) and available.value:
                pending[0] += pipe.read(available.value)
                while NEWLINE in pending[0]:
                    line, pending[0] = pending[0].split(NEWLINE, 1)
                    lines.append(json.loads(line.decode('utf-8')))
            else:
                time.sleep(0.05)

    pipe.write(b'{"jsonrpc":"2.0","id":5,"method":"ide/subscribe","params":{"events":["module.*"]}}' + NEWLINE)
    read_available(1)
    subscribed = any(line.get('id') == 5 and 'result' in line for line in lines)
    call('ide.openFile', {'path': unit})
    read_available(3)
    pushed = next((line for line in lines if line.get('method') == 'ide/event' and
                   line['params']['name'] == 'module.opened' and
                   line['params']['data'].get('path', '').endswith('CustomerSelfTest.pas')), None)
    print('kept:', [event['name'] for event in rpc('ide/events', {'since': 0, 'events': ['module.*']})['result']['events']])
    print('pipe:', subscribed, pushed, [line.get('params', {}).get('name') for line in lines])

    # HTTP: a long poll for module.closed, the file closed two seconds later
    since = rpc('ide/events', {'since': 0, 'events': ['none.at.all']})['result']['last']
    def close_later():
        try:
            call('file.close')
        except OSError:
            pass
    threading.Timer(2.0, close_later).start()
    started = time.time()
    polled = rpc('ide/events', {'since': since, 'events': ['module.closed'], 'timeout': 15000})['result']
    waited = time.time() - started
    print('poll: waited %.1fs' % waited, polled)

    checks = {
        'ide/subscribe answered': subscribed,
        'module.opened pushed on the pipe': pushed is not None,
        'ide/events waited for module.closed': len(polled['events']) == 1 and
        polled['events'][0]['name'] == 'module.closed' and 1.5 < waited < 14,
    }
    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('EVENTS API OK' if all(checks.values()) else 'EVENTS API FAILED')
finally:
    proc.kill()
