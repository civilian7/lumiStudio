"""An application in packages of its own (.lumiproj "packages", "loadedPackages"): tests\\apppackages, copied and built -
first, again with nothing changed, after a change in one package - and run; and what the build says of a wrong list, a
unit in two packages and a requires that is missing.

python -I tests\\run_apppackages.py
Prints APP PACKAGES OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
SOURCE = ROOT / 'tests' / 'apppackages'
WORK = ROOT / 'out' / 'tests' / 'apppackages-work'
PACKAGES = ['CorePkg', 'SalesPkg', 'ReportsPkg']
FLAGS = subprocess.CREATE_NO_WINDOW
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({str(detail)[:1500]})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(command, project, *arguments):
    run = subprocess.run([str(LUMI), command, str(project), '--json', *arguments], capture_output=True, timeout=600,
                         creationflags=FLAGS)
    lines = run.stdout.decode('utf-8', errors='replace').strip().splitlines()
    try:
        return run.returncode, json.loads(lines[-1])
    except (IndexError, ValueError):
        return run.returncode, {'ok': False, 'diagnostics': [{'code': '-', 'message': '\n'.join(lines)}]}


def fresh(name):
    """a copy of the application, to change"""
    folder = WORK / name
    shutil.copytree(SOURCE, folder)
    return folder


def edit(file, old, new):
    text = file.read_bytes().decode('utf-8')
    assert old in text, (file, old)
    file.write_bytes(text.replace(old, new).encode('utf-8'))


def built(answer):
    """the packages this build made, not up to date"""
    return [item['name'] for item in answer.get('packages', []) if not item['upToDate']]


def said(answer, severity='error'):
    return [(d.get('code'), d.get('message'), Path(d.get('file', '')).name) for d in answer.get('diagnostics', [])
            if d.get('severity', 'error') == severity]


def files_under(folder):
    return {str(path.relative_to(folder)) for path in folder.rglob('*') if path.is_file()}


if WORK.exists():
    shutil.rmtree(WORK)
WORK.mkdir(parents=True)

# ---- first build
app = fresh('build')
sources = files_under(app)
library = {path: path.stat().st_mtime_ns for folder in ('bin', 'lib') for path in (ROOT / folder).rglob('*') if path.is_file()}
code, answer = lumi('build', app / 'app')
check(code == 0 and answer['ok'], 'the first build', said(answer))
check([item['name'] for item in answer.get('packages', [])] == ['CorePkg', 'SalesPkg', 'ReportsPkg'],
      'each package after the ones it requires', answer.get('packages'))
check(built(answer) == PACKAGES, 'the first build makes every package', built(answer))
check([item['linked'] for item in answer.get('packages', [])] == [True, True, False],
      'linked: the named one and what it requires', answer.get('packages'))
check(not said(answer) and not said(answer, 'warning'), 'nothing to say', said(answer) + said(answer, 'warning'))
out = app / 'app' / 'out' / 'debug'
check({path.name for path in out.glob('*.fpl')} == {name + '.fpl' for name in PACKAGES},
      'only its own .fpl are beside the program', [path.name for path in out.glob('*.fpl')])
check(all(path.startswith('app\\out\\') for path in files_under(app) - sources), 'all output is in the output folder',
      sorted(path for path in files_under(app) - sources if not path.startswith('app\\out\\')))
now = {path: path.stat().st_mtime_ns for folder in ('bin', 'lib') for path in (ROOT / folder).rglob('*') if path.is_file()}
check(now == library, 'the platform\'s library is not touched', [str(path) for path in now if now[path] != library.get(path)][:5])

# ---- it runs: linked and loaded packages, their forms and resources
report = app / 'report.txt'


def run_program(name):
    report.unlink(missing_ok=True)
    environment = {**os.environ, 'PATH': f"{ROOT / 'bin'};{ROOT / 'third_party' / 'win64'};{os.environ['PATH']}"}
    run = subprocess.run([str(out / 'ShopApp.exe'), str(report)], timeout=60, env=environment, creationflags=FLAGS)
    lines = report.read_text('utf-8-sig').splitlines() if report.exists() else ['no report']
    print('\n'.join('         ' + line for line in lines))
    check(run.returncode == 0 and all(line.startswith('ok ') for line in lines), name, f'exit code {run.returncode}')


run_program('the program runs on its packages')

# ---- nothing changed
stamps = {path: path.stat().st_mtime_ns for path in out.rglob('*') if path.suffix in ('.exe', '.fpl', '.fcp', '.ppu')}
start = time.perf_counter()
code, answer = lumi('build', app / 'app')
print(f'         {time.perf_counter() - start:.2f} s')
check(code == 0 and built(answer) == [] and len(answer.get('packages', [])) == 3, 'nothing changed: no package is built', built(answer))
check(all(path.stat().st_mtime_ns == stamp for path, stamp in stamps.items()), 'nothing changed: no file is written')

# ---- one package changed: it and the ones on it
edit(app / 'sales' / 'SalesForm.form', '"Sales"', '"Sales "')
code, answer = lumi('build', app / 'app')
check(code == 0 and built(answer) == ['SalesPkg'], 'a form of a package on nobody: that package only', (built(answer), said(answer)))
edit(app / 'sales' / 'SalesForm.form', '"Sales "', '"Sales"')

edit(app / 'core' / 'rates.txt', 'standard=10', 'standard=11')
code, answer = lumi('build', app / 'app')
check(code == 0 and 'CorePkg' in built(answer), 'a resource file of a package changed', (built(answer), said(answer)))
edit(app / 'core' / 'rates.txt', 'standard=11', 'standard=10')

edit(app / 'core' / 'Shop.Core.pas', 'ShopVisits: Integer;', 'ShopSales: Integer;\n  ShopVisits: Integer;')
code, answer = lumi('build', app / 'app')
check(code == 0 and built(answer) == PACKAGES, 'the interface of the common package changed: the ones on it too',
      (built(answer), said(answer)))
run_program('the program runs after it')
code, answer = lumi('build', app / 'reports')
check(code == 0 and [item['name'] for item in answer.get('packages', [])] == ['CorePkg'], 'a package builds by itself, with what it names',
      (answer.get('packages'), said(answer)))
code, answer = lumi('build', app / 'app')
check(code == 0 and built(answer) == [], 'that does not touch the application\'s', built(answer))

# ---- a program may have its linked packages' folders in "paths" too (the IDE looks for units there): the package's are used
edit(app / 'app' / 'ShopApp.lumiproj', '"runtimePackages": true,', '"runtimePackages": true,\n\t"paths": [".", "../core", "../sales"],')
code, answer = lumi('build', app / 'app')
check(code == 0 and built(answer) == [], 'folders of linked packages in "paths"', said(answer))
run_program('the units are still the packages\'')
# the folder of a loaded package too: its form is that package's to register, not the program's to use (LUMI0021)
edit(app / 'app' / 'ShopApp.lumiproj', '"../core", "../sales"]', '"../core", "../sales", "../reports"]')
code, answer = lumi('build', app / 'app')
check(code == 0 and built(answer) == [], 'the folder of a loaded package in "paths"', said(answer))
run_program('a loaded package registers its form')

# ---- a distribution holds the packages
code, answer = lumi('package', app / 'app', '--dist')
dist = {path.name for path in out.parent.rglob('dist*/**/*.fpl')} | {path.name for path in out.parent.rglob('*dist*/*.fpl')}
check(code == 0 and {name + '.fpl' for name in PACKAGES} <= dist, 'lumi package --dist takes them', (code, sorted(dist), said(answer)))
pictures = list(out.parent.rglob('*dist*/**/logo.png'))
check(len(pictures) == 1 and (pictures[0].parent / 'ReportsPkg.fpl').exists(),
      'a picture of a package\'s form is beside the package', pictures)

# ---- a distribution holds what its packages require, whether they import from it or not: a package of which only the
# initialization is used is not in the imports, and what loads a package by its stamp (lumiserver) looks for all of them
def stamp(package):
    """what the package requires and the interface of each (LumiAbi), and its own as 'abi'"""
    content = package.read_bytes()
    end = content.rfind(b'LUMIABI1') - 4
    text = content[end - int.from_bytes(content[end:end + 4], 'little'):end].decode('utf-8')
    return dict(line.split('=', 1) for line in text.splitlines() if '=' in line)


def incomplete(folder):
    """what the packages of a folder require and is not in it, or is another build"""
    stamps = {path.stem.lower(): stamp(path) for path in folder.rglob('*.fpl')}
    return [f'{name} requires {required}' for name, lines in stamps.items() for required, interface in lines.items()
            if required != 'abi' and stamps.get(required.lower(), {}).get('abi') != interface]


def dist_of(folder):
    return folder / 'app' / 'out' / 'dist'


check(incomplete(dist_of(app)) == [], 'nothing its packages require is left out', incomplete(dist_of(app)))
required = fresh('required')
edit(required / 'reports' / 'ReportsPkg.fpk', '  CorePkg;', '  CorePkg,\n  reportbarcode;')
code, answer = lumi('package', required / 'app', '--dist')
before = {path.name for path in dist_of(app).rglob('*') if path.is_file()}
added = {path.name for path in dist_of(required).rglob('*') if path.is_file()} - before
print('         ' + ', '.join(sorted(added)))
check(code == 0 and {'reportbarcode.fpl', 'barcode.fpl', 'report.fpl'} <= added,
      'a package that is required and not imported, and what it requires', (code, sorted(added), said(answer)))
check('lumibarcode.dll' in added, 'the native library of a package that is only required', sorted(added))
check(incomplete(dist_of(required)) == [], 'all that is required is there', incomplete(dist_of(required)))
check(not [name for name in added | before if name.lower().startswith(('dcl', 'designide'))], 'no design package', sorted(added | before))

# copied away, with nothing of the platform on the path
away = WORK / 'away'
shutil.copytree(dist_of(required), away)
report.unlink(missing_ok=True)
windows = os.environ['SystemRoot']
run = subprocess.run([str(away / 'ShopApp.exe'), str(report)], timeout=60, cwd=away, creationflags=FLAGS,
                     env={**os.environ, 'PATH': f'{windows}\\System32;{windows}'})
lines = report.read_text('utf-8-sig').splitlines() if report.exists() else ['no report']
check(run.returncode == 0 and all(line.startswith('ok ') for line in lines), 'the distribution runs by itself', (run.returncode, lines))

# what is not found stops it: a package named in "loads", and one that a package given beside the program requires
edit(required / 'app' / 'ShopApp.lumiproj', '"runtimePackages": true,', '"runtimePackages": true,\n\t"package": { "loads": ["NoSuchPkg.fpl"] },')
code, answer = lumi('package', required / 'app', '--dist')
check(code != 0 and any(number == 'LUMI0040' and 'NoSuchPkg.fpl is not found' in message for number, message, file in said(answer)),
      'a package named in "loads" that is not there', said(answer))
edit(required / 'app' / 'ShopApp.lumiproj', '\n\t"package": { "loads": ["NoSuchPkg.fpl"] },', '')
vendor = required / 'app' / 'out' / 'debug' / 'Vendor.fpl'
content = (required / 'app' / 'out' / 'debug' / 'CorePkg.fpl').read_bytes()
text = b'abi=0\r\nrtl=0\r\nMissingPkg=0\r\n'
vendor.write_bytes(content[:content.rfind(b'abi=')] + text + len(text).to_bytes(4, 'little') + b'LUMIABI1')
code, answer = lumi('package', required / 'app', '--dist')
check(code != 0 and any(number == 'LUMI0040' and 'MissingPkg.fpl is not found (needed by Vendor.fpl)' in message
                        for number, message, file in said(answer)), 'a required package that is not there', said(answer))
# ... unless the project adds it itself ("files")
(required / 'app' / 'MissingPkg.fpl').write_bytes(content)
edit(required / 'app' / 'ShopApp.lumiproj', '"runtimePackages": true,', '"runtimePackages": true,\n\t"package": { "files": ["MissingPkg.fpl"] },')
code, answer = lumi('package', required / 'app', '--dist')
check(code == 0 and (dist_of(required) / 'MissingPkg.fpl').exists(), 'the project adds it ("files")', said(answer))

# ---- a package no longer named
edit(app / 'app' / 'ShopApp.lumiproj', '"loadedPackages": ["../reports"]', '"loadedPackages": []')
code, answer = lumi('build', app / 'app')
check(code == 0 and not (out / 'ReportsPkg.fpl').exists() and (out / 'SalesPkg.fpl').exists(),
      'a package no longer named is taken away', said(answer))

# ---- the application's list alone, in any order: the packages' own project files name nothing
flat = fresh('flat')
edit(flat / 'sales' / 'SalesPkg.lumiproj', '["../core"]', '[]')
edit(flat / 'reports' / 'ReportsPkg.lumiproj', '["../core"]', '[]')
edit(flat / 'app' / 'ShopApp.lumiproj', '["../sales"]', '["../sales", "../core"]')
code, answer = lumi('build', flat / 'app')
check(code == 0 and set(built(answer)) == set(PACKAGES), 'the application\'s list alone is enough, in any order', said(answer))


# ---- what the build says
def wrong(name, code, words, change, command='build', project='app'):
    folder = fresh(name)
    change(folder)
    exit_code, answer = lumi(command, folder / project)
    errors = said(answer)
    found = [message for number, message, file in errors if number == code]
    check(exit_code != 0 and any(all(word in message for word in words) for message in found), f'{code}: {name}', errors)
    print('         ' + '\n         '.join(found))


def two_packages(folder):
    edit(folder / 'reports' / 'ReportsPkg.fpk', '  ReportForm;', "  ReportForm,\n  SalesForm in '..\\sales\\SalesForm.pas';")


def in_program_and_loaded(folder):
    edit(folder / 'app' / 'ShopApp.lumiproj', '"runtimePackages": true,', '"runtimePackages": true,\n\t"paths": ["../reports"],')
    edit(folder / 'app' / 'ShopApp.fpr', '  MainForm;', '  MainForm,\n  ReportForm;')


def program_uses_loaded(folder):
    edit(folder / 'app' / 'ShopApp.fpr', '  MainForm;', '  MainForm,\n  ReportForm;')


def other_file(folder):
    shutil.copy(folder / 'core' / 'Shop.Core.pas', folder / 'app' / 'Shop.Core.pas')


def no_requires(folder):
    edit(folder / 'sales' / 'SalesPkg.fpk', ',\n  CorePkg;' if b'\r\n' not in (folder / 'sales' / 'SalesPkg.fpk').read_bytes()
         else ',\r\n  CorePkg;', ';')


def no_requires_but_path(folder):
    no_requires(folder)
    edit(folder / 'sales' / 'SalesPkg.lumiproj', '"main"', '"paths": ["../core"],\n\t"main"')


def no_platform_requires(folder):
    file = folder / 'sales' / 'SalesPkg.fpk'
    text = file.read_text('utf-8').replace('  vclctrls,\n', '')
    file.write_text(text, 'utf-8')


def not_contained(folder):
    (folder / 'core' / 'Shop.Hidden.pas').write_text(
        'unit Shop.Hidden;\n\ninterface\n\nconst\n  HiddenRate = 3;\n\nimplementation\n\nend.\n', 'utf-8')
    edit(folder / 'core' / 'Shop.Core.pas', '  Winapi.Windows,', '  Winapi.Windows,\n  Shop.Hidden,')


def circle(folder):
    edit(folder / 'core' / 'CorePkg.fpk', '  rtl;', '  rtl,\n  SalesPkg;')


def unknown_package(folder):
    edit(folder / 'core' / 'CorePkg.fpk', '  rtl;', '  rtl,\n  NoSuchPkg;')


def no_folder(folder):
    edit(folder / 'app' / 'ShopApp.lumiproj', '../reports', '../nothing')


def not_a_package(folder):
    edit(folder / 'app' / 'ShopApp.lumiproj', '"../reports"', '"../reports", "."')


def static_program(folder):
    edit(folder / 'app' / 'ShopApp.lumiproj', '"runtimePackages": true', '"runtimePackages": false')


def platform_unit(folder):
    (folder / 'core' / 'System.JSON.pas').write_text('unit System.JSON;\n\ninterface\n\nimplementation\n\nend.\n', 'utf-8')
    edit(folder / 'core' / 'CorePkg.fpk', '  Shop.Core;', '  Shop.Core,\n  System.JSON;')


def platform_name(folder):
    (folder / 'core' / 'CorePkg.fpk').rename(folder / 'core' / 'vcl.fpk')
    edit(folder / 'core' / 'vcl.fpk', 'package CorePkg;', 'package vcl;')
    edit(folder / 'core' / 'CorePkg.lumiproj', 'CorePkg.fpk', 'vcl.fpk')


wrong('a unit in two packages', 'LUMI0021', ['SalesForm', 'SalesPkg', 'ReportsPkg'], two_packages)
wrong('a unit in the program and in a loaded package', 'LUMI0021', ['ReportForm', 'ReportsPkg'], in_program_and_loaded)
wrong('a unit in a package and, another file, in the program', 'LUMI0021', ['Shop.Core', 'CorePkg'], other_file)
wrong('a unit the platform has', 'LUMI0021', ['System.JSON', 'rtl', 'CorePkg'], platform_unit)
wrong('the program uses a unit of a package it loads', 'LUMI0087', ['ReportForm', 'ReportsPkg', '"packages"'], program_uses_loaded)
wrong('a requires left out', 'LUMI0087', ['Shop.Core', 'CorePkg', 'SalesPkg.fpk'], no_requires)
wrong('a requires left out, its folder in paths', 'LUMI0087', ['Shop.Core', 'CorePkg', 'SalesPkg.fpk'], no_requires_but_path)
wrong('a requires of the platform left out', 'LUMI0087', ['vclctrls', 'SalesPkg.fpk'], no_platform_requires)
wrong('a unit no package contains', 'LUMI0087', ['Shop.Hidden', 'CorePkg.fpk'], not_contained)
wrong('packages that require each other', 'LUMI0088', ['CorePkg requires SalesPkg', 'SalesPkg requires CorePkg'], circle)
wrong('a required package that is not there', 'LUMI0088', ['CorePkg', 'NoSuchPkg'], unknown_package)
wrong('a package alone that does not name what it requires', 'LUMI0088', ['CorePkg', '"packages"'],
      lambda folder: edit(folder / 'sales' / 'SalesPkg.lumiproj', '["../core"]', '[]'), project='sales')
wrong('a folder without a project', 'LUMI0088', ['nothing'], no_folder)
wrong('a folder with a program', 'LUMI0088', ['main'], not_a_package)
wrong('a program with the platform linked in', 'LUMI0088', ['runtimePackages'], static_program)
wrong('a package named as one of the platform', 'LUMI0088', ['vcl'], platform_name)

print('APP PACKAGES OK' if not failures else f'APP PACKAGES: {len(failures)} FAILED: ' + ', '.join(failures))
sys.exit(1 if failures else 0)
