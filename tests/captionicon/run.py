"""The caption bar's icon, pressed with window messages (WM_LBUTTONDOWN/UP posted to the form's window, as the mouse
would send them): one press shows the system menu, a second within the double click time closes the window and the
program ends - whether the menu was closed in between, is still up, or has not come up yet.

Run: python -I tests/captionicon/run.py [--visible]     (after: lumi build tests/captionicon)

The program runs on a desktop of its own, so that what the user types or clicks meanwhile does not reach it (a
click elsewhere closes a menu) and its menus do not take the user's focus; --visible runs it on the user's desktop.
Only the processes started here are touched. One line per check, "ok" or "FAIL"; exit code 1 when one fails."""

import ctypes
import os
from pathlib import Path
import sys
import time
from ctypes import wintypes

ROOT = Path(__file__).resolve().parent.parent.parent
EXE = ROOT / 'out' / 'tests' / 'captionicon' / 'CaptionIconApp.exe'
LOG = ROOT / 'out' / 'tests' / 'captionicon' / 'asked.txt'
# the program runs on bin's packages, as lumi runs it
os.environ['PATH'] = str(ROOT / 'bin') + os.pathsep + os.environ.get('PATH', '')

user = ctypes.WinDLL('user32', use_last_error=True)
kernel = ctypes.WinDLL('kernel32', use_last_error=True)
user.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
user.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, ctypes.c_size_t, ctypes.c_ssize_t]
user.CreateDesktopW.restype = wintypes.HANDLE
user.CreateDesktopW.argtypes = [wintypes.LPCWSTR, wintypes.LPCWSTR, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD,
                                ctypes.c_void_p]
user.CloseDesktop.argtypes = [wintypes.HANDLE]
ENUM = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
user.EnumDesktopWindows.argtypes = [wintypes.HANDLE, ENUM, wintypes.LPARAM]
user.EnumWindows.argtypes = [ENUM, wintypes.LPARAM]
kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
kernel.TerminateProcess.argtypes = [wintypes.HANDLE, wintypes.UINT]
kernel.CloseHandle.argtypes = [wintypes.HANDLE]

WM_CANCELMODE, WM_MOUSEMOVE, WM_LBUTTONDOWN, WM_LBUTTONUP, WM_LBUTTONDBLCLK = 0x001F, 0x0200, 0x0201, 0x0202, 0x0203
MK_LBUTTON = 1
MENU_CLASS = '#32768'
# inside the icon at any scale: the button is a square of the bar's height (34 at 96 DPI), at the bar's left
ICON = (14 << 16) | 14
DOUBLE = user.GetDoubleClickTime() / 1000


class STARTUPINFO(ctypes.Structure):
    _fields_ = [('cb', wintypes.DWORD), ('lpReserved', wintypes.LPWSTR), ('lpDesktop', wintypes.LPWSTR),
                ('lpTitle', wintypes.LPWSTR), ('dwX', wintypes.DWORD), ('dwY', wintypes.DWORD),
                ('dwXSize', wintypes.DWORD), ('dwYSize', wintypes.DWORD), ('dwXCountChars', wintypes.DWORD),
                ('dwYCountChars', wintypes.DWORD), ('dwFillAttribute', wintypes.DWORD), ('dwFlags', wintypes.DWORD),
                ('wShowWindow', wintypes.WORD), ('cbReserved2', wintypes.WORD), ('lpReserved2', ctypes.c_void_p),
                ('hStdInput', wintypes.HANDLE), ('hStdOutput', wintypes.HANDLE), ('hStdError', wintypes.HANDLE)]


class PROCESS_INFORMATION(ctypes.Structure):
    _fields_ = [('hProcess', wintypes.HANDLE), ('hThread', wintypes.HANDLE), ('dwProcessId', wintypes.DWORD),
                ('dwThreadId', wintypes.DWORD)]


kernel.CreateProcessW.argtypes = [wintypes.LPCWSTR, wintypes.LPWSTR, ctypes.c_void_p, ctypes.c_void_p, wintypes.BOOL,
                                  wintypes.DWORD, ctypes.c_void_p, wintypes.LPCWSTR, ctypes.POINTER(STARTUPINFO),
                                  ctypes.POINTER(PROCESS_INFORMATION)]

VISIBLE = '--visible' in sys.argv
DESKTOP_NAME = 'lumi-captionicon-%d' % os.getpid()
desktop = None
if not VISIBLE:
    desktop = user.CreateDesktopW(DESKTOP_NAME, None, None, 0, 0x10000000, None)   # GENERIC_ALL
    if not desktop:
        print('FAIL a desktop for the test: error %d' % ctypes.get_last_error())
        sys.exit(1)

failed = 0


def check(ok, name, detail=''):
    global failed
    print(('ok ' if ok else 'FAIL ') + name + ((': ' + str(detail)) if detail and not ok else ''), flush=True)
    if not ok:
        failed += 1


def until(condition, seconds):
    start = time.perf_counter()
    while time.perf_counter() - start < seconds:
        if condition():
            return True
        time.sleep(0.005)
    return bool(condition())


class App:
    """One run of the program: its process, its window."""

    def __init__(self, *arguments):
        startup = STARTUPINFO()
        startup.cb = ctypes.sizeof(startup)
        if desktop:
            startup.lpDesktop = DESKTOP_NAME
        self.info = PROCESS_INFORMATION()
        command = ctypes.create_unicode_buffer('"%s" %s' % (EXE, ' '.join('"%s"' % a for a in arguments)))
        if not kernel.CreateProcessW(str(EXE), command, None, None, False, 0, None, str(EXE.parent),
                                     ctypes.byref(startup), ctypes.byref(self.info)):
            raise OSError('CreateProcess: error %d' % ctypes.get_last_error())
        self.pid = self.info.dwProcessId
        until(self.windows, 15)
        shown = self.windows()
        self.window = shown[0][0] if shown else 0
        # painted, its caption bar laid out
        time.sleep(1.0)

    def windows(self):
        found = []

        def each(window, _):
            pid = wintypes.DWORD()
            user.GetWindowThreadProcessId(window, ctypes.byref(pid))
            if pid.value == self.pid and user.IsWindowVisible(window):
                name = ctypes.create_unicode_buffer(64)
                user.GetClassNameW(window, name, 64)
                found.append((window, name.value))
            return True

        callback = ENUM(each)
        if desktop:
            user.EnumDesktopWindows(desktop, callback, 0)
        else:
            user.EnumWindows(callback, 0)
        return found

    def menu(self):
        return any(name == MENU_CLASS for _, name in self.windows())

    def window_shown(self):
        return any(window == self.window for window, _ in self.windows())

    def ended(self):
        return kernel.WaitForSingleObject(self.info.hProcess, 0) == 0

    def state(self):
        return ('ended' if self.ended() else 'running') + ', window ' + \
            ('shown' if self.window_shown() else 'hidden') + ', menu ' + ('up' if self.menu() else 'none')

    def post(self, message, keys=0, place=ICON):
        user.PostMessageW(self.window, message, keys, place)

    def down(self):
        self.post(WM_MOUSEMOVE)
        self.post(WM_LBUTTONDOWN, MK_LBUTTON)

    def up(self):
        self.post(WM_LBUTTONUP)

    def press(self):
        self.down()
        self.up()

    def first_press(self, close_menu=True):
        """The first press and its menu; closed again as Esc or a click elsewhere would."""
        self.press()
        shown = until(self.menu, 3)
        if shown and close_menu:
            self.post(WM_CANCELMODE)
            until(lambda: not self.menu(), 3)
        return shown

    def close(self):
        if not self.ended():
            kernel.TerminateProcess(self.info.hProcess, 1)
            kernel.WaitForSingleObject(self.info.hProcess, 5000)
        kernel.CloseHandle(self.info.hThread)
        kernel.CloseHandle(self.info.hProcess)


def ends(name, second_press, close_menu=True, gap=0.0):
    """A first press, then the second: the window closes and the program ends, with no menu left behind."""
    app = App()
    try:
        if not app.window:
            check(False, name, 'no window')
            return
        if not app.first_press(close_menu):
            check(False, name, 'the first press showed no menu: ' + app.state())
            return
        time.sleep(gap)
        second_press(app)
        ended = until(app.ended, 4)
        check(ended, name, app.state())
    finally:
        app.close()


def run():
    if not EXE.exists():
        check(False, 'the test program is built', str(EXE))
        return

    # one press: the menu, and nothing closes; a press later than the double click time is a first one again
    app = App()
    try:
        check(app.first_press(), 'a press shows the system menu', app.state())
        check(not app.ended() and app.window_shown() and not app.menu(), 'and closes nothing', app.state())
        time.sleep(DOUBLE + 0.2)
        check(app.first_press(), 'a press after the double click time shows the menu again', app.state())
        check(not app.ended() and app.window_shown(), 'and closes nothing', app.state())

        # the press that closes the menu (later than a double click): the menu is closed and stays closed
        time.sleep(DOUBLE + 0.2)
        app.first_press(close_menu=False)
        time.sleep(DOUBLE + 0.2)
        app.press()
        closed = until(lambda: not app.menu(), 2)
        time.sleep(0.7)
        check(closed and not app.menu() and not app.ended() and app.window_shown(),
              'a press on the icon closes its menu and does not show it again', app.state())
    finally:
        app.close()

    # the second press, the menu closed in between
    for gap in (0.0, 0.1, 0.25):
        ends('second press %.2f s after the menu closed: the program ends' % gap, lambda a: a.press(), gap=gap)
    ends('second press held down (no release): the program ends', lambda a: a.down(), gap=0.1)

    def double_click_message(a):
        a.post(WM_MOUSEMOVE)
        a.post(WM_LBUTTONDBLCLK, MK_LBUTTON)
        a.up()

    ends('second press as WM_LBUTTONDBLCLK: the program ends', double_click_message, gap=0.1)

    # the second press while the menu is up
    ends('second press while the menu is up: the program ends', lambda a: a.press(), close_menu=False, gap=0.1)
    ends('second press held down while the menu is up: the program ends', lambda a: a.down(), close_menu=False, gap=0.1)

    # both presses before the menu comes up
    for name, messages in (('press, press', ('press', 'press')), ('press, down', ('press', 'down'))):
        app = App()
        try:
            for message in messages:
                getattr(app, message)()
            check(until(app.ended, 4), name + ' in a row, without waiting for the menu: the program ends', app.state())
        finally:
            app.close()

    # OnCloseQuery says no: asked once, the window stays, no menu
    LOG.unlink(missing_ok=True)
    app = App('refuse', str(LOG))
    try:
        app.first_press()
        time.sleep(0.1)
        app.press()
        until(LOG.exists, 3)
        time.sleep(0.7)
        asked = LOG.read_text(encoding='utf-8', errors='replace').split() if LOG.exists() else []
        check(asked == ['asked'], 'a form that refuses is asked once', asked)
        check(not app.ended() and app.window_shown() and not app.menu(), 'and stays, with no menu', app.state())
        time.sleep(DOUBLE + 0.2)
        check(app.first_press(), 'and its icon shows the menu on the next press', app.state())
    finally:
        app.close()


try:
    run()
finally:
    if desktop:
        user.CloseDesktop(desktop)
sys.exit(1 if failed else 0)
