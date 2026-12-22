"""lumi tests: a test that hangs is stopped and named, one that ends the program is not taken for a success.

Prints TEST LIMIT OK, exit code 0, when every check passes."""

import json
from pathlib import Path
import shutil
import subprocess
import sys
import time

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'testlimit-work'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments):
    started = time.monotonic()
    run = subprocess.run([str(LUMI), 'tests', str(WORK), '--json', *arguments], capture_output=True, timeout=120)
    result = json.loads(run.stdout.decode('utf-8', errors='replace').strip().splitlines()[-1])
    return run.returncode, [d for d in result['diagnostics'] if d['severity'] == 'error'], time.monotonic() - started


def project(body, settings=None):
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    (WORK / 'Limit.lumiproj').write_text(json.dumps({'main': 'Limit.fpr', 'paths': ['.'], **(settings or {})}), 'utf-8')
    (WORK / 'Limit.fpr').write_text('program Limit;\n{$APPTYPE CONSOLE}\nuses\n  LumiTests, LimitTests;\nbegin\n  RunTests;\nend.\n', 'utf-8')
    (WORK / 'LimitTests.pas').write_text('''unit LimitTests;
interface
uses
  Winapi.Windows, System.SysUtils, fpcunit, testregistry;
type
  TLimitTests = class(TTestCase)
  published
    procedure First;
    procedure Second;
    procedure Third;
  end;
implementation
procedure TLimitTests.First;
begin
  CheckTrue(True);
end;
procedure TLimitTests.Second;
begin
  %s
end;
procedure TLimitTests.Third;
begin
  CheckTrue(True);
end;
initialization
  RegisterTest(TLimitTests);
end.
''' % body, 'utf-8')


def says(errors, text):
    return any('TLimitTests.Second' in e['message'] and text in e['message'] and e['line'] == 17 for e in errors)


project('Sleep(60000);', {'testTimeout': 2})
code, errors, seconds = lumi('--junit=' + str(WORK / 'junit.xml'))
check(code == 3 and says(errors, 'nothing for 2 seconds') and seconds < 50, "a test that hangs: the project's limit", (code, errors, seconds))
check(any('did not run to their end' in e['message'] for e in errors), 'the tests after it did not run: told', errors)
report = (WORK / 'junit.xml').read_text('utf-8')
check('tests="2"' in report and 'errors="1"' in report, 'JUnit: an error', report)
code, errors, seconds = lumi('--timeout=3', '--coverage')
check(code == 3 and says(errors, 'nothing for 3 seconds') and seconds < 50, 'under the coverage: --timeout', (code, errors, seconds))

project('Halt(5);')
code, errors, _ = lumi()
check(code == 3 and says(errors, 'exit code 5'), 'a test that ends the program', (code, errors))
code, errors, _ = lumi('--coverage')
check(code == 3 and says(errors, 'exit code 5'), 'the same under the coverage', (code, errors))

project('Sleep(1500);')
code, errors, _ = lumi('--timeout=0')
check(code == 0 and not errors, 'no limit: a slow test passes', (code, errors))

running = subprocess.run(['tasklist', '/fi', 'imagename eq Limit.exe'], capture_output=True, text=True, errors='replace').stdout
check('Limit.exe' not in running, 'no program left behind', running)
shutil.rmtree(WORK, ignore_errors=True)
print('TEST LIMIT OK' if not failures else f'TEST LIMIT FAILED: {failures}')
sys.exit(1 if failures else 0)
