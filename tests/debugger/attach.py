"""lumidbg attach on a running tests\\debugger\\Debuggee (--wait: it sleeps 3 s): attached, a breakpoint after
the sleep hit, its value read, the end. Prints one line a check; exit code = failures."""
import json, subprocess, sys, threading, queue, time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EXE = ROOT / 'out' / 'tests' / 'debugger' / 'Debuggee.exe'
failures = 0


def check(ok, name, detail=''):
    global failures
    print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ': ' + str(detail)), flush=True)
    if not ok:
        failures += 1


program = subprocess.Popen([str(EXE), '--wait'], stdout=subprocess.DEVNULL, cwd=str(EXE.parent))
time.sleep(0.5)
debugger = subprocess.Popen([str(ROOT / 'bin' / 'lumidbg.exe'), 'attach', str(program.pid)], stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, text=True, encoding='utf-8', bufsize=1)
events = queue.Queue()


def read_events():
    try:
        for line in debugger.stdout:
            if line.strip():
                try:
                    events.put(json.loads(line))
                except ValueError:
                    events.put(line)
    except (OSError, ValueError):
        pass


threading.Thread(target=read_events, daemon=True).start()


def send(command):
    debugger.stdin.write(json.dumps(command) + '\n')
    debugger.stdin.flush()


def wait_for(kind, seconds=10):
    deadline = time.time() + seconds
    while time.time() < deadline:
        try:
            event = events.get(timeout=0.2)
        except queue.Empty:
            continue
        if isinstance(event, dict) and event.get('event') in (kind, 'error') and (event.get('event') == kind or kind != 'error'):
            if event.get('event') == kind:
                return event
            print('  ', event)
    return None


ready = wait_for('ready')
check(ready is not None, 'attach: ready')
send({'cmd': 'break', 'file': 'Debuggee.pas', 'line': 30})
verified = wait_for('breakpoint')
check(verified is not None and verified.get('verified'), 'attach: breakpoint', verified)
send({'cmd': 'continue'})
stopped = wait_for('stopped')
check(stopped is not None and stopped.get('line') == 30, 'attach: stopped after the sleep', stopped)
send({'cmd': 'eval', 'expr': 'Total', 'frame': 0, 'id': 'v'})
value = wait_for('value')
check(value is not None and str(value.get('value')) == '7', 'attach: value', value)
send({'cmd': 'detach'})
detached = wait_for('exited')
check(detached is not None and detached.get('detached'), 'attach: detached', detached)
try:
    code = program.wait(10)
except subprocess.TimeoutExpired:
    program.kill()
    code = None
check(code == 7, 'attach: the program ran on to its end', code)
debugger.wait(10)
sys.exit(failures)
