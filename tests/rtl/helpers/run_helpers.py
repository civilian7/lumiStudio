r"""The RTL helper checks, built from source on the platform's RTL:
- HelperExtra.fpr checks itself (the platform's own helper additions): 'ok'/'FAIL' lines and HELPERS OK.
- HelperCompare.fpr prints the Delphi helper surface (string, number, char, GUID helpers); its output must equal
  HelperCompare.expected. That file is Delphi 13.2's output except where the platform differs on purpose:
  Single and Double ToString give the shortest text that reads back the same value (0.1, not 0.100000001490116;
  0.3333333333333333 with 16 digits), FloatToStr(Single.MaxValue) the Single's own digits, and 'İ'.ToLower is 'i'
  (Unicode's lower case; Delphi returns the letter unchanged).
  python -I run_helpers.py"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
HERE = os.path.dirname(os.path.abspath(__file__))
PPC = os.path.join(os.environ.get('LUMI_TOOLCHAIN') or os.path.join(os.path.dirname(ROOT), 'MoonCompiler', 'toolchain'), 'bin', 'x86_64-win64', 'ppcx64.exe')
OUT = os.path.join(ROOT, 'out', 'tests', 'rtl', 'helpers')
LIB = os.path.join(ROOT, 'lib', 'win64')


def build(name):
    os.makedirs(OUT, exist_ok=True)
    command = [PPC, '-n', '-B', '@' + os.path.join(LIB, 'static.cfg'), '@' + os.path.join(ROOT, 'platform.cfg'), '-O3',
               '-FU' + OUT, '-FE' + OUT, '-vq', os.path.join(HERE, name + '.fpr')]
    built = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, errors='replace')
    exe = os.path.join(OUT, name + '.exe')
    if built.returncode != 0 or not os.path.exists(exe):
        print(built.stdout[-3000:], built.stderr[-2000:])
        sys.exit('FAIL build ' + name)
    return exe


failures = 0
ran = subprocess.run([build('HelperExtra')], capture_output=True, text=True, encoding='utf-8', errors='replace')
bad = [line for line in ran.stdout.splitlines() if line.startswith('FAIL')]
print('\n'.join(bad))
if ran.returncode != 0 or bad or 'HELPERS OK' not in ran.stdout:
    failures += 1

actual_file = os.path.join(OUT, 'HelperCompare.txt')
subprocess.run([build('HelperCompare'), actual_file], capture_output=True)
with open(actual_file, encoding='utf-8-sig') as f:
    actual = f.read().splitlines()
with open(os.path.join(HERE, 'HelperCompare.expected'), encoding='utf-8-sig') as f:
    expected = f.read().splitlines()
for number, (want, got) in enumerate(zip(expected, actual), 1):
    if want != got:
        failures += 1
        print(f'FAIL line {number}\n  expected {want}\n  actual   {got}')
if len(expected) != len(actual):
    failures += 1
    print(f'FAIL {len(actual)} lines, expected {len(expected)}')
print('HELPER COMPARE OK' if failures == 0 else f'HELPERS: {failures} failures')
sys.exit(1 if failures else 0)
