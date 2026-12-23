"""An installation with releases (Server.Releases): the one current.txt names runs, when it is what its manifest says.
Run: python -I tests/server/run_release.py [--no-build]

A release runs from its own folder alone: nothing of bin is on the path. Last line: RELEASE OK."""

import hashlib
import json
import os
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_server as base
import run_supervisor as supervisor
from run_server import check, wait_for

WORK = base.WORK = supervisor.WORK = base.OUT / 'release'
BIN = base.ROOT / 'bin'
PACKAGES = ['rtlwin', 'rtl', 'rtlwinx', 'dbrtl', 'dbsql', 'compress', 'net', 'nettls', 'nethttp', 'netserver', 'server',
            'serveropenapi']
SYSTEM_PATH = os.pathsep.join([os.environ['SystemRoot'] + r'\System32', os.environ['SystemRoot']])


def write_manifest(folder):
    files = {path.relative_to(folder).as_posix(): hashlib.sha256(path.read_bytes()).hexdigest()
             for path in folder.rglob('*') if path.is_file() and path.name != 'manifest.json'}
    (folder / 'manifest.json').write_text(json.dumps({'release': folder.name, 'files': files}), encoding='utf-8')


def make_release(installation, name, service):
    folder = installation / 'releases' / name
    (folder / 'services').mkdir(parents=True)
    for file in ['lumiserver.exe', *(package + '.fpl' for package in PACKAGES)]:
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


def test_refusals():
    server = Installed('bad', ['good', 'changed', 'missing', 'added', 'bare'])
    try:
        server.wait_for_worker()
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
            check(wait_for(lambda: fault in server.log()) and server.ask('status')['state'] == 'waiting',
                  f'release: {release} is refused', server.log()[-400:])
        server.use('good')
        server.ask('start')
        server.wait_for_worker()
        check(server.call('GET', '/customers')[0] == 200, 'release: a good one starts after them')
    finally:
        server.stop()


def main():
    if '--no-build' not in sys.argv:
        for folder in (base.ROOT / 'source' / 'server' / 'host', base.HERE / 'service'):
            _, ok, text = base.build(folder)
            check(ok, f'build: {folder.name}', text)
        if base.failures:
            return
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    base.ENVIRONMENT['PATH'] = SYSTEM_PATH
    with supervisor.ThreadPoolExecutor(2) as pool:
        for test, result in [(test, pool.submit(test)) for test in (test_releases, test_refusals)]:
            try:
                result.result()
            except Exception as error:
                check(False, f'{test.__name__} broke off', repr(error))


if __name__ == '__main__':
    main()
    print('RELEASE FAILED: ' + ', '.join(base.failures) if base.failures else 'RELEASE OK')
    sys.exit(1 if base.failures else 0)
