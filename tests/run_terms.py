"""lumi terms (Insight.Terms, LUMI4100): what the glossary finds in a source and a .lang file and what it leaves alone,
the nearest glossary, one over lumi's, words not to check, only changed lines, the reference list; and the platform's own texts, which have no word to avoid.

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
check(result['terms']['reference'] == [{'en': 'channel', 'ko': '채널', 'definition': 'A & b', 'kind': '', 'count': 2}],
      'find: the reference too', str(result))
write('data/lang/en/app.lang', 'Only.Here=The channel, delete\n')
write('data/lang/ko/app.lang', 'Only.Here=통로, 지우기\n')
code, result = lumi('check', WORK / 'data' / 'lang' / 'ko' / 'app.lang', '--reference')
check(code == 0 and [d['code'] for d in result['diagnostics']] == ['LUMI4101'] and '채널' in result['diagnostics'][0]['message'],
      'reference: a word taken over there and not here, a hint', str(result['diagnostics']))
KINDS = ENTRY.replace('</term></termGrp></ntig></langSet><langSet', '</term><termNote type="partOfSpeech">{2}</termNote></termGrp></ntig></langSet><langSet')
write('kinds.tbx', '<?xml version="1.0"?><martif type="TBX"><text><body>' + ''.join(KINDS.format(*item) for item in
      [('Marker', '마커', 'ProperNoun'), ('marker', '표식', 'Noun'), ('marker', '표시 도구', 'Noun'), ('marker', '표식', 'Noun'),
       ('channel', '통로', 'Noun'), ('channel', '통로', 'Noun'), ('channel', '채널', 'Noun'), ('Teams', '팀즈', 'ProperNoun'),
       ('panel', '패널', 'ProperNoun'), ('panel', '패널', 'Noun')]) + '</body></text></martif>')
code, result = lumi('import', WORK / 'kinds.tbx')
code, result = lumi('find', 'marker')
check([(r['ko'], r['kind'], r['count']) for r in result['terms']['reference']] == [('표식', 'noun', 2), ('표시 도구', 'noun', 1), ('마커', 'name', 1)],
      'import: the most used first, names last', str(result['terms']['reference']))
code, result = lumi('find', 'panel')
check([r['kind'] for r in result['terms']['reference']] == ['noun'], 'import: a name that is a word too', str(result['terms']['reference']))
write('data/lang/en/app.lang', 'Only.Here=The channel, marker, teams\n')
code, result = lumi('check', WORK / 'data' / 'lang' / 'ko' / 'app.lang', '--reference')
check(code == 0 and not result['diagnostics'], 'reference: not a name, nor what the list itself writes less often', str(result['diagnostics']))
code, result = lumi('import', WORK / 'New.pas')
check(code == 1, 'import: not a list')

# words not to check
WORK_ALL = WORK
WORK = WORK_ALL / 'ignore'
write('Texts.pas', """unit Texts;
interface
resourcestring
  SCover = '표지를 고르십시오';
  SSign = '표지판';
  SPlate = '인쇄 판을 만듭니다';
  SOther = '새 판을 만듭니다';
  SHere = '낱말'; // lumi:ignore LUMI4100 a quotation
  // lumi:ignore LUMI4100
  SBelow = '낱말';
  SText = '// lumi:ignore LUMI4100 낱말';
  SWrong = '낱말'; // lumi:ignore LUMI4012
implementation
end.
""")
write('terms.ko.json', json.dumps({'terms': [{'use': '마커', 'avoid': ['표지', '표지판']}, {'use': '버전', 'avoid': ['판']},
                                             {'use': '단어', 'avoid': ['낱말']}]}, ensure_ascii=False))


def lines(*arguments):
    return sorted((d['line'], d['message'].split('"')[1]) for d in lumi('check', WORK, *arguments)[1]['diagnostics'])


check(lines() == [(4, '표지'), (5, '표지판'), (6, '판'), (7, '판'), (11, '낱말'), (12, '낱말')], 'ignore: one line, and the line after', str(lines()))
before = (WORK / 'terms.ko.json').read_text('utf-8')
code, result = lumi('ignore', '표지')
check(code == 0 and result['terms']['changed'] and lines() == [(5, '표지판'), (6, '판'), (7, '판'), (11, '낱말'), (12, '낱말')],
      'ignore: a word with its particles, not a longer word', str(lines()))
check((WORK / 'terms.ko.json').read_text('utf-8').endswith(before[1:]), 'ignore: the rest of the file as it was')
lumi('ignore', '판', '--in=인쇄 판')
lumi('ignore', '판', '--in=등사 판')
check(lines() == [(5, '표지판'), (7, '판'), (11, '낱말'), (12, '낱말')], 'ignore: only inside a phrase', str(lines()))
code, result = lumi('ignore')
check([(w['word'], w['in']) for w in result['terms']['ignore']] == [('표지', []), ('판', ['인쇄 판', '등사 판'])], 'ignore: the list', str(result))
lumi('ignore', '없는말')
code, result = lumi('check', WORK, '--unused')
check([d['message'].split('"')[1] for d in result['diagnostics'] if d['code'] == 'LUMI4102'] == ['없는말'], 'ignore: one that is not needed')
check(not lumi('ignore', '표지')[1]['terms']['changed'], 'ignore: there already')
for word in ('표지', '판', '없는말'):
    lumi('ignore', word, '--remove')
check(json.loads((WORK / 'terms.ko.json').read_text('utf-8')) == {'ignore': [], **json.loads(before)} and len(lines()) == 6, 'ignore: taken out again')
write('terms.ko.json', json.dumps({'ignore': [{'word': '판', 'use': '패널'}], 'terms': [{'use': '버전', 'avoid': ['판']}]}, ensure_ascii=False))
check((7, '판') in lines(), 'ignore: only one of the words to write for it')

# an entry of the project's own: the others stay as they are written
kept = (WORK / 'terms.ko.json').read_bytes()
odd = '{\n  "note": "a } in a \\" text",\n  "terms": [\n    {"use":"하나",  "avoid":["일 ] 개"]},\n    {"en": ["two"], "use": "둘"}\n  ]\n}\n'
(WORK / 'terms.ko.json').write_bytes(odd.encode())
check(lumi('set', '셋', '--en=three,third', '--avoid=삼')[1]['terms']['changed'] and (WORK / 'terms.ko.json').read_text('utf-8') ==
      odd.replace('"둘"}', '"둘"},\n    {"en": ["three", "third"], "use": "셋", "avoid": ["삼"]}'), 'set: one more', (WORK / 'terms.ko.json').read_text('utf-8'))
lumi('set', '하나', '--remove')
lumi('set', '셋', '--remove')
check((WORK / 'terms.ko.json').read_text('utf-8') == odd.replace('{"use":"하나",  "avoid":["일 ] 개"]},\n    ', ''), 'set: the first and the last taken out',
      (WORK / 'terms.ko.json').read_text('utf-8'))
lumi('set', '둘', '--note=수')
check(lumi('find', '둘')[1]['terms']['glossary'] == [{'en': ['two'], 'use': '둘', 'also': [], 'avoid': [], 'note': '수'}], 'set: changed, the rest of it kept')
check(not lumi('set', '없음', '--remove')[1]['terms']['changed'] and lumi('set', '둘', '--avoid=둘')[0] == 1, 'set: what cannot be')
lumi('set', '둘', '--remove')
check(json.loads((WORK / 'terms.ko.json').read_text('utf-8'))['terms'] == [], 'set: the only one taken out')
lumi('set', '넷')
check(json.loads((WORK / 'terms.ko.json').read_text('utf-8'))['terms'] == [{'use': '넷'}], 'set: into an empty list')
(WORK / 'terms.ko.json').write_text('{"extends": "lumi"}\n', 'utf-8')
lumi('set', '컴포넌트', '--en=component', '--avoid=부품')
check(json.loads((WORK / 'terms.ko.json').read_text('utf-8')) == {'terms': [{'en': ['component'], 'use': '컴포넌트', 'avoid': ['부품']}], 'extends': 'lumi'} and
      [t['avoid'] for t in lumi('find', 'component')[1]['terms']['glossary'] if t['en'] == ['component']] == [['부품']], "set: in place of lumi's")
(WORK / 'terms.ko.json').write_bytes(kept)

# over the platform's
(WORK / 'terms.ko.json').unlink()
(WORK_ALL / 'terms.ko.json').unlink()
write('Texts.pas', "unit Texts;\ninterface\nresourcestring\n  SA = '낱말과 본보기';\n  SB = '손님';\n  SC = '탐침';\nimplementation\nend.\n")
code, result = lumi('ignore', '탐침')
check(json.loads((WORK / 'terms.ko.json').read_text('utf-8')) == {'extends': 'lumi', 'ignore': ['탐침']}, "extends: made over lumi's")
check(lines() == [(4, '낱말'), (4, '본보기')], "extends: lumi's words", str(lines()))
write('terms.ko.json', json.dumps({'extends': 'lumi', 'terms': [{'en': ['template'], 'use': '본보기'}, {'use': '거래처', 'avoid': ['손님']}]}, ensure_ascii=False))
check(lines() == [(4, '낱말'), (5, '손님'), (6, '탐침')], "extends: the project's entry in place of lumi's", str(lines()))
write('terms.ko.json', '{"extends": "other", "terms": []}')
code, result = lumi('check', WORK)
check(code != 0 and 'extends' in result['diagnostics'][0]['message'], 'extends: nothing else')
WORK = WORK_ALL

# a form file: what its screen shows, not its names, fields, SQL or data
WORK = WORK_ALL / 'forms'
write('terms.ko.json', json.dumps({'terms': [{'use': '단어', 'avoid': ['낱말']}, {'en': ['version'], 'use': '버전', 'avoid': ['판']}]}, ensure_ascii=False))
write('Main.form', '''format 1

form MainForm: TMainForm {
  Caption = "낱말을 고르십시오"
  낱말: TLabel {
    Caption = "그 \\"낱말\\"과\\n낱말 // 낱말"
    Hint = "새 판"
  }
  Query1: TQuery {
    SQL = "select 낱말 from t"
    Filter = "낱말 = 1"
  }
  Grid1: TDBGrid {
    DataField = "낱말"
    Columns = [
      {
        FieldName = "낱말"
        Title = "낱말"
        PickList = ["낱말", "글자"]
      }
    ]
    FieldLabels = """
      낱말=이름
      id=낱말
    """
  }
  Combo1: TComboBox {
    Items = ["낱말", "가"]
  }
  Kept1: TLabel {
    Caption = "낱말" // lumi:ignore LUMI4100 a quotation
    // lumi:ignore LUMI4012, LUMI4100
    Hint = "낱말"
    Title = "낱말" // lumi:ignore LUMI4012
  }
  Broken: TLabel {
    Caption = /* 낱말 = "낱말" */ "낱말"
  }
}
''')
code, result = lumi('check', WORK)
places = [(d['line'], d['column'], d['message'][d['message'].index(' [') + 2:-1], d['severity']) for d in result['diagnostics']]
check(code == 1 and places == [
    (4, 14, 'MainForm.Caption', 'error'), (6, 20, '낱말.Caption', 'error'), (6, 27, '낱말.Caption', 'error'),
    (6, 33, '낱말.Caption', 'error'), (7, 15, '낱말.Hint', 'warning'), (18, 18, 'Grid1.Columns[0].Title', 'error'),
    (19, 22, 'Grid1.Columns[0].PickList[0]', 'error'), (24, 10, 'Grid1.FieldLabels', 'error'),
    (28, 15, 'Combo1.Items[0]', 'error'), (34, 14, 'Kept1.Title', 'error')], 'forms: what a screen shows, where it is', str(places))
check(lumi('ignore', '낱말')[1]['terms']['changed'] and [d['line'] for d in lumi('check', WORK)[1]['diagnostics']] == [7], 'forms: a word not to check')
WORK = WORK_ALL

# put right: only what is sure, the particle with it, the file's mark and line ends as they were
WORK = WORK_ALL / 'fix'
write('terms.ko.json', json.dumps({'terms': [
    {'use': '템플릿', 'avoid': ['본보기']}, {'use': '커서', 'avoid': ['깜박']}, {'use': 'API', 'avoid': ['접점']}, {'use': '?', 'avoid': ['모름']},
    {'en': ['version'], 'use': '버전', 'avoid': ['판']}, {'en': ['panel'], 'use': '패널', 'avoid': ['판']},
    {'use': '고침', 'avoid': ['바꿈']}, {'en': ['fix'], 'use': '바꿈', 'avoid': ['손질']}]}, ensure_ascii=False))
PARTICLES = [('본보기는', '템플릿은'), ('본보기가', '템플릿이'), ('본보기를', '템플릿을'), ('본보기와', '템플릿과'), ('본보기로', '템플릿으로'),
             ('본보기의', '템플릿의'), ('본보기에서', '템플릿에서'), ('본보기라', '템플릿이라'), ('본보기입니다', '템플릿입니다'), ('본보기', '템플릿'),
             ('깜박은', '커서는'), ('깜박으로', '커서로'), ('깜박이', '커서가'), ('깜박과', '커서와'), ('접점을', 'API를'), ('접점으로', 'API로'),
             ('본보기를(을)', '템플릿를(을)'), ('본보기(을)를', '템플릿(을)를'), ('본보기{을|를}', '템플릿{을|를}'), ('본보기(&T)를', '템플릿(&T)을'),
             ('“본보기”를', '“템플릿”을'), ('본보기를 본보기로', '템플릿을 템플릿으로')]
UNIT = 'unit Texts;\ninterface\nresourcestring\n' + ''.join(f"  S{i} = '%s';\n" for i in range(len(PARTICLES)))
UNIT += """  SBrackets = '본보기(v2)를';
  SUnknown = '모름을';
  SAgain = '손질';
  SEither = '판을';
  SBoth = '본보기와 템플릿';
  SHere = '본보기'; // lumi:ignore LUMI4100
implementation
const
  Kept = '본보기';
procedure Show(const AText: string);
begin
  WriteLn('본보기');
  if AText = '본보기' then
    Exit;
  case AText of
    '가', '본보기': Exit;
  end;
  Query.SQL.Text := 'select a from t where b = ''본보기''';
  if Pos('본보기', AText) > 0 then
    Row.Values['본보기'] := Format('%%s', ['본보기']);
end;
end.
"""
before = UNIT % tuple(old for old, new in PARTICLES)
after = UNIT % tuple(new for old, new in PARTICLES)
path = WORK / 'Texts.pas'
path.write_bytes(b'\xef\xbb\xbf' + before.replace('\n', '\r\n').encode())
code, result = lumi('fix', WORK, '--dry-run')
check(code == 0 and path.read_bytes() == b'\xef\xbb\xbf' + before.replace('\n', '\r\n').encode() and
      len(result['terms']['changed']) == len(PARTICLES) + 1, 'fix: --dry-run', str(result)[:400])
left = [(item['old'], item['reasons'], item['detail']) for item in result['terms']['left']]
check(left == [('본보기', ['particle'], ''), ('모름을', ['particle'], ''), ('손질', ['meaning', 'again'], ''),
               ('판을', ['meaning', 'choice'], ''), ('판을', ['meaning', 'choice'], ''), ('본보기와', ['both'], ''),
               ('본보기', ['literal'], ''), ('본보기', ['literal'], ''), ('본보기', ['literal', 'value'], '='),
               ('본보기', ['literal', 'value'], 'case'), ('본보기', ['literal', 'value'], 'SQL'), ('본보기', ['literal', 'value'], 'Pos'),
               ('본보기', ['literal', 'value'], 'Values[]'), ('본보기', ['literal'], '')], 'fix: what waits for a person, and why', str(left))
code, result = lumi('fix', WORK)
check(path.read_bytes() == b'\xef\xbb\xbf' + after.replace('\n', '\r\n').encode(), 'fix: the particles, the mark and the line ends',
      '\n'.join(line for line, wanted in zip(path.read_text('utf-8-sig').splitlines(), after.splitlines()) if line != wanted))
check(not lumi('fix', WORK)[1]['terms']['changed'], 'fix: nothing more the second time')
path.unlink()
write('Main.pas', "unit Main;\ninterface\nimplementation\nprocedure T;\nbegin\n  if A = '본보기 가' then\n    Load('본보기 나', '본보기 다');\nend;\nend.\n")
FORM = '''format 1

form MainForm: TMainForm {
  Caption = "\\"본보기\\"를"
  A: TLabel {
    Caption = "본보기 가"
    Hint = "본보기 나"
  }
  B: TComboBox {
    Items = ["본보기 다", "본보기 라"]
    Text = "본보기 라"
  }
  C: TComboBox {
    DataField = "KIND"
    Items = ["본보기 마"]
  }
  D: TMemo {
    Lines = """
      본보기를 바라
      그 본보기는
    """
  }
}
'''
(WORK / 'Main.form').write_bytes(FORM.encode())
(WORK / 'Old.pas').write_bytes("unit Old;\nresourcestring\n  S = '본보기';\n".encode('cp949'))
code, result = lumi('fix', WORK)
check([(item['place'], item['detail']) for item in result['terms']['left'] if item['file'].endswith('.form')] ==
      [('A.Caption', "'본보기 가'"), ('B.Items[0]', "'본보기 다'"), ('B.Text', 'Text'), ('C.Items[0]', 'Items[0]')],
      'fix: a form\'s text the code compares, one kept in the data', str(result['terms']['left']))
fixed = FORM.replace('\\"본보기\\"를', '\\"템플릿\\"을').replace('본보기 나', '템플릿 나').replace('Items = ["본보기 다", "본보기 라"]',
    'Items = ["본보기 다", "템플릿 라"]').replace('본보기를 바라', '템플릿을 바라').replace('본보기는', '템플릿은')
check((WORK / 'Main.form').read_bytes() == fixed.encode(), 'fix: a form file, no mark and LF as it was', (WORK / 'Main.form').read_text('utf-8'))
check(b'\xba' in (WORK / 'Old.pas').read_bytes() and any('UTF-8' in d['message'] for d in result['diagnostics']), 'fix: another encoding is left')
(WORK / 'Old.pas').unlink()
write('Main.pas', "unit Main;\ninterface\nresourcestring\n  STitle = '손질';\n  SPart = '판을';\nimplementation\nend.\n")
write('data/lang/en/app.lang', 'Main.STitle=Title\nMain.SPart=The version\n')
write('data/lang/ko/app.lang', 'Main.STitle=손질\nMain.SPart=판을\n')
code, result = lumi('fix', WORK)
check((WORK / 'data/lang/ko/app.lang').read_text('utf-8') == 'Main.STitle=손질\nMain.SPart=버전을\n' and
      "SPart = '버전을'" in (WORK / 'Main.pas').read_text('utf-8'), 'fix: the English tells which, a key stays',
      (WORK / 'data/lang/ko/app.lang').read_text('utf-8'))
WORK = WORK_ALL

# the platform's own
code, result = lumi('check', ROOT / 'source')
wrong = [f"{d['file']}({d['line']}) {d['message']}" for d in result['diagnostics'] if d['severity'] == 'error']
check(code == 0 and result['terms']['texts'] > 5000, "the platform's texts", '\n'.join(wrong[:20]))

print('TERMS OK' if not failures else f'TERMS FAILED: {failures}')
sys.exit(1 if failures else 0)
