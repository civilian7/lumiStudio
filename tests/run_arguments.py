"""What lumi does with words it does not know (LumiArguments): nothing but an error and the usage. Also lumi help,
lumi lib list, and what lumi run hands to the program behind --.

Prints ARGUMENTS OK, exit code 0, when every check passes."""

import json
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'arguments-work'
ADDED = ROOT / 'lib' / 'added.txt'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments, timeout=60):
    """a command that goes on to build runs into the timeout"""
    run = subprocess.run([str(LUMI), *map(str, arguments)], capture_output=True, timeout=timeout, cwd=WORK)
    return run.returncode, run.stdout.decode('utf-8', errors='replace')


def answer(text):
    return json.loads(text.strip().splitlines()[-1])


def refused(words, says):
    code, text = lumi(*words)
    first = text.splitlines()[0] if text else ''
    check(code == 2 and all(part in first for part in says), 'lumi ' + ' '.join(words) + ': refused', (code, first))
    check('lumi ' + words[0] in text or 'the commands:' in text, 'lumi ' + ' '.join(words) + ': its usage', text)


shutil.rmtree(WORK, ignore_errors=True)
WORK.mkdir(parents=True)

# ---- words nobody knows ----
for words, says in [
        (['bild'], ['no command bild', 'did you mean build?']),
        (['lib', 'lits'], ['no action lits', 'did you mean list?']),
        (['lib', 'xyzzy'], ['no action xyzzy']),
        (['lib', 'list', 'more'], ['too much: more']),
        (['lib', 'add'], ['something is missing']),
        (['lib', '--al'], ['no option --al', 'did you mean --all?']),
        (['build', '--confg=Release'], ['no option --confg=Release', 'did you mean --config?']),
        (['build', '--config'], ['--config needs a value']),
        (['build', '--fix=yes'], ['--fix takes no value']),
        (['build', '-json'], ['no option -json', 'did you mean --json?']),
        (['build', '.', 'other'], ['too much: other']),
        (['build', '.', '--', 'x'], ['nothing goes behind --']),
        (['run', '.', 'other'], ['too much: other']),
        (['selftest', '--fxi'], ['no option --fxi']),
        (['tests', '--shufle'], ['no option --shufle', 'did you mean --shuffle?']),
        (['package', '--dists'], ['no option --dists', 'did you mean --dist?']),
        (['imprts', '.'], ['no command imprts', 'did you mean imports?']),
        (['imports'], ['something is missing']),
        (['imports', '.', 'other'], ['too much: other']),
        (['imports', '.', '--json'], ['no option --json']),
        (['client', '--ouput=x'], ['no option --ouput=x']),
        (['lint', '--check'], ['no option --check']),
        (['format', '--chek'], ['no option --chek', 'did you mean --check?']),
        (['uses', '--wy=System'], ['no option --wy=System']),
        (['terms'], ['what to do is missing']),
        (['terms', 'chek'], ['no action chek', 'did you mean check?']),
        (['terms', 'check', '--chnged'], ['no option --chnged', 'did you mean --changed?']),
        (['phrases', 'fnd'], ['no action fnd', 'did you mean find?']),
        (['manual', 'chekc'], ['chekc', 'did you mean check?']),
        (['form', 'chck', 'a.form'], ['no action chck', 'did you mean check?']),
        (['ci', 'rn'], ['no action rn']),
        (['ci', 'run', '--onlynew'], ['no option --onlynew', 'did you mean --only-new?']),
        (['import', 'a.dproj', '--forse'], ['no option --forse', 'did you mean --force?']),
        (['migrate', 'a.dproj', '--adapter'], ['no option --adapter', 'did you mean --adapters?']),
        (['sqlmapper', 'a', 'b', 'c'], ['too much: c']),
        (['ide', 'cal'], ['no action cal', 'did you mean call?']),
        (['mcp', '--pi', '1'], ['no option --pi', 'did you mean --pid?']),
        (['dbg', 'slm', 'a.dbg'], ['no action slm', 'did you mean slim?']),
        (['dbg', 'lines', 'report.txt'], ['something is missing'])]:
    refused(words, says)
check(not any(WORK.iterdir()), 'nothing was written', list(WORK.iterdir()))

code, text = lumi('lib', 'lits', '--json')
result = answer(text)
check(code == 2 and not result['ok'] and [d['code'] for d in result['diagnostics']] == ['LUMI0014'] and
      'did you mean list?' in result['diagnostics'][0]['message'], '--json: the error as JSON', text)

# ---- help ----
code, everything = lumi('help')
check(code == 0 and 'Check and test:' in everything and '  tests ' in everything, 'lumi help', everything)
code, text = lumi('help', 'lib')
check(code == 0 and 'lumi lib list' in text and '--all' in text, 'lumi help lib: its actions and options', text)
code, text = lumi()
check(code == 2 and text == everything, 'lumi alone: the same, an error', code)
for words in (['help', 'lib'], ['lib', '--help'], ['lib', 'help'], ['lib', 'add', '-h'], ['lib', '--all', '/?']):
    code, text = lumi(*words)
    check(code == 0 and 'lumi lib list' in text and 'lumi build' not in text, 'lumi ' + ' '.join(words), (code, text))

code, text = lumi('help', 'imports')
check(code == 0 and text.splitlines()[-1] == '  lumi imports <folder>', 'lumi help imports', (code, text))
code, text = lumi('imports', 'gone')
check(code == 2 and 'no folder gone' in text, 'lumi imports: a folder that is not there', (code, text))

# ---- lumi lib list ----
before = ADDED.read_bytes() if ADDED.exists() else None
try:
    folder = WORK / 'extra'
    folder.mkdir()
    (folder / 'extrapack.fpk').write_text('package extrapack;\nend.\n', 'utf-8')
    (folder / 'packages.json').write_text(json.dumps(
        {'packages': [{'source': 'extrapack.fpk', 'imageBase': '7E0000000'}]}), 'utf-8')
    ADDED.write_text(f'{folder}\\\n{WORK / "gone"}\\\n', 'utf-8')
    code, text = lumi('lib', 'list', '--json')
    result = answer(text)
    folders = result['lib']['folders']
    check(len(folders) == 2 and folders[0]['folder'] == f'{folder}\\' and folders[0]['packages'] == [
        {'name': 'extrapack', 'source': str(folder / 'extrapack.fpk'), 'imageBase': '7E0000000', 'built': False}],
          'lib list --json: the folder, the package, its place', folders)
    check(code == 1 and not result['ok'] and [d['code'] for d in result['diagnostics']] == ['LUMI0086'],
          'lib list: a folder that is gone is an error', result)
    code, text = lumi('lib', 'list')
    check(str(folder) in text and '7E0000000' in text and 'extrapack' in text, 'lib list: the same to read', text)
    code, text = lumi('lib', 'remove', WORK / 'gone')
    check(code == 0 and ADDED.read_text('utf-8-sig').split() == [f'{folder}\\'],
          'lib remove: a folder that is gone is forgotten, the others stay', (code, text))
    code, text = lumi('lib', 'remove', WORK / 'never')
    check(code == 1 and 'LUMI0086' in text, 'lib remove: a folder that was not added is an error', (code, text))
    ADDED.write_text('', 'utf-8')
    code, text = lumi('lib', 'list')
    check(code == 0 and 'nothing is added' in text, 'lib list: nothing added', text)
finally:
    if before is None:
        ADDED.unlink(missing_ok=True)
    else:
        ADDED.write_bytes(before)

# ---- lumi run ... -- ----
echo = WORK / 'echo'
echo.mkdir()
(echo / 'echo.lumiproj').write_text(json.dumps({'name': 'echo', 'main': 'echo.fpr', 'appType': 'console'}), 'utf-8')
(echo / 'echo.fpr').write_text("""program echo;

uses
  System.SysUtils,
  System.IOUtils;

begin
  var Text := '';
  for var I := 1 to ParamCount do
    Text := Text + '[' + ParamStr(I) + ']';
  TFile.WriteAllText('arguments.txt', Text);
end.
""", 'utf-8')
code, text = lumi('run', echo, '--', '--json', 'two words', '--unknown=1', timeout=300)
written = list(echo.rglob('arguments.txt'))
check(code == 0 and len(written) == 1 and written[0].read_text('utf-8-sig') == '[--json][two words][--unknown=1]',
      'lumi run -- : the words are the program\'s', (code, text, [w.read_text('utf-8-sig') for w in written]))

print('ARGUMENTS OK' if not failures else f'ARGUMENTS FAILED: {len(failures)}')
sys.exit(1 if failures else 0)
