"""A program ends whatever its thread pool does: work that has begun gets TThreadPool.ExitTimeout to end, work that has
not begun does not begin, and what is left then is named (console, System.Log's file). Delphi 13 waits as long as it takes
(measured 2026-12-28): the same up to the limit.

python -I tests\\rtl\\poolexit\\run_poolexit.py [times]
Prints POOL EXIT OK, exit code 0, when every check passes. times: how often the cases of work that is left run."""

from pathlib import Path
import shutil
import subprocess
import sys
import time

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'out' / 'tests' / 'rtl' / 'poolexit'
FLAGS = subprocess.CREATE_NO_WINDOW
TIMES = int(sys.argv[1]) if len(sys.argv) > 1 else 5
failures = []


def check(ok, name, detail=''):
    if not ok:
        failures.append(name)
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:900]})' if not ok else ''))


def run(*arguments):
    began = time.time()
    process = subprocess.Popen([str(OUT / 'PoolExit.exe'), *map(str, arguments)], stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, creationflags=FLAGS)
    try:
        out, _ = process.communicate(timeout=40)
        code = process.returncode
    except subprocess.TimeoutExpired:
        process.kill()
        out, _ = process.communicate()
        code = 'hangs'
    return code, time.time() - began, out.decode('utf-8', 'replace')


built = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'build', str(Path(__file__).parent)], capture_output=True, timeout=600,
                       creationflags=FLAGS)
check(built.returncode == 0, 'the program builds', built.stdout.decode('utf-8', 'replace')[-900:])

NOTE = 'The program ended without'
if not failures:
    # work that ends in time: waited for, as in Delphi, and nothing is said
    for case, shown in (('short', 'task out'), ('five', 'task out'), ('sync', 'synchronized'), ('raise', ''), ('for', '')):
        code, took, out = run(case)
        check(code == 3 and shown in out and NOTE not in out and 'last finalization' in out, case, (code, took, out))
    code, took, out = run('queued')
    began, done = (int(word) for word in out.split('last finalization, began ')[1].split(' done '))
    check(code == 3 and began < 400 and began == done and took < 5, 'queued: what has begun ends, the rest does not begin',
          (code, took, out))
    code, took, out = run('thread')
    check(code == 3 and took < 2 and NOTE not in out, "thread: a thread of the program's own is not waited for", (code, took, out))

    # work that does not end: left after the time, with a note, the units finalized and the exit code kept
    for case, exit_code in (('never', 3), ('halt', 7), ('queuednever', 3), ('busy', 3), ('late', 3), ('own', 3)):
        bad = []
        for _ in range(TIMES):
            code, took, out = run(case, 300)
            # a pool of the program's own that nobody frees is not waited for
            noted = (NOTE in out) == (case != 'own')
            if code != exit_code or took > 4 or not noted or 'last finalization' not in out or (code != 7 and 'buffered' not in out):
                bad.append((code, round(took, 2), out))
        check(not bad, f'{case}: the program ends ({TIMES} times)', (len(bad), bad[:2]))
    code, took, out = run('never', 300)
    check('PoolExit.fpr (thread ' in out and ' line ' in out, 'the note says where the work began', out)
    code, took, out = run('never', 1500)
    check(1.4 < took < 4, 'ExitTimeout sets the time', took)

    # Halt in a task: the thread that ends the program is not waited for, and the work it does is not called left
    forever = 0xFFFFFFFF
    for case, timeout, least, most, left, shown in (
            ('in', None, 0, 3, 0, 'halting'),                  # the 10 seconds of the default are not used up
            ('in', forever, 0, 3, 0, 'halting'),
            ('inown', None, 0, 3, 0, 'own pool freed'),        # a pool that a unit of the program gives back
            ('inown', forever, 0, 3, 0, 'own pool freed'),
            ('infor', None, 0, 4, 0, 'halting'),               # the other threads of the loop end their work
            ('inother', None, 0.6, 3, 0, 'task out'),          # another task is waited for, as before
            ('inother', forever, 0.6, 3, 0, 'task out'),
            ('inwait', None, 0.4, 3, 0, 'inner out'),          # so is one the ending task had waited for
            ('innever', 1000, 1, 4, 1, 'task in'),             # up to the limit; only the other one is left
            ('inwaited', 1000, 1.4, 4, 1, 'inner in'),         # a task that waits for the one that ended the program
            ('infortask', 1000, 1, 4, 1, 'halting')):
        bad = []
        times = []
        for _ in range(TIMES):
            code, took, out = run(case, *([] if timeout is None else [timeout]))
            times.append(round(took, 2))
            noted = f'{NOTE} {left} task(s)' in out if left else NOTE not in out
            if code != 7 or not least <= took <= most or not noted or shown not in out or 'last finalization' not in out:
                bad.append((code, round(took, 2), out))
        limit = {None: 'default', forever: 'INFINITE'}.get(timeout, timeout)
        check(not bad, f'{case}, ExitTimeout {limit}: Halt in a task ends the program, {min(times)} to {max(times)} s ({TIMES} times)',
              (len(bad), bad[:2]))

    logs = OUT / 'logs'
    shutil.rmtree(logs, ignore_errors=True)
    run('never', 300, logs)
    text = ''.join(file.read_text(encoding='utf-8-sig') for file in logs.glob('*.log')) if logs.exists() else ''
    check(NOTE in text, "the note is in System.Log's file", text)
    shutil.rmtree(logs, ignore_errors=True)

print('POOL EXIT ' + ('FAILED: ' + ', '.join(failures) if failures else 'OK'))
sys.exit(1 if failures else 0)
