r"""Click project tree rows with the real mouse: the selection must show at once, with the pointer still on the row
(user: it showed only after the mouse moved away). A copy of ..\samples\database\customers, the IDE's settings its own
(LOCALAPPDATA under out). Before every click: the IDE in front and the window under the pointer the IDE's, else stop.
  python -I click_tree.py <bin folder> <out folder>
Prints each row's selection read back (project.nodeRect) and saves a png of the window right after each click."""
import ctypes, json, os, shutil, subprocess, sys, time
from ctypes import wintypes

user32 = ctypes.windll.user32
bindir, outdir = sys.argv[1], os.path.abspath(sys.argv[2])
root = os.path.dirname(bindir)
os.makedirs(outdir, exist_ok=True)
project = os.path.join(outdir, 'customers')
shutil.rmtree(project, ignore_errors=True)
shutil.copytree(os.path.join(os.path.dirname(root), 'samples', 'database', 'customers'), project, ignore=shutil.ignore_patterns('out'))
env = dict(os.environ)
env['PATH'] = bindir + ';' + env['PATH']
env['LOCALAPPDATA'] = os.path.join(outdir, 'appdata')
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
    return done.stdout.strip()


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
        raise NotInFront('the IDE is not the foreground window (%r) - nothing clicked' % title.value)


def shot(name):
    """the window itself (PrintWindow): as it is painted now"""
    r = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(r))
    path = os.path.join(outdir, name + '.png')
    cmd = ("Add-Type -AssemblyName System.Drawing; Add-Type -Namespace W -Name P -MemberDefinition "
           "'[DllImport(\"user32.dll\")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);'; "
           "$b=New-Object Drawing.Bitmap %d,%d; $g=[Drawing.Graphics]::FromImage($b); $dc=$g.GetHdc(); "
           "[void][W.P]::PrintWindow([IntPtr]%d, $dc, 2); $g.ReleaseHdc($dc); $b.Save('%s'); $g.Dispose(); $b.Dispose()") % (
        r.right - r.left, r.bottom - r.top, hwnd, path)
    subprocess.run(['powershell', '-NoProfile', '-Command', cmd])


def pixel(x, y):
    dc = user32.GetDC(0)
    value = ctypes.windll.gdi32.GetPixel(dc, x, y)
    user32.ReleaseDC(0, dc)
    return value & 0xFFFFFF


hwnd = None
for _ in range(120):
    time.sleep(0.5)
    hwnd = main_window()
    if hwnd:
        break
time.sleep(6)
old = wintypes.POINT()
user32.GetCursorPos(ctypes.byref(old))
failed = False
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
    print('panel', call('view.projects')[:80])
    time.sleep(1)
    rows = [n for n in sys.argv[3:]] or ['CustomerForm.pas', 'Customers.pas', 'CustomerForm.pas']
    for step, name in enumerate(rows):
        row = unwrap(call('project.nodeRect', 'name=' + name))
        if not isinstance(row, dict):
            raise NotInFront('no row %s: %s' % (name, row))
        x, y = row['x'] + 40, row['y'] + row['height'] // 2
        user32.SetCursorPos(x, y)
        time.sleep(0.4)
        ensure_front()
        if user32.GetAncestor(user32.WindowFromPoint(wintypes.POINT(x, y)), 2) != hwnd:
            raise NotInFront('another window covers the tree at %d,%d - not clicked' % (x, y))
        before = pixel(row['x'] + row['width'] - 20, y)
        user32.mouse_event(0x2, 0, 0, 0, 0)
        time.sleep(0.05)
        user32.mouse_event(0x4, 0, 0, 0, 0)
        time.sleep(0.3)
        after = pixel(row['x'] + row['width'] - 20, y)
        state = unwrap(call('project.nodeRect', 'name=' + name))
        shot('click%d-%s' % (step, name))
        changed = before != after
        print('%s: selected=%s painted %06x -> %06x %s' % (name, state.get('selected'), before, after,
              'shown' if changed else 'NOT SHOWN'))
        if not state.get('selected') or (step > 0 and not changed and rows[step - 1] != name):
            failed = True
except NotInFront as e:
    print('STOPPED:', e)
    failed = True
finally:
    user32.SetCursorPos(old.x, old.y)
    proc.terminate()
print('FAILED' if failed else 'OK')
