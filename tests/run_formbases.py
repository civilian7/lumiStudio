"""Where a form's base form ("extends") is found: lumidesign formcheck and fmt on projects made here - the base in the
form's folder, on the project's "paths", in a package it names; the class of the same name in another unit; and what is
said when there is none. The IDE's designer asks the same function (tools\\common\\LumiFormBases.pas).

python -I tests\\run_formbases.py
Prints FORM BASES OK, exit code 0, when every check passes."""

import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
HOST = ROOT / 'bin' / 'lumidesign.exe'
WORK = ROOT / 'out' / 'tests' / 'formbases-work'
FLAGS = subprocess.CREATE_NO_WINDOW
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def host(*arguments, cwd=WORK):
    run = subprocess.run([str(HOST), *map(str, arguments)], capture_output=True, timeout=300, creationflags=FLAGS, cwd=cwd)
    return run.returncode, run.stdout.decode('utf-8', 'replace'), run.stderr.decode('utf-8', 'replace')


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode('utf-8'))


def form(path, name, base='', body='', note=''):
    """a form file and its unit, which uses the units in base[1]"""
    parent, units = base if base else ('TForm', ['Vcl.Forms'])
    write(path.with_suffix('.form'), 'format 1\n\n' + note + f'form {name}: T{name}' + (f' extends {parent}' if base else '') +
          ' {\n' + body + '}\n')
    write(path.with_suffix('.pas'), f'unit {path.stem};\n\ninterface\n\n{{ not Wrong.One }}\nuses\n  ' + ', '.join(units) +
          f';\n\ntype\n  T{name} = class({parent})\n  end;\n\nimplementation\n\nend.\n')


def package(folder, name, **keys):
    write(folder / (name + '.fpk'), f'package {name};\n\nrequires\n  rtl;\n\nend.\n')
    write(folder / (name + '.lumiproj'), json.dumps({'main': name + '.fpk', 'paths': ['.'], **keys}))


FOOTER = '  Footer: TPanel {\n    Height = 52\n    Align = alBottom\n  }\n'
OTHER = '  Side: TPanel {\n    Width = 90\n    Align = alLeft\n  }\n'
CHANGE = '  inherited Footer {\n    Height = 60\n  }\n'

shutil.rmtree(WORK, ignore_errors=True)
app = WORK / 'app'
write(app / 'App.lumiproj', json.dumps({'main': 'App.fpr', 'paths': ['shared'], 'packages': ['pkg/common', 'pkg/sales']}))
package(app / 'pkg/common', 'CommonPkg')
package(app / 'pkg/sales', 'SalesPkg', packages=['../common'])
package(app / 'pkg/other', 'OtherPkg')
form(app / 'pkg/common/CommonBase', 'CommonBase', body=FOOTER, note='// the form every dialog extends {\n')
form(app / 'pkg/common/CommonDialog', 'CommonDialog', ('TCommonBase', ['Vcl.Forms', 'CommonBase']))
form(app / 'shared/SharedBase', 'SharedBase', body=FOOTER)
# the package's form two levels down, its base in another package's folder
form(app / 'pkg/sales/Order', 'Order', ('TCommonDialog', ['Vcl.Forms', 'CommonDialog']), CHANGE)
# a form in the application's own folder, its base on "paths"
form(app / 'Main', 'Main', ('TSharedBase', ['SharedBase']), CHANGE)
# TBaseDialog twice, in the package and on "paths": the one whose unit is used
form(app / 'pkg/common/PackageDialogs', 'BaseDialog', body=OTHER)
form(app / 'shared/SharedDialogs', 'BaseDialog', body=FOOTER)
form(app / 'UsesShared', 'UsesShared', ('TBaseDialog', ['Vcl.Forms', 'SharedDialogs']), CHANGE)
form(app / 'UsesPackage', 'UsesPackage', ('TBaseDialog', ['PackageDialogs']), CHANGE.replace('Footer', 'Side').replace('Height', 'Width'))
form(app / 'UsesLast', 'UsesLast', ('TBaseDialog', ['PackageDialogs', 'SharedDialogs']), CHANGE)
form(app / 'UsesNeither', 'UsesNeither', ('TBaseDialog', ['Vcl.Forms']))
# its own folder first
form(app / 'near/BaseDialog', 'BaseDialog', body=FOOTER)
form(app / 'near/Near', 'Near', ('TBaseDialog', ['BaseDialog']), CHANGE)
form(app / 'NoBase', 'NoBase', ('TNowhere', ['Vcl.Forms']), CHANGE)
form(app / 'round/One', 'One', ('TTwo', ['Two']))
form(app / 'round/Two', 'Two', ('TOne', ['One']))

good = ['pkg/sales/Order', 'Main', 'UsesShared', 'UsesPackage', 'UsesLast', 'near/Near', 'pkg/common/CommonDialog']
for name in good:
    code, out, err = host('formcheck', app / (name + '.form'))
    check(code == 0, name + ': its base form is found', out + err)
code, out, err = host('fmt', '--check', *[app / (name + '.form') for name in good])
check(code == 0, 'fmt: only what differs from the base is written', out + err)

for name, *wanted in [('NoBase', 'TNowhere', 'shared', 'common'), ('UsesNeither', 'TBaseDialog', 'does not use', 'PackageDialogs'),
                      ('round/One', 'circle')]:
    code, out, err = host('formcheck', '--json', app / (name + '.form'))
    answer = json.loads(out.strip().splitlines()[-1])
    first = answer['diagnostics'][0] if answer['diagnostics'] else {}
    check(code == 1 and first.get('code') == 'LUMI1014' and first.get('line') == 3 and all(w in first['message'] for w in wanted),
          name + ': what is missing is said', out)
# a frame and a control of the project's own: the program knows the class, the design host does not
form(app / 'shared/CityFrame', 'CityFrame', ('TFrame', ['Vcl.Frame']))
write(app / 'shared/Gauges.pas', 'unit Gauges;\n\ninterface\n\nuses\n  Vcl.Controls;\n\ntype\n  TGauge = class(TCustomControl)\n  end;\n'
      '  { TGhost = class }\n  TGaugeClass = class of TGauge;\n\nimplementation\n\nend.\n')
PARTS = '  City: TCityFrame {\n    Width = 90\n  }\n  Gauge: TGauge {\n  }\n'
form(app / 'UsesParts', 'UsesParts', ('TForm', ['Vcl.Forms', 'CityFrame', 'Gauges']), PARTS)
form(app / 'NoParts', 'NoParts', ('TForm', ['Vcl.Forms', 'Gauges']), PARTS + '  Ghost: TGhost {\n  }\n  Kind: TGaugeClass {\n  }\n')
for name in ('UsesParts', 'NoParts'):   # no base form
    write(app / (name + '.form'), (app / (name + '.form')).read_text(encoding='utf-8').replace(' extends TForm', ''))
code, out, err = host('formcheck', app / 'UsesParts.form')
check(code == 0 and 'LUMI1001' not in out, 'classes the units of the project declare are no errors', out + err)
code, out, err = host('formcheck', '--json', app / 'NoParts.form')
unknown = [d['message'].split('"')[1] for d in json.loads(out.strip().splitlines()[-1])['diagnostics'] if d['code'] == 'LUMI1001']
check(code == 1 and unknown == ['TCityFrame', 'TGhost', 'TGaugeClass'], 'a class that no used unit declares is an error', out + err)

before = (app / 'NoBase.form').read_bytes()
code, out, err = host('fmt', '--write', app / 'NoBase.form')
check(code == 1 and (app / 'NoBase.form').read_bytes() == before, 'fmt: a form without its base is not rewritten', out + err)

# classes a form file names that are not on the palette (tools\\dcl\\gen_dcl.py, CLASSES): every standard action, and the
# actions the units declare are all in that table
sources = {'Vcl.StdActns.pas': 'TControlAction', 'Vcl.GridActions.pas': 'TControlAction',
           'TextEditor/Code/Vcl.TextEditor.Actions.pas': 'TControlAction'}
actions = []
for name, root in sources.items():
    text = (ROOT / 'source' / 'vcl' / name).read_text(encoding='utf-8-sig')
    bases = dict(re.findall(r'^  (T\w+Action) = class\((T\w+)\)', text, re.M))
    # a class others here extend is a base, unless it is one to use itself
    actions += [c for c in bases if c not in bases.values() and c != root]
check(len(actions) > 20, 'the standard actions are read', actions)
write(app / 'Actions.form', 'format 1\n\nform Host: THost {\n  List: TActionList {\n' + ''.join(
    f'    A{i}: {c} {{\n    }}\n' for i, c in enumerate(actions)) + '  }\n' + ''.join(
    f'  C{i}: {c} {{\n  }}\n' for i, c in enumerate(['TBreadcrumb', 'TMarkdownViewer', 'TThumbView'])) + '}\n')
code, out, err = host('formcheck', app / 'Actions.form')
check(code == 0 and 'LUMI1001' not in out + err, 'a form with every standard action opens', out + err)

print('FORM BASES OK' if not failures else f'{len(failures)} failed')
sys.exit(1 if failures else 0)
