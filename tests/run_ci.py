"""lumi ci init: the workflow of a repository with an application, its tests, a service and a signed program - and its
build, test and package steps run as they are written, in PowerShell, as a runner does.

python -I tests\\run_ci.py [lumi's folder]     (default bin; an installation's bin tells most)
Prints CI OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
BIN = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else ROOT / 'bin'
WORK = ROOT / 'out' / 'tests' / 'ci-work'
APP = "앱 it's"
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments):
    run = subprocess.run([str(BIN / 'lumi.exe'), *arguments, '--json'], capture_output=True, timeout=60)
    return run.returncode, json.loads(run.stdout.decode('utf-8', errors='replace').strip().splitlines()[-1])


def project(folder, name, settings, program):
    (WORK / folder).mkdir(parents=True)
    (WORK / folder / f'{name}.lumiproj').write_text(json.dumps({'main': f'{name}.fpr', **settings}), 'utf-8')
    (WORK / folder / f'{name}.fpr').write_text(program, 'utf-8')


def console(name):
    return f"program {name};\n{{$APPTYPE CONSOLE}}\nbegin\n  WriteLn('hello');\nend.\n"


def steps(text):
    """name -> script of the steps with a run: | block"""
    found = {}
    for name, script in re.findall(r"^      - name: (.+)\n(?:        (?!run:).*\n(?:          .*\n)*)*        run: \|\n((?:          .*\n)+)", text, re.M):
        name = name[1:-1].replace("''", "'") if name.startswith("'") else name
        found[name] = '\n'.join(line[10:] for line in script.splitlines())
    return found


def step(name):
    """as a runner runs it: in the repository, lumi on the path and nothing of this PC's toolchain"""
    system = os.environ['SystemRoot']
    environment = {k: v for k, v in os.environ.items() if k.upper() == 'LUMI_TOOLCHAIN' or
                   not k.upper().startswith('LUMI') and k.upper() != 'PATH'}
    environment['PATH'] = f'{BIN};{system}\\System32;{system}'
    script = "$ErrorActionPreference = 'stop'\n" + scripts[name] + '\nif ((Test-Path -LiteralPath variable:\\LASTEXITCODE)) { exit $LASTEXITCODE }\n'
    file = WORK / 'step.ps1'
    file.write_text(script, 'utf-8')
    run = subprocess.run([shutil.which('pwsh'), '-NoProfile', '-File', str(file)], cwd=WORK, env=environment, capture_output=True, timeout=120)
    return run.returncode, (run.stdout + run.stderr).decode('utf-8', errors='replace')


shutil.rmtree(WORK, ignore_errors=True)
(WORK / '.git').mkdir(parents=True)
project(APP, 'Shop', {'title': 'Shop', 'versionInfo': {'version': '1.0.0'}}, console('Shop'))
project('signed', 'Signed', {'sign': {'certificate': 'auto'}}, console('Signed'))
project('service', 'Service', {'server': 'config/server.json'}, console('Service'))
project('out/old', 'Old', {}, console('Old'))
project('tests/shop', 'ShopTests', {'paths': ['.']},
        'program ShopTests;\n{$APPTYPE CONSOLE}\nuses\n  LumiTests, Cases;\nbegin\n  RunTests;\nend.\n')
CASES = WORK / 'tests' / 'shop' / 'Cases.pas'
CASES.write_text('''unit Cases;
interface
uses
  fpcunit, testregistry;
type
  TCases = class(TTestCase)
  published
    procedure Adds;
  end;
implementation
procedure TCases.Adds;
begin
  CheckEquals(2, 1 + 1);
end;
initialization
  RegisterTest(TCases);
end.
''', 'utf-8')

# from a folder below: the file goes to the repository's top
code, answer = lumi('ci', 'init', str(WORK))
workflow = WORK / '.github' / 'workflows' / 'lumi.yml'
codes = sorted(d['code'] for d in answer['diagnostics'])
check(code == 0 and workflow.exists() and Path(answer['output']) == workflow, 'the workflow is written', answer)
check(codes == ['LUMI0091', 'LUMI0092'], 'the service and the signed program: told', answer)
text = workflow.read_text('utf-8')
scripts = steps(text)
check('Build Shop' in scripts and 'Build Signed' in scripts and 'Test ShopTests' in scripts and 'Package Shop' in scripts,
      'its steps', list(scripts))
kept = text.partition('- name: Keep the test results')[2].partition('- name:')[0]
check(text.count('continue-on-error: true') == 1 and 'continue-on-error: true' in kept, 'only the copy of the test results may fail', kept)
check('Service' not in text and 'Old' not in text and 'Package Signed' not in text, 'nothing of what is left out')
try:
    import yaml
    jobs = yaml.safe_load(text)['jobs']
    check(jobs['release']['needs'] == 'build' and len(jobs['build']['steps']) > 8, 'YAML')
except ImportError:
    print('[--]   YAML not read: no PyYAML')

workflow.write_text('mine', 'utf-8')
code, answer = lumi('ci', 'init', str(WORK / 'signed'))
check(code == 1 and answer['diagnostics'][0]['code'] == 'LUMI0090' and workflow.read_text('utf-8') == 'mine', "the user's file is kept", answer)
code, answer = lumi('ci', 'init', str(WORK / 'signed'), '--force')
text = workflow.read_text('utf-8')
check(code == 0 and 'Build Signed' in text and 'Shop' not in text and 'release:' not in text, '--force; one folder, no installer', answer)

for name in ('Build Shop', 'Test ShopTests', 'Package Shop', 'Gather the installers'):
    code, output = step(name)
    check(code == 0, 'step: ' + name, output[-1500:])
check((WORK / 'test-results' / 'tests-shop.xml').exists(), 'the test results')
check(len(list((WORK / 'installers').glob('*.exe'))) == 1, 'one installer gathered')

CASES.write_text(CASES.read_text('utf-8').replace('CheckEquals(2', 'CheckEquals(3'), 'utf-8')
code, output = step('Test ShopTests')
check(code == 3 and re.search(r'^::error file=.*Cases\.pas,line=13,', output, re.M), 'a failed test fails the step, at its line', (code, output[-1500:]))
CASES.write_text(CASES.read_text('utf-8').replace('1 + 1', '1 + Missing'), 'utf-8')
# written twice within the two seconds a unit's time tells apart: a later time
os.utime(CASES, (CASES.stat().st_atime, CASES.stat().st_mtime + 10))
code, output = step('Test ShopTests')
check(code == 1 and '::error file=' in output, 'so does one that does not compile', (code, output[-1500:]))

shutil.rmtree(WORK, ignore_errors=True)
print('CI OK' if not failures else f'CI FAILED: {failures}')
sys.exit(1 if failures else 0)
