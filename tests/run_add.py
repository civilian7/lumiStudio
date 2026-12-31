"""lumi add and lumi doctor: what is added to a new program builds, its forms check and its test program runs, and a
name that is taken leaves the project as it was."""
import json
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'add'

failures = []


def check(ok, name, detail=''):
    print(f"{'[OK]  ' if ok else '[FAIL]'} {name}" + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*args):
    run = subprocess.run([str(LUMI), *map(str, args)], capture_output=True, timeout=600, cwd=WORK)
    return run.returncode, run.stdout.decode('utf-8', errors='replace').strip()


def sources():
    return {p.relative_to(project).as_posix(): p.read_bytes() for p in project.rglob('*')
            if p.is_file() and 'out' not in p.relative_to(project).parts}


shutil.rmtree(WORK, ignore_errors=True)
WORK.mkdir(parents=True)
code, out = lumi('new', 'Shop')
check(code == 0, 'new', out)
project = WORK / 'Shop'

for args in (['form', 'OrderForm'], ['form', 'ReportForm', '--create'], ['frame', 'LineFrame'],
             ['datamodule', 'StoreDataModule'], ['unit', 'PriceRules']):
    code, out = lumi('add', args[0], args[1], project, *args[2:])
    check(code == 0, f'add {args[0]} {args[1]}', out)

program = (project / 'Shop.fpr').read_text(encoding='utf-8-sig')
for unit in ('OrderUnit', 'ReportUnit', 'LineUnit', 'StoreUnit', 'PriceRules'):
    check(unit in program, f'the program uses {unit}', program)
check('Application.CreateForm(TStoreDataModule, StoreDataModule);' in program, 'the data module is made', program)
check('Application.CreateForm(TReportForm, ReportForm);' in program, '--create makes the form', program)
check('CreateForm(TOrderForm' not in program, 'a form is not made without --create', program)

for name, template in (('AskDialog', None), ('SignInDialog', 'login'), ('InfoDialog', 'about'), ('PickDialog', 'duallist')):
    code, out = lumi('add', 'dialog', name, project, *([f'--template={template}'] if template else []))
    check(code == 0, f'add dialog {name}', out)
    text = (project / f'{name}Unit.pas').read_text(encoding='utf-8-sig') + \
        (project / f'{name}Unit.form').read_text(encoding='utf-8-sig')
    check(f'class(TForm)' in text and f'T{name}' in text and '$(' not in text, f'{name}: renamed and filled in', text)

before = sources()
code, out = lumi('add', 'dialog', 'OtherDialog', project, '--template=nothing')
check(code == 1 and sources() == before, 'a template that is not there: refused, nothing changed', out)
code, out = lumi('add', 'form', 'OrderForm', project)
check(code == 1 and sources() == before, 'a form that is there: refused, nothing changed', out)
code, out = lumi('add', 'unit', '1bad', project)
check(code == 1 and sources() == before, 'no identifier: refused, nothing changed', out)

code, out = lumi('build', project)
check(code == 0, 'the program builds', out[-600:])
code, out = lumi('form', 'check', *project.glob('*.form'))
check(code == 0, 'form check', out[-600:])

code, out = lumi('add', 'test', 'PriceRules', project, '--json')
check(code == 0 and json.loads(out)['ok'], 'add test', out)
code, out = lumi('add', 'test', 'OrderUnit', project)
check(code == 0, 'add a second test to the same program', out)
code, out = lumi('tests', project / 'tests')
check(code == 0 and '2 run' in out and '2 ignored' in out, 'the tests run, marked not written', out[-600:])

code, out = lumi('doctor', project, '--json')
report = json.loads(out)
levels = {c['name']: c['level'] for c in report['checks']}
check(levels.get('project') == 'ok' and levels.get('toolchain') == 'ok' and report['ok'], 'doctor: a good project', out)
settings = project / 'Shop.lumiproj'
text = settings.read_text(encoding='utf-8-sig')
settings.write_text(text.replace('"Shop.fpr"', '"Gone.fpr"'), encoding='utf-8')
code, out = lumi('doctor', project, '--json')
check(code == 1 and not json.loads(out)['ok'], 'doctor: a main file that is not there', out)

# the other kinds build
for kind in ('library', 'activex', 'package'):
    name = f'Kind{kind.title()}'
    code, out = lumi('new', name, f'--kind={kind}')
    check(code == 0, f'new --kind={kind}', out)
    code, out = lumi('build', WORK / name)
    check(code == 0, f'{kind} builds', out[-600:])

# into a package: its contains
package = WORK / 'KindPackage'
for args in (['unit', 'PackRules'], ['form', 'PackForm'], ['datamodule', 'StockDataModule']):
    code, out = lumi('add', args[0], args[1], package)
    check(code == 0, f'package: add {args[0]}', out)
text = (package / 'KindPackage.fpk').read_text(encoding='utf-8-sig')
check('contains' in text and all(u in text for u in ('PackRules', 'PackUnit', 'StockUnit')), 'the package contains them', text)
code, out = lumi('add', 'form', 'MadeForm', package, '--create')
check(code == 1 and not (package / 'MadeUnit.pas').exists(), 'a package makes no forms: --create refused', out)
code, out = lumi('build', package)
check(code == 0, 'the package with the added units builds', out[-600:])

# --with: the test project and the workflow, in a repository of its own (the platform's is above WORK)
repository = WORK / 'repo'
(repository / '.git').mkdir(parents=True)
code, out = lumi('new', 'Whole', repository, '--with=tests,ci')
check(code == 0, 'new --with=tests,ci', out)
code, out = lumi('tests', repository / 'Whole' / 'tests')
check(code == 0 and '1 run, 0 failed' in out, 'its tests run', out[-600:])
workflow = repository / '.github' / 'workflows' / 'lumi.yml'
check(workflow.is_file() and 'Whole/tests' in workflow.read_text(encoding='utf-8'), 'the workflow builds and tests it', str(workflow))
code, out = lumi('new', 'Bad', repository, '--with=docs')
check(code == 1 and not (repository / 'Bad').exists(), '--with: an unknown part is refused', out)

print('ADD ' + ('OK' if not failures else f'FAIL failures={len(failures)}'))
sys.exit(1 if failures else 0)
