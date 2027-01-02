r"""A real plugin in the IDE (ToolsAPI v2): tests\toolsapi\plugin\HelloPlugin built into out\pluginapi, loaded into a
lumiStudio through the command server, then:

- plugin.load / list; its commands run (hello.greet), its menu items there (Tools: hello.greet; the editor's
  context menu: hello.upper, menu.contexts aside);
- its code insight provider in the editor: a .hello file's completions (insight.complete), hint
  (insight.hover), problems (insight.check: the line with "bad");
- the object model: a module and its edit view held as objects, the file closed under them (Alive false, calls raise);
- plugin.unload: its commands, menu item and provider go.

  python api_plugin.py <bin folder>"""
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
work = root / 'out' / 'pluginapi'
shutil.rmtree(work, ignore_errors=True)
work.mkdir(parents=True)
FPC = Path(os.environ.get('LUMI_TOOLCHAIN') or Path(__file__).resolve().parents[3] / 'MoonCompiler' / 'toolchain') / 'bin' / 'x86_64-win64' / 'fpc.exe'
build = subprocess.run([str(FPC), '@' + str(root / 'platform.cfg'), '-Fu' + str(root / 'source' / 'vcl'),
                        '-Fu' + str(root / 'source' / 'ToolsAPI'), '-FE' + str(work), '-FU' + str(work),
                        str(root / 'tests' / 'toolsapi' / 'plugin' / 'HelloPlugin.pas')], capture_output=True, timeout=600)
plugin = work / 'HelloPlugin.dll'
if build.returncode != 0 or not plugin.exists():
    print(build.stdout.decode('utf-8', 'replace')[-1500:])
    print('PLUGIN API FAILED (the plugin did not build)')
    sys.exit(1)
target = work / 'objects.txt'
target.write_text('first line\n', encoding='utf-8')
for name in ('Unit1.pas', 'Unit1.form'):
    shutil.copy(Path(os.environ.get('LUMI_SAMPLES') or root.parent / 'samples') / 'Project1-platform' / name, work / name)
form = work / 'Unit1.pas'
hello = work / 'greeting.hello'
hello.write_text('hello there\nthis is bad\n', encoding='utf-8')

env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
# its own settings, and plugin.load without the question
env['LOCALAPPDATA'] = str(work / 'appdata')
env['LUMI_ALLOW_OUTSIDE'] = '1'
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = Path(env['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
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


def menu_commands(items):
    found = []
    for item in items:
        if isinstance(item, dict):
            found += menu_commands(item['items']) if 'items' in item else [item['command']]
    return found


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    checks = {}

    result('plugin.load', {'path': str(plugin)})
    listed = [p['name'] for p in result('plugin.list')['plugins']]
    greeting = call('hello.greet', {'name': 'API'})
    tools = menu_commands(result('menu.items', {'menu': 'tools'})['items'])
    print('loaded:', listed, '| greet:', greeting.get('result', greeting.get('error')), '| tools ends:', tools[-2:])
    checks['plugin.load / list, its command and menu item'] = listed == ['HelloPlugin'] and 'result' in greeting and \
        tools[-1] == 'hello.greet'

    completions = [i['text'] for i in result('insight.complete', {'path': str(hello), 'line': 1, 'column': 3})['items']]
    hover = result('insight.hover', {'path': str(hello), 'line': 1, 'column': 2})
    problems = result('insight.check', {'path': str(hello)})['problems']
    print('completions:', completions[:4], '| hover:', hover, '| problems:', problems)
    checks['its provider: completions, hint, problems'] = completions[:2] == ['hello', 'help'] and \
        'hello: hello' in hover and any(p['code'] == 'HELLO1' and p['line'] == 2 for p in problems)

    result('ide.openFolder', {'path': str(work)})
    time.sleep(2)
    answer = result('hello.objects', {'path': str(target), 'form': str(form)})
    answer = json.loads(answer) if isinstance(answer, str) else answer
    print('objects:', answer)
    checks['objects: module and edit view of a file, closed under them'] = answer.get('before') is True and \
        answer.get('samePath') is True and answer.get('length', 0) > 0 and answer.get('changed') is True and \
        answer.get('after') is False and answer.get('raised') is True and answer.get('listed') is True

    result('plugin.unload', {'path': str(plugin)})
    gone = 'error' in call('hello.greet') and 'hello.greet' not in \
        menu_commands(result('menu.items', {'menu': 'tools'})['items'])
    after = [i['text'] for i in result('insight.complete', {'path': str(hello), 'line': 1, 'column': 3})['items']]
    problems_after = result('insight.check', {'path': str(hello)})['problems']
    checks['plugin.unload: its command, menu item, provider go'] = gone and 'help' not in after and \
        not any(p['code'] == 'HELLO1' for p in problems_after) and result('plugin.list')['plugins'] == []

    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('PLUGIN API OK' if all(checks.values()) else 'PLUGIN API FAILED')
finally:
    proc.kill()
