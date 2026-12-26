"""lumi ci run: a commit built, tested and packaged in a clone of its own - what is not committed is neither built nor
touched, a failed and a hanging step are told and the others go on, --only-new, --fetch, --keep, a wrong commit.

Prints CI RUN OK, exit code 0, when every check passes."""

import ctypes
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = Path(os.environ.get('LUMI_EXE', ROOT / 'bin' / 'lumi.exe'))
WORK = ROOT / 'out' / 'tests' / 'ci-run-work'
REPO = WORK / '저장소'
OUT = WORK / 'runs'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def git(folder, *arguments):
    return subprocess.run(['git', '-C', str(folder), '-c', 'user.name=t', '-c', 'user.email=t@example.com', *arguments], check=True,
                          capture_output=True).stdout.decode('utf-8').strip()


def commit(folder, subject):
    git(folder, 'add', '-A')
    git(folder, 'commit', '-q', '-m', subject)
    return git(folder, 'rev-parse', 'HEAD')


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, 'utf-8')


def run(folder, *arguments):
    """exit code, lumi's answer, the run's result.json (None: no run)"""
    done = subprocess.run([str(LUMI), 'ci', 'run', str(folder), f'--out={OUT}', *arguments, '--json'], capture_output=True, timeout=900)
    answer = json.loads(done.stdout.decode('utf-8', 'replace').strip().splitlines()[-1])
    file = Path(answer['output']) if answer.get('output') else None
    return done.returncode, answer, (json.loads(file.read_text('utf-8')) if file and file.is_file() else None)


def runs():
    return sorted(OUT.iterdir()) if OUT.is_dir() else []


def step(result, project, kind):
    return next((s for s in result['steps'] if s['project'] == project and s['step'] == kind), None)


APP = "program App;\n{$APPTYPE CONSOLE}\nbegin\n  WriteLn('%s');\nend.\n"
TESTS = """program AppTests;
{$APPTYPE CONSOLE}
uses
  LumiTests, Cases;
begin
  RunTests;
end.
"""
CASES = """unit Cases;
interface
uses
  System.SysUtils, fpcunit, testregistry;
type
  TSumTests = class(TTestCase)
  published
    procedure Adds;
  end;
implementation
procedure TSumTests.Adds;
begin
  %s
end;
initialization
  RegisterTest(TSumTests);
end.
"""

if WORK.exists():
    subprocess.run(['cmd', '/c', 'rmdir', '/s', '/q', str(WORK)], check=False)
write(REPO / '.gitignore', 'out/\n')
write(REPO / 'app' / 'App.lumiproj', '{ "main": "App.fpr" }')
write(REPO / 'app' / 'App.fpr', APP % 'one')
git(WORK, 'init', '-q', '-b', 'main', str(REPO))
first = commit(REPO, '첫 커밋')

code, answer, result = run(WORK / 'nowhere')
check(code == 1 and result is None, 'a folder that is not there', answer)
code, answer, result = run(REPO, '--commit=nothing-like-it')
check(code == 1 and answer['diagnostics'][0]['code'] == 'LUMI0093' and not runs(), 'a commit that is not there leaves no run', answer)
check(subprocess.run([str(LUMI), 'ci', 'run', str(REPO), '--ony-new'], capture_output=True).returncode == 2, 'a misspelt option')

# what is being worked on does not compile, and is not what is built
write(REPO / 'app' / 'App.fpr', 'no program\n')
code, answer, result = run(REPO / 'app')
check(code == 0 and result and result['ok'] and result['commit'] == first and result['subject'] == '첫 커밋', 'the commit is built', answer)
check(step(result, 'app', 'build')['ok'] and step(result, 'app', 'package') is not None, 'build and package', result['steps'])
folder = runs()[0]
check(all((folder / a).exists() for a in result['artifacts']) and any(a.endswith('.exe') for a in result['artifacts']), 'the installer is kept',
      result['artifacts'])
check(all((folder / s['log']).is_file() for s in result['steps']), 'each step has its log')
check(not (folder / 'source').exists(), 'the clone is gone')
check(git(REPO, 'status', '--porcelain') == 'M app/App.fpr' and (REPO / 'app' / 'App.fpr').read_text() == 'no program\n'
      and not (REPO / 'app' / 'out').exists(), "the repository's own files are as they were", git(REPO, 'status', '--porcelain'))

code, answer, result = run(REPO, '--only-new')
check(code == 0 and len(runs()) == 1 and Path(answer['output']).parent == folder, '--only-new: a commit built before', answer)

# a project that fails, a test that fails, and one that goes well
write(REPO / 'app' / 'App.fpr', APP % 'two')
write(REPO / 'broken' / 'Broken.lumiproj', '{ "main": "Broken.fpr" }')
write(REPO / 'broken' / 'Broken.fpr', 'program Broken;\nbegin\n  Nothing;\nend.\n')
write(REPO / 'tests' / 'AppTests.lumiproj', '{ "main": "AppTests.fpr" }')
write(REPO / 'tests' / 'AppTests.fpr', TESTS)
write(REPO / 'tests' / 'Cases.pas', CASES % 'CheckEquals(3, 1 + 1);')
second = commit(REPO, 'two')
code, answer, result = run(REPO, '--only-new')
check(code == 1 and result['commit'] == second and not result['ok'], 'a commit that fails', answer)
check(step(result, 'app', 'build')['ok'] and step(result, 'app', 'package')['ok'], 'the others go on', result['steps'])
broken = step(result, 'broken', 'build')
check(not broken['ok'] and broken['errors'] >= 1 and broken['message'].startswith('broken\\Broken.fpr(3,') and step(result, 'broken', 'package') is None,
      'where it does not compile, and no installer of it', broken)
tests = step(result, 'tests', 'tests')
check(not tests['ok'] and 'artifacts/tests/tests.xml' in result['artifacts'], 'a failed test, with its results', tests)
check(sorted(d['code'] for d in answer['diagnostics']) == ['LUMI0094', 'LUMI0094'], 'both are told', answer['diagnostics'])
code, answer, result = run(REPO, '--only-new')
check(code == 1 and len(runs()) == 3, '--only-new: one that failed is built again', len(runs()))

# from a server: what somebody else pushed, and the oldest run goes
clone = WORK / 'clone'
git(WORK, 'clone', '-q', str(REPO), str(clone))
git(REPO, 'rm', '-q', '-r', 'broken', 'tests')
third = commit(REPO, 'three')
code, answer, result = run(clone, '--fetch', '--keep=2')
check(code == 0 and result['commit'] == third and git(clone, 'rev-parse', 'HEAD') == second, '--fetch: what was pushed, nothing checked out', answer)
check(len(runs()) == 2 and folder not in runs(), '--keep=2', runs())
code, answer, result = run(clone, '--commit=main', '--fetch', '--only-new')
check(code == 0 and result['commit'] == third, "a branch is the server's", answer)

# a test that hangs
write(REPO / 'tests' / 'AppTests.lumiproj', '{ "main": "AppTests.fpr", "testTimeout": 0 }')
write(REPO / 'tests' / 'AppTests.fpr', TESTS)
write(REPO / 'tests' / 'Cases.pas', CASES % 'Sleep(600000);')
commit(REPO, 'four')
code, answer, result = run(REPO / 'tests', '--timeout=1')
hung = step(result, 'tests', 'tests') if result else None
check(code == 1 and hung and hung['stopped'] and 55 <= hung['seconds'] < 150, 'a step that says nothing is stopped', hung)
check(not (runs()[-1] / 'source').exists() and result['warnings'] == [], 'what it had started is stopped too: the clone could be deleted',
      result['warnings'])

# a clone somebody has a file open of; a run that was cut off; one that is at work
shutil.rmtree(REPO / 'tests')
commit(REPO, 'five')
left, cut, busy = OUT / '20200101-000000-aaaaaaaa', OUT / '20200101-000001-bbbbbbbb', OUT / '20200101-000002-cccccccc'
write(left / 'result.json', '{"ok": true, "commit": "a"}')
write(left / 'source' / 'held.txt', 'x')
write(cut / 'running', '')
write(cut / 'source' / 'a.txt', 'x')
write(busy / 'running', '')
write(busy / 'source' / 'a.txt', 'x')
kernel = ctypes.WinDLL('kernel32', use_last_error=True)
kernel.CreateFileW.restype = ctypes.c_void_p
kernel.CreateFileW.argtypes = [ctypes.c_wchar_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_void_p]
kernel.CloseHandle.argtypes = [ctypes.c_void_p]
held = [kernel.CreateFileW(str(file), 0x80000000, 0, None, 3, 0, None) for file in (left / 'source' / 'held.txt', busy / 'running')]
code, answer, result = run(REPO, '--keep=0')
check(code == 0 and [d['code'] for d in answer['diagnostics']] == ['LUMI0096'] and len(result['warnings']) == 1 and str(left) in result['warnings'][0],
      'a clone that cannot be deleted is told, in the result too', answer)
check(not cut.exists() and (busy / 'source' / 'a.txt').exists(), 'a run that was cut off goes, one at work stays')
for handle in held:
    kernel.CloseHandle(handle)
code, answer, result = run(REPO, '--keep=0')
check(code == 0 and result['warnings'] == [] and not (left / 'source').exists() and left.exists() and not busy.exists(), 'the next run deletes it', answer)
check(not list(OUT.glob('*/running')) and not list(OUT.glob('*/source')), 'nothing is left')

print('CI RUN OK' if not failures else f'CI RUN FAILED: {failures}')
sys.exit(1 if failures else 0)
