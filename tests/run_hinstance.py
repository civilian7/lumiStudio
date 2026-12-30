"""HInstance is the module a unit is linked into, MainInstance the program, ProgramInstance the program or the library
that has a platform of its own: tests\\hinstance built and run as a program without packages, linked with a package,
loading it, and as a library.

python -I tests\\run_hinstance.py
Prints HINSTANCE OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
WORK = ROOT / 'out' / 'tests' / 'hinstance-work'
FLAGS = subprocess.CREATE_NO_WINDOW
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def build(folder):
    run = subprocess.run([str(ROOT / 'bin' / 'lumi.exe'), 'build', str(WORK / folder), '--json'], capture_output=True,
                         timeout=900, creationflags=FLAGS)
    text = run.stdout.decode('utf-8', errors='replace').strip()
    check(run.returncode == 0, f'{folder}: build', text[-1500:])


def found(folder, name):
    """the output, beside the project (out) or under the platform's out\\tests"""
    return next((path for path in (WORK / folder).rglob(name)), None)


def expected(own, main, program):
    return [f'HInstance {own}', f'SysInit {own}', f'class {own}', f'MainInstance {main}', f'ProgramInstance {program}',
            'resource the text of the unit', f'window {program}', 'kind record']


def run(folder, name, wanted, *arguments):
    program = found(folder, name)
    if program is None:
        return check(False, f'{folder}: {name} is there')
    environment = {**os.environ, 'PATH': f"{ROOT / 'bin'};{ROOT / 'third_party' / 'win64'};{os.environ['PATH']}"}
    done = subprocess.run([str(program), *map(str, arguments)], capture_output=True, timeout=60, env=environment,
                          creationflags=FLAGS)
    lines = done.stdout.decode('utf-8', errors='replace').split('\n')
    lines = [line.strip() for line in lines if line.strip()]
    check(done.returncode == 0 and lines == wanted, f'{folder}: what each is', (done.returncode, lines, done.stderr[-300:]))


if WORK.exists():
    shutil.rmtree(WORK)
shutil.copytree(ROOT / 'tests' / 'hinstance', WORK)
for project in ('static', 'library', 'linked', 'loader'):
    build(project)
run('static', 'StaticApp.exe', expected('StaticApp.exe', 'StaticApp.exe', 'StaticApp.exe'))
library = found('library', 'OwnLibrary.dll')
check(library is not None, 'library: OwnLibrary.dll is there')
if library:
    run('static', 'StaticApp.exe', expected('StaticApp.exe', 'StaticApp.exe', 'StaticApp.exe') +
        expected('OwnLibrary.dll', 'none', 'OwnLibrary.dll'), library)
run('linked', 'LinkedApp.exe', expected('OwnPkg.fpl', 'LinkedApp.exe', 'LinkedApp.exe'))
run('loader', 'LoaderApp.exe', expected('OwnPkg.fpl', 'LoaderApp.exe', 'LoaderApp.exe'))

print('HINSTANCE OK' if not failures else f'{len(failures)} FAILED')
sys.exit(1 if failures else 0)
