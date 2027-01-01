"""lumidbg on tests\\debugger\\threads\\Threaded: threads running into one breakpoint, a thread's own values, steps out of a
thread's routine, an access to nil, a package's code. Prints one line a check; exit code = failures.
--wsl=<distribution>: the Linux program and debugger, in that distribution (session.py); a child process too."""
import json, os, queue, subprocess, sys, threading
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8')
ROOT = Path(__file__).resolve().parents[2]
WSL = next((a.split('=', 1)[1] for a in sys.argv[1:] if a.startswith('--wsl=')), '')
SOURCE = (ROOT / 'tests' / 'debugger' / 'threads' / 'Threaded.pas').read_text(encoding='utf-8').splitlines()
EXE = ROOT / 'out' / 'tests' / 'debugger' / 'threads' / ('linux64/Threaded' if WSL else 'Threaded.exe')
failures = 0


def check(ok, name, detail=''):
    global failures
    print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ': ' + str(detail)), flush=True)
    failures += not ok


def linux(path):
    return '/mnt/' + str(path)[0].lower() + str(path)[2:].replace('\\', '/')


LUMIDBG = ['wsl', '-d', WSL, '--exec', linux(ROOT / 'bin' / 'linux64' / 'lumidbg')] if WSL else [str(ROOT / 'bin' / 'lumidbg.exe')]


def line_of(text):
    return next(i + 1 for i, line in enumerate(SOURCE) if text in line)


class Session:
    def __init__(self, *arguments, **environment):
        self.process = subprocess.Popen([*LUMIDBG, *arguments], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding='utf-8', bufsize=1,
                                        env=dict(os.environ, **environment))
        self.events, self.log = queue.Queue(), []
        threading.Thread(target=self.read, daemon=True).start()

    def read(self):
        for line in self.process.stdout:
            self.events.put(json.loads(line))
        self.events.put({'event': 'closed'})

    def send(self, cmd, **values):
        self.process.stdin.write(json.dumps({'cmd': cmd, **values}) + '\n')
        self.process.stdin.flush()

    def wait(self, kind, timeout=10):
        while True:
            try:
                event = self.events.get(timeout=timeout)
            except queue.Empty:
                return {}
            self.log.append(event)
            if event['event'] in (kind, 'exited', 'closed'):
                return event

    def ask(self, cmd, answer, **values):
        self.send(cmd, **values)
        return self.wait(answer)

    def value(self, expr, **values):
        return self.ask('eval', 'value', expr=expr, id=expr, **values).get('value')

    def output(self):
        return ''.join(e['text'] for e in self.log if e['event'] == 'output')

    def end(self):
        try:
            self.process.wait(10)
            return True
        except subprocess.TimeoutExpired:
            self.process.kill()
            return False


session = Session('run', str(EXE))
check(session.wait('ready')['event'] == 'ready', 'threads: ready')
every, third, nil = line_of('{ every thread }'), line_of('{ the third }'), line_of('{ nil }')
session.ask('break', 'breakpoint', file='Threaded.pas', line=every, condition='Number = 7')
session.ask('break', 'breakpoint', file='Threaded.pas', line=third)
stop = session.ask('continue', 'stopped')
check(stop.get('line') == third, 'threads: threads through a breakpoint whose condition never holds', stop)
names = {e['id']: e['name'] for e in session.log if e['event'] == 'threadname'}
check(names.get(stop.get('thread')) == 'worker3', "threads: the thread's name", names)
values = {expr: session.value(expr) for expr in ('Mine', 'Number', 'Total >= 200')}
check(values == {'Mine': '500', 'Number': '3', 'Total >= 200': 'True'}, "threads: the thread's own values", values)
check(session.value('Joined(\'ab\', 2)', calls=True) == "'abab'", "threads: a call into the program from a thread")
main = next(e['process'] for e in session.log if e['event'] == 'started')
main = next(e['id'] for e in session.log if e['event'] == 'thread' and WSL == '' or e.get('id') == main)
check(session.ask('thread', 'current', id=main).get('thread') == main and session.value('Mine') == '0',
      'threads: the main thread made the current one, its values')
stack = session.ask('stack', 'stack').get('frames', [])
check(any(f['routine'].lower().endswith('.main') for f in stack), "threads: the main thread's stack while it waits",
      [f['routine'] or f.get('module') for f in stack])
session.ask('thread', 'current', id=stop.get('thread'))
step = session.ask('next', 'stopped')
check(step.get('line') == third + 1 and step.get('thread') == stop.get('thread'), 'threads: a step in a thread', step)
session.send('clear', file='Threaded.pas', line=every)
# out of the thread's routine: the RTL, without lines of its own, then the thread's end; the program runs on
fault = session.ask('next', 'stopped')
told = [e for e in session.log if e['event'] == 'exception']
check(fault.get('reason') == 'exception' and fault.get('line') == nil and told and told[-1]['code'] == '$C0000005',
      'threads: an access to nil stops on its line', [fault, told])
frames = session.ask('stack', 'stack').get('frames', [])
check([f['routine'].lower() for f in frames[:2]] == ['threaded.touch', 'threaded.main'], 'threads: its call stack', frames[:3])
package = session.ask('runto', 'stopped', file='PartUnit.pas', line=12)
check(package.get('line') in (12, 13), 'threads: the exception told once, then a run to another unit', package)
check(session.value('AText') == "'한글'", 'threads: a Korean text', session.log[-1])
end = session.ask('continue', 'exited')
check(end.get('code') == 5, 'threads: the end', end)
output = session.output()
check('total 1200' in output and 'EAccessViolation' in output and ('from a child' in output or not WSL) and ('한글한글한글' in output or not WSL),
      'threads: every thread, the exception handled, the child, the text', output)
check(any(('librtl.so' if WSL else 'rtl.fpl') in e.get('path', '') for e in session.log if e['event'] == 'module'), 'threads: the packages it loads')
check(session.end(), 'threads: the debugger ends with the program')


def stops_of(stop, session):
    """The stops of a run, continued after each, until the program ends."""
    count = 0
    while stop.get('event') == 'stopped' and count < 2000:
        count += stop.get('reason') == 'breakpoint'
        stop = session.ask('continue', 'stopped')
    return count, stop


# six threads go through the breakpoint at once: while one steps over it, its int3 is out, and no other may pass
session = Session('run', str(EXE))
session.wait('ready')
session.ask('break', 'breakpoint', file='Threaded.pas', line=every, condition='Number = 3')
session.ask('break', 'breakpoint', file='Threaded.pas', line=nil)
count, stop = 0, session.ask('continue', 'stopped')
while stop.get('line') == every and count < 2000:
    count += 1
    stop = session.ask('continue', 'stopped')
check(count == 200, 'threads: no thread passes a breakpoint while another steps over it', count)
session.send('stop')
session.end()

# a step that another thread's breakpoint ends leaves nothing behind for the program
session = Session('run', str(EXE))
session.wait('ready')
session.ask('break', 'breakpoint', file='Threaded.pas', line=every)
stop = session.ask('continue', 'stopped')
steps = 0
while stop.get('event') == 'stopped' and steps < 400:
    steps += 1
    stop = session.ask('next', 'stopped')
session.ask('clear', 'breakpoint', file='Threaded.pas', line=every)
end = stops_of(stop, session)[1]
odd = [e['code'] for e in session.log if e['event'] == 'exception' and e['code'] != '$C0000005']
check(steps == 400 and not odd and end.get('code') == 5 and 'total 1200' in session.output(),
      'threads: steps of many threads, and the program ends as ever', [steps, odd[:3], end, session.output()])

# let go while threads step over a breakpoint: the program runs to its end
session = Session('run', str(EXE))
session.wait('ready')
session.ask('break', 'breakpoint', file='Threaded.pas', line=every, condition='Number = 7')
session.send('continue')
check(session.ask('detach', 'exited').get('detached') is True and session.end(), 'threads: let go of in the middle', session.log[-2:])

# stopped by the debugger in the middle; its pipe closed: nothing is left running
for how in ('stop', 'closed'):
    session = Session('run', str(EXE))
    session.wait('ready')
    session.ask('break', 'breakpoint', file='Threaded.pas', line=every)
    session.ask('continue', 'stopped')
    if how == 'stop':
        check(session.ask('stop', 'exited').get('event') == 'exited', 'threads: stop')
    else:
        session.process.stdin.close()
    check(session.end(), 'threads: the debugger ends (%s)' % how)
# a call that ends the program: the answer, then the end, and the debugger ends too
session = Session('run', str(EXE))
session.wait('ready')
session.ask('break', 'breakpoint', file='Threaded.pas', line=nil)
session.ask('continue', 'stopped')
session.send('eval', expr='Leave(7)', id='leave', calls=True)
end = session.wait('exited')
check(end.get('event') == 'exited' and end.get('code') == 7, 'threads: a call that ends the program', session.log[-3:])
check(session.end(), 'threads: the debugger ends after it')
# the same in a child process: that one ends, the program runs on
if not WSL:
    session = Session('run', str(EXE), '--spawn', LUMIDBG_CHILDREN='1')
    main = session.wait('started')['process']
    session.wait('ready')
    session.ask('break', 'breakpoint', file='Threaded.pas', line=nil)
    stop = session.ask('continue', 'stopped')
    check(stop.get('line') == nil and stop.get('process') not in (None, main), 'threads: a stop in a child process', stop)
    session.send('eval', expr='Leave(9)', id='leave', calls=True)
    stop = session.wait('stopped')
    ended = [e for e in session.log if e['event'] == 'process' and e.get('state') == 'exited']
    check([e.get('code') for e in ended] == [9] and stop.get('line') == nil and stop.get('process') == main,
          'threads: a call that ends the child, the program goes on', [ended, stop])
    session.ask('clear', 'breakpoint', file='Threaded.pas', line=nil)
    end = {}
    for _ in range(4):
        end = session.ask('continue', 'stopped')
        if end.get('event') in ('exited', 'closed'):
            break
    check(end.get('event') == 'exited' and end.get('code') == 5, 'threads: and ends itself', end)
    check(session.end(), 'threads: the debugger ends after both')
if WSL:
    left = subprocess.run(['wsl', '-d', WSL, '--exec', 'pgrep', '-x', 'Threaded'], capture_output=True, text=True).stdout
    check(left.strip() == '', 'threads: no program left', left)

covered = subprocess.run([*LUMIDBG, 'cover', str(ROOT / 'tests' / 'debugger' / 'threads'), str(EXE)], capture_output=True, text=True, encoding='utf-8',
                         stdin=subprocess.DEVNULL, timeout=60)
coverage = [json.loads(line) for line in covered.stdout.splitlines() if '"coverage"' in line]
hits = next((e for e in coverage if e['file'].lower().endswith('threaded.pas')), {})
check(third in hits.get('hit', []) and every in hits.get('hit', []) and len(coverage) == 2, 'threads: coverage', covered.stdout[-300:])
sys.exit(failures)
