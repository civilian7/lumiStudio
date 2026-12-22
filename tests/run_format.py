"""lumi format (Insight.Format on files): what it changes, what it keeps (byte order mark, line breaks, code), --check.

Prints FORMAT OK, exit code 0, when every check passes."""

import json
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
WORK = ROOT / 'out' / 'tests' / 'format-work'
MESSY = 'unit %s;\ninterface\nimplementation\nprocedure P(A,B:Integer);\nvar\n  I:Integer;\nbegin\nI:=1;   \nend;\nend.\n'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments):
    run = subprocess.run([str(LUMI), 'format', *map(str, arguments), '--json'], capture_output=True, timeout=120)
    return run.returncode, json.loads(run.stdout.decode('utf-8', errors='replace').strip().splitlines()[-1])


def codes(result):
    return sorted((Path(d['file']).name, d['line'], d['code']) for d in result['diagnostics'])


def start():
    shutil.rmtree(WORK, ignore_errors=True)
    (WORK / 'sub').mkdir(parents=True)
    (WORK / 'Crlf.pas').write_bytes(b'\xef\xbb\xbf' + (MESSY % 'Crlf').replace('\n', '\r\n').encode())
    (WORK / 'Lf.pas').write_bytes((MESSY % 'Lf').encode())
    (WORK / 'sub' / 'Deep.pas').write_bytes((MESSY % 'Deep').encode())
    (WORK / 'Ansi.pas').write_bytes((MESSY % 'Ansi').encode() + '{ 한글 }\n'.encode('cp949'))


def contents():
    return {str(p.relative_to(WORK)): p.read_bytes() for p in WORK.rglob('*') if p.is_file()}


start()
before = contents()
code, result = lumi(WORK, '--check')
wanted = [('Ansi.pas', 0, 'LUMI0072'), ('Crlf.pas', 4, 'LUMI0070'), ('Deep.pas', 4, 'LUMI0070'), ('Lf.pas', 4, 'LUMI0070')]
check(code == 1 and not result['ok'] and codes(result) == wanted, '--check: each source and its first line', codes(result))
check(contents() == before, '--check: writes nothing')

(WORK / 'sub' / '.formatter.json').write_text('{"indentSize": 4}', 'utf-8')
code, result = lumi(WORK)
after = contents()
check(code == 1 and codes(result) == [('Ansi.pas', 0, 'LUMI0072')] and len(result.get('applied', [])) == 3,
      'a folder: every source but the one that is not UTF-8', result)
check(after['Ansi.pas'] == before['Ansi.pas'], 'not UTF-8: left as it is')
crlf = after['Crlf.pas']
check(crlf.startswith(b'\xef\xbb\xbfunit') and crlf.count(b'\n') == crlf.count(b'\r\n') and b'\r\n  I := 1;\r\n' in crlf,
      'the byte order mark and CRLF kept', crlf)
check(b'\r' not in after['Lf.pas'] and b'\n  I := 1;\n' in after['Lf.pas'], 'LF kept', after['Lf.pas'])
check(b'\n    I := 1;\n' in after[str(Path('sub') / 'Deep.pas')], "a folder's own .formatter.json", after)

(WORK / 'Ansi.pas').unlink()
again = contents()
code, result = lumi(WORK, '--check')
check(code == 0 and result['ok'] and not result['diagnostics'], 'formatted: --check has nothing to say', codes(result))
code, result = lumi(WORK)
check(code == 0 and contents() == again, 'formatted again: the same bytes')

# a project: its own sources, one file of it with the project's options
start()
(WORK / 'Ansi.pas').unlink()
(WORK / 'App.fpr').write_text("program App;\nuses\n  Lf in 'Lf.pas', Deep in 'sub\\Deep.pas';\nbegin\nend.\n", 'utf-8', newline='\n')
(WORK / 'App.lumiproj').write_text('{"main": "App.fpr"}', 'utf-8')
(WORK / '.formatter.json').write_text('{"indentSize": 4}', 'utf-8')
code, result = lumi(WORK / 'sub' / 'Deep.pas')
check(code == 0 and b'\n    I := 1;\n' in (WORK / 'sub' / 'Deep.pas').read_bytes(), "a file: its project's options", result)
code, result = lumi(WORK / 'App.lumiproj', '--check')
check(code == 1 and codes(result) == [('Crlf.pas', 4, 'LUMI0070'), ('Lf.pas', 4, 'LUMI0070')], 'a project', codes(result))
(WORK / '.formatter.json').write_text('[', 'utf-8')
code, result = lumi(WORK / 'Lf.pas')
check(code == 1 and not result['ok'], 'a .formatter.json that is not JSON')
code, result = lumi(WORK / 'nothing')
check(code == 1 and not result['ok'], 'no such folder')

shutil.rmtree(WORK, ignore_errors=True)
print('FORMAT OK' if not failures else f'FORMAT FAILED: {failures}')
sys.exit(1 if failures else 0)
