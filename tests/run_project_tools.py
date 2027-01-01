"""lumi info, rename, remove, debug, run, version and completion: a project renamed and cut down still builds and its tests run, the
debugger stops where asked and tells an exception, and PowerShell completes the commands."""
import json
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'project tools'

failures = []


def check(ok, name, detail=''):
    print(f"{'[OK]  ' if ok else '[FAIL]'} {name}" + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*args):
    run = subprocess.run([str(LUMI), *map(str, args)], capture_output=True, timeout=600, cwd=WORK)
    return run.returncode, run.stdout.decode('utf-8', errors='replace').strip()


def read(path):
    return path.read_text(encoding='utf-8-sig')


def sources(folder):
    return {p.relative_to(folder).as_posix(): p.read_bytes() for p in folder.rglob('*')
            if p.is_file() and 'out' not in p.relative_to(folder).parts}


shutil.rmtree(WORK, ignore_errors=True)
WORK.mkdir(parents=True)
code, out = lumi('new', 'Shop')
check(code == 0, 'new', out)
project = WORK / 'Shop'
for args in (['form', 'OrderForm', '--create'], ['unit', 'PriceRules'], ['datamodule', 'StoreDataModule'],
             ['test', 'PriceRules']):
    lumi('add', args[0], args[1], project, *args[2:])

code, out = lumi('info', project, '--json')
info = json.loads(out)
units = {u['name']: u for u in info['units']}
check(info['kind'] == 'app' and set(units) == {'MainUnit', 'OrderUnit', 'PriceRules', 'StoreUnit'}, 'info: the units', out)
check(units['OrderUnit']['form'] == 'OrderForm' and info['autoCreate'] == ['MainForm', 'OrderForm', 'StoreDataModule'],
      'info: forms and what is made at the start', out)

before = sources(project)
for args, name in ((['OrderForm', 'MainForm'], 'a form name that is taken'), (['PriceRules', 'MainUnit'], 'a unit name that is taken'),
                   (['Nothing', 'Other'], 'a name that is not there'), (['PriceRules', '1x'], 'no identifier')):
    code, out = lumi('rename', *args, project)
    check(code == 1 and sources(project) == before, f'rename: {name} is refused', out)

code, out = lumi('rename', 'OrderForm', 'SalesForm', project)
check(code == 0, 'rename a form', out)
code, out = lumi('rename', 'PriceRules', 'Prices', project)
check(code == 0, 'rename a unit', out)
program = read(project / 'Shop.fpr')
check('SalesUnit' in program and 'Application.CreateForm(TSalesForm, SalesForm);' in program and 'Prices' in program
      and 'Order' not in program and 'PriceRules' not in program, 'the program names the new ones', program)
check('form SalesForm: TSalesForm' in read(project / 'SalesUnit.form') and 'class(TForm)' in read(project / 'SalesUnit.pas')
      and not (project / 'OrderUnit.pas').exists(), 'the form and its unit moved', out)
check((project / 'tests' / 'PricesTests.pas').exists() and 'PricesTests' in read(project / 'tests' / 'ShopTests.fpr'),
      'its test unit follows', out)
code, out = lumi('build', project)
check(code == 0, 'the renamed program builds', out[-600:])
code, out = lumi('tests', project / 'tests')
check(code == 0, 'its tests run', out[-600:])

code, out = lumi('remove', 'SalesForm', project)
check(code == 0 and 'SalesUnit' not in read(project / 'Shop.fpr') and 'SalesForm' not in read(project / 'Shop.fpr')
      and (project / 'SalesUnit.pas').exists(), 'remove a form: out of the program, the files stay', out)
code, out = lumi('remove', 'Prices', project, '--json')
check(code == 0 and any('PricesTests' in n for n in json.loads(out)['notes']), 'remove: who still uses it is told', out)
code, out = lumi('remove', 'StoreDataModule', project, '--delete')
check(code == 0 and not (project / 'StoreUnit.pas').exists() and not (project / 'StoreUnit.form').exists(),
      'remove --delete', out)
code, out = lumi('build', project)
check(code == 0, 'the program without them builds', out[-600:])
code, out = lumi('remove', 'Nothing', project)
check(code == 1, 'remove: a name that is not there', out)

code, out = lumi('new', 'Calc', '--kind=console')
calc = WORK / 'Calc'
(calc / 'Calc.fpr').write_text('''program Calc;

{$APPTYPE CONSOLE}

uses
  System.SysUtils;

function Total(APrice, ACount: Integer): Integer;
begin
  Result := APrice * ACount;
  Inc(Result);
end;

begin
  for var I := 1 to 3 do
    WriteLn('total ', Total(100, I));
  WriteLn('한글 출력');
  raise Exception.Create('가격이 없음');
end.
''', encoding='utf-8-sig')
code, out = lumi('debug', calc, '--break=Calc.fpr:11', '--eval=ACount * 2', '--eval=Nope', '--hits=2', '--json')
debug = json.loads(out)['debug']
stops = debug['stops']
check(len(stops) == 2 and all(s['line'] == 11 for s in stops) and debug['ended'], 'debug: two stops, then ended', out[-900:])
check([s['values'][0]['value'] for s in stops] == ['2', '4'] and not stops[0]['values'][1]['ok'], 'debug: the values', out[-900:])
check({v['name']: v['value'] for v in stops[1]['locals']}.get('ACount') == '2', 'debug: the locals', out[-900:])
code, out = lumi('debug', calc, '--json')
debug = json.loads(out)['debug']
stop = debug['stops'][0]
check(stop['reason'] == 'exception' and stop['message'] == '가격이 없음' and stop['line'] == 18 and debug['exitCode'] == 1,
      'debug: an exception, its message and place', out[-900:])
check('한글 출력' in debug['output'] and 'Exception: 가격이 없음' in debug['output'],
      'debug: Korean output of the program and of its run-time library', debug['output'])
code, out = lumi('debug', calc, '--break=Calc.fpr:999', '--json')
check(json.loads(out)['debug']['breakpoints'][0] == {'file': 'Calc.fpr', 'line': 999, 'verified': False},
      'debug: a line without code', out[-900:])

# lumi run: what a console program says and how it ends
talk = WORK / 'Talk'
code, out = lumi('new', 'Talk', '--kind=console')
(talk / 'Talk.fpr').write_text('''program Talk;

{$APPTYPE CONSOLE}

uses
  System.SysUtils;

begin
  var Line := '';
  ReadLn(Line);
  WriteLn('받음 ', Line);
  WriteLn(ErrOutput, '오류 출력');
  Halt(7);
end.
''', encoding='utf-8-sig')
run = subprocess.run([str(LUMI), 'run', str(talk)], input=b'hello\r\n', capture_output=True, timeout=600, cwd=WORK)
said = (run.stdout + run.stderr).decode('utf-8', errors='replace')
check(run.returncode == 7 and '받음 hello' in said and '오류 출력' in said and 'the program ended with 7' in said,
      'run: input, output and exit code of a console program', f'{run.returncode} {said[-900:]}')
run = subprocess.run([str(LUMI), 'run', str(talk), '--json'], input=b'hello\r\n', capture_output=True, timeout=600,
                     cwd=WORK)
answer = json.loads(run.stdout.decode('utf-8'))
program = answer.get('program', {})
check(run.returncode == 7 and program.get('exitCode') == 7 and '오류 출력' in program.get('output', ''),
      'run --json: the output and exit code in the answer', f'{run.returncode} {answer}')
code, out = lumi('--version')
check(code == 0 and out.startswith('lumi ') and 'compiler:  3.' in out, 'the version', out)
code, out = lumi('version', '--json')
check(code == 0 and json.loads(out)['toolchain'], 'the version as JSON', out)

script = WORK / 'complete.ps1'
script.write_text('''& '%s' completion powershell | Out-String | Invoke-Expression
foreach ($line in 'lumi re', 'lumi add d', 'lumi terms f') {
  (TabExpansion2 $line $line.Length).CompletionMatches.CompletionText -join ' '
}
''' % LUMI, encoding='utf-8-sig')
run = subprocess.run(['pwsh', '-NoProfile', '-File', str(script)], capture_output=True, timeout=120)
said = run.stdout.decode('utf-8', errors='replace').split('\n')
check([l.strip() for l in said[:3]] == ['rebuild report remove rename', 'datamodule dialog', 'find fix'], 'completion', str(said))

print('PROJECT TOOLS ' + ('OK' if not failures else f'FAIL failures={len(failures)}'))
sys.exit(1 if failures else 0)
