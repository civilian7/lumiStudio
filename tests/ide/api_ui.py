r"""The open API's stage 5 from outside (ToolsAPI v2): the screen's extension points - no keyboard or mouse, only
the command server (HTTP). Starts a lumiStudio (its bin), then:

- menu.addItem after a command (menu.items: in its place), at a menu's end; menu.removeItem takes them off;
- toolbar.addButton (toolbar.buttons);
- panel.add / setItems / list / close;
- status.set / get, a cell taken away; status.notify;
- action.setShortcut (the key moves from the command that had it), action.setEnabled, action.state.

(The context menus' items are checked by the self-test: a menu opens only on real input or in the IDE.)

  python api_ui.py <bin folder>"""
import json
import os
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

bindir = Path(sys.argv[1])
root = bindir.parent
env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=60):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def call(command, args=None):
    return rpc('ide/call', {'command': command, 'args': args or {}})


def result(command, args=None):
    answer = call(command, args)
    if 'error' in answer:
        raise RuntimeError('%s: %s' % (command, answer['error']))
    return answer['result']


def commands_of(items):
    """The commands of a menu's items, its submenus' too, in order."""
    found = []
    for item in items:
        if isinstance(item, dict):
            if 'items' in item:
                found += commands_of(item['items'])
            else:
                found.append(item['command'])
    return found


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    checks = {}

    before = commands_of(result('menu.items', {'menu': 'tools'})['items'])
    result('menu.addItem', {'menu': 'tools', 'command': 'view.toDoList', 'after': 'tools.options'})
    result('menu.addItem', {'menu': 'help', 'command': 'view.toDoList'})
    tools = commands_of(result('menu.items', {'menu': 'tools'})['items'])
    helps = commands_of(result('menu.items', {'menu': 'help'})['items'])
    at = tools.index('tools.options') if 'tools.options' in tools else -1
    print('tools:', tools[max(at - 1, 0):at + 3], '| help ends:', helps[-2:])
    checks['menu.addItem: after a command, at the end'] = at >= 0 and tools[at + 1] == 'view.toDoList' and \
        helps[-1] == 'view.toDoList' and len(tools) == len(before) + 1

    title = result('action.state', {'command': 'view.toDoList'})['title']
    result('toolbar.addButton', {'command': 'view.toDoList'})
    buttons = result('toolbar.buttons')['buttons']
    checks['toolbar.addButton / buttons'] = any(button.startswith(title) for button in buttons[-1:])

    removed = result('menu.removeItem', {'command': 'view.toDoList'})
    after = commands_of(result('menu.items', {'menu': 'tools'})['items'])
    checks['menu.removeItem'] = removed == 3 and after == before and \
        not any(button.startswith(title) for button in result('toolbar.buttons')['buttons'][-1:])

    result('panel.add', {'id': 'apiTest', 'title': 'API test', 'side': 'right'})
    result('panel.setItems', {'id': 'apiTest', 'items': ['one', 'two', 'three']})
    listed = [p for p in result('panel.list')['panels'] if p['id'] == 'apiTest']
    own_ide = call('panel.setItems', {'id': 'project', 'items': []})
    result('panel.close', {'id': 'apiTest'})
    print('panel:', listed)
    checks['panel.add / setItems / list / close'] = len(listed) == 1 and listed[0]['own'] and \
        listed[0]['items'] == 3 and listed[0]['title'] == 'API test' and 'error' in own_ide

    result('status.set', {'id': 'apiTest', 'text': 'API 5'})
    cell = result('status.get', {'id': 'apiTest'})
    result('status.set', {'id': 'apiTest', 'text': ''})
    gone = result('status.get', {'id': 'apiTest'})
    refused = call('status.set', {'id': 'message', 'text': 'x'})
    result('status.notify', {'text': 'API test notice'})
    checks['status.set / get / notify'] = cell == 'API 5' and gone == '' and 'error' in refused

    old_key = result('action.state', {'command': 'file.saveAll'})['shortcut']
    result('action.setShortcut', {'command': 'view.toDoList', 'shortcut': old_key})
    moved = result('action.state', {'command': 'view.toDoList'})['shortcut'] == old_key and \
        result('action.state', {'command': 'file.saveAll'})['shortcut'] == ''
    result('action.setShortcut', {'command': 'file.saveAll', 'shortcut': old_key})
    result('action.setShortcut', {'command': 'view.toDoList', 'shortcut': ''})
    result('action.setEnabled', {'command': 'view.toDoList', 'enabled': False})
    off = result('action.state', {'command': 'view.toDoList'})['enabled']
    result('action.setEnabled', {'command': 'view.toDoList', 'enabled': True})
    on = result('action.state', {'command': 'view.toDoList'})['enabled']
    print('key:', old_key, moved, '| enabled:', off, on)
    checks['action.setShortcut / setEnabled / state'] = old_key != '' and moved and off is False and on is True and \
        result('action.state', {'command': 'file.saveAll'})['shortcut'] == old_key

    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('UI API OK' if all(checks.values()) else 'UI API FAILED')
finally:
    proc.kill()
