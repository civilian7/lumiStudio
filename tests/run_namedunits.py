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

# another file of the name, found first on "paths"
unit(app / 'other' / 'SalesU.pas', 'other')
write(app / 'App.lumiproj', json.dumps({'main': 'src/App.fpr', 'paths': ['other']}))
code, answer = build(app)
check([c for c, _ in codes(answer)].count('LUMI0089') == 1, 'the unit another file stands before is told of', codes(answer))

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
