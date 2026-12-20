r"""The code editor with real keys and the real mouse (user 2026-12-07: no caret; Shift+Ctrl+Up/Down turned on the
block mode instead of going between a method's declaration and its body; Ctrl+Enter and Ctrl+click on a uses unit
opened nothing). A copy of ..\samples\customers, the IDE's settings its own (LOCALAPPDATA under out). Before every key
and click: the IDE in front and the window under the pointer the IDE's, else stop.
  python -I editor_keys.py <bin folder> <out folder>"""
import ctypes, json, os, shutil, subprocess, sys, time
from ctypes import wintypes

user32 = ctypes.windll.user32
user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
bindir, outdir = sys.argv[1], os.path.abspath(sys.argv[2])
root = os.path.dirname(bindir)
os.makedirs(outdir, exist_ok=True)
project = os.path.join(outdir, 'customers')
shutil.rmtree(project, ignore_errors=True)
shutil.copytree(os.path.join(os.path.dirname(root), 'samples', 'customers'), project, ignore=shutil.ignore_patterns('out'))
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


hwnd = None
for _ in range(120):
    time.sleep(0.5)
    hwnd = main_window()
    if hwnd:
        break
time.sleep(6)
old = wintypes.POINT()
user32.GetCursorPos(ctypes.byref(old))
results = []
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
    print('open', call('editor.setCaret', 'path=' + unit, 'line=1', 'column=1'))
    time.sleep(1.5)
    r = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(r))
    cx, cy = (r.left + r.right) // 2, r.top + 260

    # where lines and columns are: two clicks, the caret read back
    click(cx, cy)
    a = caret()
    click(cx, cy + 120)
    b = caret()
    line_h = 120 / (b[1] - a[1])
    # columns on line 9, the long uses line: two clicks on it, left of the window's middle
    y9 = int(cy + (9 - a[1]) * line_h)
    click(cx - 300, y9)
    c = caret()
    click(cx - 100, y9)
    d = caret()
    print('calibrate', a, b, c, d)
    col_w = 200 / (d[2] - c[2])

    def at(line, column):
        return int(cx - 300 + (column - c[2] + 0.5) * col_w), int(cy + (line - a[1]) * line_h)

    # the caret blinks: shots over a second and a half, something must change where it is (line 9's end)
    for index in range(5):
        shot('blink%d' % index)
        time.sleep(0.3)
    from PIL import Image, ImageChops
    frames = [Image.open(os.path.join(outdir, 'blink%d.png' % index)).convert('RGB') for index in range(5)]
    boxes = [ImageChops.difference(frames[0], frame).getbbox() for frame in frames[1:]]
    blinked = [box for box in boxes if box]
    results.append(('the caret blinks', bool(blinked), 'clicked line 9', blinked))

    # Shift+Ctrl+Down on a method's declaration: to its body (RetrieveClick: declared on line 26, body on 57)
    click(*at(26, 20))
    before = caret()
    keys(0x11, 0x10, 0x28)
    after = caret()
    results.append(('Shift+Ctrl+Down to the body', after[1] == 57 or after[1] == 58, before, after))
    keys(0x11, 0x10, 0x26)
    back = caret()
    results.append(('Shift+Ctrl+Up back to the declaration', back[1] == 26, after, back))
    print('selection', call('editor.selection'))

    # Ctrl+click on a uses unit (line 10: Vcl.DataWindow), before anything opened it
    call('editor.setCaret', 'path=' + unit, 'line=1', 'column=1')
    time.sleep(0.5)
    before = caret()
    click(*at(10, 8), ctrl=True)
    time.sleep(1)
    after = caret()
    results.append(('Ctrl+click opens the unit', after[0].lower() == 'vcl.datawindow.pas', before, after))
    # Ctrl+Enter on it, the unit Ctrl+click opened closed first
    print('close', call('file.close'))
    time.sleep(0.8)
    call('editor.setCaret', 'path=' + unit, 'line=1', 'column=1')
    time.sleep(0.5)
    click(*at(10, 8))
    print('at 10,8 ->', caret())
    before = caret()
    keys(0x11, 0x0D)
    after = caret()
    results.append(('Ctrl+Enter opens the unit', after[0].lower() == 'vcl.datawindow.pas', before, after))

except NotInFront as e:
    print('STOPPED:', e)
    results.append(('stopped', False, '', str(e)))
finally:
    user32.SetCursorPos(old.x, old.y)
    proc.terminate()
for name, ok, before, after in results:
    print('%s %s: %s -> %s' % ('ok  ' if ok else 'FAIL', name, before, after))
print('OK' if all(ok for _, ok, _, _ in results) else 'FAILED')
