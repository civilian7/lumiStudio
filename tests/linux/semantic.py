# run.sh semantic [-v] [names...]: tests/rtl/semantic on Linux, against what build compiled
import os, pathlib, re, shutil, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
S = pathlib.Path(os.environ['LUMI_LINUX_CHECK']); L = S/'src/lumi'; T = pathlib.Path(os.environ['LUMI_ROOT'])/'tests/rtl/semantic'
P = os.environ['LINUXPKG_PORT'] + '/toolchain/bin/ppcx64'
W = S/'semantic'; names = [a for a in sys.argv[1:] if a[0] != '-']; verbose = '-v' in sys.argv
if not names: shutil.rmtree(W, ignore_errors=True)
SRC = W/'src'; SRC.mkdir(parents=True, exist_ok=True)
for p in T.iterdir():
    if p.is_file(): (SRC/p.name).write_text(re.sub(r'(?i)\bmormot\.core\.fpcx64mm\s*(,|(?=;))', '', p.read_text(encoding='utf-8-sig', errors='replace')), encoding='utf-8')
M = re.compile(r"WriteLn\(\s*'([A-Z0-9_]*(?:PASS|OK))'", re.I)
def one(n):
    o = W/n; o.mkdir(exist_ok=True)
    f = ['-Fu%s/%s' % (S, d) for d in ('rtlout', 'pkgout', 'base')] + ['-Fo%s/base' % S, '-Fl%s/base' % S, '-Fu%s' % SRC]
    r = subprocess.run([P, '-n', '@%s/platform.cfg' % S, '-Cg', '-O3', '-Sgic', '-dMOONCOMPILER_UNICODE_DEFAULT', '-dMOONCOMPILER_VANILLA_RUNTIME', *f, '-FU%s' % o, '-FE%s' % o, str(SRC/(n + '.dpr'))],
                       capture_output=True, text=True, errors='replace', cwd=o)
    if r.returncode: return n, 'build: ' + ' | '.join(l for l in (r.stdout + r.stderr).split('\n') if re.search('Error|Fatal|undefined', l))[:300 if not verbose else 3000]
    try: x = subprocess.run([str(o/n)], capture_output=True, text=True, errors='replace', timeout=180, cwd=o)
    except subprocess.TimeoutExpired: return n, 'timeout'
    m = M.search((SRC/(n + '.dpr')).read_text())
    if x.returncode or (m and m.group(1) not in x.stdout): return n, 'run %d: %s' % (x.returncode, (x.stdout + x.stderr)[-300 if not verbose else -3000:].replace('\n', ' / '))
    return n, None
with ThreadPoolExecutor(8) as pool: rs = list(pool.map(one, names or sorted(p.stem for p in T.glob('*.dpr'))))
bad = [r for r in rs if r[1]]
for r in bad: print('FAIL', *r)
print('semantic: %d of %d passed' % (len(rs) - len(bad), len(rs)))
