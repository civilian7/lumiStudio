r"""Run-time benchmarks: Bench.dpr built by Delphi (dcc64, when installed) and by the platform at each optimization
level, run in turns (the builds alternate within each round, so a busy moment hits all of them) and the median
of the rounds reported. The checksums must agree: a build that disagrees computed something else.

  python -I tests\bench\run.py [--rounds N] [--only name,name] [--variants O2,O3,delphi] [--no-build]

Builds and results go to out\bench (results.json, the last run's medians). Optimization levels come from the
project file (bench.lumiproj "optimization"), written for each build, so lumi passes exactly what a project of
the user's would."""
import json
import os
import shutil
import statistics
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.join(ROOT, 'tests', 'bench')
OUT = os.path.join(ROOT, 'out', 'bench')
LUMI = os.path.join(ROOT, 'bin', 'lumi.exe')
DCC = r'C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\dcc64.exe'
LEVELS = {'O-': 0, 'O1': 1, 'O2': 2, 'O3': 3}


def arg(name, default):
    if name in sys.argv:
        return sys.argv[sys.argv.index(name) + 1]
    return default


def build_platform(variant):
    project = os.path.join(HERE, 'bench.lumiproj')
    with open(project, 'w', newline='\n') as f:
        json.dump({'main': 'Bench.dpr', 'optimization': LEVELS[variant]}, f, indent=2)
        f.write('\n')
    run = subprocess.run([LUMI, 'rebuild', HERE], capture_output=True, text=True, errors='replace')
    if run.returncode:
        sys.exit(f'{variant}: lumi rebuild failed\n{run.stdout}{run.stderr}')
    target = os.path.join(OUT, variant)
    os.makedirs(target, exist_ok=True)
    shutil.copy2(os.path.join(ROOT, 'out', 'tests', 'bench', 'Bench.exe'), os.path.join(target, 'Bench.exe'))


def build_delphi():
    target = os.path.join(OUT, 'delphi')
    os.makedirs(os.path.join(target, 'dcu'), exist_ok=True)
    run = subprocess.run([DCC, '-B', '-Q', '-$O+', '-$R-', '-$Q-', '-E' + target, '-NU' + os.path.join(target, 'dcu'),
                          os.path.join(HERE, 'Bench.dpr')], capture_output=True, text=True, errors='replace')
    if run.returncode:
        sys.exit(f'delphi: dcc64 failed\n{run.stdout}{run.stderr}')


def main():
    rounds = int(arg('--rounds', '7'))
    variants = arg('--variants', 'delphi,O-,O2,O3').split(',')
    if 'delphi' in variants and not os.path.exists(DCC):
        variants.remove('delphi')
    os.makedirs(OUT, exist_ok=True)
    if '--no-build' not in sys.argv:
        for variant in variants:
            build_delphi() if variant == 'delphi' else build_platform(variant)
            print('built', variant, flush=True)
    exe = {v: os.path.join(OUT, v, 'Bench.exe') for v in variants}
    tests = subprocess.run([exe[variants[0]]], capture_output=True, text=True).stdout.split()
    only = arg('--only', '')
    if only:
        tests = [t for t in tests if t in only.split(',')]
    times = {t: {v: [] for v in variants} for t in tests}
    sums = {t: {} for t in tests}
    for _ in range(rounds):
        for test in tests:
            for variant in variants:
                line = subprocess.run([exe[variant], test], capture_output=True, text=True, timeout=600).stdout.split()
                times[test][variant].append(int(line[1]))
                sums[test].setdefault(variant, line[2])
    results = {}
    header = f"{'test':<20}" + ''.join(f'{v:>10}' for v in variants)
    print(header)
    for test in tests:
        medians = {v: statistics.median(times[test][v]) for v in variants}
        results[test] = {'median_ms': medians, 'checksums': sums[test]}
        agree = len(set(sums[test].values())) == 1
        print(f'{test:<20}' + ''.join(f'{medians[v]:>10.0f}' for v in variants) + ('' if agree else '   CHECKSUMS DIFFER'))
    with open(os.path.join(OUT, 'results.json'), 'w') as f:
        json.dump(results, f, indent=2)
    if any(len(set(r['checksums'].values())) != 1 for r in results.values()):
        sys.exit(1)


main()
