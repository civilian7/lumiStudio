"""Open the IDE's dialogs one by one through its API and capture each (no keyboard or mouse: WM_CLOSE closes it).

python tests\\ide\\dialog_shots.py <bin> [name,name,...]   -> out\\dialogshots\\<name>.png
"""
import ctypes, json, os, shutil, subprocess, sys, threading, time, urllib.request
from ctypes import wintypes
from pathlib import Path

user32 = ctypes.windll.user32
user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))

# name, command, its arguments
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
    # what another program may not do unasked (IdeOutsideGuard): closed, it is refused
    ('outsideAsk', 'git.commit', {'message': 'Totals of a month'}),
] + [('options%d' % page, 'ide.optionsPage', {'page': page}) for page in range(29)]

bindir = Path(sys.argv[1])
wanted = sys.argv[2].split(',') if len(sys.argv) > 2 else None
root = bindir.parent
outdir = root / 'out' / 'dialogshots'
work = outdir / 'work'
shutil.rmtree(outdir, ignore_errors=True)
outdir.mkdir(parents=True)
shutil.copytree(root.parent / 'samples' / 'customers', work, ignore=shutil.ignore_patterns('out', 'Unit1.pas'))
env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
# the user's recent lists, put back at the end (the sample opened here is not theirs)
kept = {path: path.read_bytes() for path in ((Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'lumiStudio' / name)
                                             for name in ('recent.txt', 'recentfiles.txt')) if path.exists()}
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


def capture(hwnd, name):
    # LUMI_SHOT_PRINT=1: the window as it paints itself (PrintWindow), whatever is over it on the screen - for the
    # layout; a screen copy otherwise (what the user sees: PrintWindow makes it paint now, which can hide a bug)
    if os.environ.get('LUMI_SHOT_PRINT') == '1':
        from PIL import Image
        gdi32 = ctypes.windll.gdi32
        r = wintypes.RECT()
        user32.GetWindowRect(hwnd, ctypes.byref(r))
        w, ht = r.right - r.left, r.bottom - r.top
        dc = user32.GetDC(hwnd)
        mem = gdi32.CreateCompatibleDC(dc)
        bmp = gdi32.CreateCompatibleBitmap(dc, w, ht)
        gdi32.SelectObject(mem, bmp)
        user32.PrintWindow(hwnd, mem, 2)
        buf = ctypes.create_string_buffer(w * ht * 4)

        class BIH(ctypes.Structure):
            _fields_ = [('a', wintypes.DWORD), ('w', ctypes.c_long), ('h', ctypes.c_long), ('p', wintypes.WORD),
                        ('b', wintypes.WORD), ('c', wintypes.DWORD), ('s', wintypes.DWORD), ('x', ctypes.c_long),
                        ('y', ctypes.c_long), ('u', wintypes.DWORD), ('i', wintypes.DWORD)]
        bi = BIH(ctypes.sizeof(BIH), w, -ht, 1, 32, 0, 0, 0, 0, 0, 0)
        gdi32.GetDIBits(mem, bmp, 0, ht, buf, ctypes.byref(bi), 0)
        Image.frombuffer('RGBA', (w, ht), buf, 'raw', 'BGRA', 0, 1).convert('RGB').save(str(outdir / (name + '.png')))
        gdi32.DeleteObject(bmp)
        gdi32.DeleteDC(mem)
        user32.ReleaseDC(hwnd, dc)
        return
    rect = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(rect))
    subprocess.run(['powershell', '-NoProfile', '-Command',
                    'Add-Type -AssemblyName System.Drawing;'
                    '$i=New-Object System.Drawing.Bitmap %d,%d;' % (rect.right - rect.left, rect.bottom - rect.top) +
                    '$g=[System.Drawing.Graphics]::FromImage($i);'
                    '$g.CopyFromScreen(%d,%d,0,0,$i.Size);' % (rect.left, rect.top) +
                    '$i.Save("%s")' % (outdir / (name + '.png'))], timeout=30)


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
        if not dialog:
            # a small dialog is drawn inside the main window: capture that, Esc (posted) closes it
            main = [h for h, t in windows().items() if t.startswith('lumiStudio')]
            if not main:
                print('no dialog:', name)
                continue
            user32.SetForegroundWindow(main[0])
            time.sleep(1.2)
            capture(main[0], name + '_inside')
            user32.PostMessageW(main[0], 0x0100, 0x1B, 0)
            user32.PostMessageW(main[0], 0x0101, 0x1B, 0)
            time.sleep(1)
            print('captured inside', name)
            continue
        user32.SetForegroundWindow(dialog)
        time.sleep(1.2)
        capture(dialog, name)
        user32.PostMessageW(dialog, 0x0010, 0, 0)
        for _ in range(20):
            time.sleep(0.25)
            if dialog not in windows():
                break
        time.sleep(0.5)
        print('captured', name, '-', windows().get(dialog, ''))
finally:
    proc.kill()
    proc.wait(10)
    for path, content in kept.items():
        path.write_bytes(content)
