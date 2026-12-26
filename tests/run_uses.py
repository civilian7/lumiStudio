"""lumi uses (Insight.UnitGraph): what the units use of each other, the circles, the way to a unit, the DOT text.

The project is made here: App uses Alpha; Alpha > Beta > Gamma > Alpha (the last from the implementation), Beta and
Delta use each other, Leaf is in no circle. Prints USES OK, exit code 0, when every check passes."""

import json
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'uses-work'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments):
    run = subprocess.run([str(LUMI), 'uses', str(WORK), *arguments], capture_output=True, timeout=300)
    return run.returncode, run.stdout.decode('utf-8', errors='replace')


def answer(*arguments):
    code, text = lumi(*arguments, '--json')
    return code, json.loads(text.strip().splitlines()[-1])


def unit(name, interface='', implementation=''):
    def clause(units):
        return f'uses\n  {units};\n\n' if units else ''
    (WORK / f'{name}.pas').write_text(f'unit {name};\n\ninterface\n\n{clause(interface)}implementation\n\n'
                                      f'{clause(implementation)}end.\n', 'utf-8')


shutil.rmtree(WORK, ignore_errors=True)
WORK.mkdir(parents=True)
(WORK / 'App.fpr').write_text("program App;\n\nuses\n  Alpha in 'Alpha.pas';\n\nbegin\nend.\n", 'utf-8')
(WORK / 'uses.lumiproj').write_text(json.dumps({'main': 'App.fpr'}), 'utf-8')
unit('Alpha', 'SysUtils, Beta, System.Leaf')
unit('Beta', 'Gamma', '{ a comment, Leaf } Delta')
unit('Gamma', '', 'Alpha')
unit('Delta', 'Beta')
unit('System.Leaf', 'Classes')
unit('Scoped', 'Leaf')

code, result = answer()
units = {u['name']: u['uses'] for u in result['uses']['units']}
check(code == 0 and result['ok'], 'circles alone are warnings', str(result)[:300])
check(set(units) == {'App', 'Alpha', 'Beta', 'Gamma', 'Delta', 'System.Leaf', 'Scoped'}, 'the units', str(set(units)))
check([(u['name'], u['implementation'], u['cycle'], u['line']) for u in units['Beta']] ==
      [('Gamma', False, True, 6), ('Delta', True, True, 11)], 'interface and implementation', str(units['Beta']))
check([(u['name'], u['project'], u['cycle']) for u in units['Alpha']] ==
      [('SysUtils', False, False), ('Beta', True, True), ('System.Leaf', True, False)], 'in and out of the project',
      str(units['Alpha']))
check([u['name'] for u in units['Scoped']] == ['System.Leaf'], 'a bare name under its scope', str(units['Scoped']))
check([sorted(c) for c in result['uses']['cycles']] == [['Alpha', 'Beta', 'Delta', 'Gamma']], 'one group',
      str(result['uses']['cycles']))
found = [d for d in result['diagnostics'] if d['code'] == 'LUMI0051']
check(len(found) == 1 and found[0]['severity'] == 'warning' and '(4 units' in found[0]['message'] and
      ('Beta > Delta (implementation) > Beta' in found[0]['message'] or
       'Delta > Beta > Delta (implementation)' in found[0]['message']), 'the shortest circle told', str(found))

code, result = answer('--check')
check(code == 1 and not result['ok'], '--check: a circle is an error')

code, result = answer('--why=Delta')
check(code == 0 and [(s['name'], s['line'], s['implementation']) for s in result['uses']['why']] ==
      [('App', 4, False), ('Alpha', 6, False), ('Beta', 11, True), ('Delta', 0, False)], 'why: a unit of the project',
      str(result)[:400])
code, result = answer('--why=System.SysConst')
way = [s['name'] for s in result['uses']['why']] if code == 0 else []
check(way[:2] == ['App', 'Alpha'] and way[-1:] == ['System.SysConst'] and len(way) > 3,
      'why: through the compiled units', str(result)[:400])
code, result = answer('--why=NoSuchUnit')
check(code == 1 and result['diagnostics'][0]['code'] == 'LUMI0052', 'why: a unit nothing leads to')

code, text = lumi('--dot')
check(code == 0 and text.startswith('digraph uses {') and text.rstrip().endswith('}') and
      '"Beta" -> "Delta" [style=dashed, color=red];' in text and '"Alpha" -> "System.Leaf";' in text and
      'SysUtils' not in text, '--dot', text[:600])

# no circle
unit('Gamma')
unit('Delta')
code, result = answer('--check')
check(code == 0 and result['uses']['cycles'] == [] and not result['diagnostics'], 'no circle, no diagnostic', str(result)[:300])

shutil.rmtree(WORK, ignore_errors=True)
print('USES OK' if not failures else f'USES FAILED: {failures}')
sys.exit(1 if failures else 0)
