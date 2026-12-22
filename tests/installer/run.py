"""lumi package on tests\\installer\\hello: dist, the generated script, the installer, a silent install and uninstall
into the build folder, the script's errors at their lines, --eject keeping the project's own script, and a "sign"
section without a certificate refused.

python -I tests\\installer\\run.py        (from lumi\\; Inno Setup 7: tools\\innosetup, or LUMI_ISCC)
"""
import json, shutil, subprocess, sys
from pathlib import Path

root = Path(__file__).resolve().parents[2]
lumi = root / 'bin' / 'lumi.exe'
work = root / 'out' / 'tests' / 'installer' / 'work'
failures = []


def check(name, ok, detail=''):
    print(('ok   ' if ok else 'FAIL ') + name + ('' if ok else ': ' + detail))
    if not ok:
        failures.append(name)


def package(*options):
    run = subprocess.run([str(lumi), 'package', str(work), '--json', *options], capture_output=True, text=True,
                         encoding='utf-8', errors='replace')
    line = [l for l in run.stdout.splitlines() if l.startswith('{')]
    return json.loads(line[-1]) if line else {'ok': False, 'diagnostics': [], 'raw': run.stdout + run.stderr}


shutil.rmtree(work, ignore_errors=True)
shutil.copytree(Path(__file__).parent / 'hello', work)

report = package()
made = report.get('package', {})
dist = Path(made.get('dist', ''))
check('package ok', report.get('ok'), json.dumps(report)[:400])
check('dist has the program and readme', (dist / 'Hello.exe').exists() and (dist / 'readme.txt').exists())
installer = Path(made.get('installer', ''))
check('installer made', installer.name == 'hello-setup-1.2.3.exe' and installer.exists(), str(installer))

if installer.exists():
    image = installer.read_bytes()
    check('installer is 64-bit', image[int.from_bytes(image[0x3c:0x40], 'little') + 4:][:2] == b'\x64\x86')
    checked = package('--check')
    check('a check leaves the installer', checked.get('ok') and installer.exists() and
          not (installer.parent / 'check').exists())

target = work / 'out' / 'installtest'
if installer.exists():
    subprocess.run([str(installer), '/VERYSILENT', '/SUPPRESSMSGBOXES', '/CURRENTUSER', '/NOICONS', '/DIR=' + str(target)],
                   check=False)
    check('installed', (target / 'Hello.exe').exists())
    said = subprocess.run([str(target / 'Hello.exe')], capture_output=True, text=True).stdout.strip()
    check('installed program runs', said == 'hello', said)
    subprocess.run([str(target / 'unins000.exe'), '/VERYSILENT', '/SUPPRESSMSGBOXES'], check=False)
    import time
    for _ in range(20):
        if not (target / 'Hello.exe').exists():
            break
        time.sleep(0.5)
    check('uninstalled', not (target / 'Hello.exe').exists())

(work / 'installer.custom.iss').write_text('[Setup]\nBogusDirective=1\n', encoding='utf-8')
report = package('--check')
errors = [d for d in report.get('diagnostics', []) if d.get('code') == 'LUMI0042']
check('script error at its line', not report.get('ok') and errors and errors[0]['line'] == 2 and
      errors[0]['file'].endswith('installer.custom.iss'), json.dumps(report.get('diagnostics'))[:400])
for name, text, line, column, said in (
        ('[Code]', '[Code]\nprocedure X;\nbegin\n  Foo;\nend;\n', 4, 3, "Unknown identifier 'Foo'"),
        ('preprocessor', '#define X 1\n#define Y X +\n', 2, None, 'xpression')):
    (work / 'installer.custom.iss').write_text(text, encoding='utf-8')
    report = package('--check')
    found = [d for d in report.get('diagnostics', []) if d.get('code') == 'LUMI0042']
    check(name + ' error: its line, column and text', not report.get('ok') and len(found) == 1 and
          found[0]['line'] == line and (found[0]['column'] == column if column else found[0]['column'] > 0) and
          said in found[0]['message'], json.dumps(found)[:400])
(work / 'installer.custom.iss').write_text('#pragma warning "look here"\n', encoding='utf-8')
report = package('--check')
check('warning reported', report.get('ok') and any(d.get('severity') == 'warning' and d.get('message') == 'look here' and
                                                   d['line'] == 1 and d['file'].endswith('\\installer.custom.iss')
                                                   for d in report.get('diagnostics', [])), json.dumps(report)[:400])
(work / 'installer.custom.iss').unlink()

report = package('--eject')
check('eject makes installer.iss', report.get('ok') and (work / 'installer.iss').exists())
report = package('--eject')
check('eject keeps the project\'s script', not report.get('ok') and
      any(d.get('code') == 'LUMI0040' for d in report.get('diagnostics', [])))
report = package('--check')
check('the project\'s own script compiles', report.get('ok') and made and
      Path(report['package']['script']).name == 'installer.iss', json.dumps(report)[:400])

project = json.loads((work / 'hello.lumiproj').read_text(encoding='utf-8'))
project['sign'] = {'timestamp': 'http://timestamp.digicert.com'}
(work / 'hello.lumiproj').write_text(json.dumps(project), encoding='utf-8')
report = package()
check('sign without a certificate refused', not report.get('ok') and
      any(d.get('code') == 'LUMI0041' for d in report.get('diagnostics', [])))

print('%d failed' % len(failures) if failures else 'all passed')
sys.exit(1 if failures else 0)
