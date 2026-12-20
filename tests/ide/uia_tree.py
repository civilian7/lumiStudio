"""Start a lumiStudio (its bin), read its UI Automation tree from outside (tools\\uia\\uia.ps1) and check that the
  controls describe themselves: few elements stay Custom, the menu bar, tool bar, status bar, trees, edits and tabs
  have their control types and the trees and tabs their items (names). Exit code 0 when they do.
  python uia_tree.py <bin folder> [out.json]"""
import ctypes, json, os, subprocess, sys, time
from collections import Counter
from ctypes import wintypes
user32 = ctypes.windll.user32
bindir = sys.argv[1]
out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(bindir), 'out', 'uia_tree.json')
env = dict(os.environ)
env['PATH'] = bindir + ';' + env['PATH']
proc = subprocess.Popen([os.path.join(bindir, 'lumiStudio.exe')], cwd=os.path.dirname(bindir), env=env)


def find():
    found = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def cb(h, l):
        p = wintypes.DWORD()
        user32.GetWindowThreadProcessId(h, ctypes.byref(p))
        t = ctypes.create_unicode_buffer(64)
        user32.GetWindowTextW(h, t, 64)
        if p.value == proc.pid and t.value == 'lumiStudio' and user32.IsWindowVisible(h):
            found.append(h)
        return True
    user32.EnumWindows(cb, 0)
    return found[0] if found else None


code = 1
try:
    hwnd = None
    for _ in range(80):
        time.sleep(0.5)
        hwnd = find()
        if hwnd:
            break
    time.sleep(6)
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    subprocess.run(['powershell', '-NoProfile', '-File', os.path.join(root, 'tools', 'uia', 'uia.ps1'),
                    '-Hwnd', str(hwnd), '-Out', out, '-Do', 'tree'], check=True, timeout=120)
    elements = json.load(open(out, encoding='utf-8-sig'))['steps'][0]['elements']
    kinds = Counter(e.get('type') for e in elements)
    classes = {}
    for e in elements:
        classes.setdefault(e.get('class'), set()).add(e.get('type'))
    failures = []

    def check(ok, what):
        print(('ok ' if ok else 'FAIL ') + what)
        if not ok:
            failures.append(what)
    check(len(elements) >= 30, f'the tree has {len(elements)} elements')
    check(kinds['Custom'] * 4 <= len(elements), f'a quarter or less of the elements are Custom ({kinds["Custom"]} of {len(elements)})')
    for cls, want in [('TMenuBar', 'MenuBar'), ('TToolBar', 'ToolBar'), ('TStatusBar', 'StatusBar'), ('TTreeView', 'Tree'),
                      ('TEdit', 'Edit'), ('TComboBox', 'ComboBox'), ('TPageControl', 'Tab')]:
        check(want in classes.get(cls, set()), f'{cls} is a {want} ({sorted(classes.get(cls, []))})')
    unnamed = [e for e in elements if not e.get('id')]
    check(not unnamed, f'every element has an id ({len(unnamed)} without: {[e.get("type") for e in unnamed][:5]})')
    for inner in ('TreeItem', 'TabItem'):
        named = [e for e in elements if e.get('type') == inner and e.get('name')]
        check(len(named) > 0, f'{inner}: {len(named)} inner elements with a name')
    code = 1 if failures else 0
finally:
    proc.kill()
sys.exit(code)
