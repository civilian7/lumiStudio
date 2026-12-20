"""One of each registered visual control on a form (tests\\uia\\UiaAudit, made by tools\\uia\\audit_uia.py --gen), its UI
  Automation tree read from outside (tools\\uia\\uia.ps1): every control is there, with a control type of its own
  (not Custom), and the ones that show a caption or value say it.
  python uia_audit.py <platform folder>"""
import ctypes, json, os, subprocess, sys, time
from ctypes import wintypes
root = sys.argv[1]
bindir = os.path.join(root, 'bin')
exe = os.path.join(root, 'tests', 'uia', 'out', 'UiaAudit.exe')
log = os.path.splitext(exe)[0] + '.log'
out = os.path.join(root, 'out', 'uia_audit.json')
user32 = ctypes.windll.user32
if os.path.exists(log):
    os.remove(log)
env = dict(os.environ)
env['PATH'] = bindir + ';' + env['PATH']
proc = subprocess.Popen([exe], cwd=os.path.dirname(exe), env=env)


def find():
    found = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def cb(h, l):
        p = wintypes.DWORD()
        user32.GetWindowThreadProcessId(h, ctypes.byref(p))
        t = ctypes.create_unicode_buffer(64)
        user32.GetWindowTextW(h, t, 64)
        if p.value == proc.pid and t.value == 'UiaAudit' and user32.IsWindowVisible(h):
            found.append(h)
        return True
    user32.EnumWindows(cb, 0)
    return found[0] if found else None


code = 1
try:
    hwnd = None
    for _ in range(60):
        time.sleep(0.5)
        hwnd = find()
        if hwnd:
            break
    time.sleep(3)
    subprocess.run(['powershell', '-NoProfile', '-File', os.path.join(root, 'tools', 'uia', 'uia.ps1'),
                    '-Hwnd', str(hwnd), '-Out', out, '-Do', 'tree'], check=True, timeout=300)
    elements = json.load(open(out, encoding='utf-8-sig'))['steps'][0]['elements']
    by_id = {e.get('id'): e for e in elements if e.get('id')}
    failed_to_make = open(log, encoding='utf-8-sig').read().splitlines() if os.path.exists(log) else []
    names = [line.split(':')[0] for line in failed_to_make]
    print(f'{len(elements)} elements; {len(failed_to_make)} controls the program could not make: {names}')
    wanted = [l.split('Add(')[1].strip().rstrip(';').rstrip(')') for l in open(os.path.join(root, 'tests', 'uia', 'UiaAudit.pas'),
              encoding='utf-8') if l.startswith('  Add(')]
    problems = []
    for cls in wanted:
        if cls in names:
            continue
        element = by_id.get(cls[1:])
        if element is None:
            problems.append(f'{cls}: not in the UIA tree')
        elif element['type'] == 'Custom':
            problems.append(f'{cls}: control type Custom')
    # the caption or text set in the program comes back as the name or the value
    setfile = os.path.splitext(exe)[0] + '.set'
    for line in open(setfile, encoding='utf-8-sig').read().splitlines():
        cls = line.split('=')[0]
        element = by_id.get(cls[1:])
        if element and 'Sample' not in (element.get('name'), element.get('value')):
            problems.append(f"{cls}: the {line.split('=')[1]} Sample is not its name or value ({element.get('name')!r}, {element.get('value')!r})")
    # a value written through the Value pattern is read back
    uia = os.path.join(root, 'tools', 'uia', 'uia.ps1')
    def step(what):
        subprocess.run(['powershell', '-NoProfile', '-File', uia, '-Hwnd', str(hwnd), '-Out', out, '-Do', what],
                       check=True, timeout=120)
        return json.load(open(out, encoding='utf-8-sig'))['steps'][0]
    for cls in ('TEdit', 'TMemo'):
        if cls in names:
            continue
        if not step(f'set:{cls[1:]}=written').get('ok'):
            problems.append(f'{cls}: the Value pattern refused a value')
        else:
            got = step(f'get:{cls[1:]}').get('element', {}).get('value')
            if (got or '').strip() != 'written':
                problems.append(f'{cls}: set through the Value pattern, read back {got!r}')
    # the patterns at work (tests\\uia\\patterns.ps1)
    shown = subprocess.run(['powershell', '-NoProfile', '-File', os.path.join(root, 'tests', 'uia', 'patterns.ps1'),
                            '-Hwnd', str(hwnd)], capture_output=True, text=True, timeout=300).stdout.splitlines()
    for line in shown:
        print(line)
        if line.startswith('FAIL'):
            problems.append(line[5:])
    for line in problems:
        print('FAIL ' + line)
    print(f'{len(wanted) - len(names) - len(problems)} of {len(wanted) - len(names)} controls describe themselves')
    code = 1 if problems else 0
finally:
    proc.kill()
sys.exit(code)
