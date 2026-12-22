r"""The IDE's dialogs through UI Automation: each is opened through the API (no keyboard or mouse; WM_CLOSE or Esc closes
it), its UIA tree read from outside (tools\uia\uia.ps1), and every element must have an id and a control type of
its own (a quarter or less of the elements Custom).
  python uia_dialogs.py <bin folder>"""
import ctypes, json, os, subprocess, sys, threading, time, urllib.request
from ctypes import wintypes
from pathlib import Path

user32 = ctypes.windll.user32
# the same list tests\\ide\\dialog_shots.py opens: name, command, its arguments
DIALOGS = [
    ('options', 'tools.options', {}),
    ('editorOptions', 'tools.editorOptions', {}),
    ('debuggerOptions', 'tools.debuggerOptions', {}),
    ('formatterOptions', 'tools.formatterOptions', {}),
    ('importDelphi', 'tools.importDelphiSettings', {}),
    ('configureTools', 'tools.configureTools', {}),
    ('repository', 'tools.repository', {}),
    ('templateLibraries', 'tools.templateLibraries', {}),
    ('installPackages', 'component.installPackages', {}),
    ('packageEditor', 'component.packageEditor', {}),
    ('newComponent', 'component.new', {}),
    ('installComponent', 'component.install', {}),
    ('importComponent', 'component.import', {}),
    ('newCustomize', 'file.new.customize', {}),
    ('favorite', 'file.openFavorite.properties', {}),
    ('toolbarsCustomize', 'view.toolbars.customize', {}),
    ('desktopsSetDebug', 'view.desktops.setDebug', {}),
    ('desktopsStartup', 'view.desktops.startup', {}),
    ('desktopsDelete', 'view.desktops.delete', {}),
    ('dependencies', 'project.dependencies', {}),
    ('resources', 'project.resources', {}),
    ('information', 'project.information', {}),
    ('findInFiles', 'search.findInFiles', {}),
    ('find', 'search.find', {}),
    ('replace', 'search.replace', {}),
    ('cleanUses', 'refactor.cleanUses', {}),
    ('rename', 'refactor.rename', {}),
    ('declareVariable', 'refactor.declareVariable', {}),
    ('extractStrings', 'refactor.extractAllStrings', {}),
    ('runParameters', 'run.parameters', {}),
    ('about', 'help.about', {}),
] + [('options%d' % page, 'ide.optionsPage', {'page': page}) for page in range(23)]

# the dialogs with a path box: its browse button must be there, inside the box
BROWSING = {'findInFiles', 'newComponent', 'installComponent', 'runParameters'}

bindir = Path(sys.argv[1])
# python uia_dialogs.py <bin> [name,name,...]: those dialogs only
wanted = sys.argv[2].split(',') if len(sys.argv) > 2 else None
root = bindir.parent
work = root / 'out' / 'uiadialogs'
out = root / 'out' / 'uia_dialog.json'
import shutil
shutil.rmtree(work, ignore_errors=True)
shutil.copytree(root.parent / 'samples' / 'customers', work, ignore=shutil.ignore_patterns('out', 'Unit1.pas'))
env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def call(command, params=None, timeout=60):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': 'ide/call',
                       'params': {'command': command, 'args': params or {}}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def windows():
    found = {}

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def each(hwnd, _):
        pid = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        if pid.value == proc.pid and user32.IsWindowVisible(hwnd):
            title = ctypes.create_unicode_buffer(200)
            user32.GetWindowTextW(hwnd, title, 200)
            found[hwnd] = title.value
        return True
    user32.EnumWindows(each, 0)
    return found


def tree(hwnd):
    subprocess.run(['powershell', '-NoProfile', '-File', str(root / 'tools' / 'uia' / 'uia.ps1'), '-Hwnd', str(hwnd),
                    '-Out', str(out), '-Do', 'tree'], check=True, timeout=300)
    return json.load(open(out, encoding='utf-8-sig'))['steps'][0]['elements']


failures = 0
try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http') and any(t.startswith('lumiStudio') for t in windows().values()):
            break
    time.sleep(5)
    call('ide.openFolder', {'path': str(work)})
    time.sleep(2)
    call('ide.openFile', {'path': str(work / 'CustomersApp.pas')})
    time.sleep(2)
    before = set(windows())
    main = [h for h, t in windows().items() if t.startswith('lumiStudio')][0]
    base = len(tree(main))
    for name, command, args in DIALOGS:
        if wanted and name not in wanted:
            continue
        threading.Thread(target=lambda c=command, a=args: call(c, a, timeout=300), daemon=True).start()
        dialog = None
        for _ in range(40):
            time.sleep(0.25)
            new = [h for h in windows() if h not in before]
            if new:
                dialog = new[0]
                break
        target = dialog or main
        time.sleep(1.5)
        elements = tree(target)
        shown = elements if dialog else elements[base:] if len(elements) > base else elements
        if shown and shown[0].get('class') == '#32770':
            # the system's own message box (a command that has nothing to work on says so): Windows' controls, not ours
            print('skip %s: a system message box' % name)
            user32.PostMessageW(dialog, 0x0010, 0, 0)
            time.sleep(1.2)
            continue
        unnamed = [e for e in shown if not e.get('id')]
        custom = [e for e in shown if e.get('type') == 'Custom']
        # a path box's browse button is inside the box (TButtonEdit's own button, id Browse), not a '...' button beside it
        browse_inside = [e for e in shown if e.get('id') == 'Browse']
        browse_beside = [e for e in shown if e.get('type') == 'Button' and e.get('name') in ('...', '....')]
        ok = len(shown) > 1 and not unnamed and len(custom) * 4 <= len(shown) and not browse_beside and \
            (name not in BROWSING or browse_inside)
        print('%s %s: %d elements, %d without id, %d Custom, %d browse inside, %d beside%s' % ('ok  ' if ok else 'FAIL',
              name, len(shown), len(unnamed), len(custom), len(browse_inside), len(browse_beside),
              '' if dialog else ' (inside the window)'))
        if not ok:
            print('     ', [(e.get('type'), e.get('class'), e.get('name')) for e in shown[:3]])
            print('      without id:', [(e.get('type'), e.get('class'), e.get('name')) for e in unnamed[:5]])
            print('      edits:', [(e.get('type'), e.get('class'), e.get('id'), e.get('name')) for e in shown
                                   if e.get('type') in ('Edit', 'Button') or 'Edit' in (e.get('class') or '')][:12])
        failures += 0 if ok else 1
        if dialog:
            user32.PostMessageW(dialog, 0x0010, 0, 0)
        else:
            user32.SetForegroundWindow(main)
            user32.PostMessageW(main, 0x0100, 0x1B, 0)
            user32.PostMessageW(main, 0x0101, 0x1B, 0)
        time.sleep(1.2)
finally:
    proc.kill()
sys.exit(1 if failures else 0)
