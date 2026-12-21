r"""RTL semantic checks taken from MoonCompiler's RTL-test (RTL-test\semantic at 388e5d93), built against the
platform's RTL (lib\win64\static.cfg, platform.cfg) at -O3 and run. Each program prints its PASS/OK marker and
exits 0 when every check holds.

Only the RTL ones were taken (strings, formatting, collections, files, streams, encodings, threads and tasks,
RTTI, variants, math) that pass on the platform. Left out, with the reason:
- needing units the platform does not have (FPC's BufStream, StreamEx, Generics.MemoryExpanders, FPC's
  System.JSON, URIParser, Sockets ...) or helper units from other folders;
- expecting FPC's behavior where the platform follows Delphi 13.2 (checked against dcc64): Contains/EndsText
  with IgnoreCase on non-ASCII and empty text, FloatToDecimal on values that round to zero;
- needing a resource file from the compiler's test tree (file_resource_semantic);
- FPC-specific checks: the order of management operators on locals (record_management_operators,
  tlist_operator_records), the comparison of RawByteString concatenations (unicode_conversion).

  python -I run.py [--jobs N] [names ...]"""
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
PPC = os.path.join(os.environ.get('LUMI_TOOLCHAIN') or os.path.join(os.path.dirname(ROOT), 'MoonCompiler', 'toolchain'), 'bin', 'x86_64-win64', 'ppcx64.exe')
OUT = os.path.join(ROOT, 'out', 'tests', 'rtl', 'semantic')
MARKER = re.compile(r"WriteLn\(\s*'([A-Z0-9_]*(?:PASS|OK))'", re.IGNORECASE)


def run_one(name):
    source = os.path.join(HERE, name + '.dpr')
    with open(source, encoding='utf-8', errors='replace') as f:
        found = MARKER.search(f.read())
    folder = os.path.join(OUT, name)
    os.makedirs(folder, exist_ok=True)
    built = subprocess.run([PPC, '-n', '@' + os.path.join(ROOT, 'lib', 'win64', 'static.cfg'), '@' + os.path.join(ROOT, 'platform.cfg'),
                            # the rtl package's units (System.NetEncoding, System.Hash ...: source\system) are in lib\win64
                            '-O3', '-vq', '-FE' + folder, '-FU' + folder, '-Fu' + os.path.join(ROOT, 'lib', 'win64'), '-Fu' + HERE, source],
                           capture_output=True, text=True, errors='replace', cwd=ROOT)
    exe = os.path.join(folder, name + '.exe')
    if built.returncode or not os.path.exists(exe):
        return name, 'build: ' + ' | '.join(line for line in built.stdout.splitlines() if 'Error' in line or 'Fatal' in line)[:300]
    try:
        ran = subprocess.run([exe], capture_output=True, text=True, errors='replace', timeout=180, cwd=folder)
    except subprocess.TimeoutExpired:
        return name, 'timeout'
    if ran.returncode != 0 or (found and found.group(1) not in ran.stdout):
        return name, 'run: ' + (ran.stdout + ran.stderr)[-300:].replace('\n', ' / ')
    return name, None


def main():
    jobs = 6
    names = [arg for arg in sys.argv[1:] if not arg.startswith('--')]
    if '--jobs' in sys.argv:
        jobs = int(sys.argv[sys.argv.index('--jobs') + 1])
        names = [name for name in names if name != str(jobs)]
    if not names:
        names = sorted(entry[:-4] for entry in os.listdir(HERE) if entry.endswith('.dpr'))
    with ThreadPoolExecutor(jobs) as pool:
        results = list(pool.map(run_one, names))
    failures = [(name, problem) for name, problem in results if problem]
    for name, problem in failures:
        print('FAIL', name, problem)
    print(f'RTL SEMANTIC {"OK" if not failures else "FAILED"}: {len(results) - len(failures)} of {len(results)} passed')
    sys.exit(1 if failures else 0)


main()
