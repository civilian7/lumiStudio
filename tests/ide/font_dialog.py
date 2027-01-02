"""Open the Object Inspector's Font dialog with the real mouse and pick from its lists: a copy of ..\\samples\\database\\customers
opened, a component selected, its Font row's '...' clicked, a name, a style and a size clicked in the dialog, OK
clicked; prints what the dialog's lists chose (a png after each click) and the form's Font after.
The IDE's settings are its own (LOCALAPPDATA under out), the user's untouched.
  python -I font_dialog.py <bin folder> <out folder> [dblclick] [usersettings] [human] [inspectoronly] [--designclick=x,y]"""
import ctypes, json, os, shutil, subprocess, sys, time
from ctypes import wintypes

user32 = ctypes.windll.user32
gdi32 = ctypes.windll.gdi32
user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
bindir, outdir = sys.argv[1], os.path.abspath(sys.argv[2])
by_double_click = 'dblclick' in sys.argv[3:]
HUMAN = 'human' in sys.argv[3:]
root = os.path.dirname(bindir)
os.makedirs(outdir, exist_ok=True)
project = os.path.join(outdir, 'customers')
shutil.rmtree(project, ignore_errors=True)
shutil.copytree(os.path.join(os.path.dirname(root), 'samples', 'database', 'customers'), project, ignore=shutil.ignore_patterns('out', 'Unit1.pas'))
env = dict(os.environ)
env['PATH'] = bindir + ';' + env['PATH']
env['LOCALAPPDATA'] = os.path.join(outdir, 'appdata')
shutil.rmtree(env['LOCALAPPDATA'], ignore_errors=True)
os.makedirs(env['LOCALAPPDATA'], exist_ok=True)
# usersettings: a copy of the user's IDE settings (layout, options), the user's own folder only read
if 'usersettings' in sys.argv[3:]:
    for name in ('lumiStudio', 'ide'):
        mine = os.path.join(os.environ['LOCALAPPDATA'], 'Lumi', name)
        if os.path.isdir(mine):
            shutil.copytree(mine, os.path.join(env['LOCALAPPDATA'], 'Lumi', name))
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
    """what the screen shows of the window (not PrintWindow: that makes the window paint now, and so hid a window
    that never repainted)"""
    from PIL import ImageGrab
    r = wintypes.RECT()
    user32.GetWindowRect(h, ctypes.byref(r))
    ImageGrab.grab(bbox=(r.left, r.top, r.right, r.bottom), all_screens=True).save(os.path.join(outdir, name + '.png'))


def click(target, x, y, double=False):
    """a real click at screen x, y: only when target is the foreground window and under the point"""
    if user32.GetForegroundWindow() != target:
        raise NotInFront('not in front: %s (front %s) - not clicked' % (target, user32.GetForegroundWindow()))
    if HUMAN:
        # as a hand does: from where the pointer is, in steps, then a rest (tooltips show) before the press
        here = wintypes.POINT()
        user32.GetCursorPos(ctypes.byref(here))
        for step in range(1, 16):
            user32.SetCursorPos(here.x + (x - here.x) * step // 15, here.y + (y - here.y) * step // 15)
            time.sleep(0.02)
        time.sleep(1.5)
    else:
        user32.SetCursorPos(x, y)
        time.sleep(0.25)
    if user32.GetAncestor(user32.WindowFromPoint(wintypes.POINT(x, y)), 2) != target:
        raise NotInFront('another window under %d,%d - not clicked' % (x, y))
    for _ in range(2 if double else 1):
        user32.mouse_event(0x2, 0, 0, 0, 0)
        if HUMAN:
            # a hand's press: about 0.2 s, the pointer a pixel off before the release
            time.sleep(0.1)
            user32.mouse_event(0x1, 0, -1, 0, 0)
            time.sleep(0.1)
        else:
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


hwnd = None
for _ in range(120):
    time.sleep(0.5)
    hwnd = window(lambda t: t.startswith('lumiStudio'))
    if hwnd:
        break
time.sleep(6)
old = wintypes.POINT()
user32.GetCursorPos(ctypes.byref(old))
try:
    call('ide.openFolder', 'path=' + project)
    call('ide.openFile', 'path=' + os.path.join(project, 'CustomerForm.pas'))
    time.sleep(2)
    state = call('designer.state')
    if '"components"' not in state:
        call('view.toggleFormUnit')
        time.sleep(2)
        state = call('designer.state')
    components = unwrap(state)['components']
    target = next(c['name'] for c in components if c['class'] in ('TButton', 'TEdit', 'TLabel'))
    call('designer.select', 'name=' + target)
    time.sleep(1)
    print('component', target, 'font before', font_of(target))
    for _ in range(3):
        user32.ShowWindow(hwnd, 6)
        time.sleep(0.4)
        user32.ShowWindow(hwnd, 3)
        user32.SetForegroundWindow(hwnd)
        time.sleep(0.8)
        if user32.GetForegroundWindow() == hwnd:
            break
    # --designclick=x,y: the component chosen with a real click in the designer (window x, y read off 0-ide.png)
    for arg in sys.argv[3:]:
        if arg.startswith('--designclick='):
            dx, dy = (int(v) for v in arg[len('--designclick='):].split(','))
            r = wintypes.RECT()
            user32.GetWindowRect(hwnd, ctypes.byref(r))
            click(hwnd, r.left + dx, r.top + dy)
            target = unwrap(call('designer.state')).get('selected', target)
            print('selected in the designer', target)
    cell = unwrap(call('inspector.valueRect', 'name=Font'))
    if not isinstance(cell, dict):
        raise NotInFront('no Font row: %s' % cell)
    print('Font cell', cell)
    shot(hwnd, '0-ide')
    if 'inspectoronly' in sys.argv[3:]:
        # the inspector active (its Font row clicked), captured, nothing more
        click(hwnd, cell['x'] + cell['width'] // 3, cell['y'] + cell['height'] // 2)
        shot(hwnd, '1-inspector-active')
        raise NotInFront('inspectoronly: stopped after the shot')
    if by_double_click:
        click(hwnd, cell['x'] + cell['width'] // 3, cell['y'] + cell['height'] // 2, double=True)
    else:
        # the selected row's '...' sits at the value cell's right end; select the row first
        click(hwnd, cell['x'] + cell['width'] // 3, cell['y'] + cell['height'] // 2)
        click(hwnd, cell['x'] + cell['width'] - cell['height'] // 2, cell['y'] + cell['height'] // 2)
    dialog = None
    for _ in range(20):
        dialog = window(lambda t: t in ('글꼴', 'Font'))
        if dialog:
            break
        time.sleep(0.3)
    if not dialog:
        shot(hwnd, '1-no-dialog')
        raise NotInFront('no Font dialog opened')
    time.sleep(0.8)
    dpi = user32.GetDpiForWindow(dialog)
    print('dialog', dialog, 'dpi', dpi, 'foreground is it', user32.GetForegroundWindow() == dialog)
    sc = lambda v: v * dpi // 96

    def at(x, y):
        pt = wintypes.POINT(sc(x), sc(y))
        user32.ClientToScreen(dialog, ctypes.byref(pt))
        return pt.x, pt.y

    shot(dialog, '1-open')
    # the dialog's lists (Vcl.FontDialog, 96 dpi): top 66, name x 16, style x 244, size x 382
    for index, (name, x, y) in enumerate([('name row 3', 76, 66 + 62), ('style bold', 284, 66 + 60),
                                          ('size row 3', 402, 66 + 60)]):
        before = wintypes.RECT()
        user32.GetWindowRect(dialog, ctypes.byref(before))
        click(dialog, *at(x, y))
        after = wintypes.RECT()
        user32.GetWindowRect(dialog, ctypes.byref(after))
        if (before.left, before.top) != (after.left, after.top):
            print('  the dialog moved: %d,%d -> %d,%d' % (before.left, before.top, after.left, after.top))
        shot(dialog, '%d-%s' % (index + 2, name.replace(' ', '-')))
        print('clicked', name)
    cr = wintypes.RECT()
    user32.GetClientRect(dialog, ctypes.byref(cr))
    # OK: the footer's first of two buttons from the right
    click(dialog, *at(cr.right * 96 // dpi - 150, cr.bottom * 96 // dpi - 22))
    time.sleep(1)
    print('dialog closed', window(lambda t: t in ('글꼴', 'Font')) is None)
    print('font after', font_of(target))
except NotInFront as stop:
    print('STOP:', stop)
finally:
    user32.SetCursorPos(old.x, old.y)
    proc.kill()
