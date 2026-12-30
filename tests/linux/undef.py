# what the compiled units still take from outside: symbols no unit and no C library defines (Windows'), and names of
# Windows libraries in delayed declarations.  run.sh undef [unit or unit*]...
import os, pathlib, re, subprocess, sys
S = pathlib.Path(os.environ['LUMI_LINUX_CHECK'])
objs = {}
for d in ('rtlout', 'pkgout', 'base'):
    for p in (S/d).glob('*.o'): objs.setdefault(p.stem, p)
def nm(args, files):
    return subprocess.run(['nm', *args, *map(str, files)], capture_output=True, text=True, errors='replace').stdout
have = set()
for p in objs.values(): have |= {l.split()[-1] for l in nm(['--defined-only'], [p]).split('\n') if len(l.split()) == 3}
for l in ('libc.so.6', 'libm.so.6', 'libgcc_s.so.1', 'ld-linux-x86-64.so.2'):
    have |= {x.split()[-1].split('@')[0] for x in nm(['-D', '--defined-only'], ['/lib64/' + l]).split('\n') if x.split()}
want = [w.lower() for w in sys.argv[1:]]
for n, p in sorted(objs.items()):
    if n.lower().startswith(('win32.', 'winapi.', 'system.win.')): continue
    if want and not any(n.lower() == w or n.lower().startswith(w + '*') for w in want): continue
    u = sorted({l.split()[-1] for l in nm(['-u'], [p]).split('\n') if l.split()} - have)
    d = sorted(set(re.findall(rb'[\w\-]+\.dll', p.read_bytes(), re.I)))
    w = sorted({x for x in subprocess.run(['nm','-u',str(p)],capture_output=True,text=True).stdout.split() if re.match(r'(WIN32|WINAPI)\.', x)})
    if u or d: print('%-42s %3d %s  %s' % (n, len(u), ' '.join(u)[:300], b' '.join(d).decode()))
    elif w: print('%-42s     (names %s)' % (n, ' '.join(w)[:120]))
