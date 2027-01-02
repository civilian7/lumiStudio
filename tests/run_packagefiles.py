"""Files that forms in packages read (file("...") in a .form): tests\\packagefiles, two packages with files of the same
names, each put in a folder of its own away from the program and loaded there - each form's values come from beside the
package its class is in (a base form's and a frame's from theirs), then from the program's folder, and the error names both.

python -I tests\\run_packagefiles.py
Prints PACKAGE FILES OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'packagefiles-work'
FLAGS = subprocess.CREATE_NO_WINDOW
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def build(folder):
    run = subprocess.run([str(LUMI), 'build', str(WORK / 'source' / folder), '--json'], capture_output=True, timeout=600,
                         creationflags=FLAGS)
    text = run.stdout.decode('utf-8', errors='replace')
    check(run.returncode == 0, 'build ' + folder, text[-1500:])
    return WORK / 'source' / folder / 'out' / 'debug'


def place(package, output, folder):
    """the package with its own files, in a folder of its own, as an installer that keeps modules apart puts them"""
    source = WORK / 'source' / folder
    target = WORK / 'run' / 'modules' / folder
    target.mkdir(parents=True)
    shutil.copy(output / package, target / package)
    for file in ('logo.png', 'texts/note.txt'):
        (target / file).parent.mkdir(exist_ok=True)
        shutil.copy(source / file, target / file)
    return target / package


def run_program(name, *arguments):
    report = WORK / 'report.txt'
    report.unlink(missing_ok=True)
    environment = {**os.environ, 'PATH': f"{ROOT / 'bin'};{ROOT / 'third_party' / 'win64'};{os.environ['PATH']}"}
    run = subprocess.run([str(WORK / 'run' / 'FilesApp.exe'), str(report), str(base), str(parts), *arguments], timeout=60,
                         env=environment, creationflags=FLAGS)
    lines = report.read_text('utf-8-sig').splitlines() if report.exists() else ['no report']
    print('\n'.join('         ' + line for line in lines))
    check(run.returncode == 0 and all(line.startswith('ok ') for line in lines), name, f'exit code {run.returncode}')


if WORK.exists():
    shutil.rmtree(WORK)
shutil.copytree(ROOT / 'tests' / 'packagefiles', WORK / 'source')
program, base_out, parts_out = build('app'), build('base'), build('parts')
if not failures:
    base = place('BasePkg.fpl', base_out, 'base')
    parts = place('PartsPkg.fpl', parts_out, 'parts')
    shutil.copy(program / 'FilesApp.exe', WORK / 'run')
    # the program's folder: what no package has, and files of the packages' names that are not to be taken
    (WORK / 'run' / 'texts').mkdir()
    (WORK / 'run' / 'texts' / 'note.txt').write_text('note beside the program', 'utf-8')
    (WORK / 'run' / 'common.txt').write_text('common beside the program', 'utf-8')
    run_program('each form reads beside its own package, then beside the program')

    (WORK / 'run' / 'texts' / 'note.txt').unlink()
    (parts.parent / 'texts' / 'note.txt').unlink()
    run_program('a file in neither place: both are named', 'without')

print('PACKAGE FILES OK' if not failures else f'PACKAGE FILES: {len(failures)} FAILED: ' + ', '.join(failures))
sys.exit(1 if failures else 0)
