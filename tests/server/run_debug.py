"""A service under the debugger as the IDE's F5 starts it: lumiserver run under lumidbg, a breakpoint in the service's package
(loaded later than the program starts), its values. Run after run_project.py: python -I tests/server/run_debug.py
"""
import http.client
import json
import os
from pathlib import Path
import queue
import subprocess
import sys
import threading
import time

ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT / 'out' / 'tests' / 'server' / 'project' / 'Stock'
SOURCE = 'Stock.Service.pas'
failures = 0


def check(ok, name, detail=''):
    global failures
    print(('[OK]   ' if ok else '[FAIL] ') + name + ('' if ok else f'  ({detail})'), flush=True)
    failures += not ok


environment = dict(os.environ)
environment['PATH'] = os.pathsep.join([str(ROOT / 'bin'), str(ROOT / 'third_party' / 'win64'), os.environ['PATH']])
# a thread variable in the package: it links with full debug information all the same
source = (PROJECT / SOURCE).read_text(encoding='utf-8')
if 'AskedTimes' not in source:
    source = source.replace('implementation\n', 'implementation\n\nthreadvar\n  AskedTimes: Integer;\n', 1)
    source = source.replace('  Query.Open;\n', '  AskedTimes := 41;\n  Query.Open;\n', 1)
    (PROJECT / SOURCE).write_text(source, encoding='utf-8')
built = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'build', str(PROJECT), '--debug'], capture_output=True, env=environment, timeout=300)
check(built.returncode == 0, 'the project builds', built.stdout.decode('utf-8', 'replace')[-600:])
config = PROJECT / 'config' / 'server.json'
line = next(number for number, text in enumerate((PROJECT / SOURCE).read_text(encoding='utf-8').splitlines(), 1)
            if 'Query.Open;' in text)

output = queue.Queue()
debugger = subprocess.Popen([str(ROOT / 'bin' / 'lumidbg.exe'), 'run', str(ROOT / 'bin' / 'lumiserver.exe'), 'run', str(config),
                             '--services', str(PROJECT / 'out'), '--developer'], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                            text=True, encoding='utf-8', bufsize=1, env=dict(environment, LUMIDBG_FOLDER=str(config.parent)))


def read():
    for text in debugger.stdout:
        output.put(text.strip())


threading.Thread(target=read, daemon=True).start()
seen = []


def wait_for(test, seconds=20):
    end = time.time() + seconds
    while time.time() < end:
        try:
            text = output.get(timeout=0.2)
        except queue.Empty:
            continue
        seen.append(text)
        try:
            event = json.loads(text)
        except ValueError:
            event = {'event': 'text', 'text': text}
        if test(event):
            return event
    return None


def send(**command):
    debugger.stdin.write(json.dumps(command) + '\n')
    debugger.stdin.flush()


try:
    ready = wait_for(lambda event: event.get('event') == 'ready')
    check(ready is not None, 'lumiserver starts under the debugger', seen[-5:])
    send(cmd='break', file=str(PROJECT / SOURCE), line=line)
    send(cmd='continue')
    listening = wait_for(lambda event: 'listening on 127.0.0.1:' in str(event))
    check(listening is not None, 'it serves', seen[-8:])
    if listening:
        port = int(str(listening.get('text')).split('listening on 127.0.0.1:')[1].split()[0].rstrip('"\\rn'))
        answers = []

        def ask():
            connection = http.client.HTTPConnection('127.0.0.1', port, timeout=60)
            connection.request('GET', '/stock/find?name=pen')
            answers.append(connection.getresponse().status)
        asking = threading.Thread(target=ask)
        asking.start()
        stopped = wait_for(lambda event: event.get('event') in ('stopped', 'exited'), 10)
        check(stopped is not None and stopped.get('line') == line and SOURCE in str(stopped.get('file')),
              "a breakpoint in the service's package", str(stopped) + str(seen[-8:]))
        send(cmd='eval', expr='ACall.User.Name', frame=0, id='name')
        value = wait_for(lambda event: event.get('id') == 'name', 10)
        check(value is not None and 'developer' in str(value.get('value')), 'its values', str(value))
        send(cmd='eval', expr='AskedTimes', frame=0, id='times')
        value = wait_for(lambda event: event.get('id') == 'times', 10)
        check(value is not None and str(value.get('value')) == '41', 'a thread variable of the package', str(value))
        send(cmd='stack')
        stack = wait_for(lambda event: event.get('event') == 'stack', 10)
        check('FindItems' in str(stack) and 'Server.Pipeline' in str(stack), 'the stack goes on into the server', str(stack)[:600])
        send(cmd='next')
        stepped = wait_for(lambda event: event.get('event') in ('stopped', 'exited'), 10)
        check(stepped is not None and stepped.get('line') == line + 1 and SOURCE in str(stepped.get('file')), 'a step in it', str(stepped))
        send(cmd='continue')
        asking.join(30)
        check(answers == [200], 'it goes on and answers', str(answers))
finally:
    send(cmd='stop')
    try:
        debugger.wait(15)
    except subprocess.TimeoutExpired:
        debugger.kill()
if '--events' in sys.argv:
    print(*(text for text in seen if 'thread' not in text and 'System32' not in text), sep='\n')
print('DEBUG FAILED' if failures else 'DEBUG OK')
sys.exit(failures)
