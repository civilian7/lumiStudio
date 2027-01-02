r"""The open API's stage 9 (ToolsAPI v2): the example plugins in ..\samples\plugins built and loaded into a lumiStudio,
each doing what its comment says, each gone with its plugin; then the MCP example (..\samples\mcp) run on an IDE of
its own. The IDE runs with its own settings (LOCALAPPDATA in out\examplesapi\appdata).

- TodoPanel: todo.scan fills its panel with the TODO lines of the file in front;
- WordCheck: problems in a .md file (WORD1 a long line, WORD2 spaces at the end, WORD3 a word twice), its page in
  Tools > Options and the limit it keeps;
- ClassWizard: its new item in wizard.list, run (a unit with TGreeter), its help topic and its line in About;
- open_fix_build_debug.py: MCP only - the build fails, the line is fixed, it builds, stops at a breakpoint.

  python api_examples.py <bin folder>"""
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
work = root / 'out' / 'examplesapi'
shutil.rmtree(work, ignore_errors=True)
appdata = work / 'appdata'
appdata.mkdir(parents=True)
project = work / 'Project1'
project.mkdir()
sample = root.parent / 'samples' / 'Project1'
for name in ('Project1.lumiproj', 'Project1.fpr', 'Form1.pas', 'Form1.form'):
    shutil.copy(sample / name, project / name)
notes = project / 'Notes.pas'
notes.write_text('unit Notes;\n\ninterface\n\n// TODO: first\n\nimplementation\n\n{ todo second }\n\nend.\n',
                 encoding='utf-8')
readme = project / 'readme.md'
readme.write_text('# Notes\n\n' + 'x' * 120 + '\nends with spaces   \nthis is the the word\n', encoding='utf-8')

FPC = Path(os.environ.get('LUMI_TOOLCHAIN') or Path(__file__).resolve().parents[3] / 'MoonCompiler' / 'toolchain') / 'bin' / 'x86_64-win64' / 'fpc.exe'
plugins = {}
for name in ('TodoPanel', 'WordCheck', 'ClassWizard'):
    build = subprocess.run([str(FPC), '@' + str(root / 'platform.cfg'), '-Fu' + str(root / 'source' / 'vcl'),
                            '-Fu' + str(root / 'source' / 'ToolsAPI'), '-FE' + str(work), '-FU' + str(work),
                            str(root.parent / 'samples' / 'ide' / 'plugins' / name / (name + '.pas'))], capture_output=True, timeout=600)
    plugins[name] = work / (name + '.dll')
    if build.returncode != 0 or not plugins[name].exists():
        print(build.stdout.decode('utf-8', 'replace')[-1500:])
        print('EXAMPLES FAILED (%s did not build)' % name)
        sys.exit(1)

env = dict(os.environ, LOCALAPPDATA=str(appdata), PATH=str(bindir) + ';' + os.environ['PATH'])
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


checks = {}
try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    result('ide.openFolder', {'path': str(project)})

    result('plugin.load', {'path': str(plugins['TodoPanel'])})
    result('ide.openFile', {'path': str(notes)})
    scanned = result('todo.scan')
    panel = [p for p in result('panel.list')['panels'] if p['id'] == 'todos']
    result('plugin.unload', {'path': str(plugins['TodoPanel'])})
    panel_after = [p for p in result('panel.list')['panels'] if p['id'] == 'todos']
    print('todo:', scanned, panel, '| after:', panel_after)
    checks['TodoPanel: todo.scan fills its panel, gone with it'] = scanned['count'] == 2 and \
        Path(scanned['path']).name == 'Notes.pas' and len(panel) == 1 and panel[0]['items'] == 2 and \
        panel_after == [] and 'error' in call('todo.scan')

    result('plugin.load', {'path': str(plugins['WordCheck'])})
    codes = sorted(p['code'] for p in result('insight.check', {'path': str(readme)})['problems'])
    page = [p for p in result('options.pages')['pages'] if p['id'] == 'wordCheck']
    result('options.setSetting', {'section': 'wordCheck', 'key': 'maxLength', 'value': '200'})
    longer = sorted(p['code'] for p in result('insight.check', {'path': str(readme)})['problems'])
    result('plugin.unload', {'path': str(plugins['WordCheck'])})
    gone = [p['code'] for p in result('insight.check', {'path': str(readme)})['problems'] if p['code'].startswith('WORD')]
    page_after = [p for p in result('options.pages')['pages'] if p['id'] == 'wordCheck']
    print('word check:', codes, longer, page, '| after:', gone, page_after)
    checks['WordCheck: its problems, its page and setting, gone with it'] = codes == ['WORD1', 'WORD2', 'WORD3'] and \
        longer == ['WORD2', 'WORD3'] and len(page) == 1 and gone == [] and page_after == []

    result('plugin.load', {'path': str(plugins['ClassWizard'])})
    listed = [w for w in result('wizard.list')['wizards'] if w['id'] == 'classWizard.newUnit']
    made = json.loads(result('wizard.run', {'id': 'classWizard.newUnit', 'args': '{"name":"Greeter"}'}))
    text = result('editor.text')['text']
    topic = result('help.lookup', {'keyword': 'ClassWizard'})
    about = result('help.aboutText')
    result('plugin.unload', {'path': str(plugins['ClassWizard'])})
    after = [w for w in result('wizard.list')['wizards'] if w['id'] == 'classWizard.newUnit']
    print('wizard:', listed, made, '| topic:', topic['found'], '| after:', after)
    checks['ClassWizard: its new item run, its help, gone with it'] = \
        listed == [{'id': 'classWizard.newUnit', 'title': 'Class Unit', 'category': 'Lumi examples'}] and \
        made['class'] == 'TGreeter' and 'TGreeter = class' in text and 'destructor TGreeter.Destroy;' in text and \
        topic['found'] and 'ClassWizard example plugin' in about and after == [] and \
        not result('help.lookup', {'keyword': 'ClassWizard'})['found'] and \
        'ClassWizard example plugin' not in result('help.aboutText')
finally:
    proc.kill()

example = subprocess.run([sys.executable, '-I', str(root.parent / 'samples' / 'ide' / 'mcp' / 'open_fix_build_debug.py'), '--start',
                          str(bindir), '--work', str(work / 'mcp')], capture_output=True, timeout=900)
output = example.stdout.decode('utf-8', 'replace')
print(output.strip())
if example.returncode != 0:
    print(example.stderr.decode('utf-8', 'replace')[-1500:])
checks['the MCP example: open, fix, build, debug'] = example.returncode == 0 and 'MCP EXAMPLE OK' in output

for name, ok in checks.items():
    print('ok  ' if ok else 'FAIL', name)
print('EXAMPLES OK' if all(checks.values()) else 'EXAMPLES FAILED')
