"""The files a main source names its units with (uses X in 'below\\X.pas'): Delphi's projects name every unit that way and
need no search path for them. They count from the folder of the main source, whatever folder lumi and the compiler run in.

python -I tests\\run_namedunits.py
Prints NAMED UNITS OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'namedunits-work'
FLAGS = subprocess.CREATE_NO_WINDOW
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def build(folder, cwd=None):
    run = subprocess.run([str(LUMI), 'build', str(folder), '--json'], capture_output=True, timeout=600, cwd=cwd,
                         creationflags=FLAGS)
    lines = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
    try:
        return run.returncode, json.loads(lines[-1])
    except (IndexError, ValueError):
        return run.returncode, {'diagnostics': [{'code': '-', 'file': '', 'message': '\n'.join(lines)}]}


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode('utf-8'))


def unit(path, answer, uses=''):
    write(path, f'unit {path.stem};\n\ninterface\n\n{uses}function {path.stem}Says: string;\n\nimplementation\n\n'
          f"function {path.stem}Says: string;\nbegin\n  Result := '{answer}';\nend;\n\nend.\n")


def says(folder, name):
    found = list((folder / 'out').rglob(name + '.exe'))
    if not found:
        return 'no program'
    return subprocess.run([str(found[0])], capture_output=True, timeout=60, creationflags=FLAGS).stdout.decode().split()


def codes(answer):
    return [(d.get('code'), d.get('message')) for d in answer.get('diagnostics', [])]


shutil.rmtree(WORK, ignore_errors=True)

# a program in a folder of its own, its units below it and beside it; no "paths"
app = WORK / 'app'
write(app / 'App.lumiproj', json.dumps({'main': 'src/App.fpr'}))
write(app / 'src' / 'App.fpr', """program App;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  // GoneU in 'gone\\GoneU.pas',
  { OldU in 'old\\OldU.pas', }
  SalesU in 'sales\\SalesU.pas',
  OrderU in 'sales\\orders\\OrderU.pas' {OrderForm},
  CommonU in '..\\common\\CommonU.pas';

begin
  Writeln(SalesUSays, ' ', OrderUSays, ' ', CommonUSays, ' in ''none\\NoneU.pas''');
end.
""")
unit(app / 'src' / 'sales' / 'SalesU.pas', 'sales')
unit(app / 'src' / 'sales' / 'orders' / 'OrderU.pas', 'orders')
unit(app / 'common' / 'CommonU.pas', 'common')
for cwd in (ROOT, app, app / 'src'):
    shutil.rmtree(app / 'out', ignore_errors=True)
    code, answer = build(app, cwd)
    check(code == 0 and says(app, 'App')[:3] == ['sales', 'orders', 'common'], f'built from {os.path.relpath(cwd, ROOT)}', codes(answer))

unit(app / 'src' / 'sales' / 'orders' / 'OrderU.pas', 'later')
code, answer = build(app)
check(code == 0 and says(app, 'App')[:2] == ['sales', 'later'], 'a change of a named unit is built', codes(answer))

# another file of the name, on "paths": not taken for it, whichever was built before
unit(app / 'other' / 'SalesU.pas', 'other')
write(app / 'App.lumiproj', json.dumps({'main': 'src/App.fpr', 'paths': ['other']}))
main = (app / 'src' / 'App.fpr').read_text(encoding='utf-8')
write(app / 'src' / 'App.fpr', main.replace(" in 'sales\\SalesU.pas'", ''))
code, answer = build(app)
check(code == 0 and says(app, 'App')[:1] == ['other'], 'a unit named without a file is the one of "paths"', codes(answer))
write(app / 'src' / 'App.fpr', main)
code, answer = build(app)
check(code == 0 and says(app, 'App')[:1] == ['sales'], 'a unit named with its file is built from it', codes(answer))
check(not codes(answer), 'nothing is said of the other file', codes(answer))
unit(app / 'other' / 'SalesU.pas', 'other again')
code, answer = build(app)
check(code == 0 and says(app, 'App')[:1] == ['sales'], 'a change of the other file changes nothing', codes(answer))

# a message about the unit is at its own file
broken = app / 'src' / 'sales' / 'SalesU.pas'
sound = broken.read_text(encoding='utf-8')
write(broken, sound.replace('Result :=', 'Rezult :='))
code, answer = build(app)
places = {os.path.normcase(d['file']) for d in answer.get('diagnostics', []) if d.get('severity') == 'error' and d.get('file')}
check(code != 0 and places == {os.path.normcase(str(broken))}, 'its errors are at its file', (code, places))
write(broken, sound)

# a unit names its own with a file: from its folder. A change there is built, the first unit found by its file or on
# "paths"; another file of that name in "paths" is not taken
deep = WORK / 'deep'


def outer(path, inner):
    write(path, f"unit {path.stem};\n\ninterface\n\nfunction {path.stem}Says: string;\n\nimplementation\n\nuses\n"
          f"  {inner} in 'in\\{inner}.pas';\n\nfunction {path.stem}Says: string;\nbegin\n  Result := {inner}Says;\nend;\n\nend.\n")


write(deep / 'Deep.lumiproj', json.dumps({'main': 'src/Deep.fpr', 'paths': ['lib']}))
write(deep / 'src' / 'Deep.fpr', """program Deep;

{$APPTYPE CONSOLE}

uses
  NamedU in 'named\\NamedU.pas', PathU;

begin
  Writeln(NamedUSays, ' ', PathUSays);
end.
""")
outer(deep / 'src' / 'named' / 'NamedU.pas', 'BelowNamedU')
outer(deep / 'lib' / 'PathU.pas', 'BelowPathU')
below = (deep / 'src' / 'named' / 'in' / 'BelowNamedU.pas', deep / 'lib' / 'in' / 'BelowPathU.pas')
unit(below[0], 'one')
unit(below[1], 'two')
unit(deep / 'lib' / 'BelowNamedU.pas', 'other')
code, answer = build(deep)
check(code == 0 and says(deep, 'Deep') == ['one', 'two'], 'units named in units are built from their files', (codes(answer), says(deep, 'Deep')))
unit(below[0], 'three')
code, answer = build(deep)
check(code == 0 and says(deep, 'Deep') == ['three', 'two'], 'a change of one named in a named unit is built', (codes(answer), says(deep, 'Deep')))
unit(below[1], 'four')
code, answer = build(deep)
check(code == 0 and says(deep, 'Deep') == ['three', 'four'], 'a change of one named in a unit of "paths" is built', (codes(answer), says(deep, 'Deep')))
made = list((deep / 'out').rglob('Deep.exe'))[0].stat().st_mtime_ns
code, answer = build(deep)
check(code == 0 and list((deep / 'out').rglob('Deep.exe'))[0].stat().st_mtime_ns == made, 'nothing changed: not built again', codes(answer))

# a named file that is not there
write(app / 'App.lumiproj', json.dumps({'main': 'src/App.fpr'}))
shutil.rmtree(app / 'common')
shutil.rmtree(app / 'out')
code, answer = build(app)
check(code != 0 and any('CommonU' in (m or '') for _, m in codes(answer)), 'a missing file is an error', codes(answer))

# a form in such a folder: registered and checked; a form no unit is named of is not the project's
forms = WORK / 'forms'
write(forms / 'Forms.lumiproj', json.dumps({'main': 'Forms.fpr'}))
write(forms / 'Forms.fpr', """program Forms;

uses
  Vcl.Forms,
  NamedForm in 'screens\\NamedForm.pas' {TNamedForm};

begin
  Application.Initialize;
end.
""")
for name in ('NamedForm', 'StrayForm'):
    write(forms / 'screens' / f'{name}.form', f'format 1\n\nform {name}: T{name} {{\n  One: TButton {{\n    Caption = "&Save"\n  }}\n'
          '  Two: TButton {\n    Caption = "&Send"\n  }\n}\n')
    write(forms / 'screens' / f'{name}.pas', f'unit {name};\n\ninterface\n\nuses\n  Vcl.Forms, Vcl.Buttons;\n\ntype\n  T{name} = class(TForm)\n'
          '    One: TButton;\n    Two: TButton;\n  end;\n\nimplementation\n\n{$R *.form}\n\nend.\n')
code, answer = build(forms)
named = sorted({Path(d['file']).name for d in answer.get('diagnostics', []) if d.get('file', '').endswith('.form')})
check(code == 0 and named == ['NamedForm.form'], 'the form of a named unit is checked, a stray one is not', (code, codes(answer), named))

print('NAMED UNITS ' + ('OK' if not failures else 'FAILED: ' + ', '.join(failures)))
sys.exit(1 if failures else 0)
