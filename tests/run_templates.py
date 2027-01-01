"""lumi new: every kind and every shipped template makes a project that builds and whose form files check, and a
user's template fills in its placeholders. A template nothing builds goes stale unseen."""
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'templates'
# the user's templates are looked for under LOCALAPPDATA: the test's own, not those of who runs it
ENV = dict(os.environ, LOCALAPPDATA=str(WORK / 'appdata'))

failures = []


def check(ok, name, detail=''):
    print(f"{'[OK]  ' if ok else '[FAIL]'} {name}" + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*args):
    run = subprocess.run([str(LUMI), *args], capture_output=True, timeout=600, env=ENV, cwd=WORK)
    return run.returncode, run.stdout.decode('utf-8', errors='replace').strip()


def made(name, how, *options):
    """the project NAME made with OPTIONS, built, its forms checked"""
    code, out = lumi('new', name, *options)
    check(code == 0, f'new {how}', out)
    if code != 0:
        return None
    folder = WORK / name
    code, out = lumi('build', str(folder))
    check(code == 0, f'new {how}: builds', out[-600:])
    forms = [str(f) for f in folder.rglob('*.form') if 'out' not in f.relative_to(folder).parts]
    if forms:
        code, out = lumi('form', 'check', *forms)
        check(code == 0, f'new {how}: form check', out[-600:])
    check((folder / 'AGENTS.md').is_file(), f'new {how}: AGENTS.md')
    return folder


shutil.rmtree(WORK, ignore_errors=True)
(WORK / 'appdata').mkdir(parents=True)

# a user's template: placeholders in names and texts, its own texts by language, no project file of its own
user = WORK / 'appdata' / 'Lumi' / 'lumiStudio' / 'projects' / 'hello'
user.mkdir(parents=True)
(user / 'template.json').write_text(json.dumps({
    'title': {'en': 'Hello', 'ko': '인사'}, 'description': 'a console greeting', 'main': '$(Name).fpr',
    'files': {'$(Name).fpr': 'Program.fpr', 'notes/$(LowerName).txt': 'notes.txt'},
    'texts': {'greeting': {'en': 'Hello', 'ko': '안녕하세요'}}}, ensure_ascii=False), encoding='utf-8')
(user / 'Program.fpr').write_text("program $(Name);\n\n{$APPTYPE CONSOLE}\n\nbegin\n  WriteLn('$(greeting) from $(Company)');\nend.\n",
                                  encoding='utf-8')
(user / 'notes.txt').write_text('$(Title) $(Version)\n', encoding='utf-8')

code, out = lumi('new', '--list', '--json')
kinds = json.loads(out)['kinds'] if code == 0 else []
check(code == 0 and {'app', 'console', 'test', 'ShellApp', 'hello'} <= {k['id'] for k in kinds}, 'new --list', out[:600])
check(any(k['id'] == 'hello' and k['source'] == 'user' for k in kinds), "new --list: the user's template is marked")

# a title goes into the form's file, where it stands in quotes, and names a folder of the program's settings
made('Quoted', 'ShellApp with quotes in its title', '--template=ShellApp', '--title=A "B" \\ C', '--company=D "E"')

for number, kind in enumerate(kinds):
    if kind['id'] == 'hello':
        continue
    option = '--kind=' if kind['source'] == 'kind' else '--template='
    made(f'Made{number}', kind['id'], option + kind['id'])

folder = made('Greeter', 'user template', '--template=hello', '--title=The Greeter', '--company=Acme', '--version=2.1.0',
              '--lang=en')
if folder:
    source = (folder / 'Greeter.fpr').read_text(encoding='utf-8-sig')
    check("WriteLn('Hello from Acme')" in source, 'user template: placeholders in the text', source)
    notes = folder / 'notes' / 'greeter.txt'
    check(notes.is_file() and notes.read_text(encoding='utf-8-sig').strip() == 'The Greeter 2.1.0',
          'user template: placeholders in the names')
    settings = json.loads((folder / 'Greeter.lumiproj').read_text(encoding='utf-8-sig'))
    check(settings.get('title') == 'The Greeter' and settings.get('versionInfo', {}).get('version') == '2.1.0',
          'user template: the details in the project file', str(settings))

code, out = lumi('new', 'Nothing', '--template=nosuch')
check(code == 1 and not (WORK / 'Nothing').exists(), 'new: an unknown template makes nothing', out)
code, out = lumi('new', 'Both', '--kind=app', '--template=ShellApp')
check(code == 1 and not (WORK / 'Both').exists(), 'new: --kind and --template together are refused', out)

print('TEMPLATES ' + ('OK' if not failures else f'FAIL failures={len(failures)}'))
sys.exit(1 if failures else 0)
