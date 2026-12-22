"""pre-commit: a commit that changes the IDE's core packages needs the IDE's self-test, run after the change.

The core packages are the IDE's code editor and the packages under it (source\\ide\\IdeCorePackages.inc). Their
sources are the units each .fpk contains and the ones the compiler put into the package without being told (a used
unit of no required package: read from the names bin's .fpl exports). When the commit changes one of them, the
package file or the list, it needs, in this order after the newest of those changes:
  bin\\<package>.fpl and bin\\lumiStudio.exe built (build-tools.ps1, build-studio.ps1 -Packages),
  then the whole self-test run (bin\\lumiStudio.exe out\\pkgrun\\screen.bmp) to its end with nothing failing: the
  report's last line is 'done full: N checks, 0 failed, T s'. A run that broke off has no such line, and a run of
  some checks only (LUMI_SELFTEST_ONLY) names them instead of 'full'.
A commit that changes only the run-time library's packages (BUILD_ONLY: nothing of the screen is in them, their
own tests are the RTL's) needs them and the IDE built, not the self-test.

  git config core.hooksPath tools/githooks      (once per clone)
"""
import re
import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BIN = ROOT / 'bin'
RESULT = ROOT / 'out' / 'pkgrun' / 'screen.bmp.txt'
CORE_LIST = ROOT / 'source' / 'ide' / 'IdeCorePackages.inc'
UNIT_TABLES = ('INIT$_$', 'FINALIZE$_$', 'THREADVARLIST$_$', 'RESSTRLIST$_$')
BUILD_ONLY = {'rtlwin', 'rtl'}
REPORT_END = re.compile(r'^done (.+): (\d+) checks, (\d+) failed, \d+ s$')
UNIT_NAME = re.compile(r'^[A-Z_][A-Z0-9_]*(\.[A-Z_][A-Z0-9_]*)*$')


def core_packages():
    text = CORE_LIST.read_text(encoding='utf-8')
    return re.findall(r"'([a-z0-9]+)'", text[text.index('IdeCorePackages'):])


def contained_units(fpk):
    text = re.sub(r'\{[^}]*\}', '', fpk.read_text(encoding='utf-8-sig', errors='replace'))
    match = re.search(r'\bcontains\b(.*?);', text, re.I | re.S)
    return {entry.split()[0].upper() for entry in match.group(1).split(',') if entry.strip()} if match else set()


def exported_names(fpl):
    """the export directory's names of a PE32+ file"""
    data = fpl.read_bytes()
    pe = struct.unpack_from('<I', data, 0x3C)[0]
    sections = struct.unpack_from('<H', data, pe + 6)[0]
    optional = struct.unpack_from('<H', data, pe + 20)[0]
    export_rva = struct.unpack_from('<I', data, pe + 24 + 112)[0]
    table = pe + 24 + optional

    def offset(rva):
        for index in range(sections):
            size, address, _, raw = struct.unpack_from('<IIII', data, table + 40 * index + 8)
            if address <= rva < address + max(size, 1):
                return rva - address + raw
        return -1

    directory = offset(export_rva)
    if export_rva == 0 or directory < 0:
        return []
    count, names = struct.unpack_from('<I', data, directory + 24)[0], offset(struct.unpack_from('<I', data, directory + 32)[0])
    result = []
    for index in range(count):
        start = offset(struct.unpack_from('<I', data, names + 4 * index)[0])
        result.append(data[start:data.index(b'\0', start)].decode('latin-1'))
    return result


def package_units(fpl):
    """the units compiled into a package, from its exports (as LumiPe.PackageUnitNames)"""
    units = set()
    for name in exported_names(fpl):
        if '$MGS' in name:
            continue
        unit = next((name[len(table):] for table in UNIT_TABLES if name.startswith(table)), '')
        if not unit:
            if '_$$_' not in name:
                continue
            unit = name[:name.index('_$$_')]
            kind = re.match(r'^[A-Z0-9_]+_\$(.+)$', unit)
            if kind:
                unit = kind.group(1)
        if UNIT_NAME.match(unit):
            units.add(unit)
    return units


def self_test_problem(report):
    """what is wrong with a self-test report (IdeSelfTest.ReportEnd); '' for a whole run with nothing failing"""
    lines = [line for line in report.lstrip('\ufeff').splitlines() if line.strip()]
    failed = [line for line in lines if line.startswith('FAIL')]
    if failed:
        return 'the self-test failed: ' + '; '.join(failed[:3])
    if not lines:
        return 'the self-test report is empty'
    end = REPORT_END.match(lines[-1])
    if not end:
        return 'the self-test broke off, after: ' + lines[-1][:120]
    if end.group(1) != 'full':
        return f'the self-test ran only a part ({end.group(1)}): the whole of it is needed'
    if int(end.group(3)) or not int(end.group(2)):
        return 'the self-test failed: ' + lines[-1]
    return ''


def main():
    staged = subprocess.run(['git', 'diff', '--cached', '--name-only', '--diff-filter=ACMRD'], cwd=ROOT,
                            capture_output=True, text=True, check=True).stdout.split()
    if not staged:
        return 0

    sources = {}   # lower-case file name -> package
    packages = core_packages()
    fpks = {fpk.stem.lower(): fpk for fpk in (ROOT / 'source').rglob('*.fpk')}
    units = {}
    for package in packages:
        names = contained_units(fpks[package]) if package in fpks else set()
        if (BIN / f'{package}.fpl').exists():
            names |= package_units(BIN / f'{package}.fpl')
        for name in names:
            units.setdefault(name, package)
        if package in fpks:
            sources[fpks[package].relative_to(ROOT).as_posix().lower()] = package
    for path in (ROOT / 'source').rglob('*.pas'):
        package = units.get(path.stem.upper())
        if package:
            sources[path.relative_to(ROOT).as_posix().lower()] = package
    sources[CORE_LIST.relative_to(ROOT).as_posix().lower()] = '(the list)'

    changed = [(name, sources[name.lower()]) for name in staged if name.lower() in sources]
    if not changed:
        return 0

    newest = max(((ROOT / name).stat().st_mtime for name, _ in changed if (ROOT / name).exists()), default=0)
    problems = []
    built = [BIN / 'lumiStudio.exe'] + [BIN / f'{package}.fpl' for package in sorted({p for _, p in changed})
                                       if package in packages]
    for target in built:
        if not target.exists() or target.stat().st_mtime < newest:
            problems.append(f'{target.relative_to(ROOT)} is older than the change: build-tools.ps1, then '
                            'build-studio.ps1 -Packages')
    stamp = max((target.stat().st_mtime for target in built if target.exists()), default=0)
    if all(package in BUILD_ONLY for _, package in changed):
        pass
    elif not RESULT.exists() or RESULT.stat().st_mtime < max(newest, stamp):
        problems.append('no self-test since the build: bin\\lumiStudio.exe out\\pkgrun\\screen.bmp')
    else:
        problem = self_test_problem(RESULT.read_text(encoding='utf-8', errors='replace'))
        if problem:
            problems.append(problem)

    if not problems:
        return 0
    print('core packages changed (source\\ide\\IdeCorePackages.inc):', file=sys.stderr)
    for name, package in changed:
        print(f'  {name}  ({package})', file=sys.stderr)
    for problem in problems:
        print('  ' + problem, file=sys.stderr)
    return 1


if __name__ == '__main__':
    sys.exit(main())
