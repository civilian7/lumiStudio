r"""The open API's stage 7 from outside (ToolsAPI v2): the form designer - no keyboard or mouse, only the command
server (HTTP). Starts a lumiStudio (its bin) on a copy of ..\samples\Project1-platform in out\designapi, then:

- form.open, form.components;
- form.add (into a panel, named), form.setBounds, form.getProperty, form.properties;
- form.select / selection;
- form.createHandler (the unit gets the method), form.connectHandler (another button to it, then off), form.events;
- form.copy / paste, form.tabOrder, form.creationOrder, form.delete;
- a plugin's verb (HelloPlugin: "Say hello" on a TButton): designer.verbs, designer.runVerb, gone with the plugin.

  python api_design.py <bin folder>"""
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
work = root / 'out' / 'designapi'
shutil.rmtree(work, ignore_errors=True)
work.mkdir(parents=True)
# the project: a form with a panel (written here - the samples folder outside the repository kept Delphi's names)
(work / 'Project1.lumiproj').write_text('{ "main": "Project1.fpr", "paths": ["."] }\n', encoding='utf-8')
(work / 'Project1.fpr').write_text('''program Project1;

{$APPTYPE GUI}

uses
  Vcl.Base.Forms, Form1;

begin
  Application.Initialize;
  Application.CreateForm(TForm1, Form1Instance);
  Application.Run;
end.
''', encoding='utf-8')
(work / 'Form1.pas').write_text('''unit Form1;

interface

uses
  Classes, Vcl.Base.Forms, Vcl.FormFile, Vcl.Panel;

type
  TForm1 = class(TForm)
  published
    Panel1: TPanel;
  end;

var
  Form1Instance: TForm1;

implementation

{$R 'Form1.form'}

end.
''', encoding='utf-8')
(work / 'Form1.form').write_text('''format 1

form Form1: TForm1 {
  Height = 480
  Caption = "Form1"
  Panel1: TPanel {
    Bounds = (40, 60, 560, 316)
    Caption = "Panel1"
  }
}
''', encoding='utf-8')
FPC = Path(os.environ.get('LUMI_TOOLCHAIN') or Path(__file__).resolve().parents[3] / 'MoonCompiler' / 'toolchain') / 'bin' / 'x86_64-win64' / 'fpc.exe'
build = subprocess.run([str(FPC), '@' + str(root / 'platform.cfg'), '-Fu' + str(root / 'source' / 'vcl'),
                        '-Fu' + str(root / 'source' / 'ToolsAPI'), '-FE' + str(work), '-FU' + str(work),
                        str(root / 'tests' / 'toolsapi' / 'plugin' / 'HelloPlugin.pas')], capture_output=True, timeout=600)
plugin = work / 'HelloPlugin.dll'
if build.returncode != 0 or not plugin.exists():
    print(build.stdout.decode('utf-8', 'replace')[-1500:])
    print('DESIGN API FAILED (the plugin did not build)')
    sys.exit(1)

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
    result('ide.openFolder', {'path': str(work)})
    form = str(work / 'Form1.form')
    checks = {}

    opened = result('form.open', {'path': form})
    before = {c['name']: c for c in result('form.components')['components']}
    print('open:', opened, '| components:', list(before))
    checks['form.open / components'] = opened['class'] == 'TForm1' and opened['name'] == 'Form1' and \
        before.get('Panel1', {}).get('class') == 'TPanel'

    added = result('form.add', {'class': 'TButton', 'parent': 'Panel1', 'x': 20, 'y': 30, 'name': 'ApiButton'})
    result('form.setBounds', {'name': 'ApiButton', 'left': 24, 'width': 120})
    components = {c['name']: c for c in result('form.components')['components']}
    button = components.get('ApiButton', {})
    caption = result('form.getProperty', {'component': 'ApiButton', 'property': 'Caption'})
    props = {p['name']: p for p in result('form.properties', {'component': 'ApiButton'})['properties']}
    print('added:', added, button, '| caption:', caption, '| props:', len(props))
    checks['form.add / setBounds / getProperty / properties'] = added == 'ApiButton' and \
        button.get('parent') == 'Panel1' and button.get('left') == 24 and button.get('width') == 120 and \
        result('form.getProperty', {'component': 'ApiButton', 'property': 'Width'}) == '120' and \
        caption == 'ApiButton' and 'Caption' in props and props['Caption']['value'] == caption

    second = result('form.add', {'class': 'TButton', 'x': 300, 'y': 400, 'name': 'ApiButton2'})
    result('form.select', {'names': ['ApiButton', 'ApiButton2']})
    selected = result('form.selection')['names']
    checks['form.select / selection'] = second == 'ApiButton2' and sorted(selected) == ['ApiButton', 'ApiButton2']

    handler = result('form.createHandler', {'component': 'ApiButton', 'event': 'OnClick'})
    unit = (work / 'Form1.pas').read_text(encoding='utf-8-sig')
    unit_text = result('editor.text', {'path': str(work / 'Form1.pas')})['text']
    result('form.connectHandler', {'component': 'ApiButton2', 'event': 'OnClick', 'method': handler})
    events = result('form.events')
    connected = sorted((e['component'], e['handler']) for e in events['events'])
    refused = call('form.connectHandler', {'component': 'ApiButton2', 'event': 'OnClick', 'method': 'NoSuchMethod'})
    result('form.connectHandler', {'component': 'ApiButton2', 'event': 'OnClick', 'method': ''})
    after_off = [e['component'] for e in result('form.events')['events']]
    print('handler:', handler, '| events:', connected, '| methods:', events['methods'], '| off:', after_off)
    checks['form.createHandler / connectHandler / events'] = handler == 'ApiButtonClick' and \
        'procedure TForm1.ApiButtonClick(Sender: TObject);' in unit_text and \
        connected == [('ApiButton', 'ApiButtonClick'), ('ApiButton2', 'ApiButtonClick')] and \
        'ApiButtonClick' in events['methods'] and 'error' in refused and after_off == ['ApiButton']

    result('form.select', {'names': ['ApiButton2']})
    copied = result('form.copy')
    pasted = result('form.paste', {'text': copied})['names']
    result('form.tabOrder', {'names': ['ApiButton2', 'Panel1']})
    orders = {c['name']: c.get('tabOrder') for c in result('form.components')['components']}
    for name in pasted:
        result('form.delete', {'name': name})
    remaining = [c['name'] for c in result('form.components')['components']]
    print('copied:', copied[:60].replace('\n', ' '), '| pasted:', pasted, '| tab:', orders, '| left:', remaining)
    checks['form.copy / paste / tabOrder / delete'] = 'ApiButton2' in copied and len(pasted) == 1 and \
        orders['ApiButton2'] == 0 and orders['Panel1'] == 1 and not any(n in remaining for n in pasted) and \
        'error' in call('form.delete', {'name': 'Form1'})

    result('form.creationOrder', {'names': ['ApiButton2', 'Panel1', 'ApiButton']})
    order = [c['name'] for c in result('form.components')['components']]
    checks['form.creationOrder'] = order.index('ApiButton2') < order.index('Panel1') < order.index('ApiButton')

    result('plugin.load', {'path': str(plugin)})
    verbs = result('designer.verbs', {'component': 'ApiButton'})['verbs']
    none_on_panel = [v for v in result('designer.verbs', {'component': 'Panel1'})['verbs'] if v['plugin']]
    result('designer.runVerb', {'component': 'ApiButton', 'verb': 'Say hello'})
    hello = result('form.getProperty', {'component': 'ApiButton', 'property': 'Caption'})
    result('plugin.unload', {'path': str(plugin)})
    after_unload = [v for v in result('designer.verbs', {'component': 'ApiButton'})['verbs'] if v['plugin']]
    print('verbs:', verbs, '| caption:', hello, '| after unload:', after_unload)
    checks["a plugin's verb: designer.verbs / runVerb, gone with it"] = \
        {'text': 'Say hello', 'plugin': True} in verbs and none_on_panel == [] and hello == 'Hello' and \
        after_unload == []

    form_text = result('designer.formText')
    checks['the form text has it all'] = 'ApiButton: TButton' in form_text and 'OnClick = ApiButtonClick' in form_text

    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('DESIGN API OK' if all(checks.values()) else 'DESIGN API FAILED')
finally:
    proc.kill()
