"""Where the settings are (TSettingsLocations), through tests/app/AppTest.exe (run by run_tests.py).

Every case has its own copy of the program in a folder of its own and its own application name, and every "next
start" is a new process. The user's folders (AppData) are the real ones, under "Lumi Tests\\loc-..." names made up
here and removed at the end.
"""
import json
import os
import shutil
import subprocess
import time
import uuid
from pathlib import Path

FLAGS = getattr(subprocess, 'CREATE_NO_WINDOW', 0)
APPDATA = Path(os.environ['APPDATA']) / 'Lumi Tests'
LOCAL = Path(os.environ['LOCALAPPDATA']) / 'Lumi Tests'


class Case:
    """One program folder and one application name."""
    made = []

    def __init__(self, base: Path, exe: Path, name: str, title: str = ''):
        self.title = title or f'loc-{uuid.uuid4().hex[:8]}-{name}'
        self.dir = base / name
        self.dir.mkdir(parents=True, exist_ok=True)
        self.exe = self.dir / 'AppTest.exe'
        if not self.exe.exists():
            shutil.copy2(exe, self.exe)
        self.roaming = APPDATA / self.title
        self.local = LOCAL / self.title
        self.record = self.dir / f'{self.title}.location'
        self.user_record = self.local / 'settings.location'
        Case.made.append(self.title)

    def command(self, *steps):
        self.count = getattr(self, 'count', 0) + 1
        out = self.dir / f'result{self.count}.txt'
        return [str(self.exe), '-o', str(out), 'location', *steps], out

    def start(self, *steps, root=None):
        env = {k: v for k, v in os.environ.items() if k != 'LUMI_APP_ROOT'}
        env['APPTEST_TITLE'] = self.title
        if root:
            env['LUMI_APP_ROOT'] = str(root)
        command, out = self.command(*steps)
        return subprocess.Popen(command, env=env, creationflags=FLAGS), out

    def run(self, *steps, root=None):
        proc, out = self.start(*steps, root=root)
        proc.wait(timeout=60)
        return self.result(out)

    @staticmethod
    def result(out):
        if not out.exists():
            return {}
        return dict(line.partition('=')[::2] for line in out.read_text(encoding='utf-8-sig').splitlines())

    def user_copy_records(self):
        return [f for f in self.local.glob('settings.*.location')] if self.local.exists() else []

    def fill(self, page=77):
        """settings of a first run in the user's folders"""
        return self.run('load', f'set|PageSize={page}', 'save', 'config|Name|first', 'state|11')


def read(path: Path):
    return json.loads(path.read_text(encoding='utf-8')) if path.exists() else None


def snapshot(*folders):
    return {str(f): f.read_bytes() for folder in folders if folder.exists() for f in folder.rglob('*')
            if f.is_file() and not f.name.startswith('result') and f.suffix != '.exe'}


def deny(folder: Path):
    """nobody makes a file or a folder in it"""
    subprocess.run(['icacls', str(folder), '/deny', '*S-1-1-0:(WD,AD)'], check=True, capture_output=True)


def allow(folder: Path):
    subprocess.run(['icacls', str(folder), '/remove:d', '*S-1-1-0'], check=True, capture_output=True)


def run_all(check, exe: Path):
    base = exe.resolve().parent / 'settings-location'
    shutil.rmtree(base, ignore_errors=True)
    base.mkdir(parents=True)
    try:
        places(check, base, exe)
        shipped(check, base, exe)
        existing(check, base, exe)
        not_writable(check, base, exe)
        not_there(check, base, exe)
        damaged(check, base, exe)
        records(check, base, exe)
        copies(check, base, exe)
        stopped(check, base, exe)
    finally:
        for title in set(Case.made):
            for parent in APPDATA, LOCAL:
                shutil.rmtree(parent / title, ignore_errors=True)
        for parent in APPDATA, LOCAL:
            try:
                parent.rmdir()  # only when nothing else is in it
            except OSError:
                pass
        shutil.rmtree(base, ignore_errors=True)


def places(check, base, exe):
    app = Case(base, exe, 'default')
    v = app.run('load', 'print')
    check(v.get('1.location') == 'user' and v.get('1.file') == str(app.roaming / 'settings.json')
          and v.get('1.config_file') == str(app.roaming / 'config.json') and v.get('1.data') == str(app.local)
          and not app.roaming.exists() and not app.local.exists(),
          'settings location: the user\'s folders by default, nothing written by looking', str(v))
    app.run('load', 'state|5')
    check(read(app.local / 'state.json') is not None, 'settings location: state.json in Data by default')

    app = Case(base, exe, 'marker')
    (app.dir / 'portable').write_text('')
    v = app.run('load', 'set|PageSize=60', 'save', 'config|Name|n', 'state|5', 'print')
    root = app.dir / 'userdata'
    check(v.get('5.location') == 'userdata' and (root / 'config' / 'settings.json').exists()
          and (root / 'config' / 'config.json').exists() and (root / 'data' / 'state.json').exists()
          and v.get('5.data') == str(root / 'data') and not app.roaming.exists() and not app.local.exists(),
          'settings location: an empty "portable" file as before', str(v))

    chosen = base / '고른 폴더' / 'settings'
    for place in 'exe', 'config', 'userdata', 'custom':
        app = Case(base, exe, 'to-' + place)
        app.fill()
        # saved by an earlier version, not loaded now; and a file that is not the settings'
        (app.roaming / 'layout.json').write_text('{ "$version": 1, "Left": 3 }')
        (app.roaming / 'other.json').write_text('{ "mine": 1 }')
        old = snapshot(app.roaming, app.local)
        folder, state_folder, prefix = {
            'exe': (app.dir, app.dir, app.title + '.'),
            'config': (app.dir / 'config', app.dir / 'config', ''),
            'userdata': (app.dir / 'userdata' / 'config', app.dir / 'userdata' / 'data', ''),
            'custom': (chosen, chosen, app.title + '.')}[place]
        change = f'change|{place}|{chosen}' if place == 'custom' else f'change|{place}'
        v = app.run('load', 'print', change, 'print', 'set|Greeting="moved"', 'save', 'config|Name|second', 'state|22',
                    'print')
        check(not any('error' in k for k in v) and v.get('3.location') == place and v.get('3.folder') == str(folder)
              and v.get('3.page') == '77' and v.get('3.config') == 'first' and v.get('3.state') == '11'
              and v.get('3.changes') == '0' and v.get('3.data') == str(app.local),
              f'settings location: {place}: changed while it runs, what was loaded stays', str(v))
        files = [folder / f'{prefix}{name}.json' for name in ('settings', 'config', 'layout')]
        files.append(state_folder / f'{prefix}state.json')
        check(all(f.exists() for f in files) and not (folder / f'{prefix}other.json').exists()
              and read(files[0]) == {'$version': 2, 'PageSize': 77, 'Greeting': 'moved'}
              and read(files[1]) == {'Name': 'second'} and read(files[3])['main']['left'] == 22,
              f'settings location: {place}: settings, config, state and unloaded settings are there, and written there',
              str(snapshot(app.dir)))
        now = snapshot(app.roaming, app.local)
        check(all(now.get(name) == data for name, data in old.items()),
              f'settings location: {place}: the old files are left as they were')
        v = app.run('load', 'print')
        check(v.get('1.location') == place and v.get('1.page') == '77' and v.get('1.greeting') == 'moved'
              and v.get('1.config') == 'second' and v.get('1.state') == '22',
              f'settings location: {place}: found at the next start', str(v))
        v = app.run('load', 'change|user', 'print')
        check('ESettingsExist' in v.get('1.error', '') and v.get('2.location') == place,
              f'settings location: {place}: going back asks about the old files', str(v))
        app.run('load', 'change|user||overwrite')
        v = app.run('load', 'print')
        check(v.get('1.location') == 'user' and v.get('1.greeting') == 'moved' and v.get('1.config') == 'second'
              and v.get('1.state') == '22' and read(app.roaming / 'other.json') == {'mine': 1},
              f'settings location: {place}: and back in the user\'s folders', str(v))

    # a known place by its path; a secret does not depend on the place
    app = Case(base, exe, 'known')
    app.run('load', 'set|ApiToken="tok"', 'save')
    v = app.run('load', f'change|custom|{app.dir}\\config\\', 'print')
    check(v.get('2.location') == 'config' and v.get('2.token') == 'tok',
          'settings location: a known place chosen by its path is that place', str(v))
    v = app.run('load', 'print', 'set|ApiToken=""', 'save')
    check(v.get('1.token') == 'tok', 'settings location: [Secret] is there wherever the files are', str(v))
    # the folder with the program goes elsewhere, its settings with it
    moved = base / 'known-moved'
    shutil.copytree(app.dir, moved)
    v = Case(base, exe, 'known-moved', app.title).run('load', 'print')
    check(v.get('1.folder') == str(moved / 'config'),
          'settings location: a place beside the program moves with it', str(v))


def shipped(check, base, exe):
    # the file beside the executable is the application's (its defaults), not the user's
    app = Case(base, exe, 'shipped')
    given = '{ "PageSize": 100, "server_url": "https://corp" }'
    (app.dir / 'settings.json').write_text(given)
    v = app.run('load', 'set|Greeting="mine"', 'change|exe', 'set|PageSize=55', 'save', 'print')
    check(not any('error' in k for k in v), 'settings location: a shipped settings.json is no obstacle', str(v))
    app.run('load', 'set|Dark=true', 'save')
    v = app.run('load', 'print')
    check(v.get('1.page') == '55' and v.get('1.greeting') == 'mine' and v.get('1.url') == 'https://corp'
          and (app.dir / 'settings.json').read_text() == given,
          'settings location: exe: saved twice, nothing is lost to the shipped defaults, which stay', str(v))

    # the same file as both layers: only LUMI_APP_ROOT can still do that
    app = Case(base, exe, 'sameroot/config')
    root = app.dir.parent
    app.run('load', 'set|PageSize=55', 'save', root=root)
    app.run('load', 'set|Dark=true', 'save', root=root)
    saved = read(app.dir / 'settings.json')
    check(saved == {'$version': 2, 'PageSize': 55, 'Dark': True},
          'settings: the user\'s file is not its own base when it is beside the executable', str(saved))


def existing(check, base, exe):
    app = Case(base, exe, 'existing')
    app.fill()
    folder = app.dir / 'config'
    folder.mkdir()
    theirs = folder / 'settings.json'
    theirs.write_text('{ "$version": 2, "PageSize": 5 }')
    before = snapshot(app.dir, app.roaming, app.local)
    v = app.run('load', 'check|config', 'change|config', 'print')
    check(v.get('1.usable') == 'True' and v.get('1.existing') == str(theirs) and 'ESettingsExist' in v.get('2.error', '')
          and v.get('2.files') == str(theirs) and v.get('3.location') == 'user'
          and snapshot(app.dir, app.roaming, app.local) == before,
          'settings location: other settings there: asked, nothing changed', str(v))
    v = app.run('load', 'change|config||use', 'print')
    check(v.get('2.page') == '5' and v.get('2.changes') == '1' and v.get('2.config') == 'first'
          and v.get('2.state') == '11' and theirs.read_text() == '{ "$version": 2, "PageSize": 5 }',
          'settings location: theirs used, OnChanged runs, what they lack is copied', str(v))

    app = Case(base, exe, 'overwrite')
    app.run('load', 'set|PageSize=77', 'save')
    folder = app.dir / 'config'
    folder.mkdir()
    (folder / 'settings.json').write_text('{ "$version": 2, "PageSize": 5 }')
    (folder / 'config.json').write_text('{ "Name": "theirs" }')
    (folder / 'unrelated.json').write_text('{}')
    app.run('load', 'change|config||overwrite')
    v = app.run('load', 'print')
    kept = {f.name.split('.')[0]: f.read_text() for f in folder.glob('*.bak')}
    check(v.get('1.page') == '77' and v.get('1.config') == '' and '"PageSize": 5' in kept.get('settings', '')
          and 'theirs' in kept.get('config', '') and len(kept) == 2 and (folder / 'unrelated.json').exists(),
          'settings location: overwritten, theirs kept as .bak, a file we have none of is put aside too', f'{v} {kept}')


def not_writable(check, base, exe):
    app = Case(base, exe, 'locked')
    app.fill()
    before = snapshot(app.dir, app.roaming, app.local)
    deny(app.dir)
    try:
        # results go to another folder: this one takes no file
        out = base / 'locked-result.txt'
        app.command = lambda *steps: ([str(app.exe), '-o', str(out), 'location', *steps], out)
        v = app.run('load', 'check|exe', 'check|config', 'check|userdata', 'change|exe', 'change|config', 'print')
        check(all(v.get(f'{n}.usable') == 'False' and v.get(f'{n}.problem') for n in (1, 2, 3))
              and 'ESettingsLocation' in v.get('4.error', '') and 'ESettingsLocation' in v.get('5.error', '')
              and v.get('6.location') == 'user' and v.get('6.page') == '77'
              and snapshot(app.dir, app.roaming, app.local) == before,
              'settings location: a folder that cannot be written: known before, an error, nothing changed', str(v))
        chosen = base / 'locked-chosen'
        v = app.run('load', f'change|custom|{chosen}', 'print')
        v2 = app.run('load', 'print')
        check(v2.get('1.location') == 'custom' and v2.get('1.page') == '77' and app.user_record.exists(),
              'settings location: a program in such a folder can still have a chosen folder', f'{v} {v2}')
        app.run('load', 'change|user||use')
        v = app.run('load', 'print')
        check(v.get('1.location') == 'user' and not app.user_record.exists(),
              'settings location: and the user\'s folders again', str(v))
    finally:
        allow(app.dir)
    # a config folder that can be written beside a program that cannot: the user's record, for this copy only
    app = Case(base, exe, 'halflocked')
    app.fill()
    (app.dir / 'config').mkdir()
    other = Case(base, exe, 'halflocked-other', app.title)
    deny(app.dir)
    try:
        out2 = base / 'half-result.txt'
        app.command = lambda *steps: ([str(app.exe), '-o', str(out2), 'location', *steps], out2)
        # the rights are inherited: config gets its own
        subprocess.run(['icacls', str(app.dir / 'config'), '/inheritance:d'], check=True, capture_output=True)
        subprocess.run(['icacls', str(app.dir / 'config'), '/remove:d', '*S-1-1-0'], check=True, capture_output=True)
        v = app.run('load', 'change|config', 'print')
        v2 = app.run('load', 'print')
        v3 = other.run('load', 'print')
        check(v2.get('1.location') == 'config' and v2.get('1.page') == '77' and len(app.user_copy_records()) == 1
              and v3.get('1.location') == 'user',
              'settings location: written in the user\'s folder for this copy of the program only', f'{v} {v2} {v3}')
    finally:
        allow(app.dir)
    # the real thing, without rights to it; and no copy of it in the user's VirtualStore
    import ctypes
    if not ctypes.windll.shell32.IsUserAnAdmin():
        folder = Path(os.environ['ProgramFiles']) / 'Lumi Tests Location'
        v = other.run('load', f'check|custom|{folder}', f'change|custom|{folder}', 'print')
        virtual = Path(os.environ['LOCALAPPDATA']) / 'VirtualStore' / 'Program Files' / folder.name
        check(v.get('1.usable') == 'False' and 'ESettingsLocation' in v.get('2.error', '')
              and v.get('3.location') == 'user' and not folder.exists() and not virtual.exists(),
              'settings location: Program Files is refused, not written to the VirtualStore', str(v))
    # one file cannot be replaced: what was already copied is taken back
    app = Case(base, exe, 'undo')
    app.fill()
    folder = app.dir / 'config'
    folder.mkdir()
    (folder / 'settings.json').write_text('{ "$version": 2, "PageSize": 5 }')
    (folder / 'state.json').write_text('{}')
    os.chmod(folder / 'state.json', 0o444)
    before = snapshot(app.dir, app.roaming, app.local)
    v = app.run('load', 'change|config||overwrite', 'print')
    os.chmod(folder / 'state.json', 0o666)
    check('state.json could not be written' in v.get('1.error', '') and v.get('2.location') == 'user' and v.get('2.page') == '77'
          and snapshot(app.dir, app.roaming, app.local) == before,
          'settings location: an error half way: every file as it was', f'{v} {sorted(snapshot(app.dir))}')


def not_there(check, base, exe):
    app = Case(base, exe, 'gone')
    app.fill()
    chosen = base / 'stick'
    app.run('load', f'change|custom|{chosen}', 'set|PageSize=88', 'save')
    away = base / 'stick-out'
    chosen.rename(away)
    before = snapshot(app.dir, app.roaming, app.local, away)
    v = app.run('load', 'save', 'config|Name|lost', 'state|9', 'change|user', 'change|user||overwrite', 'activate')
    check(all('ESettingsLocation' in v.get(f'{n}.error', '') for n in range(6)) and str(chosen) in v.get('0.error', '')
          and '6.error' not in v and snapshot(app.dir, app.roaming, app.local, away) == before and not chosen.exists(),
          'settings location: the chosen folder is not there: errors, no empty settings written anywhere', str(v))
    away.rename(chosen)
    v = app.run('load', 'print')
    check(v.get('1.page') == '88', 'settings location: and it is back', str(v))
    # taken out while the application runs
    ready, go = base / 'gone-ready', base / 'gone-go'
    proc, out = app.start('load', 'set|PageSize=99', f'wait|{ready}|{go}', 'save', 'activate', 'print')
    wait_for(ready)
    chosen.rename(away)
    go.write_text('')
    proc.wait(timeout=60)
    v = app.result(out)
    check('ESettingsLocation' in v.get('3.error', '') and '4.error' not in v and not chosen.exists()
          and read(away / f'{app.title}.settings.json')['PageSize'] == 88,
          'settings location: taken out while it runs: saving is an error, no new folder is made', str(v))
    v = app.run('load', 'change|user||use', 'print')
    v2 = app.run('load', 'print')
    check(v.get('2.location') == 'user' and v.get('2.page') == '77' and v2.get('1.page') == '77',
          'settings location: going on without it is the caller\'s choice (esUse)', f'{v} {v2}')
    away.rename(chosen)


def damaged(check, base, exe):
    app = Case(base, exe, 'damaged')
    app.fill()
    before = snapshot(app.roaming)
    bad = {'empty': b'', 'noise': b'\x00\xff\x01binary', 'unknown': b'location=moon\r\n', 'cut': b'locat',
           'no folder': b'location=folder\r\n', 'up': b'location=folder\r\nfolder=C:\\a\\..\\b\r\n',
           'relative': b'location=folder\r\nfolder=..\\..\\x\r\n', 'drive': b'location=folder\r\nfolder=C:\\\r\n',
           'device': b'location=folder\r\nfolder=\\\\.\\COM1\\x\r\n',
           'long': b'location=folder\r\nfolder=C:\\' + b'a' * 300 + b'\r\n', 'huge': b'x' * 100000,
           'twice': b'location=user\r\nlocation=exe\r\n', 'root': b'location=root\r\n'}
    wrong = []
    for name, content in bad.items():
        for record in app.record, app.user_record:
            record.write_bytes(content)
            v = app.run('load', 'save', 'print')
            if not ('ESettingsLocation' in v.get('0.error', '') and '1.error' in v and str(record) in v.get('2.problem', '')
                    and snapshot(app.roaming) == before):
                wrong.append(f'{name} in {record.name}: {v}')
            record.unlink()
    check(not wrong, 'settings location: a damaged record is an error that names it, nothing is written', '; '.join(wrong))
    app.record.write_bytes(b'location=moon')
    app.run('load', 'change|user||use')
    v = app.run('load', 'print')
    check(v.get('1.location') == 'user' and v.get('1.page') == '77', 'settings location: and it can be chosen again', str(v))
    v = app.run(*[f'check|custom|{f}' for f in ('', 'x', '..\\x', 'C:x', 'C:\\', 'C:\\a\\..\\b', '\\\\server', 'C:\\a?b',
                                                'Q:\\none\\x' if not Path('Q:\\').exists() else 'C:\\')], 'check|root')
    check(all(v.get(f'{n}.usable') == 'False' for n in range(10)), 'settings location: folders that cannot be one', str(v))


def records(check, base, exe):
    app = Case(base, exe, 'order')
    app.fill()
    # shipped with the program: for everyone, before anything is saved
    app.record.write_text('location=config\n')
    v = app.run('load', 'print')
    check(v.get('1.location') == 'config' and v.get('1.page') == '50',
          'settings location: a record shipped beside the program', str(v))
    # a record beside the program comes before the user's for every copy; the user's for this copy before both
    app.user_record.write_text(f'location=folder\nfolder={base}\n')
    v = app.run('load', 'print')
    check(v.get('1.location') == 'config', 'settings location: beside the program before the user\'s general one', str(v))
    app.run('load', 'change|user||use')
    v = app.run('load', 'print')
    check(v.get('1.location') == 'user' and v.get('1.page') == '77' and app.record.read_text() == 'location=config\n'
          and len(app.user_copy_records()) == 1,
          'settings location: this user\'s choice for this copy comes first, the shared record is left alone', str(v))
    app.run('load', 'change|exe')
    v = app.run('load', 'print')
    check(v.get('1.location') == 'exe' and 'location=exe' in app.record.read_text() and not app.user_copy_records(),
          'settings location: a place beside the program is recorded there', str(v))
    app = Case(base, exe, 'order-portable')
    (app.dir / 'portable').write_text('')
    app.run('load', 'set|PageSize=66', 'save')
    app.run('load', 'change|user')
    v = app.run('load', 'print')
    check(v.get('1.location') == 'user' and v.get('1.page') == '66' and v.get('1.data') == str(app.dir / 'userdata' / 'data'),
          'settings location: a "portable" program can keep the settings elsewhere; its other folders stay', str(v))
    # LUMI_APP_ROOT before all, and for good
    root = base / 'approot'
    app = Case(base, exe, 'order-root')
    app.record.write_text('location=exe\n')
    v = app.run('load', 'set|PageSize=44', 'save', 'check|exe', 'change|exe', 'change|user', 'print', root=root)
    check(v.get('6.location') == 'root' and v.get('3.usable') == 'False' and 'LUMI_APP_ROOT' in v.get('4.error', '')
          and 'LUMI_APP_ROOT' in v.get('5.error', '') and (root / 'config' / 'settings.json').exists(),
          'settings location: LUMI_APP_ROOT decides, changing is an error', str(v))
    # two programs in one folder
    first = Case(base, exe, 'shared')
    second = Case(base, exe, 'shared')
    first.run('load', 'set|PageSize=1', 'save', 'change|exe')
    second.run('load', 'set|PageSize=2', 'save', 'change|exe')
    a, b = first.run('load', 'print'), second.run('load', 'print')
    check(a.get('1.page') == '1' and b.get('1.page') == '2',
          'settings location: two programs in one folder keep their own files', f'{a} {b}')


def wait_for(path: Path):
    deadline = time.time() + 30
    while not path.exists() and time.time() < deadline:
        time.sleep(0.02)


def copies(check, base, exe):
    # one copy moves the settings while another runs
    app = Case(base, exe, 'two')
    app.fill()
    ready, go = base / 'two-ready', base / 'two-go'
    proc, out = app.start('load', 'print', f'wait|{ready}|{go}', 'set|Greeting="from the other"', 'save',
                          'config|Port|1', 'state|33', 'print')
    wait_for(ready)
    app.run('load', 'change|exe')
    go.write_text('')
    proc.wait(timeout=60)
    v = app.result(out)
    v2 = app.run('load', 'print')
    check(not any('error' in k for k in v) and v.get('7.location') == 'exe' and v2.get('1.greeting') == 'from the other'
          and v2.get('1.page') == '77' and v2.get('1.state') == '33' and v2.get('1.config') == 'first',
          'settings location: the other running copy goes on in the new place', f'{v} {v2}')
    # and when they were changed there meanwhile, it has to read them first
    ready, go = base / 'two-ready2', base / 'two-go2'
    proc, out = app.start('load', f'wait|{ready}|{go}', 'set|PageSize=1', 'save', 'activate', 'print', 'config|Port|2',
                          'print')
    wait_for(ready)
    app.run('load', 'change|config', 'set|PageSize=123', 'save', 'config|Name|newer')
    go.write_text('')
    proc.wait(timeout=60)
    v = app.result(out)
    v2 = app.run('load', 'print')
    check('ESettingsLocation' in v.get('3.error', '') and v.get('5.page') == '123' and v.get('5.changes') == '1'
          and v2.get('1.page') == '123' and v2.get('1.config') == 'newer',
          'settings location: its old values are not saved over newer ones', f'{v} {v2}')


def stopped(check, base, exe):
    # the files are copied, the place is not yet written down: the old one is whole and is read
    app = Case(base, exe, 'cut')
    app.fill()
    folder = app.dir / 'config'
    folder.mkdir()
    (folder / 'settings.json').write_text('{ "$ver')
    (folder / 'config.json.~1234abcd.tmp').write_text('{')
    v = app.run('load', 'print')
    check(v.get('1.location') == 'user' and v.get('1.page') == '77',
          'settings location: stopped half way: the old place is read', str(v))
    v = app.run('load', 'change|config||overwrite', 'print')
    check(v.get('2.location') == 'config' and v.get('2.page') == '77', 'settings location: and it can be done again', str(v))

    # really stopped: the process is ended at some moment of the change, again and again
    app = Case(base, exe, 'killed')
    app.fill(page=1)
    many = 40
    for n in range(many):
        (app.roaming / f'part{n}.json').write_text(json.dumps({'$version': 1, 'Value': n, 'Text': 'x' * 2000}))
    ready, go = base / 'kill-ready', base / 'kill-go'
    wrong, killed, moved = [], 0, 0
    places_in_turn = ['config', 'user', 'exe', 'userdata']
    spent = 0.4
    for turn in range(40):
        now = app.run('load', 'print')
        where = now.get('1.location')
        target = places_in_turn[(places_in_turn.index(where) + 1) % 4] if where in places_in_turn else 'user'
        for f in ready, go:
            f.unlink(missing_ok=True)
        proc, out = app.start('load', f'wait|{ready}|{go}', f'change|{target}||overwrite')
        wait_for(ready)
        go.write_text('')
        began = time.time()
        delay = spent * (turn % 10 + 1) / 10
        try:
            proc.wait(timeout=delay)
            spent = max(0.05, min(spent, time.time() - began))
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            killed += 1
            # the PC is busier than when the time was taken: the whole change has to fit in the longest wait
            if turn % 10 == 9:
                spent = min(3, spent * 2)
        v = app.run('load', 'print')
        folder = Path(v.get('1.folder', '.'))
        prefix = app.title + '.' if v.get('1.location') == 'exe' else ''
        parts = [read(folder / f'{prefix}part{n}.json') for n in range(many)]
        if v.get('1.location') == target:
            moved += 1
        if v.get('1.location') not in (where, target) or v.get('1.page') != '1' or v.get('1.config') != 'first' \
                or v.get('1.state') != '11' or any(not p or p['Value'] != n for n, p in enumerate(parts)):
            wrong.append(f'turn {turn} {where}->{target}: {v}')
    check(not wrong and killed >= 5 and moved >= 5,
          'settings location: the process ended at any moment of the change: one whole place is read',
          f'{killed} ended, {moved} moved; ' + '; '.join(wrong[:3]))


if __name__ == '__main__':
    failures = []

    def check(ok, name, detail=''):
        print(('[OK]   ' if ok else '[FAIL] ') + name + (f'  ({detail})' if detail and (not ok or len(detail) < 80) else ''))
        if not ok:
            failures.append(name)

    run_all(check, Path(__file__).resolve().parents[2] / 'out' / 'tests' / 'app' / 'AppTest.exe')
    print(f'SETTINGS_LOCATION_TESTS {"OK" if not failures else "FAIL"} failures={len(failures)}')
