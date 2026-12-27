"""What a clean Windows does not have: lumi package --dist and lumi imports on tests\\deployment, a program that imports
vcomp140.dll (of the Visual C++ runtime, on this computer or not) and wlanapi.dll (not on every Windows Server) - as the
program starts, then "delayed".

python -I tests\\run_deployment.py
Prints DEPLOYMENT OK, exit code 0, when every check passes."""

import json
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'deployment-work'
FLAGS = subprocess.CREATE_NO_WINDOW
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def package(project):
    """the project packaged: whether it could be, and what was said of the package"""
    (WORK / 'deployment.lumiproj').write_text(json.dumps(project), encoding='utf-8')
    run = subprocess.run([str(LUMI), 'package', str(WORK), '--dist', '--json'], capture_output=True, timeout=600,
                         creationflags=FLAGS)
    text = run.stdout.decode('utf-8', errors='replace')
    report = json.loads(next((line for line in text.splitlines() if line.startswith('{')), '{}'))
    said = [f"{d['code']} {d['severity']} {d['message']}" for d in report.get('diagnostics', [])
            if d.get('code') in ('LUMI0040', 'LUMI0044')]
    return bool(report.get('ok')), said, text


def imports(folder):
    run = subprocess.run([str(LUMI), 'imports', str(folder)], capture_output=True, timeout=60, creationflags=FLAGS)
    return run.returncode, run.stdout.decode('utf-8', errors='replace')


shutil.rmtree(WORK, ignore_errors=True)
shutil.copytree(ROOT / 'tests' / 'deployment', WORK)
project = {'main': 'Deployment.fpr'}

ok, said, text = package(project)
check(not ok and any('LUMI0040 error vcomp140.dll' in line and 'Redistributable' in line for line in said),
      'the Visual C++ runtime that is not in the package stops it', text)
check(any('LUMI0044 warning wlanapi.dll' in line and 'Deployment.exe' in line for line in said),
      'a DLL of Windows that not every Windows has: a warning', said)
code, output = imports(WORK / 'out' / 'dist')
check(code == 1 and 'vcomp140.dll' in output and 'wlanapi.dll' in output and 'kernel32' not in output,
      'lumi imports: both, and nothing every Windows has', output)

# the project's own copy (any file will do: nothing is run)
(WORK / 'vcomp140.dll').write_bytes(b'')
ok, said, text = package({**project, 'package': {'files': ['vcomp140.dll']}})
check(ok and not any('LUMI0040' in line for line in said), 'the runtime among "files": packaged', text)
(WORK / 'vcomp140.dll').unlink()
(WORK / 'vc_redist.x64.exe').write_bytes(b'')
ok, said, text = package({**project, 'package': {'files': ['vc_redist.x64.exe']}})
check(ok and not any('LUMI0040' in line for line in said), 'its installer among "files": packaged', text)

ok, said, text = package({**project, 'defines': ['DELAYED']})
check(ok and not said, 'delayed: packaged, and nothing said', text)
code, output = imports(WORK / 'out' / 'dist')
check(code == 0 and not output.strip(), 'lumi imports: nothing', output)

print('DEPLOYMENT OK' if not failures else f'DEPLOYMENT FAIL failures={len(failures)}')
sys.exit(1 if failures else 0)
