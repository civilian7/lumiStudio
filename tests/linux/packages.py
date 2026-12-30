# lumi's RTL as packages (rtllinux, rtl from rtl.fpk's contents), test packages over them and a host that loads those
# while it runs, against what build compiled.  run.sh packages [--keep] [--server]: --keep takes the RTL packages of
# the last run, --server makes lumiServer's server.fpk too
import os, pathlib, re, shutil, struct, subprocess, sys
S = pathlib.Path(os.environ['LUMI_LINUX_CHECK']); L = S/'src/lumi'; H = pathlib.Path(os.environ['LUMI_TESTS'])
P = os.environ['LINUXPKG_PORT'] + '/toolchain/bin/ppcx64'
W = S/'pkgtest'; O = W/'out'
if '--keep' not in sys.argv: shutil.rmtree(W, ignore_errors=True)
O.mkdir(parents=True, exist_ok=True)
FU = ['-Fu%s' % O] + ['-Fu%s/%s' % (S, d) for d in ('rtlout', 'pkgout', 'base')] + ['-Fl%s/base' % S, '-Fo%s/base' % S, '-Fl%s' % O, '-Fp%s' % O, '-Fu%s' % W]
def compile(source, *more):
    name = re.sub(r'\W', '_', source)
    r = subprocess.run([P, '-n', '-Sgic', '-dPOSIX', '-dMOONCOMPILER_UNICODE_DEFAULT', '-dMOONCOMPILER_VANILLA_RUNTIME', '@%s/platform.cfg' % S, '-vew', '-FU%s' % O, '-FE%s' % O,
                        *FU, *more, source], capture_output=True, text=True, errors='replace', cwd=W)
    log = r.stdout + r.stderr; (O/(name + '.log')).write_text(log)
    print('== %-14s %s' % (source, 'OK' if r.returncode == 0 else 'FAIL'))
    if r.returncode:
        for l in [l for l in log.split('\n') if re.search(r'Error|Fatal|undefined|multiple|ld[:.]', l)][:25]: print('    ' + l[:240])
        sys.exit(1)
    return log
def package(name, requires, contains, *more):
    (W/(name + '.fpk')).write_text('package %s;\n{$RUNONLY}\n%scontains\n  %s;\nend.\n' %
        (name, 'requires\n  %s;\n' % ', '.join(requires) if requires else '', ',\n  '.join(contains)))
    return compile(name + '.fpk', '-Cg', *more)
def real(path, *more):   # a package's own source, as it is in the repository
    d = L/path; text = d.read_text(encoding='utf-8-sig').replace('\r', ''); (W/d.name).write_text(text, encoding='utf-8')
    if more:   # its units first: a package takes compiled ones
        units = re.search(r'\bcontains\b(.*?);', re.sub(r'\{.*?\}', '', text, flags=re.S), re.S).group(1)
        (W/(d.stem + '_all.pas')).write_text('unit %s_all;\ninterface\nuses\n%s;\nimplementation\nend.\n' % (d.stem, units))
        compile(d.stem + '_all.pas', '-Cg', *more)
    log = compile(d.name, '-Cg', '-Fi%s' % L, '-Fi%s' % d.parent, *more)
    print('    units taken in besides:', ' '.join(sorted(set(re.findall(r'(\S+) (?:is )?implicitly', log)))))
if '--keep' not in sys.argv:
    for p in ('rtl/linux/rtllinux.fpk', 'rtl/rtl.fpk', 'rtl/linux/rtllinuxx.fpk'): real(p, *(['-Fu%s/system' % L, '-Fi%s/system' % L] if p.endswith('xx.fpk') else []))
for p in (H/'packages').iterdir(): (W/p.name).write_text(p.read_text(encoding='utf-8'), encoding='utf-8')
def res(kind, name, data):   # a .res file
    def field(x): return struct.pack('<HH', 0xFFFF, x) if isinstance(x, int) else x.encode('utf-16le') + b'\0\0'
    k = field(kind) + field(name); k += b'\0' * (-len(k) % 4)
    b = struct.pack('<II', len(data), 8 + len(k) + 16) + k + struct.pack('<IHHII', 0, 0x30, 0, 0, 0) + data
    return b + b'\0' * (-len(b) % 4)
(W/'low.res').write_bytes(struct.pack('<IIHHHHIHHII', 0, 32, 0xFFFF, 0, 0xFFFF, 0, 0, 0, 0, 0, 0) + res(10, 'GREETING', '안녕'.encode()))
A = ['rtlwin', 'rtl']   # as every package of the platform says it
for u in ('PkgApi', 'PkgLow', 'PkgTop', 'PkgBad1', 'PkgBad2', 'PkgGone', 'PkgNeed', 'PkgExt'): compile(u + '.pas', '-Cg')
package('apipkg', A, ['PkgApi'])
package('lowpkg', A + ['apipkg'], ['PkgLow'])
package('toppkg', A + ['apipkg', 'lowpkg'], ['PkgTop'])
package('badpkg', A + ['apipkg'], ['PkgBad1', 'PkgBad2'])
package('gonepkg', A, ['PkgGone'])
package('needpkg', A + ['apipkg', 'gonepkg'], ['PkgNeed'])
package('extpkg', ['rtlwin', 'rtl', 'rtlwinx'], ['PkgExt'])
(O/'libgonepkg.so').unlink()
U = ['-FPrtllinux', '-FPrtl', '-FPapipkg']
def run(name, env=None):
    r = subprocess.run(['timeout', '60', str(O/name)], capture_output=True, text=True, errors='replace', cwd='/')
    text = r.stdout + r.stderr
    print('%s exit %d ok=%d' % (name, r.returncode, len(re.findall('(?m)^ok', text))))
    print('\n'.join(l for l in text.split('\n') if l and not l.startswith('ok')))
compile('host.dpr', '-dWITH_CTHREADS', *U); run('host')
compile('host.dpr', '-B-', '-ohost2', *U); run('host2')
compile('static.dpr', '-Fu%s/system' % L); run('static')
compile('exthost.dpr', '-FPrtllinux', '-FPrtl', '-FPrtllinuxx'); run('exthost')
# the platform's own packages up to the server's: a program linked with them, and one that loads the last ones
order = []
def visit(path):
    if path in order: return
    names = re.search(r'\brequires\b(.*?);', re.sub(r'\{.*?\}', '', (L/path).read_text(encoding='utf-8-sig'), flags=re.S), re.S).group(1)
    for n in re.split(r'[\s,]+', names.strip()):
        if n not in ('rtl', 'rtlwin', 'rtlwinx'): visit(FOUND[n])
    order.append(path)
FOUND = {f.stem: f.relative_to(L) for d in ('rtl', 'net', 'data', 'system') for f in (L/d).glob('*.fpk')}
SERVER = S/'src/server/server.fpk'
if '--server' in sys.argv: (L/'server').mkdir(exist_ok=True); FOUND['server'] = pathlib.Path('server/server.fpk'); (L/FOUND['server']).write_bytes(SERVER.read_bytes())
visit(FOUND['netserver']); visit(FOUND['dbsql'])
for path in order: real(path)
compile('nethost.dpr', '-FPrtllinux', '-FPrtl', '-FPrtllinuxx', *['-FP' + path.stem for path in order]); run('nethost')
if '--server' in sys.argv: real(FOUND['server'])   # does not link yet: its units still use Winapi
compile('loadhost.dpr', '-FPrtllinux', '-FPrtl', '-FPrtllinuxx'); run('loadhost')
for f in ('host', 'exthost', 'nethost', 'librtl.so', 'librtllinux.so', 'librtllinuxx.so', 'libextpkg.so', 'libtoppkg.so', 'static'):
    d = subprocess.run(['readelf', '-dW', str(O/f)], capture_output=True, text=True).stdout
    print('%-16s %6d KB  needs %s' % (f, (O/f).stat().st_size // 1024, ' '.join(re.findall(r'NEEDED.*\[(.*?)\]', d))))
