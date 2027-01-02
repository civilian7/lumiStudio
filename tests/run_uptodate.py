"""lumi build says "up to date" only when it is: a file a source includes, embeds or links, in any folder and named by an
include file too, is an input of the build, in a package of the project's own as well."""
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'uptodate'

failures = []


def check(ok, name, detail=''):
    print(f"{'[OK]  ' if ok else '[FAIL]'} {name}" + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*args):
    run = subprocess.run([str(LUMI), *map(str, args)], capture_output=True, timeout=600, cwd=WORK)
    return run.returncode, run.stdout.decode('utf-8', errors='replace').strip()


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(text.encode('utf-8'))


def said(folder, program):
    """what the program says after a build, and whether the build was skipped"""
    code, out = lumi('build', folder)
    check(code == 0, 'builds', out[-600:])
    run = subprocess.run([str(folder / 'out' / 'debug' / (program + '.exe'))], capture_output=True, timeout=60)
    return run.stdout.decode('utf-8', errors='replace').strip(), 'up to date' in out


def project(name, main, **settings):
    folder = WORK / name
    write(folder / f'{name}.lumiproj', json.dumps({'main': f'{name}.fpr', 'debugInfo': True, **settings}))
    write(folder / f'{name}.fpr', main)
    return folder


shutil.rmtree(WORK, ignore_errors=True)
WORK.mkdir(parents=True)

# ---- the program's own, and a unit's ----
NAMES = '''{$I inc\\first.inc}
(*$INCLUDE 'inc/second.inc' *)
{$embedstr Query 'sql\\query.sql'}
'''
for where in ('main', 'unit'):
    used = 'uses\n  Consts;\n\n' if where == 'unit' else NAMES + '\n'
    folder = project('In' + where, f'program In{where};\n\n{{$APPTYPE CONSOLE}}\n\n{used}begin\n  WriteLn(First, Second, Query);\nend.\n')
    if where == 'unit':
        write(folder / 'Consts.pas', f'unit Consts;\n\ninterface\n\n{NAMES}\nimplementation\n\nend.\n')
    write(folder / 'inc' / 'first.inc', "{$I deep\\inner.inc}\n")
    write(folder / 'inc' / 'deep' / 'inner.inc', "const First = 'a1 ';\n")
    write(folder / 'inc' / 'second.inc', "const Second = 'b1 ';\n")
    write(folder / 'sql' / 'query.sql', 'c1')
    text, skipped = said(folder, 'In' + where)
    check(text == 'a1 b1 c1' and not skipped, f'{where}: built', text)
    check(said(folder, 'In' + where)[1], f'{where}: then up to date')
    for name, old, new, expected in (('inc/deep/inner.inc', 'a1', 'a2', 'a2 b1 c1'), ('inc/second.inc', 'b1', 'b2', 'a2 b2 c1'),
                                     ('sql/query.sql', 'c1', 'c2', 'a2 b2 c2')):
        path = folder / name
        write(path, path.read_text(encoding='utf-8').replace(old, new))
        text, skipped = said(folder, 'In' + where)
        check(text == expected and not skipped, f'{where}: {name} changed is built', f'{text} {skipped}')
    check(said(folder, 'In' + where)[1], f'{where}: up to date again')

# ---- a file linked with $R in another folder ----
folder = project('Linked', 'program Linked;\n\n{$APPTYPE CONSOLE}\n\n{$R \'res\\own.res\'}\n\nuses\n  Winapi.Windows, System.Classes;\n\nbegin\n'
                 "  var Stream := autofree TResourceStream.Create(HInstance, 'OWN', PChar(10));\n  WriteLn(Stream.Size);\nend.\n")


def resource(text):
    write(folder / 'res' / 'own.rc', f'OWN RCDATA {{ "{text}" }}\n')
    subprocess.run([str(ROOT / 'bin' / 'lumires.exe'), str(folder / 'res' / 'own.rc'), '-o', str(folder / 'res' / 'own.res')],
                   capture_output=True, timeout=60, check=True)


resource('abc')
first = said(folder, 'Linked')[0]
resource('abcdef')
text, skipped = said(folder, 'Linked')
check(text == '6' and first == '3' and not skipped, '$R: the file changed is built', f'{first} {text} {skipped}')

# ---- a package of the project's own ----
folder = project('Whole', 'program Whole;\n\n{$APPTYPE CONSOLE}\n\nuses\n  Rules;\n\nbegin\n  WriteLn(Rate);\nend.\n', packages=['Parts'], runtimePackages=True)
write(folder / 'Parts' / 'Parts.lumiproj', json.dumps({'main': 'Parts.fpk'}))
write(folder / 'Parts' / 'Parts.fpk', 'package Parts;\n\n{$I package.inc}\n\nrequires\n  rtl;\n\ncontains\n  Rules;\n\nend.\n')
write(folder / 'Parts' / 'Rules.pas', 'unit Rules;\n\ninterface\n\n{$I inc\\rate.inc}\n\nimplementation\n\nend.\n')
write(folder / 'Parts' / 'inc' / 'rate.inc', "const Rate = 'r1';\n")
os.environ['PATH'] = str(ROOT / 'bin') + ';' + os.environ['PATH']
check(said(folder, 'Whole')[0] == 'r1', 'package: built')
write(folder / 'Parts' / 'inc' / 'rate.inc', "const Rate = 'r2';\n")
text, skipped = said(folder, 'Whole')
check(text == 'r2' and not skipped, 'package: an include file changed is built', f'{text} {skipped}')
check(said(folder, 'Whole')[1], 'package: then up to date')

# ---- two builds of one project at once: the second waits for the first ----
folder = project('Both', 'program Both;\n\n{$APPTYPE CONSOLE}\n\nuses\n  ' + ', '.join(f'Part{i}' for i in range(40)) + ';\n\nbegin\n'
                 '  WriteLn(Value7);\nend.\n')
for i in range(40):
    write(folder / f'Part{i}.pas', f"unit Part{i};\n\ninterface\n\nconst Value{i} = {i};\n\nimplementation\n\nend.\n")
for turn in range(3):
    write(folder / 'Part7.pas', (folder / 'Part7.pas').read_text(encoding='utf-8') + '\n')
    runs = [subprocess.Popen([str(LUMI), 'build', str(folder)], stdout=subprocess.PIPE, cwd=WORK) for _ in range(3)]
    texts = [run.communicate(timeout=300)[0].decode('utf-8', errors='replace') for run in runs]
    check(all(run.returncode == 0 for run in runs), 'three builds at once all succeed', str(texts)[-900:])
check(not (folder / 'out' / 'build.lock').exists(), 'their mark is gone')

print('UP TO DATE ' + ('OK' if not failures else f'FAIL failures={len(failures)}'))
sys.exit(1 if failures else 0)
