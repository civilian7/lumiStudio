"""lumi phrases (Insight.Terms, LUMI4103): the shipped phrases are right, what check finds, the tones, a project's own phrases
over a domain's, a phrase as code.

Prints PHRASES OK, exit code 0, when every check passes."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
ROOT = Path(__file__).resolve().parent.parent
LUMI = Path(os.environ.get('LUMI_EXE', ROOT / 'bin' / 'lumi.exe'))
WORK = ROOT / 'out' / 'tests' / 'phrases-work'
failures = []


def check(ok, name, detail=''):
    print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and not ok else ''))
    if not ok:
        failures.append(name)


def lumi(*arguments, folder=WORK):
    run = subprocess.run([str(LUMI), 'phrases', *arguments, '--json'], capture_output=True, timeout=60, cwd=folder)
    return run.returncode, json.loads(run.stdout.decode('utf-8').strip().splitlines()[-1])


def texts(*arguments):
    return {p['id']: p for p in lumi('find', *arguments)[1]['phrases']['phrases']}


def project(**glossary):
    (WORK / 'terms.ko.json').write_text(json.dumps(glossary, ensure_ascii=False, indent=2), 'utf-8')


shutil.rmtree(WORK, ignore_errors=True)
WORK.mkdir(parents=True)

code, result = lumi('check')
check(code == 0 and result['phrases']['phrases'] > 80, 'the shipped phrases', str(result))
every = texts()
check(every['save.done']['domain'] == 'common' and every['stock.short']['domain'] == 'erp', 'domains')
check(every['delete.confirm']['text'] == '{name}{을|를} 삭제하시겠습니까?', 'formal without a project')
check(every['delete.confirm']['code'] == "JosaBind('{name}{을|를} 삭제하시겠습니까?', ['name', AName])", 'as code', every['delete.confirm']['code'])
check(every['delete.confirmMany']['code'] == "JosaBind('선택한 {count}건을 삭제하시겠습니까?', ['count', ACount])", 'a count as code')
check('delete.confirm' in texts('지우기') and set(texts('재고', '음수')) == {'stock.negativeConfirm'}, 'by its search words')

code, result = lumi('tone', 'friendly')
check(code == 0 and texts('delete.confirm')['delete.confirm']['text'] == '{name}{을|를} 삭제할까요?', 'the tone set', str(result))
lumi('tone', 'brief')
kept = json.loads((WORK / 'terms.ko.json').read_text('utf-8'))
check(kept == {'tone': 'brief', 'extends': 'lumi'}, 'the tone changed', str(kept))
check(lumi('tone', 'loud')[0] == 1, 'no such tone')

project(extends=['erp', 'lumi'], tone='friendly', phrases=[
    {'id': 'save.done', 'kind': 'info', 'ko': '보관되었습니다.', 'en': 'Kept.'}])
own = texts('save.done')['save.done']
check(own['text'] == '보관되었습니다.' and own['domain'] == '', "a project's own over the domain's", str(own))
check(lumi('check')[0] == 0, 'a right one of the project', str(lumi('check')[1]))

project(phrases=[
    {'id': 'b', 'kind': 'info', 'ko': '{name}이(가) 있습니다.', 'en': 'There is {file}.'},
    {'id': 'c', 'kind': 'info', 'ko': '삭제할까요?', 'en': 'Delete?', 'tones': {'friendly': '삭제하시겠습니까?'}},
    {'id': 'd', 'kind': 'note', 'ko': '저장되었습니다.'},
    {'id': 'd', 'kind': 'info', 'ko': '형을 고르십시오.', 'en': 'Choose the type.'}])  # lumi:ignore LUMI4100
code, result = lumi('check')
said = [d['message'] for d in result['diagnostics']]
for name, start in {'other values': 'b: "en"', 'a soft ending': 'c (formal)', 'a formal ending': 'c (friendly)',
                    'a kind': 'd: no such kind', 'no English': 'd: no "en"', 'an id twice': 'd: twice'}.items():
    check(code == 1 and any(m.startswith(start) for m in said), 'found: ' + name, str(said))
check(any('형' in m and m.startswith('d (formal)') for m in said), 'found: a word to avoid', str(said))

project(extends='nowhere')
check(lumi('find')[0] == 1, 'no such domain')
print('PHRASES ' + ('FAILED: ' + ', '.join(failures) if failures else 'OK'))
sys.exit(1 if failures else 0)
