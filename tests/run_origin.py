"""lumi build puts where the sources are from into the program (LumiOrigin, TAppInfo.Build): the commit, changes that are
not committed, a commit after a build, nothing for what git does not follow, "buildInfo": false, LUMI0043.

Prints ORIGIN OK, exit code 0, when every check passes."""

import datetime
import json
import os
from pathlib import Path
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = Path(os.environ.get('LUMI_EXE', ROOT / 'bin' / 'lumi.exe'))
WORK = ROOT / 'out' / 'tests' / 'origin-work'
APP = WORK / '앱'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def git(*arguments):
    return subprocess.run(['git', '-C', str(WORK), '-c', 'user.name=t', '-c', 'user.email=t@example.com', *arguments], check=True,
                          capture_output=True).stdout.decode().strip()


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, 'utf-8', newline='\r\n')


def build():
    """what the program says of itself, and whether it was built again"""
    run = subprocess.run([str(LUMI), 'build', str(APP)], capture_output=True, timeout=300)
    output = run.stdout.decode('utf-8', 'replace') + run.stderr.decode('utf-8', 'replace')
    if run.returncode != 0:
        print(output)
        sys.exit('ORIGIN FAILED: the program does not build')
    program = next((APP / 'out').rglob('Origin.exe'))
    environment = {**os.environ, 'PATH': str(ROOT / 'bin') + os.pathsep + os.environ['PATH']}
    said = subprocess.run([str(program)], capture_output=True, timeout=60, env=environment).stdout.decode().strip().split('|')
    return said, 'up to date' in output


if WORK.exists():
    subprocess.run(['cmd', '/c', 'rmdir', '/s', '/q', str(WORK)], check=False)
PROGRAM = """program Origin;
{$APPTYPE CONSOLE}
uses
  System.SysUtils, System.AppInfo;
begin
  var Build := TAppInfo.Build;
  WriteLn(Build.Commit, '|', Build.Modified, '|', Build.ShortCommit, '|', FormatDateTime('yyyy-mm-dd hh:nn', Build.Time));
end.
"""
write(APP / 'Origin.fpr', PROGRAM)
write(APP / 'Origin.lumiproj', '{ "main": "Origin.fpr", "paths": ["../shared"] }\n')
write(WORK / 'shared' / 'Shared.txt', 'one\n')
write(WORK / 'other' / 'Other.txt', 'one\n')
write(WORK / '.gitignore', 'out/\nignored/\n')

# this folder is in an ignored one of the platform's repository
said, skipped = build()
check(said[:3] == ['', 'FALSE', ''], "a copy in an ignored folder has no commit of the repository around it", said)
git('init', '-q')
said, skipped = build()
check(said[0] == '', 'before the first commit', said)

git('add', '-A')
git('commit', '-q', '-m', 'one')
first = git('rev-parse', 'HEAD')
said, skipped = build()
check(said[:3] == [first, 'FALSE', first[:8]] and not skipped, 'a commit', said)
built = datetime.datetime.strptime(said[3], '%Y-%m-%d %H:%M')
check(abs((datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None) - built).total_seconds()) < 300, 'the time, UTC', said[3])
said, skipped = build()
check(said[0] == first and skipped, 'nothing changed: not built again')

write(WORK / 'other' / 'Other.txt', 'two\n')
write(APP / 'notes.txt', 'mine\n')
said, skipped = build()
check(said[1] == 'FALSE', "another project's change and a file that is no source do not count", said)
write(WORK / 'shared' / 'Shared.txt', 'two\n')
said, skipped = build()
check(said[:3] == [first, 'TRUE', first[:8] + '+'], 'a change in a folder of its paths', said)
git('checkout', '-q', 'shared')
write(APP / 'New.pas', 'unit New;\ninterface\nimplementation\nend.\n')
said, skipped = build()
check(said[1] == 'TRUE', 'a new source git does not know', said)

git('add', '-A')
git('commit', '-q', '-m', 'two')
second = git('rev-parse', 'HEAD')
said, skipped = build()
check(said[:2] == [second, 'FALSE'] and not skipped, 'committed after the build: built again', said)

write(APP / 'Origin.lumiproj', '{ "main": "Origin.fpr", "paths": ["../shared"], "buildInfo": false }\n')
said, skipped = build()
check(said[0] == '', '"buildInfo": false', said)

write(APP / 'Origin.lumiproj', '{ "main": "Origin.fpr", "paths": ["../shared"], "versionInfo": { "version": "1.0.0" }, "package": {} }\n')
run = subprocess.run([str(LUMI), 'package', str(APP), '--dist', '--json'], capture_output=True, timeout=300)
found = [d for d in json.loads(run.stdout.decode('utf-8').strip().splitlines()[-1])['diagnostics'] if d['code'] == 'LUMI0043']
check(len(found) == 1 and '앱/Origin.lumiproj' in found[0]['message'], 'packaged with a change', run.stdout.decode('utf-8', 'replace')[-600:])
git('commit', '-q', '-a', '-m', 'three')
run = subprocess.run([str(LUMI), 'package', str(APP), '--dist', '--json'], capture_output=True, timeout=300)
check(run.returncode == 0 and b'LUMI0043' not in run.stdout, 'packaged from a commit', run.stdout.decode('utf-8', 'replace')[-600:])

# "autoIncrement": each build its own number, written into the project file, the rest of its text as it was
def version():
    return json.loads((APP / 'Origin.lumiproj').read_text('utf-8'))['versionInfo']['version']


COUNTED = '{ "main": "Origin.fpr", "paths": ["../shared"],\n\t"versionInfo": { "autoIncrement": true, "version": "1.2.3" } }\n'
write(APP / 'Origin.lumiproj', COUNTED)
build()
check((APP / 'Origin.lumiproj').read_bytes() == COUNTED.replace('1.2.3', '1.2.3.1').replace('\n', '\r\n').encode(),
      'the build number is one more', version())
said, skipped = build()
check(skipped and version() == '1.2.3.1', 'nothing changed: not built, the number stays', (skipped, version()))
write(APP / 'Origin.fpr', PROGRAM + '{ changed }\n')
said, skipped = build()
check(not skipped and version() == '1.2.3.2', 'a change: built, one more', (skipped, version()))
write(APP / 'Origin.fpr', PROGRAM.replace('begin', 'begin nothing_there;', 1))
subprocess.run([str(LUMI), 'build', str(APP)], capture_output=True, timeout=300)
check(version() == '1.2.3.2', 'a build that fails leaves the number', version())

# "main" from a folder that is not the project's: a change there builds again, and so does one of a file beside it
write(WORK / 'program' / 'Origin.fpr', PROGRAM.replace('begin', '{$I beside.inc}\nbegin', 1))
write(WORK / 'program' / 'beside.inc', '{ one }\n')
write(APP / 'Origin.lumiproj', '{ "main": "../program/Origin.fpr" }\n')
build()
check(build()[1], 'a main file from another folder, nothing changed: not built again')
write(WORK / 'program' / 'Origin.fpr', PROGRAM.replace('begin', '{$I beside.inc}\nbegin', 1) + '{ changed }\n')
check(not build()[1], 'a main file from another folder, changed: built again')
write(WORK / 'program' / 'beside.inc', '{ two, changed }\n')
check(not build()[1], 'a file it includes, changed: built again')

print('ORIGIN OK' if not failures else f'ORIGIN FAILED: {failures}')
sys.exit(1 if failures else 0)
