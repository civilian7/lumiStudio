"""The debug information of a program: inside it, compressed, or in a .dbg beside it ("debugFile"), and the
lines lumi dbg lines finds for the exception report of a program that went out without its .dbg. With LUMI_WSL (a
distribution) and the library for Linux, the same of a program for Linux.

Prints DEBUG FILE OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'debugfile-work'
SOURCE = '''program Crash;

{$APPTYPE CONSOLE}

uses
  System.SysUtils;

procedure Inner(A: Integer);
begin
  if A > 0 then
    raise Exception.Create('on purpose');
end;

begin
  Inner(ParamCount + 1);
  WriteLn('not here');
end.
'''
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments):
    run = subprocess.run([str(LUMI), *map(str, arguments)], capture_output=True, timeout=170, cwd=WORK)
    return run.returncode, (run.stdout + run.stderr).decode('utf-8', errors='replace')


def build(name, source=SOURCE, **options):
    folder = WORK / name
    folder.mkdir(parents=True)
    (folder / 'Crash.fpr').write_text(source, encoding='utf-8')
    (folder / 'Crash.lumiproj').write_text(json.dumps({'main': 'Crash.fpr', 'reportExceptions': True, **options}), encoding='utf-8')
    code, text = lumi('build', folder)
    check(code == 0, name + ' builds', text)
    return folder / 'out' / 'debug' / 'Crash.exe'


def sections(path):
    """the sections' sizes by name, and the number of symbols"""
    data = path.read_bytes()
    pe = struct.unpack_from('<I', data, 60)[0]
    count, _, table, symbols, optional = struct.unpack_from('<HIIIH', data, pe + 6)
    found, at = {}, pe + 24 + optional
    for i in range(count):
        name = data[at + i * 40:at + i * 40 + 8].rstrip(b'\0')
        if name.startswith(b'/'):
            start = table + symbols * 18 + int(name[1:])
            name = data[start:data.index(b'\0', start)]
        found[name.decode()] = struct.unpack_from('<I', data, at + i * 40 + 16)[0]
    return found, symbols


def report(program):
    """run by itself in a folder of its own: its exception report"""
    alone = program.parent.parent / 'alone'
    shutil.rmtree(alone, ignore_errors=True)
    alone.mkdir()
    shutil.copy(program, alone)
    subprocess.run([str(alone / program.name)], capture_output=True, timeout=60, env=dict(os.environ, LUMI_UNATTENDED='1'))
    found = list(alone.glob('*.crash.txt'))
    check(len(found) == 1, program.parent.parent.name + ': a report', list(alone.iterdir()))
    return found[0] if found else None


shutil.rmtree(WORK, ignore_errors=True)
WORK.mkdir(parents=True)
LINE = SOURCE.splitlines().index("    raise Exception.Create('on purpose');") + 1

# ---- inside the program: the lines are in the report, nothing that nobody reads in the file ----
inside = build('inside', debugInfo=True)
found, symbols = sections(inside)
check(symbols == 0 and not found.get('.debug_frame') and found.get('.zdebug_line', 0) > 0 and '.debug_line' not in found, 'inside: compressed, with its lines', (symbols, found))
check(not inside.with_suffix('.dbg').exists(), 'inside: no .dbg')
file = report(inside)
check(f'line {LINE} of' in file.read_text(encoding='utf-8-sig'), 'inside: the line in the report', file.read_text(encoding='utf-8-sig'))

# ---- beside it ----
release = build('release', debugInfo=False, optimization=2)
check(release.stat().st_size < inside.stat().st_size and not release.with_suffix('.dbg').exists(), 'release: inside, smaller')
file = report(release)
check(f'line {LINE} of' in file.read_text(encoding='utf-8-sig'), 'release: the line in the report', file.read_text(encoding='utf-8-sig'))
beside = build('beside', debugInfo=False, debugFile=True, optimization=2)
debug = beside.with_suffix('.dbg')
found, symbols = sections(beside)
check(debug.exists() and not [s for s in found if 'debug_' in s and s != '.gnu_debuglink'] and symbols == 0, 'beside: nothing of it in the program', found)
check(beside.stat().st_size < inside.stat().st_size and '.zdebug_line' in sections(debug)[0], 'beside: smaller, the .dbg compressed', (beside.stat().st_size, inside.stat().st_size))
run = subprocess.run([str(beside)], capture_output=True, timeout=60, env=dict(os.environ, LUMI_UNATTENDED='1'))
check(f'line {LINE} of' in next(beside.parent.glob('*.crash.txt')).read_text(encoding='utf-8-sig'), 'beside: the lines when the .dbg is there')
file = report(beside)
text = file.read_text(encoding='utf-8-sig')
check(f'line {LINE} of' not in text and 'Debug file: Crash.dbg ' in text, 'beside: addresses without it', text)
code, lines = lumi('dbg', 'lines', file, debug)
check(code == 0 and re.search(rf'(?im)^Address: .*Inner.*line {LINE} of Crash\.fpr', lines), 'lumi dbg lines: the routine and the line', lines)
check(re.search(r'(?i)line 15 of Crash\.fpr', lines), 'lumi dbg lines: its caller', lines)

# ---- another build's ----
other = build('other', SOURCE.replace('program Crash;\n', 'program Crash;\n\n\n'), debugInfo=False, debugFile=True, optimization=2)
code, lines = lumi('dbg', 'lines', file, other.with_suffix('.dbg'))
check(code == 1 and 'another build' in lines and 'of Crash.fpr' not in lines, 'a .dbg of another build is refused', lines)

# ---- the options ----
none = build('none', stripSymbols=True, reportExceptions=False)
check(not [s for s in sections(none)[0] if 'debug_line' in s] and not none.with_suffix('.dbg').exists(), '"stripSymbols": none at all')

# ---- the .dbg and its program belong together ----
debug.unlink()
code, text = lumi('build', WORK / 'beside')
check(code == 0 and debug.exists() and 'up to date' not in text, 'a .dbg that was deleted is made again', text)
code, text = lumi('build', WORK / 'beside')
check('up to date' in text, 'then up to date', text)
settings = WORK / 'beside' / 'Crash.lumiproj'
settings.write_text(settings.read_text(encoding='utf-8').replace('"debugFile": true', '"debugFile": false'), encoding='utf-8')
code, text = lumi('build', WORK / 'beside')
check(code == 0 and not debug.exists(), 'without "debugFile": the old .dbg does not stay beside another program', text)

# ---- a program for Linux ----
WSL = os.environ.get('LUMI_WSL', '')


def elf_sections(path):
    """the sections' sizes by name, and whether each is compressed"""
    data = path.read_bytes()
    start = struct.unpack_from('<Q', data, 40)[0]
    size, count, names = struct.unpack_from('<HHH', data, 58)
    headers = [struct.unpack_from('<IIQQQQIIQQ', data, start + i * size) for i in range(count)]
    base = headers[names][4]
    return {data[base + h[0]:data.index(b'\0', base + h[0])].decode(): (h[5], bool(h[2] & 0x800)) for h in headers}


def on_linux(path):
    place = '/mnt/' + path.drive[0].lower() + path.as_posix()[2:]
    run = subprocess.run(['wsl', '-d', WSL, '--exec', place], capture_output=True, timeout=60)
    return (run.stdout + run.stderr).decode('utf-8', errors='replace')


def build_linux(name, **options):
    folder = WORK / name
    folder.mkdir(parents=True)
    (folder / 'Crash.fpr').write_text(SOURCE, encoding='utf-8')
    (folder / 'Crash.lumiproj').write_text(json.dumps(dict(main='Crash.fpr', target='linux64', **options)), encoding='utf-8')
    code, text = lumi('build', folder)
    check(code == 0, name + ' builds', text)
    return next((p for p in folder.rglob('Crash') if p.is_file()), folder / 'Crash')


if WSL and (ROOT / 'redist' / 'linux64' / 'librtl.so').exists():
    for name, options in (('linux-debug', dict(debugInfo=True)), ('linux-release', dict(debugInfo=False, optimization=2)),
                          ('linux-packages', dict(debugInfo=False, runtimePackages=True))):
        program = build_linux(name, **options)
        found = elf_sections(program)
        check(found.get('.debug_line', (0, False))[1], name + ': its lines, compressed', found)
        text = on_linux(program)
        check(f'line {LINE} of' in text and 'line 15 of' in text, name + ': the lines of an exception nothing handles', text)
    packed = elf_sections(ROOT / 'redist' / 'linux64' / 'librtl.so')
    check(packed['.debug_line'][1], 'linux: the packages compressed', packed)
    program = build_linux('linux-beside', debugInfo=False, debugFile=True, optimization=2)
    debug = program.with_suffix('.dbg')
    check(debug.exists() and elf_sections(debug)['.debug_line'][1] and '.debug_line' not in elf_sections(program),
          'linux-beside: in the .dbg, compressed', elf_sections(program))
    text = on_linux(program)
    check(f'line {LINE} of' in text, 'linux-beside: the lines when the .dbg is there', text)
    debug.rename(debug.with_suffix('.away'))
    text = on_linux(program)
    check('on purpose' in text and 'line ' not in text, 'linux-beside: addresses without it', text)
else:
    print('[skip] a program for Linux: LUMI_WSL names no distribution, or there is no library for Linux')

print('DEBUG FILE OK' if not failures else f'{len(failures)} failed: ' + ', '.join(failures))
sys.exit(1 if failures else 0)
