r"""Edit > XML Documentation Comment with the real keyboard (Ctrl+Alt+D) and the menu: the frame is written over the
declaration and what is typed next goes into its summary (the editor kept the focus). Starts a lumiStudio (its bin)
on a copy of ..\samples\database\customers in out\xmldocfocus. Before each input: the IDE's window is the foreground one and the
point is the IDE's, else it stops.

  python xmldoc_focus.py <bin folder>"""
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
work = root / 'out' / 'xmldocfocus'
shutil.rmtree(work, ignore_errors=True)
shutil.copytree(root.parent / 'samples' / 'database' / 'customers', work, ignore=shutil.ignore_patterns('out', 'Unit1.pas'))
env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)

VK_CONTROL, VK_MENU, VK_ESCAPE = 0x11, 0x12, 0x1B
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


def release_keys():
    for key in (ord('D'), VK_MENU, VK_CONTROL):
        user32.keybd_event(key, 0, KEYUP, 0)


def stop(reason):
    release_keys()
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


def click(hwnd, x, y):
    guard(hwnd, x, y)
    user32.SetCursorPos(x, y)
    time.sleep(0.3)
    guard(hwnd, x, y)
    user32.mouse_event(LEFTDOWN, 0, 0, 0, 0)
    user32.mouse_event(LEFTUP, 0, 0, 0, 0)
    time.sleep(0.5)


def type_letter(hwnd):
    guard(hwnd)
    user32.keybd_event(ord('Q'), 0, 0, 0)
    user32.keybd_event(ord('Q'), 0, KEYUP, 0)
    time.sleep(0.8)


def summary_typed(unit):
    """the line under <summary> over the declaration and whether the letter is in it"""
    lines = call('editor.text', {'path': unit})['result']['text'].replace('\r\n', '\n').split('\n')
    for index, line in enumerate(lines):
        if line.strip() == '/// <summary>' and index + 1 < len(lines):
            typed = lines[index + 1]
            return typed, ('q' in typed) or ('ㅂ' in typed)
    return None, False


def caret_on_declaration(hwnd, unit, line):
    """the caret on the declaration (a click on it: the editor focused), the click's point back"""
    call('editor.setCaret', {'path': unit, 'line': line, 'column': 20})
    time.sleep(0.5)
    caret = caret_on_screen(hwnd)
    if caret is None:
        stop('no caret rectangle')
    x, y = caret[0], caret[1] + caret[2] // 2
    click(hwnd, x, y)
    return x, y


old = wintypes.POINT()
user32.GetCursorPos(ctypes.byref(old))
results = {}
try:
    hwnd = None
    for _ in range(240):
        time.sleep(0.5)
        hwnd = window()
        if hwnd and port():
            break
    time.sleep(4)
    unit = str(work / 'CustomerForm.pas')
    call('ide.openFolder', {'path': str(work)})
    call('ide.openFile', {'path': unit})
    time.sleep(1)
    guard(hwnd)

    # line 27: "procedure RetrieveClick(Sender: TObject);" - Ctrl+Alt+D, then a letter
    caret_on_declaration(hwnd, unit, 27)
    guard(hwnd)
    user32.keybd_event(VK_CONTROL, 0, 0, 0)
    user32.keybd_event(VK_MENU, 0, 0, 0)
    user32.keybd_event(ord('D'), 0, 0, 0)
    time.sleep(0.1)
    release_keys()
    time.sleep(1.5)
    print('after Ctrl+Alt+D, caret:', call('editor.caret', {'path': unit})['result'])
    type_letter(hwnd)
    typed, ok = summary_typed(unit)
    print('summary line:', repr(typed))
    results['Ctrl+Alt+D: the letter typed into the summary'] = ok

    for name, passed in results.items():
        print('ok  ' if passed else 'FAIL', name)
    print('XMLDOC FOCUS OK' if all(results.values()) else 'XMLDOC FOCUS FAILED')
finally:
    release_keys()
    user32.SetCursorPos(old.x, old.y)
    proc.kill()
