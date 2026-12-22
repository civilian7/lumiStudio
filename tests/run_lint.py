"""lumi lint (Insight.Inspections, LUMI4001..): what it reports in tests/lint, and nothing else.

LintBad.pas names the codes in "// expect LUMI4012" comments at their lines; LintGood.pas has none.
Prints LINT OK, exit code 0, when every check passes."""

import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
SOURCE = ROOT / 'tests' / 'lint'
WORK = ROOT / 'out' / 'tests' / 'lint-work'
STYLE = {'LUMI4001', 'LUMI4004', 'LUMI4005'}
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(command, target):
    run = subprocess.run([str(LUMI), command, str(target), '--json'], capture_output=True, timeout=300)
    text = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
    return run.returncode, json.loads(text[-1])


def found(result):
    return {(Path(d['file']).name, d['line'], d['code']) for d in result['diagnostics'] if d['code'].startswith('LUMI40')}


def expected(folder):
    places = set()
    for name in ('LintBad.pas', 'LintGood.pas'):
        for number, line in enumerate((folder / name).read_text('utf-8-sig').splitlines(), 1):
            match = re.search(r'// expect (LUMI\d+)', line)
            if match:
                places.add((name, number, match.group(1)))
    return places


def project(settings):
    shutil.rmtree(WORK, ignore_errors=True)
    shutil.copytree(SOURCE, WORK)
    (WORK / 'lint.lumiproj').write_text(json.dumps({'main': 'LintApp.fpr', **settings}), 'utf-8')
    return WORK


wanted = expected(SOURCE)
check(len({code for _, _, code in wanted}) == 11, 'the inspections have a case', str(wanted))

code, result = lumi('lint', project({}))
check(code == 0 and result['ok'] and found(result) == wanted, 'lint: the expected places, no others',
      f'{code} missing {sorted(wanted - found(result))} extra {sorted(found(result) - wanted)}')
check(not (WORK / 'out').exists(), 'lint: builds nothing')

# a build reports what is wrong, not what is a matter of style; an up-to-date one too
code, result = lumi('build', WORK)
plain = {place for place in wanted if place[2] not in STYLE}
check(code == 0 and found(result) == plain, 'build: without the style ones',
      f'{code} missing {sorted(plain - found(result))} extra {sorted(found(result) - plain)}')
code, result = lumi('build', WORK)
check(code == 0 and found(result) == plain, 'build, nothing changed: reported again')

# .lumiproj "lint"
code, result = lumi('build', project({'lint': {'disable': ['LUMI4012', 'sameBranches'], 'enable': ['with'],
                                               'errors': ['notRaised'], }}))
rest = {place for place in wanted if place[2] not in ('LUMI4012', 'LUMI4014')}
check(code == 1 and not result['ok'] and found(result) == rest, 'lint settings: disable and enable',
      f'{code} missing {sorted(rest - found(result))} extra {sorted(found(result) - rest)}')
check({d['code'] for d in result['diagnostics'] if d['severity'] == 'error'} == {'LUMI4015'}, 'lint settings: errors')
code, result = lumi('lint', project({'lint': {'disable': ['nosuch']}}))
check(any(d['code'] == 'LUMI0012' and 'nosuch' in d['message'] for d in result['diagnostics']), 'lint settings: an unknown name')

# a file, a folder without a project, neither
code, result = lumi('lint', WORK / 'LintBad.pas')
check(code == 0 and found(result) == wanted, 'lint: one file', f'{code} {len(found(result))}')
(WORK / 'lint.lumiproj').unlink()
code, result = lumi('lint', WORK)
check(code == 0 and found(result) == wanted, 'lint: a folder without a project', f'{code} {len(found(result))}')
code, result = lumi('lint', WORK / 'nothing')
check(code == 1 and not result['ok'], 'lint: no such folder')

# code that does not compile: the compiler's errors alone
project({})
(WORK / 'LintGood.pas').write_text((WORK / 'LintGood.pas').read_text('utf-8-sig').replace('var Total := 0;', 'var Total := ;'), 'utf-8')
code, result = lumi('build', WORK)
check(code == 1 and not found(result), 'build with an error: no inspections')

shutil.rmtree(WORK, ignore_errors=True)
print('LINT OK' if not failures else f'LINT FAILED: {failures}')
sys.exit(1 if failures else 0)
