r"""The main menu's keyboard as Windows' own menus, with the real keyboard (SC's MenuKeysProbe, for lumiStudio):

- F10 or Alt alone highlights the first menu on the bar and opens nothing; Left/Right move along the bar, Down,
  Up, Enter or a menu's letter open it, Esc / F10 / Alt leave
- a menu opened by the keyboard has its first item highlighted (Alt+letter, Down on the bar, Right to the next menu,
  Right or Enter into a submenu)
- Left in a submenu goes back to its parent item, Esc closes one level; Esc in a top menu goes back to the bar
- a menu up takes neither the activation nor the focus: the IDE's window stays the active one

  python menu_keys.py <bin folder>

Each step: keys, then the IDE's answer (menu.hot) and the window active in its thread. Prints ok/FAIL per step,
exit 1 on a failure. It takes the keyboard: before each key the IDE must be the foreground window, or it stops
(real-input-foreground-guard)."""
import ctypes
import json
import os
import subprocess
import sys
import time
import urllib.request
from ctypes import wintypes
from pathlib import Path

user32 = ctypes.windll.user32

bindir = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / 'bin').resolve()
root = bindir.parent
env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)

VK_RETURN, VK_MENU, VK_ESCAPE, VK_LEFT, VK_RIGHT, VK_DOWN, VK_F10 = 0x0D, 0x12, 0x1B, 0x25, 0x27, 0x28, 0x79


class Stop(Exception):
    pass


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def call(command, params=None, timeout=30):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': 'ide/call',
                       'params': {'command': command, 'args': params or {}}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8')).get('result', {})


def main_window():
    found = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def each(hwnd, _):
        pid = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        title = ctypes.create_unicode_buffer(200)
        user32.GetWindowTextW(hwnd, title, 200)
        if pid.value == proc.pid and user32.IsWindowVisible(hwnd) and title.value.startswith('lumiStudio'):
            found.append(hwnd)
        return True
    user32.EnumWindows(each, 0)
    return found[0] if found else None


def foreground_is_ide():
    pid = wintypes.DWORD()
    user32.GetWindowThreadProcessId(user32.GetForegroundWindow(), ctypes.byref(pid))
    return pid.value == proc.pid


def bring_to_front():
    hwnd = main_window()
    for _ in range(3):
        if foreground_is_ide():
            return
        user32.ShowWindow(hwnd, 6)
        time.sleep(0.4)
        user32.ShowWindow(hwnd, 3)
        user32.SetForegroundWindow(hwnd)
        time.sleep(0.8)
    if not foreground_is_ide():
        raise Stop('lumiStudio could not be brought to the front')


def press(vk, extended=False, up=True, down=True):
    if not foreground_is_ide():
        raise Stop('the foreground window is not lumiStudio - stopped (something else took the keyboard)')
    flags = 1 if extended else 0
    if down:
        user32.keybd_event(vk, 0, flags, 0)
        time.sleep(0.03)
    if up:
        user32.keybd_event(vk, 0, flags | 2, 0)
    time.sleep(0.25)


class GUITHREADINFO(ctypes.Structure):
    _fields_ = [('cbSize', wintypes.DWORD), ('flags', wintypes.DWORD), ('hwndActive', wintypes.HWND),
                ('hwndFocus', wintypes.HWND), ('hwndCapture', wintypes.HWND), ('hwndMenuOwner', wintypes.HWND),
                ('hwndMoveSize', wintypes.HWND), ('hwndCaret', wintypes.HWND), ('rcCaret', wintypes.RECT)]


def active_window():
    """the active window of the IDE's UI thread (the one whose caption shows active)"""
    info = GUITHREADINFO()
    info.cbSize = ctypes.sizeof(GUITHREADINFO)
    thread = user32.GetWindowThreadProcessId(main_window(), None)
    user32.GetGUIThreadInfo(thread, ctypes.byref(info))
    return info.hwndActive


def describe(hwnd):
    klass = ctypes.create_unicode_buffer(100)
    user32.GetClassNameW(hwnd, klass, 100)
    return '%s (%s)' % (hwnd, klass.value)


failures = []


def check(name, condition, detail):
    print(('ok   ' if condition else 'FAIL ') + name + ': ' + str(detail))
    if not condition:
        failures.append(name)


def hot():
    time.sleep(0.15)
    return call('menu.hot', timeout=10)


def leave_menus():
    for _ in range(5):
        now = hot()
        if not now.get('open') and not now.get('bar'):
            return
        press(VK_ESCAPE)


def to_menu(menu):
    """F10, then Right until the bar highlights the menu (file, edit ...)"""
    press(VK_F10)
    for _ in range(15):
        if hot().get('menu') == menu:
            return True
        press(VK_RIGHT, True)
    return False


def first_command(items):
    for item in items:
        if item != '-' and item.get('enabled', True):
            return item.get('command') or item.get('title')
    return None


def main():
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http') and main_window():
            break
    time.sleep(5)
    # a unit open: the menus enabled as when editing (with no file open the Edit menu is off and Right skips it)
    call('ide.openFile', {'path': str(root.parent / 'samples' / 'database' / 'customers' / 'CustomerSelfTest.pas')})
    time.sleep(2)
    bring_to_front()
    ide = main_window()
    titles = [call('menu.items', {'menu': m})['items'] for m in ('file', 'edit')]
    file_title, edit_first = None, first_command(titles[1])

    # F10: the bar highlighted, nothing open, the IDE still active
    press(VK_F10)
    now = hot()
    check('F10 highlights the first menu, opens none', now.get('bar') and not now.get('open'), now)
    file_title = now.get('title')
    check('F10: the IDE window stays active', active_window() == ide, describe(active_window()))
    # Right along the bar
    press(VK_RIGHT, True)
    now = hot()
    check('Right moves along the bar', now.get('bar') and now.get('title') not in (None, file_title), now)
    # Down opens it, its first item highlighted
    press(VK_DOWN, True)
    now = hot()
    check('Down opens the menu with its first item highlighted', now.get('open') and now.get('command') == edit_first,
          '%s, first %s' % (now, edit_first))
    check('a menu up: the IDE window stays active', active_window() == ide, describe(active_window()))
    # Esc in the top menu: back to the bar; Esc again: out
    press(VK_ESCAPE)
    now = hot()
    check('Esc in the top menu goes back to the bar', now.get('bar') and not now.get('open'), now)
    press(VK_ESCAPE)
    now = hot()
    check('Esc on the bar leaves the menus', not now.get('bar') and not now.get('open'), now)

    # Alt alone: the bar; Alt again: out (and no window menu)
    press(VK_MENU)
    now = hot()
    check('Alt alone highlights the bar', now.get('bar') and not now.get('open'), now)
    press(VK_MENU)
    now = hot()
    check('Alt again leaves the menus', not now.get('bar') and not now.get('open'), now)
    check('Alt: the IDE window stays active (no window menu)', active_window() == ide and foreground_is_ide(),
          describe(active_window()))

    # F10 then F10: out
    press(VK_F10)
    press(VK_F10)
    now = hot()
    check('F10 again leaves the menus', not now.get('bar') and not now.get('open'), now)

    # Alt+E: Edit open, its first item highlighted; Right: the next menu, its first item highlighted
    user32.keybd_event(VK_MENU, 0, 0, 0)
    time.sleep(0.05)
    press(ord('E'))
    user32.keybd_event(VK_MENU, 0, 2, 0)
    now = hot()
    check('Alt+letter opens the menu with its first item highlighted', now.get('open') and now.get('command') == edit_first,
          '%s, first %s' % (now, edit_first))
    leave_menus()

    # a submenu: Right into it (its first item highlighted), Left back to the parent item
    view = call('menu.items', {'menu': 'view'})['items']

    parent = next((i for i in view if i != '-' and 'items' in i and i.get('enabled', True)), None)
    if parent is None:
        check('a submenu in View', False, 'none')
    else:
        to_menu('view')
        press(VK_DOWN, True)
        for _ in range(60):
            now = hot()
            if now.get('submenu') and now.get('title') == parent['title']:
                break
            press(VK_DOWN, True)
        press(VK_RIGHT, True)
        now = hot()
        sub_first = first_command(parent['items'])
        check('Right into a submenu highlights its first item', now.get('command') == sub_first,
              '%s, first %s' % (now, sub_first))
        press(VK_LEFT, True)
        now = hot()
        check('Left in a submenu goes back to its parent item', now.get('open') and now.get('title') == parent['title'],
              now)
        press(VK_ESCAPE)
        now = hot()
        check('Esc closes one level (the top menu: back to the bar)', now.get('bar') and not now.get('open'), now)
        leave_menus()


try:
    main()
except Stop as reason:
    print('STOPPED', reason)
    failures.append('stopped')
finally:
    try:
        leave_menus()
    except Exception:
        pass
    proc.kill()
print('MENU KEYS', 'OK' if not failures else 'FAIL', '%d failure(s)' % len(failures))
sys.exit(1 if failures else 0)
