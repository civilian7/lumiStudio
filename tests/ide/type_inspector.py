"""Type into the Object Inspector with the real keyboard and mouse: a copy of ..\\samples\\database\\customers opened, a component
selected, its Hint value clicked, letters typed, Backspace, Home + Del, Ctrl+A and new text, Enter; then Korean
through the IME (2-beolsik keys). The IDE's settings are its own (LOCALAPPDATA under out), the user's untouched.
  python -I type_inspector.py <bin folder> <out folder>
Prints each step's value (designer.formText) and saves a png after each."""
import ctypes, json, os, shutil, subprocess, sys, time
from ctypes import wintypes

user32 = ctypes.windll.user32
imm32 = ctypes.windll.imm32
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
proc = subprocess.Popen([os.path.join(bindir, 'lumiStudio.exe')], cwd=root, env=env)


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
    """Real input only into the IDE: stop when another window is in front (a chat would get the keys)"""
    front = user32.GetForegroundWindow()
    if front != hwnd:
        title = ctypes.create_unicode_buffer(128)
        user32.GetWindowTextW(front, title, 128)
        owner = wintypes.DWORD()
        user32.GetWindowThreadProcessId(front, ctypes.byref(owner))
        name = ctypes.create_unicode_buffer(128)
        user32.GetClassNameW(front, name, 128)
        r = wintypes.RECT()
        user32.GetWindowRect(front, ctypes.byref(r))
        raise NotInFront('the IDE is not the foreground window (%s %r visible=%s rect=%d,%d,%d,%d, %s) - nothing typed' % (
            name.value, title.value, bool(user32.IsWindowVisible(front)), r.left, r.top, r.right, r.bottom, "the IDE's own" if owner.value == proc.pid else 'another program'))


class GUITHREADINFO(ctypes.Structure):
    _fields_ = [('cbSize', wintypes.DWORD), ('flags', wintypes.DWORD), ('hwndActive', wintypes.HWND),
                ('hwndFocus', wintypes.HWND), ('hwndCapture', wintypes.HWND), ('hwndMenuOwner', wintypes.HWND),
                ('hwndMoveSize', wintypes.HWND), ('hwndCaret', wintypes.HWND), ('rcCaret', wintypes.RECT)]


def os_focus():
    """the window Windows sends the keys to: its class, title, and whether it is the IDE's main window"""
    info = GUITHREADINFO()
    info.cbSize = ctypes.sizeof(info)
    thread = user32.GetWindowThreadProcessId(hwnd, None)
    user32.GetGUIThreadInfo(thread, ctypes.byref(info))
    name = ctypes.create_unicode_buffer(128)
    user32.GetClassNameW(info.hwndFocus, name, 128)
    title = ctypes.create_unicode_buffer(128)
    user32.GetWindowTextW(info.hwndFocus, title, 128)
    return '%s %r main=%s' % (name.value, title.value, info.hwndFocus == hwnd)


def key(vk, up=False):
    if not up:
        ensure_front()
    user32.keybd_event(vk, 0, 2 if up else 0, 0)


def press(vk, *mods):
    for m in mods:
        key(m)
    key(vk)
    time.sleep(0.03)
    key(vk, True)
    for m in reversed(mods):
        key(m, True)
    time.sleep(0.15)


def type_text(text):
    for ch in text:
        press(0xBF if ch == '/' else ord(ch.upper()))


def shot(name, hwnd):
    r = wintypes.RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(r))
    path = os.path.join(outdir, name + '.png')
    cmd = ("Add-Type -AssemblyName System.Drawing; $b=New-Object Drawing.Bitmap %d,%d; $g=[Drawing.Graphics]::FromImage($b); "
           "$g.CopyFromScreen(%d,%d,0,0,$b.Size); $b.Save('%s'); $g.Dispose(); $b.Dispose()") % (
        r.right - r.left, r.bottom - r.top, r.left, r.top, path)
    subprocess.run(['powershell', '-NoProfile', '-Command', cmd])


def hint_value(component):
    """the component's Hint in the form text (lumi .form: Name: TClass { Prop = value }), None when not set"""
    text = unwrap(call('designer.formText'))
    inside, value = False, None
    for line in str(text).splitlines():
        s = line.strip()
        if s.startswith(component + ':') and s.endswith('{'):
            inside = True
        elif inside and (s == '}' or s.endswith('{')):
            break
        elif inside and s.startswith('Hint = '):
            value = s[len('Hint = '):]
    return value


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
    print('open folder', call('ide.openFolder', 'path=' + project)[:120])
    print('open form', call('ide.openFile', 'path=' + os.path.join(project, 'CustomerForm.pas'))[:120])
    time.sleep(2)
    state = call('designer.state')
    print('state', state[:200])
    if '"components"' not in state:
        call('view.toggleFormUnit')
        time.sleep(2)
        state = call('designer.state')
    components = unwrap(state)['components']
    target = next(c['name'] for c in components if c['class'] in ('TEdit', 'TButton', 'TLabel'))
    print('component', target, call('designer.select', 'name=' + target)[:80])
    time.sleep(1)
    # a background process may not take the foreground: minimized and back maximized, the IDE comes to the front
    # (nothing of another program over the inspector)
    for _ in range(3):
        user32.ShowWindow(hwnd, 6)  # SW_MINIMIZE
        time.sleep(0.4)
        user32.ShowWindow(hwnd, 3)  # SW_MAXIMIZE
        user32.SetForegroundWindow(hwnd)
        time.sleep(0.8)
        if user32.GetForegroundWindow() == hwnd:
            break
    ensure_front()

    def click_hint():
        cell = unwrap(call('inspector.valueRect', 'name=Hint'))
        if not isinstance(cell, dict):
            raise NotInFront('no Hint row: %s (inspector on %s)' % (cell, unwrap(call('designer.state')).get('selected')))
        x, y = cell['x'] + cell['width'] // 3, cell['y'] + cell['height'] // 2
        user32.SetCursorPos(x, y)
        time.sleep(0.3)
        ensure_front()
        if user32.GetAncestor(user32.WindowFromPoint(wintypes.POINT(x, y)), 2) != hwnd:
            raise NotInFront('another window covers the inspector at %d,%d - not clicked' % (x, y))
        user32.mouse_event(0x2, 0, 0, 0, 0)
        time.sleep(0.05)
        user32.mouse_event(0x4, 0, 0, 0, 0)
        time.sleep(0.6)
        focused = unwrap(call('ide.state')).get('focused', '')
        print('clicked', cell, 'at', x, y, 'focus', focused, 'windows focus', os_focus())
        # typing only into a text box: else Ctrl+A and Del would be the designer's (every component deleted)
        if 'Edit' not in focused:
            raise NotInFront('the click did not open the value for typing (focus: %s) - nothing typed' % focused)

    steps = []
    if '--trace' in sys.argv:
        click_hint()
        for name, keys in [('q', (0x51,)), ('Backspace', (0x08,)), ('w', (0x57,)), ('e', (0x45,)),
                           ('Home', (0x24,)), ('Del', (0x2E,)), ('Ctrl+A', (0x41, 0x11)), ('x', (0x58,)),
                           ('Ctrl+Z', (0x5A, 0x11))]:
            press(*keys)
            time.sleep(0.3)
            state = unwrap(call('ide.state'))
            print('%-10s focus %s text %r selected %s' % (name, state.get('focused'), state.get('focusedText'),
                  unwrap(call('designer.state')).get('selected')))
        press(0x1B)
        raise SystemExit
    click_hint()
    press(0x41, 0x11)  # Ctrl+A: the old value all
    type_text('abc')
    shot('1-typed', hwnd)
    press(0x08)  # Backspace
    shot('2-backspace', hwnd)
    press(0x24)  # Home
    press(0x2E)  # Del
    shot('3-del', hwnd)
    press(0x0D)  # Enter
    time.sleep(0.5)
    steps.append(('abc, Backspace, Home, Del', hint_value(target), "'b'"))
    print(steps[-1])
    alive = target in call('designer.state')
    steps.append(('component kept after Del', alive, True))
    click_hint()
    press(0x41, 0x11)
    type_text('xy')
    press(0x25)  # Left
    type_text('z')
    press(0x0D)
    time.sleep(0.5)
    steps.append(('Ctrl+A, xy, Left, z', hint_value(target), "'xzy'"))
    # Korean through the IME: Hangul mode on the window's input context, 2-beolsik g k s -> 한
    click_hint()
    press(0x41, 0x11)
    press(0x15)  # the Hangul key: Korean input (another process cannot set the IDE's IME mode)
    time.sleep(0.3)
    type_text('gks')
    shot('4-composing', hwnd)
    type_text('rmf')  # 한글
    press(0x08)  # Backspace in the middle of composing
    shot('5-korean', hwnd)
    press(0x0D)
    time.sleep(0.5)
    press(0x15)  # back to the mode it was in
    steps.append(('Korean gks rmf Backspace', hint_value(target), "'한그' (composition ㄹ taken back)"))
    shot('6-end', hwnd)
    # the code editor: Korean composed in place there too (it gets the input method's messages the same way)
    call('view.toggleFormUnit')
    time.sleep(1.5)
    focused = unwrap(call('ide.state')).get('focused', '')
    if 'CodeEditor' not in focused:
        raise NotInFront('the code editor is not focused (%s) - nothing typed' % focused)
    shot('6b-code-view', hwnd)
    print('after the code view: in front', unwrap(call('ide.state')).get('foreground'))
    press(0x23, 0x11)  # Ctrl+End
    press(0x0D)
    type_text('//')  # '/' is VK_OEM_2 - typed below
    press(0x15)
    type_text('gks')
    shot('7-editor-composing', hwnd)
    press(0x15)
    time.sleep(0.5)
    editor = unwrap(call('editor.text'))
    text = editor.get('text', '') if isinstance(editor, dict) else str(editor)
    steps.append(('code editor Korean', text.rstrip()[-4:], "'//한' at the end"))
    for name, got, wanted in steps:
        print('%-28s got %r  wanted %s' % (name, got, wanted))
finally:
    user32.SetCursorPos(old.x, old.y)
    proc.kill()
