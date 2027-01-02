"""Programs for Linux built on Windows ("target": "linux64", lumi build --target=linux64): a console program, one on
packages of its own, a library, one with a database, a service (when lumiServer is in the library); what is refused, and that the same projects are still built for Windows.

python -I tests\\run_linuxtarget.py [--wsl=<distribution>]
Builds the platform's library for Linux first when it is not as the sources are (about a minute). With --wsl the programs
are run there too, and the debugger (tests\\debugger, a minute more); without it their files are looked at. A toolchain that does not build for Linux: said to be skipped.
Prints LINUX TARGET OK, exit code 0, when every check passes."""

from concurrent.futures import ThreadPoolExecutor
from contextlib import nullcontext
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'linuxtarget-work'
FLAGS = subprocess.CREATE_NO_WINDOW
WSL = next((a.split('=', 1)[1] for a in sys.argv[1:] if a.startswith('--wsl=')), '')
# a program on the platform's packages finds them here
ENVIRONMENT = {**os.environ, 'PATH': f"{ROOT / 'redist' / 'win64'};{os.environ['PATH']}"}
failures = []
# lumiServer added to the library for Linux (lumi lib add): services can be built
HAS_SERVER = (ROOT / 'bin' / 'linux64' / 'lumiserver').is_file()
# not in the repository: third_party\README.md says how they are made
HAS_DRIVERS = (ROOT / 'third_party' / 'linux64' / 'liblumisqlite.so').is_file()


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)
    return ok


def lumi(*arguments):
    run = subprocess.run([str(LUMI), *map(str, arguments), '--json'], capture_output=True, timeout=600, creationflags=FLAGS)
    lines = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
    try:
        return run.returncode, json.loads(lines[-1])
    except (IndexError, ValueError):
        return run.returncode, {'diagnostics': [{'code': '-', 'message': '\n'.join(lines)}]}


def said(answer):
    return [(d.get('code'), d.get('message')) for d in answer.get('diagnostics', [])]


def refused(answer, code, text):
    return any(c == code and text in m for c, m in said(answer))


def write(name, text):
    path = WORK / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode('utf-8'))


def project(folder, **keys):
    write(f'{folder}/{Path(keys["main"]).stem}.lumiproj', json.dumps(keys))


def is_elf(path):
    """An x86-64 file of Linux."""
    if not path.is_file():
        return False
    head = path.read_bytes()[:20]
    return head[:4] == b'\x7fELF' and head[18:20] == b'\x3e\x00'


def on_linux(name, path, wanted):
    if not WSL:
        return
    below = str(path)[2:].replace('\\', '/')
    run = subprocess.run(['wsl', '-d', WSL, '--', f'/mnt/{str(path)[0].lower()}{below}'], capture_output=True, timeout=60,
                         creationflags=FLAGS)
    out = run.stdout.decode('utf-8', errors='replace').split('\n')
    check(run.returncode == 0 and out[:len(wanted)] == wanted, name + ' runs on Linux', out + [run.stderr])


SYSTEM = "{$IFDEF LINUX}'linux'{$ELSE}'windows'{$ENDIF}"


def make():
    write('hello/Hello.fpr', "program Hello;\n\nuses\n  System.SysUtils, System.Classes, System.Json;\n\nbegin\n"
          "  var Doc := autofree TJsonObject.Create;\n  Doc.S['name'] := '리눅스';\n"
          f"  Writeln({SYSTEM}, ' ', Doc.S['name']);\nend.\n")
    project('hello', main='Hello.fpr', target='linux64', outputDir='bin')
    write('hello/bin/linux64/keep.txt', 'the user\'s own')

    # a package with a unit for each system, another loaded at run time, the target in a configuration
    for system in ('Windows', 'Linux'):
        write(f'core/Core{system}.pas', f'unit Core{system};\n\ninterface\n\nconst\n  TheName = \'{system.lower()}\';\n\n'
              'implementation\n\nend.\n')
    write('core/CoreUnit.pas', 'unit CoreUnit;\n\ninterface\n\nvar\n  Total: Integer;\n\nfunction SystemName: string;\n\n'
          'implementation\n\nuses\n  {$IFDEF MSWINDOWS}CoreWindows{$ELSE}CoreLinux{$ENDIF};\n\n'
          'function SystemName: string;\nbegin\n  Result := TheName;\nend;\n\nend.\n')
    write('core/core.fpk', 'package core;\n\n{$RUNONLY}\n\nrequires\n  rtlwin,\n  rtl;\n\ncontains\n'
          '  {$IFDEF MSWINDOWS}CoreWindows,{$ENDIF}\n  {$IFDEF LINUX}CoreLinux,{$ENDIF}\n  CoreUnit;\n\nend.\n')
    project('core', main='core.fpk')
    write('extra/ExtraUnit.pas', 'unit ExtraUnit;\n\ninterface\n\nimplementation\n\nuses\n  CoreUnit;\n\ninitialization\n'
          '  Total := Total + 40;\n\nend.\n')
    write('extra/extra.fpk', 'package extra;\n\n{$RUNONLY}\n\nrequires\n  rtlwin,\n  rtl,\n  core;\n\ncontains\n  ExtraUnit;\n\n'
          'end.\n')
    project('extra', main='extra.fpk')
    write('shop/Shop.fpr', 'program Shop;\n\nuses\n  System.SysUtils, CoreUnit;\n\nbegin\n  Total := 2;\n'
          "  LoadPackage(ExtractFilePath(ParamStr(0)) + {$IFDEF LINUX}'libextra.so'{$ELSE}'extra.fpl'{$ENDIF});\n"
          "  Writeln(SystemName, ' ', Total);\nend.\n")
    project('shop', main='Shop.fpr', runtimePackages=True, packages=['../core'], loadedPackages=['../extra'],
            configurations={'Linux': {'target': 'linux64'}, 'Debug': {}})

    write('adder/Adder.fpr', 'library Adder;\n\nfunction Add(A, B: Integer): Integer; cdecl;\nbegin\n  Result := A + B;\n'
          'end;\n\nexports\n  Add;\n\nbegin\nend.\n')
    project('adder', main='Adder.fpr')

    # SQLite's driver is opened when the database is, not linked with
    write('store/Store.fpr', "program Store;\n\nuses\n  System.SysUtils, Data.DB, Data.Sql.Components, Data.Sql.Connection.Common;\n\n"
          'begin\n  var Database := autofree TDatabase.Create(nil);\n  Database.Driver := dbSQLite;\n'
          "  Database.DatabaseName := ':memory:';\n  var Query := autofree TQuery.Create(nil);\n  Query.Database := Database;\n"
          "  Query.SQL.Text := 'select 40 + 2 as answer';\n  Query.Open;\n  Writeln(Query.Fields[0].AsInteger);\nend.\n")
    project('store', main='Store.fpr', runtimePackages=True)
    write('orders/OrdersUnit.pas', 'unit OrdersUnit;\n\ninterface\n\nimplementation\n\nend.\n')
    write('orders/orders.fpk', 'package orders;\n\n{$RUNONLY}\n\nrequires\n  rtlwin,\n  rtl' +
          (',\n  server' if HAS_SERVER else '') + ';\n\ncontains\n  OrdersUnit;\n\nend.\n')
    write('orders/config/server.json', '{}')
    project('orders', main='orders.fpk', runtimePackages=True, server='config/server.json')

    # what the packages of reports, workbooks and AI services take of the system: ciphers, fonts, a program's place
    write('papers/Papers.fpr', "program Papers;\n\nuses\n  System.SysUtils, Data.Excel.Xlsx.Widths, Data.Sheet.Book, "
          "Reporting.Signature, Reporting.PdfCrypt, AI.ClaudeCode;\n\nbegin\n"
          "  Writeln('calibri ', XlsxDigitWidth(TXlsxFont.Create('Calibri', 11)));\n"
          "  var Key := autofree TReportSigningKey.Create;\n"
          "  var Kept := autofree TReportSigningKey.CreateFromPem(Key.ToPem('secret'), 'secret');\n"
          "  Writeln('signed ', Ord(Key.PublicKey.Verify([1, 2], Kept.Sign([1, 2]))), Ord(Key.PublicKey.Verify([1, 3], Kept.Sign([1, 2]))));\n"
          "  var Cipher := autofree TPdfCipher.Create(TReportPdfProtection.WithPassword('x'));\n"
          "  Writeln('sealed ', Length(Cipher.Encrypt([1, 2, 3])));\n"
          "  var Provider := TClaudeCodeProvider.Create;\n  Provider.Free;\n"
          "  var Book := autofree TSheetBook.Create;\n  Writeln('sheets ', Book.SheetCount);\nend.\n")
    project('papers', main='Papers.fpr', runtimePackages=True)

    # what cannot be built
    write('screen/Screen.fpr', 'program Screen;\n\nuses\n  Vcl.Forms;\n\nbegin\n  Application.Initialize;\nend.\n')
    project('screen', main='Screen.fpr')
    write('box/BoxUnit.pas', "unit BoxUnit;\n\ninterface\n\nprocedure Box;\n\nimplementation\n\nuses\n  Winapi.Windows;\n\n"
          "procedure Box;\nbegin\n  MessageBoxW(0, 'a', 'b', 0);\nend;\n\nend.\n")
    write('box/BoxApp.fpr', 'program BoxApp;\n\nuses\n  BoxUnit;\n\nbegin\n  Box;\nend.\n')
    project('box', main='BoxApp.fpr')
    write('nowhere/NowhereApp.fpr', "program NowhereApp;\n\nprocedure Nowhere; cdecl; external name 'nowhere_at_all';\n\n"
          'begin\n  Nowhere;\nend.\n')
    project('nowhere', main='NowhereApp.fpr')
    write('typo/Typo.fpr', "program Typo;\n\nbegin\n  Writeln(Missing);\nend.\n")
    project('typo', main='Typo.fpr', target='linux64')


def finish():
    print('LINUX TARGET ' + ('OK' if not failures else 'FAILED: ' + ', '.join(failures)))
    sys.exit(1 if failures else 0)


shutil.rmtree(WORK, ignore_errors=True)
code, library = lumi('lib', '--target=linux64')
if refused(library, 'LUMI0101', 'does not build for Linux'):
    print('skipped: ' + said(library)[0][1])
    finish()
if not check(code == 0, 'the library for Linux', said(library)):
    finish()
make()

LINUX = '--target=linux64'
builds = {
    'hello': ['build', WORK / 'hello'],
    'shop': ['build', WORK / 'shop', '--config=Linux'],
    'adder': ['build', WORK / 'adder', LINUX],
    'store': ['build', WORK / 'store', LINUX],
    'papers': ['build', WORK / 'papers', LINUX],
    'orders': ['package', WORK / 'orders', LINUX],
    'screen': ['build', WORK / 'screen', LINUX],
    'box': ['build', WORK / 'box', LINUX],
    'nowhere': ['build', WORK / 'nowhere', LINUX],
    'typo': ['check', WORK / 'typo'],
}
with ThreadPoolExecutor(4) as pool:
    answers = dict(zip(builds, pool.map(lambda arguments: lumi(*arguments), builds.values())))

hello = WORK / 'hello' / 'bin' / 'linux64' / 'Hello'
code, answer = answers['hello']
check(code == 0 and is_elf(hello) and Path(answer['output']) == hello, 'a console program', said(answer))
on_linux('a console program', hello, ['linux 리눅스'])

shop = WORK / 'shop' / 'out' / 'linux' / 'linux64'
code, answer = answers['shop']
check(code == 0 and all(is_elf(shop / name) for name in ('Shop', 'libcore.so', 'libextra.so')),
      'a program on its own packages, the target a configuration\'s', said(answer))
check(any(file.name.startswith('librtllinux') for file in shop.glob('*.so')) and not list(shop.glob('*.fpl')),
      'the platform\'s packages beside it', [file.name for file in shop.iterdir()] if shop.is_dir() else '')
on_linux('a program on its own packages', shop / 'Shop', ['linux 42'])

code, answer = answers['adder']
check(code == 0 and is_elf(WORK / 'adder' / 'out' / 'debug' / 'linux64' / 'libAdder.so'), 'a library', said(answer))

store = WORK / 'store' / 'out' / 'debug' / 'linux64'
code, answer = answers['store']
check(code == 0 and is_elf(store / 'Store'), 'a program with a database', said(answer))
if HAS_DRIVERS:
    check(is_elf(store / 'liblumisqlite.so'), 'the database driver beside it')
    check(not (shop / 'liblumisqlite.so').exists(), 'and not beside a program without a database')
    on_linux('a program with a database', store / 'Store', ['42'])
else:
    print('skipped: the database drivers (third_party\\linux64 is empty)')

papers = WORK / 'papers' / 'out' / 'debug' / 'linux64'
code, answer = answers['papers']
check(code == 0 and all(is_elf(papers / name) for name in ('Papers', 'libreport.so', 'libsheet.so', 'libdataexport.so', 'libai.so')),
      'a program with reports, workbooks and an AI service', said(answer))
on_linux('a program with reports, workbooks and an AI service', papers / 'Papers', ['calibri 7', 'signed 10', 'sealed 32', 'sheets 1'])

code, answer = answers['orders']
if HAS_SERVER:
    with tarfile.open(answer['package']['installer']) if code == 0 else nullcontext([]) as archive:
        modes = {member.name: member.mode for member in archive}
    below = 'releases/1.0.0/'
    check(code == 0 and modes.get(below + 'lumiserver') == 0o755 and modes.get(below + 'services/liborders.so') == 0o644
          and all(name in modes for name in ('current.txt', 'config/server.json', below + 'libserver.so', below + 'manifest.json')),
          'a service, as an archive to unpack on Linux', [said(answer), modes])
    # what a package requires is loaded before it, linked with or not
    check(all(below + f'lib{name}.so' in modes for name in ('nethttp', 'serverconsole')), 'the packages its server loads', modes)
else:
    check(code != 0 and refused(answer, 'LUMI0084', 'lumi lib add'), 'a service without its server says what to do', said(answer))

for name, wanted, text, what in [
        ('screen', 'LUMI0102', 'an application with a screen', 'an application with a screen is refused'),
        ('box', 'LUMI0102', 'BoxUnit uses Winapi.Windows', 'the Windows API is refused, its unit named'),
        ('nowhere', 'LUMI0002', 'nowhere_at_all', 'what the linker did not find is told')]:
    code, answer = answers[name]
    check(code != 0 and refused(answer, wanted, text), what, said(answer))
code, answer = answers['typo']
typos = [d for d in answer.get('diagnostics', []) if 'Missing' in d.get('message', '')]
check(code != 0 and typos and typos[0].get('line') == 4 and typos[0].get('file', '').endswith('Typo.fpr'),
      'a compiler error has its place', answer.get('diagnostics'))

for command, more in [('tests', []), ('run', ['--shot'])]:
    code, answer = lumi(command, WORK / 'hello', *more)
    check(code != 0 and refused(answer, 'LUMI0102', 'for Linux'), ' '.join(['lumi', command, *more, 'is refused']), said(answer))
if WSL:
    # a folder with a space and Hangul: the linker's and WSL's file names
    write('인자 하나/Echo.fpr', "program Echo;\n\nuses\n  System.SysUtils;\n\nbegin\n  for var I := 1 to ParamCount do\n"
          "    WriteLn(ParamStr(I));\n  WriteLn(ExtractFileName(ExtractFileDir(ParamStr(0))));\n  Halt(ParamCount);\nend.\n")
    project('인자 하나', main='Echo.fpr', target='linux64')
    words = ['a b', 'c"d', '*', '$HOME', 'x\\', '한글']
    run = subprocess.run([str(LUMI), 'run', str(WORK / '인자 하나'), '--', *words], capture_output=True, timeout=120,
                         env={**os.environ, 'LUMI_WSL': WSL}, creationflags=FLAGS)
    out = run.stdout.decode('utf-8', 'replace').replace('\r', '')
    check(run.returncode == 6 and '\n'.join([*words, 'linux64', '  the program ended with 6']) in out, 'lumi run runs it in WSL', out)
wrong = subprocess.run([str(LUMI), 'build', str(WORK / 'hello'), '--target=mac'], capture_output=True, creationflags=FLAGS)
check(wrong.returncode == 2 and b'win64 or linux64' in wrong.stdout, 'a target there is none of', wrong.stdout)

# the same projects for Windows, beside what was built for Linux
with ThreadPoolExecutor(2) as pool:
    windows = list(pool.map(lambda arguments: lumi(*arguments), [
        ['build', WORK / 'hello', '--target=win64'], ['build', WORK / 'shop', '--config=Debug']]))
for name, (code, answer), wanted in zip(['hello', 'shop'], windows, ['windows', 'windows 42']):
    program = answer.get('output', '')
    out = subprocess.run([program], capture_output=True, timeout=60, env=ENVIRONMENT,
                         creationflags=FLAGS).stdout.decode('utf-8', 'replace') \
        if code == 0 else ''
    check(out.startswith(wanted), f'{name} for Windows', [said(answer), out])
check(is_elf(hello) and is_elf(shop / 'Shop'), 'the Linux programs stay')

code, answer = lumi('clean', WORK / 'hello')
check(code == 0 and not hello.exists() and (hello.parent / 'keep.txt').is_file(), 'lumi clean takes the program alone', answer)

if WSL:
    # two builds in one folder would wait for each other
    for folder in ('debugger', 'debugger/threads'):
        code, answer = lumi('build', ROOT / 'tests' / folder, '--target=linux64')
        check(code == 0, f'tests/{folder} for Linux', said(answer))

    def debug(name):
        run = subprocess.run([sys.executable, str(ROOT / 'tests' / 'debugger' / f'{name}.py'), f'--wsl={WSL}'], capture_output=True,
                             timeout=300, creationflags=FLAGS, env={**os.environ, 'PYTHONIOENCODING': 'utf-8'})
        return name, run.returncode, (run.stdout + run.stderr).decode('utf-8', 'replace')

    with ThreadPoolExecutor(3) as pool:
        for name, code, out in pool.map(debug, ['session', 'attach', 'threads']):
            check(code == 0, f'the debugger on Linux: {name}.py',
                  [line for line in out.splitlines() if not line.startswith('ok')][:10])
finish()
