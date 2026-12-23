"""An installation with releases (Server.Releases): the one current.txt names runs, when it is what its manifest says.
Run: python -I tests/server/run_release.py [--no-build]

A release runs from its own folder alone: nothing of bin is on the path. Last line: RELEASE OK."""

import hashlib
import json
import os
from pathlib import Path
import shutil
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_server as base
import run_supervisor as supervisor
import run_admin as admin
import run_console as console
import run_exchange as exchange
from run_server import check, wait_for

WORK = base.WORK = supervisor.WORK = admin.WORK = console.WORK = exchange.WORK = base.OUT / 'release'
BIN = base.ROOT / 'bin'
PACKAGES = ['rtlwin', 'rtl', 'rtlwinx', 'dbrtl', 'dbsql', 'compress', 'net', 'nettls', 'nethttp', 'netserver', 'server',
            'serveropenapi', 'serveradmin', 'serverconsole']
SYSTEM_PATH = os.pathsep.join([os.environ['SystemRoot'] + r'\System32', os.environ['SystemRoot']])


def write_manifest(folder):
    files = {path.relative_to(folder).as_posix(): hashlib.sha256(path.read_bytes()).hexdigest()
             for path in folder.rglob('*') if path.is_file() and path.name != 'manifest.json'}
    (folder / 'manifest.json').write_text(json.dumps({'release': folder.name, 'files': files}), encoding='utf-8')


def make_release(installation, name, service):
    folder = installation / 'releases' / name
    (folder / 'services').mkdir(parents=True)
    for file in ['lumiserver.exe', 'lumiserverctl.exe', *(package + '.fpl' for package in PACKAGES)]:
        shutil.copy(BIN / file, folder)
    for file in (base.ROOT / 'third_party' / 'win64').glob('*.dll'):
        if any(part in file.name.lower() for part in ('sqlite', 'crypto', 'ssl')):
            shutil.copy(file, folder)
    shutil.copy(service, folder / 'services')
    write_manifest(folder)
    return folder


class Installed(supervisor.Supervised):
    """started by the program of its first release, as an installation is"""

    def __init__(self, name, releases):
        self.root = WORK / (name + '-installation')
        self.releases = {release: make_release(self.root, release, base.OUT / 'service' / 'customers.fpl') for release in releases}
        self.use(releases[0])
        super().__init__(name, program=self.releases[releases[0]] / 'lumiserver.exe', installation=self.root)

    def use(self, release):
        (self.root / 'current.txt').write_text(release + '\n', encoding='utf-8')

    def log(self):
        return ''.join(path.read_text(encoding='utf-8') for path in (self.folder / 'log').glob('supervisor-*.log'))


def image_of(process):
    handle = supervisor.kernel.OpenProcess(0x1000, False, process)
    text, size = supervisor.ctypes.create_unicode_buffer(1024), supervisor.wintypes.DWORD(1024)
    supervisor.kernel.QueryFullProcessImageNameW(supervisor.wintypes.HANDLE(handle), 0, text, supervisor.ctypes.byref(size))
    supervisor.kernel.CloseHandle(supervisor.wintypes.HANDLE(handle))
    return Path(text.value)


def test_releases():
    server = Installed('two', ['1.0', '1.1'])
    try:
        first = server.wait_for_worker()
        status = server.ask('status')
        check(server.call('GET', '/customers')[0] == 200 and status.get('release') == '1.0' and
              Path(status['services']) == server.releases['1.0'] / 'services', 'release: the one of current.txt serves', str(status))
        server.use('1.1')
        server.ask('restart')
        second = server.wait_for_worker(first)
        check(server.ask('status')['release'] == '1.1' and image_of(second) == server.releases['1.1'] / 'lumiserver.exe' and
              server.call('GET', '/customers')[0] == 200, 'release: another one, with its own program', str(image_of(second)))
        server.use('1.0')
        server.ask('restart')
        third = server.wait_for_worker(second)
        check(server.ask('status')['release'] == '1.0' and image_of(third) == server.releases['1.0'] / 'lumiserver.exe',
              'release: and back')
    finally:
        code = server.stop()
    check(code == 0, 'release: stops with 0', str(code))


def test_load():
    """another release, the one before and a restart while clients ask"""
    server = Installed('load', ['1.0', '1.1'])
    try:
        server.wait_for_worker()
        with exchange.Load(server) as load:
            time.sleep(0.5)
            for words, release in [(('release', 'use', '1.1'), '1.1'), (('rollback',), '1.0'), (('restart',), '1.0'),
                                   (('db', 'set', 'main', '--max-pool', '6'), '1.0')]:
                code, answer = admin.control(server.config, *words)
                check(code == 0 and server.ask('status')['release'] == release, f'load: {" ".join(words)}', f'{code} {answer}')
            time.sleep(0.5)
        check(not load.faults and load.answers > 500, f'load: {load.answers} requests, none failed',
              f'{len(load.faults)}: {load.faults[:3]}')
    finally:
        server.stop()


def valid(folder):
    listed = json.loads((folder / 'manifest.json').read_text(encoding='utf-8'))
    held = {path.relative_to(folder).as_posix(): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in folder.rglob('*') if path.is_file() and path.name != 'manifest.json'}
    return listed == {'release': folder.name, 'files': held}


def test_commands():
    server = Installed('commands', ['1.0', '1.1', 'changed'])

    def change(*words, **options):
        code, answer = admin.control(server.config, *words, **options)
        server.wait_for_worker()
        return code, answer, server.ask('status').get('release')

    def names():
        return sorted(path.name for path in (server.root / 'releases').iterdir())
    try:
        first = server.wait_for_worker()
        before = admin.files_of(server.releases['1.0'])
        code, listed = admin.control(server.config, 'release', 'list')
        check(code == 0 and {(each['name'], each['current']) for each in listed['releases']} ==
              {('1.0', True), ('1.1', False), ('changed', False)}, 'commands: list', str(listed))

        with open(server.releases['changed'] / 'server.fpl', 'ab') as package:
            package.write(b'\0')
        for name, fault in [('changed', 'server.fpl is not the file'), ('nowhere', 'is not there'), (r'..\releases\1.1', 'no name of')]:
            code, answer, release = change('release', 'use', name)
            check(code == 1 and answer['result'] == 'refused' and fault in str(answer['errors']) and release == '1.0' and
                  server.wait_for_worker() == first, f'commands: {name} is refused, the server goes on', f'{code} {answer}')

        code, answer, release = change('release', 'use', '1.1')
        second = server.wait_for_worker()
        check(code == 0 and release == '1.1' and answer['changed'] == ['release 1.1'] and
              image_of(second) == server.releases['1.1'] / 'lumiserver.exe' and server.call('GET', '/customers')[0] == 200,
              'commands: use', f'{code} {answer}')
        code, answer, _ = change('release', 'use', '1.1')
        check(code == 0 and server.wait_for_worker() == second, 'commands: the one that runs is left alone', str(answer))
        code, answer, release = change('rollback')
        check(code == 0 and release == '1.0' and server.call('GET', '/customers')[0] == 200, 'commands: rollback', f'{code} {answer}')

        settings = admin.settings_file(server.folder, 'first')
        code, answer, release = change('service', 'add', admin.NOTES, '--settings', settings, '--dry-run')
        check(code == 0 and release == '1.0' and names() == ['1.0', '1.1', 'changed'], 'commands: a dry run leaves nothing', f'{code} {answer} {names()}')
        code, answer, release = change('service', 'add', admin.NOTES, '--settings', settings)
        check(code == 0 and release == '1.0+1' and server.call('GET', '/notes/first')[0] == 200 and valid(server.root / 'releases' / release),
              'commands: a service makes a release', f'{code} {answer} {release}')
        check(admin.files_of(server.releases['1.0']) == before, 'commands: the one of before stays as it was')
        code, answer, release = change('rollback')
        check(code == 0 and release == '1.0' and server.call('GET', '/notes/first')[0] == 404, 'commands: and back', f'{code} {answer}')

        code, answer, release = change('service', 'add', admin.NOTES, '--settings', admin.settings_file(server.folder, 'broken'))
        check(code == 2 and answer['result'] == 'taken back' and release == '1.0' and '1.0+2' not in names() and
              server.call('GET', '/customers')[0] == 200, 'commands: one that does not start is taken back', f'{code} {answer} {names()}')
    finally:
        server.stop()

    # without a supervisor, by the program of the release: it knows its installation
    (server.root / 'config').mkdir()
    shutil.copy(server.config, server.root / 'config' / 'server.json')

    def own(*words):
        run = admin.subprocess.run([str(server.releases['1.0'] / 'lumiserverctl.exe'), *words, '--json'], capture_output=True,
                                   timeout=60, env=base.ENVIRONMENT, cwd=server.folder.parent)
        return run.returncode, json.loads(run.stdout)
    code, answer = own('release', 'use', '1.1')
    check(code == 0 and (server.root / 'current.txt').read_text().strip() == '1.1' and 'no supervisor' in answer['server'],
          'commands: without a supervisor', f'{code} {answer}')


def test_console():
    root = WORK / 'console-installation'
    for release in ('1.0', '1.1'):
        make_release(root, release, base.OUT / 'service' / 'customers.fpl')
    (root / 'current.txt').write_text('1.0')
    database = root / 'erp.db'
    with base.sqlite3.connect(database) as connection:
        connection.execute(base.TABLE)
    connection.close()
    page = console.Console('console', {'listen': {'port': 0}, 'databases': {'main': {'uri': str(database)}},
                                       'auth': {'secret': base.SIGNING_SECRET, 'issuer': 'erp', 'audience': 'erp-api'},
                                       'services': {'customers': {'package': 'customers.fpl'}}}, server=root / 'releases' / '1.0' / 'lumiserver.exe', installation=root)
    try:
        page.enter()
        check(wait_for(lambda: page.get('state')['server']['state'] == 'running', 30), 'console: runs', page.text()[-400:])
        check({(each['name'], each['current']) for each in page.get('releases')['releases']} == {('1.0', True), ('1.1', False)},
              'console: its releases')
        check(Path(page.get('incoming')['folder']) == root / 'incoming', 'console: the folder for new packages')
        report = page.job('release', {'name': '1.1'})
        check(report['result'] == 'done' and page.get('state')['server']['release'] == '1.1', 'console: another release', str(report))
        report = page.job('rollback')
        check(report['result'] == 'done' and page.get('state')['server']['release'] == '1.0', 'console: and back', str(report))
        (root / 'incoming').mkdir()
        shutil.copy(admin.NOTES, root / 'incoming')
        status, answer = page.post('draft/package', {'file': admin.NOTES.name})
        page.value('services.notes.settings', {'Title': 'first'})
        report = page.job('draft/apply')
        check(status == 200 and report['result'] == 'done' and page.get('state')['server']['release'] == '1.0+1',
              'console: a package makes a release', f'{answer} {report}')
    finally:
        page.stop()


def test_refusals():
    server = Installed('bad', ['good', 'changed', 'missing', 'added', 'bare'])
    try:
        first = server.wait_for_worker()
        releases = server.releases
        with open(releases['changed'] / 'services' / 'customers.fpl', 'ab') as package:
            package.write(b'\0')
        (releases['missing'] / 'serveropenapi.fpl').unlink()
        shutil.copy(BIN / 'server.fpl', releases['added'] / 'services' / 'extra.dll')
        (releases['bare'] / 'manifest.json').unlink()
        for release, fault in [('changed', 'services/customers.fpl is not the file of the manifest'),
                               ('missing', 'serveropenapi.fpl is missing'), ('added', 'services/extra.dll is not in the manifest'),
                               ('bare', 'has no manifest.json'), (r'..\releases\good', 'is no name of a release'),
                               ('nowhere', 'is not there')]:
            server.use(release)
            server.ask('restart')
            check(wait_for(lambda: fault in server.log()) and server.wait_for_worker() == first,
                  f'release: {release} is refused, the good one goes on', server.log()[-400:])
        server.ask('stop')
        wait_for(lambda: server.ask('status')['state'] == 'stopped')
        server.ask('start')
        check(wait_for(lambda: 'cannot be started: release nowhere' in server.log()) and server.ask('status')['state'] == 'waiting',
              'release: nor is it started when none runs', server.log()[-400:])
        server.use('good')
        server.ask('start')
        server.wait_for_worker()
        check(server.call('GET', '/customers')[0] == 200, 'release: a good one starts after them')
    finally:
        server.stop()


def main():
    if '--no-build' not in sys.argv:
        for folder in (base.ROOT / 'source' / 'server' / 'host', base.ROOT / 'source' / 'server' / 'ctl', base.HERE / 'service',
                       base.HERE / 'notes'):
            _, ok, text = base.build(folder)
            check(ok, f'build: {folder.name}', text)
        if base.failures:
            return
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    base.ENVIRONMENT['PATH'] = SYSTEM_PATH
    with supervisor.ThreadPoolExecutor(4) as pool:
        for test, result in [(test, pool.submit(test)) for test in (test_releases, test_load, test_refusals, test_commands,
                                                                    test_console)]:
            try:
                result.result()
            except Exception as error:
                check(False, f'{test.__name__} broke off', repr(error))


if __name__ == '__main__':
    main()
    print('RELEASE FAILED: ' + ', '.join(base.failures) if base.failures else 'RELEASE OK')
    sys.exit(1 if base.failures else 0)
