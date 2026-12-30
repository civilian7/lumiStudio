"""lumi's own Setup (source\\setup) and its packer (lumi setup): installs, updates, refuses, takes back and removes a small
program of its own, per user, in out\\tests\\installer\\setup.

python -I tests\\installer\\setup.py [-k part of a test's name]       (from lumi\\; bin\\lumisetup.exe: build-tools.ps1)

LUMI_SETUP_PACK: another program for "lumi setup". Every window is on a desktop of its own; nothing asks for elevation.
"""
import ctypes, hashlib, json, os, random, shutil, struct, subprocess, sys, time, winreg
from ctypes import wintypes
from pathlib import Path

root = Path(__file__).resolve().parents[2]
work = root / 'out' / 'tests' / 'installer' / 'setup'
packer = os.environ.get('LUMI_SETUP_PACK') or str(root / 'bin' / 'lumi.exe')
APPID = '{5B0E6C1D-3A57-4B86-9D51-1C2E7F60A7E5}'
UNINSTALL = r'Software\Microsoft\Windows\CurrentVersion\Uninstall' '\\' + APPID + '_is1'
GROUP = 'lumi setup test'
app = work / 'app'
failures, only = [], sys.argv[sys.argv.index('-k') + 1] if '-k' in sys.argv else ''
current = ''


def check(name, ok, detail=''):
    print(('  ok   ' if ok else '  FAIL ') + name + ('' if ok else ': ' + str(detail)[-1500:]), flush=True)
    if not ok:
        failures.append(current + ': ' + name)


# ---- a desktop nobody sees ----

user32, kernel32 = ctypes.WinDLL('user32', use_last_error=True), ctypes.WinDLL('kernel32', use_last_error=True)
user32.CreateDesktopW.restype = wintypes.HANDLE
DESK = 'lumiSetupTest%d' % os.getpid()
desk = user32.CreateDesktopW(DESK, None, None, 0, 0x10000000, None)
assert desk, ctypes.get_last_error()


def start(exe, *args):
    info = subprocess.STARTUPINFO()
    # subprocess has no field for the desktop: CreateProcess by hand
    class SI(ctypes.Structure):
        _fields_ = [('cb', wintypes.DWORD), ('r', wintypes.LPWSTR), ('desk', wintypes.LPWSTR), ('title', wintypes.LPWSTR),
                    ('x', wintypes.DWORD * 7), ('flags', wintypes.DWORD), ('show', wintypes.WORD), ('r2', wintypes.WORD),
                    ('r3', ctypes.c_void_p), ('h', wintypes.HANDLE * 3)]

    class PI(ctypes.Structure):
        _fields_ = [('p', wintypes.HANDLE), ('t', wintypes.HANDLE), ('pid', wintypes.DWORD), ('tid', wintypes.DWORD)]
    si, pi = SI(), PI()
    si.cb, si.desk = ctypes.sizeof(SI), DESK
    line = ctypes.create_unicode_buffer(subprocess.list2cmdline([str(exe), *map(str, args)]))
    if not kernel32.CreateProcessW(str(exe), line, None, None, False, 0x08000000, None, str(work), ctypes.byref(si),
                                   ctypes.byref(pi)):
        raise ctypes.WinError(ctypes.get_last_error())
    kernel32.CloseHandle(pi.t)
    return pi.p, pi.pid


kernel32.CreateProcessW.argtypes = [wintypes.LPCWSTR, wintypes.LPWSTR, ctypes.c_void_p, ctypes.c_void_p, wintypes.BOOL,
                                    wintypes.DWORD, ctypes.c_void_p, wintypes.LPCWSTR, ctypes.c_void_p, ctypes.c_void_p]
kernel32.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
kernel32.GetExitCodeProcess.argtypes = [wintypes.HANDLE, ctypes.c_void_p]
kernel32.TerminateProcess.argtypes = [wintypes.HANDLE, wintypes.UINT]
kernel32.CloseHandle.argtypes = [wintypes.HANDLE]


def finish(process, seconds=180):
    if kernel32.WaitForSingleObject(process, int(seconds * 1000)):
        kernel32.TerminateProcess(process, 99)
        kernel32.CloseHandle(process)
        return 'timeout'
    code = wintypes.DWORD()
    kernel32.GetExitCodeProcess(process, ctypes.byref(code))
    kernel32.CloseHandle(process)
    return code.value


SILENT = ('/VERYSILENT', '/SUPPRESSMSGBOXES')


def run(exe, *args, log='setup.log', silent=SILENT):
    log = work / log
    log.unlink(missing_ok=True)
    folder = ['/DIR=' + str(app)] if Path(exe).name != 'unins000.exe' else []
    return finish(start(exe, *silent, *folder, '/LOG=' + str(log), *args)[0])


def log_text(log='setup.log'):
    try:
        return (work / log).read_text('utf-8-sig', 'replace')
    except OSError:
        return ''


# ---- what is installed ----

def body(name, version, size):
    r = random.Random(name + str(version))
    return bytes(r.choices(b'abcdefgh ', k=size)) + name.encode()


def source(version):
    folder = work / ('files%d' % version)
    if folder.exists():
        return folder
    files = {'readme.txt': 200, 'bin/data.bin': 3_000_000, 'bin/sub/deep/leaf.txt': 10, 'empty.txt': 0,
             '한글 이름.txt': 50}
    if version == 1:
        files['old.txt'] = 77
    else:
        files['new/added.txt'] = 88
    for name, size in files.items():
        path = folder / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(body(name, version, size) if size else b'')
    # unchanged between the versions, and twice the same contents
    for name in ('same1.txt', 'same2.txt'):
        (folder / name).write_bytes(b'same' * 1000)
        os.utime(folder / name, (1.6e9, 1.6e9))
    for name in ('tool.exe', 'tool2.exe'):
        shutil.copy2(root / 'bin' / 'lumires.exe', folder / 'bin' / name)
    return folder


def spec(version, name=None, **more):
    text = {
        'appId': APPID, 'appName': GROUP, 'version': '%d.0.0' % version, 'publisher': 'lumi', 'exe': 'bin\\tool.exe',
        'startMenu': True, 'desktopIcon': True, 'setup': os.environ.get('LUMI_SETUP_STUB', ''), 'wizard': '',
        'output': 'setup%s.exe' % (name or version), 'files': str(source(version)),
    }
    text.update(more)
    path = work / ('spec%s.json' % (name or version))
    path.write_text(json.dumps(text, ensure_ascii=False), encoding='utf-8')
    return path


def pack(version, name=None, *options, **more):
    path = spec(version, name, **more)
    done = subprocess.run([packer, 'setup', str(path), *options], capture_output=True, text=True, encoding='utf-8',
                          errors='replace')
    if done.returncode:
        raise SystemExit('packing failed: ' + done.stdout + done.stderr)
    return work / ('setup%s.exe' % (name or version))


def differences(version):
    """the program's folder against the files of that version; [] the same"""
    found = []
    folder = source(version)
    want = {str(p.relative_to(folder)): p for p in folder.rglob('*') if p.is_file()}
    have = {str(p.relative_to(app)) for p in app.rglob('*') if p.is_file()} if app.exists() else set()
    for name, path in want.items():
        if name not in have:
            found.append('missing ' + name)
        elif (app / name).read_bytes() != path.read_bytes():
            found.append('other contents ' + name)
        elif abs((app / name).stat().st_mtime - path.stat().st_mtime) > 0.01:
            found.append('other time ' + name)
    extra = have - set(want) - {'unins000.exe', 'unins000.dat', 'mine.txt'}
    return found + ['extra ' + name for name in sorted(extra)]


def value(key, name, hive=winreg.HKEY_CURRENT_USER):
    try:
        with winreg.OpenKey(hive, key) as k:
            return winreg.QueryValueEx(k, name)[0]
    except OSError:
        return None


def there(key):
    try:
        winreg.OpenKey(winreg.HKEY_CURRENT_USER, key).Close()
        return True
    except OSError:
        return False


start_menu = Path(os.environ['APPDATA']) / 'Microsoft/Windows/Start Menu/Programs' / GROUP
desktop = Path(value(r'Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders', 'Desktop'))


def leftovers():
    # a folder another program (an indexer, a scanner) looks at goes a moment later
    for _ in range(20):
        if not (found := left_now()):
            break
        time.sleep(0.1)
    return found


def left_now():
    found = [k for k in (UNINSTALL,) if there(k)]
    if app.exists():
        found += [str(p) for p in app.rglob('*')] or [str(app)]
    found += [str(p) for p in (start_menu, desktop / (GROUP + '.lnk')) if p.exists()]
    return found


def remove():
    if (app / 'unins000.exe').exists():
        return run(app / 'unins000.exe', log='uninstall.log')
    return None


def clean():
    remove()
    for _ in range(20):
        shutil.rmtree(app, ignore_errors=True)
        if not app.exists():
            break
        time.sleep(0.2)
    # what a test that went wrong left, all of it this test's own
    shutil.rmtree(start_menu, ignore_errors=True)
    (desktop / (GROUP + '.lnk')).unlink(missing_ok=True)
    for key in (UNINSTALL,):
        subprocess.run(['reg', 'delete', 'HKCU\\' + key, '/f'], capture_output=True)
    left = leftovers()
    if left:
        print('  left before the test: ', left)


# ---- the tests ----

def test_install_and_remove():
    setup = pack(1)
    temporary = Path(os.environ['TEMP'])
    before = set(temporary.glob('is-*'))
    check('installs', (code := run(setup)) == 0, (code, log_text()))
    check('files', not differences(1), differences(1))
    check('version resource', ctypes.WinDLL('version').GetFileVersionInfoSizeW(str(setup), None) > 0)
    check('uninstall key', value(UNINSTALL, 'DisplayVersion') == '1.0.0' and
          value(UNINSTALL, 'Inno Setup: App Path') == str(app), value(UNINSTALL, 'DisplayVersion'))
    check('shortcut', (start_menu / (GROUP + '.lnk')).exists() and not (desktop / (GROUP + '.lnk')).exists())
    ran = subprocess.run([str(app / 'bin/tool.exe')], capture_output=True)
    check('a program in it runs', ran.returncode in (0, 1, 2), ran)
    check('removes', (code := remove()) == 0, (code, log_text('uninstall.log')))
    check('nothing left', not leftovers(), leftovers())
    # the second phase's program stays with a mark, and the next Setup deletes it
    time.sleep(1)
    left = set(temporary.glob('is-*')) - before
    check('its copy in the temporary folder is marked', len(left) == 1 and
          sorted(p.name for p in list(left)[0].iterdir()) == ['_unins-done.tmp', '_unins.tmp'], left)
    run(setup)
    check('and gone at the next', not set(temporary.glob('is-*')) - before, set(temporary.glob('is-*')) - before)
    remove()


def test_update():
    one, two = pack(1), pack(2)
    run(one)
    (app / 'mine.txt').write_text('mine')
    check('updates', (code := run(two)) == 0, (code, log_text()))
    check('files of 2, old.txt gone', not differences(2), differences(2))
    check('one uninstaller', [p.name for p in app.glob('unins*.exe')] == ['unins000.exe'])
    check('version', value(UNINSTALL, 'DisplayVersion') == '2.0.0')
    check('again (repair)', (code := run(two)) == 0 and not differences(2), (code, differences(2)))
    (app / 'readme.txt').write_text('broken')
    check('repairs a changed file', run(two) == 0 and not differences(2), differences(2))
    check('older over newer', (code := run(one)) == 0, (code, log_text()))
    run(two)
    check('removes', (code := remove()) == 0, code)
    left = leftovers()
    check('only the user\'s file is left', left == [str(app / 'mine.txt')], left)


def test_file_in_use():
    one, two = pack(1), pack(2)
    run(one)
    handle = kernel32.CreateFileW(str(app / 'bin/data.bin'), 0x80000000, 1, None, 3, 0, None)
    before = value(UNINSTALL, 'DisplayVersion')
    code = run(two, '/NOCLOSEAPPLICATIONS')
    check('refused', code == 7, (code, log_text()))
    check('names the program', 'python' in log_text().lower(), log_text()[-500:])
    check('1 is whole', not differences(1) and value(UNINSTALL, 'DisplayVersion') == before, differences(1))
    code = remove()
    check('uninstaller refuses too', code == 1, (code, log_text('uninstall.log')))
    check('1 is still whole', not differences(1), differences(1))
    kernel32.CloseHandle(handle)
    check('then it updates', run(two) == 0 and not differences(2), differences(2))


kernel32.CreateFileW.restype = wintypes.HANDLE
kernel32.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p, wintypes.DWORD,
                                 wintypes.DWORD, wintypes.HANDLE]


def bad_setup():
    """one that fails after the files are in place: a folder has the name of its shortcut"""
    return pack(2, 'bad')


def test_failure_is_taken_back():
    one, bad = pack(1), bad_setup()
    run(one)
    link = start_menu / (GROUP + '.lnk')
    link.unlink()
    link.mkdir()
    (link / 'x').write_text('x')
    check('fails', (code := run(bad)) == 4, (code, log_text()))
    check('1 is whole', not differences(1), differences(1))
    check('uninstall key as before', value(UNINSTALL, 'DisplayVersion') == '1.0.0')
    remove()
    check('fails on a clean PC', (code := run(bad)) == 4, (code, log_text()))
    shutil.rmtree(link)
    start_menu.rmdir()
    check('nothing left', not leftovers(), leftovers())


def test_killed():
    one, two = pack(1), pack(2)
    clean()
    run(one)
    begun = time.time()
    run(two)
    whole = time.time() - begun
    states = set()
    held = 0
    data = two.read_bytes()
    damaged = work / 'damaged2.exe'
    damaged.write_bytes(data[:-5000] + bytes([data[-5000] ^ 1]) + data[-4999:])
    for i in range(24):
        run(one)
        process, _ = start(two, *SILENT, '/DIR=' + str(app))
        time.sleep(whole * i / 20)
        kernel32.TerminateProcess(process, 98)
        code = finish(process)
        names = [p.name for p in app.glob('is-*')]
        states.add((code, bool(names)))
        # one that is refused: the next Setup first takes back what the killed one did
        handle = kernel32.CreateFileW(str(app / 'readme.txt'), 0x80000000, 1, None, 3, 0, None)
        run(two, '/NOCLOSEAPPLICATIONS')
        kernel32.CloseHandle(handle)
        if list(app.glob('is-*')):
            # the held file could not be put back: its old contents wait, and a Setup that then fails puts them back
            held += 1
            run(damaged)
        problems = differences(1) and differences(2)
        if problems:
            check('killed after %.2f s' % (whole * i / 20), False, (code, problems, log_text()[-1500:]))
    check('killed at 24 moments, always a whole version', True)
    print('   ', sorted(states), 'a file held back %d times' % held)
    check('then it updates', run(two) == 0 and not differences(2), differences(2))


def test_damaged():
    setup = pack(1)
    data = setup.read_bytes()
    bad = work / 'damaged.exe'
    for name, changed in (('cut', data[:-100]), ('cut in the middle', data[:len(data) * 2 // 3]),
                          ('a byte of the files', data[:-5000] + bytes([data[-5000] ^ 1]) + data[-4999:]),
                          ('a byte of the manifest', None)):
        if changed is None:
            at = data.index(b'LumiSetupPack\x1a\r\n') + 200
            changed = data[:at] + bytes([data[at] ^ 1]) + data[at + 1:]
        bad.write_bytes(changed)
        code = run(bad)
        check(name + ': refused', code in (1, 4), (code, log_text()))
        check(name + ': nothing left', not leftovers(), leftovers())


def test_signed():
    """a signature's bytes behind the payload and its two places in the head, as signtool writes them"""
    setup = pack(1)
    data = bytearray(setup.read_bytes())
    pe = struct.unpack_from('<I', data, 0x3c)[0]
    while len(data) % 8:
        data.append(0)
    struct.pack_into('<II', data, pe + 24 + 112 + 32, len(data), 1024)
    struct.pack_into('<I', data, pe + 24 + 64, 0x12345678)
    data += struct.pack('<IHH', 1024, 0x200, 2) + bytes(1016)
    signed = work / 'signed.exe'
    signed.write_bytes(data)
    check('installs', (code := run(signed)) == 0 and not differences(1), (code, log_text()))
    check('removes', (code := remove()) == 0 and not leftovers(), (code, leftovers()))


def test_signed_parts():
    """setup.exe and uninstall.exe signed between the two steps"""
    path = spec(1, 'parts')
    parts = work / 'parts'
    subprocess.run([packer, 'setup', str(path), '--parts', str(parts), '--make-parts'], check=True, capture_output=True)
    for name in ('setup.exe', 'uninstall.exe'):
        data = bytearray((parts / name).read_bytes())
        pe = struct.unpack_from('<I', data, 0x3c)[0]
        while len(data) % 8:
            data.append(0)
        struct.pack_into('<II', data, pe + 24 + 112 + 32, len(data), 512)
        struct.pack_into('<I', data, pe + 24 + 64, 0x1000 + len(name))
        (parts / name).write_bytes(data + struct.pack('<IHH', 512, 0x200, 2) + bytes(504))
    done = subprocess.run([packer, 'setup', str(path), '--parts', str(parts), '--pack'], capture_output=True, text=True)
    check('packs', done.returncode == 0, done.stdout)
    check('installs', (code := run(work / 'setupparts.exe')) == 0, (code, log_text()))
    check('the uninstaller is the signed one', (app / 'unins000.exe').read_bytes() == (parts / 'uninstall.exe').read_bytes())
    check('removes', (code := remove()) == 0 and not leftovers(), (code, leftovers()))


def test_large_file():
    """longer than a chunk, and more than two of them"""
    folder = work / 'large'
    folder.mkdir(exist_ok=True)
    big = folder / 'big.dat'
    shutil.copy(root / 'bin' / 'lumires.exe', folder)
    if not big.exists():
        big.write_bytes(b''.join(hashlib.sha256(b'%d' % i).digest() * 32 for i in range(170_000)))
    setup = pack(1, 'large', files=str(folder), exe='lumires.exe')
    check('installs', (code := run(setup)) == 0, (code, log_text()))
    check('the same', (app / 'big.dat').read_bytes() == big.read_bytes() and
          (app / 'lumires.exe').read_bytes() == (root / 'bin' / 'lumires.exe').read_bytes())
    remove()


def test_tasks():
    setup = pack(1)
    link = desktop / (GROUP + '.lnk')

    def tasks():
        return value(UNINSTALL, 'Inno Setup: Selected Tasks'), value(UNINSTALL, 'Inno Setup: Deselected Tasks')
    check('named', run(setup, '/TASKS=desktopicon') == 0 and link.exists() and tasks() == ('desktopicon', None), tasks())
    check('remembered', run(setup) == 0 and link.exists() and tasks() == ('desktopicon', None), tasks())
    check('taken away', run(setup, '/MERGETASKS=!desktopicon') == 0 and tasks() == (None, 'desktopicon'), tasks())
    check('remembered too', run(setup) == 0 and tasks() == (None, 'desktopicon'), tasks())
    check('merged', run(setup, '/MERGETASKS=desktopicon') == 0 and tasks() == ('desktopicon', None), tasks())
    remove()
    check('nothing left', not leftovers(), leftovers())


def test_imports():
    """a DLL beside the installer (the Downloads folder) must not be loaded: static imports are KnownDLLs only"""
    data = (root / 'bin' / 'lumisetup.exe').read_bytes()
    known = set()
    with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r'SYSTEM\CurrentControlSet\Control\Session Manager\KnownDLLs') as k:
        i = 0
        while True:
            try:
                known.add(str(winreg.EnumValue(k, i)[1]).lower())
            except OSError:
                break
            i += 1
    pe = struct.unpack_from('<I', data, 0x3c)[0]
    sections = struct.unpack_from('<H', data, pe + 6)[0]
    table = pe + 24 + struct.unpack_from('<H', data, pe + 20)[0]

    def offset(rva):
        for s in range(sections):
            size, at, raw_size, raw = struct.unpack_from('<IIII', data, table + 40 * s + 8)
            if at <= rva < at + max(size, raw_size):
                return raw + rva - at
    at = offset(struct.unpack_from('<I', data, pe + 24 + 112 + 8)[0])
    names = []
    while name := struct.unpack_from('<I', data, at + 12)[0]:
        begin = offset(name)
        names.append(data[begin:data.index(b'\0', begin)].decode().lower())
        at += 20
    # ntdll and kernelbase come with every process
    unknown = sorted(set(names) - known - {'ntdll.dll', 'kernelbase.dll'})
    check('only KnownDLLs', not unknown, unknown)
    folder = work / 'downloads'
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir()
    shutil.copy(pack(1), folder / 'setup.exe')
    # files that are no DLLs: a program that tries one of them stops
    for name in ('version.dll', 'uxtheme.dll', 'comctl32.dll', 'rstrtmgr.dll', 'bcrypt.dll', 'cryptbase.dll', 'dwmapi.dll',
                 'propsys.dll', 'userenv.dll', 'profapi.dll', 'apphelp.dll', 'wintrust.dll', 'winmm.dll'):
        (folder / name).write_bytes(b'not a dll')
    check('installs beside planted DLLs', (code := run(folder / 'setup.exe')) == 0, (code, log_text()))
    remove()


if work.exists():
    remove()
work.mkdir(parents=True, exist_ok=True)
for name in list(globals()):
    if name.startswith('test_') and only in name:
        current = name[5:]
        print(current, flush=True)
        clean()
        try:
            globals()[name]()
        except Exception as error:
            check('runs', False, repr(error))
clean()
print('ok' if not failures else '%d failed:\n  ' % len(failures) + '\n  '.join(failures))
user32.CloseDesktop(wintypes.HANDLE(desk))
sys.exit(1 if failures else 0)
