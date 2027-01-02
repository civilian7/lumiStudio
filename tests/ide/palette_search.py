r"""Type into the tool palette with the real keyboard: shown (view.toolPalette) over a copy of ..\samples\database\customers,
letters typed go to its search box and the list follows (a png after each). The IDE's settings are its own.
  python -I palette_search.py <bin folder> <out folder> [--click=x,y]   (x,y: the search box in the window)"""
import ctypes, json, os, shutil, subprocess, sys, time
from ctypes import wintypes

user32 = ctypes.windll.user32
gdi32 = ctypes.windll.gdi32
user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
bindir, outdir = sys.argv[1], os.path.abspath(sys.argv[2])
root = os.path.dirname(bindir)
os.makedirs(outdir, exist_ok=True)
project = os.path.join(outdir, 'customers')
shutil.rmtree(project, ignore_errors=True)
shutil.copytree(os.path.join(os.path.dirname(root), 'samples', 'database', 'customers'), project, ignore=shutil.ignore_patterns('out', 'Unit1.pas'))
env = dict(os.environ)
env['PATH'] = bindir + ';' + env['PATH']
env['LOCALAPPDATA'] = os.path.join(outdir, 'appdata')
os.makedirs(env['LOCALAPPDATA'], exist_ok=True)
proc = subprocess.Popen([os.path.join(bindir, 'lumiStudio.exe')], cwd=root, env=env)


class NotInFront(Exception):
    pass


def unwrap(text):
    try:
        value = json.loads(text)
    except ValueError:
        return text
    return value['result'] if isinstance(value, dict) and 'result' in value else value


def call(*args):
    done = subprocess.run([os.path.join(bindir, 'lumi.exe'), 'ide', 'call'] + list(args), env=env,
                          capture_output=True, text=True, encoding='utf-8', timeout=60)
    return done.stdout.strip()


def window(match):
    found = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def cb(h, l):
        p = wintypes.DWORD()
        user32.GetWindowThreadProcessId(h, ctypes.byref(p))
        t = ctypes.create_unicode_buffer(128)
        user32.GetWindowTextW(h, t, 128)
        if p.value == proc.pid and match(t.value) and user32.IsWindowVisible(h):
            found.append(h)
        return True
    user32.EnumWindows(cb, 0)
    return found[0] if found else None


def shot(h, name):
    from PIL import Image
    r = wintypes.RECT()
    user32.GetWindowRect(h, ctypes.byref(r))
    w, ht = r.right - r.left, r.bottom - r.top
    dc = user32.GetDC(h)
    mem = gdi32.CreateCompatibleDC(dc)
    bmp = gdi32.CreateCompatibleBitmap(dc, w, ht)
    gdi32.SelectObject(mem, bmp)
    user32.PrintWindow(h, mem, 2)
    buf = ctypes.create_string_buffer(w * ht * 4)

    class BIH(ctypes.Structure):
        _fields_ = [('a', wintypes.DWORD), ('w', ctypes.c_long), ('h', ctypes.c_long), ('p', wintypes.WORD),
                    ('b', wintypes.WORD), ('c', wintypes.DWORD), ('s', wintypes.DWORD), ('x', ctypes.c_long),
                    ('y', ctypes.c_long), ('u', wintypes.DWORD), ('i', wintypes.DWORD)]
    bi = BIH(ctypes.sizeof(BIH), w, -ht, 1, 32, 0, 0, 0, 0, 0, 0)
    gdi32.GetDIBits(mem, bmp, 0, ht, buf, ctypes.byref(bi), 0)
    Image.frombuffer('RGBA', (w, ht), buf, 'raw', 'BGRA', 0, 1).convert('RGB').save(os.path.join(outdir, name + '.png'))
    gdi32.DeleteObject(bmp)
    gdi32.DeleteDC(mem)
    user32.ReleaseDC(h, dc)


def click(target, x, y, double=False):
    """a real click at screen x, y: only when target is the foreground window and under the point"""
    if user32.GetForegroundWindow() != target:
        raise NotInFront('not in front: %s (front %s) - not clicked' % (target, user32.GetForegroundWindow()))
    user32.SetCursorPos(x, y)
    time.sleep(0.25)
    if user32.GetAncestor(user32.WindowFromPoint(wintypes.POINT(x, y)), 2) != target:
        raise NotInFront('another window under %d,%d - not clicked' % (x, y))
    for _ in range(2 if double else 1):
        user32.mouse_event(0x2, 0, 0, 0, 0)
        time.sleep(0.04)
        user32.mouse_event(0x4, 0, 0, 0, 0)
        time.sleep(0.08)
    time.sleep(0.6)


def font_of(component):
    text = str(unwrap(call('designer.formText')))
    inside, lines = False, []
    for line in text.splitlines():
        s = line.strip()
        if s.startswith(component + ':') and s.endswith('{'):
            inside = True
        elif inside and s.startswith('Font'):
            lines.append(s)
        elif inside and s == '}':
            break
    return lines



def key(vk, up=False):
    if not up and user32.GetForegroundWindow() != hwnd:
        raise NotInFront('the IDE is not in front - nothing typed')
    user32.keybd_event(vk, 0, 2 if up else 0, 0)


def type_text(text):
    for ch in text:
        key(ord(ch.upper()))
        time.sleep(0.03)
        key(ord(ch.upper()), True)
        time.sleep(0.15)


hwnd = None
for _ in range(120):
    time.sleep(0.5)
    hwnd = window(lambda t: t.startswith('lumiStudio'))
    if hwnd:
        break
time.sleep(6)
try:
    call('ide.openFolder', 'path=' + project)
    call('ide.openFile', 'path=' + os.path.join(project, 'CustomerForm.pas'))
    time.sleep(2)
    for _ in range(3):
        user32.ShowWindow(hwnd, 6)
        time.sleep(0.4)
        user32.ShowWindow(hwnd, 3)
        user32.SetForegroundWindow(hwnd)
        time.sleep(0.8)
        if user32.GetForegroundWindow() == hwnd:
            break
    call('view.toolPalette')
    time.sleep(1)
    print('focused', unwrap(call('ide.state')).get('focused'))
    shot(hwnd, 'p0')
    # --click x,y: a point in the window (the search box, read off p0.png) clicked first
    for arg in sys.argv[3:]:
        if arg.startswith('--click='):
            cx, cy = (int(v) for v in arg[len('--click='):].split(','))
            r = wintypes.RECT()
            user32.GetWindowRect(hwnd, ctypes.byref(r))
            click(hwnd, r.left + cx, r.top + cy)
            print('clicked: focused', unwrap(call('ide.state')).get('focused'))
    type_text('but')
    time.sleep(0.5)
    print('after "but": focused', unwrap(call('ide.state')).get('focused'))
    shot(hwnd, 'p1')
    type_text('t')
    time.sleep(0.5)
    shot(hwnd, 'p2')
    print('after "t": focused', unwrap(call('ide.state')).get('focused'))
except NotInFront as stop:
    print('STOP:', stop)
finally:
    proc.kill()
