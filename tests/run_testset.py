"""lumi tests with several test projects: which run (--changed, --failed), how (--jobs, "parallel"), --shuffle and --watch.

In a Git repository of its own in out/tests. Prints TEST SET OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import queue
import shutil
import stat
import subprocess
import sys
import threading
import time

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'testset-work'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1200]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def git(*arguments):
    subprocess.run(['git', '-c', 'user.name=test', '-c', 'user.email=test@example.com', '-c', 'core.autocrlf=false', *arguments],
                   cwd=WORK, check=True, capture_output=True)


def commit():
    git('add', '-A')
    git('commit', '-q', '-m', 'state')


def write(name, text):
    path = WORK / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, 'utf-8')


def remove(folder):
    def writable(function, path, _):
        os.chmod(path, stat.S_IWRITE)
        function(path)
    if folder.exists():
        shutil.rmtree(folder, onerror=writable)


def lumi(*arguments, folder=WORK):
    run = subprocess.run([str(LUMI), 'tests', str(folder), '--json', *arguments], capture_output=True, timeout=600)
    text = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
    try:
        result = json.loads(text[-1])
    except (IndexError, ValueError):
        return run.returncode, {}, {'said': text, 'errors': run.stderr}
    projects = {p['project']: p for p in result.get('tests', {}).get('projects', [])}
    return run.returncode, projects, result


def unit(name, uses='', value='1'):
    return (f'unit {name};\ninterface\n{"uses " + uses + ";" if uses else ""}\nfunction {name}Value: Integer;\nimplementation\n'
            f'function {name}Value: Integer;\nbegin\n  Result := {value};\nend;\nend.\n')


def test_project(folder, uses, body, settings=None):
    """a test project of one class with a test for each of `body`'s items"""
    name = 'T' + folder.replace('/', '')
    write(f'{folder}/{name}.lumiproj', json.dumps({'main': f'{name}.fpr', 'paths': ['.', '..\\..\\source'], **(settings or {})}))
    write(f'{folder}/{name}.fpr', f'program {name};\n{{$APPTYPE CONSOLE}}\nuses\n  LumiTests, {name}Cases;\nbegin\n  RunTests;\nend.\n')
    write(f'{folder}/{name}Cases.pas', f'unit {name}Cases;\ninterface\nuses\n  LumiTests, System.SysUtils, Winapi.Windows{uses};\ntype\n  [Tests]\n'
          f'  {name}Tests = class\n  public\n' + ''.join(f'    [Test] procedure {test};\n' for test in body) + '  end;\nimplementation\n' +
          ''.join(f'procedure {name}Tests.{test};\nbegin\n  {statements}\nend;\n' for test, statements in body.items()) +
          f'initialization\n  RegisterTests([{name}Tests]);\nend.\n')


remove(WORK)
WORK.mkdir(parents=True)
write('.gitignore', 'out/\n')
write('source/Base.pas', unit('Base'))
write('source/Shop.Prices.pas', 'unit Shop.Prices;\ninterface\nfunction Price: Integer;\nimplementation\nuses Base;\n'
      'function Price: Integer;\nbegin\n  Result := BaseValue + 1;\nend;\nend.\n')
write('source/Other.pas', unit('Other'))
write('readme.txt', 'one')
write('app/App.lumiproj', json.dumps({'main': 'App.fpr'}))
write('app/App.fpr', 'program App;\nbegin\nend.\n')
test_project('tests/prices', ', Shop.Prices', {'Two': 'Check.Equal(2, Price);', 'More': 'Check.IsTrue(Price > 1);'})
test_project('tests/other', ', Other', {'One': 'Check.Equal(1, OtherValue);'})
test_project('tests/plain', '', {'Sum': 'Check.Equal(2, 1 + 1);'})
subprocess.run(['git', 'init', '-q', str(WORK)], check=True, capture_output=True)
commit()

ALL = {'tests\\prices', 'tests\\other', 'tests\\plain'}

# --- a folder: every test project below it ---
code, projects, result = lumi('--junit=' + str(WORK / 'out' / 'junit.xml'))
check(code == 0 and set(projects) == ALL and result['tests']['run'] == 4, 'a folder: every test project below, no others', result)
report = (WORK / 'out' / 'junit.xml').read_text('utf-8')
check('<testsuites tests="4" failures="0"' in report and report.count('<testcase') == 4 and
      not list((WORK / 'out').glob('*.part')), 'one JUnit file of them all', report)
code, projects, result = lumi(folder=WORK / 'app')
check(code == 3 or code == 1, 'a folder without a test project is not a success', result)

# --- what a change reaches ---
code, projects, result = lumi('--changed')
check(code == 0 and not projects and result['tests']['run'] == 0, 'nothing changed: none runs', result)

write('source/Base.pas', unit('Base', value='5'))
code, projects, result = lumi('--changed')
check(code == 3 and set(projects) == {'tests\\prices'}, 'a unit changed: the project that uses it through another', result)
check('Shop.Prices > Base changed' in projects.get('tests\\prices', {}).get('why', ''), 'and the way there', projects)
check(any('expected 2 but was 6' in d['message'] for d in result['diagnostics']), 'the failure is told', result)

# --- the ones that failed ---
code, projects, result = lumi('--failed')
check(code == 3 and projects['tests\\prices']['run'] == 1 and projects['tests\\plain']['run'] == 0, '--failed: that test alone', result)
write('source/Base.pas', unit('Base'))
code, projects, result = lumi('--failed')
check(code == 0 and projects['tests\\prices']['run'] == 1, '--failed: it passes now', result)
code, projects, result = lumi('--failed')
check(code == 0 and result['tests']['run'] == 0, '--failed: none left', result)
remove(WORK / 'tests' / 'other' / 'out')
code, projects, result = lumi('--failed')
check(code == 0 and projects['tests\\other']['run'] == 1, '--failed: a project that never ran runs whole', result)
write('source/Other.pas', unit('Other', value='does not compile'))
code, projects, result = lumi('--changed')
check(code == 1 and set(projects) == {'tests\\other'} and not projects['tests\\other']['ok'], 'a build that fails: exit code 1', result)
write('source/Other.pas', unit('Other'))
code, projects, result = lumi('--failed')
check(code == 0 and projects['tests\\other']['run'] == 1, '--failed after a failed build: every test of it', result)

# --- what units cannot tell ---
write('readme.txt', 'two')
code, projects, result = lumi('--changed')
check(code == 0 and set(projects) == ALL and 'readme.txt' in result['tests'].get('everything', ''), 'a file that is no unit: all of them, and why', result)
commit()
write('source/Fresh.pas', unit('Fresh'))
code, projects, result = lumi('--changed')
check(code == 0 and not projects, 'a new unit nobody uses reaches none', result)
(WORK / 'source' / 'Fresh.pas').unlink()
write('source/Gone.pas', unit('Gone'))
commit()
(WORK / 'source' / 'Gone.pas').unlink()
code, projects, result = lumi('--changed')
check(set(projects) == ALL and 'is gone' in result['tests'].get('everything', ''), 'a unit that is gone: all of them', result)
commit()

git('branch', 'before')
write('source/Other.pas', unit('Other') + '\n')
commit()
code, projects, result = lumi('--changed')
check(not projects, 'committed: no change since the last commit', result)
code, projects, result = lumi('--changed=before')
check(set(projects) == {'tests\\other'}, '--changed=branch: since the branch', result)
code, projects, result = lumi('--changed=nowhere')
check(code == 1 and any('nowhere' in d['message'] for d in result['diagnostics']), 'no such commit: an error, not none', result)

# git warns of the line ends it will change: a warning is no file
test_project('tests/plain', '', {'Sum': 'Check.Equal(2, 1 + 1);'}, {'testScripts': ['Later.test.js']})
write('tests/plain/Later.test.js', "test('later');\n")
commit()
git('config', 'core.autocrlf', 'true')
with open(WORK / 'source' / 'Other.pas', 'w', encoding='utf-8', newline='\n') as source:
    source.write(unit('Other') + '\n\n')
code, projects, result = lumi('--changed')
check(set(projects) == {'tests\\other'}, "git's warning of line ends is no file", result)
git('checkout', '--', '.')
with open(WORK / 'tests' / 'plain' / 'Later.test.js', 'w', encoding='utf-8', newline='\n') as source:
    source.write("test('later');\ntest('and this');\n")
code, projects, result = lumi('--changed')
check(set(projects) == {'tests\\plain'} and projects['tests\\plain']['why'] == 'Later.test.js changed', "a project's script: that project", result)
git('config', '--unset', 'core.autocrlf')
commit()

outside = ROOT / 'out' / 'tests' / 'testset-outside'
outside.mkdir(parents=True, exist_ok=True)
test_project('tests/plain', '', {'Sum': 'Check.Equal(2, 1 + 1);'}, {'paths': ['.', str(outside)]})
commit()
write('source/Other.pas', unit('Other'))
code, projects, result = lumi('--changed')
check(set(projects) == {'tests\\other', 'tests\\plain'} and 'outside the repository' in projects['tests\\plain']['why'],
      'sources outside the repository: that project always', result)
remove(outside)

# --- side by side ---
STAY = ("var Mutex := CreateMutexW(nil, False, 'lumi-testset-check');\n  var IsFirst := GetLastError <> ERROR_ALREADY_EXISTS;\n  Sleep(4000);\n"
        "  CloseHandle(Mutex);\n  Check.%s(IsFirst);")
for name in ('one', 'two', 'three'):
    test_project(f'side/{name}', '', {'Alone': STAY % 'IsTrue'}, {'parallel': False})
code, projects, result = lumi('--jobs=4', folder=WORK / 'side')
check(code == 0 and len(projects) == 3, '"parallel": false: never beside another', result)
for name in ('one', 'two', 'three'):
    test_project(f'side/{name}', '', {'Beside': STAY % 'IsTrue'})
code, projects, result = lumi('--jobs=3', folder=WORK / 'side')
check(code == 3 and sum(p['failed'] for p in projects.values()) >= 1, '--jobs=3: side by side', result)
code, projects, result = lumi('--jobs=1', folder=WORK / 'side')
check(code == 0, '--jobs=1: one after another', result)
remove(WORK / 'side')

# --- another order ---
NAMES = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H']
test_project('order', '', {name: f"WriteLn('ran {name}');\n  Check.IsTrue(True);" for name in NAMES})
subprocess.run([str(LUMI), 'tests', str(WORK / 'order')], check=True, capture_output=True, timeout=300)
program = next((WORK / 'order').glob('out/**/Torder.exe'))


def order(*arguments):
    text = subprocess.run([str(program), *arguments], capture_output=True, timeout=60).stdout.decode()
    seed = [json.loads(line)['seed'] for line in text.splitlines() if '"event":"shuffled"' in line]
    return [line[4] for line in text.splitlines() if line.startswith('ran ')], (seed or [None])[0]


plain, _ = order()
shuffled, seed = order('--shuffle=7')
again, _ = order('--shuffle=7')
check(plain == NAMES and shuffled != NAMES and sorted(shuffled) == NAMES and shuffled == again and seed == 7,
      '--shuffle=seed: another order, the same again', (plain, shuffled, again, seed))
_, chosen = order('--shuffle')
check(order('--shuffle')[1] is not None and chosen, '--shuffle: the seed is told', chosen)
said = subprocess.run([str(LUMI), 'tests', str(WORK / 'order'), '--shuffle'], capture_output=True, timeout=300).stdout.decode('utf-8', 'replace')
check('--shuffle=' in said, 'lumi tells it', said)

for arguments in (['--jobs=0'], ['--shuffle=x'], ['--only=A.B', '--failed']):
    run = subprocess.run([str(LUMI), 'tests', str(WORK), *arguments], capture_output=True, timeout=60)
    check(run.returncode == 2, f'refused: {" ".join(arguments)}', run.stdout)
code, projects, result = lumi('--only=TtestspricesTests.Two')
check(code == 1 and not projects, '--only with several projects: refused', result)
remove(WORK / 'order')
commit()

# --- again at each change ---
watch = subprocess.Popen([str(LUMI), 'tests', str(WORK), '--watch', '--changed'], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
lines = queue.Queue()
threading.Thread(target=lambda: [lines.put(line.decode('utf-8', 'replace').rstrip()) for line in watch.stdout], daemon=True).start()


def until(word, seconds=120):
    """the lines up to the next one with the word"""
    seen = []
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        try:
            seen.append(lines.get(timeout=1))
        except queue.Empty:
            continue
        if word in seen[-1]:
            return seen
    return seen + ['(nothing more)']


try:
    first = until('watching')
    check(any('nothing changed' in line for line in first), '--watch: begins', first)
    write('source/Base.pas', unit('Base', value='9'))
    second = until('watching')
    check(any('FAILED tests\\prices' in line for line in second) and not any('tests\\other' in line for line in second),
          'a saved unit: the project it reaches', second)
    write('source/Base.pas', unit('Base'))
    third = until('watching')
    check(any('ok     tests\\prices' in line for line in third), 'saved again: it passes', third)
    time.sleep(3)
    rest = list(lines.queue)
    check(not rest, 'quiet while nothing changes', (third, rest))
finally:
    watch.kill()
    watch.wait()

remove(WORK)
print('TEST SET OK' if not failures else f'TEST SET FAILED: {failures}')
sys.exit(1 if failures else 0)
