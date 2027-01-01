r"""The open API's stage 8 from outside (ToolsAPI v2): wizards, options, help, packages - no keyboard or mouse, only the
command server (HTTP). The IDE runs with its own settings folder (LOCALAPPDATA pointed at out\extendapi\appdata), so
nothing of the user's is read or changed. Then:

- wizard.list (the IDE's), wizard.register (a command as a new item), wizard.run, wizard.unregister;
  repository.add (a form), its item in wizard.list, wizard.run on it;
- options.get / set (kept in the options file, the wrong type refused), options.setting / setSetting,
  options.addPage / pages / removePage;
- help.addTopic / lookup / show, help.addAboutLine (help.aboutText);
- packages.install (out\designpkg\checkpkg.fpl), list, setEnabled off and on, uninstall.

  python api_extend.py <bin folder>"""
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
work = root / 'out' / 'extendapi'
shutil.rmtree(work, ignore_errors=True)
appdata = work / 'appdata'
appdata.mkdir(parents=True)
project = work / 'Project1'
project.mkdir()
sample = Path(os.environ.get('LUMI_SAMPLES') or root.parent / 'samples') / 'Project1'
for name in ('Form1.pas', 'Form1.form'):
    shutil.copy(sample / name, project / name)
(project / 'Project1.lumiproj').write_text('{ "main": "Project1.fpr", "paths": ["."] }\n', encoding='utf-8')
(project / 'Project1.fpr').write_text('program Project1;\n\nuses\n  Vcl.Forms,\n  Form1 in \'Form1.pas\';\n\nbegin\n'
                                      '  Application.Initialize;\n  Application.Run;\nend.\n', encoding='utf-8')
package = root / 'out' / 'designpkg' / 'checkpkg.fpl'

env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
env['LOCALAPPDATA'] = str(appdata)
# packages.install without the question
env['LUMI_ALLOW_OUTSIDE'] = '1'
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = appdata / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=120):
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


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    checks = {}

    ide_items = [w['id'] for w in result('wizard.list')['wizards'] if w['category'] == 'ide']
    result('wizard.register', {'command': 'view.toDoList', 'title': 'API wizard', 'category': 'Tests'})
    listed = [w for w in result('wizard.list')['wizards'] if w['id'] == 'view.toDoList']
    ran = call('wizard.run', {'id': 'view.toDoList'})
    result('wizard.unregister', {'command': 'view.toDoList'})
    gone = not any(w['id'] == 'view.toDoList' for w in result('wizard.list')['wizards'])
    print('ide items:', ide_items[:4], '| listed:', listed, '| gone:', gone)
    checks['wizard.list / register / run / unregister'] = 'file.new.unit' in ide_items and \
        listed == [{'id': 'view.toDoList', 'title': 'API wizard', 'category': 'Tests'}] and 'result' in ran and gone

    result('ide.openFolder', {'path': str(project)})
    result('repository.add', {'path': str(project / 'Form1.form'), 'title': 'ApiForm'})
    repository = [w['id'] for w in result('wizard.list')['wizards'] if w['category'] == 'repository']
    used = call('wizard.run', {'id': 'repository:ApiForm'})
    print('repository:', repository, '| used:', used.get('error', 'ok'))
    checks['repository.add, its item run'] = 'repository:ApiForm' in repository and 'result' in used

    grid = result('options.get', {'key': 'gridSize'})
    result('options.set', {'key': 'gridSize', 'value': '12'})
    kept = json.loads((appdata / 'Lumi' / 'lumiStudio' / 'options.json').read_text(encoding='utf-8-sig'))
    wrong = call('options.set', {'key': 'gridSize', 'value': 'twelve'})
    unknown = call('options.get', {'key': 'noSuchOption'})
    result('options.set', {'key': 'showGrid', 'value': 'false'})
    print('grid:', grid, '->', result('options.get', {'key': 'gridSize'}), '| file:', kept.get('gridSize'))
    checks['options.get / set'] = isinstance(grid, int) and result('options.get', {'key': 'gridSize'}) == 12 and \
        kept.get('gridSize') == 12 and 'error' in wrong and 'error' in unknown and \
        result('options.get', {'key': 'showGrid'}) is False

    result('options.setSetting', {'section': 'apiTest', 'key': 'greeting', 'value': '안녕'})
    setting = result('options.setting', {'section': 'apiTest', 'key': 'greeting'})
    missing = result('options.setting', {'section': 'apiTest', 'key': 'none'})
    fields = [{'key': 'greeting', 'title': 'Greeting'}, {'key': 'loud', 'title': 'Loud', 'type': 'boolean'}]
    result('options.addPage', {'id': 'apiTest', 'title': 'API Test', 'fields': fields})
    pages = result('options.pages')['pages']
    own = [p for p in pages if p['id'] == 'apiTest']
    bad = call('options.addPage', {'id': 'bad', 'fields': 'not json'})
    result('options.removePage', {'id': 'apiTest'})
    removed = not any(p['id'] == 'apiTest' for p in result('options.pages')['pages'])
    print('setting:', setting, '| page:', own, '| ide pages:', len(pages) - 1)
    checks['options.setting / setSetting / addPage / pages / removePage'] = setting == '안녕' and missing == '' and \
        len(own) == 1 and own[0]['title'] == 'API Test' and own[0]['index'] == len(pages) - 1 and 'error' in bad and \
        removed

    result('help.addTopic', {'keyword': 'ApiWord', 'text': '# API word\nfrom a plugin'})
    found = result('help.lookup', {'keyword': 'apiword'})
    nothing = result('help.lookup', {'keyword': 'Other'})
    shown = result('help.show', {'keyword': 'ApiWord'})
    both = call('help.addTopic', {'keyword': 'X', 'text': 'a', 'url': 'https://example.com'})
    result('help.addAboutLine', {'text': 'API test line'})
    about = result('help.aboutText')
    result('help.removeTopic', {'keyword': 'ApiWord'})
    print('topic:', found, '| shown:', shown, '| about ends:', about.splitlines()[-1:])
    checks['help.addTopic / lookup / show / addAboutLine'] = found['found'] and found['text'].startswith('# API') and \
        not nothing['found'] and shown is True and 'error' in both and about.splitlines()[-1] == 'API test line' and \
        not result('help.lookup', {'keyword': 'ApiWord'})['found']

    if package.exists():
        result('packages.install', {'path': str(package)})
        installed = [p for p in result('packages.list')['packages'] if p['name'] == 'checkpkg']
        result('packages.setEnabled', {'path': str(package), 'enabled': False})
        off = [p['enabled'] for p in result('packages.list')['packages'] if p['name'] == 'checkpkg']
        result('packages.setEnabled', {'path': str(package), 'enabled': True})
        on = [p['enabled'] for p in result('packages.list')['packages'] if p['name'] == 'checkpkg']
        result('packages.uninstall', {'path': str(package)})
        after = [p for p in result('packages.list')['packages'] if p['name'] == 'checkpkg']
        print('package:', installed, off, on, after)
        checks['packages.install / list / setEnabled / uninstall'] = len(installed) == 1 and \
            installed[0]['enabled'] and installed[0]['kind'] == 'package' and off == [False] and on == [True] and \
            after == [] and 'error' in call('packages.uninstall', {'path': str(package)})
    else:
        print('no', package, '(build-studio makes it)')
        checks['packages: the check package is there'] = False

    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('EXTEND API OK' if all(checks.values()) else 'EXTEND API FAILED')
finally:
    proc.kill()
