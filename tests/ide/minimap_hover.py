r"""The minimap preview with the real mouse: the cursor moved (no click) onto an editor's minimap shows the
preview without taking the IDE out of the front, moved off it hides it. Starts a lumiStudio (its bin) on a copy of
..\samples\database\customers in out\minimaphover. Before each move: the IDE's window is the foreground one, else it stops.

  python minimap_hover.py <bin folder>"""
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
work = root / 'out' / 'minimaphover'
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
    """a click in the middle of the IDE's window (the editor), when the point is the IDE's"""
    rect = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(rect))
    point = wintypes.POINT((rect.left + rect.right) // 2, (rect.top + rect.bottom) // 2)
    if user32.GetAncestor(user32.WindowFromPoint(point), 2) != hwnd:
        return
    old = wintypes.POINT()
    user32.GetCursorPos(ctypes.byref(old))
    user32.SetCursorPos(point.x, point.y)
    time.sleep(0.2)
    user32.mouse_event(0x2, 0, 0, 0, 0)
    user32.mouse_event(0x4, 0, 0, 0, 0)
    user32.SetCursorPos(old.x, old.y)
    time.sleep(0.5)


def guard(hwnd):
    if user32.GetForegroundWindow() != hwnd:
        title = ctypes.create_unicode_buffer(80)
        user32.GetWindowTextW(user32.GetForegroundWindow(), title, 80)
        print('foreground:', ascii(title.value))
        print('STOP: the IDE is not the foreground window')
        proc.kill()
        sys.exit(2)


def move_to(hwnd, x, y):
    """the real cursor moved there in steps (no button): Windows sends the moves"""
    guard(hwnd)
    start = wintypes.POINT()
    user32.GetCursorPos(ctypes.byref(start))
    for step in range(1, 11):
        user32.SetCursorPos(start.x + (x - start.x) * step // 10, start.y + (y - start.y) * step // 10)
        time.sleep(0.03)
    time.sleep(1.0)


old = wintypes.POINT()
user32.GetCursorPos(ctypes.byref(old))
try:
    hwnd = None
    for _ in range(120):
        time.sleep(0.5)
        hwnd = window()
        if hwnd and port():
            break
    time.sleep(4)
    call('ide.openFolder', {'path': str(work)})
    call('ide.openFile', {'path': str(work / 'CustomerForm.pas')})
    state = call('minimap.preview.state')['result']
    if state['right'] == 0:
        call('view.minimap')
    time.sleep(1)
    bring_forward(hwnd)
    guard(hwnd)
    state = call('minimap.preview.state')['result']
    print('minimap', state['left'], state['top'], state['right'], state['bottom'])
    middle_x = (state['left'] + state['right']) // 2
    move_to(hwnd, middle_x, state['top'] + 6)
    over = call('minimap.preview.state')['result']
    print('over the minimap:', over)
    foreground_kept = user32.GetForegroundWindow() == hwnd
    move_to(hwnd, state['left'] - 300, state['top'] + 100)
    away = call('minimap.preview.state')['result']
    print('away:', away)
    checks = {
        'shown over the minimap': over['showing'] is True and over['line'] >= 0,
        'the IDE stays in front': foreground_kept,
        'hidden off the minimap': away['showing'] is False,
    }
    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('MINIMAP HOVER OK' if all(checks.values()) else 'MINIMAP HOVER FAILED')
finally:
    user32.SetCursorPos(old.x, old.y)
    proc.kill()
