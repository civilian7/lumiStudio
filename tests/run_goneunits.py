"""Units whose source is gone: a unit deleted, renamed or moved is not linked from the compiled one of an earlier build,
and one delivered without source on "paths" still is.

python -I tests\\run_goneunits.py
Prints GONE UNITS OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'goneunits-work'
FLAGS = subprocess.CREATE_NO_WINDOW
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def build(folder):
    run = subprocess.run([str(LUMI), 'build', str(folder), '--json'], capture_output=True, timeout=600, creationflags=FLAGS)
    lines = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
    try:
        return run.returncode, [d.get('message') for d in json.loads(lines[-1]).get('diagnostics', [])]
    except (IndexError, ValueError):
        return run.returncode, lines


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode('utf-8'))


def unit(path, answer):
    write(path, f'unit {path.stem};\n\ninterface\n\nfunction {path.stem}Says: string;\n\nimplementation\n\n'
          f"function {path.stem}Says: string;\nbegin\n  Result := '{answer}';\nend;\n\nend.\n")


def program(folder, units, paths=()):
    write(folder / f'{folder.name}.lumiproj', json.dumps({'main': f'{folder.name}.fpr', 'paths': list(paths)}))
    write(folder / f'{folder.name}.fpr', f'program {folder.name};\n\n{{$APPTYPE CONSOLE}}\n\nuses\n  '
          + ', '.join(['System.SysUtils'] + units) + ';\n\nbegin\n  Writeln('
          + ", ' ', ".join(name + 'Says' for name in units) + ');\nend.\n')


def says(folder):
    found = list((folder / 'out').rglob(folder.name + '.exe'))
    return subprocess.run([str(found[0])], capture_output=True, timeout=60, creationflags=FLAGS).stdout.decode().strip() if found else ''


def compiled(folder, name):
    return [path for path in (folder / 'out').rglob('*.ppu') if path.stem.lower() == name.lower()]


shutil.rmtree(WORK, ignore_errors=True)

app = WORK / 'App'
unit(app / 'FirstU.pas', 'first')
unit(app / 'one' / 'SecondU.pas', 'second')
program(app, ['FirstU', 'SecondU'], ['one', 'two'])
(app / 'two').mkdir()
code, said = build(app)
check(code == 0 and says(app) == 'first second', 'built', said)

times = {path: path.stat().st_mtime_ns for path in (app / 'out').rglob('*.ppu')}
code, said = build(app)
check(code == 0 and times == {path: path.stat().st_mtime_ns for path in (app / 'out').rglob('*.ppu')},
      'built again: no unit compiled again', said)

# deleted, and still used
source = (app / 'FirstU.pas').read_bytes()
(app / 'FirstU.pas').unlink()
code, said = build(app)
check(code != 0 and any('FirstU' in (text or '') for text in said), 'a deleted unit that is used is an error', (code, said))

# renamed
unit(app / 'FirstNewU.pas', 'renamed')
program(app, ['FirstNewU', 'SecondU'], ['one', 'two'])
code, said = build(app)
check(code == 0 and says(app) == 'renamed second' and not compiled(app, 'FirstU'), 'renamed', said)

# moved to another folder, and an older file of the name in its place
unit(app / 'two' / 'SecondU.pas', 'moved')
past = time.time() - 86400
os.utime(app / 'two' / 'SecondU.pas', (past, past))
(app / 'one' / 'SecondU.pas').unlink()
code, said = build(app)
check(code == 0 and says(app) == 'renamed moved', 'moved: the file that is there now', (says(app), said))

# delivered without source
maker = WORK / 'Maker'
unit(maker / 'BoughtU.pas', 'bought')
program(maker, ['BoughtU'])
code, said = build(maker)
check(code == 0, 'the library is made', said)
buyer = WORK / 'Buyer'
program(buyer, ['BoughtU'], ['bought'])
(buyer / 'bought').mkdir(parents=True)
for path in compiled(maker, 'BoughtU'):
    shutil.copy2(path, buyer / 'bought')
    shutil.copy2(path.with_suffix('.o'), buyer / 'bought')
for turn in ('once', 'twice'):
    code, said = build(buyer)
    check(code == 0 and says(buyer) == 'bought', f'a unit without source on paths, {turn}', said)

# a package
pack = WORK / 'Pack'
unit(pack / 'InsideU.pas', 'inside')
write(pack / 'Pack.lumiproj', json.dumps({'main': 'Pack.fpk'}))
write(pack / 'Pack.fpk', 'package Pack;\n\nrequires\n  rtl;\n\ncontains\n  InsideU;\n\nend.\n')
code, said = build(pack)
check(code == 0, 'a package', said)
(pack / 'InsideU.pas').unlink()
code, said = build(pack)
check(code != 0, 'a package whose unit is deleted is an error', (code, said))

# a form with its unit
forms = WORK / 'Forms'
write(forms / 'Forms.lumiproj', json.dumps({'main': 'Forms.fpr'}))
for name in ('MainForm', 'OldForm'):
    write(forms / f'{name}.form', f'format 1\n\nform {name}: T{name} {{\n}}\n')
    write(forms / f'{name}.pas', f'unit {name};\n\ninterface\n\nuses\n  Vcl.Forms;\n\ntype\n  T{name} = class(TForm)\n  end;\n\n'
          'implementation\n\n{$R *.form}\n\nend.\n')


def form_program(units):
    write(forms / 'Forms.fpr', 'program Forms;\n\nuses\n  Vcl.Forms, ' + ', '.join(units) + ';\n\nbegin\n  Application.Initialize;\nend.\n')


form_program(['MainForm', 'OldForm'])
code, said = build(forms)
check(code == 0, 'forms', said)
for name in ('OldForm.pas', 'OldForm.form'):
    (forms / name).unlink()
form_program(['MainForm'])
code, said = build(forms)
registered = b''.join(path.read_bytes() for path in (forms / 'out').rglob('LumiForms_*.pas'))
check(code == 0 and b'MainForm' in registered and b'OldForm' not in registered and not compiled(forms, 'OldForm'),
      'a deleted form is not registered', said)

print('GONE UNITS ' + ('OK' if not failures else 'FAILED: ' + ', '.join(failures)))
sys.exit(1 if failures else 0)
