r"""What a user does with the keyboard in the IDE, judged by what comes of it: the files on the disk, the text, the form.

The self test calls the IDE's own methods; a key also has to find its command, the command has to be enabled in that state,
and the focus has to be where it is. A bug between those is seen here only (Ctrl+S did nothing after the form had been
changed and its code was in front: every method behind it was right).

Each path is a function below: it starts with fresh files, presses keys, and returns nothing or what is wrong. A new bug a
user reports gets a path here first, seen failing, then the fix.

The keys are posted to the IDE's window with the keyboard state of its thread, so nothing is typed on the user's screen. Run
it on a desktop of its own (no path uses the clipboard: the desktops share it).
  python -I user_paths.py <bin folder> [path name ...]"""
import contextlib, ctypes, json, os, re, shutil, subprocess, sys, threading, time, urllib.request
from ctypes import wintypes as w

user32, kernel32 = ctypes.WinDLL('user32'), ctypes.WinDLL('kernel32')
bindir = os.path.abspath(sys.argv[1])
work = os.path.join(os.path.dirname(bindir), 'out', 'userpaths', str(os.getpid()))   # more than one may run at once
project = UNIT = FORM = OTHER = ''   # a folder of its own for each path (write_files)
FILES = {
    'Project1.lumiproj': '{ "main": "Project1.fpr", "paths": ["."] }\n',
    'Project1.fpr': '''program Project1;

{$APPTYPE GUI}

uses
  Vcl.Forms, Other, Form1;

begin
  Application.Initialize;
  Application.CreateForm(TForm1, Form1Instance);
  Application.Run;
end.
''',
    'Form1.pas': '''unit Form1;

interface

uses
  Classes, Vcl.Forms, Vcl.Panel;

type
  TForm1 = class(TForm)
    Panel1: TPanel;
  end;

var
  Form1Instance: TForm1;

implementation

{$R *.form}

end.
''',
    'Form1.form': '''format 1

form Form1: TForm1 {
  Height = 480
  Caption = "Form1"
  Panel1: TPanel {
    Bounds = (40, 60, 560, 316)
    Caption = "Panel1"
  }
}
''',
    'Other.pas': 'unit Other;\n\ninterface\n\nimplementation\n\nend.\n'}
SHIFT, CTRL, ALT = 0x10, 0x11, 0x12
KEYS = {'F2': 0x71, 'F3': 0x72, 'F4': 0x73, 'F9': 0x78, 'F12': 0x7B, 'Del': 0x2E, 'Enter': 13, 'Esc': 27, 'Home': 0x24,
        'End': 0x23, 'Down': 0x28, 'Right': 0x27, 'Up': 0x26,
        'Back': 8, 'Tab': 9, 'Space': 32, 'F5': 0x74, 'F7': 0x76, 'F8': 0x77, 'F11': 0x7A}


def write_files(name):
    global project, UNIT, FORM, OTHER
    project = os.path.join(work, name)
    UNIT, FORM, OTHER = (os.path.join(project, n) for n in ('Form1.pas', 'Form1.form', 'Other.pas'))
    os.makedirs(project)
    for name, text in FILES.items():
        with open(os.path.join(project, name), 'w', encoding='utf-8', newline='\r\n') as f:
            f.write(text)


def disk(path):
    with open(path, encoding='utf-8-sig') as f:
        return f.read()


def until(condition, seconds=4.0):
    """the condition's value once it is true, or its last one: no path waits longer than it has to"""
    end = time.time() + seconds
    while True:
        value = condition()
        if value or time.time() > end:
            return value
        time.sleep(0.05)


class GUITHREADINFO(ctypes.Structure):
    _fields_ = [('cbSize', w.DWORD), ('flags', w.DWORD), ('hwndActive', w.HWND), ('hwndFocus', w.HWND), ('hwndCapture', w.HWND),
                ('hwndMenuOwner', w.HWND), ('hwndMoveSize', w.HWND), ('hwndCaret', w.HWND), ('rcCaret', w.RECT)]


user32.PostMessageW.argtypes = [w.HWND, w.UINT, w.WPARAM, w.LPARAM]
user32.WindowFromPoint.argtypes, user32.WindowFromPoint.restype = [w.POINT], w.HWND
user32.GetAncestor.argtypes, user32.GetAncestor.restype = [w.HWND, w.UINT], w.HWND


class Ide:
    def __init__(self):
        self.eyes = None
        env = dict(os.environ)
        env['PATH'] = bindir + ';' + env['PATH']
        env['LOCALAPPDATA'] = os.path.join(work, 'appdata')
        env['LUMI_INPUT_TRACE'] = os.path.join(work, 'input.log')
        stand_in = os.path.join(work, 'agent.py')
        with open(stand_in, 'w', encoding='utf-8') as f:
            f.write('import sys\nfor line in iter(sys.stdin.readline, ""):\n'
                    '    open(sys.argv[1], "a", encoding="utf-8").write(line)\n    if line.strip() == "stop": break\n')
        settings = os.path.join(env['LOCALAPPDATA'], 'Lumi', 'lumiStudio')
        os.makedirs(settings, exist_ok=True)
        with open(os.path.join(settings, 'options.json'), 'w', encoding='utf-8') as f:
            json.dump({'assistantCommand': '"%s" -I -X utf8 "%s" "%s"' % (sys.executable, stand_in, os.path.join(work, 'agent.txt'))}, f)
        self.process = subprocess.Popen([os.path.join(bindir, 'lumiStudio.exe'), project], cwd=work, env=env)
        self.info = os.path.join(env['LOCALAPPDATA'], 'Lumi', 'ide', '%d.json' % self.process.pid)
        self.window = until(lambda: os.path.exists(self.info) and self.main_window(), 40)
        if not self.window:
            sys.exit('the IDE did not start')
        until(lambda: 'error' not in self.rpc('ide.state', {}), 20)
        time.sleep(1)

    def windows(self, titled=True):
        found = []

        @ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)
        def each(handle, _):
            pid = w.DWORD()
            user32.GetWindowThreadProcessId(handle, ctypes.byref(pid))
            text = ctypes.create_unicode_buffer(200)
            user32.GetWindowTextW(handle, text, 200)
            if pid.value == self.process.pid and user32.IsWindowVisible(handle) and (text.value or not titled):
                found.append((handle, text.value))
            return True
        user32.EnumWindows(each, 0)
        return found

    def main_window(self):
        return next((h for h, text in self.windows() if 'lumiStudio' in text), None)

    def rpc(self, command, args):
        with open(self.info, encoding='utf-8') as f:
            info = json.load(f)
        body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': 'ide/call', 'params': {'command': command, 'args': args}})
        request = urllib.request.Request('http://127.0.0.1:%d/rpc' % info['http'], body.encode('utf-8'),
                                         {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + info['token']})
        with urllib.request.urlopen(request, timeout=30) as answer:
            return json.loads(answer.read().decode('utf-8'))

    def call(self, command, **args):
        answer = self.rpc(command, args)
        if 'error' in answer:
            raise RuntimeError('%s: %s' % (command, answer['error'].get('message')))
        value = answer.get('result')
        return value.get('result', value) if isinstance(value, dict) else value

    def text(self):
        return self.call('editor.text')['text'].replace('\r\n', '\n')

    def press(self, keys, window=None):
        """'Ctrl+S', 'Shift+Ctrl+S', 'F12'"""
        *held, key = keys.split('+')
        self.stroke(KEYS.get(key) or ord(key), {SHIFT: 'Shift' in held, CTRL: 'Ctrl' in held, ALT: 'Alt' in held}, window)

    def type(self, text, window=None):
        """each letter by its key, down and up: Windows makes the letter of it, as when a person types"""
        for letter in text:
            code = user32.VkKeyScanW(ord(letter))
            self.stroke(code & 0xFF, {SHIFT: code >> 8 & 1, CTRL: False, ALT: False}, window)

    def stroke(self, code, held, window):
        window = window or self.keys_go_to()
        state = (ctypes.c_ubyte * 256)()
        for key, down in held.items():
            state[key] = 0x80 if down else 0
        scan = user32.MapVirtualKeyW(code, 0) << 16 | (0x1000000 if 0x21 <= code <= 0x2E else 0)
        system, alt = (4, 0x20000000) if held[ALT] and not held[CTRL] else (0, 0)
        thread, own = user32.GetWindowThreadProcessId(window, None), kernel32.GetCurrentThreadId()
        user32.AttachThreadInput(own, thread, True)
        user32.SetKeyboardState(state)
        user32.PostMessageW(window, 0x100 + system, code, scan | alt | 1)
        user32.PostMessageW(window, 0x101 + system, code, ctypes.c_int32(scan | alt | 0xC0000001).value)
        self.handled(window)
        user32.SetKeyboardState((ctypes.c_ubyte * 256)())
        user32.AttachThreadInput(own, thread, False)

    def handled(self, window):
        """until the window's thread waits for input again: what was posted, and the letter made of it, is done"""
        process = self.process._handle
        time.sleep(0.03)
        user32.SendMessageTimeoutW(window, 0, 0, 0, 2, 5000, None)
        user32.WaitForInputIdle(int(process), 2000)
        time.sleep(0.03)

    def look(self, only=None):
        """what every window of the IDE shows, the one in front first (or that of a program it runs)"""
        if not self.eyes:
            self.eyes = subprocess.Popen(['powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
                                          os.path.join(os.path.dirname(os.path.abspath(__file__)), 'eyes.ps1')],
                                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding='utf-8')
        rows = []
        for window in [(only, '')] if only else self.windows(titled=False):
            self.eyes.stdin.write('%d\n' % window[0])
            self.eyes.stdin.flush()
            for row in json.loads(self.eyes.stdout.readline()):
                row['window'] = window[0]
                rows.append(row)
        self.last = rows
        return rows

    def find(self, name, type=None, inside=None):
        """the element with that name (a menu item's accelerator and shortcut left out), or None"""
        plain = lambda text: re.sub(r'\s*\(.*\)$', '', text).rstrip('.').strip()
        for row in self.look():
            if plain(row['name']) == plain(name) and type in (None, row['type']) and row['enabled'] and \
                    (inside is None or row['window'] == inside) and self.reachable(row):
                return row
        return None

    def reachable(self, row):
        """its middle is on the screen and not under another window"""
        point = w.POINT(row['x'] + row['width'] // 2, row['y'] + row['height'] // 2)
        return user32.GetAncestor(user32.WindowFromPoint(point), 2) == row['window']

    def see(self, name, type=None, seconds=5):
        row = until(lambda: self.find(name, type), seconds)
        if not row:
            raise RuntimeError('"%s" is not to be seen' % name)
        return row

    def click(self, what, type=None, double=False, at=None, right=False):
        """a press and release where the element is, given to the window that is there (a person's click)"""
        row = self.see(what, type) if isinstance(what, str) else what
        x, y = at or (row['width'] // 2, row['height'] // 2)
        point = w.POINT(row['x'] + x, row['y'] + y)
        window = user32.WindowFromPoint(point)
        user32.ScreenToClient(window, ctypes.byref(point))
        where = point.y << 16 | (point.x & 0xFFFF)
        down, up, twice, held = (0x204, 0x205, 0x206, 2) if right else (0x201, 0x202, 0x203, 1)
        user32.PostMessageW(window, 0x200, 0, where)
        for message in (down, twice) if double else (down,):
            user32.PostMessageW(window, message, held, where)
            user32.PostMessageW(window, up, 0, where)
        time.sleep(0.2)

    def menu(self, *names):
        self.click(names[0], 'MenuItem')
        for name in names[1:]:
            self.click(name, 'MenuItem')

    def keys_go_to(self):
        """the window of the IDE that has the keyboard: a dialog in front, else the main one"""
        info = GUITHREADINFO(cbSize=ctypes.sizeof(GUITHREADINFO))
        user32.GetGUIThreadInfo(user32.GetWindowThreadProcessId(self.window, None), ctypes.byref(info))
        return info.hwndFocus or info.hwndActive or self.window

    def fresh(self, name):
        """a new project, the unit's code in front and the focus in it"""
        write_files(name)
        self.call('ide.openFolder', path=project)
        self.call('ide.openFile', path=UNIT)
        until(lambda: self.text() == FILES['Form1.pas'])
        self.show('code')
        self.click(self.editor(), at=(160, 200))
        self.press('Ctrl+Home')

    def front(self):
        """what of the tab is to be seen: its form or its code"""
        return 'code' if any(i.get('command') == 'search.find' and i['enabled']
                             for i in self.call('menu.items', menu='search')['items'] if isinstance(i, dict)) else 'form'

    def show(self, side):
        if self.front() != side:
            self.press('F12')
            if not until(lambda: self.front() == side):
                raise RuntimeError('F12 does not show the ' + side)

    def editor(self):
        """the middle of the window: the code or the form in front"""
        page = [row for row in self.look() if row['cls'] == 'TPageTabSheet']
        return max(page, key=lambda row: row['width'] * row['height'])

    def question(self):
        """a dialog that came over the IDE: its texts, or None"""
        window = next((h for h, _ in self.windows() if h != self.window and user32.GetWindow(h, 4)), None)
        return window and ' '.join(row['name'] for row in self.look() if row['window'] == window).strip()

    def place(self, component, x, y):
        """from the palette, as one finds it there: searched, pressed, put on the form"""
        box = next(row for row in self.look() if row['type'] == 'Edit' and
                   any(p['cls'] == 'TPageTabSheet' and p['x'] <= row['x'] <= p['x'] + p['width'] and
                       p['y'] <= row['y'] <= p['y'] + 40 and p['x'] > 800 for p in self.last))
        self.click(box)
        self.press('Ctrl+A')
        self.type(component)
        self.click(dict(box, y=box['y'] + box['height'] + 2, height=24))
        form = self.editor()
        self.click(form, at=(x, y))

    def move_panel(self):
        self.call('form.setBounds', path=FORM, name='Panel1', left=8, top=8, width=200, height=100)


def moved():
    return '560' not in disk(FORM)


def wrong(ok, what):
    return None if ok else what


def save_typed_code(ide):
    ide.type('//a')
    ide.press('Ctrl+S')
    return wrong(until(lambda: disk(UNIT).startswith('//aunit')), 'the unit is not written')


def save_after_undo(ide):
    ide.type('//a')
    ide.press('Ctrl+S')
    until(lambda: disk(UNIT).startswith('//a'))
    for _ in range(4):
        ide.press('Ctrl+Z')
    if ide.text() != FILES['Form1.pas']:
        return 'Ctrl+Z did not take back what was typed'
    ide.press('Ctrl+S')
    return wrong(until(lambda: disk(UNIT).startswith('unit')), 'the text taken back is not written')


def save_form_from_its_code(ide):
    ide.move_panel()
    ide.show('code')
    ide.press('Ctrl+S')
    return wrong(until(moved), 'the form behind the code is not written')


def save_code_from_its_form(ide):
    ide.type('//')
    ide.show('form')
    ide.press('Ctrl+S')
    return wrong(until(lambda: disk(UNIT).startswith('//')), 'the code behind the form is not written')


def save_all_files(ide):
    ide.type('//a')
    ide.click('Other.pas', 'TreeItem', double=True)
    until(lambda: ide.text().startswith('unit Other'))
    ide.type('//b')
    ide.press('Shift+Ctrl+S')
    return wrong(until(lambda: disk(UNIT).startswith('//a') and '//b' in disk(OTHER)), 'not both files are written')


def save_leaves_other_files(ide):
    ide.type('//a')
    ide.click('Other.pas', 'TreeItem', double=True)
    until(lambda: ide.text().startswith('unit Other'))
    ide.type('//b')
    ide.press('Ctrl+S')
    if not until(lambda: '//b' in disk(OTHER)):
        return 'the file in front is not written'
    return wrong(disk(UNIT).startswith('unit'), 'a file that is not in front was written too')


def save_in_second_window(ide):
    ide.call('view.newEditWindow')
    second = until(lambda: next((h for h, text in ide.windows() if text.endswith(':2')), None))
    if not second:
        return 'no second window'
    ide.type('//w', second)
    ide.press('Ctrl+S', second)
    written = until(lambda: '//w' in disk(UNIT))
    user32.PostMessageW(second, 0x10, 0, 0)
    return wrong(written, 'the unit is not written from its second window')


def typing_on_the_form(ide):
    ide.show('form')
    ide.type('zz')
    return wrong(ide.text() == FILES['Form1.pas'], 'what is typed with the form in front goes into the code behind it')


def typing_after_a_tab_change(ide):
    ide.click('Other.pas', 'TreeItem', double=True)
    until(lambda: ide.text().startswith('unit Other'))
    ide.type('//')
    return wrong(ide.text().startswith('//unit Other'), 'typing goes to the file that was in front before')


def type_a_caption(ide):
    """the inspector's Caption of the panel, being typed: not left yet"""
    ide.show('form')
    ide.call('designer.select', name='Panel1')
    ide.click(ide.call('inspector.valueRect', name='Caption', page='properties'))
    ide.type('Kept')


def save_while_typing_a_property(ide):
    type_a_caption(ide)
    ide.press('Ctrl+S')
    return wrong(until(lambda: 'Kept' in disk(FORM)), 'the property being typed is not in the saved form')


def delete_key_while_typing_a_property(ide):
    type_a_caption(ide)
    ide.press('Home')
    ide.press('Del')
    return wrong('Panel1' in [c['name'] for c in ide.call('designer.state')['components']],
                 'Del in the property deleted the component')


def save_from_the_project_tree(ide):
    ide.type('//a')
    ide.click('Other.pas', 'TreeItem')
    ide.press('Ctrl+S')
    return wrong(until(lambda: disk(UNIT).startswith('//a')), 'Ctrl+S with the focus in the project tree saves nothing')


def leave_a_property_with_f12(ide):
    type_a_caption(ide)
    ide.press('F12')
    ide.press('Ctrl+S')
    return wrong(until(lambda: 'Kept' in disk(FORM)), 'the property being typed is lost with F12')


def keys_with_nothing_to_do(ide):
    """no error for a key pressed once too often"""
    for side in ('form', 'code'):
        ide.show(side)
        ide.click(ide.editor(), at=(140, 240))
        for key in ('Ctrl+Z', 'Shift+Ctrl+Z', 'Ctrl+S', 'Shift+Ctrl+S', 'Del', 'Ctrl+F', 'Esc', 'F3', 'Ctrl+R', 'Esc', 'Ctrl+E', 'Esc',
                    'Shift+F8', 'Alt+F5', 'Ctrl+F2', 'Alt+F8', 'Alt+F7', 'Shift+Ctrl+E', 'Esc', 'Ctrl+B', 'Ctrl+I'):
            ide.press(key)
            said = ide.question()
            if said and ('cannot run' in said or 'Error' in said or '오류' in said):
                return '%s on the %s: %s' % (key, side, said[:160])
            while ide.question():
                ide.press('Esc')
    return None


def new_dialog_with_a_name(ide):
    """File > New > Dialog: the template chosen with the keyboard, the name and the title typed"""
    ide.menu('파일', '새로 만들기', '대화상자')
    if not until(ide.question):
        return 'no window for the new dialog'
    ide.click('예/아니요 대화상자')
    ide.press('Tab')
    ide.press('Ctrl+A')
    ide.type('AskDialog')
    ide.press('Tab')
    ide.press('Tab')
    ide.type('Sure')
    ide.press('Enter')
    unit, form = os.path.join(project, 'AskDialogUnit.pas'), os.path.join(project, 'AskDialogUnit.form')
    if not until(lambda: os.path.exists(form) and not ide.question()):
        return 'the dialog is not made: %s' % ide.question()
    if not until(lambda: ide.front() == 'form'):
        return 'its form is not in front'
    made = disk(form)
    if 'Caption = "Sure"' not in made or 'YesButton' not in made or 'NoButton' not in made:
        return 'not what was chosen: ' + made[:300]
    return wrong('AskDialogUnit' in disk(os.path.join(project, 'Project1.fpr')) and 'function Execute' in disk(unit), 'the unit is not in the program')


def first_program(ide):
    """from File > New to the running program, with the mouse and the keyboard only"""
    ide.menu('파일', '새로 만들기', 'VCL 폼 애플리케이션')
    if not until(ide.question):
        return 'no dialog for the new project'
    ide.press('Ctrl+A')
    ide.type('Hello')
    place = next(row for row in ide.look() if row['cls'] == 'TButtonEdit')
    ide.click(place, at=(20, 12))
    ide.press('Ctrl+A')
    ide.type(work + '\\made')
    ide.press('Enter')
    folder = os.path.join(work, 'made', 'Hello')
    unit = os.path.join(folder, 'Unit1.pas')
    if not until(lambda: os.path.exists(unit) and not ide.question()):
        return 'the project is not made: %s' % ide.question()
    until(lambda: ide.find('Unit1.pas', 'TreeItem') and ide.front() == 'form')
    ide.place('TEdit', 130, 130)
    ide.place('TButton', 130, 190)
    ide.click(ide.editor(), at=(150, 200), double=True)
    if not until(lambda: 'Button1Click' in ide.text() and ide.front() == 'code'):
        return 'a double click on the button makes no handler'
    ide.type('Caption := Edit1.Text;')
    ide.press('F9')

    def program():
        found = []

        @ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)
        def each(handle, _):
            pid = w.DWORD()
            user32.GetWindowThreadProcessId(handle, ctypes.byref(pid))
            text = ctypes.create_unicode_buffer(100)
            user32.GetWindowTextW(handle, text, 100)
            if text.value in ('Form1', 'World') and pid.value != ide.process.pid and user32.IsWindowVisible(handle):
                found.append(handle)
            return True
        user32.EnumWindows(each, 0)
        return found and found[0]
    window = until(program, 60)
    if not window:
        return 'F9 does not run it: %s' % (ide.question() or json.dumps(ide.call('messages.list'), ensure_ascii=False)[:400])
    if 'Edit1.Text' not in disk(unit):
        return 'it runs, but the unit is not saved'
    time.sleep(0.5)
    seen = [row for row in ide.look(window)]
    ide.click(next(row for row in seen if row['type'] == 'Edit'))
    for _ in range(12):
        ide.press('Del', window)
        ide.press('Back', window)
    ide.type('World', window)
    ide.click(next(row for row in seen if row['cls'] == 'TButton'))
    title = ctypes.create_unicode_buffer(100)
    if not until(lambda: user32.GetWindowTextW(window, title, 100) and title.value == 'World'):
        return 'its button does not set the caption: %s' % title.value
    user32.PostMessageW(window, 0x10, 0, 0)
    closed = until(lambda: not user32.IsWindow(window), 10)
    return wrong(closed and not ide.question(), 'closing the program leaves the IDE with: %s' % ide.question())


def find_and_find_again(ide):
    caret = lambda: ide.call('editor.caret')['line']
    ide.press('Ctrl+F')
    until(lambda: ide.call('ide.state')['focused'].startswith('TEdit'), 2)
    ide.type('TForm1')
    ide.press('Enter')
    first = caret()
    ide.press('Esc')
    ide.press('F3')
    second = caret()
    return wrong(first > 1 and second > first, 'Ctrl+F stops at line %s, F3 at %s' % (first, second))


def closing_asks_about_what_is_not_saved(ide):
    ide.type('//a')
    windows = len(ide.windows())
    user32.PostMessageW(ide.window, 0x10, 0, 0)
    asked = until(lambda: ide.process.poll() is not None or len(ide.windows()) > windows)
    if ide.process.poll() is not None:
        return 'the IDE closed without asking'
    dialog = next((h for h, _ in ide.windows() if h != ide.window), None)
    if not asked or not dialog:
        return 'no question'
    ide.press('Esc', dialog)
    until(lambda: len(ide.windows()) == windows)
    return wrong(ide.process.poll() is None and ide.text().startswith('//a') and disk(UNIT).startswith('unit'),
                 'Esc does not leave everything as it was')


def undo_and_redo_on_the_form(ide):
    ide.move_panel()
    ide.show('form')
    left = lambda: ide.call('form.getProperty', path=FORM, component='Panel1', property='Width')
    after = str(left())
    ide.press('Ctrl+Z')
    if not until(lambda: str(left()) != after):
        return 'Ctrl+Z does not move the panel back'
    ide.press('Shift+Ctrl+Z')
    return wrong(until(lambda: str(left()) == after), 'Shift+Ctrl+Z does not move it again')


def palette_back_to_selecting(ide):
    """a component taken from the palette and thought better of: the arrow, Esc on the form, Esc in the palette"""
    ide.show('form')
    count = lambda: len(ide.call('designer.state')['components'])
    form, before = ide.editor(), count()

    def take(name):
        row = next((r for r in ide.look() if r['cls'] == 'TIdeToolPalette'), None)
        ide.click(row, at=(60, 24 + 12))

    def arrow():
        ide.click('선택 모드')

    for way, back in (('the arrow', arrow), ('Esc in the palette', lambda: ide.press('Esc'))):
        take(way)
        back()
        ide.click(form, at=(130, 130))
        if count() != before:
            return '%s: the click on the form still places a component' % way
    ide.click(form, at=(130, 130))
    take('')
    ide.click(form, at=(130, 130))
    if not until(lambda: count() == before + 1):
        return 'the chosen component is not placed'
    ide.click(form, at=(300, 250))
    return wrong(count() == before + 1, 'a second click places another one')


def palette_clicks(ide):
    """what a click on the palette leaves behind: only the marked row, chosen with the left button, waits to be placed"""
    ide.show('form')
    count = lambda: len(ide.call('designer.state')['components'])
    form = ide.editor()
    palette = next(r for r in ide.look() if r['cls'] == 'TIdeToolPalette')
    row = lambda number: (60, 24 * number + 12)
    faults = []

    def then_the_form(what, added):
        """the components `what` has added, and none by a click on the form after it"""
        nonlocal before
        until(lambda: count() == before + added, 1.5)
        if count() != before + added:
            faults.append('%s: %d added, not %d' % (what, count() - before, added))
        there = count()
        ide.click(form, at=(130, 130))
        time.sleep(0.3)
        if count() != there:
            faults.append('%s: a click on the form then places a component' % what)
        ide.press('Esc')
        before = count()

    before = count()
    ide.click(palette, at=row(3), double=True)
    then_the_form('a double click on a component', 1)
    ide.click(palette, at=row(3))
    ide.press('Down')
    then_the_form('a component chosen, then the next row by the key', 0)
    ide.click(palette, at=row(3))
    ide.click(palette, at=row(1), right=True)
    ide.press('Esc')
    then_the_form('a component chosen, then the menu of another', 0)
    ide.click(palette, at=row(3))
    ide.click(palette, at=row(0))
    ide.click(palette, at=row(0))
    ide.click(form, at=(130, 130))
    if not until(lambda: count() == before + 1):
        faults.append('a component chosen, then its page folded and unfolded: a click on the form does not place it')
    before = count()
    ide.click(palette, at=row(3))
    ide.click(palette, at=(palette['width'] - 4, palette['height'] - 6), double=True)
    time.sleep(0.3)
    if count() != before:
        faults.append('a double click on the scroll bar places the chosen component')
    return '; '.join(faults)


def submenus_under_the_mouse(ide):
    """the form's menu and the menu bar's: the mouse goes down every item, and the submenus open by themselves beside
    it, at the right edge of the screen too"""
    ide.show('form')
    user32.GetWindowRect.argtypes = [w.HWND, ctypes.POINTER(w.RECT)]
    before = {window for window, _ in ide.windows(titled=False)}
    popups = lambda: [window for window, _ in ide.windows(titled=False) if window not in before]
    faults = []
    delay = w.DWORD(400)
    user32.SystemParametersInfoW(0x6A, 0, ctypes.byref(delay), 0)  # SPI_GETMENUSHOWDELAY

    def rect(window):
        found = w.RECT()
        user32.GetWindowRect(window, ctypes.byref(found))
        return found

    def walk(what, wanted):
        if not until(popups, 2):
            faults.append(what + ': no menu')
            return
        menu = popups()[0]
        opened = []
        for row in [r for r in ide.look(only=menu) if r['type'] == 'MenuItem' and r['enabled'] and r['name']]:
            at = w.POINT(row['x'] + row['width'] // 2, row['y'] + row['height'] // 2)
            place = w.POINT(at.x, at.y)
            user32.ScreenToClient(menu, ctypes.byref(place))
            user32.PostMessageW(menu, 0x200, 0, place.y << 16 | (place.x & 0xFFFF))
            # the submenu that was open stays for Windows' delay; only then is this item's there, or none
            time.sleep(delay.value / 1000 + 0.07)
            if len(popups()) > 1:
                opened.append(row['name'])
                below = rect(next(window for window in popups() if window != menu))
                if below.left <= at.x < below.right and below.top <= at.y < below.bottom:
                    faults.append('%s > %s opens over itself' % (what, row['name']))
        if len(opened) < wanted:
            faults.append('%s: only %s open' % (what, ', '.join(opened) or 'none'))
        for _ in range(3):
            if popups():
                ide.press('Esc')
        until(lambda: not popups(), 2)

    ide.click(ide.editor(), at=(130, 130), right=True)
    walk('the form', 2)
    ide.click('보기', 'MenuItem')
    walk('View', 2)

    # a submenu open, the mouse goes along the menu bar: each menu opens at once
    ide.click('보기', 'MenuItem')
    until(popups, 2)
    tops = [r for r in ide.look(only=ide.window) if r['type'] == 'MenuItem' and r['name'] in ('파일', '편집', '프로젝트', '도구')]
    tops = [r for r in tops if r['y'] == min(t['y'] for t in tops)]  # not the project tree's
    for top in tops + tops[:1]:
        last = popups()
        at = w.POINT(top['x'] + top['width'] // 2, top['y'] + top['height'] // 2)
        user32.ScreenToClient(ide.window, ctypes.byref(at))
        user32.PostMessageW(ide.window, 0x200, 0, at.y << 16 | (at.x & 0xFFFF))
        if not until(lambda: popups() and popups() != last, 0.3):
            faults.append('the mouse comes to %s: its menu does not open' % top['name'])
    if len(tops) != 4:
        faults.append('the menu bar: of its menus %s found' % [(r['name'], r['x'], r['y']) for r in tops])
    for _ in range(3):
        if popups():
            ide.press('Esc')
    until(lambda: not popups(), 2)
    user32.ShowWindow(ide.window, 9)
    form, width = ide.editor(), user32.GetSystemMetrics(0)
    window = rect(ide.window)
    user32.SetWindowPos(ide.window, 0, window.left + width - 60 - (form['x'] + 130), window.top, 0, 0, 0x15)
    time.sleep(0.5)
    ide.click(ide.editor(), at=(130, 130), right=True)
    walk('the form at the right edge', 2)
    user32.SetWindowPos(ide.window, 0, window.left, window.top, 0, 0, 0x15)
    return '; '.join(faults)


def delete_component(ide):
    ide.show('form')
    ide.call('designer.select', name='Panel1')
    ide.press('Del')
    if not until(lambda: 'Panel1' not in [c['name'] for c in ide.call('designer.state')['components']]):
        return 'Del does not delete the selected panel'
    ide.press('Ctrl+S')
    return wrong(until(lambda: 'Panel1' not in disk(FORM) and 'Panel1' not in disk(UNIT)),
                 'the panel is still in the saved form or unit')


def compile_what_is_typed(ide):
    ide.type('x')
    ide.press('Ctrl+F9')
    errors = until(lambda: ide.call('messages.list'), 25)
    return wrong('Form1.pas' in json.dumps(errors), 'compiling says no error for the text on the screen')


def go_to(ide, line, right=0):
    ide.press('Alt+G')
    until(ide.question)
    ide.press('Ctrl+A')
    ide.type(str(line))
    ide.press('Enter')
    until(lambda: not ide.question())
    for _ in range(right):
        ide.press('Right')


def enter_after_a_closed_begin(ide):
    """Enter after a begin that has its end: a line, and no second end, whatever else the unit declares"""
    text = ('unit Form1;\n\ninterface\n\nuses\n  SysUtils;\n\ntype\n  EMine = class(Exception);\n  TBox<T: record> = class\n  end;\n\n'
            'implementation\n\nprocedure Work(ACount: Integer);\nbegin\n  var Kind := case ACount of 1: 2; else 3;\n'
            '  if Kind > 1 then\n  begin\n    WriteLn(ACount);\n  end;\nend;\n\nend.\n')
    ide.call('editor.setText', text=text)
    go_to(ide, line_of(text, 'if Kind') + 1)
    ide.press('End')
    ide.press('Enter')
    if not until(lambda: ide.text() != text):
        return 'Enter does nothing'
    return wrong(ide.text().count('end;') == text.count('end;'), 'an end more: ' + ide.text())


def clean_uses(ide):
    """Refactor > Clean Uses from the code's menu: what a type or an interpolated string needs is not listed, what
    nothing needs goes, and the unit still compiles"""
    text = ('unit Form1;\n\ninterface\n\nuses\n  System.Classes, System.Math, Other, Vcl.Forms, Vcl.Panel;\n\ntype\n  TForm1 = class(TForm)\n'
            '    Panel1: TPanel;\n  private\n    FNames: TStringList;\n  end;\n\nvar\n  Form1Instance: TForm1;\n\nimplementation\n\n{$R *.form}\n\n'
            "procedure Show(A: Integer);\nbegin\n  OutputDebugString(PChar($'most {Max(A, 2)}'));\nend;\n\nend.\n")
    text = text.replace('System.Math, ', 'System.Math, Winapi.Windows, ')
    ide.call('editor.setText', text=text)
    ide.click(ide.editor(), at=(160, 200), right=True)
    ide.click('리팩터링', 'MenuItem')
    ide.click('uses 정리', 'MenuItem')
    window = until(lambda: next((h for h, name in ide.windows() if name == 'uses 정리'), None))
    if not window:
        return 'no dialog: %s' % ide.question()
    listed = [row['name'] for row in ide.look(window) if row['type'] in ('ListItem', 'CheckBox')]
    if listed != ['Other']:
        ide.press('Esc')
        return 'to take out: %s' % listed
    ide.press('Enter')
    # the preview of what changes
    until(lambda: any(name == '리팩터링 미리 보기' for _, name in ide.windows()))
    ide.press('Enter')
    if not until(lambda: 'Other' not in ide.text()):
        return 'Other is still used'
    ide.press('Ctrl+F9')
    errors = until(lambda: ide.call('messages.list'), 25)
    return wrong('"error"' not in json.dumps(errors), 'it does not compile: %s' % json.dumps(errors)[:400])


def rename_to(ide, name):
    ide.press('Shift+Ctrl+E')
    if not until(ide.question):
        return False
    ide.press('Ctrl+A')
    ide.type(name)
    ide.press('Enter')
    return until(lambda: not ide.question() and name in ide.text())


def line_of(text, what):
    return next(i for i, line in enumerate(text.splitlines(), 1) if what in line)


def rename_in_the_code(ide):
    """the form's class and one of its components renamed where they are declared: the form file goes with them"""
    ide.show('form')
    ide.show('code')
    go_to(ide, line_of(ide.text(), 'TForm1 = class'), 4)
    if not rename_to(ide, 'TMain'):
        return 'the class is not renamed: %s' % ide.question()
    go_to(ide, line_of(ide.text(), 'Panel1: TPanel'), 6)
    if not rename_to(ide, 'Side'):
        return 'the component is not renamed: %s' % ide.question()
    if ide.front() != 'code':
        return 'the rename left the code'
    # taken back and made again in the code: the form goes with it, both ways
    for keys, name in (('Ctrl+Z', 'Panel1'), ('Shift+Ctrl+Z', 'Side')):
        ide.press(keys)
        ide.press('Shift+Ctrl+S')
        if not until(lambda: '  %s: TPanel' % name in disk(FORM) and name in disk(UNIT)):
            return '%s: %s is not in both: %s' % (keys, name, disk(FORM))
    # the caret's moves between the two are steps of their own
    for keys, name in (('Ctrl+Z', 'TForm1'), ('Shift+Ctrl+Z', 'TMain')):
        for _ in range(4):
            if name + ' = class' not in ide.text():
                ide.press(keys)
        ide.press('Shift+Ctrl+S')
        if not until(lambda: 'form Form1: %s {' % name in disk(FORM) and name + ' = class' in disk(UNIT)):
            return '%s: %s is not in both: %s' % (keys, name, disk(FORM))
    ide.press('Shift+Ctrl+Z')
    ide.press('Shift+Ctrl+Z')
    ide.press('Shift+Ctrl+S')
    until(lambda: 'Side: TPanel' in disk(FORM))
    form, unit = disk(FORM), disk(UNIT)
    if 'form Form1: TMain {' not in form or 'Side: TPanel' not in form or 'Panel1:' in form:
        return 'the form file has the old names: ' + form[:200]
    return wrong('TMain = class' in unit and unit.count('Side') == 1 and 'Panel1' not in unit, 'the unit: ' + unit)


def property_words(ide):
    """Ctrl+Space in a property: stored and default, and what each can be given"""
    ide.show('code')
    go_to(ide, line_of(ide.text(), 'Panel1: TPanel'))
    ide.press('End')
    ide.press('Enter')
    for typed, expected in (('property Checked: Boolean sto', 'Checked: Boolean stored'), (' Fa', 'stored False'),
                            (' def', 'False default'), (' ', 'default True')):
        ide.type(typed)
        ide.press('Ctrl+Space')
        if not until(lambda: expected in ide.text(), 1):
            ide.press('Enter')
        if not until(lambda: expected in ide.text()):
            return 'no "%s": %s' % (expected, ide.text())
    return ''


def sql_id_by_key(ide):
    """Ctrl+Shift+G: a statement in a string gets its id, taken back in one step; elsewhere a GUID"""
    ide.show('code')
    go_to(ide, line_of(ide.text(), 'implementation'), 14)
    ide.press('Enter')
    ide.type("const Query = 'SELECT 1 FROM goods';")
    ide.press('Shift+Ctrl+G')
    found = re.search(r"'SELECT /\* sql-id: [0-9a-z]{13} \*/ 1 FROM goods';", ide.text())
    if not found:
        return 'no id: ' + ide.text()
    ide.press('Ctrl+Z')
    if "'SELECT 1 FROM goods';" not in ide.text():
        return 'not taken back in one step: ' + ide.text()
    ide.press('Enter')
    ide.press('Shift+Ctrl+G')
    return wrong(re.search(r"\['\{[0-9A-F-]{36}\}'\]", ide.text()), 'no GUID outside SQL: ' + ide.text())


def debugging(ide):
    """a breakpoint, stepping, run to the cursor, out of the routine, stop: with the keys"""
    code = """unit Other;

interface

procedure Count;

implementation

procedure Count;
begin
  var Total := 0;
  for var I := 1 to 3 do
    Total := Total + I;
  Total := Total * 2;
end;

procedure Twice;
begin
  Count;
  Count;
end;

initialization
  Twice;

end.
"""
    ide.click('Other.pas', 'TreeItem', double=True)
    until(lambda: 'unit Other' in ide.text())
    ide.call('editor.setText', path=OTHER, text=code)
    ide.click(ide.editor(), at=(140, 100))
    ide.press('Ctrl+S')
    state = lambda: ide.call('debug.state')

    def stopped(line):
        return until(lambda: state()['paused'] and state()['line'] == line, 6)

    go_to(ide, 13)
    ide.press('F5')
    ide.press('F9')
    if not until(lambda: state()['paused'], 60):
        return 'the breakpoint does not stop the program: %s' % ide.question()
    until(lambda: not ide.question())
    if state()['line'] != 13:
        return 'stopped at line %d, not 13' % state()['line']
    ide.press('F5')
    go_to(ide, 14)
    ide.press('F4')
    if not stopped(14):
        return 'F4 does not run to the cursor: %s' % state()
    if not until(lambda: 'TOTAL = 6' in [x.upper() for x in state()['locals']]):
        return 'the locals: %s' % state()['locals']
    ide.press('Shift+F8')
    if not until(lambda: state()['paused'] and state()['line'] in (19, 20), 6):
        return 'Shift+F8 does not leave the routine: %s' % state()
    ide.press('F8')
    if not until(lambda: state()['paused'] and state()['line'] in (20, 21), 6):
        return 'F8: %s' % state()
    ide.press('Ctrl+F2')
    if not until(lambda: not state()['running'], 6):
        return 'Ctrl+F2 does not end the program'
    # the keys are the editor's again
    ide.type('//x')
    return wrong(until(lambda: '//x' in ide.text()), 'after debugging typing does not reach the code')


def menu_designer(ide):
    """a menu bar put on the form, its items made in the designer's window, Esc closes it"""
    ide.show('form')
    ide.place('TMenuBar', 120, 100)
    ide.click(ide.editor(), at=(130, 110), double=True)
    if not until(ide.question):
        return 'a double click on the menu bar opens nothing'
    ide.click('추가', 'Button')
    ide.click('하위 메뉴 추가', 'Button')
    ide.press('Esc')
    if not until(lambda: not ide.question()):
        return 'Esc does not close the menu designer'
    ide.press('Ctrl+S')
    until(lambda: 'MenuBar1' in disk(FORM))
    form = disk(FORM)
    if form.count('새 메뉴 항목') != 2:
        return 'the items are not in the form: ' + form
    ide.press('Ctrl+Z')
    ide.press('Ctrl+Z')
    ide.press('Ctrl+S')
    return wrong(until(lambda: '새 메뉴 항목' not in disk(FORM)), 'undo leaves the items: ' + disk(FORM))


def windows_by_key(ide):
    """the windows and panels the keys open, from the code and from the form: each takes the focus, Esc gives it back"""
    for side, dialogs in (('code', ('Ctrl+F12', 'Shift+F12', 'Alt+0', 'Shift+Ctrl+F', 'Alt+G', 'Alt+F11', 'Ctrl+F5')),
                          ('form', ('Ctrl+F12', 'Shift+F12', 'Alt+0', 'Shift+Ctrl+F'))):
        ide.show(side)
        for key in dialogs:
            ide.click(ide.editor(), at=(140, 240))
            ide.press(key)
            if not until(ide.question, 2):
                return '%s opens nothing from the %s' % (key, side)
            ide.press('Esc')
            if not until(lambda: not ide.question(), 2):
                return '%s: Esc does not close it: %s' % (key, ide.question()[:100])
        for key in ('F11', 'Shift+Alt+F11', 'Ctrl+Alt+F11'):
            ide.click(ide.editor(), at=(140, 240))
            ide.press(key)
            if not until(lambda: any(row['type'] == 'Tree' and row['focused'] for row in ide.look()), 2):
                return '%s from the %s: the panel has not the focus' % (key, side)
    return None


def git(*args):
    subprocess.run(['git', '-c', 'user.name=t', '-c', 'user.email=t@localhost', '-c', 'core.autocrlf=false', *args],
                   cwd=project, check=True, capture_output=True, creationflags=0x08000000)


def write(path, text):
    with open(path, 'w', encoding='utf-8', newline='\r\n') as f:
        f.write(text)


def open_review(ide):
    """in a git repository of its own, View > Tool Windows > Review Changes: the files as they are now are the baseline"""
    git('init', '-q')
    git('add', '-A')
    git('commit', '-q', '-m', 'start')
    ide.menu('보기', '도구 창', '변경 검토')
    ide.see('파일 되돌리기')
    if ide.call('review.files')['files']:
        raise RuntimeError('changes right after the baseline')


def listed(ide):
    return {os.path.basename(item['path']): item['change'] for item in ide.call('review.files')['files']}


def answer_revert(ide, name, answer):
    """the file chosen in the list, Revert File, the question answered"""
    ide.click('새로 고침', 'Button')
    row = until(lambda: next((r for r in ide.look() if r['name'].startswith(name + '   ')), None))
    if not row:
        raise RuntimeError(name + ' is not in the list')
    ide.click(row, at=(20, row['height'] // 2))
    ide.click('파일 되돌리기')
    if not until(ide.question):
        raise RuntimeError('no question before a file is reverted')
    ide.click(answer, 'Button')
    until(lambda: not ide.question())


def review_reverts_a_file(ide):
    """another program changes a unit: Revert File brings the text back, Ctrl+Z in the editor the change"""
    open_review(ide)
    changed = FILES['Form1.pas'].replace('Classes, ', 'Classes, SysUtils, ').replace('implementation\n', 'implementation\n\n// added\n')
    write(UNIT, changed)
    answer_revert(ide, 'Form1.pas', '예')
    if not until(lambda: disk(UNIT) == FILES['Form1.pas']):
        return 'the file is not as at the baseline'
    if 'Form1.pas' in listed(ide):
        return 'a reverted file is still listed'
    ide.call('ide.openFile', path=UNIT)
    ide.show('code')
    ide.click(ide.editor(), at=(160, 200))
    for _ in range(2):   # the click that moved the caret is a step of its own
        if ide.text() == FILES['Form1.pas']:
            ide.press('Ctrl+Z')
    return wrong(ide.text() == changed, 'Ctrl+Z does not bring the change back in one step')


def review_reverts_one_change(ide):
    """two changes, the first one's menu > Revert: the second one stays"""
    open_review(ide)
    write(UNIT, FILES['Form1.pas'].replace('unit Form1;\n', 'unit Form1;\n// first\n').replace('{$R *.form}\n', '{$R *.form}\n// second\n'))
    ide.click('새로 고침', 'Button')
    until(lambda: any(r['name'].startswith('Form1.pas   ') for r in ide.look()))
    sides = sorted((r for r in ide.look() if 'TextEditor' in r['cls'] or 'CodeEditor' in r['cls']), key=lambda r: -r['x'])
    if not sides:
        return 'the comparison shows no text: %s' % sorted({r['cls'] for r in ide.last})
    ide.click(sides[0], at=(100, 22), right=True)
    ide.click('되돌리기', 'MenuItem')
    if not until(lambda: '// first' not in disk(UNIT)):
        return 'the change is not reverted'
    return wrong('// second' in disk(UNIT), 'the other change is gone too')


def review_keeps_unsaved_text(ide):
    """typed and not saved, and the file changed outside too: a revert is refused, neither is lost"""
    ide.type('//mine')
    open_review_text = ide.text()
    ide.menu('보기', '도구 창', '변경 검토')
    ide.see('파일 되돌리기')
    outside = FILES['Form1.pas'].replace('implementation\n', 'implementation\n\n// theirs\n')
    write(UNIT, outside)
    time.sleep(1.5)
    while ide.question():
        ide.press('Esc')
        time.sleep(0.3)
    answer_revert(ide, 'Form1.pas', '예')
    if not until(ide.question):
        return 'a refused revert says nothing'
    ide.press('Esc')
    until(lambda: not ide.question())
    if disk(UNIT) != outside:
        return 'the other program\'s text was written over'
    ide.call('ide.openFile', path=UNIT)
    kept = ide.text() == open_review_text
    write(UNIT, open_review_text)
    return wrong(kept, 'what was typed is gone')


def review_added_and_deleted(ide):
    """a new file stays when the question is answered with No; a deleted one comes back"""
    open_review(ide)
    added = os.path.join(project, 'New.pas')
    write(added, '// a new file, like no other\nconst Answer = 42;\n')
    os.remove(OTHER)
    if listed(ide) != {'New.pas': 'added', 'Other.pas': 'deleted'}:
        return 'listed: %s' % listed(ide)
    answer_revert(ide, 'New.pas', '아니요')
    if not os.path.exists(added):
        return 'No deletes the file'
    answer_revert(ide, 'Other.pas', '예')
    return wrong(until(lambda: os.path.exists(OTHER) and disk(OTHER) == FILES['Other.pas']), 'the deleted file is not back')


def review_brings_line_breaks_back(ide):
    """a program rewrote units (one of them not open) and a form with other line breaks, the text the same: Revert File
    writes the old ones"""
    open_review(ide)
    before = {name: open(name, 'rb').read() for name in (OTHER, UNIT, FORM)}
    for name, content in before.items():
        with open(name, 'wb') as f:
            f.write(content.replace(b'\r\n', b'\n'))
    for name, content in before.items():
        short = os.path.basename(name)
        if listed(ide).get(short) != 'modified':
            return short + ' is not listed'
        answer_revert(ide, short, '예')
        if not until(lambda: open(name, 'rb').read() == content):
            return short + ' is not as at the baseline'
    return wrong(not listed(ide), 'still listed: %s' % listed(ide))


def page_control_keeps_its_look(ide):
    """the IDE gives its own tab groups their look: a page control on a form being designed keeps what the form says"""
    write(UNIT, FILES['Form1.pas'].replace('Vcl.Panel;', 'Vcl.Panel, Vcl.PageControl;').replace(
        'Panel1: TPanel;', 'Panel1: TPanel;\n    Pages: TPageControl;\n    Plain: TPageControl;'))
    write(FORM, FILES['Form1.form'][:-2] + '''  Pages: TPageControl {
    Bounds = (40, 390, 200, 60)
    TabStyle = tsPill
    TabBarHeight = 36
  }
  Plain: TPageControl {
    Bounds = (260, 390, 200, 60)
  }
}
''')
    ide.call('ide.openFile', path=FORM)
    ide.show('form')
    time.sleep(1.5)
    ide.move_panel()
    ide.press('Ctrl+S')
    if not until(moved):
        return 'the form is not written'
    text = disk(FORM)
    if 'TabStyle = tsPill' not in text or 'TabBarHeight = 36' not in text:
        return 'the look of the page control is not the form\'s: ' + text
    return wrong(text.count('TabBarHeight') == 1, 'the page control without a look of its own is given one')


def unit_of_a_new_component(ide):
    """a component from another unit: its unit goes to the end of the uses clause, past a comment with a semicolon, once"""
    write(UNIT, FILES['Form1.pas'].replace('Classes, ', 'Classes { not; this }, '))
    if not until(lambda: 'not; this' in ide.call('editor.text', path=UNIT)['text']):
        return 'the unit written outside is not read'
    ide.call('form.add', path=FORM, name='Clock', x=300, y=20, **{'class': 'TTimer'})
    ide.move_panel()
    clause = ide.call('editor.text', path=UNIT)['text'].replace('\r\n', '\n').split('uses\n')[1].split('\n\ntype')[0]
    return wrong(clause == '  Classes { not; this }, Vcl.Forms, Vcl.Panel, Vcl.Timers;', 'the clause: ' + clause)


def close_a_changed_form(ide):
    """module.close, the form changed and its code not: an error, or with discard closed without a question"""
    ide.move_panel()
    listed_as = next(m for m in ide.call('module.list')['modules'] if m['path'].lower() == UNIT.lower())
    if not listed_as['modified']:
        return 'module.list does not say that the form has changes'
    refused = ide.rpc('module.close', {'path': UNIT})
    if 'error' not in refused:
        return 'closed without discard'
    ide.call('module.close', path=UNIT, discard=True)
    if any(m['path'].lower() == UNIT.lower() for m in ide.call('module.list')['modules']):
        return 'still open'
    return wrong(not moved(), 'the change given up is written')


def assistant_again(ide):
    """View > Tool Windows > AI Assistant with a command of the test's (no agent, nothing is sent anywhere): it starts
    again after it has ended, and the selection goes into its input without Enter"""
    state = lambda: ide.call('assistant.state')
    for run in ('first', 'second'):
        ide.menu('보기', '도구 창', 'AI 도우미')
        if not until(lambda: state()['running'], 5):
            return 'the %s start: not running' % run
        if run == 'first':
            ide.type('stop')
            ide.press('Enter')
            if not until(lambda: not state()['running'], 5):
                return 'the command did not end'
    got = os.path.join(work, 'agent.txt')
    ide.call('ide.openFile', path=UNIT)
    ide.show('code')
    ide.click(ide.editor(), at=(160, 200), right=True)
    ide.click('AI 도우미로 보내기', 'MenuItem')
    until(lambda: not state()['pending'], 8)
    time.sleep(0.5)
    before = disk(got)
    ide.press('Enter')
    if not until(lambda: '@Form1.pas#L' in disk(got), 5):
        return 'the place did not arrive: %r' % disk(got)
    ide.type('stop')
    ide.press('Enter')
    until(lambda: not state()['running'], 5)
    return wrong('@Form1.pas' not in before, 'it was sent without Enter')


def status_of_what_is_in_front(ide):
    """the one status bar tells of the form while it is in front, of the code after F12; the tabs over the editor
    change the two; a selection is counted; a zoom is chosen from its cell"""
    bar = lambda id: ide.call('status.get', id=id)
    ide.show('form')
    ide.click(next(r for r in ide.look() if r['type'] == 'TreeItem' and r['name'] == 'Panel1'))
    if not until(lambda: bar('position').startswith('Panel1') and '×' in bar('position')):
        return 'a control is chosen, the status bar says "%s"' % bar('position')
    for key, name in (('Up', 'Form1'), ('Down', 'Panel1')):
        ide.press(key)
        if not until(lambda: bar('position').startswith(name)):
            return '%s in the structure does not choose %s: "%s"' % (key, name, bar('position'))
    for name, side in (('코드', 'code'), ('디자인', 'form'), ('코드', 'code')):
        ide.click(next(r for r in ide.look() if r['name'] == name and r['type'] == 'TabItem'))
        if not until(lambda: ide.front() == side):
            return 'the tab %s does not bring the %s' % (name, side)
    if not until(lambda: re.match(r'\d+:\d+$', bar('position'))):
        return 'the code is in front, the status bar says "%s"' % bar('position')
    ide.press('Ctrl+A')
    if not until(lambda: '자 선택' in bar('position')):
        return 'all is selected, the status bar says "%s"' % bar('position')
    ide.click('100%')
    ide.click('150%', 'MenuItem')
    if not until(lambda: bar('zoom') == '150%'):
        return '150%% chosen, the status bar says "%s"' % bar('zoom')


def api_client_expert(ide):
    """Tools > API Client, an expert in a window of its own: a click in its list opens what is clicked, its Ctrl+S is its
    own, what is not saved is asked about; turned off and on again in the packages' list it goes and comes back"""
    def window():
        return next((h for h, text in ide.windows() if 'API 클라이언트' in text and h != ide.window), None)

    def tabs():
        return {r['name'] for r in ide.look(window()) if r['type'] == 'TabItem'}

    def in_menu():
        return sum(i.get('command') == 'tools.apiClient.show' for i in ide.call('menu.items', menu='tools')['items'] if isinstance(i, dict))

    def in_window(name, type=None):
        return next((r for r in ide.look(window()) if r['name'] == name and type in (None, r['type'])), None)

    ide.type('x')
    ide.menu('도구', 'API 클라이언트')
    if not until(window, 10):
        return 'its window does not open'
    if user32.GetWindow(window(), 4):
        return 'its window belongs to the IDE\'s: it always stays over it'
    ide.click(in_window('새 컬렉션', 'TreeItem'))
    if not until(lambda: '새 컬렉션' in tabs(), 2):
        return 'a click on the collection does not open it: %s' % tabs()
    ide.click(in_window('새 요청 추가') or in_window('새 요청', 'Button'))
    ide.press('Enter')
    ide.press('Ctrl+S')
    asked = until(lambda: next((h for h, _ in ide.windows() if user32.GetWindow(h, 4) == window()), None))
    if not asked:
        return 'Ctrl+S there does not ask for a file'
    user32.PostMessageW(asked, 0x111, 2, 0)
    until(lambda: not user32.IsWindow(asked))
    if 'x' in disk(UNIT).split('\n')[0]:
        return 'Ctrl+S there saves the unit of the IDE'
    first = window()
    user32.PostMessageW(first, 0x10, 0, 0)
    if not until(lambda: ide.find('취소', 'Button')):
        return 'closed with a changed collection, nothing is asked'
    ide.click('취소', 'Button')
    if until(lambda: not user32.IsWindow(first), 1):
        return 'Cancel closes it'
    user32.PostMessageW(first, 0x10, 0, 0)
    ide.click('아니요', 'Button')
    if not until(lambda: not user32.IsWindow(first)):
        return 'No does not close it'
    if in_menu() != 1:
        return 'the menu has it %d times' % in_menu()

    def switch():
        """its check box in Component > Install Packages"""
        ide.menu('컴포넌트', '패키지 설치')
        row = ide.see('API 클라이언트: HTTP 요청 보내기와 검사')
        ide.click(row, at=(12, row['height'] // 2))
        ide.click('확인', 'Button')
        until(lambda: not ide.question(), 2)

    ide.call('tools.apiClient.show')
    first = window()
    for _ in range(2):
        switch()
        if user32.IsWindow(first) or in_menu() or 'error' not in ide.rpc('tools.apiClient.show', {}):
            return 'turned off, it is still there'
        switch()
        ide.call('tools.apiClient.show')
        first = window()
        if not first or in_menu() != 1:
            return 'turned on again, it is not there once: %d' % in_menu()
    user32.PostMessageW(first, 0x10, 0, 0)


def target_platform(ide):
    """Linux chosen in the status bar, the program built and run there; Windows again from the project tree. Then a
    program with windows: Linux is not offered, and refused where it was chosen before. Without a toolchain for Linux or WSL: the choice alone"""
    def chosen():
        with open(os.path.join(project, 'Project1.lumiproj'), encoding='utf-8-sig') as f:
            return json.load(f).get('target', '')

    def cell():
        """the status bar's cell of the project: its name, configuration and platform"""
        return next((r for r in ide.look() if r['name'].endswith((' · Win64', ' · Linux64')) and r['type'] != 'MenuItem'), None)

    def built(name, head):
        path = os.path.join(project, 'out', 'debug', name)
        return until(lambda: os.path.exists(path) and open(path, 'rb').read(len(head)) == head, 60)

    def messages():
        return json.dumps(ide.call('messages.list'), ensure_ascii=False)

    # says where it runs in a file beside itself
    program = '''program Project1;

uses
  SysUtils;

var
  Said: TextFile;

begin
  AssignFile(Said, ExtractFilePath(ParamStr(0)) + 'ran.txt');
  Rewrite(Said);
  Write(Said, {$IFDEF LINUX}'Linux'{$ELSE}'Windows'{$ENDIF});
  CloseFile(Said);
end.
'''
    forms = disk(os.path.join(project, 'Project1.fpr'))
    main = os.path.join(project, 'Project1.fpr')

    def put(text):
        ide.call('ide.openFile', path=main)
        ide.call('editor.setText', path=main, text=text)
        ide.press('Ctrl+S')

    put(program)
    if not cell()['name'].endswith('Win64'):
        return 'the status bar does not start with Windows: %s' % cell()['name']
    ide.click(cell())
    ide.click('Linux 64비트', 'MenuItem')
    if not until(lambda: chosen() == 'linux64'):
        return 'Linux chosen in the status bar is not in the project file: "%s"' % chosen()
    if not until(lambda: cell()['name'].endswith('Linux64')):
        return 'the status bar still says %s' % cell()['name']
    ide.press('Ctrl+F9')
    if not built('linux64\\Project1', b'\x7fELF'):
        return 'no Linux program is built: ' + messages()[:600]
    time.sleep(3)
    ide.press('F9')
    said = lambda folder: os.path.join(project, 'out', 'debug', folder, 'ran.txt')
    if not until(lambda: os.path.exists(said('linux64')) and disk(said('linux64')) == 'Linux', 40):
        return 'the Linux program is not run: %s, %s' % (ide.question(), ide.call('debug.log'))
    until(lambda: not ide.call('debug.state').get('running'), 10)
    ide.click(next(r for r in ide.look() if r['type'] == 'TreeItem' and r['name'].startswith('대상 플랫폼')))
    ide.press('Right')
    row = [r for r in ide.look() if r['name'] == 'Windows 64비트' and r['type'] == 'TreeItem']
    if not row:
        return 'the project tree has no Windows below the platforms'
    ide.click(row[0], double=True)
    if not until(lambda: chosen() == '' and cell()['name'].endswith('Win64')):
        return 'Windows chosen in the project tree does not come back: "%s", %s' % (chosen(), cell()['name'])
    ide.press('Ctrl+F9')
    if not built('Project1.exe', b'MZ'):
        return 'no Windows program is built after the change: ' + messages()[:600]
    time.sleep(3)
    ide.press('F9')
    if not until(lambda: os.path.exists(said('')) and disk(said('')) == 'Windows', 40):
        return 'the Windows program is not run: %s' % ide.question()
    until(lambda: not ide.call('debug.state').get('running'), 10)
    put(forms)
    ide.click(cell())
    offered = lambda: [r['name'] for r in ide.look() if r['type'] == 'MenuItem' and r['name'].endswith('64비트')]
    if not until(offered) or 'Linux 64비트' in offered():
        return 'the platforms offered for a program with windows: %s' % offered()
    ide.press('Esc')
    until(lambda: not offered())
    # chosen while the program had none
    put(program)
    ide.click(cell())
    ide.click('Linux 64비트', 'MenuItem')
    until(lambda: chosen() == 'linux64')
    put(forms)
    ide.press('Ctrl+F9')
    return wrong(until(lambda: 'is not built for Linux' in messages(), 40), 'a program with windows is not refused: ' + messages()[:600])


def talk_in_the_run_panel(ide, target=''):
    """a program that asks: answered in the Run panel, under the debugger (with a stop on the way) and without it; one that
    goes on for ever ended by Ctrl+C there, and by Ctrl+F2; the exit code on the panel's tab"""
    program = '''program Project1;

{$APPTYPE CONSOLE}

uses
  SysUtils;

var
  Said: TextFile;
  Name: string;

begin
  Write('이름? ');
  ReadLn(Name);
  if GetEnvironmentVariable('PATH') = '' then
    Name := 'no environment';
  AssignFile(Said, ExtractFilePath(ParamStr(0)) + 'said.txt');
  Rewrite(Said);
  Write(Said, Name);
  CloseFile(Said);
  WriteLn('안녕하세요, ', Name);
  if Name = 'loop' then
    while True do
      Sleep(20);
  Halt(7);
end.
'''
    main = os.path.join(project, 'Project1.fpr')
    said = os.path.join(project, 'out', 'debug', target, 'said.txt')
    ide.call('ide.openFile', path=main)
    ide.call('editor.setText', path=main, text=program)
    ide.press('Ctrl+S')
    if target:
        with open(os.path.join(project, 'Project1.lumiproj'), 'w', encoding='utf-8') as f:
            f.write('{ "main": "Project1.fpr", "paths": ["."], "target": "%s" }\n' % target)
        ide.call('ide.openFolder', path=project)
        ide.call('ide.openFile', path=main)
    ide.click(ide.editor(), at=(160, 200))

    def going():
        return ide.call('debug.state').get('running') or ide.call('run.state').get('running')

    def tab():
        """the panel's tab and its caption"""
        return {r['name'] for r in ide.look() if r['name'].startswith('실행 - ')}

    def talk(start, name, seconds=60):
        """starts it and answers; what is wrong"""
        if os.path.exists(said):
            os.remove(said)
        ide.press(start)
        if not until(going, seconds):
            return '%s does not start it: %s, %s' % (start, ide.question(), json.dumps(ide.call('messages.list'), ensure_ascii=False)[:400])
        time.sleep(4 if target else 1.5)
        ide.type(name)
        ide.press('Enter')
        if not until(lambda: os.path.exists(said) and disk(said) == name, 10):
            return 'typed after %s, the answer does not reach the program' % start

    def ended(code):
        if not until(lambda: not going(), 10):
            return 'it does not end'
        if not until(lambda: tab() == {'실행 - 종료 코드 %d' % code}):
            return 'its exit code %d is not on the tab: %s' % (code, tab())

    fault = talk('Shift+Ctrl+F9', 'kim') or ended(7)
    if fault:
        return 'without the debugger: ' + fault
    line = line_of(program, "WriteLn('안녕")
    ide.call('debug.setBreakpoint', path=main, line=line)
    fault = talk('F9', 'lee')
    if fault:
        return fault
    if not until(lambda: ide.call('debug.state').get('paused'), 10):
        return 'it does not stop at the breakpoint'
    ide.press('F9')
    fault = ended(7)
    if fault:
        return 'after the stop: ' + fault
    ide.call('debug.removeBreakpoint', path=main, line=line)
    for start in 'F9', 'Shift+Ctrl+F9':
        for stop in 'Ctrl+C', 'Ctrl+F2':
            fault = talk(start, 'loop')
            if fault:
                return fault
            ide.press(stop)
            if not until(lambda: not going(), 10):
                return '%s does not end what %s started: %s' % (stop, start, ide.call('debug.state'))
            # (WSL gives the signal's number as the exit code, as a program that ended with 2 would)
            told = '종료 코드 2' if target and start != 'F9' else 'Ctrl+C로 끝남'
            if stop == 'Ctrl+C' and not until(lambda: tab() == {'실행 - ' + told}):
                return 'ended by Ctrl+C after %s, the tab says %s' % (start, tab())
    # let go by the debugger while it waits: it still has its panel
    os.remove(said)
    ide.press('F9')
    until(going, 60)
    time.sleep(4 if target else 1.5)
    ide.call('run.detach')
    if not until(lambda: not going(), 10):
        return 'Detach does not end the session'
    ide.type('park')
    ide.press('Enter')
    return wrong(until(lambda: os.path.exists(said) and disk(said) == 'park', 10), 'let go by the debugger, it gets no answer')


def program_of_another_project(ide):
    """a program runs on while another project is opened and built: it keeps its name until it ends"""
    def project_of(name, text):
        folder = os.path.join(project, name)
        os.makedirs(folder)
        write(os.path.join(folder, name + '.lumiproj'), '{ "main": "%s.fpr", "paths": ["."] }\n' % name)
        write(os.path.join(folder, name + '.fpr'), "program %s;\n\n{$APPTYPE CONSOLE}\n\nbegin\n  %s;\nend.\n" % (name, text))
        return folder

    def running():
        state = ide.call('run.state')
        return os.path.basename(state['program']) if state['running'] else ''

    ide.call('ide.openFolder', path=project_of('First', 'ReadLn'))
    ide.call('run.withoutDebugging')
    if not until(lambda: running() == 'First.exe', 60):
        return 'it does not start: %s' % json.dumps(ide.call('messages.list'), ensure_ascii=False)[:400]
    time.sleep(1.5)
    ide.type('a')
    ide.call('ide.openFolder', path=project_of('Second', "WriteLn('b')"))
    ide.call('ide.build')
    if running() != 'First.exe':
        return 'the program that runs is said to be ' + running()
    ide.press('Ctrl+F2')
    if not until(lambda: not running(), 10):
        return 'Ctrl+F2 does not end it'
    return wrong(until(lambda: any('First.exe 끝남' in r['name'] for r in ide.look())), 'its end is not told under its name')


def talk_in_the_run_panel_linux(ide):
    return talk_in_the_run_panel(ide, 'linux64')


def rename_the_open_project_folder(ide):
    """the folder of the project that is open is renamed in the Explorer, and back: the IDE does not hold it"""
    other = project + ' (2)'
    try:
        os.rename(project, other)
    except OSError as error:
        return 'the open project\'s folder cannot be renamed: %s' % error
    os.rename(other, project)


def project_file_being_written(ide):
    """another program holds the project file for a moment (Git, an editor) while the IDE reads it: no error window"""
    path = os.path.join(project, 'Project1.lumiproj')
    kernel32.CreateFileW.restype = w.HANDLE
    for _ in range(4):
        held = kernel32.CreateFileW(path, 0x40000000, 0, None, 3, 0, None)
        released = threading.Timer(0.4, lambda: kernel32.CloseHandle(w.HANDLE(held)))
        released.start()
        info = ide.rpc('project.info', {})
        released.join()
        if 'error' in info or ide.question():
            return 'the IDE does not wait for it: %s %s' % (ide.question(), str(info)[:200])


def own_style_sheet_after_two_looks(ide):
    """Project > Style twice: the project's own sheet is still in app.css.bak"""
    sheet, own = os.path.join(project, 'app.css'), '/* the project\'s own */\n.a { color: red }\n'
    write(sheet, own)
    for steps in 1, 2:
        threading.Thread(target=lambda: ide.rpc('project.style', {}), daemon=True).start()
        if not until(ide.question):
            return 'no list of looks'
        before = disk(sheet)
        for _ in range(steps):
            ide.press('Down')
        ide.press('Enter')
        if not until(lambda: disk(sheet) != before):
            return 'look %d is not applied' % steps
        until(lambda: not ide.question())
    return wrong(disk(sheet + '.bak') == own, 'app.css.bak is not the sheet of the project')


def screen_of_a_query(ide):
    """A data source's Make Screen: the fields of the query's statement as it is now, one step to undo, and a statement
    that deletes is not run"""
    import sqlite3
    data = os.path.join(project, 'shop.db')
    with contextlib.closing(sqlite3.connect(data)) as db:
        db.executescript('create table goods(id integer primary key, "R&D" varchar(20)); insert into goods(id) values(1), (2);'
                         'create table people(no integer primary key, "u\u017cyj \u00e9" boolean);')
    ide.call('ide.openFile', path=FORM)
    for kind in 'TDatabase', 'TQuery', 'TDataSource':
        ide.call('form.add', path=FORM, x=620, y=20, **{'class': kind})
    put = lambda component, name, value: ide.call('designer.setProperty', component=component, property=name, value=value)
    put('Database1', 'DatabaseName', 'shop.db')
    put('Query1', 'Database', 'Database1')
    put('DataSource1', 'DataSet', 'Query1')

    def wizard(sql):
        put('Query1', 'SQL', sql)
        threading.Thread(target=lambda: ide.rpc('designer.runVerb', {'component': 'DataSource1', 'verb': '화면 만들기...'}),
                         daemon=True).start()
        until(ide.question)
        return ide.question() or ''

    def make():
        ide.click('입력 폼', 'RadioButton')
        ide.click('만들기', 'Button')
        until(lambda: not ide.question())
        return ide.call('designer.formText')

    if 'R&D' not in wizard('select * from goods'):
        return 'the fields of goods are not offered: ' + ide.question()
    text = make()
    if 'Caption = "R&&D"' not in text:
        return 'the & of a field name is an access key'
    ide.call('edit.undo')
    if 'fldId' in ide.call('designer.formText'):
        return 'one undo does not take the screen away'
    wizard('with x as (select 1 as id) delete from goods where id in (select id from x) returning id')
    with contextlib.closing(sqlite3.connect(data)) as db:
        left = db.execute('select count(*) from goods').fetchone()[0]
    if left != 2:
        return 'the statement that deletes was run'
    ide.press('Esc')
    until(lambda: not ide.question())
    if 'R&D' in wizard('select * from people'):
        return 'the fields of the statement before are offered'
    return wrong('Caption = "u\u017cyj \u00e9"' in make(), 'the check box lost letters of its caption')


def working_folder_that_is_no_path(ide):
    """A project whose working folder is not a path opens, and its form too; running it says why it does not start"""
    file = os.path.join(project, 'Project1.lumiproj')
    settings = json.loads(disk(file))
    settings['runFolder'] = 'x|y*'
    write(file, json.dumps(settings))
    for command, path in ('ide.openFolder', project), ('ide.openFile', FORM):
        answer = ide.rpc(command, {'path': path})
        if 'error' in answer:
            return '%s: %s' % (command, answer['error']['message'])
    return wrong('x|y*' in ide.rpc('run.run', {}).get('error', {}).get('message', ''), 'running it does not name the folder')


def build_events_switched(ide):
    """Project Options > Build Events: no commands - not used, its box not to type in; used, a command typed, saved
    and run; not used any more - the command is kept and not run"""
    file = os.path.join(project, 'Project1.lumiproj')
    made = os.path.join(project, 'made.txt')

    def options():
        """the page, opened beside (the command answers when the dialog is closed)"""
        threading.Thread(target=lambda: ide.rpc('project.optionsPage', {'page': 5}), daemon=True).start()
        window = until(lambda: next((h for h, _ in ide.windows() if h != ide.window and user32.GetWindow(h, 4)), None), 8)
        if not window:
            raise RuntimeError('no options window')
        rows = until(lambda: sorted((r for r in ide.look(window) if r['type'] == 'CheckBox' and r['name'] == '사용'), key=lambda r: r['y']))
        boxes = [r for r in ide.last if r['type'] in ('Edit', 'Document') and r['width'] > 300 and r['height'] > 60]
        if not rows or not boxes:
            raise RuntimeError('not on the page: %s' % [(r['type'], r['name']) for r in ide.last])
        return window, rows[0], min(boxes, key=lambda r: r['y'])

    def done(window):
        ide.click(next(r for r in ide.look(window) if r['type'] == 'Button' and r['name'].startswith('확인')))
        if not until(lambda: window not in [h for h, _ in ide.windows()]):
            raise RuntimeError('OK does not close it: %s' % ide.question())

    def build():
        ide.press('Shift+F9')
        program = os.path.join(project, 'out', 'debug', 'Project1.exe')
        since = time.time()
        return until(lambda: os.path.exists(program) and os.path.getmtime(program) > since - 1, 40) and \
            until(lambda: not ide.question(), 10)  # its progress window closes by itself

    window, use, box = options()
    if box['enabled']:
        return 'not used, and its box takes text'
    ide.click(use, at=(10, use['height'] // 2))
    ide.type('echo 1 > made.txt')
    done(window)
    saved = json.loads(disk(file))
    if saved.get('preBuild') != ['echo 1 > made.txt'] or 'preBuildDisabled' in saved:
        return 'used: %s' % saved
    if not build() or not until(lambda: os.path.exists(made), 10):
        return 'the command is not run'
    os.remove(made)
    window, use, box = options()
    if not box['enabled']:
        return 'used, and its box is off'
    ide.click(use, at=(10, use['height'] // 2))
    done(window)
    saved = json.loads(disk(file))
    if saved.get('preBuild') != ['echo 1 > made.txt'] or saved.get('preBuildDisabled') is not True:
        return 'not used any more: %s' % saved
    return wrong(build() and not os.path.exists(made), 'turned off, it is run (or nothing built)')


def package_file_that_is_damaged(ide):
    """A package file cut off or not one: why it does not load is told (the same is read at each start of the IDE)"""
    whole = open(os.path.join(bindir, 'vcl.fpl'), 'rb').read()
    for name, data in ('empty.fpl', b''), ('other.fpl', b'MZ' + b'y' * 900), ('cut.fpl', whole[:len(whole) // 2]):
        path = os.path.join(work, name)
        with open(path, 'wb') as file:
            file.write(data)
        answers = []
        asked = threading.Thread(target=lambda: answers.append(ide.rpc('packages.install', {'path': path})), daemon=True)
        asked.start()
        if not until(lambda: name in (ide.question() or '')):
            return 'the user is not asked before %s is installed' % name
        ide.click('예(Y)', 'Button')
        asked.join(10)
        said = answers[0].get('error', {}).get('message', '') if answers else 'no answer'
        if 'Could not load package' not in said:
            return '%s: %r' % (name, said)


def project_file_with_wrong_values(ide):
    """a project file written by hand with a list or an object where a text belongs: it opens without that value, and
    the IDE goes on (an exception at every look at the state ended it)"""
    for number, text in enumerate(('{ "main": ["Project1.fpr"], "paths": ["."] }', '{ "main": {}, "paths": [{}, "."] }',
                                   '{ "main": "Project1.fpr", "target": ["linux64"] }',
                                   '{ "main": "Project1.fpr", "configurations": [1], "configuration": [2] }')):
        folder = os.path.join(project, 'Wrong%d' % number)
        os.makedirs(folder)
        write(os.path.join(folder, 'Wrong.lumiproj'), text)
        ide.rpc('ide.openFolder', {'path': folder})
        time.sleep(1.5)
        if ide.process.poll() is not None:
            return 'the IDE ended (%d) with %s' % (ide.process.poll(), text)
        if ide.question():
            return 'an error window for %s: %s' % (text, ide.question()[:200])
    ide.call('ide.openFolder', path=project)


PATHS = [new_dialog_with_a_name, project_file_being_written, project_file_with_wrong_values, own_style_sheet_after_two_looks, screen_of_a_query, build_events_switched, working_folder_that_is_no_path, package_file_that_is_damaged, rename_the_open_project_folder, first_program, status_of_what_is_in_front, api_client_expert, target_platform, talk_in_the_run_panel, program_of_another_project, talk_in_the_run_panel_linux, review_reverts_a_file, review_reverts_one_change, review_keeps_unsaved_text,
         review_added_and_deleted, review_brings_line_breaks_back,
         page_control_keeps_its_look, unit_of_a_new_component, close_a_changed_form, assistant_again, windows_by_key, rename_in_the_code, enter_after_a_closed_begin, clean_uses, property_words, sql_id_by_key, debugging, menu_designer, keys_with_nothing_to_do, leave_a_property_with_f12, save_typed_code, save_after_undo, save_form_from_its_code, save_code_from_its_form, save_all_files,
         save_leaves_other_files, save_in_second_window, typing_on_the_form, typing_after_a_tab_change,
         save_while_typing_a_property, delete_key_while_typing_a_property, save_from_the_project_tree, find_and_find_again,
         undo_and_redo_on_the_form, palette_back_to_selecting, palette_clicks,
         submenus_under_the_mouse, delete_component,
         compile_what_is_typed, closing_asks_about_what_is_not_saved]


def main():
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(os.path.join(work, 'appdata'))
    write_files('start')
    ide, failed = Ide(), 0
    try:
        for path in [p for p in PATHS if len(sys.argv) < 3 or p.__name__ in sys.argv[2:]]:
            start = time.time()
            try:
                ide.fresh(path.__name__)
                fault = path(ide)
            except Exception as error:
                fault = '%s: %s' % (type(error).__name__, error)
            # asked again: a window may be closing just now
            left = not fault and until(lambda: not ide.question(), 2) is False and ide.question()
            fault = fault or (left and 'a dialog is left: ' + left[:200])
            failed += bool(fault)
            print('%s %s (%.1f s)%s' % ('FAIL' if fault else 'ok  ', path.__name__, time.time() - start,
                                        ': ' + fault if fault else ''), flush=True)
            # nothing left to ask about when the next project is opened
            ide.rpc('file.saveAll', {})
    finally:
        ide.process.kill()
        if ide.eyes:
            ide.eyes.kill()
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
