"""Alt+F12 with the real keyboard on a form: to its text and back (user: the way back did nothing).
Starts a lumiStudio (its bin) on a copy of ..\\samples\\database\\customers in out\\formtext, opens CustomerForm.form, presses
Alt+F12, reads the IDE's state over its command server (the focused control), presses Alt+F12 again, reads it again.
Before each key: the IDE's window is the foreground one, else it stops (a key must not reach another program).

  python form_text_keys.py <bin folder>"""
import ctypes
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.request
from ctypes import wintypes
from pathlib import Path

user32 = ctypes.windll.user32
bindir = Path(sys.argv[1])
root = bindir.parent
work = root / 'out' / 'formtext'
shutil.rmtree(work, ignore_errors=True)
shutil.copytree(root.parent / 'samples' / 'database' / 'customers', work, ignore=shutil.ignore_patterns('out'))
env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


def window():
    found = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def each(handle, _):
        pid = wintypes.DWORD()
        user32.GetWindowThreadProcessId(handle, ctypes.byref(pid))
        title = ctypes.create_unicode_buffer(64)
        user32.GetWindowTextW(handle, title, 64)
        if pid.value == proc.pid and user32.IsWindowVisible(handle) and title.value == 'lumiStudio':
            found.append(handle)
        return True
    user32.EnumWindows(each, 0)
    return found[0] if found else None


def port():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8'))['http'] if info.exists() else None


def token():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8'))['token'] if info.exists() else None


def call(command, args=None):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': 'ide/call',
                       'params': {'command': command, 'args': args or {}}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % port(), body, {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + token()})
    return json.loads(urllib.request.urlopen(request, timeout=30).read().decode('utf-8'))


def bring_forward(hwnd):
    """a click in the middle of the IDE's window (the editor area: the form there), when the point is the IDE's (the
    title bar's tools open dialogs)"""
    rect = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(rect))
    point = wintypes.POINT((rect.left + rect.right) // 2, (rect.top + rect.bottom) // 2)
    under = user32.GetAncestor(user32.WindowFromPoint(point), 2)
    if under != hwnd:
        title = ctypes.create_unicode_buffer(80)
        user32.GetWindowTextW(under, title, 80)
        print('not clicked: at', point.x, point.y, 'is', hex(under or 0), ascii(title.value), '- the IDE is', hex(hwnd))
        return
    old = wintypes.POINT()
    user32.GetCursorPos(ctypes.byref(old))
    user32.SetCursorPos(point.x, point.y)
    time.sleep(0.2)
    user32.mouse_event(0x2, 0, 0, 0, 0)
    user32.mouse_event(0x4, 0, 0, 0, 0)
    user32.SetCursorPos(old.x, old.y)
    time.sleep(0.5)


def alt_f12(hwnd):
    if user32.GetForegroundWindow() != hwnd:
        bring_forward(hwnd)
    if user32.GetForegroundWindow() != hwnd:
        title = ctypes.create_unicode_buffer(80)
        user32.GetWindowTextW(user32.GetForegroundWindow(), title, 80)
        print('foreground:', ascii(title.value))
        print('STOP: the IDE is not the foreground window')
        proc.kill()
        sys.exit(2)
    user32.keybd_event(0x12, 0, 0, 0)          # Alt down
    user32.keybd_event(0x7B, 0, 0, 0)          # F12
    user32.keybd_event(0x7B, 0, 2, 0)
    user32.keybd_event(0x12, 0, 2, 0)          # Alt up
    time.sleep(1.5)


try:
    hwnd = None
    for _ in range(120):
        time.sleep(0.5)
        hwnd = window()
        if hwnd and port():
            break
    time.sleep(4)
    call('ide.openFolder', {'path': str(work)})
    call('ide.openFile', {'path': str(work / 'CustomerForm.form')})
    time.sleep(2)
    bring_forward(hwnd)
    def show(what):
        ide = call('ide.state')['result']
        design = call('designer.state').get('result', {})
        print(what, 'focused:', ide.get('focused'), '| as text:', design.get('asText'), '| caption:',
              design.get('caption'), '| modified:', design.get('modified'))
        return design

    def change_outside(old, new):
        """the form file edited by another program: a caption replaced"""
        form = work / 'CustomerForm.form'
        text = form.read_text(encoding='utf-8')
        assert old in text, old
        time.sleep(1.1)     # a newer file time
        form.write_text(text.replace(old, new, 1), encoding='utf-8')
        time.sleep(2)

    first = show('opened  ')
    caption = first.get('caption')
    alt_f12(hwnd)
    to_text = show('alt+f12 ')
    change_outside('"%s"' % caption, '"Outside1"')
    in_text = show('outside ')
    alt_f12(hwnd)
    back = show('alt+f12 ')
    change_outside('"Outside1"', '"Outside2"')
    in_design = show('outside ')
    checks = {
        'Alt+F12 to the text': to_text.get('asText') is True,
        'outside change shown in the text': '"Outside1"' in (in_text.get('text') or ''),
        'Alt+F12 back to the form': back.get('asText') is False and back.get('caption') == 'Outside1',
        'outside change in the design': in_design.get('caption') == 'Outside2' and in_design.get('modified') is False,
    }
    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('FORM TEXT OK' if all(checks.values()) else 'FORM TEXT FAILED')
finally:
    proc.kill()
