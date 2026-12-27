"""Where a warning or an error of the form check says the form file is: the IDE opens that file. A program knows the names
of its form files alone; lumi build finds them - beside the project file, in the folder of the main program, further
down, in a package's.

python -I tests\\run_formpaths.py
Prints FORM PATHS OK, exit code 0, when every check passes."""

import json
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'formpaths-work'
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
        return run.returncode, json.loads(lines[-1])
    except (IndexError, ValueError):
        return run.returncode, {'diagnostics': [{'code': '-', 'file': '', 'message': '\n'.join(lines)}]}


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode('utf-8'))


def form(folder, name, mistake=''):
    """a form with two buttons of the letter S: a warning at line 9"""
    write(folder / f'{name}.form', f'format 1\n\nform {name}: T{name} {{\n' + mistake +
          '  One: TButton {\n    Caption = "&Save"\n  }\n  Two: TButton {\n    Caption = "&Send"\n  }\n}\n')
    write(folder / f'{name}.pas', f'unit {name};\n\ninterface\n\nuses\n  Vcl.Forms, Vcl.Buttons;\n\ntype\n  T{name} = class(TForm)\n'
          '    One: TButton;\n    Two: TButton;\n  end;\n\nimplementation\n\n{$R *.form}\n\nend.\n')


def places(answer, code):
    """the form files a diagnostic names, as they are written"""
    return sorted(d['file'] for d in answer.get('diagnostics', []) if d.get('code') == code)


shutil.rmtree(WORK, ignore_errors=True)
app = WORK / 'app'
main = app / 'src' / 'main'
folders = {'RootForm': app, 'MainForm': main, 'DeepForm': app / 'src' / 'sales' / 'orders',
           'PackForm': app / 'src' / 'pack'}
for name, folder in folders.items():
    form(folder, name)
write(app / 'App.lumiproj', json.dumps({'main': 'src/main/App.fpr', 'paths': ['src/main', 'src/sales/orders'],
                                        'packages': ['src/pack'], 'runtimePackages': True}))
write(main / 'App.fpr', "program App;\n\nuses\n  Vcl.Forms, RootForm, MainForm, DeepForm;\n\nbegin\n  Application.Initialize;\nend.\n")
write(folders['PackForm'] / 'PackPkg.lumiproj', json.dumps({'main': 'PackPkg.fpk'}))
write(folders['PackForm'] / 'PackPkg.fpk', 'package PackPkg;\n\nrequires\n  rtl,\n  vcl,\n  vclctrls;\n\ncontains\n  PackForm;\n\nend.\n')

code, answer = build(app)
found = places(answer, 'LUMI1023')
check(code == 0, 'warnings do not fail the build', answer.get('diagnostics'))
for name, folder in folders.items():
    check(str(folder / f'{name}.form') in found, f'{name}: in {folder.relative_to(WORK)}', found)
check(all(Path(file).exists() for file in found), 'every file that is named is there', found)
check(len(found) == len(folders), 'each is said once', found)
write(main / 'App.fpr', (main / 'App.fpr').read_text('utf-8').replace('begin', '{ changed }\nbegin'))
code, answer = build(app)
check(places(answer, 'LUMI1023') == found, 'the package\'s too when only the program is built', answer.get('diagnostics'))

project = json.loads((app / 'App.lumiproj').read_text('utf-8'))
write(app / 'App.lumiproj', json.dumps({**project, 'warningsAsErrors': ['LUMI1023']}))
code, answer = build(app)
check(code != 0 and any(d['severity'] == 'error' and d['file'].endswith('PackForm.form') for d in answer['diagnostics']),
      'an error in the program alone is said', answer.get('diagnostics'))
write(app / 'App.lumiproj', json.dumps(project))

form(folders['DeepForm'], 'DeepForm', '  Colour = 255\n')
code, answer = build(app)
check(code != 0 and places(answer, 'LUMI1002') == [str(folders['DeepForm'] / 'DeepForm.form')], 'an error too',
      answer.get('diagnostics'))
form(folders['DeepForm'], 'DeepForm')
form(folders['PackForm'], 'PackForm', '  Colour = 255\n')
code, answer = build(app)
check(code != 0 and str(folders['PackForm'] / 'PackForm.form') in places(answer, 'LUMI1002'), 'an error in a package',
      answer.get('diagnostics'))

print('FORM PATHS OK' if not failures else 'FORM PATHS FAILED: ' + ', '.join(failures))
sys.exit(1 if failures else 0)
