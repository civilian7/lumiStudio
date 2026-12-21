r"""System.NetEncoding's Base64 against Delphi: Base64Compare.fpr, built from source on the platform's RTL (the static
units and the rtl package's, lib\win64), prints one line a case; the output must equal Base64Compare.expected, Delphi
13.2's output of the same program (dcc64).
  python -I run_netencoding.py"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
HERE = os.path.dirname(os.path.abspath(__file__))
PPC = os.path.join(os.environ.get('LUMI_TOOLCHAIN') or os.path.join(os.path.dirname(ROOT), 'MoonCompiler', 'toolchain'), 'bin', 'x86_64-win64', 'ppcx64.exe')
OUT = os.path.join(ROOT, 'out', 'tests', 'rtl', 'netencoding')
LIB = os.path.join(ROOT, 'lib', 'win64')

os.makedirs(OUT, exist_ok=True)
built = subprocess.run([PPC, '-n', '-B', '@' + os.path.join(LIB, 'static.cfg'), '@' + os.path.join(ROOT, 'platform.cfg'), '-O3',
                        '-FU' + OUT, '-FE' + OUT, '-Fu' + LIB, '-vq', os.path.join(HERE, 'Base64Compare.fpr')],
                       cwd=ROOT, capture_output=True, text=True, errors='replace')
exe = os.path.join(OUT, 'Base64Compare.exe')
if built.returncode != 0 or not os.path.exists(exe):
    print(built.stdout[-3000:], built.stderr[-2000:])
    sys.exit('FAIL build Base64Compare')

ran = subprocess.run([exe], capture_output=True, text=True, encoding='utf-8', errors='replace')
actual = ran.stdout.splitlines()
with open(os.path.join(HERE, 'Base64Compare.expected'), encoding='utf-8-sig') as f:
    expected = f.read().splitlines()
failures = 0 if ran.returncode == 0 else 1
for number, (want, got) in enumerate(zip(expected, actual), 1):
    if want != got:
        failures += 1
        print(f'FAIL line {number}\n  expected {want}\n  actual   {got}')
if len(expected) != len(actual):
    failures += 1
    print(f'FAIL {len(actual)} lines, expected {len(expected)}')
print('NETENCODING COMPARE OK' if failures == 0 else f'NETENCODING: {failures} failures')
sys.exit(1 if failures else 0)
