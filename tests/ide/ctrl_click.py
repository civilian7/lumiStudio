r"""Ctrl+click with the real mouse and keyboard: Ctrl held over a name in the editor underlines it (the window's
part around it captured to a png, before and with Ctrl), the click goes to its declaration. Starts a lumiStudio (its
bin) on a copy of ..\samples\database\customers in out\ctrlclick. Before each input: the IDE's window is the foreground one and
the point is the IDE's, else it stops.

  python ctrl_click.py <bin folder>"""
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

from PIL import ImageGrab

user32 = ctypes.windll.user32
bindir = Path(sys.argv[1])
root = bindir.parent
work = root / 'out' / 'ctrlclick'
shutil.rmtree(work, ignore_errors=True)
shutil.copytree(root.parent / 'samples' / 'database' / 'customers', work, ignore=shutil.ignore_patterns('out'))
env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)

VK_CONTROL = 0x11
KEYUP = 0x2
LEFTDOWN, LEFTUP = 0x2, 0x4


class GUITHREADINFO(ctypes.Structure):
    _fields_ = [('cbSize', wintypes.DWORD), ('flags', wintypes.DWORD), ('hwndActive', wintypes.HWND),
                ('hwndFocus', wintypes.HWND), ('hwndCapture', wintypes.HWND), ('hwndMenuOwner', wintypes.HWND),
                ('hwndMoveSize', wintypes.HWND), ('hwndCaret', wintypes.HWND), ('rcCaret', wintypes.RECT)]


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


def stop(reason):
    user32.keybd_event(VK_CONTROL, 0, KEYUP, 0)
    print('STOP:', reason)
    proc.kill()
    sys.exit(2)


def guard(hwnd, x=None, y=None):
    if user32.GetForegroundWindow() != hwnd:
        title = ctypes.create_unicode_buffer(80)
        user32.GetWindowTextW(user32.GetForegroundWindow(), title, 80)
        stop('the IDE is not the foreground window (%s)' % ascii(title.value))
    if x is not None and user32.GetAncestor(user32.WindowFromPoint(wintypes.POINT(x, y)), 2) != hwnd:
        stop('the point (%d, %d) is not the IDE\'s' % (x, y))


def bring_forward(hwnd):
    rect = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(rect))
    point = wintypes.POINT((rect.left + rect.right) // 2, (rect.top + rect.bottom) // 2)
    if user32.GetAncestor(user32.WindowFromPoint(point), 2) != hwnd:
        return
    user32.SetCursorPos(point.x, point.y)
    time.sleep(0.2)
    user32.mouse_event(LEFTDOWN, 0, 0, 0, 0)
    user32.mouse_event(LEFTUP, 0, 0, 0, 0)
    time.sleep(0.5)


def move_to(hwnd, x, y):
    guard(hwnd, x, y)
    start = wintypes.POINT()
    user32.GetCursorPos(ctypes.byref(start))
    for step in range(1, 11):
        user32.SetCursorPos(start.x + (x - start.x) * step // 10, start.y + (y - start.y) * step // 10)
        time.sleep(0.03)
    time.sleep(0.6)


def caret_on_screen(hwnd):
    """the system caret's rectangle (the editor keeps it for the IME) on the screen"""
    info = GUITHREADINFO()
    info.cbSize = ctypes.sizeof(GUITHREADINFO)
    thread = user32.GetWindowThreadProcessId(hwnd, None)
    if not user32.GetGUIThreadInfo(thread, ctypes.byref(info)) or not info.hwndCaret:
        return None
    top_left = wintypes.POINT(info.rcCaret.left, info.rcCaret.top)
    user32.ClientToScreen(info.hwndCaret, ctypes.byref(top_left))
    return top_left.x, top_left.y, info.rcCaret.bottom - info.rcCaret.top


def grab(x, y, name):
    image = ImageGrab.grab(bbox=(x - 120, y - 14, x + 220, y + 26))
    path = root / 'out' / ('ctrlclick-%s.png' % name)
    image.save(path)
    return path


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
    unit = str(work / 'CustomerForm.pas')
    call('ide.openFolder', {'path': str(work)})
    call('ide.openFile', {'path': unit})
    time.sleep(1)
    bring_forward(hwnd)
    guard(hwnd)
    # line 48: "procedure TCustomerForm.ThemeClick(...)" - the name from column 11
    call('editor.setCaret', {'path': unit, 'line': 48, 'column': 14})
    time.sleep(0.5)
    caret = caret_on_screen(hwnd)
    if caret is None:
        stop('no caret rectangle')
    x, y, height = caret[0] + 2, caret[1] + caret[2] // 2, caret[2]
    print('the name at', x, y)
    # away from the caret's line first, so the move onto the word is a real one
    move_to(hwnd, x, y + 4 * height)
    move_to(hwnd, x, y)
    plain = grab(x, y, 'plain')
    guard(hwnd, x, y)
    user32.keybd_event(VK_CONTROL, 0, 0, 0)
    time.sleep(0.6)
    linked = grab(x, y, 'ctrl')
    cursor_info = (ctypes.c_uint32 * 6)()
    cursor_info[0] = 24
    hand = user32.LoadCursorW(None, 32649)
    user32.GetCursorInfo(ctypes.byref(cursor_info))
    hand_shown = cursor_info[2] == (hand & 0xFFFFFFFF)
    guard(hwnd, x, y)
    user32.mouse_event(LEFTDOWN, 0, 0, 0, 0)
    user32.mouse_event(LEFTUP, 0, 0, 0, 0)
    time.sleep(0.2)
    user32.keybd_event(VK_CONTROL, 0, KEYUP, 0)
    time.sleep(1.5)
    after = call('editor.caret', {'path': unit})['result']
    print('caret after the click:', after)
    print('images:', plain, linked)
    checks = {
        'the hand over the name with Ctrl': hand_shown,
        'the click went to the declaration (line 13)': after['line'] == 13,
    }
    for name, ok in checks.items():
        print('ok  ' if ok else 'FAIL', name)
    print('CTRL CLICK OK' if all(checks.values()) else 'CTRL CLICK FAILED')
finally:
    user32.keybd_event(VK_CONTROL, 0, KEYUP, 0)
    user32.SetCursorPos(old.x, old.y)
    proc.kill()
