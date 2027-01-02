r"""Walk lumiStudio's main menus with the real keyboard: every enabled command, one at a time, as a user picks it -
F10, arrows to its menu and item, Enter. For each: the command that ran (the action.executed event; it must be the
one picked), the windows it opened (a dialog: captured, then closed with Esc), what the IDE logged, and a capture of
the screen. Works on a copy of ..\samples\database\customers in out\menuwalk\work, one of its units open.

  python menu_walk.py <bin folder> [menu ...] [--only command,...] [--skip command,...]

menus: file edit search view refactor project run component tools window help (default: all). Writes
out\menuwalk\report.md and a png per command. It takes the keyboard: before each key the IDE must be the
foreground window, or it stops (real-input-foreground-guard)."""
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
kernel32 = ctypes.windll.kernel32

MENUS = ['file', 'edit', 'search', 'view', 'refactor', 'project', 'run', 'component', 'tools', 'window', 'help']

# never picked: leave the IDE, print, reach the network or another program the user sees
NEVER = {
    'file.exit', 'file.print', 'help.whatsNew', 'help.bugReport', 'help.checkUpdates',
    # starts the claude CLI in the terminal: no real Claude in tests
    'view.assistant',
    # start the program or the debugger: the debugger check does these (another process takes the foreground)
    'run.run', 'run.withoutDebugging', 'run.runTests', 'run.debugTests', 'run.profile', 'run.stepOver',
    'run.traceInto', 'run.traceToNextLine', 'run.toCursor', 'run.untilReturn',
}

# commands that change a lasting setting: put back through the API after the pick; toggles: picked again
RESTORE = {
    'view.desktops.debug': 'view.desktops.default', 'view.desktops.inspector': 'view.desktops.default',
    'tools.keymap.visualStudio': 'tools.keymap.default', 'tools.language.english': 'tools.language.korean',
}
TOGGLES = {
    'view.wordWrap', 'view.minimap', 'view.minimapLarge', 'view.stickyScroll', 'view.codeLens',
    'view.parameterNames', 'view.toolbars.standard', 'view.toolbars.debug', 'view.toolbars.view',
    'view.toolbars.desktop', 'view.toolbars.captions', 'view.zenMode', 'edit.lockControls',
}

args = sys.argv[1:]
bindir = Path(args.pop(0))
only, skip, menus = set(), set(), []
while args:
    item = args.pop(0)
    if item == '--only':
        only = set(args.pop(0).split(','))
    elif item == '--skip':
        skip = set(args.pop(0).split(','))
    else:
        menus.append(item)
menus = menus or MENUS

root = bindir.parent
outdir = root / 'out' / 'menuwalk'
work = outdir / 'work'
shutil.rmtree(outdir, ignore_errors=True)
outdir.mkdir(parents=True)
shutil.copytree(root.parent / 'samples' / 'database' / 'customers', work, ignore=shutil.ignore_patterns('out'))

env = dict(os.environ)
env['PATH'] = str(bindir) + ';' + env['PATH']
proc = subprocess.Popen([str(bindir / 'lumiStudio.exe')], cwd=str(root), env=env)


class Stop(Exception):
    pass


# ---- the command server ----

def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % proc.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=30):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def call(command, params=None, timeout=30):
    return rpc('ide/call', {'command': command, 'args': params or {}}, timeout)


def events_since(since, timeout=0):
    answer = rpc('ide/events', {'since': since, 'events': ['*'], 'timeout': timeout}, timeout / 1000 + 10)
    return answer['result']


# ---- windows ----

def process_windows():
    """the visible top-level windows of the IDE's process: handle -> (title, class)"""
    found = {}

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def each(hwnd, _):
        pid = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        if pid.value == proc.pid and user32.IsWindowVisible(hwnd):
            title = ctypes.create_unicode_buffer(200)
            user32.GetWindowTextW(hwnd, title, 200)
            klass = ctypes.create_unicode_buffer(100)
            user32.GetClassNameW(hwnd, klass, 100)
            rect = wintypes.RECT()
            user32.GetWindowRect(hwnd, ctypes.byref(rect))
            if rect.right - rect.left > 1 and rect.bottom - rect.top > 1:
                found[hwnd] = (title.value, klass.value)
        return True
    user32.EnumWindows(each, 0)
    return found


def main_window():
    for hwnd, (title, _) in process_windows().items():
        if title == 'lumiStudio' or title.startswith('lumiStudio'):
            return hwnd
    return None


def bring_to_front():
    """a background process may not take the foreground by SetForegroundWindow alone: minimize and restore first
    (as editor_keys.py)"""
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


def foreground_is_ide():
    pid = wintypes.DWORD()
    user32.GetWindowThreadProcessId(user32.GetForegroundWindow(), ctypes.byref(pid))
    return pid.value == proc.pid


def key(vk, extended=False):
    if not foreground_is_ide():
        raise Stop('the foreground window is not lumiStudio - stopped (something else took the keyboard)')
    flags = 1 if extended else 0
    user32.keybd_event(vk, 0, flags, 0)
    time.sleep(0.02)
    user32.keybd_event(vk, 0, flags | 2, 0)
    time.sleep(0.09)


def capture(path, hwnds):
    """the screen under the union of the windows"""
    left = top = 10 ** 6
    right = bottom = -10 ** 6
    for hwnd in hwnds:
        rect = wintypes.RECT()
        user32.GetWindowRect(hwnd, ctypes.byref(rect))
        left, top = min(left, rect.left), min(top, rect.top)
        right, bottom = max(right, rect.right), max(bottom, rect.bottom)
    if right <= left:
        return
    command = ("Add-Type -AssemblyName System.Drawing; $b=New-Object Drawing.Bitmap %d,%d; "
               "$g=[Drawing.Graphics]::FromImage($b); $g.CopyFromScreen(%d,%d,0,0,$b.Size); $b.Save('%s'); "
               "$g.Dispose(); $b.Dispose()") % (right - left, bottom - top, left, top, path)
    subprocess.run(['powershell', '-NoProfile', '-Command', command], capture_output=True)


# ---- the menus ----

def flatten(items, path=()):
    """(titles of the submenus on the way, command, title) for every enabled command"""
    result = []
    for item in items:
        if item == '-':
            continue
        if 'items' in item:
            result += flatten(item['items'], path + (item['title'],))
            continue
        if item.get('enabled'):
            result.append((path, item['command'], item['title']))
    return result


class Missed(Exception):
    pass


def hot():
    return call('menu.hot', timeout=10).get('result', {})


def escape_menus():
    """Esc until no menu is open - Esc in a top menu leaves the menu bar highlighted (its keyboard mode, as Windows'
    menus), one more leaves it"""
    for _ in range(5):
        now = hot()
        if not now.get('open') and not now.get('bar'):
            return
        key(0x1B)
        time.sleep(0.15)


def pick(menu_index, submenus, command):
    """F10, to the menu, open it; then Down one item at a time until the IDE reports the wanted one highlighted
    (menu.hot) - into submenus with Right - and Enter only on exactly the command wanted. Nothing is pressed blind:
    a menu that changed (a Reopen list filled, an item disabled) cannot make another command run"""
    VK_F10, VK_RIGHT, VK_DOWN, VK_RETURN = 0x79, 0x27, 0x28, 0x0D
    # F10 highlights the first menu on the bar (it opens none, as Windows' menus); Right to the menu, Down opens it
    key(VK_F10)
    time.sleep(0.25)
    if not hot().get('bar'):
        raise Missed('F10 did not highlight the menu bar')
    for _ in range(menu_index):
        key(VK_RIGHT, True)
    key(VK_DOWN, True)
    time.sleep(0.4)
    if not hot().get('open'):
        raise Missed('the menu did not open')
    targets = [('title', title) for title in submenus] + [('command', command)]
    for level, (kind, wanted) in enumerate(targets):
        for _ in range(60):
            now = hot()
            if now.get(kind) == wanted and (kind == 'command' or now.get('submenu')):
                break
            key(VK_DOWN, True)
        else:
            escape_menus()
            raise Missed('not found in the open menu: ' + wanted)
        if kind == 'title':
            key(VK_RIGHT, True)
            time.sleep(0.4)
    now = hot()
    if now.get('command') != command:
        escape_menus()
        raise Missed('highlighted %r, not %s' % (now, command))
    key(VK_RETURN)


def close_new_windows(before):
    """Esc, then WM_CLOSE, for windows the command opened; returns what stayed. A message box with Yes and No only
    (no Cancel) takes no Esc and no WM_CLOSE: its No (N) answers it - never Yes"""
    for attempt in range(3):
        new = {h: v for h, v in process_windows().items() if h not in before}
        if not new:
            return {}
        for hwnd, (_, window_class) in new.items():
            if attempt == 0 and foreground_is_ide():
                user32.SetForegroundWindow(hwnd)
                time.sleep(0.15)
                key(0x1B)
            elif attempt == 1 and window_class == '#32770' and foreground_is_ide():
                user32.SetForegroundWindow(hwnd)
                time.sleep(0.15)
                key(0x4E)
            else:
                user32.PostMessageW(hwnd, 0x0010, 0, 0)  # WM_CLOSE
        time.sleep(0.8)
    return {h: v for h, v in process_windows().items() if h not in before}


def main():
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http') and main_window():
            break
    time.sleep(5)
    call('ide.openFolder', {'path': str(work)})
    unit = str(work / 'CustomerSelfTest.pas')
    call('ide.openFile', {'path': unit})
    time.sleep(2)
    bring_to_front()

    report = RESULTS
    last = events_since(0)['last']
    for menu in menus:
        menu_index = MENUS.index(menu)
        items = call('menu.items', {'menu': menu})['result']['items']
        for submenus, command, title in flatten(items):
            if command in NEVER or command in skip or (only and command not in only):
                continue
            if proc.poll() is not None:
                raise Stop('the IDE ended (crash?) before ' + command)
            # each command from the same start: the IDE in front, a unit open, nothing else up
            bring_to_front()
            before = process_windows()
            try:
                pick(menu_index, submenus, command)
            except Missed as reason:
                report.append({'menu': menu, 'command': command, 'title': title, 'ran': [], 'windows': [],
                               'events': ['NOT PICKED: ' + str(reason)], 'png': ''})
                print('MISS', command, '|', title, '|', reason, flush=True)
                continue
            time.sleep(1.5)
            if proc.poll() is not None:
                report.append({'menu': menu, 'command': command, 'title': title, 'ran': None, 'crash': True})
                raise Stop('the IDE ended after ' + command)

            new = {h: v for h, v in process_windows().items() if h not in before}
            if not new:
                # a window that comes late (one asked after a step)
                time.sleep(1.5)
                new = {h: v for h, v in process_windows().items() if h not in before}
            name = '%s_%03d_%s' % (menu, len(report), command.replace('.', '_'))
            capture(str(outdir / (name + '.png')), [main_window()] + list(new))
            stayed = close_new_windows(before)
            if not new and foreground_is_ide():
                # a dialog drawn inside the IDE's window (no window of its own): Esc closes it
                key(0x1B)
                time.sleep(0.4)
            time.sleep(0.5)
            try:
                got = events_since(last)
            except OSError as error:
                got = {'events': [], 'last': last, 'error': str(error)}
            last = got['last']
            ran = [e['data'].get('command') for e in got['events'] if e['name'] == 'action.executed']
            other = ['%s %s' % (e['name'], json.dumps(e['data'], ensure_ascii=False)[:160])
                     for e in got['events'] if e['name'] != 'action.executed']
            entry = {'menu': menu, 'command': command, 'title': title, 'ran': ran,
                     'windows': ['%s [%s]' % v for v in new.values()],
                     'stayed': ['%s [%s]' % v for v in stayed.values()], 'events': other, 'png': name + '.png'}
            report.append(entry)
            status = 'ok  ' if ran[:1] == [command] else 'MISS'
            print(status, command, '|', title, '| ran', ran, '| windows', entry['windows'],
                  '| stayed' if stayed else '', flush=True)

            try:
                if command in RESTORE:
                    call(RESTORE[command], timeout=15)
                elif command in TOGGLES:
                    call(command, timeout=15)
                time.sleep(0.5)
                last = events_since(last)['last']
            except OSError:
                pass

            # a unit open again for the next (close, close all, new project...)
            try:
                call('ide.openFile', {'path': unit}, 15)
            except OSError:
                pass
            time.sleep(0.4)
    return report


RESULTS = []
report = RESULTS
stopped = 'an error (see above)'
try:
    main()
    stopped = ''
except Stop as reason:
    stopped = str(reason)
    print('STOPPED', stopped)
finally:
    lines = ['# menu walk', '', 'stopped: ' + stopped if stopped else 'complete', '',
             '| menu | command | title | ran | windows | events |', '|---|---|---|---|---|---|']
    for e in report:
        lines.append('| %s | %s | %s | %s | %s | %s |' % (
            e['menu'], e['command'], e['title'], ', '.join(e.get('ran') or []),
            '; '.join(e.get('windows', [])) + (' STAYED: ' + '; '.join(e['stayed']) if e.get('stayed') else ''),
            '<br>'.join(e.get('events', []))[:400].replace('|', '/')))
    (outdir / 'report.md').write_text('\n'.join(lines), encoding='utf-8')
    (outdir / 'report.json').write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding='utf-8')
    if proc.poll() is None:
        proc.kill()
    print('report:', outdir / 'report.md')
