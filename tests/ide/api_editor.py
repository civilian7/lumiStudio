r"""The open API's stage 1 from outside (ToolsAPI v2): modules, the editor, messages - no keyboard or mouse,
only the command server (HTTP). Starts a lumiStudio (its bin) on a copy of ..\samples\database\customers in out\editorapi:

- module.list after a file is opened; the editor's caret, a range's text, insert and replace (one undo step each:
  edit.undo brings the text back), the selection; editor.changed and editor.caretMoved as events;
- module.close refuses a file with changes, module.save writes it, then it closes;
- messages.add puts a diagnostic in the error list (messages.list), messages.clear takes it away.

  python api_editor.py <bin folder>"""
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
work = root / 'out' / 'editorapi'
shutil.rmtree(work, ignore_errors=True)
shutil.copytree(root.parent / 'samples' / 'database' / 'customers', work, ignore=shutil.ignore_patterns('out'))
env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=40):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def call(command, args=None):
    return rpc('ide/call', {'command': command, 'args': args or {}})


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    call('ide.openFolder', {'path': str(work)})
    unit = str(work / 'CustomerSelfTest.pas')
    original = Path(unit).read_text(encoding='utf-8-sig')
    call('ide.openFile', {'path': unit})
    checks = {}

    listed = call('module.list')['result']['modules']
    mine = [module for module in listed if module['path'].lower() == unit.lower()]
    checks['module.list: the file, active, unchanged'] = bool(mine) and mine[0]['active'] and not mine[0]['modified']

    first_line = original.splitlines()[0]
    since = rpc('ide/events', {'since': 0, 'events': ['none']})['result']['last']
    caret = call('editor.setCaret', {'path': unit, 'line': 1, 'column': 1})['result']
    checks['editor.setCaret / caret'] = caret['line'] == 1 and caret['column'] == 1 and         call('editor.caret', {'path': unit})['result']['line'] == 1
    text = call('editor.rangeText', {'path': unit, 'startLine': 1, 'startColumn': 1, 'endLine': 1,
                                     'endColumn': len(first_line) + 1})['result']
    checks['editor.rangeText: the first line'] = text == first_line

    # the caret elsewhere: the text goes where line and column say (it went to the caret: an empty range had no
    # selection)
    call('editor.setCaret', {'path': unit, 'line': 3, 'column': 1})
    call('editor.insertText', {'path': unit, 'line': 1, 'column': 1, 'text': '{ api } '})
    after_insert = call('editor.rangeText', {'path': unit, 'startLine': 1, 'startColumn': 1, 'endLine': 1,
                                             'endColumn': 9})['result']
    call('editor.replaceRange', {'path': unit, 'startLine': 1, 'startColumn': 3, 'endLine': 1, 'endColumn': 6,
                                 'text': 'API'})
    replaced = call('editor.text', {'path': unit})['result']['text'].splitlines()[0]
    checks['editor.insertText / replaceRange'] = after_insert == '{ api } ' and replaced == '{ API } ' + first_line

    call('edit.undo')
    undone = call('editor.text', {'path': unit})['result']['text'].splitlines()[0]
    checks['one undo step each'] = undone == '{ api } ' + first_line

    call('editor.select', {'path': unit, 'startLine': 1, 'startColumn': 3, 'endLine': 1, 'endColumn': 6})
    selection = call('editor.selection', {'path': unit})['result']
    checks['editor.select / selection'] = selection['text'] == 'api' and selection['startColumn'] == 3

    time.sleep(0.5)
    events = rpc('ide/events', {'since': since, 'events': ['editor.*']})['result']['events']
    names = {event['name'] for event in events if event['data'].get('path', '').lower() == unit.lower()}
    checks['editor.changed and editor.caretMoved events'] = {'editor.changed', 'editor.caretMoved'} <= names
    print('events:', len(events), sorted(names))

    refused = call('module.close', {'path': unit})
    checks['module.close refuses changes'] = 'error' in refused
    saved = call('module.save', {'path': unit})['result']
    on_disk = Path(unit).read_text(encoding='utf-8-sig')
    checks['module.save writes it'] = not saved['modified'] and on_disk.startswith('{ api } ')
    closed = call('module.close', {'path': unit})['result']
    checks['module.close then'] = closed is True and         not any(m['path'].lower() == unit.lower() for m in call('module.list')['result']['modules'])

    call('messages.add', {'text': 'from outside', 'file': unit, 'line': 3, 'column': 2, 'severity': 'Warning'})
    added = [m for m in call('messages.list')['result'] if m['message'] == 'from outside']
    call('messages.clear')
    cleared = [m for m in call('messages.list')['result'] if m['message'] == 'from outside']
    checks['messages.add / list / clear'] = len(added) == 1 and added[0]['line'] == 3 and         added[0]['severity'] == 'Warning' and not cleared

    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('EDITOR API OK' if all(checks.values()) else 'EDITOR API FAILED')
finally:
    proc.kill()
