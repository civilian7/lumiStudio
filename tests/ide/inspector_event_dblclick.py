r"""Double-click an event's value in the Object Inspector with the real mouse (user 2026-12-07: no method was made).
A copy of ..\samples\database\customers, the IDE's settings its own (LOCALAPPDATA under out). Before every click: the IDE in
front and the window under the pointer the IDE's, else stop.
  python -I inspector_event_dblclick.py <bin folder> <out folder>
Passes when the button's OnMouseEnter gets a handler: in the form text and a method in the unit."""
import ctypes, json, os, shutil, subprocess, sys, time
from ctypes import wintypes

user32 = ctypes.windll.user32
user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
bindir, outdir = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
root = os.path.dirname(bindir)
os.makedirs(outdir, exist_ok=True)
project = os.path.join(outdir, 'customers')
shutil.rmtree(project, ignore_errors=True)
shutil.copytree(os.path.join(os.path.dirname(root), 'samples', 'database', 'customers'), project, ignore=shutil.ignore_patterns('out'))
unit = os.path.join(project, 'CustomerForm.pas')
env = dict(os.environ)
env['PATH'] = bindir + ';' + env['PATH']
env['LOCALAPPDATA'] = os.path.join(outdir, 'appdata')
shutil.rmtree(env['LOCALAPPDATA'], ignore_errors=True)
os.makedirs(env['LOCALAPPDATA'], exist_ok=True)
if os.environ.get('TRACE'):
    env['LUMI_INPUT_TRACE'] = os.path.join(outdir, 'input.log')
    if os.path.exists(env['LUMI_INPUT_TRACE']):
        os.remove(env['LUMI_INPUT_TRACE'])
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
    return unwrap(done.stdout.strip()) if done.returncode == 0 else 'ERROR ' + done.stderr.strip()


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


def double_click(x, y):
    user32.SetCursorPos(x, y)
    time.sleep(0.4)
    ensure_front()
    if user32.GetAncestor(user32.WindowFromPoint(wintypes.POINT(x, y)), 2) != hwnd:
        raise NotInFront('another window is at %d,%d - not clicked' % (x, y))
    for _ in range(2):
        user32.mouse_event(0x2, 0, 0, 0, 0)
        time.sleep(0.03)
        user32.mouse_event(0x4, 0, 0, 0, 0)
        time.sleep(0.08)
    time.sleep(1.5)


def shot(name):
    r = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(r))
    path = os.path.join(outdir, name + '.png')
    cmd = ("Add-Type -AssemblyName System.Drawing; $b=New-Object Drawing.Bitmap %d,%d; $g=[Drawing.Graphics]::FromImage($b); "
           "$g.CopyFromScreen(%d,%d,0,0,$b.Size); $b.Save('%s'); $g.Dispose(); $b.Dispose()") % (
        r.right - r.left, r.bottom - r.top, r.left, r.top, path)
    subprocess.run(['powershell', '-NoProfile', '-Command', cmd])


hwnd = None
for _ in range(120):
    time.sleep(0.5)
    hwnd = main_window()
    if hwnd:
        break
time.sleep(6)
old = wintypes.POINT()
user32.GetCursorPos(ctypes.byref(old))
ok = False
try:
    print('open form', str(call('ide.openFile', 'path=' + unit))[:100])
    time.sleep(2)
    state = call('designer.state')
    if not (isinstance(state, dict) and state.get('components')):
        call('view.toggleFormUnit')
        time.sleep(2)
        state = call('designer.state')
    print('state', str(state)[:300])
    print('select', call('designer.select', 'name=AddButton'))
    print('selected', str(call('designer.state'))[:200])
    for probe in ('OnClick', 'Caption'):
        print('probe', probe, call('inspector.valueRect', 'name=' + probe))
    time.sleep(1)
    for _ in range(3):
        user32.ShowWindow(hwnd, 6)
        time.sleep(0.4)
        user32.ShowWindow(hwnd, 3)
        user32.SetForegroundWindow(hwnd)
        time.sleep(0.8)
        if user32.GetForegroundWindow() == hwnd:
            break
    ensure_front()
    cell = call('inspector.valueRect', 'name=OnMouseEnter', 'page=events')
    print('cell', cell)
    if not isinstance(cell, dict):
        raise NotInFront('no OnMouseEnter row: %s' % cell)
    time.sleep(0.8)
    cell = call('inspector.valueRect', 'name=OnMouseEnter')
    double_click(cell['x'] + cell['width'] // 2, cell['y'] + cell['height'] // 2)
    shot('after')
    form = str(call('designer.formText'))
    text = call('editor.text', 'path=' + unit)
    source = text.get('text', '') if isinstance(text, dict) else str(text)
    in_form = 'OnMouseEnter = AddButtonMouseEnter' in form
    in_unit = 'TCustomerForm.AddButtonMouseEnter' in source
    print('form names the handler:', in_form, '| the unit has the method:', in_unit)
    caret = call('editor.caret')
    print('front file', caret)
    if isinstance(caret, dict):
        lines = source.splitlines()
        for number in range(max(1, caret['line'] - 3), min(len(lines), caret['line'] + 2) + 1):
            print('%4d%s %s' % (number, '>' if number == caret['line'] else ' ', lines[number - 1]))
    ok = in_form and in_unit
except NotInFront as e:
    print('STOPPED:', e)
finally:
    user32.SetCursorPos(old.x, old.y)
    proc.terminate()
print('OK' if ok else 'FAILED')
