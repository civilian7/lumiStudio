"""pre-commit: a commit that changes the IDE's core packages needs them and the IDE built after the change.

The core packages are the IDE's code editor and the packages under it (source\\ide\\IdeCorePackages.inc). Their
sources are the units each .fpk contains and the ones the compiler put into the package without being told (a used
unit of no required package: read from the names bin's .fpl exports). When the commit changes one of them, the
package file or the list, bin\\<package>.fpl has to be newer than its own changes and bin\\lumiStudio.exe than all of them
 (build-tools.ps1, build-studio.ps1 -Packages).
The IDE's self-test (bin\\lumiStudio.exe out\\pkgrun\\screen.bmp) is not asked for: it takes minutes and most of it
has nothing to do with the change. Run it when the change is the IDE's own.

  git config core.hooksPath tools/githooks      (once per clone)
"""
import re
import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BIN = ROOT / 'bin'
CORE_LIST = ROOT / 'source' / 'ide' / 'IdeCorePackages.inc'
UNIT_TABLES = ('INIT$_$', 'FINALIZE$_$', 'THREADVARLIST$_$', 'RESSTRLIST$_$')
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

    # a package against its own sources (lumi lib leaves alone what did not change), the IDE against all of them
    newest = {}
    for name, package in changed:
        if (ROOT / name).exists():
            newest[package] = max(newest.get(package, 0), (ROOT / name).stat().st_mtime)
    needed = {BIN / f'{package}.fpl': time for package, time in newest.items() if package in packages}
    needed[BIN / 'lumiStudio.exe'] = max(newest.values(), default=0)
    problems = []
    for target, time in sorted(needed.items()):
        if not target.exists() or target.stat().st_mtime < time:
            problems.append(f'{target.relative_to(ROOT)} is older than the change: build-tools.ps1, then '
                            'build-studio.ps1 -Packages')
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
