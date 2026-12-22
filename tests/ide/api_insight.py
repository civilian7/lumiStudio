r"""The open API's stage 6 from outside (ToolsAPI v2): code insight, languages, keys, refactorings - no keyboard or
mouse, only the command server (HTTP). Starts a lumiStudio (its bin) on a project made in out\insightapi (a unit
with a class, a program using it), then:

- insight.complete after "Calc." (the class's members), insight.hover, insight.definition (the unit's method),
  insight.references, insight.parameterHint inside a call, insight.outline, insight.check (a syntax error);
- language.register (a highlighter of its own for .zz), language.forFile, language.list;
- keyboard.bindings, keyboard.commandFor;
- refactor.kinds, refactor.renameAt {preview} then for real (both files), refactor.run declareVariable {preview}
  (nothing changed) then for real.

  python api_insight.py <bin folder>"""
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

bindir = Path(sys.argv[1])
root = bindir.parent
work = root / 'out' / 'insightapi'
shutil.rmtree(work, ignore_errors=True)
work.mkdir(parents=True)
(work / 'Work.lumiproj').write_text('{ "main": "Main.fpr", "paths": ["."] }\n', encoding='utf-8')
CALC = '''unit Calc;

interface

type
  TCalc = class
  public
    function Twice(AValue: Integer): Integer;
    function Sum(A, B: Integer): Integer;
  end;

implementation

function TCalc.Twice(AValue: Integer): Integer;
begin
  Result := AValue * 2;
end;

function TCalc.Sum(A, B: Integer): Integer;
begin
  Result := A + B;
end;

end.
'''
MAIN = '''program Main;

uses
  Calc;

var
  Calc1: TCalc;

begin
  Calc1 := TCalc.Create;
  Total := Calc1.Twice(3);
  WriteLn(Calc1.Sum(1, 2));
  Calc1.
end.
'''
(work / 'Calc.pas').write_text(CALC, encoding='utf-8')
(work / 'Main.fpr').write_text(MAIN, encoding='utf-8')
main_lines = MAIN.splitlines()
DOT_LINE = main_lines.index('  Calc1.') + 1
TWICE_LINE = main_lines.index('  Total := Calc1.Twice(3);') + 1
SUM_LINE = main_lines.index('  WriteLn(Calc1.Sum(1, 2));') + 1
shutil.copy(bindir / 'Highlighters' / 'INI.json', work / 'Zed.json')
(work / 'notes.zz').write_text('; a note\n[part]\nkey=value\n', encoding='utf-8')

env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=120):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def result(command, args=None):
    answer = rpc('ide/call', {'command': command, 'args': args or {}})
    if 'error' in answer:
        raise RuntimeError('%s: %s' % (command, answer['error']))
    return answer['result']


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    result('ide.openFolder', {'path': str(work)})
    main = str(work / 'Main.fpr')
    calc = str(work / 'Calc.pas')
    checks = {}

    members = [item['text'] for item in
               result('insight.complete', {'path': main, 'line': DOT_LINE, 'column': 9})['items']]
    typed = result('insight.complete', {'path': main, 'line': TWICE_LINE, 'column': 20})
    print('members:', members[:6], '| typed:', typed['typed'], [i['text'] for i in typed['items']][:4])
    checks['insight.complete'] = 'Twice' in members and 'Sum' in members and typed['typed'] == 'Tw' and \
        [i['text'] for i in typed['items']][:1] == ['Twice']

    hover = result('insight.hover', {'path': main, 'line': TWICE_LINE, 'column': 19})
    definition = result('insight.definition', {'path': main, 'line': TWICE_LINE, 'column': 19})
    print('hover:', hover.replace('\n', ' | '), '| definition:', definition)
    checks['insight.hover / definition'] = 'Twice' in hover and definition['found'] and \
        definition['file'].lower().endswith('calc.pas') and definition['line'] in (8, 14)

    references = result('insight.references', {'path': calc, 'line': 8, 'column': 14})
    files = sorted({Path(p['file']).name for p in references['places']})
    print('references:', references['name'], len(references['places']), files)
    checks['insight.references'] = references['name'] == 'Twice' and files == ['Calc.pas', 'Main.fpr'] and \
        len(references['places']) >= 3

    hint = result('insight.parameterHint', {'path': main, 'line': SUM_LINE, 'column': 23})
    print('parameter hint:', hint)
    checks['insight.parameterHint'] = hint['found'] and 'B' in hint['signature'] and hint['index'] == 1

    outline = result('insight.outline', {'path': calc})
    names = json.dumps(outline['nodes'])
    checks['insight.outline'] = outline['unit'] == 'Calc' and '"TCalc"' in names and 'Twice' in names

    flow = result('insight.flowchart', {'path': calc, 'line': 21, 'variable': 'A'})
    flow_nodes = flow.get('nodes', [])
    summed = [n for n in flow_nodes if n['text'] == 'Result := A + B']
    print('flowchart:', flow.get('routine'), len(flow_nodes), flow.get('mermaid', '').replace('\n', ' | ')[:160])
    checks['insight.flowchart'] = flow['found'] and 'Sum' in flow['routine'] and len(summed) == 1 and \
        sorted(summed[0]['reads']) == ['A', 'B'] and summed[0]['writes'] == ['Result'] and \
        all(r['definitions'] == [0] for r in summed[0]['reaching']) and flow['mermaid'].startswith('flowchart TD') and \
        '-. A .->' in flow['mermaid'] and \
        not result('insight.flowchart', {'path': calc, 'line': 3})['found']

    broken = work / 'Broken.pas'
    broken.write_text('unit Broken;\n\ninterface\n\nimplementation\n\nprocedure X;\nbegin\n  X(;\n\nend.\n',
                      encoding='utf-8')
    problems = result('insight.check', {'path': str(broken)})['problems']
    print('problems:', problems[:2])
    checks['insight.check'] = any(p['severity'] == 'error' for p in problems)

    result('language.register', {'name': 'Zed', 'extensions': '.zz', 'highlighter': str(work / 'Zed.json')})
    language = result('language.forFile', {'path': str(work / 'notes.zz')})
    listed = [l for l in result('language.list')['languages'] if l['name'] == 'Zed']
    pascal = [l for l in result('language.list')['languages'] if l['name'] == 'Object Pascal']
    checks['language.register / forFile / list'] = language == 'Zed' and len(listed) == 1 and listed[0]['registered'] \
        and len(pascal) == 1 and '.pas' in pascal[0]['extensions']

    bindings = result('keyboard.bindings')['bindings']
    save_all = [b for b in bindings if b['command'] == 'file.saveAll']
    checks['keyboard.bindings / commandFor'] = len(save_all) == 1 and \
        result('keyboard.commandFor', {'key': save_all[0]['key']}) == 'file.saveAll'

    kinds = result('refactor.kinds')['kinds']
    seen = result('refactor.renameAt', {'path': calc, 'line': 8, 'column': 14, 'newName': 'Double', 'preview': True})
    unchanged = 'Twice' in (work / 'Calc.pas').read_text(encoding='utf-8') and \
        'Double' not in result('editor.text', {'path': main})['text']
    renamed = result('refactor.renameAt', {'path': calc, 'line': 8, 'column': 14, 'newName': 'Double'})
    main_text = result('editor.text', {'path': main})['text']
    print('rename:', seen['oldName'], len(seen['places']), renamed['changed'], unchanged, 'Calc1.Double(3)' in main_text)
    checks['refactor.renameAt: preview, then done'] = 'declareVariable' in kinds and seen['oldName'] == 'Twice' and \
        unchanged and renamed['changed'] >= 3 and 'Calc1.Double(3)' in main_text

    preview = result('refactor.run', {'kind': 'declareVariable', 'path': main, 'line': TWICE_LINE, 'column': 4,
                                      'name': 'Total', 'type': 'Integer', 'preview': True})
    still = result('editor.text', {'path': main})['text']
    done = result('refactor.run', {'kind': 'declareVariable', 'path': main, 'line': TWICE_LINE, 'column': 4,
                                   'name': 'Total', 'type': 'Integer'})
    after = result('editor.text', {'path': main})['text']
    print('declare:', preview['done'], preview['changes'][:3], done['applied'], still == main_text, repr(after[-60:]))
    checks['refactor.run: preview, then done'] = preview['done'] and not preview['applied'] and \
        still == main_text and 'Total' in preview['text'] and done['applied'] and after != main_text and \
        ('var Total' in after or 'Total: Integer' in after)

    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('INSIGHT API OK' if all(checks.values()) else 'INSIGHT API FAILED')
finally:
    proc.kill()
