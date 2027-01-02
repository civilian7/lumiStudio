"""The tests a change can have an effect on. Run: python -I tests/affected.py [--list] [--all] [--jobs=n] [--only=a,b]

Every project of run_tests.py is built, a matter of seconds each, and its program compared with the one that passed last
time. A program is linked with the code it uses and nothing else, so one that came out the same does the same: it is not
run again. What is compared is the code and the data, without the time of the build and the debug information (a line
that moved is no change), and what the program reads: its folder's files and the libraries it names. A library that was
built again in part can have its code in another order: that counts as changed, a test too many rather than one too few.

The scripts of run_tests.py try the tools. They run when a tool, the compiler, a file of theirs or, for those that run
what they build, the library changed.

  --list     says what would run, and why, and runs nothing
  --all      runs everything, with what passed last time too
  --jobs=n   how many at once (4)
  --only=a,b these only

Tests run side by side, the longest first. One that fails is run again alone: one that passes then is told as UNSTEADY,
and still fails the run. Before a release run_tests.py runs everything one by one.

Exit code 0 when all that ran passed."""

from concurrent.futures import ThreadPoolExecutor, as_completed
import ast
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import threading
import time

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
BIN = ROOT / 'bin'
TESTS = ROOT / 'tests'
OUT = ROOT / 'out' / 'tests'
STATE = OUT / 'affected.json'
LUMI = BIN / 'lumi.exe'
FLAGS = 0x08000000 if os.name == 'nt' else 0
os.environ['PATH'] = os.pathsep.join([str(BIN), str(ROOT / 'third_party' / 'win64'), os.environ.get('PATH', '')])
os.environ.setdefault('LUMI_LOCAL_ONLY', '1')
os.environ.setdefault('LUMI_UNATTENDED', '1')
# a worktree has no Inno Setup of its own: the main checkout's
if not (ROOT / 'tools' / 'innosetup').exists() and 'LUMI_ISCC' not in os.environ:
    shared = subprocess.run(['git', 'rev-parse', '--path-format=absolute', '--git-common-dir'], cwd=ROOT, capture_output=True, text=True)
    compiler = Path(shared.stdout.strip()).parent / 'tools' / 'innosetup' / 'ISCC.exe'
    if compiler.exists():
        os.environ['LUMI_ISCC'] = str(compiler)

# the time and the commit a program was built at: <hash>|<branch>|<date>T<time>Z in its resources, as UTF-16
BUILT = re.compile(rb'(?:[^\0|]\0){0,64}\|\0(?:[^\0|]\0){0,128}\|\0(?:\d\0){4}-\0(?:\d\0){2}-\0(?:\d\0){2}T\0(?:[\d:.]\0){8,16}Z\0')
# the class and the interface the compiler makes for an anonymous method are named after the line the method is at
LINE_IN_NAME = re.compile(rb'(\$(?:CapturerClass|funcrefintf))[\d_]+')
# a test that reads its own lines, and so the debug information
READS_LINES = {'rtl/callstack', 'testing/insight', 'testing/attributes', 'experts/taskboard'}
# tests that measure time, or wait for the designer's answer: one by one, after the others
ALONE = {'run_manual.py', 'vcl/dialogtimeout'}
# scripts that run what they build: the library is in it
USES_LIBRARY = re.compile(r'^(rtl/|net/|run_(manual|templates|unittests|testset|apppackages|hinstance|library|packagefiles|'
                          r'deployment|formbases|formpaths|formcheck|namedunits|goneunits|launcherunits|linuxtarget|compress)\.py)')


def option(name, default=''):
    for argument in sys.argv[1:]:
        if argument == '--' + name:
            return '1'
        if argument.startswith(f'--{name}='):
            return argument.split('=', 1)[1]
    return default


def digest(*parts):
    total = hashlib.sha256()
    for part in parts:
        part = part if isinstance(part, bytes) else str(part).encode('utf-8')
        total.update(struct.pack('<Q', len(part)))
        total.update(part)
    return total.hexdigest()[:24]


def resources_of(section, address):
    """the resources by type, name and language without where they lie, which moves with the length of the build's record"""
    found = []

    def name_of(number):
        if not number & 0x80000000:
            return str(number)
        at = number & 0x7FFFFFFF
        return section[at + 2:at + 2 + 2 * struct.unpack_from('<H', section, at)[0]].decode('utf-16le', 'replace')

    def walk(at, path):
        named, numbered = struct.unpack_from('<HH', section, at + 12)
        for index in range(named + numbered):
            number, offset = struct.unpack_from('<II', section, at + 16 + 8 * index)
            if offset & 0x80000000:
                walk(offset & 0x7FFFFFFF, path + '/' + name_of(number))
            else:
                place, size = struct.unpack_from('<II', section, offset)
                data = BUILT.sub(b'', section[place - address:place - address + size])
                # a build of `lumi tests` has no record
                if data.strip(b'\0'):
                    found.append(path.encode('utf-8') + b'=' + data)

    walk(0, '')
    return b''.join(sorted(found))


def code_of(data, lines=False):
    """what a program or library does: its sections without the debug ones, the time of the build blanked"""
    if data[:2] != b'MZ':
        return data
    header = struct.unpack_from('<I', data, 60)[0]
    count, optional = struct.unpack_from('<H', data, header + 6)[0], struct.unpack_from('<H', data, header + 20)[0]
    table = header + 24 + optional
    kept = []
    for index in range(count):
        name, _, address, size, start = struct.unpack_from('<8sIIII', data, table + 40 * index)
        # names over eight letters (the debug sections') are written as /<number>
        if lines or not (name.startswith((b'/', b'.debug', b'.zdebug', b'.reloc'))):
            section = data[start:start + size]
            kept.append(name + (resources_of(section, address) if name.startswith(b'.rsrc') else section))
    whole = b''.join(kept)
    return whole if lines else LINE_IN_NAME.sub(rb'\1', whole)


_files = {}
_lock = threading.Lock()


def file_key(path, program=False):
    """the digest of a file, kept while it is the same file"""
    stat = path.stat()
    known = (str(path), stat.st_mtime_ns, stat.st_size, program)
    with _lock:
        if known in _files:
            return _files[known]
    data = path.read_bytes()
    made = digest(code_of(data) if program else data)
    with _lock:
        _files[known] = made
    return made


def folder_key(folder):
    """the files of a test that are not compiled: what it reads, its scripts, its expected results"""
    parts = []
    for path in sorted(folder.rglob('*')):
        if path.is_file() and path.suffix.lower() not in ('.pas', '.fpr', '.inc', '.form', '.css') and \
                '__pycache__' not in path.parts and 'out' not in path.relative_to(folder).parts[:-1]:
            parts += [path.relative_to(folder).as_posix(), file_key(path)]
    return digest(*parts)


def names():
    """the projects and the scripts of run_tests.py"""
    tree = ast.parse((TESTS / 'run_tests.py').read_text(encoding='utf-8'))
    projects, scripts = [], []
    for loop in ast.walk(tree):
        if not isinstance(loop, ast.For) or not isinstance(loop.iter, ast.List):
            continue
        if isinstance(loop.target, ast.Name) and loop.target.id == 'project':
            projects += ast.literal_eval(loop.iter)
        elif isinstance(loop.target, ast.Tuple) and [getattr(e, 'id', '') for e in loop.target.elts] == ['script', 'name', 'marker']:
            scripts += [(script, marker) for script, _, marker in ast.literal_eval(loop.iter)]
    if not projects or not scripts:
        sys.exit('affected: the lists of run_tests.py were not found')
    return projects, scripts


def run(arguments, timeout):
    """exit code and output; a program over its time is a failure"""
    try:
        done = subprocess.run([str(a) for a in arguments], capture_output=True, timeout=timeout, creationflags=FLAGS, cwd=ROOT)
        return done.returncode, (done.stdout + done.stderr).decode('utf-8', 'replace')
    except subprocess.TimeoutExpired as late:
        return -1, (late.stdout or b'').decode('utf-8', 'replace') + f'\nstopped after {timeout} s'


# libraries a program loads by name: <name>.dll, .fpl or .exe of bin and third_party
def libraries():
    found = {}
    for folder in (ROOT / 'third_party' / 'win64', BIN):
        for path in folder.glob('*'):
            if path.suffix.lower() in ('.dll', '.fpl', '.exe'):
                found[path.name.lower()] = path
    return found


class Test:
    def __init__(self, name, marker=''):
        self.name, self.marker = name, marker
        self.key = self.problem = self.output = ''
        self.ok = False
        self.seconds = 0.0

    def prepare(self, shared):
        """builds it and works out the key of all it depends on"""
        if self.marker:
            path = TESTS / self.name
            text = path.read_text(encoding='utf-8')
            parts = [shared['tools'], file_key(path)]
            if USES_LIBRARY.match(self.name):
                parts.append(shared['library'])
            if path.parent != TESTS:
                parts.append(sources_key(path.parent))
            # the folders of tests it names
            for quoted in sorted(set(re.findall(r"'([\w-]+)'", text))):
                if (TESTS / quoted).is_dir():
                    parts.append(sources_key(TESTS / quoted))
            self.key = digest(*parts)
            return self
        # from nothing: with the units of the last build still there the same code comes out in another order
        for units in (OUT / self.name).glob('dcu-*'):
            shutil.rmtree(units, ignore_errors=True)
        code, output = run([LUMI, 'build', TESTS / self.name], 600)
        programs = [] if code else [p for p in (OUT / self.name).rglob('*.exe') if 'linux64' not in p.parts]
        if not programs:
            self.problem, self.output = 'does not build', output
            return self
        program = max(programs, key=lambda p: p.stat().st_mtime)
        data = program.read_bytes()
        named = data.lower()
        used = [file_key(path, True) for name, path in sorted(shared['libraries'].items())
                if name.encode() in named or name.encode('utf-16le') in named]
        self.key = digest(code_of(data, self.name in READS_LINES), folder_key(TESTS / self.name), *used)
        return self

    def go(self):
        started = time.time()
        if self.marker:
            code, self.output = run([sys.executable, '-I', TESTS / self.name], 900)
            self.ok = code == 0 and self.marker in self.output
        else:
            code, self.output = run([LUMI, 'tests', TESTS / self.name], 1500)
            self.ok = code == 0 and 'tests: ok' in self.output
        self.seconds = time.time() - started
        return self

    def failures(self):
        lines = [line for line in self.output.splitlines() if ' error ' in line or 'FAIL' in line]
        return '\n'.join('    ' + line[:300] for line in lines[:20]) or self.output[-800:]


def sources_key(folder):
    return digest(*[part for path in sorted(folder.rglob('*')) if path.is_file() and '__pycache__' not in path.parts
                    and 'out' not in path.relative_to(folder).parts[:-1]
                    for part in (path.relative_to(folder).as_posix(), file_key(path))])


def main():
    unknown = [a for a in sys.argv[1:] if a.split('=')[0] not in ('--list', '--all', '--jobs', '--only')]
    if unknown:
        sys.exit(__doc__ if unknown[0] in ('--help', '-h') else f'affected: what is {unknown[0]}?')
    started = time.time()
    jobs = int(option('jobs', '4'))
    projects, scripts = names()
    tests = [Test(name) for name in projects] + [Test(name, marker) for name, marker in scripts]
    only = [name for name in option('only').split(',') if name]
    if only:
        tests = [test for test in tests if test.name in only]
    try:
        state = json.loads(STATE.read_text(encoding='utf-8'))
    except (OSError, ValueError):
        state = {}

    compiler = Path(os.environ.get('LUMI_TOOLCHAIN') or ROOT.parent / 'MoonCompiler' / 'toolchain')
    tools = [BIN / name for name in ('lumi.exe', 'lumilsp.exe', 'lumidesign.exe', 'lumires.exe', 'lumiserver.exe', 'lumisetup.exe')]
    tools.append(compiler / 'bin' / 'x86_64-win64' / 'ppcx64.exe')
    shared = {'libraries': libraries(),
              'tools': digest(*[file_key(path, True) for path in tools if path.exists()]),
              'library': digest(*[file_key(path, True) for path in sorted(BIN.glob('*.fpl'))])}
    # a build is the compiler's work, one processor each
    with ThreadPoolExecutor(max(jobs, 6)) as pool:
        list(pool.map(lambda test: test.prepare(shared), tests))
    print(f'{len(tests)} tests built and compared in {time.time() - started:.0f} s', flush=True)

    chosen = []
    for test in tests:
        last = state.get(test.name, {})
        why = test.problem or ('asked for' if option('all') else 'never passed here' if not last.get('key') else
                               'failed last time' if last.get('failed') else 'changed' if last['key'] != test.key else '')
        if why:
            chosen.append((test, why, last.get('seconds', 60)))
    chosen.sort(key=lambda item: -item[2])
    print(f'{len(chosen)} to run, {len(tests) - len(chosen)} the same as when they passed', flush=True)
    for test, why, _ in chosen:
        print(f'  {test.name}: {why}', flush=True)
    if option('list'):
        return 0

    bad = []

    def keep(test):
        last = state.get(test.name, {})
        state[test.name] = ({'key': test.key, 'seconds': round(test.seconds, 1)} if test.ok else
                            {**last, 'failed': True, 'key': last.get('key', '')})
        made = STATE.with_suffix('.new')
        made.write_text(json.dumps(state, indent=1, sort_keys=True), encoding='utf-8')
        made.replace(STATE)

    again = []
    for test, _, _ in chosen:
        if test.problem:
            bad.append(test.name)
            print(f'[FAIL] {test.name}: {test.problem}\n{test.failures()}', flush=True)
    for together in (True, False):
        with ThreadPoolExecutor(jobs if together else 1) as pool:
            running = [pool.submit(test.go) for test, _, _ in chosen if not test.problem and (test.name not in ALONE) == together]
            for done in as_completed(running):
                test = done.result()
                if test.ok:
                    keep(test)
                    print(f'[OK]   {test.name}  {test.seconds:.0f} s', flush=True)
                else:
                    again.append((test, test.failures()))
    for test, first in again:
        steady = not test.go().ok
        bad.append(test.name)
        test.ok = False
        keep(test)
        print(f'[{"FAIL" if steady else "UNSTEADY"}] {test.name}' + ('' if steady else ': passed when run alone') + f'\n{first}', flush=True)
    print(f'AFFECTED {"OK" if not bad else "FAILED: " + ", ".join(bad)}  {time.time() - started:.0f} s')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
