"""A program packed after the build ("compressProgram"): off unless the project says so, smaller and running when it does,
its lines in the .dbg beside it, what lumi package reads of a program read all the same, and the cases that are not packed.

python -I tests\\run_compress.py
Prints COMPRESS OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'compress-work'
UNATTENDED = dict(os.environ, LUMI_UNATTENDED='1')
SOURCE = '''program Crash;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.Classes;

threadvar
  Mine: Integer;

procedure Inner(A: Integer);
begin
  if A > 0 then
    raise Exception.Create('on purpose');
end;

begin
  Mine := 5;
  var Other := 0;
  var Thread := TThread.CreateAnonymousThread(procedure begin Mine := 7; Other := Mine; end);
  Thread.FreeOnTerminate := False;
  Thread.Start;
  Thread.WaitFor;
  Thread.Free;
  try
    Inner(1);
  except
    on E: Exception do
      WriteLn('caught ', E.Message, ' ', Mine, ' ', Other);
  end;
  if ParamCount = 0 then
    Inner(1);
end.
'''
LINE = SOURCE.splitlines().index("    raise Exception.Create('on purpose');") + 1
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments):
    run = subprocess.run([str(LUMI), *map(str, arguments)], capture_output=True, timeout=300, cwd=WORK)
    return run.returncode, (run.stdout + run.stderr).decode('utf-8', errors='replace')


def project(name, source=SOURCE, main='Crash.fpr', **options):
    folder = WORK / name
    folder.mkdir(parents=True, exist_ok=True)
    (folder / main).write_text(source, encoding='utf-8')
    (folder / 'Crash.lumiproj').write_text(json.dumps({'main': main, 'reportExceptions': True, **options}), encoding='utf-8')
    return folder


def packed(path):
    data = path.read_bytes()[:2048]
    return b'UPX0' in data and b'UPX1' in data


def crash(program, *beside):
    """run in a folder of its own: its report"""
    alone = WORK / 'alone'
    shutil.rmtree(alone, ignore_errors=True)
    alone.mkdir()
    for file in (program, *beside):
        shutil.copy(file, alone)
    subprocess.run([str(alone / program.name)], capture_output=True, timeout=60, env=UNATTENDED)
    found = list(alone.glob('*.crash.txt'))
    return (found[0], found[0].read_text(encoding='utf-8-sig')) if found else (None, '')


shutil.rmtree(WORK, ignore_errors=True)
WORK.mkdir(parents=True)

# ---- off is the default ----
plain = project('plain') / 'out' / 'debug' / 'Crash.exe'
code, text = lumi('build', WORK / 'plain')
check(code == 0 and not packed(plain) and not plain.with_suffix('.dbg').exists(), 'not asked for: not packed, no .dbg', text)

# ---- each level: smaller, and it runs (threads, threadvars, exceptions) ----
sizes = {}
for level in 'fast', 'normal', 'best':
    program = project(level, compressProgram=level) / 'out' / 'debug' / 'Crash.exe'
    code, text = lumi('build', WORK / level)
    check(code == 0 and packed(program), level + ': packed', text)
    sizes[level] = program.stat().st_size
    run = subprocess.run([str(program), 'quiet'], capture_output=True, timeout=60, env=UNATTENDED)
    check(run.returncode == 0 and b'caught on purpose 5 7' in run.stdout, level + ': it runs', run)
check(plain.stat().st_size > sizes['fast'] > sizes['normal'] >= sizes['best'], 'smaller, level by level', (plain.stat().st_size, sizes))

# ---- its lines: in the .dbg ----
program = WORK / 'normal' / 'out' / 'debug' / 'Crash.exe'
debug = program.with_suffix('.dbg')
check(debug.exists(), 'its debug information is beside it')
file, text = crash(program, debug)
check(f'line {LINE} of' in text, 'the lines when the .dbg is there', text)
file, text = crash(program)
check(f'line {LINE} of' not in text and 'Debug file: Crash.dbg ' in text, 'addresses and the .dbg\'s name without it', text)
code, lines = lumi('dbg', 'lines', file, debug)
check(code == 0 and re.search(rf'(?im)^Address: .*Inner.*line {LINE} of Crash\.fpr', lines), 'lumi dbg lines finds them', lines)
code, lines = lumi('dbg', 'lines', file, WORK / 'best' / 'out' / 'debug' / 'Crash.dbg')
check(code == 1 and 'another build' in lines or debug.read_bytes() == (WORK / 'best' / 'out' / 'debug' / 'Crash.dbg').read_bytes(),
      'a .dbg of another build is refused', lines)

# ---- built again only when something changed ----
code, text = lumi('build', WORK / 'normal')
check(code == 0 and 'up to date' in text and packed(program), 'up to date', text)
code, text = lumi('build', WORK / 'normal', '--debug')
check(code == 0 and not packed(program), 'a build for the debugger is not packed', text)
code, text = lumi('build', WORK / 'normal')
check(code == 0 and packed(program), 'the next one is again', text)
project('normal')
code, text = lumi('build', WORK / 'normal')
check(code == 0 and not packed(program) and not debug.exists(), 'turned off: as if it had never been on', text)

# ---- the events come after it ----
folder = project('events', compressProgram='fast', postBuild=['copy /y "$(OUTPUTPATH)" copied.exe >nul'])
code, text = lumi('build', folder)
check(code == 0 and packed(folder / 'copied.exe'), 'postBuild gets the packed program', text)

# ---- the events turned off, their commands kept; a configuration's own over the project's ----
folder = project('eventsoff', preBuild=['echo 1 > pre.txt'], postBuild=['echo 1 > post.txt'], preBuildDisabled=True,
                 configurations={'Debug': {}, 'Release': {'preBuildDisabled': False, 'postBuildDisabled': True}})
code, text = lumi('build', folder, '--config=Debug')
check(code == 0 and not (folder / 'pre.txt').exists() and (folder / 'post.txt').exists(), 'preBuildDisabled: postBuild alone runs', text)
(folder / 'post.txt').unlink(missing_ok=True)
code, text = lumi('build', folder, '--config=Release')
check(code == 0 and (folder / 'pre.txt').exists() and not (folder / 'post.txt').exists(), 'a configuration turns one on and the other off', text)

# ---- a configuration's own ----
folder = project('configured', configurations={'Debug': {}, 'Release': {'compressProgram': 'fast', 'stripSymbols': True, 'reportExceptions': False}})
code, text = lumi('build', folder, '--config=Release')
check(code == 0 and packed(folder / 'out' / 'release' / 'Crash.exe') and not (folder / 'out' / 'release' / 'Crash.dbg').exists(), 'Release alone, without symbols: packed, no .dbg', text)
code, text = lumi('build', folder, '--config=Debug')
check(code == 0 and not packed(folder / 'out' / 'debug' / 'Crash.exe'), 'its Debug is not', text)

# ---- not a program, not a level ----
library = 'library Crash;\n\nfunction One: Integer; stdcall;\nbegin\n  Result := 1;\nend;\n\nexports\n  One;\n\nbegin\nend.\n'
folder = project('library', library, compressProgram='fast', reportExceptions=False)
for again in 'built', 'up to date':
    code, text = lumi('build', folder)
    check(code == 0 and not packed(folder / 'out' / 'debug' / 'Crash.dll') and (again == 'built' or again in text), 'a library is left as it is: ' + again, text)
folder = project('wrong', compressProgram='huge')
code, text = lumi('build', folder)
check(code != 0 and 'LUMI0013' in text, 'an unknown level is an error', text)

# ---- what lumi package gathers: the packages and libraries a packed program runs on ----
shown = {}
for name, options in ('dist-plain', {}), ('dist-packed', {'compressProgram': 'fast'}):
    folder = project(name, runtimePackages=True, **options)
    code, text = lumi('package', folder, '--dist')
    dist = folder / 'out' / 'dist'
    shown[name] = sorted(p.relative_to(dist).as_posix() for p in dist.rglob('*') if p.is_file()) if dist.exists() else []
    check(code == 0, name + ': packaged', text)
check(shown['dist-plain'] == shown['dist-packed'] and any(f.endswith('.fpl') for f in shown['dist-packed']), 'the same files as unpacked', shown)
check(packed(WORK / 'dist-packed' / 'out' / 'dist' / 'Crash.exe'), 'the program in it is packed')
run = subprocess.run([str(WORK / 'dist-packed' / 'out' / 'dist' / 'Crash.exe'), 'quiet'], capture_output=True, timeout=60, env=UNATTENDED)
check(run.returncode == 0 and b'caught on purpose 5 7' in run.stdout, 'and runs on its packages', run)

print('COMPRESS OK' if not failures else f'COMPRESS FAIL failures={len(failures)}')
sys.exit(1 if failures else 0)
