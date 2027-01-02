"""lumi manual: the user's manual from a project's forms (docs/design/manual-generator.md). Run: python -I tests/run_manual.py

tests/manual is a small project of forms - one that extends another, a frame, a menu, actions, a tool bar, tabs, a control
without a name, values that must not leave (SECRET) - with its texts (docs/manual) and the Markdown they make (expected).
Each case works on a copy in out/tests/manual-run. Prints one line per check, MANUAL OK at the end."""

import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import zlib

sys.stdout.reconfigure(encoding='utf-8', errors='replace')

ROOT = Path(__file__).resolve().parent.parent
LUMI = ROOT / 'bin' / 'lumi.exe'
SOURCE = ROOT / 'tests' / 'manual'
WORK = ROOT / 'out' / 'tests' / 'manual-run'
FLAGS = 0x08000000 if os.name == 'nt' else 0
os.environ['PATH'] = str(ROOT / 'bin') + os.pathsep + os.environ.get('PATH', '')
failures = []
# everything lumi printed: no SECRET may be in it
printed = []


def check(ok, name, detail=''):
    print(('ok   ' if ok else 'FAIL ') + name + ('' if ok or not detail else f'  ({detail})'))
    if not ok:
        failures.append(name)


def lumi(*args, stdin=None):
    run = subprocess.run([str(LUMI), *map(str, args)], capture_output=True, input=stdin, timeout=600, creationflags=FLAGS)
    out = run.stdout.decode('utf-8', 'replace')
    printed.append(out + run.stderr.decode('utf-8', 'replace'))
    return run.returncode, out


def manual(*args, stdin=None, shots=False):
    """shots: the forms are drawn (section 11); else a manual is made without"""
    if isinstance(args[0], Path) and not shots:
        args = (*args, '--no-shots')
    code, out = lumi('manual', *args, '--json', stdin=stdin)
    lines = out.strip().splitlines()
    return code, json.loads(lines[-1]) if lines else {}


def fresh(name):
    """a copy of the project: its folder"""
    folder = WORK / name
    shutil.rmtree(folder, ignore_errors=True)
    shutil.copytree(SOURCE, folder, ignore=shutil.ignore_patterns('expected', 'out'))
    # the checkout's line ends are git's: every case starts from LF
    for file in folder.rglob('*'):
        if file.suffix in ('.md', '.form', '.pas'):
            file.write_bytes(file.read_bytes().replace(b'\r\n', b'\n'))
    return folder


def text_file(folder, form='TMainForm'):
    return folder / 'docs' / 'manual' / 'ko' / (form + '.md')


def lock(folder):
    file = folder / 'docs' / 'manual' / 'manual.lock.json'
    return json.loads(file.read_text(encoding='utf-8'))['texts'] if file.exists() else {}


def edit(file, old, new):
    data = file.read_bytes().decode('utf-8')
    assert data.count(old) == 1, (file, old, data.count(old))
    file.write_bytes(data.replace(old, new).encode('utf-8'))


def hashes(folder, *skip):
    return {str(file.relative_to(folder)): hashlib.sha256(file.read_bytes()).hexdigest()
            for file in sorted(folder.rglob('*')) if file.is_file() and file.name not in skip}


def page(folder, name='TMainForm'):
    return (folder / 'out' / 'manual' / 'ko' / (name + '.md')).read_text(encoding='utf-8')


def pixels(file):
    """a PNG's size and its rows as bytes, 8 bits a channel, not interlaced"""
    data = file.read_bytes()
    assert data[:8] == b'\x89PNG\r\n\x1a\n', file
    at, packed = 8, b''
    while at < len(data):
        size, kind = struct.unpack('>I4s', data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if kind == b'IHDR':
            width, height, depth, colour, _, _, interlace = struct.unpack('>IIBBBBB', body)
            assert depth == 8 and interlace == 0 and colour in (2, 6), (depth, colour, interlace)
            step = 3 if colour == 2 else 4
        elif kind == b'IDAT':
            packed += body
        at += size + 12
    raw, rows, above = zlib.decompress(packed), [], bytes(width * step)
    for y in range(height):
        start = y * (width * step + 1)
        rule, row = raw[start], bytearray(raw[start + 1:start + 1 + width * step])
        for x in range(len(row)):
            left, up, corner = row[x - step] if x >= step else 0, above[x], above[x - step] if x >= step else 0
            if rule == 1:
                row[x] = (row[x] + left) & 255
            elif rule == 2:
                row[x] = (row[x] + up) & 255
            elif rule == 3:
                row[x] = (row[x] + (left + up) // 2) & 255
            elif rule == 4:
                guess = left + up - corner
                near = min((abs(guess - left), 0, left), (abs(guess - up), 1, up), (abs(guess - corner), 2, corner))[2]
                row[x] = (row[x] + near) & 255
        rows.append(bytes(row))
        above = row
    return width, height, step, rows


def colours(picture, left, top, width, height):
    """the colours in a part of a picture"""
    _, _, step, rows = picture
    return {row[x * step:x * step + 3] for row in rows[top:top + height] for x in range(left, left + width)}


def codes(result):
    return [d['code'] for d in result['diagnostics']]


def of_code(result, code):
    return [d for d in result['diagnostics'] if d['code'] == code]


def set_texts(folder, *items):
    code, result = manual('set', folder, '--lang=ko', stdin=json.dumps(items, ensure_ascii=False).encode('utf-8'))
    return code, result.get('results', []), result


def manual_hash(folder, key):
    """the hash a text has now ('' none): what set answers in a conflict"""
    answer = set_texts(folder, {'key': key, 'text': '?', 'base': 'none'})[1][0]
    return answer['text']


# 1. the pages
folder = fresh('pages')
code, result = manual(folder)
check(code == 0 and result['ok'], 'pages: made', str(result))
made = {file.name: file.read_text(encoding='utf-8') for file in (folder / 'out' / 'manual' / 'ko').glob('*.md')}
expected = {file.name: file.read_text(encoding='utf-8') for file in (SOURCE / 'expected' / 'ko').glob('*.md')}
check(sorted(made) == sorted(expected), 'pages: the files', str(sorted(made)))
for name in sorted(expected):
    check(made.get(name) == expected[name], 'pages: ' + name, made.get(name, ''))
check(result['manual']['pages'] == 4 and result['manual']['missing'] == 15 and result['manual']['stale'] == 0 and
      result['manual']['orphans'] == 0, 'pages: the counts', str(result['manual']))
before = hashes(folder)
times = {file: file.stat().st_mtime_ns for file in folder.rglob('*') if file.is_file()}
manual(folder)
check(hashes(folder) == before, 'again: the same bytes')
check({file: file.stat().st_mtime_ns for file in folder.rglob('*') if file.is_file()} == times, 'again: nothing written')

# a picture for a form: its line in the page; a page of a form that is gone goes
(folder / 'docs' / 'manual' / 'images').mkdir()
(folder / 'docs' / 'manual' / 'images' / 'TMainForm.png').write_bytes(b'\x89PNG picture')
(folder / 'out' / 'manual' / 'ko' / 'TOldForm.md').write_text('old', encoding='utf-8')
manual(folder)
check('인쇄합니다.\n\n![주문 관리](../images/TMainForm.png)\n\n| 항목' in page(folder) and
      (folder / 'out' / 'manual' / 'images' / 'TMainForm.png').read_bytes() == b'\x89PNG picture', 'picture: in the page and copied')
check(not (folder / 'out' / 'manual' / 'ko' / 'TOldForm.md').exists(), 'pages: a page without its form is deleted')

# 2. facts
code, out = lumi('manual', 'facts', folder)
facts = {form['key']: form for form in json.loads(out)['forms']}
items = {item['key']: item for item in facts['TMainForm']['items']}
check(code == 0 and list(facts) == ['TDataUnitModule', 'TMainForm', 'TAddressFrame', 'TBaseForm'],
      'facts: the forms in CreateForm order', str(list(facts)))
check(facts['TDataUnitModule']['kind'] == 'dataModule' and facts['TAddressFrame']['kind'] == 'frame', 'facts: what has no page')
check([items[key].get('labelFrom') for key in ('OkButton', 'CodeEdit', 'PasswordEdit', 'Address.StreetEdit', 'NoteMemo')] ==
      ['caption', 'position', 'focusControl', 'placeholder', 'hint'], 'facts: where a name comes from')
check(items['NamelessEdit']['label'] == '' and items['HiddenButton']['hidden'] and items['CodeEdit']['readOnly'] and
      items['StateCombo']['items'] == ['접수', '배송', '완료'], 'facts: no name, hidden, read-only, a list')
check((items['OkButton']['handlerFile'], items['OkButton']['handler']) == ('BaseUnit.pas', 'OkClick') and
      'TBaseForm.OkClick' in (folder / 'BaseUnit.pas').read_text(encoding='utf-8').splitlines()[items['OkButton']['handlerLine'] - 1],
      "facts: an inherited button's handler")
check(items['OrderGrid.OrderNo']['description'] == '주문을 받은 순서대로 매긴 번호' and items['ActOpen']['shortcut'] == 'Ctrl+O',
      "facts: a field's description, an action's shortcut")
check('open' not in str([key for key in items if key.startswith('Tools.')]), "facts: an action's tool button has no key of its own")
code, out = lumi('manual', 'facts', folder, '--missing', '--form=TMainForm')
missing = json.loads(out)['forms']
check(len(missing) == 1 and all(item['text']['ko'] == 'missing' for item in missing[0]['items']), 'facts: --missing, --form')

# 3. preservation: five manuals of a form whose controls are renamed, deleted and added leave every text and picture
folder = fresh('preserve')
(folder / 'docs' / 'manual' / 'images').mkdir()
(folder / 'docs' / 'manual' / 'images' / 'TMainForm.png').write_bytes(b'\x89PNG picture')
manual(folder)
edit(text_file(folder), '## 주문 고치기', '## 주문 고치기 ')
before = hashes(folder / 'docs' / 'manual', 'manual.lock.json')
form = folder / 'MainUnit.form'
changes = [('  CodeEdit: TEdit {', '  OrderCodeEdit: TEdit {'),
           ('  StateCombo: TComboBox {', '  StatusCombo: TComboBox {'),
           ('  MailCheck: TCheckBox {\n    Bounds = (540, 80, 120, 24)\n    Caption = "메일로 알림"\n  }\n', ''),
           ('  AddressGroup: TGroupBox {', '  NewButton: TButton {\n    Bounds = (0, 0, 9, 9)\n    Caption = "새 단추"\n  }\n  AddressGroup: TGroupBox {'),
           ('form MainForm: TMainForm', 'form OrderForm: TOrderForm')]
for old, new in changes:
    edit(form, old, new)
    code, result = manual(folder)
    check(code == 0, 'preserve: made after ' + (new.strip().splitlines() or ['a deletion'])[0])
check(hashes(folder / 'docs' / 'manual', 'manual.lock.json') == before, 'preserve: every text and picture is as it was')
orphans = of_code(result, 'LUMI0060')
check(len(orphans) == 1 and orphans[0].get('fix') == {'renameKey': 'TOrderForm', 'key': 'TMainForm'},
      "preserve: the form's new class is told", str(orphans))
code, result = manual('rename', folder, 'TMainForm', 'TOrderForm')
keys = [key for key in lock(folder) if key.startswith('ko/TMainForm')]
check(code == 0 and text_file(folder).read_bytes().startswith(b'# `TOrderForm`\n') and not keys and 'ko/TOrderForm.ActOpen' in lock(folder),
      "rename: a form's class", str(result))
orphans = of_code(manual('check', folder)[1], 'LUMI0060')
check([d['fix']['renameKey'] for d in orphans] == ['TOrderForm.OrderCodeEdit', 'TOrderForm.StatusCombo'],
      'rename: then its controls are told', str(orphans))

# 4. the lock (design 6.3)
folder = fresh('lock')
check(lock(folder) == {}, 'lock: none yet')
manual(folder)
first = lock(folder)
check(first['ko/TMainForm.CodeEdit']['facts'] == {'kind': 'input', 'label': '주문 번호', 'readOnly': True}, 'lock: a new line has the facts')
manual(folder)
check(lock(folder) == first, 'lock: the same text and facts stay')
edit(folder / 'MainUnit.form', 'Caption = "주문 번호"', 'Caption = "접수 번호"')
code, result = manual(folder)
stale = of_code(result, 'LUMI0061')
line = text_file(folder).read_text(encoding='utf-8').splitlines().index('## `CodeEdit`') + 1
check(len(stale) == 1 and stale[0]['line'] == line and
      stale[0]['message'] == 'CodeEdit changed since its text was written: label "주문 번호" -> "접수 번호"', 'lock: a changed target is told', str(stale))
check(lock(folder) == first and '| 접수 번호 | 입력란 |  | 주문을 가리키는 번호입니다. |' in page(folder), 'lock: it stays, the text is shown')
check(len(of_code(manual('check', folder)[1], 'LUMI0061')) == 1, 'lock: told until something is done')
edit(text_file(folder), '주문을 가리키는 번호입니다.', '접수할 때 받은 번호입니다.')
code, result = manual(folder)
check(not of_code(result, 'LUMI0061') and lock(folder)['ko/TMainForm.CodeEdit']['facts']['label'] == '접수 번호', 'lock: an edited text takes the facts of now')
edit(folder / 'MainUnit.form', '  CodeEdit: TEdit {', '  ReceiptEdit: TEdit {')
kept = lock(folder)
code, result = manual(folder)
orphans = of_code(result, 'LUMI0060')
check(len(orphans) == 1 and orphans[0]['message'] == 'no CodeEdit in TMainForm; its text is left out (renamed to ReceiptEdit?)' and
      orphans[0]['fix'] == {'renameKey': 'TMainForm.ReceiptEdit', 'key': 'TMainForm.CodeEdit'}, 'lock: a text without its target, and its new name', str(orphans))
check(lock(folder) == kept and '접수할 때 받은 번호' in text_file(folder).read_text(encoding='utf-8') and '접수할 때' not in page(folder),
      'lock: text and line are kept, the page has it not')
code, result = manual('rename', folder, 'TMainForm.CodeEdit', 'TMainForm.ReceiptEdit')
check(code == 0 and result['manual'] == {'headings': 1} and '## `ReceiptEdit`' in text_file(folder).read_text(encoding='utf-8') and
      'ko/TMainForm.ReceiptEdit' in lock(folder) and 'ko/TMainForm.CodeEdit' not in lock(folder), 'rename: heading and lock line', str(result))
check(not of_code(manual('check', folder)[1], 'LUMI0060'), 'rename: nothing without a target')
edit(text_file(folder), '## `ActOpen`\n\n저장해 둔 주문 파일을 엽니다.\n\n', '')
manual(folder)
check('ko/TMainForm.ActOpen' not in lock(folder), "lock: a deleted text's line goes")

# a check writes nothing; a broken lock stops the manual and is not written over
folder = fresh('broken')
before = hashes(folder)
manual('check', folder)
check(hashes(folder) == before, 'check: writes nothing')
broken = folder / 'docs' / 'manual' / 'manual.lock.json'
broken.write_text('{"format":1,"texts":{\n<<<<<<< ours\n}}', encoding='utf-8')
before = hashes(folder)
code, result = manual(folder)
check(code == 1 and [(d['line'], d['severity']) for d in of_code(result, 'LUMI0065')] == [(2, 'error')] and hashes(folder) == before,
      'lock: a broken one stops the manual', str(result['diagnostics']))
code, results, result = set_texts(folder, {'key': 'TMainForm.MailCheck', 'text': '글'})
check(code == 1 and hashes(folder) == before, 'lock: a broken one stops set')
broken.unlink()
text_file(folder).write_bytes('# `TMainForm`\n'.encode('cp949') + b'\xc1\xd6')
code, result = manual(folder)
check(code == 1 and of_code(result, 'LUMI0065') and not (folder / 'out').exists(), 'texts: not UTF-8 is an error')

# 5. set
folder = fresh('set')
manual(folder)
original = text_file(folder).read_bytes()
code, results, _ = set_texts(folder, {'key': 'TMainForm.MailCheck', 'text': '주문이 바뀌면 메일을 보냅니다.\r\n\r\n### 보내는 때\r\n\r\n바로', 'source': 'ai'})
added = '## `MailCheck`\n\n주문이 바뀌면 메일을 보냅니다.\n\n### 보내는 때\n\n바로\n\n'
check(code == 0 and results[0]['status'] == 'written' and
      text_file(folder).read_bytes().decode() == original.decode().replace('## 주문 고치기', added + '## 주문 고치기'),
      'set: a new section before the first of its own, the rest untouched', str(results))
entry = lock(folder)['ko/TMainForm.MailCheck']
check((entry['source'], entry['state'], entry['text']) == ('ai', 'draft', results[0]['text']), "set: an AI's text is a draft", str(entry))
check(manual(folder)[1]['manual']['drafts'] == 1 and '### 메일로 알림\n\n주문이 바뀌면' in page(folder), 'set: in the page, counted as a draft')
now = text_file(folder).read_bytes()
code, results, _ = set_texts(folder, {'key': 'TMainForm.MailCheck', 'text': '다른 글'})
check(code == 1 and results[0]['status'] == 'conflict' and results[0]['text'] == entry['text'] and text_file(folder).read_bytes() == now,
      'set: no base writes only where there is no text', str(results))
code, results, _ = set_texts(folder, {'key': 'TMainForm.MailCheck', 'text': '다른 글', 'base': '0123456789abcdef'})
check(code == 1 and results[0]['status'] == 'conflict' and results[0]['current'].startswith('주문이 바뀌면') and text_file(folder).read_bytes() == now,
      'set: another base is a conflict')
code, results, _ = set_texts(folder, {'key': 'TMainForm.MailCheck', 'text': '다른 글', 'base': entry['text'], 'source': 'human', 'label': '메일 알림'})
check(code == 0 and '## `MailCheck` 메일 알림\n\n다른 글\n\n## 주문 고치기' in text_file(folder).read_text(encoding='utf-8') and
      lock(folder)['ko/TMainForm.MailCheck']['state'] == 'reviewed', 'set: its base writes over it', str(results))
now = hashes(folder)
code, results, _ = set_texts(folder, {'key': 'TMainForm.NoSuch', 'text': '글'}, {'key': 'TMainForm.ActPrint', 'text': '글\n\n## 절\n\n글'},
                             {'key': 'TMainForm.ActPrint', 'text': '# 제목'}, {'key': 'TMainForm.ActPrint', 'text': '  \n'},
                             {'key': 'TMainForm.ActPrint', 'text': '```\n글'})
check(code == 1 and [r['status'] for r in results] == ['unknown', 'invalid', 'invalid', 'invalid', 'invalid'] and hashes(folder) == now,
      'set: an unknown key, a heading, nothing, an open code block', str(results))
code, results, _ = set_texts(folder, {'key': 'TMainForm.ActPrint', 'text': '글\n\n```\n## 코드\n```'})
check(code == 0 and results[0]['status'] == 'written' and '## 코드' in text_file(folder).read_text(encoding='utf-8'), 'set: ## in a code block is a text')
hash_of_print = lock(folder)['ko/TMainForm.ActPrint']['text']
code, result = manual('accept', folder, 'TMainForm.ActPrint')
entry = lock(folder)['ko/TMainForm.ActPrint']
check(code == 0 and result['manual'] == {'accepted': 1} and (entry['state'], entry['text']) == ('reviewed', hash_of_print), 'accept: a draft is reviewed', str(result))
edit(folder / 'MainUnit.form', 'Caption = "인쇄"', 'Caption = "출력"')
stale = len(of_code(manual('check', folder)[1], 'LUMI0061'))
manual('accept', folder, 'TMainForm.ActPrint')
check(stale == 1 and not of_code(manual('check', folder)[1], 'LUMI0061'), 'accept: a changed target too')
code, result = manual('accept', folder, 'TMainForm.ActAbout')
check(code == 1, 'accept: no text is an error')
texts = folder / 'texts.json'
texts.write_text(json.dumps([{'key': 'TDataUnitModule.GridMenu.FirstClick', 'text': '첫 주문으로 갑니다.'}]), encoding='utf-8-sig')
code, result = manual('set', folder, '--file=' + str(texts))
check(code == 0 and text_file(folder, 'TDataUnitModule').read_bytes().decode() ==
      '# `TDataUnitModule`\n\n## `GridMenu.FirstClick`\n\n첫 주문으로 갑니다.\n', 'set: a new file, --file', str(result))

# CRLF and a BOM stay, to the byte
folder = fresh('crlf')
crlf = b'\xef\xbb\xbf' + text_file(folder).read_bytes().replace(b'\n', b'\r\n')
text_file(folder).write_bytes(crlf)
manual(folder)
hash_of_code = lock(folder)['ko/TMainForm.CodeEdit']['text']
check(page(folder) == expected['TMainForm.md'] and hash_of_code == first['ko/TMainForm.CodeEdit']['text'], 'CRLF: the same page and hash')
code, results, _ = set_texts(folder, {'key': 'TMainForm.CodeEdit', 'text': '한 줄\n두 줄', 'base': hash_of_code},
                             {'key': 'TMainForm.MailCheck', 'text': '메일'})
wanted = crlf.decode('utf-8').replace('주문을 가리키는 번호입니다.', '한 줄\r\n두 줄').replace('## 주문 고치기', '## `MailCheck`\r\n\r\n메일\r\n\r\n## 주문 고치기')
check(code == 0 and text_file(folder).read_bytes() == wanted.encode('utf-8'), 'CRLF: set keeps the line ends and the BOM')

# 6. page, and what is wrong with the texts
folder = fresh('checks')
code, result = manual('page', folder, 'TMainForm')
text = text_file(folder).read_text(encoding='utf-8')
check(code == 0 and Path(result['manual']['file']) == text_file(folder) and '## `Tools.refresh`\n\n' in text and
      text.count('## `CodeEdit`') == 1 and text.index('## `MailCheck`') < text.index('## 주문 고치기'), 'page: the empty sections', str(result))
manual(folder)
check(page(folder) == expected['TMainForm.md'], 'page: an empty section is no text')
again = text_file(folder).read_bytes()
manual('page', folder, 'TMainForm')
check(text_file(folder).read_bytes() == again, 'page: again adds nothing')
code, result = manual('page', folder, 'TNoForm')
check(code == 1, 'page: no such form')
text_file(folder).write_bytes(('위의 글\n\n' + text + '\n## `CodeEdit`\n\n둘째 글\n').encode('utf-8'))
result = manual('check', folder)[1]
check(len(of_code(result, 'LUMI0064')) == 1 and len(of_code(result, 'LUMI0065')) == 1, 'check: a second text, a text above the heading', str(codes(result)))

# a form with a syntax error is told without its text, and its texts are not without a target
folder = fresh('syntax')
edit(folder / 'MainUnit.form', 'Text = "SECRET-text"', 'Text = SECRET-broken "SECRET-text"')
code, result = manual(folder)
broken = of_code(result, 'LUMI0065')
check(code == 0 and len(broken) == 1 and broken[0]['severity'] == 'warning' and not of_code(result, 'LUMI0060'), 'a form with a syntax error', str(result['diagnostics']))

# 7. the project's settings, languages
folder = fresh('settings')
(folder / 'manual.lumiproj').write_text(json.dumps({'main': 'ManualApp.fpr', 'manual': {
    'languages': ['ko', 'fr'], 'exclude': ['TBaseForm'], 'order': ['TMainForm'], 'requireText': True}}), encoding='utf-8')
(folder / 'docs' / 'manual' / 'fr').mkdir()
(folder / 'docs' / 'manual' / 'fr' / 'words.json').write_text('{"item":"Élément"}', encoding='utf-8')
code, result = manual(folder)
french = (folder / 'out' / 'manual' / 'fr' / 'TMainForm.md').read_text(encoding='utf-8')
check(code == 0 and '| Élément | Kind |' in french and not (folder / 'out' / 'manual' / 'ko' / 'TBaseForm.md').exists() and
      {d['severity'] for d in of_code(result, 'LUMI0062')} == {'warning'}, 'settings: languages, words, exclude, requireText', str(result['diagnostics']))
(folder / 'docs' / 'manual' / 'fr' / 'words.json').write_text('[', encoding='utf-8')
code, result = manual(folder)
check(code == 1 and of_code(result, 'LUMI0065'), 'settings: a broken word file')
check(lumi('manual', 'nofolder')[0] == 2 and lumi('manual', folder, '--nothing')[0] == 2, 'usage: exit code 2')

# 8. lumi build looks at the texts and writes none of them
folder = fresh('build')
manual(folder)
edit(folder / 'MainUnit.form', 'Caption = "주문 번호"', 'Caption = "접수 번호"')
edit(text_file(folder), '## `ActOpen`', '## `ActOpened`')
before = hashes(folder / 'docs')
code, out = lumi('build', folder, '--json')
result = json.loads(out.strip().splitlines()[-1])
check(code == 0 and sorted(c for c in codes(result) if c.startswith('LUMI006')) == ['LUMI0060', 'LUMI0061'] and hashes(folder / 'docs') == before,
      'build: the texts are checked, not written', str(result.get('diagnostics')))
# a link to a page that is there only in the manual made is no broken link; one to a page nobody makes is
folder = fresh('links')
start = folder / 'docs' / 'manual' / 'ko' / '10-start.md'
(folder / 'docs' / 'manual' / 'ko' / 'TBaseForm.md').unlink()
first_line = len(start.read_text(encoding='utf-8').splitlines()) + 1
start.write_bytes(start.read_bytes() + '''[a](shortcuts.md) [b](index.md) [c](TBaseForm.md#top) [d](TMainForm.md)
[e](TNoForm.md)
[f](../en/TBaseForm.md)
'''.encode('utf-8'))
(folder / 'docs' / 'other.md').write_text('[a](manual/ko/TBaseForm.md)\n', encoding='utf-8')
code, out = lumi('build', folder, '--json')
told = of_code(json.loads(out.strip().splitlines()[-1]), 'LUMI0050')
check([(d['line'], d['message'].split(': ')[1]) for d in told if d['file'].endswith('10-start.md')] ==
      [(first_line + 1, 'TNoForm.md'), (first_line + 2, '../en/TBaseForm.md')],
      'links: a page the manual makes is there, others are not', str(told))
check(len([d for d in told if d['file'].endswith('other.md')]) == 1, "links: a document outside the manual's texts is not published with it", str(told))

# the schema a build leaves says the same of the forms as their sources do
check((folder / 'out' / 'debug' / 'formschema.json').exists(), 'build: leaves the schema')
code, out = lumi('manual', 'facts', folder)
shutil.rmtree(folder / 'out')
check(json.loads(out) == json.loads(lumi('manual', 'facts', folder)[1]), 'facts: the same with a build and without')

# 9. HTML beside the program: data/manual
folder = fresh('html')
pictures = folder / 'docs' / 'manual' / 'images'
pictures.mkdir()
(pictures / 'TMainForm.png').write_bytes(b'\x89PNG picture')
start = folder / 'docs' / 'manual' / 'ko' / '10-start.md'
start.write_bytes(start.read_bytes() + '[주문](TMainForm.md#savebutton) <b>x</b> [나쁜](javascript:alert)\n'.encode('utf-8'))
code, result = manual(folder)
html = folder / 'out' / 'debug' / 'data' / 'manual'
names = sorted(file.relative_to(html).as_posix() for file in html.rglob('*') if file.is_file())
check(code == 0 and names == ['_files.json', 'images/TMainForm.png', 'ko/10-start.html', 'ko/TBaseForm.html', 'ko/TMainForm.html',
                              'ko/_forms.json', 'ko/index.html', 'ko/shortcuts.html'], 'html: the files', str(names))
check(Path(result['manual']['html']) == html and Path(result['manual']['index']) == html / 'ko' / 'index.html', 'html: the answer',
      str(result['manual']))
main = (html / 'ko' / 'TMainForm.html').read_text(encoding='utf-8')
check(main.startswith('<!DOCTYPE html>\n<html lang="ko">') and '<title>주문 관리 - 매뉴얼 시험</title>' in main and
      '<meta charset="utf-8">' in main and '<table>' in main and '<img src="../images/TMainForm.png"' in main and
      '<a href="index.html">' in main and 'src="http' not in main and '<script' not in main, 'html: a page', main[:600])
check('.md"' not in main and '.md#' not in main, 'html: links go to the HTML pages')
first = (html / 'ko' / '10-start.html').read_text(encoding='utf-8')
check('<a href="TMainForm.html#savebutton">주문</a>' in first and '&lt;b&gt;x&lt;/b&gt;' in first and 'javascript:' not in first,
      "html: a text's own markup is text, its link safe", first[-400:])
check(json.loads((html / 'ko' / '_forms.json').read_text(encoding='utf-8')) == {'TBaseForm': 'TBaseForm', 'TMainForm': 'TMainForm'},
      'html: _forms.json')
listed = json.loads((html / '_files.json').read_text(encoding='utf-8'))
check(listed['format'] == 1 and sorted(listed['files']) == [n for n in names if n != '_files.json'], 'html: _files.json', str(listed))
before = hashes(folder)
times = {file: file.stat().st_mtime_ns for file in folder.rglob('*') if file.is_file()}
manual(folder)
check(hashes(folder) == before and {file: file.stat().st_mtime_ns for file in folder.rglob('*') if file.is_file()} == times,
      'html: nothing written again')

# what is not ours stays: a file of the program's, a page made by hand under a page's name, what a changed list names
(html / 'ko' / 'extra.html').write_text('by hand', encoding='utf-8')
(folder / 'out' / 'debug' / 'data' / 'program.txt').write_text('program', encoding='utf-8')
files = json.loads((html / '_files.json').read_text(encoding='utf-8'))
files['files'] = [n for n in files['files'] if n != 'ko/shortcuts.html'] + ['../program.txt', 'ko/../../program.txt', '/x', 'C:/x', 'ko/TOld.html']
(html / '_files.json').write_text(json.dumps(files), encoding='utf-8')
(html / 'ko' / 'TOld.html').write_text('an old page', encoding='utf-8')
(html / 'ko' / 'shortcuts.html').write_text('by hand', encoding='utf-8')
code, result = manual(folder)
check((html / 'ko' / 'extra.html').read_text() == 'by hand' and (folder / 'out' / 'debug' / 'data' / 'program.txt').exists(),
      "html: others' files stay")
check(not (html / 'ko' / 'TOld.html').exists(), 'html: a page not made any more goes')
check(code == 0 and [Path(d['file']).name for d in of_code(result, 'LUMI0067')] == ['shortcuts.html'] and
      (html / 'ko' / 'shortcuts.html').read_text() == 'by hand', 'html: a page made by hand stays (LUMI0067)', str(result))
# a program's folder made again without its list: our pages are known by their mark
(html / 'ko' / 'shortcuts.html').unlink()
(html / '_files.json').unlink()
edit(text_file(folder), '# `TMainForm`', '# `TMainForm` 다른 제목')
code, result = manual(folder)
check(code == 0 and not of_code(result, 'LUMI0067') and '다른 제목' in (html / 'ko' / 'TMainForm.html').read_text(encoding='utf-8'),
      'html: made again without the list', str(result))

# a part of the manual: the rest stays, and stays known
before = hashes(html)
edit(text_file(folder), '다른 제목', '새 제목')
manual(folder, '--form=TMainForm')
after = hashes(html)
check([name for name in before if before[name] != after.get(name)] != [] and set(before) == set(after) and
      before[str(Path('ko/TBaseForm.html'))] == after[str(Path('ko/TBaseForm.html'))], 'html: one form', str(after))
check('ko/TBaseForm.html' in json.loads((html / '_files.json').read_text(encoding='utf-8'))['files'], 'html: one form, the list whole')
code, result = manual(folder, '--lang=en')
check((html / 'en' / 'index.html').exists() and (html / 'ko' / 'index.html').exists(), 'html: another language beside it')
code, result = manual(folder)
check(not (html / 'en').exists() and (html / 'ko' / 'index.html').exists(), 'html: a language not made any more goes')

folder = fresh('no-html')
code, result = manual(folder, '--no-html')
check(code == 0 and not (folder / 'out' / 'debug' / 'data').exists() and Path(result['manual']['index']) == folder / 'out' / 'manual' / 'ko' / 'index.md',
      'html: not with --no-html', str(result['manual']))
project = json.loads((folder / 'manual.lumiproj').read_text(encoding='utf-8'))
project['outputDir'] = 'bin\\$(CONFIG)'
(folder / 'manual.lumiproj').write_text(json.dumps(project, ensure_ascii=False), encoding='utf-8')
code, result = manual(folder)
made = Path(result['manual']['html'])
check(made.parts[-2:] == ('data', 'manual') and folder / 'bin' in made.parents and (made / 'ko' / 'index.html').exists(),
      "html: beside the program, wherever that is", str(made))

# 10. the package has the manual, and only the HTML; the sources stay as they are
folder = fresh('package')
(folder / 'out' / 'manual').mkdir(parents=True)
(folder / 'out' / 'manual' / 'notes.txt').write_text('mine', encoding='utf-8')
set_texts(folder, {'key': 'TMainForm.CodeEdit', 'text': '패키지에 담기는 글', 'base': manual_hash(folder, 'TMainForm.CodeEdit')})
sources = hashes(folder / 'docs')
code, out = lumi('package', folder, '--json')
report = json.loads([line for line in out.splitlines() if line.startswith('{')][-1])
if any('Inno Setup' in d['message'] for d in report['diagnostics']) and not report['ok']:
    print('skip package: no Inno Setup')
else:
    check(code == 0 and report['ok'], 'package: made', out[-600:])
    dist = Path(report['package']['dist'])
    packed = sorted(file.relative_to(dist).as_posix() for file in dist.rglob('*') if file.is_file())
    check('data/manual/ko/index.html' in packed and '패키지에 담기는 글' in (dist / 'data/manual/ko/TMainForm.html').read_text(encoding='utf-8'),
          'package: data/manual', str(packed))
    check('data/manual/images/TMainForm.png' in packed and not [name for name in packed if 'request.json' in name],
          'package: the pictures, not what they were drawn with', str(packed))
    check(not [name for name in packed if name.startswith('manual/') or name.endswith('.md') or 'notes.txt' in name],
          'package: nothing of out/manual', str(packed))
    check(hashes(folder / 'docs') == sources, 'package: the texts and the lock stay as they are')

# 11. the forms' pictures (lumidesign shot)
folder = fresh('shots')
sources = hashes(folder, 'manual.lock.json')
code, result = manual(folder, shots=True)
check(code == 0 and not of_code(result, 'LUMI0066'), 'shots: made', str(result))
made = folder / 'out' / 'manual' / 'images'
html = folder / 'out' / 'debug' / 'data' / 'manual'
check(sorted(file.name for file in made.iterdir()) == ['TBaseForm.png', 'TMainForm.png'] and
      hashes(made) == hashes(html / 'images'), 'shots: a picture of each form with a page', str(hashes(made)))
check({name: value for name, value in hashes(folder, 'manual.lock.json').items() if not name.startswith('out')} == sources, 'shots: the sources stay')
main = pixels(made / 'TMainForm.png')
check(main[:2] == (700, 560), 'shots: the size the form file gives', str(main[:2]))
check(len(colours(main, 0, 0, 700, 560)) > 20, 'shots: something is on it')
# places of TMainForm: a button of the base form (its text from this one), the frame's edits, the grid's titles, the menu
places = {'an inherited button': (400, 440, 80, 28), 'a frame': (24, 144, 300, 60), 'a grid': (16, 330, 660, 30), 'a menu': (0, 0, 200, 24)}
empty = [name for name, place in places.items() if len(colours(main, *place)) < 3]
check(not empty, 'shots: everything is on it', str(empty))
corner = colours(main, 690, 550, 1, 1).pop()
check(min(corner) > 200, 'shots: in the light scheme', str(corner))
check('![주문 관리](../images/TMainForm.png)' in page(folder) and
      '<img src="../images/TMainForm.png" alt="주문 관리"' in (html / 'ko' / 'TMainForm.html').read_text(encoding='utf-8'),
      'shots: in the pages, with the form\'s name')
listed = json.loads((html / '_files.json').read_text(encoding='utf-8'))['files']
check('images/TBaseForm.png' in listed and 'images/TMainForm.png' in listed, 'shots: in _files.json', str(listed))
request = folder / 'out' / 'shot' / 'request.json'
check([file.name for file in request.parent.iterdir()] == ['request.json'], 'shots: only the request stays')
text = request.read_text(encoding='utf-8')
check('저장(&S)' in text and 'SECRET' not in text and 'OnClick' not in text and 'TRestConnection' not in text and '접수' in text,
      'shots: the request has what is on the screen only', text)
check(json.loads(text)['title'] == json.loads((folder / 'manual.lumiproj').read_text(encoding='utf-8')).get('title', 'ManualApp'),
      "shots: drawn under the program's title")
before = hashes(folder)
times = {file: file.stat().st_mtime_ns for file in folder.rglob('*') if file.is_file()}
manual(folder, shots=True)
check(hashes(folder) == before, 'shots: the same bytes again')
check({file: file.stat().st_mtime_ns for file in folder.rglob('*') if file.is_file()} == times, 'shots: nothing written again')

# what a value or an event says changes no picture
edit(folder / 'MainUnit.form', 'Text = "SECRET-text"', 'Text = "SECRET-another"')
manual(folder, shots=True)
check(hashes(made) == hashes(html / 'images') and hashes(folder / 'out') == {name[4:]: value for name, value in before.items() if name.startswith('out')},
      "shots: a control's text is not in the picture")

# one form of them, one language of them: the other pictures stay
manual(folder, '--form=TBaseForm', shots=True)
manual(folder, '--lang=en', '--no-shots')
check(sorted(file.name for file in made.iterdir()) == sorted(file.name for file in (html / 'images').iterdir()) == ['TBaseForm.png', 'TMainForm.png'],
      'shots: a part of the manual leaves the others')

# the author's own picture is shown, not written, and none is drawn; it goes again: the form is drawn
own = folder / 'docs' / 'manual' / 'images'
own.mkdir()
(own / 'TMainForm.png').write_bytes(b'\x89PNG own')
code, result = manual(folder, shots=True)
check(code == 0 and (own / 'TMainForm.png').read_bytes() == b'\x89PNG own' and [file.name for file in own.iterdir()] == ['TMainForm.png'] and
      (made / 'TMainForm.png').read_bytes() == (html / 'images' / 'TMainForm.png').read_bytes() == b'\x89PNG own' and
      '"TMainForm"' not in request.read_text(encoding='utf-8'), "shots: the author's own picture", str(result))
shutil.rmtree(own)
manual(folder, shots=True)
check(hashes(made)['TMainForm.png'] == before[str(Path('out/manual/images/TMainForm.png'))], 'shots: without it the form is drawn')

# a form that is gone, and no pictures any more
for name in ('BaseUnit.form', 'MainUnit.form'):
    edit(folder / name, 'TBaseForm', 'TFirstForm')
edit(folder / 'BaseUnit.pas', 'TBaseForm = class', 'TFirstForm = class')
manual(folder, shots=True)
check(sorted(file.name for file in made.iterdir()) == sorted(file.name for file in (html / 'images').iterdir()) == ['TFirstForm.png', 'TMainForm.png'],
      'shots: the picture of a form that is gone goes', str(list(made.iterdir())))
manual(folder)
check(not list(made.iterdir()) and not list(html.glob('images/*')) and '../images/' not in page(folder), 'shots: --no-shots takes them away')
project = json.loads((folder / 'manual.lumiproj').read_text(encoding='utf-8'))
project['manual'] = {'screenshots': False}
(folder / 'manual.lumiproj').write_text(json.dumps(project, ensure_ascii=False), encoding='utf-8')
manual(folder, shots=True)
check(not list(made.iterdir()), 'shots: not with "screenshots": false')

# what cannot be drawn is told, at its place, and the rest is drawn
folder = fresh('shots-partly')
edit(folder / 'MainUnit.form', '  MailCheck: TCheckBox {\n', '  Radar: TProjectRadar {\n    Bounds = (560, 120, 100, 100)\n    Range = 5\n  }\n  MailCheck: TCheckBox {\n    NoSuchProperty = 5\n')
edit(folder / 'MainUnit.form', '  Width = 700\n', '  Width = 700\n  Density = dsCompact\n')
lines = (folder / 'MainUnit.form').read_text(encoding='utf-8').splitlines()
code, result = manual(folder, shots=True)
told = {(d['line'], d['message']) for d in of_code(result, 'LUMI0066')}
check(code == 0 and all(d['severity'] == 'warning' and d['file'].endswith('MainUnit.form') for d in of_code(result, 'LUMI0066')) and
      {(lines.index('  Radar: TProjectRadar {') + 1, 'the picture of TMainForm is without Radar (no design package has TProjectRadar)'),
       (lines.index('    NoSuchProperty = 5') + 1, 'the picture of TMainForm is without MailCheck.NoSuchProperty (LUMI1002)')} <= told,
      'shots: a class and a property nobody knows', str(told))
partly = pixels(folder / 'out' / 'manual' / 'images' / 'TMainForm.png')
check(len(colours(partly, 560, 120, 100, 100)) == 1 and len(colours(partly, 540, 80, 120, 24)) > 2, 'shots: its place is empty, the rest is drawn')

# the form is the platform's class its unit's uses give it: Vcl.Forms' has properties Vcl.Base.Forms' has not
folder = fresh('shots-surface')
extra = ('Density = cdCompact', 'EnterMovesFocus = true', 'StyleSheet = "TButton { background: #00ff00; }"', 'GroupName = "SECRET-group"')
edit(folder / 'MainUnit.form', '  Width = 700\n', '  Width = 700\n' + ''.join('  ' + line + '\n' for line in extra))
code, result = manual(folder, shots=True)
styled = pixels(folder / 'out' / 'manual' / 'images' / 'TMainForm.png')
check(code == 0 and not of_code(result, 'LUMI0066'), "shots: a form of Vcl.Forms", str(of_code(result, 'LUMI0066')))
check(colours(styled, 406, 454, 1, 1) == {b'\x00\xff\x00'}, "shots: with the form's own style sheet", str(colours(styled, 406, 454, 1, 1)))
for name in ('MainUnit.pas', 'BaseUnit.pas'):
    edit(folder / name, 'Vcl.Forms', 'Vcl.Base.Forms')
code, result = manual(folder, shots=True)
told = sorted(d['message'].split(' is without ')[1] for d in of_code(result, 'LUMI0066'))
check(code == 0 and {'MainForm.Density (LUMI1002)', 'MainForm.EnterMovesFocus (LUMI1002)', 'MainForm.StyleSheet (LUMI1002)'} <= set(told) and
      (folder / 'out' / 'manual' / 'images' / 'TMainForm.png').exists(), 'shots: a form of Vcl.Base.Forms', str(told))

# a form with nothing on it is told, and has no picture
folder = fresh('shots-empty')
edit(folder / 'BaseUnit.form', '  Height = 500\n', '  Height = 300\n')
code, result = manual(folder, shots=True)
told = of_code(result, 'LUMI0066')
check(code == 0 and [Path(d['file']).name for d in told] == ['BaseUnit.form'] and 'no picture of TBaseForm: nothing is on it' in told[0]['message'] and
      '../images/' not in page(folder, 'TBaseForm') and '../images/TMainForm.png' in page(folder), 'shots: a form with nothing on it', str(told))

# no lumidesign, one that ends at once: a warning, the manual is made without pictures
tool = WORK / 'tool' / 'bin'
shutil.rmtree(tool, ignore_errors=True)
tool.mkdir(parents=True)
shutil.copy(LUMI, tool / 'lumi.exe')
for name, reason in (('none', 'cannot start'), ('broken', 'ended with code')):
    folder = fresh('shots-' + name)
    if name == 'broken':
        shutil.copy(Path(os.environ['SystemRoot']) / 'System32' / 'where.exe', tool / 'lumidesign.exe')
    run = subprocess.run([str(tool / 'lumi.exe'), 'manual', str(folder), '--json'], capture_output=True, timeout=600, creationflags=FLAGS)
    result = json.loads(run.stdout.decode('utf-8').strip().splitlines()[-1])
    told = of_code(result, 'LUMI0066')
    check(run.returncode == 0 and len(told) == 1 and reason in told[0]['message'] and page(folder) == expected['TMainForm.md'],
          'shots: lumidesign ' + name, str(result))

# 12. no value of the program's data in anything made or printed
leaks = [str(file) for file in WORK.rglob('*') if file.is_file() and b'SECRET' in file.read_bytes() and
         (file.parent.parent.name == 'manual' or file.suffix in ('.json', '.md', '.html', '.png'))]
check(not leaks and not any('SECRET' in text for text in printed), 'no secret in a page, the lock or the answers', str(leaks))

print('MANUAL OK' if not failures else 'MANUAL FAILED: %d' % len(failures))
sys.exit(1 if failures else 0)
