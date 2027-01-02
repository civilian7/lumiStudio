r"""Project Options as one window, with the real mouse and keyboard: a new build configuration (named 77 - digits, so
the IME's language does not matter) made the active one in Configuration Manager, then the target switched to the new projects' defaults - what
was typed is written to the project's .lumiproj and the window comes back as Default Options, closed with Esc (the
defaults not changed). Works on a copy of ..\samples\database\customers in out\optionstarget\work.

  python project_options_target.py <bin folder>

It takes the keyboard and the mouse: before each input the dialog must be the foreground window and the point to
click inside it, or it stops (real-input-foreground-guard)."""
import ctypes
import json
import os
import shutil
import subprocess
import sys
import threading
import time
import urllib.request
from ctypes import wintypes
from pathlib import Path

user32 = ctypes.windll.user32
user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))

bindir = Path(sys.argv[1])
root = bindir.parent
outdir = root / 'out' / 'optionstarget'
work = outdir / 'work'
shutil.rmtree(outdir, ignore_errors=True)
outdir.mkdir(parents=True)
shutil.copytree(root.parent / 'samples' / 'database' / 'customers', work, ignore=shutil.ignore_patterns('out'))
env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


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


def wait_window(prefix, seconds=20):
    for _ in range(int(seconds / 0.25)):
        for hwnd, title in windows().items():
            if title.startswith(prefix):
                return hwnd
        time.sleep(0.25)
    raise Stop('no window "%s" (open: %s)' % (prefix, list(windows().values())))


def guard(hwnd):
    pid = wintypes.DWORD()
    user32.GetWindowThreadProcessId(user32.GetForegroundWindow(), ctypes.byref(pid))
    if pid.value != proc.pid:
        raise Stop('the foreground window is not lumiStudio - stopped')


def key(vk):
    user32.keybd_event(vk, 0, 0, 0)
    time.sleep(0.03)
    user32.keybd_event(vk, 0, 2, 0)
    time.sleep(0.12)


def click(hwnd, x, y):
    """x, y: the dialog's client point in its own (96 dpi) units"""
    guard(hwnd)
    scale = user32.GetDpiForWindow(hwnd) / 96
    point = wintypes.POINT(int(x * scale), int(y * scale))
    user32.ClientToScreen(hwnd, ctypes.byref(point))
    top = user32.GetAncestor(user32.WindowFromPoint(point), 2)
    if top != hwnd:
        raise Stop('the point to click is not on the dialog')
    user32.SetCursorPos(point.x, point.y)
    time.sleep(0.1)
    user32.mouse_event(2, 0, 0, 0, 0)
    time.sleep(0.05)
    user32.mouse_event(4, 0, 0, 0, 0)
    time.sleep(0.5)


def capture(hwnd, name):
    subprocess.run(['powershell', '-NoProfile', '-Command',
                    'Add-Type -AssemblyName System.Windows.Forms,System.Drawing;'
                    '$b=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds;'
                    '$i=New-Object System.Drawing.Bitmap $b.Width,$b.Height;'
                    '$g=[System.Drawing.Graphics]::FromImage($i);$g.CopyFromScreen($b.Location,[System.Drawing.Point]::Empty,$b.Size);'
                    '$i.Save("%s")' % (outdir / (name + '.png'))], timeout=30)


# the top bar (IdeSettings.ProjectOptionsOnce): right of the 180 wide page tree and its line, the target's box from 174 (the pages'
# boxes' left) and Configuration Manager at the right end; in the manager (Medium, 560 wide) its buttons in a column on
# the right
BAR = 182
TARGET = (BAR + 300, 26)
MANAGER = (BAR + 460, 26)
NEW = (424, 30)
ACTIVE = (424, 138)

def main():
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http') and wait_window('lumiStudio'):
            break
    time.sleep(5)
    call('ide.openFolder', {'path': str(work)})
    time.sleep(2)
    main_window = wait_window('lumiStudio')
    user32.ShowWindow(main_window, 6)
    time.sleep(0.4)
    user32.ShowWindow(main_window, 3)
    user32.SetForegroundWindow(main_window)
    time.sleep(0.8)
    # the dialog is modal: its call returns when it closes
    threading.Thread(target=lambda: call('project.options', timeout=300), daemon=True).start()
    dialog = wait_window('프로젝트 옵션')
    user32.SetForegroundWindow(dialog)
    time.sleep(0.8)
    capture(dialog, '1-options')
    click(dialog, *MANAGER)
    manager = wait_window('구성 관리자')
    time.sleep(0.8)
    click(manager, *NEW)
    time.sleep(0.8)
    # the name prompt (Vcl.InputDialog) is not a window of its own: its box has the keyboard
    guard(manager)
    for vk in (0x37, 0x37):
        key(vk)
    key(0x0D)
    time.sleep(0.8)
    # the new one is chosen in the list: made the active one
    click(manager, *ACTIVE)
    capture(manager, '2-new-active')
    print('windows:', list(windows().values()))
    guard(manager)
    key(0x1B)
    time.sleep(0.8)
    # the target: the defaults (the line after the configurations; the list opens on 77, the active one)
    click(dialog, *TARGET)
    time.sleep(0.6)
    key(0x28)
    key(0x0D)
    defaults = wait_window('기본 옵션')
    time.sleep(0.8)
    capture(defaults, '3-defaults')
    user32.SetForegroundWindow(defaults)
    time.sleep(0.4)
    guard(defaults)
    key(0x1B)
    time.sleep(1)
    project = json.loads(next(work.glob('*.lumiproj')).read_text(encoding='utf-8-sig'))
    ok = '77' in project.get('configurations', {}) and project.get('configuration') == '77' and \
        not any(t.startswith('기본 옵션') for t in windows().values())
    print('ok  ' if ok else 'FAIL', 'options target: a configuration made and made active, written on switching to the '
          'defaults; the defaults closed with Esc:', json.dumps(project.get('configurations', {}))[:200],
          project.get('configuration'))
    return ok


result = False
try:
    result = main()
except Stop as reason:
    print('STOPPED', reason)
finally:
    if proc.poll() is None:
        proc.kill()
sys.exit(0 if result else 1)
