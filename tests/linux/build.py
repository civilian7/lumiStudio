# run.sh build: the RTL's units in one run (as lumi lib), then each package of the server's closure as a driver unit
import os, pathlib, re, subprocess, sys
S = pathlib.Path(os.environ['LUMI_LINUX_CHECK'])
L = S/'src/lumi'; SV = S/'src/server'
P = os.environ['LINUXPKG_PORT'] + '/toolchain/bin/ppcx64'
def text(p): return p.read_text(encoding='utf-8-sig', errors='replace').replace('\r', '')
def lines(p): return [x.strip() for x in text(p).split('\n') if x.strip() and not x.startswith('#')]
def run(args, log):
    r = subprocess.run(args, capture_output=True, text=True, errors='replace', cwd=log.parent)
    log.write_text(r.stdout + r.stderr)
    return r.returncode, [l for l in (r.stdout + r.stderr).split('\n') if re.search(r'Error:|Fatal:', l)]

units = lines(L/'rtl/units.txt')
units += lines(L/'rtl/win32/units.txt')
units += [p.stem for p in (L/'rtl/win').glob('Winapi.*.pas') if not re.search('ActiveX|ShlObj|MSXML|Credentials|WinRT', p.stem)]
(S/'rtlout/rtl_all.pas').write_text('unit rtl_all;\ninterface\nuses\n  %s;\nimplementation\nend.\n' % ',\n  '.join(units))
(S/'rtlout/rtl.cfg').write_text(text(L/'rtl/rtl.cfg'))
FU = []
for d in lines(L/'rtl/paths.txt') + ['win32']:
    FU += ['-Fu%s/rtl/%s' % (L, d), '-Fi%s/rtl/%s' % (L, d)]
base = ['-Fu%s/base' % S, '-Fo%s/base' % S, '-Fl%s/base' % S]
scopes = ['-FNWinapi', '-FNSystem.Win', '-FNSystem', '-FNData']
code, errs = run([P, '-n', '@%s/rtlout/rtl.cfg' % S, '-Cg'] + base + scopes + ['-FU%s/rtlout' % S, '-FE%s/rtlout' % S,
    '-vq', '-Se100000'] + FU + [str(S/'rtlout/rtl_all.pas')], S/'rtlout/build.log')
print('== rtl (units.txt)', 'OK' if code == 0 else 'FAIL %d' % len(errs))
for l in errs[:60]: print('    ' + l)
if code and '--keep' not in sys.argv: sys.exit(1)

fpks = {p.stem: p for p in list(L.glob('*/*.fpk')) + list(SV.rglob('*.fpk'))}
def read(n):
    s = text(fpks[n])
    s = re.sub(r'\{\$I\s+win32[^}]*\}', '', s, flags=re.I)
    s = re.sub(r'\{\$IFDEF MSWINDOWS\}.*?\{\$ENDIF\}', '', s, flags=re.S)
    s = re.sub(r'\{\$I\s+(\w+\.linux\.inc)\s*\}', lambda m: text(fpks[n].parent/m.group(1)), s, flags=re.I)
    s = re.sub(r'\{.*?\}', '', s, flags=re.S); s = re.sub(r'//[^\n]*', '', s)
    def sect(k):
        m = re.search(r'\b%s\b(.*?);' % k, s, re.S | re.I)
        return [x.strip() for x in m.group(1).split(',') if x.strip()] if m else []
    return sect('requires'), sect('contains')
order = []
def visit(n):
    if n in order: return
    for r in read(n)[0]: visit(r)
    order.append(n)
roots = 'reportdata aitesting sheet dataexcel server serveradmin serverconsole serveropenapi servertesting migrate auth jobs audit menus files testing'.split()
for r in roots if SV.exists() else 'reportdata aitesting sheet dataexcel net testing'.split(): visit(r)   # without lumiServer beside the checkout: the platform's own
F = ['-Fu%s/rtlout' % S] + base
for d in ['system', 'rtl', 'rtl/data', 'data', 'net', 'report', 'ai', 'testing']:
    F += ['-Fu%s/%s' % (L, d), '-Fi%s/%s' % (L, d)]
for d in [SV] + [x for x in SV.iterdir() if x.is_dir()] if SV.exists() else []:
    F += ['-Fu%s' % d, '-Fi%s' % d]
F += ['-Fi%s' % L, '-Fu%s/src/common' % S]
(S/'platform.cfg').write_text(text(S/'src/platform.cfg'))
out = S/'pkgout'; out.mkdir(exist_ok=True)
failed = 0
for n in order:
    req, con = read(n)
    if n in ('rtlwin', 'rtlwinx') and '--windows' not in sys.argv: continue  # Windows' own packages: their units come in as used
    if n == 'rtl':
        have = {x.stem.lower() for x in (S/'rtlout').glob('*.ppu')}
        con = [u for u in con if u.lower() not in have]
    drv = out/('pk_%s.pas' % n)
    drv.write_text('unit pk_%s;\ninterface\nuses\n  %s;\nimplementation\nend.\n' % (n, ',\n  '.join(con)))
    code, errs = run([P, '-n', '-Sgic', '-dPOSIX', '-dMOONCOMPILER_UNICODE_DEFAULT', '@%s/platform.cfg' % S, '-Cg', '-vq',
                      '-Se100000', '-FU%s' % out, '-FE%s' % out] + F + [str(drv)], out/(n + '.log'))
    failed += code != 0
    print('== %-14s units=%-3d %s' % (n, len(con), 'OK' if code == 0 else 'FAIL'))
    for l in errs[:30]: print('    ' + l)
print('packages failed:', failed)
