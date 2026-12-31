r"""A new application from nothing, as a user makes one, through the command server: no keyboard or mouse.

out\walk\Seed (a small program) is opened; File > New > Application makes Project1 beside it. On its form: an edit,
a button and a label; the button's OnClick handler (the designer writes it) copies the edit into the label, the
form's OnCreate sets the edit's text. Saved, built; then debugged: a breakpoint in FormCreate is hit, the edit's
text is read there, and the program is ended. Each step prints ok/FAIL and what it saw; the first failure stops.

  python walk_new_app.py <bin folder>"""
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

bindir = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / 'bin').resolve()
root = bindir.parent
walk = root / 'out' / 'walk'
shutil.rmtree(walk, ignore_errors=True)
seed = walk / 'Seed'
seed.mkdir(parents=True)
(seed / 'Seed.lumiproj').write_text('{ "main": "Seed.fpr", "paths": ["."] }\n', encoding='utf-8')
(seed / 'Seed.fpr').write_text('program Seed;\n\nbegin\nend.\n', encoding='utf-8')

env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=180):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def result(command, args=None):
    answer = rpc('ide/call', {'command': command, 'args': args or {}})
    if 'error' in answer:
        raise RuntimeError('%s: %s' % (command, answer['error']))
    return answer['result']


def last():
    return rpc('ide/events', {'since': 0, 'events': ['none']})['result']['last']


def wait_event(since, name, seconds=60):
    deadline = time.time() + seconds
    while time.time() < deadline:
        answer = rpc('ide/events', {'since': since, 'events': [name], 'timeout': 5000}, timeout=30)['result']
        if answer['events']:
            return answer['events'][0], answer['events'][0]['seq']
    return None, since


class Stop(Exception):
    pass


def step(name, ok, seen=''):
    print(('ok   ' if ok else 'FAIL ') + name + ('  (' + str(seen)[:(400 if ok else 3000)] + ')' if seen != '' else ''))
    if not ok:
        raise Stop(name)


def editor_text(path):
    return result('editor.text', {'path': str(path)})['text'].replace('\r\n', '\n')


failed = False
try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(4)
    result('ide.openFolder', {'path': str(seed)})

    # File > New > Project's VCL application (project.create: its dialog's work, no dialog)
    result('project.create', {'template': 'vclApp', 'name': 'Project1', 'folder': str(walk)})
    time.sleep(2)
    project = walk / 'Project1'
    info = result('project.info')
    step('new application: Project1 made and opened', project.is_dir() and
         Path(info['folder']).resolve() == project.resolve(), info)
    files = sorted(p.name for p in project.iterdir())
    step('its files', any(f.endswith('.lumiproj') for f in files) and 'Unit1.pas' in files and 'Unit1.form' in files,
         files)

    # the form: an edit, a button, a label
    opened = result('form.open', {'path': str(project / 'Unit1.form')})
    step('form.open', opened.get('class') == 'TForm1', opened)
    names = [result('form.add', {'class': 'TEdit', 'x': 16, 'y': 16}),
             result('form.add', {'class': 'TButton', 'x': 16, 'y': 56}),
             result('form.add', {'class': 'TLabel', 'x': 16, 'y': 96})]
    step('three components put on', names == ['Edit1', 'Button1', 'Label1'], names)

    handler = result('form.createHandler', {'component': 'Button1', 'event': 'OnClick'})
    create = result('form.createHandler', {'component': 'Form1', 'event': 'OnCreate'})
    step('handlers made', handler == 'Button1Click' and create == 'FormCreate', (handler, create))

    unit = project / 'Unit1.pas'
    text = editor_text(unit)
    step('the fields at once, not saved yet (Delphi)', 'Edit1: TEdit;' in text and 'Button1: TButton;' in text and
         'Label1: TLabel;' in text, text)

    # renamed as in the inspector (the Name property): the field follows, no second one
    result('designer.setProperty', {'component': 'Label1', 'property': 'Name', 'value': 'lblResult'})
    text = editor_text(unit)
    step('renamed: the field follows', 'lblResult: TLabel;' in text and 'Label1' not in text, text)

    # put on and deleted: its field goes with it (a field left without a component does not build: LUMI1012)
    extra = result('form.add', {'class': 'TButton', 'x': 120, 'y': 56})
    added_text = editor_text(unit)
    result('form.delete', {'name': extra})
    text = editor_text(unit)
    step('deleted: its field goes', (extra + ': TButton;') in added_text and (extra + ':') not in text, extra)

    result('ide.openFile', {'path': str(unit)})
    text = editor_text(unit)
    step('Delphi''s names: Form1 in Unit1, its variable Form1', 'unit Unit1;' in text and 'Form1: TForm1;' in text and
         'CreateForm(TForm1, Form1)' in (project / 'Project1.fpr').read_text(encoding='utf-8-sig'), text)
    step('the unit declares both handlers', 'procedure Button1Click(Sender: TObject);' in text and
         'procedure FormCreate(Sender: TObject);' in text, text)

    # their bodies: typed into the editor between begin and end
    lines = text.split('\n')

    def body_line(method):
        start = next(i for i, l in enumerate(lines) if l.strip().lower().startswith('procedure tform1.' + method.lower()))
        return next(i for i in range(start, len(lines)) if lines[i].strip().lower() == 'begin')

    for method, code in (('FormCreate', "  Edit1.Text := 'hello';"), ('Button1Click', '  lblResult.Caption := Edit1.Text;')):
        at = body_line(method)
        result('editor.insertText', {'path': str(unit), 'line': at + 2, 'column': 1, 'text': code + '\n'})
        lines = editor_text(unit).split('\n')
        print('     after', method, 'at line', at + 2, ':', lines[at - 1:at + 5])
    create_line = body_line('FormCreate') + 2
    step('bodies written', lines[create_line - 1].strip() == "Edit1.Text := 'hello';",
         lines[create_line - 2:create_line + 1])

    result('file.saveAll')
    saved = unit.read_text(encoding='utf-8-sig')
    step('saved', "Edit1.Text := 'hello';" in saved and 'lblResult.Caption := Edit1.Text;' in saved)

    built = result('ide.build')
    step('build', built['ok'] and not [d for d in built['diagnostics'] if d.get('severity') == 'error'],
         built['diagnostics'][:5])
    hints = [d for d in built['diagnostics'] if d.get('severity') in ('warning', 'hint')]
    print('     warnings/hints:', [(Path(d.get('file', '')).name, d.get('line'), d.get('message')) for d in hints][:8])

    # debug: stopped in FormCreate after the line ran
    since = last()
    # the folder was made again: breakpoints a run before left on its path go
    for point in result('debug.breakpoints')['breakpoints']:
        result('debug.removeBreakpoint', {'path': point['file'], 'line': point['line']})
    end_line = next(i for i in range(create_line, len(lines)) if lines[i].strip().lower() == 'end;') + 1
    result('debug.setBreakpoint', {'path': str(unit), 'line': end_line})
    result('debug.start')
    paused, since = wait_event(since, 'debug.paused', 90)
    state = result('debug.state')
    step('debug: stopped in FormCreate', paused is not None and state.get('line') == end_line, state)
    value = result('debug.evaluate', {'expr': 'Edit1.Text', 'calls': True})
    step('debug: Edit1.Text read there', 'hello' in str(value), value)
    stack = [f['text'] for f in result('debug.callStack')['frames']][:4]
    print('     stack:', stack)
    step('debug: call stack names FormCreate', any('formcreate' in s.lower() for s in stack), stack)
    result('debug.stop')
    ended, _ = wait_event(since, 'debug.ended', 30)
    step('debug: stopped', ended is not None and not result('debug.state')['running'])
    print('WALK OK')
except Stop:
    failed = True
    print('WALK FAILED')
except Exception as error:
    failed = True
    print('WALK ERROR', repr(error))
finally:
    proc.kill()
sys.exit(1 if failed else 0)
