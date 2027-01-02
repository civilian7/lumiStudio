r"""Code completion with real keys (user 2026-12-07: implement the editor's completion; accepting with Enter hung,
an item made with Default had snippet 0). On a copy of ..\samples\database\customers: "Customers." lists TRestDataSet's members,
"OpenA" + Ctrl+Space then Enter writes "Customers.OpenAsync". The IDE in front before every key, else stop.
  python -I editor_complete.py <bin folder> <out folder>"""
import ctypes, json, os, shutil, subprocess, sys, time
from ctypes import wintypes

user32 = ctypes.windll.user32
user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
bindir, outdir = sys.argv[1], os.path.abspath(sys.argv[2])
root = os.path.dirname(bindir)
os.makedirs(outdir, exist_ok=True)
project = os.path.join(outdir, 'customers')
shutil.rmtree(project, ignore_errors=True)
shutil.copytree(os.path.join(os.path.dirname(root), 'samples', 'database', 'customers'), project, ignore=shutil.ignore_patterns('out'))
unit = os.path.join(project, 'CustomerForm.pas')
env = dict(os.environ)
env['PATH'] = bindir + ';' + env['PATH']
env['LOCALAPPDATA'] = os.path.join(outdir, 'appdata')
if os.environ.get('TRACE'):
    env['LUMI_INPUT_TRACE'] = os.path.join(outdir, 'input.log')
    if os.path.exists(env['LUMI_INPUT_TRACE']):
        os.remove(env['LUMI_INPUT_TRACE'])
shutil.rmtree(env['LOCALAPPDATA'], ignore_errors=True)
os.makedirs(env['LOCALAPPDATA'], exist_ok=True)
proc = subprocess.Popen([os.path.join(bindir, 'lumiStudio.exe'), project], cwd=root, env=env)


def unwrap(text):
    try:
        value = json.loads(text)
    except ValueError:
        return text
    return value['result'] if isinstance(value, dict) and 'result' in value else value


def call(*args):
    done = subprocess.run([os.path.join(bindir, 'lumi.exe'), 'ide', 'call'] + list(args), env=env,
                          capture_output=True, text=True, encoding='utf-8', timeout=60)
    return unwrap(done.stdout.strip())


def main_window():
    found = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def cb(h, l):
        p = wintypes.DWORD()
        user32.GetWindowThreadProcessId(h, ctypes.byref(p))
        t = ctypes.create_unicode_buffer(128)
        user32.GetWindowTextW(h, t, 128)
        if p.value == proc.pid and t.value.startswith('lumiStudio') and user32.IsWindowVisible(h):
            found.append(h)
        return True
    user32.EnumWindows(cb, 0)
    return found[0] if found else None


class NotInFront(Exception):
    pass


def ensure_front():
    front = user32.GetForegroundWindow()
    if front != hwnd:
        title = ctypes.create_unicode_buffer(128)
        user32.GetWindowTextW(front, title, 128)
        raise NotInFront('the IDE is not the foreground window (%r) - nothing sent' % title.value)


def click(x, y, ctrl=False):
    user32.SetCursorPos(x, y)
    time.sleep(0.3)
    ensure_front()
    if user32.GetAncestor(user32.WindowFromPoint(wintypes.POINT(x, y)), 2) != hwnd:
        raise NotInFront('another window is at %d,%d - not clicked' % (x, y))
    if ctrl:
        user32.keybd_event(0x11, 0, 0, 0)
        time.sleep(0.25)
    user32.mouse_event(0x2, 0, 0, 0, 0)
    time.sleep(0.05)
    user32.mouse_event(0x4, 0, 0, 0, 0)
    if ctrl:
        time.sleep(0.05)
        user32.keybd_event(0x11, 0, 2, 0)
    time.sleep(0.8)


def keys(*vks):
    """the keys down in order, then up in reverse"""
    ensure_front()
    for vk in vks:
        user32.keybd_event(vk, 0, 1 if vk in (0x25, 0x26, 0x27, 0x28) else 0, 0)
        time.sleep(0.03)
    for vk in reversed(vks):
        user32.keybd_event(vk, 0, (1 if vk in (0x25, 0x26, 0x27, 0x28) else 0) | 2, 0)
        time.sleep(0.03)
    time.sleep(0.8)


def shot(name):
    r = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(r))
    path = os.path.join(outdir, name + '.png')
    cmd = ("Add-Type -AssemblyName System.Drawing; $b=New-Object Drawing.Bitmap %d,%d; $g=[Drawing.Graphics]::FromImage($b); "
           "$g.CopyFromScreen(%d,%d,0,0,$b.Size); $b.Save('%s'); $g.Dispose(); $b.Dispose()") % (
        r.right - r.left, r.bottom - r.top, r.left, r.top, path)
    subprocess.run(['powershell', '-NoProfile', '-Command', cmd])


def caret():
    value = call('editor.caret')
    return (os.path.basename(value.get('path', '')), value.get('line'), value.get('column')) if isinstance(value, dict) else value



def popups():
    """the IDE's visible windows other than its main one: a completion list is one"""
    found = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def cb(h, l):
        p = wintypes.DWORD()
        user32.GetWindowThreadProcessId(h, ctypes.byref(p))
        if p.value == proc.pid and h != hwnd and user32.IsWindowVisible(h):
            r = wintypes.RECT()
            user32.GetWindowRect(h, ctypes.byref(r))
            c = ctypes.create_unicode_buffer(64)
            user32.GetClassNameW(h, c, 64)
            found.append((c.value, r.right - r.left, r.bottom - r.top))
        return True
    user32.EnumWindows(cb, 0)
    return found


def type_text(text):
    ensure_front()
    for ch in text:
        if ch == '.':
            vk = 0xBE
        else:
            vk = ord(ch.upper())
        shift = ch.isupper()
        if shift:
            user32.keybd_event(0x10, 0, 0, 0)
        user32.keybd_event(vk, 0, 0, 0)
        user32.keybd_event(vk, 0, 2, 0)
        if shift:
            user32.keybd_event(0x10, 0, 2, 0)
        time.sleep(0.08)


hwnd = None
for _ in range(120):
    time.sleep(0.5)
    hwnd = main_window()
    if hwnd:
        break
time.sleep(6)
old = wintypes.POINT()
user32.GetCursorPos(ctypes.byref(old))
try:
    for _ in range(3):
        user32.ShowWindow(hwnd, 6)
        time.sleep(0.4)
        user32.ShowWindow(hwnd, 3)
        user32.SetForegroundWindow(hwnd)
        time.sleep(0.8)
        if user32.GetForegroundWindow() == hwnd:
            break
    ensure_front()
    call('editor.setCaret', 'path=' + unit, 'line=1', 'column=1')
    time.sleep(1.5)
    r = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(r))
    click((r.left + r.right) // 2, r.top + 260)
    # the end of line 64 (RetrieveClick's "Customers.OpenAsync;"), a new line, then "Customers."
    call('editor.setCaret', 'path=' + unit, 'line=64', 'column=200')
    time.sleep(0.5)
    print('caret', caret(), 'popups before', popups())
    keys(0x0D)
    type_text('Customers.')
    time.sleep(2)
    print('after "Customers." popups', popups())
    shot('complete_dot')
    keys(0x1B)
    type_text('OpenA')
    keys(0x11, 0x20)
    time.sleep(1.5)
    print('after Ctrl+Space popups', popups())
    shot('complete_ctrlspace')
    keys(0x0D)
    time.sleep(0.5)
    import ctypes as C
    k32 = C.windll.kernel32
    h = k32.OpenProcess(0x1000, False, proc.pid)
    def cpu():
        c, e, k, u = (C.c_ulonglong(), C.c_ulonglong(), C.c_ulonglong(), C.c_ulonglong())
        k32.GetProcessTimes(h, C.byref(c), C.byref(e), C.byref(k), C.byref(u))
        return (k.value + u.value) / 1e7
    shot('after_enter')
    t0 = cpu(); time.sleep(5); print('cpu seconds in 5s after Enter:', round(cpu() - t0, 2))
    print('hung window:', bool(user32.IsHungAppWindow(hwnd)))
    if os.environ.get('HOLD'):
        print('pid', proc.pid); time.sleep(float(os.environ['HOLD']))
    text = call('editor.text', 'path=' + unit)
    lines = (text.get('text', '') if isinstance(text, dict) else str(text)).splitlines()
    got = lines[64] if len(lines) > 64 else ''
    print('line 65:', repr(got))
    print('ok' if got.strip() == 'Customers.OpenAsync' else 'FAIL')
except NotInFront as e:
    print('STOPPED:', e)
finally:
    user32.SetCursorPos(old.x, old.y)
    proc.terminate()
