"""Every component of the palette, as a program uses it: put on a form, saved, the form read again, and the program
built and run.

  python tests/ide/palette_all.py <bin folder> [class ...]

The IDE opens a window and so do the programs: run it on a desktop of its own. One form for each twelve components; a
form that fails is tried again with each of its components alone, so what is named is what fails."""
import os, re, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from user_paths import Ide, bindir, disk, until, user32, write_files, work
import user_paths, ctypes, shutil
from ctypes import wintypes as w

root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# what starts something outside the program by being there: only put on the form, not run
NOT_RUN = {'TFormScript', 'TPhoneLink', 'TPhoneScanner', 'TGlobalHotKeys', 'TTrayIcon', 'TOleControl', 'TBarcodeScanner'}
fast = '--design' in sys.argv


def classes():
    text = disk(os.path.join(root, 'source', 'ide', 'IdePaletteOrder.inc'))
    return re.findall(r"'(T\w+)'", text)


def windows_of(pid):
    found = []

    @ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)
    def each(handle, _):
        owner, text = w.DWORD(), ctypes.create_unicode_buffer(300)
        user32.GetWindowThreadProcessId(handle, ctypes.byref(owner))
        user32.GetWindowTextW(handle, text, 300)
        if owner.value == pid and user32.IsWindowVisible(handle) and text.value:
            found.append(text.value)
        return True
    user32.EnumWindows(each, 0)
    return found


def run_program():
    built = subprocess.run([os.path.join(bindir, 'lumi.exe'), 'build', os.path.join(user_paths.project, 'Project1.lumiproj')],
                           capture_output=True, text=True, encoding='utf-8', errors='replace')
    if built.returncode:
        lines = [line for line in (built.stdout + built.stderr).splitlines() if 'error' in line.lower() or 'Fatal' in line]
        return 'not built: ' + ' / '.join(lines[:4])
    program = next(os.path.join(folder, 'Project1.exe') for folder, _, names in os.walk(user_paths.project) if 'Project1.exe' in names)
    env = dict(os.environ, PATH=bindir + ';' + os.environ['PATH'])
    process = subprocess.Popen([program], cwd=os.path.dirname(program), env=env)
    try:
        until(lambda: windows_of(process.pid) or process.poll() is not None, 15)
        time.sleep(0.7)
        shown = windows_of(process.pid)
        if process.poll() is not None:
            return 'the program ended: %s' % process.returncode
        return None if shown == ['Form1'] else 'the program shows %s' % shown
    finally:
        process.kill()


def attempt(ide, name, group, run):
    ide.fresh(name)
    ide.show('form')
    names = {}
    for index, item in enumerate(group):
        names[ide.call('form.add', path=user_paths.FORM, **{'class': item}, x=10 + index % 4 * 190, y=10 + index // 4 * 130)] = item
    ide.call('file.saveAll')
    until(lambda: all('%s: %s' % pair in disk(user_paths.FORM) for pair in names.items()))
    saved = disk(user_paths.FORM)
    missing = [c for n, c in names.items() if '%s: %s' % (n, c) not in saved]
    if missing:
        return 'not saved: %s' % missing
    # its own parts are not the form's: nothing but what was put there
    extra = [c for c in re.findall(r'^\s+\w+: (T\w+) \{', saved, re.M) if c not in group and c != 'TPanel']
    if extra:
        return 'parts of its own saved: %s' % extra
    if ide.question():
        return 'a dialog: ' + ide.question()[:200]
    # read again, and written the same
    ide.call('ide.openFolder', path=user_paths.project)
    ide.call('form.open', path=user_paths.FORM)
    ide.call('form.setBounds', path=user_paths.FORM, name='Panel1', left=600, top=400, width=30, height=20)
    ide.call('file.saveAll')
    until(lambda: '600, 400' in disk(user_paths.FORM))
    again = disk(user_paths.FORM)
    # (a bar container is as high as its bars)
    without = lambda text: re.sub(r'(TBarContainer \{\s*Bounds = \(\d+, \d+, \d+), \d+', r'\1',
                                  re.sub(r'(Panel1: TPanel \{)[^}]*\}', '', text))
    if without(again) != without(saved):
        old, new = without(saved).splitlines(), without(again).splitlines()
        return 'written otherwise the second time: %s' % ([l for l in new if l not in old] + ['-' + l for l in old if l not in new])[:4]
    return run_program() if run else None


def main():
    chosen = [a for a in sys.argv[2:] if not a.startswith('--')] or classes()
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(os.path.join(work, 'appdata'))
    write_files('start')
    ide, failed, count = Ide(), [], 0

    def check(group):
        nonlocal ide, count
        count += 1
        try:
            return attempt(ide, 'p%d' % count, group, not fast and not NOT_RUN & set(group))
        except Exception as error:
            fault = '%s: %s' % (type(error).__name__, error)
            if ide.process.poll() is not None:
                fault = 'the IDE ended: ' + fault
            ide.process.kill()
            write_files('start%d' % count)
            ide = Ide()
            return fault
    try:
        order = [c for c in chosen if c not in NOT_RUN]
        groups = [order[i:i + 12] for i in range(0, len(order), 12)] + [[c] for c in chosen if c in NOT_RUN]
        for group in groups:
            fault = check(group)
            if fault and len(group) > 1:
                print('     %s: %s' % (group, fault), flush=True)
                faults = {c: check([c]) for c in group}
                if not any(faults.values()):
                    faults = {'+'.join(group): fault}
            else:
                faults = {group[0]: fault}
            for item, what in faults.items():
                if what:
                    failed.append(item)
                    print('FAIL %s: %s' % (item, what), flush=True)
        print('%d components, %d failed' % (len(chosen), len(failed)))
    finally:
        ide.process.kill()
        if ide.eyes:
            ide.eyes.kill()
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
