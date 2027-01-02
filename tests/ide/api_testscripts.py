r"""The form tests in JavaScript in the IDE itself, over the command server: a script made for a form (test.addScript), run, and the
test script window (source\\Experts\\TestScripts) that shows it. lumiStudio (its bin) runs on a desktop nobody looks at; the keys
are messages to the window. The project is made in out\\scriptapi.

  python -I api_testscripts.py <bin folder> [picture.png]"""
import ctypes
import json
import os
import shutil
import sys
import time
import urllib.request
from ctypes import wintypes
from pathlib import Path

bindir = Path(sys.argv[1]).resolve()
root = bindir.parent
work = root / 'out' / 'scriptapi'
shutil.rmtree(work, ignore_errors=True)
app = work / 'Shop'
source = Path(__file__).resolve().parent.parent / 'testing' / 'scripts' / 'app'
app.mkdir(parents=True)
for name in ['OrderUnit.pas', 'OrderUnit.form']:
    shutil.copy(source / name, app / name)
(app / 'Shop.lumiproj').write_text('{ "main": "Shop.fpr", "paths": ["."] }\n', encoding='utf-8')
(app / 'Shop.fpr').write_text("""program Shop;
uses
  Vcl.Forms, OrderUnit;
begin
  Application.Initialize;
  Application.Run;
end.
""", encoding='utf-8')


class STARTUPINFO(ctypes.Structure):
    _fields_ = [('cb', wintypes.DWORD), ('lpReserved', wintypes.LPWSTR), ('lpDesktop', wintypes.LPWSTR),
                ('lpTitle', wintypes.LPWSTR), ('numbers', wintypes.DWORD * 8), ('wShowWindow', wintypes.WORD),
                ('cbReserved2', wintypes.WORD), ('handles', ctypes.c_void_p * 4)]


class PROCESS_INFORMATION(ctypes.Structure):
    _fields_ = [('hProcess', wintypes.HANDLE), ('hThread', wintypes.HANDLE), ('pid', wintypes.DWORD), ('tid', wintypes.DWORD)]


user = ctypes.WinDLL('user32', use_last_error=True)
kernel = ctypes.WinDLL('kernel32', use_last_error=True)
user.CreateDesktopW.restype = wintypes.HANDLE
user.CreateDesktopW.argtypes = [wintypes.LPCWSTR, wintypes.LPCWSTR, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p]
kernel.TerminateProcess.argtypes = [wintypes.HANDLE, wintypes.UINT]
# the IDE puts what it opens into the user's list
recent = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'lumiStudio' / 'recent.txt'
known = recent.read_bytes() if recent.exists() else None
desktop_name = 'lumi-scripts-%d' % os.getpid()
desktop = user.CreateDesktopW(desktop_name, None, None, 0, 0x10000000, None)
os.environ['PATH'] = str(bindir) + ';' + os.environ['PATH']
startup = STARTUPINFO(cb=ctypes.sizeof(STARTUPINFO), lpDesktop=desktop_name)
ide = PROCESS_INFORMATION()
if not kernel.CreateProcessW(None, ctypes.create_unicode_buffer('"%s"' % (bindir / 'lumiStudio.exe')), None, None, False, 0, None,
                             str(root), ctypes.byref(startup), ctypes.byref(ide)):
    raise ctypes.WinError(ctypes.get_last_error())


def instance():
    info = Path(os.environ['LOCALAPPDATA']) / 'Lumi' / 'ide' / ('%d.json' % ide.pid)
    return json.loads(info.read_text(encoding='utf-8')) if info.exists() else None


def rpc(method, params=None, timeout=150):
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params or {}}).encode('utf-8')
    request = urllib.request.Request('http://127.0.0.1:%d/rpc' % instance()['http'], body,
                                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + instance()['token']})
    return json.loads(urllib.request.urlopen(request, timeout=timeout).read().decode('utf-8'))


def result(command, args=None):
    answer = rpc('ide/call', {'command': command, 'args': args or {}})
    if 'error' in answer:
        raise RuntimeError('%s: %s' % (command, answer['error']['message']))
    return answer['result']


def refused(command, args=None):
    answer = rpc('ide/call', {'command': command, 'args': args or {}})
    return answer.get('error', {}).get('message', '')


checks = {}


def check(name, ok, shown=None):
    checks[name] = bool(ok)
    print('[%s] %s' % ('OK' if ok else 'FAIL', name), flush=True)
    if not ok:
        print('      ', json.dumps(shown, ensure_ascii=False)[:1800], flush=True)


def windows():
    """The visible windows of the IDE, by handle: their titles."""
    found = {}

    def one(handle, _):
        owner = wintypes.DWORD()
        user.GetWindowThreadProcessId(wintypes.HWND(handle), ctypes.byref(owner))
        if owner.value == ide.pid and user.IsWindowVisible(wintypes.HWND(handle)):
            text = ctypes.create_unicode_buffer(300)
            user.GetWindowTextW(wintypes.HWND(handle), text, 300)
            found[handle] = text.value
        return True

    user.EnumDesktopWindows(wintypes.HANDLE(desktop), ctypes.WINFUNCTYPE(wintypes.BOOL, ctypes.c_void_p, wintypes.LPARAM)(one), 0)
    return found


def results(answer):
    return {t['method']: t for t in answer['tests'] if t['script']}


def picture(window, name):
    """The window as it paints itself, for a person to look at."""
    from PIL import Image
    gdi = ctypes.WinDLL('gdi32')
    user.SetThreadDesktop(wintypes.HANDLE(desktop))
    box = wintypes.RECT()
    user.GetWindowRect(wintypes.HWND(window), ctypes.byref(box))
    width, height = box.right - box.left, box.bottom - box.top
    user.GetDC.restype = gdi.CreateCompatibleDC.restype = gdi.CreateCompatibleBitmap.restype = ctypes.c_void_p
    screen = ctypes.c_void_p(user.GetDC(None))
    memory = ctypes.c_void_p(gdi.CreateCompatibleDC(screen))
    bitmap = ctypes.c_void_p(gdi.CreateCompatibleBitmap(screen, width, height))
    gdi.SelectObject(memory, bitmap)
    user.PrintWindow(wintypes.HWND(window), memory, 2)
    header = (wintypes.DWORD * 10)(40, width, 0x100000000 - height, 1 | 32 << 16)
    pixels = ctypes.create_string_buffer(width * height * 4)
    gdi.GetDIBits(memory, bitmap, 0, height, pixels, header, 0)
    Image.frombuffer('RGB', (width, height), pixels, 'raw', 'BGRX', 0, 1).save(name)


def work_through():
    result('ide.openFolder', {'path': str(app)})
    there = result('test.scripts')
    check('test.scripts: the forms, no script yet', there['projects'] == [] and [f['class'] for f in there['forms']] == ['TOrderForm'], there)
    made = result('test.addScript', {'form': 'OrderForm'})
    script = Path(made['path'])
    check('test.addScript: the script and its test project', script == app / 'tests' / 'OrderForm.test.js' and script.exists(), made)
    there = result('test.scripts')
    check('... listed', [[Path(s).name for s in p['scripts']] for p in there['projects']] == [['OrderForm.test.js']], there)
    check('... not made twice', refused('test.addScript', {'form': 'OrderForm'}) != '')
    parts = result('test.formParts', {'form': 'TOrderForm'})
    check('test.formParts', {'name': 'btnAdd', 'class': 'TButton'} in parts['parts'], parts)
    check('... of no form', 'no form' in refused('test.formParts', {'form': 'TNone'}))

    script.write_text("""useForm('TOrderForm');

test('three, added up', () => {
  edtQty.Text = '3';
  btnAdd.click();
  Check.Equal('3,000', lblSum.Caption);
});

test('wrong', () => {
  Check.Equal('1', lblSum.Caption);
});
""", encoding='utf-8')
    ran = results(result('test.run', {'only': 'OrderForm'}))
    check('test.run: a script nobody has run yet', ran['three, added up']['status'] == 'pass' and ran['wrong']['status'] == 'fail' and
          ran['wrong']['line'] == 10 and Path(ran['wrong']['script']) == script, ran)
    started = time.time()
    script.write_text(script.read_text(encoding='utf-8').replace("'1'", "'0'"), encoding='utf-8')
    ran = results(result('test.run', {'only': 'OrderForm.wrong'}))
    check('... one test alone, after a change', ran['wrong']['status'] == 'pass', ran)
    print('       %.1f s' % (time.time() - started))
    ran = results(result('test.run', {'only': 'OrderForm.three, added up'}))
    check('... one with a comma in its name', ran['three, added up']['status'] == 'pass' and not ran['three, added up']['old'], ran)

    items = json.dumps(result('menu.items', {'menu': 'run'}), ensure_ascii=False)
    check('its command stands in the Run menu, after the tests', 0 < items.find('run.goToTest') < items.find('testScripts.show'), items)

    before = windows()
    result('testScripts.show')
    time.sleep(1.5)
    opened = [h for h, title in windows().items() if h not in before and title.startswith('Shop - ')]
    check('the window, named after the project', len(opened) == 1, windows())
    script.write_text(script.read_text(encoding='utf-8').replace("'0'", "'2'"), encoding='utf-8')
    # F5 reads it again, F9 runs it
    for key in (0x74, 0x78):
        user.PostMessageW(wintypes.HWND(opened[0]), 0x100, key, 0)
        time.sleep(1)
    for _ in range(60):
        ran = results(result('test.list'))
        if ran['wrong']['status'] == 'fail':
            break
        time.sleep(0.5)
    check('F9 in the window runs the script', ran['wrong']['status'] == 'fail', ran)
    time.sleep(1)
    if len(sys.argv) > 2:
        picture(opened[0], sys.argv[2])


try:
    for _ in range(120):
        time.sleep(0.5)
        if instance() and instance().get('http'):
            break
    time.sleep(3)
    work_through()
finally:
    kernel.TerminateProcess(ide.hProcess, 1)
    user.CloseDesktop(desktop)
    if known is not None:
        recent.write_bytes(known)
print('%d of %d' % (sum(checks.values()), len(checks)))
sys.exit(0 if checks and all(checks.values()) else 1)
