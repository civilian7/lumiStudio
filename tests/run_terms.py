"""lumi terms (Insight.Terms, LUMI4100): what the glossary finds in a source and a .lang file and what it leaves alone,
the nearest glossary, only changed lines, the reference list; and the platform's own texts, which have no word to avoid.

Prints TERMS OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = Path(os.environ.get('LUMI_EXE', ROOT / 'bin' / 'lumi.exe'))
WORK = ROOT / 'out' / 'tests' / 'terms-work'
ENVIRONMENT = {**os.environ, 'LOCALAPPDATA': str(WORK / 'local')}
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments):
    run = subprocess.run([str(LUMI), 'terms', *map(str, arguments), '--json'], capture_output=True, timeout=120, env=ENVIRONMENT,
                         cwd=WORK)
    return run.returncode, json.loads(run.stdout.decode('utf-8').strip().splitlines()[-1])


def found(result):
    return sorted((Path(d['file']).name, d['line'], d['column'], d['severity'], d['message'].split('"')[1]) for d in result['diagnostics'])


def write(name, text):
    path = WORK / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, 'utf-8', newline='\r\n')


def git(*arguments):
    subprocess.run(['git', '-C', str(WORK), '-c', 'user.name=t', '-c', 'user.email=t@example.com', *arguments], check=True, capture_output=True)


if WORK.exists():
    subprocess.run(['cmd', '/c', 'rmdir', '/s', '/q', str(WORK)], check=False)
write('terms.ko.json', json.dumps({'terms': [
    {'en': ['type'], 'use': '타입', 'also': ['형식'], 'avoid': ['형']},
    {'en': ['panel'], 'use': '패널', 'avoid': ['판']},
    {'en': ['version'], 'use': '버전', 'avoid': ['판']},
    {'use': '단어', 'avoid': ['낱말']}]}, ensure_ascii=False))
SOURCE = """unit Sample.Texts;

interface

resourcestring
  SType = '형을 고르십시오';
  SFormat = '형식과 출판, 대형 판매';
  SBrother = '형입니다';
  SPanel = '판입니다' + ' 낱말';
  SUnknown = '새 판으로';

implementation

{ 낱말 판 }
procedure Show;
begin
  WriteLn('한 낱말씩', '낱말');
end;

end.
"""
write('Sample.Texts.pas', SOURCE)
write('data/lang/en/app.lang', 'Sample.Texts.SType=Choose the &Type\nSample.Texts.SFormat=Format, types\nSample.Texts.SBrother=A brother\n'
      'Sample.Texts.SPanel=Panels\nOnly.Here=The type\n')
write('data/lang/ko/app.lang', '@lang=한국어\nSample.Texts.SType=형을 고르십시오\nOnly.Here=형\n')

expected = sorted([('Sample.Texts.pas', 6, 12, 'error', '형'), ('Sample.Texts.pas', 9, 13, 'error', '판'),
                   ('Sample.Texts.pas', 9, 23, 'error', '낱말'), ('Sample.Texts.pas', 10, 17, 'warning', '판'),
                   ('Sample.Texts.pas', 17, 21, 'error', '낱말'), ('app.lang', 3, 11, 'error', '형')])
code, result = lumi('check', WORK)
check(code == 1 and found(result) == expected, 'check: a folder, a repeated .lang text once', str(found(result)))
check(any('패널" or "버전' in d['message'] for d in result['diagnostics'] if d['severity'] == 'warning'), 'without the English: each it may be')
code, result = lumi('check', WORK / 'Sample.Texts.pas')
check(code == 1 and found(result) == [item for item in expected if item[0] == 'Sample.Texts.pas'], 'check: one file', str(found(result)))

# only what changed
git('init', '-q')
git('add', '-A')
git('commit', '-q', '-m', 'texts')
code, result = lumi('check', WORK, '--changed')
check(code == 0 and result['terms']['texts'] == 0, 'changed: nothing yet', str(result))
write('Sample.Texts.pas', SOURCE.replace("  SUnknown = '새 판으로';", "  SUnknown = '새 버전으로';\n  SNew = '첫 낱말';"))
write('New.pas', "unit New;\ninterface\nresourcestring\n  SNew = '낱말';\nimplementation\nend.\n")
code, result = lumi('check', WORK, '--changed')
check(code == 1 and found(result) == [('New.pas', 4, 11, 'error', '낱말'), ('Sample.Texts.pas', 11, 13, 'error', '낱말')],
      'changed: the changed line and the new file', str(found(result)))

# the words themselves
code, result = lumi('find', 'type')
check(code == 0 and result['terms']['glossary'][0]['use'] == '타입', 'find', str(result))

# another list to compare with
ENTRY = ('<termEntry id="{0}"><langSet xml:lang="en-US"><descripGrp><descrip type="definition">A &amp; b</descrip></descripGrp><ntig><termGrp>'
         '<term id="1">{0}</term></termGrp></ntig></langSet><langSet xml:lang="ko"><ntig><termGrp><term id="2">{1}</term>'
         '</termGrp></ntig></langSet></termEntry>')
write('list.tbx', '<?xml version="1.0"?><martif type="TBX"><text><body>' + ''.join(ENTRY.format(*pair) for pair in
      [('channel', '채널'), ('panel', '패널'), ('delete', '삭제'), ('channel', '채널')]) + '</body></text></martif>')
code, result = lumi('check', WORK, '--reference')
check(code == 1 and 'no reference list' in result['diagnostics'][0]['message'], 'reference: none yet')
code, result = lumi('import', WORK / 'list.tbx')
check(code == 0 and result['terms']['terms'] == 3, 'import', str(result))
code, result = lumi('find', '채널')
check(result['terms']['reference'] == [{'en': 'channel', 'ko': '채널', 'definition': 'A & b'}], 'find: the reference too', str(result))
write('data/lang/en/app.lang', 'Only.Here=The channel, delete\n')
write('data/lang/ko/app.lang', 'Only.Here=통로, 지우기\n')
code, result = lumi('check', WORK / 'data' / 'lang' / 'ko' / 'app.lang', '--reference')
check(code == 0 and [d['code'] for d in result['diagnostics']] == ['LUMI4101'] and '채널' in result['diagnostics'][0]['message'],
      'reference: a word taken over there and not here, a hint', str(result['diagnostics']))
code, result = lumi('import', WORK / 'New.pas')
check(code == 1, 'import: not a list')

# the platform's own
code, result = lumi('check', ROOT / 'source')
wrong = [f"{d['file']}({d['line']}) {d['message']}" for d in result['diagnostics'] if d['severity'] == 'error']
check(code == 0 and result['terms']['texts'] > 5000, "the platform's texts", '\n'.join(wrong[:20]))

print('TERMS OK' if not failures else f'TERMS FAILED: {failures}')
sys.exit(1 if failures else 0)
